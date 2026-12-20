import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../multiplayer/universal_step_ack_engine.dart';
import '../main.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/interactive_instructions.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/parody_scenes_catalog.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/studio_quick_jump_bar.dart';
import '../ui/transitions.dart';
import '../webrtc_manager.dart';
import 'quick_play_catalog_15.dart';

/// Single row on the Daily Call Sheet Global / Friends Leaderboard.
class DailyCallLeaderboardEntry {
  final String profileId;
  final String stageHandle;
  final String avatarId;
  final String dateKeyUtc;
  final String sceneId;
  final String sceneTitle;
  final double bestScore;
  final int streakCount;
  final int attemptsCount;
  final bool isLocalUser;

  const DailyCallLeaderboardEntry({
    required this.profileId,
    required this.stageHandle,
    required this.avatarId,
    required this.dateKeyUtc,
    required this.sceneId,
    required this.sceneTitle,
    required this.bestScore,
    required this.streakCount,
    this.attemptsCount = 1,
    this.isLocalUser = false,
  });

  factory DailyCallLeaderboardEntry.fromMap(
    Map<String, dynamic> map, {
    String? localProfileId,
  }) {
    final String pid = map['profile_id']?.toString() ??
        map['profileId']?.toString() ??
        'actor_local';
    return DailyCallLeaderboardEntry(
      profileId: pid,
      stageHandle: map['stage_handle']?.toString() ??
          map['stageHandle']?.toString() ??
          'StudioActor',
      avatarId: map['avatar_id']?.toString() ??
          map['avatarId']?.toString() ??
          'method_marcus',
      dateKeyUtc: map['date_key_utc']?.toString() ??
          map['dateKeyUtc']?.toString() ??
          DailyCallSheetService.utcDateKey(),
      sceneId: map['scene_id']?.toString() ??
          map['sceneId']?.toString() ??
          'daily_scene',
      sceneTitle: map['scene_title']?.toString() ??
          map['sceneTitle']?.toString() ??
          'Daily Audition',
      bestScore: ((map['best_score'] ?? map['bestScore'] ?? 0.0) as num)
          .toDouble()
          .clamp(0.0, 100.0)
          .toDouble(),
      streakCount:
          ((map['streak_count'] ?? map['streakCount'] ?? 1) as num).toInt(),
      attemptsCount:
          ((map['attempts_count'] ?? map['attemptsCount'] ?? 1) as num).toInt(),
      isLocalUser: localProfileId != null && pid == localProfileId,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'profile_id': profileId,
        'stage_handle': stageHandle,
        'avatar_id': avatarId,
        'date_key_utc': dateKeyUtc,
        'scene_id': sceneId,
        'scene_title': sceneTitle,
        'best_score': bestScore,
        'streak_count': streakCount,
        'attempts_count': attemptsCount,
      };
}

/// Deterministic 24-hour Audition of the Day descriptor (zero server compute).
class DailyCallAuditionSpec {
  final String dateKeyUtc;
  final int seedHash;
  final ScenePrompt prompt;
  final String genreLabel;
  final String curveballTeaser;

  const DailyCallAuditionSpec({
    required this.dateKeyUtc,
    required this.seedHash,
    required this.prompt,
    required this.genreLabel,
    required this.curveballTeaser,
  });
}

/// Persistent Working Actor Streak state stored per unique `profileId`.
class WorkingActorStreakState {
  final String profileId;
  final int currentStreak;
  final int bestStreak;
  final String? lastCompletedUtcDate;
  final String? todayDateKeyUtc;
  final double? todayBestScore;
  final int todayAttempts;
  final int lastRewardedTokens;
  final bool hitSevenDayMilestoneToday;

  const WorkingActorStreakState({
    required this.profileId,
    this.currentStreak = 0,
    this.bestStreak = 0,
    this.lastCompletedUtcDate,
    this.todayDateKeyUtc,
    this.todayBestScore,
    this.todayAttempts = 0,
    this.lastRewardedTokens = 0,
    this.hitSevenDayMilestoneToday = false,
  });

  bool get completedToday =>
      lastCompletedUtcDate == DailyCallSheetService.utcDateKey();

  int get daysIntoSevenDayCycle =>
      currentStreak == 0 ? 0 : ((currentStreak - 1) % 7) + 1;

  factory WorkingActorStreakState.fromMap(
    Map<String, dynamic> map,
    String fallbackProfileId,
  ) {
    final String todayKey = DailyCallSheetService.utcDateKey();
    final String? lastDate = map['lastCompletedUtcDate']?.toString();
    final int storedCurrent = (map['currentStreak'] as num?)?.toInt() ?? 0;
    final int storedBest = (map['bestStreak'] as num?)?.toInt() ?? 0;

    // Preserve active streak if completed today or yesterday UTC; otherwise 0 until completed today
    final String yesterdayKey = DailyCallSheetService.utcDateKey(
      DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final bool stillAlive = lastDate == todayKey || lastDate == yesterdayKey;
    final int effectiveCurrent = stillAlive ? storedCurrent : 0;

    final String? savedTodayKey = map['todayDateKeyUtc']?.toString();
    final bool isSameDay = savedTodayKey == todayKey;

    return WorkingActorStreakState(
      profileId: map['profileId']?.toString() ?? fallbackProfileId,
      currentStreak: effectiveCurrent,
      bestStreak: math.max(storedBest, effectiveCurrent),
      lastCompletedUtcDate: lastDate,
      todayDateKeyUtc: isSameDay ? todayKey : null,
      todayBestScore: isSameDay
          ? (map['todayBestScore'] as num?)?.toDouble()
          : null,
      todayAttempts: isSameDay ? ((map['todayAttempts'] as num?)?.toInt() ?? 0) : 0,
      lastRewardedTokens:
          isSameDay ? ((map['lastRewardedTokens'] as num?)?.toInt() ?? 0) : 0,
      hitSevenDayMilestoneToday:
          isSameDay && map['hitSevenDayMilestoneToday'] == true,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'profileId': profileId,
        'currentStreak': currentStreak,
        'bestStreak': bestStreak,
        'lastCompletedUtcDate': lastCompletedUtcDate,
        'todayDateKeyUtc': todayDateKeyUtc,
        'todayBestScore': todayBestScore,
        'todayAttempts': todayAttempts,
        'lastRewardedTokens': lastRewardedTokens,
        'hitSevenDayMilestoneToday': hitSevenDayMilestoneToday,
      };
}

/// Result returned when recording a completed Daily Call Sheet audition.
class DailyCallCompletionReward {
  final WorkingActorStreakState updatedStreak;
  final int bonusTokensAwarded;
  final bool isNewDailyCompletion;
  final bool isSevenDayMilestone;
  final bool syncedToCloud;

  const DailyCallCompletionReward({
    required this.updatedStreak,
    required this.bonusTokensAwarded,
    required this.isNewDailyCompletion,
    required this.isSevenDayMilestone,
    required this.syncedToCloud,
  });
}

/// Zero-cloud-compute deterministic Daily Call Sheet & Working Actor Streak manager.
class DailyCallSheetService extends ChangeNotifier {
  DailyCallSheetService._();

  static final DailyCallSheetService instance = DailyCallSheetService._();

  static const int kDailyCompletionTokenReward = 2;
  static const int kSevenDayMilestoneBonusTokens = 5;

  WorkingActorStreakState? _cachedStreak;
  List<DailyCallLeaderboardEntry> _globalEntries = <DailyCallLeaderboardEntry>[];
  List<DailyCallLeaderboardEntry> _friendEntries = <DailyCallLeaderboardEntry>[];
  bool _leaderboardOfflineFallback = false;

  WorkingActorStreakState? get cachedStreak => _cachedStreak;
  List<DailyCallLeaderboardEntry> get globalEntries =>
      List<DailyCallLeaderboardEntry>.unmodifiable(_globalEntries);
  List<DailyCallLeaderboardEntry> get friendEntries =>
      List<DailyCallLeaderboardEntry>.unmodifiable(_friendEntries);
  bool get isUsingOfflineLeaderboardFallback => _leaderboardOfflineFallback;

  static String utcDateKey([DateTime? moment]) {
    final DateTime utc = (moment ?? DateTime.now()).toUtc();
    final String y = utc.year.toString().padLeft(4, '0');
    final String m = utc.month.toString().padLeft(2, '0');
    final String d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Duration timeUntilNextUtcReset([DateTime? moment]) {
    final DateTime nowUtc = (moment ?? DateTime.now()).toUtc();
    final DateTime nextMidnight = DateTime.utc(
      nowUtc.year,
      nowUtc.month,
      nowUtc.day + 1,
    );
    final Duration diff = nextMidnight.difference(nowUtc);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Deterministic UTC date seed hashing (`YYYY-MM-DD`) so every player on Earth
  /// receives the exact same 30-second original parody audition for 24 hours at $0 compute.
  static int deterministicDateSeed(String dateKeyUtc) {
    int hash = 2166136261;
    for (int i = 0; i < dateKeyUtc.length; i++) {
      hash ^= dateKeyUtc.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash;
  }

  /// Selects ONE deterministic 30-second Audition of the Day over our existing
  /// curated parody scenes (`kQuickPlayCatalog15` + `getTodaysDailyCattleCallChallenge`).
  static DailyCallAuditionSpec getTodaysAudition([DateTime? moment]) {
    final String dateKey = utcDateKey(moment);
    final int seed = deterministicDateSeed(dateKey);

    final List<ScenePrompt> pool = <ScenePrompt>[
      for (final QuickPlayScene qp in kQuickPlayCatalog15) qp.toScenePrompt(),
      for (final List<ScenePrompt> eraList in kBuiltInSceneVault.values)
        ...eraList.take(2),
    ];

    if (pool.isEmpty) {
      final fallback = getTodaysDailyCattleCallChallenge();
      return DailyCallAuditionSpec(
        dateKeyUtc: dateKey,
        seedHash: seed,
        prompt: ScenePrompt(
          id: 'daily_call_${dateKey}_${fallback.scene.id}',
          category: SceneCategory.era1970To1999,
          title: fallback.scene.title,
          filmOrSeries: 'Daily Call Sheet ($dateKey UTC)',
          releaseYear: fallback.scene.releaseYear,
          characterName: fallback.scene.characterName,
          promptScript: fallback.scene.script,
          directorCue: fallback.scene.directorNote,
          emotionalTarget: fallback.scene.targetEmotion,
          duetLeadA: fallback.scene.duetLeadA,
          duetLeadB: fallback.scene.duetLeadB,
          improvTwist: fallback.dailyCurveball,
        ),
        genreLabel: fallback.scene.targetEmotion.toUpperCase(),
        curveballTeaser: fallback.dailyCurveball,
      );
    }

    final ScenePrompt chosen = pool[seed % pool.length];
    final String resolvedCurveball =
        chosen.improvTwist.trim().isNotEmpty
            ? chosen.improvTwist.trim()
            : '15-SECOND CURVEBALL: Drop into an intense conspiratorial whisper without breaking eye contact!';

    return DailyCallAuditionSpec(
      dateKeyUtc: dateKey,
      seedHash: seed,
      prompt: ScenePrompt(
        id: 'daily_call_${dateKey}_${chosen.id}',
        category: chosen.category,
        title: chosen.title,
        filmOrSeries: 'Daily Call Sheet · $dateKey UTC',
        releaseYear: chosen.releaseYear,
        characterName: chosen.characterName,
        promptScript: chosen.promptScript,
        directorCue: chosen.directorCue,
        emotionalTarget: chosen.emotionalTarget,
        duetLeadA: chosen.duetLeadA,
        duetLeadB: chosen.duetLeadB,
        improvTwist: resolvedCurveball,
      ),
      genreLabel: chosen.emotionalTarget.toUpperCase(),
      curveballTeaser: resolvedCurveball,
    );
  }

  static String _streakStorageKey(String profileId) =>
      'daily_call_sheet_streak_v1_$profileId';

  static String _localBoardStorageKey(String dateKeyUtc) =>
      'daily_call_sheet_board_v1_$dateKeyUtc';

  String resolveActiveProfileId() {
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.profileId.trim().isNotEmpty) {
      return profile.profileId.trim();
    }
    return 'local_actor_default';
  }

  Future<WorkingActorStreakState> loadStreakForProfile([
    String? profileIdOverride,
  ]) async {
    final String profileId = profileIdOverride ?? resolveActiveProfileId();
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_streakStorageKey(profileId));
      if (raw != null && raw.trim().isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final parsed = WorkingActorStreakState.fromMap(decoded, profileId);
          _cachedStreak = parsed;
          notifyListeners();
          return parsed;
        }
      }
    } catch (_) {}

    final empty = WorkingActorStreakState(profileId: profileId);
    _cachedStreak = empty;
    notifyListeners();
    return empty;
  }

  Future<DailyCallCompletionReward> recordDailyAuditionCompletion({
    required double score,
    String? profileIdOverride,
    String? stageHandleOverride,
    String? avatarIdOverride,
  }) async {
    final String profileId = profileIdOverride ?? resolveActiveProfileId();
    final profile = AuthService.instance.currentProfile;
    final String stageHandle = (stageHandleOverride ??
            profile?.username ??
            profile?.displayName ??
            'StudioActor')
        .trim();
    final String avatarId =
        (avatarIdOverride ?? profile?.avatarId ?? 'method_marcus').trim();
    final DailyCallAuditionSpec todaySpec = getTodaysAudition();
    final String todayKey = todaySpec.dateKeyUtc;
    final String yesterdayKey = utcDateKey(
      DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final double clampedScore = score.clamp(0.0, 100.0).toDouble();

    final WorkingActorStreakState current =
        await loadStreakForProfile(profileId);
    final bool isFirstToday = current.lastCompletedUtcDate != todayKey;

    int nextStreak = current.currentStreak;
    int bonusTokens = 0;
    bool hitSevenDayMilestone = false;

    if (isFirstToday) {
      if (current.lastCompletedUtcDate == yesterdayKey) {
        nextStreak = current.currentStreak + 1;
      } else {
        nextStreak = 1;
      }
      bonusTokens = kDailyCompletionTokenReward;
      if (nextStreak > 0 && nextStreak % 7 == 0) {
        bonusTokens += kSevenDayMilestoneBonusTokens;
        hitSevenDayMilestone = true;
      }
    }

    final int nextBestStreak = math.max(current.bestStreak, nextStreak);
    final double nextBestScore = current.todayBestScore == null
        ? clampedScore
        : math.max(current.todayBestScore!, clampedScore);
    final int nextAttempts = current.todayAttempts + 1;

    final WorkingActorStreakState updated = WorkingActorStreakState(
      profileId: profileId,
      currentStreak: nextStreak,
      bestStreak: nextBestStreak,
      lastCompletedUtcDate: todayKey,
      todayDateKeyUtc: todayKey,
      todayBestScore: nextBestScore,
      todayAttempts: nextAttempts,
      lastRewardedTokens:
          isFirstToday ? bonusTokens : current.lastRewardedTokens,
      hitSevenDayMilestoneToday:
          isFirstToday ? hitSevenDayMilestone : current.hitSevenDayMilestoneToday,
    );

    _cachedStreak = updated;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _streakStorageKey(profileId),
        jsonEncode(updated.toMap()),
      );
    } catch (_) {}

    // Award free bonus AI Tokens on first daily completion (+2 daily, +5 extra on 7-day milestone)
    if (isFirstToday && bonusTokens > 0) {
      try {
        await AuthService.instance.addAiTokens(bonusTokens);
      } catch (_) {}
    }

    // Save locally to today's leaderboard cache so offline mode immediately reflects user's rank
    final DailyCallLeaderboardEntry localEntry = DailyCallLeaderboardEntry(
      profileId: profileId,
      stageHandle: stageHandle.isEmpty ? 'StudioActor' : stageHandle,
      avatarId: avatarId.isEmpty ? 'method_marcus' : avatarId,
      dateKeyUtc: todayKey,
      sceneId: todaySpec.prompt.id,
      sceneTitle: todaySpec.prompt.title,
      bestScore: nextBestScore,
      streakCount: nextStreak,
      attemptsCount: nextAttempts,
      isLocalUser: true,
    );
    await _saveLocalBoardEntry(localEntry);

    // Best-effort Supabase sync (graceful offline fallback if unauthenticated/offline)
    bool syncedToCloud = false;
    final client = supabaseOrNull;
    if (client != null && client.auth.currentUser != null) {
      try {
        await client.from('daily_call_sheet_entries').upsert(
          <String, dynamic>{
            'profile_id': client.auth.currentUser!.id,
            'stage_handle': localEntry.stageHandle,
            'avatar_id': localEntry.avatarId,
            'date_key_utc': todayKey,
            'scene_id': todaySpec.prompt.id,
            'scene_title': todaySpec.prompt.title,
            'best_score': nextBestScore,
            'streak_count': nextStreak,
            'attempts_count': nextAttempts,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'profile_id,date_key_utc',
        );
        await client.from('actor_career_stats').upsert(
          <String, dynamic>{
            'profile_id': client.auth.currentUser!.id,
            'stage_handle': localEntry.stageHandle,
            'avatar_id': localEntry.avatarId,
            'daily_streak_current': nextStreak,
            'daily_streak_best': nextBestStreak,
            'last_daily_call_utc': todayKey,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'profile_id',
        );
        syncedToCloud = true;
      } catch (_) {
        syncedToCloud = false;
      }
    }

    await refreshLeaderboard(profileIdOverride: profileId);
    notifyListeners();

    return DailyCallCompletionReward(
      updatedStreak: updated,
      bonusTokensAwarded: bonusTokens,
      isNewDailyCompletion: isFirstToday,
      isSevenDayMilestone: hitSevenDayMilestone,
      syncedToCloud: syncedToCloud,
    );
  }

  Future<void> _saveLocalBoardEntry(DailyCallLeaderboardEntry entry) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String key = _localBoardStorageKey(entry.dateKeyUtc);
      final List<DailyCallLeaderboardEntry> existing =
          await _loadLocalBoardEntries(entry.dateKeyUtc, entry.profileId);
      final List<DailyCallLeaderboardEntry> merged = <DailyCallLeaderboardEntry>[
        for (final e in existing)
          if (e.profileId != entry.profileId) e,
        entry,
      ]..sort((a, b) => b.bestScore.compareTo(a.bestScore));
      await prefs.setString(
        key,
        jsonEncode(merged.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
  }

  Future<List<DailyCallLeaderboardEntry>> _loadLocalBoardEntries(
    String dateKeyUtc,
    String localProfileId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_localBoardStorageKey(dateKeyUtc));
      if (raw != null && raw.trim().isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map(
                (m) => DailyCallLeaderboardEntry.fromMap(
                  Map<String, dynamic>.from(m),
                  localProfileId: localProfileId,
                ),
              )
              .toList();
        }
      }
    } catch (_) {}
    return <DailyCallLeaderboardEntry>[];
  }

  /// Fetches today's Daily Call Sheet Global & Friends leaderboards from Supabase
  /// with seamless offline local fallback when disconnected.
  Future<void> refreshLeaderboard({String? profileIdOverride}) async {
    final String localProfileId = profileIdOverride ?? resolveActiveProfileId();
    final String todayKey = utcDateKey();
    final List<DailyCallLeaderboardEntry> localEntries =
        await _loadLocalBoardEntries(todayKey, localProfileId);

    List<DailyCallLeaderboardEntry> cloudEntries = <DailyCallLeaderboardEntry>[];
    bool cloudOk = false;

    final client = supabaseOrNull;
    if (client != null) {
      try {
        final dynamic rows = await client
            .from('daily_call_sheet_entries')
            .select(
              'profile_id, stage_handle, avatar_id, date_key_utc, scene_id, scene_title, best_score, streak_count, attempts_count',
            )
            .eq('date_key_utc', todayKey)
            .order('best_score', ascending: false)
            .limit(30);
        if (rows is List) {
          cloudEntries = rows
              .whereType<Map>()
              .map(
                (m) => DailyCallLeaderboardEntry.fromMap(
                  Map<String, dynamic>.from(m),
                  localProfileId: localProfileId,
                ),
              )
              .toList();
          cloudOk = true;
        }
      } catch (_) {
        cloudOk = false;
      }
    }

    final Map<String, DailyCallLeaderboardEntry> deduped =
        <String, DailyCallLeaderboardEntry>{};
    for (final e in cloudEntries) {
      deduped[e.profileId] = e;
    }
    for (final e in localEntries) {
      final existing = deduped[e.profileId];
      if (existing == null || e.bestScore >= existing.bestScore) {
        deduped[e.profileId] = e;
      }
    }

    final List<DailyCallLeaderboardEntry> combined = deduped.values.toList()
      ..sort((a, b) => b.bestScore.compareTo(a.bestScore));

    _leaderboardOfflineFallback = !cloudOk;
    _globalEntries = combined;

    // Friends board filters to local cast / known handles (or local actor's circle)
    final Set<String> friendHandles = <String>{
      if (AuthService.instance.currentProfile != null)
        AuthService.instance.currentProfile!.username.toLowerCase(),
    };
    final List<DailyCallLeaderboardEntry> friends = combined
        .where(
          (e) =>
              e.isLocalUser ||
              friendHandles.contains(e.stageHandle.toLowerCase()) ||
              localEntries.any((l) => l.profileId == e.profileId),
        )
        .toList();
    _friendEntries = friends.isNotEmpty ? friends : combined.take(5).toList();
    notifyListeners();
  }
}

/// Dedicated Phase 3 Daily Call Sheet & Working Actor Streak Screen.
class DailyCallSheetScreen extends StatefulWidget {
  const DailyCallSheetScreen({super.key});

  @override
  State<DailyCallSheetScreen> createState() => _DailyCallSheetScreenState();
}

class _DailyCallSheetScreenState extends State<DailyCallSheetScreen> {
  final ScrollController _scrollController = ScrollController();
  late final DailyCallAuditionSpec _todaySpec;
  Timer? _countdownTimer;
  Duration _remainingUntilReset = DailyCallSheetService.timeUntilNextUtcReset();
  bool _showFriendsBoard = false;
  bool _isLoading = true;
  bool _isRollingAudition = false;
  DailyCallCompletionReward? _recentRewardBanner;

  @override
  void initState() {
    super.initState();
    _todaySpec = DailyCallSheetService.getTodaysAudition();
    DailyCallSheetService.instance.addListener(_onServiceUpdated);
    _hydrateState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _remainingUntilReset = DailyCallSheetService.timeUntilNextUtcReset();
      });
    });
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _hydrateState() async {
    await DailyCallSheetService.instance.loadStreakForProfile();
    await DailyCallSheetService.instance.refreshLeaderboard();
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    DailyCallSheetService.instance.removeListener(_onServiceUpdated);
    _scrollController.dispose();
    super.dispose();
  }

  String _formatCountdown(Duration d) {
    final int h = d.inHours;
    final int m = d.inMinutes.remainder(60);
    final int s = d.inSeconds.remainder(60);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _rollDailyAudition() async {
    if (_isRollingAudition || !mounted) return;
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    setState(() => _isRollingAudition = true);

    final String roomCode = LobbyRealtimeManager.generateSixDigitCode();
    final profile = AuthService.instance.currentProfile;
    final String actorHandle =
        profile?.username.trim().isNotEmpty == true
            ? profile!.username.trim()
            : (profile?.displayName ?? 'Studio Actor');
    final String actorId = DailyCallSheetService.instance.resolveActiveProfileId();

    final LobbySession directSession = LobbySession(
      id: 'daily_call_${_todaySpec.dateKeyUtc}',
      roomCode: roomCode,
      hostId: actorId,
      selectedCategory: _todaySpec.prompt.category,
      status: 'performing',
      activeActorId: actorId,
      activeScene: _todaySpec.prompt,
      livekitRoomName: 'act_like_it_daily_$roomCode',
    );

    UniversalStepAckBus.instance.emit(
      mode: GameModeAckContext.dailyCattleCall,
      phase: MatchAckPhase.matchStart,
      playerNumber: 1,
      playerHandle: actorHandle,
      headline: '📋 DAILY CALL SHEET · AUDITION OF THE DAY',
      subtitle: '"${_todaySpec.prompt.title}" (${_todaySpec.dateKeyUtc} UTC)',
      isEndingAck: false,
    );

    final double? returnedScore = await BespokeTransitionEngine.navigate<double?>(
      context: context,
      type: BespokeTransitionType.soundstageApertureEntry,
      destination: LiveKitSoundstageScreen(
        lobbySession: directSession,
        localUserId: actorId,
        localDisplayName: actorHandle,
        returnVerdictScore: true,
      ),
    );

    if (!mounted) return;
    setState(() => _isRollingAudition = false);

    if (returnedScore != null && returnedScore >= 0.0) {
      final DailyCallCompletionReward reward =
          await DailyCallSheetService.instance.recordDailyAuditionCompletion(
        score: returnedScore,
        profileIdOverride: actorId,
        stageHandleOverride: actorHandle,
        avatarIdOverride: profile?.avatarId,
      );
      if (!mounted) return;
      setState(() => _recentRewardBanner = reward);
      if (reward.isNewDailyCompletion) {
        HapticFeedback.heavyImpact();
        unawaited(SoundstageAudioController.instance.playVerdictFanfare());
      }
    } else {
      await DailyCallSheetService.instance.refreshLeaderboard();
    }
  }

  void _scrollToSection(double fraction) {
    if (!_scrollController.hasClients) return;
    final double maxExtent = _scrollController.position.maxScrollExtent;
    final double target = (maxExtent * fraction).clamp(0.0, maxExtent).toDouble();
    unawaited(
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final WorkingActorStreakState streak =
        DailyCallSheetService.instance.cachedStreak ??
            WorkingActorStreakState(
              profileId: DailyCallSheetService.instance.resolveActiveProfileId(),
            );
    final List<DailyCallLeaderboardEntry> entries = _showFriendsBoard
        ? DailyCallSheetService.instance.friendEntries
        : DailyCallSheetService.instance.globalEntries;

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFFFFD700),
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).maybePop();
          },
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'DAILY CALL SHEET · ${_todaySpec.dateKeyUtc} UTC',
            style: GoogleFonts.bebasNeue(
              fontSize: 23,
              letterSpacing: 1.5,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'How Daily Call Sheet Works',
            icon: const Icon(
              Icons.help_outline_rounded,
              color: Color(0xFFFFD700),
              size: 20,
            ),
            onPressed: () {
              unawaited(
                InteractiveInstructionsScreen.show(
                  context,
                  initialTabIndex: 3,
                ),
              );
            },
          ),
          Container(
            margin: const EdgeInsets.only(right: 14, top: 10, bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF141824),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFFD700), width: 1.4),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'RESET ${_formatCountdown(_remainingUntilReset)}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF5DEB3),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: <Widget>[
            // Quick-Jump Studio Icon Rail
            StudioQuickJumpBar(
              compact: true,
              margin: const EdgeInsets.only(bottom: 12),
              items: <StudioQuickJumpItem>[
                StudioQuickJumpItem(
                  id: 'daily_scene',
                  label: 'Audition',
                  icon: Icons.assignment_rounded,
                  accentColor: const Color(0xFFFFD700),
                  onTap: () => _scrollToSection(0.18),
                ),
                StudioQuickJumpItem(
                  id: 'daily_streak',
                  label: 'Streak',
                  icon: Icons.local_fire_department_rounded,
                  accentColor: const Color(0xFFE11342),
                  badgeText: '${streak.currentStreak}D',
                  onTap: () => _scrollToSection(0.0),
                ),
                StudioQuickJumpItem(
                  id: 'daily_board',
                  label: 'Board',
                  icon: Icons.leaderboard_rounded,
                  accentColor: const Color(0xFF0CB6D4),
                  onTap: () => _scrollToSection(0.85),
                ),
                StudioQuickJumpItem(
                  id: 'roll_now',
                  label: 'Roll Take',
                  icon: Icons.videocam_rounded,
                  accentColor: const Color(0xFF10B981),
                  onTap: _rollDailyAudition,
                ),
              ],
            ),

            // Recent Completion Celebration Banner
            if (_recentRewardBanner != null) ...<Widget>[
              _buildRewardCelebrationCard(_recentRewardBanner!),
              const SizedBox(height: 12),
            ],

            // Working Actor Streak Card
            _buildWorkingActorStreakCard(streak),
            const SizedBox(height: 14),

            // Deterministic Audition of the Day Call Sheet
            _buildAuditionCallSheetCard(streak),
            const SizedBox(height: 16),

            // Global / Friends Daily Leaderboard
            _buildLeaderboardSection(entries),
          ],
        ),
      ),
    );
  }

  Widget _buildRewardCelebrationCard(DailyCallCompletionReward reward) {
    final String headline = reward.isSevenDayMilestone
        ? '🏆 7-DAY WORKING ACTOR MILESTONE! +${reward.bonusTokensAwarded} FREE AI TOKENS'
        : (reward.isNewDailyCompletion
            ? '🔥 DAILY CALL SHEET STAMPED! +${reward.bonusTokensAwarded} FREE AI TOKENS'
            : '🎬 NEW DAILY BEST LOCKED IN!');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF3B2406), Color(0xFF111827)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD700), width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.auto_awesome_rounded,
            color: Color(0xFFFFD700),
            size: 26,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  headline,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Working Actor Streak: ${reward.updatedStreak.currentStreak} Day${reward.updatedStreak.currentStreak == 1 ? '' : 's'} · Best Score Today: ${(reward.updatedStreak.todayBestScore ?? 0.0).toStringAsFixed(1)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkingActorStreakCard(WorkingActorStreakState streak) {
    final int cycleDays = streak.daysIntoSevenDayCycle;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF2B0912), Color(0xFF0B0E17)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE11342), width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0x33E11342),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFFD700), width: 1.8),
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  color: Color(0xFFFFD700),
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'WORKING ACTOR STREAK',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${streak.currentStreak} DAY${streak.currentStreak == 1 ? '' : 'S'} ACTIVE · BEST ${streak.bestStreak}D',
                        style: GoogleFonts.bebasNeue(
                          fontSize: 25,
                          letterSpacing: 1.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: streak.completedToday
                      ? const Color(0x2610B981)
                      : const Color(0x26FFD700),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: streak.completedToday
                        ? const Color(0xFF10B981)
                        : const Color(0xFFFFD700),
                  ),
                ),
                child: Text(
                  streak.completedToday ? '✓ STAMPED' : '+2 TOKENS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.8,
                    fontWeight: FontWeight.w900,
                    color: streak.completedToday
                        ? const Color(0xFF34D399)
                        : const Color(0xFFFFD700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 7-Day Milestone Ladder
          Row(
            children: List<Widget>.generate(7, (int idx) {
              final int dayNum = idx + 1;
              final bool filled = dayNum <= cycleDays;
              final bool isMilestone = dayNum == 7;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: idx < 6 ? 6 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: filled
                        ? (isMilestone
                            ? const Color(0xFFFFD700)
                            : const Color(0xFFE11342))
                        : const Color(0xFF121826),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isMilestone
                          ? const Color(0xFFFFD700)
                          : (filled
                              ? const Color(0xFFF5DEB3)
                              : const Color(0xFF334155)),
                      width: isMilestone ? 1.8 : 1.2,
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        isMilestone ? 'D7' : 'D$dayNum',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: filled && isMilestone
                              ? const Color(0xFF07090E)
                              : Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isMilestone ? '+5' : '+2',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 8.8,
                          fontWeight: FontWeight.w800,
                          color: filled && isMilestone
                              ? const Color(0xFF07090E)
                              : const Color(0xFFF5DEB3),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          const Text(
            'Complete 1 Daily Call Sheet every 24h UTC: earn +2 Free AI Tokens daily and a +5 Token bonus on every 7-day milestone!',
            style: TextStyle(
              fontSize: 11.2,
              color: Color(0xFFCBD5E1),
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuditionCallSheetCard(WorkingActorStreakState streak) {
    final ScenePrompt p = _todaySpec.prompt;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0D111C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD700), width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x26FFD700),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFD700)),
                ),
                child: const Text(
                  'AUDITION OF THE DAY · 30s · 0 TOKENS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _todaySpec.genreLabel,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0CB6D4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            p.title.toUpperCase(),
            style: GoogleFonts.cinzel(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'ROLE: ${p.characterName} · TARGET: ${p.emotionalTarget}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.8,
              fontWeight: FontWeight.w800,
              color: Color(0xFFF5DEB3),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'SIDES PREVIEW',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.2,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF94A3B8),
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  p.promptScript,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFFF8FAFC),
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '⚡ 15s CURVEBALL: ${_todaySpec.curveballTeaser}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF59E0B),
                  ),
                ),
              ],
            ),
          ),
          if (streak.todayBestScore != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0x1F10B981),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: Text(
                'TODAY\'S BEST TAKE: ${streak.todayBestScore!.toStringAsFixed(1)} / 100 (${streak.todayAttempts} attempt${streak.todayAttempts == 1 ? '' : 's'})',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.8,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF34D399),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: const Color(0xFF07090E),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFF05070B), width: 2.2),
                ),
              ),
              onPressed: _isRollingAudition ? null : _rollDailyAudition,
              icon: const Icon(Icons.videocam_rounded, size: 22),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  streak.completedToday
                      ? 'RE-ROLL TODAY\'S CALL SHEET TO BEAT YOUR SCORE →'
                      : 'ROLL TODAY\'S FREE DAILY AUDITION →',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardSection(List<DailyCallLeaderboardEntry> entries) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0F19),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF0CB6D4).withValues(alpha: 0.72),
          width: 1.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.leaderboard_rounded,
                color: Color(0xFF0CB6D4),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'DAILY CALL SHEET LEADERBOARD',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 20,
                      letterSpacing: 1.3,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (DailyCallSheetService.instance.isUsingOfflineLeaderboardFallback)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x26F59E0B),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: const Text(
                    'LOCAL BOARD',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _buildBoardToggleTab(
                  label: 'GLOBAL CALL SHEET',
                  selected: !_showFriendsBoard,
                  onTap: () => setState(() => _showFriendsBoard = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildBoardToggleTab(
                  label: 'FRIENDS & CAST',
                  selected: _showFriendsBoard,
                  onTap: () => setState(() => _showFriendsBoard = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: CircularProgressIndicator(
                  color: Color(0xFFFFD700),
                  strokeWidth: 2.5,
                ),
              ),
            )
          else if (entries.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF07090E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: const Text(
                'Be the first actor on today\'s Call Sheet! Roll the 30-second Audition of the Day to claim #1 and ignite your Working Actor Streak.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF94A3B8),
                  height: 1.4,
                ),
              ),
            )
          else
            Column(
              children: List<Widget>.generate(entries.length, (int idx) {
                final DailyCallLeaderboardEntry row = entries[idx];
                final bool top3 = idx < 3;
                final Color rankColor = idx == 0
                    ? const Color(0xFFFFD700)
                    : (idx == 1
                        ? const Color(0xFFE2E8F0)
                        : (idx == 2
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF64748B)));
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: row.isLocalUser
                        ? const Color(0x26FFD700)
                        : const Color(0xFF0E1320),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: row.isLocalUser
                          ? const Color(0xFFFFD700)
                          : (top3
                              ? rankColor.withValues(alpha: 0.6)
                              : const Color(0xFF1E293B)),
                      width: row.isLocalUser ? 1.8 : 1.1,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 28,
                        child: Text(
                          '#${idx + 1}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: rankColor,
                          ),
                        ),
                      ),
                      BoondocksAvatarPortrait(
                        archetype: resolveAvatarArchetype(row.avatarId),
                        size: 38,
                        isSelected: idx == 0,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '@${row.stageHandle}${row.isLocalUser ? ' (YOU)' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              '🔥 ${row.streakCount}D STREAK · ${row.attemptsCount} TAKE${row.attemptsCount == 1 ? '' : 'S'}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.8,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFF5DEB3),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        row.bestScore.toStringAsFixed(1),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFD700),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildBoardToggleTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0CB6D4) : const Color(0xFF121826),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFFF5DEB3) : const Color(0xFF334155),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: selected ? const Color(0xFF07090E) : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
