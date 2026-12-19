import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../ui/game_settings_modal.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/soundstage_audio_controller.dart';
import '../webrtc_manager.dart';
import 'living_media_card.dart';
import 'single_player_dialogue_director.dart';
import 'story_asset_registry.dart';
import 'story_catalog_35.dart';
import 'story_economy_guard.dart';
import 'story_finale_reward_screen.dart';
import 'story_models.dart';
import 'story_state_manager.dart';
import '../multiplayer/universal_step_ack_engine.dart';
import '../qa/qa_overlay.dart';

/// Graphic-Novel Cutscene & Soundstage Bridge for each of the 35 Season 1 Episodes.
///
/// Features:
/// - Full-bleed cutscene `.mp4` / `.webp` via `LivingMediaCard` with audio toggle.
/// - 2.5D breathing character portrait (`LivingCharacterPortrait`) with comic speed-lines.
/// - Lower-third Persona / Boondocks typewriter dialogue box with tap-to-advance and "SKIP TO CAMERA".
/// - Direct launch into `LiveKitSoundstageScreen` (100% AI Judging locked; AI Co-Star Duet
///   enabled on Boss Duets; Stone-Faced Hazard enabled on Flashbulb Freddie's Press Gauntlet).
/// - Post-verdict orchestration: Failing-Forward (`<65`) vs. 1-Token Director's Mulligan,
///   `14_choice_fork` split-screen Career Choice modal, Next Episode transition, or
///   `StoryFinaleRewardScreen` on Act V completion!
class StoryCutsceneScreen extends StatefulWidget {
  final StoryEpisode episode;
  final bool skipEconomyCheckOnEntry;

  const StoryCutsceneScreen({
    super.key,
    required this.episode,
    this.skipEconomyCheckOnEntry = false,
  });

  @override
  State<StoryCutsceneScreen> createState() => _StoryCutsceneScreenState();
}

class _StoryCutsceneScreenState extends State<StoryCutsceneScreen>
    with WidgetsBindingObserver {
  int _beatIndex = 0;
  int _visibleChars = 0;
  Timer? _typewriterTimer;
  final SinglePlayerDialogueDirector _dialogueDirector =
      SinglePlayerDialogueDirector();
  late bool _cutsceneMuted =
      !SoundstageAudioController.instance.masterEnabled ||
          GameSettingsModal.masterAudioVolume <= 0.0;
  bool _rollingCamera = false;

  StoryEpisode get _ep => widget.episode;
  StoryDialogueBeat get _currentBeat =>
      _ep.dialogueBeats[_beatIndex.clamp(0, _ep.dialogueBeats.length - 1).toInt()];
  StoryMediaSlot get _activeCutsceneSlot => StoryAssetRegistry.cutsceneForAct(
        _ep.actNumber,
        overrideKey: _ep.cutsceneOverrideKey,
      );

  void _syncBackgroundAudioForCutscene() {
    if (_cutsceneMuted) {
      unawaited(_dialogueDirector.stopAll());
      unawaited(
        SoundstageAudioController.instance.stopAllMusicAndSfx(
          markSilentLiveStage: false,
        ),
      );
      return;
    }
    if (!_activeCutsceneSlot.isSilentLoop) {
      unawaited(
        SoundstageAudioController.instance.stopAllMusicAndSfx(
          markSilentLiveStage: true,
        ),
      );
    } else if (SoundstageAudioController.instance.masterEnabled &&
        SoundstageAudioController.instance.musicEnabled) {
      unawaited(
        SoundstageAudioController.instance.enterZone(
          SoundstageZone.starDressingRoom,
        ),
      );
    }
  }

  void _playAudioForCurrentBeat() {
    if (_cutsceneMuted || !SoundstageAudioController.instance.masterEnabled) {
      unawaited(_dialogueDirector.stopAll());
      return;
    }
    unawaited(
      _dialogueDirector.playCutsceneBeatAudio(
        sceneId: _ep.id,
        beatIndex: _beatIndex,
        muted: _cutsceneMuted,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    QaBugReporterOverlay.setAutoDockedForFocusMode(true);
    _syncBackgroundAudioForCutscene();
    unawaited(_dialogueDirector.ensureManifestLoaded());
    unawaited(StoryStateManager.instance.markEpisodeDiscovered(_ep.id));
    final String actorHandle =
        AuthService.instance.currentProfile?.displayName ?? 'STAGESTAR';
    UniversalStepAckBus.instance.emit(
      mode: _ep.isBossDuet
          ? GameModeAckContext.screenTestDuet
          : GameModeAckContext.storyMode,
      phase: MatchAckPhase.matchStart,
      playerNumber: 1,
      playerHandle: actorHandle,
      headline: _ep.isBossDuet
          ? '🎬 EPISODE ${_ep.episodeNumber} BOSS DUET · PLAYER 1 START'
          : '🎬 EPISODE ${_ep.episodeNumber} · PLAYER 1 START',
      subtitle: 'ACT ${_ep.actNumber} · ${_ep.title.toUpperCase()}',
      isEndingAck: false,
    );
    _startTypewriterForCurrentBeat();
    _playAudioForCurrentBeat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _typewriterTimer?.cancel();
      unawaited(_dialogueDirector.stopAll());
    } else if (state == AppLifecycleState.resumed && mounted) {
      _syncBackgroundAudioForCutscene();
      if (_visibleChars < _currentBeat.line.length) {
        _startTypewriterForCurrentBeat();
      }
    }
  }

  void _startTypewriterForCurrentBeat() {
    _typewriterTimer?.cancel();
    _visibleChars = 0;
    final total = _currentBeat.line.length;
    _typewriterTimer = Timer.periodic(
      const Duration(milliseconds: 18),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_visibleChars >= total) {
          timer.cancel();
          return;
        }
        setState(() {
          _visibleChars = math.min(total, _visibleChars + 2);
        });
      },
    );
  }

  void _advanceDialogueOrRoll() {
    HapticFeedback.selectionClick();
    final fullLen = _currentBeat.line.length;
    if (_visibleChars < fullLen) {
      _typewriterTimer?.cancel();
      setState(() => _visibleChars = fullLen);
      return;
    }
    if (_beatIndex + 1 < _ep.dialogueBeats.length) {
      setState(() => _beatIndex += 1);
      _startTypewriterForCurrentBeat();
      _playAudioForCurrentBeat();
      return;
    }
    unawaited(_launchSoundstageTake());
  }

  @override
  void dispose() {
    QaBugReporterOverlay.setAutoDockedForFocusMode(false);
    WidgetsBinding.instance.removeObserver(this);
    _typewriterTimer?.cancel();
    unawaited(_dialogueDirector.stopAll());
    _dialogueDirector.dispose();
    super.dispose();
  }

  Future<void> _launchSoundstageTake() async {
    if (_rollingCamera) return;
    setState(() => _rollingCamera = true);
    HapticFeedback.heavyImpact();
    await _dialogueDirector.stopAll();
    await SoundstageAudioController.instance.stopAllMusicAndSfx(
      markSilentLiveStage: true,
    );

    try {
      final storyMgr = StoryStateManager.instance;
      await storyMgr.ensureLoaded();
      final auth = AuthService.instance;
      final profile = auth.currentProfile;
      final actorId = profile?.userId ?? 'story_solo_actor';
      final actorName = profile?.displayName ?? 'StageStar';
      final avatarId = auth.currentUserAvatar;

      final scenePrompt = _ep.toScenePrompt(
        directorsCutNewGamePlus: storyMgr.state.newGamePlusActive,
      );

      // Lock 100% AI Director Judging + episode-specific mechanics (Boss Duet / Stone-Faced / Curveball)
      GameSettingsModal.latestConfig = GameSettingsModal.latestConfig.copyWith(
        aiTelemetricsEnabled: true,
        peerJudgingEnabled: false,
        socialJudgingEnabled: false,
        screenTestDuetMode: _ep.isBossDuet,
        stoneFacedNoLaughHazard: _ep.stoneFacedHazard,
        improvRouletteWildcard:
            _ep.mandatoryCurveball || _ep.improvCurveball.trim().isNotEmpty,
        lifeIsImprovMode: false,
        turnMode: 'pass_and_play',
      );

      final session = LobbySession(
        id: 'story_${_ep.id}_${DateTime.now().millisecondsSinceEpoch}',
        roomCode: 'STORY${_ep.actNumber}',
        hostId: actorId,
        selectedCategory: scenePrompt.category,
        status: 'in_progress',
        minPlayers: 1,
        maxPlayers: 1,
        activeActorId: actorId,
        activeScene: scenePrompt,
        roundNumber: _ep.episodeNumber,
        livekitRoomName: 'story_stage_${_ep.id}',
        players: <LobbyPlayer>[
          LobbyPlayer(
            id: 'story_$actorId',
            lobbyId: 'story_${_ep.id}',
            userId: actorId,
            displayName: actorName,
            avatarArchetypeId: avatarId,
            isHost: true,
            isReady: true,
          ),
        ],
        currentPlayerIndex: 0,
        totalLocalPlayers: 1,
      );

      if (!mounted) return;
      UniversalStepAckBus.instance.emit(
        mode: _ep.isBossDuet
            ? GameModeAckContext.screenTestDuet
            : GameModeAckContext.storyMode,
        phase: MatchAckPhase.cutsceneDone,
        playerNumber: 1,
        playerHandle: actorName,
        headline: '✅ CUTSCENE DONE · TO STAGE!',
        subtitle: _ep.isBossDuet
            ? 'EP ${_ep.episodeNumber} Boss Duet vs ${(_ep.bossCoStarName ?? 'RIVAL').toUpperCase()}'
            : 'EP ${_ep.episodeNumber} · Rolling Solo Soundstage',
        isEndingAck: true,
      );
      final double? verdictScore = await Navigator.of(context).push<double?>(
        StageSharedTransitionRoute<double?>(
          page: LiveKitSoundstageScreen(
            lobbySession: session,
            localUserId: actorId,
            localDisplayName: actorName,
            storyEpisodeId: _ep.id,
            openCoStarLeadAHandle: _ep.bossCoStarName,
          ),
        ),
      );

      if (!mounted) return;
      _syncBackgroundAudioForCutscene();
      if (verdictScore == null) {
        // Actor backed out before completing the take
        return;
      }

      final resolution = await storyMgr.recordEpisodePerformance(
        episode: _ep,
        finalScore: verdictScore,
      );

      if (!mounted) return;
      await _handlePostTakeResolution(resolution);
    } finally {
      if (mounted) setState(() => _rollingCamera = false);
    }
  }

  Future<void> _handlePostTakeResolution(StoryTakeResolution res) async {
    final String actorHandle =
        AuthService.instance.currentProfile?.displayName ?? 'STAGESTAR';
    final bool isComeback = res.band == StoryTakeBand.needsDetourOrMulligan;
    UniversalStepAckBus.instance.emit(
      mode: _ep.isBossDuet
          ? GameModeAckContext.screenTestDuet
          : GameModeAckContext.storyMode,
      phase: MatchAckPhase.playerTurnDone,
      playerNumber: 1,
      playerHandle: actorHandle,
      headline: isComeback
          ? '✅ COMEBACK BRANCH UNLOCKED'
          : '✅ EPISODE ${_ep.episodeNumber} DONE!',
      subtitle: isComeback
          ? 'Score ${res.finalScore.toStringAsFixed(1)} · Choose Free B-Movie Detour or Director\'s Mulligan'
          : 'ACT ${_ep.actNumber} · ${_ep.title.toUpperCase()} cleared',
      isEndingAck: true,
      score: res.finalScore,
    );
    final StoryEpisode? nextEp = res.nextEpisodeId != null
        ? StoryCatalog.byId(res.nextEpisodeId!)
        : null;
    if (!isComeback && nextEp != null && nextEp.actNumber > _ep.actNumber) {
      UniversalStepAckBus.instance.emit(
        mode: GameModeAckContext.storyMode,
        phase: MatchAckPhase.actComplete,
        playerNumber: 1,
        playerHandle: actorHandle,
        headline: '✅ ACT ${_ep.actNumber} COMPLETE!',
        subtitle: 'Advancing to Act ${nextEp.actNumber} of Hollywood Rise',
        isEndingAck: true,
        score: res.finalScore,
      );
    }

    // 1. Season 1 Finale Ending completed -> Golden Envelope + 24K Oscar Titan Reward Screen!
    if (res.triggersSeasonFinaleScreen) {
      await Navigator.of(context).pushReplacement(
        StageSharedTransitionRoute(
          page: StoryFinaleRewardScreen(
            earnedEnding: res.resolvedEnding ?? StoryEndingId.oscarTitan,
            finaleScore: res.finalScore,
          ),
        ),
      );
      return;
    }

    // 2. Score < 65.0 -> Failing-Forward B-Movie Detour (FREE) OR Director's Mulligan (1 AI Token)
    if (res.band == StoryTakeBand.needsDetourOrMulligan) {
      await _showFailingForwardOrMulliganSheet(res);
      return;
    }

    // 3. Passed with Career Choice Fork -> Interactive `14_choice_fork` Split-Screen Modal
    if (res.choiceFork != null) {
      await _showCareerChoiceForkModal(res.choiceFork!, res.finalScore);
      return;
    }

    // 4. Passed cleanly -> Post-Scene Victory Sheet leading directly to Next Episode
    await _showNextEpisodeBanner(res);
  }

  String _defaultDetourForAct(int actNumber) {
    switch (actNumber) {
      case 1:
        return 's1_e04';
      case 2:
        return 's1_e11';
      case 3:
        return 's1_e18';
      case 4:
      case 5:
      default:
        return 's1_e26';
    }
  }

  Future<void> _showFailingForwardOrMulliganSheet(
    StoryTakeResolution res,
  ) async {
    final bool isAlreadyComebackDetour = _ep.isFailingForward;
    final detourId = isAlreadyComebackDetour
        ? _ep.id
        : (res.failingForwardEpisodeId ?? _defaultDetourForAct(_ep.actNumber));
    final detourEp = StoryCatalog.byId(detourId);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        bool actionBusy = false;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final maxH = MediaQuery.sizeOf(sheetCtx).height * 0.88;
            return PopScope(
              canPop: false,
              child: SafeArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxH),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B101B),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: const Color(0xFFE11342),
                        width: 1.8,
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'DIRECTOR CALLED CUT · ${res.finalScore.toStringAsFixed(1)} / 100',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFE11342),
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'NO GAME OVER — FAIL FORWARD!',
                            style: GoogleFonts.cinzel(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFFFFD700),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0x22E11342),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0x66E11342)),
                            ),
                            child: Text(
                              _ep.reactionBeatForScore(res.finalScore),
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFFDE68A),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isAlreadyComebackDetour
                                ? 'Every legend fights back! Retry "${detourEp.title}" for FREE to lock your comeback pass, or spend 1 AI Token for an instant Director\'s Mulligan retake!'
                                : 'Hollywood loves a wild comeback. Take the hilarious FREE detour "${detourEp.title}" to unlock the Comeback Underdog arc, or spend 1 AI Token for an instant Director\'s Mulligan retake!',
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0CB6D4),
                              foregroundColor: const Color(0xFF05070B),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: actionBusy
                                ? null
                                : () async {
                                    setSheetState(() => actionBusy = true);
                                    HapticFeedback.heavyImpact();
                                    Navigator.of(sheetCtx).pop();
                                    if (isAlreadyComebackDetour) {
                                      if (!mounted) return;
                                      unawaited(_launchSoundstageTake());
                                      return;
                                    }
                                    final nextEp = await StoryStateManager.instance
                                        .acceptFailingForwardDetour(detourEp.id);
                                    if (!mounted) return;
                                    await Navigator.of(context).pushReplacement(
                                      StageSharedTransitionRoute(
                                        page: StoryCutsceneScreen(
                                          episode: nextEp,
                                          skipEconomyCheckOnEntry: true,
                                        ),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.bolt_rounded),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                isAlreadyComebackDetour
                                    ? 'FREE COMEBACK RETRY: ${detourEp.title.toUpperCase()}'
                                    : 'FREE FAILING-FORWARD: ${detourEp.title.toUpperCase()}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFFFD700),
                              side: const BorderSide(
                                color: Color(0xFFFFD700),
                                width: 1.5,
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 13,
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: actionBusy
                                ? null
                                : () async {
                                    setSheetState(() => actionBusy = true);
                                    final grant = await StoryEconomyGuard
                                        .requestDirectorsMulliganAccess(
                                      context: sheetCtx,
                                    );
                                    if (!grant.allowed) {
                                      if (sheetCtx.mounted) {
                                        setSheetState(() => actionBusy = false);
                                      }
                                      return;
                                    }
                                    if (sheetCtx.mounted) {
                                      Navigator.of(sheetCtx).pop();
                                    }
                                    if (!mounted) return;
                                    unawaited(_launchSoundstageTake());
                                  },
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'DIRECTOR\'S MULLIGAN · INSTANT RETAKE (1 AI TOKEN)',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCareerChoiceForkModal(
    StoryChoiceFork fork,
    double score,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        bool actionCommitted = false;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final maxH = MediaQuery.sizeOf(sheetCtx).height * 0.90;
            return PopScope(
              canPop: false,
              child: SafeArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxH),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B101B),
                      borderRadius: BorderRadius.circular(24),
                      border:
                          Border.all(color: const Color(0xFFFFD700), width: 1.8),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 120,
                            child: LivingMediaCard(
                              slot: StoryAssetRegistry.choiceForkCard,
                              accentColor: const Color(0xFFFFD700),
                              fallbackIcon: Icons.alt_route_rounded,
                              fallbackTitle: 'CAREER CROSSROADS',
                              overlayChild: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Align(
                                  alignment: Alignment.bottomLeft,
                                  child: Text(
                                    'TAKE VERDICT: ${score.toStringAsFixed(1)} / 100 · CHOOSE YOUR DESTINY',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFFFD700),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            fork.promptHeadline,
                            style: GoogleFonts.cinzel(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _ep.reactionBeatForScore(score),
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.38,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            fork.subheadline,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 14),
                          LayoutBuilder(
                            builder: (ctx, box) {
                              final leftTile = _buildChoiceBranchTile(
                                option: fork.leftOption,
                                accent: const Color(0xFF0CB6D4),
                                onTap: () async {
                                  if (actionCommitted) return;
                                  setSheetState(() => actionCommitted = true);
                                  HapticFeedback.heavyImpact();
                                  UniversalStepAckBus.instance.emit(
                                    mode: GameModeAckContext.storyMode,
                                    phase: MatchAckPhase.choiceForkLocked,
                                    playerNumber: 1,
                                    playerHandle: AuthService.instance
                                            .currentProfile?.displayName ??
                                        'STAGESTAR',
                                    headline: '✅ CAREER CHOICE LOCKED',
                                    subtitle:
                                        'Branch locked: ${fork.leftOption.title.toUpperCase()}',
                                    isEndingAck: true,
                                  );
                                  Navigator.of(sheetCtx).pop();
                                  final target = await StoryStateManager
                                      .instance
                                      .commitCareerChoice(fork.leftOption);
                                  await _navigateToFollowUpEpisode(
                                    target,
                                    popToHubIfBlocked: true,
                                  );
                                },
                              );
                              final rightTile = _buildChoiceBranchTile(
                                option: fork.rightOption,
                                accent: const Color(0xFFE11342),
                                onTap: () async {
                                  if (actionCommitted) return;
                                  setSheetState(() => actionCommitted = true);
                                  HapticFeedback.heavyImpact();
                                  UniversalStepAckBus.instance.emit(
                                    mode: GameModeAckContext.storyMode,
                                    phase: MatchAckPhase.choiceForkLocked,
                                    playerNumber: 1,
                                    playerHandle: AuthService.instance
                                            .currentProfile?.displayName ??
                                        'STAGESTAR',
                                    headline: '✅ CAREER CHOICE LOCKED',
                                    subtitle:
                                        'Branch locked: ${fork.rightOption.title.toUpperCase()}',
                                    isEndingAck: true,
                                  );
                                  Navigator.of(sheetCtx).pop();
                                  final target = await StoryStateManager
                                      .instance
                                      .commitCareerChoice(fork.rightOption);
                                  await _navigateToFollowUpEpisode(
                                    target,
                                    popToHubIfBlocked: true,
                                  );
                                },
                              );
                              if (box.maxWidth < 400) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    leftTile,
                                    const SizedBox(height: 10),
                                    rightTile,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: leftTile),
                                  const SizedBox(width: 10),
                                  Expanded(child: rightTile),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatMoneyDelta(int dollars) {
    if (dollars >= 1000000) {
      return '+\$${(dollars / 1000000).toStringAsFixed(1)}M';
    }
    if (dollars >= 1000) {
      return '+\$${(dollars / 1000).toStringAsFixed(0)}K';
    }
    return '+\$$dollars';
  }

  Widget _buildChoiceBranchTile({
    required StoryChoiceOption option,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final deltas = <Widget>[
      if (option.indieCredDelta != 0)
        _buildDeltaChip(
          '+${option.indieCredDelta} INDIE',
          const Color(0xFF0CB6D4),
        ),
      if (option.tabloidHeatDelta != 0)
        _buildDeltaChip(
          '+${option.tabloidHeatDelta} TABLOID',
          const Color(0xFFE11342),
        ),
      if (option.rivalHeatDelta != 0)
        _buildDeltaChip(
          '+${option.rivalHeatDelta} RIVAL',
          const Color(0xFFF59E0B),
        ),
      if (option.boxOfficeDeltaDollars > 0)
        _buildDeltaChip(
          _formatMoneyDelta(option.boxOfficeDeltaDollars),
          const Color(0xFFFFD700),
        ),
    ];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF121A2B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent, width: 1.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  option.badgeLabel,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              option.title,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              option.subtitle,
              style: const TextStyle(
                fontSize: 11,
                height: 1.35,
                color: Color(0xFFCBD5E1),
              ),
            ),
            if (deltas.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: deltas,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDeltaChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }

  Future<void> _showNextEpisodeBanner(StoryTakeResolution res) async {
    final nextEp =
        res.nextEpisodeId != null ? StoryCatalog.byId(res.nextEpisodeId!) : null;
    final isAList = res.band == StoryTakeBand.aListBreakthrough;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        bool actionCommitted = false;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final maxH = MediaQuery.sizeOf(sheetCtx).height * 0.88;
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxH),
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B101B),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isAList
                          ? const Color(0xFFFFD700)
                          : const Color(0xFF10B981),
                      width: 1.8,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          isAList
                              ? '⭐ A-LIST BREAKTHROUGH · ${res.finalScore.toStringAsFixed(1)} / 100'
                              : '🎬 MADE THE FINAL CUT · ${res.finalScore.toStringAsFixed(1)} / 100',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: isAList
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF34D399),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          nextEp != null
                              ? 'UP NEXT: EP ${nextEp.episodeNumber} · ${nextEp.title}'
                              : 'EPISODE COMPLETE!',
                          style: GoogleFonts.cinzel(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _ep.reactionBeatForScore(res.finalScore),
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF5DEB3),
                          ),
                        ),
                        if (nextEp != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            nextEp.subtitle,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (nextEp != null)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFFD700),
                              foregroundColor: const Color(0xFF05070B),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: actionCommitted
                                ? null
                                : () async {
                                    setSheetState(() => actionCommitted = true);
                                    Navigator.of(sheetCtx).pop();
                                    await _navigateToFollowUpEpisode(
                                      nextEp,
                                      popToHubIfBlocked: true,
                                    );
                                  },
                            icon: const Icon(Icons.movie_filter_rounded),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'CONTINUE TO EPISODE ${nextEp.episodeNumber}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: actionCommitted
                              ? null
                              : () {
                                  setSheetState(() => actionCommitted = true);
                                  Navigator.of(sheetCtx).pop();
                                  if (mounted) Navigator.of(context).pop();
                                },
                          child: const Text(
                            'RETURN TO HOLLYWOOD CAREER MAP',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _navigateToFollowUpEpisode(
    StoryEpisode nextEp, {
    bool popToHubIfBlocked = false,
  }) async {
    if (!mounted) return;
    final grant = await StoryEconomyGuard.requestStoryEpisodeAccess(
      context: context,
      episode: nextEp,
    );
    if (!mounted) return;
    if (!grant.allowed) {
      if (popToHubIfBlocked) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E293B),
            content: Text(
              'Ep ${nextEp.episodeNumber} (${nextEp.title}) unlocked on your Career Map! Earn +2 free tokens or return tomorrow to roll.',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFFFFD700),
              ),
            ),
          ),
        );
        Navigator.of(context).pop();
      }
      return;
    }
    await Navigator.of(context).pushReplacement(
      StageSharedTransitionRoute(
        page: StoryCutsceneScreen(
          episode: nextEp,
          skipEconomyCheckOnEntry: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cutsceneSlot = _activeCutsceneSlot;
    final beat = _currentBeat;
    final visibleLine = beat.line.substring(
      0,
      _visibleChars.clamp(0, beat.line.length).toInt(),
    );
    final isLastBeat = _beatIndex >= _ep.dialogueBeats.length - 1;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.space): _advanceDialogueOrRoll,
        const SingleActivator(LogicalKeyboardKey.enter): _advanceDialogueOrRoll,
        const SingleActivator(LogicalKeyboardKey.keyM): () {
          setState(() => _cutsceneMuted = !_cutsceneMuted);
          _syncBackgroundAudioForCutscene();
          if (_cutsceneMuted) {
            unawaited(_dialogueDirector.stopAll());
          } else {
            _playAudioForCurrentBeat();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF07090E),
          body: Stack(
            fit: StackFit.expand,
            children: [
              // LAYER 1: Full-bleed Cutscene / Living Backdrop
              LivingMediaCard(
                slot: cutsceneSlot,
                borderRadius: BorderRadius.zero,
                loop: true,
                muted: _cutsceneMuted || cutsceneSlot.isSilentLoop,
                accentColor: _ep.isBossDuet
                    ? const Color(0xFFE11342)
                    : const Color(0xFFFFD700),
                fallbackIcon: _ep.isBossDuet
                    ? Icons.flash_on_rounded
                    : Icons.theaters_rounded,
                fallbackTitle: _ep.actTitle,
              ),

              // LAYER 2: Graphic-Novel Comic Speed-Lines Accent
              IgnorePointer(
                child: CustomPaint(
                  painter: _StoryComicLinesPainter(
                    accentColor: _ep.isBossDuet
                        ? const Color(0x33E11342)
                        : const Color(0x28FFD700),
                  ),
                ),
              ),

              // LAYER 3: SafeArea Responsive HUD + 2.5D Portrait + Typewriter Dialogue Box
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.max,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Top Bar
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    14,
                                    8,
                                  ),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        style: IconButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xAA07090E),
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () =>
                                            Navigator.of(context).pop(),
                                        icon: const Icon(
                                          Icons.arrow_back_rounded,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xBA07090E),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: const Color(0x66FFD700),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  'EP ${_ep.episodeNumber} · ${_ep.routeType.badgeLabel}',
                                                  style: const TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w900,
                                                    color: Color(0xFFFFD700),
                                                  ),
                                                ),
                                              ),
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  _ep.title,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        style: IconButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xAA07090E),
                                          foregroundColor:
                                              const Color(0xFFF5DEB3),
                                        ),
                                        onPressed: () {
                                          setState(
                                            () => _cutsceneMuted =
                                                !_cutsceneMuted,
                                          );
                                          _syncBackgroundAudioForCutscene();
                                          if (_cutsceneMuted) {
                                            unawaited(
                                              _dialogueDirector.stopAll(),
                                            );
                                          } else {
                                            _playAudioForCurrentBeat();
                                          }
                                        },
                                        icon: Icon(
                                          _cutsceneMuted
                                              ? Icons.volume_off_rounded
                                              : Icons.volume_up_rounded,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xCC520002),
                                          foregroundColor:
                                              const Color(0xFFFFD700),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                        ),
                                        onPressed: _rollingCamera
                                            ? null
                                            : _launchSoundstageTake,
                                        child: const Text(
                                          'SKIP TO CAMERA',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Boss Duet / Special Hazard Callout Badges
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (_ep.isBossDuet)
                                        _buildTagChip(
                                          '⚔️ 50/50 AI CO-STAR BOSS DUET vs ${_ep.bossCoStarName ?? "RIVAL"}',
                                          const Color(0xFFE11342),
                                        ),
                                      if (_ep.stoneFacedHazard)
                                        _buildTagChip(
                                          '🗿 STONE-FACED METHOD HAZARD',
                                          const Color(0xFF0CB6D4),
                                        ),
                                      if (_ep.mandatoryCurveball)
                                        _buildTagChip(
                                          '⚡ 15s CURVEBALL ARMED',
                                          const Color(0xFFFFD700),
                                        ),
                                      _buildTagChip(
                                        '🎯 PASS ≥ ${_ep.passThreshold.toInt()} · A-LIST ≥ ${_ep.aListThreshold.toInt()}',
                                        const Color(0xFFF5DEB3),
                                      ),
                                      _buildTagChip(
                                        '🤖 100% AI DIRECTOR JUDGING',
                                        const Color(0xFF10B981),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 20),

                            // Lower-Third Persona / Boondocks Dialogue Deck
                            GestureDetector(
                              onTap: _advanceDialogueOrRoll,
                              child: Container(
                                margin:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 18),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xEB07090E),
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: _ep.isBossDuet
                                        ? const Color(0xFFE11342)
                                        : const Color(0xFFFFD700),
                                    width: 2.2,
                                  ),
                                  boxShadow: const <BoxShadow>[
                                    BoxShadow(
                                      color: Color(0xAA000000),
                                      blurRadius: 24,
                                      offset: Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        LivingCharacterPortrait(
                                          characterId: beat.speakerId,
                                          size: 84,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: Text(
                                                        beat.speakerName,
                                                        style:
                                                            GoogleFonts.cinzel(
                                                          fontSize: 15,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: const Color(
                                                            0xFFFFD700,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0x33E11342,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        6,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      beat.moodTag,
                                                      style: const TextStyle(
                                                        fontFamily: 'monospace',
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color:
                                                            Color(0xFFFDA4AF),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              Text(
                                                beat.speakerRole,
                                                style: const TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF0CB6D4),
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                visibleLine,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  height: 1.42,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: List<Widget>.generate(
                                            _ep.dialogueBeats.length,
                                            (i) => Container(
                                              width: i == _beatIndex ? 16 : 7,
                                              height: 7,
                                              margin: const EdgeInsets.only(
                                                right: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: i <= _beatIndex
                                                    ? const Color(0xFFFFD700)
                                                    : const Color(0xFF334155),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${_beatIndex + 1}/${_ep.dialogueBeats.length}',
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ),
                                        const Spacer(),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: isLastBeat
                                                ? const Color(0xFFE11342)
                                                : const Color(0xFFFFD700),
                                            foregroundColor: isLastBeat
                                                ? Colors.white
                                                : const Color(0xFF05070B),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 11,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          onPressed: _rollingCamera
                                              ? null
                                              : _advanceDialogueOrRoll,
                                          icon: Icon(
                                            isLastBeat
                                                ? Icons.videocam_rounded
                                                : Icons.chevron_right_rounded,
                                            size: 18,
                                          ),
                                          label: Text(
                                            isLastBeat
                                                ? (_rollingCamera
                                                    ? 'ROLLING...'
                                                    : 'ROLL CAMERA · ACTION!')
                                                : 'NEXT LINE',
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTagChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xCC07090E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.85)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }
}

class _StoryComicLinesPainter extends CustomPainter {
  final Color accentColor;
  const _StoryComicLinesPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = accentColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final center = Offset(size.width * 0.5, size.height * 0.36);
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    for (int i = 0; i < 24; i++) {
      final angle = (i / 24.0) * math.pi * 2;
      final start = Offset(
        center.dx + math.cos(angle) * (size.shortestSide * 0.28),
        center.dy + math.sin(angle) * (size.shortestSide * 0.28),
      );
      final end = Offset(
        center.dx + math.cos(angle) * maxR,
        center.dy + math.sin(angle) * maxR,
      );
      canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StoryComicLinesPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}
