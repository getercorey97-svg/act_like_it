import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../audio/voice_baseline.dart';

/// Visual & tracking state of each token in the Voice-Synced Teleprompter.
enum WordState {
  spoken,
  active,
  upcoming,
  skipped,
}

/// Individual token rendered by the Voice-Synced Teleprompter.
class TeleprompterToken {
  final int index;
  final String displayText;
  final String normalizedText;
  final bool isStageCue;
  WordState state;

  TeleprompterToken({
    required this.index,
    required this.displayText,
    required this.normalizedText,
    required this.isStageCue,
    required this.state,
  });
}

/// Immutable speech-recognition & dead-air telemetry report handed off to
/// `TriModalJudgingEngine` and rendered on the Academy Verdict Scorecard.
class VoiceTeleprompterReport {
  final int spokenWordCount;
  final int skippedWordCount;
  final int totalScriptWords;
  final double wordSyncAccuracyPct;
  final double deadAirSeconds;
  final int longestSilenceMs;
  final String recognizedTranscript;
  final bool speechRecognitionAvailable;
  final bool usedAutoPaceFallback;
  final bool androidMicLockBypassed;

  const VoiceTeleprompterReport({
    required this.spokenWordCount,
    required this.skippedWordCount,
    required this.totalScriptWords,
    required this.wordSyncAccuracyPct,
    required this.deadAirSeconds,
    required this.longestSilenceMs,
    required this.recognizedTranscript,
    required this.speechRecognitionAvailable,
    required this.usedAutoPaceFallback,
    this.androidMicLockBypassed = false,
  });

  String get formattedReceiptChip => androidMicLockBypassed
      ? 'AUTO-PACE (RECORDING AUDIO) · VOCALS SCORED FROM MP4'
      : 'LINE SYNC: ${wordSyncAccuracyPct.round()}% · DEAD AIR: ${deadAirSeconds.toStringAsFixed(1)}s';

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'available': !androidMicLockBypassed,
      'spokenWordCount': spokenWordCount,
      'skippedWordCount': skippedWordCount,
      'totalScriptWords': totalScriptWords,
      'wordSyncAccuracyPct':
          double.parse(wordSyncAccuracyPct.toStringAsFixed(1)),
      'deadAirSeconds': double.parse(deadAirSeconds.toStringAsFixed(2)),
      'longestSilenceMs': longestSilenceMs,
      'recognizedTranscript': recognizedTranscript,
      'speechRecognitionAvailable':
          speechRecognitionAvailable && !androidMicLockBypassed,
      'usedAutoPaceFallback': usedAutoPaceFallback,
      'androidMicLockBypassed': androidMicLockBypassed,
    };
  }
}

/// Real-time Voice-Synced Teleprompter & Silence/Non-Speech Detection Controller.
///
/// Replaces blind timer-based highlighting with continuous `speech_to_text`
/// streaming, a 5-word forward fuzzy sliding window (exact, Levenshtein <= 1,
/// contraction equivalents), `[STAGE CUE]` bypass, and 3-signal silence fusion
/// (time since last matched script word, live mic dB vs saved `VoiceBaseline`,
/// and `FacialTelemetryEngine` live mouth-aperture cadence).
class VoiceTeleprompterAligner extends ChangeNotifier {
  static const int _kLookaheadWindowWords = 5;
  static const int _kSilenceFreezeThresholdMs = 1800;
  static const int _kMonitorTickMs = 100;
  static const int _kAutoPaceWordIntervalMs = 410;
  static const int _kAndroidMicLockDetectMs = 1500;

  static const Map<String, String> _kContractionEquivalents = <String, String>{
    'dont': 'do',
    'doesnt': 'does',
    'didnt': 'did',
    'cant': 'can',
    'cannot': 'can',
    'wont': 'will',
    'im': 'i',
    'ive': 'i',
    'ill': 'i',
    'id': 'i',
    'youre': 'you',
    'youve': 'you',
    'youll': 'you',
    'youd': 'you',
    'were': 'we',
    'weve': 'we',
    'well': 'we',
    'theyre': 'they',
    'theyve': 'they',
    'theyll': 'they',
    'thats': 'that',
    'theres': 'there',
    'heres': 'here',
    'whats': 'what',
    'whos': 'who',
    'wheres': 'where',
    'whens': 'when',
    'hows': 'how',
    'its': 'it',
    'hes': 'he',
    'shes': 'she',
    'isnt': 'is',
    'arent': 'are',
    'wasnt': 'was',
    'werent': 'were',
    'havent': 'have',
    'hasnt': 'has',
    'hadnt': 'had',
    'couldnt': 'could',
    'wouldnt': 'would',
    'shouldnt': 'should',
    'mustnt': 'must',
    'lets': 'let',
    'aint': 'is',
    'gonna': 'going',
    'wanna': 'want',
    'gotta': 'got',
    'kinda': 'kind',
    'sorta': 'sort',
    'outta': 'out',
    'lemme': 'let',
    'gimme': 'give',
    'ya': 'you',
    'em': 'them',
    'cause': 'because',
    'cuz': 'because',
    'til': 'until',
    '0': 'zero',
    '1': 'one',
    '2': 'two',
    '3': 'three',
    '4': 'four',
    '5': 'five',
    '6': 'six',
    '7': 'seven',
    '8': 'eight',
    '9': 'nine',
    '10': 'ten',
  };

  final SpeechToText _speechToText = SpeechToText();

  List<TeleprompterToken> _tokens = <TeleprompterToken>[];
  int _currentWordIndex = 0;
  int _totalSpeakableWords = 0;
  bool _isScriptCompleted = false;

  VoiceBaseline? _voiceBaseline;
  bool _autoPaceFallbackEnabled = true;
  bool _isSpeechInitialized = false;
  bool _isSpeechAvailable = false;
  bool _isActive = false;
  bool _isPausedForCoStar = false;
  bool _isListeningSessionOpen = false;
  bool _isRestartPending = false;
  bool _isDisposed = false;

  // Calibrated forensic vocal baseline pacing (from FusedVocalSuperTemplate)
  double _baselineSpeechRateSyllablesPerSec = 3.5; // ~145 WPM default
  double _calibratedNoiseFloorDb = -52.0;
  double _lastPcmLiveDbfs = -72.0;
  double _liveMouthAperture = 0.0;
  int _lastPcmFrameEpochMs = 0;
  bool _pcmVoiceActivityDetected = false;
  bool _singleOwnerPcmVadMode = false;
  bool _externalCoStarSpeaking = false;
  double _pcmWordProgressMs = 0.0;

  // Android exclusive CameraController audio-recording mic lock detection
  bool _isRecordingVideoWithAudio = false;
  int _liveListenElapsedMs = 0;
  bool _receivedAnySttResult = false;
  bool _androidMicLockAutoPace = false;

  // 3-signal silence & dead-air telemetry
  double Function()? _liveMicDbProvider;
  bool Function()? _mouthMotionProvider;
  double _lastSttSoundLevelDb = -60.0;
  bool _hasSttSoundLevel = false;
  int _currentSilenceRunMs = 0;
  int _deadAirAccumulatedMs = 0;
  int _longestSilenceMs = 0;
  bool _isSilenceWarningActive = false;
  int _autoPaceVoiceAccumulatorMs = 0;

  // Progressive transcript tracking across STT restarts
  final List<String> _committedTranscriptChunks = <String>[];
  String _currentSessionTranscript = '';
  int _processedSessionWordCount = 0;

  Timer? _monitorTimer;
  Timer? _restartTimer;

  List<TeleprompterToken> get tokens => List<TeleprompterToken>.unmodifiable(_tokens);
  int get currentWordIndex => _currentWordIndex;
  int get totalSpeakableWords => _totalSpeakableWords;
  bool get isScriptCompleted => _isScriptCompleted;
  bool get isActive => _isActive;
  bool get isPausedForCoStar => _isPausedForCoStar || _externalCoStarSpeaking;
  bool get isSingleOwnerPcmVadMode => _singleOwnerPcmVadMode;
  bool get isAndroidMicLockAutoPace => _androidMicLockAutoPace;
  bool get isSilenceWarningActive =>
      _isSilenceWarningActive &&
      !_isPausedForCoStar &&
      !_externalCoStarSpeaking &&
      !_androidMicLockAutoPace;
  bool get isSpeechAvailable =>
      (_singleOwnerPcmVadMode || _isSpeechAvailable) && !_androidMicLockAutoPace;
  bool get autoPaceFallbackEnabled => _autoPaceFallbackEnabled;
  double get deadAirSeconds =>
      _androidMicLockAutoPace ? 0.0 : (_deadAirAccumulatedMs / 1000.0);
  int get longestSilenceMs => _androidMicLockAutoPace ? 0 : _longestSilenceMs;

  int get spokenWordCount {
    int count = 0;
    for (final token in _tokens) {
      if (!token.isStageCue && token.state == WordState.spoken) {
        count += 1;
      }
    }
    return count;
  }

  int get skippedWordCount {
    int count = 0;
    for (final token in _tokens) {
      if (!token.isStageCue && token.state == WordState.skipped) {
        count += 1;
      }
    }
    return count;
  }

  double get wordSyncAccuracyPct {
    if (_totalSpeakableWords <= 0) return 100.0;
    return ((spokenWordCount / _totalSpeakableWords) * 100.0)
        .clamp(0.0, 100.0)
        .toDouble();
  }

  String get recognizedTranscript {
    final parts = <String>[..._committedTranscriptChunks];
    if (_currentSessionTranscript.trim().isNotEmpty) {
      parts.add(_currentSessionTranscript.trim());
    }
    return parts.join(' ').trim();
  }

  double get _voiceThresholdDb {
    final double floor = _voiceBaseline?.ambientFloorDb ?? _calibratedNoiseFloorDb;
    return (floor + 7.5).clamp(-52.0, -24.0).toDouble();
  }

  /// Real-time VAD gate for single-owner Android PCM16 pacing:
  /// `max(ambientFloorDb + 5.5, -44.0)` clamped cleanly into usable speech range.
  double get _singleOwnerVadGateDb {
    final double floor = _voiceBaseline?.ambientFloorDb ?? _calibratedNoiseFloorDb;
    return math.max(floor + 5.5, -44.0).clamp(-52.0, -28.0).toDouble();
  }

  int get _calibratedAutoPaceWordIntervalMs {
    final double wordsPerSec =
        (_baselineSpeechRateSyllablesPerSec / 1.45).clamp(1.2, 4.8).toDouble();
    return (1000.0 / wordsPerSec).round().clamp(210, 780).toInt();
  }

  /// Tokenizes a script into speakable words and auto-bypassed `[STAGE CUES]`.
  void prepareScript(
    String rawScript, {
    VoiceBaseline? voiceBaseline,
    bool autoPaceFallback = true,
  }) {
    _voiceBaseline = voiceBaseline;
    if (voiceBaseline != null) {
      _calibratedNoiseFloorDb = voiceBaseline.ambientFloorDb;
    }
    _autoPaceFallbackEnabled = autoPaceFallback;
    _tokens = _tokenizeScript(rawScript);
    _totalSpeakableWords = _tokens.where((t) => !t.isStageCue).length;
    _currentWordIndex = 0;
    _isScriptCompleted = _totalSpeakableWords == 0;
    _currentSilenceRunMs = 0;
    _deadAirAccumulatedMs = 0;
    _longestSilenceMs = 0;
    _isSilenceWarningActive = false;
    _autoPaceVoiceAccumulatorMs = 0;
    _isRecordingVideoWithAudio = false;
    _liveListenElapsedMs = 0;
    _receivedAnySttResult = false;
    _hasSttSoundLevel = false;
    _androidMicLockAutoPace = false;
    _lastPcmLiveDbfs = -72.0;
    _liveMouthAperture = 0.0;
    _lastPcmFrameEpochMs = 0;
    _pcmVoiceActivityDetected = false;
    _singleOwnerPcmVadMode = false;
    _externalCoStarSpeaking = false;
    _pcmWordProgressMs = 0.0;
    _committedTranscriptChunks.clear();
    _currentSessionTranscript = '';
    _processedSessionWordCount = 0;

    _advanceCursorPastStageCues();
    _markActiveCursorToken();
    _safeNotifyListeners();
  }

  void setAutoPaceFallback(bool enabled) {
    if (_autoPaceFallbackEnabled == enabled) return;
    _autoPaceFallbackEnabled = enabled;
    _safeNotifyListeners();
  }

  void updateVoiceBaseline(VoiceBaseline? baseline) {
    _voiceBaseline = baseline;
    if (baseline != null) {
      _calibratedNoiseFloorDb = baseline.ambientFloorDb;
    }
  }

  /// Sets calibrated speech rate & noise floor from `FusedVocalSuperTemplate`
  /// so voice-activity teleprompter pacing matches the actor's true cadence.
  void setCalibratedVocalPacing({
    double? speechRateSyllablesPerSec,
    double? noiseFloorDbfs,
  }) {
    if (speechRateSyllablesPerSec != null &&
        speechRateSyllablesPerSec.isFinite) {
      _baselineSpeechRateSyllablesPerSec =
          speechRateSyllablesPerSec.clamp(1.6, 6.5).toDouble();
    }
    if (noiseFloorDbfs != null && noiseFloorDbfs.isFinite) {
      _calibratedNoiseFloorDb = noiseFloorDbfs.clamp(-68.0, -24.0).toDouble();
    }
  }

  /// Ingests live 16kHz PCM16 frame dBFS directly from `ForensicVocalEngine`.
  void ingestLivePcmVoiceActivity(
    double liveDbfs, {
    double? baselineSpeechRateSps,
  }) {
    if (baselineSpeechRateSps != null && baselineSpeechRateSps.isFinite) {
      _baselineSpeechRateSyllablesPerSec =
          baselineSpeechRateSps.clamp(1.6, 6.5).toDouble();
    }
    ingestLiveMicTelemetry(
      dbFs: liveDbfs,
      mouthAperture: _liveMouthAperture,
      isCoStarSpeaking: _isPausedForCoStar || _externalCoStarSpeaking,
    );
  }

  /// Feeds real-time single-owner microphone dBFS, facial mouth aperture, and
  /// Co-Star speaking status into the teleprompter aligner (~50–100ms cadence).
  ///
  /// Drives Android Single-Owner PCM VAD + Speaking-Cadence Pacing without
  /// launching `SpeechRecognizer` concurrently against `AudioRecorder`.
  void ingestLiveMicTelemetry({
    required double dbFs,
    required double mouthAperture,
    required bool isCoStarSpeaking,
  }) {
    if (_isDisposed || !_isActive) return;
    _externalCoStarSpeaking = isCoStarSpeaking;
    if (mouthAperture.isFinite) {
      _liveMouthAperture = mouthAperture.clamp(0.0, 1.0).toDouble();
    }
    if (isCoStarSpeaking || _isPausedForCoStar) {
      _currentSilenceRunMs = 0;
      if (_isSilenceWarningActive) {
        _isSilenceWarningActive = false;
        _safeNotifyListeners();
      }
      return;
    }
    if (!dbFs.isFinite) return;
    _lastPcmLiveDbfs = dbFs.clamp(-72.0, 0.0).toDouble();
    _lastPcmFrameEpochMs = DateTime.now().millisecondsSinceEpoch;

    final double gateDb =
        _singleOwnerPcmVadMode ? _singleOwnerVadGateDb : _voiceThresholdDb;
    if (_lastPcmLiveDbfs > gateDb) {
      _pcmVoiceActivityDetected = true;
      _currentSilenceRunMs = 0;
      if (_isSilenceWarningActive) {
        _isSilenceWarningActive = false;
        _safeNotifyListeners();
      }
    }
  }

  /// Manual tap-to-advance helper available during Calibrated Auto-Pace Mode.
  void advanceWordManually() {
    if (_isDisposed || !_isActive || _isScriptCompleted) return;
    _autoPaceVoiceAccumulatorMs = 0;
    _pcmWordProgressMs = 0.0;
    _advanceOneTokenForVoiceActiveFallback();
  }

  /// Starts live teleprompter sync + silence monitoring.
  ///
  /// When [useSingleOwnerPcmVadMode] is `true` (Android live takes where
  /// `ForensicVocalEngine` owns the single hardware PCM16 mic stream), NEVER
  /// starts `speech_to_text` (`SpeechRecognizer`) so Android never starves the
  /// live mic stream. Instead drives Real-Time VAD + Speaking-Cadence Pacing
  /// via `ingestLiveMicTelemetry(...)`.
  Future<void> startListening({
    double Function()? liveMicDbProvider,
    bool Function()? mouthMotionProvider,
    bool startPausedForCoStar = false,
    bool isRecordingVideoWithAudio = false,
    bool useSingleOwnerPcmVadMode = false,
  }) async {
    if (_isDisposed) return;
    _liveMicDbProvider = liveMicDbProvider;
    _mouthMotionProvider = mouthMotionProvider;
    _isActive = true;
    _isPausedForCoStar = startPausedForCoStar;
    _externalCoStarSpeaking = startPausedForCoStar;
    _isRecordingVideoWithAudio = isRecordingVideoWithAudio;
    _singleOwnerPcmVadMode = useSingleOwnerPcmVadMode;
    _liveListenElapsedMs = 0;
    _receivedAnySttResult = false;
    _hasSttSoundLevel = false;
    _androidMicLockAutoPace = false;
    _currentSilenceRunMs = 0;
    _isSilenceWarningActive = false;
    _autoPaceVoiceAccumulatorMs = 0;
    _pcmWordProgressMs = 0.0;

    if (_singleOwnerPcmVadMode) {
      // Strictly keep OS SpeechRecognizer closed while AudioRecorder owns PCM16.
      _restartTimer?.cancel();
      _restartTimer = null;
      _isRestartPending = false;
      if (_isListeningSessionOpen || _speechToText.isListening) {
        _isListeningSessionOpen = false;
        try {
          await _speechToText.stop();
        } catch (_) {}
      }
      _startMonitorLoop();
      _safeNotifyListeners();
      return;
    }

    if (!_isSpeechInitialized) {
      _isSpeechInitialized = true;
      try {
        _isSpeechAvailable = await _speechToText.initialize(
          onStatus: _handleSpeechStatus,
          onError: _handleSpeechError,
        );
      } catch (e) {
        debugPrint('VoiceTeleprompterAligner init fallback: $e');
        _isSpeechAvailable = false;
      }
    }

    _startMonitorLoop();
    if (!_isPausedForCoStar && _isSpeechAvailable) {
      unawaited(_openSpeechListenSession());
    }
    _safeNotifyListeners();
  }

  /// Half-Duplex Echo Guard: immediately pauses STT/VAD and freezes silence/dead-air
  /// counters while a Single-Player Co-Star or Director Intercom `.mp3` plays.
  Future<void> pauseForCoStarAudio() async {
    if (_isDisposed) return;
    _isPausedForCoStar = true;
    _externalCoStarSpeaking = true;
    _isSilenceWarningActive = false;
    _currentSilenceRunMs = 0;
    _restartTimer?.cancel();
    _restartTimer = null;
    _isRestartPending = false;
    _commitCurrentSessionTranscript();
    if (!_singleOwnerPcmVadMode &&
        (_isListeningSessionOpen || _speechToText.isListening)) {
      _isListeningSessionOpen = false;
      try {
        await _speechToText.stop();
      } catch (_) {}
    }
    _safeNotifyListeners();
  }

  /// Resumes live voice-synced recognition cleanly after the 180ms echo-tail buffer.
  Future<void> resumeAfterCoStarAudio() async {
    if (_isDisposed || !_isActive) return;
    _isPausedForCoStar = false;
    _externalCoStarSpeaking = false;
    _currentSilenceRunMs = 0;
    _isSilenceWarningActive = false;
    _autoPaceVoiceAccumulatorMs = 0;
    _pcmWordProgressMs = 0.0;
    if (!_singleOwnerPcmVadMode && _isSpeechAvailable) {
      unawaited(_openSpeechListenSession());
    }
    _safeNotifyListeners();
  }

  /// Stops STT/VAD and freezes final counters when the take cuts to Judging.
  Future<void> stopListening() async {
    _isActive = false;
    _isPausedForCoStar = false;
    _externalCoStarSpeaking = false;
    _isSilenceWarningActive = false;
    _monitorTimer?.cancel();
    _monitorTimer = null;
    _restartTimer?.cancel();
    _restartTimer = null;
    _isRestartPending = false;
    _commitCurrentSessionTranscript();
    if (_isListeningSessionOpen || _speechToText.isListening) {
      _isListeningSessionOpen = false;
      try {
        await _speechToText.stop();
      } catch (_) {}
    }
    _safeNotifyListeners();
  }

  /// Builds the final structured speech & silence report for `TriModalJudgingEngine`.
  VoiceTeleprompterReport buildReport() {
    final bool hasEffectiveVoiceSync =
        _singleOwnerPcmVadMode || _isSpeechAvailable;
    return VoiceTeleprompterReport(
      spokenWordCount: spokenWordCount,
      skippedWordCount: skippedWordCount,
      totalScriptWords: _totalSpeakableWords,
      wordSyncAccuracyPct: wordSyncAccuracyPct,
      deadAirSeconds: deadAirSeconds,
      longestSilenceMs: longestSilenceMs,
      recognizedTranscript: recognizedTranscript,
      speechRecognitionAvailable:
          hasEffectiveVoiceSync && !_androidMicLockAutoPace,
      usedAutoPaceFallback: _androidMicLockAutoPace ||
          (!hasEffectiveVoiceSync && _autoPaceFallbackEnabled),
      androidMicLockBypassed: _androidMicLockAutoPace,
    );
  }

  Future<void> _openSpeechListenSession() async {
    if (_isDisposed || !_isActive || _isPausedForCoStar || !_isSpeechAvailable) {
      return;
    }
    if (_isListeningSessionOpen || _speechToText.isListening) return;

    _commitCurrentSessionTranscript();
    _isListeningSessionOpen = true;
    try {
      await _speechToText.listen(
        onResult: _handleSpeechResult,
        listenFor: const Duration(seconds: 35),
        pauseFor: const Duration(seconds: 6),
        onSoundLevelChange: _handleSoundLevelChange,
        listenOptions: SpeechListenOptions(
          partialResults: true,
          listenMode: ListenMode.dictation,
          cancelOnError: false,
          autoPunctuation: false,
          enableHapticFeedback: false,
        ),
      );
    } catch (e) {
      debugPrint('VoiceTeleprompterAligner listen restart: $e');
      _isListeningSessionOpen = false;
      _scheduleListenRestart(delayMs: 320);
    }
  }

  void _handleSpeechStatus(String status) {
    if (_isDisposed) return;
    final lower = status.toLowerCase();
    if (lower == 'done' || lower == 'notlistening') {
      _isListeningSessionOpen = false;
      _commitCurrentSessionTranscript();
      if (_isActive && !_isPausedForCoStar && !_isScriptCompleted) {
        _scheduleListenRestart(delayMs: 180);
      }
    }
  }

  void _handleSpeechError(SpeechRecognitionError error) {
    if (_isDisposed) return;
    _isListeningSessionOpen = false;
    _commitCurrentSessionTranscript();
    if (_isActive && !_isPausedForCoStar && !_isScriptCompleted) {
      _scheduleListenRestart(delayMs: 260);
    }
  }

  void _scheduleListenRestart({int delayMs = 200}) {
    if (_isDisposed || !_isActive || _isPausedForCoStar || _isRestartPending) {
      return;
    }
    _isRestartPending = true;
    _restartTimer?.cancel();
    _restartTimer = Timer(Duration(milliseconds: delayMs), () {
      _isRestartPending = false;
      if (!_isDisposed && _isActive && !_isPausedForCoStar) {
        unawaited(_openSpeechListenSession());
      }
    });
  }

  void _handleSoundLevelChange(double level) {
    if (_isDisposed || !level.isFinite) return;
    // speech_to_text returns platform-specific sound level (typically -2..10 on
    // Android or -50..0 dB on iOS/Web). Normalize into -60..0 dBFS range.
    final double normalizedDb = level >= -2.0 && level <= 14.0
        ? (-56.0 + ((level + 2.0) * 3.4)).clamp(-60.0, 0.0).toDouble()
        : level.clamp(-60.0, 0.0).toDouble();
    _lastSttSoundLevelDb = normalizedDb;
    _hasSttSoundLevel = true;
  }

  void _handleSpeechResult(SpeechRecognitionResult result) {
    if (_isDisposed || !_isActive || _isPausedForCoStar) return;
    final raw = result.recognizedWords.trim();
    if (raw.isEmpty) return;
    _receivedAnySttResult = true;
    if (_androidMicLockAutoPace) {
      _androidMicLockAutoPace = false;
    }

    _currentSessionTranscript = raw;
    final words = raw
        .split(RegExp(r'\s+'))
        .map(_normalizeWord)
        .where((w) => w.isNotEmpty)
        .toList();

    if (words.isEmpty) return;

    // If OS recognizer revised the partial string shorter, keep cursor safe.
    if (words.length < _processedSessionWordCount) {
      _processedSessionWordCount = math.max(0, words.length - 1);
    }

    bool anyAdvanced = false;
    for (int i = _processedSessionWordCount; i < words.length; i++) {
      if (_matchSpokenWordAgainstWindow(words[i])) {
        anyAdvanced = true;
      }
    }
    _processedSessionWordCount = words.length;

    if (anyAdvanced) {
      _currentSilenceRunMs = 0;
      _isSilenceWarningActive = false;
      _safeNotifyListeners();
    }
  }

  bool _matchSpokenWordAgainstWindow(String spokenNormalized) {
    if (_isScriptCompleted || spokenNormalized.isEmpty) return false;
    _advanceCursorPastStageCues();
    if (_currentWordIndex >= _tokens.length) {
      _isScriptCompleted = true;
      return false;
    }

    // Collect up to 5 upcoming speakable (non-stage-cue) tokens.
    final candidateIndices = <int>[];
    for (int i = _currentWordIndex;
        i < _tokens.length && candidateIndices.length < _kLookaheadWindowWords;
        i++) {
      if (!_tokens[i].isStageCue) {
        candidateIndices.add(i);
      }
    }
    if (candidateIndices.isEmpty) {
      _isScriptCompleted = true;
      return false;
    }

    int? matchedTokenIdx;
    for (final idx in candidateIndices) {
      if (_wordsFuzzyMatch(_tokens[idx].normalizedText, spokenNormalized)) {
        matchedTokenIdx = idx;
        break;
      }
    }
    if (matchedTokenIdx == null) return false;

    // Mark jumped-over speakable tokens as skipped, matched token as spoken.
    for (int i = _currentWordIndex; i < matchedTokenIdx; i++) {
      if (!_tokens[i].isStageCue && _tokens[i].state != WordState.spoken) {
        _tokens[i].state = WordState.skipped;
      }
    }
    _tokens[matchedTokenIdx].state = WordState.spoken;

    _currentWordIndex = matchedTokenIdx + 1;
    _advanceCursorPastStageCues();
    _markActiveCursorToken();
    return true;
  }

  void _startMonitorLoop() {
    _monitorTimer?.cancel();
    _monitorTimer = Timer.periodic(
      const Duration(milliseconds: _kMonitorTickMs),
      (_) => _onMonitorTick(),
    );
  }

  void _onMonitorTick() {
    if (_isDisposed || !_isActive) return;
    if (_isPausedForCoStar || _externalCoStarSpeaking || _isScriptCompleted) {
      if (_isSilenceWarningActive) {
        _isSilenceWarningActive = false;
        _safeNotifyListeners();
      }
      return;
    }

    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final bool hasFreshPcmFrame =
        _lastPcmFrameEpochMs > 0 && (nowMs - _lastPcmFrameEpochMs) <= 750;
    final double? providerDb = _liveMicDbProvider?.call();
    double effectiveDb = -68.0;
    if (hasFreshPcmFrame) {
      effectiveDb = _lastPcmLiveDbfs;
      if (providerDb != null && providerDb.isFinite) {
        effectiveDb = math.max(effectiveDb, providerDb);
      }
    } else if (providerDb != null && providerDb.isFinite) {
      effectiveDb = _hasSttSoundLevel
          ? math.max(providerDb, _lastSttSoundLevelDb)
          : providerDb;
    } else if (_hasSttSoundLevel) {
      effectiveDb = _lastSttSoundLevelDb;
    }

    // Android Single-Owner PCM16 VAD + Speaking-Cadence Pacing Mode:
    // AudioRecorder owns the mic cleanly (zero SpeechRecognizer collision).
    // Advances teleprompter words proportionally to vocal energy while
    // `dbFs > max(ambientFloorDb + 5.5, -44.0)` and freezes with a clear
    // silence warning after >1.8s of genuine silence.
    if (_singleOwnerPcmVadMode) {
      final double gateDb = _singleOwnerVadGateDb;
      final bool hasMouthMotion =
          _liveMouthAperture >= 0.14 || (_mouthMotionProvider?.call() ?? false);
      final bool isActivelySpeaking = effectiveDb > gateDb ||
          (hasMouthMotion && effectiveDb > (gateDb - 2.5));

      if (isActivelySpeaking) {
        _pcmVoiceActivityDetected = true;
        _currentSilenceRunMs = 0;
        if (_isSilenceWarningActive) {
          _isSilenceWarningActive = false;
          _safeNotifyListeners();
        }
        final double energyOverGate =
            (effectiveDb - gateDb).clamp(0.0, 26.0).toDouble();
        final double energyPaceMultiplier =
            (0.92 + ((energyOverGate / 26.0) * 0.28)).clamp(0.88, 1.25).toDouble();
        _pcmWordProgressMs += _kMonitorTickMs * energyPaceMultiplier;
        final double wordIntervalMs =
            _calibratedAutoPaceWordIntervalMs.toDouble();
        while (_pcmWordProgressMs >= wordIntervalMs && !_isScriptCompleted) {
          _pcmWordProgressMs -= wordIntervalMs;
          _advanceOneTokenForVoiceActiveFallback();
        }
      } else {
        _pcmWordProgressMs = math.max(0.0, _pcmWordProgressMs - 25.0);
        _accumulateSilenceTick();
      }
      return;
    }

    // Legacy Android CameraController exclusive hardware mic lock detection
    // (only applicable when video recording itself holds audio lock).
    _liveListenElapsedMs += _kMonitorTickMs;
    final bool isAndroidPlatform =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (!_androidMicLockAutoPace &&
        isAndroidPlatform &&
        _isRecordingVideoWithAudio &&
        _liveListenElapsedMs >= _kAndroidMicLockDetectMs &&
        !_receivedAnySttResult &&
        !_hasSttSoundLevel) {
      _androidMicLockAutoPace = true;
      _currentSilenceRunMs = 0;
      _deadAirAccumulatedMs = 0;
      _longestSilenceMs = 0;
      _isSilenceWarningActive = false;
      _autoPaceVoiceAccumulatorMs = 0;
      _restartTimer?.cancel();
      _restartTimer = null;
      _isRestartPending = false;
      if (_isListeningSessionOpen || _speechToText.isListening) {
        _isListeningSessionOpen = false;
        try {
          unawaited(_speechToText.stop());
        } catch (_) {}
      }
      _safeNotifyListeners();
    }

    if (_androidMicLockAutoPace) {
      _currentSilenceRunMs = 0;
      _isSilenceWarningActive = false;
      _autoPaceVoiceAccumulatorMs += _kMonitorTickMs;
      if (_autoPaceVoiceAccumulatorMs >= _calibratedAutoPaceWordIntervalMs) {
        _autoPaceVoiceAccumulatorMs = 0;
        _advanceOneTokenForVoiceActiveFallback();
      }
      return;
    }

    final bool isMicAboveFloor = effectiveDb > _voiceThresholdDb;
    final bool hasMouthMotion =
        _liveMouthAperture >= 0.14 || (_mouthMotionProvider?.call() ?? false);

    // Voice-Activity Pacing Fallback when OS STT is unavailable (e.g. Safari/Firefox)
    final bool usePcmVoiceActivityPacing = !_isSpeechAvailable ||
        (hasFreshPcmFrame && !_receivedAnySttResult && _autoPaceFallbackEnabled);

    if (usePcmVoiceActivityPacing) {
      final bool isActivelyVocalizing = isMicAboveFloor &&
          (hasFreshPcmFrame ||
              hasMouthMotion ||
              effectiveDb >= (_voiceThresholdDb + 2.0));
      if (isActivelyVocalizing) {
        _currentSilenceRunMs = 0;
        if (_isSilenceWarningActive) {
          _isSilenceWarningActive = false;
          _safeNotifyListeners();
        }
        if (_autoPaceFallbackEnabled || _pcmVoiceActivityDetected) {
          _autoPaceVoiceAccumulatorMs += _kMonitorTickMs;
          if (_autoPaceVoiceAccumulatorMs >=
              _calibratedAutoPaceWordIntervalMs) {
            _autoPaceVoiceAccumulatorMs = 0;
            _advanceOneTokenForVoiceActiveFallback();
          }
        }
      } else {
        _autoPaceVoiceAccumulatorMs = 0;
        _accumulateSilenceTick();
      }
      return;
    }

    // Primary Speech-Synced Mode (Web Chrome/Edge & iOS STT):
    _accumulateSilenceTick(
      hasAcousticOrFacialActivity: isMicAboveFloor && hasMouthMotion,
    );
  }

  void _accumulateSilenceTick({bool hasAcousticOrFacialActivity = false}) {
    // Give a small grace slope when actor is visibly/audibly mid-phrase while STT
    // delivers the next partial result, but still freeze & trigger warning after 1.8s
    // if no script words match.
    final int incrementMs = hasAcousticOrFacialActivity
        ? (_kMonitorTickMs * 0.75).round()
        : _kMonitorTickMs;
    _currentSilenceRunMs += incrementMs;
    if (_currentSilenceRunMs > _longestSilenceMs) {
      _longestSilenceMs = _currentSilenceRunMs;
    }

    if (_currentSilenceRunMs >= _kSilenceFreezeThresholdMs) {
      _deadAirAccumulatedMs += _kMonitorTickMs;
      if (!_isSilenceWarningActive) {
        _isSilenceWarningActive = true;
        _safeNotifyListeners();
      }
    }
  }

  void _advanceOneTokenForVoiceActiveFallback() {
    _advanceCursorPastStageCues();
    if (_currentWordIndex >= _tokens.length) {
      _isScriptCompleted = true;
      _safeNotifyListeners();
      return;
    }
    _tokens[_currentWordIndex].state = WordState.spoken;
    _currentWordIndex += 1;
    _advanceCursorPastStageCues();
    _markActiveCursorToken();
    _safeNotifyListeners();
  }

  void _advanceCursorPastStageCues() {
    while (_currentWordIndex < _tokens.length &&
        _tokens[_currentWordIndex].isStageCue) {
      _tokens[_currentWordIndex].state = WordState.spoken;
      _currentWordIndex += 1;
    }
    if (_currentWordIndex >= _tokens.length) {
      _isScriptCompleted = true;
    }
  }

  void _markActiveCursorToken() {
    for (int i = 0; i < _tokens.length; i++) {
      if (_tokens[i].isStageCue) continue;
      if (_tokens[i].state == WordState.active && i != _currentWordIndex) {
        _tokens[i].state = WordState.upcoming;
      }
    }
    if (_currentWordIndex < _tokens.length &&
        !_tokens[_currentWordIndex].isStageCue) {
      _tokens[_currentWordIndex].state = WordState.active;
      _isScriptCompleted = false;
    } else if (_totalSpeakableWords > 0 && _currentWordIndex >= _tokens.length) {
      _isScriptCompleted = true;
    }
  }

  void _commitCurrentSessionTranscript() {
    final trimmed = _currentSessionTranscript.trim();
    if (trimmed.isNotEmpty) {
      _committedTranscriptChunks.add(trimmed);
    }
    _currentSessionTranscript = '';
    _processedSessionWordCount = 0;
  }

  static List<TeleprompterToken> _tokenizeScript(String rawScript) {
    final result = <TeleprompterToken>[];
    final cleaned = rawScript.trim();
    if (cleaned.isEmpty) return result;

    // Preserve bracketed `[STAGE CUES]` as italic cyan tokens bypassed by STT.
    final regex = RegExp(r'\[[^\]]+\]|[^\s]+');
    int idx = 0;
    for (final match in regex.allMatches(cleaned)) {
      final segment = match.group(0)?.trim() ?? '';
      if (segment.isEmpty) continue;
      final bool isCue = segment.startsWith('[') && segment.endsWith(']');
      final String norm = isCue ? '' : _normalizeWord(segment);
      // Treat standalone punctuation tokens (e.g., "—", "...") as non-blocking cues
      // so actors are never stuck trying to pronounce a dash.
      final bool treatAsBypass = isCue || norm.isEmpty;
      result.add(
        TeleprompterToken(
          index: idx++,
          displayText: segment,
          normalizedText: norm,
          isStageCue: treatAsBypass,
          state: WordState.upcoming,
        ),
      );
    }
    return result;
  }

  static String _normalizeWord(String raw) {
    final lower = raw
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll("'", '')
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    return lower.trim();
  }

  static bool _wordsFuzzyMatch(String targetNorm, String spokenNorm) {
    if (targetNorm.isEmpty || spokenNorm.isEmpty) return false;
    if (targetNorm == spokenNorm) return true;

    final String targetRoot =
        _kContractionEquivalents[targetNorm] ?? targetNorm;
    final String spokenRoot =
        _kContractionEquivalents[spokenNorm] ?? spokenNorm;
    if (targetRoot == spokenRoot) return true;

    // Allow Levenshtein edit distance <= 1 for words >= 4 characters.
    if (targetNorm.length >= 4 && spokenNorm.length >= 4) {
      if ((targetNorm.length - spokenNorm.length).abs() <= 1 &&
          _levenshteinDistance(targetNorm, spokenNorm) <= 1) {
        return true;
      }
    }
    return false;
  }

  static int _levenshteinDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final List<int> prev = List<int>.generate(b.length + 1, (i) => i);
    final List<int> curr = List<int>.filled(b.length + 1, 0);

    for (int i = 1; i <= a.length; i++) {
      curr[0] = i;
      final int codeA = a.codeUnitAt(i - 1);
      for (int j = 1; j <= b.length; j++) {
        final int cost = codeA == b.codeUnitAt(j - 1) ? 0 : 1;
        final int deletion = prev[j] + 1;
        final int insertion = curr[j - 1] + 1;
        final int substitution = prev[j - 1] + cost;
        curr[j] = math.min(math.min(deletion, insertion), substitution);
      }
      for (int j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _monitorTimer?.cancel();
    _restartTimer?.cancel();
    try {
      if (_speechToText.isListening) {
        unawaited(_speechToText.cancel());
      }
    } catch (_) {}
    super.dispose();
  }
}
