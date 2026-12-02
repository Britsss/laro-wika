import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture, classId, otherClassId, teacherId } from './support.ts';
import { accountAction, actor, studentAction } from '../supabase/functions/_shared/service.ts';
import { AppError, temporaryPassword, validateRoster } from '../supabase/functions/_shared/contracts.ts';
import { handler, supabaseServices } from '../supabase/functions/_shared/http.ts';
import { credentialsCsv, parseCsv } from '../apps/teacher-web/src/roster.ts';
let fixture: Awaited<ReturnType<typeof createFixture>>;
before(async () => { fixture = await createFixture(); });
after(async () => { await fixture?.db.close(); });
const rows = [{ username: 'Ana.Santos', first_name: 'Ana', last_name: 'Santos' }, { username: 'luis.reyes', first_name: 'Luis', last_name: 'Reyes' }];
async function prepare(input = rows) {
  const id = crypto.randomUUID();
  const result = await accountAction(fixture.services, fixture.teacherToken, { action: 'prepare_roster', operation_id: id, class_id: classId, rows: input });
  assert.ok(result.batch); return id;
}
test('roster validates required fields, whitespace, duplicates and batch limits', () => {
  assert.equal(validateRoster([{ username: ' Ana.Santos ', first_name: ' Ana ', last_name: 'Santos' }]).rows[0].username, 'Ana.Santos');
  assert.ok(validateRoster([...rows, { ...rows[0], username: 'ana.santos' }]).issues.some(x => x.message.includes('more than once')));
  assert.ok(validateRoster([{ username: 'x', first_name: '', last_name: 'Santos' }]).issues.length >= 2);
  assert.throws(() => validateRoster(Array(101).fill(rows[0])), AppError);
  assert.ok(validateRoster([{ ...rows[0], username: '=HYPERLINK(1)' }]).issues.length);
});
test('CSV handles BOM, reordered columns, quoted commas and rejects ambiguous files', () => {
  const result = parseCsv('\uFEFFlast_name,username,first_name\r\n"Santos, Jr.",ana.santos,Ana\r\n');
  assert.equal(result[0].last_name, 'Santos, Jr.'); assert.equal(result[0].username, 'ana.santos');
  assert.throws(() => parseCsv('username,first_name\na,b'));
  assert.throws(() => parseCsv('username,first_name,last_name\na,b,c,d'));
  assert.throws(() => parseCsv('username,first_name,last_name\n"a,b,c'));
  assert.ok(credentialsCsv([{ username: '=BAD', temporary_password: '+BAD' }]).includes("'=BAD"));
});
test('temporary passwords are strong, deterministic per operation and rotate on reset', async () => {
  const a = await temporaryPassword(fixture.services.secret, 'one');
  assert.equal(a.length, 12); assert.equal(a, await temporaryPassword(fixture.services.secret, 'one'));
  assert.notEqual(a, await temporaryPassword(fixture.services.secret, 'one', 2));
});
let batchId: string;
let credentials: Array<{ username: string; temporary_password: string }>;
test('teacher import creates reserved usernames, retries one batch and delivers passwords once', async () => {
  batchId = await prepare();
  const retry = await accountAction(fixture.services, fixture.teacherToken, { action: 'prepare_roster', operation_id: batchId, class_id: classId, rows });
  assert.equal(retry.batch.id, batchId);
  const complete = await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: batchId });
  assert.equal(complete.batch.state, 'complete'); assert.equal(complete.batch.completed, 2);
  const again = await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: batchId });
  assert.equal(again.batch.completed, 2); assert.equal(fixture.users.size, 4);
  credentials = (await accountAction(fixture.services, fixture.teacherToken, { action: 'take_credentials', operation_id: batchId })).credentials;
  assert.equal(credentials.length, 2);
  await assert.rejects(() => accountAction(fixture.services, fixture.teacherToken, { action: 'take_credentials', operation_id: batchId }), (e: AppError) => e.code === 'credentials_unavailable');
});
test('operation payload is immutable and username uniqueness is global and case insensitive', async () => {
  await assert.rejects(() => accountAction(fixture.services, fixture.teacherToken, { action: 'prepare_roster', operation_id: batchId, class_id: classId, rows: [{ ...rows[0], first_name: 'Changed' }] }), (e: AppError) => e.code === 'operation_conflict');
  const checked = await accountAction(fixture.services, fixture.teacherToken, { action: 'validate_roster', class_id: classId, rows: [{ ...rows[0], username: 'ana.santos' }] });
  assert.equal(checked.issues.length, 1);
});
test('an interrupted Auth creation resumes the existing identity without a duplicate', async () => {
  const id = await prepare([{ username: 'retry.learner', first_name: 'Nica', last_name: 'Dela Cruz' }]);
  fixture.failures.afterAuth = 1;
  const partial = await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: id });
  assert.equal(partial.batch.failed, 1); assert.equal(partial.batch.completed, 0);
  const userCount = fixture.users.size;
  const resumed = await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: id });
  assert.equal(resumed.batch.completed, 1); assert.equal(fixture.users.size, userCount);
});
test('leased work cannot run twice, and expired workers cannot release a later lease', async () => {
  const id = await prepare([{ username: 'lease.learner', first_name: 'Ira', last_name: 'Cruz' }]);
  const first = crypto.randomUUID(), second = crypto.randomUUID();
  assert.equal(await fixture.services.store.rpc('lw_claim_batch', { p_id: id, p_teacher: teacherId, p_lease: first }), true);
  const waiting = await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: id });
  assert.equal(waiting.busy, true);
  await fixture.db.query("update lw_roster_batches set lease_until=now()-interval '1 second' where id=$1", [id]);
  assert.equal(await fixture.services.store.rpc('lw_claim_batch', { p_id: id, p_teacher: teacherId, p_lease: second }), true);
  await fixture.services.store.rpc('lw_release_batch', { p_id: id, p_lease: first });
  assert.equal((await fixture.services.store.one('lw_roster_batches', { id }))!.lease_id, second);
  await fixture.services.store.rpc('lw_release_batch', { p_id: id, p_lease: second });
});
test('cross-teacher class access, batch access and reset are denied', async () => {
  for (const request of [{ action: 'students', class_id: classId }, { action: 'roster_status', operation_id: batchId }, { action: 'take_credentials', operation_id: batchId }])
    await assert.rejects(() => accountAction(fixture.services, fixture.otherToken, request));
  const classes = await accountAction(fixture.services, fixture.teacherToken, { action: 'classes' });
  assert.equal(classes.classes.some((c: any) => c.id === otherClassId), false);
});
let studentToken: string;
test('student username login preserves passwords and requires a change; learners cannot administer rosters', async () => {
  const password = credentials.find(x => x.username === 'Ana.Santos')!.temporary_password;
  const result = await studentAction(fixture.services, '', { action: 'login', username: ' ANA.SANTOS ', password }, 'test-login');
  assert.equal(result.must_change_password, true); studentToken = result.session.access_token;
  const me = await accountAction(fixture.services, studentToken, { action: 'me' });
  assert.equal(me.profile.first_name, 'Ana'); assert.equal(me.profile.password_version, undefined);
  await assert.rejects(() => accountAction(fixture.services, studentToken, { action: 'classes' }));
  await assert.rejects(() => studentAction(fixture.services, '', { action: 'login', username: 'ana.santos', password: password + ' ' }, 'test-login'));
});
test('first password change invalidates old tokens and old passwords', async () => {
  const password = credentials.find(x => x.username === 'Ana.Santos')!.temporary_password;
  await assert.rejects(() => studentAction(fixture.services, studentToken, { action: 'change_password', current_password: password, new_password: 'short' }, 'password'));
  const changed = await studentAction(fixture.services, studentToken, { action: 'change_password', current_password: password, new_password: 'MyNewPassword!2026' }, 'password');
  assert.equal(changed.must_change_password, false);
  await assert.rejects(() => actor(fixture.services, studentToken));
  await assert.rejects(() => studentAction(fixture.services, '', { action: 'login', username: 'ana.santos', password }, 'after-password'));
  studentToken = changed.session.access_token;
  assert.equal((await actor(fixture.services, studentToken)).profile.must_change_password, false);
});
test('teacher reset is idempotent, one-time and invalidates the learner session', async () => {
  const wrongChange = () => studentAction(fixture.services, studentToken, {
    action: 'change_password', current_password: 'incorrect', new_password: 'AnotherPassword!2026'
  }, 'password-window');
  const expireWindow = () => fixture.db.exec("update lw_rate_limits set window_at = now() - interval '16 minutes' where key like 'password:%'");
  await expireWindow();
  for (let attempt = 0; attempt < 8; attempt++)
    await assert.rejects(wrongChange, (e: AppError) => e.code === 'current_password');
  await assert.rejects(wrongChange, (e: AppError) => e.status === 429);
  await expireWindow();
  await assert.rejects(wrongChange, (e: AppError) => e.code === 'current_password');
  const student = await fixture.services.store.one('lw_students', { username_key: 'ana.santos' });
  const operation_id = crypto.randomUUID();
  const request = { action: 'reset_password', operation_id, student_id: student!.id };
  await assert.rejects(() => accountAction(fixture.services, fixture.otherToken, request));
  const reset = await accountAction(fixture.services, fixture.teacherToken, request);
  assert.equal(reset.credentials.length, 1);
  await assert.rejects(() => actor(fixture.services, studentToken));
  const retry = await accountAction(fixture.services, fixture.teacherToken, request);
  assert.equal(retry.delivered, true); assert.equal(retry.credentials.length, 0);
  const login = await studentAction(fixture.services, '', { action: 'login', username: 'ana.santos', password: reset.credentials[0].temporary_password }, 'reset-login');
  assert.equal(login.must_change_password, true);
});
test('database RLS and grants isolate teachers, student records and service-only operations', async () => {
  await fixture.db.query("select set_config('request.jwt.claims',$1,false)", [JSON.stringify(fixture.sessions.get(fixture.teacherToken))]);
  await fixture.db.exec(`set role authenticated; select set_config('request.jwt.claim.sub','${teacherId}',false);`);
  const classes = (await fixture.db.query('select * from lw_classes')).rows;
  assert.equal(classes.length, 1);
  await assert.rejects(() => fixture.db.query('select * from lw_roster_batches'));
  await assert.rejects(() => fixture.db.query('select password_version from lw_students'));
  await assert.rejects(() => fixture.db.query("select lw_find_auth('x')"));
  await assert.rejects(() => fixture.db.query("insert into lw_classes(teacher_id,name) values($1,'unauthorized')", [teacherId]));
  await fixture.db.exec('reset role');
  const student = await fixture.services.store.one('lw_students', { username_key: 'luis.reyes' });
  const luis = credentials.find(x => x.username === 'luis.reyes')!;
  const signedIn = await studentAction(fixture.services, '', { action:'login', username:'luis.reyes', password:luis.temporary_password }, 'rls-profile');
  await fixture.db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({session_id:signedIn.session.user.session_id,app_metadata:signedIn.session.user.app_metadata})]);
  await fixture.db.exec(`set role authenticated; select set_config('request.jwt.claim.sub','${student!.auth_user_id}',false);`);
  assert.equal((await fixture.db.query('select username from lw_students')).rows.length, 1);
  assert.equal((await fixture.db.query('select * from lw_classes')).rows.length, 0);
  assert.equal((await fixture.db.query<{ ready: boolean }>('select lw_student_ready() as ready')).rows[0]?.ready, false);
  await fixture.db.exec('reset role; set role anon');
  await assert.rejects(() => fixture.db.query('select username from lw_students'));
  await fixture.db.exec('reset role');
});
test('login rate limits unknown users and uses a generic failure message', async () => {
  let first: any;
  for (let i = 0; i < 8; i++) {
    try { await studentAction(fixture.services, '', { action: 'login', username: 'missing.user', password: 'wrong' }, 'rate-limit'); }
    catch (e) { first ??= e; assert.equal((e as AppError).code, 'invalid_credentials'); }
  }
  await assert.rejects(() => studentAction(fixture.services, '', { action: 'login', username: 'missing.user', password: 'wrong' }, 'rate-limit'), (e: AppError) => e.code === 'rate_limited');
  assert.equal(first.status, 401);
  await fixture.db.exec("update lw_rate_limits set window_at = now() - interval '16 minutes' where key like 'login:%'");
  await assert.rejects(() => studentAction(fixture.services, '', { action: 'login', username: 'missing.user', password: 'wrong' }, 'rate-limit'), (e: AppError) => e.status === 401);
});
test('HTTP boundary blocks unexpected origins, malformed bodies and oversized requests without leaking provider errors', async () => {
  const handle = handler(fixture.services, 'account-api', ['http://127.0.0.1:4180']);
  const make = (body: string, origin = 'http://127.0.0.1:4180') => new Request('https://example.test', { method: 'POST', headers: { origin, authorization: 'Bearer ' + fixture.teacherToken }, body });
  assert.equal((await handle(make('{}', 'https://untrusted.test'))).status, 403);
  assert.equal((await handle(make('invalid'))).status, 400);
  assert.equal((await handle(make('x'.repeat(66000)))).status, 413);
  const result = await handle(make('{"action":"me"}'));
  assert.equal(result.headers.get('cache-control'), 'no-store'); assert.equal(result.status, 200);
  assert.equal(result.headers.get('x-content-type-options'), 'nosniff');
  const unauthorized = await handle(new Request('https://example.test', { method: 'POST', body: '{"action":"me"}' }));
  assert.equal(unauthorized.status, 401);
});
test('production Auth adapter uses verified JWT metadata rather than updated user metadata', async () => {
  const originalFetch = globalThis.fetch;
  const id = crypto.randomUUID();
  const payload = Buffer.from(JSON.stringify({ sub: id, exp: Math.floor(Date.now()/1000) + 60, app_metadata: { lw_password_version: 1 } })).toString('base64url');
  // The mocked provider authenticates this fixture token; this is a contract test,
  // not a claim that the fake signature verifies against hosted Supabase.
  const token = `header.${payload}.fixture-signature`;
  globalThis.fetch = async () => new Response(JSON.stringify({ id, email: 'internal@example.test', app_metadata: { lw_password_version: 9 } }), { status: 200, headers: { 'Content-Type': 'application/json' } });
  try {
    const s = supabaseServices('https://fixture.supabase.co', 'public-test', 'secret-test', fixture.services.secret);
    const user = await s.auth.user(token);
    assert.equal(user?.app_metadata.lw_password_version, 1);
  } finally { globalThis.fetch = originalFetch; }
});
test('lost Auth password replies reconcile the exact password/version for change and reset', async () => {
  const id = await prepare([{ username: 'password.reply', first_name: 'Sinta', last_name: 'Cruz' }]);
  await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: id });
  const handoff = await accountAction(fixture.services, fixture.teacherToken, { action: 'take_credentials', operation_id: id });
  const original = handoff.credentials[0].temporary_password;
  const login = await studentAction(fixture.services, '', { action: 'login', username: 'password.reply', password: original }, 'lost-password-reply');
  fixture.failures.passwordReplies = 1;
  const changed = await studentAction(fixture.services, login.session.access_token, { action: 'change_password', current_password: original, new_password: 'ConfirmedPassword!2026' }, 'lost-password-reply');
  assert.equal(changed.must_change_password, false);
  const student = await fixture.services.store.one('lw_students', { username_key: 'password.reply' });
  fixture.failures.passwordReplies = 1;
  const reset = await accountAction(fixture.services, fixture.teacherToken, { action: 'reset_password', operation_id: crypto.randomUUID(), student_id: student!.id });
  assert.equal(reset.credentials.length, 1);
  const resetLogin = await studentAction(fixture.services, '', { action: 'login', username: 'password.reply', password: reset.credentials[0].temporary_password }, 'lost-reset-reply');
  assert.equal(resetLogin.must_change_password, true);
});
