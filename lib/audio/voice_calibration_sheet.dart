import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../biometrics/biometric_calibration_studio_sheet.dart';
import '../biometrics/forensic_vocal_dsp.dart';
import '../camera/audio_prosody_sampler.dart';
import '../qa/qa_overlay.dart';
import '../ui/soundstage_audio_controller.dart';
import 'voice_baseline.dart';

/// Guided 5-Second Voice & Microphone Baseline Calibration Sheet powered by
/// 16kHz Mono PCM16 DSP (`ForensicVocalEngine` via `record: ^6.2.1` on
/// Android/iOS + Web Audio API `AnalyserNode` parity on `kIsWeb`).
///
/// Permanently eliminates the Android `-60.0 dB / MICROPHONE CALIBRATION PAUSED`
/// bug via BGM pause + 250ms hardware settle + automatic 1,200ms Android
/// AudioSource failover (`mic` -> `voiceRecognition` -> `unprocessed`).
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
  static const int _kMinStageAMs = 1200;
  static const int _kMaxStageAMs = 3200;
  static const int _kMaxStageBMs = 7500;
  static const int _kTickIntervalMs = 80;
  static const int _kNoSampleTimeoutMs = 3800;
  static const double _kStageASpeechMarginDb = 12.0;

  final ForensicVocalEngine _vocalEngine = ForensicVocalEngine();
  final AudioProsodySampler _prosodySampler = AudioProsodySampler();
  final List<double> _silenceSamplesDb = <double>[];
  final List<double> _speechSamplesDb = <double>[];
  final List<double> _activeSpeechSamplesDb = <double>[];
  final List<double> _capturedF0SamplesHz = <double>[];

  Timer? _sampleTimer;
  int _elapsedMs = 0;
  int _stageBElapsedMs = 0;
  bool _stageALocked = false;
  double _lockedAmbientDb = -52.0;
  double _liveDb = -72.0;
  double _dynamicProgress = 0.0;
  bool _showVoiceLockedBadge = false;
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
    QaBugReporterOverlay.setAutoDockedForFocusMode(true);
    _previousAudioZone = SoundstageAudioController.instance.activeZone;
    unawaited(_prepareAndStartCalibration());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ignore transient AppLifecycleState.inactive focus blips; tear down only on
    // hidden/paused/detached and rebuild on resumed after addPostFrameCallback + 350ms.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _sampleTimer?.cancel();
      _sampleTimer = null;
      _isScanning = false;
      _prosodySampler.stopTake();
      unawaited(_vocalEngine.stopStreaming());
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
    } else if (state == AppLifecycleState.resumed &&
        !_isComplete &&
        _micPermissionGranted &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (!mounted || _isComplete || _isScanning) return;
          unawaited(_prepareAndStartCalibration());
        });
      });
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
                : 'Microphone permission is required to measure your real room noise floor and vocal projection.';
          });
          return;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isScanning = false;
          _isComplete = false;
          _micPermissionGranted = false;
          _errorMessage = 'Could not verify microphone permission ($e).';
        });
        return;
      }
    }

    final bool micReady = await _vocalEngine.startStreaming(
      captureWavBufferForGemini: false,
      resetFrames: true,
    );
    if (!mounted) return;
    if (!micReady) {
      setState(() {
        _isScanning = false;
        _isComplete = false;
        _micPermissionGranted = true;
        _micPermissionPermanentlyDenied = false;
        _errorMessage = _vocalEngine.lastError ??
            'No live PCM16 microphone input detected — check permission or audio focus, then tap Retry Mic.';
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

  double _stdDev(List<double> values) {
    if (values.length < 2) return 99.0;
    final double mean =
        values.fold<double>(0.0, (a, b) => a + b) / values.length;
    final double sq = values.fold<double>(0.0, (a, b) {
      final d = b - mean;
      return a + (d * d);
    });
    return math.sqrt(sq / values.length);
  }

  void _startFiveSecondMicScan() {
    _sampleTimer?.cancel();
    _silenceSamplesDb.clear();
    _speechSamplesDb.clear();
    _activeSpeechSamplesDb.clear();
    _capturedF0SamplesHz.clear();
    _prosodySampler.startTake();
    _elapsedMs = 0;
    _stageBElapsedMs = 0;
    _stageALocked = false;
    _lockedAmbientDb = -52.0;
    _liveDb = -72.0;
    _dynamicProgress = 0.0;
    _showVoiceLockedBadge = false;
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

        final bool hasReal = _vocalEngine.hasLiveAudioInput;
        if (hasReal) {
          final double sampleDb =
              _vocalEngine.liveDbfs.clamp(-72.0, 0.0).toDouble();
          _hardwareSampleCount += 1;
          _hardwareMicActive = true;
          _liveDb = sampleDb;
          _prosodySampler.recordSampleDb(
            sampleDb,
            isHardwareSample: true,
          );
          if (!_stageALocked) {
            _silenceSamplesDb.add(sampleDb);
          } else {
            _stageBElapsedMs += _kTickIntervalMs;
            _speechSamplesDb.add(sampleDb);
            if (sampleDb >= (_lockedAmbientDb + _kStageASpeechMarginDb)) {
              _activeSpeechSamplesDb.add(sampleDb);
            }
            final double? f0 = _vocalEngine.liveF0Hz;
            if (f0 != null && f0 >= 65.0 && f0 <= 520.0) {
              _capturedF0SamplesHz.add(f0);
            }
          }
        } else {
          _liveDb = -72.0;
          if (_stageALocked) {
            _stageBElapsedMs += _kTickIntervalMs;
          }
        }

        if (_elapsedMs >= _kNoSampleTimeoutMs && _hardwareSampleCount == 0) {
          unawaited(_abortNoLiveMicInput());
          return;
        }

        // Stage A: Lock room noise floor dynamically after >= 1.2s of stable
        // ambient signal (std-dev < 3.8 dB across >= 12 frames), or at 3.2s max.
        if (!_stageALocked) {
          final List<double> recentWindow = _silenceSamplesDb.length > 15
              ? _silenceSamplesDb.sublist(_silenceSamplesDb.length - 15)
              : _silenceSamplesDb;
          final bool floorStable = _elapsedMs >= _kMinStageAMs &&
              recentWindow.length >= 12 &&
              _stdDev(recentWindow) <= 3.8;
          final bool floorFallback =
              _elapsedMs >= _kMaxStageAMs && _silenceSamplesDb.length >= 6;
          if (floorStable || floorFallback) {
            _stageALocked = true;
            _lockedAmbientDb = _trimmedMean(
              _silenceSamplesDb,
              fallback: -48.5,
            ).clamp(-70.0, -24.0).toDouble();
            _stageBElapsedMs = 0;
            HapticFeedback.selectionClick();
          }
          _dynamicProgress =
              ((_elapsedMs / _kMinStageAMs).clamp(0.0, 1.0) * 0.42).toDouble();
          setState(() {});
          return;
        }

        // Stage B: Lock dynamically the instant active speech exceeds
        // noiseFloor + 12 dB across >= 8 active frames, captures fundamental
        // pitch band (F0), and captures dynamic peak range (>= 14 dB).
        final double peakSeen = _speechSamplesDb.isEmpty
            ? _lockedAmbientDb
            : _speechSamplesDb.reduce(math.max);
        final double seenRangeDb = peakSeen - _lockedAmbientDb;
        final double activeRatio =
            (_activeSpeechSamplesDb.length / 8.0).clamp(0.0, 1.0).toDouble();
        final double f0Bonus = _capturedF0SamplesHz.length >= 3 ? 0.14 : 0.0;
        final double rangeBonus = seenRangeDb >= 14.0 ? 0.14 : 0.0;
        _dynamicProgress = (0.42 + (activeRatio * 0.30) + f0Bonus + rangeBonus)
            .clamp(0.42, 0.99)
            .toDouble();

        final bool dynamicVoiceCriteriaMet =
            _activeSpeechSamplesDb.length >= 8 &&
            (_capturedF0SamplesHz.length >= 3 || _stageBElapsedMs >= 2600) &&
            seenRangeDb >= 14.0;
        final bool stageBFallback =
            _stageBElapsedMs >= _kMaxStageBMs && _speechSamplesDb.length >= 6;

        if (dynamicVoiceCriteriaMet || stageBFallback) {
          _dynamicProgress = 1.0;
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
    await _vocalEngine.stopStreaming();
    if (!mounted) return;
    setState(() {
      _isComplete = false;
      _completedBaseline = null;
      _hardwareMicActive = false;
      _liveDb = -72.0;
      _errorMessage = _vocalEngine.lastError ??
          'No live PCM16 microphone input detected across mic, voiceRecognition, or unprocessed sources. Close other recording apps and tap Retry Mic.';
    });
  }

  Future<void> _finalizeCalibration() async {
    if (_isComplete) return;
    _sampleTimer?.cancel();
    _sampleTimer = null;
    _isScanning = false;
    _prosodySampler.stopTake();
    await _vocalEngine.stopStreaming();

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
    ).clamp(-70.0, -24.0).toDouble();

    final sortedSpeech = List<double>.from(_speechSamplesDb)..sort();
    final double rawNormal = sortedSpeech.isEmpty
        ? ambientDb + 12.0
        : sortedSpeech[(sortedSpeech.length * 0.55)
            .floor()
            .clamp(0, sortedSpeech.length - 1)
            .toInt()];
    final double minNormal = math.min(-8.0, ambientDb + 4.0);
    final double normalDb = rawNormal.clamp(minNormal, -4.0).toDouble();

    final double rawPeak = sortedSpeech.isEmpty
        ? normalDb + 8.0
        : sortedSpeech[(sortedSpeech.length * 0.94)
            .floor()
            .clamp(0, sortedSpeech.length - 1)
            .toInt()];
    final double minPeak = math.min(-1.5, normalDb + 2.5);
    final double peakDb = rawPeak.clamp(minPeak, -0.5).toDouble();

    final double dynamicRange =
        math.max(4.0, peakDb - ambientDb).clamp(4.0, 52.0).toDouble();

    final double deltaFromIdeal = -22.0 - normalDb;
    final double recommendedGain =
        (1.0 + (deltaFromIdeal * 0.03)).clamp(0.75, 1.45).toDouble();

    final double whisperDb = sortedSpeech.length >= 4
        ? sortedSpeech[(sortedSpeech.length * 0.18)
                .floor()
                .clamp(0, sortedSpeech.length - 1)
                .toInt()]
            .clamp(ambientDb + 2.5, normalDb - 1.5)
            .toDouble()
        : (ambientDb + ((normalDb - ambientDb) * 0.42))
            .clamp(-62.0, normalDb - 1.5)
            .toDouble();

    final double? baselineF0Hz = _capturedF0SamplesHz.isEmpty
        ? null
        : _trimmedMean(
            _capturedF0SamplesHz,
            fallback: 145.0,
          ).clamp(65.0, 520.0).toDouble();

    final double qualityScore = (
      ((_activeSpeechSamplesDb.length / 8.0).clamp(0.0, 1.0) * 0.40) +
      ((dynamicRange / 20.0).clamp(0.0, 1.0) * 0.35) +
      ((baselineF0Hz != null ? 1.0 : 0.45) * 0.25)
    ).clamp(0.25, 1.0).toDouble();

    final VoiceBaseline baseline = VoiceBaseline(
      ambientNoiseDb: ambientDb,
      normalSpeechDb: normalDb,
      peakProjectionDb: peakDb,
      dynamicRangeDb: dynamicRange,
      recommendedMicGain: recommendedGain,
      calibratedAt: DateTime.now().toUtc(),
      sampleCount: math.max(_hardwareSampleCount, _vocalEngine.frameCount),
      isCustomCalibrated: true,
      whisperDb: whisperDb,
      baselineF0Hz: baselineF0Hz,
      calibrationQualityScore: qualityScore,
    );

    await VoiceBaselineStore.saveForProfile(widget.profileKey, baseline);

    // Distinct Voice Lock warm studio chord + heavy haptic + visual badge
    unawaited(SoundstageAudioController.instance.playCalibrationVoiceLocked());

    if (!mounted) return;
    setState(() {
      _showVoiceLockedBadge = true;
      _dynamicProgress = 1.0;
    });
    await Future<void>.delayed(const Duration(milliseconds: 520));

    if (!mounted) return;
    setState(() {
      _showVoiceLockedBadge = false;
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
    QaBugReporterOverlay.setAutoDockedForFocusMode(false);
    WidgetsBinding.instance.removeObserver(this);
    _sampleTimer?.cancel();
    _sampleTimer = null;
    _prosodySampler.stopTake();
    unawaited(_vocalEngine.stopStreaming());
    _vocalEngine.dispose();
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
    final double progress = _dynamicProgress.clamp(0.0, 1.0).toDouble();
    final bool isSilencePhase = !_stageALocked;
    final double remainingSec = isSilencePhase
        ? ((_kMinStageAMs - _elapsedMs) / 1000.0).clamp(0.0, 3.2).toDouble()
        : ((_kMaxStageBMs - _stageBElapsedMs) / 1000.0)
            .clamp(0.0, 7.5)
            .toDouble();
    final double normalizedLevel =
        ((_liveDb + 72.0) / 68.0).clamp(0.04, 1.0).toDouble();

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
                            'SOUNDSTAGE · 5s PCM16 VOICE CHECK',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 23,
                              letterSpacing: 1.4,
                              color: const Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                        const Text(
                          '16kHz Mono PCM16 room noise floor, natural speaking level & peak roar.',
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
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFFD700),
                  side: const BorderSide(color: Color(0xFFFFD700)),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                ),
                onPressed: () async {
                  await _vocalEngine.stopStreaming();
                  if (!context.mounted) return;
                  Navigator.of(context).pop(_completedBaseline);
                  await BiometricCalibrationStudioSheet.show(
                    context,
                    ownerKey: widget.profileKey,
                    initialTabIndex: 1,
                  );
                },
                icon: const Icon(Icons.biotech_rounded, size: 17),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'UPGRADE TO FULL 3-MIN FORENSIC VOICE + 3D FACE STUDIO (3 SLOTS)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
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
    final Color phaseAccent = _showVoiceLockedBadge
        ? const Color(0xFF10B981)
        : (isSilencePhase
            ? const Color(0xFF0CB6D4)
            : const Color(0xFFFFD700));
    final String phaseTitle = _showVoiceLockedBadge
        ? 'VOICE LOCKED · ACOUSTIC PROFILE SAVED ✓'
        : (isSilencePhase
            ? 'STAGE A · HOLD ROOM SILENCE (1.2s NOISE FLOOR)'
            : 'STAGE B · SPEAK 1 NATURAL LINE (+12 dB ABOVE FLOOR)');
    final String phaseHint = _showVoiceLockedBadge
        ? 'Room floor, vocal pitch band & dynamic peak range locked!'
        : (isSilencePhase
            ? 'Locking stable ambient noise floor automatically via 16kHz PCM16...'
            : 'Say naturally: "Action — every lens on set is watching me right now!"');
    final double? liveF0 = _vocalEngine.liveF0Hz;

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
                    ? 'PCM16 LIVE · ${_vocalEngine.activeSourceLabel.toUpperCase()} ($_hardwareSampleCount SAMPLES)'
                    : 'INITIALIZING PCM16 MIC (${_vocalEngine.activeSourceLabel.toUpperCase()})...',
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
                        size: 36,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_liveDb.toStringAsFixed(1)} dBFS',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      if (liveF0 != null)
                        Text(
                          'F0 ${liveF0.toStringAsFixed(0)} Hz',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0CB6D4),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        _showVoiceLockedBadge
                            ? 'VOICE LOCKED ✓'
                            : (isSilencePhase
                                ? 'LOCKING FLOOR...'
                                : '${_activeSpeechSamplesDb.length}/8 ACTIVE · ${remainingSec.toStringAsFixed(0)}s'),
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
            'PCM16 Calibrated (${baseline.sampleCount} real samples) on ${baseline.formattedCalibratedDate} · Permanently bound to your actor profile.',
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
