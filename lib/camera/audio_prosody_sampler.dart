import 'dart:math' as math;
import '../audio/voice_baseline.dart';

/// Pure-Dart Audio Prosody & Cadence Summary (eGeMAPS-Lite acoustic telemetry).
///
/// Tracks real-time microphone energy (dBFS), dynamic range (whisper-to-roar),
/// dramatic pauses, dead-air detection, and post-curveball vocal surge latency
/// — calibrated per actor using their saved [VoiceBaseline].
class AudioProsodySummary {
  final int totalSamples;
  final double avgDb;
  final double peakDb;
  final double dynamicRangeDb;
  final double activeSpeechRatio;
  final int dramaticPauseCount;
  final double vocalEnergyVariance;
  final double? curveballVocalSurgeMs;
  final double preCurveballAvgDb;
  final double postCurveballAvgDb;
  final bool hasRealMicTelemetry;
  final bool voiceBaselineApplied;
  final double calibratedSpeechThresholdDb;
  final double calibratedNoiseFloorDb;
  final double calibratedDynamicRatio;

  const AudioProsodySummary({
    required this.totalSamples,
    required this.avgDb,
    required this.peakDb,
    required this.dynamicRangeDb,
    required this.activeSpeechRatio,
    required this.dramaticPauseCount,
    required this.vocalEnergyVariance,
    required this.curveballVocalSurgeMs,
    required this.preCurveballAvgDb,
    required this.postCurveballAvgDb,
    required this.hasRealMicTelemetry,
    this.voiceBaselineApplied = false,
    this.calibratedSpeechThresholdDb = -46.5,
    this.calibratedNoiseFloorDb = -52.0,
    this.calibratedDynamicRatio = 1.0,
  });

  factory AudioProsodySummary.empty() {
    return const AudioProsodySummary(
      totalSamples: 0,
      avgDb: -60.0,
      peakDb: -60.0,
      dynamicRangeDb: 0.0,
      activeSpeechRatio: 0.0,
      dramaticPauseCount: 0,
      vocalEnergyVariance: 0.0,
      curveballVocalSurgeMs: null,
      preCurveballAvgDb: -60.0,
      postCurveballAvgDb: -60.0,
      hasRealMicTelemetry: false,
      voiceBaselineApplied: false,
      calibratedSpeechThresholdDb: -46.5,
      calibratedNoiseFloorDb: -52.0,
      calibratedDynamicRatio: 1.0,
    );
  }

  /// True when the actor stayed effectively silent / muted across the take.
  bool get isSilentOrDeadAir => totalSamples >= 10 && activeSpeechRatio < 0.15;

  /// Converts summary into a compact prompt string for Gemini/Groq/OpenRouter AI judging.
  String toPromptText() {
    if (totalSamples == 0) {
      return 'No live microphone prosody telemetry recorded.';
    }
    final surgeText = curveballVocalSurgeMs != null
        ? '${curveballVocalSurgeMs!.round()}ms vocal shift after curveball'
        : 'no post-curveball vocal surge detected';
    final calibrationNote = voiceBaselineApplied
        ? ' | Calibrated Speech Threshold: ${calibratedSpeechThresholdDb.toStringAsFixed(1)} dB | Personal Range Ratio: ${(calibratedDynamicRatio * 100).round()}%'
        : '';
    return 'Samples: $totalSamples (${hasRealMicTelemetry ? "live mic stream" : "estimated envelope"}) | '
        'Active Speech Ratio: ${(activeSpeechRatio * 100).round()}% | '
        'Avg Volume: ${avgDb.toStringAsFixed(1)} dB | '
        'Peak Projection: ${peakDb.toStringAsFixed(1)} dB | '
        'Dynamic Range (whisper-to-roar): ${dynamicRangeDb.toStringAsFixed(1)} dB | '
        'Vocal Energy StdDev: ${vocalEnergyVariance.toStringAsFixed(2)} dB | '
        'Dramatic Pauses (300ms-1500ms): $dramaticPauseCount | '
        'Pre->Post Curveball dB: ${preCurveballAvgDb.toStringAsFixed(1)} -> ${postCurveballAvgDb.toStringAsFixed(1)} dB ($surgeText)$calibrationNote';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'total_samples': totalSamples,
        'avg_db': double.parse(avgDb.toStringAsFixed(2)),
        'peak_db': double.parse(peakDb.toStringAsFixed(2)),
        'dynamic_range_db': double.parse(dynamicRangeDb.toStringAsFixed(2)),
        'active_speech_ratio':
            double.parse(activeSpeechRatio.toStringAsFixed(3)),
        'dramatic_pause_count': dramaticPauseCount,
        'vocal_energy_variance':
            double.parse(vocalEnergyVariance.toStringAsFixed(2)),
        'curveball_vocal_surge_ms': curveballVocalSurgeMs?.round(),
        'pre_curveball_avg_db':
            double.parse(preCurveballAvgDb.toStringAsFixed(2)),
        'post_curveball_avg_db':
            double.parse(postCurveballAvgDb.toStringAsFixed(2)),
        'has_real_mic_telemetry': hasRealMicTelemetry,
        'voice_baseline_applied': voiceBaselineApplied,
        'calibrated_speech_threshold_db':
            double.parse(calibratedSpeechThresholdDb.toStringAsFixed(2)),
        'calibrated_noise_floor_db':
            double.parse(calibratedNoiseFloorDb.toStringAsFixed(2)),
        'calibrated_dynamic_ratio':
            double.parse(calibratedDynamicRatio.toStringAsFixed(3)),
      };
}

class _ProsodyTick {
  final int elapsedMs;
  final double db;
  final bool isHardwareSample;

  const _ProsodyTick({
    required this.elapsedMs,
    required this.db,
    required this.isHardwareSample,
  });
}

/// Real-time 10Hz acoustic prosody sampler driven by LiveKit/hardware mic levels
/// and optionally calibrated by each actor's persistent [VoiceBaseline].
class AudioProsodySampler {
  static const double _defaultCalibratedNoiseFloorDb = -52.0;

  final List<_ProsodyTick> _ticks = <_ProsodyTick>[];
  VoiceBaseline? _voiceBaseline;
  int _takeStartEpochMs = 0;
  int? _curveballTriggeredMs;
  double? _preCurveballBaselineDb;
  double? _curveballVocalSurgeMs;
  bool _isSampling = false;
  double _livePreviewDb = -60.0;
  bool _hasPreviewHardwareSignal = false;

  bool get isSampling => _isSampling;
  int get sampleCount => _ticks.length;
  VoiceBaseline? get voiceBaseline => _voiceBaseline;
  double get livePreviewDb => _livePreviewDb;
  double get noiseFloorThresholdDb => _pauseSilenceThresholdDb;
  bool get hasPreviewHardwareSignal => _hasPreviewHardwareSignal;

  /// True during Script Prep when the single-owner mic stream is receiving
  /// real signal above the studio ambient floor (not flatlined or muted).
  bool get isPreviewMicLive =>
      _hasPreviewHardwareSignal &&
      (_livePreviewDb > (_pauseSilenceThresholdDb - 6.0) ||
          _livePreviewDb > -50.0);

  /// 5 normalized bar heights (`0.16..1.0`) for the `[● MIC LIVE]` viewfinder HUD.
  List<double> get previewFiveBarLevels {
    final double norm =
        ((_livePreviewDb + 58.0) / 42.0).clamp(0.0, 1.0).toDouble();
    return <double>[
      (norm * 0.72 + 0.14).clamp(0.16, 1.0).toDouble(),
      (norm * 0.92 + 0.16).clamp(0.16, 1.0).toDouble(),
      (norm * 1.05 + 0.18).clamp(0.16, 1.0).toDouble(),
      (norm * 0.88 + 0.16).clamp(0.16, 1.0).toDouble(),
      (norm * 0.68 + 0.14).clamp(0.16, 1.0).toDouble(),
    ];
  }

  /// Updates the lightweight pre-take mic HUD without polluting `_ticks`.
  void recordPreTakeProbeDb(double db, {bool isHardwareSample = true}) {
    final double clamped = db.clamp(-72.0, 0.0).toDouble();
    _livePreviewDb = clamped;
    if (isHardwareSample && clamped > -68.0) {
      _hasPreviewHardwareSignal = true;
    }
  }

  void resetPreTakeProbe() {
    _livePreviewDb = -60.0;
    _hasPreviewHardwareSignal = false;
  }

  double get calibratedNoiseFloorDb =>
      (_voiceBaseline?.ambientNoiseDb ?? _defaultCalibratedNoiseFloorDb)
          .clamp(-68.0, -24.0)
          .toDouble();

  /// Adaptive voice activity floor: `(calibratedNoiseFloorDb + 5.5).clamp(-54.0, -36.0)`.
  double get _activeSpeechThresholdDb =>
      (calibratedNoiseFloorDb + 5.5).clamp(-54.0, -36.0).toDouble();

  double get _pauseSilenceThresholdDb =>
      (calibratedNoiseFloorDb + 3.5).clamp(-56.0, -38.0).toDouble();

  void setVoiceBaseline(VoiceBaseline? baseline) {
    _voiceBaseline = baseline;
  }

  void startTake({int? startEpochMs, VoiceBaseline? voiceBaseline}) {
    if (voiceBaseline != null) {
      _voiceBaseline = voiceBaseline;
    }
    _takeStartEpochMs =
        (startEpochMs != null && startEpochMs > 0)
            ? startEpochMs
            : DateTime.now().millisecondsSinceEpoch;
    _ticks.clear();
    _curveballTriggeredMs = null;
    _preCurveballBaselineDb = null;
    _curveballVocalSurgeMs = null;
    _isSampling = true;
  }

  void stopTake() {
    _isSampling = false;
  }

  /// Marks the exact millisecond when the 15s Director's Curveball dropped.
  void markCurveballTriggered(int elapsedMs) {
    _curveballTriggeredMs = elapsedMs;
    final recent = _ticks
        .where((t) => t.elapsedMs >= elapsedMs - 3000 && t.elapsedMs <= elapsedMs)
        .toList();
    if (recent.isNotEmpty) {
      final sum = recent.fold<double>(0.0, (a, b) => a + b.db);
      _preCurveballBaselineDb = sum / recent.length;
    }
  }

  /// Records a decibel sample (`-60.0` to `0.0` dBFS) at `elapsedMs`.
  void recordSample({
    required int elapsedMs,
    required double db,
    bool isHardwareSample = true,
  }) {
    if (!_isSampling) return;
    final double gainAdjustDb = _voiceBaseline != null
        ? ((_voiceBaseline!.recommendedMicGain - 1.0) * 8.0)
            .clamp(-4.0, 4.0)
            .toDouble()
        : 0.0;
    final clampedDb = (db + gainAdjustDb).clamp(-60.0, 0.0).toDouble();
    _ticks.add(
      _ProsodyTick(
        elapsedMs: elapsedMs,
        db: clampedDb,
        isHardwareSample: isHardwareSample,
      ),
    );

    // Measure post-curveball vocal shift latency (>= 5.5 dB energy shift)
    if (_curveballTriggeredMs != null &&
        _curveballVocalSurgeMs == null &&
        _preCurveballBaselineDb != null &&
        elapsedMs > _curveballTriggeredMs!) {
      if ((clampedDb - _preCurveballBaselineDb!).abs() >= 5.5) {
        _curveballVocalSurgeMs =
            (elapsedMs - _curveballTriggeredMs!).toDouble();
      }
    }
  }

  /// Convenience overload driven by live 100ms WebRTC/hardware VU polls.
  void recordSampleDb(
    double dbLevel, {
    bool isHardwareSample = false,
  }) {
    if (!_isSampling) return;
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int elapsedMs = _takeStartEpochMs > 0
        ? math.max(0, nowMs - _takeStartEpochMs)
        : (_ticks.length * 100);
    recordSample(
      elapsedMs: elapsedMs,
      db: dbLevel,
      isHardwareSample: isHardwareSample,
    );
  }

  /// Computes a deterministic acoustic prosody report for the completed take.
  AudioProsodySummary buildSummary() {
    if (_ticks.isEmpty) return AudioProsodySummary.empty();

    final int n = _ticks.length;
    final double speechThreshold = _activeSpeechThresholdDb;
    final double pauseThreshold = _pauseSilenceThresholdDb;

    double sumDb = 0.0;
    double peakDb = -60.0;
    double minActiveDb = 0.0;
    int activeCount = 0;
    bool anyHardware = false;

    for (final t in _ticks) {
      sumDb += t.db;
      if (t.db > peakDb) peakDb = t.db;
      if (t.db >= speechThreshold) {
        activeCount++;
        if (t.db < minActiveDb) minActiveDb = t.db;
      }
      if (t.isHardwareSample) anyHardware = true;
    }

    final double avgDb = sumDb / n;
    final double activeSpeechRatio = (activeCount / n).clamp(0.0, 1.0).toDouble();

    // Dynamic range (whisper-to-roar) measured between 15th and 95th percentile active speech
    final activeDbs = _ticks
        .where((t) => t.db >= speechThreshold)
        .map((t) => t.db)
        .toList()
      ..sort();
    double dynamicRangeDb = 0.0;
    if (activeDbs.length >= 4) {
      final p15 = activeDbs[(activeDbs.length * 0.15)
          .floor()
          .clamp(0, activeDbs.length - 1)
          .toInt()];
      final p95 = activeDbs[(activeDbs.length * 0.95)
          .floor()
          .clamp(0, activeDbs.length - 1)
          .toInt()];
      dynamicRangeDb = math.max(0.0, p95 - p15);
    } else if (activeDbs.isNotEmpty) {
      dynamicRangeDb = math.max(0.0, peakDb - minActiveDb);
    }

    final double expectedRange = _voiceBaseline?.dynamicRangeDb ?? 16.0;
    final double calibratedDynamicRatio = expectedRange > 1.0
        ? (dynamicRangeDb / expectedRange).clamp(0.0, 2.0).toDouble()
        : 1.0;

    // Variance / standard deviation of vocal energy
    double sqDiffSum = 0.0;
    for (final t in _ticks) {
      final diff = t.db - avgDb;
      sqDiffSum += diff * diff;
    }
    final double stdDev = math.sqrt(sqDiffSum / n);

    // Count dramatic pauses: silence gaps (300ms..1500ms) bounded by active speech
    int dramaticPauses = 0;
    bool hasSpokenBefore = false;
    int? pauseStartMs;
    for (final t in _ticks) {
      final bool isSilent = t.db < pauseThreshold;
      if (!isSilent) {
        if (pauseStartMs != null && hasSpokenBefore) {
          final gapMs = t.elapsedMs - pauseStartMs;
          if (gapMs >= 300 && gapMs <= 1500) {
            dramaticPauses++;
          }
        }
        pauseStartMs = null;
        hasSpokenBefore = true;
      } else if (hasSpokenBefore && pauseStartMs == null) {
        pauseStartMs = t.elapsedMs;
      }
    }

    // Pre vs Post Curveball average dB
    double preAvg = avgDb;
    double postAvg = avgDb;
    if (_curveballTriggeredMs != null) {
      final pre =
          _ticks.where((t) => t.elapsedMs <= _curveballTriggeredMs!).toList();
      final post =
          _ticks.where((t) => t.elapsedMs > _curveballTriggeredMs!).toList();
      if (pre.isNotEmpty) {
        preAvg = pre.fold<double>(0.0, (a, b) => a + b.db) / pre.length;
      }
      if (post.isNotEmpty) {
        postAvg = post.fold<double>(0.0, (a, b) => a + b.db) / post.length;
      }
    }

    return AudioProsodySummary(
      totalSamples: n,
      avgDb: avgDb,
      peakDb: peakDb,
      dynamicRangeDb: dynamicRangeDb,
      activeSpeechRatio: activeSpeechRatio,
      dramaticPauseCount: dramaticPauses,
      vocalEnergyVariance: stdDev,
      curveballVocalSurgeMs: _curveballVocalSurgeMs,
      preCurveballAvgDb: preAvg,
      postCurveballAvgDb: postAvg,
      hasRealMicTelemetry: anyHardware,
      voiceBaselineApplied: _voiceBaseline?.isCustomCalibrated == true,
      calibratedSpeechThresholdDb: speechThreshold,
      calibratedNoiseFloorDb: calibratedNoiseFloorDb,
      calibratedDynamicRatio: calibratedDynamicRatio,
    );
  }

  /// Formats millisecond offset as `MM:SS.mmm` for AI Director receipt stamps.
  static String _formatStampMs(int ms) {
    final safe = ms < 0 ? 0 : ms;
    final mins = (safe ~/ 60000).toString().padLeft(2, '0');
    final secs = ((safe % 60000) ~/ 1000).toString().padLeft(2, '0');
    final millis = (safe % 1000).toString().padLeft(3, '0');
    return '$mins:$secs.$millis';
  }

  /// Builds the structured 4-Channel Audio Prosody JSON payload consumed by
  /// `TriModalJudgingEngine` and `OfflineManager`.
  Map<String, dynamic> buildProsodySummaryJson({
    required int takeDurationMs,
    Map<String, dynamic>? facialTelemetrySummary,
  }) {
    final summary = buildSummary();
    final int safeDurationMs = math.max(1000, takeDurationMs);
    final double deadAirSeconds = double.parse(
      ((1.0 - summary.activeSpeechRatio) * (safeDurationMs / 1000.0))
          .clamp(0.0, safeDurationMs / 1000.0)
          .toStringAsFixed(2),
    );
    final double postCurveballShiftDb = double.parse(
      (summary.postCurveballAvgDb - summary.preCurveballAvgDb)
          .toStringAsFixed(2),
    );

    // Count distinct vocal projection bursts spaced at least 600ms apart
    final double burstThreshold =
        math.max(_activeSpeechThresholdDb + 4.0, summary.avgDb + 4.5);
    int vocalBurstCount = 0;
    int lastBurstMs = -1000;
    final List<String> peakVocalLabels = <String>[];
    final List<_ProsodyTick> sortedByLoudness = List<_ProsodyTick>.from(_ticks)
      ..sort((a, b) => b.db.compareTo(a.db));

    for (final tick in _ticks) {
      if (tick.db >= burstThreshold && (tick.elapsedMs - lastBurstMs) >= 600) {
        vocalBurstCount++;
        lastBurstMs = tick.elapsedMs;
      }
    }

    for (final tick in sortedByLoudness) {
      if (peakVocalLabels.length >= 3) break;
      if (tick.db < _activeSpeechThresholdDb) break;
      final stamp = _formatStampMs(tick.elapsedMs);
      final label = '$stamp (${tick.db.toStringAsFixed(1)} dBFS)';
      if (!peakVocalLabels.contains(label)) {
        peakVocalLabels.add(label);
      }
    }

    return <String, dynamic>{
      ...summary.toJson(),
      'available': _ticks.isNotEmpty,
      'sampleCount': summary.totalSamples,
      'takeDurationMs': safeDurationMs,
      'meanDb': double.parse(summary.avgDb.toStringAsFixed(2)),
      'peakDb': double.parse(summary.peakDb.toStringAsFixed(2)),
      'activeSpeechRatio':
          double.parse(summary.activeSpeechRatio.toStringAsFixed(3)),
      'deadAirSeconds': deadAirSeconds,
      'rmsDynamicRangeDb':
          double.parse(summary.dynamicRangeDb.toStringAsFixed(2)),
      'vocalBurstCount': vocalBurstCount,
      'postCurveballVocalShiftDb': postCurveballShiftDb,
      'curveballVocalSurgeMs': summary.curveballVocalSurgeMs?.round(),
      'dramaticPauseCount': summary.dramaticPauseCount,
      'vocalEnergyVariance':
          double.parse(summary.vocalEnergyVariance.toStringAsFixed(2)),
      'peakVocalLabels': peakVocalLabels,
      'hasRealMicTelemetry': summary.hasRealMicTelemetry,
      'voiceBaselineApplied': summary.voiceBaselineApplied,
      'calibratedSpeechThresholdDb':
          double.parse(summary.calibratedSpeechThresholdDb.toStringAsFixed(2)),
      'calibratedNoiseFloorDbfs':
          double.parse(summary.calibratedNoiseFloorDb.toStringAsFixed(2)),
      'effectiveVoiceFloorDbfs':
          double.parse(summary.calibratedSpeechThresholdDb.toStringAsFixed(2)),
      'snrDb': double.parse(
        (summary.avgDb - summary.calibratedNoiseFloorDb)
            .clamp(0.0, 60.0)
            .toStringAsFixed(2),
      ),
      'calibratedDynamicRatio':
          double.parse(summary.calibratedDynamicRatio.toStringAsFixed(3)),
      if (facialTelemetrySummary != null)
        'facialSyncPresent': facialTelemetrySummary['available'] == true,
    };
  }
}
