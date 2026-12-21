import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../platform/cross_platform_runtime.dart';
import 'studio_permissions_stub.dart'
    if (dart.library.js_interop) 'studio_permissions_web.dart'
    as web_perms;

enum StudioPermissionKind {
  camera,
  microphone,
  mediaLibrary,
  notifications,
  bluetoothAudio,
}

enum StudioPermissionState {
  granted,
  needed,
  permanentlyDenied,
  notApplicable,
}

class StudioPermissionItem {
  final StudioPermissionKind kind;
  final String title;
  final String subtitle;
  final bool isCoreRequired;
  final StudioPermissionState state;

  const StudioPermissionItem({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.isCoreRequired,
    required this.state,
  });

  bool get isGranted => state == StudioPermissionState.granted;
  bool get isPermanentlyDenied =>
      state == StudioPermissionState.permanentlyDenied;
  bool get isApplicable => state != StudioPermissionState.notApplicable;
}

class StudioPermissionsSnapshot {
  final List<StudioPermissionItem> items;
  final DateTime checkedAt;

  const StudioPermissionsSnapshot({
    required this.items,
    required this.checkedAt,
  });

  List<StudioPermissionItem> get applicableItems =>
      items.where((i) => i.isApplicable).toList(growable: false);

  int get applicableCount => applicableItems.length;

  int get grantedCount =>
      applicableItems.where((i) => i.isGranted).length;

  bool get allGranted =>
      applicableItems.every((i) => i.isGranted);

  bool get hasAnyUngranted => !allGranted;

  bool get hasAnyPermanentlyDenied =>
      applicableItems.any((i) => i.isPermanentlyDenied);

  bool get cameraGranted => _stateFor(StudioPermissionKind.camera) ==
      StudioPermissionState.granted;

  bool get microphoneGranted => _stateFor(StudioPermissionKind.microphone) ==
      StudioPermissionState.granted;

  bool get allCoreGranted => cameraGranted && microphoneGranted;

  StudioPermissionState _stateFor(StudioPermissionKind kind) {
    for (final item in items) {
      if (item.kind == kind) return item.state;
    }
    return StudioPermissionState.notApplicable;
  }
}

/// Centralized Upfront Studio Permissions Service for "ACT LIKE IT™".
///
/// Handles Android (SDK 24–36+), iOS 15.5+, and Web/PWA via `package:web` +
/// `dart:js_interop`. Requests Camera, Microphone, Media Library (Photos/Videos
/// on Android 13+/iOS, Storage on Android <= 12), Notifications, and Bluetooth
/// Audio (Android 12+) cleanly in one flow.
class StudioPermissionsService extends ChangeNotifier {
  StudioPermissionsService._();

  static final StudioPermissionsService instance = StudioPermissionsService._();

  StudioPermissionsSnapshot? _latestSnapshot;
  int? _cachedAndroidSdkInt;
  bool _isChecking = false;
  bool _isRequesting = false;
  bool _hasPromptedStartupThisColdBoot = false;
  bool _isGateSheetOpen = false;

  StudioPermissionsSnapshot? get latestSnapshot => _latestSnapshot;
  bool get isChecking => _isChecking;
  bool get isRequesting => _isRequesting;
  bool get hasPromptedStartupThisColdBoot => _hasPromptedStartupThisColdBoot;
  bool get isGateSheetOpen => _isGateSheetOpen;

  void markStartupPromptedThisColdBoot() {
    _hasPromptedStartupThisColdBoot = true;
  }

  void setGateSheetOpen(bool open) {
    _isGateSheetOpen = open;
  }

  Future<int> _resolveAndroidSdkInt() async {
    if (_cachedAndroidSdkInt != null) return _cachedAndroidSdkInt!;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _cachedAndroidSdkInt = 0;
      return 0;
    }
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      _cachedAndroidSdkInt = info.version.sdkInt;
      return _cachedAndroidSdkInt!;
    } catch (_) {
      _cachedAndroidSdkInt = 33;
      return 33;
    }
  }

  StudioPermissionState _mapPermissionStatus(PermissionStatus status) {
    if (status.isGranted || status.isLimited || status.isProvisional) {
      return StudioPermissionState.granted;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return StudioPermissionState.permanentlyDenied;
    }
    return StudioPermissionState.needed;
  }

  StudioPermissionState _combineStates(List<PermissionStatus> statuses) {
    if (statuses.isEmpty) return StudioPermissionState.notApplicable;
    if (statuses.every((s) => s.isGranted || s.isLimited || s.isProvisional)) {
      return StudioPermissionState.granted;
    }
    if (statuses.any((s) => s.isPermanentlyDenied || s.isRestricted)) {
      return StudioPermissionState.permanentlyDenied;
    }
    return StudioPermissionState.needed;
  }

  /// Checks all platform-relevant permissions without triggering OS popups.
  Future<StudioPermissionsSnapshot> checkAllPermissions() async {
    _isChecking = true;
    notifyListeners();
    try {
      if (kIsWeb) {
        final webStatus = await web_perms.checkWebStudioPermissions();
        final snapshot = StudioPermissionsSnapshot(
          checkedAt: DateTime.now().toUtc(),
          items: <StudioPermissionItem>[
            StudioPermissionItem(
              kind: StudioPermissionKind.camera,
              title: 'Camera Access',
              subtitle:
                  'Live Soundstage takes, 3D facial calibration, and on-camera acting verdicts.',
              isCoreRequired: true,
              state: webStatus.cameraGranted
                  ? StudioPermissionState.granted
                  : (webStatus.cameraDeniedPermanently
                      ? StudioPermissionState.permanentlyDenied
                      : StudioPermissionState.needed),
            ),
            StudioPermissionItem(
              kind: StudioPermissionKind.microphone,
              title: 'Microphone Access',
              subtitle:
                  'Live dialogue capture, vocal calibration, and voice-synced teleprompter.',
              isCoreRequired: true,
              state: webStatus.microphoneGranted
                  ? StudioPermissionState.granted
                  : (webStatus.microphoneDeniedPermanently
                      ? StudioPermissionState.permanentlyDenied
                      : StudioPermissionState.needed),
            ),
            StudioPermissionItem(
              kind: StudioPermissionKind.notifications,
              title: 'Stage Call Notifications',
              subtitle:
                  'Instant alerts for multiplayer room invites and your turn on stage.',
              isCoreRequired: false,
              state: !webStatus.notificationsSupported
                  ? StudioPermissionState.notApplicable
                  : (webStatus.notificationsGranted
                      ? StudioPermissionState.granted
                      : StudioPermissionState.needed),
            ),
          ],
        );
        _latestSnapshot = snapshot;
        return snapshot;
      }

      if (CrossPlatformRuntime.isNativeDesktop) {
        final snapshot = StudioPermissionsSnapshot(
          checkedAt: DateTime.now().toUtc(),
          items: const <StudioPermissionItem>[
            StudioPermissionItem(
              kind: StudioPermissionKind.camera,
              title: 'Camera Access',
              subtitle: 'Live Soundstage filming and facial micro-expressions.',
              isCoreRequired: true,
              state: StudioPermissionState.granted,
            ),
            StudioPermissionItem(
              kind: StudioPermissionKind.microphone,
              title: 'Microphone Access',
              subtitle: 'Live dialogue capture and vocal calibration.',
              isCoreRequired: true,
              state: StudioPermissionState.granted,
            ),
          ],
        );
        _latestSnapshot = snapshot;
        return snapshot;
      }

      final bool isAndroid = defaultTargetPlatform == TargetPlatform.android;
      final bool isIos = defaultTargetPlatform == TargetPlatform.iOS;
      final int androidSdk = isAndroid ? await _resolveAndroidSdkInt() : 0;

      final PermissionStatus camStatus = await Permission.camera.status;
      final PermissionStatus micStatus = await Permission.microphone.status;

      StudioPermissionState mediaState = StudioPermissionState.notApplicable;
      if (isAndroid) {
        if (androidSdk >= 33) {
          final PermissionStatus photosStatus = await Permission.photos.status;
          final PermissionStatus videosStatus = await Permission.videos.status;
          mediaState = _combineStates(<PermissionStatus>[
            photosStatus,
            videosStatus,
          ]);
        } else {
          final PermissionStatus storageStatus =
              await Permission.storage.status;
          mediaState = _mapPermissionStatus(storageStatus);
        }
      } else if (isIos) {
        final PermissionStatus photosStatus = await Permission.photos.status;
        mediaState = _mapPermissionStatus(photosStatus);
      }

      StudioPermissionState notifState = StudioPermissionState.notApplicable;
      if ((isAndroid && androidSdk >= 33) || isIos) {
        final PermissionStatus notifStatus =
            await Permission.notification.status;
        notifState = _mapPermissionStatus(notifStatus);
      } else if (isAndroid) {
        notifState = StudioPermissionState.granted;
      }

      StudioPermissionState btState = StudioPermissionState.notApplicable;
      if (isAndroid && androidSdk >= 31) {
        final PermissionStatus btStatus =
            await Permission.bluetoothConnect.status;
        btState = _mapPermissionStatus(btStatus);
      }

      final snapshot = StudioPermissionsSnapshot(
        checkedAt: DateTime.now().toUtc(),
        items: <StudioPermissionItem>[
          StudioPermissionItem(
            kind: StudioPermissionKind.camera,
            title: 'Camera Access',
            subtitle:
                'Live Soundstage filming, 3D facial calibration, and on-camera acting verdicts.',
            isCoreRequired: true,
            state: _mapPermissionStatus(camStatus),
          ),
          StudioPermissionItem(
            kind: StudioPermissionKind.microphone,
            title: 'Microphone Access',
            subtitle:
                'Live dialogue capture, forensic vocal calibration, and voice-synced teleprompter.',
            isCoreRequired: true,
            state: _mapPermissionStatus(micStatus),
          ),
          StudioPermissionItem(
            kind: StudioPermissionKind.mediaLibrary,
            title: 'Photos & Video Library',
            subtitle:
                'Save Premiere Reels, Verdict Scorecards, and Cutting Room clips to your device.',
            isCoreRequired: false,
            state: mediaState,
          ),
          StudioPermissionItem(
            kind: StudioPermissionKind.notifications,
            title: 'Stage Call Notifications',
            subtitle:
                'Receive multiplayer room invites, Daily Cattle Call alerts, and turn cues.',
            isCoreRequired: false,
            state: notifState,
          ),
          StudioPermissionItem(
            kind: StudioPermissionKind.bluetoothAudio,
            title: 'Bluetooth Wireless Audio',
            subtitle:
                'Seamless wireless earbuds & studio mic routing during Soundstage takes.',
            isCoreRequired: false,
            state: btState,
          ),
        ],
      );
      _latestSnapshot = snapshot;
      return snapshot;
    } catch (e) {
      debugPrint('StudioPermissionsService.checkAllPermissions notice: $e');
      final fallback = _latestSnapshot ??
          StudioPermissionsSnapshot(
            checkedAt: DateTime.now().toUtc(),
            items: const <StudioPermissionItem>[],
          );
      return fallback;
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  /// Requests every ungranted platform permission upfront in a single clean flow.
  Future<StudioPermissionsSnapshot> requestAllPermissions() async {
    if (_isRequesting) {
      return _latestSnapshot ?? await checkAllPermissions();
    }
    _isRequesting = true;
    notifyListeners();
    try {
      if (kIsWeb) {
        final webStatus = await web_perms.requestWebStudioPermissions();
        final snapshot = StudioPermissionsSnapshot(
          checkedAt: DateTime.now().toUtc(),
          items: <StudioPermissionItem>[
            StudioPermissionItem(
              kind: StudioPermissionKind.camera,
              title: 'Camera Access',
              subtitle:
                  'Live Soundstage takes, 3D facial calibration, and on-camera acting verdicts.',
              isCoreRequired: true,
              state: webStatus.cameraGranted
                  ? StudioPermissionState.granted
                  : (webStatus.cameraDeniedPermanently
                      ? StudioPermissionState.permanentlyDenied
                      : StudioPermissionState.needed),
            ),
            StudioPermissionItem(
              kind: StudioPermissionKind.microphone,
              title: 'Microphone Access',
              subtitle:
                  'Live dialogue capture, vocal calibration, and voice-synced teleprompter.',
              isCoreRequired: true,
              state: webStatus.microphoneGranted
                  ? StudioPermissionState.granted
                  : (webStatus.microphoneDeniedPermanently
                      ? StudioPermissionState.permanentlyDenied
                      : StudioPermissionState.needed),
            ),
            StudioPermissionItem(
              kind: StudioPermissionKind.notifications,
              title: 'Stage Call Notifications',
              subtitle:
                  'Instant alerts for multiplayer room invites and your turn on stage.',
              isCoreRequired: false,
              state: !webStatus.notificationsSupported
                  ? StudioPermissionState.notApplicable
                  : (webStatus.notificationsGranted
                      ? StudioPermissionState.granted
                      : StudioPermissionState.needed),
            ),
          ],
        );
        _latestSnapshot = snapshot;
        return snapshot;
      }

      if (CrossPlatformRuntime.isNativeDesktop) {
        return await checkAllPermissions();
      }

      final bool isAndroid = defaultTargetPlatform == TargetPlatform.android;
      final bool isIos = defaultTargetPlatform == TargetPlatform.iOS;
      final int androidSdk = isAndroid ? await _resolveAndroidSdkInt() : 0;

      final List<Permission> toRequest = <Permission>[
        Permission.camera,
        Permission.microphone,
      ];
      if (isAndroid) {
        if (androidSdk >= 33) {
          toRequest.add(Permission.photos);
          toRequest.add(Permission.videos);
          toRequest.add(Permission.notification);
        } else {
          toRequest.add(Permission.storage);
        }
        if (androidSdk >= 31) {
          toRequest.add(Permission.bluetoothConnect);
        }
      } else if (isIos) {
        toRequest.add(Permission.photos);
        toRequest.add(Permission.notification);
      }

      try {
        await toRequest.request();
      } catch (e) {
        debugPrint('StudioPermissionsService batch request notice: $e');
        for (final perm in toRequest) {
          try {
            await perm.request();
          } catch (_) {}
        }
      }

      return await checkAllPermissions();
    } finally {
      _isRequesting = false;
      notifyListeners();
    }
  }

  /// Requests an individual permission when tapped in the clearance sheet.
  Future<StudioPermissionsSnapshot> requestSinglePermission(
    StudioPermissionKind kind,
  ) async {
    if (_isRequesting) {
      return _latestSnapshot ?? await checkAllPermissions();
    }
    if (kIsWeb) {
      return await requestAllPermissions();
    }
    _isRequesting = true;
    notifyListeners();
    try {
      final bool isAndroid = defaultTargetPlatform == TargetPlatform.android;
      final int androidSdk = isAndroid ? await _resolveAndroidSdkInt() : 0;
      switch (kind) {
        case StudioPermissionKind.camera:
          await Permission.camera.request();
          break;
        case StudioPermissionKind.microphone:
          await Permission.microphone.request();
          break;
        case StudioPermissionKind.mediaLibrary:
          if (isAndroid && androidSdk >= 33) {
            await <Permission>[Permission.photos, Permission.videos].request();
          } else if (isAndroid) {
            await Permission.storage.request();
          } else {
            await Permission.photos.request();
          }
          break;
        case StudioPermissionKind.notifications:
          await Permission.notification.request();
          break;
        case StudioPermissionKind.bluetoothAudio:
          if (isAndroid && androidSdk >= 31) {
            await Permission.bluetoothConnect.request();
          }
          break;
      }
      return await checkAllPermissions();
    } catch (_) {
      return await checkAllPermissions();
    } finally {
      _isRequesting = false;
      notifyListeners();
    }
  }

  /// Opens native Android/iOS OS app settings so permanently denied permissions
  /// can be re-enabled by the user.
  Future<bool> openDeviceSettings() async {
    if (kIsWeb) return false;
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }
}
