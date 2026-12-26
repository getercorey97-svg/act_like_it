import 'dart:typed_data';
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import '../biometrics/biometric_calibration_models.dart';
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

/// Web & Desktop-safe facial telemetry engine matching the exact public API of
/// `FacialTelemetryEngine` (zero `dart:io` or native ML Kit imports so Flutter
/// 3.50 WASM & Vercel Web builds compile cleanly across Chrome, Safari, Edge,
/// and Firefox).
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
      guidanceText: 'STUDIO WEBCAM BASELINE READY · HOLD NEUTRAL FOR 5s',
      validSamples: 0,
      progress: 0.0,
    ),
  );
  final ValueNotifier<FacialCueSample?> latestFrameSampleNotifier =
      ValueNotifier<FacialCueSample?>(null);
  final ValueNotifier<double> frameLumaNotifier = ValueNotifier<double>(0.55);

  NeutralFaceBaseline? _neutralBaseline;
  FusedFacialSuperTemplate? _fusedFacialTemplate;
  int? _curveballTriggeredAtMs;
  int _webCalibrationTicks = 0;
  int _webTakeFrameCount = 0;
  bool _isDisposed = false;

  FacialTelemetryEngine({this.onPeakMomentDetected});

  bool get isSupported => false;
  bool get isMediaPipeReady => false;
  double? readLiveAudioDb() => null;
  void startStandaloneMicMonitor() {}
  void stopStandaloneMicMonitor() {}
  int get sampleCount => _webTakeFrameCount;
  int get calibrationSampleCount => _webCalibrationTicks;
  NeutralFaceBaseline? get activeBaseline => _neutralBaseline;
  FusedFacialSuperTemplate? get fusedFacialTemplate => _fusedFacialTemplate;
  PoseCompensatedFacialZScores? get lastTakeFacialZScores => null;
  bool get hasCustomBaseline =>
      (_fusedFacialTemplate != null && _fusedFacialTemplate!.slotsUsed > 0) ||
      _neutralBaseline?.isVerifiedHardwareCalibrated == true;
  bool get laughBreakDetected => false;
  int? get laughBreakTimestampMs => null;
  double get latestMouthAperture => 0.0;
  DateTime? get lastMouthMotionAt => null;
  bool get hasRecentMouthActivity => false;
  double get latestFrameLuma => frameLumaNotifier.value;
  bool get isFaceWellLit => true;
  void startPreTakeProbe() {}
  void stopPreTakeProbe() {}

  /// Calibration-aware Stone-Faced No-Laugh smile threshold (100% parity with native/web).
  static double computeStoneFacedBreakThreshold({
    required double restingSmileProb,
    required bool isBiometricCalibrated,
  }) {
    final double uncalibratedMargin = isBiometricCalibrated ? 0.0 : 0.08;
    return (restingSmileProb + 0.45 + uncalibratedMargin)
        .clamp(0.65, 0.95)
        .toDouble();
  }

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
    // Stone-faced visual break detection uses native ML Kit on Android/iOS;
    // Web players remain fairly judged via Gemini multimodal keyframes + audio.
  }

  void startCalibration() {
    if (_isDisposed) return;
    _webCalibrationTicks = 0;
    calibrationStatusNotifier.value = const CalibrationFrameStatus(
      faceLocked: false,
      guidanceText: 'CAMERA FACE TRACKING UNAVAILABLE ON THIS TARGET',
      validSamples: 0,
      progress: 0.0,
    );
  }

  void stopCalibration() {}

  NeutralFaceBaseline computeTrimmedMeanBaseline() {
    return NeutralFaceBaseline.standardDefault();
  }

  void startTake({int? startEpochMs}) {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = null;
    _webTakeFrameCount = 0;
    isActivelyTrackingNotifier.value = true;
  }

  void stopTake() {
    if (_isDisposed) return;
    isActivelyTrackingNotifier.value = false;
  }

  void reset() {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = null;
    _webTakeFrameCount = 0;
    framingStatusNotifier.value = FacialFramingStatus.faceLocked;
    isActivelyTrackingNotifier.value = false;
  }

  void markCurveballTriggered(int elapsedMs) {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = elapsedMs < 0 ? 0 : elapsedMs;
  }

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
    _webTakeFrameCount += 1;
  }

  Future<void> analyzeJpegBytes(
    Uint8List bytes,
    int elapsedTakeMs,
  ) async {
    if (bytes.isNotEmpty) {
      _webTakeFrameCount += 1;
    }
  }

  Future<Map<String, dynamic>> buildTelemetrySummaryJson({
    int takeDurationMs = 30000,
  }) async {
    return <String, dynamic>{
      'engine': 'web_studio_telemetry_v3',
      'available': false,
      'sampleCount': _webTakeFrameCount,
      'takeDurationMs': takeDurationMs < 0 ? 0 : takeDurationMs,
      'baselineCalibrated': hasCustomBaseline,
      if (_neutralBaseline != null)
        'personalBaseline': _neutralBaseline!.toJson(),
      'curveballTriggeredAtMs': _curveballTriggeredAtMs,
      'laughBreakDetected': false,
      'laughBreakTimestampMs': null,
    };
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    framingStatusNotifier.dispose();
    isActivelyTrackingNotifier.dispose();
    calibrationStatusNotifier.dispose();
    latestFrameSampleNotifier.dispose();
    frameLumaNotifier.dispose();
  }
}
