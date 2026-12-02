import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import JSZip from 'jszip';
import { PDFDocument } from 'pdf-lib';

const accountApi = '**/functions/v1/account-api';
const authApi = '**/auth/v1/token?grant_type=password';
const simulated = 'Browser capture with a simulated local service response.';
const masked = 'Browser capture with fictional data. Temporary passwords are masked.';
const headings = 'username,first_name,last_name\n';

async function withRoute(page, pattern, matches, handle, work) {
  const handler = route => route.request().method() === 'POST' && matches(route.request().postDataJSON())
    ? handle(route) : route.fallback();
  await page.route(pattern, handler);
  try {
    await work();
  } finally {
    await page.unroute(pattern, handler);
  }
}

async function reply(route, json, status = 200) {
  await route.fulfill({ status, json, headers: { 'access-control-allow-origin': 'http://127.0.0.1:4180' } });
}

export async function captureWebsiteScenes({ page, origin, unconfiguredOrigin, width, root, capture }) {
  const button = name => page.getByRole('button', { name, exact: true });
  const heading = name => page.getByRole('heading', { name, exact: true });
  const message = text => page.locator('.message').filter({ hasText: text });
  const alerts = page.locator('.error-list[role="alert"]');
  const working = page.locator('.working');
  const classPicker = page.getByLabel('Your class');
  const email = page.getByLabel('Email', { exact: true });
  const password = page.getByLabel('Password', { exact: true });
  const fileInput = page.getByLabel('Choose a student roster');
  const settle = () => working.waitFor({ state: 'hidden' });
  const matches = action => body => body.action === action;
  const intercept = (action, handle, work) => withRoute(page, accountApi, matches(action), handle, work);
  const abort = route => route.abort();
  const upload = (name, bytes, mimeType = 'text/csv') => fileInput.setInputFiles({ name, mimeType, buffer: Buffer.from(bytes) });
  const csv = (name, rows) => upload(name, headings + rows);
  const dismiss = () => button('Dismiss message').click();
  const addClass = async name => {
    await page.getByLabel('New class name').fill(name);
    await button('Add class').click();
  };
  const login = async (value = 'FictionalTeacher!2026') => {
    await email.fill('teacher@example.test');
    await password.fill(value);
    await button('Open teacher workspace').click();
  };
  const dialog = page.getByRole('dialog');
  let flow = 'Sign in';
  let route = 'Open the teacher portal';
  async function shot(id, title, condition, options = {}) {
    const { focus, busy, evidence } = options;
    if (focus) await focus.waitFor();
    // Chromium fades in its native validation bubble independently of page animations.
    if (options.nativeValidation) await page.waitForTimeout(350);
    await capture({ id, title, flow, condition, route, evidence }, { focus, busy });
  }
  async function loading(action, trigger, captureBusy, pattern = accountApi) {
    const gate = Promise.withResolvers();
    const handler = async request => {
      await gate.promise;
      await request.fallback();
    };
    await withRoute(page, pattern, action ? matches(action) : () => true, handler, async () => {
      try {
        await trigger();
        await working.waitFor();
        await captureBusy();
      } finally {
        gate.resolve();
      }
      await settle();
    });
  }

  await page.goto(origin);
  await page.getByText('Local fixture', { exact: false }).waitFor();
  await heading('Teacher portal').waitFor();
  await shot('teacher-sign-in', 'Teacher sign-in', 'Default');

  await page.goto(unconfiguredOrigin);
  await page.getByText('Sign-in is temporarily unavailable.', { exact: false }).waitFor();
  assert.ok(await button('Open teacher workspace').isDisabled());
  await shot('sign-in-unavailable', 'Sign-in unavailable', 'Unavailable', { evidence: 'Browser capture of the local portal with sign-in configuration disabled.' });
  await page.goto(origin);

  route = 'Teacher sign-in › Submit';
  await button('Open teacher workspace').click();
  assert.ok(await email.evaluate(input => input === document.activeElement && input.validity.valueMissing));
  await shot('sign-in-required', 'Email required', 'Form validation', { focus: email, nativeValidation: true });
  await email.fill('teacher@');
  await password.fill('FictionalTeacher!2026');
  await button('Open teacher workspace').click();
  assert.ok(await email.evaluate(input => input === document.activeElement && input.validity.typeMismatch));
  await shot('sign-in-invalid-email', 'Invalid email address', 'Form validation', { focus: email, nativeValidation: true });
  await email.fill('teacher@example.test');
  await password.fill('');
  await button('Open teacher workspace').click();
  assert.ok(await password.evaluate(input => input === document.activeElement && input.validity.valueMissing));
  await shot('sign-in-password-required', 'Password required', 'Form validation', { focus: password, nativeValidation: true });

  await login('FictionalIncorrectPassword');
  await message('Email or password did not match').waitFor();
  await shot('sign-in-rejected', 'Email or password did not match', 'Error');
  await intercept('me', req => reply(req, { role: 'student' }), async () => {
    await login();
    await message('Use your teacher account').waitFor();
    await shot('sign-in-wrong-role', 'Teacher account required', 'Error', { evidence: simulated });
  });
  await withRoute(page, authApi, () => true, abort, async () => {
    await login();
    await message(/failed to fetch/i).waitFor();
    await shot('sign-in-offline', 'Sign-in request could not reach the service', 'Error', { evidence: simulated });
  });
  await intercept('classes', abort, async () => {
    await login();
    await message('No response received').waitFor();
    await shot('sign-in-service-interrupted', 'Connection lost while opening the workspace', 'Error', { evidence: simulated });
  });
  await loading(null, login, () => shot('signing-in', 'Signing in', 'Loading', { busy: true, evidence: simulated }), authApi);

  flow = 'Classes';
  route = 'Sign in › Student accounts';
  await heading('Student accounts').waitFor();
  await shot('student-accounts', 'Student accounts', 'Default');
  await shot('populated-class-roster', 'Class roster with students', 'Default', { focus: page.locator('.roster-panel') });
  await shot('import-history', 'Import history with a completed import', 'Default', { focus: page.locator('.help-card').filter({ has: heading('Import history') }) });
  for (const [id, title, expected, statuses] of [
    ['student-account-statuses', 'Student sign-in and enrollment statuses', 'Class code pending', [
      ['first.login', 'active', true, false], ['class.code', 'active', false, false], ['class.active', 'active', false, true],
    ]],
    ['student-account-lifecycle', 'Provisioning, resetting, and inactive accounts', 'inactive', [
      ['class.provisioning', 'provisioning', true, false], ['class.resetting', 'resetting', false, true], ['class.inactive', 'inactive', false, false],
    ]],
  ]) {
    await intercept('students', async req => {
      const response = await req.fetch();
      const { students: [example] } = await response.json();
      await reply(req, { students: statuses.map(([username, status, must_change_password, enrollment_confirmed]) => ({
        ...example, id: crypto.randomUUID(), username, status, must_change_password, enrollment_confirmed,
      })) });
    }, async () => {
      await button('Refresh').click();
      await page.getByText(expected, { exact: true }).waitFor();
      await shot(id, title, 'Mixed statuses', { focus: page.locator('.roster-panel'), evidence: simulated });
    });
  }

  route = 'Student accounts › Your class';
  await classPicker.selectOption('');
  await page.getByText('Choose or create a class to upload a roster.').waitFor();
  await shot('no-class-selected', 'No class selected', 'Empty');
  await loading('students', () => classPicker.selectOption({ label: 'Grade 6 · Sampaguita' }),
    () => shot('loading-class-roster', 'Loading a class roster', 'Loading', { busy: true, evidence: simulated }));
  await intercept('students', abort, async () => {
    await classPicker.selectOption('');
    await classPicker.selectOption({ label: 'Grade 6 · Sampaguita' });
    await message('No response received').waitFor();
    await shot('load-roster-error', 'Class roster could not be loaded', 'Error', { evidence: simulated });
  });

  route = 'Student accounts › Add class';
  await button('Add class').click();
  const className = page.getByLabel('New class name');
  assert.ok(await className.evaluate(input => input === document.activeElement && input.validity.valueMissing));
  await shot('class-name-required', 'Class name required', 'Form validation', { focus: className, nativeValidation: true });
  await addClass('   ');
  await message('Enter a class name').waitFor();
  await shot('class-name-error', 'Invalid class name', 'Form validation');
  await intercept('create_class', abort, async () => {
    await addClass(`Grade 6 · Rosal ${width}`);
    await message('No response received').waitFor();
    await shot('class-create-error', 'Class creation could not be confirmed', 'Error', { evidence: simulated });
  });
  await loading('create_class', () => button('Add class').click(),
    () => shot('creating-class', 'Creating a class', 'Loading', { busy: true, evidence: simulated }));
  assert.equal(await classPicker.locator('option:checked').textContent(), `Grade 6 · Rosal ${width}`);
  await shot('class-created', 'New class selected after creation', 'Success');
  await page.getByText('No students in this class yet.').waitFor();
  await shot('empty-class-roster', 'New class with an empty roster', 'Empty', { focus: page.locator('.roster-panel') });
  await shot('empty-import-history', 'No past imports for this class', 'Empty', { focus: page.locator('.help-card').filter({ has: heading('Import history') }) });
  route = 'Student accounts › Import history › Refresh';
  await loading('students', () => button('Refresh').click(),
    () => shot('refreshing-class', 'Refreshing a class', 'Loading', { busy: true, focus: heading('Import history'), evidence: simulated }));
  await intercept('students', abort, async () => {
    await button('Refresh').click();
    await message('No response received').waitFor();
    await shot('refresh-class-error', 'Class refresh failed', 'Error', { focus: heading('Import history'), evidence: simulated });
  });

  flow = 'Bulk upload';
  route = 'Student accounts › Bulk upload › Templates';
  await dismiss();
  const templateLinks = page.locator('.template-links');
  await shot('roster-templates', 'CSV, fillable PDF, and Word templates', 'Default', { focus: templateLinks });
  for (const [label, filename] of [['CSV template', 'student-roster.csv'], ['Fillable PDF', 'student-roster.pdf'], ['Word template', 'student-roster.docx']]) {
    const download = page.waitForEvent('download');
    await page.getByText(label, { exact: true }).click();
    assert.equal((await download).suggestedFilename(), filename);
    await settle();
  }

  route = 'Student accounts › Bulk upload › Choose a student roster';
  const review = page.locator('.review');
  const uploadPanel = page.locator('.upload');
  const rows = `gallery.ana${width},Ana,Santos\ngallery.luis${width},Luis,Reyes\n`;
  const pdfTemplate = await readFile(join(root, 'apps/teacher-web/templates/student-roster.pdf'));
  const wordTemplate = await readFile(join(root, 'apps/teacher-web/templates/student-roster.docx'));
  const pdf = await PDFDocument.load(pdfTemplate);
  const form = pdf.getForm();
  for (const [index, row] of rows.trim().split('\n').entries()) {
    const fields = row.split(',');
    for (const [column, key] of ['username', 'first_name', 'last_name'].entries()) {
      form.getTextField(`lw_roster_v1_${index + 1}_${key}`).setText(fields[column]);
    }
  }
  const filledPdf = await pdf.save();
  form.flatten();
  const flattenedPdf = await pdf.save();

  for (const file of [
    { id: 'upload-unsupported', title: 'Unsupported file format', name: 'roster.txt', contents: 'Example', expected: 'Choose a CSV, Word DOCX, or fillable roster PDF' },
    { id: 'upload-too-large', title: 'File exceeds 2 MB', name: 'roster.csv', contents: Buffer.alloc(2 * 1024 * 1024 + 1), expected: 'Choose a file up to 2 MB' },
    { id: 'csv-header-error', title: 'CSV headers do not match the template', name: 'headers.csv', contents: 'user,first,last\nAna,Ana,Santos', expected: 'Use the template headers' },
    { id: 'csv-column-error', title: 'CSV row has the wrong number of columns', name: 'columns.csv', contents: headings + 'example.ana,Ana\n', expected: 'Every student row must have exactly three columns' },
    { id: 'csv-malformed', title: 'Malformed CSV', name: 'broken.csv', contents: headings + 'example.ana,"Ana,Santos', expected: 'The CSV contains an invalid quote or row' },
    { id: 'csv-empty', title: 'Roster has no students', name: 'empty.csv', contents: headings, expected: 'Upload 1–100 students at a time' },
    { id: 'roster-over-limit', title: 'Roster has more than 100 students', name: '101-students.csv', contents: headings + Array.from({ length: 101 }, (_, i) => `example.${i},Ana,Santos`).join('\n'), expected: 'Upload 1–100 students at a time' },
    { id: 'pdf-empty', title: 'PDF contains no saved entries', name: 'blank.pdf', contents: pdfTemplate, expected: 'This PDF has no saved student entries' },
    { id: 'pdf-invalid', title: 'PDF is unreadable or missing the fillable form', name: 'invalid.pdf', contents: '%PDF invalid', expected: 'Download the fillable roster PDF' },
    { id: 'pdf-flattened', title: 'PDF was flattened into a non-fillable copy', name: 'flattened.pdf', contents: flattenedPdf, expected: 'Download the fillable roster PDF' },
    { id: 'docx-invalid', title: 'Unreadable Word file', name: 'broken.docx', contents: 'Not a zip file', expected: /zip file|end of central directory/i },
  ]) {
    await upload(file.name, file.contents);
    await message(file.expected).waitFor();
    await shot(file.id, file.title, 'File error', { focus: uploadPanel });
  }

  const word = await JSZip.loadAsync(wordTemplate);
  const xml = await word.file('word/document.xml').async('string');
  word.file('word/document.xml', xml.replace('</w:tbl>', '</w:tbl><w:tbl><w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl>'));
  await upload('multiple-tables.docx', await word.generateAsync({ type: 'nodebuffer' }));
  await message('Use one student table').waitFor();
  await shot('docx-table-error', 'Word file contains multiple tables', 'File error', { focus: uploadPanel });
  word.file('word/document.xml', xml.replace('<w:tc>', '<w:tc><w:tcPr><w:gridSpan w:val="2"/></w:tcPr>'));
  await upload('merged-cells.docx', await word.generateAsync({ type: 'nodebuffer' }));
  await message('Merged cells are not supported').waitFor();
  await shot('docx-merged-cells', 'Word roster contains merged cells', 'File error', { focus: uploadPanel });
  word.file('word/document.xml', xml.replace('</w:tbl>', ''));
  await upload('unreadable-table.docx', await word.generateAsync({ type: 'nodebuffer' }));
  await message('The DOCX table could not be read').waitFor();
  await shot('docx-unreadable-table', 'Word table could not be read', 'File error', { focus: uploadPanel });

  for (const [id, title, sample, issue] of [
    ['roster-missing-field', 'Roster row is missing a required field', 'example.ana,,Santos', 'first_name is required'],
    ['roster-invalid-username', 'Roster row has an invalid username', '!ana,Ana,Santos', 'Use 3–32 letters'],
    ['roster-duplicate', 'Roster has duplicate usernames', 'example.ana,Ana,Santos\nEXAMPLE.ANA,Luisa,Reyes', 'appears more than once'],
    ['roster-reserved-username', 'Username is already reserved', 'sample.learner,Ana,Santos', 'already reserved'],
  ]) {
    await csv(`${id}.csv`, sample);
    await alerts.filter({ hasText: issue }).waitFor();
    await shot(id, title, 'Row error', { focus: alerts });
  }
  await intercept('validate_roster', abort, async () => {
    await csv('sample-roster.csv', rows);
    await message('No response received').waitFor();
    await shot('roster-validation-interrupted', 'Roster validation interrupted', 'Error', { focus: review, evidence: simulated });
  });
  await loading('validate_roster', () => csv('sample-roster.csv', rows),
    () => shot('checking-roster', 'Checking a roster', 'Loading', { busy: true, focus: review, evidence: simulated }));
  const createTwo = button('Create 2 student accounts');
  await createTwo.waitFor();
  assert.ok(await createTwo.isEnabled());
  await shot('review-roster', 'Review a CSV roster', 'Ready to import', { focus: createTwo });
  await upload('saved-roster.pdf', filledPdf, 'application/pdf');
  await settle();
  assert.ok(await createTwo.isEnabled());
  await shot('review-pdf-roster', 'Review a fillable PDF roster', 'Ready to import', { focus: createTwo });
  await upload('word-roster.docx', wordTemplate, 'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
  await settle();
  assert.ok(await createTwo.isEnabled());
  await shot('review-docx-roster', 'Review a Word roster', 'Ready to import', { focus: createTwo });
  await csv('100-students.csv', Array.from({ length: 100 }, (_, i) => `max.${width}.${i},Ana,Santos`).join('\n'));
  await settle();
  assert.ok(await button('Create 100 student accounts').isEnabled());
  await shot('review-maximum-roster', 'Review a roster at the 100-student limit', 'Ready to import', { focus: heading('Review before creating') });

  flow = 'Import and recovery';
  route = 'Bulk upload › Review › Create student accounts';
  await csv('sample-roster.csv', rows);
  await settle();
  await intercept('prepare_roster', req => reply(req, { issues: [{ row: 2, field: 'username', message: 'This username is already reserved. Choose a different username.' }] }), async () => {
    await createTwo.click();
    await alerts.filter({ hasText: 'already reserved' }).waitFor();
    await shot('roster-prepare-conflict', 'Username became unavailable after review', 'Row error', { focus: alerts, evidence: simulated });
  });
  await csv('sample-roster.csv', rows);
  await settle();
  await intercept('prepare_roster', async req => {
    assert.ok((await req.fetch()).ok());
    await req.abort();
  }, async () => {
    await createTwo.click();
    await heading('Import confirmation pending').waitFor();
    await shot('import-confirmation-lost', 'Import confirmation pending', 'Recovery', { focus: page.locator('.batch'), evidence: simulated });
  });
  route = 'Import confirmation pending › Check status';
  const batchPanel = page.locator('.batch');
  await intercept('roster_status', abort, async () => {
    await button('Check status').click();
    await message('No response received').waitFor();
    await shot('check-import-error', 'Import status could not be checked', 'Error', { focus: batchPanel, evidence: simulated });
  });
  await loading('roster_status', () => button('Check status').click(),
    () => shot('checking-import-status', 'Checking import status', 'Loading', { focus: batchPanel, busy: true, evidence: simulated }));
  await heading('Account setup in progress').waitFor();
  await shot('import-in-progress', 'Open import ready to resume', 'Recovery', { focus: batchPanel });
  route = 'Open import › Resume import';
  const resume = button('Resume import');
  await intercept('process_roster', async req => {
    const operationId = req.request().postDataJSON().operation_id;
    const response = await req.fetch({ postData: { action: 'roster_status', operation_id: operationId } });
    const { batch } = await response.json();
    const students = batch.students.map(student => ({ ...student, error: 'Account setup was interrupted. Retry this import.' }));
    await reply(req, { batch: { ...batch, failed: students.length, students } });
  }, async () => {
    await resume.click();
    await heading('Some accounts need a retry').waitFor();
    await shot('import-needs-retry', 'Some accounts need a retry', 'Recovery', { focus: batchPanel, evidence: simulated });
  });
  await intercept('process_roster', abort, async () => {
    await resume.click();
    await message('No response received').waitFor();
    await shot('import-processing-interrupted', 'Connection lost during account creation', 'Error', { focus: batchPanel, evidence: simulated });
  });
  await loading('process_roster', () => resume.click(),
    () => shot('creating-accounts', 'Creating student accounts', 'Loading', { focus: batchPanel, busy: true, evidence: simulated }));
  await heading('Accounts are ready').waitFor();
  await shot('import-complete', 'Accounts are ready for password handoff', 'Success', { focus: batchPanel });
  route = 'Import history › Completed import';
  await page.locator('.history-item').filter({ hasText: 'Complete' }).first().click();
  await heading('Accounts are ready').waitFor();
  await shot('reopen-import-history', 'Reopen an import from history', 'Success', { focus: batchPanel });

  flow = 'Password handoff and reset';
  route = 'Completed import › Retrieve temporary passwords';
  const credentials = page.locator('.credential-panel');
  const retrieve = button('Retrieve temporary passwords');
  await intercept('take_credentials', abort, async () => {
    await retrieve.click();
    await message('No response received').waitFor();
    await shot('handoff-error', 'Temporary passwords could not be retrieved', 'Error', { focus: batchPanel, evidence: simulated });
  });
  await loading('take_credentials', () => retrieve.click(),
    () => shot('retrieving-passwords', 'Retrieving temporary passwords', 'Loading', { focus: batchPanel, busy: true, evidence: simulated }));
  await shot('password-handoff', 'Save temporary passwords', 'Success', { focus: credentials, evidence: masked });
  const download = page.waitForEvent('download');
  await button('Download private CSV').click();
  assert.equal((await download).suggestedFilename(), 'student-temporary-passwords.csv');
  await button('I have saved the details · clear view').click();
  await message('Password handoff cleared').waitFor();
  await shot('password-handoff-cleared', 'Password handoff cleared', 'Success', { focus: batchPanel });
  await dismiss();
  const retrieved = page.getByText('Passwords have been retrieved.', { exact: false });
  await shot('password-already-retrieved', 'Temporary passwords already retrieved', 'Completed', { focus: retrieved });

  route = 'Your students › Reset password';
  const reset = page.getByRole('row').filter({ hasText: `gallery.ana${width}` }).getByRole('button', { name: 'Reset password' });
  await reset.click();
  await dialog.waitFor();
  await shot('password-reset-confirmation', 'Confirm a student password reset', 'Confirmation');
  await button('Cancel').click();
  await dialog.waitFor({ state: 'hidden' });
  await reset.click();
  const generate = button('Generate new password');
  await intercept('reset_password', abort, async () => {
    await generate.click();
    await message('No response received').waitFor();
    await shot('password-reset-error', 'Password reset interrupted', 'Error', { evidence: simulated });
  });
  await loading('reset_password', () => generate.click(),
    () => shot('password-resetting', 'Resetting a student password', 'Loading', { busy: true, evidence: simulated }));
  await shot('password-reset-handoff', 'Save the reset password', 'Success', { focus: credentials, evidence: masked });
  await button('I have saved the details · clear view').click();
  await reset.click();
  await intercept('reset_password', req => reply(req, { delivered: true, credentials: [] }), async () => {
    await generate.click();
    await message('This reset was already delivered').waitFor();
    await shot('password-reset-already-delivered', 'Reset password already delivered', 'Completed', { focus: page.locator('.roster-panel'), evidence: simulated });
  });

  flow = 'Sign in';
  route = 'Student accounts › Sign out';
  await button('Sign out').click();
  await heading('Teacher portal').waitFor();
  await shot('signed-out', 'Return to sign-in after signing out', 'Success');
  route = 'Student accounts › Session expires';
  await login();
  await heading('Student accounts').waitFor();
  await settle();
  await intercept('students', req => reply(req, { error: { code: 'session_expired', message: 'Your session expired. Sign in again.' } }, 401), async () => {
    await button('Refresh').click();
    await message('Your session expired').waitFor();
    await heading('Teacher portal').waitFor();
    await shot('session-expired', 'Session expired', 'Error', { evidence: simulated });
  });
}
