import 'package:web/web.dart' as web;

/// Flutter 3.50 WASM-safe Web platform probe built exclusively with
/// `package:web` (`^1.1.2`) — ZERO deprecated `dart:html` / `dart:js` imports.
class CrossPlatformProbeImpl {
  static String _uaLower() {
    try {
      return web.window.navigator.userAgent.toLowerCase();
    } catch (_) {
      return '';
    }
  }

  static int _maxTouchPoints() {
    try {
      return web.window.navigator.maxTouchPoints;
    } catch (_) {
      return 0;
    }
  }

  static bool _isIosDevice() {
    final ua = _uaLower();
    if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod')) {
      return true;
    }
    // iPadOS 13+ reports Macintosh in userAgent with multi-touch points > 1
    if (ua.contains('macintosh') && _maxTouchPoints() > 1) {
      return true;
    }
    return false;
  }

  static bool isStandalonePwa() {
    try {
      if (web.window.matchMedia('(display-mode: standalone)').matches) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  static bool isIosSafariBrowser() {
    if (!_isIosDevice()) return false;
    final ua = _uaLower();
    final isSafariEngine = ua.contains('safari') &&
        !ua.contains('crios') &&
        !ua.contains('fxios') &&
        !ua.contains('edgios');
    return isSafariEngine;
  }

  static bool isDesktopWebBrowser() {
    final ua = _uaLower();
    if (_isIosDevice() || ua.contains('android') || ua.contains('mobile')) {
      return false;
    }
    return true;
  }

  static String detectPlatformKey() {
    final ua = _uaLower();
    if (_isIosDevice()) {
      return isStandalonePwa() ? 'ios_pwa' : 'ios_web';
    }
    if (ua.contains('android')) {
      return 'android_web';
    }
    if (ua.contains('cros')) {
      return 'chromebook';
    }
    if (ua.contains('mac os') || ua.contains('macintosh')) {
      return 'macos_web';
    }
    if (ua.contains('windows')) {
      return 'windows_web';
    }
    if (ua.contains('linux')) {
      return 'linux_web';
    }
    return 'desktop_web';
  }

  static String detectPlatformDisplayLabel() {
    switch (detectPlatformKey()) {
      case 'ios_pwa':
        return 'iOS App';
      case 'ios_web':
        return 'iOS Safari';
      case 'android_web':
        return 'Android Web';
      case 'chromebook':
        return 'Chromebook';
      case 'macos_web':
        return 'macOS';
      case 'windows_web':
        return 'Windows';
      case 'linux_web':
        return 'Linux';
      default:
        return 'Desktop Web';
    }
  }

  static String currentUrlString() {
    try {
      return web.window.location.href;
    } catch (_) {
      return '';
    }
  }

  static void syncRoomCodeInUrl(String? roomCode) {
    try {
      final clean = (roomCode ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      final nextPath = clean.length == 6 ? '/join?room=$clean' : '/';
      web.window.history.replaceState(null, '', nextPath);
    } catch (_) {}
  }
}
