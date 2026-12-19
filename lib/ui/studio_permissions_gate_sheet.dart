import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/studio_permissions_service.dart';

/// Midnight Premiere & 24K Gold Upfront Studio Permissions Gate Sheet.
///
/// Shown at cold app startup (once per cold boot if any permission is ungranted),
/// right after Login / Sign-Up / Guest sign-in before entering Dashboard or
/// Onboarding, and anytime from Settings -> Studio Permissions.
class StudioPermissionsGateSheet extends StatefulWidget {
  final String contextHeadline;

  const StudioPermissionsGateSheet({
    super.key,
    this.contextHeadline = 'STUDIO ACCESS & PERMISSIONS',
  });

  /// Checks permissions first and opens the clearance modal ONLY when needed
  /// (or unconditionally when [forceShow] is true, such as from Settings).
  static Future<StudioPermissionsSnapshot> showIfNeeded(
    BuildContext context, {
    bool isStartupTrigger = false,
    bool forceShow = false,
    String contextHeadline = 'STUDIO ACCESS & PERMISSIONS',
  }) async {
    final service = StudioPermissionsService.instance;
    if (service.isGateSheetOpen) {
      return service.latestSnapshot ?? await service.checkAllPermissions();
    }
    if (isStartupTrigger && service.hasPromptedStartupThisColdBoot) {
      return service.latestSnapshot ?? await service.checkAllPermissions();
    }

    final snapshot = await service.checkAllPermissions();
    if (!forceShow && !snapshot.hasAnyUngranted) {
      if (isStartupTrigger) {
        service.markStartupPromptedThisColdBoot();
      }
      return snapshot;
    }

    if (isStartupTrigger) {
      service.markStartupPromptedThisColdBoot();
    }
    if (!context.mounted) return snapshot;

    service.setGateSheetOpen(true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: const Color(0xCC030408),
        builder: (_) => StudioPermissionsGateSheet(
          contextHeadline: contextHeadline,
        ),
      );
    } catch (e) {
      debugPrint('StudioPermissionsGateSheet show notice: $e');
    } finally {
      service.setGateSheetOpen(false);
    }

    return service.latestSnapshot ?? await service.checkAllPermissions();
  }

  @override
  State<StudioPermissionsGateSheet> createState() =>
      _StudioPermissionsGateSheetState();
}

class _StudioPermissionsGateSheetState extends State<StudioPermissionsGateSheet>
    with WidgetsBindingObserver {
  final StudioPermissionsService _service = StudioPermissionsService.instance;
  StudioPermissionsSnapshot? _snapshot;
  bool _showCoreDeniedWarning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _snapshot = _service.latestSnapshot;
    _service.addListener(_onServiceUpdated);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onServiceUpdated);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Auto-recheck permissions immediately after returning from OS Device Settings
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
    }
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    setState(() {
      _snapshot = _service.latestSnapshot;
    });
  }

  Future<void> _refresh() async {
    final snap = await _service.checkAllPermissions();
    if (!mounted) return;
    setState(() {
      _snapshot = snap;
      if (snap.allCoreGranted) {
        _showCoreDeniedWarning = false;
      }
    });
  }

  Future<void> _handleGrantAll() async {
    HapticFeedback.mediumImpact();
    final snap = await _service.requestAllPermissions();
    if (!mounted) return;
    setState(() {
      _snapshot = snap;
      if (snap.allCoreGranted) {
        _showCoreDeniedWarning = false;
      }
    });
    if (snap.allGranted) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _handleOpenSettings() async {
    HapticFeedback.lightImpact();
    await _service.openDeviceSettings();
  }

  void _handleContinueForNow() {
    HapticFeedback.selectionClick();
    final snap = _snapshot;
    if (snap != null && !snap.allCoreGranted && !_showCoreDeniedWarning) {
      setState(() {
        _showCoreDeniedWarning = true;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  IconData _iconForKind(StudioPermissionKind kind) {
    switch (kind) {
      case StudioPermissionKind.camera:
        return Icons.videocam_rounded;
      case StudioPermissionKind.microphone:
        return Icons.mic_rounded;
      case StudioPermissionKind.mediaLibrary:
        return Icons.perm_media_rounded;
      case StudioPermissionKind.notifications:
        return Icons.notifications_active_rounded;
      case StudioPermissionKind.bluetoothAudio:
        return Icons.bluetooth_audio_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    final items = snap?.applicableItems ?? const <StudioPermissionItem>[];
    final bool allGranted = snap?.allGranted ?? false;
    final bool hasPermanentlyDenied = snap?.hasAnyPermanentlyDenied ?? false;
    final bool isBusy = _service.isRequesting || _service.isChecking;
    final double maxSheetH = MediaQuery.sizeOf(context).height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxSheetH),
      decoration: const BoxDecoration(
        color: Color(0xFF07090E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(color: Color(0xFFFFD700), width: 2.0),
          left: BorderSide(color: Color(0x55FFD700), width: 1.0),
          right: BorderSide(color: Color(0x55FFD700), width: 1.0),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 46,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: const Color(0x66FFD700),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: <Color>[Color(0xFF520002), Color(0xFFE11342)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFFFD700),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.verified_user_rounded,
                    color: Color(0xFFFFD700),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.contextHeadline,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                          color: Color(0xFFFFD700),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        allGranted
                            ? 'All studio hardware & media clearances are locked in!'
                            : 'Unlock camera, studio mic, media saves & alerts upfront so your first live take rolls seamlessly.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: Color(0xFFCBD5E1),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFFFFD700)),
                ),
              )
            else
              ...items.map((item) => _buildPermissionRow(item, isBusy)),
            if (_showCoreDeniedWarning && !(snap?.allCoreGranted ?? true)) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0x33F59E0B),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF59E0B),
                    width: 1.4,
                  ),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFF59E0B),
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Camera & Microphone are still off. You can browse menus now, but live Soundstage takes and AI Judging require both. Tap "Continue for Now" again to proceed anyway.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFDE68A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: allGranted
                      ? const Color(0xFF10B981)
                      : const Color(0xFFFFD700),
                  foregroundColor: const Color(0xFF07090E),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                onPressed: isBusy
                    ? null
                    : (allGranted
                        ? () => Navigator.of(context).pop()
                        : _handleGrantAll),
                icon: Icon(
                  allGranted
                      ? Icons.check_circle_rounded
                      : Icons.bolt_rounded,
                  size: 20,
                ),
                label: Text(
                  isBusy
                      ? 'CHECKING STUDIO CLEARANCES...'
                      : (allGranted
                          ? 'ALL CLEAR — ENTER STUDIO'
                          : 'GRANT ALL STUDIO PERMISSIONS'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
            if (hasPermanentlyDenied && !kIsWeb) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0CB6D4),
                    side: const BorderSide(
                      color: Color(0xFF0CB6D4),
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _handleOpenSettings,
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: const Text(
                    'OPEN DEVICE SETTINGS',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
            if (!allGranted) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _handleContinueForNow,
                  child: Text(
                    _showCoreDeniedWarning
                        ? 'Continue for Now Anyway'
                        : 'Continue for Now',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionRow(StudioPermissionItem item, bool isBusy) {
    final Color statusColor;
    final String statusLabel;
    switch (item.state) {
      case StudioPermissionState.granted:
        statusColor = const Color(0xFF10B981);
        statusLabel = '✅ GRANTED';
        break;
      case StudioPermissionState.permanentlyDenied:
        statusColor = const Color(0xFFE11342);
        statusLabel = '🔒 SETTINGS REQUIRED';
        break;
      case StudioPermissionState.needed:
        statusColor = const Color(0xFFF59E0B);
        statusLabel = '⚡ NEEDED';
        break;
      case StudioPermissionState.notApplicable:
        statusColor = const Color(0xFF64748B);
        statusLabel = 'OPTIONAL';
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: isBusy || item.isGranted
              ? null
              : () {
                  if (item.isPermanentlyDenied && !kIsWeb) {
                    unawaited(_handleOpenSettings());
                  } else {
                    unawaited(_service.requestSinglePermission(item.kind));
                  }
                },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1422),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: item.isGranted
                    ? const Color(0x5510B981)
                    : (item.isPermanentlyDenied
                        ? const Color(0x88E11342)
                        : const Color(0x44FFD700)),
                width: 1.2,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Icon(
                    _iconForKind(item.kind),
                    color: statusColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: statusColor.withValues(alpha: 0.65),
                              ),
                            ),
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.subtitle,
                        style: const TextStyle(
                          fontSize: 11.8,
                          height: 1.32,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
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
