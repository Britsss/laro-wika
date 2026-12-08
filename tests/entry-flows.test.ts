import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture, classId, otherClassId, teacherId } from './support.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { AppError, assertPassword, temporaryPassword } from '../supabase/functions/_shared/contracts.ts';
import { passwordCompromised } from '../supabase/functions/_shared/password-screening.ts';
import { readFile } from 'node:fs/promises';

test('new passwords count code points and respect the UTF-8 provider limit', () => {
  for (const password of ['AañÑññ1!', 'A b c 1#', '😀'.repeat(17) + 'Aa1!'])
    assert.doesNotThrow(() => assertPassword(password));
  for (const password of ['Añbc1!x', '1234567!', 'Abcdefgh!', 'Abcdefg1', 'Abcdef1 ', 'ñABCDEF1!', 'Ñabcdef1!', 'Abcdef1😀', '😀'.repeat(17) + 'Aaa1!'])
    assert.throws(() => assertPassword(password), (e: AppError) => e.code === 'invalid_password');
});

test('compromised password screening sends a padded hash prefix and rejects unavailable results', async () => {
  const password = 'Fictional screening example';
  const sha = Buffer.from(await crypto.subtle.digest('SHA-1', new TextEncoder().encode(password))).toString('hex').toUpperCase();
  const request = async (url: RequestInfo | URL, init?: RequestInit) => {
    assert.equal(url, 'https://api.pwnedpasswords.com/range/' + sha.slice(0, 5));
    assert.equal(new Headers(init?.headers).get('Add-Padding'), 'true');
    return new Response(sha.slice(5) + ':2\r\n');
  };
  assert.equal(await passwordCompromised(password, request), true);
  assert.equal(await passwordCompromised(password, async () => new Response(sha.slice(5) + ':0')), false);
  await assert.rejects(() => passwordCompromised(password, async () => new Response('unavailable', { status: 503 })),
    (e: AppError) => e.code === 'password_check_unavailable');
});

test('confirmed signup and resend are accepted without creating a code or changing the password', async () => {
  const f = await createFixture();
  try {
    const email = 'teacher@example.test';
    const duplicate = await f.authRequest('signup', { email, password: 'DifferentSignup!2026', data: { display_name: 'Replacement' } });
    assert.deepEqual(duplicate.identities, []);
    assert.notEqual(duplicate.id, teacherId);
    assert.deepEqual(await f.authRequest('resend', { email, type: 'signup' }), {});
    assert.equal(f.emailCodes.has(email), false);
    await assert.rejects(() => f.authRequest('verify', { email, token: '12345678', type: 'signup' }), AppError);
    assert.ok(await f.services.auth.signIn(email, 'FictionalTeacher!2026'));
    assert.equal(await f.services.auth.signIn(email, 'DifferentSignup!2026'), null);
    assert.deepEqual(await f.authRequest('resend', { email: 'unknown@example.test', type: 'signup' }), {});
    assert.equal(f.emailCodes.has('unknown@example.test'), false);
    await f.authRequest('recover', { email });
    assert.equal(f.emailCodes.get(email)?.type, 'recovery');
  } finally { await f.db.close(); }
});

test('upgrade preserves existing enrollment and class creation retries code collisions', async () => {
  const f = await createFixture(false);
  try {
    const batch = crypto.randomUUID();
    await accountAction(f.services, f.teacherToken, { action: 'prepare_roster', operation_id: batch, class_id: classId, rows: [{ username: 'existing.learner', first_name: 'Existing', last_name: 'Learner' }] });
    await accountAction(f.services, f.teacherToken, { action: 'process_roster', operation_id: batch });
    await f.db.exec(await readFile(new URL('../supabase/migrations/202610200002_entry_flows.sql', import.meta.url), 'utf8'));
    const student = (await f.services.store.one('lw_students', { username_key: 'existing.learner' }))!;
    assert.equal(student.enrollment_confirmed, true);
    assert.equal(student.issuing_teacher_id, teacherId);
    const original = f.services.store.insert;
    let collided = false;
    f.services.store.insert = async (table, row) => {
      if (table === 'lw_classes' && !collided) { collided = true; throw new AppError(409, 'duplicate', 'Code collision'); }
      return original(table, row);
    };
    const operation_id = crypto.randomUUID();
    const created = await accountAction(f.services, f.teacherToken, { action: 'create_class', operation_id, name: 'Retry class' });
    assert.match(created.class.code, /^[A-Z0-9]{6}$/);
    assert.equal(created.class.id, operation_id);
    assert.equal((await accountAction(f.services, f.teacherToken, { action: 'create_class', operation_id, name: 'Retry class' })).class.code, created.class.code);
  } finally { await f.db.close(); }
});

test('teacher signup requires verified email; onboarding retries preserve identity and reject students', async () => {
  const f = await createFixture();
  try {
    const email = 'new@example.test';
    await f.authRequest('signup', { email, password: 'FictionalTeacher!2026', data: { display_name: 'New Teacher' } });
    assert.equal(await f.services.auth.signIn(email, 'FictionalTeacher!2026'), null);
    await assert.rejects(() => f.authRequest('verify', { email, token: '00000000', type: 'signup' }), AppError);
    const verified = await f.authRequest('verify', { email, token: '12345678', type: 'signup' });
    await assert.rejects(() => accountAction(f.services, verified.access_token, { action: 'me' }), AppError);
    await assert.rejects(() => accountAction(f.services, verified.access_token, { action: 'onboard_teacher', display_name: 'New Teacher' }), AppError);
    const signedIn = (await f.services.auth.signIn(email, 'FictionalTeacher!2026'))!;
    const onboard = await accountAction(f.services, signedIn.access_token, { action: 'onboard_teacher', display_name: 'New Teacher' });
    assert.equal(onboard.role, 'teacher');
    await accountAction(f.services, signedIn.access_token, { action: 'onboard_teacher', display_name: 'Different' });
    const { profile } = await accountAction(f.services, signedIn.access_token, { action: 'me' });
    assert.equal(profile.display_name, 'New Teacher');
    assert.equal(profile.email, email);
    assert.deepEqual((await accountAction(f.services, signedIn.access_token, { action: 'classes' })).classes, []);
    const id = await f.services.auth.create('student@students.larowika.invalid', 'FictionalStudent!2026', { lw_role: 'student' });
    const student = await f.services.auth.signIn('student@students.larowika.invalid', 'FictionalStudent!2026');
    assert.ok(id);
    await assert.rejects(() => accountAction(f.services, student!.access_token, { action: 'onboard_teacher', display_name: 'Forged' }), AppError);
    const unverified = await f.services.auth.create('unverified@example.test', 'FictionalTeacher!2026', {});
    f.sessions.set('unverified', { id: unverified, email: 'unverified@example.test' });
    await assert.rejects(() => accountAction(f.services, 'unverified', { action: 'onboard_teacher', display_name: 'No' }), AppError);
  } finally { await f.db.close(); }
});

test('recovery codes expire, enforce cooldown, are one-time and replace passwords', async () => {
  const f = await createFixture();
  try {
    const email = 'teacher@example.test';
    await f.authRequest('recover', { email });
    await assert.rejects(() => f.authRequest('recover', { email }), (e: AppError) => e.status === 429);
    f.emailCodes.get(email)!.expires = Date.now() - 1;
    await assert.rejects(() => f.authRequest('verify', { email, token: '12345678', type: 'recovery' }), AppError);
    f.emailCodes.get(email)!.sent = 0;
    await f.authRequest('recover', { email });
    await assert.rejects(() => f.authRequest('verify', { email, token: '12345678', type: 'signup' }), AppError);
    const session = await f.authRequest('verify', { email, token: '12345678', type: 'recovery' });
    await assert.rejects(() => accountAction(f.services, session.access_token, { action: 'me' }), (e: AppError) => e.code === 'session_invalid');
    const oldSession = f.sessions.get(f.teacherToken)!;
    async function classCount(claims: object) {
      await f.db.query("select set_config('request.jwt.claim.sub',$1,false), set_config('request.jwt.claims',$2,false)", [teacherId, JSON.stringify(claims)]);
      await f.db.exec('set role authenticated');
      try { return (await f.db.query('select id from public.lw_classes')).rows.length; }
      finally { await f.db.exec('reset role'); }
    }
    assert.equal(await classCount(session.user), 0);
    assert.equal(await classCount(oldSession), 1);
    await assert.rejects(() => f.authRequest('verify', { email, token: '12345678', type: 'recovery' }), AppError);
    await f.authRequest('user', { password: 'FictionalReset!2026' }, session.access_token);
    await f.authRequest('logout?scope=global', {}, session.access_token);
    assert.equal(await f.services.auth.user(f.teacherToken), null);
    assert.equal(await classCount(oldSession), 0);
    f.sessions.set(f.teacherToken, oldSession); // A still-valid JWT can outlive the revoked provider session.
    await assert.rejects(() => accountAction(f.services, f.teacherToken, { action: 'me' }), (e: AppError) => e.code === 'session_invalid');
    assert.equal(await f.services.auth.signIn(email, 'FictionalTeacher!2026'), null);
    assert.ok(await f.services.auth.signIn(email, 'FictionalReset!2026'));
    assert.deepEqual(await f.authRequest('recover', { email: 'unknown@example.test' }), {});
  } finally { await f.db.close(); }
});

test('new imports gate enrollment, hide class details and atomically join only the issuing teacher', async () => {
  const f = await createFixture();
  try {
    const batch = crypto.randomUUID();
    await accountAction(f.services, f.teacherToken, { action: 'prepare_roster', operation_id: batch, class_id: classId, rows: [{ username: 'pending.learner', first_name: 'Maya', last_name: 'Santos' }] });
    await accountAction(f.services, f.teacherToken, { action: 'process_roster', operation_id: batch });
    const student = (await f.services.store.one('lw_students', { username_key: 'pending.learner' }))!;
    assert.equal(student.issuing_teacher_id, teacherId);
    assert.equal(student.enrollment_confirmed, false);
    const login = await studentAction(f.services, '', { action: 'login', username: student.username, password: await temporaryPassword(f.services.secret, student.id) }, 'test');
    const body = { action: 'change_password', current_password: await temporaryPassword(f.services.secret, student.id), new_password: 'FictionalReplacement!2026' };
    f.services.auth.passwordCompromised = async () => true;
    await assert.rejects(() => studentAction(f.services, login.session.access_token, body, 'test'), (e: AppError) => e.code === 'weak_password');
    f.services.auth.passwordCompromised = async () => { throw new AppError(503, 'password_check_unavailable', 'Unavailable'); };
    await assert.rejects(() => studentAction(f.services, login.session.access_token, body, 'test'), (e: AppError) => e.code === 'password_check_unavailable');
    assert.equal((await f.services.store.one('lw_students', { id: student.id }))?.password_version, student.password_version);
    f.services.auth.passwordCompromised = async () => false;
    assert.equal((await accountAction(f.services, login.session.access_token, { action: 'me' })).class, null);
    const classroom = (await f.services.store.one('lw_classes', { id: classId }))!;
    await assert.rejects(() => accountAction(f.services, login.session.access_token, { action: 'lookup_class', code: classroom.code }), AppError);
    const changed = await studentAction(f.services, login.session.access_token, { action: 'change_password', current_password: await temporaryPassword(f.services.secret, student.id), new_password: 'FictionalPersonal!2026' }, 'test');
    const token = changed.session.access_token;
    const other = (await f.services.store.one('lw_classes', { id: otherClassId }))!;
    await assert.rejects(() => accountAction(f.services, token, { action: 'join_class', code: other.code }), AppError);
    await f.db.query("select set_config('request.jwt.claim.sub',$1,false), set_config('request.jwt.claims',$2,false)", [student.auth_user_id, JSON.stringify({ session_id: changed.session.user.session_id, app_metadata: changed.session.user.app_metadata })]);
    assert.equal((await f.db.query<{ ready: boolean }>('select lw_student_ready() ready')).rows[0].ready, false);
    const lookup = await accountAction(f.services, token, { action: 'lookup_class', code: classroom.code.toLowerCase() });
    assert.equal(lookup.class.id, classId);
    await Promise.all([1,2].map(() => accountAction(f.services, token, { action: 'join_class', code: classroom.code })));
    const enrolled = await accountAction(f.services, token, { action: 'me' });
    assert.equal(enrolled.class.id, classId);
    assert.equal(enrolled.class.code, classroom.code);
    assert.equal((await f.db.query<{ ready: boolean }>('select lw_student_ready() ready')).rows[0].ready, true);
    const second = await f.services.store.insert('lw_classes', { teacher_id: teacherId, name: 'Another class' });
    await assert.rejects(() => accountAction(f.services, token, { action: 'join_class', code: second.code }), AppError);
    await assert.rejects(() => f.services.store.insert('lw_classes', { teacher_id: teacherId, name: 'Collision', code: classroom.code }));
    await assert.rejects(() => f.services.store.update('lw_students', { id: student.id }, { issuing_teacher_id: other.teacher_id }));
    await f.services.store.update('lw_classes', { id: classId }, { active: false });
    await assert.rejects(() => accountAction(f.services, token, { action: 'me' }), AppError);
  } finally { await f.db.close(); }
});
