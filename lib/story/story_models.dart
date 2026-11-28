import '../ui/lobby_models_and_realtime.dart';

/// Narrative branch classification for each of the 35 Season 1 episodes.
enum StoryRouteType {
  core('CORE EPISODE'),
  bossDuet('AI CO-STAR BOSS DUET'),
  failingForward('FAILING-FORWARD DETOUR'),
  careerChoice('CAREER CHOICE BRANCH'),
  ending('SEASON 1 ENDING');

  final String badgeLabel;
  const StoryRouteType(this.badgeLabel);
}

/// The 4 distinct unlockable Season 1 Finale Endings.
enum StoryEndingId {
  oscarTitan(
    id: 'ending_oscar_titan',
    episodeId: 's1_e32',
    title: '24K OSCAR TITAN',
    subtitle: 'Unanimous Academy legend · Highest prestige & box office triumph',
  ),
  indieCultLegend(
    id: 'ending_indie_cult_legend',
    episodeId: 's1_e33',
    title: 'INDIE CULT LEGEND',
    subtitle: 'Festival darling · Refused to sell out and reshaped cinema',
  ),
  tabloidMogul(
    id: 'ending_tabloid_mogul',
    episodeId: 's1_e34',
    title: 'NOTORIOUS TABLOID MOGUL',
    subtitle: 'Owned every headline · Turned chaos into a billion-dollar empire',
  ),
  comebackUnderdog(
    id: 'ending_comeback_underdog',
    episodeId: 's1_e35',
    title: 'THE COMEBACK UNDERDOG',
    subtitle: 'Rose from 3 AM infomercials to steal the standing ovation',
  );

  final String id;
  final String episodeId;
  final String title;
  final String subtitle;

  const StoryEndingId({
    required this.id,
    required this.episodeId,
    required this.title,
    required this.subtitle,
  });

  static StoryEndingId? fromId(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final e in StoryEndingId.values) {
      if (e.id == raw || e.episodeId == raw) return e;
    }
    return null;
  }
}

/// Single graphic-novel dialogue beat displayed before rolling camera.
class StoryDialogueBeat {
  final String speakerId;
  final String speakerName;
  final String speakerRole;
  final String line;
  final String moodTag;

  const StoryDialogueBeat({
    required this.speakerId,
    required this.speakerName,
    required this.speakerRole,
    required this.line,
    this.moodTag = 'DRAMATIC',
  });
}

/// One of two selectable paths at a Career Choice Fork (`14_choice_fork`).
class StoryChoiceOption {
  final String id;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final String targetEpisodeId;
  final int indieCredDelta;
  final int tabloidHeatDelta;
  final int rivalHeatDelta;
  final int boxOfficeDeltaDollars;

  const StoryChoiceOption({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.targetEpisodeId,
    this.indieCredDelta = 0,
    this.tabloidHeatDelta = 0,
    this.rivalHeatDelta = 0,
    this.boxOfficeDeltaDollars = 0,
  });
}

/// Interactive split-screen Career Choice Fork presented after key episodes.
class StoryChoiceFork {
  final String promptHeadline;
  final String subheadline;
  final StoryChoiceOption leftOption;
  final StoryChoiceOption rightOption;

  const StoryChoiceFork({
    required this.promptHeadline,
    required this.subheadline,
    required this.leftOption,
    required this.rightOption,
  });
}

/// Complete immutable definition of one Season 1 Story Mode Episode (`s1_e01`..`s1_e35`).
class StoryEpisode {
  final String id;
  final int episodeNumber;
  final int actNumber; // 1..5
  final String actTitle;
  final String title;
  final String subtitle;
  final StoryRouteType routeType;
  final String leadCharacterId;
  final String? bossCoStarId;
  final String? bossCoStarName;
  final String? cutsceneOverrideKey;
  final List<StoryDialogueBeat> dialogueBeats;
  final String sceneTitle;
  final String filmOrSeriesParody;
  final String roleName;
  final String scriptWithCues;
  final String duetLeadA;
  final String duetLeadB;
  final String directorCue;
  final String emotionalTarget;
  final String improvCurveball;
  final bool mandatoryCurveball;
  final bool stoneFacedHazard;
  final double passThreshold;
  final double aListThreshold;
  final int durationSeconds;
  final String? nextCoreEpisodeId;
  final String? failingForwardEpisodeId;
  final StoryChoiceFork? postShootChoiceFork;
  final StoryEndingId? endingId;
  final int boxOfficeRewardDollars;
  final String postShootWinLine;
  final String postShootPassLine;
  final String postShootFailTaunt;

  const StoryEpisode({
    required this.id,
    required this.episodeNumber,
    required this.actNumber,
    required this.actTitle,
    required this.title,
    required this.subtitle,
    required this.routeType,
    required this.leadCharacterId,
    this.bossCoStarId,
    this.bossCoStarName,
    this.cutsceneOverrideKey,
    required this.dialogueBeats,
    required this.sceneTitle,
    required this.filmOrSeriesParody,
    required this.roleName,
    required this.scriptWithCues,
    this.duetLeadA = '',
    this.duetLeadB = '',
    required this.directorCue,
    required this.emotionalTarget,
    required this.improvCurveball,
    this.mandatoryCurveball = false,
    this.stoneFacedHazard = false,
    this.passThreshold = 65.0,
    this.aListThreshold = 78.0,
    this.durationSeconds = 35,
    this.nextCoreEpisodeId,
    this.failingForwardEpisodeId,
    this.postShootChoiceFork,
    this.endingId,
    this.boxOfficeRewardDollars = 250000,
    this.postShootWinLine = '',
    this.postShootPassLine = '',
    this.postShootFailTaunt = '',
  });

  bool get isBossDuet => routeType == StoryRouteType.bossDuet;
  bool get isFailingForward => routeType == StoryRouteType.failingForward;
  bool get isEnding => routeType == StoryRouteType.ending;
  bool get isActOneFree => actNumber == 1;

  /// Returns the handcrafted post-shoot reaction beat matching the player's verdict band.
  String reactionBeatForScore(double score) {
    if (score >= aListThreshold) {
      return postShootWinLine.trim().isNotEmpty
          ? postShootWinLine.trim()
          : 'The soundstage goes dead silent—then erupts. You just stole the whole movie.';
    }
    if (score >= passThreshold) {
      return postShootPassLine.trim().isNotEmpty
          ? postShootPassLine.trim()
          : 'Solid take. You made the final cut and kept your name above the title.';
    }
    return postShootFailTaunt.trim().isNotEmpty
        ? postShootFailTaunt.trim()
        : 'Cut! The studio execs are sweating—take a hilarious Failing-Forward detour or burn 1 AI Token for a Director\'s Mulligan.';
  }

  /// Converts this episode into a live `ScenePrompt` consumed by `LiveKitSoundstageScreen`
  /// and `TriModalJudgingScreen` without modifying any existing judging contracts.
  ScenePrompt toScenePrompt({bool directorsCutNewGamePlus = false}) {
    final effectiveDifficulty = directorsCutNewGamePlus
        ? 5
        : (actNumber + 1).clamp(2, 5).toInt();
    return ScenePrompt(
      id: 'story_$id',
      category: SceneCategory.era2000To2026,
      title: sceneTitle,
      filmOrSeries: '$filmOrSeriesParody · ACT $actNumber',
      releaseYear: 2026,
      characterName: roleName,
      promptScript: scriptWithCues,
      duetLeadA: duetLeadA,
      duetLeadB: duetLeadB,
      directorCue: directorsCutNewGamePlus
          ? '$directorCue [DIRECTOR\'S CUT: Zero hesitation, maximum emotional range.]'
          : directorCue,
      emotionalTarget: emotionalTarget,
      improvTwist: improvCurveball,
      is18Plus: false,
      durationSeconds: durationSeconds,
      difficultyTier: effectiveDifficulty,
    );
  }
}

/// Career Prestige Tier badge displayed on the Dashboard Story Card & Story Hub.
class StoryPrestigeTier {
  final String label;
  final String rankCode;
  final int minPrestige;

  const StoryPrestigeTier({
    required this.label,
    required this.rankCode,
    required this.minPrestige,
  });

  static StoryPrestigeTier resolve(int prestigeScore, bool season1Completed) {
    if (season1Completed || prestigeScore >= 900) {
      return const StoryPrestigeTier(
        label: '24K ACADEMY TITAN',
        rankCode: 'TIER V',
        minPrestige: 900,
      );
    }
    if (prestigeScore >= 650) {
      return const StoryPrestigeTier(
        label: 'A-LIST HEADLINER',
        rankCode: 'TIER IV',
        minPrestige: 650,
      );
    }
    if (prestigeScore >= 400) {
      return const StoryPrestigeTier(
        label: 'TABLOID SENSATION',
        rankCode: 'TIER III',
        minPrestige: 400,
      );
    }
    if (prestigeScore >= 180) {
      return const StoryPrestigeTier(
        label: 'INDIE BREAKOUT',
        rankCode: 'TIER II',
        minPrestige: 180,
      );
    }
    return const StoryPrestigeTier(
      label: 'COFFEE-SHOP DREAMER',
      rankCode: 'TIER I',
      minPrestige: 0,
    );
  }
}

/// Persistent per-profile Story Mode progression synced locally (`shared_preferences`)
/// and additively to Supabase `profiles.story_progress` (JSONB).
class StoryProgressState {
  final int currentAct;
  final String currentEpisodeId;
  final List<String> discoveredEpisodeIds;
  final List<String> completedEpisodeIds;
  final List<String> unlockedEndings;
  final Map<String, double> bestEpisodeScores;
  final int prestigeScore;
  final int indieCred;
  final int tabloidHeat;
  final int rivalHeat;
  final int careerBoxOfficeDollars;
  final bool survivedComebackArc;
  final bool season1Completed;
  final bool rewardClaimed;
  final bool unlockedOscarTitanAvatar;
  final String? freeRewardVaultKey;
  final bool newGamePlusUnlocked;
  final bool newGamePlusActive;
  final String? lastDailyStoryCallSheetDateUtc;
  final String? finaleOfferExpiresAtIso;
  final DateTime updatedAt;

  const StoryProgressState({
    this.currentAct = 1,
    this.currentEpisodeId = 's1_e01',
    this.discoveredEpisodeIds = const <String>['s1_e01'],
    this.completedEpisodeIds = const <String>[],
    this.unlockedEndings = const <String>[],
    this.bestEpisodeScores = const <String, double>{},
    this.prestigeScore = 0,
    this.indieCred = 10,
    this.tabloidHeat = 10,
    this.rivalHeat = 15,
    this.careerBoxOfficeDollars = 0,
    this.survivedComebackArc = false,
    this.season1Completed = false,
    this.rewardClaimed = false,
    this.unlockedOscarTitanAvatar = false,
    this.freeRewardVaultKey,
    this.newGamePlusUnlocked = false,
    this.newGamePlusActive = false,
    this.lastDailyStoryCallSheetDateUtc,
    this.finaleOfferExpiresAtIso,
    required this.updatedAt,
  });

  factory StoryProgressState.initial() => StoryProgressState(
        updatedAt: DateTime.now().toUtc(),
      );

  int get discoveredCount => discoveredEpisodeIds.toSet().length.clamp(0, 35).toInt();

  StoryPrestigeTier get prestigeTier =>
      StoryPrestigeTier.resolve(prestigeScore, season1Completed);

  double get averageStoryScore {
    if (bestEpisodeScores.isEmpty) return 0.0;
    final total = bestEpisodeScores.values.fold<double>(0.0, (a, b) => a + b);
    return total / bestEpisodeScores.length;
  }

  StoryProgressState copyWith({
    int? currentAct,
    String? currentEpisodeId,
    List<String>? discoveredEpisodeIds,
    List<String>? completedEpisodeIds,
    List<String>? unlockedEndings,
    Map<String, double>? bestEpisodeScores,
    int? prestigeScore,
    int? indieCred,
    int? tabloidHeat,
    int? rivalHeat,
    int? careerBoxOfficeDollars,
    bool? survivedComebackArc,
    bool? season1Completed,
    bool? rewardClaimed,
    bool? unlockedOscarTitanAvatar,
    String? freeRewardVaultKey,
    bool? newGamePlusUnlocked,
    bool? newGamePlusActive,
    String? lastDailyStoryCallSheetDateUtc,
    String? finaleOfferExpiresAtIso,
    DateTime? updatedAt,
  }) {
    return StoryProgressState(
      currentAct: currentAct ?? this.currentAct,
      currentEpisodeId: currentEpisodeId ?? this.currentEpisodeId,
      discoveredEpisodeIds: discoveredEpisodeIds ?? this.discoveredEpisodeIds,
      completedEpisodeIds: completedEpisodeIds ?? this.completedEpisodeIds,
      unlockedEndings: unlockedEndings ?? this.unlockedEndings,
      bestEpisodeScores: bestEpisodeScores ?? this.bestEpisodeScores,
      prestigeScore: prestigeScore ?? this.prestigeScore,
      indieCred: indieCred ?? this.indieCred,
      tabloidHeat: tabloidHeat ?? this.tabloidHeat,
      rivalHeat: rivalHeat ?? this.rivalHeat,
      careerBoxOfficeDollars:
          careerBoxOfficeDollars ?? this.careerBoxOfficeDollars,
      survivedComebackArc: survivedComebackArc ?? this.survivedComebackArc,
      season1Completed: season1Completed ?? this.season1Completed,
      rewardClaimed: rewardClaimed ?? this.rewardClaimed,
      unlockedOscarTitanAvatar:
          unlockedOscarTitanAvatar ?? this.unlockedOscarTitanAvatar,
      freeRewardVaultKey: freeRewardVaultKey ?? this.freeRewardVaultKey,
      newGamePlusUnlocked: newGamePlusUnlocked ?? this.newGamePlusUnlocked,
      newGamePlusActive: newGamePlusActive ?? this.newGamePlusActive,
      lastDailyStoryCallSheetDateUtc:
          lastDailyStoryCallSheetDateUtc ?? this.lastDailyStoryCallSheetDateUtc,
      finaleOfferExpiresAtIso:
          finaleOfferExpiresAtIso ?? this.finaleOfferExpiresAtIso,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'current_act': currentAct,
      'current_episode_id': currentEpisodeId,
      'discovered_episode_ids': discoveredEpisodeIds,
      'completed_episode_ids': completedEpisodeIds,
      'unlocked_endings': unlockedEndings,
      'best_episode_scores': bestEpisodeScores,
      'prestige_score': prestigeScore,
      'indie_cred': indieCred,
      'tabloid_heat': tabloidHeat,
      'rival_heat': rivalHeat,
      'career_box_office_dollars': careerBoxOfficeDollars,
      'survived_comeback_arc': survivedComebackArc,
      'season_1_completed': season1Completed,
      'reward_claimed': rewardClaimed,
      'unlocked_oscar_titan_avatar': unlockedOscarTitanAvatar,
      if (freeRewardVaultKey != null)
        'free_reward_vault_key': freeRewardVaultKey,
      'new_game_plus_unlocked': newGamePlusUnlocked,
      'new_game_plus_active': newGamePlusActive,
      if (lastDailyStoryCallSheetDateUtc != null)
        'last_daily_story_call_sheet_date_utc': lastDailyStoryCallSheetDateUtc,
      if (finaleOfferExpiresAtIso != null)
        'finale_offer_expires_at_iso': finaleOfferExpiresAtIso,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory StoryProgressState.fromJson(Map<String, dynamic> json) {
    List<String> parseList(dynamic raw, List<String> fallback) {
      if (raw is List) {
        return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
      return fallback;
    }

    final scores = <String, double>{};
    if (json['best_episode_scores'] is Map) {
      (json['best_episode_scores'] as Map).forEach((k, v) {
        final parsed = (v as num?)?.toDouble();
        if (parsed != null && parsed.isFinite) {
          scores[k.toString()] = parsed;
        }
      });
    }

    return StoryProgressState(
      currentAct: ((json['current_act'] as num?)?.toInt() ?? 1).clamp(1, 5).toInt(),
      currentEpisodeId: (json['current_episode_id'] ?? 's1_e01').toString(),
      discoveredEpisodeIds: parseList(
        json['discovered_episode_ids'],
        const <String>['s1_e01'],
      ),
      completedEpisodeIds: parseList(
        json['completed_episode_ids'],
        const <String>[],
      ),
      unlockedEndings: parseList(
        json['unlocked_endings'],
        const <String>[],
      ),
      bestEpisodeScores: scores,
      prestigeScore: (json['prestige_score'] as num?)?.toInt() ?? 0,
      indieCred: (json['indie_cred'] as num?)?.toInt() ?? 10,
      tabloidHeat: (json['tabloid_heat'] as num?)?.toInt() ?? 10,
      rivalHeat: (json['rival_heat'] as num?)?.toInt() ?? 15,
      careerBoxOfficeDollars:
          (json['career_box_office_dollars'] as num?)?.toInt() ?? 0,
      survivedComebackArc: json['survived_comeback_arc'] == true,
      season1Completed: json['season_1_completed'] == true,
      rewardClaimed: json['reward_claimed'] == true,
      unlockedOscarTitanAvatar: json['unlocked_oscar_titan_avatar'] == true,
      freeRewardVaultKey: json['free_reward_vault_key']?.toString(),
      newGamePlusUnlocked: json['new_game_plus_unlocked'] == true,
      newGamePlusActive: json['new_game_plus_active'] == true,
      lastDailyStoryCallSheetDateUtc:
          json['last_daily_story_call_sheet_date_utc']?.toString(),
      finaleOfferExpiresAtIso: json['finale_offer_expires_at_iso']?.toString(),
      updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}') ??
          DateTime.now().toUtc(),
    );
  }
}
