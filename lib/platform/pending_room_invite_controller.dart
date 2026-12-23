import 'package:flutter/foundation.dart';

import '../auth/nda_tester_gate.dart';
import 'cross_platform_runtime.dart';

/// Centralized controller for Clickable Invite Deep Links
/// (`https://act-like-it.vercel.app/room/123456` and
/// `https://act-like-it.vercel.app/?room=123456`).
///
/// Built purely on Flutter 3.50's native `onGenerateInitialRoutes` /
/// `onGenerateRoute` and `Uri.base` on Web (zero conflicting third-party
/// deep-link plugins).
class PendingRoomInviteController extends ChangeNotifier {
  PendingRoomInviteController._();

  static final PendingRoomInviteController instance =
      PendingRoomInviteController._();

  static const String kCanonicalOrigin = 'https://act-like-it.vercel.app';

  String? _pendingRoomCode;

  String? get pendingRoomCode => _pendingRoomCode;

  bool get hasPendingInvite =>
      _pendingRoomCode != null && _pendingRoomCode!.length == 6;

  /// Builds the canonical shareable room link (`https://act-like-it.vercel.app/room/<CODE>`).
  static String buildCanonicalShareUrl(String roomCode) {
    final digits = roomCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 6) {
      return '$kCanonicalOrigin/room/$digits';
    }
    return kCanonicalOrigin;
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

  /// Extracts a strict 6-digit Soundstage room code from any supported deep link:
  /// - `/room/123456`
  /// - `https://act-like-it.vercel.app/room/123456`
  /// - `/room/123456/` or `/room/123456?utm_source=share`
  /// - `/?room=123456`
  /// - `https://act-like-it.vercel.app/?room=123456`
  /// - `/join?room=123456` / `#/room/123456`
  ///
  /// Strictly rejects `< 6` or `> 6` digit segments/parameters (e.g. `/room/1234567`,
  /// `?room=1234567`, `/room/123456abc`, or XSS payloads).
  static String? parseRoomCode(String? rawInput) {
    final trimmed = (rawInput ?? '').trim();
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

  /// Parses and stores a pending 6-digit invite room code from any incoming
  /// route name or URL string, syncing across CrossPlatformRuntime & NDA Gate.
  String? captureFromRouteOrUrl(String? rawInput) {
    final parsed = parseRoomCode(rawInput);
    if (parsed != null) {
      setPendingRoomCode(parsed);
    }
    return parsed;
  }

  /// Captures any initial deep link on Web (`Uri.base`) or native startup URL.
  String? captureInitialFromPlatform() {
    if (kIsWeb) {
      final webParsed = parseRoomCode(Uri.base.toString());
      if (webParsed != null) {
        setPendingRoomCode(webParsed);
        return webParsed;
      }
    }
    final runtimeCode = CrossPlatformRuntime.captureInitialDeepLinkRoomCode();
    if (runtimeCode != null && runtimeCode.length == 6) {
      setPendingRoomCode(runtimeCode);
      return runtimeCode;
    }
    final gateCode = OfficialClosedAlphaNdaGateWrapper.pendingDeepLinkRoomCode;
    if (gateCode != null) {
      final parsed = parseRoomCode(gateCode) ??
          (gateCode.replaceAll(RegExp(r'[^0-9]'), '').length == 6
              ? gateCode.replaceAll(RegExp(r'[^0-9]'), '')
              : null);
      if (parsed != null) {
        setPendingRoomCode(parsed);
        return parsed;
      }
    }
    return _pendingRoomCode;
  }

  void setPendingRoomCode(String? roomCode) {
    final digits = (roomCode ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    final normalized = digits.length == 6 ? digits : null;
    if (_pendingRoomCode == normalized) return;
    _pendingRoomCode = normalized;
    CrossPlatformRuntime.setPendingRoomCode(normalized);
    OfficialClosedAlphaNdaGateWrapper.pendingDeepLinkRoomCode = normalized;
    notifyListeners();
  }

  /// Consumes and returns the pending 6-digit invite room code once the user
  /// enters the Green Room so subsequent navigations behave normally.
  String? consumePendingRoomCode() {
    final code = _pendingRoomCode ?? captureInitialFromPlatform();
    if (code != null) {
      _pendingRoomCode = null;
      CrossPlatformRuntime.setPendingRoomCode(null);
      OfficialClosedAlphaNdaGateWrapper.pendingDeepLinkRoomCode = null;
      notifyListeners();
    }
    return code;
  }

  void clear() {
    setPendingRoomCode(null);
  }
}
