import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../offline_manager.dart';
import '../services/hardware_profile_service.dart';
import '../ui/boondocks_character_rig.dart';
import 'story_asset_registry.dart';

/// Centralized registry mapping the exact committed `asset_*` filenames on disk
/// in `assets/dashboard/loops/` (4 Dashboard card stills) and `assets/videos/`
/// (5 animated transition stingers) without renaming any binary asset files.
///
/// Cards 1 & 2 continue using [StoryAssetRegistry.storyDoorCard] and
/// [StoryAssetRegistry.quickPlayCard]. Card 7 (Instructions) uses the cohesive
/// 60fps Midnight Premiere animated fallback canvas until artwork is uploaded.
class DashboardMediaRegistry {
  DashboardMediaRegistry._();

  // ---------------------------------------------------------------------------
  // 4 DASHBOARD CARD ARTWORK STILLS (`assets/dashboard/loops/`)
  // ---------------------------------------------------------------------------

  /// Card 3: Multiplayer Soundstage — Live cinema soundstage with crossed
  /// golden & cyan spotlights, camera crew, red carpet, and cast.
  static const String cardMultiplayerImage =
      'assets/dashboard/loops/asset_466836665_1796268832265747.webp';

  /// Card 4: Dressing Room — Backstage Hollywood lit vanity mirror, wardrobe
  /// rack, and crimson velvet curtain.
  static const String cardDressingRoomImage =
      'assets/dashboard/loops/asset_522796419_1796268832597154.webp';

  /// Card 5: VIP Box Office — 24K Gold Art Deco theater box office booth with
  /// crimson velvet ropes & crossed premiere beams.
  static const String cardVipBoxOfficeImage =
      'assets/dashboard/loops/asset_789614017_1796268833081220.webp';

  /// Card 6: Settings — Illuminated studio audio & broadcast mixing console.
  static const String cardSettingsImage =
      'assets/dashboard/loops/asset_143995372_1796268833420813.webp';

  /// Card 7: Instructions — 24K brushed gold director's megaphone, Hollywood
  /// clapperboard & glowing rulebook scroll under crossed gold/cyan spotlights.
  static const String cardInstructionsImage =
      'assets/dashboard/loops/07_instructions_card.webp';

  static const StoryMediaSlot multiplayerCardSlot = StoryMediaSlot(
    key: 'dashboard_multiplayer_soundstage',
    label: 'Multiplayer Soundstage',
    stillAssetPath: cardMultiplayerImage,
    videoAssetPath: null,
  );

  static const StoryMediaSlot dressingRoomCardSlot = StoryMediaSlot(
    key: 'dashboard_dressing_room',
    label: 'Dressing Room',
    stillAssetPath: cardDressingRoomImage,
    videoAssetPath: null,
  );

  static const StoryMediaSlot vipBoxOfficeCardSlot = StoryMediaSlot(
    key: 'dashboard_vip_box_office',
    label: 'VIP Box Office',
    stillAssetPath: cardVipBoxOfficeImage,
    videoAssetPath: null,
  );

  static const StoryMediaSlot settingsCardSlot = StoryMediaSlot(
    key: 'dashboard_settings',
    label: 'Studio Settings',
    stillAssetPath: cardSettingsImage,
    videoAssetPath: null,
  );

  /// Card 7: Instructions — Bespoke Midnight Premiere & 24K Gold `.webp` artwork
  /// with procedural animated fallback canvas if unavailable.
  static const StoryMediaSlot instructionsCardSlot = StoryMediaSlot(
    key: 'dashboard_instructions',
    label: 'Instructions',
    stillAssetPath: cardInstructionsImage,
    videoAssetPath: null,
  );

  // ---------------------------------------------------------------------------
  // 5 ANIMATED TRANSITION VIDEOS (`assets/videos/`, alongside `intro_opening.mp4`)
  // ---------------------------------------------------------------------------

  /// Transition 1: `IntroCinematicScreen` -> `LoginScreen`
  /// Premiere red carpet entrance with glowing golden marquee doors & paparazzi.
  static const String transitionIntroToLogin =
      'assets/videos/asset_725809576_1796268835934490.mp4';

  /// Transition 2: `LoginScreen` -> `LivingMarqueeDashboardScreen`
  /// Crimson velvet theater curtains (`#520002` / `#E11342`) with 24K gold tassels.
  static const String transitionLoginToDashboard =
      'assets/videos/asset_1030679702_1796268835516310.mp4';

  /// Transition 3: Dashboard / Lobby -> `LiveKitSoundstageScreen`
  /// Cinema camera lens aperture iris shutter opening onto the live soundstage.
  static const String transitionSoundstageEntry =
      'assets/videos/asset_365321447_1796268835100555.mp4';

  /// Transition 4: `CouchPassPlayMatchRunner` Pass-the-Phone Handoff
  /// Center-stage golden spotlight beam whip-pan onto the next local actor.
  static const String transitionCouchHandoff =
      'assets/videos/asset_818129169_1796268834703533.mp4';

  /// Transition 5: Stage Take -> `TriModalJudgingScreen` Verdict
  /// 24K gold wax-sealed crimson Academy Awards envelope reveal.
  static const String transitionVerdictReveal =
      'assets/videos/asset_268816382_1796268834269001.mp4';

  // ---------------------------------------------------------------------------
  // 22 VERIFIED NEW ASSETS (`assets/new_assets101_manifest.json`)
  // ---------------------------------------------------------------------------

  /// Character #15: Ricky "The Closer" Banks (Talent Manager / Agent)
  static const String charManagerRickyStill =
      'assets/characters/char_manager_ricky.webp';
  static const String charManagerRickyVideo =
      'assets/characters/loops/char_manager_ricky.mp4';

  static const StoryMediaSlot charManagerRickySlot = StoryMediaSlot(
    key: 'char_manager_ricky',
    label: 'Ricky "The Closer" Banks',
    stillAssetPath: charManagerRickyStill,
    videoAssetPath: charManagerRickyVideo,
    isSilentLoop: true,
  );

  /// Dashboard 1 Hero Background: 2027 Escalade VIP Arrival POV
  static const String dash1EscaladeBgStill =
      'assets/dashboard/loops/dash1_escalade_limo_bg.webp';
  static const String dash1EscaladeBgVideo =
      'assets/dashboard/loops/dash1_escalade_limo_bg.mp4';

  static const StoryMediaSlot dash1EscaladeBgSlot = StoryMediaSlot(
    key: 'dash1_escalade_limo_bg',
    label: '2027 Escalade VIP Arrival',
    stillAssetPath: dash1EscaladeBgStill,
    videoAssetPath: dash1EscaladeBgVideo,
    isSilentLoop: true,
  );

  /// Dashboard 1 Four Dynamic Cards
  static const String dash1SinglePlayerStill =
      'assets/dashboard/loops/dash1_01_single_player.webp';
  static const String dash1SinglePlayerVideo =
      'assets/dashboard/loops/dash1_01_single_player.mp4';
  static const StoryMediaSlot dash1SinglePlayerSlot = StoryMediaSlot(
    key: 'dash1_01_single_player',
    label: 'Single Player',
    stillAssetPath: dash1SinglePlayerStill,
    videoAssetPath: dash1SinglePlayerVideo,
    isSilentLoop: true,
  );

  static const String dash1MultiplayerStill =
      'assets/dashboard/loops/dash1_02_multiplayer.webp';
  static const String dash1MultiplayerVideo =
      'assets/dashboard/loops/dash1_02_multiplayer.mp4';
  static const StoryMediaSlot dash1MultiplayerSlot = StoryMediaSlot(
    key: 'dash1_02_multiplayer',
    label: 'Multiplayer',
    stillAssetPath: dash1MultiplayerStill,
    videoAssetPath: dash1MultiplayerVideo,
    isSilentLoop: true,
  );

  static const String dash1InvitesStill =
      'assets/dashboard/loops/dash1_03_invites.webp';
  static const String dash1InvitesVideo =
      'assets/dashboard/loops/dash1_03_invites.mp4';
  static const StoryMediaSlot dash1InvitesSlot = StoryMediaSlot(
    key: 'dash1_03_invites',
    label: 'Invites',
    stillAssetPath: dash1InvitesStill,
    videoAssetPath: dash1InvitesVideo,
    isSilentLoop: true,
  );

  static const String dash1SettingsStill =
      'assets/dashboard/loops/dash1_04_settings.webp';
  static const String dash1SettingsVideo =
      'assets/dashboard/loops/dash1_04_settings.mp4';
  static const StoryMediaSlot dash1SettingsSlot = StoryMediaSlot(
    key: 'dash1_04_settings',
    label: 'Studio Settings',
    stillAssetPath: dash1SettingsStill,
    videoAssetPath: dash1SettingsVideo,
    isSilentLoop: true,
  );

  /// Dashboard 2 New Feature Loops
  static const String dash2WarmupDojoStill =
      'assets/dashboard/loops/dash2_warmup_dojo.webp';
  static const String dash2WarmupDojoVideo =
      'assets/dashboard/loops/dash2_warmup_dojo.mp4';
  static const StoryMediaSlot dash2WarmupDojoSlot = StoryMediaSlot(
    key: 'dash2_warmup_dojo',
    label: 'Acting Warm-Up Dojo',
    stillAssetPath: dash2WarmupDojoStill,
    videoAssetPath: dash2WarmupDojoVideo,
    isSilentLoop: true,
  );

  static const String dash2DailyCallSheetStill =
      'assets/dashboard/loops/dash2_daily_call_sheet.webp';
  static const String dash2DailyCallSheetVideo =
      'assets/dashboard/loops/dash2_daily_call_sheet.mp4';
  static const StoryMediaSlot dash2DailyCallSheetSlot = StoryMediaSlot(
    key: 'dash2_daily_call_sheet',
    label: 'Daily Call Sheet & Streak',
    stillAssetPath: dash2DailyCallSheetStill,
    videoAssetPath: dash2DailyCallSheetVideo,
    isSilentLoop: true,
  );

  static const String dash2CustomSceneStudioStill =
      'assets/dashboard/loops/dash2_custom_scene_studio.webp';
  static const String dash2CustomSceneStudioVideo =
      'assets/dashboard/loops/dash2_custom_scene_studio.mp4';
  static const StoryMediaSlot dash2CustomSceneStudioSlot = StoryMediaSlot(
    key: 'dash2_custom_scene_studio',
    label: 'Scene Vault & Custom Scene Studio',
    stillAssetPath: dash2CustomSceneStudioStill,
    videoAssetPath: dash2CustomSceneStudioVideo,
    isSilentLoop: true,
  );

  static const String dash2CareerRadarHubStill =
      'assets/dashboard/loops/dash2_career_radar_hub.webp';
  static const String dash2CareerRadarHubVideo =
      'assets/dashboard/loops/dash2_career_radar_hub.mp4';
  static const StoryMediaSlot dash2CareerRadarHubSlot = StoryMediaSlot(
    key: 'dash2_career_radar_hub',
    label: 'Dressing Room & 24K Skill Radar Hub',
    stillAssetPath: dash2CareerRadarHubStill,
    videoAssetPath: dash2CareerRadarHubVideo,
    isSilentLoop: true,
  );

  /// Signature Escalade Step-Out Transition (verified on disk)
  static const String transitionLimoDoorStepOut =
      'assets/videos/trans_limo_door_step_out.mp4';

  /// Future-Ready Optional Transition Slots (safe rootBundle existence check
  /// triggers instant 60fps Midnight Premiere & 24K Gold procedural transitions
  /// until uploaded, then auto-plays the .mp4 with zero code edits).
  static const String transitionLimoToSettings =
      'assets/videos/trans_limo_to_settings.mp4';
  static const String transitionToDailyCall =
      'assets/videos/trans_to_daily_call.mp4';
  static const String transitionToWarmupDojo =
      'assets/videos/trans_to_warmup_dojo.mp4';
  static const String transitionToWritersRoom =
      'assets/videos/trans_to_writers_room.mp4';
  static const String transitionPremiereReelShutter =
      'assets/videos/trans_premiere_reel_shutter.mp4';

  /// Complete manifest list of all 22 newly pushed assets on `main`.
  static const List<String> allTwentyTwoNewAssets = <String>[
    'assets/new_assets101_manifest.json',
    charManagerRickyStill,
    charManagerRickyVideo,
    dash1EscaladeBgStill,
    dash1EscaladeBgVideo,
    dash1SinglePlayerStill,
    dash1SinglePlayerVideo,
    dash1MultiplayerStill,
    dash1MultiplayerVideo,
    dash1InvitesStill,
    dash1InvitesVideo,
    dash1SettingsStill,
    dash1SettingsVideo,
    dash2WarmupDojoStill,
    dash2WarmupDojoVideo,
    dash2DailyCallSheetStill,
    dash2DailyCallSheetVideo,
    dash2CustomSceneStudioStill,
    dash2CustomSceneStudioVideo,
    dash2CareerRadarHubStill,
    dash2CareerRadarHubVideo,
    transitionLimoDoorStepOut,
  ];
}

/// Hybrid `.webp` -> `.mp4` -> Animated Fallback Living Media surface.
///
/// Rendering contract:
/// 1. Renders a rich Midnight Premiere & 24K Gold atmospheric canvas immediately (zero black frames).
/// 2. In **Animated Photo Mode** (for `.webp` stills including the 4 Dashboard card artworks),
///    applies a 60fps **Cinematic Living-Photo Rig**:
///    - Continuous ease-in-out breathing Ken Burns zoom (`1.00 -> 1.07 -> 1.00`, `11s`)
///      with subtle horizontal drift (`-6px -> +6px`).
///    - Sweeping 24K gold & cyan diagonal spotlight beam shimmer (`IgnorePointer`).
///    - Rising golden premiere dust motes for unified visual energy alongside video loops.
/// 3. In **Video Loop Mode** (Cards 1 & 2 and any `.mp4` loops), displays the `.webp` poster
///    immediately (`BoxFit.cover`, zero black flash), plays muted (`volume: 0.0`), respects
///    [HardwareProfileService.maxSimultaneousVideoLoops] and [WidgetsBindingObserver], and
///    loops seamlessly by seeking back to `120ms` at `duration - 220ms` so clips never stutter.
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
  final bool enable3DTouchTilt;
  final bool showBottomScrim;
  final AlignmentGeometry alignment;
  final bool enableKenBurnsZoom;
  final bool enableHighDpiHeroUpgrade;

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
    this.enable3DTouchTilt = false,
    this.showBottomScrim = true,
    this.alignment = Alignment.center,
    this.enableKenBurnsZoom = true,
    this.enableHighDpiHeroUpgrade = false,
  });

  @override
  State<LivingMediaCard> createState() => _LivingMediaCardState();
}

class _LivingMediaCardState extends State<LivingMediaCard>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static final Set<Object> _activeLoopTokens = <Object>{};
  static const Duration _kLoopTrimStart = Duration(milliseconds: 120);
  static const Duration _kLoopTrimEndMargin = Duration(milliseconds: 220);
  static const Duration _kMinSeamlessLoopDuration = Duration(milliseconds: 520);

  final Object _loopToken = Object();
  bool _holdsLoopSlot = false;

  VideoPlayerController? _controller;
  bool _videoReady = false;
  bool _videoFailed = false;
  bool _completionFired = false;
  bool _isSeekingLoopSeam = false;
  double _tiltX = 0.0;
  double _tiltY = 0.0;

  late final AnimationController _ambientSweepController;
  late final AnimationController _livingPhotoController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ambientSweepController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    // 11-second ease-in-out continuous breathing Ken Burns zoom & drift rig
    _livingPhotoController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 11),
    )..repeat(reverse: true);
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
      _isSeekingLoopSeam = false;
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
      final ctrl = _controller;
      if (ctrl != null && ctrl.value.isInitialized) {
        unawaited(ctrl.pause());
      }
    } else if (state == AppLifecycleState.resumed &&
        _wasPausedByLifecycle &&
        widget.playVideo) {
      _wasPausedByLifecycle = false;
      _resumeRecoveryTimer?.cancel();
      // Paint UI frame first, then wait 350ms for Android SurfaceFlinger /
      // MediaCodec surfaces to settle after an incoming phone call or switch.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _resumeRecoveryTimer?.cancel();
        _resumeRecoveryTimer = Timer(const Duration(milliseconds: 350), () {
          if (!mounted || !widget.playVideo) return;
          unawaited(_recoverVideoAfterLifecycleResume());
        });
      });
    }
  }

  Future<void> _recoverVideoAfterLifecycleResume() async {
    final ctrl = _controller;
    if (ctrl == null || !_videoReady || !ctrl.value.isInitialized) {
      _disposeController();
      if (mounted) {
        setState(() {
          _videoReady = false;
          _videoFailed = false;
        });
        unawaited(_initializeVideo());
      }
      return;
    }
    try {
      await ctrl.setVolume(_effectiveMuted ? 0.0 : 1.0);
      await ctrl.play().timeout(const Duration(seconds: 2));
    } catch (_) {
      // SurfaceTexture lost during phone call -> cleanly re-init video (or stay on crisp .webp still).
      _disposeController();
      if (mounted) {
        setState(() {
          _videoReady = false;
          _videoFailed = false;
        });
        unawaited(_initializeVideo());
      }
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
    if (widget.loop && created.value.duration > _kMinSeamlessLoopDuration) {
      try {
        await created.seekTo(_kLoopTrimStart);
      } catch (_) {}
    }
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
        if (widget.enableHighDpiHeroUpgrade) {
          final double dpr = WidgetsBinding
              .instance.platformDispatcher.views.isNotEmpty
              ? WidgetsBinding
                  .instance.platformDispatcher.views.first.devicePixelRatio
              : 1.0;
          try {
            final VideoPlayerController? highDpiCandidate =
                await OfflineManager.instance.createHighDpiHeroVideoController(
              baseAssetPath: assetPath,
              devicePixelRatio: dpr,
            );
            if (highDpiCandidate != null) {
              created = await _createAndStartController(
                created: highDpiCandidate,
              );
            }
          } catch (_) {
            try {
              await created?.dispose();
            } catch (_) {}
            created = null;
          }
        }
        if (created == null) {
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
    if (ctrl == null) return;
    final val = ctrl.value;
    if (!val.isInitialized || val.duration <= Duration.zero) return;

    if (widget.loop) {
      // Seamless loop seam trim: seek cleanly back to 120ms at duration - 220ms
      // so looping clips never stall or flash a black end frame at the seam.
      if (!_isSeekingLoopSeam &&
          val.duration > _kMinSeamlessLoopDuration &&
          val.position >= val.duration - _kLoopTrimEndMargin) {
        _isSeekingLoopSeam = true;
        unawaited(
          ctrl.seekTo(_kLoopTrimStart).whenComplete(() {
            if (!mounted) return;
            _isSeekingLoopSeam = false;
            if (!ctrl.value.isPlaying && widget.playVideo) {
              unawaited(ctrl.play());
            }
          }),
        );
      }
      return;
    }

    if (!_completionFired &&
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
    _resumeRecoveryTimer?.cancel();
    _resumeRecoveryTimer = null;
    WidgetsBinding.instance.removeObserver(this);
    _ambientSweepController.dispose();
    _livingPhotoController.dispose();
    _disposeController();
    super.dispose();
  }

  Widget _buildAnimatedFallbackCanvas() {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        _ambientSweepController,
        _livingPhotoController,
      ]),
      builder: (context, _) {
        final double phase = _ambientSweepController.value * 2 * math.pi;
        final double beamX = math.sin(phase) * 0.48;
        final double breathe =
            Curves.easeInOut.transform(_livingPhotoController.value);
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-0.85 + beamX, -1.0),
              end: Alignment(0.85 - beamX, 1.0),
              colors: <Color>[
                const Color(0xFF07090E),
                Color.lerp(
                      const Color(0xFF520002),
                      widget.accentColor,
                      0.22 + (breathe * 0.08),
                    ) ??
                    const Color(0xFF520002),
                const Color(0xFF0B101B),
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Sweeping Midnight Premiere spotlight & rising golden dust motes
              IgnorePointer(
                ignoring: true,
                child: CustomPaint(
                  painter: _LivingPhotoSpotlightAndMotesPainter(
                    sweepProgress: _ambientSweepController.value,
                    breatheProgress: breathe,
                    accentColor: widget.accentColor,
                    seedHash: widget.slot.key.hashCode,
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.fallbackIcon,
                      size: 38,
                      color: widget.accentColor.withValues(alpha: 0.56),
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
                            color: widget.accentColor.withValues(alpha: 0.68),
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
        alignment: widget.alignment,
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        errorBuilder: (_, __, ___) {
          if (stillAsset != null && stillAsset.isNotEmpty) {
            return Image.asset(
              stillAsset,
              fit: widget.fit,
              alignment: widget.alignment,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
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
        alignment: widget.alignment,
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    if (baseImage == null) return const SizedBox.shrink();

    // Never double-zoom or overscan full-screen hero backgrounds when Ken Burns is disabled.
    if (!widget.enableKenBurnsZoom) {
      return RepaintBoundary(child: baseImage);
    }

    // 60fps Cinematic Living-Photo Rig (for compact dashboard/story cards):
    // - 11s ease-in-out Ken Burns breathing zoom (1.00 -> 1.07 -> 1.00)
    // - Subtle horizontal drift (-6px -> +6px)
    // - Sweeping 24K gold/cyan diagonal spotlight beam shimmer + rising dust motes
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[
          _livingPhotoController,
          _ambientSweepController,
        ]),
        child: baseImage,
        builder: (context, child) {
          final double eased =
              Curves.easeInOut.transform(_livingPhotoController.value);
          final double scale = 1.00 + (0.07 * eased);
          final double dx = -6.0 + (12.0 * eased);
          final double dy = math.sin(eased * math.pi) * -2.5;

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
                ignoring: true,
                child: CustomPaint(
                  painter: _LivingPhotoSpotlightAndMotesPainter(
                    sweepProgress: _ambientSweepController.value,
                    breatheProgress: eased,
                    accentColor: widget.accentColor,
                    seedHash: widget.slot.key.hashCode,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    return _wrapWithTilt(
      ClipRRect(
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
                    alignment: widget.alignment,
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
              // Cinematic dark readability scrim at bottom (non-interactive)
              if (widget.showBottomScrim)
                const IgnorePointer(
                  ignoring: true,
                  child: DecoratedBox(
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
                ),
              if (widget.overlayChild != null) widget.overlayChild!,
            ],
          ),
        ),
      ),
    );
  }

  Widget _wrapWithTilt(Widget card) {
    if (!widget.enable3DTouchTilt) return card;
    return LayoutBuilder(
      builder: (context, constraints) {
        final double w =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
                ? constraints.maxWidth
                : 240.0;
        final double h =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
                ? constraints.maxHeight
                : 180.0;
        void updateTilt(Offset localPos) {
          final double nx = ((localPos.dx / w) - 0.5).clamp(-0.5, 0.5).toDouble();
          final double ny = ((localPos.dy / h) - 0.5).clamp(-0.5, 0.5).toDouble();
          if (!mounted) return;
          setState(() {
            _tiltY = -nx * 0.14;
            _tiltX = ny * 0.14;
          });
        }

        void resetTilt() {
          if (!mounted) return;
          setState(() {
            _tiltX = 0.0;
            _tiltY = 0.0;
          });
        }

        final Matrix4 matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0014)
          ..rotateX(_tiltX)
          ..rotateY(_tiltY);

        return Listener(
          onPointerDown: (e) => updateTilt(e.localPosition),
          onPointerMove: (e) => updateTilt(e.localPosition),
          onPointerUp: (_) => resetTilt(),
          onPointerCancel: (_) => resetTilt(),
          child: TweenAnimationBuilder<Matrix4>(
            tween: Matrix4Tween(begin: matrix, end: matrix),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Transform(
              alignment: Alignment.center,
              transform: value,
              child: child,
            ),
            child: card,
          ),
        );
      },
    );
  }
}

/// 60fps overlay painter for Animated Photo Mode:
/// draws a sweeping 24K Gold / Soundstage Cyan diagonal spotlight shimmer
/// plus rising golden premiere dust motes so photo cards match the motion
/// energy of looping video cards.
class _LivingPhotoSpotlightAndMotesPainter extends CustomPainter {
  final double sweepProgress;
  final double breatheProgress;
  final Color accentColor;
  final int seedHash;

  const _LivingPhotoSpotlightAndMotesPainter({
    required this.sweepProgress,
    required this.breatheProgress,
    required this.accentColor,
    required this.seedHash,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final double phase = sweepProgress * 2.0 * math.pi;

    // 1. Diagonal sweeping 24K gold / cyan spotlight shimmer beam
    final double sweepX =
        -size.width * 0.45 + (size.width * 1.90 * sweepProgress);
    final double beamWidth = (size.width * 0.34).clamp(48.0, 180.0).toDouble();
    final Path beamPath = Path()
      ..moveTo(sweepX, 0)
      ..lineTo(sweepX + beamWidth, 0)
      ..lineTo(sweepX + beamWidth - size.height * 0.42, size.height)
      ..lineTo(sweepX - size.height * 0.42, size.height)
      ..close();

    final Color secondaryTint = Color.lerp(
          const Color(0xFF0CB6D4),
          accentColor,
          0.55,
        ) ??
        const Color(0xFFFFD700);

    final Paint beamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.transparent,
          const Color(0xFFFFD700).withValues(alpha: 0.11 + (0.04 * breatheProgress)),
          secondaryTint.withValues(alpha: 0.14),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.42, 0.62, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(beamPath, beamPaint);

    // 2. Soft top premiere rim glow
    final Paint rimPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(math.sin(phase) * 0.45, -0.82),
        radius: 0.95,
        colors: <Color>[
          accentColor.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), rimPaint);

    // 3. Subtle rising 24K golden premiere dust motes (deterministic per card)
    const int moteCount = 14;
    final Paint motePaint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < moteCount; i++) {
      final int salt = (seedHash ^ (i * 2654435761)) & 0x7FFFFFFF;
      final double baseX = ((salt % 1000) / 1000.0);
      final double startOffset = (((salt >> 10) % 1000) / 1000.0);
      final double speed = 0.65 + (((salt >> 20) % 50) / 100.0);
      final double radius = 1.1 + (((salt >> 4) % 18) / 10.0);

      final double life = (startOffset + (sweepProgress * speed)) % 1.0;
      final double y = size.height * (1.05 - (life * 1.12));
      final double sway = math.sin((life * 2.0 * math.pi) + i) * 7.5;
      final double x =
          (baseX * size.width + sway).clamp(2.0, size.width - 2.0).toDouble();

      final double fadeEdge = math.sin(life * math.pi).clamp(0.0, 1.0).toDouble();
      final double alpha = (0.18 + (0.42 * fadeEdge)).clamp(0.0, 0.65).toDouble();

      motePaint.color = (i % 3 == 0 ? const Color(0xFF0CB6D4) : const Color(0xFFFFD700))
          .withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), radius, motePaint);
    }
  }

  @override
  bool shouldRepaint(
    covariant _LivingPhotoSpotlightAndMotesPainter oldDelegate,
  ) =>
      oldDelegate.sweepProgress != sweepProgress ||
      oldDelegate.breatheProgress != breatheProgress ||
      oldDelegate.accentColor != accentColor;
}

/// Breathing Character Portrait that prefers the verified `.webp` portrait,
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
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        errorBuilder: (_, __, ___) {
          if (jpgFallback != null) {
            return Image.asset(
              jpgFallback,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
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
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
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
