import 'story_models.dart';

/// Complete 35-Episode Branching Catalog for "HOLLYWOOD RISE — SEASON 1".
///
/// Exact structure (35 unique episode IDs `s1_e01`..`s1_e35`, zero duplicates):
/// - ACT I  (`s1_e01`..`s1_e07`): 3 Core + Boss Duet (Preston Sterling III), 2 Failing-Forward, 2 Career Choices — 100% FREE
/// - ACT II (`s1_e08`..`s1_e14`): 3 Core + Boss Duet (Ravenna Graves w/ mandatory 15s Curveball), 2 Failing-Forward, 2 Career Choices
/// - ACT III(`s1_e15`..`s1_e21`): 3 Core + Boss Duet (Flashbulb Freddie Stone-Faced Press Gauntlet), 2 Failing-Forward, 2 Career Choices
/// - ACT IV (`s1_e22`..`s1_e28`): 3 Core + Boss Duet (Valentina Lux Blockbuster Climax), 2 Failing-Forward, 2 Career Choices
/// - ACT V  (`s1_e29`..`s1_e35`): 3 Core + Grand Finale Boss Duet + 4 Distinct Unlockable Endings (`s1_e32`..`s1_e35`)
const List<StoryEpisode> kSeason1Episodes = <StoryEpisode>[
  // =========================================================================
  // ACT I — COFFEE SHOP TO CASTING CALL (100% FREE · 7 EPISODES)
  // =========================================================================
  StoryEpisode(
    id: 's1_e01',
    episodeNumber: 1,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: 'Oat Milk & Audition Sides',
    subtitle: 'Your rent is due Friday, and an A-List Casting Director just dropped her script at Counter 3.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_showrunner',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'STAGE MANAGER',
        moodTag: 'URGENT',
        line: 'Three minutes until the room closes! Our lead vanished on a scooter — can you actually read cold sides without blinking?',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'INTENSE',
        line: 'Drop the apron. Give me sixty seconds of sheer desperation — like your entire future is riding on this latte foam.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'THE STUDIO HEIR',
        moodTag: 'SMUG',
        line: 'Cute audition. My uncle literally owns the parking structure outside, so try not to waste the camera battery.',
      ),
    ],
    sceneTitle: 'Last Call on Sunset',
    filmOrSeriesParody: 'Sunset Boulevardier',
    roleName: 'Struggling Barista Turned Lead',
    scriptWithCues:
        '[LEAN IN · FIERCE WHISPER] You think I memorized every monologue in this town just to spell your name wrong on a paper cup? [SLAM HAND · RISING CONVICTION] Keep your golden parking pass — watch what happens when the red tally light hits my eyes!',
    directorCue:
        'Start quiet and tight in frame, then ignite full vocal projection on "red tally light".',
    emotionalTarget: 'Defiant Ambition',
    improvCurveball:
        'MID-TAKE TWIST: The espresso steamer explodes — keep acting through the imaginary steam cloud!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e02',
    failingForwardEpisodeId: 's1_e04',
    boxOfficeRewardDollars: 150000,
  ),
  StoryEpisode(
    id: 's1_e02',
    episodeNumber: 2,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: 'Callback in Bungalow 4',
    subtitle: 'You made the shortlist. Now prove you have range before the studio execs cut the lights.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_director',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'PROBING',
        line: 'You survived the coffee counter. Now show me heartbreak without a single tear dropping off cue.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'METHOD CHAMELEON',
        moodTag: 'INTENSE',
        line: 'Breathe from the ribs. Let the pause hang so heavy that the boom mic operator forgets to exhale.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'STAGE MANAGER',
        moodTag: 'RUSHED',
        line: 'Rolling sound! If you nail this callback, you go head-to-head against Preston Sterling III in the screen test.',
      ),
    ],
    sceneTitle: 'The Unsent Farewell',
    filmOrSeriesParody: 'Bungalow Noir',
    roleName: 'Reluctant Detective',
    scriptWithCues:
        '[SOFT EYE CONTACT · VULNERABLE] I kept the train ticket inside my coat pocket for three winters. [CRACK VOICE · SLOW TURN] Not because I thought you would come back — because I never learned how to leave the platform.',
    directorCue:
        'Hold a beat of genuine stillness before "Not because I thought you would come back".',
    emotionalTarget: 'Restrained Heartbreak',
    improvCurveball:
        'MID-TAKE TWIST: Suddenly laugh bitterly through the heartbreak as if you just caught the irony!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e03',
    failingForwardEpisodeId: 's1_e05',
    boxOfficeRewardDollars: 225000,
  ),
  StoryEpisode(
    id: 's1_e03',
    episodeNumber: 3,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: 'BOSS DUET: The Nepo Screen Test',
    subtitle: '50/50 split-screen chemistry battle against studio heir Preston Sterling III for the breakout role.',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_nepo_baby',
    bossCoStarId: 'the_nepo_baby',
    bossCoStarName: 'PRESTON STERLING III',
    cutsceneOverrideKey: '08_rival_preston',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'BOSS RIVAL · STUDIO HEIR',
        moodTag: 'COCKY',
        line: 'Welcome to my family soundstage. Try to hit your mark while I steal every close-up in this duet.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'COMMANDING',
        line: 'Split-screen duet! Wait for Preston to finish his boast, then bury him with pure Method fire. Action!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'FRONT-ROW ARBITER',
        moodTag: 'SHARP',
        line: 'One of you leaves with a studio contract. The other leaves with a valet validation stamp.',
      ),
    ],
    sceneTitle: 'Inherit the Spotlight',
    filmOrSeriesParody: 'Dynasty on Soundstage 4',
    roleName: 'Hungry Challenger',
    scriptWithCues:
        '[STEADY GAZE · ICE COLD] You inherited the marquee, Preston, but you never earned the silence in a packed theater. [STEP FORWARD · ELECTRIC CRESCENDO] Read my lips — this soundstage belongs to whoever refuses to blink first!',
    duetLeadA:
        'PRESTON: "My surname is carved above the studio gate. Why on earth would they hand my legacy to an unknown?"',
    duetLeadB:
        'YOU: "Because a nameplate cannot act, Preston — and the audience can smell unearned privilege from the back row!"',
    directorCue:
        'React physically while Preston delivers Lead A, then explode cleanly into Lead B.',
    emotionalTarget: 'Rival Dominance',
    improvCurveball:
        'BOSS CURVEBALL: Preston forgets his line — improvise a devastating one-liner without breaking glare!',
    mandatoryCurveball: true,
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e08',
    failingForwardEpisodeId: 's1_e04',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'ACT I CAREER FORK: YOUR FIRST BIG OFFER',
      subheadline:
          'Two envelopes hit your dressing-room mirror before Act II begins. Choose your reputation.',
      leftOption: StoryChoiceOption(
        id: 'act1_indie_blackbox',
        title: 'INDIE BLACK-BOX THEATER',
        subtitle: 'Tiny budget, towering prestige. Build raw Indie Cred with Sundance Sage.',
        badgeLabel: '+25 INDIE CRED',
        targetEpisodeId: 's1_e06',
        indieCredDelta: 25,
        tabloidHeatDelta: -5,
        boxOfficeDeltaDollars: 180000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act1_sellout_commercial',
        title: 'VIRAL ENERGY-DRINK SPOT',
        subtitle: 'Massive paycheck and meme fame. Spike Tabloid Heat & Box Office immediately.',
        badgeLabel: '+30 TABLOID HEAT · +\$500K',
        targetEpisodeId: 's1_e07',
        indieCredDelta: -10,
        tabloidHeatDelta: 30,
        rivalHeatDelta: 15,
        boxOfficeDeltaDollars: 500000,
      ),
    ),
    boxOfficeRewardDollars: 450000,
  ),
  StoryEpisode(
    id: 's1_e04',
    episodeNumber: 4,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: '3 AM Golden Blender Infomercial',
    subtitle: 'FAILING FORWARD: The callback bombed — so your agent booked you live on late-night cable TV.',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_late_night_host',
    cutsceneOverrideKey: '13_comeback_infomercial',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'DEVON MILES',
        speakerRole: 'INFOMERCIAL PRODUCER',
        moodTag: 'CHAOTIC',
        line: 'Good news: you are live to 40,000 insomniacs! Bad news: the blender lid is missing and you must sell it anyway.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'STAGE MANAGER',
        moodTag: 'HYPE',
        line: 'Treat this kitchen appliance like Shakespeare. Viral clips from 3 AM TV have launched bigger careers!',
      ),
    ],
    sceneTitle: 'The Turbo-Gold Blender 9000',
    filmOrSeriesParody: 'Midnight Home Shopping Network',
    roleName: 'Desperate Pitch Host',
    scriptWithCues:
        '[MEGAWATT SMILE · MANIC JOY] Tired of lumpy smoothies ruining your destiny? [DRAMATIC ZOOM · DEAD SERIOUS] For three easy payments of nineteen ninety-nine, the Turbo-Gold Blender pulverizes ice, doubts, and every critic who said no!',
    directorCue:
        'Flip from cheesy infomercial grin into Oscar-worthy dramatic intensity on "every critic who said no".',
    emotionalTarget: 'Unhinged Charisma',
    improvCurveball:
        'MID-TAKE TWIST: Pretend the blender just launched spinach onto the camera lens — keep smiling!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e02',
    boxOfficeRewardDollars: 175000,
  ),
  StoryEpisode(
    id: 's1_e05',
    episodeNumber: 5,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: 'Parking-Lot Zombie Extra #14',
    subtitle: 'FAILING FORWARD: No speaking lines? Steal the background frame anyway until the director shouts cut!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_stunt_double',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'STUNT COORDINATOR',
        moodTag: 'GRITTY',
        line: 'Your callback stalled, so we put you in green makeup behind the craft-services truck. Make every groan cinematic.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'SURPRISED',
        line: 'Wait a second — why is Zombie Fourteen delivering better tragic subtext than my lead actor? Zoom in!',
      ),
    ],
    sceneTitle: 'Requiem of the Undead Extra',
    filmOrSeriesParody: 'Night of the Craft Services',
    roleName: 'Philosophical Zombie #14',
    scriptWithCues:
        '[HUNCHED POSTURE · HAUNTED GROAN] They only see the torn tuxedo and the green face paint... [SUDDEN POETIC CLARITY] Yet even a parking-lot extra hungers for something deeper than brains — I hunger for a close-up!',
    directorCue:
        'Start physical and monstrous, then snap cleanly into noble Shakespearean diction.',
    emotionalTarget: 'Tragic Comedy',
    improvCurveball:
        'MID-TAKE TWIST: A stunt helicopter flies overhead — shout the final line over the rotor blades!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e03',
    boxOfficeRewardDollars: 190000,
  ),
  StoryEpisode(
    id: 's1_e06',
    episodeNumber: 6,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: 'CAREER CHOICE: Black-Box Monochrome',
    subtitle: 'INDIE PATH: One bare lightbulb, thirty critics in turtlenecks, and Sundance Sage rolling 16mm film.',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_indie_auteur',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'INDIE CINEMATOGRAPHER',
        moodTag: 'ARTY',
        line: 'Respect for turning down the soda cash. Out here, there are no VFX explosions — only your eyebrows and truth.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'FRONT-ROW ARBITER',
        moodTag: 'INTRIGUED',
        line: 'Fascinating. Let us see if this newcomer actually understands quiet cinema.',
      ),
    ],
    sceneTitle: 'Rain on an Empty Bus Stop',
    filmOrSeriesParody: 'Palme d\'Asphalt',
    roleName: 'Insomniac Poet',
    scriptWithCues:
        '[STILL FRAME · MEASURED CADENCE] Every streetlight on this avenue blinks like an audition timer I forgot to answer. [SOFT EXHALE · PIERCE LENS] If nobody claps in the dark, does the performance still echo forever?',
    directorCue:
        'Minimal head motion; let micro-expressions carry the entire emotional arc.',
    emotionalTarget: 'Poetic Intensity',
    improvCurveball:
        'MID-TAKE TWIST: Whisper the final question as if confessing a secret to the camera lens.',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e08',
    boxOfficeRewardDollars: 260000,
  ),
  StoryEpisode(
    id: 's1_e07',
    episodeNumber: 7,
    actNumber: 1,
    actTitle: 'ACT I · COFFEE SHOP TO CASTING CALL',
    title: 'CAREER CHOICE: Neon Voltage Mega-Spot',
    subtitle: 'SELLOUT PATH: Wind machines, neon fog, and a half-million-dollar energy drink jingle that breaks the feed.',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_scene_stealer',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'THE ELECTRIC STAR',
        speakerRole: 'VIRAL DIRECTOR',
        moodTag: 'HYPED',
        line: 'Forget subtlety! Give me maximum teeth, double lightning fingers, and enough energy to wake up three time zones!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'RELENTLESS PAPARAZZI',
        moodTag: 'GLEE',
        line: 'Already trending! Every film snob is furious, which means your name is on twelve million screens!',
      ),
    ],
    sceneTitle: 'Hyper-Fizz Xtreme Launch',
    filmOrSeriesParody: 'Super Bowl Ad Blitz',
    roleName: 'Neon Hype Ambassador',
    scriptWithCues:
        '[EXPLOSIVE ENERGY · WIDE GRIN] Sleep is for extras! Crack open Hyper-Fizz Xtreme and feel forty thousand volts of pure red-carpet lightning! [WINK TO LENS · DROP VOICE] Warning: side effects include spontaneous standing ovations!',
    directorCue:
        'High vocal energy on sentence one, then snap into ultra-cool baritone on the warning tag.',
    emotionalTarget: 'Electric Hype',
    improvCurveball:
        'MID-TAKE TWIST: Strike a superhero freeze-frame pose for two full seconds mid-sentence!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e08',
    boxOfficeRewardDollars: 520000,
  ),

  // =========================================================================
  // ACT II — INDIE FESTIVAL BREAKOUT (7 EPISODES)
  // =========================================================================
  StoryEpisode(
    id: 's1_e08',
    episodeNumber: 8,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'Snowbound at Park Peak Fest',
    subtitle: 'Your midnight thriller just got accepted to the biggest indie festival — now nail the opening table read.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_indie_auteur',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'FESTIVAL DIRECTOR',
        moodTag: 'FOCUSED',
        line: 'Every major buyer in Hollywood is crammed inside this snowbound lodge. One unforgettable take starts a bidding war.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'GOTHIC SCREAM QUEEN',
        moodTag: 'CHILLING',
        line: 'Darling, this festival belongs to midnight horror. Let us see if your nerves survive the chandelier dropping.',
      ),
    ],
    sceneTitle: 'Footsteps in the Attic',
    filmOrSeriesParody: 'The Velvet Haunting',
    roleName: 'Trapped Archivist',
    scriptWithCues:
        '[EYES DARTING · BREATHLESS] I locked the cellar bolts twice before the blizzard hit. [FREEZE · RISING TERROR] Then why are there wet footprints leading straight up to my dressing-room mirror?',
    directorCue:
        'Keep eyes wide and reactive; let your voice drop half an octave on "dressing-room mirror".',
    emotionalTarget: 'Creeping Dread',
    improvCurveball:
        'MID-TAKE TWIST: Look sharply off-camera left as if someone just tapped your shoulder!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e09',
    failingForwardEpisodeId: 's1_e11',
    boxOfficeRewardDollars: 400000,
  ),
  StoryEpisode(
    id: 's1_e09',
    episodeNumber: 9,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'Bidding War in the Lobby',
    subtitle: 'Rival distributors want your signature before sunrise — pitch your breakout monologue live.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_mob_boss',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'STUDIO FINANCIER',
        moodTag: 'COOL',
        line: 'Ten million on the table if you can command this room without raising your voice above a razor whisper.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'METHOD CHAMELEON',
        moodTag: 'MENTOR',
        line: 'Power never shouts. Let them lean forward to catch every syllable.',
      ),
    ],
    sceneTitle: 'The Midnight Acquisition',
    filmOrSeriesParody: 'The Deal Maker',
    roleName: 'Ice-Cold Negotiator',
    scriptWithCues:
        '[CALM SMIRK · SILKY AUTHORITY] You flew across three time zones because you already know what happens if your rival buys this picture. [SLOW PAUSE · FINAL BLOW] Add a zero to that offer before my coffee gets cold.',
    directorCue:
        'Hold unwavering eye contact; slow down deliberately on "Add a zero".',
    emotionalTarget: 'Calculated Power',
    improvCurveball:
        'MID-TAKE TWIST: Pretend to slide an invisible contract across the table and tap it twice!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e10',
    failingForwardEpisodeId: 's1_e12',
    boxOfficeRewardDollars: 550000,
  ),
  StoryEpisode(
    id: 's1_e10',
    episodeNumber: 10,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'BOSS DUET: Ravenna\'s Midnight Scream',
    subtitle: 'Gothic Scream Queen Ravenna Graves challenges you to a 50/50 horror duet with a mandatory 15s Curveball!',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_scream_queen',
    bossCoStarId: 'the_scream_queen',
    bossCoStarName: 'RAVENNA GRAVES',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'BOSS RIVAL · SCREAM QUEEN',
        moodTag: 'WICKED',
        line: 'I have haunted twelve franchises without losing a single close-up. Dare to share the candlelight with me?',
      ),
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'DIRECTOR',
        moodTag: 'EXCITED',
        line: 'Mandatory 15-second Improv Curveball armed! Survive Ravenna\'s twist and the festival trophy is yours.',
      ),
    ],
    sceneTitle: 'The Candlelight Confrontation',
    filmOrSeriesParody: 'Crimson Manor III',
    roleName: 'Fearless Exorcist',
    scriptWithCues:
        '[STEADY BREATH · DEFIANT] Blow out every candle in this theater, Ravenna — shadows only scare amateurs. [SURGE FORWARD · THUNDEROUS] I read the final page of your script, and tonight the phantom takes a bow to me!',
    duetLeadA:
        'RAVENNA: "Step one inch closer to my velvet curtain and I will turn your breakout premiere into a ghost story!"',
    duetLeadB:
        'YOU: "Save the purple smoke, Ravenna — the audience came to watch a new sovereign claim the midnight crown!"',
    directorCue:
        'Match Ravenna\'s theatrical gothic flair, then pivot smoothly when the 15s Curveball triggers.',
    emotionalTarget: 'Gothic Defiance',
    improvCurveball:
        'MANDATORY BOSS CURVEBALL: The studio lights cut out — finish your final sentence in a chilling whisper!',
    mandatoryCurveball: true,
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e15',
    failingForwardEpisodeId: 's1_e11',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'ACT II CAREER FORK: FESTIVAL WINNER\'S CROSSROADS',
      subheadline:
          'Standing ovation in the snow! Decide how you capitalize on the buzz before Act III.',
      leftOption: StoryChoiceOption(
        id: 'act2_midnight_qa',
        title: 'MIDNIGHT AUTEUR Q&A',
        subtitle: 'Debate film craft live with the critics. Massive Indie Cred boost.',
        badgeLabel: '+30 INDIE CRED',
        targetEpisodeId: 's1_e13',
        indieCredDelta: 30,
        tabloidHeatDelta: 5,
        boxOfficeDeltaDollars: 420000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act2_franchise_test',
        title: 'STUDIO FRANCHISE SCREEN TEST',
        subtitle: 'Sign a headline-grabbing blockbuster option. Big Box Office & Rival Heat!',
        badgeLabel: '+25 TABLOID · +\$1.2M',
        targetEpisodeId: 's1_e14',
        indieCredDelta: -5,
        tabloidHeatDelta: 25,
        rivalHeatDelta: 20,
        boxOfficeDeltaDollars: 1200000,
      ),
    ),
    boxOfficeRewardDollars: 900000,
  ),
  StoryEpisode(
    id: 's1_e11',
    episodeNumber: 11,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'Haunted Dinner-Theater Emergency',
    subtitle: 'FAILING FORWARD: Your indie cut got delayed — fill in as Count Dramatic at a screaming dinner show!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_scream_queen',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'EMERGENCY BOOKER',
        moodTag: 'FRANTIC',
        line: 'The festival reel jammed! Good news — table seven has a studio scout eating garlic bread. Act your cape off!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'GUEST CRITIC',
        moodTag: 'AMUSED',
        line: 'Dinner theater? Bold move. If you sell this cheese with real conviction, I might actually respect you.',
      ),
    ],
    sceneTitle: 'Count Velvet\'s Soup Course',
    filmOrSeriesParody: 'Murder at Bistro 13',
    roleName: 'Understudy Vampire Lord',
    scriptWithCues:
        '[SWEEPING GESTURE · GRAND OPERA] Who dares bring extra garlic bread into my cursed banquet hall?! [WINK · DEADPAN PIVOT] Wait — is that roasted rosemary butter? Very well, the curse pauses until dessert!',
    directorCue:
        'Go 100% operatic gothic villain, then drop into crisp comedic timing on the butter line.',
    emotionalTarget: 'Theatrical Comedy',
    improvCurveball:
        'MID-TAKE TWIST: Pretend your cape caught on a waiter\'s tray — yank it free in character!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e09',
    boxOfficeRewardDollars: 300000,
  ),
  StoryEpisode(
    id: 's1_e12',
    episodeNumber: 12,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'Mega-Shark Cyclone IV: Reshoots',
    subtitle: 'FAILING FORWARD: Green-screen B-movie rescue mission — sell a foam fin like it is Academy cinema!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_action_hero',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_action_hero',
        speakerName: 'REX TITAN',
        speakerRole: 'B-MOVIE VETERAN',
        moodTag: 'PUMPED',
        line: 'Every legend has a cheesy monster sequel on their resume. Commit so hard to that tennis ball on a stick that audiences weep!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'STUNT PRO',
        moodTag: 'READY',
        line: 'Wind fan at level ten! Scream like a flying shark just stole your convertible!',
      ),
    ],
    sceneTitle: 'Eye of the Fin-Storm',
    filmOrSeriesParody: 'Cyclone Jaws IV',
    roleName: 'Rogue Meteorologist',
    scriptWithCues:
        '[SQUINT AGAINST WIND · HEROIC SHOUT] The barometer just snapped in half — that is not hail falling from the sky, those are great whites! [SALUTE · PURE GRAVITAS] Grab the chainsaw umbrella; somebody has to save the boardwalk!',
    directorCue:
        'Play the absurd dialogue completely straight with action-hero urgency.',
    emotionalTarget: 'Action Absurdism',
    improvCurveball:
        'MID-TAKE TWIST: Duck sideways from an imaginary flying surfboard and finish the line!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e10',
    boxOfficeRewardDollars: 350000,
  ),
  StoryEpisode(
    id: 's1_e13',
    episodeNumber: 13,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'CAREER CHOICE: The Critics\' Roundtable',
    subtitle: 'INDIE PATH: Defend your artistic vision live under the piercing gaze of The Veteran Film Critic.',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_critic',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'FRONT-ROW ARBITER',
        moodTag: 'ANALYTICAL',
        line: 'Every young star claims to love the craft until the studio check clears. Prove your manifesto right now.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'DIRECTOR',
        moodTag: 'PROUD',
        line: 'Speak from the gut. Make every critic in the front row put down their gold fountain pen.',
      ),
    ],
    sceneTitle: 'Manifesto of the Close-Up',
    filmOrSeriesParody: 'Cinema Uncut',
    roleName: 'Breakout Auteur Star',
    scriptWithCues:
        '[WARM CONVICTION · MEASURED] You can build a hundred-million-dollar spaceship with computers, [LEAN IN · ELECTRIC SINCERITY] but you still cannot fake the split second a human heart breaks in close-up. That is why the theater stays alive.',
    directorCue:
        'Deliver with quiet authority and authentic warmth — zero overacting.',
    emotionalTarget: 'Artistic Conviction',
    improvCurveball:
        'MID-TAKE TWIST: Pause to point gently at the lens on "human heart breaks".',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e15',
    boxOfficeRewardDollars: 520000,
  ),
  StoryEpisode(
    id: 's1_e14',
    episodeNumber: 14,
    actNumber: 2,
    actTitle: 'ACT II · INDIE FESTIVAL BREAKOUT',
    title: 'CAREER CHOICE: Franchise Suit Fitting',
    subtitle: 'FRANCHISE PATH: Rex Titan hands you the keys to a cosmic blockbuster trailer teaser.',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_action_hero',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_action_hero',
        speakerName: 'REX TITAN',
        speakerRole: 'BLOCKBUSTER JUGGERNAUT',
        moodTag: 'EPIC',
        line: 'Sixty-second Comic Expo teaser! Drop one iconic catchphrase that sells ten million action figures by Tuesday.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'PRESS',
        moodTag: 'BUZZING',
        line: 'Leaked set photos already hit two million likes! Give them the hero stare!',
      ),
    ],
    sceneTitle: 'Star-Breaker Teaser #1',
    filmOrSeriesParody: 'Galactic Vanguard',
    roleName: 'Commander Nova',
    scriptWithCues:
        '[STEEL JAW · LOW GRAVEL] They told us the galaxy ran out of heroes ten years ago. [RAISE CHIN · THUNDER] Tell the armada to check their radar — the sequel starts right now!',
    directorCue:
        'Lower your vocal register, square your shoulders, and hold the final hero stare for two beats.',
    emotionalTarget: 'Blockbuster Gravitas',
    improvCurveball:
        'MID-TAKE TWIST: Pretend an explosion flashes behind you — do NOT flinch!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e15',
    boxOfficeRewardDollars: 1350000,
  ),

  // =========================================================================
  // ACT III — PAPARAZZI PRESS GAUNTLET (7 EPISODES)
  // =========================================================================
  StoryEpisode(
    id: 's1_e15',
    episodeNumber: 15,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'Ambush on Rodeo Drive',
    subtitle: 'Overnight fame brings twenty flashing lenses and a leaked rumor threatening your lead contract.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_paparazzi',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'RELENTLESS PAPARAZZI',
        moodTag: 'CHAOTIC',
        line: 'Smile! Rumor says Valentina Lux wants you booted from the premiere! Give us a meltdown for the front page!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'CRISIS PUBLICIST',
        moodTag: 'URGENT',
        line: 'Do NOT swing at the lens! Flip the scandal into pure charisma in thirty seconds flat!',
      ),
    ],
    sceneTitle: 'Velvet Rope Counter-Punch',
    filmOrSeriesParody: 'TMZ Midnight Special',
    roleName: 'Cornered Rising Star',
    scriptWithCues:
        '[COOL SUNGLASSES TILT · PLAYFUL SMIRK] Honestly, Freddie, if you are going to follow me for six blocks, at least catch my good lighting. [SHARP TURN · COMMANDING] Tell the tabloids my contract is inked in gold — see you Friday at the box office!',
    directorCue:
        'Stay effortless and unbothered; turn the camera ambush into a free commercial for yourself.',
    emotionalTarget: 'Unshakeable Cool',
    improvCurveball:
        'MID-TAKE TWIST: Shield your eyes from an imaginary camera flash while keeping your smirk intact!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e16',
    failingForwardEpisodeId: 's1_e18',
    boxOfficeRewardDollars: 850000,
  ),
  StoryEpisode(
    id: 's1_e16',
    episodeNumber: 16,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'Late-Night Couch Hot Seat',
    subtitle: 'Devon Miles invites you onto national television — survive his surprise rapid-fire monologue challenge.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_late_night_host',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'DEVON MILES',
        speakerRole: 'AFTER-HOURS EMCEE',
        moodTag: 'CHARMING',
        line: 'Eight million viewers are watching live! Give them a story so wild that Studio 8H has to rewind the tape.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'THE ELECTRIC STAR',
        speakerRole: 'BACKSTAGE BANDLEADER',
        moodTag: 'HYPED',
        line: 'Hit the punchline clean and the studio audience will lift the roof!',
      ),
    ],
    sceneTitle: 'The Couch Confession',
    filmOrSeriesParody: 'After Midnight Live',
    roleName: 'Viral Talk-Show Guest',
    scriptWithCues:
        '[RELAXED LEAN · CONSPIRATORIAL] Look, Devon, I never meant to lock the studio chief inside the craft-services trailer. [DEADPAN BEAT · BIG LAUGH] In my defense, the sign said "Method Actors Only" and I was committed to the bit!',
    directorCue:
        'Nail the comedic timing pause before "In my defense" — win the room with warmth.',
    emotionalTarget: 'Late-Night Wit',
    improvCurveball:
        'MID-TAKE TWIST: Point to the imaginary studio band for a rimshot right after the punchline!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e17',
    failingForwardEpisodeId: 's1_e19',
    boxOfficeRewardDollars: 1050000,
  ),
  StoryEpisode(
    id: 's1_e17',
    episodeNumber: 17,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'BOSS DUET: Flashbulb Stone-Faced Gauntlet',
    subtitle: 'STONE-FACED HAZARD: Flashbulb Freddie fires absurd tabloid bait in a 50/50 press duet — do NOT crack a smile!',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_paparazzi',
    bossCoStarId: 'the_paparazzi',
    bossCoStarName: 'FLASHBULB FREDDIE',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'BOSS RIVAL · TABLOID KING',
        moodTag: 'MISCHIEVOUS',
        line: 'Live press conference! I am going to ask the most ridiculous rumors in Hollywood history — blink or laugh once and you lose!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'METHOD COACH',
        moodTag: 'SERIOUS',
        line: 'Stone-Faced Method Mode engaged! Neutral baseline locked — keep your face carved from granite.',
      ),
    ],
    sceneTitle: 'No Comment Under Fire',
    filmOrSeriesParody: 'Press Conference Panic',
    roleName: 'Stone-Faced Megastar',
    scriptWithCues:
        '[ZERO SMILE · ICE GRANITE] Let me address the rumor clearly: I did not adopt a raccoon to coach my Shakespearean vowels. [FLAT DEADPAN · RAZOR FOCUS] My vocal coach is a licensed ferret, and I will take no further questions.',
    duetLeadA:
        'FREDDIE: "Breaking news! Is it true you fired your co-star because he ate your lucky gluten-free crouton?!"',
    duetLeadB:
        'YOU: "That crouton was a paid cast member with SAG credentials, Freddie. Respect the guild and lower your flash."',
    directorCue:
        'Deliver ridiculous lines with 100% presidential seriousness — zero smirking or laughing!',
    emotionalTarget: 'Stone-Faced Poise',
    improvCurveball:
        'STONE-FACED CURVEBALL: Keep a deadpan stare for 3 full seconds after finishing the last word!',
    mandatoryCurveball: true,
    stoneFacedHazard: true,
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e22',
    failingForwardEpisodeId: 's1_e18',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'ACT III CAREER FORK: CONTROL THE NARRATIVE',
      subheadline:
          'You survived the flashbulb storm! Choose how you spin the headlines heading into Act IV.',
      leftOption: StoryChoiceOption(
        id: 'act3_whistleblower_doc',
        title: 'SERIOUS AUTEUR INTERVIEW',
        subtitle: 'Call out shallow hype and champion real acting. Surge in Indie Cred.',
        badgeLabel: '+30 INDIE CRED',
        targetEpisodeId: 's1_e20',
        indieCredDelta: 30,
        tabloidHeatDelta: -10,
        boxOfficeDeltaDollars: 750000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act3_roast_takeover',
        title: 'LIVE ROAST TAKEOVER',
        subtitle: 'Roast every rival on primetime TV! Explosive Tabloid Heat & Box Office.',
        badgeLabel: '+35 TABLOID · +\$1.8M',
        targetEpisodeId: 's1_e21',
        indieCredDelta: -10,
        tabloidHeatDelta: 35,
        rivalHeatDelta: 25,
        boxOfficeDeltaDollars: 1800000,
      ),
    ),
    boxOfficeRewardDollars: 1500000,
  ),
  StoryEpisode(
    id: 's1_e18',
    episodeNumber: 18,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'The Notes-App Apology Take',
    subtitle: 'FAILING FORWARD: A bad clip went viral — film a hilariously sincere comeback apology that wins back the internet!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_showrunner',
    cutsceneOverrideKey: '13_comeback_infomercial',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'CRISIS MANAGER',
        moodTag: 'STRESSED',
        line: 'Deep sigh at the camera, cozy hoodie on, zero makeup lighting. Turn this PR disaster into viral gold!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'DEVON MILES',
        speakerRole: 'MEDIA ANALYST',
        moodTag: 'GRINNING',
        line: 'If you poke fun at yourself with genuine charm, the comment section flips in sixty seconds.',
      ),
    ],
    sceneTitle: 'Sigh, Adjust Camera, Apologize',
    filmOrSeriesParody: 'Canceled by Noon',
    roleName: 'Humbled Viral Star',
    scriptWithCues:
        '[HEAVY DRAMATIC SIGH · ADJUST LENS] I did not want to make this video... mostly because my ring light was unplugged. [SUDDEN WARM HONESTY] Look, I stumbled under pressure, I own it, and tomorrow I am stepping right back onto the soundstage twice as sharp.',
    directorCue:
        'Parody the classic dramatic sigh, then land the second sentence with genuine likable grit.',
    emotionalTarget: 'Charming Humility',
    improvCurveball:
        'MID-TAKE TWIST: Pretend a cat just jumped onto your keyboard — keep your heartfelt tone!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e16',
    boxOfficeRewardDollars: 620000,
  ),
  StoryEpisode(
    id: 's1_e19',
    episodeNumber: 19,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'The Golden Blender Reunion Special',
    subtitle: 'FAILING FORWARD: Lean into your humble roots on a viral charity stream and trigger a massive underdog comeback!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_scene_stealer',
    cutsceneOverrideKey: '13_comeback_infomercial',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'THE ELECTRIC STAR',
        speakerRole: 'STREAM HOST',
        moodTag: 'ELECTRIC',
        line: 'Fans dug up your 3 AM blender clip! Instead of hiding it, remix it live for charity and own the whole feed!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'PRESS',
        moodTag: 'STUNNED',
        line: 'Wait — they are actually cheering?! You just turned my worst hit-piece into your comeback anthem!',
      ),
    ],
    sceneTitle: 'Smoothies of Destiny',
    filmOrSeriesParody: 'Comeback Telethon',
    roleName: 'Fearless Comeback Star',
    scriptWithCues:
        '[PROUD GRIN · FULL VOICE] Yes, that was me at three in the morning selling chrome kitchenware! [FIERCE HEART · POINT TO LENS] Never laugh at the rung someone climbed to reach the penthouse — now watch me blend the competition!',
    directorCue:
        'Radiate contagious confidence and underdog pride.',
    emotionalTarget: 'Underdog Triumph',
    improvCurveball:
        'MID-TAKE TWIST: Mime pouring an invisible victory smoothie and toast the camera!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e17',
    boxOfficeRewardDollars: 740000,
  ),
  StoryEpisode(
    id: 's1_e20',
    episodeNumber: 20,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'CAREER CHOICE: The 60-Minute Tell-All',
    subtitle: 'INDIE PATH: Sit across from The Veteran Film Critic and deliver the interview that makes Academy voters take notice.',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_critic',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'INTERVIEWER',
        moodTag: 'RESPECTFUL',
        line: 'Few actors survive tabloid fame with their artistry intact. Tell the Academy what drives you when the cameras stop.',
      ),
    ],
    sceneTitle: 'Beyond the Velvet Rope',
    filmOrSeriesParody: 'Inside the Actor\'s Chair',
    roleName: 'Award-Season Contender',
    scriptWithCues:
        '[QUIET DIGNITY · STEADY EYES] Flashbulbs fade in five minutes. A truthful performance stays with a stranger for fifty years. [WARM RESOLVE] Give me one honest scene over a thousand staged scandals every single day.',
    directorCue:
        'Speak slowly and deeply; let sincerity shine through your eyes.',
    emotionalTarget: 'Noble Sincerity',
    improvCurveball:
        'MID-TAKE TWIST: Nod slowly once before the final line as if answering a tough follow-up.',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e22',
    boxOfficeRewardDollars: 950000,
  ),
  StoryEpisode(
    id: 's1_e21',
    episodeNumber: 21,
    actNumber: 3,
    actTitle: 'ACT III · PAPARAZZI PRESS GAUNTLET',
    title: 'CAREER CHOICE: Primetime Celebrity Roast',
    subtitle: 'TABLOID PATH: Step up to the gold podium and roast Preston, Freddie, and Valentina in one blistering set!',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_late_night_host',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'DEVON MILES',
        speakerRole: 'ROAST MASTER',
        moodTag: 'WILD',
        line: 'No mercy, no teleprompter safety net! Roast Hollywood\'s biggest egos and claim the top trending spot!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'FRONT ROW TARGET',
        moodTag: 'GLARING',
        line: 'Mention my lighting contract once and we settle this on Soundstage 1, darling.',
      ),
    ],
    sceneTitle: 'Toast of the Town',
    filmOrSeriesParody: 'The Comedy Friars Gala',
    roleName: 'Fearless Roast Headliner',
    scriptWithCues:
        '[COCKY LEAN · MIC GRIP] Preston brought his uncle\'s studio pass just to get into the buffet, and Valentina demanded a stunt double to clap for me! [MIC DROP GRIN] Relax, legends — there is plenty of box office left after I take first place!',
    directorCue:
        'Sharp punchline rhythm; land a dazzling grin right after "stunt double to clap for me".',
    emotionalTarget: 'Razor Comedy',
    improvCurveball:
        'MID-TAKE TWIST: Pause as if waiting for crowd applause, then wave them down playfully!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e22',
    boxOfficeRewardDollars: 1950000,
  ),

  // =========================================================================
  // ACT IV — BLOCKBUSTER SOUNDSTAGE SHOWDOWN (7 EPISODES)
  // =========================================================================
  StoryEpisode(
    id: 's1_e22',
    episodeNumber: 22,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'Soundstage 1: The \$200M Set',
    subtitle: 'You landed top billing on the biggest movie of the year — and the script was rewritten ten minutes ago.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_director',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'INTENSE',
        line: 'Two hundred million dollars, four hundred crew members, and one sunset left. Show them why your name is above the title!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'CO-STAR DIVA',
        moodTag: 'ICY',
        line: 'Do not step into my key light, rookie. I won three statuettes before you learned where the lens was.',
      ),
    ],
    sceneTitle: 'Bridge Before Collapse',
    filmOrSeriesParody: 'Apex Horizon',
    roleName: 'Lead Mission Commander',
    scriptWithCues:
        '[URGENT COMMAND · CHEST OUT] Every alarm on this deck is screaming at us to abort! [STEEL RESOLVE · EYES LOCKED] I did not bring this crew across half the planet to blink at the finish line — hold the throttle and follow my lead!',
    directorCue:
        'Project crisp, commanding blockbuster energy that fills the entire frame.',
    emotionalTarget: 'Heroic Command',
    improvCurveball:
        'MID-TAKE TWIST: Brace your shoulders against an imaginary shockwave mid-sentence!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e23',
    failingForwardEpisodeId: 's1_e25',
    boxOfficeRewardDollars: 2400000,
  ),
  StoryEpisode(
    id: 's1_e23',
    episodeNumber: 23,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'The Rain-Soaked Betrayal',
    subtitle: 'The third-act emotional twist leaks — nail the dramatic betrayal scene in a single unbroken take.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_method_actor',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'ACTING PARTNER',
        moodTag: 'HEAVY',
        line: 'This is the clip they play at the Academy Awards when they read your name. Hold nothing back.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'STAGE MANAGER',
        moodTag: 'HUSHED',
        line: 'Quiet on set! Rain towers active! Roll camera!',
      ),
    ],
    sceneTitle: 'You Sold the Blueprints',
    filmOrSeriesParody: 'Apex Horizon · Act III',
    roleName: 'Betrayed Partner',
    scriptWithCues:
        '[TREMBLING BREATH · STUNNED] I handed you the cipher because you were the only voice in this building I trusted. [VOLCANIC RISE · PIERCING] Look me in the eyes and tell me the payout was worth burning everything we built!',
    directorCue:
        'Transition smoothly from quiet shock into controlled, devastating righteous fury.',
    emotionalTarget: 'Raw Betrayal',
    improvCurveball:
        'MID-TAKE TWIST: Let your voice drop back to a lethal whisper on the final three words!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e24',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 2800000,
  ),
  StoryEpisode(
    id: 's1_e24',
    episodeNumber: 24,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'BOSS DUET: Crown of the Soundstage',
    subtitle: 'Prima Donna Diva Valentina Lux demands the final close-up — out-act Hollywood royalty in a 50/50 Boss Duet!',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_diva',
    bossCoStarId: 'the_diva',
    bossCoStarName: 'VALENTINA LUX',
    cutsceneOverrideKey: '09_rival_valentina',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'BOSS RIVAL · PRIMA DONNA',
        moodTag: 'REGAL',
        line: 'Cameras adore legends, darling, not overnight sensations. Step into my spotlight and see how hot 24-karat lighting really burns.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'THRILLED',
        line: 'Pure cinema! Fifty-fifty split screen, live audio, zero retakes — give me the showdown of the decade!',
      ),
    ],
    sceneTitle: 'Only One Name Above the Title',
    filmOrSeriesParody: 'Crown of Velvet',
    roleName: 'Challenger for the Throne',
    scriptWithCues:
        '[REGAL POISE · CHIN HIGH] Keep your velvet ropes and your diamond glare, Valentina — I respect your crown, I just do not fear it. [UNSHAKABLE FIRE] When the curtains rise on Academy Night, the spotlight is big enough for a new dynasty!',
    duetLeadA:
        'VALENTINA: "Every lens on this lot bends to my silhouette, sweetheart. Are you truly ready to share oxygen with a titan?"',
    duetLeadB:
        'YOU: "I did not come here to stand in your shadow, Valentina — I came to raise the wattage until the whole theater glows!"',
    directorCue:
        'Radiate effortless A-List royalty; never rush a single syllable against Valentina.',
    emotionalTarget: 'A-List Majesty',
    improvCurveball:
        'BOSS CURVEBALL: Valentina steals your spotlight cue — respond with an iconic slow bow and piercing gaze!',
    mandatoryCurveball: true,
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e29',
    failingForwardEpisodeId: 's1_e25',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'ACT IV CAREER FORK: OSCAR CAMPAIGN STRATEGY',
      subheadline:
          'Your blockbuster shattered records! Pick your final signature film before Academy Night.',
      leftOption: StoryChoiceOption(
        id: 'act4_onetake_masterpiece',
        title: 'ONE-TAKE INDIE MASTERPIECE',
        subtitle: '90-minute single shot with zero cuts. Maximum prestige & Indie Cred.',
        badgeLabel: '+35 INDIE · +PRESTIGE',
        targetEpisodeId: 's1_e27',
        indieCredDelta: 35,
        tabloidHeatDelta: -5,
        boxOfficeDeltaDollars: 1500000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act4_billion_trilogy',
        title: 'BILLION-DOLLAR TRILOGY CLIMAX',
        subtitle: 'Global IMAX premiere tour! Monumental Box Office & Tabloid Heat.',
        badgeLabel: '+30 TABLOID · +\$4.5M',
        targetEpisodeId: 's1_e28',
        indieCredDelta: -5,
        tabloidHeatDelta: 30,
        rivalHeatDelta: 20,
        boxOfficeDeltaDollars: 4500000,
      ),
    ),
    boxOfficeRewardDollars: 3600000,
  ),
  StoryEpisode(
    id: 's1_e25',
    episodeNumber: 25,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'Hanging From Wire Rig #7',
    subtitle: 'FAILING FORWARD: A stunt harness jammed ten feet in the air — deliver your monologue dangling mid-flight!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_stunt_double',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'STUNT PRO',
        moodTag: 'HYPE',
        line: 'Winch is stuck for forty seconds! The director kept cameras rolling — turn this harness jam into the coolest stunt ad-lib ever!',
      ),
    ],
    sceneTitle: 'Suspended Conviction',
    filmOrSeriesParody: 'Skyline Rescue',
    roleName: 'Dangling Action Lead',
    scriptWithCues:
        '[SWAYING DRAMATICALLY · GRITTED SMILE] You thought cutting my cable would stop the mission? [COOL CHUCKLE · HEROIC] Honestly, the view from ten feet up is fantastic — somebody toss me my sunglasses!',
    directorCue:
        'Lean left and right subtly as if dangling on a stunt wire while keeping fearless action charm.',
    emotionalTarget: 'Fearless Swashbuckle',
    improvCurveball:
        'MID-TAKE TWIST: Pretend the harness drops two inches — catch your breath and keep smiling!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e23',
    boxOfficeRewardDollars: 1400000,
  ),
  StoryEpisode(
    id: 's1_e26',
    episodeNumber: 26,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'Soap Opera Evil-Twin Twist',
    subtitle: 'FAILING FORWARD: Studio reshoots stalled — guest-star in a daytime soap cliffhanger and remind America who you are!',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_diva',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'GUEST PRODUCER',
        moodTag: 'DRAMATIC',
        line: 'Dramatic zoom! Sharp gasp! If you can sell an evil-twin coma reveal, you can survive any Academy room.',
      ),
    ],
    sceneTitle: 'Days of Our Soundstage',
    filmOrSeriesParody: 'As the Marquee Turns',
    roleName: 'Secret Amnesiac Twin',
    scriptWithCues:
        '[WHIP HEAD TURN · GASP] No, Julian — I am not your long-lost twin who vanished on the yacht! [SINISTER SMIRK · SLOW ZOOM] I am the triplet who inherited the yacht AND the production company!',
    directorCue:
        'Give peak melodramatic soap-opera eyebrow lift and razor-sharp dramatic pauses.',
    emotionalTarget: 'Campy Melodrama',
    improvCurveball:
        'MID-TAKE TWIST: Hold a dramatic villainous stare into the lens as imaginary organ music swells!',
    passThreshold: 60.0,
    aListThreshold: 76.0,
    nextCoreEpisodeId: 's1_e24',
    boxOfficeRewardDollars: 1600000,
  ),
  StoryEpisode(
    id: 's1_e27',
    episodeNumber: 27,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'CAREER CHOICE: The Unbroken One-Take',
    subtitle: 'INDIE PATH: One camera, zero edits, pure breathing cinema with Sundance Sage and Julian Vane.',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_indie_auteur',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'AUTEUR DIRECTOR',
        moodTag: 'REVERENT',
        line: 'No score, no CGI, no rescue edits. Just one unforgettable minute that echoes straight to the Golden Envelope.',
      ),
    ],
    sceneTitle: 'Last Light in the Dressing Room',
    filmOrSeriesParody: 'The Quiet Encore',
    roleName: 'Veteran Stage Luminary',
    scriptWithCues:
        '[GENTLE BREATH · INTIMATE] We paint our faces under hot bulbs hoping somebody in row twenty feels a little less alone tonight. [LUMINOUS SMILE · SOFT POWER] If one person walks out braver than they walked in, the curtain did its job.',
    directorCue:
        'Let genuine stillness and emotional generosity anchor every single phrase.',
    emotionalTarget: 'Luminous Vulnerability',
    improvCurveball:
        'MID-TAKE TWIST: Let a subtle genuine smile break through right on "walks out braver".',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e29',
    boxOfficeRewardDollars: 1900000,
  ),
  StoryEpisode(
    id: 's1_e28',
    episodeNumber: 28,
    actNumber: 4,
    actTitle: 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN',
    title: 'CAREER CHOICE: Global IMAX Premiere Rally',
    subtitle: 'BLOCKBUSTER PATH: Ten thousand fans roaring outside the Chinese Theater — ignite the global box-office finale!',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_action_hero',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_action_hero',
        speakerName: 'REX TITAN',
        speakerRole: 'CO-STAR',
        moodTag: 'ROARING',
        line: 'Two hundred million opening weekend! Grab the golden mic and bring Hollywood Boulevard to its feet!',
      ),
    ],
    sceneTitle: 'Opening Night Roar',
    filmOrSeriesParody: 'Apex Horizon: Endgame',
    roleName: 'Global Box-Office Monarch',
    scriptWithCues:
        '[STADIUM ENERGY · ARMS WIDE] Hollywood, can you hear that thunder?! [PROUD CRESCENDO · ELECTRIFYING] They told us big-screen magic was over — tonight we broke every box-office record on earth together!',
    directorCue:
        'Deliver with booming stadium charisma and celebratory red-carpet energy.',
    emotionalTarget: 'Triumphant Spectacle',
    improvCurveball:
        'MID-TAKE TWIST: Cup your ear toward the roaring crowd and salute the balcony!',
    passThreshold: 65.0,
    aListThreshold: 78.0,
    nextCoreEpisodeId: 's1_e29',
    boxOfficeRewardDollars: 5000000,
  ),

  // =========================================================================
  // ACT V — 24K ACADEMY GRAND FINALE & 4 ENDINGS (7 EPISODES)
  // =========================================================================
  StoryEpisode(
    id: 's1_e29',
    episodeNumber: 29,
    actNumber: 5,
    actTitle: 'ACT V · 24K ACADEMY GRAND FINALE',
    title: 'Nomination Morning at 5 AM',
    subtitle: 'The live Academy nominations roll — your name echoes across the world. Deliver the reaction shot of a lifetime.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_showrunner',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'EXECUTIVE PRODUCER',
        moodTag: 'ECSTATIC',
        line: 'YOU MADE THE BALLOT! Best Lead Performance of the Year! Every network wants a thirty-second live reaction!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'ACADEMY VOTER',
        moodTag: 'IMPRESSED',
        line: 'From a coffee counter to the final five. Now show the Academy you are built for immortality.',
      ),
    ],
    sceneTitle: 'Five AM Gold',
    filmOrSeriesParody: 'The Golden Ballot',
    roleName: 'First-Time Academy Nominee',
    scriptWithCues:
        '[DISBELIEF · HANDS TO HEART] Twelve months ago I was rehearsing monologues behind an espresso bar hoping someone would hear me. [TRIUMPHANT GLOW] To every dreamer still waiting on their first callback — keep rolling tape, because your morning is coming!',
    directorCue:
        'Start breathless with authentic surprise, then swell into inspiring Academy-worthy warmth.',
    emotionalTarget: 'Awestruck Gratitude',
    improvCurveball:
        'MID-TAKE TWIST: Wipe away an imaginary happy tear without losing your triumphant smile!',
    passThreshold: 65.0,
    aListThreshold: 80.0,
    nextCoreEpisodeId: 's1_e30',
    boxOfficeRewardDollars: 3500000,
  ),
  StoryEpisode(
    id: 's1_e30',
    episodeNumber: 30,
    actNumber: 5,
    actTitle: 'ACT V · 24K ACADEMY GRAND FINALE',
    title: 'Red Carpet Arrival: 100 Cameras',
    subtitle: 'Tuxedos, velvet, and every rival you ever faced lining the golden carpet before the doors lock.',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_diva',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'FELLOW NOMINEE',
        moodTag: 'RESPECTFUL',
        line: 'Look at you, darling. You actually survived my soundstage. May the finest performance claim the envelope tonight.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'FORMER RIVAL',
        moodTag: 'HUMBLED',
        line: 'Okay, fine — you earned every inch of this carpet. Go win the whole thing.',
      ),
    ],
    sceneTitle: 'The Golden Walk',
    filmOrSeriesParody: 'Premiere of the Century',
    roleName: 'Red Carpet Icon',
    scriptWithCues:
        '[POISED CONFIDENCE · REGAL TURN] Every stumble, every three-AM retake, every closed door led straight to this carpet. [MAGNETIC SMILE · COMMANDING] Turn up the spotlights — tonight we make cinema history!',
    directorCue:
        'Own every pixel of the frame with effortless star power.',
    emotionalTarget: 'Iconic Poise',
    improvCurveball:
        'MID-TAKE TWIST: Turn smoothly over your shoulder for one final red-carpet paparazzi pose!',
    passThreshold: 65.0,
    aListThreshold: 80.0,
    nextCoreEpisodeId: 's1_e31',
    boxOfficeRewardDollars: 4200000,
  ),
  StoryEpisode(
    id: 's1_e31',
    episodeNumber: 31,
    actNumber: 5,
    actTitle: 'ACT V · 24K ACADEMY GRAND FINALE',
    title: 'GRAND FINALE BOSS DUET: The Academy Screen Test',
    subtitle: 'The ultimate live onstage dramatic duet with The Auteur Director — your final score & career choices lock in your Ending!',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_director',
    bossCoStarId: 'the_director',
    bossCoStarName: 'THE AUTEUR DIRECTOR',
    cutsceneOverrideKey: '16_reward_golden_envelope',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'FINAL BOSS · LENS COMMANDER',
        moodTag: 'LEGENDARY',
        line: 'One final live duet before the Golden Envelope opens. Show the entire world why you were born to Act Like It!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'ACADEMY CHAIR',
        moodTag: 'AWE',
        line: 'Every choice you made across five acts converges right now. Silence in the grand hall — action!',
      ),
    ],
    sceneTitle: 'The Final Curtain Call',
    filmOrSeriesParody: 'Hollywood Rise · Grand Finale',
    roleName: 'Legend in the Making',
    scriptWithCues:
        '[QUIET MAGNETISM · FULL PRESENCE] They asked me what it takes to survive this town when the lights go dark. [SOARING CRESCENDO · UNFORGETTABLE] You do not wait for permission to be great — you step onto the mark, look straight down the barrel of the lens, and make the whole world believe!',
    duetLeadA:
        'DIRECTOR: "Lights are hot, ten million eyes are locked on you — prove this was never luck. Give me immortality!"',
    duetLeadB:
        'YOU: "Roll camera, Director — I did not come this far just to read lines. I came to carve my name in 24-karat gold!"',
    directorCue:
        'Bring together everything you mastered: stillness, dynamic vocal rise, and fierce eye-line conviction.',
    emotionalTarget: 'Academy Immortality',
    improvCurveball:
        'GRAND FINALE CURVEBALL: Hold a triumphant, iconic freeze-frame gaze as the golden confetti falls!',
    mandatoryCurveball: true,
    passThreshold: 65.0,
    aListThreshold: 82.0,
    nextCoreEpisodeId: 's1_e32',
    boxOfficeRewardDollars: 10000000,
  ),

  // =========================================================================
  // 4 DISTINCT UNLOCKABLE SEASON 1 ENDINGS (`s1_e32`..`s1_e35`)
  // =========================================================================
  StoryEpisode(
    id: 's1_e32',
    episodeNumber: 32,
    actNumber: 5,
    actTitle: 'ACT V · SEASON 1 ENDING I',
    title: 'ENDING: 24K Oscar Titan',
    subtitle: 'THE GOLDEN ENVELOPE OPENS: Deliver your legendary Best Performance acceptance speech!',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'oscar_titan',
    cutsceneOverrideKey: '15_reward_oscar_titan',
    endingId: StoryEndingId.oscarTitan,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE VETERAN FILM CRITIC',
        speakerRole: 'ACADEMY PRESENTER',
        moodTag: 'TRIUMPH',
        line: 'And the Golden Statuette goes to... YOU! Unanimous standing ovation across the entire theater!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'LENS COMMANDER',
        moodTag: 'PROUD',
        line: 'You earned the Tier 5 24K Oscar Titan crown. Step up to the podium and claim eternity!',
      ),
    ],
    sceneTitle: 'The 24K Acceptance Speech',
    filmOrSeriesParody: 'The 99th Golden Statuettes',
    roleName: '24K Oscar Titan',
    scriptWithCues:
        '[RAISE IMAGINARY STATUETTE · BEAMING] Wait — do not play the wrap-up music yet, I waited my whole life for this microphone! [HEARTFELT ROAR] This gold belongs to every outsider who kept rehearsing in the mirror when nobody clapped — we made it to the top!',
    directorCue:
        'Pure joy, regal grace, and triumphant vocal resonance.',
    emotionalTarget: 'Legendary Triumph',
    improvCurveball:
        'FINALE ENCORE: Raise your imaginary golden trophy sky-high on the final word!',
    passThreshold: 50.0,
    aListThreshold: 85.0,
    boxOfficeRewardDollars: 15000000,
  ),
  StoryEpisode(
    id: 's1_e33',
    episodeNumber: 33,
    actNumber: 5,
    actTitle: 'ACT V · SEASON 1 ENDING II',
    title: 'ENDING: Indie Cult Legend',
    subtitle: 'ARTISTRY OVER EVERYTHING: You refused every compromise and reshaped modern cinema forever!',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'the_indie_auteur',
    cutsceneOverrideKey: '15_reward_oscar_titan',
    endingId: StoryEndingId.indieCultLegend,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'FESTIVAL ICON',
        moodTag: 'INSPIRED',
        line: 'You never sold out once. Film schools will study your close-ups for the next hundred years!',
      ),
    ],
    sceneTitle: 'Palme & Prestige Speech',
    filmOrSeriesParody: 'The Cinema Vanguard Awards',
    roleName: 'Indie Cult Legend',
    scriptWithCues:
        '[QUIET SMIRK · ARTFUL PRIDE] They told us small honest stories could never beat hundred-million-dollar noise. [FIERCE WARMTH] Tonight, truth won the trophy — keep making dangerous, unforgettable art!',
    directorCue:
        'Cool, soulful, and unmistakably authentic.',
    emotionalTarget: 'Artistic Victory',
    improvCurveball:
        'FINALE ENCORE: Frame the camera with director hands on the closing beat!',
    passThreshold: 50.0,
    aListThreshold: 85.0,
    boxOfficeRewardDollars: 11000000,
  ),
  StoryEpisode(
    id: 's1_e34',
    episodeNumber: 34,
    actNumber: 5,
    actTitle: 'ACT V · SEASON 1 ENDING III',
    title: 'ENDING: Notorious Tabloid Mogul',
    subtitle: 'EVERY HEADLINE IS YOURS: You turned scandal, roasts, and flashbulbs into a billion-dollar studio empire!',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'the_paparazzi',
    cutsceneOverrideKey: '15_reward_oscar_titan',
    endingId: StoryEndingId.tabloidMogul,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'HEAD OF PRESS',
        moodTag: 'AWESTRUCK',
        line: 'You did not just beat the tabloids — you bought the studio AND the magazine! Give your empire its victory toast!',
      ),
    ],
    sceneTitle: 'Toast of the Empire',
    filmOrSeriesParody: 'Mogul of Sunset',
    roleName: 'Notorious Tabloid Mogul',
    scriptWithCues:
        '[WICKED CHARM · DIAMOND CONFIDENCE] Go ahead and print whatever rumor you want tomorrow morning — just spell my studio name in twenty-four-karat letters! [WINK TO LENS] Hollywood tried to cancel me, so I bought the whole soundstage!',
    directorCue:
        'Electric swagger, bold grins, and effortless mogul charisma.',
    emotionalTarget: 'Notorious Swagger',
    improvCurveball:
        'FINALE ENCORE: Blow a triumphant kiss to the flashing paparazzi cameras!',
    passThreshold: 50.0,
    aListThreshold: 85.0,
    boxOfficeRewardDollars: 20000000,
  ),
  StoryEpisode(
    id: 's1_e35',
    episodeNumber: 35,
    actNumber: 5,
    actTitle: 'ACT V · SEASON 1 ENDING IV',
    title: 'ENDING: The Comeback Underdog',
    subtitle: 'FROM 3 AM INFOMERCIALS TO STANDING OVATION: You survived Failing-Forward detours to steal Hollywood\'s heart!',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'the_scene_stealer',
    cutsceneOverrideKey: '15_reward_oscar_titan',
    endingId: StoryEndingId.comebackUnderdog,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'DEVON MILES',
        speakerRole: 'CEREMONY HOST',
        moodTag: 'MOVED',
        line: 'From missing blender lids and zombie extras to the biggest comeback in Academy history! Take your victory lap!',
      ),
    ],
    sceneTitle: 'The Underdog Standing Ovation',
    filmOrSeriesParody: 'Greatest Comeback Live',
    roleName: 'Comeback Underdog Legend',
    scriptWithCues:
        '[HUMBLE LAUGH · FULL HEART] Everybody counted me out after the three-AM blender commercial — honestly, even my agent stopped answering! [SOARING JOY] Turns out failing forward just builds a stronger lead. Thank you for never turning off the camera!',
    directorCue:
        'Radiate unstoppable joy, humor, and triumphant underdog heart.',
    emotionalTarget: 'Heartfelt Comeback',
    improvCurveball:
        'FINALE ENCORE: Throw both fists up in a classic Hollywood underdog victory pose!',
    passThreshold: 50.0,
    aListThreshold: 85.0,
    boxOfficeRewardDollars: 14000000,
  ),
];

/// Fast O(1) lookup map and Act grouping helpers for all 35 episodes.
class StoryCatalog {
  StoryCatalog._();

  static const int totalEpisodesCount = 35;

  static final Map<String, StoryEpisode> _byId = <String, StoryEpisode>{
    for (final ep in kSeason1Episodes) ep.id: ep,
  };

  static StoryEpisode byId(String id) {
    return _byId[id] ?? kSeason1Episodes.first;
  }

  static List<StoryEpisode> episodesForAct(int actNumber) {
    return kSeason1Episodes
        .where((e) => e.actNumber == actNumber)
        .toList(growable: false);
  }

  static String titleForAct(int actNumber) {
    switch (actNumber) {
      case 1:
        return 'ACT I · COFFEE SHOP TO CASTING CALL';
      case 2:
        return 'ACT II · INDIE FESTIVAL BREAKOUT';
      case 3:
        return 'ACT III · PAPARAZZI PRESS GAUNTLET';
      case 4:
        return 'ACT IV · BLOCKBUSTER SOUNDSTAGE SHOWDOWN';
      case 5:
      default:
        return 'ACT V · 24K ACADEMY GRAND FINALE';
    }
  }

  static String subtitleForAct(int actNumber) {
    switch (actNumber) {
      case 1:
        return '100% FREE · Survive the callback & beat Preston Sterling III';
      case 2:
        return 'Midnight festival buzz & Gothic Boss Duet vs. Ravenna Graves';
      case 3:
        return 'Viral ambushes & Stone-Faced Press Gauntlet vs. Flashbulb Freddie';
      case 4:
        return '\$200M soundstage clash vs. Prima Donna Diva Valentina Lux';
      case 5:
      default:
        return 'Academy Night Grand Finale · 4 Unlockable Endings + 24K Rewards';
    }
  }
}
