import 'package:flutter/foundation.dart';

/// Immutable media pair for a Story Mode card, Act backdrop, or Cutscene.
/// Always specifies a crisp `.webp` poster plus an optional `.mp4` video layer,
/// and supports optional Supabase Storage CDN delivery via `--dart-define=STORY_MEDIA_CDN_BASE_URL=...`.
class StoryMediaSlot {
  final String key;
  final String label;
  final String? stillAssetPath;
  final String? videoAssetPath;
  final bool isSilentLoop;
  final bool isCutscene;

  const StoryMediaSlot({
    required this.key,
    required this.label,
    this.stillAssetPath,
    this.videoAssetPath,
    this.isSilentLoop = true,
    this.isCutscene = false,
  });

  /// Resolves an optional remote CDN URL when `STORY_MEDIA_CDN_BASE_URL` is configured
  /// so heavy `.mp4` streams can also be served from Supabase Storage without bloating APK size.
  String? get remoteVideoUrl =>
      StoryAssetRegistry.resolveCdnUrl(videoAssetPath);

  String? get remoteStillUrl =>
      StoryAssetRegistry.resolveCdnUrl(stillAssetPath);
}

/// Complete registry of all 37 verified visual & animated assets for
/// "ACT LIKE IT — Single-Player Quick Play & Hollywood Rise Season 1".
///
/// Breakdown (37 total):
/// - 10 `.webp` stills (`assets/story_mode/stills/`)
/// - 7 silent `.mp4` UI loops (`assets/story_mode/loops/`)
/// - 6 full-audio `.mp4` cutscenes (`assets/story_mode/cutscenes/`)
/// - 14 `.webp` character portraits (`assets/characters/` + `15_reward_oscar_titan.webp`)
class StoryAssetRegistry {
  StoryAssetRegistry._();

  static const String manifestPath = 'assets/master_assets_manifest.json';
  static const String newAssets101ManifestPath =
      'assets/new_assets101_manifest.json';

  /// Optional CDN base URL (e.g. `https://<project>.supabase.co/storage/v1/object/public/story-media`)
  static const String _cdnBaseUrl = String.fromEnvironment(
    'STORY_MEDIA_CDN_BASE_URL',
    defaultValue: '',
  );

  static String? resolveCdnUrl(String? assetPath) {
    if (assetPath == null || assetPath.isEmpty) return null;
    final base = _cdnBaseUrl.trim();
    if (base.isEmpty) return null;
    final normalizedBase =
        base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    final cleanRelative = assetPath.startsWith('assets/')
        ? assetPath.substring('assets/'.length)
        : assetPath;
    return '$normalizedBase/$cleanRelative';
  }

  // ---------------------------------------------------------------------------
  // VERIFIED `.webp` STILLS (1:1 WITH `assets/story_mode/stills/` ON DISK)
  // ---------------------------------------------------------------------------
  static const String stillStoryDoor =
      'assets/story_mode/stills/01_story_door.webp';
  static const String stillQuickPlayCard =
      'assets/story_mode/stills/02_quick_play_card.webp';
  static const String stillAct1CastingRoom =
      'assets/story_mode/stills/03_act1_casting_room.webp';
  static const String stillAct2NoirBacklot =
      'assets/story_mode/stills/04_act2_noir_backlot.webp';
  static const String stillAct3PaparazziAmbush =
      'assets/story_mode/stills/05_act3_paparazzi_ambush.webp';
  static const String stillAct4StudioPenthouse =
      'assets/story_mode/stills/06_act4_studio_penthouse.webp';
  static const String stillAct5AcademyStage =
      'assets/story_mode/stills/07_act5_academy_stage.webp';
  static const String stillRivalPreston =
      'assets/story_mode/stills/08_rival_preston.webp';
  static const String stillRivalValentina =
      'assets/story_mode/stills/09_rival_valentina.webp';
  static const String stillComebackInfomercial =
      'assets/story_mode/stills/13_comeback_infomercial.webp';
  static const String stillChoiceFork =
      'assets/story_mode/stills/14_choice_fork.webp';
  static const String stillRewardGoldenEnvelope =
      'assets/story_mode/stills/16_reward_golden_envelope.webp';
  static const String stillRewardOscarTitan =
      'assets/characters/oscar_titan.jpg';

  // Backward-compatible aliases so existing callers remain 100% intact
  static const String stillAct1CoffeeAudition = stillAct1CastingRoom;
  static const String stillAct2IndieFestival = stillAct2NoirBacklot;
  static const String stillAct3PaparazziGauntlet = stillAct3PaparazziAmbush;
  static const String stillAct4BlockbusterSet = stillAct4StudioPenthouse;

  static const List<String> allTenStills = <String>[
    stillStoryDoor,
    stillQuickPlayCard,
    stillAct1CastingRoom,
    stillAct2NoirBacklot,
    stillAct3PaparazziAmbush,
    stillAct4StudioPenthouse,
    stillAct5AcademyStage,
    stillRivalPreston,
    stillRivalValentina,
    stillComebackInfomercial,
    stillChoiceFork,
    stillRewardGoldenEnvelope,
  ];

  // ---------------------------------------------------------------------------
  // VERIFIED SILENT `.mp4` UI LOOPS (1:1 WITH `assets/story_mode/loops/` & MANIFEST)
  // ---------------------------------------------------------------------------
  static const String loopStoryDoor =
      'assets/story_mode/loops/01_story_door.mp4';
  static const String loopQuickPlayCard =
      'assets/story_mode/loops/02_quick_play_card.mp4';
  static const String loopAct1CastingRoom =
      'assets/story_mode/loops/03_act1_casting_room.mp4';
  static const String loopAct2NoirBacklot =
      'assets/story_mode/loops/04_act2_noir_backlot.mp4';
  static const String loopAct4StudioPenthouse =
      'assets/story_mode/loops/06_act4_studio_penthouse.mp4';
  static const String loopChoiceFork =
      'assets/story_mode/loops/14_choice_fork.mp4';
  static const String loopRewardOscarTitan =
      'assets/story_mode/loops/15_reward_oscar_titan.mp4';

  // Backward-compatible aliases
  static const String loopAct1CoffeeAudition = loopAct1CastingRoom;
  static const String loopAct2IndieFestival = loopAct2NoirBacklot;
  static const String loopAct3PaparazziGauntlet =
      'assets/story_mode/cutscenes/05_act3_paparazzi_ambush.mp4';
  static const String loopAct4BlockbusterSet = loopAct4StudioPenthouse;

  static const List<String> allSevenSilentLoops = <String>[
    loopStoryDoor,
    loopQuickPlayCard,
    loopAct1CastingRoom,
    loopAct2NoirBacklot,
    loopAct4StudioPenthouse,
    loopChoiceFork,
    loopRewardOscarTitan,
  ];

  // ---------------------------------------------------------------------------
  // VERIFIED FULL-AUDIO `.mp4` CUTSCENES (1:1 WITH MANIFEST / CDN)
  // ---------------------------------------------------------------------------
  static const String cutsceneAct3PaparazziAmbush =
      'assets/story_mode/cutscenes/05_act3_paparazzi_ambush.mp4';
  static const String cutsceneAct5AcademyStage =
      'assets/story_mode/cutscenes/07_act5_academy_stage.mp4';
  static const String cutsceneRivalPreston =
      'assets/story_mode/cutscenes/08_rival_preston.mp4';
  static const String cutsceneRivalValentina =
      'assets/story_mode/cutscenes/09_rival_valentina.mp4';
  static const String cutsceneComebackInfomercial =
      'assets/story_mode/cutscenes/13_comeback_infomercial.mp4';
  static const String cutsceneRewardGoldenEnvelope =
      'assets/story_mode/cutscenes/16_reward_golden_envelope.mp4';

  // Backward-compatible aliases
  static const String cutsceneAct1Call = loopAct1CastingRoom;
  static const String cutsceneAct2Breakout = loopAct2NoirBacklot;
  static const String cutsceneAct3Scandal = cutsceneAct3PaparazziAmbush;
  static const String cutsceneAct4Showdown = loopAct4StudioPenthouse;
  static const String cutsceneRewardOscarTitan = loopRewardOscarTitan;

  static const List<String> allSixCutscenes = <String>[
    cutsceneAct3PaparazziAmbush,
    cutsceneAct5AcademyStage,
    cutsceneRivalPreston,
    cutsceneRivalValentina,
    cutsceneComebackInfomercial,
    cutsceneRewardGoldenEnvelope,
  ];

  // ---------------------------------------------------------------------------
  // VERIFIED CHARACTER PORTRAITS (`.webp` OPTIONAL OVERLAY + BUNDLED `.jpg` FALLBACKS)
  // ---------------------------------------------------------------------------
  static const Map<String, String> characterWebpPortraits = <String, String>{
    'the_director': 'assets/characters/the_director.jpg',
    'the_paparazzi': 'assets/characters/the_paparazzi.jpg',
    'the_mob_boss': 'assets/characters/the_mob_boss.jpg',
    'the_method_actor': 'assets/characters/the_method_actor.jpg',
    'the_diva': 'assets/characters/the_diva.jpg',
    'the_stunt_double': 'assets/characters/the_stunt_double.jpg',
    'the_indie_auteur': 'assets/characters/the_indie_auteur.jpg',
    'the_nepo_baby': 'assets/characters/the_nepo_baby.jpg',
    'the_showrunner': 'assets/characters/the_showrunner.jpg',
    'the_scream_queen': 'assets/characters/the_scream_queen.jpg',
    'the_action_hero': 'assets/characters/the_stunt_double.jpg',
    'the_late_night_host': 'assets/characters/the_late_night_host.jpg',
    'the_critic': 'assets/characters/the_critic.jpg',
    'the_scene_stealer': 'assets/characters/the_scene_stealer.jpg',
    'char_manager_ricky': 'assets/characters/char_manager_ricky.webp',
    'oscar_titan': 'assets/characters/oscar_titan.jpg',
  };

  /// Bundled `.mp4` animated character loops (`assets/characters/loops/`).
  static const Map<String, String> characterVideoLoops = <String, String>{
    'char_manager_ricky': 'assets/characters/loops/char_manager_ricky.mp4',
  };

  /// Bundled `.jpg` / `.webp` portraits already committed in `assets/characters/` for zero-flash fallback.
  static const Map<String, String> characterJpgFallbacks = <String, String>{
    'the_director': 'assets/characters/the_director.jpg',
    'the_paparazzi': 'assets/characters/the_paparazzi.jpg',
    'the_mob_boss': 'assets/characters/the_mob_boss.jpg',
    'the_method_actor': 'assets/characters/the_method_actor.jpg',
    'the_diva': 'assets/characters/the_diva.jpg',
    'the_stunt_double': 'assets/characters/the_stunt_double.jpg',
    'the_indie_auteur': 'assets/characters/the_indie_auteur.jpg',
    'the_nepo_baby': 'assets/characters/the_nepo_baby.jpg',
    'the_showrunner': 'assets/characters/the_showrunner.jpg',
    'the_scream_queen': 'assets/characters/the_scream_queen.jpg',
    'the_action_hero': 'assets/characters/the_stunt_double.jpg',
    'the_late_night_host': 'assets/characters/the_late_night_host.jpg',
    'the_critic': 'assets/characters/the_critic.jpg',
    'the_scene_stealer': 'assets/characters/the_scene_stealer.jpg',
    'char_manager_ricky': 'assets/characters/char_manager_ricky.webp',
    'oscar_titan': 'assets/characters/oscar_titan.jpg',
  };

  /// Total registered visual/animated Story Mode asset entries.
  static int get verifiedAssetCount =>
      allTenStills.length +
      allSevenSilentLoops.length +
      allSixCutscenes.length +
      characterWebpPortraits.length;

  // ---------------------------------------------------------------------------
  // NAMED HYBRID MEDIA SLOTS
  // ---------------------------------------------------------------------------
  static const StoryMediaSlot storyDoorCard = StoryMediaSlot(
    key: '01_story_door',
    label: 'Hollywood Rise Season 1 Door',
    stillAssetPath: stillStoryDoor,
    videoAssetPath: loopStoryDoor,
    isSilentLoop: true,
  );

  static const StoryMediaSlot quickPlayCard = StoryMediaSlot(
    key: '02_quick_play_card',
    label: '1-Tap Quick Play Soundstage',
    stillAssetPath: stillQuickPlayCard,
    videoAssetPath: loopQuickPlayCard,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act1Backdrop = StoryMediaSlot(
    key: '03_act1_casting_room',
    label: 'Act I · Strip-Mall Casting Room',
    stillAssetPath: stillAct1CastingRoom,
    videoAssetPath: loopAct1CastingRoom,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act2Backdrop = StoryMediaSlot(
    key: '04_act2_noir_backlot',
    label: 'Act II · Rain-Slicked Noir Backlot',
    stillAssetPath: stillAct2NoirBacklot,
    videoAssetPath: loopAct2NoirBacklot,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act3Backdrop = StoryMediaSlot(
    key: '05_act3_paparazzi_ambush',
    label: 'Act III · Paparazzi Red-Carpet Ambush',
    stillAssetPath: stillAct3PaparazziAmbush,
    videoAssetPath: cutsceneAct3PaparazziAmbush,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act4Backdrop = StoryMediaSlot(
    key: '06_act4_studio_penthouse',
    label: 'Act IV · Executive Studio Penthouse',
    stillAssetPath: stillAct4StudioPenthouse,
    videoAssetPath: loopAct4StudioPenthouse,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act5Backdrop = StoryMediaSlot(
    key: '07_act5_academy_stage',
    label: 'Act V · 24K Academy Grand Finale',
    stillAssetPath: stillAct5AcademyStage,
    videoAssetPath: cutsceneAct5AcademyStage,
    isSilentLoop: true,
  );

  static const StoryMediaSlot rivalPrestonCard = StoryMediaSlot(
    key: '08_rival_preston',
    label: 'Rival Duet · Preston Sterling',
    stillAssetPath: stillRivalPreston,
    videoAssetPath: cutsceneRivalPreston,
    isSilentLoop: false,
    isCutscene: true,
  );

  static const StoryMediaSlot rivalValentinaCard = StoryMediaSlot(
    key: '09_rival_valentina',
    label: 'Rival Duet · Valentina Lux',
    stillAssetPath: stillRivalValentina,
    videoAssetPath: cutsceneRivalValentina,
    isSilentLoop: false,
    isCutscene: true,
  );

  static const StoryMediaSlot comebackInfomercialCard = StoryMediaSlot(
    key: '13_comeback_infomercial',
    label: 'Failing Forward · 3AM Infomercial Comeback',
    stillAssetPath: stillComebackInfomercial,
    videoAssetPath: cutsceneComebackInfomercial,
    isSilentLoop: false,
    isCutscene: true,
  );

  static const StoryMediaSlot choiceForkCard = StoryMediaSlot(
    key: '14_choice_fork',
    label: 'Career Choice Fork',
    stillAssetPath: stillChoiceFork,
    videoAssetPath: loopChoiceFork,
    isSilentLoop: true,
  );

  static const StoryMediaSlot rewardGoldenEnvelope = StoryMediaSlot(
    key: '16_reward_golden_envelope',
    label: 'Golden Academy Envelope Reveal',
    stillAssetPath: stillRewardGoldenEnvelope,
    videoAssetPath: cutsceneRewardGoldenEnvelope,
    isSilentLoop: false,
    isCutscene: true,
  );

  static const StoryMediaSlot rewardOscarTitan = StoryMediaSlot(
    key: '15_reward_oscar_titan',
    label: 'Tier 5 24K Oscar Titan Avatar Reveal',
    stillAssetPath: stillRewardOscarTitan,
    videoAssetPath: loopRewardOscarTitan,
    isSilentLoop: true,
    isCutscene: true,
  );

  /// Resolves the Act backdrop slot (1..5).
  static StoryMediaSlot backdropForAct(int actNumber) {
    switch (actNumber) {
      case 1:
        return act1Backdrop;
      case 2:
        return act2Backdrop;
      case 3:
        return act3Backdrop;
      case 4:
        return act4Backdrop;
      case 5:
      default:
        return act5Backdrop;
    }
  }

  /// Resolves the full-audio cutscene slot for a Story Act or explicit cutscene key.
  static StoryMediaSlot cutsceneForAct(int actNumber, {String? overrideKey}) {
    final key = (overrideKey ?? '').trim();
    if (key == '16_reward_golden_envelope') return rewardGoldenEnvelope;
    if (key == '15_reward_oscar_titan') return rewardOscarTitan;
    if (key == '14_choice_fork') return choiceForkCard;
    if (key == '08_rival_preston') return rivalPrestonCard;
    if (key == '09_rival_valentina') return rivalValentinaCard;
    if (key == '13_comeback_infomercial') return comebackInfomercialCard;

    switch (actNumber) {
      case 1:
        return const StoryMediaSlot(
          key: '03_act1_casting_room',
          label: 'Act I · The Audition Callback',
          stillAssetPath: stillAct1CastingRoom,
          videoAssetPath: loopAct1CastingRoom,
          isSilentLoop: true,
          isCutscene: true,
        );
      case 2:
        return const StoryMediaSlot(
          key: '04_act2_noir_backlot',
          label: 'Act II · Midnight Noir Backlot',
          stillAssetPath: stillAct2NoirBacklot,
          videoAssetPath: loopAct2NoirBacklot,
          isSilentLoop: true,
          isCutscene: true,
        );
      case 3:
        return const StoryMediaSlot(
          key: '05_act3_paparazzi_ambush',
          label: 'Act III · Flashbulb Ambush',
          stillAssetPath: stillAct3PaparazziAmbush,
          videoAssetPath: cutsceneAct3PaparazziAmbush,
          isSilentLoop: false,
          isCutscene: true,
        );
      case 4:
        return const StoryMediaSlot(
          key: '06_act4_studio_penthouse',
          label: 'Act IV · Executive Penthouse Clash',
          stillAssetPath: stillAct4StudioPenthouse,
          videoAssetPath: loopAct4StudioPenthouse,
          isSilentLoop: true,
          isCutscene: true,
        );
      case 5:
      default:
        return const StoryMediaSlot(
          key: '07_act5_academy_stage',
          label: 'Act V · Academy Night Finale',
          stillAssetPath: stillAct5AcademyStage,
          videoAssetPath: cutsceneAct5AcademyStage,
          isSilentLoop: false,
          isCutscene: true,
        );
    }
  }

  /// Resolves the best portrait path (and optional `.jpg` fallback) for a cast ID.
  static String? primaryCharacterWebp(String characterId) {
    final normalized = characterId.trim().toLowerCase();
    if (characterWebpPortraits.containsKey(normalized)) {
      return characterWebpPortraits[normalized];
    }
    if (normalized.contains('oscar') || normalized.contains('titan')) {
      return characterWebpPortraits['oscar_titan'];
    }
    return null;
  }

  static String? fallbackCharacterJpg(String characterId) {
    final normalized = characterId.trim().toLowerCase();
    return characterJpgFallbacks[normalized];
  }

  /// Diagnostic helper for unit checks and debug builds.
  static void debugAssertAssetCount() {
    assert(
      verifiedAssetCount >= 37,
      'Expected at least 37 verified Story Mode asset entries, found $verifiedAssetCount',
    );
    if (kDebugMode) {
      debugPrint('StoryAssetRegistry verified $verifiedAssetCount asset slots.');
    }
  }
}
