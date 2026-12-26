import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'lobby.dart';
import 'webrtc_manager.dart';
import 'late_night_vault.dart';
import 'offline_manager.dart';
import 'match_history_screen.dart';
import 'ui/interactive_instructions.dart';
import 'ui/game_settings_modal.dart';
import 'ui/scene_vault_screen.dart';
import 'ui/transitions.dart';
import 'ui/soundstage_audio_controller.dart';
import 'social/cutting_room_feed.dart';
import 'auth/auth_service.dart';
import 'auth/login_screen.dart';
import 'auth/nda_tester_gate.dart';
import 'profile/actor_profile_screen.dart';
import 'monetization/payment_dashboard_screen.dart';
import 'services/hardware_profile_service.dart';
import 'services/system_health_service.dart';
import 'ui/system_health_table.dart';
import 'ui/founder_command_dashboard.dart';
import 'platform/cross_platform_runtime.dart';
import 'platform/pending_room_invite_controller.dart';
import 'story/daily_call_sheet_screen.dart';
import 'story/dashboard_solo_hub_cards.dart';
import 'story/living_media_card.dart';
import 'story/story_asset_registry.dart';
import 'dojo/acting_warmup_dojo_screen.dart';
import 'ui/crisp_cinema_backdrop.dart';
import 'ui/escalade_vip_dashboard.dart';
import 'ui/mode_setup_config.dart';
import 'ui/mode_setup_deck_screen.dart';
import 'ui/studio_quick_jump_bar.dart';
import 'multiplayer/studio_lot_directory_sheet.dart';
import 'multiplayer/studio_lot_presence_service.dart';
import 'multiplayer/universal_step_ack_engine.dart';

export 'ui/brand_logo.dart';
export 'ui/escalade_vip_dashboard.dart';
export 'ui/living_25d_animation_engine.dart';

/// Active focus zone inside Dashboard 2 ("THE RED CARPET PREMIERE LOT").
enum RedCarpetZone {
  all,
  singlePlayer,
  multiplayer,
  invites,
}

/// Represents a neon movie ticket entry inside the Scene Vault & Soundstage Hub.
class MarqueeTicketSpec {
  final SceneCategory category;
  final String ticketCode;
  final String title;
  final String subtitle;
  final String spotlightFilm;
  final Color neonColor;
  final IconData icon;

  const MarqueeTicketSpec({
    required this.category,
    required this.ticketCode,
    required this.title,
    required this.subtitle,
    required this.spotlightFilm,
    required this.neonColor,
    required this.icon,
  });
}

const List<MarqueeTicketSpec> kSceneVaultTickets = [
  MarqueeTicketSpec(
    category: SceneCategory.era1970To1999,
    ticketCode: 'REEL 70–99',
    title: 'Eras: 1970–1999',
    subtitle: 'New Hollywood & Silver Screen Icons',
    spotlightFilm: 'The Godfather · Taxi Driver · Pulp Fiction',
    neonColor: Color(0xFFF59E0B),
    icon: Icons.movie_filter_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.era2000To2026,
    ticketCode: 'REEL 00–26',
    title: 'Eras: 2000–2026',
    subtitle: 'Modern Prestige & High-Voltage Cinema',
    spotlightFilm: 'The Dark Knight · Whiplash · Hidden Figures',
    neonColor: Color(0xFF06B6D4),
    icon: Icons.auto_awesome_motion_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.awardsBestActor,
    ticketCode: 'OSCAR · LEAD',
    title: 'Awards: Best Actor',
    subtitle: 'Tour-de-Force Leading Monologues',
    spotlightFilm: 'There Will Be Blood · Training Day · Oppenheimer',
    neonColor: Color(0xFFA855F7),
    icon: Icons.emoji_events_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.awardsBestActress,
    ticketCode: 'OSCAR · ICON',
    title: 'Awards: Best Actress',
    subtitle: 'Raw Psychological Power & Precision',
    spotlightFilm: 'Silence of the Lambs · Misery · Black Swan',
    neonColor: Color(0xFFEC4899),
    icon: Icons.stars_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.awardsBestSupportingActor,
    ticketCode: 'SCENE STEALER',
    title: 'Awards: Best Supporting',
    subtitle: 'Unforgettable High-Impact Turns',
    spotlightFilm: 'Good Will Hunting · Glengarry Glen Ross · Django',
    neonColor: Color(0xFF22D3EE),
    icon: Icons.theater_comedy_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.awardsBestVillain,
    ticketCode: 'ANTAGONIST',
    title: 'Awards: Best Villain',
    subtitle: 'Cold Fatalism & Commanding Menace',
    spotlightFilm: 'No Country for Old Men · Wall Street · Few Good Men',
    neonColor: Color(0xFFF43F5E),
    icon: Icons.whatshot_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.awardsEmmyVault,
    ticketCode: 'PRESTIGE TV',
    title: 'Awards: Emmy Vault',
    subtitle: 'Peak Television Finale Showdowns',
    spotlightFilm: 'Breaking Bad · Succession · The Bear · The Sopranos',
    neonColor: Color(0xFFFBBF24),
    icon: Icons.live_tv_outlined,
  ),
  MarqueeTicketSpec(
    category: SceneCategory.specialtyCultClassics,
    ticketCode: 'MIDNIGHT REEL',
    title: 'Specialty: Cult Classics',
    subtitle: 'Late-Show Quotables & Underground Legends',
    spotlightFilm: 'Rocky Horror · The Big Lebowski · Fight Club',
    neonColor: Color(0xFFC084FC),
    icon: Icons.bolt_outlined,
  ),
];

/// Dashboard Cards 3–7 use [DashboardMediaRegistry] (exact committed disk
/// paths in `assets/dashboard/loops/`, with cohesive Midnight Premiere fallback
/// on Card 7 Instructions). Cards 1 & 2 use [StoryAssetRegistry.storyDoorCard]
/// and [StoryAssetRegistry.quickPlayCard].

/// Decluttered "Midnight Premiere & 24K Gold" Home Dashboard.
///
/// Houses ONLY:
/// - Ultra-clean Top Bar: Glowing System Status LED (`48s` auto-refresh, 5s auto-fade),
///   `@HANDLE · RANK`, `AI TOKENS` pill, and Founder-only `👑 FOUNDER TECH` pill.
/// - Clean `ACT LIKE IT` marquee crest.
/// - Exactly 7 Animated Cards (`LivingMediaCard` with auto-hardware loop budgets):
///   1. Single-Player Story Mode
///   2. Quick Play & Couch Pass-and-Play (2–8 Actors)
///   3. Multiplayer Soundstage (6-Digit Rooms, Duets, Tournaments, Daily Cattle Call,
///      Scene Vault, 18+ Midnight Speakeasy, Cutting Room Floor, Trophy Vault)
///   4. Dressing Room (Avatar, Wardrobe, Career Profile, 5s Face & 5s Voice Calibration,
///      "Custom Character Studio · Coming Soon")
///   5. VIP Box Office (Paywall Placeholders, Promo Code Redemption, AI Tokens)
///   6. Settings (ALL Audio Mixer Controls, 5s Face & 5s Voice Calibration, Auto-Hardware
///      Profile, Clean Broadcast Mode, Legal/Privacy)
///   7. Instructions (Interactive Rules Matrix)
class LivingMarqueeDashboardScreen extends StatefulWidget {
  const LivingMarqueeDashboardScreen({
    super.key,
    this.initialZone = RedCarpetZone.all,
    this.initialQuickAction,
  });

  final RedCarpetZone initialZone;
  final String? initialQuickAction;

  @override
  State<LivingMarqueeDashboardScreen> createState() =>
      _LivingMarqueeDashboardScreenState();
}

class _LivingMarqueeDashboardScreenState
    extends State<LivingMarqueeDashboardScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _spotlightController;
  late final AnimationController _frenzyBurstController;
  late final AnimationController _marqueeTickerController;
  late final ScrollController _redCarpetScrollController;

  late RedCarpetZone _activeZone;
  final TextEditingController _quickInviteCodeController =
      TextEditingController();

  double _redCarpetScrollOffset = 0.0;
  double _redCarpetScrollVelocity = 0.0;
  int _lastStanchionTickIndex = 0;
  Offset? _activeTouchPosition;
  String? _savedActiveRoomCode;
  String? _detectedClipboardCode;
  int _telemetricsTokens = 25;
  bool _routingForcedLogout = false;

  static const List<String> _liveMarqueeFeedItems = [
    'STAGE SPOTLIGHT · "PARK BENCH BOX OF MYSTERY SNACKS" — QUICK PLAY FAVORITE',
    'PREMIERE SHOWCASE · "MIDNIGHT JAZZ TEMPO BREAKDOWN" — STUDIO VOCAL & EXPRESSION TEST',
    'AI DIRECTOR · 100% MULTIMODAL TELEMETRICS EVALUATING MICRO-EXPRESSIONS & VOCAL PROSODY',
    'STORY MODE · SEASON 1 "HOLLYWOOD RISE" · 35 BRANCHING EPISODES + 4 ENDINGS',
    'SCENE VAULT · "DON OF THE VELVET ROOM" & "NEON ALLEY ROOFTOP ULTIMATUM" READY ON SET',
    'COUCH PASS & PLAY · 2–8 LOCAL ACTORS · PASS-THE-PHONE AI SHOWDOWNS LIVE NOW',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _spotlightController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();

    _frenzyBurstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _marqueeTickerController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    )..repeat();

    _redCarpetScrollController = ScrollController()
      ..addListener(_onRedCarpetScroll);

    SoundstageAudioController.instance.onPaparazziFlashVisual = () {
      if (mounted && !_frenzyBurstController.isAnimating) {
        _frenzyBurstController.forward(from: 0.0);
      }
    };

    unawaited(HardwareProfileService.instance.ensureInitialized());
    SystemHealthService.instance.startAutoRefresh();
    AuthService.instance.startForceLogoutMonitor();
    AuthService.instance.addListener(_handleAuthStateChanged);

    OfflineManager.instance.ensureInitialized().then((_) {
      if (mounted) setState(() {});
      unawaited(SystemHealthService.instance.refreshHealthChecks());
    });

    _activeZone = widget.initialZone;
    UniversalStepAckBus.instance.clearSession(preserveCurrentBanner: true);
    _refreshDashboardState();

    if (widget.initialQuickAction != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.initialQuickAction == 'daily_call') {
          _openDailyCallSheetModal();
        } else if (widget.initialQuickAction == 'warmup_dojo') {
          _openWarmupDojoModal();
        }
      });
    }
  }

  void _handleAuthStateChanged() {
    if (!mounted || _routingForcedLogout) return;
    final auth = AuthService.instance;
    if (!auth.isAuthenticated && auth.forcedSignOutNotice != null) {
      _routingForcedLogout = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => const LivingMarqueeLoginScreen(),
          ),
          (_) => false,
        );
      });
    }
  }

  static const Set<String> _kIgnoredPlaceholderRoomCodes = <String>{
    '123456',
    '000000',
    '999999',
    '111111',
    '654321',
  };
  static final Set<String> _dismissedClipboardCodes = <String>{};

  static String? _extractGenuineClipboardRoomCode(String rawText) {
    final String trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;
    final String lower = trimmed.toLowerCase();
    final bool looksLikeInviteLinkOrPrompt = lower.contains('act-like-it') ||
        lower.contains('/room/') ||
        lower.contains('room=') ||
        lower.contains('room #') ||
        lower.contains('invite');
    final RegExp exactSixDigits = RegExp(r'^[0-9]{6}$');
    String? candidate;
    if (exactSixDigits.hasMatch(trimmed)) {
      candidate = trimmed;
    } else if (looksLikeInviteLinkOrPrompt) {
      final RegExpMatch? match = RegExp(r'(?<![0-9])([0-9]{6})(?![0-9])')
          .firstMatch(trimmed);
      candidate = match?.group(1);
    }
    if (candidate == null ||
        _kIgnoredPlaceholderRoomCodes.contains(candidate) ||
        _dismissedClipboardCodes.contains(candidate)) {
      return null;
    }
    return candidate;
  }

  Future<void> _refreshDashboardState() async {
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.redCarpetDashboard,
      ),
    );
    final activeCode = await LobbyRealtimeManager.loadActiveRoomSession();
    final tokens = await LobbyRealtimeManager.loadTelemetricsTokens();
    String? clipCode;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text ?? '';
      clipCode = _extractGenuineClipboardRoomCode(raw);
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _savedActiveRoomCode = activeCode;
      _detectedClipboardCode = clipCode;
      _telemetricsTokens = tokens;
    });

    final pendingInviteRoom = CrossPlatformRuntime.peekPendingRoomCode();
    if (pendingInviteRoom != null && pendingInviteRoom.length == 6) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (CrossPlatformRuntime.peekPendingRoomCode() == null) return;
        unawaited(
          BespokeTransitionEngine.navigate(
            context: context,
            type: BespokeTransitionType.spotlightSweep,
            destination: const LobbyMatchmakingScreen(startInJoinMode: true),
          ),
        );
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(SystemHealthService.instance.refreshHealthChecks());
      _refreshDashboardState();
    }
  }

  void _onRedCarpetScroll() {
    if (!mounted || !_redCarpetScrollController.hasClients) return;
    final nextOffset = _redCarpetScrollController.offset;
    final delta = (nextOffset - _redCarpetScrollOffset).abs();

    final stanchionIndex = (nextOffset / 96.0).floor();
    if (stanchionIndex != _lastStanchionTickIndex && nextOffset > 0) {
      _lastStanchionTickIndex = stanchionIndex;
      HapticFeedback.selectionClick();
    }

    setState(() {
      _redCarpetScrollVelocity = delta.clamp(0.0, 48.0).toDouble();
      _redCarpetScrollOffset = nextOffset;
    });
  }

  void _triggerPaparazziFrenzy() {
    HapticFeedback.heavyImpact();
    unawaited(
      SoundstageAudioController.instance.playSfx(
        SoundstageSfx.paparazziShutterFlash,
      ),
    );
    _frenzyBurstController.forward(from: 0.0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AuthService.instance.removeListener(_handleAuthStateChanged);
    _redCarpetScrollController.removeListener(_onRedCarpetScroll);
    _redCarpetScrollController.dispose();
    _spotlightController.dispose();
    _frenzyBurstController.dispose();
    _marqueeTickerController.dispose();
    _quickInviteCodeController.dispose();
    super.dispose();
  }

  void _returnToEscaladeArrival() {
    HapticFeedback.lightImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    unawaited(
      BespokeTransitionEngine.navigateReplacement<void>(
        context: context,
        type: BespokeTransitionType.crimsonVelvetCurtain,
        destination: const EscaladeVipDashboardScreen(),
      ),
    );
  }

  Future<void> _openDailyCallSheetModal() async {
    HapticFeedback.mediumImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    await _navigateWithTransition(
      type: BespokeTransitionType.toDailyCall,
      destination: const DailyCallSheetScreen(),
    );
  }

  Future<void> _openWarmupDojoModal() async {
    HapticFeedback.mediumImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    await _navigateWithTransition(
      type: BespokeTransitionType.toWarmupDojo,
      destination: const ActingWarmupDojoScreen(),
    );
  }

  Widget _buildInvitesQuickCommandTray() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xEB0A2230), Color(0xEB150B18)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF0CB6D4), width: 1.8),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF0CB6D4).withValues(alpha: 0.24),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.confirmation_num_rounded,
                color: Color(0xFF0CB6D4),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'VIP INVITES · 6-DIGIT ROOM AIRLOCK & SHARE',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 20,
                      letterSpacing: 1.4,
                      color: const Color(0xFFFFD700),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0CB6D4),
                    foregroundColor: const Color(0xFF07090E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => _navigateWithTransition(
                    type: BespokeTransitionType.soundstageDoorSlam,
                    destination: const LobbyMatchmakingScreen(
                      startInJoinMode: true,
                    ),
                  ),
                  icon: const Icon(Icons.meeting_room_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'JOIN 6-DIGIT ROOM',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    StudioLotDirectorySheet.open(context);
                  },
                  icon: const Icon(Icons.public_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'LIVE ACTORS & INVITE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFFD700),
              side: const BorderSide(color: Color(0xCCFFD700), width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
            onPressed: () async {
              final code = _savedActiveRoomCode ??
                  LobbyRealtimeManager.generateSixDigitCode();
              final inviteUrl =
                  PendingRoomInviteController.buildCanonicalShareUrl(code);
              final shareText =
                  'Join my ACT LIKE IT™ Soundstage Room #$code: $inviteUrl';
              await Clipboard.setData(ClipboardData(text: inviteUrl));
              HapticFeedback.mediumImpact();
              try {
                await SharePlus.instance.share(
                  ShareParams(
                    text: shareText,
                    sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
                  ),
                );
              } catch (_) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFF0B1926),
                    content: Text(
                      'Invite link copied! Room #$code ($inviteUrl)',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Color(0xFFFFD700),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.share_rounded, size: 17),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'SHARE INVITE LINK',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _navigateWithTransition({
    required BespokeTransitionType type,
    required Widget destination,
  }) async {
    HapticFeedback.mediumImpact();
    await SoundstageAudioController.instance.playClickSfx();
    if (!mounted) return;
    await BespokeTransitionEngine.navigate(
      context: context,
      type: type,
      destination: destination,
    );
    if (mounted) {
      _refreshDashboardState();
    }
  }

  String _careerRankLabel(int careerWins) {
    if (careerWins >= 25) return 'ACADEMY LEGEND';
    if (careerWins >= 12) return 'A-LIST HEADLINER';
    if (careerWins >= 5) return 'LEADING STAR';
    if (careerWins >= 1) return 'RISING TALENT';
    return 'NEWCOMER';
  }

  Widget _buildMinimalTopBar(AuthService auth) {
    final profile = auth.currentProfile;
    final String handle = profile?.username.isNotEmpty == true
        ? '@${profile!.username.toUpperCase()}'
        : '@STUDIO_ACTOR';
    final int careerWins = OfflineManager.instance.totalCareerWins;
    final String rank = _careerRankLabel(careerWins);
    final String tokenDisplay = auth.isGodModeActive
        ? '∞'
        : '${profile?.aiTokens ?? _telemetricsTokens}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Back to Dashboard 1 (2027 Escalade VIP Arrival)
            GestureDetector(
              onTap: _returnToEscaladeArrival,
              child: Container(
                constraints: const BoxConstraints(minHeight: 38),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xEB150B0E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD700),
                    width: 1.3,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 13,
                      color: Color(0xFFFFD700),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'ESCALADE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            // Left: Minimalist Glowing System Status LED (48s refresh, 5s auto-fade)
            const SystemHealthTable(compact: true),
            const SizedBox(width: 6),
            // Center: @HANDLE · RANK (FittedBox, zero clipping)
            Expanded(
              child: GestureDetector(
                onTap: () => _navigateWithTransition(
                  type: BespokeTransitionType.velvetMirrorSlide,
                  destination: const ActorProfileScreen(),
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xD90B0F1A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0x66F5DEB3),
                      width: 1.1,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$handle · $rank',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF5DEB3),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Right: AI TOKENS pill
            GestureDetector(
              onTap: () => _navigateWithTransition(
                type: BespokeTransitionType.goldTicketFlip,
                destination: const PaymentDashboardScreen(
                  highlightProductKey: 'tokens_100',
                ),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xE614110A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD700),
                    width: 1.3,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.toll_rounded,
                      size: 14,
                      color: Color(0xFFFFD700),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$tokenDisplay TOKENS',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        // Founder-only compact Command Pill (never shown to regular users)
        if (auth.isFounderAdmin) ...[
          const SizedBox(height: 8),
          Tooltip(
            message: 'FOUNDER ADMIN',
            child: GestureDetector(
              onTap: () {
                HapticFeedback.mediumImpact();
                FounderCommandDashboard.show(context);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xEB1F1705),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD700),
                    width: 1.6,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x33FFD700),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFFFD700)),
                      ),
                      child: const Text(
                        '👑 FOUNDER TECH',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFD700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          auth.isGodModeActive
                              ? 'FOUNDER ADMIN · ∞ TOKENS · LIVE ROSTER & CONTROLS'
                              : 'FOUNDER ADMIN · SIMULATING PAYWALL · TAP TO OPEN',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFDE68A),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.shield_rounded,
                      size: 16,
                      color: Color(0xFFFFD700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAnimatedDashboardCard({
    required StoryMediaSlot slot,
    required Color accentColor,
    required IconData icon,
    required String badgeText,
    required String kicker,
    required String title,
    required String subtitle,
    required String ctaLabel,
    required VoidCallback onTap,
    double height = 210,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accentColor, width: 1.9),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: accentColor.withValues(alpha: 0.24),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: LivingMediaCard(
          slot: slot,
          borderRadius: BorderRadius.circular(18),
          accentColor: accentColor,
          fallbackIcon: icon,
          fallbackTitle: title,
          overlayChild: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD807090E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: accentColor),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.0,
                              fontWeight: FontWeight.w900,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xCC07090E),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Icon(icon, size: 17, color: accentColor),
                    ),
                  ],
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    kicker,
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF5DEB3),
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: GoogleFonts.cinzel(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: Color(0xFFCBD5E1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      ctaLabel,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF05070B),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRemainingFiveAnimatedCards(
    BuildContext context,
    AuthService auth,
  ) {
    final hw = HardwareProfileService.instance;
    final int careerWins = OfflineManager.instance.totalCareerWins;
    final String vipLabel = auth.isGodModeActive
        ? '∞ FOUNDER UNLIMITED'
        : (auth.isVipUnlimitedActive ? 'VIP PASS ACTIVE' : 'TOKEN VAULT & PASSES');

    final List<Widget> soloCards = <Widget>[
      // New Dashboard 2 Feature Loop: Acting Warm-Up Dojo
      _buildAnimatedDashboardCard(
        slot: DashboardMediaRegistry.dash2WarmupDojoSlot,
        accentColor: const Color(0xFF0CB6D4),
        icon: Icons.fitness_center_rounded,
        badgeText: 'VOCAL · FACIAL · TIMING DRILLS',
        kicker: 'SOLO TRAINING STUDIO',
        title: 'ACTING WARM-UP DOJO',
        subtitle:
            'Calibrate neutral face & voice floor, warm up emotional range, and drill projection before going live.',
        ctaLabel: 'ENTER DOJO →',
        onTap: _openWarmupDojoModal,
      ),
    ];

    final List<Widget> multiplayerAndVaultCards = <Widget>[
      // Multiplayer Soundstage
      AnimatedBuilder(
        animation: StudioLotPresenceService.instance,
        builder: (context, _) {
          final liveCount = StudioLotPresenceService.instance.onlineLiveCount;
          final badge = liveCount > 0
              ? '6-DIGIT ROOMS · DUETS · $liveCount LIVE'
              : '6-DIGIT ROOMS · DUETS · VAULT';
          return _buildAnimatedDashboardCard(
            slot: DashboardMediaRegistry.multiplayerCardSlot,
            accentColor: const Color(0xFFE11342),
            icon: Icons.live_tv_rounded,
            badgeText: badge,
            kicker: 'LIVE SOUNDSTAGE HUB',
            title: 'MULTIPLAYER SOUNDSTAGE',
            subtitle:
                '6-Digit Rooms, Duets, Tournaments, Daily Cattle Call, Scene Vault, 18+ Speakeasy & Cutting Room.',
            ctaLabel: 'ENTER SOUNDSTAGE →',
            onTap: () {
              if (_activeZone == RedCarpetZone.multiplayer) {
                ModeSetupController.instance.applyToLegacyGameSettings(
                  ModeSetupScope.multiplayer,
                );
                _navigateWithTransition(
                  type: BespokeTransitionType.spotlightSweep,
                  destination: const MultiplayerSoundstageHubScreen(),
                );
              } else {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (deckCtx) => ModeSetupDeckScreen(
                      scope: ModeSetupScope.multiplayer,
                      onEnterMode: () {
                        Navigator.of(deckCtx).pop();
                        if (!mounted) return;
                        _navigateWithTransition(
                          type: BespokeTransitionType.spotlightSweep,
                          destination: const MultiplayerSoundstageHubScreen(),
                        );
                      },
                    ),
                  ),
                );
              }
            },
          );
        },
      ),
      // Scene Vault & Custom Scene Studio (New Dashboard 2 Loop)
      _buildAnimatedDashboardCard(
        slot: DashboardMediaRegistry.dash2CustomSceneStudioSlot,
        accentColor: const Color(0xFFF59E0B),
        icon: Icons.edit_note_rounded,
        badgeText: '180+ SCRIPTS · WRITER\'S ROOM AI',
        kicker: 'CUSTOM SCENE STUDIO & VAULT',
        title: 'SCENE VAULT & WRITER\'S ROOM',
        subtitle:
            'Explore all 9 Cinema Eras & Award Reels or craft original custom parody scripts in the Writer\'s Room.',
        ctaLabel: 'OPEN WRITER\'S ROOM →',
        onTap: () => _navigateWithTransition(
          type: BespokeTransitionType.toWritersRoom,
          destination: const SceneVaultScreen(),
        ),
      ),
      // Dressing Room & Career Skill Radar Hub (New Dashboard 2 Loop)
      _buildAnimatedDashboardCard(
        slot: DashboardMediaRegistry.dash2CareerRadarHubSlot,
        accentColor: const Color(0xFFF5DEB3),
        icon: Icons.face_retouching_natural_rounded,
        badgeText: '15 ARTICULATED CAST · SKILL RADAR',
        kicker: 'DRESSING ROOM · CAREER HUB',
        title: 'DRESSING ROOM & SKILL RADAR',
        subtitle:
            '15 Articulated Avatars (incl. Ricky Banks), Wardrobe, Career Profile ($careerWins Wins) & Biometric Calibration.',
        ctaLabel: 'OPEN DRESSING ROOM →',
        onTap: () => _navigateWithTransition(
          type: BespokeTransitionType.velvetMirrorSlide,
          destination: const ActorProfileScreen(),
        ),
      ),
      // VIP Box Office
      _buildAnimatedDashboardCard(
        slot: DashboardMediaRegistry.vipBoxOfficeCardSlot,
        accentColor: const Color(0xFFFFD700),
        icon: Icons.workspace_premium_rounded,
        badgeText: vipLabel,
        kicker: 'PASSES · PROMO CODES · AI TOKENS',
        title: 'VIP BOX OFFICE',
        subtitle:
            'Redeem VIP Promo Codes, top up AI Director Tokens, and preview upcoming Studio All-Access Passes.',
        ctaLabel: 'OPEN BOX OFFICE →',
        onTap: () => _navigateWithTransition(
          type: BespokeTransitionType.goldTicketFlip,
          destination: const PaymentDashboardScreen(),
        ),
      ),
      // Unified Studio Settings Command Dashboard
      _buildAnimatedDashboardCard(
        slot: DashboardMediaRegistry.dash1SettingsSlot,
        accentColor: const Color(0xFF0CB6D4),
        icon: Icons.tune_rounded,
        badgeText: 'UNIFIED CONSOLE · ${hw.shortTierBadge} HARDWARE',
        kicker: 'AUDIO · CALIBRATION · ACCOUNT',
        title: 'SETTINGS COMMAND',
        subtitle:
            'All Studio Audio Sliders, 3-Min & 5s Biometric Calibration, Hardware Tier, Broadcast & Account Controls.',
        ctaLabel: 'OPEN SETTINGS →',
        onTap: () => _navigateWithTransition(
          type: BespokeTransitionType.limoToSettingsPartition,
          destination: const StudioSettingsScreen(),
        ),
      ),
      // Editing Bay / Instructions
      _buildAnimatedDashboardCard(
        slot: DashboardMediaRegistry.instructionsCardSlot,
        accentColor: const Color(0xFFA55577),
        icon: Icons.menu_book_rounded,
        badgeText: 'INTERACTIVE RULES MATRIX',
        kicker: 'EDITING BAY · DIRECTING GUIDE',
        title: 'HOW TO PLAY & RULES',
        subtitle:
            'Interactive Rules Matrix covering Story Mode, Quick Play, Couch Pass & Play, AI Director & Duets.',
        ctaLabel: 'OPEN EDITING BAY →',
        onTap: () => _navigateWithTransition(
          type: BespokeTransitionType.apertureShutter,
          destination: const InteractiveInstructionsScreen(),
        ),
      ),
    ];

    final List<Widget> cards;
    switch (_activeZone) {
      case RedCarpetZone.singlePlayer:
        cards = <Widget>[
          ...soloCards,
          multiplayerAndVaultCards[1], // Scene Vault
          multiplayerAndVaultCards[2], // Dressing Room & Skill Radar
          multiplayerAndVaultCards[4], // Settings
        ];
        break;
      case RedCarpetZone.multiplayer:
        cards = <Widget>[
          multiplayerAndVaultCards[0], // Multiplayer Soundstage
          multiplayerAndVaultCards[1], // Scene Vault
          multiplayerAndVaultCards[3], // VIP Box Office
          multiplayerAndVaultCards[5], // Editing Bay
        ];
        break;
      case RedCarpetZone.invites:
        cards = <Widget>[
          multiplayerAndVaultCards[0], // Multiplayer Soundstage
          multiplayerAndVaultCards[2], // Dressing Room & Skill Radar
          multiplayerAndVaultCards[3], // VIP Box Office
          multiplayerAndVaultCards[4], // Settings
        ];
        break;
      case RedCarpetZone.all:
        cards = <Widget>[
          ...soloCards,
          ...multiplayerAndVaultCards,
        ];
        break;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final int cols = hw.dashboardGridColumnsForWidth(constraints.maxWidth);
        if (cols <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                cards[i],
              ],
            ],
          );
        }

        final List<Widget> rows = <Widget>[];
        for (int i = 0; i < cards.length; i += cols) {
          final List<Widget> rowChildren = <Widget>[];
          for (int j = 0; j < cols; j++) {
            final idx = i + j;
            if (j > 0) rowChildren.add(const SizedBox(width: 12));
            if (idx < cards.length) {
              rowChildren.add(Expanded(child: cards[idx]));
            } else {
              rowChildren.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (rows.isNotEmpty) rows.add(const SizedBox(height: 12));
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowChildren,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!OfficialClosedAlphaNdaGateWrapper.isSessionUnlockedSync()) {
      return const OfficialClosedAlphaNdaGateWrapper(
        child: LivingMarqueeDashboardScreen(),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Listener(
        onPointerDown: (e) {
          if (mounted) setState(() => _activeTouchPosition = e.localPosition);
        },
        onPointerMove: (e) {
          if (mounted) setState(() => _activeTouchPosition = e.localPosition);
        },
        onPointerUp: (_) {
          if (mounted) setState(() => _activeTouchPosition = null);
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _spotlightController,
            _frenzyBurstController,
          ]),
          builder: (context, _) {
            final phase = _spotlightController.value * 2 * math.pi;
            final frenzy = _frenzyBurstController.isAnimating
                ? (1.0 - _frenzyBurstController.value)
                : 0.0;
            final povStepSwayX =
                math.sin(_redCarpetScrollOffset * 0.025 + phase * 0.5) *
                    (1.2 +
                        (_redCarpetScrollVelocity * 0.08)
                            .clamp(0.0, 3.5)
                            .toDouble());
            final povStepBobY =
                math.cos(_redCarpetScrollOffset * 0.05 + phase) *
                    (1.5 +
                        (_redCarpetScrollVelocity * 0.10)
                            .clamp(0.0, 4.0)
                            .toDouble());

            return Stack(
              fit: StackFit.expand,
              children: [
                const Positioned.fill(
                  child: CrispCinemaBackdrop(
                    palette: CrispCinemaPalette.crimsonVelvet,
                    intensity: 0.9,
                  ),
                ),
                RepaintBoundary(
                  child: Transform.translate(
                    offset: Offset(povStepSwayX, povStepBobY),
                    child: RedCarpet25DParallaxEnvironment(
                      scrollOffset: _redCarpetScrollOffset,
                      scrollVelocity: _redCarpetScrollVelocity,
                      touchPosition: _activeTouchPosition,
                      extraFrenzyIntensity: frenzy,
                      showFlankCardsOverlay: true,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: PaparazziFlashOverlayPainter(
                        progress: _spotlightController.value,
                        scrollVelocity: _redCarpetScrollVelocity,
                        frenzyIntensity: frenzy,
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ListenableBuilder(
                          listenable: Listenable.merge(<Listenable>[
                            AuthService.instance,
                            HardwareProfileService.instance,
                          ]),
                          builder: (context, _) {
                            final auth = AuthService.instance;
                            return CustomScrollView(
                              controller: _redCarpetScrollController,
                              physics: const BouncingScrollPhysics(),
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    12,
                                    18,
                                    100,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Ultra-Clean Top Bar (Back to Escalade + LED + @Handle·Rank + Tokens + Founder-only Pill)
                                        _buildMinimalTopBar(auth),
                                        const SizedBox(height: 10),

                                        // Sticky 4-Icon Quick-Jump Studio Rail (Dashboard 2 Red Carpet Premiere Lot)
                                        StudioQuickJumpBar(
                                          compact: true,
                                          activeId: _activeZone.name,
                                          items: <StudioQuickJumpItem>[
                                            StudioQuickJumpItem(
                                              id: RedCarpetZone.all.name,
                                              label: 'All Lot',
                                              icon: Icons.star_rounded,
                                              accentColor:
                                                  const Color(0xFFFFD700),
                                              onTap: () {
                                                if (!mounted) return;
                                                setState(
                                                  () => _activeZone =
                                                      RedCarpetZone.all,
                                                );
                                              },
                                            ),
                                            StudioQuickJumpItem(
                                              id: RedCarpetZone
                                                  .singlePlayer.name,
                                              label: 'Solo & Dojo',
                                              icon: Icons.movie_filter_rounded,
                                              accentColor:
                                                  const Color(0xFF0CB6D4),
                                              onTap: () {
                                                if (!mounted) return;
                                                setState(
                                                  () => _activeZone =
                                                      RedCarpetZone
                                                          .singlePlayer,
                                                );
                                              },
                                            ),
                                            StudioQuickJumpItem(
                                              id: RedCarpetZone
                                                  .multiplayer.name,
                                              label: 'Multiplayer',
                                              icon: Icons.live_tv_rounded,
                                              accentColor:
                                                  const Color(0xFFE11342),
                                              onTap: () {
                                                if (!mounted) return;
                                                setState(
                                                  () => _activeZone =
                                                      RedCarpetZone.multiplayer,
                                                );
                                              },
                                            ),
                                            StudioQuickJumpItem(
                                              id: RedCarpetZone.invites.name,
                                              label: 'Invites',
                                              icon: Icons
                                                  .confirmation_num_rounded,
                                              accentColor:
                                                  const Color(0xFFF5DEB3),
                                              onTap: () {
                                                if (!mounted) return;
                                                setState(
                                                  () => _activeZone =
                                                      RedCarpetZone.invites,
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),

                                        // Compact Pre-Game Mode Setup shortcut pill
                                        AnimatedBuilder(
                                          animation:
                                              ModeSetupController.instance,
                                          builder: (context, _) {
                                            final ModeSetupScope activeScope =
                                                _activeZone ==
                                                            RedCarpetZone
                                                                .multiplayer ||
                                                        _activeZone ==
                                                            RedCarpetZone
                                                                .invites
                                                    ? ModeSetupScope.multiplayer
                                                    : ModeSetupScope
                                                        .singlePlayer;
                                            final cfg = ModeSetupController
                                                .instance
                                                .activeConfigFor(activeScope);
                                            return Align(
                                              alignment: Alignment.centerRight,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap: () {
                                                  HapticFeedback
                                                      .selectionClick();
                                                  unawaited(
                                                    SoundstageAudioController
                                                        .instance
                                                        .playClickSfx(),
                                                  );
                                                  Navigator.of(context)
                                                      .push<void>(
                                                    MaterialPageRoute<void>(
                                                      builder: (deckCtx) =>
                                                          ModeSetupDeckScreen(
                                                        scope: activeScope,
                                                        confirmLabel:
                                                            '✅ APPLY MODE SETUP',
                                                        onEnterMode: () {
                                                          Navigator.of(deckCtx)
                                                              .pop();
                                                        },
                                                      ),
                                                    ),
                                                  );
                                                },
                                                child: Container(
                                                  constraints:
                                                      const BoxConstraints(
                                                    minHeight: 40,
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 12,
                                                    vertical: 7,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xDD0D1322),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      10,
                                                    ),
                                                    border: Border.all(
                                                      color: const Color(
                                                        0x99FFD700,
                                                      ),
                                                      width: 1.2,
                                                    ),
                                                  ),
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      '⚙ EDIT MODE SETUP · ${cfg.pacingMode.shortChipLabel} · ${cfg.guidanceLevel.label}',
                                                      style: const TextStyle(
                                                        fontFamily: 'monospace',
                                                        fontSize: 10.2,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color:
                                                            Color(0xFFFFD700),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 10),

                                        // Top-surfaced VIP Invites Command Tray when entering via Dashboard 1 Invites
                                        if (_activeZone ==
                                            RedCarpetZone.invites) ...[
                                          _buildInvitesQuickCommandTray(),
                                          const SizedBox(height: 12),
                                        ],

                                        // Conditional Clipboard 6-Digit Room Invite Banner
                                        if (_detectedClipboardCode != null &&
                                            _detectedClipboardCode !=
                                                _savedActiveRoomCode) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xE60B1926),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(0xFF0CB6D4),
                                                width: 1.5,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: () =>
                                                        _navigateWithTransition(
                                                      type: BespokeTransitionType
                                                          .spotlightSweep,
                                                      destination:
                                                          const LobbyMatchmakingScreen(
                                                        startInJoinMode: true,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        const Icon(
                                                          Icons
                                                              .confirmation_num_rounded,
                                                          color:
                                                              Color(0xFF0CB6D4),
                                                          size: 18,
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Expanded(
                                                          child: Text(
                                                            '🎟️ Room #$_detectedClipboardCode detected on clipboard — TAP TO JOIN',
                                                            style:
                                                                const TextStyle(
                                                              fontFamily:
                                                                  'monospace',
                                                              fontSize: 10.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                InkWell(
                                                  onTap: () {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    final String? code =
                                                        _detectedClipboardCode;
                                                    if (code != null) {
                                                      _dismissedClipboardCodes
                                                          .add(code);
                                                    }
                                                    setState(
                                                      () =>
                                                          _detectedClipboardCode =
                                                              null,
                                                    );
                                                  },
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    999,
                                                  ),
                                                  child: const Padding(
                                                    padding: EdgeInsets.all(4),
                                                    child: Icon(
                                                      Icons.close_rounded,
                                                      color: Color(0xFFF5DEB3),
                                                      size: 16,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                        ],

                                        // Conditional Active Set Rejoin Banner
                                        if (_savedActiveRoomCode != null) ...[
                                          ActiveSetRejoinBanner(
                                            roomCode: _savedActiveRoomCode!,
                                            onRejoinTap: () =>
                                                _navigateWithTransition(
                                              type: BespokeTransitionType
                                                  .spotlightSweep,
                                              destination:
                                                  const LobbyMatchmakingScreen(
                                                startInJoinMode: true,
                                              ),
                                            ),
                                            onDismissTap: () {
                                              LobbyRealtimeManager
                                                  .clearActiveRoomSession();
                                              setState(
                                                () => _savedActiveRoomCode =
                                                    null,
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 10),
                                        ],

                                        // Clean Midnight Premiere Marquee Crest (Zero audio clutter)
                                        Interactive3DHolographicMarquee(
                                          phase: phase,
                                          onPaparazziFrenzy:
                                              _triggerPaparazziFrenzy,
                                        ),
                                        const SizedBox(height: 12),

                                        // Pinned Wide Feature Banner: Daily Call Sheet & Streak (dash2_daily_call_sheet)
                                        _buildAnimatedDashboardCard(
                                          slot: DashboardMediaRegistry
                                              .dash2DailyCallSheetSlot,
                                          accentColor: const Color(0xFFFFD700),
                                          icon: Icons.calendar_today_rounded,
                                          badgeText:
                                              'DAILY CALL SHEET · 0 TOKENS · 24H',
                                          kicker: 'TODAY\'S GLOBAL AUDITION',
                                          title: 'DAILY CALL SHEET & STREAK',
                                          subtitle:
                                              'Free 24-hour rotating Hollywood audition scene — build your daily streak & climb the global board.',
                                          ctaLabel: 'VIEW TODAY\'S CALL SHEET →',
                                          height: 178,
                                          onTap: _openDailyCallSheetModal,
                                        ),
                                        const SizedBox(height: 12),

                                        // SOLO CARDS 1 & 2: Single-Player Story Mode + Quick Play & Couch Pass-and-Play
                                        if (_activeZone == RedCarpetZone.all ||
                                            _activeZone ==
                                                RedCarpetZone.singlePlayer) ...[
                                          DashboardSoloHubCards(
                                            onAfterReturn:
                                                _refreshDashboardState,
                                          ),
                                          const SizedBox(height: 12),
                                        ],

                                        // RED CARPET LOT CARDS (Zone-Filtered + All New Dashboard 2 Loops)
                                        _buildRemainingFiveAnimatedCards(
                                          context,
                                          auth,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      HolographicLiveWireChyron(
                        tickerAnimation: _marqueeTickerController,
                        feedItems: _liveMarqueeFeedItems,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Dedicated Multiplayer Soundstage Hub opened by Dashboard Card 3.
/// Cleanly houses all multiplayer & community studio stages so zero features are lost:
/// - Create 6-Digit Soundstage Room (Host + Call Sheet)
/// - Join 6-Digit Soundstage Room
/// - Duet Screen Tests & 3-Act Blockbuster Tournaments
/// - Daily Cattle Call (24H Global Challenge · 0 Tokens)
/// - Scene Vault (180+ Parody Scripts & Writer's Room)
/// - 18+ Midnight Speakeasy & Life Is Improv
/// - The Cutting Room Floor (Community Audition Feed & Casting Duty)
/// - Career Trophy Vault & Hollywood Walk of Fame Brass Star
class MultiplayerSoundstageHubScreen extends StatefulWidget {
  const MultiplayerSoundstageHubScreen({super.key});

  @override
  State<MultiplayerSoundstageHubScreen> createState() =>
      _MultiplayerSoundstageHubScreenState();
}

class _MultiplayerSoundstageHubScreenState
    extends State<MultiplayerSoundstageHubScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.multiplayerLobby,
      ),
    );
  }

  Future<void> _openCallSheetAndHost({
    required String modeTitle,
    SceneCategory category = SceneCategory.era1970To1999,
  }) async {
    HapticFeedback.mediumImpact();
    final settings = await showModalBottomSheet<GameSettingsConfig>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GameSettingsModal(modeTitle: modeTitle),
    );
    if (settings == null || !mounted) return;
    await BespokeTransitionEngine.navigate(
      context: context,
      type: BespokeTransitionType.clapperboardSnap,
      destination: LobbyMatchmakingScreen(
        initialCategory: category,
        startInJoinMode: false,
        autoCreateOnInit: true,
      ),
    );
  }

  Future<void> _launchDailyCattleCall() async {
    HapticFeedback.heavyImpact();
    final challenge = getTodaysDailyCattleCallChallenge();
    final roomCode = LobbyRealtimeManager.generateSixDigitCode();
    final prompt = ScenePrompt(
      id: challenge.scene.id,
      category: SceneCategory.era1970To1999,
      title: challenge.scene.title,
      filmOrSeries: 'Daily Cattle Call (${challenge.dateKeyUtc})',
      releaseYear: challenge.scene.releaseYear,
      characterName: challenge.scene.characterName,
      promptScript: challenge.scene.script,
      directorCue: challenge.scene.directorNote,
      emotionalTarget: challenge.scene.targetEmotion,
      duetLeadA: challenge.scene.duetLeadA,
      duetLeadB: challenge.scene.duetLeadB,
      improvTwist: challenge.dailyCurveball,
    );
    final directSession = LobbySession(
      id: 'cattle_call_${challenge.dateKeyUtc}',
      roomCode: roomCode,
      hostId: 'local-s26-actor',
      selectedCategory: SceneCategory.era1970To1999,
      status: 'performing',
      activeActorId: 'local-s26-actor',
      activeScene: prompt,
      livekitRoomName: 'act_like_it_$roomCode',
    );
    final String actorHandle =
        AuthService.instance.currentProfile?.displayName ?? 'Studio Actor';
    UniversalStepAckBus.instance.emit(
      mode: GameModeAckContext.dailyCattleCall,
      phase: MatchAckPhase.matchStart,
      playerNumber: 1,
      playerHandle: actorHandle,
      headline: '🌍 DAILY CATTLE CALL · PLAYER 1 START',
      subtitle: '"${challenge.scene.title}" (${challenge.dateKeyUtc})',
      isEndingAck: false,
    );
    await BespokeTransitionEngine.navigate<void>(
      context: context,
      type: BespokeTransitionType.soundstageApertureEntry,
      destination: LiveKitSoundstageScreen(
        lobbySession: directSession,
        localUserId: 'local-s26-actor',
        localDisplayName: actorHandle,
      ),
    );
  }

  Widget _buildHubTile({
    required String badge,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          unawaited(SoundstageAudioController.instance.playClickSfx());
          onTap();
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF121826), Color(0xFF0A0D16)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: accent.withValues(alpha: 0.72),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent, width: 1.3),
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      badge,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: accent,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      style: GoogleFonts.cinzel(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: accent,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDailyCattleCallCard() {
    final challenge = getTodaysDailyCattleCallChallenge();
    final nowUtc = DateTime.now().toUtc();
    final hoursLeft = (23 - nowUtc.hour).clamp(1, 24).toInt();
    final minsLeft = (59 - nowUtc.minute).clamp(0, 59).toInt();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xEB1B0A12), Color(0xEB0B0F1A)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD700), width: 1.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '🎬 DAILY CATTLE CALL · GLOBAL 24H CHALLENGE',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x3310B981),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF10B981)),
                ),
                child: Text(
                  'RESETS IN ${hoursLeft}h ${minsLeft}m · 0 TOKENS',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF10B981),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Today\'s Global Scene (#${challenge.sceneNumberOf90}/90): "${challenge.scene.title}" — ${challenge.scene.characterName} (${challenge.scene.releaseYear})',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Daily Curveball: ${challenge.dailyCurveball}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              color: Color(0xFF0CB6D4),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: const Color(0xFF05070B),
                padding:
                    const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
              ),
              onPressed: _launchDailyCattleCall,
              icon: const Icon(Icons.campaign_rounded, size: 18),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '🎬 AUDITION TODAY\'S CATTLE CALL (FREE DAILY ENTRY)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalkOfFameBrassStarPlaque() {
    final profile = AuthService.instance.currentProfile;
    final handle = profile?.username.isNotEmpty == true
        ? '@${profile!.username.toUpperCase()}'
        : '@STUDIO_ACTOR';
    final wins = OfflineManager.instance.totalCareerWins;
    final avg = OfflineManager.instance.averageFinalScore;
    final bestScore = math.max(96.4, avg);

    return GestureDetector(
      onTap: () async {
        HapticFeedback.lightImpact();
        await BespokeTransitionEngine.navigate(
          context: context,
          type: BespokeTransitionType.velvetCurtainDraw,
          destination: const MatchHistoryScreen(),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xD9120D16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFF5DEB3), width: 1.5),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.stars_rounded,
              color: Color(0xFFFFD700),
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⭐ HOLLYWOOD WALK OF FAME BRASS STAR · $handle',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Highest Verdict: ${bestScore.toStringAsFixed(1)}/100 · Academy Wins: $wins · Tap for Trophy Vault',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      color: Color(0xFFF5DEB3),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).pop();
          },
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'MULTIPLAYER SOUNDSTAGE',
            style: GoogleFonts.bebasNeue(
              fontSize: 24,
              letterSpacing: 1.6,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: const Color(0xFFFFD700),
                backgroundColor: const Color(0x33FFD700),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Color(0x99FFD700)),
                ),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (deckCtx) => ModeSetupDeckScreen(
                      scope: ModeSetupScope.multiplayer,
                      confirmLabel: '✅ SAVE MULTIPLAYER SETUP',
                      onEnterMode: () => Navigator.of(deckCtx).pop(),
                    ),
                  ),
                );
              },
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '⚙ EDIT MODE SETUP',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedBuilder(
                animation: StudioLotPresenceService.instance,
                builder: (context, _) {
                  final svc = StudioLotPresenceService.instance;
                  final liveCount = svc.onlineLiveCount;
                  final pendingCount = svc.unreadPendingCount;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0A2E38), Color(0xFF1A0A14)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFF0CB6D4),
                        width: 1.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0CB6D4).withValues(alpha: 0.28),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          unawaited(
                            SoundstageAudioController.instance.playClickSfx(),
                          );
                          StudioLotDirectorySheet.open(context);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 15,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.public_rounded,
                                color: Color(0xFF0CB6D4),
                                size: 28,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '🌐 FIND ONLINE ACTORS ($liveCount LIVE)',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFFFFD700),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      pendingCount > 0
                                          ? '$pendingCount pending direct challenge(s) waiting · Tap to accept or challenge co-stars!'
                                          : 'Discover live Android, iOS & Web actors, toggle LFG, and send 1v1 or Ensemble challenges.',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFFE2E8F0),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 16,
                                color: Color(0xFFFFD700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              _buildHubTile(
                badge: 'HOST · 2–8 ACTORS · CALL SHEET',
                title: 'HOST 6-DIGIT SOUNDSTAGE ROOM',
                subtitle:
                    'Configure Duets, 3-Act Blockbuster Tournaments, Judging Weights & invite friends with a 6-digit code.',
                icon: Icons.movie_creation_rounded,
                accent: const Color(0xFFE11342),
                onTap: () => _openCallSheetAndHost(
                  modeTitle: 'PREMIERE SOUNDSTAGE',
                ),
              ),
              const SizedBox(height: 12),
              _buildHubTile(
                badge: 'JOIN BY 6-DIGIT PASSCODE',
                title: 'JOIN SOUNDSTAGE AIRLOCK',
                subtitle:
                    'Enter a host\'s 6-digit room code or deep-link invite to jump straight into the Green Room.',
                icon: Icons.meeting_room_rounded,
                accent: const Color(0xFF0CB6D4),
                onTap: () => BespokeTransitionEngine.navigate(
                  context: context,
                  type: BespokeTransitionType.soundstageDoorSlam,
                  destination: const LobbyMatchmakingScreen(
                    startInJoinMode: true,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildHubTile(
                badge: '180+ SCRIPTS · WRITER\'S ROOM AI',
                title: 'SCENE VAULT & CUSTOM SCRIPTS',
                subtitle:
                    'Browse all 9 Cinema Eras & Award Reels or generate custom parody scenes in The Writer\'s Room.',
                icon: Icons.video_library_rounded,
                accent: const Color(0xFFF59E0B),
                onTap: () => BespokeTransitionEngine.navigate(
                  context: context,
                  type: BespokeTransitionType.vintageFlashbulbPop,
                  destination: const SceneVaultScreen(),
                ),
              ),
              const SizedBox(height: 12),
              _buildHubTile(
                badge: '18+ AGE-GATED · RATED-R & LIFE IS IMPROV',
                title: '18+ MIDNIGHT SPEAKEASY',
                subtitle:
                    'Uncensored After-Hours Vault, Speakeasy Dare Wheel, and real-world Life Is Improv Stealth HUD.',
                icon: Icons.local_bar_rounded,
                accent: const Color(0xFFEC4899),
                onTap: () => BespokeTransitionEngine.navigate(
                  context: context,
                  type: BespokeTransitionType.mobBossCigarSmoke,
                  destination: const LateNightAfterHoursScreen(),
                ),
              ),
              const SizedBox(height: 12),
              _buildHubTile(
                badge: 'COMMUNITY FEED · CASTING DUTY (+2 TOKENS)',
                title: 'THE CUTTING ROOM FLOOR',
                subtitle:
                    'Watch top auditions, accept Open Co-Star Duets, record 5s Voice Roasts & Sunday Box Office Awards.',
                icon: Icons.elevator_rounded,
                accent: const Color(0xFFA855F7),
                onTap: () => BespokeTransitionEngine.navigate(
                  context: context,
                  type: BespokeTransitionType.silverElevatorVelvetRope,
                  destination: const CuttingRoomFeedScreen(),
                ),
              ),
              const SizedBox(height: 14),
              _buildDailyCattleCallCard(),
              const SizedBox(height: 12),
              _buildWalkOfFameBrassStarPlaque(),
            ],
          ),
        ),
      ),
    );
  }
}
