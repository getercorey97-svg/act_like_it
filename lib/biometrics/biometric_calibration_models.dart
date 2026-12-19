import 'dart:math' as math;
import '../audio/voice_baseline.dart';
import '../camera/neutral_face_baseline.dart';

/// Per-metric statistical summary (mean, variance, sampleCount) supporting
/// exact quality- & precision-weighted inverse-variance fusion across 1..3 slots.
class BiometricMetricStats {
  final double mean;
  final double variance;
  final int sampleCount;

  const BiometricMetricStats({
    required this.mean,
    required this.variance,
    required this.sampleCount,
  });

  double get stdDev => math.sqrt(math.max(0.0, variance));

  Map<String, dynamic> toJson() => <String, dynamic>{
        'mean': double.parse(mean.toStringAsFixed(5)),
        'variance': double.parse(math.max(0.0, variance).toStringAsFixed(6)),
        'sampleCount': sampleCount,
      };

  factory BiometricMetricStats.fromJson(
    dynamic raw, {
    double fallbackMean = 0.0,
    double fallbackVariance = 0.0025,
    int fallbackCount = 1,
  }) {
    if (raw is Map) {
      return BiometricMetricStats(
        mean: (raw['mean'] as num?)?.toDouble() ?? fallbackMean,
        variance: math.max(
          0.0,
          (raw['variance'] as num?)?.toDouble() ?? fallbackVariance,
        ),
        sampleCount:
            math.max(1, (raw['sampleCount'] as num?)?.toInt() ?? fallbackCount),
      );
    }
    if (raw is num) {
      return BiometricMetricStats(
        mean: raw.toDouble(),
        variance: fallbackVariance,
        sampleCount: fallbackCount,
      );
    }
    return BiometricMetricStats(
      mean: fallbackMean,
      variance: fallbackVariance,
      sampleCount: fallbackCount,
    );
  }
}

/// 3D Side-of-Face / Yaw Profile Anchor (Left `-45..-22 deg` or Right `+22..+45 deg`).
class FacialProfileAnchor {
  final double yawMean;
  final double browGapAtAngle;
  final double eyeOpenVisible;
  final double cheekContourRatio;
  final double jawProfileWidthRatio;
  final double smileAtAngle;
  final int sampleCount;

  const FacialProfileAnchor({
    required this.yawMean,
    required this.browGapAtAngle,
    required this.eyeOpenVisible,
    required this.cheekContourRatio,
    required this.jawProfileWidthRatio,
    required this.smileAtAngle,
    required this.sampleCount,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'yawMean': double.parse(yawMean.toStringAsFixed(2)),
        'browGapAtAngle': double.parse(browGapAtAngle.toStringAsFixed(4)),
        'eyeOpenVisible': double.parse(eyeOpenVisible.toStringAsFixed(4)),
        'cheekContourRatio': double.parse(cheekContourRatio.toStringAsFixed(4)),
        'jawProfileWidthRatio':
            double.parse(jawProfileWidthRatio.toStringAsFixed(4)),
        'smileAtAngle': double.parse(smileAtAngle.toStringAsFixed(4)),
        'sampleCount': sampleCount,
      };

  factory FacialProfileAnchor.fromJson(
    dynamic raw, {
    required double defaultYaw,
  }) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return FacialProfileAnchor(
      yawMean: (map['yawMean'] as num?)?.toDouble() ?? defaultYaw,
      browGapAtAngle: (map['browGapAtAngle'] as num?)?.toDouble() ?? 0.31,
      eyeOpenVisible: (map['eyeOpenVisible'] as num?)?.toDouble() ?? 0.86,
      cheekContourRatio: (map['cheekContourRatio'] as num?)?.toDouble() ?? 0.44,
      jawProfileWidthRatio:
          (map['jawProfileWidthRatio'] as num?)?.toDouble() ?? 0.38,
      smileAtAngle: (map['smileAtAngle'] as num?)?.toDouble() ?? 0.08,
      sampleCount: (map['sampleCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 3D Pitch Anchor (Tilt Up `+12..+28 deg` or Tilt Down `-28..-12 deg`).
class FacialPitchAnchor {
  final double pitchMean;
  final double browGapAtPitch;
  final double eyeOpenAtPitch;
  final int sampleCount;

  const FacialPitchAnchor({
    required this.pitchMean,
    required this.browGapAtPitch,
    required this.eyeOpenAtPitch,
    required this.sampleCount,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'pitchMean': double.parse(pitchMean.toStringAsFixed(2)),
        'browGapAtPitch': double.parse(browGapAtPitch.toStringAsFixed(4)),
        'eyeOpenAtPitch': double.parse(eyeOpenAtPitch.toStringAsFixed(4)),
        'sampleCount': sampleCount,
      };

  factory FacialPitchAnchor.fromJson(
    dynamic raw, {
    required double defaultPitch,
  }) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return FacialPitchAnchor(
      pitchMean: (map['pitchMean'] as num?)?.toDouble() ?? defaultPitch,
      browGapAtPitch: (map['browGapAtPitch'] as num?)?.toDouble() ?? 0.31,
      eyeOpenAtPitch: (map['eyeOpenAtPitch'] as num?)?.toDouble() ?? 0.85,
      sampleCount: (map['sampleCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Single timestamped 6-stage 3D Facial Biometric Recording Session (1 of up to 3 slots).
class FacialCalibrationSession {
  final String sessionId;
  final DateTime capturedAt;
  final double durationSeconds;
  final double qualitySnrScore;
  final int totalValidFrames;

  // Stage 1: Frontal Neutral Vector (mean + variance + sampleCount)
  final BiometricMetricStats smileProb;
  final BiometricMetricStats leftEyeOpen;
  final BiometricMetricStats rightEyeOpen;
  final BiometricMetricStats browGapNorm;
  final BiometricMetricStats mouthApertureNorm;
  final BiometricMetricStats eyeAsymmetry;
  final BiometricMetricStats faceScaleRatio;
  final BiometricMetricStats headPitch;
  final BiometricMetricStats headYaw;
  final BiometricMetricStats headRoll;

  // Stage 2: 3D Multi-Angle Profile Map (Side-of-Face Mapping) + Slopes
  final FacialProfileAnchor leftProfileAnchor;
  final FacialProfileAnchor rightProfileAnchor;
  final FacialPitchAnchor pitchUpAnchor;
  final FacialPitchAnchor pitchDownAnchor;
  final double yawBrowCorrectionSlope;
  final double yawEyeCorrectionSlope;
  final double pitchBrowCorrectionSlope;
  final double pitchEyeCorrectionSlope;

  // Stage 3: Duchenne vs. Forced Smile Ceilings
  final double duchennePeakSmile;
  final double duchenneEyeSquintDelta;
  final double forcedSmirkSmile;
  final double forcedSmirkEyeSquintDelta;
  final double personalStoneFacedThreshold;

  // Stage 4: Upper-Face Affective Dynamic Range
  final double angerBrowFurrowMin;
  final double shockBrowLiftMax;
  final double griefInnerBrowDelta;

  // Stage 5: Ocular & Articulation Kinetics
  final double restingBlinksPerMin;
  final double eyeLineToleranceYawDeg;
  final double maxMouthApertureNorm;

  const FacialCalibrationSession({
    required this.sessionId,
    required this.capturedAt,
    required this.durationSeconds,
    required this.qualitySnrScore,
    required this.totalValidFrames,
    required this.smileProb,
    required this.leftEyeOpen,
    required this.rightEyeOpen,
    required this.browGapNorm,
    required this.mouthApertureNorm,
    required this.eyeAsymmetry,
    required this.faceScaleRatio,
    required this.headPitch,
    required this.headYaw,
    required this.headRoll,
    required this.leftProfileAnchor,
    required this.rightProfileAnchor,
    required this.pitchUpAnchor,
    required this.pitchDownAnchor,
    required this.yawBrowCorrectionSlope,
    required this.yawEyeCorrectionSlope,
    required this.pitchBrowCorrectionSlope,
    required this.pitchEyeCorrectionSlope,
    required this.duchennePeakSmile,
    required this.duchenneEyeSquintDelta,
    required this.forcedSmirkSmile,
    required this.forcedSmirkEyeSquintDelta,
    required this.personalStoneFacedThreshold,
    required this.angerBrowFurrowMin,
    required this.shockBrowLiftMax,
    required this.griefInnerBrowDelta,
    required this.restingBlinksPerMin,
    required this.eyeLineToleranceYawDeg,
    required this.maxMouthApertureNorm,
  });

  bool get isHardwareVerified => totalValidFrames >= 8 && qualitySnrScore >= 0.2;

  String get formattedDate {
    final local = capturedAt.toLocal();
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = months[(local.month - 1).clamp(0, 11).toInt()];
    return '$m ${local.day} · ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sessionId': sessionId,
        'capturedAt': capturedAt.toUtc().toIso8601String(),
        'durationSeconds': double.parse(durationSeconds.toStringAsFixed(1)),
        'qualitySnrScore': double.parse(
          qualitySnrScore.clamp(0.2, 1.0).toDouble().toStringAsFixed(3),
        ),
        'totalValidFrames': totalValidFrames,
        'smileProb': smileProb.toJson(),
        'leftEyeOpen': leftEyeOpen.toJson(),
        'rightEyeOpen': rightEyeOpen.toJson(),
        'browGapNorm': browGapNorm.toJson(),
        'mouthApertureNorm': mouthApertureNorm.toJson(),
        'eyeAsymmetry': eyeAsymmetry.toJson(),
        'faceScaleRatio': faceScaleRatio.toJson(),
        'headPitch': headPitch.toJson(),
        'headYaw': headYaw.toJson(),
        'headRoll': headRoll.toJson(),
        'leftProfileAnchor': leftProfileAnchor.toJson(),
        'rightProfileAnchor': rightProfileAnchor.toJson(),
        'pitchUpAnchor': pitchUpAnchor.toJson(),
        'pitchDownAnchor': pitchDownAnchor.toJson(),
        'yawBrowCorrectionSlope':
            double.parse(yawBrowCorrectionSlope.toStringAsFixed(6)),
        'yawEyeCorrectionSlope':
            double.parse(yawEyeCorrectionSlope.toStringAsFixed(6)),
        'pitchBrowCorrectionSlope':
            double.parse(pitchBrowCorrectionSlope.toStringAsFixed(6)),
        'pitchEyeCorrectionSlope':
            double.parse(pitchEyeCorrectionSlope.toStringAsFixed(6)),
        'duchennePeakSmile': double.parse(duchennePeakSmile.toStringAsFixed(4)),
        'duchenneEyeSquintDelta':
            double.parse(duchenneEyeSquintDelta.toStringAsFixed(4)),
        'forcedSmirkSmile': double.parse(forcedSmirkSmile.toStringAsFixed(4)),
        'forcedSmirkEyeSquintDelta':
            double.parse(forcedSmirkEyeSquintDelta.toStringAsFixed(4)),
        'personalStoneFacedThreshold':
            double.parse(personalStoneFacedThreshold.toStringAsFixed(4)),
        'angerBrowFurrowMin':
            double.parse(angerBrowFurrowMin.toStringAsFixed(4)),
        'shockBrowLiftMax': double.parse(shockBrowLiftMax.toStringAsFixed(4)),
        'griefInnerBrowDelta':
            double.parse(griefInnerBrowDelta.toStringAsFixed(4)),
        'restingBlinksPerMin':
            double.parse(restingBlinksPerMin.toStringAsFixed(2)),
        'eyeLineToleranceYawDeg':
            double.parse(eyeLineToleranceYawDeg.toStringAsFixed(2)),
        'maxMouthApertureNorm':
            double.parse(maxMouthApertureNorm.toStringAsFixed(4)),
      };

  factory FacialCalibrationSession.fromJson(Map<String, dynamic> json) {
    final frames = (json['totalValidFrames'] as num?)?.toInt() ?? 0;
    return FacialCalibrationSession(
      sessionId: (json['sessionId'] ?? 'face_slot_1').toString(),
      capturedAt:
          DateTime.tryParse(json['capturedAt']?.toString() ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
      durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 90.0,
      qualitySnrScore: ((json['qualitySnrScore'] as num?)?.toDouble() ?? 0.78)
          .clamp(0.2, 1.0)
          .toDouble(),
      totalValidFrames: frames,
      smileProb: BiometricMetricStats.fromJson(
        json['smileProb'],
        fallbackMean: 0.08,
        fallbackVariance: 0.0025,
        fallbackCount: math.max(1, frames),
      ),
      leftEyeOpen: BiometricMetricStats.fromJson(
        json['leftEyeOpen'],
        fallbackMean: 0.90,
        fallbackVariance: 0.0025,
        fallbackCount: math.max(1, frames),
      ),
      rightEyeOpen: BiometricMetricStats.fromJson(
        json['rightEyeOpen'],
        fallbackMean: 0.90,
        fallbackVariance: 0.0025,
        fallbackCount: math.max(1, frames),
      ),
      browGapNorm: BiometricMetricStats.fromJson(
        json['browGapNorm'],
        fallbackMean: 0.32,
        fallbackVariance: 0.0016,
        fallbackCount: math.max(1, frames),
      ),
      mouthApertureNorm: BiometricMetricStats.fromJson(
        json['mouthApertureNorm'],
        fallbackMean: 0.04,
        fallbackVariance: 0.0010,
        fallbackCount: math.max(1, frames),
      ),
      eyeAsymmetry: BiometricMetricStats.fromJson(
        json['eyeAsymmetry'],
        fallbackMean: 0.02,
        fallbackVariance: 0.0009,
        fallbackCount: math.max(1, frames),
      ),
      faceScaleRatio: BiometricMetricStats.fromJson(
        json['faceScaleRatio'],
        fallbackMean: 0.36,
        fallbackVariance: 0.0036,
        fallbackCount: math.max(1, frames),
      ),
      headPitch: BiometricMetricStats.fromJson(
        json['headPitch'],
        fallbackMean: 0.0,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      headYaw: BiometricMetricStats.fromJson(
        json['headYaw'],
        fallbackMean: 0.0,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      headRoll: BiometricMetricStats.fromJson(
        json['headRoll'],
        fallbackMean: 0.0,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      leftProfileAnchor: FacialProfileAnchor.fromJson(
        json['leftProfileAnchor'],
        defaultYaw: -32.0,
      ),
      rightProfileAnchor: FacialProfileAnchor.fromJson(
        json['rightProfileAnchor'],
        defaultYaw: 32.0,
      ),
      pitchUpAnchor: FacialPitchAnchor.fromJson(
        json['pitchUpAnchor'],
        defaultPitch: 18.0,
      ),
      pitchDownAnchor: FacialPitchAnchor.fromJson(
        json['pitchDownAnchor'],
        defaultPitch: -18.0,
      ),
      yawBrowCorrectionSlope:
          (json['yawBrowCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      yawEyeCorrectionSlope:
          (json['yawEyeCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      pitchBrowCorrectionSlope:
          (json['pitchBrowCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      pitchEyeCorrectionSlope:
          (json['pitchEyeCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      duchennePeakSmile:
          (json['duchennePeakSmile'] as num?)?.toDouble() ?? 0.86,
      duchenneEyeSquintDelta:
          (json['duchenneEyeSquintDelta'] as num?)?.toDouble() ?? -0.18,
      forcedSmirkSmile: (json['forcedSmirkSmile'] as num?)?.toDouble() ?? 0.56,
      forcedSmirkEyeSquintDelta:
          (json['forcedSmirkEyeSquintDelta'] as num?)?.toDouble() ?? -0.03,
      personalStoneFacedThreshold:
          (json['personalStoneFacedThreshold'] as num?)?.toDouble() ?? 0.62,
      angerBrowFurrowMin:
          (json['angerBrowFurrowMin'] as num?)?.toDouble() ?? 0.21,
      shockBrowLiftMax: (json['shockBrowLiftMax'] as num?)?.toDouble() ?? 0.44,
      griefInnerBrowDelta:
          (json['griefInnerBrowDelta'] as num?)?.toDouble() ?? 0.07,
      restingBlinksPerMin:
          (json['restingBlinksPerMin'] as num?)?.toDouble() ?? 15.0,
      eyeLineToleranceYawDeg:
          (json['eyeLineToleranceYawDeg'] as num?)?.toDouble() ?? 16.0,
      maxMouthApertureNorm:
          (json['maxMouthApertureNorm'] as num?)?.toDouble() ?? 0.34,
    );
  }
}

/// Fused 3D Facial Biometric Super-Template computed across 1..3 slots via
/// Inverse-Variance Weighted Mean + Chan-Golub-LeVeque Law of Total Variance.
class FusedFacialSuperTemplate {
  final int slotsUsed;
  final int totalFrames;
  final double confidenceScorePct;
  final double crossSessionStabilityIndex;
  final DateTime fusedAt;

  final BiometricMetricStats smileProb;
  final BiometricMetricStats leftEyeOpen;
  final BiometricMetricStats rightEyeOpen;
  final BiometricMetricStats browGapNorm;
  final BiometricMetricStats mouthApertureNorm;
  final BiometricMetricStats eyeAsymmetry;
  final BiometricMetricStats faceScaleRatio;
  final BiometricMetricStats headPitch;
  final BiometricMetricStats headYaw;
  final BiometricMetricStats headRoll;

  final FacialProfileAnchor leftProfileAnchor;
  final FacialProfileAnchor rightProfileAnchor;
  final FacialPitchAnchor pitchUpAnchor;
  final FacialPitchAnchor pitchDownAnchor;
  final double yawBrowCorrectionSlope;
  final double yawEyeCorrectionSlope;
  final double pitchBrowCorrectionSlope;
  final double pitchEyeCorrectionSlope;

  final double duchennePeakSmile;
  final double duchenneEyeSquintDelta;
  final double forcedSmirkSmile;
  final double forcedSmirkEyeSquintDelta;
  final double personalStoneFacedThreshold;

  final double angerBrowFurrowMin;
  final double shockBrowLiftMax;
  final double griefInnerBrowDelta;

  final double restingBlinksPerMin;
  final double eyeLineToleranceYawDeg;
  final double maxMouthApertureNorm;

  const FusedFacialSuperTemplate({
    required this.slotsUsed,
    required this.totalFrames,
    required this.confidenceScorePct,
    required this.crossSessionStabilityIndex,
    required this.fusedAt,
    required this.smileProb,
    required this.leftEyeOpen,
    required this.rightEyeOpen,
    required this.browGapNorm,
    required this.mouthApertureNorm,
    required this.eyeAsymmetry,
    required this.faceScaleRatio,
    required this.headPitch,
    required this.headYaw,
    required this.headRoll,
    required this.leftProfileAnchor,
    required this.rightProfileAnchor,
    required this.pitchUpAnchor,
    required this.pitchDownAnchor,
    required this.yawBrowCorrectionSlope,
    required this.yawEyeCorrectionSlope,
    required this.pitchBrowCorrectionSlope,
    required this.pitchEyeCorrectionSlope,
    required this.duchennePeakSmile,
    required this.duchenneEyeSquintDelta,
    required this.forcedSmirkSmile,
    required this.forcedSmirkEyeSquintDelta,
    required this.personalStoneFacedThreshold,
    required this.angerBrowFurrowMin,
    required this.shockBrowLiftMax,
    required this.griefInnerBrowDelta,
    required this.restingBlinksPerMin,
    required this.eyeLineToleranceYawDeg,
    required this.maxMouthApertureNorm,
  });

  double get restingEyeOpenAvg =>
      ((leftEyeOpen.mean + rightEyeOpen.mean) * 0.5).clamp(0.2, 1.0).toDouble();

  NeutralFaceBaseline toLegacyNeutralFaceBaseline() {
    return NeutralFaceBaseline(
      restingSmileProb: smileProb.mean.clamp(0.0, 1.0).toDouble(),
      restingLeftEyeOpen: leftEyeOpen.mean.clamp(0.2, 1.0).toDouble(),
      restingRightEyeOpen: rightEyeOpen.mean.clamp(0.2, 1.0).toDouble(),
      restingBrowGap: browGapNorm.mean.clamp(0.10, 0.75).toDouble(),
      restingMouthAperture: mouthApertureNorm.mean.clamp(0.0, 0.50).toDouble(),
      restingHeadPitch: headPitch.mean.clamp(-35.0, 35.0).toDouble(),
      restingHeadYaw: headYaw.mean.clamp(-35.0, 35.0).toDouble(),
      restingHeadRoll: headRoll.mean.clamp(-35.0, 35.0).toDouble(),
      restingFaceWidthRatio:
          math.sqrt(math.max(0.04, faceScaleRatio.mean)).clamp(0.15, 0.85).toDouble(),
      calibratedAtIso: fusedAt.toUtc().toIso8601String(),
      sampleCount: math.max(8, totalFrames),
      isCustomCalibrated: slotsUsed > 0 && totalFrames >= 8,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'slotsUsed': slotsUsed,
        'totalFrames': totalFrames,
        'confidenceScorePct': double.parse(confidenceScorePct.toStringAsFixed(1)),
        'crossSessionStabilityIndex':
            double.parse(crossSessionStabilityIndex.toStringAsFixed(3)),
        'fusedAt': fusedAt.toUtc().toIso8601String(),
        'smileProb': smileProb.toJson(),
        'leftEyeOpen': leftEyeOpen.toJson(),
        'rightEyeOpen': rightEyeOpen.toJson(),
        'browGapNorm': browGapNorm.toJson(),
        'mouthApertureNorm': mouthApertureNorm.toJson(),
        'eyeAsymmetry': eyeAsymmetry.toJson(),
        'faceScaleRatio': faceScaleRatio.toJson(),
        'headPitch': headPitch.toJson(),
        'headYaw': headYaw.toJson(),
        'headRoll': headRoll.toJson(),
        'leftProfileAnchor': leftProfileAnchor.toJson(),
        'rightProfileAnchor': rightProfileAnchor.toJson(),
        'pitchUpAnchor': pitchUpAnchor.toJson(),
        'pitchDownAnchor': pitchDownAnchor.toJson(),
        'yawBrowCorrectionSlope':
            double.parse(yawBrowCorrectionSlope.toStringAsFixed(6)),
        'yawEyeCorrectionSlope':
            double.parse(yawEyeCorrectionSlope.toStringAsFixed(6)),
        'pitchBrowCorrectionSlope':
            double.parse(pitchBrowCorrectionSlope.toStringAsFixed(6)),
        'pitchEyeCorrectionSlope':
            double.parse(pitchEyeCorrectionSlope.toStringAsFixed(6)),
        'duchennePeakSmile': double.parse(duchennePeakSmile.toStringAsFixed(4)),
        'duchenneEyeSquintDelta':
            double.parse(duchenneEyeSquintDelta.toStringAsFixed(4)),
        'forcedSmirkSmile': double.parse(forcedSmirkSmile.toStringAsFixed(4)),
        'forcedSmirkEyeSquintDelta':
            double.parse(forcedSmirkEyeSquintDelta.toStringAsFixed(4)),
        'personalStoneFacedThreshold':
            double.parse(personalStoneFacedThreshold.toStringAsFixed(4)),
        'angerBrowFurrowMin':
            double.parse(angerBrowFurrowMin.toStringAsFixed(4)),
        'shockBrowLiftMax': double.parse(shockBrowLiftMax.toStringAsFixed(4)),
        'griefInnerBrowDelta':
            double.parse(griefInnerBrowDelta.toStringAsFixed(4)),
        'restingBlinksPerMin':
            double.parse(restingBlinksPerMin.toStringAsFixed(2)),
        'eyeLineToleranceYawDeg':
            double.parse(eyeLineToleranceYawDeg.toStringAsFixed(2)),
        'maxMouthApertureNorm':
            double.parse(maxMouthApertureNorm.toStringAsFixed(4)),
      };

  factory FusedFacialSuperTemplate.fromJson(Map<String, dynamic> json) {
    final frames = (json['totalFrames'] as num?)?.toInt() ?? 0;
    return FusedFacialSuperTemplate(
      slotsUsed: (json['slotsUsed'] as num?)?.toInt() ?? 1,
      totalFrames: frames,
      confidenceScorePct:
          (json['confidenceScorePct'] as num?)?.toDouble() ?? 78.0,
      crossSessionStabilityIndex:
          (json['crossSessionStabilityIndex'] as num?)?.toDouble() ?? 0.88,
      fusedAt: DateTime.tryParse(json['fusedAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      smileProb: BiometricMetricStats.fromJson(
        json['smileProb'],
        fallbackMean: 0.08,
        fallbackVariance: 0.0025,
        fallbackCount: math.max(1, frames),
      ),
      leftEyeOpen: BiometricMetricStats.fromJson(
        json['leftEyeOpen'],
        fallbackMean: 0.90,
        fallbackVariance: 0.0025,
        fallbackCount: math.max(1, frames),
      ),
      rightEyeOpen: BiometricMetricStats.fromJson(
        json['rightEyeOpen'],
        fallbackMean: 0.90,
        fallbackVariance: 0.0025,
        fallbackCount: math.max(1, frames),
      ),
      browGapNorm: BiometricMetricStats.fromJson(
        json['browGapNorm'],
        fallbackMean: 0.32,
        fallbackVariance: 0.0016,
        fallbackCount: math.max(1, frames),
      ),
      mouthApertureNorm: BiometricMetricStats.fromJson(
        json['mouthApertureNorm'],
        fallbackMean: 0.04,
        fallbackVariance: 0.0010,
        fallbackCount: math.max(1, frames),
      ),
      eyeAsymmetry: BiometricMetricStats.fromJson(
        json['eyeAsymmetry'],
        fallbackMean: 0.02,
        fallbackVariance: 0.0009,
        fallbackCount: math.max(1, frames),
      ),
      faceScaleRatio: BiometricMetricStats.fromJson(
        json['faceScaleRatio'],
        fallbackMean: 0.36,
        fallbackVariance: 0.0036,
        fallbackCount: math.max(1, frames),
      ),
      headPitch: BiometricMetricStats.fromJson(
        json['headPitch'],
        fallbackMean: 0.0,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      headYaw: BiometricMetricStats.fromJson(
        json['headYaw'],
        fallbackMean: 0.0,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      headRoll: BiometricMetricStats.fromJson(
        json['headRoll'],
        fallbackMean: 0.0,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      leftProfileAnchor: FacialProfileAnchor.fromJson(
        json['leftProfileAnchor'],
        defaultYaw: -32.0,
      ),
      rightProfileAnchor: FacialProfileAnchor.fromJson(
        json['rightProfileAnchor'],
        defaultYaw: 32.0,
      ),
      pitchUpAnchor: FacialPitchAnchor.fromJson(
        json['pitchUpAnchor'],
        defaultPitch: 18.0,
      ),
      pitchDownAnchor: FacialPitchAnchor.fromJson(
        json['pitchDownAnchor'],
        defaultPitch: -18.0,
      ),
      yawBrowCorrectionSlope:
          (json['yawBrowCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      yawEyeCorrectionSlope:
          (json['yawEyeCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      pitchBrowCorrectionSlope:
          (json['pitchBrowCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      pitchEyeCorrectionSlope:
          (json['pitchEyeCorrectionSlope'] as num?)?.toDouble() ?? 0.0,
      duchennePeakSmile:
          (json['duchennePeakSmile'] as num?)?.toDouble() ?? 0.86,
      duchenneEyeSquintDelta:
          (json['duchenneEyeSquintDelta'] as num?)?.toDouble() ?? -0.18,
      forcedSmirkSmile: (json['forcedSmirkSmile'] as num?)?.toDouble() ?? 0.56,
      forcedSmirkEyeSquintDelta:
          (json['forcedSmirkEyeSquintDelta'] as num?)?.toDouble() ?? -0.03,
      personalStoneFacedThreshold:
          (json['personalStoneFacedThreshold'] as num?)?.toDouble() ?? 0.62,
      angerBrowFurrowMin:
          (json['angerBrowFurrowMin'] as num?)?.toDouble() ?? 0.21,
      shockBrowLiftMax: (json['shockBrowLiftMax'] as num?)?.toDouble() ?? 0.44,
      griefInnerBrowDelta:
          (json['griefInnerBrowDelta'] as num?)?.toDouble() ?? 0.07,
      restingBlinksPerMin:
          (json['restingBlinksPerMin'] as num?)?.toDouble() ?? 15.0,
      eyeLineToleranceYawDeg:
          (json['eyeLineToleranceYawDeg'] as num?)?.toDouble() ?? 16.0,
      maxMouthApertureNorm:
          (json['maxMouthApertureNorm'] as num?)?.toDouble() ?? 0.34,
    );
  }
}

/// 3-Slot Container for an actor's 3D Facial Biometric recordings + fused super-template.
class UserFacialBiometricProfile {
  static const int maxSlots = 3;

  final String profileKey;
  final List<FacialCalibrationSession> sessions;
  final FusedFacialSuperTemplate? fusedTemplate;
  final bool isGuestSession;
  final DateTime lastActiveAt;
  final DateTime? expiresAt;

  const UserFacialBiometricProfile({
    required this.profileKey,
    this.sessions = const <FacialCalibrationSession>[],
    this.fusedTemplate,
    this.isGuestSession = false,
    required this.lastActiveAt,
    this.expiresAt,
  });

  bool get isCalibrated =>
      sessions.isNotEmpty &&
      fusedTemplate != null &&
      fusedTemplate!.slotsUsed > 0;

  int get slotCount => sessions.length;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': 2,
        'profileKey': profileKey,
        'maxSlots': maxSlots,
        'sessions': sessions.map((s) => s.toJson()).toList(growable: false),
        if (fusedTemplate != null) 'fusedTemplate': fusedTemplate!.toJson(),
        'isGuestSession': isGuestSession,
        'lastActiveAt': lastActiveAt.toUtc().toIso8601String(),
        if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
      };

  factory UserFacialBiometricProfile.fromJson(Map<String, dynamic> json) {
    final rawSessions = (json['sessions'] as List?) ?? const <dynamic>[];
    final parsed = <FacialCalibrationSession>[];
    for (final item in rawSessions) {
      if (item is Map) {
        parsed.add(
          FacialCalibrationSession.fromJson(Map<String, dynamic>.from(item)),
        );
      }
      if (parsed.length >= maxSlots) break;
    }
    return UserFacialBiometricProfile(
      profileKey: (json['profileKey'] ?? 'local_actor').toString(),
      sessions: parsed,
      fusedTemplate: json['fusedTemplate'] is Map
          ? FusedFacialSuperTemplate.fromJson(
              Map<String, dynamic>.from(json['fusedTemplate'] as Map),
            )
          : null,
      isGuestSession: json['isGuestSession'] == true,
      lastActiveAt:
          DateTime.tryParse(json['lastActiveAt']?.toString() ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
      expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? '')?.toUtc(),
    );
  }
}

/// Single timestamped 6-stage Forensic Vocal Biometric Recording Session (1 of up to 3 slots).
class VocalCalibrationSession {
  final String sessionId;
  final DateTime capturedAt;
  final double durationSeconds;
  final double audioSnrDb;
  final double qualitySnrScore;
  final int voicedFrameCount;

  // Stage 1: Room Acoustics
  final double noiseFloorDbfs;

  // Stage 2: Conversational Truth Baseline (eGeMAPS + Forensic Phonetics)
  final double f0MeanHz;
  final double f0StdHz;
  final double jitterLocalPct;
  final double shimmerLocalPct;
  final double hnrMeanDb;
  final double spectralCentroidHz;
  final double spectralSlopeDb;
  final double conversationalDbfs;
  final double speechRateSyllablesPerSec;
  final double pauseRatio;

  // Stage 3: Intimate Whisper & Subtext
  final double whisperDbfs;
  final double whisperHnrDb;
  final double whisperSnrMarginDb;

  // Stage 4: Peak Theatrical Projection
  final double peakProjectionDbfs;
  final double peakF0Hz;
  final double personalDynamicRangeDb;
  final double peakSpectralCentroidHz;

  // Stage 5: Controlled Deception / Poker-Face Stress Signature
  final double bluffF0ShiftSemitones;
  final double bluffJitterDeltaPct;
  final double bluffShimmerDeltaPct;
  final double bluffHnrDeltaDb;
  final double bluffPauseLatencyShiftMs;

  // Stage 6: Emotional Pivot & Inflection Agility
  final double pivotReactionLatencyMs;
  final double pitchAgilitySemitonesPerSec;

  // Optional per-metric variance map captured across frames for exact fusion
  final Map<String, double> metricVariances;

  const VocalCalibrationSession({
    required this.sessionId,
    required this.capturedAt,
    required this.durationSeconds,
    required this.audioSnrDb,
    required this.qualitySnrScore,
    required this.voicedFrameCount,
    required this.noiseFloorDbfs,
    required this.f0MeanHz,
    required this.f0StdHz,
    required this.jitterLocalPct,
    required this.shimmerLocalPct,
    required this.hnrMeanDb,
    required this.spectralCentroidHz,
    required this.spectralSlopeDb,
    required this.conversationalDbfs,
    required this.speechRateSyllablesPerSec,
    required this.pauseRatio,
    required this.whisperDbfs,
    required this.whisperHnrDb,
    required this.whisperSnrMarginDb,
    required this.peakProjectionDbfs,
    required this.peakF0Hz,
    required this.personalDynamicRangeDb,
    required this.peakSpectralCentroidHz,
    required this.bluffF0ShiftSemitones,
    required this.bluffJitterDeltaPct,
    required this.bluffShimmerDeltaPct,
    required this.bluffHnrDeltaDb,
    required this.bluffPauseLatencyShiftMs,
    required this.pivotReactionLatencyMs,
    required this.pitchAgilitySemitonesPerSec,
    this.metricVariances = const <String, double>{},
  });

  bool get isHardwareVerified => voicedFrameCount >= 12 && qualitySnrScore >= 0.2;

  String get formattedDate {
    final local = capturedAt.toLocal();
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = months[(local.month - 1).clamp(0, 11).toInt()];
    return '$m ${local.day} · ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sessionId': sessionId,
        'capturedAt': capturedAt.toUtc().toIso8601String(),
        'durationSeconds': double.parse(durationSeconds.toStringAsFixed(1)),
        'audioSnrDb': double.parse(audioSnrDb.toStringAsFixed(2)),
        'qualitySnrScore': double.parse(
          qualitySnrScore.clamp(0.2, 1.0).toDouble().toStringAsFixed(3),
        ),
        'voicedFrameCount': voicedFrameCount,
        'noiseFloorDbfs': double.parse(noiseFloorDbfs.toStringAsFixed(2)),
        'f0MeanHz': double.parse(f0MeanHz.toStringAsFixed(2)),
        'f0StdHz': double.parse(f0StdHz.toStringAsFixed(2)),
        'jitterLocalPct': double.parse(jitterLocalPct.toStringAsFixed(3)),
        'shimmerLocalPct': double.parse(shimmerLocalPct.toStringAsFixed(3)),
        'hnrMeanDb': double.parse(hnrMeanDb.toStringAsFixed(2)),
        'spectralCentroidHz':
            double.parse(spectralCentroidHz.toStringAsFixed(1)),
        'spectralSlopeDb': double.parse(spectralSlopeDb.toStringAsFixed(2)),
        'conversationalDbfs':
            double.parse(conversationalDbfs.toStringAsFixed(2)),
        'speechRateSyllablesPerSec':
            double.parse(speechRateSyllablesPerSec.toStringAsFixed(2)),
        'pauseRatio': double.parse(pauseRatio.toStringAsFixed(3)),
        'whisperDbfs': double.parse(whisperDbfs.toStringAsFixed(2)),
        'whisperHnrDb': double.parse(whisperHnrDb.toStringAsFixed(2)),
        'whisperSnrMarginDb':
            double.parse(whisperSnrMarginDb.toStringAsFixed(2)),
        'peakProjectionDbfs':
            double.parse(peakProjectionDbfs.toStringAsFixed(2)),
        'peakF0Hz': double.parse(peakF0Hz.toStringAsFixed(2)),
        'personalDynamicRangeDb':
            double.parse(personalDynamicRangeDb.toStringAsFixed(2)),
        'peakSpectralCentroidHz':
            double.parse(peakSpectralCentroidHz.toStringAsFixed(1)),
        'bluffF0ShiftSemitones':
            double.parse(bluffF0ShiftSemitones.toStringAsFixed(3)),
        'bluffJitterDeltaPct':
            double.parse(bluffJitterDeltaPct.toStringAsFixed(3)),
        'bluffShimmerDeltaPct':
            double.parse(bluffShimmerDeltaPct.toStringAsFixed(3)),
        'bluffHnrDeltaDb': double.parse(bluffHnrDeltaDb.toStringAsFixed(2)),
        'bluffPauseLatencyShiftMs':
            double.parse(bluffPauseLatencyShiftMs.toStringAsFixed(1)),
        'pivotReactionLatencyMs':
            double.parse(pivotReactionLatencyMs.toStringAsFixed(1)),
        'pitchAgilitySemitonesPerSec':
            double.parse(pitchAgilitySemitonesPerSec.toStringAsFixed(2)),
        'metricVariances': metricVariances,
      };

  factory VocalCalibrationSession.fromJson(Map<String, dynamic> json) {
    final rawVars = json['metricVariances'];
    final vars = <String, double>{};
    if (rawVars is Map) {
      rawVars.forEach((k, v) {
        if (v is num && v.isFinite) {
          vars[k.toString()] = math.max(0.0, v.toDouble());
        }
      });
    }
    return VocalCalibrationSession(
      sessionId: (json['sessionId'] ?? 'vocal_slot_1').toString(),
      capturedAt:
          DateTime.tryParse(json['capturedAt']?.toString() ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
      durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 90.0,
      audioSnrDb: (json['audioSnrDb'] as num?)?.toDouble() ?? 22.0,
      qualitySnrScore: ((json['qualitySnrScore'] as num?)?.toDouble() ?? 0.78)
          .clamp(0.2, 1.0)
          .toDouble(),
      voicedFrameCount: (json['voicedFrameCount'] as num?)?.toInt() ?? 0,
      noiseFloorDbfs: (json['noiseFloorDbfs'] as num?)?.toDouble() ?? -52.0,
      f0MeanHz: (json['f0MeanHz'] as num?)?.toDouble() ?? 155.0,
      f0StdHz: (json['f0StdHz'] as num?)?.toDouble() ?? 22.0,
      jitterLocalPct: (json['jitterLocalPct'] as num?)?.toDouble() ?? 0.75,
      shimmerLocalPct: (json['shimmerLocalPct'] as num?)?.toDouble() ?? 3.4,
      hnrMeanDb: (json['hnrMeanDb'] as num?)?.toDouble() ?? 15.5,
      spectralCentroidHz:
          (json['spectralCentroidHz'] as num?)?.toDouble() ?? 1180.0,
      spectralSlopeDb: (json['spectralSlopeDb'] as num?)?.toDouble() ?? -9.5,
      conversationalDbfs:
          (json['conversationalDbfs'] as num?)?.toDouble() ?? -24.0,
      speechRateSyllablesPerSec:
          (json['speechRateSyllablesPerSec'] as num?)?.toDouble() ?? 3.6,
      pauseRatio: (json['pauseRatio'] as num?)?.toDouble() ?? 0.22,
      whisperDbfs: (json['whisperDbfs'] as num?)?.toDouble() ?? -38.0,
      whisperHnrDb: (json['whisperHnrDb'] as num?)?.toDouble() ?? 8.5,
      whisperSnrMarginDb:
          (json['whisperSnrMarginDb'] as num?)?.toDouble() ?? 14.0,
      peakProjectionDbfs:
          (json['peakProjectionDbfs'] as num?)?.toDouble() ?? -9.5,
      peakF0Hz: (json['peakF0Hz'] as num?)?.toDouble() ?? 225.0,
      personalDynamicRangeDb:
          (json['personalDynamicRangeDb'] as num?)?.toDouble() ?? 28.5,
      peakSpectralCentroidHz:
          (json['peakSpectralCentroidHz'] as num?)?.toDouble() ?? 1850.0,
      bluffF0ShiftSemitones:
          (json['bluffF0ShiftSemitones'] as num?)?.toDouble() ?? 0.9,
      bluffJitterDeltaPct:
          (json['bluffJitterDeltaPct'] as num?)?.toDouble() ?? 0.25,
      bluffShimmerDeltaPct:
          (json['bluffShimmerDeltaPct'] as num?)?.toDouble() ?? 0.85,
      bluffHnrDeltaDb: (json['bluffHnrDeltaDb'] as num?)?.toDouble() ?? -1.4,
      bluffPauseLatencyShiftMs:
          (json['bluffPauseLatencyShiftMs'] as num?)?.toDouble() ?? 140.0,
      pivotReactionLatencyMs:
          (json['pivotReactionLatencyMs'] as num?)?.toDouble() ?? 420.0,
      pitchAgilitySemitonesPerSec:
          (json['pitchAgilitySemitonesPerSec'] as num?)?.toDouble() ?? 7.8,
      metricVariances: vars,
    );
  }
}

/// Fused Forensic Vocal Biometric Super-Template computed across 1..3 slots.
class FusedVocalSuperTemplate {
  final int slotsUsed;
  final int totalVoicedFrames;
  final double confidenceScorePct;
  final double crossSessionStabilityIndex;
  final DateTime fusedAt;

  final BiometricMetricStats noiseFloorDbfs;
  final BiometricMetricStats f0MeanHz;
  final BiometricMetricStats f0StdHz;
  final BiometricMetricStats jitterLocalPct;
  final BiometricMetricStats shimmerLocalPct;
  final BiometricMetricStats hnrMeanDb;
  final BiometricMetricStats spectralCentroidHz;
  final BiometricMetricStats spectralSlopeDb;
  final BiometricMetricStats conversationalDbfs;
  final BiometricMetricStats speechRateSyllablesPerSec;
  final BiometricMetricStats pauseRatio;
  final BiometricMetricStats whisperDbfs;
  final BiometricMetricStats whisperHnrDb;
  final BiometricMetricStats whisperSnrMarginDb;
  final BiometricMetricStats peakProjectionDbfs;
  final BiometricMetricStats peakF0Hz;
  final BiometricMetricStats personalDynamicRangeDb;
  final BiometricMetricStats peakSpectralCentroidHz;
  final BiometricMetricStats bluffF0ShiftSemitones;
  final BiometricMetricStats bluffJitterDeltaPct;
  final BiometricMetricStats bluffShimmerDeltaPct;
  final BiometricMetricStats bluffHnrDeltaDb;
  final BiometricMetricStats bluffPauseLatencyShiftMs;
  final BiometricMetricStats pivotReactionLatencyMs;
  final BiometricMetricStats pitchAgilitySemitonesPerSec;

  const FusedVocalSuperTemplate({
    required this.slotsUsed,
    required this.totalVoicedFrames,
    required this.confidenceScorePct,
    required this.crossSessionStabilityIndex,
    required this.fusedAt,
    required this.noiseFloorDbfs,
    required this.f0MeanHz,
    required this.f0StdHz,
    required this.jitterLocalPct,
    required this.shimmerLocalPct,
    required this.hnrMeanDb,
    required this.spectralCentroidHz,
    required this.spectralSlopeDb,
    required this.conversationalDbfs,
    required this.speechRateSyllablesPerSec,
    required this.pauseRatio,
    required this.whisperDbfs,
    required this.whisperHnrDb,
    required this.whisperSnrMarginDb,
    required this.peakProjectionDbfs,
    required this.peakF0Hz,
    required this.personalDynamicRangeDb,
    required this.peakSpectralCentroidHz,
    required this.bluffF0ShiftSemitones,
    required this.bluffJitterDeltaPct,
    required this.bluffShimmerDeltaPct,
    required this.bluffHnrDeltaDb,
    required this.bluffPauseLatencyShiftMs,
    required this.pivotReactionLatencyMs,
    required this.pitchAgilitySemitonesPerSec,
  });

  /// Voice register bucket for strictly anonymized normative corpus aggregation.
  String get voiceRegisterBucket {
    if (f0MeanHz.mean < 135.0) return 'low';
    if (f0MeanHz.mean > 205.0) return 'high';
    return 'mid';
  }

  /// Backward-compatible VoiceBaseline projection for existing UI/audio consumers.
  VoiceBaseline toLegacyVoiceBaseline() {
    final double deltaFromIdeal = -22.0 - conversationalDbfs.mean;
    final double recommendedGain =
        (1.0 + (deltaFromIdeal * 0.03)).clamp(0.75, 1.45).toDouble();
    return VoiceBaseline(
      ambientNoiseDb: noiseFloorDbfs.mean.clamp(-72.0, -24.0).toDouble(),
      normalSpeechDb: conversationalDbfs.mean.clamp(-46.0, -6.0).toDouble(),
      peakProjectionDb: peakProjectionDbfs.mean.clamp(-30.0, -0.5).toDouble(),
      dynamicRangeDb: personalDynamicRangeDb.mean.clamp(4.0, 54.0).toDouble(),
      recommendedMicGain: recommendedGain,
      calibratedAt: fusedAt.toUtc(),
      sampleCount: math.max(12, totalVoicedFrames),
      isCustomCalibrated: slotsUsed > 0 && totalVoicedFrames >= 12,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'slotsUsed': slotsUsed,
        'totalVoicedFrames': totalVoicedFrames,
        'confidenceScorePct': double.parse(confidenceScorePct.toStringAsFixed(1)),
        'crossSessionStabilityIndex':
            double.parse(crossSessionStabilityIndex.toStringAsFixed(3)),
        'voiceRegisterBucket': voiceRegisterBucket,
        'fusedAt': fusedAt.toUtc().toIso8601String(),
        'noiseFloorDbfs': noiseFloorDbfs.toJson(),
        'f0MeanHz': f0MeanHz.toJson(),
        'f0StdHz': f0StdHz.toJson(),
        'jitterLocalPct': jitterLocalPct.toJson(),
        'shimmerLocalPct': shimmerLocalPct.toJson(),
        'hnrMeanDb': hnrMeanDb.toJson(),
        'spectralCentroidHz': spectralCentroidHz.toJson(),
        'spectralSlopeDb': spectralSlopeDb.toJson(),
        'conversationalDbfs': conversationalDbfs.toJson(),
        'speechRateSyllablesPerSec': speechRateSyllablesPerSec.toJson(),
        'pauseRatio': pauseRatio.toJson(),
        'whisperDbfs': whisperDbfs.toJson(),
        'whisperHnrDb': whisperHnrDb.toJson(),
        'whisperSnrMarginDb': whisperSnrMarginDb.toJson(),
        'peakProjectionDbfs': peakProjectionDbfs.toJson(),
        'peakF0Hz': peakF0Hz.toJson(),
        'personalDynamicRangeDb': personalDynamicRangeDb.toJson(),
        'peakSpectralCentroidHz': peakSpectralCentroidHz.toJson(),
        'bluffF0ShiftSemitones': bluffF0ShiftSemitones.toJson(),
        'bluffJitterDeltaPct': bluffJitterDeltaPct.toJson(),
        'bluffShimmerDeltaPct': bluffShimmerDeltaPct.toJson(),
        'bluffHnrDeltaDb': bluffHnrDeltaDb.toJson(),
        'bluffPauseLatencyShiftMs': bluffPauseLatencyShiftMs.toJson(),
        'pivotReactionLatencyMs': pivotReactionLatencyMs.toJson(),
        'pitchAgilitySemitonesPerSec': pitchAgilitySemitonesPerSec.toJson(),
      };

  factory FusedVocalSuperTemplate.fromJson(Map<String, dynamic> json) {
    final frames = (json['totalVoicedFrames'] as num?)?.toInt() ?? 0;
    return FusedVocalSuperTemplate(
      slotsUsed: (json['slotsUsed'] as num?)?.toInt() ?? 1,
      totalVoicedFrames: frames,
      confidenceScorePct:
          (json['confidenceScorePct'] as num?)?.toDouble() ?? 78.0,
      crossSessionStabilityIndex:
          (json['crossSessionStabilityIndex'] as num?)?.toDouble() ?? 0.88,
      fusedAt: DateTime.tryParse(json['fusedAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      noiseFloorDbfs: BiometricMetricStats.fromJson(
        json['noiseFloorDbfs'],
        fallbackMean: -52.0,
        fallbackVariance: 6.0,
        fallbackCount: math.max(1, frames),
      ),
      f0MeanHz: BiometricMetricStats.fromJson(
        json['f0MeanHz'],
        fallbackMean: 155.0,
        fallbackVariance: 225.0,
        fallbackCount: math.max(1, frames),
      ),
      f0StdHz: BiometricMetricStats.fromJson(
        json['f0StdHz'],
        fallbackMean: 22.0,
        fallbackVariance: 25.0,
        fallbackCount: math.max(1, frames),
      ),
      jitterLocalPct: BiometricMetricStats.fromJson(
        json['jitterLocalPct'],
        fallbackMean: 0.75,
        fallbackVariance: 0.08,
        fallbackCount: math.max(1, frames),
      ),
      shimmerLocalPct: BiometricMetricStats.fromJson(
        json['shimmerLocalPct'],
        fallbackMean: 3.4,
        fallbackVariance: 0.64,
        fallbackCount: math.max(1, frames),
      ),
      hnrMeanDb: BiometricMetricStats.fromJson(
        json['hnrMeanDb'],
        fallbackMean: 15.5,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      spectralCentroidHz: BiometricMetricStats.fromJson(
        json['spectralCentroidHz'],
        fallbackMean: 1180.0,
        fallbackVariance: 18000.0,
        fallbackCount: math.max(1, frames),
      ),
      spectralSlopeDb: BiometricMetricStats.fromJson(
        json['spectralSlopeDb'],
        fallbackMean: -9.5,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      conversationalDbfs: BiometricMetricStats.fromJson(
        json['conversationalDbfs'],
        fallbackMean: -24.0,
        fallbackVariance: 9.0,
        fallbackCount: math.max(1, frames),
      ),
      speechRateSyllablesPerSec: BiometricMetricStats.fromJson(
        json['speechRateSyllablesPerSec'],
        fallbackMean: 3.6,
        fallbackVariance: 0.36,
        fallbackCount: math.max(1, frames),
      ),
      pauseRatio: BiometricMetricStats.fromJson(
        json['pauseRatio'],
        fallbackMean: 0.22,
        fallbackVariance: 0.008,
        fallbackCount: math.max(1, frames),
      ),
      whisperDbfs: BiometricMetricStats.fromJson(
        json['whisperDbfs'],
        fallbackMean: -38.0,
        fallbackVariance: 9.0,
        fallbackCount: math.max(1, frames),
      ),
      whisperHnrDb: BiometricMetricStats.fromJson(
        json['whisperHnrDb'],
        fallbackMean: 8.5,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
      whisperSnrMarginDb: BiometricMetricStats.fromJson(
        json['whisperSnrMarginDb'],
        fallbackMean: 14.0,
        fallbackVariance: 9.0,
        fallbackCount: math.max(1, frames),
      ),
      peakProjectionDbfs: BiometricMetricStats.fromJson(
        json['peakProjectionDbfs'],
        fallbackMean: -9.5,
        fallbackVariance: 9.0,
        fallbackCount: math.max(1, frames),
      ),
      peakF0Hz: BiometricMetricStats.fromJson(
        json['peakF0Hz'],
        fallbackMean: 225.0,
        fallbackVariance: 400.0,
        fallbackCount: math.max(1, frames),
      ),
      personalDynamicRangeDb: BiometricMetricStats.fromJson(
        json['personalDynamicRangeDb'],
        fallbackMean: 28.5,
        fallbackVariance: 12.0,
        fallbackCount: math.max(1, frames),
      ),
      peakSpectralCentroidHz: BiometricMetricStats.fromJson(
        json['peakSpectralCentroidHz'],
        fallbackMean: 1850.0,
        fallbackVariance: 40000.0,
        fallbackCount: math.max(1, frames),
      ),
      bluffF0ShiftSemitones: BiometricMetricStats.fromJson(
        json['bluffF0ShiftSemitones'],
        fallbackMean: 0.9,
        fallbackVariance: 0.25,
        fallbackCount: math.max(1, frames),
      ),
      bluffJitterDeltaPct: BiometricMetricStats.fromJson(
        json['bluffJitterDeltaPct'],
        fallbackMean: 0.25,
        fallbackVariance: 0.04,
        fallbackCount: math.max(1, frames),
      ),
      bluffShimmerDeltaPct: BiometricMetricStats.fromJson(
        json['bluffShimmerDeltaPct'],
        fallbackMean: 0.85,
        fallbackVariance: 0.25,
        fallbackCount: math.max(1, frames),
      ),
      bluffHnrDeltaDb: BiometricMetricStats.fromJson(
        json['bluffHnrDeltaDb'],
        fallbackMean: -1.4,
        fallbackVariance: 1.0,
        fallbackCount: math.max(1, frames),
      ),
      bluffPauseLatencyShiftMs: BiometricMetricStats.fromJson(
        json['bluffPauseLatencyShiftMs'],
        fallbackMean: 140.0,
        fallbackVariance: 2500.0,
        fallbackCount: math.max(1, frames),
      ),
      pivotReactionLatencyMs: BiometricMetricStats.fromJson(
        json['pivotReactionLatencyMs'],
        fallbackMean: 420.0,
        fallbackVariance: 12000.0,
        fallbackCount: math.max(1, frames),
      ),
      pitchAgilitySemitonesPerSec: BiometricMetricStats.fromJson(
        json['pitchAgilitySemitonesPerSec'],
        fallbackMean: 7.8,
        fallbackVariance: 4.0,
        fallbackCount: math.max(1, frames),
      ),
    );
  }
}

/// 3-Slot Container for an actor's Forensic Vocal recordings + fused super-template.
class UserVocalBiometricProfile {
  static const int maxSlots = 3;

  final String profileKey;
  final List<VocalCalibrationSession> sessions;
  final FusedVocalSuperTemplate? fusedTemplate;
  final bool isGuestSession;
  final DateTime lastActiveAt;
  final DateTime? expiresAt;

  const UserVocalBiometricProfile({
    required this.profileKey,
    this.sessions = const <VocalCalibrationSession>[],
    this.fusedTemplate,
    this.isGuestSession = false,
    required this.lastActiveAt,
    this.expiresAt,
  });

  bool get isCalibrated =>
      sessions.isNotEmpty &&
      fusedTemplate != null &&
      fusedTemplate!.slotsUsed > 0;

  int get slotCount => sessions.length;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': 2,
        'profileKey': profileKey,
        'maxSlots': maxSlots,
        'sessions': sessions.map((s) => s.toJson()).toList(growable: false),
        if (fusedTemplate != null) 'fusedTemplate': fusedTemplate!.toJson(),
        'isGuestSession': isGuestSession,
        'lastActiveAt': lastActiveAt.toUtc().toIso8601String(),
        if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
      };

  factory UserVocalBiometricProfile.fromJson(Map<String, dynamic> json) {
    final rawSessions = (json['sessions'] as List?) ?? const <dynamic>[];
    final parsed = <VocalCalibrationSession>[];
    for (final item in rawSessions) {
      if (item is Map) {
        parsed.add(
          VocalCalibrationSession.fromJson(Map<String, dynamic>.from(item)),
        );
      }
      if (parsed.length >= maxSlots) break;
    }
    return UserVocalBiometricProfile(
      profileKey: (json['profileKey'] ?? 'local_actor').toString(),
      sessions: parsed,
      fusedTemplate: json['fusedTemplate'] is Map
          ? FusedVocalSuperTemplate.fromJson(
              Map<String, dynamic>.from(json['fusedTemplate'] as Map),
            )
          : null,
      isGuestSession: json['isGuestSession'] == true,
      lastActiveAt:
          DateTime.tryParse(json['lastActiveAt']?.toString() ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
      expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? '')?.toUtc(),
    );
  }
}

/// Real-time pose-compensated facial Z-scores computed against the actor's
/// fused 3D facial super-template.
class PoseCompensatedFacialZScores {
  final double zSmile;
  final double zBrow;
  final double zEyeOpen;
  final double zMouth;
  final double compensatedBrowGap;
  final double compensatedEyeOpen;
  final double duchenneAuthenticityIndex;
  final double expressiveCeilingUtilizationPct;
  final double mahalanobisAffectiveDistance;

  const PoseCompensatedFacialZScores({
    required this.zSmile,
    required this.zBrow,
    required this.zEyeOpen,
    required this.zMouth,
    required this.compensatedBrowGap,
    required this.compensatedEyeOpen,
    required this.duchenneAuthenticityIndex,
    required this.expressiveCeilingUtilizationPct,
    required this.mahalanobisAffectiveDistance,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'zSmile': double.parse(zSmile.toStringAsFixed(3)),
        'zBrow': double.parse(zBrow.toStringAsFixed(3)),
        'zEyeOpen': double.parse(zEyeOpen.toStringAsFixed(3)),
        'zMouth': double.parse(zMouth.toStringAsFixed(3)),
        'compensatedBrowGap':
            double.parse(compensatedBrowGap.toStringAsFixed(4)),
        'compensatedEyeOpen':
            double.parse(compensatedEyeOpen.toStringAsFixed(4)),
        'duchenneAuthenticityIndex':
            double.parse(duchenneAuthenticityIndex.toStringAsFixed(3)),
        'expressiveCeilingUtilizationPct':
            double.parse(expressiveCeilingUtilizationPct.toStringAsFixed(1)),
        'mahalanobisAffectiveDistance':
            double.parse(mahalanobisAffectiveDistance.toStringAsFixed(3)),
      };
}

/// Real-time forensic vocal Z-scores computed against the actor's fused
/// vocal super-template.
class ForensicVocalZScores {
  final double zF0Semitones;
  final double zDynamicRange;
  final double zJitterStress;
  final double zShimmerTension;
  final double zHnrClarity;
  final double zSpeechRate;
  final double deceptionStrainIndex;
  final double vocalCeilingUtilizationPct;
  final double mahalanobisVocalDistance;

  const ForensicVocalZScores({
    required this.zF0Semitones,
    required this.zDynamicRange,
    required this.zJitterStress,
    required this.zShimmerTension,
    required this.zHnrClarity,
    required this.zSpeechRate,
    required this.deceptionStrainIndex,
    required this.vocalCeilingUtilizationPct,
    required this.mahalanobisVocalDistance,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'zF0Semitones': double.parse(zF0Semitones.toStringAsFixed(3)),
        'zDynamicRange': double.parse(zDynamicRange.toStringAsFixed(3)),
        'zJitterStress': double.parse(zJitterStress.toStringAsFixed(3)),
        'zShimmerTension': double.parse(zShimmerTension.toStringAsFixed(3)),
        'zHnrClarity': double.parse(zHnrClarity.toStringAsFixed(3)),
        'zSpeechRate': double.parse(zSpeechRate.toStringAsFixed(3)),
        'deceptionStrainIndex':
            double.parse(deceptionStrainIndex.toStringAsFixed(3)),
        'vocalCeilingUtilizationPct':
            double.parse(vocalCeilingUtilizationPct.toStringAsFixed(1)),
        'mahalanobisVocalDistance':
            double.parse(mahalanobisVocalDistance.toStringAsFixed(3)),
      };
}

/// Cached population acting norms returned from Supabase `get_global_acting_norms()`
/// (using research-backed cold-start Bayesian priors when corpus sampleCount < 25).
class GlobalActingNormsSnapshot {
  final int sampleCount;
  final double bayesianCorpusWeight;
  final Map<String, dynamic> facialNorms;
  final Map<String, dynamic> vocalNorms;
  final Map<String, dynamic> scorePercentiles;
  final DateTime fetchedAt;

  const GlobalActingNormsSnapshot({
    required this.sampleCount,
    required this.bayesianCorpusWeight,
    required this.facialNorms,
    required this.vocalNorms,
    required this.scorePercentiles,
    required this.fetchedAt,
  });

  factory GlobalActingNormsSnapshot.coldStartResearchPriors() {
    return GlobalActingNormsSnapshot(
      sampleCount: 0,
      bayesianCorpusWeight: 0.0,
      facialNorms: const <String, dynamic>{
        'mahalanobisAffectiveMean': 2.15,
        'mahalanobisAffectiveP75': 3.10,
        'mahalanobisAffectiveP90': 4.25,
        'expressiveCeilingUtilizationMeanPct': 62.0,
        'duchenneAuthenticityMean': 0.72,
      },
      vocalNorms: const <String, dynamic>{
        'dynamicRangeDbMean': 16.5,
        'dynamicRangeDbP75': 22.0,
        'dynamicRangeDbP90': 27.5,
        'f0ModulationSemitonesMean': 3.2,
        'hnrDbMean': 14.8,
        'jitterLocalPctMean': 0.85,
        'shimmerLocalPctMean': 3.6,
        'speechRateSyllablesPerSecMean': 3.6,
      },
      scorePercentiles: const <String, dynamic>{
        'p25': 58.0,
        'p50': 73.5,
        'p75': 84.0,
        'p90': 91.5,
      },
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sampleCount': sampleCount,
        'bayesianCorpusWeight':
            double.parse(bayesianCorpusWeight.toStringAsFixed(3)),
        'facialNorms': facialNorms,
        'vocalNorms': vocalNorms,
        'scorePercentiles': scorePercentiles,
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      };

  factory GlobalActingNormsSnapshot.fromJson(Map<String, dynamic> json) {
    final fallback = GlobalActingNormsSnapshot.coldStartResearchPriors();
    return GlobalActingNormsSnapshot(
      sampleCount: (json['sampleCount'] as num?)?.toInt() ??
          (json['sample_count'] as num?)?.toInt() ??
          0,
      bayesianCorpusWeight:
          (json['bayesianCorpusWeight'] as num?)?.toDouble() ??
              (json['bayesian_corpus_weight'] as num?)?.toDouble() ??
              0.0,
      facialNorms: json['facialNorms'] is Map
          ? Map<String, dynamic>.from(json['facialNorms'] as Map)
          : (json['facial_norms'] is Map
              ? Map<String, dynamic>.from(json['facial_norms'] as Map)
              : fallback.facialNorms),
      vocalNorms: json['vocalNorms'] is Map
          ? Map<String, dynamic>.from(json['vocalNorms'] as Map)
          : (json['vocal_norms'] is Map
              ? Map<String, dynamic>.from(json['vocal_norms'] as Map)
              : fallback.vocalNorms),
      scorePercentiles: json['scorePercentiles'] is Map
          ? Map<String, dynamic>.from(json['scorePercentiles'] as Map)
          : (json['score_percentiles'] is Map
              ? Map<String, dynamic>.from(json['score_percentiles'] as Map)
              : fallback.scorePercentiles),
      fetchedAt: DateTime.tryParse(json['fetchedAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}
