import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import 'story_catalog_35.dart';
import 'story_models.dart';

/// Outcome returned after completing a Story Mode take inside `TriModalJudgingScreen`.
enum StoryTakeBand {
  aListBreakthrough, // >= 78.0
  survivedCut, // 65.0 - 77.9
  needsDetourOrMulligan, // < 65.0
}

class StoryTakeResolution {
  final StoryEpisode episode;
  final double finalScore;
  final StoryTakeBand band;
  final String? nextEpisodeId;
  final String? failingForwardEpisodeId;
  final StoryChoiceFork? choiceFork;
  final StoryEndingId? resolvedEnding;
  final bool triggersSeasonFinaleScreen;

  const StoryTakeResolution({
    required this.episode,
    required this.finalScore,
    required this.band,
    this.nextEpisodeId,
    this.failingForwardEpisodeId,
    this.choiceFork,
    this.resolvedEnding,
    this.triggersSeasonFinaleScreen = false,
  });
}

/// Persistent per-profile state manager for Single-Player Story Mode
/// ("HOLLYWOOD RISE — SEASON 1").
///
/// Syncs locally in `shared_preferences` (`story_progress_v1_<profileKey>`) AND
/// additively to Supabase `profiles.story_progress` via `AuthService.upsertAdditiveProfileFields`.
class StoryStateManager extends ChangeNotifier {
  StoryStateManager._internal();

  static final StoryStateManager instance = StoryStateManager._internal();

  static const String _kLocalKeyPrefix = 'story_progress_v1_';

  StoryProgressState _state = StoryProgressState.initial();
  String? _loadedProfileKey;
  bool _initialized = false;

  StoryProgressState get state => _state;
  bool get isInitialized => _initialized;

  StoryEpisode get currentEpisode => StoryCatalog.byId(_state.currentEpisodeId);

  String _activeProfileKey() {
    final profile = AuthService.instance.currentProfile;
    final raw = (profile?.userId ?? 'guest_local_actor').trim();
    return raw.isEmpty ? 'guest_local_actor' : raw;
  }

  static String todayUtcDateKey() {
    final now = DateTime.now().toUtc();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Hydrates Story progress for the currently signed-in Actor Profile.
  Future<StoryProgressState> ensureLoaded({bool forceReload = false}) async {
    final key = _activeProfileKey();
    if (_initialized && !forceReload && _loadedProfileKey == key) {
      return _state;
    }

    StoryProgressState? loaded;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kLocalKeyPrefix$key');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          loaded = StoryProgressState.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      }
    } catch (e) {
      debugPrint('StoryStateManager local hydrate notice: $e');
    }

    final cloudMap = AuthService.instance.currentProfile?.storyProgress;
    if (cloudMap != null && cloudMap.isNotEmpty) {
      try {
        final cloudState = StoryProgressState.fromJson(cloudMap);
        if (loaded == null ||
            cloudState.discoveredCount > loaded.discoveredCount ||
            cloudState.updatedAt.isAfter(loaded.updatedAt)) {
          loaded = cloudState;
        }
      } catch (e) {
        debugPrint('StoryStateManager cloud merge notice: $e');
      }
    }

    _state = loaded ?? StoryProgressState.initial();
    _loadedProfileKey = key;
    _initialized = true;
    notifyListeners();
    return _state;
  }

  /// True when the player still has their 1 Free Daily Story Call Sheet for Acts II–V today.
  bool get hasFreeDailyStoryCallSheetToday {
    if (AuthService.instance.isVipUnlimitedActive) return true;
    return _state.lastDailyStoryCallSheetDateUtc != todayUtcDateKey();
  }

  /// Human-readable countdown until next 00:00 UTC Free Daily Story Call Sheet reset.
  String get formattedDailyCallSheetCountdown {
    final now = DateTime.now().toUtc();
    final nextMidnight = DateTime.utc(now.year, now.month, now.day + 1);
    final diff = nextMidnight.difference(now);
    final hours = diff.inHours.clamp(0, 23).toInt().toString().padLeft(2, '0');
    final mins = (diff.inMinutes % 60).clamp(0, 59).toInt().toString().padLeft(2, '0');
    return '${hours}h ${mins}m';
  }

  Future<void> markDailyStoryCallSheetUsed() async {
    await ensureLoaded();
    _state = _state.copyWith(
      lastDailyStoryCallSheetDateUtc: todayUtcDateKey(),
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();
  }

  /// Marks an episode as discovered so the `X / 35 EPISODES DISCOVERED` tracker updates live.
  Future<void> markEpisodeDiscovered(String episodeId) async {
    await ensureLoaded();
    if (_state.discoveredEpisodeIds.contains(episodeId)) return;
    final updatedDiscovered = List<String>.from(_state.discoveredEpisodeIds)
      ..add(episodeId);
    _state = _state.copyWith(
      discoveredEpisodeIds: updatedDiscovered,
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();
  }

  /// Live Ending projection displayed in the Story Career Map based on choices so far.
  StoryEndingId get projectedEnding {
    final baselineScore = _state.bestEpisodeScores.isEmpty
        ? 78.0
        : math.max(72.0, _state.averageStoryScore);
    return resolveSeason1Ending(baselineScore);
  }

  /// Resolves the active Season 1 Ending based on player career choices, prestige, and comeback grit.
  StoryEndingId resolveSeason1Ending(double finaleScore) {
    if (_state.tabloidHeat >= _state.indieCred + 25) {
      return StoryEndingId.tabloidMogul;
    }
    if (_state.indieCred >= _state.tabloidHeat + 20 && finaleScore >= 70.0) {
      return StoryEndingId.indieCultLegend;
    }
    if (_state.survivedComebackArc && finaleScore < 90.0) {
      return StoryEndingId.comebackUnderdog;
    }
    if (finaleScore >= 78.0 || _state.prestigeScore >= 520) {
      return StoryEndingId.oscarTitan;
    }
    if (_state.survivedComebackArc) {
      return StoryEndingId.comebackUnderdog;
    }
    return StoryEndingId.oscarTitan;
  }

  /// Records a completed Story Mode take and computes the exact branching outcome.
  Future<StoryTakeResolution> recordEpisodePerformance({
    required StoryEpisode episode,
    required double finalScore,
  }) async {
    await ensureLoaded();
    final double safeScore = finalScore.isFinite ? finalScore.clamp(0.0, 100.0).toDouble() : 72.0;

    final discovered = <String>{..._state.discoveredEpisodeIds, episode.id};
    final completed = <String>{..._state.completedEpisodeIds};
    final bestScores = Map<String, double>.from(_state.bestEpisodeScores);
    final prevBest = bestScores[episode.id] ?? 0.0;
    if (safeScore > prevBest) {
      bestScores[episode.id] = safeScore;
    }

    final StoryTakeBand band;
    if (safeScore >= episode.aListThreshold) {
      band = StoryTakeBand.aListBreakthrough;
    } else if (safeScore >= episode.passThreshold) {
      band = StoryTakeBand.survivedCut;
    } else {
      band = StoryTakeBand.needsDetourOrMulligan;
    }

    int prestigeGain = 0;
    int boxOfficeGain = 0;
    bool survivedComeback = _state.survivedComebackArc;

    if (band == StoryTakeBand.aListBreakthrough) {
      completed.add(episode.id);
      prestigeGain = episode.isBossDuet ? 140 : 85;
      boxOfficeGain = (episode.boxOfficeRewardDollars * 1.25).round();
    } else if (band == StoryTakeBand.survivedCut) {
      completed.add(episode.id);
      prestigeGain = episode.isBossDuet ? 95 : 55;
      boxOfficeGain = episode.boxOfficeRewardDollars;
    } else {
      prestigeGain = 15;
      boxOfficeGain = (episode.boxOfficeRewardDollars * 0.35).round();
    }

    if (episode.isFailingForward && safeScore >= episode.passThreshold) {
      survivedComeback = true;
    }

    // If the player just finished the Act V Grand Finale Boss Duet (`s1_e31`),
    // route dynamically to one of the 4 distinct Season 1 Endings!
    String? nextTarget = episode.nextCoreEpisodeId;
    StoryEndingId? resolvedEnding = episode.endingId;
    bool triggersFinaleReward = false;
    final unlockedEndings = <String>{..._state.unlockedEndings};
    bool season1Completed = _state.season1Completed;
    bool newGamePlusUnlocked = _state.newGamePlusUnlocked;
    String? offerExpiryIso = _state.finaleOfferExpiresAtIso;

    if (episode.id == 's1_e31' && band != StoryTakeBand.needsDetourOrMulligan) {
      resolvedEnding = resolveSeason1Ending(safeScore);
      nextTarget = resolvedEnding.episodeId;
      discovered.add(resolvedEnding.episodeId);
    }

    if (episode.isEnding) {
      completed.add(episode.id);
      final ending = episode.endingId ?? resolveSeason1Ending(safeScore);
      resolvedEnding = ending;
      unlockedEndings.add(ending.id);
      season1Completed = true;
      newGamePlusUnlocked = true;
      triggersFinaleReward = true;
      offerExpiryIso ??=
          DateTime.now().toUtc().add(const Duration(hours: 48)).toIso8601String();
    }

    // Advance active pointer when pushing forward or completing the currently active episode,
    // without regressing Act IV/V progress if the player replays an earlier scene from the map.
    String nextActiveEpisodeId = _state.currentEpisodeId;
    int nextAct = _state.currentAct;
    if (band != StoryTakeBand.needsDetourOrMulligan &&
        episode.postShootChoiceFork == null &&
        nextTarget != null &&
        !episode.isEnding) {
      final targetEp = StoryCatalog.byId(nextTarget);
      final currentActiveEp = StoryCatalog.byId(_state.currentEpisodeId);
      discovered.add(targetEp.id);
      final shouldAdvancePointer = episode.id == _state.currentEpisodeId ||
          targetEp.episodeNumber > currentActiveEp.episodeNumber;
      if (shouldAdvancePointer) {
        nextActiveEpisodeId = targetEp.id;
        nextAct = targetEp.actNumber;
      }
    }

    _state = _state.copyWith(
      currentAct: nextAct,
      currentEpisodeId: nextActiveEpisodeId,
      discoveredEpisodeIds: discovered.toList(growable: false),
      completedEpisodeIds: completed.toList(growable: false),
      unlockedEndings: unlockedEndings.toList(growable: false),
      bestEpisodeScores: bestScores,
      prestigeScore: _state.prestigeScore + prestigeGain,
      careerBoxOfficeDollars: _state.careerBoxOfficeDollars + boxOfficeGain,
      survivedComebackArc: survivedComeback,
      season1Completed: season1Completed,
      newGamePlusUnlocked: newGamePlusUnlocked,
      finaleOfferExpiresAtIso: offerExpiryIso,
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();

    // Award Career XP into the actor's profile cleanly
    unawaited(AuthService.instance.addCareerXp(prestigeGain * 2));

    return StoryTakeResolution(
      episode: episode,
      finalScore: safeScore,
      band: band,
      nextEpisodeId: nextTarget,
      failingForwardEpisodeId: episode.failingForwardEpisodeId,
      choiceFork: band != StoryTakeBand.needsDetourOrMulligan
          ? episode.postShootChoiceFork
          : null,
      resolvedEnding: resolvedEnding,
      triggersSeasonFinaleScreen: triggersFinaleReward,
    );
  }

  /// Routes the player onto a free Failing-Forward B-movie/Infomercial detour (`<65.0`).
  Future<StoryEpisode> acceptFailingForwardDetour(String detourEpisodeId) async {
    await ensureLoaded();
    final detour = StoryCatalog.byId(detourEpisodeId);
    final discovered = <String>{..._state.discoveredEpisodeIds, detour.id};
    _state = _state.copyWith(
      currentAct: detour.actNumber,
      currentEpisodeId: detour.id,
      discoveredEpisodeIds: discovered.toList(growable: false),
      survivedComebackArc: true,
      tabloidHeat: _state.tabloidHeat + 10,
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();
    return detour;
  }

  /// Commits a Career Choice Fork (`14_choice_fork`), updating Indie Cred, Tabloid Heat,
  /// Rival Heat, Box Office, and routing into the chosen branch episode.
  Future<StoryEpisode> commitCareerChoice(StoryChoiceOption option) async {
    await ensureLoaded();
    final target = StoryCatalog.byId(option.targetEpisodeId);
    final discovered = <String>{..._state.discoveredEpisodeIds, target.id};
    _state = _state.copyWith(
      currentAct: target.actNumber,
      currentEpisodeId: target.id,
      discoveredEpisodeIds: discovered.toList(growable: false),
      indieCred: (_state.indieCred + option.indieCredDelta).clamp(0, 999).toInt(),
      tabloidHeat: (_state.tabloidHeat + option.tabloidHeatDelta).clamp(0, 999).toInt(),
      rivalHeat: (_state.rivalHeat + option.rivalHeatDelta).clamp(0, 999).toInt(),
      careerBoxOfficeDollars:
          _state.careerBoxOfficeDollars + option.boxOfficeDeltaDollars,
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();
    return target;
  }

  /// Claims the permanent Season 1 Finale Rewards:
  /// 1. FREE Tier 5 `24K Oscar Titan` Avatar (`$4.99` Value)
  /// 2. 1 FREE Paid 60-Scene Vault (`$2.99` Value) unlocked via `AuthService.unlockScenePack`
  /// 3. New Game+: Director's Cut unlock
  Future<void> claimSeason1FinaleRewards({
    required String chosenFreeVaultPackKey,
    bool equipOscarTitanNow = true,
  }) async {
    await ensureLoaded();
    await AuthService.instance.unlockScenePack(chosenFreeVaultPackKey);
    await AuthService.instance.unlockScenePack('avatar_oscar_titan_tier5');
    if (equipOscarTitanNow) {
      await AuthService.instance.updateAvatarArchetype('oscar_titan');
    }

    _state = _state.copyWith(
      season1Completed: true,
      rewardClaimed: true,
      unlockedOscarTitanAvatar: true,
      freeRewardVaultKey: chosenFreeVaultPackKey,
      newGamePlusUnlocked: true,
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();
  }

  /// Starts New Game+: Director's Cut while preserving all discovered branches (`X / 35`),
  /// unlocked endings, and claimed Tier 5 rewards!
  Future<StoryEpisode> startNewGamePlusDirectorsCut() async {
    await ensureLoaded();
    _state = _state.copyWith(
      currentAct: 1,
      currentEpisodeId: 's1_e01',
      newGamePlusUnlocked: true,
      newGamePlusActive: true,
      updatedAt: DateTime.now().toUtc(),
    );
    await _persist();
    return StoryCatalog.byId('s1_e01');
  }

  Future<void> _persist() async {
    final key = _activeProfileKey();
    final jsonMap = _state.toJson();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_kLocalKeyPrefix$key', jsonEncode(jsonMap));
    } catch (e) {
      debugPrint('StoryStateManager local persist notice: $e');
    }
    notifyListeners();

    // Additive cloud sync to Supabase profiles.story_progress (never throws/blocks gameplay)
    try {
      await AuthService.instance.upsertAdditiveProfileFields(
        storyProgress: jsonMap,
      );
    } catch (_) {}
  }
}
