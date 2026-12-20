import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_service.dart';
import '../auth/nda_tester_gate.dart';
import '../main.dart';

/// Acquires and caches verified caller headers (`Authorization: Bearer <jwt>`
/// or server-issued HMAC-SHA256 `X-ActLikeIt-Session` from `guest-session`)
/// for protected Supabase Edge Functions (`ai-judge-proxy`, `livekit-token`).
class EdgeSessionAuth {
  EdgeSessionAuth._();

  static final EdgeSessionAuth instance = EdgeSessionAuth._();

  static const String _prefsSessionTokenKey = 'act_like_it_edge_session_token_v2';
  static const String _prefsSessionExpKey = 'act_like_it_edge_session_exp_v2';

  String? _cachedSignedSessionToken;
  DateTime? _cachedSessionExpiresAt;
  Future<String?>? _inflightMint;

  /// Clears any cached signed edge session token (called on sign-out / purge).
  Future<void> clearCachedSession() async {
    _cachedSignedSessionToken = null;
    _cachedSessionExpiresAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsSessionTokenKey);
      await prefs.remove(_prefsSessionExpKey);
    } catch (_) {}
  }

  /// Returns auth headers ready for `ai-judge-proxy` or `livekit-token`.
  /// Prefers a live Supabase Auth user JWT when signed in; otherwise mints/reuses
  /// an HMAC-SHA256 signed `X-ActLikeIt-Session` token via `guest-session`.
  Future<Map<String, String>> buildAuthorizedEdgeHeaders() async {
    final String anonKey = AppConfig.supabaseAnonKey.trim();
    final Map<String, String> headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      if (anonKey.isNotEmpty) 'apikey': anonKey,
    };

    // 1. Prefer verified Supabase Auth user access token (never bare anon key)
    try {
      if (SupabaseBackend.isConfigured) {
        final session = Supabase.instance.client.auth.currentSession;
        final accessToken = session?.accessToken.trim() ?? '';
        if (accessToken.isNotEmpty &&
            accessToken != anonKey &&
            !accessToken.startsWith('sb_publishable_')) {
          headers['Authorization'] = 'Bearer $accessToken';
          return headers;
        }
      }
    } catch (_) {}

    // 2. Otherwise acquire/reuse server-issued HMAC-SHA256 `X-ActLikeIt-Session`
    final String? signedSession = await getOrMintSignedSessionToken();
    if (signedSession != null && signedSession.isNotEmpty) {
      headers['X-ActLikeIt-Session'] = signedSession;
    }
    if (anonKey.isNotEmpty) {
      headers['Authorization'] = 'Bearer $anonKey';
    }
    return headers;
  }

  Future<String?> getOrMintSignedSessionToken() async {
    final now = DateTime.now().toUtc();
    if (_cachedSignedSessionToken != null &&
        _cachedSessionExpiresAt != null &&
        _cachedSessionExpiresAt!.isAfter(now.add(const Duration(minutes: 2)))) {
      return _cachedSignedSessionToken;
    }

    // Check SharedPreferences cache
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getString(_prefsSessionTokenKey)?.trim() ?? '';
      final savedExpIso = prefs.getString(_prefsSessionExpKey)?.trim() ?? '';
      if (savedToken.isNotEmpty && savedExpIso.isNotEmpty) {
        final exp = DateTime.tryParse(savedExpIso)?.toUtc();
        if (exp != null && exp.isAfter(now.add(const Duration(minutes: 2)))) {
          _cachedSignedSessionToken = savedToken;
          _cachedSessionExpiresAt = exp;
          return savedToken;
        }
      }
    } catch (_) {}

    _inflightMint ??= _mintSignedSessionFromEdge().whenComplete(() {
      _inflightMint = null;
    });
    return _inflightMint;
  }

  Future<String?> _mintSignedSessionFromEdge() async {
    final baseUrl = AppConfig.supabaseUrl.trim();
    final anonKey = AppConfig.supabaseAnonKey.trim();
    if (baseUrl.isEmpty || anonKey.isEmpty) return null;

    final auth = AuthService.instance;
    final profileId = auth.activeProfileId.trim();
    final fp = OfficialClosedAlphaNdaGateWrapper.preloadedDeviceFingerprint.trim();
    final String mode = auth.isFounderAdmin
        ? 'founder'
        : (auth.isVipTester ? 'vip_tester' : 'guest');

    String? ndaToken;
    try {
      final prefs = await SharedPreferences.getInstance();
      ndaToken = prefs.getString('act_like_it_nda_session_token_v3')?.trim();
    } catch (_) {}

    final uri = Uri.parse(
      '${baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl}/functions/v1/guest-session',
    );

    try {
      final resp = await http
          .post(
            uri,
            headers: <String, String>{
              'Content-Type': 'application/json; charset=utf-8',
              'apikey': anonKey,
              'Authorization': 'Bearer $anonKey',
              'X-Device-Fingerprint': fp.isNotEmpty ? fp : 'DEV-STAGE-FP',
            },
            body: jsonEncode(<String, dynamic>{
              'mode': mode,
              'profileId': profileId,
              'deviceFingerprint': fp.isNotEmpty ? fp : 'DEV-STAGE-FP',
              if (auth.isFounderAdmin &&
                  (auth.founderSessionToken?.trim().isNotEmpty ?? false))
                'founderSessionToken': auth.founderSessionToken!.trim(),
              if (ndaToken != null && ndaToken.isNotEmpty)
                'ndaSessionToken': ndaToken,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return null;
      final token = (decoded['session_token'] ?? '').toString().trim();
      final expIso = (decoded['expires_at'] ?? '').toString().trim();
      if (token.isEmpty) return null;

      final parsedExp = DateTime.tryParse(expIso)?.toUtc() ??
          DateTime.now().toUtc().add(const Duration(minutes: 55));

      _cachedSignedSessionToken = token;
      _cachedSessionExpiresAt = parsedExp;

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsSessionTokenKey, token);
        await prefs.setString(_prefsSessionExpKey, parsedExp.toIso8601String());
      } catch (_) {}

      return token;
    } catch (e) {
      debugPrint('EdgeSessionAuth mint notice: $e');
      return null;
    }
  }
}
