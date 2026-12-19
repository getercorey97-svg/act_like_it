/// Non-web stub for browser permission queries/requests.
/// Native Android/iOS platforms use `permission_handler` inside
/// `StudioPermissionsService` directly.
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

Future<StudioWebPermissionsStatus> checkWebStudioPermissions() async {
  return const StudioWebPermissionsStatus();
}

Future<StudioWebPermissionsStatus> requestWebStudioPermissions() async {
  return const StudioWebPermissionsStatus();
}
