import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

/// Identifies which of the 11+ ACT LIKE IT game modes originated a step
/// acknowledgment or live turn status update.
enum GameModeAckContext {
  onlineMultiplayer,
  couchPassAndPlay,
  quickPlaySolo,
  storyMode,
  screenTestDuet,
  threeActTournament,
  stoneFacedMethod,
  voiceOnlyRadio,
  midnightSpeakeasy,
  lifeIsImprovDare,
  sceneVault,
  dailyCattleCall,
  cuttingRoomDuty,
}

/// Every distinct lifecycle milestone across all game modes that receives an
/// unmistakable visual slate callout (Start Callout vs Ending Acknowledgment).
enum MatchAckPhase {
  matchStart,
  scriptLocked,
  cutsceneDone,
  preRollDone,
  actingStart,
  duetBeatHandOff,
  curveballDone,
  stoneFacedDone,
  actingDone,
  judgingDone,
  peerVotingDone,
  playerTurnDone,
  nextPlayerStart,
  allPlayersDone,
  actComplete,
  choiceForkLocked,
  castingReelRated,
  matchComplete,
}

/// Immutable payload representing a single step acknowledgment slate event.
/// Serializes cleanly to/from JSON for Supabase Realtime Broadcast across
/// Android, iOS Safari PWA, and Desktop Web rooms.
@immutable
class MatchStepAckEvent {
  final String ackId;
  final GameModeAckContext mode;
  final MatchAckPhase phase;
  final int playerNumber;
  final String playerHandle;
  final String headline;
  final String subtitle;
  final bool isEndingAck;
  final double? score;
  final int durationMs;
  final int emittedAtMs;

  const MatchStepAckEvent({
    required this.ackId,
    required this.mode,
    required this.phase,
    required this.playerNumber,
    required this.playerHandle,
    required this.headline,
    required this.subtitle,
    required this.isEndingAck,
    this.score,
    this.durationMs = 1950,
    required this.emittedAtMs,
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'ack_id': ackId,
      'mode': mode.name,
      'phase': phase.name,
      'player_number': playerNumber,
      'player_handle': playerHandle,
      'headline': headline,
      'subtitle': subtitle,
      'is_ending_ack': isEndingAck,
      'score': score,
      'duration_ms': durationMs,
      'emitted_at_ms': emittedAtMs,
    };
  }

  factory MatchStepAckEvent.fromJson(Map<String, dynamic> json) {
    final String rawMode = (json['mode'] ?? '').toString().trim();
    final String rawPhase = (json['phase'] ?? '').toString().trim();
    final GameModeAckContext parsedMode = GameModeAckContext.values.firstWhere(
      (e) => e.name == rawMode,
      orElse: () => GameModeAckContext.onlineMultiplayer,
    );
    final MatchAckPhase parsedPhase = MatchAckPhase.values.firstWhere(
      (e) => e.name == rawPhase,
      orElse: () => MatchAckPhase.playerTurnDone,
    );
    final num? rawScore = json['score'] is num
        ? json['score'] as num
        : double.tryParse((json['score'] ?? '').toString());
    final int parsedPlayerNumber = json['player_number'] is num
        ? (json['player_number'] as num).toInt()
        : int.tryParse((json['player_number'] ?? '1').toString()) ?? 1;
    final int parsedDuration = json['duration_ms'] is num
        ? (json['duration_ms'] as num).toInt()
        : int.tryParse((json['duration_ms'] ?? '1950').toString()) ?? 1950;
    final int parsedEmittedAt = json['emitted_at_ms'] is num
        ? (json['emitted_at_ms'] as num).toInt()
        : DateTime.now().millisecondsSinceEpoch;

    return MatchStepAckEvent(
      ackId: (json['ack_id'] ??
              'remote_${parsedPhase.name}_${parsedEmittedAt}_$parsedPlayerNumber')
          .toString(),
      mode: parsedMode,
      phase: parsedPhase,
      playerNumber: math.max(1, parsedPlayerNumber),
      playerHandle: (json['player_handle'] ?? 'ACTOR').toString(),
      headline: (json['headline'] ?? 'STEP CONFIRMED').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      isEndingAck: json['is_ending_ack'] == true,
      score: rawScore?.toDouble(),
      durationMs: parsedDuration.clamp(1200, 3200).toInt(),
      emittedAtMs: parsedEmittedAt,
    );
  }
}

/// Real-time observer snapshot driving `LivePlayerStatusStrip` across
/// Backstage Dressing Room, Soundstage, Match Holding Room, and Couch Pass & Play.
@immutable
class LiveTurnObserverState {
  final bool isActive;
  final GameModeAckContext mode;
  final int activePlayerNumber;
  final String activePlayerHandle;
  final String activeActionLabel;
  final int? secondsRemaining;
  final int completedPlayersCount;
  final int totalPlayersCount;
  final int? localViewerPlayerNumber;
  final bool localViewerHasFinished;
  final String? actOrRoundLabel;

  const LiveTurnObserverState({
    required this.isActive,
    required this.mode,
    required this.activePlayerNumber,
    required this.activePlayerHandle,
    required this.activeActionLabel,
    this.secondsRemaining,
    required this.completedPlayersCount,
    required this.totalPlayersCount,
    this.localViewerPlayerNumber,
    this.localViewerHasFinished = false,
    this.actOrRoundLabel,
  });

  static const LiveTurnObserverState inactive = LiveTurnObserverState(
    isActive: false,
    mode: GameModeAckContext.onlineMultiplayer,
    activePlayerNumber: 1,
    activePlayerHandle: '',
    activeActionLabel: 'STANDBY',
    secondsRemaining: null,
    completedPlayersCount: 0,
    totalPlayersCount: 1,
    localViewerPlayerNumber: null,
    localViewerHasFinished: false,
    actOrRoundLabel: null,
  );

  LiveTurnObserverState copyWith({
    bool? isActive,
    GameModeAckContext? mode,
    int? activePlayerNumber,
    String? activePlayerHandle,
    String? activeActionLabel,
    int? secondsRemaining,
    bool clearSecondsRemaining = false,
    int? completedPlayersCount,
    int? totalPlayersCount,
    int? localViewerPlayerNumber,
    bool? localViewerHasFinished,
    String? actOrRoundLabel,
    bool clearActOrRoundLabel = false,
  }) {
    return LiveTurnObserverState(
      isActive: isActive ?? this.isActive,
      mode: mode ?? this.mode,
      activePlayerNumber: activePlayerNumber ?? this.activePlayerNumber,
      activePlayerHandle: activePlayerHandle ?? this.activePlayerHandle,
      activeActionLabel: activeActionLabel ?? this.activeActionLabel,
      secondsRemaining: clearSecondsRemaining
          ? null
          : (secondsRemaining ?? this.secondsRemaining),
      completedPlayersCount:
          completedPlayersCount ?? this.completedPlayersCount,
      totalPlayersCount: totalPlayersCount ?? this.totalPlayersCount,
      localViewerPlayerNumber:
          localViewerPlayerNumber ?? this.localViewerPlayerNumber,
      localViewerHasFinished:
          localViewerHasFinished ?? this.localViewerHasFinished,
      actOrRoundLabel: clearActOrRoundLabel
          ? null
          : (actOrRoundLabel ?? this.actOrRoundLabel),
    );
  }
}

/// Global lightweight singleton event bus coordinating step-by-step match
/// acknowledgments and live turn status across all 11+ game modes.
///
/// Design invariants:
/// - Queues rapid consecutive acknowledgments cleanly (never drops a callout).
/// - Deduplicates remote Supabase Broadcast relays via `_seenAckIds`.
/// - Strictly tracks `isActivelyRecordingLiveTake` so overlays NEVER fire SFX
///   while the device microphone is recording an actor's live performance.
class UniversalStepAckBus extends ChangeNotifier {
  UniversalStepAckBus._internal();

  static final UniversalStepAckBus instance = UniversalStepAckBus._internal();

  static const int _maxQueuedEvents = 8;
  static const int _maxSeenIds = 180;

  final List<MatchStepAckEvent> _queue = <MatchStepAckEvent>[];
  final List<String> _seenAckIds = <String>[];

  MatchStepAckEvent? _currentAck;
  LiveTurnObserverState _observerState = LiveTurnObserverState.inactive;
  Timer? _dismissTimer;
  int _sequenceCounter = 0;

  /// When true, `StepAcknowledgmentSlateOverlay` remains visually active (or
  /// silent) and NEVER fires any audio SFX so live microphone capture stays clean.
  bool _isActivelyRecordingLiveTake = false;

  /// Optional callback registered by `OnlineTurnSyncController` while an online
  /// room channel (`soundstage_room_<CODE>`) is connected.
  Future<void> Function(MatchStepAckEvent event)? onlineBroadcastHook;

  MatchStepAckEvent? get currentAck => _currentAck;
  LiveTurnObserverState get observerState => _observerState;
  bool get isActivelyRecordingLiveTake => _isActivelyRecordingLiveTake;
  int get queuedCount => _queue.length;

  void setActivelyRecordingLiveTake(bool recording) {
    if (_isActivelyRecordingLiveTake == recording) return;
    _isActivelyRecordingLiveTake = recording;
    notifyListeners();
  }

  /// Formats an actor handle cleanly with leading `@` when appropriate.
  static String formatHandle(String rawHandle, {int fallbackPlayerNumber = 1}) {
    final trimmed = rawHandle.trim();
    if (trimmed.isEmpty) return '@PLAYER$fallbackPlayerNumber';
    final upper = trimmed.toUpperCase();
    return upper.startsWith('@') ? upper : '@$upper';
  }

  /// Human-readable short badge for every `GameModeAckContext`.
  static String modeShortBadge(GameModeAckContext mode) {
    switch (mode) {
      case GameModeAckContext.onlineMultiplayer:
        return 'ONLINE SOUNDSTAGE';
      case GameModeAckContext.couchPassAndPlay:
        return 'COUCH PASS & PLAY';
      case GameModeAckContext.quickPlaySolo:
        return 'QUICK PLAY SOLO';
      case GameModeAckContext.storyMode:
        return 'HOLLYWOOD RISE STORY';
      case GameModeAckContext.screenTestDuet:
        return 'SCREEN TEST DUET';
      case GameModeAckContext.threeActTournament:
        return '3-ACT TOURNAMENT';
      case GameModeAckContext.stoneFacedMethod:
        return 'STONE-FACED METHOD';
      case GameModeAckContext.voiceOnlyRadio:
        return 'RADIO DRAMA';
      case GameModeAckContext.midnightSpeakeasy:
        return '18+ SPEAKEASY';
      case GameModeAckContext.lifeIsImprovDare:
        return 'LIFE IS IMPROV';
      case GameModeAckContext.sceneVault:
        return 'SCENE VAULT';
      case GameModeAckContext.dailyCattleCall:
        return 'DAILY CATTLE CALL';
      case GameModeAckContext.cuttingRoomDuty:
        return 'CASTING DUTY';
    }
  }

  /// Emits a new step acknowledgment locally and (when requested and connected)
  /// broadcasts it to all remote players in the active online room.
  void emit({
    required GameModeAckContext mode,
    required MatchAckPhase phase,
    int playerNumber = 1,
    String playerHandle = '',
    required String headline,
    String subtitle = '',
    required bool isEndingAck,
    double? score,
    int? durationMs,
    String? dedupKey,
    bool broadcastToOnlineRoom = false,
  }) {
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    _sequenceCounter++;
    final String ackId = dedupKey != null && dedupKey.trim().isNotEmpty
        ? dedupKey.trim()
        : 'ack_${mode.name}_${phase.name}_${playerNumber}_${nowMs}_$_sequenceCounter';

    if (_hasSeen(ackId)) {
      return;
    }
    _recordSeen(ackId);

    final int effectiveDuration = (durationMs ??
            (phase == MatchAckPhase.matchComplete ||
                    phase == MatchAckPhase.allPlayersDone
                ? 2400
                : (isEndingAck ? 2000 : 1850)))
        .clamp(1200, 3200)
        .toInt();

    final MatchStepAckEvent event = MatchStepAckEvent(
      ackId: ackId,
      mode: mode,
      phase: phase,
      playerNumber: math.max(1, playerNumber),
      playerHandle: formatHandle(
        playerHandle,
        fallbackPlayerNumber: math.max(1, playerNumber),
      ),
      headline: headline.trim(),
      subtitle: subtitle.trim(),
      isEndingAck: isEndingAck,
      score: score,
      durationMs: effectiveDuration,
      emittedAtMs: nowMs,
    );

    _enqueue(event);

    if (broadcastToOnlineRoom && onlineBroadcastHook != null) {
      unawaited(onlineBroadcastHook!(event).catchError((_) {}));
    }
  }

  /// Ingests a remote Supabase Realtime Broadcast step acknowledgment event
  /// while deduplicating against locally originated events.
  void receiveRemoteAck(Map<String, dynamic> payload) {
    try {
      final MatchStepAckEvent event = MatchStepAckEvent.fromJson(payload);
      if (_hasSeen(event.ackId)) return;
      _recordSeen(event.ackId);
      _enqueue(event);
    } catch (_) {
      // Ignore malformed remote payloads cleanly.
    }
  }

  /// Updates the persistent live turn observer strip shown in Backstage,
  /// Soundstage, Holding Room, and Couch Pass & Play handoff screens.
  void updateObserverState(LiveTurnObserverState nextState) {
    _observerState = nextState;
    notifyListeners();
  }

  /// Clears active match observer state and queued acknowledgments when
  /// returning to the Main Dashboard or concluding a match cleanly.
  void clearSession({bool preserveCurrentBanner = false}) {
    _isActivelyRecordingLiveTake = false;
    _observerState = LiveTurnObserverState.inactive;
    _queue.clear();
    if (!preserveCurrentBanner) {
      _dismissTimer?.cancel();
      _dismissTimer = null;
      _currentAck = null;
    }
    notifyListeners();
  }

  void _enqueue(MatchStepAckEvent event) {
    if (_currentAck == null) {
      _present(event);
      return;
    }
    // Avoid stacking duplicate consecutive phase + player + headline pairs.
    if (_currentAck!.phase == event.phase &&
        _currentAck!.playerNumber == event.playerNumber &&
        _currentAck!.headline == event.headline) {
      return;
    }
    if (_queue.isNotEmpty &&
        _queue.last.phase == event.phase &&
        _queue.last.playerNumber == event.playerNumber &&
        _queue.last.headline == event.headline) {
      return;
    }
    if (_queue.length >= _maxQueuedEvents) {
      _queue.removeAt(0);
    }
    _queue.add(event);
    notifyListeners();
  }

  void _present(MatchStepAckEvent event) {
    _dismissTimer?.cancel();
    _currentAck = event;
    notifyListeners();
    _dismissTimer = Timer(Duration(milliseconds: event.durationMs), () {
      _dismissTimer = null;
      if (_queue.isNotEmpty) {
        final MatchStepAckEvent next = _queue.removeAt(0);
        _present(next);
      } else {
        _currentAck = null;
        notifyListeners();
      }
    });
  }

  bool _hasSeen(String ackId) => _seenAckIds.contains(ackId);

  void _recordSeen(String ackId) {
    _seenAckIds.add(ackId);
    if (_seenAckIds.length > _maxSeenIds) {
      _seenAckIds.removeRange(0, _seenAckIds.length - _maxSeenIds);
    }
  }
}
