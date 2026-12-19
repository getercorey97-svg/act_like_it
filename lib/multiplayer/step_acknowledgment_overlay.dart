import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../ui/soundstage_audio_controller.dart';
import 'universal_step_ack_engine.dart';

/// Root-mounted Midnight Premiere & 24K Gold slate overlay displaying every
/// Start Callout (Gold `#FFD700` + Clapperboard) and Ending Acknowledgment
/// (Emerald `#10B981` + Gold `#FFD700` + glowing Checkmark Medallion).
///
/// Strictly wrapped in `IgnorePointer(ignoring: true)` so it NEVER steals
/// touch targets during live takes, rehearsals, or judging interactions.
class StepAcknowledgmentSlateOverlay extends StatefulWidget {
  const StepAcknowledgmentSlateOverlay({super.key});

  @override
  State<StepAcknowledgmentSlateOverlay> createState() =>
      _StepAcknowledgmentSlateOverlayState();
}

class _StepAcknowledgmentSlateOverlayState
    extends State<StepAcknowledgmentSlateOverlay> {
  String? _lastPlayedAckId;

  @override
  void initState() {
    super.initState();
    UniversalStepAckBus.instance.addListener(_onBusChanged);
  }

  @override
  void dispose() {
    UniversalStepAckBus.instance.removeListener(_onBusChanged);
    super.dispose();
  }

  void _onBusChanged() {
    final MatchStepAckEvent? ack = UniversalStepAckBus.instance.currentAck;
    if (ack != null && ack.ackId != _lastPlayedAckId) {
      _lastPlayedAckId = ack.ackId;
      _triggerHapticAndSafeSfx(ack);
    }
    if (!mounted) return;
    setState(() {});
  }

  void _triggerHapticAndSafeSfx(MatchStepAckEvent ack) {
    if (ack.phase == MatchAckPhase.matchComplete ||
        ack.phase == MatchAckPhase.allPlayersDone) {
      HapticFeedback.heavyImpact();
    } else if (ack.isEndingAck) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    // Strict audio safety gate: NEVER fire SFX while live mic capture is active
    // or when the user disabled SFX / Master Audio in Settings.
    final SoundstageAudioController audio = SoundstageAudioController.instance;
    if (UniversalStepAckBus.instance.isActivelyRecordingLiveTake) {
      return;
    }
    if (!audio.masterEnabled || !audio.sfxEnabled) {
      return;
    }

    if (ack.phase == MatchAckPhase.matchComplete ||
        ack.phase == MatchAckPhase.allPlayersDone ||
        ack.phase == MatchAckPhase.actComplete) {
      unawaited(audio.playSfx(SoundstageSfx.verdictFanfare));
    } else if (ack.isEndingAck) {
      unawaited(audio.playSfx(SoundstageSfx.transitionBrassHit));
    } else {
      unawaited(audio.playSfx(SoundstageSfx.clapperSnap));
    }
  }

  @override
  Widget build(BuildContext context) {
    final MatchStepAckEvent? ack = UniversalStepAckBus.instance.currentAck;

    return IgnorePointer(
      ignoring: true,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, kToolbarHeight + 8, 12, 0),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (Widget child, Animation<double> animation) {
                final Animation<Offset> slide = Tween<Offset>(
                  begin: const Offset(0, -0.35),
                  end: Offset.zero,
                ).animate(animation);
                return SlideTransition(
                  position: slide,
                  child: FadeTransition(
                    opacity: animation,
                    child: child,
                  ),
                );
              },
              child: ack == null
                  ? const SizedBox.shrink(key: ValueKey<String>('ack_empty'))
                  : _StepAckSlateCard(
                      key: ValueKey<String>(ack.ackId),
                      event: ack,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepAckSlateCard extends StatelessWidget {
  final MatchStepAckEvent event;

  const _StepAckSlateCard({
    super.key,
    required this.event,
  });

  @override
  Widget build(BuildContext context) {
    final bool isEnding = event.isEndingAck;
    final bool isFinale = event.phase == MatchAckPhase.matchComplete ||
        event.phase == MatchAckPhase.allPlayersDone ||
        event.phase == MatchAckPhase.actComplete;

    final Color primaryAccent = isEnding
        ? const Color(0xFF10B981)
        : const Color(0xFFFFD700);
    final Color secondaryAccent = isFinale
        ? const Color(0xFFFFD700)
        : (isEnding ? const Color(0xFFFFD700) : const Color(0xFF0CB6D4));

    final IconData medallionIcon = isFinale
        ? Icons.emoji_events_rounded
        : (isEnding
            ? Icons.check_circle_rounded
            : Icons.movie_creation_rounded);

    final String modeBadge = UniversalStepAckBus.modeShortBadge(event.mode);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isEnding
                  ? const <Color>[
                      Color(0xF5071813),
                      Color(0xF5090D16),
                      Color(0xF51A1306),
                    ]
                  : const <Color>[
                      Color(0xF51E080E),
                      Color(0xF5090D16),
                      Color(0xF51A1405),
                    ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: primaryAccent,
              width: 1.8,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: primaryAccent.withValues(alpha: 0.34),
                blurRadius: 18,
                spreadRadius: 1,
                offset: const Offset(0, 6),
              ),
              const BoxShadow(
                color: Color(0xB3000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primaryAccent.withValues(alpha: 0.18),
                        border: Border.all(
                          color: secondaryAccent,
                          width: 1.4,
                        ),
                      ),
                      child: Icon(
                        medallionIcon,
                        color: primaryAccent,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '$modeBadge · P${event.playerNumber}',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.9,
                                      color: secondaryAccent,
                                    ),
                                  ),
                                ),
                              ),
                              if (event.score != null) ...<Widget>[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0xFFFFD700),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Text(
                                    '${event.score!.toStringAsFixed(1)}/100',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFFFD700),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          SizedBox(
                            width: double.infinity,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                event.headline,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          if (event.subtitle.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              event.subtitle,
                              maxLines: 2,
                              softWrap: true,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                height: 1.25,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFCBD5E1),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TweenAnimationBuilder<double>(
                key: ValueKey<String>('bar_${event.ackId}'),
                tween: Tween<double>(begin: 1.0, end: 0.0),
                duration: Duration(milliseconds: event.durationMs),
                builder: (BuildContext context, double progress, Widget? _) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress.clamp(0.0, 1.0).toDouble(),
                      child: Container(
                        height: 3.0,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: <Color>[
                              primaryAccent,
                              secondaryAccent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact, zero-overlap live turn observer bar mounted in Backstage Dressing
/// Room, Soundstage header/audience viewport, Holding Room, and Couch Pass & Play.
///
/// Explicitly tells every player:
/// 1. Who is on stage right now (`🔴 PLAYER 2 (@HANDLE) ACTING · 18s`)
/// 2. Overall cast progress (`DONE: 1/4` + optional Act/Round chip)
/// 3. Self-confirmation pill (`YOUR TURN: ✅ PLAYER 1 DONE`) once the viewer wraps.
class LivePlayerStatusStrip extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final bool compact;

  const LivePlayerStatusStrip({
    super.key,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: UniversalStepAckBus.instance,
      builder: (BuildContext context, Widget? _) {
        final LiveTurnObserverState state =
            UniversalStepAckBus.instance.observerState;
        if (!state.isActive) {
          return const SizedBox.shrink();
        }

        final String actionUpper = state.activeActionLabel.trim().toUpperCase();
        final bool isDoneState = actionUpper.contains('DONE') ||
            actionUpper.contains('WRAP') ||
            actionUpper.contains('COMPLETE');
        final bool isJudgingState = actionUpper.contains('JUDG');
        final bool isPreRollState =
            actionUpper.contains('PRE-ROLL') || actionUpper.contains('PREP');
        final bool isRadioState = actionUpper.contains('ON AIR');

        final Color statusColor = isDoneState
            ? const Color(0xFF10B981)
            : (isJudgingState
                ? const Color(0xFFFFD700)
                : (isPreRollState
                    ? const Color(0xFF0CB6D4)
                    : const Color(0xFFE11342)));

        final String leadingGlyph = isDoneState
            ? '✅'
            : (isJudgingState
                ? '⚖️'
                : (isPreRollState
                    ? '⏳'
                    : (isRadioState ? '🎙️' : '🔴')));

        final String timerSuffix = state.secondsRemaining != null &&
                state.secondsRemaining! >= 0 &&
                !isDoneState
            ? ' · ${state.secondsRemaining}s'
            : '';

        final String actorSummary =
            '$leadingGlyph PLAYER ${state.activePlayerNumber} (${state.activePlayerHandle}) $actionUpper$timerSuffix';

        final int totalSafe = state.totalPlayersCount < 1
            ? 1
            : state.totalPlayersCount;
        final int doneClamped =
            state.completedPlayersCount.clamp(0, totalSafe).toInt();

        return Container(
          margin: margin,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: const Color(0xEB0B0F1A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: statusColor.withValues(alpha: 0.72),
              width: 1.25,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: statusColor.withValues(alpha: 0.16),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        actorSummary,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: compact ? 10.5 : 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.65),
                      ),
                    ),
                    child: Text(
                      state.actOrRoundLabel != null &&
                              state.actOrRoundLabel!.trim().isNotEmpty
                          ? '${state.actOrRoundLabel!.trim()} · DONE: $doneClamped/$totalSafe'
                          : 'DONE: $doneClamped/$totalSafe',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),
                ],
              ),
              if (state.localViewerHasFinished &&
                  state.localViewerPlayerNumber != null) ...<Widget>[
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF10B981),
                      width: 1.1,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'YOUR TURN: ✅ PLAYER ${state.localViewerPlayerNumber} DONE',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: Color(0xFF6EE7B7),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Live split-screen Duet beacon rendered over `_buildDuetSplitScreenSurface()`
/// in `LiveKitSoundstageScreen` so both actors (and Boss Duet solo players)
/// always know whether Lead A or Lead B / AI Co-Star holds the floor right now.
class DuetTurnBeacon extends StatelessWidget {
  final bool isLeadBActive;
  final String leadALabel;
  final String leadBLabel;
  final bool isRolling;

  const DuetTurnBeacon({
    super.key,
    required this.isLeadBActive,
    required this.leadALabel,
    required this.leadBLabel,
    required this.isRolling,
  });

  @override
  Widget build(BuildContext context) {
    final Color activeColor =
        isLeadBActive ? const Color(0xFF0CB6D4) : const Color(0xFFFFD700);
    final String label = isRolling
        ? (isLeadBActive
            ? '🔴 $leadBLabel ACTING'
            : '🔴 $leadALabel ACTING')
        : '🎬 DUET STANDBY · $leadALabel & $leadBLabel';

    return IgnorePointer(
      ignoring: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xE807090E),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: activeColor, width: 1.4),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: activeColor.withValues(alpha: 0.35),
              blurRadius: 12,
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                isRolling
                    ? Icons.graphic_eq_rounded
                    : Icons.theater_comedy_rounded,
                size: 13,
                color: activeColor,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: activeColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
