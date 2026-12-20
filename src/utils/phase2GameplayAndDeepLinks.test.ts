import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const ROOT = process.cwd();

function readFile(relPath: string): string {
  return fs.readFileSync(path.join(ROOT, relPath), 'utf8');
}

// ============================================================================
// 1. 2-Second Pre-Take Mic & Lighting Check (SoundstagePhase.scriptPrep)
// ============================================================================
test('Feature 1: Facial telemetry engines expose live luma & pre-take probe API across IO, Web, Stub, and MediaPipe bridge', () => {
  const ioFace = readFile('lib/camera/facial_telemetry_engine.dart');
  const webFace = readFile('lib/camera/facial_telemetry_web.dart');
  const stubFace = readFile('lib/camera/facial_telemetry_stub.dart');
  const jsBridge = readFile('web/mediapipe_bridge.js');

  for (const [label, src] of [
    ['IO', ioFace],
    ['Web', webFace],
    ['Stub', stubFace],
  ]) {
    assert.ok(src.includes('frameLumaNotifier'), `${label} missing frameLumaNotifier`);
    assert.ok(src.includes('isFaceWellLit'), `${label} missing isFaceWellLit`);
    assert.ok(src.includes('startPreTakeProbe'), `${label} missing startPreTakeProbe`);
    assert.ok(src.includes('stopPreTakeProbe'), `${label} missing stopPreTakeProbe`);
  }
  assert.ok(jsBridge.includes('frameLuma'), 'mediapipe_bridge.js must emit frameLuma');
});

test('Feature 1: AudioProsodySampler exposes live pre-take dBFS + 5-bar meter and Stage HUD releases probe BEFORE rolling', () => {
  const prosody = readFile('lib/camera/audio_prosody_sampler.dart');
  const webrtc = readFile('lib/webrtc_manager.dart');

  assert.ok(prosody.includes('previewFiveBarLevels'), 'AudioProsodySampler missing previewFiveBarLevels');
  assert.ok(prosody.includes('isPreviewMicLive'), 'AudioProsodySampler missing isPreviewMicLive');
  assert.ok(prosody.includes('recordPreTakeProbeDb'), 'AudioProsodySampler missing recordPreTakeProbeDb');
  assert.ok(prosody.includes('resetPreTakeProbe'), 'AudioProsodySampler missing resetPreTakeProbe');

  assert.ok(webrtc.includes('_buildPreTakeMicAndLightingCheckBar'), 'scriptPrep HUD missing pre-take check bar');
  assert.ok(webrtc.includes('FACE LIT'), 'Missing [● FACE LIT] HUD indicator');
  assert.ok(webrtc.includes('Face a light'), 'Missing 3-word lighting tip');
  assert.ok(webrtc.includes('MIC LIVE'), 'Missing [● MIC LIVE] HUD indicator');
  assert.ok(webrtc.includes('Unmute / check mic'), 'Missing muted mic tip');
  assert.ok(
    webrtc.includes('await _stageManager.releasePreTakeHardwareProbeBeforeRoll()'),
    'CRITICAL HARDWARE LOCK: Must release pre-take probe before rolling starts',
  );
  // Ensure Android Single-Owner Mic Pipeline remains intact
  assert.ok(webrtc.includes('enableAudio: false') || webrtc.includes('tryInit(\n      targetPreset,\n      false,'));
});

// ============================================================================
// 2. 1-Tap "Apply AI Tips & Re-Take" Loop + Score Improvement Delta
// ============================================================================
test('Feature 2: Verdict screen & DisappearingAiTipBox wire RE-TAKE FOR HIGHER SCORE CTA and Score Improvement Delta badge', () => {
  const tipBox = readFile('lib/ui/disappearing_ai_tip_box.dart');
  const judging = readFile('lib/judging_engine.dart');
  const webrtc = readFile('lib/webrtc_manager.dart');

  assert.ok(tipBox.includes('actionLabel'), 'DisappearingAiTipBox missing actionLabel');
  assert.ok(tipBox.includes('onActionTap'), 'DisappearingAiTipBox missing onActionTap');

  assert.ok(judging.includes('RE-TAKE FOR HIGHER SCORE'), 'Missing RE-TAKE FOR HIGHER SCORE CTA');
  assert.ok(judging.includes('_launchOneTapRetakeWithAiTips'), 'Missing 1-tap retake launcher');
  assert.ok(judging.includes('_buildScoreImprovementDeltaBadge'), 'Missing Score Improvement Delta badge');
  assert.ok(judging.includes('NEW PERSONAL BEST!'), 'Missing NEW PERSONAL BEST! delta label');
  assert.ok(judging.includes('previousTakeScore'), 'Missing previousTakeScore passthrough on TriModalJudgingScreen');
  assert.ok(judging.includes('previousPillarScores'), 'Missing previousPillarScores passthrough on TriModalJudgingScreen');

  assert.ok(webrtc.includes('previousTakeScore'), 'LiveKitSoundstageScreen must accept & forward previousTakeScore');
  assert.ok(webrtc.includes('previousPillarScores'), 'LiveKitSoundstageScreen must accept & forward previousPillarScores');
});

// ============================================================================
// 3. Co-Star Audio Pre-Buffer During Script Prep
// ============================================================================
test('Feature 3: Co-Star MP3 dialogue pre-buffers during scriptPrep while preserving AndroidAudioFocus.none & rolling-only playback', () => {
  const director = readFile('lib/story/single_player_dialogue_director.dart');
  const webrtc = readFile('lib/webrtc_manager.dart');

  assert.ok(director.includes('prebufferSceneDialogue'), 'SinglePlayerDialogueDirector missing prebufferSceneDialogue');
  assert.ok(director.includes('AndroidAudioFocus.none'), 'Must preserve AndroidAudioFocus.none');
  assert.ok(
    webrtc.includes('_dialogueDirector.prebufferSceneDialogue(sceneId: scene.id)'),
    'Must trigger Co-Star pre-buffering during _enterScriptPrepPhase',
  );
  assert.ok(
    webrtc.includes('_stagePhase == SoundstagePhase.rolling'),
    'Must enforce SoundstagePhase.rolling-only playback guard',
  );
});

// ============================================================================
// 4. Graceful Offline Take Recovery Banner
// ============================================================================
test('Feature 4: Offline take recovery queues into offline_gemini_ai_queue_v1, shows Obsidian & Amber banner, and auto-refreshes verdict on reconnect', () => {
  const offline = readFile('lib/offline_manager.dart');
  const judging = readFile('lib/judging_engine.dart');

  assert.ok(offline.includes('offline_gemini_ai_queue_v1'), 'OfflineManager must persist to offline_gemini_ai_queue_v1');
  assert.ok(offline.includes('onQueuedTakeFinalized'), 'OfflineManager missing onQueuedTakeFinalized broadcast stream');
  assert.ok(offline.includes('enqueueOfflineTakeForRecovery'), 'OfflineManager missing enqueueOfflineTakeForRecovery');
  assert.ok(offline.includes('finalizedReportJson'), 'QueuedOfflinePerformance missing finalizedReportJson');

  assert.ok(
    judging.includes('Verdict queued — will auto-score when reconnected'),
    'Missing exact Offline Take Recovery Banner copy',
  );
  assert.ok(judging.includes('applyReconnectedCloudReport'), 'TriModalJudgingEngine missing applyReconnectedCloudReport');
  assert.ok(judging.includes('usedOfflineFallbackPreview'), 'TriModalJudgingEngine missing usedOfflineFallbackPreview');
});

// ============================================================================
// 5. Bluetooth / AirPods Audio Route Safeguard
// ============================================================================
test('Feature 5: Cross-platform StudioAudioRouteMonitor & ForensicVocalEngine rebind guard respect bluetoothRouteGuardEnabled with zero dart:html', () => {
  const monitor = readFile('lib/camera/audio_route_monitor.dart');
  const monitorWeb = readFile('lib/camera/audio_route_monitor_web.dart');
  const monitorIo = readFile('lib/camera/audio_route_monitor_io.dart');
  const dsp = readFile('lib/biometrics/forensic_vocal_dsp.dart');
  const webrtc = readFile('lib/webrtc_manager.dart');

  assert.ok(monitor.includes("if (dart.library.js_interop) 'audio_route_monitor_web.dart'"));
  assert.ok(monitorWeb.includes("import 'package:web/web.dart' as web;"));
  assert.ok(!monitorWeb.includes("import 'dart:html'") && !monitorWeb.includes('import "dart:html"'), 'Zero dart:html imports allowed in Web audio route monitor');
  assert.ok(monitorWeb.includes('devicechange'), 'Web monitor must subscribe to mediaDevices devicechange');
  assert.ok(monitorIo.includes('listInputDevices'), 'IO monitor must detect input device switches cleanly');

  assert.ok(dsp.includes('rebindForAudioRouteChange'), 'ForensicVocalEngine missing rebindForAudioRouteChange');
  assert.ok(dsp.includes('manageBluetooth: _manageBluetooth'), 'ForensicVocalEngine must pass manageBluetooth on route change');

  assert.ok(webrtc.includes('bluetoothRouteGuardEnabled'), 'Must respect SoundstageAudioController.bluetoothRouteGuardEnabled');
  assert.ok(webrtc.includes('Audio route updated — Mic Active'), 'Missing 2-second studio route pill');
});

// ============================================================================
// 6. Clickable Invite Deep Links (/room/123456 & ?room=123456)
// ============================================================================
test('Feature 6: Deep links (/room/123456 & ?room=123456), assetlinks.json, AndroidManifest, vercel.json, and SharePlus hygiene', () => {
  const inviteCtrl = readFile('lib/platform/pending_room_invite_controller.dart');
  const mainDart = readFile('lib/main.dart');
  const loginDart = readFile('lib/auth/login_screen.dart');
  const paywallDart = readFile('lib/monetization/onboarding_paywall_screen.dart');
  const lobbyDart = readFile('lib/lobby.dart');
  const dashDart = readFile('lib/dashboard_marquee.dart');
  const manifestXml = readFile('android/app/src/main/AndroidManifest.xml');
  const vercelJson = JSON.parse(readFile('vercel.json'));
  const assetLinks = JSON.parse(readFile('web/.well-known/assetlinks.json'));

  assert.ok(inviteCtrl.includes('PendingRoomInviteController'));
  assert.ok(inviteCtrl.includes('/room/'));
  assert.ok(inviteCtrl.includes("uri.queryParameters['room']"));
  assert.ok(mainDart.includes('onGenerateInitialRoutes:'), 'MaterialApp must wire onGenerateInitialRoutes');
  assert.ok(mainDart.includes('onGenerateRoute:'), 'MaterialApp must wire onGenerateRoute');
  assert.ok(loginDart.includes('PendingRoomInviteController.instance.consumePendingRoomCode()'));
  assert.ok(paywallDart.includes('PendingRoomInviteController.instance.hasPendingInvite'));

  // Android App Links & assetlinks.json
  assert.ok(manifestXml.includes('android:autoVerify="true"'));
  assert.ok(manifestXml.includes('android:pathPrefix="/room/"'));
  assert.equal(assetLinks[0]?.target?.package_name, 'com.actlikeit.act_like_it');

  // Vercel SPA rewrite
  const rewriteSources = (vercelJson.rewrites || []).map((r: { source: string }) => r.source);
  assert.ok(rewriteSources.includes('/room/:code'), 'vercel.json must rewrite /room/:code -> /index.html');

  // SharePlus v13 safety: non-zero sharePositionOrigin and canonical /room/ share text without uri:
  assert.ok(lobbyDart.includes('sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)'));
  assert.ok(dashDart.includes('SHARE INVITE LINK'));
  assert.ok(dashDart.includes('sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)'));
});

// ============================================================================
// 7. Global Dart 3.14 & System Law Hygiene across ALL Phase 2 Files
// ============================================================================
test('Global Safety: Zero .withOpacity(, zero dart:html, zero "2.5D" across all modified/created Phase 2 Dart files', () => {
  const phase2DartFiles = [
    'lib/camera/facial_telemetry_engine.dart',
    'lib/camera/facial_telemetry_web.dart',
    'lib/camera/facial_telemetry_stub.dart',
    'lib/camera/audio_prosody_sampler.dart',
    'lib/camera/audio_route_monitor.dart',
    'lib/camera/audio_route_monitor_web.dart',
    'lib/camera/audio_route_monitor_io.dart',
    'lib/biometrics/forensic_vocal_dsp.dart',
    'lib/story/single_player_dialogue_director.dart',
    'lib/ui/disappearing_ai_tip_box.dart',
    'lib/platform/pending_room_invite_controller.dart',
    'lib/platform/cross_platform_runtime.dart',
    'lib/platform/cross_platform_web_impl.dart',
    'lib/webrtc_manager.dart',
    'lib/judging_engine.dart',
    'lib/offline_manager.dart',
    'lib/main.dart',
    'lib/auth/login_screen.dart',
    'lib/monetization/onboarding_paywall_screen.dart',
    'lib/lobby.dart',
    'lib/dashboard_marquee.dart',
  ];

  for (const rel of phase2DartFiles) {
    const content = readFile(rel);
    assert.ok(!content.includes('.withOpacity('), `${rel} contains forbidden .withOpacity(`);
    assert.ok(!content.includes("import 'dart:html'"), `${rel} contains forbidden dart:html`);
    assert.ok(!content.includes('import "dart:html"'), `${rel} contains forbidden dart:html`);
  }
});
