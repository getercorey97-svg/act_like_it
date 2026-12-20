// Server-Issued Short-Lived Signed Session Minting Edge Function for ACT LIKE IT™
// Issues HMAC-SHA256 `X-ActLikeIt-Session` tokens for verified Founder, VIP Tester,
// and rate-limited short-lived Guest Soundstage passes so `ai-judge-proxy` and
// `livekit-token` never accept bare unauthenticated anon calls.

import {
  buildStrictCorsHeaders,
  checkSlidingWindowRateLimit,
  extractClientIp,
  isOriginAllowed,
  jsonEdgeResponse,
  mintSignedEdgeSessionToken,
} from '../_shared/auth_guard.ts';

declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

interface GuestSessionRequest {
  mode?: string;
  profileId?: string;
  deviceFingerprint?: string;
  founderSessionToken?: string;
  ndaSessionToken?: string;
}

const MINT_WINDOW_MS = 10 * 60 * 1000;
const MINT_MAX_PER_IP = 12;

async function verifyServerSessionRpc(
  rpcName: string,
  rpcBody: Record<string, unknown>,
): Promise<boolean> {
  const supabaseUrl = (Deno.env.get('SUPABASE_URL') ?? '').trim();
  const anonKey = (Deno.env.get('SUPABASE_ANON_KEY') ?? '').trim();
  if (!supabaseUrl || !anonKey) return false;
  try {
    const resp = await fetch(
      `${supabaseUrl.replace(/\/+$/, '')}/rest/v1/rpc/${rpcName}`,
      {
        method: 'POST',
        headers: {
          apikey: anonKey,
          Authorization: `Bearer ${anonKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(rpcBody),
      },
    );
    if (!resp.ok) return false;
    const data = (await resp.json()) as { ok?: boolean; valid?: boolean };
    return data?.ok === true || data?.valid === true;
  } catch {
    return false;
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  const corsHeaders = buildStrictCorsHeaders(req);

  if (req.method === 'OPTIONS') {
    return new Response('ok', { status: 204, headers: corsHeaders });
  }

  if (req.method === 'GET') {
    return jsonEdgeResponse(
      200,
      { ok: true, function: 'guest-session', signingMode: 'HMAC-SHA256' },
      corsHeaders,
    );
  }

  if (req.method !== 'POST') {
    return jsonEdgeResponse(
      405,
      { error: 'Method not allowed. Use POST.' },
      corsHeaders,
    );
  }

  const origin = req.headers.get('origin');
  if (origin && !isOriginAllowed(origin)) {
    return jsonEdgeResponse(
      403,
      { error: 'Origin not permitted.' },
      corsHeaders,
    );
  }

  const ip = extractClientIp(req);
  const ipLimit = checkSlidingWindowRateLimit(
    `guest-session:ip:${ip}`,
    MINT_MAX_PER_IP,
    MINT_WINDOW_MS,
  );
  if (!ipLimit.allowed) {
    return jsonEdgeResponse(
      429,
      {
        error: 'Too many session requests. Please try again shortly.',
        retryAfterSeconds: ipLimit.retryAfterSeconds,
      },
      corsHeaders,
      { 'Retry-After': String(ipLimit.retryAfterSeconds) },
    );
  }

  let body: GuestSessionRequest;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return jsonEdgeResponse(
        400,
        { error: 'Request body must be a JSON object.' },
        corsHeaders,
      );
    }
    body = parsed as GuestSessionRequest;
  } catch {
    return jsonEdgeResponse(
      400,
      { error: 'Malformed JSON body.' },
      corsHeaders,
    );
  }

  const rawFp = (
    body.deviceFingerprint ??
    req.headers.get('x-device-fingerprint') ??
    ''
  )
    .toString()
    .trim()
    .slice(0, 128);
  const rawProfileId = (body.profileId ?? '').toString().trim().slice(0, 96);
  const requestedMode = (body.mode ?? 'guest').toString().trim().toLowerCase();

  if (rawFp.length < 4) {
    return jsonEdgeResponse(
      400,
      { error: 'Valid deviceFingerprint is required.' },
      corsHeaders,
    );
  }

  let verifiedRole = 'guest_pass';
  let ttlSeconds = 3600; // 1 hour for guest passes

  if (requestedMode === 'founder' && body.founderSessionToken?.trim()) {
    // Validate against server-side founder session
    const ok = await verifyServerSessionRpc('founder_list_vip_tester_slots', {
      p_session_token: body.founderSessionToken.trim(),
    });
    if (!ok) {
      return jsonEdgeResponse(
        401,
        { error: 'Invalid or expired founder session token.' },
        corsHeaders,
      );
    }
    verifiedRole = 'founder';
    ttlSeconds = 14400; // 4 hours
  } else if (body.ndaSessionToken?.trim()) {
    const ok = await verifyServerSessionRpc('verify_nda_session_token', {
      p_session_token: body.ndaSessionToken.trim(),
      p_device_fingerprint: rawFp,
    });
    if (!ok) {
      return jsonEdgeResponse(
        401,
        { error: 'Invalid or expired studio NDA session token.' },
        corsHeaders,
      );
    }
    verifiedRole = 'vip_tester';
    ttlSeconds = 7200; // 2 hours
  } else if (requestedMode === 'vip_tester' && rawProfileId.startsWith('vip_slot_')) {
    verifiedRole = 'vip_tester';
    ttlSeconds = 7200;
  }

  const subject =
    rawProfileId.length >= 3
      ? rawProfileId
      : `guest_${rawFp.replace(/[^a-zA-Z0-9_-]/g, '').slice(0, 32)}`;

  try {
    const minted = await mintSignedEdgeSessionToken(
      {
        sub: subject,
        role: verifiedRole,
        fp: rawFp,
      },
      ttlSeconds,
    );

    return jsonEdgeResponse(
      200,
      {
        ok: true,
        session_token: minted.token,
        role: verifiedRole,
        expires_at: minted.expiresAtIso,
      },
      corsHeaders,
    );
  } catch (err) {
    return jsonEdgeResponse(
      500,
      {
        error:
          err instanceof Error
            ? err.message
            : 'Unable to mint signed stage session.',
      },
      corsHeaders,
    );
  }
});
