import 'package:flutter/material.dart';

import '../ui/lobby_models_and_realtime.dart';

/// Difficulty tier for Single-Player Quick Play Mode.
enum QuickPlayDifficulty {
  easy,
  medium,
  hard;

  String get label {
    switch (this) {
      case QuickPlayDifficulty.easy:
        return 'EASY';
      case QuickPlayDifficulty.medium:
        return 'MEDIUM';
      case QuickPlayDifficulty.hard:
        return 'HARD';
    }
  }

  Color get badgeColor {
    switch (this) {
      case QuickPlayDifficulty.easy:
        return const Color(0xFF10B981);
      case QuickPlayDifficulty.medium:
        return const Color(0xFFF59E0B);
      case QuickPlayDifficulty.hard:
        return const Color(0xFFE11342);
    }
  }

  /// Career XP multiplier awarded upon completing a Quick Play scene of this tier.
  double get xpMultiplier {
    switch (this) {
      case QuickPlayDifficulty.easy:
        return 1.0;
      case QuickPlayDifficulty.medium:
        return 1.1;
      case QuickPlayDifficulty.hard:
        return 1.25;
    }
  }

  /// Tailored Virtual Academy Panel coaching directive injected into AI Judging prompts.
  String get coachingHint {
    switch (this) {
      case QuickPlayDifficulty.easy:
        return 'EASY TIER (Warm-Up Comedy & Clear Single Emotion): Keep the exact 0-100 scoring rubric and anti-cheese caps, while tuning the 3-Judge Virtual Academy Panel coaching tone to encouraging, upbeat warm-up feedback celebrating big comedic energy, clear Duchenne smiles, and bold commitment.';
      case QuickPlayDifficulty.medium:
        return 'MEDIUM TIER (Dual-Emotion Pivot & Dynamic Vocal Range): Keep the exact 0-100 scoring rubric and anti-cheese caps, while focusing the 3-Judge Virtual Academy Panel critique sharply on emotional pivot speed, whisper-to-roar dBFS vocal contrast, and clean adaptation to the 15-second Curveball.';
      case QuickPlayDifficulty.hard:
        return 'HARD TIER (Micro-Expression Snaps, Triple Pivots & Oscar-Bait Control): Keep the exact 0-100 scoring rubric and anti-cheese caps, while calibrating the 3-Judge Virtual Academy Panel to strict Oscar-level FACS micro-expression, zero-blink eye-line lock, and razor-sharp prosody critique.';
    }
  }

  int get difficultyTierInt {
    switch (this) {
      case QuickPlayDifficulty.easy:
        return 2;
      case QuickPlayDifficulty.medium:
        return 3;
      case QuickPlayDifficulty.hard:
        return 5;
    }
  }
}

/// Player-selectable filter strip on the Quick Play Dashboard Card.
enum QuickPlayFilter {
  shuffle,
  easy,
  medium,
  hard;

  String get pillLabel {
    switch (this) {
      case QuickPlayFilter.shuffle:
        return '⚡ SHUFFLE';
      case QuickPlayFilter.easy:
        return '🟢 EASY (5)';
      case QuickPlayFilter.medium:
        return '🟡 MEDIUM (5)';
      case QuickPlayFilter.hard:
        return '🔴 HARD (5)';
    }
  }

  String get storageKey {
    switch (this) {
      case QuickPlayFilter.shuffle:
        return 'shuffle';
      case QuickPlayFilter.easy:
        return 'easy';
      case QuickPlayFilter.medium:
        return 'medium';
      case QuickPlayFilter.hard:
        return 'hard';
    }
  }

  Color get accentColor {
    switch (this) {
      case QuickPlayFilter.shuffle:
        return const Color(0xFF0CB6D4);
      case QuickPlayFilter.easy:
        return QuickPlayDifficulty.easy.badgeColor;
      case QuickPlayFilter.medium:
        return QuickPlayDifficulty.medium.badgeColor;
      case QuickPlayFilter.hard:
        return QuickPlayDifficulty.hard.badgeColor;
    }
  }

  QuickPlayDifficulty? get targetDifficulty {
    switch (this) {
      case QuickPlayFilter.shuffle:
        return null;
      case QuickPlayFilter.easy:
        return QuickPlayDifficulty.easy;
      case QuickPlayFilter.medium:
        return QuickPlayDifficulty.medium;
      case QuickPlayFilter.hard:
        return QuickPlayDifficulty.hard;
    }
  }

  static QuickPlayFilter fromStorageKey(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'easy':
        return QuickPlayFilter.easy;
      case 'medium':
        return QuickPlayFilter.medium;
      case 'hard':
        return QuickPlayFilter.hard;
      default:
        return QuickPlayFilter.shuffle;
    }
  }
}

/// Immutable definition of one handcrafted Quick Play Tiered Parody Scene.
class QuickPlayScene {
  final String id;
  final String title;
  final String roleName;
  final String parodyGenre;
  final QuickPlayDifficulty difficulty;
  final String targetEmotion;
  final String scriptWithCues;
  final String improvCurveball;
  final String directorCue;
  final bool stoneFacedHazard;
  final int durationSeconds;

  const QuickPlayScene({
    required this.id,
    required this.title,
    required this.roleName,
    required this.parodyGenre,
    required this.difficulty,
    required this.targetEmotion,
    required this.scriptWithCues,
    required this.improvCurveball,
    required this.directorCue,
    this.stoneFacedHazard = false,
    this.durationSeconds = 30,
  });

  /// Converts cleanly into the existing `ScenePrompt` consumed by
  /// `LiveKitSoundstageScreen` and `TriModalJudgingEngine`.
  ScenePrompt toScenePrompt() {
    return ScenePrompt(
      id: id,
      category: SceneCategory.era2000To2026,
      title: title,
      filmOrSeries: '$parodyGenre · ${difficulty.label} TIER',
      releaseYear: 2026,
      characterName: roleName,
      promptScript: scriptWithCues,
      directorCue: directorCue,
      emotionalTarget: targetEmotion,
      improvTwist: improvCurveball,
      is18Plus: false,
      durationSeconds: durationSeconds,
      difficultyTier: difficulty.difficultyTierInt,
    );
  }
}

/// Exact 15-Scene Handcrafted Quick Play Parody Catalog:
/// - 5 EASY   (`qp_easy_01`..`qp_easy_05`)
/// - 5 MEDIUM (`qp_med_01`..`qp_med_05`)
/// - 5 HARD   (`qp_hard_01`..`qp_hard_05`, with `stoneFacedHazard: true` on `qp_hard_05`)
///
/// 100% original transformative parodies — zero verbatim copyrighted scripts,
/// zero trademarked movie titles, zero trademarked character names.
const List<QuickPlayScene> kQuickPlayCatalog15 = <QuickPlayScene>[
  // =========================================================================
  // EASY TIER (5 Scenes — Relatable Warm-Up Comedy & Clear Single Emotion)
  // =========================================================================
  QuickPlayScene(
    id: 'qp_easy_01',
    title: 'Left Alone With the Booby Traps',
    roleName: 'Clever Kid Home Solo',
    parodyGenre: 'Holiday Slapstick Comedy Parody',
    difficulty: QuickPlayDifficulty.easy,
    targetEmotion: 'Playful Mischief & Mock Panic',
    scriptWithCues:
        '[WIDE-EYED SHOCK, HANDS ON CHEEKS] Wait a second—my whole family caught the flight to Paris and forgot me?! I made my whole loud family disappear! [CHEEKY GRIN, RUBBING HANDS TOGETHER] Fine by me! I\'m eating ten bowls of ice cream, jumping on every bed, and if two clumsy burglars touch that front doorknob tonight, they\'re meeting paint cans and hot soup! This is MY house!',
    improvCurveball:
        'THE FRONT DOOR RATTLES — drop your voice into a fake deep movie-gangster impression ("Keep the change!")!',
    directorCue:
        'Start with huge cartoon-bright eyes and mock shock, then snap into a wicked, gleeful grin on "Fine by me!" and pump your voice on "This is MY house!"',
  ),

  QuickPlayScene(
    id: 'qp_easy_02',
    title: 'Park Bench Box of Mystery Snacks',
    roleName: 'Folksy Bus-Stop Storyteller',
    parodyGenre: 'Heartfelt Park-Bench Parody',
    difficulty: QuickPlayDifficulty.easy,
    targetEmotion: 'Warm Charm & Sweet Sincerity',
    scriptWithCues:
        '[FRIENDLY SMILE, HOLDING IMAGINARY BOX] Want a piece? My mama always told me life is just like a box of mystery gas-station chocolates—you never really know if you\'re biting into caramel or stale coconut. [CHUCKLING WARMLY] Same goes for streaming apps, blind dates, and waiting on the crosstown bus. You just smile, keep running forward, and hope your shoes stay comfortable.',
    improvCurveball:
        'YOUR BUS PULLS UP EARLY — deliver the final line waving frantically while keeping your sweet southern politeness!',
    directorCue:
        'Keep a warm, authentic Duchenne smile, gentle head nods, and unhurried storytelling cadence that makes the lens feel like your best friend.',
  ),

  QuickPlayScene(
    id: 'qp_easy_03',
    title: 'Monarch of the Cruise Ship Bow',
    roleName: 'Over-the-Top Deck Romantic',
    parodyGenre: 'Grand Ocean-Liner Romance Parody',
    difficulty: QuickPlayDifficulty.easy,
    targetEmotion: 'Pure Exhilarating Joy & Awe',
    scriptWithCues:
        '[ARMS SPREAD WIDE, FACE TO THE BREEZE] Hold my shoulders and don\'t let go! Can you feel that freezing ocean wind hitting our faces?! [BEAMING WITH PURE JOY] Forget the cheap cabin downstairs—right here on the front railing, with the sunset glowing like twenty-four-karat gold, I am the MONARCH OF THE WHOLE WORLD! Somebody paint this moment right now!',
    improvCurveball:
        'A GIANT SEAGULL SWOOPS PAST YOUR HEAD — duck dramatically without letting go of your majestic romantic grin!',
    directorCue:
        'Lift your chin into the imaginary sea breeze, let genuine awe brighten your eyes, and soar vocally on "MONARCH OF THE WHOLE WORLD!"',
  ),

  QuickPlayScene(
    id: 'qp_easy_04',
    title: 'Get Off My Muddy Front Porch!',
    roleName: 'Grumpy Swamp Neighbor',
    parodyGenre: 'Fairytale Marsh Comedy Parody',
    difficulty: QuickPlayDifficulty.easy,
    targetEmotion: 'Comedic Outrage & Big Eyebrows',
    scriptWithCues:
        '[HANDS ON HIPS, HEAVY SIGH] Excuse me! Why is there a talking donkey, three lost pigs, and a giant glass slipper parked on my front lawn?! [RISING GRUMPY ROAR] I put up twelve wooden warning signs for a reason! I like my peace, I like my mud bath, and I have LAYERS like an onion! Pack up the fairytale circus and GET OUT OF MY SWAMP!',
    improvCurveball:
        'THE TALKING DONKEY OFFERS YOU WAFFLES — pause, visibly fight a smile, then grumpily grumble "Fine... maybe two."',
    directorCue:
        'Go big with exasperated brow furrows, deep booming comedic grumpiness, and a chest-rattling roar on "GET OUT OF MY SWAMP!"',
  ),

  QuickPlayScene(
    id: 'qp_easy_05',
    title: 'Wednesday Dress-Code Royalty',
    roleName: 'Cafeteria Fashion Queen',
    parodyGenre: 'High-School Clique Comedy Parody',
    difficulty: QuickPlayDifficulty.easy,
    targetEmotion: 'Effortless Deadpan Sass',
    scriptWithCues:
        '[EXAGGERATED SWEET SMILE, SCANNING CAMERA UP AND DOWN] Oh my gosh, I love your vintage hoodie—where did you find it, my grandma\'s garage? [SNAP TO DEADPAN RULEBOOK] Listen carefully, rookie: on Wednesdays we wear neon pink, you can only wear sweatpants on Fridays, and stop trying to make your boring catchphrase happen. It\'s never going to happen. Now move—you can\'t sit with us.',
    improvCurveball:
        'YOU REALIZE YOU\'RE WEARING THE WRONG COLOR — gasp in horror and desperately insist "It\'s dusty coral, NOT orange!"',
    directorCue:
        'Deliver the opening compliment with weaponized sweetness, then drop instantly into razor-flat deadpan royalty with zero wasted breath.',
  ),

  // =========================================================================
  // MEDIUM TIER (5 Scenes — Dual-Emotion Pivot & Dynamic Vocal Range)
  // =========================================================================
  QuickPlayScene(
    id: 'qp_med_01',
    title: 'The Neon Corridor Family Secret',
    roleName: 'Caped Sci-Fi Commander',
    parodyGenre: 'Space-Opera Duel Parody',
    difficulty: QuickPlayDifficulty.medium,
    targetEmotion: 'Menacing Calm to Dramatic Reveal',
    scriptWithCues:
        '[SLOW, DEEP MECHANICAL BREATH] Impressive. Most rookies fold the second the plasma blades ignite in this reactor shaft. [STEPPING CLOSER, BOOMING GRAVITAS] Your old mentor never told you what really happened to your family, did he? Search your feelings—you already know the truth! I AM your studio father! Join my dark side, and together we can rule the entire weekend box office!',
    improvCurveball:
        'YOUR HELMET VOICE CHANGER SHORT-CIRCUITS — finish the last sentence in a squeaky, embarrassed regular voice!',
    directorCue:
        'Anchor your voice deep in the chest with slow, menacing rhythm, then pause one dramatic second right before "I AM your studio father!"',
  ),

  QuickPlayScene(
    id: 'qp_med_02',
    title: 'Do You Hear the Words Leaving My Face?!',
    roleName: 'Fast-Talking Buddy Detective',
    parodyGenre: 'Buddy-Cop Action Comedy Parody',
    difficulty: QuickPlayDifficulty.medium,
    targetEmotion: 'Simmering Patience to Explosive Comedy',
    scriptWithCues:
        '[FORCED POLITE SMILE, COUNTING TO THREE] Okay, let\'s try this one more time, real slow so nobody gets confused. I just chased a getaway van across six lanes of traffic in my brand-new suede loafers! [EXPLODING WITH FRANTIC ENERGY] Do you UNDERSTAND the words that are coming out of my mouth right now?! Don\'t just blink at me—talk! Who stole the briefcase, and who is paying for my dry cleaning?!',
    improvCurveball:
        'YOUR PARTNER TOUCHES YOUR CAR RADIO — whip your head sideways and yell "NEVER touch a detective\'s playlist!"',
    directorCue:
        'Start tight and hilariously polite with a strained grin, then detonate into rapid-fire staccato energy and expressive eyebrows!',
  ),

  QuickPlayScene(
    id: 'qp_med_03',
    title: 'Ripples in the Dashboard Water Cup',
    roleName: 'Trapped Theme-Park Scientist',
    parodyGenre: 'Prehistoric Island Thriller Parody',
    difficulty: QuickPlayDifficulty.medium,
    targetEmotion: 'Frozen Whisper Terror to Heroic Pivot',
    scriptWithCues:
        '[DEAD SILENT, STARING DOWN IN TERROR] Shhh... turn off the flashlight. Don\'t breathe. Look at the plastic water cup on the dashboard... did you just see the water ripple? [EYES WIDE, WHISPERING FAST] The electric fence is dead. Stay completely still—its vision is based on movement! [SNAP TO BRAVE HERO] Forget waiting—I\'m lighting this flare! Run for the jeep NOW!',
    improvCurveball:
        'THE GIANT LIZARD SNEEZES RIGHT ON YOUR WINDSHIELD — wince in pure disgust, wipe your cheek, and keep yelling!',
    directorCue:
        'Create maximum dBFS dynamic contrast: whisper near-silently with darting terror, then blast into fearless heroic command on "Run for the jeep NOW!"',
  ),

  QuickPlayScene(
    id: 'qp_med_04',
    title: 'Porch Talk: You Ain\'t Borrowing My Car',
    roleName: 'Fed-Up Front-Porch Legend',
    parodyGenre: 'Neighborhood Porch Comedy Parody',
    difficulty: QuickPlayDifficulty.medium,
    targetEmotion: 'Chill Disbelief to Hilarious Shut-Down',
    scriptWithCues:
        '[LEANING BACK, SQUINTING IN DISBELIEF] Hold up—let me make sure my ears ain\'t broken on a sunny Friday afternoon. You didn\'t bring back my lawnmower, you owe me twenty bucks from last summer, and now you\'re standing on my porch asking for my car keys AND my microwave?! [WAVING HAND DISMISSIVELY] Oh, absolutely not! Keep walking down the driveway—BYE! Don\'t ask me for my Wi-Fi password either!',
    improvCurveball:
        'THE ICE CREAM TRUCK JINGLE PLAYS DOWN THE STREET — instantly get distracted and yell "Wait, ask if they got strawberry shortcake bars!"',
    directorCue:
        'Nail the incredulous side-eye squint and natural conversational cadence before snapping the iconic dismissive wave on "BYE!"',
  ),

  QuickPlayScene(
    id: 'qp_med_05',
    title: 'Halftime Underdog Locker Roar',
    roleName: 'Battered Team Captain',
    parodyGenre: 'Championship Sports Drama Parody',
    difficulty: QuickPlayDifficulty.medium,
    targetEmotion: 'Quiet Bruised Grit to Championship Roar',
    scriptWithCues:
        '[HEAD LOW, BREATHING HEAVY, QUIET VOICE] Look around this locker room. Every sports network picked us to lose by thirty tonight. Half the stadium already left for the parking lot. [EYES LIFTING, VOICE BUILDING TO THUNDER] Nobody hits harder than life—and it ain\'t about how hard you swing, it\'s about taking every hit and STILL marching back onto that field! Stand up right now—tonight, we take the championship!',
    improvCurveball:
        'COACH ACCIDENTALLY PLAYS SMOOTH JAZZ OVER THE PA — glare at the speaker for 1 second, then roar right over the sax!',
    directorCue:
        'Start bruised, low, and intimate, then rise steadily word-by-word until the final line shakes the locker room walls.',
  ),

  // =========================================================================
  // HARD TIER (5 Scenes — Micro-Expression Snaps, Triple Pivots & Oscar Control)
  // =========================================================================
  QuickPlayScene(
    id: 'qp_hard_01',
    title: 'You Can\'t Handle the Cross-Examination!',
    roleName: 'Defiant Decorated Commander',
    parodyGenre: 'High-Stakes Courtroom Drama Parody',
    difficulty: QuickPlayDifficulty.hard,
    targetEmotion: 'Icy Restraint to Vein-Popping Fury',
    scriptWithCues:
        '[TIGHT JAW, COLD PROFESSIONAL CALM] You sit there in your pressed courtroom suit waving a subpoena, asking me whether I gave the midnight order? You want answers, counselor? [EYES LOCKED, RISING THUNDER] You want the ugly truth?! YOU CAN\'T HANDLE THE TRUTH! We guard the wall nobody else wants to stand on at three in the morning—and deep down at fancy dinner parties, you WANT me on that wall!',
    improvCurveball:
        'THE JUDGE SLAMS THE GAVEL — drop instantly from screaming rage into a chilling, razor-quiet polite "Yes, Your Honor."',
    directorCue:
        'Hold lethal jaw tension and unbroken gaze during the calm setup, then erupt at full courtroom roar with zero hesitation on the pivot.',
  ),

  QuickPlayScene(
    id: 'qp_hard_02',
    title: 'Why So Uptight in This Interrogation?',
    roleName: 'Chaotic Mastermind Villain',
    parodyGenre: 'Noir Interrogation Thriller Parody',
    difficulty: QuickPlayDifficulty.hard,
    targetEmotion: 'Creepy Amusement to Unsettling Menace',
    scriptWithCues:
        '[TILTING HEAD, EERIE CHUCKLE] Oh, look at the shiny one-way mirror and the bad cop pacing in the corner. Why so uptight, detective? [LEANING DEAD-STILL INTO LENS] You think putting me in handcuffs puts you in control? When a respectable city official follows a boring plan, nobody panics—even if the plan is rotten. Introduce a little unexpected chaos... and watch every mask in this room slip right off.',
    improvCurveball:
        'THE OVERHEAD LIGHT FLICKERS OFF — keep your eerie half-smile completely frozen and finish with a soft sinister laugh!',
    directorCue:
        'Master asymmetric micro-expressions: subtle head tilt, unblinking eye-lock, unpredictable vocal pitch glides, and chilling calm.',
  ),

  QuickPlayScene(
    id: 'qp_hard_03',
    title: 'Funny Like a Party Clown?',
    roleName: 'Volatile Back-Booth Wiseguy',
    parodyGenre: 'Classic Supper-Club Crime Parody',
    difficulty: QuickPlayDifficulty.hard,
    targetEmotion: 'Warm Laugh to Instant Ice-Cold Threat',
    scriptWithCues:
        '[BIG WARM BELLY LAUGH, SLAPPING TABLE] Haha—man, you always know how to crack up the whole dining room! Wait... hold on a second. [SMILE VANISHES IN 0.5 SECONDS, UNBLINKING] You just said I\'m funny? Funny how? Like I\'m wearing oversized shoes to amuse you? Like I\'m a dancing clown brought out between appetizers? Don\'t stare at your pasta—tell me right now what\'s so hilarious about me!',
    improvCurveball:
        'THE WAITER DROPS A TRAY OF PLATES — don\'t flinch once; snap back into a terrifyingly warm "Relax, I\'m messing with you!" laugh!',
    directorCue:
        'Execute a sub-second facial whiplash: full genuine Duchenne laugh -> total cold facial shutdown -> razor-sharp interrogative menace.',
  ),

  QuickPlayScene(
    id: 'qp_hard_04',
    title: 'I\'m Not Leaving This Trading Floor!',
    roleName: 'Manic Wall-Street Showman',
    parodyGenre: 'High-Finance Meltdown Satire Parody',
    difficulty: QuickPlayDifficulty.hard,
    targetEmotion: 'Tearful Fake Goodbye to Explosive Mania',
    scriptWithCues:
        '[VOICE CRACKING, WIPING FAKE TEAR] They told me to pack my cardboard box by five o\'clock. Maybe it\'s time I step back, play golf, and hand this empire over to the regulators... [RIPPING UP IMAGINARY SPEECH, ROARING] NO! You know what?! I\'m NOT leaving! I\'M NOT LEAVING THIS FLOOR! The show goes on! They\'re gonna need a wrecking ball to drag me out of this building!',
    improvCurveball:
        'YOUR MIC CUTS OUT FOR 2 SECONDS — mime screaming furiously with massive eyebrows, then explode back to full volume!',
    directorCue:
        'Sell the heartbreaking fake humility for real so the violent snap into manic podium fury hits like a lightning bolt!',
  ),

  QuickPlayScene(
    id: 'qp_hard_05',
    title: 'Look at My Eyes — I Run This Bridge Now',
    roleName: 'Ice-Cold Hijack Tactician',
    parodyGenre: 'High-Seas Cargo-Bridge Thriller Parody',
    difficulty: QuickPlayDifficulty.hard,
    targetEmotion: 'Zero-Blink Lethal Whisper Authority',
    scriptWithCues:
        '[COMPLETELY STILL, DEAD-QUIET WHISPER] Lower the radio. Step two paces back from the navigation console and keep both hands where I can see them. [POINT TWO FINGERS TO YOUR EYES, ZERO BLINK] Don\'t look at the radar. Don\'t look at the crew. Look at me. Look right into my eyes. Everything is going to stay calm as long as you listen closely... because I am the captain now.',
    improvCurveball:
        'A LOUD FOGHORN BLASTS OUTSIDE — DO NOT BLINK, FLINCH, OR SMILE (Stone-Faced Hazard Active)!',
    directorCue:
        'STONE-FACED HAZARD ACTIVE: Zero smiles, zero flinching, near-zero blinking, surgical whisper authority straight into the camera lens.',
    stoneFacedHazard: true,
  ),
];

/// Fast O(1) lookup helpers for the 15-Scene Quick Play Tiered Parody Catalog.
class QuickPlayCatalog {
  QuickPlayCatalog._();

  static final Map<String, QuickPlayScene> _byId = <String, QuickPlayScene>{
    for (final s in kQuickPlayCatalog15) s.id: s,
  };

  static int get totalCount => kQuickPlayCatalog15.length;

  static QuickPlayScene? byId(String id) => _byId[id];

  static QuickPlayDifficulty? difficultyForSceneId(String id) =>
      _byId[id]?.difficulty;

  static List<QuickPlayScene> byDifficulty(QuickPlayDifficulty difficulty) {
    return kQuickPlayCatalog15
        .where((s) => s.difficulty == difficulty)
        .toList(growable: false);
  }
}
