import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Midnight Premiere & 24K Gold translucent floating AI Coaching Tip Box.
///
/// Behavior:
/// - Automatically appears with a smooth slide+fade entrance when shown.
/// - Displays a slim animated **6.0-second 24K gold countdown bar** along the
///   bottom edge (customizable via [displayDuration]).
/// - Smoothly fades and slides upward out of view when the timer expires.
/// - Dismisses instantaneously on tap or upward/horizontal swipe.
/// - Collapses into a compact, non-intrusive **💡 lightbulb recall icon** in
///   the corner so the actor can re-open the coaching tips on demand.
class DisappearingAiTipBox extends StatefulWidget {
  final String title;
  final List<String> tips;
  final Duration displayDuration;
  final bool initiallyVisible;
  final Alignment alignment;
  final EdgeInsets padding;
  final VoidCallback? onDismissed;
  final VoidCallback? onShown;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  const DisappearingAiTipBox({
    super.key,
    this.title = 'AI DIRECTOR COACHING',
    required this.tips,
    this.displayDuration = const Duration(seconds: 6),
    this.initiallyVisible = true,
    this.alignment = Alignment.topCenter,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 0),
    this.onDismissed,
    this.onShown,
    this.actionLabel,
    this.onActionTap,
  });

  @override
  State<DisappearingAiTipBox> createState() => DisappearingAiTipBoxState();
}

class DisappearingAiTipBoxState extends State<DisappearingAiTipBox>
    with TickerProviderStateMixin {
  late final AnimationController _countdownController;
  late final AnimationController _visibilityController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  bool _isExpanded = true;
  bool _hasDismissedOnce = false;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyVisible && widget.tips.isNotEmpty;

    _countdownController = AnimationController(
      vsync: this,
      duration: widget.displayDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && _isExpanded) {
          dismiss();
        }
      });

    _visibilityController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 240),
      value: _isExpanded ? 1.0 : 0.0,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _visibilityController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.0, -0.28),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _visibilityController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    if (_isExpanded) {
      unawaited(_countdownController.forward(from: 0.0));
    }
  }

  @override
  void didUpdateWidget(covariant DisappearingAiTipBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tips.join('|') != oldWidget.tips.join('|') &&
        widget.tips.isNotEmpty) {
      show();
    }
  }

  /// Opens (or re-opens) the floating tip box and restarts the 6.0s 24K gold bar.
  void show() {
    if (!mounted || widget.tips.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isExpanded = true;
    });
    _visibilityController.forward();
    _countdownController.forward(from: 0.0);
    widget.onShown?.call();
  }

  /// Dismisses the floating tip box smoothly into the compact 💡 recall button.
  void dismiss() {
    if (!mounted || !_isExpanded) return;
    _countdownController.stop();
    setState(() {
      _isExpanded = false;
      _hasDismissedOnce = true;
    });
    _visibilityController.reverse();
    widget.onDismissed?.call();
  }

  @override
  void dispose() {
    _countdownController.dispose();
    _visibilityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tips.isEmpty) return const SizedBox.shrink();

    return SafeArea(
      child: Align(
        alignment: widget.alignment,
        child: Padding(
          padding: widget.padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Compact 💡 lightbulb recall button shown whenever the tip box is collapsed
              if (!_isExpanded)
                Align(
                  alignment: Alignment.topRight,
                  child: Tooltip(
                    message: 'Show AI Director Coaching Tip',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: show,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xCC07090E),
                              border: Border.all(
                                color: const Color(0xFFFFD700)
                                    .withValues(alpha: _hasDismissedOnce ? 0.85 : 0.65),
                                width: 1.4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFFD700)
                                      .withValues(alpha: 0.24),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.lightbulb_rounded,
                              color: Color(0xFFFFD700),
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Floating Midnight Premiere & 24K Gold translucent coaching box
              IgnorePointer(
                ignoring: !_isExpanded,
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: _isExpanded
                        ? Dismissible(
                            key: ValueKey<String>(
                              'ai_tip_${widget.tips.join("_").hashCode}_${_hasDismissedOnce ? 1 : 0}',
                            ),
                            direction: DismissDirection.up,
                            onDismissed: (_) => dismiss(),
                            child: GestureDetector(
                              onTap: dismiss,
                              onHorizontalDragEnd: (_) => dismiss(),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 440),
                                child: Container(
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    color: const Color(0xE007090E),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: const Color(0xFFFFD700)
                                          .withValues(alpha: 0.78),
                                      width: 1.4,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        blurRadius: 20,
                                        offset: const Offset(0, 8),
                                      ),
                                      BoxShadow(
                                        color: const Color(0xFFFFD700)
                                            .withValues(alpha: 0.16),
                                        blurRadius: 16,
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          14,
                                          11,
                                          10,
                                          10,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(
                                                  Icons.lightbulb_rounded,
                                                  color: Color(0xFFFFD700),
                                                  size: 16,
                                                ),
                                                const SizedBox(width: 7),
                                                Expanded(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child: Text(
                                                      widget.title.toUpperCase(),
                                                      style: const TextStyle(
                                                        fontFamily: 'monospace',
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: 1.1,
                                                        color:
                                                            Color(0xFFFFD700),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const Text(
                                                  'TAP TO HIDE',
                                                  style: TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 8.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFF94A3B8),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                const Icon(
                                                  Icons.close_rounded,
                                                  color: Color(0xFF94A3B8),
                                                  size: 15,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 7),
                                            ...widget.tips.take(2).map(
                                              (tip) => Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 4,
                                                ),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Padding(
                                                      padding: EdgeInsets.only(
                                                        top: 5,
                                                        right: 7,
                                                      ),
                                                      child: SizedBox(
                                                        width: 5,
                                                        height: 5,
                                                        child: DecoratedBox(
                                                          decoration:
                                                              BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            color: Color(
                                                              0xFFF5DEB3,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Expanded(
                                                      child: Text(
                                                        tip,
                                                        style: const TextStyle(
                                                          fontSize: 12.2,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          height: 1.35,
                                                          color:
                                                              Color(0xFFF8FAFC),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (widget.actionLabel != null &&
                                                widget.actionLabel!.trim().isNotEmpty &&
                                                widget.onActionTap != null) ...[
                                              const SizedBox(height: 8),
                                              SizedBox(
                                                width: double.infinity,
                                                height: 44,
                                                child: ElevatedButton.icon(
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        const Color(0xFFFFD700),
                                                    foregroundColor:
                                                        const Color(0xFF05070B),
                                                    elevation: 0,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 8,
                                                    ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(10),
                                                      side: const BorderSide(
                                                        color: Color(0xFF05070B),
                                                        width: 2.0,
                                                      ),
                                                    ),
                                                  ),
                                                  onPressed: () {
                                                    HapticFeedback.heavyImpact();
                                                    dismiss();
                                                    widget.onActionTap!.call();
                                                  },
                                                  icon: const Icon(
                                                    Icons.replay_rounded,
                                                    size: 16,
                                                    color: Color(0xFF05070B),
                                                  ),
                                                  label: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      widget.actionLabel!
                                                          .toUpperCase(),
                                                      style: const TextStyle(
                                                        fontFamily: 'monospace',
                                                        fontSize: 11.2,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: 0.7,
                                                        color: Color(0xFF05070B),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      // Animated 6.0-second 24K Gold countdown bar
                                      AnimatedBuilder(
                                        animation: _countdownController,
                                        builder: (context, _) {
                                          final double remaining =
                                              (1.0 - _countdownController.value)
                                                  .clamp(0.0, 1.0)
                                                  .toDouble();
                                          return SizedBox(
                                            height: 3.2,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                const ColoredBox(
                                                  color: Color(0xFF1E293B),
                                                ),
                                                FractionallySizedBox(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  widthFactor: remaining,
                                                  child: const DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        colors: <Color>[
                                                          Color(0xFFF5DEB3),
                                                          Color(0xFFFFD700),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
