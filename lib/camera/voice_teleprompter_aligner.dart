import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../audio/voice_baseline.dart';

/// Visual & tracking state of each token in the Zero-Lag Hybrid Teleprompter.
enum WordState {
  spoken,
  active,
  upcoming,
  skipped,
}

/// Calm theatrical pause coaching band (active ONLY during the player's turn;
/// never active while a Co-Star or Director Intercom clip is speaking).
enum TeleprompterPauseBand {
  none,
  /// `0.4s – 1.8s`: intentional theatrical beat — calm pulsing 24K Gold `⏸ BEAT…`
  theatricalBeat,
  /// `1.8s – 3.0s`: soft neutral halo on next word, zero warning color
  neutralHold,
  /// `> 3.0s`: amber `SPEAK LINE TO ADVANCE` pill + excess stall counted as dead air
  stallWarning,
}

/// Individual token rendered by the Zero-Lag Hybrid Teleprompter.
class TeleprompterToken {
  final int index;
  final String displayText;
  final String normalizedText;
  final bool isStageCue;
  final int syllableCount;
  final double punctuationBeatWeight;
  final double wordWeightMs;
  WordState state;

  TeleprompterToken({
    required this.index,
    required this.displayText,
    required this.normalizedText,
    required this.isStageCue,
    required this.state,
    this.syllableCount = 1,
    this.punctuationBeatWeight = 0.0,
    this.wordWeightMs = 360.0,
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
  final int theatricalPauseCount;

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
    this.theatricalPauseCount = 0,
  });

  String get formattedReceiptChip => androidMicLockBypassed
      ? 'HYBRID VAD TELEPROMPTER · VOCALS SCORED FROM LIVE PCM'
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
      'theatricalPauseCount': theatricalPauseCount,
    };
  }
}

/// Zero-Lag Hybrid Acoustic-VAD + Syllable-Weighted Teleprompter Controller.
///
/// Architecture:
/// 1. **Pre-Calculated Syllable + Punctuation Weight Map**: Every speakable
///    token (excluding bypassed bracketed `[STAGE CUES]`) receives a weight
///    derived from syllable count + punctuation pauses (`.` `!` `?` `—` `,` `;`),
///    scaled cleanly to 85% of the active take duration (`25.5s` for a `30s`
///    take).
/// 2. **Primary Acoustic-VAD Engine (~30Hz smooth tick)**: Consumes live PCM16 /
///    microphone RMS against the calibrated adaptive voice floor
///    `effectiveVoiceFloor = (calibratedNoiseFloorDbfs + 5.5).clamp(-54.0, -36.0)`.
///    - Speaking (`dBFS > effectiveVoiceFloor`): glides smoothly through each
///      word's pre-calculated duration.
///    - Dramatic pause (`dBFS <= effectiveVoiceFloor`): holds naturally for up
///      to `1.8s`, then gently auto-glides forward (`0.78x` cruise) so Word #1
///      or quiet takes NEVER freeze or stall.
/// 3. **Optional Forward-Only SpeechRecognizer Anchor**: When OS speech
///    recognition is active (Web/iOS), word matches ONLY nudge the cursor
///    forward strictly within `+1..+4` speakable words ahead — never jumping
///    backward, never stalling on missing STT callbacks, and never blanking out
///    the active highlight.
/// 4. **Curveball & Director Intercom Cursor Lock**: Persists `activeWordIndex`,
///    `pausedWordIndex`, `scrollOffset`, and `teleprompterElapsedMs` inside this
///    controller so mid-take UI rebuilds or Intercom clips pause and resume at
///    the EXACT word without resetting to Word #1.
class VoiceTeleprompterAligner extends ChangeNotifier {
  static const int _kLookaheadMaxForwardWords = 4;
  static const int _kTheatricalBeatMinMs = 400;
  static const int _kSilenceGlideThresholdMs = 1800;
  static const int _kStallWarningThresholdMs = 3000;
  static const int _kMonitorTickMs = 33;
  static const double _kSilenceAutoGlideFactor = 0.78;
  static const double _kTargetTakeSpanFraction = 0.85;
  static const int _kDefaultTakeDurationMs = 30000;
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
  String _preparedScriptSignature = '';
  int _takeDurationMs = _kDefaultTakeDurationMs;
  int _currentWordIndex = 0;
  int? _pausedWordIndex;
  double _scrollOffset = 0.0;
  int _teleprompterElapsedMs = 0;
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

  // Calibrated forensic vocal baseline pacing
  double _baselineSpeechRateSyllablesPerSec = 3.5; // ~145 WPM default
  double _calibratedNoiseFloorDb = -52.0;
  double _lastPcmLiveDbfs = -72.0;
  double _liveMouthAperture = 0.0;
  int _lastPcmFrameEpochMs = 0;
  bool _pcmVoiceActivityDetected = false;
  bool _singleOwnerPcmVadMode = false;
  bool _externalCoStarSpeaking = false;
  double _activeWordElapsedMs = 0.0;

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
  bool _isAutoGliding = false;
  TeleprompterPauseBand _pauseBand = TeleprompterPauseBand.none;
  int _theatricalPauseCount = 0;
  bool _countedCurrentTheatricalPause = false;

  // Progressive transcript tracking across STT restarts
  final List<String> _committedTranscriptChunks = <String>[];
  String _currentSessionTranscript = '';
  int _processedSessionWordCount = 0;

  Timer? _monitorTimer;
  Timer? _restartTimer;

  List<TeleprompterToken> get tokens =>
      List<TeleprompterToken>.unmodifiable(_tokens);
  int get currentWordIndex => _currentWordIndex;
  int get activeWordIndex => _currentWordIndex;
  int? get pausedWordIndex => _pausedWordIndex;
  double get scrollOffset => _scrollOffset;
  int get teleprompterElapsedMs => _teleprompterElapsedMs;
  int get totalSpeakableWords => _totalSpeakableWords;
  bool get isScriptCompleted => _isScriptCompleted;
  bool get isActive => _isActive;
  bool get isAutoGliding => _isAutoGliding;
  bool get isPausedForCoStar => _isPausedForCoStar || _externalCoStarSpeaking;
  bool get isSingleOwnerPcmVadMode => _singleOwnerPcmVadMode;
  bool get isAndroidMicLockAutoPace => _androidMicLockAutoPace;
  bool get isSilenceWarningActive =>
      _isSilenceWarningActive &&
      !_isPausedForCoStar &&
      !_externalCoStarSpeaking &&
      !_androidMicLockAutoPace;
  TeleprompterPauseBand get pauseBand {
    if (!_isActive ||
        _isPausedForCoStar ||
        _externalCoStarSpeaking ||
        _androidMicLockAutoPace ||
        _isScriptCompleted) {
      return TeleprompterPauseBand.none;
    }
    return _pauseBand;
  }

  int get theatricalPauseCount => _theatricalPauseCount;

  /// Fraction (`0.0..1.0`) of speakable words already spoken or skip-graced.
  /// Used by Wrap-When-Done to illuminate `"I'M DONE — CUT!"` cleanly at >= 80%.
  double get scriptProgressFraction {
    if (_totalSpeakableWords <= 0) return 0.0;
    return ((spokenWordCount + skippedWordCount) / _totalSpeakableWords)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  /// Finds the nearest sentence-ending speakable token index around `45%–55%`
  /// of the player's script so Improv Curveball foreshadows & triggers cleanly
  /// at a natural sentence boundary instead of cutting an actor off mid-word.
  int? get midpointSentenceBoundaryTokenIndex {
    if (_totalSpeakableWords < 8) return null;
    final List<int> speakableIndices = <int>[];
    for (int i = 0; i < _tokens.length; i++) {
      if (!_tokens[i].isStageCue) {
        speakableIndices.add(i);
      }
    }
    if (speakableIndices.length < 8) return null;
    final int minPos = (speakableIndices.length * 0.45).floor();
    final int maxPos = (speakableIndices.length * 0.55).ceil();
    final int idealPos = (speakableIndices.length * 0.50).round();

    bool isSentenceEnd(int tokenIdx) {
      final text = _tokens[tokenIdx].displayText.trim();
      if (text.isEmpty) return false;
      final last = text.substring(text.length - 1);
      return last == '.' ||
          last == '!' ||
          last == '?' ||
          last == '—' ||
          last == '…' ||
          text.endsWith('."') ||
          text.endsWith('!"') ||
          text.endsWith('?"');
    }

    int? bestInBand;
    int bestBandDist = 999999;
    for (int pos = minPos.clamp(0, speakableIndices.length - 1).toInt();
        pos <= maxPos.clamp(0, speakableIndices.length - 1).toInt();
        pos++) {
      final idx = speakableIndices[pos];
      if (isSentenceEnd(idx)) {
        final dist = (pos - idealPos).abs();
        if (dist < bestBandDist) {
          bestBandDist = dist;
          bestInBand = idx;
        }
      }
    }
    if (bestInBand != null) return bestInBand;

    // Fallback: closest sentence boundary anywhere within 35%..68%
    int? nearestAny;
    int bestAnyDist = 999999;
    final int wideMin = (speakableIndices.length * 0.35).floor();
    final int wideMax = (speakableIndices.length * 0.68).ceil();
    for (int pos = wideMin.clamp(0, speakableIndices.length - 1).toInt();
        pos <= wideMax.clamp(0, speakableIndices.length - 1).toInt();
        pos++) {
      final idx = speakableIndices[pos];
      if (isSentenceEnd(idx)) {
        final dist = (pos - idealPos).abs();
        if (dist < bestAnyDist) {
          bestAnyDist = dist;
          nearestAny = idx;
        }
      }
    }
    return nearestAny ?? speakableIndices[idealPos.clamp(0, speakableIndices.length - 1).toInt()];
  }

  /// Test helper advancing silence duration deterministically for unit tests.
  @visibleForTesting
  void debugSimulateSilenceTickMs(int deltaMs, {bool isCoStarSpeaking = false}) {
    _isActive = true;
    _externalCoStarSpeaking = isCoStarSpeaking;
    if (isCoStarSpeaking) {
      _pauseBand = TeleprompterPauseBand.none;
      _isSilenceWarningActive = false;
      return;
    }
    _accumulateSilenceTick(overrideDeltaMs: deltaMs);
  }

  bool get isSpeechAvailable =>
      (_singleOwnerPcmVadMode || _isSpeechAvailable) &&
      !_androidMicLockAutoPace;
  bool get autoPaceFallbackEnabled => _autoPaceFallbackEnabled;
  double get deadAirSeconds =>
      _androidMicLockAutoPace ? 0.0 : (_deadAirAccumulatedMs / 1000.0);
  int get longestSilenceMs => _androidMicLockAutoPace ? 0 : _longestSilenceMs;

  /// Fractional progress (`0.0..1.0`) through the currently highlighted word.
  double get activeWordProgress {
    if (_tokens.isEmpty ||
        _currentWordIndex < 0 ||
        _currentWordIndex >= _tokens.length) {
      return 0.0;
    }
    final double weight = _tokens[_currentWordIndex].wordWeightMs;
    if (weight <= 1.0) return 0.0;
    return (_activeWordElapsedMs / weight).clamp(0.0, 1.0).toDouble();
  }

  /// Adaptive voice activity floor derived from the actor's calibrated ambient
  /// room floor (`(calibratedNoiseFloorDbfs + 5.5).clamp(-54.0, -36.0)`).
  double get effectiveVoiceFloorDb {
    final double floor =
        _voiceBaseline?.ambientFloorDb ?? _calibratedNoiseFloorDb;
    return (floor + 5.5).clamp(-54.0, -36.0).toDouble();
  }

  /// Persists scroll offset directly inside this controller so Curveball or
  /// Director Intercom rebuilds never lose the actor's reading line.
  void updateScrollOffset(double offset) {
    if (!offset.isFinite) return;
    _scrollOffset = math.max(0.0, offset);
  }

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

  double get _voiceThresholdDb => effectiveVoiceFloorDb;

  double get _singleOwnerVadGateDb => effectiveVoiceFloorDb;

  double _currentTokenDurationMs() {
    if (_tokens.isEmpty ||
        _currentWordIndex < 0 ||
        _currentWordIndex >= _tokens.length) {
      return 360.0;
    }
    return _tokens[_currentWordIndex].wordWeightMs.clamp(150.0, 1400.0).toDouble();
  }

  /// Tokenizes a script into speakable words (with pre-calculated syllable +
  /// punctuation weights scaled to 85% of [takeDurationMs]) and auto-bypassed
  /// bracketed `[STAGE CUES]`.
  ///
  /// When [preserveActiveTakeProgress] is true and the script is unchanged while
  /// a take is actively running, preserves the current cursor & scroll offset.
  void prepareScript(
    String rawScript, {
    VoiceBaseline? voiceBaseline,
    bool autoPaceFallback = true,
    int takeDurationMs = _kDefaultTakeDurationMs,
    bool preserveActiveTakeProgress = false,
  }) {
    final String signature = rawScript.trim();
    if (voiceBaseline != null) {
      _voiceBaseline = voiceBaseline;
      _calibratedNoiseFloorDb = voiceBaseline.ambientFloorDb;
    } else if (_voiceBaseline == null) {
      _voiceBaseline = null;
    }
    _autoPaceFallbackEnabled = autoPaceFallback;

    if (preserveActiveTakeProgress &&
        _isActive &&
        _tokens.isNotEmpty &&
        signature == _preparedScriptSignature) {
      _safeNotifyListeners();
      return;
    }

    _preparedScriptSignature = signature;
    _takeDurationMs = takeDurationMs.clamp(8000, 120000).toInt();
    _tokens = _tokenizeScript(
      rawScript,
      takeDurationMs: _takeDurationMs,
      speechRateSyllablesPerSec: _baselineSpeechRateSyllablesPerSec,
    );
    _totalSpeakableWords = _tokens.where((t) => !t.isStageCue).length;
    _currentWordIndex = 0;
    _pausedWordIndex = null;
    _scrollOffset = 0.0;
    _teleprompterElapsedMs = 0;
    _isScriptCompleted = _totalSpeakableWords == 0;
    _currentSilenceRunMs = 0;
    _deadAirAccumulatedMs = 0;
    _longestSilenceMs = 0;
    _isSilenceWarningActive = false;
    _isAutoGliding = false;
    _pauseBand = TeleprompterPauseBand.none;
    _theatricalPauseCount = 0;
    _countedCurrentTheatricalPause = false;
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
    _activeWordElapsedMs = 0.0;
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
  /// Co-Star speaking status into the teleprompter aligner.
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
      _isAutoGliding = false;
      if (_isSilenceWarningActive) {
        _isSilenceWarningActive = false;
        _safeNotifyListeners();
      }
      return;
    }
    if (!dbFs.isFinite) return;
    _lastPcmLiveDbfs = dbFs.clamp(-72.0, 0.0).toDouble();
    _lastPcmFrameEpochMs = DateTime.now().millisecondsSinceEpoch;

    if (_lastPcmLiveDbfs > effectiveVoiceFloorDb) {
      _pcmVoiceActivityDetected = true;
      _currentSilenceRunMs = 0;
      _isAutoGliding = false;
      if (_isSilenceWarningActive) {
        _isSilenceWarningActive = false;
        _safeNotifyListeners();
      }
    }
  }

  /// Manual tap-to-advance helper available anytime during an active take.
  void advanceWordManually() {
    if (_isDisposed || !_isActive || _isScriptCompleted) return;
    _activeWordElapsedMs = 0.0;
    _currentSilenceRunMs = 0;
    _isAutoGliding = false;
    _advanceOneTokenForVoiceActiveFallback();
  }

  /// Starts live hybrid teleprompter sync + silence monitoring.
  ///
  /// Runs the high-frequency Acoustic-VAD + Syllable-Weighted engine on ALL
  /// platforms (Android single-owner PCM, iOS, and Web) so Word #1 NEVER
  /// stalls waiting for OS `SpeechRecognizer` callbacks. On non-single-owner
  /// platforms where `speech_to_text` is available, `SpeechRecognizer` runs as
  /// an optional forward-only `+1..+4` word lookahead anchor.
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
    if (startPausedForCoStar) {
      _pausedWordIndex = _currentWordIndex;
    } else {
      _pausedWordIndex = null;
    }
    _isRecordingVideoWithAudio = isRecordingVideoWithAudio;
    _singleOwnerPcmVadMode = useSingleOwnerPcmVadMode;
    _liveListenElapsedMs = 0;
    _receivedAnySttResult = false;
    _hasSttSoundLevel = false;
    _androidMicLockAutoPace = false;
    _currentSilenceRunMs = 0;
    _isSilenceWarningActive = false;
    _isAutoGliding = false;
    _activeWordElapsedMs = 0.0;
    _advanceCursorPastStageCues();
    _markActiveCursorToken();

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

    // Start primary Acoustic-VAD ticker immediately before async STT init so
    // Word #1 glides with zero delay.
    _startMonitorLoop();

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

    if (!_isPausedForCoStar && _isSpeechAvailable) {
      unawaited(_openSpeechListenSession());
    }
    _safeNotifyListeners();
  }

  /// Curveball & Director Intercom Cursor Lock:
  /// Immediately freezes progression at the EXACT current word without
  /// resetting `_currentWordIndex`, highlight state, or `_scrollOffset`.
  Future<void> pauseForCurveballOrIntercom() => pauseForCoStarAudio();

  /// Half-Duplex Echo Guard: immediately pauses STT/VAD and locks the exact
  /// active word index while a Co-Star or Director Intercom `.mp3` plays.
  Future<void> pauseForCoStarAudio() async {
    if (_isDisposed) return;
    _pausedWordIndex ??= _currentWordIndex;
    _isPausedForCoStar = true;
    _externalCoStarSpeaking = true;
    _isSilenceWarningActive = false;
    _isAutoGliding = false;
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
    // Keep current token visually highlighted while paused.
    _markActiveCursorToken();
    _safeNotifyListeners();
  }

  /// Resumes cleanly from the EXACT locked `_pausedWordIndex` after Curveball
  /// or Director Intercom finishes (never resetting back to Word #1).
  Future<void> resumeFromExactWordIndex() => resumeAfterCoStarAudio();

  /// Resumes live hybrid recognition cleanly from the exact paused word index
  /// after the 180ms echo-tail buffer.
  Future<void> resumeAfterCoStarAudio() async {
    if (_isDisposed || !_isActive) return;
    if (_pausedWordIndex != null && _tokens.isNotEmpty) {
      _currentWordIndex =
          _pausedWordIndex!.clamp(0, _tokens.length).toInt();
      _advanceCursorPastStageCues();
      _markActiveCursorToken();
    }
    _pausedWordIndex = null;
    _isPausedForCoStar = false;
    _externalCoStarSpeaking = false;
    _currentSilenceRunMs = 0;
    _isSilenceWarningActive = false;
    _isAutoGliding = false;
    // Preserve partial progress gently capped so cursor never double-jumps.
    _activeWordElapsedMs = _activeWordElapsedMs.clamp(0.0, 120.0).toDouble();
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
    _pausedWordIndex = null;
    _isSilenceWarningActive = false;
    _isAutoGliding = false;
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
        _singleOwnerPcmVadMode || _isSpeechAvailable || _pcmVoiceActivityDetected;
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
          (!_isSpeechAvailable && _autoPaceFallbackEnabled),
      androidMicLockBypassed: _androidMicLockAutoPace,
      theatricalPauseCount: _theatricalPauseCount,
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
        onSoundLevelChange: _handleSoundLevelChange,
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 35),
          pauseFor: const Duration(seconds: 6),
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
      _isAutoGliding = false;
      _pauseBand = TeleprompterPauseBand.none;
      _countedCurrentTheatricalPause = false;
      _activeWordElapsedMs = 0.0;
      _safeNotifyListeners();
    }
  }

  /// Forward-only SpeechRecognizer lookahead anchor:
  /// Matches strictly against the current word or `+1..+4` speakable words
  /// ahead (`_kLookaheadMaxForwardWords = 4`). NEVER jumps backward and NEVER
  /// clears the active highlight.
  bool _matchSpokenWordAgainstWindow(String spokenNormalized) {
    if (_isScriptCompleted || spokenNormalized.isEmpty) return false;
    _advanceCursorPastStageCues();
    if (_currentWordIndex >= _tokens.length) {
      _isScriptCompleted = true;
      return false;
    }

    // Collect active speakable word + up to 4 forward speakable tokens (+1..+4).
    final candidateIndices = <int>[];
    for (int i = _currentWordIndex;
        i < _tokens.length &&
            candidateIndices.length <= _kLookaheadMaxForwardWords;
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
      // Forward-only guarantee: never match behind _currentWordIndex.
      if (idx < _currentWordIndex) continue;
      if (_wordsFuzzyMatch(_tokens[idx].normalizedText, spokenNormalized)) {
        matchedTokenIdx = idx;
        break;
      }
    }
    if (matchedTokenIdx == null) return false;

    // Mark jumped-over speakable tokens as spoken/skipped cleanly without blanking.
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
      if (_isSilenceWarningActive || _pauseBand != TeleprompterPauseBand.none) {
        _isSilenceWarningActive = false;
        _pauseBand = TeleprompterPauseBand.none;
        _currentSilenceRunMs = 0;
        _countedCurrentTheatricalPause = false;
        _safeNotifyListeners();
      }
      return;
    }

    _teleprompterElapsedMs += _kMonitorTickMs;
    _liveListenElapsedMs += _kMonitorTickMs;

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

    // Legacy Android CameraController exclusive hardware mic lock detection
    // (when video recording itself holds audio lock).
    final bool isAndroidPlatform =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (!_singleOwnerPcmVadMode &&
        !_androidMicLockAutoPace &&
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

    final double gateDb = _singleOwnerPcmVadMode
        ? _singleOwnerVadGateDb
        : _voiceThresholdDb;
    final bool hasMouthMotion =
        _liveMouthAperture >= 0.12 || (_mouthMotionProvider?.call() ?? false);
    final bool isActivelySpeaking = effectiveDb > gateDb ||
        (hasMouthMotion && effectiveDb > (gateDb - 2.5));

    // When legacy Android mic lock bypass is active, glide smoothly on the
    // syllable-weighted clock with zero silence warnings.
    if (_androidMicLockAutoPace) {
      _currentSilenceRunMs = 0;
      _isSilenceWarningActive = false;
      _pauseBand = TeleprompterPauseBand.none;
      _countedCurrentTheatricalPause = false;
      _isAutoGliding = true;
      _advanceSyllableClock(deltaMs: _kMonitorTickMs.toDouble());
      return;
    }

    if (isActivelySpeaking) {
      _pcmVoiceActivityDetected = true;
      _currentSilenceRunMs = 0;
      _isAutoGliding = false;
      final bool bandChanged =
          _isSilenceWarningActive || _pauseBand != TeleprompterPauseBand.none;
      _isSilenceWarningActive = false;
      _pauseBand = TeleprompterPauseBand.none;
      _countedCurrentTheatricalPause = false;
      if (bandChanged) {
        _safeNotifyListeners();
      }
      // Subtle responsive energy scaling around the syllable-weighted clock.
      final double snrOverGate =
          (effectiveDb - gateDb).clamp(0.0, 26.0).toDouble();
      final double energyMultiplier =
          (0.95 + ((snrOverGate / 26.0) * 0.23)).clamp(0.92, 1.18).toDouble();
      _advanceSyllableClock(deltaMs: _kMonitorTickMs * energyMultiplier);
      return;
    }

    // Calm 3-band theatrical pause & dead-air coaching (ONLY on player's turn):
    // - 0.4s – 1.8s: calm 24K Gold `⏸ BEAT…` validating dramatic pauses.
    // - 1.8s – 3.0s: soft neutral hold halo on next word (zero warning color).
    // - > 3.0s: amber `SPEAK LINE TO ADVANCE` pill + excess stall into deadAirSeconds
    //   (plus optional gentle auto-glide if fallback is enabled so quiet rooms never stall).
    _accumulateSilenceTick(hasAcousticOrFacialActivity: hasMouthMotion);
    if (_currentSilenceRunMs > _kStallWarningThresholdMs &&
        _autoPaceFallbackEnabled) {
      _isAutoGliding = true;
      _advanceSyllableClock(
        deltaMs: _kMonitorTickMs * _kSilenceAutoGlideFactor,
      );
    }
  }

  void _advanceSyllableClock({required double deltaMs}) {
    if (_isScriptCompleted || _tokens.isEmpty) return;
    _activeWordElapsedMs += deltaMs;
    bool moved = false;
    while (!_isScriptCompleted) {
      final double currentWeight = _currentTokenDurationMs();
      if (_activeWordElapsedMs < currentWeight) break;
      _activeWordElapsedMs -= currentWeight;
      _advanceOneTokenForVoiceActiveFallback(notify: false);
      moved = true;
    }
    if (moved) {
      _safeNotifyListeners();
    }
  }

  void _accumulateSilenceTick({
    bool hasAcousticOrFacialActivity = false,
    int? overrideDeltaMs,
  }) {
    final int baseDelta = overrideDeltaMs ?? _kMonitorTickMs;
    final int incrementMs = hasAcousticOrFacialActivity
        ? (baseDelta * 0.75).round()
        : baseDelta;
    final int prevRunMs = _currentSilenceRunMs;
    _currentSilenceRunMs += incrementMs;
    if (_currentSilenceRunMs > _longestSilenceMs) {
      _longestSilenceMs = _currentSilenceRunMs;
    }

    final TeleprompterPauseBand previousBand = _pauseBand;
    if (_currentSilenceRunMs > _kStallWarningThresholdMs) {
      _pauseBand = TeleprompterPauseBand.stallWarning;
      final int excessMs = prevRunMs >= _kStallWarningThresholdMs
          ? incrementMs
          : (_currentSilenceRunMs - _kStallWarningThresholdMs);
      if (excessMs > 0) {
        _deadAirAccumulatedMs += excessMs;
      }
      _isSilenceWarningActive = true;
    } else if (_currentSilenceRunMs >= _kSilenceGlideThresholdMs) {
      _pauseBand = TeleprompterPauseBand.neutralHold;
      _isSilenceWarningActive = false;
    } else if (_currentSilenceRunMs >= _kTheatricalBeatMinMs) {
      _pauseBand = TeleprompterPauseBand.theatricalBeat;
      _isSilenceWarningActive = false;
      if (!_countedCurrentTheatricalPause) {
        _countedCurrentTheatricalPause = true;
        _theatricalPauseCount += 1;
      }
    } else {
      _pauseBand = TeleprompterPauseBand.none;
      _isSilenceWarningActive = false;
    }

    if (_pauseBand != previousBand) {
      _safeNotifyListeners();
    }
  }

  void _advanceOneTokenForVoiceActiveFallback({bool notify = true}) {
    _advanceCursorPastStageCues();
    if (_currentWordIndex >= _tokens.length) {
      _isScriptCompleted = true;
      if (notify) _safeNotifyListeners();
      return;
    }
    _tokens[_currentWordIndex].state = WordState.spoken;
    _currentWordIndex += 1;
    _advanceCursorPastStageCues();
    _markActiveCursorToken();
    if (notify) _safeNotifyListeners();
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
        _tokens[i].state =
            i < _currentWordIndex ? WordState.spoken : WordState.upcoming;
      }
    }
    if (_currentWordIndex < _tokens.length &&
        !_tokens[_currentWordIndex].isStageCue) {
      _tokens[_currentWordIndex].state = WordState.active;
      _isScriptCompleted = false;
    } else if (_totalSpeakableWords > 0 &&
        _currentWordIndex >= _tokens.length) {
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

  /// Counts approximate English syllables in a normalized word (`>= 1`).
  static int estimateSyllables(String normalizedWord) {
    final w = normalizedWord.trim().toLowerCase();
    if (w.isEmpty) return 1;
    if (w.length <= 3) return 1;
    String stem = w;
    if (stem.endsWith('e') &&
        !stem.endsWith('le') &&
        stem.length > 3) {
      stem = stem.substring(0, stem.length - 1);
    }
    final matches = RegExp(r'[aeiouy]+').allMatches(stem).length;
    return matches.clamp(1, 7).toInt();
  }

  /// Computes dramatic punctuation beat weight for trailing punctuation.
  static double _punctuationBeatWeight(String rawSegment) {
    final s = rawSegment.trim();
    if (s.isEmpty) return 0.0;
    if (s.endsWith('...') || s.endsWith('…')) return 2.1;
    final String last = s.substring(s.length - 1);
    if (last == '.' || last == '!' || last == '?' || last == '—') {
      return 1.8;
    }
    if (last == ',' || last == ';' || last == ':') {
      return 0.9;
    }
    return 0.0;
  }

  static List<TeleprompterToken> _tokenizeScript(
    String rawScript, {
    int takeDurationMs = _kDefaultTakeDurationMs,
    double speechRateSyllablesPerSec = 3.5,
  }) {
    final cleaned = rawScript.trim();
    if (cleaned.isEmpty) return <TeleprompterToken>[];

    // Preserve bracketed `[STAGE CUES]` (e.g., `[LEAN IN · WHISPER]`,
    // `[SNAP INTO RAGE · ROAR]`, `[FREEZE · DEAD-EYED]`) as non-blocking cues
    // so they are NEVER counted as spoken words or allowed to stall the cursor.
    final regex = RegExp(r'\[[^\]]+\]|[^\s]+');
    final rawSegments = <({
      int index,
      String displayText,
      String normalizedText,
      bool isStageCue,
      int syllables,
      double punctWeight,
      double rawUnitWeight,
    })>[];

    int idx = 0;
    double totalRawWeight = 0.0;
    int speakableCount = 0;

    for (final match in regex.allMatches(cleaned)) {
      final segment = match.group(0)?.trim() ?? '';
      if (segment.isEmpty) continue;
      final bool isCue = segment.startsWith('[') && segment.endsWith(']');
      final String norm = isCue ? '' : _normalizeWord(segment);
      final bool treatAsBypass = isCue || norm.isEmpty;
      final int syllables = treatAsBypass ? 0 : estimateSyllables(norm);
      final double punct = treatAsBypass ? 0.0 : _punctuationBeatWeight(segment);
      final double unitWeight = treatAsBypass ? 0.0 : (syllables * 1.0 + 0.55 + punct);
      if (!treatAsBypass) {
        totalRawWeight += unitWeight;
        speakableCount += 1;
      }
      rawSegments.add((
        index: idx++,
        displayText: segment,
        normalizedText: norm,
        isStageCue: treatAsBypass,
        syllables: syllables,
        punctWeight: punct,
        rawUnitWeight: unitWeight,
      ));
    }

    // Scale pre-calculated syllable+punctuation weights to span 85% of the
    // active take duration (`25.5s` for a `30s` take), bounded naturally for
    // very short scripts so 6-word scenes don't drag over 4 seconds per word.
    final double maxTargetSpanMs =
        (takeDurationMs * _kTargetTakeSpanFraction).clamp(6000.0, 96000.0).toDouble();
    final double naturalSpeechSpanMs = totalRawWeight > 0
        ? (totalRawWeight * (1000.0 / speechRateSyllablesPerSec.clamp(2.2, 5.2)))
        : maxTargetSpanMs;
    final double minReasonableSpanMs =
        math.min(maxTargetSpanMs, math.max(speakableCount * 240.0, 3500.0));
    final double effectiveTargetSpanMs = speakableCount >= 24
        ? maxTargetSpanMs
        : naturalSpeechSpanMs.clamp(minReasonableSpanMs, maxTargetSpanMs).toDouble();

    final result = <TeleprompterToken>[];
    for (final seg in rawSegments) {
      final double weightedMs = seg.isStageCue || totalRawWeight <= 0.0
          ? 0.0
          : ((seg.rawUnitWeight / totalRawWeight) * effectiveTargetSpanMs)
              .clamp(165.0, 1180.0)
              .toDouble();
      result.add(
        TeleprompterToken(
          index: seg.index,
          displayText: seg.displayText,
          normalizedText: seg.normalizedText,
          isStageCue: seg.isStageCue,
          state: WordState.upcoming,
          syllableCount: seg.syllables,
          punctuationBeatWeight: seg.punctWeight,
          wordWeightMs: weightedMs,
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
