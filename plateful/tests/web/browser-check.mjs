import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

// Use an already installed Playwright module; this script installs nothing.
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');
const base = process.env.WEB_PREVIEW_URL || 'http://127.0.0.1:5173';
const output = fileURLToPath(new URL('../../apps/web/qa/', import.meta.url));
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome', headless: true });
const errors = [];
const external = [];
try {
  const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, deviceScaleFactor: 1 });
  page.on('pageerror', error => errors.push(error.message));
  page.on('request', request => {
    if (!request.url().startsWith(base) && !request.url().startsWith('data:')) external.push(request.url());
  });
  await page.goto(base, { waitUntil: 'networkidle' });
  assert.match(await page.title(), /Along/);
  assert.equal(await page.getByRole('button', { name: 'Signups opening soon' }).isDisabled(), true);
  assert.equal(await page.locator('input[type="email"]').count(), 0);
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
  await page.screenshot({ path: `${output}desktop.png`, fullPage: true });

  for (const route of ['/privacy', '/terms', '/eula', '/support']) {
    await page.goto(`${base}${route}`, { waitUntil: 'networkidle' });
    assert.equal(await page.locator('.legal-card h1').count(), 1);
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
  }

  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(`${base}/?demo=1`, { waitUntil: 'networkidle' });
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
  await page.screenshot({ path: `${output}phone-today.png`, fullPage: true });
  assert.equal(await page.getByRole('button', { name: 'Save to preview' }).isDisabled(), true);
  await page.getByLabel(/Compound name/).fill('BPC-157');
  await page.getByLabel(/Amount/).fill('250 mcg');
  await page.getByLabel(/Injection site/).selectOption('Abdomen (left)');
  await page.getByLabel(/Note/).fill('Recorded in local preview.');
  await page.getByRole('button', { name: 'Save to preview' }).click();
  assert.equal(await page.locator('.journal-entry').count(), 1);
  assert.match(await page.locator('.journal-entry').innerText(), /BPC-157/);
  assert.match(await page.locator('.journal-entry').innerText(), /Abdomen \(left\)/);
  await page.screenshot({ path: `${output}phone-history.png`, fullPage: true });
  await page.getByRole('button', { name: 'Reset preview', exact: true }).click();
  await page.getByRole('button', { name: 'Clear entries', exact: true }).click();
  await page.getByRole('button', { name: 'History', exact: true }).click();
  assert.equal(await page.locator('.journal-entry').count(), 0);
  assert.equal(await page.evaluate(() => localStorage.length + sessionStorage.length), 0);
  assert.deepEqual(errors, []);
  assert.deepEqual(external, []);
  console.log('PASS: desktop/mobile Daybook landing, legal routes, local protocol preview, reset, no storage, no external requests, disabled waitlist.');
} finally {
  await browser.close();
}
