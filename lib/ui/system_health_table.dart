import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/system_health_service.dart';

/// Minimalist Glowing System Status LED Pill for the Dashboard Top Bar.
///
/// - Collapsed by default: displays ONLY a pulsing circular status LED
///   (`#00FF88` at 100%, `#FFD60A` at 75–99%, `#FF2A55` at <75%) + compact `%` badge.
/// - Auto-refreshes every 48 seconds via [SystemHealthService].
/// - Tapping the LED smoothly opens the collapsible telemetry drawer (`250ms` ease-out)
///   and starts a 5-second inactivity auto-fade/collapse timer.
/// - Tapping anywhere inside the revealed telemetry panel resets the 5s timer;
///   tapping the LED again collapses it immediately.
class SystemStatusLedIndicator extends StatefulWidget {
  final bool showFullPanel;
  final VoidCallback? onToggleExpanded;

  const SystemStatusLedIndicator({
    super.key,
    this.showFullPanel = false,
    this.onToggleExpanded,
  });

  @override
  State<SystemStatusLedIndicator> createState() =>
      _SystemStatusLedIndicatorState();
}

class _SystemStatusLedIndicatorState extends State<SystemStatusLedIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    SystemHealthService.instance.startAutoRefresh();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color _ledColorForPercent(int pct) {
    if (pct >= 100) return const Color(0xFF00FF88);
    if (pct >= 75) return const Color(0xFFFFD60A);
    return const Color(0xFFFF2A55);
  }

  @override
  Widget build(BuildContext context) {
    final health = SystemHealthService.instance;
    return ListenableBuilder(
      listenable: health,
      builder: (context, _) {
        final int pct = health.healthPercent.clamp(0, 100).toInt();
        final Color ledColor = _ledColorForPercent(pct);

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onToggleExpanded?.call();
            },
            borderRadius: BorderRadius.circular(999),
            child: Container(
              constraints: const BoxConstraints(minHeight: 34, minWidth: 56),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xEB0B0F1A),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: widget.showFullPanel
                      ? ledColor
                      : ledColor.withValues(alpha: 0.65),
                  width: widget.showFullPanel ? 1.6 : 1.2,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: ledColor.withValues(alpha: 0.28),
                    blurRadius: 10,
                    spreadRadius: 0.5,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      final double glow = 4.0 + (_pulseController.value * 6.0);
                      return Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ledColor,
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: ledColor.withValues(alpha: 0.9),
                              blurRadius: glow,
                              spreadRadius: 1.2,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$pct%',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: ledColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Live System Status Telemetry Table & Collapsible 5-Second Auto-Fade Bar.
///
/// - When `compact == true` (Dashboard mode): collapsed by default (`opacity: 0.0`,
///   zero height) until the user taps the LED light, then reveals smoothly (`250ms`
///   ease-out) and automatically fades/collapses after 5 seconds of inactivity.
/// - When `compact == false` (Founder Tech Dashboard / Diagnostics): renders the
///   full subsystem breakdown table with manual refresh.
class SystemHealthTable extends StatefulWidget {
  final bool compact;
  final bool initiallyExpanded;

  const SystemHealthTable({
    super.key,
    this.compact = false,
    this.initiallyExpanded = false,
  });

  @override
  State<SystemHealthTable> createState() => _SystemHealthTableState();
}

class _SystemHealthTableState extends State<SystemHealthTable> {
  static const Duration _kAutoCollapseDuration = Duration(seconds: 5);

  bool _isExpanded = false;
  Timer? _autoFadeTimer;
  OverlayEntry? _compactOverlayEntry;
  final GlobalKey _ledAnchorKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _isExpanded = !widget.compact || widget.initiallyExpanded;
    SystemHealthService.instance.startAutoRefresh();
    if (widget.compact && _isExpanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showDockedCompactOverlay();
        _resetAutoFadeTimer();
      });
    }
  }

  @override
  void dispose() {
    _autoFadeTimer?.cancel();
    _autoFadeTimer = null;
    _removeDockedCompactOverlay();
    super.dispose();
  }

  void _removeDockedCompactOverlay() {
    final entry = _compactOverlayEntry;
    _compactOverlayEntry = null;
    try {
      entry?.remove();
    } catch (_) {}
  }

  void _showDockedCompactOverlay() {
    if (!widget.compact || !mounted) return;
    _removeDockedCompactOverlay();
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    double topDockOffset = MediaQuery.paddingOf(context).top + 56.0;
    try {
      final RenderBox? box =
          _ledAnchorKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final Offset bottomLeft = box.localToGlobal(Offset(0, box.size.height));
        topDockOffset = bottomLeft.dy + 8.0;
      }
    } catch (_) {}

    final OverlayEntry entry = OverlayEntry(
      builder: (overlayContext) {
        final health = SystemHealthService.instance;
        return Positioned(
          top: topDockOffset,
          left: 0,
          right: 0,
          child: SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Material(
                type: MaterialType.transparency,
                child: ListenableBuilder(
                  listenable: health,
                  builder: (context, _) {
                    final int pct = health.healthPercent.clamp(0, 100).toInt();
                    final Color statusColor = _ledColorForPercent(pct);
                    return GestureDetector(
                      onTap: _resetAutoFadeTimer,
                      child: _buildTelemetryCard(
                        health: health,
                        pct: pct,
                        statusColor: statusColor,
                        compactMode: true,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
    _compactOverlayEntry = entry;
    overlay.insert(entry);
  }

  void _toggleCompactPanel() {
    if (_isExpanded) {
      _collapseImmediately();
    } else {
      setState(() => _isExpanded = true);
      _showDockedCompactOverlay();
      _resetAutoFadeTimer();
    }
  }

  void _resetAutoFadeTimer() {
    if (!widget.compact) return;
    _autoFadeTimer?.cancel();
    _autoFadeTimer = Timer(_kAutoCollapseDuration, () {
      _collapseImmediately();
    });
  }

  void _collapseImmediately() {
    _autoFadeTimer?.cancel();
    _autoFadeTimer = null;
    _removeDockedCompactOverlay();
    if (!mounted) return;
    setState(() => _isExpanded = false);
  }

  Color _ledColorForPercent(int pct) {
    if (pct >= 100) return const Color(0xFF00FF88);
    if (pct >= 75) return const Color(0xFFFFD60A);
    return const Color(0xFFFF2A55);
  }

  Color _colorForState(SystemServiceHealthState state) {
    switch (state) {
      case SystemServiceHealthState.healthy:
        return const Color(0xFF00FF88);
      case SystemServiceHealthState.degraded:
        return const Color(0xFFFFD60A);
      case SystemServiceHealthState.down:
        return const Color(0xFFFF2A55);
    }
  }

  String _badgeForState(SystemServiceHealthState state) {
    switch (state) {
      case SystemServiceHealthState.healthy:
        return 'OK';
      case SystemServiceHealthState.degraded:
        return 'WARN';
      case SystemServiceHealthState.down:
        return 'DOWN';
    }
  }

  @override
  Widget build(BuildContext context) {
    final health = SystemHealthService.instance;
    return ListenableBuilder(
      listenable: health,
      builder: (context, _) {
        final int pct = health.healthPercent.clamp(0, 100).toInt();
        final Color statusColor = _ledColorForPercent(pct);

        if (widget.compact) {
          return KeyedSubtree(
            key: _ledAnchorKey,
            child: SystemStatusLedIndicator(
              showFullPanel: _isExpanded,
              onToggleExpanded: _toggleCompactPanel,
            ),
          );
        }

        return _buildTelemetryCard(
          health: health,
          pct: pct,
          statusColor: statusColor,
          compactMode: false,
        );
      },
    );
  }

  Widget _buildTelemetryCard({
    required SystemHealthService health,
    required int pct,
    required Color statusColor,
    required bool compactMode,
  }) {
    final checks = health.checks;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xF20B0F1A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.72),
          width: 1.4,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: statusColor.withValues(alpha: 0.16),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor,
                  boxShadow: <BoxShadow>[
                    BoxShadow(color: statusColor, blurRadius: 8),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'STUDIO TELEMETRY · ${pct >= 100 ? "100% ONLINE" : health.statusLabel} · AUTO 48s',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: statusColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _resetAutoFadeTimer();
                  unawaited(health.refreshHealthChecks());
                },
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.refresh_rounded,
                    color: Color(0xFF0CB6D4),
                    size: 16,
                  ),
                ),
              ),
              if (compactMode)
                InkWell(
                  onTap: _collapseImmediately,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: checks.map((item) {
              final c = _colorForState(item.state);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF07090E),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.withValues(alpha: 0.55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${item.shortCode}: ${_badgeForState(item.state)}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: c,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          if (!compactMode) ...[
            const SizedBox(height: 10),
            for (final item in checks)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.label,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF5DEB3),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        item.detail,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                    Text(
                      '${item.score}/${item.maxScore}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: _colorForState(item.state),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
