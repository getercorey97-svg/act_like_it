// Server-Side Multi-API AI Judge Failover Proxy for ACT LIKE IT™
// Deployed automatically by `.github/workflows/deploy_supabase.yml`
// Required Supabase Edge Function Secrets (100% server-side):
//   GEMINI_API_KEY, GEMINI_API_KEY_BACKUP, GROQ_API_KEY, OPENROUTER_API_KEY
//
// Mirrors the live-verified Nov/Dec 2026 4-Tier Cascade locked to minimum MEDIUM thinking:
//   Tier 1: Gemini Developer API (gemini-3.8-flash -> 3.6-flash -> 3.5-flash-lite -> 3.1-flash-lite)
//   Tier 2: Groq Cloud (whisper-large-v3-turbo/v3 + qwen/qwen3.8-27b -> openai/gpt-oss-120b -> openai/gpt-oss-20b)
//   Tier 3: OpenRouter :free (google/gemma-4-26b-a4b-it:free -> google/gemma-4-31b-it:free -> openrouter/free)

import {
  ALLOWED_WEB_ORIGIN,
  buildStrictCorsHeaders,
  enforceEdgeAuthAndRateLimit,
  jsonEdgeResponse,
} from '../_shared/auth_guard.ts';

declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

const UPSTREAM_TIMEOUT_MS = 30000;
const WHISPER_TIMEOUT_MS = 12000;
const MAX_OUTPUT_TOKENS = 4096;
const MAX_PROMPT_CHARS = 60000;
const MAX_SYSTEM_CHARS = 20000;
const MAX_KEYFRAME_COUNT = 6;
const MAX_KEYFRAME_BASE64_CHARS = 2_000_000;
const MAX_AUDIO_BASE64_CHARS = 12_000_000;

const AI_JUDGE_RATE_LIMIT = {
  bucket: 'ai-judge-proxy',
  maxRequests: 20,
  windowMs: 10 * 60 * 1000,
} as const;

const GEMINI_MODELS = [
  'gemini-3.8-flash',
  'gemini-3.6-flash',
  'gemini-3.5-flash-lite',
  'gemini-3.1-flash-lite',
] as const;

const GROQ_WHISPER_MODELS = [
  'whisper-large-v3-turbo',
  'whisper-large-v3',
] as const;

const GROQ_MULTIMODAL_MODEL = 'qwen/qwen3.8-27b';
const GROQ_TEXT_STEPDOWN_MODELS = [
  'openai/gpt-oss-120b',
  'openai/gpt-oss-20b',
] as const;

const OPENROUTER_FREE_MODELS = [
  'google/gemma-4-26b-a4b-it:free',
  'google/gemma-4-31b-it:free',
  'openrouter/free',
] as const;

const OPENROUTER_TEXT_MODELS = [
  'openrouter/free',
  'google/gemma-4-26b-a4b-it:free',
  'google/gemma-4-31b-it:free',
] as const;

const RESEARCH_RUBRIC_SYSTEM_PREFIX =
  'ACT LIKE IT™ VIRTUAL ACADEMY PANEL — EMPIRICAL FACS (EKMAN & FRIESEN / 52 ARKIT BLENDSHAPES) & ' +
  'eGeMAPS/RAVDESS VOCAL PROSODY PROTOCOL. Evaluate strictly against calibrated neutral face & voice ' +
  'baselines: Duchenne AU6+AU12 vs stiff AU12, anger AU4+AU5+AU7+AU23, grief AU1+AU4+AU15, surprise ' +
  'AU1+AU2+AU5+AU26, fear AU4+AU20, disgust AU9+AU10, unilateral R14 contempt, micro-expression ' +
  '<500ms onset/offset, blink kinetics (>25 BPM nervous vs <10 BPM commanding), proxemic lean-in, ' +
  'F0 delta from actor baseline, dB dynamic range (14-22 dB contrast), intentional 0.4s-1.8s beats vs ' +
  '>3.0s dead air, and 150ms-450ms AV-sync coupling. Enforce Evidence-First millisecond receipts ([00:XX.Xs]), ' +
  'strict BARS anchors (90-100, 75-89, 60-74, 40-59, 0-39), anti-repetition across recent takes, ' +
  'and return structured JSON with virtualPanel (3 distinct specialist judges), nuancedCritique, and ' +
  'actionableTips (exact 2 tips: 1 Voice + 1 Face/Camera).';

function jsonResponse(
  status: number,
  body: Record<string, unknown>,
  corsHeaders: Record<string, string>,
): Response {
  return jsonEdgeResponse(status, body, corsHeaders);
}

async function fetchWithTimeout(
  url: string,
  init: RequestInit,
  timeoutMs: number,
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

function stripThoughtAndParseJson(raw: string): Record<string, unknown> {
  let cleaned = raw.replace(/<think>[\s\S]*?<\/think>/gi, '').trim();

  const fenced = cleaned.match(/```(?:json)?\s*([\s\S]*?)\s*```/i);
  if (fenced && fenced[1]) {
    cleaned = fenced[1].trim();
  } else {
    cleaned = cleaned
      .replace(/```(?:json)?/gi, '')
      .replace(/```/g, '')
      .trim();
  }

  const firstBrace = cleaned.indexOf('{');
  const lastBrace = cleaned.lastIndexOf('}');
  if (firstBrace >= 0 && lastBrace > firstBrace) {
    cleaned = cleaned.substring(firstBrace, lastBrace + 1);
  }
  cleaned = cleaned.replace(/,\s*([}\]])/g, '$1');

  const parsed = JSON.parse(cleaned);
  if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
    return parsed as Record<string, unknown>;
  }
  throw new Error('Decoded AI response was not a JSON object.');
}

function extractGeminiJson(envelopeText: string): Record<string, unknown> {
  const envelope = JSON.parse(envelopeText) as {
    candidates?: Array<{
      content?: {
        parts?: Array<{ thought?: boolean; text?: string }>;
      };
    }>;
  };
  const parts = envelope?.candidates?.[0]?.content?.parts ?? [];
  const textBlocks: string[] = [];
  for (const part of parts) {
    if (!part || part.thought === true) continue;
    if (typeof part.text === 'string' && part.text.trim().length > 0) {
      textBlocks.push(part.text);
    }
  }
  if (textBlocks.length === 0) {
    throw new Error('Gemini response contained no non-thought text parts.');
  }
  return stripThoughtAndParseJson(textBlocks.join('\n'));
}

function extractOpenAiJson(envelopeText: string): Record<string, unknown> {
  const envelope = JSON.parse(envelopeText) as {
    choices?: Array<{
      message?: {
        content?: string | Array<{ type?: string; text?: string }>;
      };
    }>;
  };
  const content = envelope?.choices?.[0]?.message?.content;
  let text = '';
  if (typeof content === 'string') {
    text = content;
  } else if (Array.isArray(content)) {
    text = content
      .filter((p) => p?.type === 'text' && typeof p.text === 'string')
      .map((p) => p.text as string)
      .join('\n');
  }
  if (!text.trim()) {
    throw new Error('Chat completion response contained empty content.');
  }
  return stripThoughtAndParseJson(text);
}

function base64ToUint8Array(b64: string): Uint8Array {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

interface ProxyRequestBody {
  promptText?: string;
  systemInstruction?: string;
  thinkingDepth?: string;
  textOnly?: boolean;
  jpegKeyframesBase64?: string[];
  takeAudioBase64?: string;
  takeAudioMimeType?: string;
}

async function tryGeminiTier(
  providerName: 'GEMINI' | 'GEMINI-BACKUP',
  apiKey: string,
  reqBody: {
    promptText: string;
    systemInstruction: string;
    thinkingLevel: 'MEDIUM' | 'HIGH';
    textOnly: boolean;
    jpegFrames: string[];
    takeAudioBase64: string;
    takeAudioMimeType: string;
  },
): Promise<{ data: Record<string, unknown>; model: string }> {
  const parts: Array<Record<string, unknown>> = [{ text: reqBody.promptText }];
  if (!reqBody.textOnly) {
    if (reqBody.takeAudioBase64) {
      parts.push({
        inlineData: {
          mimeType: reqBody.takeAudioMimeType,
          data: reqBody.takeAudioBase64,
        },
      });
    }
    for (const frameB64 of reqBody.jpegFrames.slice(0, MAX_KEYFRAME_COUNT)) {
      parts.push({
        inlineData: {
          mimeType: 'image/jpeg',
          data: frameB64,
        },
      });
    }
  }

  let lastErr: unknown = new Error(`${providerName} exhausted.`);
  for (const model of GEMINI_MODELS) {
    // Gemini 3.8 Flash rule: send ONLY responseMimeType, maxOutputTokens (4096),
    // and thinkingConfig (MEDIUM/HIGH). Never send candidateCount, presencePenalty, or frequencyPenalty.
    const generationConfig: Record<string, unknown> = {
      responseMimeType: 'application/json',
      maxOutputTokens: MAX_OUTPUT_TOKENS,
    };
    if (model.startsWith('gemini-3.')) {
      generationConfig.thinkingConfig = {
        thinkingLevel: reqBody.thinkingLevel,
      };
    }

    const payload: Record<string, unknown> = {
      contents: [{ role: 'user', parts }],
      generationConfig,
    };
    if (reqBody.systemInstruction) {
      payload.systemInstruction = {
        parts: [{ text: reqBody.systemInstruction }],
      };
    }

    try {
      const resp = await fetchWithTimeout(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'x-goog-api-key': apiKey,
          },
          body: JSON.stringify(payload),
        },
        UPSTREAM_TIMEOUT_MS,
      );

      if (resp.ok) {
        const text = await resp.text();
        const data = extractGeminiJson(text);
        return { data, model };
      }

      lastErr = new Error(`${providerName} ${model} HTTP ${resp.status}`);
      if (resp.status === 402 || resp.status === 403) {
        break;
      }
    } catch (err) {
      lastErr = err;
    }
  }
  throw lastErr;
}

async function transcribeWithGroqWhisper(
  apiKey: string,
  takeAudioBase64: string,
  takeAudioMimeType: string,
): Promise<string | null> {
  if (!takeAudioBase64) return null;
  let audioBytes: Uint8Array;
  try {
    audioBytes = base64ToUint8Array(takeAudioBase64);
  } catch {
    return null;
  }

  const filename = takeAudioMimeType.toLowerCase().includes('webm')
    ? 'take.webm'
    : 'take.m4a';

  for (const whisperModel of GROQ_WHISPER_MODELS) {
    try {
      const form = new FormData();
      form.append('model', whisperModel);
      form.append('response_format', 'verbose_json');
      form.append(
        'file',
        new Blob([audioBytes.slice().buffer], {
          type: takeAudioMimeType || 'audio/mp4',
        }),
        filename,
      );

      const resp = await fetchWithTimeout(
        'https://api.groq.com/openai/v1/audio/transcriptions',
        {
          method: 'POST',
          headers: { Authorization: `Bearer ${apiKey}` },
          body: form,
        },
        WHISPER_TIMEOUT_MS,
      );

      if (resp.ok) {
        const parsed = (await resp.json()) as {
          text?: string;
          segments?: Array<{ start?: number; end?: number; text?: string }>;
        };
        const lines: string[] = [];
        if (parsed.text?.trim()) {
          lines.push(`Full transcript: "${parsed.text.trim()}"`);
        }
        if (Array.isArray(parsed.segments) && parsed.segments.length > 0) {
          for (const seg of parsed.segments.slice(0, 12)) {
            if (seg.text?.trim()) {
              lines.push(
                `[${(seg.start ?? 0).toFixed(2)}s-${(seg.end ?? 0).toFixed(2)}s]: "${seg.text.trim()}"`,
              );
            }
          }
        }
        if (lines.length > 0) return lines.join('\n');
      }
    } catch {
      // Fall through cleanly to next Whisper model or telemetry-only judging
    }
  }
  return null;
}

async function tryGroqTier(
  apiKey: string,
  reqBody: {
    promptText: string;
    systemInstruction: string;
    thinkingLevel: 'MEDIUM' | 'HIGH';
    textOnly: boolean;
    jpegFrames: string[];
    takeAudioBase64: string;
    takeAudioMimeType: string;
  },
): Promise<{ data: Record<string, unknown>; model: string }> {
  const transcript = reqBody.textOnly
    ? null
    : await transcribeWithGroqWhisper(
        apiKey,
        reqBody.takeAudioBase64,
        reqBody.takeAudioMimeType,
      );

  const enrichedPrompt = transcript
    ? `${reqBody.promptText}\n\nVERBATIM AUDIO TRANSCRIPT (GROQ WHISPER STT BRIDGE):\n${transcript}`
    : reqBody.promptText;

  const attempts: Array<{ model: string; includeImages: boolean }> =
    reqBody.textOnly
      ? GROQ_TEXT_STEPDOWN_MODELS.map((model) => ({
          model,
          includeImages: false,
        }))
      : [
          {
            model: GROQ_MULTIMODAL_MODEL,
            includeImages: reqBody.jpegFrames.length > 0,
          },
          ...GROQ_TEXT_STEPDOWN_MODELS.map((model) => ({
            model,
            includeImages: false,
          })),
        ];

  const reasoningEffort =
    reqBody.thinkingLevel === 'HIGH' ? 'high' : 'medium';

  let lastErr: unknown = new Error('Groq tier exhausted.');
  for (const attempt of attempts) {
    const messages: Array<Record<string, unknown>> = [];
    if (reqBody.systemInstruction) {
      messages.push({ role: 'system', content: reqBody.systemInstruction });
    }
    if (attempt.includeImages && reqBody.jpegFrames.length > 0) {
      const content: Array<Record<string, unknown>> = [
        { type: 'text', text: enrichedPrompt },
        ...reqBody.jpegFrames.slice(0, 4).map((b64) => ({
          type: 'image_url',
          image_url: { url: `data:image/jpeg;base64,${b64}` },
        })),
      ];
      messages.push({ role: 'user', content });
    } else {
      messages.push({ role: 'user', content: enrichedPrompt });
    }

    try {
      const resp = await fetchWithTimeout(
        'https://api.groq.com/openai/v1/chat/completions',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            Authorization: `Bearer ${apiKey}`,
          },
          body: JSON.stringify({
            model: attempt.model,
            messages,
            response_format: { type: 'json_object' },
            max_completion_tokens: MAX_OUTPUT_TOKENS,
            reasoning_effort: reasoningEffort,
          }),
        },
        UPSTREAM_TIMEOUT_MS,
      );

      if (resp.ok) {
        const text = await resp.text();
        const data = extractOpenAiJson(text);
        return { data, model: attempt.model };
      }

      lastErr = new Error(`Groq ${attempt.model} HTTP ${resp.status}`);
      if (resp.status === 402 || resp.status === 403) {
        break;
      }
    } catch (err) {
      lastErr = err;
    }
  }
  throw lastErr;
}

async function tryOpenRouterTier(
  apiKey: string,
  reqBody: {
    promptText: string;
    systemInstruction: string;
    textOnly: boolean;
    jpegFrames: string[];
  },
): Promise<{ data: Record<string, unknown>; model: string }> {
  const models = reqBody.textOnly
    ? OPENROUTER_TEXT_MODELS
    : OPENROUTER_FREE_MODELS;

  let lastErr: unknown = new Error('OpenRouter tier exhausted.');
  for (const model of models) {
    const messages: Array<Record<string, unknown>> = [];
    if (reqBody.systemInstruction) {
      messages.push({ role: 'system', content: reqBody.systemInstruction });
    }
    if (!reqBody.textOnly && reqBody.jpegFrames.length > 0) {
      const content: Array<Record<string, unknown>> = [
        { type: 'text', text: reqBody.promptText },
        ...reqBody.jpegFrames.slice(0, 4).map((b64) => ({
          type: 'image_url',
          image_url: { url: `data:image/jpeg;base64,${b64}` },
        })),
      ];
      messages.push({ role: 'user', content });
    } else {
      messages.push({ role: 'user', content: reqBody.promptText });
    }

    try {
      const resp = await fetchWithTimeout(
        'https://openrouter.ai/api/v1/chat/completions',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            Authorization: `Bearer ${apiKey}`,
            'HTTP-Referer': ALLOWED_WEB_ORIGIN,
            'X-Title': 'ACT LIKE IT',
          },
          body: JSON.stringify({
            model,
            messages,
            max_tokens: MAX_OUTPUT_TOKENS,
            response_format: { type: 'json_object' },
          }),
        },
        UPSTREAM_TIMEOUT_MS,
      );

      if (resp.ok) {
        const text = await resp.text();
        const data = extractOpenAiJson(text);
        return { data, model };
      }

      lastErr = new Error(`OpenRouter ${model} HTTP ${resp.status}`);
      if (resp.status === 402 || resp.status === 403) {
        break;
      }
    } catch (err) {
      lastErr = err;
    }
  }
  throw lastErr;
}

Deno.serve(async (req: Request): Promise<Response> => {
  const corsHeaders = buildStrictCorsHeaders(req);

  if (req.method === 'OPTIONS') {
    return new Response('ok', { status: 204, headers: corsHeaders });
  }

  const geminiPrimary = (Deno.env.get('GEMINI_API_KEY') ?? '').trim();
  const geminiBackup = (Deno.env.get('GEMINI_API_KEY_BACKUP') ?? '').trim();
  const groqKey = (Deno.env.get('GROQ_API_KEY') ?? '').trim();
  const openRouterKey = (Deno.env.get('OPENROUTER_API_KEY') ?? '').trim();

  if (req.method === 'GET') {
    const configuredProviders: string[] = [];
    if (geminiPrimary) configuredProviders.push('GEMINI');
    if (geminiBackup && geminiBackup !== geminiPrimary) {
      configuredProviders.push('GEMINI-BACKUP');
    }
    if (groqKey) configuredProviders.push('GROQ');
    if (openRouterKey) configuredProviders.push('OPENROUTER');

    return jsonResponse(
      200,
      {
        ok: true,
        function: 'ai-judge-proxy',
        authEnforced: true,
        rateLimitPer10m: AI_JUDGE_RATE_LIMIT.maxRequests,
        thinkingFloor: 'MEDIUM',
        configuredProviders,
      },
      corsHeaders,
    );
  }

  if (req.method !== 'POST') {
    return jsonResponse(
      405,
      { error: 'Method not allowed. Use POST.' },
      corsHeaders,
    );
  }

  const guardResult = await enforceEdgeAuthAndRateLimit(
    req,
    corsHeaders,
    AI_JUDGE_RATE_LIMIT,
  );
  if ('errorResponse' in guardResult) {
    return guardResult.errorResponse;
  }

  try {
    let rawBody: ProxyRequestBody;
    try {
      const parsed = await req.json();
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return jsonResponse(
          400,
          { error: 'Request body must be a JSON object.' },
          corsHeaders,
        );
      }
      rawBody = parsed as ProxyRequestBody;
    } catch {
      return jsonResponse(
        400,
        { error: 'Malformed JSON request body.' },
        corsHeaders,
      );
    }

    const promptText =
      typeof rawBody.promptText === 'string' ? rawBody.promptText.trim() : '';
    if (!promptText || promptText.length > MAX_PROMPT_CHARS) {
      return jsonResponse(
        400,
        { error: 'Invalid or missing promptText payload.' },
        corsHeaders,
      );
    }

    const rawSystemInstruction =
      typeof rawBody.systemInstruction === 'string'
        ? rawBody.systemInstruction.trim()
        : '';
    const systemInstruction = (
      rawSystemInstruction.length > 0
        ? `${RESEARCH_RUBRIC_SYSTEM_PREFIX}\n\n${rawSystemInstruction}`
        : RESEARCH_RUBRIC_SYSTEM_PREFIX
    ).slice(0, MAX_SYSTEM_CHARS);

    // Strictly enforce minimum MEDIUM thinking floor (never LOW or OFF)
    const thinkingLevel: 'MEDIUM' | 'HIGH' =
      rawBody.thinkingDepth?.toUpperCase() === 'HIGH' ? 'HIGH' : 'MEDIUM';

    const textOnly = rawBody.textOnly === true;
    const jpegFrames = Array.isArray(rawBody.jpegKeyframesBase64)
      ? rawBody.jpegKeyframesBase64
          .filter(
            (s): s is string =>
              typeof s === 'string' &&
              s.length > 0 &&
              s.length <= MAX_KEYFRAME_BASE64_CHARS,
          )
          .slice(0, MAX_KEYFRAME_COUNT)
      : [];

    const rawTakeAudio =
      typeof rawBody.takeAudioBase64 === 'string'
        ? rawBody.takeAudioBase64.trim()
        : '';
    if (rawTakeAudio.length > MAX_AUDIO_BASE64_CHARS) {
      return jsonResponse(
        413,
        { error: 'takeAudioBase64 exceeds maximum allowed payload size.' },
        corsHeaders,
      );
    }

    const takeAudioMimeType =
      typeof rawBody.takeAudioMimeType === 'string' &&
      rawBody.takeAudioMimeType.trim().length > 0 &&
      rawBody.takeAudioMimeType.trim().length <= 64
        ? rawBody.takeAudioMimeType.trim()
        : 'audio/mp4';

    const normalizedReq = {
      promptText,
      systemInstruction,
      thinkingLevel,
      textOnly,
      jpegFrames,
      takeAudioBase64: rawTakeAudio,
      takeAudioMimeType,
    };

    const errors: string[] = [];

    if (geminiPrimary) {
      try {
        const res = await tryGeminiTier('GEMINI', geminiPrimary, normalizedReq);
        return jsonResponse(
          200,
          {
            provider: 'GEMINI',
            model: res.model,
            thinkingLevel,
            data: res.data,
          },
          corsHeaders,
        );
      } catch (e) {
        errors.push(`GEMINI: ${e instanceof Error ? e.message : 'failed'}`);
      }
    }

    if (geminiBackup && geminiBackup !== geminiPrimary) {
      try {
        const res = await tryGeminiTier(
          'GEMINI-BACKUP',
          geminiBackup,
          normalizedReq,
        );
        return jsonResponse(
          200,
          {
            provider: 'GEMINI-BACKUP',
            model: res.model,
            thinkingLevel,
            data: res.data,
          },
          corsHeaders,
        );
      } catch (e) {
        errors.push(
          `GEMINI-BACKUP: ${e instanceof Error ? e.message : 'failed'}`,
        );
      }
    }

    if (groqKey) {
      try {
        const res = await tryGroqTier(groqKey, normalizedReq);
        return jsonResponse(
          200,
          {
            provider: 'GROQ',
            model: res.model,
            thinkingLevel,
            data: res.data,
          },
          corsHeaders,
        );
      } catch (e) {
        errors.push(`GROQ: ${e instanceof Error ? e.message : 'failed'}`);
      }
    }

    if (openRouterKey) {
      try {
        const res = await tryOpenRouterTier(openRouterKey, normalizedReq);
        return jsonResponse(
          200,
          {
            provider: 'OPENROUTER',
            model: res.model,
            thinkingLevel,
            data: res.data,
          },
          corsHeaders,
        );
      } catch (e) {
        errors.push(`OPENROUTER: ${e instanceof Error ? e.message : 'failed'}`);
      }
    }

    return jsonResponse(
      503,
      {
        error:
          'All configured server-side AI providers are currently unavailable.',
        trace: errors,
      },
      corsHeaders,
    );
  } catch (err) {
    return jsonResponse(
      500,
      {
        error:
          err instanceof Error
            ? err.message
            : 'Unexpected error inside ai-judge-proxy.',
      },
      corsHeaders,
    );
  }
});
