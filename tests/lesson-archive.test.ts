import { test } from 'node:test';
import assert from 'node:assert/strict';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { classId, createFixture } from './support.ts';

test('archiving blocks student access and writes, preserves reports, and restores the original lesson', async (t) => {
  const fixture = await createFixture();
  t.after(() => fixture.db.close());
  const { services, teacherToken: teacher, otherToken } = fixture;
  const roster = { class_id: classId, operation_id: crypto.randomUUID() };
  await accountAction(services, teacher, { action: 'prepare_roster', ...roster,
    rows: [{ username: 'archive.learner', first_name: 'Maya', last_name: 'Reyes' }] });
  await accountAction(services, teacher, { action: 'process_roster', ...roster });
  const { credentials } = await accountAction(services, teacher, { action: 'take_credentials', ...roster });
  const login = await studentAction(services, '', { action: 'login', username: credentials[0].username,
    password: credentials[0].temporary_password }, '127.0.0.1');
  await services.store.update('lw_students', { username_key: 'archive.learner' }, { must_change_password: false, enrollment_confirmed: true });
  const student = login.session.access_token;
  const profile = await services.store.one('lw_students', { username_key: 'archive.learner' });
  const lessonId = crypto.randomUUID();
  const activity = { id: 'pili', title: 'Piliin', mode: 'multiple_choice', instructions: 'Pumili ng sagot.',
    items: [{ id: 'one', prompt: 'Ano ang sagot?', choices: ['Una', 'Ikalawa', 'Ikatlo'], solution: 0, explanation: 'Una.' }] };
  const content = { title: 'Babasa tayo', pages: [{ text: 'May bagong kuwento.' }], description: '',
    glossary: [], questions: [], schema_version: 2, activities: [activity] };
  const call = (token: string, body: Record<string, unknown>) => learningAction(services, token, { class_id: classId, ...body });
  const write = (action: string, fields: Record<string, unknown> = {}, id = lessonId) =>
    ({ action, lesson_id: id, operation_id: crypto.randomUUID(), ...fields });
  const studentWorkspace = () => call(student, { action: 'workspace', supports_lesson_revisions: true });
  const teacherWorkspace = () => call(teacher, { action: 'workspace', supports_lesson_archive: true });

  await call(teacher, write('save_draft', { version: 0, content }));
  await call(teacher, write('publish', { version: 1 }));
  const original = (await studentWorkspace()).lessons[0];
  const reading = write('reading', { page: 0, complete: true });
  const bookmark = await call(student, reading);
  const start = await call(student, write('start_activity', { activity_id: activity.id }));
  const answer = write('submit_activity', { attempt_id: start.activity_attempt.id, activity_id: activity.id, index: 0, response: 0 });
  await call(teacher, write('save_revision', { version: 1, content: { ...content, title: 'Bagong pamagat' } }));
  const archive = write('archive_lesson', { version: 2 });
  await assert.rejects(() => call(otherToken, archive), { code: 'not_allowed' });
  await assert.rejects(() => call(student, archive), { code: 'not_allowed' });
  const archived = await call(teacher, archive);
  assert.ok(archived.publication.archived_at);
  assert.deepEqual(await call(teacher, archive), archived);
  assert.deepEqual(await call(student, reading), bookmark);
  assert.equal(archived.draft.revision_content.title, 'Bagong pamagat');

  const teacherView = await teacherWorkspace();
  assert.equal(teacherView.supports_lesson_archive, true);
  assert.equal(new Date(teacherView.drafts[0].archived_at).getTime(), new Date(archived.draft.archived_at).getTime());
  assert.equal((await call(teacher, { action: 'workspace' })).drafts.length, 0);
  const studentView = await studentWorkspace();
  assert.deepEqual(studentView.lessons, []);
  assert.deepEqual(studentView.archived_lesson_ids, [lessonId]);
  assert.equal(studentView.achievement_counts.reading, 1);
  assert.deepEqual((await call(student, { action: 'content_manifest' })).publications, []);
  await assert.rejects(() => call(student, { action: 'download_content', lesson_id: lessonId }), { code: 'lesson_archived' });
  await assert.rejects(() => call(student, answer), { code: 'lesson_archived' });
  const newReading = write('reading', { page: 0, complete: true });
  await assert.rejects(() => services.store.rpc('lw_learning_write', { p_actor: profile!.auth_user_id,
    p_version: profile!.password_version, p_action: newReading.action, p_body: newReading }), { code: 'lesson_archived' });
  const report = await call(teacher, { action: 'report', lesson_id: lessonId });
  assert.equal(report.lesson.id, lessonId);
  assert.equal(report.students[0].reading.complete, true);

  const restored = await call(teacher, write('restore_lesson', { version: 3 }));
  assert.equal(restored.draft.archived_at, null);
  assert.equal(restored.draft.revision_content.title, 'Bagong pamagat');
  assert.deepEqual((await studentWorkspace()).lessons[0], original);
  assert.equal((await call(student, answer)).activity_attempt.score, 1);
  await call(teacher, archive);
  assert.equal((await studentWorkspace()).lessons[0].id, lessonId);
});
