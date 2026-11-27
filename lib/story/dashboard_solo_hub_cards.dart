import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../auth/auth_service.dart';
import '../ui/lobby_models_and_realtime.dart';
import 'living_media_card.dart';
import 'quick_play_controller.dart';
import 'story_asset_registry.dart';
import 'story_catalog_35.dart';
import 'story_hub_screen.dart';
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
      ]),
      builder: (context, _) {
        final storyState = StoryStateManager.instance.state;
        final activeEp = StoryStateManager.instance.currentEpisode;
        final auth = AuthService.instance;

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
    required dynamic storyState,
    required int activeEpisodeNumber,
    required bool hasStarted,
  }) {
    final int discoveredCount = storyState.discoveredCount as int;
    final String prestigeRank = storyState.prestigeTier.rankCode as String;
    final String prestigeLabel = storyState.prestigeTier.label as String;

    return GestureDetector(
      onTap: _openStoryModeHub,
      child: Container(
        height: 204,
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
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '100% AI JUDGED',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF34D399),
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
  }) {
    final quotaText = isFounder
        ? '∞ FOUNDER · UNLIMITED'
        : (isVipOrFounder
            ? '∞ VIP · UNLIMITED'
            : 'FREE QUICK PLAYS LEFT TODAY: $freeRemaining / ${QuickPlayController.kDailyFreeQuickPlays}');

    return GestureDetector(
      onTap: _launchingQuickPlay ? null : _triggerInstantQuickPlay,
      child: Container(
        height: 204,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF0CB6D4), width: 2.0),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x440CB6D4),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: LivingMediaCard(
          slot: StoryAssetRegistry.quickPlayCard,
          borderRadius: BorderRadius.circular(18),
          accentColor: const Color(0xFF0CB6D4),
          fallbackIcon: Icons.bolt_rounded,
          fallbackTitle: '1-TAP INSTANT ROLL',
          overlayChild: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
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
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: isVipOrFounder
                            ? const Color(0xFFFFD700)
                            : const Color(0xFF0CB6D4),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                const Text(
                  'SOLO QUICK PLAY · ZERO MENUS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF7DD3FC),
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '1-TAP INSTANT ROLL',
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
                        color: const Color(0xFFE11342),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _launchingQuickPlay
                              ? 'ROLLING CAMERA...'
                              : '⚡ ROLL CAMERA NOW →',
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
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          'AUTO PARODY SCENE',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFF5DEB3),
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
}
