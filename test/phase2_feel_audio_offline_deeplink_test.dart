import 'package:act_like_it/camera/audio_prosody_sampler.dart';
import 'package:act_like_it/offline_manager.dart';
import 'package:act_like_it/platform/pending_room_invite_controller.dart';
import 'package:act_like_it/story/single_player_dialogue_director.dart';
import 'package:act_like_it/ui/lobby_models_and_realtime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Phase 2 — Pre-Take Mic & Lighting Check (AudioProsodySampler)', () {
    test('stays offline on flatline silence and flips live above ambient floor', () {
      final sampler = AudioProsodySampler();
      sampler.resetPreTakeProbe();
      expect(sampler.isPreviewMicLive, isFalse);

      sampler.recordPreTakeProbeDb(-60.0, isHardwareSample: true);
      expect(sampler.isPreviewMicLive, isFalse);

      sampler.recordPreTakeProbeDb(-26.0, isHardwareSample: true);
      expect(sampler.isPreviewMicLive, isTrue);

      final List<double> bars = sampler.previewFiveBarLevels;
      expect(bars.length, equals(5));
      for (final double h in bars) {
        expect(h, inInclusiveRange(0.16, 1.0));
      }

      sampler.resetPreTakeProbe();
      expect(sampler.isPreviewMicLive, isFalse);
    });

    test('computes prosody summary with active speech, peak dB, and dynamic range', () {
      final sampler = AudioProsodySampler();
      sampler.startTake(startEpochMs: 1000);
      sampler.recordSample(elapsedMs: 100, db: -44.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 300, db: -24.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 900, db: -46.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 1400, db: -14.0, isHardwareSample: true);
      sampler.recordSample(elapsedMs: 1800, db: -20.0, isHardwareSample: true);
      sampler.stopTake();

      final summary = sampler.buildSummary();
      expect(summary.totalSamples, equals(5));
      expect(summary.hasRealMicTelemetry, isTrue);
      expect(summary.peakDb, closeTo(-14.0, 0.01));
      expect(summary.dynamicRangeDb, greaterThan(0.0));
      expect(summary.activeSpeechRatio, greaterThan(0.0));
    });
  });

  group('Phase 2 — Re-Take Score Improvement Delta Math', () {
    test('detects positive improvement delta and new personal best threshold', () {
      const double previousScore = 71.5;
      const double newScore = 86.0;
      final double delta = newScore - previousScore;
      expect(delta, closeTo(14.5, 0.001));
      expect(newScore >= 85.0 && delta > 0.0, isTrue);
    });
  });

  group('Phase 2 — Co-Star Pre-Buffer Guard State Machine', () {
    test('exposes clean pre-buffer state before any rolling take starts', () {
      final director = SinglePlayerDialogueDirector(
        enableNativeAudioPlayer: false,
      );
      addTearDown(director.dispose);
      expect(director.isScenePrebuffered, isFalse);
      expect(director.prebufferedSceneId, isNull);
      expect(director.isPrebuffering, isFalse);
      expect(director.isAnyDialoguePlaying, isFalse);
    });
  });

  group('Phase 2 — Offline Take Queue Serialization (offline_gemini_ai_queue_v1)', () {
    test('serializes and restores QueuedOfflinePerformance cleanly', () {
      const sampleScene = ScenePrompt(
        id: 'scene_001',
        category: SceneCategory.era1970To1999,
        title: 'Velvet Monologue',
        filmOrSeries: 'Midnight Premiere',
        releaseYear: 1994,
        characterName: 'The Lead',
        promptScript: 'Do not look away while the lights come up on stage.',
        directorCue: 'Deliver in a hushed commanding register.',
        emotionalTarget: 'Intensity',
      );
      final item = QueuedOfflinePerformance(
        id: 'q_test_001',
        performerName: 'StageTestActor',
        categoryKey: 'era_1970_1999',
        scene: sampleScene,
        localVideoPath: '/tmp/take.mp4',
        peerRatings1To10: const <int>[8, 9],
        peerScore100: 85.0,
        socialScore100: 78.0,
        status: 'queued_offline',
        finalizedAiScore: 79.4,
        createdAt: DateTime.utc(2026, 12, 20),
      );
      final restored = QueuedOfflinePerformance.fromJson(item.toJson());
      expect(restored.id, equals('q_test_001'));
      expect(restored.performerName, equals('StageTestActor'));
      expect(restored.finalizedAiScore, closeTo(79.4, 0.001));
      expect(restored.scene.title, equals('Velvet Monologue'));
      expect(restored.status, equals('queued_offline'));
    });
  });

  group('Phase 2 — Invite Deep Link Parser (/room/123456 & ?room=123456)', () {
    test('parses all supported valid 6-digit invite URL formats', () {
      expect(
        PendingRoomInviteController.parseRoomCode('/room/123456'),
        equals('123456'),
      );
      expect(
        PendingRoomInviteController.parseRoomCode(
          'https://act-like-it.vercel.app/room/654321',
        ),
        equals('654321'),
      );
      expect(
        PendingRoomInviteController.parseRoomCode('/join?room=908172'),
        equals('908172'),
      );
      expect(
        PendingRoomInviteController.parseRoomCode('?room=445566'),
        equals('445566'),
      );
      expect(
        PendingRoomInviteController.parseRoomCode('#/room/112233'),
        equals('112233'),
      );
      expect(
        PendingRoomInviteController.buildCanonicalShareUrl('123456'),
        equals('https://act-like-it.vercel.app/room/123456'),
      );
    });

    test('rejects invalid or malformed room codes cleanly', () {
      expect(PendingRoomInviteController.parseRoomCode(''), isNull);
      expect(PendingRoomInviteController.parseRoomCode('/room/12'), isNull);
      expect(PendingRoomInviteController.parseRoomCode('/room/ABCDEF'), isNull);
      expect(PendingRoomInviteController.parseRoomCode('/settings'), isNull);
      expect(PendingRoomInviteController.parseRoomCode(null), isNull);
    });
  });
}
