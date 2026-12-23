import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'cross_platform_io_stub.dart'
    if (dart.library.js_interop) 'cross_platform_web_impl.dart';

/// Unified Cross-Platform Runtime helper for ACT LIKE IT across:
/// - Android (Samsung Galaxy S26 Ultra APK + DeX)
/// - iOS (Native Xcode/TestFlight + iPhone/iPad Safari Standalone PWA)
/// - Computer (Windows, macOS, Linux, Chromebook browsers & desktop shells)
class CrossPlatformRuntime {
  static const String kProductionWebOrigin = 'https://act-like-it.vercel.app';

  static String? _pendingDeepLinkRoomCode;
  static bool _hasCapturedInitialUrl = false;

  static String get platformKey => CrossPlatformProbeImpl.detectPlatformKey();

  static String get platformDisplayLabel =>
      CrossPlatformProbeImpl.detectPlatformDisplayLabel();

  static String get platformEmoji {
    final key = platformKey;
    if (key.startsWith('android')) return '🤖';
    if (key.startsWith('ios')) return '🍎';
    return '💻';
  }

  /// Compact badge persisted in Supabase Realtime Presence so mixed-device
  /// rooms clearly show Android, iOS, and Computer players side-by-side.
  static String get presenceBadgeLabel => '$platformEmoji $platformDisplayLabel';

  static bool get isIosSafariBrowser =>
      CrossPlatformProbeImpl.isIosSafariBrowser();

  static bool get isStandalonePwa => CrossPlatformProbeImpl.isStandalonePwa();

  static bool get isDesktopWebBrowser =>
      CrossPlatformProbeImpl.isDesktopWebBrowser();

  static bool get isNativeDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  static bool get isComputerOrWideDesktop =>
      isDesktopWebBrowser || isNativeDesktop;

  /// True when opened inside iOS Safari browser (not yet added to Home Screen)
  /// so the Green Room can offer a gentle, dismissible 1-line PWA install tip.
  static bool get shouldShowIosPwaInstallHint =>
      kIsWeb && isIosSafariBrowser && !isStandalonePwa;

  /// True when the viewport should unlock widescreen studio / DeX / iPad /
  /// Desktop ergonomics instead of compact portrait mobile constraints.
  static bool isWideStudioViewport(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width >= 840 || (size.width > size.height && size.width >= 720);
  }

  /// True when orientation should stay free (Computer, Web, iPad, DeX, Desktop).
  static bool shouldAllowFreeOrientation() {
    if (kIsWeb || isNativeDesktop) return true;
    try {
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final shortestLogicalSide =
          view.physicalSize.shortestSide / view.devicePixelRatio;
      // Tablets (iPad / Galaxy Tab / Samsung DeX) have shortest side >= 600dp
      return shortestLogicalSide >= 600.0;
    } catch (_) {
      return false;
    }
  }

  /// Builds the universal cross-platform join link encoded in QR passes and shares.
  static String buildUniversalJoinUrl(String roomCode) {
    final digits = roomCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 6) {
      return '$kProductionWebOrigin/room/$digits';
    }
    return kProductionWebOrigin;
  }

  static final RegExp _kExactSixDigits = RegExp(r'^[0-9]{6}$');
  static final RegExp _kFragmentRoomPattern = RegExp(
    r'(?:(?:^|[?&])(?:room|code|r)=|(?:^|/)room/|(?:^|/)join/)([0-9]{6})(?:[/?#&]|$)',
    caseSensitive: false,
  );
  static final RegExp _kFallbackRoomPattern = RegExp(
    r'(?:(?:^|[?&])(?:room|code|r)=|(?:/|^)(?:room|join)/)([0-9]{6})(?:[/?#&]|$)',
    caseSensitive: false,
  );

  /// Extracts a valid 6-digit room code from any join URL, query string, or fragment
  /// (e.g. `https://act-like-it.vercel.app/room/482910`, `?room=482910`, `/join?room=482910`, `#/room/482910`).
  static String? extractRoomCodeFromUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null) {
      final queryRoom = uri.queryParameters['room'] ??
          uri.queryParameters['code'] ??
          uri.queryParameters['r'];
      if (queryRoom != null) {
        final candidate = queryRoom.trim();
        return _kExactSixDigits.hasMatch(candidate) ? candidate : null;
      }
      final segs = uri.pathSegments;
      for (int i = 0; i < segs.length; i++) {
        final seg = segs[i].trim().toLowerCase();
        if ((seg == 'room' || seg == 'join') && i + 1 < segs.length) {
          final candidate = segs[i + 1].trim();
          return _kExactSixDigits.hasMatch(candidate) ? candidate : null;
        }
        final directCandidate = segs[i].trim();
        if (_kExactSixDigits.hasMatch(directCandidate)) {
          return directCandidate;
        }
      }
      if (uri.fragment.isNotEmpty) {
        final fragMatch = _kFragmentRoomPattern.firstMatch(uri.fragment);
        if (fragMatch != null) return fragMatch.group(1);
      }
      return null;
    }
    final fallbackMatch = _kFallbackRoomPattern.firstMatch(trimmed);
    return fallbackMatch?.group(1);
  }

  /// Captures any deep-link `?room=XXXXXX` once at startup so the Lobby can
  /// immediately join the exact cross-platform room.
  static String? captureInitialDeepLinkRoomCode() {
    if (!_hasCapturedInitialUrl) {
      _hasCapturedInitialUrl = true;
      final url = CrossPlatformProbeImpl.currentUrlString();
      _pendingDeepLinkRoomCode = extractRoomCodeFromUrl(url);
    }
    return _pendingDeepLinkRoomCode;
  }

  static String? peekPendingRoomCode() {
    captureInitialDeepLinkRoomCode();
    return _pendingDeepLinkRoomCode;
  }

  /// Exposes any captured 6-digit deep-link room code without consuming it.
  static String? get pendingDeepLinkRoomCode => peekPendingRoomCode();

  /// True when the app launched with a valid `?room=XXXXXX` or `/join?room=XXXXXX`
  /// invite link so onboarding paywalls can yield directly to the multiplayer room.
  static bool get hasPendingDeepLinkRoom =>
      pendingDeepLinkRoomCode != null &&
      pendingDeepLinkRoomCode!.trim().isNotEmpty;

  static void setPendingRoomCode(String? roomCode) {
    final digits = (roomCode ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    _pendingDeepLinkRoomCode = digits.length == 6 ? digits : null;
    _hasCapturedInitialUrl = true;
  }

  static String? consumePendingRoomCode() {
    captureInitialDeepLinkRoomCode();
    final code = _pendingDeepLinkRoomCode;
    _pendingDeepLinkRoomCode = null;
    return code;
  }

  static void syncBrowserUrlRoomCode(String? roomCode) {
    CrossPlatformProbeImpl.syncRoomCodeInUrl(roomCode);
  }

  /// Formats any stored platform badge string cleanly with an icon prefix.
  static String formatBadgeForDisplay(String? rawBadge) {
    final cleaned = (rawBadge ?? '').trim();
    if (cleaned.isEmpty) return '🌐 Stage';
    if (cleaned.startsWith('🤖') ||
        cleaned.startsWith('🍎') ||
        cleaned.startsWith('💻') ||
        cleaned.startsWith('🌐')) {
      return cleaned;
    }
    final lower = cleaned.toLowerCase();
    if (lower.contains('android')) return '🤖 $cleaned';
    if (lower.contains('ios') || lower.contains('iphone') || lower.contains('ipad')) {
      return '🍎 $cleaned';
    }
    if (lower.contains('mac') ||
        lower.contains('win') ||
        lower.contains('linux') ||
        lower.contains('chrome') ||
        lower.contains('desktop') ||
        lower.contains('web')) {
      return '💻 $cleaned';
    }
    return '🌐 $cleaned';
  }
}
