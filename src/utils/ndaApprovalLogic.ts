export type NdaApprovalStatus = 'pending' | 'approved' | 'rejected';

export interface NdaTesterDossierRecord {
  full_legal_name: string;
  email: string;
  phone_number: string;
  digital_signature: string;
  unique_passcode: string;
  bound_device_fingerprint: string;
  device_model: string;
  os_version: string;
  network_connection_used: string;
  agreed_17_usc_102_copyright: boolean;
  agreed_strict_nda_no_recording_or_sharing: boolean;
  interested_in_partnership: boolean;
  selected_partnership_tracks: string[];
  partnership_background_summary: string;
  official_portal_url: string;
  signed_at: string;
  approval_status: NdaApprovalStatus;
  approved_by?: string | null;
  approved_at?: string | null;
}

export interface OpaqueServerSession {
  sessionToken: string;
  sessionSeal: string;
  nonce: string;
  expiresAtIso: string;
  role: string;
  deviceFingerprintHash: string;
}

export const FOUNDER_CONTACT_EMAIL = 'getercorey97@gmail.com';
export const OPAQUE_SESSION_STORAGE_KEY = 'act_like_it_nda_session_token_v3';

// Zero hardcoded universal passcodes in client bundle; verified strictly via Supabase RPC.
export const UNIVERSAL_BETA_PASSCODES: readonly string[] = Object.freeze([]);

// ---------------------------------------------------------------------------
// RFC 6234 Cryptographic SHA-256 & HMAC-SHA256 (Web Crypto + Sync Core)
// Replaces legacy two-number polynomial hashes completely.
// ---------------------------------------------------------------------------
const SHA256_K = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

function sha256BytesSync(data: Uint8Array): Uint8Array {
  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;

  const bitLen = data.length * 8;
  const paddedLen = (((data.length + 9 + 63) >> 6) << 6);
  const padded = new Uint8Array(paddedLen);
  padded.set(data);
  padded[data.length] = 0x80;
  const view = new DataView(padded.buffer);
  view.setUint32(paddedLen - 8, Math.floor(bitLen / 0x100000000), false);
  view.setUint32(paddedLen - 4, bitLen >>> 0, false);

  const w = new Uint32Array(64);
  for (let offset = 0; offset < paddedLen; offset += 64) {
    for (let i = 0; i < 16; i += 1) {
      w[i] = view.getUint32(offset + i * 4, false);
    }
    for (let i = 16; i < 64; i += 1) {
      const s0 =
        ((w[i - 15] >>> 7) | (w[i - 15] << 25)) ^
        ((w[i - 15] >>> 18) | (w[i - 15] << 14)) ^
        (w[i - 15] >>> 3);
      const s1 =
        ((w[i - 2] >>> 17) | (w[i - 2] << 15)) ^
        ((w[i - 2] >>> 19) | (w[i - 2] << 13)) ^
        (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }

    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    let f = h5;
    let g = h6;
    let h = h7;

    for (let i = 0; i < 64; i += 1) {
      const S1 = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) >>> 0;
      const S0 = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (S0 + maj) >>> 0;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }

    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }

  const out = new Uint8Array(32);
  const outView = new DataView(out.buffer);
  outView.setUint32(0, h0, false);
  outView.setUint32(4, h1, false);
  outView.setUint32(8, h2, false);
  outView.setUint32(12, h3, false);
  outView.setUint32(16, h4, false);
  outView.setUint32(20, h5, false);
  outView.setUint32(24, h6, false);
  outView.setUint32(28, h7, false);
  return out;
}

function bytesToHex(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i += 1) {
    out += bytes[i].toString(16).padStart(2, '0');
  }
  return out;
}

function hmacSha256HexSync(keyStr: string, messageStr: string): string {
  const enc = new TextEncoder();
  let keyBytes: Uint8Array = enc.encode(keyStr);
  if (keyBytes.length > 64) {
    keyBytes = sha256BytesSync(keyBytes);
  }
  const blockKey = new Uint8Array(64);
  blockKey.set(keyBytes);

  const oKeyPad = new Uint8Array(64);
  const iKeyPad = new Uint8Array(64);
  for (let i = 0; i < 64; i += 1) {
    oKeyPad[i] = blockKey[i] ^ 0x5c;
    iKeyPad[i] = blockKey[i] ^ 0x36;
  }

  const msgBytes = enc.encode(messageStr);
  const innerInput = new Uint8Array(64 + msgBytes.length);
  innerInput.set(iKeyPad, 0);
  innerInput.set(msgBytes, 64);
  const innerHash = sha256BytesSync(innerInput);

  const outerInput = new Uint8Array(64 + innerHash.length);
  outerInput.set(oKeyPad, 0);
  outerInput.set(innerHash, 64);
  return bytesToHex(sha256BytesSync(outerInput));
}

export function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export async function sha256HexAsync(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  if (typeof crypto !== 'undefined' && crypto.subtle) {
    const digest = await crypto.subtle.digest('SHA-256', bytes);
    return bytesToHex(new Uint8Array(digest));
  }
  return bytesToHex(sha256BytesSync(bytes));
}

export async function hmacSha256HexAsync(
  secret: string,
  message: string,
): Promise<string> {
  if (typeof crypto !== 'undefined' && crypto.subtle) {
    const key = await crypto.subtle.importKey(
      'raw',
      new TextEncoder().encode(secret),
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['sign'],
    );
    const sig = await crypto.subtle.sign(
      'HMAC',
      key,
      new TextEncoder().encode(message),
    );
    return bytesToHex(new Uint8Array(sig));
  }
  return hmacSha256HexSync(secret, message);
}

/**
 * Verifies environment-injected Founder credentials strictly when explicit
 * runtime overrides are supplied (never via hardcoded client credential hashes).
 * Production verification uses `verifyFounderLoginOnServer(...)` via Supabase RPC.
 */
export function verifyFounderAdminCredentials(
  rawUsername: string,
  rawPassword: string,
  envUserOverride?: string,
  envPasswordOverride?: string,
): boolean {
  const userNorm = rawUsername.trim().toLowerCase();
  const passNorm = rawPassword.trim();
  const envUser = (envUserOverride ?? '').trim().toLowerCase();
  const envPass = (envPasswordOverride ?? '').trim();
  if (!userNorm || !passNorm || !envUser || !envPass) {
    return false;
  }
  return constantTimeEqual(userNorm, envUser) && constantTimeEqual(passNorm, envPass);
}

/**
 * Verifies an explicitly injected runtime studio override secret only.
 * Never ships a hardcoded master secret in client bundles.
 */
export function verifyStudioMasterSecret(
  rawInput: string,
  envSecretOverride?: string,
): boolean {
  const trimmed = rawInput.trim();
  const envSecret = (envSecretOverride ?? '').trim();
  if (!trimmed || !envSecret) return false;
  return constantTimeEqual(trimmed.toLowerCase(), envSecret.toLowerCase());
}

/**
 * Universal client-side bypass passcodes are intentionally disabled.
 * Invite codes are verified exclusively on the server via `verify_nda_passcode`.
 */
export function isUniversalBetaPasscode(_rawInput: string): boolean {
  return false;
}

export function generateUniqueTesterPasscode(
  fullName: string,
  email: string,
  phone: string,
  deviceFingerprint: string,
): string {
  const parts = fullName
    .trim()
    .toUpperCase()
    .split(/\s+/)
    .filter((p) => p.length > 0);
  let initials = 'TX';
  if (parts.length >= 2) {
    const first = parts[0].replace(/[^A-Z]/g, '');
    const last = parts[parts.length - 1].replace(/[^A-Z]/g, '');
    const c1 = first.length > 0 ? first[0] : 'T';
    const c2 = last.length > 0 ? last[0] : 'X';
    initials = `${c1}${c2}`;
  } else if (parts.length === 1) {
    const clean = parts[0].replace(/[^A-Z]/g, '');
    initials = clean.length >= 2 ? clean.slice(0, 2) : clean.padEnd(2, 'X');
  }

  const seedPayload = `${fullName.trim().toLowerCase()}|${email.trim().toLowerCase()}|${phone.replace(/[^0-9]/g, '')}|${deviceFingerprint}`;
  const hashBytes = sha256BytesSync(new TextEncoder().encode(seedPayload));
  const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  let code = '';
  for (let i = 0; i < 4; i += 1) {
    code += alphabet[hashBytes[i] % alphabet.length];
  }
  return `ALI-${initials}-${code}`;
}

export function createPendingTesterDossier(params: {
  fullName: string;
  email: string;
  phone: string;
  signature: string;
  deviceFingerprint: string;
  deviceModel: string;
  osVersion: string;
  networkConnection: string;
  agreedIp: boolean;
  agreedConfidential: boolean;
  interestedInPartnership: boolean;
  selectedTracks: string[];
  backgroundSummary: string;
  nowIso?: string;
}): NdaTesterDossierRecord {
  const uniqueCode = generateUniqueTesterPasscode(
    params.fullName,
    params.email,
    params.phone,
    params.deviceFingerprint,
  );
  const signedIso = params.nowIso ?? new Date().toISOString();
  return {
    full_legal_name: params.fullName.trim(),
    email: params.email.trim(),
    phone_number: params.phone.trim(),
    digital_signature: params.signature.trim(),
    unique_passcode: uniqueCode,
    bound_device_fingerprint: params.deviceFingerprint,
    device_model: params.deviceModel.trim(),
    os_version: params.osVersion.trim(),
    network_connection_used: params.networkConnection,
    agreed_17_usc_102_copyright: params.agreedIp,
    agreed_strict_nda_no_recording_or_sharing: params.agreedConfidential,
    interested_in_partnership: params.interestedInPartnership,
    selected_partnership_tracks: [...params.selectedTracks],
    partnership_background_summary: params.backgroundSummary.trim(),
    official_portal_url: 'https://act-like-it.vercel.app',
    signed_at: signedIso,
    approval_status: 'pending',
    approved_by: null,
    approved_at: null,
  };
}

export function getTesterVisiblePasscode(
  record: NdaTesterDossierRecord | null | undefined,
): string | null {
  if (!record || record.approval_status !== 'approved') {
    return null;
  }
  return record.unique_passcode;
}

export function updateTesterApprovalStatus(
  registry: Record<string, NdaTesterDossierRecord>,
  passcode: string,
  newStatus: NdaApprovalStatus,
  approvedBy = 'Studio Founder (Server Verified)',
  nowIso?: string,
): Record<string, NdaTesterDossierRecord> {
  const key = passcode.trim().toUpperCase();
  const existing = registry[key];
  if (!existing) return registry;
  return {
    ...registry,
    [key]: {
      ...existing,
      approval_status: newStatus,
      approved_by:
        newStatus === 'approved' ? approvedBy : (existing.approved_by ?? null),
      approved_at:
        newStatus === 'approved'
          ? (nowIso ?? new Date().toISOString())
          : (existing.approved_at ?? null),
    },
  };
}

export type PasscodeVerificationOutcome =
  | {
      status: 'unlocked_master';
      unlocked: true;
    }
  | {
      status: 'unlocked_tester';
      unlocked: true;
      record: NdaTesterDossierRecord;
    }
  | {
      status: 'empty_input' | 'unrecognized' | 'pending_approval' | 'rejected';
      unlocked: false;
      errorMessage: string;
      record?: NdaTesterDossierRecord;
    }
  | {
      status: 'breach_detected';
      unlocked: false;
      breachAlertMessage: string;
      record: NdaTesterDossierRecord;
    };

export function evaluatePasscodeUnlockAttempt(params: {
  enteredCode: string;
  currentDeviceFingerprint: string;
  registry: Record<string, NdaTesterDossierRecord>;
  envSecretOverride?: string;
  allowCrossBrowserRebindForSameTester?: boolean;
}): PasscodeVerificationOutcome {
  const entered = params.enteredCode.trim();
  if (!entered) {
    return {
      status: 'empty_input',
      unlocked: false,
      errorMessage:
        'Please enter your Personal Tester Passcode (ALI-XX-XXXX) issued after server verification.',
    };
  }

  if (verifyStudioMasterSecret(entered, params.envSecretOverride)) {
    return {
      status: 'unlocked_master',
      unlocked: true,
    };
  }

  const normalizedCode = entered.toUpperCase();
  const matched = params.registry[normalizedCode];
  if (!matched) {
    return {
      status: 'unrecognized',
      unlocked: false,
      errorMessage: `UNRECOGNIZED PASSCODE ("${normalizedCode}"). Please verify your approved tester passcode via the studio server.`,
    };
  }

  const approvalStatus: NdaApprovalStatus =
    matched.approval_status ?? 'pending';

  if (approvalStatus === 'pending') {
    return {
      status: 'pending_approval',
      unlocked: false,
      record: matched,
      errorMessage: `⏳ PENDING FOUNDER APPROVAL: The NDA dossier for ${matched.full_legal_name} is awaiting review by Studio Administration (${FOUNDER_CONTACT_EMAIL}).`,
    };
  }

  if (approvalStatus === 'rejected') {
    return {
      status: 'rejected',
      unlocked: false,
      record: matched,
      errorMessage: `🚫 ACCESS DECLINED: The Closed Alpha request for ${matched.full_legal_name} was not approved by Studio Administration (${FOUNDER_CONTACT_EMAIL}).`,
    };
  }

  if (
    matched.bound_device_fingerprint &&
    matched.bound_device_fingerprint !== params.currentDeviceFingerprint
  ) {
    if (params.allowCrossBrowserRebindForSameTester) {
      return {
        status: 'unlocked_tester',
        unlocked: true,
        record: {
          ...matched,
          bound_device_fingerprint: params.currentDeviceFingerprint,
        },
      };
    }
    return {
      status: 'breach_detected',
      unlocked: false,
      record: matched,
      breachAlertMessage: `🚨 NDA BREACH & PASSCODE SHARING DETECTED: Passcode "${normalizedCode}" is legally registered exclusively to ${matched.full_legal_name} and bound to Device ID ${matched.bound_device_fingerprint}.`,
    };
  }

  return {
    status: 'unlocked_tester',
    unlocked: true,
    record: matched,
  };
}

// ---------------------------------------------------------------------------
// Cryptographic Session Seals (HMAC-SHA256 binding nonce + expiry + device FP)
// ---------------------------------------------------------------------------
export function computeSessionSeal(
  passcode: string,
  deviceFingerprint: string,
  status: string,
  nonce = 'v2-local-binding',
  expiresAtEpochSec = 0,
): string {
  const fpHash = bytesToHex(
    sha256BytesSync(new TextEncoder().encode(deviceFingerprint.trim())),
  );
  const codeHash = bytesToHex(
    sha256BytesSync(new TextEncoder().encode(passcode.trim().toUpperCase())),
  );
  const payload = `ALI_HMAC_V2|${codeHash}|${fpHash}|${status.trim().toLowerCase()}|${nonce.trim()}|${expiresAtEpochSec}`;
  const mac = hmacSha256HexSync(`ali-device-integrity:${fpHash}`, payload);
  return `HMAC256-${mac.toUpperCase()}`;
}

export function verifySessionSeal(
  seal: string | undefined | null,
  passcode: string,
  deviceFingerprint: string,
  status: string,
  nonce = 'v2-local-binding',
  expiresAtEpochSec = 0,
): boolean {
  if (!seal || typeof seal !== 'string' || !seal.startsWith('HMAC256-')) {
    return false;
  }
  if (
    expiresAtEpochSec > 0 &&
    Math.floor(Date.now() / 1000) > expiresAtEpochSec
  ) {
    return false;
  }
  const expected = computeSessionSeal(
    passcode,
    deviceFingerprint,
    status,
    nonce,
    expiresAtEpochSec,
  );
  return constantTimeEqual(seal, expected);
}

export async function computeCryptographicSessionSealAsync(params: {
  sessionToken: string;
  deviceFingerprint: string;
  nonce: string;
  expiresAtEpochSec: number;
  role: string;
}): Promise<string> {
  const fpHash = await sha256HexAsync(params.deviceFingerprint.trim());
  const tokenHash = await sha256HexAsync(params.sessionToken.trim());
  const payload = `ALI_HMAC_V2|${tokenHash}|${fpHash}|${params.nonce.trim()}|${params.expiresAtEpochSec}|${params.role.trim().toLowerCase()}`;
  const mac = await hmacSha256HexAsync(
    `ali-client-integrity:${fpHash}`,
    payload,
  );
  return `HMAC256-${mac.toUpperCase()}`;
}

// ---------------------------------------------------------------------------
// Server-Backed Supabase RPC Verification Clients (Zero Local Boolean Bypass)
// ---------------------------------------------------------------------------
export interface ServerNdaVerificationResult {
  ok: boolean;
  status: string;
  error?: string;
  session?: OpaqueServerSession;
}

export async function verifyNdaPasscodeOnServer(params: {
  supabaseUrl: string;
  supabaseAnonKey: string;
  passcode: string;
  deviceFingerprint: string;
  deviceModel?: string;
  osVersion?: string;
}): Promise<ServerNdaVerificationResult> {
  const baseUrl = params.supabaseUrl.trim().replace(/\/+$/, '');
  const anonKey = params.supabaseAnonKey.trim();
  if (!baseUrl || !anonKey) {
    return {
      ok: false,
      status: 'server_unconfigured',
      error: 'Supabase backend is required for server-side passcode verification.',
    };
  }

  const resp = await fetch(`${baseUrl}/rest/v1/rpc/verify_nda_passcode`, {
    method: 'POST',
    headers: {
      apikey: anonKey,
      Authorization: `Bearer ${anonKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      p_passcode: params.passcode.trim(),
      p_device_fingerprint: params.deviceFingerprint.trim(),
      p_device_model: params.deviceModel ?? '',
      p_os_version: params.osVersion ?? '',
    }),
  });

  if (!resp.ok) {
    return {
      ok: false,
      status: 'rpc_error',
      error: `Server verification failed (HTTP ${resp.status}).`,
    };
  }

  const data = (await resp.json()) as {
    ok?: boolean;
    status?: string;
    error?: string;
    role?: string;
    session_token?: string;
    session_seal?: string;
    nonce?: string;
    expires_at?: string;
  };

  if (!data?.ok || !data.session_token || !data.session_seal) {
    return {
      ok: false,
      status: data?.status ?? 'unrecognized',
      error: data?.error ?? 'Passcode rejected by server.',
    };
  }

  const fpHash = await sha256HexAsync(params.deviceFingerprint.trim());
  return {
    ok: true,
    status: data.status ?? 'unlocked_tester',
    session: {
      sessionToken: data.session_token,
      sessionSeal: data.session_seal,
      nonce: data.nonce ?? '',
      expiresAtIso: data.expires_at ?? new Date(Date.now() + 86400000).toISOString(),
      role: data.role ?? 'tester',
      deviceFingerprintHash: fpHash,
    },
  };
}

export async function verifyFounderLoginOnServer(params: {
  supabaseUrl: string;
  supabaseAnonKey: string;
  username: string;
  password: string;
}): Promise<{
  ok: boolean;
  username?: string;
  sessionToken?: string;
  expiresAtIso?: string;
  error?: string;
}> {
  const baseUrl = params.supabaseUrl.trim().replace(/\/+$/, '');
  const anonKey = params.supabaseAnonKey.trim();
  if (!baseUrl || !anonKey) {
    return { ok: false, error: 'Supabase backend is not configured.' };
  }

  const resp = await fetch(`${baseUrl}/rest/v1/rpc/verify_founder_login`, {
    method: 'POST',
    headers: {
      apikey: anonKey,
      Authorization: `Bearer ${anonKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      p_username: params.username.trim(),
      p_password: params.password.trim(),
    }),
  });

  if (!resp.ok) {
    return { ok: false, error: `Server authentication error (HTTP ${resp.status}).` };
  }

  const data = (await resp.json()) as {
    ok?: boolean;
    username?: string;
    session_token?: string;
    expires_at?: string;
    error?: string;
  };
  if (!data?.ok || !data.session_token) {
    return { ok: false, error: data?.error ?? 'INVALID_CREDENTIALS' };
  }
  return {
    ok: true,
    username: data.username,
    sessionToken: data.session_token,
    expiresAtIso: data.expires_at,
  };
}

export async function registerApprovedDeviceOnServer(params: {
  supabaseUrl: string;
  supabaseAnonKey: string;
  sessionToken: string;
  deviceFingerprint: string;
  deviceModel?: string;
  osVersion?: string;
}): Promise<{ ok: boolean; sessionSeal?: string; nonce?: string; expiresAtIso?: string }> {
  const baseUrl = params.supabaseUrl.trim().replace(/\/+$/, '');
  const anonKey = params.supabaseAnonKey.trim();
  if (!baseUrl || !anonKey) return { ok: false };

  const resp = await fetch(`${baseUrl}/rest/v1/rpc/register_approved_device`, {
    method: 'POST',
    headers: {
      apikey: anonKey,
      Authorization: `Bearer ${anonKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      p_session_token: params.sessionToken.trim(),
      p_device_fingerprint: params.deviceFingerprint.trim(),
      p_device_model: params.deviceModel ?? '',
      p_os_version: params.osVersion ?? '',
    }),
  });
  if (!resp.ok) return { ok: false };
  const data = (await resp.json()) as {
    ok?: boolean;
    session_seal?: string;
    nonce?: string;
    expires_at?: string;
  };
  return {
    ok: data?.ok === true,
    sessionSeal: data?.session_seal,
    nonce: data?.nonce,
    expiresAtIso: data?.expires_at,
  };
}

export async function verifyNdaSessionTokenOnServer(params: {
  supabaseUrl: string;
  supabaseAnonKey: string;
  sessionToken: string;
  deviceFingerprint: string;
}): Promise<{ valid: boolean; role?: string; expiresAtIso?: string }> {
  const baseUrl = params.supabaseUrl.trim().replace(/\/+$/, '');
  const anonKey = params.supabaseAnonKey.trim();
  if (!baseUrl || !anonKey || !params.sessionToken.trim()) {
    return { valid: false };
  }

  try {
    const resp = await fetch(`${baseUrl}/rest/v1/rpc/verify_nda_session_token`, {
      method: 'POST',
      headers: {
        apikey: anonKey,
        Authorization: `Bearer ${anonKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        p_session_token: params.sessionToken.trim(),
        p_device_fingerprint: params.deviceFingerprint.trim(),
      }),
    });
    if (!resp.ok) return { valid: false };
    const data = (await resp.json()) as {
      valid?: boolean;
      role?: string;
      expires_at?: string;
    };
    return {
      valid: data?.valid === true,
      role: data?.role,
      expiresAtIso: data?.expires_at,
    };
  } catch {
    return { valid: false };
  }
}
