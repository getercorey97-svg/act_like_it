import 'dart:async';
import 'dart:math' as math;
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'main.dart';
import 'lobby.dart';
import 'judging_engine.dart';
import 'ui/game_app_bar.dart';
import 'ui/game_settings_modal.dart';
import 'auth/auth_service.dart';
import 'audio/voice_baseline.dart';
import 'services/hardware_profile_service.dart';
import 'services/edge_session_auth.dart';
import 'ui/disappearing_ai_tip_box.dart';
import 'ui/intro_cinematic.dart';
import 'ui/transitions.dart';
import 'ui/zero_lag_teleprompter.dart';
import 'ui/mode_setup_config.dart';
import 'camera/facial_telemetry.dart';
import 'camera/neutral_face_baseline.dart';
import 'camera/audio_prosody_sampler.dart';
import 'camera/audio_route_monitor.dart';
import 'camera/voice_teleprompter_aligner.dart';
import 'platform/cross_platform_runtime.dart';
import 'story/story_catalog_35.dart';
import 'story/story_models.dart';
import 'story/quick_play_catalog_15.dart';
import 'story/single_player_dialogue_director.dart';
import 'multiplayer/online_turn_sync_controller.dart';
import 'multiplayer/cast_turn_stepper_rail.dart';
import 'multiplayer/backstage_dressing_room_lounge.dart';
import 'multiplayer/studio_lot_presence_service.dart';
import 'multiplayer/universal_step_ack_engine.dart';
import 'multiplayer/step_acknowledgment_overlay.dart';
import 'multiplayer/directors_twist_overlay.dart';
import 'biometrics/biometric_calibration_models.dart';
import 'biometrics/biometric_fusion_engine.dart';
import 'biometrics/calibration_persistence_service.dart';
import 'biometrics/forensic_vocal_dsp.dart';
import 'qa/qa_overlay.dart';

enum SfuParticipantRole {
  activePerformer,
  remoteSpectator,
}

/// 5-Beat Soundstage capture lifecycle preventing rushed auto-roll takes and
/// protecting the actor's final expression frame before verdict handoff.
enum SoundstagePhase {
  scriptPrep,
  countdown,
  rolling,
  wrapping,
  completed,
}

class TelemetricsFrameSample {
  final int elapsedSeconds;
  final Uint8List? jpegFrameBytes;
  final double audioDecibels;
  final String targetEmotion;
  final DateTime capturedAt;

  const TelemetricsFrameSample({
    required this.elapsedSeconds,
    this.jpegFrameBytes,
    required this.audioDecibels,
    required this.targetEmotion,
    required this.capturedAt,
  });

  Map<String, dynamic> toMetadataJson() => {
        'elapsed_seconds': elapsedSeconds,
        'has_video_frame': jpegFrameBytes != null && jpegFrameBytes!.isNotEmpty,
        'audio_decibels': audioDecibels,
        'target_emotion': targetEmotion,
        'captured_at': capturedAt.toIso8601String(),
      };
}

/// Manages both LiveKit WebRTC SFU broadcasting AND direct Samsung Galaxy S26 Ultra
/// hardware camera capture + on-device MP4 take recording.
class WebRtcStageManager extends ChangeNotifier {
  Room? _room;
  EventsListener<RoomEvent>? _roomListener;
  LocalVideoTrack? _localVideoTrack;
  LocalAudioTrack? _localAudioTrack;

  // Direct hardware camera controller for instant S26 Ultra preview & MP4 recording
  hw_cam.CameraController? _hwCameraController;
  List<hw_cam.CameraDescription> _availableCameras = [];
  int _selectedCameraIdx = 0;
  bool _isRecordingTake = false;
  bool _isPreTakeProbing = false;
  bool _isFinishingTake = false;
  bool _isSwitchingCamera = false;
  bool _isRequestingPermissions = false;
  bool _isDisposed = false;
  String? _lastRecordedVideoPath;

  // Cinema-grade 1080p optics, single-owner hardware guard & silent ML Kit telemetry
  final FacialTelemetryEngine _facialTelemetryEngine = FacialTelemetryEngine();
  final AudioProsodySampler _audioProsodySampler = AudioProsodySampler();
  final ForensicVocalEngine _forensicVocalEngine = ForensicVocalEngine();
  UserFacialBiometricProfile? _loadedFacialProfile;
  UserVocalBiometricProfile? _loadedVocalProfile;
  ForensicVocalSummary? _lastForensicVocalSummary;
  Uint8List? _lastForensicTakeWavBytes;
  bool _cameraUsesEnableAudio = false;
  void Function(double liveDbfs)? onForensicVocalDbfs;
  bool _is1080pOpticsActive = false;
  bool _liveKitOwnsHardwareCamera = false;
  bool _isVoiceOnlyMode = false;
  double _minZoomLevel = 1.0;
  double _maxZoomLevel = 1.0;
  double _currentZoomLevel = 1.0;
  double _minExposureOffset = -2.0;
  double _maxExposureOffset = 2.0;
  double _currentExposureOffset = 0.0;
  bool _isRearTorchEnabled = false;
  bool _isFrontRingLightEnabled = false;
  Timer? _liveKitTelemetryTimer;
  int _takeStartEpochMs = 0;
  bool _isCapturingPeakKeyframe = false;

  SfuParticipantRole _role = SfuParticipantRole.activePerformer;
  CameraPosition _cameraPosition = CameraPosition.front;
  bool _isConnecting = false;
  bool _isConnected = false;
  bool _isCameraEnabled = true;
  bool _isMicEnabled = true;
  String? _errorMessage;

  Timer? _telemetricsTimer;
  int _performanceElapsedSeconds = 0;
  int _playerActiveSpeakingSeconds = 0;
  bool _isTakeCountdownPaused = false;
  final List<TelemetricsFrameSample> _capturedSamples = [];

  WebRtcStageManager() {
    _facialTelemetryEngine.onPeakMomentDetected = _handlePeakFacialMoment;
    _forensicVocalEngine.addListener(_onForensicVocalEngineUpdate);
  }

  void _onForensicVocalEngineUpdate() {
    if (_isDisposed) return;
    if (!_forensicVocalEngine.isStreaming ||
        !_forensicVocalEngine.hasLiveAudioInput) {
      return;
    }
    final double dbfs =
        _forensicVocalEngine.liveDbfs.clamp(-72.0, 0.0).toDouble();
    if (_isRecordingTake) {
      _audioProsodySampler.recordSampleDb(dbfs, isHardwareSample: true);
      onForensicVocalDbfs?.call(dbfs);
    } else if (_isPreTakeProbing) {
      _audioProsodySampler.recordPreTakeProbeDb(dbfs, isHardwareSample: true);
      _safeNotifyListeners();
    }
  }

  Room? get room => _room;
  LocalVideoTrack? get localVideoTrack => _localVideoTrack;
  LocalAudioTrack? get localAudioTrack => _localAudioTrack;
  hw_cam.CameraController? get hwCameraController => _hwCameraController;
  FacialTelemetryEngine get facialTelemetryEngine => _facialTelemetryEngine;
  AudioProsodySampler get audioProsodySampler => _audioProsodySampler;
  ForensicVocalEngine get forensicVocalEngine => _forensicVocalEngine;
  bool get isPreTakeProbing => _isPreTakeProbing;
  FusedFacialSuperTemplate? get fusedFacialTemplate =>
      _loadedFacialProfile?.fusedTemplate;
  FusedVocalSuperTemplate? get fusedVocalTemplate =>
      _loadedVocalProfile?.fusedTemplate;
  Uint8List? get lastForensicTakeWavBytes => _lastForensicTakeWavBytes;
  bool get hasLiveRealAudioSignal =>
      _isMicEnabled &&
      (_forensicVocalEngine.hasLiveRealAudioSignal ||
          (_liveKitOwnsHardwareCamera &&
              sampleLiveMicrophoneDb().isHardware &&
              sampleLiveMicrophoneDb().db > -42.0));
  bool get cameraUsesEnableAudio => _cameraUsesEnableAudio;
  bool get is1080pOpticsActive => _is1080pOpticsActive;
  bool get liveKitOwnsHardwareCamera => _liveKitOwnsHardwareCamera;
  bool get isVoiceOnlyMode => _isVoiceOnlyMode;
  double get minZoomLevel => _minZoomLevel;
  double get maxZoomLevel => _maxZoomLevel;
  double get currentZoomLevel => _currentZoomLevel;
  double get minExposureOffset => _minExposureOffset;
  double get maxExposureOffset => _maxExposureOffset;
  double get currentExposureOffset => _currentExposureOffset;
  bool get isRearTorchEnabled => _isRearTorchEnabled;
  bool get isFrontRingLightEnabled => _isFrontRingLightEnabled;
  bool get isStudioLightActive => _cameraPosition == CameraPosition.front
      ? _isFrontRingLightEnabled
      : _isRearTorchEnabled;
  bool get isRecordingTake => _isRecordingTake;
  bool get isFinishingTake => _isFinishingTake;
  String? get lastRecordedVideoPath => _lastRecordedVideoPath;
  SfuParticipantRole get role => _role;
  CameraPosition get cameraPosition => _cameraPosition;
  bool get isConnecting => _isConnecting;
  bool get isConnected => _isConnected;
  bool get isCameraEnabled => _isCameraEnabled;
  bool get isMicEnabled => _isMicEnabled;
  String? get errorMessage => _errorMessage;
  int get performanceElapsedSeconds => _performanceElapsedSeconds;
  int get playerActiveSpeakingSeconds => _playerActiveSpeakingSeconds;
  bool get isTakeCountdownPaused => _isTakeCountdownPaused;
  List<TelemetricsFrameSample> get capturedSamples =>
      List.unmodifiable(_capturedSamples);

  /// Pauses/resumes the 30s take countdown & 15s curveball clock while a
  /// Co-Star or Director Intercom MP3 is speaking.
  void setTakeCountdownPaused(bool paused) {
    if (_isDisposed || _isTakeCountdownPaused == paused) return;
    _isTakeCountdownPaused = paused;
    _safeNotifyListeners();
  }

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  List<RemoteParticipant> get remoteParticipants {
    final currentRoom = _room;
    if (currentRoom == null) return const [];
    return currentRoom.remoteParticipants.values.take(7).toList();
  }

  bool get needsBrowserAudioUnlock =>
      kIsWeb && _room != null && _room!.canPlaybackAudio == false;

  Future<void> unlockBrowserStageAudio() async {
    try {
      await _room?.startAudio();
    } catch (_) {}
    _safeNotifyListeners();
  }

  Future<bool> requestMediaPermissions() async {
    if (kIsWeb || CrossPlatformRuntime.isNativeDesktop) {
      return true;
    }
    if (_isRequestingPermissions) {
      return false;
    }
    _isRequestingPermissions = true;
    try {
      var camStatus = await Permission.camera.status;
      var micStatus = await Permission.microphone.status;

      if (!camStatus.isGranted || !micStatus.isGranted) {
        final statuses = await [
          Permission.camera,
          Permission.microphone,
        ].request();
        camStatus = statuses[Permission.camera] ?? camStatus;
        micStatus = statuses[Permission.microphone] ?? micStatus;
      }

      final cameraGranted = camStatus.isGranted;
      final micGranted = micStatus.isGranted;

      if (!cameraGranted || !micGranted) {
        final permanentlyDenied =
            camStatus.isPermanentlyDenied || micStatus.isPermanentlyDenied;
        _errorMessage = permanentlyDenied
            ? 'Camera/microphone permissions are permanently denied. Please enable them in Device Settings.'
            : 'Camera and microphone permissions are required for the Soundstage.';
        _safeNotifyListeners();
        return false;
      }
      return true;
    } catch (e) {
      _errorMessage = 'Media permission check notice: $e';
      _safeNotifyListeners();
      return false;
    } finally {
      _isRequestingPermissions = false;
    }
  }

  /// Stops an active `CameraController` image stream safely before recording,
  /// switching lenses, or disposing so Android CameraX never deadlocks.
  Future<void> _stopHardwareImageStreamSafely(
    hw_cam.CameraController? controller,
  ) async {
    if (controller == null) return;
    try {
      if (controller.value.isInitialized && controller.value.isStreamingImages) {
        await controller.stopImageStream().timeout(const Duration(seconds: 2));
      }
    } catch (_) {}
  }

  void _handleHardwareCameraImage(hw_cam.CameraImage image) {
    if (_isDisposed ||
        kIsWeb ||
        _isVoiceOnlyMode ||
        !_isCameraEnabled ||
        !_facialTelemetryEngine.isSupported) {
      return;
    }
    final cam = _hwCameraController;
    if (cam == null) return;
    final elapsedMs = _isRecordingTake && _takeStartEpochMs > 0
        ? math.max(0, DateTime.now().millisecondsSinceEpoch - _takeStartEpochMs)
        : 0;
    unawaited(
      _facialTelemetryEngine.analyzeCameraImage(
        image,
        cam.description,
        elapsedMs,
      ),
    );
  }

  Future<void> _startHardwarePreRollImageStream(
    hw_cam.CameraController controller,
  ) async {
    if (kIsWeb ||
        _isDisposed ||
        _isVoiceOnlyMode ||
        !_isCameraEnabled ||
        !_facialTelemetryEngine.isSupported) {
      return;
    }
    if (!controller.value.isInitialized ||
        controller.value.isStreamingImages ||
        controller.value.isRecordingVideo) {
      return;
    }
    try {
      await controller.startImageStream(_handleHardwareCameraImage);
    } catch (_) {
      // Non-fatal: continue smoothly even if device refuses pre-roll image stream
    }
  }

  void _startLiveKitTelemetryLoop() {
    _liveKitTelemetryTimer?.cancel();
    if (kIsWeb ||
        _isDisposed ||
        _isVoiceOnlyMode ||
        !_isCameraEnabled ||
        !_facialTelemetryEngine.isSupported) {
      return;
    }
    _liveKitTelemetryTimer =
        Timer.periodic(const Duration(milliseconds: 400), (_) async {
      if (_isDisposed || !_liveKitOwnsHardwareCamera || !_isCameraEnabled) {
        return;
      }
      final track = _localVideoTrack;
      if (track == null) return;
      try {
        final byteBuffer = await track.mediaStreamTrack.captureFrame();
        final bytes = byteBuffer.asUint8List();
        if (bytes.isEmpty || _isDisposed) return;
        final elapsedMs = _isRecordingTake && _takeStartEpochMs > 0
            ? math.max(
                0,
                DateTime.now().millisecondsSinceEpoch - _takeStartEpochMs,
              )
            : 0;
        await _facialTelemetryEngine.analyzeJpegBytes(bytes, elapsedMs);
      } catch (_) {}
    });
  }

  void _stopLiveKitTelemetryLoop() {
    _liveKitTelemetryTimer?.cancel();
    _liveKitTelemetryTimer = null;
  }

  void _handlePeakFacialMoment(int elapsedMs, String cueTag) {
    if (_isDisposed || !_isRecordingTake || _isCapturingPeakKeyframe) return;
    // Tag peak expressive beat and opportunistically attach LiveKit JPEG frame
    if (_liveKitOwnsHardwareCamera && _localVideoTrack != null) {
      _isCapturingPeakKeyframe = true;
      unawaited(
        Future<void>(() async {
          try {
            final buf = await _localVideoTrack!.mediaStreamTrack.captureFrame();
            final jpeg = buf.asUint8List();
            if (jpeg.isNotEmpty && !_isDisposed) {
              _capturedSamples.add(
                TelemetricsFrameSample(
                  elapsedSeconds:
                      (elapsedMs / 1000.0).round().clamp(1, 30).toInt(),
                  jpegFrameBytes: jpeg,
                  audioDecibels: _isMicEnabled ? -15.5 : -60.0,
                  targetEmotion: 'peak:$cueTag',
                  capturedAt: DateTime.now().toUtc(),
                ),
              );
            }
          } catch (_) {
          } finally {
            _isCapturingPeakKeyframe = false;
          }
        }),
      );
    }
  }

  /// Initializes the physical Samsung Galaxy S26 Ultra camera lens for instant
  /// on-stage 1080p preview and MP4 performance recording.
  Future<void> _initializeHardwareCamera() async {
    if (_isDisposed || _isVoiceOnlyMode || _liveKitOwnsHardwareCamera) return;
    try {
      _availableCameras = await hw_cam.availableCameras();
      if (_availableCameras.isEmpty || _isDisposed) return;

      // Prefer front-facing camera by default for acting prompts
      final frontIndex = _availableCameras.indexWhere(
        (c) => c.lensDirection == hw_cam.CameraLensDirection.front,
      );
      _selectedCameraIdx = frontIndex >= 0 ? frontIndex : 0;

      await _startHardwareCameraAtIndex(_selectedCameraIdx);
    } catch (e) {
      _errorMessage = 'Camera initialization notice: $e';
      _safeNotifyListeners();
    }
  }

  Future<void> _startHardwareCameraAtIndex(int index) async {
    if (_isDisposed || _availableCameras.isEmpty || _isVoiceOnlyMode) return;
    final int safeIndex = index.clamp(0, _availableCameras.length - 1).toInt();

    // Detach previous controller and stop image stream before disposing
    final previousController = _hwCameraController;
    _hwCameraController = null;
    _isRecordingTake = false;
    _isRearTorchEnabled = false;
    _safeNotifyListeners();
    await _stopHardwareImageStreamSafely(previousController);
    try {
      await previousController?.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {}

    if (_isDisposed) return;

    final description = _availableCameras[safeIndex];
    _cameraPosition =
        description.lensDirection == hw_cam.CameraLensDirection.front
            ? CameraPosition.front
            : CameraPosition.back;

    final hw_cam.ImageFormatGroup? preferredFormat = kIsWeb
        ? null
        : (defaultTargetPlatform == TargetPlatform.android
            ? hw_cam.ImageFormatGroup.nv21
            : hw_cam.ImageFormatGroup.bgra8888);

    Future<hw_cam.CameraController?> tryInit(
      hw_cam.ResolutionPreset preset,
      bool withAudio,
    ) async {
      final candidate = hw_cam.CameraController(
        description,
        preset,
        enableAudio: withAudio,
        imageFormatGroup: preferredFormat,
      );
      try {
        await candidate.initialize().timeout(const Duration(seconds: 3));
        return candidate;
      } catch (_) {
        try {
          await candidate.dispose().timeout(const Duration(seconds: 2));
        } catch (_) {}
        return null;
      }
    }

    // Auto-Hardware Capability Tier optics (`ULTRA` 1080p / `BALANCED` 720p / `SAVER` 480p)
    // SINGLE MIC OWNER RULE: Always open CameraController with `enableAudio: false`
    // so `ForensicVocalEngine` (`record: ^6.2.1` 16kHz Mono PCM16) holds exclusive
    // Android AudioRecord access without CameraX mic lock or -60 dB stalls.
    _is1080pOpticsActive = false;
    _cameraUsesEnableAudio = false;
    final hw_cam.ResolutionPreset targetPreset =
        HardwareProfileService.instance.cameraResolutionPreset;
    hw_cam.CameraController? controller = await tryInit(
      targetPreset,
      false,
    );
    if (controller != null) {
      _is1080pOpticsActive = targetPreset == hw_cam.ResolutionPreset.veryHigh;
    }
    if (controller == null &&
        !_isDisposed &&
        targetPreset != hw_cam.ResolutionPreset.high) {
      controller = await tryInit(hw_cam.ResolutionPreset.high, false);
    }
    if (controller == null && !_isDisposed) {
      controller = await tryInit(hw_cam.ResolutionPreset.medium, false);
    }

    if (controller == null || _isDisposed) {
      try {
        await controller?.dispose();
      } catch (_) {}
      return;
    }

    if (!kIsWeb) {
      try {
        await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } catch (_) {}
    }

    // Query real hardware zoom & exposure ranges with safe finite clamp guards
    try {
      final rawMinZ = await controller.getMinZoomLevel();
      final rawMaxZ = await controller.getMaxZoomLevel();
      _minZoomLevel = rawMinZ.isFinite ? math.max(1.0, rawMinZ) : 1.0;
      final cappedMaxZ =
          rawMaxZ.isFinite ? math.min(rawMaxZ, 3.0) : _minZoomLevel;
      _maxZoomLevel = math.max(_minZoomLevel, cappedMaxZ);
      _currentZoomLevel = _minZoomLevel;
    } catch (_) {
      _minZoomLevel = 1.0;
      _maxZoomLevel = 1.0;
      _currentZoomLevel = 1.0;
    }

    try {
      final rawMinE = await controller.getMinExposureOffset();
      final rawMaxE = await controller.getMaxExposureOffset();
      _minExposureOffset = rawMinE.isFinite ? rawMinE : -2.0;
      _maxExposureOffset = math.max(
        _minExposureOffset,
        rawMaxE.isFinite ? rawMaxE : _minExposureOffset,
      );
      _currentExposureOffset =
          0.0.clamp(_minExposureOffset, _maxExposureOffset).toDouble();
    } catch (_) {
      _minExposureOffset = -2.0;
      _maxExposureOffset = 2.0;
      _currentExposureOffset = 0.0;
    }

    try {
      await controller.setFocusMode(hw_cam.FocusMode.auto);
    } catch (_) {}
    try {
      await controller.setExposureMode(hw_cam.ExposureMode.auto);
    } catch (_) {}
    try {
      await controller.setFlashMode(hw_cam.FlashMode.off);
    } catch (_) {}

    _hwCameraController = controller;
    _isCameraEnabled = true;
    _safeNotifyListeners();

    // Begin silent pre-roll framing tracking (FACE LOCKED · READY chip)
    await _startHardwarePreRollImageStream(controller);
  }

  /// Tap-to-Focus & Auto-Exposure Point (normalized 0.0..1.0 coordinates).
  Future<void> setFocusAndExposurePoint(Offset normalizedPoint) async {
    final cam = _hwCameraController;
    if (_isDisposed || cam == null || !cam.value.isInitialized) return;
    final clampedPoint = Offset(
      normalizedPoint.dx.clamp(0.0, 1.0).toDouble(),
      normalizedPoint.dy.clamp(0.0, 1.0).toDouble(),
    );
    try {
      await cam.setFocusPoint(clampedPoint);
      await cam.setFocusMode(hw_cam.FocusMode.auto);
    } catch (_) {}
    try {
      await cam.setExposurePoint(clampedPoint);
      await cam.setExposureMode(hw_cam.ExposureMode.auto);
    } catch (_) {}
  }

  /// Exposure Bias adjustment safely clamped to hardware `[minExposureOffset, maxExposureOffset]`.
  Future<void> setExposureOffsetValue(double offset) async {
    final cam = _hwCameraController;
    if (_isDisposed || cam == null || !cam.value.isInitialized) return;
    final safeMax = math.max(
      _minExposureOffset,
      _maxExposureOffset.isFinite ? _maxExposureOffset : _minExposureOffset,
    );
    final double clamped =
        offset.clamp(_minExposureOffset, safeMax).toDouble();
    _currentExposureOffset = clamped;
    _safeNotifyListeners();
    try {
      await cam.setExposureOffset(clamped);
    } catch (_) {}
  }

  /// Smooth Pinch-to-Zoom safely clamped between `[minZoomLevel, min(maxZoomLevel, 3.0)]`.
  Future<void> setZoomLevelValue(double zoom) async {
    final cam = _hwCameraController;
    if (_isDisposed || cam == null || !cam.value.isInitialized) return;
    final safeMax = math.max(
      _minZoomLevel,
      _maxZoomLevel.isFinite ? _maxZoomLevel : _minZoomLevel,
    );
    final double clamped = zoom.clamp(_minZoomLevel, safeMax).toDouble();
    _currentZoomLevel = clamped;
    _safeNotifyListeners();
    try {
      await cam.setZoomLevel(clamped);
    } catch (_) {}
  }

  /// Toggles Studio Ring-Light (warm `#FFF8E7` screen perimeter glow on front lens)
  /// or real hardware `FlashMode.torch` on rear lens.
  Future<void> toggleStudioLight() async {
    if (_isDisposed || _isVoiceOnlyMode) return;
    if (_cameraPosition == CameraPosition.front) {
      _isFrontRingLightEnabled = !_isFrontRingLightEnabled;
      _safeNotifyListeners();
      return;
    }
    final cam = _hwCameraController;
    if (cam == null || !cam.value.isInitialized) return;
    final nextTorch = !_isRearTorchEnabled;
    try {
      await cam.setFlashMode(
        nextTorch ? hw_cam.FlashMode.torch : hw_cam.FlashMode.off,
      );
      _isRearTorchEnabled = nextTorch;
      _safeNotifyListeners();
    } catch (_) {}
  }

  /// Marks when the 15-second Director's Curveball dropped so on-device ML Kit
  /// and AudioProsodySampler measure exact millisecond reaction latency.
  void markCurveballTriggered() {
    if (_isDisposed) return;
    final elapsedMs = _takeStartEpochMs > 0
        ? math.max(0, DateTime.now().millisecondsSinceEpoch - _takeStartEpochMs)
        : (_performanceElapsedSeconds * 1000);
    _audioProsodySampler.markCurveballTriggered(elapsedMs);
    if (!_isVoiceOnlyMode && _isCameraEnabled) {
      _facialTelemetryEngine.markCurveballTriggered(elapsedMs);
    }
  }

  /// Reads real hardware microphone loudness in dBFS:
  /// 1. Muted mic -> exact `-60.0` dBFS (hardware verified).
  /// 2. Flutter Web / iOS Safari PWA -> real Web Audio API `AnalyserNode` RMS dBFS.
  /// 3. LiveKit SFU room -> real `localParticipant.audioLevel` (0.0..1.0 -> dBFS).
  /// 4. Solo hardware camera fallback -> transparent studio envelope (`isHardware: false`).
  ({double db, bool isHardware}) sampleLiveMicrophoneDb() {
    if (!_isMicEnabled) {
      return (db: -60.0, isHardware: true);
    }
    if (_forensicVocalEngine.isStreaming &&
        _forensicVocalEngine.hasLiveAudioInput) {
      return (
        db: _forensicVocalEngine.liveDbfs.clamp(-72.0, 0.0).toDouble(),
        isHardware: true,
      );
    }
    if (kIsWeb) {
      final webDb = _facialTelemetryEngine.readLiveAudioDb();
      if (webDb != null) {
        return (db: webDb, isHardware: true);
      }
    }
    final liveKitLevel = _room?.localParticipant?.audioLevel;
    if (liveKitLevel != null && liveKitLevel.isFinite) {
      final clamped = liveKitLevel.clamp(0.0, 1.0).toDouble();
      final db = clamped <= 0.001
          ? -60.0
          : (20.0 * (math.log(clamped) / math.ln10))
              .clamp(-60.0, 0.0)
              .toDouble();
      return (db: db, isHardware: true);
    }
    final fallbackDb = _capturedSamples.isNotEmpty
        ? _capturedSamples.last.audioDecibels
        : -22.0;
    return (db: fallbackDb.clamp(-60.0, 0.0).toDouble(), isHardware: false);
  }

  /// Feeds a 100ms audio RMS/VU dBFS sample into the local prosody sampler.
  /// Excludes Co-Star / Intercom / speaker echo-guard intervals cleanly.
  void recordAudioProsodySampleDb(
    double dbLevel, {
    bool isHardwareSample = false,
    bool isCoStarSpeaking = false,
  }) {
    if (_isDisposed || !_isRecordingTake) return;
    _audioProsodySampler.recordSampleDb(
      dbLevel,
      isHardwareSample: isHardwareSample,
      isCoStarSpeaking: isCoStarSpeaking,
    );
  }

  /// Compresses the take's on-device facial cue telemetry off the main thread
  /// for Gemini 4-channel judging & Offline Store-and-Forward queueing.
  Future<Map<String, dynamic>?> buildFacialTelemetrySummary() async {
    if (_isVoiceOnlyMode || !_isCameraEnabled || !_facialTelemetryEngine.isSupported) {
      return null;
    }
    final durationMs = math.max(1000, _performanceElapsedSeconds * 1000);
    return _facialTelemetryEngine.buildTelemetrySummaryJson(
      takeDurationMs: durationMs,
    );
  }

  /// Compresses the take's 100ms audio RMS/cadence telemetry into a compact JSON
  /// payload for 4-channel AI judging & Offline Store-and-Forward queueing.
  Map<String, dynamic>? buildAudioProsodySummary({
    Map<String, dynamic>? facialTelemetrySummary,
  }) {
    if (_audioProsodySampler.sampleCount == 0 && _lastForensicVocalSummary == null) {
      return null;
    }
    final durationMs = math.max(1000, _performanceElapsedSeconds * 1000);
    final Map<String, dynamic> summary = _audioProsodySampler.sampleCount > 0
        ? _audioProsodySampler.buildProsodySummaryJson(
            takeDurationMs: durationMs,
            facialTelemetrySummary: facialTelemetrySummary,
          )
        : <String, dynamic>{
            'takeDurationMs': durationMs,
            'hardwareAudioVerified': _lastForensicVocalSummary?.hasRealAudioSignal == true,
          };
    if (_lastForensicVocalSummary != null) {
      summary['forensicVocalSummary'] = _lastForensicVocalSummary!.toJson();
    }
    return summary;
  }

  /// Builds the structured 3-section Biometric Take Payload injected into the
  /// single multimodal Gemini/Groq/OpenRouter request ($0 extra API calls):
  /// 1. `actorCalibratedBiometricProfile`
  /// 2. `livePerformanceBiometricDeltas`
  /// 3. `globalPopulationActingNorms`
  Future<Map<String, dynamic>> buildBiometricTakePayload({
    required Map<String, dynamic>? facialTelemetrySummary,
  }) async {
    final FusedFacialSuperTemplate? fusedFacial =
        _loadedFacialProfile?.fusedTemplate;
    final FusedVocalSuperTemplate? fusedVocal =
        _loadedVocalProfile?.fusedTemplate;
    final ForensicVocalSummary? liveVocal = _lastForensicVocalSummary;

    ForensicVocalZScores? vocalZScores;
    if (liveVocal != null && fusedVocal != null && liveVocal.hasRealAudioSignal) {
      vocalZScores = BiometricFusionEngine.computeForensicVocalZScores(
        liveF0MeanHz: liveVocal.f0MeanHz,
        liveDynamicRangeDb: liveVocal.dynamicRangeDb,
        liveJitterLocalPct: liveVocal.jitterLocalPct,
        liveShimmerLocalPct: liveVocal.shimmerLocalPct,
        liveHnrDb: liveVocal.hnrMeanDb,
        liveSpeechRateSyllablesPerSec: liveVocal.speechRateSyllablesPerSec,
        livePeakDbfs: liveVocal.peakDbfs,
        fusedVocal: fusedVocal,
      );
    }

    final GlobalActingNormsSnapshot norms =
        CalibrationPersistenceService.instance.cachedGlobalNorms;

    return <String, dynamic>{
      'actorCalibratedBiometricProfile': <String, dynamic>{
        'facialCalibrated': fusedFacial != null,
        'facialSlotsUsed': fusedFacial?.slotsUsed ?? 0,
        'facialConfidencePct': fusedFacial?.confidenceScorePct ?? 0.0,
        'fusedFacialTemplate': fusedFacial?.toJson(),
        'vocalCalibrated': fusedVocal != null,
        'vocalSlotsUsed': fusedVocal?.slotsUsed ?? 0,
        'vocalConfidencePct': fusedVocal?.confidenceScorePct ?? 0.0,
        'fusedVocalTemplate': fusedVocal?.toJson(),
        'isGuestSession': _loadedFacialProfile?.isGuestSession ??
            _loadedVocalProfile?.isGuestSession ??
            AuthService.instance.isGuest,
      },
      'livePerformanceBiometricDeltas': <String, dynamic>{
        'poseCompensatedFacialZScores':
            facialTelemetrySummary?['poseCompensatedZScores'] ??
                _facialTelemetryEngine.lastTakeFacialZScores?.toJson(),
        'forensicVocalZScores': vocalZScores?.toJson(),
        'liveForensicVocalSummary': liveVocal?.toJson(),
      },
      'globalPopulationActingNorms': norms.toJson(),
    };
  }

  /// Immediately releases camera streams, torch, and ML Kit telemetry when the
  /// app is backgrounded or interrupted by a phone call.
  Future<void> suspendHardwareForBackground() async {
    _stopLiveKitTelemetryLoop();
    _facialTelemetryEngine.stopTake();
    _audioProsodySampler.stopTake();
    try {
      await _forensicVocalEngine
          .stopStreaming()
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (_isRecordingTake && !_isFinishingTake) {
      await finishRecordingTake();
      return;
    }
    final oldCam = _hwCameraController;
    _hwCameraController = null;
    _isRearTorchEnabled = false;
    _safeNotifyListeners();
    await _stopHardwareImageStreamSafely(oldCam);
    try {
      await oldCam
          ?.setFlashMode(hw_cam.FlashMode.off)
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      await oldCam?.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  void _bindRoomListeners(Room room) {
    _roomListener?.dispose();
    final listener = room.createListener();
    listener
      ..on<ParticipantConnectedEvent>((_) => _safeNotifyListeners())
      ..on<ParticipantDisconnectedEvent>((_) => _safeNotifyListeners())
      ..on<TrackSubscribedEvent>((_) => _safeNotifyListeners())
      ..on<TrackUnsubscribedEvent>((_) => _safeNotifyListeners())
      ..on<TrackMutedEvent>((_) => _safeNotifyListeners())
      ..on<TrackUnmutedEvent>((_) => _safeNotifyListeners())
      ..on<RoomDisconnectedEvent>((_) {
        _isConnected = false;
        _safeNotifyListeners();
      });
    _roomListener = listener;
  }

  Future<void> connectToSfuStage({
    required String roomName,
    required String participantIdentity,
    required String participantName,
    required SfuParticipantRole initialRole,
    String targetEmotion = 'Dramatic Intensity',
    bool preferRemoteLiveKitRoom = false,
    bool isVoiceOnlyMode = false,
  }) async {
    if (_isConnecting || _isDisposed) return;

    _isConnecting = true;
    _errorMessage = null;
    _role = initialRole;
    _isVoiceOnlyMode = isVoiceOnlyMode;
    _liveKitOwnsHardwareCamera = false;
    _safeNotifyListeners();

    try {
      final hasPermissions = await requestMediaPermissions();
      if (!hasPermissions || _isDisposed) {
        return;
      }

      final bool isGuestActor =
          AuthService.instance.isGuest ||
          participantIdentity.startsWith('guest_');
      if (_isVoiceOnlyMode) {
        _isCameraEnabled = false;
      } else {
        // Load active actor's v2 3-slot Fused 3D Facial Super-Template + legacy fallback
        try {
          _loadedFacialProfile =
              await CalibrationPersistenceService.instance.loadFacialProfile(
            profileId: participantIdentity,
            isGuest: isGuestActor,
          );
          final FusedFacialSuperTemplate? fusedFacial =
              _loadedFacialProfile?.fusedTemplate;
          _facialTelemetryEngine.setFusedFacialTemplate(fusedFacial);

          final baseline =
              await NeutralFaceBaselineStore.loadForProfile(participantIdentity) ??
                  await NeutralFaceBaselineStore.loadForCurrentActor() ??
                  fusedFacial?.toLegacyNeutralFaceBaseline();
          _facialTelemetryEngine.setNeutralBaseline(baseline);
        } catch (_) {}
        _facialTelemetryEngine.setStoneFacedMode(
          GameSettingsModal.latestConfig.stoneFacedNoLaughHazard,
        );
      }
      // Load active actor's v2 3-slot Fused Forensic Vocal Super-Template + legacy fallback
      try {
        _loadedVocalProfile =
            await CalibrationPersistenceService.instance.loadVocalProfile(
          profileId: participantIdentity,
          isGuest: isGuestActor,
        );
        final FusedVocalSuperTemplate? fusedVocal =
            _loadedVocalProfile?.fusedTemplate;
        final voiceBaseline =
            await VoiceBaselineStore.loadForProfile(participantIdentity) ??
                await VoiceBaselineStore.loadForCurrentActor() ??
                fusedVocal?.toLegacyVoiceBaseline();
        _audioProsodySampler.setVoiceBaseline(voiceBaseline);
      } catch (_) {}

      final client = supabaseOrNull;
      final bool useLiveKitAsSoleCameraOwner = !isVoiceOnlyMode &&
          preferRemoteLiveKitRoom &&
          _role == SfuParticipantRole.activePerformer &&
          AppConfig.hasLiveKitCloud &&
          client != null;

      // Single-Owner Android Hardware Rule:
      // - Solo / Pass-and-Play / Offline / Life Is Improv: `CameraController` owns
      //   the physical sensor directly at 1080p with `startImageStream` -> ML Kit.
      // - Active Remote LiveKit Room: LiveKit retains sole Android camera sensor
      //   ownership and feeds throttled 400ms frame captures into ML Kit without
      //   holding `CameraController` open simultaneously.
      if (_role == SfuParticipantRole.activePerformer &&
          !_isVoiceOnlyMode &&
          !useLiveKitAsSoleCameraOwner) {
        await _initializeHardwareCamera();
      } else if (_role != SfuParticipantRole.activePerformer) {
        _isCameraEnabled = false;
        _isMicEnabled = false;
      }

      // If LiveKit Cloud + Supabase Edge Function are configured, connect SFU
      if (AppConfig.hasLiveKitCloud && client != null && !_isDisposed) {
        try {
          final edgeHeaders =
              await EdgeSessionAuth.instance.buildAuthorizedEdgeHeaders();
          final response = await client.functions.invoke(
            'livekit-token',
            headers: edgeHeaders,
            body: {
              'room_name': roomName,
              'roomName': roomName,
              'identity': participantIdentity,
              'display_name': participantName,
              'participantName': participantName,
              'role': initialRole.name,
            },
          );
          final data = response.data;
          if (data is Map && data['token'] is String && !_isDisposed) {
            final roomOptions = RoomOptions(
              adaptiveStream: true,
              dynacast: true,
              defaultCameraCaptureOptions: CameraCaptureOptions(
                cameraPosition: _cameraPosition,
                params: VideoParametersPresets.h1080_169,
              ),
              defaultAudioCaptureOptions: const AudioCaptureOptions(
                noiseSuppression: true,
                echoCancellation: true,
                autoGainControl: true,
              ),
              defaultVideoPublishOptions: const VideoPublishOptions(
                simulcast: true,
                videoCodec: 'h264',
                backupVideoCodec: BackupVideoCodec(
                  enabled: true,
                  codec: 'vp8',
                ),
                videoEncoding: VideoEncoding(
                  maxBitrate: 2500 * 1000,
                  maxFramerate: 30,
                ),
              ),
            );

            final room = Room(roomOptions: roomOptions);
            _bindRoomListeners(room);
            final dynamic rawUrl = data['url'];
            final targetLiveKitUrl = (rawUrl is String &&
                    rawUrl.trim().startsWith('wss://'))
                ? rawUrl.trim()
                : AppConfig.liveKitUrl;
            await room.connect(targetLiveKitUrl, data['token'] as String);
            if (_isDisposed) {
              await room.disconnect();
              await room.dispose();
              return;
            }
            _room = room;
            _isConnected = true;

            if (_role == SfuParticipantRole.activePerformer) {
              try {
                await room.localParticipant
                    ?.setMicrophoneEnabled(_isMicEnabled);
              } catch (_) {}
              // Only open LiveKit's camera capturer when Hardware CameraController
              // is NOT active, preserving strict Single-Owner Android Hardware Rule
              final hasHwCam = _hwCameraController != null &&
                  _hwCameraController!.value.isInitialized;
              if (!hasHwCam && _isCameraEnabled && !_isVoiceOnlyMode) {
                try {
                  await room.localParticipant?.setCameraEnabled(true);
                  final videoPubs =
                      room.localParticipant?.videoTrackPublications ?? const [];
                  for (final pub in videoPubs) {
                    if (pub.track is LocalVideoTrack) {
                      _localVideoTrack = pub.track as LocalVideoTrack;
                      break;
                    }
                  }
                  if (_localVideoTrack != null) {
                    _liveKitOwnsHardwareCamera = true;
                    _is1080pOpticsActive = true;
                    _startLiveKitTelemetryLoop();
                  }
                } catch (_) {}
              }
            }
          }
        } catch (_) {
          // Non-fatal: continue with local hardware stage & recording
        }
      }

      if (_role == SfuParticipantRole.activePerformer &&
          !_isVoiceOnlyMode &&
          !_liveKitOwnsHardwareCamera &&
          !_isDisposed) {
        if (_hwCameraController == null ||
            !_hwCameraController!.value.isInitialized) {
          await _initializeHardwareCamera();
        }
        // Wait for the 10-second Pre-Roll Slate countdown to finish before rolling the 30s take
      }
    } catch (e) {
      if (_role == SfuParticipantRole.activePerformer &&
          !_isVoiceOnlyMode &&
          !_liveKitOwnsHardwareCamera &&
          !_isDisposed) {
        if (_hwCameraController == null ||
            !_hwCameraController!.value.isInitialized) {
          await _initializeHardwareCamera();
        }
        // Do not auto-record here; wait for 10-second Pre-Roll countdown to finish
      }
    } finally {
      _isConnecting = false;
      _safeNotifyListeners();
    }
  }

  /// Starts the lightweight 2-second Pre-Take Face Lighting & Mic Probe on
  /// `SoundstagePhase.scriptPrep` using the existing single-owner PCM pipeline.
  Future<void> startPreTakeHardwareProbe() async {
    if (_isDisposed || _isRecordingTake) return;
    _isPreTakeProbing = true;
    _audioProsodySampler.resetPreTakeProbe();
    if (!_isVoiceOnlyMode &&
        _isCameraEnabled &&
        _facialTelemetryEngine.isSupported) {
      _facialTelemetryEngine.startPreTakeProbe();
      final cam = _hwCameraController;
      if (cam != null && cam.value.isInitialized) {
        unawaited(_startHardwarePreRollImageStream(cam));
      }
    }
    if (!_liveKitOwnsHardwareCamera && _isMicEnabled) {
      unawaited(
        _forensicVocalEngine.startStreaming(
          captureWavBufferForGemini: false,
          resetFrames: true,
          enableVoiceProcessing: true,
          preferMicSource: true,
        ),
      );
    }
    _safeNotifyListeners();
  }

  /// CRITICAL HARDWARE LOCK: Releases the pre-take mic/luma probe cleanly
  /// BEFORE rolling starts so zero Android `AudioRecord` or CameraX contention
  /// occurs when `startRecordingTake()` acquires the live take stream.
  Future<void> releasePreTakeHardwareProbeBeforeRoll() async {
    _isPreTakeProbing = false;
    _facialTelemetryEngine.stopPreTakeProbe();
    if (!_isRecordingTake && _forensicVocalEngine.isStreaming) {
      try {
        await _forensicVocalEngine
            .stopStreaming()
            .timeout(const Duration(milliseconds: 1500));
      } catch (_) {}
      // Allow Android AudioRecord HAL to release cleanly before rolling starts
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    _audioProsodySampler.resetPreTakeProbe();
    _safeNotifyListeners();
  }

  /// Bluetooth / AirPods Audio Route Safeguard: cleanly re-binds the active
  /// audio capture pipeline with hardware AEC/AGC/NS when audio devices switch
  /// mid-session, preserving captured take audio and LiveKit room stability.
  Future<bool> handleAudioRouteChanged() async {
    if (_isDisposed) return false;
    if (!SoundstageAudioController.instance.bluetoothRouteGuardEnabled) {
      return false;
    }
    if (!_isMicEnabled) return false;

    bool rebound = false;
    if (_forensicVocalEngine.isStreaming) {
      rebound = await _forensicVocalEngine.rebindForAudioRouteChange(
        manageBluetooth: true,
      );
    }

    final localPart = _room?.localParticipant;
    if (localPart != null && _liveKitOwnsHardwareCamera) {
      try {
        await localPart.setMicrophoneEnabled(
          true,
          audioCaptureOptions: const AudioCaptureOptions(
            echoCancellation: true,
            autoGainControl: true,
            noiseSuppression: true,
          ),
        );
        rebound = true;
      } catch (_) {}
    }

    _safeNotifyListeners();
    return rebound;
  }

  /// Starts recording the live camera take on the S26 Ultra so it can be looped
  /// during Peer Judging in Part 4, while feeding silent ML Kit telemetry.
  Future<void> startRecordingTake({String targetEmotion = 'Dramatic Intensity'}) async {
    if (_isDisposed) return;
    _isPreTakeProbing = false;
    _facialTelemetryEngine.stopPreTakeProbe();
    SoundstageAudioController.instance.setLiveActingTakeActive(true);
    _takeStartEpochMs = DateTime.now().millisecondsSinceEpoch;
    _lastForensicVocalSummary = null;
    _lastForensicTakeWavBytes = null;
    _audioProsodySampler.startTake(startEpochMs: _takeStartEpochMs);
    if (!_isVoiceOnlyMode && _isCameraEnabled && _facialTelemetryEngine.isSupported) {
      _facialTelemetryEngine.setStoneFacedMode(
        GameSettingsModal.latestConfig.stoneFacedNoLaughHazard,
      );
      _facialTelemetryEngine.startTake(startEpochMs: _takeStartEpochMs);
    }
    _startTelemetricsSampling(targetEmotion: targetEmotion);

    // SINGLE MIC OWNER: When LiveKit SFU does not own the hardware mic, stream
    // 16kHz Mono PCM16 via `ForensicVocalEngine` (`record: ^6.2.1`) with live
    // hardware voice processing (AGC/AEC/NS) and AndroidAudioSource.mic first
    // so Co-Star speaker playback never clips or starves the actor's live mic.
    if (!_liveKitOwnsHardwareCamera && _isMicEnabled) {
      unawaited(
        _forensicVocalEngine.startStreaming(
          captureWavBufferForGemini: true,
          resetFrames: true,
          enableVoiceProcessing: true,
          preferMicSource: true,
        ),
      );
    }

    if (_liveKitOwnsHardwareCamera) {
      _startLiveKitTelemetryLoop();
      _isRecordingTake = true;
      _safeNotifyListeners();
      return;
    }

    final cam = _hwCameraController;
    if (cam == null || !cam.value.isInitialized || cam.value.isRecordingVideo) {
      _isRecordingTake = true;
      _safeNotifyListeners();
      return;
    }

    // Cleanly stop pre-roll image stream before starting MP4 recording so CameraX never deadlocks
    await _stopHardwareImageStreamSafely(cam);

    try {
      final bool streamTelemetry =
          !kIsWeb && !_isVoiceOnlyMode && _isCameraEnabled && _facialTelemetryEngine.isSupported;
      await cam.startVideoRecording(
        onAvailable: streamTelemetry ? _handleHardwareCameraImage : null,
      );
      _isRecordingTake = true;
      _safeNotifyListeners();
    } catch (_) {
      // Fallback to standard MP4 recording if device surface limits reject simultaneous onAvailable
      try {
        await cam.startVideoRecording();
      } catch (_) {}
      _isRecordingTake = true;
      _safeNotifyListeners();
    }
  }

  /// Stops video recording, releases the hardware camera so the video player
  /// decoder has exclusive access, and returns the local MP4 file path + raw bytes.
  Future<({String? filePath, Uint8List? bytes})> finishRecordingTake() async {
    if (_isFinishingTake) {
      return (filePath: _lastRecordedVideoPath, bytes: null);
    }
    _isFinishingTake = true;
    _stopTelemetricsSampling();
    _stopLiveKitTelemetryLoop();
    _facialTelemetryEngine.stopTake();
    _audioProsodySampler.stopTake();

    if (_forensicVocalEngine.isStreaming || _forensicVocalEngine.frameCount > 0) {
      try {
        await _forensicVocalEngine
            .stopStreaming()
            .timeout(const Duration(seconds: 2));
        _lastForensicVocalSummary = _forensicVocalEngine.buildSummary(
          knownNoiseFloorDbfs:
              _loadedVocalProfile?.fusedTemplate?.noiseFloorDbfs.mean,
        );
        final Uint8List wav = await _forensicVocalEngine
            .exportCapturedTakeWavBytesAsync(
              maxBytes: 1450 * 1024,
            )
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () => Uint8List(0),
            );
        _lastForensicTakeWavBytes = wav.isNotEmpty ? wav : null;
      } catch (_) {}
    }

    String? recordedPath = _lastRecordedVideoPath;
    Uint8List? recordedBytes;

    try {
      final cam = _hwCameraController;
      if (cam != null && cam.value.isInitialized) {
        await _stopHardwareImageStreamSafely(cam);
        if (cam.value.isRecordingVideo) {
          try {
            final xfile = await cam
                .stopVideoRecording()
                .timeout(const Duration(seconds: 2));
            _isRecordingTake = false;
            recordedPath = xfile.path;
            _lastRecordedVideoPath = recordedPath;
            recordedBytes = await xfile
                .readAsBytes()
                .timeout(const Duration(seconds: 2));
          } catch (_) {}
        }
        try {
          await cam
              .setFlashMode(hw_cam.FlashMode.off)
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
      }

      // Release hardware camera before navigating to TriModalJudgingScreen
      // so VideoPlayerController has clean hardware decoder access on Android.
      final oldController = _hwCameraController;
      _hwCameraController = null;
      _isRecordingTake = false;
      _isRearTorchEnabled = false;
      _safeNotifyListeners();
      try {
        await oldController?.dispose().timeout(const Duration(seconds: 2));
      } catch (_) {}

      return (filePath: recordedPath, bytes: recordedBytes);
    } finally {
      SoundstageAudioController.instance.setLiveActingTakeActive(false);
      _isFinishingTake = false;
      _safeNotifyListeners();
    }
  }

  /// Re-initializes the hardware camera when returning to the stage after judging.
  Future<void> resumeStageAfterJudging({
    String targetEmotion = 'Dramatic Intensity',
  }) async {
    if (_isDisposed || _role != SfuParticipantRole.activePerformer) return;
    if (_hwCameraController == null ||
        !_hwCameraController!.value.isInitialized) {
      await _initializeHardwareCamera();
      _startTelemetricsSampling(targetEmotion: targetEmotion);
      await startRecordingTake();
    }
  }

  /// Restores hardware camera preview cleanly after the app returns from true
  /// backgrounding or a phone call by tearing down any stale SurfaceTexture
  /// and cleanly rebuilding `CameraController` (never calling `resumePreview()`).
  Future<void> resumeCameraPreviewAfterBackground() async {
    if (_isDisposed ||
        _isVoiceOnlyMode ||
        !_isCameraEnabled ||
        _role != SfuParticipantRole.activePerformer ||
        _liveKitOwnsHardwareCamera) {
      return;
    }
    final oldCam = _hwCameraController;
    _hwCameraController = null;
    _isRecordingTake = false;
    _safeNotifyListeners();
    await _stopHardwareImageStreamSafely(oldCam);
    try {
      await oldCam?.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (_isDisposed) return;
    try {
      await _initializeHardwareCamera().timeout(const Duration(seconds: 3));
    } catch (_) {}
    _safeNotifyListeners();
  }

  Future<void> promoteToActivePerformer({
    String targetEmotion = 'Dramatic Intensity',
  }) async {
    if (_isDisposed) return;
    _role = SfuParticipantRole.activePerformer;
    _isCameraEnabled = true;
    _isMicEnabled = true;
    if (_hwCameraController == null ||
        !_hwCameraController!.value.isInitialized) {
      await _initializeHardwareCamera();
    }
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(true);
    } catch (_) {}
    _startTelemetricsSampling(targetEmotion: targetEmotion);
    await startRecordingTake();
    _safeNotifyListeners();
  }

  Future<void> demoteToRemoteSpectator() async {
    if (_isDisposed) return;
    _role = SfuParticipantRole.remoteSpectator;
    _stopTelemetricsSampling();
    _stopLiveKitTelemetryLoop();
    _facialTelemetryEngine.stopTake();
    _audioProsodySampler.stopTake();
    _isCameraEnabled = false;
    _isMicEnabled = false;
    _isRearTorchEnabled = false;

    final oldCam = _hwCameraController;
    _hwCameraController = null;
    _isRecordingTake = false;
    _safeNotifyListeners();
    await _stopHardwareImageStreamSafely(oldCam);
    try {
      if (oldCam != null &&
          oldCam.value.isInitialized &&
          oldCam.value.isRecordingVideo) {
        await oldCam.stopVideoRecording();
      }
      await oldCam?.setFlashMode(hw_cam.FlashMode.off);
      await oldCam?.dispose();
    } catch (_) {}

    try {
      await _localVideoTrack?.mute();
      await _localAudioTrack?.mute();
      await _room?.localParticipant?.setCameraEnabled(false);
      await _room?.localParticipant?.setMicrophoneEnabled(false);
    } catch (_) {}
    _safeNotifyListeners();
  }

  Future<void> toggleCamera() async {
    if (_isDisposed) return;
    _isCameraEnabled = !_isCameraEnabled;
    _safeNotifyListeners();

    if (!_liveKitOwnsHardwareCamera && !_isVoiceOnlyMode) {
      if (_isCameraEnabled) {
        if (_hwCameraController == null ||
            !_hwCameraController!.value.isInitialized) {
          try {
            await _initializeHardwareCamera()
                .timeout(const Duration(seconds: 3));
          } catch (_) {}
        }
      } else {
        final oldCam = _hwCameraController;
        _hwCameraController = null;
        _isRearTorchEnabled = false;
        _safeNotifyListeners();
        await _stopHardwareImageStreamSafely(oldCam);
        try {
          await oldCam?.dispose().timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
    }

    try {
      if (_isCameraEnabled) {
        await _localVideoTrack?.unmute();
      } else {
        await _localVideoTrack?.mute();
      }
      if (_hwCameraController == null) {
        await _room?.localParticipant?.setCameraEnabled(_isCameraEnabled);
      }
    } catch (_) {}
    _safeNotifyListeners();
  }

  Future<void> toggleMicrophone() async {
    if (_isDisposed) return;
    _isMicEnabled = !_isMicEnabled;
    _safeNotifyListeners();

    try {
      if (_isMicEnabled) {
        await _localAudioTrack?.unmute();
      } else {
        await _localAudioTrack?.mute();
      }
      await _room?.localParticipant?.setMicrophoneEnabled(_isMicEnabled);
    } catch (_) {}
    _safeNotifyListeners();
  }

  Future<void> switchCameraLens() async {
    if (_isDisposed || _isSwitchingCamera || _isVoiceOnlyMode) return;
    _isSwitchingCamera = true;
    try {
      _isRearTorchEnabled = false;
      final wasRecording = _isRecordingTake;
      await _stopHardwareImageStreamSafely(_hwCameraController);
      if (wasRecording &&
          _hwCameraController != null &&
          _hwCameraController!.value.isInitialized &&
          _hwCameraController!.value.isRecordingVideo) {
        try {
          final xfile = await _hwCameraController!.stopVideoRecording();
          _lastRecordedVideoPath = xfile.path;
        } catch (_) {}
        _isRecordingTake = false;
      }

      if (!_liveKitOwnsHardwareCamera && _availableCameras.length > 1) {
        _selectedCameraIdx = (_selectedCameraIdx + 1) % _availableCameras.length;
        await _startHardwareCameraAtIndex(_selectedCameraIdx);
        if (wasRecording) {
          await startRecordingTake();
        }
      } else {
        _cameraPosition = _cameraPosition == CameraPosition.front
            ? CameraPosition.back
            : CameraPosition.front;
      }

      try {
        await _localVideoTrack?.setCameraPosition(_cameraPosition);
      } catch (_) {}
    } finally {
      _isSwitchingCamera = false;
      _safeNotifyListeners();
    }
  }

  void _startTelemetricsSampling({required String targetEmotion}) {
    _telemetricsTimer?.cancel();
    _capturedSamples.clear();
    _performanceElapsedSeconds = 0;
    _playerActiveSpeakingSeconds = 0;

    _telemetricsTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (_isDisposed) {
        _stopTelemetricsSampling();
        return;
      }
      // Freeze the 30s take countdown & 15s curveball timer while Co-Star or
      // Director Intercom MP3 dialogue is speaking so the actor never loses
      // acting seconds during setup lines.
      if (_isTakeCountdownPaused) {
        _safeNotifyListeners();
        return;
      }
      _performanceElapsedSeconds += 1;
      _playerActiveSpeakingSeconds += 1;
      final liveMic = sampleLiveMicrophoneDb();
      final double dynamicDb = liveMic.isHardware ? liveMic.db : -60.0;
      _capturedSamples.add(
        TelemetricsFrameSample(
          elapsedSeconds: _performanceElapsedSeconds,
          audioDecibels: dynamicDb,
          targetEmotion: targetEmotion,
          capturedAt: DateTime.now().toUtc(),
        ),
      );
      _safeNotifyListeners();
    });
  }

  void _stopTelemetricsSampling() {
    _telemetricsTimer?.cancel();
    _telemetricsTimer = null;
  }

  Future<void> leaveSfuStage() async {
    _stopTelemetricsSampling();
    _stopLiveKitTelemetryLoop();
    _facialTelemetryEngine.stopTake();
    _audioProsodySampler.stopTake();
    final oldCam = _hwCameraController;
    _hwCameraController = null;
    _isRecordingTake = false;
    _isRearTorchEnabled = false;
    _liveKitOwnsHardwareCamera = false;
    await _stopHardwareImageStreamSafely(oldCam);
    try {
      if (oldCam != null &&
          oldCam.value.isInitialized &&
          oldCam.value.isRecordingVideo) {
        await oldCam.stopVideoRecording();
      }
    } catch (_) {}
    try {
      await oldCam?.setFlashMode(hw_cam.FlashMode.off);
    } catch (_) {}
    try {
      await oldCam?.dispose();
    } catch (_) {}

    final videoTrack = _localVideoTrack;
    final audioTrack = _localAudioTrack;
    _localVideoTrack = null;
    _localAudioTrack = null;
    try {
      await videoTrack?.stop();
      await audioTrack?.stop();
    } catch (_) {}

    final listener = _roomListener;
    _roomListener = null;
    try {
      await listener?.dispose();
    } catch (_) {}

    final currentRoom = _room;
    _room = null;
    _isConnected = false;
    try {
      await currentRoom?.localParticipant?.setCameraEnabled(false);
      await currentRoom?.localParticipant?.setMicrophoneEnabled(false);
    } catch (_) {}
    try {
      await currentRoom?.disconnect();
      await currentRoom?.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    _isDisposed = true;
    _forensicVocalEngine.removeListener(_onForensicVocalEngineUpdate);
    unawaited(_forensicVocalEngine.stopStreaming());
    _forensicVocalEngine.dispose();
    unawaited(leaveSfuStage());
    unawaited(_facialTelemetryEngine.dispose());
    super.dispose();
  }
}

class LiveKitSoundstageScreen extends StatefulWidget {
  final LobbySession lobbySession;
  final String localUserId;
  final String localDisplayName;
  final String? openCoStarChallengeTakeId;
  final String? openCoStarLeadAHandle;
  final bool isQuickPlayMode;
  final String? storyEpisodeId;
  final bool returnVerdictScore;
  final OnlineTurnSyncController? turnSyncController;
  final bool isAudiencePeekMode;
  final double? previousTakeScore;
  final Map<String, double>? previousPillarScores;
  final int retakeAttemptNumber;
  final String? previousCoachingTip;

  const LiveKitSoundstageScreen({
    super.key,
    required this.lobbySession,
    required this.localUserId,
    required this.localDisplayName,
    this.openCoStarChallengeTakeId,
    this.openCoStarLeadAHandle,
    this.isQuickPlayMode = false,
    this.storyEpisodeId,
    this.returnVerdictScore = false,
    this.turnSyncController,
    this.isAudiencePeekMode = false,
    this.previousTakeScore,
    this.previousPillarScores,
    this.retakeAttemptNumber = 1,
    this.previousCoachingTip,
  });

  @override
  State<LiveKitSoundstageScreen> createState() =>
      _LiveKitSoundstageScreenState();
}

class _LiveKitSoundstageScreenState extends State<LiveKitSoundstageScreen>
    with WidgetsBindingObserver {
  late final WebRtcStageManager _stageManager;
  late final PageController _panoramicPageController =
      PageController(initialPage: widget.isAudiencePeekMode ? 2 : 1);
  late int _activePanoramicTab = widget.isAudiencePeekMode ? 2 : 1;
  late bool _duetModeEnabled = widget.openCoStarChallengeTakeId != null ||
      GameSettingsModal.latestConfig.screenTestDuetMode;
  bool _improvTwistTriggered = false;
  bool _isImprovTwistCompacted = false;
  Timer? _improvTwistCompactTimer;
  String? _activeImprovTwistPrompt;
  bool _showSpectatorHypeDeck = true;

  // Fixture #4: Break Character / Stone-Faced No-Laugh Hazard State
  bool _characterBrokenTriggered = false;

  // Fixture #5: 1.2s Diagonal Boondocks Persona Cut-In State
  bool _showPersonaCutIn = false;
  String _personaCutInBanner = '+150 METHOD STREAK';
  Timer? _personaCutInTimer;
  bool _tenSecStreakCutInFired = false;

  // Fixture #7: Standing Ovation Crowd Combo (1.15x) State
  DateTime? _curveballFiredAt;
  int _postCurveballHypeCount = 0;
  bool _standingOvationComboActive = false;

  // Fixture #12: Keyboard Focus Node for Samsung DeX / Desktop Web
  final FocusNode _stageKeyboardFocusNode = FocusNode();

  // Fixture #15 (Part B): "Life Is Improv" Stealth / POV Mode State
  bool _stealthDimmedHudMode = false;
  bool _lifeImprov15sEscalationFired = false;

  // Live Spectator "Heckle, Hype & Curveball" Reaction State
  RealtimeChannel? _hypeRealtimeChannel;
  int _goldenRoseCount = 0;
  int _tomatoSplatCount = 0;
  int _standingOvationCount = 0;
  String? _latestReactionBanner;
  Color _latestReactionColor = const Color(0xFFFFD700);
  DateTime? _lastTomatoSplatAt;
  DateTime? _lastStandingOvationAt;
  Timer? _reactionClearTimer;

  // Phase 3 Feature 5: Couch & Multiplayer "Director's Twist" Tarot Deck State
  final Map<String, int> _directorsTwistVoteCounts = <String, int>{};
  String? _localVotedTwistId;
  DirectorsTwistCard? _activeDirectorsTwist;
  bool _showDirectorsTwistSlash = false;
  int _directorsTwistSlashSeq = 0;

  // 4-State Soundstage Lifecycle (scriptPrep -> countdown -> rolling -> completed)
  SoundstagePhase _stagePhase = SoundstagePhase.scriptPrep;
  late final VoiceTeleprompterAligner _voiceAligner;
  late final SinglePlayerDialogueDirector _dialogueDirector;
  VoiceBaseline? _loadedVoiceBaseline;
  bool _coStarVoiceEnabled = true;
  bool _countdown321Enabled = true;
  int? _onlinePrepCapSecondsLeft;
  Timer? _onlinePrepCapTimer;
  final Map<int, GlobalKey> _teleprompterWordKeys = <int, GlobalKey>{};
  int _lastScrolledWordIndex = -1;

  // Zero-Clutter 85%+ Unobstructed Viewfinder Corner HUD & Teleprompter Prefs
  TeleprompterPosition _teleprompterPosition =
      TeleprompterPosition.topLensAdjacent;
  double _teleprompterFontSize = 15.0;
  double _teleprompterOpacity = 0.56;
  bool _showStageControlsSheet = false;
  bool _showAudienceFxPopover = false;
  final GlobalKey<DisappearingAiTipBoxState> _stageTipBoxKey =
      GlobalKey<DisappearingAiTipBoxState>();

  // v8.0 Guided 5-Beat Soundstage State (Practice Run, Curveball Foreshadow, 1.75s Final Look Hold, Beat 5 Progress)
  bool _isPracticeRunActive = false;
  bool _curveballForeshadowActive = false;
  int _curveballForeshadowCountdown = 2;
  Timer? _curveballForeshadowTimer;
  Timer? _finalLookHoldTimer;
  double _wrappingHoldProgress = 0.0;
  final ValueNotifier<double> _wrappingHoldProgressNotifier =
      ValueNotifier<double>(0.0);
  bool _isWrappingTake = false;
  bool _needsMediaRebuildOnResume = false;
  Timer? _lifecycleResumeTimer;
  int _lastStageUiRebuildMs = 0;
  int _lastVoiceUiRebuildMs = 0;
  bool _isRoomNoiseSniffRunning = false;
  String _completedProgressStage = 'Saving clip...';

  // Countdown & legacy rules timer handles
  bool _isRulesBriefingActive = false;
  Timer? _rulesBriefingTimer;
  int _preRollSecondsLeft = 3;
  Timer? _preRollTimer;

  bool get _isPreRolling =>
      _stagePhase == SoundstagePhase.scriptPrep ||
      _stagePhase == SoundstagePhase.countdown;

  ModeSetupConfig get _activeModeSetup =>
      ModeSetupController.instance.activeConfigFor(
        _isSinglePlayerSession
            ? ModeSetupScope.singlePlayer
            : ModeSetupScope.multiplayer,
      );

  bool get _isWrapWhenDone =>
      _activeModeSetup.pacingMode == TakePacingMode.wrapWhenDone;

  int get _activeTakeCeilingSeconds {
    final cfg = _activeModeSetup;
    if (cfg.pacingMode == TakePacingMode.wrapWhenDone) {
      final scene = widget.lobbySession.activeScene;
      final playerScript = _resolvePlayerScriptForTeleprompter(scene);
      final wordCount = playerScript
          .replaceAll(RegExp(r'\[[^\]]+\]'), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.trim().isNotEmpty)
          .length;
      final liveDialogue = _resolveLiveDialogueExpectation(scene);
      final double coStarSec = liveDialogue.coStarLine.isNotEmpty
          ? (liveDialogue.coStarLine.split(RegExp(r'\s+')).length / 2.4)
              .clamp(3.0, 12.0)
              .toDouble()
          : 0.0;
      return cfg.computeWrapSafetyCeilingSeconds(
        playerWordCount: wordCount,
        coStarAudioSeconds: coStarSec,
      );
    }
    return cfg.pacingMode.fixedSeconds ?? 30;
  }

  bool get _isActorBiometricCalibrated =>
      _stageManager.facialTelemetryEngine.hasCustomBaseline ||
      _stageManager.fusedFacialTemplate != null ||
      _stageManager.fusedVocalTemplate != null ||
      (_loadedVoiceBaseline != null &&
          _loadedVoiceBaseline!.sampleCount > 0);

  double get _actorCalibrationQualityScore {
    double score = 0.0;
    final face = _stageManager.fusedFacialTemplate;
    final vocal = _stageManager.fusedVocalTemplate;
    if (face != null && face.slotsUsed > 0) {
      score += 0.50;
    } else if (_stageManager.facialTelemetryEngine.hasCustomBaseline) {
      score += 0.35;
    }
    if (vocal != null && vocal.slotsUsed > 0) {
      score += 0.50;
    } else if (_loadedVoiceBaseline != null &&
        _loadedVoiceBaseline!.sampleCount > 0) {
      score += 0.35;
    }
    return score.clamp(0.0, 1.0).toDouble();
  }

  // Smart 2.5-Second End-of-Scene Auto-Cut Detector State
  bool _actorFinishedLinesHoldActive = false;
  int _postSpeechSilenceMs = 0;

  // Stage FX & AI Co-Star Vocal State
  bool _paparazziFrenzyActive = false;
  bool _velvetCarpetVignetteActive = false;
  bool _coStarLeadBSpoken = false;
  bool _coStarSpeakingNow = false;
  bool _autoCutTriggeredAt30s = false;

  // Prevent duplicate verdict navigation between auto-cut & broadcast
  bool _isNavigatingToVerdict = false;

  // VU Meter Dynamic Dancing Animation (isolated ValueNotifier — zero root setState)
  Timer? _vuModulationTimer;
  double _vuDancingOffset = 0.0;
  final ValueNotifier<double> _vuDancingOffsetNotifier =
      ValueNotifier<double>(0.0);

  // Pro Studio Optics HUD State (Tap-to-Focus Reticle, Exposure Slider, Pinch-to-Zoom Pill)
  Offset? _focusReticleNormalized;
  bool _showFocusReticle = false;
  Timer? _focusReticleTimer;
  double _scaleStartZoom = 1.0;
  bool _showZoomPill = false;
  Timer? _zoomPillTimer;

  // Phase 2: Bluetooth / AirPods Audio Route Safeguard & Pre-Take Probe Handoff
  final StudioAudioRouteMonitor _audioRouteMonitor = StudioAudioRouteMonitor();
  bool _showAudioRouteUpdatedPill = false;
  Timer? _audioRoutePillTimer;
  bool _isReleasingPreTakeProbe = false;

  LobbyPlayer? get _activeCastPlayer {
    final roster = widget.lobbySession.players;
    if (roster.isEmpty) return null;
    final int idx = widget.lobbySession.currentPlayerIndex
        .clamp(0, roster.length - 1)
        .toInt();
    return roster[idx];
  }

  String get _currentPerformerDisplayName =>
      _activeCastPlayer?.displayName ?? widget.localDisplayName;

  String get _currentPerformerUserId =>
      _activeCastPlayer?.userId ?? widget.localUserId;

  bool get _isPassAndPlayOrAiTurn =>
      _currentPerformerUserId.startsWith('local-player-') ||
      _currentPerformerUserId.startsWith('ai-costar-') ||
      _currentPerformerUserId.startsWith('local_p_') ||
      widget.lobbySession.players.length <= 1;

  bool get _isLocalDevicePerformer =>
      !widget.isAudiencePeekMode &&
      (widget.localUserId == _currentPerformerUserId || _isPassAndPlayOrAiTurn);

  bool get _isSinglePlayerSession =>
      widget.storyEpisodeId != null ||
      widget.isQuickPlayMode ||
      _isPassAndPlayOrAiTurn;

  bool get _isOnlineMultiplayerPrep =>
      widget.turnSyncController != null && !_isSinglePlayerSession;

  String _resolvePlayerScriptForTeleprompter(ScenePrompt? scene) {
    if (scene == null) return '';
    if (_duetModeEnabled && scene.duetLeadA.trim().isNotEmpty) {
      return scene.duetLeadA.trim();
    }
    return scene.promptScript.trim();
  }

  static const List<String> _improvTwistDirectives = <String>[
    'NOW DELIVER THE NEXT LINE AS IF YOU\'RE HIDING A SECRET!',
    'SWITCH TO WHISPERED INTENSITY & LOCK EYES WITH THE LENS!',
    'DELIVER THIS BEAT WITH SUDDEN EUPHORIC REALIZATION!',
    'ACT AS IF TIME IS RUNNING OUT IN 5 SECONDS!',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    QaBugReporterOverlay.setAutoDockedForFocusMode(true);
    unawaited(_enableStageWakelock());
    // Strictly silence all background music, stingers, and auxiliary players upon entering Live Soundstage
    SoundstageAudioController.instance.silenceMusicForSetupOrGameRoom(
      isLiveSoundstage: true,
    );
    unawaited(
      SoundstageAudioController.instance.stopAllMusicAndSfx(
        markSilentLiveStage: true,
      ),
    );
    _stageManager = WebRtcStageManager();
    _stageManager.addListener(_onStageUpdated);
    _stageManager.onForensicVocalDbfs = (double liveDbfs) {
      if (!mounted || _stagePhase != SoundstagePhase.rolling) return;
      final bool coStarActive = _dialogueDirector.isCoStarSpeaking ||
          _dialogueDirector.isIntercomSpeaking;
      final double mouthAperture =
          _stageManager.facialTelemetryEngine.hasRecentMouthActivity
              ? 0.22
              : 0.0;
      _voiceAligner.ingestLiveMicTelemetry(
        dbFs: liveDbfs,
        mouthAperture: mouthAperture,
        isCoStarSpeaking: coStarActive,
      );
    };

    final ModeSetupConfig setupCfg = _activeModeSetup;
    _teleprompterPosition =
        setupCfg.teleprompterPlacement == TeleprompterPlacement.underLensStrip
            ? TeleprompterPosition.topLensAdjacent
            : TeleprompterPosition.lowerThird;
    _coStarVoiceEnabled = setupCfg.aiCoStarReaderEnabled;
    _showSpectatorHypeDeck = setupCfg.audienceHypeDeckEnabled;
    if (setupCfg.duetSplitScreenEnabled) {
      _duetModeEnabled = true;
    }

    _voiceAligner = VoiceTeleprompterAligner();
    _voiceAligner.addListener(_onVoiceOrDialogueUpdated);
    _voiceAligner.prepareScript(
      _resolvePlayerScriptForTeleprompter(widget.lobbySession.activeScene),
      autoPaceFallback: GameSettingsModal.latestConfig.teleprompterAutoPaceFallback,
      takeDurationMs: _activeTakeCeilingSeconds * 1000,
    );

    _dialogueDirector = SinglePlayerDialogueDirector();
    _dialogueDirector.canPlayPrepBriefing = () =>
        mounted && _stagePhase == SoundstagePhase.scriptPrep;
    _dialogueDirector.canPlayStageDialogue = () =>
        mounted &&
        _stagePhase == SoundstagePhase.rolling &&
        _stageManager.isRecordingTake;
    _dialogueDirector.addListener(_onVoiceOrDialogueUpdated);
    unawaited(_dialogueDirector.ensureManifestLoaded());
    unawaited(_loadActorVoiceBaseline());

    _initializeStageAfterPermissions();
    _bindSpectatorHypeRealtimeChannel();
    _startVuMeterModulation();
    _audioRouteMonitor.start(
      isGuardEnabled: () =>
          SoundstageAudioController.instance.bluetoothRouteGuardEnabled,
      onAudioRouteChanged: _onHardwareAudioRouteChanged,
    );
  }

  Future<void> _onHardwareAudioRouteChanged(String routeSummary) async {
    if (!mounted) return;
    if (!SoundstageAudioController.instance.bluetoothRouteGuardEnabled) {
      return;
    }
    await _stageManager.handleAudioRouteChanged();
    if (!mounted) return;
    _audioRoutePillTimer?.cancel();
    setState(() {
      _showAudioRouteUpdatedPill = true;
    });
    _audioRoutePillTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _showAudioRouteUpdatedPill = false;
      });
    });
  }

  Future<void> _loadActorVoiceBaseline() async {
    try {
      final profile = AuthService.instance.currentProfile;
      final voiceKey = VoiceBaselineStore.resolveProfileKey(profile);
      final saved = await VoiceBaselineStore.loadForProfile(voiceKey);
      final vocalProfileV2 =
          await CalibrationPersistenceService.instance.loadVocalProfile(
        profileId: voiceKey,
        isGuest: AuthService.instance.isGuest || voiceKey.startsWith('guest_'),
      );
      if (!mounted) return;
      _loadedVoiceBaseline =
          saved ?? vocalProfileV2.fusedTemplate?.toLegacyVoiceBaseline();
      _voiceAligner.updateVoiceBaseline(_loadedVoiceBaseline);
      if (vocalProfileV2.fusedTemplate != null) {
        _voiceAligner.setCalibratedVocalPacing(
          speechRateSyllablesPerSec:
              vocalProfileV2.fusedTemplate!.speechRateSyllablesPerSec.mean,
          noiseFloorDbfs: vocalProfileV2.fusedTemplate!.noiseFloorDbfs.mean,
        );
      }
    } catch (_) {}
  }

  void _onVoiceOrDialogueUpdated() {
    if (!mounted) return;
    if (_stagePhase == SoundstagePhase.rolling) {
      final bool dialogueActive = _dialogueDirector.isCoStarSpeaking ||
          _dialogueDirector.isIntercomSpeaking;
      _stageManager.setTakeCountdownPaused(dialogueActive);
    }
    final int activeIdx = _voiceAligner.currentWordIndex;
    if (activeIdx != _lastScrolledWordIndex &&
        _stagePhase == SoundstagePhase.rolling) {
      _lastScrolledWordIndex = activeIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final key = _teleprompterWordKeys[activeIdx];
        final ctx = key?.currentContext;
        if (ctx != null) {
          try {
            Scrollable.ensureVisible(
              ctx,
              alignment: 0.45,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
            );
          } catch (_) {}
        }
      });
    }
    // ZeroLagTeleprompter listens directly to _voiceAligner; throttle root HUD
    // rebuilds to <= 15 Hz (>= 66ms) so CameraX & UI thread never saturate.
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastVoiceUiRebuildMs >= 66) {
      _lastVoiceUiRebuildMs = nowMs;
      setState(() {});
    }
  }

  Future<void> _enableStageWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  Future<void> _initializeStageAfterPermissions() async {
    final isPerformerRole = _isLocalDevicePerformer;
    final cfg = GameSettingsModal.latestConfig;
    final bool preferRemoteLiveKitRoom = !_isPassAndPlayOrAiTurn &&
        cfg.turnMode != 'pass_and_play' &&
        !cfg.lifeIsImprovMode;
    await _stageManager.connectToSfuStage(
      roomName: widget.lobbySession.livekitRoomName,
      participantIdentity:
          isPerformerRole ? _currentPerformerUserId : widget.localUserId,
      participantName:
          isPerformerRole ? _currentPerformerDisplayName : widget.localDisplayName,
      initialRole: isPerformerRole
          ? SfuParticipantRole.activePerformer
          : SfuParticipantRole.remoteSpectator,
      targetEmotion: widget.lobbySession.activeScene?.emotionalTarget ??
          'Dramatic Intensity',
      preferRemoteLiveKitRoom: preferRemoteLiveKitRoom,
      isVoiceOnlyMode: cfg.voiceOnlyRadioDrama,
    );
    if (!mounted) return;
    if (widget.isAudiencePeekMode || !isPerformerRole) {
      setState(() {
        _stagePhase = SoundstagePhase.rolling;
        _isRulesBriefingActive = false;
      });
      return;
    }
    _enterScriptPrepPhase();
  }

  GameModeAckContext _resolveAckMode() {
    final cfg = GameSettingsModal.latestConfig;
    final scene = widget.lobbySession.activeScene;
    if (widget.storyEpisodeId != null) {
      return _duetModeEnabled
          ? GameModeAckContext.screenTestDuet
          : GameModeAckContext.storyMode;
    }
    if (cfg.lifeIsImprovMode ||
        (scene?.id.startsWith('life_improv_') ?? false)) {
      return GameModeAckContext.lifeIsImprovDare;
    }
    if (cfg.voiceOnlyRadioDrama) {
      return GameModeAckContext.voiceOnlyRadio;
    }
    if (cfg.threeActBlockbusterTournament) {
      return GameModeAckContext.threeActTournament;
    }
    if (widget.lobbySession.id.startsWith('cattle_call_')) {
      return GameModeAckContext.dailyCattleCall;
    }
    if (widget.lobbySession.id.startsWith('couch_qp_') ||
        widget.lobbySession.roomCode.startsWith('COUCH')) {
      return GameModeAckContext.couchPassAndPlay;
    }
    if (widget.isQuickPlayMode) {
      return GameModeAckContext.quickPlaySolo;
    }
    if (scene?.is18Plus == true) {
      return GameModeAckContext.midnightSpeakeasy;
    }
    if (_duetModeEnabled || cfg.screenTestDuetMode) {
      return GameModeAckContext.screenTestDuet;
    }
    if (widget.turnSyncController != null) {
      return GameModeAckContext.onlineMultiplayer;
    }
    if (widget.lobbySession.players.length > 1) {
      return GameModeAckContext.couchPassAndPlay;
    }
    return GameModeAckContext.sceneVault;
  }

  int get _currentAckPlayerNumber {
    if (widget.turnSyncController != null) {
      return widget.turnSyncController!.activeTurnIndex + 1;
    }
    return math.max(1, widget.lobbySession.currentPlayerIndex + 1);
  }

  int get _totalAckPlayersCount {
    if (widget.turnSyncController != null &&
        widget.turnSyncController!.castOrder.isNotEmpty) {
      return widget.turnSyncController!.castOrder.length;
    }
    return math.max(1, widget.lobbySession.players.length);
  }

  String? _resolveActOrRoundLabel() {
    final String? storyEpisodeId = widget.storyEpisodeId;
    if (storyEpisodeId != null) {
      final StoryEpisode ep = StoryCatalog.byId(storyEpisodeId);
      return 'EP ${ep.episodeNumber} · ACT ${ep.actNumber}';
    }
    if (GameSettingsModal.latestConfig.threeActBlockbusterTournament) {
      final int act =
          widget.lobbySession.roundNumber.clamp(1, 3).toInt();
      return act == 1
          ? 'ACT I · SOLO'
          : (act == 2 ? 'ACT II · DUETS' : 'ACT III · FINALE');
    }
    return 'ROUND ${widget.lobbySession.roundNumber}';
  }

  void _syncLocalObserverState(String actionLabel, {int? secondsRemaining}) {
    if (widget.turnSyncController != null) {
      return;
    }
    final int playerNum = _currentAckPlayerNumber;
    final int total = _totalAckPlayersCount;
    final int completed = math.max(0, playerNum - 1).clamp(0, total).toInt();
    UniversalStepAckBus.instance.updateObserverState(
      LiveTurnObserverState(
        isActive: true,
        mode: _resolveAckMode(),
        activePlayerNumber: playerNum,
        activePlayerHandle: UniversalStepAckBus.formatHandle(
          _currentPerformerDisplayName,
          fallbackPlayerNumber: playerNum,
        ),
        activeActionLabel: actionLabel,
        secondsRemaining: secondsRemaining,
        completedPlayersCount: completed,
        totalPlayersCount: total,
        localViewerPlayerNumber: playerNum,
        localViewerHasFinished: false,
        actOrRoundLabel: _resolveActOrRoundLabel(),
      ),
    );
  }

  Future<void> _runSilentPreTakeRoomNoiseSniff() async {
    if (!mounted || _isRoomNoiseSniffRunning) return;
    _isRoomNoiseSniffRunning = true;
    try {
      await _stageManager.startPreTakeHardwareProbe();
      if (!mounted || _stagePhase != SoundstagePhase.scriptPrep) return;
      final double lockedFloorDb = await _stageManager.forensicVocalEngine
          .runAmbientRoomNoiseSniff(
            duration: const Duration(milliseconds: 1500),
          )
          .timeout(
            const Duration(milliseconds: 2200),
            onTimeout: () =>
                _stageManager.forensicVocalEngine.liveNoiseFloorDbfs,
          );
      if (!mounted) return;
      _voiceAligner.applyAmbientRoomFloorDb(lockedFloorDb);
      _stageManager.audioProsodySampler.setSessionNoiseFloorDb(
        lockedFloorDb,
        personalVoiceOffsetDb:
            _voiceAligner.adaptiveProfile.personalVoiceOffsetDb,
      );
      setState(() {});
    } catch (_) {
    } finally {
      _isRoomNoiseSniffRunning = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  /// Enters the untimed Script Prep & Rehearsal Gate (camera recording OFF,
  /// countdown PAUSED). Unlimited time in Single-Player Story Mode, Quick Play,
  /// and Couch Pass & Play; optional 60s host-safe cap only in online rooms.
  void _enterScriptPrepPhase() {
    UniversalStepAckBus.instance.setActivelyRecordingLiveTake(false);
    _preRollTimer?.cancel();
    _preRollTimer = null;
    _rulesBriefingTimer?.cancel();
    _rulesBriefingTimer = null;
    _onlinePrepCapTimer?.cancel();
    _onlinePrepCapTimer = null;
    _isWrappingTake = false;
    _voiceAligner.detachPcmStream();
    unawaited(_voiceAligner.resetForNewTake());
    unawaited(_dialogueDirector.stopAllDialogue());
    _dialogueDirector.resetForNewTake();
    _syncLocalObserverState('PRE-ROLL');

    final scene = widget.lobbySession.activeScene;
    final liveDialogue = _resolveLiveDialogueExpectation(scene);
    _teleprompterWordKeys.clear();
    _lastScrolledWordIndex = -1;
    _voiceAligner.applyAdaptiveProfile(
      AdaptiveTeleprompterProfileStore.instance.activeProfile,
    );
    _voiceAligner.prepareScript(
      _resolvePlayerScriptForTeleprompter(scene),
      voiceBaseline: _loadedVoiceBaseline,
      autoPaceFallback:
          GameSettingsModal.latestConfig.teleprompterAutoPaceFallback,
      takeDurationMs: 30000,
    );

    // Phase 2 Feature 3: Pre-buffer verified active scene Co-Star MP3 dialogue
    // off-thread during Script Prep (AndroidAudioFocus.none preserved; playback
    // remains locked strictly to SoundstagePhase.rolling).
    if (_isSinglePlayerSession && _coStarVoiceEnabled && scene != null) {
      unawaited(
        _dialogueDirector.prebufferSceneDialogue(
          sceneId: scene.id,
          expectedCoStarSpeakerOrKey: liveDialogue.coStarVoiceKey,
          expectedCoStarText: liveDialogue.coStarLine,
          expectedCurveballText: liveDialogue.curveballText,
        ),
      );
    }

    // Start Pre-Take Face Lighting & Mic Probe + silent 1.5s Room Noise Auto-Sniff
    unawaited(_runSilentPreTakeRoomNoiseSniff());

    if (!mounted) return;
    setState(() {
      _stagePhase = SoundstagePhase.scriptPrep;
      _isRulesBriefingActive = false;
      _preRollSecondsLeft = _countdown321Enabled ? 3 : 0;
      _autoCutTriggeredAt30s = false;
      _actorFinishedLinesHoldActive = false;
      _postSpeechSilenceMs = 0;
      _coStarLeadBSpoken = false;
      _coStarSpeakingNow = false;
      _onlinePrepCapSecondsLeft = _isOnlineMultiplayerPrep ? 60 : null;
    });

    if (_isOnlineMultiplayerPrep) {
      _onlinePrepCapTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _stagePhase != SoundstagePhase.scriptPrep) {
          timer.cancel();
          return;
        }
        final remaining = (_onlinePrepCapSecondsLeft ?? 1) - 1;
        if (remaining <= 0) {
          timer.cancel();
          _handleActorReadyToRoll();
        } else {
          setState(() {
            _onlinePrepCapSecondsLeft = remaining;
          });
        }
      });
    }
  }

  /// Triggered strictly by the manual "I'M READY — START CAMERA & ROLL" CTA
  /// (or Desktop Enter/Space when no TextField has focus).
  ///
  /// Cleanly releases the pre-take probe BEFORE rolling begins so zero Android
  /// `AudioRecord` / CameraX contention ever occurs.
  void _handleActorReadyToRoll() {
    if (_stagePhase != SoundstagePhase.scriptPrep || _isReleasingPreTakeProbe) {
      return;
    }
    final bool wasPracticeRunActive = _isPracticeRunActive;
    _isPracticeRunActive = false;
    _isReleasingPreTakeProbe = true;
    _onlinePrepCapTimer?.cancel();
    _onlinePrepCapTimer = null;
    unawaited(_dialogueDirector.stopAllDialogue());
    HapticFeedback.heavyImpact();
    unawaited(
      _releaseProbeAndStartRoll(wasPracticeRunActive: wasPracticeRunActive),
    );
  }

  /// Zero-token on-device Practice Run (Solo `scriptPrep` only):
  /// runs the exact same unified Per-User Adaptive Voice-Teleprompter Engine
  /// attached to the single-owner 16 kHz PCM stream (no camera recording,
  /// 0 cloud AI tokens) and lets the actor tap "READY TO ROLL FOR REAL".
  Future<void> _startLocalPracticeRun() async {
    if (_stagePhase != SoundstagePhase.scriptPrep || _isPracticeRunActive) {
      return;
    }
    HapticFeedback.selectionClick();
    await _dialogueDirector.stopAllDialogue();
    await _voiceAligner.resetForNewTake();
    _voiceAligner.applyAdaptiveProfile(
      AdaptiveTeleprompterProfileStore.instance.activeProfile,
    );
    final scene = widget.lobbySession.activeScene;
    _voiceAligner.prepareScript(
      _resolvePlayerScriptForTeleprompter(scene),
      voiceBaseline: _loadedVoiceBaseline,
      autoPaceFallback: false,
      takeDurationMs: _activeTakeCeilingSeconds * 1000,
    );
    if (!_stageManager.forensicVocalEngine.isStreaming &&
        !_stageManager.liveKitOwnsHardwareCamera &&
        _stageManager.isMicEnabled) {
      await _stageManager.forensicVocalEngine.startStreaming(
        captureWavBufferForGemini: false,
        resetFrames: false,
        enableVoiceProcessing: true,
        preferMicSource: true,
      );
    }
    _voiceAligner.attachPcmStream(
      _stageManager.forensicVocalEngine.pcmChunkStream,
    );
    if (!mounted) return;
    setState(() {
      _isPracticeRunActive = true;
    });
    await _voiceAligner.startListening(
      liveMicDbProvider: () => _stageManager.sampleLiveMicrophoneDb().db,
      mouthMotionProvider: () =>
          _stageManager.facialTelemetryEngine.hasRecentMouthActivity,
      startPausedForCoStar: false,
      isRecordingVideoWithAudio: false,
      useSingleOwnerPcmVadMode: !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android,
    );
  }

  Future<void> _stopLocalPracticeRun({bool rollImmediately = false}) async {
    if (!_isPracticeRunActive) return;
    await _voiceAligner.recordCompletedTakeForSelfLearning();
    _voiceAligner.detachPcmStream();
    await _voiceAligner.stopListening();
    if (!mounted) return;
    setState(() {
      _isPracticeRunActive = false;
    });
    if (rollImmediately) {
      _handleActorReadyToRoll();
    }
  }

  Future<void> _releaseProbeAndStartRoll({
    bool wasPracticeRunActive = false,
  }) async {
    try {
      if (wasPracticeRunActive) {
        try {
          await _voiceAligner
              .recordCompletedTakeForSelfLearning()
              .timeout(const Duration(milliseconds: 800));
        } catch (_) {}
      }
      _voiceAligner.detachPcmStream();
      try {
        await _voiceAligner
            .resetForNewTake()
            .timeout(const Duration(milliseconds: 1500));
      } catch (_) {}
      await _stageManager.releasePreTakeHardwareProbeBeforeRoll();
    } finally {
      _isReleasingPreTakeProbe = false;
    }
    if (!mounted || _stagePhase != SoundstagePhase.scriptPrep) return;
    if (_countdown321Enabled) {
      _startCountdown321();
    } else {
      _beginRollingTake();
    }
  }

  void _startCountdown321() {
    _preRollTimer?.cancel();
    unawaited(_dialogueDirector.stopAllDialogue());
    // Hard-mute all music/cutscene/auxiliary audio before the 3-2-1 clapperboard starts
    unawaited(
      SoundstageAudioController.instance.stopAllMusicAndSfx(
        markSilentLiveStage: true,
      ),
    );
    if (_isLocalDevicePerformer &&
        _activePanoramicTab != 1 &&
        _panoramicPageController.hasClients) {
      _panoramicPageController.jumpToPage(1);
    }
    setState(() {
      _stagePhase = SoundstagePhase.countdown;
      _activePanoramicTab = _isLocalDevicePerformer ? 1 : _activePanoramicTab;
      _preRollSecondsLeft = 3;
      _isRulesBriefingActive = false;
    });
    SoundstageAudioController.instance.playCountdownTick(finalBeat: true);
    if (_isLocalDevicePerformer && widget.turnSyncController != null) {
      unawaited(
        widget.turnSyncController!.publishActiveStepProgress(
          step: OnlineActorStep.preRoll,
          secondsRemaining: 3,
        ),
      );
    }

    _preRollTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _stagePhase != SoundstagePhase.countdown) {
        timer.cancel();
        return;
      }
      if (_preRollSecondsLeft <= 1) {
        timer.cancel();
        _beginRollingTake();
      } else {
        HapticFeedback.selectionClick();
        SoundstageAudioController.instance.playCountdownTick(finalBeat: true);
        setState(() {
          _preRollSecondsLeft -= 1;
        });
        if (_isLocalDevicePerformer && widget.turnSyncController != null) {
          unawaited(
            widget.turnSyncController!.publishActiveStepProgress(
              step: OnlineActorStep.preRoll,
              secondsRemaining: _preRollSecondsLeft,
            ),
          );
        }
      }
    });
  }

  void _bindSpectatorHypeRealtimeChannel() {
    final client = supabaseOrNull;
    if (client == null) return;
    try {
      final channel = client.channel(
        'act_like_it_hype_${widget.lobbySession.roomCode.toUpperCase()}',
      );
      channel
          .onBroadcast(
            event: 'stage_hype',
            callback: (payload) {
              if (!mounted) return;
              final kind = payload['kind']?.toString() ?? 'rose';
              final sender = payload['sender']?.toString() ?? 'Ensemble';
              _applyStageHypeReaction(
                kind: kind,
                senderName: sender,
                broadcastToRoom: false,
              );
            },
          )
          .onBroadcast(
            event: 'turn_verdict_ready',
            callback: (payload) {
              if (!mounted || _isNavigatingToVerdict) return;
              final incomingTurnIdx =
                  (payload['current_player_index'] as num?)?.toInt() ??
                      widget.lobbySession.currentPlayerIndex;
              if (incomingTurnIdx != widget.lobbySession.currentPlayerIndex) {
                return;
              }
              _navigateSpectatorToVerdict(payload);
            },
          )
          .onBroadcast(
            event: 'directors_twist_vote',
            callback: (payload) {
              if (!mounted) return;
              final String twistId = payload['twist_id']?.toString() ?? '';
              final card = resolveDirectorsTwistCard(twistId);
              if (card == null) return;
              _applyDirectorsTwistVote(card, broadcastToRoom: false);
            },
          )
          .subscribe();
      _hypeRealtimeChannel = channel;
    } catch (_) {}
  }

  void _applyDirectorsTwistVote(
    DirectorsTwistCard card, {
    bool broadcastToRoom = true,
  }) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _localVotedTwistId = card.id;
      _directorsTwistVoteCounts[card.id] =
          (_directorsTwistVoteCounts[card.id] ?? 0) + 1;
      final winning =
          resolveWinningDirectorsTwist(_directorsTwistVoteCounts) ?? card;
      final bool changedOrFirst = _activeDirectorsTwist?.id != winning.id;
      _activeDirectorsTwist = winning;
      if (changedOrFirst || widget.lobbySession.totalLocalPlayers > 1) {
        _directorsTwistSlashSeq += 1;
        _showDirectorsTwistSlash = true;
      }
    });

    if (broadcastToRoom && _hypeRealtimeChannel != null) {
      unawaited(
        _hypeRealtimeChannel!.sendBroadcastMessage(
          event: 'directors_twist_vote',
          payload: <String, dynamic>{
            'twist_id': card.id,
            'twist_title': card.title,
            'sender': widget.localDisplayName,
          },
        ),
      );
    }
  }

  Future<void> _navigateSpectatorToVerdict(
    Map<String, dynamic> payload,
  ) async {
    if (!mounted || _isNavigatingToVerdict) return;
    _isNavigatingToVerdict = true;
    _preRollTimer?.cancel();
    _rulesBriefingTimer?.cancel();
    final samplesSnapshot = List<TelemetricsFrameSample>.from(
      _stageManager.capturedSamples,
    );
    final facialTelemetrySummary =
        await _stageManager.buildFacialTelemetrySummary();
    final audioProsodySummary = _stageManager.buildAudioProsodySummary(
      facialTelemetrySummary: facialTelemetrySummary,
    );
    await _stageManager.finishRecordingTake();
    final biometricTakePayload = await _stageManager.buildBiometricTakePayload(
      facialTelemetrySummary: facialTelemetrySummary,
    );
    if (!mounted) return;
    await BespokeTransitionEngine.navigate<void>(
      context: context,
      type: BespokeTransitionType.vintageFlashbulbPop,
      destination: TriModalJudgingScreen(
        lobbySession: widget.lobbySession,
        performerUserId:
            payload['performer_user_id']?.toString() ?? _currentPerformerUserId,
        performerDisplayName: payload['performer_display_name']?.toString() ??
            _currentPerformerDisplayName,
        localUserId: widget.localUserId,
        localDisplayName: widget.localDisplayName,
        capturedSamples: samplesSnapshot,
        improvTwistCompleted: payload['improv_twist_completed'] == true,
        characterBrokenPenalty: payload['character_broken_penalty'] == true,
        standingOvationCrowdCombo:
            payload['standing_ovation_crowd_combo'] == true,
        currentPlayerIndex: widget.lobbySession.currentPlayerIndex,
        totalLocalPlayers: math.max(
          widget.lobbySession.totalLocalPlayers,
          widget.lobbySession.players.length,
        ),
        facialTelemetrySummary: facialTelemetrySummary,
        audioProsodySummary: audioProsodySummary,
        biometricTakePayload: biometricTakePayload,
        isVoiceOnlyRadioDrama: GameSettingsModal.latestConfig.voiceOnlyRadioDrama,
        baselineCalibrated: _stageManager.facialTelemetryEngine.hasCustomBaseline ||
            _stageManager.fusedFacialTemplate != null,
        isQuickPlayMode: widget.isQuickPlayMode,
        storyEpisodeId: widget.storyEpisodeId,
        returnVerdictScore: widget.returnVerdictScore,
        previousTakeScore: widget.previousTakeScore,
        previousPillarScores: widget.previousPillarScores,
        retakeAttemptNumber: widget.retakeAttemptNumber,
        activeDirectorsTwist: _activeDirectorsTwist?.title,
      ),
    );
    if (mounted) {
      _isNavigatingToVerdict = false;
    }
  }

  void _applyStageHypeReaction({
    required String kind,
    required String senderName,
    bool broadcastToRoom = true,
  }) {
    if (_isSinglePlayerSession && _stagePhase == SoundstagePhase.scriptPrep) {
      return;
    }
    HapticFeedback.mediumImpact();
    _reactionClearTimer?.cancel();

    setState(() {
      if (kind == 'rose') {
        _goldenRoseCount += 1;
        _latestReactionBanner =
            '🌹 $senderName threw a Golden Rose! (+1 Hype · Total $_goldenRoseCount)';
        _latestReactionColor = const Color(0xFFFFD700);
        _checkStandingOvationCrowdCombo();
      } else if (kind == 'tomato') {
        _tomatoSplatCount += 1;
        _lastTomatoSplatAt = DateTime.now();
        _latestReactionBanner =
            '🍅 SPLAT! $senderName roasted the take! (Keep your composure!)';
        _latestReactionColor = const Color(0xFFE11D48);
      } else if (kind == 'ovation') {
        _standingOvationCount += 1;
        _lastStandingOvationAt = DateTime.now();
        _latestReactionBanner =
            '👏 STANDING OVATION from $senderName! The soundstage is electric!';
        _latestReactionColor = const Color(0xFF10B981);
        _checkStandingOvationCrowdCombo();
      } else if (kind == 'curveball') {
        _triggerImprovTwist();
        _latestReactionBanner =
            '⚡ $senderName dropped a Director Curveball! (+5.0 Bonus Points)';
        _latestReactionColor = const Color(0xFF0CB6D4);
      } else if (kind == 'break_character') {
        _characterBrokenTriggered = true;
        _latestReactionBanner =
            '🚨 CHARACTER BROKEN! $senderName caught a laugh/smirk (-15 PTS)';
        _latestReactionColor = const Color(0xFFE11D48);
      }
    });

    _reactionClearTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() {
          _latestReactionBanner = null;
        });
      }
    });

    if (broadcastToRoom && _hypeRealtimeChannel != null) {
      try {
        _hypeRealtimeChannel!.sendBroadcastMessage(
          event: 'stage_hype',
          payload: <String, dynamic>{
            'kind': kind,
            'sender': senderName,
            'ts': DateTime.now().millisecondsSinceEpoch,
          },
        );
      } catch (_) {}
    }
  }

  void _startPreRollCountdown() => _enterScriptPrepPhase();

  void _beginRollingTake() {
    _preRollTimer?.cancel();
    _preRollTimer = null;
    _onlinePrepCapTimer?.cancel();
    _onlinePrepCapTimer = null;
    if (_stagePhase == SoundstagePhase.rolling) return;
    // Guarantee zero background audio bleed before camera/mic recording rolls
    unawaited(
      SoundstageAudioController.instance.stopAllMusicAndSfx(
        markSilentLiveStage: true,
      ),
    );
    if (_isLocalDevicePerformer &&
        _activePanoramicTab != 1 &&
        _panoramicPageController.hasClients) {
      _panoramicPageController.jumpToPage(1);
    }
    HapticFeedback.heavyImpact();
    SoundstageAudioController.instance.playClapperSnap();
    final scene = widget.lobbySession.activeScene;
    final int takeCeilingSecs = _activeTakeCeilingSeconds;
    _teleprompterWordKeys.clear();
    _lastScrolledWordIndex = -1;
    _curveballForeshadowTimer?.cancel();
    _curveballForeshadowTimer = null;
    _finalLookHoldTimer?.cancel();
    _finalLookHoldTimer = null;
    _voiceAligner.detachPcmStream();
    _voiceAligner.applyAdaptiveProfile(
      AdaptiveTeleprompterProfileStore.instance.activeProfile,
    );
    _voiceAligner.prepareScript(
      _resolvePlayerScriptForTeleprompter(scene),
      voiceBaseline: _loadedVoiceBaseline,
      autoPaceFallback:
          GameSettingsModal.latestConfig.teleprompterAutoPaceFallback,
      takeDurationMs: takeCeilingSecs * 1000,
      preserveActiveTakeProgress: false,
    );

    _isWrappingTake = false;
    _wrappingHoldProgress = 0.0;
    _wrappingHoldProgressNotifier.value = 0.0;
    setState(() {
      _stagePhase = SoundstagePhase.rolling;
      _isPracticeRunActive = false;
      _curveballForeshadowActive = false;
      _curveballForeshadowCountdown = 2;
      if (_isLocalDevicePerformer) {
        _activePanoramicTab = 1;
      }
      _preRollSecondsLeft = 0;
      _actorFinishedLinesHoldActive = false;
      _postSpeechSilenceMs = 0;
    });
    final GameModeAckContext ackMode = _resolveAckMode();
    final int pNum = _currentAckPlayerNumber;
    final bool isRadio = GameSettingsModal.latestConfig.voiceOnlyRadioDrama;
    final bool isLifeImprov = GameSettingsModal.latestConfig.lifeIsImprovMode ||
        (scene?.id.startsWith('life_improv_') ?? false);
    UniversalStepAckBus.instance.emit(
      mode: ackMode,
      phase: MatchAckPhase.preRollDone,
      playerNumber: pNum,
      playerHandle: _currentPerformerDisplayName,
      headline: isRadio
          ? '🎙️ PLAYER $pNum ON AIR — STUDIO MIC LIVE!'
          : (isLifeImprov
              ? '🕵️ PLAYER $pNum UNDERCOVER LIVE!'
              : '✅ PREP DONE — PLAYER $pNum ROLLING!'),
      subtitle:
          '${UniversalStepAckBus.formatHandle(_currentPerformerDisplayName, fallbackPlayerNumber: pNum)} · Camera & voice capture active',
      isEndingAck: true,
      durationMs: 1650,
      broadcastToOnlineRoom:
          _isLocalDevicePerformer && widget.turnSyncController != null,
    );
    // Lock audio SFX silence immediately for the entire live microphone take.
    UniversalStepAckBus.instance.setActivelyRecordingLiveTake(true);
    StudioLotPresenceService.instance.setActivelyRecordingLiveTake(true);
    _syncLocalObserverState(
      isRadio ? 'ON AIR' : (isLifeImprov ? 'UNDERCOVER LIVE' : 'ACTING'),
      secondsRemaining: takeCeilingSecs,
    );
    if (_isLocalDevicePerformer && widget.turnSyncController != null) {
      unawaited(
        widget.turnSyncController!.publishActiveStepProgress(
          step: OnlineActorStep.performingLive,
          secondsRemaining: takeCeilingSecs,
        ),
      );
    }
    _dialogueDirector.resetForNewTake();
    final liveDialogue = _resolveLiveDialogueExpectation(scene);
    final bool shouldPlayCoStarOpening = _isSinglePlayerSession &&
        _coStarVoiceEnabled &&
        (liveDialogue.coStarLine.isNotEmpty ||
            _dialogueDirector.resolveCoStarOpeningLine(scene?.id) != null);

    // Pause the take timer & curveball timer before starting recording
    // whenever a Co-Star opening line is about to play.
    _stageManager.setTakeCountdownPaused(shouldPlayCoStarOpening);

    _stageManager.startRecordingTake(
      targetEmotion: scene?.emotionalTarget ?? 'Dramatic Intensity',
    );

    final FusedVocalSuperTemplate? fusedVocal = _stageManager.fusedVocalTemplate;
    if (fusedVocal != null) {
      _voiceAligner.setCalibratedVocalPacing(
        speechRateSyllablesPerSec: fusedVocal.speechRateSyllablesPerSec.mean,
        noiseFloorDbfs: fusedVocal.noiseFloorDbfs.mean,
      );
    }

    // Android Single-Owner Mic Rule: When ForensicVocalEngine owns the sole
    // PCM16 AudioRecorder stream on Android, NEVER launch SpeechRecognizer
    // concurrently — drive real-time VAD + cadence pacing via telemetry instead.
    final bool useSingleOwnerAndroidPcmVad = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !_stageManager.liveKitOwnsHardwareCamera &&
        _stageManager.isMicEnabled;

    _voiceAligner.attachPcmStream(
      _stageManager.forensicVocalEngine.pcmChunkStream,
    );
    unawaited(
      _voiceAligner.startListening(
        liveMicDbProvider: () => _stageManager.sampleLiveMicrophoneDb().db,
        mouthMotionProvider: () =>
            _stageManager.facialTelemetryEngine.hasRecentMouthActivity,
        startPausedForCoStar: shouldPlayCoStarOpening,
        isRecordingVideoWithAudio: _stageManager.cameraUsesEnableAudio,
        useSingleOwnerPcmVadMode: useSingleOwnerAndroidPcmVad,
      ),
    );

    if (shouldPlayCoStarOpening) {
      unawaited(
        _dialogueDirector.playCoStarOpeningLineWithEchoGuard(
          sceneId: scene?.id,
          aligner: _voiceAligner,
          fallbackSpeakerName: liveDialogue.coStarDisplayName,
          fallbackSpokenLine: liveDialogue.coStarLine,
          expectedSpeakerOrKey: liveDialogue.coStarVoiceKey,
          expectedText: liveDialogue.coStarLine,
          echoTailMs: _audioRouteMonitor.recommendedEchoGuardMs,
        ),
      );
    }
  }

  void _startVuMeterModulation() {
    _vuModulationTimer?.cancel();
    _vuModulationTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (_stageManager.isRecordingTake &&
          _stagePhase == SoundstagePhase.rolling) {
        final elapsed = _stageManager.performanceElapsedSeconds;
        final randomJitter =
            (math.sin(DateTime.now().millisecondsSinceEpoch / 140.0) * 8.0);
        // Smart 2.5-Second End-of-Scene Auto-Cut Detection:
        // In Wrap-When-Done mode, only runs if actor tapped DONE LINES hold;
        // in Fixed Timer mode, also assists when script completes cleanly.
        final bool naturalLineCompletion =
            !_isWrapWhenDone &&
            !_coStarSpeakingNow &&
            !_dialogueDirector.isAnyDialoguePlaying &&
            !_dialogueDirector.isEchoGuardActive &&
            (_voiceAligner.isScriptCompleted ||
                elapsed >= (_activeTakeCeilingSeconds - 4));
        if (_isLocalDevicePerformer &&
            (_actorFinishedLinesHoldActive || naturalLineCompletion) &&
            elapsed >= 5 &&
            !_stageManager.isFinishingTake &&
            !_autoCutTriggeredAt30s) {
          _postSpeechSilenceMs += 100;
          if (_postSpeechSilenceMs >= 2500) {
            _enterFinalLookHoldWrapping();
            return;
          }
        } else if (!_actorFinishedLinesHoldActive && !naturalLineCompletion) {
          _postSpeechSilenceMs = 0;
        }
        final liveMic = _stageManager.sampleLiveMicrophoneDb();
        final double liveSampleDb = liveMic.isHardware ? liveMic.db : -60.0;
        final bool isCoStarActive = _dialogueDirector.isCoStarSpeaking ||
            _dialogueDirector.isIntercomSpeaking ||
            _dialogueDirector.isEchoGuardActive;
        _stageManager.setTakeCountdownPaused(isCoStarActive);
        _stageManager.recordAudioProsodySampleDb(
          liveSampleDb,
          isHardwareSample: liveMic.isHardware,
          isCoStarSpeaking: isCoStarActive,
        );
        if (liveMic.isHardware) {
          _voiceAligner.ingestLiveMicTelemetry(
            dbFs: liveSampleDb,
            mouthAperture:
                _stageManager.facialTelemetryEngine.hasRecentMouthActivity
                    ? 0.22
                    : 0.0,
            isCoStarSpeaking: isCoStarActive,
          );
        }
        final double vuVisualDelta = liveMic.isHardware
            ? ((liveSampleDb + 32.0) * 0.35).clamp(-10.0, 10.0).toDouble()
            : (randomJitter * 0.2);
        // Decoupled ValueNotifier update: zero root setState() at 10 Hz during rolling!
        _vuDancingOffset = vuVisualDelta;
        _vuDancingOffsetNotifier.value = vuVisualDelta;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ignore transient AppLifecycleState.inactive focus blips (volume bar,
    // notification shade, permission prompts) so hardware preview never drops.
    // Release camera & recorder strictly on hidden, paused, or detached.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _lifecycleResumeTimer?.cancel();
      _lifecycleResumeTimer = null;
      _needsMediaRebuildOnResume = true;
      _voiceAligner.detachPcmStream();
      unawaited(_voiceAligner.stopListening());
      unawaited(_dialogueDirector.stopAllDialogue());
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
      unawaited(_stageManager.suspendHardwareForBackground());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_enableStageWakelock());
      if (_needsMediaRebuildOnResume) {
        _needsMediaRebuildOnResume = false;
        _lifecycleResumeTimer?.cancel();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _lifecycleResumeTimer = Timer(const Duration(milliseconds: 350), () {
            if (!mounted) return;
            unawaited(
              _stageManager
                  .resumeCameraPreviewAfterBackground()
                  .timeout(const Duration(seconds: 3))
                  .catchError((_) {}),
            );
          });
        });
      }
    } else if (state == AppLifecycleState.detached) {
      _lifecycleResumeTimer?.cancel();
      _lifecycleResumeTimer = null;
      _voiceAligner.detachPcmStream();
      unawaited(_voiceAligner.stopListening());
      unawaited(_dialogueDirector.stopAllDialogue());
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
      _stageManager.leaveSfuStage();
    }
  }

  void _checkStandingOvationCrowdCombo() {
    final now = DateTime.now();
    if (_curveballFiredAt != null &&
        now.difference(_curveballFiredAt!).inSeconds <= 8) {
      _postCurveballHypeCount += 1;
    } else if (_goldenRoseCount + _standingOvationCount >= 3) {
      _postCurveballHypeCount = _goldenRoseCount + _standingOvationCount;
    }
    if (_postCurveballHypeCount >= 3 && !_standingOvationComboActive) {
      _standingOvationComboActive = true;
      _triggerPersonaCutIn('🔥 STANDING OVATION COMBO (1.15x)');
    }
  }

  void _triggerPersonaCutIn(String bannerLabel) {
    _personaCutInTimer?.cancel();
    setState(() {
      _showPersonaCutIn = true;
      _personaCutInBanner = bannerLabel;
    });
    _personaCutInTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _showPersonaCutIn = false;
        });
      }
    });
  }

  /// Silent 2.5-second sentence-boundary curveball foreshadow:
  /// Pulses top-edge `⚡ TWIST IN 2… 1…` + gentle double-tap haptic, then opens
  /// the Twist Banner and starts `curveballPivotLatencyMs` stopwatch at `0ms`.
  void _startCurveballForeshadow() {
    if (_improvTwistTriggered ||
        _curveballForeshadowActive ||
        _stagePhase != SoundstagePhase.rolling) {
      return;
    }
    _curveballForeshadowTimer?.cancel();
    HapticFeedback.lightImpact();
    Future<void>.delayed(const Duration(milliseconds: 110), () {
      if (mounted && _stagePhase == SoundstagePhase.rolling) {
        HapticFeedback.lightImpact();
      }
    });
    setState(() {
      _curveballForeshadowActive = true;
      _curveballForeshadowCountdown = 2;
    });
    int elapsedMs = 0;
    _curveballForeshadowTimer =
        Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!mounted ||
          _stagePhase != SoundstagePhase.rolling ||
          _improvTwistTriggered) {
        timer.cancel();
        if (mounted && _curveballForeshadowActive) {
          setState(() => _curveballForeshadowActive = false);
        }
        return;
      }
      elapsedMs += 500;
      if (elapsedMs == 1000) {
        setState(() => _curveballForeshadowCountdown = 1);
      } else if (elapsedMs >= 2500) {
        timer.cancel();
        setState(() => _curveballForeshadowActive = false);
        _triggerImprovTwist();
      }
    });
  }

  /// Beat 4 (`wrapping`, `1.75s` Final Look Hold):
  /// Keeps camera rolling for `1.75s` with a smooth 24K Gold shutter ring
  /// reading `HOLD YOUR EXPRESSION… CUT!` and flags the closing steady
  /// expression frame for `FacialTelemetryEngine`'s Peak-Delta keyframe selector.
  void _enterFinalLookHoldWrapping() {
    if (_isWrappingTake ||
        _stagePhase == SoundstagePhase.wrapping ||
        _stagePhase == SoundstagePhase.completed ||
        _stageManager.isFinishingTake ||
        _isNavigatingToVerdict ||
        !mounted) {
      return;
    }
    _isWrappingTake = true;
    _curveballForeshadowTimer?.cancel();
    _curveballForeshadowTimer = null;
    _autoCutTriggeredAt30s = true;
    _wrappingHoldProgress = 0.0;
    _wrappingHoldProgressNotifier.value = 0.0;
    HapticFeedback.mediumImpact();
    setState(() {
      _stagePhase = SoundstagePhase.wrapping;
      _curveballForeshadowActive = false;
    });
    final int holdStartMs = _stageManager.performanceElapsedSeconds * 1000;
    int ticks = 0;
    const int totalTicks = 35; // 35 * 50ms = 1750ms (1.75s)
    _finalLookHoldTimer?.cancel();
    _finalLookHoldTimer =
        Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted || _stagePhase != SoundstagePhase.wrapping) {
        timer.cancel();
        return;
      }
      ticks += 1;
      if (ticks == 18) {
        // Capture steady mid-hold expression frame for Peak-Delta keyframe selector
        _stageManager.facialTelemetryEngine.markFinalLookHoldWindow(
          holdStartMs + 900,
        );
      }
      final double progress = (ticks / totalTicks).clamp(0.0, 1.0).toDouble();
      _wrappingHoldProgress = progress;
      _wrappingHoldProgressNotifier.value = progress;
      if (ticks >= totalTicks) {
        timer.cancel();
        _stageManager.facialTelemetryEngine.markFinalLookHoldWindow(
          holdStartMs + 1700,
        );
        unawaited(_finishTakeAndNavigateToVerdict());
      }
    });
  }

  void _triggerImprovTwist() {
    if (_improvTwistTriggered) return;
    _curveballForeshadowTimer?.cancel();
    _curveballForeshadowActive = false;
    HapticFeedback.heavyImpact();
    SoundstageAudioController.instance.playCurveballSiren();
    if (_isLocalDevicePerformer && widget.turnSyncController != null) {
      final int ceiling = _activeTakeCeilingSeconds;
      final secsLeft = (ceiling - _stageManager.performanceElapsedSeconds)
          .clamp(0, ceiling)
          .toInt();
      unawaited(
        widget.turnSyncController!.publishActiveStepProgress(
          step: OnlineActorStep.curveballActive,
          secondsRemaining: secsLeft,
        ),
      );
    }
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      HapticFeedback.mediumImpact();
    });
    _curveballFiredAt = DateTime.now();
    // Stopwatch starts at 0ms the EXACT instant Twist Banner opens after 2.5s foreshadow
    _stageManager.markCurveballTriggered();
    final sceneTwist = widget.lobbySession.activeScene?.improvTwist ?? '';
    final idx =
        (widget.lobbySession.roundNumber + _stageManager.performanceElapsedSeconds) %
            _improvTwistDirectives.length;
    _improvTwistCompactTimer?.cancel();
    setState(() {
      _improvTwistTriggered = true;
      _isImprovTwistCompacted = false;
      _activeImprovTwistPrompt = sceneTwist.trim().isNotEmpty
          ? sceneTwist.trim()
          : _improvTwistDirectives[idx];
    });
    _improvTwistCompactTimer = Timer(const Duration(milliseconds: 3000), () {
      if (mounted && _improvTwistTriggered) {
        setState(() {
          _isImprovTwistCompacted = true;
        });
      }
    });
    if (_isSinglePlayerSession &&
        _coStarVoiceEnabled &&
        _stagePhase == SoundstagePhase.rolling &&
        !_dialogueDirector.isCoStarSpeaking) {
      final liveDialogue = _resolveLiveDialogueExpectation(
        widget.lobbySession.activeScene,
      );
      unawaited(
        _dialogueDirector.playCurveballIntercomWithEchoGuard(
          sceneId: widget.lobbySession.activeScene?.id,
          aligner: _voiceAligner,
          fallbackLine: _activeImprovTwistPrompt,
          expectedText: liveDialogue.curveballText.isNotEmpty
              ? liveDialogue.curveballText
              : _activeImprovTwistPrompt,
          echoTailMs: _audioRouteMonitor.recommendedEchoGuardMs,
        ),
      );
    }
    _triggerPersonaCutIn('⚡ CURVEBALL ACTIVE · +150 METHOD STREAK');
    final String rawTwist = _activeImprovTwistPrompt?.trim() ?? '';
    final String safeTwistSubtitle = rawTwist.isNotEmpty
        ? rawTwist
        : 'Improv curveball active — stay in character!';
    UniversalStepAckBus.instance.emit(
      mode: _resolveAckMode(),
      phase: MatchAckPhase.curveballDone,
      playerNumber: _currentAckPlayerNumber,
      playerHandle: _currentPerformerDisplayName,
      headline: '⚡ CURVEBALL LIVE — PLAYER $_currentAckPlayerNumber ADAPT!',
      subtitle: safeTwistSubtitle,
      isEndingAck: false,
      durationMs: 1700,
      broadcastToOnlineRoom:
          _isLocalDevicePerformer && widget.turnSyncController != null,
    );
  }

  void _triggerCoStarLeadBDelivery() {
    if (_coStarSpeakingNow) return;
    _coStarLeadBSpoken = true;
    setState(() {
      _coStarSpeakingNow = true;
    });
    SoundstageAudioController.instance.playSelectSweep();
    UniversalStepAckBus.instance.emit(
      mode: GameModeAckContext.screenTestDuet,
      phase: MatchAckPhase.duetBeatHandOff,
      playerNumber: _currentAckPlayerNumber,
      playerHandle: _currentPerformerDisplayName,
      headline: '✅ LEAD A DONE — LEAD B / CO-STAR SPEAKING!',
      subtitle: 'Split-screen duet cue handoff active',
      isEndingAck: true,
      durationMs: 1650,
      broadcastToOnlineRoom:
          _isLocalDevicePerformer && widget.turnSyncController != null,
    );
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() {
          _coStarSpeakingNow = false;
        });
      }
    });
  }

  Future<void> _finishTakeAndNavigateToVerdict() async {
    if (_stageManager.isFinishingTake || _isNavigatingToVerdict || !mounted) {
      return;
    }
    _finalLookHoldTimer?.cancel();
    _finalLookHoldTimer = null;
    _curveballForeshadowTimer?.cancel();
    _curveballForeshadowTimer = null;
    _isNavigatingToVerdict = true;
    _autoCutTriggeredAt30s = true;
    if (mounted) {
      setState(() {
        _stagePhase = SoundstagePhase.completed;
        _completedProgressStage = 'Saving clip...';
      });
    } else {
      _stagePhase = SoundstagePhase.completed;
    }
    unawaited(_dialogueDirector.stopAllDialogue());
    unawaited(_voiceAligner.recordCompletedTakeForSelfLearning());
    _voiceAligner.detachPcmStream();
    try {
      await _voiceAligner
          .stopListening()
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    final VoiceTeleprompterReport voiceReport = _voiceAligner.buildReport();

    SoundstageAudioController.instance.playClapperSnap();
    final samplesSnapshot = List<TelemetricsFrameSample>.from(
      _stageManager.capturedSamples,
    );
    final hadImprovTwist = _improvTwistTriggered;
    final hadCharacterBroken = _characterBrokenTriggered ||
        (GameSettingsModal.latestConfig.stoneFacedNoLaughHazard &&
            _stageManager.facialTelemetryEngine.laughBreakDetected);
    final hadCrowdCombo = _standingOvationComboActive;
    final facialTelemetrySummary =
        await _stageManager.buildFacialTelemetrySummary();
    final recorded = await _stageManager.finishRecordingTake();
    if (mounted) {
      setState(() {
        _completedProgressStage = 'Sending to Judges...';
      });
    }
    final audioProsodySummary = _stageManager.buildAudioProsodySummary(
      facialTelemetrySummary: facialTelemetrySummary,
    );
    final biometricTakePayload = await _stageManager.buildBiometricTakePayload(
      facialTelemetrySummary: facialTelemetrySummary,
    );
    final Uint8List? forensicWav = _stageManager.lastForensicTakeWavBytes;
    final Uint8List? compactAudioBytes =
        (forensicWav != null &&
                forensicWav.isNotEmpty &&
                forensicWav.lengthInBytes <= 1536 * 1024)
            ? forensicWav
            : ((recorded.bytes != null &&
                    recorded.bytes!.isNotEmpty &&
                    recorded.bytes!.lengthInBytes <= 1536 * 1024)
                ? recorded.bytes
                : null);

    if (_hypeRealtimeChannel != null) {
      try {
        await _hypeRealtimeChannel!.sendBroadcastMessage(
          event: 'turn_verdict_ready',
          payload: <String, dynamic>{
            'performer_user_id': _currentPerformerUserId,
            'performer_display_name': _currentPerformerDisplayName,
            'improv_twist_completed': hadImprovTwist,
            'character_broken_penalty': hadCharacterBroken,
            'standing_ovation_crowd_combo': hadCrowdCombo,
            'current_player_index': widget.lobbySession.currentPlayerIndex,
          },
        );
      } catch (_) {}
    }

    UniversalStepAckBus.instance.setActivelyRecordingLiveTake(false);
    StudioLotPresenceService.instance.setActivelyRecordingLiveTake(false);
    final GameModeAckContext ackMode = _resolveAckMode();
    final int pNum = _currentAckPlayerNumber;
    if (GameSettingsModal.latestConfig.stoneFacedNoLaughHazard) {
      UniversalStepAckBus.instance.emit(
        mode: GameModeAckContext.stoneFacedMethod,
        phase: MatchAckPhase.stoneFacedDone,
        playerNumber: pNum,
        playerHandle: _currentPerformerDisplayName,
        headline: hadCharacterBroken
            ? '😬 LAUGH DETECTED · STONE-FACED BROKEN!'
            : '🗿 STONE-FACED SURVIVED · ZERO LAUGHS!',
        subtitle: hadCharacterBroken
            ? 'Character break logged (-10 pts) — sending take to AI Judges'
            : 'Perfect straight-face discipline locked (+10 pts bonus)',
        isEndingAck: true,
        broadcastToOnlineRoom:
            _isLocalDevicePerformer && widget.turnSyncController != null,
      );
    }
    UniversalStepAckBus.instance.emit(
      mode: ackMode,
      phase: MatchAckPhase.actingDone,
      playerNumber: pNum,
      playerHandle: _currentPerformerDisplayName,
      headline: '🎬 CUT! TAKE WRAPPED',
      subtitle:
          '${UniversalStepAckBus.formatHandle(_currentPerformerDisplayName, fallbackPlayerNumber: pNum)} · Saving clip → Sending to Judges',
      isEndingAck: true,
      broadcastToOnlineRoom:
          _isLocalDevicePerformer && widget.turnSyncController != null,
    );
    _syncLocalObserverState('JUDGING', secondsRemaining: 0);
    if (_isLocalDevicePerformer && widget.turnSyncController != null) {
      unawaited(
        widget.turnSyncController!.publishActiveStepProgress(
          step: OnlineActorStep.aiJudging,
          secondsRemaining: 0,
        ),
      );
    }

    if (!mounted) return;
    final double? storyReturnScore = await BespokeTransitionEngine.navigate<double?>(
      context: context,
      type: BespokeTransitionType.vintageFlashbulbPop,
      destination: TriModalJudgingScreen(
        lobbySession: widget.lobbySession,
        performerUserId: _currentPerformerUserId,
        performerDisplayName: _currentPerformerDisplayName,
        localUserId: widget.localUserId,
        localDisplayName: widget.localDisplayName,
        capturedSamples: samplesSnapshot,
        localRecordedVideoPath: recorded.filePath,
        recordedMp4Bytes: recorded.bytes,
        improvTwistCompleted: hadImprovTwist,
        characterBrokenPenalty: hadCharacterBroken,
        standingOvationCrowdCombo: hadCrowdCombo,
        currentPlayerIndex: widget.lobbySession.currentPlayerIndex,
        totalLocalPlayers: math.max(
          widget.lobbySession.totalLocalPlayers,
          widget.lobbySession.players.length,
        ),
        facialTelemetrySummary: facialTelemetrySummary,
        audioProsodySummary: audioProsodySummary,
        voiceTeleprompterReport: voiceReport,
        takeAudioBytes: compactAudioBytes,
        takeAudioMimeType: (forensicWav != null && forensicWav.isNotEmpty)
            ? 'audio/wav'
            : 'audio/mp4',
        biometricTakePayload: biometricTakePayload,
        isVoiceOnlyRadioDrama: GameSettingsModal.latestConfig.voiceOnlyRadioDrama,
        baselineCalibrated: _isActorBiometricCalibrated,
        pacingMode: _activeModeSetup.pacingMode.name,
        calibrationQualityScore: _actorCalibrationQualityScore,
        isQuickPlayMode: widget.isQuickPlayMode,
        storyEpisodeId: widget.storyEpisodeId,
        returnVerdictScore: widget.returnVerdictScore,
        turnSyncController: widget.turnSyncController,
        previousTakeScore: widget.previousTakeScore,
        previousPillarScores: widget.previousPillarScores,
        retakeAttemptNumber: widget.retakeAttemptNumber,
        activeDirectorsTwist: _activeDirectorsTwist?.title,
      ),
    );
    if (!mounted) return;
    if ((widget.storyEpisodeId != null || widget.returnVerdictScore) &&
        storyReturnScore != null) {
      Navigator.of(context).pop<double?>(storyReturnScore);
      return;
    }
    if (widget.turnSyncController != null &&
        widget.turnSyncController!.localMember?.hasFinishedTurn == true) {
      Navigator.of(context).pop();
      return;
    }
    _isNavigatingToVerdict = false;
    _improvTwistCompactTimer?.cancel();
    setState(() {
      _improvTwistTriggered = false;
      _isImprovTwistCompacted = false;
      _activeImprovTwistPrompt = null;
      _characterBrokenTriggered = false;
      _standingOvationComboActive = false;
      _autoCutTriggeredAt30s = false;
      _actorFinishedLinesHoldActive = false;
      _postSpeechSilenceMs = 0;
      _coStarLeadBSpoken = false;
      _coStarSpeakingNow = false;
      _tenSecStreakCutInFired = false;
    });
    _startPreRollCountdown();
    await _stageManager.resumeStageAfterJudging(
      targetEmotion:
          widget.lobbySession.activeScene?.emotionalTarget ?? 'Dramatic Intensity',
    );
  }

  void _onStageUpdated() {
    if (!mounted) return;
    final elapsed = _stageManager.performanceElapsedSeconds;
    final playerActiveSecs = _stageManager.playerActiveSpeakingSeconds;
    final bool isDialoguePaused = _dialogueDirector.isCoStarSpeaking ||
        _dialogueDirector.isIntercomSpeaking ||
        _dialogueDirector.isEchoGuardActive;
    final int takeCeilingSecs = _activeTakeCeilingSeconds;

    // Trigger AI Co-Star Lead B vocal cue at 12s of active player time in Duet Mode
    if (_duetModeEnabled &&
        _stageManager.isRecordingTake &&
        _stagePhase == SoundstagePhase.rolling &&
        !isDialoguePaused &&
        !_coStarLeadBSpoken &&
        playerActiveSecs >= 12) {
      _triggerCoStarLeadBDelivery();
    }
    // Sentence-Boundary Curveball + 2.5s Silent Foreshadow:
    // Triggers at nearest sentence boundary around 45%–55% of script words
    // (or midpoint of active player speaking time excluding Co-Star audio).
    if ((GameSettingsModal.latestConfig.improvRouletteWildcard ||
            _activeModeSetup.improvCurveballEnabled) &&
        !_improvTwistTriggered &&
        !_curveballForeshadowActive &&
        _stageManager.isRecordingTake &&
        _stagePhase == SoundstagePhase.rolling &&
        !isDialoguePaused &&
        playerActiveSecs >= 5) {
      final int? boundaryTokenIdx =
          _voiceAligner.midpointSentenceBoundaryTokenIndex;
      final bool reachedSentenceBoundary = boundaryTokenIdx != null &&
          _voiceAligner.activeWordIndex >= boundaryTokenIdx;
      final int fallbackMidpointSec = _isWrapWhenDone
          ? 12
          : ((takeCeilingSecs * 0.48).round().clamp(10, 24).toInt());
      if (reachedSentenceBoundary || playerActiveSecs >= fallbackMidpointSec) {
        _startCurveballForeshadow();
      }
    }
    // Fixture #5: 10s sustained vocal energy triggers 1.2s Boondocks Persona Cut-In
    // STRICTLY gated on real hardware audio signal above noise floor (never on a silent mic).
    final liveMicSnapshot = _stageManager.sampleLiveMicrophoneDb();
    final double noiseFloorGate =
        (_stageManager.forensicVocalEngine.liveNoiseFloorDbfs + 5.0)
            .clamp(-50.0, -34.0)
            .toDouble();
    if (_stageManager.isRecordingTake &&
        _stagePhase == SoundstagePhase.rolling &&
        !isDialoguePaused &&
        !_tenSecStreakCutInFired &&
        playerActiveSecs >= 10 &&
        _stageManager.isMicEnabled &&
        _stageManager.hasLiveRealAudioSignal &&
        liveMicSnapshot.isHardware &&
        liveMicSnapshot.db > noiseFloorGate) {
      _tenSecStreakCutInFired = true;
      _triggerPersonaCutIn('+150 METHOD STREAK · VOCAL LOCK');
    }
    // Fixture #15 (Part B): 15s Haptic Double-Tap Escalation for "Life Is Improv"
    if (_stageManager.isRecordingTake &&
        _stagePhase == SoundstagePhase.rolling &&
        !isDialoguePaused &&
        !_lifeImprov15sEscalationFired &&
        playerActiveSecs >= 15 &&
        GameSettingsModal.latestConfig.lifeIsImprovMode) {
      _lifeImprov15sEscalationFired = true;
      _stageManager.markCurveballTriggered();
      HapticFeedback.heavyImpact();
      Future<void>.delayed(const Duration(milliseconds: 140), () {
        HapticFeedback.heavyImpact();
      });
      final dare = kLifeIsImprovSecretDares.firstWhere(
        (d) => d.id == widget.lobbySession.activeScene?.id,
        orElse: () => kLifeIsImprovSecretDares.first,
      );
      setState(() {
        _improvTwistTriggered = true;
        _isImprovTwistCompacted = false;
        _activeImprovTwistPrompt =
            '15s HAPTIC ESCALATION: ${dare.escalationAt15s}';
      });
    }
    if (_isLocalDevicePerformer &&
        _stageManager.isRecordingTake &&
        _stagePhase == SoundstagePhase.rolling) {
      final secsLeft =
          (takeCeilingSecs - elapsed).clamp(0, takeCeilingSecs).toInt();
      if (secsLeft % 2 == 0) {
        if (widget.turnSyncController != null) {
          unawaited(
            widget.turnSyncController!.publishActiveStepProgress(
              step: _improvTwistTriggered
                  ? OnlineActorStep.curveballActive
                  : OnlineActorStep.performingLive,
              secondsRemaining: secsLeft,
            ),
          );
        } else {
          final bool isRadio =
              GameSettingsModal.latestConfig.voiceOnlyRadioDrama;
          final bool isLife = GameSettingsModal.latestConfig.lifeIsImprovMode ||
              (widget.lobbySession.activeScene?.id.startsWith('life_improv_') ??
                  false);
          _syncLocalObserverState(
            _improvTwistTriggered
                ? 'CURVEBALL'
                : (isRadio
                    ? 'ON AIR'
                    : (isLife ? 'UNDERCOVER LIVE' : 'ACTING')),
            secondsRemaining: secsLeft,
          );
        }
      }
    }
    // Enter Beat 4 (1.75s Final Look Hold) cleanly when Fixed Timer reaches 0:00
    // OR when Wrap-When-Done reaches its invisible script-aware safety ceiling.
    if (_isLocalDevicePerformer &&
        _stagePhase == SoundstagePhase.rolling &&
        _stageManager.isRecordingTake &&
        !_stageManager.isFinishingTake &&
        !_autoCutTriggeredAt30s &&
        elapsed >= takeCeilingSecs) {
      _enterFinalLookHoldWrapping();
      return;
    }
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastStageUiRebuildMs >= 66 ||
        _stagePhase != SoundstagePhase.rolling) {
      _lastStageUiRebuildMs = nowMs;
      setState(() {});
    }
  }

  double get _latestAudioDb {
    final samples = _stageManager.capturedSamples;
    double base = samples.isEmpty
        ? (_stageManager.isMicEnabled ? -22.0 : -60.0)
        : samples.last.audioDecibels;
    if (_stageManager.isRecordingTake && _stageManager.isMicEnabled) {
      base = (base + _vuDancingOffset).clamp(-60.0, -10.0).toDouble();
    }
    return base;
  }

  @override
  void dispose() {
    QaBugReporterOverlay.setAutoDockedForFocusMode(false);
    UniversalStepAckBus.instance.setActivelyRecordingLiveTake(false);
    StudioLotPresenceService.instance.setActivelyRecordingLiveTake(false);
    WidgetsBinding.instance.removeObserver(this);
    _rulesBriefingTimer?.cancel();
    _preRollTimer?.cancel();
    _onlinePrepCapTimer?.cancel();
    _vuModulationTimer?.cancel();
    _reactionClearTimer?.cancel();
    _personaCutInTimer?.cancel();
    _improvTwistCompactTimer?.cancel();
    _curveballForeshadowTimer?.cancel();
    _finalLookHoldTimer?.cancel();
    _lifecycleResumeTimer?.cancel();
    _focusReticleTimer?.cancel();
    _zoomPillTimer?.cancel();
    _audioRoutePillTimer?.cancel();
    _vuDancingOffsetNotifier.dispose();
    _wrappingHoldProgressNotifier.dispose();
    _audioRouteMonitor.dispose();
    _panoramicPageController.dispose();
    _stageKeyboardFocusNode.dispose();
    _voiceAligner.detachPcmStream();
    _voiceAligner.removeListener(_onVoiceOrDialogueUpdated);
    _voiceAligner.dispose();
    _dialogueDirector.canPlayPrepBriefing = null;
    _dialogueDirector.canPlayStageDialogue = null;
    unawaited(_dialogueDirector.stopAllDialogue());
    _dialogueDirector.removeListener(_onVoiceOrDialogueUpdated);
    _dialogueDirector.dispose();
    try {
      final ch = _hypeRealtimeChannel;
      if (ch != null) {
        supabaseOrNull?.removeChannel(ch);
      }
    } catch (_) {}
    try {
      unawaited(WakelockPlus.disable());
    } catch (_) {}
    _stageManager.onForensicVocalDbfs = null;
    _stageManager.removeListener(_onStageUpdated);
    _stageManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.lobbySession.activeScene;
    final isPerformer =
        _stageManager.role == SfuParticipantRole.activePerformer;
    final cfg = GameSettingsModal.latestConfig;
    final isLifeIsImprov = cfg.lifeIsImprovMode ||
        (scene?.id.startsWith('life_improv_') ?? false);
    final actorArchetype = resolveAvatarArchetype(
      AuthService.instance.currentUserAvatar,
    );
    final screenSize = MediaQuery.sizeOf(context);
    final isWideDeXOrTvLayout = cfg.bigScreenPremiereHostView ||
        screenSize.width > 900 ||
        (screenSize.width / math.max(1.0, screenSize.height)) > 1.3;

    final isCountdownLocked = _stageManager.isRecordingTake &&
        _stageManager.performanceElapsedSeconds < 10;

    final viewfinderWidget = Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C101A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _standingOvationComboActive
              ? const Color(0xFFFFD700)
              : (_characterBrokenTriggered
                  ? const Color(0xFFE11D48)
                  : (_improvTwistTriggered
                      ? const Color(0xFFF59E0B)
                      : (_isPreRolling
                          ? const Color(0xFF06B6D4)
                          : actorArchetype.rimAccentColor))),
          width: _standingOvationComboActive ? 3.2 : 2.2,
        ),
        boxShadow: [
          if (_standingOvationComboActive)
            const BoxShadow(
              color: Color(0xAAFFD700),
              blurRadius: 20,
              spreadRadius: 2,
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Camera Layer (75-85% Clear Viewfinder) with Tap-to-Focus & Pinch-to-Zoom Optics
          LayoutBuilder(
            builder: (context, constraints) {
              final double vfW = math.max(1.0, constraints.maxWidth);
              final double vfH = math.max(1.0, constraints.maxHeight);
              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapUp: _isLocalDevicePerformer &&
                        _stageManager.hwCameraController != null &&
                        _stageManager.isCameraEnabled
                    ? (details) {
                        final norm = Offset(
                          (details.localPosition.dx / vfW)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          (details.localPosition.dy / vfH)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                        );
                        HapticFeedback.selectionClick();
                        unawaited(_stageManager.setFocusAndExposurePoint(norm));
                        _focusReticleTimer?.cancel();
                        setState(() {
                          _focusReticleNormalized = norm;
                          _showFocusReticle = true;
                        });
                        _focusReticleTimer = Timer(
                          const Duration(milliseconds: 1800),
                          () {
                            if (mounted) {
                              setState(() => _showFocusReticle = false);
                            }
                          },
                        );
                      }
                    : null,
                onScaleStart: _isLocalDevicePerformer &&
                        _stageManager.hwCameraController != null &&
                        _stageManager.maxZoomLevel > _stageManager.minZoomLevel
                    ? (_) {
                        _scaleStartZoom = _stageManager.currentZoomLevel;
                        _zoomPillTimer?.cancel();
                      }
                    : null,
                onScaleUpdate: _isLocalDevicePerformer &&
                        _stageManager.hwCameraController != null &&
                        _stageManager.maxZoomLevel > _stageManager.minZoomLevel
                    ? (details) {
                        if ((details.scale - 1.0).abs() < 0.02) return;
                        final targetZoom = _scaleStartZoom * details.scale;
                        unawaited(_stageManager.setZoomLevelValue(targetZoom));
                        if (!_showZoomPill) {
                          setState(() => _showZoomPill = true);
                        }
                      }
                    : null,
                onScaleEnd: (_) {
                  if (_showZoomPill) {
                    _zoomPillTimer?.cancel();
                    _zoomPillTimer = Timer(
                      const Duration(milliseconds: 1200),
                      () {
                        if (mounted) {
                          setState(() => _showZoomPill = false);
                        }
                      },
                    );
                  }
                },
                child: _duetModeEnabled
                    ? _buildDuetSplitScreenSurface()
                    : _buildPrimaryVideoSurface(),
              );
            },
          ),
          // Front-Camera Warm Studio Ring-Light Perimeter Edge Glow (#FFF8E7)
          if (_stageManager.isFrontRingLightEnabled &&
              _stageManager.cameraPosition == CameraPosition.front &&
              !_stealthDimmedHudMode)
            IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xCCFFF8E7),
                    width: 14,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x88FFF8E7),
                      blurRadius: 28,
                      spreadRadius: 8,
                    ),
                  ],
                ),
              ),
            ),
          // Tap-to-Focus 24K Gold Aperture Reticle + Slim Exposure Bias Slider
          if (_showFocusReticle &&
              _focusReticleNormalized != null &&
              !_stealthDimmedHudMode)
            LayoutBuilder(
              builder: (context, constraints) {
                final double px =
                    (_focusReticleNormalized!.dx * constraints.maxWidth)
                        .clamp(38.0, math.max(38.0, constraints.maxWidth - 38.0))
                        .toDouble();
                final double py =
                    (_focusReticleNormalized!.dy * constraints.maxHeight)
                        .clamp(56.0, math.max(56.0, constraints.maxHeight - 80.0))
                        .toDouble();
                final bool hasExposureRange =
                    _stageManager.maxExposureOffset >
                        _stageManager.minExposureOffset;
                return Stack(
                  children: [
                    Positioned(
                      left: px - 28,
                      top: py - 28,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 240),
                          opacity: _showFocusReticle ? 1.0 : 0.0,
                          child: const SizedBox(
                            width: 56,
                            height: 56,
                            child: CustomPaint(
                              painter: _StudioApertureReticlePainter(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (hasExposureRange)
                      Positioned(
                        left: (px + 32)
                            .clamp(
                              12.0,
                              math.max(12.0, constraints.maxWidth - 36.0),
                            )
                            .toDouble(),
                        top: (py - 56)
                            .clamp(
                              48.0,
                              math.max(48.0, constraints.maxHeight - 130.0),
                            )
                            .toDouble(),
                        child: Container(
                          width: 28,
                          height: 112,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xCC07090E),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xAAFFD700),
                              width: 1.2,
                            ),
                          ),
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 2.2,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 5.5,
                                ),
                                overlayShape: SliderComponentShape.noOverlay,
                                activeTrackColor: const Color(0xFFFFD700),
                                inactiveTrackColor: const Color(0x55FFFFFF),
                                thumbColor: const Color(0xFFFFD700),
                              ),
                              child: Slider(
                                value: _stageManager.currentExposureOffset
                                    .clamp(
                                      _stageManager.minExposureOffset,
                                      math.max(
                                        _stageManager.minExposureOffset,
                                        _stageManager.maxExposureOffset,
                                      ),
                                    )
                                    .toDouble(),
                                min: _stageManager.minExposureOffset,
                                max: math.max(
                                  _stageManager.minExposureOffset + 0.1,
                                  _stageManager.maxExposureOffset,
                                ),
                                onChanged: (val) {
                                  _focusReticleTimer?.cancel();
                                  unawaited(
                                    _stageManager.setExposureOffsetValue(val),
                                  );
                                  _focusReticleTimer = Timer(
                                    const Duration(milliseconds: 2200),
                                    () {
                                      if (mounted) {
                                        setState(() => _showFocusReticle = false);
                                      }
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          // Compact Temporary Pinch-to-Zoom Gold Pill
          if (_showZoomPill && !_stealthDimmedHudMode)
            Positioned(
              top: 52,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xD907090E),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFFFFD700),
                        width: 1.4,
                      ),
                    ),
                    child: Text(
                      '${_stageManager.currentZoomLevel.toStringAsFixed(1)}x OPTICS',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // Fixture #15 (Part B): Stealth / POV Dimmed Screen Mode for "Life Is Improv"
          if (_stealthDimmedHudMode)
            GestureDetector(
              onDoubleTap: () {
                HapticFeedback.mediumImpact();
                setState(() => _stealthDimmedHudMode = false);
              },
              child: Container(
                color: const Color(0xE6040508),
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.visibility_off_rounded,
                      color: Color(0xFF475569),
                      size: 28,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'STEALTH POV RECORDING · ${_stageManager.performanceElapsedSeconds}s / 30s',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _activeImprovTwistPrompt ??
                          (scene?.promptScript ?? 'Commit to the real-world bit.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Double-tap anywhere to restore full stage viewfinder',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // 35mm Cinema Letterbox & Archetype-Themed Corner Brackets (Fixture #5)
          if (!_stealthDimmedHudMode)
            IgnorePointer(
              child: CustomPaint(
                painter: _CinemaViewfinderPainter(
                  isRecording: _stageManager.isRecordingTake,
                  improvActive: _improvTwistTriggered || _standingOvationComboActive,
                  archetypeAccent: actorArchetype.rimAccentColor,
                ),
              ),
            ),
          // Top HUD & Audio Route Pill unified below into a single SafeArea 2-row Column to prevent overlap.
          // Real-Time Vocal VU Meter along right edge
          if (!_stealthDimmedHudMode)
            Positioned(
              top: 54,
              bottom: 120,
              right: 10,
              child: _buildVocalProjectionVuMeter(),
            ),
          // Fixture #7: Standing Ovation Crowd Combo (1.15x) Badge (positioned cleanly above teleprompter)
          if (_standingOvationComboActive && !_stealthDimmedHudMode)
            Positioned(
              top: 108,
              left: 12,
              right: 54,
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFD700), Color(0xFFF59E0B)],
                      ),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: const Color(0xFF05070B), width: 2),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '🔥 STANDING OVATION COMBO · 1.15x CROWD MULTIPLIER',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF05070B),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // Fixture #5: 1.2-Second Diagonal Boondocks Persona Cut-In
          // Anchored cleanly in top-right/below-header slot (zero Co-Star/teleprompter overlap)
          if (_showPersonaCutIn && !_stealthDimmedHudMode)
            Positioned(
              top: 94,
              right: 42,
              child: IgnorePointer(
                ignoring: true,
                child: Transform.rotate(
                  angle: -0.04,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xEB07090E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: actorArchetype.rimAccentColor,
                        width: 2.0,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0xFF05070B),
                          offset: Offset(3, 3),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: BoondocksAvatarPortrait(
                            archetype: actorArchetype,
                            size: 36,
                            isSelected: true,
                            animationPhase: 0.0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              actorArchetype.name.toUpperCase(),
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: actorArchetype.rimAccentColor,
                              ),
                            ),
                            Text(
                              _personaCutInBanner,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD700),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_lastTomatoSplatAt != null &&
              DateTime.now().difference(_lastTomatoSplatAt!).inSeconds < 3 &&
              !_stealthDimmedHudMode)
            Positioned(
              top: 120,
              left: 24,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xD9E11D48),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF05070B),
                      width: 3,
                    ),
                  ),
                  child: const Text(
                    '🍅 SPLAT!',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          if (_lastStandingOvationAt != null &&
              DateTime.now().difference(_lastStandingOvationAt!).inSeconds < 3 &&
              !_stealthDimmedHudMode)
            Positioned(
              bottom: 104,
              right: 34,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xD910B981),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: const Color(0xFFFFD700),
                      width: 2,
                    ),
                  ),
                  child: Text(
                    '👏 OVATION x$_standingOvationCount · 🌹 $_goldenRoseCount',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          // Velvet Carpet Stage Vignette & Spotlight Sweep FX
          if (_velvetCarpetVignetteActive && !_stealthDimmedHudMode)
            IgnorePointer(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 0.92,
                    colors: [
                      Colors.transparent,
                      Color(0x66E11D48),
                      Color(0xAA3B0412),
                    ],
                    stops: [0.55, 0.85, 1.0],
                  ),
                ),
              ),
            ),
          // Blinding Paparazzi Flash Frenzy Burst FX
          if (_paparazziFrenzyActive && !_stealthDimmedHudMode)
            IgnorePointer(
              child: Container(
                color: const Color(0x88FFFBEB),
                alignment: Alignment.topCenter,
                padding: const EdgeInsets.only(top: 110),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xEB05070B),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFFFD700), width: 2),
                  ),
                  child: const Text(
                    '📸 PAPARAZZI FLASH FRENZY · SHUTTER BURST ACTIVE!',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
              ),
            ),
          // Zero-Lag Hybrid Voice-Synced Teleprompter (Slim 2–3 line strip, Top Lens-Adjacent or Lower-Third)
          if (scene != null && !_isPreRolling && !_stealthDimmedHudMode)
            _buildTeleprompterOverlay(scene),
          // Unified 2-Row SafeArea Top Viewfinder HUD (ZERO overlapping badges, 65%+ clear central viewfinder)
          if (!_stealthDimmedHudMode)
            Positioned(
              top: 6,
              left: 10,
              right: 10,
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ROW 1: Single Slim Top Turn Beacon + Personal Calibrated Vocal Dot + Right Hardware Toolbar
                    if (!_isRulesBriefingActive)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: _buildSingleSlimTurnBeacon(
                              actorArchetype.rimAccentColor,
                            ),
                          ),
                          if (!_isPreRolling &&
                              _stagePhase == SoundstagePhase.rolling &&
                              _activeModeSetup.guidanceLevel ==
                                  StageGuidanceLevel.full) ...[
                            const SizedBox(width: 6),
                            _buildPersonalCalibratedVocalDot(),
                          ],
                          const SizedBox(width: 6),
                          // RIGHT: Compact 3-Icon Toolbar (during live take) OR Prep/Stealth Badge (during pre-roll)
                          if (!_isPreRolling)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isLifeIsImprov)
                                  _buildCornerIconButton(
                                    icon: Icons.visibility_off_rounded,
                                    tooltip: 'Stealth HUD',
                                    active: false,
                                    accentColor: const Color(0xFFA55577),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _stealthDimmedHudMode = !_stealthDimmedHudMode;
                                      });
                                    },
                                  ),
                                _buildCornerIconButton(
                                  icon: Icons.lightbulb_rounded,
                                  tooltip: 'AI Director Cue / Tip',
                                  active: false,
                                  accentColor: const Color(0xFFFFD700),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _showStageControlsSheet = false;
                                      _showAudienceFxPopover = false;
                                    });
                                    _stageTipBoxKey.currentState?.show();
                                  },
                                ),
                                _buildCornerIconButton(
                                  icon: Icons.theater_comedy_rounded,
                                  tooltip: 'Audience & FX',
                                  active: _showAudienceFxPopover,
                                  accentColor: const Color(0xFF0CB6D4),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _showAudienceFxPopover = !_showAudienceFxPopover;
                                      _showStageControlsSheet = false;
                                    });
                                  },
                                ),
                                _buildCornerIconButton(
                                  icon: Icons.tune_rounded,
                                  tooltip: 'Stage Controls',
                                  active: _showStageControlsSheet,
                                  accentColor: const Color(0xFFF5DEB3),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _showStageControlsSheet = !_showStageControlsSheet;
                                      _showAudienceFxPopover = false;
                                    });
                                  },
                                ),
                              ],
                            )
                          else
                            Flexible(
                              flex: 3,
                              child: Container(
                                height: 30,
                                padding: const EdgeInsets.symmetric(horizontal: 9),
                                decoration: BoxDecoration(
                                  color: const Color(0xD907090E),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFF59E0B),
                                    width: 1.1,
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _stagePhase == SoundstagePhase.scriptPrep
                                        ? (_onlinePrepCapSecondsLeft != null
                                            ? 'PREP · ${_onlinePrepCapSecondsLeft}s'
                                            : 'REHEARSE')
                                        : 'ROLLING · $_preRollSecondsLeft',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.0,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    // Silent 2.5s Curveball Foreshadow Top Pill (before Twist Banner opens)
                    if (!_isPreRolling &&
                        _stagePhase == SoundstagePhase.rolling &&
                        _curveballForeshadowActive &&
                        !_improvTwistTriggered) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xEB07090E),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(0xFFFFD700),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFD700)
                                    .withValues(alpha: 0.35),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '⚡ TWIST IN $_curveballForeshadowCountdown…',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                                color: Color(0xFFFFD700),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ] else if (_activeDirectorsTwist != null) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: DirectorsTwistDockedTickerPill(
                          twist: _activeDirectorsTwist!,
                        ),
                      ),
                    ] else if (_improvTwistTriggered &&
                        _activeImprovTwistPrompt != null) ...[
                      const SizedBox(height: 6),
                      IgnorePointer(
                        ignoring: true,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: _isImprovTwistCompacted ? 4 : 7,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _isImprovTwistCompacted
                                  ? const [
                                      Color(0xB3991B1B),
                                      Color(0xB3B45309),
                                    ]
                                  : const [
                                      Color(0xEE991B1B),
                                      Color(0xEEB45309),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(
                              _isImprovTwistCompacted ? 999 : 10,
                            ),
                            border: Border.all(
                              color: const Color(0xFFFFD700),
                              width: _isImprovTwistCompacted ? 1.1 : 1.5,
                            ),
                            boxShadow: _isImprovTwistCompacted
                                ? const []
                                : const [
                                    BoxShadow(
                                      color: Color(0x88F59E0B),
                                      blurRadius: 8,
                                    ),
                                  ],
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.bolt_rounded,
                                size: 15,
                                color: Color(0xFFFFD700),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _isImprovTwistCompacted
                                      ? 'TWIST ACTIVE (+5): ${_activeImprovTwistPrompt!}'
                                      : 'DIRECTOR\'S CUT TWIST! (+5.0 BONUS) — ${_activeImprovTwistPrompt!}',
                                  maxLines: _isImprovTwistCompacted ? 1 : 2,
                                  softWrap: true,
                                  overflow: TextOverflow.fade,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize:
                                        _isImprovTwistCompacted ? 10.5 : 11.2,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    // Compact floating Stage Controls Sheet (auto-collapses on selection)
                    if (_showStageControlsSheet && !_isPreRolling) ...[
                      const SizedBox(height: 6),
                      _buildFloatingStageControlsPopover(scene),
                    ],
                    // Compact floating Audience / FX Popover
                    if (_showAudienceFxPopover && !_isPreRolling) ...[
                      const SizedBox(height: 6),
                      _buildFloatingAudienceFxPopover(cfg),
                    ],
                    // Phase 2 Feature 5: Non-blocking 2-second Bluetooth / AirPods Audio Route Pill
                    if (_showAudioRouteUpdatedPill) ...[
                      const SizedBox(height: 6),
                      IgnorePointer(
                        ignoring: true,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xF007090E),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFFFD700),
                                width: 1.5,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.headset_mic_rounded,
                                  size: 14,
                                  color: Color(0xFF22C55E),
                                ),
                                SizedBox(width: 7),
                                Text(
                                  'Audio route updated — Mic Active',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFFFD700),
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    // Live Floating Spectator Reactions
                    if (_latestReactionBanner != null) ...[
                      const SizedBox(height: 6),
                      IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xEB07090E),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _latestReactionColor,
                              width: 1.5,
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _latestReactionBanner!,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: _latestReactionColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    // Browser Audio Autoplay Unlock Pill
                    if (_stageManager.needsBrowserAudioUnlock) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              unawaited(_stageManager.unlockBrowserStageAudio());
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFE11342),
                                    Color(0xFF991B1B),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFFFD700),
                                  width: 1.8,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.volume_up_rounded,
                                    size: 16,
                                    color: Color(0xFFFFD700),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'TAP TO UNLOCK LIVE STAGE AUDIO',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          // Disappearing AI Director Cue / Coaching Tip Box (6.0s animated gold countdown)
          if (scene != null && !_isPreRolling && !_stealthDimmedHudMode)
            DisappearingAiTipBox(
              key: _stageTipBoxKey,
              title: 'DIRECTOR\'S LIVE CUE',
              tips: <String>[
                'CUE: ${scene.directorCue}',
                'TARGET: ${scene.emotionalTarget} — hold eyes on the lens through your final beat.',
              ],
              displayDuration: const Duration(seconds: 6),
              initiallyVisible: false,
              padding: const EdgeInsets.fromLTRB(12, 54, 12, 0),
            ),
          // Non-Blocking Frame Guard: subtle amber border + 2-word pill ONLY if face leaves frame / dark lens
          if (_stagePhase == SoundstagePhase.rolling &&
              !_stealthDimmedHudMode &&
              !GameSettingsModal.latestConfig.voiceOnlyRadioDrama &&
              _stageManager.isCameraEnabled &&
              _isLocalDevicePerformer)
            _buildNonBlockingFrameGuardOverlay(),
          // Sleek Thumb-Reachable Bottom-Right Corner Wrap / Cut Pill
          if (_stagePhase == SoundstagePhase.rolling &&
              !_isRulesBriefingActive &&
              !_stealthDimmedHudMode)
            _buildBottomRightWrapCutPill(),
          // Beat 1: Untimed 3-Card Script Prep & Practice Run Gate
          if (_stagePhase == SoundstagePhase.scriptPrep &&
              !_stealthDimmedHudMode)
            _buildScriptPrepRehearsalGate(scene),
          // Beat 2: Crisp 3-2-1 Clapperboard Countdown + Pulsing Under-Lens EYES HERE Dot
          if (_stagePhase == SoundstagePhase.countdown &&
              !_stealthDimmedHudMode)
            _buildPreRollClapperboardOverlay(scene),
          // Beat 4: 1.75s Final Look Hold Shutter Ring (`HOLD YOUR EXPRESSION… CUT!`)
          if (_stagePhase == SoundstagePhase.wrapping)
            _buildFinalLookHoldOverlay(),
          // Beat 5: Clean Take Wrap & Slim Progress Bar (`Saving clip → Sending to Judges`)
          if (_stagePhase == SoundstagePhase.completed)
            _buildCompletedTakeProgressOverlay(),
        ],
      ),
    );

    return KeyboardListener(
      focusNode: _stageKeyboardFocusNode,
      autofocus: true,
      onKeyEvent: (event) {
        if (event is! KeyDownEvent) return;
        final focusedWidget =
            FocusManager.instance.primaryFocus?.context?.widget;
        if (focusedWidget is EditableText) return;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.enter) {
          if (_stagePhase == SoundstagePhase.scriptPrep) {
            _handleActorReadyToRoll();
          } else if (_stagePhase == SoundstagePhase.countdown) {
            _beginRollingTake();
          } else if (key == LogicalKeyboardKey.space) {
            _triggerImprovTwist();
          }
        } else if (key == LogicalKeyboardKey.keyM) {
          unawaited(_stageManager.toggleMicrophone());
        } else if (key == LogicalKeyboardKey.keyC) {
          unawaited(_stageManager.toggleCamera());
        } else if (key == LogicalKeyboardKey.keyL) {
          unawaited(_stageManager.toggleStudioLight());
        } else if (key == LogicalKeyboardKey.digit1) {
          _panoramicPageController.animateToPage(
            0,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        } else if (key == LogicalKeyboardKey.digit2) {
          _panoramicPageController.animateToPage(
            1,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        } else if (key == LogicalKeyboardKey.digit3) {
          _panoramicPageController.animateToPage(
            2,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF07090E),
        appBar: GameAppBar(
          title: isLifeIsImprov
              ? '🕵️ Life Is Improv #${widget.lobbySession.roomCode}'
              : 'Stage #${widget.lobbySession.roomCode}',
          activeRoomCode: widget.lobbySession.roomCode,
          isRecordingCountdownActive: isCountdownLocked,
          onStartOver: () async {
            setState(() {
              _improvTwistTriggered = false;
              _activeImprovTwistPrompt = null;
              _characterBrokenTriggered = false;
              _standingOvationComboActive = false;
            });
            _startPreRollCountdown();
            await _stageManager.resumeStageAfterJudging(
              targetEmotion:
                  scene?.emotionalTarget ?? 'Dramatic Intensity',
            );
          },
        ),
        body: Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.turnSyncController != null) ...[
                      CastTurnStepperRail(
                        controller: widget.turnSyncController!,
                        compactHudMode: true,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (widget.isAudiencePeekMode) ...[
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: const Color(0xFF140B14),
                            foregroundColor: const Color(0xFFFFD700),
                            side: const BorderSide(
                              color: Color(0xFFFFD700),
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            Navigator.of(context).pop<bool>(false);
                          },
                          icon: const Icon(Icons.meeting_room_rounded, size: 18),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '🪞 BACK TO DRESSING ROOM',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (widget.turnSyncController == null &&
                        (_totalAckPlayersCount > 1 ||
                            GameSettingsModal
                                .latestConfig.threeActBlockbusterTournament)) ...<Widget>[
                      const LivePlayerStatusStrip(
                        margin: EdgeInsets.only(bottom: 6),
                        compact: true,
                      ),
                    ],
                    _buildPanoramicFloatingTabBar(),
                    const SizedBox(height: 10),
                    Expanded(
                      child: PageView(
                        controller: _panoramicPageController,
                        physics: _isStageNavigationLocked
                            ? const NeverScrollableScrollPhysics()
                            : const PageScrollPhysics(),
                        onPageChanged: (index) {
                          if (_isStageNavigationLocked && index != 1) {
                            _panoramicPageController.jumpToPage(1);
                            return;
                          }
                          HapticFeedback.selectionClick();
                          setState(() {
                            _activePanoramicTab = index;
                          });
                        },
                        children: [
                          // Panel 1 (Left - Director's Booth): Hardware toggles & stage controls
                          _KeepAliveStageTab(
                            child: _buildDirectorsBoothPanel(
                              isPerformer: isPerformer,
                              scene: scene,
                            ),
                          ),
                          // Panel 2 (Center - Main Stage): 100% dedicated to CameraPreview / LiveKit feed & Teleprompter
                          _KeepAliveStageTab(
                            child: isWideDeXOrTvLayout
                                ? _buildWideStudioControlDeckLayout(
                                    viewfinderWidget: viewfinderWidget,
                                    scene: scene,
                                    isPerformer: isPerformer,
                                  )
                                : viewfinderWidget,
                          ),
                          // Panel 3 (Right - Spectator Lounge): Live Studio Audience viewport
                          _KeepAliveStageTab(
                            child: _buildLiveStudioAudiencePanel(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Director's Twist ticker pill is now mounted cleanly in Row 2 of the unified top HUD.
            // Phase 3 Feature 5: 1.4s Cel-Shaded Diagonal Comic Cut-In (strict IgnorePointer)
            if (_showDirectorsTwistSlash && _activeDirectorsTwist != null)
              Positioned.fill(
                child: DirectorsTwistComicSlashOverlay(
                  key: ValueKey<int>(_directorsTwistSlashSeq),
                  twist: _activeDirectorsTwist!,
                  onAnimationComplete: () {
                    if (!mounted) return;
                    setState(() => _showDirectorsTwistSlash = false);
                  },
                ),
              ),
            // Even while peeking at the Audience Bleachers, pop the 5-Second Stage Call
            // the instant it becomes this actor's turn!
            if (widget.isAudiencePeekMode && widget.turnSyncController != null)
              StageCallFiveSecondOverlay(
                controller: widget.turnSyncController!,
                onStepOnStageNow: () {
                  widget.turnSyncController!.acknowledgeStageCallAndEnterStage();
                  Navigator.of(context).pop<bool>(true);
                },
              ),
          ],
        ),
      ),
    );
  }

  bool get _isStageNavigationLocked =>
      _isLocalDevicePerformer &&
      (_stagePhase == SoundstagePhase.countdown ||
          _stagePhase == SoundstagePhase.rolling ||
          _stageManager.isFinishingTake ||
          _isNavigatingToVerdict);

  Widget _buildPanoramicFloatingTabBar() {
    final bool navLocked = _isStageNavigationLocked;
    final bool compactRecordingStrip = _stageManager.isRecordingTake;
    const tabs = <({int index, String label})>[
      (index: 0, label: '🎛️ BOOTH'),
      (index: 1, label: '🎬 STAGE'),
      (index: 2, label: '🍿 AUDIENCE'),
    ];
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: EdgeInsets.all(compactRecordingStrip ? 2 : 4),
      decoration: BoxDecoration(
        color: compactRecordingStrip
            ? const Color(0xFF07090E).withValues(alpha: 0.72)
            : const Color(0xEB0B0E17),
        borderRadius: BorderRadius.circular(compactRecordingStrip ? 10 : 14),
        border: Border.all(
          color: const Color(0xFF05070B),
          width: compactRecordingStrip ? 1.5 : 2.5,
        ),
        boxShadow: compactRecordingStrip
            ? const []
            : const [
                BoxShadow(
                  color: Color(0xFF05070B),
                  offset: Offset(4, 4),
                  blurRadius: 0,
                ),
              ],
      ),
      child: Row(
        children: tabs.map((tab) {
          final isSelected = _activePanoramicTab == tab.index;
          final bool isDisabledDuringTake = navLocked && tab.index != 1;
          return Expanded(
            child: Opacity(
              opacity: isDisabledDuringTake ? 0.42 : 1.0,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: isDisabledDuringTake
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _activePanoramicTab = tab.index;
                          });
                          _panoramicPageController.animateToPage(
                            tab.index,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                          );
                        },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: BoxConstraints(
                      minHeight: compactRecordingStrip ? 28 : 46,
                    ),
                    padding: EdgeInsets.symmetric(
                      vertical: compactRecordingStrip ? 4 : 11,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? const LinearGradient(
                              colors: [Color(0xFFE11342), Color(0xFF991B1B)],
                            )
                          : null,
                      color: isSelected ? null : Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        compactRecordingStrip ? 7 : 10,
                      ),
                      border: isSelected
                          ? Border.all(
                              color: const Color(0xFFFFD700),
                              width: compactRecordingStrip ? 1.2 : 1.6,
                            )
                          : null,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isDisabledDuringTake
                              ? '🔒 ${tab.label}'
                              : tab.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: compactRecordingStrip ? 9.5 : 11.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: compactRecordingStrip ? 0.4 : 0.8,
                            color: isSelected
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDirectorsBoothPanel({
    required bool isPerformer,
    required ScenePrompt? scene,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0E17),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF05070B),
          width: 3.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x26FFD700),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFFFD700)),
                  ),
                  child: const Text(
                    '🎛️ DIRECTOR\'S BOOTH · HARDWARE & RIGGING',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Configure your camera, microphone, lens orientation, or end the take for Tri-Modal Judging. Swipe right or tap 🎬 STAGE above to return to the unobstructed viewfinder.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            _buildStageControlBar(isPerformer),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF111624),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: ValueListenableBuilder<AdaptiveTeleprompterProfile>(
                valueListenable:
                    AdaptiveTeleprompterProfileStore.instance.profileNotifier,
                builder: (context, profile, _) {
                  final double floorDb = _voiceAligner.isRoomFloorAutoLocked
                      ? _voiceAligner.ambientRoomFloorDbfs
                      : profile.lastAmbientRoomFloorDb;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.graphic_eq_rounded,
                            size: 16,
                            color: Color(0xFF0CB6D4),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Adaptive Voice-Sync Engine',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          _buildAdaptivePaceTrimChip(),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Room Floor ${floorDb.toStringAsFixed(0)}dB · Pace ${profile.estimatedWpm} WPM · Pauses instantly on silence & learns from every take.',
                        style: const TextStyle(
                          fontSize: 10.5,
                          height: 1.35,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (scene != null) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF111624),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACTIVE SCENE DOSSIER · ${scene.title.toUpperCase()}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '"${scene.promptScript}"',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Director Cue: ${scene.directorCue}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
              const SizedBox(height: 16),
            _buildStageParallaxFlanksFxDeck(),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFFFD700),
                side: const BorderSide(color: Color(0xFFFFD700), width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () {
                _panoramicPageController.animateToPage(
                  1,
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                );
              },
              icon: const Icon(Icons.videocam_rounded, size: 18),
              label: const Text(
                'RETURN TO 🎬 MAIN STAGE VIEWFINDER',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveStudioAudiencePanel() {
    final lobbyPlayers = widget.lobbySession.players;
    final effectivePlayers = lobbyPlayers.isNotEmpty
        ? lobbyPlayers
        : <LobbyPlayer>[
            LobbyPlayer(
              id: 'local_${widget.localUserId}',
              lobbyId: widget.lobbySession.id,
              userId: widget.localUserId,
              displayName: widget.localDisplayName,
              isHost: true,
              isReady: true,
              avatarArchetypeId: AuthService.instance.currentUserAvatar,
            ),
          ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0E17),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF05070B),
          width: 3.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LivePlayerStatusStrip(
              margin: EdgeInsets.only(bottom: 10),
              compact: true,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text(
                    '🍿 LIVE STUDIO AUDIENCE VIEWPORT',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121722),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0xFF0CB6D4)),
                  ),
                  child: Text(
                    '🌹 $_goldenRoseCount  ·  🍅 $_tomatoSplatCount  ·  👏 $_standingOvationCount',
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
            const SizedBox(height: 12),
            ...effectivePlayers.asMap().entries.map((entry) {
              final idx = entry.key;
              final player = entry.value;
              final isLocal = player.userId == widget.localUserId;
              final resolvedAvatarId = isLocal
                  ? AuthService.instance.currentUserAvatar
                  : player.avatarArchetypeId;
              final archetype = resolveAvatarArchetype(resolvedAvatarId);
              final isActiveTurn =
                  idx == widget.lobbySession.currentPlayerIndex;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF111624),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isActiveTurn
                        ? const Color(0xFFFFD700)
                        : archetype.rimAccentColor.withValues(alpha: 0.6),
                    width: isActiveTurn ? 2.2 : 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: BoondocksAvatarPortrait(
                        archetype: archetype,
                        size: 52,
                        isSelected: isActiveTurn || isLocal,
                        animationPhase: 0.0,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${player.displayName}${isLocal ? ' (YOU)' : ''}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${archetype.name} · ${isActiveTurn ? 'ON STAGE NOW' : 'SPECTATING IN LOUNGE'}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isActiveTurn
                                  ? const Color(0xFFFFD700)
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '🌹 $_goldenRoseCount',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFD700),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '🍅 $_tomatoSplatCount',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFE11D48),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            _buildSpectatorStrip(),
            const SizedBox(height: 12),
            _buildStageParallaxFlanksFxDeck(),
          ],
        ),
      ),
    );
  }

  Widget _buildStageParallaxFlanksFxDeck() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111624),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD700), width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.auto_awesome_motion_rounded,
                color: Color(0xFFFFD700),
                size: 16,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'RED CARPET STAGE FX DECK · TAP TO TRIGGER ON STAGE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.heavyImpact();
                    SoundstageAudioController.instance.playPaparazziFlashBurst();
                    setState(() {
                      _paparazziFrenzyActive = true;
                      _latestReactionBanner =
                          '📸 LEFT FLANK · PAPARAZZI FLASH FRENZY TRIGGERED!';
                      _latestReactionColor = const Color(0xFFFFD700);
                    });
                    Future<void>.delayed(const Duration(milliseconds: 650), () {
                      if (mounted) {
                        setState(() => _paparazziFrenzyActive = false);
                      }
                    });
                  },
                  child: Column(
                    children: [
                      const LeftFlankPaparazziDuoRig(phase: 0.3, height: 92),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF07090E),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFFFD700)),
                        ),
                        child: const Text(
                          '📸 PAPARAZZI BURST',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFD700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    SoundstageAudioController.instance.playCurtainSwish();
                    setState(() {
                      _velvetCarpetVignetteActive =
                          !_velvetCarpetVignetteActive;
                      _latestReactionBanner = _velvetCarpetVignetteActive
                          ? '🎬 POV · 3D VELVET CARPET VIGNETTE & SPOTLIGHT ON!'
                          : '🎬 POV · VELVET CARPET VIGNETTE OFF';
                      _latestReactionColor = const Color(0xFFE11D48);
                    });
                  },
                  child: Column(
                    children: [
                      const FirstPersonRedCarpetPovCardRig(
                        phase: 0.5,
                        height: 92,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _velvetCarpetVignetteActive
                              ? const Color(0x33E11D48)
                              : const Color(0xFF07090E),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFE11D48)),
                        ),
                        child: Text(
                          _velvetCarpetVignetteActive
                              ? '🎬 VIGNETTE ON'
                              : '🎬 VELVET POV',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFF5DEB3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.heavyImpact();
                    SoundstageAudioController.instance.playCrowdOvation();
                    _applyStageHypeReaction(
                      kind: 'rose',
                      senderName: 'VIP ENTOURAGE',
                    );
                    _applyStageHypeReaction(
                      kind: 'ovation',
                      senderName: 'VIP ENTOURAGE',
                    );
                  },
                  child: Column(
                    children: [
                      const RightFlankVipEntourageRig(phase: 0.7, height: 92),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF07090E),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF0CB6D4)),
                        ),
                        child: const Text(
                          '🌹 VIP HYPE SHOWER',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0CB6D4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Fixture #12: 3-Pane Studio Control Deck for Samsung DeX, Foldables, Desktop Web & TV Screen-Share.
  Widget _buildWideStudioControlDeckLayout({
    required Widget viewfinderWidget,
    required ScenePrompt? scene,
    required bool isPerformer,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left Pane: Scene Dossier & Teleprompter Cue Sheet
        Expanded(
          flex: 3,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0D111C),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '📺 STUDIO CONTROL DECK · TELEPROMPTER',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    scene?.title ?? 'Studio Screen Test',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${scene?.characterName ?? 'Lead'} · ${scene?.filmOrSeries ?? ''} (${scene?.releaseYear ?? 2025})',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '"${scene?.promptScript ?? ''}"',
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Director Note: ${scene?.directorCue ?? ''}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Desktop / DeX Shortcuts: [SPACE] Roll / Curveball · [M] Mic · [C] Cam · [L] Light · [1/2/3] Tabs',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Center Pane: 16:9 / 9:16 Live Viewfinder
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: viewfinderWidget),
              const SizedBox(height: 8),
              _buildStageControlBar(isPerformer),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // Right Pane: 10-Player SFU Spectator Gallery & Hype Soundboard
        Expanded(
          flex: 3,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSpectatorStrip(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Resolves the live authoritative Story / Quick Play / custom scene dialogue
  /// expectation directly from `kSeason1Episodes` and `kQuickPlayCatalog15` so
  /// the on-screen speaker badge, cyan Co-Star banner, and MP3 content-match
  /// guard are 100% synchronized to the active scene.
  ({
    String prepText,
    String coStarVoiceKey,
    String coStarDisplayName,
    String coStarLine,
    String curveballText,
  }) _resolveLiveDialogueExpectation(ScenePrompt? scene) {
    final String normalizedId =
        SinglePlayerDialogueDirector.normalizeSceneId(scene?.id);

    StoryEpisode? storyEpisode;
    if (normalizedId.startsWith('s1_e')) {
      for (final StoryEpisode ep in kSeason1Episodes) {
        if (ep.id.toLowerCase() == normalizedId) {
          storyEpisode = ep;
          break;
        }
      }
    }
    if (storyEpisode != null) {
      final String prepText =
          'Scene: ${storyEpisode.title}. '
          '${SinglePlayerDialogueDirector.stripStageCues(storyEpisode.directorCue)}';
      final bool isBossDuet = storyEpisode.isBossDuet &&
          storyEpisode.duetLeadB.trim().isNotEmpty;
      if (isBossDuet) {
        final String rawSpeaker = storyEpisode.bossCoStarId ??
            storyEpisode.bossCoStarName ??
            storyEpisode.leadCharacterId;
        final String voiceKey =
            SinglePlayerDialogueDirector.resolveVoiceKey(rawSpeaker);
        final String displayName =
            SinglePlayerDialogueDirector.resolveSpeakerDisplayName(
          rawSpeaker,
          fallbackVoiceKey: voiceKey,
        );
        return (
          prepText: prepText,
          coStarVoiceKey: voiceKey,
          coStarDisplayName: displayName,
          coStarLine: SinglePlayerDialogueDirector.stripStageCues(
            storyEpisode.duetLeadB,
          ),
          curveballText: SinglePlayerDialogueDirector.stripStageCues(
            storyEpisode.improvCurveball,
          ),
        );
      }

      StoryDialogueBeat? chosenBeat;
      for (final StoryDialogueBeat b in storyEpisode.dialogueBeats) {
        if (b.speakerId == storyEpisode.leadCharacterId) {
          chosenBeat = b;
        }
      }
      chosenBeat ??= storyEpisode.dialogueBeats.isNotEmpty
          ? storyEpisode.dialogueBeats.last
          : null;
      final String voiceKey = SinglePlayerDialogueDirector.resolveVoiceKey(
        storyEpisode.leadCharacterId,
      );
      final String displayName =
          SinglePlayerDialogueDirector.resolveSpeakerDisplayName(
        storyEpisode.leadCharacterId,
        fallbackVoiceKey: voiceKey,
      );
      return (
        prepText: prepText,
        coStarVoiceKey: voiceKey,
        coStarDisplayName: displayName,
        coStarLine: chosenBeat != null
            ? SinglePlayerDialogueDirector.stripStageCues(chosenBeat.line)
            : '',
        curveballText: SinglePlayerDialogueDirector.stripStageCues(
          storyEpisode.improvCurveball,
        ),
      );
    }

    QuickPlayScene? qpScene;
    if (normalizedId.startsWith('qp_')) {
      for (final QuickPlayScene qp in kQuickPlayCatalog15) {
        if (qp.id.toLowerCase() == normalizedId) {
          qpScene = qp;
          break;
        }
      }
    }
    if (qpScene != null) {
      return (
        prepText:
            'Scene: ${qpScene.title}. '
            '${SinglePlayerDialogueDirector.stripStageCues(qpScene.directorCue)}',
        coStarVoiceKey: 'costar_lead',
        coStarDisplayName: 'SCENE CO-STAR',
        coStarLine:
            "Alright, spotlight's on you for ${qpScene.title}. Hit me with your best take.",
        curveballText: SinglePlayerDialogueDirector.stripStageCues(
          qpScene.improvCurveball,
        ),
      );
    }

    return (
      prepText: scene != null
          ? SinglePlayerDialogueDirector.stripStageCues(scene.directorCue)
          : '',
      coStarVoiceKey: 'costar_lead',
      coStarDisplayName: 'SCENE CO-STAR',
      coStarLine: scene != null
          ? SinglePlayerDialogueDirector.stripStageCues(scene.duetLeadB)
          : '',
      curveballText: scene != null
          ? SinglePlayerDialogueDirector.stripStageCues(scene.improvTwist)
          : '',
    );
  }

  /// Beat 1 (`scriptPrep`, untimed): 3 clean scannable cards + 0-token Practice Run.
  /// Card A: Role, Target Emotion, Active Pacing Mode, live Face/Mic/Route Readiness,
  ///         soft guest baseline note, and pinned Re-Take Coaching Banner (when re-taking).
  /// Card B: Interactive Table Read with full `[STAGE CUES]`, tappable cyan Co-Star
  ///         line preview (pre-buffered `.mp3` with `AndroidAudioFocus.none`), & Director Briefing.
  /// Card C: Sticky `I'M READY — START CAMERA & ROLL` + optional 0-token `PRACTICE RUN`.
  Widget _buildScriptPrepRehearsalGate(ScenePrompt? scene) {
    final liveDialogue = _resolveLiveDialogueExpectation(scene);
    final String coStarLine = liveDialogue.coStarLine;
    final String coStarSpeaker = liveDialogue.coStarDisplayName;
    final String playerScript = _resolvePlayerScriptForTeleprompter(scene);
    final ModeSetupConfig setupCfg = _activeModeSetup;
    final String? coachingTip = widget.previousCoachingTip?.trim();
    final bool hasCoachingTip = coachingTip != null && coachingTip.isNotEmpty;
    final bool isCalibrated = _isActorBiometricCalibrated;
    final DialogueClipSpec? rawPrepSpec = _dialogueDirector.resolvePrepBriefing(
      scene?.id,
      allowUniversalFallback: !(SinglePlayerDialogueDirector.normalizeSceneId(
                scene?.id,
              ).startsWith('s1_e') ||
          SinglePlayerDialogueDirector.normalizeSceneId(
            scene?.id,
          ).startsWith('qp_')),
    );
    final bool hasPrepAudio = rawPrepSpec != null &&
        _dialogueDirector.isBeatMatchingLiveScript(
          beat: rawPrepSpec,
          expectedSceneId: scene?.id ?? '',
          expectedTriggerAt: 'prep_intro',
          expectedSpeakerOrKey: 'director',
          expectedText:
              liveDialogue.prepText.isNotEmpty ? liveDialogue.prepText : null,
        );

    return Positioned.fill(
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0xF007090E),
              Color(0xF50B0E17),
              Color(0xFA07090E),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Re-Take Coaching Tip Banner (pinned at top when launched via Re-Take)
                if (hasCoachingTip) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1409),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFFD700),
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '🎯 DIRECTOR\'S NOTE FOR THIS TAKE',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                              color: Color(0xFFFFD700),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          coachingTip,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF5DEB3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // CARD A: Role, Target Emotion, Pacing Mode & Live Face/Mic/Route Readiness
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1320),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFF5DEB3).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildPrepStatusChip(
                            label: _onlinePrepCapSecondsLeft != null
                                ? '📖 PREP · ${_onlinePrepCapSecondsLeft}s'
                                : '📖 SCRIPT PREP · UNTIMED',
                            color: const Color(0xFF0CB6D4),
                          ),
                          if (scene != null)
                            _buildPrepStatusChip(
                              label: '🎯 ${scene.emotionalTarget.toUpperCase()}',
                              color: const Color(0xFFFFD700),
                            ),
                          _buildPrepStatusChip(
                            label: '⏱ ${setupCfg.pacingMode.shortChip}',
                            color: const Color(0xFFF5DEB3),
                          ),
                          _buildPrepStatusChip(
                            label: _audioRouteMonitor.isExternalAudioRoute
                                ? '🎧 ${_audioRouteMonitor.currentRouteLabel}'
                                : '🔊 ${_audioRouteMonitor.currentRouteLabel}',
                            color: _audioRouteMonitor.isExternalAudioRoute
                                ? const Color(0xFF22C55E)
                                : const Color(0xFF0CB6D4),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildPreTakeMicAndLightingCheckBar(),
                      if (!isCalibrated) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Quick guest baseline active — calibrate in Dressing Room for sharper scoring',
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFF5DEB3)
                                .withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // CARD B: Interactive Table Read OR Live 0-Token Practice Run
                Expanded(
                  child: _isPracticeRunActive
                      ? _buildLocalPracticeRunCard(scene)
                      : Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF101522),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFFFD700)
                                  .withValues(alpha: 0.65),
                              width: 1.6,
                            ),
                          ),
                          child: SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  scene?.title ?? 'Soundstage Screen Test',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    height: 1.15,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'CHARACTER: ${(scene?.characterName ?? _currentPerformerDisplayName).toUpperCase()}'
                                  '${scene != null && scene.filmOrSeries.isNotEmpty ? ' · ${scene.filmOrSeries}' : ''}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0CB6D4),
                                  ),
                                ),
                                if (scene != null &&
                                    scene.directorCue.trim().isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0A0E17),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: const Color(0xFF334155),
                                      ),
                                    ),
                                    child: Text(
                                      '🎬 DIRECTOR\'S CUE: ${scene.directorCue}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        height: 1.38,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFE2E8F0),
                                      ),
                                    ),
                                  ),
                                ],
                                if (coStarLine.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        unawaited(
                                          _dialogueDirector
                                              .previewCoStarLineInPrep(
                                            sceneId: scene?.id,
                                            fallbackSpeakerName: coStarSpeaker,
                                            fallbackSpokenLine: coStarLine,
                                            expectedSpeakerOrKey:
                                                liveDialogue.coStarVoiceKey,
                                            expectedText: coStarLine,
                                          ),
                                        );
                                      },
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(11),
                                        decoration: BoxDecoration(
                                          color: const Color(0x1A0CB6D4),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: _dialogueDirector
                                                    .isPrepCoStarPreviewPlaying
                                                ? const Color(0xFFFFD700)
                                                : const Color(0xFF0CB6D4)
                                                    .withValues(alpha: 0.78),
                                            width: _dialogueDirector
                                                    .isPrepCoStarPreviewPlaying
                                                ? 1.6
                                                : 1.2,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    '🎙️ $coStarSpeaker (TAP TO PREVIEW LINE)',
                                                    style: const TextStyle(
                                                      fontFamily: 'monospace',
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: Color(0xFF0CB6D4),
                                                    ),
                                                  ),
                                                ),
                                                Icon(
                                                  _dialogueDirector
                                                          .isPrepCoStarPreviewPlaying
                                                      ? Icons.stop_circle_rounded
                                                      : Icons
                                                          .play_circle_fill_rounded,
                                                  size: 20,
                                                  color: const Color(0xFF0CB6D4),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '"$coStarLine"',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                height: 1.4,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFF0CB6D4),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                const Text(
                                  '⭐ YOUR LINES (FULL [STAGE CUES] VISIBLE IN PREP)',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFFFD700),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _buildFormattedPrepScript(playerScript),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    _buildPrepToggleChip(
                                      label: _dialogueDirector
                                              .isDirectorBriefingPlaying
                                          ? '⏹️ STOP BRIEFING'
                                          : (hasPrepAudio
                                              ? '🎧 HEAR DIRECTOR BRIEFING'
                                              : '🎧 DIRECTOR BRIEFING'),
                                      active: _dialogueDirector
                                          .isDirectorBriefingPlaying,
                                      accent: const Color(0xFFE11342),
                                      onTap: () {
                                        HapticFeedback.mediumImpact();
                                        unawaited(
                                          _dialogueDirector.togglePrepBriefing(
                                            sceneId: scene?.id,
                                            fallbackSpeaker:
                                                'THE AUTEUR DIRECTOR',
                                            fallbackLine: liveDialogue.prepText
                                                    .isNotEmpty
                                                ? liveDialogue.prepText
                                                : (scene?.directorCue ?? ''),
                                            expectedText: liveDialogue.prepText
                                                    .isNotEmpty
                                                ? liveDialogue.prepText
                                                : null,
                                          ),
                                        );
                                      },
                                    ),
                                    _buildPrepToggleChip(
                                      label: _countdown321Enabled
                                          ? '⏱️ 3-2-1 Clapper: ON'
                                          : '⏱️ 3-2-1 Clapper: OFF',
                                      active: _countdown321Enabled,
                                      accent: const Color(0xFFFFD700),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() {
                                          _countdown321Enabled =
                                              !_countdown321Enabled;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 10),

                // CARD C: Primary Launch CTA + optional 0-Token Practice Run Shortcut
                if (_isPracticeRunActive)
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFD700),
                        foregroundColor: const Color(0xFF07090E),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () =>
                          unawaited(_stopLocalPracticeRun(rollImmediately: true)),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '🎬 READY TO ROLL FOR REAL',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                  )
                else ...[
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE11342),
                        foregroundColor: Colors.white,
                        elevation: 6,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(
                            color: Color(0xFFFFD700),
                            width: 2.2,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onPressed: _handleActorReadyToRoll,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '🎬 I\'M READY — START CAMERA & ROLL',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                            color: Color(0xFFFFD700),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_isSinglePlayerSession &&
                      setupCfg.practicePassShortcutEnabled) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFF5DEB3),
                          backgroundColor: const Color(0xFF101522),
                          side: BorderSide(
                            color: const Color(0xFF0CB6D4)
                                .withValues(alpha: 0.72),
                            width: 1.4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => unawaited(_startLocalPracticeRun()),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '🎙️ PRACTICE RUN (NO CAMERA · 0 TOKENS)',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrepStatusChip({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.75)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _buildAdaptivePaceTrimChip() {
    return ValueListenableBuilder<AdaptiveTeleprompterProfile>(
      valueListenable:
          AdaptiveTeleprompterProfileStore.instance.profileNotifier,
      builder: (context, profile, _) {
        final double mult = profile.paceTrimMultiplier;
        void nudge(double delta) {
          HapticFeedback.selectionClick();
          final double next = (mult + delta).clamp(0.75, 1.35).toDouble();
          _voiceAligner.setPaceTrimMultiplier(next);
          unawaited(
            AdaptiveTeleprompterProfileStore.instance
                .updatePaceTrimMultiplier(next),
          );
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF07090E),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: const Color(0xFF0CB6D4).withValues(alpha: 0.65),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => nudge(-0.05),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  child: Text(
                    '−',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _voiceAligner.setPaceTrimMultiplier(1.0);
                  unawaited(
                    AdaptiveTeleprompterProfileStore.instance
                        .updatePaceTrimMultiplier(1.0),
                  );
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Text(
                    '${mult.toStringAsFixed(2)}x',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => nudge(0.05),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  child: Text(
                    '+',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF5DEB3),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLocalPracticeRunCard(ScenePrompt? scene) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0B111E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF0CB6D4), width: 1.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.mic_rounded,
                size: 18,
                color: Color(0xFF0CB6D4),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'PRACTICE RUN · ADAPTIVE VOICE SYNC (0 TOKENS)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _buildAdaptivePaceTrimChip(),
              TextButton(
                onPressed: () =>
                    unawaited(_stopLocalPracticeRun(rollImmediately: false)),
                child: const Text(
                  'EXIT',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ZeroLagTeleprompter(
              aligner: _voiceAligner,
              isPreRolling: false,
              isPracticeRunMode: true,
              position: TeleprompterPosition.topLensAdjacent,
              guidanceLevel: _activeModeSetup.guidanceLevel,
              fontSize: _teleprompterFontSize + 1.0,
              backgroundOpacity: 0.72,
              liveMicDbfs: _stageManager.sampleLiveMicrophoneDb().db,
              noiseFloorDbfs: _voiceAligner.isRoomFloorAutoLocked
                  ? _voiceAligner.ambientRoomFloorDbfs
                  : (_loadedVoiceBaseline?.ambientNoiseDb ?? -52.0),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Speak your lines aloud to rehearse pacing & beats. Camera is OFF — zero AI tokens used.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFFF5DEB3).withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  /// Single Slim Top Turn Beacon (`FittedBox(fit: BoxFit.scaleDown)`):
  /// - Co-Star speaking: Cyan `🔊 LISTEN · [SPEAKER]` + waveform + `SKIP LINE`
  /// - Half-Duplex Echo Guard: Warm-gold `GET READY…` pulse
  /// - Player's turn: Gold `🎬 YOUR LINE · SET YOUR PACE` (Wrap-When-Done) OR
  ///   `🎬 YOUR LINE · 00:XX` (Fixed Timer, pulsing amber in final 5s)
  Widget _buildSingleSlimTurnBeacon(Color defaultAccent) {
    final bool isCoStar = _dialogueDirector.isCoStarSpeaking ||
        _dialogueDirector.isIntercomSpeaking;
    final bool isEchoGuard = !isCoStar && _dialogueDirector.isEchoGuardActive;
    final int ceiling = _activeTakeCeilingSeconds;
    final int remaining =
        (ceiling - _stageManager.performanceElapsedSeconds).clamp(0, ceiling).toInt();
    final bool isFinalFiveSecs = !_isWrapWhenDone &&
        _stagePhase == SoundstagePhase.rolling &&
        !isCoStar &&
        !isEchoGuard &&
        remaining <= 5;

    final Color accent = isCoStar
        ? const Color(0xFF0CB6D4)
        : isEchoGuard
            ? const Color(0xFFFFB347)
            : isFinalFiveSecs
                ? const Color(0xFFFFB347)
                : _isPreRolling
                    ? const Color(0xFF0CB6D4)
                    : const Color(0xFFFFD700);

    final String beaconLabel;
    if (_stagePhase == SoundstagePhase.scriptPrep) {
      beaconLabel = '📖 SCRIPT PREP';
    } else if (_stagePhase == SoundstagePhase.countdown) {
      beaconLabel = '🎬 CLAPPER · $_preRollSecondsLeft';
    } else if (_stagePhase == SoundstagePhase.wrapping) {
      beaconLabel = '🎬 HOLD EXPRESSION… CUT!';
    } else if (isCoStar) {
      beaconLabel =
          '🔊 LISTEN · ${_dialogueDirector.activeSpeakerName.toUpperCase()}';
    } else if (isEchoGuard) {
      beaconLabel = '✨ GET READY…';
    } else if (_isWrapWhenDone) {
      beaconLabel = '🎬 YOUR LINE · SET YOUR PACE';
    } else {
      final mm = (remaining ~/ 60).toString().padLeft(2, '0');
      final ss = (remaining % 60).toString().padLeft(2, '0');
      beaconLabel = '🎬 YOUR LINE · $mm:$ss';
    }

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xE607090E),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent.withValues(alpha: 0.88),
          width: isFinalFiveSecs || isCoStar ? 1.5 : 1.2,
        ),
        boxShadow: isFinalFiveSecs || isEchoGuard
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.35),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isCoStar
                  ? const Color(0xFF0CB6D4)
                  : isEchoGuard
                      ? const Color(0xFFFFB347)
                      : (_stagePhase == SoundstagePhase.rolling &&
                              _stageManager.performanceElapsedSeconds.isEven)
                          ? const Color(0xFFE11342)
                          : accent,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                beaconLabel,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: isFinalFiveSecs ? const Color(0xFFFFB347) : Colors.white,
                ),
              ),
            ),
          ),
          if (isCoStar) ...[
            const SizedBox(width: 6),
            const Icon(
              Icons.graphic_eq_rounded,
              size: 14,
              color: Color(0xFF0CB6D4),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                unawaited(_dialogueDirector.skipActiveLine());
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFFFD700)),
                ),
                child: const Text(
                  'SKIP LINE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Personal Calibrated Vocal Meter Dot scaled to the actor's v6.0 calibrated
  /// noise floor, whisper level, and peak projection (graceful guest defaults).
  Widget _buildPersonalCalibratedVocalDot() {
    final FusedVocalSuperTemplate? fused = _stageManager.fusedVocalTemplate;
    final double floorDb = fused?.noiseFloorDbfs.mean ??
        _loadedVoiceBaseline?.ambientFloorDb ??
        -52.0;
    final double peakDb = (floorDb + 28.0).clamp(-34.0, -8.0).toDouble();
    return ValueListenableBuilder<double>(
      valueListenable: _vuDancingOffsetNotifier,
      builder: (context, _, _) {
        final double normalized =
            ((_latestAudioDb - floorDb) / math.max(12.0, peakDb - floorDb))
                .clamp(0.0, 1.0)
                .toDouble();
        final Color dotColor = normalized >= 0.72
            ? const Color(0xFFFFD700)
            : normalized >= 0.25
                ? const Color(0xFF22C55E)
                : const Color(0xFF64748B);
        final double dotSize = 8.0 + (normalized * 7.0);
        return Tooltip(
          message: 'Calibrated Vocal Meter',
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xD907090E),
              shape: BoxShape.circle,
              border: Border.all(
                color: dotColor.withValues(alpha: 0.75),
                width: 1.2,
              ),
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
                boxShadow: normalized >= 0.25
                    ? [
                        BoxShadow(
                          color: dotColor.withValues(alpha: 0.65),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }

  /// Non-blocking Frame Guard: subtle amber border + 2-word pill ("Center face")
  /// ONLY if face leaves frame or lens goes dark in video mode (zero debug face mesh).
  Widget _buildNonBlockingFrameGuardOverlay() {
    final FacialTelemetryEngine engine = _stageManager.facialTelemetryEngine;
    if (!engine.isSupported) return const SizedBox.shrink();
    return ValueListenableBuilder<FacialFramingStatus>(
      valueListenable: engine.framingStatusNotifier,
      builder: (context, status, _) {
        return ValueListenableBuilder<double>(
          valueListenable: engine.frameLumaNotifier,
          builder: (context, luma, _) {
            final bool needsCentering =
                status != FacialFramingStatus.faceLocked;
            final bool tooDark = luma > 0.0 && luma < 0.16;
            if (!needsCentering && !tooDark) {
              return const SizedBox.shrink();
            }
            return IgnorePointer(
              ignoring: true,
              child: Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFFFFB347).withValues(alpha: 0.72),
                      width: 2.5,
                    ),
                  ),
                  alignment: Alignment.bottomLeft,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE607090E),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFFFFB347),
                        width: 1.2,
                      ),
                    ),
                    child: const Text(
                      'Center face',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFB347),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Bottom-right Wrap / Cut pill:
  /// In Wrap-When-Done mode, illuminates radiant 24K Gold `"I'M DONE — CUT!"`
  /// once >= 80% of script words are synced (or after 6s minimum), entering
  /// Beat 4 (`1.75s` Final Look Hold).
  Widget _buildBottomRightWrapCutPill() {
    final bool isBusyWrapping =
        _isWrappingTake || _stageManager.isFinishingTake;
    final bool readyToWrap = _isWrapWhenDone &&
        (_voiceAligner.scriptProgressFraction >= 0.80 ||
            _stageManager.playerActiveSpeakingSeconds >= 6);
    final int ceiling = _activeTakeCeilingSeconds;
    final int remaining =
        (ceiling - _stageManager.performanceElapsedSeconds).clamp(0, ceiling).toInt();

    return Positioned(
      right: 12,
      bottom: 12,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: isBusyWrapping ? null : _enterFinalLookHoldWrapping,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: readyToWrap
                    ? const <Color>[Color(0xFFFFD700), Color(0xFFD97706)]
                    : const <Color>[Color(0xE6E11D48), Color(0xE69F1239)],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: readyToWrap
                    ? const Color(0xFFFFF8DC)
                    : const Color(0xFFFFD700),
                width: readyToWrap ? 2.0 : 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: readyToWrap
                      ? const Color(0xFFFFD700).withValues(alpha: 0.45)
                      : Colors.black.withValues(alpha: 0.45),
                  blurRadius: readyToWrap ? 16 : 12,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isBusyWrapping)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.0,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        readyToWrap ? const Color(0xFF07090E) : Colors.white,
                      ),
                    ),
                  )
                else
                  Icon(
                    readyToWrap
                        ? Icons.movie_creation_rounded
                        : Icons.stop_rounded,
                    size: 16,
                    color: readyToWrap
                        ? const Color(0xFF07090E)
                        : const Color(0xFFFFD700),
                  ),
                const SizedBox(width: 6),
                Text(
                  isBusyWrapping
                      ? 'WRAPPING…'
                      : (_isWrapWhenDone
                          ? "I'M DONE — CUT!"
                          : 'CUT (${remaining}s)'),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                    color: readyToWrap
                        ? const Color(0xFF07090E)
                        : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Beat 4 (`wrapping`, `1.75s`): 24K Gold shutter ring overlay keeping camera
  /// rolling while capturing the actor's final held expression.
  Widget _buildFinalLookHoldOverlay() {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: true,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: const Color(0xFFFFD700).withValues(alpha: 0.85),
              width: 3.0,
            ),
          ),
          alignment: Alignment.bottomCenter,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xEB07090E),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFFFFD700),
                width: 1.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.32),
                  blurRadius: 18,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: ValueListenableBuilder<double>(
                    valueListenable: _wrappingHoldProgressNotifier,
                    builder: (context, progress, _) {
                      return CircularProgressIndicator(
                        value: progress.clamp(0.05, 1.0).toDouble(),
                        strokeWidth: 3.2,
                        backgroundColor: const Color(0xFF1E293B),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFFFD700),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                const Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'HOLD YOUR EXPRESSION… CUT!',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Beat 5 (`completed`): Clean take wrap with slim progress bar
  /// (`Saving clip → Sending to Judges`).
  Widget _buildCompletedTakeProgressOverlay() {
    return Positioned.fill(
      child: Container(
        color: const Color(0xE007090E),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF101522),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFFD700), width: 1.6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '🎬 CUT! TAKE WRAPPED',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: Color(0xFF1E293B),
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFD700)),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '$_completedProgressStage (Saving clip → Sending to Judges)',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF5DEB3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Phase 2 Feature 1: Cinema-viewfinder Pre-Take HUD indicators for live
  /// Face Lighting (`[● FACE LIT]`) and Single-Owner PCM Mic (`[● MIC LIVE]`).
  Widget _buildPreTakeMicAndLightingCheckBar() {
    final bool isVoiceOnly = GameSettingsModal.latestConfig.voiceOnlyRadioDrama;
    final FacialTelemetryEngine faceEngine = _stageManager.facialTelemetryEngine;
    final AudioProsodySampler prosody = _stageManager.audioProsodySampler;
    final bool micLive = _stageManager.isMicEnabled && prosody.isPreviewMicLive;
    final double liveDb = prosody.livePreviewDb;
    final List<double> fiveBars = prosody.previewFiveBarLevels;
    final Color micAccent =
        micLive ? const Color(0xFF22C55E) : const Color(0xFFF59E0B);

    return ValueListenableBuilder<FacialFramingStatus>(
      valueListenable: faceEngine.framingStatusNotifier,
      builder: (context, framingStatus, _) {
        return ValueListenableBuilder<double>(
          valueListenable: faceEngine.frameLumaNotifier,
          builder: (context, luma, _) {
            final bool facePresent =
                framingStatus == FacialFramingStatus.faceLocked;
            final bool faceLitOk =
                isVoiceOnly || (facePresent && luma >= 0.24);
            final Color faceAccent =
                faceLitOk ? const Color(0xFF22C55E) : const Color(0xFFF59E0B);
            final String faceStatusLabel = isVoiceOnly
                ? 'RADIO MODE'
                : (faceLitOk ? 'FACE LIT' : 'FACE LIT');
            final String faceTip = isVoiceOnly
                ? 'Audio only'
                : (faceLitOk ? 'Optimal key light' : 'Face a light');

            return Row(
              children: <Widget>[
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF07090E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.78),
                        width: 1.6,
                      ),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0xFF05070B),
                          offset: Offset(0, 3),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: faceAccent,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: faceAccent.withValues(alpha: 0.65),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '[● $faceStatusLabel]',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: faceAccent,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                faceTip,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 9.2,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFF5DEB3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF07090E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.78),
                        width: 1.6,
                      ),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0xFF05070B),
                          offset: Offset(0, 3),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: micAccent,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: micAccent.withValues(alpha: 0.65),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  _voiceAligner.isRoomFloorAutoLocked
                                      ? 'MIC LIVE · FLOOR ${_voiceAligner.currentSessionFloorDb.toStringAsFixed(0)}dB · GATE ${_voiceAligner.activeSpeechThresholdDb.toStringAsFixed(0)}dB'
                                      : (_isRoomNoiseSniffRunning
                                          ? 'MIC LIVE · SNIFFING ROOM…'
                                          : '[● MIC LIVE] ${liveDb.toStringAsFixed(0)}dB'),
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: micAccent,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 1),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  micLive
                                      ? 'Studio Mic · Adaptive Sync'
                                      : 'Unmute / check mic',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 9.2,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFF5DEB3),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: List<Widget>.generate(5, (int idx) {
                            final double level = idx < fiveBars.length
                                ? fiveBars[idx].clamp(0.16, 1.0).toDouble()
                                : 0.16;
                            return Container(
                              width: 3.2,
                              height: 18.0 * level,
                              margin: const EdgeInsets.only(left: 2),
                              decoration: BoxDecoration(
                                color: micAccent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFormattedPrepScript(String script) {
    final regex = RegExp(r'\[[^\]]+\]|[^\[]+');
    final String tipLower = (widget.previousCoachingTip ?? '').toLowerCase();
    final List<String> tipKeywords = tipLower
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length >= 4)
        .toList(growable: false);
    final spans = <TextSpan>[];
    for (final m in regex.allMatches(script)) {
      final part = m.group(0) ?? '';
      final isCue = part.startsWith('[') && part.endsWith(']');
      final String partLower = part.toLowerCase();
      final bool isCoachedCue = isCue &&
          tipKeywords.isNotEmpty &&
          tipKeywords.any((kw) => partLower.contains(kw));
      spans.add(
        TextSpan(
          text: part,
          style: TextStyle(
            fontSize: 15,
            height: 1.48,
            fontWeight: isCoachedCue
                ? FontWeight.w900
                : (isCue ? FontWeight.w600 : FontWeight.w800),
            fontStyle: isCue ? FontStyle.italic : FontStyle.normal,
            color: isCoachedCue
                ? const Color(0xFFFFD700)
                : (isCue
                    ? const Color(0xFF0CB6D4)
                    : const Color(0xFFF5DEB3)),
            backgroundColor: isCoachedCue
                ? const Color(0xFFFFD700).withValues(alpha: 0.18)
                : null,
          ),
        ),
      );
    }
    return RichText(
      text: TextSpan(
        children: spans.isEmpty
            ? <TextSpan>[
                TextSpan(
                  text: script,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.48,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ]
            : spans,
      ),
    );
  }

  Widget _buildPrepToggleChip({
    required String label,
    required bool active,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.22)
                : const Color(0xFF0A0E17),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? accent : const Color(0xFF334155),
              width: 1.4,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                color: active ? Colors.white : const Color(0xFF94A3B8),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Beat 2 (`countdown`): Crisp 3-2-1 Clapperboard Slate + pulsing 24K Gold
  /// `👁 EYES HERE` indicator dot directly beneath top-center camera lens.
  Widget _buildPreRollClapperboardOverlay(ScenePrompt? scene) {
    final double maxPreRollBoxHeight =
        (MediaQuery.sizeOf(context).height * 0.30)
            .clamp(118.0, 250.0)
            .toDouble();

    return Positioned.fill(
      child: Stack(
        children: [
          // Top-center pulsing 24K Gold `👁 EYES HERE` indicator dot right below front lens
          Positioned(
            top: 48,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: true,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xEB07090E),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFFFFD700),
                      width: 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.45),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.visibility_rounded,
                        size: 13,
                        color: Color(0xFFFFD700),
                      ),
                      SizedBox(width: 6),
                      Text(
                        '👁 EYES HERE',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                          color: Color(0xFFFFD700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Unobstructed bottom 3-2-1 Clapperboard Slate (keeps 70%+ viewfinder clear)
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxPreRollBoxHeight),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFE11342),
                      width: 2.0,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 56,
                              maxWidth: 94,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0x33E11342),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFFFD700),
                                  width: 1.8,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _preRollSecondsLeft <= 1
                                      ? 'ACTION!'
                                      : '$_preRollSecondsLeft',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFFFD700),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'CLAPPERBOARD 3-2-1 · LOCK YOUR EYELINE',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFFFD700),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  scene != null
                                      ? '"${scene.title}" · ${scene.characterName}'
                                      : 'Rolling camera...',
                                  maxLines: 2,
                                  softWrap: true,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFFFD700),
                            backgroundColor:
                                Colors.black.withValues(alpha: 0.45),
                            side: const BorderSide(
                              color: Color(0xFFFFD700),
                              width: 1.6,
                            ),
                          ),
                          onPressed: _beginRollingTake,
                          icon: const Icon(Icons.fast_forward_rounded, size: 17),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'SNAP CLAPPERBOARD NOW',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryVideoSurface() {
    // 0. Remote Spectator Mode: display remote active performer's LiveKit video or Audience Monitor
    if (!_isLocalDevicePerformer) {
      RemoteVideoTrack? remotePerformerTrack;
      for (final remote in _stageManager.remoteParticipants) {
        for (final pub in remote.videoTrackPublications) {
          if (pub.track is RemoteVideoTrack) {
            remotePerformerTrack = pub.track as RemoteVideoTrack;
            break;
          }
        }
        if (remotePerformerTrack != null) break;
      }

      if (remotePerformerTrack != null) {
        return Stack(
          fit: StackFit.expand,
          children: [
            VideoTrackRenderer(
              remotePerformerTrack,
              fit: VideoViewFit.cover,
            ),
            Positioned(
              top: 48,
              left: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xCC05070D),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF0CB6D4)),
                ),
                child: Text(
                  'LIVE BROADCAST · ${_currentPerformerDisplayName.toUpperCase()}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
              ),
            ),
          ],
        );
      }

      final performerArchetype = resolveAvatarArchetype(
        _activeCastPlayer?.avatarArchetypeId ?? 'the_method_actor',
      );
      return Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            colors: [Color(0xFF1A0E24), Color(0xFF07090E)],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BoondocksCharacterRig(
                  archetype: performerArchetype,
                  size: 112,
                  isSelected: true,
                  externalPhase: _stageManager.performanceElapsedSeconds * 0.4,
                ),
                const SizedBox(height: 12),
                Text(
                  'WATCHING LIVE TAKE · ${_currentPerformerDisplayName.toUpperCase()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Swipe right to 🍿 AUDIENCE to send live Roses, Ovations, or Curveballs!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 1. LiveKit WebRTC Track if connected to SFU
    if (_stageManager.localVideoTrack != null &&
        _stageManager.isCameraEnabled) {
      return VideoTrackRenderer(
        _stageManager.localVideoTrack!,
        fit: VideoViewFit.cover,
      );
    }

    // 2. Direct Upright Hardware Camera Preview (aspect-normalized for portrait/landscape)
    final hwCam = _stageManager.hwCameraController;
    if (hwCam != null &&
        hwCam.value.isInitialized &&
        _stageManager.isCameraEnabled) {
      final rawAspect = hwCam.value.aspectRatio;
      final bool isPortrait =
          MediaQuery.of(context).orientation == Orientation.portrait;
      final double previewAspect = (rawAspect.isFinite && rawAspect > 0)
          ? (isPortrait && rawAspect > 1.0 ? (1.0 / rawAspect) : rawAspect)
          : (9.0 / 16.0);
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: 1000.0 * previewAspect,
            height: 1000.0,
            child: hw_cam.CameraPreview(hwCam),
          ),
        ),
      );
    }

    // Centered frosted status pill positioned cleanly ABOVE the lower-third teleprompter
    final bool isWrappingTake = _stageManager.isFinishingTake ||
        _isNavigatingToVerdict ||
        _stagePhase == SoundstagePhase.completed;
    return Align(
      alignment: const Alignment(0.0, -0.28),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xE607090E),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isWrappingTake
                  ? const Color(0xAAFFD700)
                  : const Color(0x88E11D48),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isWrappingTake) ...[
                const SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.8,
                    color: Color(0xFFFFD700),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Wrapping Take · Sending to AI Director...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ] else ...[
                const Icon(
                  Icons.videocam_outlined,
                  size: 38,
                  color: Color(0xFFE11D48),
                ),
                const SizedBox(height: 8),
                Text(
                  _stageManager.isConnecting
                      ? 'Initializing Studio Camera & SFU Stage...'
                      : (_stageManager.errorMessage ?? 'Studio Camera Paused'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                if (!_stageManager.isConnecting) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: const Color(0xFF07090E),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      unawaited(_stageManager.resumeCameraPreviewAfterBackground());
                    },
                    icon: const Icon(Icons.videocam_rounded, size: 16),
                    label: const Text(
                      'RESUME CAMERA',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDuetSplitScreenSurface() {
    final isAnsweringOpenCoStar = widget.openCoStarChallengeTakeId != null;
    final StoryEpisode? storyEp = widget.storyEpisodeId != null
        ? StoryCatalog.byId(widget.storyEpisodeId!)
        : null;
    final remotes = _stageManager.remoteParticipants;
    RemoteVideoTrack? coStarVideoTrack;
    String coStarAvatarId = 'the_diva';
    String coStarName = isAnsweringOpenCoStar
        ? '${widget.openCoStarLeadAHandle ?? '@COSTAR'} (PRE-RECORDED LEAD A)'
        : 'CO-STAR · THE DIVA (AI RIG)';
    if (remotes.isNotEmpty) {
      coStarName = remotes.first.name.isNotEmpty
          ? remotes.first.name.toUpperCase()
          : 'REMOTE CO-STAR';
      for (final pub in remotes.first.videoTrackPublications) {
        if (pub.track is RemoteVideoTrack) {
          coStarVideoTrack = pub.track as RemoteVideoTrack;
          break;
        }
      }
    } else if (!isAnsweringOpenCoStar && storyEp != null) {
      coStarAvatarId =
          (storyEp.bossCoStarId != null && storyEp.bossCoStarId!.trim().isNotEmpty)
              ? storyEp.bossCoStarId!.trim()
              : storyEp.leadCharacterId;
      final bossArchetype = resolveAvatarArchetype(coStarAvatarId);
      coStarName =
          'BOSS RIVAL · ${(storyEp.bossCoStarName ?? bossArchetype.name).toUpperCase()}';
    }
    final coStarArchetype = resolveAvatarArchetype(coStarAvatarId);
    final animPhase =
        (_stageManager.performanceElapsedSeconds * 0.45) + (_vuDancingOffset * 0.05);

    final Widget leadAPanel = Expanded(
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFF5DEB3), width: 2.0),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (isAnsweringOpenCoStar)
              Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    colors: [Color(0xFF28190B), Color(0xFF0B0E17)],
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BoondocksCharacterRig(
                        archetype: resolveAvatarArchetype('the_method_actor'),
                        size: 108,
                        isSelected: true,
                        externalPhase: animPhase,
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            coStarName,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              _buildPrimaryVideoSurface(),
            Positioned(
              top: 46,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xD9050508),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: const Color(0xFFF5DEB3)),
                ),
                child: Text(
                  isAnsweringOpenCoStar
                      ? 'LEAD A · ${widget.openCoStarLeadAHandle ?? 'CHALLENGER'}'
                      : 'LEAD A · GOLD',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final Widget leadBPanel = Expanded(
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF0CB6D4), width: 2.0),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (isAnsweringOpenCoStar)
              _buildPrimaryVideoSurface()
            else if (coStarVideoTrack != null)
              VideoTrackRenderer(
                coStarVideoTrack,
                fit: VideoViewFit.cover,
              )
            else
              Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      Color(0xFF132338),
                      Color(0xFF0B0E17),
                    ],
                  ),
                ),
                child: GestureDetector(
                  onTap: _triggerCoStarLeadBDelivery,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BoondocksCharacterRig(
                          archetype: coStarArchetype,
                          size: 108,
                          isSelected: true,
                          externalPhase: _coStarSpeakingNow
                              ? animPhase * 2.4
                              : animPhase,
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              coStarName,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0CB6D4),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _coStarSpeakingNow
                                ? const Color(0x330CB6D4)
                                : const Color(0x8805070B),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _coStarSpeakingNow
                                  ? const Color(0xFFFFD700)
                                  : const Color(0xFF0CB6D4),
                            ),
                          ),
                          child: Text(
                            _coStarSpeakingNow
                                ? '🔊 AI CO-STAR DELIVERING LEAD B LINE...'
                                : '🔊 TAP OR HIT 12s FOR AI CO-STAR VOICE CUE',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 7.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 10,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xD9050508),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: const Color(0xFF0CB6D4)),
                ),
                child: Text(
                  isAnsweringOpenCoStar
                      ? 'LEAD B · YOU (CO-STAR AUDITION)'
                      : 'LEAD B · CYAN',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, constraints) {
            final bool isWideSplit = constraints.maxWidth >= 640;
            if (isWideSplit) {
              return Row(
                children: <Widget>[
                  leadAPanel,
                  leadBPanel,
                ],
              );
            }
            return Column(
              children: <Widget>[
                leadAPanel,
                leadBPanel,
              ],
            );
          },
        ),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Center(
            child: DuetTurnBeacon(
              isLeadBActive: _coStarSpeakingNow || isAnsweringOpenCoStar,
              leadALabel: isAnsweringOpenCoStar
                  ? 'LEAD A (${widget.openCoStarLeadAHandle ?? 'CHALLENGER'})'
                  : 'PLAYER $_currentAckPlayerNumber (LEAD A)',
              leadBLabel: isAnsweringOpenCoStar
                  ? 'PLAYER $_currentAckPlayerNumber (LEAD B)'
                  : (remotes.isNotEmpty
                      ? 'PLAYER 2 ($coStarName)'
                      : 'AI CO-STAR (LEAD B)'),
              isRolling: _stageManager.isRecordingTake,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVocalProjectionVuMeter() {
    return ValueListenableBuilder<double>(
      valueListenable: _vuDancingOffsetNotifier,
      builder: (context, _, _) {
        final double normalized =
            ((_latestAudioDb + 60.0) / 50.0).clamp(0.08, 1.0).toDouble();
        return Container(
          width: 16,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
          decoration: BoxDecoration(
            color: const Color(0xB3050508),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x44FFFFFF)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Text(
                'dB',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 7,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Safeguard against zero or unmeasured layout height
                    final rawMax = constraints.maxHeight.isFinite
                        ? constraints.maxHeight
                        : 80.0;
                    final safeMax = math.max(4.0, rawMax);
                    final double fillH =
                        (safeMax * normalized).clamp(4.0, safeMax).toDouble();
                    return Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: 8,
                        height: fillH,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: const LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Color(0xFF10B981),
                              Color(0xFFF59E0B),
                              Color(0xFFE11D48),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCornerIconButton({
    required IconData icon,
    required String tooltip,
    required bool active,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? accentColor.withValues(alpha: 0.25)
                      : const Color(0xB807090E),
                  border: Border.all(
                    color: active
                        ? accentColor
                        : accentColor.withValues(alpha: 0.6),
                    width: active ? 1.6 : 1.1,
                  ),
                ),
                child: Icon(icon, size: 18, color: accentColor),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingStageControlsPopover(ScenePrompt? scene) {
    Widget chip({
      required IconData icon,
      required String label,
      bool active = false,
      required VoidCallback onTap,
    }) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? const Color(0x33FFD700)
                : const Color(0xCC0E1320),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active
                  ? const Color(0xFFFFD700)
                  : const Color(0xFF334155),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? const Color(0xFFFFD700) : Colors.white70,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: active ? const Color(0xFFFFD700) : Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.topRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xE607090E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFFFD700).withValues(alpha: 0.65),
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                chip(
                  icon: _stageManager.isCameraEnabled
                      ? Icons.videocam_rounded
                      : Icons.videocam_off_rounded,
                  label: _stageManager.isCameraEnabled ? 'CAM ON' : 'CAM OFF',
                  active: _stageManager.isCameraEnabled,
                  onTap: () {
                    _stageManager.toggleCamera();
                    setState(() => _showStageControlsSheet = false);
                  },
                ),
                chip(
                  icon: _stageManager.isMicEnabled
                      ? Icons.mic_rounded
                      : Icons.mic_off_rounded,
                  label: _stageManager.isMicEnabled ? 'MIC ON' : 'MIC OFF',
                  active: _stageManager.isMicEnabled,
                  onTap: () {
                    _stageManager.toggleMicrophone();
                    setState(() => _showStageControlsSheet = false);
                  },
                ),
                chip(
                  icon: Icons.cameraswitch_rounded,
                  label: 'FLIP',
                  onTap: () {
                    _stageManager.switchCameraLens();
                    setState(() => _showStageControlsSheet = false);
                  },
                ),
                chip(
                  icon: Icons.wb_sunny_rounded,
                  label: 'LIGHT',
                  active: _stageManager.isStudioLightActive,
                  onTap: () {
                    unawaited(_stageManager.toggleStudioLight());
                    setState(() => _showStageControlsSheet = false);
                  },
                ),
                chip(
                  icon: Icons.vertical_align_center_rounded,
                  label: _teleprompterPosition ==
                          TeleprompterPosition.topLensAdjacent
                      ? 'SCRIPT: TOP'
                      : 'SCRIPT: LOWER',
                  active: true,
                  onTap: () {
                    setState(() {
                      _teleprompterPosition = _teleprompterPosition ==
                              TeleprompterPosition.topLensAdjacent
                          ? TeleprompterPosition.lowerThird
                          : TeleprompterPosition.topLensAdjacent;
                      _showStageControlsSheet = false;
                    });
                  },
                ),
                chip(
                  icon: Icons.text_increase_rounded,
                  label: 'SIZE ${_teleprompterFontSize.round()}',
                  onTap: () {
                    setState(() {
                      _teleprompterFontSize =
                          _teleprompterFontSize >= 19.0
                              ? 13.0
                              : _teleprompterFontSize + 2.0;
                    });
                  },
                ),
                chip(
                  icon: Icons.opacity_rounded,
                  label: 'ALPHA ${(_teleprompterOpacity * 100).round()}%',
                  onTap: () {
                    setState(() {
                      _teleprompterOpacity =
                          _teleprompterOpacity >= 0.72
                              ? 0.40
                              : (_teleprompterOpacity + 0.14)
                                  .clamp(0.40, 0.74)
                                  .toDouble();
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingAudienceFxPopover(GameSettingsConfig cfg) {
    return Align(
      alignment: Alignment.topRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xE607090E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFF0CB6D4).withValues(alpha: 0.7),
            width: 1.2,
          ),
        ),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (cfg.stoneFacedNoLaughHazard)
              ActionChip(
                backgroundColor: _characterBrokenTriggered
                    ? const Color(0xFFE11D48)
                    : const Color(0xFF111827),
                label: Text(
                  _characterBrokenTriggered
                      ? 'BROKEN (-15)'
                      : '🗿 LAUGH BREAK',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                onPressed: () {
                  _applyStageHypeReaction(
                    kind: 'break_character',
                    senderName: widget.localDisplayName,
                  );
                  setState(() => _showAudienceFxPopover = false);
                },
              ),
            ActionChip(
              backgroundColor: const Color(0xFF111827),
              label: Text(
                _improvTwistTriggered ? '⚡ TWIST LIVE' : '⚡ TRIGGER TWIST',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
              onPressed: _improvTwistTriggered
                  ? null
                  : () {
                      _triggerImprovTwist();
                      setState(() => _showAudienceFxPopover = false);
                    },
            ),
            Chip(
              backgroundColor: const Color(0xFF0E1320),
              label: Text(
                '👏 $_standingOvationCount · 🍅 $_tomatoSplatCount',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF5DEB3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Phase 3: Zero-Lag Hybrid Voice-Synced Teleprompter (2–3 slim lines leaving 85%+ of face unobstructed).
  Widget _buildTeleprompterOverlay(ScenePrompt scene) {
    final bool isCoStarAudioActive =
        _dialogueDirector.isCoStarSpeaking || _dialogueDirector.isIntercomSpeaking;
    final bool isYourTurnBanner =
        !isCoStarAudioActive && _dialogueDirector.isYourTurnCueVisible;
    final double effectiveFont = _teleprompterFontSize;
    final double calibratedFloor =
        _loadedVoiceBaseline?.ambientNoiseDb ?? -52.0;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_showStageControlsSheet || _showAudienceFxPopover) {
          setState(() {
            _showStageControlsSheet = false;
            _showAudienceFxPopover = false;
          });
          return;
        }
        if (_stagePhase == SoundstagePhase.rolling) {
          HapticFeedback.selectionClick();
          _voiceAligner.advanceWordManually();
        }
      },
      child: ZeroLagTeleprompter(
        key: const ValueKey<String>('zero_lag_teleprompter_overlay'),
        aligner: _voiceAligner,
        isPreRolling: _isPreRolling || _stagePhase != SoundstagePhase.rolling,
        isCoStarSpeaking: isCoStarAudioActive,
        coStarName: _dialogueDirector.activeSpeakerName,
        coStarLine: _dialogueDirector.activeSpokenLine,
        onSkipCoStarLine: () => unawaited(_dialogueDirector.skipActiveLine()),
        showYourTurnCue: isYourTurnBanner,
        position: _teleprompterPosition,
        guidanceLevel: _activeModeSetup.guidanceLevel,
        showGlanceableBeatIcons:
            _activeModeSetup.guidanceLevel != StageGuidanceLevel.pro,
        showPauseCoaching:
            _activeModeSetup.guidanceLevel != StageGuidanceLevel.pro,
        fontSize: effectiveFont,
        backgroundOpacity: _teleprompterOpacity,
        liveMicDbfs: _latestAudioDb,
        noiseFloorDbfs: calibratedFloor,
        duetLeadBText: _duetModeEnabled ? scene.duetLeadB.trim() : '',
      ),
    );
  }

  /// Toggleable "🎭 Spectator / Co-Star Hype Deck" soundboard bar synced via
  /// the Supabase Realtime room channel (`🌹 Rose`, `🍅 Tomato`, `👏 Ovation`, `⚡ Curveball`).
  Widget _buildSpectatorStrip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF0D111C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _showSpectatorHypeDeck = !_showSpectatorHypeDeck;
                  });
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      '🎭 SPECTATOR / CO-STAR HYPE DECK',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showSpectatorHypeDeck
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: const Color(0xFFF5DEB3),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '🌹 $_goldenRoseCount · 👏 $_standingOvationCount',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
            ],
          ),
          if (_showSpectatorHypeDeck) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                _buildHypeTriggerButton(
                  label: '🌹 Rose (+1)',
                  accent: const Color(0xFFFFD700),
                  onTap: () => _applyStageHypeReaction(
                    kind: 'rose',
                    senderName: widget.localDisplayName,
                  ),
                ),
                const SizedBox(width: 6),
                _buildHypeTriggerButton(
                  label: '🍅 Tomato',
                  accent: const Color(0xFFE11D48),
                  onTap: () => _applyStageHypeReaction(
                    kind: 'tomato',
                    senderName: widget.localDisplayName,
                  ),
                ),
                const SizedBox(width: 6),
                _buildHypeTriggerButton(
                  label: '👏 Ovation',
                  accent: const Color(0xFF10B981),
                  onTap: () => _applyStageHypeReaction(
                    kind: 'ovation',
                    senderName: widget.localDisplayName,
                  ),
                ),
                const SizedBox(width: 6),
                _buildHypeTriggerButton(
                  label: '⚡ Curveball',
                  accent: const Color(0xFF0CB6D4),
                  onTap: () => _applyStageHypeReaction(
                    kind: 'curveball',
                    senderName: widget.localDisplayName,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            CastTwistVoteTray(
              voteCounts: _directorsTwistVoteCounts,
              localVotedTwistId: _localVotedTwistId,
              lockedTwistId: _activeDirectorsTwist?.id,
              isCouchMode: widget.lobbySession.totalLocalPlayers > 1 &&
                  widget.turnSyncController == null,
              onVoteCard: (DirectorsTwistCard card) =>
                  _applyDirectorsTwistVote(card, broadcastToRoom: true),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHypeTriggerButton({
    required String label,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: accent.withValues(alpha: 0.85)),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStageControlBar(bool isPerformer) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: () => _stageManager.toggleCamera(),
          icon: Icon(
            _stageManager.isCameraEnabled ? Icons.videocam : Icons.videocam_off,
            size: 17,
          ),
          label: Text(_stageManager.isCameraEnabled ? 'Cam On' : 'Cam Off'),
        ),
        OutlinedButton.icon(
          onPressed: () => _stageManager.toggleMicrophone(),
          icon: Icon(
            _stageManager.isMicEnabled ? Icons.mic : Icons.mic_off,
            size: 17,
          ),
          label: Text(_stageManager.isMicEnabled ? 'Mic On' : 'Mic Off'),
        ),
        OutlinedButton.icon(
          onPressed: () => _stageManager.switchCameraLens(),
          icon: const Icon(Icons.cameraswitch, size: 17),
          label: const Text('Flip Lens'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            HapticFeedback.selectionClick();
            unawaited(_stageManager.toggleStudioLight());
          },
          icon: Icon(
            _stageManager.cameraPosition == CameraPosition.front
                ? (_stageManager.isFrontRingLightEnabled
                    ? Icons.wb_sunny_rounded
                    : Icons.wb_sunny_outlined)
                : (_stageManager.isRearTorchEnabled
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_off_rounded),
            size: 17,
            color: _stageManager.isStudioLightActive
                ? const Color(0xFFFFD700)
                : null,
          ),
          label: Text(
            _stageManager.cameraPosition == CameraPosition.front
                ? (_stageManager.isFrontRingLightEnabled
                    ? 'Ring Light On'
                    : 'Ring Light')
                : (_stageManager.isRearTorchEnabled ? 'Torch On' : 'Torch'),
          ),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
            foregroundColor: Colors.white,
          ),
          onPressed: (_stagePhase == SoundstagePhase.rolling &&
                  _stageManager.isRecordingTake &&
                  !_stageManager.isFinishingTake &&
                  !_isNavigatingToVerdict)
              ? _enterFinalLookHoldWrapping
              : null,
          icon: const Icon(Icons.movie_filter_rounded, size: 17),
          label: Text(
            _stageManager.isFinishingTake
                ? 'Finalizing Take...'
                : (_stagePhase == SoundstagePhase.rolling &&
                        _stageManager.isRecordingTake
                    ? "I'm Done — Cut!"
                    : 'Roll Camera First'),
          ),
        ),
      ],
    );
  }
}

class _CinemaViewfinderPainter extends CustomPainter {
  final bool isRecording;
  final bool improvActive;
  final Color archetypeAccent;

  const _CinemaViewfinderPainter({
    required this.isRecording,
    required this.improvActive,
    this.archetypeAccent = const Color(0xFF06B6D4),
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // 2.39:1 Anamorphic Letterbox subtle top/bottom matte guides
    final barHeight = math.min(24.0, size.height * 0.06);
    final mattePaint = Paint()..color = const Color(0x66050508);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, barHeight), mattePaint);
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - barHeight, size.width, barHeight),
      mattePaint,
    );

    // Rule-of-Thirds subtle golden grid lines
    final gridPaint = Paint()
      ..color = const Color(0x24FFD700)
      ..strokeWidth = 0.8;
    final thirdW = size.width / 3.0;
    final thirdH = size.height / 3.0;
    canvas.drawLine(Offset(thirdW, barHeight), Offset(thirdW, size.height - barHeight), gridPaint);
    canvas.drawLine(Offset(thirdW * 2, barHeight), Offset(thirdW * 2, size.height - barHeight), gridPaint);
    canvas.drawLine(Offset(0, thirdH), Offset(size.width, thirdH), gridPaint);
    canvas.drawLine(Offset(0, thirdH * 2), Offset(size.width, thirdH * 2), gridPaint);

    // Center Golden Crosshair
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;
    final crossPaint = Paint()
      ..color = improvActive
          ? const Color(0xAAFFD700)
          : const Color(0x66FFD700)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(cx - 12, cy), Offset(cx + 12, cy), crossPaint);
    canvas.drawLine(Offset(cx, cy - 12), Offset(cx, cy + 12), crossPaint);

    // 2.5D Cell-Shaded Manga Speed-Lines along the outer edges during active take
    if (isRecording) {
      final speedPaint = Paint()
        ..color = improvActive
            ? const Color(0x55FFD700)
            : archetypeAccent.withValues(alpha: 0.28)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      final maxRadius = math.sqrt(cx * cx + cy * cy);
      final innerRadius = maxRadius * 0.78;
      for (int i = 0; i < 36; i++) {
        final angle = (i / 36.0) * math.pi * 2.0;
        final r0 = innerRadius + ((i % 3) * 14.0);
        final p0 = Offset(cx + math.cos(angle) * r0, cy + math.sin(angle) * r0);
        final p1 = Offset(
          cx + math.cos(angle) * (maxRadius + 16),
          cy + math.sin(angle) * (maxRadius + 16),
        );
        canvas.drawLine(p0, p1, speedPaint);
      }
    }

    // Thick 2.5D Cell-Shaded Comic Frame Corner Brackets (Archetype-themed)
    final bracketPaint = Paint()
      ..color = improvActive
          ? const Color(0xFFFFD700)
          : (isRecording ? archetypeAccent : const Color(0xFF06B6D4))
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke;
    const cornerLen = 22.0;
    const inset = 8.0;
    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + cornerLen)
        ..lineTo(inset, inset)
        ..lineTo(inset + cornerLen, inset),
      bracketPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - cornerLen, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + cornerLen),
      bracketPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, size.height - inset - cornerLen)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + cornerLen, size.height - inset),
      bracketPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - cornerLen, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - cornerLen),
      bracketPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CinemaViewfinderPainter oldDelegate) {
    return oldDelegate.isRecording != isRecording ||
        oldDelegate.improvActive != improvActive ||
        oldDelegate.archetypeAccent != archetypeAccent;
  }
}

/// 24K Gold (`#FFD700`) Hollywood Studio Aperture Reticle painted on tap-to-focus.
class _StudioApertureReticlePainter extends CustomPainter {
  const _StudioApertureReticlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final radius = math.min(size.width, size.height) * 0.44;
    final goldPaint = Paint()
      ..color = const Color(0xFFFFD700)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, radius, goldPaint);

    // 4 crisp studio lens tick marks
    const tick = 6.0;
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx - radius + tick, center.dy),
      goldPaint,
    );
    canvas.drawLine(
      Offset(center.dx + radius - tick, center.dy),
      Offset(center.dx + radius, center.dy),
      goldPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy - radius + tick),
      goldPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy + radius - tick),
      Offset(center.dx, center.dy + radius),
      goldPaint,
    );

    final dotPaint = Paint()
      ..color = const Color(0xCCFFD700)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 2.2, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _StudioApertureReticlePainter oldDelegate) =>
      false;
}

/// Keeps Stage, Booth, and Audience tabs alive inside the panoramic [PageView]
/// so swiping between tabs never disposes or pauses the live [CameraController].
class _KeepAliveStageTab extends StatefulWidget {
  final Widget child;

  const _KeepAliveStageTab({required this.child});

  @override
  State<_KeepAliveStageTab> createState() => _KeepAliveStageTabState();
}

class _KeepAliveStageTabState extends State<_KeepAliveStageTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}


