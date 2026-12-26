# ==============================================================================
# ACT LIKE IT™ — Android Release R8 / ProGuard Keep Rules
# Preserves Google ML Kit Face Detection, Vision, and ODML native/JNI classes
# so release APKs on Android 15/16 (Samsung Galaxy S26 Ultra) never strip
# facial telemetry pipelines or throw ClassNotFoundException / NoSuchMethodError.
# ==============================================================================

# Google ML Kit core & face detection APIs
-keep class com.google.mlkit.** { *; }
-keep interface com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**

# Google Play Services internal ML Kit Vision Face bindings
-keep class com.google.android.gms.internal.mlkit_vision_face.** { *; }
-keep interface com.google.android.gms.internal.mlkit_vision_face.** { *; }
-dontwarn com.google.android.gms.internal.mlkit_vision_face.**

# Legacy/bundled Google Vision Face classes used by ML Kit native bridge
-keep class com.google.android.gms.vision.face.** { *; }
-keep interface com.google.android.gms.vision.face.** { *; }
-dontwarn com.google.android.gms.vision.face.**

# Google On-Device Machine Learning (ODML) image helpers
-keep class com.google.android.odml.** { *; }
-keep interface com.google.android.odml.** { *; }
-dontwarn com.google.android.odml.**
