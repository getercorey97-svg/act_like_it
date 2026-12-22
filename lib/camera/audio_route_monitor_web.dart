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
  bool _isExternalAudioRoute = false;
  String _currentRouteLabel = 'Device Speaker';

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
    unawaited(_probeInitialWebRoute());
    try {
      final mediaDevices = web.window.navigator.mediaDevices;
      _deviceChangeListener = (web.Event _) {
        if (_isDisposed || !_isRunning || !isGuardEnabled()) return;
        _debounceTimer?.cancel();
        _debounceTimer = Timer(const Duration(milliseconds: 450), () {
          if (_isDisposed || !_isRunning || !isGuardEnabled()) return;
          unawaited(_probeInitialWebRoute());
          onAudioRouteChanged(_currentRouteLabel);
        });
      }.toJS;
      mediaDevices.addEventListener('devicechange', _deviceChangeListener!);
    } catch (_) {
      _isRunning = false;
    }
  }

  Future<void> _probeInitialWebRoute() async {
    try {
      final mediaDevices = web.window.navigator.mediaDevices;
      final list = await mediaDevices.enumerateDevices().toDart;
      final dartList = list.toDart;
      bool externalFound = false;
      for (final device in dartList) {
        final label = device.label.toLowerCase();
        if (label.contains('bluetooth') ||
            label.contains('airpods') ||
            label.contains('buds') ||
            label.contains('headset') ||
            label.contains('headphone') ||
            label.contains('usb')) {
          externalFound = true;
          break;
        }
      }
      _isExternalAudioRoute = externalFound;
      _currentRouteLabel =
          externalFound ? 'Headphones / Bluetooth' : 'Device Speaker';
    } catch (_) {
      _isExternalAudioRoute = false;
      _currentRouteLabel = 'Device Speaker';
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
