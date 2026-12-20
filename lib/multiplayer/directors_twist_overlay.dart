import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Immutable graphic-novel tarot / slate card for Couch & Multiplayer Director's Twists.
class DirectorsTwistCard {
  final String id;
  final String title;
  final String tarotNumber;
  final String actorInstruction;
  final String aiJudgeDirective;
  final Color accentColor;
  final IconData icon;

  const DirectorsTwistCard({
    required this.id,
    required this.title,
    required this.tarotNumber,
    required this.actorInstruction,
    required this.aiJudgeDirective,
    required this.accentColor,
    required this.icon,
  });
}

/// The 6 Official Graphic-Novel Tarot / Slate Director's Twist Cards.
const List<DirectorsTwistCard> kDirectorsTwistCards = <DirectorsTwistCard>[
  DirectorsTwistCard(
    id: 'whisper_only',
    title: 'Whisper Only',
    tarotNumber: 'I · HUSH',
    actorInstruction: 'Deliver EVERY word in an intense, razor-sharp stage whisper!',
    aiJudgeDirective:
        'DIRECTOR\'S TWIST ACTIVE ("Whisper Only"): Verify the actor restrained vocal loudness into an intense quiet/whisper dynamic range without losing enunciation or emotional bite.',
    accentColor: Color(0xFF0CB6D4),
    icon: Icons.volume_down_rounded,
  ),
  DirectorsTwistCard(
    id: 'soap_opera',
    title: 'Soap Opera Over-Acting',
    tarotNumber: 'II · MELODRAMA',
    actorInstruction: 'Maximum daytime drama—gasps, trembling brows, tragic glances!',
    aiJudgeDirective:
        'DIRECTOR\'S TWIST ACTIVE ("Soap Opera Over-Acting"): Reward huge exaggerated facial micro-expressions, dramatic gasps, wide dynamic vocal peaks, and shameless melodrama.',
    accentColor: Color(0xFFE11342),
    icon: Icons.theater_comedy_rounded,
  ),
  DirectorsTwistCard(
    id: 'zero_blinking',
    title: 'Zero Blinking',
    tarotNumber: 'III · LASER',
    actorInstruction: 'Lock onto the lens with ZERO blinking until CUT!',
    aiJudgeDirective:
        'DIRECTOR\'S TWIST ACTIVE ("Zero Blinking"): Cross-reference blink rate & eye-line lock in Channel 1 telemetry; heavily reward unbroken hypnotic gaze and penalize frequent blinking.',
    accentColor: Color(0xFFFFD700),
    icon: Icons.visibility_rounded,
  ),
  DirectorsTwistCard(
    id: 'movie_trailer',
    title: 'Movie Trailer Voice',
    tarotNumber: 'IV · EPIC',
    actorInstruction: 'Booming "IN A WORLD..." gravelly blockbuster narrator cadence!',
    aiJudgeDirective:
        'DIRECTOR\'S TWIST ACTIVE ("Movie Trailer Voice"): Grade booming baritone/projected cadence, bold vocal authority, and dramatic cinematic pauses.',
    accentColor: Color(0xFFF59E0B),
    icon: Icons.campaign_rounded,
  ),
  DirectorsTwistCard(
    id: 'deadpan_robot',
    title: 'Deadpan Robot',
    tarotNumber: 'V · CYBORG',
    actorInstruction: 'Zero facial movement, flat monotonic android precision!',
    aiJudgeDirective:
        'DIRECTOR\'S TWIST ACTIVE ("Deadpan Robot"): Reward ultra-flat facial delta restraint (zero smile breaks) paired with hilariously robotic, mechanical vocal cadence.',
    accentColor: Color(0xFF34D399),
    icon: Icons.smart_toy_rounded,
  ),
  DirectorsTwistCard(
    id: 'dramatic_pause',
    title: 'Dramatic Pause Every 3 Words',
    tarotNumber: 'VI · SUSPENSE',
    actorInstruction: 'Drop a tense... dramatic... pause... every three words!',
    aiJudgeDirective:
        'DIRECTOR\'S TWIST ACTIVE ("Dramatic Pause Every 3 Words"): Cross-reference speech cadence & deliberate silence beats in Channel 3 prosody; reward bold rhythmic suspense pauses.',
    accentColor: Color(0xFFA855F7),
    icon: Icons.pause_circle_filled_rounded,
  ),
];

/// Resolves a twist card by ID or exact title (case-insensitive).
DirectorsTwistCard? resolveDirectorsTwistCard(String? idOrTitle) {
  if (idOrTitle == null || idOrTitle.trim().isEmpty) return null;
  final String needle = idOrTitle.trim().toLowerCase();
  for (final DirectorsTwistCard card in kDirectorsTwistCards) {
    if (card.id.toLowerCase() == needle || card.title.toLowerCase() == needle) {
      return card;
    }
  }
  return null;
}

/// Resolves the winning twist card from a vote tally map (`twistId -> voteCount`).
DirectorsTwistCard? resolveWinningDirectorsTwist(Map<String, int> voteCounts) {
  String? bestId;
  int bestVotes = 0;
  for (final entry in voteCounts.entries) {
    if (entry.value > bestVotes) {
      bestVotes = entry.value;
      bestId = entry.key;
    }
  }
  return resolveDirectorsTwistCard(bestId);
}

/// Interactive "CAST TWIST VOTE" Graphic-Novel Tarot/Slate Tray for spectating
/// cast members (LiveKit 6-digit rooms) and Couch Pass & Play audiences.
class CastTwistVoteTray extends StatelessWidget {
  final Map<String, int> voteCounts;
  final String? localVotedTwistId;
  final String? lockedTwistId;
  final bool isCouchMode;
  final ValueChanged<DirectorsTwistCard> onVoteCard;

  const CastTwistVoteTray({
    super.key,
    required this.voteCounts,
    required this.onVoteCard,
    this.localVotedTwistId,
    this.lockedTwistId,
    this.isCouchMode = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xE807090E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.85),
          width: 2.0,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xFF05070B),
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.style_rounded,
                color: Color(0xFFFFD700),
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isCouchMode
                        ? 'CAST TWIST VOTE · TAP A CARD TO SLASH ONTO STAGE'
                        : 'CAST TWIST VOTE · LIVE SPECTATOR TAROT DECK',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.8,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kDirectorsTwistCards.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int idx) {
                final DirectorsTwistCard card = kDirectorsTwistCards[idx];
                final int votes = voteCounts[card.id] ?? 0;
                final bool voted = localVotedTwistId == card.id;
                final bool locked = lockedTwistId == card.id;

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      onVoteCard(card);
                    },
                    child: Container(
                      width: 138,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: locked || voted
                              ? <Color>[
                                  card.accentColor.withValues(alpha: 0.34),
                                  const Color(0xFF0E1320),
                                ]
                              : const <Color>[
                                  Color(0xFF141B2D),
                                  Color(0xFF0A0D16),
                                ],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: locked
                              ? const Color(0xFFFFD700)
                              : (voted
                                  ? card.accentColor
                                  : const Color(0xFF334155)),
                          width: locked ? 2.4 : (voted ? 2.0 : 1.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(card.icon, size: 15, color: card.accentColor),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  card.tarotNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 8.2,
                                    fontWeight: FontWeight.w900,
                                    color: card.accentColor,
                                  ),
                                ),
                              ),
                              if (votes > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFD700),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '$votes',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF05070B),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            card.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Snappy 1.4-second cel-shaded diagonal comic cut-in that slashes the winning
/// Director's Twist across the actor's viewfinder WITHOUT ever blocking touches.
class DirectorsTwistComicSlashOverlay extends StatefulWidget {
  final DirectorsTwistCard twist;
  final VoidCallback? onAnimationComplete;

  const DirectorsTwistComicSlashOverlay({
    super.key,
    required this.twist,
    this.onAnimationComplete,
  });

  @override
  State<DirectorsTwistComicSlashOverlay> createState() =>
      _DirectorsTwistComicSlashOverlayState();
}

class _DirectorsTwistComicSlashOverlayState
    extends State<DirectorsTwistComicSlashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) {
        widget.onAnimationComplete?.call();
      }
    });
    unawaited(_controller.forward());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, _) {
          final double t = _controller.value;
          // Slide in sharply (0..0.18), hold punchy (0.18..0.82), slash out (0.82..1.0)
          double offsetFactor = 0.0;
          double opacity = 1.0;
          if (t < 0.18) {
            final double p = Curves.easeOutBack
                .transform((t / 0.18).clamp(0.0, 1.0).toDouble());
            offsetFactor = (1.0 - p) * -1.2;
            opacity = (t / 0.12).clamp(0.0, 1.0).toDouble();
          } else if (t > 0.82) {
            final double p = Curves.easeInCubic
                .transform(((t - 0.82) / 0.18).clamp(0.0, 1.0).toDouble());
            offsetFactor = p * 1.2;
            opacity = (1.0 - p).clamp(0.0, 1.0).toDouble();
          }

          return Opacity(
            opacity: opacity,
            child: Center(
              child: Transform.translate(
                offset: Offset(offsetFactor * 360, 0),
                child: Transform.rotate(
                  angle: -0.075,
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          const Color(0xFF07090E),
                          widget.twist.accentColor.withValues(alpha: 0.92),
                          const Color(0xFF07090E),
                        ],
                        stops: const <double>[0.0, 0.5, 1.0],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFFFD700),
                        width: 3.2,
                      ),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0xFF05070B),
                          offset: Offset(6, 6),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Icon(
                              widget.twist.icon,
                              color: const Color(0xFFFFD700),
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'DIRECTOR\'S TWIST · ${widget.twist.tarotNumber}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                                color: Color(0xFFFFD700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.twist.title.toUpperCase(),
                            style: GoogleFonts.bebasNeue(
                              fontSize: 36,
                              letterSpacing: 2.0,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Text(
                          widget.twist.actorInstruction,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFF8FAFC),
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
      ),
    );
  }
}

/// Non-obstructing docked top ticker pill shown during the live take after
/// the 1.4s diagonal slash completes.
class DirectorsTwistDockedTickerPill extends StatelessWidget {
  final DirectorsTwistCard twist;

  const DirectorsTwistDockedTickerPill({
    super.key,
    required this.twist,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xE807090E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: twist.accentColor, width: 1.8),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0xFF05070B),
              offset: Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(twist.icon, size: 15, color: twist.accentColor),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '⚡ TWIST ACTIVE: ${twist.title.toUpperCase()}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.2,
                    fontWeight: FontWeight.w900,
                    color: twist.accentColor,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
