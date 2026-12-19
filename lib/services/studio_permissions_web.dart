import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Browser permission status snapshot queried via modern `package:web` +
/// `dart:js_interop` for Flutter Web and iOS Safari PWA.
class StudioWebPermissionsStatus {
  final bool cameraGranted;
  final bool microphoneGranted;
  final bool notificationsGranted;
  final bool notificationsSupported;
  final bool cameraDeniedPermanently;
  final bool microphoneDeniedPermanently;

  const StudioWebPermissionsStatus({
    this.cameraGranted = false,
    this.microphoneGranted = false,
    this.notificationsGranted = false,
    this.notificationsSupported = false,
    this.cameraDeniedPermanently = false,
    this.microphoneDeniedPermanently = false,
  });
}

bool _isNotificationApiAvailable() {
  try {
    return web.window.hasProperty('Notification'.toJS).toDart;
  } catch (_) {
    return false;
  }
}

bool _isNotificationGranted() {
  if (!_isNotificationApiAvailable()) return false;
  try {
    return web.Notification.permission == 'granted';
  } catch (_) {
    return false;
  }
}

Future<String> _queryBrowserPermissionState(String name) async {
  try {
    final JSObject nav = web.window.navigator;
    if (!nav.hasProperty('permissions'.toJS).toDart) return 'prompt';
    final JSAny? permsAny = nav.getProperty('permissions'.toJS);
    if (permsAny == null || permsAny.isUndefinedOrNull) return 'prompt';
    final JSObject perms = permsAny as JSObject;
    final JSObject descriptor = JSObject();
    descriptor.setProperty('name'.toJS, name.toJS);
    final JSPromise<JSAny?> promise =
        perms.callMethod<JSPromise<JSAny?>>('query'.toJS, descriptor);
    final JSAny? result = await promise.toDart;
    if (result != null && !result.isUndefinedOrNull) {
      final JSObject statusObj = result as JSObject;
      final JSAny? stateVal = statusObj.getProperty('state'.toJS);
      if (stateVal != null && !stateVal.isUndefinedOrNull) {
        return (stateVal as JSString).toDart;
      }
    }
  } catch (_) {}
  return 'prompt';
}

Future<StudioWebPermissionsStatus> checkWebStudioPermissions() async {
  final String camState = await _queryBrowserPermissionState('camera');
  final String micState = await _queryBrowserPermissionState('microphone');
  final bool notifSupported = _isNotificationApiAvailable();
  final bool notifGranted = _isNotificationGranted();
  return StudioWebPermissionsStatus(
    cameraGranted: camState == 'granted',
    microphoneGranted: micState == 'granted',
    notificationsGranted: notifGranted,
    notificationsSupported: notifSupported,
    cameraDeniedPermanently: camState == 'denied',
    microphoneDeniedPermanently: micState == 'denied',
  );
}

/// Triggers browser Camera + Microphone access via `getUserMedia` and
/// IMMEDIATELY stops every returned `MediaStreamTrack` so the camera LED and
/// mic stay idle until the actor enters the live Soundstage. Also requests
/// Web Notification permission when supported.
Future<StudioWebPermissionsStatus> requestWebStudioPermissions() async {
  bool camGranted = false;
  bool micGranted = false;
  bool camDenied = false;
  bool micDenied = false;

  try {
    final JSObject nav = web.window.navigator;
    if (nav.hasProperty('mediaDevices'.toJS).toDart) {
      final web.MediaStream stream = await web.window.navigator.mediaDevices
          .getUserMedia(
            web.MediaStreamConstraints(
              video: true.toJS,
              audio: true.toJS,
            ),
          )
          .toDart;
      camGranted = true;
      micGranted = true;
      final List<web.MediaStreamTrack> tracks = stream.getTracks().toDart;
      for (final web.MediaStreamTrack track in tracks) {
        try {
          track.stop();
        } catch (_) {}
      }
    }
  } catch (_) {
    // Re-query granular permission states if combined request was rejected
    final String camState = await _queryBrowserPermissionState('camera');
    final String micState = await _queryBrowserPermissionState('microphone');
    camGranted = camState == 'granted';
    micGranted = micState == 'granted';
    camDenied = camState == 'denied';
    micDenied = micState == 'denied';
  }

  final bool notifSupported = _isNotificationApiAvailable();
  bool notifGranted = _isNotificationGranted();
  if (notifSupported && !notifGranted) {
    try {
      final JSString perm = await web.Notification.requestPermission().toDart;
      notifGranted = perm.toDart == 'granted';
    } catch (_) {}
  }

  return StudioWebPermissionsStatus(
    cameraGranted: camGranted,
    microphoneGranted: micGranted,
    notificationsGranted: notifGranted,
    notificationsSupported: notifSupported,
    cameraDeniedPermanently: camDenied,
    microphoneDeniedPermanently: micDenied,
  );
}
