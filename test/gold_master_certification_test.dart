import 'dart:convert';

import 'package:act_like_it/audio/voice_baseline.dart';
import 'package:act_like_it/auth/auth_service.dart';
import 'package:act_like_it/camera/neutral_face_baseline.dart';
import 'package:act_like_it/judging_engine.dart';
import 'package:act_like_it/offline_manager.dart';
import 'package:act_like_it/platform/cross_platform_runtime.dart';
import 'package:act_like_it/platform/pending_room_invite_controller.dart';
import 'package:act_like_it/qa/qa_overlay.dart';
import 'package:act_like_it/services/ai_failover_router.dart';
import 'package:act_like_it/story/quick_play_catalog_15.dart';
import 'package:act_like_it/story/story_catalog_35.dart';
import 'package:act_like_it/story/story_models.dart';
import 'package:act_like_it/story/story_state_manager.dart';
import 'package:act_like_it/ui/game_settings_modal.dart';
import 'package:act_like_it/ui/mode_setup_config.dart';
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

  // =========================================================================
  // GATE 9.1 — CORRUPTED SAVE-DATA RECOVERY TEST
  // =========================================================================
  group('Gold Master Gate 1 — Corrupted Save-Data Recovery', () {
    test(
      'recovers gracefully from malformed and truncated JSON in SharedPreferences',
      () async {
        final validMultiJson = jsonEncode(
          ModeSetupConfig.multiplayerDefaults()
              .copyWith(pacingMode: TakePacingMode.fixed45s)
              .toJson(),
        );

        SharedPreferences.setMockInitialValues(<String, Object>{
          'story_progress_v1_guest_local_actor': '{"current_act": 4, "broken',
          'neutral_face_baseline_v1_corrupt_actor': '{not-valid-json',
          'voice_baseline_v1_corrupt_actor': '[{"truncated": true',
          ModeSetupScope.singlePlayer.prefsKey: '{corrupted_solo_json:::',
          ModeSetupScope.multiplayer.prefsKey: validMultiJson,
        });

        // 1. StoryStateManager falls back to clean Episode 1 initial state.
        final storyState = await StoryStateManager.instance.ensureLoaded(
          forceReload: true,
        );
        expect(storyState.currentEpisodeId, equals('s1_e01'));
        expect(storyState.currentAct, equals(1));
        expect(storyState.discoveredEpisodeIds, contains('s1_e01'));

        // 2. Biometric stores return null instead of throwing FormatException.
        final corruptFace =
            await NeutralFaceBaselineStore.loadForProfile('corrupt_actor');
        final corruptVoice =
            await VoiceBaselineStore.loadForProfile('corrupt_actor');
        expect(corruptFace, isNull);
        expect(corruptVoice, isNull);

        // 3. ModeSetupController isolates per-scope corruption:
        //    corrupted singlePlayer falls back to defaults while valid multiplayer loads.
        await ModeSetupController.instance.ensureLoaded();
        expect(
          ModeSetupController.instance.singlePlayerConfig.pacingMode,
          equals(TakePacingMode.wrapWhenDone),
        );
        expect(
          ModeSetupController.instance.multiplayerConfig.pacingMode,
          equals(TakePacingMode.fixed45s),
        );
      },
    );

    test(
      'fromJson deserializers survive missing, null, and extreme fields safely',
      () {
        final profile = ActorProfileState.fromJson(<String, dynamic>{
          'birth_year': 'not_a_year',
          'ai_token_balance': -500,
          'favorite_eras': null,
          'career_xp': 'garbage',
        });
        expect(profile.birthYear, inInclusiveRange(1900, DateTime.now().year));
        expect(profile.aiTokenBalance, greaterThanOrEqualTo(0));
        expect(profile.favoriteEras, isNotEmpty);

        final story = StoryProgressState.fromJson(<String, dynamic>{
          'current_act': 999,
          'best_episode_scores': <String, dynamic>{
            's1_e01': double.nan,
            's1_e02': 82.5,
          },
          'updated_at': 'not-an-iso-date',
        });
        expect(story.currentAct, equals(5));
        expect(story.bestEpisodeScores.containsKey('s1_e01'), isFalse);
        expect(story.bestEpisodeScores['s1_e02'], closeTo(82.5, 0.001));

        final face = NeutralFaceBaseline.fromJson(<String, dynamic>{
          'restingSmileProb': double.nan,
          'restingHeadPitch': 999.0,
          'sampleCount': 0,
          'isCustomCalibrated': true,
        });
        expect(face.restingSmileProb.isFinite, isTrue);
        expect(face.restingHeadPitch, inInclusiveRange(-45.0, 45.0));
        expect(face.isVerifiedHardwareCalibrated, isFalse);

        final voice = VoiceBaseline.fromJson(<String, dynamic>{
          'ambientNoiseDb': double.infinity,
          'normalSpeechDb': 'oops',
          'peakProjectionDb': 500.0,
          'sampleCount': -10,
          'isCustomCalibrated': true,
        });
        expect(voice.ambientNoiseDb.isFinite, isTrue);
        expect(voice.peakProjectionDb, inInclusiveRange(-35.0, 0.0));
        expect(voice.isVerifiedHardwareCalibrated, isFalse);

        final queued = QueuedOfflinePerformance.fromJson(<String, dynamic>{
          'id': 'offline_recovery_01',
        });
        expect(queued.id, equals('offline_recovery_01'));
        expect(queued.status, equals('queued_offline'));
        expect(queued.peerScore100.isFinite, isTrue);

        final modeCfg = ModeSetupConfig.fromJson(
          <String, dynamic>{
            'pacingMode': 'unknown_mode',
            'guidanceLevel': 12345,
            'aiJudgingEnabled': false,
            'peerJudgingEnabled': false,
            'socialJudgingEnabled': false,
          },
          scope: ModeSetupScope.singlePlayer,
        );
        expect(modeCfg.pacingMode, equals(TakePacingMode.wrapWhenDone));
        expect(modeCfg.aiJudgingEnabled, isTrue);
      },
    );
  });

  // =========================================================================
  // GATE 9.2 — PROFILE ISOLATION & ACCOUNT DELETION TEST
  // =========================================================================
  group('Gold Master Gate 2 — Profile Isolation & Biometric Purge', () {
    test(
      'isolates facial and voice baselines per profile and purges only target profile',
      () async {
        const profileA = 'actor_profile_alpha_001';
        const profileB = 'actor_profile_beta_002';

        const faceA = NeutralFaceBaseline(
          restingSmileProb: 0.14,
          restingLeftEyeOpen: 0.88,
          restingRightEyeOpen: 0.87,
          restingBrowGap: 0.34,
          restingMouthAperture: 0.06,
          restingHeadPitch: 2.0,
          restingHeadYaw: -1.5,
          restingHeadRoll: 0.5,
          restingFaceWidthRatio: 0.44,
          calibratedAtIso: '2026-12-20T12:00:00.000Z',
          sampleCount: 18,
          isCustomCalibrated: true,
        );

        const faceB = NeutralFaceBaseline(
          restingSmileProb: 0.31,
          restingLeftEyeOpen: 0.94,
          restingRightEyeOpen: 0.93,
          restingBrowGap: 0.28,
          restingMouthAperture: 0.09,
          restingHeadPitch: -3.0,
          restingHeadYaw: 2.5,
          restingHeadRoll: -1.0,
          restingFaceWidthRatio: 0.38,
          calibratedAtIso: '2026-12-21T15:30:00.000Z',
          sampleCount: 24,
          isCustomCalibrated: true,
        );

        final voiceA = VoiceBaseline(
          ambientNoiseDb: -51.0,
          normalSpeechDb: -22.5,
          peakProjectionDb: -6.0,
          dynamicRangeDb: 16.5,
          recommendedMicGain: 1.05,
          calibratedAt: DateTime.utc(2026, 12, 20, 12),
          sampleCount: 20,
          isCustomCalibrated: true,
        );

        final voiceB = VoiceBaseline(
          ambientNoiseDb: -44.0,
          normalSpeechDb: -19.0,
          peakProjectionDb: -4.5,
          dynamicRangeDb: 14.5,
          recommendedMicGain: 0.92,
          calibratedAt: DateTime.utc(2026, 12, 21, 15, 30),
          sampleCount: 26,
          isCustomCalibrated: true,
        );

        await NeutralFaceBaselineStore.saveForProfile(profileA, faceA);
        await NeutralFaceBaselineStore.saveForProfile(profileB, faceB);
        await VoiceBaselineStore.saveForProfile(profileA, voiceA);
        await VoiceBaselineStore.saveForProfile(profileB, voiceB);

        final loadedFaceA =
            await NeutralFaceBaselineStore.loadForProfile(profileA);
        final loadedFaceB =
            await NeutralFaceBaselineStore.loadForProfile(profileB);
        final loadedVoiceA = await VoiceBaselineStore.loadForProfile(profileA);
        final loadedVoiceB = await VoiceBaselineStore.loadForProfile(profileB);

        expect(loadedFaceA, isNotNull);
        expect(loadedFaceB, isNotNull);
        expect(loadedFaceA!.restingSmileProb, closeTo(0.14, 0.001));
        expect(loadedFaceB!.restingSmileProb, closeTo(0.31, 0.001));
        expect(loadedFaceA.sampleCount, equals(18));
        expect(loadedFaceB.sampleCount, equals(24));

        expect(loadedVoiceA, isNotNull);
        expect(loadedVoiceB, isNotNull);
        expect(loadedVoiceA!.ambientNoiseDb, closeTo(-51.0, 0.01));
        expect(loadedVoiceB!.ambientNoiseDb, closeTo(-44.0, 0.01));

        // Purge Profile A (Account / Biometric Deletion) — Profile B MUST remain intact.
        await NeutralFaceBaselineStore.clearForProfile(profileA);
        await VoiceBaselineStore.purgeForProfile(profileA);

        expect(
          await NeutralFaceBaselineStore.loadForProfile(profileA),
          isNull,
        );
        expect(
          await VoiceBaselineStore.loadForProfile(profileA),
          isNull,
        );

        final survivingFaceB =
            await NeutralFaceBaselineStore.loadForProfile(profileB);
        final survivingVoiceB =
            await VoiceBaselineStore.loadForProfile(profileB);
        expect(survivingFaceB, isNotNull);
        expect(survivingFaceB!.restingSmileProb, closeTo(0.31, 0.001));
        expect(survivingVoiceB, isNotNull);
        expect(survivingVoiceB!.ambientNoiseDb, closeTo(-44.0, 0.01));
      },
    );
  });

  // =========================================================================
  // GATE 9.3 — ANTI-CHEESE & SCORING MATH BOUNDARY TEST
  // =========================================================================
  group('Gold Master Gate 3 — Anti-Cheese & Scoring Math Boundaries', () {
    test(
      'enforces hard anti-cheese caps on camera-away and silent takes',
      () {
        const inflatedReport = AiTelemetricsReport(
          overallAiScore: 98.0,
          compositeAiScore: 98.0,
          facialExpressionScore: 97.0,
          vocalCadenceScore: 96.0,
          directorCueFidelity: 95.0,
          facialKinesiologyScore: 97.0,
          ocularFidelityScore: 96.0,
          vocalProsodyScore: 96.0,
          somaticTensionScore: 95.0,
          curveballAdaptationScore: 95.0,
          directorCritique: 'Raw over-generous LLM score.',
        );

        // Guardrail #1: Camera-away (facePresenceRatio < 0.25) caps <= 42.0.
        final cameraAway = inflatedReport.sanitizeAndGround(
          recordedDurationMs: 12000,
          avgDecibels: -18.0,
          mandatoryCue: 'Hold eye contact.',
          facialTelemetrySummary: <String, dynamic>{
            'available': true,
            'sampleCount': 12,
            'facePresenceRatio': 0.10,
            'mouthActivityScore': 25.0,
            'browTensionVariance': 0.02,
            'smileRange': <String, dynamic>{'variance': 0.02},
          },
          audioProsodySummary: <String, dynamic>{
            'available': true,
            'sampleCount': 20,
            'activeSpeechRatio': 0.72,
            'calibratedNoiseFloorDbfs': -50.0,
          },
        );
        expect(cameraAway.compositeAiScore, lessThanOrEqualTo(42.0));
        expect(cameraAway.overallAiScore, lessThanOrEqualTo(42.0));

        // Guardrail #2: Silent audio take (activeSpeechRatio < 0.15) caps <= 28.0 (and <= 38.0).
        final silentTake = inflatedReport.sanitizeAndGround(
          recordedDurationMs: 12000,
          avgDecibels: -20.0,
          mandatoryCue: 'Project on the final line.',
          facialTelemetrySummary: <String, dynamic>{
            'available': true,
            'sampleCount': 12,
            'facePresenceRatio': 0.92,
            'mouthActivityScore': 28.0,
            'browTensionVariance': 0.02,
            'smileRange': <String, dynamic>{'variance': 0.02},
          },
          audioProsodySummary: <String, dynamic>{
            'available': true,
            'sampleCount': 20,
            'activeSpeechRatio': 0.04,
            'calibratedNoiseFloorDbfs': -50.0,
          },
        );
        expect(silentTake.compositeAiScore, lessThanOrEqualTo(28.0));
        expect(silentTake.overallAiScore, lessThanOrEqualTo(38.0));
      },
    );

    test(
      'clamps NaN, Infinity, and extreme telemetry values to finite [0, 100] outputs',
      () {
        const hostileReport = AiTelemetricsReport(
          overallAiScore: double.nan,
          compositeAiScore: double.infinity,
          facialExpressionScore: double.negativeInfinity,
          vocalCadenceScore: 9999.0,
          directorCueFidelity: -500.0,
          facialKinesiologyScore: double.nan,
          ocularFidelityScore: double.infinity,
          vocalProsodyScore: double.negativeInfinity,
          somaticTensionScore: 500.0,
          curveballAdaptationScore: -999.0,
          directorCritique: 'Boundary test.',
        );

        final sanitized = hostileReport.sanitizeAndGround(
          recordedDurationMs: 10000,
          avgDecibels: double.nan,
          mandatoryCue: 'Stay grounded.',
          facialTelemetrySummary: <String, dynamic>{
            'available': true,
            'sampleCount': 10,
            'facePresenceRatio': double.nan,
            'mouthActivityScore': double.infinity,
            'browTensionVariance': double.negativeInfinity,
            'smileRange': <String, dynamic>{'variance': double.nan},
          },
          audioProsodySummary: <String, dynamic>{
            'available': true,
            'sampleCount': 15,
            'activeSpeechRatio': double.nan,
            'calibratedNoiseFloorDbfs': double.nan,
          },
        );

        final scores = <double>[
          sanitized.overallAiScore,
          sanitized.compositeAiScore,
          sanitized.facialKinesiologyScore,
          sanitized.ocularFidelityScore,
          sanitized.vocalProsodyScore,
          sanitized.somaticTensionScore,
          sanitized.curveballAdaptationScore,
        ];
        for (final score in scores) {
          expect(score.isFinite, isTrue);
          expect(score, inInclusiveRange(0.0, 100.0));
        }
        // NaN facePresenceRatio / activeSpeechRatio must default to 0.0 and trigger anti-cheese caps.
        expect(sanitized.compositeAiScore, lessThanOrEqualTo(28.0));
      },
    );

    test(
      'GameSettingsConfig dynamic judging weight normalization always sums to 100.0%',
      () {
        final combinations = <List<bool>>[
          <bool>[true, false, false],
          <bool>[false, true, false],
          <bool>[false, false, true],
          <bool>[true, true, false],
          <bool>[true, false, true],
          <bool>[false, true, true],
          <bool>[true, true, true],
          <bool>[false, false, false], // safety fallback -> 100% AI
        ];

        for (final combo in combinations) {
          final cfg = GameSettingsConfig(
            aiTelemetricsEnabled: combo[0],
            peerJudgingEnabled: combo[1],
            socialJudgingEnabled: combo[2],
          );
          final sumPct =
              cfg.actualAiWeight + cfg.actualPeerWeight + cfg.actualSocialWeight;
          final sumFrac = cfg.normalizedAiWeightFraction +
              cfg.normalizedPeerWeightFraction +
              cfg.normalizedSocialWeightFraction;

          expect(sumPct, closeTo(100.0, 0.001));
          expect(sumFrac, closeTo(1.0, 0.001));
          expect(cfg.actualAiWeight, inInclusiveRange(0.0, 100.0));
          expect(cfg.actualPeerWeight, inInclusiveRange(0.0, 100.0));
          expect(cfg.actualSocialWeight, inInclusiveRange(0.0, 100.0));
        }
      },
    );
  });

  // =========================================================================
  // GATE 9.4 — AI FAILOVER MALFORMED PAYLOAD & <think> STRIPPING TEST
  // =========================================================================
  group('Gold Master Gate 4 — AI Failover & <think> Stripping', () {
    test(
      'strips <think> reasoning blocks, markdown fences, and trailing commas',
      () {
        const rawPayload = '''
<think>
Let me reason about this take: {"fake_thought_key": 12}
I should not leak this reasoning block.
</think>
```json
{
  "overallAiScore": 86.5,
  "directorCritique": "Electric eye-line lock on the turn.",
  "scoringTier": "70-89_AVERAGE_ATTEMPT",
}
```
''';
        final parsed = AiFailoverRouter.parseStructuredPayloadForTest(
          rawPayload,
        );
        expect(parsed['overallAiScore'], closeTo(86.5, 0.001));
        expect(
          parsed['directorCritique'],
          equals('Electric eye-line lock on the turn.'),
        );
        expect(parsed.containsKey('fake_thought_key'), isFalse);
      },
    );

    test(
      'skips Gemini thought parts and strips Groq/OpenRouter <think> blocks',
      () {
        final geminiBody = jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'thought': true,
                    'text': '{"leaked": true, "overallAiScore": 1}',
                  },
                  <String, dynamic>{
                    'text':
                        '{"overallAiScore": 91.0, "directorCritique": "Oscar-ready climax."}',
                  },
                ],
              },
            },
          ],
        });

        final geminiParsed = AiFailoverRouter.parseGeminiEnvelopeForTest(
          geminiBody,
        );
        expect(geminiParsed['overallAiScore'], closeTo(91.0, 0.001));
        expect(geminiParsed.containsKey('leaked'), isFalse);

        final openAiBody = jsonEncode(<String, dynamic>{
          'choices': <Map<String, dynamic>>[
            <String, dynamic>{
              'message': <String, dynamic>{
                'content':
                    '<think>Analyzing vocal dynamics...</think>{"overallAiScore": 84.0, "directorCritique": "Crisp projection."}',
              },
            },
          ],
        });

        final openAiParsed = AiFailoverRouter.parseOpenAiEnvelopeForTest(
          openAiBody,
        );
        expect(openAiParsed['overallAiScore'], closeTo(84.0, 0.001));
        expect(openAiParsed['directorCritique'], equals('Crisp projection.'));
      },
    );

    test(
      'rejects truncated or empty payloads with FormatException and preserves router ceilings',
      () {
        expect(
          () => AiFailoverRouter.parseStructuredPayloadForTest(
            '{"overallAiScore": 88, "directorCritique": "truncated',
          ),
          throwsFormatException,
        );
        expect(
          () => AiFailoverRouter.parseStructuredPayloadForTest(
            '<think>Only internal reasoning and no JSON output</think>',
          ),
          throwsFormatException,
        );
        expect(
          () => AiFailoverRouter.parseStructuredPayloadForTest('   '),
          throwsFormatException,
        );

        expect(AiFailoverRouter.kMaxOutputTokens, equals(4096));
        expect(
          AiFailoverRouter.kUpstreamHttpTimeout,
          equals(const Duration(seconds: 30)),
        );
      },
    );
  });

  // =========================================================================
  // GATE 9.5 — SECURITY & QA STATE-DUMP REDACTION TEST
  // =========================================================================
  group('Gold Master Gate 5 — Security & QA State-Dump Redaction', () {
    test(
      'recursively redacts token, password, secret, api_key, and auth fields while preserving safe telemetry',
      () async {
        final rawDump = <String, dynamic>{
          'active_route': '/soundstage',
          'camera_fps': 30,
          'access_token': 'eyJhbGciOiJIUzI1NiJ9.secret',
          'user_password': 'hunter2-secret-password',
          'client_secret': 'livekit_secret_xyz',
          'gemini_api_key': 'AIzaSyFakeKeyForRedactionTest',
          'auth_header': 'Bearer super-secret-bearer',
          'nested_config': <String, dynamic>{
            'theme_mode': 'midnight_premiere',
            'jwt_session': 'sess_999',
            'nested_password_hash': 'bcrypt_hash',
            'nested_auth_state': 'authenticated_token',
          },
          'items': <dynamic>[
            <String, dynamic>{
              'label': 'scene_card',
              'api_key_override': 'should_be_masked',
            },
          ],
        };

        final sanitized = QaTelemetryRepository.sanitizeStateDumpMap(rawDump);

        expect(sanitized['active_route'], equals('/soundstage'));
        expect(sanitized['camera_fps'], equals(30));
        expect(sanitized['access_token'], equals('<redacted>'));
        expect(sanitized['user_password'], equals('<redacted>'));
        expect(sanitized['client_secret'], equals('<redacted>'));
        expect(sanitized['gemini_api_key'], equals('<redacted>'));
        expect(sanitized['auth_header'], equals('<redacted>'));

        final nested = sanitized['nested_config'] as Map<String, dynamic>;
        expect(nested['theme_mode'], equals('midnight_premiere'));
        expect(nested['jwt_session'], equals('<redacted>'));
        expect(nested['nested_password_hash'], equals('<redacted>'));
        expect(nested['nested_auth_state'], equals('<redacted>'));

        final items = sanitized['items'] as List<dynamic>;
        final firstItem = items.first as Map<String, dynamic>;
        expect(firstItem['label'], equals('scene_card'));
        expect(firstItem['api_key_override'], equals('<redacted>'));

        // End-to-end SharedPreferences dump redaction check.
        SharedPreferences.setMockInitialValues(<String, Object>{
          'custom_api_key': 'secret-value-123',
          'oauth_token_cache': 'tok-abc',
          'user_auth_session': 'sess-xyz',
          'safe_ui_flag': true,
        });
        final fullDump = await QaTelemetryRepository.buildLocalStateDump(
          testerNote: 'Gold Master security verification',
          activeRoute: '/dashboard',
        );
        final prefsMap =
            fullDump['shared_preferences_dump'] as Map<String, dynamic>;
        expect(prefsMap['custom_api_key'], equals('<redacted>'));
        expect(prefsMap['oauth_token_cache'], equals('<redacted>'));
        expect(prefsMap['user_auth_session'], equals('<redacted>'));
        expect(prefsMap['safe_ui_flag'], isTrue);
      },
    );
  });

  // =========================================================================
  // GATE 9.6 — DEEP-LINK & ROOM-CODE FUZZ TEST
  // =========================================================================
  group('Gold Master Gate 6 — Deep-Link & Room-Code Fuzzing', () {
    test('parses canonical deep links and rejects malformed or XSS payloads', () {
      const validCases = <String, String>{
        '/room/123456': '123456',
        '/room/123456/': '123456',
        '/room/123456?utm_source=share': '123456',
        'https://act-like-it.vercel.app/room/654321': '654321',
        '?room=654321': '654321',
        '/join?room=000001': '000001',
        '/#/room/998877': '998877',
        '#/room/112233': '112233',
      };

      validCases.forEach((input, expected) {
        expect(
          PendingRoomInviteController.parseRoomCode(input),
          equals(expected),
          reason: 'PendingRoomInviteController failed valid input: $input',
        );
        expect(
          CrossPlatformRuntime.extractRoomCodeFromUrl(input),
          equals(expected),
          reason: 'CrossPlatformRuntime failed valid input: $input',
        );
      });

      final invalidInputs = <String?>[
        null,
        '',
        '   ',
        '/',
        '/room/',
        '/room/12345',
        '/room/1234567',
        '?room=1234567',
        '1234567',
        '/room/123456abc',
        '#/room/1234567',
        '/room/abcdef',
        '/room/123456<script>',
        '/?room=654321;DROP TABLE rooms',
        '/?room=<script>alert(1)</script>',
        'javascript:alert(1)',
        'https://act-like-it.vercel.app/?room=DROP%20TABLE',
        '/join?room=12-34',
      ];

      for (final raw in invalidInputs) {
        expect(
          PendingRoomInviteController.parseRoomCode(raw),
          isNull,
          reason: 'Expected null for invalid deep-link input: $raw',
        );
        if (raw != null) {
          expect(
            CrossPlatformRuntime.extractRoomCodeFromUrl(raw),
            isNull,
            reason:
                'Expected null from CrossPlatformRuntime for invalid input: $raw',
          );
        }
      }

      // Any non-null output across arbitrary fuzz strings must strictly be 6 ASCII digits.
      final strictSixDigits = RegExp(r'^[0-9]{6}$');
      final fuzzInputs = <String>[
        '/room/123456<script>',
        '/?room=654321;DROP TABLE rooms',
        'https://act-like-it.vercel.app/room/042099?utm=test',
        '///room///111222///extra',
      ];
      for (final raw in fuzzInputs) {
        final parsed = PendingRoomInviteController.parseRoomCode(raw);
        if (parsed != null) {
          expect(strictSixDigits.hasMatch(parsed), isTrue);
        }
      }
    });
  });

  // =========================================================================
  // GATE 9.7 — PUBLIC COPY & ASSET INTEGRITY TEST
  // =========================================================================
  group('Gold Master Gate 7 — Public Copy & Catalog Integrity', () {
    test(
      'verifies 35 unique Story Mode IDs, 15 unique Quick Play IDs, and zero forbidden copy',
      () {
        // 1. Story Mode Season 1: exactly 35 unique IDs `s1_e01`..`s1_e35`.
        expect(kSeason1Episodes.length, equals(35));
        final storyIds = kSeason1Episodes.map((e) => e.id).toSet();
        expect(storyIds.length, equals(35));
        for (int i = 1; i <= 35; i++) {
          final expectedId = 's1_e${i.toString().padLeft(2, '0')}';
          expect(storyIds.contains(expectedId), isTrue);
        }

        // 2. Quick Play Catalog: exactly 15 unique IDs (5 easy, 5 medium, 5 hard).
        expect(kQuickPlayCatalog15.length, equals(15));
        final quickPlayIds = kQuickPlayCatalog15.map((s) => s.id).toSet();
        expect(quickPlayIds.length, equals(15));
        expect(
          QuickPlayCatalog.byDifficulty(QuickPlayDifficulty.easy).length,
          equals(5),
        );
        expect(
          QuickPlayCatalog.byDifficulty(QuickPlayDifficulty.medium).length,
          equals(5),
        );
        expect(
          QuickPlayCatalog.byDifficulty(QuickPlayDifficulty.hard).length,
          equals(5),
        );

        // 3. Zero forbidden internal/placeholder copy across all player-facing catalog text.
        const forbiddenTokens = <String>[
          '2.5d',
          's.o.a. alpha',
          'lorem ipsum',
          'todo',
        ];

        void assertCleanPublicCopy(String sourceId, List<String> fields) {
          for (final text in fields) {
            expect(text.trim(), isNotEmpty, reason: 'Empty field in $sourceId');
            final lower = text.toLowerCase();
            for (final forbidden in forbiddenTokens) {
              expect(
                lower.contains(forbidden),
                isFalse,
                reason: 'Forbidden token "$forbidden" found in $sourceId: $text',
              );
            }
          }
        }

        for (final ep in kSeason1Episodes) {
          assertCleanPublicCopy(ep.id, <String>[
            ep.actTitle,
            ep.title,
            ep.subtitle,
            ep.sceneTitle,
            ep.filmOrSeriesParody,
            ep.roleName,
            ep.scriptWithCues,
            ep.directorCue,
            ep.emotionalTarget,
            ep.improvCurveball,
          ]);
        }

        for (final qp in kQuickPlayCatalog15) {
          assertCleanPublicCopy(qp.id, <String>[
            qp.title,
            qp.roleName,
            qp.parodyGenre,
            qp.targetEmotion,
            qp.scriptWithCues,
            qp.directorCue,
            qp.improvCurveball,
          ]);
        }
      },
    );
  });
}
