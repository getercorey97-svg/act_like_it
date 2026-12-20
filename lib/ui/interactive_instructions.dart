import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../dojo/acting_warmup_dojo_screen.dart';
import '../lobby.dart';
import '../story/daily_call_sheet_screen.dart';
import '../story/story_hub_screen.dart';
import 'custom_scene_studio_screen.dart';
import 'game_settings_modal.dart';
import 'living_25d_animation_engine.dart';
import 'soundstage_audio_controller.dart';
import 'studio_quick_jump_bar.dart';
import 'studio_settings_screen.dart';

/// Preference key used to track whether the user has seen the onboarding
/// Story Reel at least once.
const String kHasSeenInteractiveInstructionsPrefKey =
    'act_like_it_seen_interactive_instructions_v2';

/// Structured highlight point inside a single Story Reel slide.
class InstructionHighlightPoint {
  final IconData icon;
  final String heading;
  final String detail;

  const InstructionHighlightPoint({
    required this.icon,
    required this.heading,
    required this.detail,
  });
}

/// Structured table row for the Mode Rulebook & Scoring Breakdown tables.
class ModeRulebookTableRow {
  final String phaseOrMetric;
  final String mechanicsAndCue;
  final String multiplierOrWeight;

  const ModeRulebookTableRow({
    required this.phaseOrMetric,
    required this.mechanicsAndCue,
    required this.multiplierOrWeight,
  });
}

/// Immutable data model for each mode tab in the Director's Editing Bay & Rulebook.
class InstructionStorySlide {
  final int stepNumber;
  final String tabPillLabel;
  final String badgeLabel;
  final String title;
  final String subtitle;
  final IconData heroIcon;
  final Color neonAccent;
  final List<InstructionHighlightPoint> points;
  final List<ModeRulebookTableRow> rulesTable;
  final String interactiveTip;
  final String tryModeButtonLabel;

  const InstructionStorySlide({
    required this.stepNumber,
    this.tabPillLabel = '🎬 MODE',
    required this.badgeLabel,
    required this.title,
    required this.subtitle,
    required this.heroIcon,
    required this.neonAccent,
    required this.points,
    this.rulesTable = const <ModeRulebookTableRow>[],
    required this.interactiveTip,
    this.tryModeButtonLabel = '🚀 TRY THIS MODE NOW',
  });
}

/// Canonical 7-tab interactive rulebook for "ACT LIKE IT" (Director's Editing Bay).
const List<InstructionStorySlide> kInstructionStorySlides = [
  InstructionStorySlide(
    stepNumber: 1,
    tabPillLabel: '🚘 ESCALADE & LOT',
    badgeLabel: 'TAB 01 · 2-TIER DASHBOARD & UNIFIED SETTINGS',
    title: 'Escalade Arrival, Red Carpet Lot & Quick-Jump Icons',
    subtitle:
        'Start inside the 2027 Escalade VIP Arrival with Ricky "The Closer" Banks, pick one of 4 animated cards, step onto the Red Carpet Premiere Lot, and jump anywhere with cel-shaded medallions.',
    heroIcon: Icons.directions_car_filled_rounded,
    neonAccent: Color(0xFFFFD700),
    points: [
      InstructionHighlightPoint(
        icon: Icons.dashboard_customize_rounded,
        heading: 'Dashboard 1: Exactly 4 Dynamic Arrival Cards',
        detail:
            'Single Player, Multiplayer, and Invites play the Limo Door Step-Out transition directly into the matching Red Carpet Lot zone. Settings slides the Privacy Partition into the Unified Settings Command Dashboard.',
      ),
      InstructionHighlightPoint(
        icon: Icons.tune_rounded,
        heading: '100% Centralized Unified Settings Dashboard',
        detail:
            'Every audio mix, Face/Voice calibration, Bluetooth/AirPods safeguard toggle, default timer, 18+ Speakeasy gate, VIP/Promo status, and System Health table lives exclusively inside Unified Settings.',
      ),
      InstructionHighlightPoint(
        icon: Icons.touch_app_rounded,
        heading: 'App-Wide 3–4 Icon Quick-Jump Studio Rails',
        detail:
            'Every heavy screen displays beveled 24K Gold & Obsidian Quick-Jump medallions wrapped for zero clipping so you jump straight to Daily Call, Warm-Up Dojo, Dressing Room, Writer\'s Room, or Verdict in one tap.',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: 'Dashboard 1 (VIP Limo)',
        mechanicsAndCue: '4 Animated Cards + Ricky "The Closer" Banks POV',
        multiplierOrWeight: 'Step-Out Transition',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Dashboard 2 (Red Carpet)',
        mechanicsAndCue: 'Daily Call Banner, Story, Quick Play, Dojo, Vault & More',
        multiplierOrWeight: 'BACK TO ESCALADE',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Unified Settings Hub',
        mechanicsAndCue: 'Audio · Cam & Calib · Gameplay & 18+ · Account & Health',
        multiplierOrWeight: '4 Sticky Jump Tabs',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Quick-Jump Medallions',
        mechanicsAndCue: 'Haptic + camclick.mp3 feedback on all 7 heavy screens',
        multiplierOrWeight: '1-Tap Navigation',
      ),
    ],
    interactiveTip:
        'Tap the preview clapperboard below to step through the Escalade -> Red Carpet -> Settings loop.',
    tryModeButtonLabel: '⚙️ OPEN UNIFIED SETTINGS HUB',
  ),
  InstructionStorySlide(
    stepNumber: 2,
    tabPillLabel: '🎬 SOUNDSTAGE & AI',
    badgeLabel: 'TAB 02 · PRE-TAKE CHECK, RE-TAKE DELTA & JUDGING',
    title: 'Soundstage, Pre-Take Check, Re-Take Delta & Tri-Modal AI',
    subtitle:
        'Check your Face Lighting and PCM Mic before ACTION, react to pre-buffered Co-Star lines, get scored by our 100% AI Director, and tap Re-Take for a glowing improvement delta.',
    heroIcon: Icons.movie_filter_rounded,
    neonAccent: Color(0xFFF59E0B),
    points: [
      InstructionHighlightPoint(
        icon: Icons.videocam_rounded,
        heading: 'Pre-Take 2s [● FACE LIT] & [● MIC LIVE] Check',
        detail:
            'On Script Prep before rolling starts, check both cinema-monitor pills plus the live 5-bar dBFS meter. The probe releases cleanly before recording begins so Android mic hardware never contends.',
      ),
      InstructionHighlightPoint(
        icon: Icons.equalizer_rounded,
        heading: '100% AI Director Default & Offline Recovery Banner',
        detail:
            'Every take defaults to 100% Standalone AI Director (3-Judge Virtual Academy Panel). Toggle Peer (35) or Social (15) ON and weights normalize to 100%. Offline takes queue safely in offline_gemini_ai_queue_v1 and auto-score when reconnected.',
      ),
      InstructionHighlightPoint(
        icon: Icons.trending_up_rounded,
        heading: '1-Tap "RE-TAKE FOR HIGHER SCORE" + Delta Badge',
        detail:
            'Right beside your 2 disappearing AI Coaching Tips on the Verdict screen, tap Re-Take to reload the exact scene & role carrying previousTakeScore so your next verdict shows +PTS improvement or NEW PERSONAL BEST!',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: 'Pre-Take Sensor Check',
        mechanicsAndCue: 'FACE LIT (luma) + MIC LIVE (dBFS) released pre-roll',
        multiplierOrWeight: 'Zero Mic Contention',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Co-Star Pre-Buffer',
        mechanicsAndCue: 'MP3 lines pre-buffer during prep; AndroidAudioFocus.none',
        multiplierOrWeight: 'Rolling Phase Only',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'AI Director (Default)',
        mechanicsAndCue: '3-Judge Panel · 4-Channel Facial/Vocal/Curveball Fusion',
        multiplierOrWeight: '100% (50/35/15 Base)',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Offline Take Recovery',
        mechanicsAndCue: 'Instant preview + queued auto-refresh on reconnect',
        multiplierOrWeight: 'Zero Lost Takes',
      ),
    ],
    interactiveTip:
        'Test the live SMPTE peer/AI blend slider below to preview how dynamic Tri-Modal scores combine.',
    tryModeButtonLabel: '🚀 LAUNCH SOUNDSTAGE NOW',
  ),
  InstructionStorySlide(
    stepNumber: 3,
    tabPillLabel: '📖 STORY & QUICK PLAY',
    badgeLabel: 'TAB 03 · 35 EPISODES & 15 TIERED SCENES',
    title: 'Story Mode (35 Episodes) & Quick Play (15 Tiered Scenes)',
    subtitle:
        'Climb from rookie grinder to immortal icon across "HOLLYWOOD RISE — SEASON 1" (35 branching episodes, 4 endings) or drop straight into 15 curated Quick Play parodies.',
    heroIcon: Icons.auto_stories_rounded,
    neonAccent: Color(0xFF0CB6D4),
    points: [
      InstructionHighlightPoint(
        icon: Icons.theaters_rounded,
        heading: '35-Episode Branching Career (s1_e01 – s1_e35)',
        detail:
            'Five escalating Acts feature Boss Duets (Preston Sterling III, Valentina Lux), Failing-Forward comebacks, and 4 unlockable Season 1 Endings. Act I (Eps 1–7) is 100% Free; Acts II–V use 1 Free Daily Call Sheet or 1 AI Token.',
      ),
      InstructionHighlightPoint(
        icon: Icons.bolt_rounded,
        heading: '15 Curated Quick Play Parodies (3 Difficulty Tiers)',
        detail:
            'Jump right in with 5 Easy (1.0x), 5 Medium (1.1x), and 5 Hard (1.25x) original parody scripts complete with Stone-Faced Hazard cues and instant 15s Director Curveballs.',
      ),
      InstructionHighlightPoint(
        icon: Icons.record_voice_over_rounded,
        heading: 'Interactive AI Co-Star & Single-Owner Audio',
        detail:
            'During solo Story and Quick Play scenes, your Co-Star delivers studio `.mp3` dialogue lines without stealing microphone focus or interrupting your teleprompter pacing.',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: 'Quick Play — Easy (5)',
        mechanicsAndCue: 'Accessible parodies for warmups & first takes',
        multiplierOrWeight: '1.00x Score Weight',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Quick Play — Medium (5)',
        mechanicsAndCue: 'Dynamic emotional pivots + tighter curveballs',
        multiplierOrWeight: '1.10x Score Weight',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Quick Play — Hard (5)',
        mechanicsAndCue: 'High-stakes deadpan & rapid-fire monologues',
        multiplierOrWeight: '1.25x Score Weight',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Story Mode Season 1',
        mechanicsAndCue: '35 Episodes · 5 Acts · 4 Distinct Finale Endings',
        multiplierOrWeight: 'Act I 100% Free',
      ),
    ],
    interactiveTip:
        'Toggle the Lead A / Lead B preview below to practice alternating Co-Star duet beats.',
    tryModeButtonLabel: '📖 OPEN STORY MODE HUB',
  ),
  InstructionStorySlide(
    stepNumber: 4,
    tabPillLabel: '🔥 DAILY & RADAR',
    badgeLabel: 'TAB 04 · DAILY CALL SHEET, STREAK & 24K SKILL RADAR',
    title: 'Daily Call Sheet, Working Actor Streak & 24K Skill Radar',
    subtitle:
        'Every 24 hours at UTC midnight, every actor worldwide auditions on the exact same 30-second parody scene to build their Streak Flame, earn free AI Tokens, and level up 5 career pillars.',
    heroIcon: Icons.local_fire_department_rounded,
    neonAccent: Color(0xFFFF8A00),
    points: [
      InstructionHighlightPoint(
        icon: Icons.event_available_rounded,
        heading: 'Deterministic 24h UTC Audition & Token Rewards',
        detail:
            'Same UTC date = identical Audition of the Day globally at zero extra server cost. Complete today\'s take for +2 AI Tokens daily and a massive +5 AI Token jackpot on every 7-day Working Actor Streak!',
      ),
      InstructionHighlightPoint(
        icon: Icons.leaderboard_rounded,
        heading: 'Global & Friends Leaderboard (Offline Resilient)',
        detail:
            'Compare scores against actors worldwide using Supabase `daily_call_sheet_entries` with automatic local/offline leaderboard fallback whenever connectivity drops.',
      ),
      InstructionHighlightPoint(
        icon: Icons.radar_rounded,
        heading: '5-Pillar 24K Gold Skill Radar & Rank Unlockables',
        detail:
            'Every judged take updates your rolling Drama, Facial, Vocal, Comedic, and Improv averages in the Dressing Room — climbing from Extra -> Day Player -> Supporting Lead -> Box Office Draw -> A-List Legend with automatic titles, frames, and bonus scripts.',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: 'Daily Call Completion',
        mechanicsAndCue: 'Complete UTC Audition of the Day (1/day bonus)',
        multiplierOrWeight: '+2 AI Tokens',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: '7-Day Streak Milestone',
        mechanicsAndCue: 'Consecutive UTC days on the Daily Call Sheet',
        multiplierOrWeight: '+5 AI Tokens Bonus',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: '5-Pillar Skill Radar',
        mechanicsAndCue: 'Drama · Facial · Vocal · Comedic · Improv',
        multiplierOrWeight: '60fps Gold & Cyan',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Rank Ladder (5 Tiers)',
        mechanicsAndCue: 'Auto-unlocks Titles, Frames & Exclusive Scripts',
        multiplierOrWeight: '0 -> 25+ Takes',
      ),
    ],
    interactiveTip:
        'Tap the Streak & Deadpan preview below to inspect how consistent daily auditions build momentum.',
    tryModeButtonLabel: '📋 OPEN DAILY CALL SHEET',
  ),
  InstructionStorySlide(
    stepNumber: 5,
    tabPillLabel: '🥋 WARM-UP DOJO',
    badgeLabel: 'TAB 05 · 100% ON-DEVICE · ZERO TOKENS · ZERO CLOUD CALLS',
    title: 'Acting Warm-Up Dojo (Zero-Token On-Device Drills)',
    subtitle:
        'Train your poker face, vocal projection range, and instant emotional reflexes using 100% on-device camera & microphone sensors — ZERO AI tokens spent and ZERO network calls!',
    heroIcon: Icons.fitness_center_rounded,
    neonAccent: Color(0xFF10B981),
    points: [
      InstructionHighlightPoint(
        icon: Icons.sentiment_neutral_rounded,
        heading: 'Drill 1: Stone-Faced Poker Test (45s)',
        detail:
            'Stare down absurd comedy prompts while `FacialTelemetryEngine` measures every smile break against your calibrated Neutral Face Baseline. Zero smirks earns an S-Rank!',
      ),
      InstructionHighlightPoint(
        icon: Icons.graphic_eq_rounded,
        heading: 'Drill 2: Whisper-to-Roar Vocal Range (45s)',
        detail:
            'Ride the glowing neon VU column cleanly between the Whisper zone (-38 dBFS) and Roar zone (-12 dBFS) powered by on-device PCM16 sampling via `AudioProsodySampler`.',
      ),
      InstructionHighlightPoint(
        icon: Icons.timer_rounded,
        heading: 'Drill 3: Rapid Emotion Switch Stopwatch (45s)',
        detail:
            'Hit Shock -> Smirk -> Deadpan -> Fury on cue as the millisecond stopwatch clocks your facial transition latency. Beat your personal best S / A / B / C grade anytime!',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: 'S-Rank Target',
        mechanicsAndCue: 'Elite control / low reaction latency / wide dB range',
        multiplierOrWeight: '90.0 – 100.0',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'A-Rank Target',
        mechanicsAndCue: 'Strong composure with rare micro-breaks',
        multiplierOrWeight: '78.0 – 89.9',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'B / C Rank Target',
        mechanicsAndCue: 'B: 64.0–77.9 · C: < 64.0 — tap DRILL AGAIN',
        multiplierOrWeight: '0.0 – 77.9',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Cloud / Token Cost',
        mechanicsAndCue: 'Strict on-device sensors only (0 API requests)',
        multiplierOrWeight: '0 Tokens · Free',
      ),
    ],
    interactiveTip:
        'Tap the Act preview below to visualize moving from Drill 1 (Poker) -> Drill 2 (Vocal) -> Drill 3 (Switch).',
    tryModeButtonLabel: '🥋 ENTER WARM-UP DOJO',
  ),
  InstructionStorySlide(
    stepNumber: 6,
    tabPillLabel: '🎭 MULTIPLAYER & TWISTS',
    badgeLabel: 'TAB 06 · 6-DIGIT ROOMS, DEEP LINKS, TWISTS & AWARDS',
    title: 'Multiplayer, Invite Links, Director\'s Twists & Superlatives',
    subtitle:
        'Host 2–8 actors over LiveKit SFU or pass one phone on the couch, share clickable `/room/123456` invites, vote live Director\'s Twist tarot cards, and collect 24K Gold Superlative trophies.',
    heroIcon: Icons.groups_3_rounded,
    neonAccent: Color(0xFFA855F7),
    points: [
      InstructionHighlightPoint(
        icon: Icons.link_rounded,
        heading: 'Clickable Invite Deep Links (/room/123456 & ?room=123456)',
        detail:
            'Share clean links via the Green Room or Dashboard 2 Invites tab. Recipients on Android, iOS PWA, or Web jump straight into the 6-digit room — plus Bluetooth/AirPods route guards protect your mic automatically.',
      ),
      InstructionHighlightPoint(
        icon: Icons.style_rounded,
        heading: '6 Illustrated Director\'s Twist Tarot Cards',
        detail:
            'Spectators vote live for Whisper Only, Soap Opera Over-Acting, Zero Blinking, Movie Trailer Voice, Deadpan Robot, or Dramatic Pause Every 3 Words. Winning twists flash a 1.4s diagonal cut-in and are scored directly by the AI Judge!',
      ),
      InstructionHighlightPoint(
        icon: Icons.emoji_events_rounded,
        heading: 'Cast Superlatives & Duet Co-Star Chemistry %',
        detail:
            'At the Synchronized Awards Finale, real match telemetry crowns Scene Stealer, Ice-Cold Deadpan, Biggest Plot-Twist Save, and Vocal Powerhouse — plus Screen Test Duet Chemistry %!',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: '6-Digit Room Invite',
        mechanicsAndCue: 'https://act-like-it.vercel.app/room/123456',
        multiplierOrWeight: '2–8 Live Actors',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Director\'s Twist Deck',
        mechanicsAndCue: '6 Tarot Cards synced via Supabase Realtime Broadcast',
        multiplierOrWeight: 'Scored by AI Judge',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Cast Superlatives (4)',
        mechanicsAndCue: 'Scene Stealer · Deadpan · Twist Save · Vocal Power',
        multiplierOrWeight: '24K Gold Trophies',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Duet Chemistry %',
        mechanicsAndCue: 'Lead A / Lead B score sync & handoff cadence',
        multiplierOrWeight: '0% – 100% Bond',
      ),
    ],
    interactiveTip:
        'Cycle the Spice/Twist preview below to simulate audience votes locking in before a live take.',
    tryModeButtonLabel: '🚀 HOST OR JOIN A ROOM',
  ),
  InstructionStorySlide(
    stepNumber: 7,
    tabPillLabel: '✍️ STUDIO, REELS & 18+',
    badgeLabel: 'TAB 07 · WRITER\'S ROOM, 9:16 SHARE CARDS & SPEAKEASY',
    title: 'Custom Scene Studio, 9:16 Premiere Reels & 18+ Speakeasy',
    subtitle:
        'Write & share your own 30-second parody scripts locally at zero cloud cost, export vertical 9:16 Premiere Reel movie posters for TikTok/Reels, or unlock the 18+ Midnight Speakeasy.',
    heroIcon: Icons.movie_edit,
    neonAccent: Color(0xFFE11342),
    points: [
      InstructionHighlightPoint(
        icon: Icons.edit_note_rounded,
        heading: 'Custom Scene Studio / Writer\'s Room (\$0 Local)',
        detail:
            'Craft Title, Genre, Co-Star Setup Line, Actor Script, and 15s Curveball guarded by our client-side safety filter and teleprompter character caps. Save per profile, edit/delete, Play Solo, or share straight into a 6-digit room!',
      ),
      InstructionHighlightPoint(
        icon: Icons.share_rounded,
        heading: '9:16 Viral Premiere Reel Share Card Exporter',
        detail:
            'Export a crisp vertical movie poster + graphic-novel splash cover featuring your peak frame/avatar, 24K Gold Score Seal, 3-Judge Pull Quote, and billing block — watermark-free for VIP & Founder accounts.',
      ),
      InstructionHighlightPoint(
        icon: Icons.nightlife_rounded,
        heading: '18+ Midnight Speakeasy & Cutting Room Floor',
        detail:
            'Age-verified adults unlock 60 uncensored Rated-R/TV-MA scripts across 3 Spice Tiers (up to 1.35x) plus "Life Is Improv" real-world stealth dares, alongside the Cutting Room Floor (+2 AI Tokens for judging 5 reels).',
      ),
    ],
    rulesTable: [
      ModeRulebookTableRow(
        phaseOrMetric: 'Writer\'s Room Scripts',
        mechanicsAndCue: 'Safety filter · teleprompter caps · solo or room share',
        multiplierOrWeight: '\$0 Local Storage',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: '9:16 Premiere Reel',
        mechanicsAndCue: 'Off-main-thread PNG export + Web download fallback',
        multiplierOrWeight: 'VIP No Watermark',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: '18+ Midnight Speakeasy',
        mechanicsAndCue: 'Age-gated 3 Spice Tiers + Life Is Improv stealth POV',
        multiplierOrWeight: '1.15x – 1.50x',
      ),
      ModeRulebookTableRow(
        phaseOrMetric: 'Cutting Room Duty',
        mechanicsAndCue: 'Rate 5 community reels with 1–5 ★ stamps daily',
        multiplierOrWeight: '+2 Free AI Tokens',
      ),
    ],
    interactiveTip:
        'Tap the reaction counter below to test daily Casting Director Duty stamping progress.',
    tryModeButtonLabel: '✍️ OPEN WRITER\'S ROOM',
  ),
];

/// Interactive 7-Mode Director's Editing Bay & Rulebook ("How to Play").
class InteractiveInstructionsScreen extends StatefulWidget {
  final VoidCallback? onCompleted;
  final int initialTabIndex;

  const InteractiveInstructionsScreen({
    super.key,
    this.onCompleted,
    this.initialTabIndex = 0,
  });

  /// Helper to open the interactive instructions from any AppBar or button.
  static Future<void> show(
    BuildContext context, {
    int initialTabIndex = 0,
  }) async {
    HapticFeedback.lightImpact();
    await Navigator.of(context).push(
      StageSharedTransitionRoute(
        page: InteractiveInstructionsScreen(initialTabIndex: initialTabIndex),
      ),
    );
  }

  /// Checks `SharedPreferences` and automatically launches the interactive
  /// Story Reel on first run if the player hasn't seen it yet.
  static Future<void> maybeShowOnFirstLaunch(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final alreadySeen =
          prefs.getBool(kHasSeenInteractiveInstructionsPrefKey) ?? false;
      if (!alreadySeen && context.mounted) {
        await prefs.setBool(kHasSeenInteractiveInstructionsPrefKey, true);
        if (context.mounted) {
          await show(context);
        }
      }
    } catch (_) {}
  }

  @override
  State<InteractiveInstructionsScreen> createState() =>
      _InteractiveInstructionsScreenState();
}

class _InteractiveInstructionsScreenState
    extends State<InteractiveInstructionsScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final ScrollController _tabBarScrollController;
  late final AnimationController _pulseController;
  late int _currentIndex;

  // Interactive mini-sandbox state on each slide
  int _demoCountdown = 10;
  double _demoPeerRating = 9.0;
  int _demoSocialReactions = 12;
  bool _demoDuetLeadBActive = false;
  bool _demoStoneFacedIntact = true;
  int _demoBlockbusterAct = 1;
  int _demoSpeakeasySpiceTier = 3;

  @override
  void initState() {
    super.initState();
    _currentIndex =
        widget.initialTabIndex.clamp(0, kInstructionStorySlides.length - 1);
    _pageController = PageController(
      initialPage: _currentIndex,
      viewportFraction: 1.0,
    );
    _tabBarScrollController = ScrollController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _tabBarScrollController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _markSeenAndClose() async {
    HapticFeedback.mediumImpact();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kHasSeenInteractiveInstructionsPrefKey, true);
    } catch (_) {}
    if (widget.onCompleted != null) {
      widget.onCompleted!();
    }
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _goToSlide(int index) {
    final target = index.clamp(0, kInstructionStorySlides.length - 1);
    HapticFeedback.selectionClick();
    SoundstageAudioController.instance.playClapperboardSnap();
    setState(() => _currentIndex = target);
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  void _launchModeFromRulebook(int modeIndex) {
    HapticFeedback.heavyImpact();
    SoundstageAudioController.instance.playClapperboardSnap();
    final cfg = GameSettingsModal.latestConfig;

    switch (modeIndex) {
      case 0: // Escalade Arrival & Unified Settings Hub
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const StudioSettingsScreen(),
          ),
        );
        break;
      case 1: // Soundstage, Pre-Take Check & Tri-Modal Judging
        GameSettingsModal.latestConfig = cfg.copyWith(
          screenTestDuetMode: false,
          stoneFacedNoLaughHazard: false,
          threeActBlockbusterTournament: false,
          lifeIsImprovMode: false,
        );
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const LobbyMatchmakingScreen(startInJoinMode: false),
          ),
        );
        break;
      case 2: // Story Mode (35 Episodes) & Quick Play
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const StoryHubScreen(),
          ),
        );
        break;
      case 3: // Daily Call Sheet, Working Actor Streak & 24K Skill Radar
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const DailyCallSheetScreen(),
          ),
        );
        break;
      case 4: // Zero-Token Acting Warm-Up Dojo
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const ActingWarmupDojoScreen(),
          ),
        );
        break;
      case 5: // Multiplayer, Deep Links, Director's Twist Cards & Superlatives
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const LobbyMatchmakingScreen(startInJoinMode: false),
          ),
        );
        break;
      case 6: // Custom Scene Studio / Writer's Room (+ 9:16 Reels & 18+)
        Navigator.of(context).pushReplacement(
          StageSharedTransitionRoute(
            page: const CustomSceneStudioScreen(initialTabIndex: 0),
          ),
        );
        break;
      default:
        _markSeenAndClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentSlide = kInstructionStorySlides[_currentIndex];

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Animated 35mm spotlight backdrop
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              return CustomPaint(
                painter: _InstructionsMarqueeBackdropPainter(
                  progress: _pulseController.value,
                  activeAccent: currentSlide.neonAccent,
                ),
              );
            },
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMoviolaSprocketHeader(currentSlide),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: StudioQuickJumpBar(
                    compact: true,
                    activeId: _currentIndex <= 2
                        ? 'solo_story'
                        : (_currentIndex == 3 || _currentIndex == 4
                            ? 'dojo_daily'
                            : (_currentIndex == 5 ? 'party_duets' : 'studio_18')),
                    items: <StudioQuickJumpItem>[
                      StudioQuickJumpItem(
                        id: 'solo_story',
                        label: 'Limo & Stage',
                        icon: Icons.movie_filter_rounded,
                        accentColor: const Color(0xFFFFD700),
                        onTap: () => _goToSlide(0),
                      ),
                      StudioQuickJumpItem(
                        id: 'dojo_daily',
                        label: 'Daily & Dojo',
                        icon: Icons.fitness_center_rounded,
                        accentColor: const Color(0xFF10B981),
                        onTap: () => _goToSlide(3),
                      ),
                      StudioQuickJumpItem(
                        id: 'party_duets',
                        label: 'Twists & Party',
                        icon: Icons.groups_3_rounded,
                        accentColor: const Color(0xFF0CB6D4),
                        onTap: () => _goToSlide(5),
                      ),
                      StudioQuickJumpItem(
                        id: 'studio_18',
                        label: 'Studio & 18+',
                        icon: Icons.movie_edit,
                        accentColor: const Color(0xFFE11342),
                        onTap: () => _goToSlide(6),
                      ),
                    ],
                  ),
                ),
                _buildModeSelectorTabBar(),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    physics: const PageScrollPhysics(),
                    itemCount: kInstructionStorySlides.length,
                    onPageChanged: (idx) {
                      HapticFeedback.selectionClick();
                      setState(() => _currentIndex = idx);
                    },
                    itemBuilder: (context, index) {
                      final slide = kInstructionStorySlides[index];
                      return _buildScrollableModeRulebookPage(slide, index);
                    },
                  ),
                ),
                _buildBottomStoryControls(currentSlide),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMoviolaSprocketHeader(InstructionStorySlide currentSlide) {
    final timecodeSec = ((_currentIndex + 1) * 12).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: const BoxDecoration(
        color: Color(0xEB07090E),
        border: Border(
          bottom: BorderSide(color: Color(0xFF1E293B), width: 1.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 35mm Film Sprocket Strip
          Row(
            children: List.generate(14, (i) {
              return Expanded(
                child: Container(
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == (_currentIndex * 2)
                        ? currentSlide.neonAccent
                        : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: currentSlide.neonAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: currentSlide.neonAccent.withValues(alpha: 0.8),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.movie_edit,
                      size: 14,
                      color: currentSlide.neonAccent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'MOVIOLA REEL 0${_currentIndex + 1}/0${kInstructionStorySlides.length} · TC 00:01:$timecodeSec:24',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: currentSlide.neonAccent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'DIRECTOR\'S EDITING BAY & RULEBOOK',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 20,
                      letterSpacing: 1.5,
                      color: const Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFF5DEB3),
                  backgroundColor: const Color(0xFF121826),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                    side: const BorderSide(color: Color(0xFF334155)),
                  ),
                ),
                onPressed: _markSeenAndClose,
                icon: const Icon(Icons.close_rounded, size: 15),
                label: const Text(
                  'EXIT',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelectorTabBar() {
    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: Color(0xFF0B0E17),
        border: Border(
          bottom: BorderSide(color: Color(0xFF1E293B), width: 1.2),
        ),
      ),
      child: ListView.separated(
        controller: _tabBarScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        itemCount: kInstructionStorySlides.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final slide = kInstructionStorySlides[index];
          final isSelected = index == _currentIndex;
          return GestureDetector(
            onTap: () => _goToSlide(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? slide.neonAccent.withValues(alpha: 0.22)
                    : const Color(0xFF121826),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSelected
                      ? slide.neonAccent
                      : const Color(0xFF334155),
                  width: isSelected ? 1.8 : 1.0,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                slide.tabPillLabel,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScrollableModeRulebookPage(
    InstructionStorySlide slide,
    int index,
  ) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF151C2C),
              Color(0xFF0B0E17),
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: slide.neonAccent.withValues(alpha: 0.8),
            width: 2.0,
          ),
          boxShadow: [
            const BoxShadow(
              color: Color(0xFF05070B),
              offset: Offset(0, 8),
              blurRadius: 16,
            ),
            BoxShadow(
              color: slide.neonAccent.withValues(alpha: 0.16),
              blurRadius: 24,
              spreadRadius: 1,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Diagonal Hollywood Clapperboard Stripe Bar
            SizedBox(
              height: 18,
              child: CustomPaint(
                painter: _ClapperStripeHeaderPainter(
                  accentColor: slide.neonAccent,
                ),
              ),
            ),
            // 2.5D Animated Mode Banner Artwork
            _build25DModeArtworkBanner(index, slide),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top metadata row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: slide.neonAccent.withValues(alpha: 0.16),
                          border: Border.all(
                            color: slide.neonAccent,
                            width: 1.5,
                          ),
                        ),
                        child: Icon(
                          slide.heroIcon,
                          size: 22,
                          color: slide.neonAccent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              slide.badgeLabel,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                                color: slide.neonAccent,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              slide.title,
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    slide.subtitle,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.42,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildPerforatedTicketDivider(slide.neonAccent),
                  const SizedBox(height: 14),

                  // Step-by-Step Highlight Cards
                  const Text(
                    '📋 STEP-BY-STEP SOUNDSTAGE PROTOCOL',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...slide.points.map(
                    (pt) => _buildHighlightRow(
                      point: pt,
                      accent: slide.neonAccent,
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Structured Rules & Multipliers Table
                  if (slide.rulesTable.isNotEmpty) ...[
                    const Text(
                      '📊 OFFICIAL RULES, WEIGHTS & MULTIPLIER TABLE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildStructuredRulesTable(slide),
                    const SizedBox(height: 14),
                  ],

                  // Interactive Mini-Sandbox
                  const Text(
                    '🎛️ INTERACTIVE EDITING BAY SANDBOX',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildInteractiveSlideSandbox(index, slide),
                  const SizedBox(height: 16),

                  // 🚀 TRY THIS MODE NOW Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: slide.neonAccent,
                        foregroundColor: const Color(0xFF07090E),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _launchModeFromRulebook(index),
                      icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          slide.tryModeButtonLabel,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _build25DModeArtworkBanner(int index, InstructionStorySlide slide) {
    return Container(
      height: 118,
      decoration: BoxDecoration(
        color: const Color(0xFF07090E),
        border: Border(
          bottom: BorderSide(
            color: slide.neonAccent.withValues(alpha: 0.45),
            width: 1.2,
          ),
        ),
      ),
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, _) {
          final phase = _pulseController.value * math.pi * 2;
          switch (index) {
            case 2: // Screen Test Duet
              return Row(
                children: [
                  SizedBox(
                    width: 150,
                    height: 118,
                    child: DuetRivalsSplitPortraitRig(phase: phase),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text(
                            'DUET RIVALS STAGE RIG · 60FPS',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0CB6D4),
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Lead A (Gold) vs. Lead B (Cyan) Split-Screen Viewfinder + AI Co-Star TTS Voice Delivery.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            case 5: // 18+ Speakeasy & Life Is Improv
              return Row(
                children: [
                  SizedBox(
                    width: 120,
                    height: 118,
                    child: UndercoverSpeakeasyImproviserRig(phase: phase),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text(
                            'UNDERCOVER IMPROVISER RIG',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFA855F7),
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '60 Uncensored Rated-R / TV-MA Scenes + 3D Matrix4 Confidential Dossier Flip.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            case 6: // Daily Cattle Call & Cutting Room
              return Row(
                children: [
                  SizedBox(
                    width: 120,
                    height: 118,
                    child: RuthlessCastingDirectorRig(phase: phase),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text(
                            'RUTHLESS CASTING DIRECTOR RIG',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFD700),
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Judge 5 Reels on The Cutting Room Floor for +2 Free AI Telemetrics Tokens daily.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            default:
              return Row(
                children: [
                  SizedBox(
                    width: 130,
                    height: 118,
                    child: index.isEven
                        ? LeftFlankPaparazziDuoRig(
                            phase: phase,
                            frenzyIntensity: 0.4,
                          )
                        : RightFlankVipEntourageRig(
                            phase: phase,
                            frenzyIntensity: 0.4,
                          ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'MOVIOLA STAGE PREVIEW · MODE 0${index + 1}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: slide.neonAccent,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            slide.interactiveTip,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
          }
        },
      ),
    );
  }

  Widget _buildStructuredRulesTable(InstructionStorySlide slide) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF080B12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: slide.neonAccent.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: slide.neonAccent.withValues(alpha: 0.14),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    'PHASE / METRIC',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: slide.neonAccent,
                    ),
                  ),
                ),
                const Expanded(
                  flex: 5,
                  child: Text(
                    'MECHANICS & CUE',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
                const Expanded(
                  flex: 3,
                  child: Text(
                    'WEIGHT / BONUS',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...slide.rulesTable.asMap().entries.map((entry) {
            final idx = entry.key;
            final row = entry.value;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: idx.isEven
                    ? const Color(0xFF0B0F19)
                    : const Color(0xFF070A10),
                border: Border(
                  top: BorderSide(
                    color: const Color(0xFF1E293B).withValues(alpha: 0.7),
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      row.phaseOrMetric,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 5,
                    child: Text(
                      row.mechanicsAndCue,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: Text(
                      row.multiplierOrWeight,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: slide.neonAccent,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildPerforatedTicketDivider(Color accent) {
    return Row(
      children: List.generate(24, (i) {
        return Expanded(
          child: Container(
            height: 1.5,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            color: i.isEven
                ? accent.withValues(alpha: 0.45)
                : Colors.transparent,
          ),
        );
      }),
    );
  }

  Widget _buildHighlightRow({
    required InstructionHighlightPoint point,
    required Color accent,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF131926),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(point.icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.heading,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  point.detail,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.38,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Provides a tactile, interactive mini-widget on each slide so users can
  /// play with the concept instead of just reading text.
  Widget _buildInteractiveSlideSandbox(
    int index,
    InstructionStorySlide slide,
  ) {
    switch (index) {
      case 0:
        return GestureDetector(
          onTap: () {
            HapticFeedback.mediumImpact();
            setState(() {
              _demoCountdown = _demoCountdown <= 1 ? 10 : _demoCountdown - 1;
            });
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF090D15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: slide.neonAccent.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: slide.neonAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '00:${_demoCountdown.toString().padLeft(2, '0')}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: slide.neonAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Teleprompter Preview: "All those moments will be lost in time, like tears in rain..." (Tap to step countdown)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case 1:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF090D15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: slide.neonAccent.withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TEST PEER RATING SLIDER (1–10)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  Text(
                    '${_demoPeerRating.toStringAsFixed(0)} / 10 ★ (${(_demoPeerRating * 10).toStringAsFixed(0)} PTS)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: slide.neonAccent,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _demoPeerRating,
                min: 1,
                max: 10,
                divisions: 9,
                activeColor: slide.neonAccent,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  setState(() => _demoPeerRating = value);
                },
              ),
            ],
          ),
        );
      case 2:
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _demoDuetLeadBActive = !_demoDuetLeadBActive);
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF090D15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: slide.neonAccent.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: !_demoDuetLeadBActive
                          ? const Color(0x33F5DEB3)
                          : const Color(0xFF07090E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFF5DEB3)),
                    ),
                    child: const Text(
                      'LEAD A (GOLD)\n"Swear to me you burned the call sheet!"',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _demoDuetLeadBActive
                          ? const Color(0x330CB6D4)
                          : const Color(0xFF07090E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF0CB6D4)),
                    ),
                    child: const Text(
                      'LEAD B (CYAN · AI TTS)\n"I didn\'t burn it—I sold it to TMZ!"',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case 3:
        return GestureDetector(
          onTap: () {
            HapticFeedback.heavyImpact();
            setState(() => _demoStoneFacedIntact = !_demoStoneFacedIntact);
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF090D15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _demoStoneFacedIntact
                    ? const Color(0xFF10B981)
                    : const Color(0xFFE11D48),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    _demoStoneFacedIntact
                        ? '🗿 DEADPAN LOCK INTACT · 1.20x MULTIPLIER ACTIVE'
                        : '🚨 CHARACTER BROKEN (-15 PTS SMIRK PENALTY)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: _demoStoneFacedIntact
                          ? const Color(0xFF10B981)
                          : const Color(0xFFE11D48),
                    ),
                  ),
                ),
                const Text(
                  'TAP TO TEST',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        );
      case 4:
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _demoBlockbusterAct = (_demoBlockbusterAct % 3) + 1;
            });
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF090D15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: slide.neonAccent.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMiniMetricPill(
                  'ACT I',
                  _demoBlockbusterAct == 1 ? 'ACTIVE (1.0x)' : '1.0x',
                  const Color(0xFF0CB6D4),
                ),
                _buildMiniMetricPill(
                  'ACT II',
                  _demoBlockbusterAct == 2 ? 'ACTIVE (+TWIST)' : '+5.0 TWIST',
                  const Color(0xFFF59E0B),
                ),
                _buildMiniMetricPill(
                  'ACT III',
                  _demoBlockbusterAct == 3 ? 'CLIMAX (1.5x)' : '1.5x CLIMAX',
                  const Color(0xFFFFD700),
                ),
              ],
            ),
          ),
        );
      case 5:
        return GestureDetector(
          onTap: () {
            HapticFeedback.mediumImpact();
            setState(() {
              _demoSpeakeasySpiceTier = (_demoSpeakeasySpiceTier % 3) + 1;
            });
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF090D15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: slide.neonAccent.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    _demoSpeakeasySpiceTier == 1
                        ? '🔥 TIER 1: MESSY HOOKUPS & RAUNCHY COMEDY [1.15x]'
                        : (_demoSpeakeasySpiceTier == 2
                            ? '💋 TIER 2: BEDROOM WALK-INS & NOIR [1.25x]'
                            : '🧨 TIER 3: UNHINGED TV-MA MELTDOWNS [1.35x]'),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: slide.neonAccent,
                    ),
                  ),
                ),
                const Text(
                  'TAP TIER',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        );
      default:
        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() => _demoSocialReactions += 5);
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF090D15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: slide.neonAccent.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'CROWD REACTIONS: $_demoSocialReactions FIRES 🔥 (5/5 = +2 TOKENS)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: slide.neonAccent,
                  ),
                ),
                const Text(
                  'TAP +5',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }

  Widget _buildMiniMetricPill(String label, String score, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 9.5,
            color: Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          score,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomStoryControls(InstructionStorySlide currentSlide) {
    final bool isFinalSlide =
        _currentIndex == kInstructionStorySlides.length - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: Color(0xF207090E),
        border: Border(
          top: BorderSide(color: Color(0xFF1E293B), width: 1.2),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dot indicator row
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(kInstructionStorySlides.length, (i) {
              final active = i == _currentIndex;
              final dotColor = kInstructionStorySlides[i].neonAccent;
              return GestureDetector(
                onTap: () => _goToSlide(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  height: 7,
                  width: active ? 24 : 7,
                  decoration: BoxDecoration(
                    color: active ? dotColor : const Color(0xFF334155),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (_currentIndex > 0) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: Color(0xFF334155)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () => _goToSlide(_currentIndex - 1),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 14),
                  label: const Text('PREV MODE'),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: currentSlide.neonAccent,
                    foregroundColor: const Color(0xFF07090E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isFinalSlide
                      ? _markSeenAndClose
                      : () => _goToSlide(_currentIndex + 1),
                  icon: Icon(
                    isFinalSlide
                        ? Icons.curtains_closed_rounded
                        : Icons.arrow_forward_rounded,
                    size: 18,
                  ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      isFinalSlide
                          ? 'BACK TO RED CARPET'
                          : 'NEXT MODE (${_currentIndex + 1}/${kInstructionStorySlides.length})',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClapperStripeHeaderPainter extends CustomPainter {
  final Color accentColor;

  const _ClapperStripeHeaderPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFF06080D);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final stripePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.88)
      ..style = PaintingStyle.fill;

    const double stripeWidth = 22.0;
    const double slant = 14.0;
    for (double x = -size.height;
        x < size.width + size.height;
        x += stripeWidth * 2) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripeWidth, size.height)
        ..lineTo(x + stripeWidth + slant, 0)
        ..lineTo(x + slant, 0)
        ..close();
      canvas.drawPath(path, stripePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ClapperStripeHeaderPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}

class _InstructionsMarqueeBackdropPainter extends CustomPainter {
  final double progress;
  final Color activeAccent;

  const _InstructionsMarqueeBackdropPainter({
    required this.progress,
    required this.activeAccent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgRect = Offset.zero & size;
    final velvetPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0.0, -0.55),
        radius: 1.35,
        colors: [
          Color(0xFF520002),
          Color(0xFF1A050A),
          Color(0xFF07090E),
        ],
        stops: [0.0, 0.48, 1.0],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, velvetPaint);

    final angle = progress * 2 * math.pi;
    final primaryCenter = Offset(
      size.width * (0.5 + 0.25 * math.cos(angle)),
      size.height * (0.28 + 0.12 * math.sin(angle)),
    );
    final secondaryCenter = Offset(
      size.width * (0.5 - 0.28 * math.sin(angle)),
      size.height * (0.76 + 0.1 * math.cos(angle)),
    );

    final primaryPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFF5DEB3).withValues(alpha: 0.20),
          activeAccent.withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: primaryCenter, radius: size.width * 0.65),
      );
    canvas.drawCircle(primaryCenter, size.width * 0.65, primaryPaint);

    final secondaryPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF520002).withValues(alpha: 0.35),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: secondaryCenter, radius: size.width * 0.55),
      );
    canvas.drawCircle(secondaryCenter, size.width * 0.55, secondaryPaint);
  }

  @override
  bool shouldRepaint(
          covariant _InstructionsMarqueeBackdropPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeAccent != activeAccent;
}
