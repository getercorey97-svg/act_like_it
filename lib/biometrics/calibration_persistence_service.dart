import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/voice_baseline.dart';
import '../auth/auth_service.dart';
import '../camera/neutral_face_baseline.dart';
import '../main.dart';
import 'biometric_calibration_models.dart';
import 'biometric_fusion_engine.dart';

/// Unified persistence, 3-slot management, Guest Auto-Expiry TTL,
/// Guest-to-Registered migration, and Zero-PII Collective AI Learning
/// service for ACT LIKE IT™ Biometric Calibration v2.
class CalibrationPersistenceService extends ChangeNotifier {
  CalibrationPersistenceService._internal();
  static final CalibrationPersistenceService instance =
      CalibrationPersistenceService._internal();

  static const String _kRegisteredFacialPrefix = 'biometric_facial_v2_';
  static const String _kRegisteredVocalPrefix = 'biometric_vocal_v2_';
  static const String _kGuestFacialPrefix = 'guest_biometric_facial_v2_';
  static const String _kGuestVocalPrefix = 'guest_biometric_vocal_v2_';
  static const String _kGuestMetaIndexKey = 'guest_biometric_ttl_index_v1';
  static const String _kGuestTtlDaysKey = 'founder_guest_calibration_ttl_days_v1';
  static const String _kContributeNormsKey = 'contribute_anonymized_biometrics_v1';
  static const String _kCachedGlobalNormsKey = 'cached_global_acting_norms_v1';

  static const int defaultGuestRetentionDays = 7;
  static const int minGuestRetentionDays = 1;
  static const int maxGuestRetentionDays = 30;

  UserFacialBiometricProfile? _activeFacialProfile;
  UserVocalBiometricProfile? _activeVocalProfile;
  GlobalActingNormsSnapshot _cachedGlobalNorms =
      GlobalActingNormsSnapshot.coldStartResearchPriors();
  bool _contributeAnonymizedBiometrics = true;
  int _guestRetentionDays = defaultGuestRetentionDays;
  bool _initialized = false;

  UserFacialBiometricProfile? get activeFacialProfile => _activeFacialProfile;
  UserVocalBiometricProfile? get activeVocalProfile => _activeVocalProfile;
  GlobalActingNormsSnapshot get cachedGlobalNorms => _cachedGlobalNorms;
  bool get contributeAnonymizedBiometrics => _contributeAnonymizedBiometrics;
  int get guestRetentionDays => _guestRetentionDays;

  String resolveActiveOwnerKey({String? explicitProfileId, bool? isGuestOverride}) {
    if (explicitProfileId != null && explicitProfileId.trim().isNotEmpty) {
      return _sanitizeKey(explicitProfileId.trim());
    }
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.userId.trim().isNotEmpty) {
      return _sanitizeKey(profile.userId.trim());
    }
    if (profile != null && profile.username.trim().isNotEmpty) {
      return _sanitizeKey(profile.username.trim().toLowerCase());
    }
    return isGuestOverride == true ? 'guest_default_actor' : 'local_default_actor';
  }

  bool isCurrentActorGuest({String? explicitProfileId, bool? isGuestOverride}) {
    if (isGuestOverride != null) return isGuestOverride;
    if (explicitProfileId != null) {
      final low = explicitProfileId.trim().toLowerCase();
      if (low.startsWith('guest_') ||
          low.startsWith('couch_') ||
          low.startsWith('anon_')) {
        return true;
      }
      if (low.startsWith('viptester_')) {
        return false;
      }
    }
    if (AuthService.instance.isGuest) return true;
    final profile = AuthService.instance.currentProfile;
    if (profile == null) return true;
    final uid = profile.userId.toLowerCase();
    return uid.isEmpty ||
        uid.startsWith('guest_') ||
        uid.startsWith('couch_') ||
        uid.startsWith('anon_');
  }

  static String _sanitizeKey(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return cleaned.isEmpty ? 'local_default_actor' : cleaned;
  }

  Future<void> initializeOnStartup() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _contributeAnonymizedBiometrics =
          prefs.getBool(_kContributeNormsKey) ?? true;
      _guestRetentionDays = (prefs.getInt(_kGuestTtlDaysKey) ??
              defaultGuestRetentionDays)
          .clamp(minGuestRetentionDays, maxGuestRetentionDays)
          .toInt();

      final cachedNormsRaw = prefs.getString(_kCachedGlobalNormsKey);
      if (cachedNormsRaw != null && cachedNormsRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(cachedNormsRaw);
        if (decoded is Map) {
          _cachedGlobalNorms = GlobalActingNormsSnapshot.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      }
    } catch (e) {
      debugPrint('CalibrationPersistenceService startup prefs notice: $e');
    }

    unawaited(purgeExpiredGuestSessions());
    unawaited(refreshGlobalActingNorms());
    unawaited(refreshActiveActorProfiles());
  }

  Future<void> refreshActiveActorProfiles({
    String? profileId,
    bool? isGuest,
    String? explicitProfileId,
    bool? isGuestOverride,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : explicitProfileId;
    final bool? effectiveIsGuest = isGuest ?? isGuestOverride;
    final key = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: effectiveIsGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: effectiveIsGuest,
    );
    _activeFacialProfile = await loadFacialProfile(
      profileId: key,
      ownerKey: key,
      isGuest: guest,
    );
    _activeVocalProfile = await loadVocalProfile(
      profileId: key,
      ownerKey: key,
      isGuest: guest,
    );
    notifyListeners();
  }

  Future<void> setContributeAnonymizedBiometrics(bool enabled) async {
    _contributeAnonymizedBiometrics = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kContributeNormsKey, enabled);
    } catch (_) {}

    try {
      final client = supabaseOrNull;
      final profile = AuthService.instance.currentProfile;
      if (client != null &&
          profile != null &&
          !isCurrentActorGuest() &&
          profile.userId.isNotEmpty) {
        await client.from('profiles').update(<String, dynamic>{
          'contribute_anonymized_biometrics': enabled,
        }).eq('id', profile.userId);
      }
    } catch (_) {}
  }

  Future<void> setGuestRetentionDays(int days) async {
    final clamped =
        days.clamp(minGuestRetentionDays, maxGuestRetentionDays).toInt();
    _guestRetentionDays = clamped;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kGuestTtlDaysKey, clamped);
    } catch (_) {}
  }

  UserFacialBiometricProfile _emptyFacial(String key, bool guest) {
    final nowUtc = DateTime.now().toUtc();
    return UserFacialBiometricProfile(
      profileKey: key,
      sessions: const <FacialCalibrationSession>[],
      fusedTemplate: null,
      isGuestSession: guest,
      lastActiveAt: nowUtc,
      expiresAt: guest ? nowUtc.add(Duration(days: _guestRetentionDays)) : null,
    );
  }

  UserVocalBiometricProfile _emptyVocal(String key, bool guest) {
    final nowUtc = DateTime.now().toUtc();
    return UserVocalBiometricProfile(
      profileKey: key,
      sessions: const <VocalCalibrationSession>[],
      fusedTemplate: null,
      isGuestSession: guest,
      lastActiveAt: nowUtc,
      expiresAt: guest ? nowUtc.add(Duration(days: _guestRetentionDays)) : null,
    );
  }

  Future<UserFacialBiometricProfile> loadFacialProfile({
    String? profileId,
    String? ownerKey,
    bool? isGuest,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final resolvedKey = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final prefsKey =
        '${guest ? _kGuestFacialPrefix : _kRegisteredFacialPrefix}$resolvedKey';

    if (guest) {
      final expired = await _isGuestExpiredLocally(resolvedKey);
      if (expired) {
        await _purgeSingleLocalGuest(resolvedKey);
        return _emptyFacial(resolvedKey, true);
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = UserFacialBiometricProfile.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (parsed.sessions.isNotEmpty && parsed.fusedTemplate == null) {
            final fused = await BiometricFusionEngine.fuseFacialSessionsAsync(
              parsed.sessions,
            );
            return UserFacialBiometricProfile(
              profileKey: parsed.profileKey,
              sessions: parsed.sessions,
              fusedTemplate: fused,
              isGuestSession: parsed.isGuestSession,
              lastActiveAt: parsed.lastActiveAt,
              expiresAt: parsed.expiresAt,
            );
          }
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('loadFacialProfile local read notice: $e');
    }

    try {
      final client = supabaseOrNull;
      if (client != null) {
        if (guest) {
          final row = await client
              .from('guest_calibration_sessions')
              .select('facial_calibration_v2, expires_at')
              .eq('guest_id', resolvedKey)
              .maybeSingle();
          if (row != null && row['facial_calibration_v2'] is Map) {
            final parsed = UserFacialBiometricProfile.fromJson(
              Map<String, dynamic>.from(row['facial_calibration_v2'] as Map),
            );
            await _writeLocalString(prefsKey, jsonEncode(parsed.toJson()));
            return parsed;
          }
        } else {
          final row = await client
              .from('profiles')
              .select('facial_calibration_v2')
              .eq('id', resolvedKey)
              .maybeSingle();
          if (row != null && row['facial_calibration_v2'] is Map) {
            final parsed = UserFacialBiometricProfile.fromJson(
              Map<String, dynamic>.from(row['facial_calibration_v2'] as Map),
            );
            await _writeLocalString(prefsKey, jsonEncode(parsed.toJson()));
            return parsed;
          }
        }
      }
    } catch (_) {}

    return _emptyFacial(resolvedKey, guest);
  }

  Future<UserVocalBiometricProfile> loadVocalProfile({
    String? profileId,
    String? ownerKey,
    bool? isGuest,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final resolvedKey = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final prefsKey =
        '${guest ? _kGuestVocalPrefix : _kRegisteredVocalPrefix}$resolvedKey';

    if (guest) {
      final expired = await _isGuestExpiredLocally(resolvedKey);
      if (expired) {
        await _purgeSingleLocalGuest(resolvedKey);
        return _emptyVocal(resolvedKey, true);
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = UserVocalBiometricProfile.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (parsed.sessions.isNotEmpty && parsed.fusedTemplate == null) {
            final fused = await BiometricFusionEngine.fuseVocalSessionsAsync(
              parsed.sessions,
            );
            return UserVocalBiometricProfile(
              profileKey: parsed.profileKey,
              sessions: parsed.sessions,
              fusedTemplate: fused,
              isGuestSession: parsed.isGuestSession,
              lastActiveAt: parsed.lastActiveAt,
              expiresAt: parsed.expiresAt,
            );
          }
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('loadVocalProfile local read notice: $e');
    }

    try {
      final client = supabaseOrNull;
      if (client != null) {
        if (guest) {
          final row = await client
              .from('guest_calibration_sessions')
              .select('voice_calibration_v2, expires_at')
              .eq('guest_id', resolvedKey)
              .maybeSingle();
          if (row != null && row['voice_calibration_v2'] is Map) {
            final parsed = UserVocalBiometricProfile.fromJson(
              Map<String, dynamic>.from(row['voice_calibration_v2'] as Map),
            );
            await _writeLocalString(prefsKey, jsonEncode(parsed.toJson()));
            return parsed;
          }
        } else {
          final row = await client
              .from('profiles')
              .select('voice_calibration_v2')
              .eq('id', resolvedKey)
              .maybeSingle();
          if (row != null && row['voice_calibration_v2'] is Map) {
            final parsed = UserVocalBiometricProfile.fromJson(
              Map<String, dynamic>.from(row['voice_calibration_v2'] as Map),
            );
            await _writeLocalString(prefsKey, jsonEncode(parsed.toJson()));
            return parsed;
          }
        }
      }
    } catch (_) {}

    return _emptyVocal(resolvedKey, guest);
  }

  /// Adds or replaces a facial calibration slot (`replaceSlotPosition` is 0-based `0..2`),
  /// recomputes the inverse-variance fused super-template on a background Isolate,
  /// persists locally + Supabase, and mirrors legacy `NeutralFaceBaselineStore`.
  Future<UserFacialBiometricProfile> saveFacialCalibrationSlot({
    required FacialCalibrationSession session,
    int? replaceSlotPosition,
    String? profileId,
    String? ownerKey,
    bool? isGuest,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final resolvedKey = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final existing = await loadFacialProfile(
      profileId: resolvedKey,
      ownerKey: resolvedKey,
      isGuest: guest,
    );

    final updatedSessions = List<FacialCalibrationSession>.from(existing.sessions);
    if (replaceSlotPosition != null &&
        replaceSlotPosition >= 0 &&
        replaceSlotPosition < updatedSessions.length) {
      updatedSessions[replaceSlotPosition] = session;
    } else if (updatedSessions.length < UserFacialBiometricProfile.maxSlots) {
      updatedSessions.add(session);
    } else {
      updatedSessions[UserFacialBiometricProfile.maxSlots - 1] = session;
    }
    final trimmed =
        updatedSessions.take(UserFacialBiometricProfile.maxSlots).toList();

    final fused = await BiometricFusionEngine.fuseFacialSessionsAsync(trimmed);
    final nowUtc = DateTime.now().toUtc();
    final saved = UserFacialBiometricProfile(
      profileKey: resolvedKey,
      sessions: trimmed,
      fusedTemplate: fused,
      isGuestSession: guest,
      lastActiveAt: nowUtc,
      expiresAt: guest ? nowUtc.add(Duration(days: _guestRetentionDays)) : null,
    );

    await _persistFacialProfile(saved);
    if (fused != null) {
      final legacyMirrorKey =
          (guest && !resolvedKey.toLowerCase().startsWith('guest_'))
              ? 'guest_$resolvedKey'
              : resolvedKey;
      await NeutralFaceBaselineStore.saveForProfile(
        legacyMirrorKey,
        fused.toLegacyNeutralFaceBaseline(),
      );
      unawaited(
        submitAnonymizedCalibrationMetrics(
          facialTemplate: fused,
          vocalTemplate: _activeVocalProfile?.fusedTemplate,
        ),
      );
    }

    if (resolvedKey == resolveActiveOwnerKey()) {
      _activeFacialProfile = saved;
      notifyListeners();
    }
    return saved;
  }

  Future<UserFacialBiometricProfile> deleteFacialCalibrationSlot({
    required int slotPosition,
    String? profileId,
    String? ownerKey,
    bool? isGuest,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final resolvedKey = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final existing = await loadFacialProfile(
      profileId: resolvedKey,
      ownerKey: resolvedKey,
      isGuest: guest,
    );
    final remaining = List<FacialCalibrationSession>.from(existing.sessions);
    if (slotPosition >= 0 && slotPosition < remaining.length) {
      remaining.removeAt(slotPosition);
    }
    final fused = await BiometricFusionEngine.fuseFacialSessionsAsync(remaining);
    final nowUtc = DateTime.now().toUtc();
    final saved = UserFacialBiometricProfile(
      profileKey: resolvedKey,
      sessions: remaining,
      fusedTemplate: fused,
      isGuestSession: guest,
      lastActiveAt: nowUtc,
      expiresAt: guest ? nowUtc.add(Duration(days: _guestRetentionDays)) : null,
    );

    await _persistFacialProfile(saved);
    final legacyMirrorKey =
        (guest && !resolvedKey.toLowerCase().startsWith('guest_'))
            ? 'guest_$resolvedKey'
            : resolvedKey;
    if (fused != null) {
      await NeutralFaceBaselineStore.saveForProfile(
        legacyMirrorKey,
        fused.toLegacyNeutralFaceBaseline(),
      );
    } else {
      await NeutralFaceBaselineStore.clearForProfile(legacyMirrorKey);
    }
    if (resolvedKey == resolveActiveOwnerKey()) {
      _activeFacialProfile = saved;
      notifyListeners();
    }
    return saved;
  }

  /// Adds or replaces a forensic vocal calibration slot (`replaceSlotPosition` is 0-based `0..2`),
  /// immediately recomputes the inverse-variance fused super-template on a background Isolate,
  /// persists locally + Supabase, and mirrors legacy `VoiceBaselineStore`.
  Future<UserVocalBiometricProfile> saveVocalCalibrationSlot({
    required VocalCalibrationSession session,
    int? replaceSlotPosition,
    String? profileId,
    String? ownerKey,
    bool? isGuest,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final resolvedKey = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final existing = await loadVocalProfile(
      profileId: resolvedKey,
      ownerKey: resolvedKey,
      isGuest: guest,
    );

    final updatedSessions = List<VocalCalibrationSession>.from(existing.sessions);
    if (replaceSlotPosition != null &&
        replaceSlotPosition >= 0 &&
        replaceSlotPosition < updatedSessions.length) {
      updatedSessions[replaceSlotPosition] = session;
    } else if (updatedSessions.length < UserVocalBiometricProfile.maxSlots) {
      updatedSessions.add(session);
    } else {
      updatedSessions[UserVocalBiometricProfile.maxSlots - 1] = session;
    }
    final trimmed =
        updatedSessions.take(UserVocalBiometricProfile.maxSlots).toList();

    final fused = await BiometricFusionEngine.fuseVocalSessionsAsync(trimmed);
    final nowUtc = DateTime.now().toUtc();
    final saved = UserVocalBiometricProfile(
      profileKey: resolvedKey,
      sessions: trimmed,
      fusedTemplate: fused,
      isGuestSession: guest,
      lastActiveAt: nowUtc,
      expiresAt: guest ? nowUtc.add(Duration(days: _guestRetentionDays)) : null,
    );

    await _persistVocalProfile(saved);
    if (fused != null) {
      final legacyMirrorKey =
          (guest && !resolvedKey.toLowerCase().startsWith('guest_'))
              ? 'guest_$resolvedKey'
              : resolvedKey;
      await VoiceBaselineStore.saveForProfile(
        legacyMirrorKey,
        fused.toLegacyVoiceBaseline(),
      );
      unawaited(
        submitAnonymizedCalibrationMetrics(
          facialTemplate: _activeFacialProfile?.fusedTemplate,
          vocalTemplate: fused,
        ),
      );
    }

    if (resolvedKey == resolveActiveOwnerKey()) {
      _activeVocalProfile = saved;
      notifyListeners();
    }
    return saved;
  }

  Future<UserVocalBiometricProfile> deleteVocalCalibrationSlot({
    required int slotPosition,
    String? profileId,
    String? ownerKey,
    bool? isGuest,
  }) async {
    final String? effectiveProfileId =
        (profileId != null && profileId.trim().isNotEmpty)
            ? profileId
            : ownerKey;
    final resolvedKey = resolveActiveOwnerKey(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final guest = isCurrentActorGuest(
      explicitProfileId: effectiveProfileId,
      isGuestOverride: isGuest,
    );
    final existing = await loadVocalProfile(
      profileId: resolvedKey,
      ownerKey: resolvedKey,
      isGuest: guest,
    );
    final remaining = List<VocalCalibrationSession>.from(existing.sessions);
    if (slotPosition >= 0 && slotPosition < remaining.length) {
      remaining.removeAt(slotPosition);
    }
    final fused = await BiometricFusionEngine.fuseVocalSessionsAsync(remaining);
    final nowUtc = DateTime.now().toUtc();
    final saved = UserVocalBiometricProfile(
      profileKey: resolvedKey,
      sessions: remaining,
      fusedTemplate: fused,
      isGuestSession: guest,
      lastActiveAt: nowUtc,
      expiresAt: guest ? nowUtc.add(Duration(days: _guestRetentionDays)) : null,
    );

    await _persistVocalProfile(saved);
    final legacyMirrorKey =
        (guest && !resolvedKey.toLowerCase().startsWith('guest_'))
            ? 'guest_$resolvedKey'
            : resolvedKey;
    if (fused != null) {
      await VoiceBaselineStore.saveForProfile(
        legacyMirrorKey,
        fused.toLegacyVoiceBaseline(),
      );
    } else {
      await VoiceBaselineStore.purgeForProfile(legacyMirrorKey);
    }

    if (resolvedKey == resolveActiveOwnerKey()) {
      _activeVocalProfile = saved;
      notifyListeners();
    }
    return saved;
  }

  Future<void> _persistFacialProfile(UserFacialBiometricProfile profile) async {
    final prefsKey =
        '${profile.isGuestSession ? _kGuestFacialPrefix : _kRegisteredFacialPrefix}${profile.profileKey}';
    await _writeLocalString(prefsKey, jsonEncode(profile.toJson()));

    if (profile.isGuestSession) {
      await touchGuestActivity(profile.profileKey);
    }

    try {
      final client = supabaseOrNull;
      if (client == null) return;
      if (profile.isGuestSession) {
        final nowUtc = DateTime.now().toUtc();
        final expiresAt = nowUtc.add(Duration(days: _guestRetentionDays));
        await client.from('guest_calibration_sessions').upsert(
          <String, dynamic>{
            'guest_id': profile.profileKey,
            'facial_calibration_v2': profile.toJson(),
            'last_active_at': nowUtc.toIso8601String(),
            'expires_at': expiresAt.toIso8601String(),
          },
          onConflict: 'guest_id',
        );
      } else {
        await client.from('profiles').update(<String, dynamic>{
          'facial_calibration_v2': profile.toJson(),
        }).eq('id', profile.profileKey);
      }
    } catch (e) {
      debugPrint('Facial calibration v2 cloud sync notice: $e');
    }
  }

  Future<void> _persistVocalProfile(UserVocalBiometricProfile profile) async {
    final prefsKey =
        '${profile.isGuestSession ? _kGuestVocalPrefix : _kRegisteredVocalPrefix}${profile.profileKey}';
    await _writeLocalString(prefsKey, jsonEncode(profile.toJson()));

    if (profile.isGuestSession) {
      await touchGuestActivity(profile.profileKey);
    }

    try {
      final client = supabaseOrNull;
      if (client == null) return;
      if (profile.isGuestSession) {
        final nowUtc = DateTime.now().toUtc();
        final expiresAt = nowUtc.add(Duration(days: _guestRetentionDays));
        await client.from('guest_calibration_sessions').upsert(
          <String, dynamic>{
            'guest_id': profile.profileKey,
            'voice_calibration_v2': profile.toJson(),
            'last_active_at': nowUtc.toIso8601String(),
            'expires_at': expiresAt.toIso8601String(),
          },
          onConflict: 'guest_id',
        );
      } else {
        await client.from('profiles').update(<String, dynamic>{
          'voice_calibration_v2': profile.toJson(),
        }).eq('id', profile.profileKey);
      }
    } catch (e) {
      debugPrint('Vocal calibration v2 cloud sync notice: $e');
    }
  }

  Future<void> touchGuestActivity(String guestId) async {
    final safeId = _sanitizeKey(guestId);
    final nowUtc = DateTime.now().toUtc();
    final expiresUtc = nowUtc.add(Duration(days: _guestRetentionDays));
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = _readGuestMetaIndex(prefs);
      index[safeId] = <String, dynamic>{
        'last_active_at': nowUtc.toIso8601String(),
        'expires_at': expiresUtc.toIso8601String(),
      };
      await prefs.setString(_kGuestMetaIndexKey, jsonEncode(index));
    } catch (_) {}

    try {
      final client = supabaseOrNull;
      if (client != null) {
        await client.from('guest_calibration_sessions').update(<String, dynamic>{
          'last_active_at': nowUtc.toIso8601String(),
          'expires_at': expiresUtc.toIso8601String(),
        }).eq('guest_id', safeId);
      }
    } catch (_) {}
  }

  Future<int> purgeExpiredGuestSessions() async {
    int localPurged = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = _readGuestMetaIndex(prefs);
      final nowUtc = DateTime.now().toUtc();
      final expiredKeys = <String>[];
      index.forEach((guestId, rawMeta) {
        if (rawMeta is Map) {
          final exp = DateTime.tryParse('${rawMeta['expires_at'] ?? ''}');
          if (exp != null && !exp.isAfter(nowUtc)) {
            expiredKeys.add(guestId);
          }
        }
      });
      for (final guestId in expiredKeys) {
        await prefs.remove('$_kGuestFacialPrefix$guestId');
        await prefs.remove('$_kGuestVocalPrefix$guestId');
        await NeutralFaceBaselineStore.clearForProfile(guestId);
        await VoiceBaselineStore.purgeForProfile(guestId);
        index.remove(guestId);
        localPurged += 1;
      }
      if (expiredKeys.isNotEmpty) {
        await prefs.setString(_kGuestMetaIndexKey, jsonEncode(index));
      }
    } catch (_) {}

    int remotePurged = 0;
    try {
      final client = supabaseOrNull;
      if (client != null) {
        final res = await client.rpc('purge_expired_guest_calibrations');
        if (res is num) {
          remotePurged = res.toInt();
        }
      }
    } catch (_) {}

    return localPurged + remotePurged;
  }

  Future<void> migrateGuestToRegisteredProfile({
    required String guestId,
    required String registeredProfileId,
  }) async {
    final safeGuest = _sanitizeKey(guestId);
    final safeReg = _sanitizeKey(registeredProfileId);
    if (safeGuest == safeReg || safeReg.isEmpty) return;

    final guestFacial = await loadFacialProfile(
      ownerKey: safeGuest,
      isGuest: true,
    );
    final guestVocal = await loadVocalProfile(
      ownerKey: safeGuest,
      isGuest: true,
    );
    final nowUtc = DateTime.now().toUtc();

    if (guestFacial.sessions.isNotEmpty) {
      final regFacial = await loadFacialProfile(
        ownerKey: safeReg,
        isGuest: false,
      );
      if (regFacial.sessions.isEmpty) {
        final migratedFacial = UserFacialBiometricProfile(
          profileKey: safeReg,
          sessions: guestFacial.sessions,
          fusedTemplate: guestFacial.fusedTemplate,
          isGuestSession: false,
          lastActiveAt: nowUtc,
          expiresAt: null,
        );
        await _persistFacialProfile(migratedFacial);
        if (migratedFacial.fusedTemplate != null) {
          await NeutralFaceBaselineStore.saveForProfile(
            safeReg,
            migratedFacial.fusedTemplate!.toLegacyNeutralFaceBaseline(),
          );
        }
      }
    }

    if (guestVocal.sessions.isNotEmpty) {
      final regVocal = await loadVocalProfile(
        ownerKey: safeReg,
        isGuest: false,
      );
      if (regVocal.sessions.isEmpty) {
        final migratedVocal = UserVocalBiometricProfile(
          profileKey: safeReg,
          sessions: guestVocal.sessions,
          fusedTemplate: guestVocal.fusedTemplate,
          isGuestSession: false,
          lastActiveAt: nowUtc,
          expiresAt: null,
        );
        await _persistVocalProfile(migratedVocal);
        if (migratedVocal.fusedTemplate != null) {
          await VoiceBaselineStore.saveForProfile(
            safeReg,
            migratedVocal.fusedTemplate!.toLegacyVoiceBaseline(),
          );
        }
      }
    }

    await _purgeSingleLocalGuest(safeGuest);
    try {
      final client = supabaseOrNull;
      if (client != null) {
        await client
            .from('guest_calibration_sessions')
            .delete()
            .eq('guest_id', safeGuest);
      }
    } catch (_) {}

    await refreshActiveActorProfiles(
      explicitProfileId: safeReg,
      isGuestOverride: false,
    );
  }

  Future<void> purgeAllForProfile(String profileId) async {
    final safeKey = _sanitizeKey(profileId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_kRegisteredFacialPrefix$safeKey');
      await prefs.remove('$_kRegisteredVocalPrefix$safeKey');
      await prefs.remove('$_kGuestFacialPrefix$safeKey');
      await prefs.remove('$_kGuestVocalPrefix$safeKey');
    } catch (_) {}
    await NeutralFaceBaselineStore.clearForProfile(safeKey);
    await VoiceBaselineStore.purgeForProfile(safeKey);
    if (safeKey == resolveActiveOwnerKey()) {
      _activeFacialProfile = null;
      _activeVocalProfile = null;
      notifyListeners();
    }
  }

  Future<GlobalActingNormsSnapshot> refreshGlobalActingNorms() async {
    try {
      final client = supabaseOrNull;
      if (client != null) {
        final res = await client.rpc('get_global_acting_norms');
        if (res is Map) {
          final parsed = GlobalActingNormsSnapshot.fromJson(
            Map<String, dynamic>.from(res),
          );
          _cachedGlobalNorms = parsed;
          await _writeLocalString(
            _kCachedGlobalNormsKey,
            jsonEncode(parsed.toJson()),
          );
          notifyListeners();
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('refreshGlobalActingNorms notice: $e');
    }
    return _cachedGlobalNorms;
  }

  /// Submits a STRICTLY ANONYMIZED numeric feature vector (ZERO PII: no userId,
  /// no handle, no email, no deviceId, no audio/video) to `public.biometric_normative_corpus`
  /// when the user has opted in to Collective AI Learning (default ON).
  Future<void> submitAnonymizedCalibrationMetrics({
    FusedFacialSuperTemplate? facialTemplate,
    FusedVocalSuperTemplate? vocalTemplate,
    PoseCompensatedFacialZScores? liveFacialZ,
    ForensicVocalZScores? liveVocalZ,
    double? mahalanobisFacialOverride,
    double? mahalanobisVocalOverride,
    String sceneGenre = 'general',
    double? aiOverallScore,
  }) async {
    if (!_contributeAnonymizedBiometrics) return;
    if (facialTemplate == null && vocalTemplate == null) return;

    final client = supabaseOrNull;
    if (client == null) return;

    final safeGenre = sceneGenre
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_\s-]'), '')
        .split(' ')
        .take(3)
        .join('_');

    final double? f0RangeSt = vocalTemplate == null
        ? null
        : (12.0 *
                (math.log(
                      math.max(80.0, vocalTemplate.peakF0Hz.mean) /
                          math.max(65.0, vocalTemplate.f0MeanHz.mean),
                    ) /
                    math.ln2))
            .clamp(0.0, 28.0)
            .toDouble();

    final double? duchennePeakDelta = facialTemplate == null
        ? null
        : (facialTemplate.duchennePeakSmile - facialTemplate.smileProb.mean)
            .clamp(0.0, 1.0)
            .toDouble();

    final double? browRange = facialTemplate == null
        ? null
        : (facialTemplate.shockBrowLiftMax - facialTemplate.angerBrowFurrowMin)
            .clamp(0.0, 0.75)
            .toDouble();

    final double? jawRange = facialTemplate == null
        ? null
        : (facialTemplate.maxMouthApertureNorm -
                facialTemplate.mouthApertureNorm.mean)
            .clamp(0.0, 1.0)
            .toDouble();

    final payload = <String, dynamic>{
      'voice_register_bucket': vocalTemplate?.voiceRegisterBucket ?? 'mid',
      'scene_genre': safeGenre.isEmpty ? 'general' : safeGenre,
      'ambient_noise_floor_db': vocalTemplate?.noiseFloorDbfs.mean,
      'conversational_f0_hz': vocalTemplate?.f0MeanHz.mean,
      'f0_dynamic_range_semitones': f0RangeSt,
      'vocal_dynamic_range_db': vocalTemplate?.personalDynamicRangeDb.mean,
      'jitter_local_pct': vocalTemplate?.jitterLocalPct.mean,
      'shimmer_local_pct': vocalTemplate?.shimmerLocalPct.mean,
      'hnr_db': vocalTemplate?.hnrMeanDb.mean,
      'speech_rate_sps': vocalTemplate?.speechRateSyllablesPerSec.mean,
      'duchenne_peak_delta': duchennePeakDelta,
      'brow_furrow_range': browRange,
      'jaw_aperture_range': jawRange,
      'blink_rate_per_min': facialTemplate?.restingBlinksPerMin,
      'mahalanobis_affective_distance':
          liveFacialZ?.mahalanobisAffectiveDistance ?? mahalanobisFacialOverride,
      'mahalanobis_vocal_distance':
          liveVocalZ?.mahalanobisVocalDistance ?? mahalanobisVocalOverride,
      'ai_overall_score': aiOverallScore?.clamp(0.0, 100.0).toDouble(),
    };

    try {
      await client.from('biometric_normative_corpus').insert(payload);
    } catch (e) {
      debugPrint('Anonymized normative corpus insert notice: $e');
    }
  }

  Future<bool> _isGuestExpiredLocally(String guestId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = _readGuestMetaIndex(prefs);
      final meta = index[guestId];
      if (meta is Map) {
        final exp = DateTime.tryParse('${meta['expires_at'] ?? ''}');
        if (exp != null && !exp.isAfter(DateTime.now().toUtc())) {
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<void> _purgeSingleLocalGuest(String guestId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_kGuestFacialPrefix$guestId');
      await prefs.remove('$_kGuestVocalPrefix$guestId');
      final index = _readGuestMetaIndex(prefs);
      index.remove(guestId);
      await prefs.setString(_kGuestMetaIndexKey, jsonEncode(index));
    } catch (_) {}
  }

  Map<String, dynamic> _readGuestMetaIndex(SharedPreferences prefs) {
    final raw = prefs.getString(_kGuestMetaIndexKey);
    if (raw == null || raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> _writeLocalString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {}
  }
}
