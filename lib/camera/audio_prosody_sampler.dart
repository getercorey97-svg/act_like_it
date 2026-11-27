import 'dart:math' as math;

/// Single 100ms audio RMS / VU sample captured locally on-device during a take.
class AudioProsodySample {
  final int elapsedMs;
  final double dbLevel;

  const AudioProsodySample({
    required this.elapsedMs,
    required this.dbLevel,
  });
}

/// Lightweight, 100% on-device audio prosody & cadence sampler ($0 cloud cost,
/// zero `dart:io` imports, safe on both Android SDK 36 and Flutter Web).
///
/// Tracks 100ms VU/RMS dBFS samples across a take and compresses them into a
/// compact (~0.8 KB) JSON payload for 4-channel Gemini multimodal judging and
/// deterministic anti-cheese silence enforcement.
class AudioProsodySampler {
  static const double _kActiveSpeechThresholdDb = -35.0;
  static const double _kVocalBurstSurgeDb = 6.0;
  static const int _kMinPeakSpacingMs = 2500;
  static const int _kMaxPeakVocalTimestamps = 4;

  final List<AudioProsodySample> _samples = <AudioProsodySample>[];
  bool _isRecording = false;
  int _takeStartEpochMs = 0;
  int? _curveballTriggeredAtMs;

  bool get isRecording => _isRecording;
  int get sampleCount => _samples.length;

  void startTake({int? startEpochMs}) {
    _samples.clear();
    _curveballTriggeredAtMs = null;
    _takeStartEpochMs = startEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    _isRecording = true;
  }

  void stopTake() {
    _isRecording = false;
  }

  void reset() {
    _samples.clear();
    _curveballTriggeredAtMs = null;
    _takeStartEpochMs = 0;
    _isRecording = false;
  }

  void markCurveballTriggered(int elapsedMs) {
    _curveballTriggeredAtMs = elapsedMs < 0 ? 0 : elapsedMs;
  }

  void recordSampleDb(double dbLevel, {int? elapsedMs}) {
    if (!_isRecording) return;
    final double safeDb = dbLevel.isFinite ? dbLevel.clamp(-60.0, 0.0).toDouble() : -60.0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final resolvedElapsed = elapsedMs != null && elapsedMs >= 0
        ? elapsedMs
        : (_takeStartEpochMs > 0 ? math.max(0, nowMs - _takeStartEpochMs) : 0);
    _samples.add(
      AudioProsodySample(
        elapsedMs: resolvedElapsed,
        dbLevel: safeDb,
      ),
    );
  }

  /// Compresses recorded 100ms audio samples into a compact ~0.8 KB JSON summary
  /// for Gemini 4-channel judging and offline fallback scoring.
  Map<String, dynamic> buildProsodySummaryJson({int takeDurationMs = 30000}) {
    final safeDurationMs = math.max(1000, takeDurationMs);
    if (_samples.isEmpty) {
      return <String, dynamic>{
        'engine': 'audio_prosody_sampler_v1',
        'available': false,
        'sampleCount': 0,
        'takeDurationMs': safeDurationMs,
        'activeSpeechRatio': 0.0,
        'deadAirSeconds': double.parse((safeDurationMs / 1000.0).toStringAsFixed(1)),
        'meanDb': -60.0,
        'peakDb': -60.0,
        'rmsDynamicRangeDb': 0.0,
        'vocalBurstCount': 0,
        'curveballTriggeredAtMs': _curveballTriggeredAtMs,
        'postCurveballVocalShiftDb': null,
        'peakVocalTimestampsMs': const <int>[],
        'peakVocalLabels': const <String>[],
      };
    }

    double r3(double v) => double.parse(v.toStringAsFixed(3));
    double r1(double v) => double.parse(v.toStringAsFixed(1));

    int activeCount = 0;
    double dbSum = 0.0;
    double peakDb = -60.0;
    double activeFloorDb = 0.0;
    int vocalBurstCount = 0;

    double preCurveballSum = 0.0;
    int preCurveballCount = 0;
    double postCurveballSum = 0.0;
    int postCurveballCount = 0;

    // Rolling window (last 5 samples = ~500ms) for burst surge detection
    final List<double> rollingWindow = <double>[];
    int lastBurstMs = -1200;

    final List<AudioProsodySample> activePeaks = <AudioProsodySample>[];

    for (final s in _samples) {
      final db = s.dbLevel;
      dbSum += db;
      if (db > peakDb) peakDb = db;
      if (db > _kActiveSpeechThresholdDb) {
        activeCount += 1;
        if (db < activeFloorDb) activeFloorDb = db;
        activePeaks.add(s);
      }

      if (rollingWindow.length >= 3) {
        final rollingAvg =
            rollingWindow.fold<double>(0.0, (a, b) => a + b) /
                rollingWindow.length;
        if (db > _kActiveSpeechThresholdDb &&
            (db - rollingAvg) >= _kVocalBurstSurgeDb &&
            (s.elapsedMs - lastBurstMs) >= 1000) {
          vocalBurstCount += 1;
          lastBurstMs = s.elapsedMs;
        }
      }
      rollingWindow.add(db);
      if (rollingWindow.length > 5) {
        rollingWindow.removeAt(0);
      }

      if (_curveballTriggeredAtMs != null) {
        if (s.elapsedMs < _curveballTriggeredAtMs!) {
          preCurveballSum += db;
          preCurveballCount += 1;
        } else {
          postCurveballSum += db;
          postCurveballCount += 1;
        }
      }
    }

    final totalCount = _samples.length;
    final double activeSpeechRatio =
        (activeCount / math.max(1, totalCount)).clamp(0.0, 1.0).toDouble();
    final double deadAirSeconds =
        ((1.0 - activeSpeechRatio) * (safeDurationMs / 1000.0))
            .clamp(0.0, safeDurationMs / 1000.0)
            .toDouble();
    final double meanDb = (dbSum / math.max(1, totalCount)).clamp(-60.0, 0.0).toDouble();
    final effectiveFloor = activeCount > 0 ? activeFloorDb : meanDb;
    final double rmsDynamicRangeDb =
        math.max(0.0, peakDb - effectiveFloor).clamp(0.0, 48.0).toDouble();

    double? postCurveballShiftDb;
    if (preCurveballCount >= 3 && postCurveballCount >= 3) {
      final preAvg = preCurveballSum / preCurveballCount;
      final postAvg = postCurveballSum / postCurveballCount;
      postCurveballShiftDb = r1((postAvg - preAvg).clamp(-30.0, 30.0).toDouble());
    }

    // Pick up to 4 loudest spaced vocal timestamps for millisecond receipts
    activePeaks.sort((a, b) => b.dbLevel.compareTo(a.dbLevel));
    final selectedPeakMs = <int>[];
    for (final candidate in activePeaks) {
      if (selectedPeakMs.length >= _kMaxPeakVocalTimestamps) break;
      final bool tooClose = selectedPeakMs
          .any((existing) => (existing - candidate.elapsedMs).abs() < _kMinPeakSpacingMs);
      if (!tooClose) {
        selectedPeakMs.add(candidate.elapsedMs);
      }
    }
    selectedPeakMs.sort();

    final peakLabels = selectedPeakMs.map(_formatBracketTimestamp).toList();

    return <String, dynamic>{
      'engine': 'audio_prosody_sampler_v1',
      'available': true,
      'sampleCount': totalCount,
      'takeDurationMs': safeDurationMs,
      'activeSpeechRatio': r3(activeSpeechRatio),
      'deadAirSeconds': r1(deadAirSeconds),
      'meanDb': r1(meanDb),
      'peakDb': r1(peakDb),
      'rmsDynamicRangeDb': r1(rmsDynamicRangeDb),
      'vocalBurstCount': vocalBurstCount,
      'curveballTriggeredAtMs': _curveballTriggeredAtMs,
      'postCurveballVocalShiftDb': postCurveballShiftDb,
      'peakVocalTimestampsMs': selectedPeakMs,
      'peakVocalLabels': peakLabels,
    };
  }

  static String _formatBracketTimestamp(int ms) {
    final safe = ms < 0 ? 0 : ms;
    final mins = (safe ~/ 60000).toString().padLeft(2, '0');
    final secs = ((safe % 60000) ~/ 1000).toString().padLeft(2, '0');
    final millis = (safe % 1000).toString().padLeft(3, '0');
    return '[$mins:$secs.$millis]';
  }
}
