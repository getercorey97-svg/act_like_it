import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../auth/login_screen.dart';
import '../auth/nda_tester_gate.dart';
import '../dashboard_marquee.dart';
import '../lobby.dart';
import '../monetization/payment_dashboard_screen.dart';
import '../multiplayer/universal_step_ack_engine.dart';
import '../offline_manager.dart';
import '../platform/cross_platform_runtime.dart';
import '../profile/actor_profile_screen.dart';
import '../services/hardware_profile_service.dart';
import '../services/system_health_service.dart';
import '../story/living_media_card.dart';
import '../story/story_asset_registry.dart';
import 'crisp_cinema_backdrop.dart';
import 'founder_command_dashboard.dart';
import 'mode_setup_config.dart';
import 'mode_setup_deck_screen.dart';
import 'soundstage_audio_controller.dart';
import 'studio_quick_jump_bar.dart';
import 'studio_settings_screen.dart';
import 'system_health_table.dart';
import 'transitions.dart';

/// Dashboard 1 — "THE 2027 ESCALADE VIP ARRIVAL" (`lib/ui/escalade_vip_dashboard.dart`).
///
/// Primary post-sign-in landing screen right after Auth/Onboarding & Velvet Curtain:
/// - Full-bleed `dash1_escalade_limo_bg.webp` crossfading into muted looping
///   `dash1_escalade_limo_bg.mp4` with the upper-center & sides 60%+ unobstructed
///   so the 2027 Escalade cabin, velvet interior, and glowing Red Carpet shine.
/// - Compact Top HUD (`SystemHealthTable(compact: true)`, `ActLikeItBrandLogo`,
///   `@HANDLE · RANK` chip, `TOKENS` pill, Founder-only `👑 FOUNDER TECH` pill)
///   plus a 4-icon [StudioQuickJumpBar] (Daily Call · Warm-Up Dojo · Dressing Room · Settings).
/// - Bottom-anchored dock featuring **EXACTLY 4 dynamic animated cards**
///   (2×2 on mobile / 4-column panoramic dock on tablets & DeX `>= 900px`):
///   1. SINGLE PLAYER -> `trans_limo_door_step_out.mp4` -> Dashboard 2 (`singlePlayer`)
///   2. MULTIPLAYER   -> `trans_limo_door_step_out.mp4` -> Dashboard 2 (`multiplayer`)
///   3. INVITES       -> `trans_limo_door_step_out.mp4` -> Dashboard 2 (`invites`)
///   4. SETTINGS      -> Privacy Partition transition  -> Unified `StudioSettingsScreen`
class EscaladeVipDashboardScreen extends StatefulWidget {
  const EscaladeVipDashboardScreen({super.key});

  @override
  State<EscaladeVipDashboardScreen> createState() =>
      _EscaladeVipDashboardScreenState();
}

class _EscaladeVipDashboardScreenState extends State<EscaladeVipDashboardScreen>
    with WidgetsBindingObserver {
  String? _savedActiveRoomCode;
  String? _detectedClipboardCode;
  int _telemetricsTokens = 25;
  bool _routingForcedLogout = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(HardwareProfileService.instance.ensureInitialized());
    SystemHealthService.instance.startAutoRefresh();
    AuthService.instance.startForceLogoutMonitor();
    AuthService.instance.addListener(_handleAuthStateChanged);
    OfflineManager.instance.ensureInitialized().then((_) {
      if (!mounted) return;
      setState(() {});
      unawaited(SystemHealthService.instance.refreshHealthChecks());
    });
    UniversalStepAckBus.instance.clearSession(preserveCurrentBanner: true);
    unawaited(_refreshArrivalState());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AuthService.instance.removeListener(_handleAuthStateChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(SystemHealthService.instance.refreshHealthChecks());
      unawaited(_refreshArrivalState());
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

  Future<void> _refreshArrivalState() async {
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
        unawaited(_stepOutToRedCarpet(RedCarpetZone.invites));
      });
    }
  }

  Future<void> _stepOutToRedCarpet(
    RedCarpetZone zone, {
    String? autoAction,
  }) async {
    HapticFeedback.heavyImpact();
    await SoundstageAudioController.instance.playClickSfx();
    if (!mounted) return;
    await BespokeTransitionEngine.navigate(
      context: context,
      type: BespokeTransitionType.limoDoorStepOut,
      destination: LivingMarqueeDashboardScreen(
        initialZone: zone,
        initialQuickAction: autoAction,
      ),
    );
    if (mounted) {
      unawaited(_refreshArrivalState());
    }
  }

  /// Opens the dedicated Pre-Game Mode Setup Deck FIRST so players configure
  /// all mode toggles with live animated tutorials before entering the mode.
  Future<void> _openModeSetupThenRedCarpet({
    required ModeSetupScope scope,
    required RedCarpetZone targetZone,
  }) async {
    HapticFeedback.mediumImpact();
    await SoundstageAudioController.instance.playClickSfx();
    await ModeSetupController.instance.ensureLoaded();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (deckContext) => ModeSetupDeckScreen(
          scope: scope,
          onEnterMode: () {
            Navigator.of(deckContext).pop();
            if (!mounted) return;
            unawaited(_stepOutToRedCarpet(targetZone));
          },
        ),
      ),
    );
  }

  Future<void> _openUnifiedSettings({
    StudioSettingsSection initialSection = StudioSettingsSection.audio,
  }) async {
    HapticFeedback.mediumImpact();
    await SoundstageAudioController.instance.playClickSfx();
    if (!mounted) return;
    await BespokeTransitionEngine.navigate(
      context: context,
      type: BespokeTransitionType.limoToSettingsPartition,
      destination: StudioSettingsScreen(initialSection: initialSection),
    );
    if (mounted) {
      unawaited(_refreshArrivalState());
    }
  }

  Future<void> _openRoute({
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
      unawaited(_refreshArrivalState());
    }
  }

  String _careerRankLabel(int careerWins) {
    if (careerWins >= 25) return 'ACADEMY LEGEND';
    if (careerWins >= 12) return 'A-LIST HEADLINER';
    if (careerWins >= 5) return 'LEADING STAR';
    if (careerWins >= 1) return 'RISING TALENT';
    return 'NEWCOMER';
  }

  Widget _buildTopHud(AuthService auth) {
    final profile = auth.currentProfile;
    final String handle = profile?.username.isNotEmpty == true
        ? '@${profile!.username.toUpperCase()}'
        : '@STUDIO_ACTOR';
    final int careerWins = OfflineManager.instance.totalCareerWins;
    final String rank = _careerRankLabel(careerWins);
    final String tokenDisplay = auth.isGodModeActive
        ? '∞'
        : (auth.isVipTesterBypass
            ? '∞'
            : '${profile?.aiTokenBalance ?? _telemetricsTokens}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SystemHealthTable(compact: true),
            const SizedBox(width: 8),
            const ActLikeItBrandLogo(
              height: 40,
              compact: true,
              enableHero: true,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => _openRoute(
                  type: BespokeTransitionType.velvetMirrorSlide,
                  destination: const ActorProfileScreen(),
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xD907090E),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0x88F5DEB3),
                      width: 1.2,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$handle · $rank',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.2,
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
            GestureDetector(
              onTap: () => _openRoute(
                type: BespokeTransitionType.goldTicketFlip,
                destination: const PaymentDashboardScreen(
                  highlightProductKey: 'tokens_100',
                ),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 38),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xEB14110A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD700),
                    width: 1.4,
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
                    const SizedBox(width: 4),
                    Text(
                      tokenDisplay,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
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
        if (auth.isFounderAdmin) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () {
              HapticFeedback.mediumImpact();
              FounderCommandDashboard.show(context);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xEB1F1705),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD700), width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x33FFD700),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFFFD700)),
                    ),
                    child: const Text(
                      '👑 FOUNDER TECH',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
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
                            ? 'FOUNDER COMMAND · LIVE ROSTER & OVERRIDES'
                            : 'FOUNDER COMMAND · SIMULATING PAYWALL',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFFDE68A),
                        ),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.shield_rounded,
                    size: 16,
                    color: Color(0xFFFFD700),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        // 4-icon Quick-Jump Studio Rail (Escalade VIP Deck)
        StudioQuickJumpBar(
          compact: true,
          items: <StudioQuickJumpItem>[
            StudioQuickJumpItem(
              id: 'daily_call',
              label: 'Daily Call',
              icon: Icons.calendar_today_rounded,
              accentColor: const Color(0xFFFFD700),
              badgeText: '0 TK',
              onTap: () => _stepOutToRedCarpet(
                RedCarpetZone.all,
                autoAction: 'daily_call',
              ),
            ),
            StudioQuickJumpItem(
              id: 'warmup_dojo',
              label: 'Warm-Up Dojo',
              icon: Icons.fitness_center_rounded,
              accentColor: const Color(0xFF0CB6D4),
              onTap: () => _stepOutToRedCarpet(
                RedCarpetZone.singlePlayer,
                autoAction: 'warmup_dojo',
              ),
            ),
            StudioQuickJumpItem(
              id: 'dressing_room',
              label: 'Dressing Room',
              icon: Icons.face_retouching_natural_rounded,
              accentColor: const Color(0xFFF5DEB3),
              onTap: () => _openRoute(
                type: BespokeTransitionType.velvetMirrorSlide,
                destination: const ActorProfileScreen(),
              ),
            ),
            StudioQuickJumpItem(
              id: 'settings',
              label: 'Settings',
              icon: Icons.tune_rounded,
              accentColor: const Color(0xFFE11342),
              onTap: () => _openUnifiedSettings(),
            ),
          ],
        ),
        if (_detectedClipboardCode != null &&
            _detectedClipboardCode != _savedActiveRoomCode) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xE60B1926),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF0CB6D4), width: 1.4),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _stepOutToRedCarpet(RedCarpetZone.invites),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.confirmation_num_rounded,
                          size: 16,
                          color: Color(0xFF0CB6D4),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'VIP ROOM #$_detectedClipboardCode ON CLIPBOARD — TAP TO STEP OUT & JOIN',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.8,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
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
                    HapticFeedback.selectionClick();
                    final String? code = _detectedClipboardCode;
                    if (code != null) {
                      _dismissedClipboardCodes.add(code);
                    }
                    setState(() => _detectedClipboardCode = null);
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_savedActiveRoomCode != null) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => _openRoute(
              type: BespokeTransitionType.limoDoorStepOut,
              destination: const LobbyMatchmakingScreen(startInJoinMode: true),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xE6220B12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE11342), width: 1.4),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.podcasts_rounded,
                    size: 16,
                    color: Color(0xFFE11342),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'ACTIVE SET #$_savedActiveRoomCode LIVE — TAP TO REJOIN',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.8,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFF5DEB3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEscaladePortalCard({
    required StoryMediaSlot slot,
    required String badgeText,
    required String title,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onTap,
    required double height,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF07090E), width: 2.5),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: accentColor.withValues(alpha: 0.34),
              blurRadius: 16,
              spreadRadius: 0.5,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.72),
              blurRadius: 14,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17.5),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.88),
              width: 1.6,
            ),
          ),
          child: LivingMediaCard(
            slot: slot,
            accentColor: accentColor,
            borderRadius: BorderRadius.circular(16),
            fallbackIcon: icon,
            fallbackTitle: title,
            enable3DTouchTilt: true,
            overlayChild: Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xDB07090E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: accentColor, width: 1.1),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              badgeText,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 8.4,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                color: accentColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0xD807090E),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Icon(icon, size: 15, color: accentColor),
                      ),
                    ],
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 23,
                        letterSpacing: 1.6,
                        color: Colors.white,
                        height: 1.0,
                        shadows: const <Shadow>[
                          Shadow(
                            color: Color(0xE607090E),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 2.2,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                accentColor,
                                accentColor.withValues(alpha: 0.05),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: accentColor,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFourCardPortalDock(BoxConstraints constraints) {
    final bool widePanoramic = constraints.maxWidth >= 900;
    final double cardHeight = widePanoramic
        ? 176.0
        : (constraints.maxHeight < 700 ? 128.0 : 146.0);

    final List<Widget> portalCards = <Widget>[
      _buildEscaladePortalCard(
        slot: DashboardMediaRegistry.dash1SinglePlayerSlot,
        badgeText: 'STORY · QUICK PLAY · DOJO',
        title: 'SINGLE PLAYER',
        icon: Icons.movie_filter_rounded,
        accentColor: const Color(0xFFFFD700),
        height: cardHeight,
        onTap: () => _openModeSetupThenRedCarpet(
          scope: ModeSetupScope.singlePlayer,
          targetZone: RedCarpetZone.singlePlayer,
        ),
      ),
      _buildEscaladePortalCard(
        slot: DashboardMediaRegistry.dash1MultiplayerSlot,
        badgeText: 'ONLINE · COUCH · DUETS',
        title: 'MULTIPLAYER',
        icon: Icons.live_tv_rounded,
        accentColor: const Color(0xFFE11342),
        height: cardHeight,
        onTap: () => _openModeSetupThenRedCarpet(
          scope: ModeSetupScope.multiplayer,
          targetZone: RedCarpetZone.multiplayer,
        ),
      ),
      _buildEscaladePortalCard(
        slot: DashboardMediaRegistry.dash1InvitesSlot,
        badgeText: '6-DIGIT ROOM · VIP LINK',
        title: 'INVITES',
        icon: Icons.confirmation_num_rounded,
        accentColor: const Color(0xFF0CB6D4),
        height: cardHeight,
        onTap: () => _stepOutToRedCarpet(RedCarpetZone.invites),
      ),
      _buildEscaladePortalCard(
        slot: DashboardMediaRegistry.dash1SettingsSlot,
        badgeText: 'ALL STUDIO CONTROLS',
        title: 'SETTINGS',
        icon: Icons.tune_rounded,
        accentColor: const Color(0xFFF5DEB3),
        height: cardHeight,
        onTap: () => _openUnifiedSettings(),
      ),
    ];

    if (widePanoramic) {
      return Row(
        children: [
          for (int i = 0; i < portalCards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: portalCards[i]),
          ],
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: portalCards[0]),
            const SizedBox(width: 10),
            Expanded(child: portalCards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: portalCards[2]),
            const SizedBox(width: 10),
            Expanded(child: portalCards[3]),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!OfficialClosedAlphaNdaGateWrapper.isSessionUnlockedSync()) {
      return const OfficialClosedAlphaNdaGateWrapper(
        child: EscaladeVipDashboardScreen(),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: CrispCinemaBackdrop(
              palette: CrispCinemaPalette.premiereGold,
              intensity: 0.9,
            ),
          ),
          // Full-bleed 2027 Escalade VIP Arrival ambient loop (top 60%+ unobstructed)
          const IgnorePointer(
            ignoring: true,
            child: LivingMediaCard(
              slot: DashboardMediaRegistry.dash1EscaladeBgSlot,
              accentColor: Color(0xFFFFD700),
              borderRadius: BorderRadius.zero,
              showBottomScrim: false,
              alignment: Alignment(0.0, -0.35),
              enableKenBurnsZoom: false,
              enableHighDpiHeroUpgrade: true,
            ),
          ),
          // Targeted top & bottom readability vignettes ONLY (0.0 alpha middle viewport)
          const IgnorePointer(
            ignoring: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: <double>[0.0, 0.22, 0.62, 1.0],
                  colors: <Color>[
                    Color(0xAA07090E),
                    Color(0x0007090E),
                    Color(0x0007090E),
                    Color(0xE607090E),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return ListenableBuilder(
                  listenable: Listenable.merge(<Listenable>[
                    AuthService.instance,
                    HardwareProfileService.instance,
                  ]),
                  builder: (context, _) {
                    final auth = AuthService.instance;
                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 106)
                              .clamp(420.0, 1800.0)
                              .toDouble(),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildTopHud(auth),
                            // Unobstructed Escalade panoramic center window
                            SizedBox(
                              height: constraints.maxHeight >= 760 ? 180 : 112,
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xCC07090E),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: const Color(0x88FFD700),
                                          ),
                                        ),
                                        child: const Text(
                                          'VIP ARRIVAL · STEP OUT TO THE RED CARPET',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 9.2,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.9,
                                            color: Color(0xFFFFD700),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _buildFourCardPortalDock(constraints),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
