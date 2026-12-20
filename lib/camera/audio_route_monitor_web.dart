import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// Web / iOS Safari PWA audio route monitor using strictly `package:web` +
/// `dart:js_interop` (zero `dart:html`). Listens to `navigator.mediaDevices`
/// `devicechange` events (Bluetooth headphones, AirPods, USB mics, speakerphone)
/// with a 450ms debounce so hot-swapping audio gear mid-session re-binds capture
/// cleanly without mic gain loss.
class StudioAudioRouteMonitor {
  Timer? _debounceTimer;
  web.EventListener? _deviceChangeListener;
  bool _isRunning = false;
  bool _isDisposed = false;

  bool get isRunning => _isRunning;

  void start({
    required bool Function() isGuardEnabled,
    required void Function(String routeSummary) onAudioRouteChanged,
  }) {
    if (_isDisposed || _isRunning) return;
    _isRunning = true;
    try {
      final mediaDevices = web.window.navigator.mediaDevices;
      _deviceChangeListener = (web.Event _) {
        if (_isDisposed || !_isRunning || !isGuardEnabled()) return;
        _debounceTimer?.cancel();
        _debounceTimer = Timer(const Duration(milliseconds: 450), () {
          if (_isDisposed || !_isRunning || !isGuardEnabled()) return;
          onAudioRouteChanged('Web/Bluetooth Audio Route');
        });
      }.toJS;
      mediaDevices.addEventListener('devicechange', _deviceChangeListener!);
    } catch (_) {
      _isRunning = false;
    }
  }

  void stop() {
    _isRunning = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_deviceChangeListener != null) {
      try {
        web.window.navigator.mediaDevices.removeEventListener(
          'devicechange',
          _deviceChangeListener!,
        );
      } catch (_) {}
      _deviceChangeListener = null;
    }
  }

  void dispose() {
    _isDisposed = true;
    stop();
  }
}
