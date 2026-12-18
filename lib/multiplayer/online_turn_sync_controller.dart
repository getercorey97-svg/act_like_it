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
import 'universal_step_ack_engine.dart';

/// Authoritative per-actor and room-wide step state for Online Cross-Internet Multiplayer.
enum OnlineActorStep {
  readyGreenRoom('ready_green_room', 'READY', 'READY'),
  onDeck('on_deck', 'ON DECK · NEXT', 'ON DECK'),
  stageCall5s('stage_call_5s', 'STAGE CALL · 5s', 'STAGE CALL'),
  preRoll('pre_roll', 'PRE-ROLL', 'PRE-ROLL'),
  performingLive('performing_live', 'ACTING LIVE', 'ACTING LIVE'),
  curveballActive('curveball_active', 'CURVEBALL!', 'CURVEBALL!'),
  aiJudging('ai_judging', 'AI JUDGING', 'AI JUDGING...'),
  peerVoting('peer_voting', 'PEER VOTING', 'PEER VOTING'),
  verdictReveal('verdict_reveal', 'SCORECARD', 'SCORECARD'),
  turnDone('turn_done', 'DONE · WRAPPED', 'DONE'),
  inDressingRoom('in_dressing_room', 'DRESSING ROOM', 'DRESSING ROOM'),
  roundFinale('round_finale', 'AWARDS FINALE', 'AWARDS FINALE');

  final String dbKey;
  final String label;
  final String shortLabel;

  const OnlineActorStep(this.dbKey, this.label, this.shortLabel);

  static OnlineActorStep fromKey(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final step in OnlineActorStep.values) {
      if (step.dbKey == normalized || step.name.toLowerCase() == normalized) {
        return step;
      }
    }
    return OnlineActorStep.readyGreenRoom;
  }

  /// Normalized 0.0 -> 1.0 progress for the Live Stage Status Monitor progress bar.
  double get stageProgressFraction {
    switch (this) {
      case OnlineActorStep.readyGreenRoom:
      case OnlineActorStep.inDressingRoom:
      case OnlineActorStep.onDeck:
        return 0.05;
      case OnlineActorStep.stageCall5s:
        return 0.16;
      case OnlineActorStep.preRoll:
        return 0.28;
      case OnlineActorStep.performingLive:
        return 0.56;
      case OnlineActorStep.curveballActive:
        return 0.72;
      case OnlineActorStep.aiJudging:
      case OnlineActorStep.peerVoting:
        return 0.86;
      case OnlineActorStep.verdictReveal:
        return 0.94;
      case OnlineActorStep.turnDone:
      case OnlineActorStep.roundFinale:
        return 1.0;
    }
  }
}

/// Normalizes cross-platform tags into crisp compact labels (`AND`, `iOS`, `WEB`).
String resolveCompactPlatformTag([String? rawPlatform]) {
  final raw = (rawPlatform ?? CrossPlatformRuntime.platformKey).toLowerCase();
  if (raw.contains('android') || raw.contains('and')) return 'AND';
  if (raw.contains('ios') || raw.contains('iphone') || raw.contains('ipad')) {
    return 'iOS';
  }
  return 'WEB';
}

/// Snapshot of a single cast member inside an online room turn order.
class OnlineCastMember {
  final String profileId;
  final String stageHandle;
  final String avatarId;
  final String platformTag;
  final int turnOrder;
  final OnlineActorStep step;
  final bool hasFinishedTurn;
  final double? roundScore;
  final bool isHost;
  final bool isConnected;
  final DateTime lastSeenAt;

  const OnlineCastMember({
    required this.profileId,
    required this.stageHandle,
    required this.avatarId,
    required this.platformTag,
    required this.turnOrder,
    required this.step,
    this.hasFinishedTurn = false,
    this.roundScore,
    this.isHost = false,
    this.isConnected = true,
    required this.lastSeenAt,
  });

  OnlineCastMember copyWith({
    String? stageHandle,
    String? avatarId,
    String? platformTag,
    int? turnOrder,
    OnlineActorStep? step,
    bool? hasFinishedTurn,
    double? roundScore,
    bool clearRoundScore = false,
    bool? isHost,
    bool? isConnected,
    DateTime? lastSeenAt,
  }) {
    return OnlineCastMember(
      profileId: profileId,
      stageHandle: stageHandle ?? this.stageHandle,
      avatarId: avatarId ?? this.avatarId,
      platformTag: platformTag ?? this.platformTag,
      turnOrder: turnOrder ?? this.turnOrder,
      step: step ?? this.step,
      hasFinishedTurn: hasFinishedTurn ?? this.hasFinishedTurn,
      roundScore: clearRoundScore ? null : (roundScore ?? this.roundScore),
      isHost: isHost ?? this.isHost,
      isConnected: isConnected ?? this.isConnected,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'profile_id': profileId,
        'stage_handle': stageHandle,
        'avatar_id': avatarId,
        'platform': platformTag,
        'turn_order': turnOrder,
        'player_step': step.dbKey,
        'has_finished_turn': hasFinishedTurn,
        if (roundScore != null) 'round_score': roundScore,
        'is_host': isHost,
        'is_connected': isConnected,
        'last_seen_at': lastSeenAt.toIso8601String(),
      };

  factory OnlineCastMember.fromJson(Map<String, dynamic> json, int fallbackIdx) {
    final pid = (json['profile_id'] ?? json['user_id'] ?? '').toString();
    final handle = (json['stage_handle'] ??
            json['display_name'] ??
            json['username'] ??
            'StageActor')
        .toString();
    final avatar = (json['avatar_id'] ??
            json['avatar_archetype'] ??
            kFourteenAvatarArchetypes.first.id)
        .toString();
    final rawScore = json['round_score'];
    return OnlineCastMember(
      profileId: pid,
      stageHandle: handle.isEmpty ? 'StageActor' : handle,
      avatarId: avatar.isEmpty ? kFourteenAvatarArchetypes.first.id : avatar,
      platformTag: resolveCompactPlatformTag(
        (json['platform'] ?? json['platform_badge'])?.toString(),
      ),
      turnOrder: (json['turn_order'] as num?)?.toInt() ?? fallbackIdx,
      step: OnlineActorStep.fromKey(json['player_step']?.toString()),
      hasFinishedTurn: json['has_finished_turn'] == true,
      roundScore: rawScore is num ? rawScore.toDouble() : null,
      isHost: json['is_host'] == true,
      isConnected: json['is_connected'] != false,
      lastSeenAt: DateTime.tryParse(json['last_seen_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// Quick Backstage Dressing Room hype/chat chip message.
class BackstageChatMessage {
  final String senderProfileId;
  final String senderHandle;
  final String text;
  final DateTime sentAt;

  const BackstageChatMessage({
    required this.senderProfileId,
    required this.senderHandle,
    required this.text,
    required this.sentAt,
  });
}

/// Single authoritative source of truth for Online Cross-Internet Multiplayer rooms.
///
/// Uses a hybrid Realtime strategy:
/// - **Supabase Broadcast** on `soundstage_room_<roomCode>` for instant (<150ms)
///   turn/step transitions, Stage Call notifications, and `🎬 CUT! @HANDLE IS DONE` toasts.
/// - **Supabase Postgres persistence** on `public.lobbies` + `public.lobby_players`
///   for key turn milestones so late-reconnecting devices hydrate cleanly.
/// - **Supabase Presence** strictly on join, step/role change, and leave (never inside
///   countdown timers) to power the 15-second active-actor disconnect guard.
class OnlineTurnSyncController extends ChangeNotifier {
  static final Map<String, OnlineTurnSyncController> _activeRegistry =
      <String, OnlineTurnSyncController>{};

  static OnlineTurnSyncController obtainForSession({
    required LobbySession session,
    required String localProfileId,
    required String localStageHandle,
    bool isDuetSimultaneous = false,
  }) {
    final key = session.roomCode.trim();
    final existing = _activeRegistry[key];
    if (existing != null && !existing._isDisposed) {
      existing.syncLobbySession(session);
      return existing;
    }
    final created = OnlineTurnSyncController(
      lobbySession: session,
      localProfileId: localProfileId,
      localStageHandle: localStageHandle,
      isDuetSimultaneous: isDuetSimultaneous,
    );
    _activeRegistry[key] = created;
    return created;
  }

  static OnlineTurnSyncController? findActive(String roomCode) {
    final found = _activeRegistry[roomCode.trim()];
    if (found == null || found._isDisposed) return null;
    return found;
  }

  static void releaseRoom(String roomCode) {
    final removed = _activeRegistry.remove(roomCode.trim());
    if (removed != null && !removed._isDisposed) {
      removed.dispose();
    }
  }

  LobbySession _session;
  final String localProfileId;
  final String localStageHandle;
  final bool isDuetSimultaneous;

  RealtimeChannel? _channel;
  bool _isConnected = false;
  bool _isDisposed = false;

  int _currentRound = 1;
  int _activeTurnIndex = 0;
  OnlineActorStep _activeStageStep = OnlineActorStep.readyGreenRoom;
  int _stageTimerSecondsLeft = 0;
  List<OnlineCastMember> _castOrder = <OnlineCastMember>[];
  final List<BackstageChatMessage> _backstageMessages =
      <BackstageChatMessage>[];

  // Synchronized 2.5s "🎬 CUT! @HANDLE IS DONE" toast state
  String? _activeToastMessage;
  Timer? _toastTimer;

  // Stage 1 ("ON DECK") alert tracking so we only chime once per turn
  String? _lastOnDeckAlertTurnKey;
  bool _onDeckAlertBannerVisible = false;

  // Stage 2 ("5-SECOND STAGE CALL") overlay state
  bool _stageCallOverlayActive = false;
  int _stageCallSecondsLeft = 5;
  Timer? _stageCallTimer;
  VoidCallback? onAutoLaunchStageFromCall;

  // Stage 3 (15-second Active Actor Disconnect / Ghost Recovery guard)
  String? _disconnectedActiveProfileId;
  String? _disconnectedActiveHandle;
  int _disconnectCountdownSeconds = 0;
  Timer? _disconnectGuardTimer;

  OnlineTurnSyncController({
    required LobbySession lobbySession,
    required this.localProfileId,
    required this.localStageHandle,
    this.isDuetSimultaneous = false,
  }) : _session = lobbySession {
    _initializeCastFromSession(lobbySession);
  }

  LobbySession get session => _session;
  String get roomCode => _session.roomCode;
  String get lobbyId => _session.id;
  bool get isConnected => _isConnected;
  int get currentRound => _currentRound;
  int get activeTurnIndex => _activeTurnIndex;
  OnlineActorStep get activeStageStep => _activeStageStep;
  int get stageTimerSecondsLeft => _stageTimerSecondsLeft;
  List<OnlineCastMember> get castOrder =>
      List<OnlineCastMember>.unmodifiable(_castOrder);
  List<BackstageChatMessage> get backstageMessages =>
      List<BackstageChatMessage>.unmodifiable(_backstageMessages);
  String? get activeToastMessage => _activeToastMessage;
  bool get onDeckAlertBannerVisible => _onDeckAlertBannerVisible;
  bool get stageCallOverlayActive => _stageCallOverlayActive;
  int get stageCallSecondsLeft => _stageCallSecondsLeft;
  String? get disconnectedActiveHandle => _disconnectedActiveHandle;
  int get disconnectCountdownSeconds => _disconnectCountdownSeconds;
  bool get isActiveActorDisconnected => _disconnectedActiveProfileId != null;

  bool get isLocalHost {
    if (_session.hostId == localProfileId) return true;
    for (final m in _castOrder) {
      if (m.profileId == localProfileId && m.isHost) return true;
    }
    return false;
  }

  OnlineCastMember? get activeActor {
    if (_castOrder.isEmpty) return null;
    final int idx = _activeTurnIndex.clamp(0, _castOrder.length - 1).toInt();
    return _castOrder[idx];
  }

  OnlineCastMember? get nextOnDeckActor {
    if (_castOrder.length < 2) return null;
    for (int offset = 1; offset < _castOrder.length; offset++) {
      final int idx = (_activeTurnIndex + offset) % _castOrder.length;
      if (!_castOrder[idx].hasFinishedTurn) {
        return _castOrder[idx];
      }
    }
    return null;
  }

  OnlineCastMember? get localMember {
    for (final m in _castOrder) {
      if (m.profileId == localProfileId) return m;
    }
    return null;
  }

  bool get isLocalActorOnStage {
    final active = activeActor;
    if (active == null) return false;
    if (active.profileId == localProfileId) return true;
    // In 2-player Screen Test Duet mode, both Lead A (index 0) and Lead B (index 1) perform together.
    if (isDuetSimultaneous && _castOrder.length >= 2) {
      return _castOrder[0].profileId == localProfileId ||
          _castOrder[1].profileId == localProfileId;
    }
    return false;
  }

  bool get isLocalActorOnDeck {
    if (isLocalActorOnStage) return false;
    final next = nextOnDeckActor;
    return next != null &&
        next.profileId == localProfileId &&
        !next.hasFinishedTurn;
  }

  bool get allPlayersFinished =>
      _castOrder.isNotEmpty && _castOrder.every((m) => m.hasFinishedTurn);

  int get finishedCount => _castOrder.where((m) => m.hasFinishedTurn).length;

  /// True when the lobby is an internet multiplayer session with 2+ human actors
  /// (as opposed to single-player Story/Quick Play or local Couch Pass-and-Play).
  static bool isOnlineMultiplayerLobby(LobbySession session) {
    if (session.players.length < 2) return false;
    final realRemoteOrOnlineActors = session.players.where((p) {
      final uid = p.userId;
      return !uid.startsWith('local-player-') &&
          !uid.startsWith('local_p_') &&
          !uid.startsWith('ai-costar-');
    }).length;
    return realRemoteOrOnlineActors >= 2;
  }

  void _initializeCastFromSession(LobbySession session) {
    final now = DateTime.now();
    final List<OnlineCastMember> built = <OnlineCastMember>[];
    for (int i = 0; i < session.players.length; i++) {
      final p = session.players[i];
      final bool isLocal = p.userId == localProfileId;
      final bool isActiveIdx = i == session.currentPlayerIndex;
      built.add(
        OnlineCastMember(
          profileId: p.userId,
          stageHandle: p.displayName.isEmpty ? 'Actor ${i + 1}' : p.displayName,
          avatarId: isLocal
              ? AuthService.instance.currentUserAvatar
              : (p.avatarArchetypeId.isNotEmpty
                  ? p.avatarArchetypeId
                  : kFourteenAvatarArchetypes[
                          i % kFourteenAvatarArchetypes.length]
                      .id),
          platformTag: isLocal
              ? resolveCompactPlatformTag()
              : resolveCompactPlatformTag(p.platformBadge),
          turnOrder: i,
          step: session.status == 'performing'
              ? (isActiveIdx
                  ? OnlineActorStep.preRoll
                  : (i == session.currentPlayerIndex + 1
                      ? OnlineActorStep.onDeck
                      : OnlineActorStep.inDressingRoom))
              : OnlineActorStep.readyGreenRoom,
          hasFinishedTurn: false,
          roundScore:
              p.compositeScore > 0 ? p.compositeScore : null,
          isHost: p.isHost || p.userId == session.hostId,
          isConnected: true,
          lastSeenAt: now,
        ),
      );
    }

    if (built.isEmpty) {
      built.add(
        OnlineCastMember(
          profileId: localProfileId,
          stageHandle: localStageHandle,
          avatarId: AuthService.instance.currentUserAvatar,
          platformTag: resolveCompactPlatformTag(),
          turnOrder: 0,
          step: OnlineActorStep.readyGreenRoom,
          isHost: true,
          isConnected: true,
          lastSeenAt: now,
        ),
      );
    }

    _castOrder = built;
    _currentRound = math.max(1, session.roundNumber);
    _activeTurnIndex =
        session.currentPlayerIndex.clamp(0, _castOrder.length - 1).toInt();
    _activeStageStep = session.status == 'performing'
        ? OnlineActorStep.preRoll
        : OnlineActorStep.readyGreenRoom;
  }

  void syncLobbySession(LobbySession updated) {
    _session = updated;
    if (_castOrder.isEmpty && updated.players.isNotEmpty) {
      _initializeCastFromSession(updated);
    } else if (updated.players.isNotEmpty) {
      final existingById = <String, OnlineCastMember>{
        for (final m in _castOrder) m.profileId: m,
      };
      final merged = <OnlineCastMember>[];
      for (int i = 0; i < updated.players.length; i++) {
        final p = updated.players[i];
        final prev = existingById[p.userId];
        if (prev != null) {
          merged.add(
            prev.copyWith(
              turnOrder: i,
              stageHandle:
                  p.displayName.isNotEmpty ? p.displayName : prev.stageHandle,
              avatarId: p.userId == localProfileId
                  ? AuthService.instance.currentUserAvatar
                  : prev.avatarId,
            ),
          );
        } else {
          merged.add(
            OnlineCastMember(
              profileId: p.userId,
              stageHandle:
                  p.displayName.isNotEmpty ? p.displayName : 'Actor ${i + 1}',
              avatarId: p.avatarArchetypeId.isNotEmpty
                  ? p.avatarArchetypeId
                  : kFourteenAvatarArchetypes[
                          i % kFourteenAvatarArchetypes.length]
                      .id,
              platformTag: resolveCompactPlatformTag(p.platformBadge),
              turnOrder: i,
              step: OnlineActorStep.inDressingRoom,
              isHost: p.isHost || p.userId == updated.hostId,
              isConnected: true,
              lastSeenAt: DateTime.now(),
            ),
          );
        }
      }
      _castOrder = merged;
    }
    _notifySafely();
  }

  /// Connects to `soundstage_room_<roomCode>` using Broadcast + Presence + DB hydration.
  Future<void> connect() async {
    if (_isDisposed || _channel != null) return;
    final client = supabaseOrNull;
    if (client == null) {
      _isConnected = true;
      _notifySafely();
      return;
    }

    await hydrateFromDatabase();

    final channel = client.channel(
      'soundstage_room_${_session.roomCode}',
      opts: const RealtimeChannelConfig(ack: true),
    );
    _channel = channel;

    channel
        .onBroadcast(
          event: 'turn_state_sync',
          callback: (payload) => _applyTurnStatePayload(payload),
        )
        .onBroadcast(
          event: 'step_progress',
          callback: (payload) => _applyStepProgressPayload(payload),
        )
        .onBroadcast(
          event: 'actor_wrapped',
          callback: (payload) => _applyActorWrappedPayload(payload),
        )
        .onBroadcast(
          event: 'stage_call',
          callback: (payload) => _applyStageCallPayload(payload),
        )
        .onBroadcast(
          event: 'host_skip_turn',
          callback: (payload) => _applyTurnStatePayload(payload),
        )
        .onBroadcast(
          event: 'backstage_hype',
          callback: (payload) {
            if (_isDisposed) return;
            final senderId = payload['sender_profile_id']?.toString() ?? '';
            final senderHandle =
                payload['sender_handle']?.toString() ?? 'Co-Star';
            final text = payload['text']?.toString() ?? '';
            if (text.trim().isEmpty) return;
            _appendBackstageMessage(
              BackstageChatMessage(
                senderProfileId: senderId,
                senderHandle: senderHandle,
                text: text.trim(),
                sentAt: DateTime.now(),
              ),
            );
          },
        )
        .onBroadcast(
          event: 'avatar_updated',
          callback: (payload) {
            if (_isDisposed) return;
            final pid = payload['profile_id']?.toString() ?? '';
            final avatarId = payload['avatar_id']?.toString() ?? '';
            if (pid.isEmpty || avatarId.isEmpty) return;
            _castOrder = _castOrder
                .map((m) =>
                    m.profileId == pid ? m.copyWith(avatarId: avatarId) : m)
                .toList(growable: false);
            _notifySafely();
          },
        )
        .onBroadcast(
          event: 'next_round_sync',
          callback: (payload) => _applyTurnStatePayload(payload),
        )
        .onBroadcast(
          event: 'step_ack_event',
          callback: (payload) {
            if (_isDisposed) return;
            UniversalStepAckBus.instance.receiveRemoteAck(payload);
          },
        )
        .onPresenceSync((_) => _reconcilePresence())
        .onPresenceLeave((_) => _reconcilePresence())
        .subscribe((status, [error]) async {
          if (status == RealtimeSubscribeStatus.subscribed && !_isDisposed) {
            _isConnected = true;
            UniversalStepAckBus.instance.onlineBroadcastHook =
                _broadcastStepAckEvent;
            await _trackPresenceState();
            _notifySafely();
          }
        });
  }

  /// Hydrates turn state from `public.lobbies` & `public.lobby_players` on join/reconnect.
  Future<void> hydrateFromDatabase() async {
    final client = supabaseOrNull;
    if (client == null || _isDisposed) return;
    try {
      final lobbyRow = await client
          .from('lobbies')
          .select(
            'id, current_round, active_turn_index, active_actor_profile_id, '
            'active_stage_step, turn_order_json',
          )
          .eq('room_code', _session.roomCode)
          .maybeSingle();

      if (lobbyRow != null) {
        _currentRound =
            math.max(1, (lobbyRow['current_round'] as num?)?.toInt() ?? 1);
        final rawOrder = lobbyRow['turn_order_json'];
        if (rawOrder is List && rawOrder.isNotEmpty) {
          final parsed = <OnlineCastMember>[];
          for (int i = 0; i < rawOrder.length; i++) {
            final item = rawOrder[i];
            if (item is Map) {
              parsed.add(
                OnlineCastMember.fromJson(Map<String, dynamic>.from(item), i),
              );
            }
          }
          if (parsed.isNotEmpty) {
            _castOrder = parsed;
          }
        }
        if (_castOrder.isNotEmpty) {
          final int rawIdx =
              (lobbyRow['active_turn_index'] as num?)?.toInt() ?? 0;
          _activeTurnIndex = rawIdx.clamp(0, _castOrder.length - 1).toInt();
        }
        _activeStageStep = OnlineActorStep.fromKey(
          lobbyRow['active_stage_step']?.toString(),
        );
      }

      if (_session.id.isNotEmpty &&
          RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(_session.id)) {
        final playerRows = await client
            .from('lobby_players')
            .select(
              'user_id, profile_id, stage_handle, avatar_id, platform, '
              'turn_order, player_step, has_finished_turn, round_score, is_host',
            )
            .eq('lobby_id', _session.id)
            .order('turn_order', ascending: true);

        if (playerRows is List && playerRows.isNotEmpty) {
          final byId = <String, Map<String, dynamic>>{};
          for (final row in playerRows) {
            if (row is Map) {
              final map = Map<String, dynamic>.from(row);
              final pid =
                  (map['profile_id'] ?? map['user_id'] ?? '').toString();
              if (pid.isNotEmpty) byId[pid] = map;
            }
          }
          if (byId.isNotEmpty && _castOrder.isNotEmpty) {
            _castOrder = _castOrder.map((m) {
              final row = byId[m.profileId];
              if (row == null) return m;
              final scoreVal = row['round_score'];
              return m.copyWith(
                stageHandle: (row['stage_handle']?.toString().isNotEmpty == true)
                    ? row['stage_handle'].toString()
                    : m.stageHandle,
                avatarId: (row['avatar_id']?.toString().isNotEmpty == true)
                    ? row['avatar_id'].toString()
                    : m.avatarId,
                platformTag: resolveCompactPlatformTag(
                  row['platform']?.toString() ?? m.platformTag,
                ),
                step: OnlineActorStep.fromKey(
                  row['player_step']?.toString() ?? m.step.dbKey,
                ),
                hasFinishedTurn:
                    row['has_finished_turn'] == true || m.hasFinishedTurn,
                roundScore: scoreVal is num
                    ? scoreVal.toDouble()
                    : m.roundScore,
              );
            }).toList(growable: false);
          }
        }
      }
      _evaluateOnDeckAlert();
      _notifySafely();
    } catch (_) {
      // Offline / local fallback preserves in-memory roster cleanly.
    }
  }

  /// Tracks Supabase Presence ONLY on join, role/step change, or avatar change.
  Future<void> _trackPresenceState() async {
    final ch = _channel;
    if (ch == null || _isDisposed) return;
    try {
      await ch.track(<String, dynamic>{
        'profile_id': localProfileId,
        'stage_handle': localStageHandle,
        'avatar_id': AuthService.instance.currentUserAvatar,
        'platform': resolveCompactPlatformTag(),
        'step': localMember?.step.dbKey ?? OnlineActorStep.inDressingRoom.dbKey,
        'is_host': isLocalHost,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  void _reconcilePresence() {
    final ch = _channel;
    if (ch == null || _isDisposed) return;
    try {
      final states = ch.presenceState();
      final onlineIds = <String>{};
      for (final s in states) {
        for (final p in s.presences) {
          final pid = p.payload['profile_id']?.toString() ?? '';
          if (pid.isNotEmpty) onlineIds.add(pid);
        }
      }
      if (onlineIds.isEmpty) return;

      _castOrder = _castOrder.map((m) {
        final bool connected =
            m.profileId == localProfileId || onlineIds.contains(m.profileId);
        return m.copyWith(
          isConnected: connected,
          lastSeenAt: connected ? DateTime.now() : m.lastSeenAt,
        );
      }).toList(growable: false);

      final active = activeActor;
      if (active != null &&
          !allPlayersFinished &&
          active.profileId != localProfileId &&
          !active.hasFinishedTurn &&
          (_activeStageStep == OnlineActorStep.stageCall5s ||
              _activeStageStep == OnlineActorStep.preRoll ||
              _activeStageStep == OnlineActorStep.performingLive ||
              _activeStageStep == OnlineActorStep.curveballActive ||
              _activeStageStep == OnlineActorStep.aiJudging)) {
        if (!onlineIds.contains(active.profileId)) {
          _startDisconnectGuard(active);
        } else if (_disconnectedActiveProfileId == active.profileId) {
          _clearDisconnectGuard();
        }
      } else {
        _clearDisconnectGuard();
      }
      _notifySafely();
    } catch (_) {}
  }

  void _startDisconnectGuard(OnlineCastMember missingActor) {
    if (_disconnectedActiveProfileId == missingActor.profileId) return;
    _disconnectedActiveProfileId = missingActor.profileId;
    _disconnectedActiveHandle = missingActor.stageHandle;
    _disconnectCountdownSeconds = 15;
    _disconnectGuardTimer?.cancel();
    _disconnectGuardTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      if (_disconnectCountdownSeconds > 1) {
        _disconnectCountdownSeconds -= 1;
        _notifySafely();
      } else {
        timer.cancel();
        _disconnectCountdownSeconds = 0;
        _notifySafely();
        if (isLocalHost) {
          unawaited(hostSkipActiveTurn(reason: 'disconnected'));
        }
      }
    });
    _notifySafely();
  }

  void _clearDisconnectGuard() {
    _disconnectGuardTimer?.cancel();
    _disconnectGuardTimer = null;
    _disconnectedActiveProfileId = null;
    _disconnectedActiveHandle = null;
    _disconnectCountdownSeconds = 0;
  }

  /// Called when Host taps ROLL CAMERA: locks turn order, marks Actor 0 live,
  /// routes all other cast members into Backstage Dressing Room, and marks Actor 1 ON DECK.
  Future<void> startSynchronizedRound({int? roundNumber}) async {
    if (_isDisposed) return;
    _currentRound = roundNumber ?? _currentRound;
    _activeTurnIndex = 0;
    _activeStageStep = OnlineActorStep.preRoll;
    _stageTimerSecondsLeft = 10;
    _clearDisconnectGuard();
    _cancelStageCallTimer();

    _castOrder = List<OnlineCastMember>.generate(_castOrder.length, (i) {
      final m = _castOrder[i];
      OnlineActorStep step;
      if (i == 0 || (isDuetSimultaneous && i == 1)) {
        step = OnlineActorStep.preRoll;
      } else if (i == 1) {
        step = OnlineActorStep.onDeck;
      } else {
        step = OnlineActorStep.inDressingRoom;
      }
      return m.copyWith(
        turnOrder: i,
        step: step,
        hasFinishedTurn: false,
        clearRoundScore: true,
      );
    });

    await _broadcastFullState(event: 'turn_state_sync');
    await _persistLobbyAndPlayersToDb();
    await _trackPresenceState();
    _evaluateOnDeckAlert();
    final OnlineCastMember? firstActor =
        _castOrder.isNotEmpty ? _castOrder.first : null;
    final String firstHandle = firstActor?.stageHandle ?? 'PLAYER 1';
    UniversalStepAckBus.instance.emit(
      mode: isDuetSimultaneous
          ? GameModeAckContext.screenTestDuet
          : GameModeAckContext.onlineMultiplayer,
      phase: MatchAckPhase.matchStart,
      playerNumber: 1,
      playerHandle: firstHandle,
      headline: isDuetSimultaneous
          ? '🎬 DUET MATCH START — P1 & P2 ROLLING'
          : '🎬 MATCH START — PLAYER 1 START',
      subtitle:
          '@${firstHandle.toUpperCase()} steps onto Soundstage · Round $_currentRound',
      isEndingAck: false,
      dedupKey:
          'online_start_${_session.roomCode}_r${_currentRound}_p1',
      broadcastToOnlineRoom: true,
    );
    _notifySafely();
  }

  /// Broadcasts real-time step & timer progress from the active actor's device
  /// (`PRE-ROLL` -> `ACTING LIVE` -> `CURVEBALL!` -> `AI JUDGING` -> `SCORECARD`).
  Future<void> publishActiveStepProgress({
    required OnlineActorStep step,
    int? secondsRemaining,
  }) async {
    if (_isDisposed) return;
    _activeStageStep = step;
    if (secondsRemaining != null) {
      _stageTimerSecondsLeft = secondsRemaining.clamp(0, 120).toInt();
    }

    final activeId = activeActor?.profileId;
    _castOrder = _castOrder.map((m) {
      if (m.profileId == activeId) {
        return m.copyWith(step: step);
      }
      return m;
    }).toList(growable: false);

    _evaluateOnDeckAlert();
    _notifySafely();

    final ch = _channel;
    if (ch != null) {
      try {
        await ch.sendBroadcastMessage(
          event: 'step_progress',
          payload: <String, dynamic>{
            'active_turn_index': _activeTurnIndex,
            'active_actor_profile_id': activeId ?? '',
            'active_stage_step': step.dbKey,
            'seconds_remaining': _stageTimerSecondsLeft,
            'sent_at': DateTime.now().toIso8601String(),
          },
        );
      } catch (_) {}
    }

    // Persist key stage milestones (not every 1s tick) to avoid DB spam.
    if (step == OnlineActorStep.preRoll ||
        step == OnlineActorStep.performingLive ||
        step == OnlineActorStep.curveballActive ||
        step == OnlineActorStep.aiJudging ||
        step == OnlineActorStep.verdictReveal) {
      unawaited(_persistLobbyStepOnly(step));
    }
  }

  /// Marks the active actor as `✅ DONE`, fires the 2.5s `"🎬 CUT! @HANDLE IS DONE"`
  /// synchronized toast across every device, places them in the Backstage Dressing Room,
  /// and advances to the next unfinished actor (triggering their 5s Stage Call) OR
  /// launches the Synchronized Round Awards Finale when all players are `✅ DONE`.
  Future<void> completeActorTurn({
    required String actorProfileId,
    double? roundScore,
  }) async {
    if (_isDisposed) return;
    String wrappedHandle = 'ACTOR';
    int wrappedPlayerNumber = _activeTurnIndex + 1;

    for (int i = 0; i < _castOrder.length; i++) {
      if (_castOrder[i].profileId == actorProfileId) {
        wrappedPlayerNumber = i + 1;
        break;
      }
    }

    _castOrder = _castOrder.map((m) {
      if (m.profileId == actorProfileId) {
        wrappedHandle = m.stageHandle;
        return m.copyWith(
          hasFinishedTurn: true,
          roundScore: roundScore ?? m.roundScore,
          step: OnlineActorStep.turnDone,
        );
      }
      return m;
    }).toList(growable: false);

    _fireSynchronizedToast(
      '🎬 CUT! @${wrappedHandle.toUpperCase()} IS DONE',
    );

    final GameModeAckContext ackMode = isDuetSimultaneous
        ? GameModeAckContext.screenTestDuet
        : GameModeAckContext.onlineMultiplayer;

    UniversalStepAckBus.instance.emit(
      mode: ackMode,
      phase: MatchAckPhase.playerTurnDone,
      playerNumber: wrappedPlayerNumber,
      playerHandle: wrappedHandle,
      headline: '✅ PLAYER $wrappedPlayerNumber DONE!',
      subtitle:
          '@${wrappedHandle.toUpperCase()} wrapped — moving to Backstage',
      isEndingAck: true,
      score: roundScore,
      dedupKey:
          'online_done_${_session.roomCode}_r${_currentRound}_p$wrappedPlayerNumber',
      broadcastToOnlineRoom: true,
    );

    final int? nextIdx = _findNextUnfinishedIndex();
    if (nextIdx == null) {
      // Every player in the round has hasFinishedTurn == true -> Awards Finale!
      _activeStageStep = OnlineActorStep.roundFinale;
      _stageTimerSecondsLeft = 0;
      _cancelStageCallTimer();
      _clearDisconnectGuard();
      await _broadcastFullState(
        event: 'actor_wrapped',
        extra: <String, dynamic>{
          'wrapped_profile_id': actorProfileId,
          'wrapped_handle': wrappedHandle,
          'round_score': roundScore,
          'all_done': true,
        },
      );
      await _persistLobbyAndPlayersToDb();
      await _trackPresenceState();
      UniversalStepAckBus.instance.emit(
        mode: ackMode,
        phase: MatchAckPhase.allPlayersDone,
        playerNumber: _castOrder.length,
        playerHandle: wrappedHandle,
        headline:
            '✅ ALL PLAYERS DONE (${_castOrder.length}/${_castOrder.length})',
        subtitle: 'All performances locked — opening Synchronized Awards Finale',
        isEndingAck: true,
        dedupKey:
            'online_all_done_${_session.roomCode}_r$_currentRound',
        broadcastToOnlineRoom: true,
      );
      UniversalStepAckBus.instance.emit(
        mode: ackMode,
        phase: MatchAckPhase.matchComplete,
        playerNumber: _castOrder.length,
        playerHandle: wrappedHandle,
        headline: '🏆 MATCH COMPLETE — THAT\'S A WRAP!',
        subtitle: 'Round $_currentRound Premiere Podium & Leaderboard live',
        isEndingAck: true,
        dedupKey:
            'online_wrap_${_session.roomCode}_r$_currentRound',
        broadcastToOnlineRoom: true,
      );
      _notifySafely();
      return;
    }

    _activeTurnIndex = nextIdx;
    _activeStageStep = OnlineActorStep.stageCall5s;
    _stageTimerSecondsLeft = 5;
    _clearDisconnectGuard();

    final nextOnDeckIdx = _findNextUnfinishedIndex(afterIndex: nextIdx);
    _castOrder = List<OnlineCastMember>.generate(_castOrder.length, (i) {
      final m = _castOrder[i];
      if (m.hasFinishedTurn) {
        return m.copyWith(step: OnlineActorStep.turnDone);
      }
      if (i == nextIdx) {
        return m.copyWith(step: OnlineActorStep.stageCall5s);
      }
      if (nextOnDeckIdx != null && i == nextOnDeckIdx) {
        return m.copyWith(step: OnlineActorStep.onDeck);
      }
      return m.copyWith(step: OnlineActorStep.inDressingRoom);
    });

    await _broadcastFullState(
      event: 'actor_wrapped',
      extra: <String, dynamic>{
        'wrapped_profile_id': actorProfileId,
        'wrapped_handle': wrappedHandle,
        'round_score': roundScore,
        'all_done': false,
      },
    );
    await _broadcastStageCall(nextActorProfileId: _castOrder[nextIdx].profileId);
    await _persistLobbyAndPlayersToDb();
    await _trackPresenceState();
    _evaluateLocalStageCall();
    _evaluateOnDeckAlert();
    final OnlineCastMember nextActor = _castOrder[nextIdx];
    UniversalStepAckBus.instance.emit(
      mode: ackMode,
      phase: MatchAckPhase.nextPlayerStart,
      playerNumber: nextIdx + 1,
      playerHandle: nextActor.stageHandle,
      headline: '🎬 PLAYER ${nextIdx + 1} START',
      subtitle:
          '@${nextActor.stageHandle.toUpperCase()} — YOUR TURN ON STAGE!',
      isEndingAck: false,
      dedupKey:
          'online_next_${_session.roomCode}_r${_currentRound}_p${nextIdx + 1}',
      broadcastToOnlineRoom: true,
    );
    _notifySafely();
  }

  /// Host disconnect recovery: skips a stalled/disconnected active actor cleanly.
  Future<void> hostSkipActiveTurn({String reason = 'host_skip'}) async {
    final active = activeActor;
    if (active == null || _isDisposed) return;
    _clearDisconnectGuard();
    await completeActorTurn(
      actorProfileId: active.profileId,
      roundScore: active.roundScore ?? 0.0,
    );
    final ch = _channel;
    if (ch != null) {
      try {
        await ch.sendBroadcastMessage(
          event: 'host_skip_turn',
          payload: _buildFullStatePayload(
            extra: <String, dynamic>{'skip_reason': reason},
          ),
        );
      } catch (_) {}
    }
  }

  /// Starts a fresh Round (Round N + 1) from the Synchronized Round Awards Finale.
  Future<void> startNextRound() async {
    await startSynchronizedRound(roundNumber: _currentRound + 1);
    final ch = _channel;
    if (ch != null) {
      try {
        await ch.sendBroadcastMessage(
          event: 'next_round_sync',
          payload: _buildFullStatePayload(),
        );
      } catch (_) {}
    }
  }

  /// Sends a quick Backstage Dressing Room hype chip to all waiting actors.
  Future<void> sendBackstageHypeChip(String text) async {
    final clean = text.trim();
    if (clean.isEmpty || _isDisposed) return;
    HapticFeedback.selectionClick();
    unawaited(SoundstageAudioController.instance.playClickSfx());
    final msg = BackstageChatMessage(
      senderProfileId: localProfileId,
      senderHandle: localStageHandle,
      text: clean,
      sentAt: DateTime.now(),
    );
    _appendBackstageMessage(msg);
    final ch = _channel;
    if (ch != null) {
      try {
        await ch.sendBroadcastMessage(
          event: 'backstage_hype',
          payload: <String, dynamic>{
            'sender_profile_id': localProfileId,
            'sender_handle': localStageHandle,
            'text': clean,
          },
        );
      } catch (_) {}
    }
  }

  /// Syncs a live Wardrobe / Avatar look swap made while waiting in Backstage Dressing Room.
  Future<void> broadcastLocalAvatarSwap(String newAvatarId) async {
    if (_isDisposed || newAvatarId.isEmpty) return;
    _castOrder = _castOrder
        .map((m) => m.profileId == localProfileId
            ? m.copyWith(avatarId: newAvatarId)
            : m)
        .toList(growable: false);
    _notifySafely();
    await _trackPresenceState();

    final ch = _channel;
    if (ch != null) {
      try {
        await ch.sendBroadcastMessage(
          event: 'avatar_updated',
          payload: <String, dynamic>{
            'profile_id': localProfileId,
            'avatar_id': newAvatarId,
          },
        );
      } catch (_) {}
    }
    final client = supabaseOrNull;
    if (client != null &&
        _session.id.isNotEmpty &&
        RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(_session.id)) {
      try {
        await client
            .from('lobby_players')
            .update(<String, dynamic>{
              'avatar_id': newAvatarId,
              'last_seen_at': DateTime.now().toIso8601String(),
            })
            .eq('lobby_id', _session.id)
            .eq('user_id', localProfileId);
      } catch (_) {}
    }
  }

  /// Dismisses the 5-second Stage Call overlay immediately when the actor taps "STEP ON STAGE NOW".
  void acknowledgeStageCallAndEnterStage() {
    _cancelStageCallTimer();
    _stageCallOverlayActive = false;
    _activeStageStep = OnlineActorStep.preRoll;
    _notifySafely();
  }

  int? _findNextUnfinishedIndex({int? afterIndex}) {
    if (_castOrder.isEmpty) return null;
    final int start = (afterIndex ?? _activeTurnIndex) + 1;
    for (int offset = 0; offset < _castOrder.length; offset++) {
      final int idx = (start + offset) % _castOrder.length;
      if (!_castOrder[idx].hasFinishedTurn) {
        if (afterIndex != null && idx == afterIndex) continue;
        return idx;
      }
    }
    return null;
  }

  void _applyTurnStatePayload(Map<String, dynamic> payload) {
    if (_isDisposed) return;
    final rawOrder = payload['turn_order_json'];
    if (rawOrder is List && rawOrder.isNotEmpty) {
      final parsed = <OnlineCastMember>[];
      for (int i = 0; i < rawOrder.length; i++) {
        final item = rawOrder[i];
        if (item is Map) {
          parsed.add(
            OnlineCastMember.fromJson(Map<String, dynamic>.from(item), i),
          );
        }
      }
      if (parsed.isNotEmpty) {
        _castOrder = parsed;
      }
    }
    if (payload['current_round'] is num) {
      _currentRound =
          math.max(1, (payload['current_round'] as num).toInt());
    }
    if (payload['active_turn_index'] is num && _castOrder.isNotEmpty) {
      _activeTurnIndex = (payload['active_turn_index'] as num)
          .toInt()
          .clamp(0, _castOrder.length - 1)
          .toInt();
    }
    if (payload['active_stage_step'] != null) {
      _activeStageStep = OnlineActorStep.fromKey(
        payload['active_stage_step'].toString(),
      );
    }
    if (payload['seconds_remaining'] is num) {
      _stageTimerSecondsLeft =
          (payload['seconds_remaining'] as num).toInt().clamp(0, 120).toInt();
    }
    _clearDisconnectGuard();
    _evaluateLocalStageCall();
    _evaluateOnDeckAlert();
    _notifySafely();
  }

  void _applyStepProgressPayload(Map<String, dynamic> payload) {
    if (_isDisposed) return;
    final step = OnlineActorStep.fromKey(
      payload['active_stage_step']?.toString(),
    );
    _activeStageStep = step;
    if (payload['seconds_remaining'] is num) {
      _stageTimerSecondsLeft =
          (payload['seconds_remaining'] as num).toInt().clamp(0, 120).toInt();
    }
    final activeId = payload['active_actor_profile_id']?.toString() ?? '';
    if (activeId.isNotEmpty) {
      _castOrder = _castOrder.map((m) {
        if (m.profileId == activeId) {
          return m.copyWith(step: step);
        }
        return m;
      }).toList(growable: false);
    }
    _evaluateOnDeckAlert();
    _notifySafely();
  }

  void _applyActorWrappedPayload(Map<String, dynamic> payload) {
    if (_isDisposed) return;
    final wrappedHandle = payload['wrapped_handle']?.toString() ?? '';
    if (wrappedHandle.isNotEmpty) {
      _fireSynchronizedToast(
        '🎬 CUT! @${wrappedHandle.toUpperCase()} IS DONE',
      );
    }
    _applyTurnStatePayload(payload);
  }

  void _applyStageCallPayload(Map<String, dynamic> payload) {
    if (_isDisposed) return;
    final targetId = payload['next_actor_profile_id']?.toString() ?? '';
    if (targetId == localProfileId) {
      _triggerLocalStageCall5s();
    }
  }

  /// Stage 1 Notification: ON DECK banner + haptic + transition_brass_hit.mp3
  void _evaluateOnDeckAlert() {
    if (!isLocalActorOnDeck) {
      _onDeckAlertBannerVisible = false;
      return;
    }
    final bool activePerformingOrJudging =
        _activeStageStep == OnlineActorStep.performingLive ||
            _activeStageStep == OnlineActorStep.curveballActive ||
            _activeStageStep == OnlineActorStep.aiJudging ||
            _activeStageStep == OnlineActorStep.peerVoting ||
            _activeStageStep == OnlineActorStep.verdictReveal;
    _onDeckAlertBannerVisible = activePerformingOrJudging;
    if (!activePerformingOrJudging) return;

    final alertKey = '${_currentRound}_${_activeTurnIndex}_$localProfileId';
    if (_lastOnDeckAlertTurnKey != alertKey) {
      _lastOnDeckAlertTurnKey = alertKey;
      HapticFeedback.mediumImpact();
      unawaited(SoundstageAudioController.instance.playTransitionBrassHit());
    }
  }

  /// Stage 2 Notification: 5-second Stage Call Overlay + heavy haptic + premiere_stinger.mp3
  void _evaluateLocalStageCall() {
    if (_activeStageStep == OnlineActorStep.stageCall5s &&
        isLocalActorOnStage &&
        localMember?.hasFinishedTurn != true) {
      _triggerLocalStageCall5s();
    } else if (!isLocalActorOnStage ||
        _activeStageStep == OnlineActorStep.roundFinale) {
      _cancelStageCallTimer();
      _stageCallOverlayActive = false;
    }
  }

  void _triggerLocalStageCall5s() {
    if (_stageCallOverlayActive || _isDisposed) return;
    _stageCallOverlayActive = true;
    _stageCallSecondsLeft = 5;
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playPremiereStinger());

    _stageCallTimer?.cancel();
    _stageCallTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      if (_stageCallSecondsLeft > 1) {
        _stageCallSecondsLeft -= 1;
        HapticFeedback.lightImpact();
        _notifySafely();
      } else {
        timer.cancel();
        _stageCallSecondsLeft = 0;
        _stageCallOverlayActive = false;
        _notifySafely();
        onAutoLaunchStageFromCall?.call();
      }
    });
    _notifySafely();
  }

  void _cancelStageCallTimer() {
    _stageCallTimer?.cancel();
    _stageCallTimer = null;
  }

  void _fireSynchronizedToast(String message) {
    _activeToastMessage = message;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2500), () {
      if (_isDisposed) return;
      _activeToastMessage = null;
      _notifySafely();
    });
    _notifySafely();
  }

  void _appendBackstageMessage(BackstageChatMessage msg) {
    _backstageMessages.add(msg);
    if (_backstageMessages.length > 24) {
      _backstageMessages.removeAt(0);
    }
    _notifySafely();
  }

  Map<String, dynamic> _buildFullStatePayload({
    Map<String, dynamic>? extra,
  }) {
    return <String, dynamic>{
      'room_code': _session.roomCode,
      'current_round': _currentRound,
      'active_turn_index': _activeTurnIndex,
      'active_actor_profile_id': activeActor?.profileId ?? '',
      'active_stage_step': _activeStageStep.dbKey,
      'seconds_remaining': _stageTimerSecondsLeft,
      'turn_order_json':
          _castOrder.map((m) => m.toJson()).toList(growable: false),
      'step_updated_at': DateTime.now().toIso8601String(),
      if (extra != null) ...extra,
    };
  }

  Future<void> _broadcastFullState({
    required String event,
    Map<String, dynamic>? extra,
  }) async {
    final ch = _channel;
    if (ch == null || _isDisposed) return;
    try {
      await ch.sendBroadcastMessage(
        event: event,
        payload: _buildFullStatePayload(extra: extra),
      );
    } catch (_) {}
  }

  Future<void> _broadcastStageCall({required String nextActorProfileId}) async {
    final ch = _channel;
    if (ch == null || _isDisposed) return;
    try {
      await ch.sendBroadcastMessage(
        event: 'stage_call',
        payload: <String, dynamic>{
          'next_actor_profile_id': nextActorProfileId,
          'countdown_seconds': 5,
          'room_code': _session.roomCode,
        },
      );
    } catch (_) {}
  }

  Future<void> _persistLobbyStepOnly(OnlineActorStep step) async {
    final client = supabaseOrNull;
    if (client == null || _isDisposed) return;
    try {
      await client
          .from('lobbies')
          .update(<String, dynamic>{
            'active_stage_step': step.dbKey,
            'step_updated_at': DateTime.now().toIso8601String(),
          })
          .eq('room_code', _session.roomCode);
    } catch (_) {}
  }

  Future<void> _persistLobbyAndPlayersToDb() async {
    final client = supabaseOrNull;
    if (client == null || _isDisposed) return;
    final nowIso = DateTime.now().toIso8601String();
    try {
      await client
          .from('lobbies')
          .update(<String, dynamic>{
            'current_round': _currentRound,
            'active_turn_index': _activeTurnIndex,
            'active_actor_profile_id': activeActor?.profileId,
            'active_stage_step': _activeStageStep.dbKey,
            'turn_order_json':
                _castOrder.map((m) => m.toJson()).toList(growable: false),
            'step_updated_at': nowIso,
          })
          .eq('room_code', _session.roomCode);
    } catch (_) {}

    if (_session.id.isNotEmpty &&
        RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(_session.id)) {
      for (final m in _castOrder) {
        try {
          await client
              .from('lobby_players')
              .update(<String, dynamic>{
                'profile_id': m.profileId,
                'stage_handle': m.stageHandle,
                'avatar_id': m.avatarId,
                'platform': m.platformTag,
                'turn_order': m.turnOrder,
                'player_step': m.step.dbKey,
                'has_finished_turn': m.hasFinishedTurn,
                if (m.roundScore != null) 'round_score': m.roundScore,
                'last_seen_at': nowIso,
              })
              .eq('lobby_id', _session.id)
              .eq('user_id', m.profileId);
        } catch (_) {}
      }
    }
  }

  Future<void> _broadcastStepAckEvent(MatchStepAckEvent event) async {
    final ch = _channel;
    if (ch == null || _isDisposed) return;
    try {
      await ch.sendBroadcastMessage(
        event: 'step_ack_event',
        payload: event.toJson(),
      );
    } catch (_) {}
  }

  void _syncUniversalObserverState() {
    if (_isDisposed || _castOrder.isEmpty) return;
    final int safeIndex =
        _activeTurnIndex.clamp(0, _castOrder.length - 1).toInt();
    final OnlineCastMember active = _castOrder[safeIndex];
    int? localNumber;
    bool localDone = false;
    for (int i = 0; i < _castOrder.length; i++) {
      if (_castOrder[i].profileId == localProfileId) {
        localNumber = i + 1;
        localDone = _castOrder[i].hasFinishedTurn;
        break;
      }
    }

    String actionLabel;
    switch (_activeStageStep) {
      case OnlineActorStep.stageCall5s:
        actionLabel = 'STARTING';
        break;
      case OnlineActorStep.preRoll:
        actionLabel = 'PRE-ROLL';
        break;
      case OnlineActorStep.performingLive:
        actionLabel = 'ACTING';
        break;
      case OnlineActorStep.curveballActive:
        actionLabel = 'CURVEBALL';
        break;
      case OnlineActorStep.aiJudging:
      case OnlineActorStep.peerVoting:
        actionLabel = 'JUDGING';
        break;
      case OnlineActorStep.verdictReveal:
        actionLabel = 'SCORECARD';
        break;
      case OnlineActorStep.turnDone:
        actionLabel = 'DONE';
        break;
      case OnlineActorStep.roundFinale:
        actionLabel = 'ALL DONE';
        break;
      default:
        actionLabel = 'STANDBY';
        break;
    }

    UniversalStepAckBus.instance.updateObserverState(
      LiveTurnObserverState(
        isActive: true,
        mode: isDuetSimultaneous
            ? GameModeAckContext.screenTestDuet
            : GameModeAckContext.onlineMultiplayer,
        activePlayerNumber: safeIndex + 1,
        activePlayerHandle: UniversalStepAckBus.formatHandle(
          active.stageHandle,
          fallbackPlayerNumber: safeIndex + 1,
        ),
        activeActionLabel: actionLabel,
        secondsRemaining: _stageTimerSecondsLeft > 0
            ? _stageTimerSecondsLeft
            : null,
        completedPlayersCount: finishedCount,
        totalPlayersCount: _castOrder.length,
        localViewerPlayerNumber: localNumber,
        localViewerHasFinished: localDone,
        actOrRoundLabel: 'ROUND $_currentRound',
      ),
    );
  }

  void _notifySafely() {
    if (!_isDisposed) {
      _syncUniversalObserverState();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (UniversalStepAckBus.instance.onlineBroadcastHook ==
        _broadcastStepAckEvent) {
      UniversalStepAckBus.instance.onlineBroadcastHook = null;
    }
    _toastTimer?.cancel();
    _stageCallTimer?.cancel();
    _disconnectGuardTimer?.cancel();
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        unawaited(ch.untrack());
      } catch (_) {}
      final client = supabaseOrNull;
      if (client != null) {
        try {
          unawaited(client.removeChannel(ch));
        } catch (_) {}
      }
    }
    _activeRegistry.remove(_session.roomCode.trim());
    super.dispose();
  }
}
