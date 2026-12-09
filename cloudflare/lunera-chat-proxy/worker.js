// Lunera Companion Chat Proxy — Cloudflare Worker (zero dependencies)
// Verifies Firebase Auth ID tokens (RS256 via Google JWKS) and proxies
// streaming chat requests to the Gemini Developer API using a server-side
// GEMINI_API_KEY secret. Never logs user conversation contents.

const GOOGLE_JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const DEFAULT_PROJECT_ID = 'mylittleproject1-54cc5';
const DEFAULT_ALLOWED_MODELS = [
  'gemini-3.8-flash',
  'gemini-3.6-flash',
  'gemini-3.5-flash-lite',
  'gemini-4-hydrogen',
  'gemini-2.5-flash',
  'gemini-2.5-flash-lite',
];
const MAX_BODY_BYTES = 2 * 1024 * 1024;
const MAX_INLINE_DATA_CHARS = 1500 * 1024;
const ALLOWED_INLINE_MIME_TYPES = new Set([
  'image/jpeg',
  'image/png',
  'image/webp',
]);
const MAX_TURNS = 30;
const MAX_OUTPUT_TOKENS = 8192;
const MAX_THINKING_BUDGET = 24576;
const UPSTREAM_TIMEOUT_MS = 18000;
const RETRY_503_DELAY_MS = 900;
const ALLOWED_THINKING_LEVELS = new Set(['MINIMAL', 'LOW', 'MEDIUM', 'HIGH']);

let jwksCache = { keys: null, expiresAt: 0 };

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const corsHeaders = buildCorsHeaders(request, env);

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (request.method === 'GET' && (url.pathname === '/' || url.pathname === '/health')) {
      return jsonResponse(
        {
          ok: true,
          service: 'lunera-chat-proxy',
          configured: Boolean(env.GEMINI_API_KEY),
        },
        200,
        corsHeaders,
      );
    }

    if (request.method !== 'POST' || url.pathname !== '/v1/chat/stream') {
      return jsonResponse({ error: 'Not found' }, 404, corsHeaders);
    }

    if (!env.GEMINI_API_KEY) {
      return jsonResponse(
        { error: 'Server misconfigured: GEMINI_API_KEY secret is missing.' },
        500,
        corsHeaders,
      );
    }

    // 1. Verify Firebase Auth ID token
    const authHeader = request.headers.get('Authorization') || '';
    const match = authHeader.match(/^Bearer\s+(.+)$/i);
    if (!match) {
      return jsonResponse(
        { error: 'Authentication required (missing Firebase ID token).' },
        401,
        corsHeaders,
      );
    }

    const projectId = (env.FIREBASE_PROJECT_ID || DEFAULT_PROJECT_ID).trim();
    try {
      await verifyFirebaseIdToken(match[1].trim(), projectId);
    } catch (err) {
      return jsonResponse(
        { error: `Invalid auth token: ${err.message || 'unauthorized'}` },
        401,
        corsHeaders,
      );
    }

    // 2. Parse and validate request body
    const contentLength = Number(request.headers.get('Content-Length'));
    if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
      return jsonResponse({ error: 'Payload too large.' }, 413, corsHeaders);
    }
    const rawBody = await request.text();
    if (new TextEncoder().encode(rawBody).length > MAX_BODY_BYTES) {
      return jsonResponse({ error: 'Payload too large.' }, 413, corsHeaders);
    }

    let payload;
    try {
      payload = JSON.parse(rawBody);
    } catch {
      return jsonResponse({ error: 'Invalid JSON body.' }, 400, corsHeaders);
    }

    const allowedModels = parseAllowedModels(env.ALLOWED_MODELS);
    const requestedModel =
      typeof payload.model === 'string' ? payload.model.trim() : '';
    if (!requestedModel || !allowedModels.has(requestedModel)) {
      return jsonResponse(
        { error: `Model "${requestedModel}" is not in the allowed list.` },
        400,
        corsHeaders,
      );
    }

    if (!Array.isArray(payload.contents) || payload.contents.length === 0) {
      return jsonResponse(
        { error: 'Field "contents" must be a non-empty array.' },
        400,
        corsHeaders,
      );
    }

    const rawContents = payload.contents.slice(-MAX_TURNS);
    const contents = [];
    for (const turn of rawContents) {
      if (!turn || typeof turn !== 'object' || !Array.isArray(turn.parts)) continue;
      const role = turn.role === 'model' ? 'model' : 'user';
      const cleanParts = [];
      for (const part of turn.parts) {
        if (!part || typeof part !== 'object') continue;
        if (typeof part.text === 'string' && part.text.length > 0) {
          cleanParts.push({ text: part.text.slice(0, 16000) });
        } else if (part.inlineData && typeof part.inlineData === 'object') {
          const mime =
            typeof part.inlineData.mimeType === 'string'
              ? part.inlineData.mimeType.trim().toLowerCase()
              : '';
          const data = part.inlineData.data;
          if (
            !ALLOWED_INLINE_MIME_TYPES.has(mime) ||
            typeof data !== 'string' ||
            data.length === 0 ||
            data.length > MAX_INLINE_DATA_CHARS
          ) {
            return jsonResponse(
              { error: 'Unsupported or oversized inline image attachment.' },
              400,
              corsHeaders,
            );
          }
          cleanParts.push({ inlineData: { mimeType: mime, data } });
        }
      }
      if (cleanParts.length > 0) {
        contents.push({ role, parts: cleanParts });
      }
    }
    if (contents.length === 0) {
      return jsonResponse(
        { error: 'Field "contents" must contain valid text or image parts.' },
        400,
        corsHeaders,
      );
    }
    const rawTemp = Number(payload?.generationConfig?.temperature);
    const temperature =
      Number.isFinite(rawTemp) && rawTemp >= 0 && rawTemp <= 2 ? rawTemp : 0.75;
    const rawMaxTokens = Number(payload?.generationConfig?.maxOutputTokens);
    const maxOutputTokens =
      Number.isFinite(rawMaxTokens) && rawMaxTokens > 0
        ? Math.min(Math.floor(rawMaxTokens), MAX_OUTPUT_TOKENS)
        : MAX_OUTPUT_TOKENS;

    const thinkingConfig = sanitizeThinkingConfig(
      payload?.generationConfig?.thinkingConfig,
    );

    const geminiBody = {
      contents,
      generationConfig: {
        temperature,
        maxOutputTokens,
        ...(thinkingConfig ? { thinkingConfig } : {}),
      },
    };
    if (
      payload.systemInstruction &&
      typeof payload.systemInstruction === 'object' &&
      Array.isArray(payload.systemInstruction.parts)
    ) {
      const sysParts = payload.systemInstruction.parts
        .filter((p) => p && typeof p.text === 'string' && p.text.length > 0)
        .slice(0, 4)
        .map((p) => ({ text: p.text.slice(0, 16000) }));
      if (sysParts.length > 0) {
        geminiBody.systemInstruction = { parts: sysParts };
      }
    }

    // 3. Proxy SSE stream to Gemini Developer API (with fail-fast timeout & 1x 503 retry)
    const upstreamUrl =
      `https://generativelanguage.googleapis.com/v1beta/models/` +
      `${encodeURIComponent(requestedModel)}:streamGenerateContent?alt=sse`;

    const sendUpstream = async (body) => {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), UPSTREAM_TIMEOUT_MS);
      try {
        const res = await fetch(upstreamUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': env.GEMINI_API_KEY,
          },
          body: JSON.stringify(body),
          signal: controller.signal,
        });
        clearTimeout(timer);
        return res;
      } catch (err) {
        clearTimeout(timer);
        if (err && (err.name === 'TimeoutError' || err.name === 'AbortError')) {
          return null;
        }
        throw err;
      }
    };

    let upstream = await sendUpstream(geminiBody);

    // Retry once after a brief pause on transient 503 high-demand bursts.
    if (upstream && upstream.status === 503) {
      try {
        await upstream.body?.cancel();
      } catch {}
      await new Promise((resolve) => setTimeout(resolve, RETRY_503_DELAY_MS));
      upstream = await sendUpstream(geminiBody);
    }

    if (!upstream) {
      return jsonResponse(
        { error: 'Upstream request timed out.' },
        504,
        corsHeaders,
      );
    }

    // Graceful fallback if a model rejects thinkingConfig with HTTP 400.
    if (!upstream.ok && upstream.status === 400 && thinkingConfig) {
      const errText = await upstream.text();
      if (/thinking/i.test(errText)) {
        const retryBody = {
          ...geminiBody,
          generationConfig: {
            temperature,
            maxOutputTokens,
          },
        };
        upstream = await sendUpstream(retryBody);
        if (!upstream) {
          return jsonResponse(
            { error: 'Upstream request timed out.' },
            504,
            corsHeaders,
          );
        }
      } else {
        return new Response(errText, {
          status: upstream.status,
          headers: {
            ...corsHeaders,
            'Content-Type':
              upstream.headers.get('Content-Type') || 'application/json',
          },
        });
      }
    }

    if (!upstream.ok) {
      const errText = await upstream.text();
      return new Response(errText, {
        status: upstream.status,
        headers: {
          ...corsHeaders,
          'Content-Type':
            upstream.headers.get('Content-Type') || 'application/json',
        },
      });
    }

    return new Response(upstream.body, {
      status: 200,
      headers: {
        ...corsHeaders,
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
      },
    });
  },
};

function sanitizeThinkingConfig(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const out = {};
  if (typeof raw.thinkingLevel === 'string') {
    const level = raw.thinkingLevel.trim().toUpperCase();
    if (ALLOWED_THINKING_LEVELS.has(level)) {
      out.thinkingLevel = level;
    }
  }
  if (!out.thinkingLevel && raw.thinkingBudget !== undefined && raw.thinkingBudget !== null) {
    const budget = Number(raw.thinkingBudget);
    if (Number.isFinite(budget)) {
      const clamped = Math.floor(budget);
      if (clamped >= -1 && clamped <= MAX_THINKING_BUDGET) {
        out.thinkingBudget = clamped;
      }
    }
  }
  if (typeof raw.includeThoughts === 'boolean') {
    out.includeThoughts = raw.includeThoughts;
  }
  return Object.keys(out).length > 0 ? out : null;
}

function parseAllowedModels(raw) {
  if (!raw || typeof raw !== 'string') {
    return new Set(DEFAULT_ALLOWED_MODELS);
  }
  const items = raw
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  return new Set(items.length > 0 ? items : DEFAULT_ALLOWED_MODELS);
}

function buildCorsHeaders(request, env) {
  const origin = request.headers.get('Origin') || '*';
  const allowedOrigin = env.ALLOWED_ORIGIN ? env.ALLOWED_ORIGIN.trim() : origin;
  return {
    'Access-Control-Allow-Origin': allowedOrigin || '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

function jsonResponse(obj, status, extraHeaders = {}) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: {
      ...extraHeaders,
      'Content-Type': 'application/json; charset=utf-8',
    },
  });
}

async function getGoogleJwks() {
  const now = Date.now();
  if (jwksCache.keys && now < jwksCache.expiresAt) {
    return jwksCache.keys;
  }
  const res = await fetch(GOOGLE_JWKS_URL);
  if (!res.ok) {
    throw new Error(`Failed to fetch Google JWKS (${res.status})`);
  }
  const cc = res.headers.get('Cache-Control') || '';
  const maxAgeMatch = cc.match(/max-age=(\d+)/i);
  const maxAgeSec = maxAgeMatch ? Number(maxAgeMatch[1]) : 3600;
  const data = await res.json();
  if (!Array.isArray(data.keys)) {
    throw new Error('Malformed Google JWKS response');
  }
  jwksCache = {
    keys: data.keys,
    expiresAt: now + Math.max(60, maxAgeSec) * 1000,
  };
  return jwksCache.keys;
}

function base64UrlToUint8Array(str) {
  const padded = str.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (padded.length % 4)) % 4;
  const binary = atob(padded + '='.repeat(padLen));
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function decodeJwtJson(segment) {
  return JSON.parse(new TextDecoder().decode(base64UrlToUint8Array(segment)));
}

async function verifyFirebaseIdToken(token, projectId) {
  const parts = token.split('.');
  if (parts.length !== 3) {
    throw new Error('Malformed JWT');
  }

  const header = decodeJwtJson(parts[0]);
  const claims = decodeJwtJson(parts[1]);
  if (header.alg !== 'RS256' || typeof header.kid !== 'string') {
    throw new Error('Unsupported JWT algorithm or missing kid');
  }

  const nowSec = Math.floor(Date.now() / 1000);
  if (claims.aud !== projectId) {
    throw new Error('Token audience mismatch');
  }
  if (claims.iss !== `https://securetoken.google.com/${projectId}`) {
    throw new Error('Token issuer mismatch');
  }
  if (typeof claims.sub !== 'string' || claims.sub.trim().length === 0) {
    throw new Error('Missing subject');
  }
  if (typeof claims.exp !== 'number' || claims.exp <= nowSec - 60) {
    throw new Error('Token expired');
  }
  if (typeof claims.iat !== 'number' || claims.iat > nowSec + 300) {
    throw new Error('Invalid issued-at time');
  }

  let keys = await getGoogleJwks();
  let jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk) {
    // Force refresh once in case Google just rotated keys.
    jwksCache.expiresAt = 0;
    keys = await getGoogleJwks();
    jwk = keys.find((k) => k.kid === header.kid);
  }
  if (!jwk) {
    throw new Error('Unknown signing key');
  }

  const cryptoKey = await crypto.subtle.importKey(
    'jwk',
    jwk,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['verify'],
  );

  const signingInput = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
  const signature = base64UrlToUint8Array(parts[2]);
  const valid = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    signature,
    signingInput,
  );
  if (!valid) {
    throw new Error('Invalid JWT signature');
  }

  return claims;
}
