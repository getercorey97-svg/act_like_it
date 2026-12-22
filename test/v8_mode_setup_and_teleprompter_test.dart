import 'package:act_like_it/camera/voice_teleprompter_aligner.dart';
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

  group('v8.0 Part 1 — ModeSetupConfig & Verified 8-Tutorial Registry', () {
    test('maps every FeatureTutorialKey 1:1 to assets/tutorials/ .webp and .mp4',
        () {
      expect(kFeatureTutorialRegistry.length, equals(8));
      for (final key in FeatureTutorialKey.values) {
        final spec = kFeatureTutorialRegistry[key];
        expect(spec, isNotNull);
        expect(spec!.stillAssetPath.startsWith('assets/tutorials/tut_'), isTrue);
        expect(spec.stillAssetPath.endsWith('.webp'), isTrue);
        expect(spec.videoAssetPath.startsWith('assets/tutorials/tut_'), isTrue);
        expect(spec.videoAssetPath.endsWith('.mp4'), isTrue);
      }
    });

    test('Solo defaults to Wrap-When-Done and Multiplayer defaults to Fixed 30s',
        () {
      final solo = ModeSetupConfig.singlePlayerDefaults();
      final multi = ModeSetupConfig.multiplayerDefaults();

      expect(solo.pacingMode, equals(TakePacingMode.wrapWhenDone));
      expect(solo.pacingMode.isWrapWhenDone, isTrue);
      expect(solo.teleprompterPlacement,
          equals(TeleprompterPlacement.underLensStrip));
      expect(solo.normalizedAiPct, equals(100));
      expect(solo.normalizedPeerPct, equals(0));
      expect(solo.normalizedSocialPct, equals(0));

      expect(multi.pacingMode, equals(TakePacingMode.fixed30s));
      expect(multi.pacingMode.isFixedTimer, isTrue);
      expect(multi.pacingMode.fixedDurationSeconds, equals(30));
      expect(multi.directorTwistCardsEnabled, isTrue);
      expect(multi.audienceHypeDeckEnabled, isTrue);
    });

    test('dynamic judging normalization always sums to 100% and never allows all 3 OFF',
        () {
      final multi = ModeSetupConfig.multiplayerDefaults();

      final allThree = multi.copyWith(
        aiJudgingEnabled: true,
        peerJudgingEnabled: true,
        socialJudgingEnabled: true,
      );
      expect(
        allThree.normalizedAiPct +
            allThree.normalizedPeerPct +
            allThree.normalizedSocialPct,
        equals(100),
      );
      expect(allThree.normalizedAiPct, equals(50));
      expect(allThree.normalizedPeerPct, equals(35));
      expect(allThree.normalizedSocialPct, equals(15));

      final aiAndPeer = multi.copyWith(
        aiJudgingEnabled: true,
        peerJudgingEnabled: true,
        socialJudgingEnabled: false,
      );
      expect(
        aiAndPeer.normalizedAiPct + aiAndPeer.normalizedPeerPct,
        equals(100),
      );
      expect(aiAndPeer.normalizedAiPct, equals(59));
      expect(aiAndPeer.normalizedPeerPct, equals(41));

      final guarded = multi.copyWith(
        aiJudgingEnabled: false,
        peerJudgingEnabled: false,
        socialJudgingEnabled: false,
      );
      expect(guarded.aiJudgingEnabled, isTrue);
      expect(guarded.normalizedAiPct, equals(100));
    });

    test('computeWrapSafetyCeilingSeconds clamps cleanly between 24s and 90s',
        () {
      final solo = ModeSetupConfig.singlePlayerDefaults();
      expect(
        solo.computeWrapSafetyCeilingSeconds(
          playerWordCount: 10,
          coStarAudioSeconds: 0.0,
        ),
        equals(24),
      );
      expect(
        solo.computeWrapSafetyCeilingSeconds(
          playerWordCount: 44,
          coStarAudioSeconds: 6.0,
        ),
        equals(36),
      );
      expect(
        solo.computeWrapSafetyCeilingSeconds(
          playerWordCount: 300,
          coStarAudioSeconds: 12.0,
        ),
        equals(90),
      );

      final fixed = solo.copyWith(pacingMode: TakePacingMode.standardTimed);
      expect(
        fixed.computeWrapSafetyCeilingSeconds(
          playerWordCount: 120,
          coStarAudioSeconds: 8.0,
        ),
        equals(30),
      );
    });

    test('persists and reloads ModeSetupConfig cleanly across scopes', () async {
      final customSolo = ModeSetupConfig.singlePlayerDefaults().copyWith(
        guidanceLevel: StageGuidanceLevel.minimal,
        stoneFacedHazardEnabled: true,
        teleprompterPlacement: TeleprompterPlacement.lowerThirdClassic,
      );
      await ModeSetupController.instance
          .updateConfig(ModeSetupScope.singlePlayer, customSolo);

      final loaded = ModeSetupController.instance
          .activeConfigFor(ModeSetupScope.singlePlayer);
      expect(loaded.guidanceLevel, equals(StageGuidanceLevel.minimal));
      expect(loaded.stoneFacedHazardEnabled, isTrue);
      expect(
        loaded.teleprompterPlacement,
        equals(TeleprompterPlacement.lowerThirdClassic),
      );
      expect(loaded.pacingMode.fixedSeconds, isNull);
      expect(loaded.pacingMode.shortChip, equals('WRAP WHEN DONE'));
      expect(loaded.duetSplitScreenEnabled, isFalse);

      final duetMulti = ModeSetupConfig.multiplayerDefaults().copyWith(
        multiplayerFormat: MultiplayerFormatOption.screenTestDuet,
      );
      expect(duetMulti.duetSplitScreenEnabled, isTrue);
      expect(duetMulti.pacingMode.fixedSeconds, equals(30));
      expect(duetMulti.pacingMode.shortChip, equals('FIXED 30s'));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ModeSetupScope.singlePlayer.prefsKey), isNotNull);
    });
  });

  group('v8.0 Part 3 — 3-Band Pause Coaching, Curveball Midpoint & Beat Icons',
      () {
    test('enforces calm 3-band silence coaching and suppresses during Co-Star',
        () {
      final aligner = VoiceTeleprompterAligner();
      addTearDown(aligner.dispose);

      aligner.prepareScript(
        'Look me in the eyes right now. Tell me the truth before the doors lock forever. You never expected me to find the vault key, did you?',
        takeDurationMs: 30000,
      );

      // Suppressed completely during Co-Star turn
      aligner.debugSimulateSilenceTickMs(4000, isCoStarSpeaking: true);
      expect(aligner.pauseBand, equals(TeleprompterPauseBand.none));
      expect(aligner.deadAirSeconds, equals(0.0));
      expect(aligner.theatricalPauseCount, equals(0));

      // Band 1: 0.4s - 1.8s => theatricalBeat, zero dead air
      aligner.debugSimulateSilenceTickMs(600);
      expect(aligner.pauseBand, equals(TeleprompterPauseBand.theatricalBeat));
      expect(aligner.theatricalPauseCount, equals(1));
      expect(aligner.deadAirSeconds, equals(0.0));

      // Band 2: 1.8s - 3.0s => neutralHold, zero dead air
      aligner.debugSimulateSilenceTickMs(1500);
      expect(aligner.pauseBand, equals(TeleprompterPauseBand.neutralHold));
      expect(aligner.deadAirSeconds, equals(0.0));

      // Band 3: > 3.0s => stallWarning, only excess over 3.0s counted in deadAir
      aligner.debugSimulateSilenceTickMs(1500); // total 3600ms => 600ms excess
      expect(aligner.pauseBand, equals(TeleprompterPauseBand.stallWarning));
      expect(aligner.deadAirSeconds, closeTo(0.6, 0.05));
    });

    test('locates a natural midpoint sentence boundary for Improv Curveball',
        () {
      final aligner = VoiceTeleprompterAligner();
      addTearDown(aligner.dispose);

      aligner.prepareScript(
        'We waited twelve long years for this moment. Nobody inside the penthouse knows we are already on the roof. Check the radio channel and hold your breath until the siren clears.',
        takeDurationMs: 30000,
      );

      final boundaryIdx = aligner.midpointSentenceBoundaryTokenIndex;
      expect(boundaryIdx, isNotNull);
      final tokenText = aligner.tokens[boundaryIdx!].displayText;
      expect(tokenText.endsWith('.'), isTrue);
    });

    test('maps verbose bracketed stage cues into compact glanceable beat icons',
        () {
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[WHISPER SOFTLY]'),
        equals('↓ WHISPER'),
      );
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[ROAR WITH FURY]'),
        equals('↑ PROJECT'),
      );
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[LOCK DEAD-EYED ON LENS]'),
        equals('👁 LENS'),
      );
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[LEAN CLOSER INTO FRAME]'),
        equals('↗ LEAN IN'),
      );
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[1-SECOND SILENT BEAT]'),
        equals('⏸ 1s BEAT'),
      );
      expect(
        ZeroLagTeleprompter.mapStageCueToBeatIcon('[HOLD STONE DEADPAN]'),
        equals('😐 HOLD'),
      );
    });
  });
}
