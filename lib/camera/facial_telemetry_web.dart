import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import '../biometrics/biometric_calibration_models.dart';
import '../biometrics/biometric_fusion_engine.dart';
import 'neutral_face_baseline.dart';

/// Pre-roll camera framing guidance status shown ONLY during Pre-Roll countdown.
enum FacialFramingStatus {
  searching,
  centerFace,
  stepCloser,
  faceLocked,
}

extension FacialFramingStatusLabel on FacialFramingStatus {
  String get chipLabel => chipLabelFor(baselineCalibrated: false);

  String chipLabelFor({bool baselineCalibrated = false}) {
    switch (this) {
      case FacialFramingStatus.faceLocked:
        return baselineCalibrated
            ? 'FACE LOCKED · BASELINE ACTIVE'
            : 'FACE LOCKED · READY';
      case FacialFramingStatus.centerFace:
        return 'CENTER FACE';
      case FacialFramingStatus.stepCloser:
        return 'STEP CLOSER';
      case FacialFramingStatus.searching:
        return 'FRAME FACE';
    }
  }
}

/// Live status emitted during the Dressing Room 5-Second Neutral Face Calibration.
class CalibrationFrameStatus {
  final bool faceLocked;
  final String guidanceText;
  final int validSamples;
  final double progress;

  const CalibrationFrameStatus({
    required this.faceLocked,
    required this.guidanceText,
    required this.validSamples,
    required this.progress,
  });
}

/// Callback fired when a notable emotional/expressive delta occurs during a take.
typedef PeakMomentCallback = void Function(int elapsedMs, String cueTag);

/// Immutable single-frame facial cue telemetry sample (FACS-Lite + baseline deltas).
class FacialCueSample {
  final int elapsedMs;
  final bool faceDetected;
  final double faceScaleRatio;
  final double faceWidthRatio;
  final double centerOffsetX;
  final double centerOffsetY;
  final double smileProb;
  final double leftEyeOpen;
  final double rightEyeOpen;
  final double headPitch;
  final double headYaw;
  final double headRoll;
  final double browGapRatio;
  final double browTensionIndex;
  final double mouthAperture;
  final double smileDelta;
  final double browTensionDelta;
  final double eyeOpenDelta;
  final double mouthApertureDelta;
  final double proximityLeanDelta;

  const FacialCueSample({
    required this.elapsedMs,
    required this.faceDetected,
    required this.faceScaleRatio,
    this.faceWidthRatio = 0.42,
    required this.centerOffsetX,
    required this.centerOffsetY,
    required this.smileProb,
    required this.leftEyeOpen,
    required this.rightEyeOpen,
    required this.headPitch,
    required this.headYaw,
    required this.headRoll,
    this.browGapRatio = 0.32,
    required this.browTensionIndex,
    required this.mouthAperture,
    this.smileDelta = 0.0,
    this.browTensionDelta = 0.0,
    this.eyeOpenDelta = 0.0,
    this.mouthApertureDelta = 0.0,
    this.proximityLeanDelta = 0.0,
  });

  Map<String, dynamic> toMap() => <String, dynamic>{
        'elapsedMs': elapsedMs,
        'faceDetected': faceDetected,
        'faceScaleRatio': faceScaleRatio,
        'faceWidthRatio': faceWidthRatio,
        'centerOffsetX': centerOffsetX,
        'centerOffsetY': centerOffsetY,
        'smileProb': smileProb,
        'leftEyeOpen': leftEyeOpen,
        'rightEyeOpen': rightEyeOpen,
        'headPitch': headPitch,
        'headYaw': headYaw,
        'headRoll': headRoll,
        'browGapRatio': browGapRatio,
        'browTensionIndex': browTensionIndex,
        'mouthAperture': mouthAperture,
        'smileDelta': smileDelta,
        'browTensionDelta': browTensionDelta,
        'eyeOpenDelta': eyeOpenDelta,
        'mouthApertureDelta': mouthApertureDelta,
        'proximityLeanDelta': proximityLeanDelta,
      };
}

/// Computer & iOS Safari PWA MediaPipe Face Landmarker WASM engine matching the
/// exact public API and compressed JSON schema of `FacialTelemetryEngine` (ML Kit).
/// Uses ONLY `dart:js_interop` (zero deprecated `dart:html` / `dart:js` imports).
class FacialTelemetryEngine {
  PeakMomentCallback? onPeakMomentDetected;

  final ValueNotifier<FacialFramingStatus> framingStatusNotifier =
      ValueNotifier<FacialFramingStatus>(FacialFramingStatus.faceLocked);
  final ValueNotifier<bool> isActivelyTrackingNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<CalibrationFrameStatus> calibrationStatusNotifier =
      ValueNotifier<CalibrationFrameStatus>(
    const CalibrationFrameStatus(
      faceLocked: true,
      guidanceText: 'MEDIAPIPE WEBCAM BASELINE READY · HOLD NEUTRAL FOR 5s',
      validSamples: 0,
      progress: 0.0,
    ),
  );
  final ValueNotifier<FacialCueSample?> latestFrameSampleNotifier =
      ValueNotifier<FacialCueSample?>(null);
  final ValueNotifier<double> frameLumaNotifier = ValueNotifier<double>(0.55);

  NeutralFaceBaseline? _neutralBaseline;
  FusedFacialSuperTemplate? _fusedFacialTemplate;
  PoseCompensatedFacialZScores? _lastTakeFacialZScores;
  FacialCueSample? _prevCalibrationFrame;
  bool _stoneFacedMode = false;
  int _consecutiveLaughFrames = 0;
  bool _laughBreakDetected = false;
  int? _laughBreakTimestampMs;
  int? _curveballTriggeredAtMs;
  int? _curveballReactionLatencyMs;
  int _blinkCount = 0;
  bool _wasEyesClosed = false;
  int _lastPeakEmittedMs = -2000;
  int _takeStartEpochMs = 0;

  final List<FacialCueSample> _takeSamples = <FacialCueSample>[];
  final List<FacialCueSample> _calibrationSamples = <FacialCueSample>[];
  final List<Map<String, dynamic>> _peakEvents = <Map<String, dynamic>>[];

  Timer? _calibrationPollTimer;
  Timer? _preTakeProbeTimer;
  Timer? _takePollTimer;
  bool _isDisposed = false;
  double _latestMouthAperture = 0.0;
  DateTime? _lastMouthMotionAt;

  FacialTelemetryEngine({this.onPeakMomentDetected}) {
    _warmUpMediaPipeBridge();
  }

  JSObject? get _bridge {
    try {
      final raw = globalContext.getProperty('actLikeItMediaPipe'.toJS);
      if (raw != null && raw.isA<JSObject>()) {
        return raw as JSObject;
      }
    } catch (_) {}
    return null;
  }

  void _warmUpMediaPipeBridge() {
    try {
      _bridge?.callMethod('init'.toJS);
    } catch (_) {}
  }

  bool get isSupported => _bridge != null;
  double get latestMouthAperture => _latestMouthAperture;
  DateTime? get lastMouthMotionAt => _lastMouthMotionAt;
  bool get hasRecentMouthActivity {
    final ts = _lastMouthMotionAt;
    if (ts == null) return false;
    return DateTime.now().difference(ts).inMilliseconds <= 1100;
  }

  double get latestFrameLuma => frameLumaNotifier.value;
  bool get isFaceWellLit =>
      framingStatusNotifier.value != FacialFramingStatus.searching &&
      frameLumaNotifier.value >= 0.24;

  void startPreTakeProbe() {
    if (_isDisposed) return;
    _warmUpMediaPipeBridge();
    _preTakeProbeTimer?.cancel();
    _preTakeProbeTimer = Timer.periodic(
      const Duration(milliseconds: 280),
      (_) {
        if (_isDisposed || isActivelyTrackingNotifier.value) return;
        _pollMediaPipeFrame(0);
      },
    );
  }

  void stopPreTakeProbe() {
    _preTakeProbeTimer?.cancel();
    _preTakeProbeTimer = null;
  }
  bool get isMediaPipeReady {
    try {
      final raw = _bridge?.callMethod('isReady'.toJS);
      return raw != null && raw.isA<JSBoolean>() && (raw as JSBoolean).toDart;
    } catch (_) {
      return false;
    }
  }

  double? readLiveAudioDb() {
    try {
      final raw = _bridge?.callMethod('readLiveAudioDb'.toJS);
      if (raw != null && raw.isA<JSNumber>()) {
        final v = (raw as JSNumber).toDartDouble;
        if (v.isFinite) return v.clamp(-72.0, 0.0).toDouble();
      }
    } catch (_) {}
    return null;
  }

  void startStandaloneMicMonitor() => _startMicMonitor();

  void stopStandaloneMicMonitor() => _stopMicMonitor();

  void _startMicMonitor() {
    try {
      _bridge?.callMethod('startMicMonitor'.toJS);
    } catch (_) {}
  }

  void _stopMicMonitor() {
    try {
      _bridge?.callMethod('stopMicMonitor'.toJS);
    } catch (_) {}
  }

  int get sampleCount => _takeSamples.length;
  int get calibrationSampleCount => _calibrationSamples.length;
  NeutralFaceBaseline? get activeBaseline => _neutralBaseline;
  FusedFacialSuperTemplate? get fusedFacialTemplate => _fusedFacialTemplate;
  PoseCompensatedFacialZScores? get lastTakeFacialZScores =>
      _lastTakeFacialZScores;
  bool get hasCustomBaseline =>
      (_fusedFacialTemplate != null && _fusedFacialTemplate!.slotsUsed > 0) ||
      _neutralBaseline?.isVerifiedHardwareCalibrated == true;
  bool get laughBreakDetected => _laughBreakDetected;
  int? get laughBreakTimestampMs => _laughBreakTimestampMs;

  void setNeutralBaseline(NeutralFaceBaseline? baseline) {
    if (_isDisposed) return;
    _neutralBaseline = baseline;
  }

  void setFusedFacialTemplate(FusedFacialSuperTemplate? template) {
    if (_isDisposed) return;
    _fusedFacialTemplate = template;
    if (template != null) {
      _neutralBaseline = template.toLegacyNeutralFaceBaseline();
    }
  }

  void setStoneFacedMode(bool enabled) {
    _stoneFacedMode = enabled;
    if (!enabled) {
      _consecutiveLaughFrames = 0;
      _laughBreakDetected = false;
      _laughBreakTimestampMs = null;
    }
  }

  void startCalibration() {
    if (_isDisposed) return;
    _warmUpMediaPipeBridge();
    _calibrationSamples.clear();
    _prevCalibrationFrame = null;
    _calibrationPollTimer?.cancel();
    final startEpoch = DateTime.now().millisecondsSinceEpoch;
    calibrationStatusNotifier.value = const CalibrationFrameStatus(
      faceLocked: false,
      guidanceText: 'ALIGN YOUR FACE IN THE WEBCAM MIRROR',
      validSamples: 0,
      progress: 0.0,
    );

    _calibrationPollTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) {
        if (_isDisposed) return;
        final elapsed = DateTime.now().millisecondsSinceEpoch - startEpoch;
        final sample = _pollMediaPipeFrame(elapsed);
        bool isNeutralFrame = false;
        String guidance = 'CENTER YOUR FACE IN THE WEBCAM FRAME';
        if (sample != null && sample.faceDetected) {
          latestFrameSampleNotifier.value = sample;
          final bool poseAligned =
              sample.headYaw.abs() <= 14.0 && sample.headPitch.abs() <= 14.0;
          final bool mouthCalm = sample.mouthAperture <= 0.28;
          final prev = _prevCalibrationFrame;
          bool relativeStable = true;
          if (prev != null) {
            relativeStable =
                (sample.smileProb - prev.smileProb).abs() < 0.08 &&
                    (sample.browGapRatio - prev.browGapRatio).abs() < 0.08 &&
                    (sample.mouthAperture - prev.mouthAperture).abs() < 0.08;
          }
          _prevCalibrationFrame = sample;
          if (poseAligned && mouthCalm && relativeStable) {
            isNeutralFrame = true;
            _calibrationSamples.add(sample);
            guidance = 'HOLD A RELAXED, NEUTRAL EXPRESSION...';
          } else if (!poseAligned) {
            guidance = 'LOOK STRAIGHT INTO THE LENS (±14°)';
          } else {
            guidance = 'RELAX YOUR JAW — HOLD STILL FOR BASELINE LOCK';
          }
        }
        final progress =
            (_calibrationSamples.length / 20.0).clamp(0.0, 1.0).toDouble();
        calibrationStatusNotifier.value = CalibrationFrameStatus(
          faceLocked: isNeutralFrame,
          guidanceText: guidance,
          validSamples: _calibrationSamples.length,
          progress: progress,
        );
      },
    );
  }

  void stopCalibration() {
    _calibrationPollTimer?.cancel();
    _calibrationPollTimer = null;
  }

  double _trimmedMean(List<double> values, double fallback) {
    if (values.isEmpty) return fallback;
    final sorted = List<double>.from(values)..sort();
    if (sorted.length < 5) {
      return sorted.reduce((a, b) => a + b) / sorted.length;
    }
    final trim = (sorted.length * 0.15).floor();
    final sliced = sorted.sublist(trim, sorted.length - trim);
    return sliced.reduce((a, b) => a + b) / sliced.length;
  }

  NeutralFaceBaseline computeTrimmedMeanBaseline() {
    stopCalibration();
    if (_calibrationSamples.length < 3) {
      return NeutralFaceBaseline.standardDefault();
    }
    return NeutralFaceBaseline(
      restingSmileProb: _trimmedMean(
        _calibrationSamples.map((s) => s.smileProb).toList(),
        0.08,
      ).clamp(0.0, 1.0).toDouble(),
      restingLeftEyeOpen: _trimmedMean(
        _calibrationSamples.map((s) => s.leftEyeOpen).toList(),
        0.90,
      ).clamp(0.2, 1.0).toDouble(),
      restingRightEyeOpen: _trimmedMean(
        _calibrationSamples.map((s) => s.rightEyeOpen).toList(),
        0.90,
      ).clamp(0.2, 1.0).toDouble(),
      restingBrowGap: _trimmedMean(
        _calibrationSamples.map((s) => s.browGapRatio).toList(),
        0.32,
      ).clamp(0.1, 0.65).toDouble(),
      restingMouthAperture: _trimmedMean(
        _calibrationSamples.map((s) => s.mouthAperture).toList(),
        0.04,
      ).clamp(0.0, 1.0).toDouble(),
      restingHeadPitch: _trimmedMean(
        _calibrationSamples.map((s) => s.headPitch).toList(),
        0.0,
      ).clamp(-45.0, 45.0).toDouble(),
      restingHeadYaw: _trimmedMean(
        _calibrationSamples.map((s) => s.headYaw).toList(),
        0.0,
      ).clamp(-45.0, 45.0).toDouble(),
      restingHeadRoll: _trimmedMean(
        _calibrationSamples.map((s) => s.headRoll).toList(),
        0.0,
      ).clamp(-45.0, 45.0).toDouble(),
      restingFaceWidthRatio: _trimmedMean(
        _calibrationSamples.map((s) => s.faceWidthRatio).toList(),
        0.42,
      ).clamp(0.1, 0.9).toDouble(),
      calibratedAtIso: DateTime.now().toUtc().toIso8601String(),
      sampleCount: _calibrationSamples.length,
      isCustomCalibrated: true,
      calibrationQualityScore:
          (_calibrationSamples.length / 20.0).clamp(0.35, 1.0).toDouble(),
    );
  }

  /// Calibration-aware Stone-Faced No-Laugh smile threshold (100% parity with native).
  static double computeStoneFacedBreakThreshold({
    required double restingSmileProb,
    required bool isBiometricCalibrated,
  }) {
    final double uncalibratedMargin = isBiometricCalibrated ? 0.0 : 0.08;
    return (restingSmileProb + 0.45 + uncalibratedMargin)
        .clamp(0.65, 0.95)
        .toDouble();
  }

  void startTake({int? startEpochMs}) {
    if (_isDisposed) return;
    stopPreTakeProbe();
    _warmUpMediaPipeBridge();
    _startMicMonitor();
    _takeSamples.clear();
    _peakEvents.clear();
    _blinkCount = 0;
    _wasEyesClosed = false;
    _consecutiveLaughFrames = 0;
    _laughBreakDetected = false;
    _laughBreakTimestampMs = null;
    _curveballTriggeredAtMs = null;
    _curveballReactionLatencyMs = null;
    _lastPeakEmittedMs = -2000;
    _takeStartEpochMs = startEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    isActivelyTrackingNotifier.value = true;

    _takePollTimer?.cancel();
    _takePollTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) {
        if (_isDisposed || !isActivelyTrackingNotifier.value) return;
        final elapsed =
            math.max(0, DateTime.now().millisecondsSinceEpoch - _takeStartEpochMs);
        final sample = _pollMediaPipeFrame(elapsed);
        if (sample != null) {
          _recordTakeSample(sample);
        }
      },
    );
  }

  void stopTake() {
    if (_isDisposed) return;
    _takePollTimer?.cancel();
    _takePollTimer = null;
    _stopMicMonitor();
    isActivelyTrackingNotifier.value = false;
  }

  void reset() {
    if (_isDisposed) return;
    stopTake();
    stopCalibration();
    _takeSamples.clear();
    _peakEvents.clear();
    _blinkCount = 0;
    _wasEyesClosed = false;
    _consecutiveLaughFrames = 0;
    _laughBreakDetected = false;
    _laughBreakTimestampMs = null;
    _curveballTriggeredAtMs = null;
    _curveballReactionLatencyMs = null;
    framingStatusNotifier.value = FacialFramingStatus.faceLocked;
  }

  void markCurveballTriggered(int elapsedMs) {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = elapsedMs < 0 ? 0 : elapsedMs;
  }

  /// Flags the closing steady expression frame during Beat 4 (`1.75s` Final Look
  /// Hold) so the Peak-Delta keyframe selector captures a crisp hero frame.
  void markFinalLookHoldWindow(int elapsedMs) {
    if (_isDisposed) return;
    final int safeMs = elapsedMs < 0 ? 0 : elapsedMs;
    onPeakMomentDetected?.call(safeMs, 'final_look_hold');
  }

  Future<void> analyzeCameraImage(
    hw_cam.CameraImage image,
    hw_cam.CameraDescription camera,
    int elapsedTakeMs,
  ) async {
    final sample = _pollMediaPipeFrame(elapsedTakeMs);
    if (sample != null) {
      _recordTakeSample(sample);
    }
  }

  Future<void> analyzeJpegBytes(
    Uint8List bytes,
    int elapsedTakeMs,
  ) async {
    if (bytes.isEmpty) return;
    final sample = _pollMediaPipeFrame(elapsedTakeMs);
    if (sample != null) {
      _recordTakeSample(sample);
    }
  }

  FacialCueSample? _pollMediaPipeFrame(int elapsedMs) {
    final bridge = _bridge;
    if (bridge == null) return null;
    try {
      final raw = bridge.callMethod(
        'analyzeActiveVideoElement'.toJS,
        elapsedMs.toJS,
      );
      if (raw == null || !raw.isA<JSString>()) return null;
      final jsonStr = (raw as JSString).toDart;
      if (jsonStr.isEmpty) return null;
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map) return null;

      final dynamic rawLuma = decoded['frameLuma'];
      if (rawLuma is num && rawLuma.isFinite) {
        frameLumaNotifier.value = rawLuma.toDouble().clamp(0.0, 1.0).toDouble();
      }

      final detected = decoded['faceDetected'] == true;
      if (!detected) {
        framingStatusNotifier.value = FacialFramingStatus.searching;
        return FacialCueSample(
          elapsedMs: elapsedMs,
          faceDetected: false,
          faceScaleRatio: 0.0,
          centerOffsetX: 0.0,
          centerOffsetY: 0.0,
          smileProb: 0.0,
          leftEyeOpen: 0.0,
          rightEyeOpen: 0.0,
          headPitch: 0.0,
          headYaw: 0.0,
          headRoll: 0.0,
          browTensionIndex: 0.0,
          mouthAperture: 0.0,
        );
      }

      double d(String k, double fb) =>
          (decoded[k] as num?)?.toDouble() ?? fb;

      final faceScale = d('faceScaleRatio', 0.35).clamp(0.0, 1.0).toDouble();
      final faceWidth = d('faceWidthRatio', 0.38).clamp(0.0, 1.0).toDouble();
      final offX = d('centerOffsetX', 0.0).clamp(-1.0, 1.0).toDouble();
      final offY = d('centerOffsetY', 0.0).clamp(-1.0, 1.0).toDouble();
      final smile = d('smileProb', 0.08).clamp(0.0, 1.0).toDouble();
      final leftEye = d('leftEyeOpen', 0.90).clamp(0.0, 1.0).toDouble();
      final rightEye = d('rightEyeOpen', 0.90).clamp(0.0, 1.0).toDouble();
      final pitch = d('headPitch', 0.0).clamp(-45.0, 45.0).toDouble();
      final yaw = d('headYaw', 0.0).clamp(-45.0, 45.0).toDouble();
      final roll = d('headRoll', 0.0).clamp(-45.0, 45.0).toDouble();
      final browGap = d('browGapRatio', 0.32).clamp(0.1, 0.65).toDouble();
      final browTension =
          d('browTensionIndex', 0.12).clamp(0.0, 1.0).toDouble();
      final mouth = d('mouthAperture', 0.04).clamp(0.0, 1.0).toDouble();

      if (faceScale < 0.16) {
        framingStatusNotifier.value = FacialFramingStatus.stepCloser;
      } else if (offX.abs() > 0.38 || offY.abs() > 0.38) {
        framingStatusNotifier.value = FacialFramingStatus.centerFace;
      } else {
        framingStatusNotifier.value = FacialFramingStatus.faceLocked;
      }

      final base = _neutralBaseline ?? NeutralFaceBaseline.standardDefault();
      final smileDelta =
          (smile - base.restingSmileProb).clamp(-1.0, 1.0).toDouble();
      final eyeDelta = (((leftEye + rightEye) * 0.5) - base.restingEyeOpenAvg)
          .clamp(-1.0, 1.0)
          .toDouble();
      final browDelta =
          (base.restingBrowGap - browGap).clamp(-1.0, 1.0).toDouble();
      final mouthDelta =
          (mouth - base.restingMouthAperture).clamp(-1.0, 1.0).toDouble();
      final leanDelta =
          (faceWidth - base.restingFaceWidthRatio).clamp(-1.0, 1.0).toDouble();

      return FacialCueSample(
        elapsedMs: elapsedMs,
        faceDetected: true,
        faceScaleRatio: faceScale,
        faceWidthRatio: faceWidth,
        centerOffsetX: offX,
        centerOffsetY: offY,
        smileProb: smile,
        leftEyeOpen: leftEye,
        rightEyeOpen: rightEye,
        headPitch: pitch,
        headYaw: yaw,
        headRoll: roll,
        browGapRatio: browGap,
        browTensionIndex: browTension,
        mouthAperture: mouth,
        smileDelta: smileDelta,
        browTensionDelta: browDelta,
        eyeOpenDelta: eyeDelta,
        mouthApertureDelta: mouthDelta,
        proximityLeanDelta: leanDelta,
      );
    } catch (_) {
      return null;
    }
  }

  void _recordTakeSample(FacialCueSample sample) {
    _takeSamples.add(sample);
    if (!sample.faceDetected) return;

    final double prevMouth = _latestMouthAperture;
    _latestMouthAperture = sample.mouthAperture;
    if ((sample.mouthAperture - prevMouth).abs() >= 0.035 ||
        sample.mouthApertureDelta.abs() >= 0.06 ||
        sample.mouthAperture >= 0.14) {
      _lastMouthMotionAt = DateTime.now();
    }

    final eyesClosed = sample.leftEyeOpen < 0.30 && sample.rightEyeOpen < 0.30;
    if (eyesClosed && !_wasEyesClosed) {
      _blinkCount += 1;
    }
    _wasEyesClosed = eyesClosed;

    // Curveball reaction latency detection
    if (_curveballTriggeredAtMs != null &&
        _curveballReactionLatencyMs == null &&
        sample.elapsedMs >= _curveballTriggeredAtMs!) {
      final pivotIntensity = sample.smileDelta.abs() +
          sample.browTensionDelta.abs() +
          sample.eyeOpenDelta.abs() +
          sample.mouthApertureDelta.abs();
      if (pivotIntensity >= 0.42) {
        _curveballReactionLatencyMs =
            sample.elapsedMs - _curveballTriggeredAtMs!;
      }
    }

    // Stone-Faced baseline-adjusted break detector (+0.08 tolerance when uncalibrated)
    if (_stoneFacedMode && !_laughBreakDetected) {
      final base = _neutralBaseline ?? NeutralFaceBaseline.standardDefault();
      final double laughThreshold = computeStoneFacedBreakThreshold(
        restingSmileProb: base.restingSmileProb,
        isBiometricCalibrated: hasCustomBaseline,
      );
      final smileSpike = sample.smileProb > laughThreshold;
      if (smileSpike) {
        _consecutiveLaughFrames += 1;
        if (_consecutiveLaughFrames >= 3) {
          _laughBreakDetected = true;
          _laughBreakTimestampMs = sample.elapsedMs;
        }
      } else {
        _consecutiveLaughFrames = 0;
      }
    }

    // Peak micro-expression receipt trigger
    if (sample.elapsedMs - _lastPeakEmittedMs >= 2600) {
      String? cueTag;
      if (sample.smileDelta >= 0.45) {
        cueTag = 'Duchenne smile surge (+${(sample.smileDelta * 100).round()}%)';
      } else if (sample.browTensionIndex >= 0.52) {
        cueTag = 'Dramatic brow furrow spike';
      } else if (sample.proximityLeanDelta >= 0.08) {
        cueTag = 'Camera lean-in intensity shift';
      }
      if (cueTag != null) {
        _lastPeakEmittedMs = sample.elapsedMs;
        _peakEvents.add(<String, dynamic>{
          'elapsedMs': sample.elapsedMs,
          'cue': cueTag,
        });
        onPeakMomentDetected?.call(sample.elapsedMs, cueTag);
      }
    }
  }

  Future<Map<String, dynamic>> buildTelemetrySummaryJson({
    int takeDurationMs = 30000,
  }) async {
    final safeDuration = math.max(1000, takeDurationMs);
    if (_takeSamples.isEmpty) {
      return <String, dynamic>{
        'engine': 'mediapipe_web_wasm_v1',
        'available': false,
        'sampleCount': 0,
        'takeDurationMs': safeDuration,
        'baselineCalibrated': hasCustomBaseline,
        if (_neutralBaseline != null)
          'personalBaseline': _neutralBaseline!.toJson(),
        'curveballTriggeredAtMs': _curveballTriggeredAtMs,
        'curveballReactionLatencyMs': _curveballReactionLatencyMs,
        'laughBreakDetected': _laughBreakDetected,
        'laughBreakTimestampMs': _laughBreakTimestampMs,
      };
    }

    double r3(double v) => double.parse(v.toStringAsFixed(3));
    double r1(double v) => double.parse(v.toStringAsFixed(1));

    final detected =
        _takeSamples.where((s) => s.faceDetected).toList(growable: false);
    final presenceRatio = detected.length / _takeSamples.length;
    int eyeLockCount = 0;
    int longestUnbrokenGazeMs = 0;
    int? gazeRunStartMs;
    int duchenneSmileFrames = 0;

    double smileMin = 1.0;
    double smileMax = 0.0;
    double smileSum = 0.0;
    double smileDeltaMin = 1.0;
    double smileDeltaMax = -1.0;
    double smileDeltaSum = 0.0;
    double browSum = 0.0;
    double browDeltaSum = 0.0;
    double mouthSum = 0.0;
    double maxLean = 0.0;

    final Map<int, List<FacialCueSample>> buckets =
        <int, List<FacialCueSample>>{};

    for (final s in _takeSamples) {
      final bucketIdx = (s.elapsedMs ~/ 3000).clamp(0, 19).toInt();
      buckets.putIfAbsent(bucketIdx, () => <FacialCueSample>[]).add(s);
      if (!s.faceDetected) {
        gazeRunStartMs = null;
        continue;
      }
      final bool isGazeLocked =
          s.headYaw.abs() <= 16.0 && s.headPitch.abs() <= 15.0;
      if (isGazeLocked) {
        eyeLockCount += 1;
        gazeRunStartMs ??= s.elapsedMs;
        final runMs = s.elapsedMs - gazeRunStartMs;
        if (runMs > longestUnbrokenGazeMs) longestUnbrokenGazeMs = runMs;
      } else {
        gazeRunStartMs = null;
      }
      // Genuine Duchenne smile: smile elevation + slight eye squint/aperture drop
      if (s.smileProb >= 0.45 &&
          ((s.leftEyeOpen + s.rightEyeOpen) * 0.5) <= 0.88) {
        duchenneSmileFrames += 1;
      }

      if (s.smileProb < smileMin) smileMin = s.smileProb;
      if (s.smileProb > smileMax) smileMax = s.smileProb;
      smileSum += s.smileProb;

      if (s.smileDelta < smileDeltaMin) smileDeltaMin = s.smileDelta;
      if (s.smileDelta > smileDeltaMax) smileDeltaMax = s.smileDelta;
      smileDeltaSum += s.smileDelta;

      browSum += s.browTensionIndex;
      browDeltaSum += s.browTensionDelta;
      mouthSum += s.mouthAperture;
      if (s.proximityLeanDelta.abs() > maxLean) {
        maxLean = s.proximityLeanDelta.abs();
      }
    }

    final eyeLockPct =
        detected.isEmpty ? 0.0 : (eyeLockCount / detected.length) * 100.0;
    final duchenneSmileRatio =
        detected.isEmpty ? 0.0 : duchenneSmileFrames / detected.length;
    final blinksPerMin = (_blinkCount / (safeDuration / 60000.0));

    final n = math.max(1, detected.length);
    final smileMean = smileSum / n;
    final smileDeltaMean = smileDeltaSum / n;
    final browMean = browSum / n;
    final browDeltaMean = browDeltaSum / n;
    double smileVar = 0.0;
    double smileDeltaVar = 0.0;
    double browVar = 0.0;
    double browDeltaVar = 0.0;
    for (final s in detected) {
      smileVar += math.pow(s.smileProb - smileMean, 2).toDouble();
      smileDeltaVar += math.pow(s.smileDelta - smileDeltaMean, 2).toDouble();
      browVar += math.pow(s.browTensionIndex - browMean, 2).toDouble();
      browDeltaVar += math.pow(s.browTensionDelta - browDeltaMean, 2).toDouble();
    }

    final sortedKeys = buckets.keys.toList()..sort();
    final epochs = <Map<String, dynamic>>[];
    for (final key in sortedKeys.take(10)) {
      final list = buckets[key]!;
      final bDet = list.where((e) => e.faceDetected).toList();
      final bn = math.max(1, bDet.length);
      final bEyeLock = bDet
          .where((e) => e.headYaw.abs() <= 16.0 && e.headPitch.abs() <= 15.0)
          .length;
      final startS = key * 3;
      epochs.add(<String, dynamic>{
        'window': '${startS}s-${startS + 3}s',
        'facePct': r1((bDet.length / math.max(1, list.length)) * 100.0),
        'smileAvg': bDet.isEmpty
            ? 0.0
            : r3(bDet.fold<double>(0.0, (a, e) => a + e.smileProb) / bn),
        'smileDeltaAvg': bDet.isEmpty
            ? 0.0
            : r3(bDet.fold<double>(0.0, (a, e) => a + e.smileDelta) / bn),
        'browAvg': bDet.isEmpty
            ? 0.0
            : r3(bDet.fold<double>(0.0, (a, e) => a + e.browTensionIndex) / bn),
        'mouthAvg': bDet.isEmpty
            ? 0.0
            : r3(bDet.fold<double>(0.0, (a, e) => a + e.mouthAperture) / bn),
        'eyeLockPct': bDet.isEmpty ? 0.0 : r1((bEyeLock / bn) * 100.0),
      });
    }

    final summary = <String, dynamic>{
      'engine': 'mediapipe_web_wasm_v1',
      'available': detected.isNotEmpty,
      'sampleCount': _takeSamples.length,
      'takeDurationMs': safeDuration,
      'baselineCalibrated': hasCustomBaseline,
      if (_neutralBaseline != null)
        'personalBaseline': _neutralBaseline!.toJson(),
      'facePresenceRatio': r3(presenceRatio),
      'eyeLineLockPercent': r1(eyeLockPct),
      'longestUnbrokenGazeMs': longestUnbrokenGazeMs,
      'duchenneSmileRatio': r3(duchenneSmileRatio),
      'blinksPerMinute': r1(blinksPerMin),
      'smileRange': <String, double>{
        'min': r3(detected.isEmpty ? 0.0 : smileMin),
        'max': r3(detected.isEmpty ? 0.0 : smileMax),
        'variance': r3(smileVar / n),
      },
      'smileDeltaRange': <String, double>{
        'min': r3(detected.isEmpty ? 0.0 : smileDeltaMin),
        'max': r3(detected.isEmpty ? 0.0 : smileDeltaMax),
        'variance': r3(smileDeltaVar / n),
      },
      'browTensionVariance': r3(browVar / n),
      'browTensionDeltaVariance': r3(browDeltaVar / n),
      'mouthActivityScore': r1(((mouthSum / n) * 100.0).clamp(0.0, 100.0).toDouble()),
      'proximityLeanShift': r3(maxLean),
      'faceScaleLeanInDelta': r3(maxLean),
      'curveballTriggeredAtMs': _curveballTriggeredAtMs,
      'curveballReactionLatencyMs': _curveballReactionLatencyMs,
      'laughBreakDetected': _laughBreakDetected,
      'laughBreakTimestampMs': _laughBreakTimestampMs,
      'epochs': epochs,
      'peakMicroEvents': _peakEvents.take(8).toList(growable: false),
    };

    final fused = _fusedFacialTemplate;
    if (fused != null && detected.isNotEmpty) {
      final double meanYaw =
          detected.fold<double>(0.0, (a, b) => a + b.headYaw) / detected.length;
      final double meanPitch =
          detected.fold<double>(0.0, (a, b) => a + b.headPitch) /
              detected.length;
      final double peakSmile =
          detected.fold<double>(0.0, (a, b) => math.max(a, b.smileProb));
      final double minBrowGap =
          detected.fold<double>(1.0, (a, b) => math.min(a, b.browGapRatio));
      final double maxBrowGap =
          detected.fold<double>(0.0, (a, b) => math.max(a, b.browGapRatio));
      final double browDeltaBest =
          (fused.browGapNorm.mean - minBrowGap).abs() >=
                  (maxBrowGap - fused.browGapNorm.mean).abs()
              ? minBrowGap
              : maxBrowGap;
      final double avgLeftEye = detected.fold<double>(
            0.0,
            (a, b) => a + b.leftEyeOpen,
          ) /
          detected.length;
      final double avgRightEye = detected.fold<double>(
            0.0,
            (a, b) => a + b.rightEyeOpen,
          ) /
          detected.length;
      final double peakJaw =
          detected.fold<double>(0.0, (a, b) => math.max(a, b.mouthAperture));

      final zScores = BiometricFusionEngine.computePoseCompensatedFacialZScores(
        smileProb: peakSmile,
        leftEyeOpen: avgLeftEye,
        rightEyeOpen: avgRightEye,
        browGapRatio: browDeltaBest,
        mouthAperture: peakJaw,
        headYaw: meanYaw,
        headPitch: meanPitch,
        fusedFacial: fused,
      );
      _lastTakeFacialZScores = zScores;
      summary['poseCompensatedZScores'] = zScores.toJson();
      summary['fusedFacialTemplateSlots'] = fused.slotsUsed;
      summary['fusedFacialConfidencePct'] = fused.confidenceScorePct;
    }

    return summary;
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    stopPreTakeProbe();
    stopTake();
    stopCalibration();
    framingStatusNotifier.dispose();
    isActivelyTrackingNotifier.dispose();
    calibrationStatusNotifier.dispose();
    latestFrameSampleNotifier.dispose();
    frameLumaNotifier.dispose();
  }
}
