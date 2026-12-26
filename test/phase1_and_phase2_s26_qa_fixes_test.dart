import 'dart:math' as math;
import 'dart:typed_data';

import 'package:act_like_it/camera/voice_teleprompter_aligner.dart';
import 'package:act_like_it/offline_manager.dart';
import 'package:act_like_it/profile/actor_skill_radar_widget.dart';
import 'package:act_like_it/services/hardware_profile_service.dart';
import 'package:act_like_it/ui/feature_tutorial_theater.dart';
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
}
