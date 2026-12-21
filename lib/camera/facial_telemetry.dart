/// Platform-safe conditional barrel for ACT LIKE IT's invisible on-device
/// facial-cue telemetry engine.
///
/// - On Android/iOS (`dart.library.io`), loads `facial_telemetry_engine.dart`
///   backed by `google_mlkit_face_detection` (100% on-device, $0 cloud cost).
/// - On Computer & iOS Safari PWA (`dart.library.js_interop`), loads
///   `facial_telemetry_web.dart` backed by MediaPipe Face Landmarker Web WASM.
library;

export 'facial_telemetry_stub.dart'
    if (dart.library.io) 'facial_telemetry_engine.dart'
    if (dart.library.js_interop) 'facial_telemetry_web.dart';
