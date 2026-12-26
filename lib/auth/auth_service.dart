import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';
import '../biometrics/calibration_persistence_service.dart';
import '../camera/voice_teleprompter_aligner.dart';

/// Immutable snapshot of an actor's persistent profile, Red Carpet
/// questionnaire answers, 18+ age-gate birth year, Acting DNA, and AI Token balance.
class ActorProfileState {
  final String userId;
  final String email;
  final String username;
  final int birthYear;
  final List<String> favoriteEras;
  final List<String> actingStrengths;
  final int aiTokenBalance;
  final List<String> unlockedScenePacks;
  final bool onboardingCompleted;
  final String avatarArchetypeId;
  final String castingTrack;
  final bool telemetryOptIn;
  final String regionalDialect;
  final double vocalProjectionDb;
  final String physicalStyle;
  final int careerXp;
  final Map<String, dynamic>? facialBaseline;
  final Map<String, dynamic>? voiceBaseline;
  final Map<String, dynamic>? storyProgress;
  final Map<String, dynamic> characterUpgrades;
  final DateTime updatedAt;

  const ActorProfileState({
    required this.userId,
    required this.email,
    required this.username,
    required this.birthYear,
    required this.favoriteEras,
    required this.actingStrengths,
    required this.aiTokenBalance,
    required this.unlockedScenePacks,
    required this.onboardingCompleted,
    this.avatarArchetypeId = 'the_method_actor',
    this.castingTrack = 'track_a_star',
    this.telemetryOptIn = true,
    this.regionalDialect = 'Hollywood Standard',
    this.vocalProjectionDb = -18.5,
    this.physicalStyle = 'High-Contrast Method',
    this.careerXp = 1250,
    this.facialBaseline,
    this.voiceBaseline,
    this.storyProgress,
    this.characterUpgrades = const <String, dynamic>{},
    required this.updatedAt,
  });

  /// Computes whether the actor meets the 18+ threshold for the Late-Night vault.
  bool get is18PlusVerified => (DateTime.now().year - birthYear) >= 18;

  String get careerRankBadge {
    if (careerXp >= 5000) return 'ACADEMY LEGEND';
    if (careerXp >= 2500) return 'HEADLINER STAR';
    if (careerXp >= 1000) return 'RISING LEAD';
    return 'STUDIO NEWCOMER';
  }

  ActorProfileState copyWith({
    String? userId,
    String? email,
    String? username,
    int? birthYear,
    List<String>? favoriteEras,
    List<String>? actingStrengths,
    int? aiTokenBalance,
    List<String>? unlockedScenePacks,
    bool? onboardingCompleted,
    String? avatarArchetypeId,
    String? castingTrack,
    bool? telemetryOptIn,
    String? regionalDialect,
    double? vocalProjectionDb,
    String? physicalStyle,
    int? careerXp,
    Map<String, dynamic>? facialBaseline,
    Map<String, dynamic>? voiceBaseline,
    Map<String, dynamic>? storyProgress,
    Map<String, dynamic>? characterUpgrades,
    DateTime? updatedAt,
  }) {
    return ActorProfileState(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      username: username ?? this.username,
      birthYear: birthYear ?? this.birthYear,
      favoriteEras: favoriteEras ?? this.favoriteEras,
      actingStrengths: actingStrengths ?? this.actingStrengths,
      aiTokenBalance: aiTokenBalance ?? this.aiTokenBalance,
      unlockedScenePacks: unlockedScenePacks ?? this.unlockedScenePacks,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      avatarArchetypeId: avatarArchetypeId ?? this.avatarArchetypeId,
      castingTrack: castingTrack ?? this.castingTrack,
      telemetryOptIn: telemetryOptIn ?? this.telemetryOptIn,
      regionalDialect: regionalDialect ?? this.regionalDialect,
      vocalProjectionDb: vocalProjectionDb ?? this.vocalProjectionDb,
      physicalStyle: physicalStyle ?? this.physicalStyle,
      careerXp: careerXp ?? this.careerXp,
      facialBaseline: facialBaseline ?? this.facialBaseline,
      voiceBaseline: voiceBaseline ?? this.voiceBaseline,
      storyProgress: storyProgress ?? this.storyProgress,
      characterUpgrades: characterUpgrades ?? this.characterUpgrades,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': userId,
      'email': email,
      'username': username,
      'birth_year': birthYear,
      'favorite_eras': favoriteEras,
      'acting_strengths': actingStrengths,
      'ai_token_balance': aiTokenBalance,
      'unlocked_scene_packs': unlockedScenePacks,
      'onboarding_completed': onboardingCompleted,
      'avatar_archetype': avatarArchetypeId,
      'casting_track': castingTrack,
      'telemetry_opt_in': telemetryOptIn,
      'regional_dialect': regionalDialect,
      'vocal_projection_db': vocalProjectionDb,
      'physical_style': physicalStyle,
      'career_xp': careerXp,
      if (facialBaseline != null) 'facial_baseline': facialBaseline,
      if (voiceBaseline != null) 'voice_baseline': voiceBaseline,
      if (storyProgress != null) 'story_progress': storyProgress,
      if (characterUpgrades.isNotEmpty) 'character_upgrades': characterUpgrades,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory ActorProfileState.fromJson(Map<String, dynamic> json) {
    List<String> parseStringList(dynamic raw, List<String> fallback) {
      if (raw is List) {
        return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
      if (raw is String && raw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            return decoded
                .map((e) => e.toString())
                .where((s) => s.isNotEmpty)
                .toList();
          }
        } catch (_) {
          return raw
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
        }
      }
      return fallback;
    }

    final parsedBirthYear = json['birth_year'] is int
        ? json['birth_year'] as int
        : int.tryParse('${json['birth_year'] ?? ''}') ?? 1998;

    final parsedTokens = json['ai_token_balance'] is int
        ? json['ai_token_balance'] as int
        : int.tryParse('${json['ai_token_balance'] ?? ''}') ?? 50;

    final parsedVocalDb = (json['vocal_projection_db'] as num?)?.toDouble() ??
        double.tryParse('${json['vocal_projection_db'] ?? ''}') ??
        -18.5;

    final parsedCareerXp = json['career_xp'] is int
        ? json['career_xp'] as int
        : int.tryParse('${json['career_xp'] ?? ''}') ?? 1250;

    return ActorProfileState(
      userId: (json['id'] ?? json['user_id'] ?? 'local-s26-actor').toString(),
      email: (json['email'] ?? '').toString(),
      username: (json['username'] ?? 'StageStar').toString(),
      birthYear: parsedBirthYear.clamp(1900, DateTime.now().year),
      favoriteEras: parseStringList(
        json['favorite_eras'],
        const <String>['1970–1999', '2000–2026'],
      ),
      actingStrengths: parseStringList(
        json['acting_strengths'],
        const <String>['Method Drama', 'Improv Comedy'],
      ),
      aiTokenBalance: parsedTokens < 0 ? 0 : parsedTokens,
      unlockedScenePacks: parseStringList(
        json['unlocked_scene_packs'],
        const <String>[],
      ),
      onboardingCompleted: json['onboarding_completed'] == true,
      avatarArchetypeId: (json['avatar_archetype'] ??
              json['avatarArchetypeId'] ??
              'the_method_actor')
          .toString(),
      castingTrack:
          (json['casting_track'] ?? json['castingTrack'] ?? 'track_a_star')
              .toString(),
      telemetryOptIn: json['telemetry_opt_in'] != false,
      regionalDialect:
          (json['regional_dialect'] ?? 'Hollywood Standard').toString(),
      vocalProjectionDb: parsedVocalDb.clamp(-60.0, 0.0),
      physicalStyle:
          (json['physical_style'] ?? 'High-Contrast Method').toString(),
      careerXp: parsedCareerXp < 0 ? 0 : parsedCareerXp,
      facialBaseline: json['facial_baseline'] is Map
          ? Map<String, dynamic>.from(json['facial_baseline'] as Map)
          : (json['facialBaseline'] is Map
              ? Map<String, dynamic>.from(json['facialBaseline'] as Map)
              : null),
      voiceBaseline: json['voice_baseline'] is Map
          ? Map<String, dynamic>.from(json['voice_baseline'] as Map)
          : (json['voiceBaseline'] is Map
              ? Map<String, dynamic>.from(json['voiceBaseline'] as Map)
              : null),
      storyProgress: json['story_progress'] is Map
          ? Map<String, dynamic>.from(json['story_progress'] as Map)
          : (json['storyProgress'] is Map
              ? Map<String, dynamic>.from(json['storyProgress'] as Map)
              : null),
      characterUpgrades: json['character_upgrades'] is Map
          ? Map<String, dynamic>.from(json['character_upgrades'] as Map)
          : (json['characterUpgrades'] is Map
              ? Map<String, dynamic>.from(json['characterUpgrades'] as Map)
              : const <String, dynamic>{}),
      updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}') ??
          DateTime.now().toUtc(),
    );
  }

  String get displayName => username.trim().isNotEmpty ? username : 'StageStar';
  int get aiTokens => aiTokenBalance;
  String get avatarId => avatarArchetypeId;
  String get stageHandle => username;
  String get profileId =>
      userId.trim().isNotEmpty ? userId.trim() : AuthService.instance.activeProfileId;
}

/// Global authentication, multi-profile switcher, and persistent profile state manager.
class AuthService extends ChangeNotifier {
  AuthService._internal();

  static final AuthService instance = AuthService._internal();

  static const String _kLocalProfilePrefix = 'act_like_it_profile_v1_';
  static const String _kLastActiveUserIdKey = 'act_like_it_last_user_id_v1';
  static const String _kSavedProfilesRegistryKey = 'saved_actor_profiles_v1';
  static const String _kTelemetricsTokensPrefsKey =
      'act_like_it_telemetrics_tokens_v1';
  static const String _kSelectedAvatarPrefsKey =
      'act_like_it_selected_avatar_v1';
  static const String _kIsFounderAdminPrefsKey =
      'act_like_it_is_founder_admin_v1';
  static const String _kFounderSessionTokenPrefsKey =
      'act_like_it_founder_session_token_v1';
  static const String _kFounderSessionExpiresPrefsKey =
      'act_like_it_founder_session_expires_v1';
  static const String _kAdminSimulatePaywallPrefsKey =
      'act_like_it_admin_simulate_paywall_v1';
  static const String _kIsVipTesterPrefsKey = 'act_like_it_is_vip_tester_v1';
  static const String _kVipTesterSlotPrefsKey = 'act_like_it_vip_tester_slot_v1';
  static const String _kVipTesterUserPrefsKey = 'act_like_it_vip_tester_user_v1';
  static const String _kVipTesterLabelPrefsKey =
      'act_like_it_vip_tester_label_v1';
  static const String _kPromoVipActivePrefsKey =
      'act_like_it_promo_vip_active_v1';
  static const String _kVipPlanTypePrefsKey = 'act_like_it_vip_plan_type_v1';
  static const String _kLifetimePassPrefsKey = 'act_like_it_lifetime_pass_v1';
  static const String _kWatermarkFreePrefsKey =
      'act_like_it_watermark_free_v1';
  static const int kDefaultStarterAiTokens = 50;
  static const int kFounderInfiniteTokenDisplay = 999999;

  ActorProfileState? _currentProfile;
  String _cachedSelectedAvatarId = 'the_method_actor';
  final List<ActorProfileState> _savedProfiles = <ActorProfileState>[];
  bool _isLoading = false;
  bool _isFounderAdmin = false;
  String? _founderSessionToken;
  DateTime? _founderSessionExpiresAt;
  bool _adminSimulatePaywall = false;
  bool _isVipTesterBypass = false;
  int? _vipTesterSlotNumber;
  String _vipTesterUsername = '';
  String _vipTesterLabel = '';
  bool _promoVipActive = false;
  String _vipPlanType = 'free';
  bool _lifetimePass = false;
  bool _watermarkFreeEntitlement = false;
  String? _lastError;
  DateTime? _signedInAt;
  String? _forcedSignOutNotice;
  Timer? _forceLogoutPollTimer;
  RealtimeChannel? _forceLogoutChannel;
  StreamSubscription<AuthState>? _authSubscription;

  ActorProfileState? get currentProfile => _currentProfile;
  String get activeProfileId => _currentProfile?.userId.trim() ?? '';
  String get currentUserAvatar =>
      (_currentProfile?.avatarArchetypeId.trim().isNotEmpty == true)
          ? _currentProfile!.avatarArchetypeId.trim()
          : _cachedSelectedAvatarId;
  List<ActorProfileState> get savedProfiles =>
      List<ActorProfileState>.unmodifiable(_savedProfiles);
  bool get isLoading => _isLoading;
  String? get lastError => _lastError;
  String? get forcedSignOutNotice => _forcedSignOutNotice;
  bool get isAuthenticated => _currentProfile != null;

  /// Backward-compatible read-only sign-in status getter: true whenever an
  /// active registered, Founder, VIP tester, or guest session is loaded.
  bool get isSignedIn {
    if (_currentProfile != null || _isFounderAdmin || _isVipTesterBypass) {
      return true;
    }
    if (AppConfig.hasCloudSupabase) {
      try {
        if (Supabase.instance.client.auth.currentSession != null ||
            Supabase.instance.client.auth.currentUser != null) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  /// Backward-compatible active handle / stage name getter (non-nullable).
  String get currentUsername {
    final String profileHandle = _currentProfile?.username.trim() ?? '';
    if (profileHandle.isNotEmpty) return profileHandle;
    if (_isVipTesterBypass && _vipTesterUsername.trim().isNotEmpty) {
      return _vipTesterUsername.trim();
    }
    if (_isFounderAdmin) {
      return 'founder88';
    }
    if (AppConfig.hasCloudSupabase) {
      try {
        final user = Supabase.instance.client.auth.currentUser;
        final dynamic metaName =
            user?.userMetadata?['username'] ?? user?.userMetadata?['full_name'];
        if (metaName is String && metaName.trim().isNotEmpty) {
          return metaName.trim();
        }
        final String emailPrefix = (user?.email ?? '').split('@').first.trim();
        if (emailPrefix.isNotEmpty) return emailPrefix;
      } catch (_) {}
    }
    return '';
  }

  /// True when the active session is a Track B / VIP Guest or anonymous local
  /// guest session; false for authenticated Supabase users, Founder Tech-Staff,
  /// and the 12 Hidden VIP Testers.
  bool get isGuest {
    if (_isFounderAdmin || _isVipTesterBypass) return false;
    final profile = _currentProfile;
    if (profile == null) return true;
    final track = profile.castingTrack.trim().toLowerCase();
    final uid = profile.userId.trim().toLowerCase();
    if (track == 'founder_tech_staff' ||
        track.startsWith('vip_tester_') ||
        uid.startsWith('viptester_')) {
      return false;
    }
    if (track == 'track_b_backstage' ||
        track.contains('guest') ||
        uid.startsWith('guest_') ||
        uid.startsWith('couch_') ||
        uid.startsWith('anon_')) {
      return true;
    }
    if (AppConfig.hasCloudSupabase) {
      try {
        if (Supabase.instance.client.auth.currentUser != null) {
          return false;
        }
      } catch (_) {}
    }
    return false;
  }

  bool get isFounderAdmin => _isFounderAdmin;
  String? get founderSessionToken => _founderSessionToken;
  DateTime? get founderSessionExpiresAt => _founderSessionExpiresAt;
  bool get hasValidFounderServerSession =>
      _isFounderAdmin &&
      _founderSessionToken != null &&
      _founderSessionToken!.isNotEmpty &&
      (_founderSessionExpiresAt == null ||
          _founderSessionExpiresAt!.isAfter(DateTime.now().toUtc()));

  static bool isFounderSessionError(Object? error) {
    final msg = (error ?? '').toString().toUpperCase();
    return msg.contains('UNAUTHORIZED_FOUNDER_SESSION') ||
        msg.contains('42501');
  }

  Future<void> clearExpiredFounderServerSession() async {
    _founderSessionToken = null;
    _founderSessionExpiresAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kFounderSessionTokenPrefsKey);
      await prefs.remove(_kFounderSessionExpiresPrefsKey);
    } catch (_) {}
    notifyListeners();
  }

  String? consumeForcedSignOutNotice() {
    final msg = _forcedSignOutNotice;
    _forcedSignOutNotice = null;
    return msg;
  }
  bool get adminSimulatePaywall => _adminSimulatePaywall;
  bool get simulateStandardPaywall => _adminSimulatePaywall;
  bool get isGodModeActive => _isFounderAdmin && !_adminSimulatePaywall;
  bool get isVipTesterBypass => _isVipTesterBypass;
  bool get isVipTester => _isVipTesterBypass;
  int? get vipTesterSlotNumber => _vipTesterSlotNumber;
  String get vipTesterLabel => _vipTesterLabel;
  bool get isPromoVipActive => _promoVipActive || _lifetimePass;
  String get vipPlanType => _vipPlanType;
  bool get isLifetimePassActive => _lifetimePass;

  /// Unified paywall bypass flag: true for Founder Tech-Staff (unless simulating
  /// standard paywall) OR any of the 12 server-verified Hidden VIP Testers.
  bool get hasFullPaywallBypass =>
      (_isFounderAdmin && !_adminSimulatePaywall) || _isVipTesterBypass;

  String get membershipStatusBadge {
    if (isGodModeActive) return 'FOUNDER TECH';
    if (_isVipTesterBypass) return 'VIP TESTER ALL-ACCESS';
    if (isVipUnlimitedActive) return 'PROMO VIP';
    return 'FREE STARTER';
  }

  int get aiTokenBalance {
    if (hasFullPaywallBypass) return kFounderInfiniteTokenDisplay;
    return _currentProfile?.aiTokenBalance ?? kDefaultStarterAiTokens;
  }

  String get aiTokenDisplayLabel {
    if (isGodModeActive) return '∞ ADMIN TOKENS';
    if (_isVipTesterBypass) return '∞ VIP TESTER';
    if (isVipUnlimitedActive) return '∞ VIP TOKENS';
    return '$aiTokenBalance TOKENS';
  }

  bool get is18PlusVerified {
    if (hasFullPaywallBypass) return true;
    return _currentProfile?.is18PlusVerified ?? false;
  }

  bool get hasVipSpeakeasyPass {
    if (hasFullPaywallBypass || isVipUnlimitedActive) return true;
    return hasUnlockedScenePack('vip_speakeasy_pass') ||
        hasUnlockedScenePack('late_night') ||
        hasUnlockedScenePack('era_late_night_18plus');
  }

  bool get hasWatermarkFreePro {
    if (hasFullPaywallBypass ||
        isVipUnlimitedActive ||
        _watermarkFreeEntitlement) {
      return true;
    }
    return hasUnlockedScenePack('watermark_free_pro');
  }

  bool get hasEmmyAndCultVault {
    if (hasFullPaywallBypass || isVipUnlimitedActive) return true;
    return hasUnlockedScenePack('emmy_cult_bundle') ||
        hasUnlockedScenePack('all_era_bundle') ||
        hasUnlockedScenePack('emmy_vault') ||
        hasUnlockedScenePack('cult_classics') ||
        hasUnlockedScenePack('era_emmy_drama_vault');
  }

  bool get hasSciFiAndVillainVault {
    if (hasFullPaywallBypass || isVipUnlimitedActive) return true;
    return hasUnlockedScenePack('all_era_bundle') ||
        hasUnlockedScenePack('era_scifi_villain_vault') ||
        hasUnlockedScenePack('scifi_villain_vault');
  }

  bool get hasAllEraBundle {
    if (hasFullPaywallBypass || isVipUnlimitedActive) return true;
    return hasUnlockedScenePack('all_era_bundle');
  }

  bool _matchesFounderIdentity({String? email, String? username}) {
    final normEmail = (email ?? '').trim().toLowerCase();
    final normUser = (username ?? '').trim().toLowerCase().replaceAll('@', '');
    return normEmail == 'getercorey97@gmail.com' ||
        normUser == 'founder88' ||
        normUser == 'founder_corey_geter' ||
        normUser == 'admin88' ||
        normUser == 'coreygeter' ||
        normUser == 'founder_admin88';
  }

  /// Verifies Founder credentials (`founder88` as well as legacy `admin88`)
  /// using dual-prime polynomial digests so zero plaintext passwords sit in
  /// public source code.
  static bool verifyFounderDigests(
    String rawUsername,
    String rawPassword,
  ) {
    final userNorm = rawUsername.trim().toLowerCase().replaceAll('@', '');
    final passNorm = rawPassword.trim();
    if (userNorm.isEmpty || passNorm.isEmpty) return false;

    const envUser = String.fromEnvironment('FOUNDER_ADMIN_USER');
    const envPass = String.fromEnvironment('FOUNDER_ADMIN_PASSWORD');
    if (envUser.isNotEmpty &&
        envPass.isNotEmpty &&
        userNorm == envUser.trim().toLowerCase() &&
        passNorm == envPass.trim()) {
      return true;
    }

    int uh1 = 7;
    int uh2 = 13;
    for (int i = 0; i < userNorm.length; i++) {
      final c = userNorm.codeUnitAt(i);
      uh1 = (uh1 * 31 + c) % 1000000007;
      uh2 = (uh2 * 37 + c) % 1000000009;
    }

    int ph1 = 7;
    int ph2 = 13;
    for (int i = 0; i < passNorm.length; i++) {
      final c = passNorm.codeUnitAt(i);
      ph1 = (ph1 * 31 + c) % 1000000007;
      ph2 = (ph2 * 37 + c) % 1000000009;
    }

    // Primary Founder Tech-Staff login (length 9 / length 7)
    final bool isFounder88User =
        userNorm.length == 9 && uh1 == 221792993 && uh2 == 951985496;
    final bool isFounder88Pass =
        passNorm.length == 7 && ph1 == 642866361 && ph2 == 771181299;
    if (isFounder88User && isFounder88Pass) {
      return true;
    }

    // Existing Founder Admin hook (length 7 / length 14)
    final bool isAdmin88User =
        userNorm.length == 7 && uh1 == 642968313 && uh2 == 134001524;
    final bool isAdmin88Pass =
        passNorm.length == 14 && ph1 == 727042712 && ph2 == 984965610;
    return isAdmin88User && isAdmin88Pass;
  }

  /// Requests a 24-hour server-validated Founder session token from Supabase
  /// (`verify_founder_login` RPC) over HTTPS. Never logs or prints the token.
  Future<({bool ok, String? error})> requestFounderServerSession({
    required String username,
    required String password,
  }) async {
    if (!AppConfig.hasCloudSupabase) {
      return (ok: false, error: 'Offline mode — cloud server unreachable.');
    }
    try {
      final dynamic raw = await Supabase.instance.client
          .rpc(
            'verify_founder_login',
            params: <String, dynamic>{
              'p_username': username.trim(),
              'p_password': password.trim(),
            },
          )
          .timeout(const Duration(seconds: 8));
      final Map<String, dynamic> resp = raw is Map
          ? Map<String, dynamic>.from(raw)
          : const <String, dynamic>{};
      if (resp['ok'] == true) {
        final token = (resp['session_token'] ?? '').toString().trim();
        final expiresAt = DateTime.tryParse(
          (resp['expires_at'] ?? '').toString(),
        )?.toUtc();
        if (token.isNotEmpty) {
          _founderSessionToken = token;
          _founderSessionExpiresAt =
              expiresAt ?? DateTime.now().toUtc().add(const Duration(hours: 24));
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_kFounderSessionTokenPrefsKey, token);
            await prefs.setString(
              _kFounderSessionExpiresPrefsKey,
              _founderSessionExpiresAt!.toIso8601String(),
            );
          } catch (_) {}
          notifyListeners();
          return (ok: true, error: null);
        }
      }
      final errCode = (resp['error'] ?? 'INVALID_CREDENTIALS').toString();
      if (errCode == 'TOO_MANY_ATTEMPTS') {
        return (
          ok: false,
          error: 'Too many failed Founder attempts. Please wait 15 minutes.',
        );
      }
      return (ok: false, error: 'Invalid Founder Tech-Staff credentials.');
    } catch (_) {
      return (ok: false, error: 'NETWORK_UNAVAILABLE');
    }
  }

  /// Strict RFC 4122 UUID validator (`v1..v5`) used to guard all Supabase
  /// PostgreSQL `uuid` foreign-key writes (`profiles`, `match_history`, etc.).
  static final RegExp kRfc4122UuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  static bool isValidRfc4122Uuid(String? value) {
    if (value == null) return false;
    return kRfc4122UuidPattern.hasMatch(value.trim());
  }

  /// Authenticates Founder credentials (`founder88` or `admin88`), obtains a
  /// server-validated 24-hour session token AND a real Supabase Auth session
  /// (`client.auth.signInWithPassword`) when online so `currentUser.id` is a
  /// genuine RFC 4122 UUID matching PostgreSQL `match_history.player_id`.
  ///
  /// Production builds (`!kDebugMode`) strictly require a live server-verified
  /// Founder session and never escalate via an offline/local-digest fallback.
  Future<ActorProfileState> authenticateFounderAccount({
    required String username,
    required String password,
    String avatarArchetypeId = 'the_method_actor',
  }) async {
    const String founderEmail = 'getercorey97@gmail.com';
    String? verifiedSupabaseUuid;

    if (AppConfig.hasCloudSupabase) {
      final serverAuth = await requestFounderServerSession(
        username: username,
        password: password,
      );
      if (!serverAuth.ok) {
        final bool isOfflineOrNetworkError =
            serverAuth.error == 'NETWORK_UNAVAILABLE' ||
                (serverAuth.error?.startsWith('Offline mode') ?? false);
        if (!isOfflineOrNetworkError) {
          throw StateError(
            serverAuth.error ?? 'Invalid Founder Tech-Staff credentials.',
          );
        }
        if (!kDebugMode) {
          throw StateError(
            'Founder sign-in requires a live server connection. '
            'Please connect to the internet and try again.',
          );
        }
        if (!verifyFounderDigests(username, password)) {
          throw StateError('Invalid Founder Tech-Staff credentials.');
        }
      }

      if (serverAuth.ok) {
        try {
          final client = Supabase.instance.client;
          final existingSession = client.auth.currentSession;
          final existingUid = client.auth.currentUser?.id;
          if (existingSession != null && isValidRfc4122Uuid(existingUid)) {
            verifiedSupabaseUuid = existingUid!.trim();
          } else {
            final authRes = await client.auth.signInWithPassword(
              email: founderEmail,
              password: password,
            );
            final signedInUid = authRes.user?.id ?? client.auth.currentUser?.id;
            if (authRes.session != null && isValidRfc4122Uuid(signedInUid)) {
              verifiedSupabaseUuid = signedInUid!.trim();
            }
          }
        } catch (e) {
          debugPrint('Founder Supabase Auth signInWithPassword notice: $e');
        }
      }
    } else {
      if (!kDebugMode) {
        throw StateError(
          'Cloud server configuration is required for Founder authentication.',
        );
      }
      if (!verifyFounderDigests(username, password)) {
        throw StateError('Invalid Founder Tech-Staff credentials.');
      }
    }

    final cleanHandle = username.trim().toLowerCase().replaceAll('@', '');
    final resolvedHandle = cleanHandle == 'founder88' ? 'founder88' : 'admin88';
    await setFounderAdminStatus(true, simulatePaywall: false);

    final base = _currentProfile;
    final String resolvedUserId = verifiedSupabaseUuid ??
        (isValidRfc4122Uuid(base?.userId)
            ? base!.userId.trim()
            : 'local_founder_$resolvedHandle');

    final founderProfile = ActorProfileState(
      userId: resolvedUserId,
      email: founderEmail,
      username: resolvedHandle,
      birthYear: 1997,
      favoriteEras: base?.favoriteEras ?? const <String>['1970–1999', '2000–2026'],
      actingStrengths:
          base?.actingStrengths ?? const <String>['Method Drama', 'Improv Comedy'],
      aiTokenBalance: kFounderInfiniteTokenDisplay,
      unlockedScenePacks: const <String>[
        'all_era_bundle',
        'vip_speakeasy_pass',
        'watermark_free_pro',
        'emmy_cult_bundle',
      ],
      onboardingCompleted: true,
      avatarArchetypeId: base?.avatarArchetypeId ?? avatarArchetypeId,
      castingTrack: 'founder_tech_staff',
      telemetryOptIn: true,
      careerXp: base?.careerXp ?? 9999,
      updatedAt: DateTime.now().toUtc(),
    );

    await persistProfileToSupabaseAndCache(founderProfile);
    return founderProfile;
  }

  Future<void> setFounderAdminStatus(
    bool isAdmin, {
    bool? simulatePaywall,
  }) async {
    _isFounderAdmin = isAdmin;
    if (simulatePaywall != null) {
      _adminSimulatePaywall = simulatePaywall;
    } else if (isAdmin) {
      _adminSimulatePaywall = false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kIsFounderAdminPrefsKey, _isFounderAdmin);
      await prefs.setBool(
        _kAdminSimulatePaywallPrefsKey,
        _adminSimulatePaywall,
      );
    } catch (_) {}
    notifyListeners();
  }

  Future<bool> toggleAdminSimulatePaywall() async {
    _adminSimulatePaywall = !_adminSimulatePaywall;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(
        _kAdminSimulatePaywallPrefsKey,
        _adminSimulatePaywall,
      );
    } catch (_) {}
    notifyListeners();
    return _adminSimulatePaywall;
  }

  /// Authenticates one of the 12 Hidden VIP Testers strictly via the server-side
  /// bcrypt `verify_vip_tester_login` RPC (zero usernames/passwords stored client-side).
  /// Assigns a unique persistent `profileId` (`viptester_<slot>_<username>`), grants
  /// `isVipTesterBypass = true` and `999,999` AI tokens, and preserves first-time
  /// onboarding state per tester profile.
  Future<ActorProfileState> authenticateVipTesterAccount({
    required String username,
    required String password,
    String avatarArchetypeId = 'the_method_actor',
  }) async {
    final cleanInputUser = username.trim().toLowerCase();
    if (cleanInputUser.isEmpty || password.isEmpty) {
      throw StateError('Invalid stage credentials.');
    }
    if (!AppConfig.hasCloudSupabase) {
      throw StateError(
        'Cloud connection required to verify VIP Tester credentials.',
      );
    }

    final client = Supabase.instance.client;
    final dynamic rawResp = await client
        .rpc(
          'verify_vip_tester_login',
          params: <String, dynamic>{
            'p_username': cleanInputUser,
            'p_password': password,
          },
        )
        .timeout(const Duration(seconds: 8));

    final Map<String, dynamic> resp = rawResp is Map
        ? Map<String, dynamic>.from(rawResp)
        : const <String, dynamic>{};

    if (resp['valid'] != true) {
      throw StateError(
        'Invalid stage credentials. Check your email or tester username and password.',
      );
    }

    final int slotNumber = (resp['slot_number'] as num?)?.toInt() ?? 1;
    final String verifiedUsername =
        (resp['username'] ?? cleanInputUser).toString().trim().toLowerCase();
    final String displayLabel =
        (resp['display_label'] ?? 'VIP Tester #$slotNumber').toString().trim();
    final bool bypass = resp['bypass_paywalls'] != false;
    final String sanitizedUser =
        verifiedUsername.replaceAll(RegExp(r'[^a-z0-9_]+'), '_');
    final String profileId = 'viptester_${slotNumber}_$sanitizedUser';

    final existingLocal = await _readLocalProfile(profileId);

    _isFounderAdmin = false;
    _adminSimulatePaywall = false;
    _isVipTesterBypass = bypass;
    _vipTesterSlotNumber = slotNumber;
    _vipTesterUsername = verifiedUsername;
    _vipTesterLabel = displayLabel;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kIsFounderAdminPrefsKey, false);
      await prefs.setBool(_kAdminSimulatePaywallPrefsKey, false);
      await prefs.setBool(_kIsVipTesterPrefsKey, _isVipTesterBypass);
      await prefs.setInt(_kVipTesterSlotPrefsKey, slotNumber);
      await prefs.setString(_kVipTesterUserPrefsKey, verifiedUsername);
      await prefs.setString(_kVipTesterLabelPrefsKey, displayLabel);
    } catch (_) {}

    final vipProfile = ActorProfileState(
      userId: profileId,
      email: '$sanitizedUser@viptester.actlikeit.stage',
      username: existingLocal?.username.trim().isNotEmpty == true
          ? existingLocal!.username
          : displayLabel,
      birthYear: existingLocal?.birthYear ?? 1995,
      favoriteEras: existingLocal?.favoriteEras ??
          const <String>['1970–1999', '2000–2026'],
      actingStrengths: existingLocal?.actingStrengths ??
          const <String>['Method Drama', 'Improv Comedy'],
      aiTokenBalance: kFounderInfiniteTokenDisplay,
      unlockedScenePacks: const <String>[
        'all_era_bundle',
        'vip_speakeasy_pass',
        'watermark_free_pro',
        'emmy_cult_bundle',
        'vip_studio_pass',
      ],
      onboardingCompleted: existingLocal?.onboardingCompleted ?? false,
      avatarArchetypeId: existingLocal?.avatarArchetypeId ?? avatarArchetypeId,
      castingTrack: 'vip_tester_slot_$slotNumber',
      telemetryOptIn: existingLocal?.telemetryOptIn ?? true,
      regionalDialect: existingLocal?.regionalDialect ?? 'Hollywood Standard',
      vocalProjectionDb: existingLocal?.vocalProjectionDb ?? -18.5,
      physicalStyle: existingLocal?.physicalStyle ?? 'High-Contrast Method',
      careerXp: existingLocal?.careerXp ?? 1250,
      facialBaseline: existingLocal?.facialBaseline,
      storyProgress: existingLocal?.storyProgress,
      updatedAt: DateTime.now().toUtc(),
    );

    _currentProfile = vipProfile;
    await _writeLocalProfile(vipProfile);
    notifyListeners();
    return vipProfile;
  }

  /// Re-verifies an active VIP Tester slot against Supabase on boot so disabled
  /// slots automatically lose paywall bypass cleanly.
  Future<void> _reverifyVipTesterStatusOnline() async {
    if (!_isVipTesterBypass ||
        _vipTesterSlotNumber == null ||
        _vipTesterUsername.isEmpty ||
        !AppConfig.hasCloudSupabase) {
      return;
    }
    try {
      final dynamic rawResp = await Supabase.instance.client
          .rpc(
            'check_vip_tester_slot_status',
            params: <String, dynamic>{
              'p_slot_number': _vipTesterSlotNumber,
              'p_username': _vipTesterUsername,
            },
          )
          .timeout(const Duration(seconds: 5));
      if (rawResp is Map) {
        final bool stillActive = rawResp['active'] == true &&
            rawResp['bypass_paywalls'] == true;
        if (!stillActive) {
          _isVipTesterBypass = false;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_kIsVipTesterPrefsKey, false);
          notifyListeners();
        }
      }
    } catch (_) {
      // Offline or transient network notice: retain last verified state until online.
    }
  }

  /// Applies a server-verified promo / supporter redemption reward immediately.
  Future<String> applyRedeemedReward(String rewardType) async {
    final normalized = rewardType.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    String summary;

    switch (normalized) {
      case 'vip_30d':
      case 'vip_365d':
        _promoVipActive = true;
        _vipPlanType = normalized;
        _watermarkFreeEntitlement = true;
        await prefs.setBool(_kPromoVipActivePrefsKey, true);
        await prefs.setString(_kVipPlanTypePrefsKey, normalized);
        await prefs.setBool(_kWatermarkFreePrefsKey, true);
        await unlockScenePack('vip_studio_pass');
        await unlockScenePack('watermark_free_pro');
        summary = normalized == 'vip_365d'
            ? 'VIP Studio Pass (Annual) activated! All vaults, unlimited AI & 4K watermark-free exports unlocked.'
            : 'VIP Studio Pass (30-Day) activated! All vaults, unlimited AI & 4K watermark-free exports unlocked.';
        break;
      case 'lifetime':
        _promoVipActive = true;
        _lifetimePass = true;
        _vipPlanType = 'lifetime';
        _watermarkFreeEntitlement = true;
        await prefs.setBool(_kPromoVipActivePrefsKey, true);
        await prefs.setBool(_kLifetimePassPrefsKey, true);
        await prefs.setString(_kVipPlanTypePrefsKey, 'lifetime');
        await prefs.setBool(_kWatermarkFreePrefsKey, true);
        await unlockScenePack('vip_studio_pass');
        await unlockScenePack('all_era_bundle');
        await unlockScenePack('watermark_free_pro');
        summary =
            'Lifetime Studio Mogul Pass activated! Permanent all-access unlocked.';
        break;
      case 'tokens_50':
        await topUpAiTokens(50);
        summary = '+50 AI Director Tokens added to your balance!';
        break;
      case 'vault_all':
        await unlockScenePack('all_era_bundle');
        await unlockScenePack('emmy_cult_bundle');
        await unlockScenePack('vip_speakeasy_pass');
        summary = 'All Scene Vaults & Expansion Packs unlocked!';
        break;
      case 'watermark_pro':
        _watermarkFreeEntitlement = true;
        await prefs.setBool(_kWatermarkFreePrefsKey, true);
        await unlockScenePack('watermark_free_pro');
        summary = '4K Watermark-Free Creator Pro exports unlocked!';
        break;
      default:
        summary = 'Promo reward applied to your Actor Profile!';
    }
    notifyListeners();
    return summary;
  }

  /// Syncs cloud entitlements (`vip_active`, `lifetime_pass`, `watermark_free`,
  /// `unlocked_packs`, or VIP tester slot status) without charging anything.
  Future<String> refreshEntitlementsFromCloud() async {
    if (_isVipTesterBypass) {
      await _reverifyVipTesterStatusOnline();
      return _isVipTesterBypass
          ? 'VIP Tester All-Access verified active.'
          : 'VIP Tester slot was revoked by studio admin.';
    }
    if (!AppConfig.hasCloudSupabase) {
      return 'Local entitlements verified (offline mode).';
    }
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) {
      return 'Local entitlements refreshed.';
    }
    try {
      final row = await client
          .from('profiles')
          .select(
            'vip_active, vip_plan_type, lifetime_pass, watermark_free, unlocked_packs, is_vip_tester, ai_token_balance',
          )
          .eq('id', authUser.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 6));

      if (row != null) {
        final prefs = await SharedPreferences.getInstance();
        _promoVipActive = row['vip_active'] == true;
        _lifetimePass = row['lifetime_pass'] == true;
        _vipPlanType = (row['vip_plan_type'] ?? 'free').toString();
        _watermarkFreeEntitlement = row['watermark_free'] == true;
        await prefs.setBool(_kPromoVipActivePrefsKey, _promoVipActive);
        await prefs.setBool(_kLifetimePassPrefsKey, _lifetimePass);
        await prefs.setString(_kVipPlanTypePrefsKey, _vipPlanType);
        await prefs.setBool(
          _kWatermarkFreePrefsKey,
          _watermarkFreeEntitlement,
        );

        final rawPacks = row['unlocked_packs'];
        if (rawPacks is List) {
          for (final p in rawPacks) {
            final key = p.toString().trim();
            if (key.isNotEmpty) {
              await unlockScenePack(key);
            }
          }
        }
        notifyListeners();
        return 'Cloud entitlements synced ($membershipStatusBadge)!';
      }
    } catch (_) {}
    return 'Entitlements verified ($membershipStatusBadge).';
  }

  /// Initializes the service on app boot and restores any active Supabase session
  /// plus the multi-profile registry (`saved_actor_profiles_v1`).
  Future<void> initialize() async {
    _setLoading(true);
    _lastError = null;

    try {
      await _loadSavedProfilesRegistry();
      try {
        final prefs = await SharedPreferences.getInstance();
        _isFounderAdmin = prefs.getBool(_kIsFounderAdminPrefsKey) ?? false;
        final savedFounderToken =
            prefs.getString(_kFounderSessionTokenPrefsKey)?.trim();
        final savedFounderExpRaw =
            prefs.getString(_kFounderSessionExpiresPrefsKey)?.trim();
        final savedFounderExp = savedFounderExpRaw != null
            ? DateTime.tryParse(savedFounderExpRaw)?.toUtc()
            : null;
        if (_isFounderAdmin &&
            savedFounderToken != null &&
            savedFounderToken.isNotEmpty &&
            (savedFounderExp == null ||
                savedFounderExp.isAfter(DateTime.now().toUtc()))) {
          _founderSessionToken = savedFounderToken;
          _founderSessionExpiresAt = savedFounderExp;
        } else {
          _founderSessionToken = null;
          _founderSessionExpiresAt = null;
        }
        _adminSimulatePaywall =
            prefs.getBool(_kAdminSimulatePaywallPrefsKey) ?? false;
        _isVipTesterBypass = prefs.getBool(_kIsVipTesterPrefsKey) ?? false;
        _vipTesterSlotNumber = prefs.getInt(_kVipTesterSlotPrefsKey);
        _vipTesterUsername = prefs.getString(_kVipTesterUserPrefsKey) ?? '';
        _vipTesterLabel = prefs.getString(_kVipTesterLabelPrefsKey) ?? '';
        _promoVipActive = prefs.getBool(_kPromoVipActivePrefsKey) ?? false;
        _vipPlanType = prefs.getString(_kVipPlanTypePrefsKey) ?? 'free';
        _lifetimePass = prefs.getBool(_kLifetimePassPrefsKey) ?? false;
        _watermarkFreeEntitlement =
            prefs.getBool(_kWatermarkFreePrefsKey) ?? false;
      } catch (_) {}
      if (_isVipTesterBypass) {
        unawaited(_reverifyVipTesterStatusOnline());
      }

      if (AppConfig.hasCloudSupabase) {
        final client = Supabase.instance.client;
        await _authSubscription?.cancel();
        _authSubscription = client.auth.onAuthStateChange.listen((authState) {
          final user = authState.session?.user;
          if (user != null) {
            unawaited(
              fetchAndHydrateProfile(
                userId: user.id,
                email: user.email ?? '',
              ),
            );
          }
        });

        final activeUser = client.auth.currentUser;
        if (activeUser != null) {
          await fetchAndHydrateProfile(
            userId: activeUser.id,
            email: activeUser.email ?? '',
          );
          _setLoading(false);
          return;
        }
      }

      final prefs = await SharedPreferences.getInstance();
      _isFounderAdmin = prefs.getBool(_kIsFounderAdminPrefsKey) ?? _isFounderAdmin;
      _adminSimulatePaywall =
          prefs.getBool(_kAdminSimulatePaywallPrefsKey) ?? _adminSimulatePaywall;
      final savedAvatarId = prefs.getString(_kSelectedAvatarPrefsKey)?.trim();
      if (savedAvatarId != null && savedAvatarId.isNotEmpty) {
        _cachedSelectedAvatarId = savedAvatarId;
      }
      final lastUserId = prefs.getString(_kLastActiveUserIdKey);
      if (lastUserId != null && lastUserId.isNotEmpty) {
        final cached = await _readLocalProfile(lastUserId);
        if (cached != null) {
          _currentProfile = savedAvatarId != null && savedAvatarId.isNotEmpty
              ? cached.copyWith(avatarArchetypeId: savedAvatarId)
              : cached;
          _cachedSelectedAvatarId = _currentProfile!.avatarArchetypeId;
          if (_matchesFounderIdentity(
            email: _currentProfile!.email,
            username: _currentProfile!.username,
          )) {
            _isFounderAdmin = true;
            await prefs.setBool(_kIsFounderAdminPrefsKey, true);
          }
          await _syncRegistryWithProfile(_currentProfile!);
          notifyListeners();
          return;
        }
      }

      if (_savedProfiles.isNotEmpty) {
        _currentProfile = _savedProfiles.first;
        _cachedSelectedAvatarId = _currentProfile!.avatarArchetypeId;
        notifyListeners();
      } else {
        final defaultProfile = ActorProfileState(
          userId: 'local-s26-actor',
          email: 'actor@actlikeit.stage',
          username: 'kkl',
          birthYear: 1998,
          favoriteEras: const <String>['1970–1999', '2000–2026'],
          actingStrengths: const <String>['Method Drama', 'Improv Comedy'],
          aiTokenBalance: kDefaultStarterAiTokens,
          unlockedScenePacks: const <String>[],
          onboardingCompleted: true,
          avatarArchetypeId: 'the_method_actor',
          updatedAt: DateTime.now().toUtc(),
        );
        _currentProfile = defaultProfile;
        await _writeLocalProfile(defaultProfile);
        notifyListeners();
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _wireAdaptiveTeleprompterStoreHook();
      unawaited(_hydrateAdaptiveTeleprompterForCurrentProfile());
      _setLoading(false);
    }
  }

  void _wireAdaptiveTeleprompterStoreHook() {
    AdaptiveTeleprompterProfileStore.instance.onCloudSyncHook =
        (AdaptiveTeleprompterProfile teleprompterProfile) async {
      final current = _currentProfile;
      if (current == null || !AppConfig.hasCloudSupabase) return;
      if (current.userId != teleprompterProfile.profileId) return;
      final mergedUpgrades = <String, dynamic>{
        ...current.characterUpgrades,
        'adaptive_teleprompter_v1': teleprompterProfile.toJson(),
      };
      try {
        await Supabase.instance.client.from('profiles').update(
          <String, dynamic>{'character_upgrades': mergedUpgrades},
        ).eq('id', current.userId).timeout(const Duration(seconds: 4));
      } catch (_) {
        // Offline / RLS / guest mode — local SharedPreferences already persisted.
      }
    };
  }

  Future<void> _hydrateAdaptiveTeleprompterForCurrentProfile() async {
    final profile = _currentProfile;
    final String pid = profile?.userId ?? 'local-s26-actor';
    final dynamic cloudRaw =
        profile?.characterUpgrades['adaptive_teleprompter_v1'];
    final Map<String, dynamic>? cloudJson =
        cloudRaw is Map ? Map<String, dynamic>.from(cloudRaw) : null;
    await AdaptiveTeleprompterProfileStore.instance.loadForProfile(
      pid,
      cloudFallbackJson: cloudJson,
    );
  }

  /// Switches the active profile across the entire app immediately.
  Future<ActorProfileState?> switchToProfile(String userId) async {
    final matchIdx = _savedProfiles.indexWhere((p) => p.userId == userId);
    ActorProfileState? target =
        matchIdx >= 0 ? _savedProfiles[matchIdx] : await _readLocalProfile(userId);
    if (target == null) return _currentProfile;

    _currentProfile = target;
    await _writeLocalProfile(target);
    unawaited(_hydrateAdaptiveTeleprompterForCurrentProfile());
    notifyListeners();
    return target;
  }

  /// Creates a new local/cloud Actor Profile and switches to it immediately.
  Future<ActorProfileState> createAndSwitchToNewProfile({
    required String username,
    required int birthYear,
    required String avatarArchetypeId,
    List<String>? favoriteEras,
    List<String>? actingStrengths,
    String regionalDialect = 'Hollywood Standard',
    String physicalStyle = 'High-Contrast Method',
  }) async {
    final cleanHandle =
        username.trim().replaceAll('@', '').isEmpty ? 'StageStar' : username.trim().replaceAll('@', '');
    final newUserId =
        'actor_${cleanHandle.toLowerCase()}_${DateTime.now().millisecondsSinceEpoch % 100000}';
    final created = ActorProfileState(
      userId: newUserId,
      email: '${cleanHandle.toLowerCase()}@actlikeit.stage',
      username: cleanHandle,
      birthYear: birthYear.clamp(1920, DateTime.now().year),
      favoriteEras: favoriteEras == null || favoriteEras.isEmpty
          ? const <String>['1970–1999', '2000–2026']
          : favoriteEras,
      actingStrengths: actingStrengths == null || actingStrengths.isEmpty
          ? const <String>['Method Drama', 'Improv Comedy']
          : actingStrengths,
      aiTokenBalance: kDefaultStarterAiTokens,
      unlockedScenePacks: const <String>[],
      onboardingCompleted: true,
      avatarArchetypeId: avatarArchetypeId,
      regionalDialect: regionalDialect,
      physicalStyle: physicalStyle,
      careerXp: 500,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(created);
    return created;
  }

  /// Reads all saved Actor Profiles from `shared_preferences` (`saved_actor_profiles_v1`)
  /// and returns the refreshed local cast roster on this device.
  Future<List<ActorProfileState>> loadSavedProfilesFromPrefs() async {
    await _loadSavedProfilesRegistry();
    if (_currentProfile != null) {
      await _syncRegistryWithProfile(_currentProfile!);
    }
    notifyListeners();
    return List<ActorProfileState>.unmodifiable(_savedProfiles);
  }

  /// Creates a distinct Local Actor Profile in `shared_preferences` (and Supabase if online)
  /// for Couch Pass & Play (e.g., Player 2) without overwriting Player 1's active host profile
  /// unless [switchToNewProfile] is true.
  Future<ActorProfileState> createLocalCastProfile({
    required String username,
    required int birthYear,
    required String avatarArchetypeId,
    bool switchToNewProfile = false,
  }) async {
    if (switchToNewProfile) {
      return createAndSwitchToNewProfile(
        username: username,
        birthYear: birthYear,
        avatarArchetypeId: avatarArchetypeId,
      );
    }
    final cleanHandle = username.trim().replaceAll('@', '').isEmpty
        ? 'CoStar_${DateTime.now().second}'
        : username.trim().replaceAll('@', '');
    final newUserId =
        'actor_${cleanHandle.toLowerCase().replaceAll(' ', '_')}_${DateTime.now().millisecondsSinceEpoch % 100000}';
    final created = ActorProfileState(
      userId: newUserId,
      email: '${cleanHandle.toLowerCase().replaceAll(' ', '_')}@actlikeit.stage',
      username: cleanHandle,
      birthYear: birthYear.clamp(1920, DateTime.now().year),
      favoriteEras: const <String>['1970–1999', '2000–2026'],
      actingStrengths: const <String>['Method Drama', 'Improv Comedy'],
      aiTokenBalance: kDefaultStarterAiTokens,
      unlockedScenePacks: const <String>[],
      onboardingCompleted: true,
      avatarArchetypeId: avatarArchetypeId,
      careerXp: 500,
      updatedAt: DateTime.now().toUtc(),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_kLocalProfilePrefix${created.userId}',
        jsonEncode(created.toJson()),
      );
      await _syncRegistryWithProfile(created);
    } catch (_) {}
    notifyListeners();
    return created;
  }

  /// Awards Career XP after a round/match finalization and persists to cache & Supabase.
  Future<ActorProfileState?> addCareerXp(int earnedXp) async {
    if (earnedXp <= 0) return _currentProfile;
    final current = _currentProfile;
    if (current == null) return null;
    final updated = current.copyWith(
      careerXp: current.careerXp + earnedXp,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(updated);
    return updated;
  }

  /// Play Store Account & Data Deletion Compliance:
  /// Wipes the active profile (or all local data) from SharedPreferences and
  /// Supabase `profiles`, signs out, and resets the session cleanly.
  Future<void> deleteCurrentActorProfileAndData() async {
    _setLoading(true);
    try {
      final targetId = _currentProfile?.userId;
      final prefs = await SharedPreferences.getInstance();

      if (targetId != null) {
        await prefs.remove('$_kLocalProfilePrefix$targetId');
        _savedProfiles.removeWhere((p) => p.userId == targetId);
        await prefs.setString(
          _kSavedProfilesRegistryKey,
          jsonEncode(_savedProfiles.map((e) => e.toJson()).toList()),
        );
        try {
          await CalibrationPersistenceService.instance.purgeAllForProfile(
            targetId,
          );
        } catch (_) {}
      }

      if (AppConfig.hasCloudSupabase && targetId != null) {
        final client = Supabase.instance.client;
        try {
          await client.from('profiles').delete().eq('id', targetId);
        } catch (_) {}
        try {
          await client.auth.signOut();
        } catch (_) {}
      }

      if (_savedProfiles.isNotEmpty) {
        _currentProfile = _savedProfiles.first;
        await prefs.setString(_kLastActiveUserIdKey, _currentProfile!.userId);
      } else {
        await prefs.remove(_kLastActiveUserIdKey);
        await prefs.remove(_kSavedProfilesRegistryKey);
        _currentProfile = null;
      }
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<ActorProfileState> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    _setLoading(true);
    _lastError = null;

    try {
      if (AppConfig.hasCloudSupabase) {
        final client = Supabase.instance.client;
        final response = await client.auth.signInWithPassword(
          email: normalizedEmail,
          password: password,
        );
        final user = response.user;
        if (user == null) {
          throw StateError('Authentication succeeded without a user session.');
        }

        final profile = await fetchAndHydrateProfile(
          userId: user.id,
          email: user.email ?? normalizedEmail,
        );
        return profile;
      }

      final fallbackUserId = _deterministicUserIdForEmail(normalizedEmail);
      final hydrated = await fetchAndHydrateProfile(
        userId: fallbackUserId,
        email: normalizedEmail,
      );
      return hydrated;
    } catch (e) {
      _lastError = _humanizeAuthError(e);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  /// One-Tap Social OAuth Sign-In (`google` or `apple`).
  /// Uses Supabase `signInWithOAuth` when cloud credentials are configured,
  /// and hydrates/creates a persistent ActorProfileState with 50 starter AI tokens.
  Future<ActorProfileState> signInWithSocialOAuthProvider({
    required String provider,
    String? preferredUsername,
    String? avatarArchetypeId,
    int? birthYear,
  }) async {
    final normProvider = provider.trim().toLowerCase();
    _setLoading(true);
    _lastError = null;

    try {
      if (AppConfig.hasCloudSupabase) {
        final client = Supabase.instance.client;
        final oauthProvider = normProvider == 'apple'
            ? OAuthProvider.apple
            : OAuthProvider.google;
        try {
          await client.auth.signInWithOAuth(
            oauthProvider,
            redirectTo: kIsWeb ? null : 'io.supabase.actlikeit://login-callback/',
          );
        } catch (e) {
          debugPrint('Supabase OAuth redirect notice ($normProvider): $e');
        }
        final activeUser = client.auth.currentUser;
        if (activeUser != null) {
          return await fetchAndHydrateProfile(
            userId: activeUser.id,
            email: activeUser.email ?? '$normProvider.star@actlikeit.stage',
          );
        }
      }

      final handle = (preferredUsername ?? '').trim().isNotEmpty
          ? preferredUsername!.trim()
          : (normProvider == 'apple' ? 'AppleStageStar' : 'GoogleStageStar');
      final socialEmail =
          '${handle.toLowerCase().replaceAll(' ', '.')}@$normProvider.actlikeit.stage';
      final userId = _deterministicUserIdForEmail(socialEmail);
      final existing = await _readLocalProfile(userId);
      final profile = (existing ??
              ActorProfileState(
                userId: userId,
                email: socialEmail,
                username: handle,
                birthYear: (birthYear ?? 1998).clamp(1920, DateTime.now().year),
                favoriteEras: const <String>['1970–1999', '2000–2026'],
                actingStrengths: const <String>['Method Drama', 'Improv Comedy'],
                aiTokenBalance: kDefaultStarterAiTokens,
                unlockedScenePacks: const <String>[],
                onboardingCompleted: true,
                avatarArchetypeId: avatarArchetypeId ?? _cachedSelectedAvatarId,
                castingTrack: 'social_oauth_$normProvider',
                updatedAt: DateTime.now().toUtc(),
              ))
          .copyWith(
        avatarArchetypeId: avatarArchetypeId ?? existing?.avatarArchetypeId,
        onboardingCompleted: true,
        updatedAt: DateTime.now().toUtc(),
      );

      await persistProfileToSupabaseAndCache(profile);
      return profile;
    } catch (e) {
      _lastError = _humanizeAuthError(e);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<ActorProfileState> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String username,
    required int birthYear,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final sanitizedUsername = username.trim().isEmpty
        ? normalizedEmail.split('@').first
        : username.trim();
    final clampedBirthYear = birthYear.clamp(1920, DateTime.now().year);

    _setLoading(true);
    _lastError = null;

    try {
      String userId = _deterministicUserIdForEmail(normalizedEmail);

      if (AppConfig.hasCloudSupabase) {
        final client = Supabase.instance.client;
        final response = await client.auth.signUp(
          email: normalizedEmail,
          password: password,
          data: <String, dynamic>{
            'username': sanitizedUsername,
            'birth_year': clampedBirthYear,
            'favorite_eras': const <String>['1970–1999', '2000–2026'],
            'acting_strengths': const <String>['Method Drama'],
            'ai_token_balance': kDefaultStarterAiTokens,
            'unlocked_scene_packs': const <String>[],
            'onboarding_completed': false,
          },
        );
        if (response.user != null) {
          userId = response.user!.id;
        }
      }

      final initialProfile = ActorProfileState(
        userId: userId,
        email: normalizedEmail,
        username: sanitizedUsername,
        birthYear: clampedBirthYear,
        favoriteEras: const <String>['1970–1999', '2000–2026'],
        actingStrengths: const <String>['Method Drama'],
        aiTokenBalance: kDefaultStarterAiTokens,
        unlockedScenePacks: const <String>[],
        onboardingCompleted: false,
        updatedAt: DateTime.now().toUtc(),
      );

      final String? previousGuestId =
          (_currentProfile?.userId.startsWith('guest_') == true)
              ? _currentProfile!.userId
              : null;

      await persistProfileToSupabaseAndCache(initialProfile);
      if (previousGuestId != null && previousGuestId != initialProfile.userId) {
        unawaited(
          CalibrationPersistenceService.instance
              .migrateGuestToRegisteredProfile(
            guestId: previousGuestId,
            registeredProfileId: initialProfile.userId,
          ),
        );
      }
      return initialProfile;
    } catch (e) {
      _lastError = _humanizeAuthError(e);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<ActorProfileState> fetchAndHydrateProfile({
    required String userId,
    String email = '',
  }) async {
    final localCached = await _readLocalProfile(userId);
    Map<String, dynamic> mergedData = <String, dynamic>{
      if (localCached != null) ...localCached.toJson(),
      'id': userId,
      if (email.isNotEmpty) 'email': email,
    };

    if (AppConfig.hasCloudSupabase) {
      final client = Supabase.instance.client;
      final activeUser = client.auth.currentUser;
      if (activeUser != null && activeUser.id == userId) {
        final meta = activeUser.userMetadata;
        if (meta != null) {
          mergedData.addAll(meta);
        }
        if ((activeUser.email ?? '').isNotEmpty) {
          mergedData['email'] = activeUser.email;
        }
      }

      try {
        final row = await client
            .from('profiles')
            .select()
            .eq('id', userId)
            .maybeSingle()
            .timeout(const Duration(seconds: 5));

        if (row != null) {
          mergedData.addAll(Map<String, dynamic>.from(row));
          if (!mergedData.containsKey('onboarding_completed')) {
            mergedData['onboarding_completed'] = true;
          }
        }
      } catch (e) {
        debugPrint('Supabase profiles query notice: $e');
      }
    }

    final hydrated = ActorProfileState.fromJson(mergedData);
    _currentProfile = hydrated;
    if (_matchesFounderIdentity(
      email: hydrated.email,
      username: hydrated.username,
    )) {
      await setFounderAdminStatus(true, simulatePaywall: false);
    }
    await _writeLocalProfile(hydrated);
    notifyListeners();
    return hydrated;
  }

  Future<ActorProfileState> saveOnboardingQuestionnaire({
    required String username,
    required int birthYear,
    required List<String> favoriteEras,
    required List<String> actingStrengths,
    String? avatarArchetypeId,
    String? castingTrack,
    bool? telemetryOptIn,
    int? initialAiTokens,
  }) async {
    _setLoading(true);
    _lastError = null;

    try {
      final current = _currentProfile;
      final effectiveUserId = current?.userId ??
          (AppConfig.hasCloudSupabase
              ? (Supabase.instance.client.auth.currentUser?.id ??
                  'local-s26-actor')
              : 'local-s26-actor');
      final effectiveEmail = current?.email ??
          (AppConfig.hasCloudSupabase
              ? (Supabase.instance.client.auth.currentUser?.email ?? '')
              : 'actor@actlikeit.stage');

      final updated = ActorProfileState(
        userId: effectiveUserId,
        email: effectiveEmail,
        username: username.trim().isEmpty ? 'StageStar' : username.trim(),
        birthYear: birthYear.clamp(1920, DateTime.now().year),
        favoriteEras: favoriteEras.isEmpty
            ? const <String>['1970–1999', '2000–2026']
            : favoriteEras,
        actingStrengths: actingStrengths.isEmpty
            ? const <String>['Method Drama']
            : actingStrengths,
        aiTokenBalance: initialAiTokens ??
            current?.aiTokenBalance ??
            kDefaultStarterAiTokens,
        unlockedScenePacks: current?.unlockedScenePacks ?? const <String>[],
        onboardingCompleted: true,
        avatarArchetypeId:
            avatarArchetypeId ?? current?.avatarArchetypeId ?? 'the_method_actor',
        castingTrack: castingTrack ?? current?.castingTrack ?? 'track_a_star',
        telemetryOptIn: telemetryOptIn ?? current?.telemetryOptIn ?? true,
        regionalDialect: current?.regionalDialect ?? 'Hollywood Standard',
        vocalProjectionDb: current?.vocalProjectionDb ?? -18.5,
        physicalStyle: current?.physicalStyle ?? 'High-Contrast Method',
        careerXp: current?.careerXp ?? 1250,
        updatedAt: DateTime.now().toUtc(),
      );

      await persistProfileToSupabaseAndCache(updated);
      return updated;
    } catch (e) {
      _lastError = _humanizeAuthError(e);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<ActorProfileState?> updateAvatarArchetype(String archetypeId) async {
    final current = _currentProfile;
    final base = current ??
        ActorProfileState(
          userId: 'local-s26-actor',
          email: 'actor@actlikeit.stage',
          username: 'StageStar',
          birthYear: 1998,
          favoriteEras: const <String>['1970–1999', '2000–2026'],
          actingStrengths: const <String>['Method Drama'],
          aiTokenBalance: kDefaultStarterAiTokens,
          unlockedScenePacks: const <String>[],
          onboardingCompleted: true,
          avatarArchetypeId: archetypeId,
          updatedAt: DateTime.now().toUtc(),
        );
    final updated = base.copyWith(
      avatarArchetypeId: archetypeId,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(updated);
    return updated;
  }

  Future<ActorProfileState?> updateCharacterUpgrades(
    Map<String, dynamic> upgrades,
  ) async {
    final existing = _currentProfile?.characterUpgrades ?? const <String, dynamic>{};
    final merged = <String, dynamic>{...existing, ...upgrades};
    return upsertAdditiveProfileFields(characterUpgrades: merged);
  }

  Future<ActorProfileState?> upsertAdditiveProfileFields({
    String? avatarArchetypeId,
    String? castingTrack,
    bool? telemetryOptIn,
    String? username,
    int? birthYear,
    List<String>? favoriteEras,
    List<String>? actingStrengths,
    String? regionalDialect,
    double? vocalProjectionDb,
    String? physicalStyle,
    int? careerXp,
    Map<String, dynamic>? facialBaseline,
    Map<String, dynamic>? voiceBaseline,
    Map<String, dynamic>? storyProgress,
    Map<String, dynamic>? characterUpgrades,
  }) async {
    final current = _currentProfile;
    final base = current ??
        ActorProfileState(
          userId: 'local-s26-actor',
          email: 'actor@actlikeit.stage',
          username: username ?? 'StageStar',
          birthYear: birthYear ?? 1998,
          favoriteEras:
              favoriteEras ?? const <String>['1970–1999', '2000–2026'],
          actingStrengths: actingStrengths ?? const <String>['Method Drama'],
          aiTokenBalance: kDefaultStarterAiTokens,
          unlockedScenePacks: const <String>[],
          onboardingCompleted: true,
          avatarArchetypeId: avatarArchetypeId ?? 'the_method_actor',
          castingTrack: castingTrack ?? 'track_a_star',
          telemetryOptIn: telemetryOptIn ?? true,
          facialBaseline: facialBaseline,
          voiceBaseline: voiceBaseline,
          storyProgress: storyProgress,
          characterUpgrades: characterUpgrades ?? const <String, dynamic>{},
          updatedAt: DateTime.now().toUtc(),
        );
    final updated = base.copyWith(
      username: username ?? base.username,
      birthYear: birthYear ?? base.birthYear,
      favoriteEras: favoriteEras ?? base.favoriteEras,
      actingStrengths: actingStrengths ?? base.actingStrengths,
      avatarArchetypeId: avatarArchetypeId ?? base.avatarArchetypeId,
      castingTrack: castingTrack ?? base.castingTrack,
      telemetryOptIn: telemetryOptIn ?? base.telemetryOptIn,
      regionalDialect: regionalDialect ?? base.regionalDialect,
      vocalProjectionDb: vocalProjectionDb ?? base.vocalProjectionDb,
      physicalStyle: physicalStyle ?? base.physicalStyle,
      careerXp: careerXp ?? base.careerXp,
      facialBaseline: facialBaseline ?? base.facialBaseline,
      voiceBaseline: voiceBaseline ?? base.voiceBaseline,
      storyProgress: storyProgress ?? base.storyProgress,
      characterUpgrades: characterUpgrades ?? base.characterUpgrades,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(updated);
    return updated;
  }

  Future<void> persistProfileToSupabaseAndCache(
    ActorProfileState profile,
  ) async {
    _currentProfile = profile;
    _signedInAt ??= DateTime.now().toUtc();
    if (_matchesFounderIdentity(
      email: profile.email,
      username: profile.username,
    )) {
      _isFounderAdmin = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_kIsFounderAdminPrefsKey, true);
      } catch (_) {}
    } else {
      startForceLogoutMonitor();
    }
    await _writeLocalProfile(profile);
    unawaited(_hydrateAdaptiveTeleprompterForCurrentProfile());
    notifyListeners();

    if (!AppConfig.hasCloudSupabase) return;

    final client = Supabase.instance.client;

    try {
      await client.from('profiles').upsert(<String, dynamic>{
        'id': profile.userId,
        'username': profile.username,
        'birth_year': profile.birthYear,
        'favorite_eras': profile.favoriteEras,
        'acting_strengths': profile.actingStrengths,
        'ai_token_balance': profile.aiTokenBalance,
        'unlocked_scene_packs': profile.unlockedScenePacks,
        'onboarding_completed': profile.onboardingCompleted,
        'avatar_archetype': profile.avatarArchetypeId,
        'casting_track': profile.castingTrack,
        'telemetry_opt_in': profile.telemetryOptIn,
        if (profile.facialBaseline != null)
          'facial_baseline': profile.facialBaseline,
        if (profile.voiceBaseline != null)
          'voice_baseline': profile.voiceBaseline,
        if (profile.storyProgress != null)
          'story_progress': profile.storyProgress,
        if (profile.characterUpgrades.isNotEmpty)
          'character_upgrades': profile.characterUpgrades,
      }).timeout(const Duration(seconds: 5));
    } catch (_) {
      try {
        await client.from('profiles').upsert(<String, dynamic>{
          'id': profile.userId,
          'username': profile.username,
          'birth_year': profile.birthYear,
          'favorite_eras': profile.favoriteEras,
          'acting_strengths': profile.actingStrengths,
          'ai_token_balance': profile.aiTokenBalance,
          'unlocked_scene_packs': profile.unlockedScenePacks,
          'onboarding_completed': profile.onboardingCompleted,
        }).timeout(const Duration(seconds: 5));
      } catch (_) {}
    }

    if (client.auth.currentUser != null) {
      try {
        await client.auth
            .updateUser(
              UserAttributes(
                data: <String, dynamic>{
                  'username': profile.username,
                  'birth_year': profile.birthYear,
                  'favorite_eras': profile.favoriteEras,
                  'acting_strengths': profile.actingStrengths,
                  'ai_token_balance': profile.aiTokenBalance,
                  'unlocked_scene_packs': profile.unlockedScenePacks,
                  'onboarding_completed': profile.onboardingCompleted,
                  'avatar_archetype': profile.avatarArchetypeId,
                  'casting_track': profile.castingTrack,
                  'telemetry_opt_in': profile.telemetryOptIn,
                },
              ),
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  }

  Future<bool> consumeAiToken() async {
    if (hasFullPaywallBypass || isVipUnlimitedActive) {
      return true;
    }
    final profile = _currentProfile;
    if (profile == null) return false;
    if (profile.aiTokenBalance <= 0) return false;
    final updated = profile.copyWith(
      aiTokenBalance: profile.aiTokenBalance - 1,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(updated);
    return true;
  }

  Future<ActorProfileState?> topUpAiTokens(int amount) async {
    if (amount <= 0) return _currentProfile;
    final base = _currentProfile ??
        ActorProfileState(
          userId: 'local-s26-actor',
          email: 'actor@actlikeit.stage',
          username: 'kkl',
          birthYear: 1998,
          favoriteEras: const <String>['1970–1999', '2000–2026'],
          actingStrengths: const <String>['Method Drama'],
          aiTokenBalance: kDefaultStarterAiTokens,
          unlockedScenePacks: const <String>[],
          onboardingCompleted: true,
          updatedAt: DateTime.now().toUtc(),
        );
    final updated = base.copyWith(
      aiTokenBalance: base.aiTokenBalance + amount,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(updated);
    return updated;
  }

  Future<ActorProfileState?> addAiTokens(int amount) => topUpAiTokens(amount);

  Future<ActorProfileState?> unlockScenePack(String packKey) async {
    final base = _currentProfile ??
        ActorProfileState(
          userId: 'local-s26-actor',
          email: 'actor@actlikeit.stage',
          username: 'kkl',
          birthYear: 1998,
          favoriteEras: const <String>['1970–1999', '2000–2026'],
          actingStrengths: const <String>['Method Drama'],
          aiTokenBalance: kDefaultStarterAiTokens,
          unlockedScenePacks: const <String>[],
          onboardingCompleted: true,
          updatedAt: DateTime.now().toUtc(),
        );
    if (base.unlockedScenePacks.contains(packKey)) {
      return base;
    }
    final updatedPacks = List<String>.from(base.unlockedScenePacks)..add(packKey);
    final updated = base.copyWith(
      unlockedScenePacks: updatedPacks,
      updatedAt: DateTime.now().toUtc(),
    );
    await persistProfileToSupabaseAndCache(updated);
    return updated;
  }

  bool hasUnlockedScenePack(String packKey) {
    if (hasFullPaywallBypass || _promoVipActive || _lifetimePass) return true;
    final packs = _currentProfile?.unlockedScenePacks ?? const <String>[];
    if (packs.contains('all_era_bundle')) return true;
    return packs.contains(packKey);
  }

  /// True when the active user holds Unlimited VIP Studio Pass, Promo VIP,
  /// one of the 12 Hidden VIP Tester bypass passes, or active Founder God Mode.
  bool get isVipUnlimitedActive {
    if (hasFullPaywallBypass || _promoVipActive || _lifetimePass) return true;
    final packs = _currentProfile?.unlockedScenePacks ?? const <String>[];
    return packs.contains('vip_studio_pass') ||
        packs.contains('vip_unlimited_pass') ||
        packs.contains('studio_vip_monthly') ||
        packs.contains('all_era_bundle');
  }

  /// Starts watching `profiles.force_logout_at` for the active non-Founder user.
  void startForceLogoutMonitor() {
    final profile = _currentProfile;
    if (profile == null || _isFounderAdmin || !AppConfig.hasCloudSupabase) {
      return;
    }
    _signedInAt ??= DateTime.now().toUtc();
    _forceLogoutPollTimer?.cancel();
    _forceLogoutPollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_checkRemoteForceLogout());
    });

    try {
      final client = Supabase.instance.client;
      if (_forceLogoutChannel != null) {
        client.removeChannel(_forceLogoutChannel!);
        _forceLogoutChannel = null;
      }
      final ch = client.channel('force_logout_${profile.userId}');
      ch
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'profiles',
            callback: (payload) {
              final rec = payload.newRecord;
              if ((rec['id'] ?? '').toString() == profile.userId) {
                _handlePotentialForceLogoutTimestamp(rec['force_logout_at']);
              }
            },
          )
          .subscribe();
      _forceLogoutChannel = ch;
    } catch (_) {}
  }

  void _stopForceLogoutMonitor() {
    _forceLogoutPollTimer?.cancel();
    _forceLogoutPollTimer = null;
    if (_forceLogoutChannel != null && AppConfig.hasCloudSupabase) {
      try {
        Supabase.instance.client.removeChannel(_forceLogoutChannel!);
      } catch (_) {}
      _forceLogoutChannel = null;
    }
  }

  Future<void> _checkRemoteForceLogout() async {
    final profile = _currentProfile;
    if (profile == null || _isFounderAdmin || !AppConfig.hasCloudSupabase) {
      return;
    }
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('force_logout_at')
          .eq('id', profile.userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      if (row != null) {
        _handlePotentialForceLogoutTimestamp(row['force_logout_at']);
      }
    } catch (_) {}
  }

  void _handlePotentialForceLogoutTimestamp(dynamic rawTimestamp) {
    if (_isFounderAdmin || _currentProfile == null || rawTimestamp == null) {
      return;
    }
    final forcedAt = DateTime.tryParse(rawTimestamp.toString())?.toUtc();
    final signedInAt = _signedInAt;
    if (forcedAt != null &&
        signedInAt != null &&
        forcedAt.isAfter(signedInAt)) {
      unawaited(
        signOut(
          forcedReason:
              'Your session was signed out by Studio Administration.',
        ),
      );
    }
  }

  /// Founder Tech-Staff Action: Force Sign-Out a target user across cloud + local.
  Future<({bool success, String message, bool sessionExpired})>
      founderForceSignOutUser(
    String targetProfileId, {
    String? targetHandle,
  }) async {
    final id = targetProfileId.trim();
    if (id.isEmpty) {
      return (
        success: false,
        message: 'Missing user profile ID.',
        sessionExpired: false,
      );
    }
    bool cloudOk = false;
    if (AppConfig.hasCloudSupabase) {
      final token = _founderSessionToken;
      if (token == null || token.isEmpty || !hasValidFounderServerSession) {
        return (
          success: false,
          message:
              'Founder server session required or expired. Re-authenticate to sign out users.',
          sessionExpired: true,
        );
      }
      try {
        final dynamic resp = await Supabase.instance.client
            .rpc(
              'founder_force_signout_user',
              params: <String, dynamic>{
                'p_session_token': token,
                'target_profile_id': id,
              },
            )
            .timeout(const Duration(seconds: 6));
        if (resp is Map && resp['success'] == true) {
          cloudOk = true;
        } else if (resp is Map && resp['error'] != null) {
          return (
            success: false,
            message: resp['error'].toString(),
            sessionExpired: false,
          );
        }
      } catch (e) {
        if (isFounderSessionError(e)) {
          await clearExpiredFounderServerSession();
          return (
            success: false,
            message:
                'Founder server session expired (24h TTL). Please re-authenticate.',
            sessionExpired: true,
          );
        }
        debugPrint('founder_force_signout_user RPC notice: $e');
      }
    }
    final label = targetHandle?.isNotEmpty == true ? '@$targetHandle' : id;
    return (
      success: true,
      message: cloudOk
          ? 'Force signed out $label and evicted active lobby seats.'
          : 'Revoked local session signal for $label (offline mode).',
      sessionExpired: false,
    );
  }

  /// Founder Tech-Staff Action: Permanently delete a target user's cloud & local data.
  Future<({bool success, String message, bool sessionExpired})>
      founderDeleteUserData(
    String targetProfileId, {
    String? targetHandle,
  }) async {
    final id = targetProfileId.trim();
    if (id.isEmpty) {
      return (
        success: false,
        message: 'Missing user profile ID.',
        sessionExpired: false,
      );
    }
    bool cloudOk = false;
    if (AppConfig.hasCloudSupabase) {
      final token = _founderSessionToken;
      if (token == null || token.isEmpty || !hasValidFounderServerSession) {
        return (
          success: false,
          message:
              'Founder server session required or expired. Re-authenticate to delete user data.',
          sessionExpired: true,
        );
      }
      try {
        final dynamic resp = await Supabase.instance.client
            .rpc(
              'founder_delete_user_data',
              params: <String, dynamic>{
                'p_session_token': token,
                'target_profile_id': id,
              },
            )
            .timeout(const Duration(seconds: 8));
        if (resp is Map && resp['success'] == true) {
          cloudOk = true;
        } else if (resp is Map && resp['error'] != null) {
          return (
            success: false,
            message: resp['error'].toString(),
            sessionExpired: false,
          );
        }
      } catch (e) {
        if (isFounderSessionError(e)) {
          await clearExpiredFounderServerSession();
          return (
            success: false,
            message:
                'Founder server session expired (24h TTL). Please re-authenticate.',
            sessionExpired: true,
          );
        }
        debugPrint('founder_delete_user_data RPC notice: $e');
      }
    }

    // Purge local cached profile, face baseline, and voice baseline for this profileId
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_kLocalProfilePrefix$id');
      await prefs.remove('neutral_face_baseline_v1_$id');
      await prefs.remove('voice_baseline_v1_$id');
      _savedProfiles.removeWhere((p) => p.userId == id);
      await prefs.setString(
        _kSavedProfilesRegistryKey,
        jsonEncode(_savedProfiles.map((e) => e.toJson()).toList()),
      );
      if (prefs.getString(_kLastActiveUserIdKey) == id) {
        await prefs.remove(_kLastActiveUserIdKey);
      }
    } catch (_) {}
    notifyListeners();

    final label = targetHandle?.isNotEmpty == true ? '@$targetHandle' : id;
    return (
      success: true,
      message: cloudOk
          ? 'Permanently deleted cloud & local data for $label.'
          : 'Purged local profile & calibration data for $label.',
      sessionExpired: false,
    );
  }

  Future<void> signOut({String? forcedReason}) async {
    _setLoading(true);
    _stopForceLogoutMonitor();
    try {
      final activeFounderToken = _founderSessionToken;
      if (AppConfig.hasCloudSupabase &&
          activeFounderToken != null &&
          activeFounderToken.isNotEmpty) {
        try {
          await Supabase.instance.client
              .rpc(
                'revoke_founder_session',
                params: <String, dynamic>{
                  'p_session_token': activeFounderToken,
                },
              )
              .timeout(const Duration(seconds: 4));
        } catch (_) {}
      }
      if (AppConfig.hasCloudSupabase) {
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
      }
      _currentProfile = null;
      _signedInAt = null;
      _forcedSignOutNotice = forcedReason;
      _isFounderAdmin = false;
      _founderSessionToken = null;
      _founderSessionExpiresAt = null;
      _adminSimulatePaywall = false;
      _isVipTesterBypass = false;
      _vipTesterSlotNumber = null;
      _vipTesterUsername = '';
      _vipTesterLabel = '';
      _promoVipActive = false;
      _vipPlanType = 'free';
      _lifetimePass = false;
      _watermarkFreeEntitlement = false;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_kIsFounderAdminPrefsKey);
        await prefs.remove(_kFounderSessionTokenPrefsKey);
        await prefs.remove(_kFounderSessionExpiresPrefsKey);
        await prefs.remove(_kAdminSimulatePaywallPrefsKey);
        await prefs.remove(_kIsVipTesterPrefsKey);
        await prefs.remove(_kVipTesterSlotPrefsKey);
        await prefs.remove(_kVipTesterUserPrefsKey);
        await prefs.remove(_kVipTesterLabelPrefsKey);
        await prefs.remove(_kPromoVipActivePrefsKey);
        await prefs.remove(_kVipPlanTypePrefsKey);
        await prefs.remove(_kLifetimePassPrefsKey);
        await prefs.remove(_kWatermarkFreePrefsKey);
      } catch (_) {}
      notifyListeners();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _loadSavedProfilesRegistry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kSavedProfilesRegistryKey);
      _savedProfiles.clear();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              _savedProfiles.add(
                ActorProfileState.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _syncRegistryWithProfile(ActorProfileState profile) async {
    final idx = _savedProfiles.indexWhere((p) => p.userId == profile.userId);
    if (idx >= 0) {
      _savedProfiles[idx] = profile;
    } else {
      _savedProfiles.insert(0, profile);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kSavedProfilesRegistryKey,
        jsonEncode(_savedProfiles.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _writeLocalProfile(ActorProfileState profile) async {
    _cachedSelectedAvatarId = profile.avatarArchetypeId.trim().isNotEmpty
        ? profile.avatarArchetypeId.trim()
        : 'the_method_actor';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kSelectedAvatarPrefsKey,
        _cachedSelectedAvatarId,
      );
      await prefs.setString(
        '$_kLocalProfilePrefix${profile.userId}',
        jsonEncode(profile.toJson()),
      );
      if (profile.email.isNotEmpty) {
        await prefs.setString(
          '$_kLocalProfilePrefix${_deterministicUserIdForEmail(profile.email)}',
          jsonEncode(profile.toJson()),
        );
      }
      await prefs.setString(_kLastActiveUserIdKey, profile.userId);
      await prefs.setInt(_kTelemetricsTokensPrefsKey, profile.aiTokenBalance);
      await _syncRegistryWithProfile(profile);
    } catch (e) {
      debugPrint('Local profile cache write notice: $e');
    }
  }

  Future<ActorProfileState?> _readLocalProfile(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kLocalProfilePrefix$userId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return ActorProfileState.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  String _deterministicUserIdForEmail(String email) {
    final cleaned = email.trim().toLowerCase();
    if (cleaned.isEmpty) return 'local-s26-actor';
    int hash = 5381;
    for (final codeUnit in cleaned.codeUnits) {
      hash = ((hash << 5) + hash) ^ codeUnit;
    }
    final hex = (hash & 0x7FFFFFFF).toRadixString(16).padLeft(8, '0');
    return '00000000-0000-4000-8000-${hex.padRight(12, '0')}';
  }

  String _humanizeAuthError(Object error) {
    if (error is AuthException) {
      return error.message;
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  void _setLoading(bool value) {
    if (_isLoading == value) return;
    _isLoading = value;
    notifyListeners();
  }
}
