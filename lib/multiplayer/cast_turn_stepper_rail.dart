import 'package:flutter/material.dart';
import '../ui/boondocks_character_rig.dart';
import 'online_turn_sync_controller.dart';

/// Compact, high-contrast Cast Turn Stepper Rail pinned cleanly at the top of
/// BOTH the Backstage Dressing Room and the Soundstage HUD.
///
/// Displays every cast member in `turnOrder` with:
/// - Articulated Avatar portrait (`BoondocksAvatarPortrait`)
/// - `@handle` + platform badge (`AND` / `iOS` / `WEB`)
/// - Color-coded live step pill (`PRE-ROLL`, `ACTING LIVE · 18s`, `AI JUDGING...`, `ON DECK`, `DRESSING ROOM`)
/// - **Unmistakable Emerald + 24K Gold Checkmark Medallion (`✅ DONE`)** + score chip
///   the instant a player wraps their turn (`hasFinishedTurn == true`)
/// - Synchronized 2.5-second `"🎬 CUT! @HANDLE IS DONE"` toast banner
class CastTurnStepperRail extends StatelessWidget {
  final OnlineTurnSyncController controller;
  final bool compactHudMode;

  const CastTurnStepperRail({
    super.key,
    required this.controller,
    this.compactHudMode = false,
  });

  Color _stepColor(OnlineCastMember member, bool isActive) {
    if (member.hasFinishedTurn) return const Color(0xFF10B981);
    if (isActive) {
      switch (controller.activeStageStep) {
        case OnlineActorStep.curveballActive:
          return const Color(0xFFF59E0B);
        case OnlineActorStep.aiJudging:
        case OnlineActorStep.peerVoting:
          return const Color(0xFF0CB6D4);
        case OnlineActorStep.verdictReveal:
          return const Color(0xFFFFD700);
        default:
          return const Color(0xFFE11342);
      }
    }
    if (member.step == OnlineActorStep.onDeck) {
      return const Color(0xFF0CB6D4);
    }
    return const Color(0xFF94A3B8);
  }

  String _stepPillText(
    OnlineCastMember member,
    bool isActive,
    int playerNumber,
  ) {
    final String tag = 'P$playerNumber';
    if (member.hasFinishedTurn) {
      if (member.roundScore != null && member.roundScore! > 0) {
        return '$tag DONE · ${member.roundScore!.toStringAsFixed(1)}';
      }
      return '$tag DONE';
    }
    if (isActive) {
      final step = controller.activeStageStep;
      final secs = controller.stageTimerSecondsLeft;
      String activeLabel;
      switch (step) {
        case OnlineActorStep.stageCall5s:
          activeLabel = 'STARTING';
          break;
        case OnlineActorStep.preRoll:
          activeLabel = 'PRE-ROLL';
          break;
        case OnlineActorStep.performingLive:
          activeLabel = 'ACTING';
          break;
        case OnlineActorStep.curveballActive:
          activeLabel = 'CURVEBALL';
          break;
        case OnlineActorStep.aiJudging:
        case OnlineActorStep.peerVoting:
          activeLabel = 'JUDGING';
          break;
        case OnlineActorStep.verdictReveal:
          activeLabel = 'SCORECARD';
          break;
        default:
          activeLabel = step.shortLabel;
          break;
      }
      if ((step == OnlineActorStep.performingLive ||
              step == OnlineActorStep.preRoll ||
              step == OnlineActorStep.stageCall5s) &&
          secs > 0) {
        return '$tag · $activeLabel · ${secs}s';
      }
      return '$tag · $activeLabel';
    }
    if (member.step == OnlineActorStep.onDeck) {
      return '$tag · ON DECK';
    }
    return '$tag · ${member.step.shortLabel}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final cast = controller.castOrder;
        if (cast.isEmpty) return const SizedBox.shrink();
        final activeId = controller.activeActor?.profileId;
        final toast = controller.activeToastMessage;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: compactHudMode ? 6 : 10,
              ),
              decoration: BoxDecoration(
                color: const Color(0xEB07090E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.42),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.movie_filter_rounded,
                        size: 14,
                        color: Color(0xFFFFD700),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'ROUND ${controller.currentRound} CAST ORDER · '
                            '${controller.finishedCount}/${cast.length} DONE',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                              color: Color(0xFFF5DEB3),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFF10B981).withValues(alpha: 0.7),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'ROOM ${controller.roomCode}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF34D399),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: compactHudMode ? 6 : 8),
                  SizedBox(
                    height: compactHudMode ? 76 : 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: cast.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final member = cast[index];
                        final bool isActive = member.profileId == activeId &&
                            !member.hasFinishedTurn;
                        final bool isLocal =
                            member.profileId == controller.localProfileId;
                        final accent = _stepColor(member, isActive);
                        final archetype =
                            resolveAvatarArchetype(member.avatarId);

                        return Container(
                          width: compactHudMode ? 128 : 144,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: member.hasFinishedTurn
                                  ? const [
                                      Color(0xFF0A241C),
                                      Color(0xFF07130F),
                                    ]
                                  : isActive
                                      ? const [
                                          Color(0xFF2D0A15),
                                          Color(0xFF11070C),
                                        ]
                                      : const [
                                          Color(0xFF131926),
                                          Color(0xFF0B0E17),
                                        ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: member.hasFinishedTurn
                                  ? const Color(0xFFFFD700)
                                  : isActive
                                      ? accent
                                      : accent.withValues(alpha: 0.45),
                              width: member.hasFinishedTurn || isActive
                                  ? 1.8
                                  : 1.1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: BoondocksAvatarPortrait(
                                      archetype: archetype,
                                      size: compactHudMode ? 42 : 48,
                                      isSelected: isActive,
                                    ),
                                  ),
                                  // UNMISTAKABLE EMERALD + 24K GOLD CHECKMARK MEDALLION
                                  if (member.hasFinishedTurn)
                                    Positioned(
                                      right: -5,
                                      bottom: -5,
                                      child: Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xFFFFD700),
                                            width: 2.0,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF10B981)
                                                  .withValues(alpha: 0.7),
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.check_circle_rounded,
                                          size: 15,
                                          color: Colors.white,
                                        ),
                                      ),
                                    )
                                  else if (isActive)
                                    Positioned(
                                      right: -4,
                                      top: -4,
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE11342),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xFFFFD700),
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              '@${member.stageHandle}${isLocal ? ' (YOU)' : ''}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w900,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.1),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            member.platformTag,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFCBD5E1),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        if (!member.isConnected)
                                          const Icon(
                                            Icons.wifi_off_rounded,
                                            size: 11,
                                            color: Color(0xFFF59E0B),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: member.hasFinishedTurn
                                            ? const Color(0xFF10B981)
                                                .withValues(alpha: 0.25)
                                            : accent.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: member.hasFinishedTurn
                                              ? const Color(0xFFFFD700)
                                              : accent,
                                          width: 1.0,
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (member.hasFinishedTurn) ...[
                                              const Icon(
                                                Icons.check_circle_rounded,
                                                size: 11,
                                                color: Color(0xFF34D399),
                                              ),
                                              const SizedBox(width: 3),
                                            ],
                                            Text(
                                              _stepPillText(
                                                member,
                                                isActive,
                                                index + 1,
                                              ),
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 9,
                                                fontWeight: FontWeight.w900,
                                                color: member.hasFinishedTurn
                                                    ? const Color(0xFFFFD700)
                                                    : accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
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
            // Synchronized 2.5s "🎬 CUT! @HANDLE IS DONE" toast
            if (toast != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: IgnorePointer(
                  ignoring: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF065F46), Color(0xFF047857)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFFD700),
                        width: 1.6,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.45),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFFFFD700),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            toast,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
