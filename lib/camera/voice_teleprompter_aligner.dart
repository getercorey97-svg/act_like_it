import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../audio/voice_baseline.dart';

/// Per-user adaptive voice-teleprompter calibration profile persisted per
/// `profileId` in `SharedPreferences` (`adaptive_teleprompter_v1_<profileId>`)
/// and optionally synced fail-safely to Supabase `profiles`.
class AdaptiveTeleprompterProfile {
  final String profileId;
  final double personalSyllablesPerSec;
  final double paceTrimMultiplier;
  final double personalVoiceOffsetDb;
  final int calibratedSamplesCount;
  final double lastKnownRoomFloorDb;

  const AdaptiveTeleprompterProfile({
    this.profileId = 'local-s26-actor',
    this.personalSyllablesPerSec = 3.2,
    this.paceTrimMultiplier = 1.0,
    this.personalVoiceOffsetDb = 7.5,
    this.calibratedSamplesCount = 0,
    this.lastKnownRoomFloorDb = -52.0,
  });

  double get effectiveSyllablesPerSec =>
      (personalSyllablesPerSec * paceTrimMultiplier).clamp(1.35, 7.4).toDouble();

  /// Approximate spoken words-per-minute derived from syllables/sec (~1.42 syl/word).
  int get estimatedWpm =>
      ((effectiveSyllablesPerSec / 1.42) * 60.0).round().clamp(70, 260).toInt();

  /// Compatibility alias for [lastKnownRoomFloorDb] used across Soundstage HUD widgets.
  double get lastAmbientRoomFloorDb => lastKnownRoomFloorDb;

  /// Dynamic session speech activation threshold locked above ambient room floor.
  double computeActiveSpeechThresholdDb(double currentSessionFloorDb) {
    final double floor = currentSessionFloorDb.isFinite
        ? currentSessionFloorDb.clamp(-66.0, -30.0).toDouble()
        : lastKnownRoomFloorDb;
    return (floor + personalVoiceOffsetDb).clamp(-50.0, -22.0).toDouble();
  }

  AdaptiveTeleprompterProfile copyWith({
    String? profileId,
    double? personalSyllablesPerSec,
    double? paceTrimMultiplier,
    double? personalVoiceOffsetDb,
    int? calibratedSamplesCount,
    double? lastKnownRoomFloorDb,
  }) {
    return AdaptiveTeleprompterProfile(
      profileId: profileId ?? this.profileId,
      personalSyllablesPerSec:
          (personalSyllablesPerSec ?? this.personalSyllablesPerSec)
              .clamp(1.8, 5.5)
              .toDouble(),
      paceTrimMultiplier: (paceTrimMultiplier ?? this.paceTrimMultiplier)
          .clamp(0.75, 1.35)
          .toDouble(),
      personalVoiceOffsetDb:
          (personalVoiceOffsetDb ?? this.personalVoiceOffsetDb)
              .clamp(4.5, 14.0)
              .toDouble(),
      calibratedSamplesCount:
          calibratedSamplesCount ?? this.calibratedSamplesCount,
      lastKnownRoomFloorDb: (lastKnownRoomFloorDb ?? this.lastKnownRoomFloorDb)
          .clamp(-66.0, -30.0)
          .toDouble(),
    );
  }

  /// Continuous self-learning EMA update after every Practice Run & Live Take.
  /// Only adapts when `activeVoicedSeconds >= 3.0` and `spokenWordCount >= 6`.
  AdaptiveTeleprompterProfile applyObservedTakeEma({
    required double activeVoicedSeconds,
    required int spokenWordCount,
    double? observedSyllables,
    double? observedRoomFloorDb,
  }) {
    AdaptiveTeleprompterProfile updated = this;
    if (observedRoomFloorDb != null && observedRoomFloorDb.isFinite) {
      updated = updated.copyWith(lastKnownRoomFloorDb: observedRoomFloorDb);
    }
    if (activeVoicedSeconds < 3.0 || spokenWordCount < 6) {
      return updated;
    }
    final double totalSyllables = (observedSyllables != null &&
            observedSyllables.isFinite &&
            observedSyllables > 0)
        ? observedSyllables
        : (spokenWordCount * 1.42);
    final double observedSps =
        (totalSyllables / activeVoicedSeconds).clamp(1.8, 5.5).toDouble();
    final double emaSps =
        ((updated.personalSyllablesPerSec * 0.70) + (observedSps * 0.30))
            .clamp(1.8, 5.5)
            .toDouble();
    return updated.copyWith(
      personalSyllablesPerSec: emaSps,
      calibratedSamplesCount: updated.calibratedSamplesCount + 1,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'profileId': profileId,
        'personalSyllablesPerSec':
            double.parse(personalSyllablesPerSec.toStringAsFixed(3)),
        'paceTrimMultiplier':
            double.parse(paceTrimMultiplier.toStringAsFixed(2)),
        'personalVoiceOffsetDb':
            double.parse(personalVoiceOffsetDb.toStringAsFixed(2)),
        'calibratedSamplesCount': calibratedSamplesCount,
        'lastKnownRoomFloorDb':
            double.parse(lastKnownRoomFloorDb.toStringAsFixed(1)),
      };

  factory AdaptiveTeleprompterProfile.fromJson(
    Map<String, dynamic> json, {
    String fallbackProfileId = 'local-s26-actor',
  }) {
    final String pid = (json['profileId'] as String?)?.trim().isNotEmpty == true
        ? (json['profileId'] as String).trim()
        : fallbackProfileId;
    return AdaptiveTeleprompterProfile(
      profileId: pid,
      personalSyllablesPerSec:
          ((json['personalSyllablesPerSec'] as num?)?.toDouble() ?? 3.2)
              .clamp(1.8, 5.5)
              .toDouble(),
      paceTrimMultiplier:
          ((json['paceTrimMultiplier'] as num?)?.toDouble() ?? 1.0)
              .clamp(0.75, 1.35)
              .toDouble(),
      personalVoiceOffsetDb:
          ((json['personalVoiceOffsetDb'] as num?)?.toDouble() ?? 7.5)
              .clamp(4.5, 14.0)
              .toDouble(),
      calibratedSamplesCount:
          (json['calibratedSamplesCount'] as num?)?.toInt() ?? 0,
      lastKnownRoomFloorDb:
          ((json['lastKnownRoomFloorDb'] as num?)?.toDouble() ?? -52.0)
              .clamp(-66.0, -30.0)
              .toDouble(),
    );
  }
}

/// Singleton per-user store for [AdaptiveTeleprompterProfile] keyed by
/// `profileId` in `SharedPreferences`, with an optional fail-safe cloud sync
/// callback wired by `AuthService`.
class AdaptiveTeleprompterProfileStore {
  AdaptiveTeleprompterProfileStore._();
  static final AdaptiveTeleprompterProfileStore instance =
      AdaptiveTeleprompterProfileStore._();

  static const String _kPrefsPrefix = 'adaptive_teleprompter_v1_';

  final ValueNotifier<AdaptiveTeleprompterProfile> activeProfileNotifier =
      ValueNotifier<AdaptiveTeleprompterProfile>(
    const AdaptiveTeleprompterProfile(),
  );

  /// Optional fail-safe cloud sync hook set by `AuthService` (never blocks offline).
  Future<void> Function(AdaptiveTeleprompterProfile profile)? onCloudSyncHook;

  /// Compatibility alias for [activeProfileNotifier].
  ValueNotifier<AdaptiveTeleprompterProfile> get profileNotifier =>
      activeProfileNotifier;

  AdaptiveTeleprompterProfile get activeProfile => activeProfileNotifier.value;

  static String prefsKeyFor(String profileId) {
    final safe = profileId.trim().isEmpty ? 'local-s26-actor' : profileId.trim();
    return '$_kPrefsPrefix$safe';
  }

  Future<AdaptiveTeleprompterProfile> loadForProfile(
    String profileId, {
    Map<String, dynamic>? cloudFallbackJson,
  }) async {
    final String safeId =
        profileId.trim().isEmpty ? 'local-s26-actor' : profileId.trim();
    AdaptiveTeleprompterProfile resolved =
        AdaptiveTeleprompterProfile(profileId: safeId);

    try {
      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(prefsKeyFor(safeId));
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          resolved = AdaptiveTeleprompterProfile.fromJson(
            decoded,
            fallbackProfileId: safeId,
          );
        }
      } else if (cloudFallbackJson != null && cloudFallbackJson.isNotEmpty) {
        resolved = AdaptiveTeleprompterProfile.fromJson(
          cloudFallbackJson,
          fallbackProfileId: safeId,
        );
        await prefs.setString(prefsKeyFor(safeId), jsonEncode(resolved.toJson()));
      }
    } catch (_) {
      if (cloudFallbackJson != null && cloudFallbackJson.isNotEmpty) {
        resolved = AdaptiveTeleprompterProfile.fromJson(
          cloudFallbackJson,
          fallbackProfileId: safeId,
        );
      }
    }

    activeProfileNotifier.value = resolved;
    return resolved;
  }

  Future<AdaptiveTeleprompterProfile> saveProfile(
    AdaptiveTeleprompterProfile profile,
  ) async {
    activeProfileNotifier.value = profile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKeyFor(profile.profileId),
        jsonEncode(profile.toJson()),
      );
    } catch (_) {}

    final hook = onCloudSyncHook;
    if (hook != null) {
      unawaited(hook(profile).catchError((_) {}));
    }
    return profile;
  }

  /// Safely clamps and persists an updated teleprompter pace trim multiplier
  /// (`0.75x – 1.35x`) for the active or specified `profileId`.
  Future<AdaptiveTeleprompterProfile> updatePaceTrimMultiplier(
    double multiplier, {
    String? profileId,
  }) async {
    final double clamped =
        (multiplier.isFinite ? multiplier : 1.0).clamp(0.75, 1.35).toDouble();
    final AdaptiveTeleprompterProfile current = activeProfile;
    final String resolvedId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId.trim()
            : current.profileId;
    final AdaptiveTeleprompterProfile updated = current.copyWith(
      profileId: resolvedId,
      paceTrimMultiplier: clamped,
    );
    return saveProfile(updated);
  }
}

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
  static const int _kLookaheadMaxForwardWords = 5;
  static const int _kTheatricalBeatMinMs = 400;
  static const int _kSilenceGlideThresholdMs = 1800;
  static const int _kStallWarningThresholdMs = 3000;
  static const int _kMonitorTickMs = 33;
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

  // Per-user Auto-Adaptive Voice-Teleprompter profile & live session floor
  AdaptiveTeleprompterProfile _adaptiveProfile =
      AdaptiveTeleprompterProfileStore.instance.activeProfile;
  double _baselineSpeechRateSyllablesPerSec =
      AdaptiveTeleprompterProfileStore.instance.activeProfile
          .personalSyllablesPerSec;
  double _calibratedNoiseFloorDb =
      AdaptiveTeleprompterProfileStore.instance.activeProfile
          .lastKnownRoomFloorDb;
  double _currentSessionFloorDb =
      AdaptiveTeleprompterProfileStore.instance.activeProfile
          .lastKnownRoomFloorDb;
  bool _isRoomFloorAutoLocked = false;
  double _lastPcmLiveDbfs = -72.0;
  double _lastSpeechBandDbfs = -72.0;
  bool _lastPcmChunkWasSpeechLike = false;
  double _liveMouthAperture = 0.0;
  int _lastPcmFrameEpochMs = 0;
  bool _pcmVoiceActivityDetected = false;
  bool _singleOwnerPcmVadMode = false;
  bool _externalCoStarSpeaking = false;
  double _activeWordElapsedMs = 0.0;
  int _activeVoicedMs = 0;
  StreamSubscription<Uint8List>? _pcmStreamSub;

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

  AdaptiveTeleprompterProfile get adaptiveProfile => _adaptiveProfile;
  double get currentSessionFloorDb => _currentSessionFloorDb;
  double get ambientRoomFloorDbfs => _currentSessionFloorDb;
  bool get isRoomFloorAutoLocked => _isRoomFloorAutoLocked;
  double get activeVoicedSeconds => _activeVoicedMs / 1000.0;
  double get paceTrimMultiplier => _adaptiveProfile.paceTrimMultiplier;
  int get effectiveWordsPerMinute => _adaptiveProfile.estimatedWpm;

  /// Dynamic session voice-activation threshold:
  /// `(currentSessionFloorDb + profile.personalVoiceOffsetDb).clamp(-50.0, -22.0)`.
  double get activeSpeechThresholdDb =>
      _adaptiveProfile.computeActiveSpeechThresholdDb(_currentSessionFloorDb);

  /// Adaptive voice activity floor (alias of [activeSpeechThresholdDb] for
  /// full compatibility with existing callers & tests).
  double get effectiveVoiceFloorDb => activeSpeechThresholdDb;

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
    _adaptiveProfile = AdaptiveTeleprompterProfileStore.instance.activeProfile;
    _baselineSpeechRateSyllablesPerSec =
        _adaptiveProfile.effectiveSyllablesPerSec;
    _tokens = _tokenizeScript(
      rawScript,
      takeDurationMs: _takeDurationMs,
      speechRateSyllablesPerSec: _adaptiveProfile.effectiveSyllablesPerSec,
    );
    _totalSpeakableWords = _tokens.where((t) => !t.isStageCue).length;
    _resetTakeStateCountersOnly();
    _advanceCursorPastStageCues();
    _markActiveCursorToken();
    _safeNotifyListeners();
  }

  void _resetTakeStateCountersOnly() {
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
    _lastSpeechBandDbfs = -72.0;
    _lastPcmChunkWasSpeechLike = false;
    _liveMouthAperture = 0.0;
    _lastPcmFrameEpochMs = 0;
    _pcmVoiceActivityDetected = false;
    _singleOwnerPcmVadMode = false;
    _externalCoStarSpeaking = false;
    _activeWordElapsedMs = 0.0;
    _activeVoicedMs = 0;
    _committedTranscriptChunks.clear();
    _currentSessionTranscript = '';
    _processedSessionWordCount = 0;
  }

  /// Explicitly resets cursor, timers, pause coaching, and prior PCM stream
  /// bindings before starting Practice Run or Live Rolling so no stale state
  /// carries over between modes.
  Future<void> resetForNewTake() async {
    await stopListening();
    await detachPcmStream();
    for (final token in _tokens) {
      token.state = WordState.upcoming;
    }
    _resetTakeStateCountersOnly();
    _advanceCursorPastStageCues();
    _markActiveCursorToken();
    _safeNotifyListeners();
  }

  /// Binds a loaded per-user [AdaptiveTeleprompterProfile] and refreshes word
  /// durations immediately so pacing matches the signed-in actor.
  void applyAdaptiveProfile(
    AdaptiveTeleprompterProfile profile, {
    double? sessionRoomFloorDb,
  }) {
    _adaptiveProfile = profile;
    _baselineSpeechRateSyllablesPerSec = profile.effectiveSyllablesPerSec;
    if (sessionRoomFloorDb != null && sessionRoomFloorDb.isFinite) {
      _currentSessionFloorDb = sessionRoomFloorDb.clamp(-66.0, -30.0).toDouble();
      _calibratedNoiseFloorDb = _currentSessionFloorDb;
      _isRoomFloorAutoLocked = true;
    } else if (!_isRoomFloorAutoLocked) {
      _currentSessionFloorDb = profile.lastKnownRoomFloorDb;
      _calibratedNoiseFloorDb = profile.lastKnownRoomFloorDb;
    }
    _recalculateTokenWeightsForCurrentPace();
    _safeNotifyListeners();
  }

  /// Locks the dynamic room-noise floor measured by the silent 1.5s Room Auto-Sniff.
  void applyAmbientRoomFloorDb(double roomFloorDb) {
    if (!roomFloorDb.isFinite) return;
    _currentSessionFloorDb = roomFloorDb.clamp(-66.0, -30.0).toDouble();
    _calibratedNoiseFloorDb = _currentSessionFloorDb;
    _isRoomFloorAutoLocked = true;
    _safeNotifyListeners();
  }

  /// Adjusts quick `-` / `1.0x` / `+` pace trim (`0.75..1.35`) live and saves
  /// immediately to the active user's [AdaptiveTeleprompterProfile].
  Future<void> setPaceTrimMultiplier(double multiplier) async {
    final next = _adaptiveProfile.copyWith(
      paceTrimMultiplier: multiplier.clamp(0.75, 1.35).toDouble(),
    );
    _adaptiveProfile = next;
    _baselineSpeechRateSyllablesPerSec = next.effectiveSyllablesPerSec;
    _recalculateTokenWeightsForCurrentPace();
    _safeNotifyListeners();
    await AdaptiveTeleprompterProfileStore.instance.saveProfile(next);
  }

  void _recalculateTokenWeightsForCurrentPace() {
    if (_tokens.isEmpty) return;
    final double sps = _adaptiveProfile.effectiveSyllablesPerSec;
    for (int i = 0; i < _tokens.length; i++) {
      final t = _tokens[i];
      if (t.isStageCue) continue;
      final double updatedMs = computeWordDurationMs(
        syllables: t.syllableCount,
        rawDisplayText: t.displayText,
        effectiveSyllablesPerSec: sps,
      );
      _tokens[i] = TeleprompterToken(
        index: t.index,
        displayText: t.displayText,
        normalizedText: t.normalizedText,
        isStageCue: false,
        state: t.state,
        syllableCount: t.syllableCount,
        punctuationBeatWeight: t.punctuationBeatWeight,
        wordWeightMs: updatedMs,
      );
    }
  }

  /// Attaches directly to the single-owner 16kHz Mono PCM16 broadcast stream
  /// from `ForensicVocalEngine` (ZERO second recorder) for 300–3400 Hz speech
  /// band energy gating.
  void attachPcmStream(Stream<Uint8List> pcmStream) {
    unawaited(detachPcmStream());
    _pcmStreamSub = pcmStream.listen(
      ingestPcm16Chunk,
      onError: (_) {},
      cancelOnError: false,
    );
  }

  Future<void> detachPcmStream() async {
    final sub = _pcmStreamSub;
    _pcmStreamSub = null;
    if (sub != null) {
      try {
        await sub.cancel();
      } catch (_) {}
    }
  }

  /// Pure, unit-testable 300–3400 Hz speech-band energy & zero-crossing-rate
  /// analyzer on 16 kHz Mono PCM16 bytes. Rejects constant low-frequency AC/fan
  /// rumble (`< 300 Hz`) while reacting cleanly to human speech bursts.
  static ({double dbfs, double speechBandDbfs, double zcr, bool isSpeechLike})
      analyzePcm16SpeechBand(Uint8List bytes) {
    if (bytes.length < 4) {
      return (
        dbfs: -72.0,
        speechBandDbfs: -72.0,
        zcr: 0.0,
        isSpeechLike: false,
      );
    }
    final int sampleCount = bytes.length ~/ 2;
    final ByteData view = ByteData.sublistView(bytes);
    double sumSqRaw = 0.0;
    double sumSqHp = 0.0;
    double prevX = 0.0;
    double prevY = 0.0;
    int zeroCrossings = 0;
    const double hpAlpha = 0.89; // ~280 Hz high-pass at 16 kHz sample rate

    for (int i = 0; i < sampleCount; i++) {
      final double x = view.getInt16(i * 2, Endian.little) / 32768.0;
      sumSqRaw += x * x;
      final double y = hpAlpha * (prevY + x - prevX);
      sumSqHp += y * y;
      if ((prevY >= 0.0 && y < 0.0) || (prevY < 0.0 && y >= 0.0)) {
        zeroCrossings += 1;
      }
      prevX = x;
      prevY = y;
    }

    final double rmsRaw = math.sqrt(sumSqRaw / sampleCount);
    final double rmsHp = math.sqrt(sumSqHp / sampleCount);
    final double rawDb = rmsRaw > 1e-6
        ? (20.0 * (math.log(rmsRaw) / math.ln10)).clamp(-72.0, 0.0).toDouble()
        : -72.0;
    final double hpDb = rmsHp > 1e-6
        ? (20.0 * (math.log(rmsHp) / math.ln10)).clamp(-72.0, 0.0).toDouble()
        : -72.0;
    final double zcr = zeroCrossings / sampleCount;
    // Human voiced/unvoiced speech at 16 kHz spans ~200–3500 Hz -> ZCR ~0.025..0.46
    // and retains meaningful energy after the ~280 Hz high-pass filter.
    final bool hasSpeechBandEnergy = hpDb >= (rawDb - 9.0);
    final bool isSpeechZcr = zcr >= 0.022 && zcr <= 0.48;
    return (
      dbfs: rawDb,
      speechBandDbfs: hpDb,
      zcr: zcr,
      isSpeechLike: hasSpeechBandEnergy && isSpeechZcr,
    );
  }

  /// Processes a raw 16kHz Mono PCM16 chunk from `ForensicVocalEngine`.
  void ingestPcm16Chunk(Uint8List bytes) {
    if (_isDisposed || !_isActive || bytes.length < 4) return;
    if (_isPausedForCoStar || _externalCoStarSpeaking) return;
    final analysis = analyzePcm16SpeechBand(bytes);
    _lastSpeechBandDbfs = analysis.speechBandDbfs;
    _lastPcmChunkWasSpeechLike = analysis.isSpeechLike;
    ingestLiveMicTelemetry(
      dbFs: analysis.isSpeechLike
          ? analysis.speechBandDbfs
          : (analysis.speechBandDbfs - 8.0).clamp(-72.0, 0.0).toDouble(),
      mouthAperture: _liveMouthAperture,
      isCoStarSpeaking: _isPausedForCoStar || _externalCoStarSpeaking,
    );
  }

  /// Continuous self-learning EMA hook called at the end of every Practice Run
  /// and Live Take. Updates `personalSyllablesPerSec` (`0.70*old + 0.30*observed`)
  /// when `activeVoicedSeconds >= 3.0 && spokenWordCount >= 6` and persists it.
  Future<AdaptiveTeleprompterProfile> recordCompletedTakeForSelfLearning() async {
    int spokenWords = 0;
    double spokenSyllables = 0.0;
    for (final token in _tokens) {
      if (!token.isStageCue && token.state == WordState.spoken) {
        spokenWords += 1;
        spokenSyllables += token.syllableCount;
      }
    }
    final AdaptiveTeleprompterProfile updated =
        _adaptiveProfile.applyObservedTakeEma(
      activeVoicedSeconds: activeVoicedSeconds,
      spokenWordCount: spokenWords,
      observedSyllables: spokenSyllables,
      observedRoomFloorDb: _isRoomFloorAutoLocked ? _currentSessionFloorDb : null,
    );
    _adaptiveProfile = updated;
    _baselineSpeechRateSyllablesPerSec = updated.effectiveSyllablesPerSec;
    await AdaptiveTeleprompterProfileStore.instance.saveProfile(updated);
    _safeNotifyListeners();
    return updated;
  }

  void setAutoPaceFallback(bool enabled) {
    if (_autoPaceFallbackEnabled == enabled) return;
    _autoPaceFallbackEnabled = enabled;
    _safeNotifyListeners();
  }

  void updateVoiceBaseline(VoiceBaseline? baseline) {
    _voiceBaseline = baseline;
    if (baseline != null && !_isRoomFloorAutoLocked) {
      _calibratedNoiseFloorDb = baseline.ambientFloorDb;
      _currentSessionFloorDb = baseline.ambientFloorDb;
    }
  }

  /// Sets calibrated speech rate & noise floor from `FusedVocalSuperTemplate`
  /// so voice-activity teleprompter pacing matches the actor's true cadence.
  void setCalibratedVocalPacing({
    double? speechRateSyllablesPerSec,
    double? noiseFloorDbfs,
  }) {
    if (speechRateSyllablesPerSec != null &&
        speechRateSyllablesPerSec.isFinite &&
        _adaptiveProfile.calibratedSamplesCount == 0) {
      _adaptiveProfile = _adaptiveProfile.copyWith(
        personalSyllablesPerSec:
            speechRateSyllablesPerSec.clamp(1.8, 5.5).toDouble(),
      );
      _baselineSpeechRateSyllablesPerSec =
          _adaptiveProfile.effectiveSyllablesPerSec;
      _recalculateTokenWeightsForCurrentPace();
    }
    if (noiseFloorDbfs != null &&
        noiseFloorDbfs.isFinite &&
        !_isRoomFloorAutoLocked) {
      _calibratedNoiseFloorDb = noiseFloorDbfs.clamp(-66.0, -30.0).toDouble();
      _currentSessionFloorDb = _calibratedNoiseFloorDb;
    }
  }

  /// Ingests live 16kHz PCM16 frame dBFS directly from `ForensicVocalEngine`.
  void ingestLivePcmVoiceActivity(
    double liveDbfs, {
    double? baselineSpeechRateSps,
  }) {
    if (baselineSpeechRateSps != null &&
        baselineSpeechRateSps.isFinite &&
        _adaptiveProfile.calibratedSamplesCount == 0) {
      _baselineSpeechRateSyllablesPerSec =
          baselineSpeechRateSps.clamp(1.8, 5.5).toDouble();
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
    final bool hasSpeechEnergy = _lastPcmChunkWasSpeechLike
        ? (_lastSpeechBandDbfs > gateDb || effectiveDb > gateDb)
        : (effectiveDb > gateDb);
    final bool isActivelySpeaking = hasSpeechEnergy ||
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
      _activeVoicedMs += _kMonitorTickMs;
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
      // Subtle responsive energy scaling around the per-user syllable clock.
      final double snrOverGate =
          (effectiveDb - gateDb).clamp(0.0, 26.0).toDouble();
      final double energyMultiplier =
          (0.95 + ((snrOverGate / 26.0) * 0.18)).clamp(0.92, 1.13).toDouble();
      _advanceSyllableClock(deltaMs: _kMonitorTickMs * energyMultiplier);
      return;
    }

    // Immediate silence pause: holds cursor cleanly until the actor resumes
    // speaking (ZERO blind auto-scroll through silence!).
    // - 0.4s – 1.8s: calm 24K Gold `⏸ BEAT…` validating dramatic pauses.
    // - 1.8s – 3.0s: soft neutral hold halo on next word (zero warning color).
    // - > 3.0s: amber `SPEAK LINE TO ADVANCE` pill + excess stall into deadAirSeconds.
    _isAutoGliding = false;
    _accumulateSilenceTick(hasAcousticOrFacialActivity: hasMouthMotion);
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

  /// Computes dramatic punctuation breathing pause in milliseconds:
  /// - `,` -> `+180ms`
  /// - `;` / `:` / `—` -> `+250ms`
  /// - `.` / `!` / `?` / `…` -> `+380ms`
  static double punctuationPauseMs(String rawSegment) {
    final s = rawSegment.trim();
    if (s.isEmpty) return 0.0;
    if (s.endsWith('...') || s.endsWith('…')) return 380.0;
    final String stripped =
        s.endsWith('"') || s.endsWith("'") || s.endsWith('”') || s.endsWith('’')
            ? s.substring(0, s.length - 1)
            : s;
    if (stripped.isEmpty) return 0.0;
    final String last = stripped.substring(stripped.length - 1);
    if (last == '.' || last == '!' || last == '?') return 380.0;
    if (last == ';' || last == ':' || last == '—' || last == '-') return 250.0;
    if (last == ',') return 180.0;
    return 0.0;
  }

  /// Computes exact syllable + punctuation duration for a single word scaled by
  /// the actor's `(personalSyllablesPerSec * paceTrimMultiplier)`.
  static double computeWordDurationMs({
    required int syllables,
    required String rawDisplayText,
    required double effectiveSyllablesPerSec,
  }) {
    final double safeSps = effectiveSyllablesPerSec.clamp(1.35, 7.4).toDouble();
    final double baseMs = (math.max(1, syllables) / safeSps) * 1000.0;
    final double pauseMs = punctuationPauseMs(rawDisplayText);
    return (baseMs + pauseMs).clamp(140.0, 1500.0).toDouble();
  }

  static List<TeleprompterToken> _tokenizeScript(
    String rawScript, {
    int takeDurationMs = _kDefaultTakeDurationMs,
    double speechRateSyllablesPerSec = 3.2,
  }) {
    final cleaned = rawScript.trim();
    if (cleaned.isEmpty) return <TeleprompterToken>[];

    // Preserve bracketed `[STAGE CUES]` as non-blocking cues so they NEVER
    // count as spoken words or stall the cursor.
    final regex = RegExp(r'\[[^\]]+\]|[^\s]+');
    final result = <TeleprompterToken>[];
    int idx = 0;

    for (final match in regex.allMatches(cleaned)) {
      final segment = match.group(0)?.trim() ?? '';
      if (segment.isEmpty) continue;
      final bool isCue = segment.startsWith('[') && segment.endsWith(']');
      final String norm = isCue ? '' : _normalizeWord(segment);
      final bool treatAsBypass = isCue || norm.isEmpty;
      final int syllables = treatAsBypass ? 0 : estimateSyllables(norm);
      final double pauseMs = treatAsBypass ? 0.0 : punctuationPauseMs(segment);
      final double weightedMs = treatAsBypass
          ? 0.0
          : computeWordDurationMs(
              syllables: syllables,
              rawDisplayText: segment,
              effectiveSyllablesPerSec: speechRateSyllablesPerSec,
            );
      result.add(
        TeleprompterToken(
          index: idx++,
          displayText: segment,
          normalizedText: norm,
          isStageCue: treatAsBypass,
          state: WordState.upcoming,
          syllableCount: syllables,
          punctuationBeatWeight: pauseMs / 200.0,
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
    unawaited(detachPcmStream());
    try {
      if (_speechToText.isListening) {
        unawaited(_speechToText.cancel());
      }
    } catch (_) {}
    super.dispose();
  }
}
