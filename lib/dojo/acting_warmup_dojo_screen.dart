import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../audio/voice_baseline.dart';
import '../auth/auth_service.dart';
import '../biometrics/forensic_vocal_dsp.dart';
import '../camera/audio_prosody_sampler.dart';
import '../camera/facial_telemetry.dart';
import '../camera/neutral_face_baseline.dart';
import '../ui/interactive_instructions.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/studio_quick_jump_bar.dart';

/// Three 100% On-Device, Zero-Token, Zero-API-Call Acting Warm-Up Dojo Drills.
enum DojoDrillType {
  stoneFacedPoker,
  whisperToRoar,
  rapidEmotionSwitch;

  String get id {
    switch (this) {
      case DojoDrillType.stoneFacedPoker:
        return 'stone_faced_poker';
      case DojoDrillType.whisperToRoar:
        return 'whisper_to_roar';
      case DojoDrillType.rapidEmotionSwitch:
        return 'rapid_emotion_switch';
    }
  }

  String get title {
    switch (this) {
      case DojoDrillType.stoneFacedPoker:
        return 'STONE-FACED POKER TEST';
      case DojoDrillType.whisperToRoar:
        return 'WHISPER-TO-ROAR VOCAL RANGE';
      case DojoDrillType.rapidEmotionSwitch:
        return 'RAPID EMOTION SWITCH';
    }
  }

  String get shortLabel {
    switch (this) {
      case DojoDrillType.stoneFacedPoker:
        return 'Poker Face';
      case DojoDrillType.whisperToRoar:
        return 'Vocal VU';
      case DojoDrillType.rapidEmotionSwitch:
        return 'Emotion Snap';
    }
  }

  String get subtitle {
    switch (this) {
      case DojoDrillType.stoneFacedPoker:
        return '45s · Hold deadpan neutral face against rapid-fire absurd comedy prompts without breaking a smile.';
      case DojoDrillType.whisperToRoar:
        return '45s · Hit live whisper (-38 dBFS) & explosive roar (-12 dBFS) target zones on cue with the neon VU meter.';
      case DojoDrillType.rapidEmotionSwitch:
        return '45s · Snap between Shock, Smirk, Deadpan & Fury micro-expressions against a live millisecond stopwatch.';
    }
  }

  IconData get icon {
    switch (this) {
      case DojoDrillType.stoneFacedPoker:
        return Icons.sentiment_neutral_rounded;
      case DojoDrillType.whisperToRoar:
        return Icons.graphic_eq_rounded;
      case DojoDrillType.rapidEmotionSwitch:
        return Icons.flash_on_rounded;
    }
  }

  Color get accentColor {
    switch (this) {
      case DojoDrillType.stoneFacedPoker:
        return const Color(0xFF0CB6D4);
      case DojoDrillType.whisperToRoar:
        return const Color(0xFFFFD700);
      case DojoDrillType.rapidEmotionSwitch:
        return const Color(0xFFE11342);
    }
  }

  bool get usesCamera =>
      this == DojoDrillType.stoneFacedPoker ||
      this == DojoDrillType.rapidEmotionSwitch;

  bool get usesMicrophone => this == DojoDrillType.whisperToRoar;
}

/// Target emotion cues for Rapid Emotion Switch drill.
enum RapidEmotionCue {
  shock,
  smirk,
  deadpan,
  fury;

  String get label {
    switch (this) {
      case RapidEmotionCue.shock:
        return 'SHOCK';
      case RapidEmotionCue.smirk:
        return 'SMIRK';
      case RapidEmotionCue.deadpan:
        return 'DEADPAN';
      case RapidEmotionCue.fury:
        return 'FURY';
    }
  }

  String get cueHint {
    switch (this) {
      case RapidEmotionCue.shock:
        return 'Eyes wide open + drop jaw!';
      case RapidEmotionCue.smirk:
        return 'Controlled half-smile, hold lens!';
      case RapidEmotionCue.deadpan:
        return 'Zero smile, ice-cold flat neutral!';
      case RapidEmotionCue.fury:
        return 'Furrow brows hard + intense glare!';
    }
  }

  Color get color {
    switch (this) {
      case RapidEmotionCue.shock:
        return const Color(0xFF0CB6D4);
      case RapidEmotionCue.smirk:
        return const Color(0xFFFFD700);
      case RapidEmotionCue.deadpan:
        return const Color(0xFF94A3B8);
      case RapidEmotionCue.fury:
        return const Color(0xFFE11342);
    }
  }
}

/// Personal-best record persisted locally per `profileId` and per drill.
class DojoPersonalBest {
  final double bestScore;
  final String bestGrade;
  final int drillsCompleted;
  final int? bestReactionMs;

  const DojoPersonalBest({
    required this.bestScore,
    required this.bestGrade,
    required this.drillsCompleted,
    this.bestReactionMs,
  });

  factory DojoPersonalBest.fromMap(Map<String, dynamic> map) {
    return DojoPersonalBest(
      bestScore: ((map['bestScore'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 100.0)
          .toDouble(),
      bestGrade: map['bestGrade']?.toString() ?? 'C',
      drillsCompleted: (map['drillsCompleted'] as num?)?.toInt() ?? 0,
      bestReactionMs: (map['bestReactionMs'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'bestScore': bestScore,
        'bestGrade': bestGrade,
        'drillsCompleted': drillsCompleted,
        'bestReactionMs': bestReactionMs,
      };
}

/// Final scorecard output after a completed 45-second Dojo drill.
class DojoDrillResult {
  final DojoDrillType drill;
  final double score;
  final String grade; // S, A, B, C
  final String primaryStatLabel;
  final String secondaryStatLabel;
  final bool isNewPersonalBest;
  final int? avgReactionMs;

  const DojoDrillResult({
    required this.drill,
    required this.score,
    required this.grade,
    required this.primaryStatLabel,
    required this.secondaryStatLabel,
    required this.isNewPersonalBest,
    this.avgReactionMs,
  });

  static String gradeForScore(double score) {
    if (score >= 90.0) return 'S';
    if (score >= 78.0) return 'A';
    if (score >= 64.0) return 'B';
    return 'C';
  }

  static Color colorForGrade(String grade) {
    switch (grade) {
      case 'S':
        return const Color(0xFFFFD700);
      case 'A':
        return const Color(0xFF10B981);
      case 'B':
        return const Color(0xFF0CB6D4);
      default:
        return const Color(0xFFF59E0B);
    }
  }
}

/// Zero-Token "Acting Warm-Up Dojo" Screen — STRICT $0 CLOUD LAW.
/// Powered 100% by on-device ML Kit / MediaPipe Web WASM facial telemetry,
/// ForensicVocalEngine PCM16 dBFS audio prosody, and local NeutralFaceBaseline
/// / VoiceBaseline calibration. Zero network or AI API calls anywhere!
class ActingWarmupDojoScreen extends StatefulWidget {
  final DojoDrillType initialDrill;

  const ActingWarmupDojoScreen({
    super.key,
    this.initialDrill = DojoDrillType.stoneFacedPoker,
  });

  @override
  State<ActingWarmupDojoScreen> createState() => _ActingWarmupDojoScreenState();
}

class _ActingWarmupDojoScreenState extends State<ActingWarmupDojoScreen>
    with WidgetsBindingObserver {
  static const int _kDrillDurationSec = 45;

  static const List<String> _kAbsurdComedyPrompts = <String>[
    'BREAKING: A pigeon just won Best Supporting Actor over you.',
    'Say "I am a very serious tax attorney" while imagining tiny duck shoes.',
    'Your co-star forgot their pants—keep staring straight into the lens.',
    'Pretend a dramatic orchestral choir is singing about soggy French fries.',
    'The director just whispered "Give me blue-steel mashed potatoes."',
    'A goose is judging your acting from the Boom Mic stand. Do NOT blink.',
    'Imagine winning an Academy Award for playing a haunted toaster.',
    'Hold deadpan while picturing your villain monologue in helium voice.',
    'FINAL BOSS: Do NOT let the corner of your mouth twitch even 1 millimeter!',
  ];

  static const List<RapidEmotionCue> _kEmotionSequence = <RapidEmotionCue>[
    RapidEmotionCue.shock,
    RapidEmotionCue.smirk,
    RapidEmotionCue.deadpan,
    RapidEmotionCue.fury,
    RapidEmotionCue.shock,
    RapidEmotionCue.deadpan,
    RapidEmotionCue.fury,
    RapidEmotionCue.smirk,
    RapidEmotionCue.shock,
  ];

  late DojoDrillType _selectedDrill;
  Map<String, DojoPersonalBest> _personalBests = <String, DojoPersonalBest>{};

  // On-device sensors (ZERO network calls)
  late final FacialTelemetryEngine _facialEngine;
  late final ForensicVocalEngine _vocalEngine;
  final AudioProsodySampler _prosodySampler = AudioProsodySampler();
  NeutralFaceBaseline? _faceBaseline;
  VoiceBaseline? _voiceBaseline;

  hw_cam.CameraController? _cameraController;
  hw_cam.CameraDescription? _frontCamera;
  bool _cameraReady = false;
  bool _cameraStreamActive = false;
  String? _hardwareStatusMessage;

  // Live Drill State
  bool _isRunningDrill = false;
  int _drillStartedEpochMs = 0;
  int _secondsRemaining = _kDrillDurationSec;
  Timer? _drillTickTimer;
  DojoDrillResult? _lastResult;

  // Drill 1: Stone-Faced Poker Test
  int _pokerTotalTicks = 0;
  int _pokerSteadyTicks = 0;
  int _pokerSmileBreaks = 0;
  bool _currentlyBreakingSmile = false;
  double _liveSmileDelta = 0.0;
  int _activeComedyPromptIdx = 0;

  // Drill 2: Whisper-to-Roar Vocal Range
  bool _expectingRoarZone = false; // alternates Whisper (-38 dBFS) <-> Roar (-12 dBFS)
  double _liveDbfs = -60.0;
  double _peakDrillDbfs = -60.0;
  double _minVoicedDrillDbfs = 0.0;
  int _vocalZoneTicks = 0;
  int _vocalZoneHitTicks = 0;
  int _whisperHits = 0;
  int _roarHits = 0;
  bool _inCurrentVocalZone = false;

  // Drill 3: Rapid Emotion Switch
  int _emotionStepIdx = 0;
  int _emotionCueStartedMs = 0;
  int _liveStopwatchMs = 0;
  bool _currentCueLocked = false;
  int _emotionHitsCount = 0;
  final List<int> _reactionLatenciesMs = <int>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedDrill = widget.initialDrill;
    _facialEngine = FacialTelemetryEngine();
    _vocalEngine = ForensicVocalEngine();
    _facialEngine.latestFrameSampleNotifier.addListener(_onFacialFrameSample);
    _vocalEngine.addListener(_onVocalEngineTick);
    _hydrateBaselinesAndBests();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      if (_isRunningDrill || _cameraController != null) {
        unawaited(_stopDrillHardwareOnly());
        if (mounted && _isRunningDrill) {
          setState(() {
            _isRunningDrill = false;
            _hardwareStatusMessage =
                'Drill paused while app was in background. Tap START to restart.';
          });
        }
      }
    }
  }

  String _activeProfileId() {
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.profileId.trim().isNotEmpty) {
      return profile.profileId.trim();
    }
    return 'local_actor_default';
  }

  static String _bestsStorageKey(String profileId) =>
      'acting_warmup_dojo_bests_v1_$profileId';

  Future<void> _hydrateBaselinesAndBests() async {
    final String pid = _activeProfileId();
    try {
      final face = await NeutralFaceBaselineStore.loadForProfile(pid);
      final voice = await VoiceBaselineStore.loadForProfile(pid);
      _faceBaseline = face;
      _voiceBaseline = voice;
      if (face != null) {
        _facialEngine.setNeutralBaseline(face);
      }
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_bestsStorageKey(pid));
      if (raw != null && raw.trim().isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is Map) {
          final Map<String, DojoPersonalBest> loaded =
              <String, DojoPersonalBest>{};
          for (final entry in decoded.entries) {
            if (entry.value is Map) {
              loaded[entry.key.toString()] = DojoPersonalBest.fromMap(
                Map<String, dynamic>.from(entry.value as Map),
              );
            }
          }
          _personalBests = loaded;
        }
      }
    } catch (_) {}

    if (mounted) setState(() {});
  }

  Future<void> _savePersonalBest(DojoDrillType drill, DojoDrillResult res) async {
    final String pid = _activeProfileId();
    final DojoPersonalBest? prev = _personalBests[drill.id];
    final double bestScore =
        prev == null ? res.score : math.max(prev.bestScore, res.score);
    final int? bestReaction = res.avgReactionMs == null
        ? prev?.bestReactionMs
        : (prev?.bestReactionMs == null
            ? res.avgReactionMs
            : math.min(prev!.bestReactionMs!, res.avgReactionMs!));
    _personalBests[drill.id] = DojoPersonalBest(
      bestScore: bestScore,
      bestGrade: DojoDrillResult.gradeForScore(bestScore),
      drillsCompleted: (prev?.drillsCompleted ?? 0) + 1,
      bestReactionMs: bestReaction,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final Map<String, dynamic> serialized = <String, dynamic>{
        for (final entry in _personalBests.entries)
          entry.key: entry.value.toMap(),
      };
      await prefs.setString(_bestsStorageKey(pid), jsonEncode(serialized));
    } catch (_) {}
  }

  Future<void> _initFrontCameraForDrill() async {
    await _disposeCamera();
    if (kIsWeb) {
      _facialEngine.startTake(
        startEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
      if (mounted) {
        setState(() {
          _cameraReady = true;
          _hardwareStatusMessage =
              'On-Device Web Facial Sensor Active (0 Tokens)';
        });
      }
      return;
    }

    try {
      final List<hw_cam.CameraDescription> cameras =
          await hw_cam.availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _cameraReady = false;
            _hardwareStatusMessage = 'No front camera detected on device.';
          });
        }
        return;
      }
      final hw_cam.CameraDescription front = cameras.firstWhere(
        (c) => c.lensDirection == hw_cam.CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _frontCamera = front;
      // Single-Owner Android Mic Pipeline: ALWAYS open CameraController with enableAudio: false
      final controller = hw_cam.CameraController(
        front,
        hw_cam.ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: hw_cam.ImageFormatGroup.nv21,
      );
      await controller.initialize();
      try {
        await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } catch (_) {}
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _cameraController = controller;
      _facialEngine.startTake(
        startEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
      await controller.startImageStream((hw_cam.CameraImage image) {
        if (!_isRunningDrill || _frontCamera == null) return;
        final int elapsedMs =
            DateTime.now().millisecondsSinceEpoch - _drillStartedEpochMs;
        unawaited(
          _facialEngine.analyzeCameraImage(image, _frontCamera!, elapsedMs),
        );
      });
      _cameraStreamActive = true;
      if (mounted) {
        setState(() {
          _cameraReady = true;
          _hardwareStatusMessage = 'On-Device ML Kit Sensor Locked (0 Tokens)';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraReady = false;
          _hardwareStatusMessage = 'Camera preview standby: $e';
        });
      }
    }
  }

  Future<void> _disposeCamera() async {
    _facialEngine.stopTake();
    final ctrl = _cameraController;
    _cameraController = null;
    if (ctrl != null) {
      try {
        if (_cameraStreamActive && ctrl.value.isStreamingImages) {
          await ctrl.stopImageStream();
        }
      } catch (_) {}
      _cameraStreamActive = false;
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
    _cameraReady = false;
  }

  void _onFacialFrameSample() {
    if (!_isRunningDrill || !mounted) return;
    final FacialCueSample? sample = _facialEngine.latestFrameSampleNotifier.value;
    if (sample == null || !sample.faceDetected) return;

    final double restingSmile = _faceBaseline?.restingSmileProb ?? 0.08;

    if (_selectedDrill == DojoDrillType.stoneFacedPoker) {
      _liveSmileDelta = sample.smileDelta;
      final bool isSmiling =
          sample.smileDelta > 0.24 || sample.smileProb > (restingSmile + 0.28);
      if (isSmiling && !_currentlyBreakingSmile) {
        _pokerSmileBreaks += 1;
        HapticFeedback.heavyImpact();
      }
      _currentlyBreakingSmile = isSmiling;
    } else if (_selectedDrill == DojoDrillType.rapidEmotionSwitch &&
        !_currentCueLocked) {
      final RapidEmotionCue target =
          _kEmotionSequence[_emotionStepIdx % _kEmotionSequence.length];
      final bool matched = _matchesEmotionCue(sample, target, restingSmile);
      if (matched) {
        final int nowMs = DateTime.now().millisecondsSinceEpoch;
        final int reactionMs =
            (nowMs - _emotionCueStartedMs).clamp(120, 5000).toInt();
        _currentCueLocked = true;
        _emotionHitsCount += 1;
        _reactionLatenciesMs.add(reactionMs);
        _liveStopwatchMs = reactionMs;
        HapticFeedback.mediumImpact();
      }
    }
  }

  bool _matchesEmotionCue(
    FacialCueSample sample,
    RapidEmotionCue cue,
    double restingSmile,
  ) {
    final double avgEyeOpen =
        ((sample.leftEyeOpen + sample.rightEyeOpen) * 0.5)
            .clamp(0.0, 1.0)
            .toDouble();
    switch (cue) {
      case RapidEmotionCue.shock:
        return sample.mouthAperture > 0.22 ||
            sample.mouthApertureDelta > 0.12 ||
            (avgEyeOpen > 0.88 && sample.browTensionDelta > 0.08);
      case RapidEmotionCue.smirk:
        return sample.smileDelta >= 0.15 ||
            sample.smileProb >= (restingSmile + 0.20);
      case RapidEmotionCue.deadpan:
        return sample.smileDelta.abs() < 0.14 &&
            sample.smileProb < (restingSmile + 0.16) &&
            sample.mouthAperture < 0.20;
      case RapidEmotionCue.fury:
        return sample.browTensionDelta > 0.10 ||
            sample.browTensionIndex > 0.58 ||
            (avgEyeOpen < 0.72 && sample.smileProb < 0.22);
    }
  }

  void _onVocalEngineTick() {
    if (!_isRunningDrill ||
        _selectedDrill != DojoDrillType.whisperToRoar ||
        !mounted) {
      return;
    }
    final double db = _vocalEngine.liveDbfs.clamp(-65.0, 0.0).toDouble();
    _liveDbfs = db;
    _prosodySampler.recordSample(
      elapsedMs: math.max(
        0,
        DateTime.now().millisecondsSinceEpoch - _drillStartedEpochMs,
      ),
      db: db,
      isHardwareSample: true,
    );
    if (db > _peakDrillDbfs) _peakDrillDbfs = db;
    if (db > -52.0 && db < _minVoicedDrillDbfs) {
      _minVoicedDrillDbfs = db;
    }
  }

  Future<void> _startDrill([DojoDrillType? drillOverride]) async {
    final DojoDrillType targetDrill = drillOverride ?? _selectedDrill;
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());

    await _stopDrillHardwareOnly();

    // Silence studio background music so mic & focus stay clean
    await SoundstageAudioController.instance.silenceMusicForSetupOrGameRoom(
      isLiveSoundstage: true,
    );
    try {
      await WakelockPlus.enable();
    } catch (_) {}

    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!mounted) return;
    setState(() {
      _selectedDrill = targetDrill;
      _isRunningDrill = true;
      _lastResult = null;
      _drillStartedEpochMs = nowMs;
      _secondsRemaining = _kDrillDurationSec;
      _hardwareStatusMessage = 'Initializing on-device sensor...';

      // Reset Poker Face counters
      _pokerTotalTicks = 0;
      _pokerSteadyTicks = 0;
      _pokerSmileBreaks = 0;
      _currentlyBreakingSmile = false;
      _liveSmileDelta = 0.0;
      _activeComedyPromptIdx = 0;

      // Reset Whisper-to-Roar counters
      _expectingRoarZone = false;
      _liveDbfs = -60.0;
      _peakDrillDbfs = -60.0;
      _minVoicedDrillDbfs = 0.0;
      _vocalZoneTicks = 0;
      _vocalZoneHitTicks = 0;
      _whisperHits = 0;
      _roarHits = 0;
      _inCurrentVocalZone = false;

      // Reset Rapid Emotion Switch counters
      _emotionStepIdx = 0;
      _emotionCueStartedMs = nowMs;
      _liveStopwatchMs = 0;
      _currentCueLocked = false;
      _emotionHitsCount = 0;
      _reactionLatenciesMs.clear();
    });

    if (targetDrill.usesCamera) {
      await _initFrontCameraForDrill();
    }
    if (targetDrill.usesMicrophone) {
      _prosodySampler.startTake(
        startEpochMs: nowMs,
        voiceBaseline: _voiceBaseline,
      );
      final bool started = await _vocalEngine.startStreaming(
        captureWavBufferForGemini: false,
        resetFrames: true,
        enableVoiceProcessing: false,
        preferMicSource: true,
      );
      if (mounted) {
        setState(() {
          _hardwareStatusMessage = started
              ? 'On-Device PCM16 Mic Live (0 Tokens · 0 Cloud Calls)'
              : 'Mic standby — speak clearly near microphone';
        });
      }
    }

    _drillTickTimer?.cancel();
    _drillTickTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _onDrillTick(),
    );
  }

  void _onDrillTick() {
    if (!_isRunningDrill || !mounted) return;
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final int elapsedMs = nowMs - _drillStartedEpochMs;
    final int elapsedSec = elapsedMs ~/ 1000;
    final int remaining =
        (_kDrillDurationSec - elapsedSec).clamp(0, _kDrillDurationSec).toInt();

    if (_selectedDrill == DojoDrillType.stoneFacedPoker) {
      _pokerTotalTicks += 1;
      if (!_currentlyBreakingSmile) {
        _pokerSteadyTicks += 1;
      }
      _activeComedyPromptIdx =
          (elapsedSec ~/ 5).clamp(0, _kAbsurdComedyPrompts.length - 1).toInt();
    } else if (_selectedDrill == DojoDrillType.whisperToRoar) {
      // Alternate every 5.5 seconds: Whisper (-44..-31 dBFS around -38) <-> Roar (>= -18 around -12)
      final int phaseIndex = (elapsedMs ~/ 5500);
      final bool wantRoar = phaseIndex.isOdd;
      if (wantRoar != _expectingRoarZone) {
        _expectingRoarZone = wantRoar;
        HapticFeedback.selectionClick();
      }
      _vocalZoneTicks += 1;
      final bool inZone = _expectingRoarZone
          ? (_liveDbfs >= -18.5)
          : (_liveDbfs >= -46.0 && _liveDbfs <= -29.0);
      _inCurrentVocalZone = inZone;
      if (inZone) {
        _vocalZoneHitTicks += 1;
        if (_expectingRoarZone) {
          _roarHits += 1;
        } else {
          _whisperHits += 1;
        }
      }
    } else if (_selectedDrill == DojoDrillType.rapidEmotionSwitch) {
      final int nextIdx =
          (elapsedSec ~/ 5).clamp(0, _kEmotionSequence.length - 1).toInt();
      if (nextIdx != _emotionStepIdx) {
        _emotionStepIdx = nextIdx;
        _emotionCueStartedMs = nowMs;
        _currentCueLocked = false;
        _liveStopwatchMs = 0;
        HapticFeedback.selectionClick();
      } else if (!_currentCueLocked) {
        _liveStopwatchMs = (nowMs - _emotionCueStartedMs).clamp(0, 5000).toInt();
      }
    }

    if (remaining <= 0) {
      unawaited(_finishDrill());
      return;
    }

    setState(() {
      _secondsRemaining = remaining;
    });
  }

  Future<void> _finishDrill() async {
    if (!_isRunningDrill) return;
    _drillTickTimer?.cancel();
    _drillTickTimer = null;

    double computedScore = 0.0;
    String stat1 = '';
    String stat2 = '';
    int? avgReactionMs;

    if (_selectedDrill == DojoDrillType.stoneFacedPoker) {
      final double steadyRatio = _pokerTotalTicks <= 0
          ? 0.0
          : (_pokerSteadyTicks / _pokerTotalTicks).clamp(0.0, 1.0).toDouble();
      final double breakPenalty = (_pokerSmileBreaks * 9.0).clamp(0.0, 45.0).toDouble();
      computedScore = ((steadyRatio * 100.0) - breakPenalty)
          .clamp(15.0, 100.0)
          .toDouble();
      stat1 = 'COMPOSURE: ${(steadyRatio * 100).toStringAsFixed(0)}%';
      stat2 = 'SMILE BREAKS: $_pokerSmileBreaks';
    } else if (_selectedDrill == DojoDrillType.whisperToRoar) {
      final double hitRatio = _vocalZoneTicks <= 0
          ? 0.0
          : (_vocalZoneHitTicks / _vocalZoneTicks).clamp(0.0, 1.0).toDouble();
      final double dynamicRangeDb = _minVoicedDrillDbfs < 0
          ? (_peakDrillDbfs - _minVoicedDrillDbfs).clamp(0.0, 42.0).toDouble()
          : 0.0;
      final double rangeBonus = (dynamicRangeDb / 26.0).clamp(0.0, 1.0).toDouble() * 35.0;
      computedScore = ((hitRatio * 75.0) + rangeBonus)
          .clamp(18.0, 100.0)
          .toDouble();
      stat1 =
          'ZONE ACCURACY: ${(hitRatio * 100).toStringAsFixed(0)}% (W:$_whisperHits · R:$_roarHits)';
      stat2 =
          'DYNAMIC SPAN: ${dynamicRangeDb.toStringAsFixed(1)} dB · PEAK ${_peakDrillDbfs.toStringAsFixed(1)} dBFS';
    } else {
      final double hitPct =
          (_emotionHitsCount / _kEmotionSequence.length).clamp(0.0, 1.0).toDouble();
      avgReactionMs = _reactionLatenciesMs.isEmpty
          ? null
          : (_reactionLatenciesMs.reduce((a, b) => a + b) ~/
              _reactionLatenciesMs.length);
      final double speedBonus = avgReactionMs == null
          ? 0.0
          : (((2600 - avgReactionMs) / 2200.0).clamp(0.0, 1.0).toDouble() * 25.0);
      computedScore =
          ((hitPct * 75.0) + speedBonus).clamp(20.0, 100.0).toDouble();
      stat1 = 'EMOTIONS SNAPPED: $_emotionHitsCount / ${_kEmotionSequence.length}';
      stat2 = avgReactionMs != null
          ? 'AVG REACTION: ${avgReactionMs}ms'
          : 'AVG REACTION: -- ms';
    }

    final DojoPersonalBest? prevBest = _personalBests[_selectedDrill.id];
    final bool isNewBest =
        prevBest == null || computedScore > prevBest.bestScore;
    final DojoDrillResult result = DojoDrillResult(
      drill: _selectedDrill,
      score: computedScore,
      grade: DojoDrillResult.gradeForScore(computedScore),
      primaryStatLabel: stat1,
      secondaryStatLabel: stat2,
      isNewPersonalBest: isNewBest,
      avgReactionMs: avgReactionMs,
    );

    await _savePersonalBest(_selectedDrill, result);
    await _stopDrillHardwareOnly();

    if (!mounted) return;
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playVerdictFanfare());
    setState(() {
      _isRunningDrill = false;
      _lastResult = result;
    });
  }

  Future<void> _stopDrillHardwareOnly() async {
    _drillTickTimer?.cancel();
    _drillTickTimer = null;
    await _disposeCamera();
    try {
      await _vocalEngine.stopStreaming();
    } catch (_) {}
    _prosodySampler.stopTake();
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drillTickTimer?.cancel();
    _facialEngine.latestFrameSampleNotifier.removeListener(_onFacialFrameSample);
    _vocalEngine.removeListener(_onVocalEngineTick);
    unawaited(_stopDrillHardwareOnly());
    unawaited(_facialEngine.dispose());
    _vocalEngine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF0CB6D4),
          ),
          onPressed: () async {
            HapticFeedback.lightImpact();
            await _stopDrillHardwareOnly();
            if (!context.mounted) return;
            Navigator.of(context).maybePop();
          },
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'ACTING WARM-UP DOJO · 0 TOKENS · ON-DEVICE',
            style: GoogleFonts.bebasNeue(
              fontSize: 22,
              letterSpacing: 1.4,
              color: const Color(0xFF0CB6D4),
            ),
          ),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'How Warm-Up Dojo Works',
            icon: const Icon(
              Icons.help_outline_rounded,
              color: Color(0xFF0CB6D4),
              size: 20,
            ),
            onPressed: () {
              unawaited(
                InteractiveInstructionsScreen.show(
                  context,
                  initialTabIndex: 4,
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
          children: <Widget>[
            // Quick-Jump Studio Icon Rail for all 3 Dojo Drills
            StudioQuickJumpBar(
              compact: true,
              activeId: _selectedDrill.id,
              margin: const EdgeInsets.only(bottom: 12),
              items: DojoDrillType.values.map((DojoDrillType drill) {
                final best = _personalBests[drill.id];
                return StudioQuickJumpItem(
                  id: drill.id,
                  label: drill.shortLabel,
                  icon: drill.icon,
                  accentColor: drill.accentColor,
                  badgeText: best?.bestGrade,
                  onTap: () {
                    if (_isRunningDrill) return;
                    HapticFeedback.selectionClick();
                    setState(() {
                      _selectedDrill = drill;
                      _lastResult = null;
                    });
                  },
                );
              }).toList(),
            ),

            // Strict Zero-Cloud Privacy & $0 Free Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0C121F),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.7),
                ),
              ),
              child: const Row(
                children: <Widget>[
                  Icon(
                    Icons.offline_bolt_rounded,
                    color: Color(0xFF10B981),
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '100% ON-DEVICE TRAINING · ZERO AI TOKENS · ZERO CLOUD CALLS · UNLIMITED DRILLS',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF34D399),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (_isRunningDrill)
              _buildActiveDrillStage()
            else if (_lastResult != null)
              _buildDojoScorecard(_lastResult!)
            else
              _buildDrillLobbySelector(),
          ],
        ),
      ),
    );
  }

  Widget _buildDrillLobbySelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final DojoDrillType drill in DojoDrillType.values) ...<Widget>[
          _buildDrillCard(drill),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildDrillCard(DojoDrillType drill) {
    final bool selected = drill == _selectedDrill;
    final DojoPersonalBest? best = _personalBests[drill.id];
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedDrill = drill);
      },
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: selected
                ? <Color>[
                    drill.accentColor.withValues(alpha: 0.22),
                    const Color(0xFF0B0E17),
                  ]
                : const <Color>[Color(0xFF111624), Color(0xFF080B12)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? drill.accentColor : const Color(0xFF1E293B),
            width: selected ? 2.4 : 1.3,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xFF05070B),
              offset: Offset(4, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: drill.accentColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: drill.accentColor, width: 1.5),
                  ),
                  child: Icon(drill.icon, color: drill.accentColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          drill.title,
                          style: GoogleFonts.bebasNeue(
                            fontSize: 22,
                            letterSpacing: 1.2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Text(
                        best != null
                            ? 'PERSONAL BEST: GRADE ${best.bestGrade} (${best.bestScore.toStringAsFixed(0)}%) · ${best.drillsCompleted} RUNS'
                            : '45 SECONDS · UNPLAYED · 0 AI TOKENS',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.8,
                          fontWeight: FontWeight.w900,
                          color: drill.accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (best != null)
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: DojoDrillResult.colorForGrade(best.bestGrade),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF05070B),
                        width: 2.2,
                      ),
                    ),
                    child: Text(
                      best.bestGrade,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 23,
                        color: const Color(0xFF05070B),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              drill.subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFCBD5E1),
                height: 1.38,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: drill.accentColor,
                  foregroundColor: const Color(0xFF07090E),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(
                      color: Color(0xFF05070B),
                      width: 2.0,
                    ),
                  ),
                ),
                onPressed: () => _startDrill(drill),
                icon: const Icon(Icons.play_arrow_rounded, size: 22),
                label: Text(
                  'START 45s ${drill.shortLabel.toUpperCase()} DRILL',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveDrillStage() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0F1A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _selectedDrill.accentColor, width: 2.4),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Top Timer + Sensor Pill
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _selectedDrill.title,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 22,
                        letterSpacing: 1.2,
                        color: _selectedDrill.accentColor,
                      ),
                    ),
                    Text(
                      _hardwareStatusMessage ?? 'On-Device Sensor Active',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF07090E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _secondsRemaining <= 8
                        ? const Color(0xFFE11342)
                        : const Color(0xFFFFD700),
                    width: 2.0,
                  ),
                ),
                child: Text(
                  '${_secondsRemaining}s',
                  style: GoogleFonts.bebasNeue(
                    fontSize: 26,
                    color: _secondsRemaining <= 8
                        ? const Color(0xFFE11342)
                        : const Color(0xFFFFD700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_selectedDrill == DojoDrillType.whisperToRoar)
            _buildWhisperToRoarBody()
          else
            _buildCameraFacialDrillBody(),

          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFF5DEB3),
                side: const BorderSide(color: Color(0xFF475569), width: 1.6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => unawaited(_finishDrill()),
              icon: const Icon(Icons.stop_circle_rounded, size: 20),
              label: const Text(
                'FINISH & GRADE DRILL EARLY',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraFacialDrillBody() {
    final bool isPoker = _selectedDrill == DojoDrillType.stoneFacedPoker;
    final RapidEmotionCue activeCue =
        _kEmotionSequence[_emotionStepIdx % _kEmotionSequence.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Upright Portrait Camera Viewfinder (ClipRect + FittedBox + 1/aspectRatio)
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 310,
            decoration: BoxDecoration(
              color: const Color(0xFF05070B),
              border: Border.all(
                color: isPoker
                    ? (_currentlyBreakingSmile
                        ? const Color(0xFFE11342)
                        : const Color(0xFF10B981))
                    : (_currentCueLocked
                        ? const Color(0xFF10B981)
                        : activeCue.color),
                width: 3.0,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (!kIsWeb &&
                    _cameraReady &&
                    _cameraController != null &&
                    _cameraController!.value.isInitialized)
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: 360,
                        height: 360 *
                            (_cameraController!.value.aspectRatio > 0
                                ? _cameraController!.value.aspectRatio
                                : (4 / 3)),
                        child: hw_cam.CameraPreview(_cameraController!),
                      ),
                    ),
                  )
                else
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          _selectedDrill.icon,
                          size: 46,
                          color: _selectedDrill.accentColor,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'ON-DEVICE FACIAL SENSOR ACTIVE',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFCBD5E1),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Non-blocking HUD Overlay (strict IgnorePointer)
                IgnorePointer(
                  ignoring: true,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xD807090E),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isPoker
                                      ? (_currentlyBreakingSmile
                                          ? const Color(0xFFE11342)
                                          : const Color(0xFF10B981))
                                      : const Color(0xFFFFD700),
                                ),
                              ),
                              child: Text(
                                isPoker
                                    ? (_currentlyBreakingSmile
                                        ? '⚠ SMILE DETECTED!'
                                        : '● STONE-FACED LOCKED')
                                    : 'STOPWATCH: ${_liveStopwatchMs}ms',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  color: isPoker
                                      ? (_currentlyBreakingSmile
                                          ? const Color(0xFFE11342)
                                          : const Color(0xFF34D399))
                                      : const Color(0xFFFFD700),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xD807090E),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFF0CB6D4),
                                ),
                              ),
                              child: Text(
                                isPoker
                                    ? 'BREAKS: $_pokerSmileBreaks'
                                    : 'SNAPPED: $_emotionHitsCount/${_kEmotionSequence.length}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        // Bottom Prompt Box
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xE607090E),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isPoker
                                  ? const Color(0xFFFFD700)
                                  : (_currentCueLocked
                                      ? const Color(0xFF10B981)
                                      : activeCue.color),
                              width: 2.0,
                            ),
                          ),
                          child: isPoker
                              ? Column(
                                  children: <Widget>[
                                    Text(
                                      'ABSURDITY PROMPT #${_activeComedyPromptIdx + 1} · DO NOT LAUGH',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9.2,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFFFD700),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _kAbsurdComedyPrompts[
                                          _activeComedyPromptIdx],
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  children: <Widget>[
                                    Text(
                                      _currentCueLocked
                                          ? '✓ SNAPPED IN ${_liveStopwatchMs}ms! HOLD FOR NEXT CUE...'
                                          : 'SNAP IMMEDIATELY TO:',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        color: _currentCueLocked
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFFF5DEB3),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      activeCue.label,
                                      style: GoogleFonts.bebasNeue(
                                        fontSize: 34,
                                        letterSpacing: 2.2,
                                        color: _currentCueLocked
                                            ? const Color(0xFF34D399)
                                            : activeCue.color,
                                      ),
                                    ),
                                    Text(
                                      activeCue.cueHint,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFFCBD5E1),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isPoker) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            'LIVE SMILE DELTA FROM BASELINE: ${(_liveSmileDelta * 100).toStringAsFixed(0)}%',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0CB6D4),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWhisperToRoarBody() {
    final String targetTitle = _expectingRoarZone
        ? 'EXPLOSIVE ROAR PEAK (-12 dBFS)'
        : 'INTENSE WHISPER ZONE (-38 dBFS)';
    final Color targetColor = _expectingRoarZone
        ? const Color(0xFFE11342)
        : const Color(0xFF0CB6D4);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF07090E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _inCurrentVocalZone
                  ? const Color(0xFF10B981)
                  : targetColor,
              width: 2.4,
            ),
          ),
          child: Row(
            children: <Widget>[
              // Graphic-Novel Vertical Neon VU Meter
              SizedBox(
                width: 84,
                height: 250,
                child: CustomPaint(
                  painter: _GraphicNovelVocalVuPainter(
                    liveDbfs: _liveDbfs,
                    expectingRoar: _expectingRoarZone,
                    inTargetZone: _inCurrentVocalZone,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: targetColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: targetColor),
                      ),
                      child: Text(
                        _inCurrentVocalZone
                            ? '✓ ZONE LOCKED!'
                            : 'TARGET ACTIVE CUE',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.8,
                          fontWeight: FontWeight.w900,
                          color: _inCurrentVocalZone
                              ? const Color(0xFF34D399)
                              : targetColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      targetTitle,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 27,
                        letterSpacing: 1.2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _expectingRoarZone
                          ? 'Project from your diaphragm! Push the neon bar into the crimson -12 dBFS Roar zone!'
                          : 'Pull back to a razor-sharp stage whisper inside the cyan -38 dBFS Whisper band!',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFCBD5E1),
                        height: 1.38,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'LIVE MIC: ${_liveDbfs.toStringAsFixed(1)} dBFS',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PEAK: ${_peakDrillDbfs.toStringAsFixed(1)} dBFS · HITS W:$_whisperHits R:$_roarHits',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.2,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDojoScorecard(DojoDrillResult result) {
    final Color gradeColor = DojoDrillResult.colorForGrade(result.grade);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF171E30), Color(0xFF07090E)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: gradeColor, width: 2.8),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(6, 6),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              // Cel-Shaded Grade Seal (S / A / B / C)
              Container(
                width: 82,
                height: 82,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: gradeColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: const Color(0xFF05070B),
                    width: 3.4,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0xFF05070B),
                      offset: Offset(4, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Text(
                  result.grade,
                  style: GoogleFonts.bebasNeue(
                    fontSize: 54,
                    color: const Color(0xFF05070B),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (result.isNewPersonalBest)
                      Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x26FFD700),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFFD700)),
                        ),
                        child: const Text(
                          '★ NEW PERSONAL BEST',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFD700),
                          ),
                        ),
                      ),
                    Text(
                      result.drill.title,
                      style: GoogleFonts.bebasNeue(
                        fontSize: 22,
                        letterSpacing: 1.2,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'DOJO SCORE: ${result.score.toStringAsFixed(1)} / 100',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: gradeColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  result.primaryStatLabel,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  result.secondaryStatLabel,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 1-Tap DRILL AGAIN Button
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: const Color(0xFF05070B),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFF05070B), width: 2.4),
                ),
              ),
              onPressed: () => _startDrill(result.drill),
              icon: const Icon(Icons.replay_rounded, size: 22),
              label: const Text(
                'DRILL AGAIN (0 TOKENS)',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0CB6D4),
                side: const BorderSide(color: Color(0xFF0CB6D4), width: 1.6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _lastResult = null);
              },
              icon: const Icon(Icons.apps_rounded, size: 19),
              label: const Text(
                'CHOOSE ANOTHER DOJO DRILL',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Graphic-novel cel-shaded vertical neon VU bar painter for Whisper-to-Roar drill.
class _GraphicNovelVocalVuPainter extends CustomPainter {
  final double liveDbfs;
  final bool expectingRoar;
  final bool inTargetZone;

  const _GraphicNovelVocalVuPainter({
    required this.liveDbfs,
    required this.expectingRoar,
    required this.inTargetZone,
  });

  double _dbToNorm(double db) =>
      ((db + 60.0) / 60.0).clamp(0.0, 1.0).toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect barRect = Rect.fromLTWH(20, 8, size.width - 28, size.height - 16);
    final RRect rounded = RRect.fromRectAndRadius(barRect, const Radius.circular(12));

    // Obsidian base + thick comic ink outline
    canvas.drawRRect(
      rounded,
      Paint()..color = const Color(0xFF0F172A),
    );

    // Highlight Whisper Zone (-46 to -29 dBFS, centered near -38)
    final double wTop = barRect.bottom - barRect.height * _dbToNorm(-29.0);
    final double wBot = barRect.bottom - barRect.height * _dbToNorm(-46.0);
    canvas.drawRect(
      Rect.fromLTRB(barRect.left + 2, wTop, barRect.right - 2, wBot),
      Paint()
        ..color = (!expectingRoar
                ? const Color(0xFF0CB6D4)
                : const Color(0xFF0CB6D4))
            .withValues(alpha: expectingRoar ? 0.14 : 0.34),
    );

    // Highlight Roar Zone (-18.5 to 0 dBFS, target -12)
    final double rTop = barRect.top + 2;
    final double rBot = barRect.bottom - barRect.height * _dbToNorm(-18.5);
    canvas.drawRect(
      Rect.fromLTRB(barRect.left + 2, rTop, barRect.right - 2, rBot),
      Paint()
        ..color = const Color(0xFFE11342)
            .withValues(alpha: expectingRoar ? 0.36 : 0.14),
    );

    // Live Neon Level Fill
    final double levelNorm = _dbToNorm(liveDbfs);
    final double fillTop = barRect.bottom - (barRect.height * levelNorm);
    final Rect fillRect = Rect.fromLTRB(
      barRect.left + 4,
      fillTop,
      barRect.right - 4,
      barRect.bottom - 4,
    );
    if (fillRect.height > 2) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(fillRect, const Radius.circular(8)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: inTargetZone
                ? const <Color>[Color(0xFF10B981), Color(0xFF34D399)]
                : const <Color>[
                    Color(0xFF0CB6D4),
                    Color(0xFFFFD700),
                    Color(0xFFE11342),
                  ],
          ).createShader(barRect),
      );
    }

    // Thick comic border
    canvas.drawRRect(
      rounded,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = inTargetZone
            ? const Color(0xFF34D399)
            : const Color(0xFFFFD700),
    );

    // Marker labels (-12 and -38)
    void drawTick(double db, String label, Color color) {
      final double y = barRect.bottom - barRect.height * _dbToNorm(db);
      canvas.drawLine(
        Offset(barRect.left - 5, y),
        Offset(barRect.right, y),
        Paint()
          ..color = color
          ..strokeWidth = 1.8,
      );
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 8.2,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    drawTick(-12.0, '-12', const Color(0xFFE11342));
    drawTick(-38.0, '-38', const Color(0xFF0CB6D4));
  }

  @override
  bool shouldRepaint(covariant _GraphicNovelVocalVuPainter oldDelegate) {
    return oldDelegate.liveDbfs != liveDbfs ||
        oldDelegate.expectingRoar != expectingRoar ||
        oldDelegate.inTargetZone != inTargetZone;
  }
}
