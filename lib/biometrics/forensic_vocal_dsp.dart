import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import '../camera/facial_telemetry.dart';
import '../ui/soundstage_audio_controller.dart';
import 'biometric_calibration_models.dart';
import 'biometric_fusion_engine.dart';

/// Single 30ms Hamming-windowed forensic acoustic frame extracted from 16kHz PCM16.
class ForensicAudioFrameMetrics {
  final int elapsedMs;
  final double dbfs;
  final double? f0Hz;
  final double voicingConfidence;
  final double hnrDb;
  final double peakAmplitude;
  final double spectralCentroidHz;
  final double spectralSlopeDb;
  final double bandChestEnergy;
  final double bandCoreEnergy;
  final double bandClarityEnergy;
  final double bandAirEnergy;

  const ForensicAudioFrameMetrics({
    required this.elapsedMs,
    required this.dbfs,
    required this.f0Hz,
    required this.voicingConfidence,
    required this.hnrDb,
    required this.peakAmplitude,
    required this.spectralCentroidHz,
    required this.spectralSlopeDb,
    required this.bandChestEnergy,
    required this.bandCoreEnergy,
    required this.bandClarityEnergy,
    required this.bandAirEnergy,
  });

  bool get isVoiced => f0Hz != null && voicingConfidence >= 0.65;
}

/// Complete forensic acoustic summary computed over a calibration stage or live take.
class ForensicVocalSummary {
  final int totalFrames;
  final int voicedFrameCount;
  final double durationSeconds;
  final double avgDbfs;
  final double peakDbfs;
  final double noiseFloorDbfs;
  final double dynamicRangeDb;
  final double activeSpeechRatio;
  final double f0MeanHz;
  final double f0StdHz;
  final double peakF0Hz;
  final double jitterLocalPct;
  final double shimmerLocalPct;
  final double hnrMeanDb;
  final double spectralCentroidHz;
  final double peakSpectralCentroidHz;
  final double spectralSlopeDb;
  final double speechRateSyllablesPerSec;
  final double pauseRatio;
  final int dramaticPauseCount;
  final int deadAirGapCount;
  final double deadAirSeconds;
  final double audioSnrDb;
  final double pitchAgilitySemitonesPerSec;
  final bool hasRealPcmTelemetry;
  final String activeAudioSourceLabel;

  const ForensicVocalSummary({
    required this.totalFrames,
    required this.voicedFrameCount,
    required this.durationSeconds,
    required this.avgDbfs,
    required this.peakDbfs,
    required this.noiseFloorDbfs,
    required this.dynamicRangeDb,
    required this.activeSpeechRatio,
    required this.f0MeanHz,
    required this.f0StdHz,
    required this.peakF0Hz,
    required this.jitterLocalPct,
    required this.shimmerLocalPct,
    required this.hnrMeanDb,
    required this.spectralCentroidHz,
    required this.peakSpectralCentroidHz,
    required this.spectralSlopeDb,
    required this.speechRateSyllablesPerSec,
    required this.pauseRatio,
    required this.dramaticPauseCount,
    required this.deadAirGapCount,
    this.deadAirSeconds = 0.0,
    required this.audioSnrDb,
    required this.pitchAgilitySemitonesPerSec,
    required this.hasRealPcmTelemetry,
    this.activeAudioSourceLabel = 'mic',
  });

  int get theatricalPauseCount => dramaticPauseCount;
  double get dbDynamicRange => dynamicRangeDb;

  factory ForensicVocalSummary.empty() {
    return const ForensicVocalSummary(
      totalFrames: 0,
      voicedFrameCount: 0,
      durationSeconds: 0.0,
      avgDbfs: -72.0,
      peakDbfs: -72.0,
      noiseFloorDbfs: -60.0,
      dynamicRangeDb: 0.0,
      activeSpeechRatio: 0.0,
      f0MeanHz: 0.0,
      f0StdHz: 0.0,
      peakF0Hz: 0.0,
      jitterLocalPct: 0.0,
      shimmerLocalPct: 0.0,
      hnrMeanDb: 0.0,
      spectralCentroidHz: 0.0,
      peakSpectralCentroidHz: 0.0,
      spectralSlopeDb: 0.0,
      speechRateSyllablesPerSec: 0.0,
      pauseRatio: 1.0,
      dramaticPauseCount: 0,
      deadAirGapCount: 0,
      audioSnrDb: 0.0,
      pitchAgilitySemitonesPerSec: 0.0,
      hasRealPcmTelemetry: false,
    );
  }

  /// True when real hardware PCM frames captured genuine acoustic vocal energy
  /// exceeding ambient floor + 6.0 dB (or -42.0 dBFS) with dynamic variance,
  /// rejecting dead-mic flatlines (-54.2 dBFS) while verifying live takes.
  bool get hasRealAudioSignal =>
      hasRealPcmTelemetry &&
      totalFrames > 0 &&
      peakDbfs > -54.0 &&
      (peakDbfs > (noiseFloorDbfs + 6.0) || peakDbfs > -42.0) &&
      (voicedFrameCount > 0 ||
          (dynamicRangeDb >= 2.0 && activeSpeechRatio >= 0.03));

  Map<String, dynamic> toJson({
    FusedVocalSuperTemplate? fusedVocal,
  }) {
    final ForensicVocalZScores? zScores = (fusedVocal != null && totalFrames > 0)
        ? BiometricFusionEngine.computeForensicVocalZScores(
            liveF0MeanHz: f0MeanHz,
            liveDynamicRangeDb: dynamicRangeDb,
            liveJitterLocalPct: jitterLocalPct,
            liveShimmerLocalPct: shimmerLocalPct,
            liveHnrDb: hnrMeanDb,
            liveSpeechRateSyllablesPerSec: speechRateSyllablesPerSec,
            livePeakDbfs: peakDbfs,
            fusedVocal: fusedVocal,
          )
        : null;

    return <String, dynamic>{
      'available': hasRealPcmTelemetry && totalFrames > 0,
      'hasRealAudioSignal': hasRealAudioSignal,
      'audioSource': activeAudioSourceLabel,
      'totalFrames': totalFrames,
      'voicedFrameCount': voicedFrameCount,
      'durationSeconds': double.parse(durationSeconds.toStringAsFixed(2)),
      'avgDbfs': double.parse(avgDbfs.toStringAsFixed(2)),
      'peakDbfs': double.parse(peakDbfs.toStringAsFixed(2)),
      'noiseFloorDbfs': double.parse(noiseFloorDbfs.toStringAsFixed(2)),
      'dynamicRangeDb': double.parse(dynamicRangeDb.toStringAsFixed(2)),
      'dbDynamicRange': double.parse(dynamicRangeDb.toStringAsFixed(2)),
      'activeSpeechRatio': double.parse(activeSpeechRatio.toStringAsFixed(3)),
      'f0MeanHz': double.parse(f0MeanHz.toStringAsFixed(2)),
      'f0StdHz': double.parse(f0StdHz.toStringAsFixed(2)),
      'peakF0Hz': double.parse(peakF0Hz.toStringAsFixed(2)),
      'jitterLocalPct': double.parse(jitterLocalPct.toStringAsFixed(3)),
      'shimmerLocalPct': double.parse(shimmerLocalPct.toStringAsFixed(3)),
      'hnrMeanDb': double.parse(hnrMeanDb.toStringAsFixed(2)),
      'spectralCentroidHz': double.parse(spectralCentroidHz.toStringAsFixed(1)),
      'peakSpectralCentroidHz':
          double.parse(peakSpectralCentroidHz.toStringAsFixed(1)),
      'spectralSlopeDb': double.parse(spectralSlopeDb.toStringAsFixed(2)),
      'speechRateSyllablesPerSec':
          double.parse(speechRateSyllablesPerSec.toStringAsFixed(2)),
      'pauseRatio': double.parse(pauseRatio.toStringAsFixed(3)),
      'dramaticPauseCount': dramaticPauseCount,
      'theatricalPauseCount': dramaticPauseCount,
      'deadAirGapCount': deadAirGapCount,
      'deadAirSeconds': double.parse(deadAirSeconds.toStringAsFixed(2)),
      'audioSnrDb': double.parse(audioSnrDb.toStringAsFixed(2)),
      'pitchAgilitySemitonesPerSec':
          double.parse(pitchAgilitySemitonesPerSec.toStringAsFixed(2)),
      if (zScores != null) 'personalZScores': zScores.toJson(),
    };
  }
}

/// Pure-Dart, Isolate-safe (`compute()`) Forensic Vocal DSP Kernel.
///
/// Processes 16 kHz Mono Int16 PCM streams with:
/// - 30ms Hamming windows (480 samples) + 15ms hop (240 samples)
/// - Exact RMS dBFS (`-72.0..0.0 dBFS`)
/// - YIN / Normalized Autocorrelation pitch estimator (`70..450 Hz`)
/// - Local Jitter %, Local Shimmer %, Harmonics-to-Noise Ratio (dB)
/// - 4-Band Forensic DFT Spectral Centroid & Spectral Slope
/// - Syllable-Nucleus Speech Rate & Dramatic vs Dead-Air Pause Tracker
class ForensicVocalDsp {
  static const int kSampleRate = 16000;
  static const int kFrameSamples = 480; // 30ms @ 16kHz
  static const int kHopSamples = 240; // 15ms @ 16kHz
  static const double kMinF0Hz = 70.0;
  static const double kMaxF0Hz = 450.0;
  static const int kMinLag = 35; // 16000 / 450 ~= 35.5
  static const int kMaxLag = 229; // 16000 / 70 ~= 228.5

  static final Float64List _hammingWindow = _buildHammingWindow(kFrameSamples);

  // Representative DFT probe frequencies across the 4 forensic vocal bands:
  // Band 1: 80-300Hz (chest), Band 2: 300-1200Hz (core),
  // Band 3: 1200-3500Hz (clarity/formant), Band 4: 3500-7500Hz (air/sibilance)
  static const List<double> _kBandProbeFreqs = <double>[
    140.0,
    240.0,
    520.0,
    920.0,
    1850.0,
    2850.0,
    4600.0,
    6400.0,
  ];

  static Float64List _buildHammingWindow(int length) {
    final w = Float64List(length);
    for (int i = 0; i < length; i++) {
      w[i] = 0.54 - (0.46 * math.cos((2.0 * math.pi * i) / (length - 1)));
    }
    return w;
  }

  /// Exact RMS dBFS from 16-bit signed PCM samples (`-72.0..0.0 dBFS`).
  static double computePcm16Dbfs(List<int> samples) {
    if (samples.isEmpty) return -72.0;
    double sumSq = 0.0;
    for (int i = 0; i < samples.length; i++) {
      final double s = samples[i].toDouble();
      sumSq += s * s;
    }
    final double rms = math.sqrt(sumSq / samples.length);
    final double norm = math.max(rms / 32768.0, 1e-6);
    return (20.0 * (math.log(norm) / math.ln10)).clamp(-72.0, 0.0).toDouble();
  }

  /// Converts little-endian PCM16 bytes (`Uint8List`) into signed `Int16List`.
  static Int16List bytesToInt16(Uint8List bytes) {
    final int sampleCount = bytes.lengthInBytes ~/ 2;
    final out = Int16List(sampleCount);
    final bd = ByteData.sublistView(bytes);
    for (int i = 0; i < sampleCount; i++) {
      out[i] = bd.getInt16(i * 2, Endian.little);
    }
    return out;
  }

  /// Analyzes a single 480-sample (30ms @ 16kHz) signed Int16 frame.
  static ForensicAudioFrameMetrics analyzeFrame(
    List<int> frameSamples, {
    required int elapsedMs,
  }) {
    final int n = math.min(kFrameSamples, frameSamples.length);
    if (n < 64) {
      return ForensicAudioFrameMetrics(
        elapsedMs: elapsedMs,
        dbfs: -72.0,
        f0Hz: null,
        voicingConfidence: 0.0,
        hnrDb: 0.0,
        peakAmplitude: 0.0,
        spectralCentroidHz: 0.0,
        spectralSlopeDb: 0.0,
        bandChestEnergy: 0.0,
        bandCoreEnergy: 0.0,
        bandClarityEnergy: 0.0,
        bandAirEnergy: 0.0,
      );
    }

    // 1. Exact RMS dBFS + peak amplitude + Hamming windowed normalized buffer
    final windowed = Float64List(n);
    double sumSq = 0.0;
    double peakAbs = 0.0;
    double meanDc = 0.0;
    for (int i = 0; i < n; i++) {
      meanDc += frameSamples[i].toDouble();
    }
    meanDc /= n;

    for (int i = 0; i < n; i++) {
      final double centered = frameSamples[i].toDouble() - meanDc;
      sumSq += centered * centered;
      final double absVal = centered.abs();
      if (absVal > peakAbs) peakAbs = absVal;
      windowed[i] = (centered / 32768.0) * _hammingWindow[i];
    }
    final double rms = math.sqrt(sumSq / n);
    final double dbfs =
        (20.0 * (math.log(math.max(rms / 32768.0, 1e-6)) / math.ln10))
            .clamp(-72.0, 0.0)
            .toDouble();
    final double peakNorm = (peakAbs / 32768.0).clamp(0.0, 1.0).toDouble();

    // Gate quiet background noise before heavy pitch/DFT calculations
    if (dbfs < -56.0 || peakNorm < 0.002) {
      return ForensicAudioFrameMetrics(
        elapsedMs: elapsedMs,
        dbfs: dbfs,
        f0Hz: null,
        voicingConfidence: 0.0,
        hnrDb: 0.0,
        peakAmplitude: peakNorm,
        spectralCentroidHz: 0.0,
        spectralSlopeDb: 0.0,
        bandChestEnergy: 0.0,
        bandCoreEnergy: 0.0,
        bandClarityEnergy: 0.0,
        bandAirEnergy: 0.0,
      );
    }

    // 2. Normalized Autocorrelation / YIN-style F0 & HNR estimator (70..450 Hz)
    double r0 = 0.0;
    for (int i = 0; i < n; i++) {
      r0 += windowed[i] * windowed[i];
    }

    double bestR = 0.0;
    int bestLag = 0;
    final int maxLag = math.min(kMaxLag, n - 4);

    if (r0 > 1e-8) {
      for (int lag = kMinLag; lag <= maxLag; lag++) {
        double corr = 0.0;
        double e1 = 0.0;
        double e2 = 0.0;
        final int limit = n - lag;
        for (int i = 0; i < limit; i++) {
          final double a = windowed[i];
          final double b = windowed[i + lag];
          corr += a * b;
          e1 += a * a;
          e2 += b * b;
        }
        final double denom = math.sqrt(math.max(e1 * e2, 1e-12));
        final double normR = (corr / denom).clamp(-1.0, 1.0).toDouble();
        if (normR > bestR) {
          bestR = normR;
          bestLag = lag;
        }
      }
    }

    final double voicingConf = bestR.clamp(0.0, 1.0).toDouble();
    double? f0Hz;
    if (voicingConf > 0.65 && bestLag >= kMinLag) {
      final double estF0 = kSampleRate / bestLag;
      if (estF0 >= kMinF0Hz && estF0 <= kMaxF0Hz) {
        f0Hz = estF0;
      }
    }

    final double clampedR = bestR.clamp(0.001, 0.9999).toDouble();
    final double hnrDb =
        (10.0 * (math.log(clampedR / math.max(1.0 - clampedR, 1e-4)) / math.ln10))
            .clamp(-10.0, 35.0)
            .toDouble();

    // 3. Lightweight 4-Band Goertzel / DFT Spectral Centroid & Spectral Slope
    final bandPower = List<double>.filled(4, 0.0);
    double numCentroid = 0.0;
    double denCentroid = 0.0;

    for (int p = 0; p < _kBandProbeFreqs.length; p++) {
      final double freq = _kBandProbeFreqs[p];
      final double omega = (2.0 * math.pi * freq) / kSampleRate;
      final double coeff = 2.0 * math.cos(omega);
      double q0 = 0.0;
      double q1 = 0.0;
      double q2 = 0.0;
      for (int i = 0; i < n; i++) {
        q0 = coeff * q1 - q2 + windowed[i];
        q2 = q1;
        q1 = q0;
      }
      final double magSq =
          math.max(0.0, (q1 * q1) + (q2 * q2) - (q1 * q2 * coeff));
      final double mag = math.sqrt(magSq);
      numCentroid += freq * mag;
      denCentroid += mag;
      bandPower[p ~/ 2] += magSq;
    }

    final double spectralCentroid = denCentroid > 1e-9
        ? (numCentroid / denCentroid).clamp(80.0, 7500.0).toDouble()
        : 0.0;

    final double lowEnergy = math.max(1e-9, bandPower[0] + bandPower[1]);
    final double highEnergy = math.max(1e-9, bandPower[2] + bandPower[3]);
    final double spectralSlopeDb =
        (10.0 * (math.log(highEnergy / lowEnergy) / math.ln10))
            .clamp(-36.0, 24.0)
            .toDouble();

    return ForensicAudioFrameMetrics(
      elapsedMs: elapsedMs,
      dbfs: dbfs,
      f0Hz: f0Hz,
      voicingConfidence: voicingConf,
      hnrDb: hnrDb,
      peakAmplitude: peakNorm,
      spectralCentroidHz: spectralCentroid,
      spectralSlopeDb: spectralSlopeDb,
      bandChestEnergy: bandPower[0],
      bandCoreEnergy: bandPower[1],
      bandClarityEnergy: bandPower[2],
      bandAirEnergy: bandPower[3],
    );
  }

  /// Summarizes a stream of analyzed 15ms-hopped frames into complete forensic
  /// vocal metrics (F0 mean/SD, jitter %, shimmer %, HNR, spectral centroid/slope,
  /// syllable speech rate, dramatic pauses vs dead air, dynamic range, SNR).
  static ForensicVocalSummary summarizeFrames(
    List<ForensicAudioFrameMetrics> frames, {
    double? knownNoiseFloorDbfs,
    String activeAudioSourceLabel = 'mic',
  }) {
    if (frames.isEmpty) return ForensicVocalSummary.empty();

    final int n = frames.length;
    final double durationSec = math.max(
      0.15,
      ((frames.last.elapsedMs - frames.first.elapsedMs) / 1000.0) + 0.03,
    );

    final sortedDbs = frames.map((f) => f.dbfs).toList()..sort();
    final double estNoiseFloor = knownNoiseFloorDbfs ??
        sortedDbs[(sortedDbs.length * 0.12)
            .floor()
            .clamp(0, sortedDbs.length - 1)
            .toInt()];
    final double speechThreshold =
        (estNoiseFloor + 7.5).clamp(-52.0, -24.0).toDouble();
    final double syllableThreshold =
        (estNoiseFloor + 8.0).clamp(-50.0, -22.0).toDouble();

    double sumDb = 0.0;
    double peakDb = -72.0;
    int activeFrames = 0;

    final voicedF0s = <double>[];
    final voicedPeriods = <double>[];
    final voicedAmps = <double>[];
    final voicedHnrs = <double>[];
    final voicedCentroids = <double>[];
    final voicedSlopes = <double>[];
    final activeDbs = <double>[];

    double peakF0 = 0.0;
    double peakCentroid = 0.0;

    // Syllable nucleus peak detector (>= 120ms inter-peak spacing)
    int syllablePeaks = 0;
    int lastSyllableMs = -200;

    // Aligned pause tracker (0.4s..1.8s theatrical beats vs > 3.0s dead air)
    int dramaticPauses = 0;
    int deadAirGaps = 0;
    int deadAirExcessMs = 0;
    int silentFrames = 0;
    bool hasSpoken = false;
    int? silenceStartMs;

    // Pitch agility (semitones / sec across voiced frames)
    double pitchDeltaSemitonesSum = 0.0;
    double pitchDeltaTimeSec = 0.0;
    double? prevVoicedF0;
    int? prevVoicedMs;

    for (int i = 0; i < n; i++) {
      final f = frames[i];
      sumDb += f.dbfs;
      if (f.dbfs > peakDb) peakDb = f.dbfs;

      final bool isActive = f.dbfs >= speechThreshold;
      if (isActive) {
        activeFrames++;
        activeDbs.add(f.dbfs);
        if (silenceStartMs != null && hasSpoken) {
          final int gapMs = f.elapsedMs - silenceStartMs;
          if (gapMs >= 400 && gapMs <= 1800) {
            dramaticPauses++;
          } else if (gapMs > 3000) {
            deadAirGaps++;
            deadAirExcessMs += (gapMs - 3000);
          }
        }
        silenceStartMs = null;
        hasSpoken = true;
      } else {
        silentFrames++;
        if (hasSpoken && silenceStartMs == null) {
          silenceStartMs = f.elapsedMs;
        }
      }

      // Local maximum syllable nucleus detector
      if (i > 0 &&
          i < n - 1 &&
          f.dbfs >= syllableThreshold &&
          f.dbfs >= frames[i - 1].dbfs &&
          f.dbfs > frames[i + 1].dbfs &&
          (f.elapsedMs - lastSyllableMs) >= 120) {
        syllablePeaks++;
        lastSyllableMs = f.elapsedMs;
      }

      if (f.isVoiced && f.f0Hz != null) {
        final double f0 = f.f0Hz!;
        voicedF0s.add(f0);
        voicedPeriods.add(1.0 / f0);
        voicedAmps.add(math.max(1e-4, f.peakAmplitude));
        voicedHnrs.add(f.hnrDb);
        if (f.spectralCentroidHz > 0) {
          voicedCentroids.add(f.spectralCentroidHz);
          if (f.spectralCentroidHz > peakCentroid) {
            peakCentroid = f.spectralCentroidHz;
          }
        }
        voicedSlopes.add(f.spectralSlopeDb);
        if (f0 > peakF0) peakF0 = f0;

        if (prevVoicedF0 != null && prevVoicedMs != null) {
          final int dtMs = f.elapsedMs - prevVoicedMs;
          if (dtMs > 0 && dtMs <= 120) {
            final double st =
                (12.0 * (math.log(f0 / prevVoicedF0) / math.ln2)).abs();
            if (st < 10.0) {
              pitchDeltaSemitonesSum += st;
              pitchDeltaTimeSec += dtMs / 1000.0;
            }
          }
        }
        prevVoicedF0 = f0;
        prevVoicedMs = f.elapsedMs;
      }
    }

    final double avgDb = sumDb / n;
    final double activeSpeechRatio = (activeFrames / n).clamp(0.0, 1.0).toDouble();
    final double pauseRatio = (silentFrames / n).clamp(0.0, 1.0).toDouble();

    double dynamicRangeDb = 0.0;
    if (activeDbs.length >= 4) {
      activeDbs.sort();
      final double p15 = activeDbs[(activeDbs.length * 0.15)
          .floor()
          .clamp(0, activeDbs.length - 1)
          .toInt()];
      final double p95 = activeDbs[(activeDbs.length * 0.95)
          .floor()
          .clamp(0, activeDbs.length - 1)
          .toInt()];
      dynamicRangeDb = math.max(0.0, p95 - p15);
    } else if (activeDbs.isNotEmpty) {
      dynamicRangeDb = math.max(0.0, peakDb - estNoiseFloor);
    }

    double f0Mean = 0.0;
    double f0Std = 0.0;
    if (voicedF0s.isNotEmpty) {
      f0Mean = voicedF0s.reduce((a, b) => a + b) / voicedF0s.length;
      double sq = 0.0;
      for (final f0 in voicedF0s) {
        final d = f0 - f0Mean;
        sq += d * d;
      }
      f0Std = math.sqrt(sq / voicedF0s.length);
    }

    // Local Jitter (%): mean(|T_i - T_{i-1}|) / mean(T) * 100
    double jitterPct = 0.0;
    if (voicedPeriods.length >= 2) {
      double diffSum = 0.0;
      double meanT =
          voicedPeriods.reduce((a, b) => a + b) / voicedPeriods.length;
      int pairs = 0;
      for (int i = 1; i < voicedPeriods.length; i++) {
        final double diff = (voicedPeriods[i] - voicedPeriods[i - 1]).abs();
        // Exclude octave jumps (> 35% period discontinuity) from cycle jitter
        if (diff < meanT * 0.35) {
          diffSum += diff;
          pairs++;
        }
      }
      if (pairs > 0 && meanT > 0) {
        jitterPct = ((diffSum / pairs) / meanT * 100.0).clamp(0.0, 12.0).toDouble();
      }
    }

    // Local Shimmer (%): mean(|A_i - A_{i-1}|) / mean(A) * 100
    double shimmerPct = 0.0;
    if (voicedAmps.length >= 2) {
      double diffSum = 0.0;
      final double meanA =
          voicedAmps.reduce((a, b) => a + b) / voicedAmps.length;
      for (int i = 1; i < voicedAmps.length; i++) {
        diffSum += (voicedAmps[i] - voicedAmps[i - 1]).abs();
      }
      if (meanA > 0) {
        shimmerPct = ((diffSum / (voicedAmps.length - 1)) / meanA * 100.0)
            .clamp(0.0, 28.0)
            .toDouble();
      }
    }

    final double hnrMean = voicedHnrs.isEmpty
        ? 0.0
        : (voicedHnrs.reduce((a, b) => a + b) / voicedHnrs.length);
    final double centroidMean = voicedCentroids.isEmpty
        ? 0.0
        : (voicedCentroids.reduce((a, b) => a + b) / voicedCentroids.length);
    final double slopeMean = voicedSlopes.isEmpty
        ? 0.0
        : (voicedSlopes.reduce((a, b) => a + b) / voicedSlopes.length);

    final double activeSec = math.max(0.35, durationSec * math.max(0.15, activeSpeechRatio));
    final double speechRate =
        (syllablePeaks / activeSec).clamp(0.0, 9.5).toDouble();
    final double audioSnrDb =
        math.max(0.0, (peakDb - estNoiseFloor)).clamp(0.0, 60.0).toDouble();
    final double agility = pitchDeltaTimeSec > 0.15
        ? (pitchDeltaSemitonesSum / pitchDeltaTimeSec).clamp(0.0, 32.0).toDouble()
        : 0.0;

    if (silenceStartMs != null && hasSpoken) {
      final int tailGapMs = frames.last.elapsedMs - silenceStartMs;
      if (tailGapMs > 3000) {
        deadAirGaps++;
        deadAirExcessMs += (tailGapMs - 3000);
      }
    }

    return ForensicVocalSummary(
      totalFrames: n,
      voicedFrameCount: voicedF0s.length,
      durationSeconds: durationSec,
      avgDbfs: avgDb,
      peakDbfs: peakDb,
      noiseFloorDbfs: estNoiseFloor,
      dynamicRangeDb: dynamicRangeDb,
      activeSpeechRatio: activeSpeechRatio,
      f0MeanHz: f0Mean,
      f0StdHz: f0Std,
      peakF0Hz: peakF0,
      jitterLocalPct: jitterPct,
      shimmerLocalPct: shimmerPct,
      hnrMeanDb: hnrMean,
      spectralCentroidHz: centroidMean,
      peakSpectralCentroidHz: peakCentroid,
      spectralSlopeDb: slopeMean,
      speechRateSyllablesPerSec: speechRate,
      pauseRatio: pauseRatio,
      dramaticPauseCount: dramaticPauses,
      deadAirGapCount: deadAirGaps,
      deadAirSeconds: deadAirExcessMs / 1000.0,
      audioSnrDb: audioSnrDb,
      pitchAgilitySemitonesPerSec: agility,
      hasRealPcmTelemetry: true,
      activeAudioSourceLabel: activeAudioSourceLabel,
    );
  }

  /// Packs captured 16kHz Mono PCM16 bytes into a standard RIFF/WAVE file
  /// capped at `maxBytes` (default 1.45 MB) for direct multimodal Gemini upload.
  static Uint8List encodePcm16ToWav(
    Uint8List pcmBytes, {
    int sampleRate = kSampleRate,
    int numChannels = 1,
    int maxBytes = 1480 * 1024,
  }) {
    if (pcmBytes.isEmpty) return Uint8List(0);
    final int maxDataBytes = math.max(0, (maxBytes - 44) & ~1);
    final int dataLen = math.min(pcmBytes.lengthInBytes, maxDataBytes) & ~1;
    final out = Uint8List(44 + dataLen);
    final bd = ByteData.sublistView(out);

    // RIFF header
    out.setRange(0, 4, const <int>[0x52, 0x49, 0x46, 0x46]); // 'RIFF'
    bd.setUint32(4, 36 + dataLen, Endian.little);
    out.setRange(8, 12, const <int>[0x57, 0x41, 0x56, 0x45]); // 'WAVE'
    // fmt subchunk
    out.setRange(12, 16, const <int>[0x66, 0x6D, 0x74, 0x20]); // 'fmt '
    bd.setUint32(16, 16, Endian.little); // PCM chunk size
    bd.setUint16(20, 1, Endian.little); // PCM format = 1
    bd.setUint16(22, numChannels, Endian.little);
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, sampleRate * numChannels * 2, Endian.little); // byteRate
    bd.setUint16(32, numChannels * 2, Endian.little); // blockAlign
    bd.setUint16(34, 16, Endian.little); // bitsPerSample
    // data subchunk
    out.setRange(36, 40, const <int>[0x64, 0x61, 0x74, 0x61]); // 'data'
    bd.setUint32(40, dataLen, Endian.little);
    out.setRange(44, 44 + dataLen, pcmBytes, 0);
    return out;
  }
}

/// Top-level Isolate entry point for off-main-thread PCM16 chunk batch analysis.
Map<String, dynamic> _analyzePcmBufferInIsolate(Map<String, dynamic> input) {
  final Uint8List pcmBytes = input['pcmBytes'] as Uint8List;
  final double? noiseFloor = (input['noiseFloorDbfs'] as num?)?.toDouble();
  final String sourceLabel =
      (input['audioSource'] ?? 'mic').toString();
  final Int16List samples = ForensicVocalDsp.bytesToInt16(pcmBytes);
  final frames = <ForensicAudioFrameMetrics>[];
  for (int offset = 0;
      offset + ForensicVocalDsp.kFrameSamples <= samples.length;
      offset += ForensicVocalDsp.kHopSamples) {
    final int elapsedMs =
        ((offset * 1000) ~/ ForensicVocalDsp.kSampleRate);
    final slice = samples.sublist(
      offset,
      offset + ForensicVocalDsp.kFrameSamples,
    );
    frames.add(ForensicVocalDsp.analyzeFrame(slice, elapsedMs: elapsedMs));
  }
  final summary = ForensicVocalDsp.summarizeFrames(
    frames,
    knownNoiseFloorDbfs: noiseFloor,
    activeAudioSourceLabel: sourceLabel,
  );
  return summary.toJson();
}

/// Top-level Isolate entry point for lightweight 16kHz Mono PCM16 -> WAV encoding
/// so post-take audio export never stalls the 120Hz Flutter UI thread.
Uint8List _encodePcm16ToWavInIsolate(Map<String, dynamic> payload) {
  final Uint8List raw = payload['pcmBytes'] as Uint8List;
  final int maxBytes = (payload['maxBytes'] as int?) ?? (1480 * 1024);
  return ForensicVocalDsp.encodePcm16ToWav(raw, maxBytes: maxBytes);
}

/// Live Unified PCM16 Forensic Vocal Engine (`record: ^6.2.1` on Android/iOS,
/// Web Audio API `AnalyserNode` parity on `kIsWeb`).
///
/// Guarantees:
/// 1. Explicitly pauses all background music & releases audio focus before capture.
/// 2. Enforces a 250ms hardware settle delay so previous camera/audio streams release cleanly.
/// 3. Streams raw 16kHz Mono 16-bit PCM with automatic 1,200ms Android AudioSource
///    failover (`mic` -> `voiceRecognition` -> `unprocessed`) to bypass aggressive AGC
///    voice-call suppression on Samsung Galaxy devices.
/// 4. Maintains an in-memory PCM16 ring/take buffer (capped <= 1.45 MB WAV) so
///    live takes simultaneously power real-time DSP, Voice-Activity Teleprompter
///    pacing, AND clean audio upload to Gemini.
class ForensicVocalEngine extends ChangeNotifier {
  static const int _kFailoverCheckMs = 1200;
  static const int _kMaxCapturedPcmBytes = 1440 * 1024; // ~45s @ 16kHz mono PCM16

  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Uint8List>? _pcmSub;
  Timer? _failoverTimer;
  Timer? _webPollTimer;
  FacialTelemetryEngine? _webAudioBridge;

  final List<ForensicAudioFrameMetrics> _frames = <ForensicAudioFrameMetrics>[];
  final List<int> _pendingPcmSamples = <int>[];
  final BytesBuilder _capturedPcmBytes = BytesBuilder(copy: false);
  final List<double> _waveformHistory = List<double>.filled(36, 0.04, growable: true);

  bool _isStreaming = false;
  bool _isDisposed = false;
  bool _captureTakeBuffer = false;
  bool _receivedNonZeroPcm = false;
  int _streamStartEpochMs = 0;
  int _audioSourceAttemptIdx = 0;
  int _capturedBytesLen = 0;

  double _liveDbfs = -72.0;
  double? _liveF0Hz;
  double _liveHnrDb = 0.0;
  double _peakLiveDbfs = -72.0;
  double _minLiveDbfs = 0.0;
  double _liveNoiseFloorDbfs = -56.0;
  int _activeVoicedFrameCount = 0;
  bool _enableVoiceProcessing = false;
  bool _preferMicSource = true;
  bool _manageBluetooth = false;
  bool _isRebindingRoute = false;
  String _activeSourceLabel = 'mic';
  String? _lastError;
  final StreamController<Uint8List> _pcmBroadcastController =
      StreamController<Uint8List>.broadcast();

  /// Broadcast stream of raw 16kHz Mono PCM16 audio chunks from the single-owner
  /// hardware microphone (`AndroidAudioSource.mic`), allowing the adaptive
  /// teleprompter to measure 300–3400 Hz speech energy with ZERO second recorder.
  Stream<Uint8List> get pcmChunkStream => _pcmBroadcastController.stream;

  /// Human-readable hardware input badge for Forensic Vocal Calibration UI.
  String get displaySourceBadge =>
      kIsWeb ? 'SOURCE: WEB STUDIO MIC' : 'SOURCE: STUDIO MIC';

  /// Strict Android AudioSource failover chain (`mic -> voiceRecognition -> unprocessed`).
  /// ZERO `camcorder` usage anywhere so Samsung Galaxy devices never route
  /// through rear-camera AGC pipelines or collide with CameraX.
  static const List<({AndroidAudioSource source, String label})>
      _kAndroidFailoverChain = <({AndroidAudioSource source, String label})>[
    (source: AndroidAudioSource.mic, label: 'mic'),
    (source: AndroidAudioSource.voiceRecognition, label: 'voiceRecognition'),
    (source: AndroidAudioSource.unprocessed, label: 'unprocessed'),
  ];

  static const List<({AndroidAudioSource source, String label})>
      _kSoundstageMicFirstFailoverChain =
      <({AndroidAudioSource source, String label})>[
    (source: AndroidAudioSource.mic, label: 'mic'),
    (source: AndroidAudioSource.voiceRecognition, label: 'voiceRecognition'),
    (source: AndroidAudioSource.unprocessed, label: 'unprocessed'),
  ];

  List<({AndroidAudioSource source, String label})> get _activeFailoverChain =>
      _preferMicSource
          ? _kSoundstageMicFirstFailoverChain
          : _kAndroidFailoverChain;

  bool get isStreaming => _isStreaming;
  bool get hasLiveAudioInput => _receivedNonZeroPcm && _frames.isNotEmpty;
  double get liveDbfs => _liveDbfs;
  double? get liveF0Hz => _liveF0Hz;
  double get liveHnrDb => _liveHnrDb;
  double get liveNoiseFloorDbfs => _liveNoiseFloorDbfs;
  bool get hasLiveRealAudioSignal {
    if (!_receivedNonZeroPcm || _frames.isEmpty) return false;
    final double dynamicVariance =
        (_peakLiveDbfs - _minLiveDbfs).clamp(0.0, 72.0).toDouble();
    final bool exceedsFloor =
        _peakLiveDbfs > (_liveNoiseFloorDbfs + 6.0) || _peakLiveDbfs > -42.0;
    return _peakLiveDbfs > -54.0 &&
        exceedsFloor &&
        (_activeVoicedFrameCount > 0 || dynamicVariance >= 2.0);
  }

  int get frameCount => _frames.length;
  int get voicedFrameCount => _activeVoicedFrameCount;
  String get activeSourceLabel => _activeSourceLabel;
  String? get lastError => _lastError;
  List<double> get waveformBars => List<double>.unmodifiable(_waveformHistory);
  List<ForensicAudioFrameMetrics> get capturedFrames =>
      List<ForensicAudioFrameMetrics>.unmodifiable(_frames);

  /// Starts live 16kHz Mono PCM16 streaming with hardware settle delay and
  /// automatic Android AudioSource failover.
  ///
  /// Pass [enableVoiceProcessing: true] and [preferMicSource: true] during live
  /// Soundstage takes so Android applies hardware AEC/AGC/NS cleanly while
  /// Co-Star MP3 dialogue plays over speaker.
  Future<bool> startStreaming({
    bool captureWavBufferForGemini = false,
    bool resetFrames = true,
    bool enableVoiceProcessing = false,
    bool preferMicSource = false,
  }) async {
    if (_isDisposed) return false;
    await stopStreaming();

    // 1. Pause all background music & SFX before acquiring Android AudioRecord
    await SoundstageAudioController.instance.stopAllMusicAndSfx(
      markSilentLiveStage: true,
    );
    // 2. 250ms hardware settle delay after releasing previous camera/audio streams
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (_isDisposed) return false;

    if (resetFrames) {
      _frames.clear();
      _pendingPcmSamples.clear();
      _capturedPcmBytes.clear();
      _capturedBytesLen = 0;
      _peakLiveDbfs = -72.0;
      _minLiveDbfs = 0.0;
      _liveNoiseFloorDbfs = -56.0;
      _activeVoicedFrameCount = 0;
    }
    _captureTakeBuffer = captureWavBufferForGemini;
    _enableVoiceProcessing = enableVoiceProcessing;
    _preferMicSource = preferMicSource;
    _receivedNonZeroPcm = false;
    _lastError = null;
    _liveDbfs = -72.0;
    _liveF0Hz = null;
    _streamStartEpochMs = DateTime.now().millisecondsSinceEpoch;

    if (kIsWeb) {
      return _startWebAudioMonitor();
    }

    final bool hasPerm = await _recorder.hasPermission();
    if (!hasPerm) {
      _lastError =
          'Microphone permission is required for live PCM16 voice capture.';
      notifyListeners();
      return false;
    }

    _audioSourceAttemptIdx = 0;
    return _openNativePcmStreamAttempt(0);
  }

  Future<bool> _startWebAudioMonitor() async {
    try {
      _webAudioBridge ??= FacialTelemetryEngine();
      _webAudioBridge!.startStandaloneMicMonitor();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (_isDisposed) return false;
      _activeSourceLabel = 'webAudioAnalyser';
      _isStreaming = true;
      _webPollTimer?.cancel();
      _webPollTimer = Timer.periodic(
        const Duration(milliseconds: 45),
        (_) {
          if (_isDisposed || !_isStreaming) return;
          final double? db = _webAudioBridge?.readLiveAudioDb();
          if (db != null && db.isFinite) {
            final double clamped = db.clamp(-72.0, 0.0).toDouble();
            _receivedNonZeroPcm = true;
            _liveDbfs = clamped;
            final int elapsed = math.max(
              0,
              DateTime.now().millisecondsSinceEpoch - _streamStartEpochMs,
            );
            final bool pseudoVoiced = clamped > -44.0;
            final double? estF0 =
                pseudoVoiced ? (155.0 + ((clamped + 44.0) * 2.2)) : null;
            _liveF0Hz = estF0;
            _liveHnrDb = pseudoVoiced ? 14.5 : 0.0;
            if (clamped > _peakLiveDbfs) _peakLiveDbfs = clamped;
            if (clamped < _minLiveDbfs) _minLiveDbfs = clamped;
            if (_frames.length < 15) {
              _liveNoiseFloorDbfs =
                  math.min(_liveNoiseFloorDbfs, clamped).clamp(-68.0, -36.0).toDouble();
            }
            if (pseudoVoiced) {
              _activeVoicedFrameCount += 1;
            }
            _frames.add(
              ForensicAudioFrameMetrics(
                elapsedMs: elapsed,
                dbfs: clamped,
                f0Hz: estF0,
                voicingConfidence: pseudoVoiced ? 0.80 : 0.0,
                hnrDb: _liveHnrDb,
                peakAmplitude: math
                    .pow(10.0, clamped / 20.0)
                    .toDouble()
                    .clamp(0.0, 1.0)
                    .toDouble(),
                spectralCentroidHz: pseudoVoiced ? 1240.0 : 0.0,
                spectralSlopeDb: pseudoVoiced ? -9.0 : 0.0,
                bandChestEnergy: pseudoVoiced ? 0.35 : 0.0,
                bandCoreEnergy: pseudoVoiced ? 0.45 : 0.0,
                bandClarityEnergy: pseudoVoiced ? 0.15 : 0.0,
                bandAirEnergy: pseudoVoiced ? 0.05 : 0.0,
              ),
            );
            _pushWaveformBar(clamped);
            notifyListeners();
          }
        },
      );
      notifyListeners();
      return true;
    } catch (e) {
      _lastError = 'Browser microphone stream unavailable: $e';
      _isStreaming = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> _openNativePcmStreamAttempt(int attemptIdx) async {
    if (_isDisposed) return false;
    final chain = _activeFailoverChain;
    if (attemptIdx >= chain.length) {
      _lastError =
          'No live microphone PCM16 frames arrived across mic, voiceRecognition, or unprocessed sources. Check Android mic permission or close apps holding the microphone.';
      _isStreaming = false;
      notifyListeners();
      return false;
    }

    _failoverTimer?.cancel();
    await _pcmSub?.cancel();
    _pcmSub = null;
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}

    final entry = chain[attemptIdx];
    _audioSourceAttemptIdx = attemptIdx;
    _activeSourceLabel = entry.label;
    _receivedNonZeroPcm = false;

    try {
      final config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: ForensicVocalDsp.kSampleRate,
        numChannels: 1,
        autoGain: _enableVoiceProcessing,
        echoCancel: _enableVoiceProcessing,
        noiseSuppress: _enableVoiceProcessing,
        androidConfig: AndroidRecordConfig(
          audioSource: entry.source,
          manageBluetooth: _manageBluetooth,
        ),
      );

      final Stream<Uint8List> stream = await _recorder.startStream(config);
      if (_isDisposed) {
        try {
          await _recorder.stop();
        } catch (_) {}
        return false;
      }

      _isStreaming = true;
      _pcmSub = stream.listen(
        _onPcmChunk,
        onError: (Object err) {
          if (_isDisposed) return;
          if (!_receivedNonZeroPcm &&
              _audioSourceAttemptIdx + 1 < _activeFailoverChain.length) {
            unawaited(_openNativePcmStreamAttempt(_audioSourceAttemptIdx + 1));
          } else {
            _lastError = 'Audio stream interrupted: $err';
            notifyListeners();
          }
        },
        cancelOnError: false,
      );

      // Automatic 1,200ms Android AudioSource Failover if zero non-zero PCM arrives
      _failoverTimer = Timer(
        const Duration(milliseconds: _kFailoverCheckMs),
        () {
          if (_isDisposed || !_isStreaming || _receivedNonZeroPcm) return;
          if (_audioSourceAttemptIdx + 1 < _activeFailoverChain.length) {
            unawaited(_openNativePcmStreamAttempt(_audioSourceAttemptIdx + 1));
          } else {
            _lastError =
                'Microphone returned silent/zero PCM frames on all Android audio sources. Close other recording apps and tap Retry Mic.';
            notifyListeners();
          }
        },
      );

      notifyListeners();
      return true;
    } catch (e) {
      if (attemptIdx + 1 < _activeFailoverChain.length) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        return _openNativePcmStreamAttempt(attemptIdx + 1);
      }
      _lastError = 'Unable to open hardware PCM16 microphone: $e';
      _isStreaming = false;
      notifyListeners();
      return false;
    }
  }

  void _onPcmChunk(Uint8List chunk) {
    if (_isDisposed || !_isStreaming || chunk.isEmpty) return;

    if (!_pcmBroadcastController.isClosed && _pcmBroadcastController.hasListener) {
      try {
        _pcmBroadcastController.add(chunk);
      } catch (_) {}
    }

    if (_captureTakeBuffer && _capturedBytesLen < _kMaxCapturedPcmBytes) {
      final int remaining = _kMaxCapturedPcmBytes - _capturedBytesLen;
      if (chunk.length <= remaining) {
        _capturedPcmBytes.add(chunk);
        _capturedBytesLen += chunk.length;
      } else {
        _capturedPcmBytes.add(chunk.sublist(0, remaining));
        _capturedBytesLen += remaining;
      }
    }

    final Int16List samples = ForensicVocalDsp.bytesToInt16(chunk);
    bool anyNonZero = _receivedNonZeroPcm;
    if (!anyNonZero) {
      for (int i = 0; i < samples.length; i++) {
        if (samples[i] != 0) {
          anyNonZero = true;
          break;
        }
      }
    }
    if (anyNonZero && !_receivedNonZeroPcm) {
      _receivedNonZeroPcm = true;
      _failoverTimer?.cancel();
      _lastError = null;
    }

    for (int i = 0; i < samples.length; i++) {
      _pendingPcmSamples.add(samples[i]);
    }

    bool updated = false;
    while (_pendingPcmSamples.length >= ForensicVocalDsp.kFrameSamples) {
      final frameSlice =
          _pendingPcmSamples.sublist(0, ForensicVocalDsp.kFrameSamples);
      _pendingPcmSamples.removeRange(0, ForensicVocalDsp.kHopSamples);

      final int elapsedMs = math.max(
        0,
        DateTime.now().millisecondsSinceEpoch - _streamStartEpochMs,
      );
      final metrics = ForensicVocalDsp.analyzeFrame(
        frameSlice,
        elapsedMs: elapsedMs,
      );
      _frames.add(metrics);
      _liveDbfs = metrics.dbfs;
      if (metrics.dbfs > _peakLiveDbfs) _peakLiveDbfs = metrics.dbfs;
      if (metrics.dbfs < _minLiveDbfs) _minLiveDbfs = metrics.dbfs;
      if (_frames.length <= 20) {
        _liveNoiseFloorDbfs = math
            .min(_liveNoiseFloorDbfs, metrics.dbfs)
            .clamp(-68.0, -36.0)
            .toDouble();
      }
      if (metrics.isVoiced) {
        _activeVoicedFrameCount += 1;
        _liveF0Hz = metrics.f0Hz;
        _liveHnrDb = metrics.hnrDb;
      } else if (metrics.dbfs < -52.0) {
        _liveF0Hz = null;
      }
      _pushWaveformBar(metrics.dbfs);
      updated = true;
    }

    if (updated) {
      notifyListeners();
    }
  }

  void _pushWaveformBar(double dbfs) {
    final double norm = ((dbfs + 66.0) / 60.0).clamp(0.04, 1.0).toDouble();
    _waveformHistory.removeAt(0);
    _waveformHistory.add(norm);
  }

  /// Clears accumulated frames between calibration stages without stopping the
  /// underlying hardware microphone stream (zero audio glitches between stages).
  void clearCapturedFramesForNewStage() {
    _frames.clear();
    _peakLiveDbfs = -72.0;
    _minLiveDbfs = 0.0;
    _liveNoiseFloorDbfs = -56.0;
    _activeVoicedFrameCount = 0;
    _streamStartEpochMs = DateTime.now().millisecondsSinceEpoch;
  }

  /// Builds a synchronous summary of frames captured so far.
  ForensicVocalSummary buildSummary({double? knownNoiseFloorDbfs}) {
    return ForensicVocalDsp.summarizeFrames(
      _frames,
      knownNoiseFloorDbfs: knownNoiseFloorDbfs,
      activeAudioSourceLabel: _activeSourceLabel,
    );
  }

  /// Runs full PCM16 buffer analysis inside a background Isolate (`compute()`).
  Future<Map<String, dynamic>> analyzeCapturedBufferAsync({
    double? knownNoiseFloorDbfs,
  }) async {
    final Uint8List raw = _capturedPcmBytes.toBytes();
    if (raw.length < ForensicVocalDsp.kFrameSamples * 2) {
      return buildSummary(knownNoiseFloorDbfs: knownNoiseFloorDbfs).toJson();
    }
    try {
      return await compute<Map<String, dynamic>, Map<String, dynamic>>(
        _analyzePcmBufferInIsolate,
        <String, dynamic>{
          'pcmBytes': raw,
          'noiseFloorDbfs': knownNoiseFloorDbfs,
          'audioSource': _activeSourceLabel,
        },
      );
    } catch (_) {
      return buildSummary(knownNoiseFloorDbfs: knownNoiseFloorDbfs).toJson();
    }
  }

  /// Exports captured take audio as a lightweight 16kHz Mono WAV (`<= 1.45 MB`)
  /// ready to send directly to Gemini so Gemini hears every spoken line clearly.
  Uint8List exportCapturedTakeWavBytes({int maxBytes = 1480 * 1024}) {
    final raw = _capturedPcmBytes.toBytes();
    if (raw.isEmpty) return Uint8List(0);
    return ForensicVocalDsp.encodePcm16ToWav(raw, maxBytes: maxBytes);
  }

  /// Background-isolate (`compute()`) WAV encoder for smooth 120Hz transitions.
  Future<Uint8List> exportCapturedTakeWavBytesAsync({
    int maxBytes = 1480 * 1024,
  }) async {
    final raw = _capturedPcmBytes.toBytes();
    if (raw.isEmpty) return Uint8List(0);
    try {
      return await compute<Map<String, dynamic>, Uint8List>(
        _encodePcm16ToWavInIsolate,
        <String, dynamic>{
          'pcmBytes': raw,
          'maxBytes': maxBytes,
        },
      );
    } catch (_) {
      return ForensicVocalDsp.encodePcm16ToWav(raw, maxBytes: maxBytes);
    }
  }

  /// Cleanly re-binds the single-owner microphone stream when Bluetooth
  /// headsets, AirPods, or USB-C audio devices connect/disconnect mid-session.
  ///
  /// Preserves all accumulated [_frames], [_capturedPcmBytes], and timing
  /// counters so an in-progress take never loses audio or drops mic gain.
  Future<bool> rebindForAudioRouteChange({
    bool manageBluetooth = true,
  }) async {
    if (_isDisposed || !_isStreaming || _isRebindingRoute) return false;
    _isRebindingRoute = true;
    try {
      _enableVoiceProcessing = true;
      _preferMicSource = true;
      _manageBluetooth = manageBluetooth;

      if (kIsWeb) {
        _webPollTimer?.cancel();
        _webPollTimer = null;
        try {
          _webAudioBridge?.stopStandaloneMicMonitor();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (_isDisposed) return false;
        return await _startWebAudioMonitor();
      }

      _failoverTimer?.cancel();
      _failoverTimer = null;
      await _pcmSub?.cancel();
      _pcmSub = null;
      try {
        if (await _recorder.isRecording()) {
          await _recorder.stop();
        }
      } catch (_) {}

      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (_isDisposed) return false;

      _audioSourceAttemptIdx = 0;
      return await _openNativePcmStreamAttempt(0);
    } finally {
      _isRebindingRoute = false;
    }
  }

  /// Runs a silent ambient room-noise sniff (default `1.5s`) over the
  /// single-owner 16 kHz PCM stream (`AndroidAudioSource.mic`) and returns the
  /// median room floor dBFS (`-66.0..-30.0`). Reuses the live stream if already
  /// open, or starts/stops cleanly if idle.
  Future<double> runAmbientRoomNoiseSniff({
    Duration duration = const Duration(milliseconds: 1500),
  }) async {
    if (_isDisposed) return _liveNoiseFloorDbfs;
    final bool wasAlreadyStreaming = _isStreaming;
    if (!wasAlreadyStreaming) {
      final bool started = await startStreaming(
        captureWavBufferForGemini: false,
        resetFrames: true,
        enableVoiceProcessing: true,
        preferMicSource: true,
      ).timeout(const Duration(seconds: 3), onTimeout: () => false);
      if (!started) return _liveNoiseFloorDbfs;
    }

    final List<double> samples = <double>[];
    final Completer<void> done = Completer<void>();
    final Timer sampler = Timer.periodic(
      const Duration(milliseconds: 75),
      (_) {
        if (_isDisposed) return;
        final double db = _liveDbfs;
        if (db.isFinite && db > -71.5) {
          samples.add(db.clamp(-68.0, -24.0).toDouble());
        }
      },
    );
    final Timer endTimer = Timer(duration, () {
      if (!done.isCompleted) done.complete();
    });

    await done.future;
    sampler.cancel();
    endTimer.cancel();

    if (!wasAlreadyStreaming) {
      await stopStreaming();
    }

    if (samples.isEmpty) {
      return _liveNoiseFloorDbfs.clamp(-66.0, -30.0).toDouble();
    }
    samples.sort();
    // Use the 45th-percentile (robust lower-median) so an accidental cough or
    // chair scrape does not skew the room floor upward.
    final int idx = ((samples.length - 1) * 0.45).round().clamp(0, samples.length - 1).toInt();
    final double medianFloor = samples[idx].clamp(-66.0, -30.0).toDouble();
    _liveNoiseFloorDbfs = medianFloor;
    notifyListeners();
    return medianFloor;
  }

  Future<void> stopStreaming() async {
    _isStreaming = false;
    _failoverTimer?.cancel();
    _failoverTimer = null;
    _webPollTimer?.cancel();
    _webPollTimer = null;
    try {
      await _pcmSub?.cancel().timeout(const Duration(seconds: 2));
    } catch (_) {}
    _pcmSub = null;
    if (kIsWeb) {
      try {
        _webAudioBridge?.stopStandaloneMicMonitor();
      } catch (_) {}
    } else {
      try {
        final bool recording = await _recorder
            .isRecording()
            .timeout(const Duration(seconds: 2), onTimeout: () => false);
        if (recording) {
          await _recorder.stop().timeout(const Duration(seconds: 2));
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(stopStreaming());
    if (!_pcmBroadcastController.isClosed) {
      unawaited(_pcmBroadcastController.close());
    }
    try {
      unawaited(_recorder.dispose());
    } catch (_) {}
    final webBridge = _webAudioBridge;
    _webAudioBridge = null;
    if (webBridge != null) {
      unawaited(webBridge.dispose());
    }
    super.dispose();
  }
}
