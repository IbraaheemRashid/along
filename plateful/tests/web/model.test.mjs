import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createDoseLog,
  injectionSites,
  samplePreviewSlots,
  saveDoseLog,
  summarizeProtocol,
  todayKey,
} from '../../apps/web/src/model.mjs';
import { joinWaitlist, waitlistConfiguration } from '../../apps/web/src/waitlist.mjs';
import { LEGAL_ROUTES, resolveRoute, routePath, routeTitle } from '../../apps/web/src/routes.mjs';
import { legalDocuments } from '../../apps/web/src/legalContent.mjs';

const valid = {
  date: '2026-11-01',
  peptide: 'BPC-157',
  amount: '250 mcg',
  status: 'taken',
  site: 'Abdomen (left)',
  note: '',
};

test('dose log validates user-entered fields and calendar date without inventing doses', () => {
  assert.throws(() => createDoseLog({ ...valid, date: '2026-02-30' }));
  assert.throws(() => createDoseLog({ ...valid, peptide: '   ' }));
  assert.throws(() => createDoseLog({ ...valid, peptide: 'x'.repeat(61) }));
  assert.throws(() => createDoseLog({ ...valid, amount: 'x'.repeat(41) }));
  assert.throws(() => createDoseLog({ ...valid, status: 'missed' }));
  assert.throws(() => createDoseLog({ ...valid, site: 'Unknown site' }));
  assert.throws(() => createDoseLog({ ...valid, note: 'x'.repeat(501) }));
  assert.equal(createDoseLog({ ...valid, note: 'x'.repeat(500) }).note.length, 500);

  const blankAmount = createDoseLog({ ...valid, amount: '', site: '', note: '  Morning entry  ' });
  assert.equal(blankAmount.amount, '');
  assert.equal(blankAmount.site, '');
  assert.equal(blankAmount.note, 'Morning entry');
  assert.equal(blankAmount.sample, false);
  assert.ok(injectionSites.includes('Abdomen (left)'));
});

test('editing an entry replaces it by ID without inflating counts', () => {
  const original = createDoseLog({ ...valid, id: 'entry-1' });
  const updated = createDoseLog({ ...valid, id: 'entry-1', status: 'skipped' });
  const prior = createDoseLog({ ...valid, id: 'entry-0', date: '2026-10-31' });
  const entries = saveDoseLog([original, prior], updated);
  assert.equal(entries.length, 2);
  assert.equal(entries[0].status, 'skipped');
  assert.equal(entries[1].date, '2026-10-31');
});

test('protocol summary counts only personal entries and never includes sample rows', () => {
  assert.deepEqual(summarizeProtocol(samplePreviewSlots, '2026-11-01'), {
    totalPersonalLogs: 0,
    takenToday: 0,
    skippedToday: 0,
    sitesRecorded: 0,
  });
  const taken = createDoseLog({ ...valid, id: 'a' });
  const skipped = createDoseLog({ ...valid, id: 'b', status: 'skipped', site: '' });
  assert.deepEqual(summarizeProtocol([...samplePreviewSlots, taken, skipped], '2026-11-01'), {
    totalPersonalLogs: 2,
    takenToday: 1,
    skippedToday: 1,
    sitesRecorded: 1,
  });
});

test('day key uses the local calendar', () => {
  assert.equal(todayKey(new Date(2026, 0, 2, 23, 59)), '2026-01-02');
});

test('waitlist fails closed and cannot report an unaccepted email as joined', async () => {
  let requests = 0;
  const fetcher = async () => {
    requests++;
    return { ok: true, json: async () => ({ accepted: false }) };
  };
  assert.equal(waitlistConfiguration({ VITE_WAITLIST_ENABLED: 'true' }).enabled, false);
  await assert.rejects(
    joinWaitlist({
      config: waitlistConfiguration({}),
      email: 'person@example.com',
      consent: true,
      token: 'test',
      fetcher,
    }),
    /preview/
  );
  assert.equal(requests, 0);
  await assert.rejects(
    joinWaitlist({
      config: { enabled: true, api: 'https://example.com' },
      email: 'person@example.com',
      consent: true,
      token: 'test',
      fetcher,
    }),
    /could not save/
  );
  assert.equal(requests, 1);
});

test('legal and support routes resolve via both path and hash routing and disclose App Store terms', () => {
  assert.equal(resolveRoute('/', ''), 'home');
  assert.equal(resolveRoute('/unknown', ''), 'home');
  assert.equal(resolveRoute('/', '#how-it-works'), 'home');
  for (const route of LEGAL_ROUTES) {
    assert.equal(resolveRoute(`/${route}`, ''), route);
    assert.equal(resolveRoute(`/${route}/`, ''), route);
    assert.equal(resolveRoute('/', `#/${route}`), route);
    assert.equal(resolveRoute('/', `#${route}`), route);
    assert.equal(routePath(route), `/${route}`);
    assert.match(routeTitle(route), /Along/);
    assert.ok(legalDocuments[route]?.sections?.length >= 4);
  }
  assert.equal(resolveRoute('/legal/privacy', ''), 'privacy');
  assert.equal(resolveRoute('/legal/terms', ''), 'terms');
  assert.equal(resolveRoute('/legal/eula', ''), 'eula');
  assert.equal(resolveRoute('/along/privacy', '', '/along/'), 'privacy');
  assert.equal(resolveRoute('/along/terms/', '', '/along/'), 'terms');
  assert.equal(resolveRoute('/along/legal/eula', '', '/along/'), 'eula');
  assert.equal(routePath('privacy', '/along/'), '/along/privacy');
  assert.equal(routePath('home', '/along/'), '/along/');

  const termsText = JSON.stringify(legalDocuments.terms).toLowerCase();
  assert.ok(termsText.includes('free to use with one active peptide') && termsText.includes('not medical advice'));
  assert.ok(termsText.includes('7-day free trial') && termsText.includes('paused, never deleted'));
  assert.ok(termsText.includes('never deducts from a vial'));
  const eulaText = JSON.stringify(legalDocuments.eula).toLowerCase();
  assert.ok(eulaText.includes('third-party beneficiar'));
  const privacyText = JSON.stringify(legalDocuments.privacy).toLowerCase();
  assert.ok(privacyText.includes('never includes peptide names') && privacyText.includes('delete your account'));
});
