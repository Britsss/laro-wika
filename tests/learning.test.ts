import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture, classId, otherClassId, teacherId } from './support.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { validateLesson } from '../supabase/functions/_shared/learning-contracts.ts';
import { handler } from '../supabase/functions/_shared/http.ts';
let f: Awaited<ReturnType<typeof createFixture>>;
let studentToken = '', studentId = '';
const lessonId = crypto.randomUUID(), readingOnlyId = crypto.randomUUID();
const content = { title: 'Bayanihan sa hardin', description: 'Fictional verification lesson', pages: [{ text: 'Nagtulungan ang mga bata.' }, { text: 'Lumago ang hardin.' }], glossary: [{ word: 'bayanihan', meaning: 'Pagtutulungan' }], questions: [{ prompt: 'Ano ang bayanihan?', choices: ['Pagtutulungan', 'Pag-iisa', 'Pagtulog'], correct: 0, explanation: 'Ang bayanihan ay pagtutulungan.' }, { prompt: 'Ano ang lumago?', choices: ['Bahay', 'Hardin', 'Daan'], correct: 1, explanation: 'Lumago ang hardin sa kuwento.' }] };
const call = (token: string, body: any) => learningAction(f.services, token, { class_id: classId, ...body });
const write = (action: string, id = lessonId, extra = {}) => ({ action, lesson_id: id, operation_id: crypto.randomUUID(), ...extra });
before(async () => {
 f = await createFixture();
 const op = crypto.randomUUID();
 await accountAction(f.services, f.teacherToken, { action:'prepare_roster', class_id:classId, operation_id:op, rows:[{username:'learning.student',first_name:'Maya',last_name:'Santos'}] });
 await accountAction(f.services, f.teacherToken, { action:'process_roster',operation_id:op });
 const credentials = await accountAction(f.services, f.teacherToken, {action:'take_credentials',operation_id:op});
 const login = await studentAction(f.services, '', {action:'login',username:'learning.student',password:credentials.credentials[0].temporary_password}, '127.0.0.1');
 studentToken = login.session.access_token;
 studentId = (await f.services.store.one('lw_students',{username_key:'learning.student'}))!.id;
});
after(async () => { await f?.db.close(); });

test('learning requires password setup, enrollment, active classes and ownership', async () => {
 await assert.rejects(() => call(studentToken,{action:'workspace'}));
 await f.services.store.update('lw_students',{id:studentId},{must_change_password:false,enrollment_confirmed:true});
 await assert.rejects(() => call(f.otherToken,{action:'workspace'}));
 await assert.rejects(() => call(f.teacherToken,{action:'workspace',class_id:otherClassId}));
 await f.services.store.update('lw_classes',{id:classId},{active:false});
 await assert.rejects(() => call(studentToken,{action:'workspace'}));
 await f.services.store.update('lw_classes',{id:classId},{active:true});
});

test('draft writes reconcile identical retries, reject stale/concurrent edits and stay private', async () => {
 const op = write('save_draft',lessonId,{version:0,content});
 const saved = await call(f.teacherToken,op);
 assert.equal(saved.draft.version,1);
 assert.deepEqual(await call(f.teacherToken,op),saved);
 assert.equal((await call(studentToken,{action:'workspace'})).lessons.length,0);
 assert.equal((await call(studentToken,{action:'workspace'})).drafts,undefined);
 const a = write('save_draft',lessonId,{version:1,content});
 const b = write('save_draft',lessonId,{version:1,content:{...content,title:'Concurrent title'}});
 const results = await Promise.allSettled([call(f.teacherToken,a),call(f.teacherToken,b)]);
 assert.equal(results.filter(x=>x.status==='fulfilled').length,1);
 const workspace = await call(f.teacherToken,{action:'workspace'});
 assert.equal(workspace.drafts[0].version,2);
 await assert.rejects(() => call(f.teacherToken,{...op,content:{...content,title:'Changed'}}));
 const status = await call(f.teacherToken,{action:'operation_status',operation_id:op.operation_id});
 assert.equal(status.confirmed,true); assert.equal(status.result.draft.version,1);
 assert.equal((await call(studentToken,{action:'operation_status',operation_id:op.operation_id})).confirmed,false);
});

test('publication is atomic, immutable and never exposes answer keys', async () => {
 const op = write('publish',lessonId,{version:2});
 await call(f.teacherToken,op); await call(f.teacherToken,op);
 const workspace = await call(studentToken,{action:'workspace'});
 assert.equal(workspace.lessons.length,1);
 const q = workspace.lessons[0].content.questions[0];
 assert.equal(q.correct,undefined); assert.equal(q.explanation,undefined);
 await assert.rejects(() => call(f.teacherToken,write('save_draft',lessonId,{version:2,content})));
 await assert.rejects(() => call(studentToken,write('start_attempt')));
 assert.throws(()=>validateLesson({...content,pages:[]},true));
 assert.throws(()=>validateLesson({...content,questions:[{...content.questions[0],correct:8}]}));
});

test('bookmarks persist, reading-only completes without assessment, completion never regresses', async () => {
 await call(f.teacherToken,write('save_draft',readingOnlyId,{version:0,content:{...content,questions:[]}}));
 await call(f.teacherToken,write('publish',readingOnlyId,{version:1}));
 await assert.rejects(() => call(studentToken,write('reading',lessonId,{page:0,complete:true})));
 await call(studentToken,write('reading',lessonId,{page:1,complete:false}));
 let ws = await call(studentToken,{action:'workspace'});
 assert.equal(ws.reading[0].page,1); assert.equal(ws.reading[0].complete,false);
 await call(studentToken,write('reading',lessonId,{page:1,complete:true}));
 await call(studentToken,write('reading',lessonId,{page:0,complete:false}));
 await call(studentToken,write('reading',readingOnlyId,{page:1,complete:true}));
 ws = await call(studentToken,{action:'workspace'});
 assert.equal(ws.reading.find((r:any)=>r.lesson_id===lessonId).complete,true);
 await assert.rejects(() => call(studentToken,write('start_attempt',readingOnlyId)));
});

test('server commits first answers, scores, resumes one attempt and reconciles lost replies', async () => {
 const start = await call(studentToken,write('start_attempt'));
 const same = await call(studentToken,write('start_attempt'));
 assert.equal(start.attempt.id,same.attempt.id);
 assert.equal(start.attempt.score,null);
 const op = write('answer',lessonId,{index:0,choice:2});
 const answer = await call(studentToken,op);
 assert.equal(answer.attempt.answers[0].correct,false);
 assert.equal(answer.attempt.answers[0].correct_choice,0);
 assert.equal(answer.attempt.score,null);
 assert.deepEqual(answer.new_achievements,[],'a partial assessment earns no completion badge');
 assert.deepEqual(await call(studentToken,op),answer);
 await assert.rejects(() => call(studentToken,write('answer',lessonId,{index:0,choice:0})));
 await assert.rejects(() => call(studentToken,write('answer',lessonId,{index:2,choice:0})));
 const last = write('answer',lessonId,{index:1,choice:1});
 await call(studentToken,last); // Deliberately discard the reply, then reconcile.
 const status = await call(studentToken,{action:'operation_status',operation_id:last.operation_id});
 assert.equal(status.result.attempt.score,1); assert.equal(status.result.attempt.complete,true);
 const resumed = await call(studentToken,write('start_attempt'));
 assert.equal(resumed.attempt.id,start.attempt.id); assert.equal(resumed.attempt.score,1);
 assert.equal((await f.services.store.many('lw_attempts')).length,1);
});

test('teacher reports agree with student records and keep missing results distinct from zero', async () => {
 const report = await call(f.teacherToken,{action:'report',lesson_id:lessonId});
 assert.equal(report.students[0].reading.complete,true);
 assert.equal(report.students[0].attempt.score,1);
 const readingOnly = await call(f.teacherToken,{action:'report',lesson_id:readingOnlyId});
 assert.equal(readingOnly.students[0].reading.complete,true);
 assert.equal(readingOnly.students[0].attempt,null);
 await assert.rejects(() => call(f.otherToken,{action:'report',lesson_id:lessonId}));
 await assert.rejects(() => call(studentToken,{action:'report',lesson_id:lessonId}));
 const user = [...f.sessions.values()].find((u:any)=>u.id!==teacherId && u.app_metadata?.lw_role==='student');
 assert.ok(user);
 await f.services.store.update('lw_students',{id:studentId},{password_version:2});
 await assert.rejects(() => call(studentToken,{action:'workspace'}));
 await f.services.store.update('lw_students',{id:studentId},{password_version:1});
});

test('database grants block drafts, answer keys, direct score writes and learning RPC calls', async () => {
 await f.db.exec('set role authenticated');
 for (const sql of ['select * from public.lw_lesson_keys','select * from public.lw_lesson_drafts',"update public.lw_attempts set score=99",`select public.lw_learning_write('${teacherId}',0,'publish','{}')`]) {
  await assert.rejects(()=>f.db.exec(sql));
 }
 await f.db.exec('reset role');
 const response = await handler(f.services,'learning-api',[])(new Request('http://local/learning-api',{method:'POST',body:JSON.stringify({action:'workspace',class_id:classId})}));
 assert.equal(response.status,401);
});
