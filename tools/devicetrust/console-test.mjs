import { chromium } from 'playwright';
import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';

const base = process.env.DEVICETRUST_TEST_HTTP || 'http://127.0.0.1:18083';
const browser = await chromium.launch({ channel: 'chrome', headless: true });
try {
  const context = await browser.newContext({ viewport: { width: 1440, height: 1100 } });
  const login = await context.request.post(base + '/auth/login', { data: {
    username: process.env.DEVICETRUST_BOOTSTRAP_USERNAME,
    password: process.env.DEVICETRUST_BOOTSTRAP_PASSWORD,
  } });
  assert.equal(login.status(), 200);
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(base + '/ui/devicetrust');
  await page.waitForFunction(() => document.querySelector('#tenant').options.length > 1);
  const tenant = 'aaaa-ui-' + Date.now();
  await page.locator('#new-tenant').fill(tenant);
  await page.locator('#new-name').fill('UI validation installation');
  await Promise.all([page.waitForResponse(r => r.url().endsWith('/installations') && r.request().method() === 'POST' && r.status() === 200), page.locator('#register button').click()]);
  await page.waitForFunction(value => [...document.querySelector('#tenant').options].some(o => o.value === value), tenant);
  await page.locator('#tenant').selectOption(tenant);
  await page.waitForFunction(() => document.querySelector('#version').textContent.includes('Published version: 0'));
  await page.waitForFunction(() => !document.querySelector('#rotate').disabled);
  await page.locator('#rotate').click();
  await page.waitForFunction(() => document.querySelector('#issued').textContent.length > 40);
  await page.locator('#hide-secret').click();
  assert.equal(await page.locator('#issued').textContent(), '');
  await page.locator('#add-check').click();
  await page.locator('[data-field="code"]').fill('FIREWALL');
  await page.locator('[data-field="remediation"]').fill('Turn on your device firewall, then check again.');
  await Promise.all([page.waitForResponse(r => r.url().endsWith('/policy') && r.request().method() === 'PUT' && r.status() === 200), page.locator('#policy > button').last().click()]);
  await page.waitForFunction(() => document.querySelector('#version').textContent.includes('Published version: 1'));
  const policy = await (await context.request.get(base + '/v1/admin/devicetrust/installations/' + tenant + '/policy')).json();
  assert.equal(policy.checks[0].code, 'FIREWALL');
  await page.locator('details').first().locator('summary').click();
  await page.locator('#preview-evidence').fill(JSON.stringify([{ code: 'FIREWALL', outcome: 'PASS' }]));
  await page.locator('#preview').click();
  await page.waitForFunction(() => document.querySelector('#preview-result').textContent.includes('COMPLIANT'));
  assert.deepEqual(errors, []);
  const output = path.resolve('docs/devicetrust/screenshots');
  await fs.mkdir(output, { recursive: true });
  await page.screenshot({ path: path.join(output, 'operator-desktop.png'), fullPage: true });
  await page.setViewportSize({ width: 390, height: 844 });
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
  await page.screenshot({ path: path.join(output, 'operator-mobile.png'), fullPage: true });
  await context.close();
  console.log('Operator console: registration, credential issuance/hide, policy publish, preview and responsive browser checks passed.');
} finally {
  await browser.close();
}
