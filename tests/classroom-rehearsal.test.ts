import { test } from 'node:test';
import assert from 'node:assert/strict';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { classId, createFixture } from './support.ts';

test('a class reconnecting together receives one correctly attributed result per learner', async () => {
  const fixture = await createFixture();
  try {
    const { services, teacherToken } = fixture;
    const rows = Array.from({ length: 30 }, (_, index) => ({
      username: 'pilot.' + String(index + 1).padStart(2, '0'),
      first_name: 'Fictional', last_name: 'Learner ' + (index + 1),
    }));
    const roster = crypto.randomUUID();
    const teacher = (body: Record<string, unknown>) => accountAction(services, teacherToken, body);
    await teacher({ action: 'prepare_roster', class_id: classId, rows, operation_id: roster });
    let completed = 0;
    while (completed < rows.length) {
      const { batch } = await teacher({ action: 'process_roster', operation_id: roster });
      assert.ok(batch.completed > completed, 'roster provisioning must advance');
      completed = batch.completed;
    }
    const { credentials } = await teacher({ action: 'take_credentials', operation_id: roster });
    assert.equal(credentials.length, rows.length);
    const classroom = await services.store.one('lw_classes', { id: classId });
    const lesson_id = crypto.randomUUID();
    const learn = (token: string, action: string, fields = {}) =>
      learningAction(services, token, { class_id: classId, lesson_id, action, operation_id: crypto.randomUUID(), ...fields });
    const content = {
      title: 'Ang Aklat', description: '', pages: [{ text: 'Binasa ni Ana ang aklat.' }], glossary: [],
      questions: [
        { prompt: 'Sino ang nagbasa?', choices: ['Ana', 'Lito', 'Nena'], correct: 0, explanation: 'Si Ana ang nagbasa.' },
        { prompt: 'Ano ang binasa?', choices: ['Liham', 'Aklat', 'Tula'], correct: 1, explanation: 'Aklat ang binasa.' },
      ],
    };
    await learn(teacherToken, 'save_draft', { version: 0, content });
    await learn(teacherToken, 'publish', { version: 1 });
    const learners = await Promise.all(credentials.map(async (entry: { username: string; temporary_password: string }) => {
      const session = (token: string, body: Record<string, unknown>) => studentAction(services, token, body, 'school-fixture');
      const login = await session('', { action: 'login', username: entry.username, password: entry.temporary_password });
      const changed = await session(login.session.access_token, {
        action: 'change_password', current_password: entry.temporary_password, new_password: crypto.randomUUID() + 'Aa!',
      });
      const token = changed.session.access_token;
      await accountAction(services, token, { action: 'join_class', code: classroom!.code });
      await learn(token, 'download_content');
      await learn(token, 'reading', { page: 0, complete: true });
      await learn(token, 'start_attempt');
      await learn(token, 'answer', { index: 0, choice: 0 });
      return { token, username: entry.username, finalAnswer: { operation_id: crypto.randomUUID(), index: 1, choice: 0 } };
    }));
    // Drop the final replies, then replay the original operation IDs as a class.
    await Promise.all(learners.map(l => learn(l.token, 'answer', l.finalAnswer)));
    const receipts = await Promise.all(learners.map(l => learn(l.token, 'answer', l.finalAnswer)));
    const { students } = await learn(teacherToken, 'report');
    assert.equal(students.length, rows.length);
    assert.equal((await services.store.many('lw_attempts', { lesson_id })).length, rows.length);
    for (const [i, learner] of learners.entries()) {
      const row = students.find((s: { username: string }) => s.username === learner.username);
      const attempt = receipts[i].attempt;
      assert.equal(attempt.complete, true);
      assert.equal(attempt.score, 1);
      assert.equal(attempt.answers.length, 2);
      assert.equal(row?.attempt.id, attempt.id, learner.username);
      assert.equal(row.attempt.score, attempt.score);
    }
  } finally {
    await fixture.db.close();
  }
});
