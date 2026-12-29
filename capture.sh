#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an evidence directory}"

run_timed() {
  /usr/bin/time -p "$@"
}

run_timed mkdir -p "$CAPTURE_DIR"
run_timed node --input-type=module - "$CAPTURE_URL" "$CAPTURE_DIR" <<'NODE'
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const [url, output] = process.argv.slice(2);
const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const require = createRequire(join(runtime, 'package.json'));
const { chromium } = require('playwright');
const config = JSON.parse(readFileSync(join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'), 'utf8'));
if (process.platform === 'linux') process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim();
mkdirSync(output, { recursive: true });

let browser;
let exitCode = 1;
const fail = (message, code = 1) => { const error = new Error(message); error.exitCode = code; throw error; };
try {
  try {
    browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  } catch (error) {
    fail(`Browser launch failed: ${error.message}`, 75);
  }
  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
    page.setDefaultTimeout(30000);
    const runtimeErrors = [];
    page.on('pageerror', error => runtimeErrors.push(error.message));
    let response;
    try {
      response = await page.goto(url, { waitUntil: 'load', timeout: 45000 });
    } catch (error) {
      await page.close().catch(() => {});
      fail(`Navigation failed: ${error.message}`, 75);
    }
    if (!response?.ok()) {
      await page.close().catch(() => {});
      const status = response?.status();
      fail(`Preview returned HTTP ${status ?? 'no response'}`, !status || [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1);
    }
    try {
      await page.locator('#c').waitFor({ state: 'visible' });
      await page.waitForFunction(() => {
        const canvas = document.querySelector('#c');
        return canvas && canvas.width > 0 && canvas.height > 0 && document.readyState === 'complete';
      });
      await page.waitForFunction(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
      const play = page.locator('#play');
      if (await play.isVisible()) await play.click();
      await page.waitForTimeout(700);
      if (runtimeErrors.length) fail(`App rendering error: ${runtimeErrors.join('; ')}`);
      await page.screenshot({ path: join(output, `final-${name}.png`), timeout: 30000 });
      console.log(`Captured ${name}: ${width}x${height}`);
    } catch (error) {
      if (error.exitCode) throw error;
      fail(`App failed to render ${name} view: ${error.message}`);
    } finally {
      await page.close().catch(() => {});
    }
  }
  exitCode = 0;
} catch (error) {
  console.error(error.message || error);
  exitCode = error.exitCode || 1;
} finally {
  try { await browser?.close(); } catch (error) {
    console.error(`Browser close failed: ${error.message}`);
    if (exitCode === 0) exitCode = 75;
  }
}
process.exitCode = exitCode;
NODE
