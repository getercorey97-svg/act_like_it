import 'package:flutter/foundation.dart';

/// Native (Android / iOS / macOS / Windows / Linux) cross-platform probe.
/// Zero `package:web` or `dart:js_interop` imports so mobile/desktop native
/// builds compile cleanly without web dependencies.
class CrossPlatformProbeImpl {
  static String detectPlatformKey() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'desktop';
    }
  }

  static String detectPlatformDisplayLabel() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android';
      case TargetPlatform.iOS:
        return 'iOS';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.linux:
        return 'Linux';
      case TargetPlatform.fuchsia:
        return 'Desktop';
    }
  }

  static bool isIosSafariBrowser() => false;

  static bool isStandalonePwa() => false;

  static bool isDesktopWebBrowser() => false;

  static String currentUrlString() {
    try {
      return Uri.base.toString();
    } catch (_) {
      return '';
    }
  }

  static void syncRoomCodeInUrl(String? roomCode) {
    // No-op on native mobile/desktop targets.
  }
}
