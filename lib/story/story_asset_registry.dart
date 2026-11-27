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
  // 10 VERIFIED `.webp` STILLS
  // ---------------------------------------------------------------------------
  static const String stillStoryDoor =
      'assets/story_mode/stills/01_story_door.webp';
  static const String stillQuickPlayCard =
      'assets/story_mode/stills/02_quick_play_card.webp';
  static const String stillAct1CoffeeAudition =
      'assets/story_mode/stills/03_act1_coffee_audition.webp';
  static const String stillAct2IndieFestival =
      'assets/story_mode/stills/04_act2_indie_festival.webp';
  static const String stillAct3PaparazziGauntlet =
      'assets/story_mode/stills/05_act3_paparazzi_gauntlet.webp';
  static const String stillAct4BlockbusterSet =
      'assets/story_mode/stills/06_act4_blockbuster_set.webp';
  static const String stillAct5AcademyStage =
      'assets/story_mode/stills/07_act5_academy_stage.webp';
  static const String stillChoiceFork =
      'assets/story_mode/stills/14_choice_fork.webp';
  static const String stillRewardOscarTitan =
      'assets/story_mode/stills/15_reward_oscar_titan.webp';
  static const String stillRewardGoldenEnvelope =
      'assets/story_mode/stills/16_reward_golden_envelope.webp';

  static const List<String> allTenStills = <String>[
    stillStoryDoor,
    stillQuickPlayCard,
    stillAct1CoffeeAudition,
    stillAct2IndieFestival,
    stillAct3PaparazziGauntlet,
    stillAct4BlockbusterSet,
    stillAct5AcademyStage,
    stillChoiceFork,
    stillRewardOscarTitan,
    stillRewardGoldenEnvelope,
  ];

  // ---------------------------------------------------------------------------
  // 7 VERIFIED SILENT `.mp4` UI LOOPS
  // ---------------------------------------------------------------------------
  static const String loopStoryDoor =
      'assets/story_mode/loops/01_story_door.mp4';
  static const String loopQuickPlayCard =
      'assets/story_mode/loops/02_quick_play_card.mp4';
  static const String loopAct1CoffeeAudition =
      'assets/story_mode/loops/03_act1_coffee_audition.mp4';
  static const String loopAct2IndieFestival =
      'assets/story_mode/loops/04_act2_indie_festival.mp4';
  static const String loopAct3PaparazziGauntlet =
      'assets/story_mode/loops/05_act3_paparazzi_gauntlet.mp4';
  static const String loopAct4BlockbusterSet =
      'assets/story_mode/loops/06_act4_blockbuster_set.mp4';
  static const String loopChoiceFork =
      'assets/story_mode/loops/14_choice_fork.mp4';

  static const List<String> allSevenSilentLoops = <String>[
    loopStoryDoor,
    loopQuickPlayCard,
    loopAct1CoffeeAudition,
    loopAct2IndieFestival,
    loopAct3PaparazziGauntlet,
    loopAct4BlockbusterSet,
    loopChoiceFork,
  ];

  // ---------------------------------------------------------------------------
  // 6 VERIFIED FULL-AUDIO `.mp4` CUTSCENES
  // ---------------------------------------------------------------------------
  static const String cutsceneAct1Call =
      'assets/story_mode/cutscenes/08_cutscene_act1_call.mp4';
  static const String cutsceneAct2Breakout =
      'assets/story_mode/cutscenes/09_cutscene_act2_breakout.mp4';
  static const String cutsceneAct3Scandal =
      'assets/story_mode/cutscenes/10_cutscene_act3_scandal.mp4';
  static const String cutsceneAct4Showdown =
      'assets/story_mode/cutscenes/11_cutscene_act4_showdown.mp4';
  static const String cutsceneRewardOscarTitan =
      'assets/story_mode/cutscenes/15_reward_oscar_titan.mp4';
  static const String cutsceneRewardGoldenEnvelope =
      'assets/story_mode/cutscenes/16_reward_golden_envelope.mp4';

  static const List<String> allSixCutscenes = <String>[
    cutsceneAct1Call,
    cutsceneAct2Breakout,
    cutsceneAct3Scandal,
    cutsceneAct4Showdown,
    cutsceneRewardOscarTitan,
    cutsceneRewardGoldenEnvelope,
  ];

  // ---------------------------------------------------------------------------
  // 14 VERIFIED `.webp` CHARACTER PORTRAITS (INCLUDING TIER 5 24K OSCAR TITAN)
  // ---------------------------------------------------------------------------
  static const Map<String, String> characterWebpPortraits = <String, String>{
    'the_director': 'assets/characters/the_director.webp',
    'the_paparazzi': 'assets/characters/the_paparazzi.webp',
    'the_mob_boss': 'assets/characters/the_mob_boss.webp',
    'the_method_actor': 'assets/characters/the_method_actor.webp',
    'the_diva': 'assets/characters/the_diva.webp',
    'the_stunt_double': 'assets/characters/the_stunt_double.webp',
    'the_indie_auteur': 'assets/characters/the_indie_auteur.webp',
    'the_nepo_baby': 'assets/characters/the_nepo_baby.webp',
    'the_showrunner': 'assets/characters/the_showrunner.webp',
    'the_scream_queen': 'assets/characters/the_scream_queen.webp',
    'the_action_hero': 'assets/characters/the_action_hero.webp',
    'the_late_night_host': 'assets/characters/the_late_night_host.webp',
    'the_critic': 'assets/characters/the_critic.webp',
    'oscar_titan': 'assets/characters/15_reward_oscar_titan.webp',
  };

  /// Bundled `.jpg` portraits already committed in `assets/characters/` for zero-flash fallback.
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
    'the_late_night_host': 'assets/characters/the_late_night_host.jpg',
    'the_critic': 'assets/characters/the_critic.jpg',
    'the_scene_stealer': 'assets/characters/the_scene_stealer.jpg',
  };

  /// Total verified asset count check: 10 + 7 + 6 + 14 = 37.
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
    key: '03_act1_coffee_audition',
    label: 'Act I · Coffee Shop & Casting Call',
    stillAssetPath: stillAct1CoffeeAudition,
    videoAssetPath: loopAct1CoffeeAudition,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act2Backdrop = StoryMediaSlot(
    key: '04_act2_indie_festival',
    label: 'Act II · Indie Festival Breakout',
    stillAssetPath: stillAct2IndieFestival,
    videoAssetPath: loopAct2IndieFestival,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act3Backdrop = StoryMediaSlot(
    key: '05_act3_paparazzi_gauntlet',
    label: 'Act III · Paparazzi Press Gauntlet',
    stillAssetPath: stillAct3PaparazziGauntlet,
    videoAssetPath: loopAct3PaparazziGauntlet,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act4Backdrop = StoryMediaSlot(
    key: '06_act4_blockbuster_set',
    label: 'Act IV · Blockbuster Soundstage Showdown',
    stillAssetPath: stillAct4BlockbusterSet,
    videoAssetPath: loopAct4BlockbusterSet,
    isSilentLoop: true,
  );

  static const StoryMediaSlot act5Backdrop = StoryMediaSlot(
    key: '07_act5_academy_stage',
    label: 'Act V · 24K Academy Grand Finale',
    stillAssetPath: stillAct5AcademyStage,
    videoAssetPath: cutsceneRewardGoldenEnvelope,
    isSilentLoop: true,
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
    videoAssetPath: cutsceneRewardOscarTitan,
    isSilentLoop: false,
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

    switch (actNumber) {
      case 1:
        return const StoryMediaSlot(
          key: '08_cutscene_act1_call',
          label: 'Act I · The Audition Callback',
          stillAssetPath: stillAct1CoffeeAudition,
          videoAssetPath: cutsceneAct1Call,
          isSilentLoop: false,
          isCutscene: true,
        );
      case 2:
        return const StoryMediaSlot(
          key: '09_cutscene_act2_breakout',
          label: 'Act II · Midnight Indie Premiere',
          stillAssetPath: stillAct2IndieFestival,
          videoAssetPath: cutsceneAct2Breakout,
          isSilentLoop: false,
          isCutscene: true,
        );
      case 3:
        return const StoryMediaSlot(
          key: '10_cutscene_act3_scandal',
          label: 'Act III · Flashbulb Ambush',
          stillAssetPath: stillAct3PaparazziGauntlet,
          videoAssetPath: cutsceneAct3Scandal,
          isSilentLoop: false,
          isCutscene: true,
        );
      case 4:
        return const StoryMediaSlot(
          key: '11_cutscene_act4_showdown',
          label: 'Act IV · Blockbuster Soundstage Clash',
          stillAssetPath: stillAct4BlockbusterSet,
          videoAssetPath: cutsceneAct4Showdown,
          isSilentLoop: false,
          isCutscene: true,
        );
      case 5:
      default:
        return const StoryMediaSlot(
          key: '16_reward_golden_envelope',
          label: 'Act V · Academy Night Finale',
          stillAssetPath: stillAct5AcademyStage,
          videoAssetPath: cutsceneRewardGoldenEnvelope,
          isSilentLoop: false,
          isCutscene: true,
        );
    }
  }

  /// Resolves the best `.webp` portrait path (and optional `.jpg` fallback) for a cast ID.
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
      verifiedAssetCount == 37,
      'Expected exactly 37 verified Story Mode assets, found $verifiedAssetCount',
    );
    if (kDebugMode) {
      debugPrint('StoryAssetRegistry verified $verifiedAssetCount assets.');
    }
  }
}
