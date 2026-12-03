import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/hardware_profile_service.dart';
import '../ui/boondocks_character_rig.dart';
import 'story_asset_registry.dart';

/// Hybrid `.webp` -> `.mp4` -> Animated Fallback Living Media surface.
///
/// Rendering contract:
/// 1. Renders a rich Midnight Premiere & 24K Gold atmospheric canvas immediately (zero black frames).
/// 2. Overlays the crisp `.webp` still at `BoxFit.cover` if bundled/available.
/// 3. Loads the matching H.264 `.mp4` off-thread (`VideoPlayerController.asset` or CDN `networkUrl`),
///    cross-fading cleanly via `AnimatedOpacity` only after `controller.value.isInitialized == true`.
/// 4. Wraps every `VideoPlayerController` in `WidgetsBindingObserver` pause/resume lifecycle guards
///    and full `dispose()` cleanup so Galaxy S26 Ultra 120Hz & iOS Safari PWA never leak decoders.
/// 5. Gracefully falls back `.mp4 -> .webp -> styled 2.5D fallback` with zero uncaught exceptions.
class LivingMediaCard extends StatefulWidget {
  final StoryMediaSlot slot;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final BoxFit fit;
  final bool playVideo;
  final bool loop;
  final bool muted;
  final Color accentColor;
  final IconData fallbackIcon;
  final String? fallbackTitle;
  final Widget? overlayChild;
  final VoidCallback? onVideoCompleted;

  const LivingMediaCard({
    super.key,
    required this.slot,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.fit = BoxFit.cover,
    this.playVideo = true,
    this.loop = true,
    this.muted = true,
    this.accentColor = const Color(0xFFFFD700),
    this.fallbackIcon = Icons.movie_creation_rounded,
    this.fallbackTitle,
    this.overlayChild,
    this.onVideoCompleted,
  });

  @override
  State<LivingMediaCard> createState() => _LivingMediaCardState();
}

class _LivingMediaCardState extends State<LivingMediaCard>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static final Set<Object> _activeLoopTokens = <Object>{};
  final Object _loopToken = Object();
  bool _holdsLoopSlot = false;

  VideoPlayerController? _controller;
  bool _videoReady = false;
  bool _videoFailed = false;
  bool _completionFired = false;
  late final AnimationController _ambientSweepController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ambientSweepController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    if (widget.playVideo) {
      unawaited(_initializeVideo());
    }
  }

  bool get _effectiveMuted => widget.muted || widget.slot.isSilentLoop;

  @override
  void didUpdateWidget(covariant LivingMediaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slot.key != widget.slot.key ||
        oldWidget.slot.videoAssetPath != widget.slot.videoAssetPath ||
        oldWidget.slot.stillAssetPath != widget.slot.stillAssetPath ||
        oldWidget.playVideo != widget.playVideo) {
      _disposeController();
      _videoReady = false;
      _videoFailed = false;
      _completionFired = false;
      if (widget.playVideo) {
        unawaited(_initializeVideo());
      }
    } else if (_controller != null && _videoReady) {
      if (oldWidget.muted != widget.muted ||
          oldWidget.slot.isSilentLoop != widget.slot.isSilentLoop) {
        unawaited(_controller!.setVolume(_effectiveMuted ? 0.0 : 1.0));
      }
      if (oldWidget.loop != widget.loop) {
        unawaited(_controller!.setLooping(widget.loop));
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final ctrl = _controller;
    if (ctrl == null || !_videoReady) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      unawaited(ctrl.pause());
    } else if (state == AppLifecycleState.resumed && widget.playVideo) {
      unawaited(ctrl.play());
    }
  }

  Future<VideoPlayerController> _createAndStartController({
    required VideoPlayerController created,
  }) async {
    await created.initialize().timeout(const Duration(seconds: 6));
    if (!mounted) {
      await created.dispose();
      throw StateError('Widget unmounted during video init');
    }
    await created.setLooping(widget.loop);
    await created.setVolume(_effectiveMuted ? 0.0 : 1.0);
    created.addListener(_handleVideoTick);
    try {
      await created.play();
    } catch (_) {
      // iOS Safari / desktop browsers may block unmuted autoplay prior to tap;
      // fall back to muted playback immediately so zero black/dead frames occur.
      if (!_effectiveMuted) {
        await created.setVolume(0.0);
        await created.play();
      } else {
        rethrow;
      }
    }
    return created;
  }

  Future<void> _initializeVideo() async {
    final assetPath = widget.slot.videoAssetPath;
    final remoteUrl = widget.slot.remoteVideoUrl;
    if ((assetPath == null || assetPath.isEmpty) &&
        (remoteUrl == null || remoteUrl.isEmpty)) {
      return;
    }

    // Enforce HardwareProfileService simultaneous video loop budget for ambient looping cards.
    // Non-looping full-screen Story Cutscenes always play without hitting the ambient loop cap.
    if (widget.loop) {
      final int budget =
          HardwareProfileService.instance.maxSimultaneousVideoLoops;
      if (!_holdsLoopSlot) {
        if (_activeLoopTokens.length >= budget) {
          return;
        }
        _activeLoopTokens.add(_loopToken);
        _holdsLoopSlot = true;
      }
    }

    VideoPlayerController? created;
    try {
      if (assetPath != null && assetPath.isNotEmpty) {
        try {
          created = await _createAndStartController(
            created: VideoPlayerController.asset(
              assetPath,
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            ),
          );
        } catch (localErr) {
          try {
            await created?.dispose();
          } catch (_) {}
          created = null;
          if (!mounted) return;
          if (remoteUrl != null && remoteUrl.isNotEmpty) {
            created = await _createAndStartController(
              created: VideoPlayerController.networkUrl(
                Uri.parse(remoteUrl),
                videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
              ),
            );
          } else {
            rethrow;
          }
        }
      } else if (remoteUrl != null && remoteUrl.isNotEmpty) {
        created = await _createAndStartController(
          created: VideoPlayerController.networkUrl(
            Uri.parse(remoteUrl),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          ),
        );
      }

      if (created == null) return;
      if (!mounted) {
        created.removeListener(_handleVideoTick);
        await created.dispose();
        return;
      }
      setState(() {
        _controller = created;
        _videoReady = true;
        _videoFailed = false;
      });
    } catch (e) {
      try {
        await created?.dispose();
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(
          'LivingMediaCard fallback to .webp/animated canvas for ${widget.slot.key}: $e',
        );
      }
      _releaseLoopSlot();
      if (mounted) {
        setState(() {
          _videoReady = false;
          _videoFailed = true;
        });
      }
    }
  }

  void _releaseLoopSlot() {
    if (_holdsLoopSlot) {
      _activeLoopTokens.remove(_loopToken);
      _holdsLoopSlot = false;
    }
  }

  void _handleVideoTick() {
    final ctrl = _controller;
    if (ctrl == null || widget.loop || _completionFired) return;
    final val = ctrl.value;
    if (val.isInitialized &&
        val.duration > Duration.zero &&
        val.position >= val.duration - const Duration(milliseconds: 180)) {
      _completionFired = true;
      widget.onVideoCompleted?.call();
    }
  }

  void _disposeController() {
    _releaseLoopSlot();
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      ctrl.removeListener(_handleVideoTick);
      unawaited(ctrl.pause());
      unawaited(ctrl.dispose());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ambientSweepController.dispose();
    _disposeController();
    super.dispose();
  }

  Widget _buildAnimatedFallbackCanvas() {
    return AnimatedBuilder(
      animation: _ambientSweepController,
      builder: (context, _) {
        final phase = _ambientSweepController.value * 2 * math.pi;
        final beamX = math.sin(phase) * 0.45;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-0.8 + beamX, -1.0),
              end: Alignment(0.8 - beamX, 1.0),
              colors: <Color>[
                const Color(0xFF07090E),
                Color.lerp(
                      const Color(0xFF520002),
                      widget.accentColor,
                      0.18,
                    ) ??
                    const Color(0xFF520002),
                const Color(0xFF0B101B),
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Subtle 24K / Crimson Hollywood spotlight beam
              Align(
                alignment: Alignment(beamX, -0.75),
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        widget.accentColor.withValues(alpha: 0.28),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.fallbackIcon,
                      size: 36,
                      color: widget.accentColor.withValues(alpha: 0.52),
                    ),
                    if (widget.fallbackTitle != null &&
                        widget.fallbackTitle!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          widget.fallbackTitle!,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            color: widget.accentColor.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPosterLayer() {
    final stillAsset = widget.slot.stillAssetPath;
    final remoteStill = widget.slot.remoteStillUrl;

    Widget? baseImage;
    if (remoteStill != null && remoteStill.isNotEmpty) {
      baseImage = Image.network(
        remoteStill,
        fit: widget.fit,
        errorBuilder: (_, __, ___) {
          if (stillAsset != null && stillAsset.isNotEmpty) {
            return Image.asset(
              stillAsset,
              fit: widget.fit,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            );
          }
          return const SizedBox.shrink();
        },
      );
    } else if (stillAsset != null && stillAsset.isNotEmpty) {
      baseImage = Image.asset(
        stillAsset,
        fit: widget.fit,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    if (baseImage == null) return const SizedBox.shrink();

    // Subtle GPU Ken Burns cinematic pan/zoom + spotlight shimmer while video
    // is warming up or when a slot relies on its bundled high-res .webp artwork.
    return AnimatedBuilder(
      animation: _ambientSweepController,
      child: baseImage,
      builder: (context, child) {
        final phase = _ambientSweepController.value * 2 * math.pi;
        final double scale = 1.035 + (math.sin(phase) * 0.025);
        final double dx = math.sin(phase * 0.5) * 5.0;
        final double dy = math.cos(phase) * 3.5;
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: Offset(dx, dy),
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(math.sin(phase) * 0.55, -0.45),
                    radius: 0.95,
                    colors: <Color>[
                      widget.accentColor.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildAnimatedFallbackCanvas(),
            _buildPosterLayer(),
            if (!_videoFailed && ctrl != null && ctrl.value.isInitialized)
              AnimatedOpacity(
                opacity: _videoReady ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                child: FittedBox(
                  fit: widget.fit,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: ctrl.value.size.width > 0
                        ? ctrl.value.size.width
                        : 16,
                    height: ctrl.value.size.height > 0
                        ? ctrl.value.size.height
                        : 9,
                    child: VideoPlayer(ctrl),
                  ),
                ),
              ),
            // Cinematic dark readability scrim at bottom
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color(0x2207090E),
                    Color(0x4407090E),
                    Color(0xD807090E),
                  ],
                ),
              ),
            ),
            if (widget.overlayChild != null) widget.overlayChild!,
          ],
        ),
      ),
    );
  }
}

/// 2.5D Breathing Character Portrait that prefers the verified `.webp` portrait,
/// gracefully falls back to the bundled `.jpg` character illustration, and finally
/// renders our live `BoondocksAvatarPortrait` rig so zero broken images ever appear.
class LivingCharacterPortrait extends StatefulWidget {
  final String characterId;
  final double size;
  final Color? rimColor;
  final bool animateBreathing;

  const LivingCharacterPortrait({
    super.key,
    required this.characterId,
    this.size = 96,
    this.rimColor,
    this.animateBreathing = true,
  });

  @override
  State<LivingCharacterPortrait> createState() =>
      _LivingCharacterPortraitState();
}

class _LivingCharacterPortraitState extends State<LivingCharacterPortrait>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathController;

  @override
  void initState() {
    super.initState();
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (widget.animateBreathing) {
      _breathController.repeat();
    }
  }

  @override
  void dispose() {
    _breathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final archetype = resolveAvatarArchetype(widget.characterId);
    final accent = widget.rimColor ??
        (widget.characterId == 'oscar_titan'
            ? const Color(0xFFFFD700)
            : archetype.primaryInkColor);
    final webpPath = StoryAssetRegistry.primaryCharacterWebp(widget.characterId);
    final jpgFallback =
        StoryAssetRegistry.fallbackCharacterJpg(widget.characterId);

    Widget buildRigFallback() {
      return BoondocksAvatarPortrait(
        archetype: archetype,
        size: widget.size,
        isSelected: true,
        animationPhase: _breathController.value * 2 * math.pi,
      );
    }

    Widget portraitImage;
    if (webpPath != null) {
      portraitImage = Image.asset(
        webpPath,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          if (jpgFallback != null) {
            return Image.asset(
              jpgFallback,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => buildRigFallback(),
            );
          }
          return buildRigFallback();
        },
      );
    } else if (jpgFallback != null) {
      portraitImage = Image.asset(
        jpgFallback,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => buildRigFallback(),
      );
    } else {
      portraitImage = buildRigFallback();
    }

    return AnimatedBuilder(
      animation: _breathController,
      builder: (context, child) {
        final phase = _breathController.value * 2 * math.pi;
        final bobY = widget.animateBreathing ? math.sin(phase) * 2.4 : 0.0;
        final scale =
            widget.animateBreathing ? 1.0 + (math.sin(phase) * 0.015) : 1.0;
        return Transform.translate(
          offset: Offset(0, bobY),
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: accent, width: 2.2),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: accent.withValues(alpha: 0.45),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          ),
        );
      },
      child: portraitImage,
    );
  }
}
