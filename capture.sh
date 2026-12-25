#!/usr/bin/env bash
set -euo pipefail
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR for capture evidence}"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p node --input-type=module - "$CAPTURE_URL" "$CAPTURE_DIR" <<'NODE'
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const url = process.argv[2];
const output = process.argv[3];
const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const require = createRequire(join(runtime, 'package.json'));
const { chromium } = require('playwright');
const config = JSON.parse(readFileSync(join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'), 'utf8'));
if (process.platform === 'linux') process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim();
const fail = (message, code) => Object.assign(new Error(message), { exitCode: code });
let browser;
const runtimeFailures = [];
try {
  try { browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 }); }
  catch (error) { throw fail(`Browser launch failed: ${error.message}`, 75); }
  for (const [name, width, height] of [['desktop', 1280, 800], ['mobile', 390, 844]]) {
    let page;
    try { page = await browser.newPage({ viewport: { width, height }, isMobile: name === 'mobile', hasTouch: name === 'mobile' }); }
    catch (error) { throw fail(`Could not create ${name} page: ${error.message}`, 75); }
    const pageErrors = [];
    page.on('pageerror', error => pageErrors.push(error.message));
    let response;
    try { response = await page.goto(url, { waitUntil: 'load', timeout: 45000 }); }
    catch (error) { await page.close().catch(() => {}); throw fail(`Temporary navigation failure for ${name}: ${error.message}`, 75); }
    if (!response?.ok()) {
      const status = response?.status();
      await page.close().catch(() => {});
      throw fail(`Preview returned HTTP ${status ?? 'no response'} for ${name}`, !status || [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1);
    }
    try {
      await page.locator('body').waitFor({ state: 'visible', timeout: 15000 });
      await page.waitForFunction(() => document.readyState === 'complete' && document.body && document.body.innerText.trim().length > 0, { timeout: 15000 });
      await page.getByText('STRIKE', { exact: false }).first().waitFor({ state: 'visible', timeout: 15000 });
      await page.waitForTimeout(1200);
      await page.screenshot({ path: join(output, `final-${name}.png`), timeout: 30000 });
    } catch (error) {
      await page.close().catch(() => {});
      throw fail(`Rendered content check failed for ${name}: ${error.message}`, 1);
    }
    if (pageErrors.length) runtimeFailures.push(`${name}: ${pageErrors.join('; ')}`);
    await page.close();
    console.log(`Captured ${name} at ${url}`);
  }
  if (runtimeFailures.length) throw fail(`Page JavaScript error: ${runtimeFailures.join('; ')}`, 1);
} catch (error) {
  console.error(error);
  process.exitCode = error.exitCode || 1;
} finally {
  try { await browser?.close(); }
  catch (error) { console.error(`Browser close failed: ${error.message}`); process.exitCode ||= 75; }
}
NODE
