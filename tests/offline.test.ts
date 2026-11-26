import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createFixture, classId, otherClassId } from './support.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { MODE_FIXTURES } from '../tests/mode-fixtures.ts';

let f: Awaited<ReturnType<typeof createFixture>>, token = '', studentId = '';
const id = crypto.randomUUID();
const call = (t: string, body: any) => learningAction(f.services, t, { class_id: classId, ...body });
before(async () => {
  f = await createFixture();
  const operation_id = crypto.randomUUID();
  await accountAction(f.services, f.teacherToken, { action: 'prepare_roster', class_id: classId, operation_id, rows: [{ username: 'offline.student', first_name: 'Fictional', last_name: 'Learner' }] });
  await accountAction(f.services, f.teacherToken, { action: 'process_roster', operation_id });
  const c = await accountAction(f.services, f.teacherToken, { action: 'take_credentials', operation_id });
  token = (await studentAction(f.services, '', { action: 'login', username: 'offline.student', password: c.credentials[0].temporary_password }, '127.0.0.1')).session.access_token;
  studentId = (await f.services.store.one('lw_students', { username_key: 'offline.student' }))!.id;
  const content = { ...MODE_FIXTURES[0].content, activities: MODE_FIXTURES.map(x => structuredClone(x.content.activities![0])) };
  await call(f.teacherToken, { action: 'save_draft', lesson_id: id, operation_id: crypto.randomUUID(), version: 0, content });
  await call(f.teacherToken, { action: 'publish', lesson_id: id, operation_id: crypto.randomUUID(), version: 1 });
});
after(async () => { await f?.db.close(); });

test('offline downloads require completed onboarding and active membership', async () => {
  await assert.rejects(() => call(token, { action: 'content_manifest' }));
  await assert.rejects(() => call(token, { action: 'download_content', lesson_id: id }));
  await f.services.store.update('lw_students', { id: studentId }, { must_change_password: false, enrollment_confirmed: true });
  await assert.rejects(() => call(f.teacherToken, { action: 'content_manifest' }));
  await assert.rejects(() => call(token, { action: 'download_content', lesson_id: crypto.randomUUID() }));
});

test('manifest hashes the exact UTF-8 download and exposes no assessment keys', async () => {
  const manifest = await call(token, { action: 'content_manifest' });
  assert.equal(manifest.publications.length, 1);
  const entry = manifest.publications[0];
  assert.equal(entry.publication_id, id);
  assert.equal(entry.schema_version, 2);
  assert.equal(entry.payload, undefined);
  const download = await call(token, { action: 'download_content', lesson_id: id });
  assert.equal(download.checksum, entry.checksum);
  assert.equal(Buffer.byteLength(download.payload, 'utf8'), entry.size_bytes);
  assert.equal(createHash('sha256').update(download.payload, 'utf8').digest('hex'), entry.checksum);
  const lesson = JSON.parse(download.payload);
  for (const activity of lesson.content.activities) for (const item of activity.items) {
    for (const key of ['solution', 'accepted', 'explanation', 'rationales', 'example']) assert.equal(item[key], undefined);
  }
  assert.deepEqual(await call(token, { action: 'download_content', lesson_id: id }), download);
  assert.equal((await call(token, { action: 'content_manifest', class_id: otherClassId })).publications[0].publication_id, id, 'student class is server authoritative');
});

test('deactivation and class archival stop future downloads', async () => {
  await f.services.store.update('lw_classes', { id: classId }, { active: false });
  await assert.rejects(() => call(token, { action: 'content_manifest' }));
  await f.services.store.update('lw_classes', { id: classId }, { active: true });
  await f.services.store.update('lw_students', { id: studentId }, { status: 'inactive' });
  await assert.rejects(() => call(token, { action: 'download_content', lesson_id: id }));
});
