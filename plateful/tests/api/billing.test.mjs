import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { billingWebhook, entitlements } from '../../apps/api/src/billing.mjs';
import { localDB } from './helpers.mjs';

const NOW = 1_765_000_000;
const PROJECT = 'along-billing-fixture';
const SUPERWALL_SECRET_RAW = Buffer.from('superwall-test-signing-key-32bytes');
const SUPERWALL_SECRET = 'whsec_' + SUPERWALL_SECRET_RAW.toString('base64');
const STRIPE_SECRET = 'whsec_stripe_test_signing_secret_12345';

function billingEnv(DB) {
  return {
    APP_ENV: 'staging',
    BILLING_WEBHOOKS_ENABLED: 'true',
    BILLING_ENTITLEMENT_ID: 'along.membership',
    BILLING_PRODUCT_IDS: 'dev.along.membership.annual,dev.along.membership.monthly',
    SUPERWALL_WEBHOOK_SECRET: SUPERWALL_SECRET,
    STRIPE_WEBHOOK_SECRET: STRIPE_SECRET,
    FIREBASE_PROJECT_ID: PROJECT,
    FIREBASE_WEB_API_KEY: 'fixture-key',
    DB,
  };
}

function signSuperwall(id, ts, rawBody) {
  const sig = createHmac('sha256', SUPERWALL_SECRET_RAW).update(`${id}.${ts}.${rawBody}`).digest('base64');
  return {
    'content-type': 'application/json',
    'svix-id': id,
    'svix-timestamp': String(ts),
    'svix-signature': `v1,${sig}`,
  };
}

function signStripe(ts, rawBody) {
  const sig = createHmac('sha256', STRIPE_SECRET).update(`${ts}.${rawBody}`).digest('hex');
  return {
    'content-type': 'application/json',
    'stripe-signature': `t=${ts},v1=${sig}`,
  };
}

function makeFirebaseToken(uid) {
  const claims = { iss: `https://securetoken.google.com/${PROJECT}`, aud: PROJECT, sub: uid };
  return 'h.' + Buffer.from(JSON.stringify(claims), 'utf8').toString('base64url') + '.sig';
}

test('Superwall webhook verifies Svix signature, dedupes replays, updates entitlements, and revokes on refund', async t => {
  const db = localDB();
  t.after(() => db.close());
  const env = billingEnv(db);

  const purchaseBody = JSON.stringify({
    type: 'initial_purchase',
    data: {
      id: 'evt_sw_1',
      appUserId: 'uid_member_1',
      productId: 'dev.along.membership.annual',
      originalTransactionId: 'orig_tx_100',
      expirationAtMs: (NOW + 86_400) * 1000,
    },
  });

  // Invalid signature must fail with 401 and never touch DB.
  await assert.rejects(
    billingWebhook('superwall', new Request('https://api.example.com/webhooks/superwall', {
      method: 'POST',
      headers: { ...signSuperwall('msg_1', NOW, purchaseBody), 'svix-signature': 'v1,invalid==' },
      body: purchaseBody,
    }), env, NOW),
    { status: 401, code: 'invalid_signature' },
  );
  assert.equal(db.calls.length, 0);

  // Stale timestamp (>5 min) must fail with 401.
  await assert.rejects(
    billingWebhook('superwall', new Request('https://api.example.com/webhooks/superwall', {
      method: 'POST',
      headers: signSuperwall('msg_1', NOW - 600, purchaseBody),
      body: purchaseBody,
    }), env, NOW),
    { status: 401, code: 'invalid_signature' },
  );

  // Valid signed purchase activates entitlement.
  const first = await billingWebhook('superwall', new Request('https://api.example.com/webhooks/superwall', {
    method: 'POST',
    headers: signSuperwall('msg_1', NOW, purchaseBody),
    body: purchaseBody,
  }), env, NOW);
  assert.equal(first.status, 200);
  assert.deepEqual(await first.json(), { received: true, duplicate: false, processed: true });

  // Duplicate event ID is atomically ignored.
  const replay = await billingWebhook('superwall', new Request('https://api.example.com/webhooks/superwall', {
    method: 'POST',
    headers: signSuperwall('msg_1', NOW, purchaseBody),
    body: purchaseBody,
  }), env, NOW);
  assert.deepEqual(await replay.json(), { received: true, duplicate: true, processed: false });

  // Live /me/entitlements returns active access for authenticated Firebase member.
  const token = makeFirebaseToken('uid_member_1');
  const authFetch = async () => Response.json({ users: [{ localId: 'uid_member_1' }] });
  const me = await entitlements(
    new Request('https://api.example.com/me/entitlements', { headers: { authorization: `Bearer ${token}` } }),
    env,
    authFetch,
    NOW,
  );
  const meBody = await me.json();
  assert.equal(me.status, 200);
  assert.equal(meBody.hasPaidAccess, true);
  assert.equal(meBody.entitlements.length, 1);
  assert.equal(meBody.entitlements[0].productID, 'dev.along.membership.annual');

  // Unrecognized product ID is ignored cleanly without granting access.
  const rogueBody = JSON.stringify({
    type: 'initial_purchase',
    data: { id: 'evt_rogue', appUserId: 'uid_other', productId: 'rogue.product', expirationAtMs: (NOW + 86_400) * 1000 },
  });
  const rogue = await billingWebhook('superwall', new Request('https://api.example.com/webhooks/superwall', {
    method: 'POST',
    headers: signSuperwall('msg_rogue', NOW, rogueBody),
    body: rogueBody,
  }), env, NOW);
  assert.deepEqual(await rogue.json(), { received: true, duplicate: false, processed: false });
  assert.equal(db.sqlite.prepare('SELECT count(*) AS count FROM entitlements WHERE user_id = ?').get('uid_other').count, 0);

  // Refund revokes active entitlement immediately.
  const refundBody = JSON.stringify({
    type: 'refund',
    data: { id: 'evt_sw_2', appUserId: 'uid_member_1', productId: 'dev.along.membership.annual' },
  });
  const revoked = await billingWebhook('superwall', new Request('https://api.example.com/webhooks/superwall', {
    method: 'POST',
    headers: signSuperwall('msg_2', NOW, refundBody),
    body: refundBody,
  }), env, NOW);
  assert.deepEqual(await revoked.json(), { received: true, duplicate: false, processed: true });

  const afterRefund = await entitlements(
    new Request('https://api.example.com/me/entitlements', { headers: { authorization: `Bearer ${token}` } }),
    env,
    authFetch,
    NOW,
  );
  assert.equal((await afterRefund.json()).hasPaidAccess, false);
});

test('Stripe webhook verifies HMAC-SHA256 signature and updates entitlements in D1', async t => {
  const db = localDB();
  t.after(() => db.close());
  const env = billingEnv(db);

  const createdBody = JSON.stringify({
    id: 'evt_stripe_1',
    type: 'customer.subscription.created',
    data: {
      object: {
        id: 'sub_123',
        status: 'active',
        current_period_end: NOW + 86_400,
        metadata: { user_id: 'uid_stripe_1', product_id: 'dev.along.membership.monthly' },
      },
    },
  });

  await assert.rejects(
    billingWebhook('stripe', new Request('https://api.example.com/webhooks/stripe', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'stripe-signature': `t=${NOW},v1=${'00'.repeat(32)}` },
      body: createdBody,
    }), env, NOW),
    { status: 401, code: 'invalid_signature' },
  );
  assert.equal(db.calls.length, 0);

  const created = await billingWebhook('stripe', new Request('https://api.example.com/webhooks/stripe', {
    method: 'POST',
    headers: signStripe(NOW, createdBody),
    body: createdBody,
  }), env, NOW);
  assert.deepEqual(await created.json(), { received: true, duplicate: false, processed: true });

  const row = db.sqlite.prepare('SELECT * FROM entitlements WHERE user_id = ?').get('uid_stripe_1');
  assert.equal(row.status, 'active');
  assert.equal(row.source, 'stripe');
  assert.equal(row.product_id, 'dev.along.membership.monthly');

  const deletedBody = JSON.stringify({
    id: 'evt_stripe_2',
    type: 'customer.subscription.deleted',
    data: {
      object: {
        id: 'sub_123',
        status: 'canceled',
        current_period_end: NOW - 10,
        metadata: { user_id: 'uid_stripe_1', product_id: 'dev.along.membership.monthly' },
      },
    },
  });
  const deleted = await billingWebhook('stripe', new Request('https://api.example.com/webhooks/stripe', {
    method: 'POST',
    headers: signStripe(NOW, deletedBody),
    body: deletedBody,
  }), env, NOW);
  assert.deepEqual(await deleted.json(), { received: true, duplicate: false, processed: true });
  assert.equal(db.sqlite.prepare('SELECT status FROM entitlements WHERE user_id = ?').get('uid_stripe_1').status, 'expired');
});
