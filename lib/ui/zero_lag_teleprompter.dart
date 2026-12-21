import 'package:flutter/material.dart';
import '../camera/voice_teleprompter_aligner.dart';

/// Placement option for the lens-adjacent slim teleprompter strip.
enum TeleprompterPosition {
  topLensAdjacent,
  lowerThird,
}

/// Zero-Lag Hybrid Voice-Synced Teleprompter for "ACT LIKE IT™".
///
/// Architecture:
/// - **Layer A (0ms Local Mic VAD & Syllable-Weighted Clock)**: Consumes live
///   PCM16 / Web Audio dBFS vs calibrated noise floor (`effectiveVoiceFloorDb`)
///   so active word highlighting glides smoothly with zero cloud latency,
///   pauses naturally for dramatic beats up to `1.8s`, and gently auto-glides
///   forward so Word #1 NEVER stalls.
/// - **Layer B (Optional Forward-Only `+1..+4` STT Anchor)**: Tracks forward
///   lookahead nudges from [VoiceTeleprompterAligner] without ever jumping
///   backward or blanking the highlight.
/// - **Curveball & Intercom Cursor Lock**: Persists and restores `scrollOffset`
///   and `activeWordIndex` directly in [VoiceTeleprompterAligner] so mid-take
///   rebuilds or Director Intercom cues NEVER reset the actor back to Word #1.
class ZeroLagTeleprompter extends StatefulWidget {
  final VoiceTeleprompterAligner aligner;
  final bool isPreRolling;
  final bool isCoStarSpeaking;
  final String coStarName;
  final String coStarLine;
  final VoidCallback? onSkipCoStarLine;
  final bool showYourTurnCue;
  final TeleprompterPosition position;
  final double fontSize;
  final double backgroundOpacity;
  final double liveMicDbfs;
  final double noiseFloorDbfs;
  final String duetLeadBText;

  const ZeroLagTeleprompter({
    super.key,
    required this.aligner,
    required this.isPreRolling,
    this.isCoStarSpeaking = false,
    this.coStarName = 'CO-STAR',
    this.coStarLine = '',
    this.onSkipCoStarLine,
    this.showYourTurnCue = false,
    this.position = TeleprompterPosition.lowerThird,
    this.fontSize = 15.0,
    this.backgroundOpacity = 0.56,
    this.liveMicDbfs = -72.0,
    this.noiseFloorDbfs = -52.0,
    this.duetLeadBText = '',
  });

  @override
  State<ZeroLagTeleprompter> createState() => _ZeroLagTeleprompterState();
}

class _ZeroLagTeleprompterState extends State<ZeroLagTeleprompter> {
  late final ScrollController _scrollController;
  final Map<int, GlobalKey> _wordKeys = <int, GlobalKey>{};
  int _lastCenteredWordIndex = -1;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController(
      initialScrollOffset: widget.aligner.scrollOffset,
    );
    _scrollController.addListener(_persistScrollOffset);
    widget.aligner.addListener(_onAlignerUpdated);
    if (widget.aligner.activeWordIndex > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _centerActiveWord(widget.aligner.activeWordIndex, animate: false);
      });
    }
  }

  void _persistScrollOffset() {
    if (!mounted || !_scrollController.hasClients) return;
    widget.aligner.updateScrollOffset(_scrollController.offset);
  }

  @override
  void didUpdateWidget(covariant ZeroLagTeleprompter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aligner != widget.aligner) {
      oldWidget.aligner.removeListener(_onAlignerUpdated);
      widget.aligner.addListener(_onAlignerUpdated);
    }
    // Snap cleanly back to word 1 ONLY when 3-2-1 pre-roll transitions to ACTION!
    // Mid-take Curveball/Intercom rebuilds preserve exact scrollOffset & cursor.
    if (oldWidget.isPreRolling && !widget.isPreRolling) {
      _lastCenteredWordIndex = -1;
      widget.aligner.updateScrollOffset(0.0);
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
      }
    } else if (oldWidget.isCoStarSpeaking && !widget.isCoStarSpeaking) {
      // On Intercom / Curveball resume, smoothly keep exact active word centered.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _centerActiveWord(widget.aligner.activeWordIndex, animate: true);
      });
    }
  }

  void _centerActiveWord(int activeIdx, {bool animate = true}) {
    final key = _wordKeys[activeIdx];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: animate ? const Duration(milliseconds: 140) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    } else if (_scrollController.hasClients && widget.aligner.scrollOffset > 0) {
      final double maxExtent = _scrollController.position.maxScrollExtent;
      final double clampedTarget =
          widget.aligner.scrollOffset.clamp(0.0, maxExtent).toDouble();
      _scrollController.jumpTo(clampedTarget);
    }
  }

  void _onAlignerUpdated() {
    if (!mounted) return;
    final int activeIdx = widget.aligner.activeWordIndex;
    if (activeIdx != _lastCenteredWordIndex) {
      _lastCenteredWordIndex = activeIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _centerActiveWord(activeIdx, animate: true);
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.aligner.removeListener(_onAlignerUpdated);
    _scrollController.removeListener(_persistScrollOffset);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Hide cleanly during 3-2-1 Pre-Roll so the countdown stays dramatic and uncluttered.
    if (widget.isPreRolling) {
      return const SizedBox.shrink();
    }

    final tokens = widget.aligner.tokens;
    final bool isTop = widget.position == TeleprompterPosition.topLensAdjacent;
    final double clampedOpacity =
        widget.backgroundOpacity.clamp(0.32, 0.80).toDouble();
    final double clampedFont = widget.fontSize.clamp(13.0, 21.0).toDouble();
    final double effectiveVoiceFloor =
        (widget.noiseFloorDbfs + 5.5).clamp(-54.0, -36.0).toDouble();
    final bool voiceActiveNow = !widget.isCoStarSpeaking &&
        widget.liveMicDbfs >= effectiveVoiceFloor;
    final int activeIdx = widget.aligner.activeWordIndex;

    // Strictly cap visible height to 2–3 slim lines so 85%+ of face stays clear.
    final double maxStripHeight =
        ((clampedFont * 1.48 * 3.1) + (widget.isCoStarSpeaking ? 56.0 : 28.0))
            .clamp(74.0, 146.0)
            .toDouble();

    return Align(
      alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          isTop ? 58 : 0,
          10,
          isTop ? 0 : 62,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: maxStripHeight,
            maxWidth: 560,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF07090E).withValues(alpha: clampedOpacity),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: voiceActiveNow
                    ? const Color(0xFFFFD700).withValues(alpha: 0.65)
                    : const Color(0xFFF5DEB3).withValues(alpha: 0.22),
                width: voiceActiveNow ? 1.3 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Compact Co-Star or Turn Cue strip (when active)
                if (widget.isCoStarSpeaking)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.graphic_eq_rounded,
                          size: 14,
                          color: Color(0xFF0CB6D4),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${widget.coStarName}: "${widget.coStarLine}"',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0CB6D4),
                            ),
                          ),
                        ),
                        if (widget.onSkipCoStarLine != null)
                          GestureDetector(
                            onTap: widget.onSkipCoStarLine,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x330CB6D4),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: const Color(0xFF0CB6D4),
                                  width: 1.0,
                                ),
                              ),
                              child: const Text(
                                'SKIP',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else if (widget.showYourTurnCue)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text(
                      '🎤 YOUR LINE — SPEAK NOW',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                        color: Color(0xFFFFD700),
                      ),
                    ),
                  ),

                // Slim 2–3 line scrollable word-by-word zero-lag highlight script
                Flexible(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    physics: const ClampingScrollPhysics(),
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      alignment: WrapAlignment.center,
                      children: tokens.map((token) {
                        final key = _wordKeys.putIfAbsent(
                          token.index,
                          () => GlobalKey(),
                        );
                        final bool isActive = !token.isStageCue &&
                            (token.state == WordState.active ||
                                token.index == activeIdx);
                        final bool isNextUp = !token.isStageCue &&
                            !isActive &&
                            token.index == activeIdx + 1;
                        final bool isSpoken = token.state == WordState.spoken ||
                            token.state == WordState.skipped;

                        if (token.isStageCue) {
                          return KeyedSubtree(
                            key: key,
                            child: Text(
                              token.displayText,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: (clampedFont - 2.5)
                                    .clamp(10.5, 16.0)
                                    .toDouble(),
                                fontStyle: FontStyle.italic,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0CB6D4)
                                    .withValues(alpha: isSpoken ? 0.35 : 0.85),
                              ),
                            ),
                          );
                        }

                        final Color textColor = isActive
                            ? const Color(0xFFFFD700)
                            : isNextUp
                                ? const Color(0xFFF5DEB3)
                                : isSpoken
                                    ? Colors.white.withValues(alpha: 0.38)
                                    : Colors.white.withValues(alpha: 0.88);

                        return AnimatedContainer(
                          key: key,
                          duration: const Duration(milliseconds: 90),
                          padding: isActive
                              ? const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                )
                              : EdgeInsets.zero,
                          decoration: isActive
                              ? BoxDecoration(
                                  color: const Color(0x33FFD700),
                                  borderRadius: BorderRadius.circular(5),
                                )
                              : null,
                          child: Text(
                            token.displayText,
                            style: TextStyle(
                              fontSize: clampedFont,
                              height: 1.32,
                              fontWeight: isActive
                                  ? FontWeight.w900
                                  : isNextUp
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                              color: textColor,
                              shadows: isActive
                                  ? const <Shadow>[
                                      Shadow(
                                        color: Color(0xAAFFD700),
                                        blurRadius: 8,
                                      ),
                                    ]
                                  : isNextUp
                                      ? const <Shadow>[
                                          Shadow(
                                            color: Color(0x55F5DEB3),
                                            blurRadius: 5,
                                          ),
                                        ]
                                      : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                if (widget.duetLeadBText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '[LEAD B - CYAN]: "${widget.duetLeadBText}"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: (clampedFont - 2.0)
                            .clamp(11.0, 15.0)
                            .toDouble(),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0CB6D4),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
