import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture, classId } from './support.ts';
import { activityText, evaluateActivity, type Activity } from '../supabase/functions/_shared/activities.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';

const singleWord: Activity = {
  id: 'salita', mode: 'typed_answer', title: 'Isulat ang Salita', instructions: 'Sabihin ang salita.',
  items: [{ id: 'salita-1', prompt: 'Ano ito?', explanation: 'Isang halimbawa ng hinuha.', accepted: ['hinuha', 'palagay'] }],
};

test('spoken near matches are limited to a single edit on a longer word', () => {
  const voice = (answer: string, key = singleWord) => evaluateActivity(key, 0, answer, 'voice').correct;
  for (const answer of [' “HINUHA!” ', 'hinuah', 'hinuh', 'hinuhaa', 'hinuka', 'palagay']) assert.equal(voice(answer), true, answer);
  for (const answer of ['hinu', 'hinaka', 'hinuha po', 'iba']) assert.equal(voice(answer), false, answer);
  const withKey = (accepted: string[]): Activity => ({ ...singleWord, items: [{ ...singleWord.items[0], accepted }] });
  assert.equal(voice('uso', withKey(['aso'])), false);
  assert.equal(voice('mga bayat', withKey(['mga bata'])), false);
  assert.equal(evaluateActivity(singleWord, 0, 'hinuah').correct, false);
  assert.throws(() => voice('?!'));
  assert.throws(() => activityText('x'.repeat(301), 300));
  assert.throws(() => evaluateActivity({ ...singleWord, mode: 'multiple_choice' }, 0, 0, 'voice'));
});

for (const mode of ['typed_answer', 'spoken_answer'] as const) {
  test(`${mode}: a retry is ungraded, durable, idempotent, and limited to each current item`, async () => {
    const fixture = await createFixture();
    try {
      const batch = crypto.randomUUID();
      await accountAction(fixture.services, fixture.teacherToken, { action: 'prepare_roster', class_id: classId, operation_id: batch,
        rows: [{ username: 'voice.pilot', first_name: 'Fictional', last_name: 'Learner' }] });
      await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: batch });
      const credentials = await accountAction(fixture.services, fixture.teacherToken, { action: 'take_credentials', operation_id: batch });
      const login = await studentAction(fixture.services, '', { action: 'login', username: 'voice.pilot',
        password: credentials.credentials[0].temporary_password }, '127.0.0.1');
      const student = await fixture.services.store.one('lw_students', { username_key: 'voice.pilot' });
      assert.ok(student);
      await fixture.services.store.update('lw_students', { id: student.id }, { must_change_password: false, enrollment_confirmed: true });
      const token = login.session.access_token;
      const lessonId = crypto.randomUUID();
      const activity = { ...singleWord, mode, items: [...singleWord.items, { ...singleWord.items[0], id: 'salita-2' }] };
      const call = (identity: string, action: string, extra: Record<string, unknown> = {}) => learningAction(fixture.services, identity,
        { class_id: classId, lesson_id: lessonId, activity_id: activity.id, operation_id: crypto.randomUUID(), action, ...extra });
      await call(fixture.teacherToken, 'save_draft', { version: 0, content: { schema_version: 2, kind: 'game', title: 'Sagot sa boses',
        description: 'Subukan ang pagkilala sa isang salita.', pages: [], glossary: [], questions: [], activities: [activity] } });
      await call(fixture.teacherToken, 'publish', { version: 1 });
      const workspace = await call(token, 'workspace');
      assert.equal(workspace.voice_answers, true);
      assert.equal(workspace.lessons.find((lesson: { id: string }) => lesson.id === lessonId)?.content.activities[0].mode, mode);
      const opened = await call(token, 'start_activity');
      const attemptId = opened.activity_attempt.id;
      const speech = (index: number, response: string, operationId = crypto.randomUUID()) =>
        call(token, 'submit_activity', { attempt_id: attemptId, index, response, input_method: 'voice', operation_id: operationId });
      const retryOp = crypto.randomUUID();
      const first = await speech(0, 'wakas', retryOp);
      assert.equal(first.voice_retry, true);
      assert.equal(first.activity_attempt.voice_retry_index, 0);
      assert.equal(first.activity_attempt.state, 'active');
      assert.equal(first.activity_attempt.score, null);
      assert.deepEqual(first.activity_attempt.answers, []);
      assert.deepEqual(await speech(0, 'wakas', retryOp), first);
      assert.deepEqual((await call(token, 'operation_status', { operation_id: retryOp })).result, first);
      assert.equal((await call(token, 'start_activity')).activity_attempt.voice_retry_index, 0);

      const accepted = await speech(0, 'hinuah');
      assert.equal(accepted.activity_attempt.answers[0].correct, true);
      assert.equal(accepted.activity_attempt.voice_retry_index, null);
      await call(token, 'advance_activity', { attempt_id: attemptId });
      const attempts = await Promise.all([speech(1, 'iba'), speech(1, 'wakas')]);
      const final = attempts.find(result => !result.voice_retry);
      assert.equal(attempts.filter(result => result.voice_retry).length, 1);
      assert.ok(final);
      assert.equal(final.activity_attempt.complete, true);
      assert.equal(final.activity_attempt.score, 1);
      assert.equal(final.activity_attempt.answers[1].correct, false);
      const report = await call(fixture.teacherToken, 'report', { mode, completion: 'complete' });
      assert.equal(report.students[0].activity_attempts[0].mode, mode);
      await assert.rejects(() => speech(1, 'hinuha'), { code: 'operation_conflict' });
    } finally {
      await fixture.db.close();
    }
  });
}
