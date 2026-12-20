// LiveKit SFU JWT Minting Edge Function for ACT LIKE IT™
// Deployed automatically by `.github/workflows/deploy_supabase.yml`
// Required Supabase Edge Function Secrets (100% server-side):
//   LIVEKIT_URL, LIVEKIT_API_KEY, LIVEKIT_API_SECRET
// Protected by shared `auth_guard.ts` (strict CORS + verified Supabase JWT or
// server-issued HMAC-SHA256 `X-ActLikeIt-Session` + 15 req/10m rate limit).

import {
  buildStrictCorsHeaders,
  enforceEdgeAuthAndRateLimit,
  jsonEdgeResponse,
} from '../_shared/auth_guard.ts';

declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

const MAX_FIELD_LEN = 128;
const CONTROL_CHARS_RE = /[\u0000-\u001F\u007F]/;

const LIVEKIT_RATE_LIMIT = {
  bucket: 'livekit-token',
  maxRequests: 15,
  windowMs: 10 * 60 * 1000,
} as const;

function sanitizeField(raw: unknown): string {
  if (typeof raw !== 'string') return '';
  return raw.trim().slice(0, MAX_FIELD_LEN);
}

function base64UrlEncode(data: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < data.length; i += 1) {
    binary += String.fromCharCode(data[i]);
  }
  return btoa(binary)
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
}

function encodeJsonSegment(payload: Record<string, unknown>): string {
  const bytes = new TextEncoder().encode(JSON.stringify(payload));
  return base64UrlEncode(bytes);
}

async function signLiveKitJwt(
  apiKey: string,
  apiSecret: string,
  claims: Record<string, unknown>,
): Promise<string> {
  const headerSegment = encodeJsonSegment({ alg: 'HS256', typ: 'JWT' });
  const payloadSegment = encodeJsonSegment(claims);
  const signingInput = `${headerSegment}.${payloadSegment}`;

  const cryptoKey = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(apiSecret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const signature = await crypto.subtle.sign(
    'HMAC',
    cryptoKey,
    new TextEncoder().encode(signingInput),
  );

  const signatureSegment = base64UrlEncode(new Uint8Array(signature));
  return `${signingInput}.${signatureSegment}`;
}

Deno.serve(async (req: Request): Promise<Response> => {
  const corsHeaders = buildStrictCorsHeaders(req);

  if (req.method === 'OPTIONS') {
    return new Response('ok', { status: 204, headers: corsHeaders });
  }

  const livekitUrl = (Deno.env.get('LIVEKIT_URL') ?? '').trim();
  const apiKey = (Deno.env.get('LIVEKIT_API_KEY') ?? '').trim();
  const apiSecret = (Deno.env.get('LIVEKIT_API_SECRET') ?? '').trim();

  if (req.method === 'GET') {
    return jsonEdgeResponse(
      200,
      {
        ok: true,
        function: 'livekit-token',
        authEnforced: true,
        rateLimitPer10m: LIVEKIT_RATE_LIMIT.maxRequests,
        livekitConfigured: Boolean(apiKey && apiSecret),
        hasLivekitUrl: Boolean(livekitUrl),
      },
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

  const guardResult = await enforceEdgeAuthAndRateLimit(
    req,
    corsHeaders,
    LIVEKIT_RATE_LIMIT,
  );
  if ('errorResponse' in guardResult) {
    return guardResult.errorResponse;
  }

  try {
    if (!apiKey || !apiSecret) {
      return jsonEdgeResponse(
        500,
        {
          error:
            'Missing LIVEKIT_API_KEY or LIVEKIT_API_SECRET in Supabase Edge Function Secrets.',
        },
        corsHeaders,
      );
    }

    let body: {
      room_name?: string;
      roomName?: string;
      identity?: string;
      participantIdentity?: string;
      display_name?: string;
      displayName?: string;
      participantName?: string;
      role?: string;
    };

    try {
      const parsed = await req.json();
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return jsonEdgeResponse(
          400,
          { error: 'Request body must be a JSON object.' },
          corsHeaders,
        );
      }
      body = parsed as typeof body;
    } catch {
      return jsonEdgeResponse(
        400,
        { error: 'Malformed JSON request body.' },
        corsHeaders,
      );
    }

    const roomName = sanitizeField(body.room_name ?? body.roomName);
    const displayName =
      sanitizeField(
        body.display_name ?? body.participantName ?? body.displayName,
      ) || 'StageActor';
    const identity = sanitizeField(
      body.identity ?? body.participantIdentity ?? body.participantName,
    );
    const role = sanitizeField(body.role) || 'activePerformer';

    if (
      !roomName ||
      !identity ||
      CONTROL_CHARS_RE.test(roomName) ||
      CONTROL_CHARS_RE.test(identity) ||
      CONTROL_CHARS_RE.test(displayName)
    ) {
      return jsonEdgeResponse(
        400,
        {
          error:
            'Valid roomName/room_name and identity/participantName are required.',
        },
        corsHeaders,
      );
    }

    const isSpectator =
      role === 'remoteSpectator' || role.toLowerCase() === 'spectator';

    const nowSec = Math.floor(Date.now() / 1000);
    const claims: Record<string, unknown> = {
      iss: apiKey,
      sub: identity,
      name: displayName,
      nbf: nowSec - 10,
      exp: nowSec + 7200,
      metadata: JSON.stringify({
        authMode: guardResult.caller.authMode,
        callerId: guardResult.caller.callerId,
      }),
      video: {
        room: roomName,
        roomJoin: true,
        canPublish: !isSpectator,
        canSubscribe: true,
        canPublishData: true,
      },
    };

    const token = await signLiveKitJwt(apiKey, apiSecret, claims);

    return jsonEdgeResponse(
      200,
      {
        token,
        url: livekitUrl,
        room_name: roomName,
        identity,
        role: isSpectator ? 'remoteSpectator' : 'activePerformer',
      },
      corsHeaders,
    );
  } catch (err) {
    return jsonEdgeResponse(
      500,
      {
        error: err instanceof Error ? err.message : 'Failed to mint token.',
      },
      corsHeaders,
    );
  }
});
