import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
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

/// Top-level isolate function that compresses raw ML Kit FACS-Lite frame samples
/// into a compact (~1.5 KB) baseline-normalized JSON summary payload for Gemini judging.
Map<String, dynamic> _compressFacialTelemetryInIsolate(
  Map<String, dynamic> input,
) {
  final rawSamples = (input['samples'] as List?) ?? const <dynamic>[];
  final rawPeaks = (input['peaks'] as List?) ?? const <dynamic>[];
  final takeDurationMs =
      math.max(1000, ((input['takeDurationMs'] as num?)?.toInt() ?? 30000));
  final blinkCount = (input['blinkCount'] as num?)?.toInt() ?? 0;
  final curveballLatencyMs =
      (input['curveballReactionLatencyMs'] as num?)?.toInt();
  final curveballTriggeredAtMs =
      (input['curveballTriggeredAtMs'] as num?)?.toInt();
  final baselineCalibrated = input['baselineCalibrated'] == true;
  final personalBaseline = input['personalBaseline'] is Map
      ? Map<String, dynamic>.from(input['personalBaseline'] as Map)
      : null;
  final laughBreakDetected = input['laughBreakDetected'] == true;
  final laughBreakTimestampMs =
      (input['laughBreakTimestampMs'] as num?)?.toInt();

  final baseYaw =
      ((personalBaseline?['restingHeadYaw'] as num?)?.toDouble() ?? 0.0);
  final basePitch =
      ((personalBaseline?['restingHeadPitch'] as num?)?.toDouble() ?? 0.0);

  if (rawSamples.isEmpty) {
    return <String, dynamic>{
      'engine': 'mlkit_facs_lite_v2',
      'available': false,
      'sampleCount': 0,
      'takeDurationMs': takeDurationMs,
      'baselineCalibrated': baselineCalibrated,
      if (personalBaseline != null) 'personalBaseline': personalBaseline,
      'facePresenceRatio': 0.0,
      'eyeLineLockPercent': 0.0,
      'blinksPerMinute': 0.0,
      'smileRange': <String, double>{'min': 0.0, 'max': 0.0, 'variance': 0.0},
      'smileDeltaRange': <String, double>{
        'min': 0.0,
        'max': 0.0,
        'variance': 0.0,
      },
      'browTensionVariance': 0.0,
      'browTensionDeltaVariance': 0.0,
      'mouthActivityScore': 0.0,
      'proximityLeanShift': 0.0,
      'curveballTriggeredAtMs': curveballTriggeredAtMs,
      'curveballReactionLatencyMs': curveballLatencyMs,
      'laughBreakDetected': laughBreakDetected,
      'laughBreakTimestampMs': laughBreakTimestampMs,
      'epochs': const <Map<String, dynamic>>[],
      'peakMicroEvents': const <Map<String, dynamic>>[],
    };
  }

  double round3(double v) => double.parse(v.toStringAsFixed(3));
  double round1(double v) => double.parse(v.toStringAsFixed(1));

  final int totalSamples = rawSamples.length;
  int detectedCount = 0;
  int eyeLockCount = 0;
  int longestUnbrokenGazeMs = 0;
  int? gazeRunStartMs;
  int duchenneSmileFrames = 0;

  double smileMin = 1.0;
  double smileMax = 0.0;
  double smileSum = 0.0;
  double smileSqSum = 0.0;

  double smileDeltaMin = 1.0;
  double smileDeltaMax = -1.0;
  double smileDeltaSum = 0.0;
  double smileDeltaSqSum = 0.0;

  double browSum = 0.0;
  double browSqSum = 0.0;

  double browDeltaSum = 0.0;
  double browDeltaSqSum = 0.0;

  double mouthSum = 0.0;
  double mouthSqSum = 0.0;
  int mouthActiveFrames = 0;

  double scaleMin = 1.0;
  double scaleMax = 0.0;
  double maxAbsLeanDelta = 0.0;

  // 3-second epoch buckets (0-3s, 3-6s, ..., 27-30s)
  final Map<int, List<Map<String, dynamic>>> buckets =
      <int, List<Map<String, dynamic>>>{};

  for (final dynamic raw in rawSamples) {
    if (raw is! Map) continue;
    final sample = Map<String, dynamic>.from(raw);
    final elapsedMs = (sample['elapsedMs'] as num?)?.toInt() ?? 0;
    final int bucketIdx = (elapsedMs ~/ 3000).clamp(0, 19).toInt();
    buckets.putIfAbsent(bucketIdx, () => <Map<String, dynamic>>[]).add(sample);

    final detected = sample['faceDetected'] == true;
    if (!detected) {
      gazeRunStartMs = null;
      continue;
    }
    detectedCount += 1;

    final relYaw =
        (((sample['headYaw'] as num?)?.toDouble() ?? 0.0) - baseYaw).abs();
    final relPitch =
        (((sample['headPitch'] as num?)?.toDouble() ?? 0.0) - basePitch).abs();
    if (relYaw < 15.0 && relPitch < 15.0) {
      eyeLockCount += 1;
      gazeRunStartMs ??= elapsedMs;
      final runMs = elapsedMs - gazeRunStartMs;
      if (runMs > longestUnbrokenGazeMs) longestUnbrokenGazeMs = runMs;
    } else {
      gazeRunStartMs = null;
    }

    final double smile = ((sample['smileProb'] as num?)?.toDouble() ?? 0.0)
        .clamp(0.0, 1.0)
        .toDouble();
    final double avgEyeOpen =
        ((((sample['leftEyeOpen'] as num?)?.toDouble() ?? 0.9) +
                    ((sample['rightEyeOpen'] as num?)?.toDouble() ?? 0.9)) *
                0.5)
            .clamp(0.0, 1.0)
            .toDouble();
    if (smile >= 0.45 && avgEyeOpen <= 0.88) {
      duchenneSmileFrames += 1;
    }
    if (smile < smileMin) smileMin = smile;
    if (smile > smileMax) smileMax = smile;
    smileSum += smile;
    smileSqSum += smile * smile;

    final double sDelta = ((sample['smileDelta'] as num?)?.toDouble() ?? 0.0)
        .clamp(-1.0, 1.0)
        .toDouble();
    if (sDelta < smileDeltaMin) smileDeltaMin = sDelta;
    if (sDelta > smileDeltaMax) smileDeltaMax = sDelta;
    smileDeltaSum += sDelta;
    smileDeltaSqSum += sDelta * sDelta;

    final double brow =
        ((sample['browTensionIndex'] as num?)?.toDouble() ?? 0.5)
            .clamp(0.0, 1.0)
            .toDouble();
    browSum += brow;
    browSqSum += brow * brow;

    final double bDelta =
        ((sample['browTensionDelta'] as num?)?.toDouble() ?? 0.0)
            .clamp(-1.0, 1.0)
            .toDouble();
    browDeltaSum += bDelta;
    browDeltaSqSum += bDelta * bDelta;

    final double mouth = ((sample['mouthAperture'] as num?)?.toDouble() ?? 0.0)
        .clamp(0.0, 1.0)
        .toDouble();
    final double mouthDelta =
        ((sample['mouthApertureDelta'] as num?)?.toDouble() ?? mouth)
            .clamp(-1.0, 1.0)
            .toDouble();
    mouthSum += mouth;
    mouthSqSum += mouth * mouth;
    if (mouth >= 0.085 || mouthDelta >= 0.055) {
      mouthActiveFrames += 1;
    }

    final double scale =
        ((sample['faceScaleRatio'] as num?)?.toDouble() ?? 0.0)
            .clamp(0.0, 1.0)
            .toDouble();
    if (scale < scaleMin) scaleMin = scale;
    if (scale > scaleMax) scaleMax = scale;

    final leanDelta =
        ((sample['proximityLeanDelta'] as num?)?.toDouble() ?? 0.0).abs();
    if (leanDelta > maxAbsLeanDelta) maxAbsLeanDelta = leanDelta;
  }

  final double facePresenceRatio =
      (detectedCount / math.max(1, totalSamples)).clamp(0.0, 1.0).toDouble();
  final double eyeLineLockPercent = detectedCount == 0
      ? 0.0
      : ((eyeLockCount / detectedCount) * 100.0).clamp(0.0, 100.0).toDouble();

  final durationMinutes = math.max(takeDurationMs / 60000.0, 1.0 / 60.0);
  final double blinksPerMinute =
      (blinkCount / durationMinutes).clamp(0.0, 120.0).toDouble();

  double smileVariance = 0.0;
  double smileDeltaVariance = 0.0;
  double browVariance = 0.0;
  double browDeltaVariance = 0.0;
  double mouthActivityScore = 0.0;
  double proximityLeanShift = 0.0;

  if (detectedCount > 0) {
    final smileMean = smileSum / detectedCount;
    smileVariance =
        math.max(0.0, (smileSqSum / detectedCount) - (smileMean * smileMean));

    final smileDeltaMean = smileDeltaSum / detectedCount;
    smileDeltaVariance = math.max(
      0.0,
      (smileDeltaSqSum / detectedCount) - (smileDeltaMean * smileDeltaMean),
    );

    final browMean = browSum / detectedCount;
    browVariance =
        math.max(0.0, (browSqSum / detectedCount) - (browMean * browMean));

    final browDeltaMean = browDeltaSum / detectedCount;
    browDeltaVariance = math.max(
      0.0,
      (browDeltaSqSum / detectedCount) - (browDeltaMean * browDeltaMean),
    );

    final mouthMean = mouthSum / detectedCount;
    final mouthVar =
        math.max(0.0, (mouthSqSum / detectedCount) - (mouthMean * mouthMean));
    final activeMouthRatio = mouthActiveFrames / detectedCount;
    mouthActivityScore =
        ((activeMouthRatio * 68.0) + (math.sqrt(mouthVar) * 165.0))
            .clamp(0.0, 100.0)
            .toDouble();

    proximityLeanShift =
        math.max(math.max(0.0, scaleMax - scaleMin), maxAbsLeanDelta);
  } else {
    smileMin = 0.0;
    smileMax = 0.0;
    smileDeltaMin = 0.0;
    smileDeltaMax = 0.0;
  }

  final sortedBucketKeys = buckets.keys.toList()..sort();
  final epochs = <Map<String, dynamic>>[];
  for (final key in sortedBucketKeys.take(10)) {
    final list = buckets[key]!;
    int bDetected = 0;
    int bEyeLock = 0;
    double bSmile = 0.0;
    double bSmileDelta = 0.0;
    double bBrow = 0.0;
    double bMouth = 0.0;
    for (final s in list) {
      if (s['faceDetected'] == true) {
        bDetected += 1;
        final yaw =
            (((s['headYaw'] as num?)?.toDouble() ?? 0.0) - baseYaw).abs();
        final pitch =
            (((s['headPitch'] as num?)?.toDouble() ?? 0.0) - basePitch).abs();
        if (yaw < 15.0 && pitch < 15.0) bEyeLock += 1;
        bSmile += ((s['smileProb'] as num?)?.toDouble() ?? 0.0);
        bSmileDelta += ((s['smileDelta'] as num?)?.toDouble() ?? 0.0);
        bBrow += ((s['browTensionIndex'] as num?)?.toDouble() ?? 0.5);
        bMouth += ((s['mouthAperture'] as num?)?.toDouble() ?? 0.0);
      }
    }
    final startS = key * 3;
    final endS = startS + 3;
    epochs.add(<String, dynamic>{
      'window': '${startS}s-${endS}s',
      'facePct': round1((bDetected / math.max(1, list.length)) * 100.0),
      'smileAvg': bDetected == 0 ? 0.0 : round3(bSmile / bDetected),
      'smileDeltaAvg': bDetected == 0 ? 0.0 : round3(bSmileDelta / bDetected),
      'browAvg': bDetected == 0 ? 0.0 : round3(bBrow / bDetected),
      'mouthAvg': bDetected == 0 ? 0.0 : round3(bMouth / bDetected),
      'eyeLockPct':
          bDetected == 0 ? 0.0 : round1((bEyeLock / bDetected) * 100.0),
    });
  }

  final peakMicroEvents = rawPeaks
      .whereType<Map>()
      .take(6)
      .map((p) => Map<String, dynamic>.from(p))
      .toList();

  return <String, dynamic>{
    'engine': 'mlkit_facs_lite_v2',
    'available': true,
    'sampleCount': totalSamples,
    'takeDurationMs': takeDurationMs,
    'baselineCalibrated': baselineCalibrated,
    if (personalBaseline != null) 'personalBaseline': personalBaseline,
    'facePresenceRatio': round3(facePresenceRatio),
    'eyeLineLockPercent': round1(eyeLineLockPercent),
    'longestUnbrokenGazeMs': longestUnbrokenGazeMs,
    'duchenneSmileRatio': round3(
      detectedCount == 0 ? 0.0 : (duchenneSmileFrames / detectedCount),
    ),
    'blinksPerMinute': round1(blinksPerMinute),
    'smileRange': <String, double>{
      'min': round3(smileMin),
      'max': round3(smileMax),
      'variance': round3(smileVariance),
    },
    'smileDeltaRange': <String, double>{
      'min': round3(smileDeltaMin),
      'max': round3(smileDeltaMax),
      'variance': round3(smileDeltaVariance),
    },
    'browTensionVariance': round3(browVariance),
    'browTensionDeltaVariance': round3(browDeltaVariance),
    'mouthActivityScore': round1(mouthActivityScore),
    'proximityLeanShift': round3(proximityLeanShift),
    'faceScaleLeanInDelta': round3(proximityLeanShift),
    'curveballTriggeredAtMs': curveballTriggeredAtMs,
    'curveballReactionLatencyMs': curveballLatencyMs,
    'laughBreakDetected': laughBreakDetected,
    'laughBreakTimestampMs': laughBreakTimestampMs,
    'epochs': epochs,
    'peakMicroEvents': peakMicroEvents,
  };
}

/// Invisible, 100% on-device Google ML Kit FACS-Lite background telemetry engine.
///
/// Supports BOTH:
/// - **Calibration Mode**: 5-second Dressing Room Neutral Face Baseline scan
///   computing trimmed-mean resting facial vectors (dropping top/bottom 10% outliers).
/// - **Performance Mode**: Silent ~5-6 FPS (180ms throttled) delta-from-baseline
///   FACS-Lite cue extraction + Stone-Faced No-Laugh Break detection at $0 cloud cost.
class FacialTelemetryEngine {
  static const int _kMinCameraFrameIntervalMs = 250;
  static const int _kMinJpegFrameIntervalMs = 360;
  static const int _kMaxPeakTriggers = 5;
  static const int _kMinPeakSpacingMs = 2800;
  static const int _kTargetCalibrationSamples = 24;

  PeakMomentCallback? onPeakMomentDetected;

  final ValueNotifier<FacialFramingStatus> framingStatusNotifier =
      ValueNotifier<FacialFramingStatus>(FacialFramingStatus.searching);
  final ValueNotifier<bool> isActivelyTrackingNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<CalibrationFrameStatus> calibrationStatusNotifier =
      ValueNotifier<CalibrationFrameStatus>(
    const CalibrationFrameStatus(
      faceLocked: false,
      guidanceText: 'ALIGN YOUR FACE IN THE MIRROR',
      validSamples: 0,
      progress: 0.0,
    ),
  );
  final ValueNotifier<FacialCueSample?> latestFrameSampleNotifier =
      ValueNotifier<FacialCueSample?>(null);
  final ValueNotifier<double> frameLumaNotifier = ValueNotifier<double>(0.55);

  late final FaceDetector _faceDetector;
  final List<FacialCueSample> _samples = <FacialCueSample>[];
  final List<FacialCueSample> _calibrationSamples = <FacialCueSample>[];
  final List<FacialCueSample> _calibrationRollingWindow = <FacialCueSample>[];
  final List<Map<String, dynamic>> _peakMicroEvents = <Map<String, dynamic>>[];

  NeutralFaceBaseline? _neutralBaseline;
  FusedFacialSuperTemplate? _fusedFacialTemplate;
  PoseCompensatedFacialZScores? _lastTakeFacialZScores;
  bool _stoneFacedMode = false;
  int _consecutiveLaughFrames = 0;
  bool _laughBreakDetected = false;
  int? _laughBreakTimestampMs;

  /// Calibration-aware Stone-Faced No-Laugh smile threshold.
  /// Uncalibrated actors receive an extra `+0.08` forgiveness margin so natural
  /// resting smiles are never falsely penalized without a personal baseline.
  static double computeStoneFacedBreakThreshold({
    required double restingSmileProb,
    required bool isBiometricCalibrated,
  }) {
    final double uncalibratedMargin = isBiometricCalibrated ? 0.0 : 0.08;
    return (restingSmileProb + 0.45 + uncalibratedMargin)
        .clamp(0.65, 0.95)
        .toDouble();
  }

  bool _isAnalyzingFrame = false;
  bool _isRecordingTake = false;
  bool _isCalibrating = false;
  bool _isDisposed = false;

  int _lastProcessedEpochMs = 0;
  int _takeStartEpochMs = 0;
  int _lastPeakElapsedMs = -_kMinPeakSpacingMs;

  // Blink tracking state
  bool _wasEyeOpen = true;
  int _blinkCount = 0;

  // Curveball reaction latency tracking state
  int? _curveballTriggeredAtMs;
  int? _curveballReactionLatencyMs;
  FacialCueSample? _curveballBaselineSample;
  FacialCueSample? _previousDetectedSample;

  // Live mouth-aperture cadence tracking for VoiceTeleprompterAligner silence fusion
  double _latestMouthAperture = 0.0;
  DateTime? _lastMouthMotionAt;

  FacialTelemetryEngine({this.onPeakMomentDetected}) {
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        enableClassification: true,
        enableLandmarks: true,
        enableContours: true,
        enableTracking: true,
        minFaceSize: 0.15,
      ),
    );
  }

  bool get isSupported => !kIsWeb;
  bool get isMediaPipeReady => false;
  double? readLiveAudioDb() => null;
  void startStandaloneMicMonitor() {}
  void stopStandaloneMicMonitor() {}
  int get sampleCount => _samples.length;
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

  void startPreTakeProbe() {}
  void stopPreTakeProbe() {}

  NeutralFaceBaseline get _effectiveBaseline =>
      _neutralBaseline ?? const NeutralFaceBaseline();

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
    if (_isDisposed) return;
    _stoneFacedMode = enabled;
  }

  void startCalibration() {
    if (_isDisposed) return;
    _calibrationSamples.clear();
    _calibrationRollingWindow.clear();
    _isRecordingTake = false;
    _isCalibrating = true;
    calibrationStatusNotifier.value = const CalibrationFrameStatus(
      faceLocked: false,
      guidanceText: 'ALIGN YOUR FACE IN THE MIRROR',
      validSamples: 0,
      progress: 0.0,
    );
  }

  void stopCalibration() {
    if (_isDisposed) return;
    _isCalibrating = false;
  }

  /// Computes a trimmed-mean `NeutralFaceBaseline` from collected calibration
  /// samples (dropping the top & bottom 10% outlier frames per metric).
  /// Returns an uncalibrated default baseline if 0 valid neutral samples exist.
  NeutralFaceBaseline computeTrimmedMeanBaseline() {
    if (_calibrationSamples.isEmpty) {
      return NeutralFaceBaseline.standardDefault();
    }

    double trimmedMean(List<double> values, double fallback) {
      if (values.isEmpty) return fallback;
      final sorted = List<double>.of(values)..sort();
      if (sorted.isEmpty) return fallback;
      final trim = (sorted.length * 0.10).floor();
      final int start =
          trim.clamp(0, math.max(0, sorted.length - 1)).toInt();
      final int end =
          (sorted.length - trim).clamp(start + 1, sorted.length).toInt();
      double sum = 0.0;
      for (int i = start; i < end; i++) {
        sum += sorted[i];
      }
      return sum / math.max(1, end - start);
    }

    double stdDevOf(List<double> values) {
      if (values.length < 2) return 0.0;
      final double mean =
          values.fold<double>(0.0, (a, b) => a + b) / values.length;
      final double sq = values.fold<double>(0.0, (a, b) {
        final d = b - mean;
        return a + (d * d);
      });
      return math.sqrt(sq / values.length);
    }

    final double smileSd =
        stdDevOf(_calibrationSamples.map((s) => s.smileProb).toList());
    final double browSd =
        stdDevOf(_calibrationSamples.map((s) => s.browGapRatio).toList());
    final double yawMeanAbs = _calibrationSamples
            .map((s) => s.headYaw.abs())
            .fold<double>(0.0, (a, b) => a + b) /
        math.max(1, _calibrationSamples.length);
    final double sampleScore =
        (_calibrationSamples.length / _kTargetCalibrationSamples)
            .clamp(0.0, 1.0)
            .toDouble();
    final double stabilityScore =
        (1.0 - (((smileSd + browSd) * 0.5) / 0.12)).clamp(0.0, 1.0).toDouble();
    final double poseScore =
        (1.0 - (yawMeanAbs / 20.0)).clamp(0.0, 1.0).toDouble();
    final double qualityScore =
        ((sampleScore * 0.45) + (stabilityScore * 0.35) + (poseScore * 0.20))
            .clamp(0.15, 1.0)
            .toDouble();

    return NeutralFaceBaseline(
      restingSmileProb: trimmedMean(
        _calibrationSamples.map((s) => s.smileProb).toList(),
        0.08,
      ).clamp(0.0, 1.0).toDouble(),
      restingLeftEyeOpen: trimmedMean(
        _calibrationSamples.map((s) => s.leftEyeOpen).toList(),
        0.90,
      ).clamp(0.2, 1.0).toDouble(),
      restingRightEyeOpen: trimmedMean(
        _calibrationSamples.map((s) => s.rightEyeOpen).toList(),
        0.90,
      ).clamp(0.2, 1.0).toDouble(),
      restingBrowGap: trimmedMean(
        _calibrationSamples.map((s) => s.browGapRatio).toList(),
        0.32,
      ).clamp(0.10, 0.75).toDouble(),
      restingMouthAperture: trimmedMean(
        _calibrationSamples.map((s) => s.mouthAperture).toList(),
        0.04,
      ).clamp(0.0, 0.50).toDouble(),
      restingHeadPitch: trimmedMean(
        _calibrationSamples.map((s) => s.headPitch).toList(),
        0.0,
      ).clamp(-35.0, 35.0).toDouble(),
      restingHeadYaw: trimmedMean(
        _calibrationSamples.map((s) => s.headYaw).toList(),
        0.0,
      ).clamp(-35.0, 35.0).toDouble(),
      restingHeadRoll: trimmedMean(
        _calibrationSamples.map((s) => s.headRoll).toList(),
        0.0,
      ).clamp(-35.0, 35.0).toDouble(),
      restingFaceWidthRatio: trimmedMean(
        _calibrationSamples.map((s) => s.faceWidthRatio).toList(),
        0.42,
      ).clamp(0.10, 0.90).toDouble(),
      calibratedAtIso: DateTime.now().toUtc().toIso8601String(),
      sampleCount: _calibrationSamples.length,
      isCustomCalibrated: true,
      calibrationQualityScore: qualityScore,
    );
  }

  void startTake({int? startEpochMs}) {
    if (_isDisposed) return;
    _samples.clear();
    _peakMicroEvents.clear();
    _blinkCount = 0;
    _wasEyeOpen = true;
    _consecutiveLaughFrames = 0;
    _laughBreakDetected = false;
    _laughBreakTimestampMs = null;
    _curveballTriggeredAtMs = null;
    _curveballReactionLatencyMs = null;
    _curveballBaselineSample = null;
    _previousDetectedSample = null;
    _lastPeakElapsedMs = -_kMinPeakSpacingMs;
    _takeStartEpochMs = startEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    _isCalibrating = false;
    _isRecordingTake = true;
    isActivelyTrackingNotifier.value = true;
  }

  void stopTake() {
    if (_isDisposed) return;
    _isRecordingTake = false;
    isActivelyTrackingNotifier.value = false;
  }

  void reset() {
    if (_isDisposed) return;
    _samples.clear();
    _calibrationSamples.clear();
    _calibrationRollingWindow.clear();
    _peakMicroEvents.clear();
    _blinkCount = 0;
    _wasEyeOpen = true;
    _consecutiveLaughFrames = 0;
    _laughBreakDetected = false;
    _laughBreakTimestampMs = null;
    _curveballTriggeredAtMs = null;
    _curveballReactionLatencyMs = null;
    _curveballBaselineSample = null;
    _previousDetectedSample = null;
    _lastPeakElapsedMs = -_kMinPeakSpacingMs;
    _isRecordingTake = false;
    _isCalibrating = false;
    framingStatusNotifier.value = FacialFramingStatus.searching;
    isActivelyTrackingNotifier.value = false;
  }

  void markCurveballTriggered(int elapsedMs) {
    if (_isDisposed) return;
    _curveballTriggeredAtMs = elapsedMs < 0 ? 0 : elapsedMs;
    _curveballReactionLatencyMs = null;
    _curveballBaselineSample = _previousDetectedSample;
  }

  /// Flags the closing steady expression frame during Beat 4 (`1.75s` Final Look
  /// Hold) so the Peak-Delta keyframe selector captures a razor-sharp hero hold.
  void markFinalLookHoldWindow(int elapsedMs) {
    if (_isDisposed) return;
    final int safeMs = elapsedMs < 0 ? 0 : elapsedMs;
    onPeakMomentDetected?.call(safeMs, 'final_look_hold');
  }

  /// Processes a raw live `CameraImage` from `CameraController.startImageStream`
  /// or `startVideoRecording(onAvailable: ...)` with strict non-reentrant mutex
  /// & 250ms (<= 4 FPS) throttle checked BEFORE any byte copy so CameraX's
  /// ImageProxy buffer pool never starves or deadlocks.
  Future<void> analyzeCameraImage(
    hw_cam.CameraImage image,
    hw_cam.CameraDescription camera,
    int elapsedTakeMs,
  ) async {
    if (kIsWeb || _isDisposed || _isAnalyzingFrame) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastProcessedEpochMs < _kMinCameraFrameIntervalMs) {
      return;
    }

    _isAnalyzingFrame = true;
    _lastProcessedEpochMs = nowMs;

    try {
      final double sampledLuma = _estimateCameraImageLuma(image);
      if (sampledLuma.isFinite) {
        frameLumaNotifier.value = sampledLuma.clamp(0.0, 1.0).toDouble();
      }
      final inputImage = await _cameraImageToInputImage(image, camera);
      if (inputImage == null || _isDisposed) return;

      final faces = await _faceDetector
          .processImage(inputImage)
          .timeout(const Duration(milliseconds: 900));
      if (_isDisposed) return;

      final effectiveElapsedMs = elapsedTakeMs >= 0
          ? elapsedTakeMs
          : (_takeStartEpochMs > 0 ? math.max(0, nowMs - _takeStartEpochMs) : 0);

      // Adjust logical image dimensions ONLY on Android when sensor rotation is
      // 90/270 deg. On iOS, AVFoundation already delivers pre-oriented portrait
      // BGRA8888 frames, so swapping width/height on iOS distorts framing math.
      final bool isRotated90Or270 =
          defaultTargetPlatform == TargetPlatform.android &&
              (camera.sensorOrientation == 90 ||
                  camera.sensorOrientation == 270);
      final double logicalW =
          (isRotated90Or270 ? image.height : image.width).toDouble();
      final double logicalH =
          (isRotated90Or270 ? image.width : image.height).toDouble();

      _ingestDetectedFaces(
        faces: faces,
        imageWidth: logicalW,
        imageHeight: logicalH,
        elapsedTakeMs: effectiveElapsedMs,
      );
    } catch (_) {
      // Never propagate frame-level ML Kit errors or timeouts into the UI or camera pipeline.
    } finally {
      _isAnalyzingFrame = false;
    }
  }

  /// Processes throttled JPEG frame bytes (used when LiveKit retains exclusive
  /// Android camera hardware ownership during active remote multiplayer rooms).
  Future<void> analyzeJpegBytes(
    Uint8List bytes,
    int elapsedTakeMs,
  ) async {
    if (kIsWeb || _isDisposed || _isAnalyzingFrame || bytes.isEmpty) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastProcessedEpochMs < _kMinJpegFrameIntervalMs) {
      return;
    }

    _isAnalyzingFrame = true;
    _lastProcessedEpochMs = nowMs;

    File? tempFile;
    try {
      final tmpPath =
          '${Directory.systemTemp.path}/act_like_it_cue_${DateTime.now().microsecondsSinceEpoch}.jpg';
      tempFile = File(tmpPath);
      await tempFile.writeAsBytes(bytes, flush: false);
      if (_isDisposed) return;

      final inputImage = InputImage.fromFilePath(tempFile.path);
      final faces = await _faceDetector
          .processImage(inputImage)
          .timeout(const Duration(milliseconds: 900));
      if (_isDisposed) return;

      final dims = _readJpegDimensions(bytes);
      final effectiveElapsedMs = elapsedTakeMs >= 0
          ? elapsedTakeMs
          : (_takeStartEpochMs > 0 ? math.max(0, nowMs - _takeStartEpochMs) : 0);

      _ingestDetectedFaces(
        faces: faces,
        imageWidth: dims.$1.toDouble(),
        imageHeight: dims.$2.toDouble(),
        elapsedTakeMs: effectiveElapsedMs,
      );
    } catch (_) {
      // Non-fatal: silently skip corrupted/interrupted WebRTC frame capture.
    } finally {
      try {
        if (tempFile != null && tempFile.existsSync()) {
          await tempFile.delete();
        }
      } catch (_) {}
      _isAnalyzingFrame = false;
    }
  }

  /// O(64) strided luma estimator (`0.0..1.0`) directly on the camera Y/BGRA plane
  /// for the 2-second pre-take `[● FACE LIT]` lighting check (< 0.05 ms/frame).
  double _estimateCameraImageLuma(hw_cam.CameraImage image) {
    if (image.planes.isEmpty) return frameLumaNotifier.value;
    final bytes = image.planes.first.bytes;
    if (bytes.isEmpty) return frameLumaNotifier.value;
    final bool isBgra = defaultTargetPlatform == TargetPlatform.iOS ||
        image.format.group == hw_cam.ImageFormatGroup.bgra8888;
    if (isBgra) {
      final int pixelCount = bytes.length ~/ 4;
      if (pixelCount <= 0) return frameLumaNotifier.value;
      final int step = math.max(1, pixelCount ~/ 64);
      double sum = 0.0;
      int samples = 0;
      for (int p = 0; p < pixelCount && samples < 64; p += step) {
        final int idx = p * 4;
        if (idx + 2 >= bytes.length) break;
        final double b = bytes[idx].toDouble();
        final double g = bytes[idx + 1].toDouble();
        final double r = bytes[idx + 2].toDouble();
        sum += (0.299 * r) + (0.587 * g) + (0.114 * b);
        samples++;
      }
      if (samples == 0) return frameLumaNotifier.value;
      return ((sum / samples) / 255.0).clamp(0.0, 1.0).toDouble();
    }
    final int yPixelLimit =
        math.min(bytes.length, math.max(1, image.width * image.height));
    final int step = math.max(1, yPixelLimit ~/ 64);
    double sum = 0.0;
    int samples = 0;
    for (int i = 0; i < yPixelLimit && samples < 64; i += step) {
      sum += bytes[i].toDouble();
      samples++;
    }
    if (samples == 0) return frameLumaNotifier.value;
    return ((sum / samples) / 255.0).clamp(0.0, 1.0).toDouble();
  }

  /// Converts a `CameraImage` to ML Kit `InputImage`, explicitly handling the
  /// Android `camera_android_camerax` 0.7.6+2 NV21 quirk where Dart reports
  /// `ImageFormatGroup.yuv420` even though CameraX delivers NV21 bytes.
  /// Heavy 3-plane YUV420 -> NV21 conversion is offloaded to `compute()`.
  Future<InputImage?> _cameraImageToInputImage(
    hw_cam.CameraImage image,
    hw_cam.CameraDescription camera,
  ) async {
    if (image.planes.isEmpty || image.width <= 0 || image.height <= 0) {
      return null;
    }

    final rotation = _mapSensorOrientationToRotation(camera.sensorOrientation);
    final size = Size(image.width.toDouble(), image.height.toDouble());

    // CRITICAL Android CameraX NV21 Quirk Guard:
    // On Android, `camera_android_camerax` initialized with `ImageFormatGroup.nv21`
    // streams packed NV21 bytes in `planes.first.bytes` while Dart still reports
    // `image.format.group == ImageFormatGroup.yuv420`. Pass `InputImageFormat.nv21`
    // directly whenever plane 0 is single-plane or already holds full NV21 bytes.
    if (defaultTargetPlatform == TargetPlatform.android) {
      final expectedNv21MinBytes = (image.width * image.height * 3) ~/ 2;
      if (image.planes.length == 1 ||
          image.format.group == hw_cam.ImageFormatGroup.nv21 ||
          image.planes.first.bytes.length >= expectedNv21MinBytes) {
        final int firstPlaneStride = image.planes.first.bytesPerRow;
        Uint8List bytes;
        int effectiveBytesPerRow = firstPlaneStride;
        if (image.planes.length == 1 ||
            image.planes.first.bytes.length >= expectedNv21MinBytes) {
          if (firstPlaneStride > image.width) {
            bytes = await compute<Map<String, dynamic>, Uint8List>(
              _stripNv21RowStridePaddingInIsolate,
              <String, dynamic>{
                'bytes': Uint8List.fromList(image.planes.first.bytes),
                'width': image.width,
                'height': image.height,
                'bytesPerRow': firstPlaneStride,
              },
            );
            effectiveBytesPerRow = image.width;
          } else {
            bytes = image.planes.first.bytes;
          }
        } else {
          final buffer = WriteBuffer();
          for (final plane in image.planes) {
            buffer.putUint8List(plane.bytes);
          }
          bytes = buffer.done().buffer.asUint8List();
        }
        return InputImage.fromBytes(
          bytes: bytes,
          metadata: InputImageMetadata(
            size: size,
            rotation: rotation,
            format: InputImageFormat.nv21,
            bytesPerRow: effectiveBytesPerRow,
          ),
        );
      }

      if (image.planes.length >= 3) {
        final yPlane = image.planes[0];
        final uPlane = image.planes[1];
        final vPlane = image.planes[2];
        final Uint8List nv21Bytes = await compute<Map<String, dynamic>, Uint8List>(
          _convertYuv420PlanesToNv21Isolate,
          <String, dynamic>{
            'width': image.width,
            'height': image.height,
            'yBytes': Uint8List.fromList(yPlane.bytes),
            'uBytes': Uint8List.fromList(uPlane.bytes),
            'vBytes': Uint8List.fromList(vPlane.bytes),
            'yRowStride': yPlane.bytesPerRow,
            'uRowStride': uPlane.bytesPerRow,
            'vRowStride': vPlane.bytesPerRow,
            'uPixelStride': uPlane.bytesPerPixel ?? 1,
            'vPixelStride': vPlane.bytesPerPixel ?? 1,
          },
        );
        return InputImage.fromBytes(
          bytes: nv21Bytes,
          metadata: InputImageMetadata(
            size: size,
            rotation: rotation,
            format: InputImageFormat.nv21,
            bytesPerRow: image.width,
          ),
        );
      }
    }

    // iOS BGRA8888 native path: AVFoundation already delivers upright buffers,
    // so iOS MUST pass InputImageRotation.rotation0deg to prevent 90-deg
    // rotated bounding boxes and zero-face detection failures on iPhone/iPad.
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        image.format.group == hw_cam.ImageFormatGroup.bgra8888) {
      return InputImage.fromBytes(
        bytes: image.planes.first.bytes,
        metadata: InputImageMetadata(
          size: size,
          rotation: defaultTargetPlatform == TargetPlatform.iOS
              ? InputImageRotation.rotation0deg
              : rotation,
          format: InputImageFormat.bgra8888,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );
    }

    // Best-effort fallback using raw format value
    final fallbackFormat = InputImageFormatValue.fromRawValue(image.format.raw);
    if (fallbackFormat == null) return null;
    final buffer = WriteBuffer();
    for (final plane in image.planes) {
      buffer.putUint8List(plane.bytes);
    }
    return InputImage.fromBytes(
      bytes: buffer.done().buffer.asUint8List(),
      metadata: InputImageMetadata(
        size: size,
        rotation: rotation,
        format: fallbackFormat,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  // YUV420 -> NV21 packing moved to top-level `_convertYuv420PlanesToNv21Isolate`
  // so 1080p frames never stall the Flutter UI isolate.

  InputImageRotation _mapSensorOrientationToRotation(int sensorOrientation) {
    switch (sensorOrientation) {
      case 90:
        return InputImageRotation.rotation90deg;
      case 180:
        return InputImageRotation.rotation180deg;
      case 270:
        return InputImageRotation.rotation270deg;
      default:
        return InputImageRotation.rotation0deg;
    }
  }

  (int, int) _readJpegDimensions(Uint8List bytes) {
    try {
      if (bytes.length > 10 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
        int i = 2;
        while (i + 9 < bytes.length) {
          if (bytes[i] != 0xFF) {
            i++;
            continue;
          }
          final marker = bytes[i + 1];
          if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
            final h = (bytes[i + 5] << 8) | bytes[i + 6];
            final w = (bytes[i + 7] << 8) | bytes[i + 8];
            if (w > 0 && h > 0) return (w, h);
          }
          if (marker == 0xD9 || marker == 0xDA) break;
          final segLen = (bytes[i + 2] << 8) | bytes[i + 3];
          if (segLen < 2) break;
          i += 2 + segLen;
        }
      }
    } catch (_) {}
    return (720, 1280);
  }

  void _ingestDetectedFaces({
    required List<Face> faces,
    required double imageWidth,
    required double imageHeight,
    required int elapsedTakeMs,
  }) {
    final safeW = math.max(1.0, imageWidth);
    final safeH = math.max(1.0, imageHeight);

    if (faces.isEmpty) {
      framingStatusNotifier.value = FacialFramingStatus.searching;
      if (_isCalibrating) {
        calibrationStatusNotifier.value = CalibrationFrameStatus(
          faceLocked: false,
          guidanceText: 'ALIGN YOUR FACE IN THE MIRROR',
          validSamples: _calibrationSamples.length,
          progress: (_calibrationSamples.length / _kTargetCalibrationSamples)
              .clamp(0.0, 1.0)
              .toDouble(),
        );
      }
      if (_isRecordingTake) {
        _consecutiveLaughFrames = 0;
        _samples.add(
          FacialCueSample(
            elapsedMs: elapsedTakeMs,
            faceDetected: false,
            faceScaleRatio: 0.0,
            faceWidthRatio: 0.0,
            centerOffsetX: 0.0,
            centerOffsetY: 0.0,
            smileProb: 0.0,
            leftEyeOpen: 0.0,
            rightEyeOpen: 0.0,
            headPitch: 0.0,
            headYaw: 0.0,
            headRoll: 0.0,
            browGapRatio: 0.0,
            browTensionIndex: 0.0,
            mouthAperture: 0.0,
          ),
        );
      }
      return;
    }

    // Select primary foreground actor (largest face bounding box)
    Face primary = faces.first;
    double largestArea = primary.boundingBox.width * primary.boundingBox.height;
    for (int i = 1; i < faces.length; i++) {
      final candidate = faces[i];
      final area = candidate.boundingBox.width * candidate.boundingBox.height;
      if (area > largestArea) {
        primary = candidate;
        largestArea = area;
      }
    }

    final box = primary.boundingBox;
    final double faceScaleRatio =
        (largestArea / (safeW * safeH)).clamp(0.0, 1.0).toDouble();
    final double faceWidthRatio =
        (box.width / safeW).clamp(0.05, 1.0).toDouble();
    final double normCx =
        ((box.left + (box.width * 0.5)) / safeW).clamp(0.0, 1.0).toDouble();
    final double normCy =
        ((box.top + (box.height * 0.5)) / safeH).clamp(0.0, 1.0).toDouble();
    final double offsetX = (normCx - 0.5).clamp(-0.5, 0.5).toDouble();
    final double offsetY = (normCy - 0.5).clamp(-0.5, 0.5).toDouble();

    // Update Pre-Roll framing readiness status
    final FacialFramingStatus framing;
    if (faceScaleRatio < 0.045) {
      framing = FacialFramingStatus.stepCloser;
    } else if (offsetX.abs() > 0.25 || offsetY.abs() > 0.28) {
      framing = FacialFramingStatus.centerFace;
    } else {
      framing = FacialFramingStatus.faceLocked;
    }
    framingStatusNotifier.value = framing;

    // Extract raw FACS-Lite measurements
    final double smileProb =
        (primary.smilingProbability ?? 0.08).clamp(0.0, 1.0).toDouble();
    final double leftEye =
        (primary.leftEyeOpenProbability ?? 0.85).clamp(0.0, 1.0).toDouble();
    final double rightEye =
        (primary.rightEyeOpenProbability ?? 0.85).clamp(0.0, 1.0).toDouble();
    final double headPitch =
        (primary.headEulerAngleX ?? 0.0).clamp(-90.0, 90.0).toDouble();
    final double headYaw =
        (primary.headEulerAngleY ?? 0.0).clamp(-90.0, 90.0).toDouble();
    final double headRoll =
        (primary.headEulerAngleZ ?? 0.0).clamp(-90.0, 90.0).toDouble();

    // Inter-ocular distance normalization for brow gap & mouth aperture
    final leftEyeLm = primary.landmarks[FaceLandmarkType.leftEye]?.position;
    final rightEyeLm = primary.landmarks[FaceLandmarkType.rightEye]?.position;
    double iod = box.width * 0.36;
    if (leftEyeLm != null && rightEyeLm != null) {
      final dx = (rightEyeLm.x - leftEyeLm.x).toDouble();
      final dy = (rightEyeLm.y - leftEyeLm.y).toDouble();
      final dist = math.sqrt((dx * dx) + (dy * dy));
      if (dist > 12.0) iod = dist;
    }
    iod = math.max(12.0, iod);

    final browGapRatio = _computeBrowGapRatio(primary, iod);
    final browTensionIndex = _browGapToTensionIndex(browGapRatio);
    final mouthAperture = _computeMouthAperture(primary, iod);

    // Emit live frame sample for the 3-Minute Biometric Studio & live HUD
    final liveFrameSample = FacialCueSample(
      elapsedMs: elapsedTakeMs,
      faceDetected: true,
      faceScaleRatio: faceScaleRatio,
      faceWidthRatio: faceWidthRatio,
      centerOffsetX: offsetX,
      centerOffsetY: offsetY,
      smileProb: smileProb,
      leftEyeOpen: leftEye,
      rightEyeOpen: rightEye,
      headPitch: headPitch,
      headYaw: headYaw,
      headRoll: headRoll,
      browGapRatio: browGapRatio,
      browTensionIndex: browTensionIndex,
      mouthAperture: mouthAperture,
    );
    latestFrameSampleNotifier.value = liveFrameSample;

    // Calibration Mode path (Adaptive 10–15 sample rolling-window stability —
    // never falsely rejects natural resting smiles, hooded eyes, or strong brow
    // ridges while enforcing forgiving ±14° frontal yaw/pitch alignment).
    if (_isCalibrating) {
      final bool isPoseAligned = framing == FacialFramingStatus.faceLocked &&
          headYaw.abs() <= 14.0 &&
          headPitch.abs() <= 14.0;
      final bool isMouthCalm = mouthAperture <= 0.28;

      _calibrationRollingWindow.add(liveFrameSample);
      if (_calibrationRollingWindow.length > 15) {
        _calibrationRollingWindow.removeAt(0);
      }

      bool isRollingStable = true;
      if (_calibrationRollingWindow.length >= 2) {
        final List<FacialCueSample> window = _calibrationRollingWindow;
        final double meanSmile =
            window.fold<double>(0.0, (a, s) => a + s.smileProb) / window.length;
        final double meanBrow =
            window.fold<double>(0.0, (a, s) => a + s.browGapRatio) /
                window.length;
        final double meanMouth =
            window.fold<double>(0.0, (a, s) => a + s.mouthAperture) /
                window.length;
        final double meanEye = window.fold<double>(
              0.0,
              (a, s) => a + ((s.leftEyeOpen + s.rightEyeOpen) * 0.5),
            ) /
            window.length;

        final double dSmile = (smileProb - meanSmile).abs();
        final double dBrow = (browGapRatio - meanBrow).abs();
        final double dMouth = (mouthAperture - meanMouth).abs();
        final double dEye = (((leftEye + rightEye) * 0.5) - meanEye).abs();
        isRollingStable =
            dSmile < 0.08 && dBrow < 0.08 && dMouth < 0.08 && dEye < 0.14;
      }

      final bool isGoodFrame = isPoseAligned && isMouthCalm && isRollingStable;
      if (isGoodFrame) {
        _calibrationSamples.add(liveFrameSample);
      }

      final String guidance = framing == FacialFramingStatus.stepCloser
          ? 'STEP SLIGHTLY CLOSER TO THE LENS'
          : framing == FacialFramingStatus.centerFace
              ? 'CENTER YOUR FACE IN THE RING'
              : (headYaw.abs() > 14.0 || headPitch.abs() > 14.0)
                  ? 'LOOK STRAIGHT INTO THE LENS (±14°)'
                  : !isMouthCalm
                      ? 'RELAX YOUR JAW — RESTING NEUTRAL'
                      : !isRollingStable
                          ? 'HOLD STILL FOR BASELINE LOCK...'
                          : 'HOLD A RELAXED, NEUTRAL EXPRESSION...';

      calibrationStatusNotifier.value = CalibrationFrameStatus(
        faceLocked: isGoodFrame,
        guidanceText: guidance,
        validSamples: _calibrationSamples.length,
        progress: (_calibrationSamples.length / _kTargetCalibrationSamples)
            .clamp(0.0, 1.0)
            .toDouble(),
      );
      return;
    }

    if (!_isRecordingTake) {
      return;
    }

    // Performance Mode: compute delta-from-baseline cues
    final base = _effectiveBaseline;
    final baselineBrowTension = _browGapToTensionIndex(base.restingBrowGap);
    final avgEyeOpen = (leftEye + rightEye) * 0.5;

    final double smileDelta =
        (smileProb - base.restingSmileProb).clamp(-1.0, 1.0).toDouble();
    final double browTensionDelta =
        (browTensionIndex - baselineBrowTension).clamp(-1.0, 1.0).toDouble();
    final double eyeOpenDelta =
        (avgEyeOpen - base.restingEyeOpenAvg).clamp(-1.0, 1.0).toDouble();
    final double mouthApertureDelta =
        (mouthAperture - base.restingMouthAperture).clamp(-1.0, 1.0).toDouble();
    final double proximityLeanDelta =
        (faceWidthRatio - base.restingFaceWidthRatio)
            .clamp(-0.5, 0.5)
            .toDouble();

    // Baseline-adjusted blink transition detection
    final double blinkCloseThreshold =
        (base.restingEyeOpenAvg * 0.35).clamp(0.15, 0.35).toDouble();
    final double blinkOpenThreshold =
        (base.restingEyeOpenAvg * 0.72).clamp(0.45, 0.75).toDouble();
    if (_wasEyeOpen && avgEyeOpen < blinkCloseThreshold) {
      _blinkCount += 1;
      _wasEyeOpen = false;
    } else if (!_wasEyeOpen && avgEyeOpen > blinkOpenThreshold) {
      _wasEyeOpen = true;
    }

    // Baseline-adjusted Stone-Faced No-Laugh Break Detector:
    // Protects resting smilers by requiring a sustained surge above personal baseline
    // and widens tolerance by +0.08 when uncalibrated.
    if (_stoneFacedMode) {
      final double laughThreshold = computeStoneFacedBreakThreshold(
        restingSmileProb: base.restingSmileProb,
        isBiometricCalibrated: hasCustomBaseline,
      );
      if (smileProb > laughThreshold) {
        _consecutiveLaughFrames += 1;
        if (_consecutiveLaughFrames >= 2 && !_laughBreakDetected) {
          _laughBreakDetected = true;
          _laughBreakTimestampMs = elapsedTakeMs;
          _peakMicroEvents.add(<String, dynamic>{
            'timestampMs': elapsedTakeMs,
            'timestampLabel': _formatBracketTimestamp(elapsedTakeMs),
            'cueTag': 'stone_faced_laugh_break',
            'intensity': double.parse(smileProb.toStringAsFixed(2)),
          });
          try {
            onPeakMomentDetected?.call(elapsedTakeMs, 'stone_faced_laugh_break');
          } catch (_) {}
        }
      } else {
        _consecutiveLaughFrames = 0;
      }
    }

    final sample = FacialCueSample(
      elapsedMs: elapsedTakeMs,
      faceDetected: true,
      faceScaleRatio: faceScaleRatio,
      faceWidthRatio: faceWidthRatio,
      centerOffsetX: offsetX,
      centerOffsetY: offsetY,
      smileProb: smileProb,
      leftEyeOpen: leftEye,
      rightEyeOpen: rightEye,
      headPitch: headPitch,
      headYaw: headYaw,
      headRoll: headRoll,
      browGapRatio: browGapRatio,
      browTensionIndex: browTensionIndex,
      mouthAperture: mouthAperture,
      smileDelta: smileDelta,
      browTensionDelta: browTensionDelta,
      eyeOpenDelta: eyeOpenDelta,
      mouthApertureDelta: mouthApertureDelta,
      proximityLeanDelta: proximityLeanDelta,
    );
    final double prevMouth = _latestMouthAperture;
    _latestMouthAperture = mouthAperture;
    if ((mouthAperture - prevMouth).abs() >= 0.035 ||
        mouthApertureDelta.abs() >= 0.06 ||
        mouthAperture >= 0.14) {
      _lastMouthMotionAt = DateTime.now();
    }
    _samples.add(sample);

    // Compute 15s Improv Curveball reaction latency on first significant shift
    if (_curveballTriggeredAtMs != null &&
        _curveballReactionLatencyMs == null &&
        elapsedTakeMs >= _curveballTriggeredAtMs!) {
      final cbBase = _curveballBaselineSample ?? _previousDetectedSample;
      if (cbBase != null) {
        final bool reacted =
            (sample.smileProb - cbBase.smileProb).abs() >= 0.22 ||
                (sample.browTensionIndex - cbBase.browTensionIndex).abs() >=
                    0.14 ||
                (sample.mouthAperture - cbBase.mouthAperture).abs() >= 0.12 ||
                (sample.headYaw - cbBase.headYaw).abs() >= 10.0 ||
                (sample.headPitch - cbBase.headPitch).abs() >= 8.0;
        if (reacted) {
          _curveballReactionLatencyMs =
              math.max(0, elapsedTakeMs - _curveballTriggeredAtMs!);
        }
      }
    }

    // Peak-delta keyframe trigger (up to 5 expressive moments spaced >= 2800ms apart)
    final prev = _previousDetectedSample;
    if (prev != null &&
        _peakMicroEvents.length < _kMaxPeakTriggers &&
        (elapsedTakeMs - _lastPeakElapsedMs) >= _kMinPeakSpacingMs) {
      String? cueTag;
      double intensity = 0.0;

      final frameSmileDelta = sample.smileProb - prev.smileProb;
      final frameBrowDelta =
          (sample.browTensionIndex - prev.browTensionIndex).abs();
      final frameMouthDelta = sample.mouthAperture - prev.mouthAperture;
      final headTurnDelta = math.max(
        (sample.headYaw - prev.headYaw).abs(),
        (sample.headPitch - prev.headPitch).abs(),
      );
      final leanDelta = sample.faceWidthRatio - prev.faceWidthRatio;

      if (frameSmileDelta.abs() >= 0.30 || sample.smileDelta.abs() >= 0.42) {
        cueTag = (frameSmileDelta >= 0 && sample.smileDelta >= 0)
            ? 'smile_burst'
            : 'expression_drop';
        intensity = math
            .max(frameSmileDelta.abs(), sample.smileDelta.abs())
            .clamp(0.0, 1.0)
            .toDouble();
      } else if (frameBrowDelta >= 0.20 ||
          sample.browTensionDelta.abs() >= 0.26) {
        cueTag = 'brow_tension_spike';
        intensity =
            (math.max(frameBrowDelta, sample.browTensionDelta.abs()) * 2.2)
                .clamp(0.0, 1.0)
                .toDouble();
      } else if (frameMouthDelta >= 0.16 || sample.mouthApertureDelta >= 0.24) {
        cueTag = 'vocal_crescendo_jaw';
        intensity =
            (math.max(frameMouthDelta, sample.mouthApertureDelta) * 2.5)
                .clamp(0.0, 1.0)
                .toDouble();
      } else if (headTurnDelta >= 14.0) {
        cueTag = 'dramatic_head_pivot';
        intensity = (headTurnDelta / 30.0).clamp(0.0, 1.0).toDouble();
      } else if (leanDelta >= 0.055 || sample.proximityLeanDelta >= 0.08) {
        cueTag = 'camera_lean_in';
        intensity = (math.max(leanDelta, sample.proximityLeanDelta) * 7.5)
            .clamp(0.0, 1.0)
            .toDouble();
      }

      if (cueTag != null) {
        _lastPeakElapsedMs = elapsedTakeMs;
        _peakMicroEvents.add(<String, dynamic>{
          'timestampMs': elapsedTakeMs,
          'timestampLabel': _formatBracketTimestamp(elapsedTakeMs),
          'cueTag': cueTag,
          'intensity': double.parse(intensity.toStringAsFixed(2)),
        });
        try {
          onPeakMomentDetected?.call(elapsedTakeMs, cueTag);
        } catch (_) {}
      }
    }

    _previousDetectedSample = sample;
  }

  double _computeBrowGapRatio(Face face, double iod) {
    final leftBrow = face.contours[FaceContourType.leftEyebrowBottom]?.points;
    final rightBrow = face.contours[FaceContourType.rightEyebrowBottom]?.points;
    final leftEye = face.contours[FaceContourType.leftEye]?.points;
    final rightEye = face.contours[FaceContourType.rightEye]?.points;

    double sumNormalizedGap = 0.0;
    int pairs = 0;

    if (leftBrow != null &&
        leftBrow.isNotEmpty &&
        leftEye != null &&
        leftEye.isNotEmpty) {
      final browY = _meanY(leftBrow);
      final eyeY = _meanY(leftEye);
      sumNormalizedGap += ((eyeY - browY).abs()) / iod;
      pairs += 1;
    }

    if (rightBrow != null &&
        rightBrow.isNotEmpty &&
        rightEye != null &&
        rightEye.isNotEmpty) {
      final browY = _meanY(rightBrow);
      final eyeY = _meanY(rightEye);
      sumNormalizedGap += ((eyeY - browY).abs()) / iod;
      pairs += 1;
    }

    if (pairs == 0) return 0.32;
    return (sumNormalizedGap / pairs).clamp(0.10, 0.75).toDouble();
  }

  double _browGapToTensionIndex(double browGapRatio) {
    // Tight/furrowed brow yields ~0.16..0.22; raised/relaxed brow ~0.34..0.46
    return (1.0 - ((browGapRatio - 0.14) / 0.34)).clamp(0.0, 1.0).toDouble();
  }

  double _computeMouthAperture(Face face, double iod) {
    final upper = face.contours[FaceContourType.upperLipBottom]?.points;
    final lower = face.contours[FaceContourType.lowerLipTop]?.points;
    if (upper == null || upper.isEmpty || lower == null || lower.isEmpty) {
      return 0.0;
    }
    final upperMid = upper[upper.length ~/ 2];
    final lowerMid = lower[lower.length ~/ 2];
    final dy = (lowerMid.y - upperMid.y).abs().toDouble();
    return (dy / (iod * 0.65)).clamp(0.0, 1.0).toDouble();
  }

  double _meanY(List<math.Point<int>> pts) {
    double sum = 0.0;
    for (final p in pts) {
      sum += p.y.toDouble();
    }
    return sum / math.max(1, pts.length);
  }

  String _formatBracketTimestamp(int ms) {
    final safe = ms < 0 ? 0 : ms;
    final mins = (safe ~/ 60000).toString().padLeft(2, '0');
    final secs = ((safe % 60000) ~/ 1000).toString().padLeft(2, '0');
    final millis = (safe % 1000).toString().padLeft(3, '0');
    return '[$mins:$secs.$millis]';
  }

  /// Compresses the take's raw FACS-Lite samples into a ~1.5 KB baseline-normalized
  /// JSON summary off the UI thread via Dart `compute()`.
  Future<Map<String, dynamic>> buildTelemetrySummaryJson({
    int takeDurationMs = 30000,
  }) async {
    final snapshotMaps = _samples.map((s) => s.toMap()).toList(growable: false);
    final peaksSnapshot =
        _peakMicroEvents.map((p) => Map<String, dynamic>.from(p)).toList();

    final payload = <String, dynamic>{
      'samples': snapshotMaps,
      'peaks': peaksSnapshot,
      'takeDurationMs': takeDurationMs < 1000 ? 1000 : takeDurationMs,
      'blinkCount': _blinkCount,
      'baselineCalibrated': hasCustomBaseline,
      if (_neutralBaseline != null)
        'personalBaseline': _neutralBaseline!.toJson(),
      'curveballTriggeredAtMs': _curveballTriggeredAtMs,
      'curveballReactionLatencyMs': _curveballReactionLatencyMs,
      'laughBreakDetected': _laughBreakDetected,
      'laughBreakTimestampMs': _laughBreakTimestampMs,
    };

    Map<String, dynamic> summary;
    try {
      summary = await compute(_compressFacialTelemetryInIsolate, payload);
    } catch (_) {
      summary = _compressFacialTelemetryInIsolate(payload);
    }

    final fused = _fusedFacialTemplate;
    final detected = _samples.where((s) => s.faceDetected).toList();
    if (fused != null && detected.isNotEmpty) {
      final double meanYaw =
          detected.fold<double>(0.0, (a, b) => a + b.headYaw) / detected.length;
      final double meanPitch =
          detected.fold<double>(0.0, (a, b) => a + b.headPitch) /
              detected.length;
      final double peakSmile = detected.fold<double>(
        0.0,
        (a, b) => math.max(a, b.smileProb),
      );
      final double minBrowGap = detected.fold<double>(
        1.0,
        (a, b) => math.min(a, b.browGapRatio),
      );
      final double maxBrowGap = detected.fold<double>(
        0.0,
        (a, b) => math.max(a, b.browGapRatio),
      );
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
      final double peakJaw = detected.fold<double>(
        0.0,
        (a, b) => math.max(a, b.mouthAperture),
      );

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
    _isRecordingTake = false;
    _isCalibrating = false;
    try {
      await _faceDetector.close();
    } catch (_) {}
    framingStatusNotifier.dispose();
    isActivelyTrackingNotifier.dispose();
    calibrationStatusNotifier.dispose();
    latestFrameSampleNotifier.dispose();
    frameLumaNotifier.dispose();
  }
}

/// Top-level `compute()` isolate worker for 3-plane YUV420 -> NV21 conversion
/// so 1080p CameraX frames never stall the Flutter UI isolate.
Uint8List _convertYuv420PlanesToNv21Isolate(Map<String, dynamic> payload) {
  final int width = (payload['width'] as int?) ?? 0;
  final int height = (payload['height'] as int?) ?? 0;
  final Uint8List yBytes = (payload['yBytes'] as Uint8List?) ?? Uint8List(0);
  final Uint8List uBytes = (payload['uBytes'] as Uint8List?) ?? Uint8List(0);
  final Uint8List vBytes = (payload['vBytes'] as Uint8List?) ?? Uint8List(0);
  final int yRowStride = (payload['yRowStride'] as int?) ?? width;
  final int uRowStride = (payload['uRowStride'] as int?) ?? (width ~/ 2);
  final int vRowStride = (payload['vRowStride'] as int?) ?? (width ~/ 2);
  final int uPixelStride = (payload['uPixelStride'] as int?) ?? 1;
  final int vPixelStride = (payload['vPixelStride'] as int?) ?? 1;

  if (width <= 0 || height <= 0) return Uint8List(0);

  final int ySize = width * height;
  final int uvSize = ySize ~/ 2;
  final Uint8List nv21 = Uint8List(ySize + uvSize);

  int dst = 0;
  for (int row = 0; row < height; row++) {
    final int rowStart = row * yRowStride;
    if (rowStart + width <= yBytes.length) {
      nv21.setRange(dst, dst + width, yBytes, rowStart);
    }
    dst += width;
  }

  final int uvHeight = height ~/ 2;
  final int uvWidth = width ~/ 2;
  for (int row = 0; row < uvHeight; row++) {
    for (int col = 0; col < uvWidth; col++) {
      final int vIdx = (row * vRowStride) + (col * vPixelStride);
      final int uIdx = (row * uRowStride) + (col * uPixelStride);
      if (dst + 1 < nv21.length) {
        nv21[dst++] = vIdx < vBytes.length ? vBytes[vIdx] : 128;
        nv21[dst++] = uIdx < uBytes.length ? uBytes[uIdx] : 128;
      }
    }
  }
  return nv21;
}

/// Top-level Isolate entry point: strips row-stride padding from a single-plane
/// Android NV21 buffer when `bytesPerRow > width` so Google ML Kit receives a
/// strictly contiguous `width * height * 3 / 2` NV21 frame.
Uint8List _stripNv21RowStridePaddingInIsolate(Map<String, dynamic> payload) {
  final Uint8List src = payload['bytes'] as Uint8List;
  final int width = payload['width'] as int;
  final int height = payload['height'] as int;
  final int rowStride = payload['rowStride'] as int;
  final int uvHeight = height ~/ 2;
  final int outSize = width * height + width * uvHeight;
  final Uint8List out = Uint8List(outSize);

  int dstOffset = 0;
  for (int row = 0; row < height; row++) {
    final int srcOffset = row * rowStride;
    if (srcOffset + width <= src.length) {
      out.setRange(dstOffset, dstOffset + width, src, srcOffset);
    }
    dstOffset += width;
  }

  final int srcUvBase = height * rowStride;
  for (int row = 0; row < uvHeight; row++) {
    final int srcOffset = srcUvBase + row * rowStride;
    if (srcOffset + width <= src.length) {
      out.setRange(dstOffset, dstOffset + width, src, srcOffset);
    }
    dstOffset += width;
  }
  return out;
}

