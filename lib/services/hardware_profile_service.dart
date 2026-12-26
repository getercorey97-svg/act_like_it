import 'dart:async';
import 'package:camera/camera.dart' as hw_cam;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Performance tiers auto-detected by [HardwareProfileService] and optionally
/// overridden in Studio Settings (`AUTO | ULTRA | BALANCED | SAVER`).
enum HardwarePerformanceTier {
  ultra,
  balanced,
  saver,
}

/// Alias preserved for settings UI and cross-screen callers referencing
/// [HardwareCapabilityTier].
typedef HardwareCapabilityTier = HardwarePerformanceTier;

extension HardwarePerformanceTierLabel on HardwarePerformanceTier {
  String get label {
    switch (this) {
      case HardwarePerformanceTier.ultra:
        return 'ULTRA';
      case HardwarePerformanceTier.balanced:
        return 'BALANCED';
      case HardwarePerformanceTier.saver:
        return 'SAVER';
    }
  }
}

/// User-selectable preference persisted across sessions.
enum HardwareProfileOverride {
  auto,
  ultra,
  balanced,
  saver,
}

/// Responsive layout classes for phones, foldables/tablets, and Samsung DeX / Desktop.
enum StudioLayoutClass {
  compactPhone,
  tabletOrFoldable,
  wideDesktopOrDeX,
}

/// Singleton hardware capability profiler (`lib/services/hardware_profile_service.dart`).
///
/// Automatically detects device class (Android SDK / flagship SoC, iOS model,
/// Desktop/PWA browser, screen metrics, camera availability) and tunes:
/// - Camera capture resolution (`1080p` / `720p` / `480p`)
/// - Facial telemetry throttle (`180ms` / `250ms` / `350ms`)
/// - Simultaneous looping dashboard/story video card budget (`3` / `2` / `1`)
/// - Haptics capability & clean audio focus preference
class HardwareProfileService extends ChangeNotifier {
  HardwareProfileService._internal();
  static final HardwareProfileService instance =
      HardwareProfileService._internal();

  static const String _prefsOverrideKey = 'act_like_it_hardware_tier_override_v1';

  bool _initialized = false;
  bool _isProbing = false;

  HardwarePerformanceTier _detectedTier = HardwarePerformanceTier.balanced;
  HardwareProfileOverride _overrideMode = HardwareProfileOverride.auto;

  String _deviceModelLabel = 'Detecting Studio Hardware...';
  String _osLabel = 'Unknown OS';
  int _androidSdkInt = 0;
  bool _hasFrontCamera = true;
  bool _supportsHaptics = !kIsWeb;
  bool _lowMemoryMode = false;

  bool get initialized => _initialized;
  HardwarePerformanceTier get detectedTier => _detectedTier;
  HardwareProfileOverride get overrideMode => _overrideMode;
  String get deviceModelLabel => _deviceModelLabel;
  String get osLabel => _osLabel;
  int get androidSdkInt => _androidSdkInt;
  bool get hasFrontCamera => _hasFrontCamera;
  bool get supportsHaptics => _supportsHaptics;
  bool get lowMemoryMode => _lowMemoryMode;

  /// Effective tier after applying any manual Settings override.
  HardwarePerformanceTier get effectiveTier {
    switch (_overrideMode) {
      case HardwareProfileOverride.ultra:
        return HardwarePerformanceTier.ultra;
      case HardwareProfileOverride.balanced:
        return HardwarePerformanceTier.balanced;
      case HardwareProfileOverride.saver:
        return HardwarePerformanceTier.saver;
      case HardwareProfileOverride.auto:
        return _detectedTier;
    }
  }

  /// Convenience alias for [effectiveTier].
  HardwareCapabilityTier get activeTier => effectiveTier;

  /// Nullable manual tier override (`null` represents `AUTO`).
  HardwareCapabilityTier? get userOverride {
    switch (_overrideMode) {
      case HardwareProfileOverride.ultra:
        return HardwarePerformanceTier.ultra;
      case HardwareProfileOverride.balanced:
        return HardwarePerformanceTier.balanced;
      case HardwareProfileOverride.saver:
        return HardwarePerformanceTier.saver;
      case HardwareProfileOverride.auto:
        return null;
    }
  }

  String get effectiveTierLabel {
    switch (effectiveTier) {
      case HardwarePerformanceTier.ultra:
        return 'ULTRA (1080p · 120Hz · 3 Loops)';
      case HardwarePerformanceTier.balanced:
        return 'BALANCED (720p · 60Hz · 2 Loops)';
      case HardwarePerformanceTier.saver:
        return 'SAVER (480p · Eco · 1 Loop)';
    }
  }

  String get shortTierBadge {
    switch (effectiveTier) {
      case HardwarePerformanceTier.ultra:
        return 'ULTRA';
      case HardwarePerformanceTier.balanced:
        return 'BALANCED';
      case HardwarePerformanceTier.saver:
        return 'SAVER';
    }
  }

  /// Camera capture preset matched to the active performance tier.
  hw_cam.ResolutionPreset get cameraResolutionPreset {
    switch (effectiveTier) {
      case HardwarePerformanceTier.ultra:
        return hw_cam.ResolutionPreset.veryHigh;
      case HardwarePerformanceTier.balanced:
        return hw_cam.ResolutionPreset.high;
      case HardwarePerformanceTier.saver:
        return hw_cam.ResolutionPreset.medium;
    }
  }

  String get cameraResolutionLabel {
    switch (effectiveTier) {
      case HardwarePerformanceTier.ultra:
        return '1080p Cinema';
      case HardwarePerformanceTier.balanced:
        return '720p Studio';
      case HardwarePerformanceTier.saver:
        return '480p Saver';
    }
  }

  /// Convenience alias for [cameraResolutionLabel].
  String get cameraPresetLabel => cameraResolutionLabel;

  /// ML Kit / MediaPipe facial telemetry sampling interval in milliseconds.
  int get telemetryThrottleMs {
    switch (effectiveTier) {
      case HardwarePerformanceTier.ultra:
        return 180;
      case HardwarePerformanceTier.balanced:
        return 250;
      case HardwarePerformanceTier.saver:
        return 350;
    }
  }

  /// Maximum simultaneous looping `.mp4` `LivingMediaCard` instances allowed on screen.
  int get maxSimultaneousVideoLoops {
    switch (effectiveTier) {
      case HardwarePerformanceTier.ultra:
        return 3;
      case HardwarePerformanceTier.balanced:
        return 2;
      case HardwarePerformanceTier.saver:
        return 1;
    }
  }

  /// True on flagship QHD+/4K devices (`devicePixelRatio >= 3.0`, e.g., Galaxy S26 Ultra),
  /// Ultra-tier hardware, or Desktop Web where `_4k.mp4` / `_qhd.mp4` hero loops should be
  /// preferred over standard bundled loops.
  bool shouldPreferHighDpiHeroVideo(double devicePixelRatio) {
    if (effectiveTier == HardwarePerformanceTier.saver || _lowMemoryMode) {
      return false;
    }
    if (effectiveTier == HardwarePerformanceTier.ultra) return true;
    if (devicePixelRatio >= 3.0) return true;
    if (kIsWeb && !_lowMemoryMode) return true;
    return false;
  }

  /// Generates ordered high-DPI candidate paths (`_4k.mp4`, `_qhd.mp4`) for a bundled `.mp4`
  /// hero background asset path.
  List<String> candidateHighDpiAssetPaths(String baseAssetPath) {
    if (!baseAssetPath.toLowerCase().endsWith('.mp4')) {
      return const <String>[];
    }
    final String stem = baseAssetPath.substring(0, baseAssetPath.length - 4);
    if (stem.endsWith('_4k') || stem.endsWith('_qhd')) {
      return <String>[baseAssetPath];
    }
    return <String>[
      '${stem}_4k.mp4',
      '${stem}_qhd.mp4',
    ];
  }

  /// Classifies current viewport width into Phone (`<640`), Foldable/Tablet (`640-1099`),
  /// or Samsung DeX / Desktop (`>=1100`).
  StudioLayoutClass layoutClassForWidth(double logicalWidth) {
    if (logicalWidth >= 1100.0) {
      return StudioLayoutClass.wideDesktopOrDeX;
    }
    if (logicalWidth >= 640.0) {
      return StudioLayoutClass.tabletOrFoldable;
    }
    return StudioLayoutClass.compactPhone;
  }

  /// Responsive dashboard grid column count for the 7 animated cards.
  int dashboardGridColumnsForWidth(double logicalWidth) {
    if (logicalWidth >= 1100.0) return 3;
    if (logicalWidth >= 640.0) return 2;
    return 1;
  }

  /// Initializes hardware detection once (safe across Android, iOS, and Web/PWA).
  Future<void> ensureInitialized() async {
    if (_initialized || _isProbing) return;
    _isProbing = true;
    try {
      await _loadPersistedOverride();
      await _probeDeviceInfo();
      await _probeCameraCapabilitiesSafe();
      _initialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint('HardwareProfileService init fallback: $e');
      _initialized = true;
      notifyListeners();
    } finally {
      _isProbing = false;
    }
  }

  Future<void> setOverrideMode(HardwareProfileOverride mode) async {
    if (_overrideMode == mode) return;
    _overrideMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsOverrideKey, mode.name);
    } catch (_) {}
  }

  /// Nullable tier override helper (`null` switches back to `AUTO`).
  Future<void> setUserOverride(HardwareCapabilityTier? tier) {
    if (tier == null) {
      return setOverrideMode(HardwareProfileOverride.auto);
    }
    switch (tier) {
      case HardwarePerformanceTier.ultra:
        return setOverrideMode(HardwareProfileOverride.ultra);
      case HardwarePerformanceTier.balanced:
        return setOverrideMode(HardwareProfileOverride.balanced);
      case HardwarePerformanceTier.saver:
        return setOverrideMode(HardwareProfileOverride.saver);
    }
  }

  Future<void> _loadPersistedOverride() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsOverrideKey);
      if (saved != null && saved.isNotEmpty) {
        for (final value in HardwareProfileOverride.values) {
          if (value.name == saved) {
            _overrideMode = value;
            break;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _probeDeviceInfo() async {
    final plugin = DeviceInfoPlugin();

    if (kIsWeb) {
      try {
        final webInfo = await plugin.webBrowserInfo;
        final ua = (webInfo.userAgent ?? '').toLowerCase();
        final cores = webInfo.hardwareConcurrency ?? 4;
        final bool isMobileWeb =
            ua.contains('iphone') || ua.contains('ipad') || ua.contains('android');
        final bool isIosSafari =
            (ua.contains('iphone') || ua.contains('ipad')) &&
            ua.contains('safari');

        _deviceModelLabel = isIosSafari
            ? 'iOS Safari PWA (${webInfo.browserName.name})'
            : (isMobileWeb
                ? 'Mobile Web (${webInfo.browserName.name})'
                : 'Desktop Web (${webInfo.browserName.name} · ${cores}C)');
        _osLabel = webInfo.platform ?? 'Web Browser';
        _supportsHaptics = false;

        if (!isMobileWeb && cores >= 8) {
          _detectedTier = HardwarePerformanceTier.ultra;
          _lowMemoryMode = false;
        } else if (cores <= 2) {
          _detectedTier = HardwarePerformanceTier.saver;
          _lowMemoryMode = true;
        } else {
          _detectedTier = HardwarePerformanceTier.balanced;
          _lowMemoryMode = isIosSafari;
        }
      } catch (_) {
        _deviceModelLabel = 'Web Studio Browser';
        _osLabel = 'Web';
        _detectedTier = HardwarePerformanceTier.balanced;
        _supportsHaptics = false;
      }
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final android = await plugin.androidInfo;
        final brand = android.brand.trim();
        final model = android.model.trim();
        final combined = '$brand $model'.trim();
        _deviceModelLabel =
            combined.isNotEmpty ? combined : 'Android Studio Device';
        _androidSdkInt = android.version.sdkInt;
        _osLabel = 'Android ${android.version.release} (SDK $_androidSdkInt)';
        _supportsHaptics = true;

        final lower = combined.toLowerCase();
        final bool isFlagship = lower.contains('s26') ||
            lower.contains('s25') ||
            lower.contains('s24') ||
            lower.contains('ultra') ||
            lower.contains('fold') ||
            lower.contains('pixel 9') ||
            lower.contains('pixel 10') ||
            lower.contains('oneplus 12') ||
            lower.contains('oneplus 13') ||
            android.isLowRamDevice == false && _androidSdkInt >= 34;

        if (android.isLowRamDevice || _androidSdkInt <= 27) {
          _detectedTier = HardwarePerformanceTier.saver;
          _lowMemoryMode = true;
        } else if (isFlagship) {
          _detectedTier = HardwarePerformanceTier.ultra;
          _lowMemoryMode = false;
        } else {
          _detectedTier = HardwarePerformanceTier.balanced;
          _lowMemoryMode = false;
        }
      } catch (_) {
        _deviceModelLabel = 'Android Device';
        _osLabel = 'Android';
        _detectedTier = HardwarePerformanceTier.balanced;
        _supportsHaptics = true;
      }
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final ios = await plugin.iosInfo;
        final modelName = ios.utsname.machine.isNotEmpty
            ? ios.utsname.machine
            : ios.model;
        _deviceModelLabel =
            ios.name.isNotEmpty ? '${ios.name} ($modelName)' : modelName;
        _osLabel = 'iOS ${ios.systemVersion}';
        _supportsHaptics = true;

        final lower = modelName.toLowerCase();
        final bool isModernIphoneOrIpad = lower.contains('iphone15') ||
            lower.contains('iphone16') ||
            lower.contains('iphone17') ||
            lower.contains('iphone18') ||
            lower.contains('ipad14') ||
            lower.contains('ipad16') ||
            lower.contains('pro');

        _detectedTier = isModernIphoneOrIpad
            ? HardwarePerformanceTier.ultra
            : HardwarePerformanceTier.balanced;
        _lowMemoryMode = false;
      } catch (_) {
        _deviceModelLabel = 'iOS Device';
        _osLabel = 'iOS';
        _detectedTier = HardwarePerformanceTier.balanced;
        _supportsHaptics = true;
      }
      return;
    }

    // Desktop native (macOS / Windows / Linux)
    _deviceModelLabel = '${defaultTargetPlatform.name.toUpperCase()} Studio';
    _osLabel = defaultTargetPlatform.name;
    _detectedTier = HardwarePerformanceTier.ultra;
    _supportsHaptics = false;
    _lowMemoryMode = false;
  }

  Future<void> _probeCameraCapabilitiesSafe() async {
    if (kIsWeb) {
      _hasFrontCamera = true;
      return;
    }
    try {
      final cameras = await hw_cam.availableCameras();
      _hasFrontCamera = cameras.any(
        (c) => c.lensDirection == hw_cam.CameraLensDirection.front,
      );
    } catch (_) {
      _hasFrontCamera = true;
    }
  }
}
