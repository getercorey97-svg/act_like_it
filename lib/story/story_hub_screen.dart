import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../ui/lobby_models_and_realtime.dart';
import '../ui/crisp_cinema_backdrop.dart';
import '../ui/soundstage_audio_controller.dart';
import 'living_media_card.dart';
import 'story_asset_registry.dart';
import 'story_catalog_35.dart';
import 'story_cutscene_screen.dart';
import 'story_economy_guard.dart';
import 'story_finale_reward_screen.dart';
import 'story_models.dart';
import 'story_state_manager.dart';

/// Visual 5-Act Hollywood Career Map for "HOLLYWOOD RISE — SEASON 1" (35 Branching Episodes).
class StoryHubScreen extends StatefulWidget {
  const StoryHubScreen({super.key});

  @override
  State<StoryHubScreen> createState() => _StoryHubScreenState();
}

class _StoryHubScreenState extends State<StoryHubScreen> {
  int _selectedAct = 1;

  @override
  void initState() {
    super.initState();
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.starDressingRoom,
      ),
    );
    StoryStateManager.instance.ensureLoaded().then((state) {
      if (mounted) {
        setState(() => _selectedAct = state.currentAct.clamp(1, 5).toInt());
      }
    });
  }

  @override
  void dispose() {
    unawaited(
      SoundstageAudioController.instance.enterZone(
        SoundstageZone.redCarpetDashboard,
      ),
    );
    super.dispose();
  }

  String _formatBoxOffice(int dollars) {
    if (dollars >= 1000000) {
      return '\$${(dollars / 1000000).toStringAsFixed(1)}M';
    }
    if (dollars >= 1000) {
      return '\$${(dollars / 1000).toStringAsFixed(0)}K';
    }
    return '\$$dollars';
  }

  Future<void> _enterEpisode(StoryEpisode episode) async {
    HapticFeedback.heavyImpact();
    final grant = await StoryEconomyGuard.requestStoryEpisodeAccess(
      context: context,
      episode: episode,
    );
    if (!grant.allowed || !mounted) return;
    await Navigator.of(context).push(
      StageSharedTransitionRoute(
        page: StoryCutsceneScreen(
          episode: episode,
          skipEconomyCheckOnEntry: true,
        ),
      ),
    );
    if (mounted) {
      unawaited(
        SoundstageAudioController.instance.enterZone(
          SoundstageZone.starDressingRoom,
        ),
      );
      await StoryStateManager.instance.ensureLoaded(forceReload: true);
      setState(() {
        _selectedAct = StoryStateManager.instance.state.currentAct.clamp(1, 5).toInt();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07090E),
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFFFFD700)),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'HOLLYWOOD RISE · SEASON 1',
            style: GoogleFonts.cinzel(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
              color: const Color(0xFFFFD700),
            ),
          ),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: CrispCinemaBackdrop(
              palette: CrispCinemaPalette.premiereGold,
              intensity: 0.85,
            ),
          ),
          SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            StoryStateManager.instance,
            AuthService.instance,
          ]),
          builder: (context, _) {
            final mgr = StoryStateManager.instance;
            final state = mgr.state;
            final auth = AuthService.instance;
            final activeEpisode = mgr.currentEpisode;
            final actEpisodes = StoryCatalog.episodesForAct(_selectedAct);
            final actSlot = StoryAssetRegistry.backdropForAct(_selectedAct);
            final progressFraction =
                (state.discoveredCount / StoryCatalog.totalEpisodesCount)
                    .clamp(0.0, 1.0)
                    .toDouble();

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // HERO ACT BACKDROP CARD
                  SizedBox(
                    height: 215,
                    child: LivingMediaCard(
                      slot: actSlot,
                      accentColor: const Color(0xFFFFD700),
                      fallbackIcon: Icons.movie_creation_rounded,
                      fallbackTitle: StoryCatalog.titleForAct(_selectedAct),
                      overlayChild: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xCC07090E),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFFFD700),
                                    ),
                                  ),
                                  child: Text(
                                    '${state.prestigeTier.rankCode} · ${state.prestigeTier.label}',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFFFD700),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xCC07090E),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFF0CB6D4),
                                    ),
                                  ),
                                  child: Text(
                                    '${state.discoveredCount} / 35 EPISODES',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF0CB6D4),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              StoryCatalog.titleForAct(_selectedAct),
                              style: GoogleFonts.cinzel(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              StoryCatalog.subtitleForAct(_selectedAct),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFE2E8F0),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 35-EPISODE DISCOVERY PROGRESS BAR & CAREER STATS
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF101522),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '${state.discoveredCount} / 35 BRANCHING EPISODES DISCOVERED',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF5DEB3),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${state.unlockedEndings.length}/4 ENDINGS',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progressFraction,
                            minHeight: 7,
                            backgroundColor: const Color(0xFF1E293B),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFFFFD700),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (ctx, box) {
                            final stats = <Widget>[
                              _buildStatPill(
                                'INDIE CRED',
                                '${state.indieCred}',
                                const Color(0xFF0CB6D4),
                              ),
                              _buildStatPill(
                                'TABLOID HEAT',
                                '${state.tabloidHeat}',
                                const Color(0xFFE11342),
                              ),
                              _buildStatPill(
                                'RIVAL HEAT',
                                '${state.rivalHeat}',
                                const Color(0xFFF59E0B),
                              ),
                              _buildStatPill(
                                'BOX OFFICE',
                                _formatBoxOffice(state.careerBoxOfficeDollars),
                                const Color(0xFFFFD700),
                              ),
                            ];
                            if (box.maxWidth < 430) {
                              return Column(
                                children: [
                                  Row(
                                    children: [
                                      stats[0],
                                      const SizedBox(width: 8),
                                      stats[1],
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      stats[2],
                                      const SizedBox(width: 8),
                                      stats[3],
                                    ],
                                  ),
                                ],
                              );
                            }
                            return Row(
                              children: [
                                stats[0],
                                const SizedBox(width: 8),
                                stats[1],
                                const SizedBox(width: 8),
                                stats[2],
                                const SizedBox(width: 8),
                                stats[3],
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        Builder(
                          builder: (context) {
                            final projected = mgr.projectedEnding;
                            final ngTag = state.newGamePlusActive
                                ? " · DIRECTOR'S CUT NG+"
                                : '';
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0A0E17),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0x44FFD700),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.alt_route_rounded,
                                        size: 14,
                                        color: Color(0xFFFFD700),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            'ON PACE FOR ENDING: ${projected.title}$ngTag',
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFFFFD700),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: StoryEndingId.values.map((end) {
                                      final unlocked = state.unlockedEndings
                                          .contains(end.id);
                                      final onPace = end == projected;
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: unlocked
                                              ? const Color(0x2610B981)
                                              : (onPace
                                                  ? const Color(0x22FFD700)
                                                  : const Color(0xFF111827)),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: unlocked
                                                ? const Color(0xFF10B981)
                                                : (onPace
                                                    ? const Color(0xFFFFD700)
                                                    : const Color(0xFF334155)),
                                          ),
                                        ),
                                        child: Text(
                                          unlocked
                                              ? '✓ ${end.title}'
                                              : (onPace
                                                  ? '▶ ${end.title}'
                                                  : '🔒 ${end.title}'),
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.w900,
                                            color: unlocked
                                                ? const Color(0xFF34D399)
                                                : (onPace
                                                    ? const Color(0xFFFFD700)
                                                    : const Color(0xFF64748B)),
                                          ),
                                        ),
                                      );
                                    }).toList(growable: false),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // FREE DAILY CALL SHEET / ECONOMY STATUS BANNER
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131926),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: auth.isVipUnlimitedActive ||
                                mgr.hasFreeDailyStoryCallSheetToday
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          auth.isVipUnlimitedActive
                              ? Icons.workspace_premium_rounded
                              : Icons.confirmation_num_rounded,
                          color: auth.isVipUnlimitedActive ||
                                  mgr.hasFreeDailyStoryCallSheetToday
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B),
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              auth.isGodModeActive
                                  ? '👑 FOUNDER ADMIN · ALL 5 ACTS & 35 EPISODES UNLOCKED'
                                  : auth.isVipUnlimitedActive
                                      ? '⭐ VIP PASS ACTIVE · UNLIMITED STORY BINGE'
                                      : mgr.hasFreeDailyStoryCallSheetToday
                                          ? '🎟️ ACT I 100% FREE · 1 FREE DAILY CALL SHEET READY FOR ACTS II–V'
                                          : '⏳ NEXT FREE CALL SHEET IN ${mgr.formattedDailyCallSheetCountdown} (OR 1 AI TOKEN TO BINGE)',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // PRIMARY CTA: ENTER SOUNDSTAGE
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE11342),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => _enterEpisode(activeEpisode),
                    icon: const Icon(Icons.videocam_rounded, size: 22),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'ENTER SOUNDSTAGE · EP ${activeEpisode.episodeNumber}: ${activeEpisode.title.toUpperCase()}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),

                  if (state.season1Completed || state.newGamePlusUnlocked) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFFFD700),
                              side: const BorderSide(color: Color(0xFFFFD700)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () async {
                              await Navigator.of(context).push(
                                StageSharedTransitionRoute(
                                  page: StoryFinaleRewardScreen(
                                    earnedEnding: StoryEndingId.fromId(
                                          state.unlockedEndings.isNotEmpty
                                              ? state.unlockedEndings.first
                                              : null,
                                        ) ??
                                        StoryEndingId.oscarTitan,
                                    finaleScore:
                                        state.averageStoryScore
                                            .clamp(75.0, 99.0)
                                            .toDouble(),
                                  ),
                                ),
                              );
                              if (mounted) {
                                unawaited(
                                  SoundstageAudioController.instance.enterZone(
                                    SoundstageZone.starDressingRoom,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.emoji_events_rounded,
                              size: 16,
                            ),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'SEASON 1 REWARDS',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0CB6D4),
                              side: const BorderSide(color: Color(0xFF0CB6D4)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () async {
                              final ep1 =
                                  await mgr.startNewGamePlusDirectorsCut();
                              if (mounted) _enterEpisode(ep1);
                            },
                            icon: const Icon(Icons.replay_rounded, size: 16),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'NEW GAME+: DIRECTOR\'S CUT',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 18),

                  // 5-ACT SELECTOR TABS
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List<Widget>.generate(5, (idx) {
                        final actNum = idx + 1;
                        final selected = _selectedAct == actNum;
                        final epsInAct = StoryCatalog.episodesForAct(actNum);
                        final doneInAct = epsInAct
                            .where(
                              (e) => state.completedEpisodeIds.contains(e.id),
                            )
                            .length;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              actNum == 1
                                  ? 'ACT I · FREE ($doneInAct/${epsInAct.length})'
                                  : 'ACT ${_romanAct(actNum)} ($doneInAct/${epsInAct.length})',
                            ),
                            selected: selected,
                            selectedColor: const Color(0xFFFFD700),
                            backgroundColor: const Color(0xFF121826),
                            labelStyle: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: selected
                                  ? const Color(0xFF05070B)
                                  : const Color(0xFFF5DEB3),
                            ),
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedAct = actNum);
                            },
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ACT EPISODE TIMELINE (REPLAY DISCOVERED BRANCHES)
                  for (final ep in actEpisodes) ...[
                    Builder(
                      builder: (context) {
                        final isDiscovered =
                            state.discoveredEpisodeIds.contains(ep.id) ||
                                auth.isGodModeActive ||
                                ep.episodeNumber == 1;
                        final isCompleted =
                            state.completedEpisodeIds.contains(ep.id);
                        final bestScore = state.bestEpisodeScores[ep.id];
                        final isCurrent = state.currentEpisodeId == ep.id;
                        final detourEp = ep.failingForwardEpisodeId != null
                            ? StoryCatalog.byId(ep.failingForwardEpisodeId!)
                            : null;
                        final fork = ep.postShootChoiceFork;

                        return GestureDetector(
                          onTap: isDiscovered ? () => _enterEpisode(ep) : null,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? const Color(0xFF1A1410)
                                  : const Color(0xFF0E131F),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isCurrent
                                    ? const Color(0xFFFFD700)
                                    : (isCompleted
                                        ? const Color(0x5510B981)
                                        : const Color(0xFF1E293B)),
                                width: isCurrent ? 1.8 : 1.1,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Opacity(
                                  opacity: isDiscovered ? 1.0 : 0.4,
                                  child: LivingCharacterPortrait(
                                    characterId: ep.leadCharacterId,
                                    size: 56,
                                    animateBreathing: isCurrent,
                                  ),
                                ),
                                const SizedBox(width: 12),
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
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                'EP ${ep.episodeNumber} · ${ep.routeType.badgeLabel}',
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: ep.isBossDuet
                                                      ? const Color(0xFFE11342)
                                                      : (ep.isFailingForward
                                                          ? const Color(
                                                              0xFF0CB6D4,
                                                            )
                                                          : const Color(
                                                              0xFFFFD700,
                                                            )),
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (bestScore != null) ...[
                                            const SizedBox(width: 6),
                                            Text(
                                              '${bestScore.toStringAsFixed(0)}/100',
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFF34D399),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        isDiscovered
                                            ? ep.title
                                            : 'HIDDEN BRANCH · DISCOVER VIA CHOICES',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isDiscovered
                                              ? Colors.white
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isDiscovered
                                            ? ep.subtitle
                                            : 'Play earlier scenes, Career Forks, or Failing-Forward detours to unlock.',
                                        maxLines: 2,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                      if (isDiscovered) ...[
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 5,
                                          runSpacing: 4,
                                          children: [
                                            if (ep.isBossDuet)
                                              _buildMiniTag(
                                                '⚔️ VS ${ep.bossCoStarName ?? "BOSS"}',
                                                const Color(0xFFE11342),
                                              ),
                                            if (ep.stoneFacedHazard)
                                              _buildMiniTag(
                                                '🗿 STONE-FACED',
                                                const Color(0xFF0CB6D4),
                                              ),
                                            if (fork != null)
                                              _buildMiniTag(
                                                '⑂ FORK → EP ${StoryCatalog.byId(fork.leftOption.targetEpisodeId).episodeNumber} / ${StoryCatalog.byId(fork.rightOption.targetEpisodeId).episodeNumber}',
                                                const Color(0xFFFFD700),
                                              ),
                                            if (detourEp != null)
                                              _buildMiniTag(
                                                '↳ <65 DETOUR: EP ${detourEp.episodeNumber}',
                                                const Color(0xFF38BDF8),
                                              ),
                                            _buildMiniTag(
                                              (ep.isActOneFree ||
                                                      ep.isFailingForward ||
                                                      ep.isEnding)
                                                  ? '100% FREE'
                                                  : 'DAILY / 1 TOKEN',
                                              const Color(0xFF10B981),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  isDiscovered
                                      ? (isCompleted
                                          ? Icons.replay_rounded
                                          : Icons.play_arrow_rounded)
                                      : Icons.lock_rounded,
                                  color: isDiscovered
                                      ? const Color(0xFFFFD700)
                                      : const Color(0xFF475569),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
        ],
      ),
    );
  }

  Widget _buildMiniTag(String text, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
          color: accent,
        ),
      ),
    );
  }

  Widget _buildStatPill(String label, String value, Color accent) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0E17),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _romanAct(int act) {
    switch (act) {
      case 1:
        return 'I';
      case 2:
        return 'II';
      case 3:
        return 'III';
      case 4:
        return 'IV';
      case 5:
      default:
        return 'V';
    }
  }
}
