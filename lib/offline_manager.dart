import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:camera/camera.dart' as hw_cam;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'main.dart';
import 'lobby.dart';
import 'judging_engine.dart';
import 'services/ai_failover_router.dart';
import 'services/hardware_profile_service.dart';
import 'ui/game_settings_modal.dart';

/// Represents a queued offline Pass-and-Play performance waiting for an active
/// internet connection so Gemini AI can finalize the Tri-Modal score.
class QueuedOfflinePerformance {
  final String id;
  final String performerName;
  final String categoryKey;
  final ScenePrompt scene;
  final String localVideoPath;
  final List<int> peerRatings1To10;
  final double peerScore100;
  final double socialScore100;
  final String status; // 'queued_offline' | 'processing_ai' | 'finalized'
  final double? finalizedAiScore;
  final double? finalizedCompositeScore;
  final String? finalizedCritique;
  final Map<String, dynamic>? facialTelemetrySummary;
  final Map<String, dynamic>? audioProsodySummary;
  final Map<String, dynamic>? finalizedReportJson;
  final DateTime createdAt;

  const QueuedOfflinePerformance({
    required this.id,
    required this.performerName,
    required this.categoryKey,
    required this.scene,
    required this.localVideoPath,
    required this.peerRatings1To10,
    required this.peerScore100,
    required this.socialScore100,
    required this.status,
    this.finalizedAiScore,
    this.finalizedCompositeScore,
    this.finalizedCritique,
    this.facialTelemetrySummary,
    this.audioProsodySummary,
    this.finalizedReportJson,
    required this.createdAt,
  });

  QueuedOfflinePerformance copyWith({
    String? status,
    double? finalizedAiScore,
    double? finalizedCompositeScore,
    String? finalizedCritique,
    Map<String, dynamic>? facialTelemetrySummary,
    Map<String, dynamic>? audioProsodySummary,
    Map<String, dynamic>? finalizedReportJson,
  }) {
    return QueuedOfflinePerformance(
      id: id,
      performerName: performerName,
      categoryKey: categoryKey,
      scene: scene,
      localVideoPath: localVideoPath,
      peerRatings1To10: peerRatings1To10,
      peerScore100: peerScore100,
      socialScore100: socialScore100,
      status: status ?? this.status,
      finalizedAiScore: finalizedAiScore ?? this.finalizedAiScore,
      finalizedCompositeScore:
          finalizedCompositeScore ?? this.finalizedCompositeScore,
      finalizedCritique: finalizedCritique ?? this.finalizedCritique,
      facialTelemetrySummary:
          facialTelemetrySummary ?? this.facialTelemetrySummary,
      audioProsodySummary: audioProsodySummary ?? this.audioProsodySummary,
      finalizedReportJson: finalizedReportJson ?? this.finalizedReportJson,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'performer_name': performerName,
        'category_key': categoryKey,
        'scene': scene.toJson(),
        'local_video_path': localVideoPath,
        'peer_ratings_1_to_10': peerRatings1To10,
        'peer_score_100': peerScore100,
        'social_score_100': socialScore100,
        'status': status,
        'finalized_ai_score': finalizedAiScore,
        'finalized_composite_score': finalizedCompositeScore,
        'finalized_critique': finalizedCritique,
        if (facialTelemetrySummary != null)
          'facial_telemetry_summary': facialTelemetrySummary,
        if (audioProsodySummary != null)
          'audio_prosody_summary': audioProsodySummary,
        if (finalizedReportJson != null)
          'finalized_report_json': finalizedReportJson,
        'created_at': createdAt.toIso8601String(),
      };

  factory QueuedOfflinePerformance.fromJson(Map<String, dynamic> json) {
    final rawRatings = (json['peer_ratings_1_to_10'] as List?) ?? const [9];
    final rawTelemetry = json['facial_telemetry_summary'];
    final rawAudioProsody = json['audio_prosody_summary'];
    final rawFinalReport = json['finalized_report_json'];
    return QueuedOfflinePerformance(
      id: json['id']?.toString() ?? '',
      performerName: json['performer_name']?.toString() ?? 'Local Party Actor',
      categoryKey:
          json['category_key']?.toString() ?? SceneCategory.era1970To1999.key,
      scene: ScenePrompt.fromJson(
        Map<String, dynamic>.from((json['scene'] as Map?) ?? const {}),
      ),
      localVideoPath: json['local_video_path']?.toString() ?? '',
      peerRatings1To10: rawRatings.map((e) => (e as num).toInt()).toList(),
      peerScore100: (json['peer_score_100'] as num?)?.toDouble() ?? 90.0,
      socialScore100: (json['social_score_100'] as num?)?.toDouble() ?? 75.0,
      status: json['status']?.toString() ?? 'queued_offline',
      finalizedAiScore: (json['finalized_ai_score'] as num?)?.toDouble(),
      finalizedCompositeScore:
          (json['finalized_composite_score'] as num?)?.toDouble(),
      finalizedCritique: json['finalized_critique']?.toString(),
      facialTelemetrySummary: rawTelemetry is Map
          ? Map<String, dynamic>.from(rawTelemetry)
          : null,
      audioProsodySummary: rawAudioProsody is Map
          ? Map<String, dynamic>.from(rawAudioProsody)
          : null,
      finalizedReportJson: rawFinalReport is Map
          ? Map<String, dynamic>.from(rawFinalReport)
          : null,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// Represents a Match History & Win Tracking record for `public.match_history`,
/// supporting both online Supabase persistence and offline Pass-and-Play queuing.
class MatchHistoryRecord {
  final String id;
  final String playerId;
  final String? sceneId;
  final String sceneTitle;
  final String filmOrSeries;
  final double aiScore;
  final double peerScore;
  final double socialScore;
  final double finalScore;
  final bool isWin;
  final bool syncedToSupabase;
  final DateTime createdAt;

  const MatchHistoryRecord({
    required this.id,
    required this.playerId,
    this.sceneId,
    required this.sceneTitle,
    required this.filmOrSeries,
    required this.aiScore,
    required this.peerScore,
    required this.socialScore,
    required this.finalScore,
    required this.isWin,
    required this.syncedToSupabase,
    required this.createdAt,
  });

  MatchHistoryRecord copyWith({
    bool? syncedToSupabase,
    double? aiScore,
    double? finalScore,
    bool? isWin,
  }) {
    return MatchHistoryRecord(
      id: id,
      playerId: playerId,
      sceneId: sceneId,
      sceneTitle: sceneTitle,
      filmOrSeries: filmOrSeries,
      aiScore: aiScore ?? this.aiScore,
      peerScore: peerScore,
      socialScore: socialScore,
      finalScore: finalScore ?? this.finalScore,
      isWin: isWin ?? this.isWin,
      syncedToSupabase: syncedToSupabase ?? this.syncedToSupabase,
      createdAt: createdAt,
    );
  }

  /// Payload formatted for `public.match_history` insert on Supabase.
  Map<String, dynamic> toSupabaseInsertRow(
    String resolvedPlayerUuid, {
    bool includeExtendedColumns = true,
  }) {
    final bool validSceneUuid = sceneId != null &&
        RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(sceneId!);
    return <String, dynamic>{
      'player_id': resolvedPlayerUuid,
      if (validSceneUuid) 'scene_id': sceneId,
      if (includeExtendedColumns) 'scene_title': sceneTitle,
      'ai_score': double.parse(aiScore.toStringAsFixed(2)),
      'peer_score': double.parse(peerScore.toStringAsFixed(2)),
      'social_score': double.parse(socialScore.toStringAsFixed(2)),
      'final_score': double.parse(finalScore.toStringAsFixed(2)),
      'is_win': isWin,
      if (includeExtendedColumns) 'academy_winner': isWin,
      'created_at': createdAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'player_id': playerId,
        'scene_id': sceneId,
        'scene_title': sceneTitle,
        'film_or_series': filmOrSeries,
        'ai_score': aiScore,
        'peer_score': peerScore,
        'social_score': socialScore,
        'final_score': finalScore,
        'is_win': isWin,
        'synced_to_supabase': syncedToSupabase,
        'created_at': createdAt.toIso8601String(),
      };

  factory MatchHistoryRecord.fromJson(Map<String, dynamic> json) {
    final nestedScene = json['scenes'] is Map
        ? Map<String, dynamic>.from(json['scenes'] as Map)
        : null;
    return MatchHistoryRecord(
      id: json['id']?.toString() ??
          'mh_${DateTime.now().millisecondsSinceEpoch}',
      playerId: json['player_id']?.toString() ?? 'local-s26-actor',
      sceneId: json['scene_id']?.toString(),
      sceneTitle: json['scene_title']?.toString() ??
          nestedScene?['title']?.toString() ??
          'Stage Performance',
      filmOrSeries: json['film_or_series']?.toString() ??
          nestedScene?['category']?.toString() ??
          'Act Like It Vault',
      aiScore: (json['ai_score'] as num?)?.toDouble() ?? 0.0,
      peerScore: (json['peer_score'] as num?)?.toDouble() ?? 0.0,
      socialScore: (json['social_score'] as num?)?.toDouble() ?? 0.0,
      finalScore: (json['final_score'] as num?)?.toDouble() ?? 0.0,
      isWin: json['is_win'] == true,
      syncedToSupabase: json['synced_to_supabase'] == true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

/// "Store & Forward" Offline Manager for Act Like It:
/// 1. Local Scene Caching (`shared_preferences`) from Supabase `public.scenes`.
/// 2. Local temporary directory MP4 clip persistence (`path_provider`).
/// 3. Background Gemini AI Judging Queue with `connectivity_plus` auto-reconnection.
class OfflineManager extends ChangeNotifier {
  static final OfflineManager instance = OfflineManager._internal();

  static const String _kCachedScenesPrefsKey = 'offline_cached_scene_packs_v2';
  static const String _kCachedLateNightPrefsKey =
      'offline_cached_late_night_v2';
  static const String _kCachedScenesTimestampKey =
      'offline_cached_scene_packs_ts_v2';
  static const String _kQueuedPerformancesPrefsKey =
      'offline_gemini_ai_queue_v1';
  static const String _kMatchHistoryQueuePrefsKey =
      'offline_match_history_log_v1';

  static const List<String> kGeminiModelFallbackOrder =
      TriModalJudgingEngine.kGeminiModelFallbackOrder;

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Database? _sqliteDb;

  Future<void>? _initFuture;
  bool _isInitialized = false;
  bool _isOnline = true;
  bool _isCachingScenes = false;
  bool _isProcessingQueue = false;
  int _cachedSceneCount = 0;
  DateTime? _lastCacheSyncAt;
  String? _lastMatchHistorySyncError;
  final Map<String, List<ScenePrompt>> _cachedPacksByCategory = {};
  final List<ScenePrompt> _cachedLateNightScenes = [];
  final List<QueuedOfflinePerformance> _queue = [];
  final List<MatchHistoryRecord> _matchHistoryLog = [];
  final StreamController<QueuedOfflinePerformance> _finalizedTakeController =
      StreamController<QueuedOfflinePerformance>.broadcast();

  OfflineManager._internal();

  bool get isOnline => _isOnline;
  bool get isCachingScenes => _isCachingScenes;
  bool get isProcessingQueue => _isProcessingQueue;
  int get cachedSceneCount => _cachedSceneCount;
  DateTime? get lastCacheSyncAt => _lastCacheSyncAt;
  String? get lastMatchHistorySyncError => _lastMatchHistorySyncError;
  List<QueuedOfflinePerformance> get queue => List.unmodifiable(_queue);
  Stream<QueuedOfflinePerformance> get onQueuedTakeFinalized =>
      _finalizedTakeController.stream;
  List<MatchHistoryRecord> get matchHistoryLog =>
      List.unmodifiable(_matchHistoryLog);

  void recordMatchHistorySyncDiagnostic(String? error) {
    _lastMatchHistorySyncError =
        (error != null && error.trim().isNotEmpty) ? error.trim() : null;
    notifyListeners();
  }

  int get pendingQueueCount =>
      _queue.where((item) => item.status != 'finalized').length;

  int get pendingMatchHistorySyncCount =>
      _matchHistoryLog.where((item) => !item.syncedToSupabase).length;

  int get totalCareerWins =>
      _matchHistoryLog.where((item) => item.isWin).length;

  double get averageFinalScore {
    if (_matchHistoryLog.isEmpty) return 0.0;
    final total =
        _matchHistoryLog.fold<double>(0.0, (sum, r) => sum + r.finalScore);
    return total / _matchHistoryLog.length;
  }

  double get averageAiScore {
    if (_matchHistoryLog.isEmpty) return 0.0;
    final total =
        _matchHistoryLog.fold<double>(0.0, (sum, r) => sum + r.aiScore);
    return total / _matchHistoryLog.length;
  }

  double get averagePeerScore {
    if (_matchHistoryLog.isEmpty) return 0.0;
    final total =
        _matchHistoryLog.fold<double>(0.0, (sum, r) => sum + r.peerScore);
    return total / _matchHistoryLog.length;
  }

  /// Initializes local cache, loads queued performances, and subscribes to
  /// `connectivity_plus` network state changes for automatic Store & Forward syncing.
  /// Uses a memoized `_initFuture` lock so concurrent callers never race while
  /// awaiting SharedPreferences, sqflite (`if (!kIsWeb)`), or connectivity checks.
  Future<void> ensureInitialized() {
    if (_isInitialized) return Future<void>.value();
    return _initFuture ??= _performInitialization();
  }

  Future<void> _initSqliteDatabaseIfSupported() async {
    if (kIsWeb) return;
    try {
      final dbPath = await getDatabasesPath();
      _sqliteDb = await openDatabase(
        '$dbPath/act_like_it_offline_cache.db',
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE IF NOT EXISTS offline_kv_store (cache_key TEXT PRIMARY KEY, payload TEXT, updated_at TEXT)',
          );
        },
      );
    } catch (_) {
      _sqliteDb = null;
    }
  }

  Future<void> _writeSqliteOrPrefs(
    SharedPreferences prefs,
    String key,
    String value,
  ) async {
    await prefs.setString(key, value);
    if (!kIsWeb && _sqliteDb != null) {
      try {
        await _sqliteDb!.insert(
          'offline_kv_store',
          <String, Object?>{
            'cache_key': key,
            'payload': value,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (_) {}
    }
  }

  Future<String?> _readSqliteOrPrefs(
    SharedPreferences prefs,
    String key,
  ) async {
    if (!kIsWeb && _sqliteDb != null) {
      try {
        final rows = await _sqliteDb!.query(
          'offline_kv_store',
          columns: <String>['payload'],
          where: 'cache_key = ?',
          whereArgs: <Object?>[key],
          limit: 1,
        );
        if (rows.isNotEmpty && rows.first['payload'] is String) {
          return rows.first['payload'] as String;
        }
      } catch (_) {}
    }
    return prefs.getString(key);
  }

  Future<void> _performInitialization() async {
    try {
      await _initSqliteDatabaseIfSupported();
      await _loadCachedScenePacksFromPrefs();
      await _loadQueueFromPrefs();
      await _loadMatchHistoryFromPrefs();

      try {
        final List<ConnectivityResult> initialResults =
            await _connectivity.checkConnectivity();
        _isOnline = _evaluateConnectivityOnline(initialResults);
      } catch (_) {
        _isOnline = true;
      }

      await _connectivitySubscription?.cancel();
      _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
        (List<ConnectivityResult> results) async {
          final nowOnline = _evaluateConnectivityOnline(results);
          final wasOffline = !_isOnline;
          _isOnline = nowOnline;
          notifyListeners();

          // Store & Forward trigger: once active internet connection is detected,
          // automatically process queued videos through the Gemini AI API and
          // push unsynced match_history records to Supabase.
          if (nowOnline &&
              (wasOffline ||
                  pendingQueueCount > 0 ||
                  pendingMatchHistorySyncCount > 0)) {
            await processQueuedPerformancesWithGemini();
            await syncPendingMatchHistoryToSupabase();
          }
        },
      );

      _isInitialized = true;

      if (_isOnline) {
        if (pendingQueueCount > 0) {
          unawaited(processQueuedPerformancesWithGemini());
        }
        if (pendingMatchHistorySyncCount > 0) {
          unawaited(syncPendingMatchHistoryToSupabase());
        }
      }
      notifyListeners();
    } catch (e) {
      _initFuture = null;
      rethrow;
    }
  }

  /// Evaluates connectivity status from `connectivity_plus: ^7.3.0`,
  /// supporting both `List<ConnectivityResult>` and single `ConnectivityResult` emissions.
  bool _evaluateConnectivityOnline(dynamic raw) {
    if (raw == null) return false;
    if (raw is List) {
      if (raw.isEmpty) return false;
      return !raw.contains(ConnectivityResult.none) ||
          raw.any((r) => r != ConnectivityResult.none);
    }
    if (raw is ConnectivityResult) {
      return raw != ConnectivityResult.none;
    }
    return true;
  }

  // --------------------------------------------------------------------------
  // 1. LOCAL SCENE CACHING (Supabase -> SQLite & SharedPreferences)
  // --------------------------------------------------------------------------

  Future<void> _loadCachedScenePacksFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final rawJson = await _readSqliteOrPrefs(prefs, _kCachedScenesPrefsKey);
    final rawLateNightJson =
        await _readSqliteOrPrefs(prefs, _kCachedLateNightPrefsKey);
    final rawTs = await _readSqliteOrPrefs(prefs, _kCachedScenesTimestampKey);

    if (rawTs != null) {
      _lastCacheSyncAt = DateTime.tryParse(rawTs);
    }

    _cachedPacksByCategory.clear();
    _cachedLateNightScenes.clear();
    int count = 0;

    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          final list = (entry.value as List)
              .map(
                (item) =>
                    ScenePrompt.fromJson(Map<String, dynamic>.from(item as Map)),
              )
              .toList();
          _cachedPacksByCategory[entry.key] = list;
          count += list.length;
        }
      } catch (_) {}
    }

    // Seed local cache from built-in 90-scene vault if no pack has been cached yet
    if (count < 90) {
      _cachedPacksByCategory.clear();
      count = 0;
      for (final entry in kBuiltInSceneVault.entries) {
        _cachedPacksByCategory[entry.key.key] = List.of(entry.value);
        count += entry.value.length;
      }
    }

    if (rawLateNightJson != null && rawLateNightJson.isNotEmpty) {
      try {
        final list = (jsonDecode(rawLateNightJson) as List)
            .map(
              (item) =>
                  ScenePrompt.fromJson(Map<String, dynamic>.from(item as Map)),
            )
            .toList();
        _cachedLateNightScenes.addAll(list);
      } catch (_) {}
    }

    if (_cachedLateNightScenes.length < kLateNightAfterHoursScenes.length) {
      _cachedLateNightScenes
        ..clear()
        ..addAll(kLateNightAfterHoursScenes);
    }

    _cachedSceneCount = count + _cachedLateNightScenes.length;
  }

  /// Downloads Scene Packs (`title`, `script_excerpt`, `duet_lead_a`, `duet_lead_b`, `target_emotion`, etc.)
  /// from Supabase `public.scenes` and `public.scenes_late_night_after_hours` while online
  /// and caches all 100 scenes into SQLite + `SharedPreferences` for offline play.
  Future<int> downloadAndCacheScenePacks() async {
    await ensureInitialized();
    _isCachingScenes = true;
    notifyListeners();

    try {
      final Map<String, List<ScenePrompt>> packs = {};
      for (final category in SceneCategory.values) {
        packs[category.key] = List.of(
          kBuiltInSceneVault[category] ??
              kBuiltInSceneVault[SceneCategory.era1970To1999]!,
        );
      }
      List<ScenePrompt> lateNightScenes = List.of(kLateNightAfterHoursScenes);

      final client = supabaseOrNull;
      if (client != null && _isOnline) {
        try {
          final rows = await client
              .from('scenes')
              .select()
              .eq('is_late_night', false);

          if (rows.isNotEmpty) {
            final Map<String, List<ScenePrompt>> remotePacks = {};
            for (final rawRow in rows) {
              final map = Map<String, dynamic>.from(rawRow as Map);
              final categoryLabel = map['category']?.toString() ?? '';
              final category = SceneCategory.fromKey(categoryLabel);
              final prompt = ScenePrompt.fromJson(map);
              remotePacks.putIfAbsent(category.key, () => []).add(prompt);
            }
            for (final entry in remotePacks.entries) {
              if (entry.value.isNotEmpty) {
                packs[entry.key] = entry.value;
              }
            }
          }
        } catch (_) {
          // Keep built-in 90-scene fallback packs if Supabase table is unreachable
        }

        try {
          final lnRows =
              await client.from('scenes_late_night_after_hours').select();
          if (lnRows.isNotEmpty) {
            lateNightScenes = lnRows
                .map((r) => ScenePrompt.fromJson(Map<String, dynamic>.from(r)))
                .toList();
          }
        } catch (_) {}
      }

      _cachedPacksByCategory
        ..clear()
        ..addAll(packs);
      _cachedLateNightScenes
        ..clear()
        ..addAll(lateNightScenes);

      int totalCached = 0;
      final serializedMap = <String, dynamic>{};
      for (final entry in _cachedPacksByCategory.entries) {
        totalCached += entry.value.length;
        serializedMap[entry.key] =
            entry.value.map((scene) => scene.toJson()).toList();
      }
      totalCached += _cachedLateNightScenes.length;

      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().toUtc();
      await _writeSqliteOrPrefs(
        prefs,
        _kCachedScenesPrefsKey,
        jsonEncode(serializedMap),
      );
      await _writeSqliteOrPrefs(
        prefs,
        _kCachedLateNightPrefsKey,
        jsonEncode(_cachedLateNightScenes.map((s) => s.toJson()).toList()),
      );
      await _writeSqliteOrPrefs(
        prefs,
        _kCachedScenesTimestampKey,
        now.toIso8601String(),
      );

      _cachedSceneCount = totalCached;
      _lastCacheSyncAt = now;
      return totalCached;
    } finally {
      _isCachingScenes = false;
      notifyListeners();
    }
  }

  /// Returns cached Scene Prompts for the given [category] during offline play.
  List<ScenePrompt> getCachedScenesForCategory(SceneCategory category) {
    final cached = _cachedPacksByCategory[category.key];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    return kBuiltInSceneVault[category] ??
        kBuiltInSceneVault[SceneCategory.era1970To1999]!;
  }

  /// Returns the 10 age-gated 18+ After-Hours scenes (`scenes_late_night_after_hours`).
  List<ScenePrompt> getLateNightAfterHoursScenes() {
    if (_cachedLateNightScenes.isNotEmpty) {
      return List.unmodifiable(_cachedLateNightScenes);
    }
    return kLateNightAfterHoursScenes;
  }

  ScenePrompt drawRandomCachedScene(SceneCategory category) {
    final list = getCachedScenesForCategory(category);
    if (list.isEmpty) {
      return kBuiltInSceneVault[SceneCategory.era1970To1999]!.first;
    }
    Random rng;
    try {
      rng = Random.secure();
    } catch (_) {
      rng = Random();
    }
    return list[rng.nextInt(list.length)];
  }

  // --------------------------------------------------------------------------
  // 2. PASS-AND-PLAY LOCAL TEMPORARY VIDEO STORAGE (`path_provider`)
  // --------------------------------------------------------------------------

  /// Saves a recorded 30-second Pass-and-Play performance clip into the device's
  /// local temporary directory (`getTemporaryDirectory()`) for local peer loop
  /// playback and queued Gemini AI evaluation.
  Future<String> saveLocalOfflineClipToTempDir({
    required String sourceFilePath,
    required String performerName,
  }) async {
    final safeActor =
        performerName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_').toLowerCase();
    if (kIsWeb) {
      return sourceFilePath.isNotEmpty
          ? sourceFilePath
          : 'web_take_${safeActor}_${DateTime.now().millisecondsSinceEpoch}.mp4';
    }
    final tempDir = await getTemporaryDirectory();
    final partyDir = Directory('${tempDir.path}/offline_party_takes');
    if (!partyDir.existsSync()) {
      await partyDir.create(recursive: true);
    }

    final targetPath =
        '${partyDir.path}/take_${safeActor}_${DateTime.now().millisecondsSinceEpoch}.mp4';

    final sourceFile = File(sourceFilePath);
    if (sourceFile.existsSync()) {
      final copied = await sourceFile.copy(targetPath);
      return copied.path;
    }
    return targetPath;
  }

  // --------------------------------------------------------------------------
  // 2B. HARDWARE-TIERED 4K / QHD+ HERO BACKGROUND LOADER & LOCAL CACHE
  // --------------------------------------------------------------------------

  static const String kHighDpiHeroCdnBaseUrl = String.fromEnvironment(
    'ACT_LIKE_IT_HERO_CDN_URL',
    defaultValue: '',
  );
  static final Map<String, bool> _heroAssetExistsCache = <String, bool>{};
  static final Set<String> _inFlightHeroDownloads = <String>{};

  Future<bool> _heroBundleAssetExists(String assetPath) async {
    final bool? cached = _heroAssetExistsCache[assetPath];
    if (cached != null) return cached;
    try {
      await rootBundle.load(assetPath);
      _heroAssetExistsCache[assetPath] = true;
      return true;
    } catch (_) {
      _heroAssetExistsCache[assetPath] = false;
      return false;
    }
  }

  /// Checks for a bundled or locally cached `_4k.mp4` / `_qhd.mp4` hero loop on
  /// Ultra / high-DPI devices (`devicePixelRatio >= 3.0`) and Desktop Web.
  /// Always returns `null` cleanly if none is available so the caller falls back
  /// seamlessly to the bundled `.mp4` + high-DPI `.webp` poster with zero flash.
  Future<VideoPlayerController?> createHighDpiHeroVideoController({
    required String baseAssetPath,
    required double devicePixelRatio,
  }) async {
    final hw = HardwareProfileService.instance;
    if (!hw.shouldPreferHighDpiHeroVideo(devicePixelRatio)) {
      return null;
    }
    final List<String> candidates = hw.candidateHighDpiAssetPaths(baseAssetPath);
    if (candidates.isEmpty) return null;

    // 1. Prefer bundled `_4k.mp4` / `_qhd.mp4` in `assets/dashboard/loops/` if present.
    for (final String candidateAsset in candidates) {
      if (await _heroBundleAssetExists(candidateAsset)) {
        return VideoPlayerController.asset(
          candidateAsset,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
      }
    }

    // 2. Check local disk cache on native platforms (populated from optional CDN bucket).
    if (!kIsWeb) {
      try {
        final Directory tempDir = await getTemporaryDirectory();
        final Directory cacheDir = Directory('${tempDir.path}/hero_hd_cache');
        for (final String candidateAsset in candidates) {
          final String fileName = candidateAsset.split('/').last;
          final File cachedFile = File('${cacheDir.path}/$fileName');
          if (cachedFile.existsSync() && cachedFile.lengthSync() > 4096) {
            return VideoPlayerController.file(
              cachedFile,
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
          }
        }
        // Opportunistically warm the local 4K/QHD cache in background when CDN is configured.
        if (kHighDpiHeroCdnBaseUrl.isNotEmpty) {
          unawaited(_prefetchHighDpiHeroToDisk(candidates.first, cacheDir));
        }
      } catch (_) {}
    } else if (kHighDpiHeroCdnBaseUrl.isNotEmpty) {
      final String fileName = candidates.first.split('/').last;
      final String base = kHighDpiHeroCdnBaseUrl.endsWith('/')
          ? kHighDpiHeroCdnBaseUrl.substring(0, kHighDpiHeroCdnBaseUrl.length - 1)
          : kHighDpiHeroCdnBaseUrl;
      return VideoPlayerController.networkUrl(
        Uri.parse('$base/$fileName'),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
    }

    return null;
  }

  Future<void> _prefetchHighDpiHeroToDisk(
    String candidateAsset,
    Directory cacheDir,
  ) async {
    if (kIsWeb || kHighDpiHeroCdnBaseUrl.isEmpty) return;
    final String fileName = candidateAsset.split('/').last;
    if (!_inFlightHeroDownloads.add(fileName)) return;
    HttpClient? client;
    try {
      if (!cacheDir.existsSync()) {
        await cacheDir.create(recursive: true);
      }
      final String base = kHighDpiHeroCdnBaseUrl.endsWith('/')
          ? kHighDpiHeroCdnBaseUrl.substring(0, kHighDpiHeroCdnBaseUrl.length - 1)
          : kHighDpiHeroCdnBaseUrl;
      client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final HttpClientRequest req =
          await client.getUrl(Uri.parse('$base/$fileName'));
      final HttpClientResponse res =
          await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final File tmpFile = File('${cacheDir.path}/$fileName.part');
        final IOSink sink = tmpFile.openWrite();
        await res.pipe(sink);
        await sink.close();
        if (tmpFile.existsSync() && tmpFile.lengthSync() > 4096) {
          await tmpFile.rename('${cacheDir.path}/$fileName');
        } else if (tmpFile.existsSync()) {
          await tmpFile.delete();
        }
      }
    } catch (_) {
    } finally {
      client?.close(force: true);
      _inFlightHeroDownloads.remove(fileName);
    }
  }

  // --------------------------------------------------------------------------
  // 3. QUEUED GEMINI AI JUDGING (Store & Forward Background Queue)
  // --------------------------------------------------------------------------

  Future<void> _loadQueueFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList =
        await _readSqliteOrPrefs(prefs, _kQueuedPerformancesPrefsKey);
    _queue.clear();
    if (rawList == null || rawList.isEmpty) return;

    try {
      final decoded = jsonDecode(rawList) as List;
      for (final item in decoded) {
        _queue.add(
          QueuedOfflinePerformance.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _persistQueueToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_queue.map((e) => e.toJson()).toList());
    await _writeSqliteOrPrefs(prefs, _kQueuedPerformancesPrefsKey, encoded);
  }

  double _computeNormalizedCompositeScore({
    required double aiScore,
    required double peerScore,
    required double socialScore,
  }) {
    final cfg = GameSettingsModal.latestConfig;
    if (cfg.isAiOnlyMode) {
      return aiScore.clamp(0.0, 100.0).toDouble();
    }
    final double aiW = cfg.normalizedAiWeightFraction;
    final double peerW = cfg.normalizedPeerWeightFraction;
    final double socialW = cfg.normalizedSocialWeightFraction;
    return ((aiScore * aiW) + (peerScore * peerW) + (socialScore * socialW))
        .clamp(0.0, 100.0)
        .toDouble();
  }

  /// Enqueues an offline performance (local video path + 1-10 peer scores +
  /// 4-channel facial/audio telemetry) into local storage. If connectivity is
  /// active, immediately processes the queue.
  Future<QueuedOfflinePerformance> enqueueOfflinePerformance({
    required String performerName,
    required SceneCategory category,
    required ScenePrompt scene,
    required String localVideoPath,
    required List<int> peerRatings1To10,
    double socialScore100 = 75.0,
    Map<String, dynamic>? facialTelemetrySummary,
    Map<String, dynamic>? audioProsodySummary,
  }) async {
    await ensureInitialized();

    final normalizedRatings =
        peerRatings1To10.isEmpty ? const [9] : peerRatings1To10;
    final avg1To10 = normalizedRatings.fold<int>(0, (a, b) => a + b) /
        normalizedRatings.length;
    final double peerScore100 = (avg1To10 * 10.0).clamp(10.0, 100.0).toDouble();

    final item = QueuedOfflinePerformance(
      id: 'offline_q_${DateTime.now().millisecondsSinceEpoch}',
      performerName: performerName,
      categoryKey: category.key,
      scene: scene,
      localVideoPath: localVideoPath,
      peerRatings1To10: normalizedRatings,
      peerScore100: peerScore100,
      socialScore100: socialScore100,
      status: 'queued_offline',
      facialTelemetrySummary: facialTelemetrySummary,
      audioProsodySummary: audioProsodySummary,
      createdAt: DateTime.now().toUtc(),
    );

    _queue.insert(0, item);
    await _persistQueueToPrefs();

    // Check live connectivity first to avoid double-syncing a provisional record
    // before Gemini AI finalizes the score when already online.
    try {
      final status = await _connectivity.checkConnectivity();
      _isOnline = _evaluateConnectivityOnline(status);
    } catch (_) {}

    if (_isOnline) {
      await processQueuedPerformancesWithGemini();
    } else {
      // Queue preliminary MatchHistoryRecord locally during offline Pass-and-Play mode
      final provisionalComposite = _computeNormalizedCompositeScore(
        aiScore: 86.0,
        peerScore: peerScore100,
        socialScore: socialScore100,
      );
      await queueOfflineMatchHistoryRecord(
        id: 'mh_${item.id}',
        playerId: performerName,
        scene: scene,
        aiScore: 86.0,
        peerScore: peerScore100,
        socialScore: socialScore100,
        finalScore: provisionalComposite,
        isWin: provisionalComposite >= 85.0,
        alreadySyncedToSupabase: false,
      );
      notifyListeners();
    }

    return _queue.firstWhere((e) => e.id == item.id, orElse: () => item);
  }

  /// Phase 2 Feature 4: Safely saves an offline/failed-cloud take into
  /// `offline_gemini_ai_queue_v1` without immediately looping offline, so
  /// `connectivity_plus` automatically scores & refreshes the live verdict card
  /// the moment connectivity returns.
  Future<QueuedOfflinePerformance> enqueueOfflineTakeForRecovery({
    required String performerName,
    required SceneCategory category,
    required ScenePrompt scene,
    String localVideoPath = '',
    double previewAiScore = 75.0,
    Map<String, dynamic>? facialTelemetrySummary,
    Map<String, dynamic>? audioProsodySummary,
  }) async {
    await ensureInitialized();
    final item = QueuedOfflinePerformance(
      id: 'offline_recovery_${DateTime.now().millisecondsSinceEpoch}',
      performerName: performerName,
      categoryKey: category.key,
      scene: scene,
      localVideoPath: localVideoPath,
      peerRatings1To10: const <int>[9],
      peerScore100: previewAiScore.clamp(0.0, 100.0).toDouble(),
      socialScore100: 75.0,
      status: 'queued_offline',
      finalizedAiScore: previewAiScore.clamp(0.0, 100.0).toDouble(),
      facialTelemetrySummary: facialTelemetrySummary,
      audioProsodySummary: audioProsodySummary,
      createdAt: DateTime.now().toUtc(),
    );
    _queue.insert(0, item);
    await _persistQueueToPrefs();
    notifyListeners();
    return item;
  }

  /// Processes all queued offline performances through the Gemini AI API once
  /// `connectivity_plus` detects an active internet connection, finalizing each
  /// performance's Tri-Modal score.
  Future<void> processQueuedPerformancesWithGemini() async {
    if (_isProcessingQueue) return;
    final hasPending = _queue.any((item) => item.status != 'finalized');
    if (!hasPending) return;

    _isProcessingQueue = true;
    notifyListeners();

    try {
      for (int i = 0; i < _queue.length; i++) {
        final item = _queue[i];
        if (item.status == 'finalized') continue;

        _queue[i] = item.copyWith(status: 'processing_ai');
        notifyListeners();

        double aiScore = 89.0;
        String critique =
            'Store & Forward Gemini AI Telemetrics finalized for "${item.scene.title}". Strong emotional commitment to ${item.scene.emotionalTarget}.';
        Map<String, dynamic>? finalizedReportMap;
        bool scoredByCloudAi = false;

        try {
          if (AiFailoverRouter.instance.hasAnyCloudKeyConfigured) {
            final telemetryJsonBlock = item.facialTelemetrySummary != null
                ? jsonEncode(item.facialTelemetrySummary)
                : '{"available":false,"note":"No on-device ML Kit facial cue telemetry recorded for this take."}';
            final audioProsodyJsonBlock = item.audioProsodySummary != null
                ? jsonEncode(item.audioProsodySummary)
                : '{"available":false,"note":"No local 100ms audio prosody telemetry recorded for this take."}';
            final promptText = '''
You are the AI Telemetrics Judge for "Act Like It" processing a queued Store & Forward performance recorded in Offline Local Party Mode.
Evaluate the performance against the cached scene pack and cross-reference any attached video with the on-device ML Kit baseline-normalized facial cue telemetry and 100ms audio prosody telemetry below.
Grade all acting pillars out of 100:
1. Facial Kinesiology (Duchenne smiles, brow furrowing, baseline-delta micro-expressions)
2. Ocular Fidelity (Eyeline maintenance, strategic blinking, gaze intensity)
3. Vocal Prosody (Pitch dynamics, cadence, volume control, pregnant pauses)
4. Somatic Tension (Shoulder posture, breathing rhythm, camera framing)
5. Curveball Adaptation (Emotional pivot at the 15-second mark)

ANTI-CHEESE & ANTI-FAKE REALITY CHECK:
- If facial telemetry `available` is true and `facePresenceRatio < 0.25` (actor pointed camera away/covered lens), cap `facialExpressiveness` <= 35 and `overallAIScore` <= 42 with a witty, specific roast in `directorNote` / `director_critique`.
- If audio prosody `available` is true and `activeSpeechRatio < 0.15` (silent or muted take), cap `vocalDynamism` <= 25, `curveball_adaptation_score` <= 25, and `overallAIScore` <= 38.
- Cite 3 real millisecond receipt stamps from telemetry epochs, peakMicroEvents, or peakVocalLabels when available.

- Performer: ${item.performerName}
- Scene Title: ${item.scene.title} (${item.scene.filmOrSeries}, ${item.scene.releaseYear})
- Character: ${item.scene.characterName}
- Script Excerpt: "${item.scene.promptScript}"
- Target Emotion: "${item.scene.emotionalTarget}"
- Local Room Peer Score (1-10 scale converted to 100): ${item.peerScore100.toStringAsFixed(1)}/100
- On-Device ML Kit Facial Cue Telemetry JSON:
$telemetryJsonBlock
- Local 100ms Audio Prosody Telemetry JSON:
$audioProsodyJsonBlock

Return strict JSON:
{
  "lineAccuracy": <number 0-100>,
  "emotionalCommitment": <number 0-100>,
  "facialExpressiveness": <number 0-100>,
  "vocalDynamism": <number 0-100>,
  "overallAIScore": <number 0-100>,
  "directorNote": "<concise 1-2 sentence director feedback citing real timestamped moments>",
  "facial_kinesiology_score": <number 0-100>,
  "ocular_fidelity_score": <number 0-100>,
  "vocal_prosody_score": <number 0-100>,
  "somatic_tension_score": <number 0-100>,
  "curveball_adaptation_score": <number 0-100>,
  "Composite AiScore": <number 0-100>,
  "composite_ai_score": <number 0-100>,
  "overall_ai_score": <number 0-100>,
  "facial_expression_score": <number 0-100>,
  "vocal_cadence_score": <number 0-100>,
  "director_cue_fidelity": <number 0-100>,
  "millisecond_proof_timestamps": ["[00:04.180]", "[00:15.420]", "[00:24.890]"],
  "receiptStamps": ["[00:04.180] — Opening beat", "[00:15.420] — Mid-scene pivot", "[00:24.890] — Climax button"],
  "improvementTip": "<1 concrete next-take coaching note>",
  "director_critique": "<concise 1-2 sentence director feedback citing millisecond proof>"
}
''';

            final inlineMedia = <({String mimeType, Uint8List bytes})>[];
            if (!kIsWeb && item.localVideoPath.isNotEmpty) {
              final videoFile = File(item.localVideoPath);
              if (videoFile.existsSync()) {
                final bytes = await videoFile.readAsBytes();
                // Attach video clip if within inline payload bounds
                if (bytes.isNotEmpty &&
                    bytes.lengthInBytes <= 18 * 1024 * 1024) {
                  inlineMedia.add((mimeType: 'video/mp4', bytes: bytes));
                }
              }
            }

            final routerResp =
                await AiFailoverRouter.instance.generateStructuredJson(
              promptText: promptText,
              extraInlineMedia: inlineMedia,
              explicitGeminiApiKey: AppConfig.geminiApiKey.trim().isNotEmpty
                  ? AppConfig.geminiApiKey
                  : null,
            );

            final report = AiTelemetricsReport.fromJson(routerResp.json)
                .sanitizeAndGround(
              recordedDurationMs: 30000,
              avgDecibels: (item.audioProsodySummary?['meanDb'] as num?)
                      ?.toDouble() ??
                  -18.0,
              mandatoryCue: item.scene.directorCue,
              facialTelemetrySummary: item.facialTelemetrySummary,
              audioProsodySummary: item.audioProsodySummary,
              aiProviderUsedOverride: routerResp.providerName,
              aiModelUsedOverride: routerResp.modelUsed,
              aiThinkingLevelOverride: routerResp.thinkingLevel,
            );
            aiScore = report.compositeAiScore;
            critique = report.directorCritique;
            finalizedReportMap = report.toJson();
            scoredByCloudAi = true;
          } else {
            throw Exception('No cloud AI provider key configured.');
          }
        } catch (_) {
          if (item.id.startsWith('offline_recovery_') && !_isOnline) {
            _queue[i] = item.copyWith(status: 'queued_offline');
            continue;
          }
          // Telemetry-aware local fallback when Gemini key or network is unavailable
          final summary = item.facialTelemetrySummary;
          final audioSummary = item.audioProsodySummary;
          final bool silenceFail = audioSummary != null &&
              audioSummary['available'] == true &&
              ((audioSummary['activeSpeechRatio'] as num?)?.toDouble() ?? 1.0) <
                  0.15;
          if (silenceFail) {
            aiScore = 32.0;
            critique =
                'Silent take detected (<15% active speech). Project above the studio mic floor on "${item.scene.title}".';
          } else if (summary != null && summary['available'] == true) {
            final facePresence =
                (summary['facePresenceRatio'] as num?)?.toDouble() ?? 0.0;
            final eyeLock =
                (summary['eyeLineLockPercent'] as num?)?.toDouble() ?? 0.0;
            final mouthAct =
                (summary['mouthActivityScore'] as num?)?.toDouble() ?? 0.0;
            if (facePresence < 0.25) {
              aiScore =
                  (26.0 + (facePresence * 35.0)).clamp(20.0, 38.0).toDouble();
              critique =
                  'Camera-shy take detected (${(facePresence * 100).toStringAsFixed(0)}% face presence). Step back into the key light for "${item.scene.title}".';
            } else {
              aiScore = (64.0 +
                      (facePresence * 12.0) +
                      ((eyeLock / 100.0) * 10.0) +
                      ((mouthAct / 100.0) * 8.0) +
                      (item.peerScore100 * 0.04))
                  .clamp(45.0, 96.0)
                  .toDouble();
              critique =
                  'On-device FACS-Lite telemetry locked ${(facePresence * 100).toStringAsFixed(0)}% framing & ${eyeLock.toStringAsFixed(0)}% lens eye-line on "${item.scene.title}".';
            }
          } else {
            aiScore =
                (86.0 + (item.peerScore100 * 0.10)).clamp(0.0, 98.0).toDouble();
          }
        }

        final composite = _computeNormalizedCompositeScore(
          aiScore: aiScore,
          peerScore: item.peerScore100,
          socialScore: item.socialScore100,
        );

        _queue[i] = item.copyWith(
          status: 'finalized',
          finalizedAiScore: aiScore,
          finalizedCompositeScore: composite,
          finalizedCritique: critique,
          finalizedReportJson: finalizedReportMap,
        );
        if (scoredByCloudAi && !_finalizedTakeController.isClosed) {
          _finalizedTakeController.add(_queue[i]);
        }

        // Automatically queue/update the corresponding MatchHistoryRecord and push to Supabase
        await queueOfflineMatchHistoryRecord(
          id: 'mh_${item.id}',
          playerId: item.performerName,
          scene: item.scene,
          aiScore: aiScore,
          peerScore: item.peerScore100,
          socialScore: item.socialScore100,
          finalScore: composite,
          isWin: composite >= 85.0,
        );
      }

      await _persistQueueToPrefs();
      await syncPendingMatchHistoryToSupabase();
    } finally {
      _isProcessingQueue = false;
      notifyListeners();
    }
  }

  // --------------------------------------------------------------------------
  // 4. MATCH HISTORY & WIN TRACKING (Offline Queue + Auto-Sync to Supabase)
  // --------------------------------------------------------------------------

  Future<void> _loadMatchHistoryFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = await _readSqliteOrPrefs(prefs, _kMatchHistoryQueuePrefsKey);
    _matchHistoryLog.clear();

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List;
        for (final item in decoded) {
          _matchHistoryLog.add(
            MatchHistoryRecord.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          );
        }
      } catch (_) {}
    }

    // Seed initial showcase Career Trophy Room records if empty so the user can
    // inspect the Trophy Room immediately before or after playing a round.
    if (_matchHistoryLog.isEmpty) {
      _matchHistoryLog.addAll([
        MatchHistoryRecord(
          id: 'mh_seed_1',
          playerId: 'local-s26-actor',
          sceneId: 'era-2000-1',
          sceneTitle: 'Interrogation Room',
          filmOrSeries: 'The Dark Knight (2008)',
          aiScore: 95.0,
          peerScore: 92.0,
          socialScore: 89.0,
          finalScore: 92.8,
          isWin: true,
          syncedToSupabase: true,
          createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 5)),
        ),
        MatchHistoryRecord(
          id: 'mh_seed_2',
          playerId: 'local-s26-actor',
          sceneId: 'award-actor-1',
          sceneTitle: 'Milkshake Monologue',
          filmOrSeries: 'There Will Be Blood (2007)',
          aiScore: 91.5,
          peerScore: 88.0,
          socialScore: 84.0,
          finalScore: 88.8,
          isWin: true,
          syncedToSupabase: true,
          createdAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
        ),
        MatchHistoryRecord(
          id: 'mh_seed_3',
          playerId: 'local-s26-actor',
          sceneId: 'cult-1',
          sceneTitle: 'First Rule of Fight Club',
          filmOrSeries: 'Fight Club (1999)',
          aiScore: 81.0,
          peerScore: 79.0,
          socialScore: 76.0,
          finalScore: 79.3,
          isWin: false,
          syncedToSupabase: true,
          createdAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
        ),
      ]);
      await _persistMatchHistoryToPrefs();
    }
  }

  Future<void> _persistMatchHistoryToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      _matchHistoryLog.map((e) => e.toJson()).toList(),
    );
    await _writeSqliteOrPrefs(prefs, _kMatchHistoryQueuePrefsKey, encoded);
  }

  /// Queues a match history record locally (used in Pass-and-Play Offline Mode
  /// and as a local cache for online rounds) and immediately pushes to Supabase
  /// `public.match_history` if an active internet connection is available.
  Future<MatchHistoryRecord> queueOfflineMatchHistoryRecord({
    String? id,
    required String playerId,
    required ScenePrompt scene,
    required double aiScore,
    required double peerScore,
    required double socialScore,
    required double finalScore,
    required bool isWin,
    bool alreadySyncedToSupabase = false,
  }) async {
    await ensureInitialized();

    final recordId = id ?? 'mh_${DateTime.now().millisecondsSinceEpoch}';
    final record = MatchHistoryRecord(
      id: recordId,
      playerId: playerId,
      sceneId: scene.id,
      sceneTitle: scene.title,
      filmOrSeries: '${scene.filmOrSeries} (${scene.releaseYear})',
      aiScore: aiScore.clamp(0.0, 100.0).toDouble(),
      peerScore: peerScore.clamp(0.0, 100.0).toDouble(),
      socialScore: socialScore.clamp(0.0, 100.0).toDouble(),
      finalScore: finalScore.clamp(0.0, 100.0).toDouble(),
      isWin: isWin,
      syncedToSupabase: alreadySyncedToSupabase,
      createdAt: DateTime.now().toUtc(),
    );

    final existingIdx = _matchHistoryLog.indexWhere((e) => e.id == recordId);
    if (existingIdx >= 0) {
      _matchHistoryLog[existingIdx] = record;
    } else {
      _matchHistoryLog.insert(0, record);
    }

    await _persistMatchHistoryToPrefs();
    notifyListeners();

    if (!alreadySyncedToSupabase && _isOnline) {
      await syncPendingMatchHistoryToSupabase();
    }

    return _matchHistoryLog.firstWhere(
      (e) => e.id == recordId,
      orElse: () => record,
    );
  }

  static final RegExp _kUuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  /// Inserts a single `MatchHistoryRecord` into Supabase `public.match_history`
  /// ONLY when an active authenticated Supabase session with a valid RFC 4122
  /// UUID exists. Guests / unauthenticated sessions store cleanly locally with
  /// `"Sign in to Cloud Account to Sync"` instead of triggering a PostgREST UUID error.
  Future<({bool synced, bool isNetworkError, String? errorMessage})>
      insertMatchHistoryRowToSupabase(MatchHistoryRecord entry) async {
    final client = supabaseOrNull;
    if (client == null) {
      const msg = 'Sign in to Cloud Account to Sync';
      recordMatchHistorySyncDiagnostic(msg);
      return (synced: false, isNetworkError: false, errorMessage: msg);
    }
    if (!_isOnline) {
      return (
        synced: false,
        isNetworkError: true,
        errorMessage: 'Device is offline — queued for automatic reconnect sync.',
      );
    }

    final session = client.auth.currentSession;
    final authUser = client.auth.currentUser;
    if (session == null ||
        authUser == null ||
        !_kUuidPattern.hasMatch(authUser.id)) {
      const msg = 'Sign in to Cloud Account to Sync';
      debugPrint(
        '[MatchHistorySync] Local-only save (no authenticated RFC 4122 Supabase session for "${entry.playerId}").',
      );
      recordMatchHistorySyncDiagnostic(msg);
      return (synced: false, isNetworkError: false, errorMessage: msg);
    }

    final String resolvedPlayerId = authUser.id;

    try {
      await client.from('profiles').upsert(
        <String, dynamic>{
          'id': authUser.id,
          'username':
              'actor_${authUser.id.substring(0, 8)}_${DateTime.now().millisecondsSinceEpoch % 10000}',
          'display_name': 'Stage Actor',
        },
        onConflict: 'id',
        ignoreDuplicates: true,
      );
    } catch (e) {
      debugPrint('[MatchHistorySync] Profile upsert warning: $e');
    }

    try {
      await client
          .from('match_history')
          .insert(entry.toSupabaseInsertRow(resolvedPlayerId, includeExtendedColumns: true));
      recordMatchHistorySyncDiagnostic(null);
      return (synced: true, isNetworkError: false, errorMessage: null);
    } on PostgrestException catch (e) {
      // Retry with core schema columns if an extended column is absent in the remote DB
      if (e.code == '42703' || e.code == 'PGRST204') {
        try {
          await client.from('match_history').insert(
                entry.toSupabaseInsertRow(
                  resolvedPlayerId,
                  includeExtendedColumns: false,
                ),
              );
          recordMatchHistorySyncDiagnostic(null);
          return (synced: true, isNetworkError: false, errorMessage: null);
        } on PostgrestException catch (retryErr) {
          final msg =
              'PostgREST ${retryErr.code ?? "ERR"}: ${retryErr.message}${retryErr.details != null ? " (${retryErr.details})" : ""}';
          debugPrint('[MatchHistorySync] $msg');
          recordMatchHistorySyncDiagnostic(msg);
          return (synced: false, isNetworkError: false, errorMessage: msg);
        }
      }
      final msg =
          'PostgREST ${e.code ?? "ERR"}: ${e.message}${e.details != null ? " (${e.details})" : ""}';
      debugPrint('[MatchHistorySync] $msg');
      recordMatchHistorySyncDiagnostic(msg);
      return (synced: false, isNetworkError: false, errorMessage: msg);
    } on SocketException catch (e) {
      final msg = 'Network offline during match_history sync: ${e.message}';
      debugPrint('[MatchHistorySync] $msg');
      return (synced: false, isNetworkError: true, errorMessage: msg);
    } on TimeoutException {
      const msg = 'Timed out syncing match_history to Supabase.';
      debugPrint('[MatchHistorySync] $msg');
      return (synced: false, isNetworkError: true, errorMessage: msg);
    } catch (e) {
      final lower = e.toString().toLowerCase();
      final isNet = lower.contains('socket') ||
          lower.contains('network') ||
          lower.contains('failed host lookup') ||
          lower.contains('clientexception');
      final msg = 'Match history sync error: $e';
      debugPrint('[MatchHistorySync] $msg');
      recordMatchHistorySyncDiagnostic(msg);
      return (synced: false, isNetworkError: isNet, errorMessage: msg);
    }
  }

  /// Pushes all unsynced local `MatchHistoryRecord` entries into the Supabase
  /// `public.match_history` table when `connectivity_plus` detects an active
  /// internet connection.
  Future<int> syncPendingMatchHistoryToSupabase() async {
    final client = supabaseOrNull;
    if (client == null || !_isOnline) return 0;

    final hasUnsynced = _matchHistoryLog.any((e) => !e.syncedToSupabase);
    if (!hasUnsynced) return 0;

    int syncedCount = 0;

    for (int i = 0; i < _matchHistoryLog.length; i++) {
      final entry = _matchHistoryLog[i];
      if (entry.syncedToSupabase) continue;

      final res = await insertMatchHistoryRowToSupabase(entry);
      if (res.synced) {
        _matchHistoryLog[i] = entry.copyWith(syncedToSupabase: true);
        syncedCount++;
      } else if (!res.isNetworkError) {
        // Non-network schema/RLS/auth error: surface diagnostic and avoid
        // hammering the endpoint in a tight loop for remaining rows.
        break;
      }
    }

    if (syncedCount > 0) {
      await _persistMatchHistoryToPrefs();
      notifyListeners();
    }
    return syncedCount;
  }

  /// Fetches the authenticated user's remote `match_history` rows from Supabase
  /// and merges them into the local Career Trophy Room log.
  Future<List<MatchHistoryRecord>> refreshMatchHistoryFromSupabase() async {
    await ensureInitialized();
    final client = supabaseOrNull;
    if (client != null && _isOnline) {
      try {
        await syncPendingMatchHistoryToSupabase();
        final authUserId = client.auth.currentUser?.id;
        if (authUserId != null) {
          final rows = await client
              .from('match_history')
              .select('*, scenes(title, category)')
              .eq('player_id', authUserId)
              .order('created_at', ascending: false)
              .limit(50);

          for (final rawRow in rows) {
            final map = Map<String, dynamic>.from(rawRow as Map);
            map['synced_to_supabase'] = true;
            final remoteRecord = MatchHistoryRecord.fromJson(map);
            final exists =
                _matchHistoryLog.any((local) => local.id == remoteRecord.id);
            if (!exists) {
              _matchHistoryLog.add(remoteRecord);
            }
          }
          _matchHistoryLog.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          await _persistMatchHistoryToPrefs();
          notifyListeners();
        }
      } catch (_) {}
    }
    return List.unmodifiable(_matchHistoryLog);
  }

  double get highestAiScore {
    if (_matchHistoryLog.isEmpty) return 0.0;
    return _matchHistoryLog
        .map((r) => r.aiScore)
        .reduce((a, b) => a > b ? a : b);
  }

  double get highestPeerScore {
    if (_matchHistoryLog.isEmpty) return 0.0;
    return _matchHistoryLog
        .map((r) => r.peerScore)
        .reduce((a, b) => a > b ? a : b);
  }

  double get highestSocialScore {
    if (_matchHistoryLog.isEmpty) return 0.0;
    return _matchHistoryLog
        .map((r) => r.socialScore)
        .reduce((a, b) => a > b ? a : b);
  }

  /// Clears local cached scenes, queued offline performances, and SQLite/SharedPreferences
  /// queues for Google Play Store privacy & cache management compliance.
  Future<void> clearLocalCacheAndOfflineQueue() async {
    _queue.clear();
    _matchHistoryLog.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kQueuedPerformancesPrefsKey);
    await prefs.remove(_kMatchHistoryQueuePrefsKey);
    await prefs.remove(_kCachedScenesPrefsKey);
    await prefs.remove(_kCachedScenesTimestampKey);
    if (!kIsWeb && _sqliteDb != null) {
      try {
        await _sqliteDb!.delete('offline_kv_store');
      } catch (_) {}
    }
    notifyListeners();
  }
}

/// Offline Pass-and-Play Multiplayer Screen:
/// Uses the native camera to record a 30-second clip to the device's local
/// temporary directory (`path_provider`) and routes directly to local looped
/// Peer Judging (1–10 scale) + Queued Gemini AI Judging.
class OfflineLocalPartyScreen extends StatefulWidget {
  final SceneCategory initialCategory;

  const OfflineLocalPartyScreen({
    super.key,
    this.initialCategory = SceneCategory.era1970To1999,
  });

  @override
  State<OfflineLocalPartyScreen> createState() =>
      _OfflineLocalPartyScreenState();
}

class _OfflineLocalPartyScreenState extends State<OfflineLocalPartyScreen> {
  final OfflineManager _offlineManager = OfflineManager.instance;
  final TextEditingController _playerController = TextEditingController();
  final List<String> _partyRoster = ['Player 1 (Host)', 'Player 2'];

  late SceneCategory _selectedCategory;
  ScenePrompt? _activeScene;
  int _activePlayerIndex = 0;

  hw_cam.CameraController? _cameraController;
  List<hw_cam.CameraDescription> _cameras = [];
  int _selectedCameraIdx = 0;
  bool _isRecording30sClip = false;
  int _remainingSeconds = 30;
  Timer? _countdownTimer;
  String? _statusBanner;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _offlineManager.addListener(_onOfflineManagerChanged);
    _initializeOfflineParty();
  }

  Future<void> _initializeOfflineParty() async {
    await _offlineManager.ensureInitialized();
    _activeScene = _offlineManager.drawRandomCachedScene(_selectedCategory);
    await _initNativeCamera();
    if (mounted) setState(() {});
  }

  void _onOfflineManagerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initNativeCamera() async {
    try {
      if (!kIsWeb) {
        await [Permission.camera, Permission.microphone].request();
      }
      _cameras = await hw_cam.availableCameras();
      if (_cameras.isEmpty) return;

      final frontIdx = _cameras.indexWhere(
        (c) => c.lensDirection == hw_cam.CameraLensDirection.front,
      );
      _selectedCameraIdx = frontIdx >= 0 ? frontIdx : 0;

      final controller = hw_cam.CameraController(
        _cameras[_selectedCameraIdx],
        hw_cam.ResolutionPreset.high,
        enableAudio: true,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _cameraController = controller;
      setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusBanner = 'Native camera notice: $e';
        });
      }
    }
  }

  Future<void> _start30SecondPassAndPlayRecording() async {
    final cam = _cameraController;
    if (_isRecording30sClip) return;

    setState(() {
      _isRecording30sClip = true;
      _remainingSeconds = 30;
      _statusBanner = 'Recording 30s Pass-and-Play take to local temp storage...';
    });

    if (cam != null && cam.value.isInitialized && !cam.value.isRecordingVideo) {
      try {
        await cam.startVideoRecording();
      } catch (_) {}
    }

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        _finish30SecondRecordingAndOpenPeerJudging();
      } else {
        setState(() {
          _remainingSeconds -= 1;
        });
      }
    });
  }

  Future<void> _finish30SecondRecordingAndOpenPeerJudging() async {
    _countdownTimer?.cancel();
    final cam = _cameraController;
    final currentPerformer = _partyRoster[_activePlayerIndex];
    final currentScene = _activeScene ??
        _offlineManager.drawRandomCachedScene(_selectedCategory);

    String savedLocalPath = '';
    if (cam != null && cam.value.isInitialized && cam.value.isRecordingVideo) {
      try {
        final xfile = await cam.stopVideoRecording();
        savedLocalPath = await _offlineManager.saveLocalOfflineClipToTempDir(
          sourceFilePath: xfile.path,
          performerName: currentPerformer,
        );
      } catch (_) {}
    } else if (kIsWeb) {
      savedLocalPath =
          'web_offline_take_${DateTime.now().millisecondsSinceEpoch}.mp4';
    } else {
      // Create deterministic local temp placeholder path if camera hardware is unavailable
      final tempDir = await getTemporaryDirectory();
      savedLocalPath =
          '${tempDir.path}/offline_take_${DateTime.now().millisecondsSinceEpoch}.mp4';
    }

    if (!mounted) return;
    setState(() {
      _isRecording30sClip = false;
      _statusBanner = 'Saved local clip: $savedLocalPath';
    });

    final localSession = LobbySession(
      id: 'offline-party-${DateTime.now().millisecondsSinceEpoch}',
      roomCode: '000000',
      hostId: 'local-pass-and-play',
      selectedCategory: _selectedCategory,
      status: 'judging',
      activeActorId: currentPerformer,
      activeScene: currentScene,
      livekitRoomName: 'offline_local_party',
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TriModalJudgingScreen(
          lobbySession: localSession,
          performerUserId: currentPerformer,
          performerDisplayName: currentPerformer,
          capturedSamples: const [],
          localRecordedVideoPath: savedLocalPath,
          isOfflineLocalParty: true,
        ),
      ),
    );

    if (!mounted) return;
    setState(() {
      _activePlayerIndex = (_activePlayerIndex + 1) % _partyRoster.length;
      _activeScene = _offlineManager.drawRandomCachedScene(_selectedCategory);
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _offlineManager.removeListener(_onOfflineManagerChanged);
    _cameraController?.dispose();
    _playerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _activeScene ??
        _offlineManager.drawRandomCachedScene(_selectedCategory);
    final currentActor = _partyRoster[_activePlayerIndex];
    final cam = _cameraController;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Local Party · Pass & Play'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                _offlineManager.isOnline ? 'ONLINE · SYNC READY' : 'OFFLINE MODE',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _offlineManager.isOnline
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            // 1. Offline Scene Pack Cache & Queue Status Banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF121722),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'CACHED SCENE PACKS: ${_offlineManager.cachedSceneCount} SCENES',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF06B6D4),
                        ),
                      ),
                      Text(
                        'AI QUEUE: ${_offlineManager.pendingQueueCount} PENDING',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _offlineManager.isCachingScenes
                              ? null
                              : () async {
                                  final count = await _offlineManager
                                      .downloadAndCacheScenePacks();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Cached $count scenes to local storage for offline play.',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.download_for_offline_outlined,
                              size: 16),
                          label: Text(
                            _offlineManager.isCachingScenes
                                ? 'Caching Scene Packs...'
                                : 'Download & Cache Scene Packs',
                          ),
                        ),
                      ),
                      if (_offlineManager.pendingQueueCount > 0) ...[
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _offlineManager.isProcessingQueue
                              ? null
                              : () => _offlineManager
                                  .processQueuedPerformancesWithGemini(),
                          child: const Text('Sync AI Queue'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. Pass-and-Play Turn & Category Selector
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF121722),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PASS THE PHONE TO: ${currentActor.toUpperCase()}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<SceneCategory>(
                    key: ValueKey<SceneCategory>(_selectedCategory),
                    initialValue: _selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Cached Scene Category',
                      border: OutlineInputBorder(),
                    ),
                    items: SceneCategory.values
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.label),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedCategory = val;
                          _activeScene =
                              _offlineManager.drawRandomCachedScene(val);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _playerController,
                          decoration: const InputDecoration(
                            hintText: 'Add Local Party Player Name',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          final name = _playerController.text.trim();
                          if (name.isEmpty) return;
                          setState(() {
                            _partyRoster.add(name);
                            _playerController.clear();
                          });
                        },
                        child: const Text('Add Player'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. Native 30-Second Camera Stage + Cached Teleprompter
            Container(
              height: 310,
              decoration: BoxDecoration(
                color: const Color(0xFF0B0E17),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE11D48), width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cam != null && cam.value.isInitialized)
                    FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: cam.value.previewSize?.height ?? 720,
                        height: cam.value.previewSize?.width ?? 1280,
                        child: hw_cam.CameraPreview(cam),
                      ),
                    )
                  else
                    const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.videocam_outlined,
                            size: 44,
                            color: Color(0xFFE11D48),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Native Camera Ready · Local Temp MP4 Capture',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _isRecording30sClip
                            ? 'REC · ${_remainingSeconds}s LEFT'
                            : '30s LOCAL CLIP',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      color: const Color(0xD90A0D14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${scene.title} · ${scene.characterName} (${scene.emotionalTarget})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '"${scene.promptScript}"',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_statusBanner != null) ...[
              const SizedBox(height: 8),
              Text(
                _statusBanner!,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _activeScene = _offlineManager
                            .drawRandomCachedScene(_selectedCategory);
                      });
                    },
                    child: const Text('Draw Cached Scene'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _isRecording30sClip
                        ? _finish30SecondRecordingAndOpenPeerJudging
                        : _start30SecondPassAndPlayRecording,
                    icon: Icon(
                      _isRecording30sClip ? Icons.stop : Icons.fiber_manual_record,
                      size: 18,
                    ),
                    label: Text(
                      _isRecording30sClip
                          ? 'Stop & Pass Phone to Judge (${_remainingSeconds}s)'
                          : 'Record 30s Local Clip & Judge',
                    ),
                  ),
                ),
              ],
            ),

            // 4. Queued Gemini AI Store & Forward Ledger
            if (_offlineManager.queue.isNotEmpty) ...[
              const SizedBox(height: 22),
              const Text(
                'Store & Forward · Queued Gemini AI Performances',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              ..._offlineManager.queue.take(5).map(
                    (q) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF121722),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1E293B)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${q.performerName} · ${q.scene.title}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                q.status.toUpperCase(),
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: q.status == 'finalized'
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF59E0B),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            q.status == 'finalized'
                                ? 'Peer: ${q.peerScore100.toStringAsFixed(0)} · AI: ${q.finalizedAiScore?.toStringAsFixed(1)} · Final Tri-Modal: ${q.finalizedCompositeScore?.toStringAsFixed(1)}'
                                : 'Peer Score Locked (${q.peerScore100.toStringAsFixed(0)}/100) · Waiting for connectivity_plus to run Gemini AI...',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
