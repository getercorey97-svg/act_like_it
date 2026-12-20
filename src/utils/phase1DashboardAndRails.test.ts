import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const ROOT = process.cwd();

function readFile(relPath: string): string {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

const ALL_22_NEW_ASSETS = [
  'assets/new_assets101_manifest.json',
  'assets/characters/char_manager_ricky.webp',
  'assets/characters/loops/char_manager_ricky.mp4',
  'assets/dashboard/loops/dash1_escalade_limo_bg.mp4',
  'assets/dashboard/loops/dash1_escalade_limo_bg.webp',
  'assets/dashboard/loops/dash1_01_single_player.mp4',
  'assets/dashboard/loops/dash1_01_single_player.webp',
  'assets/dashboard/loops/dash1_02_multiplayer.mp4',
  'assets/dashboard/loops/dash1_02_multiplayer.webp',
  'assets/dashboard/loops/dash1_03_invites.mp4',
  'assets/dashboard/loops/dash1_03_invites.webp',
  'assets/dashboard/loops/dash1_04_settings.mp4',
  'assets/dashboard/loops/dash1_04_settings.webp',
  'assets/dashboard/loops/dash2_warmup_dojo.mp4',
  'assets/dashboard/loops/dash2_warmup_dojo.webp',
  'assets/dashboard/loops/dash2_daily_call_sheet.mp4',
  'assets/dashboard/loops/dash2_daily_call_sheet.webp',
  'assets/dashboard/loops/dash2_custom_scene_studio.mp4',
  'assets/dashboard/loops/dash2_custom_scene_studio.webp',
  'assets/dashboard/loops/dash2_career_radar_hub.mp4',
  'assets/dashboard/loops/dash2_career_radar_hub.webp',
  'assets/videos/trans_limo_door_step_out.mp4',
];

test('Phase 1: all 22 verified assets exist on disk and are registered in pubspec.yaml & LivingMediaCard', () => {
  for (const rel of ALL_22_NEW_ASSETS) {
    assert.ok(
      fs.existsSync(path.join(ROOT, rel)),
      `Expected verified asset on disk: ${rel}`,
    );
  }

  const pubspec = readFile('pubspec.yaml');
  assert.match(pubspec, /assets\/characters\//);
  assert.match(pubspec, /assets\/characters\/loops\//);
  assert.match(pubspec, /assets\/dashboard\/loops\//);
  assert.match(pubspec, /assets\/videos\//);
  assert.match(pubspec, /assets\/new_assets101_manifest\.json/);

  const mediaRegistry = readFile('lib/story/living_media_card.dart');
  for (const rel of ALL_22_NEW_ASSETS) {
    if (rel === 'assets/new_assets101_manifest.json') continue;
    assert.ok(
      mediaRegistry.includes(rel),
      `DashboardMediaRegistry must reference ${rel}`,
    );
  }
  assert.match(mediaRegistry, /_wrapWithTilt\(/);
});

test('Phase 1: Character #15 Ricky "The Closer" Banks is registered in BoondocksCharacterRig & StoryAssetRegistry', () => {
  const rig = readFile('lib/ui/boondocks_character_rig.dart');
  assert.match(rig, /kRickyBanksManagerArchetype/);
  assert.match(rig, /char_manager_ricky/);
  assert.match(rig, /assets\/characters\/char_manager_ricky\.webp/);
  assert.match(rig, /assets\/characters\/loops\/char_manager_ricky\.mp4/);

  const storyAssets = readFile('lib/story/story_asset_registry.dart');
  assert.match(storyAssets, /char_manager_ricky/);
  assert.match(storyAssets, /new_assets101_manifest\.json/);
});

test('Phase 1: Dashboard 1 (2027 Escalade VIP Arrival) & post-sign-in routing are wired cleanly', () => {
  const dash1 = readFile('lib/ui/escalade_vip_dashboard.dart');
  assert.match(dash1, /class EscaladeVipDashboardScreen/);
  assert.match(dash1, /dash1EscaladeBgSlot/);
  assert.match(dash1, /dash1SinglePlayerSlot/);
  assert.match(dash1, /dash1MultiplayerSlot/);
  assert.match(dash1, /dash1InvitesSlot/);
  assert.match(dash1, /dash1SettingsSlot/);
  assert.match(dash1, /BespokeTransitionType\.limoDoorStepOut/);
  assert.match(dash1, /BespokeTransitionType\.limoToSettingsPartition/);
  assert.match(dash1, /StudioQuickJumpBar/);
  assert.match(dash1, /enable3DTouchTilt:\s*true/);

  const login = readFile('lib/auth/login_screen.dart');
  assert.match(login, /EscaladeVipDashboardScreen/);
  assert.doesNotMatch(login, /destination:\s*const LivingMarqueeDashboardScreen\(\)/);
});

test('Phase 1: Dashboard 2 (Red Carpet Premiere Lot) supports RedCarpetZone, Back to Escalade & all 4 new loops', () => {
  const dash2 = readFile('lib/dashboard_marquee.dart');
  assert.match(dash2, /enum RedCarpetZone/);
  assert.match(dash2, /ESCALADE/);
  assert.match(dash2, /_returnToEscaladeArrival/);
  assert.match(dash2, /dash2DailyCallSheetSlot/);
  assert.match(dash2, /dash2WarmupDojoSlot/);
  assert.match(dash2, /dash2CareerRadarHubSlot/);
  assert.match(dash2, /dash2CustomSceneStudioSlot/);
  assert.match(dash2, /StudioQuickJumpBar/);
});

test('Phase 1: Unified Settings Command Dashboard is centralized and exported cleanly', () => {
  const settings = readFile('lib/ui/studio_settings_screen.dart');
  assert.match(settings, /class StudioSettingsScreen/);
  assert.match(settings, /dash1SettingsSlot/);
  assert.match(settings, /StudioQuickJumpBar/);
  assert.match(settings, /Co-Star & Director Voice Volume/);
  assert.match(settings, /Bluetooth \/ AirPods Audio Route Guard/);
  assert.match(settings, /Auto-Pace Fallback \(Teleprompter\)/);
  assert.match(settings, /Contribute Anonymous Calibration Metrics to Improve AI Acting Judge/);
  assert.match(settings, /FounderCommandDashboard\.show\(context\)/);

  const modal = readFile('lib/ui/game_settings_modal.dart');
  assert.match(modal, /export 'studio_settings_screen\.dart';/);
  assert.doesNotMatch(modal, /class StudioSettingsScreen extends/);

  const profile = readFile('lib/profile/actor_profile_screen.dart');
  assert.doesNotMatch(profile, /const SoundstageAudioConsoleBar/);
  assert.match(profile, /StudioQuickJumpBar/);
});

test('Phase 1: all 7 heavy screens wire StudioQuickJumpBar and adhere to Dart 3.14 safety rules', () => {
  const railFiles = [
    'lib/ui/escalade_vip_dashboard.dart',
    'lib/dashboard_marquee.dart',
    'lib/ui/studio_settings_screen.dart',
    'lib/profile/actor_profile_screen.dart',
    'lib/ui/scene_vault_screen.dart',
    'lib/ui/interactive_instructions.dart',
    'lib/judging_engine.dart',
  ];

  for (const rel of railFiles) {
    const src = readFile(rel);
    assert.match(src, /StudioQuickJumpBar/, `${rel} must include StudioQuickJumpBar`);
    assert.doesNotMatch(src, /\.withOpacity\(/, `${rel} must not use deprecated .withOpacity(`);
    assert.doesNotMatch(src, /dart:html/, `${rel} must not import dart:html`);
  }

  const newFiles = [
    'lib/ui/studio_quick_jump_bar.dart',
    'lib/ui/studio_settings_screen.dart',
    'lib/ui/escalade_vip_dashboard.dart',
  ];
  for (const rel of newFiles) {
    const src = readFile(rel);
    assert.doesNotMatch(src, /2\.5D/i, `${rel} must not contain "2.5D"`);
    assert.doesNotMatch(src, /S\.O\.A\.\s*Alpha/i, `${rel} must not contain "S.O.A. Alpha"`);
  }
});
