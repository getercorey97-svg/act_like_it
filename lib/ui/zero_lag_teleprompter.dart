import 'package:flutter/material.dart';
import '../camera/voice_teleprompter_aligner.dart';
import 'mode_setup_config.dart';

/// Placement option for the lens-adjacent slim teleprompter strip.
enum TeleprompterPosition {
  topLensAdjacent,
  lowerThird,
}

/// Zero-Lag Hybrid Voice-Synced Teleprompter for "ACT LIKE IT™".
///
/// v8.0 Upgrades:
/// - **Under-Lens Eye-Line Strip (`topLensAdjacent`, default)**: Docks a sleek,
///   translucent 2-line pill right below the top Turn Beacon so eyes naturally
///   lock near the front camera lens while keeping 70%+ of the center frame
///   completely unobstructed.
/// - **Glanceable Live Beat Icons**: Replaces verbose bracketed `[STAGE CUES]`
///   during rolling with compact micro-chips (`↓ WHISPER`, `↑ PROJECT`,
///   `👁 LENS`, `↗ LEAN IN`, `⏸ 1s BEAT`, `😐 HOLD`). Full prose `[STAGE CUES]`
///   remain visible in Beat 1 Script Prep; hidden cleanly in `PRO` mode.
/// - **Calm 3-Band Pause Coaching** (player's turn only, never during Co-Star):
///   - `0.4s – 1.8s`: pulsing 24K Gold `⏸ BEAT…` validating dramatic pauses.
///   - `1.8s – 3.0s`: soft neutral halo on the next word (zero warning color).
///   - `> 3.0s`: amber `SPEAK LINE TO ADVANCE` pill.
/// - **Amber `#FFB347` Skip-Grace**: Skipped words glow softly in warm amber
///   so forward-only STT lookahead feels forgiving and clear.
class ZeroLagTeleprompter extends StatefulWidget {
  final VoiceTeleprompterAligner aligner;
  final bool isPreRolling;
  final bool isCoStarSpeaking;
  final String coStarName;
  final String coStarLine;
  final VoidCallback? onSkipCoStarLine;
  final bool showYourTurnCue;
  final TeleprompterPosition position;
  final StageGuidanceLevel guidanceLevel;
  final bool showGlanceableBeatIcons;
  final bool showPauseCoaching;
  final double fontSize;
  final double backgroundOpacity;
  final double liveMicDbfs;
  final double noiseFloorDbfs;
  final String duetLeadBText;
  final bool isPracticeRunMode;

  const ZeroLagTeleprompter({
    super.key,
    required this.aligner,
    required this.isPreRolling,
    this.isCoStarSpeaking = false,
    this.coStarName = 'CO-STAR',
    this.coStarLine = '',
    this.onSkipCoStarLine,
    this.showYourTurnCue = false,
    this.position = TeleprompterPosition.topLensAdjacent,
    this.guidanceLevel = StageGuidanceLevel.full,
    this.showGlanceableBeatIcons = true,
    this.showPauseCoaching = true,
    this.fontSize = 15.0,
    this.backgroundOpacity = 0.56,
    this.liveMicDbfs = -72.0,
    this.noiseFloorDbfs = -52.0,
    this.duetLeadBText = '',
    this.isPracticeRunMode = false,
  });

  /// Converts verbose bracketed `[STAGE CUES]` into glanceable micro-chips
  /// during active rolling so actors never lose eye-line reading long stage prose.
  static String? mapStageCueToBeatIcon(String rawCue) {
    final cleaned = rawCue
        .replaceAll('[', '')
        .replaceAll(']', '')
        .trim();
    if (cleaned.isEmpty) return null;
    final lower = cleaned.toLowerCase();
    if (lower.contains('whisper') ||
        lower.contains('soft') ||
        lower.contains('quiet') ||
        lower.contains('hush')) {
      return '↓ WHISPER';
    }
    if (lower.contains('roar') ||
        lower.contains('shout') ||
        lower.contains('yell') ||
        lower.contains('scream') ||
        lower.contains('project') ||
        lower.contains('boom') ||
        lower.contains('loud')) {
      return '↑ PROJECT';
    }
    if (lower.contains('lens') ||
        lower.contains('camera') ||
        lower.contains('dead-eyed') ||
        lower.contains('stare') ||
        lower.contains('eye')) {
      return '👁 LENS';
    }
    if (lower.contains('lean') ||
        lower.contains('closer') ||
        lower.contains('step in') ||
        lower.contains('intimat')) {
      return '↗ LEAN IN';
    }
    if (lower.contains('pause') ||
        lower.contains('beat') ||
        lower.contains('breath') ||
        lower.contains('silence') ||
        lower.contains('wait')) {
      return '⏸ 1s BEAT';
    }
    if (lower.contains('chuckle') ||
        lower.contains('chuckling') ||
        lower.contains('warm') && lower.contains('laugh')) {
      return '😊 WARM CHUCKLE';
    }
    if (lower.contains('smile') || lower.contains('grin')) {
      return '😊 WARM SMILE';
    }
    if (lower.contains('laugh') || lower.contains('giggle')) {
      return '😄 LAUGH';
    }
    if (lower.contains('sigh') || lower.contains('exhale')) {
      return '😮‍💨 SOFT SIGH';
    }
    if (lower.contains('freeze') ||
        lower.contains('hold') ||
        lower.contains('stone') ||
        lower.contains('still') ||
        lower.contains('deadpan')) {
      return '😐 HOLD';
    }
    final shortUpper = cleaned.toUpperCase();
    final firstSegment = shortUpper.split(RegExp(r'[·—,-]')).first.trim();
    final List<String> words = firstSegment
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return null;
    // Never slice mid-word: emit up to 2 complete words cleanly.
    final String conciseTwoWords =
        words.length <= 2 ? words.join(' ') : '${words[0]} ${words[1]}';
    return '✦ $conciseTwoWords';
  }

  @override
  State<ZeroLagTeleprompter> createState() => _ZeroLagTeleprompterState();
}

class _ZeroLagTeleprompterState extends State<ZeroLagTeleprompter>
    with SingleTickerProviderStateMixin {
  late final ScrollController _scrollController;
  late final AnimationController _beatPulseCtrl;
  final Map<int, GlobalKey> _wordKeys = <int, GlobalKey>{};
  int _lastCenteredWordIndex = -1;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController(
      initialScrollOffset: widget.aligner.scrollOffset,
    );
    _scrollController.addListener(_persistScrollOffset);
    _beatPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..repeat(reverse: true);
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
    } else if (_scrollController.hasClients &&
        widget.aligner.scrollOffset > 0) {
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
    _beatPulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Hide cleanly during 3-2-1 Pre-Roll so the countdown stays unobstructed.
    if (widget.isPreRolling) {
      return const SizedBox.shrink();
    }

    final tokens = widget.aligner.tokens;
    final bool isTop = widget.position == TeleprompterPosition.topLensAdjacent;
    final bool isPro = widget.guidanceLevel == StageGuidanceLevel.pro;
    final bool showBeatIcons = widget.showGlanceableBeatIcons && !isPro;
    final TeleprompterPauseBand pauseBand =
        (widget.showPauseCoaching && !widget.isCoStarSpeaking && !isPro)
            ? widget.aligner.pauseBand
            : TeleprompterPauseBand.none;
    final bool isNeutralHold = pauseBand == TeleprompterPauseBand.neutralHold;

    final double clampedOpacity =
        widget.backgroundOpacity.clamp(0.32, 0.80).toDouble();
    final double clampedFont = widget.fontSize.clamp(13.0, 21.0).toDouble();
    final double effectiveVoiceFloor = widget.aligner.activeSpeechThresholdDb;
    final bool hasLiveSignal = widget.liveMicDbfs > -68.0;
    final bool voiceActiveNow =
        !widget.isCoStarSpeaking &&
        hasLiveSignal &&
        widget.liveMicDbfs >= effectiveVoiceFloor;
    final int activeIdx = widget.aligner.activeWordIndex;

    // Under-Lens Strip stays ultra-compact (2 lines) so 70%+ center viewfinder stays clear.
    final double targetLines = isTop ? 2.35 : 3.05;
    final double headerExtra = widget.isCoStarSpeaking
        ? 44.0
        : (pauseBand == TeleprompterPauseBand.theatricalBeat ||
                pauseBand == TeleprompterPauseBand.stallWarning)
            ? 28.0
            : (widget.showYourTurnCue ? 24.0 : 18.0);
    final double maxStripHeight =
        ((clampedFont * 1.44 * targetLines) + headerExtra)
            .clamp(68.0, isTop ? 124.0 : 146.0)
            .toDouble();

    final Color borderColor =
        pauseBand == TeleprompterPauseBand.stallWarning
            ? const Color(0xFFFFB347).withValues(alpha: 0.78)
            : voiceActiveNow
                ? const Color(0xFFFFD700).withValues(alpha: 0.68)
                : const Color(0xFFF5DEB3).withValues(alpha: 0.22);

    final bool isPractice = widget.isPracticeRunMode;
    final EdgeInsets outerPadding = isPractice
        ? EdgeInsets.zero
        : EdgeInsets.fromLTRB(
            10,
            isTop ? 62 : 0,
            10,
            isTop ? 0 : 72,
          );
    // Keep live Under-Lens Teleprompter text 48px clear of the right-side 💡 tip button.
    final EdgeInsets containerPadding = isPractice
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
        : (isTop
            ? const EdgeInsets.only(left: 12, right: 48, top: 8, bottom: 8)
            : const EdgeInsets.fromLTRB(12, 8, 12, 8));

    return Align(
      alignment: isPractice
          ? Alignment.center
          : (isTop ? Alignment.topCenter : Alignment.bottomCenter),
      child: Padding(
        padding: outerPadding,
        child: ConstrainedBox(
          constraints: isPractice
              ? const BoxConstraints(maxWidth: 600)
              : BoxConstraints(
                  maxHeight: maxStripHeight,
                  maxWidth: 560,
                ),
          child: Container(
            width: double.infinity,
            padding: containerPadding,
            decoration: BoxDecoration(
              color: const Color(0xFF07090E).withValues(alpha: clampedOpacity),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: (voiceActiveNow ||
                        pauseBand == TeleprompterPauseBand.stallWarning)
                    ? 1.3
                    : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.36),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: isPractice ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Subtle personal calibrated vocal-level dot (gated on real audio signal)
                if (!widget.isCoStarSpeaking && !isPro)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 100),
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: voiceActiveNow
                                ? const Color(0xFF10B981)
                                : (hasLiveSignal
                                    ? const Color(0xFFF5DEB3)
                                        .withValues(alpha: 0.45)
                                    : const Color(0xFF475569)),
                            boxShadow: voiceActiveNow
                                ? const <BoxShadow>[
                                    BoxShadow(
                                      color: Color(0xAA10B981),
                                      blurRadius: 5,
                                    ),
                                  ]
                                : const <BoxShadow>[],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          voiceActiveNow
                              ? 'VOCAL LOCK'
                              : (hasLiveSignal
                                  ? 'GATE ${effectiveVoiceFloor.toStringAsFixed(0)} dB'
                                  : 'MIC STANDBY'),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 9.0,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: voiceActiveNow
                                ? const Color(0xFF10B981)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                // Co-Star cue line OR calm Pause Coaching micro-pill
                if (widget.isCoStarSpeaking && widget.coStarLine.isNotEmpty)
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
                else if (pauseBand == TeleprompterPauseBand.theatricalBeat)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _beatPulseCtrl,
                        builder: (context, _) {
                          final alpha = 0.55 + (_beatPulseCtrl.value * 0.45);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFD700)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: const Color(0xFFFFD700)
                                    .withValues(alpha: alpha),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFFFFD700)
                                        .withValues(alpha: alpha),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  '⏸ BEAT…',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.9,
                                    color: Color(0xFFFFD700),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  )
                else if (pauseBand == TeleprompterPauseBand.stallWarning)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFB347).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: const Color(0xFFFFB347)
                                .withValues(alpha: 0.85),
                          ),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'SPEAK LINE TO ADVANCE',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: Color(0xFFFFB347),
                            ),
                          ),
                        ),
                      ),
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
                    padding: isPractice
                        ? const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          )
                        : const EdgeInsets.symmetric(vertical: 2),
                    child: Wrap(
                      spacing: 5,
                      runSpacing: isPractice ? 6 : 3,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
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
                        final bool isSkipped =
                            token.state == WordState.skipped;
                        final bool isSpoken = token.state == WordState.spoken;

                        if (token.isStageCue) {
                          if (!showBeatIcons) {
                            return SizedBox.shrink(key: key);
                          }
                          final beatChip =
                              ZeroLagTeleprompter.mapStageCueToBeatIcon(
                            token.displayText,
                          );
                          if (beatChip == null) {
                            return SizedBox.shrink(key: key);
                          }
                          final bool pastCue = token.index < activeIdx;
                          return KeyedSubtree(
                            key: key,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0CB6D4).withValues(
                                  alpha: pastCue ? 0.08 : 0.20,
                                ),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: const Color(0xFF0CB6D4).withValues(
                                    alpha: pastCue ? 0.22 : 0.65,
                                  ),
                                  width: 0.9,
                                ),
                              ),
                              child: Text(
                                beatChip,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: (clampedFont - 4.0)
                                      .clamp(9.5, 13.0)
                                      .toDouble(),
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                  color: const Color(0xFF0CB6D4).withValues(
                                    alpha: pastCue ? 0.40 : 0.98,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        final Color textColor = isActive
                            ? const Color(0xFFFFD700)
                            : isNextUp
                                ? const Color(0xFFF5DEB3)
                                : isSkipped
                                    ? const Color(0xFFFFB347)
                                        .withValues(alpha: 0.86)
                                    : isSpoken
                                        ? Colors.white.withValues(alpha: 0.36)
                                        : Colors.white.withValues(alpha: 0.88);

                        final bool showNeutralHalo =
                            isNeutralHold && (isActive || isNextUp);

                        return AnimatedContainer(
                          key: key,
                          duration: const Duration(milliseconds: 90),
                          padding: (isActive || showNeutralHalo)
                              ? const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                )
                              : EdgeInsets.zero,
                          decoration: isActive
                              ? BoxDecoration(
                                  color: showNeutralHalo
                                      ? Colors.white.withValues(alpha: 0.16)
                                      : const Color(0x33FFD700),
                                  borderRadius: BorderRadius.circular(5),
                                  border: showNeutralHalo
                                      ? Border.all(
                                          color: const Color(0xFFF5DEB3)
                                              .withValues(alpha: 0.6),
                                          width: 0.9,
                                        )
                                      : null,
                                )
                              : showNeutralHalo
                                  ? BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.08),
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
