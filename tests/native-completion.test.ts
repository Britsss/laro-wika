import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { handler } from '../supabase/functions/_shared/http.ts';
import { createFixture, classId } from './support.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { validateLesson } from '../supabase/functions/_shared/learning-contracts.ts';
import { MODE_FIXTURES } from '../tests/mode-fixtures.ts';
let f: Awaited<ReturnType<typeof createFixture>>, token = '', studentId = '';
const account = (t: string, b: any) => accountAction(f.services, t, b);
const learning = (t: string, b: any) => learningAction(f.services, t, { class_id: classId, ...b });
before(async () => {
  f = await createFixture();
  const id = crypto.randomUUID();
  await account(f.teacherToken, { action: 'prepare_roster', operation_id: id, class_id: classId,
    rows: [{ username: 'native.student', first_name: 'Fictional', last_name: 'Learner' }] });
  await account(f.teacherToken, { action: 'process_roster', operation_id: id });
  const c = await account(f.teacherToken, { action: 'take_credentials', operation_id: id });
  const login = await studentAction(f.services, '', { action: 'login', username: 'native.student', password: c.credentials[0].temporary_password }, '127.0.0.1');
  token = login.session.access_token;
  studentId = (await f.services.store.one('lw_students', { username_key: 'native.student' }))!.id;
});
after(async () => f?.db.close());
test('profile defaults, readiness, ownership, receipts and immutable roster fields', async () => {
  assert.equal((await account(token, { action: 'me' })).profile.display_name, 'Fictional Learner');
  const body = { action: 'update_student_nickname', nickname: '  Kaibigang Addie  ', operation_id: crypto.randomUUID(), student_id: 'ignored', first_name: 'Forbidden' };
  await assert.rejects(() => account(token, body));
  await f.services.store.update('lw_students', { id: studentId }, { must_change_password: false, enrollment_confirmed: true, display_name: 'Legacy alias' });
  assert.deepEqual(await account(token, body), { nickname: 'Kaibigang Addie' });
  assert.deepEqual(await account(token, body), { nickname: 'Kaibigang Addie' });
  await assert.rejects(() => account(token, { ...body, nickname: 'Changed' }));
  await assert.rejects(() => account(f.teacherToken, body));
  await assert.rejects(() => account(f.otherToken, body));
  for (const name of [null, 'x'.repeat(121), 'bad\nname'])
    await assert.rejects(() => account(token, { ...body, operation_id: crypto.randomUUID(), nickname: name }));
  const profile = (await account(token, { action: 'me' })).profile;
  assert.equal(profile.first_name, 'Fictional'); assert.equal(profile.username, 'native.student');
  assert.equal(profile.display_name, 'Fictional Learner');
  assert.equal(profile.nickname, 'Kaibigang Addie');
  const roster = await account(f.teacherToken, { action: 'students', class_id: classId });
  const learner = roster.students.find((row: any) => row.id === studentId);
  assert.equal(learner.display_name, 'Fictional Learner');
  assert.equal(learner.nickname, undefined);
  await assert.rejects(() => account(token, { action: 'update_student_profile', display_name: 'Replacement', operation_id: crypto.randomUUID() }));
  assert.deepEqual(await account(token, { ...body, nickname: '   ', operation_id: crypto.randomUUID() }), { nickname: '' });
  assert.equal((await account(token, { action: 'me' })).profile.nickname, '');
  assert.equal((await f.services.store.one('lw_students', { id: studentId }))!.display_name, 'Legacy alias');
  await f.db.exec('set role authenticated');
  await assert.rejects(() => f.db.exec(`select public.lw_update_student_profile('${studentId}',1,'{}')`));
  await assert.rejects(() => f.db.exec(`update public.lw_students set display_name='Bypass'`));
  await f.db.exec('reset role');
});
test('standalone games publish, play all nine modes without reading and never inflate lesson badges', async () => {
  const games = MODE_FIXTURES.map(entry => entry.content);
  const typed = games.find(game => game.activities![0].mode === 'typed_answer')!;
  games.push({ ...typed, activities: [{ ...typed.activities![0], mode: 'spoken_answer' }] });
  for (const game of games) {
    const activity = structuredClone(game.activities![0]);
    const content = { ...game, kind: 'game' as const, pages: [], glossary: [], activities: [activity] };
    assert.equal(validateLesson(content, true).kind, 'game');
    const lesson_id = crypto.randomUUID();
    const op = (action: string, extra: any = {}) => ({ action, lesson_id, operation_id: crypto.randomUUID(), ...extra });
    await learning(f.teacherToken, op('save_draft', { version: 0, content }));
    await assert.rejects(() => learning(token, op('start_activity', { activity_id: activity.id })));
    await assert.rejects(() => learning(f.otherToken, op('publish', { version: 1 })));
    const publish = op('publish', { version: 1 });
    await learning(f.teacherToken, publish); await learning(f.teacherToken, publish);
    const publicLesson = (await learning(token, { action: 'workspace' })).lessons.find((l: any) => l.id === lesson_id);
    assert.equal(publicLesson.content.kind, 'game'); assert.deepEqual(publicLesson.content.pages, []);
    for (const key of ['solution', 'accepted', 'explanation', 'example', 'rationales', 'meaning'])
      assert.equal(publicLesson.content.activities[0].items[0][key], undefined);
    await assert.rejects(() => learning(token, op('reading', { page: 0, complete: true })));
    const started = await learning(token, op('start_activity', { activity_id: activity.id }));
    const item = activity.items[0];
    const response = activity.mode === 'typing' ? item.solution[0] : ['typed_answer','spoken_answer'].includes(activity.mode) ? item.accepted[0] : item.solution;
    const answer = op('submit_activity', { activity_id: activity.id, attempt_id: started.activity_attempt.id, index: 0, response });
    const result = await learning(token, answer);
    assert.equal(result.activity_attempt.complete, true, activity.mode);
    assert.equal(result.activity_attempt.kind, 'assessment');
    assert.ok(result.activity_attempt.score > 0);
    const replay = await learning(token, op('start_activity', { activity_id: activity.id, practice: true }));
    const practice = await learning(token, op('submit_activity', {
      activity_id: activity.id, attempt_id: replay.activity_attempt.id, index: 0,
      response: activity.mode === 'flashcard' ? 'review' : response,
    }));
    assert.equal(practice.activity_attempt.kind, 'practice');
    assert.equal(practice.activity_attempt.score, null);
    assert.deepEqual(await learning(token, answer), result);
    assert.deepEqual((await learning(token, { action: 'operation_status', operation_id: answer.operation_id })).result, result);
    const report = await learning(f.teacherToken, { action: 'report', lesson_id, completion: 'complete' });
    assert.equal(report.students.length, 1); assert.equal(report.students[0].reading, null);
    assert.equal((await learning(f.teacherToken, { action: 'report', lesson_id, completion: 'unfinished' })).students.length, 0);
  }
  const ws = await learning(token, { action: 'workspace' });
  assert.equal(ws.reading.length, 0); assert.equal(ws.attempts.length, 0);
  assert.deepEqual(ws.achievement_counts, { reading: 0, activity: 0, flashcard: 1, timed: 1, story: 1, matching: 2, sentence: 1, written: 1, spoken: 1, variety: 8, lesson_pair: 0 });
  assert.deepEqual(ws.achievements.map((award: any) => award.achievement_id).sort(),
    ['flashcard_1', 'matching_1', 'sentence_1', 'spoken_1', 'story_1', 'timed_1', 'variety_3', 'variety_5', 'variety_7', 'written_1']);
});
test('standalone structural rules reject mixed content and keep legacy reading requirements', () => {
  const base = MODE_FIXTURES[0].content;
  assert.throws(() => validateLesson({ ...base, kind: 'game' }, true));
  assert.throws(() => validateLesson({ ...base, kind: 'game', pages: [], activities: [] }, true));
  assert.throws(() => validateLesson({ ...base, pages: [] }, true));
  assert.throws(() => validateLesson({ ...base, kind: 'unknown' }, true));
  assert.ok(validateLesson(base, true).pages.length);
});
test('avatars and shared nicknames persist across sign-in while teacher reports retain distinct enrolled names', async () => {
  const rosterId = crypto.randomUUID();
  await account(f.teacherToken, { action: 'prepare_roster', operation_id: rosterId, class_id: classId,
    rows: [{ username: 'avatar.student', first_name: 'Test', last_name: 'Avatar' }] });
  await account(f.teacherToken, { action: 'process_roster', operation_id: rosterId });
  const { credentials } = await account(f.teacherToken, { action: 'take_credentials', operation_id: rosterId });
  const login = async () => (await studentAction(f.services, '', { action: 'login',
    username: 'avatar.student', password: credentials[0].temporary_password }, '127.0.0.1')).session.access_token;
  const studentToken = await login();
  const student = (await account(studentToken, { action: 'me' })).profile;
  assert.equal(student.avatar_id, 'mariella');
  const newAvatar = (avatar_id: unknown) => ({ action: 'update_student_avatar', avatar_id, operation_id: crypto.randomUUID() });
  await assert.rejects(() => account(studentToken, newAvatar('addie')), { code: 'not_allowed' });
  await f.services.store.update('lw_students', { id: student.id }, { must_change_password: false, enrollment_confirmed: true });
  for (const invalid of ['unknown', { path: 'addie' }, null])
    await assert.rejects(() => account(studentToken, newAvatar(invalid)), { code: 'avatar_id' });
  await assert.rejects(() => account(f.teacherToken, newAvatar('addie')), { code: 'not_allowed' });
  const deniedAvatar = await handler(f.services, 'account-api', [])(new Request('http://localhost/account-api', {
    method: 'POST', headers: { authorization: 'Bearer ' + f.teacherToken }, body: JSON.stringify(newAvatar('addie')),
  }));
  assert.equal(deniedAvatar.status, 403);
  assert.deepEqual(await deniedAvatar.json(), { error: {
    code: 'not_allowed', message: 'Hindi mapalitan ang avatar gamit ang account na ito. Humingi ng tulong sa guro.',
  } });
  const selection = { ...newAvatar('addie'), student_id: studentId, display_name: 'Ignored' };
  assert.deepEqual(await account(studentToken, selection), { avatar_id: 'addie' });
  assert.deepEqual(await account(studentToken, selection), { avatar_id: 'addie' });
  await assert.rejects(() => account(studentToken, { ...selection, avatar_id: 'irah' }), { code: 'operation_conflict' });

  for (const t of [token, studentToken])
    await account(t, { action: 'update_student_nickname', nickname: 'Mia', operation_id: crypto.randomUUID() });
  const { students } = await account(f.teacherToken, { action: 'students', class_id: classId });
  const { learner_list } = await learning(f.teacherToken, { action: 'report' });
  for (const rows of [students, learner_list]) {
    for (const [id, name] of [[studentId, 'Fictional Learner'], [student.id, 'Test Avatar']]) {
      const row = rows.find((entry: any) => entry.id === id);
      assert.equal(row.first_name + ' ' + row.last_name, name);
      assert.equal(row.nickname, undefined);
    }
  }
  const secondToken = await login();
  const refreshed = (await account(secondToken, { action: 'me' })).profile;
  assert.equal(refreshed.nickname, 'Mia');
  assert.equal(refreshed.avatar_id, 'addie');
  assert.equal(refreshed.display_name, student.display_name);
  assert.equal(refreshed.class_id, student.class_id);
  assert.equal((await account(token, { action: 'me' })).profile.avatar_id, 'mariella');
  assert.deepEqual(await studentAction(f.services, secondToken, { action: 'logout' }), { signed_out: true });
  assert.equal((await account(await login(), { action: 'me' })).profile.avatar_id, 'addie');
  await f.db.exec('set role authenticated');
  try {
    await assert.rejects(() => f.db.exec(`update public.lw_students set avatar_id='irah' where id='${student.id}'`));
  } finally {
    await f.db.exec('reset role');
  }
  await assert.rejects(() => f.services.store.update('lw_students', { id: student.id }, { avatar_id: 'unknown' }));
});
