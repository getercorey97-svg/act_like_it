// Shared Authentication, Strict CORS & Sliding-Window Rate Limiter
// for ACT LIKE IT™ Supabase Edge Functions (`ai-judge-proxy`, `livekit-token`, `guest-session`)

declare const Deno: {
  env: { get(key: string): string | undefined };
};

export const ALLOWED_WEB_ORIGIN = 'https://act-like-it.vercel.app';
export const VERCEL_PREVIEW_ORIGIN_RE =
  /^https:\/\/act-like-it(?:-[a-z0-9-]+)?\.vercel\.app$/i;
export const LOCALHOST_ORIGIN_RE =
  /^https?:\/\/(?:localhost|127\.0\.0\.1)(?::\d+)?$/i;

export interface VerifiedCaller {
  callerId: string;
  authMode: 'supabase_jwt' | 'signed_session';
  role: string;
  ip: string;
}

export interface RateLimitConfig {
  bucket: string;
  maxRequests: number;
  windowMs: number;
}

export interface SignedSessionPayload {
  sub: string;
  role: string;
  fp: string;
  nonce: string;
  iat: number;
  exp: number;
}

const slidingWindowStore = new Map<string, number[]>();

export function isOriginAllowed(origin: string | null): boolean {
  if (!origin) return true; // Native mobile (Android/iOS) or non-browser caller with explicit auth header
  const trimmed = origin.trim();
  if (!trimmed) return true;
  return (
    trimmed === ALLOWED_WEB_ORIGIN ||
    VERCEL_PREVIEW_ORIGIN_RE.test(trimmed) ||
    LOCALHOST_ORIGIN_RE.test(trimmed)
  );
}

export function resolveAllowedOrigin(origin: string | null): string {
  const trimmed = (origin ?? '').trim();
  if (
    trimmed === ALLOWED_WEB_ORIGIN ||
    VERCEL_PREVIEW_ORIGIN_RE.test(trimmed) ||
    LOCALHOST_ORIGIN_RE.test(trimmed)
  ) {
    return trimmed;
  }
  return ALLOWED_WEB_ORIGIN;
}

export function buildStrictCorsHeaders(req: Request): Record<string, string> {
  const allowOrigin = resolveAllowedOrigin(req.headers.get('origin'));
  return {
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Headers':
      'authorization, x-client-info, apikey, content-type, x-actlikeit-session, x-device-fingerprint',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    Vary: 'Origin',
  };
}

export function jsonEdgeResponse(
  status: number,
  body: Record<string, unknown>,
  corsHeaders: Record<string, string>,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      ...extraHeaders,
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  });
}

export function extractClientIp(req: Request): string {
  const cfIp = (req.headers.get('cf-connecting-ip') ?? '').trim();
  if (cfIp) return cfIp;
  const xff = (req.headers.get('x-forwarded-for') ?? '').trim();
  if (xff) {
    const first = xff.split(',')[0]?.trim();
    if (first) return first;
  }
  const realIp = (req.headers.get('x-real-ip') ?? '').trim();
  return realIp || 'unknown-ip';
}

function base64UrlEncodeBytes(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary)
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
}

function base64UrlDecodeToBytes(input: string): Uint8Array {
  const normalized = input.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (normalized.length % 4)) % 4;
  const padded = normalized + '='.repeat(padLen);
  const binary = atob(padded);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    out[i] = binary.charCodeAt(i);
  }
  return out;
}

function timingSafeEqualBytes(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) {
    diff |= a[i] ^ b[i];
  }
  return diff === 0;
}

async function resolveSigningSecretKey(): Promise<CryptoKey | null> {
  const explicit = (Deno.env.get('SESSION_SIGNING_SECRET') ?? '').trim();
  const serviceRole = (Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '').trim();
  const livekitSecret = (Deno.env.get('LIVEKIT_API_SECRET') ?? '').trim();
  const rawMaterial = explicit || (serviceRole ? `ali-edge-hmac-v2:${serviceRole}` : '') ||
    (livekitSecret ? `ali-edge-hmac-v2:${livekitSecret}` : '');
  if (!rawMaterial || rawMaterial.length < 16) {
    return null;
  }
  const keyHash = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(rawMaterial),
  );
  return crypto.subtle.importKey(
    'raw',
    keyHash,
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign', 'verify'],
  );
}

export async function mintSignedEdgeSessionToken(
  payload: Omit<SignedSessionPayload, 'iat' | 'exp' | 'nonce'>,
  ttlSeconds = 7200,
): Promise<{ token: string; expiresAtIso: string; nonce: string }> {
  const key = await resolveSigningSecretKey();
  if (!key) {
    throw new Error('Server signing secret is not configured.');
  }
  const nowSec = Math.floor(Date.now() / 1000);
  const clampedTtl = Math.max(300, Math.min(ttlSeconds, 86400));
  const expSec = nowSec + clampedTtl;
  const nonceBytes = new Uint8Array(16);
  crypto.getRandomValues(nonceBytes);
  const nonce = base64UrlEncodeBytes(nonceBytes);

  const fullPayload: SignedSessionPayload = {
    sub: payload.sub,
    role: payload.role,
    fp: payload.fp,
    nonce,
    iat: nowSec,
    exp: expSec,
  };

  const payloadSegment = base64UrlEncodeBytes(
    new TextEncoder().encode(JSON.stringify(fullPayload)),
  );
  const sigBuf = await crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(payloadSegment),
  );
  const sigSegment = base64UrlEncodeBytes(new Uint8Array(sigBuf));

  return {
    token: `alis1.${payloadSegment}.${sigSegment}`,
    expiresAtIso: new Date(expSec * 1000).toISOString(),
    nonce,
  };
}

export async function verifySignedEdgeSessionToken(
  rawToken: string,
): Promise<SignedSessionPayload | null> {
  const trimmed = rawToken.trim();
  const parts = trimmed.split('.');
  if (parts.length !== 3 || parts[0] !== 'alis1') {
    return null;
  }
  const key = await resolveSigningSecretKey();
  if (!key) return null;

  try {
    const payloadSegment = parts[1];
    const providedSig = base64UrlDecodeToBytes(parts[2]);
    const expectedSigBuf = await crypto.subtle.sign(
      'HMAC',
      key,
      new TextEncoder().encode(payloadSegment),
    );
    const expectedSig = new Uint8Array(expectedSigBuf);
    if (!timingSafeEqualBytes(providedSig, expectedSig)) {
      return null;
    }

    const decodedJson = new TextDecoder().decode(
      base64UrlDecodeToBytes(payloadSegment),
    );
    const parsed = JSON.parse(decodedJson) as Partial<SignedSessionPayload>;
    if (
      typeof parsed.sub !== 'string' ||
      !parsed.sub.trim() ||
      typeof parsed.role !== 'string' ||
      typeof parsed.exp !== 'number'
    ) {
      return null;
    }

    const nowSec = Math.floor(Date.now() / 1000);
    if (parsed.exp <= nowSec) {
      return null;
    }

    return {
      sub: parsed.sub.trim(),
      role: parsed.role.trim(),
      fp: typeof parsed.fp === 'string' ? parsed.fp.trim() : '',
      nonce: typeof parsed.nonce === 'string' ? parsed.nonce.trim() : '',
      iat: typeof parsed.iat === 'number' ? parsed.iat : nowSec,
      exp: parsed.exp,
    };
  } catch {
    return null;
  }
}

async function verifySupabaseAuthJwt(
  bearerJwt: string,
): Promise<{ userId: string; role: string } | null> {
  const token = bearerJwt.trim();
  // Reject bare Supabase publishable / anon keys immediately
  if (
    !token ||
    token.startsWith('sb_publishable_') ||
    token.split('.').length !== 3
  ) {
    return null;
  }

  const supabaseUrl = (Deno.env.get('SUPABASE_URL') ?? '').trim();
  const supabaseAnonKey = (Deno.env.get('SUPABASE_ANON_KEY') ?? '').trim();
  const configuredAnon = supabaseAnonKey;
  if (configuredAnon && token === configuredAnon) {
    return null;
  }
  if (!supabaseUrl || !supabaseAnonKey) {
    return null;
  }

  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 6000);
    try {
      const resp = await fetch(
        `${supabaseUrl.replace(/\/+$/, '')}/auth/v1/user`,
        {
          method: 'GET',
          headers: {
            apikey: supabaseAnonKey,
            Authorization: `Bearer ${token}`,
          },
          signal: controller.signal,
        },
      );
      if (!resp.ok) return null;
      const user = (await resp.json()) as {
        id?: string;
        role?: string;
      };
      if (typeof user?.id === 'string' && user.id.trim().length > 0) {
        return {
          userId: user.id.trim(),
          role: typeof user.role === 'string' ? user.role : 'authenticated',
        };
      }
      return null;
    } finally {
      clearTimeout(timer);
    }
  } catch {
    return null;
  }
}

export function checkSlidingWindowRateLimit(
  key: string,
  maxRequests: number,
  windowMs: number,
): { allowed: boolean; retryAfterSeconds: number; remaining: number } {
  const now = Date.now();
  const cutoff = now - windowMs;
  const existing = slidingWindowStore.get(key) ?? [];
  const active = existing.filter((ts) => ts > cutoff);

  if (active.length >= maxRequests) {
    const oldest = active[0] ?? now;
    const retryAfterMs = Math.max(1000, oldest + windowMs - now);
    slidingWindowStore.set(key, active);
    return {
      allowed: false,
      retryAfterSeconds: Math.ceil(retryAfterMs / 1000),
      remaining: 0,
    };
  }

  active.push(now);
  slidingWindowStore.set(key, active);

  // Opportunistic memory hygiene if store grows large
  if (slidingWindowStore.size > 2000) {
    for (const [k, timestamps] of slidingWindowStore.entries()) {
      const fresh = timestamps.filter((ts) => ts > cutoff);
      if (fresh.length === 0) {
        slidingWindowStore.delete(k);
      } else {
        slidingWindowStore.set(k, fresh);
      }
    }
  }

  return {
    allowed: true,
    retryAfterSeconds: 0,
    remaining: Math.max(0, maxRequests - active.length),
  };
}

export async function enforceEdgeAuthAndRateLimit(
  req: Request,
  corsHeaders: Record<string, string>,
  rateLimit: RateLimitConfig,
): Promise<{ caller: VerifiedCaller } | { errorResponse: Response }> {
  const origin = req.headers.get('origin');
  if (origin && !isOriginAllowed(origin)) {
    return {
      errorResponse: jsonEdgeResponse(
        403,
        { error: 'Origin not allowed by ACT LIKE IT™ security policy.' },
        corsHeaders,
      ),
    };
  }

  const ip = extractClientIp(req);
  let verifiedCaller: VerifiedCaller | null = null;

  // (a) Check verified Supabase Auth user JWT
  const authHeader = (req.headers.get('authorization') ?? '').trim();
  if (authHeader.toLowerCase().startsWith('bearer ')) {
    const bearer = authHeader.slice(7).trim();
    const jwtUser = await verifySupabaseAuthJwt(bearer);
    if (jwtUser) {
      verifiedCaller = {
        callerId: `uid:${jwtUser.userId}`,
        authMode: 'supabase_jwt',
        role: jwtUser.role,
        ip,
      };
    }
  }

  // (b) Check server-minted HMAC-SHA256 X-ActLikeIt-Session token
  if (!verifiedCaller) {
    const signedSessionHeader = (
      req.headers.get('x-actlikeit-session') ?? ''
    ).trim();
    if (signedSessionHeader) {
      const sessionPayload = await verifySignedEdgeSessionToken(
        signedSessionHeader,
      );
      if (sessionPayload) {
        verifiedCaller = {
          callerId: `sess:${sessionPayload.sub}`,
          authMode: 'signed_session',
          role: sessionPayload.role,
          ip,
        };
      }
    }
  }

  if (!verifiedCaller) {
    return {
      errorResponse: jsonEdgeResponse(
        401,
        {
          error:
            'Unauthorized. Provide a valid Supabase Auth Bearer JWT or server-issued X-ActLikeIt-Session token.',
        },
        corsHeaders,
      ),
    };
  }

  // Enforce sliding-window rate limit per verified caller AND per IP
  const callerCheck = checkSlidingWindowRateLimit(
    `${rateLimit.bucket}:caller:${verifiedCaller.callerId}`,
    rateLimit.maxRequests,
    rateLimit.windowMs,
  );
  if (!callerCheck.allowed) {
    return {
      errorResponse: jsonEdgeResponse(
        429,
        {
          error: 'Rate limit exceeded. Please wait before retrying.',
          retryAfterSeconds: callerCheck.retryAfterSeconds,
        },
        corsHeaders,
        { 'Retry-After': String(callerCheck.retryAfterSeconds) },
      ),
    };
  }

  const ipCheck = checkSlidingWindowRateLimit(
    `${rateLimit.bucket}:ip:${ip}`,
    rateLimit.maxRequests * 2,
    rateLimit.windowMs,
  );
  if (!ipCheck.allowed) {
    return {
      errorResponse: jsonEdgeResponse(
        429,
        {
          error: 'Network rate limit exceeded. Please wait before retrying.',
          retryAfterSeconds: ipCheck.retryAfterSeconds,
        },
        corsHeaders,
        { 'Retry-After': String(ipCheck.retryAfterSeconds) },
      ),
    };
  }

  return { caller: verifiedCaller };
}
