import 'package:act_like_it/auth/auth_service.dart';
import 'package:act_like_it/monetization/paywall_placeholder_service.dart';
import 'package:act_like_it/story/quick_play_catalog_15.dart';
import 'package:act_like_it/story/story_catalog_35.dart';
import 'package:act_like_it/ui/interactive_instructions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Core Systems — Director\'s Editing Bay (All 7 Mode Tabs)', () {
    test('defines exactly 7 comprehensive tabs covering old and new features', () {
      expect(kInstructionStorySlides.length, equals(7));
      final combinedTitles =
          kInstructionStorySlides.map((s) => s.title).join(' | ');
      expect(combinedTitles, contains('Escalade'));
      expect(combinedTitles, contains('Soundstage'));
      expect(combinedTitles, contains('Story Mode'));
      expect(combinedTitles, contains('Daily Call Sheet'));
      expect(combinedTitles, contains('Warm-Up Dojo'));
      expect(combinedTitles, contains('Director\'s Twists'));
      expect(combinedTitles, contains('Custom Scene Studio'));
    });

    testWidgets('pumps InteractiveInstructionsScreen with zero exceptions', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: InteractiveInstructionsScreen(initialTabIndex: 0),
        ),
      );
      await tester.pump();
      expect(find.byType(InteractiveInstructionsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Core Systems — Story Mode (35 Episodes) & Quick Play (15 Scenes)', () {
    test('contains all 35 unique Season 1 Story Mode episodes s1_e01..s1_e35', () {
      expect(StoryCatalog.totalEpisodesCount, equals(35));
      expect(StoryCatalog.byId('s1_e01'), isNotNull);
      expect(StoryCatalog.byId('s1_e35'), isNotNull);
      final ids = kSeason1Episodes.map((e) => e.id).toSet();
      expect(ids.length, equals(35));
    });

    test('contains exactly 15 Quick Play scenes (5 Easy / 5 Medium / 5 Hard)', () {
      expect(QuickPlayCatalog.totalCount, equals(15));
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
    });
  });

  group('Core Systems — Auth & Paywall Placeholder Integrity', () {
    test('exposes PaywallPlaceholderService and AuthService bypass getter cleanly', () {
      expect(PaywallPlaceholderService.instance, isNotNull);
      expect(AuthService.instance.hasFullPaywallBypass, isA<bool>());
      expect(AuthService.instance.isVipUnlimitedActive, isA<bool>());
    });
  });
}
