import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/auth_service.dart';

/// Per-actor 5-second Dressing Room Neutral Face Baseline.
///
/// Captures an actor's natural resting face so resting serious expressions,
/// resting smiles, eye aperture, head angle, and camera distance are normalized
/// into true delta-from-baseline cues during live takes.
class NeutralFaceBaseline {
  final double restingSmileProb;
  final double restingLeftEyeOpen;
  final double restingRightEyeOpen;
  final double restingBrowGap;
  final double restingMouthAperture;
  final double restingHeadPitch;
  final double restingHeadYaw;
  final double restingHeadRoll;
  final double restingFaceWidthRatio;
  final String calibratedAtIso;
  final int sampleCount;
  final bool isCustomCalibrated;
  final double calibrationQualityScore;

  const NeutralFaceBaseline({
    this.restingSmileProb = 0.08,
    this.restingLeftEyeOpen = 0.90,
    this.restingRightEyeOpen = 0.90,
    this.restingBrowGap = 0.32,
    this.restingMouthAperture = 0.04,
    this.restingHeadPitch = 0.0,
    this.restingHeadYaw = 0.0,
    this.restingHeadRoll = 0.0,
    this.restingFaceWidthRatio = 0.42,
    this.calibratedAtIso = '',
    this.sampleCount = 0,
    this.isCustomCalibrated = false,
    this.calibrationQualityScore = 0.0,
  });

  factory NeutralFaceBaseline.standardDefault({bool markAsWebReady = false}) {
    // P1.5: Never mark a hardcoded fallback baseline as calibrated or fabricate
    // sample counts. Hardware calibration requires real neutral face samples.
    return const NeutralFaceBaseline(
      restingSmileProb: 0.08,
      restingLeftEyeOpen: 0.90,
      restingRightEyeOpen: 0.90,
      restingBrowGap: 0.32,
      restingMouthAperture: 0.04,
      restingHeadPitch: 0.0,
      restingHeadYaw: 0.0,
      restingHeadRoll: 0.0,
      restingFaceWidthRatio: 0.42,
      calibratedAtIso: '',
      sampleCount: 0,
      isCustomCalibrated: false,
      calibrationQualityScore: 0.0,
    );
  }

  /// True strictly when real neutral face samples were captured and saved.
  bool get isVerifiedHardwareCalibrated => isCustomCalibrated && sampleCount > 0;

  double get restingEyeOpenAvg =>
      ((restingLeftEyeOpen + restingRightEyeOpen) * 0.5).clamp(0.2, 1.0).toDouble();

  String get formattedCalibratedDate {
    if (!isVerifiedHardwareCalibrated || calibratedAtIso.isEmpty) {
      return 'Not Calibrated';
    }
    try {
      final dt = DateTime.parse(calibratedAtIso).toLocal();
      const months = <String>[
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final m = months[(dt.month - 1).clamp(0, 11).toInt()];
      return '$m ${dt.day}, ${dt.year}';
    } catch (_) {
      return 'Calibrated';
    }
  }

  Map<String, dynamic> toJson() {
    double r3(double v) => double.parse(v.toStringAsFixed(3));
    double r1(double v) => double.parse(v.toStringAsFixed(1));
    final double effectiveQuality = isVerifiedHardwareCalibrated
        ? (calibrationQualityScore > 0.0
            ? calibrationQualityScore
            : (sampleCount / 20.0).clamp(0.4, 1.0).toDouble())
        : 0.0;
    return <String, dynamic>{
      'restingSmileProb': r3(restingSmileProb.clamp(0.0, 1.0).toDouble()),
      'restingLeftEyeOpen': r3(restingLeftEyeOpen.clamp(0.0, 1.0).toDouble()),
      'restingRightEyeOpen': r3(restingRightEyeOpen.clamp(0.0, 1.0).toDouble()),
      'restingBrowGap': r3(restingBrowGap.clamp(0.0, 1.0).toDouble()),
      'restingMouthAperture': r3(restingMouthAperture.clamp(0.0, 1.0).toDouble()),
      'restingHeadPitch': r1(restingHeadPitch.clamp(-45.0, 45.0).toDouble()),
      'restingHeadYaw': r1(restingHeadYaw.clamp(-45.0, 45.0).toDouble()),
      'restingHeadRoll': r1(restingHeadRoll.clamp(-45.0, 45.0).toDouble()),
      'restingFaceWidthRatio': r3(restingFaceWidthRatio.clamp(0.05, 1.0).toDouble()),
      'calibratedAtIso': isVerifiedHardwareCalibrated ? calibratedAtIso : '',
      'sampleCount': sampleCount,
      'isCustomCalibrated': isVerifiedHardwareCalibrated,
      'calibrationQualityScore': r3(effectiveQuality.clamp(0.0, 1.0).toDouble()),
    };
  }

  factory NeutralFaceBaseline.fromJson(Map<String, dynamic> json) {
    double numOr(String key, double fallback) {
      final raw = json[key];
      if (raw is num && raw.isFinite) return raw.toDouble();
      return fallback;
    }

    final int parsedSampleCount = (json['sampleCount'] as num?)?.toInt() ?? 0;
    final String parsedIso = (json['calibratedAtIso'] ?? '').toString();
    final bool verified =
        parsedSampleCount > 0 &&
        (json['isCustomCalibrated'] == true || parsedIso.isNotEmpty);
    final double defaultQuality = verified
        ? (parsedSampleCount / 20.0).clamp(0.4, 1.0).toDouble()
        : 0.0;

    return NeutralFaceBaseline(
      restingSmileProb: numOr('restingSmileProb', 0.08).clamp(0.0, 1.0).toDouble(),
      restingLeftEyeOpen: numOr('restingLeftEyeOpen', 0.90).clamp(0.0, 1.0).toDouble(),
      restingRightEyeOpen: numOr('restingRightEyeOpen', 0.90).clamp(0.0, 1.0).toDouble(),
      restingBrowGap: numOr('restingBrowGap', 0.32).clamp(0.0, 1.0).toDouble(),
      restingMouthAperture: numOr('restingMouthAperture', 0.04).clamp(0.0, 1.0).toDouble(),
      restingHeadPitch: numOr('restingHeadPitch', 0.0).clamp(-45.0, 45.0).toDouble(),
      restingHeadYaw: numOr('restingHeadYaw', 0.0).clamp(-45.0, 45.0).toDouble(),
      restingHeadRoll: numOr('restingHeadRoll', 0.0).clamp(-45.0, 45.0).toDouble(),
      restingFaceWidthRatio:
          numOr('restingFaceWidthRatio', 0.42).clamp(0.05, 1.0).toDouble(),
      calibratedAtIso: verified ? parsedIso : '',
      sampleCount: parsedSampleCount,
      isCustomCalibrated: verified,
      calibrationQualityScore: numOr('calibrationQualityScore', defaultQuality)
          .clamp(0.0, 1.0)
          .toDouble(),
    );
  }
}

/// Persists per-profile `NeutralFaceBaseline` locally in `SharedPreferences`
/// under `neutral_face_baseline_v1_<profileKey>` and additively syncs to
/// Supabase `profiles.facial_baseline` (JSONB) via `AuthService` inside a
/// non-blocking `try/catch`.
class NeutralFaceBaselineStore {
  static const String _kKeyPrefix = 'neutral_face_baseline_v1_';

  static String resolveProfileKey(ActorProfileState? profile) {
    final raw = (profile?.userId.trim().isNotEmpty == true)
        ? profile!.userId.trim()
        : (profile?.username.trim().isNotEmpty == true
            ? profile!.username.trim()
            : 'active_actor');
    final sanitized = raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return sanitized.isEmpty ? 'active_actor' : sanitized;
  }

  static Future<NeutralFaceBaseline?> loadForProfile(String profileKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kKeyPrefix$profileKey');
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return NeutralFaceBaseline.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      }
    } catch (_) {}

    // Fallback to active profile's synced Supabase JSONB baseline ONLY when
    // the signed-in profile strictly matches [profileKey] (prevents cross-profile leakage).
    try {
      final current = AuthService.instance.currentProfile;
      final synced = current?.facialBaseline;
      if (current != null &&
          resolveProfileKey(current) == profileKey &&
          synced != null &&
          synced.isNotEmpty) {
        final parsed = NeutralFaceBaseline.fromJson(synced);
        // Mirror locally for instant offline availability
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            '$_kKeyPrefix$profileKey',
            jsonEncode(parsed.toJson()),
          );
        } catch (_) {}
        return parsed;
      }
    } catch (_) {}

    return null;
  }

  static Future<NeutralFaceBaseline?> loadForCurrentActor() async {
    final profile = AuthService.instance.currentProfile;
    return loadForProfile(resolveProfileKey(profile));
  }

  static Future<void> saveForProfile(
    String profileKey,
    NeutralFaceBaseline baseline,
  ) async {
    final jsonMap = baseline.toJson();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_kKeyPrefix$profileKey', jsonEncode(jsonMap));
    } catch (_) {}

    // Additive cloud persistence to Supabase `profiles.facial_baseline` ONLY
    // when an active signed-in profile matches [profileKey].
    try {
      final current = AuthService.instance.currentProfile;
      if (current != null && resolveProfileKey(current) == profileKey) {
        await AuthService.instance.upsertAdditiveProfileFields(
          facialBaseline: jsonMap,
        );
      }
    } catch (_) {}
  }

  static Future<void> saveForCurrentActor(NeutralFaceBaseline baseline) async {
    final profile = AuthService.instance.currentProfile;
    await saveForProfile(resolveProfileKey(profile), baseline);
  }

  static Future<void> clearForProfile(String profileKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_kKeyPrefix$profileKey');
    } catch (_) {}
  }
}
