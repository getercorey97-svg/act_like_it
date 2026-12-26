import 'dart:async';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Soundstage musical zones for ACT LIKE IT.
///
/// Maps every screen to a real bundled `.mp3` soundtrack in `assets/audio/`
/// or strict silence during live recording, calibrations, and game setup.
enum SoundstageZone {
  premiereEntrance,
  castingSignUpSet,
  redCarpetDashboard,
  vipLounge,
  starDressingRoom,
  boxOfficeStore,
  afterHoursVault,
  lobbyHype,
  multiplayerLobby,
  greenRoomLobby,
  liveSoundstage,
}

/// Interactive sound effects powered exclusively by bundled `.mp3` assets in `assets/audio/`.
/// ZERO procedural synthesizers, ZERO PCM/WAV tone generators, ZERO audio editors.
enum SoundstageSfx {
  clapperSnap,
  velvetRopeWhoosh,
  paparazziShutterFlash,
  filmReelClick,
  vipDoorUnlock,
  dressingRoomVanity,
  oscarTrophyChime,
  vaultLockTurnClunk,
  countdownTick,
  curveballSiren,
  selectSweep,
  curtainSwish,
  crowdOvation,
  verdictFanfare,
  premiereStinger,
  transitionBrassHit,
  callSheetStamp,
  soundstageDoorThud,
}

/// Global studio audio controller (`lib/ui/soundstage_audio_controller.dart`).
///
/// Plays ONLY real bundled `.mp3` tracks from `assets/audio/`:
/// - Looping music (`_musicPlayer`):
///   * `assets/audio/dashboard_theme.mp3` (Main Dashboard / Sign-In)
///   * `assets/audio/lounge_theme.mp3` (Dressing Room / VIP Box Office / Speakeasy / Settings)
///   * `assets/audio/lobby_hype_theme.mp3` (Multiplayer Lobby / Pre-Match Hype)
/// - One-shot stingers (`_stingerPlayer`):
///   * `assets/audio/intro_theme.mp3`
///   * `assets/audio/premiere_stinger.mp3`
///   * `assets/audio/verdict_fanfare.mp3`
///   * `assets/audio/transition_brass_hit.mp3`
/// - Set / UI SFX (`_sfxPlayer`):
///   * `assets/audio/camclick.mp3`
///   * optional drop-in `assets/audio/paparazzi_flash.mp3` & `assets/audio/click_sfx.mp3`
///
/// Features smooth 400ms fade-out -> swap -> 400ms fade-in crossfades,
/// immediate silence on `silenceMusicForSetupOrGameRoom(isLiveSoundstage: true)`,
/// Web/iOS Safari AudioContext unlock on first tap, and safe `try/catch` fallbacks.
class SoundstageAudioController extends ChangeNotifier
    with WidgetsBindingObserver {
  SoundstageAudioController._internal() {
    WidgetsBinding.instance.addObserver(this);
  }

  static SoundstageAudioController? _instance;
  static bool get hasInstance => _instance != null;
  static SoundstageAudioController get instance =>
      _instance ??= SoundstageAudioController._internal();

  static const String _prefsMasterKey = 'soundstage_master_enabled_v2';
  static const String _prefsMusicKey = 'soundstage_music_enabled_v2';
  static const String _prefsPaparazziKey = 'soundstage_paparazzi_enabled_v2';
  static const String _prefsSfxKey = 'soundstage_sfx_enabled_v2';
  static const String _prefsClickSfxKey = 'soundstage_click_sfx_enabled_v2';
  static const String _prefsVolumeKey = 'soundstage_master_volume_v2';
  static const String _prefsMusicVolKey = 'soundstage_music_volume_v2';
  static const String _prefsSfxVolKey = 'soundstage_sfx_volume_v2';
  static const String _prefsCoStarVoiceVolKey =
      'soundstage_costar_voice_volume_v2';
  static const String _prefsBluetoothGuardKey =
      'soundstage_bluetooth_route_guard_v2';

  static const String _kIntroThemeAsset = 'audio/intro_theme.mp3';
  static const String _kDashboardThemeAsset = 'audio/dashboard_theme.mp3';
  static const String _kLoungeThemeAsset = 'audio/lounge_theme.mp3';
  static const String _kLobbyHypeThemeAsset = 'audio/lobby_hype_theme.mp3';
  static const String _kVerdictFanfareAsset = 'audio/verdict_fanfare.mp3';
  static const String _kPremiereStingerAsset = 'audio/premiere_stinger.mp3';
  static const String _kTransitionBrassHitAsset = 'audio/transition_brass_hit.mp3';
  static const String _kCamClickAsset = 'audio/camclick.mp3';
  static const String _kPaparazziFlashAsset = 'audio/paparazzi_flash.mp3';
  static const String _kClickSfxAsset = 'audio/click_sfx.mp3';

  AudioPlayer? _musicPlayer;
  AudioPlayer? _stingerPlayer;
  AudioPlayer? _sfxPlayer;
  AudioPlayer? _camClickPlayerA;
  AudioPlayer? _camClickPlayerB;
  bool _playersInitialized = false;
  final Set<AudioPlayer> _auxiliaryPlayers = <AudioPlayer>{};

  bool _ensurePlayers() {
    if (_playersInitialized && _musicPlayer != null) return true;
    try {
      _musicPlayer ??= AudioPlayer();
      _stingerPlayer ??= AudioPlayer();
      _sfxPlayer ??= AudioPlayer();
      _camClickPlayerA ??= AudioPlayer();
      _camClickPlayerB ??= AudioPlayer();
      _playersInitialized = true;
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  bool _initialized = false;
  bool _webAudioUnlocked = !kIsWeb;
  bool _masterEnabled = true;
  bool _musicEnabled = true;
  bool _paparazziEnabled = true;
  bool _sfxEnabled = true;
  bool _clickSfxEnabled = true;
  double _masterVolume = 0.72;
  double _musicVolume = 0.42;
  double _sfxVolume = 0.75;
  double _coStarVoiceVolume = 0.96;
  bool _bluetoothRouteGuardEnabled = true;

  SoundstageZone _activeZone = SoundstageZone.redCarpetDashboard;
  String? _currentMusicAsset;
  bool _musicPlaying = false;
  bool _isCrossfading = false;
  bool _isBackgrounded = false;
  bool _isDialogueDucked = false;
  bool _isLiveActingTakeActive = false;
  int _transitionToken = 0;

  Timer? _paparazziTimer;
  Timer? _lifecycleResumeTimer;
  bool _useAlternateCamPlayer = false;
  final math.Random _rng = math.Random();
  int _paparazziBurstCount = 0;

  /// Cache of asset byte-size validation (`>= 4096` bytes so 567-byte corrupt
  /// stubs never stall ExoPlayer/MediaPlayer or hijack audio focus).
  final Map<String, bool> _validAudioAssetCache = <String, bool>{};
  static const int _kMinValidMp3Bytes = 4096;

  /// Non-blocking notice emitted if an active phone call denies audio focus on resume.
  final ValueNotifier<String?> telephonyAudioNoticeNotifier =
      ValueNotifier<String?>(null);

  /// Optional visual flash callback synced to one-shot paparazzi shutter flashes.
  VoidCallback? onPaparazziFlashVisual;

  /// Registers external dialogue/cutscene players so [stopAllMusicAndSfx]
  /// silences every channel atomically before live camera or calibration.
  void registerAuxiliaryPlayer(AudioPlayer player) {
    _auxiliaryPlayers.add(player);
  }

  void unregisterAuxiliaryPlayer(AudioPlayer player) {
    _auxiliaryPlayers.remove(player);
  }

  bool get masterEnabled => _masterEnabled;
  bool get masterAudioEnabled => _masterEnabled;
  bool get musicEnabled => _musicEnabled;
  bool get paparazziEnabled => _paparazziEnabled;
  bool get sfxEnabled => _sfxEnabled;
  bool get clickSfxEnabled => _clickSfxEnabled;
  double get masterVolume => _masterVolume;
  double get musicVolume => _musicVolume;
  double get sfxVolume => _sfxVolume;
  double get coStarVoiceVolume => _coStarVoiceVolume;
  bool get bluetoothRouteGuardEnabled => _bluetoothRouteGuardEnabled;
  SoundstageZone get activeZone => _activeZone;
  bool get isMusicPlaying => _musicPlaying;
  bool get isSilentZoneActive => isSilentZone(_activeZone);
  bool get isLiveActingTakeActive => _isLiveActingTakeActive;
  int get paparazziBurstCount => _paparazziBurstCount;

  /// Marks whether a live acting take is actively recording so calibration lock
  /// cues can never fire or bleed into a live performance microphone capture.
  void setLiveActingTakeActive(bool active) {
    _isLiveActingTakeActive = active;
    if (active) {
      unawaited(stopAllMusicAndSfx(markSilentLiveStage: true));
    }
  }

  static bool isSilentZone(SoundstageZone zone) {
    return zone == SoundstageZone.greenRoomLobby ||
        zone == SoundstageZone.liveSoundstage;
  }

  static String? musicAssetForZone(SoundstageZone zone) {
    switch (zone) {
      case SoundstageZone.premiereEntrance:
      case SoundstageZone.castingSignUpSet:
      case SoundstageZone.redCarpetDashboard:
        return _kDashboardThemeAsset;
      case SoundstageZone.vipLounge:
      case SoundstageZone.starDressingRoom:
      case SoundstageZone.boxOfficeStore:
      case SoundstageZone.afterHoursVault:
        return _kLoungeThemeAsset;
      case SoundstageZone.lobbyHype:
      case SoundstageZone.multiplayerLobby:
        return _kLobbyHypeThemeAsset;
      case SoundstageZone.greenRoomLobby:
      case SoundstageZone.liveSoundstage:
        return null;
    }
  }

  static double defaultGainForZone(SoundstageZone zone) {
    switch (zone) {
      case SoundstageZone.redCarpetDashboard:
      case SoundstageZone.premiereEntrance:
      case SoundstageZone.castingSignUpSet:
        return 0.30;
      case SoundstageZone.vipLounge:
      case SoundstageZone.starDressingRoom:
      case SoundstageZone.boxOfficeStore:
      case SoundstageZone.afterHoursVault:
        return 0.28;
      case SoundstageZone.lobbyHype:
      case SoundstageZone.multiplayerLobby:
        return 0.32;
      case SoundstageZone.greenRoomLobby:
      case SoundstageZone.liveSoundstage:
        return 0.0;
    }
  }

  static String zoneTitle(SoundstageZone zone) {
    switch (zone) {
      case SoundstageZone.premiereEntrance:
        return 'Premiere Red Carpet';
      case SoundstageZone.castingSignUpSet:
        return 'Casting Call Entrance';
      case SoundstageZone.redCarpetDashboard:
        return 'Studio Main Stage';
      case SoundstageZone.vipLounge:
      case SoundstageZone.boxOfficeStore:
        return 'VIP Box Office Lounge';
      case SoundstageZone.starDressingRoom:
        return 'Star Dressing Room';
      case SoundstageZone.afterHoursVault:
        return 'Midnight Speakeasy Lounge';
      case SoundstageZone.lobbyHype:
      case SoundstageZone.multiplayerLobby:
        return 'Multiplayer Hype Lobby';
      case SoundstageZone.greenRoomLobby:
        return 'Green Room Setup (Silent)';
      case SoundstageZone.liveSoundstage:
        return 'Live Soundstage (Silent Mic)';
    }
  }

  static String zoneSubtitle(SoundstageZone zone) {
    switch (zone) {
      case SoundstageZone.premiereEntrance:
      case SoundstageZone.castingSignUpSet:
      case SoundstageZone.redCarpetDashboard:
        return 'dashboard_theme.mp3 · Studio Brass Loop';
      case SoundstageZone.vipLounge:
      case SoundstageZone.starDressingRoom:
      case SoundstageZone.boxOfficeStore:
      case SoundstageZone.afterHoursVault:
        return 'lounge_theme.mp3 · Velvet Jazz Loop';
      case SoundstageZone.lobbyHype:
      case SoundstageZone.multiplayerLobby:
        return 'lobby_hype_theme.mp3 · Showtime Hype Loop';
      case SoundstageZone.greenRoomLobby:
      case SoundstageZone.liveSoundstage:
        return 'Background music silenced for clean live audio capture';
    }
  }

  double get _effectiveMusicTargetVolume {
    if (!_masterEnabled || !_musicEnabled || isSilentZone(_activeZone)) {
      return 0.0;
    }
    final double zoneBase = defaultGainForZone(_activeZone);
    final double duckFactor = _isDialogueDucked ? 0.22 : 1.0;
    final double scaled =
        zoneBase * (_masterVolume / 0.72) * (_musicVolume / 0.42) * duckFactor;
    return scaled.clamp(0.0, 1.0).toDouble();
  }

  double get _effectiveSfxVolume {
    if (!_masterEnabled || !_sfxEnabled) return 0.0;
    return (_masterVolume * _sfxVolume).clamp(0.0, 1.0).toDouble();
  }

  double get _effectivePaparazziVolume {
    if (!_masterEnabled || !_paparazziEnabled || !_sfxEnabled) return 0.0;
    return (_masterVolume * _sfxVolume * 0.52).clamp(0.0, 1.0).toDouble();
  }

  /// Target playback gain for Single-Player podcast-mastered Co-Star & Director MP3s.
  double get effectiveDialogueVolume {
    if (!_masterEnabled) return 0.0;
    return (_masterVolume * _coStarVoiceVolume).clamp(0.0, 1.0).toDouble();
  }

  /// Smoothly ducks looping background music while podcast-grade dialogue MP3s speak,
  /// then restores volume cleanly upon completion.
  Future<void> setDialogueDucking(bool ducked) async {
    if (_isDialogueDucked == ducked) return;
    _isDialogueDucked = ducked;
    if (!_playersInitialized || _musicPlayer == null) return;
    if (_musicPlaying && !isSilentZone(_activeZone)) {
      final int myToken = ++_transitionToken;
      final double currentApprox = ducked
          ? (_effectiveMusicTargetVolume / 0.22).clamp(0.0, 1.0).toDouble()
          : (_effectiveMusicTargetVolume * 0.22).clamp(0.0, 1.0).toDouble();
      await _fadeMusicVolume(
        from: currentApprox,
        to: _effectiveMusicTargetVolume,
        durationMs: 180,
        token: myToken,
      );
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _masterEnabled = prefs.getBool(_prefsMasterKey) ?? true;
      _musicEnabled = prefs.getBool(_prefsMusicKey) ?? true;
      _paparazziEnabled = prefs.getBool(_prefsPaparazziKey) ?? true;
      _sfxEnabled = prefs.getBool(_prefsSfxKey) ?? true;
      _clickSfxEnabled = prefs.getBool(_prefsClickSfxKey) ?? true;
      _masterVolume =
          (prefs.getDouble(_prefsVolumeKey) ?? 0.72).clamp(0.0, 1.0).toDouble();
      _musicVolume =
          (prefs.getDouble(_prefsMusicVolKey) ?? 0.42).clamp(0.0, 1.0).toDouble();
      _sfxVolume =
          (prefs.getDouble(_prefsSfxVolKey) ?? 0.75).clamp(0.0, 1.0).toDouble();
      _coStarVoiceVolume = (prefs.getDouble(_prefsCoStarVoiceVolKey) ?? 0.96)
          .clamp(0.0, 1.0)
          .toDouble();
      _bluetoothRouteGuardEnabled =
          prefs.getBool(_prefsBluetoothGuardKey) ?? true;
    } catch (_) {}

    if (_ensurePlayers()) {
      try {
        await AudioPlayer.global.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: false,
              stayAwake: false,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.game,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const <AVAudioSessionOptions>{
                AVAudioSessionOptions.mixWithOthers,
              },
            ),
          ),
        );
      } catch (_) {}

      try {
        await _musicPlayer?.setReleaseMode(ReleaseMode.loop);
        await _stingerPlayer?.setReleaseMode(ReleaseMode.stop);
        await _sfxPlayer?.setReleaseMode(ReleaseMode.stop);
        await _camClickPlayerA?.setReleaseMode(ReleaseMode.stop);
        await _camClickPlayerB?.setReleaseMode(ReleaseMode.stop);
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Safely unlocks Web/iOS Safari AudioContext on the first user gesture and resumes
  /// the active zone's music track if music is enabled.
  void notifyUserGestureUnlocked() {
    if (_webAudioUnlocked) return;
    _webAudioUnlocked = true;
    if (_masterEnabled &&
        _musicEnabled &&
        !isSilentZone(_activeZone) &&
        !_musicPlaying &&
        !_isBackgrounded) {
      unawaited(enterZone(_activeZone, forceRestart: true));
    }
  }

  Future<void> enterZone(
    SoundstageZone zone, {
    bool forceRestart = false,
  }) async {
    await initialize();
    final bool zoneChanged = _activeZone != zone;
    _activeZone = zone;

    if (isSilentZone(zone)) {
      await _stopMusicImmediately();
      _stopPaparazziLoop();
      notifyListeners();
      return;
    }

    if (!_masterEnabled || !_musicEnabled || _isBackgrounded) {
      await _stopMusicImmediately();
      _syncPaparazziLoop();
      notifyListeners();
      return;
    }

    final targetAsset = musicAssetForZone(zone);
    if (targetAsset == null) {
      await _stopMusicImmediately();
      notifyListeners();
      return;
    }

    if (!forceRestart &&
        !zoneChanged &&
        _musicPlaying &&
        _currentMusicAsset == targetAsset) {
      await _applyMusicVolume(_effectiveMusicTargetVolume);
      _syncPaparazziLoop();
      notifyListeners();
      return;
    }

    if (!forceRestart && _musicPlaying && _currentMusicAsset == targetAsset) {
      await _applyMusicVolume(_effectiveMusicTargetVolume);
      _syncPaparazziLoop();
      notifyListeners();
      return;
    }

    await _crossfadeToMusicAsset(targetAsset);
    _syncPaparazziLoop();
    notifyListeners();
  }

  /// Verifies that an audio asset exists in the bundle and contains real
  /// decoded audio frames (`>= 4096` bytes), preventing 567-byte placeholder
  /// stubs from throwing MediaPlayer decode errors or stalling audio focus.
  Future<bool> _isValidAudioAsset(String assetRelativePath) async {
    final cached = _validAudioAssetCache[assetRelativePath];
    if (cached != null) return cached;
    try {
      final ByteData data = await rootBundle.load('assets/$assetRelativePath');
      final bool valid = data.lengthInBytes >= _kMinValidMp3Bytes;
      _validAudioAssetCache[assetRelativePath] = valid;
      return valid;
    } catch (_) {
      _validAudioAssetCache[assetRelativePath] = false;
      return false;
    }
  }

  /// Resolves a verified looping BGM asset. If a lounge/lobby theme is missing
  /// or a `< 4KB` stub, falls back cleanly to `dashboard_theme.mp3` — NEVER to
  /// an SFX, stinger, or procedural synth.
  Future<String?> _resolveValidMusicAsset(String requestedAsset) async {
    if (await _isValidAudioAsset(requestedAsset)) {
      return requestedAsset;
    }
    if (requestedAsset != _kDashboardThemeAsset &&
        await _isValidAudioAsset(_kDashboardThemeAsset)) {
      return _kDashboardThemeAsset;
    }
    return null;
  }

  /// Smooth 400ms fade-out -> track swap -> 400ms fade-in crossfade between looping themes.
  Future<void> _crossfadeToMusicAsset(String targetAsset) async {
    if (!_ensurePlayers()) {
      _musicPlaying = false;
      return;
    }
    final AudioPlayer? music = _musicPlayer;
    if (music == null) {
      _musicPlaying = false;
      return;
    }
    final String? resolvedAsset = await _resolveValidMusicAsset(targetAsset);
    if (resolvedAsset == null) {
      _musicPlaying = false;
      return;
    }
    final int myToken = ++_transitionToken;
    _isCrossfading = true;
    try {
      if (_musicPlaying) {
        final double startVol = _effectiveMusicTargetVolume;
        await _fadeMusicVolume(
          from: startVol,
          to: 0.0,
          durationMs: 400,
          token: myToken,
        );
        if (myToken != _transitionToken) return;
        try {
          await music.stop().timeout(const Duration(seconds: 2));
        } catch (_) {}
      }

      if (myToken != _transitionToken ||
          !_masterEnabled ||
          !_musicEnabled ||
          _isBackgrounded ||
          isSilentZone(_activeZone)) {
        _musicPlaying = false;
        return;
      }

      await music.setReleaseMode(ReleaseMode.loop);
      await music.setVolume(0.0);
      await music
          .play(AssetSource(resolvedAsset))
          .timeout(const Duration(seconds: 2));
      _currentMusicAsset = resolvedAsset;
      _musicPlaying = true;
      telephonyAudioNoticeNotifier.value = null;

      final double targetVol = _effectiveMusicTargetVolume;
      await _fadeMusicVolume(
        from: 0.0,
        to: targetVol,
        durationMs: 400,
        token: myToken,
      );
    } catch (e) {
      debugPrint(
        'SoundstageAudioController music playback fallback ($resolvedAsset): $e',
      );
      _musicPlaying = false;
    } finally {
      if (myToken == _transitionToken) {
        _isCrossfading = false;
      }
    }
  }

  Future<void> _fadeMusicVolume({
    required double from,
    required double to,
    required int durationMs,
    required int token,
  }) async {
    const int steps = 8;
    final int stepMs = math.max(16, (durationMs / steps).round());
    for (int i = 1; i <= steps; i++) {
      if (token != _transitionToken) return;
      final double t = i / steps;
      final double vol = (from + ((to - from) * t)).clamp(0.0, 1.0).toDouble();
      await _applyMusicVolume(vol);
      await Future<void>.delayed(Duration(milliseconds: stepMs));
    }
  }

  Future<void> _applyMusicVolume(double volume) async {
    final AudioPlayer? music = _musicPlayer;
    if (music == null) return;
    try {
      await music.setVolume(volume.clamp(0.0, 1.0).toDouble());
    } catch (_) {}
  }

  Future<void> _stopMusicImmediately() async {
    _transitionToken++;
    _musicPlaying = false;
    _isCrossfading = false;
    final AudioPlayer? music = _musicPlayer;
    if (music == null) return;
    try {
      await music.stop();
    } catch (_) {}
  }

  /// Immediately stops all one-shot SFX, stingers, and shutter players without
  /// touching looping zone BGM. Called automatically by [SoundstageRouteAudioObserver]
  /// on every route push/pop/replace so no SFX ever bleeds across screens.
  Future<void> stopActiveSfx() async {
    _stopPaparazziLoop();
    final List<AudioPlayer> sfxPlayers = <AudioPlayer>[
      if (_stingerPlayer != null) _stingerPlayer!,
      if (_sfxPlayer != null) _sfxPlayer!,
      if (_camClickPlayerA != null) _camClickPlayerA!,
      if (_camClickPlayerB != null) _camClickPlayerB!,
    ];
    for (final player in sfxPlayers) {
      try {
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setVolume(0.0);
        await player.stop();
      } catch (_) {}
    }
  }

  Future<void> _stopAndMuteAllNonMusicPlayers() async {
    _stopPaparazziLoop();
    final List<AudioPlayer> activePlayers = <AudioPlayer>[
      if (_stingerPlayer != null) _stingerPlayer!,
      if (_sfxPlayer != null) _sfxPlayer!,
      if (_camClickPlayerA != null) _camClickPlayerA!,
      if (_camClickPlayerB != null) _camClickPlayerB!,
      ..._auxiliaryPlayers,
    ];
    for (final player in activePlayers) {
      try {
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setVolume(0.0);
        await player.stop();
      } catch (_) {}
    }
  }

  /// Hard-mute gate: stops & zeroes volume on EVERY music, stinger, SFX,
  /// paparazzi shutter, and registered auxiliary dialogue player atomically.
  /// Must be awaited before 3-2-1 clapperboards, live mic captures, and
  /// Voice/Face calibrations to guarantee zero audio bleed.
  Future<void> stopAllMusicAndSfx({
    bool markSilentLiveStage = false,
  }) async {
    _activeZone = markSilentLiveStage
        ? SoundstageZone.liveSoundstage
        : SoundstageZone.greenRoomLobby;
    _transitionToken++;
    _musicPlaying = false;
    _isCrossfading = false;
    _isDialogueDucked = false;
    _stopPaparazziLoop();
    final AudioPlayer? music = _musicPlayer;
    if (music != null) {
      try {
        await music.setVolume(0.0);
        await music.stop();
      } catch (_) {}
    }
    await _stopAndMuteAllNonMusicPlayers();
    notifyListeners();
  }

  /// Immediately silences looping music, paparazzi shutters, stingers, and
  /// auxiliary audio for live mic capture, calibrations, room setup, or
  /// full-audio Story Mode cutscenes.
  Future<void> silenceMusicForSetupOrGameRoom({
    bool isLiveSoundstage = false,
  }) async {
    await stopAllMusicAndSfx(markSilentLiveStage: isLiveSoundstage);
  }

  Future<void> pauseAllForBackgroundOrVideo() async {
    _transitionToken++;
    _musicPlaying = false;
    _stopPaparazziLoop();
    final AudioPlayer? music = _musicPlayer;
    if (music != null) {
      try {
        await music.setVolume(0.0);
        await music.pause();
      } catch (_) {}
    }
    await _stopAndMuteAllNonMusicPlayers();
    notifyListeners();
  }

  /// Plays the dedicated intro music (`assets/audio/intro_theme.mp3`).
  Future<void> playIntroTheme() async {
    await initialize();
    if (!_masterEnabled || !_musicEnabled) return;
    if (!_ensurePlayers()) return;
    final AudioPlayer? stinger = _stingerPlayer;
    if (stinger == null) return;
    await _stopMusicImmediately();
    try {
      await stinger.stop();
      await stinger.setReleaseMode(ReleaseMode.stop);
      final double vol = (_masterVolume * 0.65).clamp(0.0, 1.0).toDouble();
      await stinger.setVolume(vol);
      await stinger.play(AssetSource(_kIntroThemeAsset));
    } catch (e) {
      debugPrint('Intro theme fallback: $e');
    }
  }

  /// Smoothly fades out `intro_theme.mp3` over `durationMs` (default 300ms).
  Future<void> fadeOutIntroTheme({int durationMs = 300}) async {
    final AudioPlayer? stinger = _stingerPlayer;
    if (stinger == null) return;
    try {
      final double startVol = (_masterVolume * 0.65).clamp(0.0, 1.0).toDouble();
      const int steps = 6;
      final int stepMs = math.max(16, (durationMs / steps).round());
      for (int i = 1; i <= steps; i++) {
        final double vol =
            (startVol * (1.0 - (i / steps))).clamp(0.0, 1.0).toDouble();
        await stinger.setVolume(vol);
        await Future<void>.delayed(Duration(milliseconds: stepMs));
      }
      await stinger.stop();
    } catch (_) {}
  }

  /// Plays a real bundled one-shot stinger asset via `_stingerPlayer`.
  /// Strictly enforces `ReleaseMode.stop` and validates asset length (`>= 4KB`).
  Future<void> _playStingerAsset(
    String assetPath, {
    double volumeMultiplier = 0.78,
  }) async {
    await initialize();
    notifyUserGestureUnlocked();
    if (_isBackgrounded) return;
    final double vol =
        (_effectiveSfxVolume * volumeMultiplier).clamp(0.0, 1.0).toDouble();
    if (vol <= 0.005) return;
    if (!await _isValidAudioAsset(assetPath)) return;
    if (!_ensurePlayers()) return;
    final AudioPlayer? stinger = _stingerPlayer;
    if (stinger == null) return;
    try {
      await stinger.stop();
      await stinger.setReleaseMode(ReleaseMode.stop);
      await stinger.setVolume(vol);
      await stinger.play(AssetSource(assetPath));
    } catch (e) {
      debugPrint('Stinger fallback ($assetPath): $e');
    }
  }

  /// Plays a real bundled short SFX asset via `_sfxPlayer`.
  /// Strictly enforces `ReleaseMode.stop` and NEVER falls back to the 6.48s
  /// `camclick.mp3` drumroll asset.
  Future<void> _playSfxAsset(
    String primaryAsset, {
    String? fallbackAsset,
    double volumeMultiplier = 0.72,
    bool bypassSfxToggle = false,
  }) async {
    await initialize();
    notifyUserGestureUnlocked();
    if (_isBackgrounded) return;
    final double baseVol = bypassSfxToggle
        ? (_masterEnabled ? (_masterVolume * _sfxVolume) : 0.0)
        : _effectiveSfxVolume;
    final double vol = (baseVol * volumeMultiplier).clamp(0.0, 1.0).toDouble();
    if (vol <= 0.005) return;

    String? resolvedAsset;
    if (primaryAsset != _kCamClickAsset &&
        await _isValidAudioAsset(primaryAsset)) {
      resolvedAsset = primaryAsset;
    } else if (fallbackAsset != null &&
        fallbackAsset != _kCamClickAsset &&
        fallbackAsset != primaryAsset &&
        await _isValidAudioAsset(fallbackAsset)) {
      resolvedAsset = fallbackAsset;
    }
    if (resolvedAsset == null) return;

    if (!_ensurePlayers()) return;
    final AudioPlayer? sfx = _sfxPlayer;
    if (sfx == null) return;
    try {
      await sfx.stop();
      await sfx.setReleaseMode(ReleaseMode.stop);
      await sfx.setVolume(vol);
      await sfx.play(AssetSource(resolvedAsset));
    } catch (_) {}
  }

  Future<void> playPremiereStinger() async {
    await _playStingerAsset(_kPremiereStingerAsset, volumeMultiplier: 0.85);
  }

  Future<void> playTransitionBrassHit() async {
    await _playStingerAsset(_kTransitionBrassHitAsset, volumeMultiplier: 0.76);
  }

  Future<void> playVerdictFanfare() async {
    await _playStingerAsset(_kVerdictFanfareAsset, volumeMultiplier: 0.88);
  }

  /// Plays crisp bundled UI click SFX (`click_sfx.mp3`) or clean haptic tick
  /// if no short click MP3 is bundled (never falls back to 6.48s `camclick.mp3`).
  Future<void> playClickSfx() async {
    await initialize();
    notifyUserGestureUnlocked();
    if (!_masterEnabled || !_clickSfxEnabled) return;
    await _playSfxAsset(
      _kClickSfxAsset,
      volumeMultiplier: 0.52,
      bypassSfxToggle: true,
    );
  }

  /// Distinct Calibration Audio Cue #1 — Face Capture Lock:
  /// Emits a medium haptic tick plus a verified short lock chime if present.
  /// Strictly blocked during live acting takes.
  Future<void> playCalibrationFaceLocked() async {
    await initialize();
    notifyUserGestureUnlocked();
    if (_isLiveActingTakeActive || _isBackgrounded) return;
    HapticFeedback.mediumImpact();
    if (!_masterEnabled || !_sfxEnabled) return;
    await _playSfxAsset(
      _kClickSfxAsset,
      volumeMultiplier: 0.45,
    );
  }

  /// Distinct Calibration Audio Cue #2 — Voice Capture Lock:
  /// Emits a heavy haptic pulse plus a verified stinger if present.
  /// Strictly blocked during live acting takes.
  Future<void> playCalibrationVoiceLocked() async {
    await initialize();
    notifyUserGestureUnlocked();
    if (_isLiveActingTakeActive || _isBackgrounded) return;
    HapticFeedback.heavyImpact();
    if (!_masterEnabled || !_sfxEnabled) return;
    await _playStingerAsset(
      _kPremiereStingerAsset,
      volumeMultiplier: 0.45,
    );
  }

  /// Plays single DSLR shutter flash cue for explicit camera/flash transitions.
  Future<void> playShutterFlash() =>
      playRealPaparazziCameraClickBurst(singleShot: true);

  Future<void> playSfx(SoundstageSfx sfx) async {
    await initialize();
    notifyUserGestureUnlocked();
    if (!_masterEnabled) return;

    switch (sfx) {
      case SoundstageSfx.paparazziShutterFlash:
        await playRealPaparazziCameraClickBurst(singleShot: true);
        return;
      case SoundstageSfx.verdictFanfare:
      case SoundstageSfx.oscarTrophyChime:
      case SoundstageSfx.crowdOvation:
        await playVerdictFanfare();
        return;
      case SoundstageSfx.premiereStinger:
      case SoundstageSfx.vipDoorUnlock:
        await playPremiereStinger();
        return;
      case SoundstageSfx.transitionBrassHit:
      case SoundstageSfx.velvetRopeWhoosh:
      case SoundstageSfx.curtainSwish:
      case SoundstageSfx.curveballSiren:
      case SoundstageSfx.soundstageDoorThud:
        await playTransitionBrassHit();
        return;
      case SoundstageSfx.clapperSnap:
      case SoundstageSfx.vaultLockTurnClunk:
      case SoundstageSfx.countdownTick:
      case SoundstageSfx.filmReelClick:
      case SoundstageSfx.dressingRoomVanity:
      case SoundstageSfx.selectSweep:
      case SoundstageSfx.callSheetStamp:
        await _playSfxAsset(
          _kClickSfxAsset,
          volumeMultiplier: 0.58,
        );
        return;
    }
  }

  /// One-shot DSLR shutter flash visual + short shutter cue if bundled.
  /// Never loops on an ambient timer and never fires the 6.48s `camclick.mp3`
  /// drumroll/cymbal crescendo track across dashboards or menus.
  Future<void> playRealPaparazziCameraClickBurst({
    bool singleShot = false,
  }) async {
    await initialize();
    notifyUserGestureUnlocked();
    if (!_masterEnabled || !_paparazziEnabled || !_sfxEnabled) return;
    if (isSilentZone(_activeZone) || _isBackgrounded) return;

    try {
      onPaparazziFlashVisual?.call();
    } catch (_) {}

    if (!await _isValidAudioAsset(_kPaparazziFlashAsset)) {
      return;
    }
    if (!_ensurePlayers()) return;

    final AudioPlayer? player =
        _useAlternateCamPlayer ? _camClickPlayerB : _camClickPlayerA;
    _useAlternateCamPlayer = !_useAlternateCamPlayer;
    if (player == null) return;
    final double jitter = 0.72 + (_rng.nextDouble() * 0.25);
    final double vol =
        (_effectivePaparazziVolume * jitter).clamp(0.05, 0.80).toDouble();
    try {
      await player.stop();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(vol);
      await player.play(AssetSource(_kPaparazziFlashAsset));
      _paparazziBurstCount += 1;
    } catch (_) {}
  }

  /// Ambient repeating paparazzi/shutter timer is permanently disabled so no
  /// ~6-second drumroll/cymbal or shutter SFX ever loops across menus.
  void _syncPaparazziLoop() {
    _stopPaparazziLoop();
  }

  void _stopPaparazziLoop() {
    _paparazziTimer?.cancel();
    _paparazziTimer = null;
  }

  // ---- Convenience SFX methods preserved for full backwards compatibility ----
  Future<void> playVaultLockTurnClunk() => playSfx(SoundstageSfx.vaultLockTurnClunk);
  Future<void> playCountdownTick({bool finalBeat = false}) => playSfx(
        finalBeat ? SoundstageSfx.clapperSnap : SoundstageSfx.countdownTick,
      );
  Future<void> playClapperSnap() => playSfx(SoundstageSfx.clapperSnap);
  Future<void> playClapperboardSnap() => playSfx(SoundstageSfx.clapperSnap);
  Future<void> playCurveballSiren() => playSfx(SoundstageSfx.curveballSiren);
  Future<void> playSelectSweep() => playSfx(SoundstageSfx.selectSweep);
  Future<void> playPaparazziFlashBurst() => playRealPaparazziCameraClickBurst();
  Future<void> playCurtainSwish() => playSfx(SoundstageSfx.curtainSwish);
  Future<void> playCrowdOvation() => playSfx(SoundstageSfx.crowdOvation);

  // ---- Settings Controls (Master, Music, Paparazzi/Set SFX, Click SFX + Sliders) ----
  Future<void> setMasterAudioEnabled(bool enabled) => setMasterEnabled(enabled);

  Future<void> toggleMusicEnabled() => setMusicEnabled(!_musicEnabled);

  Future<void> setMasterEnabled(bool enabled) async {
    _masterEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsMasterKey, enabled);
    } catch (_) {}
    if (!enabled) {
      await _stopMusicImmediately();
      await _stopAndMuteAllNonMusicPlayers();
    } else {
      await enterZone(_activeZone, forceRestart: true);
    }
  }

  Future<void> setMusicEnabled(bool enabled) async {
    _musicEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsMusicKey, enabled);
    } catch (_) {}
    if (!enabled) {
      await _stopMusicImmediately();
    } else {
      await enterZone(_activeZone, forceRestart: true);
    }
  }

  Future<void> setPaparazziEnabled(bool enabled) async {
    _paparazziEnabled = enabled;
    _sfxEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsPaparazziKey, enabled);
      await prefs.setBool(_prefsSfxKey, enabled);
    } catch (_) {}
    if (!enabled) {
      await _stopAndMuteAllNonMusicPlayers();
    } else {
      _syncPaparazziLoop();
    }
  }

  Future<void> setSfxEnabled(bool enabled) async {
    _sfxEnabled = enabled;
    _paparazziEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsSfxKey, enabled);
      await prefs.setBool(_prefsPaparazziKey, enabled);
    } catch (_) {}
    if (!enabled) {
      await _stopAndMuteAllNonMusicPlayers();
    } else {
      _syncPaparazziLoop();
    }
  }

  Future<void> setClickSfxEnabled(bool enabled) async {
    _clickSfxEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsClickSfxKey, enabled);
    } catch (_) {}
    if (!enabled) {
      final AudioPlayer? sfx = _sfxPlayer;
      if (sfx != null) {
        try {
          await sfx.setVolume(0.0);
          await sfx.stop();
        } catch (_) {}
      }
    }
  }

  Future<void> setMasterVolume(double value) async {
    _masterVolume = value.clamp(0.0, 1.0).toDouble();
    notifyListeners();
    if (!_isCrossfading && _musicPlaying) {
      await _applyMusicVolume(_effectiveMusicTargetVolume);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefsVolumeKey, _masterVolume);
    } catch (_) {}
  }

  Future<void> setMusicVolume(double value) async {
    _musicVolume = value.clamp(0.0, 1.0).toDouble();
    notifyListeners();
    if (!_isCrossfading && _musicPlaying) {
      await _applyMusicVolume(_effectiveMusicTargetVolume);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefsMusicVolKey, _musicVolume);
    } catch (_) {}
  }

  Future<void> setSfxVolume(double value) async {
    _sfxVolume = value.clamp(0.0, 1.0).toDouble();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefsSfxVolKey, _sfxVolume);
    } catch (_) {}
  }

  Future<void> setCoStarVoiceVolume(double value) async {
    _coStarVoiceVolume = value.clamp(0.0, 1.0).toDouble();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefsCoStarVoiceVolKey, _coStarVoiceVolume);
    } catch (_) {}
  }

  Future<void> setBluetoothRouteGuardEnabled(bool enabled) async {
    _bluetoothRouteGuardEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsBluetoothGuardKey, enabled);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _isBackgrounded = true;
      _lifecycleResumeTimer?.cancel();
      _lifecycleResumeTimer = null;
      unawaited(pauseAllForBackgroundOrVideo());
    } else if (state == AppLifecycleState.resumed) {
      _isBackgrounded = false;
      _lifecycleResumeTimer?.cancel();
      // Paint UI first, then wait 350ms for Android Telephony / SurfaceFlinger
      // to settle before touching AudioFocus so incoming-call returns never hang.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _lifecycleResumeTimer?.cancel();
        _lifecycleResumeTimer = Timer(const Duration(milliseconds: 350), () {
          if (_isBackgrounded) return;
          if (_masterEnabled && _musicEnabled && !isSilentZone(_activeZone)) {
            unawaited(_resumeMusicSafelyAfterCall());
          }
        });
      });
    }
  }

  Future<void> _resumeMusicSafelyAfterCall() async {
    try {
      await enterZone(_activeZone, forceRestart: true)
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Android telephony still holds audio focus — stay muted, keep UI live!
      _musicPlaying = false;
      telephonyAudioNoticeNotifier.value =
          'Call active — audio muted until call ends';
    }
  }
}

/// Global [NavigatorObserver] that immediately cancels any active one-shot SFX
/// or stinger whenever a route is pushed, popped, replaced, or removed.
class SoundstageRouteAudioObserver extends NavigatorObserver {
  void _haltSfx() {
    if (SoundstageAudioController.hasInstance) {
      unawaited(SoundstageAudioController.instance.stopActiveSfx());
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _haltSfx();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _haltSfx();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _haltSfx();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _haltSfx();
  }
}

/// Compact reusable Studio Audio Console Bar for Settings & Dressing Room.
/// (Removed from the Main Dashboard so the Dashboard stays decluttered.)
class SoundstageAudioConsoleBar extends StatelessWidget {
  final SoundstageZone zone;
  final bool compact;

  const SoundstageAudioConsoleBar({
    super.key,
    required this.zone,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final audio = SoundstageAudioController.instance;
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final bool isSilent = SoundstageAudioController.isSilentZone(zone);
        final Color borderColor = audio.masterEnabled
            ? const Color(0xFFFFD700)
            : const Color(0xFF475569);

        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 14,
            vertical: compact ? 8 : 12,
          ),
          decoration: BoxDecoration(
            color: const Color(0xEB0B0F1A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: borderColor.withValues(alpha: 0.7),
              width: 1.4,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    audio.masterEnabled
                        ? Icons.music_note_rounded
                        : Icons.volume_off_rounded,
                    color: audio.masterEnabled
                        ? const Color(0xFFFFD700)
                        : const Color(0xFF64748B),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            SoundstageAudioController.zoneTitle(zone).toUpperCase(),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                        Text(
                          isSilent
                              ? 'Mic Protection Active (Music Paused)'
                              : SoundstageAudioController.zoneSubtitle(zone),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _toggleChip(
                    label: audio.masterEnabled ? 'SOUND ON' : 'MUTED',
                    active: audio.masterEnabled,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(audio.setMasterEnabled(!audio.masterEnabled));
                    },
                  ),
                ],
              ),
              if (!compact) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _toggleChip(
                      label: 'MUSIC ${audio.musicEnabled ? "ON" : "OFF"}',
                      active: audio.masterEnabled && audio.musicEnabled,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(audio.setMusicEnabled(!audio.musicEnabled));
                      },
                    ),
                    _toggleChip(
                      label:
                          'PAPARAZZI ${(audio.paparazziEnabled && audio.sfxEnabled) ? "ON" : "OFF"}',
                      active: audio.masterEnabled &&
                          audio.paparazziEnabled &&
                          audio.sfxEnabled,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        final bool next =
                            !(audio.paparazziEnabled && audio.sfxEnabled);
                        unawaited(audio.setPaparazziEnabled(next));
                      },
                    ),
                    _toggleChip(
                      label: 'CLICK SFX ${audio.clickSfxEnabled ? "ON" : "OFF"}',
                      active: audio.masterEnabled && audio.clickSfxEnabled,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          audio.setClickSfxEnabled(!audio.clickSfxEnabled),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _toggleChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: active ? const Color(0x26FFD700) : const Color(0xFF07090E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? const Color(0xFFFFD700) : const Color(0xFF334155),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            color: active ? const Color(0xFFFFD700) : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}
