import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:act_like_it/audio/voice_baseline.dart';
import 'package:act_like_it/camera/audio_prosody_sampler.dart';
import 'package:act_like_it/camera/facial_telemetry.dart';
import 'package:act_like_it/camera/neutral_face_baseline.dart';
import 'package:act_like_it/camera/voice_teleprompter_aligner.dart';
import 'package:act_like_it/judging_engine.dart';
import 'package:act_like_it/offline_manager.dart';
import 'package:act_like_it/profile/actor_skill_radar_widget.dart';
import 'package:act_like_it/services/hardware_profile_service.dart';
import 'package:act_like_it/ui/feature_tutorial_theater.dart';
import 'package:act_like_it/ui/game_settings_modal.dart';
import 'package:act_like_it/ui/mode_setup_config.dart';
import 'package:act_like_it/ui/zero_lag_teleprompter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Phase 1 S26 QA — Per-User Adaptive Voice-Teleprompter Engine', () {
    test('persists and isolates AdaptiveTeleprompterProfile per profileId',
        () async {
      final store = AdaptiveTeleprompterProfileStore.instance;
      const actorA = AdaptiveTeleprompterProfile(
        profileId: 'actor_alpha',
        personalSyllablesPerSec: 3.8,
        paceTrimMultiplier: 1.10,
        personalVoiceOffsetDb: 8.5,
        calibratedSamplesCount: 4,
        lastKnownRoomFloorDb: -49.0,
      );
      const actorB = AdaptiveTeleprompterProfile(
        profileId: 'actor_beta',
        personalSyllablesPerSec: 2.5,
        paceTrimMultiplier: 0.90,
        personalVoiceOffsetDb: 6.0,
        calibratedSamplesCount: 2,
        lastKnownRoomFloorDb: -56.0,
      );

      await store.saveProfile(actorA);
      await store.saveProfile(actorB);

      final loadedA = await store.loadForProfile('actor_alpha');
      final loadedB = await store.loadForProfile('actor_beta');

      expect(loadedA.profileId, equals('actor_alpha'));
      expect(loadedA.personalSyllablesPerSec, closeTo(3.8, 0.01));
      expect(loadedA.paceTrimMultiplier, closeTo(1.10, 0.01));
      expect(loadedA.lastKnownRoomFloorDb, closeTo(-49.0, 0.2));

      expect(loadedB.profileId, equals('actor_beta'));
      expect(loadedB.personalSyllablesPerSec, closeTo(2.5, 0.01));
      expect(loadedB.paceTrimMultiplier, closeTo(0.90, 0.01));
      expect(loadedB.lastKnownRoomFloorDb, closeTo(-56.0, 0.2));
    });

    test('applies 70/30 EMA self-learning only when take has >=3s & >=6 words',
        () {
      const base = AdaptiveTeleprompterProfile(
        profileId: 'actor_ema',
        personalSyllablesPerSec: 3.0,
        calibratedSamplesCount: 1,
      );

      // Too short (< 3s) -> ignores pace update, keeps count unchanged
      final ignored = base.applyObservedTakeEma(
        activeVoicedSeconds: 2.2,
        spokenWordCount: 10,
        observedSyllables: 14.0,
      );
      expect(ignored.personalSyllablesPerSec, closeTo(3.0, 0.001));
      expect(ignored.calibratedSamplesCount, equals(1));

      // Valid take: 20 syllables / 5.0s = 4.0 syl/s -> 0.7*3.0 + 0.3*4.0 = 3.3
      final learned = base.applyObservedTakeEma(
        activeVoicedSeconds: 5.0,
        spokenWordCount: 14,
        observedSyllables: 20.0,
        observedRoomFloorDb: -48.5,
      );
      expect(learned.personalSyllablesPerSec, closeTo(3.3, 0.01));
      expect(learned.calibratedSamplesCount, equals(2));
      expect(learned.lastKnownRoomFloorDb, closeTo(-48.5, 0.1));
    });

    test('computes dynamic speech threshold safely above ambient room floor',
        () {
      const profile = AdaptiveTeleprompterProfile(
        personalVoiceOffsetDb: 7.5,
        lastKnownRoomFloorDb: -54.0,
      );
      expect(
        profile.computeActiveSpeechThresholdDb(-50.0),
        closeTo(-42.5, 0.01),
      );
      // Extreme quiet floor clamps cleanly to -50.0 dBFS floor
      expect(
        profile.computeActiveSpeechThresholdDb(-72.0),
        greaterThanOrEqualTo(-50.0),
      );
    });

    test('ingests 16kHz PCM speech-band frames cleanly without throwing', () {
      final aligner = VoiceTeleprompterAligner();
      addTearDown(aligner.dispose);

      aligner.prepareScript(
        'Look straight into the camera lens. Tell them the vault is empty.',
        takeDurationMs: 25000,
      );

      // Synthesize a 16kHz 800Hz speech-band PCM16 chunk (~64ms = 1024 samples)
      final int sampleCount = 1024;
      final ByteData data = ByteData(sampleCount * 2);
      for (int i = 0; i < sampleCount; i++) {
        final double t = i / 16000.0;
        final int sample =
            (math.sin(2 * math.pi * 800.0 * t) * 14000.0).round();
        data.setInt16(i * 2, sample, Endian.little);
      }

      expect(
        () => aligner.ingestPcm16Chunk(data.buffer.asUint8List()),
        returnsNormally,
      );
    });
  });

  group('Phase 2 S26 QA — 4K Hero Paths, Teleprompter Cues & Radar Sync', () {
    test('HardwareProfileService generates ordered _4k and _qhd candidate paths',
        () {
      final hw = HardwareProfileService.instance;
      final candidates = hw.candidateHighDpiAssetPaths(
        'assets/dashboard/loops/dash1_escalade_limo_bg.mp4',
      );
      expect(
        candidates,
        equals(<String>[
          'assets/dashboard/loops/dash1_escalade_limo_bg_4k.mp4',
          'assets/dashboard/loops/dash1_escalade_limo_bg_qhd.mp4',
        ]),
      );
      expect(
        hw.candidateHighDpiAssetPaths('assets/images/poster.webp'),
        isEmpty,
      );
    });

    test('ZeroLagTeleprompter renders complete stage cue chips with zero mid-word slicing',
        () {
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[CHUCKLING WARMLY]'),
        equals('😊 WARM CHUCKLE'),
      );
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[EXHALES SOFTLY]'),
        equals('↓ WHISPER'),
      );
      final String? unknownCue = ZeroLagTeleprompter.mapStageCueToBeatIcon(
        '[DRAMATICALLY TURNS TOWARD EXIT]',
      );
      expect(unknownCue, equals('✦ DRAMATICALLY TURNS'));
      expect(unknownCue!.contains('…'), isFalse);
    });

    test('ActorCareerStatsService syncs 5-Pillar Radar cleanly with matchHistoryLog',
        () {
      final List<MatchHistoryRecord> history = <MatchHistoryRecord>[
        MatchHistoryRecord(
          id: 'mh_1',
          playerId: 'local-s26-actor',
          sceneTitle: 'Interrogation Room',
          filmOrSeries: 'Vault',
          aiScore: 95.0,
          peerScore: 92.0,
          socialScore: 89.0,
          finalScore: 92.8,
          isWin: true,
          syncedToSupabase: true,
          createdAt: DateTime.utc(2026, 12, 20),
        ),
        MatchHistoryRecord(
          id: 'mh_2',
          playerId: 'local-s26-actor',
          sceneTitle: 'Milkshake Monologue',
          filmOrSeries: 'Vault',
          aiScore: 91.5,
          peerScore: 88.0,
          socialScore: 84.0,
          finalScore: 88.8,
          isWin: true,
          syncedToSupabase: true,
          createdAt: DateTime.utc(2026, 12, 21),
        ),
        MatchHistoryRecord(
          id: 'mh_3',
          playerId: 'local-s26-actor',
          sceneTitle: 'First Rule',
          filmOrSeries: 'Vault',
          aiScore: 81.0,
          peerScore: 79.0,
          socialScore: 76.0,
          finalScore: 79.3,
          isWin: false,
          syncedToSupabase: true,
          createdAt: DateTime.utc(2026, 12, 22),
        ),
      ];

      const emptySnap = ActorCareerStatsSnapshot(profileId: 'local-s26-actor');
      final synced = ActorCareerStatsService.syncSnapshotWithMatchHistory(
        emptySnap,
        history,
      );

      expect(synced.totalTakes, equals(3));
      expect(synced.overallFivePillarAverage, closeTo(86.97, 0.1));
      expect(synced.currentRank, equals(ActorCareerRank.dayPlayer));
      expect(synced.bestOverallScore, closeTo(92.8, 0.01));
    });

    test('FeatureTutorialRegistry descriptions remain concise complete sentences',
        () {
      for (final key in FeatureTutorialKey.values) {
        final spec = kFeatureTutorialRegistry[key]!;
        expect(spec.whatItDoes.trim().endsWith('.'), isTrue);
        expect(spec.judgingImpact.trim().endsWith('.'), isTrue);
        expect(spec.whatItDoes.length, lessThanOrEqualTo(115));
        expect(spec.judgingImpact.length, lessThanOrEqualTo(115));
      }
    });
  });

  group('End-to-End Pillar Alignment — Hardware, Calibration, Teleprompter & Judging',
      () {
    test('enforces honest Archetype gating (>=70.0 AND hasRealAudioSignal)', () {
      // Silent mic MUST NEVER earn prestigious archetype even with inflated score
      final silent = TriModalJudgingEngine.resolveShowstopperArchetype(
        overallAiScore: 94.0,
        hasRealAudioSignal: false,
        facialScore: 95.0,
        vocalScore: 92.0,
        cueScore: 96.0,
      );
      expect(silent.title, equals('SILENT FILM EXTRA'));

      // Real audio below 70.0 -> WARM-UP REHEARSAL
      final warmup = TriModalJudgingEngine.resolveShowstopperArchetype(
        overallAiScore: 66.5,
        hasRealAudioSignal: true,
        facialScore: 69.0,
        vocalScore: 64.0,
        cueScore: 65.0,
      );
      expect(warmup.title, equals('WARM-UP REHEARSAL'));

      // Real audio 70..84.9 -> SCENE STEALER / RISING LEAD
      final stealer = TriModalJudgingEngine.resolveShowstopperArchetype(
        overallAiScore: 78.0,
        hasRealAudioSignal: true,
        facialScore: 81.0,
        vocalScore: 75.0,
        cueScore: 77.0,
      );
      expect(stealer.title, equals('SCENE STEALER'));

      final rising = TriModalJudgingEngine.resolveShowstopperArchetype(
        overallAiScore: 79.0,
        hasRealAudioSignal: true,
        facialScore: 74.0,
        vocalScore: 83.0,
        cueScore: 77.0,
      );
      expect(rising.title, equals('RISING LEAD'));

      // Real audio >= 85 with >= 92 cue -> DIRECTOR'S DARLING
      final darling = TriModalJudgingEngine.resolveShowstopperArchetype(
        overallAiScore: 91.0,
        hasRealAudioSignal: true,
        facialScore: 90.0,
        vocalScore: 89.0,
        cueScore: 94.0,
      );
      expect(darling.title, equals("DIRECTOR'S DARLING"));
    });

    test('applies +0.08 Stone-Faced tolerance when uncalibrated & round-trips baselines',
        () {
      final double calibratedThreshold =
          FacialTelemetryEngine.computeStoneFacedBreakThreshold(
        restingSmileProb: 0.25,
        isBiometricCalibrated: true,
      );
      final double uncalibratedThreshold =
          FacialTelemetryEngine.computeStoneFacedBreakThreshold(
        restingSmileProb: 0.25,
        isBiometricCalibrated: false,
      );
      expect(calibratedThreshold, closeTo(0.70, 0.001));
      expect(uncalibratedThreshold, closeTo(0.78, 0.001));
      expect(uncalibratedThreshold - calibratedThreshold, closeTo(0.08, 0.001));

      final voice = VoiceBaseline(
        ambientNoiseDb: -51.0,
        normalSpeechDb: -21.0,
        peakProjectionDb: -5.0,
        dynamicRangeDb: 26.0,
        recommendedMicGain: 1.04,
        calibratedAt: DateTime.utc(2026, 12, 26),
        sampleCount: 18,
        isCustomCalibrated: true,
        whisperDb: -39.5,
        baselineF0Hz: 152.0,
        calibrationQualityScore: 0.91,
      );
      final restoredVoice = VoiceBaseline.fromJson(voice.toJson());
      expect(restoredVoice.ambientNoiseFloorDb, closeTo(-51.0, 0.01));
      expect(restoredVoice.naturalDb, closeTo(-21.0, 0.01));
      expect(restoredVoice.dbDynamicRange, closeTo(26.0, 0.01));
      expect(restoredVoice.whisperDb, closeTo(-39.5, 0.01));
      expect(restoredVoice.baselineF0Hz, closeTo(152.0, 0.1));
      expect(restoredVoice.calibrationQualityScore, closeTo(0.91, 0.01));

      const face = NeutralFaceBaseline(
        restingSmileProb: 0.12,
        calibratedAtIso: '2026-12-26T10:00:00.000Z',
        sampleCount: 20,
        isCustomCalibrated: true,
        calibrationQualityScore: 0.94,
      );
      final restoredFace = NeutralFaceBaseline.fromJson(face.toJson());
      expect(restoredFace.calibrationQualityScore, closeTo(0.94, 0.01));

      // Cross-file compatibility getters resolve cleanly without drift
      const profile = AdaptiveTeleprompterProfile(lastKnownRoomFloorDb: -49.5);
      expect(profile.lastAmbientRoomFloorDb, closeTo(-49.5, 0.01));
      expect(
        AdaptiveTeleprompterProfileStore.instance.profileNotifier,
        same(AdaptiveTeleprompterProfileStore.instance.activeProfileNotifier),
      );
      final aligner = VoiceTeleprompterAligner();
      addTearDown(aligner.dispose);
      aligner.applyAmbientRoomFloorDb(-48.0);
      expect(aligner.ambientRoomFloorDbfs, closeTo(-48.0, 0.01));
      expect(aligner.currentSessionFloorDb, closeTo(-48.0, 0.01));
    });

    test(
        'AudioProsodySampler separates 400-1800ms theatrical pauses, >3s dead air, and Co-Star exclusion',
        () {
      final sampler = AudioProsodySampler();
      sampler.setSessionNoiseFloorDb(-52.0, personalVoiceOffsetDb: 8.0);
      expect(sampler.activeSpeechThresholdDb, closeTo(-44.0, 0.01));

      sampler.startTake(startEpochMs: 1000);
      // Co-Star speaking samples must be completely excluded
      sampler.recordSample(
        elapsedMs: 100,
        db: -18.0,
        isHardwareSample: true,
        isCoStarSpeaking: true,
      );
      sampler.recordSample(
        elapsedMs: 200,
        db: -19.0,
        isHardwareSample: true,
        isCoStarSpeaking: true,
      );

      // Actor speaks -> 900ms theatrical beat -> speaks -> 3500ms dead-air stall -> speaks
      sampler.recordSample(elapsedMs: 1000, db: -24.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 1200, db: -22.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 1300, db: -55.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 1800, db: -55.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 2200, db: -20.0, isHardwareSample: true);
      // Long silence stall > 3000ms (2400ms -> 6000ms = 3.6s)
      sampler.recordSample(elapsedMs: 2400, db: -56.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 3400, db: -56.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 4400, db: -56.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 5400, db: -56.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 6000, db: -18.0, isHardwareSample: true);
      sampler.stopTake();

      final summary = sampler.buildSummary();
      expect(summary.excludedCoStarSamples, equals(2));
      expect(summary.totalSamples, equals(10));
      expect(summary.theatricalPauseCount, equals(1));
      expect(summary.deadAirSeconds, closeTo(3.6, 0.05));
      expect(summary.hasRealAudioSignal, isTrue);
    });

    test('dynamic weights default to 100% AI and normalize 50/35/15 cleanly', () {
      const defaultCfg = GameSettingsConfig();
      expect(defaultCfg.actualAiWeight, closeTo(100.0, 0.001));
      expect(defaultCfg.actualPeerWeight, closeTo(0.0, 0.001));
      expect(defaultCfg.actualSocialWeight, closeTo(0.0, 0.001));

      const allThree = GameSettingsConfig(
        aiTelemetricsEnabled: true,
        peerJudgingEnabled: true,
        socialJudgingEnabled: true,
      );
      expect(allThree.actualAiWeight, closeTo(50.0, 0.001));
      expect(allThree.actualPeerWeight, closeTo(35.0, 0.001));
      expect(allThree.actualSocialWeight, closeTo(15.0, 0.001));
    });

    test('android/app/proguard-rules.pro preserves ML Kit face detection classes',
        () {
      final proguard = File('android/app/proguard-rules.pro');
      expect(proguard.existsSync(), isTrue);
      final text = proguard.readAsStringSync();
      expect(text, contains('com.google.mlkit.**'));
      expect(text, contains('com.google.android.gms.internal.mlkit_vision_face.**'));
      expect(text, contains('com.google.android.gms.vision.face.**'));
      expect(text, contains('com.google.android.odml.**'));
    });
  });
}
