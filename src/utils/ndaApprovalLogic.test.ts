import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  computeCryptographicSessionSealAsync,
  computeSessionSeal,
  createPendingTesterDossier,
  evaluatePasscodeUnlockAttempt,
  generateUniqueTesterPasscode,
  getTesterVisiblePasscode,
  isUniversalBetaPasscode,
  UNIVERSAL_BETA_PASSCODES,
  updateTesterApprovalStatus,
  verifyFounderAdminCredentials,
  verifySessionSeal,
  verifyStudioMasterSecret,
} from './ndaApprovalLogic';

describe('NDA Server-Backed Security & Cryptographic HMAC-SHA256 Session Seals', () => {
  it('contains zero hardcoded client-side credentials and requires explicit runtime overrides', () => {
    assert.equal(verifyFounderAdminCredentials('admin88', 'any-password'), false);
    assert.equal(verifyFounderAdminCredentials('', ''), false);
    assert.equal(
      verifyFounderAdminCredentials('founder88', 'secret-override', 'founder88', 'secret-override'),
      true,
    );
    assert.equal(
      verifyFounderAdminCredentials('founder88', 'wrong', 'founder88', 'secret-override'),
      false,
    );
    assert.equal(verifyStudioMasterSecret('any-code'), false);
    assert.equal(verifyStudioMasterSecret('runtime-secret', 'runtime-secret'), true);
  });

  it('eliminates all hardcoded universal beta bypass passcodes in client bundles', () => {
    assert.equal(UNIVERSAL_BETA_PASSCODES.length, 0);
    assert.equal(isUniversalBetaPasscode('ACTVIP2026'), false);
    assert.equal(isUniversalBetaPasscode('BETA2026'), false);

    const blockedAttempt = evaluatePasscodeUnlockAttempt({
      enteredCode: 'ACTVIP2026',
      currentDeviceFingerprint: 'DEV-AND-S26ULTRA',
      registry: {},
    });
    assert.equal(blockedAttempt.unlocked, false);
    assert.equal(blockedAttempt.status, 'unrecognized');
  });

  it('hides the generated ALI-XX-XXXX passcode while approval_status is pending', () => {
    const dossier = createPendingTesterDossier({
      fullName: 'Jordan Peele',
      email: 'jordan@monkeypaw.com',
      phone: '555-234-5678',
      signature: 'Jordan Peele',
      deviceFingerprint: 'DEV-WEB-A1B2C3D4',
      deviceModel: 'Galaxy S26 Ultra',
      osVersion: 'Android 16',
      networkConnection: 'Both Tested',
      agreedIp: true,
      agreedConfidential: true,
      interestedInPartnership: true,
      selectedTracks: ["4. Senior Creative Director & Writer's Room Lead"],
      backgroundSummary: 'Writer & Director',
    });

    assert.equal(dossier.approval_status, 'pending');
    assert.match(dossier.unique_passcode, /^ALI-JP-[A-Z0-9]{4}$/);
    assert.equal(getTesterVisiblePasscode(dossier), null);
  });

  it('blocks Step 2 unlock if a pending tester attempts to use their passcode before approval', () => {
    const dossier = createPendingTesterDossier({
      fullName: 'Jordan Peele',
      email: 'jordan@monkeypaw.com',
      phone: '555-234-5678',
      signature: 'Jordan Peele',
      deviceFingerprint: 'DEV-WEB-A1B2C3D4',
      deviceModel: 'Galaxy S26 Ultra',
      osVersion: 'Android 16',
      networkConnection: 'Both Tested',
      agreedIp: true,
      agreedConfidential: true,
      interestedInPartnership: false,
      selectedTracks: [],
      backgroundSummary: '',
    });

    const attempt = evaluatePasscodeUnlockAttempt({
      enteredCode: dossier.unique_passcode,
      currentDeviceFingerprint: 'DEV-WEB-A1B2C3D4',
      registry: { [dossier.unique_passcode]: dossier },
    });

    assert.equal(attempt.unlocked, false);
    assert.equal(attempt.status, 'pending_approval');
  });

  it('reveals passcode and unlocks on bound device once approved, and detects device-sharing breaches', () => {
    const dossier = createPendingTesterDossier({
      fullName: 'Issa Rae',
      email: 'issa@hoorae.com',
      phone: '555-876-5432',
      signature: 'Issa Rae',
      deviceFingerprint: 'DEV-WEB-99887766',
      deviceModel: 'iPhone 16 Pro Max',
      osVersion: 'iOS 18',
      networkConnection: 'Wi-Fi',
      agreedIp: true,
      agreedConfidential: true,
      interestedInPartnership: true,
      selectedTracks: ['1. Co-Founder & Studio Head'],
      backgroundSummary: 'Producer & Studio Founder',
    });

    const registry = updateTesterApprovalStatus(
      { [dossier.unique_passcode]: dossier },
      dossier.unique_passcode,
      'approved',
      'Studio Founder (Server Verified)',
    );

    const updated = registry[dossier.unique_passcode];
    assert.equal(updated.approval_status, 'approved');
    assert.equal(getTesterVisiblePasscode(updated), dossier.unique_passcode);

    const unlockResult = evaluatePasscodeUnlockAttempt({
      enteredCode: dossier.unique_passcode,
      currentDeviceFingerprint: 'DEV-WEB-99887766',
      registry,
    });
    assert.equal(unlockResult.unlocked, true);
    assert.equal(unlockResult.status, 'unlocked_tester');

    const breachAttempt = evaluatePasscodeUnlockAttempt({
      enteredCode: dossier.unique_passcode,
      currentDeviceFingerprint: 'DEV-WEB-OTHER-DEVICE',
      registry,
    });
    assert.equal(breachAttempt.unlocked, false);
    assert.equal(breachAttempt.status, 'breach_detected');
  });

  it('derives deterministic SHA-256 tester codes and cryptographic HMAC-SHA256 session seals with expiry enforcement', async () => {
    assert.equal(
      generateUniqueTesterPasscode('Corey Geter', 'getercorey97@gmail.com', '5551234567', 'DEV-1'),
      generateUniqueTesterPasscode('Corey Geter', 'getercorey97@gmail.com', '5551234567', 'DEV-1'),
    );

    const futureExp = Math.floor(Date.now() / 1000) + 3600;
    const seal = computeSessionSeal(
      'ALI-CG-7K9M',
      'DEV-AND-99001122',
      'approved',
      'nonce-abc123',
      futureExp,
    );
    assert.match(seal, /^HMAC256-[0-9A-F]{64}$/);

    assert.equal(
      verifySessionSeal(seal, 'ALI-CG-7K9M', 'DEV-AND-99001122', 'approved', 'nonce-abc123', futureExp),
      true,
    );
    assert.equal(
      verifySessionSeal(seal, 'ALI-CG-7K9M', 'DEV-AND-SECOND', 'approved', 'nonce-abc123', futureExp),
      false,
    );
    assert.equal(
      verifySessionSeal(seal, 'ALI-CG-7K9M', 'DEV-AND-99001122', 'pending', 'nonce-abc123', futureExp),
      false,
    );
    assert.equal(
      verifySessionSeal(seal, 'ALI-CG-7K9M', 'DEV-AND-99001122', 'approved', 'nonce-abc123', 1000),
      false,
    );
    assert.equal(verifySessionSeal('SEAL-1234-5678', 'ALI-CG-7K9M', 'DEV-AND-99001122', 'approved'), false);
    assert.equal(verifySessionSeal(null, 'ALI-CG-7K9M', 'DEV-AND-99001122', 'approved'), false);

    const asyncSeal = await computeCryptographicSessionSealAsync({
      sessionToken: 'opaque-server-token-hex-0123456789abcdef',
      deviceFingerprint: 'DEV-AND-99001122',
      nonce: 'nonce-async-1',
      expiresAtEpochSec: futureExp,
      role: 'approved_tester',
    });
    assert.match(asyncSeal, /^HMAC256-[0-9A-F]{64}$/);
  });
});
