import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/auth_service.dart';

/// Immutable 5-Second Voice Baseline permanently persisted per immutable `profileId`.
///
/// Captures two phases during guided mic calibration:
/// - Phase 1 (2.0s): Room Silence -> `ambientNoiseDb`
/// - Phase 2 (3.0s): Natural Speech -> Peak Projection -> `normalSpeechDb`,
///   `peakProjectionDb`, `dynamicRangeDb`, and `recommendedMicGain`
///
/// Never wiped on logout or app update—cleared only on explicit Account/Data Deletion
/// or Founder Admin purge.
class VoiceBaseline {
  final double ambientNoiseDb;
  final double normalSpeechDb;
  final double peakProjectionDb;
  final double dynamicRangeDb;
  final double recommendedMicGain;
  final DateTime calibratedAt;
  final int sampleCount;
  final bool isCustomCalibrated;
  final double? whisperDb;
  final double? baselineF0Hz;
  final double calibrationQualityScore;

  const VoiceBaseline({
    required this.ambientNoiseDb,
    required this.normalSpeechDb,
    required this.peakProjectionDb,
    required this.dynamicRangeDb,
    required this.recommendedMicGain,
    required this.calibratedAt,
    required this.sampleCount,
    this.isCustomCalibrated = true,
    this.whisperDb,
    this.baselineF0Hz,
    this.calibrationQualityScore = 0.0,
  });

  /// Safe uncalibrated reference profile when an actor has not yet captured
  /// real live microphone telemetry. NEVER marked as custom-calibrated.
  factory VoiceBaseline.standardDefault({bool markAsWebReady = false}) {
    return VoiceBaseline(
      ambientNoiseDb: -48.0,
      normalSpeechDb: -24.0,
      peakProjectionDb: -7.5,
      dynamicRangeDb: 16.5,
      recommendedMicGain: 1.0,
      calibratedAt: DateTime.now().toUtc(),
      sampleCount: 0,
      isCustomCalibrated: false,
      whisperDb: -38.0,
      baselineF0Hz: null,
      calibrationQualityScore: 0.0,
    );
  }

  /// True ONLY when real hardware microphone samples were captured and verified.
  bool get isVerifiedHardwareCalibrated => isCustomCalibrated && sampleCount >= 6;

  /// Compatibility aliases across calibration, teleprompter, and judging modules.
  double get noiseFloorDb => ambientNoiseDb;
  double get ambientFloorDb => ambientNoiseDb;
  double get ambientNoiseFloorDb => ambientNoiseDb;
  double get naturalDb => normalSpeechDb;
  double get dbDynamicRange => dynamicRangeDb;

  /// Effective whisper dBFS (explicitly calibrated or anchored safely above room floor).
  double get effectiveWhisperDb =>
      (whisperDb ?? (ambientNoiseDb + 6.0).clamp(-52.0, normalSpeechDb - 3.0))
          .toDouble();

  /// Active speech threshold anchored cleanly above this actor's ambient room floor.
  double get activeSpeechThresholdDb {
    final double aboveNoise = ambientNoiseDb + 7.0;
    final double midpoint = (ambientNoiseDb + normalSpeechDb) * 0.5;
    return math.max(aboveNoise, midpoint).clamp(-50.0, -22.0).toDouble();
  }

  /// Whisper threshold between room noise and conversational projection.
  double get whisperThresholdDb =>
      (ambientNoiseDb + 4.5).clamp(-50.0, -24.0).toDouble();

  /// Formatted human date (e.g. `Dec 02, 2026`).
  String get formattedCalibratedDate {
    const List<String> months = <String>[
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
    final local = calibratedAt.toLocal();
    final month = months[(local.month - 1).clamp(0, 11).toInt()];
    final day = local.day.toString().padLeft(2, '0');
    return '$month $day, ${local.year}';
  }

  Map<String, dynamic> toJson() {
    final double effectiveQuality = isVerifiedHardwareCalibrated
        ? (calibrationQualityScore > 0.0
            ? calibrationQualityScore
            : ((dynamicRangeDb / 22.0).clamp(0.45, 1.0).toDouble()))
        : 0.0;
    return <String, dynamic>{
      'ambientNoiseDb': double.parse(ambientNoiseDb.toStringAsFixed(2)),
      'ambientNoiseFloorDb': double.parse(ambientNoiseDb.toStringAsFixed(2)),
      'normalSpeechDb': double.parse(normalSpeechDb.toStringAsFixed(2)),
      'naturalDb': double.parse(normalSpeechDb.toStringAsFixed(2)),
      'whisperDb': double.parse(effectiveWhisperDb.toStringAsFixed(2)),
      'peakProjectionDb': double.parse(peakProjectionDb.toStringAsFixed(2)),
      'dynamicRangeDb': double.parse(dynamicRangeDb.toStringAsFixed(2)),
      'dbDynamicRange': double.parse(dynamicRangeDb.toStringAsFixed(2)),
      if (baselineF0Hz != null)
        'baselineF0Hz': double.parse(baselineF0Hz!.toStringAsFixed(1)),
      'calibrationQualityScore':
          double.parse(effectiveQuality.clamp(0.0, 1.0).toStringAsFixed(3)),
      'recommendedMicGain': double.parse(recommendedMicGain.toStringAsFixed(2)),
      'calibratedAt': calibratedAt.toUtc().toIso8601String(),
      'sampleCount': sampleCount,
      'isCustomCalibrated': isCustomCalibrated,
    };
  }

  factory VoiceBaseline.fromJson(Map<String, dynamic> json) {
    double asDouble(dynamic value, double fallback) {
      if (value is num && value.isFinite) return value.toDouble();
      final parsed = double.tryParse(value?.toString() ?? '');
      return (parsed != null && parsed.isFinite) ? parsed : fallback;
    }

    double? asNullableDouble(dynamic value) {
      if (value is num && value.isFinite) return value.toDouble();
      final parsed = double.tryParse(value?.toString() ?? '');
      return (parsed != null && parsed.isFinite) ? parsed : null;
    }

    final ambient = asDouble(
      json['ambientNoiseDb'] ?? json['ambientNoiseFloorDb'],
      -48.0,
    ).clamp(-70.0, -18.0).toDouble();
    final normal = asDouble(
      json['normalSpeechDb'] ?? json['naturalDb'],
      -24.0,
    ).clamp(-50.0, -6.0).toDouble();
    final peak = asDouble(json['peakProjectionDb'], -7.5).clamp(-35.0, 0.0).toDouble();
    final range = asDouble(
      json['dynamicRangeDb'] ?? json['dbDynamicRange'],
      math.max(4.0, peak - normal),
    ).clamp(2.0, 52.0).toDouble();
    final gain = asDouble(json['recommendedMicGain'], 1.0).clamp(0.6, 1.8).toDouble();
    final double? parsedWhisper = asNullableDouble(json['whisperDb']);
    final double? parsedF0 = asNullableDouble(json['baselineF0Hz']);

    final int parsedSamples =
        (json['sampleCount'] is num ? (json['sampleCount'] as num).toInt() : 0)
            .clamp(0, 100000)
            .toInt();
    final bool customCalibrated =
        json['isCustomCalibrated'] == true && parsedSamples > 0;
    final double defaultQuality = customCalibrated
        ? (range / 22.0).clamp(0.45, 1.0).toDouble()
        : 0.0;
    final double quality = asDouble(
      json['calibrationQualityScore'],
      defaultQuality,
    ).clamp(0.0, 1.0).toDouble();

    return VoiceBaseline(
      ambientNoiseDb: ambient,
      normalSpeechDb: normal,
      peakProjectionDb: peak,
      dynamicRangeDb: range,
      recommendedMicGain: gain,
      calibratedAt: DateTime.tryParse(json['calibratedAt']?.toString() ?? '')
              ?.toUtc() ??
          DateTime.now().toUtc(),
      sampleCount: parsedSamples,
      isCustomCalibrated: customCalibrated,
      whisperDb: parsedWhisper?.clamp(-68.0, -6.0).toDouble(),
      baselineF0Hz: parsedF0?.clamp(60.0, 550.0).toDouble(),
      calibrationQualityScore: quality,
    );
  }
}

/// Persistent per-profile store for `VoiceBaseline` (`voice_baseline_v1_<profileId>`).
///
/// Mirrors `NeutralFaceBaselineStore` and syncs additively to Supabase `profiles.voice_baseline`.
class VoiceBaselineStore {
  static const String _keyPrefix = 'voice_baseline_v1_';

  static String resolveProfileKey(ActorProfileState? profile) {
    final uid = profile?.userId.trim() ?? '';
    if (uid.isNotEmpty) return uid;
    final uname = profile?.username.trim().toLowerCase() ?? '';
    if (uname.isNotEmpty) return 'actor_$uname';
    return 'local-s26-actor';
  }

  static Future<VoiceBaseline?> loadForProfile(String profileKey) async {
    final safeKey = profileKey.trim().isEmpty ? 'local-s26-actor' : profileKey.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_keyPrefix$safeKey');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return VoiceBaseline.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (e) {
      debugPrint('VoiceBaselineStore local read notice: $e');
    }

    final current = AuthService.instance.currentProfile;
    if (current != null &&
        resolveProfileKey(current) == safeKey &&
        current.voiceBaseline != null) {
      return VoiceBaseline.fromJson(current.voiceBaseline!);
    }
    return null;
  }

  static Future<VoiceBaseline?> loadForCurrentActor() async {
    final key = resolveProfileKey(AuthService.instance.currentProfile);
    return loadForProfile(key);
  }

  static Future<void> saveForProfile(
    String profileKey,
    VoiceBaseline baseline,
  ) async {
    final safeKey = profileKey.trim().isEmpty ? 'local-s26-actor' : profileKey.trim();
    final payload = baseline.toJson();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_keyPrefix$safeKey', jsonEncode(payload));
    } catch (e) {
      debugPrint('VoiceBaselineStore local write notice: $e');
    }

    try {
      final current = AuthService.instance.currentProfile;
      if (current != null && resolveProfileKey(current) == safeKey) {
        await AuthService.instance.upsertAdditiveProfileFields(
          voiceBaseline: payload,
          vocalProjectionDb: baseline.normalSpeechDb,
        );
      }
    } catch (e) {
      debugPrint('VoiceBaselineStore cloud sync notice: $e');
    }
  }

  static Future<void> purgeForProfile(String profileKey) async {
    final safeKey = profileKey.trim().isEmpty ? 'local-s26-actor' : profileKey.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_keyPrefix$safeKey');
    } catch (_) {}
  }
}
