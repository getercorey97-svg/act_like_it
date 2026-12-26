import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../auth/auth_service.dart';
import '../story/living_media_card.dart';
import 'intro_cinematic.dart';

/// Identifies which bespoke First-Person Cell-Shaded transition sequence
/// plays before routing to a target destination from the Red Carpet.
enum BespokeTransitionType {
  /// Door 1 (Premiere Clapperboard): Heavy cell-shaded clapperboard snaps
  /// shut directly in the camera lens with Limelight Gold impact rays.
  clapperboardSnap,

  /// Door 2 ("On Air" Stage Light / 6-Digit Room): Heavy soundstage door slams
  /// shut in the user's face and the crimson "ON AIR" light flares overhead.
  soundstageDoorSlam,

  /// Door 3 (Velvet Rope / 18+ After-Hours): The cell-shaded "Mob Boss"
  /// unhooks the crimson velvet rope and exhales thick cigar smoke across the lens.
  mobBossCigarSmoke,

  /// Door 4 (Golden Statuette / Trophy Vault): Heavy Velvet Carpet Crimson
  /// stage curtains with Limelight Gold braided tassels draw open in POV.
  velvetCurtainDraw,

  /// Doors 5–6 (Director's Viewfinder & Vintage Box Office): A vintage press
  /// flashbulb pops directly in the camera lens with halftone rays.
  vintageFlashbulbPop,

  /// Silver Elevator ("The Cutting Room Floor"): Security guards press the
  /// elevator call button, unhook the red velvet rope, and the doors glide.
  silverElevatorVelvetRope,

  /// Sign-In -> Main Dashboard: Crimson Velvet Curtain Parting + 24K Gold Lens Bloom.
  crimsonVelvetCurtain,

  /// Dashboard Card 1 (Story Mode): Golden Studio Gate Push-In.
  studioGatePushIn,

  /// Dashboard Card 2 (Quick Play / Couch Pass & Play): Clapperboard Wipe.
  clapperboardWipe,

  /// Dashboard Card 3 (Multiplayer Soundstage): Dual Spotlight Sweep.
  spotlightSweep,

  /// Dashboard Card 4 (Dressing Room): Velvet Mirror Slide.
  velvetMirrorSlide,

  /// Dashboard Card 5 (VIP Box Office): 24K Gold Ticket Flip.
  goldTicketFlip,

  /// Dashboard Card 6 (Settings): Precision Studio Console Iris.
  consoleIris,

  /// Dashboard Card 7 (Instructions): Film-Reel Aperture Shutter.
  apertureShutter,

  /// Transition 1 (`IntroCinematicScreen` -> `LoginScreen`): Premiere Red Carpet Intro Cut video.
  introToLoginPremiere,

  /// Transition 3 (Dashboard / Lobby -> `LiveKitSoundstageScreen`): Camera Aperture Soundstage Entry video.
  soundstageApertureEntry,

  /// Transition 4 (`CouchPassPlayMatchRunner` Pass-the-Phone Handoff): Spotlight Whip-Pan video.
  couchSpotlightHandoff,

  /// Transition 5 (Stage Take -> `TriModalJudgingScreen` Verdict): 24K Gold Academy Envelope Reveal video.
  verdictEnvelopeReveal,

  /// Dashboard 1 (2027 Escalade) -> Dashboard 2 (Red Carpet Premiere Lot):
  /// Signature Escalade door step-out video (`assets/videos/trans_limo_door_step_out.mp4`).
  limoDoorStepOut,

  /// Dashboard 1 (2027 Escalade) -> Unified Settings Command Dashboard:
  /// Privacy Partition -> Mixing Console transition (optional `trans_limo_to_settings.mp4`
  /// with instant 60fps procedural fallback).
  limoToSettingsPartition,

  /// Future-ready optional transition slots (auto-play .mp4 if uploaded, instant 60fps fallback today).
  toDailyCall,
  toWarmupDojo,
  toWritersRoom,
  premiereReelShutter,
}

/// MODULE 3: Bespoke First-Person Transition Engine (`lib/ui/transitions.dart`).
/// Wraps route navigation in a high-contrast cell-shaded first-person
/// sequence tailored to the specific Red Carpet door or portal tapped.
class BespokeTransitionEngine {
  /// Strict Hero flightShuttleBuilder containing a `ClipRRect` and `FadeTransition`
  /// so transitioning Hero avatars and tickets morph cleanly within their bounding
  /// boxes without bleeding across the screen ("Scrolling Face" Hero Bleed fix).
  static Widget buildClippedHeroFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final Hero toHero = toHeroContext.widget as Hero;
    final fadeAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubic,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.hardEdge,
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.84, end: 1.0).animate(fadeAnimation),
        child: Material(
          type: MaterialType.transparency,
          child: toHero.child,
        ),
      ),
    );
  }

  /// Plays real bundled studio `.mp3` transition stingers via [SoundstageAudioController]
  /// (ZERO procedural audio synthesizers).
  static Future<void> playTransitionSoundEffect(
    BespokeTransitionType type,
  ) async {
    try {
      final audio = SoundstageAudioController.instance;
      switch (type) {
        case BespokeTransitionType.introToLoginPremiere:
        case BespokeTransitionType.crimsonVelvetCurtain:
        case BespokeTransitionType.goldTicketFlip:
        case BespokeTransitionType.limoDoorStepOut:
          HapticFeedback.heavyImpact();
          await audio.playPremiereStinger();
          break;
        case BespokeTransitionType.verdictEnvelopeReveal:
          HapticFeedback.heavyImpact();
          await audio.playVerdictFanfare();
          break;
        case BespokeTransitionType.clapperboardSnap:
        case BespokeTransitionType.clapperboardWipe:
        case BespokeTransitionType.soundstageDoorSlam:
        case BespokeTransitionType.soundstageApertureEntry:
        case BespokeTransitionType.couchSpotlightHandoff:
        case BespokeTransitionType.studioGatePushIn:
        case BespokeTransitionType.spotlightSweep:
        case BespokeTransitionType.velvetMirrorSlide:
        case BespokeTransitionType.velvetCurtainDraw:
        case BespokeTransitionType.silverElevatorVelvetRope:
        case BespokeTransitionType.consoleIris:
        case BespokeTransitionType.apertureShutter:
        case BespokeTransitionType.limoToSettingsPartition:
        case BespokeTransitionType.toDailyCall:
        case BespokeTransitionType.toWarmupDojo:
        case BespokeTransitionType.toWritersRoom:
          HapticFeedback.mediumImpact();
          await audio.playTransitionBrassHit();
          break;
        case BespokeTransitionType.vintageFlashbulbPop:
        case BespokeTransitionType.mobBossCigarSmoke:
        case BespokeTransitionType.premiereReelShutter:
          HapticFeedback.mediumImpact();
          await audio.playShutterFlash();
          break;
      }
    } catch (_) {}
  }

  /// Resolves the exact committed (or future-ready optional) transition `.mp4`
  /// path in `assets/videos/`. Optional future `.mp4` paths automatically verify
  /// existence via `rootBundle` inside [BespokeVideoStingerOverlay] and render
  /// the bespoke 60fps Midnight Premiere & 24K Gold fallback immediately until uploaded.
  static String? videoAssetFor(BespokeTransitionType type) {
    switch (type) {
      case BespokeTransitionType.introToLoginPremiere:
        return DashboardMediaRegistry.transitionIntroToLogin;
      case BespokeTransitionType.crimsonVelvetCurtain:
        return DashboardMediaRegistry.transitionLoginToDashboard;
      case BespokeTransitionType.soundstageApertureEntry:
      case BespokeTransitionType.soundstageDoorSlam:
        return DashboardMediaRegistry.transitionSoundstageEntry;
      case BespokeTransitionType.couchSpotlightHandoff:
        return DashboardMediaRegistry.transitionCouchHandoff;
      case BespokeTransitionType.verdictEnvelopeReveal:
        return DashboardMediaRegistry.transitionVerdictReveal;
      case BespokeTransitionType.limoDoorStepOut:
        return DashboardMediaRegistry.transitionLimoDoorStepOut;
      case BespokeTransitionType.limoToSettingsPartition:
        return DashboardMediaRegistry.transitionLimoToSettings;
      case BespokeTransitionType.toDailyCall:
        return DashboardMediaRegistry.transitionToDailyCall;
      case BespokeTransitionType.toWarmupDojo:
        return DashboardMediaRegistry.transitionToWarmupDojo;
      case BespokeTransitionType.toWritersRoom:
        return DashboardMediaRegistry.transitionToWritersRoom;
      case BespokeTransitionType.premiereReelShutter:
        return DashboardMediaRegistry.transitionPremiereReelShutter;
      default:
        return null;
    }
  }

  static Duration _forwardDurationFor(BespokeTransitionType type) {
    switch (type) {
      case BespokeTransitionType.silverElevatorVelvetRope:
        return const Duration(milliseconds: 1100);
      case BespokeTransitionType.crimsonVelvetCurtain:
      case BespokeTransitionType.introToLoginPremiere:
      case BespokeTransitionType.soundstageApertureEntry:
      case BespokeTransitionType.couchSpotlightHandoff:
      case BespokeTransitionType.verdictEnvelopeReveal:
      case BespokeTransitionType.limoDoorStepOut:
      case BespokeTransitionType.limoToSettingsPartition:
      case BespokeTransitionType.toDailyCall:
      case BespokeTransitionType.toWarmupDojo:
      case BespokeTransitionType.toWritersRoom:
      case BespokeTransitionType.premiereReelShutter:
        return const Duration(milliseconds: 240);
      case BespokeTransitionType.studioGatePushIn:
      case BespokeTransitionType.clapperboardWipe:
      case BespokeTransitionType.spotlightSweep:
      case BespokeTransitionType.velvetMirrorSlide:
      case BespokeTransitionType.goldTicketFlip:
      case BespokeTransitionType.consoleIris:
      case BespokeTransitionType.apertureShutter:
        return const Duration(milliseconds: 520);
      default:
        return const Duration(milliseconds: 780);
    }
  }

  static CustomPainter _fallbackPainterFor(
    BespokeTransitionType type,
    double progress,
  ) {
    switch (type) {
      case BespokeTransitionType.limoToSettingsPartition:
        return _PrivacyPartitionConsoleTransitionPainter(progress: progress);
      case BespokeTransitionType.limoDoorStepOut:
      case BespokeTransitionType.crimsonVelvetCurtain:
      case BespokeTransitionType.velvetCurtainDraw:
      case BespokeTransitionType.velvetMirrorSlide:
        return _VelvetCurtainDrawTransitionPainter(progress: progress);
      case BespokeTransitionType.soundstageApertureEntry:
      case BespokeTransitionType.soundstageDoorSlam:
      case BespokeTransitionType.studioGatePushIn:
      case BespokeTransitionType.toWarmupDojo:
        return _SoundstageDoorSlamTransitionPainter(progress: progress);
      case BespokeTransitionType.clapperboardSnap:
      case BespokeTransitionType.clapperboardWipe:
      case BespokeTransitionType.toWritersRoom:
        return _ClapperboardSnapTransitionPainter(progress: progress);
      case BespokeTransitionType.mobBossCigarSmoke:
        return _MobBossCigarSmokeTransitionPainter(progress: progress);
      default:
        return _VintageFlashbulbPopTransitionPainter(progress: progress);
    }
  }

  static PageRouteBuilder<T> _buildRoute<T>({
    required BespokeTransitionType type,
    required Widget destination,
  }) {
    final activeArchetypeId = AuthService.instance.currentUserAvatar;
    final chosenArchetype = resolveAvatarArchetype(activeArchetypeId);
    final duration = _forwardDurationFor(type);
    final reverseDuration =
        type == BespokeTransitionType.silverElevatorVelvetRope
            ? const Duration(milliseconds: 500)
            : const Duration(milliseconds: 280);
    final String? videoAssetPath = videoAssetFor(type);

    if (videoAssetPath != null) {
      return PageRouteBuilder<T>(
        transitionDuration: duration,
        reverseTransitionDuration: reverseDuration,
        pageBuilder: (context, animation, secondaryAnimation) =>
            _VideoTransitionRouteShell(
          videoAssetPath: videoAssetPath,
          fallbackPainterBuilder: (progress) =>
              _fallbackPainterFor(type, progress),
          child: destination,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return ColoredBox(
            color: const Color(0xFF07090E),
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: child,
            ),
          );
        },
      );
    }

    return PageRouteBuilder<T>(
      transitionDuration: duration,
      reverseTransitionDuration: reverseDuration,
      pageBuilder: (context, animation, secondaryAnimation) => destination,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return ColoredBox(
          color: const Color(0xFF07090E),
          child: _BespokeFirstPersonTransitionStage(
            animation: animation,
            type: type,
            playerArchetype: chosenArchetype,
            child: child,
          ),
        );
      },
    );
  }

  static PageRouteBuilder<T> buildRoute<T>({
    required BespokeTransitionType type,
    required Widget destination,
  }) =>
      _buildRoute<T>(type: type, destination: destination);

  static Future<T?> navigate<T>({
    required BuildContext context,
    required BespokeTransitionType type,
    required Widget destination,
  }) {
    HapticFeedback.heavyImpact();
    unawaited(playTransitionSoundEffect(type));
    return Navigator.of(context).push<T>(
      _buildRoute<T>(type: type, destination: destination),
    );
  }

  static Future<T?> navigateReplacement<T>({
    required BuildContext context,
    required BespokeTransitionType type,
    required Widget destination,
  }) {
    HapticFeedback.heavyImpact();
    unawaited(playTransitionSoundEffect(type));
    return Navigator.of(context).pushReplacement<T, Object?>(
      _buildRoute<T>(type: type, destination: destination),
    );
  }

  static Future<T?> pushWithClapperboard<T>(
    BuildContext context,
    Widget destination,
  ) =>
      navigate<T>(
        context: context,
        type: BespokeTransitionType.clapperboardSnap,
        destination: destination,
      );

  static Future<T?> pushWithFlashbulb<T>(
    BuildContext context,
    Widget destination,
  ) =>
      navigate<T>(
        context: context,
        type: BespokeTransitionType.vintageFlashbulbPop,
        destination: destination,
      );

  static Future<T?> pushWithSilverElevator<T>(
    BuildContext context,
    Widget destination,
  ) =>
      navigate<T>(
        context: context,
        type: BespokeTransitionType.silverElevatorVelvetRope,
        destination: destination,
      );

  /// Seamless 900ms choreographed transition from the 8-second Opening Video
  /// directly into `AuthScreen` (`LivingMarqueeLoginScreen`):
  /// 1. Golden Flash & Backdrop Blur (0ms–300ms): Warm-gold radial flash bloom
  ///    while the background softly zooms (`1.0 -> 1.08`) and blurs (`sigma 0 -> 18`).
  /// 2. Hero Unique Logo Glide (150ms–750ms): `Hero(tag: 'act_like_it_ulogo')`
  ///    glides upward from the lower third into the top header of `AuthScreen`.
  /// 3. Staggered Sign In / Sign Up Card Rise (350ms–900ms): Smoothly reveals
  ///    the destination screen underneath the gliding Hero brand emblem.
  static Future<T?> navigateToAuthWithLogoGlide<T>({
    required BuildContext context,
    required Widget destination,
    bool replace = false,
  }) {
    HapticFeedback.heavyImpact();
    final route = PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 560),
      reverseTransitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _VideoTransitionRouteShell(
        videoAssetPath: DashboardMediaRegistry.transitionIntroToLogin,
        fallbackPainterBuilder: (progress) =>
            _VintageFlashbulbPopTransitionPainter(progress: progress),
        child: destination,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final double t = animation.value.clamp(0.0, 1.0).toDouble();
            // 0ms-300ms (t: 0.0 -> 0.33): Golden radial flash bloom & blur
            final double flashOpacity =
                t < 0.34 ? math.sin((t / 0.34) * math.pi) * 0.68 : 0.0;
            final double veilAlpha = (t < 0.5
                    ? (t / 0.5) * 0.45
                    : (1.0 - (t - 0.5) / 0.5) * 0.45)
                .clamp(0.0, 0.45)
                .toDouble();
            final double fadeIn = Curves.easeOutCubic.transform(
              ((t - 0.12) / 0.88).clamp(0.0, 1.0).toDouble(),
            );

            return ColoredBox(
              color: const Color(0xFF07090E),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (veilAlpha > 0.01)
                    IgnorePointer(
                      child: ColoredBox(
                        color: Color.fromRGBO(9, 12, 20, veilAlpha),
                      ),
                    ),
                  Opacity(
                    opacity: fadeIn,
                    child: child,
                  ),
                if (flashOpacity > 0.01)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.0, 0.25),
                          radius: 0.95,
                          colors: <Color>[
                            const Color(0xFFFFE082)
                                .withValues(alpha: flashOpacity),
                            const Color(0xFFFFB300)
                                .withValues(alpha: flashOpacity * 0.55),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (replace) {
      return Navigator.of(context).pushReplacement<T, Object?>(route);
    }
    return Navigator.of(context).push<T>(route);
  }
}

typedef BespokeTransitions = BespokeTransitionEngine;

class _BespokeFirstPersonTransitionStage extends StatelessWidget {
  final Animation<double> animation;
  final BespokeTransitionType type;
  final BoondocksAvatarArchetype playerArchetype;
  final Widget child;

  const _BespokeFirstPersonTransitionStage({
    required this.animation,
    required this.type,
    required this.playerArchetype,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final double t = animation.value.clamp(0.0, 1.0).toDouble();
        // Reveal destination page smoothly in the final third of the transition
        final double childOpacity = t < 0.58
            ? 0.0
            : ((t - 0.58) / 0.42).clamp(0.0, 1.0).toDouble();
        final double overlayOpacity = t < 0.72
            ? 1.0
            : (1.0 - ((t - 0.72) / 0.28)).clamp(0.0, 1.0).toDouble();

        return Stack(
          fit: StackFit.expand,
          children: [
            if (childOpacity > 0.0)
              Opacity(
                opacity: childOpacity,
                child: child,
              ),
            if (overlayOpacity > 0.0)
              IgnorePointer(
                child: Opacity(
                  opacity: overlayOpacity,
                  child: _buildTransitionOverlay(t),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTransitionOverlay(double t) {
    final isReversing = animation.status == AnimationStatus.reverse;
    switch (type) {
      case BespokeTransitionType.clapperboardSnap:
      case BespokeTransitionType.clapperboardWipe:
      case BespokeTransitionType.toWritersRoom:
        return CustomPaint(
          painter: _ClapperboardSnapTransitionPainter(progress: t),
        );
      case BespokeTransitionType.soundstageDoorSlam:
      case BespokeTransitionType.soundstageApertureEntry:
      case BespokeTransitionType.studioGatePushIn:
      case BespokeTransitionType.toWarmupDojo:
        return CustomPaint(
          painter: _SoundstageDoorSlamTransitionPainter(progress: t),
        );
      case BespokeTransitionType.mobBossCigarSmoke:
        return CustomPaint(
          painter: _MobBossCigarSmokeTransitionPainter(progress: t),
        );
      case BespokeTransitionType.limoToSettingsPartition:
        return CustomPaint(
          painter: _PrivacyPartitionConsoleTransitionPainter(progress: t),
        );
      case BespokeTransitionType.velvetCurtainDraw:
      case BespokeTransitionType.crimsonVelvetCurtain:
      case BespokeTransitionType.velvetMirrorSlide:
      case BespokeTransitionType.limoDoorStepOut:
        return CustomPaint(
          painter: _VelvetCurtainDrawTransitionPainter(progress: t),
        );
      case BespokeTransitionType.vintageFlashbulbPop:
      case BespokeTransitionType.introToLoginPremiere:
      case BespokeTransitionType.couchSpotlightHandoff:
      case BespokeTransitionType.verdictEnvelopeReveal:
      case BespokeTransitionType.spotlightSweep:
      case BespokeTransitionType.goldTicketFlip:
      case BespokeTransitionType.consoleIris:
      case BespokeTransitionType.apertureShutter:
      case BespokeTransitionType.toDailyCall:
      case BespokeTransitionType.premiereReelShutter:
        return CustomPaint(
          painter: _VintageFlashbulbPopTransitionPainter(progress: t),
        );
      case BespokeTransitionType.silverElevatorVelvetRope:
        return _SilverElevatorFirstPersonOverlay(
          progress: t,
          isReversing: isReversing,
          playerArchetype: playerArchetype,
        );
    }
  }
}

/// 0. DOOR 1 (The Premiere Clapperboard): First-person 2.5D cell-shaded
/// clapperboard snaps shut right in front of the lens with Limelight Gold rays.
class _ClapperboardSnapTransitionPainter extends CustomPainter {
  final double progress;

  const _ClapperboardSnapTransitionPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF07090E),
    );

    final center = Offset(size.width * 0.5, size.height * 0.5);
    final snapT = Curves.easeInBack.transform((progress / 0.52).clamp(0.0, 1.0));
    final shockT = progress < 0.48
        ? 0.0
        : math.sin(((progress - 0.48) / 0.52).clamp(0.0, 1.0) * math.pi);

    // Radial 2.5D speed lines in Limelight Gold & Soundstage Cyan
    for (int i = 0; i < 20; i++) {
      final angle = (i / 20.0) * math.pi * 2;
      canvas.drawLine(
        Offset(center.dx + math.cos(angle) * 40, center.dy + math.sin(angle) * 40),
        Offset(
          center.dx + math.cos(angle) * size.longestSide * 0.7,
          center.dy + math.sin(angle) * size.longestSide * 0.7,
        ),
        Paint()
          ..color = (i.isEven ? const Color(0xFFF5DEB3) : const Color(0xFF0CB6D4))
              .withValues(alpha: 0.35 + 0.45 * shockT)
          ..strokeWidth = 3.0,
      );
    }

    final slateW = size.width * 0.78;
    final slateH = slateW * 0.62;
    final slateRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: slateW, height: slateH),
      const Radius.circular(18),
    );

    // Slate body in Deep Obsidian with heavy black ink border
    canvas.drawRRect(slateRect, Paint()..color = const Color(0xFF07090E));
    canvas.drawRRect(
      slateRect,
      Paint()
        ..color = const Color(0xFF05070B)
        ..strokeWidth = 6.0
        ..style = PaintingStyle.stroke,
    );
    canvas.drawRRect(
      slateRect.deflate(3.5),
      Paint()
        ..color = const Color(0xFFF5DEB3)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );

    // Hinged top clapper jaw snapping down
    final jawAngle = -0.46 * (1.0 - snapT.clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(slateRect.left, slateRect.top);
    canvas.rotate(jawAngle);
    final stickRect = Rect.fromLTWH(0, -34, slateW, 34);
    canvas.drawRect(stickRect, Paint()..color = const Color(0xFFF5DEB3));
    for (double x = 0; x < slateW; x += 36) {
      final stripe = Path()
        ..moveTo(x, -34)
        ..lineTo(x + 18, -34)
        ..lineTo(x + 8, 0)
        ..lineTo(x - 10, 0)
        ..close();
      canvas.drawPath(stripe, Paint()..color = const Color(0xFF05070B));
    }
    canvas.drawRect(
      stickRect,
      Paint()
        ..color = const Color(0xFF05070B)
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();

    final tp = TextPainter(
      text: const TextSpan(
        text: 'ACTION!',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 44,
          fontWeight: FontWeight.w900,
          letterSpacing: 3.0,
          color: Color(0xFFE11342),
          shadows: <Shadow>[
            Shadow(
              color: Color(0xFFF5DEB3),
              offset: Offset(3, 3),
              blurRadius: 0,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width * 0.5, center.dy - tp.height * 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant _ClapperboardSnapTransitionPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Velvet Curtain Draw Transition (Door 4: Academy Trophy Vault):
/// Lush Velvet Carpet Crimson (#520002 / #E11342) theater curtains with
/// Limelight Gold (#F5DEB3) tassels sweep across and part in first-person POV.
class _VelvetCurtainDrawTransitionPainter extends CustomPainter {
  final double progress;

  const _VelvetCurtainDrawTransitionPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF07090E),
    );

    // Curtains close (0.0 -> 0.45) then part dramatically (0.45 -> 1.0)
    final closeFactor = progress < 0.45
        ? Curves.easeOutCubic.transform((progress / 0.45).clamp(0.0, 1.0))
        : 1.0 - Curves.easeInOutCubic.transform(((progress - 0.45) / 0.55).clamp(0.0, 1.0));

    final panelW = (size.width * 0.54) * closeFactor;
    final leftCurtain = Rect.fromLTWH(0, 0, panelW, size.height);
    final rightCurtain =
        Rect.fromLTWH(size.width - panelW, 0, panelW, size.height);

    final velvetPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF520002),
          Color(0xFFE11342),
          Color(0xFF520002),
        ],
      ).createShader(Offset.zero & size);

    canvas.drawRect(leftCurtain, velvetPaint);
    canvas.drawRect(rightCurtain, velvetPaint);

    // Heavy black comic ink borders & Limelight Gold trim along inner edges
    final inkPaint = Paint()
      ..color = const Color(0xFF05070B)
      ..strokeWidth = 5.0
      ..style = PaintingStyle.stroke;
    canvas.drawRect(leftCurtain, inkPaint);
    canvas.drawRect(rightCurtain, inkPaint);

    final goldRopePaint = Paint()
      ..color = const Color(0xFFF5DEB3)
      ..strokeWidth = 4.0;
    canvas.drawLine(
      Offset(leftCurtain.right - 8, 0),
      Offset(leftCurtain.right - 8, size.height),
      goldRopePaint,
    );
    canvas.drawLine(
      Offset(rightCurtain.left + 8, 0),
      Offset(rightCurtain.left + 8, size.height),
      goldRopePaint,
    );
  }

  @override
  bool shouldRepaint(
    covariant _VelvetCurtainDrawTransitionPainter oldDelegate,
  ) =>
      oldDelegate.progress != progress;
}

/// 1. DOOR 1 (6-Digit Room): Heavy soundstage door slams shut in the user's face
/// with comic impact lines, and the crimson "ON AIR" light flares overhead.
class _SoundstageDoorSlamTransitionPainter extends CustomPainter {
  final double progress;

  const _SoundstageDoorSlamTransitionPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    // 0.0 -> 0.48: Heavy left & right steel soundstage doors slam shut together
    // 0.48 -> 1.0: Overhead red "ON AIR" beacon flares brightly in the dark
    final slamT = Curves.easeInExpo.transform((progress / 0.48).clamp(0.0, 1.0));
    final flareT = progress < 0.42
        ? 0.0
        : math.sin(((progress - 0.42) / 0.58).clamp(0.0, 1.0) * math.pi);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF07090E),
    );

    final halfW = size.width * 0.5;
    final leftDoorRight = halfW * slamT;
    final rightDoorLeft = size.width - (halfW * slamT);

    final doorPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF1E293B),
          Color(0xFF0F172A),
          Color(0xFF07090E),
        ],
      ).createShader(Offset.zero & size);

    final leftRect = Rect.fromLTWH(0, 0, leftDoorRight, size.height);
    final rightRect =
        Rect.fromLTWH(rightDoorLeft, 0, halfW * slamT, size.height);

    canvas.drawRect(leftRect, doorPaint);
    canvas.drawRect(rightRect, doorPaint);

    // Heavy black comic ink outlines & hazard stripes along the door seam
    final inkPaint = Paint()
      ..color = const Color(0xFF05070B)
      ..strokeWidth = 5.0
      ..style = PaintingStyle.stroke;
    canvas.drawRect(leftRect, inkPaint);
    canvas.drawRect(rightRect, inkPaint);

    // Impact shock lines when the doors slam shut
    if (slamT >= 0.92) {
      final center = Offset(halfW, size.height * 0.5);
      final shockPaint = Paint()
        ..color = const Color(0xFFF5DEB3).withValues(alpha: 0.85)
        ..strokeWidth = 3.2;
      for (int i = 0; i < 16; i++) {
        final angle = (i / 16.0) * math.pi * 2;
        canvas.drawLine(
          Offset(center.dx + math.cos(angle) * 30, center.dy + math.sin(angle) * 30),
          Offset(center.dx + math.cos(angle) * 180, center.dy + math.sin(angle) * 180),
          shockPaint,
        );
      }
    }

    // Overhead crimson "ON AIR" studio sign flaring in the user's face
    final signRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(halfW, size.height * 0.28),
        width: size.width * 0.68,
        height: 76,
      ),
      const Radius.circular(16),
    );

    canvas.drawRRect(
      signRect,
      Paint()
        ..color = Color.lerp(
          const Color(0xFF520002),
          const Color(0xFFE11342),
          flareT,
        )!,
    );
    canvas.drawRRect(
      signRect,
      Paint()
        ..color = const Color(0xFF05070B)
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke,
    );

    if (flareT > 0.05) {
      canvas.drawCircle(
        Offset(halfW, size.height * 0.28),
        size.width * 0.55 * flareT,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              const Color(0xFFE11342).withValues(alpha: 0.65 * flareT),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(halfW, size.height * 0.28),
              radius: size.width * 0.55,
            ),
          ),
      );
    }

    final tp = TextPainter(
      text: const TextSpan(
        text: '● ON AIR · LOCKING STAGE',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 18,
          fontWeight: FontWeight.w900,
          letterSpacing: 2.0,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(halfW - tp.width * 0.5, size.height * 0.28 - tp.height * 0.5),
    );
  }

  @override
  bool shouldRepaint(
    covariant _SoundstageDoorSlamTransitionPainter oldDelegate,
  ) =>
      oldDelegate.progress != progress;
}

/// 2. DOOR 2 (18+ After-Hours): The cell-shaded "Mob Boss" unhooks the crimson
/// velvet rope and blows thick cel-shaded cigar smoke across the camera lens.
class _MobBossCigarSmokeTransitionPainter extends CustomPainter {
  final double progress;

  const _MobBossCigarSmokeTransitionPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF07050A),
    );

    final center = Offset(size.width * 0.5, size.height * 0.44);

    // 1. Mob Boss Cell-Shaded Silhouette & Glowing Cigar Ember
    final bossScale = 1.0 + progress * 0.25;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(bossScale);

    // Pinstripe shoulders + fedora silhouette
    final suitPath = Path()
      ..moveTo(-130, 180)
      ..lineTo(-95, 20)
      ..lineTo(95, 20)
      ..lineTo(130, 180)
      ..close();
    canvas.drawPath(suitPath, Paint()..color = const Color(0xFF140A18));
    canvas.drawPath(
      suitPath,
      Paint()
        ..color = const Color(0xFFE11D48)
        ..strokeWidth = 3.2
        ..style = PaintingStyle.stroke,
    );

    // Fedora hat brim & crown
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(0, -56), width: 148, height: 22),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF05070B),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(0, -82), width: 92, height: 42),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xFF05070B),
    );

    // Glowing cigar ember at the corner of the mouth
    canvas.drawCircle(
      const Offset(28, -8),
      6.5,
      Paint()..color = const Color(0xFFEF4444),
    );
    canvas.restore();

    // 2. Crimson Velvet Rope Unhooking & Dropping Away (0.0 -> 0.55)
    final ropeDropT = (progress / 0.55).clamp(0.0, 1.0);
    final leftHook = Offset(size.width * 0.14, size.height * 0.62);
    final rightHook = Offset(
      size.width * (0.86 - ropeDropT * 0.42),
      size.height * (0.62 + ropeDropT * 0.38),
    );
    final ropePath = Path()
      ..moveTo(leftHook.dx, leftHook.dy)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * (0.68 + ropeDropT * 0.35),
        rightHook.dx,
        rightHook.dy,
      );
    canvas.drawPath(
      ropePath,
      Paint()
        ..color = const Color(0xFFE11D48)
        ..strokeWidth = 10.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    // 3. Thick Cel-Shaded Cigar Smoke Plumes Wiping Across the Screen
    final smokeT = ((progress - 0.18) / 0.82).clamp(0.0, 1.0);
    if (smokeT > 0.0) {
      for (int i = 0; i < 14; i++) {
        final angle = i * 0.85 + smokeT * 2.4;
        final dist = (i * 22.0 + smokeT * size.longestSide * 0.48);
        final puffCenter = Offset(
          center.dx + math.cos(angle) * dist * 0.45,
          center.dy + math.sin(angle) * dist * 0.35,
        );
        final puffRadius = 38.0 + (i * 12.0) + (smokeT * 140.0);

        // Cel-shaded smoke body + thick dark outline
        canvas.drawCircle(
          puffCenter,
          puffRadius,
          Paint()
            ..color = const Color(0xFF334155).withValues(
              alpha: (0.45 + 0.45 * smokeT).clamp(0.0, 0.92),
            ),
        );
        canvas.drawCircle(
          puffCenter,
          puffRadius,
          Paint()
            ..color = const Color(0xFF05070B).withValues(alpha: 0.75)
            ..strokeWidth = 3.5
            ..style = PaintingStyle.stroke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MobBossCigarSmokeTransitionPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 3. SCENE VAULT (Doors 3–6) & VERDICT REVEAL: Soft RadialGradient golden
/// camera flash bloom that leaves outer edges translucent and fades in 450ms.
class _VintageFlashbulbPopTransitionPainter extends CustomPainter {
  final double progress;

  const _VintageFlashbulbPopTransitionPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.46);
    final popIntensity = math.sin(progress * math.pi).clamp(0.0, 1.0);
    final radius = (size.longestSide * 0.68).clamp(80.0, 1400.0);

    final rayPaint = Paint()
      ..color = const Color(0xFFFFD700).withValues(alpha: 0.52 * popIntensity)
      ..strokeWidth = 3.0;
    for (int i = 0; i < 20; i++) {
      final angle = (i / 20.0) * math.pi * 2 + progress * 0.4;
      canvas.drawLine(
        center,
        Offset(
          center.dx + math.cos(angle) * radius * 0.85,
          center.dy + math.sin(angle) * radius * 0.85,
        ),
        rayPaint,
      );
    }

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.0, -0.08),
          radius: 0.88,
          colors: <Color>[
            const Color(0xFFFFF8E1).withValues(alpha: 0.90 * popIntensity),
            const Color(0xFFFFD54F).withValues(alpha: 0.62 * popIntensity),
            const Color(0xFF07090E).withValues(alpha: 0.18 * popIntensity),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.36, 0.74, 1.0],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(
    covariant _VintageFlashbulbPopTransitionPainter oldDelegate,
  ) =>
      oldDelegate.progress != progress;
}

/// 4. THE SILVER ELEVATOR TRANSITION ("THE CUTTING ROOM FLOOR"):
/// First-person POV scene:
/// - Club-like neon sign reading "THE CUTTING ROOM FLOOR" overhead
/// - Two 2.5D cell-shaded security guards standing outside the brushed-silver elevator
/// - Guards press the elevator call button and unhook the red velvet rope
/// - User walks forward in first-person POV through the elevator doors
/// - The brushed-silver doors slide shut, reflecting the user's chosen 2.5D
///   cell-shaded avatar in the polished chrome before opening to the feed.
class _SilverElevatorFirstPersonOverlay extends StatelessWidget {
  final double progress;
  final bool isReversing;
  final BoondocksAvatarArchetype playerArchetype;

  const _SilverElevatorFirstPersonOverlay({
    required this.progress,
    this.isReversing = false,
    required this.playerArchetype,
  });

  @override
  Widget build(BuildContext context) {
    // When reversing (exiting The Cutting Room Floor), cleanly reverse the
    // brushed-silver elevator doors without re-drawing the velvet rope stanchion.
    final ropeDropT = isReversing ? 1.0 : (progress / 0.38).clamp(0.0, 1.0);
    final walkInZoom = isReversing
        ? (1.0 + progress * 0.18)
        : (1.0 + (((progress - 0.25) / 0.55).clamp(0.0, 1.0) * 0.42));
    final doorCloseT = isReversing
        ? (1.0 - ((1.0 - progress) * 1.15).clamp(0.0, 1.0))
        : ((progress - 0.46) / 0.36).clamp(0.0, 1.0);
    final stepBobY = isReversing ? 0.0 : math.sin(progress * math.pi * 10) * 4.0;
    final topSafeInset = MediaQuery.of(context).padding.top;

    return Container(
      color: const Color(0xFF05070B),
      child: SafeArea(
        bottom: false,
        child: Transform.translate(
          offset: Offset(0, stepBobY),
          child: Transform.scale(
            scale: walkInZoom,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Brushed-Silver Elevator Shaft, Neon Sign, Guards & Velvet Rope
                CustomPaint(
                  painter: _SilverElevatorPortalPainter(
                    progress: progress,
                    ropeDropT: ropeDropT,
                    doorCloseT: doorCloseT,
                    showVelvetRope: !isReversing,
                    topSafeOffset: topSafeInset,
                  ),
                ),

                // 2. Player's Chosen 2.5D Cell-Shaded Avatar Reflected in the
                //    Polished Brushed-Silver Elevator Doors as they slide shut!
                if (doorCloseT > 0.22)
                  Center(
                    child: Opacity(
                      opacity: ((doorCloseT - 0.22) / 0.78).clamp(0.0, 0.78),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xCC07090E),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: playerArchetype.primaryInkColor,
                              ),
                            ),
                            child: Text(
                              'CHROME REFLECTION · ${playerArchetype.name}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: playerArchetype.rimAccentColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: BoondocksAvatarPortrait(
                              archetype: playerArchetype,
                              size: 138,
                              isSelected: true,
                              isMirroredReflection: true,
                              animationPhase: 0.0,
                            ),
                          ),
                        ],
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
}

class _SilverElevatorPortalPainter extends CustomPainter {
  final double progress;
  final double ropeDropT;
  final double doorCloseT;
  final bool showVelvetRope;
  final double topSafeOffset;

  const _SilverElevatorPortalPainter({
    required this.progress,
    required this.ropeDropT,
    required this.doorCloseT,
    this.showVelvetRope = true,
    this.topSafeOffset = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width * 0.5;
    final elevatorRect = Rect.fromCenter(
      center: Offset(centerX, size.height * 0.56),
      width: size.width * 0.64,
      height: size.height * 0.62,
    );

    // 1. Club-Like Neon Header Sign: "THE CUTTING ROOM FLOOR" (safely below status bar)
    final signCenterY = math.max(52.0 + topSafeOffset * 0.3, elevatorRect.top - 36);
    final neonRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(centerX, signCenterY),
        width: size.width * 0.78,
        height: 44,
      ),
      const Radius.circular(12),
    );
    canvas.drawRRect(neonRect, Paint()..color = const Color(0xFF0B0E17));
    canvas.drawRRect(
      neonRect,
      Paint()
        ..color = const Color(0xFFEC4899)
        ..strokeWidth = 3.0
        ..style = PaintingStyle.stroke,
    );

    final signTp = TextPainter(
      text: const TextSpan(
        text: '★ B1 · THE CUTTING ROOM FLOOR ★',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 12.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.2,
          color: Color(0xFFF9A8D4),
          shadows: <Shadow>[
            Shadow(color: Color(0xFFEC4899), blurRadius: 14),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    signTp.paint(
      canvas,
      Offset(centerX - signTp.width * 0.5, signCenterY - signTp.height * 0.5),
    );

    // 2. Elevator Interior Frame + Sliding Brushed-Silver Doors
    canvas.drawRect(
      elevatorRect,
      Paint()..color = const Color(0xFF0F172A),
    );

    // Doors start open while walking in, then slide closed to reflect avatar
    final closedFactor = Curves.easeInOutCubic.transform(doorCloseT);
    final doorHalfW = (elevatorRect.width * 0.5) * (0.25 + 0.75 * closedFactor);

    final silverShader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[
        Color(0xFFE2E8F0),
        Color(0xFF94A3B8),
        Color(0xFFCBD5E1),
        Color(0xFF64748B),
      ],
    ).createShader(elevatorRect);

    final leftDoor = Rect.fromLTWH(
      elevatorRect.left,
      elevatorRect.top,
      doorHalfW,
      elevatorRect.height,
    );
    final rightDoor = Rect.fromLTWH(
      elevatorRect.right - doorHalfW,
      elevatorRect.top,
      doorHalfW,
      elevatorRect.height,
    );

    canvas.drawRect(leftDoor, Paint()..shader = silverShader);
    canvas.drawRect(rightDoor, Paint()..shader = silverShader);

    // Heavy 2.5D cell-shaded ink border on the silver elevator doors
    final inkBorder = Paint()
      ..color = const Color(0xFF05070B)
      ..strokeWidth = 4.0
      ..style = PaintingStyle.stroke;
    canvas.drawRect(leftDoor, inkBorder);
    canvas.drawRect(rightDoor, inkBorder);
    canvas.drawRect(elevatorRect, inkBorder);

    // Glowing Elevator Call Button on right frame (pressed by guard at t < 0.35)
    final buttonCenter = Offset(elevatorRect.right + 18, elevatorRect.center.dy);
    canvas.drawCircle(
      buttonCenter,
      9,
      Paint()
        ..color = progress > 0.08
            ? const Color(0xFF10B981)
            : const Color(0xFFF59E0B),
    );

    // 3. Two 2.5D Cell-Shaded Security Guards Standing Outside the Elevator
    final guardSpread = (progress * 90.0).clamp(0.0, 90.0);
    _drawCellShadedSecurityGuard(
      canvas,
      footAnchor: Offset(elevatorRect.left - 22 - guardSpread, elevatorRect.bottom),
      height: elevatorRect.height * 0.74,
    );
    _drawCellShadedSecurityGuard(
      canvas,
      footAnchor: Offset(elevatorRect.right + 22 + guardSpread, elevatorRect.bottom),
      height: elevatorRect.height * 0.74,
    );

    // 4. Red Velvet Rope in Front of the Silver Elevator Being Unhooked
    if (showVelvetRope && ropeDropT < 0.98) {
      final leftPost = Offset(elevatorRect.left - 8, elevatorRect.bottom - 95);
      final rightPost = Offset(
        elevatorRect.right + 8 - (ropeDropT * elevatorRect.width * 0.65),
        elevatorRect.bottom - 95 + (ropeDropT * 115),
      );
      final ropePath = Path()
        ..moveTo(leftPost.dx, leftPost.dy)
        ..quadraticBezierTo(
          centerX,
          elevatorRect.bottom - 65 + (ropeDropT * 130),
          rightPost.dx,
          rightPost.dy,
        );
      canvas.drawPath(
        ropePath,
        Paint()
          ..color = const Color(0xFFE11D48)
          ..strokeWidth = 8.5
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  void _drawCellShadedSecurityGuard(
    Canvas canvas, {
    required Offset footAnchor,
    required double height,
  }) {
    final torsoRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(footAnchor.dx, footAnchor.dy - height * 0.42),
        width: height * 0.36,
        height: height * 0.72,
      ),
      const Radius.circular(12),
    );
    final headCenter = Offset(footAnchor.dx, footAnchor.dy - height * 0.86);

    canvas.drawRRect(torsoRect, Paint()..color = const Color(0xFF0B0E17));
    canvas.drawRRect(
      torsoRect,
      Paint()
        ..color = const Color(0xFF05070B)
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(headCenter, height * 0.11, Paint()..color = const Color(0xFF8D5524));
    // Dark security sunglasses
    canvas.drawRect(
      Rect.fromCenter(
        center: headCenter,
        width: height * 0.18,
        height: height * 0.05,
      ),
      Paint()..color = const Color(0xFF05070B),
    );
  }

  @override
  bool shouldRepaint(covariant _SilverElevatorPortalPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.ropeDropT != ropeDropT ||
        oldDelegate.doorCloseT != doorCloseT ||
        oldDelegate.showVelvetRope != showVelvetRope;
  }
}

/// Route shell that mounts the destination screen underneath a one-shot
/// [BespokeVideoStingerOverlay] so video transitions play with exact cut timing,
/// zero black frames, automatic `CustomPainter` fallback, and immediate disposal.
class _VideoTransitionRouteShell extends StatefulWidget {
  final String videoAssetPath;
  final CustomPainter Function(double progress) fallbackPainterBuilder;
  final Widget child;

  const _VideoTransitionRouteShell({
    required this.videoAssetPath,
    required this.fallbackPainterBuilder,
    required this.child,
  });

  @override
  State<_VideoTransitionRouteShell> createState() =>
      _VideoTransitionRouteShellState();
}

class _VideoTransitionRouteShellState
    extends State<_VideoTransitionRouteShell> {
  bool _overlayFinished = false;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_overlayFinished)
          BespokeVideoStingerOverlay(
            assetPath: widget.videoAssetPath,
            fallbackPainterBuilder: widget.fallbackPainterBuilder,
            onCompleted: () {
              if (!mounted) return;
              setState(() => _overlayFinished = true);
            },
          ),
      ],
    );
  }
}

/// Reusable full-bleed muted `.mp4` stinger overlay for the 5 primary routes in
/// `assets/videos/asset_*.mp4` (paired with real `.mp3` stingers from
/// [SoundstageAudioController] — ZERO audio synthesizers).
///
/// Exact Video Cut Timing (Zero Black Tail / Zero Freeze):
/// - Renders full-bleed `SizedBox.expand` + `FittedBox(fit: BoxFit.cover)` at `volume: 0.0`.
/// - Pre-buffers the first frame up to `bufferTimeout` (`350ms`); if buffering exceeds
///   `350ms` or fails, immediately falls back seamlessly to the 60/120fps `CustomPainter`.
/// - Starts cleanly at `trimStart` (`80ms`).
/// - Cross-fades smoothly (`180ms`) into the destination as soon as EITHER
///   `position >= duration - 220ms` OR `elapsed >= maxPlayDuration` (`2200ms`).
/// - Wraps in `IgnorePointer` during fade-out and disposes `VideoPlayerController`
///   immediately after completion (zero decoder leaks on rapid navigation).
class BespokeVideoStingerOverlay extends StatefulWidget {
  final String assetPath;
  final Duration trimStart;
  final Duration trimEndMargin;
  final Duration maxPlayDuration;
  final Duration bufferTimeout;
  final Duration crossFadeDuration;
  final CustomPainter Function(double progress)? fallbackPainterBuilder;
  final VoidCallback? onCompleted;

  const BespokeVideoStingerOverlay({
    super.key,
    required this.assetPath,
    this.trimStart = const Duration(milliseconds: 80),
    this.trimEndMargin = const Duration(milliseconds: 220),
    this.maxPlayDuration = const Duration(milliseconds: 2200),
    this.bufferTimeout = const Duration(milliseconds: 350),
    this.crossFadeDuration = const Duration(milliseconds: 180),
    this.fallbackPainterBuilder,
    this.onCompleted,
  });

  @override
  State<BespokeVideoStingerOverlay> createState() =>
      _VideoStingerTransitionOverlay();
}

class _VideoStingerTransitionOverlay extends State<BespokeVideoStingerOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final Map<String, bool> _assetExistenceCache = <String, bool>{};

  VideoPlayerController? _controller;
  late final AnimationController _fallbackPainterController;
  Timer? _maxPlayTimer;
  Timer? _fadeCompleteTimer;

  bool _isVideoReady = false;
  bool _useFallbackPainter = false;
  bool _isFadingOut = false;
  bool _isDismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fallbackPainterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && _useFallbackPainter) {
          _beginCrossFadeOut();
        }
      });

    unawaited(_initializeAndPlayVideo());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // Never freeze on a black transition overlay if a phone call interrupts.
      _beginCrossFadeOut();
    }
  }

  Future<bool> _assetExistsInBundle(String path) async {
    final cached = _assetExistenceCache[path];
    if (cached != null) return cached;
    try {
      await rootBundle.load(path);
      _assetExistenceCache[path] = true;
      return true;
    } catch (_) {
      _assetExistenceCache[path] = false;
      return false;
    }
  }

  Future<void> _initializeAndPlayVideo() async {
    final bool assetPresent = await _assetExistsInBundle(widget.assetPath);
    if (!mounted || _isDismissed) return;
    if (!assetPresent) {
      setState(() {
        _isVideoReady = false;
        _useFallbackPainter = true;
      });
      _fallbackPainterController.forward(from: 0.0);
      return;
    }

    VideoPlayerController? created;
    try {
      created = VideoPlayerController.asset(
        widget.assetPath,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await created.initialize().timeout(widget.bufferTimeout);
      if (!mounted || _isFadingOut || _isDismissed) {
        await created.dispose();
        return;
      }

      await created.setLooping(false);
      await created.setVolume(0.0);

      final Duration dur = created.value.duration;
      if (dur > widget.trimStart + widget.trimEndMargin) {
        try {
          await created.seekTo(widget.trimStart);
        } catch (_) {}
      }

      created.addListener(_onVideoTick);
      _controller = created;
      await created.play();
      if (!mounted) {
        _disposeVideoImmediately();
        return;
      }

      setState(() {
        _isVideoReady = true;
        _useFallbackPainter = false;
      });

      _maxPlayTimer = Timer(widget.maxPlayDuration, () {
        _beginCrossFadeOut();
      });
    } catch (_) {
      try {
        await created?.dispose();
      } catch (_) {}
      _controller = null;
      if (!mounted || _isDismissed) return;
      setState(() {
        _isVideoReady = false;
        _useFallbackPainter = true;
      });
      _fallbackPainterController.forward(from: 0.0);
    }
  }

  void _onVideoTick() {
    final ctrl = _controller;
    if (ctrl == null || _isFadingOut || _isDismissed) return;
    final val = ctrl.value;
    if (!val.isInitialized || val.duration <= Duration.zero) return;

    final Duration cutThreshold = val.duration > widget.trimEndMargin
        ? val.duration - widget.trimEndMargin
        : val.duration;
    if (val.position >= cutThreshold) {
      _beginCrossFadeOut();
    }
  }

  void _beginCrossFadeOut() {
    if (_isFadingOut || _isDismissed) return;
    _maxPlayTimer?.cancel();
    _maxPlayTimer = null;
    if (!mounted) {
      _disposeVideoImmediately();
      return;
    }
    setState(() {
      _isFadingOut = true;
    });
    _fadeCompleteTimer = Timer(widget.crossFadeDuration, () {
      _disposeVideoImmediately();
      if (!mounted) return;
      setState(() {
        _isDismissed = true;
      });
      widget.onCompleted?.call();
    });
  }

  void _disposeVideoImmediately() {
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      ctrl.removeListener(_onVideoTick);
      unawaited(ctrl.pause());
      unawaited(ctrl.dispose());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _maxPlayTimer?.cancel();
    _fadeCompleteTimer?.cancel();
    _fallbackPainterController.dispose();
    _disposeVideoImmediately();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isDismissed) return const SizedBox.shrink();

    final ctrl = _controller;
    final bool showVideo =
        _isVideoReady && !_useFallbackPainter && ctrl != null && ctrl.value.isInitialized;

    return IgnorePointer(
      ignoring: _isFadingOut || _isDismissed,
      child: AnimatedOpacity(
        opacity: _isFadingOut ? 0.0 : 1.0,
        duration: widget.crossFadeDuration,
        curve: Curves.easeOutCubic,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Instant Midnight Premiere backdrop (zero black flash during pre-buffer)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.0,
                  colors: <Color>[
                    Color(0xFF1A0710),
                    Color(0xFF07090E),
                  ],
                ),
              ),
            ),
            if (showVideo)
              (() {
                final bool isVelvetCurtain =
                    widget.assetPath ==
                        DashboardMediaRegistry.transitionLoginToDashboard ||
                    widget.assetPath.contains('trans_auth_to_dashboard');
                final Widget videoFrame = SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: ctrl.value.size.width > 0
                          ? ctrl.value.size.width
                          : 1080,
                      height: ctrl.value.size.height > 0
                          ? ctrl.value.size.height
                          : 1920,
                      child: VideoPlayer(ctrl),
                    ),
                  ),
                );
                if (isVelvetCurtain) {
                  // Crop baked bottom-edge hex codes (520002 / E11342) cleanly off-screen
                  return ClipRect(
                    child: Transform.scale(
                      scale: 1.07,
                      alignment: Alignment.topCenter,
                      child: videoFrame,
                    ),
                  );
                }
                return videoFrame;
              })()
            else if (_useFallbackPainter && widget.fallbackPainterBuilder != null)
              AnimatedBuilder(
                animation: _fallbackPainterController,
                builder: (context, _) {
                  final double t = _fallbackPainterController.value
                      .clamp(0.0, 1.0)
                      .toDouble();
                  return CustomPaint(
                    painter: widget.fallbackPainterBuilder!(t),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Executive Limo Privacy Partition -> Gold Mixing Console bespoke transition painter.
class _PrivacyPartitionConsoleTransitionPainter extends CustomPainter {
  const _PrivacyPartitionConsoleTransitionPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = progress.clamp(0.0, 1.0).toDouble();
    final double curtainClose = t < 0.5
        ? Curves.easeInOutCubic.transform((t * 2.0).clamp(0.0, 1.0).toDouble())
        : Curves.easeInOutCubic
            .transform(((1.0 - t) * 2.0).clamp(0.0, 1.0).toDouble());

    final double panelHeight = size.height * 0.54 * curtainClose;
    final Paint obsidianPaint = Paint()..color = const Color(0xFF07090E);
    final Paint crimsonTrimPaint = Paint()
      ..color = const Color(0xFF520002).withValues(alpha: 0.90);
    final Paint goldEdgePaint = Paint()
      ..color = const Color(0xFFFFD700).withValues(alpha: 0.85)
      ..strokeWidth = 2.6;

    // Top tinted privacy glass partition sliding down
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, panelHeight),
      obsidianPaint,
    );
    // Bottom brushed leather console rising up
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - panelHeight, size.width, panelHeight),
      obsidianPaint,
    );

    // Subtle crimson accent inner bevel
    if (panelHeight > 10) {
      canvas.drawRect(
        Rect.fromLTWH(0, panelHeight - 6, size.width, 6),
        crimsonTrimPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - panelHeight, size.width, 6),
        crimsonTrimPaint,
      );
      canvas.drawLine(
        Offset(0, panelHeight),
        Offset(size.width, panelHeight),
        goldEdgePaint,
      );
      canvas.drawLine(
        Offset(0, size.height - panelHeight),
        Offset(size.width, size.height - panelHeight),
        goldEdgePaint,
      );
    }

    // Center gold fader bars illuminating briefly as partition peaks
    if (curtainClose > 0.35) {
      final double alpha =
          ((curtainClose - 0.35) / 0.65).clamp(0.0, 1.0).toDouble();
      final Paint faderTrack = Paint()
        ..color = const Color(0xFF1E293B).withValues(alpha: alpha * 0.85)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round;
      final Paint faderGold = Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: alpha)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round;
      final Paint faderCyan = Paint()
        ..color = const Color(0xFF0CB6D4).withValues(alpha: alpha)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round;

      final double cx = size.width * 0.5;
      final double cy = size.height * 0.5;
      const List<double> offsets = <double>[-54, -18, 18, 54];
      for (int i = 0; i < offsets.length; i++) {
        final double x = cx + offsets[i];
        canvas.drawLine(
          Offset(x, cy - 30),
          Offset(x, cy + 30),
          faderTrack,
        );
        final double level =
            (0.25 + 0.65 * math.sin((t * math.pi * 2.0) + (i * 0.9)).abs())
                .clamp(0.15, 0.95)
                .toDouble();
        canvas.drawLine(
          Offset(x, cy + 30),
          Offset(x, cy + 30 - (60 * level)),
          i.isEven ? faderGold : faderCyan,
        );
      }
    }
  }

  @override
  bool shouldRepaint(
      covariant _PrivacyPartitionConsoleTransitionPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}


