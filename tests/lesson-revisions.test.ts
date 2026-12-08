import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { classId, createFixture } from './support.ts';

let fixture: Awaited<ReturnType<typeof createFixture>>;
const students: Record<string, string> = {};
const lessonId = crypto.randomUUID();
const quizId = crypto.randomUUID();
const activity = {
  id: 'choose', title: 'Hanapin ang sagot', instructions: 'Pumili ng sagot.', mode: 'multiple_choice',
  items: [{ id: 'choice-1', prompt: 'Ano ang sagot?', choices: ['Una', 'Ikalawa', 'Ikatlo'], solution: 0, explanation: 'Unang sagot.' }],
};
const original = { title: 'Unang aralin', description: '', pages: [{ text: 'Unang pahina.' }, { text: 'Ikalawang pahina.' }],
  glossary: [], questions: [], schema_version: 2, activities: [activity] };
const revised = { ...original, title: 'Bagong pamagat', pages: [{ text: 'Bagong pahina.' }],
  activities: [{ ...activity, title: 'Bagong laro', items: [{ ...activity.items[0], choices: ['A', 'B', 'C'], solution: 1 }] }] };
const call = (token: string, body: Record<string, unknown>) =>
  learningAction(fixture.services, token, { class_id: classId, ...body });
const write = (action: string, extra: Record<string, unknown> = {}, id = lessonId) =>
  ({ action, lesson_id: id, operation_id: crypto.randomUUID(), ...extra });
const workspace = (token: string) => call(token, { action: 'workspace', supports_lesson_revisions: true });

before(async () => {
  fixture = await createFixture();
  const operation_id = crypto.randomUUID();
  const rows = ['started', 'offline', 'new', 'quiz'].map(name => ({ username: 'revision.' + name, first_name: 'Maya', last_name: 'Reyes' }));
  await accountAction(fixture.services, fixture.teacherToken, { action: 'prepare_roster', class_id: classId, operation_id, rows });
  await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id });
  const issued = await accountAction(fixture.services, fixture.teacherToken, { action: 'take_credentials', operation_id });
  for (const entry of issued.credentials) {
    const login = await studentAction(fixture.services, '', { action: 'login', username: entry.username, password: entry.temporary_password }, '127.0.0.1');
    await fixture.services.store.update('lw_students', { username_key: entry.username }, { must_change_password: false, enrollment_confirmed: true });
    students[entry.username.split('.')[1]] = login.session.access_token;
  }
});
after(async () => { await fixture?.db.close(); });

test('lesson revisions save privately, discard, publish in place and preserve reading and activity grading', async () => {
  const { teacherToken: teacher, otherToken } = fixture;
  await call(teacher, write('save_draft', { version: 0, content: original }));
  const initialPublish = write('publish', { version: 1 });
  await call(teacher, initialPublish);
  const initial = (await workspace(students.new)).lessons[0];
  await call(students.started, write('reading', { page: 0, complete: false, lesson_revision: 1 }));
  const queuedOffline = write('reading', { page: 1, complete: true, lesson_revision: 1 });
  const save = write('save_revision', { version: 1, content: revised });
  const saved = await call(teacher, save);
  assert.equal(saved.draft.content.title, original.title);
  assert.equal((await workspace(teacher)).drafts[0].revision_content.title, revised.title);
  assert.equal((await workspace(students.new)).lessons[0].content.title, original.title);
  assert.deepEqual(await call(teacher, save), saved);
  await assert.rejects(() => call(otherToken, save), { code: 'not_allowed' });
  await assert.rejects(() => call(students.new, save), { code: 'not_allowed' });

  const discarded = await call(teacher, write('discard_revision', { version: 2 }));
  assert.equal(discarded.draft.revision_content, null);
  assert.equal((await workspace(students.new)).lessons[0].content.title, original.title);
  await assert.rejects(() => call(teacher, write('save_revision', { version: 2, content: revised })), { code: 'operation_conflict' });

  const edits = await Promise.allSettled([
    call(teacher, write('save_revision', { version: 3, content: revised })),
    call(teacher, write('save_revision', { version: 3, content: revised })),
  ]);
  assert.equal(edits.filter(edit => edit.status === 'fulfilled').length, 1);
  const publish = write('publish_revision', { version: 4 });
  const result = await call(teacher, publish);
  assert.equal(result.lesson_revision, 2);
  assert.equal(result.draft.revision_content, null);
  assert.deepEqual(await call(teacher, publish), result);
  await call(teacher, initialPublish);
  await assert.rejects(() => call(teacher, write('publish_revision', { version: 4 })), { code: 'operation_conflict' });

  const latest = (await workspace(students.new)).lessons[0];
  assert.equal(latest.id, initial.id);
  assert.deepEqual(latest.published_at, initial.published_at);
  assert.equal(latest.lesson_revision, 2);
  assert.equal(latest.content.activities[0].items[0].solution, undefined);
  assert.equal((await workspace(students.started)).lessons[0].content.title, original.title);
  assert.equal((await call(students.new, { action: 'workspace' })).lessons[0].content.title, original.title, 'older clients receive the original revision until they have a pin');
  const downloads = { supports_lesson_revisions: true };
  const manifest = await call(students.new, { action: 'content_manifest', ...downloads });
  assert.equal(manifest.publications[0].lesson_revision, 2);
  const download = await call(students.new, { action: 'download_content', lesson_id: lessonId, lesson_revision: 2, ...downloads });
  assert.equal(download.checksum, manifest.publications[0].checksum);
  assert.equal(download.payload, JSON.stringify(latest));
  await assert.rejects(() => call(students.new, { action: 'download_content', lesson_id: lessonId, lesson_revision: 1, ...downloads }), { code: 'operation_conflict' });

  await call(students.offline, queuedOffline);
  assert.equal((await workspace(students.offline)).lessons[0].lesson_revision, 1);
  await assert.rejects(() => call(students.started, write('reading', { page: 0, complete: true, lesson_revision: 2 })), { code: 'operation_conflict' });
  await call(students.started, write('reading', { page: 1, complete: true, lesson_revision: 1 }));
  await call(students.new, write('reading', { page: 0, complete: true, lesson_revision: 2 }));
  for (const [name, revision, response] of [['started', 1, 0], ['new', 2, 1]] as const) {
    const start = await call(students[name], write('start_activity', { activity_id: activity.id, lesson_revision: revision }));
    const answer = await call(students[name], write('submit_activity', {
      activity_id: activity.id, attempt_id: start.activity_attempt.id, index: 0, response, lesson_revision: revision,
    }));
    assert.equal(answer.activity_attempt.score, 1);
    assert.equal(answer.activity_attempt.lesson_revision, revision);
  }
  const report = await call(teacher, { action: 'report', lesson_id: lessonId });
  assert.deepEqual(report.review_revisions[1].activities[0].items[0].choices, activity.items[0].choices);
  assert.deepEqual(report.lesson.content.activities[0].items[0].choices, revised.activities[0].items[0].choices);
  assert.deepEqual(report.students.flatMap((student: any) => student.activity_attempts.map((row: any) => [row.lesson_revision, row.score])).sort(), [[1, 1], [2, 1]]);
  for (const [name, revision, title, activityTitle] of [
    ['started', 1, original.title, activity.title], ['new', 2, revised.title, revised.activities[0].title],
  ] as const) {
    const learner = report.students.find((student: any) => student.username === 'revision.' + name);
    const detail = await call(teacher, { action: 'report', learner_id: learner.id });
    assert.deepEqual(detail.assessments[0], {
      lesson_id: lessonId, lesson_revision: revision, title, activity_title: activityTitle, mode: activity.mode, score: 1, total: 1,
    });
  }
});

test('an existing Pili-salita attempt keeps its original questions, score and publication order', async () => {
  const teacher = fixture.teacherToken;
  const oldQuiz = { title: 'Quiz', description: '', pages: [{ text: 'Basahin.' }], glossary: [],
    questions: [{ prompt: 'Ano ang sagot?', choices: ['Una', 'Ikalawa', 'Ikatlo'], correct: 0, explanation: 'Una.' }] };
  await call(teacher, write('save_draft', { version: 0, content: oldQuiz }, quizId));
  await call(teacher, write('publish', { version: 1 }, quizId));
  await call(students.quiz, write('reading', { page: 0, complete: true, lesson_revision: 2 }));
  await call(students.quiz, write('reading', { page: 0, complete: true, lesson_revision: 1 }, quizId));
  const first = await call(students.quiz, write('start_attempt', { lesson_revision: 1 }, quizId));
  const newQuiz = { ...oldQuiz, questions: [{ ...oldQuiz.questions[0], correct: 2 }] };
  await call(teacher, write('save_revision', { version: 1, content: newQuiz }, quizId));
  await call(teacher, write('publish_revision', { version: 2 }, quizId));
  const answer = await call(students.quiz, write('answer', { lesson_revision: 1, index: 0, choice: 0 }, quizId));
  assert.equal(answer.attempt.id, first.attempt.id);
  assert.equal(answer.attempt.score, 1);
  assert.equal(answer.attempt.lesson_revision, 1);
  await call(students.new, write('reading', { page: 0, complete: true, lesson_revision: 2 }, quizId));
  const latest = await call(students.new, write('answer', { lesson_revision: 2, index: 0, choice: 2 }, quizId));
  assert.equal(latest.attempt.score, 1);
  assert.equal(latest.attempt.lesson_revision, 2);
  assert.deepEqual((await workspace(students.new)).lessons.map((lesson: any) => lesson.id), [lessonId, quizId]);
});
