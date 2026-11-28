import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../ui/lobby_models_and_realtime.dart';
import 'living_media_card.dart';
import 'quick_play_catalog_15.dart';
import 'quick_play_controller.dart';
import 'story_asset_registry.dart';
import 'story_catalog_35.dart';
import 'story_hub_screen.dart';
import 'story_models.dart';
import 'story_state_manager.dart';

/// Two Headline Solo Cards placed at the top of the Red Carpet Dashboard above
/// the Multiplayer Doors:
/// 1. STORY MODE: "HOLLYWOOD RISE · SEASON 1" (`01_story_door.mp4`/`.webp`)
/// 2. QUICK PLAY: "1-TAP INSTANT ROLL" (`02_quick_play_card.mp4`/`.webp`)
///
/// Responsive layout:
/// - Desktop / Wide (`>= 1100px`) and Tablet (`>= 720px`): 2-column widescreen grid.
/// - Mobile (`< 720px`): clean stacked vertical cards with zero text truncation.
class DashboardSoloHubCards extends StatefulWidget {
  final Future<void> Function()? onBeforeNavigate;
  final VoidCallback? onAfterReturn;

  const DashboardSoloHubCards({
    super.key,
    this.onBeforeNavigate,
    this.onAfterReturn,
  });

  @override
  State<DashboardSoloHubCards> createState() => _DashboardSoloHubCardsState();
}

class _DashboardSoloHubCardsState extends State<DashboardSoloHubCards> {
  int _freeQuickPlaysLeft = QuickPlayController.kDailyFreeQuickPlays;
  bool _launchingQuickPlay = false;

  @override
  void initState() {
    super.initState();
    _refreshSoloHubState();
  }

  Future<void> _refreshSoloHubState() async {
    await StoryStateManager.instance.ensureLoaded();
    await QuickPlayController.ensureStateLoaded(forceReload: true);
    final remaining =
        await QuickPlayController.getFreeQuickPlaysRemainingToday();
    if (mounted) {
      setState(() => _freeQuickPlaysLeft = remaining);
    }
  }

  Future<void> _openStoryModeHub() async {
    HapticFeedback.heavyImpact();
    if (widget.onBeforeNavigate != null) {
      await widget.onBeforeNavigate!();
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      StageSharedTransitionRoute(page: const StoryHubScreen()),
    );
    await _refreshSoloHubState();
    widget.onAfterReturn?.call();
  }

  Future<void> _triggerInstantQuickPlay() async {
    if (_launchingQuickPlay) return;
    setState(() => _launchingQuickPlay = true);
    try {
      if (widget.onBeforeNavigate != null) {
        await widget.onBeforeNavigate!();
      }
      if (!mounted) return;
      await QuickPlayController.launchInstantQuickPlay(context: context);
      await _refreshSoloHubState();
      widget.onAfterReturn?.call();
    } finally {
      if (mounted) setState(() => _launchingQuickPlay = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        StoryStateManager.instance,
        AuthService.instance,
        QuickPlayController.selectedFilter,
        QuickPlayController.masteryStats,
      ]),
      builder: (context, _) {
        final storyState = StoryStateManager.instance.state;
        final activeEp = StoryStateManager.instance.currentEpisode;
        final auth = AuthService.instance;
        final activeQpFilter = QuickPlayController.selectedFilter.value;
        final qpMastery = QuickPlayController.masteryStats.value;

        final storyCard = _buildStoryModeHeadlineCard(
          storyState: storyState,
          activeEpisodeNumber: activeEp.episodeNumber,
          hasStarted: storyState.completedEpisodeIds.isNotEmpty ||
              storyState.discoveredCount > 1,
        );

        final quickPlayCard = _buildQuickPlayHeadlineCard(
          isVipOrFounder: auth.isVipUnlimitedActive,
          isFounder: auth.isGodModeActive,
          freeRemaining: _freeQuickPlaysLeft,
          activeFilter: activeQpFilter,
          masteryStats: qpMastery,
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 700 ||
                MediaQuery.sizeOf(context).width >= 1100;
            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: storyCard),
                  const SizedBox(width: 14),
                  Expanded(child: quickPlayCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                storyCard,
                const SizedBox(height: 12),
                quickPlayCard,
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildStoryModeHeadlineCard({
    required StoryProgressState storyState,
    required int activeEpisodeNumber,
    required bool hasStarted,
  }) {
    final int discoveredCount = storyState.discoveredCount;
    final String prestigeRank = storyState.prestigeTier.rankCode;
    final String prestigeLabel = storyState.prestigeTier.label;

    final int unlockedEndings = storyState.unlockedEndings.length;
    final bool newGamePlus = storyState.newGamePlusActive;
    return GestureDetector(
      onTap: _openStoryModeHub,
      child: Container(
        height: 234,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFFD700), width: 2.0),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x44FFD700),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: LivingMediaCard(
          slot: StoryAssetRegistry.storyDoorCard,
          borderRadius: BorderRadius.circular(18),
          accentColor: const Color(0xFFFFD700),
          fallbackIcon: Icons.auto_stories_rounded,
          fallbackTitle: 'HOLLYWOOD RISE · SEASON 1',
          overlayChild: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD807090E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFFD700)),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '🏆 $prestigeRank · $prestigeLabel',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFD700),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xD807090E),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF0CB6D4)),
                      ),
                      child: Text(
                        '$discoveredCount / ${StoryCatalog.totalEpisodesCount} EPISODES',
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
                const Spacer(),
                const Text(
                  'SINGLE-PLAYER STORY MODE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF5DEB3),
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'HOLLYWOOD RISE · SEASON 1',
                    style: GoogleFonts.cinzel(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD700),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          hasStarted
                              ? 'CONTINUE EPISODE $activeEpisodeNumber →'
                              : 'ACT I FREE · START EPISODE 1 →',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF05070B),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          newGamePlus
                              ? 'NG+ DIRECTOR\'S CUT · $unlockedEndings/4 ENDINGS'
                              : (unlockedEndings > 0
                                  ? '$unlockedEndings/4 ENDINGS UNLOCKED'
                                  : '100% AI JUDGED'),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: newGamePlus
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF34D399),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickPlayHeadlineCard({
    required bool isVipOrFounder,
    required bool isFounder,
    required int freeRemaining,
    required QuickPlayFilter activeFilter,
    required QuickPlayMasteryStats masteryStats,
  }) {
    final quotaText = isFounder
        ? '∞ FOUNDER · UNLIMITED'
        : (isVipOrFounder
            ? '∞ VIP · UNLIMITED'
            : 'FREE LEFT TODAY: $freeRemaining / ${QuickPlayController.kDailyFreeQuickPlays}');

    return GestureDetector(
      onTap: _launchingQuickPlay ? null : _triggerInstantQuickPlay,
      child: Container(
        height: 234,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: activeFilter.accentColor, width: 2.0),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: activeFilter.accentColor.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: LivingMediaCard(
          slot: StoryAssetRegistry.quickPlayCard,
          borderRadius: BorderRadius.circular(18),
          accentColor: activeFilter.accentColor,
          fallbackIcon: Icons.bolt_rounded,
          fallbackTitle: '1-TAP INSTANT ROLL',
          overlayChild: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD807090E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isVipOrFounder
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF0CB6D4),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            quotaText,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.0,
                              fontWeight: FontWeight.w900,
                              color: isVipOrFounder
                                  ? const Color(0xFFFFD700)
                                  : const Color(0xFF0CB6D4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD807090E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0x88F5DEB3)),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            masteryStats.compactBreakdown,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                const Text(
                  'SOLO QUICK PLAY · 15 TIERED PARODIES',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF7DD3FC),
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '1-TAP INSTANT ROLL',
                    style: GoogleFonts.cinzel(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                // 4-Pill Difficulty Selector Strip (zero overlap / zero truncation)
                Row(
                  children: [
                    for (int i = 0; i < QuickPlayFilter.values.length; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: _buildDifficultyPill(
                          filter: QuickPlayFilter.values[i],
                          isSelected:
                              QuickPlayFilter.values[i] == activeFilter,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE11342),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _launchingQuickPlay
                              ? 'ROLLING CAMERA...'
                              : '⚡ 1-TAP ROLL →',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          activeFilter == QuickPlayFilter.shuffle
                              ? 'ROTATES EASY→MED→HARD'
                              : '${activeFilter.targetDifficulty!.label} · ${(activeFilter.targetDifficulty!.xpMultiplier).toStringAsFixed(2)}x XP',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.0,
                            fontWeight: FontWeight.w900,
                            color: activeFilter.accentColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDifficultyPill({
    required QuickPlayFilter filter,
    required bool isSelected,
  }) {
    final accent = filter.accentColor;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => QuickPlayController.setSelectedFilter(filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: 0.28)
              : const Color(0xCC07090E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? accent : const Color(0x55FFFFFF),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            filter.pillLabel,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 8.8,
              fontWeight: FontWeight.w900,
              color: isSelected ? Colors.white : const Color(0xFFCBD5E1),
            ),
          ),
        ),
      ),
    );
  }
}
