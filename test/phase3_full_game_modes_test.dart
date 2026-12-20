import 'package:act_like_it/dojo/acting_warmup_dojo_screen.dart';
import 'package:act_like_it/multiplayer/cast_superlatives_screen.dart';
import 'package:act_like_it/multiplayer/directors_twist_overlay.dart';
import 'package:act_like_it/profile/actor_skill_radar_widget.dart';
import 'package:act_like_it/social/premiere_reel_card_exporter.dart';
import 'package:act_like_it/story/daily_call_sheet_screen.dart';
import 'package:act_like_it/ui/custom_scene_studio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Phase 3 — Daily Call Sheet Deterministic UTC Seeding & Streak', () {
    test('produces identical audition for the same UTC day and rotates on next day', () {
      final DateTime dayA1 = DateTime.utc(2026, 12, 20, 2, 15);
      final DateTime dayA2 = DateTime.utc(2026, 12, 20, 22, 45);
      final DateTime dayB = DateTime.utc(2026, 12, 21, 0, 5);

      final specA1 = DailyCallSheetService.getTodaysAudition(dayA1);
      final specA2 = DailyCallSheetService.getTodaysAudition(dayA2);
      final specB = DailyCallSheetService.getTodaysAudition(dayB);

      expect(specA1.dateKeyUtc, equals('2026-12-20'));
      expect(specA1.seedHash, equals(specA2.seedHash));
      expect(specA1.prompt.id, equals(specA2.prompt.id));
      expect(specB.dateKeyUtc, equals('2026-12-21'));
      expect(specB.seedHash, isNot(equals(specA1.seedHash)));
    });
  });

  group('Phase 3 — 5-Pillar Skill Radar & Rank Progression', () {
    test('defines ordered 5-tier career rank ladder with unlockable milestones', () {
      expect(ActorCareerRank.values.length, equals(5));
      expect(ActorCareerRank.extra.minTakesRequired, equals(0));
      expect(ActorCareerRank.dayPlayer.minTakesRequired, equals(3));
      expect(ActorCareerRank.supportingLead.minTakesRequired, equals(8));
      expect(ActorCareerRank.boxOfficeDraw.minTakesRequired, equals(15));
      expect(ActorCareerRank.aListLegend.minTakesRequired, equals(25));
      expect(kActorCareerUnlockables, isNotEmpty);
    });

    testWidgets('pumps ActorSkillRadarWidget cleanly without exceptions', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            backgroundColor: Color(0xFF07090E),
            body: SingleChildScrollView(
              child: ActorSkillRadarWidget(profileId: 'ci_test_actor'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(ActorSkillRadarWidget), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 3 — Zero-Token Acting Warm-Up Dojo (On-Device)', () {
    test('maps scores accurately to S / A / B / C grades with 3 drills', () {
      expect(DojoDrillType.values.length, equals(3));
      expect(DojoDrillResult.gradeForScore(95.0), equals('S'));
      expect(DojoDrillResult.gradeForScore(90.0), equals('S'));
      expect(DojoDrillResult.gradeForScore(82.0), equals('A'));
      expect(DojoDrillResult.gradeForScore(78.0), equals('A'));
      expect(DojoDrillResult.gradeForScore(68.0), equals('B'));
      expect(DojoDrillResult.gradeForScore(52.0), equals('C'));
    });
  });

  group('Phase 3 — Director\'s Twist Tarot Deck & Cut-In Overlay', () {
    test('contains 6 twist cards and resolves votes accurately', () {
      expect(kDirectorsTwistCards.length, equals(6));
      final winner = resolveWinningDirectorsTwist(<String, int>{
        'whisper_only': 1,
        'deadpan_robot': 4,
        'zero_blinking': 2,
      });
      expect(winner, isNotNull);
      expect(winner!.id, equals('deadpan_robot'));
      expect(resolveDirectorsTwistCard('Deadpan Robot')?.id, equals('deadpan_robot'));
    });

    testWidgets('pumps DirectorsTwistComicSlashOverlay without blocking touches', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: <Widget>[
                DirectorsTwistComicSlashOverlay(
                  twist: kDirectorsTwistCards.first,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(IgnorePointer), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 3 — Cast Superlatives & Duet Co-Star Chemistry %', () {
    test('awards all 4 trophies to the correct telemetry leaders', () {
      const cast = <CastMemberTelemetrySnapshot>[
        CastMemberTelemetrySnapshot(
          profileId: 'p1',
          stageHandle: 'Stealer',
          avatarId: 'method_marcus',
          compositeScore: 95.0,
          deadpanControlScore: 70.0,
          twistCurveballScore: 75.0,
          vocalCommandScore: 80.0,
        ),
        CastMemberTelemetrySnapshot(
          profileId: 'p2',
          stageHandle: 'IceQueen',
          avatarId: 'scream_queen',
          compositeScore: 82.0,
          deadpanControlScore: 98.0,
          twistCurveballScore: 72.0,
          vocalCommandScore: 76.0,
        ),
        CastMemberTelemetrySnapshot(
          profileId: 'p3',
          stageHandle: 'TwistKing',
          avatarId: 'the_director',
          compositeScore: 84.0,
          deadpanControlScore: 74.0,
          twistCurveballScore: 96.0,
          vocalCommandScore: 79.0,
        ),
        CastMemberTelemetrySnapshot(
          profileId: 'p4',
          stageHandle: 'BoomVoice',
          avatarId: 'oscar_titan',
          compositeScore: 80.0,
          deadpanControlScore: 68.0,
          twistCurveballScore: 77.0,
          vocalCommandScore: 99.0,
        ),
      ];

      final awards = CastSuperlativesCalculator.calculateSuperlatives(cast);
      expect(awards.length, equals(4));
      expect(awards[0].recipient.stageHandle, equals('Stealer'));
      expect(awards[1].recipient.stageHandle, equals('IceQueen'));
      expect(awards[2].recipient.stageHandle, equals('TwistKing'));
      expect(awards[3].recipient.stageHandle, equals('BoomVoice'));
    });

    test('clamps Duet Co-Star Chemistry % strictly to 0..100', () {
      final double highChem = CastSuperlativesCalculator.computeDuetChemistryPercent(
        leadAScore: 94.0,
        leadBScore: 92.0,
        turnCadenceGapSeconds: 1.2,
      );
      final double clampedLow = CastSuperlativesCalculator.computeDuetChemistryPercent(
        leadAScore: -20.0,
        leadBScore: -10.0,
        turnCadenceGapSeconds: 30.0,
      );
      expect(highChem, inInclusiveRange(85.0, 100.0));
      expect(clampedLow, inInclusiveRange(0.0, 100.0));
    });
  });

  group('Phase 3 — Custom Scene Studio / Writer\'s Room', () {
    test('enforces safety profanity blocklist and teleprompter character caps', () {
      expect(
        CustomScriptSafetyGuard.validate(
          title: 'Valid Oscar Parody',
          coStarSetupLine: 'The vault is empty and the paparazzi are outside.',
          actorScript:
              'Keep smiling for the cameras while I pretend this trophy is completely intentional.',
          curveball15Sec: 'Drop to a whisper without blinking!',
        ),
        isNull,
      );
      expect(
        CustomScriptSafetyGuard.validate(
          title: 'Hi',
          coStarSetupLine: '',
          actorScript: 'A completely valid script line longer than 24 chars.',
          curveball15Sec: '',
        ),
        isNotNull,
      );
      expect(
        CustomScriptSafetyGuard.validate(
          title: 'A' * (CustomScriptSafetyGuard.kMaxTitleChars + 5),
          coStarSetupLine: '',
          actorScript: 'A completely valid script line longer than 24 chars.',
          curveball15Sec: '',
        ),
        isNotNull,
      );
      expect(
        CustomScriptSafetyGuard.validate(
          title: 'Blocked Test',
          coStarSetupLine: '',
          actorScript: 'This script includes a blocked term: fuck right here.',
          curveball15Sec: '',
        ),
        isNotNull,
      );
    });

    test('converts CustomParodyScript to ScenePrompt cleanly with non-null duetLeadA', () {
      const script = CustomParodyScript(
        id: 'c_001',
        title: 'Elevator Pitch Gone Wrong',
        genreTag: 'Comedy',
        coStarSetupLine: 'Wait—you pitched this to the wrong studio head.',
        actorScript:
            'Look, sharks swim in suits and dolphins sign distribution deals. Say yes before the doors open!',
        curveball15Sec: 'Act like you just forgot your own movie title.',
        authorHandle: 'WriterCI',
        createdAtIso: '2026-12-20T00:00:00.000Z',
      );
      final prompt = script.toScenePrompt();
      expect(prompt.id, equals('custom_script_c_001'));
      expect(prompt.duetLeadA, isNotEmpty);
      expect(prompt.duetLeadB, isNotEmpty);
    });
  });

  group('Phase 3 — 9:16 Premiere Reel Exporter', () {
    test('respects explicit watermark suppression flag for VIP / Founder', () {
      const vipPayload = PremiereReelCardPayload(
        actorDisplayName: 'VIP Star',
        avatarId: 'method_marcus',
        sceneTitle: 'Velvet Finale',
        characterName: 'The Icon',
        filmOrSeries: 'Midnight Premiere',
        compositeScore: 93.4,
        academyTierLabel: 'OSCAR LEVEL',
        judgePullQuote: 'Pure electricity on every frame.',
        forceHideWatermark: true,
      );
      const freePayload = PremiereReelCardPayload(
        actorDisplayName: 'Rising Actor',
        avatarId: 'method_marcus',
        sceneTitle: 'Velvet Finale',
        characterName: 'The Icon',
        filmOrSeries: 'Midnight Premiere',
        compositeScore: 76.2,
        academyTierLabel: 'BOX OFFICE DRAW',
        judgePullQuote: 'Strong instincts and sharp pacing.',
        forceHideWatermark: false,
      );
      expect(vipPayload.shouldHideWatermark, isTrue);
      expect(freePayload.shouldHideWatermark, isFalse);
    });
  });
}
