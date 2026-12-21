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

  const DialogueClipSpec({
    required this.assetPath,
    required this.speakerName,
    required this.lineText,
    required this.cueType,
  });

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
/// for custom Writer's Room scenes). ZERO OS text-to-speech, ZERO procedural
/// audio synthesizers.
///
/// Implements the Half-Duplex Echo Guard during live Soundstage takes:
/// 1. Pauses `VoiceTeleprompterAligner` STT & freezes `deadAirSeconds` while a
///    Co-Star or Director Intercom `.mp3` plays.
/// 2. Smoothly ducks background zone music via `SoundstageAudioController`.
/// 3. Waits a crisp **180 ms acoustic echo-tail buffer** upon clip completion or
///    1-tap skip before firing `HapticFeedback.lightImpact()` and resuming STT.
class SinglePlayerDialogueDirector extends ChangeNotifier {
  static const String _kManifestAssetPath =
      'assets/audio/dialogue/dialogue_manifest.json';
  static const int _kAcousticEchoTailMs = 180;
  static const Duration _kMaxClipSafetyTimeout = Duration(seconds: 14);

  static bool _manifestAttempted = false;
  static Map<String, Map<String, DialogueClipSpec>> _sceneClipsById =
      <String, Map<String, DialogueClipSpec>>{};
  static Map<String, DialogueClipSpec> _universalCues =
      <String, DialogueClipSpec>{};

  final AudioPlayer? _dialoguePlayer;
  StreamSubscription<void>? _completeSub;
  Completer<void>? _activePlayCompleter;
  Timer? _yourTurnBannerTimer;

  bool _isLoaded = false;
  bool _isCoStarSpeaking = false;
  bool _isDirectorBriefingPlaying = false;
  bool _isIntercomSpeaking = false;
  bool _isYourTurnCueVisible = false;
  bool _isDisposed = false;

  String _activeSpeakerName = 'CO-STAR';
  String _activeSpokenLine = '';
  bool _audioContextConfigured = false;
  String? _prebufferedSceneId;
  String? _prebufferedAssetPath;
  bool _isPrebuffering = false;

  /// Optional phase guard supplied by the active Soundstage so Co-Star and
  /// Director Intercom lines NEVER start outside `SoundstagePhase.rolling`.
  bool Function()? canPlayStageDialogue;

  bool get isPrebuffering => _isPrebuffering;
  bool get isScenePrebuffered =>
      _prebufferedAssetPath != null && _prebufferedAssetPath!.isNotEmpty;
  String? get prebufferedSceneId => _prebufferedSceneId;

  bool get isLoaded => _isLoaded;
  bool get isCoStarSpeaking => _isCoStarSpeaking;
  bool get isDirectorBriefingPlaying => _isDirectorBriefingPlaying;
  bool get isIntercomSpeaking => _isIntercomSpeaking;
  bool get isAnyDialoguePlaying =>
      _isCoStarSpeaking || _isDirectorBriefingPlaying || _isIntercomSpeaking;
  bool get isYourTurnCueVisible => _isYourTurnCueVisible;
  String get activeSpeakerName => _activeSpeakerName;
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

    // Parse universalCues (supports `universalCues` or `universal_cues`)
    final dynamic rawUniversal = root['universalCues'] ?? root['universal_cues'];
    if (rawUniversal is Map) {
      rawUniversal.forEach((key, value) {
        final k = key.toString().trim();
        final spec = _parseClipEntry(
          cueKey: k,
          raw: value,
          defaultSpeaker: k.contains('curveball')
              ? 'DIRECTOR INTERCOM'
              : 'STUDIO DIRECTOR',
        );
        if (spec != null) {
          parsedUniversal[k] = spec;
        }
      });
    }

    // Parse scenes (supports Map<sceneId, {...}> or List<{id/sceneId, ...}>)
    final dynamic rawScenes = root['scenes'] ?? root['episodes'] ?? root['clips'];
    if (rawScenes is Map) {
      rawScenes.forEach((sceneKey, sceneVal) {
        final sid = sceneKey.toString().trim();
        if (sid.isEmpty || sceneVal is! Map) return;
        final cues = _parseSceneCueMap(Map<String, dynamic>.from(sceneVal));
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
        final cues = _parseSceneCueMap(map);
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
    Map<String, dynamic> map,
  ) {
    final cues = <String, DialogueClipSpec>{};
    final defaultSpeaker =
        (map['coStarName'] ?? map['co_star_name'] ?? map['speaker'] ?? 'CO-STAR')
            .toString()
            .trim();

    // Format A (live 106-asset podcast manifest): `beats: [{triggerAt, audioPath, speaker, text, ...}]`
    final dynamic rawBeats = map['beats'];
    if (rawBeats is List) {
      for (final dynamic item in rawBeats) {
        if (item is! Map) continue;
        final beat = Map<String, dynamic>.from(item);
        final String trigger =
            (beat['triggerAt'] ?? beat['trigger_at'] ?? beat['cueType'] ?? '')
                .toString()
                .trim();
        if (trigger.isEmpty) continue;
        final spec = _parseClipEntry(
          cueKey: trigger,
          raw: beat,
          defaultSpeaker: trigger == 'before_player_line_1'
              ? (defaultSpeaker.isNotEmpty ? defaultSpeaker : 'CO-STAR')
              : (trigger == 'curveball_15s'
                  ? 'DIRECTOR INTERCOM'
                  : 'STUDIO DIRECTOR'),
        );
        if (spec != null) {
          cues[trigger] = spec;
        }
      }
    }

    // Format B (legacy map keys): `cues` / `clips` / direct keys
    final dynamic nested = map['cues'] ?? map['clips'] ?? map;
    if (nested is Map) {
      final cueSource = Map<String, dynamic>.from(nested);
      for (final key in const <String>[
        'prep_intro',
        'before_player_line_1',
        'curveball_15s',
      ]) {
        if (cues.containsKey(key)) continue;
        if (cueSource.containsKey(key)) {
          final spec = _parseClipEntry(
            cueKey: key,
            raw: cueSource[key],
            defaultSpeaker: key == 'before_player_line_1'
                ? (defaultSpeaker.isNotEmpty ? defaultSpeaker : 'CO-STAR')
                : (key == 'curveball_15s'
                    ? 'DIRECTOR INTERCOM'
                    : 'STUDIO DIRECTOR'),
          );
          if (spec != null) {
            cues[key] = spec;
          }
        }
      }
    }
    return cues;
  }

  static DialogueClipSpec? _parseClipEntry({
    required String cueKey,
    required dynamic raw,
    required String defaultSpeaker,
  }) {
    if (raw is String && raw.trim().isNotEmpty) {
      return DialogueClipSpec(
        assetPath: raw.trim(),
        speakerName: defaultSpeaker,
        lineText: '',
        cueType: cueKey,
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
      return DialogueClipSpec(
        assetPath: path,
        speakerName: speaker.isEmpty ? defaultSpeaker : speaker,
        lineText: line,
        cueType: cueKey,
      );
    }
    return null;
  }

  /// Resolves a scene-specific clip or falls back cleanly to `universalCues`.
  DialogueClipSpec? resolveClip({
    required String? sceneId,
    required String cueKey,
    String? universalFallbackKey,
  }) {
    final normalized = (sceneId ?? '').trim().toLowerCase();
    if (normalized.isNotEmpty) {
      final Map<String, DialogueClipSpec>? direct = _sceneClipsById[normalized] ??
          (normalized.startsWith('story_')
              ? _sceneClipsById[normalized.substring('story_'.length)]
              : _sceneClipsById['story_$normalized']);
      if (direct != null && direct.containsKey(cueKey)) {
        return direct[cueKey];
      }
    }
    if (universalFallbackKey != null &&
        _universalCues.containsKey(universalFallbackKey)) {
      return _universalCues[universalFallbackKey];
    }
    return null;
  }

  DialogueClipSpec? resolveCoStarOpeningLine(String? sceneId) => resolveClip(
        sceneId: sceneId,
        cueKey: 'before_player_line_1',
        universalFallbackKey: 'action_generic',
      );

  DialogueClipSpec? resolvePrepBriefing(String? sceneId) => resolveClip(
        sceneId: sceneId,
        cueKey: 'prep_intro',
        universalFallbackKey: 'prep_generic',
      );

  DialogueClipSpec? resolveCurveballIntercom(String? sceneId) => resolveClip(
        sceneId: sceneId,
        cueKey: 'curveball_15s',
        universalFallbackKey: 'curveball_generic',
      );

  /// Pre-buffers the active scene's Co-Star & Director Intercom `.mp3` dialogue
  /// tracks during `SoundstagePhase.scriptPrep` so there is ZERO audio start
  /// delay when the 3-2-1 countdown finishes.
  ///
  /// Strictly preserves `AndroidAudioFocus.none` and NEVER starts playback
  /// during prep — audio playback remains locked to `SoundstagePhase.rolling`.
  Future<void> prebufferSceneDialogue({required String? sceneId}) async {
    if (_isDisposed) return;
    final String normalizedId = (sceneId ?? '').trim().toLowerCase();
    if (_isPrebuffering && _prebufferedSceneId == normalizedId) return;
    _isPrebuffering = true;
    try {
      await ensureManifestLoaded();
      if (_isDisposed) return;
      await _ensureNonFocusStealingAudioContext();
      if (_isDisposed) return;

      final DialogueClipSpec? openingSpec = resolveCoStarOpeningLine(sceneId);
      final DialogueClipSpec? curveballSpec = resolveCurveballIntercom(sceneId);

      // Warm Flutter asset bundle cache off the rolling critical path.
      for (final spec in <DialogueClipSpec?>[openingSpec, curveballSpec]) {
        if (spec == null || _isDisposed) continue;
        final String fullAssetKey = spec.audioplayersAssetPath.startsWith('assets/')
            ? spec.audioplayersAssetPath
            : 'assets/${spec.audioplayersAssetPath}';
        try {
          await rootBundle.load(fullAssetKey);
        } catch (_) {
          // Non-fatal if an optional custom/fallback MP3 isn't bundled.
        }
      }

      // Prepare the opening Co-Star MP3 source on the AudioPlayer at 0.0 volume
      // (paused/stopped — NEVER calling play() during Script Prep or Countdown).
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
      }
    } finally {
      _isPrebuffering = false;
      _safeNotifyListeners();
    }
  }

  /// Plays (or stops if already playing) the Director Briefing MP3 during Script Prep.
  Future<void> togglePrepBriefing({
    required String? sceneId,
    String fallbackSpeaker = 'STUDIO DIRECTOR',
    String fallbackLine = '',
  }) async {
    await ensureManifestLoaded();
    if (_isDirectorBriefingPlaying) {
      await stopAll();
      return;
    }
    final spec = resolvePrepBriefing(sceneId);
    if (spec == null) {
      SoundstageAudioController.instance.playClickSfx();
      return;
    }

    _isDirectorBriefingPlaying = true;
    _activeSpeakerName =
        spec.speakerName.isNotEmpty ? spec.speakerName : fallbackSpeaker;
    _activeSpokenLine =
        spec.lineText.isNotEmpty ? spec.lineText : fallbackLine;
    _safeNotifyListeners();

    await _playClipAndAwait(spec);

    _isDirectorBriefingPlaying = false;
    _safeNotifyListeners();
  }

  /// Plays the real podcast-mastered MP3 cue for a Story Mode cutscene dialogue beat
  /// (stopping cleanly if muted, skipped, or superseded by the next dialogue card).
  Future<void> playCutsceneBeatAudio({
    required String sceneId,
    required int beatIndex,
    required bool muted,
  }) async {
    await stopAll();
    if (muted || _isDisposed) return;
    await ensureManifestLoaded();
    if (_isDisposed) return;
    final DialogueClipSpec? spec = beatIndex == 0
        ? resolvePrepBriefing(sceneId)
        : (beatIndex == 1 ? resolveCoStarOpeningLine(sceneId) : null);
    if (spec == null) return;
    _isDirectorBriefingPlaying = true;
    _activeSpeakerName = spec.speakerName;
    _activeSpokenLine = spec.lineText;
    _safeNotifyListeners();
    await _playClipAndAwait(spec);
    if (_isDisposed) return;
    _isDirectorBriefingPlaying = false;
    _safeNotifyListeners();
  }

  /// Half-Duplex Echo Guard for the Single-Player Co-Star opening line:
  /// pauses STT + freezes dead-air -> plays `.mp3` -> waits 180ms echo tail ->
  /// fires `HapticFeedback.lightImpact()` -> flashes `"🎤 YOUR LINE — SPEAK NOW"`
  /// -> resumes live voice-synced teleprompter.
  Future<void> playCoStarOpeningLineWithEchoGuard({
    required String? sceneId,
    required VoiceTeleprompterAligner aligner,
    String? fallbackSpeakerName,
    String? fallbackSpokenLine,
  }) async {
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;
    await ensureManifestLoaded();
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;
    final spec = resolveCoStarOpeningLine(sceneId);
    if (spec == null) {
      // No pre-rendered opening MP3 mapped for this scene; hand stage to player immediately.
      await aligner.resumeAfterCoStarAudio();
      _triggerYourTurnBanner();
      return;
    }

    await aligner.pauseForCoStarAudio();
    if (_isDisposed ||
        (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
      _isCoStarSpeaking = false;
      _safeNotifyListeners();
      return;
    }
    _isCoStarSpeaking = true;
    _isYourTurnCueVisible = false;
    _activeSpeakerName = spec.speakerName.isNotEmpty
        ? spec.speakerName.toUpperCase()
        : (fallbackSpeakerName?.trim().isNotEmpty == true
            ? fallbackSpeakerName!.trim().toUpperCase()
            : 'CO-STAR');
    _activeSpokenLine = spec.lineText.isNotEmpty
        ? spec.lineText
        : (fallbackSpokenLine?.trim() ?? '');
    _safeNotifyListeners();

    await _playClipAndAwait(spec);
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isCoStarSpeaking = false;
      _safeNotifyListeners();
      return;
    }

    // 180 ms acoustic echo-tail buffer so speaker reverb never leaks into live mic.
    await Future<void>.delayed(
      const Duration(milliseconds: _kAcousticEchoTailMs),
    );
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isCoStarSpeaking = false;
      _safeNotifyListeners();
      return;
    }

    _isCoStarSpeaking = false;
    HapticFeedback.lightImpact();
    _triggerYourTurnBanner();
    await aligner.resumeAfterCoStarAudio();
    _safeNotifyListeners();
  }

  /// Half-Duplex Echo Guard for the 15-second Improv Curveball Director Intercom.
  Future<void> playCurveballIntercomWithEchoGuard({
    required String? sceneId,
    required VoiceTeleprompterAligner aligner,
    String? fallbackLine,
  }) async {
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;
    await ensureManifestLoaded();
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) return;
    final spec = resolveCurveballIntercom(sceneId);
    if (spec == null) return;

    await aligner.pauseForCoStarAudio();
    if (_isDisposed ||
        (canPlayStageDialogue != null && !canPlayStageDialogue!())) {
      _isIntercomSpeaking = false;
      _safeNotifyListeners();
      return;
    }
    _isIntercomSpeaking = true;
    _activeSpeakerName = spec.speakerName.isNotEmpty
        ? spec.speakerName.toUpperCase()
        : 'DIRECTOR INTERCOM';
    _activeSpokenLine =
        spec.lineText.isNotEmpty ? spec.lineText : (fallbackLine ?? '');
    _safeNotifyListeners();

    await _playClipAndAwait(spec);
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isIntercomSpeaking = false;
      _safeNotifyListeners();
      return;
    }

    await Future<void>.delayed(
      const Duration(milliseconds: _kAcousticEchoTailMs),
    );
    if (_isDisposed) return;
    if (canPlayStageDialogue != null && !canPlayStageDialogue!()) {
      _isIntercomSpeaking = false;
      _safeNotifyListeners();
      return;
    }

    _isIntercomSpeaking = false;
    HapticFeedback.lightImpact();
    await aligner.resumeAfterCoStarAudio();
    _safeNotifyListeners();
  }

  /// 1-tap "SKIP LINE" action: stops playback immediately and resolves the awaiting
  /// echo-guard flow so the 180 ms buffer + player handoff runs cleanly.
  Future<void> skipActiveLine() async {
    HapticFeedback.selectionClick();
    final player = _dialoguePlayer;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
    }
    _completeActivePlayback();
  }

  Future<void> stopAll() async {
    _yourTurnBannerTimer?.cancel();
    _yourTurnBannerTimer = null;
    final player = _dialoguePlayer;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
    }
    _completeActivePlayback();
    await SoundstageAudioController.instance.setDialogueDucking(false);
    _isCoStarSpeaking = false;
    _isDirectorBriefingPlaying = false;
    _isIntercomSpeaking = false;
    _isYourTurnCueVisible = false;
    _safeNotifyListeners();
  }

  Future<void> _playClipAndAwait(DialogueClipSpec spec) async {
    final player = _dialoguePlayer;
    if (player == null) return;
    final double vol = SoundstageAudioController.instance.effectiveDialogueVolume;
    if (vol <= 0.005) return;

    await _ensureNonFocusStealingAudioContext();
    _completeActivePlayback();
    final completer = Completer<void>();
    _activePlayCompleter = completer;

    await SoundstageAudioController.instance.setDialogueDucking(true);
    try {
      final bool isAlreadyPrebuffered =
          _prebufferedAssetPath == spec.audioplayersAssetPath &&
          !isDirectorBriefingPlaying;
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
      await SoundstageAudioController.instance.setDialogueDucking(false);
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
    _yourTurnBannerTimer?.cancel();
    _completeActivePlayback();
    unawaited(_completeSub?.cancel());
    final player = _dialoguePlayer;
    if (player != null) {
      SoundstageAudioController.instance.unregisterAuxiliaryPlayer(player);
      unawaited(SoundstageAudioController.instance.setDialogueDucking(false));
      unawaited(player.dispose());
    }
    super.dispose();
  }
}
