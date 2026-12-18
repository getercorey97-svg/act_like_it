import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../ui/game_settings_modal.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../webrtc_manager.dart';
import 'couch_quick_play_flow.dart';
import 'quick_play_catalog_15.dart';
import 'story_economy_guard.dart';
import 'story_state_manager.dart';
import '../multiplayer/universal_step_ack_engine.dart';

/// Play mode inside the unified Quick Play card: Solo Instant Roll or Couch Pass & Play (2-8).
enum QuickPlayPlayMode {
  solo,
  couchPassPlay,
}

/// Immutable snapshot of how many of the 15 Quick Play Parody Scenes the actor has mastered.
class QuickPlayMasteryStats {
  final int easyMastered;
  final int mediumMastered;
  final int hardMastered;

  const QuickPlayMasteryStats({
    this.easyMastered = 0,
    this.mediumMastered = 0,
    this.hardMastered = 0,
  });

  int get totalMastered =>
      (easyMastered + mediumMastered + hardMastered).clamp(0, 15).toInt();

  String get compactBreakdown =>
      'EASY $easyMastered/5 · MED $mediumMastered/5 · HARD $hardMastered/5';
}

/// True 1-Tap Single-Player & Couch Pass & Play Quick Play Controller ("1-TAP INSTANT ROLL").
///
/// Rules:
/// - Grants **2 Free Quick Plays per UTC day** tracked in `shared_preferences`
///   under `quick_play_free_used_YYYY_MM_DD`.
/// - Founder Admin (`isGodModeActive`) and VIP (`isVipUnlimitedActive`) get unlimited rolls.
/// - Beyond 2 free/day, consumes `1 AI Token` or opens `StoryEconomyGuard.showZeroTokenSheet`.
/// - Draws from the handcrafted **15-Scene Tiered Parody Catalog** (`quick_play_catalog_15.dart`)
///   respecting the persisted 4-pill filter (`SHUFFLE` | `EASY` | `MEDIUM` | `HARD`),
///   locks **100% AI Judging**, arms the 15s Curveball (plus Stone-Faced Hazard on `qp_hard_05`),
///   and supports BOTH Solo 1-Tap Roll AND Couch Pass & Play (2-8 local actors).
class QuickPlayController {
  QuickPlayController._();

  static const int kDailyFreeQuickPlays = 2;
  static const String _kPlayedHistoryKey = 'quick_play_recent_scene_ids_v2';
  static const String _kSelectedFilterKey = 'quick_play_selected_filter_v1';
  static const String _kShuffleTierCursorKey = 'quick_play_shuffle_tier_cursor_v1';
  static const String _kMasteredScenesKey = 'quick_play_mastered_scene_ids_v1';

  static final math.Random _rng = math.Random();
  static bool _stateHydrated = false;

  /// Reactive Solo vs. Couch Pass & Play (2-8) mode toggle for the Quick Play Dashboard card.
  static final ValueNotifier<QuickPlayPlayMode> selectedPlayMode =
      ValueNotifier<QuickPlayPlayMode>(QuickPlayPlayMode.solo);

  /// Reactive selected difficulty filter (`SHUFFLE` default) for Dashboard & Verdict strips.
  static final ValueNotifier<QuickPlayFilter> selectedFilter =
      ValueNotifier<QuickPlayFilter>(QuickPlayFilter.shuffle);

  /// Reactive mastery progress across Easy (5), Medium (5), and Hard (5).
  static final ValueNotifier<QuickPlayMasteryStats> masteryStats =
      ValueNotifier<QuickPlayMasteryStats>(const QuickPlayMasteryStats());

  static void setSelectedPlayMode(QuickPlayPlayMode mode) {
    HapticFeedback.selectionClick();
    selectedPlayMode.value = mode;
  }

  static String _todayQuotaKey() {
    final dateKey = StoryStateManager.todayUtcDateKey().replaceAll('-', '_');
    return 'quick_play_free_used_$dateKey';
  }

  /// Hydrates persisted Quick Play difficulty filter and mastery counters from `shared_preferences`.
  static Future<void> ensureStateLoaded({bool forceReload = false}) async {
    if (_stateHydrated && !forceReload) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedFilter = prefs.getString(_kSelectedFilterKey);
      selectedFilter.value = QuickPlayFilter.fromStorageKey(savedFilter);

      final masteredIds =
          (prefs.getStringList(_kMasteredScenesKey) ?? const <String>[])
              .toSet();
      masteryStats.value = _computeMasteryStats(masteredIds);
    } catch (_) {}
    _stateHydrated = true;
  }

  static QuickPlayMasteryStats _computeMasteryStats(Set<String> masteredIds) {
    int easy = 0;
    int medium = 0;
    int hard = 0;
    for (final scene in kQuickPlayCatalog15) {
      if (!masteredIds.contains(scene.id)) continue;
      switch (scene.difficulty) {
        case QuickPlayDifficulty.easy:
          easy += 1;
          break;
        case QuickPlayDifficulty.medium:
          medium += 1;
          break;
        case QuickPlayDifficulty.hard:
          hard += 1;
          break;
      }
    }
    return QuickPlayMasteryStats(
      easyMastered: easy.clamp(0, 5).toInt(),
      mediumMastered: medium.clamp(0, 5).toInt(),
      hardMastered: hard.clamp(0, 5).toInt(),
    );
  }

  /// Persists the player's tapped difficulty pill (`SHUFFLE` | `EASY` | `MEDIUM` | `HARD`).
  static Future<void> setSelectedFilter(QuickPlayFilter filter) async {
    HapticFeedback.selectionClick();
    selectedFilter.value = filter;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSelectedFilterKey, filter.storageKey);
    } catch (_) {}
  }

  /// Records a completed Quick Play scene towards the `EASY X/5 · MED Y/5 · HARD Z/5` badge.
  static Future<void> recordQuickPlayCompletion({
    required String sceneId,
    required double finalScore,
  }) async {
    if (QuickPlayCatalog.byId(sceneId) == null) return;
    if (!finalScore.isFinite || finalScore < 65.0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final mastered =
          (prefs.getStringList(_kMasteredScenesKey) ?? const <String>[])
              .toSet();
      if (mastered.add(sceneId)) {
        await prefs.setStringList(
          _kMasteredScenesKey,
          mastered.toList(growable: false),
        );
      }
      masteryStats.value = _computeMasteryStats(mastered);
    } catch (_) {}
  }

  /// Returns how many free Quick Plays remain today (`0..2`).
  static Future<int> getFreeQuickPlaysRemainingToday() async {
    if (AuthService.instance.isVipUnlimitedActive) {
      return kDailyFreeQuickPlays;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final used = prefs.getInt(_todayQuotaKey()) ?? 0;
      return (kDailyFreeQuickPlays - used).clamp(0, kDailyFreeQuickPlays).toInt();
    } catch (_) {
      return kDailyFreeQuickPlays;
    }
  }

  static Future<void> _incrementDailyFreeUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _todayQuotaKey();
      final used = prefs.getInt(key) ?? 0;
      await prefs.setInt(key, used + 1);
    } catch (_) {}
  }

  /// Picks a fresh, unplayed scene from the handcrafted 15-Scene Quick Play Parody Catalog.
  ///
  /// - In `SHUFFLE` mode: rotates cleanly `EASY -> MEDIUM -> HARD` without repeating
  ///   recently played scene IDs.
  /// - In `EASY`, `MEDIUM`, or `HARD` mode: draws strictly from that 5-scene tier.
  static Future<QuickPlayScene> pickUnplayedQuickPlayScene({
    QuickPlayFilter? filter,
    String? excludeSceneId,
  }) async {
    await ensureStateLoaded();
    final activeFilter = filter ?? selectedFilter.value;

    List<String> recentIds = <String>[];
    int shuffleCursor = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      recentIds = List<String>.from(
        prefs.getStringList(_kPlayedHistoryKey) ?? const <String>[],
      );
      shuffleCursor = prefs.getInt(_kShuffleTierCursorKey) ?? 0;
    } catch (_) {}

    final excluded = <String>{
      ...recentIds,
      if (excludeSceneId != null && excludeSceneId.isNotEmpty) excludeSceneId,
    };

    QuickPlayScene chosen;
    if (activeFilter == QuickPlayFilter.shuffle) {
      const rotation = <QuickPlayDifficulty>[
        QuickPlayDifficulty.easy,
        QuickPlayDifficulty.medium,
        QuickPlayDifficulty.hard,
      ];
      List<QuickPlayScene> pool = <QuickPlayScene>[];
      int chosenOffset = 0;

      // Rotate cleanly Easy -> Medium -> Hard looking for unplayed scenes
      for (int offset = 0; offset < rotation.length; offset++) {
        final tier = rotation[(shuffleCursor + offset) % rotation.length];
        final candidates = QuickPlayCatalog.byDifficulty(tier)
            .where((s) => !excluded.contains(s.id))
            .toList(growable: false);
        if (candidates.isNotEmpty) {
          pool = candidates;
          chosenOffset = offset;
          break;
        }
      }

      if (pool.isEmpty) {
        // Player cycled through all 15 scenes — reset recent history cleanly
        recentIds = <String>[];
        final tier = rotation[shuffleCursor % rotation.length];
        pool = QuickPlayCatalog.byDifficulty(tier)
            .where((s) => s.id != excludeSceneId)
            .toList(growable: false);
        if (pool.isEmpty) {
          pool = kQuickPlayCatalog15
              .where((s) => s.id != excludeSceneId)
              .toList(growable: false);
        }
        if (pool.isEmpty) pool = kQuickPlayCatalog15;
      }

      chosen = pool[_rng.nextInt(pool.length)];
      shuffleCursor = (shuffleCursor + chosenOffset + 1) % rotation.length;
    } else {
      final tier = activeFilter.targetDifficulty ?? QuickPlayDifficulty.easy;
      final tierScenes = QuickPlayCatalog.byDifficulty(tier);
      var pool = tierScenes
          .where((s) => !excluded.contains(s.id))
          .toList(growable: false);

      if (pool.isEmpty) {
        // Reset only this tier's played IDs so other tiers' history stays intact
        final tierIdSet = tierScenes.map((s) => s.id).toSet();
        recentIds.removeWhere(tierIdSet.contains);
        pool = tierScenes
            .where((s) => s.id != excludeSceneId)
            .toList(growable: false);
        if (pool.isEmpty) pool = tierScenes;
      }

      chosen = pool[_rng.nextInt(pool.length)];
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final updated = <String>[...recentIds, chosen.id];
      if (updated.length > 30) {
        updated.removeRange(0, updated.length - 30);
      }
      await prefs.setStringList(_kPlayedHistoryKey, updated);
      await prefs.setInt(_kShuffleTierCursorKey, shuffleCursor);
    } catch (_) {}

    return chosen;
  }

  /// Backwards-compatible helper returning the selected `ScenePrompt`.
  static Future<ScenePrompt> pickUnplayedParodyScene({
    String? excludeSceneId,
    QuickPlayFilter? filter,
  }) async {
    final chosen = await pickUnplayedQuickPlayScene(
      filter: filter,
      excludeSceneId: excludeSceneId,
    );
    return chosen.toScenePrompt();
  }

  /// Executes 1-Tap Quick Play: verifies quota/token, locks 100% AI Judging,
  /// arms the 15s Curveball + Stone-Faced Hazard (`qp_hard_05`), and pushes directly
  /// onto `LiveKitSoundstageScreen` (or replaces current screen from Verdict CTA).
  static Future<bool> launchInstantQuickPlay({
    required BuildContext context,
    QuickPlayFilter? filterOverride,
    String? excludeSceneId,
    bool replaceCurrentRoute = false,
  }) async {
    HapticFeedback.heavyImpact();
    final auth = AuthService.instance;

    if (!auth.isVipUnlimitedActive) {
      final remaining = await getFreeQuickPlaysRemainingToday();
      if (remaining > 0) {
        await _incrementDailyFreeUsage();
      } else {
        final spent = await auth.consumeAiToken();
        if (!spent) {
          if (context.mounted) {
            await StoryEconomyGuard.showZeroTokenSheet(
              context: context,
              headline: '2 / 2 FREE QUICK PLAYS USED TODAY',
              subheadline:
                  'Your 2 Free Quick Plays reset at midnight UTC. Earn +2 Free Tokens in the Cutting Room Floor or grab tokens to keep rolling!',
            );
          }
          return false;
        }
      }
    }

    final quickPlayScene = await pickUnplayedQuickPlayScene(
      filter: filterOverride,
      excludeSceneId: excludeSceneId,
    );
    final scene = quickPlayScene.toScenePrompt();

    // Lock 100% AI Director Judging (zero Peer/Social panels, zero Call Sheet dialog)
    // Arm 15-Second Director's Curveball + Stone-Faced Hazard when specified (`qp_hard_05`)
    GameSettingsModal.latestConfig = GameSettingsModal.latestConfig.copyWith(
      aiTelemetricsEnabled: true,
      peerJudgingEnabled: false,
      socialJudgingEnabled: false,
      screenTestDuetMode: false,
      stoneFacedNoLaughHazard: quickPlayScene.stoneFacedHazard,
      improvRouletteWildcard: quickPlayScene.improvCurveball.trim().isNotEmpty,
      lifeIsImprovMode: false,
      turnMode: 'pass_and_play',
    );

    final profile = auth.currentProfile;
    final actorId = profile?.userId ?? 'solo_quick_play_actor';
    final actorName = profile?.displayName ?? 'StageStar';
    final avatarId = auth.currentUserAvatar;

    final session = LobbySession(
      id: 'quick_play_${DateTime.now().millisecondsSinceEpoch}',
      roomCode: 'SOLOQP',
      hostId: actorId,
      selectedCategory: scene.category,
      status: 'in_progress',
      minPlayers: 1,
      maxPlayers: 1,
      activeActorId: actorId,
      activeScene: scene,
      roundNumber: 1,
      livekitRoomName: 'local_quick_play_${scene.id}',
      players: <LobbyPlayer>[
        LobbyPlayer(
          id: 'qp_$actorId',
          lobbyId: 'quick_play',
          userId: actorId,
          displayName: actorName,
          avatarArchetypeId: avatarId,
          isHost: true,
          isReady: true,
        ),
      ],
      currentPlayerIndex: 0,
      totalLocalPlayers: 1,
    );

    if (!context.mounted) return false;
    UniversalStepAckBus.instance.emit(
      mode: GameModeAckContext.quickPlaySolo,
      phase: MatchAckPhase.matchStart,
      playerNumber: 1,
      playerHandle: actorName,
      headline: '⚡ QUICK PLAY · PLAYER 1 START',
      subtitle: '"${scene.title}" (${scene.filmOrSeries})',
      isEndingAck: false,
    );
    final destination = LiveKitSoundstageScreen(
      lobbySession: session,
      localUserId: actorId,
      localDisplayName: actorName,
      isQuickPlayMode: true,
    );

    if (replaceCurrentRoute) {
      await Navigator.of(context).pushReplacement(
        StageSharedTransitionRoute(page: destination),
      );
    } else {
      await Navigator.of(context).push(
        StageSharedTransitionRoute(page: destination),
      );
    }
    return true;
  }

  /// Launches the synthesized Couch Pass & Play (2-8 local actors) Quick Play flow.
  static Future<bool> launchCouchPassAndPlay({
    required BuildContext context,
    QuickPlayFilter? filterOverride,
  }) async {
    await ensureStateLoaded();
    if (!context.mounted) return false;
    final activeFilter = filterOverride ?? selectedFilter.value;
    final CouchMatchConfig? config = await CouchPassPlaySetupSheet.show(
      context,
      initialFilter: activeFilter,
    );
    if (config == null || !context.mounted) return false;

    await Navigator.of(context).push(
      StageSharedTransitionRoute(
        page: CouchPassPlayMatchRunner(config: config),
      ),
    );
    return true;
  }
}
