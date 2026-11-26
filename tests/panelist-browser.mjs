import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';

const output = resolve('output/panelist-browser');
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome', headless: true });
const context = await browser.newContext();
const page = await context.newPage();
const errors = [], checks = [];
page.on('pageerror', error => errors.push(error.message));
const check = (ok, name) => { assert.ok(ok, name); checks.push(name); };
async function inspect(name) {
  for (const width of [320, 390, 480, 720, 1200]) {
    await page.setViewportSize({ width, height: 900 });
    const findings = await page.evaluate(() => {
      const visible = el => el.getClientRects().length && getComputedStyle(el).visibility !== 'hidden';
      const small = [...document.querySelectorAll('p, label, input, select, td, .primary, .secondary, .text-button')]
        .filter(visible).filter(el => !el.matches('.nav-label, .small-label, .hint, .eyebrow'))
        .filter(el => parseFloat(getComputedStyle(el).fontSize) < 16)
        .map(el => el.tagName + '.' + el.className);
      const metadata = [...document.querySelectorAll('.hint, .eyebrow, .small-label, th, .status, footer, .fixture')]
        .filter(visible).filter(el => parseFloat(getComputedStyle(el).fontSize) < 14)
        .map(el => el.tagName + '.' + el.className);
      return { small, metadata, overflow: document.documentElement.scrollWidth > innerWidth };
    });
    check(!findings.overflow, `${name} fits ${width}px`);
    check(!findings.small.length, `${name} body/actions are at least 16px at ${width}px: ${findings.small}`);
    check(!findings.metadata.length, `${name} metadata is at least 14px at ${width}px: ${findings.metadata}`);
    await page.screenshot({ path: resolve(output, `${name}-${width}.png`), fullPage: true });
  }
}
try {
  await page.goto('http://127.0.0.1:4180/');
  check(await page.getByText('Local fixture', { exact: false }).isVisible(), 'uses fictional local fixture');
  await inspect('login');
  await page.getByLabel('Email', { exact: true }).fill('teacher@example.test');
  await page.getByLabel('Password', { exact: true }).fill('FictionalTeacher!2026');
  await page.getByRole('button', { name: 'Open teacher workspace' }).click();
  await page.getByRole('heading', { name: 'Student accounts', exact: true }).waitFor();
  await page.locator('.working').waitFor({ state: 'hidden' });
  await inspect('roster');
  await page.keyboard.press('Tab');
  check(await page.evaluate(() => document.activeElement !== document.body), 'keyboard focus reaches the controls');
  check(!errors.length, 'no browser runtime errors');
  await writeFile(resolve(output, 'report.json'), JSON.stringify({ checks, errors, fixture_only: true }, null, 2));
  console.log(JSON.stringify({ passed: checks.length, errors }));
} finally {
  await context.close();
  await browser.close();
}
