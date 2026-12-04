import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_service.dart';
import '../main.dart';
import '../platform/cross_platform_runtime.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/soundstage_audio_controller.dart';

/// Represents an online actor currently visible on the global Studio Lot.
class StudioLotOnlineActor {
  final String profileId;
  final String stageHandle;
  final String avatarId;
  final String rankTitle;
  final String platform;
  final String availability; // 'online', 'looking_for_match', 'in_dressing_room', 'in_match'
  final DateTime updatedAt;

  const StudioLotOnlineActor({
    required this.profileId,
    required this.stageHandle,
    required this.avatarId,
    required this.rankTitle,
    required this.platform,
    required this.availability,
    required this.updatedAt,
  });

  bool get isLookingForMatch => availability == 'looking_for_match';
  bool get isInMatch => availability == 'in_match';
  bool get isInDressingRoom => availability == 'in_dressing_room';
  bool get canReceiveChallenge => !isInMatch;

  String get platformDisplayBadge {
    final lower = platform.toLowerCase();
    if (lower.contains('android') || lower == 'and') return 'ANDROID';
    if (lower.contains('ios') || lower.contains('iphone') || lower.contains('ipad')) {
      return 'iOS';
    }
    return 'WEB';
  }

  String get statusLabel {
    switch (availability) {
      case 'looking_for_match':
        return '⚡ LFG';
      case 'in_dressing_room':
        return '🪞 DRESSING ROOM';
      case 'in_match':
        return '🔴 IN MATCH';
      default:
        return '🟢 OPEN';
    }
  }
}

/// Public actor search result or saved Co-Star entry (strictly non-sensitive fields).
class PublicActorListing {
  final String profileId;
  final String stageHandle;
  final String avatarId;
  final String careerRank;
  final bool isLookingForMatch;
  final DateTime lastOnlineAt;

  const PublicActorListing({
    required this.profileId,
    required this.stageHandle,
    required this.avatarId,
    required this.careerRank,
    this.isLookingForMatch = false,
    required this.lastOnlineAt,
  });
}

/// Direct player-to-player match challenge record mirrored in `public.player_challenges`.
class PlayerChallengeRecord {
  final String id;
  final String challengerProfileId;
  final String challengerHandle;
  final String challengerAvatarId;
  final String challengerPlatform;
  final String targetProfileId;
  final String targetHandle;
  final String roomCode;
  final String matchMode; // 'duet', 'turn_duel', 'ensemble'
  final String sceneCategory;
  final bool enableCurveball;
  final bool enableStoneFaced;
  final String status; // 'pending', 'accepted', 'declined', 'expired', 'cancelled'
  final DateTime expiresAt;
  final DateTime createdAt;

  const PlayerChallengeRecord({
    required this.id,
    required this.challengerProfileId,
    required this.challengerHandle,
    required this.challengerAvatarId,
    required this.challengerPlatform,
    required this.targetProfileId,
    required this.targetHandle,
    required this.roomCode,
    required this.matchMode,
    required this.sceneCategory,
    required this.enableCurveball,
    required this.enableStoneFaced,
    required this.status,
    required this.expiresAt,
    required this.createdAt,
  });

  int get secondsRemaining {
    final diff = expiresAt.difference(DateTime.now()).inSeconds;
    return math.max(0, diff);
  }

  bool get isExpired => secondsRemaining <= 0;

  bool get isPendingAndActive => status == 'pending' && !isExpired;

  String get matchModeLabel {
    switch (matchMode) {
      case 'duet':
        return '1v1 Screen Test Duet';
      case 'ensemble':
        return 'Open Ensemble (2–8)';
      default:
        return '1v1 Acting Duel';
    }
  }

  String get summaryLine {
    final extras = <String>[];
    if (enableCurveball) extras.add('15s Curveball');
    if (enableStoneFaced) extras.add('Stone-Faced');
    final suffix = extras.isEmpty ? '' : ' · ${extras.join(' · ')}';
    return '$matchModeLabel$suffix · ${secondsRemaining}s left';
  }

  PlayerChallengeRecord copyWith({String? status}) {
    return PlayerChallengeRecord(
      id: id,
      challengerProfileId: challengerProfileId,
      challengerHandle: challengerHandle,
      challengerAvatarId: challengerAvatarId,
      challengerPlatform: challengerPlatform,
      targetProfileId: targetProfileId,
      targetHandle: targetHandle,
      roomCode: roomCode,
      matchMode: matchMode,
      sceneCategory: sceneCategory,
      enableCurveball: enableCurveball,
      enableStoneFaced: enableStoneFaced,
      status: status ?? this.status,
      expiresAt: expiresAt,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'challenger_profile_id': challengerProfileId,
        'challenger_handle': challengerHandle,
        'challenger_avatar_id': challengerAvatarId,
        'challenger_platform': challengerPlatform,
        'target_profile_id': targetProfileId,
        'target_handle': targetHandle,
        'room_code': roomCode,
        'match_mode': matchMode,
        'scene_category': sceneCategory,
        'enable_curveball': enableCurveball,
        'enable_stone_faced': enableStoneFaced,
        'status': status,
        'expires_at': expiresAt.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
      };

  factory PlayerChallengeRecord.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return PlayerChallengeRecord(
      id: (json['id'] ?? 'ch_${now.microsecondsSinceEpoch}').toString(),
      challengerProfileId:
          (json['challenger_profile_id'] ?? '').toString(),
      challengerHandle:
          (json['challenger_handle'] ?? 'Actor').toString(),
      challengerAvatarId: (json['challenger_avatar_id'] ??
              kFourteenAvatarArchetypes.first.id)
          .toString(),
      challengerPlatform:
          (json['challenger_platform'] ?? 'ANDROID').toString(),
      targetProfileId: (json['target_profile_id'] ?? '').toString(),
      targetHandle: (json['target_handle'] ?? 'Actor').toString(),
      roomCode: (json['room_code'] ?? '000000').toString(),
      matchMode: (json['match_mode'] ?? 'turn_duel').toString(),
      sceneCategory: (json['scene_category'] ?? 'random').toString(),
      enableCurveball: json['enable_curveball'] != false,
      enableStoneFaced: json['enable_stone_faced'] == true,
      status: (json['status'] ?? 'pending').toString(),
      expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? '') ??
          now.add(const Duration(seconds: 60)),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? now,
    );
  }
}

/// Global Singleton Service managing:
/// 1. Studio Lot Global Presence (`studio_lot_online_presence`) across Android, iOS & Web.
/// 2. Personal Challenge Inbox (`actor_inbox_<profileId>`) + Postgres fallback.
/// 3. Co-Stars (`public.actor_friendships`) & safe public `@handle` directory search.
/// 4. Strict live-take suppression (`isActivelyRecordingLiveTake`) so recordings are never interrupted.
class StudioLotPresenceService extends ChangeNotifier {
  StudioLotPresenceService._internal() {
    AuthService.instance.addListener(_onAuthChanged);
  }

  static final StudioLotPresenceService instance =
      StudioLotPresenceService._internal();

  RealtimeChannel? _presenceChannel;
  RealtimeChannel? _inboxChannel;
  String? _connectedProfileId;
  String _availability = 'online';
  bool _isLookingForMatch = false;
  bool _isActivelyRecordingLiveTake = false;
  String? _lastTrackedSignature;

  final List<StudioLotOnlineActor> _onlineActors = <StudioLotOnlineActor>[];
  final List<PlayerChallengeRecord> _incomingChallenges =
      <PlayerChallengeRecord>[];
  final List<PlayerChallengeRecord> _sentChallenges = <PlayerChallengeRecord>[];
  final List<PublicActorListing> _coStars = <PublicActorListing>[];

  PlayerChallengeRecord? _activeBannerChallenge;
  Timer? _expirySweepTimer;

  /// Fired when EITHER:
  /// - Target taps `[ACCEPT & JOIN]` on an incoming challenge, OR
  /// - Challenger receives `'challenge_accepted'` for a challenge they sent.
  void Function(String roomCode, String matchMode, bool isChallengerHost)?
      onAcceptedChallengeRoomReady;

  String get currentProfileId {
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.userId.trim().isNotEmpty) {
      return profile.userId.trim();
    }
    return '';
  }

  String get currentStageHandle {
    final profile = AuthService.instance.currentProfile;
    if (profile != null && profile.username.trim().isNotEmpty) {
      return profile.username.trim();
    }
    return 'StageStar';
  }

  String get currentRankTitle =>
      AuthService.instance.currentProfile?.careerRankBadge ?? 'STUDIO NEWCOMER';

  String get currentPlatformCode {
    final key = CrossPlatformRuntime.platformKey.toLowerCase();
    if (key.contains('android')) return 'ANDROID';
    if (key.contains('ios')) return 'iOS';
    return 'WEB';
  }

  bool get isConnected => _connectedProfileId != null;
  String get availability => _availability;
  bool get isLookingForMatch => _isLookingForMatch;
  bool get isActivelyRecordingLiveTake => _isActivelyRecordingLiveTake;

  /// Online actors excluding the local user, sorted with LFG actors bubbled to the top.
  List<StudioLotOnlineActor> get onlineActorsExcludingSelf {
    final myId = currentProfileId;
    final list = _onlineActors
        .where((a) => a.profileId != myId && a.profileId.isNotEmpty)
        .toList(growable: false);
    list.sort((a, b) {
      if (a.isLookingForMatch != b.isLookingForMatch) {
        return a.isLookingForMatch ? -1 : 1;
      }
      if (a.isInMatch != b.isInMatch) {
        return a.isInMatch ? 1 : -1;
      }
      return a.stageHandle.toLowerCase().compareTo(b.stageHandle.toLowerCase());
    });
    return list;
  }

  int get onlineLiveCount => _onlineActors.length;

  List<PlayerChallengeRecord> get incomingChallenges =>
      List<PlayerChallengeRecord>.unmodifiable(_incomingChallenges);

  List<PlayerChallengeRecord> get sentChallenges =>
      List<PlayerChallengeRecord>.unmodifiable(_sentChallenges);

  List<PublicActorListing> get coStars =>
      List<PublicActorListing>.unmodifiable(_coStars);

  Set<String> get coStarProfileIds =>
      _coStars.map((c) => c.profileId).toSet();

  int get unreadPendingCount =>
      _incomingChallenges.where((c) => c.isPendingAndActive).length;

  /// Returns the currently visible slide-down banner challenge (or null when
  /// actively recording a live take so performances are NEVER interrupted).
  PlayerChallengeRecord? get activeBannerChallenge {
    if (_isActivelyRecordingLiveTake) return null;
    final banner = _activeBannerChallenge;
    if (banner == null || !banner.isPendingAndActive) return null;
    return banner;
  }

  void _onAuthChanged() {
    final pid = currentProfileId;
    if (pid.isEmpty) {
      unawaited(disconnect());
    } else if (pid != _connectedProfileId) {
      unawaited(connectForCurrentUser());
    } else {
      // Avatar or handle may have changed — re-track presence once if signature differs.
      unawaited(_trackGlobalPresenceIfChanged());
    }
  }

  /// Connects once upon login for ALL user types (Email, Founder, 12 VIP Testers, Guests).
  Future<void> connectForCurrentUser() async {
    final pid = currentProfileId;
    if (pid.isEmpty) return;
    if (_connectedProfileId == pid && _presenceChannel != null) {
      await _trackGlobalPresenceIfChanged();
      return;
    }

    await disconnect();
    _connectedProfileId = pid;

    final client = supabaseOrNull;
    if (client == null) {
      notifyListeners();
      return;
    }

    // 1. Global Presence Channel: studio_lot_online_presence
    final presenceCh = client.channel(
      'studio_lot_online_presence',
      opts: const RealtimeChannelConfig(ack: true),
    );
    _presenceChannel = presenceCh;

    presenceCh.onPresenceSync((_) {
      _syncOnlineActorsFromPresence();
    }).subscribe((status, [error]) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await _trackGlobalPresenceIfChanged(force: true);
      }
    });

    // 2. Personal Challenge Inbox Channel: actor_inbox_<profileId>
    final inboxCh = client.channel(
      'actor_inbox_$pid',
      opts: const RealtimeChannelConfig(ack: true),
    );
    _inboxChannel = inboxCh;

    inboxCh
        .onBroadcast(
          event: 'challenge_received',
          callback: (payload) {
            final record = PlayerChallengeRecord.fromJson(payload);
            _handleIncomingChallenge(record);
          },
        )
        .onBroadcast(
          event: 'challenge_accepted',
          callback: (payload) {
            final challengeId = payload['challenge_id']?.toString() ?? '';
            final roomCode = payload['room_code']?.toString() ?? '';
            final matchMode = payload['match_mode']?.toString() ?? 'turn_duel';
            _handleOutgoingChallengeStatus(
              challengeId: challengeId,
              newStatus: 'accepted',
              roomCode: roomCode,
              matchMode: matchMode,
            );
          },
        )
        .onBroadcast(
          event: 'challenge_declined',
          callback: (payload) {
            final challengeId = payload['challenge_id']?.toString() ?? '';
            _handleOutgoingChallengeStatus(
              challengeId: challengeId,
              newStatus: 'declined',
            );
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'player_challenges',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'target_profile_id',
            value: pid,
          ),
          callback: (payload) {
            final record = PlayerChallengeRecord.fromJson(
              Map<String, dynamic>.from(payload.newRecord),
            );
            _handleIncomingChallenge(record);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'player_challenges',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'challenger_profile_id',
            value: pid,
          ),
          callback: (payload) {
            final rec = Map<String, dynamic>.from(payload.newRecord);
            final status = rec['status']?.toString() ?? '';
            if (status == 'accepted' || status == 'declined') {
              _handleOutgoingChallengeStatus(
                challengeId: rec['id']?.toString() ?? '',
                newStatus: status,
                roomCode: rec['room_code']?.toString() ?? '',
                matchMode: rec['match_mode']?.toString() ?? 'turn_duel',
              );
            }
          },
        )
        .subscribe();

    _startExpirySweepTimer();
    unawaited(refreshChallengesFromDb());
    unawaited(loadCoStars());
    notifyListeners();
  }

  Future<void> disconnect() async {
    _expirySweepTimer?.cancel();
    _expirySweepTimer = null;
    _connectedProfileId = null;
    _lastTrackedSignature = null;
    _activeBannerChallenge = null;

    final client = supabaseOrNull;
    final pCh = _presenceChannel;
    _presenceChannel = null;
    if (pCh != null) {
      try {
        await pCh.untrack();
      } catch (_) {}
      if (client != null) {
        try {
          await client.removeChannel(pCh);
        } catch (_) {}
      }
    }

    final iCh = _inboxChannel;
    _inboxChannel = null;
    if (iCh != null && client != null) {
      try {
        await client.removeChannel(iCh);
      } catch (_) {}
    }

    _onlineActors.clear();
    notifyListeners();
  }

  /// Suppresses popup challenge banners during active live camera takes.
  /// Any incoming challenges queue silently into [unreadPendingCount] until recording stops.
  void setActivelyRecordingLiveTake(bool recording) {
    if (_isActivelyRecordingLiveTake == recording) return;
    _isActivelyRecordingLiveTake = recording;
    if (recording) {
      unawaited(setAvailability('in_match'));
    } else {
      // Surface the newest still-active pending challenge if one arrived mid-take.
      final pending =
          _incomingChallenges.where((c) => c.isPendingAndActive).toList();
      if (pending.isNotEmpty) {
        _activeBannerChallenge = pending.first;
      }
      unawaited(
        setAvailability(_isLookingForMatch ? 'looking_for_match' : 'online'),
      );
    }
    notifyListeners();
  }

  Future<void> setAvailability(String nextAvailability) async {
    if (_availability == nextAvailability) return;
    _availability = nextAvailability;
    await _trackGlobalPresenceIfChanged();
    notifyListeners();
  }

  Future<void> toggleLookingForMatch(bool enabled) async {
    _isLookingForMatch = enabled;
    if (!_isActivelyRecordingLiveTake) {
      _availability = enabled ? 'looking_for_match' : 'online';
    }
    await _trackGlobalPresenceIfChanged(force: true);
    notifyListeners();

    final client = supabaseOrNull;
    final pid = currentProfileId;
    if (client != null &&
        pid.isNotEmpty &&
        RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(pid)) {
      try {
        await client.from('profiles').update(<String, dynamic>{
          'is_looking_for_match': enabled,
          'last_online_at': DateTime.now().toIso8601String(),
        }).eq('id', pid);
      } catch (_) {}
    }
  }

  Future<void> _trackGlobalPresenceIfChanged({bool force = false}) async {
    final ch = _presenceChannel;
    final pid = currentProfileId;
    if (ch == null || pid.isEmpty) return;

    final avatarId = AuthService.instance.currentUserAvatar;
    final handle = currentStageHandle;
    final rank = currentRankTitle;
    final platform = currentPlatformCode;
    final sig = '$pid|$handle|$avatarId|$rank|$platform|$_availability';
    if (!force && sig == _lastTrackedSignature) return;
    _lastTrackedSignature = sig;

    try {
      await ch.track(<String, dynamic>{
        'profile_id': pid,
        'stage_handle': handle,
        'avatar_id': avatarId,
        'rank_title': rank,
        'platform': platform,
        'availability': _availability,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  void _syncOnlineActorsFromPresence() {
    final ch = _presenceChannel;
    if (ch == null) return;
    try {
      final states = ch.presenceState();
      final byId = <String, StudioLotOnlineActor>{};
      for (final state in states) {
        for (final presence in state.presences) {
          final p = Map<String, dynamic>.from(presence.payload);
          final pid = (p['profile_id'] ?? '').toString().trim();
          if (pid.isEmpty) continue;
          byId[pid] = StudioLotOnlineActor(
            profileId: pid,
            stageHandle:
                (p['stage_handle'] ?? 'StageActor').toString().trim(),
            avatarId: (p['avatar_id'] ?? kFourteenAvatarArchetypes.first.id)
                .toString(),
            rankTitle:
                (p['rank_title'] ?? 'STUDIO NEWCOMER').toString(),
            platform: (p['platform'] ?? 'WEB').toString(),
            availability: (p['availability'] ?? 'online').toString(),
            updatedAt: DateTime.tryParse(p['updated_at']?.toString() ?? '') ??
                DateTime.now(),
          );
        }
      }
      _onlineActors
        ..clear()
        ..addAll(byId.values);
      notifyListeners();
    } catch (_) {}
  }

  void _startExpirySweepTimer() {
    _expirySweepTimer?.cancel();
    _expirySweepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      bool changed = false;
      for (int i = 0; i < _incomingChallenges.length; i++) {
        final c = _incomingChallenges[i];
        if (c.status == 'pending' && c.isExpired) {
          _incomingChallenges[i] = c.copyWith(status: 'expired');
          changed = true;
        }
      }
      for (int i = 0; i < _sentChallenges.length; i++) {
        final c = _sentChallenges[i];
        if (c.status == 'pending' && c.isExpired) {
          _sentChallenges[i] = c.copyWith(status: 'expired');
          changed = true;
        }
      }
      if (_activeBannerChallenge != null &&
          !_activeBannerChallenge!.isPendingAndActive) {
        _activeBannerChallenge = null;
        changed = true;
      }
      if (changed ||
          _activeBannerChallenge != null ||
          _incomingChallenges.any((c) => c.isPendingAndActive) ||
          _sentChallenges.any((c) => c.isPendingAndActive)) {
        notifyListeners();
      }
    });
  }

  void _handleIncomingChallenge(PlayerChallengeRecord record) {
    if (record.challengerProfileId == currentProfileId) return;
    final idx = _incomingChallenges.indexWhere((c) => c.id == record.id);
    if (idx >= 0) {
      _incomingChallenges[idx] = record;
    } else {
      _incomingChallenges.insert(0, record);
      if (record.isPendingAndActive) {
        if (!_isActivelyRecordingLiveTake) {
          _activeBannerChallenge = record;
          HapticFeedback.heavyImpact();
          unawaited(SoundstageAudioController.instance.playTransitionBrassHit());
        }
      }
    }
    notifyListeners();
  }

  void _handleOutgoingChallengeStatus({
    required String challengeId,
    required String newStatus,
    String? roomCode,
    String? matchMode,
  }) {
    String resolvedRoom = roomCode ?? '';
    String resolvedMode = matchMode ?? 'turn_duel';
    for (int i = 0; i < _sentChallenges.length; i++) {
      if (_sentChallenges[i].id == challengeId) {
        if (resolvedRoom.isEmpty) resolvedRoom = _sentChallenges[i].roomCode;
        resolvedMode = _sentChallenges[i].matchMode;
        _sentChallenges[i] = _sentChallenges[i].copyWith(status: newStatus);
      }
    }
    notifyListeners();

    if (newStatus == 'accepted' && resolvedRoom.length == 6) {
      HapticFeedback.heavyImpact();
      unawaited(SoundstageAudioController.instance.playPremiereStinger());
      onAcceptedChallengeRoomReady?.call(resolvedRoom, resolvedMode, true);
    }
  }

  void dismissBannerOnly() {
    _activeBannerChallenge = null;
    notifyListeners();
  }

  Future<void> refreshChallengesFromDb() async {
    final client = supabaseOrNull;
    final pid = currentProfileId;
    if (client == null || pid.isEmpty) return;
    try {
      final incomingRows = await client
          .from('player_challenges')
          .select()
          .eq('target_profile_id', pid)
          .order('created_at', ascending: false)
          .limit(20);
      if (incomingRows is List) {
        _incomingChallenges
          ..clear()
          ..addAll(
            incomingRows.whereType<Map>().map(
                  (r) => PlayerChallengeRecord.fromJson(
                    Map<String, dynamic>.from(r),
                  ),
                ),
          );
      }

      final sentRows = await client
          .from('player_challenges')
          .select()
          .eq('challenger_profile_id', pid)
          .order('created_at', ascending: false)
          .limit(20);
      if (sentRows is List) {
        _sentChallenges
          ..clear()
          ..addAll(
            sentRows.whereType<Map>().map(
                  (r) => PlayerChallengeRecord.fromJson(
                    Map<String, dynamic>.from(r),
                  ),
                ),
          );
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Safe public `@handle` search querying ONLY non-sensitive public fields via RPC.
  Future<List<PublicActorListing>> searchPublicActors(String query) async {
    final client = supabaseOrNull;
    final myId = currentProfileId;
    if (client == null) return const <PublicActorListing>[];
    try {
      final rows = await client.rpc(
        'search_public_actors',
        params: <String, dynamic>{
          'p_query': query.trim(),
          'p_limit': 25,
        },
      );
      if (rows is List) {
        return rows
            .whereType<Map>()
            .map((raw) {
              final r = Map<String, dynamic>.from(raw);
              return PublicActorListing(
                profileId: (r['profile_id'] ?? '').toString(),
                stageHandle: (r['stage_handle'] ?? 'StageActor').toString(),
                avatarId: (r['avatar_id'] ?? kFourteenAvatarArchetypes.first.id)
                    .toString(),
                careerRank: (r['career_rank'] ?? 'STUDIO NEWCOMER').toString(),
                isLookingForMatch: r['is_looking_for_match'] == true,
                lastOnlineAt:
                    DateTime.tryParse(r['last_online_at']?.toString() ?? '') ??
                        DateTime.now(),
              );
            })
            .where((a) => a.profileId.isNotEmpty && a.profileId != myId)
            .toList(growable: false);
      }
    } catch (_) {}
    return const <PublicActorListing>[];
  }

  Future<void> loadCoStars() async {
    final client = supabaseOrNull;
    final pid = currentProfileId;
    if (client == null || pid.isEmpty) return;
    try {
      final rows = await client
          .from('actor_friendships')
          .select()
          .eq('owner_profile_id', pid)
          .order('created_at', ascending: false);
      if (rows is List) {
        _coStars
          ..clear()
          ..addAll(
            rows.whereType<Map>().map((raw) {
              final r = Map<String, dynamic>.from(raw);
              return PublicActorListing(
                profileId: (r['friend_profile_id'] ?? '').toString(),
                stageHandle: (r['friend_handle'] ?? 'Co-Star').toString(),
                avatarId: (r['friend_avatar_id'] ??
                        kFourteenAvatarArchetypes.first.id)
                    .toString(),
                careerRank: 'CO-STAR',
                lastOnlineAt:
                    DateTime.tryParse(r['created_at']?.toString() ?? '') ??
                        DateTime.now(),
              );
            }),
          );
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> toggleCoStar({
    required String targetProfileId,
    required String targetHandle,
    required String targetAvatarId,
  }) async {
    final pid = currentProfileId;
    if (pid.isEmpty || targetProfileId.isEmpty || targetProfileId == pid) {
      return;
    }
    HapticFeedback.selectionClick();
    final exists = _coStars.any((c) => c.profileId == targetProfileId);
    final client = supabaseOrNull;

    if (exists) {
      _coStars.removeWhere((c) => c.profileId == targetProfileId);
      notifyListeners();
      if (client != null) {
        try {
          await client
              .from('actor_friendships')
              .delete()
              .eq('owner_profile_id', pid)
              .eq('friend_profile_id', targetProfileId);
        } catch (_) {}
      }
    } else {
      _coStars.insert(
        0,
        PublicActorListing(
          profileId: targetProfileId,
          stageHandle: targetHandle,
          avatarId: targetAvatarId,
          careerRank: 'CO-STAR',
          lastOnlineAt: DateTime.now(),
        ),
      );
      notifyListeners();
      if (client != null) {
        try {
          await client.from('actor_friendships').upsert(
            <String, dynamic>{
              'owner_profile_id': pid,
              'friend_profile_id': targetProfileId,
              'friend_handle': targetHandle,
              'friend_avatar_id': targetAvatarId,
            },
            onConflict: 'owner_profile_id,friend_profile_id',
          );
        } catch (_) {}
      }
    }
  }

  /// Creates a real 6-digit lobby in `public.lobbies`, inserts into `public.player_challenges`,
  /// and broadcasts `'challenge_received'` directly to `actor_inbox_<targetProfileId>`.
  Future<PlayerChallengeRecord?> sendChallenge({
    required String targetProfileId,
    required String targetHandle,
    required String matchMode,
    required String sceneCategory,
    required bool enableCurveball,
    required bool enableStoneFaced,
  }) async {
    final pid = currentProfileId;
    if (pid.isEmpty || targetProfileId.isEmpty || targetProfileId == pid) {
      return null;
    }

    final roomCode = LobbyRealtimeManager.generateSixDigitCode();
    final expiresAt = DateTime.now().add(const Duration(seconds: 60));
    final client = supabaseOrNull;

    PlayerChallengeRecord record = PlayerChallengeRecord(
      id: 'ch_${DateTime.now().microsecondsSinceEpoch}',
      challengerProfileId: pid,
      challengerHandle: currentStageHandle,
      challengerAvatarId: AuthService.instance.currentUserAvatar,
      challengerPlatform: currentPlatformCode,
      targetProfileId: targetProfileId,
      targetHandle: targetHandle,
      roomCode: roomCode,
      matchMode: matchMode,
      sceneCategory: sceneCategory,
      enableCurveball: enableCurveball,
      enableStoneFaced: enableStoneFaced,
      status: 'pending',
      expiresAt: expiresAt,
      createdAt: DateTime.now(),
    );

    if (client != null) {
      try {
        // 1. Create real 6-digit lobby row so both actors join the exact room immediately.
        await client.from('lobbies').insert(<String, dynamic>{
          'room_code': roomCode,
          'host_id': pid,
          'status': 'waiting',
          'mode': matchMode,
          'active_stage_step': 'ready_green_room',
          'current_round': 1,
          'active_turn_index': 0,
        });
      } catch (_) {}

      try {
        // 2. Insert persisted challenge record into public.player_challenges.
        final inserted = await client
            .from('player_challenges')
            .insert(<String, dynamic>{
              'challenger_profile_id': pid,
              'challenger_handle': currentStageHandle,
              'challenger_avatar_id': AuthService.instance.currentUserAvatar,
              'challenger_platform': currentPlatformCode,
              'target_profile_id': targetProfileId,
              'target_handle': targetHandle,
              'room_code': roomCode,
              'match_mode': matchMode,
              'scene_category': sceneCategory,
              'enable_curveball': enableCurveball,
              'enable_stone_faced': enableStoneFaced,
              'status': 'pending',
              'expires_at': expiresAt.toIso8601String(),
            })
            .select()
            .single();
        record = PlayerChallengeRecord.fromJson(
          Map<String, dynamic>.from(inserted as Map),
        );
      } catch (_) {}

      // 3. Broadcast instantly to target's personal inbox channel.
      await _sendOneShotInboxBroadcast(
        targetProfileId: targetProfileId,
        event: 'challenge_received',
        payload: record.toJson(),
      );
    }

    _sentChallenges.insert(0, record);
    notifyListeners();
    return record;
  }

  /// Accepts an incoming challenge, updates DB, notifies challenger, and launches both actors
  /// straight into the synchronized 6-digit Green Room.
  Future<void> acceptChallenge(PlayerChallengeRecord challenge) async {
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playPremiereStinger());

    final updated = challenge.copyWith(status: 'accepted');
    _replaceIncoming(updated);
    if (_activeBannerChallenge?.id == challenge.id) {
      _activeBannerChallenge = null;
    }
    notifyListeners();

    final client = supabaseOrNull;
    if (client != null) {
      try {
        await client
            .from('player_challenges')
            .update(<String, dynamic>{
              'status': 'accepted',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', challenge.id);
      } catch (_) {}

      await _sendOneShotInboxBroadcast(
        targetProfileId: challenge.challengerProfileId,
        event: 'challenge_accepted',
        payload: <String, dynamic>{
          'challenge_id': challenge.id,
          'room_code': challenge.roomCode,
          'match_mode': challenge.matchMode,
          'accepted_by': currentStageHandle,
        },
      );
    }

    onAcceptedChallengeRoomReady?.call(
      challenge.roomCode,
      challenge.matchMode,
      false,
    );
  }

  Future<void> declineChallenge(PlayerChallengeRecord challenge) async {
    HapticFeedback.lightImpact();
    unawaited(SoundstageAudioController.instance.playClickSfx());

    _replaceIncoming(challenge.copyWith(status: 'declined'));
    if (_activeBannerChallenge?.id == challenge.id) {
      _activeBannerChallenge = null;
    }
    notifyListeners();

    final client = supabaseOrNull;
    if (client != null) {
      try {
        await client
            .from('player_challenges')
            .update(<String, dynamic>{
              'status': 'declined',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', challenge.id);
      } catch (_) {}

      await _sendOneShotInboxBroadcast(
        targetProfileId: challenge.challengerProfileId,
        event: 'challenge_declined',
        payload: <String, dynamic>{
          'challenge_id': challenge.id,
          'declined_by': currentStageHandle,
        },
      );
    }
  }

  Future<void> cancelSentChallenge(PlayerChallengeRecord challenge) async {
    HapticFeedback.lightImpact();
    for (int i = 0; i < _sentChallenges.length; i++) {
      if (_sentChallenges[i].id == challenge.id) {
        _sentChallenges[i] = challenge.copyWith(status: 'cancelled');
      }
    }
    notifyListeners();

    final client = supabaseOrNull;
    if (client != null) {
      try {
        await client
            .from('player_challenges')
            .update(<String, dynamic>{
              'status': 'cancelled',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', challenge.id);
      } catch (_) {}
    }
  }

  void _replaceIncoming(PlayerChallengeRecord updated) {
    final idx = _incomingChallenges.indexWhere((c) => c.id == updated.id);
    if (idx >= 0) {
      _incomingChallenges[idx] = updated;
    }
  }

  Future<void> _sendOneShotInboxBroadcast({
    required String targetProfileId,
    required String event,
    required Map<String, dynamic> payload,
  }) async {
    final client = supabaseOrNull;
    if (client == null || targetProfileId.isEmpty) return;
    final ch = client.channel('actor_inbox_$targetProfileId');
    final completer = Completer<void>();
    ch.subscribe((status, [error]) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        try {
          await ch.sendBroadcastMessage(event: event, payload: payload);
        } catch (_) {}
        if (!completer.isCompleted) completer.complete();
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        if (!completer.isCompleted) completer.complete();
      }
    });
    try {
      await completer.future.timeout(const Duration(seconds: 3));
    } catch (_) {}
    try {
      await client.removeChannel(ch);
    } catch (_) {}
  }
}
