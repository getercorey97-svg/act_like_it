import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'biometric_calibration_models.dart';

/// Top-level Isolate entry point for fusing 1..3 Facial Calibration Sessions.
Map<String, dynamic> _fuseFacialSessionsIsolate(Map<String, dynamic> payload) {
  final rawList = (payload['sessions'] as List?) ?? const <dynamic>[];
  final sessions = rawList
      .whereType<Map>()
      .map((m) => FacialCalibrationSession.fromJson(Map<String, dynamic>.from(m)))
      .toList(growable: false);
  final fused = BiometricFusionEngine.fuseFacialSessions(sessions);
  return fused?.toJson() ?? <String, dynamic>{};
}

/// Top-level Isolate entry point for fusing 1..3 Forensic Vocal Calibration Sessions.
Map<String, dynamic> _fuseVocalSessionsIsolate(Map<String, dynamic> payload) {
  final rawList = (payload['sessions'] as List?) ?? const <dynamic>[];
  final sessions = rawList
      .whereType<Map>()
      .map((m) => VocalCalibrationSession.fromJson(Map<String, dynamic>.from(m)))
      .toList(growable: false);
  final fused = BiometricFusionEngine.fuseVocalSessions(sessions);
  return fused?.toJson() ?? <String, dynamic>{};
}

/// Mathematical Super-Template Fusion & Live Biometric Normalization Engine.
///
/// Implements exact:
/// 1. Quality- & Precision-Weighted Inverse-Variance Fusion:
///    `w_{k,j} = (q_k * n_k) / max(sigma_{k,j}^2, 1e-5)`
///    `mu_fused = sum(w_{k,j} * mu_{k,j}) / sum(w_{k,j})`
/// 2. Chan-Golub-LeVeque Law of Total Variance:
///    `sigma_fused^2 = sum(w_{k,j} * (sigma_{k,j}^2 + (mu_{k,j} - mu_fused)^2)) / sum(w_{k,j})`
/// 3. 3D Head-Yaw & Head-Pitch Piecewise Pose Compensation so side-profile
///    acting and dramatic tilts never generate false brow/eye/smile readings.
/// 4. Per-AU Facial & Forensic Vocal Personal Z-Scores + Mahalanobis Distances.
class BiometricFusionEngine {
  static const double _kMinVarianceFloor = 1e-5;

  /// Fuses a single scalar metric across M sessions using exact inverse-variance
  /// weighting + Chan-Golub-LeVeque law of total variance.
  static BiometricMetricStats fuseMetricStats(
    List<({double quality, BiometricMetricStats stats})> inputs,
  ) {
    if (inputs.isEmpty) {
      return const BiometricMetricStats(
        mean: 0.0,
        variance: 0.0025,
        sampleCount: 1,
      );
    }

    double sumW = 0.0;
    double sumWMu = 0.0;
    int totalN = 0;
    final weights = <double>[];

    for (final item in inputs) {
      final double q = item.quality.clamp(0.2, 1.0).toDouble();
      final int n = math.max(1, item.stats.sampleCount);
      final double v = math.max(item.stats.variance, _kMinVarianceFloor);
      final double w = (q * n) / v;
      weights.add(w);
      sumW += w;
      sumWMu += w * item.stats.mean;
      totalN += n;
    }

    if (sumW <= 0.0 || !sumW.isFinite) {
      final first = inputs.first.stats;
      return BiometricMetricStats(
        mean: first.mean,
        variance: math.max(first.variance, _kMinVarianceFloor),
        sampleCount: math.max(1, totalN),
      );
    }

    final double muFused = sumWMu / sumW;
    double sumTotalVarNum = 0.0;
    for (int i = 0; i < inputs.length; i++) {
      final double sigmaSq =
          math.max(inputs[i].stats.variance, _kMinVarianceFloor);
      final double delta = inputs[i].stats.mean - muFused;
      sumTotalVarNum += weights[i] * (sigmaSq + (delta * delta));
    }
    final double varFused = math.max(_kMinVarianceFloor, sumTotalVarNum / sumW);

    return BiometricMetricStats(
      mean: muFused,
      variance: varFused,
      sampleCount: math.max(1, totalN),
    );
  }

  static double _weightedScalar(
    List<({double weight, double value})> inputs,
    double fallback,
  ) {
    double sumW = 0.0;
    double sumWV = 0.0;
    for (final item in inputs) {
      if (!item.value.isFinite || !item.weight.isFinite || item.weight <= 0) {
        continue;
      }
      sumW += item.weight;
      sumWV += item.weight * item.value;
    }
    return sumW > 0.0 ? (sumWV / sumW) : fallback;
  }

  /// Computes confidence score (1 slot: 72-82%, 2 slots: 87-93%, 3 slots: 95-99%)
  /// and cross-session stability index (`0.40..1.0`).
  static ({double confidencePct, double stabilityIndex})
      _computeConfidenceAndStability({
    required int slotCount,
    required double avgQuality,
    required double normalizedCrossSessionDrift,
  }) {
    final double stability =
        (1.0 - normalizedCrossSessionDrift.clamp(0.0, 0.60)).clamp(0.40, 1.0).toDouble();
    final double qNorm = ((avgQuality - 0.2) / 0.8).clamp(0.0, 1.0).toDouble();
    final double blend = (qNorm * 0.65) + (stability * 0.35);

    double confidence;
    if (slotCount <= 1) {
      confidence = 72.0 + (blend * 10.0); // 72..82%
    } else if (slotCount == 2) {
      confidence = 87.0 + (blend * 6.0); // 87..93%
    } else {
      confidence = 95.0 + (blend * 4.0); // 95..99% Master Biometric Lock
    }

    return (
      confidencePct: confidence.clamp(72.0, 99.0).toDouble(),
      stabilityIndex: stability,
    );
  }

  /// Synchronous pure-Dart fusion of 1..3 3D Facial Calibration Sessions.
  static FusedFacialSuperTemplate? fuseFacialSessions(
    List<FacialCalibrationSession> sessions,
  ) {
    if (sessions.isEmpty) return null;
    final active = sessions.take(UserFacialBiometricProfile.maxSlots).toList();

    BiometricMetricStats fuseField(
      BiometricMetricStats Function(FacialCalibrationSession s) selector,
    ) {
      return fuseMetricStats(
        active
            .map((s) => (quality: s.qualitySnrScore, stats: selector(s)))
            .toList(growable: false),
      );
    }

    final smile = fuseField((s) => s.smileProb);
    final leftEye = fuseField((s) => s.leftEyeOpen);
    final rightEye = fuseField((s) => s.rightEyeOpen);
    final browGap = fuseField((s) => s.browGapNorm);
    final mouth = fuseField((s) => s.mouthApertureNorm);
    final eyeAsym = fuseField((s) => s.eyeAsymmetry);
    final faceScale = fuseField((s) => s.faceScaleRatio);
    final pitch = fuseField((s) => s.headPitch);
    final yaw = fuseField((s) => s.headYaw);
    final roll = fuseField((s) => s.headRoll);

    double sessionWeight(FacialCalibrationSession s) =>
        s.qualitySnrScore.clamp(0.2, 1.0).toDouble() *
        math.max(1, s.totalValidFrames);

    FacialProfileAnchor fuseProfileAnchor(
      FacialProfileAnchor Function(FacialCalibrationSession s) pick,
      double defaultYaw,
    ) {
      int totalN = 0;
      for (final s in active) {
        totalN += math.max(0, pick(s).sampleCount);
      }
      double wFor(FacialCalibrationSession s) =>
          s.qualitySnrScore * math.max(1, pick(s).sampleCount);
      return FacialProfileAnchor(
        yawMean: _weightedScalar(
          active.map((s) => (weight: wFor(s), value: pick(s).yawMean)).toList(),
          defaultYaw,
        ),
        browGapAtAngle: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).browGapAtAngle))
              .toList(),
          browGap.mean,
        ),
        eyeOpenVisible: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).eyeOpenVisible))
              .toList(),
          (leftEye.mean + rightEye.mean) * 0.5,
        ),
        cheekContourRatio: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).cheekContourRatio))
              .toList(),
          0.44,
        ),
        jawProfileWidthRatio: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).jawProfileWidthRatio))
              .toList(),
          0.38,
        ),
        smileAtAngle: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).smileAtAngle))
              .toList(),
          smile.mean,
        ),
        sampleCount: totalN,
      );
    }

    FacialPitchAnchor fusePitchAnchor(
      FacialPitchAnchor Function(FacialCalibrationSession s) pick,
      double defaultPitch,
    ) {
      int totalN = 0;
      for (final s in active) {
        totalN += math.max(0, pick(s).sampleCount);
      }
      double wFor(FacialCalibrationSession s) =>
          s.qualitySnrScore * math.max(1, pick(s).sampleCount);
      return FacialPitchAnchor(
        pitchMean: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).pitchMean))
              .toList(),
          defaultPitch,
        ),
        browGapAtPitch: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).browGapAtPitch))
              .toList(),
          browGap.mean,
        ),
        eyeOpenAtPitch: _weightedScalar(
          active
              .map((s) => (weight: wFor(s), value: pick(s).eyeOpenAtPitch))
              .toList(),
          (leftEye.mean + rightEye.mean) * 0.5,
        ),
        sampleCount: totalN,
      );
    }

    final leftAnchor =
        fuseProfileAnchor((s) => s.leftProfileAnchor, -32.0);
    final rightAnchor =
        fuseProfileAnchor((s) => s.rightProfileAnchor, 32.0);
    final upAnchor = fusePitchAnchor((s) => s.pitchUpAnchor, 18.0);
    final downAnchor = fusePitchAnchor((s) => s.pitchDownAnchor, -18.0);

    // Cross-session drift across key resting vectors (smile, brow, eye)
    double drift = 0.0;
    if (active.length > 1) {
      double acc = 0.0;
      for (final s in active) {
        acc += (s.smileProb.mean - smile.mean).abs() +
            (s.browGapNorm.mean - browGap.mean).abs() * 2.0 +
            (s.leftEyeOpen.mean - leftEye.mean).abs();
      }
      drift = (acc / active.length).clamp(0.0, 0.6).toDouble();
    }

    final double avgQ = active.fold<double>(0.0, (a, s) => a + s.qualitySnrScore) /
        active.length;
    final int totalFrames =
        active.fold<int>(0, (a, s) => a + s.totalValidFrames);
    final conf = _computeConfidenceAndStability(
      slotCount: active.length,
      avgQuality: avgQ,
      normalizedCrossSessionDrift: drift,
    );

    return FusedFacialSuperTemplate(
      slotsUsed: active.length,
      totalFrames: totalFrames,
      confidenceScorePct: conf.confidencePct,
      crossSessionStabilityIndex: conf.stabilityIndex,
      fusedAt: DateTime.now().toUtc(),
      smileProb: smile,
      leftEyeOpen: leftEye,
      rightEyeOpen: rightEye,
      browGapNorm: browGap,
      mouthApertureNorm: mouth,
      eyeAsymmetry: eyeAsym,
      faceScaleRatio: faceScale,
      headPitch: pitch,
      headYaw: yaw,
      headRoll: roll,
      leftProfileAnchor: leftAnchor,
      rightProfileAnchor: rightAnchor,
      pitchUpAnchor: upAnchor,
      pitchDownAnchor: downAnchor,
      yawBrowCorrectionSlope: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.yawBrowCorrectionSlope))
            .toList(),
        0.0,
      ),
      yawEyeCorrectionSlope: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.yawEyeCorrectionSlope))
            .toList(),
        0.0,
      ),
      pitchBrowCorrectionSlope: _weightedScalar(
        active
            .map(
              (s) => (weight: sessionWeight(s), value: s.pitchBrowCorrectionSlope),
            )
            .toList(),
        0.0,
      ),
      pitchEyeCorrectionSlope: _weightedScalar(
        active
            .map(
              (s) => (weight: sessionWeight(s), value: s.pitchEyeCorrectionSlope),
            )
            .toList(),
        0.0,
      ),
      duchennePeakSmile: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.duchennePeakSmile))
            .toList(),
        0.86,
      ),
      duchenneEyeSquintDelta: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.duchenneEyeSquintDelta))
            .toList(),
        -0.18,
      ),
      forcedSmirkSmile: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.forcedSmirkSmile))
            .toList(),
        0.56,
      ),
      forcedSmirkEyeSquintDelta: _weightedScalar(
        active
            .map(
              (s) =>
                  (weight: sessionWeight(s), value: s.forcedSmirkEyeSquintDelta),
            )
            .toList(),
        -0.03,
      ),
      personalStoneFacedThreshold: _weightedScalar(
        active
            .map(
              (s) => (
                weight: sessionWeight(s),
                value: s.personalStoneFacedThreshold,
              ),
            )
            .toList(),
        (smile.mean + 0.42).clamp(0.55, 0.90).toDouble(),
      ),
      angerBrowFurrowMin: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.angerBrowFurrowMin))
            .toList(),
        math.max(0.12, browGap.mean - 0.10),
      ),
      shockBrowLiftMax: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.shockBrowLiftMax))
            .toList(),
        math.min(0.62, browGap.mean + 0.11),
      ),
      griefInnerBrowDelta: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.griefInnerBrowDelta))
            .toList(),
        0.07,
      ),
      restingBlinksPerMin: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.restingBlinksPerMin))
            .toList(),
        15.0,
      ),
      eyeLineToleranceYawDeg: _weightedScalar(
        active
            .map(
              (s) => (weight: sessionWeight(s), value: s.eyeLineToleranceYawDeg),
            )
            .toList(),
        16.0,
      ),
      maxMouthApertureNorm: _weightedScalar(
        active
            .map((s) => (weight: sessionWeight(s), value: s.maxMouthApertureNorm))
            .toList(),
        0.34,
      ),
    );
  }

  /// Isolate-safe async wrapper for fusing 1..3 Facial Calibration Sessions.
  static Future<FusedFacialSuperTemplate?> fuseFacialSessionsAsync(
    List<FacialCalibrationSession> sessions,
  ) async {
    if (sessions.isEmpty) return null;
    if (sessions.length == 1) {
      return fuseFacialSessions(sessions);
    }
    try {
      final resultMap = await compute<Map<String, dynamic>, Map<String, dynamic>>(
        _fuseFacialSessionsIsolate,
        <String, dynamic>{
          'sessions': sessions.map((s) => s.toJson()).toList(growable: false),
        },
      );
      if (resultMap.isEmpty) return fuseFacialSessions(sessions);
      return FusedFacialSuperTemplate.fromJson(resultMap);
    } catch (_) {
      return fuseFacialSessions(sessions);
    }
  }

  /// Synchronous pure-Dart fusion of 1..3 Forensic Vocal Calibration Sessions.
  static FusedVocalSuperTemplate? fuseVocalSessions(
    List<VocalCalibrationSession> sessions,
  ) {
    if (sessions.isEmpty) return null;
    final active = sessions.take(UserVocalBiometricProfile.maxSlots).toList();

    BiometricMetricStats fuseScalar(
      String key,
      double Function(VocalCalibrationSession s) selector,
      double defaultVar,
    ) {
      return fuseMetricStats(
        active.map((s) {
          final double v = s.metricVariances[key] ?? defaultVar;
          return (
            quality: s.qualitySnrScore,
            stats: BiometricMetricStats(
              mean: selector(s),
              variance: math.max(v, _kMinVarianceFloor),
              sampleCount: math.max(1, s.voicedFrameCount),
            ),
          );
        }).toList(growable: false),
      );
    }

    final noiseFloor = fuseScalar('noiseFloorDbfs', (s) => s.noiseFloorDbfs, 4.0);
    final f0Mean = fuseScalar('f0MeanHz', (s) => s.f0MeanHz, 120.0);
    final f0Std = fuseScalar('f0StdHz', (s) => s.f0StdHz, 16.0);
    final jitter = fuseScalar('jitterLocalPct', (s) => s.jitterLocalPct, 0.06);
    final shimmer =
        fuseScalar('shimmerLocalPct', (s) => s.shimmerLocalPct, 0.45);
    final hnr = fuseScalar('hnrMeanDb', (s) => s.hnrMeanDb, 3.0);
    final centroid =
        fuseScalar('spectralCentroidHz', (s) => s.spectralCentroidHz, 14000.0);
    final slope = fuseScalar('spectralSlopeDb', (s) => s.spectralSlopeDb, 3.0);
    final convDb =
        fuseScalar('conversationalDbfs', (s) => s.conversationalDbfs, 6.0);
    final rate = fuseScalar(
      'speechRateSyllablesPerSec',
      (s) => s.speechRateSyllablesPerSec,
      0.25,
    );
    final pause = fuseScalar('pauseRatio', (s) => s.pauseRatio, 0.006);
    final whisperDb = fuseScalar('whisperDbfs', (s) => s.whisperDbfs, 6.0);
    final whisperHnr = fuseScalar('whisperHnrDb', (s) => s.whisperHnrDb, 3.5);
    final whisperMargin =
        fuseScalar('whisperSnrMarginDb', (s) => s.whisperSnrMarginDb, 6.0);
    final peakDb =
        fuseScalar('peakProjectionDbfs', (s) => s.peakProjectionDbfs, 6.0);
    final peakF0 = fuseScalar('peakF0Hz', (s) => s.peakF0Hz, 220.0);
    final dynRange = fuseScalar(
      'personalDynamicRangeDb',
      (s) => s.personalDynamicRangeDb,
      9.0,
    );
    final peakCentroid = fuseScalar(
      'peakSpectralCentroidHz',
      (s) => s.peakSpectralCentroidHz,
      25000.0,
    );
    final bluffF0 = fuseScalar(
      'bluffF0ShiftSemitones',
      (s) => s.bluffF0ShiftSemitones,
      0.20,
    );
    final bluffJitter = fuseScalar(
      'bluffJitterDeltaPct',
      (s) => s.bluffJitterDeltaPct,
      0.04,
    );
    final bluffShimmer = fuseScalar(
      'bluffShimmerDeltaPct',
      (s) => s.bluffShimmerDeltaPct,
      0.20,
    );
    final bluffHnr =
        fuseScalar('bluffHnrDeltaDb', (s) => s.bluffHnrDeltaDb, 1.0);
    final bluffPauseMs = fuseScalar(
      'bluffPauseLatencyShiftMs',
      (s) => s.bluffPauseLatencyShiftMs,
      2000.0,
    );
    final pivotMs = fuseScalar(
      'pivotReactionLatencyMs',
      (s) => s.pivotReactionLatencyMs,
      9000.0,
    );
    final agility = fuseScalar(
      'pitchAgilitySemitonesPerSec',
      (s) => s.pitchAgilitySemitonesPerSec,
      2.5,
    );

    double drift = 0.0;
    if (active.length > 1) {
      double acc = 0.0;
      for (final s in active) {
        final double f0Ratio =
            ((s.f0MeanHz - f0Mean.mean).abs() / math.max(50.0, f0Mean.mean));
        final double dbRatio =
            ((s.conversationalDbfs - convDb.mean).abs() / 24.0);
        acc += (f0Ratio * 1.4) + dbRatio;
      }
      drift = (acc / active.length).clamp(0.0, 0.6).toDouble();
    }

    final double avgQ = active.fold<double>(0.0, (a, s) => a + s.qualitySnrScore) /
        active.length;
    final int totalFrames =
        active.fold<int>(0, (a, s) => a + s.voicedFrameCount);
    final conf = _computeConfidenceAndStability(
      slotCount: active.length,
      avgQuality: avgQ,
      normalizedCrossSessionDrift: drift,
    );

    return FusedVocalSuperTemplate(
      slotsUsed: active.length,
      totalVoicedFrames: totalFrames,
      confidenceScorePct: conf.confidencePct,
      crossSessionStabilityIndex: conf.stabilityIndex,
      fusedAt: DateTime.now().toUtc(),
      noiseFloorDbfs: noiseFloor,
      f0MeanHz: f0Mean,
      f0StdHz: f0Std,
      jitterLocalPct: jitter,
      shimmerLocalPct: shimmer,
      hnrMeanDb: hnr,
      spectralCentroidHz: centroid,
      spectralSlopeDb: slope,
      conversationalDbfs: convDb,
      speechRateSyllablesPerSec: rate,
      pauseRatio: pause,
      whisperDbfs: whisperDb,
      whisperHnrDb: whisperHnr,
      whisperSnrMarginDb: whisperMargin,
      peakProjectionDbfs: peakDb,
      peakF0Hz: peakF0,
      personalDynamicRangeDb: dynRange,
      peakSpectralCentroidHz: peakCentroid,
      bluffF0ShiftSemitones: bluffF0,
      bluffJitterDeltaPct: bluffJitter,
      bluffShimmerDeltaPct: bluffShimmer,
      bluffHnrDeltaDb: bluffHnr,
      bluffPauseLatencyShiftMs: bluffPauseMs,
      pivotReactionLatencyMs: pivotMs,
      pitchAgilitySemitonesPerSec: agility,
    );
  }

  /// Isolate-safe async wrapper for fusing 1..3 Forensic Vocal Calibration Sessions.
  static Future<FusedVocalSuperTemplate?> fuseVocalSessionsAsync(
    List<VocalCalibrationSession> sessions,
  ) async {
    if (sessions.isEmpty) return null;
    if (sessions.length == 1) {
      return fuseVocalSessions(sessions);
    }
    try {
      final resultMap = await compute<Map<String, dynamic>, Map<String, dynamic>>(
        _fuseVocalSessionsIsolate,
        <String, dynamic>{
          'sessions': sessions.map((s) => s.toJson()).toList(growable: false),
        },
      );
      if (resultMap.isEmpty) return fuseVocalSessions(sessions);
      return FusedVocalSuperTemplate.fromJson(resultMap);
    } catch (_) {
      return fuseVocalSessions(sessions);
    }
  }

  /// Applies piecewise 3D head-yaw and head-pitch pose compensation first, then
  /// returns personal AU Z-scores, Duchenne authenticity index, expressive
  /// ceiling utilization %, and Mahalanobis affective distance.
  static PoseCompensatedFacialZScores computePoseCompensatedFacialZScores({
    required double smileProb,
    required double leftEyeOpen,
    required double rightEyeOpen,
    required double browGapRatio,
    required double mouthAperture,
    required double headYaw,
    required double headPitch,
    required FusedFacialSuperTemplate fusedFacial,
  }) {
    final double relYaw = headYaw - fusedFacial.headYaw.mean;
    final double relPitch = headPitch - fusedFacial.headPitch.mean;

    // 1. Piecewise 3D Yaw & Pitch Compensation
    double expectedBrowShift = 0.0;
    double expectedEyeShift = 0.0;
    double expectedSmileShift = 0.0;

    if (relYaw < -6.0 && fusedFacial.leftProfileAnchor.sampleCount > 0) {
      final double span = math.max(
        10.0,
        (fusedFacial.leftProfileAnchor.yawMean - fusedFacial.headYaw.mean).abs(),
      );
      final double t = (relYaw.abs() / span).clamp(0.0, 1.3).toDouble();
      expectedBrowShift += t *
          (fusedFacial.leftProfileAnchor.browGapAtAngle -
              fusedFacial.browGapNorm.mean);
      expectedEyeShift += t *
          (fusedFacial.leftProfileAnchor.eyeOpenVisible -
              fusedFacial.restingEyeOpenAvg);
      expectedSmileShift += t *
          (fusedFacial.leftProfileAnchor.smileAtAngle -
              fusedFacial.smileProb.mean);
    } else if (relYaw > 6.0 && fusedFacial.rightProfileAnchor.sampleCount > 0) {
      final double span = math.max(
        10.0,
        (fusedFacial.rightProfileAnchor.yawMean - fusedFacial.headYaw.mean).abs(),
      );
      final double t = (relYaw.abs() / span).clamp(0.0, 1.3).toDouble();
      expectedBrowShift += t *
          (fusedFacial.rightProfileAnchor.browGapAtAngle -
              fusedFacial.browGapNorm.mean);
      expectedEyeShift += t *
          (fusedFacial.rightProfileAnchor.eyeOpenVisible -
              fusedFacial.restingEyeOpenAvg);
      expectedSmileShift += t *
          (fusedFacial.rightProfileAnchor.smileAtAngle -
              fusedFacial.smileProb.mean);
    } else {
      expectedBrowShift += relYaw.abs() * fusedFacial.yawBrowCorrectionSlope;
      expectedEyeShift += relYaw.abs() * fusedFacial.yawEyeCorrectionSlope;
    }

    if (relPitch > 5.0 && fusedFacial.pitchUpAnchor.sampleCount > 0) {
      final double span = math.max(
        8.0,
        (fusedFacial.pitchUpAnchor.pitchMean - fusedFacial.headPitch.mean).abs(),
      );
      final double t = (relPitch.abs() / span).clamp(0.0, 1.3).toDouble();
      expectedBrowShift += t *
          (fusedFacial.pitchUpAnchor.browGapAtPitch -
              fusedFacial.browGapNorm.mean);
      expectedEyeShift += t *
          (fusedFacial.pitchUpAnchor.eyeOpenAtPitch -
              fusedFacial.restingEyeOpenAvg);
    } else if (relPitch < -5.0 && fusedFacial.pitchDownAnchor.sampleCount > 0) {
      final double span = math.max(
        8.0,
        (fusedFacial.pitchDownAnchor.pitchMean - fusedFacial.headPitch.mean)
            .abs(),
      );
      final double t = (relPitch.abs() / span).clamp(0.0, 1.3).toDouble();
      expectedBrowShift += t *
          (fusedFacial.pitchDownAnchor.browGapAtPitch -
              fusedFacial.browGapNorm.mean);
      expectedEyeShift += t *
          (fusedFacial.pitchDownAnchor.eyeOpenAtPitch -
              fusedFacial.restingEyeOpenAvg);
    } else {
      expectedBrowShift += relPitch * fusedFacial.pitchBrowCorrectionSlope;
      expectedEyeShift += relPitch * fusedFacial.pitchEyeCorrectionSlope;
    }

    final double rawEyeAvg = (leftEyeOpen + rightEyeOpen) * 0.5;
    final double compensatedBrowGap =
        (browGapRatio - expectedBrowShift).clamp(0.05, 0.85).toDouble();
    final double compensatedEyeOpen =
        (rawEyeAvg - expectedEyeShift).clamp(0.0, 1.0).toDouble();
    final double compensatedSmile =
        (smileProb - expectedSmileShift).clamp(0.0, 1.0).toDouble();

    // 2. Personal Z-scores against fused variance (bounded floor prevents divide-by-zero)
    final double sdSmile = math.max(0.045, fusedFacial.smileProb.stdDev);
    final double sdBrow = math.max(0.022, fusedFacial.browGapNorm.stdDev);
    final double sdEye = math.max(
      0.040,
      math.sqrt(
        (fusedFacial.leftEyeOpen.variance + fusedFacial.rightEyeOpen.variance) *
            0.5,
      ),
    );
    final double sdMouth =
        math.max(0.030, fusedFacial.mouthApertureNorm.stdDev);

    final double zSmile =
        ((compensatedSmile - fusedFacial.smileProb.mean) / sdSmile)
            .clamp(-6.0, 6.0)
            .toDouble();
    final double zBrow =
        ((compensatedBrowGap - fusedFacial.browGapNorm.mean) / sdBrow)
            .clamp(-6.0, 6.0)
            .toDouble();
    final double zEye =
        ((compensatedEyeOpen - fusedFacial.restingEyeOpenAvg) / sdEye)
            .clamp(-6.0, 6.0)
            .toDouble();
    final double zMouth =
        ((mouthAperture - fusedFacial.mouthApertureNorm.mean) / sdMouth)
            .clamp(-6.0, 6.0)
            .toDouble();

    // 3. Duchenne Authenticity Index (AU6 eye-squint coupling with AU12 smile)
    final double smileLift = math.max(0.0, compensatedSmile - fusedFacial.smileProb.mean);
    final double eyeDrop = fusedFacial.restingEyeOpenAvg - compensatedEyeOpen;
    final double expectedDuchenneSquint =
        math.max(0.04, fusedFacial.duchenneEyeSquintDelta.abs());
    double duchenneAuth = 0.0;
    if (smileLift >= 0.14) {
      final double squintMatch =
          (eyeDrop / expectedDuchenneSquint).clamp(0.0, 1.25).toDouble();
      final double smileNorm =
          (smileLift / math.max(0.25, fusedFacial.duchennePeakSmile - fusedFacial.smileProb.mean))
              .clamp(0.0, 1.0)
              .toDouble();
      duchenneAuth =
          ((squintMatch * 0.72) + (smileNorm * 0.28)).clamp(0.0, 1.0).toDouble();
    }

    // 4. Expressive Ceiling Utilization % (peak activation vs personal calibrated ceiling)
    final double smileSpan = math.max(
      0.20,
      fusedFacial.duchennePeakSmile - fusedFacial.smileProb.mean,
    );
    final double smileUtil =
        ((compensatedSmile - fusedFacial.smileProb.mean).abs() / smileSpan)
            .clamp(0.0, 1.15)
            .toDouble();

    final double browFurrowSpan =
        math.max(0.04, fusedFacial.browGapNorm.mean - fusedFacial.angerBrowFurrowMin);
    final double browLiftSpan =
        math.max(0.04, fusedFacial.shockBrowLiftMax - fusedFacial.browGapNorm.mean);
    final double browDelta = compensatedBrowGap - fusedFacial.browGapNorm.mean;
    final double browUtil = browDelta < 0
        ? (browDelta.abs() / browFurrowSpan).clamp(0.0, 1.15).toDouble()
        : (browDelta / browLiftSpan).clamp(0.0, 1.15).toDouble();

    final double mouthSpan = math.max(
      0.12,
      fusedFacial.maxMouthApertureNorm - fusedFacial.mouthApertureNorm.mean,
    );
    final double mouthUtil =
        ((mouthAperture - fusedFacial.mouthApertureNorm.mean).abs() / mouthSpan)
            .clamp(0.0, 1.15)
            .toDouble();

    final double ceilingUtilPct =
        (math.max(smileUtil, math.max(browUtil, mouthUtil * 0.85)) * 100.0)
            .clamp(0.0, 100.0)
            .toDouble();

    // 5. Diagonal Mahalanobis Affective Distance across 4 facial AU channels
    final double mahalanobis = math
        .sqrt((zSmile * zSmile) + (zBrow * zBrow) + (zEye * zEye) + (zMouth * zMouth))
        .clamp(0.0, 10.0)
        .toDouble();

    return PoseCompensatedFacialZScores(
      zSmile: zSmile,
      zBrow: zBrow,
      zEyeOpen: zEye,
      zMouth: zMouth,
      compensatedBrowGap: compensatedBrowGap,
      compensatedEyeOpen: compensatedEyeOpen,
      duchenneAuthenticityIndex: duchenneAuth,
      expressiveCeilingUtilizationPct: ceilingUtilPct,
      mahalanobisAffectiveDistance: mahalanobis,
    );
  }

  /// Computes personal Forensic Vocal Z-scores, Deception Strain Index,
  /// Vocal Ceiling Utilization %, and Mahalanobis Vocal Distance.
  static ForensicVocalZScores computeForensicVocalZScores({
    required double liveF0MeanHz,
    required double liveDynamicRangeDb,
    required double liveJitterLocalPct,
    required double liveShimmerLocalPct,
    required double liveHnrDb,
    required double liveSpeechRateSyllablesPerSec,
    required double livePeakDbfs,
    required FusedVocalSuperTemplate fusedVocal,
  }) {
    final double baseF0 = math.max(65.0, fusedVocal.f0MeanHz.mean);
    final double safeLiveF0 =
        liveF0MeanHz > 50.0 ? liveF0MeanHz : baseF0;
    final double semitoneShift =
        12.0 * (math.log(safeLiveF0 / baseF0) / math.ln2);
    final double f0StdSemitones = math.max(
      1.2,
      12.0 *
          (math.log((baseF0 + math.max(4.0, fusedVocal.f0StdHz.mean)) / baseF0) /
              math.ln2),
    );
    final double zF0 =
        (semitoneShift / f0StdSemitones).clamp(-6.0, 6.0).toDouble();

    final double dynSd = math.max(3.5, fusedVocal.personalDynamicRangeDb.stdDev);
    final double zDyn =
        ((liveDynamicRangeDb - (fusedVocal.personalDynamicRangeDb.mean * 0.60)) /
                dynSd)
            .clamp(-5.0, 5.0)
            .toDouble();

    final double jitterSd = math.max(0.22, fusedVocal.jitterLocalPct.stdDev);
    final double zJitter =
        ((liveJitterLocalPct - fusedVocal.jitterLocalPct.mean) / jitterSd)
            .clamp(-5.0, 5.0)
            .toDouble();

    final double shimmerSd = math.max(0.75, fusedVocal.shimmerLocalPct.stdDev);
    final double zShimmer =
        ((liveShimmerLocalPct - fusedVocal.shimmerLocalPct.mean) / shimmerSd)
            .clamp(-5.0, 5.0)
            .toDouble();

    final double hnrSd = math.max(2.0, fusedVocal.hnrMeanDb.stdDev);
    final double zHnr =
        ((liveHnrDb - fusedVocal.hnrMeanDb.mean) / hnrSd)
            .clamp(-5.0, 5.0)
            .toDouble();

    final double rateSd =
        math.max(0.55, fusedVocal.speechRateSyllablesPerSec.stdDev);
    final double zRate =
        ((liveSpeechRateSyllablesPerSec -
                    fusedVocal.speechRateSyllablesPerSec.mean) /
                rateSd)
            .clamp(-5.0, 5.0)
            .toDouble();

    // Deception Strain Index: combines involuntary pitch rise + micro-tremor
    // (jitter/shimmer elevation) + HNR drop relative to the actor's bluff profile.
    final double rawStrain =
        (math.max(0.0, zJitter) * 0.34) +
        (math.max(0.0, zShimmer) * 0.28) +
        (math.max(0.0, -zHnr) * 0.22) +
        (math.max(0.0, zF0.abs() - 0.8) * 0.16);
    final double deceptionStrain = (rawStrain / 2.6).clamp(0.0, 1.0).toDouble();

    // Vocal ceiling utilization % relative to whisper-to-peak calibrated range
    final double calibratedRange =
        math.max(8.0, fusedVocal.personalDynamicRangeDb.mean);
    final double peakLift = math.max(0.0, livePeakDbfs - fusedVocal.whisperDbfs.mean);
    final double ceilingUtilPct =
        (((liveDynamicRangeDb / calibratedRange) * 0.65 +
                    (peakLift / calibratedRange) * 0.35) *
                100.0)
            .clamp(0.0, 100.0)
            .toDouble();

    final double mahalanobisVocal = math
        .sqrt(
          (zF0 * zF0) +
              (zDyn * zDyn) +
              (zJitter * zJitter * 0.5) +
              (zHnr * zHnr * 0.5) +
              (zRate * zRate * 0.5),
        )
        .clamp(0.0, 10.0)
        .toDouble();

    return ForensicVocalZScores(
      zF0Semitones: zF0,
      zDynamicRange: zDyn,
      zJitterStress: zJitter,
      zShimmerTension: zShimmer,
      zHnrClarity: zHnr,
      zSpeechRate: zRate,
      deceptionStrainIndex: deceptionStrain,
      vocalCeilingUtilizationPct: ceilingUtilPct,
      mahalanobisVocalDistance: mahalanobisVocal,
    );
  }
}
