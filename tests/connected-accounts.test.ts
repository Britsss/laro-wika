import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture, classId, otherClassId } from './support.ts';
import { handler } from '../supabase/functions/_shared/http.ts';

test('connected account HTTP isolation preserves owner handoffs, resets, lessons and reports', async () => {
  const f = await createFixture();
  const call = async (endpoint: 'account-api' | 'learning-api' | 'student-session', token: string, body: object) => {
    const response = await handler(f.services, endpoint, [])(new Request('https://fictional/' + endpoint, {
      method: 'POST', headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' }, body: JSON.stringify(body),
    }));
    return { status: response.status, data: await response.json() };
  };
  try {
    const operation_id = crypto.randomUUID();
    const username = 'connected.fictional';
    assert.equal((await call('account-api', f.teacherToken, { action: 'prepare_roster', operation_id, class_id: classId, rows: [{ username, first_name: 'Fictional', last_name: 'Test' }] })).status, 200);
    assert.equal((await call('account-api', f.teacherToken, { action: 'process_roster', operation_id })).status, 200);
    for (const action of ['process_roster', 'take_credentials', 'roster_status']) {
      assert.equal((await call('account-api', f.otherToken, { action, operation_id })).status, 403, action);
    }
    for (const [owner, foreign, ownClass] of [[f.teacherToken, f.otherToken, classId], [f.otherToken, f.teacherToken, otherClassId]]) {
      assert.equal((await call('account-api', owner, { action: 'students', class_id: ownClass })).status, 200);
      assert.equal((await call('account-api', foreign, { action: 'students', class_id: ownClass })).status, 403);
      assert.equal((await call('learning-api', owner, { action: 'workspace', class_id: ownClass })).status, 200);
      assert.equal((await call('learning-api', foreign, { action: 'workspace', class_id: ownClass })).status, 403);
    }
    const handoff = await call('account-api', f.teacherToken, { action: 'take_credentials', operation_id });
    assert.equal(handoff.status, 200, 'foreign attempt did not consume owner handoff');
    assert.equal((await call('account-api', f.teacherToken, { action: 'take_credentials', operation_id })).status, 409);
    const student = (await f.services.store.one('lw_students', { username_key: username }))!;
    const login = await call('student-session', '', { action: 'login', username, password: handoff.data.credentials[0].temporary_password });
    const password = 'FictionalConnected!2026';
    const changed = await call('student-session', login.data.session.access_token, { action: 'change_password', current_password: handoff.data.credentials[0].temporary_password, new_password: password });
    assert.equal(changed.status, 200);
    const classroom = (await f.services.store.one('lw_classes', { id: classId }))!;
    assert.equal((await call('account-api', changed.data.session.access_token, { action: 'join_class', code: classroom.code })).status, 200);

    const lesson_id = crypto.randomUUID();
    const content = { title: 'Fictional account acceptance', description: '', pages: [{ text: 'Nagtulungan ang mga bata.' }], glossary: [], questions: [] };
    assert.equal((await call('learning-api', f.teacherToken, { action: 'save_draft', class_id: classId, lesson_id, operation_id: crypto.randomUUID(), version: 0, content })).status, 200);
    for (const action of ['save_draft', 'publish', 'report']) {
      assert.equal((await call('learning-api', f.otherToken, { action, class_id: classId, lesson_id, operation_id: crypto.randomUUID(), version: 1, content })).status, 403, action);
    }
    assert.equal((await call('learning-api', f.teacherToken, { action: 'publish', class_id: classId, lesson_id, operation_id: crypto.randomUUID(), version: 1 })).status, 200);
    assert.equal((await call('learning-api', f.teacherToken, { action: 'report', class_id: classId, lesson_id })).status, 200);
    const otherWorkspace = await call('learning-api', f.otherToken, { action: 'workspace', class_id: otherClassId });
    assert.equal(otherWorkspace.data.lessons.length, 0);
    assert.equal(otherWorkspace.data.drafts.length, 0);

    const resetRequest = { action: 'reset_password', student_id: student.id, operation_id: crypto.randomUUID() };
    assert.equal((await call('account-api', f.otherToken, resetRequest)).status, 403);
    // A denied reset must not rotate the student's valid password.
    assert.equal((await call('student-session', '', { action: 'login', username, password })).status, 200);
    const reset = await call('account-api', f.teacherToken, resetRequest);
    assert.equal(reset.status, 200);
    assert.equal(reset.data.credentials.length, 1);
    const retry = await call('account-api', f.teacherToken, resetRequest);
    assert.deepEqual(retry.data, { delivered: true, credentials: [] });
    assert.equal((await call('account-api', changed.data.session.access_token, { action: 'me' })).status, 401);
    assert.equal((await call('student-session', '', { action: 'login', username, password })).status, 401);
    const replacement = await call('student-session', '', { action: 'login', username, password: reset.data.credentials[0].temporary_password });
    assert.equal(replacement.status, 200);
    assert.equal(replacement.data.must_change_password, true);
  } finally { await f.db.close(); }
});
