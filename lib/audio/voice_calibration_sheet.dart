import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as webrtc;
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../camera/audio_prosody_sampler.dart';
import '../camera/facial_telemetry.dart';
import '../ui/soundstage_audio_controller.dart';
import 'voice_baseline.dart';

/// Guided 5-Second Voice & Microphone Baseline Calibration Sheet.
///
/// Phase 1 (0.0s -> 2.0s): "HOLD SILENCE" — samples ambient room noise floor (`ambientNoiseDb`).
/// Phase 2 (2.0s -> 5.0s): "SPEAK A LINE NATURALLY, THEN PROJECT LOUDLY" — measures
/// `normalSpeechDb`, `peakProjectionDb`, `dynamicRangeDb`, and `recommendedMicGain`.
///
/// Real Hardware Microphone Pipeline:
/// - **Web & iOS Safari PWA (`kIsWeb`)**: Real Web Audio API `AnalyserNode` RMS dBFS
///   via `FacialTelemetryEngine.startStandaloneMicMonitor()` / `readLiveAudioDb()`.
/// - **Android & iOS Native (`!kIsWeb`)**: Real hardware microphone `MediaStream` via
///   `flutter_webrtc` (`getUserMedia` + `RTCPeerConnection.getStats` `audioLevel`),
///   logged through `AudioProsodySampler`.
/// - **Automatic Non-Crashing Fallback**: If microphone permission is denied or no
///   microphone hardware is present, safely falls back to calibrated studio defaults
///   without throwing or freezing.
///
/// Silences background music during the scan (`isLiveSoundstage: true`), enables
/// `WakelockPlus`, respects `WidgetsBindingObserver`, cleanly releases all mic
/// streams/handles in `dispose()`, and saves permanently to `VoiceBaselineStore`
/// (`voice_baseline_v1_<profileId>` + `profiles.voice_baseline`).
class VoiceCalibrationSheet extends StatefulWidget {
  final String profileKey;
  final VoiceBaseline? existingBaseline;

  const VoiceCalibrationSheet({
    super.key,
    required this.profileKey,
    this.existingBaseline,
  });

  static Future<VoiceBaseline?> show(
    BuildContext context, {
    required String profileKey,
    VoiceBaseline? existingBaseline,
  }) {
    return showModalBottomSheet<VoiceBaseline>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xCC04060A),
      builder: (_) => VoiceCalibrationSheet(
        profileKey: profileKey,
        existingBaseline: existingBaseline,
      ),
    );
  }

  @override
  State<VoiceCalibrationSheet> createState() => _VoiceCalibrationSheetState();
}

class _VoiceCalibrationSheetState extends State<VoiceCalibrationSheet>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const int _kSilencePhaseMs = 2000;
  static const int _kTotalCalibrationMs = 5000;
  static const int _kTickIntervalMs = 80;
  static const int _kNoSampleTimeoutMs = 2500;

  final AudioProsodySampler _prosodySampler = AudioProsodySampler();
  final List<double> _silenceSamplesDb = <double>[];
  final List<double> _speechSamplesDb = <double>[];

  // Web Audio API RMS bridge (Web / iOS Safari PWA)
  FacialTelemetryEngine? _webMicEngine;

  // Native Android / iOS live hardware microphone stream + stats probe
  webrtc.MediaStream? _nativeMicStream;
  webrtc.MediaStreamTrack? _nativeAudioTrack;
  webrtc.RTCPeerConnection? _nativeStatsPc;
  bool _isPollingNativeStats = false;
  double? _lastNativeHardwareDb;

  Timer? _sampleTimer;
  int _elapsedMs = 0;
  double _liveDb = -60.0;
  int _hardwareSampleCount = 0;
  bool _hardwareMicActive = false;
  bool _isScanning = false;
  bool _isComplete = false;
  bool _micPermissionGranted = true;
  bool _micPermissionPermanentlyDenied = false;
  String? _errorMessage;
  VoiceBaseline? _completedBaseline;
  SoundstageZone _previousAudioZone = SoundstageZone.starDressingRoom;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _previousAudioZone = SoundstageAudioController.instance.activeZone;
    unawaited(_prepareAndStartCalibration());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _sampleTimer?.cancel();
      _sampleTimer = null;
      _isScanning = false;
      _prosodySampler.stopTake();
      unawaited(_stopLiveMicCapture());
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
    } else if (state == AppLifecycleState.resumed &&
        !_isComplete &&
        _micPermissionGranted &&
        mounted) {
      unawaited(_prepareAndStartCalibration());
    }
  }

  Future<bool> _startLiveMicCapture() async {
    await _stopLiveMicCapture();
    _hardwareMicActive = false;
    _lastNativeHardwareDb = null;

    if (kIsWeb) {
      try {
        _webMicEngine ??= FacialTelemetryEngine();
        _webMicEngine!.startStandaloneMicMonitor();
        // Allow brief settle window for Web AudioContext + getUserMedia grant
        await Future<void>.delayed(const Duration(milliseconds: 220));
        final probe = _webMicEngine!.readLiveAudioDb();
        _hardwareMicActive = probe != null;
        return _hardwareMicActive;
      } catch (_) {
        _hardwareMicActive = false;
        return false;
      }
    }

    // Native Android & iOS: open real hardware mic via flutter_webrtc
    try {
      final stream = await webrtc.navigator.mediaDevices
          .getUserMedia(<String, dynamic>{
            'audio': <String, dynamic>{
              'echoCancellation': false,
              'noiseSuppression': false,
              'autoGainControl': false,
            },
            'video': false,
          })
          .timeout(const Duration(seconds: 4));
      final tracks = stream.getAudioTracks();
      if (tracks.isEmpty) {
        await stream.dispose();
        return false;
      }
      _nativeMicStream = stream;
      _nativeAudioTrack = tracks.first;
      final pc = await webrtc
          .createPeerConnection(<String, dynamic>{'iceServers': <dynamic>[]})
          .timeout(const Duration(seconds: 3));
      await pc.addTrack(_nativeAudioTrack!, stream);
      _nativeStatsPc = pc;
      _hardwareMicActive = true;
      return true;
    } catch (_) {
      await _stopLiveMicCapture();
      _hardwareMicActive = false;
      return false;
    }
  }

  Future<void> _stopLiveMicCapture() async {
    _isPollingNativeStats = false;
    _lastNativeHardwareDb = null;
    _hardwareMicActive = false;

    if (kIsWeb) {
      try {
        _webMicEngine?.stopStandaloneMicMonitor();
      } catch (_) {}
      return;
    }

    final pc = _nativeStatsPc;
    _nativeStatsPc = null;
    final track = _nativeAudioTrack;
    _nativeAudioTrack = null;
    final stream = _nativeMicStream;
    _nativeMicStream = null;

    if (track != null) {
      try {
        await track.stop();
      } catch (_) {}
    }
    if (stream != null) {
      try {
        for (final t in stream.getTracks()) {
          await t.stop();
        }
        await stream.dispose();
      } catch (_) {}
    }
    if (pc != null) {
      try {
        await pc.close();
        await pc.dispose();
      } catch (_) {}
    }
  }

  Future<void> _pollNativeHardwareMicDb() async {
    if (_isPollingNativeStats || !_isScanning || _isComplete) return;
    final pc = _nativeStatsPc;
    final track = _nativeAudioTrack;
    if (pc == null || track == null) return;
    _isPollingNativeStats = true;
    try {
      final reports = await pc.getStats(track);
      for (final report in reports) {
        final values = report.values;
        final rawLevel = values['audioLevel'] ?? values['audioInputLevel'];
        double? parsed;
        if (rawLevel is num) {
          parsed = rawLevel.toDouble();
        } else if (rawLevel != null) {
          parsed = double.tryParse(rawLevel.toString());
        }
        if (parsed != null && parsed.isFinite && parsed >= 0.0) {
          // Normalize either 0.0..1.0 (W3C audioLevel) or 0..32767 (legacy audioInputLevel)
          final double level01 =
              parsed > 1.0 ? (parsed / 32767.0).clamp(0.0, 1.0).toDouble() : parsed.clamp(0.0, 1.0).toDouble();
          final double db = level01 <= 0.001
              ? -60.0
              : (20.0 * (math.log(level01) / math.ln10))
                  .clamp(-60.0, 0.0)
                  .toDouble();
          _lastNativeHardwareDb = db;
          break;
        }
      }
    } catch (_) {
      // Non-fatal: retain last valid reading or fallback safely
    } finally {
      _isPollingNativeStats = false;
    }
  }

  Future<void> _prepareAndStartCalibration() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}

    await SoundstageAudioController.instance.stopAllMusicAndSfx(
      markSilentLiveStage: true,
    );

    if (!kIsWeb) {
      try {
        PermissionStatus status = await Permission.microphone.status;
        if (!status.isGranted) {
          status = await Permission.microphone.request();
        }
        if (!status.isGranted) {
          if (!mounted) return;
          setState(() {
            _isScanning = false;
            _isComplete = false;
            _micPermissionGranted = false;
            _micPermissionPermanentlyDenied =
                status.isPermanentlyDenied || status.isRestricted;
            _errorMessage = _micPermissionPermanentlyDenied
                ? 'Microphone permission is permanently denied. Open App Settings to enable Microphone access, then tap Retry Mic.'
                : 'Microphone permission is required to measure your real room noise floor and vocal projection. Grant Microphone access and tap Retry Mic.';
          });
          return;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isScanning = false;
          _isComplete = false;
          _micPermissionGranted = false;
          _errorMessage =
              'Could not verify microphone permission ($e). Please check Android App Settings and retry.';
        });
        return;
      }
    }

    final bool micReady = await _startLiveMicCapture();
    if (!mounted) return;
    if (!micReady) {
      setState(() {
        _isScanning = false;
        _isComplete = false;
        _micPermissionGranted = true;
        _micPermissionPermanentlyDenied = false;
        _errorMessage =
            'No live microphone input detected — check permission or audio focus, then tap Retry Mic.';
      });
      return;
    }

    setState(() {
      _micPermissionGranted = true;
      _micPermissionPermanentlyDenied = false;
      _errorMessage = null;
    });
    _startFiveSecondMicScan();
  }

  void _startFiveSecondMicScan() {
    _sampleTimer?.cancel();
    _silenceSamplesDb.clear();
    _speechSamplesDb.clear();
    _prosodySampler.startTake();
    _elapsedMs = 0;
    _liveDb = -60.0;
    _hardwareSampleCount = 0;
    _completedBaseline = null;
    setState(() {
      _isScanning = true;
      _isComplete = false;
      _errorMessage = null;
    });

    _sampleTimer = Timer.periodic(
      const Duration(milliseconds: _kTickIntervalMs),
      (_) {
        if (!mounted || !_isScanning || _isComplete) return;
        _elapsedMs += _kTickIntervalMs;

        double? hardwareDb;
        if (kIsWeb) {
          hardwareDb = _webMicEngine?.readLiveAudioDb();
        } else {
          unawaited(_pollNativeHardwareMicDb());
          hardwareDb = _lastNativeHardwareDb;
        }

        final bool isRealSample = hardwareDb != null && hardwareDb.isFinite;
        if (isRealSample) {
          final double sampleDb = hardwareDb.clamp(-65.0, 0.0).toDouble();
          _hardwareSampleCount += 1;
          _hardwareMicActive = true;
          _liveDb = sampleDb;
          _prosodySampler.recordSampleDb(
            sampleDb,
            isHardwareSample: true,
          );
          if (_elapsedMs <= _kSilencePhaseMs) {
            _silenceSamplesDb.add(sampleDb);
          } else {
            _speechSamplesDb.add(sampleDb);
          }
        } else {
          // ZERO simulated bars: hold dead-silent meter until real mic telemetry arrives.
          _liveDb = -60.0;
        }

        // Truthful hardware failure gate: abort if 0 real mic samples arrive within 2.5s.
        if (_elapsedMs >= _kNoSampleTimeoutMs && _hardwareSampleCount == 0) {
          unawaited(_abortNoLiveMicInput());
          return;
        }

        if (_elapsedMs == _kSilencePhaseMs) {
          HapticFeedback.selectionClick();
        }

        if (_elapsedMs >= _kTotalCalibrationMs) {
          unawaited(_finalizeCalibration());
        } else {
          setState(() {});
        }
      },
    );
  }

  Future<void> _abortNoLiveMicInput() async {
    _sampleTimer?.cancel();
    _sampleTimer = null;
    _isScanning = false;
    _prosodySampler.stopTake();
    await _stopLiveMicCapture();
    if (!mounted) return;
    setState(() {
      _isComplete = false;
      _completedBaseline = null;
      _hardwareMicActive = false;
      _liveDb = -60.0;
      _errorMessage =
          'No live microphone input detected — check permission or audio focus (another app may hold the mic), then tap Retry Mic.';
    });
  }

  Future<void> _finalizeCalibration() async {
    if (_isComplete) return;
    _sampleTimer?.cancel();
    _sampleTimer = null;
    _isScanning = false;
    _prosodySampler.stopTake();
    await _stopLiveMicCapture();

    final bool hasHardwareTelemetry = _hardwareSampleCount >= 6;
    if (!hasHardwareTelemetry) {
      if (!mounted) return;
      setState(() {
        _isComplete = false;
        _completedBaseline = null;
        _hardwareMicActive = false;
        _errorMessage =
            'Insufficient live microphone samples captured ($_hardwareSampleCount/6 required). Check mic permission or audio focus and tap Retry Mic.';
      });
      return;
    }

    final double ambientDb = _trimmedMean(
      _silenceSamplesDb,
      fallback: -48.5,
    ).clamp(-65.0, -26.0).toDouble();

    final sortedSpeech = List<double>.from(_speechSamplesDb)..sort();
    final double rawNormal = sortedSpeech.isEmpty
        ? ambientDb + 12.0
        : sortedSpeech[(sortedSpeech.length * 0.55)
                .floor()
                .clamp(0, sortedSpeech.length - 1)
                .toInt()];
    final double minNormal = math.min(-8.0, ambientDb + 4.0);
    final double normalDb = rawNormal
        .clamp(minNormal, -4.0)
        .toDouble();

    final double rawPeak = sortedSpeech.isEmpty
        ? normalDb + 8.0
        : sortedSpeech[(sortedSpeech.length * 0.94)
                .floor()
                .clamp(0, sortedSpeech.length - 1)
                .toInt()];
    final double minPeak = math.min(-1.5, normalDb + 2.5);
    final double peakDb = rawPeak
        .clamp(minPeak, -0.5)
        .toDouble();

    final double dynamicRange =
        math.max(4.0, peakDb - ambientDb).clamp(4.0, 48.0).toDouble();

    // Target normal speech around -22 dBFS; scale gain smoothly between 0.75x and 1.45x
    final double deltaFromIdeal = -22.0 - normalDb;
    final double recommendedGain =
        (1.0 + (deltaFromIdeal * 0.03)).clamp(0.75, 1.45).toDouble();

    final VoiceBaseline baseline = VoiceBaseline(
      ambientNoiseDb: ambientDb,
      normalSpeechDb: normalDb,
      peakProjectionDb: peakDb,
      dynamicRangeDb: dynamicRange,
      recommendedMicGain: recommendedGain,
      calibratedAt: DateTime.now().toUtc(),
      sampleCount: _hardwareSampleCount,
      isCustomCalibrated: true,
    );

    await VoiceBaselineStore.saveForProfile(widget.profileKey, baseline);

    HapticFeedback.mediumImpact();
    try {
      final audio = SoundstageAudioController.instance;
      if (audio.masterEnabled && audio.sfxEnabled) {
        unawaited(audio.playSfx(SoundstageSfx.clapperSnap));
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _completedBaseline = baseline;
      _isComplete = true;
    });
  }

  double _trimmedMean(List<double> samples, {required double fallback}) {
    if (samples.isEmpty) return fallback;
    final sorted = List<double>.from(samples)..sort();
    final trim = (sorted.length * 0.15).floor();
    final start = trim.clamp(0, sorted.length - 1).toInt();
    final end = math.max(start + 1, sorted.length - trim);
    final slice = sorted.sublist(start, end);
    final sum = slice.fold<double>(0.0, (a, b) => a + b);
    return sum / slice.length;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sampleTimer?.cancel();
    _sampleTimer = null;
    _prosodySampler.stopTake();
    unawaited(_stopLiveMicCapture());
    final webEngine = _webMicEngine;
    _webMicEngine = null;
    if (webEngine != null) {
      unawaited(webEngine.dispose());
    }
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

  @override
  Widget build(BuildContext context) {
    final double progress =
        (_elapsedMs / _kTotalCalibrationMs).clamp(0.0, 1.0).toDouble();
    final bool isSilencePhase = _elapsedMs <= _kSilencePhaseMs;
    final double remainingSec =
        ((_kTotalCalibrationMs - _elapsedMs) / 1000.0).clamp(0.0, 5.0).toDouble();
    final double normalizedLevel =
        ((_liveDb + 60.0) / 56.0).clamp(0.04, 1.0).toDouble();

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.only(top: 32),
        decoration: const BoxDecoration(
          color: Color(0xFF07090E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(color: Color(0xFFFFD700), width: 2.0),
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0x260CB6D4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF0CB6D4)),
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFF0CB6D4),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'SOUNDSTAGE · 5s VOICE CALIBRATION',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 23,
                              letterSpacing: 1.4,
                              color: const Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                        const Text(
                          'Calibrates live room noise floor, natural speaking level & peak roar for AI vocal grading.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_completedBaseline),
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              if (_isComplete && _completedBaseline != null)
                _buildCompletedCard(_completedBaseline!)
              else if (!_micPermissionGranted || _errorMessage != null)
                _buildErrorCard()
              else
                _buildLiveVoiceScanner(
                  progress: progress,
                  isSilencePhase: isSilencePhase,
                  remainingSec: remainingSec,
                  normalizedLevel: normalizedLevel,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveVoiceScanner({
    required double progress,
    required bool isSilencePhase,
    required double remainingSec,
    required double normalizedLevel,
  }) {
    final Color phaseAccent =
        isSilencePhase ? const Color(0xFF0CB6D4) : const Color(0xFFFFD700);
    final String phaseTitle = isSilencePhase
        ? 'PHASE 1 (2s) · HOLD SILENCE'
        : 'PHASE 2 (3s) · SPEAK A LINE NATURALLY, THEN PROJECT LOUDLY';
    final String phaseHint = isSilencePhase
        ? 'Measuring your real ambient room noise floor...'
        : 'Try: "You can\'t handle the truth — ROLL THE CAMERAS!"';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _hardwareMicActive
                  ? const Color(0x2210B981)
                  : const Color(0x22F59E0B),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: _hardwareMicActive
                    ? const Color(0xFF10B981)
                    : const Color(0xFFF59E0B),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _hardwareSampleCount > 0
                    ? 'LIVE MICROPHONE TELEMETRY ACTIVE ($_hardwareSampleCount SAMPLES)'
                    : 'AWAITING LIVE MICROPHONE SAMPLES...',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: _hardwareSampleCount > 0
                      ? const Color(0xFF10B981)
                      : const Color(0xFFFDE68A),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: SizedBox(
            width: 210,
            height: 210,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _VoiceGoldRingPainter(
                      progress: progress,
                      accentColor: phaseAccent,
                    ),
                  ),
                ),
                Container(
                  width: 176,
                  height: 176,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF0C101A),
                    border: Border.all(
                      color: phaseAccent.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSilencePhase
                            ? Icons.hearing_rounded
                            : Icons.mic_rounded,
                        color: phaseAccent,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_liveDb.toStringAsFixed(1)} dB',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${remainingSec.toStringAsFixed(1)}s LEFT',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: phaseAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        // Live animated 24K gold bar meter
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF0C101A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Row(
            children: List<Widget>.generate(18, (index) {
              final double barThreshold = (index + 1) / 18.0;
              final bool lit = normalizedLevel >= barThreshold;
              final Color barColor = index >= 14
                  ? const Color(0xFFE11342)
                  : (index >= 9
                      ? const Color(0xFFFFD700)
                      : const Color(0xFF0CB6D4));
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 70),
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: lit ? barColor : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1320),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: phaseAccent, width: 1.4),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  phaseTitle,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: phaseAccent,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                phaseHint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFFCBD5E1),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE11342), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.mic_off_rounded, color: Color(0xFFE11342), size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MICROPHONE CALIBRATION PAUSED',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFECDD3),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? 'Microphone unavailable right now.',
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFFFECDD3),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: _prepareAndStartCalibration,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('RETRY MIC'),
                  ),
                ),
              ),
              if (!kIsWeb &&
                  (!_micPermissionGranted ||
                      _micPermissionPermanentlyDenied)) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0CB6D4),
                      side: const BorderSide(color: Color(0xFF0CB6D4)),
                    ),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      unawaited(openAppSettings());
                    },
                    icon: const Icon(Icons.settings_rounded, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('OPEN APP SETTINGS'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompletedCard(VoiceBaseline baseline) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF10B981), width: 1.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.verified_rounded,
            color: Color(0xFF10B981),
            size: 46,
          ),
          const SizedBox(height: 10),
          const Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'VOICE BASELINE LOCKED ✓',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                  color: Color(0xFF10B981),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Live Mic Calibrated (${baseline.sampleCount} real samples) on ${baseline.formattedCalibratedDate} · Permanently bound to your actor profile.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _metricPill('ROOM FLOOR', '${baseline.ambientNoiseDb.toStringAsFixed(1)} dB'),
              _metricPill('NATURAL', '${baseline.normalSpeechDb.toStringAsFixed(1)} dB'),
              _metricPill('PEAK ROAR', '${baseline.peakProjectionDb.toStringAsFixed(1)} dB'),
              _metricPill('DYNAMIC RANGE', '${baseline.dynamicRangeDb.toStringAsFixed(1)} dB'),
              _metricPill('MIC GAIN', '${baseline.recommendedMicGain.toStringAsFixed(2)}x'),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF5DEB3),
                    side: const BorderSide(color: Color(0xFFF5DEB3)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    unawaited(_prepareAndStartCalibration());
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('RECALIBRATE'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(context).pop(baseline);
                  },
                  icon: const Icon(Icons.check_circle_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'DONE',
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

  Widget _metricPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF07090E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Color(0xFFF5DEB3),
        ),
      ),
    );
  }
}

class _VoiceGoldRingPainter extends CustomPainter {
  final double progress;
  final Color accentColor;

  const _VoiceGoldRingPainter({
    required this.progress,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 5;

    final trackPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = (progress.clamp(0.0, 1.0).toDouble()) * 2.0 * math.pi;
    final arcPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _VoiceGoldRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor;
  }
}
