import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { call, demoEnv } from './helpers.mjs';

test('Universal Links AASA route fails closed with 404 until APPLE_TEAM_ID is validly configured', async () => {
  for (const env of [
    {},
    demoEnv,
    { APP_ENV: 'staging', APPLE_TEAM_ID: '' },
    { APP_ENV: 'staging', APPLE_TEAM_ID: 'SHORT' },
    { APP_ENV: 'staging', APPLE_TEAM_ID: 'lowercase1' },
    { APP_ENV: 'staging', APPLE_TEAM_ID: 'REPLACE_ME' },
    { APP_ENV: 'production', APPLE_TEAM_ID: 'ABC1234567', APPLE_BUNDLE_ID: 'not a bundle' },
  ]) {
    const res = await call('/.well-known/apple-app-site-association', undefined, env);
    assert.equal(res.status, 404);
    assert.equal(res.body.error, 'not_found');
  }
  const wrongMethod = await call('/.well-known/apple-app-site-association', {}, { APPLE_TEAM_ID: 'ABC1234567' });
  assert.equal(wrongMethod.status, 405);
});

test('Universal Links AASA route serves Apple JSON with configured team and bundle IDs', async () => {
  const defaultBundle = await call('/.well-known/apple-app-site-association', undefined, {
    APP_ENV: 'staging',
    APPLE_TEAM_ID: 'ABC1234567',
  });
  assert.equal(defaultBundle.status, 200);
  assert.match(defaultBundle.headers.get('content-type') || '', /^application\/json/i);
  assert.deepEqual(defaultBundle.body.applinks.details[0].appIDs, ['ABC1234567.dev.along.prototype']);
  assert.deepEqual(defaultBundle.body.webcredentials.apps, ['ABC1234567.dev.along.prototype']);

  const customBundle = await call('/.well-known/apple-app-site-association', undefined, {
    APP_ENV: 'production',
    APPLE_TEAM_ID: 'XYZ9876543',
    APPLE_BUNDLE_ID: 'studio.propernoun.along',
  });
  assert.equal(customBundle.status, 200);
  assert.deepEqual(customBundle.body.applinks.details[0].appIDs, ['XYZ9876543.studio.propernoun.along']);
  assert.deepEqual(customBundle.body.webcredentials.apps, ['XYZ9876543.studio.propernoun.along']);
});

test('Tinybird datasource and pipes match Along non-sensitive schema without health or PII columns', () => {
  const base = new URL('../../apps/api/tinybird/', import.meta.url);
  const datasource = readFileSync(new URL('along_events.datasource', base), 'utf8');
  for (const col of ['`id` UUID', "`timestamp` DateTime64(3, 'UTC')", '`name` LowCardinality(String)', '`platform` LowCardinality(String)']) {
    assert.ok(datasource.includes(col), `missing column ${col}`);
  }
  const schemaSection = datasource.split('SCHEMA >')[1].split('ENGINE')[0];
  for (const prohibited of ['user_id', 'device_id', 'email', 'peptide', 'dose', 'weight', 'note', 'injection_site']) {
    assert.ok(!schemaSection.includes(prohibited), `prohibited column ${prohibited} found in datasource schema`);
  }
  const funnel = readFileSync(new URL('funnel_daily.pipe', base), 'utf8');
  const retention = readFileSync(new URL('retention_cohorts.pipe', base), 'utf8');
  const errors = readFileSync(new URL('errors_hourly.pipe', base), 'utf8');
  for (const milestone of ['app_opened', 'setup_completed', 'paywall_viewed', 'purchase_completed', 'first_log', 'week_two_return']) {
    assert.ok(funnel.includes(milestone), `funnel_daily.pipe missing ${milestone}`);
  }
  assert.ok(retention.includes('week_two_return') && retention.includes('cohort_week'));
  assert.ok(errors.includes("name = 'error'") && errors.includes("result = 'failure'"));
});
