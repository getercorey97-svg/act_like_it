import 'dart:typed_data';
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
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

/// Web-safe no-op stub matching the exact public API of `FacialTelemetryEngine`.
/// Keeps Vercel Flutter Web builds 100% free of `dart:io` and native ML Kit imports.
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
      guidanceText: 'WEB STUDIO BASELINE READY',
      validSamples: 0,
      progress: 1.0,
    ),
  );

  NeutralFaceBaseline? _neutralBaseline;
  int? _curveballTriggeredAtMs;
  bool _isDisposed = false;

  FacialTelemetryEngine({this.onPeakMomentDetected});

  bool get isSupported => false;
  int get sampleCount => 0;
  int get calibrationSampleCount => 0;
  NeutralFaceBaseline? get activeBaseline => _neutralBaseline;
  bool get hasCustomBaseline => _neutralBaseline?.isCustomCalibrated == true;
  bool get laughBreakDetected => false;
  int? get laughBreakTimestampMs => null;

  void setNeutralBaseline(NeutralFaceBaseline? baseline) {
    if (_isDisposed) return;
    _neutralBaseline = baseline;
  }

  void setStoneFacedMode(bool enabled) {
    // No-op on Flutter Web
  }

  void startCalibration() {
    if (_isDisposed) return;
    calibrationStatusNotifier.value = const CalibrationFrameStatus(
      faceLocked: true,
      guidanceText: 'WEB STUDIO BASELINE READY',
      validSamples: 25,
      progress: 1.0,
    );
  }

  void stopCalibration() {}

  NeutralFaceBaseline computeTrimmedMeanBaseline() {
    return NeutralFaceBaseline.standardDefault(markAsWebReady: true);
  }

  void startTake({int? startEpochMs}) {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = null;
    isActivelyTrackingNotifier.value = false;
  }

  void stopTake() {
    if (_isDisposed) return;
    isActivelyTrackingNotifier.value = false;
  }

  void reset() {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = null;
    framingStatusNotifier.value = FacialFramingStatus.faceLocked;
    isActivelyTrackingNotifier.value = false;
  }

  void markCurveballTriggered(int elapsedMs) {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = elapsedMs < 0 ? 0 : elapsedMs;
  }

  Future<void> analyzeCameraImage(
    hw_cam.CameraImage image,
    hw_cam.CameraDescription camera,
    int elapsedTakeMs,
  ) async {
    // No-op on Flutter Web
  }

  Future<void> analyzeJpegBytes(
    Uint8List bytes,
    int elapsedTakeMs,
  ) async {
    // No-op on Flutter Web
  }

  Future<Map<String, dynamic>> buildTelemetrySummaryJson({
    int takeDurationMs = 30000,
  }) async {
    return <String, dynamic>{
      'engine': 'web_telemetry_stub_v2',
      'available': false,
      'sampleCount': 0,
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
  }
}
