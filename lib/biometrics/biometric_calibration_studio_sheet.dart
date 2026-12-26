import 'dart:async';
import 'dart:math' as math;
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../audio/voice_baseline.dart';
import '../camera/facial_telemetry.dart';
import '../qa/qa_overlay.dart';
import '../ui/crisp_cinema_backdrop.dart';
import '../ui/soundstage_audio_controller.dart';
import 'biometric_calibration_models.dart';
import 'calibration_persistence_service.dart';
import 'forensic_vocal_dsp.dart';

enum _FacialStage {
  idle,
  frontalNeutral,
  multiAngle3dSweep,
  duchenneVsSmirk,
  upperFaceDynamics,
  ocularAndJaw,
  locking,
  complete,
}

enum _VocalStage {
  idle,
  roomSilence,
  conversationalTruth,
  intimateWhisper,
  peakProjection,
  pokerFaceBluff,
  emotionalPivot,
  locking,
  complete,
}

/// Complete 2.5–3.0 Minute Scientific 3D Facial & Forensic Vocal Biometric
/// Calibration Studio (Max 3 Facial Slots + Max 3 Vocal Slots + Exact
/// Inverse-Variance Super-Template Fusion).
class BiometricCalibrationStudioSheet extends StatefulWidget {
  final String? ownerKey;
  final String? profileId;
  final bool? isGuestOverride;
  final bool? isGuest;
  final int initialTabIndex;
  final bool autoStartFullSuite;

  const BiometricCalibrationStudioSheet({
    super.key,
    this.ownerKey,
    this.profileId,
    this.isGuestOverride,
    this.isGuest,
    this.initialTabIndex = 0,
    this.autoStartFullSuite = false,
  });

  String? get resolvedOwnerKey =>
      (profileId != null && profileId!.trim().isNotEmpty)
          ? profileId
          : ownerKey;

  bool? get resolvedIsGuest => isGuest ?? isGuestOverride;

  static Future<void> show(
    BuildContext context, {
    String? ownerKey,
    String? profileId,
    bool? isGuestOverride,
    bool? isGuest,
    int initialTabIndex = 0,
    bool autoStartFullSuite = false,
  }) {
    final String? effectiveOwnerKey =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final bool? effectiveIsGuest = isGuest ?? isGuestOverride;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xDD04060A),
      builder: (_) => BiometricCalibrationStudioSheet(
        ownerKey: effectiveOwnerKey,
        profileId: profileId,
        isGuestOverride: effectiveIsGuest,
        isGuest: isGuest,
        initialTabIndex: initialTabIndex,
        autoStartFullSuite: autoStartFullSuite,
      ),
    );
  }

  @override
  State<BiometricCalibrationStudioSheet> createState() =>
      _BiometricCalibrationStudioSheetState();
}

class _BiometricCalibrationStudioSheetState
    extends State<BiometricCalibrationStudioSheet>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;
  final FacialTelemetryEngine _facialEngine = FacialTelemetryEngine();
  final ForensicVocalEngine _vocalEngine = ForensicVocalEngine();

  hw_cam.CameraController? _cameraController;
  hw_cam.CameraDescription? _frontCamera;

  UserFacialBiometricProfile? _facialProfile;
  UserVocalBiometricProfile? _vocalProfile;
  bool _loadingProfiles = true;

  // Full 3-Minute Suite Chaining
  bool _runningFullSuite = false;

  // Facial Studio State
  _FacialStage _facialStage = _FacialStage.idle;
  int? _targetFacialSlotIndex;
  bool _cameraInitializing = false;
  String? _facialError;
  Timer? _facialTickTimer;
  int _facialStageElapsedMs = 0;
  int _facialSessionStartMs = 0;
  int _facialTotalValidFrames = 0;
  int _facialBlinkCount = 0;
  bool _wasEyesOpenInStage5 = true;
  FacialCueSample? _prevFrontalSample;

  final List<FacialCueSample> _stage1FrontalSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage2LeftSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage2RightSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage2UpSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage2DownSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage3DuchenneSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage3SmirkSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage4UpperFaceSamples = <FacialCueSample>[];
  final List<FacialCueSample> _stage5OcularJawSamples = <FacialCueSample>[];

  // Guided Sequential Checklist State (Stages 2–5)
  static const int _kGuidedPoseHoldTargetMs = 900;
  Timer? _guidedAutoAdvanceTimer;

  int _stage2StepIndex = 0; // 0: LEFT, 1: RIGHT, 2: UP, 3: DOWN
  int _stage2HoldMs = 0;
  bool _stage2IsHittingPose = false;
  bool _stage2AllLockedFlash = false;
  final List<bool> _stage2StepsCompleted = <bool>[false, false, false, false];

  int _stage3StepIndex = 0; // 0: BIG LAUGHING SMILE, 1: COOL POKER SMIRK
  int _stage3HoldMs = 0;
  bool _stage3IsHittingPose = false;
  bool _stage3AllLockedFlash = false;
  final List<bool> _stage3StepsCompleted = <bool>[false, false];

  int _stage4StepIndex = 0; // 0: INTENSE MENACE, 1: WIDE-EYED SHOCK, 2: SOFT GRIEF
  int _stage4HoldMs = 0;
  int _stage4CueElapsedMs = 0;
  bool _stage4IsHittingPose = false;
  bool _stage4AllLockedFlash = false;
  final List<bool> _stage4StepsCompleted = <bool>[false, false, false];

  bool _stage5BlinksCompleted = false;
  int _stage5JawHoldMs = 0;
  bool _stage5IsJawArticulating = false;
  bool _stage5JawCompleted = false;
  bool _stage5AllLockedFlash = false;

  // Vocal Studio State
  _VocalStage _vocalStage = _VocalStage.idle;
  int? _targetVocalSlotIndex;
  String? _vocalError;
  Timer? _vocalTickTimer;
  int _vocalStageElapsedMs = 0;
  int _vocalSessionStartMs = 0;

  ForensicVocalSummary? _vStage1Silence;
  ForensicVocalSummary? _vStage2Truth;
  ForensicVocalSummary? _vStage3Whisper;
  ForensicVocalSummary? _vStage4Peak;
  ForensicVocalSummary? _vStage5Bluff;
  ForensicVocalSummary? _vStage6Pivot;

  SoundstageZone _previousAudioZone = SoundstageZone.starDressingRoom;

  static const int _kFaceStage1Ms = 15000;
  static const int _kFaceStage2Ms = 30000;
  static const int _kFaceStage3Ms = 15000;
  static const int _kFaceStage4Ms = 15000;
  static const int _kFaceStage5Ms = 12000;

  static const int _kVoiceStage1Ms = 10000;
  static const int _kVoiceStage2Ms = 20000;
  static const int _kVoiceStage3Ms = 15000;
  static const int _kVoiceStage4Ms = 15000;
  static const int _kVoiceStage5Ms = 15000;
  static const int _kVoiceStage6Ms = 15000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    QaBugReporterOverlay.setAutoDockedForFocusMode(true);
    _previousAudioZone = SoundstageAudioController.instance.activeZone;
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1).toInt(),
    );
    _vocalEngine.addListener(_onVocalEngineTick);
    _facialEngine.latestFrameSampleNotifier.addListener(_onLiveFacialFrame);
    unawaited(_enableWakelock());
    unawaited(_loadProfiles());
  }

  void _onVocalEngineTick() {
    if (mounted && _vocalStage != _VocalStage.idle) {
      setState(() {});
    }
  }

  Future<void> _enableWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  Future<void> _loadProfiles() async {
    final svc = CalibrationPersistenceService.instance;
    final facial = await svc.loadFacialProfile(
      profileId: widget.resolvedOwnerKey,
      ownerKey: widget.resolvedOwnerKey,
      isGuest: widget.resolvedIsGuest,
    );
    final vocal = await svc.loadVocalProfile(
      profileId: widget.resolvedOwnerKey,
      ownerKey: widget.resolvedOwnerKey,
      isGuest: widget.resolvedIsGuest,
    );
    if (!mounted) return;
    setState(() {
      _facialProfile = facial;
      _vocalProfile = vocal;
      _loadingProfiles = false;
    });
    if (widget.autoStartFullSuite) {
      unawaited(_startFullThreeMinuteSuite());
    }
  }

  Timer? _lifecycleResumeTimer;
  bool _wasInterruptedByLifecycle = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _lifecycleResumeTimer?.cancel();
      _lifecycleResumeTimer = null;
      _wasInterruptedByLifecycle = true;
      unawaited(_stopAllCaptureHardware());
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
    } else if (state == AppLifecycleState.resumed) {
      final bool wasInterrupted = _wasInterruptedByLifecycle;
      _wasInterruptedByLifecycle = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _lifecycleResumeTimer?.cancel();
        _lifecycleResumeTimer = Timer(const Duration(milliseconds: 350), () {
          if (!mounted) return;
          unawaited(_enableWakelock());
          if (wasInterrupted) {
            setState(() {
              _cameraInitializing = false;
              if (_facialStage != _FacialStage.idle) {
                _facialStage = _FacialStage.idle;
              }
              if (_vocalStage != _VocalStage.idle) {
                _vocalStage = _VocalStage.idle;
              }
            });
          }
        });
      });
    }
  }

  Future<void> _stopAllCaptureHardware() async {
    _facialTickTimer?.cancel();
    _facialTickTimer = null;
    _vocalTickTimer?.cancel();
    _vocalTickTimer = null;
    _guidedAutoAdvanceTimer?.cancel();
    _guidedAutoAdvanceTimer = null;
    _facialEngine.stopCalibration();
    try {
      await _vocalEngine.stopStreaming().timeout(const Duration(seconds: 2));
    } catch (_) {}
    await _teardownCamera();
  }

  Future<void> _teardownCamera() async {
    final cam = _cameraController;
    _cameraController = null;
    if (cam != null) {
      try {
        if (cam.value.isInitialized && cam.value.isStreamingImages) {
          await cam.stopImageStream().timeout(const Duration(seconds: 2));
        }
      } catch (_) {}
      try {
        await cam.dispose().timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _lifecycleResumeTimer?.cancel();
    _lifecycleResumeTimer = null;
    QaBugReporterOverlay.setAutoDockedForFocusMode(false);
    WidgetsBinding.instance.removeObserver(this);
    _vocalEngine.removeListener(_onVocalEngineTick);
    _facialEngine.latestFrameSampleNotifier.removeListener(_onLiveFacialFrame);
    _tabController.dispose();
    unawaited(_stopAllCaptureHardware());
    unawaited(_facialEngine.dispose());
    _vocalEngine.dispose();
    try {
      unawaited(WakelockPlus.disable());
    } catch (_) {}
    final audio = SoundstageAudioController.instance;
    if (audio.masterEnabled &&
        audio.musicEnabled &&
        !SoundstageAudioController.isSilentZone(_previousAudioZone)) {
      unawaited(audio.enterZone(_previousAudioZone));
    }
    super.dispose();
  }

  // ===========================================================================
  // FULL 3-MINUTE SUITE ORCHESTRATION (3D FACIAL -> 250ms SETTLE -> VOCAL)
  // ===========================================================================
  Future<void> _startFullThreeMinuteSuite() async {
    HapticFeedback.heavyImpact();
    _runningFullSuite = true;
    _tabController.animateTo(0);
    await _startFacialRecording(replaceSlotPosition: null);
  }

  // ===========================================================================
  // 6-STAGE 3D FACIAL BIOMETRIC RECORDING PIPELINE
  // ===========================================================================
  Future<void> _startFacialRecording({int? replaceSlotPosition}) async {
    await _stopAllCaptureHardware();
    await SoundstageAudioController.instance.stopAllMusicAndSfx(
      markSilentLiveStage: true,
    );

    _stage1FrontalSamples.clear();
    _stage2LeftSamples.clear();
    _stage2RightSamples.clear();
    _stage2UpSamples.clear();
    _stage2DownSamples.clear();
    _stage3DuchenneSamples.clear();
    _stage3SmirkSamples.clear();
    _stage4UpperFaceSamples.clear();
    _stage5OcularJawSamples.clear();
    _prevFrontalSample = null;
    _facialTotalValidFrames = 0;
    _facialBlinkCount = 0;
    _wasEyesOpenInStage5 = true;
    _targetFacialSlotIndex = replaceSlotPosition;
    _resetGuidedStageTrackers();

    if (!mounted) return;
    setState(() {
      _cameraInitializing = true;
      _facialError = null;
      _facialStage = _FacialStage.frontalNeutral;
      _facialStageElapsedMs = 0;
    });

    try {
      if (!kIsWeb) {
        PermissionStatus status = await Permission.camera.status;
        if (!status.isGranted) {
          status = await Permission.camera.request();
        }
        if (!status.isGranted) {
          if (!mounted) return;
          setState(() {
            _cameraInitializing = false;
            _facialStage = _FacialStage.idle;
            _facialError =
                'Camera permission is required for 3D Facial Biometric calibration.';
          });
          return;
        }
      }

      final cameras = await hw_cam.availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraInitializing = false;
          _facialStage = _FacialStage.idle;
          _facialError = 'No front camera detected on this device.';
        });
        return;
      }
      final front = cameras.firstWhere(
        (c) => c.lensDirection == hw_cam.CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _frontCamera = front;

      // CRITICAL: Always enableAudio: false during facial capture so Android
      // AudioRecord is NEVER contested!
      final controller = kIsWeb
          ? hw_cam.CameraController(
              front,
              hw_cam.ResolutionPreset.high,
              enableAudio: false,
            )
          : hw_cam.CameraController(
              front,
              hw_cam.ResolutionPreset.high,
              enableAudio: false,
              imageFormatGroup:
                  defaultTargetPlatform == TargetPlatform.android
                      ? hw_cam.ImageFormatGroup.nv21
                      : hw_cam.ImageFormatGroup.bgra8888,
            );
      await controller.initialize();
      if (!kIsWeb) {
        try {
          await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
        } catch (_) {}
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      _facialSessionStartMs = DateTime.now().millisecondsSinceEpoch;
      _facialEngine.startCalibration();

      if (!kIsWeb) {
        await controller.startImageStream((hw_cam.CameraImage image) {
          if (_facialStage == _FacialStage.idle ||
              _facialStage == _FacialStage.locking ||
              _facialStage == _FacialStage.complete) {
            return;
          }
          final elapsed = math.max(
            0,
            DateTime.now().millisecondsSinceEpoch - _facialSessionStartMs,
          );
          unawaited(_facialEngine.analyzeCameraImage(image, front, elapsed));
        });
      }

      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
      });

      _facialTickTimer?.cancel();
      _facialTickTimer = Timer.periodic(
        const Duration(milliseconds: 120),
        (_) => _tickFacialStage(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _facialStage = _FacialStage.idle;
        _facialError = 'Camera initialization failed: $e';
      });
    }
  }

  void _resetGuidedStageTrackers() {
    _guidedAutoAdvanceTimer?.cancel();
    _guidedAutoAdvanceTimer = null;

    _stage2StepIndex = 0;
    _stage2HoldMs = 0;
    _stage2IsHittingPose = false;
    _stage2AllLockedFlash = false;
    for (int i = 0; i < _stage2StepsCompleted.length; i++) {
      _stage2StepsCompleted[i] = false;
    }

    _stage3StepIndex = 0;
    _stage3HoldMs = 0;
    _stage3IsHittingPose = false;
    _stage3AllLockedFlash = false;
    for (int i = 0; i < _stage3StepsCompleted.length; i++) {
      _stage3StepsCompleted[i] = false;
    }

    _stage4StepIndex = 0;
    _stage4HoldMs = 0;
    _stage4CueElapsedMs = 0;
    _stage4IsHittingPose = false;
    _stage4AllLockedFlash = false;
    for (int i = 0; i < _stage4StepsCompleted.length; i++) {
      _stage4StepsCompleted[i] = false;
    }

    _stage5BlinksCompleted = false;
    _stage5JawHoldMs = 0;
    _stage5IsJawArticulating = false;
    _stage5JawCompleted = false;
    _stage5AllLockedFlash = false;
  }

  Future<void> _playGuidedStepConfirmChime() async {
    HapticFeedback.mediumImpact();
    try {
      final audio = SoundstageAudioController.instance;
      if (audio.masterEnabled && audio.sfxEnabled) {
        await audio.playClickSfx();
      }
    } catch (_) {}
  }

  void _scheduleGuidedAutoAdvance(Duration delay) {
    _guidedAutoAdvanceTimer?.cancel();
    _guidedAutoAdvanceTimer = Timer(delay, () {
      if (!mounted) return;
      _advanceFacialStage();
    });
  }

  double _neutralBrowBaselineMean() {
    if (_stage1FrontalSamples.isEmpty) return 0.32;
    return _stage1FrontalSamples.fold<double>(
          0.0,
          (sum, s) => sum + s.browGapRatio,
        ) /
        _stage1FrontalSamples.length;
  }

  double _perceivedFrontCameraYaw(double rawHeadEulerAngleY) {
    final bool isAndroidFront =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        _frontCamera?.lensDirection == hw_cam.CameraLensDirection.front;
    // Account for mirrored front-camera preview yaw on Android ML Kit so
    // perceived LEFT maps to negative yaw (<= -20°) and RIGHT to positive (>= +20°).
    return isAndroidFront ? -rawHeadEulerAngleY : rawHeadEulerAngleY;
  }

  void _onLiveFacialFrame() {
    final sample = _facialEngine.latestFrameSampleNotifier.value;
    if (sample == null || !sample.faceDetected) {
      _stage2IsHittingPose = false;
      _stage3IsHittingPose = false;
      _stage4IsHittingPose = false;
      _stage5IsJawArticulating = false;
      return;
    }
    if (_facialStage == _FacialStage.idle ||
        _facialStage == _FacialStage.locking ||
        _facialStage == _FacialStage.complete) {
      return;
    }

    _facialTotalValidFrames += 1;
    switch (_facialStage) {
      case _FacialStage.frontalNeutral:
        if (sample.headYaw.abs() <= 18.0 &&
            sample.headPitch.abs() <= 18.0 &&
            sample.mouthAperture <= 0.28) {
          final prev = _prevFrontalSample;
          final bool calm = prev == null ||
              ((sample.smileProb - prev.smileProb).abs() < 0.08 &&
                  (sample.browGapRatio - prev.browGapRatio).abs() < 0.08 &&
                  (sample.mouthAperture - prev.mouthAperture).abs() < 0.08);
          _prevFrontalSample = sample;
          if (calm) {
            _stage1FrontalSamples.add(sample);
          }
        }
        break;
      case _FacialStage.multiAngle3dSweep:
        final double perceivedYaw = _perceivedFrontCameraYaw(sample.headYaw);
        final bool hitLeft = perceivedYaw <= -20.0;
        final bool hitRight = perceivedYaw >= 20.0;
        final bool hitUp = sample.headPitch >= 12.0;
        final bool hitDown = sample.headPitch <= -10.0;

        if (hitLeft) _stage2LeftSamples.add(sample);
        if (hitRight) _stage2RightSamples.add(sample);
        if (hitUp) _stage2UpSamples.add(sample);
        if (hitDown) _stage2DownSamples.add(sample);

        if (!_stage2AllLockedFlash) {
          _stage2IsHittingPose = switch (_stage2StepIndex) {
            0 => hitLeft,
            1 => hitRight,
            2 => hitUp,
            3 => hitDown,
            _ => false,
          };
        }
        break;
      case _FacialStage.duchenneVsSmirk:
        if (_stage3StepIndex == 0) {
          if (sample.smileProb >= 0.58) {
            _stage3DuchenneSamples.add(sample);
            _stage3IsHittingPose = true;
          } else {
            _stage3IsHittingPose = false;
          }
        } else {
          if (sample.smileProb >= 0.14 && sample.smileProb <= 0.72) {
            _stage3SmirkSamples.add(sample);
            _stage3IsHittingPose = true;
          } else {
            _stage3IsHittingPose = false;
          }
        }
        break;
      case _FacialStage.upperFaceDynamics:
        _stage4UpperFaceSamples.add(sample);
        final double baseBrow = _neutralBrowBaselineMean();
        final double browDelta = sample.browGapRatio - baseBrow;
        _stage4IsHittingPose = switch (_stage4StepIndex) {
          0 => browDelta <= -0.025 || sample.browTensionIndex >= 0.45,
          1 => browDelta >= 0.025 ||
              ((sample.leftEyeOpen + sample.rightEyeOpen) * 0.5) >= 0.90,
          2 => sample.smileProb <= 0.18 && sample.headPitch <= 8.0,
          _ => false,
        };
        break;
      case _FacialStage.ocularAndJaw:
        _stage5OcularJawSamples.add(sample);
        final avgEye = (sample.leftEyeOpen + sample.rightEyeOpen) * 0.5;
        if (_wasEyesOpenInStage5 && avgEye < 0.38) {
          _facialBlinkCount += 1;
          _wasEyesOpenInStage5 = false;
          if (!_stage5BlinksCompleted && _facialBlinkCount >= 3) {
            _stage5BlinksCompleted = true;
            unawaited(_playGuidedStepConfirmChime());
          }
        } else if (!_wasEyesOpenInStage5 && avgEye > 0.62) {
          _wasEyesOpenInStage5 = true;
        }
        _stage5IsJawArticulating =
            _stage5BlinksCompleted && sample.mouthAperture >= 0.14;
        break;
      default:
        break;
    }
  }

  void _tickFacialStage() {
    if (!mounted) return;

    // Guided sequential state-machine ticks for Stages 2–5
    if (_facialStage == _FacialStage.multiAngle3dSweep) {
      if (!_stage2AllLockedFlash) {
        if (_stage2IsHittingPose) {
          _stage2HoldMs += 120;
          if (_stage2HoldMs >= _kGuidedPoseHoldTargetMs) {
            _stage2StepsCompleted[_stage2StepIndex] = true;
            _stage2HoldMs = 0;
            _stage2IsHittingPose = false;
            unawaited(_playGuidedStepConfirmChime());
            if (_stage2StepIndex < 3) {
              _stage2StepIndex += 1;
            } else {
              _stage2AllLockedFlash = true;
              _scheduleGuidedAutoAdvance(const Duration(milliseconds: 600));
            }
          }
        } else {
          _stage2HoldMs = math.max(0, _stage2HoldMs - 60);
          _facialStageElapsedMs += 120;
        }
      }
    } else if (_facialStage == _FacialStage.duchenneVsSmirk) {
      if (!_stage3AllLockedFlash) {
        if (_stage3IsHittingPose) {
          _stage3HoldMs += 120;
          if (_stage3HoldMs >= _kGuidedPoseHoldTargetMs) {
            _stage3StepsCompleted[_stage3StepIndex] = true;
            _stage3HoldMs = 0;
            _stage3IsHittingPose = false;
            unawaited(_playGuidedStepConfirmChime());
            if (_stage3StepIndex == 0) {
              _stage3StepIndex = 1;
            } else {
              _stage3AllLockedFlash = true;
              _scheduleGuidedAutoAdvance(const Duration(milliseconds: 550));
            }
          }
        } else {
          _stage3HoldMs = math.max(0, _stage3HoldMs - 50);
          _facialStageElapsedMs += 120;
        }
      }
    } else if (_facialStage == _FacialStage.upperFaceDynamics) {
      if (!_stage4AllLockedFlash) {
        _stage4CueElapsedMs += 120;
        if (_stage4IsHittingPose) {
          _stage4HoldMs += 120;
        } else {
          _stage4HoldMs = math.max(0, _stage4HoldMs - 40);
        }
        final bool cueDone = _stage4HoldMs >= _kGuidedPoseHoldTargetMs ||
            _stage4CueElapsedMs >= 4600;
        if (cueDone) {
          _stage4StepsCompleted[_stage4StepIndex] = true;
          _stage4HoldMs = 0;
          _stage4CueElapsedMs = 0;
          _stage4IsHittingPose = false;
          unawaited(_playGuidedStepConfirmChime());
          if (_stage4StepIndex < 2) {
            _stage4StepIndex += 1;
          } else {
            _stage4AllLockedFlash = true;
            _scheduleGuidedAutoAdvance(const Duration(milliseconds: 550));
          }
        }
        _facialStageElapsedMs += 120;
      }
    } else if (_facialStage == _FacialStage.ocularAndJaw) {
      if (!_stage5AllLockedFlash) {
        if (_stage5BlinksCompleted && !_stage5JawCompleted) {
          if (_stage5IsJawArticulating) {
            _stage5JawHoldMs += 120;
          } else {
            _stage5JawHoldMs = math.max(0, _stage5JawHoldMs - 30);
          }
          if (_stage5JawHoldMs >= _kGuidedPoseHoldTargetMs) {
            _stage5JawCompleted = true;
            _stage5AllLockedFlash = true;
            unawaited(_playGuidedStepConfirmChime());
            _scheduleGuidedAutoAdvance(const Duration(milliseconds: 550));
          }
        }
        if (!_stage5IsJawArticulating) {
          _facialStageElapsedMs += 120;
        }
      }
    } else {
      _facialStageElapsedMs += 120;
    }

    final int targetMs = _targetMsForFacialStage(_facialStage);
    final bool waitingOnAutoFlash = _stage2AllLockedFlash ||
        _stage3AllLockedFlash ||
        _stage4AllLockedFlash ||
        _stage5AllLockedFlash;
    if (!waitingOnAutoFlash && _facialStageElapsedMs >= targetMs) {
      HapticFeedback.selectionClick();
      _advanceFacialStage();
      return;
    }
    setState(() {});
  }

  int _targetMsForFacialStage(_FacialStage stage) {
    switch (stage) {
      case _FacialStage.frontalNeutral:
        return _kFaceStage1Ms;
      case _FacialStage.multiAngle3dSweep:
        return _kFaceStage2Ms;
      case _FacialStage.duchenneVsSmirk:
        return _kFaceStage3Ms;
      case _FacialStage.upperFaceDynamics:
        return _kFaceStage4Ms;
      case _FacialStage.ocularAndJaw:
        return _kFaceStage5Ms;
      default:
        return 1000;
    }
  }

  void _advanceFacialStage() {
    _guidedAutoAdvanceTimer?.cancel();
    _guidedAutoAdvanceTimer = null;
    _facialStageElapsedMs = 0;
    if (!mounted) return;
    switch (_facialStage) {
      case _FacialStage.frontalNeutral:
        _resetGuidedStageTrackers();
        setState(() => _facialStage = _FacialStage.multiAngle3dSweep);
        break;
      case _FacialStage.multiAngle3dSweep:
        _stage2AllLockedFlash = false;
        setState(() => _facialStage = _FacialStage.duchenneVsSmirk);
        break;
      case _FacialStage.duchenneVsSmirk:
        _stage3AllLockedFlash = false;
        setState(() => _facialStage = _FacialStage.upperFaceDynamics);
        break;
      case _FacialStage.upperFaceDynamics:
        _stage4AllLockedFlash = false;
        setState(() => _facialStage = _FacialStage.ocularAndJaw);
        break;
      case _FacialStage.ocularAndJaw:
        _stage5AllLockedFlash = false;
        unawaited(_finalizeFacialSession());
        break;
      default:
        break;
    }
  }

  BiometricMetricStats _statsOf(List<double> values, double fallbackMean, double fallbackVar) {
    if (values.isEmpty) {
      return BiometricMetricStats(
        mean: fallbackMean,
        variance: fallbackVar,
        sampleCount: 1,
      );
    }
    final sorted = List<double>.from(values)..sort();
    final trim = (sorted.length * 0.10).floor();
    final start = trim.clamp(0, math.max(0, sorted.length - 1)).toInt();
    final end = (sorted.length - trim).clamp(start + 1, sorted.length).toInt();
    final slice = sorted.sublist(start, end);
    final mean = slice.reduce((a, b) => a + b) / slice.length;
    double sq = 0.0;
    for (final v in slice) {
      final d = v - mean;
      sq += d * d;
    }
    final variance = math.max(1e-5, sq / slice.length);
    return BiometricMetricStats(
      mean: mean,
      variance: variance,
      sampleCount: slice.length,
    );
  }

  Future<void> _finalizeFacialSession() async {
    _facialTickTimer?.cancel();
    _facialTickTimer = null;
    _facialEngine.stopCalibration();
    setState(() => _facialStage = _FacialStage.locking);
    await _teardownCamera();

    final frontal = _stage1FrontalSamples;
    if (_facialTotalValidFrames < 8 || frontal.length < 4) {
      if (!mounted) return;
      setState(() {
        _facialStage = _FacialStage.idle;
        _runningFullSuite = false;
        _facialError =
            'Too few verified face frames captured ($_facialTotalValidFrames total, ${frontal.length} frontal). Ensure good lighting and retry.';
      });
      return;
    }

    final smileStats = _statsOf(frontal.map((s) => s.smileProb).toList(), 0.08, 0.0025);
    final leftEyeStats = _statsOf(frontal.map((s) => s.leftEyeOpen).toList(), 0.90, 0.0025);
    final rightEyeStats = _statsOf(frontal.map((s) => s.rightEyeOpen).toList(), 0.90, 0.0025);
    final browStats = _statsOf(frontal.map((s) => s.browGapRatio).toList(), 0.32, 0.0016);
    final mouthStats = _statsOf(frontal.map((s) => s.mouthAperture).toList(), 0.04, 0.0010);
    final eyeAsymStats = _statsOf(
      frontal.map((s) => (s.leftEyeOpen - s.rightEyeOpen).abs()).toList(),
      0.02,
      0.0009,
    );
    final scaleStats = _statsOf(frontal.map((s) => s.faceScaleRatio).toList(), 0.36, 0.0036);
    final pitchStats = _statsOf(frontal.map((s) => s.headPitch).toList(), 0.0, 4.0);
    final yawStats = _statsOf(frontal.map((s) => s.headYaw).toList(), 0.0, 4.0);
    final rollStats = _statsOf(frontal.map((s) => s.headRoll).toList(), 0.0, 4.0);

    FacialProfileAnchor buildProfile(List<FacialCueSample> list, double defYaw) {
      if (list.isEmpty) {
        return FacialProfileAnchor(
          yawMean: defYaw,
          browGapAtAngle: browStats.mean,
          eyeOpenVisible: (leftEyeStats.mean + rightEyeStats.mean) * 0.5,
          cheekContourRatio: 0.44,
          jawProfileWidthRatio: 0.38,
          smileAtAngle: smileStats.mean,
          sampleCount: 0,
        );
      }
      final n = list.length;
      return FacialProfileAnchor(
        yawMean: list.fold<double>(0.0, (a, b) => a + b.headYaw) / n,
        browGapAtAngle: list.fold<double>(0.0, (a, b) => a + b.browGapRatio) / n,
        eyeOpenVisible: list.fold<double>(
              0.0,
              (a, b) => a + math.max(b.leftEyeOpen, b.rightEyeOpen),
            ) /
            n,
        cheekContourRatio:
            list.fold<double>(0.0, (a, b) => a + b.faceScaleRatio) / n,
        jawProfileWidthRatio:
            list.fold<double>(0.0, (a, b) => a + b.faceWidthRatio) / n,
        smileAtAngle: list.fold<double>(0.0, (a, b) => a + b.smileProb) / n,
        sampleCount: n,
      );
    }

    FacialPitchAnchor buildPitch(List<FacialCueSample> list, double defPitch) {
      if (list.isEmpty) {
        return FacialPitchAnchor(
          pitchMean: defPitch,
          browGapAtPitch: browStats.mean,
          eyeOpenAtPitch: (leftEyeStats.mean + rightEyeStats.mean) * 0.5,
          sampleCount: 0,
        );
      }
      final n = list.length;
      return FacialPitchAnchor(
        pitchMean: list.fold<double>(0.0, (a, b) => a + b.headPitch) / n,
        browGapAtPitch: list.fold<double>(0.0, (a, b) => a + b.browGapRatio) / n,
        eyeOpenAtPitch: list.fold<double>(
              0.0,
              (a, b) => a + ((b.leftEyeOpen + b.rightEyeOpen) * 0.5),
            ) /
            n,
        sampleCount: n,
      );
    }

    final leftAnchor = buildProfile(_stage2LeftSamples, -32.0);
    final rightAnchor = buildProfile(_stage2RightSamples, 32.0);
    final upAnchor = buildPitch(_stage2UpSamples, 18.0);
    final downAnchor = buildPitch(_stage2DownSamples, -18.0);

    final double baseEyeAvg = (leftEyeStats.mean + rightEyeStats.mean) * 0.5;
    final double yawBrowSlope =
        (((leftAnchor.browGapAtAngle - browStats.mean) +
                    (rightAnchor.browGapAtAngle - browStats.mean)) *
                0.5) /
            32.0;
    final double yawEyeSlope =
        (((leftAnchor.eyeOpenVisible - baseEyeAvg) +
                    (rightAnchor.eyeOpenVisible - baseEyeAvg)) *
                0.5) /
            32.0;
    final double pitchBrowSlope =
        (upAnchor.browGapAtPitch - downAnchor.browGapAtPitch) / 36.0;
    final double pitchEyeSlope =
        (upAnchor.eyeOpenAtPitch - downAnchor.eyeOpenAtPitch) / 36.0;

    final double duchennePeak = _stage3DuchenneSamples.isEmpty
        ? math.min(0.96, smileStats.mean + 0.65)
        : _stage3DuchenneSamples.fold<double>(
            smileStats.mean,
            (a, b) => math.max(a, b.smileProb),
          );
    final double duchenneMinEye = _stage3DuchenneSamples.isEmpty
        ? math.max(0.45, baseEyeAvg - 0.16)
        : _stage3DuchenneSamples.fold<double>(
            baseEyeAvg,
            (a, b) => math.min(a, (b.leftEyeOpen + b.rightEyeOpen) * 0.5),
          );
    final double forcedSmirk = _stage3SmirkSamples.isEmpty
        ? math.min(0.75, smileStats.mean + 0.35)
        : _stage3SmirkSamples.fold<double>(
            smileStats.mean,
            (a, b) => math.max(a, b.smileProb),
          );
    final double smirkMinEye = _stage3SmirkSamples.isEmpty
        ? math.max(0.55, baseEyeAvg - 0.04)
        : _stage3SmirkSamples.fold<double>(
            baseEyeAvg,
            (a, b) => math.min(a, (b.leftEyeOpen + b.rightEyeOpen) * 0.5),
          );

    final double angerBrowMin = _stage4UpperFaceSamples.isEmpty
        ? math.max(0.14, browStats.mean - 0.10)
        : _stage4UpperFaceSamples.fold<double>(
            browStats.mean,
            (a, b) => math.min(a, b.browGapRatio),
          );
    final double shockBrowMax = _stage4UpperFaceSamples.isEmpty
        ? math.min(0.58, browStats.mean + 0.12)
        : _stage4UpperFaceSamples.fold<double>(
            browStats.mean,
            (a, b) => math.max(a, b.browGapRatio),
          );
    final double maxJaw = _stage5OcularJawSamples.isEmpty
        ? math.max(0.28, mouthStats.mean + 0.24)
        : _stage5OcularJawSamples.fold<double>(
            mouthStats.mean,
            (a, b) => math.max(a, b.mouthAperture),
          );
    final double restingBpm =
        ((_facialBlinkCount / (_kFaceStage5Ms / 60000.0)).clamp(6.0, 40.0))
            .toDouble();

    final int angleBucketsHit = (_stage2LeftSamples.isNotEmpty ? 1 : 0) +
        (_stage2RightSamples.isNotEmpty ? 1 : 0) +
        (_stage2UpSamples.isNotEmpty ? 1 : 0) +
        (_stage2DownSamples.isNotEmpty ? 1 : 0);
    final double qualitySnr = (0.52 +
            (math.min(1.0, _facialTotalValidFrames / 160.0) * 0.28) +
            ((angleBucketsHit / 4.0) * 0.20))
        .clamp(0.35, 0.99)
        .toDouble();

    final durationSec = math.max(
      10.0,
      (DateTime.now().millisecondsSinceEpoch - _facialSessionStartMs) / 1000.0,
    );

    final session = FacialCalibrationSession(
      sessionId: 'face_${DateTime.now().millisecondsSinceEpoch}',
      capturedAt: DateTime.now().toUtc(),
      durationSeconds: durationSec,
      qualitySnrScore: qualitySnr,
      totalValidFrames: _facialTotalValidFrames,
      smileProb: smileStats,
      leftEyeOpen: leftEyeStats,
      rightEyeOpen: rightEyeStats,
      browGapNorm: browStats,
      mouthApertureNorm: mouthStats,
      eyeAsymmetry: eyeAsymStats,
      faceScaleRatio: scaleStats,
      headPitch: pitchStats,
      headYaw: yawStats,
      headRoll: rollStats,
      leftProfileAnchor: leftAnchor,
      rightProfileAnchor: rightAnchor,
      pitchUpAnchor: upAnchor,
      pitchDownAnchor: downAnchor,
      yawBrowCorrectionSlope: yawBrowSlope,
      yawEyeCorrectionSlope: yawEyeSlope,
      pitchBrowCorrectionSlope: pitchBrowSlope,
      pitchEyeCorrectionSlope: pitchEyeSlope,
      duchennePeakSmile: duchennePeak,
      duchenneEyeSquintDelta: duchenneMinEye - baseEyeAvg,
      forcedSmirkSmile: forcedSmirk,
      forcedSmirkEyeSquintDelta: smirkMinEye - baseEyeAvg,
      personalStoneFacedThreshold:
          (smileStats.mean + ((duchennePeak - smileStats.mean) * 0.52))
              .clamp(0.45, 0.90)
              .toDouble(),
      angerBrowFurrowMin: angerBrowMin,
      shockBrowLiftMax: shockBrowMax,
      griefInnerBrowDelta: math.max(0.03, (shockBrowMax - browStats.mean) * 0.55),
      restingBlinksPerMin: restingBpm,
      eyeLineToleranceYawDeg: 16.0,
      maxMouthApertureNorm: maxJaw,
    );

    final updated = await CalibrationPersistenceService.instance
        .saveFacialCalibrationSlot(
      session: session,
      replaceSlotPosition: _targetFacialSlotIndex,
      profileId: widget.resolvedOwnerKey,
      ownerKey: widget.resolvedOwnerKey,
      isGuest: widget.resolvedIsGuest,
    );

    unawaited(SoundstageAudioController.instance.playCalibrationFaceLocked());
    if (!mounted) return;
    setState(() {
      _facialProfile = updated;
      _facialStage = _FacialStage.complete;
    });

    if (_runningFullSuite) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      _tabController.animateTo(1);
      unawaited(_startVocalRecording(replaceSlotPosition: null));
    }
  }

  // ===========================================================================
  // 6-STAGE FORENSIC VOCAL BIOMETRIC RECORDING PIPELINE (PCM16 DSP)
  // ===========================================================================
  Future<void> _startVocalRecording({int? replaceSlotPosition}) async {
    await _stopAllCaptureHardware();
    _targetVocalSlotIndex = replaceSlotPosition;
    _vStage1Silence = null;
    _vStage2Truth = null;
    _vStage3Whisper = null;
    _vStage4Peak = null;
    _vStage5Bluff = null;
    _vStage6Pivot = null;

    if (!mounted) return;
    setState(() {
      _vocalError = null;
      _vocalStage = _VocalStage.roomSilence;
      _vocalStageElapsedMs = 0;
    });

    if (!kIsWeb) {
      PermissionStatus status = await Permission.microphone.status;
      if (!status.isGranted) {
        status = await Permission.microphone.request();
      }
      if (!status.isGranted) {
        if (!mounted) return;
        setState(() {
          _vocalStage = _VocalStage.idle;
          _runningFullSuite = false;
          _vocalError =
              'Microphone permission is required for Forensic Vocal calibration.';
        });
        return;
      }
    }

    final ok = await _vocalEngine.startStreaming(
      captureWavBufferForGemini: false,
      resetFrames: true,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _vocalStage = _VocalStage.idle;
        _runningFullSuite = false;
        _vocalError = _vocalEngine.lastError ??
            'Could not open live PCM16 microphone stream.';
      });
      return;
    }

    _vocalSessionStartMs = DateTime.now().millisecondsSinceEpoch;
    _vocalTickTimer?.cancel();
    _vocalTickTimer = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _tickVocalStage(),
    );
  }

  void _tickVocalStage() {
    if (!mounted) return;
    _vocalStageElapsedMs += 120;

    if (_vocalStage == _VocalStage.roomSilence &&
        _vocalStageElapsedMs >= 4200 &&
        !_vocalEngine.hasLiveAudioInput) {
      unawaited(_abortVocalNoAudio());
      return;
    }

    final targetMs = _targetMsForVocalStage(_vocalStage);
    if (_vocalStageElapsedMs >= targetMs) {
      HapticFeedback.selectionClick();
      _advanceVocalStage();
      return;
    }
    setState(() {});
  }

  Future<void> _abortVocalNoAudio() async {
    _vocalTickTimer?.cancel();
    _vocalTickTimer = null;
    await _vocalEngine.stopStreaming();
    if (!mounted) return;
    setState(() {
      _vocalStage = _VocalStage.idle;
      _runningFullSuite = false;
      _vocalError = _vocalEngine.lastError ??
          'No live PCM16 microphone signal received across all Android AudioSources. Close competing recording apps and tap Retry.';
    });
  }

  int _targetMsForVocalStage(_VocalStage stage) {
    switch (stage) {
      case _VocalStage.roomSilence:
        return _kVoiceStage1Ms;
      case _VocalStage.conversationalTruth:
        return _kVoiceStage2Ms;
      case _VocalStage.intimateWhisper:
        return _kVoiceStage3Ms;
      case _VocalStage.peakProjection:
        return _kVoiceStage4Ms;
      case _VocalStage.pokerFaceBluff:
        return _kVoiceStage5Ms;
      case _VocalStage.emotionalPivot:
        return _kVoiceStage6Ms;
      default:
        return 1000;
    }
  }

  void _advanceVocalStage() {
    final double? knownFloor = _vStage1Silence?.noiseFloorDbfs;
    switch (_vocalStage) {
      case _VocalStage.roomSilence:
        _vStage1Silence = _vocalEngine.buildSummary();
        _vocalEngine.clearCapturedFramesForNewStage();
        setState(() {
          _vocalStageElapsedMs = 0;
          _vocalStage = _VocalStage.conversationalTruth;
        });
        break;
      case _VocalStage.conversationalTruth:
        _vStage2Truth =
            _vocalEngine.buildSummary(knownNoiseFloorDbfs: knownFloor);
        _vocalEngine.clearCapturedFramesForNewStage();
        setState(() {
          _vocalStageElapsedMs = 0;
          _vocalStage = _VocalStage.intimateWhisper;
        });
        break;
      case _VocalStage.intimateWhisper:
        _vStage3Whisper =
            _vocalEngine.buildSummary(knownNoiseFloorDbfs: knownFloor);
        _vocalEngine.clearCapturedFramesForNewStage();
        setState(() {
          _vocalStageElapsedMs = 0;
          _vocalStage = _VocalStage.peakProjection;
        });
        break;
      case _VocalStage.peakProjection:
        _vStage4Peak =
            _vocalEngine.buildSummary(knownNoiseFloorDbfs: knownFloor);
        _vocalEngine.clearCapturedFramesForNewStage();
        setState(() {
          _vocalStageElapsedMs = 0;
          _vocalStage = _VocalStage.pokerFaceBluff;
        });
        break;
      case _VocalStage.pokerFaceBluff:
        _vStage5Bluff =
            _vocalEngine.buildSummary(knownNoiseFloorDbfs: knownFloor);
        _vocalEngine.clearCapturedFramesForNewStage();
        setState(() {
          _vocalStageElapsedMs = 0;
          _vocalStage = _VocalStage.emotionalPivot;
        });
        break;
      case _VocalStage.emotionalPivot:
        _vStage6Pivot =
            _vocalEngine.buildSummary(knownNoiseFloorDbfs: knownFloor);
        unawaited(_finalizeVocalSession());
        break;
      default:
        break;
    }
  }

  Future<void> _finalizeVocalSession() async {
    _vocalTickTimer?.cancel();
    _vocalTickTimer = null;
    setState(() => _vocalStage = _VocalStage.locking);
    await _vocalEngine.stopStreaming();

    final s1 = _vStage1Silence ?? ForensicVocalSummary.empty();
    final s2 = _vStage2Truth ?? ForensicVocalSummary.empty();
    final s3 = _vStage3Whisper ?? ForensicVocalSummary.empty();
    final s4 = _vStage4Peak ?? ForensicVocalSummary.empty();
    final s5 = _vStage5Bluff ?? ForensicVocalSummary.empty();
    final s6 = _vStage6Pivot ?? ForensicVocalSummary.empty();

    final int totalVoiced = s2.voicedFrameCount +
        s3.voicedFrameCount +
        s4.voicedFrameCount +
        s5.voicedFrameCount +
        s6.voicedFrameCount;

    if (totalVoiced < 12) {
      if (!mounted) return;
      setState(() {
        _vocalStage = _VocalStage.idle;
        _runningFullSuite = false;
        _vocalError =
            'Insufficient voiced audio frames ($totalVoiced/12 required). Speak clearly toward your microphone and retry.';
      });
      return;
    }

    final double floorDb = s1.avgDbfs.clamp(-70.0, -26.0).toDouble();
    final double truthF0 = s2.f0MeanHz > 65.0
        ? s2.f0MeanHz
        : (s4.f0MeanHz > 65.0 ? s4.f0MeanHz * 0.85 : 155.0);
    final double bluffF0 = s5.f0MeanHz > 65.0 ? s5.f0MeanHz : truthF0;
    final double bluffF0St =
        12.0 * (math.log(bluffF0 / math.max(65.0, truthF0)) / math.ln2);
    final double peakDb = math.max(s4.peakDbfs, s2.peakDbfs);
    final double whisperDb =
        s3.avgDbfs > floorDb ? s3.avgDbfs : (floorDb + 6.0);
    final double personalRange =
        math.max(6.0, peakDb - whisperDb).clamp(6.0, 52.0).toDouble();
    final double snrDb =
        math.max(4.0, peakDb - floorDb).clamp(4.0, 58.0).toDouble();
    final double qualitySnr =
        (0.45 + (math.min(1.0, snrDb / 38.0) * 0.35) + (math.min(1.0, totalVoiced / 450.0) * 0.20))
            .clamp(0.35, 0.99)
            .toDouble();

    final durationSec = math.max(
      15.0,
      (DateTime.now().millisecondsSinceEpoch - _vocalSessionStartMs) / 1000.0,
    );

    final session = VocalCalibrationSession(
      sessionId: 'vocal_${DateTime.now().millisecondsSinceEpoch}',
      capturedAt: DateTime.now().toUtc(),
      durationSeconds: durationSec,
      audioSnrDb: snrDb,
      qualitySnrScore: qualitySnr,
      voicedFrameCount: totalVoiced,
      noiseFloorDbfs: floorDb,
      f0MeanHz: truthF0,
      f0StdHz: math.max(6.0, s2.f0StdHz),
      jitterLocalPct: s2.jitterLocalPct > 0 ? s2.jitterLocalPct : 0.75,
      shimmerLocalPct: s2.shimmerLocalPct > 0 ? s2.shimmerLocalPct : 3.4,
      hnrMeanDb: s2.hnrMeanDb > 0 ? s2.hnrMeanDb : 14.8,
      spectralCentroidHz:
          s2.spectralCentroidHz > 100 ? s2.spectralCentroidHz : 1180.0,
      spectralSlopeDb: s2.spectralSlopeDb != 0 ? s2.spectralSlopeDb : -9.5,
      conversationalDbfs: s2.avgDbfs.clamp(-46.0, -6.0).toDouble(),
      speechRateSyllablesPerSec: s2.speechRateSyllablesPerSec > 0.8
          ? s2.speechRateSyllablesPerSec
          : 3.6,
      pauseRatio: s2.pauseRatio.clamp(0.05, 0.75).toDouble(),
      whisperDbfs: whisperDb.clamp(-62.0, -14.0).toDouble(),
      whisperHnrDb: s3.hnrMeanDb > 0 ? s3.hnrMeanDb : 8.5,
      whisperSnrMarginDb: math.max(2.0, whisperDb - floorDb),
      peakProjectionDbfs: peakDb.clamp(-28.0, -0.5).toDouble(),
      peakF0Hz: math.max(truthF0 + 18.0, s4.peakF0Hz),
      personalDynamicRangeDb: personalRange,
      peakSpectralCentroidHz:
          math.max(s2.spectralCentroidHz, s4.peakSpectralCentroidHz),
      bluffF0ShiftSemitones: bluffF0St.clamp(-8.0, 8.0).toDouble(),
      bluffJitterDeltaPct: (s5.jitterLocalPct - s2.jitterLocalPct),
      bluffShimmerDeltaPct: (s5.shimmerLocalPct - s2.shimmerLocalPct),
      bluffHnrDeltaDb: (s5.hnrMeanDb - s2.hnrMeanDb),
      bluffPauseLatencyShiftMs:
          ((s5.pauseRatio - s2.pauseRatio) * 1200.0).clamp(-400.0, 900.0).toDouble(),
      pivotReactionLatencyMs: 380.0,
      pitchAgilitySemitonesPerSec:
          math.max(s6.pitchAgilitySemitonesPerSec, s4.pitchAgilitySemitonesPerSec),
      metricVariances: <String, double>{
        'f0MeanHz': math.max(16.0, s2.f0StdHz * s2.f0StdHz),
        'noiseFloorDbfs': 4.5,
        'conversationalDbfs': 6.0,
      },
    );

    final updated = await CalibrationPersistenceService.instance
        .saveVocalCalibrationSlot(
      session: session,
      replaceSlotPosition: _targetVocalSlotIndex,
      profileId: widget.resolvedOwnerKey,
      ownerKey: widget.resolvedOwnerKey,
      isGuest: widget.resolvedIsGuest,
    );

    unawaited(SoundstageAudioController.instance.playCalibrationVoiceLocked());
    if (!mounted) return;
    setState(() {
      _vocalProfile = updated;
      _vocalStage = _VocalStage.complete;
      _runningFullSuite = false;
    });
  }

  // ===========================================================================
  // UI BUILD
  // ===========================================================================
  @override
  Widget build(BuildContext context) {
    final bool isBusy = _facialStage != _FacialStage.idle &&
            _facialStage != _FacialStage.complete ||
        _vocalStage != _VocalStage.idle && _vocalStage != _VocalStage.complete;

    final double hairline = crispPhysicalHairlineWidth(context);
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.94,
        ),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF07090E),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(
            top: BorderSide(
              color: const Color(0xFFFFD700),
              width: math.max(1.4, hairline * 2.0),
            ),
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(
              child: CrispCinemaBackdrop(
                palette: CrispCinemaPalette.soundstageCyan,
                intensity: 0.65,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF334155),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0x26FFD700),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFFD700)),
                    ),
                    child: const Icon(
                      Icons.biotech_rounded,
                      color: Color(0xFFFFD700),
                      size: 20,
                    ),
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
                            '3D FACIAL & FORENSIC VOCAL STUDIO',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 22,
                              letterSpacing: 1.3,
                              color: const Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                        const Text(
                          '3-Slot Mathematical Super-Template Fusion · 100% On-Device DSP',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      unawaited(_stopAllCaptureHardware());
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  ),
                ],
              ),
            ),
            // Primary Full 3-Minute Suite CTA — locked dark obsidian ink in BOTH
            // enabled and disabled states so the gold bar NEVER renders blank yellow.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF07090E),
                  disabledBackgroundColor: const Color(0xFFD4AF37),
                  disabledForegroundColor: const Color(0xFF07090E),
                  iconColor: const Color(0xFF07090E),
                  disabledIconColor: const Color(0xFF07090E),
                  padding: const EdgeInsets.symmetric(
                    vertical: 13,
                    horizontal: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: isBusy ? null : _startFullThreeMinuteSuite,
                icon: Icon(
                  isBusy
                      ? Icons.hourglass_top_rounded
                      : Icons.auto_awesome_rounded,
                  size: 18,
                  color: const Color(0xFF07090E),
                ),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    isBusy
                        ? 'CALIBRATION IN PROGRESS…'
                        : ((_facialProfile?.slotCount ?? 0) > 0 &&
                                (_vocalProfile?.slotCount ?? 0) > 0)
                            ? '3D FACE + VOICE CALIBRATED ✓ · RE-RUN FULL SUITE'
                            : 'RUN FULL 3-MINUTE STUDIO CALIBRATION (3D FACE + VOICE)',
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF07090E),
                    ),
                  ),
                ),
              ),
            ),
            // Modular Tab Bar — FittedBox prevents right-edge clipping on 390–412px phones
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFFFFD700),
              labelColor: const Color(0xFFFFD700),
              unselectedLabelColor: const Color(0xFF94A3B8),
              labelPadding: const EdgeInsets.symmetric(horizontal: 8),
              labelStyle: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
              tabs: [
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '3D FACE (${_facialProfile?.slotCount ?? 0}/3)',
                      maxLines: 1,
                    ),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'FORENSIC VOICE (${_vocalProfile?.slotCount ?? 0}/3)',
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
            Expanded(
              child: _loadingProfiles
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFFFD700),
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildFacialTab(),
                        _buildVocalTab(),
                      ],
                    ),
            ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFacialTab() {
    final profile = _facialProfile;
    final fused = profile?.fusedTemplate;
    final bool isActive = _facialStage != _FacialStage.idle &&
        _facialStage != _FacialStage.complete;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isActive) ...[
            _buildSlotManagerCard(
              title: '3D FACIAL BIOMETRIC REEL SLOTS',
              slotCount: profile?.slotCount ?? 0,
              confidencePct: fused?.confidenceScorePct,
              dates: profile?.sessions.map((s) => s.formattedDate).toList() ??
                  const <String>[],
              accentColor: const Color(0xFFFFD700),
              isBusy: isActive,
              onRecordSlot: (int? replaceIdx) =>
                  _startFacialRecording(replaceSlotPosition: replaceIdx),
              onDeleteSlot: (int idx) async {
                final next = await CalibrationPersistenceService.instance
                    .deleteFacialCalibrationSlot(
                  slotPosition: idx,
                  profileId: widget.resolvedOwnerKey,
                  ownerKey: widget.resolvedOwnerKey,
                  isGuest: widget.resolvedIsGuest,
                );
                if (mounted) setState(() => _facialProfile = next);
              },
            ),
            const SizedBox(height: 12),
          ],
          if (_facialError != null) _buildErrorBanner(_facialError!),
          if (isActive)
            _buildActiveFacialStageCard()
          else if (_facialStage == _FacialStage.complete && fused != null)
            _buildFacialFusionCompleteCard(fused)
          else
            _buildFacialIdleOverviewCard(fused),
        ],
      ),
    );
  }

  ({String banner, Color accent, bool locked}) _activeGuidedBannerForStage() {
    switch (_facialStage) {
      case _FacialStage.multiAngle3dSweep:
        if (_stage2AllLockedFlash) {
          return (
            banner: '✓ 3D ANGLES LOCKED!',
            accent: const Color(0xFF10B981),
            locked: true,
          );
        }
        return switch (_stage2StepIndex) {
          0 => (
              banner: '⬅️ LOOK LEFT & HOLD',
              accent: const Color(0xFFFFD700),
              locked: false,
            ),
          1 => (
              banner: '➡️ LOOK RIGHT & HOLD',
              accent: const Color(0xFFFFD700),
              locked: false,
            ),
          2 => (
              banner: '⬆️ TILT UP & HOLD',
              accent: const Color(0xFF0CB6D4),
              locked: false,
            ),
          _ => (
              banner: '⬇️ TILT DOWN & HOLD',
              accent: const Color(0xFF0CB6D4),
              locked: false,
            ),
        };
      case _FacialStage.duchenneVsSmirk:
        if (_stage3AllLockedFlash) {
          return (
            banner: '✓ SMILE & SMIRK LOCKED!',
            accent: const Color(0xFF10B981),
            locked: true,
          );
        }
        return _stage3StepIndex == 0
            ? (
                banner: '😄 BIG LAUGHING SMILE & HOLD',
                accent: const Color(0xFFFFD700),
                locked: false,
              )
            : (
                banner: '😏 COOL POKER SMIRK & HOLD',
                accent: const Color(0xFF0CB6D4),
                locked: false,
              );
      case _FacialStage.upperFaceDynamics:
        if (_stage4AllLockedFlash) {
          return (
            banner: '✓ UPPER-FACE RANGE LOCKED!',
            accent: const Color(0xFF10B981),
            locked: true,
          );
        }
        return switch (_stage4StepIndex) {
          0 => (
              banner: '😠 FURROW BROWS · INTENSE MENACE',
              accent: const Color(0xFFE11342),
              locked: false,
            ),
          1 => (
              banner: '😲 LIFT BROWS · WIDE-EYED SHOCK',
              accent: const Color(0xFFFFD700),
              locked: false,
            ),
          _ => (
              banner: '🥺 SOFTEN GAZE · SOFT GRIEF',
              accent: const Color(0xFF0CB6D4),
              locked: false,
            ),
        };
      case _FacialStage.ocularAndJaw:
        if (_stage5AllLockedFlash) {
          return (
            banner: '✓ BLINK & JAW KINETICS LOCKED!',
            accent: const Color(0xFF10B981),
            locked: true,
          );
        }
        return !_stage5BlinksCompleted
            ? (
                banner:
                    '👁️ BLINK NATURALLY (${_facialBlinkCount.clamp(0, 3).toInt()}/3)',
                accent: const Color(0xFFFFD700),
                locked: false,
              )
            : (
                banner: '🗣️ MOUTH WIDE: "AH · OH · EE"',
                accent: const Color(0xFF0CB6D4),
                locked: false,
              );
      default:
        return (
          banner: 'LOOK NATURALLY INTO THE LENS',
          accent: const Color(0xFFFFD700),
          locked: false,
        );
    }
  }

  Widget _buildGuidedStepPill({
    required String label,
    required bool completed,
    required bool isActive,
    double holdProgress = 0.0,
  }) {
    final double clampedProgress = holdProgress.clamp(0.0, 1.0).toDouble();
    final Color borderColor = completed
        ? const Color(0xFF10B981)
        : (isActive ? const Color(0xFFFFD700) : const Color(0xFF334155));
    final Color textColor = completed
        ? const Color(0xFF34D399)
        : (isActive ? const Color(0xFFFFD700) : const Color(0xFF94A3B8));

    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        decoration: BoxDecoration(
          color: completed
              ? const Color(0x2B10B981)
              : (isActive ? const Color(0x22FFD700) : const Color(0xFF07090E)),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: borderColor,
            width: isActive || completed ? 1.4 : 1.0,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isActive && !completed && clampedProgress > 0.01)
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: clampedProgress,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.34),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  completed ? '$label ✓' : label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: textColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFacialStageCard() {
    final cam = _cameraController;
    final bool camReady = cam != null && cam.value.isInitialized;
    final live = _facialEngine.latestFrameSampleNotifier.value;
    final int targetMs = _targetMsForFacialStage(_facialStage);
    final double progress =
        (_facialStageElapsedMs / math.max(1, targetMs)).clamp(0.0, 1.0).toDouble();
    final double remSec =
        ((targetMs - _facialStageElapsedMs) / 1000.0).clamp(0.0, 60.0).toDouble();
    final double hairline = crispPhysicalHairlineWidth(context);

    final ({String title, String script, String badge}) stageCopy =
        _copyForFacialStage(_facialStage);
    final guidedBanner = _activeGuidedBannerForStage();
    final double stage2HoldPct =
        (_stage2HoldMs / _kGuidedPoseHoldTargetMs).clamp(0.0, 1.0).toDouble();
    final double stage3HoldPct =
        (_stage3HoldMs / _kGuidedPoseHoldTargetMs).clamp(0.0, 1.0).toDouble();
    final double stage4HoldPct = math
        .max(
          _stage4HoldMs / _kGuidedPoseHoldTargetMs,
          _stage4CueElapsedMs / 4600.0,
        )
        .clamp(0.0, 1.0)
        .toDouble();
    final double stage5JawPct =
        (_stage5JawHoldMs / _kGuidedPoseHoldTargetMs).clamp(0.0, 1.0).toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double ringSize =
            (constraints.maxWidth * 0.50).clamp(162.0, 206.0).toDouble();
        final double previewSize = (ringSize - 24.0).clamp(138.0, 182.0).toDouble();

        return Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            color: kCrispObsidianSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xCCFFD700),
              width: math.max(1.2, hairline * 1.8),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        stageCopy.title,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFD700),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF07090E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFF0CB6D4),
                        width: hairline,
                      ),
                    ),
                    child: Text(
                      '${remSec.toStringAsFixed(1)}s',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Large, unmistakable active instruction banner
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: guidedBanner.locked
                      ? const Color(0x3310B981)
                      : guidedBanner.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: guidedBanner.accent,
                    width: 1.5,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    guidedBanner.banner,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: guidedBanner.locked
                          ? const Color(0xFF34D399)
                          : Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: SizedBox(
                  width: ringSize,
                  height: ringSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _HeadTurn3dHaloPainter(
                            progress: progress,
                            is3dSweepStage:
                                _facialStage == _FacialStage.multiAngle3dSweep,
                            leftLocked: _stage2StepsCompleted[0],
                            rightLocked: _stage2StepsCompleted[1],
                            upLocked: _stage2StepsCompleted[2],
                            downLocked: _stage2StepsCompleted[3],
                            activeDirectionIndex:
                                _facialStage == _FacialStage.multiAngle3dSweep &&
                                        !_stage2AllLockedFlash
                                    ? _stage2StepIndex
                                    : null,
                            activeHoldProgress: stage2HoldPct,
                          ),
                        ),
                      ),
                      ClipOval(
                        child: SizedBox(
                          width: previewSize,
                          height: previewSize,
                          child: camReady
                              ? Builder(
                                  builder: (ctx) {
                                    final rawAspect = cam.value.aspectRatio;
                                    final bool isPortrait =
                                        MediaQuery.of(ctx).orientation ==
                                            Orientation.portrait;
                                    final double normAspect =
                                        (rawAspect.isFinite && rawAspect > 0)
                                            ? (isPortrait && rawAspect > 1.0
                                                ? (1.0 / rawAspect)
                                                : rawAspect)
                                            : (9.0 / 16.0);
                                    return ClipRect(
                                      child: FittedBox(
                                        fit: BoxFit.cover,
                                        child: SizedBox(
                                          width: 1000.0 * normAspect,
                                          height: 1000.0,
                                          child: hw_cam.CameraPreview(cam),
                                        ),
                                      ),
                                    );
                                  },
                                )
                              : Container(
                                  color: const Color(0xFF07090E),
                                  alignment: Alignment.center,
                                  child: _cameraInitializing
                                      ? const CircularProgressIndicator(
                                          color: Color(0xFFFFD700),
                                        )
                                      : const Icon(
                                          Icons.videocam_rounded,
                                          color: Color(0xFF475569),
                                          size: 36,
                                        ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Stage-Specific Guided Sequential Checklist Pills
              if (_facialStage == _FacialStage.multiAngle3dSweep)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    _buildGuidedStepPill(
                      label: '1. LOOK LEFT',
                      completed: _stage2StepsCompleted[0],
                      isActive: !_stage2AllLockedFlash && _stage2StepIndex == 0,
                      holdProgress: _stage2StepIndex == 0 ? stage2HoldPct : 0.0,
                    ),
                    _buildGuidedStepPill(
                      label: '2. LOOK RIGHT',
                      completed: _stage2StepsCompleted[1],
                      isActive: !_stage2AllLockedFlash && _stage2StepIndex == 1,
                      holdProgress: _stage2StepIndex == 1 ? stage2HoldPct : 0.0,
                    ),
                    _buildGuidedStepPill(
                      label: '3. TILT UP',
                      completed: _stage2StepsCompleted[2],
                      isActive: !_stage2AllLockedFlash && _stage2StepIndex == 2,
                      holdProgress: _stage2StepIndex == 2 ? stage2HoldPct : 0.0,
                    ),
                    _buildGuidedStepPill(
                      label: '4. TILT DOWN',
                      completed: _stage2StepsCompleted[3],
                      isActive: !_stage2AllLockedFlash && _stage2StepIndex == 3,
                      holdProgress: _stage2StepIndex == 3 ? stage2HoldPct : 0.0,
                    ),
                  ],
                )
              else if (_facialStage == _FacialStage.duchenneVsSmirk)
                Row(
                  children: [
                    Expanded(
                      child: _buildGuidedStepPill(
                        label: '[1] BIG LAUGHING SMILE',
                        completed: _stage3StepsCompleted[0],
                        isActive:
                            !_stage3AllLockedFlash && _stage3StepIndex == 0,
                        holdProgress:
                            _stage3StepIndex == 0 ? stage3HoldPct : 0.0,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildGuidedStepPill(
                        label: '[2] COOL POKER SMIRK',
                        completed: _stage3StepsCompleted[1],
                        isActive:
                            !_stage3AllLockedFlash && _stage3StepIndex == 1,
                        holdProgress:
                            _stage3StepIndex == 1 ? stage3HoldPct : 0.0,
                      ),
                    ),
                  ],
                )
              else if (_facialStage == _FacialStage.upperFaceDynamics)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    _buildGuidedStepPill(
                      label: '[1] INTENSE MENACE',
                      completed: _stage4StepsCompleted[0],
                      isActive: !_stage4AllLockedFlash && _stage4StepIndex == 0,
                      holdProgress: _stage4StepIndex == 0 ? stage4HoldPct : 0.0,
                    ),
                    _buildGuidedStepPill(
                      label: '[2] WIDE-EYED SHOCK',
                      completed: _stage4StepsCompleted[1],
                      isActive: !_stage4AllLockedFlash && _stage4StepIndex == 1,
                      holdProgress: _stage4StepIndex == 1 ? stage4HoldPct : 0.0,
                    ),
                    _buildGuidedStepPill(
                      label: '[3] SOFT GRIEF',
                      completed: _stage4StepsCompleted[2],
                      isActive: !_stage4AllLockedFlash && _stage4StepIndex == 2,
                      holdProgress: _stage4StepIndex == 2 ? stage4HoldPct : 0.0,
                    ),
                  ],
                )
              else if (_facialStage == _FacialStage.ocularAndJaw)
                Row(
                  children: [
                    Expanded(
                      child: _buildGuidedStepPill(
                        label:
                            'BLINKS (${_facialBlinkCount.clamp(0, 3).toInt()}/3)',
                        completed: _stage5BlinksCompleted,
                        isActive: !_stage5BlinksCompleted,
                        holdProgress:
                            (_facialBlinkCount / 3.0).clamp(0.0, 1.0).toDouble(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildGuidedStepPill(
                        label: 'JAW: AH · OH · EE',
                        completed: _stage5JawCompleted,
                        isActive:
                            _stage5BlinksCompleted && !_stage5JawCompleted,
                        holdProgress: stage5JawPct,
                      ),
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF07090E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF1E293B),
                      width: hairline,
                    ),
                  ),
                  child: Text(
                    stageCopy.script,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.32,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'YAW ${_perceivedFrontCameraYaw(live?.headYaw ?? 0.0).toStringAsFixed(0)}° · PITCH ${(live?.headPitch ?? 0.0).toStringAsFixed(0)}° · SMILE ${((live?.smileProb ?? 0.0) * 100).round()}%',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          color: Color(0xFF0CB6D4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'FRAMES: $_facialTotalValidFrames',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () {
                        unawaited(_stopAllCaptureHardware());
                        setState(() {
                          _facialStage = _FacialStage.idle;
                          _runningFullSuite = false;
                        });
                      },
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('CANCEL'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        backgroundColor: const Color(0xFF0CB6D4),
                        foregroundColor: const Color(0xFF07090E),
                      ),
                      onPressed: _advanceFacialStage,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'NEXT STAGE ▶',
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
            ],
          ),
        );
      },
    );
  }

  ({String title, String script, String badge}) _copyForFacialStage(
    _FacialStage stage,
  ) {
    switch (stage) {
      case _FacialStage.frontalNeutral:
        return (
          title: 'STAGE 1/6 · FRONTAL NEUTRAL BASELINE (15s)',
          script:
              'Look naturally into the lens with a relaxed jaw. Your resting face is locked by relative stability — never falsely rejected.',
          badge: 'NEUTRAL',
        );
      case _FacialStage.multiAngle3dSweep:
        return (
          title: 'STAGE 2/6 · 3D MULTI-ANGLE PROFILE SWEEP (30s)',
          script:
              'Slowly turn ◀ LEFT (-35°), hold 2s -> CENTER -> turn RIGHT (+35°) ▶, hold 2s -> tilt ▲ UP -> tilt ▼ DOWN.',
          badge: '3D HALO',
        );
      case _FacialStage.duchenneVsSmirk:
        return (
          title: 'STAGE 3/6 · GENUINE SMILE VS. POKER SMIRK (15s)',
          script:
              'First 8s: Give your biggest GENUINE LAUGHING SMILE (eyes crinkling). Last 7s: Switch to a cool, polite smirk.',
          badge: 'AU6 / AU12',
        );
      case _FacialStage.upperFaceDynamics:
        return (
          title: 'STAGE 4/6 · UPPER-FACE AFFECTIVE RANGE (15s)',
          script:
              'Cycle slowly: Furrow brows in intense MENACE (5s) -> Lift brows in wide-eyed SHOCK (5s) -> Soft GRIEF gaze (5s).',
          badge: 'BROW RANGE',
        );
      case _FacialStage.ocularAndJaw:
        return (
          title: 'STAGE 5/6 · BLINK KINETICS & FULL JAW ARTICULATION (12s)',
          script:
              'Blink naturally 3 times, then silently mouth wide dramatic syllables ("AH — OH — EE") to map your jaw ceiling.',
          badge: 'KINETICS',
        );
      default:
        return (
          title: 'STAGE 6/6 · FUSING 3D SUPER-TEMPLATE...',
          script:
              'Computing inverse-variance weighted mean & Chan-Golub-LeVeque total variance across all recorded slots...',
          badge: 'FUSION',
        );
    }
  }

  Widget _buildFacialIdleOverviewCard(FusedFacialSuperTemplate? fused) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'WHAT THIS 6-STAGE 3D SCAN CALIBRATES',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
                color: Color(0xFFFFD700),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '• 3D Head-Yaw & Pitch Compensation so side-profile acting never skews your brow or eye scores.\n'
            '• Duchenne AU6+AU12 vs. Forced Smirk signature + personal Stone-Faced laugh threshold.\n'
            '• Upper-face Menace/Shock/Grief ceilings + resting blink rate & jaw aperture range.',
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: Color(0xFFCBD5E1),
            ),
          ),
          if (fused != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _metricPill('SLOTS', '${fused.slotsUsed}/3'),
                _metricPill(
                  'ACCURACY',
                  '${fused.confidenceScorePct.toStringAsFixed(0)}%',
                ),
                _metricPill(
                  'STONE-FACED',
                  '${(fused.personalStoneFacedThreshold * 100).round()}%',
                ),
                _metricPill(
                  'BLINKS/MIN',
                  fused.restingBlinksPerMin.toStringAsFixed(1),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0CB6D4),
              foregroundColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: () => _startFacialRecording(replaceSlotPosition: null),
            icon: const Icon(Icons.face_retouching_natural_rounded, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                (_facialProfile?.slotCount ?? 0) < 3
                    ? 'RECORD 3D FACIAL SLOT ${(_facialProfile?.slotCount ?? 0) + 1} OF 3 (~90s)'
                    : 'RE-RECORD 3D FACIAL SLOT 3 (~90s)',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFacialFusionCompleteCard(FusedFacialSuperTemplate fused) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF10B981), width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '3D FACIAL SUPER-TEMPLATE FUSED ✓',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF10B981),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _metricPill('FUSED SLOTS', '${fused.slotsUsed}/3'),
              _metricPill(
                'CONFIDENCE',
                '${fused.confidenceScorePct.toStringAsFixed(1)}%',
              ),
              _metricPill(
                'STABILITY',
                '${(fused.crossSessionStabilityIndex * 100).round()}%',
              ),
              _metricPill('FRAMES', '${fused.totalFrames}'),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              disabledBackgroundColor: const Color(0xFFD4AF37),
              disabledForegroundColor: const Color(0xFF07090E),
              iconColor: const Color(0xFF07090E),
              disabledIconColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
            ),
            onPressed: () => _tabController.animateTo(1),
            icon: const Icon(
              Icons.graphic_eq_rounded,
              size: 18,
              color: Color(0xFF07090E),
            ),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'CONTINUE TO FORENSIC VOICE CALIBRATION ▶',
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF07090E),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2 — FORENSIC VOCAL BIOMETRICS UI
  // ===========================================================================
  Widget _buildVocalTab() {
    final profile = _vocalProfile;
    final fused = profile?.fusedTemplate;
    final bool isActive = _vocalStage != _VocalStage.idle &&
        _vocalStage != _VocalStage.complete;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSlotManagerCard(
            title: 'FORENSIC VOCAL REEL SLOTS',
            slotCount: profile?.slotCount ?? 0,
            confidencePct: fused?.confidenceScorePct,
            dates: profile?.sessions.map((s) => s.formattedDate).toList() ??
                const <String>[],
            accentColor: const Color(0xFF0CB6D4),
            isBusy: isActive,
            onRecordSlot: (int? replaceIdx) =>
                _startVocalRecording(replaceSlotPosition: replaceIdx),
            onDeleteSlot: (int idx) async {
              final next = await CalibrationPersistenceService.instance
                  .deleteVocalCalibrationSlot(
                slotPosition: idx,
                profileId: widget.resolvedOwnerKey,
                ownerKey: widget.resolvedOwnerKey,
                isGuest: widget.resolvedIsGuest,
              );
              if (mounted) setState(() => _vocalProfile = next);
            },
          ),
          const SizedBox(height: 14),
          if (_vocalError != null) _buildErrorBanner(_vocalError!),
          if (isActive)
            _buildActiveVocalStageCard()
          else if (_vocalStage == _VocalStage.complete && fused != null)
            _buildVocalFusionCompleteCard(fused)
          else
            _buildVocalIdleOverviewCard(fused),
        ],
      ),
    );
  }

  Widget _buildActiveVocalStageCard() {
    final int targetMs = _targetMsForVocalStage(_vocalStage);
    final double progress =
        (_vocalStageElapsedMs / math.max(1, targetMs)).clamp(0.0, 1.0).toDouble();
    final double remSec =
        ((targetMs - _vocalStageElapsedMs) / 1000.0).clamp(0.0, 60.0).toDouble();
    final ({String title, String script}) copy = _copyForVocalStage(_vocalStage);
    final bars = _vocalEngine.waveformBars;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF0CB6D4), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    copy.title,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${remSec.toStringAsFixed(1)}s',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: const Color(0xFF1E293B),
            color: const Color(0xFFFFD700),
            borderRadius: BorderRadius.circular(99),
          ),
          const SizedBox(height: 14),
          // Live PCM16 Waveform + Live dBFS + Live F0 Hz
          Container(
            height: 76,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List<Widget>.generate(bars.length, (i) {
                final h = (bars[i] * 52.0).clamp(4.0, 52.0).toDouble();
                final color = bars[i] > 0.75
                    ? const Color(0xFFE11342)
                    : (bars[i] > 0.42
                        ? const Color(0xFFFFD700)
                        : const Color(0xFF0CB6D4));
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: h,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _metricPill(
                'LEVEL',
                '${_vocalEngine.liveDbfs.toStringAsFixed(1)} dBFS',
              ),
              _metricPill(
                'PITCH F0',
                _vocalEngine.liveF0Hz != null
                    ? '${_vocalEngine.liveF0Hz!.toStringAsFixed(0)} Hz'
                    : '-- Hz',
              ),
              _metricPill(
                'SOURCE',
                _vocalEngine.activeSourceLabel == 'mic'
                    ? 'STUDIO MIC'
                    : (_vocalEngine.activeSourceLabel == 'webAudioAnalyser'
                        ? 'WEB STUDIO MIC'
                        : _vocalEngine.activeSourceLabel.toUpperCase()),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x55FFD700)),
            ),
            child: Text(
              copy.script,
              textAlign: TextAlign.center,
              maxLines: 4,
              softWrap: true,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                fontWeight: FontWeight.w700,
                color: Color(0xFFF5DEB3),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    unawaited(_stopAllCaptureHardware());
                    setState(() {
                      _vocalStage = _VocalStage.idle;
                      _runningFullSuite = false;
                    });
                  },
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('CANCEL'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: _advanceVocalStage,
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'NEXT STAGE ▶',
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
        ],
      ),
    );
  }

  ({String title, String script}) _copyForVocalStage(_VocalStage stage) {
    switch (stage) {
      case _VocalStage.roomSilence:
        return (
          title: 'STAGE 1/6 · AMBIENT ROOM FLOOR (10s)',
          script:
              'Hold complete silence for 10 seconds so the DSP locks your true room noise floor in dBFS.',
        );
      case _VocalStage.conversationalTruth:
        return (
          title: 'STAGE 2/6 · CONVERSATIONAL TRUTH BASELINE (20s)',
          script:
              'Speak naturally at normal volume:\n"My name is on the call sheet, I checked the vault at midnight, and every single scene goes live on my mark."',
        );
      case _VocalStage.intimateWhisper:
        return (
          title: 'STAGE 3/6 · INTIMATE WHISPER & SUBTEXT (15s)',
          script:
              'Drop to a tense, close-mic stage whisper:\n"Don\'t turn around. Keep your eyes on the doorway — nobody here knows what we actually took."',
        );
      case _VocalStage.peakProjection:
        return (
          title: 'STAGE 4/6 · PEAK THEATRICAL PROJECTION (15s)',
          script:
              'Project loudly to the back row of the theater:\n"ROLL THE CAMERAS! YOU CANNOT HANDLE THE TRUTH — THIS STAGE BELONGS TO ME!"',
        );
      case _VocalStage.pokerFaceBluff:
        return (
          title: 'STAGE 5/6 · CONTROLLED BLUFF SIGNATURE (15s)',
          script:
              'Deliver a calm, high-stakes lie while trying to sound totally innocent:\n"I was nowhere near that office. I have never even seen that golden envelope in my life."',
        );
      case _VocalStage.emotionalPivot:
        return (
          title: 'STAGE 6/6 · INSTANT EMOTIONAL PIVOT (15s)',
          script:
              'Start warm & laughing -> snap instantly into icy fury:\n"Haha, that\'s hilarious— wait. Put the phone down. Now. Don\'t test me again."',
        );
      default:
        return (
          title: 'LOCKING & FUSING FORENSIC VOICE SUPER-TEMPLATE...',
          script:
              'Computing eGeMAPS F0, jitter, shimmer, HNR, dynamic range, and inverse-variance multi-slot fusion...',
        );
    }
  }

  Widget _buildVocalIdleOverviewCard(FusedVocalSuperTemplate? fused) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'WHAT THIS 6-STAGE PCM16 DSP SCAN CALIBRATES',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0CB6D4),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '• True 16kHz Mono PCM16 room noise floor, pitch F0 (Hz), jitter %, shimmer %, HNR (dB), and speech rate (syllables/sec).\n'
            '• Whisper-to-Peak Theatrical dynamic range ceiling for fair personalized AI grading.\n'
            '• Controlled bluff vocal micro-tremor signature & emotional pivot pitch agility.',
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: Color(0xFFCBD5E1),
            ),
          ),
          if (fused != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _metricPill('SLOTS', '${fused.slotsUsed}/3'),
                _metricPill(
                  'F0 MEAN',
                  '${fused.f0MeanHz.mean.toStringAsFixed(0)} Hz',
                ),
                _metricPill(
                  'RANGE',
                  '${fused.personalDynamicRangeDb.mean.toStringAsFixed(1)} dB',
                ),
                _metricPill(
                  'PACE',
                  '${fused.speechRateSyllablesPerSec.mean.toStringAsFixed(1)} syl/s',
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              disabledBackgroundColor: const Color(0xFFD4AF37),
              disabledForegroundColor: const Color(0xFF07090E),
              iconColor: const Color(0xFF07090E),
              disabledIconColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
            ),
            onPressed: () => _startVocalRecording(replaceSlotPosition: null),
            icon: const Icon(
              Icons.mic_rounded,
              size: 18,
              color: Color(0xFF07090E),
            ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                (_vocalProfile?.slotCount ?? 0) < 3
                    ? 'RECORD FORENSIC VOICE SLOT ${(_vocalProfile?.slotCount ?? 0) + 1} OF 3 (~90s)'
                    : 'RE-RECORD FORENSIC VOICE SLOT 3 (~90s)',
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF07090E),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVocalFusionCompleteCard(FusedVocalSuperTemplate fused) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF10B981), width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'FORENSIC VOCAL SUPER-TEMPLATE FUSED ✓',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF10B981),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _metricPill('SLOTS', '${fused.slotsUsed}/3'),
              _metricPill(
                'LOCK',
                '${fused.confidenceScorePct.toStringAsFixed(1)}%',
              ),
              _metricPill(
                'FLOOR',
                '${fused.noiseFloorDbfs.mean.toStringAsFixed(1)} dB',
              ),
              _metricPill(
                'F0',
                '${fused.f0MeanHz.mean.toStringAsFixed(0)} Hz',
              ),
              _metricPill(
                'HNR',
                '${fused.hnrMeanDb.mean.toStringAsFixed(1)} dB',
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              disabledBackgroundColor: const Color(0xFFD4AF37),
              disabledForegroundColor: const Color(0xFF07090E),
              iconColor: const Color(0xFF07090E),
              disabledIconColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
            ),
            onPressed: () async {
              HapticFeedback.mediumImpact();
              final String ownerKey =
                  (widget.resolvedOwnerKey?.trim().isNotEmpty == true)
                      ? widget.resolvedOwnerKey!.trim()
                      : 'local_actor';
              try {
                final double floorDb =
                    fused.noiseFloorDbfs.mean.clamp(-70.0, -26.0).toDouble();
                final double normalDb =
                    fused.conversationalDbfs.mean.clamp(-46.0, -6.0).toDouble();
                final double peakDb =
                    fused.peakProjectionDbfs.mean.clamp(-28.0, -0.5).toDouble();
                final double rangeDb = fused.personalDynamicRangeDb.mean
                    .clamp(6.0, 52.0)
                    .toDouble();
                await VoiceBaselineStore.saveForProfile(
                  ownerKey,
                  VoiceBaseline(
                    ambientNoiseDb: floorDb,
                    normalSpeechDb: normalDb,
                    peakProjectionDb: peakDb,
                    dynamicRangeDb: rangeDb,
                    recommendedMicGain: 1.0,
                    calibratedAt: DateTime.now().toUtc(),
                    sampleCount: math.max(12, fused.totalVoicedFrames),
                    isCustomCalibrated: true,
                  ),
                );
                await CalibrationPersistenceService.instance
                    .refreshActiveActorProfiles(
                  profileId: ownerKey,
                  isGuest: widget.resolvedIsGuest ?? false,
                );
              } catch (_) {}
              if (!mounted) return;
              final messenger = ScaffoldMessenger.maybeOf(context);
              Navigator.of(context).pop();
              messenger?.showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF0E1320),
                  behavior: SnackBarBehavior.floating,
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(
                      color: Color(0xFF34D399),
                      width: 1.4,
                    ),
                  ),
                  duration: const Duration(seconds: 3),
                  content: const Text(
                    'Biometric & Vocal Profile Applied ✓',
                    softWrap: true,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF34D399),
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: Color(0xFF07090E),
            ),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'DONE — APPLY TO LIVE SOUNDSTAGE',
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF07090E),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3-SLOT CINEMA REEL MANAGER
  // ===========================================================================
  Widget _buildSlotManagerCard({
    required String title,
    required int slotCount,
    required double? confidencePct,
    required List<String> dates,
    required Color accentColor,
    required bool isBusy,
    required Future<void> Function(int? replaceIndex) onRecordSlot,
    required Future<void> Function(int slotIndex) onDeleteSlot,
  }) {
    final String tierBadge = slotCount >= 3
        ? 'MASTER BIOMETRIC LOCK · ${(confidencePct ?? 97).toStringAsFixed(0)}%'
        : slotCount == 2
            ? 'HIGH PRECISION · ${(confidencePct ?? 90).toStringAsFixed(0)}%'
            : slotCount == 1
                ? 'BASELINE LOCKED · ${(confidencePct ?? 78).toStringAsFixed(0)}%'
                : 'UNCALIBRATED · 0/3 SLOTS';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: accentColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: slotCount >= 3
                      ? const Color(0x2610B981)
                      : accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: slotCount >= 3
                        ? const Color(0xFF10B981)
                        : accentColor,
                  ),
                ),
                child: Text(
                  tierBadge,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: slotCount >= 3
                        ? const Color(0xFF10B981)
                        : accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: List<Widget>.generate(3, (index) {
              final bool filled = index < slotCount;
              final String subtitle =
                  filled && index < dates.length ? dates[index] : 'EMPTY';
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index < 2 ? 8 : 0),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: isBusy
                        ? null
                        : () => onRecordSlot(filled ? index : null),
                    onLongPress: (isBusy || !filled)
                        ? null
                        : () => onDeleteSlot(index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: filled
                            ? accentColor.withValues(alpha: 0.14)
                            : const Color(0xFF07090E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: filled
                              ? accentColor
                              : const Color(0xFF334155),
                        ),
                      ),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              filled
                                  ? 'SLOT ${index + 1} ✓'
                                  : 'SLOT ${index + 1} + ADD',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: filled
                                    ? const Color(0xFFF5DEB3)
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              subtitle,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 8.5,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          if (filled) ...[
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: isBusy ? null : () => onDeleteSlot(index),
                              child: const Text(
                                'DELETE',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFE11342),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _metricPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF07090E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFFF5DEB3),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x26E11342),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE11342)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 12,
          color: Color(0xFFFECDD3),
          height: 1.35,
        ),
      ),
    );
  }
}

/// 24K Gold circular 3D Head-Turn Halo painter displaying directional glowing
/// arcs (`LEFT`, `RIGHT`, `UP`, `DOWN`) and active hold-progress glow during Stage 2.
class _HeadTurn3dHaloPainter extends CustomPainter {
  final double progress;
  final bool is3dSweepStage;
  final bool leftLocked;
  final bool rightLocked;
  final bool upLocked;
  final bool downLocked;
  final int? activeDirectionIndex; // 0: LEFT, 1: RIGHT, 2: UP, 3: DOWN
  final double activeHoldProgress;

  const _HeadTurn3dHaloPainter({
    required this.progress,
    required this.is3dSweepStage,
    required this.leftLocked,
    required this.rightLocked,
    required this.upLocked,
    required this.downLocked,
    this.activeDirectionIndex,
    this.activeHoldProgress = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 8;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..isAntiAlias = true
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(center, radius, track);

    if (is3dSweepStage) {
      void drawQuadrant(
        double startAngle,
        bool locked,
        bool isActiveTarget,
      ) {
        final Paint baseArc = Paint()
          ..isAntiAlias = true
          ..color = locked
              ? const Color(0xFF10B981)
              : (isActiveTarget
                  ? const Color(0xFFFFD700)
                  : const Color(0xFF334155))
          ..style = PaintingStyle.stroke
          ..strokeWidth = locked ? 8.5 : (isActiveTarget ? 8.0 : 5.0)
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(rect, startAngle, math.pi * 0.42, false, baseArc);

        if (isActiveTarget && !locked && activeHoldProgress > 0.01) {
          final Paint fillArc = Paint()
            ..isAntiAlias = true
            ..color = const Color(0xFF34D399)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9.0
            ..strokeCap = StrokeCap.round;
          canvas.drawArc(
            rect,
            startAngle,
            (math.pi * 0.42) * activeHoldProgress.clamp(0.0, 1.0).toDouble(),
            false,
            fillArc,
          );
        }
      }

      // 0: LEFT, 1: RIGHT, 2: UP, 3: DOWN
      drawQuadrant(math.pi * 0.79, leftLocked, activeDirectionIndex == 0);
      drawQuadrant(-math.pi * 0.21, rightLocked, activeDirectionIndex == 1);
      drawQuadrant(-math.pi * 0.71, upLocked, activeDirectionIndex == 2);
      drawQuadrant(math.pi * 0.29, downLocked, activeDirectionIndex == 3);
    } else {
      final sweep = progress.clamp(0.0, 1.0).toDouble() * 2.0 * math.pi;
      final ring = Paint()
        ..isAntiAlias = true
        ..color = const Color(0xFFFFD700)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.5
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, -math.pi / 2, sweep, false, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _HeadTurn3dHaloPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.is3dSweepStage != is3dSweepStage ||
        oldDelegate.leftLocked != leftLocked ||
        oldDelegate.rightLocked != rightLocked ||
        oldDelegate.upLocked != upLocked ||
        oldDelegate.downLocked != downLocked ||
        oldDelegate.activeDirectionIndex != activeDirectionIndex ||
        oldDelegate.activeHoldProgress != activeHoldProgress;
  }
}
