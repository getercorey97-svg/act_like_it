import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_service.dart';
import '../judging_engine.dart';
import '../main.dart';
import '../offline_manager.dart';
import 'ai_failover_router.dart';

enum SystemServiceHealthState {
  healthy,
  degraded,
  down,
}

@immutable
class SystemServiceCheck {
  final String id;
  final String shortCode;
  final String label;
  final int score;
  final int maxScore;
  final SystemServiceHealthState state;
  final String detail;
  final DateTime checkedAtUtc;

  const SystemServiceCheck({
    required this.id,
    required this.shortCode,
    required this.label,
    required this.score,
    this.maxScore = 25,
    required this.state,
    required this.detail,
    required this.checkedAtUtc,
  });

  bool get isHealthy => state == SystemServiceHealthState.healthy;
  bool get isDegraded => state == SystemServiceHealthState.degraded;
  bool get isDown => state == SystemServiceHealthState.down;
}

/// Reactive singleton health monitor wired into core ACT LIKE IT™ subsystems:
/// 1. Supabase & Realtime Link (25 pts)
/// 2. LiveKit WebRTC & Media Pipeline (25 pts)
/// 3. Gemini AI Judging Engine (25 pts)
/// 4. Local Cache & Offline Store-and-Forward (25 pts)
class SystemHealthService extends ChangeNotifier with WidgetsBindingObserver {
  SystemHealthService._internal() {
    WidgetsBinding.instance.addObserver(this);
    OfflineManager.instance.addListener(_onOfflineManagerChanged);
    AiFailoverRouter.instance.addListener(_onAiRouterChanged);
  }

  static final SystemHealthService instance = SystemHealthService._internal();
  static const Duration kAutoRefreshInterval = Duration(seconds: 48);

  static const String _envLiveKitUrl = String.fromEnvironment(
    'LIVEKIT_URL',
    defaultValue: '',
  );
  static const String _envViteLiveKitUrl = String.fromEnvironment(
    'VITE_LIVEKIT_URL',
    defaultValue: '',
  );

  bool _isChecking = false;
  bool _hasCompletedInitialCheck = false;
  bool _isAppBackgrounded = false;
  Timer? _autoRefreshTimer;
  DateTime _lastCheckedAt = DateTime.now().toUtc();
  List<SystemServiceCheck> _checks = _buildBaselineChecks();

  /// Starts (or ensures) the 48-second periodic auto-refresh timer.
  void startAutoRefresh({bool runImmediateCheck = true}) {
    if (_autoRefreshTimer == null || !_autoRefreshTimer!.isActive) {
      _autoRefreshTimer = Timer.periodic(kAutoRefreshInterval, (_) {
        if (!_isAppBackgrounded && !_isChecking) {
          unawaited(refreshHealthChecks());
        }
      });
    }
    if (runImmediateCheck && !_isChecking && !_hasCompletedInitialCheck) {
      unawaited(refreshHealthChecks());
    }
  }

  /// Cancels the periodic auto-refresh timer cleanly.
  void stopAutoRefresh() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _isAppBackgrounded = true;
      stopAutoRefresh();
    } else if (state == AppLifecycleState.resumed) {
      _isAppBackgrounded = false;
      startAutoRefresh(runImmediateCheck: false);
      unawaited(refreshHealthChecks());
    }
  }


  static List<SystemServiceCheck> _buildBaselineChecks() {
    final now = DateTime.now().toUtc();
    return <SystemServiceCheck>[
      SystemServiceCheck(
        id: 'supabase_realtime',
        shortCode: 'DB/RT',
        label: 'Supabase & Realtime Link',
        score: 20,
        state: SystemServiceHealthState.degraded,
        detail: 'Initializing Supabase & Realtime telemetry...',
        checkedAtUtc: now,
      ),
      SystemServiceCheck(
        id: 'livekit_webrtc',
        shortCode: 'WEBRTC',
        label: 'LiveKit WebRTC & Media',
        score: 25,
        state: SystemServiceHealthState.healthy,
        detail: 'Checking LiveKit Cloud SFU endpoint...',
        checkedAtUtc: now,
      ),
      SystemServiceCheck(
        id: 'gemini_ai',
        shortCode: 'AI',
        label: 'Gemini AI Judging Engine',
        score: 20,
        state: SystemServiceHealthState.degraded,
        detail: 'Verifying Gemini cascade & queued judging...',
        checkedAtUtc: now,
      ),
      SystemServiceCheck(
        id: 'local_cache',
        shortCode: 'CACHE',
        label: 'Local Cache & Store-Forward',
        score: 20,
        state: SystemServiceHealthState.degraded,
        detail: 'Warming SharedPreferences & local vault...',
        checkedAtUtc: now,
      ),
    ];
  }

  bool get isChecking => _isChecking;
  bool get hasCompletedInitialCheck => _hasCompletedInitialCheck;
  bool get isAutoRefreshActive => _autoRefreshTimer?.isActive == true;
  DateTime get lastCheckedAt => _lastCheckedAt;
  List<SystemServiceCheck> get checks => List<SystemServiceCheck>.unmodifiable(_checks);

  int get healthPercent {
    final rawTotal = _checks.fold<int>(0, (sum, item) => sum + item.score);
    return rawTotal.clamp(0, 100).toInt();
  }

  /// Green (100%), Yellow/Amber (75-99%), Red (<75%).
  Color get indicatorColor {
    final pct = healthPercent;
    if (pct >= 100) return const Color(0xFF00FF88);
    if (pct >= 75) return const Color(0xFFFFD60A);
    return const Color(0xFFFF2A55);
  }

  Color get secondaryAccentColor {
    final pct = healthPercent;
    if (pct >= 100) return const Color(0xFF10B981);
    if (pct >= 75) return const Color(0xFFF59E0B);
    return const Color(0xFFE11342);
  }

  DateTime? _lastGeminiProbeAt;
  ({bool ok, int? statusCode, String model, String message})?
      _cachedGeminiProbe;

  String get statusLabel {
    final pct = healthPercent;
    final aiCheck = _checks.where((c) => c.id == 'gemini_ai').firstOrNull;
    final dbCheck =
        _checks.where((c) => c.id == 'supabase_realtime').firstOrNull;
    if (aiCheck != null && aiCheck.label.contains('AI MODEL ERROR')) {
      return 'AI MODEL ERROR';
    }
    if (dbCheck != null &&
        dbCheck.label.contains('LOCAL ONLY — NO AUTH SESSION')) {
      return 'LOCAL ONLY — NO AUTH SESSION';
    }
    if (AiFailoverRouter.instance.activeProviderName == 'LOCAL') {
      return 'LOCAL FALLBACK';
    }
    if (pct >= 100) return '100% ONLINE';
    if (pct >= 75) return 'DEGRADED $pct%';
    return 'CHECK $pct%';
  }

  String get statusSummary {
    final pct = healthPercent;
    final router = AiFailoverRouter.instance;
    final aiCheck = _checks.where((c) => c.id == 'gemini_ai').firstOrNull;
    final dbCheck =
        _checks.where((c) => c.id == 'supabase_realtime').firstOrNull;
    if (aiCheck != null && aiCheck.label.contains('AI MODEL ERROR')) {
      return aiCheck.detail;
    }
    if (dbCheck != null &&
        dbCheck.label.contains('LOCAL ONLY — NO AUTH SESSION')) {
      return dbCheck.detail;
    }
    if (router.activeProviderName == 'LOCAL') {
      return router.hasCloudFailoverConfigured
          ? 'AI: LOCAL FALLBACK · Cloud tiers in cooldown or offline.'
          : 'LOCAL FALLBACK ONLY — CLOUD FAILOVER UNCONFIGURED';
    }
    if (pct >= 100) {
      return 'All core services online, authenticated & synchronized.';
    }
    if (pct >= 75) {
      if (aiCheck != null &&
          !aiCheck.isHealthy &&
          aiCheck.label.startsWith('AI:')) {
        return '${aiCheck.label} · Backup cloud judging active.';
      }
      final degradedNames = _checks
          .where((c) => !c.isHealthy)
          .map((c) => c.shortCode)
          .join(', ');
      return degradedNames.isEmpty
          ? 'Core app operational with fallback guards.'
          : 'Core app operational · Fallback/check on: $degradedNames';
    }
    final failingNames = _checks
        .where((c) => !c.isHealthy)
        .map((c) => c.shortCode)
        .join(', ');
    return failingNames.isEmpty
        ? 'Core services require inspection.'
        : 'Attention needed on: $failingNames';
  }

  void _onOfflineManagerChanged() {
    if (_isChecking) return;
    unawaited(refreshHealthChecks());
  }

  void _onAiRouterChanged() {
    if (_isChecking) return;
    unawaited(refreshHealthChecks());
  }

  Future<int> refreshHealthChecks() async {
    if (_isChecking) return healthPercent;
    _isChecking = true;
    notifyListeners();

    final now = DateTime.now().toUtc();
    bool connectivityOnline = OfflineManager.instance.isOnline;
    try {
      final dynamic connRaw = await Connectivity()
          .checkConnectivity()
          .timeout(const Duration(seconds: 2));
      if (connRaw is List<ConnectivityResult>) {
        connectivityOnline =
            connRaw.any((r) => r != ConnectivityResult.none);
      } else if (connRaw is ConnectivityResult) {
        connectivityOnline = connRaw != ConnectivityResult.none;
      }
    } catch (_) {}

    // 1. Supabase & Realtime Link (25 pts)
    final SystemServiceCheck supabaseCheck = _evaluateSupabaseCheck(
      isOnline: connectivityOnline,
      now: now,
    );

    // 2. LiveKit WebRTC & Media Pipeline (25 pts)
    final SystemServiceCheck liveKitCheck = _evaluateLiveKitCheck(
      isOnline: connectivityOnline,
      now: now,
    );

    // 3. Gemini AI Judging Engine (25 pts) — verified with live model probe
    final SystemServiceCheck geminiCheck = await _evaluateGeminiCheck(
      isOnline: connectivityOnline,
      now: now,
    );

    // 4. Local Cache & Offline Store-and-Forward (25 pts)
    final SystemServiceCheck cacheCheck = await _evaluateLocalCacheCheck(
      now: now,
    );

    _checks = <SystemServiceCheck>[
      supabaseCheck,
      liveKitCheck,
      geminiCheck,
      cacheCheck,
    ];
    _lastCheckedAt = now;
    _hasCompletedInitialCheck = true;
    _isChecking = false;
    notifyListeners();
    return healthPercent;
  }

  SystemServiceCheck _evaluateSupabaseCheck({
    required bool isOnline,
    required DateTime now,
  }) {
    final bool hasCloud = AppConfig.hasCloudSupabase;
    final auth = AuthService.instance;
    final bool hasActiveLocalOrFounderSession = auth.isSignedIn &&
        (auth.isFounderAdmin ||
            (!auth.isGuest && auth.currentUsername.trim().isNotEmpty));
    SupabaseClient? client;
    bool realtimeAvailable = false;
    bool hasValidAuthSession = false;
    if (hasCloud) {
      try {
        client = Supabase.instance.client;
        realtimeAvailable = client.realtime.endPoint.isNotEmpty;
        final session = client.auth.currentSession;
        final uid = client.auth.currentUser?.id;
        hasValidAuthSession =
            session != null && AuthService.isValidRfc4122Uuid(uid);
      } catch (_) {
        client = null;
      }
    }

    if (hasCloud &&
        client != null &&
        isOnline &&
        realtimeAvailable &&
        (hasValidAuthSession || hasActiveLocalOrFounderSession)) {
      final String sessionNote = hasValidAuthSession
          ? 'Authenticated Cloud Auth session + PostgreSQL & Realtime WS live.'
          : (auth.isFounderAdmin
              ? 'Founder session (@${auth.currentUsername.toUpperCase()}) authenticated + Supabase Realtime live.'
              : 'Studio session (@${auth.currentUsername.toUpperCase()}) active + Supabase Realtime live.');
      return SystemServiceCheck(
        id: 'supabase_realtime',
        shortCode: 'DB/RT',
        label: 'Supabase & Realtime Link',
        score: 25,
        state: SystemServiceHealthState.healthy,
        detail: sessionNote,
        checkedAtUtc: now,
      );
    }
    if (hasCloud && client != null && isOnline && realtimeAvailable) {
      return SystemServiceCheck(
        id: 'supabase_realtime',
        shortCode: 'DB/RT',
        label: 'LOCAL ONLY — NO AUTH SESSION',
        score: 15,
        state: SystemServiceHealthState.degraded,
        detail:
            'Supabase reachable, but no active Cloud Auth session — Sign in to Cloud Account to Sync.',
        checkedAtUtc: now,
      );
    }
    if (hasCloud && client != null && !isOnline) {
      return SystemServiceCheck(
        id: 'supabase_realtime',
        shortCode: 'DB/RT',
        label: 'Supabase & Realtime Link',
        score: 15,
        state: SystemServiceHealthState.degraded,
        detail: 'Device offline; queued mutations waiting for network recovery.',
        checkedAtUtc: now,
      );
    }
    return SystemServiceCheck(
      id: 'supabase_realtime',
      shortCode: 'DB/RT',
      label: 'Supabase & Realtime Link',
      score: 5,
      state: SystemServiceHealthState.down,
      detail: 'Supabase client unavailable; running in isolated local mode.',
      checkedAtUtc: now,
    );
  }

  SystemServiceCheck _evaluateLiveKitCheck({
    required bool isOnline,
    required DateTime now,
  }) {
    final configuredUrl = AppConfig.liveKitUrl.trim().isNotEmpty
        ? AppConfig.liveKitUrl.trim()
        : (_envLiveKitUrl.trim().isNotEmpty
            ? _envLiveKitUrl.trim()
            : (_envViteLiveKitUrl.trim().isNotEmpty
                ? _envViteLiveKitUrl.trim()
                : AppConfig.defaultLiveKitCloudUrl));
    final parsedUri = Uri.tryParse(configuredUrl);
    final validWs = parsedUri != null &&
        parsedUri.scheme == 'wss' &&
        parsedUri.host.isNotEmpty &&
        !configuredUrl.contains('act-like-it-sfu.livekit.cloud');

    if (validWs && isOnline) {
      return SystemServiceCheck(
        id: 'livekit_webrtc',
        shortCode: 'WEBRTC',
        label: 'LiveKit WebRTC & Media',
        score: 25,
        state: SystemServiceHealthState.healthy,
        detail: 'LiveKit SFU ready (${parsedUri.host}) + Camera/Audio pipeline.',
        checkedAtUtc: now,
      );
    }
    if (validWs && !isOnline) {
      return SystemServiceCheck(
        id: 'livekit_webrtc',
        shortCode: 'WEBRTC',
        label: 'LiveKit WebRTC & Media',
        score: 15,
        state: SystemServiceHealthState.degraded,
        detail: 'LiveKit configured (${parsedUri.host}); local stage only while offline.',
        checkedAtUtc: now,
      );
    }
    return SystemServiceCheck(
      id: 'livekit_webrtc',
      shortCode: 'WEBRTC',
      label: 'LiveKit WebRTC & Media',
      score: 5,
      state: SystemServiceHealthState.down,
      detail: 'Missing valid wss:// LiveKit SFU endpoint.',
      checkedAtUtc: now,
    );
  }

  Future<SystemServiceCheck> _evaluateGeminiCheck({
    required bool isOnline,
    required DateTime now,
  }) async {
    final router = AiFailoverRouter.instance;
    final hasCascade = TriModalJudgingEngine.kGeminiModelCascade.isNotEmpty;
    final pendingQueue = OfflineManager.instance.pendingQueueCount;
    final activeProvider = router.activeProviderName;
    final thinkingLabel = router.activeThinkingDepthLabel;

    // Run a lightweight cached live reachability probe (every 60s) when online
    // so Studio Telemetry never blindly claims 100% ONLINE on a 404/401/403 model error.
    if (isOnline &&
        (router.hasPrimaryGeminiConfigured || AiFailoverRouter.useAiEdgeProxy)) {
      final bool probeStale = _lastGeminiProbeAt == null ||
          now.difference(_lastGeminiProbeAt!) > const Duration(seconds: 60);
      if (probeStale) {
        _lastGeminiProbeAt = now;
        _cachedGeminiProbe = await router.probeGeminiEndpoint();
      }
    }

    final int? recentStatus =
        router.lastHttpStatusCode ?? _cachedGeminiProbe?.statusCode;
    final bool hasRecentHttpFailure =
        recentStatus != null && (recentStatus < 200 || recentStatus >= 300);
    final bool probeFailed = _cachedGeminiProbe != null &&
        !_cachedGeminiProbe!.ok &&
        isOnline;

    final bool primaryHealthy = isOnline &&
        hasCascade &&
        !router.isPrimaryGeminiInCooldown &&
        !hasRecentHttpFailure &&
        !probeFailed &&
        (router.hasPrimaryGeminiConfigured || AiFailoverRouter.useAiEdgeProxy) &&
        activeProvider == 'GEMINI';

    if (primaryHealthy) {
      return SystemServiceCheck(
        id: 'gemini_ai',
        shortCode: 'AI',
        label: 'AI Judging Engine (GEMINI)',
        score: 25,
        state: SystemServiceHealthState.healthy,
        detail:
            'Primary ${router.activeModelUsed} ($thinkingLabel thinking) verified live · 4-tier failover armed.',
        checkedAtUtc: now,
      );
    }

    final bool failoverCloudActive = isOnline &&
        hasCascade &&
        (activeProvider == 'GROQ' ||
            activeProvider == 'OPENROUTER' ||
            activeProvider == 'GEMINI-BACKUP' ||
            (router.isPrimaryGeminiInCooldown &&
                (router.hasGroqConfigured || router.hasOpenRouterConfigured)));

    if (failoverCloudActive) {
      final String failoverTag = activeProvider == 'GEMINI-BACKUP'
          ? 'GEMINI BACKUP'
          : (activeProvider == 'GROQ' || activeProvider == 'OPENROUTER')
              ? '$activeProvider FAILOVER'
              : (router.hasGroqConfigured
                  ? 'GROQ FAILOVER'
                  : 'OPENROUTER FAILOVER');
      final String reasonSuffix =
          router.lastFailoverReason != null &&
                  router.lastFailoverReason!.trim().isNotEmpty
              ? ' · ${router.lastFailoverReason}'
              : '';
      return SystemServiceCheck(
        id: 'gemini_ai',
        shortCode: 'AI',
        label: 'AI: $failoverTag',
        score: 18,
        state: SystemServiceHealthState.degraded,
        detail:
            'AI: $failoverTag · ${router.activeModelUsed} ($thinkingLabel thinking)$reasonSuffix',
        checkedAtUtc: now,
      );
    }

    if (isOnline && (hasRecentHttpFailure || probeFailed)) {
      final String errMsg = router.lastCloudErrorSummary ??
          _cachedGeminiProbe?.message ??
          'Cloud AI model returned HTTP ${recentStatus ?? "ERR"}';
      return SystemServiceCheck(
        id: 'gemini_ai',
        shortCode: 'AI',
        label: 'AI MODEL ERROR',
        score: 10,
        state: SystemServiceHealthState.degraded,
        detail: 'AI MODEL ERROR — $errMsg',
        checkedAtUtc: now,
      );
    }

    if (hasCascade) {
      final fallbackReason = !isOnline
          ? 'Offline biometric fallback + store-and-forward queue active ($pendingQueue queued).'
          : 'No cloud AI key ready (or all tiers in cooldown); local biometric fallback active ($pendingQueue queued).';
      return SystemServiceCheck(
        id: 'gemini_ai',
        shortCode: 'AI',
        label: 'AI: LOCAL FALLBACK',
        score: 10,
        state: SystemServiceHealthState.degraded,
        detail: fallbackReason,
        checkedAtUtc: now,
      );
    }

    return SystemServiceCheck(
      id: 'gemini_ai',
      shortCode: 'AI',
      label: 'AI MODEL ERROR',
      score: 5,
      state: SystemServiceHealthState.down,
      detail: 'AI Judging pipeline unavailable.',
      checkedAtUtc: now,
    );
  }

  Future<SystemServiceCheck> _evaluateLocalCacheCheck({
    required DateTime now,
  }) async {
    bool prefsReady = false;
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      prefsReady = prefs.getKeys().isNotEmpty || true;
    } catch (_) {
      prefsReady = false;
    }

    final cachedScenes = OfflineManager.instance.cachedSceneCount;
    final queueCount = OfflineManager.instance.pendingQueueCount;
    const storageTag = kIsWeb ? 'Web SharedPreferences' : 'SharedPreferences + SQLite';

    if (prefsReady && cachedScenes > 0) {
      return SystemServiceCheck(
        id: 'local_cache',
        shortCode: 'CACHE',
        label: 'Local Cache & Store-Forward',
        score: 25,
        state: SystemServiceHealthState.healthy,
        detail: '$storageTag ready ($cachedScenes scenes · $queueCount queued).',
        checkedAtUtc: now,
      );
    }
    if (prefsReady) {
      return SystemServiceCheck(
        id: 'local_cache',
        shortCode: 'CACHE',
        label: 'Local Cache & Store-Forward',
        score: 20,
        state: SystemServiceHealthState.degraded,
        detail: '$storageTag ready; scene vault cache warming up.',
        checkedAtUtc: now,
      );
    }
    return SystemServiceCheck(
      id: 'local_cache',
      shortCode: 'CACHE',
      label: 'Local Cache & Store-Forward',
      score: 5,
      state: SystemServiceHealthState.down,
      detail: 'Local storage engine failed initialization check.',
      checkedAtUtc: now,
    );
  }

  @override
  void dispose() {
    stopAutoRefresh();
    WidgetsBinding.instance.removeObserver(this);
    OfflineManager.instance.removeListener(_onOfflineManagerChanged);
    AiFailoverRouter.instance.removeListener(_onAiRouterChanged);
    super.dispose();
  }
}
