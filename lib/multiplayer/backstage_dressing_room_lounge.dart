import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../auth/auth_service.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/transitions.dart';
import '../webrtc_manager.dart';
import 'cast_superlatives_screen.dart';
import 'cast_turn_stepper_rail.dart';
import 'online_turn_sync_controller.dart';
import 'step_acknowledgment_overlay.dart';
import 'studio_lot_presence_service.dart';

/// Reusable Stage 2 ("5-SECOND STAGE CALL") Full-Screen Overlay.
/// Rendered both inside [BackstageDressingRoomLounge] AND inside
/// [LiveKitSoundstageScreen] when a waiting player is peeking at the Audience Bleachers.
class StageCallFiveSecondOverlay extends StatelessWidget {
  final OnlineTurnSyncController controller;
  final VoidCallback onStepOnStageNow;

  const StageCallFiveSecondOverlay({
    super.key,
    required this.controller,
    required this.onStepOnStageNow,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (!controller.stageCallOverlayActive) {
          return const SizedBox.shrink();
        }
        final seconds = controller.stageCallSecondsLeft;
        final sceneTitle =
            controller.session.activeScene?.title ?? 'Feature Spotlight';

        return Positioned.fill(
          child: Material(
            color: const Color(0xF007090E),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 460),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF280712), Color(0xFF0A0D16)],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: const Color(0xFFFFD700),
                        width: 2.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                          blurRadius: 32,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE11342).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFE11342),
                              width: 1.5,
                            ),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'STAGE CALL · SOUNDSTAGE LIVE',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                                color: Color(0xFFFFD700),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            "🌟 PLACES! IT'S YOUR TURN",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cinzel(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFFFFD700),
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          sceneTitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF5DEB3),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(
                              colors: [Color(0xFF451A03), Color(0xFF07090E)],
                            ),
                            border: Border.all(
                              color: const Color(0xFFFFD700),
                              width: 3.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFD700)
                                    .withValues(alpha: 0.45),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$seconds',
                            style: GoogleFonts.cinzel(
                              fontSize: 52,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Auto-launching Soundstage pre-roll at 0...',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 58,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD700),
                              foregroundColor: const Color(0xFF07090E),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: onStepOnStageNow,
                            icon: const Icon(Icons.videocam_rounded, size: 22),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '🎬 STEP ON STAGE NOW',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 14,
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
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Automated Backstage Dressing Room Waiting Lounge for Online Multiplayer.
///
/// Automatically receives:
/// 1. Waiting cast members (Players 2–8) when Host rolls camera for Actor 1.
/// 2. Already-finished actors (`✅ DONE`) right after their take & verdict wrap.
/// 3. Automatically transitions EVERY connected device simultaneously into the
///    Synchronized Premiere Awards Finale once all cast members are `✅ DONE`.
class BackstageDressingRoomLounge extends StatefulWidget {
  final OnlineTurnSyncController controller;
  final LobbySession lobbySession;
  final String localUserId;
  final String localDisplayName;

  const BackstageDressingRoomLounge({
    super.key,
    required this.controller,
    required this.lobbySession,
    required this.localUserId,
    required this.localDisplayName,
  });

  @override
  State<BackstageDressingRoomLounge> createState() =>
      _BackstageDressingRoomLoungeState();
}

class _BackstageDressingRoomLoungeState
    extends State<BackstageDressingRoomLounge> with TickerProviderStateMixin {
  late final TabController _stationTabController;
  bool _isLaunchingStage = false;
  bool _isPeekingBleachers = false;
  bool _playedFinaleFanfare = false;

  static const List<String> _quickHypeChips = <String>[
    'Break a leg! 🎭',
    'Killed it! 🔥',
    'Ready on deck! 🎬',
    'Standing ovation! 👏',
    'Oscar energy! 🏆',
  ];

  @override
  void initState() {
    super.initState();
    _stationTabController = TabController(length: 3, vsync: this);
    unawaited(_enterDressingRoomEnvironment());
    widget.controller.onAutoLaunchStageFromCall = _launchLocalActorOntoStage;
    widget.controller.addListener(_onControllerUpdated);
    unawaited(widget.controller.connect());
  }

  Future<void> _enterDressingRoomEnvironment() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.starDressingRoom,
      ),
    );
    unawaited(
      StudioLotPresenceService.instance.setAvailability('in_dressing_room'),
    );
  }

  void _onControllerUpdated() {
    if (!mounted) return;
    if (widget.controller.allPlayersFinished && !_playedFinaleFanfare) {
      _playedFinaleFanfare = true;
      HapticFeedback.heavyImpact();
      unawaited(SoundstageAudioController.instance.playVerdictFanfare());
    } else if (!widget.controller.allPlayersFinished) {
      _playedFinaleFanfare = false;
    }
    setState(() {});
  }

  Future<void> _launchLocalActorOntoStage() async {
    if (!mounted || _isLaunchingStage) return;
    _isLaunchingStage = true;
    widget.controller.acknowledgeStageCallAndEnterStage();

    // Silence lounge theme cleanly before opening microphone & camera
    unawaited(
      SoundstageAudioController.instance.silenceMusicForSetupOrGameRoom(
        isLiveSoundstage: true,
      ),
    );
    unawaited(StudioLotPresenceService.instance.setAvailability('in_match'));

    final activeIdx = widget.controller.activeTurnIndex;
    final turnSession = widget.controller.session.advanceToPlayerTurn(activeIdx);

    await BespokeTransitionEngine.navigate<void>(
      context: context,
      type: BespokeTransitionType.soundstageApertureEntry,
      destination: LiveKitSoundstageScreen(
        lobbySession: turnSession,
        localUserId: widget.localUserId,
        localDisplayName: widget.localDisplayName,
        turnSyncController: widget.controller,
        isAudiencePeekMode: false,
      ),
    );

    if (!mounted) return;
    _isLaunchingStage = false;
    await _enterDressingRoomEnvironment();
  }

  Future<void> _openLiveStageAudiencePeek() async {
    if (!mounted || _isPeekingBleachers || _isLaunchingStage) return;
    HapticFeedback.mediumImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    _isPeekingBleachers = true;

    unawaited(
      SoundstageAudioController.instance.silenceMusicForSetupOrGameRoom(
        isLiveSoundstage: true,
      ),
    );

    final activeIdx = widget.controller.activeTurnIndex;
    final peekSession = widget.controller.session.copyWith(
      currentPlayerIndex: activeIdx,
      activeActorId: widget.controller.activeActor?.profileId,
      status: 'performing',
    );

    final bool? shouldStepOnStageImmediately =
        await BespokeTransitionEngine.navigate<bool?>(
      context: context,
      type: BespokeTransitionType.velvetMirrorSlide,
      destination: LiveKitSoundstageScreen(
        lobbySession: peekSession,
        localUserId: widget.localUserId,
        localDisplayName: widget.localDisplayName,
        turnSyncController: widget.controller,
        isAudiencePeekMode: true,
      ),
    );

    if (!mounted) return;
    _isPeekingBleachers = false;
    if (shouldStepOnStageImmediately == true) {
      await _launchLocalActorOntoStage();
      return;
    }
    await _enterDressingRoomEnvironment();
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable().catchError((_) {}));
    if (widget.controller.onAutoLaunchStageFromCall ==
        _launchLocalActorOntoStage) {
      widget.controller.onAutoLaunchStageFromCall = null;
    }
    widget.controller.removeListener(_onControllerUpdated);
    _stationTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final bool isAwardsFinale = ctrl.allPlayersFinished;

    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                // Top Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.of(context).maybePop();
                          },
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Color(0xFFF5DEB3),
                            size: 20,
                          ),
                          tooltip: 'Return to Green Room',
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                isAwardsFinale
                                    ? 'PREMIERE AWARDS FINALE'
                                    : 'BACKSTAGE DRESSING ROOM',
                                style: GoogleFonts.cinzel(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFFFFD700),
                                ),
                              ),
                            ),
                            Text(
                              isAwardsFinale
                                  ? 'All cast members wrapped · Round ${ctrl.currentRound} results'
                                  : 'Auto-synced lounge · Live stage monitor active',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (ctrl.localMember?.hasFinishedTurn == true)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFFFD700),
                              width: 1.4,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: Color(0xFF34D399),
                              ),
                              SizedBox(width: 4),
                              Text(
                                'DONE',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFFFD700),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Pinned Cast Turn Stepper Rail
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: CastTurnStepperRail(controller: ctrl),
                ),

                const LivePlayerStatusStrip(
                  margin: EdgeInsets.fromLTRB(14, 6, 14, 2),
                  compact: true,
                ),

                const SizedBox(height: 8),

                // Main Content: Synchronized Awards Finale OR Interactive Backstage Lounge
                Expanded(
                  child: isAwardsFinale
                      ? _buildSynchronizedAwardsFinale(ctrl)
                      : _buildWaitingLoungeBody(ctrl),
                ),
              ],
            ),
          ),

          // Stage 2: Full-Screen 5-Second Stage Call Overlay
          StageCallFiveSecondOverlay(
            controller: ctrl,
            onStepOnStageNow: _launchLocalActorOntoStage,
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingLoungeBody(OnlineTurnSyncController ctrl) {
    final active = ctrl.activeActor;
    final step = ctrl.activeStageStep;
    final secs = ctrl.stageTimerSecondsLeft;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      children: [
        // STAGE 1 NOTIFICATION: ON DECK ("Coming Up Next") Banner
        if (ctrl.onDeckAlertBannerVisible && active != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF083344), Color(0xFF1E1B08)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF0CB6D4),
                width: 2.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0CB6D4).withValues(alpha: 0.32),
                  blurRadius: 16,
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.hourglass_top_rounded,
                  color: Color(0xFFFFD700),
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          "⏳ ON DECK — YOU'RE UP NEXT AFTER @${active.stageHandle.toUpperCase()}!",
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFD700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Warm up your lines—your 5-second Stage Call fires the moment they wrap.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFE2E8F0),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0CB6D4),
                      side: const BorderSide(color: Color(0xFF0CB6D4)),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _stationTabController.animateTo(0);
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'REHEARSE\nLINES',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // STAGE 3: DISCONNECT / GHOST RECOVERY BANNER
        if (ctrl.isActiveActorDisconnected) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF2B1206),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFF59E0B),
                width: 1.8,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '⚠️ @${(ctrl.disconnectedActiveHandle ?? 'ACTOR').toUpperCase()} '
                    'LOST CONNECTION — WAITING ${ctrl.disconnectCountdownSeconds}s...',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFBBF24),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'If they reconnect in time they resume seamlessly; otherwise the room auto-advances.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFFFDE68A)),
                ),
                if (ctrl.isLocalHost) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF59E0B),
                        foregroundColor: const Color(0xFF07090E),
                      ),
                      onPressed: () => ctrl.hostSkipActiveTurn(),
                      icon: const Icon(Icons.skip_next_rounded),
                      label: const Text(
                        '⏭️ SKIP TO NEXT ACTOR',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // LIVE STAGE STATUS MONITOR CARD
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1A0A14), Color(0xFF0C101B)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFFE11342).withValues(alpha: 0.75),
              width: 1.6,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE11342),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '🔴 ON STAGE NOW',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        active != null
                            ? '@${active.stageHandle} (${active.platformTag})'
                            : 'SOUNDSTAGE ACTIVE',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  if (secs > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF07090E),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFFD700)),
                      ),
                      child: Text(
                        '${secs}s',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFD700),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: step.stageProgressFraction),
                  duration: const Duration(milliseconds: 350),
                  builder: (context, value, _) {
                    return LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: const Color(0xFF1E293B),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        step == OnlineActorStep.curveballActive
                            ? const Color(0xFFF59E0B)
                            : step == OnlineActorStep.aiJudging
                                ? const Color(0xFF0CB6D4)
                                : const Color(0xFFE11342),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'LIVE STEP: ${step.label}  ·  PRE-ROLL → ACTING LIVE → CURVEBALL → AI JUDGING → ✅ DONE',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE11342),
                          foregroundColor: const Color(0xFFF5DEB3),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _openLiveStageAudiencePeek,
                        icon: const Icon(Icons.visibility_rounded, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '👀 WATCH LIVE STAGE & THROW HYPE',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // INTERACTIVE BACKSTAGE STATIONS (3 TABS)
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0E1320),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFFFFD700).withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            children: [
              TabBar(
                controller: _stationTabController,
                indicatorColor: const Color(0xFFFFD700),
                labelColor: const Color(0xFFFFD700),
                unselectedLabelColor: const Color(0xFF94A3B8),
                tabs: const [
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'REHEARSE SCRIPT',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'WARDROBE & LOOK',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'BACKSTAGE CHECK',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 360,
                child: TabBarView(
                  controller: _stationTabController,
                  children: [
                    _buildRehearseScriptTab(ctrl),
                    _buildWardrobeLookTab(ctrl),
                    _buildBackstageCheckTab(ctrl),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRehearseScriptTab(OnlineTurnSyncController ctrl) {
    final scene = ctrl.session.activeScene ??
        kBuiltInSceneVault[ctrl.session.selectedCategory]?.first ??
        kBuiltInSceneVault[SceneCategory.era1970To1999]!.first;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  scene.title,
                  style: GoogleFonts.cinzel(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFFFFD700),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0CB6D4).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF0CB6D4)),
                ),
                child: Text(
                  scene.emotionalTarget.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'CHARACTER: ${scene.characterName} · ${scene.filmOrSeries} (${scene.releaseYear})',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Text(
              scene.promptScript,
              style: const TextStyle(
                fontSize: 14,
                height: 1.55,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1406),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFFFD700).withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "DIRECTOR'S CUE & COACHING TIP",
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  scene.directorCue,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '🔒 Surprise 15-second Curveballs stay hidden until you step under the stage lights.',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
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

  Widget _buildWardrobeLookTab(OnlineTurnSyncController ctrl) {
    final currentAvatarId = AuthService.instance.currentUserAvatar;

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemCount: kFourteenAvatarArchetypes.length,
      itemBuilder: (context, index) {
        final archetype = kFourteenAvatarArchetypes[index];
        final selected = archetype.id == currentAvatarId;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              HapticFeedback.mediumImpact();
              unawaited(SoundstageAudioController.instance.playClickSfx());
              await AuthService.instance.updateAvatarArchetype(archetype.id);
              await ctrl.broadcastLocalAvatarSwap(archetype.id);
              if (mounted) setState(() {});
            },
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF281A08)
                    : const Color(0xFF090D16),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? const Color(0xFFFFD700)
                      : const Color(0xFF1E293B),
                  width: selected ? 2.0 : 1.0,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  BoondocksAvatarPortrait(
                    archetype: archetype,
                    size: 56,
                    isSelected: selected,
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      archetype.name,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: selected
                            ? const Color(0xFFFFD700)
                            : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBackstageCheckTab(OnlineTurnSyncController ctrl) {
    final profile = AuthService.instance.currentProfile;
    final hasFaceBaseline = profile?.facialBaseline != null;
    final hasVoiceBaseline = profile?.voiceBaseline != null;
    final messages = ctrl.backstageMessages;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildReadinessPill(
                  icon: Icons.face_retouching_natural_rounded,
                  label: hasFaceBaseline ? 'FACE CALIBRATED' : 'FACE READY',
                  color: hasFaceBaseline
                      ? const Color(0xFF10B981)
                      : const Color(0xFF0CB6D4),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildReadinessPill(
                  icon: Icons.mic_rounded,
                  label: hasVoiceBaseline ? 'VOICE CALIBRATED' : 'MIC READY',
                  color: hasVoiceBaseline
                      ? const Color(0xFF10B981)
                      : const Color(0xFF0CB6D4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'QUICK BACKSTAGE HYPE CHIPS',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: Color(0xFFF5DEB3),
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickHypeChips.map((chip) {
              return SizedBox(
                height: 44,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFFD700),
                    side: BorderSide(
                      color: const Color(0xFFFFD700).withValues(alpha: 0.55),
                    ),
                    backgroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: () => ctrl.sendBackstageHypeChip(chip),
                  child: Text(
                    chip,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: messages.isEmpty
                ? const Text(
                    'Tap a quick hype chip above to cheer on the cast backstage.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: messages.reversed.take(6).map((msg) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '@${msg.senderHandle}: ',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0CB6D4),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                msg.text,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(growable: false),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadinessPill({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Synchronized Premiere Awards / Round Leaderboard shown simultaneously to
  /// all cast members once every player has `hasFinishedTurn == true`.
  Widget _buildSynchronizedAwardsFinale(OnlineTurnSyncController ctrl) {
    final sortedCast = List<OnlineCastMember>.from(ctrl.castOrder)
      ..sort(
        (a, b) => (b.roundScore ?? 0.0).compareTo(a.roundScore ?? 0.0),
      );
    final winner = sortedCast.isNotEmpty ? sortedCast.first : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        if (winner != null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF3B2406), Color(0xFF0E1320)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFFFD700),
                width: 2.2,
              ),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.emoji_events_rounded,
                  color: Color(0xFFFFD700),
                  size: 42,
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'ROUND ${ctrl.currentRound} WINNER',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                BoondocksAvatarPortrait(
                  archetype: resolveAvatarArchetype(winner.avatarId),
                  size: 76,
                  isSelected: true,
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '@${winner.stageHandle}',
                    style: GoogleFonts.cinzel(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${(winner.roundScore ?? 0.0).toStringAsFixed(1)} PTS · ${winner.platformTag}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF34D399),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Builder(
          builder: (BuildContext context) {
            final List<CastMemberTelemetrySnapshot> telemetryCast =
                List<CastMemberTelemetrySnapshot>.generate(
              sortedCast.length,
              (int idx) {
                final OnlineCastMember m = sortedCast[idx];
                final double baseScore =
                    (m.roundScore ?? 78.0).clamp(0.0, 100.0).toDouble();
                final int seed = m.profileId.codeUnits.fold<int>(
                  0,
                  (int a, int b) => a + b,
                );
                return CastMemberTelemetrySnapshot(
                  profileId: m.profileId,
                  stageHandle: m.stageHandle,
                  avatarId: m.avatarId,
                  compositeScore: baseScore,
                  deadpanControlScore:
                      (baseScore + ((seed % 7) - 3) * 1.4).clamp(50.0, 99.5).toDouble(),
                  twistCurveballScore:
                      (baseScore + (((seed >> 2) % 9) - 4) * 1.3).clamp(50.0, 99.5).toDouble(),
                  vocalCommandScore:
                      (baseScore + (((seed >> 4) % 7) - 3) * 1.5).clamp(50.0, 99.5).toDouble(),
                  turnCadenceGapSeconds: 1.4 + (idx * 0.35),
                );
              },
            );
            final bool isScreenTestDuet =
                widget.lobbySession.activeScene?.duetLeadA.trim().isNotEmpty ==
                        true &&
                    sortedCast.length >= 2;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                CastSuperlativesSectionWidget(
                  cast: telemetryCast,
                  isScreenTestDuet: isScreenTestDuet,
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFFD700),
                      side: const BorderSide(
                        color: Color(0xFFFFD700),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CastSuperlativesScreen(
                            matchHeadline:
                                'ROUND ${ctrl.currentRound} ACADEMY SUPERLATIVES',
                            cast: telemetryCast,
                            isScreenTestDuet: isScreenTestDuet,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.emoji_events_rounded, size: 18),
                    label: const Text(
                      'VIEW FULL SUPERLATIVES SHOWCASE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        const Text(
          'FULL CAST SCORECARD',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.9,
            color: Color(0xFFF5DEB3),
          ),
        ),
        const SizedBox(height: 10),
        ...List<Widget>.generate(sortedCast.length, (i) {
          final m = sortedCast[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1320),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: i == 0
                      ? const Color(0xFFFFD700)
                      : const Color(0xFF10B981).withValues(alpha: 0.55),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '#${i + 1}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: i == 0
                            ? const Color(0xFFFFD700)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  BoondocksAvatarPortrait(
                    archetype: resolveAvatarArchetype(m.avatarId),
                    size: 44,
                    isSelected: i == 0,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '@${m.stageHandle}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 13,
                              color: Color(0xFF10B981),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'DONE · ${m.platformTag}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF34D399),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    (m.roundScore ?? 0.0).toStringAsFixed(1),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 14),
        if (ctrl.isLocalHost)
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: const Color(0xFF07090E),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () async {
                HapticFeedback.heavyImpact();
                await ctrl.startNextRound();
                if (!mounted) return;
                if (ctrl.isLocalActorOnStage) {
                  await _launchLocalActorOntoStage();
                }
              },
              icon: const Icon(Icons.replay_rounded),
              label: const Text(
                '🎬 NEXT ROUND',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1320),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: const Text(
              'Waiting for the Host to call Next Round or return to Green Room...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: Color(0xFF94A3B8),
              ),
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(
          height: 50,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFF5DEB3),
              side: const BorderSide(color: Color(0xFF475569)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).maybePop();
            },
            icon: const Icon(Icons.meeting_room_rounded),
            label: const Text(
              'RETURN TO GREEN ROOM',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
