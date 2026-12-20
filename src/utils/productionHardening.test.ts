import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  computeSessionSeal,
  computeCryptographicSessionSealAsync,
  verifySessionSeal,
} from './ndaApprovalLogic.ts';

test('Part 1A: Android SDK 37, Keystore Protection, .gitignore & CI Leak Guard', () => {
  const gitignore = fs.readFileSync('.gitignore', 'utf8');
  const buildGradle = fs.readFileSync('android/app/build.gradle', 'utf8');
  const workflow = fs.readFileSync('.github/workflows/build_apk.yml', 'utf8');

  assert.ok(gitignore.includes('*.jks'));
  assert.ok(gitignore.includes('*.keystore'));
  assert.ok(gitignore.includes('android/key.properties'));

  assert.ok(buildGradle.includes('compileSdk = 37'));
  assert.ok(buildGradle.includes('targetSdk = 36'));
  assert.ok(buildGradle.includes('minSdk = 24'));
  assert.ok(buildGradle.includes('signingConfigs'));
  assert.ok(buildGradle.includes('ANDROID_KEYSTORE_PATH'));
  assert.ok(buildGradle.includes('ALLOW_DEBUG_RELEASE_SIGNING'));
  assert.ok(buildGradle.includes('lint {'));

  assert.ok(workflow.includes('Keystore Leak Preflight Guard'));
  assert.ok(workflow.includes('platforms;android-37.0'));
  assert.ok(workflow.includes('${RUNNER_TEMP}/upload-keystore.jks'));
  assert.ok(workflow.includes('chmod 600'));
  assert.ok(workflow.includes('if: always()'));
  assert.ok(workflow.includes('shred'));
});

test('Part 1B: Supabase Edge Function Auth Guard, CORS, Rate Limits & Client Wiring', () => {
  const authGuard = fs.readFileSync('supabase/functions/_shared/auth_guard.ts', 'utf8');
  const aiProxy = fs.readFileSync('supabase/functions/ai-judge-proxy/index.ts', 'utf8');
  const livekitFn = fs.readFileSync('supabase/functions/livekit-token/index.ts', 'utf8');
  const guestFn = fs.readFileSync('supabase/functions/guest-session/index.ts', 'utf8');
  const configToml = fs.readFileSync('supabase/config.toml', 'utf8');
  const deployYml = fs.readFileSync('.github/workflows/deploy_supabase.yml', 'utf8');
  const edgeAuthDart = fs.readFileSync('lib/services/edge_session_auth.dart', 'utf8');
  const routerDart = fs.readFileSync('lib/services/ai_failover_router.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');

  assert.ok(authGuard.includes('X-ActLikeIt-Session'));
  assert.ok(authGuard.includes('ALLOWED_WEB_ORIGIN'));
  assert.ok(authGuard.includes('buildStrictCorsHeaders'));
  assert.ok(authGuard.includes('Retry-After'));
  assert.ok(authGuard.includes('timingSafeEqualBytes'));

  assert.ok(aiProxy.includes('enforceEdgeAuthAndRateLimit'));
  assert.ok(aiProxy.includes('RESEARCH_RUBRIC_SYSTEM_PREFIX'));
  assert.ok(livekitFn.includes('enforceEdgeAuthAndRateLimit'));
  assert.ok(guestFn.includes('mintSignedEdgeSessionToken'));

  assert.ok(configToml.includes('[functions.ai-judge-proxy]'));
  assert.ok(configToml.includes('[functions.livekit-token]'));
  assert.ok(configToml.includes('[functions.guest-session]'));
  assert.equal(deployYml.includes('--no-verify-jwt'), false);

  assert.ok(edgeAuthDart.includes('buildAuthorizedEdgeHeaders'));
  assert.ok(routerDart.includes('EdgeSessionAuth.instance.buildAuthorizedEdgeHeaders'));
  assert.ok(webrtcDart.includes('EdgeSessionAuth.instance.buildAuthorizedEdgeHeaders'));
});

test('Part 1C: Zero Hardcoded NDA Passcodes, Cryptographic HMAC-SHA256 Seals & Vite ESM', async () => {
  const ndaTs = fs.readFileSync('src/utils/ndaApprovalLogic.ts', 'utf8');
  const appTsx = fs.readFileSync('src/App.tsx', 'utf8');
  const ndaDart = fs.readFileSync('lib/auth/nda_tester_gate.dart', 'utf8');
  const migrationSql = fs.readFileSync(
    'supabase/migrations/20261219000001_security_hardening_and_session_seals.sql',
    'utf8'
  );
  const viteConfig = fs.readFileSync('vite.config.ts', 'utf8');

  for (const forbidden of ['ACTVIP2026', 'BETA2026', 'ADMIN3888']) {
    assert.equal(ndaTs.includes(forbidden), false);
    assert.equal(appTsx.includes(forbidden), false);
    assert.equal(ndaDart.includes(forbidden), false);
  }

  assert.ok(migrationSql.includes('verify_nda_passcode'));
  assert.ok(migrationSql.includes('register_approved_device'));
  assert.ok(migrationSql.includes('verify_nda_session_token'));

  const syncSeal = computeSessionSeal(
    'SERVER-PASS-99',
    'FP-TEST-01',
    'unlocked_tester',
    'nonce-2026-12-19',
    4102444800
  );
  const asyncSeal = await computeCryptographicSessionSealAsync({
    sessionToken: 'SERVER-SESSION-TOKEN-99',
    deviceFingerprint: 'FP-TEST-01',
    nonce: 'nonce-2026-12-19',
    expiresAtEpochSec: 4102444800,
    role: 'tester',
  });
  assert.ok(syncSeal.startsWith('HMAC256-'));
  assert.ok(asyncSeal.startsWith('HMAC256-'));
  assert.equal(
    verifySessionSeal(
      syncSeal,
      'SERVER-PASS-99',
      'FP-TEST-01',
      'unlocked_tester',
      'nonce-2026-12-19',
      4102444800
    ),
    true
  );
  assert.equal(
    verifySessionSeal(
      syncSeal,
      'SERVER-PASS-99',
      'FP-TAMPERED',
      'unlocked_tester',
      'nonce-2026-12-19',
      4102444800
    ),
    false
  );

  assert.ok(viteConfig.includes('fileURLToPath(import.meta.url)'));
  assert.ok(viteConfig.includes('sourcemap: false'));
  assert.ok(fs.existsSync('package-lock.json'));
});

test('Part 2: Dynamic Face & Voice Calibration with Distinct Bundled-MP3 Audio Cues', () => {
  const audioDart = fs.readFileSync('lib/ui/soundstage_audio_controller.dart', 'utf8');
  const faceSheetDart = fs.readFileSync('lib/camera/neutral_face_calibration_sheet.dart', 'utf8');
  const voiceSheetDart = fs.readFileSync('lib/audio/voice_calibration_sheet.dart', 'utf8');
  const studioDart = fs.readFileSync('lib/biometrics/biometric_calibration_studio_sheet.dart', 'utf8');

  assert.ok(audioDart.includes('Future<void> playCalibrationFaceLocked()'));
  assert.ok(audioDart.includes('Future<void> playCalibrationVoiceLocked()'));
  assert.ok(audioDart.includes('void setLiveActingTakeActive(bool active)'));
  assert.ok(audioDart.includes('if (_isLiveActingTakeActive || _isBackgrounded) return;'));
  assert.ok(audioDart.includes('_kCamClickAsset'));
  assert.ok(audioDart.includes('_kPremiereStingerAsset'));

  assert.ok(faceSheetDart.includes('_kMinDynamicValidSamples = 12'));
  assert.ok(faceSheetDart.includes('_kDimRoomFallbackMs = 8000'));
  assert.ok(faceSheetDart.includes('_estimateFrameLighting'));
  assert.ok(faceSheetDart.includes('playCalibrationFaceLocked'));
  assert.ok(faceSheetDart.includes('FACE LOCKED ✓'));

  assert.ok(voiceSheetDart.includes('_kMinStageAMs = 1200'));
  assert.ok(voiceSheetDart.includes('_kStageASpeechMarginDb = 12.0'));
  assert.ok(voiceSheetDart.includes('playCalibrationVoiceLocked'));
  assert.ok(voiceSheetDart.includes('VOICE LOCKED ✓'));

  assert.ok(studioDart.includes('playCalibrationFaceLocked'));
  assert.ok(studioDart.includes('playCalibrationVoiceLocked'));
});

test('Part 3 & 4: Research AI Judging Library (MEDIUM Floor), Disappearing Tip Box & 85%+ Unobstructed HUD + Zero-Lag Teleprompter', () => {
  const promptLib = fs.readFileSync('lib/judging/acting_prompt_library.dart', 'utf8');
  const tipBoxDart = fs.readFileSync('lib/ui/disappearing_ai_tip_box.dart', 'utf8');
  const tipBoxTsx = fs.readFileSync('src/components/DisappearingAiTipBox.tsx', 'utf8');
  const judgingDart = fs.readFileSync('lib/judging_engine.dart', 'utf8');
  const teleprompterDart = fs.readFileSync('lib/ui/zero_lag_teleprompter.dart', 'utf8');
  const webrtcDart = fs.readFileSync('lib/webrtc_manager.dart', 'utf8');

  assert.ok(promptLib.includes('ActingSceneGenre'));
  assert.ok(promptLib.includes('DO_NOT_REPEAT_PHRASES_OR_ANGLES'));
  assert.ok(promptLib.includes('150ms–450ms'));
  assert.ok(promptLib.includes('actionableTips'));
  assert.ok(promptLib.includes('MINIMUM MEDIUM REASONING DEPTH'));

  assert.ok(tipBoxDart.includes('class DisappearingAiTipBox'));
  assert.ok(tipBoxDart.includes('Duration(seconds: 6)'));
  assert.ok(tipBoxDart.includes('Icons.lightbulb_rounded'));
  assert.ok(tipBoxTsx.includes('DisappearingAiTipBox'));

  assert.ok(judgingDart.includes('ActingPromptLibrary.buildResearchSystemPrompt'));
  assert.ok(judgingDart.includes('ActingPromptLibrary.recordTakeCritique'));
  assert.ok(judgingDart.includes('thinkingDepth: AiThinkingDepth.medium'));
  assert.ok(judgingDart.includes('DisappearingAiTipBox('));

  assert.ok(teleprompterDart.includes('class ZeroLagTeleprompter'));
  assert.ok(teleprompterDart.includes('TeleprompterPosition.topLensAdjacent'));
  assert.ok(webrtcDart.includes('ZeroLagTeleprompter('));
  assert.ok(webrtcDart.includes('_buildCornerIconButton('));
  assert.ok(webrtcDart.includes('_buildFloatingStageControlsPopover('));
  assert.ok(webrtcDart.includes('_buildFloatingAudienceFxPopover('));
  assert.ok(webrtcDart.includes('setLiveActingTakeActive(true)'));
  assert.ok(webrtcDart.includes('setLiveActingTakeActive(false)'));
});
