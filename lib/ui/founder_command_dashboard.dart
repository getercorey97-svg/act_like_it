import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_service.dart';
import '../auth/nda_tester_gate.dart';
import '../late_night_vault.dart';
import '../lobby.dart';
import '../main.dart';
import '../offline_manager.dart';
import '../qa/qa_overlay.dart';
import '../qa/qa_web_portal.dart';
import '../services/ai_failover_router.dart';
import '../services/system_health_service.dart';
import '../biometrics/calibration_persistence_service.dart';
import 'lobby_models_and_realtime.dart';
import 'scene_vault_screen.dart';
import 'system_health_table.dart';

/// Full Tech-Staff & Founder Command Dashboard (`founder88` / `admin88`):
/// 1. Live Signed-In Users & Currently Playing Monitor (`profiles`, `lobbies`, `lobby_players`)
/// 2. Create User / Tester Credentials Generator (`nda_tester_approvals` + 1-tap Copy)
/// 3. Tech-Staff Controls, Paywall Simulator, SystemHealth Check & AI/QA Telemetry
class FounderCommandDashboard extends StatefulWidget {
  final int initialTabIndex;

  const FounderCommandDashboard({
    super.key,
    this.initialTabIndex = 0,
  });

  static Future<void> show(
    BuildContext context, {
    int initialTabIndex = 0,
  }) async {
    HapticFeedback.mediumImpact();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF07090E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        side: BorderSide(color: Color(0xFFFFD700), width: 2.0),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.92,
        child: FounderCommandDashboard(initialTabIndex: initialTabIndex),
      ),
    );
  }

  @override
  State<FounderCommandDashboard> createState() =>
      _FounderCommandDashboardState();
}

class _FounderCommandDashboardState extends State<FounderCommandDashboard> {
  static const String _prefsIssuedPasscodeRegistryKey =
      'act_like_it_nda_passcode_registry_v2';

  late int _selectedTabIndex; // 0 = Live Roster, 1 = Create User, 2 = Tech Controls
  bool _isLoading = true;
  String? _statusMessage;
  String? _activeDeviceRoomCode;

  List<Map<String, dynamic>> _signedInProfiles = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _activeLobbies = <Map<String, dynamic>>[];
  Map<String, List<Map<String, dynamic>>> _playersByLobbyId =
      <String, List<Map<String, dynamic>>>{};
  List<Map<String, dynamic>> _telemetryLogs = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _recentMatches = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _issuedCredentials = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _vipTesterSlots = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _paywallIntentLogs = <Map<String, dynamic>>[];
  String _selectedPromoRewardType = 'vip_30d';
  bool _isGeneratingPromo = false;
  List<String> _recentGeneratedPromoCodes = <String>[];
  bool _founderSessionNeedsReauth = false;

  RealtimeChannel? _founderRealtimeChannel;
  Timer? _cooldownTickTimer;

  // Create User / Tester Credential form controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _customCodeController = TextEditingController();
  final TextEditingController _tokensController =
      TextEditingController(text: '250');
  String _selectedTier = 'Beta Tester';
  bool _isIssuingCredentials = false;
  Map<String, dynamic>? _latestGeneratedCredential;

  @override
  void initState() {
    super.initState();
    _selectedTabIndex = widget.initialTabIndex.clamp(0, 2).toInt();
    _subscribeToLiveTables();
    _cooldownTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasCooldown = AiFailoverRouter.instance.providerStatuses.values
          .any((s) => s.inCooldown);
      if (hasCooldown) {
        setState(() {});
      }
    });
    unawaited(_refreshLiveRosterAndTelemetry());
  }

  void _subscribeToLiveTables() {
    final client = supabaseOrNull;
    if (client == null) return;
    try {
      final channel = client.channel('founder_tech_staff_live_hud');
      channel
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'lobbies',
            callback: (_) {
              if (mounted) unawaited(_refreshLiveRosterAndTelemetry());
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'lobby_players',
            callback: (_) {
              if (mounted) unawaited(_refreshLiveRosterAndTelemetry());
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'profiles',
            callback: (_) {
              if (mounted) unawaited(_refreshLiveRosterAndTelemetry());
            },
          )
          .subscribe();
      _founderRealtimeChannel = channel;
    } catch (_) {}
  }

  @override
  void dispose() {
    _cooldownTickTimer?.cancel();
    _cooldownTickTimer = null;
    if (_founderRealtimeChannel != null) {
      try {
        supabaseOrNull?.removeChannel(_founderRealtimeChannel!);
      } catch (_) {}
      _founderRealtimeChannel = null;
    }
    _nameController.dispose();
    _emailController.dispose();
    _customCodeController.dispose();
    _tokensController.dispose();
    super.dispose();
  }

  Future<void> _refreshLiveRosterAndTelemetry() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    final List<Map<String, dynamic>> profiles = <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> lobbies = <Map<String, dynamic>>[];
    final Map<String, List<Map<String, dynamic>>> lobbyPlayersMap =
        <String, List<Map<String, dynamic>>>{};
    final List<Map<String, dynamic>> telemetry = <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> matches = <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> issued = <Map<String, dynamic>>[];

    final activeRoom = await LobbyRealtimeManager.loadActiveRoomSession();

    // Local QA telemetry + local saved profiles + local issued passcodes
    try {
      final localQa = await QaTelemetryRepository.loadLocalCachedReports();
      for (final r in localQa) {
        telemetry.add(<String, dynamic>{
          'id': r.id,
          'tester_handle': r.testerHandle,
          'bug_type': r.bugType,
          'tester_note':
              r.localStateDump['tester_note'] ?? r.bugType,
          'active_route': r.localStateDump['active_page_route'] ?? '',
          'created_at': r.createdAt.toIso8601String(),
        });
      }
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawReg = prefs.getString(_prefsIssuedPasscodeRegistryKey) ?? '{}';
      final decoded = jsonDecode(rawReg);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          if (entry.value is Map) {
            issued.add(Map<String, dynamic>.from(entry.value as Map));
          }
        }
      }
    } catch (_) {}

    final client = supabaseOrNull;
    if (client != null) {
      try {
        final rows = await client
            .from('profiles')
            .select()
            .order('updated_at', ascending: false)
            .limit(80)
            .timeout(const Duration(seconds: 5));
        for (final r in rows.whereType<Map>()) {
          profiles.add(Map<String, dynamic>.from(r));
        }
      } catch (_) {}

      try {
        final lobbyRows = await client
            .from('lobbies')
            .select()
            .order('created_at', ascending: false)
            .limit(40)
            .timeout(const Duration(seconds: 5));
        for (final r in lobbyRows.whereType<Map>()) {
          lobbies.add(Map<String, dynamic>.from(r));
        }
      } catch (_) {}

      try {
        final lpRows = await client
            .from('lobby_players')
            .select()
            .order('joined_at', ascending: false)
            .limit(120)
            .timeout(const Duration(seconds: 5));
        for (final r in lpRows.whereType<Map>()) {
          final map = Map<String, dynamic>.from(r);
          final lid = (map['lobby_id'] ?? '').toString();
          if (lid.isNotEmpty) {
            lobbyPlayersMap.putIfAbsent(lid, () => <Map<String, dynamic>>[]);
            lobbyPlayersMap[lid]!.add(map);
          }
        }
      } catch (_) {}

      try {
        final qaRows = await client
            .from('qa_feedback')
            .select()
            .order('created_at', ascending: false)
            .limit(80)
            .timeout(const Duration(seconds: 5));
        for (final r in qaRows.whereType<Map>()) {
          final row = Map<String, dynamic>.from(r);
          final id = (row['id'] ?? '').toString();
          if (id.isEmpty || !telemetry.any((t) => t['id'] == id)) {
            telemetry.add(row);
          }
        }
      } catch (_) {}

      try {
        final mhRows = await client
            .from('match_history')
            .select()
            .order('created_at', ascending: false)
            .limit(30)
            .timeout(const Duration(seconds: 5));
        for (final r in mhRows.whereType<Map>()) {
          matches.add(Map<String, dynamic>.from(r));
        }
      } catch (_) {}

      try {
        final ndaRows = await client
            .from(OfficialClosedAlphaNdaGateWrapper.approvalsTableName)
            .select()
            .order('created_at', ascending: false)
            .limit(60)
            .timeout(const Duration(seconds: 5));
        for (final r in ndaRows.whereType<Map>()) {
          final row = Map<String, dynamic>.from(r);
          final code = (row['unique_passcode'] ?? '').toString().toUpperCase();
          if (code.isNotEmpty &&
              !issued.any(
                (i) =>
                    (i['unique_passcode'] ?? '').toString().toUpperCase() ==
                    code,
              )) {
            issued.add(row);
          }
        }
      } catch (_) {}

      final founderToken = AuthService.instance.founderSessionToken;
      if (founderToken != null && founderToken.isNotEmpty) {
        try {
          final dynamic slotsResp = await client
              .rpc(
                'founder_list_vip_tester_slots',
                params: <String, dynamic>{'p_session_token': founderToken},
              )
              .timeout(const Duration(seconds: 5));
          if (slotsResp is Map && slotsResp['slots'] is List) {
            _vipTesterSlots = (slotsResp['slots'] as List)
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList();
            _founderSessionNeedsReauth = false;
          }
        } catch (e) {
          if (AuthService.isFounderSessionError(e)) {
            _founderSessionNeedsReauth = true;
            await AuthService.instance.clearExpiredFounderServerSession();
          }
        }

        final activeToken = AuthService.instance.founderSessionToken;
        if (activeToken != null && activeToken.isNotEmpty) {
          try {
            final dynamic intentResp = await client
                .rpc(
                  'founder_list_paywall_intent_logs',
                  params: <String, dynamic>{
                    'p_session_token': activeToken,
                    'p_limit': 20,
                  },
                )
                .timeout(const Duration(seconds: 5));
            if (intentResp is Map && intentResp['logs'] is List) {
              _paywallIntentLogs = (intentResp['logs'] as List)
                  .whereType<Map>()
                  .map((m) => Map<String, dynamic>.from(m))
                  .toList();
              _founderSessionNeedsReauth = false;
            }
          } catch (e) {
            if (AuthService.isFounderSessionError(e)) {
              _founderSessionNeedsReauth = true;
              await AuthService.instance.clearExpiredFounderServerSession();
            }
          }
        }
      } else {
        _founderSessionNeedsReauth = true;
      }
    }

    // Merge active local profile + saved local roster
    final activeProfile = AuthService.instance.currentProfile;
    if (activeProfile != null &&
        !profiles.any((p) => p['id'] == activeProfile.userId)) {
      profiles.insert(0, <String, dynamic>{
        ...activeProfile.toJson(),
        'is_current_device': true,
        'platform': kIsWeb ? 'Web' : defaultTargetPlatform.name,
      });
    }
    for (final saved in AuthService.instance.savedProfiles) {
      if (!profiles.any((p) => p['id'] == saved.userId)) {
        profiles.add(<String, dynamic>{
          ...saved.toJson(),
          'platform': kIsWeb ? 'Web' : defaultTargetPlatform.name,
        });
      }
    }

    // If this device has an active local room code not yet returned from cloud
    if (activeRoom != null &&
        activeRoom.isNotEmpty &&
        !lobbies.any((l) => (l['room_code'] ?? '').toString() == activeRoom)) {
      lobbies.insert(0, <String, dynamic>{
        'id': 'local-room-$activeRoom',
        'room_code': activeRoom,
        'game_mode': 'local_or_hybrid',
        'status': 'active',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    }

    if (!mounted) return;
    setState(() {
      _activeDeviceRoomCode = activeRoom;
      _signedInProfiles = profiles;
      _activeLobbies = lobbies;
      _playersByLobbyId = lobbyPlayersMap;
      _telemetryLogs = telemetry;
      _recentMatches = matches;
      _issuedCredentials = issued;
      _isLoading = false;
    });
  }

  String _generateTempPin() {
    final rng = math.Random.secure();
    final digits = List<int>.generate(6, (_) => rng.nextInt(10)).join();
    return digits;
  }

  Future<void> _handleGenerateTesterCredentials() async {
    final rawName = _nameController.text.trim();
    if (rawName.isEmpty) {
      setState(() {
        _statusMessage = 'Enter a Name or @handle first.';
      });
      return;
    }

    final cleanHandle = rawName.replaceAll('@', '').trim();
    final rawEmail = _emailController.text.trim();
    final resolvedEmail = rawEmail.isNotEmpty
        ? rawEmail.toLowerCase()
        : '${cleanHandle.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}@actlikeit.stage';
    final parsedTokens = (int.tryParse(_tokensController.text.trim()) ?? 250)
        .clamp(0, 999999)
        .toInt();
    final customCode = _customCodeController.text.trim().toUpperCase();
    final passcode = customCode.isNotEmpty
        ? customCode
        : OfficialClosedAlphaNdaGateWrapper.generateUniqueTesterPasscode(
            fullName: cleanHandle,
            email: resolvedEmail,
            phone: DateTime.now().millisecondsSinceEpoch.toString(),
            deviceFingerprint: 'FOUNDER_ISSUED',
          );
    final tempPin = _generateTempPin();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final founderHandle = AuthService.instance.currentProfile?.username ?? 'founder88';

    setState(() {
      _isIssuingCredentials = true;
      _statusMessage = null;
    });

    final record = <String, dynamic>{
      'full_legal_name': cleanHandle,
      'email': resolvedEmail,
      'phone_number': 'ISSUED-$tempPin',
      'digital_signature': 'Founder-Issued ($founderHandle)',
      'unique_passcode': passcode,
      'bound_device_fingerprint': 'PENDING_FIRST_LOGIN',
      'device_model': 'Founder Tech-Staff Issued',
      'os_version': 'Web / Android',
      'network_connection_used': 'Both Tested',
      'agreed_17_usc_102_copyright': true,
      'agreed_strict_nda_no_recording_or_sharing': true,
      'interested_in_partnership': _selectedTier == 'VIP Cast',
      'selected_partnership_tracks': <String>[_selectedTier],
      'partnership_background_summary':
          'Tier: $_selectedTier | Starter AI Tokens: $parsedTokens',
      'approval_status': 'approved',
      'approved_by': 'Founder ($founderHandle)',
      'approved_at': nowIso,
      'founder_notes':
          'Tier=$_selectedTier; InitialTokens=$parsedTokens; TempPIN=$tempPin',
      'official_portal_url': 'https://act-like-it.vercel.app',
      'created_at': nowIso,
      'updated_at': nowIso,
    };

    // 1. Save into SharedPreferences issued passcode registry
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawReg = prefs.getString(_prefsIssuedPasscodeRegistryKey) ?? '{}';
      final decoded = jsonDecode(rawReg);
      final Map<String, dynamic> reg = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      reg[passcode] = record;
      await prefs.setString(_prefsIssuedPasscodeRegistryKey, jsonEncode(reg));
    } catch (_) {}

    // 2. Persist into Supabase public.nda_tester_approvals
    bool cloudSaved = false;
    final client = supabaseOrNull;
    if (client != null) {
      try {
        await client
            .from(OfficialClosedAlphaNdaGateWrapper.approvalsTableName)
            .upsert(record, onConflict: 'unique_passcode')
            .timeout(const Duration(seconds: 5));
        cloudSaved = true;
      } catch (_) {}

      // Best-effort profile seed so founder sees them in profiles roster cleanly
      try {
        final seededUserId =
            'actor_${cleanHandle.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}_${DateTime.now().millisecondsSinceEpoch % 10000}';
        await client.from('profiles').upsert(<String, dynamic>{
          'id': seededUserId,
          'username': cleanHandle,
          'display_name': cleanHandle,
          'birth_year': 1998,
          'ai_token_balance': parsedTokens,
          'ai_tokens': parsedTokens,
          'tokens_balance': parsedTokens,
          'casting_track': _selectedTier.toLowerCase().replaceAll(' ', '_'),
          'updated_at': nowIso,
        }).timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    // 3. Log in local saved profile registry without overriding Founder session
    try {
      final createdLocal = await AuthService.instance.createLocalCastProfile(
        username: cleanHandle,
        birthYear: 1998,
        avatarArchetypeId: 'the_method_actor',
        switchToNewProfile: false,
      );
      if (parsedTokens != AuthService.kDefaultStarterAiTokens) {
        final prefs = await SharedPreferences.getInstance();
        final updatedJson = createdLocal
            .copyWith(
              aiTokenBalance: parsedTokens,
              castingTrack: _selectedTier.toLowerCase().replaceAll(' ', '_'),
            )
            .toJson();
        await prefs.setString(
          'act_like_it_profile_v1_${createdLocal.userId}',
          jsonEncode(updatedJson),
        );
      }
    } catch (_) {}

    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _isIssuingCredentials = false;
      _latestGeneratedCredential = <String, dynamic>{
        'name': cleanHandle,
        'email': resolvedEmail,
        'tier': _selectedTier,
        'tokens': parsedTokens,
        'passcode': passcode,
        'tempPin': tempPin,
        'cloudSaved': cloudSaved,
      };
      _statusMessage = cloudSaved
          ? '✅ Credentials issued & synced to Supabase ($passcode).'
          : '✅ Credentials saved locally ($passcode). Cloud sync offline.';
    });
    unawaited(_refreshLiveRosterAndTelemetry());
  }

  Future<void> _copyCredentials(Map<String, dynamic> cred) async {
    final text = StringBuffer()
      ..writeln('ACT LIKE IT™ — OFFICIAL CAST / TESTER CREDENTIALS')
      ..writeln('Portal: https://act-like-it.vercel.app')
      ..writeln('Actor / Handle: @${cred['name']}')
      ..writeln('Email: ${cred['email']}')
      ..writeln('Access Tier: ${cred['tier']}')
      ..writeln('Starter AI Tokens: ${cred['tokens']}')
      ..writeln('Access Passcode: ${cred['passcode']}')
      ..writeln('Temporary PIN: ${cred['tempPin']}');
    await Clipboard.setData(ClipboardData(text: text.toString()));
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF0E131F),
        content: Text(
          'Copied credentials for @${cred['name']} (${cred['passcode']})',
          style: const TextStyle(color: Color(0xFFF5DEB3)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    final health = SystemHealthService.instance;
    final router = AiFailoverRouter.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[auth, health, router]),
      builder: (context, _) {
        final simulatePaywall = auth.adminSimulatePaywall;
        final godMode = auth.isGodModeActive;
        final activeHandle =
            auth.currentProfile?.username.isNotEmpty == true
                ? auth.currentProfile!.username
                : 'founder88';

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              MediaQuery.of(context).viewInsets.bottom + 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x33FFD700),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFFFFD700),
                          width: 1.5,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '👑 FOUNDER TECH COMMAND · @$activeHandle',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFD700),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        unawaited(_refreshLiveRosterAndTelemetry());
                        unawaited(health.refreshHealthChecks());
                      },
                      tooltip: 'Refresh Live Roster',
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (AppConfig.hasCloudSupabase &&
                    (_founderSessionNeedsReauth ||
                        !auth.hasValidFounderServerSession)) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x28F59E0B),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFF59E0B),
                        width: 1.4,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_user_rounded,
                          color: Color(0xFFFFD700),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Verify your 24h Founder server session to run cloud admin actions.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFDE68A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFFD700),
                            foregroundColor: const Color(0xFF07090E),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          onPressed: _promptFounderReauthDialog,
                          child: const Text(
                            'VERIFY',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                // Quick Founder summary strip
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: godMode
                        ? const Color(0xFF082218)
                        : const Color(0xFF261219),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: godMode
                          ? const Color(0xFF10B981)
                          : const Color(0xFFE11342),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        godMode
                            ? Icons.verified_user_rounded
                            : Icons.lock_person_rounded,
                        color: godMode
                            ? const Color(0xFFFFD700)
                            : const Color(0xFFFDA4AF),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            godMode
                                ? 'FULL ACCESS ACTIVE · ∞ TOKENS · SIGNED IN: ${_signedInProfiles.length} · LOBBIES: ${_activeLobbies.length}'
                                : 'PAYWALL SIM ON · TAP SWITCH IN CONTROLS TAB TO RESTORE ∞ ACCESS',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: godMode
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFFFDA4AF),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: health.indicatorColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: health.indicatorColor),
                        ),
                        child: Text(
                          health.statusLabel,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: health.indicatorColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // 3 Tabs
                Row(
                  children: [
                    _buildTabChip(
                      index: 0,
                      label: '👥 LIVE USERS (${_signedInProfiles.length})',
                    ),
                    const SizedBox(width: 6),
                    _buildTabChip(
                      index: 1,
                      label: '🪪 CREATE USER',
                    ),
                    const SizedBox(width: 6),
                    _buildTabChip(
                      index: 2,
                      label: '🛠️ TECH & QA (${_telemetryLogs.length})',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _buildTabBody(
                    simulatePaywall: simulatePaywall,
                    godMode: godMode,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabChip({required int index, required String label}) {
    final active = _selectedTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedTabIndex = index);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFFFD700) : const Color(0xFF0E131F),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? const Color(0xFFFFD700) : const Color(0xFF334155),
            ),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.w900,
                color: active ? const Color(0xFF07090E) : Colors.white70,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody({
    required bool simulatePaywall,
    required bool godMode,
  }) {
    if (_selectedTabIndex == 1) {
      return _buildCreateCredentialsTab();
    }
    if (_selectedTabIndex == 2) {
      return _buildTechControlsTab(
        simulatePaywall: simulatePaywall,
        godMode: godMode,
      );
    }
    return _buildLiveRosterTab();
  }

  Widget _buildLiveRosterTab() {
    return ListView(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'LIVE SIGNED-IN ACCOUNTS & ACTIVE STAGE ROOMS',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF5DEB3),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _refreshLiveRosterAndTelemetry,
              icon: const Icon(
                Icons.sync_rounded,
                size: 16,
                color: Color(0xFF0CB6D4),
              ),
              label: const Text(
                'REFRESH LIVE ROSTER',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0CB6D4),
                ),
              ),
            ),
          ],
        ),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: CircularProgressIndicator(color: Color(0xFFFFD700)),
            ),
          ),
        // Section A: Currently Playing Lobbies + Players
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0C101A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF0CB6D4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '🎬 CURRENTLY PLAYING RIGHT NOW (${_activeLobbies.length} ROOMS)',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0CB6D4),
                ),
              ),
              const SizedBox(height: 8),
              if (_activeLobbies.isEmpty)
                const Text(
                  'No active multiplayer lobbies open right now.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                ),
              for (final lobby in _activeLobbies) ...[
                _buildLobbyCard(lobby),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Section B: Signed-In User Accounts
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0C101A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF5DEB3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '👤 SIGNED-IN ACCOUNTS & PROFILES (${_signedInProfiles.length})',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF5DEB3),
                ),
              ),
              const SizedBox(height: 8),
              if (_signedInProfiles.isEmpty)
                const Text(
                  'No actor profiles found yet.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                ),
              for (final p in _signedInProfiles) _buildProfileRow(p),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLobbyCard(Map<String, dynamic> lobby) {
    final lid = (lobby['id'] ?? '').toString();
    final code = (lobby['room_code'] ?? '------').toString();
    final status = (lobby['status'] ?? 'waiting').toString().toUpperCase();
    final mode =
        (lobby['selected_category'] ?? lobby['game_mode'] ?? 'era_1970_1999')
            .toString();
    final activeScenePayload = lobby['active_scene_payload'];
    String sceneTitle = '';
    if (activeScenePayload is Map && activeScenePayload['title'] != null) {
      sceneTitle = activeScenePayload['title'].toString();
    }
    final players = _playersByLobbyId[lid] ?? const <Map<String, dynamic>>[];

    Color statusColor = const Color(0xFFF59E0B);
    if (status == 'PERFORMING' || status == 'ACTIVE') {
      statusColor = const Color(0xFF00FF88);
    } else if (status == 'JUDGING') {
      statusColor = const Color(0xFFE11342);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF111726),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'ROOM #$code',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              if (_activeDeviceRoomCode == code) ...[
                const SizedBox(width: 6),
                const Text(
                  '(THIS DEVICE)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                  ),
                ),
              ],
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: statusColor),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            sceneTitle.isNotEmpty
                ? 'Mode: $mode · Scene: "$sceneTitle"'
                : 'Mode: $mode · Players in room: ${players.length}',
            style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
          ),
          if (players.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: players.map((pl) {
                final name =
                    (pl['display_name'] ?? pl['user_id'] ?? 'Actor').toString();
                final isHost = pl['is_host'] == true;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF07090E),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isHost
                          ? const Color(0xFFFFD700)
                          : const Color(0xFF334155),
                    ),
                  ),
                  child: Text(
                    isHost ? '👑 $name' : '🎭 $name',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      color: Colors.white,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmForceSignOutUser({
    required String profileId,
    required String handle,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0B0E17),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFFFD700), width: 1.5),
        ),
        title: const Text(
          'FORCE SIGN OUT USER',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: Color(0xFFFFD700),
          ),
        ),
        content: Text(
          'Immediately revoke the active session for @$handle and remove them from any live multiplayer lobbies?',
          style: const TextStyle(fontSize: 13, color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: const Color(0xFF07090E),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'SIGN OUT USER',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    HapticFeedback.heavyImpact();
    final res = await AuthService.instance.founderForceSignOutUser(
      profileId,
      targetHandle: handle,
    );
    if (!mounted) return;
    if (res.sessionExpired) {
      setState(() => _founderSessionNeedsReauth = true);
      final renewed = await _promptFounderReauthDialog();
      if (renewed && mounted) {
        final retry = await AuthService.instance.founderForceSignOutUser(
          profileId,
          targetHandle: handle,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: retry.success
                ? const Color(0xFF065F46)
                : const Color(0xFF991B1B),
            content: Text(
              retry.message,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        );
        unawaited(_refreshLiveRosterAndTelemetry());
      }
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor:
            res.success ? const Color(0xFF065F46) : const Color(0xFF991B1B),
        content: Text(
          res.message,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
    unawaited(_refreshLiveRosterAndTelemetry());
  }

  Future<void> _confirmDeleteUserData({
    required String profileId,
    required String handle,
  }) async {
    final confirmCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final bool typedDelete = confirmCtrl.text.trim() == 'DELETE';
          return AlertDialog(
            backgroundColor: const Color(0xFF0B0E17),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFE11342), width: 1.8),
            ),
            title: const Text(
              '⚠️ PERMANENTLY DELETE USER DATA',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: Color(0xFFE11342),
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'This permanently erases @$handle across profiles, lobby_players, match_history, qa_feedback, NDA records, and local facial/voice baselines.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFFCBD5E1),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  onChanged: (_) => setDlgState(() {}),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Type DELETE to confirm',
                    hintText: 'DELETE',
                    filled: true,
                    fillColor: Color(0xFF07090E),
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: typedDelete
                      ? const Color(0xFFE11342)
                      : const Color(0xFF334155),
                  foregroundColor: Colors.white,
                ),
                onPressed:
                    typedDelete ? () => Navigator.of(ctx).pop(true) : null,
                child: const Text(
                  'DELETE DATA',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          );
        },
      ),
    );
    confirmCtrl.dispose();
    if (confirmed != true || !mounted) return;
    HapticFeedback.heavyImpact();
    final res = await AuthService.instance.founderDeleteUserData(
      profileId,
      targetHandle: handle,
    );
    if (!mounted) return;
    if (res.sessionExpired) {
      setState(() => _founderSessionNeedsReauth = true);
      final renewed = await _promptFounderReauthDialog();
      if (renewed && mounted) {
        final retry = await AuthService.instance.founderDeleteUserData(
          profileId,
          targetHandle: handle,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: retry.success
                ? const Color(0xFF991B1B)
                : const Color(0xFF475569),
            content: Text(
              retry.message,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        );
        unawaited(_refreshLiveRosterAndTelemetry());
      }
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor:
            res.success ? const Color(0xFF991B1B) : const Color(0xFF475569),
        content: Text(
          res.message,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
    unawaited(_refreshLiveRosterAndTelemetry());
  }

  Widget _buildProfileRow(Map<String, dynamic> p) {
    final profileId = (p['id'] ?? p['user_id'] ?? '').toString();
    final handle = (p['username'] ?? 'StageStar').toString();
    final displayName = (p['display_name'] ?? handle).toString();
    final track = (p['casting_track'] ?? 'track_a_star').toString();
    final rawTokens =
        p['ai_token_balance'] ?? p['ai_tokens'] ?? p['tokens_balance'] ?? 50;
    final tokenStr =
        rawTokens.toString() == '999999' ? '∞' : rawTokens.toString();
    final updated = (p['updated_at'] ?? p['created_at'] ?? '').toString();
    final platform = (p['platform'] ?? 'Cloud').toString();
    final isCurrent = p['is_current_device'] == true;
    final lowerHandle = handle.trim().toLowerCase();
    final bool isFounderRow =
        lowerHandle == 'founder88' || lowerHandle == 'admin88';

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF111726),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isCurrent
              ? const Color(0xFF00FF88)
              : const Color(0xFF283548),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isCurrent ? Icons.verified_rounded : Icons.person_pin_rounded,
                color: isCurrent
                    ? const Color(0xFF00FF88)
                    : const Color(0xFFFFD700),
                size: 20,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '@$handle ($displayName)',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tier: $track · Device: $platform · Active: ${updated.length > 16 ? updated.substring(0, 16) : (updated.isEmpty ? 'Live' : updated)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x26F5DEB3),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFF5DEB3)),
                ),
                child: Text(
                  '$tokenStr TKN',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF5DEB3),
                  ),
                ),
              ),
            ],
          ),
          if (!isFounderRow && profileId.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFFD700),
                      side: const BorderSide(color: Color(0xAAFFD700)),
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 8,
                      ),
                      minimumSize: const Size(0, 34),
                    ),
                    onPressed: () => _confirmForceSignOutUser(
                      profileId: profileId,
                      handle: handle,
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 14),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'SIGN OUT',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFF4D6D),
                      side: const BorderSide(color: Color(0xAAE11342)),
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 8,
                      ),
                      minimumSize: const Size(0, 34),
                    ),
                    onPressed: () => _confirmDeleteUserData(
                      profileId: profileId,
                      handle: handle,
                    ),
                    icon: const Icon(Icons.delete_forever_rounded, size: 14),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'DELETE DATA',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCreateCredentialsTab() {
    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0C101A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFFD700), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '🪪 CREATE USER / TESTER CREDENTIALS',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Issues an immediate approved Access Passcode (ALI-XX-XXXX) + Temporary PIN synced to public.nda_tester_approvals and local cast storage.',
                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Full Name or @handle *',
                  hintText: 'e.g. @MarcusS26 or Marcus Vance',
                  filled: true,
                  fillColor: const Color(0xFF07090E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Email (Optional)',
                  hintText: 'actor@stage.com (auto-generated if blank)',
                  filled: true,
                  fillColor: const Color(0xFF07090E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Role / Access Tier',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF5DEB3),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: <String>['Beta Tester', 'VIP Cast', 'Moderator/Staff']
                    .map((tier) {
                  final selected = _selectedTier == tier;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedTier = tier),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF0CB6D4)
                                : const Color(0xFF07090E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF0CB6D4)
                                  : const Color(0xFF334155),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tier,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: selected
                                    ? const Color(0xFF07090E)
                                    : Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _tokensController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Initial AI Tokens',
                        filled: true,
                        fillColor: const Color(0xFF07090E),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _customCodeController,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Custom Code (Optional)',
                        hintText: 'Auto ALI-XX-XXXX',
                        filled: true,
                        fillColor: const Color(0xFF07090E),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <String>['50', '250', '1000', '9999'].map((preset) {
                  return GestureDetector(
                    onTap: () => setState(() => _tokensController.text = preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141B2B),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF334155)),
                      ),
                      child: Text(
                        '$preset TOKENS',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF5DEB3),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF34D399),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF07090E),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: _isIssuingCredentials
                    ? null
                    : _handleGenerateTesterCredentials,
                icon: const Icon(Icons.badge_rounded, size: 18),
                label: Text(
                  _isIssuingCredentials
                      ? 'ISSUING CREDENTIALS...'
                      : 'GENERATE & APPROVE USER CREDENTIALS',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_latestGeneratedCredential != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF082218),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF00FF88), width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'READY FOR @${_latestGeneratedCredential!['name']}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF00FF88),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Passcode: ${_latestGeneratedCredential!['passcode']}   ·   Temp PIN: ${_latestGeneratedCredential!['tempPin']}\n'
                  'Tier: ${_latestGeneratedCredential!['tier']}   ·   AI Tokens: ${_latestGeneratedCredential!['tokens']}\n'
                  'Email: ${_latestGeneratedCredential!['email']}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Colors.white,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0CB6D4),
                    foregroundColor: const Color(0xFF07090E),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () => _copyCredentials(_latestGeneratedCredential!),
                  icon: const Icon(Icons.copy_all_rounded, size: 17),
                  label: const Text(
                    'COPY CREDENTIALS',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_issuedCredentials.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'RECENTLY ISSUED / APPROVED PASSES (${_issuedCredentials.length})',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: Color(0xFFF5DEB3),
            ),
          ),
          const SizedBox(height: 6),
          for (final rec in _issuedCredentials.take(12))
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0E131F),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF283548)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${rec['full_legal_name'] ?? 'Tester'} · ${rec['unique_passcode'] ?? ''}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Status: ${(rec['approval_status'] ?? 'approved').toString().toUpperCase()} · ${rec['founder_notes'] ?? rec['email'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy Passcode',
                    onPressed: () async {
                      final code = (rec['unique_passcode'] ?? '').toString();
                      await Clipboard.setData(ClipboardData(text: code));
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied $code')),
                      );
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: Color(0xFF0CB6D4),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildTechControlsTab({
    required bool simulatePaywall,
    required bool godMode,
  }) {
    final health = SystemHealthService.instance;
    final router = AiFailoverRouter.instance;
    return ListView(
      children: [
        const SystemHealthTable(),
        const SizedBox(height: 10),
        _buildAiFailoverRouterCard(router: router, health: health),
        const SizedBox(height: 14),
        _buildGuestBiometricRetentionCard(),
        const SizedBox(height: 10),
        // Paywall simulator toggle
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: godMode ? const Color(0xFF082218) : const Color(0xFF261219),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: godMode ? const Color(0xFF10B981) : const Color(0xFFE11342),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      simulatePaywall
                          ? 'Simulate Standard Paywall: ON'
                          : 'Simulate Standard Paywall: OFF (∞ Full Access)',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Toggle to verify paywalls/age-gates as a standard user or restore Founder God-Mode.',
                      style: TextStyle(fontSize: 10.5, color: Color(0xFFCBD5E1)),
                    ),
                  ],
                ),
              ),
              Switch(
                value: simulatePaywall,
                activeThumbColor: const Color(0xFFE11342),
                onChanged: (_) async {
                  HapticFeedback.selectionClick();
                  await AuthService.instance.toggleAdminSimulatePaywall();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildVipTesterSlotsAndPromoCard(),
        const SizedBox(height: 10),
        // Direct mode / lobby jumps & Health Refresh
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0CB6D4),
                foregroundColor: const Color(0xFF07090E),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                unawaited(health.refreshHealthChecks());
              },
              icon: const Icon(Icons.health_and_safety_rounded, size: 16),
              label: const Text(
                'RE-CHECK HEALTH',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE11342),
                foregroundColor: const Color(0xFFF5DEB3),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const LobbyMatchmakingScreen(
                      initialCategory: SceneCategory.era1970To1999,
                      startInJoinMode: false,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.meeting_room_rounded, size: 16),
              label: const Text(
                'OPEN LOBBY',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFA55577),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const LateNightAfterHoursScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.nightlife_rounded, size: 16),
              label: const Text(
                '18+ SPEAKEASY',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF5DEB3),
                foregroundColor: const Color(0xFF07090E),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SceneVaultScreen()),
                );
              },
              icon: const Icon(Icons.movie_filter_rounded, size: 16),
              label: const Text(
                'SCENE VAULT',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E293B),
                foregroundColor: const Color(0xFF00FF88),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const QaWebPortalDashboardScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.bug_report_rounded, size: 16),
              label: const Text(
                'QA PORTAL',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_recentMatches.isNotEmpty) ...[
          Text(
            '🏆 RECENT VERIFIED MATCH TELEMETRY (${_recentMatches.length})',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: Color(0xFFFFD700),
            ),
          ),
          const SizedBox(height: 6),
          for (final m in _recentMatches.take(6))
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0E131F),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Text(
                'Final: ${m['final_score']} · AI: ${m['ai_score']} · Peer: ${m['peer_score']} · Win: ${m['is_win']}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  color: Colors.white,
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (OfflineManager.instance.lastMatchHistorySyncError != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x26E11342),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE11342)),
            ),
            child: Text(
              'MATCH HISTORY SYNC DIAGNOSTIC: ${OfflineManager.instance.lastMatchHistorySyncError}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFFFECDD3),
                height: 1.35,
              ),
            ),
          ),
        ],
        Text(
          '📊 AI JUDGING, CALIBRATION & QA BUG TELEMETRY (${_telemetryLogs.length})',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: Color(0xFF0CB6D4),
          ),
        ),
        const SizedBox(height: 6),
        if (_telemetryLogs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text(
              'No telemetry events logged yet. Complete a take, rate AI calibration, or test a \$0.00 Sandbox Store unlock.',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
            ),
          ),
        for (final item in _telemetryLogs.take(30))
          Builder(
            builder: (context) {
              // P2.3: Strip any leading '@' before prepending '@' so we never render @@Founder88 or @@stoic
              final rawHandle =
                  (item['tester_handle'] ?? 'Actor').toString().trim();
              final cleanHandle = rawHandle.replaceFirst(RegExp(r'^@+'), '');
              final displayHandle =
                  cleanHandle.isEmpty ? '@Actor' : '@$cleanHandle';
              final noteText = (item['tester_note'] ?? '').toString().trim();
              final summaryText = (item['summary'] ?? item['message'] ?? '')
                  .toString()
                  .trim();
              final detailsText = (item['details'] ??
                      item['device_info'] ??
                      item['metadata'] ??
                      '')
                  .toString()
                  .trim();
              final createdAt = (item['created_at'] ?? '').toString().trim();
              final List<String> bodyParts = <String>[
                if (noteText.isNotEmpty) noteText,
                if (summaryText.isNotEmpty && summaryText != noteText)
                  summaryText,
                if (detailsText.isNotEmpty &&
                    detailsText != noteText &&
                    detailsText != summaryText)
                  detailsText,
              ];
              final String bodyText = bodyParts.isNotEmpty
                  ? bodyParts.join('\n')
                  : 'No additional payload captured${createdAt.isNotEmpty ? ' · $createdAt' : ''}.';
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E131F),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF283548)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '[${item['bug_type'] ?? 'TELEMETRY'}] $displayHandle · ${item['active_route'] ?? ''}',
                      softWrap: true,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      bodyText,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildAiFailoverRouterCard({
    required AiFailoverRouter router,
    required SystemHealthService health,
  }) {
    final statuses = router.providerStatuses;
    final primaryStatus = statuses['GEMINI'];
    final groqStatus = statuses['GROQ'];
    final openRouterStatus = statuses['OPENROUTER'];
    final activeProvider = router.activeProviderName;
    final bool isFailover = router.isUsingFailover;
    final Color accentColor = activeProvider == 'GEMINI'
        ? const Color(0xFF00FF88)
        : (activeProvider == 'LOCAL'
            ? const Color(0xFFFF2A55)
            : const Color(0xFFFFD60A));

    final activeCooldowns = statuses.values
        .where((s) => s.inCooldown && s.cooldownRemainingSeconds > 0)
        .toList(growable: false);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF0C1220),
            Color(0xFF150A12),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.78),
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.hub_rounded, size: 16, color: accentColor),
              const SizedBox(width: 6),
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'AI FAILOVER & QUOTA ROUTER',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x260CB6D4),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFF0CB6D4)),
                ),
                child: Text(
                  'THINK: ${router.activeThinkingDepthLabel}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'ACTIVE: $activeProvider · ${router.activeModelUsed}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                    ),
                  ),
                ),
              ),
              if (isFailover) ...[
                const SizedBox(width: 6),
                const Text(
                  'FAILOVER',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD60A),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (primaryStatus != null)
                Expanded(child: _buildProviderReadinessPill(primaryStatus)),
              const SizedBox(width: 6),
              if (groqStatus != null)
                Expanded(child: _buildProviderReadinessPill(groqStatus)),
              const SizedBox(width: 6),
              if (openRouterStatus != null)
                Expanded(child: _buildProviderReadinessPill(openRouterStatus)),
            ],
          ),
          if (activeProvider == 'LOCAL' && !router.hasCloudFailoverConfigured) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0x26FF2A55),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFF2A55)),
              ),
              child: const Text(
                'LOCAL FALLBACK ONLY — CLOUD FAILOVER UNCONFIGURED (GROQ & OPENROUTER KEYS NOT SET)',
                softWrap: true,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFECDD3),
                  height: 1.3,
                ),
              ),
            ),
          ],
          if (activeCooldowns.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0x26FFD60A),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFD60A)),
              ),
              child: Text(
                'COOLDOWN ACTIVE: ${activeCooldowns.map((s) => '${s.id} (${s.cooldownRemainingSeconds}s)').join(' · ')}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFFFD60A),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'MINIMUM THINKING FLOOR (LOCKED >= MEDIUM)',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _buildThinkingDepthButton(
                  label: 'MEDIUM (Default)',
                  selected: router.thinkingDepth == AiThinkingDepth.medium,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    router.setThinkingDepth(AiThinkingDepth.medium);
                    unawaited(health.refreshHealthChecks());
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildThinkingDepthButton(
                  label: 'HIGH (Deep Audit)',
                  selected: router.thinkingDepth == AiThinkingDepth.high,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    router.setThinkingDepth(AiThinkingDepth.high);
                    unawaited(health.refreshHealthChecks());
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SIMULATE PRIMARY 429 FAILOVER',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Forces Tier 1 Gemini into QA 429 cooldown so Groq / OpenRouter failover & Yellow status light can be verified live.',
                      style: TextStyle(
                        fontSize: 10,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: router.simulatePrimaryQuotaExhausted,
                activeThumbColor: const Color(0xFFFFD60A),
                onChanged: (val) {
                  HapticFeedback.mediumImpact();
                  router.setSimulatePrimaryQuotaExhausted(val);
                  unawaited(health.refreshHealthChecks());
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFF5DEB3),
                side: const BorderSide(color: Color(0xFFF5DEB3), width: 1.2),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                router.resetCooldowns();
                unawaited(health.refreshHealthChecks());
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 15),
              label: const Text(
                'RESET ALL COOLDOWNS',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestBiometricRetentionCard() {
    return ListenableBuilder(
      listenable: CalibrationPersistenceService.instance,
      builder: (context, _) {
        final cal = CalibrationPersistenceService.instance;
        final int ttlDays = cal.guestRetentionDays.clamp(1, 30).toInt();
        final norms = cal.cachedGlobalNorms;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1320),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF0CB6D4).withValues(alpha: 0.55),
              width: 1.4,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.biotech_rounded,
                    color: Color(0xFF0CB6D4),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'GUEST BIOMETRIC TTL & NORMATIVE CORPUS',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0CB6D4),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0CB6D4).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$ttlDays DAYS',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Auto-expires idle Guest facial/vocal calibration slots after $ttlDays days of inactivity. Normative corpus: ${norms.sampleCount} anonymous vectors (${(norms.bayesianCorpusWeight * 100.0).toStringAsFixed(0)}% empirical weight).',
                style: const TextStyle(
                  fontSize: 10.5,
                  color: Color(0xFF94A3B8),
                  height: 1.35,
                ),
              ),
              Slider(
                value: ttlDays.toDouble(),
                min: 1,
                max: 30,
                divisions: 29,
                activeColor: const Color(0xFFFFD700),
                inactiveColor: const Color(0xFF334155),
                label: '$ttlDays days',
                onChanged: (double val) {
                  HapticFeedback.selectionClick();
                  unawaited(cal.setGuestRetentionDays(val.round()));
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFFD700),
                        side: const BorderSide(
                          color: Color(0xFFFFD700),
                          width: 1.2,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                      ),
                      onPressed: () async {
                        HapticFeedback.mediumImpact();
                        final int purged =
                            await cal.purgeExpiredGuestSessions();
                        await cal.refreshGlobalActingNorms();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFF065F46),
                            content: Text(
                              '✅ Purged $purged expired guest calibration record(s) & refreshed global norms.',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.cleaning_services_rounded,
                        size: 16,
                      ),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'PURGE EXPIRED GUEST CALIBRATIONS',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProviderReadinessPill(AiProviderStatus status) {
    final Color pillColor = !status.configured
        ? const Color(0xFF94A3B8)
        : (status.inCooldown
            ? const Color(0xFFFFD60A)
            : const Color(0xFF00FF88));
    final String shortName = status.id == 'GEMINI'
        ? 'GEMINI'
        : (status.id == 'GROQ' ? 'GROQ' : 'OPENRTR');
    final String stateText = status.inCooldown
        ? '${status.cooldownRemainingSeconds}s'
        : status.readinessTag;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF07090E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: pillColor.withValues(alpha: 0.7)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$shortName: $stateText',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 9,
            fontWeight: FontWeight.w900,
            color: pillColor,
          ),
        ),
      ),
    );
  }

  Widget _buildThinkingDepthButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF0CB6D4)
              : const Color(0xFF07090E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? const Color(0xFF0CB6D4)
                : const Color(0xFF334155),
          ),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.w900,
                color: selected
                    ? const Color(0xFF07090E)
                    : const Color(0xFFCBD5E1),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openEditVipTesterSlotDialog(Map<String, dynamic> slot) async {
    final int slotNum = (slot['slot_number'] as num?)?.toInt() ?? 1;
    final labelCtrl = TextEditingController(
      text: (slot['display_label'] ?? 'VIP Tester #$slotNum').toString(),
    );
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool isActive = slot['is_active'] != false;
    bool saving = false;
    String? errMsg;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            Future<void> saveSlot() async {
              final client = supabaseOrNull;
              if (client == null) {
                setDlgState(() => errMsg = 'Supabase connection unavailable.');
                return;
              }
              final founderToken = AuthService.instance.founderSessionToken;
              if (founderToken == null ||
                  founderToken.isEmpty ||
                  !AuthService.instance.hasValidFounderServerSession) {
                if (ctx.mounted) Navigator.of(ctx).pop();
                final renewed = await _promptFounderReauthDialog();
                if (renewed && mounted) {
                  await _openEditVipTesterSlotDialog(slot);
                }
                return;
              }
              setDlgState(() {
                saving = true;
                errMsg = null;
              });
              try {
                final dynamic raw = await client
                    .rpc(
                      'founder_upsert_vip_tester_slot',
                      params: <String, dynamic>{
                        'p_session_token': founderToken,
                        'p_slot_number': slotNum,
                        'p_username': userCtrl.text.trim(),
                        'p_password': passCtrl.text.trim(),
                        'p_display_label': labelCtrl.text.trim(),
                        'p_is_active': isActive,
                      },
                    )
                    .timeout(const Duration(seconds: 8));
                final resp = raw is Map
                    ? Map<String, dynamic>.from(raw)
                    : const <String, dynamic>{};
                if (resp['success'] == true) {
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _refreshLiveRosterAndTelemetry();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: const Color(0xFF065F46),
                        content: Text(
                          'VIP Slot #$slotNum updated (bcrypt hashed server-side).',
                        ),
                      ),
                    );
                  }
                } else {
                  setDlgState(() {
                    errMsg = (resp['error'] ?? 'Could not save VIP slot.')
                        .toString();
                  });
                }
              } catch (e) {
                if (AuthService.isFounderSessionError(e)) {
                  await AuthService.instance.clearExpiredFounderServerSession();
                  if (mounted) {
                    setState(() => _founderSessionNeedsReauth = true);
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _promptFounderReauthDialog();
                  return;
                }
                setDlgState(() => errMsg = 'RPC error: $e');
              } finally {
                if (ctx.mounted) setDlgState(() => saving = false);
              }
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF0B101B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFFFD700), width: 1.4),
              ),
              title: Text(
                'VIP TESTER SLOT #$slotNum',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: labelCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Display Label',
                        helperText: 'Example: VIP Tester #1',
                        helperMaxLines: 2,
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: userCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'New Username',
                        helperText: 'Leave blank to keep current username.',
                        helperMaxLines: 2,
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: true,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'New Password',
                        helperText: 'bcrypt hashed on save; leave blank to keep.',
                        helperMaxLines: 2,
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Slot Active (Full Paywall Bypass)',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      value: isActive,
                      activeThumbColor: const Color(0xFF00FF88),
                      onChanged: (v) => setDlgState(() => isActive = v),
                    ),
                    if (errMsg != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        errMsg!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: saving ? null : saveSlot,
                  child: Text(saving ? 'SAVING...' : 'SAVE SLOT'),
                ),
              ],
            );
          },
        );
      },
    );

    labelCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
  }

  Future<bool> _promptFounderReauthDialog() async {
    final activeHandle =
        AuthService.instance.currentProfile?.username.trim().isNotEmpty == true
            ? AuthService.instance.currentProfile!.username.trim()
            : 'founder88';
    final userCtrl = TextEditingController(
      text: activeHandle.toLowerCase() == 'admin88' ? 'admin88' : 'founder88',
    );
    final passCtrl = TextEditingController();
    bool verifying = false;
    String? errMsg;
    bool authenticated = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            Future<void> submit() async {
              final u = userCtrl.text.trim();
              final p = passCtrl.text.trim();
              if (u.isEmpty || p.isEmpty) {
                setDlgState(() => errMsg = 'Enter Founder username and passcode.');
                return;
              }
              setDlgState(() {
                verifying = true;
                errMsg = null;
              });
              final res = await AuthService.instance.requestFounderServerSession(
                username: u,
                password: p,
              );
              if (res.ok) {
                authenticated = true;
                if (ctx.mounted) Navigator.of(ctx).pop();
              } else {
                setDlgState(() {
                  verifying = false;
                  errMsg = res.error == 'NETWORK_UNAVAILABLE'
                      ? 'Could not reach Supabase server. Check connection.'
                      : (res.error ?? 'Invalid Founder credentials.');
                });
              }
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF0B101B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFFFD700), width: 1.6),
              ),
              title: const Text(
                'VERIFY FOUNDER SERVER SESSION',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Admin cloud actions require an active 24-hour server-signed Founder session token.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFFCBD5E1),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: userCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Founder Username',
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: true,
                      onSubmitted: (_) => submit(),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Founder Passcode',
                        filled: true,
                        fillColor: Color(0xFF07090E),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (errMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errMsg!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: verifying ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: verifying ? null : submit,
                  child: Text(verifying ? 'VERIFYING...' : 'AUTHENTICATE'),
                ),
              ],
            );
          },
        );
      },
    );

    userCtrl.dispose();
    passCtrl.dispose();

    if (authenticated && mounted) {
      setState(() => _founderSessionNeedsReauth = false);
      unawaited(_refreshLiveRosterAndTelemetry());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF065F46),
          content: Text('Founder server session verified (24h TTL active).'),
        ),
      );
    }
    return authenticated;
  }

  Future<void> _handleGeneratePromoCode() async {
    final client = supabaseOrNull;
    if (client == null || _isGeneratingPromo) return;
    var founderToken = AuthService.instance.founderSessionToken;
    if (founderToken == null ||
        founderToken.isEmpty ||
        !AuthService.instance.hasValidFounderServerSession) {
      final renewed = await _promptFounderReauthDialog();
      if (!renewed) return;
      founderToken = AuthService.instance.founderSessionToken;
      if (founderToken == null || founderToken.isEmpty) return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _isGeneratingPromo = true);
    try {
      final dynamic raw = await client
          .rpc(
            'founder_generate_promo_codes',
            params: <String, dynamic>{
              'p_session_token': founderToken,
              'p_reward_type': _selectedPromoRewardType,
              'p_count': 1,
            },
          )
          .timeout(const Duration(seconds: 8));
      final resp = raw is Map
          ? Map<String, dynamic>.from(raw)
          : const <String, dynamic>{};
      if (resp['success'] == true && resp['codes'] is List) {
        final codes = (resp['codes'] as List)
            .map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList();
        if (codes.isNotEmpty) {
          await Clipboard.setData(ClipboardData(text: codes.first));
          if (mounted) {
            setState(() {
              _recentGeneratedPromoCodes = <String>[
                ...codes,
                ..._recentGeneratedPromoCodes,
              ].take(6).toList();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: const Color(0xFF065F46),
                content: Text(
                  'Generated & Copied Promo Code: ${codes.first} ($_selectedPromoRewardType)',
                ),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (AuthService.isFounderSessionError(e)) {
        await AuthService.instance.clearExpiredFounderServerSession();
        if (mounted) {
          setState(() => _founderSessionNeedsReauth = true);
          await _promptFounderReauthDialog();
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Promo code generation notice: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingPromo = false);
    }
  }

  Widget _buildVipTesterSlotsAndPromoCard() {
    final slots = _vipTesterSlots.isNotEmpty
        ? _vipTesterSlots
        : List<Map<String, dynamic>>.generate(
            12,
            (i) => <String, dynamic>{
              'slot_number': i + 1,
              'configured': false,
              'display_label': 'Unassigned Slot #${i + 1}',
              'is_active': false,
              'last_login_at': null,
            },
          );
    final configuredCount =
        slots.where((s) => s['configured'] == true && s['is_active'] == true).length;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1220),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.72),
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.vpn_key_rounded,
                size: 16,
                color: Color(0xFFFFD700),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '12 HIDDEN VIP TESTER SLOTS & PROMO CODES',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$configuredCount/12 ACTIVE',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF00FF88),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Tap any slot to assign, rotate password (bcrypt), or revoke paywall bypass without exposing credentials.',
            style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: slots.map((slot) {
              final int slotNumber = (slot['slot_number'] as num?)?.toInt() ?? 1;
              final bool configured = slot['configured'] == true;
              final bool active = configured && slot['is_active'] == true;
              final Color borderCol = active
                  ? const Color(0xFF00FF88)
                  : (configured
                      ? const Color(0xFFE11342)
                      : const Color(0xFF334155));
              return GestureDetector(
                onTap: () => _openEditVipTesterSlotDialog(slot),
                child: Container(
                  width: 96,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF07090E),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderCol),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SLOT #$slotNumber',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: borderCol,
                        ),
                      ),
                      Text(
                        active
                            ? 'ACTIVE'
                            : (configured ? 'PAUSED' : 'OPEN'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          const Text(
            'GENERATE VIP / PROMO CODES (1-TAP COPY)',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0CB6D4),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: const <String>[
              'vip_30d',
              'vip_365d',
              'lifetime',
              'tokens_50',
              'vault_all',
              'watermark_pro',
            ].map((reward) {
              final selected = _selectedPromoRewardType == reward;
              return GestureDetector(
                onTap: () => setState(() => _selectedPromoRewardType = reward),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF0CB6D4)
                        : const Color(0xFF07090E),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFF0CB6D4)
                          : const Color(0xFF334155),
                    ),
                  ),
                  child: Text(
                    reward.toUpperCase(),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: selected
                          ? const Color(0xFF07090E)
                          : Colors.white70,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF07090E),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
            onPressed: _isGeneratingPromo ? null : _handleGeneratePromoCode,
            icon: const Icon(Icons.confirmation_number_rounded, size: 16),
            label: Text(
              _isGeneratingPromo
                  ? 'GENERATING CODE...'
                  : 'GENERATE VIP / PROMO CODE (${_selectedPromoRewardType.toUpperCase()})',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          if (_recentGeneratedPromoCodes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _recentGeneratedPromoCodes.map((code) {
                return ActionChip(
                  backgroundColor: const Color(0xFF082218),
                  side: const BorderSide(color: Color(0xFF00FF88)),
                  label: Text(
                    code,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF00FF88),
                    ),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Copied promo code $code')),
                    );
                  },
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'PAYWALL INTENT LOGS (${_paywallIntentLogs.length})',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Color(0xFFF5DEB3),
            ),
          ),
          const SizedBox(height: 4),
          if (_paywallIntentLogs.isEmpty)
            const Text(
              'No pre-launch paywall placeholder taps logged yet.',
              style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
            )
          else
            for (final log in _paywallIntentLogs.take(6))
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  '• ${log['product_id']} · ${log['surface']} (${log['platform']})',
                  softWrap: true,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    height: 1.3,
                    color: Color(0xFFCBD5E1),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
