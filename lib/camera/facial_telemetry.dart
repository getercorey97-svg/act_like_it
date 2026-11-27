/// Platform-safe conditional barrel for ACT LIKE IT's invisible on-device
/// facial-cue telemetry engine.
///
/// - On Android/iOS (`dart.library.io`), loads `facial_telemetry_engine.dart`
///   backed by `google_mlkit_face_detection` (100% on-device, $0 cloud cost).
/// - On Flutter Web (`kIsWeb`), loads `facial_telemetry_stub.dart` so Vercel
///   builds compile cleanly with zero `dart:io` or ML Kit native references.
export 'facial_telemetry_stub.dart'
    if (dart.library.io) 'facial_telemetry_engine.dart';
