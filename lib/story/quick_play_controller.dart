import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../ui/game_settings_modal.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../webrtc_manager.dart';
import 'story_economy_guard.dart';
import 'story_state_manager.dart';

/// True 1-Tap Single-Player Quick Play Controller ("1-TAP INSTANT ROLL").
///
/// Rules:
/// - Grants **2 Free Quick Plays per UTC day** tracked in `shared_preferences`
///   under `quick_play_free_used_YYYY_MM_DD`.
/// - Founder Admin (`isGodModeActive`) and VIP (`isVipUnlimitedActive`) get unlimited rolls.
/// - Beyond 2 free/day, consumes `1 AI Token` or opens `StoryEconomyGuard.showZeroTokenSheet`.
/// - Automatically picks an unplayed Copyright-Safe Parody Scene, locks **100% AI Judging**
///   (`aiTelemetricsEnabled: true, peerJudgingEnabled: false, socialJudgingEnabled: false`),
///   and launches straight into `LiveKitSoundstageScreen` with ZERO Call Sheet menus!
class QuickPlayController {
  QuickPlayController._();

  static const int kDailyFreeQuickPlays = 2;
  static const String _kPlayedHistoryKey = 'quick_play_recent_scene_ids_v1';
  static final math.Random _rng = math.Random();

  static String _todayQuotaKey() {
    final dateKey = StoryStateManager.todayUtcDateKey().replaceAll('-', '_');
    return 'quick_play_free_used_$dateKey';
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

  /// Picks a fresh, unplayed Copyright-Safe Parody Scene from `kBuiltInSceneVault`.
  static Future<ScenePrompt> pickUnplayedParodyScene({
    String? excludeSceneId,
  }) async {
    final allGeneralScenes = <ScenePrompt>[
      for (final list in kBuiltInSceneVault.values)
        ...list.where((s) => !s.is18Plus),
    ];
    if (allGeneralScenes.isEmpty) {
      return kBuiltInSceneVault[SceneCategory.era1970To1999]!.first;
    }

    List<String> recentIds = <String>[];
    try {
      final prefs = await SharedPreferences.getInstance();
      recentIds = prefs.getStringList(_kPlayedHistoryKey) ?? <String>[];
    } catch (_) {}

    final excluded = <String>{
      ...recentIds,
      if (excludeSceneId != null && excludeSceneId.isNotEmpty) excludeSceneId,
    };

    var pool = allGeneralScenes
        .where((s) => !excluded.contains(s.id))
        .toList(growable: false);

    if (pool.isEmpty) {
      // Player cycled through the vault — reset recent history and keep excluding just the last scene
      recentIds = <String>[];
      pool = allGeneralScenes
          .where((s) => s.id != excludeSceneId)
          .toList(growable: false);
      if (pool.isEmpty) pool = allGeneralScenes;
    }

    final chosen = pool[_rng.nextInt(pool.length)];

    try {
      final prefs = await SharedPreferences.getInstance();
      final updated = <String>[...recentIds, chosen.id];
      if (updated.length > 40) {
        updated.removeRange(0, updated.length - 40);
      }
      await prefs.setStringList(_kPlayedHistoryKey, updated);
    } catch (_) {}

    return chosen;
  }

  /// Executes 1-Tap Quick Play: verifies quota/token, locks 100% AI Judging,
  /// and pushes directly onto `LiveKitSoundstageScreen` (or replaces current screen
  /// when triggered from "NEXT QUICK PLAY SCENE" on the verdict screen).
  static Future<bool> launchInstantQuickPlay({
    required BuildContext context,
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

    final scene = await pickUnplayedParodyScene(excludeSceneId: excludeSceneId);

    // Lock 100% AI Director Judging (zero Peer/Social panels, zero Call Sheet dialog)
    GameSettingsModal.latestConfig = GameSettingsModal.latestConfig.copyWith(
      aiTelemetricsEnabled: true,
      peerJudgingEnabled: false,
      socialJudgingEnabled: false,
      screenTestDuetMode: false,
      stoneFacedNoLaughHazard: false,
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
}
