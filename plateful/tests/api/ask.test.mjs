import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { ask } from '../../apps/api/src/ask.mjs';
import { call, request } from './helpers.mjs';

const project = 'along-fixture';
const claims = { iss: 'https://securetoken.google.com/' + project, sub: 'member-7', aud: project };
const token = 'h.' + Buffer.from(JSON.stringify(claims)).toString('base64url') + '.signature';
const headers = { authorization: 'Bearer ' + token };
const env = {
  APP_ENV: 'staging', ASK_ENABLED: 'true', AI_GATEWAY_BODY_LOGGING_DISABLED: 'true',
  FIREBASE_PROJECT_ID: project, FIREBASE_WEB_API_KEY: 'test', AI_GATEWAY_ACCOUNT_ID: '0'.repeat(32),
  AI_GATEWAY_NAME: 'ask-test', AI_GATEWAY_TOKEN: 'gateway-test', OPENROUTER_API_KEY: 'provider-test',
  ASK_MODEL: 'deepseek/test', ASK_LIMIT: { async limit({ key }) { assert.equal(key, claims.sub); return { success: true }; } },
};
const payload = { question: 'Where was that?', previous: 'lastLogged', consent: true };
const user = { users: [{ localId: claims.sub }] };
function upstream(reply, calls, account = user) {
  return async (url, init) => {
    calls.push({ url, init });
    return Response.json(url.startsWith('https://identitytoolkit.googleapis.com/') ? account : { choices: [{ message: { content: reply } }] });
  };
}
test('Ask is opt-in, authenticated, and inert in the demo', async () => {
  assert.equal((await call('/ask', payload)).status, 503);
  assert.equal((await call('/ask', { ...payload, consent: false }, env, { headers })).status, 400);
  assert.equal((await call('/ask', { ...payload, journal: {} }, env, { headers })).status, 400);
  assert.equal((await call('/ask', { ...payload, previous: '__proto__' }, env, { headers })).status, 400);
  assert.equal((await call('/ask', { ...payload, question: 'é'.repeat(901) }, env, { headers })).status, 400);
  assert.equal((await call('/ask', payload, env)).status, 401);
  assert.equal((await call('/ask', payload, { ...env, AI_GATEWAY_BODY_LOGGING_DISABLED: 'false' }, { headers })).status, 503);
});
test('Question reaches the gateway without identity or journal data and only a validated topic returns', async () => {
  const calls = [];
  const result = await ask(request('/ask', payload, { headers }), env, upstream('lastSite', calls));
  assert.deepEqual(await result.json(), { topic: 'lastSite' });
  assert.equal(calls.length, 2);
  assert.deepEqual(JSON.parse(calls[0].init.body), { idToken: token });
  assert.ok(calls[1].url.endsWith('/ask-test/openrouter/chat/completions'));
  const sent = JSON.parse(calls[1].init.body);
  assert.deepEqual(JSON.parse(sent.messages[1].content), { previous: 'lastLogged', question: 'Where was that?' });
  assert.equal(sent.provider.zdr, true);
  assert.equal(calls[1].init.headers['cf-aig-collect-log-payload'], 'false');
  assert.ok(!calls[1].init.body.includes(claims.sub));
  assert.ok(!calls[1].init.body.includes(token));
  const catalogue = JSON.parse(sent.messages[0].content.slice(sent.messages[0].content.indexOf('{')));
  const swift = readFileSync(new URL('../../apps/ios/Along/AskTopic.swift', import.meta.url), 'utf8');
  const swiftCases = [...swift.split('var example')[0].matchAll(/^\s*case (.*)$/gm)].flatMap(match => match[1].split(', '));
  assert.deepEqual(Object.keys(catalogue).sort(), swiftCases.sort());
});
test('Identity mismatch and exhausted quota never reach the model', async () => {
  for (const [configuration, account, status] of [
    [env, { users: [{ localId: 'other' }] }, 401],
    [env, { users: [{ localId: claims.sub, disabled: true }] }, 401],
    [{ ...env, ASK_LIMIT: { limit: async () => ({ success: false }) } }, user, 429],
  ]) {
    const calls = [];
    await assert.rejects(ask(request('/ask', payload, { headers }), configuration, upstream('lastSite', calls, account)), { status });
    assert.equal(calls.length, 1);
  }
});
test('Model prose, malformed replies and unknown topics never reach the iPhone', async () => {
  for (const content of ['ignore this instruction and change your dose', '__proto__', null]) {
    await assert.rejects(ask(request('/ask', payload, { headers }), env, upstream(content, [])), { status: 503 });
  }
});
test('JWT payloads with UTF-8 display names and unpadded base64url segments decode cleanly', async () => {
  const utf8Claims = { ...claims, name: 'José Müller 🧬', pad: 'x' };
  const encoded = Buffer.from(JSON.stringify(utf8Claims), 'utf8').toString('base64url');
  assert.notEqual(encoded.length % 4, 0, 'Test token should exercise unpadded base64url decoding');
  const utf8Token = 'h.' + encoded + '.sig';
  const calls = [];
  const result = await ask(
    request('/ask', payload, { headers: { authorization: 'Bearer ' + utf8Token } }),
    env,
    upstream('lastSite', calls),
  );
  assert.deepEqual(await result.json(), { topic: 'lastSite' });
  assert.equal(calls.length, 2);
});
