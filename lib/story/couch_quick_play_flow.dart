import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../auth/auth_service.dart';
import '../ui/boondocks_character_rig.dart';
import '../ui/game_settings_modal.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/soundstage_audio_controller.dart';
import '../ui/transitions.dart';
import '../webrtc_manager.dart';
import 'living_media_card.dart';
import 'quick_play_catalog_15.dart';
import 'quick_play_controller.dart';
import '../multiplayer/universal_step_ack_engine.dart';
import '../multiplayer/step_acknowledgment_overlay.dart';

/// Represents a local actor seated in a Couch Pass & Play Quick Play session (2-8 players).
class CouchActorEntry {
  final String userId;
  final String displayName;
  final String avatarArchetypeId;
  final bool isGuest;
  final List<double> roundScores;

  const CouchActorEntry({
    required this.userId,
    required this.displayName,
    required this.avatarArchetypeId,
    this.isGuest = false,
    this.roundScores = const <double>[],
  });

  double get totalScore {
    double sum = 0.0;
    for (final s in roundScores) {
      if (s.isFinite) sum += s;
    }
    return sum;
  }

  double get averageScore {
    if (roundScores.isEmpty) return 0.0;
    return totalScore / roundScores.length;
  }

  CouchActorEntry withAddedScore(double score) {
    final safe = score.isFinite ? score.clamp(0.0, 100.0).toDouble() : 0.0;
    return CouchActorEntry(
      userId: userId,
      displayName: displayName,
      avatarArchetypeId: avatarArchetypeId,
      isGuest: isGuest,
      roundScores: <double>[...roundScores, safe],
    );
  }
}

/// Configuration returned by [CouchPassPlaySetupSheet].
class CouchMatchConfig {
  final List<CouchActorEntry> actors;
  final int totalRounds;
  final QuickPlayFilter filter;

  const CouchMatchConfig({
    required this.actors,
    required this.totalRounds,
    required this.filter,
  });
}

/// Bottom sheet allowing players to assemble 2-8 local actors (saved profiles
/// with their permanent Face/Voice calibrations + 1-tap Guest Actors) and roll
/// straight into a Pass-the-Phone Quick Play showdown.
class CouchPassPlaySetupSheet extends StatefulWidget {
  final QuickPlayFilter initialFilter;

  const CouchPassPlaySetupSheet({
    super.key,
    required this.initialFilter,
  });

  static Future<CouchMatchConfig?> show(
    BuildContext context, {
    required QuickPlayFilter initialFilter,
  }) {
    return showModalBottomSheet<CouchMatchConfig>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xCC04060A),
      builder: (_) => CouchPassPlaySetupSheet(initialFilter: initialFilter),
    );
  }

  @override
  State<CouchPassPlaySetupSheet> createState() =>
      _CouchPassPlaySetupSheetState();
}

class _CouchPassPlaySetupSheetState extends State<CouchPassPlaySetupSheet> {
  static const int _kMinPlayers = 2;
  static const int _kMaxPlayers = 8;

  final List<CouchActorEntry> _selectedActors = <CouchActorEntry>[];
  late QuickPlayFilter _selectedFilter;
  int _totalRounds = 1;
  int _guestCounter = 1;

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    _seedInitialCast();
  }

  void _seedInitialCast() {
    final auth = AuthService.instance;
    final active = auth.currentProfile;
    final seenIds = <String>{};

    if (active != null) {
      seenIds.add(active.userId);
      _selectedActors.add(
        CouchActorEntry(
          userId: active.userId,
          displayName: active.displayName,
          avatarArchetypeId: active.avatarId,
          isGuest: false,
        ),
      );
    }

    for (final profile in auth.savedProfiles) {
      if (_selectedActors.length >= 2) break;
      if (seenIds.contains(profile.userId)) continue;
      seenIds.add(profile.userId);
      _selectedActors.add(
        CouchActorEntry(
          userId: profile.userId,
          displayName: profile.displayName,
          avatarArchetypeId: profile.avatarId,
          isGuest: false,
        ),
      );
    }

    // Always start with at least 2 players ready for instant couch play
    while (_selectedActors.length < _kMinPlayers) {
      final idx = _selectedActors.length;
      final archetype =
          kFourteenAvatarArchetypes[idx % kFourteenAvatarArchetypes.length];
      _selectedActors.add(
        CouchActorEntry(
          userId: 'local-player-guest-$_guestCounter',
          displayName: 'Guest Star $_guestCounter',
          avatarArchetypeId: archetype.id,
          isGuest: true,
        ),
      );
      _guestCounter += 1;
    }
  }

  Future<void> _openAddGuestDialog() async {
    if (_selectedActors.length >= _kMaxPlayers) return;
    HapticFeedback.selectionClick();
    final nameController = TextEditingController(
      text: 'Guest Star $_guestCounter',
    );
    String chosenAvatarId = kFourteenAvatarArchetypes[
            _selectedActors.length % kFourteenAvatarArchetypes.length]
        .id;

    final CouchActorEntry? created = await showDialog<CouchActorEntry>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF0E1320),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFFFD700), width: 1.5),
              ),
              title: Text(
                'ADD GUEST ACTOR',
                style: GoogleFonts.bebasNeue(
                  fontSize: 22,
                  letterSpacing: 1.3,
                  color: const Color(0xFFFFD700),
                ),
              ),
              content: SizedBox(
                width: 340,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: nameController,
                      maxLength: 22,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Stage Name',
                        labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                        filled: true,
                        fillColor: const Color(0xFF07090E),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'CHOOSE CHARACTER ARCHETYPE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF5DEB3),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 84,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kFourteenAvatarArchetypes.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, index) {
                          final arch = kFourteenAvatarArchetypes[index];
                          final isSelected = arch.id == chosenAvatarId;
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setDialogState(() => chosenAvatarId = arch.id);
                            },
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFFFFD700)
                                          : const Color(0xFF334155),
                                      width: isSelected ? 2.4 : 1.0,
                                    ),
                                  ),
                                  child: BoondocksAvatarPortrait(
                                    archetype: arch,
                                    size: 48,
                                    isSelected: isSelected,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                SizedBox(
                                  width: 62,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      arch.name,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                        color: isSelected
                                            ? const Color(0xFFFFD700)
                                            : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text(
                    'CANCEL',
                    style: TextStyle(color: Color(0xFF94A3B8)),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                  ),
                  onPressed: () {
                    final rawName = nameController.text.trim();
                    final cleanName =
                        rawName.isEmpty ? 'Guest Star $_guestCounter' : rawName;
                    Navigator.of(dialogCtx).pop(
                      CouchActorEntry(
                        userId:
                            'local-player-guest-${DateTime.now().millisecondsSinceEpoch}-$_guestCounter',
                        displayName: cleanName,
                        avatarArchetypeId: chosenAvatarId,
                        isGuest: true,
                      ),
                    );
                  },
                  child: const Text(
                    'ADD TO CAST',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    if (created != null && mounted) {
      setState(() {
        _guestCounter += 1;
        _selectedActors.add(created);
      });
    }
  }

  void _toggleSavedProfile(ActorProfileState profile) {
    HapticFeedback.selectionClick();
    final existingIdx =
        _selectedActors.indexWhere((a) => a.userId == profile.userId);
    if (existingIdx >= 0) {
      if (_selectedActors.length <= _kMinPlayers) return;
      setState(() => _selectedActors.removeAt(existingIdx));
    } else {
      if (_selectedActors.length >= _kMaxPlayers) return;
      setState(() {
        _selectedActors.add(
          CouchActorEntry(
            userId: profile.userId,
            displayName: profile.displayName,
            avatarArchetypeId: profile.avatarId,
            isGuest: false,
          ),
        );
      });
    }
  }

  void _removeActorAt(int index) {
    if (_selectedActors.length <= _kMinPlayers) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedActors.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final savedProfiles = AuthService.instance.savedProfiles;
    final selectedIds = _selectedActors.map((a) => a.userId).toSet();

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.only(top: 28),
        decoration: const BoxDecoration(
          color: Color(0xFF07090E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(color: Color(0xFFFFD700), width: 2.0),
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF334155),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0x26E11342),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE11342)),
                    ),
                    child: const Icon(
                      Icons.weekend_rounded,
                      color: Color(0xFFFFD700),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'COUCH PASS & PLAY · 2–8 ACTORS',
                            style: GoogleFonts.bebasNeue(
                              fontSize: 24,
                              letterSpacing: 1.4,
                              color: const Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                        const Text(
                          'One phone. Pass between actors. 100% AI Director judging & per-profile calibration.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Active Cast Roster
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'CAST ROSTER (${_selectedActors.length}/$_kMaxPlayers)',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                      letterSpacing: 1.0,
                    ),
                  ),
                  if (_selectedActors.length < _kMaxPlayers)
                    TextButton.icon(
                      onPressed: _openAddGuestDialog,
                      icon: const Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 16,
                        color: Color(0xFF0CB6D4),
                      ),
                      label: const Text(
                        '+ ADD GUEST ACTOR',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0CB6D4),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < _selectedActors.length; i++)
                    _buildCastChip(_selectedActors[i], i),
                ],
              ),

              if (savedProfiles.length > 1) ...[
                const SizedBox(height: 16),
                const Text(
                  'SAVED DEVICE PROFILES (TAP TO ADD/REMOVE)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: savedProfiles.map((profile) {
                    final active = selectedIds.contains(profile.userId);
                    return FilterChip(
                      selected: active,
                      backgroundColor: const Color(0xFF0E1320),
                      selectedColor: const Color(0x33FFD700),
                      checkmarkColor: const Color(0xFFFFD700),
                      side: BorderSide(
                        color: active
                            ? const Color(0xFFFFD700)
                            : const Color(0xFF334155),
                      ),
                      label: Text(
                        '@${profile.stageHandle.isNotEmpty ? profile.stageHandle : profile.displayName}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color:
                              active ? const Color(0xFFFFD700) : Colors.white70,
                        ),
                      ),
                      onSelected: (_) => _toggleSavedProfile(profile),
                    );
                  }).toList(growable: false),
                ),
              ],

              const SizedBox(height: 18),
              // Rounds selector
              const Text(
                'ROUNDS PER ACTOR',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF5DEB3),
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final rounds in const <int>[1, 2, 3]) ...[
                    if (rounds > 1) const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _totalRounds = rounds);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: _totalRounds == rounds
                                ? const Color(0x33FFD700)
                                : const Color(0xFF0E1320),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _totalRounds == rounds
                                  ? const Color(0xFFFFD700)
                                  : const Color(0xFF334155),
                              width: _totalRounds == rounds ? 1.8 : 1.0,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              rounds == 1 ? '1 ROUND' : '$rounds ROUNDS',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: _totalRounds == rounds
                                    ? const Color(0xFFFFD700)
                                    : Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 16),
              const Text(
                'SCENE DIFFICULTY DECK',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF5DEB3),
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (int i = 0; i < QuickPlayFilter.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedFilter = QuickPlayFilter.values[i];
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedFilter == QuickPlayFilter.values[i]
                                ? QuickPlayFilter.values[i].accentColor
                                    .withValues(alpha: 0.25)
                                : const Color(0xFF0E1320),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  _selectedFilter == QuickPlayFilter.values[i]
                                      ? QuickPlayFilter.values[i].accentColor
                                      : const Color(0xFF334155),
                              width: 1.4,
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              QuickPlayFilter.values[i].pillLabel,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color:
                                    _selectedFilter == QuickPlayFilter.values[i]
                                        ? Colors.white
                                        : const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 22),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD700),
                    foregroundColor: const Color(0xFF07090E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _selectedActors.length >= _kMinPlayers
                      ? () {
                          HapticFeedback.heavyImpact();
                          Navigator.of(context).pop(
                            CouchMatchConfig(
                              actors: List<CouchActorEntry>.unmodifiable(
                                _selectedActors,
                              ),
                              totalRounds: _totalRounds,
                              filter: _selectedFilter,
                            ),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.movie_creation_rounded, size: 22),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'ROLL COUCH SHOWDOWN (${_selectedActors.length} ACTORS · ${_totalRounds}R)',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCastChip(CouchActorEntry actor, int index) {
    final arch = resolveAvatarArchetype(actor.avatarArchetypeId);
    final canRemove = _selectedActors.length > _kMinPlayers;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1320),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: arch.rimAccentColor.withValues(alpha: 0.75),
          width: 1.4,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BoondocksAvatarPortrait(
            archetype: arch,
            size: 32,
            isSelected: true,
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actor.displayName,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                actor.isGuest ? 'GUEST · P${index + 1}' : 'SAVED PROFILE · P${index + 1}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  color: actor.isGuest
                      ? const Color(0xFF0CB6D4)
                      : const Color(0xFFFFD700),
                ),
              ),
            ],
          ),
          if (canRemove) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => _removeActorAt(index),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Color(0xFFE11342),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full-screen Couch Pass & Play Match Runner.
///
/// Orchestrates Pass-the-Phone handoff screens, launches 100% AI-judged
/// [LiveKitSoundstageScreen] turns for each player (with their own calibration
/// baseline loaded by `profileId`), tracks live standings, and crowns the
/// Couch Showdown Winner on an animated 24K Gold Podium.
class CouchPassPlayMatchRunner extends StatefulWidget {
  final CouchMatchConfig config;

  const CouchPassPlayMatchRunner({
    super.key,
    required this.config,
  });

  @override
  State<CouchPassPlayMatchRunner> createState() =>
      _CouchPassPlayMatchRunnerState();
}

class _CouchPassPlayMatchRunnerState extends State<CouchPassPlayMatchRunner> {
  late List<CouchActorEntry> _actors;
  int _currentRound = 1;
  int _currentPlayerIdx = 0;
  bool _isMatchFinished = false;
  bool _isLaunchingTurn = false;
  bool _showStandings = false;
  bool _showHandoffSpotlightStinger = false;
  int _handoffStingerGeneration = 0;
  String? _lastSceneId;
  String? _lastCompletedBanner;

  @override
  void initState() {
    super.initState();
    _actors = List<CouchActorEntry>.from(widget.config.actors);
    unawaited(_enableWakelock());
    SoundstageAudioController.instance.enterZone(SoundstageZone.lobbyHype);
    if (_actors.isNotEmpty) {
      final first = _actors.first;
      UniversalStepAckBus.instance.emit(
        mode: GameModeAckContext.couchPassAndPlay,
        phase: MatchAckPhase.matchStart,
        playerNumber: 1,
        playerHandle: first.displayName,
        headline: '🛋️ COUCH MATCH START — PLAYER 1 START',
        subtitle:
            'Pass phone to ${first.displayName.toUpperCase()} · Round 1 of ${widget.config.totalRounds}',
        isEndingAck: false,
      );
      UniversalStepAckBus.instance.updateObserverState(
        LiveTurnObserverState(
          isActive: true,
          mode: GameModeAckContext.couchPassAndPlay,
          activePlayerNumber: 1,
          activePlayerHandle: UniversalStepAckBus.formatHandle(
            first.displayName,
            fallbackPlayerNumber: 1,
          ),
          activeActionLabel: 'STARTING',
          secondsRemaining: null,
          completedPlayersCount: 0,
          totalPlayersCount: _actors.length,
          localViewerPlayerNumber: 1,
          localViewerHasFinished: false,
          actOrRoundLabel: 'ROUND 1/${widget.config.totalRounds}',
        ),
      );
    }
  }

  Future<void> _enableWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  @override
  void dispose() {
    try {
      unawaited(WakelockPlus.disable());
    } catch (_) {}
    super.dispose();
  }

  Future<void> _launchCurrentActorTake() async {
    if (_isLaunchingTurn || _isMatchFinished) return;
    setState(() => _isLaunchingTurn = true);
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playTransitionBrassHit());

    try {
      final activeActor = _actors[_currentPlayerIdx];
      final quickPlayScene = await QuickPlayController.pickUnplayedQuickPlayScene(
        filter: widget.config.filter,
        excludeSceneId: _lastSceneId,
      );
      _lastSceneId = quickPlayScene.id;
      final scene = quickPlayScene.toScenePrompt();

      // Lock 100% AI Director Judging + 15s Curveball for Couch Pass & Play
      GameSettingsModal.latestConfig = GameSettingsModal.latestConfig.copyWith(
        aiTelemetricsEnabled: true,
        peerJudgingEnabled: false,
        socialJudgingEnabled: false,
        screenTestDuetMode: false,
        stoneFacedNoLaughHazard: quickPlayScene.stoneFacedHazard,
        improvRouletteWildcard: quickPlayScene.improvCurveball.trim().isNotEmpty,
        lifeIsImprovMode: false,
        turnMode: 'pass_and_play',
      );

      final lobbyPlayers = _actors
          .asMap()
          .entries
          .map(
            (e) => LobbyPlayer(
              id: 'couch_${e.key}_${e.value.userId}',
              lobbyId: 'couch_quick_play',
              userId: e.value.userId,
              displayName: e.value.displayName,
              avatarArchetypeId: e.value.avatarArchetypeId,
              isHost: e.key == 0,
              isReady: true,
            ),
          )
          .toList(growable: false);

      final session = LobbySession(
        id: 'couch_qp_${DateTime.now().millisecondsSinceEpoch}',
        roomCode: 'COUCH${_currentRound}P${_currentPlayerIdx + 1}',
        hostId: _actors.first.userId,
        selectedCategory: scene.category,
        status: 'in_progress',
        minPlayers: _actors.length,
        maxPlayers: _actors.length,
        activeActorId: activeActor.userId,
        activeScene: scene,
        roundNumber: _currentRound,
        livekitRoomName:
            'local_couch_r${_currentRound}_p${_currentPlayerIdx}_${scene.id}',
        players: lobbyPlayers,
        currentPlayerIndex: _currentPlayerIdx,
        totalLocalPlayers: _actors.length,
      );

      if (!mounted) return;
      final int activePlayerNum = _currentPlayerIdx + 1;
      UniversalStepAckBus.instance.emit(
        mode: GameModeAckContext.couchPassAndPlay,
        phase: MatchAckPhase.nextPlayerStart,
        playerNumber: activePlayerNum,
        playerHandle: activeActor.displayName,
        headline: '🎬 PLAYER $activePlayerNum START',
        subtitle:
            '${activeActor.displayName.toUpperCase()} · "${scene.title}" (Round $_currentRound/${widget.config.totalRounds})',
        isEndingAck: false,
      );
      final double? returnedScore =
          await BespokeTransitionEngine.navigate<double?>(
        context: context,
        type: BespokeTransitionType.soundstageApertureEntry,
        destination: LiveKitSoundstageScreen(
          lobbySession: session,
          localUserId: activeActor.userId,
          localDisplayName: activeActor.displayName,
          isQuickPlayMode: true,
          returnVerdictScore: true,
        ),
      );

      if (!mounted) return;
      if (returnedScore != null) {
        final safeScore = returnedScore.isFinite
            ? returnedScore.clamp(0.0, 100.0).toDouble()
            : 0.0;
        final int wrappedPlayerNum = _currentPlayerIdx + 1;
        bool advancedToNextActor = false;
        setState(() {
          _actors[_currentPlayerIdx] =
              _actors[_currentPlayerIdx].withAddedScore(safeScore);
          _lastCompletedBanner =
              '${activeActor.displayName} scored ${safeScore.toStringAsFixed(1)} / 100!';

          if (_currentPlayerIdx + 1 < _actors.length) {
            _currentPlayerIdx += 1;
            advancedToNextActor = true;
          } else if (_currentRound < widget.config.totalRounds) {
            _currentRound += 1;
            _currentPlayerIdx = 0;
            advancedToNextActor = true;
          } else {
            _isMatchFinished = true;
          }
          if (advancedToNextActor) {
            _handoffStingerGeneration += 1;
            _showHandoffSpotlightStinger = true;
          }
        });

        UniversalStepAckBus.instance.emit(
          mode: GameModeAckContext.couchPassAndPlay,
          phase: MatchAckPhase.playerTurnDone,
          playerNumber: wrappedPlayerNum,
          playerHandle: activeActor.displayName,
          headline: _isMatchFinished
              ? '✅ PLAYER $wrappedPlayerNum DONE!'
              : '✅ PLAYER $wrappedPlayerNum DONE! PASS TO PLAYER ${_currentPlayerIdx + 1}',
          subtitle:
              '${activeActor.displayName.toUpperCase()} locked ${safeScore.toStringAsFixed(1)}/100',
          isEndingAck: true,
          score: safeScore,
        );

        if (_isMatchFinished) {
          UniversalStepAckBus.instance.emit(
            mode: GameModeAckContext.couchPassAndPlay,
            phase: MatchAckPhase.allPlayersDone,
            playerNumber: _actors.length,
            playerHandle: activeActor.displayName,
            headline:
                '✅ ALL PLAYERS DONE (${_actors.length}/${_actors.length})',
            subtitle: 'All Couch Pass & Play rounds tallied!',
            isEndingAck: true,
          );
          UniversalStepAckBus.instance.emit(
            mode: GameModeAckContext.couchPassAndPlay,
            phase: MatchAckPhase.matchComplete,
            playerNumber: _actors.length,
            playerHandle: activeActor.displayName,
            headline: '🏆 COUCH SHOWDOWN COMPLETE — THAT\'S A WRAP!',
            subtitle: 'Opening Premiere Winner Podium',
            isEndingAck: true,
          );
          UniversalStepAckBus.instance.updateObserverState(
            LiveTurnObserverState(
              isActive: true,
              mode: GameModeAckContext.couchPassAndPlay,
              activePlayerNumber: _actors.length,
              activePlayerHandle: UniversalStepAckBus.formatHandle(
                activeActor.displayName,
                fallbackPlayerNumber: _actors.length,
              ),
              activeActionLabel: 'ALL DONE',
              secondsRemaining: null,
              completedPlayersCount: _actors.length,
              totalPlayersCount: _actors.length,
              localViewerPlayerNumber: wrappedPlayerNum,
              localViewerHasFinished: true,
              actOrRoundLabel: 'FINAL PODIUM',
            ),
          );
          HapticFeedback.heavyImpact();
          unawaited(SoundstageAudioController.instance.playPremiereStinger());
        } else {
          final nextUp = _actors[_currentPlayerIdx];
          UniversalStepAckBus.instance.updateObserverState(
            LiveTurnObserverState(
              isActive: true,
              mode: GameModeAckContext.couchPassAndPlay,
              activePlayerNumber: _currentPlayerIdx + 1,
              activePlayerHandle: UniversalStepAckBus.formatHandle(
                nextUp.displayName,
                fallbackPlayerNumber: _currentPlayerIdx + 1,
              ),
              activeActionLabel: 'STARTING',
              secondsRemaining: null,
              completedPlayersCount: _currentPlayerIdx,
              totalPlayersCount: _actors.length,
              localViewerPlayerNumber: wrappedPlayerNum,
              localViewerHasFinished: true,
              actOrRoundLabel:
                  'ROUND $_currentRound/${widget.config.totalRounds}',
            ),
          );
          if (advancedToNextActor) {
            unawaited(
              SoundstageAudioController.instance.playTransitionBrassHit(),
            );
          }
          SoundstageAudioController.instance.enterZone(SoundstageZone.lobbyHype);
        }
      } else {
        SoundstageAudioController.instance.enterZone(SoundstageZone.lobbyHype);
      }
    } finally {
      if (mounted) setState(() => _isLaunchingTurn = false);
    }
  }

  void _resetForRematch() {
    HapticFeedback.heavyImpact();
    unawaited(SoundstageAudioController.instance.playTransitionBrassHit());
    setState(() {
      _actors = widget.config.actors
          .map(
            (a) => CouchActorEntry(
              userId: a.userId,
              displayName: a.displayName,
              avatarArchetypeId: a.avatarArchetypeId,
              isGuest: a.isGuest,
            ),
          )
          .toList(growable: true);
      _currentRound = 1;
      _currentPlayerIdx = 0;
      _isMatchFinished = false;
      _lastCompletedBanner = null;
      _showStandings = false;
    });
    SoundstageAudioController.instance.enterZone(SoundstageZone.lobbyHype);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).pop();
          },
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _isMatchFinished
                ? 'COUCH SHOWDOWN · WINNER PODIUM'
                : 'COUCH PASS & PLAY · ROUND $_currentRound/${widget.config.totalRounds}',
            style: GoogleFonts.bebasNeue(
              fontSize: 22,
              letterSpacing: 1.4,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
        actions: [
          if (!_isMatchFinished)
            TextButton.icon(
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _showStandings = !_showStandings);
              },
              icon: Icon(
                _showStandings
                    ? Icons.visibility_off_rounded
                    : Icons.leaderboard_rounded,
                size: 16,
                color: const Color(0xFF0CB6D4),
              ),
              label: Text(
                _showStandings ? 'HIDE BOARD' : 'SCORES',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0CB6D4),
                ),
              ),
            ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: _isMatchFinished
                ? _buildWinnerPodiumView()
                : _buildPassThePhoneHandoffView(),
          ),
          if (_showHandoffSpotlightStinger)
            BespokeVideoStingerOverlay(
              key: ValueKey<int>(_handoffStingerGeneration),
              assetPath: DashboardMediaRegistry.transitionCouchHandoff,
              onCompleted: () {
                if (!mounted) return;
                setState(() => _showHandoffSpotlightStinger = false);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildPassThePhoneHandoffView() {
    final nextActor = _actors[_currentPlayerIdx];
    final arch = resolveAvatarArchetype(nextActor.avatarArchetypeId);
    final sortedStandings = List<CouchActorEntry>.from(_actors)
      ..sort((a, b) => b.totalScore.compareTo(a.totalScore));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LivePlayerStatusStrip(
            margin: EdgeInsets.only(bottom: 12),
            compact: true,
          ),
          if (_lastCompletedBanner != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x2210B981),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF10B981),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastCompletedBanner!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF6EE7B7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Pass-the-Phone Spotlight Card
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF161A2B), Color(0xFF090C14)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFFD700), width: 2.0),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33FFD700),
                  blurRadius: 22,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x33E11342),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFE11342)),
                  ),
                  child: Text(
                    'PASS THE PHONE · ACTOR ${_currentPlayerIdx + 1} OF ${_actors.length}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                BoondocksCharacterRig(
                  archetype: arch,
                  size: 126,
                  isSelected: true,
                ),
                const SizedBox(height: 14),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'PASS THE PHONE TO',
                    style: GoogleFonts.bebasNeue(
                      fontSize: 20,
                      letterSpacing: 2.0,
                      color: const Color(0xFF94A3B8),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    nextActor.displayName.toUpperCase(),
                    style: GoogleFonts.cinzel(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${widget.config.filter.pillLabel} DECK · 100% AI DIRECTOR JUDGING · ROUND $_currentRound OF ${widget.config.totalRounds}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0CB6D4),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD700),
                      foregroundColor: const Color(0xFF07090E),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _isLaunchingTurn ? null : _launchCurrentActorTake,
                    icon: const Icon(Icons.videocam_rounded, size: 22),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _isLaunchingTurn
                            ? 'PREPARING SOUNDSTAGE...'
                            : 'I\'M ${nextActor.displayName.toUpperCase()} · START MY TAKE →',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_showStandings) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1320),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'LIVE COUCH LEADERBOARD',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFFD700),
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (int i = 0; i < sortedStandings.length; i++)
                    _buildStandingRow(sortedStandings[i], i + 1),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWinnerPodiumView() {
    final ranked = List<CouchActorEntry>.from(_actors)
      ..sort((a, b) => b.totalScore.compareTo(a.totalScore));
    final winner = ranked.first;
    final winnerArch = resolveAvatarArchetype(winner.avatarArchetypeId);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xFF2B1A06), Color(0xFF0B0E17)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFFD700), width: 2.4),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x44FFD700),
                  blurRadius: 28,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                const Text(
                  '🏆 COUCH SHOWDOWN CHAMPION 🏆',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFD700),
                    letterSpacing: 1.3,
                  ),
                ),
                const SizedBox(height: 14),
                BoondocksCharacterRig(
                  archetype: winnerArch,
                  size: 132,
                  isSelected: true,
                ),
                const SizedBox(height: 12),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    winner.displayName.toUpperCase(),
                    style: GoogleFonts.cinzel(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'TOTAL: ${winner.totalScore.toStringAsFixed(1)} PTS · AVG ${winner.averageScore.toStringAsFixed(1)} / 100',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF10B981),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1320),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'FINAL ACADEMY STANDINGS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF5DEB3),
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 10),
                for (int i = 0; i < ranked.length; i++)
                  _buildStandingRow(ranked[i], i + 1),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: const Color(0xFF07090E),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _resetForRematch,
              icon: const Icon(Icons.replay_rounded, size: 20),
              label: const Text(
                'PLAY COUCH REMATCH',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFF5DEB3),
                side: const BorderSide(color: Color(0xFFF5DEB3)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.home_rounded, size: 18),
              label: const Text(
                'RETURN TO RED CARPET',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStandingRow(CouchActorEntry actor, int rank) {
    final arch = resolveAvatarArchetype(actor.avatarArchetypeId);
    final medal = switch (rank) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => '#$rank',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: rank == 1 ? const Color(0x1FFFD700) : const Color(0xFF07090E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              rank == 1 ? const Color(0xFFFFD700) : const Color(0xFF1E293B),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              medal,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Color(0xFFFFD700),
              ),
            ),
          ),
          BoondocksAvatarPortrait(
            archetype: arch,
            size: 30,
            isSelected: rank == 1,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              actor.displayName,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          Text(
            '${actor.totalScore.toStringAsFixed(1)} PTS',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color:
                  rank == 1 ? const Color(0xFFFFD700) : const Color(0xFF0CB6D4),
            ),
          ),
        ],
      ),
    );
  }
}
