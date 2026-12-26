import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';
import '../offline_manager.dart';
import '../auth/auth_service.dart';
import 'game_settings_modal.dart';
import 'intro_cinematic.dart';
import 'parody_scenes_catalog.dart';
import '../platform/cross_platform_runtime.dart';
export 'parody_scenes_catalog.dart';

enum SceneCategory {
  era1970To1999(
    key: 'era_1970_1999',
    label: 'Eras: 1970–1999',
    table: 'scenes',
    awardFilter: null,
  ),
  era2000To2026(
    key: 'era_2000_2026',
    label: 'Eras: 2000–2026',
    table: 'scenes',
    awardFilter: null,
  ),
  awardsBestActor(
    key: 'awards_best_actor',
    label: 'Awards: Best Actor',
    table: 'scenes',
    awardFilter: 'Best Actor',
  ),
  awardsBestActress(
    key: 'awards_best_actress',
    label: 'Awards: Best Actress',
    table: 'scenes',
    awardFilter: 'Best Actress',
  ),
  awardsBestSupportingActor(
    key: 'awards_best_supporting_actor',
    label: 'Awards: Best Supporting Actor',
    table: 'scenes',
    awardFilter: 'Best Supporting Actor',
  ),
  awardsBestVillain(
    key: 'awards_best_villain',
    label: 'Awards: Best Villain',
    table: 'scenes',
    awardFilter: 'Best Villain',
  ),
  awardsEmmyVault(
    key: 'awards_emmy_vault',
    label: 'Awards: Emmy Vault',
    table: 'scenes',
    awardFilter: 'Emmy Vault',
  ),
  specialtyCultClassics(
    key: 'specialty_cult_classics',
    label: 'Specialty: Cult Classics',
    table: 'scenes',
    awardFilter: null,
  ),
  specialtyBlockbusterSciFi(
    key: 'specialty_blockbuster_scifi',
    label: 'Specialty: Sci-Fi & Blockbusters',
    table: 'scenes',
    awardFilter: null,
  );

  final String key;
  final String label;
  final String table;
  final String? awardFilter;

  const SceneCategory({
    required this.key,
    required this.label,
    required this.table,
    required this.awardFilter,
  });

  String get dbKey => key;

  static SceneCategory fromKey(String key) {
    final normalized = key.trim();
    return SceneCategory.values.firstWhere(
      (c) =>
          c.key == normalized ||
          c.label == normalized ||
          c.awardFilter == normalized,
      orElse: () => SceneCategory.era1970To1999,
    );
  }

  static SceneCategory fromDbKey(String key) => fromKey(key);
}

/// Shared Element (Hero) tag registry and custom flight shuttle / route builder
/// connecting the Movie Ticket Carousel (`lib/dashboard_marquee.dart`),
/// Matchmaking Lobby (`lib/lobby.dart`), and Active Acting Screen (`lib/webrtc_manager.dart`).
class SceneHeroTags {
  static String ticketTag(SceneCategory category) =>
      'scene_vault_ticket_${category.key}';

  static RectTween createTicketArcTween(Rect? begin, Rect? end) {
    return MaterialRectCenterArcTween(begin: begin, end: end);
  }

  static Widget buildTicketFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final Hero toHero = toHeroContext.widget as Hero;
    final fadeAnimation = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubic,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.hardEdge,
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.82, end: 1.0).animate(fadeAnimation),
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: toHero.child,
          ),
        ),
      ),
    );
  }
}

/// Smooth 300ms Hollywood shutter/fade-scale PageRouteBuilder that pairs with
/// the Hero shared element flight and door transitions.
class StageSharedTransitionRoute<T> extends PageRouteBuilder<T> {
  StageSharedTransitionRoute({required Widget page})
      : super(
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final fadeCurve = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            final scaleTween = Tween<double>(begin: 0.96, end: 1.0).animate(
              CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
            );
            return ColoredBox(
              color: const Color(0xFF07090E),
              child: FadeTransition(
                opacity: fadeCurve,
                child: ScaleTransition(
                  scale: scaleTween,
                  child: child,
                ),
              ),
            );
          },
        );
}

class ScenePrompt {
  final String id;
  final SceneCategory category;
  final String title;
  final String filmOrSeries;
  final int releaseYear;
  final String characterName;
  final String promptScript;
  final String duetLeadA;
  final String duetLeadB;
  final String directorCue;
  final String emotionalTarget;
  final String improvTwist;
  final bool is18Plus;
  final int durationSeconds;
  final int difficultyTier;

  const ScenePrompt({
    required this.id,
    this.category = SceneCategory.era1970To1999,
    required this.title,
    required this.filmOrSeries,
    required this.releaseYear,
    required this.characterName,
    required this.promptScript,
    this.duetLeadA = '',
    this.duetLeadB = '',
    required this.directorCue,
    required this.emotionalTarget,
    this.improvTwist = '',
    this.is18Plus = false,
    this.durationSeconds = 35,
    this.difficultyTier = 4,
  });

  String get script => promptScript;
  String get character => characterName;
  String get directorNote => directorCue;
  String get targetEmotion => emotionalTarget;
  int get year => releaseYear;

  factory ScenePrompt.fromJson(Map<String, dynamic> json) {
    final targetEmotion = (json['target_emotion'] ??
            json['emotional_target'] ??
            'Dramatic Intensity')
        .toString();
    final rawScript = (json['script_excerpt'] ??
            json['prompt_script'] ??
            json['script'] ??
            '')
        .toString();
    return ScenePrompt(
      id: json['id']?.toString() ?? '',
      category: SceneCategory.fromKey(
        (json['category'] ?? 'era_1970_1999').toString(),
      ),
      title: json['title']?.toString() ?? 'Untitled Scene',
      filmOrSeries:
          (json['actor_name'] ?? json['film_or_series'] ?? 'Featured Actor')
              .toString(),
      releaseYear:
          ((json['release_year'] ?? json['year']) as num?)?.toInt() ?? 2000,
      characterName:
          (json['character_name'] ?? json['character'] ?? 'Lead Role')
              .toString(),
      promptScript: rawScript,
      duetLeadA: (json['duet_lead_a'] ?? '').toString(),
      duetLeadB: (json['duet_lead_b'] ?? '').toString(),
      directorCue: (json['director_cue'] ??
              json['director_note'] ??
              'Deliver all lines with full conviction toward $targetEmotion.')
          .toString(),
      emotionalTarget: targetEmotion,
      improvTwist:
          (json['improv_twist'] ?? json['improvisation_twist'] ?? '').toString(),
      is18Plus: json['is_18_plus'] == true || json['is_late_night'] == true,
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 35,
      difficultyTier: (json['difficulty_tier'] as num?)?.toInt() ?? 4,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.key,
        'title': title,
        'film_or_series': filmOrSeries,
        'release_year': releaseYear,
        'year': releaseYear,
        'character_name': characterName,
        'character': characterName,
        'prompt_script': promptScript,
        'script': promptScript,
        'duet_lead_a': duetLeadA,
        'duet_lead_b': duetLeadB,
        'director_cue': directorCue,
        'director_note': directorCue,
        'emotional_target': emotionalTarget,
        'target_emotion': emotionalTarget,
        'improv_twist': improvTwist,
        'is_18_plus': is18Plus,
        'duration_seconds': durationSeconds,
        'difficulty_tier': difficultyTier,
      };
}

/// Built-in Scene Vaults with all 180 Original Copyright-Safe Parody Scripts (9 categories × 20 scenes)
/// so the APK and Web app work 100% offline or online on the S26 Ultra.
/// The 70 adult scenes (`is_18_plus: true`) live in `kLateNightAfterHoursScenes`.
final Map<SceneCategory, List<ScenePrompt>> kBuiltInSceneVault =
    kParodyGeneralScenesByCategory;

enum TurnSelectionMethod {
  hostPick(
    'host_pick',
    'Host Pick',
    'Host / Director chooses who auditions first',
  ),
  callSheetDraw(
    'call_sheet_draw',
    'Call Sheet Draw',
    'Hollywood numbered Call Sheet draw sets 2-8 turn order',
  ),
  auditionSpin(
    'audition_spin',
    'Audition Spin',
    'Random casting wheel spin selects the audition order',
  );

  final String key;
  final String label;
  final String subtitle;
  const TurnSelectionMethod(this.key, this.label, this.subtitle);

  static TurnSelectionMethod fromKey(String? raw) {
    for (final m in TurnSelectionMethod.values) {
      if (m.key == raw) return m;
    }
    return TurnSelectionMethod.callSheetDraw;
  }
}

typedef LobbyParticipant = LobbyPlayer;

class LobbyPlayer {
  final String id;
  final String lobbyId;
  final String userId;
  final String displayName;
  final String avatarArchetypeId;
  final bool isHost;
  final bool isReady;
  final bool isSupportingRole;
  final String platformBadge;
  final double aiTelemetricsScore;
  final double peerScore;
  final double socialScore;

  const LobbyPlayer({
    required this.id,
    required this.lobbyId,
    required this.userId,
    required this.displayName,
    this.avatarArchetypeId = 'the_method_actor',
    required this.isHost,
    required this.isReady,
    this.isSupportingRole = false,
    this.platformBadge = '',
    this.aiTelemetricsScore = 0,
    this.peerScore = 0,
    this.socialScore = 0,
  });

  double get compositeScore =>
      (aiTelemetricsScore * 0.4) + (peerScore * 0.4) + (socialScore * 0.2);

  LobbyPlayer copyWith({
    String? displayName,
    String? avatarArchetypeId,
    bool? isReady,
    bool? isSupportingRole,
    String? platformBadge,
    double? aiTelemetricsScore,
    double? peerScore,
    double? socialScore,
  }) {
    return LobbyPlayer(
      id: id,
      lobbyId: lobbyId,
      userId: userId,
      displayName: displayName ?? this.displayName,
      avatarArchetypeId: avatarArchetypeId ?? this.avatarArchetypeId,
      isHost: isHost,
      isReady: isReady ?? this.isReady,
      isSupportingRole: isSupportingRole ?? this.isSupportingRole,
      platformBadge: platformBadge ?? this.platformBadge,
      aiTelemetricsScore: aiTelemetricsScore ?? this.aiTelemetricsScore,
      peerScore: peerScore ?? this.peerScore,
      socialScore: socialScore ?? this.socialScore,
    );
  }

  factory LobbyPlayer.fromJson(
    Map<String, dynamic> json, {
    String? hostId,
    String? localUserId,
  }) {
    final profileMap = json['profiles'] is Map
        ? Map<String, dynamic>.from(json['profiles'] as Map)
        : null;
    final resolvedUserId = json['user_id']?.toString() ?? '';
    final resolvedDisplayName = json['display_name']?.toString() ??
        profileMap?['username']?.toString() ??
        'Actor';
    final resolvedIsHost = json['is_host'] == true ||
        (hostId != null && hostId.isNotEmpty && resolvedUserId == hostId);
    final isLocalActor =
        localUserId != null && localUserId.isNotEmpty && resolvedUserId == localUserId;
    final resolvedAvatarId = isLocalActor
        ? AuthService.instance.currentUserAvatar
        : (json['avatar_archetype']?.toString() ??
            profileMap?['avatar_archetype']?.toString() ??
            AuthService.instance.currentUserAvatar);
    final resolvedPlatformBadge = isLocalActor
        ? CrossPlatformRuntime.presenceBadgeLabel
        : (json['platform_badge']?.toString() ?? '');

    return LobbyPlayer(
      id: json['id']?.toString() ?? '',
      lobbyId: json['lobby_id']?.toString() ?? '',
      userId: resolvedUserId,
      displayName: resolvedDisplayName,
      avatarArchetypeId: resolvedAvatarId,
      isHost: resolvedIsHost,
      isReady: json['is_ready'] == true,
      isSupportingRole: json['is_supporting_role'] == true,
      platformBadge: resolvedPlatformBadge,
      aiTelemetricsScore:
          (json['ai_telemetrics_score'] as num?)?.toDouble() ?? 0,
      peerScore: (json['peer_score'] as num?)?.toDouble() ?? 0,
      socialScore: (json['social_score'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'lobby_id': lobbyId,
        'user_id': userId,
        'display_name': displayName,
        'avatar_archetype': avatarArchetypeId,
        'is_host': isHost,
        'is_ready': isReady,
        'is_supporting_role': isSupportingRole,
        if (platformBadge.isNotEmpty) 'platform_badge': platformBadge,
        'ai_telemetrics_score': aiTelemetricsScore,
        'peer_score': peerScore,
        'social_score': socialScore,
      };
}

class LobbySession {
  final String id;
  final String roomCode;
  final String hostId;
  final SceneCategory selectedCategory;
  final String status;
  final int minPlayers;
  final int maxPlayers;
  final String? activeActorId;
  final ScenePrompt? activeScene;
  final int roundNumber;
  final String livekitRoomName;
  final List<LobbyPlayer> players;
  final int currentPlayerIndex;
  final int totalLocalPlayers;
  final TurnSelectionMethod turnSelectionMethod;
  final List<String> usedSceneIdsInMatch;

  const LobbySession({
    required this.id,
    required this.roomCode,
    required this.hostId,
    required this.selectedCategory,
    required this.status,
    this.minPlayers = 2,
    this.maxPlayers = 8,
    this.activeActorId,
    this.activeScene,
    this.roundNumber = 1,
    required this.livekitRoomName,
    this.players = const <LobbyPlayer>[],
    this.currentPlayerIndex = 0,
    this.totalLocalPlayers = 1,
    this.turnSelectionMethod = TurnSelectionMethod.callSheetDraw,
    this.usedSceneIdsInMatch = const <String>[],
  });

  LobbySession copyWith({
    SceneCategory? selectedCategory,
    String? status,
    String? activeActorId,
    ScenePrompt? activeScene,
    int? roundNumber,
    String? livekitRoomName,
    List<LobbyPlayer>? players,
    int? currentPlayerIndex,
    int? totalLocalPlayers,
    TurnSelectionMethod? turnSelectionMethod,
    List<String>? usedSceneIdsInMatch,
  }) {
    final nextPlayers = players ?? this.players;
    return LobbySession(
      id: id,
      roomCode: roomCode,
      hostId: hostId,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      status: status ?? this.status,
      minPlayers: minPlayers,
      maxPlayers: maxPlayers,
      activeActorId: activeActorId ?? this.activeActorId,
      activeScene: activeScene ?? this.activeScene,
      roundNumber: roundNumber ?? this.roundNumber,
      livekitRoomName: livekitRoomName ?? this.livekitRoomName,
      players: nextPlayers,
      currentPlayerIndex: currentPlayerIndex ?? this.currentPlayerIndex,
      totalLocalPlayers: totalLocalPlayers ??
          (nextPlayers.isNotEmpty ? nextPlayers.length : this.totalLocalPlayers),
      turnSelectionMethod: turnSelectionMethod ?? this.turnSelectionMethod,
      usedSceneIdsInMatch: usedSceneIdsInMatch ?? this.usedSceneIdsInMatch,
    );
  }

  /// Advances the session to [targetPlayerIndex] (0..7) and assigns a non-repeating
  /// scene of equal genre, difficulty, and acting method (or a Supporting Actor cue
  /// if that cast member is designated as a Supporting Actor/Actress).
  LobbySession advanceToPlayerTurn(int targetPlayerIndex) {
    final safePlayers = players;
    final clampedIndex = safePlayers.isEmpty
        ? 0
        : targetPlayerIndex.clamp(0, safePlayers.length - 1);
    final nextPlayer =
        safePlayers.isNotEmpty ? safePlayers[clampedIndex] : null;
    final reference = activeScene ??
        (kBuiltInSceneVault[selectedCategory]?.first ??
            kBuiltInSceneVault[SceneCategory.era1970To1999]!.first);
    final updatedUsed = <String>{
      ...usedSceneIdsInMatch,
      reference.id,
    };

    final bool isSupporting = nextPlayer?.isSupportingRole == true ||
        selectedCategory == SceneCategory.awardsBestSupportingActor;

    final ScenePrompt nextScene = clampedIndex == 0 && !isSupporting
        ? reference
        : selectEqualGenreUnplayedScene(
            referenceScene: reference,
            usedSceneIds: updatedUsed,
            isSupportingActor: isSupporting,
            playerTurnIndex: clampedIndex,
          );

    updatedUsed.add(nextScene.id);

    return copyWith(
      currentPlayerIndex: clampedIndex,
      activeActorId: nextPlayer?.userId ?? activeActorId,
      activeScene: nextScene,
      usedSceneIdsInMatch: updatedUsed.toList(growable: false),
    );
  }

  factory LobbySession.fromJson(
    Map<String, dynamic> json, {
    SceneCategory? fallbackCategory,
    ScenePrompt? fallbackScene,
    String? fallbackActorId,
    List<LobbyPlayer> players = const <LobbyPlayer>[],
    TurnSelectionMethod? fallbackTurnMethod,
    List<String> fallbackUsedSceneIds = const <String>[],
  }) {
    final roomCode = json['room_code']?.toString() ?? '000000';
    final rawLiveKitRoom = json['livekit_room_name']?.toString() ?? '';
    final payload = json['active_scene_payload'] ?? json['scenes'];

    ScenePrompt? parsedScene = fallbackScene;
    if (payload is Map) {
      parsedScene = ScenePrompt.fromJson(Map<String, dynamic>.from(payload));
    }

    final rawCategory = json['selected_category']?.toString();
    final resolvedCategory = (rawCategory != null && rawCategory.isNotEmpty)
        ? SceneCategory.fromKey(rawCategory)
        : (fallbackCategory ?? SceneCategory.era1970To1999);

    final rawTurnMethod = json['turn_selection_method']?.toString();
    final resolvedTurnMethod =
        (rawTurnMethod != null && rawTurnMethod.isNotEmpty)
            ? TurnSelectionMethod.fromKey(rawTurnMethod)
            : (fallbackTurnMethod ?? TurnSelectionMethod.callSheetDraw);

    final resolvedHostId = json['host_id']?.toString() ?? '';
    List<LobbyPlayer> resolvedPlayers = players;
    final rawPlayers = json['players'];
    if (rawPlayers is List && rawPlayers.isNotEmpty) {
      final parsedList = <LobbyPlayer>[];
      for (final item in rawPlayers) {
        if (item is Map) {
          parsedList.add(
            LobbyPlayer.fromJson(
              Map<String, dynamic>.from(item),
              hostId: resolvedHostId,
            ),
          );
        }
      }
      if (parsedList.isNotEmpty) {
        resolvedPlayers = parsedList;
      }
    }

    List<String> resolvedUsedIds = fallbackUsedSceneIds;
    final rawUsed = json['used_scene_ids'];
    if (rawUsed is List) {
      resolvedUsedIds = rawUsed
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }

    return LobbySession(
      id: json['id']?.toString() ?? '',
      roomCode: roomCode,
      hostId: resolvedHostId,
      selectedCategory: resolvedCategory,
      status: json['status']?.toString() ?? 'waiting',
      minPlayers: (json['min_players'] as num?)?.toInt() ?? 2,
      maxPlayers: (json['max_players'] as num?)?.toInt() ?? 8,
      activeActorId: json['active_actor_id']?.toString() ??
          fallbackActorId ??
          json['host_id']?.toString(),
      activeScene: parsedScene,
      roundNumber: (json['round_number'] as num?)?.toInt() ?? 1,
      livekitRoomName: rawLiveKitRoom.isNotEmpty
          ? rawLiveKitRoom
          : 'act_like_it_$roomCode',
      players: resolvedPlayers,
      currentPlayerIndex: (json['current_player_index'] as num?)?.toInt() ?? 0,
      totalLocalPlayers: resolvedPlayers.isNotEmpty
          ? resolvedPlayers.length
          : ((json['total_local_players'] as num?)?.toInt() ?? 1),
      turnSelectionMethod: resolvedTurnMethod,
      usedSceneIdsInMatch: resolvedUsedIds,
    );
  }
}

class LobbyRealtimeManager extends ChangeNotifier {
  LobbySession? _session;
  List<LobbyPlayer> _players = [];
  RealtimeChannel? _realtimeChannel;
  bool _isLoading = false;
  bool _isDisposed = false;
  String? _errorMessage;

  String _localUserId;
  String localDisplayName;

  LobbyRealtimeManager({
    String? userId,
    String? localDisplayName,
  })  : _localUserId = userId ??
            supabaseOrNull?.auth.currentUser?.id ??
            _generateEphemeralUuid(),
        localDisplayName = (localDisplayName != null &&
                localDisplayName.trim().isNotEmpty)
            ? localDisplayName.trim()
            : (AuthService.instance.currentProfile?.username.isNotEmpty == true
                ? AuthService.instance.currentProfile!.username
                : 'StageStar');

  String get localUserId => _localUserId;
  LobbySession? get session => _session;
  List<LobbyPlayer> get players => List.unmodifiable(_players);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool get isHost => _session != null && _session!.hostId == _localUserId;
  bool get canStartMatch =>
      _players.isNotEmpty &&
      _players.length <= 8 &&
      _players.every((p) => p.isReady || p.isHost);

  static Random _safeRandom() {
    try {
      return Random.secure();
    } catch (_) {
      return Random();
    }
  }

  static bool _isValidUuid(String? value) {
    if (value == null || value.isEmpty) return false;
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
  }

  static String _generateEphemeralUuid() {
    final random = _safeRandom();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int byte) => byte.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }

  static String generateSixDigitCode() {
    final random = _safeRandom();
    final code = 100000 + random.nextInt(900000);
    return code.toString();
  }

  static const String _kActiveRoomCodePrefsKey = 'active_room_code';
  static const String _kTelemetricsTokensPrefsKey = 'telemetrics_tokens';

  static Future<void> saveActiveRoomSession(String roomCode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kActiveRoomCodePrefsKey, roomCode.trim());
    } catch (_) {}
  }

  static Future<void> clearActiveRoomSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kActiveRoomCodePrefsKey);
    } catch (_) {}
  }

  static Future<String?> loadActiveRoomSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_kActiveRoomCodePrefsKey)?.trim();
      if (code != null && RegExp(r'^[0-9]{6}$').hasMatch(code)) {
        return code;
      }
    } catch (_) {}
    return null;
  }

  static Future<int> loadTelemetricsTokens() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_kTelemetricsTokensPrefsKey)) {
        await prefs.setInt(_kTelemetricsTokensPrefsKey, 25);
        return 25;
      }
      return prefs.getInt(_kTelemetricsTokensPrefsKey) ?? 25;
    } catch (_) {
      return 25;
    }
  }

  static Future<int> consumeTelemetricsToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = await loadTelemetricsTokens();
      final next = current > 0 ? current - 1 : 0;
      await prefs.setInt(_kTelemetricsTokensPrefsKey, next);
      return next;
    } catch (_) {
      return 25;
    }
  }

  void _syncSessionPlayers() {
    if (_session == null) return;
    _session = _session!.copyWith(
      players: List<LobbyPlayer>.unmodifiable(_players),
      totalLocalPlayers: _players.isNotEmpty ? _players.length : 1,
    );
  }

  void _notifySafely() {
    _syncSessionPlayers();
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  Future<String> _ensurePersistentDeviceUuid() async {
    if (_isValidUuid(_localUserId)) return _localUserId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('act_like_it_device_uuid_v1');
      if (saved != null && _isValidUuid(saved)) {
        _localUserId = saved;
        return saved;
      }
      final generated = _generateEphemeralUuid();
      await prefs.setString('act_like_it_device_uuid_v1', generated);
      _localUserId = generated;
      return generated;
    } catch (_) {
      final generated = _generateEphemeralUuid();
      _localUserId = generated;
      return generated;
    }
  }

  Future<String?> _ensureAuthenticatedAndProfile(SupabaseClient client) async {
    final fallbackUuid = await _ensurePersistentDeviceUuid();
    try {
      var currentUser = client.auth.currentUser;
      if (currentUser == null) {
        try {
          final anonRes = await client.auth.signInAnonymously();
          currentUser = anonRes.user;
        } catch (_) {
          // If Anonymous Auth is disabled in Supabase project settings,
          // proceed with the persistent device UUID under anon RLS policies.
        }
      }
      _localUserId = currentUser?.id ?? fallbackUuid;
      final cleanHandle = localDisplayName
          .trim()
          .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')
          .toLowerCase();
      final suffix = _localUserId.substring(0, 6);
      final uniqueUsername =
          '${cleanHandle.isEmpty ? 'actor' : cleanHandle}_$suffix';
      final birthYear = AuthService.instance.currentProfile?.birthYear ?? 1998;

      try {
        await client.from('profiles').upsert(
          {
            'id': _localUserId,
            'username': uniqueUsername,
            'birth_year': birthYear.clamp(1920, DateTime.now().year),
          },
          onConflict: 'id',
        );
      } catch (_) {}
      return _localUserId;
    } catch (_) {
      return client.auth.currentUser?.id ?? fallbackUuid;
    }
  }

  Future<void> createLobby({
    required String displayName,
    required SceneCategory category,
    ScenePrompt? preselectedPrompt,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    localDisplayName =
        displayName.trim().isEmpty ? 'Galaxy S26 Host' : displayName.trim();

    String roomCode = generateSixDigitCode();
    final defaultPrompt = preselectedPrompt ??
        (kBuiltInSceneVault[category]?.first ??
            kBuiltInSceneVault[SceneCategory.era1970To1999]!.first);
    final client = supabaseOrNull;

    if (client != null) {
      try {
        final authedUserId = await _ensureAuthenticatedAndProfile(client);
        if (authedUserId != null) {
          Map<String, dynamic>? insertedLobby;
          for (int attempt = 0; attempt < 3; attempt++) {
            roomCode = generateSixDigitCode();
            try {
              insertedLobby = await client
                  .from('lobbies')
                  .insert({
                    'room_code': roomCode,
                    'host_id': authedUserId,
                    if (_isValidUuid(defaultPrompt.id))
                      'active_scene_id': defaultPrompt.id,
                    'status': 'waiting',
                  })
                  .select('*, scenes(*)')
                  .single();
              break;
            } catch (_) {
              if (attempt == 2) rethrow;
            }
          }

          if (insertedLobby != null) {
            _session = LobbySession.fromJson(
              insertedLobby,
              fallbackCategory: category,
              fallbackScene: defaultPrompt,
              fallbackActorId: authedUserId,
            );

            await client.from('lobby_players').upsert(
              {
                'lobby_id': _session!.id,
                'user_id': authedUserId,
                'is_ready': true,
              },
              onConflict: 'lobby_id,user_id',
            );

            await _refreshPlayers(_session!.id);
            if (GameSettingsModal.latestConfig.turnMode == 'pass_and_play' &&
                _players.length < 2) {
              addLocalPassAndPlayPlayer();
            }
            _subscribeToLobbyRealtime(_session!);
            unawaited(saveActiveRoomSession(_session!.roomCode));
            _setLoading(false);
            return;
          }
        }
      } catch (_) {}
    }

    final livekitRoomName = 'act_like_it_$roomCode';
    final lobbyId = _generateEphemeralUuid();

    _players = [
      LobbyPlayer(
        id: 'p-host',
        lobbyId: lobbyId,
        userId: _localUserId,
        displayName: localDisplayName,
        avatarArchetypeId: AuthService.instance.currentUserAvatar,
        isHost: true,
        isReady: true,
      ),
    ];

    _session = LobbySession(
      id: lobbyId,
      roomCode: roomCode,
      hostId: _localUserId,
      selectedCategory: category,
      status: 'performing',
      activeActorId: _localUserId,
      activeScene: defaultPrompt,
      livekitRoomName: livekitRoomName,
      players: _players,
      currentPlayerIndex: 0,
      totalLocalPlayers: _players.length,
    );

    if (GameSettingsModal.latestConfig.turnMode == 'pass_and_play' &&
        _players.length < 2) {
      addLocalPassAndPlayPlayer();
    }
    _subscribeToLobbyRealtime(_session!);
    unawaited(saveActiveRoomSession(roomCode));
    _setLoading(false);
  }

  /// Adds 1 local Pass-and-Play player (e.g. Player 2, Player 3) for Couch Co-Op turn rotation.
  /// When [profile] is provided from `LocalCastRosterBottomSheet`, binds the slot to that
  /// distinct `ActorProfileState` so stats and takes log to their own profile instead of a generic "Player 2".
  void addLocalPassAndPlayPlayer([
    String? customName,
    ActorProfileState? profile,
  ]) {
    final currentSession = _session;
    if (currentSession == null) return;
    if (_players.length >= currentSession.maxPlayers) return;

    final nextNumber = _players.length + 1;
    final defaultArchetype = kFourteenAvatarArchetypes[
        (nextNumber - 1) % kFourteenAvatarArchetypes.length];
    final resolvedAvatarId =
        profile?.avatarArchetypeId.isNotEmpty == true
            ? profile!.avatarArchetypeId
            : defaultArchetype.id;
    final resolvedUserId =
        profile?.userId.isNotEmpty == true
            ? profile!.userId
            : 'local-player-$nextNumber';
    final playerName =
        (profile != null && profile.username.trim().isNotEmpty)
            ? profile.username.trim()
            : ((customName != null && customName.trim().isNotEmpty)
                ? customName.trim()
                : 'Player $nextNumber');

    _players = [
      ..._players,
      LobbyPlayer(
        id: 'p-local-$nextNumber-${resolvedUserId.hashCode.abs()}',
        lobbyId: currentSession.id,
        userId: resolvedUserId,
        displayName: playerName,
        avatarArchetypeId: resolvedAvatarId,
        isHost: false,
        isReady: true,
      ),
    ];
    _notifySafely();
  }

  /// Replaces an existing local Pass-and-Play slot (such as a generic "Player 2" slot)
  /// with a distinct local `ActorProfileState` selected from `LocalCastRosterBottomSheet`.
  void assignLocalPassAndPlayProfile(
    int playerIndex,
    ActorProfileState profile,
  ) {
    final currentSession = _session;
    if (currentSession == null) return;
    if (playerIndex < 0 || playerIndex >= _players.length) {
      addLocalPassAndPlayPlayer(profile.username, profile);
      return;
    }
    final existing = _players[playerIndex];
    final updated = List<LobbyPlayer>.from(_players);
    updated[playerIndex] = LobbyPlayer(
      id: existing.id,
      lobbyId: currentSession.id,
      userId: profile.userId,
      displayName: profile.username,
      avatarArchetypeId: profile.avatarArchetypeId,
      isHost: existing.isHost,
      isReady: true,
    );
    _players = updated;
    _notifySafely();
  }

  /// Adds 1 ready AI Co-Star per tap up to 8 total cast members in the Green Room.
  void addAiCoStar() {
    final currentSession = _session;
    if (currentSession == null) return;
    if (_players.length >= currentSession.maxPlayers) return;

    final nextIndex = _players.length;
    final archetype =
        kFourteenAvatarArchetypes[nextIndex % kFourteenAvatarArchetypes.length];
    final coStarName = '${archetype.name} (AI Co-Star)';

    _players = [
      ..._players,
      LobbyPlayer(
        id: 'p-ai-$nextIndex',
        lobbyId: currentSession.id,
        userId: 'ai-costar-$nextIndex',
        displayName: coStarName,
        avatarArchetypeId: archetype.id,
        isHost: false,
        isReady: true,
      ),
    ];
    _notifySafely();
  }

  Future<void> joinLobbyByCode({
    required String roomCode,
    required String displayName,
  }) async {
    final sanitizedCode = roomCode.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(sanitizedCode)) {
      _errorMessage = 'Enter a valid 6-digit numeric lobby code.';
      _notifySafely();
      return;
    }

    _setLoading(true);
    _errorMessage = null;
    localDisplayName =
        displayName.trim().isEmpty ? 'Remote Actor' : displayName.trim();

    final client = supabaseOrNull;
    if (client != null) {
      try {
        final authedUserId = await _ensureAuthenticatedAndProfile(client);
        final lobbyRecord = await client
            .from('lobbies')
            .select('*, scenes(*)')
            .eq('room_code', sanitizedCode)
            .maybeSingle();

        if (lobbyRecord != null && authedUserId != null) {
          final fallbackPrompt =
              kBuiltInSceneVault[SceneCategory.era1970To1999]!.first;
          final lobby = LobbySession.fromJson(
            Map<String, dynamic>.from(lobbyRecord as Map),
            fallbackCategory: SceneCategory.era1970To1999,
            fallbackScene: fallbackPrompt,
          );
          await client.from('lobby_players').upsert(
            {
              'lobby_id': lobby.id,
              'user_id': authedUserId,
              'is_ready': true,
            },
            onConflict: 'lobby_id,user_id',
          );
          _session = lobby;
          await _refreshPlayers(lobby.id);
          _subscribeToLobbyRealtime(lobby);
          unawaited(saveActiveRoomSession(sanitizedCode));
          _setLoading(false);
          return;
        }
      } catch (_) {}
    }

    final lobbyId = _generateEphemeralUuid();
    _session = LobbySession(
      id: lobbyId,
      roomCode: sanitizedCode,
      hostId: _localUserId,
      selectedCategory: SceneCategory.era1970To1999,
      status: 'performing',
      activeActorId: _localUserId,
      activeScene: kBuiltInSceneVault[SceneCategory.era1970To1999]!.first,
      livekitRoomName: 'act_like_it_$sanitizedCode',
    );
    _players = [
      LobbyPlayer(
        id: 'p-1',
        lobbyId: lobbyId,
        userId: _localUserId,
        displayName: localDisplayName,
        avatarArchetypeId: AuthService.instance.currentUserAvatar,
        isHost: true,
        isReady: true,
      ),
      LobbyPlayer(
        id: 'p-2',
        lobbyId: lobbyId,
        userId: 'remote-peer-1',
        displayName: 'Host Stage Partner',
        avatarArchetypeId: kFourteenAvatarArchetypes[1].id,
        isHost: false,
        isReady: true,
      ),
    ];
    _syncSessionPlayers();
    _subscribeToLobbyRealtime(_session!);
    unawaited(saveActiveRoomSession(sanitizedCode));
    _setLoading(false);
  }

  /// Queries open public lobbies (`status = 'waiting'`) on Supabase and joins immediately,
  /// or creates a new public ensemble lobby with an active co-star so solo players can jump right in.
  Future<void> quickJoinPublicLobby({
    required String displayName,
    required SceneCategory fallbackCategory,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    localDisplayName =
        displayName.trim().isEmpty ? 'StageStar' : displayName.trim();

    final client = supabaseOrNull;
    if (client != null) {
      try {
        final authedUserId = await _ensureAuthenticatedAndProfile(client);
        final openLobbyRow = await client
            .from('lobbies')
            .select('*, scenes(*)')
            .eq('status', 'waiting')
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();

        if (openLobbyRow != null && authedUserId != null) {
          final fallbackPrompt = kBuiltInSceneVault[fallbackCategory]?.first ??
              kBuiltInSceneVault[SceneCategory.era1970To1999]!.first;
          final lobby = LobbySession.fromJson(
            Map<String, dynamic>.from(openLobbyRow as Map),
            fallbackCategory: fallbackCategory,
            fallbackScene: fallbackPrompt,
          );
          await client.from('lobby_players').upsert(
            {
              'lobby_id': lobby.id,
              'user_id': authedUserId,
              'is_ready': true,
            },
            onConflict: 'lobby_id,user_id',
          );
          _session = lobby;
          await _refreshPlayers(lobby.id);
          if (_players.length < 2) {
            addAiCoStar();
          }
          _subscribeToLobbyRealtime(lobby);
          unawaited(saveActiveRoomSession(lobby.roomCode));
          _setLoading(false);
          return;
        }
      } catch (_) {}
    }

    await createLobby(
      displayName: localDisplayName,
      category: fallbackCategory,
    );
    if (_players.length < 2) {
      addAiCoStar();
    }
  }

  /// Removes and blocks a disruptive player from the current Green Room roster (UGC safety).
  void blockAndRemovePlayer(String targetUserId) {
    if (targetUserId == _localUserId) return;
    _players = _players.where((p) => p.userId != targetUserId).toList();
    _notifySafely();
  }

  Future<void> _broadcastLobbyStateSync(
    LobbySession session, {
    bool persistToSupabase = false,
  }) async {
    if (_isDisposed) return;

    if (persistToSupabase) {
      final client = supabaseOrNull;
      if (client != null && _isValidUuid(session.id)) {
        try {
          await client.from('lobbies').update(<String, dynamic>{
            'status': session.status,
            'selected_category': session.selectedCategory.key,
            'turn_selection_method': session.turnSelectionMethod.key,
            'current_player_index': session.currentPlayerIndex,
            'active_actor_id': _isValidUuid(session.activeActorId)
                ? session.activeActorId
                : null,
            if (session.activeScene != null &&
                _isValidUuid(session.activeScene!.id))
              'active_scene_id': session.activeScene!.id,
            if (session.activeScene != null)
              'active_scene_payload': session.activeScene!.toJson(),
            'used_scene_ids': session.usedSceneIdsInMatch,
          }).eq('id', session.id);
        } catch (_) {
          // Graceful fallback if optional migration columns aren't applied yet
          try {
            await client.from('lobbies').update(<String, dynamic>{
              'status': session.status,
              if (session.activeScene != null &&
                  _isValidUuid(session.activeScene!.id))
                'active_scene_id': session.activeScene!.id,
            }).eq('id', session.id);
          } catch (_) {}
        }
      }
    }

    final channel = _realtimeChannel;
    if (channel != null && !_isDisposed) {
      try {
        await channel.sendBroadcastMessage(
          event: 'lobby_state_sync',
          payload: <String, dynamic>{
            'lobby_id': session.id,
            'id': session.id,
            'room_code': session.roomCode,
            'host_id': session.hostId,
            'selected_category': session.selectedCategory.key,
            'status': session.status,
            'active_actor_id': session.activeActorId ?? _localUserId,
            if (session.activeScene != null)
              'active_scene_payload': session.activeScene!.toJson(),
            'livekit_room_name': session.livekitRoomName,
            'turn_selection_method': session.turnSelectionMethod.key,
            'current_player_index': session.currentPlayerIndex,
            'total_local_players': session.totalLocalPlayers,
            'used_scene_ids': session.usedSceneIdsInMatch,
            'players':
                session.players.map((p) => p.toJson()).toList(growable: false),
          },
        );
      } catch (_) {}
    }
  }

  /// Synchronizes Host match launch (`status: 'performing'`, full ordered 2-8 cast,
  /// first actor ID, initial scene, and turn order method) across Supabase DB & Realtime
  /// so remote players on separate phones automatically transition onto the Soundstage.
  Future<void> launchSynchronizedMatch(LobbySession syncedSession) async {
    if (_isDisposed) return;
    final activeSession = syncedSession.copyWith(
      status: 'performing',
      players: syncedSession.players.isNotEmpty
          ? syncedSession.players
          : List<LobbyPlayer>.unmodifiable(_players),
    );
    _players = List<LobbyPlayer>.from(activeSession.players);
    _session = activeSession;
    _notifySafely();
    await _broadcastLobbyStateSync(activeSession, persistToSupabase: true);
  }

  /// Sets the audition turn-order method (`Host Pick`, `Call Sheet Draw`, or `Audition Spin`)
  /// and re-orders the 2–8 player roster accordingly.
  void setTurnSelectionMethod(TurnSelectionMethod method) {
    if (_session == null || _isDisposed) return;
    final updatedPlayers = List<LobbyPlayer>.from(_players);
    if (updatedPlayers.length > 1) {
      if (method == TurnSelectionMethod.auditionSpin) {
        updatedPlayers.shuffle(_safeRandom());
      } else if (method == TurnSelectionMethod.callSheetDraw) {
        // Hollywood Call Sheet Draw: deterministic hash-weighted draw across all 2-8 actors
        final seed = _session!.roomCode.hashCode ^ DateTime.now().millisecond;
        updatedPlayers.sort(
          (a, b) => (a.userId.hashCode ^ seed)
              .compareTo(b.userId.hashCode ^ seed),
        );
      }
    }
    _players = updatedPlayers;
    _session = _session!.copyWith(
      turnSelectionMethod: method,
      players: List<LobbyPlayer>.unmodifiable(_players),
      activeActorId:
          _players.isNotEmpty ? _players.first.userId : _session!.activeActorId,
    );
    _notifySafely();
    unawaited(_broadcastLobbyStateSync(_session!, persistToSupabase: true));
  }

  /// Moves a specific player to Audition Slot #1 when `TurnSelectionMethod.hostPick` is active.
  void promotePlayerToFirstTurn(String userId) {
    if (_session == null || _isDisposed) return;
    final idx = _players.indexWhere((p) => p.userId == userId);
    if (idx <= 0) return;
    final updated = List<LobbyPlayer>.from(_players);
    final chosen = updated.removeAt(idx);
    updated.insert(0, chosen);
    _players = updated;
    _session = _session!.copyWith(
      turnSelectionMethod: TurnSelectionMethod.hostPick,
      players: List<LobbyPlayer>.unmodifiable(_players),
      activeActorId: chosen.userId,
    );
    _notifySafely();
    unawaited(_broadcastLobbyStateSync(_session!, persistToSupabase: true));
  }

  /// Toggles whether a cast member is called as a Supporting Actor / Actress
  /// (receiving a copyright-safe historical supporting line instead of a lead monologue).
  void togglePlayerSupportingRole(String userId) {
    if (_session == null || _isDisposed) return;
    final idx = _players.indexWhere((p) => p.userId == userId);
    if (idx == -1) return;
    final updated = List<LobbyPlayer>.from(_players);
    updated[idx] = updated[idx].copyWith(
      isSupportingRole: !updated[idx].isSupportingRole,
    );
    _players = updated;
    _notifySafely();
    if (_session != null) {
      unawaited(_broadcastLobbyStateSync(_session!, persistToSupabase: false));
    }
  }

  /// Updates the active scene & category in the Green Room from the 90-scene drawer
  /// and broadcasts the chosen scene to all connected cast members in real time.
  Future<void> selectSceneFromDrawer({
    required SceneCategory category,
    required ScenePrompt scene,
  }) async {
    if (_session == null || _isDisposed) return;
    _session = _session!.copyWith(
      selectedCategory: category,
      activeScene: scene,
    );
    _notifySafely();
    await _broadcastLobbyStateSync(_session!, persistToSupabase: true);
  }

  Future<void> toggleReadyState() async {
    if (_session == null) return;
    final idx = _players.indexWhere((p) => p.userId == _localUserId);
    if (idx == -1) return;

    final nextReady = !_players[idx].isReady;
    _players[idx] = _players[idx].copyWith(isReady: nextReady);
    _notifySafely();

    final client = supabaseOrNull;
    if (client != null) {
      try {
        await client
            .from('lobby_players')
            .update({'is_ready': nextReady})
            .eq('lobby_id', _session!.id)
            .eq('user_id', _localUserId);
      } catch (_) {}
    }

    final channel = _realtimeChannel;
    if (channel != null) {
      try {
        await channel.track({
          'user_id': _localUserId,
          'display_name': localDisplayName,
          'avatar_archetype': AuthService.instance.currentUserAvatar,
          'is_host': isHost,
          'is_ready': nextReady,
        });
      } catch (_) {}
    }
  }

  Future<void> startPerformanceRound() async {
    if (_session == null) return;
    _setLoading(true);

    final category = _session!.selectedCategory;
    await OfflineManager.instance.ensureInitialized();
    final cachedList =
        OfflineManager.instance.getCachedScenesForCategory(category);
    final random = _safeRandom();
    ScenePrompt chosenScene = cachedList.isNotEmpty
        ? cachedList[random.nextInt(cachedList.length)]
        : kBuiltInSceneVault[SceneCategory.era1970To1999]!.first;

    final client = supabaseOrNull;
    if (client != null) {
      try {
        final rows = await client
            .from('scenes')
            .select()
            .eq('category', category.label)
            .eq('is_late_night', false);
        if (rows.isNotEmpty) {
          chosenScene = ScenePrompt.fromJson(
            Map<String, dynamic>.from(rows[random.nextInt(rows.length)] as Map),
          );
        }
      } catch (_) {}
    }

    if (_session == null || _isDisposed) return;

    final firstActorId =
        _players.isNotEmpty ? _players.first.userId : _localUserId;
    _session = _session!.copyWith(
      status: 'performing',
      activeActorId: firstActorId,
      activeScene: chosenScene,
      currentPlayerIndex: 0,
      players: List<LobbyPlayer>.unmodifiable(_players),
      usedSceneIdsInMatch: <String>[chosenScene.id],
    );

    await _broadcastLobbyStateSync(_session!, persistToSupabase: true);

    _setLoading(false);
  }

  Future<void> _refreshPlayers(String lobbyId) async {
    final client = supabaseOrNull;
    if (client == null || _isDisposed) return;
    try {
      final data = await client
          .from('lobby_players')
          .select('*, profiles(username)')
          .eq('lobby_id', lobbyId)
          .order('joined_at', ascending: true);

      if (_isDisposed) return;
      final hostId = _session?.hostId;
      final fetchedPlayers = data.map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        if (map['user_id']?.toString() == _localUserId &&
            localDisplayName.isNotEmpty) {
          map['display_name'] = localDisplayName;
        }
        return LobbyPlayer.fromJson(
          map,
          hostId: hostId,
          localUserId: _localUserId,
        );
      }).toList();

      if (fetchedPlayers.isNotEmpty) {
        _players = fetchedPlayers;
        _mergeRealtimePresence();
        _notifySafely();
      }
    } catch (_) {}
  }

  void _mergeRealtimePresence() {
    final channel = _realtimeChannel;
    if (channel == null || _session == null) return;
    try {
      final presenceStates = channel.presenceState();
      final Map<String, Map<String, dynamic>> presenceByUser = {};
      for (final state in presenceStates) {
        for (final presence in state.presences) {
          final payload = Map<String, dynamic>.from(presence.payload);
          final uid = payload['user_id']?.toString() ?? '';
          if (uid.isNotEmpty) {
            presenceByUser[uid] = payload;
          }
        }
      }
      if (presenceByUser.isEmpty) return;

      for (int i = 0; i < _players.length; i++) {
        final existing = _players[i];
        final p = presenceByUser[existing.userId];
        if (p != null) {
          final isLocal = existing.userId == _localUserId;
          _players[i] = LobbyPlayer(
            id: existing.id,
            lobbyId: existing.lobbyId,
            userId: existing.userId,
            displayName: p['display_name']?.toString() ?? existing.displayName,
            avatarArchetypeId: isLocal
                ? AuthService.instance.currentUserAvatar
                : (p['avatar_archetype']?.toString() ??
                    existing.avatarArchetypeId),
            isHost: p['is_host'] == true || existing.isHost,
            isReady: p['is_ready'] is bool
                ? p['is_ready'] as bool
                : existing.isReady,
            isSupportingRole: existing.isSupportingRole,
            platformBadge: isLocal
                ? CrossPlatformRuntime.presenceBadgeLabel
                : (p['platform_badge']?.toString() ?? existing.platformBadge),
            aiTelemetricsScore: existing.aiTelemetricsScore,
            peerScore: existing.peerScore,
            socialScore: existing.socialScore,
          );
        }
      }

      // Add any remote players discovered via Realtime Presence who are not yet in _players
      final existingUserIds = _players.map((e) => e.userId).toSet();
      bool addedRemotePlayer = false;
      for (final entry in presenceByUser.entries) {
        final uid = entry.key;
        final p = entry.value;
        if (!existingUserIds.contains(uid)) {
          _players.add(
            LobbyPlayer(
              id: 'p-rt-$uid',
              lobbyId: _session!.id,
              userId: uid,
              displayName: p['display_name']?.toString() ?? 'Remote Co-Star',
              avatarArchetypeId: p['avatar_archetype']?.toString() ??
                  kFourteenAvatarArchetypes.first.id,
              isHost: p['is_host'] == true,
              isReady: p['is_ready'] is bool ? p['is_ready'] as bool : true,
              platformBadge: p['platform_badge']?.toString() ?? '',
            ),
          );
          addedRemotePlayer = true;
        }
      }
      if (addedRemotePlayer && _players.length > 2) {
        // Remove synthetic fallback placeholder if a real remote player joined via Presence
        _players.removeWhere((p) => p.userId == 'remote-peer-1');
      }
    } catch (_) {}
  }

  Future<void> _handleLobbyPostgresChange(
    Map<String, dynamic> newRecord,
  ) async {
    if (newRecord.isEmpty || _session == null || _isDisposed) return;

    final current = _session!;
    ScenePrompt? resolvedScene = current.activeScene;
    final newSceneId = newRecord['active_scene_id']?.toString();

    if (newSceneId != null &&
        newSceneId.isNotEmpty &&
        newSceneId != current.activeScene?.id) {
      final client = supabaseOrNull;
      if (client != null) {
        try {
          final sceneRow = await client
              .from('scenes')
              .select()
              .eq('id', newSceneId)
              .maybeSingle();
          if (sceneRow != null) {
            resolvedScene = ScenePrompt.fromJson(
              Map<String, dynamic>.from(sceneRow as Map),
            );
          }
        } catch (_) {}
      }
    }

    if (_isDisposed || _session == null) return;
    _session = LobbySession.fromJson(
      newRecord,
      fallbackCategory: current.selectedCategory,
      fallbackScene: resolvedScene,
      fallbackActorId: current.activeActorId,
      players: _players,
      fallbackTurnMethod: current.turnSelectionMethod,
      fallbackUsedSceneIds: current.usedSceneIdsInMatch,
    );
    _notifySafely();
  }

  void _subscribeToLobbyRealtime(LobbySession lobby) {
    final client = supabaseOrNull;
    if (client == null) return;
    _realtimeChannel?.unsubscribe();

    final channel = client.channel(
      'lobby:${lobby.roomCode}',
      opts: const RealtimeChannelConfig(ack: true),
    );

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'lobbies',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: lobby.id,
          ),
          callback: (payload) {
            _handleLobbyPostgresChange(payload.newRecord);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'lobby_players',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'lobby_id',
            value: lobby.id,
          ),
          callback: (_) {
            _refreshPlayers(lobby.id);
          },
        )
        .onBroadcast(
          event: 'lobby_state_sync',
          callback: (payload) {
            if (_session == null || _isDisposed) return;
            final synced = LobbySession.fromJson(
              payload,
              fallbackCategory: _session!.selectedCategory,
              fallbackScene: _session!.activeScene,
              fallbackActorId: _session!.activeActorId,
              players: _players,
              fallbackTurnMethod: _session!.turnSelectionMethod,
              fallbackUsedSceneIds: _session!.usedSceneIdsInMatch,
            );
            if (synced.players.isNotEmpty) {
              _players = List<LobbyPlayer>.from(synced.players);
            }
            _session = synced;
            _notifySafely();
          },
        )
        .onPresenceSync((_) {
          if (_isDisposed) return;
          _mergeRealtimePresence();
          _notifySafely();
        })
        .subscribe((status, [error]) async {
          if (status == RealtimeSubscribeStatus.subscribed && !_isDisposed) {
            try {
              await channel.track({
                'user_id': _localUserId,
                'display_name': localDisplayName,
                'avatar_archetype': AuthService.instance.currentUserAvatar,
                'platform_badge': CrossPlatformRuntime.presenceBadgeLabel,
                'is_host': isHost,
                'is_ready': true,
              });
            } catch (_) {}
          }
        });

    CrossPlatformRuntime.syncBrowserUrlRoomCode(lobby.roomCode);
    _realtimeChannel = channel;
  }

  Future<void> leaveLobby() async {
    final client = supabaseOrNull;
    final activeLobbyId = _session?.id;
    if (client != null && activeLobbyId != null && _isValidUuid(activeLobbyId)) {
      try {
        await client
            .from('lobby_players')
            .delete()
            .eq('lobby_id', activeLobbyId)
            .eq('user_id', _localUserId);
      } catch (_) {}
    }

    try {
      await _realtimeChannel?.untrack();
    } catch (_) {}
    await _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;
    _session = null;
    _players = [];
    CrossPlatformRuntime.syncBrowserUrlRoomCode(null);
    unawaited(clearActiveRoomSession());
    _notifySafely();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    _notifySafely();
  }

  @override
  void dispose() {
    _isDisposed = true;
    final ch = _realtimeChannel;
    final activeLobbyId = _session?.id;
    _realtimeChannel = null;
    _session = null;
    _players = [];

    if (ch != null) {
      unawaited(() async {
        try {
          await ch.untrack();
        } catch (_) {}
        try {
          await ch.unsubscribe();
          await supabaseOrNull?.removeChannel(ch);
        } catch (_) {}
      }());
    }

    final client = supabaseOrNull;
    if (client != null && activeLobbyId != null && _isValidUuid(activeLobbyId)) {
      unawaited(
        client
            .from('lobby_players')
            .delete()
            .eq('lobby_id', activeLobbyId)
            .eq('user_id', _localUserId)
            .then((_) {}, onError: (_) {}),
      );
    }
    super.dispose();
  }
}
