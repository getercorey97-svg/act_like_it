import 'dart:async';
import 'dart:math' as math;
import 'package:camera/camera.dart' as hw_cam;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../biometrics/biometric_calibration_studio_sheet.dart';
import '../platform/cross_platform_runtime.dart';
import '../qa/qa_overlay.dart';
import '../ui/soundstage_audio_controller.dart';
import 'facial_telemetry.dart';
import 'neutral_face_baseline.dart';

/// Full-featured Dressing Room 5-Second Neutral Face Baseline Calibration Sheet.
///
/// Accessible from BOTH `ActorProfileScreen` (Dressing Room Profile) and
/// `OnboardingQuestionnaireScreen` (Dressing Room Onboarding).
///
/// - On Android/iOS: Opens front camera inside a circular cinema mirror with an
///   animated 24K gold progress ring filling 0% -> 100% over 5.0 seconds of
///   continuous face-locked neutral frames (auto-pausing whenever face leaves frame).
/// - On Flutter Web (`kIsWeb`): Renders a clean "WEB STUDIO BASELINE READY" card
///   with 1-tap standard baseline activation so Vercel builds never break.
class NeutralFaceCalibrationSheet extends StatefulWidget {
  final String profileKey;
  final NeutralFaceBaseline? existingBaseline;

  const NeutralFaceCalibrationSheet({
    super.key,
    required this.profileKey,
    this.existingBaseline,
  });

  static Future<NeutralFaceBaseline?> show(
    BuildContext context, {
    required String profileKey,
    NeutralFaceBaseline? existingBaseline,
  }) {
    return showModalBottomSheet<NeutralFaceBaseline>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xCC04060A),
      builder: (_) => NeutralFaceCalibrationSheet(
        profileKey: profileKey,
        existingBaseline: existingBaseline,
      ),
    );
  }

  @override
  State<NeutralFaceCalibrationSheet> createState() =>
      _NeutralFaceCalibrationSheetState();
}

class _NeutralFaceCalibrationSheetState
    extends State<NeutralFaceCalibrationSheet> with WidgetsBindingObserver {
  static const int _kRequiredLockedMs = 5000;

  final FacialTelemetryEngine _telemetryEngine = FacialTelemetryEngine();
  hw_cam.CameraController? _cameraController;
  hw_cam.CameraDescription? _frontCamera;

  Timer? _tickTimer;
  int _accumulatedLockedMs = 0;
  int _scanElapsedMs = 0;

  bool _isInitializingCamera = false;
  bool _isScanning = false;
  bool _isComplete = false;
  bool _permissionPermanentlyDenied = false;
  String? _errorMessage;
  NeutralFaceBaseline? _completedBaseline;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    QaBugReporterOverlay.setAutoDockedForFocusMode(true);
    unawaited(_enableCalibrationWakelock());
    unawaited(
      SoundstageAudioController.instance.stopAllMusicAndSfx(
        markSilentLiveStage: true,
      ),
    );
    unawaited(_initializeFrontMirror());
  }

  Future<void> _enableCalibrationWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ignore brief AppLifecycleState.inactive blips (notifications/gestures) so
    // the calibration mirror does not tear down mid-scan.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      try {
        unawaited(WakelockPlus.disable());
      } catch (_) {}
      unawaited(_teardownCamera());
    } else if (state == AppLifecycleState.resumed && !_isComplete) {
      unawaited(_enableCalibrationWakelock());
      if (_cameraController == null && !_isInitializingCamera) {
        unawaited(_initializeFrontMirror());
      }
    }
  }

  Future<void> _initializeFrontMirror() async {
    if (_isInitializingCamera) return;
    setState(() {
      _isInitializingCamera = true;
      _errorMessage = null;
    });

    try {
      if (!kIsWeb) {
        PermissionStatus camStatus = await Permission.camera.status;
        if (!camStatus.isGranted) {
          camStatus = await Permission.camera.request();
        }
        if (!camStatus.isGranted) {
          if (!mounted) return;
          setState(() {
            _isInitializingCamera = false;
            _permissionPermanentlyDenied =
                camStatus.isPermanentlyDenied || camStatus.isRestricted;
            _errorMessage = _permissionPermanentlyDenied
                ? 'Camera permission is disabled in Android/iOS Settings. Open App Settings to enable the front camera.'
                : 'Camera access is required to calibrate your 5-second neutral baseline.';
          });
          return;
        }
        _permissionPermanentlyDenied = false;
      }

      final cameras = await hw_cam.availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isInitializingCamera = false;
          _errorMessage = kIsWeb
              ? 'No browser webcam detected. Connect a webcam and retry to capture your real neutral face baseline.'
              : 'No front camera detected on this device.';
        });
        return;
      }

      final front = cameras.firstWhere(
        (c) => c.lensDirection == hw_cam.CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _frontCamera = front;

      final hw_cam.CameraController controller = kIsWeb
          ? hw_cam.CameraController(
              front,
              hw_cam.ResolutionPreset.high,
              enableAudio: false,
            )
          : hw_cam.CameraController(
              front,
              hw_cam.ResolutionPreset.high,
              enableAudio: false,
              imageFormatGroup:
                  defaultTargetPlatform == TargetPlatform.android
                      ? hw_cam.ImageFormatGroup.nv21
                      : hw_cam.ImageFormatGroup.bgra8888,
            );
      await controller.initialize();
      if (!kIsWeb) {
        try {
          await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
        } catch (_) {}
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() {
        _isInitializingCamera = false;
      });
      await _beginFiveSecondScan();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializingCamera = false;
        _errorMessage =
            'Could not open the Dressing Room mirror right now. Tap Retry Mirror to attempt hardware capture again.';
      });
    }
  }

  Future<void> _beginFiveSecondScan() async {
    final controller = _cameraController;
    final camDesc = _frontCamera;
    if (controller == null || !controller.value.isInitialized || camDesc == null) {
      return;
    }

    _tickTimer?.cancel();
    _accumulatedLockedMs = 0;
    _scanElapsedMs = 0;
    _completedBaseline = null;
    _telemetryEngine.startCalibration();

    if (mounted) {
      setState(() {
        _isScanning = true;
        _isComplete = false;
        _errorMessage = null;
      });
    }

    if (!kIsWeb) {
      try {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
        await controller.startImageStream((hw_cam.CameraImage image) {
          if (!_isScanning || _isComplete) return;
          unawaited(
            _telemetryEngine.analyzeCameraImage(
              image,
              camDesc,
              _scanElapsedMs,
            ),
          );
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _isScanning = false;
          _errorMessage =
              'Live camera frame stream unavailable on this sensor. Tap Retry Mirror to try again — calibration will not be faked.';
        });
        return;
      }
    }

    _tickTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !_isScanning || _isComplete) return;
      _scanElapsedMs += 100;
      final status = _telemetryEngine.calibrationStatusNotifier.value;
      // P1.5: Strictly advance calibration progress ONLY while a verified
      // neutral, properly framed face is actively locked by ML Kit / MediaPipe.
      if (status.faceLocked && _telemetryEngine.calibrationSampleCount > 0) {
        _accumulatedLockedMs =
            (_accumulatedLockedMs + 100).clamp(0, _kRequiredLockedMs).toInt();
      }
      setState(() {});

      if (_accumulatedLockedMs >= _kRequiredLockedMs &&
          _telemetryEngine.calibrationSampleCount >= 8) {
        unawaited(_finalizeCalibration());
      }
    });
  }

  Future<void> _finalizeCalibration() async {
    if (_isComplete) return;
    _tickTimer?.cancel();
    _isScanning = false;
    _telemetryEngine.stopCalibration();

    final baseline = _telemetryEngine.computeTrimmedMeanBaseline();
    await _stopStreamSafely();

    if (!baseline.isVerifiedHardwareCalibrated) {
      if (!mounted) return;
      setState(() {
        _isComplete = false;
        _completedBaseline = null;
        _errorMessage =
            'Could not verify enough neutral face frames. Keep your jaw and brows relaxed, face the lens, and tap Retry Mirror.';
      });
      return;
    }

    await NeutralFaceBaselineStore.saveForProfile(widget.profileKey, baseline);

    HapticFeedback.mediumImpact();
    try {
      unawaited(
        SoundstageAudioController.instance.playSfx(SoundstageSfx.clapperSnap),
      );
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _completedBaseline = baseline;
      _isComplete = true;
    });
  }

  Future<void> _stopStreamSafely() async {
    final cam = _cameraController;
    if (cam == null) return;
    try {
      if (cam.value.isInitialized && cam.value.isStreamingImages) {
        await cam.stopImageStream();
      }
    } catch (_) {}
  }

  Future<void> _teardownCamera() async {
    _tickTimer?.cancel();
    _tickTimer = null;
    _isScanning = false;
    _telemetryEngine.stopCalibration();
    final cam = _cameraController;
    _cameraController = null;
    if (cam != null) {
      try {
        if (cam.value.isInitialized && cam.value.isStreamingImages) {
          await cam.stopImageStream();
        }
      } catch (_) {}
      try {
        await cam.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    QaBugReporterOverlay.setAutoDockedForFocusMode(false);
    WidgetsBinding.instance.removeObserver(this);
    try {
      unawaited(WakelockPlus.disable());
    } catch (_) {}
    unawaited(_teardownCamera());
    unawaited(_telemetryEngine.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double progress =
        (_accumulatedLockedMs / _kRequiredLockedMs).clamp(0.0, 1.0).toDouble();
    final double remainingSec =
        ((_kRequiredLockedMs - _accumulatedLockedMs) / 1000.0)
            .clamp(0.0, 5.0)
            .toDouble();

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
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0x26FFD700),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFFD700)),
                    ),
                    child: const Icon(
                      Icons.face_retouching_natural_rounded,
                      color: Color(0xFFFFD700),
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
                            'DRESSING ROOM · 5s NEUTRAL BASELINE',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 23,
                              letterSpacing: 1.4,
                              color: const Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                        const Text(
                          'Calibrates your natural resting face so AI measures true acting shifts.',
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
                  await _teardownCamera();
                  if (!context.mounted) return;
                  Navigator.of(context).pop(_completedBaseline);
                  await BiometricCalibrationStudioSheet.show(
                    context,
                    ownerKey: widget.profileKey,
                    initialTabIndex: 0,
                  );
                },
                icon: const Icon(Icons.biotech_rounded, size: 17),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'UPGRADE TO FULL 3-MIN 3D FACIAL + VOICE STUDIO (3 SLOTS)',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (_isComplete && _completedBaseline != null)
                _buildCompletedSummaryCard(_completedBaseline!)
              else if (kIsWeb &&
                  (_cameraController == null ||
                      !_cameraController!.value.isInitialized) &&
                  !_isInitializingCamera)
                _buildWebStudioReadyCard()
              else
                _buildMobileMirrorScanner(
                  progress: progress,
                  remainingSec: remainingSec,
                ),
              if (kIsWeb && !_isComplete && _cameraController != null) ...[
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    _telemetryEngine.isMediaPipeReady
                        ? 'MEDIAPIPE WASM FACE TRACKING · ${CrossPlatformRuntime.platformDisplayLabel.toUpperCase()} LIVE'
                        : 'LIVE ${CrossPlatformRuntime.platformDisplayLabel.toUpperCase()} WEBCAM MIRROR ACTIVE',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWebStudioReadyCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF0CB6D4), width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.videocam_off_rounded,
            color: Color(0xFF0CB6D4),
            size: 46,
          ),
          const SizedBox(height: 12),
          const Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'WEBCAM REQUIRED FOR FACE CALIBRATION',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                  color: Color(0xFF0CB6D4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Real neutral-face calibration requires an active webcam or mobile front camera. We never save a fake default baseline.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: Color(0xFFCBD5E1),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _initializeFrontMirror,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'RETRY WEBCAM ACCESS',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileMirrorScanner({
    required double progress,
    required double remainingSec,
  }) {
    final cam = _cameraController;
    final bool cameraReady = cam != null && cam.value.isInitialized;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox(
            width: 248,
            height: 248,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Animated 24K Gold Progress Ring (0% -> 100% over 5.0s)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GoldCalibrationRingPainter(
                      progress: progress,
                      isLocked: _telemetryEngine
                          .calibrationStatusNotifier.value.faceLocked,
                    ),
                  ),
                ),
                // Circular cinema mirror viewfinder
                ClipOval(
                  child: SizedBox(
                    width: 222,
                    height: 222,
                    child: cameraReady
                        ? Builder(
                            builder: (context) {
                              final rawAspect = cam.value.aspectRatio;
                              final bool isPortrait =
                                  MediaQuery.of(context).orientation ==
                                      Orientation.portrait;
                              final double normalizedAspect =
                                  (rawAspect.isFinite && rawAspect > 0)
                                      ? (isPortrait && rawAspect > 1.0
                                          ? (1.0 / rawAspect)
                                          : rawAspect)
                                      : (9.0 / 16.0);
                              return ClipRect(
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: 1000.0 * normalizedAspect,
                                    height: 1000.0,
                                    child: hw_cam.CameraPreview(cam),
                                  ),
                                ),
                              );
                            },
                          )
                        : Container(
                            color: const Color(0xFF0E1320),
                            alignment: Alignment.center,
                            child: _isInitializingCamera
                                ? const CircularProgressIndicator(
                                    color: Color(0xFFFFD700),
                                  )
                                : const Icon(
                                    Icons.videocam_off_rounded,
                                    color: Color(0xFF64748B),
                                    size: 46,
                                  ),
                          ),
                  ),
                ),
                // Subtle center-alignment silhouette guide
                IgnorePointer(
                  child: Container(
                    width: 146,
                    height: 178,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(90),
                      border: Border.all(
                        color: const Color(0x55F5DEB3),
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Live framing & neutral-expression guidance pill
        ValueListenableBuilder<CalibrationFrameStatus>(
          valueListenable: _telemetryEngine.calibrationStatusNotifier,
          builder: (context, status, _) {
            final bool isRelaxCue =
                !status.faceLocked && status.guidanceText.contains('RELAX');
            final pillColor = status.faceLocked
                ? const Color(0xFFFFD700)
                : (isRelaxCue
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF0CB6D4));
            final displayLabel = status.faceLocked
                ? 'HOLD A RELAXED, NEUTRAL EXPRESSION · ${remainingSec.toStringAsFixed(1)}s'
                : status.guidanceText;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isRelaxCue
                    ? const Color(0x2AF59E0B)
                    : const Color(0xFF0E1320),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pillColor, width: 1.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    status.faceLocked
                        ? Icons.lock_clock_rounded
                        : (isRelaxCue
                            ? Icons.warning_amber_rounded
                            : Icons.center_focus_strong_rounded),
                    color: pillColor,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      displayLabel,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      softWrap: true,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: pillColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'PROGRESS: ${(progress * 100).round()}%',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF5DEB3),
              ),
            ),
            Text(
              'SAMPLES LOCKED: ${_telemetryEngine.calibrationSampleCount}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0CB6D4),
              ),
            ),
          ],
        ),

        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x26E11342),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE11342)),
            ),
            child: Text(
              _errorMessage!,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFFECDD3),
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _initializeFrontMirror,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('RETRY MIRROR'),
                  ),
                ),
              ),
              if (_permissionPermanentlyDenied && !kIsWeb) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: const Color(0xFF07090E),
                    ),
                    onPressed: () {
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
        ] else ...[
          const SizedBox(height: 14),
          const Text(
            'Tip: Relax your jaw, keep eyes level with the lens, and hold a calm neutral face for 5 seconds. Smiling, opening your mouth, or raising your brows pauses sample counting automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: Color(0xFF94A3B8),
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCompletedSummaryCard(NeutralFaceBaseline baseline) {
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
                'NEUTRAL BASELINE LOCKED ✓',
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
            'Calibrated on ${baseline.formattedCalibratedDate} · ${baseline.sampleCount} trimmed-mean samples saved locally & synced.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFFCBD5E1),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _buildMetricPill(
                'RESTING SMILE',
                '${(baseline.restingSmileProb * 100).round()}%',
              ),
              _buildMetricPill(
                'EYE APERTURE',
                '${(baseline.restingEyeOpenAvg * 100).round()}%',
              ),
              _buildMetricPill(
                'BROW GAP',
                baseline.restingBrowGap.toStringAsFixed(2),
              ),
              _buildMetricPill(
                'HEAD YAW',
                '${baseline.restingHeadYaw.toStringAsFixed(1)}°',
              ),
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
                    if (_cameraController != null &&
                        _cameraController!.value.isInitialized) {
                      unawaited(_beginFiveSecondScan());
                    } else if (kIsWeb) {
                      setState(() => _isComplete = false);
                    } else {
                      unawaited(_initializeFrontMirror());
                    }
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

  Widget _buildMetricPill(String label, String value) {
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

class _GoldCalibrationRingPainter extends CustomPainter {
  final double progress;
  final bool isLocked;

  const _GoldCalibrationRingPainter({
    required this.progress,
    required this.isLocked,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 5;

    final trackPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0;
    canvas.drawCircle(center, radius, trackPaint);

    final sweepAngle = (progress.clamp(0.0, 1.0)) * 2 * math.pi;
    final ringPaint = Paint()
      ..color = isLocked ? const Color(0xFFFFD700) : const Color(0xFF0CB6D4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      ringPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GoldCalibrationRingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.isLocked != isLocked;
  }
}
