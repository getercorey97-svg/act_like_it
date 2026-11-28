import 'story_models.dart';

/// Complete, handcrafted 35-Episode Branching Catalog for Single-Player Story Mode:
/// "HOLLYWOOD RISE — SEASON 1".
///
/// Exact structure (35 unique episode IDs `s1_e01`..`s1_e35`, zero duplicates):
/// - ACT I  (`s1_e01`..`s1_e07`): Rookie Grind — 3 Core + Boss Duet (Preston Sterling III), 2 Failing-Forward, 2 Career Choices (100% FREE)
/// - ACT II (`s1_e08`..`s1_e14`): Callback & Noir Backlot — 3 Core + Boss Duet (Ravenna Graves), 2 Failing-Forward, 2 Career Choices
/// - ACT III(`s1_e15`..`s1_e21`): Leading Star & Paparazzi Storm — 3 Core + Boss Duet (Flashbulb Freddie + Stone-Faced Hazard), 2 Failing-Forward, 2 Career Choices
/// - ACT IV (`s1_e22`..`s1_e28`): Box Office Royalty & Studio Politics — 3 Core + Boss Duet (Valentina Lux), 2 Failing-Forward, 2 Career Choices
/// - ACT V  (`s1_e29`..`s1_e35`): Immortal Legend & The 24K Academy Finale — 3 Core + Grand Finale Boss Duet (Valentina Lux) + 4 Distinct Unlockable Endings
///
/// Boss Duet Teleprompter Contract:
/// - `duetLeadA` = PLAYER (Gold `#F5DEB3`)
/// - `duetLeadB` = RIVAL AI CO-STAR (Cyan `#0CB6D4`)
///
/// 100% original copyright-safe iconic-cinema parodies featuring ACT LIKE IT's
/// original cast, [EMOTIONAL CUES] tuned for FACS & prosody telemetry, plot-linked
/// 15-Second Director's Curveballs, and post-shoot reaction beats.
const List<StoryEpisode> kSeason1Episodes = <StoryEpisode>[
  // =========================================================================
  // ACT I — ROOKIE GRIND (`s1_e01`..`s1_e07`) — 100% FREE DEMO ACT
  // =========================================================================
  StoryEpisode(
    id: 's1_e01',
    episodeNumber: 1,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: 'The Mirror Rehearsal',
    subtitle: 'Midnight lone-driver monologue in a fluorescent casting room',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_director',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'CASTING TABLE · ROOM 4B',
        moodTag: 'INTENSE',
        line:
            'Seven hundred actors walked through that door today. Seven hundred fake smiles and empty eyes. Show me a pulse before I call security.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'STUDIO HEIR & RIVAL',
        moodTag: 'SMUG',
        line:
            'Careful, rookie—my uncle owns the building, the parking garage, and the coffee machine you spilled on your resume. Try not to sweat on my carpet.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'CASTING TABLE · ROOM 4B',
        moodTag: 'COMMANDING',
        line:
            'Ignore him. Picture a flickering bathroom mirror at three in the morning—sleepless, cornered, ready to snap. Slate your fire. Action!',
      ),
    ],
    sceneTitle: 'Three AM Neon Mirror',
    filmOrSeriesParody: 'Midnight Cabby Parody · Gritty 70s Neo-Noir',
    roleName: 'THE NIGHT SHIFT INSOMNIAC',
    scriptWithCues:
        '[LEAN IN · WHISPER] Wait—hold up. You staring at me in this mirror? [EYEBROWS RAISE · DEADPAN] Because I checked the hallway, I checked the fire escape, and I am the only soul breathing in this concrete box. [CHUCKLE COLDLY] Yeah, keep smirking like I am invisible. Keep stepping over me on the sidewalk. [SNAP INTO RAGE · ROAR] Look closer! You are looking at the match that burns this whole neon jungle to the ground! [FREEZE · DEAD-EYED] Go ahead... blink first.',
    directorCue:
        'Start dead-quiet with locked eye contact, let a razor-thin smirk build mid-line, then erupt on "Look closer!" before freezing stone-cold.',
    emotionalTarget: 'Simmering Paranoia -> Explosive Defiance',
    improvCurveball:
        'CURVEBALL! A nervous casting assistant spills scalding latte across your shoes—stay 100% locked in character without breaking gaze!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e02',
    failingForwardEpisodeId: 's1_e04',
    boxOfficeRewardDollars: 150000,
    postShootWinLine:
        'The Auteur Director slowly lowers his clipboard. "Freeze the tape. Preston, cancel your uncle\'s lunch—we just found a real actor."',
    postShootPassLine:
        'The Auteur Director taps his pen twice. "Raw edges, real heat. You survived Room 4B. Come back for the table read."',
    postShootFailTaunt:
        'Preston Sterling III bursts out laughing. "Ouch! Even the mirror wanted to walk out. Enjoy the 3 AM infomercial circuit, rookie!"',
  ),

  StoryEpisode(
    id: 's1_e02',
    episodeNumber: 2,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: 'Table Read Ambush',
    subtitle: 'Preston swaps your pages with a ruthless wise-guy confrontation',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_nepo_baby',
    cutsceneOverrideKey: '08_rival_preston',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'CO-LEAD RIVAL',
        moodTag: 'SCHEMING',
        line:
            'Oh, did nobody tell you? We rewrote Act One five minutes ago. Hope you can cold-read a furious mob boss without crying into your oat milk.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'EXECUTIVE PRODUCER',
        moodTag: 'MENACING',
        line:
            'Every chair at this walnut table costs more than your car. If I laugh once during your read, you are out on Sunset Boulevard by noon.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'DIRECTOR',
        moodTag: 'SHARP',
        line:
            'Play the charm like velvet—then flip the knife on the table. Make everybody in this room terrified to chew their pasta. Roll sound!',
      ),
    ],
    sceneTitle: 'Do I Look Like a Clown?',
    filmOrSeriesParody: 'Backroom Supper Parody · Classic Crime Drama',
    roleName: 'TOMMY TWO-SUITS',
    scriptWithCues:
        '[WARM SMILE · CHARMING] Wait a second—hold the wine. You just called me hilarious? [DROP SMILE · STARE] No, no, tell the whole booth what is so funny about me. [LEAN FORWARD · SILKY WHISPER] Do I look like a birthday magician pulling rabbits out of my cuffs? Am I here to juggle breadsticks for your entertainment? [SLAM VOICE · FURIOUS] Stop laughing! Nobody breathes at this table until you explain the joke! [SUDDEN ICE-COLD GRIN] ...Relax. I am messing with you. Pass the pepper.',
    directorCue:
        'Master the whiplash transition: genuine laugh-track charm -> terrifying drop to dead silence -> violent volume spike -> chilling smirk.',
    emotionalTarget: 'Velvet Charm -> Hair-Trigger Menace',
    improvCurveball:
        'CURVEBALL! Preston loudly fakes a coughing fit right over your climax—stare straight through him and drop into a bone-chilling whisper!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e03',
    failingForwardEpisodeId: 's1_e05',
    boxOfficeRewardDollars: 240000,
    postShootWinLine:
        'Don Corleone Jr. sets down his espresso cup, visibly rattled. "Madonna mia... Preston, give the kid your chair."',
    postShootPassLine:
        'The table murmurs in respect. Preston clenches his jaw—his sabotage just earned you a Screen Test callback.',
    postShootFailTaunt:
        'Preston smirks and hands you a paper cup. "Cold-reads aren\'t for everybody. I hear a B-movie shark flick needs screaming extras!"',
  ),

  StoryEpisode(
    id: 's1_e03',
    episodeNumber: 3,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: 'Screen Test Showdown',
    subtitle: 'ACT I BOSS DUET vs. Preston Sterling III — Boiler-Room Ambition Clash',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_nepo_baby',
    bossCoStarId: 'the_nepo_baby',
    bossCoStarName: 'PRESTON STERLING III',
    cutsceneOverrideKey: '08_rival_preston',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'ACT I BOSS RIVAL',
        moodTag: 'ARROGANT',
        line:
            'Look at the split-screen monitors! My watch costs more than your whole apartment complex. One chemistry test, one survivor.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'SOUNDSTAGE A',
        moodTag: 'ELECTRIC',
        line:
            'Fifty-fifty frame! You are the hungry closer—Gold lines! Preston is the silver-spoon shark—Cyan lines! Whoever blinks loses the lead!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_nepo_baby',
        speakerName: 'PRESTON STERLING III',
        speakerRole: 'ACT I BOSS RIVAL',
        moodTag: 'TAUNTING',
        line:
            'Remember, coffee is for closers, sweetheart. And I already own the coffee plantation.',
      ),
    ],
    sceneTitle: 'Brass Keys & Broken Glass',
    filmOrSeriesParody: 'High-Stakes Sales Pit Parody · Cutthroat Hustle',
    roleName: 'THE HUNGRY CLOSER',
    scriptWithCues:
        '[LEAD A · GOLD · RAZOR SHARP] Put that gold pen down, silver spoon—you inherited the desk, I built the hunger! [LEAD B · CYAN] Cute speech, kid, but my signature signs your paycheck! [LEAD A · GOLD · EXPLOSIVE] Then sign my release, because I am taking the clients, the corner office, AND the headline! [LEAD B · CYAN] You would not last ten minutes in my penthouse! [LEAD A · GOLD · ICE-COLD WHISPER] Watch me turn your whole empire into my warm-up act.',
    duetLeadA:
        '[RAZOR SHARP] Put that gold pen down, silver spoon—you inherited the desk, I built the hunger! [EXPLOSIVE] Then sign my release, because I am taking the clients, the corner office, AND the headline! [ICE-COLD WHISPER] Watch me turn your whole empire into my warm-up act.',
    duetLeadB:
        '[SMUG SNEER] Cute speech, kid, but my family name signs your paycheck! [SHOUTING] You would not last ten minutes in my penthouse without security escorting you out!',
    directorCue:
        'Hit every Lead A Gold line with ferocious posture and rapid-fire diction. Do not let Preston\'s sneer steal a single frame of camera dominance.',
    emotionalTarget: 'Cutthroat Hunger -> Cold-Blooded Victory',
    improvCurveball:
        'CURVEBALL! The Director yells "SWAP ENERGY! Drop all anger—finish your final lines as a terrifyingly calm ice-cold mastermind while Preston panics!"',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e08',
    failingForwardEpisodeId: 's1_e04',
    boxOfficeRewardDollars: 450000,
    postShootWinLine:
        'Preston rips off his mic pack and storms off Stage A while the crew cheers. Your phone starts vibrating nonstop—two rival offers just landed!',
    postShootPassLine:
        'You held the split-screen toe-to-toe with Hollywood royalty. Word hits the trades before you even reach the parking lot.',
    postShootFailTaunt:
        'Preston pops a bottle of sparkling water over your head. "Nice try! Call me when you are done pitching kitchen blenders at 3 AM!"',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'CAREER CROSSROADS: PRESTIGE ART OR VIRAL CASH?',
      subheadline:
          'Your screen test leaked online! Sundance Sage wants you for an underground indie gem, while Electric Star wants you fronting a neon mega-commercial.',
      leftOption: StoryChoiceOption(
        id: 'act1_choice_indie',
        title: 'Sundance Sage\'s Basement Read',
        subtitle: 'Zero budget, black-and-white cinema credibility. +30 Indie Cred.',
        badgeLabel: 'INDIE PATH · EP 6',
        targetEpisodeId: 's1_e06',
        indieCredDelta: 30,
        rivalHeatDelta: 10,
        boxOfficeDeltaDollars: 100000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act1_choice_commercial',
        title: 'Viral Energy Drink Shoot',
        subtitle: 'Explosive \$350K payday & instant meme fame. +30 Tabloid Heat.',
        badgeLabel: 'COMMERCIAL · EP 7',
        targetEpisodeId: 's1_e07',
        tabloidHeatDelta: 30,
        rivalHeatDelta: 15,
        boxOfficeDeltaDollars: 350000,
      ),
    ),
  ),

  StoryEpisode(
    id: 's1_e04',
    episodeNumber: 4,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: '3 AM Infomercial Rescue',
    subtitle: 'FAILING-FORWARD DETOUR — Sell the Turbo-Slice 9000 like your soul depends on it',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_paparazzi',
    cutsceneOverrideKey: '13_comeback_infomercial',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'LATE-NIGHT CABLE PRODUCER',
        moodTag: 'MANIC',
        line:
            'Hey, rent is due Friday! Forget prestige drama—we are live on Channel 98 in ten seconds and the last pitchman fainted from hairspray fumes.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'PROP WRANGLER',
        moodTag: 'CHAOTIC',
        line:
            'Heads up—this Turbo-Slice 9000 cuts pineapples, tin cans, and possibly spacetime. Do not look directly at the spinning blade!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'LATE-NIGHT CABLE PRODUCER',
        moodTag: 'HYPED',
        line:
            'Smile like you just won the lottery! Give me stadium-level pitch energy and watch this clip go platinum by sunrise!',
      ),
    ],
    sceneTitle: 'Turbo-Slice 9000 Live!',
    filmOrSeriesParody: 'Late-Night Cable Pitch Parody · High-Voltage Comedy',
    roleName: 'THE 3 AM PITCH LEGEND',
    scriptWithCues:
        '[BLINDING SMILE · BOOM VOICE] Are you TIRED of sad, squishy tomatoes ruining your midnight sanity?! [GASP DRAMATICALLY] Stop crying over dull butter knives! Feast your eyes on the TURBO-SLICE NINE THOUSAND! [CHOPPING GESTURE · HYPER] It dices melons, it crushes ice, it slices straight through your ex\'s excuses in three seconds flat! [LEAN IN · CONSPIRATORIAL WHISPER] And if you dial in the next ninety seconds—not fifty bucks, not forty—it is yours for three easy payments of \$19.99! [ROAR] CALL NOW!',
    directorCue:
        'Big Duchenne smile, manic eyebrows, huge vocal highs and a sneaky whispered price drop before exploding on "CALL NOW!"',
    emotionalTarget: 'Unstoppable Infomercial Mania -> Viral Charm',
    improvCurveball:
        'CURVEBALL! The plastic blade snaps in half live on air—instantly pitch the broken stub as the "ultra-safe pocket travel edition"!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e02',
    boxOfficeRewardDollars: 180000,
    postShootWinLine:
        'Twelve million overnight views! A casting director clips your Turbo-Slice meltdown and puts you right back on the callback list!',
    postShootPassLine:
        'The phone lines melt down—and your rent is paid for six months. Hollywood loves an actor who can sell anything.',
    postShootFailTaunt:
        'Freddie sighs from the control booth. "Even the studio raccoon hung up. Shake it off and give me one more take!"',
  ),

  StoryEpisode(
    id: 's1_e05',
    episodeNumber: 5,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: 'B-Movie Shark-Storm Extra',
    subtitle: 'FAILING-FORWARD DETOUR — Scream at a green-screen tennis ball on a broomstick',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_stunt_double',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'B-MOVIE STUNT COORDINATOR',
        moodTag: 'ADRENALINE',
        line:
            'Welcome to Megalodon Hurricane Seven! Our entire CGI budget went to catering, so that neon tennis ball on a mop handle is a forty-foot sky-shark.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'VISITING SCOUT',
        moodTag: 'INTRIGUED',
        line:
            'Funny thing—great actors shine brightest in terrible movies. If you make me believe that broomstick has three rows of teeth, you earn your Screen Test back.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'B-MOVIE STUNT COORDINATOR',
        moodTag: 'SHOUTING',
        line:
            'Cue the leaf blower! Toss the fake rain! Sell the terror like cinema depends on it!',
      ),
    ],
    sceneTitle: 'Tornado of Teeth',
    filmOrSeriesParody: 'Cable Creature-Feature Parody · Disaster Camp',
    roleName: 'CAPTAIN CHUM-BAIT',
    scriptWithCues:
        '[SQUINT AT SKY · TREMBLING] Wait... why is the hurricane humming?! [EYES WIDE · PURE TERROR] Oh no—that is not hail! Those are GREAT WHITES RIDING A CATEGORY FIVE CYCLONE! [DUCK · SHOUTING OVER WIND] Grab the chainsaw and get off the pier! One just swallowed the lifeguard tower whole! [HEROIC JAW CLENCH · ROAR] You want a piece of Hollywood, you overgrown sushi roll?! COME AND GET IT!',
    directorCue:
        'Commit 1000% to the absurd terror! Wide terrified eyes, ducking head-tilt, and thunderous action-hero projection.',
    emotionalTarget: 'Campy Horror -> Ridiculous Action-Hero Bravery',
    improvCurveball:
        'CURVEBALL! The B-movie director shouts from offstage: "Plot twist—the sky-shark is right behind you AND it speaks fluent French!"',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e03',
    boxOfficeRewardDollars: 210000,
    postShootWinLine:
        'Cult-classic viral gold! Fans turn your broomstick battle cry into the #1 reaction meme of the week—straight back to the Screen Test!',
    postShootPassLine:
        'Blaze Mercer gives you a bruised fist bump. "Pure commitment. You earned another crack at Preston Sterling!"',
    postShootFailTaunt:
        'Blaze drops the mop handle. "Come on, the tennis ball out-acted you! Give it one more roar!"',
  ),

  StoryEpisode(
    id: 's1_e06',
    episodeNumber: 6,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: 'Sundance Sage\'s Basement Read',
    subtitle: 'INDIE BRANCH — Pretentious black-and-white existential cafe monologue',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_indie_auteur',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'UNDERGROUND AUTEUR',
        moodTag: 'BROODING',
        line:
            'Thank you for rejecting commercial filth. My script has zero explosions, zero plot, and forty-seven pages about an empty espresso cup.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'METHOD COACH',
        moodTag: 'CRYPTIC',
        line:
            'Do not act the loneliness. Become the lukewarm oat foam slowly collapsing into the void of capitalism.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'UNDERGROUND AUTEUR',
        moodTag: 'WHISPER',
        line:
            'Sixteen-millimeter film is rolling. Break my heart without moving your shoulders.',
      ),
    ],
    sceneTitle: 'Elegy for a Lukewarm Croissant',
    filmOrSeriesParody: 'Black-and-White Art-House Parody · Festival Minimalism',
    roleName: 'THE POET OF TABLE SEVEN',
    scriptWithCues:
        '[HEAVY SIGH · DISTANT GAZE] Look at the rain sliding down this cafe window. [SOFT WHISPER] Every drop thinks it is original... until it hits the gutter. [TURN SLOWLY TO LENS] You asked me why I never stir my coffee. Because the spoon is a lie, Marcus. [CRACKING VOICE · HEARTBREAK] We spin in circles pretending motion is meaning, while the pastry grows stale and the jazz stops playing. [DEAD SILENCE · TINY NOD] ...Check, please.',
    directorCue:
        'Hold an unbroken, haunted gaze. Keep your voice velvety and intimate, letting a sudden crack of grief ripple on "the spoon is a lie."',
    emotionalTarget: 'Poetic Melancholy -> Devastating Quiet Truth',
    improvCurveball:
        'CURVEBALL! Sundance Sage whispers from the shadows: "Deliver the final lines while tenderly mourning a dying potted cactus!"',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e08',
    failingForwardEpisodeId: 's1_e05',
    boxOfficeRewardDollars: 220000,
    postShootWinLine:
        'Sundance Sage wipes away a single tear beneath oversized glasses. "Magnificent! Park Peak Fest is already buzzing about your name!"',
    postShootPassLine:
        'Julian Vane slowly snaps his fingers in approval. Your Indie Cred skyrockets—Act II\'s Noir Backlot is calling.',
    postShootFailTaunt:
        'Sundance Sage groans dramatically. "Too commercial! I felt joy in your eyebrows! Let us go again!"',
  ),

  StoryEpisode(
    id: 's1_e07',
    episodeNumber: 7,
    actNumber: 1,
    actTitle: 'ACT I · ROOKIE GRIND',
    title: 'Viral Energy Drink Shoot',
    subtitle: 'COMMERCIAL BRANCH — Manic extreme-sports neon soda hype spot',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_scene_stealer',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'VIRAL BRAND ARCHITECT',
        moodTag: 'HYPER',
        line:
            'Forget dusty film festivals! HYPER-VOLT ZERO is paying three hundred fifty grand and putting your face on ten million billboards!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'BEHIND-THE-SCENES CAM',
        moodTag: 'CHAOTIC',
        line:
            'Quick disclaimer—the lab mixed neon lime with espresso concentrate, so it glows slightly in the dark. Do NOT spit it out on camera!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'VIRAL BRAND ARCHITECT',
        moodTag: 'ELECTRIC',
        line:
            'Bass drops in three, two, one—unleash maximum chaotic charisma!',
      ),
    ],
    sceneTitle: 'Hyper-Volt Zero Gravity',
    filmOrSeriesParody: 'Extreme Neon Soda Commercial Parody · Pop Chaos',
    roleName: 'THE LIGHTNING SPOKESPERSON',
    scriptWithCues:
        '[MEGA WATT SMILE · HIGH ENERGY] Sleep is for dial-up modems! [POP IMAGINARY CAN · GASP] Crack open HYPER-VOLT ZERO—zero sugar, zero gravity, ONE THOUSAND PERCENT LIGHTNING! [BIG SIP · EYES WIDEN] WHOA! I can hear colors! I can high-five a thunderstorm! [POINT STRAIGHT AT LENS · ROAR] Ditch the snooze button, grab the neon bolt, and OUTRUN YOUR OWN SHADOW! [WINK] Hyper-Volt—legally classified as a beverage!',
    directorCue:
        'Radiate unstoppable pop-star charisma, lightning-fast pacing, and a killer camera wink on the disclaimer tagline.',
    emotionalTarget: 'Blinding Hype -> Comedic Self-Awareness',
    improvCurveball:
        'CURVEBALL! The drink tastes like melted car batteries—keep your dazzling billion-dollar smile locked while fighting pure agony!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e08',
    failingForwardEpisodeId: 's1_e05',
    boxOfficeRewardDollars: 420000,
    postShootWinLine:
        'Your neon wink hits 60 million views in twelve hours! Major studios suddenly return your calls—welcome to Act II!',
    postShootPassLine:
        'The agency erupts in applause and wires the check. Your face is plastered on every bus in Los Angeles!',
    postShootFailTaunt:
        'Electric Star winces at the monitor. "Whoa, your left eye twitched like a malfunctioning toaster! Give me one cleaner take!"',
  ),

  // =========================================================================
  // ACT II — CALLBACK & NOIR BACKLOT (`s1_e08`..`s1_e14`)
  // =========================================================================
  StoryEpisode(
    id: 's1_e08',
    episodeNumber: 8,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'Rain-Soaked Noir Alibi',
    subtitle: 'Midnight detective interrogation under flickering backlot neon',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_director',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'BACKLOT STAGE 4',
        moodTag: 'NOIR',
        line:
            'Welcome to the real studio lot. Rain towers are cranked to maximum, neon is bleeding on wet asphalt, and executives are watching the live feed.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'CO-STAR DETECTIVE',
        moodTag: 'BROODING',
        line:
            'I stayed awake for forty hours eating cold sardines to prep for this precinct scene. Do not waste my exhaustion with shallow melodrama.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'BACKLOT STAGE 4',
        moodTag: 'INTENSE',
        line:
            'One overhead bulb. One shattered alibi. Make every word drip like midnight rain. Roll cameras!',
      ),
    ],
    sceneTitle: 'Rain on the Precinct Glass',
    filmOrSeriesParody: 'Cyber-Noir Interrogation Parody · Gritty Mystery',
    roleName: 'THE SHADOW INFORMANT',
    scriptWithCues:
        '[HEAD TILTED · LOW RASPY WHISPER] Turn off that tape recorder, detective. This city eats confessions for breakfast. [LEAN INTO LIGHT] You think I hid the diamond ledger on Pier Nine? [BARK A HOLLOW LAUGH] I watched your own captain toss the briefcase into the bay while the foghorn cried. [EYES LOCKED · GRAVELY INTENSE] You want the truth? Fine—lock the door, draw the blinds, and pray nobody followed you up those wet stairs. [WHISPER] Because they already know my face.',
    directorCue:
        'Use smoky vocal restraint and intense brow tension—let the paranoia tighten like a vice until the chilling final whisper.',
    emotionalTarget: 'Smoky Cynicism -> Haunted Paranoia',
    improvCurveball:
        'CURVEBALL! Mid-sentence you suddenly realize the detective across the desk is your long-lost twin sibling—react in shocked recognition!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e09',
    failingForwardEpisodeId: 's1_e11',
    boxOfficeRewardDollars: 480000,
    postShootWinLine:
        'Julian Vane actually drops character to applaud. "Chills. Absolute chills. You owned the shadows out there."',
    postShootPassLine:
        'The Auteur Director nods from behind the rain monitor. "Moody, sharp, printable. Move to Stage 6 for the midnight shoot."',
    postShootFailTaunt:
        'Julian Vane shakes his head. "Too bright, too clean! Back to daytime soap opera land unless you turn it around!"',
  ),

  StoryEpisode(
    id: 's1_e09',
    episodeNumber: 9,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'Midnight Slasher Final Girl',
    subtitle: 'Suspenseful phone-call ambush on Ravenna Graves\' horror set',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_scream_queen',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'HORROR QUEEN & RIVAL',
        moodTag: 'EERIE',
        line:
            'Careful stepping onto my horror franchise, darling. I have survived seven sequels, three reboots, and a haunted trampoline.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'DIRECTOR',
        moodTag: 'TENSE',
        line:
            'The studio wants a fresh breakout survivor to share billing with Ravenna. Give me fragile, breathless dread—then snap into lethal survivor grit!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'HORROR QUEEN & RIVAL',
        moodTag: 'SMIRKING',
        line:
            'Let us see if your lungs hold up when the phone rings from inside the house.',
      ),
    ],
    sceneTitle: 'The Call From Upstairs',
    filmOrSeriesParody: 'Midnight Phone-Call Slasher Parody · Classic Suspense',
    roleName: 'THE FINAL SURVIVOR',
    scriptWithCues:
        '[BREATHLESS WHISPER · EYES DARTING] Hello? Stop breathing on the line—who is this?! [SHARP GASP · FREEZE] Wait... how do you know I just locked the patio deadbolt? [VOICE TREMBLING · BACKING UP] No, you are bluffing! The caller ID says... it says the upstairs hallway! [PAUSE · JAW HARDENS · FIERCE SNARL] You picked the wrong house and the wrong midnight, creep! I grabbed the fireplace poker—come down those stairs and see who screams first!',
    directorCue:
        'Show authentic wide-eyed dread and rapid breathing in the first half, then flip completely into fearless battle-ready defiance!',
    emotionalTarget: 'Breathless Terror -> Fierce Survivor Grit',
    improvCurveball:
        'CURVEBALL! The masked caller\'s voice turns out to be your overbearing HOA president complaining about your porch pumpkins—keep the slasher intensity!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e10',
    failingForwardEpisodeId: 's1_e12',
    boxOfficeRewardDollars: 520000,
    postShootWinLine:
        'Ravenna Graves narrows her eyes—impressed and threatened. "Not bad, rookie. Meet me in the courtroom set tomorrow. Nobody upstages me twice."',
    postShootPassLine:
        'The sound mixer yells "Print it!" Your fear-to-fury pivot just unlocked Act II\'s Boss Duet.',
    postShootFailTaunt:
        'Ravenna yawns behind her script. "Sleepy terror! Try community theater villainy before stepping on my marquee!"',
  ),

  StoryEpisode(
    id: 's1_e10',
    episodeNumber: 10,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'The Courtroom Cross-Exam',
    subtitle: 'ACT II BOSS DUET vs. Ravenna Graves — High-Voltage Verdict Breakdown',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_scream_queen',
    bossCoStarId: 'the_scream_queen',
    bossCoStarName: 'RAVENNA GRAVES',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'ACT II BOSS RIVAL',
        moodTag: 'ICY',
        line:
            'The studio turned our thriller into a prestige courtroom showdown. I play the untouchable colonel on the stand. You play the prosecutor who thinks they can break me.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'SOUNDSTAGE 4',
        moodTag: 'ELECTRIC',
        line:
            'This is the scene that wins awards! Gold lines are yours—push her to the edge! Cyan lines are Ravenna—do not flinch when she roars back!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scream_queen',
        speakerName: 'RAVENNA GRAVES',
        speakerRole: 'ACT II BOSS RIVAL',
        moodTag: 'MENACING',
        line:
            'Swear me in, counselor. I am going to shred your closing argument live on camera.',
      ),
    ],
    sceneTitle: 'You Cannot Stomach the Verdict',
    filmOrSeriesParody: 'Military Courtroom Showdown Parody · High Drama',
    roleName: 'THE RELENTLESS PROSECUTOR',
    scriptWithCues:
        '[LEAD A · GOLD · LASER FOCUS] Stop hiding behind your medals, Commander! Did you sign the midnight blackout order?! [LEAD B · CYAN] You sit in velvet courtrooms judging the storm I kept from your front door! [LEAD A · GOLD · THUNDEROUS ROAR] I do not want speeches—I want the plain, unvarnished TRUTH! [LEAD B · CYAN] You could not stomach ten seconds of the truth! [LEAD A · GOLD · QUIET DEVASTATION] Then watch this jury choke on it—because the witness just walked through those doors.',
    duetLeadA:
        '[LASER FOCUS] Stop hiding behind your medals, Commander! Did you sign the midnight blackout order?! [THUNDEROUS ROAR] I do not want speeches—I want the plain, unvarnished TRUTH! [QUIET DEVASTATION] Then watch this jury choke on it—because your own witness just walked through those doors.',
    duetLeadB:
        '[SCORNFUL] You sit in velvet courtrooms judging the storm I kept off your front door! [ERUPTING] You could not stomach ten seconds of the truth—you NEED me on that wall!',
    directorCue:
        'Escalate from razor-calm cross-examination to a ceiling-shaking courtroom demand, then drop to an ice-cold mic-drop finale.',
    emotionalTarget: 'Relentless Interrogation -> Thunderous Climax',
    improvCurveball:
        'CURVEBALL! The Judge slams the gavel—switch instantaneously from thunderous prosecutor to a trembling, tearful confession of your own!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e15',
    failingForwardEpisodeId: 's1_e11',
    boxOfficeRewardDollars: 850000,
    postShootWinLine:
        'The entire crew rises to their feet! Ravenna Graves whispers, "Okay... you earned top billing." Two career-defining scripts hit your trailer!',
    postShootPassLine:
        'You cracked Ravenna\'s armor on the stand! Trade headlines already call you Hollywood\'s hottest breakout lead.',
    postShootFailTaunt:
        'Ravenna steps off the witness stand smiling coldly. "Case dismissed, counselor. Enjoy the daytime soap opera detour!"',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'BREAKOUT FORK: METHOD MASTERPIECE OR ACTION FRANCHISE?',
      subheadline:
          'You crushed the courtroom! Julian Vane invites you to an intense underground jazz-cellar indie, while Blaze Mercer offers a \$600K action blockbuster lead.',
      leftOption: StoryChoiceOption(
        id: 'act2_choice_noir',
        title: 'Noir Method Basement',
        subtitle: 'Single-take psychological brilliance for prestige critics. +30 Indie Cred.',
        badgeLabel: 'PRESTIGE · EP 13',
        targetEpisodeId: 's1_e13',
        indieCredDelta: 30,
        rivalHeatDelta: 15,
        boxOfficeDeltaDollars: 250000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act2_choice_stunt',
        title: 'Franchise Stunt Audition',
        subtitle: 'Explosive skyscraper blockbuster paydirt! +30 Tabloid Heat & +\$600K.',
        badgeLabel: 'BLOCKBUSTER · EP 14',
        targetEpisodeId: 's1_e14',
        tabloidHeatDelta: 30,
        rivalHeatDelta: 15,
        boxOfficeDeltaDollars: 600000,
      ),
    ),
  ),

  StoryEpisode(
    id: 's1_e11',
    episodeNumber: 11,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'Soap Opera Amnesia Twin',
    subtitle: 'FAILING-FORWARD DETOUR — Daytime melodrama gasps, velvet slaps & evil twins',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_showrunner',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'DAYTIME SHOWRUNNER',
        moodTag: 'DRAMATIC',
        line:
            'Our lead actor got trapped in an elevator during a juice cleanse! Put on this silk ascot—you are going live on "Passions of Palm Villa" in sixty seconds!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'SOAP CO-STAR',
        moodTag: 'TEASING',
        line:
            'Quick catch-up: you fell off a yacht, lost your memory, married your twin\'s billionaire yacht captain, and just discovered your evil mustache!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'DAYTIME SHOWRUNNER',
        moodTag: 'COMMANDING',
        line:
            'Give me three theatrical camera zooms and a gasp that shakes the chandelier!',
      ),
    ],
    sceneTitle: 'The Yacht of Betrayed Memories',
    filmOrSeriesParody: 'Daytime Soap Opera Parody · Melodrama Gold',
    roleName: 'RICARDO / EVIL RICARDO',
    scriptWithCues:
        '[GASP · CLUTCH CHEST] Wait—stop the wedding organ! [TURN SLOWLY TO LENS · WIDENED EYES] My memory... it is flooding back like a tidal wave of champagne! [POINT DRAMATICALLY] Victoria, I did NOT drown in Monaco! My evil twin Alfonso pushed me off the yacht to steal the olive oil fortune! [TEARFUL WHISPER] Wait... if I am Ricardo... [HORRIFIED DOUBLE-TAKE] THEN WHO IS WEARING MY SILK ROBE UPSTAIRS?!',
    directorCue:
        'Go 11/10 melodrama! Hold dramatic pauses for imaginary soap-opera organ stings and snap your head sharply on the final double-take.',
    emotionalTarget: 'Over-the-Top Shock -> Hilarious Soap Melodrama',
    improvCurveball:
        'CURVEBALL! Plot twist—you just realized you are ALSO your own estranged brain surgeon! Deliver the revelation with breathless passion!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e09',
    boxOfficeRewardDollars: 310000,
    postShootWinLine:
        'Daytime TV fans launch a trending hashtag demanding your return to primetime! Your callback is officially back on!',
    postShootPassLine:
        'Sloane Vance wipes a tear of pure camp joy. "Magnificent gasping! You are ready to jump back onto the main lot."',
    postShootFailTaunt:
        'Sloane waves her clipboard. "Bigger gasp! Act like your yacht just exploded in slow motion—take two!"',
  ),

  StoryEpisode(
    id: 's1_e12',
    episodeNumber: 12,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'Community Theater Villain',
    subtitle: 'FAILING-FORWARD DETOUR — Velvet cape & cardboard castle fury',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_method_actor',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'STAGE MENTOR',
        moodTag: 'THEATRICAL',
        line:
            'Every titan of cinema humbles themselves on creaky wooden boards. Tonight: Burbank Civic Auditorium, twelve audience members, and one dripping ceiling tile.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'FRONT ROW VISITOR',
        moodTag: 'SNOBBISH',
        line:
            'My car broke down outside, so I wandered in. Impress me in thirty seconds or I shall review your posture unfavorably.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'STAGE MENTOR',
        moodTag: 'FIERCE',
        line:
            'Project to the back balcony like the fate of the kingdom rests on your cape!',
      ),
    ],
    sceneTitle: 'Crown of Cardboard & Thunder',
    filmOrSeriesParody: 'Classical Stage Tragedy Parody · High Theatrics',
    roleName: 'LORD MALVOLIO THE USURPER',
    scriptWithCues:
        '[SWEEP IMAGINARY CAPE · BOOMING VOICE] Silence, ye trembling merchants of the valley! [PROWL FORWARD · SILKY SCORN] You thought a rusty padlock and a winter storm could bar me from my velvet throne? [BROW FURROWED · TRAGIC] I built these walls with sleepless nights while your princes danced on golden floors! [RISE TO FULL HEIGHT · THUNDEROUS] Now hear the bell toll! Tonight, the crown falls—and the shadow takes the stage! [EVIL CHUCKLE]',
    directorCue:
        'Use huge classical vocal projection, rich cadence, and towering regal posture—turn a tiny stage into an epic colosseum.',
    emotionalTarget: 'Regal Wrath -> Commanding Stage Presence',
    improvCurveball:
        'CURVEBALL! The cardboard castle backdrop collapses directly onto your velvet cape—weave the disaster into majestic royal fury!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e10',
    boxOfficeRewardDollars: 340000,
    postShootWinLine:
        'The Film Critic drops his monocle and writes a glowing five-star column! Ravenna Graves personally demands your courtroom rematch!',
    postShootPassLine:
        'All twelve spectators give a thunderous ovation. Your projection is razor-sharp for the Act II Boss Duet!',
    postShootFailTaunt:
        'The Film Critic scribbles "mumbled." Julian Vane points back to center stage: "Fill the balcony, actor!"',
  ),

  StoryEpisode(
    id: 's1_e13',
    episodeNumber: 13,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'Noir Method Basement',
    subtitle: 'INDIE BRANCH — Haunted jazz-cellar psychological confession',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_method_actor',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'DIRECTOR & CO-STAR',
        moodTag: 'HYPNOTIC',
        line:
            'One tungsten bulb. One unbroken camera push-in. No edits to hide behind—just pure psychological gravity.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'FESTIVAL PRODUCER',
        moodTag: 'AWE',
        line:
            'If you nail this single take, critics will whisper your name beside the legends before Act III even begins.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'DIRECTOR & CO-STAR',
        moodTag: 'STILL',
        line:
            'Breathe out the noise. Confess what you buried beneath the floorboards.',
      ),
    ],
    sceneTitle: 'Under the Vinyl Floorboards',
    filmOrSeriesParody: 'Psychological Method Thriller Parody · Single-Take',
    roleName: 'THE SLEEPLESS PIANIST',
    scriptWithCues:
        '[DEAD STILL · MEASURED WHISPER] Everybody hears the saxophone upstairs, right? Good. Then nobody hears the clock ticking under my boots. [EYES WIDEN SLIGHTLY] Do not look at my hands—they only shake when I tell the truth. [VOICE DROPS TO ICE] I did not lose the melody, Clara. I locked it in a velvet case and threw the key into the river because perfection was eating me alive. [SLOW HAUNTING SMILE] ...Still want an encore?',
    directorCue:
        'Minimal movement, maximum micro-expression precision. Let the camera read every subtle shift in your eyes and breath.',
    emotionalTarget: 'Eerie Stillness -> Chilling Obsession',
    improvCurveball:
        'CURVEBALL! Hold absolute eye-lock—deliver the final ten seconds without blinking once while staring straight through the lens!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e15',
    failingForwardEpisodeId: 's1_e12',
    boxOfficeRewardDollars: 460000,
    postShootWinLine:
        'Festival juries go wild! Overnight you become the hottest A-list prestige sensation—and the paparazzi swarm outside your gate!',
    postShootPassLine:
        'Sundance Sage applauds softly. Your artistic reputation is bulletproof heading into Act III\'s Red Carpet storm.',
    postShootFailTaunt:
        'Julian Vane taps the lens. "You blinked right before the ghost walked in! Center yourself and roll again."',
  ),

  StoryEpisode(
    id: 's1_e14',
    episodeNumber: 14,
    actNumber: 2,
    actTitle: 'ACT II · CALLBACK & NOIR BACKLOT',
    title: 'Franchise Stunt Audition',
    subtitle: 'COMMERCIAL BRANCH — Skyscraper air-vent action-hero rescue',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_stunt_double',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'ACTION UNIT DIRECTOR',
        moodTag: 'HYPED',
        line:
            'Forty stories up! Air-vent crawl! Three pyrotechnic explosions! Show the studio you can carry a summer tentpole franchise on your shoulders!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'STUDIO VP',
        moodTag: 'SHARP',
        line:
            'Merchandise, lunchboxes, global premiere—all riding on thirty seconds of cool-under-fire swagger. Do not flinch when the sparks fly!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'ACTION UNIT DIRECTOR',
        moodTag: 'ROARING',
        line:
            'Radio crackle on! Give me gritty action-hero perfection!',
      ),
    ],
    sceneTitle: 'Christmas in Tower Forty',
    filmOrSeriesParody: 'Skyscraper Action-Hero Parody · Blockbuster Thrills',
    roleName: 'OFFICER JACK RECOIL',
    scriptWithCues:
        '[CROUCHED · TIGHT RADIO WHISPER] Come out to the coast, they said. Grab a sunny vacation, they said. [GRUNT · GRIT TEETH] Now I am barefoot in an air duct while thirty mercenaries redecorate the penthouse! [SMIRK · CONFIDENT] Copy that, Dispatch—tell the villain with the fancy briefcase his vault timer just hit zero. [LEAN IN · ACTION ONE-LINER] Hey, buddy... hope you validated your helicopter parking, because checkout time is RIGHT NOW! [EXPLOSIVE GRIN]',
    directorCue:
        'Blend exhausted sarcasm with effortless action-star swagger—nail the punchy timing on the final checkout one-liner!',
    emotionalTarget: 'Gritty Sarcasm -> Legendary Action Swagger',
    improvCurveball:
        'CURVEBALL! A giant fireball erupts behind you—deliver your final badass one-liner in icy, unbothered slow-motion without flinching!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e15',
    failingForwardEpisodeId: 's1_e12',
    boxOfficeRewardDollars: 780000,
    postShootWinLine:
        'Sloane Vance signs the blockbuster deal on the spot! Overnight your face is on every movie theater lobby—welcome to Act III!',
    postShootPassLine:
        'Blaze Mercer yells "Print that trailer!" Pack your tuxedo—the Red Carpet ambush awaits in Act III.',
    postShootFailTaunt:
        'Blaze lowers his megaphone. "You flinched at the imaginary fireball! Lock that action jaw and roll again!"',
  ),

  // =========================================================================
  // ACT III — LEADING STAR & PAPARAZZI STORM (`s1_e15`..`s1_e21`)
  // =========================================================================
  StoryEpisode(
    id: 's1_e15',
    episodeNumber: 15,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'Red Carpet Ambush',
    subtitle: 'Blinding flashbulbs & icy A-list poise under tabloid fire',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_paparazzi',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'TABLOID KINGPIN',
        moodTag: 'CHAOTIC',
        line:
            'Look who finally made the velvet rope! Three hundred lenses, zero privacy—one clumsy quote tonight and my front page eats your whole career!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'PR STRATEGIST',
        moodTag: 'SHARP',
        line:
            'Chin up, velvet smile! Do not get defensive—flip his gotcha trap into the coolest red-carpet soundbite of the year!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'TABLOID KINGPIN',
        moodTag: 'SMIRKING',
        line:
            'Smile for the strobe lights, superstar! Tell America why Preston says you are a one-hit fluke!',
      ),
    ],
    sceneTitle: 'Velvet Rope Clapback',
    filmOrSeriesParody: 'Hollywood Premiere Ambush Parody · Celebrity Satire',
    roleName: 'THE A-LIST HEADLINER',
    scriptWithCues:
        '[DAZZLING SMILE · CHIN HIGH] Oh, Freddie, darling—watch the flash, you are blinding your own dignity. [CHUCKLE SMOOTHLY] A "one-hit fluke"? Honey, check the weekend box office before your mic battery dies. [STEP CLOSER · SILKY RAZOR] Tell Preston I loved his last movie—especially the part where the credits rolled and everyone cheered. [WINK TO CAMERAS · ROYAL WAVE] Now excuse me, the velvet rope opens for headliners, not hallway gossip. Goodnight, Los Angeles!',
    directorCue:
        'Radiate effortless A-list elegance—warm smile on the surface, surgical comedic venom underneath, zero loss of cool.',
    emotionalTarget: 'Glamorous Poise -> Razor-Sharp Clapback',
    improvCurveball:
        'CURVEBALL! A clumsy waiter splashes champagne down your designer tuxedo—play it off immediately as an intentional avant-garde fashion choice!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e16',
    failingForwardEpisodeId: 's1_e18',
    boxOfficeRewardDollars: 750000,
    postShootWinLine:
        'The red carpet crowd roars! Your clip hits #1 worldwide, and Emcee Sterling books you as tonight\'s headline late-night guest!',
    postShootPassLine:
        'Flashbulb Freddie stammers into his dead mic. You glide straight past the velvet rope onto the late-night circuit.',
    postShootFailTaunt:
        'Freddie snaps ten unflattering photos. "Headline locked: ROOKIE MELTDOWN! Better film a hoodie apology video fast!"',
  ),

  StoryEpisode(
    id: 's1_e16',
    episodeNumber: 16,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'Late-Night Sofa Grilling',
    subtitle: 'Emcee Sterling pulls out a leaked voice note on live national TV',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_late_night_host',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: 'LATE-NIGHT KING',
        moodTag: 'MISCHIEVOUS',
        line:
            'Welcome to Midnight Live! Eight million viewers at home, a jazz band behind us, and—whoops!—a spicy leaked audio clip Valentina just sent my producer!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'BACKSTAGE SABOTEUR',
        moodTag: 'ICY',
        line:
            'Let us see how charming the newbie looks when the studio audience hears them criticizing the studio executives live on air.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: 'LATE-NIGHT KING',
        moodTag: 'LIVE',
        line:
            'Red tally light is on! Care to explain yourself to America?!',
      ),
    ],
    sceneTitle: 'Live From Studio 8H-ish',
    filmOrSeriesParody: 'Live Talk-Show Ambush Parody · Sharp Satire',
    roleName: 'THE HOT-SEAT SUPERSTAR',
    scriptWithCues:
        '[LEAN BACK · EASY LAUGH] Oh, Emcee, you brought receipts? Play it louder—my voice sounded phenomenal on that mic! [LEAN IN · CONSPIRATORIAL GRIN] Yeah, I said Hollywood plays it too safe! Look around, America—are we tired of seventeen sequels about talking staplers?! [WAIT FOR CHEER · PASSIONATE] I did not fight my way out of a basement audition room to smile politely and read stale lines! [MIC-DROP WINK] If loving real cinema is a scandal—book me for Friday, too!',
    directorCue:
        'Own the sofa like a seasoned legend! Turn awkward tension into roaring crowd-pleasing charisma with crisp punchline timing.',
    emotionalTarget: 'Playful Charm -> Crowd-Roaring Mic Drop',
    improvCurveball:
        'CURVEBALL! Half the studio audience starts booing on cue—win the entire room back with one bold, self-deprecating comedic pivot!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e17',
    failingForwardEpisodeId: 's1_e19',
    boxOfficeRewardDollars: 880000,
    postShootWinLine:
        'The studio band erupts in brass fanfare! Emcee Sterling wipes tears of laughter—"Next stop, Flashbulb Freddie\'s live Press Gauntlet!"',
    postShootPassLine:
        'You turned a live TV ambush into standing applause! Valentina Lux slams her dressing room door backstage.',
    postShootFailTaunt:
        'Crickets echo across Studio B. Emcee winces: "Oof—looks like a Fan Expo folding-table comeback is in your future!"',
  ),

  StoryEpisode(
    id: 's1_e17',
    episodeNumber: 17,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'The Viral Press Gauntlet',
    subtitle: 'ACT III BOSS DUET + STONE-FACED HAZARD vs. Flashbulb Freddie',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_paparazzi',
    bossCoStarId: 'the_paparazzi',
    bossCoStarName: 'FLASHBULB FREDDIE',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'ACT III BOSS RIVAL',
        moodTag: 'CHAOTIC',
        line:
            'Welcome to the International Press Junket! Forty reporters, one hot mic, and I brought the most absurd tabloid rumors ever printed!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'MEDIA COACH',
        moodTag: 'WARNING',
        line:
            'STONE-FACED HAZARD ARMED! Our facial telemetry is tracking every smirk! If you crack up or laugh during Freddie\'s nonsense, you break character!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'ACT III BOSS RIVAL',
        moodTag: 'TROLLING',
        line:
            'Gold lines are yours, deadpan hero! Try keeping a straight face while I ask about your secret moon-cheese empire!',
      ),
    ],
    sceneTitle: 'No Comment From the Podium',
    filmOrSeriesParody: 'Deadpan Press Conference Duel Parody · Stone-Faced',
    roleName: 'THE UNFLAPPABLE ICON',
    scriptWithCues:
        '[LEAD A · GOLD · STONE-FACED GRAVITY] Thank you for that deeply researched question, Frederick. My legal team and I treat rumors with solemn silence. [LEAD B · CYAN] Sources say you trained a choir of pigeons to boo your rivals! [LEAD A · GOLD · ZERO SMILE · PRESIDENTIAL] I neither confirm nor deny avian choreography. Next question. [LEAD B · CYAN] What about the solid-gold jet ski in your bathtub?! [LEAD A · GOLD · ICE-COLD DEADPAN] That jet ski is an emotional support vessel, and this press conference is adjourned.',
    duetLeadA:
        '[STONE-FACED GRAVITY] Thank you for that deeply researched question, Frederick. My legal team and I treat rumors with solemn silence. [ZERO SMILE · PRESIDENTIAL] I neither confirm nor deny avian choreography. Next question. [ICE-COLD DEADPAN] That jet ski is an emotional support vessel, and this press conference is adjourned.',
    duetLeadB:
        '[MANIC SHOUTING] Exclusive scoop! Sources confirm you trained a choir of thirty pigeons to boo Preston! [TAUNTING] And explain the solid-gold jet ski parked inside your jacuzzi!',
    directorCue:
        'STONE-FACED PROTOCOL: Keep mouth corners flat and eyes locked with 100% presidential seriousness—zero giggling, zero smirking!',
    emotionalTarget: 'Absolute Stone-Faced Gravity -> Deadpan Mastery',
    improvCurveball:
        'CURVEBALL! Freddie shouts an absurd rumor that you legally adopted 14 raccoons as your acting coaches—defend their credentials with 100% straight-faced dignity!',
    mandatoryCurveball: true,
    stoneFacedHazard: true,
    nextCoreEpisodeId: 's1_e22',
    failingForwardEpisodeId: 's1_e18',
    boxOfficeRewardDollars: 1250000,
    postShootWinLine:
        'Not a single muscle twitched! The press room bows to your legendary composure—two colossal Act III paths open before you!',
    postShootPassLine:
        'Freddie runs out of absurd headlines before you crack a smile. You just graduated to full A-List media royalty!',
    postShootFailTaunt:
        'Freddie zooms in on your smirk! "GOTCHA! They broke on live TV! Time for a viral hoodie apology video!"',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'STAR POWER FORK: FESTIVAL MANIFESTO OR VIRAL FEUD?',
      subheadline:
          'You conquered the press! The Film Critic invites you to deliver an iconic festival defense of cinema, while Electric Star wants a viral livestream clapback.',
      leftOption: StoryChoiceOption(
        id: 'act3_choice_festival',
        title: 'Film Festival Q&A Manifesto',
        subtitle: 'Stand up to snobbery and win prestige juries! +30 Indie Cred.',
        badgeLabel: 'AUTEUR · EP 20',
        targetEpisodeId: 's1_e20',
        indieCredDelta: 30,
        rivalHeatDelta: 15,
        boxOfficeDeltaDollars: 400000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act3_choice_feud',
        title: 'Tabloid Feud Diss Stream',
        subtitle: '40M overnight views & massive hype! +35 Tabloid Heat & +\$1.2M.',
        badgeLabel: 'VIRAL · EP 21',
        targetEpisodeId: 's1_e21',
        tabloidHeatDelta: 35,
        rivalHeatDelta: 25,
        boxOfficeDeltaDollars: 1200000,
      ),
    ),
  ),

  StoryEpisode(
    id: 's1_e18',
    episodeNumber: 18,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'Crypto-Scam Apology Video',
    subtitle: 'FAILING-FORWARD DETOUR — Oversized hoodie, heavy sigh & dramatic couch apology',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_paparazzi',
    cutsceneOverrideKey: '13_comeback_infomercial',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'CRISIS PR CONSULTANT',
        moodTag: 'SCHEMING',
        line:
            'Bad news: somebody deepfaked you endorsing "BananaCoin." Good news: nothing revives a Hollywood career faster than an iconic beige-hoodie couch apology!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'VIRAL DIRECTOR',
        moodTag: 'LAUGHING',
        line:
            'Remember the sacred formula: lean forward to turn the camera on, let out a three-second sigh, pet an imaginary dog, and blame your "growth journey."',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'CRISIS PR CONSULTANT',
        moodTag: 'LIVE',
        line:
            'Ring light on! Make the internet forgive you in thirty seconds flat!',
      ),
    ],
    sceneTitle: 'I Never Wanted to Film This...',
    filmOrSeriesParody: 'Influencer Apology Video Parody · Viral Satire',
    roleName: 'THE HUMBLED STAR',
    scriptWithCues:
        '[ADJUST LENS · MASSIVE SIGH] Hey guys... I really did not want to make this video today. [SAD PUPPY EYES] A lot of you saw the headlines about BananaCoin, and I am listening, I am learning, and I am sitting on this floor in a grey hoodie to prove it. [VOICE CRACKS COMICALLY] Did I know digital bananas were not backed by real fruit? No! [SUDDEN FIERCE PIVOT] Wait—why am I apologizing for a deepfake?! My lawyers are awake, my movie drops Friday, and subscribe for Part Two!',
    directorCue:
        'Start hilariously solemn with theatrical sighing and sad brows, then flip sharply into unstoppable boss energy on the final pivot!',
    emotionalTarget: 'Satirical Remorse -> Hilarious Boss Recovery',
    improvCurveball:
        'CURVEBALL! Your pet parrot squawks "SCAMMER!" from off-camera—keep total composure and explain away the bird live!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e16',
    boxOfficeRewardDollars: 490000,
    postShootWinLine:
        'The internet crowns it the funniest crisis-PR masterclass of the decade! Late-night producers rush to re-book your sofa slot!',
    postShootPassLine:
        'Your apology parody trends #1 above the original rumor. Crisis officially flipped into pure gold!',
    postShootFailTaunt:
        'Electric Star shakes her head. "Needs a deeper sigh at the start—give me Oscar-worthy couch remorse!"',
  ),

  StoryEpisode(
    id: 's1_e19',
    episodeNumber: 19,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'Fan Expo Autograph Booth',
    subtitle: 'FAILING-FORWARD DETOUR — Rally three die-hard superfans into a roaring legion',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_stunt_double',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'CONVENTION BUDDY',
        moodTag: 'WARM',
        line:
            'Booth 412, right next to the pretzel stand and a guy in cardboard armor. Three superfans lined up—and zero studio cameras. Show them who you really are.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'UNDERCOVER OBSERVER',
        moodTag: 'CURIOUS',
        line:
            'True legends do not need red carpets to command a room. Let us see if you can turn three tired cosplayers into a roaring colosseum.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'CONVENTION BUDDY',
        moodTag: 'HYPED',
        line:
            'Grab the Sharpie, step on the folding chair, and give them a speech they will tell their grandkids about!',
      ),
    ],
    sceneTitle: 'Warriors of Booth 412',
    filmOrSeriesParody: 'Convention Hall Rally Parody · Heartfelt Epic',
    roleName: 'THE PEOPLE\'S CHAMPION',
    scriptWithCues:
        '[STAND TALL · WARM GRIN] Put down the foam swords for one second, legends! [VOICE RISING · EPIC] They stuck our booth next to the nacho cheese—and you STILL showed up in full velvet armor! [HEARTFELT · PASSIONATE] The studios think numbers make a movie. Wrong! YOU make a movie! Every midnight premiere, every handmade cape, every quote you shouted at the ceiling! [ROAR WITH PRIDE] Today we are three! Tomorrow the whole auditorium hears us! WHO IS WITH ME?!',
    directorCue:
        'Start warm and intimate, then swell into full stadium-gladiator inspiration—real passion that wins every heart in the hall.',
    emotionalTarget: 'Humble Gratitude -> Thunderous Crowd Rally',
    improvCurveball:
        'CURVEBALL! A superfan begs you to recite your worst-ever B-movie flop line—deliver it like timeless high tragedy!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e17',
    boxOfficeRewardDollars: 540000,
    postShootWinLine:
        'Three hundred fans swarm Booth 412 chanting your name! The viral fan video vaults you straight into Flashbulb Freddie\'s Press Gauntlet!',
    postShootPassLine:
        'The Film Critic quietly pockets his notebook with a rare smile. Your fanbase just became an unstoppable shield.',
    postShootFailTaunt:
        'Blaze hands you a fresh pretzel. "Come on, wake up the pretzel line! Rally them like a true headliner!"',
  ),

  StoryEpisode(
    id: 's1_e20',
    episodeNumber: 20,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'Film Festival Q&A Manifesto',
    subtitle: 'INDIE BRANCH — Fiery cinema-purist defense against a snob critic',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_critic',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'FESTIVAL PANELIST',
        moodTag: 'ARROGANT',
        line:
            'Honestly, is cinema even alive anymore? Or are today\'s young actors merely algorithmic influencers chasing shiny explosions?',
      ),
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'PANEL MODERATOR',
        moodTag: 'ELECTRIC',
        line:
            'The whole festival auditorium is holding its breath. Take the microphone and defend the craft of acting!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'FESTIVAL PANELIST',
        moodTag: 'CHALLENGING',
        line:
            'Go on, then. Prove to this velvet balcony that art still bleeds.',
      ),
    ],
    sceneTitle: 'Cinema Is Not Dead',
    filmOrSeriesParody: 'Broadcast Manifesto Parody · Fiery Prestige Speech',
    roleName: 'THE VOICE OF THE CRAFT',
    scriptWithCues:
        '[CALM · STEADY VOICE] You sit in the front row calling cinema dead because you stopped feeling anything ten years ago. [LEAN FORWARD · FIRE RISING] Look at the dark room behind you! Three hundred strangers sharing one breath, one tear, one heartbeat! [VOICE BOOMING · PASSIONATE] Real acting is not an algorithm—it is walking onto a lit floor with zero armor and daring the world to see your soul! [QUIET MIC-DROP] Cinema is not dying, sir. You just forgot to stay awake for it.',
    directorCue:
        'Build like a symphony—measured intellectual sting -> roaring heartfelt defense of art -> devastatingly quiet final truth.',
    emotionalTarget: 'Righteous Fire -> Unforgettable Manifesto',
    improvCurveball:
        'CURVEBALL! Your handheld microphone suddenly dies mid-speech—project pure theatrical thunder straight to the back balcony!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e22',
    failingForwardEpisodeId: 's1_e19',
    boxOfficeRewardDollars: 780000,
    postShootWinLine:
        'A five-minute standing ovation! Even The Film Critic removes his monocle in salute—studio moguls summon you to the Act IV Penthouse!',
    postShootPassLine:
        'Sundance Sage beams from the stage. Your prestige credibility is untouchable as Act IV\'s studio politics begin.',
    postShootFailTaunt:
        'The Film Critic clears his throat. "A bit timid! Shake the velvet chandelier and make me believe!"',
  ),

  StoryEpisode(
    id: 's1_e21',
    episodeNumber: 21,
    actNumber: 3,
    actTitle: 'ACT III · LEADING STAR & PAPARAZZI STORM',
    title: 'Tabloid Feud Diss Stream',
    subtitle: 'COMMERCIAL BRANCH — Slick livestream clapback turning gossip into 40M views',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_scene_stealer',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'LIVESTREAM PRODUCER',
        moodTag: 'HYPED',
        line:
            'Half a million live viewers already! Valentina Lux leaked a nasty blind item about you—so we are flipping the script and breaking the internet!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'CHAT MODERATOR',
        moodTag: 'CHAOTIC',
        line:
            'Chat is flying at ninety miles an hour! Give them pure charismatic swagger—no bitterness, all iconic quotient!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'LIVESTREAM PRODUCER',
        moodTag: 'LIVE',
        line:
            'You are live to the planet—drop the clapback heard round Hollywood!',
      ),
    ],
    sceneTitle: 'Forty Million Live Receipts',
    filmOrSeriesParody: 'Viral Livestream Clapback Parody · Pop Dynasty',
    roleName: 'THE TRENDING TITAN',
    scriptWithCues:
        '[SIP IMAGINARY ICED COFFEE · SMIRK] Oh, look—half a million people tuned in just to watch me drink iced oat milk? Love you guys! [LEAN IN · PLAYFUL EDGE] Quick shout-out to the "anonymous veteran diva" leaking fairy tales to the gossip blogs—sweetheart, your Wi-Fi router has your monogram on it! [SNAP FINGERS · ELECTRIC] While they are typing rumors in the dark, I am signing three-picture deals in broad daylight! [FLASH VICTORY GRIN] Keep my name trending—my merch store just restocked!',
    directorCue:
        'Breezy, lethal pop-icon confidence! Keep the smile razor-sharp, rhythm punchy, and eyebrows dancing with comedic dominance.',
    emotionalTarget: 'Effortless Cool -> Viral Dominance',
    improvCurveball:
        'CURVEBALL! Valentina Lux just joined your livestream chat with a verified badge—call her out directly with a dazzling, fearless grin!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e22',
    failingForwardEpisodeId: 's1_e19',
    boxOfficeRewardDollars: 1350000,
    postShootWinLine:
        'Forty million overnight views! Don Corleone Jr. sees dollar signs and summons you straight to the Act IV Penthouse for a \$100M deal!',
    postShootPassLine:
        'Chat explodes in golden crown emojis! You own the algorithm—and now the studio bosses want a seat at your table.',
    postShootFailTaunt:
        'Electric Star taps the screen. "Chat wants more spice! Smile like you already won and run it back!"',
  ),

  // =========================================================================
  // ACT IV — BOX OFFICE ROYALTY & STUDIO POLITICS (`s1_e22`..`s1_e28`)
  // =========================================================================
  StoryEpisode(
    id: 's1_e22',
    episodeNumber: 22,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'The \$100M Contract Ultimatum',
    subtitle: 'Penthouse mogul sit-down — outmaneuver Don Corleone Jr. for final cut',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_mob_boss',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'APEX STUDIO CHAIRMAN',
        moodTag: 'POWERFUL',
        line:
            'Look out that forty-story glass, kid. Every billboard on the boulevard belongs to my boardroom. Sign my standard five-year contract and be grateful.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'TALENT STRATEGIST',
        moodTag: 'URGENT',
        line:
            'Do not touch that pen! He is offering pennies on the backend while betting \$100M on your face. Flip the table and demand final cut!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'APEX STUDIO CHAIRMAN',
        moodTag: 'MENACING',
        line:
            'You got thirty seconds to make me an offer I cannot refuse—otherwise Valentina gets your franchise tonight.',
      ),
    ],
    sceneTitle: 'Offer on the Mahogany Desk',
    filmOrSeriesParody: 'Boardroom Dynasty Mogul Parody · Ice-Cold Power',
    roleName: 'THE FRANCHISE KINGMAKER',
    scriptWithCues:
        '[SLIDE CONTRACT BACK · ICE-COLD CALM] Cute paperweight, Don. Keep the five-year leash for somebody still paying rent in Burbank. [LEAN ON DESK · SILKY POWER] Let us check the math: my trailer broke your server, my face sold out six continents, and your boardroom needs me more than I need your elevator pass. [VOICE DROPS · LETHAL PRECISION] Here is my counter-offer: ten percent of gross, my name above the title, and FINAL CUT on every frame. [DEAD-QUIET STARE] Sign by five—or watch me open my own studio across the street.',
    directorCue:
        'Channel pure billionaire boardroom stillness—low, unhurried cadence, rock-steady eye lock, zero shouting needed to dominate the room.',
    emotionalTarget: 'Calm Authority -> Ruthless Mogul Checkmate',
    improvCurveball:
        'CURVEBALL! Don Corleone Jr. silently slides a blank check across the mahogany desk—push it back and demand creative control instead!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e23',
    failingForwardEpisodeId: 's1_e25',
    boxOfficeRewardDollars: 1800000,
    postShootWinLine:
        'Don Corleone Jr. bursts into a roaring belly laugh and signs in gold ink! "Finally—somebody with a spine! Go claim your penthouse trailer!"',
    postShootPassLine:
        'Sloane Vance exhales in triumph. You got the backend points—now watch your back in Valentina\'s dressing room.',
    postShootFailTaunt:
        'Don Corleone Jr. closes the folder. "Too nervous for the 40th floor! Go chew scenery as a direct-to-streaming villain first!"',
  ),

  StoryEpisode(
    id: 's1_e23',
    episodeNumber: 23,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'Dressing Room Sabotage',
    subtitle: 'Catch Valentina Lux swapping your finale pages 90 seconds before curtain',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_diva',
    cutsceneOverrideKey: '09_rival_valentina',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'REIGNING STUDIO QUEEN',
        moodTag: 'GUILTY-COOL',
        line:
            'Oh, darling, do not look so dramatic. I was merely... tidying your dressing table. Those missing finale pages? Probably blew out the window.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'STAGE MANAGER',
        moodTag: 'PANICKED',
        line:
            'Ninety seconds to live broadcast! Valentina hid your script and locked the teleprompter! What are you going to do?!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'REIGNING STUDIO QUEEN',
        moodTag: 'VENOMOUS',
        line:
            'This town only has room for one crown, newbie. Let us see how fast you shatter under real spotlights.',
      ),
    ],
    sceneTitle: 'Ninety Seconds to Curtain',
    filmOrSeriesParody: 'Backstage Rivalry Thriller Parody · Velvet Venom',
    roleName: 'THE UNSHAKABLE CHALLENGER',
    scriptWithCues:
        '[SLOW CLAP · ICY COMPOSED] Keep the pages, Valentina. Frame them next to your trophy from nine years ago. [STEP INTO VANITY LIGHT · INTENSE] You really think paper makes a performance? I memorized every syllable, every breath, AND every trick you pulled to stay on top! [VOICE LOWERS · DANGEROUSLY WARM] Thank you for reminding me why nobody sits safe on a rented throne. [SMILE LIKE RAZOR SILK] Fix your lipstick, legend—the cameras are rolling, and tonight I am taking the whole marquee.',
    directorCue:
        'Controlled psychological warfare! Start with chilling elegance, let fierce pride flash in your eyes, and finish with a killer velvet smile.',
    emotionalTarget: 'Icy Poise -> Terrifying Graceful Dominance',
    improvCurveball:
        'CURVEBALL! The stage manager screams "30 SECONDS TO LIVE!"—deliver icy, serene forgiveness that unsettles Valentina completely!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e24',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 2100000,
    postShootWinLine:
        'Valentina\'s wine glass actually trembles! "Fine," she hisses. "Meet me in the Penthouse for the Act IV Boss Duet. No mercy!"',
    postShootPassLine:
        'Sloane cheers as you stride past Valentina without blinking. The Penthouse Showdown is set!',
    postShootFailTaunt:
        'Valentina tosses your pages into the air. "shaken! Go find your soul in an empty 2 AM theater before challenging me!"',
  ),

  StoryEpisode(
    id: 's1_e24',
    episodeNumber: 24,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'Penthouse Power Struggle',
    subtitle: 'ACT IV BOSS DUET vs. Valentina Lux — High-Fashion Dynasty Showdown',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_diva',
    bossCoStarId: 'the_diva',
    bossCoStarName: 'VALENTINA LUX',
    cutsceneOverrideKey: '09_rival_valentina',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'ACT IV BOSS RIVAL',
        moodTag: 'REGAL',
        line:
            'Look around this glass penthouse. Every script in Hollywood crosses my desk before it ever breathes. You think one lucky season buys you my dynasty?',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'MASTER DIRECTOR',
        moodTag: 'ELECTRIC',
        line:
            'Split-screen titans! Gold lines are yours—stand taller than the skyline! Cyan lines are Valentina—match her icy precision beat for beat!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'ACT IV BOSS RIVAL',
        moodTag: 'CUTTHROAT',
        line:
            'That is all? No, darling—I am just getting started. Action!',
      ),
    ],
    sceneTitle: 'Velvet Crown on the 80th Floor',
    filmOrSeriesParody: 'Luxury Empire & Fashion Dynasty Parody · High Drama',
    roleName: 'THE NEW DYNASTY HEIR',
    scriptWithCues:
        '[LEAD A · GOLD · REGAL CALM] Do not lecture me about legacy, Valentina—you turned cinema into a private velvet club! [LEAD B · CYAN] Everybody wants my crown until they feel how heavy the gold gets! [LEAD A · GOLD · RISING THUNDER] Then hand it over, because your shadow just ran out of skyline! [LEAD B · CYAN] You are a passing headline—I am the institution! [LEAD A · GOLD · RAZOR WHISPER] Institutions crumble the second the audience falls in love with somebody fearless. That is all.',
    duetLeadA:
        '[REGAL CALM] Do not lecture me about legacy, Valentina—you turned cinema into a private velvet club! [RISING THUNDER] Then hand it over, because your shadow just ran out of skyline! [RAZOR WHISPER] Institutions crumble the second the audience falls in love with somebody fearless. That is all.',
    duetLeadB:
        '[ICY SCORN] Everybody wants my crown until they feel how heavy the gold gets! [FIERCE] You are a passing headline, sweetheart—I AM the institution!',
    directorCue:
        'Deliver every syllable like diamond-cut couture—regal stillness, thunderous crest in the middle, and an unforgettable whisper on "That is all."',
    emotionalTarget: 'Velvet Steel -> Crown-Stealing Triumph',
    improvCurveball:
        'CURVEBALL! The penthouse lights abruptly cut to crimson emergency glow—finish your final threat in chilling, pitch-quiet menace!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e29',
    failingForwardEpisodeId: 's1_e25',
    boxOfficeRewardDollars: 3200000,
    postShootWinLine:
        'Silence across the 80th floor. Even Don Corleone Jr. stands and applauds! One final Career Fork decides your road to the 24K Academy Stage!',
    postShootPassLine:
        'Valentina Lux retreats to the balcony, stunned. You just claimed Box Office Royalty—choose your Oscar-season masterpiece!',
    postShootFailTaunt:
        'Valentina adjusts her sunglasses indoors. "Not quite 80th-floor material yet! Back to direct-to-streaming villainy!"',
    postShootChoiceFork: StoryChoiceFork(
      promptHeadline: 'FINAL SEASON FORK: AUTEUR MASTERPIECE OR \$1B FRANCHISE?',
      subheadline:
          'Academy ballots open next week! Choose your signature vehicle before Act V\'s Grand Finale.',
      leftOption: StoryChoiceOption(
        id: 'act4_choice_masterpiece',
        title: 'The Uncut Auteur Masterpiece',
        subtitle: 'Breathless single-take heartbreak built for awards juries. +35 Indie Cred.',
        badgeLabel: 'PRESTIGE · EP 27',
        targetEpisodeId: 's1_e27',
        indieCredDelta: 35,
        rivalHeatDelta: 15,
        boxOfficeDeltaDollars: 900000,
      ),
      rightOption: StoryChoiceOption(
        id: 'act4_choice_franchise',
        title: 'Billion-Dollar Franchise Trailer',
        subtitle: 'Thunderous galactic rebellion rally for global crowds! +35 Tabloid Heat & +\$3.5M.',
        badgeLabel: 'TENTPOLE · EP 28',
        targetEpisodeId: 's1_e28',
        tabloidHeatDelta: 35,
        rivalHeatDelta: 20,
        boxOfficeDeltaDollars: 3500000,
      ),
    ),
  ),

  StoryEpisode(
    id: 's1_e25',
    episodeNumber: 25,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'Direct-to-Streaming Villain',
    subtitle: 'FAILING-FORWARD DETOUR — Submarine-lair mastermind chewing digital scenery',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_stunt_double',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'STREAMING UNIT DIRECTOR',
        moodTag: 'CHAOTIC',
        line:
            'Hey, no shame in a quick streaming villain paycheck! Put on this titanium eyepatch—your secret submarine lair is flooding and the hero is tied to a giant laser!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'STREAMING BOSS',
        moodTag: 'AMUSED',
        line:
            'Audiences binge this stuff at midnight. Chew every pixel of scenery until the algorithm explodes and puts you back in the penthouse!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'STREAMING UNIT DIRECTOR',
        moodTag: 'ACTION',
        line:
            'Release the dry-ice fog! Give me glorious supervillain madness!',
      ),
    ],
    sceneTitle: 'Dr. Obsidian\'s Orbital Laser',
    filmOrSeriesParody: 'Spy Supervillain Lair Parody · Glorious Camp',
    roleName: 'BARON OBSIDIAN',
    scriptWithCues:
        '[MANIACAL CHUCKLE · STROKE IMAGINARY CAT] Ah, Agent Sterling—how delightfully punctual! Welcome aboard my sunken volcano yacht! [GRAND SWEEP · BOOMING] They laughed at the Academy when I patented my weather-controlling disco ball! Who is laughing now?! [LEAN INTO LENS · WILD EYES] In precisely sixty seconds, every Wi-Fi signal in the Western Hemisphere will play ONLY my mixtape! [THUNDEROUS EVIL LAUGH] Behold... THE DOOMSDAY DROP!',
    directorCue:
        'Unleash pure theatrical glee! Expressive eyebrows, operatic villain cadence, and a show-stopping evil laugh.',
    emotionalTarget: 'Campy Evil Genius -> Scene-Stealing Fun',
    improvCurveball:
        'CURVEBALL! Your giant red doomsday button gets stuck—improvise a furious supervillain tech-support meltdown on the spot!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e23',
    boxOfficeRewardDollars: 1100000,
    postShootWinLine:
        'Number one on Global Streaming for six weeks straight! Your glorious villain laugh earns you an instant invitation back to the Penthouse!',
    postShootPassLine:
        'Blaze Mercer applauds through the fog machine. "Pure movie magic! Go settle the score with Valentina!"',
    postShootFailTaunt:
        'Don Corleone Jr. chuckles. "Bigger evil laugh! Shake the submarine hull and try once more!"',
  ),

  StoryEpisode(
    id: 's1_e26',
    episodeNumber: 26,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'The Method Breakdown Comeback',
    subtitle: 'FAILING-FORWARD DETOUR — Raw 2 AM empty-theater self-reckoning',
    routeType: StoryRouteType.failingForward,
    leadCharacterId: 'the_method_actor',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'ACTING MENTOR',
        moodTag: 'SOULFUL',
        line:
            'Two in the morning. Empty velvet seats. One ghost light glowing center stage. Forget the headlines, the feuds, and the box office.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'MENTOR',
        moodTag: 'HONEST',
        line:
            'Every legend hits the floor before they touch the sky. Strip away the ego and tell this empty theater why you refused to quit.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'ACTING MENTOR',
        moodTag: 'QUIET',
        line:
            'No cameras chasing hype. Just truth. Begin whenever your heart is ready.',
      ),
    ],
    sceneTitle: 'Ghost Light at Two AM',
    filmOrSeriesParody: 'Backstage Redemption Monologue · Raw Soul',
    roleName: 'THE REBORN PERFORMER',
    scriptWithCues:
        '[HEAD BOWED · QUIET BREATH] Yeah... I heard the whispers in the lobby. "Too hungry. Too loud. Almost made it." [LOOK UP SLOWLY · RAW VULNERABILITY] Maybe I chased the applause so hard I forgot the kid who used to rehearse in a cracked bathroom mirror with zero dollars and a head full of dreams. [VOICE STEADIES · RISING FIRE] Knock me off the marquee. Lock the dressing room. Take the whole red carpet! [FIERCE · UNBREAKABLE] You cannot take the voice inside my chest—and I am NOT done!',
    directorCue:
        'Begin raw, bruised, and whisper-soft, then let genuine resilience swell until your final declaration rings like a bell.',
    emotionalTarget: 'Raw Vulnerability -> Unbreakable Comeback Fire',
    improvCurveball:
        'CURVEBALL! A single blinding golden spotlight snaps onto your face—turn quiet heartbreak into unstoppable championship fire!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e24',
    boxOfficeRewardDollars: 1250000,
    postShootWinLine:
        'The Auteur Director wipes his eyes from the back row. "There is our champion. Walk back up there and take your crown."',
    postShootPassLine:
        'Julian Vane places a hand on your shoulder. "You found the fire again. Nobody can stop you now."',
    postShootFailTaunt:
        'Julian whispers gently: "Let the armor fall completely. Mean every word from the gut—one more time."',
  ),

  StoryEpisode(
    id: 's1_e27',
    episodeNumber: 27,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'The Uncut Auteur Masterpiece',
    subtitle: 'INDIE BRANCH — Breathless single-take kitchen-table heartbreak',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_indie_auteur',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'PRESTIGE DIRECTOR',
        moodTag: 'AWE',
        line:
            'This is the scene every Academy voter remembers in December. Two coffee mugs, one unspoken goodbye, zero background score.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'AWARDS JOURNALIST',
        moodTag: 'HUSHED',
        line:
            'If you hold this room in silence for thirty seconds, the 24K nomination is already engraved with your name.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'PRESTIGE DIRECTOR',
        moodTag: 'WHISPER',
        line:
            'Quiet on set. Break every heart in the theater.',
      ),
    ],
    sceneTitle: 'Two Chairs, One Suitcase',
    filmOrSeriesParody: 'Awards-Season Domestic Drama Parody · Pure Truth',
    roleName: 'THE HEARTBROKEN PARTING',
    scriptWithCues:
        '[SOFT · TENDER SMILE] Do not leave your keys on the counter like a stranger—we lived five winters in this kitchen. [BREATH CATCHES · EYES SHINING] I am not angry that you packed the blue suitcase. I am angry that you waited until Tuesday morning when the coffee was still warm. [VOICE CRACKS · QUIET PLEA] Just tell me one honest thing before the taxi honks... did any part of you hope I would ask you to stay? [STILLNESS · WHISPER] ...Safe flight.',
    directorCue:
        'Restraint is everything! Soft vocal fractures, tender brow tension, and a devastating two-second pause before "Safe flight."',
    emotionalTarget: 'Tender Ache -> Devastating Quiet Goodbye',
    improvCurveball:
        'CURVEBALL! Hold a haunted, motionless beat—let pure vulnerability flood your eyes right before delivering the final whispered words!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e29',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 1650000,
    postShootWinLine:
        'Not a dry eye on the soundstage! The Film Critic announces your unanimous Best Lead frontrunner status—onward to Act V!',
    postShootPassLine:
        'Sundance Sage whispers "Masterpiece." Your name hits the top of the 24K Academy ballot!',
    postShootFailTaunt:
        'Sundance Sage whispers gently: "Slow down and let the heartbreak breathe. Give me that quiet devastation!"',
  ),

  StoryEpisode(
    id: 's1_e28',
    episodeNumber: 28,
    actNumber: 4,
    actTitle: 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS',
    title: 'Billion-Dollar Franchise Trailer',
    subtitle: 'COMMERCIAL BRANCH — Thunderous galactic arena rally over brass horns',
    routeType: StoryRouteType.careerChoice,
    leadCharacterId: 'the_showrunner',
    cutsceneOverrideKey: '14_choice_fork',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'FRANCHISE ARCHITECT',
        moodTag: 'EPIC',
        line:
            'Two hundred million budget! IMAX screens across ninety countries! One thirty-second trailer battle cry to ignite a billion-dollar box office!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'STUDIO CHAIRMAN',
        moodTag: 'HYPED',
        line:
            'When the brass horns drop, I want every popcorn bucket in America vibrating off the armrest!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_showrunner',
        speakerName: 'SLOANE VANCE',
        speakerRole: 'FRANCHISE ARCHITECT',
        moodTag: 'ROARING',
        line:
            'Wind machines full blast! Rally the galaxy!',
      ),
    ],
    sceneTitle: 'Starlight Rebellion Rising',
    filmOrSeriesParody: 'Galactic Arena Epic Parody · Billion-Dollar Trailer',
    roleName: 'COMMANDER NOVA',
    scriptWithCues:
        '[LOW · STEEL RESOLVE] Look up at that crimson fleet blocking the sun. They told us the frontier was finished. [VOICE SWELLING · COMMANDING] They stole our skies, they erased our banners, and they bet everything that we would kneel in the dust! [FIST CLENCHED · STADIUM ROAR] Not tonight! Light the beacons! Fire the thrusters! Tonight we remind every empire in the stars what fearless looks like! [THUNDEROUS BATTLE CRY] HOLD THE LINE—AND FLY!',
    directorCue:
        'Pure trailer electricity! Start in gritty cinematic low tone, build steadily with every phrase, and detonate on "HOLD THE LINE—AND FLY!"',
    emotionalTarget: 'Iron Resolve -> Stadium-Shaking Battle Cry',
    improvCurveball:
        'CURVEBALL! The massive trailer warhorn blasts five seconds early—roar your final rally line loud enough to shatter the clouds!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e29',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 3800000,
    postShootWinLine:
        'One billion dollars worldwide! Your face lights up Times Square, and the 24K Academy invites you to headline Act V\'s Grand Finale!',
    postShootPassLine:
        'Don Corleone Jr. lights a celebratory cigar. "Global smash! Pack your gold tuxedo—Act V awaits!"',
    postShootFailTaunt:
        'Sloane yells over the wind fans: "The brass horns drowned you out! Plant your boots and roar to the cosmos!"',
  ),

  // =========================================================================
  // ACT V — IMMORTAL LEGEND & THE 24K ACADEMY FINALE (`s1_e29`..`s1_e35`)
  // =========================================================================
  StoryEpisode(
    id: 's1_e29',
    episodeNumber: 29,
    actNumber: 5,
    actTitle: 'ACT V · IMMORTAL LEGEND & THE 24K ACADEMY FINALE',
    title: 'The Lifetime Career Retrospective',
    subtitle: 'Quiet dressing-room reckoning minutes before the 24K Academy ceremony',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_director',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'ACADEMY HISTORIAN',
        moodTag: 'REVERENT',
        line:
            'From a flickering casting room mirror to the grandest stage on Earth. Five hundred million viewers are tuning in tonight.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'THE MENTOR WHO STARTED IT ALL',
        moodTag: 'PROUD',
        line:
            'Remember Room 4B? You walked in with nothing but nerve and a heartbeat. Look at the vanity bulbs now—every bruise brought you here.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'THE MENTOR WHO STARTED IT ALL',
        moodTag: 'QUIET',
        line:
            'The documentary crew is rolling one final backstage reflection before you walk out. Speak from the bone.',
      ),
    ],
    sceneTitle: 'Vanity Bulbs & Long Roads',
    filmOrSeriesParody: 'Awards-Night Backstage Portrait · Cinematic Reflection',
    roleName: 'THE NOMINEE OF THE CENTURY',
    scriptWithCues:
        '[SOFT EXHALE · WARM REFLECTION] Funny how quiet it gets right before the loudest night of your life. [TRACE IMAGINARY MIRROR] I still remember counting coins for bus fare after getting cut from Room 4B, swearing I would never let this town harden my heart. [EYES BRIGHT · RISING PRIDE] Every slammed door, every rigged table read, every 3 AM leap of faith—it was all rehearsal for tonight. [STEADY · UNSHAKABLE] Let the orchestra play. I am ready for my close-up.',
    directorCue:
        'Intimate, luminous warmth—speak like a true legend looking back with gratitude before locking into serene, unstoppable focus.',
    emotionalTarget: 'Soulful Gratitude -> Luminous Championship Calm',
    improvCurveball:
        'CURVEBALL! You catch your younger, nervous rookie self staring back in the vanity mirror—make them an unbreakable promise not to fold!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e30',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 2500000,
    postShootWinLine:
        'The documentary crew lowers the boom mic in awe. "That clip is going straight into the cinema hall of fame." Step into the hallway!',
    postShootPassLine:
        'The Auteur Director adjusts your lapel with pride. "Go claim what is yours—just watch the shadows backstage."',
    postShootFailTaunt:
        'The Auteur Director catches your shoulder. "Breathe! Shake off the nerves in the empty theater or take a Mulligan—tonight is yours!"',
  ),

  StoryEpisode(
    id: 's1_e30',
    episodeNumber: 30,
    actNumber: 5,
    actTitle: 'ACT V · IMMORTAL LEGEND & THE 24K ACADEMY FINALE',
    title: 'Backstage Envelope Leak',
    subtitle: 'Tuxedo hallway thriller — refuse a corrupt deal right before the live walk-on',
    routeType: StoryRouteType.core,
    leadCharacterId: 'the_mob_boss',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'BACKSTAGE POWER BROKER',
        moodTag: 'CONSPIRATORIAL',
        line:
            'Psst—step behind the velvet curtain! My accountants saw the 24K Golden Envelope early. Throw your live duet to Valentina tonight, and I wire fifty million to your account.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: 'ACADEMY CEREMONY HOST',
        moodTag: 'URGENT',
        line:
            'Thirty seconds until I announce both of you onstage! Whatever is happening behind that curtain, the global broadcast goes live NOW!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_mob_boss',
        speakerName: 'DON CORLEONE JR.',
        speakerRole: 'BACKSTAGE POWER BROKER',
        moodTag: 'COLD',
        line:
            'Fifty million guaranteed—or fight Valentina live in front of half the planet. What is your answer?',
      ),
    ],
    sceneTitle: 'No Bribe Behind the Curtain',
    filmOrSeriesParody: 'Backstage Tuxedo Thriller Parody · High-Stakes Honor',
    roleName: 'THE UNBUYABLE LEGEND',
    scriptWithCues:
        '[LOW WHISPER · STEEL EYES] Keep your fifty million in your tuxedo pocket, Don—my dignity costs more than your whole studio lot. [STEP CLOSER · LETHAL CALM] You think I survived infomercials, ambushes, and sabotage just to take a dive two feet from immortality? [VOICE TIGHTENS · FIERCE] Tear up the deal. Tell Valentina to bring her best lines, her brightest spotlight, and every trick she has left. [ADJUST COLLAR · ROYAL GRIN] Because tonight, the whole world watches me win it CLEAN.',
    directorCue:
        'Keep your voice hushed like a real backstage thriller so the cameras do not catch it—yet pack every word with volcanic conviction!',
    emotionalTarget: 'Whispered Defiance -> Unstoppable Heroic Swagger',
    improvCurveball:
        'CURVEBALL! The live ceremony orchestra blasts your walk-on fanfare—drop the icy threat instantly and flash a million-dollar red-carpet smile!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e31',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 3000000,
    postShootWinLine:
        'Don Corleone Jr. steps aside in genuine awe. The velvet curtains part—500 million viewers rise for the 24K Academy Grand Finale!',
    postShootPassLine:
        'Emcee Sterling points to the glowing golden ramp. "Ladies and gentlemen... IT IS SHOWTIME!"',
    postShootFailTaunt:
        'Don Corleone Jr. raises a brow. "Never hesitate behind the velvet curtain! Regroup and march back out!"',
  ),

  StoryEpisode(
    id: 's1_e31',
    episodeNumber: 31,
    actNumber: 5,
    actTitle: 'ACT V · IMMORTAL LEGEND & THE 24K ACADEMY FINALE',
    title: 'THE 24K ACADEMY SHOWDOWN',
    subtitle: 'GRAND FINALE BOSS DUET vs. Valentina Lux — Live Duel for Cinema Immortality',
    routeType: StoryRouteType.bossDuet,
    leadCharacterId: 'the_diva',
    bossCoStarId: 'the_diva',
    bossCoStarName: 'VALENTINA LUX',
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: '24K ACADEMY HOST',
        moodTag: 'GRAND',
        line:
            'Ladies and gentlemen, an unprecedented historic tie! Before I unseal the 24K Golden Envelope, our two titans face off LIVE on the Academy stage!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_diva',
        speakerName: 'VALENTINA LUX',
        speakerRole: 'GRAND FINALE RIVAL',
        moodTag: 'LEGENDARY',
        line:
            'Five hundred million eyes, no retakes, no safety net! Show me everything you learned from Act One to tonight—because I am giving you a war for the ages!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'FRONT ROW',
        moodTag: 'ELECTRIC',
        line:
            'Gold lines are yours! Leave your heart on that golden floor and claim your Season 1 Ending! ACTION!',
      ),
    ],
    sceneTitle: 'The Envelope & The Crown',
    filmOrSeriesParody: 'Grand Academy Finale Showdown · Cinema Immortality',
    roleName: 'THE FINAL CONTENDER',
    scriptWithCues:
        '[LEAD A · GOLD · COMMANDING STAGE] Five hundred million dreamers are watching tonight—and I did not walk up these golden steps to play second fiddle! [LEAD B · CYAN] You walked through a door I kept shining for twenty years! [LEAD A · GOLD · SOARING PASSION] And I thank you for the spotlight, Valentina—now watch me turn it into a SUPERNOVA! [LEAD B · CYAN] Take your best shot, rookie—history only remembers one name! [LEAD A · GOLD · UNFORGETTABLE FINALE] Then carve mine in twenty-four-karat gold—because THIS stage belongs to the fearless!',
    duetLeadA:
        '[COMMANDING STAGE] Five hundred million dreamers are watching tonight—and I did not walk up these golden steps to play second fiddle! [SOARING PASSION] And I thank you for the spotlight, Valentina—now watch me turn it into a SUPERNOVA! [UNFORGETTABLE FINALE] Then carve mine in twenty-four-karat gold—because THIS stage belongs to the fearless!',
    duetLeadB:
        '[FIERCE ROYALTY] You walked through a door I kept shining for twenty years! [THUNDEROUS] Take your best shot, challenger—history only remembers ONE name on that envelope!',
    directorCue:
        'Give the performance of a lifetime! Maximum eye-line lock, dynamic whisper-to-stadium arc, and commanding finale presence!',
    emotionalTarget: 'Epic Rivalry -> Immortal Standing Ovation',
    improvCurveball:
        'CURVEBALL! The Academy teleprompter goes completely black mid-take—improvise your crowning declaration straight into the sweeping global crane camera!',
    mandatoryCurveball: true,
    nextCoreEpisodeId: 's1_e32',
    failingForwardEpisodeId: 's1_e26',
    boxOfficeRewardDollars: 5000000,
    postShootWinLine:
        'THE ENTIRE ACADEMY ERUPTS! Valentina Lux lowers her head and applauds first as Emcee Sterling tears open the 24K Golden Envelope—YOUR ENDING AWAITS!',
    postShootPassLine:
        'Thunderous applause shakes the chandeliers! Emcee Sterling holds up the glowing Golden Envelope and calls YOUR name to the podium!',
    postShootFailTaunt:
        'Emcee Sterling holds the envelope tight. "So close! Take a free comeback warm-up or burn 1 AI Token for a Director\'s Mulligan—do not leave empty-handed!"',
  ),

  // =========================================================================
  // 4 DISTINCT PLAYABLE SEASON 1 ENDINGS (`s1_e32`..`s1_e35`)
  // =========================================================================
  StoryEpisode(
    id: 's1_e32',
    episodeNumber: 32,
    actNumber: 5,
    actTitle: 'SEASON 1 ENDING I · 24K OSCAR TITAN',
    title: '24K Oscar Titan Acceptance',
    subtitle: 'ENDING 1 — Unanimous Academy legend clutching the 24K Golden Statuette',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'oscar_titan',
    cutsceneOverrideKey: '15_reward_oscar_titan',
    endingId: StoryEndingId.oscarTitan,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: '24K ACADEMY HOST',
        moodTag: 'TRIUMPHANT',
        line:
            'The envelope is open... and by UNANIMOUS VOTE, the 24K Golden Statuette goes to YOU!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'FRONT ROW',
        moodTag: 'PROUD',
        line:
            'From Room 4B to the summit of cinema history. Even Preston and Valentina are on their feet.',
      ),
      StoryDialogueBeat(
        speakerId: 'oscar_titan',
        speakerName: 'THE 24K OSCAR TITAN',
        speakerRole: 'HALL OF IMMORTALS',
        moodTag: 'GOLDEN',
        line:
            'Step up to the gold microphone and deliver the acceptance speech that echoes forever!',
      ),
    ],
    sceneTitle: 'Tonight We Touch Gold',
    filmOrSeriesParody: 'Grand Academy Victory Speech · Pure Cinema Glory',
    roleName: 'THE 24K OSCAR TITAN',
    scriptWithCues:
        '[HOLD IMAGINARY STATUETTE · OVERWHELMED SMILE] Wow... it really is heavier than it looks on television. [VOICE WARM · EYES SHINING] Six months ago, I was rehearsing in a cracked mirror hoping one casting room would remember my name. [SWEEP GAZE ACROSS AUDIENCE · SOARING] To every dreamer waiting for a callback, every artist told they did not fit the mold—THIS gold belongs to all of us! [RAISE STATUETTE · THUNDEROUS JOY] Dream louder, act bolder, and never dim your spotlight! Goodnight, Hollywood!',
    directorCue:
        'Pure golden-hour triumph—authentic gratitude, luminous smile, and a soaring final toast to every dreamer watching!',
    emotionalTarget: 'Overwhelmed Gratitude -> Iconic Victory Toast',
    improvCurveball:
        'CURVEBALL! The orchestra tries to play you off early—wave them down with a dazzling grin and nail your legendary final line!',
    mandatoryCurveball: true,
    boxOfficeRewardDollars: 10000000,
    postShootWinLine:
        'IMMORTAL! Confetti rains in 24K gold—step backstage to claim THE 24K GOLDEN STUDIO DEAL!',
    postShootPassLine:
        'A standing ovation for the history books! Your Season 1 Finale Vault & 24K Oscar Titan Avatar await!',
    postShootFailTaunt:
        'Even legends stumble on the podium—keep smiling, the 24K Golden Studio Deal is STILL yours!',
  ),

  StoryEpisode(
    id: 's1_e33',
    episodeNumber: 33,
    actNumber: 5,
    actTitle: 'SEASON 1 ENDING II · INDIE CULT LEGEND',
    title: 'The Auteur\'s Manifesto',
    subtitle: 'ENDING 2 — Festival icon rewriting cinema on your own fearless terms',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'the_indie_auteur',
    cutsceneOverrideKey: '16_reward_golden_envelope',
    endingId: StoryEndingId.indieCultLegend,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_indie_auteur',
        speakerName: 'SUNDANCE SAGE',
        speakerRole: 'INDEPENDENT CINEMA ALLIANCE',
        moodTag: 'AWE',
        line:
            'You refused every sell-out shortcut and turned raw, honest storytelling into a cultural revolution!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_critic',
        speakerName: 'THE FILM CRITIC',
        speakerRole: 'CHIEF CRITIC',
        moodTag: 'SALUTING',
        line:
            'Film schools will teach your performances for fifty years. The Golden Envelope is yours—uncompromised.',
      ),
      StoryDialogueBeat(
        speakerId: 'the_method_actor',
        speakerName: 'JULIAN VANE',
        speakerRole: 'MENTOR',
        moodTag: 'PROUD',
        line:
            'Take the podium and tell the studios that art still owns the dark room.',
      ),
    ],
    sceneTitle: 'For the Rebels in the Dark',
    filmOrSeriesParody: 'Independent Cinema Triumph · Poetic Revolution',
    roleName: 'THE INDIE CULT LEGEND',
    scriptWithCues:
        '[SOFT POETIC SMILE · CALM POWER] They told me quiet stories could never fill big rooms. Look at this room tonight. [VOICE DEEPENS · HEARTFELT] We shot in basements, under flickering neon, with zero focus groups and one hundred percent truth. [EYES BLAZING WITH PURPOSE] I am turning down the corporate franchise to launch an independent studio for voices nobody has discovered yet! [RAISE GOLDEN ENVELOPE · FIERCE JOY] Long live weird, fearless, unforgettable cinema!',
    directorCue:
        'Deliver with poetic poise, revolutionary warmth, and genuine reverence for every indie artist in the balcony.',
    emotionalTarget: 'Poetic Conviction -> Revolutionary Triumph',
    improvCurveball:
        'CURVEBALL! Don Corleone Jr. coughs loudly from row two—dedicate your next independent film to him with a sly, victorious smile!',
    mandatoryCurveball: true,
    boxOfficeRewardDollars: 8500000,
    postShootWinLine:
        'Film lovers around the globe erupt! Claim your permanent Season 1 Finale rewards inside THE 24K GOLDEN STUDIO DEAL!',
    postShootPassLine:
        'A poetic victory for pure cinema! Step forward to unlock your 24K Oscar Titan Avatar & Free Vault!',
    postShootFailTaunt:
        'Sundance Sage cheers anyway: "Raw imperfection IS cinema! Step backstage for your Golden Studio Deal!"',
  ),

  StoryEpisode(
    id: 's1_e34',
    episodeNumber: 34,
    actNumber: 5,
    actTitle: 'SEASON 1 ENDING III · NOTORIOUS TABLOID MOGUL',
    title: 'Billion-Dollar Hostile Takeover',
    subtitle: 'ENDING 3 — Turned every headline into a studio-buying empire',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'the_scene_stealer',
    cutsceneOverrideKey: '16_reward_golden_envelope',
    endingId: StoryEndingId.tabloidMogul,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_paparazzi',
        speakerName: 'FLASHBULB FREDDIE',
        speakerRole: 'PRESS CORPS',
        moodTag: 'STUNNED',
        line:
            'Stop the presses! You just broke every box office record, won the Golden Envelope, AND triggered a surprise Wall Street press release!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_scene_stealer',
        speakerName: 'ELECTRIC STAR',
        speakerRole: 'EMPIRE CO-FOUNDER',
        moodTag: 'HYPED',
        line:
            'Two billion streams, global billboards, and Don Corleone Jr.\'s jaw just hit the carpet! Drop the bombshell onstage!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: '24K ACADEMY HOST',
        moodTag: 'SHOCKED',
        line:
            'The microphone is yours, mogul—what headline are you writing tonight?!',
      ),
    ],
    sceneTitle: 'I Just Bought the Lot',
    filmOrSeriesParody: 'Billionaire Empire Mic-Drop · Iconic Swagger',
    roleName: 'THE NOTORIOUS TABLOID MOGUL',
    scriptWithCues:
        '[DAZZLING MOGUL GRIN · ADJUST MIC] First of all, thank you to every tabloid, every hater, and every rival who kept my name free on the front page! [CHUCKLE SMOOTHLY] You tried to cancel me in Act Three—so I turned your gossip into a global box-office hurricane. [PAUSE · LEAN IN · BOMBSHELL] Oh, and one tiny update for the front row: five minutes ago, my holding company bought majority control of Apex Studios! [MIC DROP WINK] See everybody Monday at nine—and Preston, clear out my parking spot!',
    directorCue:
        'Pure billionaire rockstar dominance! Crisp comedic timing, dazzling grin, and a thunderous pause right before the studio-purchase bombshell!',
    emotionalTarget: 'Dazzling Swagger -> Legendary Empire Mic-Drop',
    improvCurveball:
        'CURVEBALL! Preston Sterling III drops his champagne glass in shock—wink straight at him and offer him an unpaid internship!',
    mandatoryCurveball: true,
    boxOfficeRewardDollars: 15000000,
    postShootWinLine:
        'Hollywood just got a brand-new boss! Step into THE 24K GOLDEN STUDIO DEAL to claim your empire rewards!',
    postShootPassLine:
        'Every headline on Earth belongs to you! Collect your 24K Oscar Titan Avatar & Free 60-Scene Vault!',
    postShootFailTaunt:
        'Even the chaos trends #1! Step backstage and claim your 24K Golden Studio Deal!',
  ),

  StoryEpisode(
    id: 's1_e35',
    episodeNumber: 35,
    actNumber: 5,
    actTitle: 'SEASON 1 ENDING IV · THE COMEBACK UNDERDOG',
    title: 'From 3 AM Blenders to Standing Ovation',
    subtitle: 'ENDING 4 — Survived Failing-Forward detours to steal Hollywood\'s loudest roar',
    routeType: StoryRouteType.ending,
    leadCharacterId: 'the_stunt_double',
    cutsceneOverrideKey: '15_reward_oscar_titan',
    endingId: StoryEndingId.comebackUnderdog,
    dialogueBeats: <StoryDialogueBeat>[
      StoryDialogueBeat(
        speakerId: 'the_stunt_double',
        speakerName: 'BLAZE MERCER',
        speakerRole: 'LOYAL DAY-ONE FRIEND',
        moodTag: 'EMOTIONAL',
        line:
            'Look at us! We started with a snapped Turbo-Slice blade, a green-screen mop shark, and three fans at Booth 412—and you just conquered the 24K Academy!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_director',
        speakerName: 'THE AUTEUR DIRECTOR',
        speakerRole: 'MENTOR',
        moodTag: 'TEARFUL',
        line:
            'Hollywood loves perfection—until an underdog refuses to stay down. They are chanting your name from the rafters!',
      ),
      StoryDialogueBeat(
        speakerId: 'the_late_night_host',
        speakerName: 'EMCEE STERLING',
        speakerRole: '24K ACADEMY HOST',
        moodTag: 'ROARING',
        line:
            'Take the mic, champion! Give every underdog on Earth their anthem!',
      ),
    ],
    sceneTitle: 'Still Standing in the Spotlight',
    filmOrSeriesParody: 'Championship Underdog Anthem · Tear-Jerking Glory',
    roleName: 'THE COMEBACK UNDERDOG',
    scriptWithCues:
        '[VOICE SHAKING WITH REAL JOY · BIG BREATH] Honestly... half the people in this room saw me pitching a broken kitchen blender at three in the morning! [LAUGH THROUGH TEARS] They wrote me off after Act One. They wrote me off after the soap opera, the shark mop, and the folding chair! [FIST TO HEART · VOICE RISING LIKE THUNDER] Here is the secret Hollywood forgot: falling flat on your face only teaches you how to get back up LOUDER! [ROAR WITH TRIUMPH] To every fighter who refused to quit—WE DID IT!',
    directorCue:
        'Let real heart shine through! Start laughing through happy tears, build unstoppable championship emotion, and lift the entire roof on "WE DID IT!"',
    emotionalTarget: 'Heartfelt Humility -> Roof-Raising Underdog Roar',
    improvCurveball:
        'CURVEBALL! The entire theater starts chanting your name in rhythm—point straight to the back balcony and dedicate the trophy to them!',
    mandatoryCurveball: true,
    boxOfficeRewardDollars: 11000000,
    postShootWinLine:
        'THE LOUDEST OVATION IN ACADEMY HISTORY! Claim your permanent rewards inside THE 24K GOLDEN STUDIO DEAL!',
    postShootPassLine:
        'Pure underdog legend! Step backstage for your FREE 24K Oscar Titan Avatar & 60-Scene Vault!',
    postShootFailTaunt:
        'Blaze Mercer roars from the aisle: "You ALREADY won the room! Go claim your 24K Golden Studio Deal!"',
  ),
];

/// Fast O(1) lookup helpers for the 35-episode Season 1 Story Mode catalog.
class StoryCatalog {
  StoryCatalog._();

  static final Map<String, StoryEpisode> _byId = <String, StoryEpisode>{
    for (final ep in kSeason1Episodes) ep.id: ep,
  };

  static int get totalEpisodesCount => kSeason1Episodes.length;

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
        return 'ACT I · ROOKIE GRIND';
      case 2:
        return 'ACT II · CALLBACK & NOIR BACKLOT';
      case 3:
        return 'ACT III · LEADING STAR & PAPARAZZI STORM';
      case 4:
        return 'ACT IV · BOX OFFICE ROYALTY & STUDIO POLITICS';
      case 5:
        return 'ACT V · IMMORTAL LEGEND & THE 24K ACADEMY FINALE';
      default:
        return 'HOLLYWOOD RISE · SEASON 1';
    }
  }

  static String subtitleForAct(int actNumber) {
    switch (actNumber) {
      case 1:
        return '100% FREE · Mirror Rehearsal, Table Read Ambush & Preston Screen Test';
      case 2:
        return 'Backlot Noir, Midnight Slasher & Ravenna Graves Courtroom Boss Duet';
      case 3:
        return 'Red Carpet, Late-Night Sofa & Flashbulb Freddie Stone-Faced Gauntlet';
      case 4:
        return '\$100M Ultimatum, Backstage Sabotage & Valentina Penthouse Showdown';
      case 5:
        return '24K Academy Grand Finale Boss Duet & 4 Distinct Unlockable Endings';
      default:
        return '35 Branching Episodes · 100% AI Director Judging';
    }
  }
}
