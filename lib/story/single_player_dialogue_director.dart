import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../camera/voice_teleprompter_aligner.dart';
import '../ui/soundstage_audio_controller.dart';

/// Metadata for a single podcast-mastered MP3 dialogue clip from
/// `assets/audio/dialogue/dialogue_manifest.json`.
class DialogueClipSpec {
  final String assetPath;
  final String speakerName;
  final String lineText;
  final String cueType;
  final String beatId;
  final String sceneId;
  final String role;
  final String voiceKey;
  final String actingStyle;
  final String textHash;
  final String rawVoice;

  const DialogueClipSpec({
    required this.assetPath,
    required this.speakerName,
    required this.lineText,
    required this.cueType,
    this.beatId = '',
    this.sceneId = '',
    this.role = '',
    this.voiceKey = '',
    this.actingStyle = '',
    this.textHash = '',
    this.rawVoice = '',
  });

  /// Canonical 14-cast voice key resolved strictly from `voiceKey` or `speakerName`.
  String get resolvedVoiceKey {
    if (voiceKey.trim().isNotEmpty) {
      return SinglePlayerDialogueDirector.resolveVoiceKey(voiceKey);
    }
    return SinglePlayerDialogueDirector.resolveVoiceKey(speakerName);
  }

  /// Deterministic 8-char FNV-1a hash of the normalized spoken text.
  String get effectiveTextHash {
    final trimmed = textHash.trim().toLowerCase();
    if (trimmed.isNotEmpty) return trimmed;
    return SinglePlayerDialogueDirector.computeShortTextHash(lineText);
  }

  /// Returns the normalized path expected by `audioplayers` `AssetSource(...)`
  /// (which automatically prefixes `assets/`).
  String get audioplayersAssetPath {
    final trimmed = assetPath.trim();
    if (trimmed.startsWith('assets/')) {
      return trimmed.substring('assets/'.length);
    }
    if (trimmed.startsWith('/assets/')) {
      return trimmed.substring('/assets/'.length);
    }
    if (trimmed.startsWith('audio/')) {
      return trimmed;
    }
    if (trimmed.startsWith('dialogue/')) {
      return 'audio/$trimmed';
    }
    if (!trimmed.contains('/')) {
      return 'audio/dialogue/$trimmed';
    }
    return trimmed;
  }
}

/// Podcast-Grade Single-Player Co-Star & Director Dialogue Controller.
///
/// Plays ONLY real pre-rendered MP3 assets listed in
/// `assets/audio/dialogue/dialogue_manifest.json` (with `universalCues` fallback
/// ONLY for non-catalog custom scenes). ZERO OS text-to-speech, ZERO procedural
/// audio synthesizers.
///
/// Strict Phase, Cast & Content-Match Locks:
/// 1. `prep_intro` plays ONLY inside `SoundstagePhase.scriptPrep` when the user
///    explicitly taps `"HEAR DIRECTOR BRIEFING"`.
/// 2. `before_player_line_1` / `duetLeadB` plays ONLY inside
///    `SoundstagePhase.rolling` — NEVER during `StoryCutsceneScreen`,
///    `scriptPrep`, `countdown`, or `completed`.
/// 3. `curveball_15s` plays ONLY once inside `SoundstagePhase.rolling` after
///    15 seconds of active player speaking time (never during Co-Star speech).
/// 4. Every beat is validated via `isBeatMatchingLiveScript(...)` before MP3
///    playback; any scrambled, truncated, generic-placeholder, or wrong-voice
///    MP3 is suppressed and replaced cleanly by the live on-screen caption.
/// 5. Preserves Android `AndroidAudioFocus.none` and the 180 ms half-duplex
///    acoustic echo-tail guard before handing the stage back to live STT.
class SinglePlayerDialogueDirector extends ChangeNotifier {
  static const String _kManifestAssetPath =
      'assets/audio/dialogue/dialogue_manifest.json';
  static const int _kAcousticEchoTailMs = 180;
  static const Duration _kMaxClipSafetyTimeout = Duration(seconds: 14);
  static const Duration _kSuppressedCaptionDuration =
      Duration(milliseconds: 2200);

  /// Exact 14-cast lookup mapping every catalog character ID, voice key, and
  /// canonical speaker display name to its strict voice key (zero loose
  /// substring guessing).
  static const Map<String, String> kCharacterVoiceKeyMap = <String, String>{
    // 1. director
    'director': 'director',
    'the_director': 'director',
    'the auteur director': 'director',
    'auteur director': 'director',
    'studio director': 'director',
    'director intercom': 'director',
    'intercom': 'director',
    // 2. emcee_sterling
    'emcee_sterling': 'emcee_sterling',
    'the_late_night_host': 'emcee_sterling',
    'emcee sterling': 'emcee_sterling',
    'oscar_titan': 'emcee_sterling',
    'the 24k oscar titan': 'emcee_sterling',
    '24k oscar titan': 'emcee_sterling',
    // 3. preston
    'preston': 'preston',
    'the_nepo_baby': 'preston',
    'preston sterling iii': 'preston',
    // 4. valentina
    'valentina': 'valentina',
    'the_diva': 'valentina',
    'valentina lux': 'valentina',
    // 5. corleone
    'corleone': 'corleone',
    'the_mob_boss': 'corleone',
    'don corleone jr.': 'corleone',
    'don corleone jr': 'corleone',
    // 6. freddie
    'freddie': 'freddie',
    'the_paparazzi': 'freddie',
    'flashbulb freddie': 'freddie',
    // 7. ravenna
    'ravenna': 'ravenna',
    'the_scream_queen': 'ravenna',
    'ravenna graves': 'ravenna',
    // 8. sundance
    'sundance': 'sundance',
    'the_indie_auteur': 'sundance',
    'sundance sage': 'sundance',
    // 9. blaze
    'blaze': 'blaze',
    'the_stunt_double': 'blaze',
    'the_action_hero': 'blaze',
    'blaze mercer': 'blaze',
    // 10. julian
    'julian': 'julian',
    'the_method_actor': 'julian',
    'julian vane': 'julian',
    // 11. sloane
    'sloane': 'sloane',
    'the_showrunner': 'sloane',
    'sloane vance': 'sloane',
    // 12. electric_star
    'electric_star': 'electric_star',
    'the_scene_stealer': 'electric_star',
    'electric star': 'electric_star',
    // 13. film_critic
    'film_critic': 'film_critic',
    'the_critic': 'film_critic',
    'the film critic': 'film_critic',
    'film critic': 'film_critic',
    // 14. costar_lead
    'costar_lead': 'costar_lead',
    'scene co-star': 'costar_lead',
    'scene costar': 'costar_lead',
    'co-star': 'costar_lead',
    'costar': 'costar_lead',
  };

  /// Canonical display names for each of the 14 unique voice keys.
  static const Map<String, String> kVoiceKeyDisplayNames = <String, String>{
    'director': 'THE AUTEUR DIRECTOR',
    'emcee_sterling': 'EMCEE STERLING',
    'preston': 'PRESTON STERLING III',
    'valentina': 'VALENTINA LUX',
    'corleone': 'DON CORLEONE JR.',
    'freddie': 'FLASHBULB FREDDIE',
    'ravenna': 'RAVENNA GRAVES',
    'sundance': 'SUNDANCE SAGE',
    'blaze': 'BLAZE MERCER',
    'julian': 'JULIAN VANE',
    'sloane': 'SLOANE VANCE',
    'electric_star': 'ELECTRIC STAR',
    'film_critic': 'THE FILM CRITIC',
    'costar_lead': 'SCENE CO-STAR',
  };

  /// All 14 canonical cast voice keys.
  static const Set<String> kValidVoiceKeys = <String>{
    'director',
    'emcee_sterling',
    'preston',
    'valentina',
    'corleone',
    'freddie',
    'ravenna',
    'sundance',
    'blaze',
    'julian',
    'sloane',
    'electric_star',
    'film_critic',
    'costar_lead',
  };

  static final RegExp _kStageCueBracketRegex = RegExp(r'\[[^\]]*\]');
  static final RegExp _kWhitespaceRegex = RegExp(r'\s+');
  static final RegExp _kNonAlnumSpaceRegex = RegExp(r'[^a-z0-9\s]');
  static final RegExp _kGenericEpisodeIdRegex =
      RegExp(r'\bs1\s*e\d{1,2}\b', caseSensitive: false);

  static bool _manifestAttempted = false;
  static Map<String, Map<String, DialogueClipSpec>> _sceneClipsById =
      <String, Map<String, DialogueClipSpec>>{};
  static Map<String, DialogueClipSpec> _universalCues =
      <String, DialogueClipSpec>{};

  final AudioPlayer? _dialoguePlayer;
  StreamSubscription<void>? _completeSub;
  Completer<void>? _activePlayCompleter;
  Timer? _yourTurnBannerTimer;
  Timer? _suppressedCaptionTimer;

  bool _isLoaded = false;
  bool _isCoStarSpeaking = false;
  bool _isDirectorBriefingPlaying = false;
  bool _isIntercomSpeaking = false;
  bool _isEchoGuardActive = false;
  bool _isPrepCoStarPreviewPlaying = false;
  bool _isYourTurnCueVisible = false;
  bool _isDisposed = false;
  bool _curveballFiredForCurrentTake = false;
  int _playbackGeneration = 0;

  String _activeSpeakerName = 'SCENE CO-STAR';
  String _activeSpeakerVoiceKey = 'costar_lead';
  String _activeSpokenLine = '';
  bool _audioContextConfigured = false;
  String? _prebufferedSceneId;
  String? _prebufferedAssetPath;
  bool _isPrebuffering = false;

  /// Phase guard supplied by the active Soundstage so `prep_intro` Director
  /// Briefings play ONLY inside `SoundstagePhase.scriptPrep`.
  bool Function()? canPlayPrepBriefing;

  /// Phase guard supplied by the active Soundstage so Co-Star (`before_player_line_1`)
  /// and Director Intercom (`curveball_15s`) lines play ONLY inside
  /// `SoundstagePhase.rolling`.
  bool Function()? canPlayStageDialogue;

  bool get isPrebuffering => _isPrebuffering;
  bool get isScenePrebuffered =>
      _prebufferedAssetPath != null && _prebufferedAssetPath!.isNotEmpty;
  String? get prebufferedSceneId => _prebufferedSceneId;

  bool get isLoaded => _isLoaded;
  bool get isCoStarSpeaking => _isCoStarSpeaking;
  bool get isDirectorBriefingPlaying => _isDirectorBriefingPlaying;
  bool get isIntercomSpeaking => _isIntercomSpeaking;
  bool get isEchoGuardActive => _isEchoGuardActive;
  bool get isPrepCoStarPreviewPlaying => _isPrepCoStarPreviewPlaying;
  bool get isAnyDialoguePlaying =>
      _isCoStarSpeaking ||
      _isDirectorBriefingPlaying ||
      _isIntercomSpeaking ||
      _isPrepCoStarPreviewPlaying;
  bool get isYourTurnCueVisible => _isYourTurnCueVisible;
  bool get hasFiredCurveballForCurrentTake => _curveballFiredForCurrentTake;
  String get activeSpeakerName => _activeSpeakerName;
  String get activeSpeakerVoiceKey => _activeSpeakerVoiceKey;
  String get activeSpokenLine => _activeSpokenLine;

  SinglePlayerDialogueDirector({bool enableNativeAudioPlayer = true})
      : _dialoguePlayer = enableNativeAudioPlayer ? AudioPlayer() : null {
    final player = _dialoguePlayer;
    if (player != null) {
      SoundstageAudioController.instance.registerAuxiliaryPlayer(player);
      unawaited(_ensureNonFocusStealingAudioContext());
      _completeSub = player.onPlayerComplete.listen((_) {
        _completeActivePlayback();
      });
    }
  }

  /// Resolves an exact character ID, voice key, or speaker display name into
  /// one of the 14 canonical cast voice keys (strict lookup; zero loose
  /// substring guessing).
  static String resolveVoiceKey(
    String? rawKeyOrSpeaker, {
    String fallback = 'costar_lead',
  }) {
    final String normalized = (rawKeyOrSpeaker ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(_kWhitespaceRegex, ' ');
    if (normalized.isEmpty) {
      return kValidVoiceKeys.contains(fallback) ? fallback : 'costar_lead';
    }
    final String? exact = kCharacterVoiceKeyMap[normalized];
    if (exact != null) return exact;
    return kValidVoiceKeys.contains(fallback) ? fallback : 'costar_lead';
  }

  /// Returns the canonical display badge name paired with the resolved voice key,
  /// guaranteeing the on-screen badge always matches the character assigned to
  /// that voice key.
  static String resolveSpeakerDisplayName(
    String? rawKeyOrSpeaker, {
    String fallbackVoiceKey = 'costar_lead',
    bool preferIntercomLabel = false,
  }) {
    final String normalized = (rawKeyOrSpeaker ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(_kWhitespaceRegex, ' ');
    if (preferIntercomLabel || normalized == 'director intercom') {
      return 'DIRECTOR INTERCOM';
    }
    if (normalized == 'oscar_titan' ||
        normalized == 'the 24k oscar titan' ||
        normalized == '24k oscar titan') {
      return 'THE 24K OSCAR TITAN';
    }
    final String voiceKey = resolveVoiceKey(
      rawKeyOrSpeaker,
      fallback: fallbackVoiceKey,
    );
    return kVoiceKeyDisplayNames[voiceKey] ?? 'SCENE CO-STAR';
  }

  /// Normalizes scene IDs (`story_s1_e03` -> `s1_e03`, `QP_EASY_01` -> `qp_easy_01`).
  static String normalizeSceneId(String? rawSceneId) {
    final String lower = (rawSceneId ?? '').trim().toLowerCase();
    if (lower.startsWith('story_')) {
      return lower.substring('story_'.length);
    }
    return lower;
  }

  /// Strips bracketed `[STAGE CUES]` so spoken lines never read stage directions aloud.
  static String stripStageCues(String raw) {
    return raw
        .replaceAll(_kStageCueBracketRegex, ' ')
        .replaceAll(_kWhitespaceRegex, ' ')
        .replaceAll(' ,', ',')
        .replaceAll(' .', '.')
        .replaceAll(' !', '!')
        .replaceAll(' ?', '?')
        .trim();
  }

  /// Canonical normalization used for script comparison and deterministic hashing.
  static String normalizeScriptText(String raw) {
    final String stripped = stripStageCues(raw)
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('\u2014', ' ')
        .replaceAll('\u2013', ' ')
        .replaceAll('-', ' ')
        .toLowerCase();
    return stripped
        .replaceAll(_kNonAlnumSpaceRegex, ' ')
        .replaceAll(_kWhitespaceRegex, ' ')
        .trim();
  }

  /// Deterministic 8-char lowercase hex FNV-1a 32-bit hash of normalized script text.
  /// Matches the Python `expected_dialogue_script.json` exporter bit-for-bit.
  static String computeShortTextHash(String raw) {
    final List<int> bytes = utf8.encode(normalizeScriptText(raw));
    int hash = 0x811c9dc5;
    for (final int b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Detects known corrupted generic placeholder strings emitted by the legacy
  /// regex dialogue batch (e.g. `"Quiet on set. Scene: S1 E03..."` or
  /// `"Let's see if you can actually survive S1 E03..."`).
  static bool isLegacyPlaceholderText(String rawText) {
    final String lower = rawText.trim().toLowerCase();
    if (lower.isEmpty) return false;
    if (_kGenericEpisodeIdRegex.hasMatch(lower)) {
      return true;
    }
    if (lower.startsWith('quiet on set. scene:') &&
        lower.contains('read your lines, lock into the character')) {
      return true;
    }
    if (lower.startsWith('cameras are up. let\'s see if you can actually survive')) {
      return true;
    }
    return false;
  }

  /// Content-Match Guard: verifies a manifest `DialogueClipSpec` matches the
  /// live episode/scene script (`sceneId`, `triggerAt`, `speaker`/`voiceKey`,
  /// and `text`/`textHash`) before allowing MP3 playback.
  bool isBeatMatchingLiveScript({
    required DialogueClipSpec beat,
    required String expectedSceneId,
    required String expectedTriggerAt,
    String? expectedSpeakerOrKey,
    String? expectedText,
    String? expectedTextHash,
  }) {
    final String normExpectedScene = normalizeSceneId(expectedSceneId);
    final String normBeatScene = normalizeSceneId(beat.sceneId);
    if (normBeatScene.isNotEmpty &&
        normBeatScene != 'universal' &&
        normExpectedScene.isNotEmpty &&
        normBeatScene != normExpectedScene) {
      return false;
    }

    final String normExpectedTrigger = expectedTriggerAt.trim().toLowerCase();
    final String normBeatTrigger = beat.cueType.trim().toLowerCase();
    if (normExpectedTrigger.isNotEmpty &&
        normBeatTrigger != normExpectedTrigger) {
      return false;
    }

    if (isLegacyPlaceholderText(beat.lineText)) {
      return false;
    }

    if (expectedSpeakerOrKey != null && expectedSpeakerOrKey.trim().isNotEmpty) {
      final String expectedVoice = resolveVoiceKey(expectedSpeakerOrKey);
      final String beatVoice = beat.resolvedVoiceKey;
      if (beatVoice != expectedVoice) {
        return false;
      }
    }

    final String trimmedExpectedHash = (expectedTextHash ?? '').trim().toLowerCase();
    if (trimmedExpectedHash.isNotEmpty) {
      if (beat.effectiveTextHash != trimmedExpectedHash) {
        return false;
      }
      return true;
    }

    if (expectedText != null && expectedText.trim().isNotEmpty) {
      final String normExpected = normalizeScriptText(expectedText);
      final String normBeat = normalizeScriptText(beat.lineText);
      if (normBeat.isEmpty || normExpected.isEmpty) {
        return false;
      }
      if (normBeat != normExpected) {
        return false;
      }
    }

    return true;
  }

  /// Resets per-take single-fire flags when preparing or launching a new take.
  void resetForNewTake() {
    _curveballFiredForCurrentTake = false;
  }

  /// Test helper allowing unit tests to inject a parsed manifest map without
  /// touching asset bundles.
  @visibleForTesting
  static void loadManifestMapForTesting(Map<String, dynamic> root) {
    _parseManifestMap(root);
    _manifestAttempted = true;
  }

  /// Test helper resetting static manifest cache cleanly between tests.
  @visibleForTesting
  static void resetManifestCacheForTesting() {
    _manifestAttempted = false;
    _sceneClipsById = <String, Map<String, DialogueClipSpec>>{};
    _universalCues = <String, DialogueClipSpec>{};
  }

  /// Configures Android `AudioPlayer` with `AndroidAudioFocus.none` so Co-Star
  /// & Director Intercom MP3 playback NEVER steals Android audio focus from the
  /// single-owner live PCM16 `AudioRecorder` microphone stream.
  Future<void> _ensureNonFocusStealingAudioContext() async {
    final player = _dialoguePlayer;
    if (_isDisposed || _audioContextConfigured || player == null) return;
    _audioContextConfigured = true;
    if (kIsWeb) return;
    try {
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playAndRecord,
            options: const <AVAudioSessionOptions>{
              AVAudioSessionOptions.defaultToSpeaker,
              AVAudioSessionOptions.mixWithOthers,
              AVAudioSessionOptions.allowBluetooth,
            },
          ),
        ),
      );
    } catch (e) {
      debugPrint(
        'SinglePlayerDialogueDirector: audio context notice ($e)',
      );
    }
  }

  /// Loads `assets/audio/dialogue/dialogue_manifest.json` cleanly once and caches
  /// all scene cues + `universalCues`. Fails silently if the manifest has not yet
  /// been bundled in a dev environment.
  Future<void> ensureManifestLoaded() async {
    if (_manifestAttempted) {
      _isLoaded = true;
      return;
    }
    _manifestAttempted = true;
    try {
      final raw = await rootBundle.loadString(_kManifestAssetPath);
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _parseManifestMap(decoded);
      }
    } catch (e) {
      debugPrint(
        'SinglePlayerDialogueDirector: dialogue_manifest.json unavailable in local bundle ($e)',
      );
    }
    _isLoaded = true;
    _safeNotifyListeners();
  }

  static void _parseManifestMap(Map<String, dynamic> root) {
    final parsedScenes = <String, Map<String, DialogueClipSpec>>{};
    final parsedUniversal = <String, DialogueClipSpec>{};

    final dynamic rawUniversal = root['universalCues'] ?? root['universal_cues'];
    if (rawUniversal is Map) {
      rawUniversal.forEach((key, value) {
        final k = key.toString().trim();
        final spec = _parseClipEntry(
          sceneId: 'universal',
          cueKey: k,
          raw: value,
          defaultSpeaker: k.contains('curveball')
              ? 'DIRECTOR INTERCOM'
              : 'THE AUTEUR DIRECTOR',
          index: 0,
        );
        if (spec != null) {
          parsedUniversal[k] = spec;
        }
      });
    }

    final dynamic rawScenes = root['scenes'] ?? root['episodes'] ?? root['clips'];
    if (rawScenes is Map) {
      rawScenes.forEach((sceneKey, sceneVal) {
        final sid = sceneKey.toString().trim();
        if (sid.isEmpty || sceneVal is! Map) return;
        final cues = _parseSceneCueMap(
          sid,
          Map<String, dynamic>.from(sceneVal),
        );
        if (cues.isNotEmpty) {
          _registerSceneIdVariants(parsedScenes, sid, cues);
        }
      });
    } else if (rawScenes is List) {
      for (final item in rawScenes) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final sid = (map['sceneId'] ?? map['scene_id'] ?? map['id'] ?? '')
            .toString()
            .trim();
        if (sid.isEmpty) continue;
        final cues = _parseSceneCueMap(sid, map);
        if (cues.isNotEmpty) {
          _registerSceneIdVariants(parsedScenes, sid, cues);
        }
      }
    }

    _sceneClipsById = parsedScenes;
    _universalCues = parsedUniversal;
  }

  static void _registerSceneIdVariants(
    Map<String, Map<String, DialogueClipSpec>> target,
    String rawId,
    Map<String, DialogueClipSpec> cues,
  ) {
    final lower = rawId.toLowerCase();
    target[lower] = cues;
    if (lower.startsWith('story_')) {
      target[lower.substring('story_'.length)] = cues;
    } else if (lower.startsWith('s1_e')) {
      target['story_$lower'] = cues;
    }
  }

  static Map<String, DialogueClipSpec> _parseSceneCueMap(
    String rawSceneId,
    Map<String, dynamic> map,
  ) {
    final String normalizedScene = normalizeSceneId(rawSceneId);
    final cues = <String, DialogueClipSpec>{};
    final defaultSpeaker = (map['coStarName'] ??
            map['co_star_name'] ??
            map['speaker'] ??
            'SCENE CO-STAR')
        .toString()
        .trim();

    final dynamic rawBeats = map['beats'];
    if (rawBeats is List) {
      for (int idx = 0; idx < rawBeats.length; idx++) {
        final dynamic item = rawBeats[idx];
        if (item is! Map) continue;
        final beat = Map<String, dynamic>.from(item);
        final String trigger =
            (beat['triggerAt'] ?? beat['trigger_at'] ?? beat['cueType'] ?? '')
                .toString()
                .trim();
        if (trigger.isEmpty) continue;
        final spec = _parseClipEntry(
          sceneId: normalizedScene,
          cueKey: trigger,
          raw: beat,
          defaultSpeaker: trigger == 'before_player_line_1'
              ? (defaultSpeaker.isNotEmpty ? defaultSpeaker : 'SCENE CO-STAR')
              : (trigger == 'curveball_15s'
                  ? 'DIRECTOR INTERCOM'
                  : 'THE AUTEUR DIRECTOR'),
          index: idx,
        );
        if (spec != null) {
          cues[trigger] = spec;
        }
      }
    }

    final dynamic nested = map['cues'] ?? map['clips'] ?? map;
    if (nested is Map) {
      final cueSource = Map<String, dynamic>.from(nested);
      int idx = 0;
      for (final key in const <String>[
        'prep_intro',
        'before_player_line_1',
        'curveball_15s',
      ]) {
        if (cues.containsKey(key)) {
          idx += 1;
          continue;
        }
        if (cueSource.containsKey(key)) {
          final spec = _parseClipEntry(
            sceneId: normalizedScene,
            cueKey: key,
            raw: cueSource[key],
            defaultSpeaker: key == 'before_player_line_1'
                ? (defaultSpeaker.isNotEmpty ? defaultSpeaker : 'SCENE CO-STAR')
                : (key == 'curveball_15s'
                    ? 'DIRECTOR INTERCOM'
                    : 'THE AUTEUR DIRECTOR'),
            index: idx,
          );
          if (spec != null) {
            cues[key] = spec;
          }
        }
        idx += 1;
      }
    }
    return cues;
  }

  static DialogueClipSpec? _parseClipEntry({
    required String sceneId,
    required String cueKey,
    required dynamic raw,
    required String defaultSpeaker,
    required int index,
  }) {
    if (raw is String && raw.trim().isNotEmpty) {
      return DialogueClipSpec(
        assetPath: raw.trim(),
        speakerName: defaultSpeaker,
        lineText: '',
        cueType: cueKey,
        beatId: '${sceneId}_${cueKey}_$index',
        sceneId: sceneId,
        voiceKey: resolveVoiceKey(defaultSpeaker),
      );
    }
    if (raw is Map) {
      final m = Map<String, dynamic>.from(raw);
      final path = (m['audioPath'] ??
              m['audio_path'] ??
              m['file'] ??
              m['path'] ??
              m['asset'] ??
              m['assetPath'] ??
              m['mp3'] ??
              '')
          .toString()
          .trim();
      if (path.isEmpty) return null;
      final speaker = (m['speaker'] ??
              m['speakerName'] ??
              m['character'] ??
              m['role'] ??
              defaultSpeaker)
          .toString()
          .trim();
      final line = (m['line'] ??
              m['text'] ??
              m['dialogue'] ??
              m['transcript'] ??
              m['script'] ??
              '')
          .toString()
          .trim();
      final String beatId = (m['beatId'] ?? m['beat_id'] ?? '').toString().trim();
      final String voiceKeyRaw =
          (m['voiceKey'] ?? m['voice_key'] ?? '').toString().trim();
      final String roleRaw = (m['role'] ?? '').toString().trim();
      final String actingStyleRaw =
          (m['actingStyle'] ?? m['acting_style'] ?? '').toString().trim();
      final String textHashRaw =
          (m['textHash'] ?? m['text_hash'] ?? m['scriptHash'] ?? '')
              .toString()
              .trim();
      final String rawVoice = (m['voice'] ?? '').toString().trim();
      final String resolvedSpeaker = speaker.isEmpty ? defaultSpeaker : speaker;
      return DialogueClipSpec(
        assetPath: path,
        speakerName: resolvedSpeaker,
        lineText: line,
        cueType: cueKey,
        beatId: beatId.isNotEmpty ? beatId : '${sceneId}_${cueKey}_$index',
        sceneId: sceneId,
        role: roleRaw,
        voiceKey: voiceKeyRaw.isNotEmpty
            ? resolveVoiceKey(voiceKeyRaw)
            : resolveVoiceKey(resolvedSpeaker),
        actingStyle: actingStyleRaw,
        textHash: textHashRaw,
        rawVoice: rawVoice,
      );
    }
    return null;
  }

  /// Resolves a scene-specific clip or optionally falls back to `universalCues`
  /// ONLY for non-catalog custom scenes (`allowUniversalFallback: true`).
  DialogueClipSpec? resolveClip({
    required String? sceneId,
    required String cueKey,
    String? universalFallbackKey,
    bool allowUniversalFallback = true,
  }) {
    final normalized = (sceneId ?? '').trim().toLowerCase();
    if (normalized.isNotEmpty) {
      final Map<String, DialogueClipSpec>? direct =
          _sceneClipsById[normalized] ??
              (normalized.startsWith('story_')
                  ? _sceneClipsById[normalized.substring('story_'.length)]
                  : _sceneClipsById['story_$normalized']);
      if (direct != null && direct.containsKey(cueKey)) {
        return direct[cueKey];
      }
    }
    if (allowUniversalFallback &&
        universalFallbackKey != null &&
        _universalCues.containsKey(universalFallbackKey)) {
      return _universalCues[universalFallbackKey];
    }
    return null;
  }

  DialogueClipSpec? resolveCoStarOpeningLine(
    String? sceneId, {
    bool allowUniversalFallback = true,
  }) =>
      resolveClip(
        sceneId: sceneId,
        cueKey: 'before_player_line_1',
        universalFallbackKey: 'action_generic',
        allowUniversalFallback: allowUniversalFallback,
      );

  DialogueClipSpec? resolvePrepBriefing(
    String? sceneId, {
    bool allowUniversalFallback = true,
  }) =>
      resolveClip(
        sceneId: sceneId,
        cueKey: 'prep_intro',
        universalFallbackKey: 'prep_generic',
        allowUniversalFallback: allowUniversalFallback,
      );

  DialogueClipSpec? resolveCurveballIntercom(
    String? sceneId, {
    bool allowUniversalFallback = true,
  }) =>
      resolveClip(
        sceneId: sceneId,
        cueKey: 'curveball_15s',
        universalFallbackKey: 'curveball_generic',
        allowUniversalFallback: allowUniversalFallback,
      );

  /// Pre-buffers the active scene's verified Co-Star & Director Intercom `.mp3`
  /// dialogue tracks during `SoundstagePhase.scriptPrep` so there is ZERO audio
  /// start delay when the 3-2-1 countdown finishes.
  ///
  /// Strictly skips pre-buffering any clip that fails `isBeatMatchingLiveScript`,
  /// preserves `AndroidAudioFocus.none`, and NEVER starts playback during prep.
  Future<void> prebufferSceneDialogue({
    required String? sceneId,
    String? expectedCoStarSpeakerOrKey,
    String? expectedCoStarText,
    String? expectedCoStarTextHash,
    String? expectedCurveballText,
  }) async {
    if (_isDisposed) return;
    final String normalizedId = normalizeSceneId(sceneId);
    if (_isPrebuffering && _prebufferedSceneId == normalizedId) return;
    _isPrebuffering = true;
    try {
      await ensureManifestLoaded();
      if (_isDisposed) return;
      await _ensureNonFocusStealingAudioContext();
      if (_isDisposed) return;

      final bool isCatalogScene =
          normalizedId.startsWith('s1_e') || normalizedId.startsWith('qp_');
      final DialogueClipSpec? rawOpening = resolveCoStarOpeningLine(
        sceneId,
        allowUniversalFallback: !isCatalogScene,
      );
      final DialogueClipSpec? openingSpec = (rawOpening != null &&
              isBeatMatchingLiveScript(
                beat: rawOpening,
                expectedSceneId: normalizedId,
                expectedTriggerAt: 'before_player_line_1',
                expectedSpeakerOrKey: expectedCoStarSpeakerOrKey,
                expectedText: expectedCoStarText,
                expectedTextHash: expectedCoStarTextHash,
              ))
          ? rawOpening
          : null;

      final DialogueClipSpec? rawCurveball = resolveCurveballIntercom(
        sceneId,
        allowUniversalFallback: !isCatalogScene,
      );
      final DialogueClipSpec? curveballSpec = (rawCurveball != null &&
              isBeatMatchingLiveScript(
                beat: rawCurveball,
                expectedSceneId: normalizedId,
                expectedTriggerAt: 'curveball_15s',
                expectedSpeakerOrKey: 'director',
                expectedText: expectedCurveballText,
              ))
          ? rawCurveball
          : null;

      for (final spec in <DialogueClipSpec?>[openingSpec, curveballSpec]) {
        if (spec == null || _isDisposed) continue;
        final String fullAssetKey =
            spec.audioplayersAssetPath.startsWith('assets/')
                ? spec.audioplayersAssetPath
                : 'assets/${spec.audioplayersAssetPath}';
        try {
          await rootBundle.load(fullAssetKey);
        } catch (_) {}
      }

      final player = _dialoguePlayer;
      if (player != null &&
          openingSpec != null &&
          !_isDisposed &&
          !isAnyDialoguePlaying &&
          (canPlayStageDialogue == null || !canPlayStageDialogue!())) {
        try {
          await player.setReleaseMode(ReleaseMode.stop);
          await player.setVolume(0.0);
          await player.setSource(
            AssetSource(openingSpec.audioplayersAssetPath),
          );
          _prebufferedSceneId = normalizedId;
          _prebufferedAssetPath = openingSpec.audioplayersAssetPath;
        } catch (_) {
          _prebufferedAssetPath = null;
        }
      } else {
        _prebufferedSceneId = null;
        _prebufferedAssetPath = null;
      }
    } finally {
      _isPrebuffering = false;
      _safeNotifyListeners();
    }
  }

  /// Plays (or stops if already playing) the Director Briefing MP3 strictly
  /// inside `SoundstagePhase.scriptPrep` when the user explicitly taps
  /// `"HEAR DIRECTOR BRIEFING"`.
  Future<void> togglePrepBriefing({
    required String? sceneId,
    String fallbackSpeaker = 'THE AUTEUR DIRECTOR',
    String fallbackLine = '',
    String? expectedText,
    String? expectedTextHash,
  }) async {
    if (_isDisposed) return;
    if (_isDirectorBriefingPlaying) {
      await stopAllDialogue();
      return;
    }
    if (canPlayPrepBriefing != null && !canPlayPrepBriefing!()) {
      return;
    }
    await ensureManifestLoaded();
    if (_isDisposed ||
        (canPlayPrepBriefing != null && !canPlayPrepBriefing!())) {
      return;
    }

    final String normalizedId = normalizeSceneId(sceneId);
    final bool isCatalogScene =
        normalizedId.startsWith('s1_e') || normalizedId.startsWith('qp_');
    final DialogueClipSpec? spec = resolvePrepBriefing(
      sceneId,
      allowUniversalFallback: !isCatalogScene,
    );
    final String liveText = stripStageCues(
      (expectedText != null && expectedText.trim().isNotEmpty)
          ? expectedText
          : fallbackLine,
    );
    final String liveSpeaker = resolveSpeakerDisplayName(
      fallbackSpeaker,
      fallbackVoiceKey: 'director',
    );

    if (spec == null) {
      SoundstageAudioController.instance.playClickSfx();
      return;
    }

    final bool matchesLive = isBeatMatchingLiveScript(
      beat: spec,
      expectedSceneId: normalizedId,
      expectedTriggerAt: 'prep_intro',
      expectedSpeakerOrKey: 'director',
      expectedText: liveText.isNotEmpty ? liveText : null,
      expectedTextHash: expectedTextHash,
    );

    if (!matchesLive) {
      debugPrint(
        'SinglePlayerDialogueDirector: suppressed mismatched prep_intro MP3 '
        'beatId=${spec.beatId} scene=$normalizedId '
        '(manifestSpeaker=${spec.speakerName}, liveSpeaker=$liveSpeaker)',
      );
      SoundstageAudioController.instance.playClickSfx();
      _activeSpeakerName = liveSpeaker;
      _activeSpeakerVoiceKey = 'director';
      _activeSpokenLine = liveText;
      _safeNotifyListeners();
      return;
    }

    final int gen = ++_playbackGeneration;
    _isDirectorBriefingPlaying = true;
    _activeSpeakerName = liveSpeaker;
    _activeSpeakerVoiceKey = 'director';
    _activeSpokenLine = liveText.isNotEmpty ? liveText : spec.lineText;
    _safeNotifyListeners();

    await _playClipAndAwait(spec, generation: gen);

    if (_isDisposed || gen != _playbackGeneration) return;
    _isDirectorBriefingPlaying = false;
    _safeNotifyListeners();
  }

  /// Strict Area Lock: Soundstage `prep_intro` and `before_player_line_1` MP3s
  /// MUST NEVER play inside `StoryCutsceneScreen`. This method stops any active
  /// dialogue cleanly and returns without emitting Soundstage audio bleed.
  Future<void> playCutsceneBeatAudio({
    required String sceneId,
    required int beatIndex,
    required bool muted,
  }) async {
    await stopAllDialogue();
  }

  /// Tappable Beat 1 (`scriptPrep`) Co-Star preview: plays (or stops if active)
  /// the pre-buffered Co-Star opening line MP3 strictly inside `scriptPrep`,
  /// preserving `AndroidAudioFocus.none` and stopping cleanly before rolling.
  Future<void> previewCoStarLineInPrep({
    required String? sceneId,
    String? fallbackSpeakerName,
    String? fallbackSpokenLine,
    String? expectedSpeakerOrKey,
    String? expectedText,
    String? expectedTextHash,
  }) async {
    if (_isDisposed) return;
    if (_isPrepCoStarPreviewPlaying) {
      await stopAllDialogue();
      return;
    }
    if (canPlayPrepBriefing != null && !canPlayPrepBriefing!()) return;
    await ensureManifestLoaded();
    if (_isDisposed ||
        (canPlayPrepBriefing != null && !canPlayPrepBriefing!())) {
      return;
    }

    final String normalizedId = normalizeSceneId(sceneId);
    final bool isCatalogScene =
        normalizedId.startsWith('s1_e') || normalizedId.startsWith('qp_');
    final DialogueClipSpec? spec = resolveCoStarOpeningLine(
      sceneId,
      allowUniversalFallback: !isCatalogScene,
    );
    final String liveSpeakerSource =
        (expectedSpeakerOrKey?.trim().isNotEmpty == true)
            ? expectedSpeakerOrKey!.trim()
            : (fallbackSpeakerName?.trim().isNotEmpty == true
                ? fallbackSpeakerName!.trim()
                : 'SCENE CO-STAR');
    final String liveVoiceKey = resolveVoiceKey(liveSpeakerSource);
    final String liveSpeakerDisplay = resolveSpeakerDisplayName(
      liveSpeakerSource,
      fallbackVoiceKey: liveVoiceKey,
    );
    final String liveSpokenText = stripStageCues(
      (expectedText?.trim().isNotEmpty == true)
          ? expectedText!.trim()
          : (fallbackSpokenLine?.trim() ?? ''),
    );

    if (spec == null ||
        !isBeatMatchingLiveScript(
          beat: spec,
          expectedSceneId: normalizedId,
          expectedTriggerAt: 'before_player_line_1',
          expectedSpeakerOrKey: liveSpeakerSource,
          expectedText: liveSpokenText.isNotEmpty ? liveSpokenText : null,
          expectedTextHash: expectedTextHash,
        )) {
      SoundstageAudioController.instance.playClickSfx();
      return;
    }

    final int gen = ++_playbackGeneration;
    _isPrepCoStarPreviewPlaying = true;
    _activeSpeakerName = liveSpeakerDisplay;
    _activeSpeakerVoiceKey = liveVoiceKey;
    _activeSpokenLine =
        liveSpokenText.isNotEmpty ? liveSpokenText : spec.lineText;
    _safeNotifyListeners();

    await _playClipAndAwait(spec, generation: gen);

    if (_isDisposed || gen != _playbackGeneration) return;
    _isPrepCoStarPreviewPlaying = false;
    _safeNotifyListeners();
  }

  /// Half-Duplex Echo Guard for the Single-Player Co-Star / Rival opening line:
  /// plays ONLY inside `SoundstagePhase.rolling` after validating exact
  /// character voice + script content match. Uses speaker-adaptive echo-tail
  /// delay (`180ms` headphones/Bluetooth vs `240ms` built-in phone speaker)
  /// with warm-gold `GET READY…` status before handing off to the player.
  Future<void> playCoStarOpeningLineWithEchoGuard({
    required String? sceneId,
    required VoiceTeleprompterAligner aligner,
    String? fallbackSpeakerName,
    String? fallbackSpokenLine,
    String? expectedSpeakerOrKey,
    String? expectedText,
    String? expectedTextHash,
    int echoTailMs = _kAcousticEchoTailMs,
  }) async {
    final int safeEchoTailMs = echoTailMs.clamp(120, 400).toInt();
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;
    await ensureManifestLoaded();
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;

    final String normalizedId = normalizeSceneId(sceneId);
    final bool isCatalogScene =
        normalizedId.startsWith('s1_e') || normalizedId.startsWith('qp_');
    final DialogueClipSpec? spec = resolveCoStarOpeningLine(
      sceneId,
      allowUniversalFallback: !isCatalogScene,
    );

    final String liveSpeakerSource =
        (expectedSpeakerOrKey?.trim().isNotEmpty == true)
            ? expectedSpeakerOrKey!.trim()
            : (fallbackSpeakerName?.trim().isNotEmpty == true
                ? fallbackSpeakerName!.trim()
                : 'SCENE CO-STAR');
    final String liveVoiceKey = resolveVoiceKey(liveSpeakerSource);
    final String liveSpeakerDisplay = resolveSpeakerDisplayName(
      liveSpeakerSource,
      fallbackVoiceKey: liveVoiceKey,
    );
    final String liveSpokenText = stripStageCues(
      (expectedText?.trim().isNotEmpty == true)
          ? expectedText!.trim()
          : (fallbackSpokenLine?.trim() ?? ''),
    );

    final bool hasMatchingAudio = spec != null &&
        isBeatMatchingLiveScript(
          beat: spec,
          expectedSceneId: normalizedId,
          expectedTriggerAt: 'before_player_line_1',
          expectedSpeakerOrKey: liveSpeakerSource,
          expectedText: liveSpokenText.isNotEmpty ? liveSpokenText : null,
          expectedTextHash: expectedTextHash,
        );

    if (spec != null && !hasMatchingAudio) {
      debugPrint(
        'SinglePlayerDialogueDirector: suppressed mismatched Co-Star MP3 '
        'beatId=${spec.beatId} scene=$normalizedId '
        '(manifestSpeaker=${spec.speakerName}[${spec.resolvedVoiceKey}], '
        'expected=$liveSpeakerDisplay[$liveVoiceKey])',
      );
    }

    if (!hasMatchingAudio) {
      // Never play mismatched MP3 audio; show the accurate live Co-Star caption
      // cleanly if a live line exists, then hand the stage straight to the player.
      if (liveSpokenText.isEmpty) {
        await aligner.resumeAfterCoStarAudio();
        _triggerYourTurnBanner();
        return;
      }
      final int gen = ++_playbackGeneration;
      await aligner.pauseForCoStarAudio();
      if (_isDisposed ||
          gen != _playbackGeneration ||
          (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
        _isCoStarSpeaking = false;
        _safeNotifyListeners();
        return;
      }
      _isCoStarSpeaking = true;
      _isYourTurnCueVisible = false;
      _activeSpeakerName = liveSpeakerDisplay;
      _activeSpeakerVoiceKey = liveVoiceKey;
      _activeSpokenLine = liveSpokenText;
      _safeNotifyListeners();

      await _awaitSuppressedCaptionBeat(gen);
      if (_isDisposed ||
          gen != _playbackGeneration ||
          (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
        _isCoStarSpeaking = false;
        _safeNotifyListeners();
        return;
      }

      _isCoStarSpeaking = false;
      _isEchoGuardActive = true;
      _safeNotifyListeners();
      await Future<void>.delayed(Duration(milliseconds: safeEchoTailMs));
      if (_isDisposed ||
          gen != _playbackGeneration ||
          (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
        _isCoStarSpeaking = false;
        _isEchoGuardActive = false;
        _safeNotifyListeners();
        return;
      }

      _isEchoGuardActive = false;
      HapticFeedback.lightImpact();
      _triggerYourTurnBanner();
      await aligner.resumeAfterCoStarAudio();
      _safeNotifyListeners();
      return;
    }

    final int gen = ++_playbackGeneration;
    await aligner.pauseForCoStarAudio();
    if (_isDisposed ||
        gen != _playbackGeneration ||
        (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
      _isCoStarSpeaking = false;
      _isEchoGuardActive = false;
      _safeNotifyListeners();
      return;
    }

    _isCoStarSpeaking = true;
    _isEchoGuardActive = false;
    _isYourTurnCueVisible = false;
    _activeSpeakerName = liveSpeakerDisplay;
    _activeSpeakerVoiceKey = liveVoiceKey;
    _activeSpokenLine =
        liveSpokenText.isNotEmpty ? liveSpokenText : spec.lineText;
    _safeNotifyListeners();

    await _playClipAndAwait(spec, generation: gen);
    if (_isDisposed || gen != _playbackGeneration) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isCoStarSpeaking = false;
      _isEchoGuardActive = false;
      _safeNotifyListeners();
      return;
    }

    // Speaker-adaptive acoustic echo-tail guard (180ms headphones / 240ms phone speaker)
    // displaying calm warm-gold "GET READY…" pulse before handing mic to actor.
    _isCoStarSpeaking = false;
    _isEchoGuardActive = true;
    _safeNotifyListeners();
    await Future<void>.delayed(Duration(milliseconds: safeEchoTailMs));
    if (_isDisposed || gen != _playbackGeneration) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isCoStarSpeaking = false;
      _isEchoGuardActive = false;
      _safeNotifyListeners();
      return;
    }

    _isEchoGuardActive = false;
    HapticFeedback.lightImpact();
    _triggerYourTurnBanner();
    await aligner.resumeAfterCoStarAudio();
    _safeNotifyListeners();
  }

  /// Half-Duplex Echo Guard for the 15-second Improv Curveball Director Intercom.
  /// Fires AT MOST ONCE per take, strictly inside `SoundstagePhase.rolling`,
  /// NEVER while Co-Star speech is active, and validates content match before
  /// emitting MP3 audio.
  Future<void> playCurveballIntercomWithEchoGuard({
    required String? sceneId,
    required VoiceTeleprompterAligner aligner,
    String? fallbackLine,
    String? expectedText,
    String? expectedTextHash,
    int echoTailMs = _kAcousticEchoTailMs,
  }) async {
    final int safeEchoTailMs = echoTailMs.clamp(120, 400).toInt();
    if (_isDisposed) return;
    if (_curveballFiredForCurrentTake) return;
    if (_isCoStarSpeaking || _isIntercomSpeaking) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;

    await ensureManifestLoaded();
    if (_isDisposed ||
        _curveballFiredForCurrentTake ||
        _isCoStarSpeaking ||
        _isIntercomSpeaking) {
      return;
    }
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;

    _curveballFiredForCurrentTake = true;

    final String normalizedId = normalizeSceneId(sceneId);
    final bool isCatalogScene =
        normalizedId.startsWith('s1_e') || normalizedId.startsWith('qp_');
    final DialogueClipSpec? spec = resolveCurveballIntercom(
      sceneId,
      allowUniversalFallback: !isCatalogScene,
    );
    final String liveCurveballText = stripStageCues(
      (expectedText?.trim().isNotEmpty == true)
          ? expectedText!.trim()
          : (fallbackLine?.trim() ?? ''),
    );

    final bool hasMatchingAudio = spec != null &&
        isBeatMatchingLiveScript(
          beat: spec,
          expectedSceneId: normalizedId,
          expectedTriggerAt: 'curveball_15s',
          expectedSpeakerOrKey: 'director',
          expectedText: liveCurveballText.isNotEmpty ? liveCurveballText : null,
          expectedTextHash: expectedTextHash,
        );

    if (spec != null && !hasMatchingAudio) {
      debugPrint(
        'SinglePlayerDialogueDirector: suppressed mismatched curveball_15s MP3 '
        'beatId=${spec.beatId} scene=$normalizedId',
      );
    }

    if (!hasMatchingAudio) {
      // Mismatched or missing curveball MP3: show clean live Director Intercom
      // caption without playing wrong audio and keep the take uninterrupted.
      if (liveCurveballText.isEmpty) return;
      _activeSpeakerName = 'DIRECTOR INTERCOM';
      _activeSpeakerVoiceKey = 'director';
      _activeSpokenLine = liveCurveballText;
      _safeNotifyListeners();
      return;
    }

    final int gen = ++_playbackGeneration;
    await aligner.pauseForCoStarAudio();
    if (_isDisposed ||
        gen != _playbackGeneration ||
        (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
      _isIntercomSpeaking = false;
      _safeNotifyListeners();
      return;
    }

    _isIntercomSpeaking = true;
    _activeSpeakerName = 'DIRECTOR INTERCOM';
    _activeSpeakerVoiceKey = 'director';
    _activeSpokenLine =
        liveCurveballText.isNotEmpty ? liveCurveballText : spec.lineText;
    _safeNotifyListeners();

    await _playClipAndAwait(spec, generation: gen);
    if (_isDisposed || gen != _playbackGeneration) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isIntercomSpeaking = false;
      _safeNotifyListeners();
      return;
    }

    _isIntercomSpeaking = false;
    _isEchoGuardActive = true;
    _safeNotifyListeners();
    await Future<void>.delayed(Duration(milliseconds: safeEchoTailMs));
    if (_isDisposed || gen != _playbackGeneration) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isIntercomSpeaking = false;
      _isEchoGuardActive = false;
      _safeNotifyListeners();
      return;
    }

    _isEchoGuardActive = false;
    HapticFeedback.lightImpact();
    await aligner.resumeAfterCoStarAudio();
    _safeNotifyListeners();
  }

  /// 1-tap "SKIP LINE" action: stops playback immediately and resolves the awaiting
  /// echo-guard flow so the 180 ms buffer + player handoff runs cleanly.
  Future<void> skipActiveLine() async {
    HapticFeedback.selectionClick();
    _suppressedCaptionTimer?.cancel();
    _suppressedCaptionTimer = null;
    final player = _dialoguePlayer;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
    }
    _completeActivePlayback();
  }

  bool _isMusicDucked = false;

  /// Synchronously resets dialogue state, cancels pending timers/completers,
  /// invalidates any in-flight playback generation, and stops the native
  /// `AudioPlayer` cleanly. Call on phase transitions, `"SKIP LINE"`, `"CUT"`,
  /// `WidgetsBindingObserver` pause/background, and `dispose()`.
  Future<void> stopAllDialogue() async {
    _playbackGeneration += 1;
    _yourTurnBannerTimer?.cancel();
    _yourTurnBannerTimer = null;
    _suppressedCaptionTimer?.cancel();
    _suppressedCaptionTimer = null;
    _isCoStarSpeaking = false;
    _isDirectorBriefingPlaying = false;
    _isIntercomSpeaking = false;
    _isEchoGuardActive = false;
    _isPrepCoStarPreviewPlaying = false;
    _isYourTurnCueVisible = false;
    _completeActivePlayback();
    _safeNotifyListeners();

    final player = _dialoguePlayer;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
    }
    if (_isMusicDucked && SoundstageAudioController.hasInstance) {
      _isMusicDucked = false;
      await SoundstageAudioController.instance.setDialogueDucking(false);
    } else {
      _isMusicDucked = false;
    }
  }

  /// Backwards-compatible alias for `stopAllDialogue()`.
  Future<void> stopAll() => stopAllDialogue();

  Future<void> _awaitSuppressedCaptionBeat(int generation) async {
    _completeActivePlayback();
    final completer = Completer<void>();
    _activePlayCompleter = completer;
    _suppressedCaptionTimer?.cancel();
    _suppressedCaptionTimer = Timer(_kSuppressedCaptionDuration, () {
      if (!_isDisposed && generation == _playbackGeneration) {
        _completeActivePlayback();
      }
    });
    await completer.future;
    _suppressedCaptionTimer?.cancel();
    _suppressedCaptionTimer = null;
  }

  Future<void> _playClipAndAwait(
    DialogueClipSpec spec, {
    required int generation,
  }) async {
    final player = _dialoguePlayer;
    if (player == null) return;
    final double vol =
        SoundstageAudioController.instance.effectiveDialogueVolume;
    if (vol <= 0.005) return;

    await _ensureNonFocusStealingAudioContext();
    if (_isDisposed || generation != _playbackGeneration) return;
    _completeActivePlayback();
    final completer = Completer<void>();
    _activePlayCompleter = completer;

    if (SoundstageAudioController.hasInstance) {
      _isMusicDucked = true;
      await SoundstageAudioController.instance.setDialogueDucking(true);
    }
    try {
      if (_isDisposed || generation != _playbackGeneration) return;
      final bool isAlreadyPrebuffered =
          _prebufferedAssetPath == spec.audioplayersAssetPath &&
              !_isDirectorBriefingPlaying;
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(vol);
      if (isAlreadyPrebuffered) {
        _prebufferedAssetPath = null;
        try {
          await player.resume();
        } catch (_) {
          await player.stop();
          await player.play(AssetSource(spec.audioplayersAssetPath));
        }
      } else {
        _prebufferedAssetPath = null;
        await player.stop();
        await player.play(AssetSource(spec.audioplayersAssetPath));
      }
      await completer.future.timeout(
        _kMaxClipSafetyTimeout,
        onTimeout: () {},
      );
    } catch (e) {
      debugPrint(
        'SinglePlayerDialogueDirector playback skipped (${spec.audioplayersAssetPath}): $e',
      );
    } finally {
      _completeActivePlayback();
      if (_isMusicDucked && SoundstageAudioController.hasInstance) {
        _isMusicDucked = false;
        await SoundstageAudioController.instance.setDialogueDucking(false);
      } else {
        _isMusicDucked = false;
      }
    }
  }

  void _triggerYourTurnBanner() {
    _yourTurnBannerTimer?.cancel();
    _isYourTurnCueVisible = true;
    _safeNotifyListeners();
    _yourTurnBannerTimer = Timer(const Duration(milliseconds: 2400), () {
      if (!_isDisposed) {
        _isYourTurnCueVisible = false;
        _safeNotifyListeners();
      }
    });
  }

  void _completeActivePlayback() {
    final c = _activePlayCompleter;
    _activePlayCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _playbackGeneration += 1;
    _yourTurnBannerTimer?.cancel();
    _suppressedCaptionTimer?.cancel();
    _completeActivePlayback();
    unawaited(_completeSub?.cancel());
    final player = _dialoguePlayer;
    if (player != null) {
      if (SoundstageAudioController.hasInstance) {
        SoundstageAudioController.instance.unregisterAuxiliaryPlayer(player);
        if (_isMusicDucked) {
          _isMusicDucked = false;
          unawaited(
            SoundstageAudioController.instance.setDialogueDucking(false),
          );
        }
      }
      unawaited(player.dispose());
    }
    super.dispose();
  }
}
