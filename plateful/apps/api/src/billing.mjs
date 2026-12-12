import { APIError, isLocalDemo, json, object } from './http.mjs';
import { firebaseAuthConfigured, verifyFirebaseMember } from './auth.mjs';

const REPLAY_WINDOW_SECONDS = 300;
const MAX_WEBHOOK_BYTES = 65536;

function allowedProductIDs(env) {
  const raw = typeof env.BILLING_PRODUCT_IDS === 'string' ? env.BILLING_PRODUCT_IDS : '';
  return new Set(raw.split(',').map(item => item.trim()).filter(Boolean));
}

function entitlementName(env) {
  const raw = typeof env.BILLING_ENTITLEMENT_ID === 'string' ? env.BILLING_ENTITLEMENT_ID.trim() : '';
  return raw || 'along.membership';
}

export function billingWebhookConfigured(provider, env) {
  if (!['staging', 'production'].includes(env.APP_ENV)) return false;
  if (env.BILLING_WEBHOOKS_ENABLED !== 'true' || !env.DB) return false;
  if (allowedProductIDs(env).size === 0) return false;
  const secret = provider === 'superwall' ? env.SUPERWALL_WEBHOOK_SECRET : env.STRIPE_WEBHOOK_SECRET;
  return typeof secret === 'string' && secret.trim().length >= 16;
}

export function billingLiveConfigured(env) {
  return billingWebhookConfigured('superwall', env) || billingWebhookConfigured('stripe', env);
}

export function liveEntitlementsConfigured(env) {
  return Boolean(firebaseAuthConfigured(env) && env.DB && env.BILLING_WEBHOOKS_ENABLED === 'true');
}

function timingSafeEqual(a, b) {
  if (!(a instanceof Uint8Array) || !(b instanceof Uint8Array) || a.length !== b.length || a.length === 0) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a[i] ^ b[i];
  return diff === 0;
}

function fromBase64(value) {
  const padded = value.replace(/-/g, '+').replace(/_/g, '/');
  const normalized = padded.padEnd(Math.ceil(padded.length / 4) * 4, '=');
  const binary = atob(normalized);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) out[i] = binary.charCodeAt(i);
  return out;
}

function fromHex(value) {
  if (typeof value !== 'string' || value.length === 0 || value.length % 2 !== 0 || !/^[0-9a-f]+$/i.test(value)) {
    return null;
  }
  const out = new Uint8Array(value.length / 2);
  for (let i = 0; i < out.length; i += 1) {
    out[i] = parseInt(value.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

async function hmacSha256(keyBytes, message) {
  const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(message));
  return new Uint8Array(sig);
}

async function readRawWebhookBody(request) {
  if (!/^application\/json(?:\s*;|$)/i.test(request.headers.get('content-type') || '')) {
    throw new APIError(415, 'json_required', 'Send application/json.');
  }
  if (Number(request.headers.get('content-length')) > MAX_WEBHOOK_BYTES) {
    throw new APIError(413, 'body_too_large', 'The request is too large.');
  }
  if (!request.body) throw new APIError(400, 'invalid_json', 'Send a JSON object.');
  const reader = request.body.getReader();
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let bytes = 0;
  let text = '';
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      bytes += value.byteLength;
      if (bytes > MAX_WEBHOOK_BYTES) {
        await reader.cancel();
        throw new APIError(413, 'body_too_large', 'The request is too large.');
      }
      text += decoder.decode(value, { stream: true });
    }
    text += decoder.decode();
    return text;
  } catch (error) {
    if (error instanceof APIError) throw error;
    throw new APIError(400, 'invalid_json', 'Send a valid UTF-8 JSON object.');
  } finally {
    reader.releaseLock();
  }
}

async function verifySuperwallSignature(request, rawBody, secret, nowSeconds) {
  const id = (request.headers.get('svix-id') ?? request.headers.get('webhook-id') ?? '').trim();
  const tsHeader = (request.headers.get('svix-timestamp') ?? request.headers.get('webhook-timestamp') ?? '').trim();
  const sigHeader = (request.headers.get('svix-signature') ?? request.headers.get('webhook-signature') ?? '').trim();
  if (!id || !/^\d{9,12}$/.test(tsHeader) || !sigHeader) {
    throw new APIError(401, 'invalid_signature', 'Webhook signature verification failed.');
  }
  const timestamp = Number(tsHeader);
  if (!Number.isSafeInteger(timestamp) || Math.abs(nowSeconds - timestamp) > REPLAY_WINDOW_SECONDS) {
    throw new APIError(401, 'invalid_signature', 'Webhook timestamp is outside the allowed window.');
  }
  const trimmedSecret = secret.trim();
  let keyBytes;
  try {
    keyBytes = trimmedSecret.startsWith('whsec_')
      ? fromBase64(trimmedSecret.slice('whsec_'.length))
      : new TextEncoder().encode(trimmedSecret);
  } catch {
    throw new APIError(503, 'billing_not_configured', 'Purchase verification is not configured.');
  }
  const expected = await hmacSha256(keyBytes, `${id}.${tsHeader}.${rawBody}`);
  const candidates = sigHeader.split(/\s+/).filter(Boolean);
  let matched = false;
  for (const part of candidates) {
    const [version, b64] = part.split(',');
    if (version !== 'v1' || !b64) continue;
    try {
      if (timingSafeEqual(expected, fromBase64(b64))) {
        matched = true;
        break;
      }
    } catch {
      continue;
    }
  }
  if (!matched) throw new APIError(401, 'invalid_signature', 'Webhook signature verification failed.');
  return id;
}

async function verifyStripeSignature(request, rawBody, secret, nowSeconds) {
  const header = (request.headers.get('stripe-signature') ?? '').trim();
  if (!header) throw new APIError(401, 'invalid_signature', 'Webhook signature verification failed.');
  const pairs = header.split(',').map(part => part.trim().split('='));
  const tsEntry = pairs.find(([k]) => k === 't')?.[1];
  const v1Sigs = pairs.filter(([k, v]) => k === 'v1' && v).map(([, v]) => v);
  if (!tsEntry || !/^\d{9,12}$/.test(tsEntry) || v1Sigs.length === 0) {
    throw new APIError(401, 'invalid_signature', 'Webhook signature verification failed.');
  }
  const timestamp = Number(tsEntry);
  if (!Number.isSafeInteger(timestamp) || Math.abs(nowSeconds - timestamp) > REPLAY_WINDOW_SECONDS) {
    throw new APIError(401, 'invalid_signature', 'Webhook timestamp is outside the allowed window.');
  }
  const expected = await hmacSha256(new TextEncoder().encode(secret.trim()), `${tsEntry}.${rawBody}`);
  const matched = v1Sigs.some(hex => {
    const candidate = fromHex(hex);
    return candidate !== null && timingSafeEqual(expected, candidate);
  });
  if (!matched) throw new APIError(401, 'invalid_signature', 'Webhook signature verification failed.');
}

function parseSuperwallEvent(payload, headerEventId, allowed) {
  const type = typeof payload.type === 'string' ? payload.type : (typeof payload.data?.name === 'string' ? payload.data.name : '');
  const data = object(payload.data) ? payload.data : {};
  const eventId = headerEventId || (typeof data.id === 'string' ? data.id.trim() : '');
  const userId = [data.appUserId, data.originalAppUserId, data.userId]
    .find(value => typeof value === 'string' && value.trim().length > 0)?.trim() ?? '';
  const productId = typeof data.productId === 'string' ? data.productId.trim() : '';
  const originalTransactionId = typeof data.originalTransactionId === 'string' ? data.originalTransactionId.trim() : null;
  const expirationMs = Number(data.expirationAtMs ?? data.expirationAt ?? 0);
  const currentPeriodEnd = Number.isFinite(expirationMs) && expirationMs > 0
    ? Math.floor(expirationMs > 1e12 ? expirationMs / 1000 : expirationMs)
    : null;

  let status = null;
  if (['initial_purchase', 'renewal', 'uncancellation', 'non_renewing_purchase'].includes(type)) {
    status = 'active';
  } else if (['expiration', 'billing_issue', 'subscription_paused'].includes(type)) {
    status = 'expired';
  } else if (['refund', 'revocation'].includes(type)) {
    status = 'revoked';
  }

  if (!eventId) throw new APIError(400, 'invalid_webhook', 'Missing webhook event ID.');
  if (!status || !userId || !allowed.has(productId)) {
    return { eventId, actionable: false };
  }
  return { eventId, actionable: true, userId, productId, status, currentPeriodEnd, originalTransactionId };
}

function parseStripeEvent(payload, allowed) {
  const eventId = typeof payload.id === 'string' ? payload.id.trim() : '';
  const type = typeof payload.type === 'string' ? payload.type : '';
  const obj = object(payload.data?.object) ? payload.data.object : {};
  if (!eventId) throw new APIError(400, 'invalid_webhook', 'Missing webhook event ID.');

  const metadata = object(obj.metadata) ? obj.metadata : {};
  const userId = [metadata.user_id, metadata.app_user_id, obj.client_reference_id]
    .find(value => typeof value === 'string' && value.trim().length > 0)?.trim() ?? '';
  const itemPrice = obj.items?.data?.[0]?.price;
  const productId = [metadata.product_id, itemPrice?.lookup_key, itemPrice?.id, itemPrice?.product]
    .find(value => typeof value === 'string' && allowed.has(value.trim()))?.trim() ?? '';
  const rawPeriodEnd = Number(obj.current_period_end ?? 0);
  const currentPeriodEnd = Number.isFinite(rawPeriodEnd) && rawPeriodEnd > 0 ? Math.floor(rawPeriodEnd) : null;
  const originalTransactionId = typeof obj.id === 'string' ? obj.id : null;

  let status = null;
  if (type === 'customer.subscription.created' || type === 'customer.subscription.updated') {
    if (obj.status === 'active') status = 'active';
    else if (['past_due', 'canceled', 'unpaid', 'incomplete_expired', 'paused'].includes(obj.status)) status = 'expired';
  } else if (type === 'customer.subscription.deleted') {
    status = 'expired';
  } else if (type === 'charge.refunded') {
    status = 'revoked';
  }

  if (!status || !userId || !productId) {
    return { eventId, actionable: false };
  }
  return { eventId, actionable: true, userId, productId, status, currentPeriodEnd, originalTransactionId };
}

export async function entitlements(request, env, send = fetch, nowSeconds = Math.floor(Date.now() / 1000)) {
  if (isLocalDemo(request, env)) {
    return json({
      mode: 'demo', userID: 'local-demo',
      entitlements: [], canUseDemo: true, hasPaidAccess: false,
      notice: 'The local journal preview is available. No trial, subscription or purchase is active.',
    });
  }
  if (!liveEntitlementsConfigured(env)) {
    throw new APIError(503, 'live_not_configured', 'Live accounts and journal sync are not configured.');
  }
  const uid = await verifyFirebaseMember(request, env, send);
  const rows = await env.DB.prepare(
    'SELECT entitlement, source, product_id, status, current_period_end FROM entitlements WHERE user_id = ?',
  ).bind(uid).all();
  const active = (rows.results || []).filter(row =>
    row.status === 'active' && (row.current_period_end == null || Number(row.current_period_end) > nowSeconds),
  );
  return json({
    mode: env.APP_ENV,
    userID: uid,
    entitlements: active.map(row => ({
      id: row.entitlement,
      source: row.source,
      productID: row.product_id,
      status: row.status,
      currentPeriodEnd: row.current_period_end,
    })),
    hasPaidAccess: active.length > 0,
  });
}

export async function billingWebhook(provider, request, env, nowSeconds = Math.floor(Date.now() / 1000)) {
  if (!['superwall', 'stripe'].includes(provider) || !billingWebhookConfigured(provider, env)) {
    throw new APIError(503, 'billing_not_configured', 'Purchase verification is not configured.');
  }
  const rawBody = await readRawWebhookBody(request);
  const headerEventId = provider === 'superwall'
    ? await verifySuperwallSignature(request, rawBody, env.SUPERWALL_WEBHOOK_SECRET, nowSeconds)
    : (await verifyStripeSignature(request, rawBody, env.STRIPE_WEBHOOK_SECRET, nowSeconds), '');

  let payload;
  try {
    payload = JSON.parse(rawBody);
    if (!object(payload)) throw new Error('Object required');
  } catch {
    throw new APIError(400, 'invalid_json', 'Send a valid JSON object.');
  }

  const allowed = allowedProductIDs(env);
  const parsed = provider === 'superwall'
    ? parseSuperwallEvent(payload, headerEventId, allowed)
    : parseStripeEvent(payload, allowed);

  const dedupe = await env.DB.prepare(
    'INSERT INTO billing_events (source, event_id, processed_at) VALUES (?, ?, ?) ON CONFLICT(source, event_id) DO NOTHING RETURNING event_id',
  ).bind(provider, parsed.eventId, nowSeconds).first();
  if (!dedupe) {
    return json({ received: true, duplicate: true, processed: false }, 200);
  }

  if (!parsed.actionable) {
    return json({ received: true, duplicate: false, processed: false }, 200);
  }

  const written = await env.DB.prepare(`INSERT INTO entitlements
      (user_id, entitlement, source, product_id, status, current_period_end, original_transaction_id, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(user_id, entitlement) DO UPDATE SET
      source = excluded.source,
      product_id = excluded.product_id,
      status = excluded.status,
      current_period_end = excluded.current_period_end,
      original_transaction_id = excluded.original_transaction_id,
      updated_at = excluded.updated_at`)
    .bind(
      parsed.userId,
      entitlementName(env),
      provider,
      parsed.productId,
      parsed.status,
      parsed.currentPeriodEnd,
      parsed.originalTransactionId,
      nowSeconds,
    ).run();
  if (written.success !== true) throw new Error('Entitlement update failed');

  return json({ received: true, duplicate: false, processed: true }, 200);
}
