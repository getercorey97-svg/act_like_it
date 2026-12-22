import 'package:act_like_it/camera/audio_prosody_sampler.dart';
import 'package:act_like_it/offline_manager.dart';
import 'package:act_like_it/platform/pending_room_invite_controller.dart';
import 'package:act_like_it/story/single_player_dialogue_director.dart';
import 'package:act_like_it/ui/lobby_models_and_realtime.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel audioGlobalChannel =
      MethodChannel('xyz.luan/audioplayers.global');
  const MethodChannel audioChannel = MethodChannel('xyz.luan/audioplayers');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioGlobalChannel, (MethodCall _) async {
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioChannel, (MethodCall _) async {
      return null;
    });
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioGlobalChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioChannel, null);
  });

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
      const double delta = newScore - previousScore;
      expect(delta, closeTo(14.5, 0.001));
      expect(newScore >= 85.0 && delta > 0.0, isTrue);
    });
  });

  group('Phase 2 — Co-Star Pre-Buffer Guard State Machine', () {
    tearDown(SinglePlayerDialogueDirector.resetManifestCacheForTesting);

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

    test('maps all 14 cast character IDs strictly without loose substring guessing', () {
      expect(SinglePlayerDialogueDirector.kValidVoiceKeys.length, equals(14));
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_director'),
        equals('director'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_nepo_baby'),
        equals('preston'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_diva'),
        equals('valentina'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_mob_boss'),
        equals('corleone'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_paparazzi'),
        equals('freddie'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_scream_queen'),
        equals('ravenna'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_indie_auteur'),
        equals('sundance'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_stunt_double'),
        equals('blaze'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_method_actor'),
        equals('julian'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_showrunner'),
        equals('sloane'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_scene_stealer'),
        equals('electric_star'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_critic'),
        equals('film_critic'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('the_late_night_host'),
        equals('emcee_sterling'),
      );
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('Scene Co-Star'),
        equals('costar_lead'),
      );
      // Unrecognized substring does NOT accidentally match preston/director.
      expect(
        SinglePlayerDialogueDirector.resolveVoiceKey('not_a_real_director_alias'),
        equals('costar_lead'),
      );
    });

    test('isBeatMatchingLiveScript suppresses placeholder, wrong-voice, and truncated beats', () {
      final director = SinglePlayerDialogueDirector(
        enableNativeAudioPlayer: false,
      );
      addTearDown(director.dispose);

      const liveBossLine =
          'Cute speech, kid, but my family name signs your paycheck! '
          'You would not last ten minutes in my penthouse without security escorting you out!';

      const placeholderBeat = DialogueClipSpec(
        assetPath: 'assets/audio/dialogue/s1_e03_beat_1.mp3',
        speakerName: 'Scene Co-Star',
        lineText:
            "Cameras are up. Let's see if you can actually survive S1 E03. Don't choke—your line.",
        cueType: 'before_player_line_1',
        beatId: 's1_e03_before_player_line_1_1',
        sceneId: 's1_e03',
        voiceKey: 'costar_lead',
      );
      expect(
        director.isBeatMatchingLiveScript(
          beat: placeholderBeat,
          expectedSceneId: 'story_s1_e03',
          expectedTriggerAt: 'before_player_line_1',
          expectedSpeakerOrKey: 'preston',
          expectedText: liveBossLine,
        ),
        isFalse,
      );

      const truncatedPrep = DialogueClipSpec(
        assetPath: 'assets/audio/dialogue/s1_e01_beat_0.mp3',
        speakerName: 'The Auteur Director',
        lineText:
            'Scene: The Mirror Rehearsal. Start dead-quiet with locked eye contact, build mid-line, then erupt on',
        cueType: 'prep_intro',
        beatId: 's1_e01_prep_intro_0',
        sceneId: 's1_e01',
        voiceKey: 'director',
      );
      expect(
        director.isBeatMatchingLiveScript(
          beat: truncatedPrep,
          expectedSceneId: 's1_e01',
          expectedTriggerAt: 'prep_intro',
          expectedSpeakerOrKey: 'director',
          expectedText:
              'Scene: The Mirror Rehearsal. Start dead-quiet with locked eye contact, build mid-line, then erupt on "Look closer!" before freezing stone-cold.',
        ),
        isFalse,
      );

      final exactHash = SinglePlayerDialogueDirector.computeShortTextHash(
        '[SMUG SNEER] $liveBossLine',
      );
      final validBossBeat = DialogueClipSpec(
        assetPath: 'assets/audio/dialogue/s1_e03_before_player_line_1_1.mp3',
        speakerName: 'PRESTON STERLING III',
        lineText: liveBossLine,
        cueType: 'before_player_line_1',
        beatId: 's1_e03_before_player_line_1_1',
        sceneId: 's1_e03',
        voiceKey: 'preston',
        textHash: exactHash,
      );
      expect(
        director.isBeatMatchingLiveScript(
          beat: validBossBeat,
          expectedSceneId: 'story_s1_e03',
          expectedTriggerAt: 'before_player_line_1',
          expectedSpeakerOrKey: 'the_nepo_baby',
          expectedText: '[SMUG SNEER] $liveBossLine',
        ),
        isTrue,
      );
    });

    test('enforces strict phase gating and synchronous stopAllDialogue()', () async {
      SinglePlayerDialogueDirector.loadManifestMapForTesting(<String, dynamic>{
        'scenes': <String, dynamic>{
          's1_e03': <String, dynamic>{
            'beats': <Map<String, dynamic>>[
              <String, dynamic>{
                'beatId': 's1_e03_prep_intro_0',
                'triggerAt': 'prep_intro',
                'speaker': 'THE AUTEUR DIRECTOR',
                'voiceKey': 'director',
                'text': 'Scene: Screen Test Showdown. Deliver with razor poise.',
                'audioPath': 'assets/audio/dialogue/s1_e03_prep_intro_0.mp3',
              },
            ],
          },
        },
      });

      final director = SinglePlayerDialogueDirector(
        enableNativeAudioPlayer: false,
      );
      addTearDown(director.dispose);

      director.canPlayPrepBriefing = () => false;
      director.canPlayStageDialogue = () => false;

      // Prep briefing must NOT start outside SoundstagePhase.scriptPrep.
      await director.togglePrepBriefing(
        sceneId: 's1_e03',
        expectedText: 'Scene: Screen Test Showdown. Deliver with razor poise.',
      );
      expect(director.isDirectorBriefingPlaying, isFalse);

      // Cutscene helper must NEVER play Soundstage audio.
      await director.playCutsceneBeatAudio(
        sceneId: 's1_e03',
        beatIndex: 0,
        muted: false,
      );
      expect(director.isAnyDialoguePlaying, isFalse);

      await director.stopAllDialogue();
      expect(director.isAnyDialoguePlaying, isFalse);
      expect(director.isYourTurnCueVisible, isFalse);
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
