import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createFixture, classId, teacherId, secret } from './support.ts';
import { temporaryPassword } from '../supabase/functions/_shared/contracts.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';

const migration = new URL('../supabase/migrations/20261113035138_shorter_temporary_passwords.sql', import.meta.url);
function assertShort(password: string) {
  assert.equal(password.length, 12);
  assert.match(password, /^[ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz2-9!@#$]{12}$/);
  for (const category of [/[A-Z]/, /[a-z]/, /[2-9]/, /[!@#$]/]) assert.match(password, category);
}

test('short passwords have all categories, deterministic independent derivations and no fixed prefix', async () => {
  const values = new Set<string>();
  for (let i = 0; i < 256; i++) {
    const password = await temporaryPassword(secret, `student-${i}`);
    assertShort(password);
    assert.equal(password, await temporaryPassword(secret, `student-${i}`));
    values.add(password);
  }
  assert.equal(values.size, 256);
  const original = await temporaryPassword(secret, 'student-0');
  assert.notEqual(original, await temporaryPassword(secret + '-changed', 'student-0'));
  assert.notEqual(original, await temporaryPassword(secret, 'student-0', 2));
  assert.notEqual(original, await temporaryPassword(secret, 'student-0', 1, 1));
  // Freeze the historical algorithm independently of the implementation.
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const bytes = new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode('student:student-0:1')));
  assert.equal(await temporaryPassword(secret, 'student-0', 1, 1), 'Lw!' + Buffer.from(bytes.slice(0, 18)).toString('hex'));
  await assert.rejects(temporaryPassword('short', 'student-0'));
  await assert.rejects(temporaryPassword(secret, 'student-0', 1, 3));
});

test('migration preserves legacy handoff, interrupted Auth provisioning and pending/complete reset retries', async () => {
  const f = await createFixture(true, true, false);
  const account = (body: Record<string, unknown>) => accountAction(f.services, f.teacherToken, body);
  async function prepare(username: string) {
    const id = crypto.randomUUID();
    await account({ action: 'prepare_roster', operation_id: id, class_id: classId,
      rows: [{ username, first_name: 'Fictional', last_name: 'Learner' }] });
    return id;
  }
  try {
    const handoff = await prepare('legacy.handoff');
    await account({ action: 'process_roster', operation_id: handoff });
    const interrupted = await prepare('legacy.interrupted');
    f.failures.afterAuth = 1;
    await account({ action: 'process_roster', operation_id: interrupted });
    const untouched = await prepare('legacy.unprovisioned');
    const resets: Array<{ id: string; studentId: string; username: string; password: string }> = [];
    for (const state of ['pending', 'complete']) {
      const username = `legacy.${state}`;
      const batch = await prepare(username);
      await account({ action: 'process_roster', operation_id: batch });
      const student = (await f.services.store.one('lw_students', { username }))!;
      const id = crypto.randomUUID();
      const op = await f.services.store.rpc('lw_begin_reset', { p_id: id, p_student: student.id, p_teacher: teacherId });
      const password = await temporaryPassword(secret, student.id, op.password_version, 1);
      await f.services.auth.setPassword(student.auth_user_id, password, { lw_password_version: op.password_version });
      if (state === 'complete') await f.services.store.rpc('lw_finish_reset', { p_id: id, p_teacher: teacherId });
      resets.push({ id, studentId: student.id, username, password });
    }
    await f.db.exec(await readFile(migration, 'utf8'));
    for (const batch of [handoff, interrupted, untouched]) {
      await account({ action: 'process_roster', operation_id: batch });
      const result = await account({ action: 'take_credentials', operation_id: batch });
      assert.equal(result.credentials.length, 1);
      const credential = result.credentials[0];
      assert.equal(credential.temporary_password.length, 39);
      assert.deepEqual(Object.keys(credential).sort(), ['temporary_password', 'username']);
      const login = await studentAction(f.services, '', { action: 'login', username: credential.username, password: credential.temporary_password }, credential.username);
      assert.ok(login.session.access_token);
      await assert.rejects(account({ action: 'take_credentials', operation_id: batch }));
    }
    for (const reset of resets) {
      const body = { action: 'reset_password', operation_id: reset.id, student_id: reset.studentId };
      const result = await account(body);
      assert.equal(result.credentials[0].temporary_password, reset.password);
      assert.ok((await studentAction(f.services, '', { action: 'login', username: reset.username, password: reset.password }, reset.username)).session.access_token);
      assert.deepEqual((await account(body)).credentials, []);
      const next = await account({ ...body, operation_id: crypto.randomUUID() });
      assertShort(next.credentials[0].temporary_password);
      await assert.rejects(studentAction(f.services, '', { action: 'login', username: reset.username, password: reset.password }, reset.username));
    }
    const fresh = await prepare('short.new');
    await account({ action: 'process_roster', operation_id: fresh });
    const created = await account({ action: 'take_credentials', operation_id: fresh });
    assertShort(created.credentials[0].temporary_password);
    const learner = await studentAction(f.services, '', { action: 'login', username: 'short.new', password: created.credentials[0].temporary_password }, 'short.new');
    assert.equal(learner.must_change_password, true);
    const changed = await studentAction(f.services, learner.session.access_token, { action: 'change_password', current_password: created.credentials[0].temporary_password, new_password: 'FictionalPersonal!2026' }, 'short.new');
    const student = (await f.services.store.one('lw_students', { username: 'short.new' }))!;
    assert.equal(student.must_change_password, false);
    await account({ action: 'reset_password', operation_id: crypto.randomUUID(), student_id: student.id });
    await assert.rejects(accountAction(f.services, changed.session.access_token, { action: 'me' }));
  } finally { await f.db.close(); }
});
