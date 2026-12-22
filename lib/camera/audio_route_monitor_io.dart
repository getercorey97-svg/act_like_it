import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

/// Android & iOS native audio input route monitor.
///
/// Inspects available input devices via `AudioRecorder.listInputDevices()`
/// WITHOUT opening a second microphone stream, preserving the strict
/// single-owner Android PCM16 pipeline while detecting Bluetooth / AirPods /
/// wired headset transitions cleanly mid-session and exposing speaker-adaptive
/// Half-Duplex Echo Guard timing (`180ms` headphones vs `240ms` phone speaker).
class StudioAudioRouteMonitor {
  AudioRecorder? _probeRecorder;
  Timer? _pollTimer;
  String? _lastDeviceSignature;
  bool _isRunning = false;
  bool _isChecking = false;
  bool _isDisposed = false;
  bool _isExternalAudioRoute = false;
  String _currentRouteLabel = 'Phone Speaker';

  bool get isRunning => _isRunning;
  bool get isExternalAudioRoute => _isExternalAudioRoute;
  String get currentRouteLabel => _currentRouteLabel;
  int get recommendedEchoGuardMs => _isExternalAudioRoute ? 180 : 240;

  void start({
    required bool Function() isGuardEnabled,
    required void Function(String routeSummary) onAudioRouteChanged,
  }) {
    if (_isDisposed || _isRunning) return;
    _isRunning = true;
    _probeRecorder ??= AudioRecorder();
    unawaited(
      _snapshotDevices(
        isInitial: true,
        isGuardEnabled: isGuardEnabled,
        onAudioRouteChanged: onAudioRouteChanged,
      ),
    );
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 2200),
      (_) {
        if (_isDisposed || !_isRunning || !isGuardEnabled()) return;
        unawaited(
          _snapshotDevices(
            isInitial: false,
            isGuardEnabled: isGuardEnabled,
            onAudioRouteChanged: onAudioRouteChanged,
          ),
        );
      },
    );
  }

  bool _detectExternalRoute(List<String> keys) {
    return keys.any(
      (k) =>
          k.contains('bluetooth') ||
          k.contains('airpods') ||
          k.contains('buds') ||
          k.contains('headset') ||
          k.contains('headphone') ||
          k.contains('wired') ||
          k.contains('usb') ||
          k.contains('sco') ||
          k.contains('hands-free'),
    );
  }

  Future<void> _snapshotDevices({
    required bool isInitial,
    required bool Function() isGuardEnabled,
    required void Function(String routeSummary) onAudioRouteChanged,
  }) async {
    if (_isDisposed || !_isRunning || _isChecking) return;
    if (!isInitial && !isGuardEnabled()) return;
    _isChecking = true;
    try {
      final recorder = _probeRecorder;
      if (recorder == null) return;
      final List<InputDevice> devices = await recorder.listInputDevices();
      if (_isDisposed || !_isRunning) return;
      final List<String> keys = devices
          .map((d) => '${d.id.trim()}:${d.label.trim().toLowerCase()}')
          .toList()
        ..sort();
      final bool hasExternal = _detectExternalRoute(keys);
      _isExternalAudioRoute = hasExternal;
      _currentRouteLabel = hasExternal ? 'Headphones / Bluetooth' : 'Phone Speaker';
      final String signature = keys.join('|');
      if (isInitial || _lastDeviceSignature == null) {
        _lastDeviceSignature = signature;
        return;
      }
      if (signature != _lastDeviceSignature) {
        _lastDeviceSignature = signature;
        final String label = hasExternal
            ? 'Headphones / Bluetooth Audio Route'
            : (defaultTargetPlatform == TargetPlatform.iOS
                ? 'iOS Speaker / Mic Route'
                : 'Android Speaker / Mic Route');
        onAudioRouteChanged(label);
      }
    } catch (_) {
      // Never propagate platform device enumeration notices into live takes.
    } finally {
      _isChecking = false;
    }
  }

  void stop() {
    _isRunning = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void dispose() {
    _isDisposed = true;
    stop();
    final r = _probeRecorder;
    _probeRecorder = null;
    if (r != null) {
      try {
        unawaited(r.dispose());
      } catch (_) {}
    }
  }
}
