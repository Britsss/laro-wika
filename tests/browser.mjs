import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import JSZip from 'jszip';
import { PDFDocument } from 'pdf-lib';
const output = resolve('output/account-browser'); await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome', headless: true });
const context = await browser.newContext({ viewport: { width: 1440, height: 1000 }, acceptDownloads: true });
const page = await context.newPage();
const errors = [], checks = [], external = [];
const runId = Date.now().toString(36);
const csvUsername = `w${runId}.ana`;
const docxUsername = `d${runId}.ana`;
const pdfUsername = `p${runId}.ana`;
page.on('pageerror', error => errors.push(error.message));
page.on('request', request => { if (!/^http:\/\/(127\.0\.0\.1|localhost):418[01]\//.test(request.url()) && !request.url().startsWith('data:')) external.push(request.url()); });
const check = (ok, name) => { assert.ok(ok, name); checks.push(name); };
async function shot(name) { await page.screenshot({ path: resolve(output, name + '.png'), fullPage: true, mask: [page.locator('.credential-panel code')] }); }
async function ready() { await page.locator('.working').waitFor({ state: 'hidden' }); }
async function login() {
  await page.getByLabel('Email', { exact: true }).fill('teacher@example.test');
  await page.getByLabel('Password', { exact: true }).fill('FictionalTeacher!2026');
  await page.getByRole('button', { name: 'Open teacher workspace' }).click();
  await page.getByRole('heading', { name: 'Student accounts', exact: true }).waitFor(); await ready();
}
try {
  await page.goto('http://127.0.0.1:4180/');
  check(await page.getByText('Local fixture', { exact: false }).isVisible(), 'fixture is explicitly labeled');
  await shot('login-desktop'); await login(); await shot('roster-desktop');
  const authKey = await page.evaluate(() => Object.keys(localStorage).find(key => key.startsWith('lw-teacher-portal-auth:')));
  check(authKey, 'teacher sign-in saves a browser session');
  await page.reload();
  await page.getByRole('heading', { name: 'Student accounts', exact: true }).waitFor();
  check(await page.getByText('sample.learner', { exact: true }).isVisible(), 'reload restores the teacher and class roster');
  await page.evaluate(key => {
    const session = JSON.parse(localStorage.getItem(key));
    session.expires_at = Math.floor(Date.now() / 1000) - 60;
    localStorage.setItem(key, JSON.stringify(session));
  }, authKey);
  const refreshed = page.waitForResponse('**/auth/v1/token?grant_type=refresh_token');
  await page.reload();
  check((await refreshed).ok(), 'saved session refreshes an expired access token');
  await page.getByRole('heading', { name: 'Student accounts', exact: true }).waitFor();
  await page.setViewportSize({ width: 390, height: 844 });
  check(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), '390px layout has no horizontal overflow');
  await shot('roster-phone'); await page.setViewportSize({ width: 1440, height: 1000 });
  const upload = page.locator('input[type=file]');
  const accountUrl = '**/functions/v1/account-api';
  const setRoster = (name, buffer) => upload.setInputFiles({ name, mimeType: name.endsWith('.pdf') ? 'application/pdf' : 'text/csv', buffer: Buffer.from(buffer) });
  const pdfDownload = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Fillable PDF', exact: true }).click();
  const downloadedPdf = await pdfDownload;
  check(downloadedPdf.suggestedFilename() === 'student-roster.pdf', 'browser generates and downloads the fillable PDF');
  const pdfBytes = await readFile(await downloadedPdf.path());
  await ready();
  const pdf = await PDFDocument.load(pdfBytes);
  const pdfForm = pdf.getForm();
  check(pdf.getPageCount() === 5 && pdfForm.getFields().length === 300, 'PDF has 100 fillable rows across five pages');
  for (const [label, filename] of [['CSV template', 'student-roster.csv'], ['Word template', 'student-roster.docx']]) {
    const download = page.waitForEvent('download');
    await page.getByRole('link', { name: label, exact: true }).click();
    const saved = await download;
    const source = await readFile(resolve('apps/teacher-web/templates', filename));
    check(saved.suggestedFilename() === filename && (await readFile(await saved.path())).equals(source),
      `${label} downloads with the expected name and contents`);
  }
  await setRoster('blank.pdf', pdfBytes); await ready();
  check(await page.getByText('This PDF has no saved student entries', { exact: false }).isVisible(), 'blank PDF explains how to save the form');
  await setRoster('invalid.pdf', '%PDF invalid'); await ready();
  check(await page.getByText('Download the fillable roster PDF', { exact: false }).isVisible(), 'malformed PDF offers the correct template');
  await setRoster('too-large.pdf', Buffer.alloc(2 * 1024 * 1024 + 1)); await ready();
  check(await page.getByText('Choose a file up to 2 MB.').isVisible(), 'oversized PDF is rejected before parsing');
  const field = (row, column, value) => pdfForm.getTextField(`lw_roster_v1_${row}_${column}`).setText(value);
  field(2, 'username', pdfUsername);
  field(2, 'first_name', 'Peña');
  field(2, 'last_name', 'José');
  field(100, 'username', pdfUsername.toUpperCase());
  field(100, 'first_name', 'Ana');
  await setRoster('partial.pdf', await pdf.save()); await ready();
  check(await page.getByText('Row 100, last_name', { exact: false }).isVisible(), 'partial PDF error identifies the printed row');
  check(await page.getByText('Row 100, username', { exact: false }).isVisible(), 'PDF checks case-insensitive duplicates');
  field(100, 'username', `p${runId}.luis`);
  field(100, 'last_name', 'Ramos');
  const filledPdf = await pdf.save();
  const flat = await PDFDocument.load(filledPdf);
  flat.getForm().flatten();
  await setRoster('flattened.pdf', await flat.save()); await ready();
  check(await page.getByText('Download the fillable roster PDF', { exact: false }).isVisible(), 'flattened PDF is rejected');
  const fullPdf = await PDFDocument.load(pdfBytes);
  const fullForm = fullPdf.getForm();
  for (let row = 1; row <= 100; row++) {
    fullForm.getTextField(`lw_roster_v1_${row}_username`).setText(`limit${runId}.${row}`);
    fullForm.getTextField(`lw_roster_v1_${row}_first_name`).setText('Ana');
    fullForm.getTextField(`lw_roster_v1_${row}_last_name`).setText('Santos');
  }
  await setRoster('100-students.pdf', await fullPdf.save()); await ready();
  check(await page.getByRole('button', { name: 'Create 100 student accounts' }).isEnabled(), 'PDF accepts a full roster of 100 students');
  const failValidation = route => route.request().postDataJSON()?.action === 'validate_roster' ? route.abort() : route.continue();
  await page.route(accountUrl, failValidation);
  await setRoster('filled.pdf', filledPdf); await ready();
  check(await page.getByRole('button', { name: 'Create 2 student accounts' }).isDisabled(), 'lost validation response blocks creation');
  await page.unroute(accountUrl, failValidation);

  let interruptedId;
  let dropPrepareResponse = true;
  let pauseProcessing = true;
  const interruptImport = async route => {
    const body = route.request().postDataJSON() ?? {};
    if (body.action === 'prepare_roster' && dropPrepareResponse) {
      dropPrepareResponse = false;
      interruptedId = body.operation_id;
      const reply = await route.fetch();
      assert.ok(reply.ok(), 'fixture accepted the first prepare request');
      return route.abort();
    }
    if (body.action === 'process_roster' && pauseProcessing) {
      pauseProcessing = false;
      assert.equal(body.operation_id, interruptedId);
      return route.abort();
    }
    return route.continue();
  };
  await page.route(accountUrl, interruptImport);
  await setRoster('filled.pdf', filledPdf); await ready();
  check(await page.locator('.review tbody tr').count() === 2 && await page.getByText('Peña', { exact: true }).isVisible(),
    'PDF skips unused rows and preserves accents');
  await page.getByRole('button', { name: 'Create 2 student accounts' }).click(); await ready();
  check(await page.getByText('Import confirmation pending').isVisible() && await upload.isDisabled(), 'lost prepare response keeps the same import and file');
  await page.getByRole('button', { name: 'Retry same import' }).click(); await ready();
  check(await page.getByText(interruptedId, { exact: false }).isVisible(), 'retry recovers the original import reference');
  await page.unroute(accountUrl, interruptImport);
  await page.getByRole('button', { name: 'Sign out', exact: true }).click(); await ready();
  await login();
  await page.getByRole('button', { name: new RegExp(interruptedId.slice(0, 8)) }).click(); await ready();
  await page.getByRole('button', { name: 'Resume import' }).click(); await ready();
  check(await page.getByRole('heading', { name: 'Accounts are ready' }).isVisible(), 'PDF import resumes from server history after reauthentication');
  await page.getByRole('button', { name: 'Retrieve temporary passwords' }).click(); await ready();
  check(await page.locator('.credential-panel code').count() === 2, 'resuming PDF provisions exactly the two intended accounts');
  await page.getByRole('button', { name: 'I have saved the details · clear view' }).click();
  await page.getByRole('button', { name: 'Check status' }).click(); await ready();
  check(await page.getByRole('button', { name: 'Retrieve temporary passwords' }).count() === 0, 'consumed PDF passwords cannot be retrieved again');

  await upload.setInputFiles({ name: 'literal.csv', mimeType: 'text/csv', buffer: Buffer.from('username,first_name,last_name\nexample.literal,<b>Ana</b>,Santos') }); await ready();
  await page.getByText('<b>Ana</b>', { exact: true }).first().waitFor();
  check(await page.locator('.review tbody b').count() === 0, 'markup in a roster preview remains plain text');
  const originalDocx = await readFile('apps/teacher-web/templates/student-roster.docx');
  const rosterZip = await JSZip.loadAsync(originalDocx);
  rosterZip.file('word/document.xml', (await rosterZip.file('word/document.xml').async('string')).replaceAll('example.ana', docxUsername).replaceAll('example.luis', `d${runId}.luis`));
  const docxBuffer = await rosterZip.generateAsync({ type: 'nodebuffer' });
  await upload.setInputFiles({ name: 'roster.docx', mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', buffer: docxBuffer }); await ready();
  await page.getByText(docxUsername, { exact: true }).first().waitFor();
  check(await page.locator('.review tbody tr').count() === 2, 'DOCX template yields two students'); await shot('docx-review');
  const zip = await JSZip.loadAsync(originalDocx);
  const xml = await zip.file('word/document.xml').async('string');
  zip.file('word/document.xml', xml.replace('<w:tbl>', '<w:tbl><w:tbl>'));
  await upload.setInputFiles({ name: 'invalid.docx', mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', buffer: await zip.generateAsync({ type: 'nodebuffer' }) }); await ready();
  check(await page.getByRole('alert').isVisible(), 'malformed DOCX is rejected');
  await page.getByRole('button', { name: 'Dismiss message' }).click();
  await upload.setInputFiles({ name: 'duplicates.csv', mimeType: 'text/csv', buffer: Buffer.from('username,first_name,last_name\nweb.same,Ana,Santos\nWEB.SAME,Luis,Reyes') }); await ready();
  check(await page.getByRole('button', { name: 'Create 2 student accounts' }).isDisabled(), 'duplicate usernames block creation');
  await shot('duplicate-errors');
  await upload.setInputFiles({ name: 'class-roster.csv', mimeType: 'text/csv', buffer: Buffer.from(`username,first_name,last_name\n${csvUsername},Ana,Santos\nw${runId}.luis,Luis,Reyes`) }); await ready();
  await page.getByRole('button', { name: 'Create 2 student accounts' }).click(); await ready();
  check(await page.getByRole('heading', { name: 'Accounts are ready' }).isVisible(), 'CSV import provisions both accounts');
  await page.getByRole('button', { name: 'Retrieve temporary passwords' }).click(); await ready();
  check(await page.locator('.credential-panel code').count() === 2, 'one-time password handoff contains the created accounts');
  const password = await page.locator('.credential-panel tbody tr').filter({ hasText: csvUsername }).locator('code').textContent();
  check(password.length === 12, 'temporary password has exactly 12 characters'); await shot('private-handoff-masked');
  check(await page.evaluate(secrets => {
    const values = Object.values(localStorage).concat(Object.values(sessionStorage));
    return secrets.every(secret => values.every(value => !value.includes(secret)));
  }, [password, 'FictionalTeacher!2026']), 'teacher and temporary student passwords stay out of browser storage');
  const downloadEvent = page.waitForEvent('download'); await page.getByRole('button', { name: 'Download private CSV' }).click();
  check((await downloadEvent).suggestedFilename() === 'student-temporary-passwords.csv', 'private credential CSV download works');
  await page.getByRole('button', { name: 'I have saved the details · clear view' }).click();
  check(await page.locator('.credential-panel').count() === 0, 'clearing the handoff removes passwords from the DOM');
  const row = page.locator('.roster-panel tbody tr').filter({ hasText: csvUsername });
  await row.getByRole('button', { name: 'Reset password' }).click();
  const dialog = page.getByRole('dialog'); await dialog.waitFor();
  check(await page.evaluate(() => document.querySelector('dialog')?.contains(document.activeElement)), 'reset dialog moves focus inside');
  await page.keyboard.press('Shift+Tab');
  // Browser chrome may take Shift+Tab focus; no interactive background control may.
  check(await page.evaluate(() => document.activeElement === document.body || document.querySelector('dialog')?.contains(document.activeElement)), 'modal prevents keyboard focus entering background controls');
  await page.keyboard.press('Escape'); await dialog.waitFor({ state: 'hidden' }); check(await page.getByRole('dialog').count() === 0, 'Escape cancels reset');
  await row.getByRole('button', { name: 'Reset password' }).click(); await shot('reset-confirmation');
  await page.getByRole('button', { name: 'Generate new password' }).click(); await ready();
  check(await page.locator('.credential-panel code').count() === 1, 'confirmed reset delivers one new temporary password');
  check((await page.locator('.credential-panel code').textContent()).length === 12, 'reset password has exactly 12 characters');
  await page.getByRole('button', { name: 'I have saved the details · clear view' }).click();
  await upload.setInputFiles({ name: 'roster.docx', mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', buffer: docxBuffer }); await ready();
  await page.getByRole('button', { name: 'Create 2 student accounts' }).click(); await ready();
  check(await page.getByRole('heading', { name: 'Accounts are ready' }).isVisible(), 'DOCX import provisions accounts through the same server validation');
  const secondTab = await context.newPage();
  await secondTab.goto(page.url());
  await secondTab.getByRole('heading', { name: 'Student accounts', exact: true }).waitFor();
  check(await secondTab.getByText(csvUsername, { exact: true }).isVisible(), 'a new tab reopens the workspace in the same browser profile');
  await page.getByRole('button', { name: 'Sign out', exact: true }).click(); await ready();
  check(await page.locator('.roster-panel').count() === 0, 'sign-out removes private roster');
  await secondTab.getByRole('heading', { name: 'Teacher sign-in', exact: true }).waitFor();
  check(await secondTab.locator('.roster-panel').count() === 0, 'sign-out clears the workspace in another open tab');
  await secondTab.close();
  await page.reload();
  await page.getByRole('heading', { name: 'Teacher sign-in', exact: true }).waitFor();
  check(await page.evaluate(key => localStorage.getItem(key) === null, authKey), 'sign-out removes the saved session after reload');
  await login();
  check(await page.locator('.roster-panel tbody tr').count() >= 5, 're-authentication reloads server-owned class roster');
  await page.setViewportSize({ width: 320, height: 700 }); await shot('roster-320');
  check(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), '320px layout has no page overflow');
  const savedAccessToken = await page.evaluate(key => JSON.parse(localStorage.getItem(key)).access_token, authKey);
  const revoked = await context.request.post('http://127.0.0.1:4181/auth/v1/logout?scope=local', {
    headers: { Authorization: `Bearer ${savedAccessToken}` },
  });
  check(revoked.ok(), 'fixture revokes the saved session server-side');
  await page.reload();
  await page.getByRole('heading', { name: 'Teacher sign-in', exact: true }).waitFor();
  check(await page.locator('.roster-panel').count() === 0 && await page.evaluate(key => localStorage.getItem(key) === null, authKey),
    'a revoked saved session returns to sign-in and removes the saved token');
  check(errors.length === 0, 'no browser application errors'); check(external.length === 0, 'no external application requests');
  await writeFile(resolve(output, 'report.json'), JSON.stringify({ checks, errors, external, fixture_only: true }, null, 2));
  console.log(JSON.stringify({ passed: checks.length, errors: errors.length, external_requests: external.length }));
} catch (error) {
  await shot('failure');
  console.error('Visible alert:', await page.getByRole('alert').allTextContents());
  console.error('Browser errors:', errors);
  throw error;
} finally { await context.close(); await browser.close(); }
