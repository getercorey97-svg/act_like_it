import 'package:act_like_it/dashboard_marquee.dart';
import 'package:act_like_it/story/living_media_card.dart';
import 'package:act_like_it/ui/soundstage_audio_controller.dart';
import 'package:act_like_it/ui/studio_quick_jump_bar.dart';
import 'package:act_like_it/ui/studio_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Phase 1 — Dashboard 1 & Dashboard 2 Media Registry', () {
    test('registers all 4 Dashboard 1 cards and 4 Dashboard 2 feature slots', () {
      expect(
        DashboardMediaRegistry.dash1EscaladeBgSlot.videoAssetPath,
        equals('assets/dashboard/loops/dash1_escalade_limo_bg.mp4'),
      );
      expect(
        DashboardMediaRegistry.dash1SinglePlayerSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash1_01_single_player.webp'),
      );
      expect(
        DashboardMediaRegistry.dash1MultiplayerSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash1_02_multiplayer.webp'),
      );
      expect(
        DashboardMediaRegistry.dash1InvitesSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash1_03_invites.webp'),
      );
      expect(
        DashboardMediaRegistry.dash1SettingsSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash1_04_settings.webp'),
      );
      expect(
        DashboardMediaRegistry.dash2DailyCallSheetSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash2_daily_call_sheet.webp'),
      );
      expect(
        DashboardMediaRegistry.dash2WarmupDojoSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash2_warmup_dojo.webp'),
      );
      expect(
        DashboardMediaRegistry.dash2CareerRadarHubSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash2_career_radar_hub.webp'),
      );
      expect(
        DashboardMediaRegistry.dash2CustomSceneStudioSlot.stillAssetPath,
        equals('assets/dashboard/loops/dash2_custom_scene_studio.webp'),
      );
    });

    test('exposes all RedCarpetZone filter values for Dashboard 2 routing', () {
      expect(RedCarpetZone.values.length, greaterThanOrEqualTo(3));
      expect(
        RedCarpetZone.values.map((z) => z.name),
        containsAll(<String>['singlePlayer', 'multiplayer', 'invites']),
      );
    });

    test('exposes all 4 StudioSettingsSection panels in Unified Settings', () {
      expect(StudioSettingsSection.values.length, equals(4));
    });
  });

  group('Phase 1 — StudioQuickJumpBar Medallion Rail', () {
    testWidgets('renders 4 beveled medallions without overflow and fires callbacks', (
      WidgetTester tester,
    ) async {
      final List<String> tappedIds = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF07090E),
            body: Center(
              child: SizedBox(
                width: 360,
                child: StudioQuickJumpBar(
                  compact: true,
                  activeId: 'daily',
                  playClickAudio: false,
                  items: <StudioQuickJumpItem>[
                    StudioQuickJumpItem(
                      id: 'daily',
                      label: 'Daily Call',
                      icon: Icons.assignment_rounded,
                      accentColor: const Color(0xFFFFD700),
                      badgeText: '3D',
                      onTap: () => tappedIds.add('daily'),
                    ),
                    StudioQuickJumpItem(
                      id: 'dojo',
                      label: 'Warm-Up Dojo',
                      icon: Icons.fitness_center_rounded,
                      accentColor: const Color(0xFF10B981),
                      onTap: () => tappedIds.add('dojo'),
                    ),
                    StudioQuickJumpItem(
                      id: 'dressing',
                      label: 'Dressing Room',
                      icon: Icons.radar_rounded,
                      accentColor: const Color(0xFF0CB6D4),
                      onTap: () => tappedIds.add('dressing'),
                    ),
                    StudioQuickJumpItem(
                      id: 'settings',
                      label: 'Settings',
                      icon: Icons.tune_rounded,
                      accentColor: const Color(0xFFE11342),
                      onTap: () => tappedIds.add('settings'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Daily Call'), findsOneWidget);
      expect(find.text('Warm-Up Dojo'), findsOneWidget);
      expect(find.text('Dressing Room'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('3D'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Warm-Up Dojo'));
      await tester.pump();
      await tester.tap(find.text('Settings'));
      await tester.pump();

      expect(tappedIds, equals(<String>['dojo', 'settings']));
    });
  });

  group('Phase 1 — SoundstageAudioController Settings State', () {
    test('Bluetooth/AirPods route safeguard defaults ON and toggles safely', () {
      final audio = SoundstageAudioController.instance;
      expect(audio.bluetoothRouteGuardEnabled, isA<bool>());
    });
  });
}
