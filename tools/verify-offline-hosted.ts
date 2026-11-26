// Explicit development-only HTTP acceptance. No secrets or learner records in output.
import assert from 'node:assert/strict';
import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { HostedRunLedger } from './hosted-run-ledger.ts';

const project = 'wsyzvaukhyclkjtyjezr';
const url = `https://${project}.supabase.co`;
if (!process.argv.includes('--hosted-reviewed')) throw new Error('Review the empty/disposable designated development project, then pass --hosted-reviewed.');
const config = await readFile('apps/student-godot/config/public.cfg', 'utf8');
assert.ok(config.includes(url));
const key = config.match(/^publishable_key="([^"]+)"/m)?.[1];
assert.ok(key);
const privateTeacher = JSON.parse(await readFile('.local/teacher-verification.json', 'utf8'));
assert.equal(typeof privateTeacher.email, 'string');
assert.equal(typeof privateTeacher.password, 'string');
const content = JSON.parse(await readFile('output/grade6/native-test-content.json', 'utf8'));
const ledger = new HostedRunLedger('.local/offline-hosted-acceptance');
let checks = 0;
let lastPath = '', lastStatus = 0;
const check = (value: unknown) => { assert.ok(value); checks++; };
const op = (action: string, extra: object = {}) => ({ action, operation_id: crypto.randomUUID(), ...extra });
async function request(path: string, body: object, token?: string): Promise<any> {
  lastPath = path;
  lastStatus = 0;
  const response = await ledger.request(path, body, () => fetch(url + path, {
    method: 'POST', headers: { apikey: key!, 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify(body), signal: AbortSignal.timeout(30000),
  }));
  lastStatus = response.status;
  // Keep response/provider messages and credential material out of logs.
  if (!response.ok) throw new Error(`Hosted acceptance rejected an action with HTTP ${response.status}; inspect the private operation ledger.`);
  return response.json();
}
const account = (body: object, token: string) => request('/functions/v1/account-api', body, token);
const learning = (body: object, token: string) => request('/functions/v1/learning-api', body, token);
try {
  const teacher = await request('/auth/v1/token?grant_type=password', { email: privateTeacher.email, password: privateTeacher.password });
  check(teacher.user.email_confirmed_at);
  const teacherToken = teacher.access_token;
  await account({ action: 'onboard_teacher', display_name: teacher.user.user_metadata?.display_name ?? 'QA teacher' }, teacherToken);
  const classroom = (await account(op('create_class', { name: 'QA offline · ' + ledger.run.slice(-8) }), teacherToken)).class;
  const lesson_id = crypto.randomUUID();
  content.title = 'Fictional offline verification · ' + ledger.run.slice(-8);
  await learning(op('save_draft', { lesson_id, class_id: classroom.id, version: 0, content }), teacherToken);
  await learning(op('publish', { lesson_id, class_id: classroom.id, version: 1 }), teacherToken);
  const batch = crypto.randomUUID();
  const username = 'qa.offline.' + ledger.run.slice(-8);
  await account({ action: 'prepare_roster', class_id: classroom.id, operation_id: batch, rows: [{ username, first_name: 'Fictional', last_name: 'Offline QA' }] }, teacherToken);
  await account({ action: 'process_roster', operation_id: batch }, teacherToken);
  const handoff = await account({ action: 'take_credentials', operation_id: batch }, teacherToken);
  let student = await request('/functions/v1/student-session', { action: 'login', username, password: handoff.credentials[0].temporary_password });
  student = await request('/functions/v1/student-session', { action: 'change_password', current_password: handoff.credentials[0].temporary_password, new_password: 'Fictional!' + crypto.randomUUID() }, student.session.access_token);
  const token = student.session.access_token;
  await account({ action: 'join_class', code: classroom.code }, token);
  const me = await account({ action: 'me' }, token);
  const manifest = await learning({ action: 'content_manifest' }, token);
  check(manifest.publications.length === 1);
  const entry = manifest.publications[0];
  const download = await learning({ action: 'download_content', lesson_id }, token);
  check(download.publication_id === lesson_id && Buffer.byteLength(download.payload, 'utf8') === entry.size_bytes);
  check(createHash('sha256').update(download.payload, 'utf8').digest('hex') === entry.checksum);
  const publicLesson = JSON.parse(download.payload);
  for (const a of publicLesson.content.activities) for (const item of a.items) {
    check(['solution', 'accepted', 'explanation', 'rationales'].every(k => item[k] === undefined));
  }
  const reading = op('reading', { lesson_id, page: content.pages.length - 1, complete: true });
  const original = await learning(reading, token);
  const receipt = await learning({ action: 'operation_status', operation_id: reading.operation_id }, token);
  check(receipt.confirmed && JSON.stringify(receipt.result) === JSON.stringify(original));
  for (const a of content.activities) {
    const start = op('start_activity', { lesson_id, activity_id: a.id, practice: a.mode === 'time_attack' });
    const record = (await learning(start, token)).activity_attempt;
    check((await learning({ action: 'operation_status', operation_id: start.operation_id }, token)).confirmed);
    for (let index = 0; index < a.items.length; index++) {
      const item = a.items[index];
      const response = a.mode === 'flashcard' ? 'review' : a.mode === 'typed_answer' ? item.accepted[0] : item.solution;
      const submit = op('submit_activity', { lesson_id, activity_id: a.id, attempt_id: record.id, index, response });
      const answer = await learning(submit, token);
      check((await learning({ action: 'operation_status', operation_id: submit.operation_id }, token)).confirmed);
      if (!answer.activity_attempt.complete) await learning(op('advance_activity', { lesson_id, activity_id: a.id, attempt_id: record.id }), token);
    }
  }
  const report = await learning({ action: 'report', class_id: classroom.id, lesson_id }, teacherToken);
  check(report.students.length === 1 && report.students[0].activity_attempts.length === 8);
  check(report.students[0].activity_attempts.every((a: any) => a.complete && (['flashcard', 'typing', 'time_attack'].includes(a.mode) ? a.kind === 'practice' && a.score === null : a.score !== null)));
  // Leave controlled acceptance data inactive, with reports retained.
  await account(op('deactivate_student', { class_id: classroom.id, student_id: me.profile.id }), teacherToken);
  await account(op('archive_class', { class_id: classroom.id }), teacherToken);
  ledger.complete();
  await mkdir('output/offline', { recursive: true });
  const result = { project, checks, passed: true, hosted_http: true, physical_android: false, persistent_android_storage: false, account_acceptance_complete: false, fictional_data_inactive: true };
  await writeFile('output/offline/hosted.json', JSON.stringify(result, null, 2));
  console.log(JSON.stringify(result));
} catch {
  await mkdir('output/offline', { recursive: true });
  await writeFile('output/offline/hosted.json', JSON.stringify({ project, checks, passed: false, failed_step: lastPath, http_status: lastStatus, private_ledger_retained: true, physical_android: false }, null, 2));
  console.error('Hosted offline acceptance failed. The private run ledger was retained; no automatic retry or credential response logging was performed.');
  process.exitCode = 1;
}
