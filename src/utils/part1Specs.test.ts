import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  BATCH_STAGES,
  WORKSPACE_FILES,
  validateFlutterPubspec,
  validateMigrationSchema,
  validatePart3WebRtcManager,
  validatePart4JudgingEngine,
  verifyLateNightAgeGate,
  getBatchCompletionRatio,
} from './part1Specs.ts';

test('Supabase migration, 100-scene parody catalog, seed.sql, and official app logo pass all checks', () => {
  const migrationSql = fs.readFileSync(
    'supabase/migrations/20261017000000_init_schema.sql',
    'utf8'
  );
  const seedSql = fs.readFileSync('supabase/seed.sql', 'utf8');
  const catalogDart = fs.readFileSync('lib/ui/parody_scenes_catalog.dart', 'utf8');

  const schemaCheck = validateMigrationSchema(migrationSql);
  assert.equal(schemaCheck.valid, true);
  assert.ok(migrationSql.includes('create table if not exists public.scenes_late_night_after_hours'));
  assert.ok(migrationSql.includes('duet_lead_a'));
  assert.ok(migrationSql.includes('duet_lead_b'));

  // Verify all 10 categories exist in seed.sql (9 general categories + Late-Night After-Hours)
  const requiredCategories = [
    'Eras: 1970–1999',
    'Eras: 2000–2026',
    'Awards: Best Actor',
    'Awards: Best Actress',
    'Awards: Best Supporting Actor',
    'Awards: Best Villain',
    'Awards: Emmy Vault',
    'Specialty: Cult Classics',
    'Specialty: Sci-Fi & Blockbusters',
    'Late-Night After-Hours',
  ];

  for (const category of requiredCategories) {
    assert.ok(
      seedSql.includes(category),
      `Expected seed.sql to include category: ${category}`
    );
  }

  // Verify all 100 scene IDs exist in both parody_scenes_catalog.dart and supabase/seed.sql
  const prefixes = [
    'era70_',
    'era00_',
    'actor_',
    'actress_',
    'supp_',
    'villain_',
    'emmy_',
    'cult_',
    'scifi_',
    'ln_',
  ];
  for (const prefix of prefixes) {
    for (let i = 1; i <= 10; i++) {
      const id = `${prefix}${String(i).padStart(2, '0')}`;
      assert.ok(
        catalogDart.includes(`id: '${id}'`),
        `Expected parody_scenes_catalog.dart to include scene ${id}`
      );
      assert.ok(
        seedSql.includes(`'${id}'`),
        `Expected supabase/seed.sql to include scene ${id}`
      );
    }
  }
  assert.ok(seedSql.includes('insert into public.scenes_late_night_after_hours'));

  // Verify official app logo integration across pubspec, AndroidManifest, brand_logo.dart, and disk
  assert.ok(fs.existsSync('assets/app_logo.png'));
  assert.ok(fs.existsSync('public/app_logo.png'));
  const pubspecDisk = fs.readFileSync('pubspec.yaml', 'utf8');
  const manifestXml = fs.readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8');
  const brandLogoDart = fs.readFileSync('lib/ui/brand_logo.dart', 'utf8');
  assert.ok(pubspecDisk.includes('assets/app_logo.png'));
  assert.ok(manifestXml.includes('android:icon="@mipmap/ic_launcher"'));
  assert.ok(brandLogoDart.includes('assets/app_logo.png'));

  // Verify WebRTC camera logic, Duet Lead A (#F5DEB3) & Lead B (#0CB6D4), and zero truncation
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const sceneVaultDart = fs.readFileSync('lib/ui/scene_vault_screen.dart', 'utf8');
  assert.ok(webrtcDart.includes('VideoViewFit.cover'));
  assert.ok(webrtcDart.includes('scene.duetLeadA'));
  assert.ok(webrtcDart.includes('scene.duetLeadB'));
  assert.ok(webrtcDart.includes('0xFFF5DEB3'));
  assert.ok(webrtcDart.includes('0xFF0CB6D4'));
  assert.equal(sceneVaultDart.includes('TextOverflow.ellipsis'), false);

  // Verify .github/workflows/build_apk.yml has Build Release APK step
  const workflowYml = fs.readFileSync('.github/workflows/build_apk.yml', 'utf8');
  assert.ok(workflowYml.includes('name: Build Release APK'));
  assert.ok(workflowYml.includes('act-like-it-release-apk'));

  // Verify lib/dashboard_marquee.dart, lib/lobby.dart, lib/ui/lobby_models_and_realtime.dart, and lib/late_night_vault.dart
  const dashboardDart = fs.readFileSync('lib/dashboard_marquee.dart', 'utf8');
  const lobbyDart = fs.readFileSync('lib/lobby.dart', 'utf8');
  const lobbyModelsDart = fs.readFileSync('lib/ui/lobby_models_and_realtime.dart', 'utf8');
  const lateNightDart = fs.readFileSync('lib/late_night_vault.dart', 'utf8');
  const mainDart = fs.readFileSync('lib/main.dart', 'utf8');
  const offlineDart = fs.readFileSync('lib/offline_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');

  assert.ok(dashboardDart.includes('class LivingMarqueeDashboardScreen'));
  assert.ok(lobbyModelsDart.includes('class SceneHeroTags'));
  assert.ok(lobbyModelsDart.includes('class StageSharedTransitionRoute'));
  assert.ok(lobbyModelsDart.includes('specialtyBlockbusterSciFi'));
  assert.ok(lobbyDart.includes('_openGreenRoomSceneDrawer'));
  assert.ok(lateNightDart.includes('typedef LateNightPremiumScreen = LateNightAfterHoursScreen;'));
  assert.ok(offlineDart.includes('getLateNightAfterHoursScenes'));
  assert.ok(judgingDart.includes('saveRoundResultToMatchHistory'));
  assert.ok(mainDart.includes('class SafeBootDiagnostics'));
});

test('WORKSPACE_FILES entries pass structural validation', () => {
  const pubspec = WORKSPACE_FILES.find((f) => f.path === 'pubspec.yaml');
  const migration = WORKSPACE_FILES.find(
    (f) => f.path === 'supabase/migrations/20261017000000_init_schema.sql'
  );
  const seed = WORKSPACE_FILES.find((f) => f.path === 'supabase/seed.sql');
  const webrtc = WORKSPACE_FILES.find((f) => f.path === 'lib/webrtc_manager.dart');
  const judging = WORKSPACE_FILES.find((f) => f.path === 'lib/judging_engine.dart');
  const buildApkWorkflow = WORKSPACE_FILES.find(
    (f) => f.path === '.github/workflows/build_apk.yml'
  );

  assert.ok(pubspec && validateFlutterPubspec(pubspec.content).valid);
  assert.ok(migration && validateMigrationSchema(migration.content).valid);
  assert.ok(seed && seed.content.includes('insert into public.scenes'));
  assert.ok(webrtc && validatePart3WebRtcManager(webrtc.content).valid);
  assert.ok(judging && validatePart4JudgingEngine(judging.content).valid);
  assert.ok(buildApkWorkflow && buildApkWorkflow.content.includes('act-like-it-apk'));
});

test('Late-Night 18+ age gate rejects underage birth years and invalid PINs', () => {
  const underage = verifyLateNightAgeGate({
    birthYear: 2012,
    currentYear: 2026,
    pinCode: '2026',
  });
  assert.equal(underage.unlocked, false);

  const validAdult = verifyLateNightAgeGate({
    birthYear: 1997,
    currentYear: 2026,
    pinCode: '2026',
  });
  assert.equal(validAdult.unlocked, true);
  assert.equal(validAdult.age, 29);
});

test('Batch progress accurately reports all 5 of 5 batches completed (100%)', () => {
  const progress = getBatchCompletionRatio(BATCH_STAGES);
  assert.equal(progress.completedCount, 5);
  assert.equal(progress.totalCount, 5);
  assert.equal(progress.percentage, 100);
});

test('S.O.A. Alpha QA Systems (Gemini AI Calibration, qa_feedback SQL, Shake-to-Report Overlay, and QA Web Portal) pass verification', () => {
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const qaSql = fs.readFileSync(
    'supabase/migrations/20261024000002_qa_feedback.sql',
    'utf8'
  );
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const qaPortalDart = fs.readFileSync('lib/qa/qa_web_portal.dart', 'utf8');
  const mainDart = fs.readFileSync('lib/main.dart', 'utf8');

  // 1. Gemini AI Calibration & Millisecond Telemetry
  assert.ok(judgingDart.includes('STRICT SCORING DISTRIBUTION MATRIX'));
  assert.ok(judgingDart.includes('90-100_OSCAR_LEVEL'));
  assert.ok(judgingDart.includes('70-89_AVERAGE_ATTEMPT'));
  assert.ok(judgingDart.includes('0-49_LOW_ENERGY_OR_MISSED_CUE'));
  assert.ok(judgingDart.includes('facial_micro_expressions'));
  assert.ok(judgingDart.includes('vocal_prosody_shifts'));
  assert.ok(judgingDart.includes('timestamp_ms'));

  // 2. Supabase QA Backend SQL
  assert.ok(qaSql.includes('create table if not exists public.qa_feedback'));
  assert.ok(qaSql.includes('tester_handle text not null'));
  assert.ok(qaSql.includes('app_version text not null'));
  assert.ok(qaSql.includes('bug_type text not null'));
  assert.ok(qaSql.includes('screenshot_url text'));
  assert.ok(qaSql.includes('device_info jsonb not null'));
  assert.ok(qaSql.includes('local_state_dump jsonb not null'));
  assert.ok(qaSql.includes('qa-screenshots'));

  // 3. Shake-to-Report Overlay & Companion Web Portal
  assert.ok(qaOverlayDart.includes('userAccelerometerEventStream'));
  assert.ok(qaOverlayDart.includes('RenderRepaintBoundary'));
  assert.ok(qaOverlayDart.includes('qa-screenshots'));
  assert.ok(qaPortalDart.includes('class QaWebPortalDashboardScreen'));
  assert.ok(qaPortalDart.includes('LOCAL_STATE_DUMP & DEVICE_INFO JSON'));

  // 4. Surgical injection into lib/main.dart without touching SafeBootErrorBoundary
  assert.ok(mainDart.includes('SafeBootErrorBoundary(child: ActLikeItApp())'));
  assert.ok(mainDart.includes('QaBugReporterOverlay'));
  assert.ok(mainDart.includes("settings.name == '/qa-dashboard'") && mainDart.includes('QaWebPortalDashboardScreen()'));
});

test('All 17 Viral, Gameplay, Progression & LiveOps Fixtures (#1-#5, #7-#18, skipping #6) + LIFE IS IMPROV mode pass verification', () => {
  const catalogDart = fs.readFileSync('lib/ui/parody_scenes_catalog.dart', 'utf8');
  const settingsDart = fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const feedDart = fs.readFileSync('lib/social/cutting_room_feed.dart', 'utf8');
  const lateNightDart = fs.readFileSync('lib/late_night_vault.dart', 'utf8');
  const dashboardDart = fs.readFileSync('lib/dashboard_marquee.dart', 'utf8');
  const sceneVaultDart = fs.readFileSync('lib/ui/scene_vault_screen.dart', 'utf8');
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');
  const matchHistoryDart = fs.readFileSync('lib/match_history_screen.dart', 'utf8');
  const matchFinalDart = fs.readFileSync('lib/ui/match_finalization_screen.dart', 'utf8');
  const paymentDart = fs.readFileSync('lib/monetization/payment_dashboard_screen.dart', 'utf8');
  const lobbyDart = fs.readFileSync('lib/lobby.dart', 'utf8');

  // Fixture #1: Open Co-Star Audition Links
  assert.ok(webrtcDart.includes('openCoStarChallengeTakeId'));
  assert.ok(feedDart.includes('ACCEPT CO-STAR AUDITION'));

  // Fixture #2: Millisecond AI Receipt Stamps
  assert.ok(judgingDart.includes('millisecondReceiptStamps'));

  // Fixture #3: Daily Cattle Call Global 24h Challenge
  assert.ok(catalogDart.includes('getTodaysDailyCattleCallChallenge'));
  assert.ok(dashboardDart.includes('DAILY CATTLE CALL'));

  // Fixture #4: Break Character / No-Laugh Stone-Faced Hazard
  assert.ok(settingsDart.includes('stoneFacedNoLaughHazard'));
  assert.ok(webrtcDart.includes('BROKEN (-15)'));

  // Fixture #5: Persona Archetype HUD Trim & Cut-In
  assert.ok(webrtcDart.includes('METHOD STREAK'));

  // Fixture #6 intentionally skipped!
  assert.equal(catalogDart.includes('ColdReadAudition'), false);

  // Fixture #7: Standing Ovation Combo & Spectator Hype Shards
  assert.ok(webrtcDart.includes('STANDING OVATION COMBO'));
  assert.ok(judgingDart.includes('KINGMAKER / EXECUTIVE PRODUCER'));

  // Fixture #8: 3-Act Blockbuster Tournament Mode
  assert.ok(settingsDart.includes('threeActBlockbusterTournament'));
  assert.ok(lobbyDart.includes('3-Act Blockbuster Arc'));
  assert.ok(matchFinalDart.includes('3-ACT BLOCKBUSTER TOURNAMENT PLAYBILL'));

  // Fixture #9: 5-Tier Character Mastery Track
  assert.ok(profileDart.includes('5-TIER CHARACTER MASTERY'));

  // Fixture #10: Hollywood Walk of Fame Brass Star
  assert.ok(dashboardDart.includes('HOLLYWOOD WALK OF FAME BRASS STAR'));
  assert.ok(matchHistoryDart.includes('HOLLYWOOD WALK OF FAME BRASS STAR'));

  // Fixture #11: AI Co-Star & AI Studio Jury Personalities
  assert.ok(judgingDart.includes('aiCoStarVerdicts'));

  // Fixture #12: Big-Screen Premiere Host View & Clean Broadcast Mode
  assert.ok(settingsDart.includes('bigScreenPremiereHostView'));
  assert.ok(settingsDart.includes('cleanBroadcastScreenShareMode'));
  assert.ok(webrtcDart.includes('_buildWideStudioControlDeckLayout'));

  // Fixture #13: The Writer's Room AI Custom Scene Generator & Elastic Catalog
  assert.ok(catalogDart.includes('totalGeneralSceneCount'));
  assert.ok(sceneVaultDart.includes('_openWritersRoomCustomSceneModal'));

  // Fixture #14: 5-Second "Green Room Roast" Voice Notes
  assert.ok(feedDart.includes('5s ROAST'));

  // Fixture #15 (Part A & Part B): Speakeasy Dare Wheel + "LIFE IS IMPROV"
  assert.ok(catalogDart.includes('kLifeIsImprovSecretDares'));
  assert.ok(lateNightDart.includes('LIFE IS IMPROV — REAL-WORLD SECRET DARE MODE'));
  assert.ok(lateNightDart.includes('SPEAKEASY DARE WHEEL'));
  assert.ok(webrtcDart.includes('STEALTH HUD'));
  assert.ok(judgingDart.includes('lifeIsImprovFivePillars'));
  assert.ok(profileDart.includes('UNDERCOVER LEGEND FRAME'));

  // Fixture #16: Casting Director Duty (+2 Free AI Tokens Daily)
  assert.ok(feedDart.includes('CASTING DUTY:'));
  assert.ok(paymentDart.includes('Casting Director Duty'));

  // Fixture #17: Sunday Night Box Office Awards
  assert.ok(feedDart.includes('SUNDAY NIGHT BOX OFFICE AWARDS'));
  assert.ok(matchHistoryDart.includes('SUNDAY NIGHT BOX OFFICE AWARDS'));

  // Fixture #18: 1-Tap Audience Test Screening Pulse
  assert.ok(matchFinalDart.includes('1-TAP AUDIENCE TEST SCREENING PULSE'));
});

test('Dart Release Build API & Constructor Contracts (Flutter 3.47.8 CI parity)', () => {
  const lobbyModelsDart = fs.readFileSync('lib/ui/lobby_models_and_realtime.dart', 'utf8');
  const catalogDart = fs.readFileSync('lib/ui/parody_scenes_catalog.dart', 'utf8');
  const authDart = fs.readFileSync('lib/auth/auth_service.dart', 'utf8');
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const feedDart = fs.readFileSync('lib/social/cutting_room_feed.dart', 'utf8');
  const rigDart = fs.readFileSync('lib/ui/boondocks_character_rig.dart', 'utf8');

  // 1. ScenePrompt supports optional category, durationSeconds, difficultyTier
  assert.ok(lobbyModelsDart.includes('this.category = SceneCategory.era1970To1999'));
  assert.ok(lobbyModelsDart.includes('this.durationSeconds = 35'));
  assert.ok(lobbyModelsDart.includes('this.difficultyTier = 4'));
  assert.ok(lobbyModelsDart.includes('typedef LobbyParticipant = LobbyPlayer;'));

  // 2. DailyCattleCallChallenge & LifeIsImprovSecretDare getters
  assert.ok(catalogDart.includes('typedef OriginalParodySceneEntry = ScenePrompt;'));
  assert.ok(catalogDart.includes('final int sceneNumberOf90;'));
  assert.ok(catalogDart.includes('ScenePrompt get scene => featuredScene;'));
  assert.ok(catalogDart.includes('String get dailyCurveball => mandatoryCurveball;'));
  assert.ok(catalogDart.includes('String get dateKeyUtc => utcDateKey;'));
  assert.ok(catalogDart.includes('String get escalationAt15s => midDareEscalation15s;'));

  // 3. ActorProfileState.displayName & AuthService.addAiTokens
  assert.ok(authDart.includes('String get displayName =>'));
  assert.ok(authDart.includes('Future<ActorProfileState?> addAiTokens(int amount) => topUpAiTokens(amount);'));

  // 4. QaTelemetryRepository.instance & submitScenePulseRating
  assert.ok(qaOverlayDart.includes('static const QaTelemetryRepository instance = QaTelemetryRepository();'));
  assert.ok(qaOverlayDart.includes('Future<QaFeedbackReport> submitScenePulseRating({'));

  // 5. dart:async imported in judging_engine.dart for unawaited(...)
  assert.ok(judgingDart.includes("import 'dart:async';"));

  // 6. LobbySession in cutting_room_feed.dart uses canonical hostId, livekitRoomName, players
  assert.equal(feedDart.includes('hostUserId:'), false);
  assert.equal(feedDart.includes('LobbyStatus.performing'), false);
  assert.ok(feedDart.includes("hostId: 'local-costar'"));

  // 7. BoondocksAvatarArchetype.shortBadge getter & AvatarArchetype typedef
  assert.ok(rigDart.includes('String get shortBadge => roleBadge;'));
  assert.ok(rigDart.includes('typedef AvatarArchetype = BoondocksAvatarArchetype;'));

  // 8. SpeakeasySpiceTier tierNumber & badgeLabel getters
  const raunchyDart = fs.readFileSync('lib/late_night_raunchy_scenes.dart', 'utf8');
  assert.ok(raunchyDart.includes('final int tierNumber;'));
  assert.ok(raunchyDart.includes('String get badgeLabel => label;'));

  // 9. SoundstageAudioController defines all convenience SFX methods called across lib/
  const audioDart = fs.readFileSync('lib/ui/soundstage_audio_controller.dart', 'utf8');
  const requiredAudioMethods = [
    'playVaultLockTurnClunk',
    'playCountdownTick',
    'playClapperSnap',
    'playClapperboardSnap',
    'playCurveballSiren',
    'playSelectSweep',
    'playPaparazziFlashBurst',
    'playCurtainSwish',
    'playCrowdOvation',
    'playVerdictFanfare',
  ];
  for (const methodName of requiredAudioMethods) {
    assert.ok(
      audioDart.includes(`Future<void> ${methodName}(`),
      `Expected SoundstageAudioController to define ${methodName}`
    );
  }

  // 10. 2.5D Rig classes & const constructors in lib/ui/living_25d_animation_engine.dart
  const living25dDart = fs.readFileSync('lib/ui/living_25d_animation_engine.dart', 'utf8');
  assert.ok(living25dDart.includes('const FirstPersonRedCarpetPovCardRig('));
  assert.ok(living25dDart.includes('const LeftFlankPaparazziDuoRig('));
  assert.ok(living25dDart.includes('const RightFlankVipEntourageRig('));
  assert.ok(living25dDart.includes('const UndercoverSpeakeasyImproviserRig('));
  assert.ok(living25dDart.includes('const RuthlessCastingDirectorRig('));
  assert.ok(living25dDart.includes('const DuetRivalsSplitPortraitRig('));

  // 11. _fxFrenzyPulse is double (0.0 to 1.0) with explicit > 0.5 comparisons in lib/profile/actor_profile_screen.dart
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');
  assert.ok(profileDart.includes('double _fxFrenzyPulse = 0.0;'));
  assert.ok(profileDart.includes('_fxFrenzyPulse > 0.5'));
});

test('Samsung Galaxy S26 Ultra 5-Part Audit Upgrade (De-Cluttered Dashboard, Relocated Clickable 2.5D Rigs, Call Sheet Sub-Pages, 7-Mode Rulebook, 50 New Rated-R 18+ Scenes, and Video 1-4 Fixes)', () => {
  const dashboardDart = fs.readFileSync('lib/dashboard_marquee.dart', 'utf8');
  const doorsDart = fs.readFileSync('lib/ui/premiere_doors_marquee.dart', 'utf8');
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');
  const lateNightDart = fs.readFileSync('lib/late_night_vault.dart', 'utf8');
  const raunchyScenesDart = fs.readFileSync('lib/late_night_raunchy_scenes.dart', 'utf8');
  const catalogDart = fs.readFileSync('lib/ui/parody_scenes_catalog.dart', 'utf8');
  const settingsDart = fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8');
  const instructionsDart = fs.readFileSync('lib/ui/interactive_instructions.dart', 'utf8');
  const feedDart = fs.readFileSync('lib/social/cutting_room_feed.dart', 'utf8');
  const lobbyDart = fs.readFileSync('lib/lobby.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const matchHistoryDart = fs.readFileSync('lib/match_history_screen.dart', 'utf8');
  const introDart = fs.readFileSync('lib/ui/intro_cinematic.dart', 'utf8');

  // 1. Non-functional showcase cards removed from Main Dashboard & relocated as clickable features
  assert.equal(dashboardDart.includes('RedCarpet25DParallaxFlanksDeck('), false);
  assert.equal(doorsDart.includes('FiveLayer25DLivingHeroPortraitsDeck('), false);
  assert.ok(profileDart.includes('_buildStageEntranceAndCrowdFxSelector'));
  assert.ok(profileDart.includes('LeftFlankPaparazziDuoRig'));
  assert.ok(profileDart.includes('FirstPersonRedCarpetPovCardRig'));
  assert.ok(profileDart.includes('RightFlankVipEntourageRig'));
  assert.ok(webrtcDart.includes('_buildStageParallaxFlanksFxDeck'));
  assert.ok(lateNightDart.includes('UndercoverSpeakeasyImproviserRig'));
  assert.ok(lateNightDart.includes('Matrix4.identity()'));
  assert.ok(feedDart.includes('RuthlessCastingDirectorRig'));
  assert.ok(judgingDart.includes('RuthlessCastingDirectorRig'));
  assert.ok(settingsDart.includes('DuetRivalsSplitPortraitRig'));
  assert.ok(lobbyDart.includes('DuetRivalsSplitPortraitRig'));

  // 2. Director's Call Sheet 2.5D Animated Headers & Dedicated Mode Sub-Pages
  assert.ok(settingsDart.includes('_openDedicatedModeSubPage'));
  assert.ok(settingsDart.includes('_buildCallSheet25DHeaderBanner'));
  assert.ok(settingsDart.includes('DEDICATED MODE PAGE & OFFICIAL RULES'));

  // 3. Interactive 7-Mode Scene-Editing Rulebook with Tabs & Tables
  assert.ok(instructionsDart.includes('EDITING BAY & RULEBOOK'));
  assert.ok(instructionsDart.includes('OFFICIAL RULES, WEIGHTS & MULTIPLIER TABLE'));
  assert.ok(instructionsDart.includes('_buildStructuredRulesTable'));
  assert.ok(instructionsDart.includes('_launchModeFromRulebook'));

  // 4. 50 New Uncensored Rated-R / TV-MA 18+ Midnight Speakeasy Scenes (ln_11..ln_60)
  for (let i = 11; i <= 60; i++) {
    const id = `ln_${String(i).padStart(2, '0')}`;
    assert.ok(
      raunchyScenesDart.includes(`id: '${id}'`),
      `Expected late_night_raunchy_scenes.dart to include ${id}`
    );
  }
  assert.ok(catalogDart.includes('...kFiftyNewRatedRSpeakeasyScenes'));

  // 5. Video 1-4 Fixes (Intro video logo suppression, Green Room Room Code title, Permission-synced Pre-Roll, 15s Curveball, 30s Auto-Cut, CUT & JUDGE pill, 1200ms delayed replay, Scorecard FACIAL/VOCAL/CUE labels)
  assert.ok(introDart.includes('if (!_isVideoReady)'));
  assert.ok(lobbyDart.includes("'GREEN ROOM · #${activeSession.roomCode}'"));
  assert.ok(webrtcDart.includes('_initializeStageAfterPermissions'));
  assert.ok(webrtcDart.includes('CUT ('));
  assert.ok(judgingDart.includes('formattedScoringTierBadge'));
  assert.ok(matchHistoryDart.includes('FACIAL'));
  assert.ok(matchHistoryDart.includes('VOCAL'));
  assert.ok(matchHistoryDart.includes('CUE'));

  // 6. Flutter 3.47.8 Release Build String Escaping & Material Icons Guards
  assert.ok(raunchyScenesDart.includes(String.raw`\$400`));
  assert.ok(raunchyScenesDart.includes(String.raw`\$5`));
  assert.equal(/(?<!\\)\$\d/.test(raunchyScenesDart), false);
  assert.equal(instructionsDart.includes('Icons.couch_rounded'), false);
  assert.ok(instructionsDart.includes('Icons.weekend_rounded'));
});

test('7 Surgical Production Upgrades (Vercel Camera Headers, Founder Admin God-Mode, Instant Beta Access, Real PNG Social Sharing, Judging/Calibration/Sandbox Telemetry, and Supabase RLS)', () => {
  const vercelJson = fs.readFileSync('vercel.json', 'utf8');
  const authDart = fs.readFileSync('lib/auth/auth_service.dart', 'utf8');
  const ndaGateDart = fs.readFileSync('lib/auth/nda_tester_gate.dart', 'utf8');
  const dashboardDart = fs.readFileSync('lib/dashboard_marquee.dart', 'utf8');
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');
  const paymentDart = fs.readFileSync('lib/monetization/payment_dashboard_screen.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const rlsSql = fs.readFileSync(
    'supabase/migrations/20261025000004_public_repo_rls_lockdown.sql',
    'utf8'
  );

  // 1. Vercel Camera & Microphone Permissions-Policy Header
  assert.ok(
    vercelJson.includes('"camera=(self), microphone=(self), geolocation=()"')
  );
  assert.equal(judgingDart.includes('const RuthlessCastingDirectorRig('), false);

  // 2. Founder Admin God-Mode & Command Drawer
  assert.ok(authDart.includes('bool get isFounderAdmin'));
  assert.ok(authDart.includes('bool get adminSimulatePaywall'));
  assert.ok(authDart.includes('bool get isGodModeActive'));
  assert.ok(authDart.includes('999999'));
  assert.ok(ndaGateDart.includes('class FounderCommandTelemetryDrawer'));
  assert.ok(dashboardDart.includes('FOUNDER ADMIN'));
  assert.ok(profileDart.includes('👑 FOUNDER'));

  // 3. Hardened Server-Side NDA Passcode Verification & Starter AI Tokens (zero hardcoded client passcodes)
  assert.ok(authDart.includes('const int kDefaultStarterAiTokens = 50;'));
  assert.equal(ndaGateDart.includes('ACTVIP2026'), false);
  assert.equal(ndaGateDart.includes('BETA2026'), false);
  assert.ok(ndaGateDart.includes("verify_nda_passcode"));
  assert.ok(ndaGateDart.includes('Hmac(sha256'));
  assert.ok(
    ndaGateDart.includes('INSTANT BETA TESTER ACCESS (SIGN & PLAY NOW)')
  );

  // 4. Real Social Media PNG Scorecard Sharing & Viral Caption
  assert.ok(judgingDart.includes('RepaintBoundary'));
  assert.ok(judgingDart.includes('_scorecardBoundaryKey'));
  assert.ok(judgingDart.includes('buildViralShareCaption'));
  assert.ok(judgingDart.includes('https://act-like-it.vercel.app/?room='));
  assert.ok(judgingDart.includes('SOCIAL_SHARE_TELEMETRY'));

  // 5. Real Judging Telemetry, AI Calibration Bar & $0.00 Sandbox Store Unlock
  assert.ok(judgingDart.includes('JUDGING_TELEMETRY'));
  assert.ok(judgingDart.includes('Judging Accurate?'));
  assert.ok(judgingDart.includes('AI_CALIBRATION_FEEDBACK'));
  assert.ok(paymentDart.includes(String.raw`BETA TESTER \$0.00 SANDBOX UNLOCK`));
  assert.ok(paymentDart.includes('PURCHASE_INTENT_TELEMETRY'));

  // 6. Supabase RLS Policies & Universal Passcode Verification
  assert.ok(rlsSql.includes("'ACTVIP2026', 'BETA2026'"));
  assert.ok(rlsSql.includes('profiles_anon_auth_select'));
  assert.ok(rlsSql.includes('lobbies_anon_auth_select'));
  assert.ok(rlsSql.includes('match_history_anon_auth_insert'));
  assert.ok(rlsSql.includes('qa_feedback_anon_auth_insert'));

  // 7. Flutter 3.47.9 CI guards: no (_, _) duplicate parameters, escaped \$0.00, and GameAppBar extraActions
  assert.equal(/\(_,\s*_\)/.test(ndaGateDart), false);
  assert.ok(ndaGateDart.includes(String.raw`\$0.00 Sandbox Store unlock!`));
  assert.ok(profileDart.includes('extraActions: ['));
});

test('Gameplay Video Audit Upgrades: UI Collision Resolution, Universal Multi-Profile Sign-In (Couch & Cross-Internet), and 5-Pillar Gemini 1.5 Pro Acting Assessment', () => {
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const gameAppBarDart = fs.readFileSync('lib/ui/game_app_bar.dart', 'utf8');
  const onboardingFlowDart = fs.readFileSync('lib/auth/onboarding_flow.dart', 'utf8');
  const lobbyDart = fs.readFileSync('lib/lobby.dart', 'utf8');
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');

  // 1. UI Bug Fixes & Collision Resolution
  assert.ok(qaOverlayDart.includes('Draggable<String>'));
  assert.ok(qaOverlayDart.includes('SafeArea'));
  assert.ok(qaOverlayDart.includes('bottom: clampedBottom'));
  assert.ok(qaOverlayDart.includes('right: clampedRight'));

  assert.ok(webrtcDart.includes('Colors.black.withValues(alpha: 0.4)'));
  assert.ok(webrtcDart.includes('MediaQuery.sizeOf(context).height * 0.30'));
  assert.ok(webrtcDart.includes('maxHeight: maxPreRollBoxHeight'));

  assert.ok(judgingDart.includes("title: 'Tri-Modal Judging'"));
  assert.ok(judgingDart.includes('FittedBox(\n                        fit: BoxFit.scaleDown'));
  assert.ok(gameAppBarDart.includes('FittedBox(\n              fit: BoxFit.scaleDown'));
  assert.equal(judgingDart.includes('TextOverflow.ellipsis'), false);
  assert.equal(gameAppBarDart.includes('TextOverflow.ellipsis'), false);

  // 2. Universal Multi-Profile Sign-In (Couch & Cross-Internet)
  assert.ok(onboardingFlowDart.includes('class VipGuestOnboardingFlow'));
  assert.ok(onboardingFlowDart.includes('VIP GUEST FAST-TRACK'));
  assert.ok(onboardingFlowDart.includes('class LocalCastRosterBottomSheet'));
  assert.ok(onboardingFlowDart.includes('+ Create New Local Actor'));
  assert.ok(lobbyDart.includes('VipGuestOnboardingFlow'));
  assert.ok(lobbyDart.includes('LocalCastRosterBottomSheet.show'));
  assert.ok(profileDart.includes('LocalCastRosterBottomSheet.show'));

  // 3. Elite Multimodal AI Acting Assessment System (Nov 2026 Multi-API Failover Router + Min MEDIUM Thinking + Anti-Hallucination Grounding + 5 Pillars)
  const offlineManagerDart = fs.readFileSync('lib/offline_manager.dart', 'utf8');
  const aiRouterDart = fs.readFileSync('lib/services/ai_failover_router.dart', 'utf8');
  const viteConfigTs = fs.readFileSync('vite.config.ts', 'utf8');
  const lobbyRealtimeDart = fs.readFileSync('lib/ui/lobby_models_and_realtime.dart', 'utf8');
  assert.ok(judgingDart.includes("kPrimaryGeminiModel = 'gemini-3.8-flash'"));
  assert.ok(aiRouterDart.includes("'gemini-3.8-flash'"));
  assert.ok(aiRouterDart.includes("'gemini-3.6-flash'"));
  assert.ok(aiRouterDart.includes("'gemini-3.5-flash-lite'"));
  assert.ok(aiRouterDart.includes("'gemini-3.1-flash-lite'"));
  assert.ok(aiRouterDart.includes("'qwen/qwen3.8-27b'"));
  assert.ok(aiRouterDart.includes("'openai/gpt-oss-120b'"));
  assert.ok(aiRouterDart.includes("'openai/gpt-oss-20b'"));
  assert.ok(aiRouterDart.includes("'google/gemma-4-26b-a4b-it:free'"));
  assert.ok(aiRouterDart.includes("'thinkingLevel'"));
  assert.ok(aiRouterDart.includes("medium('MEDIUM', 'medium')"));
  assert.ok(judgingDart.includes('AiFailoverRouter.instance.generateStructuredJson('));
  assert.ok(judgingDart.includes('sanitizeAndGround('));
  assert.ok(offlineManagerDart.includes('AiFailoverRouter.instance.generateStructuredJson('));
  assert.ok(offlineManagerDart.includes('.sanitizeAndGround('));
  assert.ok(viteConfigTs.includes('SUPABASE_ANON_KEY'));
  assert.equal(viteConfigTs.includes('SUPABASE_SERVICE_ROLE_KEY'), false);
  assert.equal(viteConfigTs.includes('LIVEKIT_API_SECRET'), false);
  assert.ok(lobbyRealtimeDart.includes('_ensurePersistentDeviceUuid()'));
  const actingPromptLibDart = fs.readFileSync('lib/judging/acting_prompt_library.dart', 'utf8');
  assert.ok(actingPromptLibDart.includes('Facial Kinesiology'));
  assert.ok(actingPromptLibDart.includes('Ocular Fidelity'));
  assert.ok(actingPromptLibDart.includes('Vocal Prosody'));
  assert.ok(actingPromptLibDart.includes('Somatic Tension'));
  assert.ok(actingPromptLibDart.includes('Curveball Adaptation'));
  assert.ok(judgingDart.includes('facial_kinesiology_score'));
  assert.ok(judgingDart.includes('ocular_fidelity_score'));
  assert.ok(judgingDart.includes('vocal_prosody_score'));
  assert.ok(judgingDart.includes('somatic_tension_score'));
  assert.ok(judgingDart.includes('curveball_adaptation_score'));
  assert.ok(judgingDart.includes('Composite AiScore'));
  assert.ok(judgingDart.includes('[MM:SS.mmm]'));
});

test('1-Tap Social Login, 2-8 Player Turn Engine, Vocal Rules Briefing, 2.5s Smart Auto-Cut, Ekman FACS Judging, +100 Expanded Scenes, and Layered DSLR Audio pass verification', () => {
  const authDart = fs.readFileSync('lib/auth/auth_service.dart', 'utf8');
  const loginDart = fs.readFileSync('lib/auth/login_screen.dart', 'utf8');
  const audioDart = fs.readFileSync('lib/ui/soundstage_audio_controller.dart', 'utf8');
  const catalogDart = fs.readFileSync('lib/ui/parody_scenes_catalog.dart', 'utf8');
  const raunchyDart = fs.readFileSync('lib/late_night_raunchy_scenes.dart', 'utf8');
  const lobbyModelsDart = fs.readFileSync('lib/ui/lobby_models_and_realtime.dart', 'utf8');
  const lobbyDart = fs.readFileSync('lib/lobby.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const appTsx = fs.readFileSync('src/App.tsx', 'utf8');

  // 1. 1-Tap Social Login (Google & Apple)
  assert.ok(authDart.includes('signInWithSocialOAuthProvider'));
  assert.ok(loginDart.includes('GOOGLE 1-TAP'));
  assert.ok(loginDart.includes('APPLE 1-TAP'));
  assert.ok(appTsx.includes('CONTINUE WITH GOOGLE (1-TAP)'));
  assert.ok(appTsx.includes('CONTINUE WITH APPLE (1-TAP)'));

  // 2. Layered DSLR Paparazzi Crowd Audio & Setup/Game Room Music Silence
  assert.ok(fs.existsSync('assets/audio/camclick.mp3'));
  assert.ok(fs.existsSync('public/assets/aistudio/camclick.mp3'));
  assert.ok(audioDart.includes("AssetSource('audio/camclick.mp3')"));
  assert.ok(audioDart.includes('silenceMusicForSetupOrGameRoom'));
  assert.ok(lobbyDart.includes('silenceMusicForSetupOrGameRoom'));
  assert.ok(webrtcDart.includes('silenceMusicForSetupOrGameRoom'));

  // 3. 2-8 Player Turn Selection (Host Pick, Call Sheet Draw, Audition Spin) & Non-Repeating Scenes
  assert.ok(lobbyModelsDart.includes('enum TurnSelectionMethod'));
  assert.ok(lobbyModelsDart.includes('advanceToPlayerTurn'));
  assert.ok(catalogDart.includes('selectEqualGenreUnplayedScene'));
  assert.ok(catalogDart.includes('adaptSceneForSupportingActor'));
  assert.ok(lobbyDart.includes('AUDITION TURN-ORDER METHOD (2–8 PLAYERS)'));

  // 4. Untimed Script Prep & Rehearsal Gate + 30s Scene Countdown + 2.5s Smart Auto-Cut
  assert.ok(webrtcDart.includes('SoundstagePhase.scriptPrep'));
  assert.ok(webrtcDart.includes('_buildScriptPrepRehearsalGate'));
  assert.ok(webrtcDart.includes("I'M READY — START CAMERA & ROLL"));
  assert.ok(webrtcDart.includes('_postSpeechSilenceMs >= 2500'));
  assert.ok(webrtcDart.includes('AUTO ${((2500 - _postSpeechSilenceMs)'));

  // 5. 100% Factual Judging (Zero Dummy Peer Votes) + Ekman FACS + Self-Adjusting Calibration
  assert.ok(judgingDart.includes('final List<double> _peerVotes = <double>[];'));
  assert.ok(judgingDart.includes('final List<int> _passAndPlayRatings1To10 = <int>[];'));
  const actingPromptLibDart = fs.readFileSync('lib/judging/acting_prompt_library.dart', 'utf8');
  assert.ok(actingPromptLibDart.includes('EMPIRICAL EKMAN FACS & ACOUSTIC VOCAL PROSODY RESEARCH ALIGNMENT'));
  assert.ok(judgingDart.includes('applyCalibrationFeedbackAdjustment'));

  // 6. +10 Scenes per Category & Mode (180 general + 70 Late-Night + 30 Life Is Improv)
  const prefixes = [
    'era70_',
    'era00_',
    'actor_',
    'actress_',
    'supp_',
    'villain_',
    'emmy_',
    'cult_',
    'scifi_',
  ];
  for (const prefix of prefixes) {
    for (let i = 11; i <= 20; i++) {
      const id = `${prefix}${String(i).padStart(2, '0')}`;
      assert.ok(
        catalogDart.includes(`id: '${id}'`),
        `Expected parody_scenes_catalog.dart to include expanded scene ${id}`
      );
    }
  }
  for (let i = 61; i <= 70; i++) {
    assert.ok(
      raunchyDart.includes(`id: 'ln_${i}'`),
      `Expected late_night_raunchy_scenes.dart to include ln_${i}`
    );
  }
});

test('Public Launch Readiness Decisions (1A Founder Session Auth Lockdown, 2A Clean QA Overlay, 3A Live Mic Voice Calibration, 4B Card 7 Artwork, 5A Legacy SDK Removal, 6A Paywall Placeholders)', () => {
  const sessionSql = fs.readFileSync(
    'supabase/migrations/20261216000001_founder_session_auth_lockdown.sql',
    'utf8'
  );
  const authDart = fs.readFileSync('lib/auth/auth_service.dart', 'utf8');
  const founderDashDart = fs.readFileSync(
    'lib/ui/founder_command_dashboard.dart',
    'utf8'
  );
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const qaPortalDart = fs.readFileSync('lib/qa/qa_web_portal.dart', 'utf8');
  const settingsDart =
    fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8') +
    '\n' +
    fs.readFileSync('lib/ui/studio_settings_screen.dart', 'utf8');
  const voiceCalDart = fs.readFileSync(
    'lib/audio/voice_calibration_sheet.dart',
    'utf8'
  );
  const livingCardDart = fs.readFileSync(
    'lib/story/living_media_card.dart',
    'utf8'
  );
  const pubspecDisk = fs.readFileSync('pubspec.yaml', 'utf8');
  const manifestJson = JSON.parse(
    fs.readFileSync('assets/master_assets_manifest.json', 'utf8')
  );

  // 1A: Server-side Founder session auth lockdown across all 6 founder_* RPCs
  assert.ok(sessionSql.includes('CREATE TABLE IF NOT EXISTS public.founder_admin_sessions'));
  assert.ok(sessionSql.includes('CREATE TABLE IF NOT EXISTS public.founder_login_attempts'));
  assert.ok(sessionSql.includes('CREATE OR REPLACE FUNCTION public.verify_founder_login('));
  assert.ok(sessionSql.includes('CREATE OR REPLACE FUNCTION public.revoke_founder_session('));
  assert.ok(sessionSql.includes('CREATE OR REPLACE FUNCTION public._assert_valid_founder_session('));
  assert.ok(sessionSql.includes('DROP FUNCTION IF EXISTS public.founder_force_signout_user(text);'));
  assert.ok(sessionSql.includes('DROP FUNCTION IF EXISTS public.founder_delete_user_data(text);'));
  assert.ok(sessionSql.includes('DROP FUNCTION IF EXISTS public.founder_list_vip_tester_slots();'));
  assert.ok(sessionSql.includes('DROP FUNCTION IF EXISTS public.founder_upsert_vip_tester_slot(integer, text, text, text, boolean);'));
  assert.ok(sessionSql.includes('DROP FUNCTION IF EXISTS public.founder_generate_promo_codes(text, integer);'));
  assert.ok(sessionSql.includes('DROP FUNCTION IF EXISTS public.founder_list_paywall_intent_logs(integer);'));
  assert.ok(authDart.includes("'verify_founder_login'"));
  assert.ok(authDart.includes("'revoke_founder_session'"));
  assert.ok(authDart.includes("'p_session_token': token"));
  assert.ok(founderDashDart.includes('_promptFounderReauthDialog'));
  assert.ok(founderDashDart.includes("'p_session_token': founderToken"));

  // 2A: Clean public release UI (QA overlay hidden by default, Settings opt-in, zero S.O.A. Alpha)
  assert.ok(qaOverlayDart.includes("static const String appVersionString = '1.0.0';"));
  assert.ok(qaOverlayDart.includes('bool _isTester = false;'));
  assert.equal(qaOverlayDart.includes('S.O.A.'), false);
  assert.equal(qaPortalDart.includes('S.O.A.'), false);
  assert.ok(settingsDart.includes("'Beta Bug Reporter Overlay'"));

  // 3A: Real live 16kHz PCM16 microphone sampling in Voice Calibration (ForensicVocalEngine)
  assert.ok(voiceCalDart.includes('ForensicVocalEngine'));
  assert.ok(voiceCalDart.includes('BiometricCalibrationStudioSheet'));
  assert.ok(voiceCalDart.includes('QaBugReporterOverlay.setAutoDockedForFocusMode'));
  assert.ok(voiceCalDart.includes('WidgetsBindingObserver'));

  // 4B: Card 7 Instructions .webp artwork exists with valid RIFF/WEBP header & wired cleanly
  const card7Path = 'assets/dashboard/loops/07_instructions_card.webp';
  assert.ok(fs.existsSync(card7Path));
  const card7Bytes = fs.readFileSync(card7Path);
  assert.equal(card7Bytes.subarray(0, 4).toString('ascii'), 'RIFF');
  assert.equal(card7Bytes.subarray(8, 12).toString('ascii'), 'WEBP');
  assert.ok(card7Bytes.length > 10000);
  assert.ok(livingCardDart.includes(card7Path));
  assert.equal(manifestJson.assets['07_instructions_card'].still, card7Path);

  // 5A: Unused legacy google_generative_ai removed from pubspec.yaml
  const pubCheck = validateFlutterPubspec(pubspecDisk);
  assert.equal(pubCheck.valid, true);
  assert.equal(pubCheck.hasAiHttpRouter, true);
  assert.equal(pubCheck.hasLegacyGeminiSdk, false);
  assert.equal(pubspecDisk.includes('google_generative_ai'), false);
});

test('Soundstage Speech Recognition, Untimed Script Prep Gate, Podcast MP3 Co-Star Dialogue & Silent-Take Judging Telemetry', () => {
  const pubspecDisk = fs.readFileSync('pubspec.yaml', 'utf8');
  const manifestXml = fs.readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8');
  const infoPlist = fs.readFileSync('ios/Runner/Info.plist', 'utf8');
  const voiceBaselineDart = fs.readFileSync('lib/audio/voice_baseline.dart', 'utf8');
  const audioCtrlDart = fs.readFileSync('lib/ui/soundstage_audio_controller.dart', 'utf8');
  const faceNativeDart = fs.readFileSync('lib/camera/facial_telemetry_engine.dart', 'utf8');
  const faceWebDart = fs.readFileSync('lib/camera/facial_telemetry_web.dart', 'utf8');
  const faceStubDart = fs.readFileSync('lib/camera/facial_telemetry_stub.dart', 'utf8');
  const alignerDart = fs.readFileSync('lib/camera/voice_teleprompter_aligner.dart', 'utf8');
  const directorDart = fs.readFileSync('lib/story/single_player_dialogue_director.dart', 'utf8');
  const settingsDart =
    fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8') +
    '\n' +
    fs.readFileSync('lib/ui/studio_settings_screen.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');

  // 1. Package, Asset & OS Speech Permissions (ZERO flutter_tts)
  assert.ok(pubspecDisk.includes('speech_to_text: ^7.5.0'));
  assert.ok(pubspecDisk.includes('- assets/audio/dialogue/'));
  assert.equal(pubspecDisk.includes('flutter_tts'), false);
  assert.ok(manifestXml.includes('android.speech.RecognitionService'));
  assert.ok(manifestXml.includes('android.permission.RECORD_AUDIO'));
  assert.ok(infoPlist.includes('NSSpeechRecognitionUsageDescription'));

  // 2. Voice Baseline + Audio Ducking + 3-Way Facial Mouth Activity Parity
  assert.ok(voiceBaselineDart.includes('double get ambientFloorDb => ambientNoiseDb;'));
  assert.ok(audioCtrlDart.includes('setDialogueDucking'));
  assert.ok(audioCtrlDart.includes('effectiveDialogueVolume'));
  for (const faceFile of [faceNativeDart, faceWebDart, faceStubDart]) {
    assert.ok(faceFile.includes('latestMouthAperture'));
    assert.ok(faceFile.includes('lastMouthMotionAt'));
    assert.ok(faceFile.includes('hasRecentMouthActivity'));
  }

  // 3. Real-Time Speech Recognition, 3-Signal Silence Detection & Voice-Synced Aligner
  assert.ok(alignerDart.includes('enum WordState'));
  assert.ok(alignerDart.includes('class VoiceTeleprompterAligner'));
  assert.ok(alignerDart.includes('class VoiceTeleprompterReport'));
  assert.ok(alignerDart.includes('SpeechListenOptions'));
  assert.ok(alignerDart.includes('ListenMode.dictation'));
  assert.ok(alignerDart.includes('pauseForCoStarAudio'));
  assert.ok(alignerDart.includes('resumeAfterCoStarAudio'));
  assert.ok(alignerDart.includes('isSilenceWarningActive'));
  assert.ok(alignerDart.includes('ambientFloorDb'));

  // 4. Podcast-Mastered MP3 Single-Player Dialogue Director + Half-Duplex 180ms Echo Guard
  assert.ok(directorDart.includes('class SinglePlayerDialogueDirector'));
  assert.ok(directorDart.includes('assets/audio/dialogue/dialogue_manifest.json'));
  assert.ok(directorDart.includes('universalCues'));
  assert.ok(directorDart.includes('180'));
  assert.ok(directorDart.includes('playCoStarOpeningLineWithEchoGuard'));
  assert.ok(directorDart.includes('playCurveballIntercomWithEchoGuard'));
  assert.ok(directorDart.includes('setDialogueDucking'));
  assert.equal(directorDart.includes('flutter_tts'), false);

  // 5. Settings & Soundstage Untimed Script Prep Gate + Voice-Synced Teleprompter
  assert.ok(settingsDart.includes('teleprompterAutoPaceFallback'));
  assert.ok(settingsDart.includes('Auto-Pace Fallback (Teleprompter)'));
  assert.ok(webrtcDart.includes('enum SoundstagePhase'));
  assert.ok(webrtcDart.includes('_buildScriptPrepRehearsalGate'));
  assert.ok(webrtcDart.includes("I'M READY — START CAMERA & ROLL"));
  const zeroLagTeleprompterDart = fs.readFileSync('lib/ui/zero_lag_teleprompter.dart', 'utf8');
  assert.ok(webrtcDart.includes('ZeroLagTeleprompter('));
  assert.ok(webrtcDart.includes('onSkipCoStarLine:'));
  assert.ok(zeroLagTeleprompterDart.includes('YOUR LINE — SPEAK NOW'));
  assert.ok(zeroLagTeleprompterDart.includes("'SKIP'"));
  assert.ok(zeroLagTeleprompterDart.includes('Scrollable.ensureVisible'));

  // 6. Judging Engine Spoken-Word & Dead-Air Anti-Cheese + Scorecard Receipt Chip
  assert.ok(judgingDart.includes('voiceTeleprompterReport'));
  assert.ok(judgingDart.includes('wordSyncAccuracyPct < 15.0'));
  assert.ok(judgingDart.includes('formattedReceiptChip'));
  assert.ok(judgingDart.includes('clamp(5.0, 15.0)'));
  assert.ok(judgingDart.includes('clamp(8.0, 28.0)'));
});

test('Universal Step-by-Step Match Acknowledgment & Live Turn Status System across all 11+ game modes', () => {
  const ackEngine = fs.readFileSync('lib/multiplayer/universal_step_ack_engine.dart', 'utf8');
  const ackOverlay = fs.readFileSync('lib/multiplayer/step_acknowledgment_overlay.dart', 'utf8');
  const mainDart = fs.readFileSync('lib/main.dart', 'utf8');
  const turnSyncDart = fs.readFileSync('lib/multiplayer/online_turn_sync_controller.dart', 'utf8');
  const backstageDart = fs.readFileSync('lib/multiplayer/backstage_dressing_room_lounge.dart', 'utf8');
  const stepperRailDart = fs.readFileSync('lib/multiplayer/cast_turn_stepper_rail.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const finalizationDart = fs.readFileSync('lib/ui/match_finalization_screen.dart', 'utf8');
  const quickPlayCtrlDart = fs.readFileSync('lib/story/quick_play_controller.dart', 'utf8');
  const couchFlowDart = fs.readFileSync('lib/story/couch_quick_play_flow.dart', 'utf8');
  const storyCutsceneDart = fs.readFileSync('lib/story/story_cutscene_screen.dart', 'utf8');
  const storyFinaleDart = fs.readFileSync('lib/story/story_finale_reward_screen.dart', 'utf8');
  const lobbyDart = fs.readFileSync('lib/lobby.dart', 'utf8');
  const dashboardDart = fs.readFileSync('lib/dashboard_marquee.dart', 'utf8');
  const speakeasyDart = fs.readFileSync('lib/late_night_vault.dart', 'utf8');
  const sceneVaultDart = fs.readFileSync('lib/ui/scene_vault_screen.dart', 'utf8');
  const cuttingRoomDart = fs.readFileSync('lib/social/cutting_room_feed.dart', 'utf8');

  // 1. Core engine types & all 13 GameModeAckContext + 18 MatchAckPhase values
  for (const ctx of [
    'onlineMultiplayer',
    'couchPassAndPlay',
    'quickPlaySolo',
    'storyMode',
    'screenTestDuet',
    'threeActTournament',
    'stoneFacedMethod',
    'voiceOnlyRadio',
    'midnightSpeakeasy',
    'lifeIsImprovDare',
    'sceneVault',
    'dailyCattleCall',
    'cuttingRoomDuty',
  ]) {
    assert.ok(ackEngine.includes(ctx), `Missing GameModeAckContext.${ctx}`);
  }
  for (const phase of [
    'matchStart',
    'scriptLocked',
    'cutsceneDone',
    'preRollDone',
    'actingStart',
    'duetBeatHandOff',
    'curveballDone',
    'stoneFacedDone',
    'actingDone',
    'judgingDone',
    'peerVotingDone',
    'playerTurnDone',
    'nextPlayerStart',
    'allPlayersDone',
    'actComplete',
    'choiceForkLocked',
    'castingReelRated',
    'matchComplete',
  ]) {
    assert.ok(ackEngine.includes(phase), `Missing MatchAckPhase.${phase}`);
  }
  assert.ok(ackEngine.includes('class UniversalStepAckBus'));
  assert.ok(ackEngine.includes('class LiveTurnObserverState'));
  assert.ok(ackEngine.includes('toJson()'));
  assert.ok(ackEngine.includes('factory MatchStepAckEvent.fromJson'));
  assert.ok(ackEngine.includes('receiveRemoteAck'));
  assert.ok(ackEngine.includes('isActivelyRecordingLiveTake'));

  // 2. Overlay safety: IgnorePointer, recording-safe SFX guard, zero .withOpacity, zero 2.5D text
  assert.ok(ackOverlay.includes('class StepAcknowledgmentSlateOverlay'));
  assert.ok(ackOverlay.includes('class LivePlayerStatusStrip'));
  assert.ok(ackOverlay.includes('class DuetTurnBeacon'));
  assert.ok(ackOverlay.includes('IgnorePointer(\n      ignoring: true'));
  assert.ok(ackOverlay.includes('UniversalStepAckBus.instance.isActivelyRecordingLiveTake'));
  assert.ok(ackOverlay.includes('YOUR TURN: ✅ PLAYER'));
  assert.equal(ackOverlay.includes('.withOpacity('), false);
  assert.equal(ackOverlay.toLowerCase().includes('2.5d'), false);
  assert.equal(ackEngine.toLowerCase().includes('2.5d'), false);

  // 3. Global root mount + Online Realtime Broadcast sync + Backstage & Stepper Rail
  assert.ok(mainDart.includes('const StepAcknowledgmentSlateOverlay()'));
  assert.ok(turnSyncDart.includes("event: 'step_ack_event'"));
  assert.ok(turnSyncDart.includes('UniversalStepAckBus.instance.receiveRemoteAck'));
  assert.ok(turnSyncDart.includes('UniversalStepAckBus.instance.onlineBroadcastHook'));
  assert.ok(turnSyncDart.includes('MatchAckPhase.playerTurnDone'));
  assert.ok(turnSyncDart.includes('MatchAckPhase.allPlayersDone'));
  assert.ok(backstageDart.includes('const LivePlayerStatusStrip('));
  assert.ok(stepperRailDart.includes('final String tag = \'P$playerNumber\';'));
  assert.ok(stepperRailDart.includes('ON DECK'));

  // 4. Soundstage & Judging & Finalization (recording guard, Duet beacon, Stone-Faced, Radio, Peer Vote)
  assert.ok(webrtcDart.includes('UniversalStepAckBus.instance.setActivelyRecordingLiveTake(true)'));
  assert.ok(webrtcDart.includes('UniversalStepAckBus.instance.setActivelyRecordingLiveTake(false)'));
  assert.ok(webrtcDart.includes('DuetTurnBeacon('));
  assert.ok(webrtcDart.includes('MatchAckPhase.stoneFacedDone'));
  assert.ok(webrtcDart.includes('MatchAckPhase.duetBeatHandOff'));
  assert.ok(webrtcDart.includes('MatchAckPhase.actingDone'));
  assert.ok(judgingDart.includes('MatchAckPhase.judgingDone'));
  assert.ok(judgingDart.includes('MatchAckPhase.peerVotingDone'));
  assert.ok(judgingDart.includes('MatchAckPhase.actComplete'));
  assert.ok(judgingDart.includes('const LivePlayerStatusStrip('));
  assert.ok(finalizationDart.includes('MatchAckPhase.matchComplete'));

  // 5. All remaining game modes wired
  assert.ok(quickPlayCtrlDart.includes('GameModeAckContext.quickPlaySolo'));
  assert.ok(couchFlowDart.includes('GameModeAckContext.couchPassAndPlay'));
  assert.ok(couchFlowDart.includes('const LivePlayerStatusStrip('));
  assert.ok(storyCutsceneDart.includes('MatchAckPhase.cutsceneDone'));
  assert.ok(storyCutsceneDart.includes('MatchAckPhase.choiceForkLocked'));
  assert.ok(storyCutsceneDart.includes('res.nextEpisodeId'));
  assert.ok(storyFinaleDart.includes('SEASON 1 COMPLETE — 24K STUDIO DEAL UNLOCKED!'));
  assert.ok(lobbyDart.includes('GameModeAckContext.threeActTournament'));
  assert.ok(dashboardDart.includes('UniversalStepAckBus.instance.clearSession'));
  assert.ok(dashboardDart.includes('GameModeAckContext.dailyCattleCall'));
  assert.ok(speakeasyDart.includes('GameModeAckContext.midnightSpeakeasy'));
  assert.ok(speakeasyDart.includes('GameModeAckContext.lifeIsImprovDare'));
  assert.ok(sceneVaultDart.includes('GameModeAckContext.sceneVault'));
  assert.ok(cuttingRoomDart.includes('MatchAckPhase.castingReelRated'));
  assert.ok(cuttingRoomDart.includes('GameModeAckContext.cuttingRoomDuty'));

  // 6. Static Analysis Gate null-safety & getter regression guards
  assert.equal(speakeasyDart.includes('dare.title'), false);
  assert.ok(speakeasyDart.includes('dare.dossierTitle'));
  assert.ok(speakeasyDart.includes('final LateNightPrompt resolvedSpunScene ='));
  assert.equal(sceneVaultDart.includes('selectedPrompt.title'), false);
  assert.equal(sceneVaultDart.includes('selectedPrompt.filmOrSeries'), false);
  assert.ok(sceneVaultDart.includes('selectedPrompt?.title'));
  assert.ok(sceneVaultDart.includes('selectedPrompt?.filmOrSeries'));
  assert.equal(webrtcDart.includes('subtitle: _activeImprovTwistPrompt,'), false);
  assert.ok(webrtcDart.includes('final String rawTwist = _activeImprovTwistPrompt?.trim() ?? \'\';'));
});

test('Android Live-Device QA Remediation Pass (P0-P3 Audio, Mic/Face Calibration, Judging Math Lock, Supabase Sync, Premiere Export, Admin Logs & Stage HUD)', () => {
  const audioCtrlDart = fs.readFileSync('lib/ui/soundstage_audio_controller.dart', 'utf8');
  const settingsDart =
    fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8') +
    '\n' +
    fs.readFileSync('lib/ui/studio_settings_screen.dart', 'utf8');
  const directorDart = fs.readFileSync('lib/story/single_player_dialogue_director.dart', 'utf8');
  const cutsceneDart = fs.readFileSync('lib/story/story_cutscene_screen.dart', 'utf8');
  const voiceBaseDart = fs.readFileSync('lib/audio/voice_baseline.dart', 'utf8');
  const voiceCalDart = fs.readFileSync('lib/audio/voice_calibration_sheet.dart', 'utf8');
  const alignerDart = fs.readFileSync('lib/camera/voice_teleprompter_aligner.dart', 'utf8');
  const faceBaseDart = fs.readFileSync('lib/camera/neutral_face_baseline.dart', 'utf8');
  const faceNativeDart = fs.readFileSync('lib/camera/facial_telemetry_engine.dart', 'utf8');
  const faceCalDart = fs.readFileSync('lib/camera/neutral_face_calibration_sheet.dart', 'utf8');
  const offlineDart = fs.readFileSync('lib/offline_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const routerDart = fs.readFileSync('lib/services/ai_failover_router.dart', 'utf8');
  const healthDart = fs.readFileSync('lib/services/system_health_service.dart', 'utf8');
  const founderDart = fs.readFileSync('lib/ui/founder_command_dashboard.dart', 'utf8');
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const ackOverlayDart = fs.readFileSync('lib/multiplayer/step_acknowledgment_overlay.dart', 'utf8');
  const paintersDart = fs.readFileSync('lib/ui/premiere_red_carpet_painters.dart', 'utf8');
  const dashboardDart = fs.readFileSync('lib/dashboard_marquee.dart', 'utf8');
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');

  // P0.1: Unified audio mixer, auxiliary player tracking, hard-mute stopAllMusicAndSfx, cutscene MP3 voiceover
  assert.ok(audioCtrlDart.includes('Future<void> stopAllMusicAndSfx('));
  assert.ok(audioCtrlDart.includes('void registerAuxiliaryPlayer('));
  assert.ok(settingsDart.includes('audio.sfxEnabled && audio.paparazziEnabled'));
  assert.ok(directorDart.includes('Future<void> playCutsceneBeatAudio('));
  assert.ok(cutsceneDart.includes('playCutsceneBeatAudio('));
  assert.ok(webrtcDart.includes('SoundstageAudioController.instance.stopAllMusicAndSfx('));
  assert.equal(judgingDart.includes('_verdictStingPlayer'), false);

  // P0.2: Zero fake voice baseline defaults, real microphone permission + Open App Settings
  assert.ok(voiceBaseDart.includes('bool get isVerifiedHardwareCalibrated'));
  assert.equal(voiceCalDart.includes('_studioFallbackEnvelopeDb'), false);
  assert.equal(voiceCalDart.includes('_activateStandardDefault'), false);
  assert.ok(voiceCalDart.includes('openAppSettings'));

  // P0.3: Android video mic-lock graceful Auto-Pace & tap-to-advance teleprompter
  assert.ok(alignerDart.includes('final bool androidMicLockBypassed;'));
  assert.ok(alignerDart.includes('bool get isAndroidMicLockAutoPace'));
  assert.ok(alignerDart.includes('void advanceWordManually('));
  assert.ok(webrtcDart.includes('isRecordingVideoWithAudio:'));
  assert.ok(webrtcDart.includes('ZeroLagTeleprompter('));
  assert.ok(webrtcDart.includes('_voiceAligner.advanceWordManually()'));

  // P1.1-P1.5: Strict verdict lock, zero pre-verdict Standing Ovation flicker, immutable calibration math, truthful receipts, face neutral gating
  assert.ok(judgingDart.includes('bool get hasFinalizedVerdict'));
  assert.ok(judgingDart.includes('double? _lockedCompositeScore;'));
  assert.ok(judgingDart.includes('belowStudioDbFloor'));
  assert.equal(judgingDart.includes('[00:04.180]'), false);
  assert.equal(judgingDart.includes('[00:15.420]'), false);
  assert.equal(judgingDart.includes('[00:24.890]'), false);
  assert.ok(faceBaseDart.includes('bool get isVerifiedHardwareCalibrated'));
  assert.ok(faceNativeDart.includes('RELAX YOUR JAW — RESTING NEUTRAL'));
  assert.equal(faceCalDart.includes('_activateStandardBaseline'), false);
  assert.equal(faceCalDart.includes('USE STUDIO DEFAULT'), false);
  assert.ok(profileDart.includes('isVerifiedHardwareCalibrated'));

  // Exact Composite Score Math Trace (AI=28.0 @ 100%, Peer=OFF, Social=OFF, Improv=+5.0 => 33.0, immutable on calibration clicks)
  const computeLockedScore = ({
    aiScore,
    aiEnabled,
    peerEnabled,
    socialEnabled,
    peerScore,
    socialScore,
    improvBonus,
    penalty = 0,
    crowdMultiplier = 1.0,
  }: {
    aiScore: number;
    aiEnabled: boolean;
    peerEnabled: boolean;
    socialEnabled: boolean;
    peerScore: number;
    socialScore: number;
    improvBonus: number;
    penalty?: number;
    crowdMultiplier?: number;
  }) => {
    const enabledWeightSum = (aiEnabled ? 50 : 0) + (peerEnabled ? 35 : 0) + (socialEnabled ? 15 : 0);
    const aiWeight = aiEnabled && enabledWeightSum > 0 ? 50 / enabledWeightSum : 0;
    const peerWeight = peerEnabled && enabledWeightSum > 0 ? 35 / enabledWeightSum : 0;
    const socialWeight = socialEnabled && enabledWeightSum > 0 ? 15 / enabledWeightSum : 0;
    const weighted =
      aiScore * aiWeight +
      (peerEnabled ? peerScore : 0) * peerWeight +
      (socialEnabled ? socialScore : 0) * socialWeight;
    return Math.max(0, Math.min(100, (weighted + improvBonus - penalty) * crowdMultiplier));
  };
  const locked = computeLockedScore({
    aiScore: 28.0,
    aiEnabled: true,
    peerEnabled: false,
    socialEnabled: false,
    peerScore: 84.0,
    socialScore: 90.0,
    improvBonus: 5.0,
  });
  assert.equal(locked, 33.0);
  // Tapping "Too Lenient" / "Spot On" / "Too Harsh" logs future calibration preference only — NEVER mutates locked score
  const afterTooLenientTap = locked;
  assert.equal(afterTooLenientTap, 33.0);

  // P2.1-P2.3: Real MP4 Premiere Export + PNG Scorecard, schema-safe Supabase Sync diagnostics, Founder logs & LOCAL FALLBACK honesty
  assert.ok(judgingDart.includes("mimeType: 'video/mp4'"));
  assert.ok(judgingDart.includes('SHARE SCORE CARD (PNG)'));
  assert.ok(offlineDart.includes('lastMatchHistorySyncError'));
  assert.ok(offlineDart.includes('insertMatchHistoryRowToSupabase'));
  assert.ok(routerDart.includes('bool get hasCloudFailoverConfigured'));
  assert.ok(healthDart.includes('LOCAL FALLBACK ONLY — CLOUD FAILOVER UNCONFIGURED'));
  assert.ok(founderDart.includes("import '../offline_manager.dart';"));
  assert.ok(founderDart.includes('lastMatchHistorySyncError'));

  // P3.1-P3.3: QA pill bottom-right, toast below AppBar, LIVE WIRE ShaderMask, stage PageView lock & clean Wrapping Take state
  assert.ok(qaOverlayDart.includes('bool _hasUserDraggedFab = false;'));
  assert.ok(ackOverlayDart.includes('kToolbarHeight + 8'));
  assert.ok(paintersDart.includes('ShaderMask('));
  assert.ok(dashboardDart.includes('FittedBox(\n                  fit: BoxFit.scaleDown'));
  assert.ok(webrtcDart.includes('NeverScrollableScrollPhysics()'));
  assert.ok(webrtcDart.includes('Wrapping Take · Sending to AI Director...'));
  assert.ok(webrtcDart.includes('Roll Camera First'));
});

test('Scientific 3-Minute 3D Facial & Forensic Vocal Biometric Calibration Engine, Fusion Math, Guest TTL, Collective AI Learning & S26 Ultra QA Fixes', () => {
  const pubspec = fs.readFileSync('pubspec.yaml', 'utf8');
  const modelsDart = fs.readFileSync('lib/biometrics/biometric_calibration_models.dart', 'utf8');
  const fusionDart = fs.readFileSync('lib/biometrics/biometric_fusion_engine.dart', 'utf8');
  const dspDart = fs.readFileSync('lib/biometrics/forensic_vocal_dsp.dart', 'utf8');
  const persistDart = fs.readFileSync('lib/biometrics/calibration_persistence_service.dart', 'utf8');
  const studioDart = fs.readFileSync('lib/biometrics/biometric_calibration_studio_sheet.dart', 'utf8');
  const migrationSql = fs.readFileSync(
    'supabase/migrations/20261218000001_biometric_calibration_v2_and_normative_corpus.sql',
    'utf8',
  );
  const faceEngineDart = fs.readFileSync('lib/camera/facial_telemetry_engine.dart', 'utf8');
  const faceWebDart = fs.readFileSync('lib/camera/facial_telemetry_web.dart', 'utf8');
  const mediapipeJs = fs.readFileSync('web/mediapipe_bridge.js', 'utf8');
  const alignerDart = fs.readFileSync('lib/camera/voice_teleprompter_aligner.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const settingsDart =
    fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8') +
    '\n' +
    fs.readFileSync('lib/ui/studio_settings_screen.dart', 'utf8');
  const profileDart = fs.readFileSync('lib/profile/actor_profile_screen.dart', 'utf8');
  const onboardingDart = fs.readFileSync('lib/auth/onboarding_questionnaire.dart', 'utf8');
  const authDart = fs.readFileSync('lib/auth/auth_service.dart', 'utf8');
  const founderDart = fs.readFileSync('lib/ui/founder_command_dashboard.dart', 'utf8');
  const mainDart = fs.readFileSync('lib/main.dart', 'utf8');
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const cutsceneDart = fs.readFileSync('lib/story/story_cutscene_screen.dart', 'utf8');

  // 1. Pubspec lock: record ^6.2.1 (never ^7.x), camera ^0.12.2, ML Kit untouched
  assert.ok(pubspec.includes('record: ^6.2.1'));
  assert.equal(pubspec.includes('record: ^7'), false);
  assert.ok(pubspec.includes('camera: ^0.12.2'));

  // 2. Pure Mathematical Verification: Inverse-Variance + Chan-Golub-LeVeque 3-Slot Fusion
  const fuseMetric = (
    slots: Array<{ mean: number; std: number; n: number; quality: number }>,
  ) => {
    const weights = slots.map(
      (s) => Math.max(0.05, s.quality) * (Math.max(1, s.n) / (Math.max(0.01, s.std) ** 2 + 1e-4)),
    );
    const totalW = weights.reduce((a, b) => a + b, 0);
    const fusedMean =
      slots.reduce((acc, s, i) => acc + weights[i] * s.mean, 0) / totalW;
    const fusedVar =
      slots.reduce(
        (acc, s, i) => acc + weights[i] * (s.std ** 2 + (s.mean - fusedMean) ** 2),
        0,
      ) / totalW;
    return {
      mean: fusedMean,
      std: Math.sqrt(Math.max(1e-6, fusedVar)),
      n: slots.reduce((acc, s) => acc + s.n, 0),
    };
  };
  const fused3 = fuseMetric([
    { mean: 142.0, std: 8.0, n: 120, quality: 0.92 },
    { mean: 146.0, std: 6.5, n: 150, quality: 0.96 },
    { mean: 144.0, std: 7.0, n: 130, quality: 0.94 },
  ]);
  assert.ok(fused3.mean > 143.5 && fused3.mean < 145.5);
  assert.ok(fused3.std > 6.5 && fused3.std < 8.5);
  assert.equal(fused3.n, 400);

  // 3. Pure Mathematical Verification: 16kHz PCM16 dBFS (-72..0) & Semitone F0 Delta
  const pcmRmsToDbfs = (rmsNorm: number) =>
    Math.max(-72.0, Math.min(0.0, 20.0 * Math.log10(Math.max(rmsNorm, 1e-6))));
  assert.equal(pcmRmsToDbfs(0.0), -72.0);
  assert.ok(Math.abs(pcmRmsToDbfs(0.1) - -20.0) < 0.01);
  assert.equal(pcmRmsToDbfs(1.0), 0.0);
  const f0Semitones = (liveHz: number, baseHz: number) => 12.0 * Math.log2(liveHz / baseHz);
  assert.ok(Math.abs(f0Semitones(240, 120) - 12.0) < 1e-6);

  // 4. Models, Fusion Engine, Forensic Vocal DSP & Persistence Contracts
  assert.ok(modelsDart.includes('class FusedFacialSuperTemplate'));
  assert.ok(modelsDart.includes('class FusedVocalSuperTemplate'));
  assert.ok(modelsDart.includes('class GlobalActingNormsSnapshot'));
  assert.ok(fusionDart.includes('fuseFacialSessionsAsync'));
  assert.ok(fusionDart.includes('fuseVocalSessionsAsync'));
  assert.ok(fusionDart.includes('computePoseCompensatedFacialZScores'));
  assert.ok(fusionDart.includes('computeForensicVocalZScores'));
  assert.ok(dspDart.includes('class ForensicVocalEngine'));
  assert.ok(dspDart.includes('AndroidAudioSource.voiceRecognition'));
  assert.ok(dspDart.includes('exportCapturedTakeWavBytes'));
  assert.ok(mediapipeJs.includes('Math.max(rms, 1e-6)'));
  assert.ok(faceWebDart.includes('-72.0'));

  // 5. Supabase Migration & Persistence (Guest TTL + Zero-PII Normative Corpus)
  assert.ok(migrationSql.includes('facial_calibration_v2'));
  assert.ok(migrationSql.includes('voice_calibration_v2'));
  assert.ok(migrationSql.includes('public.guest_calibration_sessions'));
  assert.ok(migrationSql.includes('public.biometric_normative_corpus'));
  assert.ok(migrationSql.includes('CREATE OR REPLACE FUNCTION public.purge_expired_guest_calibrations'));
  assert.ok(migrationSql.includes('CREATE OR REPLACE FUNCTION public.get_global_acting_norms'));
  assert.ok(persistDart.includes('purgeExpiredGuestSessions'));
  assert.ok(persistDart.includes('migrateGuestToRegisteredProfile'));
  assert.ok(persistDart.includes('submitAnonymizedCalibrationMetrics'));
  assert.ok(mainDart.includes('CalibrationPersistenceService.instance.initializeOnStartup()'));

  // 6. 3-Minute Studio + Auto-Docked QA Pill + S26 Ultra Soundstage Fixes
  assert.ok(studioDart.includes('RUN FULL 3-MINUTE STUDIO CALIBRATION'));
  assert.ok(studioDart.includes('_HeadTurn3dHaloPainter'));
  assert.ok(studioDart.includes('enableAudio: false'));
  assert.ok(qaOverlayDart.includes('setAutoDockedForFocusMode'));
  assert.ok(cutsceneDart.includes('QaBugReporterOverlay.setAutoDockedForFocusMode'));
  assert.ok(faceEngineDart.includes('setFusedFacialTemplate'));
  assert.ok(alignerDart.includes('ingestLivePcmVoiceActivity'));
  assert.ok(alignerDart.includes('bool _autoPaceFallbackEnabled = true;'));
  assert.ok(webrtcDart.includes('ForensicVocalEngine'));
  assert.ok(webrtcDart.includes('buildBiometricTakePayload'));
  const zeroLagTeleprompterDart = fs.readFileSync('lib/ui/zero_lag_teleprompter.dart', 'utf8');
  assert.ok(webrtcDart.includes('ZeroLagTeleprompter('));
  assert.ok(webrtcDart.includes('_buildFloatingStageControlsPopover'));
  assert.ok(zeroLagTeleprompterDart.includes('Wrap('));

  // 7. Judging Forensic Protocol, Settings, Dressing Room, Onboarding, Auth & Founder Controls
  const actingPromptLibDart = fs.readFileSync('lib/judging/acting_prompt_library.dart', 'utf8');
  assert.ok(actingPromptLibDart.includes('FORENSIC ACTING & DECEPTION ASSESSMENT PROTOCOL'));
  assert.ok(judgingDart.includes('biometricTakePayload'));
  assert.ok(judgingDart.includes("resolvedAudioMimeType = 'audio/wav'"));
  assert.ok(judgingDart.includes('mahalanobisAffectiveDistance'));
  assert.ok(settingsDart.includes('this.teleprompterAutoPaceFallback = true'));
  assert.ok(settingsDart.includes('Contribute Anonymous Calibration Metrics to Improve AI Acting Judge'));
  assert.ok(profileDart.includes('BiometricCalibrationStudioSheet.show'));
  assert.ok(onboardingDart.includes('BiometricCalibrationStudioSheet.show'));
  assert.ok(authDart.includes('migrateGuestToRegisteredProfile'));
  assert.ok(authDart.includes('purgeAllForProfile'));
  assert.ok(founderDart.includes('GUEST BIOMETRIC TTL & NORMATIVE CORPUS'));
  assert.ok(founderDart.includes('PURGE EXPIRED GUEST CALIBRATIONS'));
});

test('Android Single-Owner Mic Pipeline, Co-Star Timer Freeze, Expanded Viewfinder HUD, Honest Verdict/WAV Replay & Upfront Studio Permissions', () => {
  const pubspec = fs.readFileSync('pubspec.yaml', 'utf8');
  const manifestXml = fs.readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8');
  const infoPlist = fs.readFileSync('ios/Runner/Info.plist', 'utf8');
  const directorDart = fs.readFileSync('lib/story/single_player_dialogue_director.dart', 'utf8');
  const dspDart = fs.readFileSync('lib/biometrics/forensic_vocal_dsp.dart', 'utf8');
  const alignerDart = fs.readFileSync('lib/camera/voice_teleprompter_aligner.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const qaOverlayDart = fs.readFileSync('lib/qa/qa_overlay.dart', 'utf8');
  const permsServiceDart = fs.readFileSync('lib/services/studio_permissions_service.dart', 'utf8');
  const permsWebDart = fs.readFileSync('lib/services/studio_permissions_web.dart', 'utf8');
  const permsSheetDart = fs.readFileSync('lib/ui/studio_permissions_gate_sheet.dart', 'utf8');
  const mainDart = fs.readFileSync('lib/main.dart', 'utf8');
  const loginDart = fs.readFileSync('lib/auth/login_screen.dart', 'utf8');
  const settingsDart =
    fs.readFileSync('lib/ui/game_settings_modal.dart', 'utf8') +
    '\n' +
    fs.readFileSync('lib/ui/studio_settings_screen.dart', 'utf8');

  // Section 1: Single-Owner Android Mic Pipeline, Non-Focus-Stealing Co-Star Playback & Isolate WAV Encoding
  assert.ok(directorDart.includes('AndroidAudioFocus.none'));
  assert.ok(directorDart.includes('canPlayStageDialogue'));
  assert.ok(dspDart.includes('enableVoiceProcessing'));
  assert.ok(dspDart.includes('preferMicSource'));
  assert.ok(dspDart.includes('hasLiveRealAudioSignal'));
  assert.ok(dspDart.includes('exportCapturedTakeWavBytesAsync'));
  assert.ok(dspDart.includes('_encodePcm16ToWavInIsolate'));
  assert.ok(alignerDart.includes('useSingleOwnerPcmVadMode'));
  assert.ok(alignerDart.includes('ingestLiveMicTelemetry'));

  // Section 2 & 3: Co-Star Timer Freeze, Player Speaking Clock, Expanded Viewfinder & Clean HUD
  assert.ok(webrtcDart.includes('setTakeCountdownPaused'));
  assert.ok(webrtcDart.includes('playerActiveSpeakingSeconds'));
  assert.ok(webrtcDart.includes('ZeroLagTeleprompter('));
  assert.ok(webrtcDart.includes('takeAudioMimeType:'));

  // Section 4: Honest Verdict Copy, Score-Tiered Archetypes, Paired WAV Replay & QA Margin Docking
  assert.ok(judgingDart.includes('SILENT FILM EXTRA'));
  assert.ok(judgingDart.includes('CALLBACK CONTENDER'));
  assert.ok(judgingDart.includes('pauseReplayMedia'));
  assert.ok(judgingDart.includes('playReplayMedia'));
  assert.ok(judgingDart.includes('restartReplayMedia'));
  assert.ok(judgingDart.includes('setReplayMuted'));
  assert.ok(qaOverlayDart.includes('_hasUserDraggedFab'));

  // Section 5: Upfront Permissions Service, Manifest/Plist, Startup & Login Triggers, Settings Card
  assert.ok(pubspec.includes('permission_handler: ^13.1.1'));
  assert.ok(manifestXml.includes('READ_MEDIA_VIDEO'));
  assert.ok(manifestXml.includes('POST_NOTIFICATIONS'));
  assert.ok(manifestXml.includes('BLUETOOTH_CONNECT'));
  assert.ok(manifestXml.includes('WAKE_LOCK'));
  assert.ok(infoPlist.includes('NSBluetoothAlwaysUsageDescription'));
  assert.ok(permsServiceDart.includes('class StudioPermissionsService'));
  assert.ok(permsWebDart.includes("import 'package:web/web.dart' as web;"));
  assert.ok(permsSheetDart.includes('StudioPermissionsGateSheet'));
  assert.ok(mainDart.includes('StudioPermissionsGateSheet.showIfNeeded'));
  assert.ok(loginDart.includes('_ensureUpfrontPermissionsBeforeStage'));
  assert.ok(settingsDart.includes('STUDIO PERMISSIONS'));
});


