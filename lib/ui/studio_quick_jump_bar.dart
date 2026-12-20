import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'soundstage_audio_controller.dart';

/// Descriptor for a single cel-shaded studio medallion inside [StudioQuickJumpBar]
/// or [StudioSectionJumpGrid].
class StudioQuickJumpItem {
  const StudioQuickJumpItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.onTap,
    this.accentColor = const Color(0xFFFFD700),
    this.badgeText,
    this.hexShape = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color accentColor;
  final String? badgeText;
  final bool hexShape;
}

/// Reusable, cel-shaded 24K Gold & Obsidian 3–4 icon Quick-Jump Studio Rail.
///
/// Designed for instant thumb-reach navigation across ACT LIKE IT's heavy
/// screens without wall-of-text tabs:
/// - Hand-crafted beveled circular/hex medallions (`2.5px` `#07090E` ink border)
/// - Active `#FFD700` / `#0CB6D4` studio rim glow
/// - Tactile scale-bounce + `HapticFeedback.selectionClick()` + crisp bundled
///   `camclick.mp3` SFX via [SoundstageAudioController.instance.playClickSfx]
/// - Zero text clipping via `FittedBox(fit: BoxFit.scaleDown)` micro-labels
/// - Minimum `48x48dp` hit targets on every medallion
class StudioQuickJumpBar extends StatelessWidget {
  const StudioQuickJumpBar({
    super.key,
    required this.items,
    this.activeId,
    this.compact = false,
    this.playClickAudio = true,
    this.margin = EdgeInsets.zero,
    this.backgroundColor,
    this.borderColor,
  });

  final List<StudioQuickJumpItem> items;
  final String? activeId;
  final bool compact;
  final bool playClickAudio;
  final EdgeInsetsGeometry margin;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: margin,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            backgroundColor ?? const Color(0xEB0E1320),
            const Color(0xF507090E),
          ],
        ),
        borderRadius: BorderRadius.circular(compact ? 18 : 22),
        border: Border.all(
          color: borderColor ?? const Color(0xFF07090E),
          width: 2.5,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFFFFD700).withValues(alpha: 0.14),
            blurRadius: 16,
            spreadRadius: 0.5,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(width: compact ? 6 : 8),
            Expanded(
              child: _StudioQuickJumpMedallionButton(
                item: items[i],
                isActive: activeId != null && activeId == items[i].id,
                compact: compact,
                playClickAudio: playClickAudio,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Optional 2x2 / 4-column studio section jump grid sharing the exact same
/// beveled 24K Gold & Obsidian medallion grammar as [StudioQuickJumpBar].
class StudioSectionJumpGrid extends StatelessWidget {
  const StudioSectionJumpGrid({
    super.key,
    required this.items,
    this.activeId,
    this.playClickAudio = true,
  });

  final List<StudioQuickJumpItem> items;
  final String? activeId;
  final bool playClickAudio;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool useFourAcross = constraints.maxWidth >= 520;
        if (useFourAcross || items.length <= 2) {
          return StudioQuickJumpBar(
            items: items,
            activeId: activeId,
            playClickAudio: playClickAudio,
          );
        }

        final int split = (items.length / 2).ceil();
        final firstRow = items.sublist(0, split);
        final secondRow = items.sublist(split);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StudioQuickJumpBar(
              items: firstRow,
              activeId: activeId,
              compact: true,
              playClickAudio: playClickAudio,
            ),
            if (secondRow.isNotEmpty) ...[
              const SizedBox(height: 8),
              StudioQuickJumpBar(
                items: secondRow,
                activeId: activeId,
                compact: true,
                playClickAudio: playClickAudio,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _StudioQuickJumpMedallionButton extends StatefulWidget {
  const _StudioQuickJumpMedallionButton({
    required this.item,
    required this.isActive,
    required this.compact,
    required this.playClickAudio,
  });

  final StudioQuickJumpItem item;
  final bool isActive;
  final bool compact;
  final bool playClickAudio;

  @override
  State<_StudioQuickJumpMedallionButton> createState() =>
      _StudioQuickJumpMedallionButtonState();
}

class _StudioQuickJumpMedallionButtonState
    extends State<_StudioQuickJumpMedallionButton> {
  bool _pressed = false;

  void _handleTap() {
    HapticFeedback.selectionClick();
    if (widget.playClickAudio) {
      unawaited(SoundstageAudioController.instance.playClickSfx());
    }
    widget.item.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.item.accentColor;
    final bool active = widget.isActive;
    final double medallionSize = widget.compact ? 36.0 : 42.0;
    final double iconSize = widget.compact ? 18.0 : 21.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        if (!mounted) return;
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        if (!mounted) return;
        setState(() => _pressed = false);
      },
      onTapCancel: () {
        if (!mounted) return;
        setState(() => _pressed = false);
      },
      onTap: _handleTap,
      child: AnimatedScale(
        scale: _pressed ? 0.90 : (active ? 1.03 : 1.0),
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutBack,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54, minWidth: 48),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: 4,
              vertical: widget.compact ? 4 : 6,
            ),
            decoration: BoxDecoration(
              color: active
                  ? accent.withValues(alpha: 0.16)
                  : const Color(0x660B111E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active
                    ? accent
                    : const Color(0xFF1F2937).withValues(alpha: 0.85),
                width: active ? 1.6 : 1.1,
              ),
              boxShadow: active
                  ? <BoxShadow>[
                      BoxShadow(
                        color: accent.withValues(alpha: 0.34),
                        blurRadius: 12,
                        spreadRadius: 0.4,
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: medallionSize,
                      height: medallionSize,
                      child: CustomPaint(
                        painter: _StudioMedallionPainter(
                          accent: accent,
                          isActive: active,
                          hexShape: widget.item.hexShape,
                        ),
                        child: Center(
                          child: Icon(
                            widget.item.icon,
                            size: iconSize,
                            color: active
                                ? const Color(0xFF07090E)
                                : accent,
                          ),
                        ),
                      ),
                    ),
                    if (widget.item.badgeText != null &&
                        widget.item.badgeText!.trim().isNotEmpty)
                      Positioned(
                        top: -4,
                        right: -8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE11342),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: const Color(0xFF07090E),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            widget.item.badgeText!,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 8.0,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: widget.compact ? 4 : 5),
                SizedBox(
                  height: 13,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.item.label.toUpperCase(),
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: widget.compact ? 9.0 : 9.6,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                        color: active ? accent : const Color(0xFFF5DEB3),
                      ),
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

class _StudioMedallionPainter extends CustomPainter {
  const _StudioMedallionPainter({
    required this.accent,
    required this.isActive,
    required this.hexShape,
  });

  final Color accent;
  final bool isActive;
  final bool hexShape;

  Path _buildHexPath(Size size, double inset) {
    final double cx = size.width * 0.5;
    final double cy = size.height * 0.5;
    final double r = math.max(4.0, (math.min(size.width, size.height) * 0.5) - inset);
    final Path path = Path();
    for (int i = 0; i < 6; i++) {
      final double angle = (math.pi / 3.0) * i - (math.pi / 2.0);
      final double x = cx + r * math.cos(angle);
      final double y = cy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = Offset.zero & size;
    final Offset center = bounds.center;
    final double radius = math.min(size.width, size.height) * 0.5;

    final Paint fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isActive
            ? <Color>[
                const Color(0xFFFFF1B0),
                accent,
                Color.lerp(accent, const Color(0xFF520002), 0.35) ?? accent,
              ]
            : <Color>[
                const Color(0xFF1A2236),
                const Color(0xFF0B0F1A),
              ],
      ).createShader(bounds);

    final Paint inkBorderPaint = Paint()
      ..color = const Color(0xFF07090E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final Paint rimHighlightPaint = Paint()
      ..color = (isActive ? const Color(0xFFFFF8DC) : accent)
          .withValues(alpha: isActive ? 0.92 : 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;

    if (hexShape) {
      final Path outerHex = _buildHexPath(size, 1.5);
      final Path innerHex = _buildHexPath(size, 3.6);
      canvas.drawPath(outerHex, fillPaint);
      canvas.drawPath(innerHex, rimHighlightPaint);
      canvas.drawPath(outerHex, inkBorderPaint);
    } else {
      canvas.drawCircle(center, radius - 1.5, fillPaint);
      canvas.drawCircle(center, radius - 3.6, rimHighlightPaint);
      canvas.drawCircle(center, radius - 1.5, inkBorderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StudioMedallionPainter oldDelegate) {
    return oldDelegate.accent != accent ||
        oldDelegate.isActive != isActive ||
        oldDelegate.hexShape != hexShape;
  }
}
