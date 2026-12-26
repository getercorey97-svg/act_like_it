import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'mode_setup_config.dart';

/// Metadata describing one of the 8 committed animated feature tutorials inside
/// `assets/tutorials/`.
class FeatureTutorialSpec {
  final FeatureTutorialKey key;
  final String assetBaseName;
  final String title;
  final String badgeTag;
  final String whatItDoes;
  final String judgingImpact;
  final Color accentColor;
  final IconData icon;

  const FeatureTutorialSpec({
    required this.key,
    required this.assetBaseName,
    required this.title,
    required this.badgeTag,
    required this.whatItDoes,
    required this.judgingImpact,
    required this.accentColor,
    required this.icon,
  });

  String get stillAssetPath => 'assets/tutorials/$assetBaseName.webp';
  String get videoAssetPath => 'assets/tutorials/$assetBaseName.mp4';
}

/// Canonical 1:1 registry mapping every `FeatureTutorialKey` to its committed
/// `.webp` poster + muted `1280x720` `.mp4` loop in `assets/tutorials/`.
const Map<FeatureTutorialKey, FeatureTutorialSpec> kFeatureTutorialRegistry =
    <FeatureTutorialKey, FeatureTutorialSpec>{
  FeatureTutorialKey.guidedFlowWrap: FeatureTutorialSpec(
    key: FeatureTutorialKey.guidedFlowWrap,
    assetBaseName: 'tut_01_guided_flow_wrap',
    title: 'Guided 5-Beat Flow & Wrap-When-Done',
    badgeTag: 'SOLO PACING',
    whatItDoes:
        'Rehearse untimed, act at your own tempo, and tap I\'M DONE — CUT! when you finish.',
    judgingImpact:
        'Eliminates rushed reads so your final 1.75s expression hold lands on peak keyframes.',
    accentColor: Color(0xFFFFD700),
    icon: Icons.movie_creation_rounded,
  ),
  FeatureTutorialKey.underLensBeats: FeatureTutorialSpec(
    key: FeatureTutorialKey.underLensBeats,
    assetBaseName: 'tut_02_underlens_beats',
    title: 'Under-Lens Eye-Line & Glanceable Beats',
    badgeTag: 'TELEPROMPTER',
    whatItDoes:
        'Docks 2 clean script lines right under your lens with subtle cue icons (↓ WHISPER, ↑ PROJECT).',
    judgingImpact:
        'Boosts Eye-Line Lock and rewards natural 0.4s–1.8s theatrical pauses without dead-air penalties.',
    accentColor: Color(0xFF0CB6D4),
    icon: Icons.visibility_rounded,
  ),
  FeatureTutorialKey.curveballForeshadow: FeatureTutorialSpec(
    key: FeatureTutorialKey.curveballForeshadow,
    assetBaseName: 'tut_03_curveball_foreshadow',
    title: 'Sentence-Boundary Curveball & Foreshadow',
    badgeTag: 'IMPROV TWIST',
    whatItDoes:
        'Fires a midpoint twist at a natural sentence break after a calm 2.5s countdown.',
    judgingImpact:
        'Starts the pivot stopwatch when the twist opens so judges score true adaptability.',
    accentColor: Color(0xFFF59E0B),
    icon: Icons.bolt_rounded,
  ),
  FeatureTutorialKey.stoneFacedHazard: FeatureTutorialSpec(
    key: FeatureTutorialKey.stoneFacedHazard,
    assetBaseName: 'tut_04_stone_faced_hazard',
    title: 'Stone-Faced No-Laugh Hazard',
    badgeTag: 'METHOD HAZARD',
    whatItDoes:
        'Hold a razor-serious deadpan while comedic distractions try to crack your composure.',
    judgingImpact:
        'Uses calibrated smile-break thresholds, with a fair +0.08 buffer for uncalibrated guests.',
    accentColor: Color(0xFFE11342),
    icon: Icons.sentiment_neutral_rounded,
  ),
  FeatureTutorialKey.duetCoStarBeacon: FeatureTutorialSpec(
    key: FeatureTutorialKey.duetCoStarBeacon,
    assetBaseName: 'tut_05_duet_costar_beacon',
    title: 'Co-Star Turn Beacon & Screen Test Duet',
    badgeTag: 'CO-STAR / DUET',
    whatItDoes:
        'Alternates Cyan Co-Star lines with a gold GET READY cue before handing you the floor.',
    judgingImpact:
        'Pauses dead-air timers during Co-Star lines while keeping studio mic capture locked.',
    accentColor: Color(0xFF0CB6D4),
    icon: Icons.record_voice_over_rounded,
  ),
  FeatureTutorialKey.voiceRadioDrama: FeatureTutorialSpec(
    key: FeatureTutorialKey.voiceRadioDrama,
    assetBaseName: 'tut_06_voice_radio_drama',
    title: 'Voice-Only Radio Drama Mode',
    badgeTag: 'AUDIO ONLY',
    whatItDoes:
        'Turns off camera capture to spotlight pure voice acting, cadence, and vocal projection.',
    judgingImpact:
        'Shifts judging weight completely onto vocal prosody, dynamic range, and mic clarity.',
    accentColor: Color(0xFFA855F7),
    icon: Icons.mic_rounded,
  ),
  FeatureTutorialKey.multiplayerFixedTimer: FeatureTutorialSpec(
    key: FeatureTutorialKey.multiplayerFixedTimer,
    assetBaseName: 'tut_07_multiplayer_fixed_timer',
    title: 'Multiplayer Fixed Timer & Backstage Lounge',
    badgeTag: 'MULTIPLAYER',
    whatItDoes:
        'Locks every actor to a synchronized 30s, 45s, or 60s clock while rivals watch live.',
    judgingImpact:
        'Keeps cast rounds fair with transparent AI, Peer, and Social judging totaling 100%.',
    accentColor: Color(0xFFE11342),
    icon: Icons.timer_rounded,
  ),
  FeatureTutorialKey.calibrationJudging: FeatureTutorialSpec(
    key: FeatureTutorialKey.calibrationJudging,
    assetBaseName: 'tut_08_calibration_judging',
    title: 'Biometric Calibration & Tri-Modal Judging',
    badgeTag: 'JUDGING ENGINE',
    whatItDoes:
        'Personalizes facial delta thresholds and vocal dynamic range to your face and room.',
    judgingImpact:
        'Unlocks the emerald CALIBRATED ✓ badge and sends personalized baselines to the AI panel.',
    accentColor: Color(0xFF10B981),
    icon: Icons.auto_awesome_rounded,
  ),
};

/// Docked 16:9 Live Animated Feature Tutorial Theater displayed at the top of
/// `ModeSetupDeckScreen`.
///
/// Zero-flash playback architecture:
/// 1. Immediately paints the matching committed `.webp` still (`BoxFit.cover`).
/// 2. Initializes the muted `1280x720` `.mp4` via
///    `VideoPlayerController.asset(..., videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true))`
///    off-thread with volume `0.0` and `setLooping(true)`.
/// 3. Smoothly cross-fades via `AnimatedOpacity` once initialized, cleanly
///    disposes prior controllers on tutorial switch or unmount, pauses/resumes
///    with `WidgetsBindingObserver`, and falls back safely to the 60fps
///    cel-shaded `ProceduralTutorialStagePainter` if decoding fails.
class FeatureTutorialTheater extends StatefulWidget {
  final FeatureTutorialKey tutorialKey;
  final String statusLabel;
  final bool statusActive;
  final double? mediaHeight;
  final bool compactCopy;

  const FeatureTutorialTheater({
    super.key,
    required this.tutorialKey,
    required this.statusLabel,
    required this.statusActive,
    this.mediaHeight,
    this.compactCopy = false,
  });

  @override
  State<FeatureTutorialTheater> createState() => _FeatureTutorialTheaterState();
}

class _FeatureTutorialTheaterState extends State<FeatureTutorialTheater>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _fallbackAnim;
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  bool _videoFailed = false;
  bool _stillFailed = false;
  int _loadGeneration = 0;

  FeatureTutorialSpec get _spec =>
      kFeatureTutorialRegistry[widget.tutorialKey] ??
      kFeatureTutorialRegistry[FeatureTutorialKey.guidedFlowWrap]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fallbackAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
    unawaited(_loadVideoForCurrentSpec());
  }

  @override
  void didUpdateWidget(covariant FeatureTutorialTheater oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tutorialKey != widget.tutorialKey) {
      _stillFailed = false;
      unawaited(_loadVideoForCurrentSpec());
    }
  }

  Timer? _resumeRecoveryTimer;
  bool _wasPausedByLifecycle = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _resumeRecoveryTimer?.cancel();
      _resumeRecoveryTimer = null;
      _wasPausedByLifecycle = true;
      final controller = _videoController;
      if (controller != null && controller.value.isInitialized) {
        unawaited(controller.pause());
      }
    } else if (state == AppLifecycleState.resumed &&
        _wasPausedByLifecycle &&
        mounted) {
      _wasPausedByLifecycle = false;
      _resumeRecoveryTimer?.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _resumeRecoveryTimer?.cancel();
        _resumeRecoveryTimer = Timer(const Duration(milliseconds: 350), () {
          if (!mounted) return;
          unawaited(_recoverVideoAfterLifecycleResume());
        });
      });
    }
  }

  Future<void> _recoverVideoAfterLifecycleResume() async {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      unawaited(_loadVideoForCurrentSpec());
      return;
    }
    try {
      await controller.setVolume(0.0);
      await controller.play().timeout(const Duration(seconds: 2));
    } catch (_) {
      if (mounted) {
        unawaited(_loadVideoForCurrentSpec());
      }
    }
  }

  Future<void> _disposeActiveController() async {
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      try {
        await old.pause();
      } catch (_) {}
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<void> _loadVideoForCurrentSpec() async {
    final int gen = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _videoReady = false;
        _videoFailed = false;
      });
    }
    await _disposeActiveController();
    if (!mounted || gen != _loadGeneration) return;

    final String videoPath = _spec.videoAssetPath;
    VideoPlayerController? controller;
    try {
      controller = VideoPlayerController.asset(
        videoPath,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await controller.initialize();
      if (!mounted || gen != _loadGeneration) {
        await controller.dispose();
        return;
      }
      await controller.setVolume(0.0);
      await controller.setLooping(true);
      await controller.play();
      if (!mounted || gen != _loadGeneration) {
        await controller.dispose();
        return;
      }
      _videoController = controller;
      setState(() {
        _videoReady = true;
        _videoFailed = false;
      });
    } catch (e) {
      debugPrint('FeatureTutorialTheater fallback for $videoPath: $e');
      if (controller != null) {
        try {
          await controller.dispose();
        } catch (_) {}
      }
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _videoReady = false;
        _videoFailed = true;
      });
    }
  }

  @override
  void dispose() {
    _resumeRecoveryTimer?.cancel();
    _resumeRecoveryTimer = null;
    _loadGeneration += 1;
    WidgetsBinding.instance.removeObserver(this);
    _fallbackAnim.dispose();
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      unawaited(old.dispose());
    }
    super.dispose();
  }

  Widget _buildVideoStage(FeatureTutorialSpec spec) {
    final controller = _videoController;
    final bool showVideo = _videoReady &&
        !_videoFailed &&
        controller != null &&
        controller.value.isInitialized &&
        controller.value.size.width > 0 &&
        controller.value.size.height > 0;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Layer 0: Always-ready cel-shaded fallback canvas (zero black frames)
          AnimatedBuilder(
            animation: _fallbackAnim,
            builder: (context, _) {
              return CustomPaint(
                painter: ProceduralTutorialStagePainter(
                  tutorialKey: spec.key,
                  progress: _fallbackAnim.value,
                  accentColor: spec.accentColor,
                ),
              );
            },
          ),

          // Layer 1: Instant committed .webp poster (BoxFit.cover, zero flash)
          if (!_stillFailed)
            Image.asset(
              spec.stillAssetPath,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_stillFailed) {
                    setState(() => _stillFailed = true);
                  }
                });
                return const SizedBox.shrink();
              },
            ),

          // Layer 2: Smooth cross-fade into muted 1280x720 looping .mp4
          AnimatedOpacity(
            opacity: showVideo ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: showVideo
                ? SizedBox.expand(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: controller.value.size.width,
                        height: controller.value.size.height,
                        child: VideoPlayer(controller),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          // Layer 3: Subtle cinematic vignette for crisp HUD badges
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    const Color(0xFF07090E).withValues(alpha: 0.50),
                    Colors.transparent,
                    const Color(0xFF07090E).withValues(alpha: 0.78),
                  ],
                  stops: const <double>[0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),

          // Top badges: Feature Category + Live ON/OFF/Value Status Pill
          Positioned(
            top: 8,
            left: 10,
            right: 10,
            child: Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xD907090E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: spec.accentColor.withValues(alpha: 0.78),
                        width: 1.1,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(spec.icon, size: 13, color: spec.accentColor),
                          const SizedBox(width: 5),
                          Text(
                            'LIVE DEMO · ${spec.badgeTag}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                              color: spec.accentColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: widget.statusActive
                        ? const Color(0xE6064E3B)
                        : const Color(0xE61E293B),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: widget.statusActive
                          ? const Color(0xFF10B981)
                          : const Color(0xFF64748B),
                      width: 1.2,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.statusLabel.toUpperCase(),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                        color: widget.statusActive
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Bottom title overlay inside the 16:9 viewport
          Positioned(
            left: 10,
            right: 10,
            bottom: 8,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                spec.title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  shadows: <Shadow>[
                    Shadow(color: Colors.black, blurRadius: 8),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    final Widget mediaViewport = widget.mediaHeight != null
        ? SizedBox(
            height: widget.mediaHeight,
            width: double.infinity,
            child: _buildVideoStage(spec),
          )
        : AspectRatio(
            aspectRatio: 16 / 9,
            child: _buildVideoStage(spec),
          );

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C101B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: spec.accentColor.withValues(alpha: 0.65),
          width: 1.5,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: spec.accentColor.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          mediaViewport,
          Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              widget.compactCopy ? 8 : 10,
              12,
              widget.compactCopy ? 9 : 11,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WHAT IT DOES: ',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.0,
                        fontWeight: FontWeight.w900,
                        color: spec.accentColor,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        spec.whatItDoes,
                        maxLines: 3,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 11.2,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFF1F5F9),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'JUDGING & CAL: ',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.0,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        spec.judgingImpact,
                        maxLines: 3,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 11.0,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 60fps cel-shaded safety fallback painter rendered beneath `.webp`/`.mp4`
/// assets (and shown gracefully if any device codec ever fails to decode).
class ProceduralTutorialStagePainter extends CustomPainter {
  final FeatureTutorialKey tutorialKey;
  final double progress;
  final Color accentColor;

  const ProceduralTutorialStagePainter({
    required this.tutorialKey,
    required this.progress,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Color(0xFF07090E),
          Color(0xFF121827),
          Color(0xFF1F0A14),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final double phase = progress * 2.0 * math.pi;
    final Offset center = Offset(size.width * 0.5, size.height * 0.52);

    // Cinema stage spotlight beams
    final beamPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;
    final double sweepX = size.width * (0.5 + 0.18 * math.sin(phase));
    final beamPath = Path()
      ..moveTo(size.width * 0.5, 0)
      ..lineTo(sweepX - size.width * 0.24, size.height)
      ..lineTo(sweepX + size.width * 0.24, size.height)
      ..close();
    canvas.drawPath(beamPath, beamPaint);

    // Animated stage ring & cel-shaded accent arcs
    final double baseRadius = math.min(size.width, size.height) * 0.24;
    final ringPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: baseRadius),
      phase,
      math.pi * 1.35,
      false,
      ringPaint,
    );

    final innerPaint = Paint()
      ..color = const Color(0xFF0CB6D4).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: baseRadius * 0.72),
      -phase * 1.2,
      math.pi * 1.1,
      false,
      innerPaint,
    );

    // Subtle graphic-novel kinetic bars
    final barPaint = Paint()
      ..color = const Color(0xFFFFD700).withValues(alpha: 0.24)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 7; i++) {
      final double x = size.width * (0.14 + (i * 0.12));
      final double h = 10.0 + (16.0 * (0.5 + 0.5 * math.sin(phase + i * 0.85)));
      canvas.drawLine(
        Offset(x, size.height * 0.78 - h * 0.5),
        Offset(x, size.height * 0.78 + h * 0.5),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ProceduralTutorialStagePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.tutorialKey != tutorialKey ||
        oldDelegate.accentColor != accentColor;
  }
}
