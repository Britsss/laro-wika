import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { applyReportDatesMigration, createFixture, classId, otherClassId, teacherId, secret } from './support.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { validateLesson } from '../supabase/functions/_shared/learning-contracts.ts';
import { handler, supabaseServices } from '../supabase/functions/_shared/http.ts';
let f: Awaited<ReturnType<typeof createFixture>>;
let studentToken = '', studentId = '';
const lessonId = crypto.randomUUID(), readingOnlyId = crypto.randomUUID();
const content = { title: 'Bayanihan sa hardin', topic: 'Pang-uri at pang-abay', description: 'Fictional verification lesson', pages: [{ text: 'Nagtulungan ang mga bata.' }, { text: 'Lumago ang hardin.' }], glossary: [{ word: 'bayanihan', meaning: 'Pagtutulungan' }], questions: [{ prompt: 'Ano ang bayanihan?', choices: ['Pagtutulungan', 'Pag-iisa', 'Pagtulog'], correct: 0, explanation: 'Ang bayanihan ay pagtutulungan.' }, { prompt: 'Ano ang lumago?', choices: ['Bahay', 'Hardin', 'Daan'], correct: 1, explanation: 'Lumago ang hardin sa kuwento.' }] };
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
 await call(f.teacherToken,write('save_draft',readingOnlyId,{version:0,content:{...content,title:'Ang liham',topic:undefined,questions:[]}}));
 await call(f.teacherToken,write('publish',readingOnlyId,{version:1}));
 const skipped = write('reading',readingOnlyId,{page:1,complete:true});
 await assert.rejects(() => call(studentToken,skipped),{code:'lesson_locked'});
 assert.equal((await call(studentToken,{action:'operation_status',operation_id:skipped.operation_id})).confirmed,false);
 await assert.rejects(() => call(studentToken,write('reading',lessonId,{page:0,complete:true})));
 await call(studentToken,write('reading',lessonId,{page:1,complete:false}));
 await assert.rejects(() => call(studentToken,skipped),{code:'lesson_locked'});
 let ws = await call(studentToken,{action:'workspace'});
 assert.equal(ws.reading[0].page,1); assert.equal(ws.reading[0].complete,false);
 const completed = await call(studentToken,write('reading',lessonId,{page:1,complete:true}));
 const reread = await call(studentToken,write('reading',lessonId,{page:0,complete:false}));
 assert.ok(completed.reading.completed_at);
 assert.equal(reread.reading.completed_at,completed.reading.completed_at);
 assert.equal((await call(studentToken,skipped)).reading.complete,true);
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

test('Ulat groups topics and dates grade records at Philippine midnight', async () => {
 const gameId = crypto.randomUUID();
 const activity = { id:'match-1', title:'Pares', instructions:'Itugma ang mga salita.', mode:'matching',
   items:[{ id:'item-1',prompt:'Itugma.',explanation:'Mga tamang pares.',left:[{id:'a',text:'A'},{id:'b',text:'B'}],right:[{id:'one',text:'Una'},{id:'two',text:'Ikalawa'}],solution:{a:'one',b:'two'} }] };
 const game = { title:'Hanapin ang pares', description:'', topic:'  PANG-URI   AT PANG-ABAY  ', kind:'game',
   schema_version:2, pages:[], glossary:[], questions:[], activities:[activity] };
 const saved = await call(f.teacherToken,write('save_draft',gameId,{version:0,content:game}));
 assert.equal(saved.draft.content.topic,'PANG-URI AT PANG-ABAY');
 await call(f.teacherToken,write('publish',gameId,{version:1}));
 const gameAttempt = { student_id:studentId,lesson_id:gameId,activity_id:activity.id,mode:'matching',kind:'assessment',
   complete:true,total:1,state:'complete',answers:[{total:4}],score:4 };
 await f.services.store.insert('lw_activity_attempts',{...gameAttempt,id:crypto.randomUUID(),updated_at:'2026-11-26T16:00:00Z',score:0});
 await f.services.store.insert('lw_activity_attempts',{...gameAttempt,id:crypto.randomUUID(),kind:'practice',updated_at:'2026-11-27T05:00:00Z'});
 await f.services.store.insert('lw_activity_attempts',{...gameAttempt,id:crypto.randomUUID(),kind:'practice',complete:false,score:null,updated_at:'2026-11-27T05:00:00Z'});
 const scope = {student_id:studentId,lesson_id:lessonId};
 const legacy = (await f.services.store.one('lw_attempts',scope))!;
 const report = (filters = {}) => call(f.teacherToken,{action:'report',...filters});
 await f.services.store.update('lw_attempts',{id:legacy.id},{recorded_at:null});
 assert.equal((await report({lesson_id:lessonId})).students[0].attempt.id,legacy.id);
 assert.equal((await report({date_from:'2026-11-01',lesson_id:lessonId})).students[0].attempt,null);
 await f.services.store.update('lw_attempts',{id:legacy.id},{recorded_at:'2026-11-27T15:59:59Z'});
 await f.services.store.insert('lw_activity_keys',{lesson_id:lessonId,activity_id:'mirror',content:{}});
 await f.services.store.insert('lw_activity_attempts',{...gameAttempt,...scope,id:legacy.id,activity_id:'mirror',mode:'multiple_choice',updated_at:'2026-11-27T16:00:00Z',score:3});
 const topic = 'pang-uri at pang-abay';
 const period = {date_from:'2026-11-27',date_to:'2026-11-27'};
 const overview = await report({...period,topic});
 assert.equal(overview.publications.length,2);
 assert.deepEqual(overview.topics.map((item:any)=>item.key),['ang liham',topic]);
 assert.deepEqual(overview.topic_summaries.map(({attempts,average}:any)=>({attempts,average})),[{attempts:1,average:0}]);
 const nextDay = await report({topic,date_from:'2026-11-28'});
 assert.equal(nextDay.topic_summaries[0].attempts,1);
 assert.equal(nextDay.topic_summaries[0].average,75);
 const allTime = await report({topic});
 assert.equal(allTime.topic_summaries[0].attempts,2);
 assert.equal(allTime.topic_summaries[0].average,37.5);
 assert.deepEqual(allTime.class_progress,{total:1,reading:1,graded:1});
 assert.equal(allTime.learner_list[0].graded_count,2);
 assert.equal(allTime.learner_list[0].reading_count,1);
 assert.ok(allTime.milestones.some((row:any)=>row.id==='reading_1' && row.count===1));
 assert.deepEqual(overview.class_progress,{total:1,reading:0,graded:1});
 const learner = await report({...period,topic,learner_id:studentId});
 assert.equal(learner.learner.id,studentId);
 assert.equal(learner.reading_count,0);
 assert.equal(learner.milestones.length,0);
 assert.deepEqual(learner.assessments.map(({lesson_id,mode,score,total}:any)=>({lesson_id,mode,score,total})),
   [{lesson_id:gameId,mode:'matching',score:0,total:4}]);
 await assert.rejects(() => report({learner_id:crypto.randomUUID()}),{code:'not_allowed'});
 await assert.rejects(() => call(f.otherToken,{action:'report',learner_id:studentId}),{code:'not_allowed'});
 const detail = await report({...period,lesson_id:gameId,mode:'matching',student_id:studentId,completion:'complete'});
 assert.equal(detail.students.length,1);
 assert.equal(detail.students[0].activity_attempts.length,3);
 assert.equal((await report({...period,lesson_id:lessonId})).students[0].attempt,null);
 assert.equal((await report({date_from:'2026-11-28',lesson_id:lessonId})).students[0].attempt.id,legacy.id);
 await assert.rejects(() => report({date_from:'2026-02-29'}),{code:'report_filter'});
 await assert.rejects(() => report({date_from:'2026-11-28',date_to:'2026-11-27'}),{code:'report_filter'});
 assert.equal((await report({topic:'walang tugma'})).publications.length,0);
 await assert.rejects(() => call(f.otherToken,{action:'report'}),{code:'not_allowed'});
 await assert.rejects(() => call(studentToken,{action:'report'}),{code:'not_allowed'});
 await f.services.store.update('lw_classes',{id:classId},{active:false});
 try { assert.equal((await report({...period,topic})).topic_summaries[0].attempts,1); }
 finally { await f.services.store.update('lw_classes',{id:classId},{active:true}); }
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

test('Ulat date migration recovers historical completion without moving dates on reread', async () => {
 const historical = await createFixture(true,true,true,false);
 try {
  const rosterOp = crypto.randomUUID();
  const service = historical.services;
  await accountAction(service,historical.teacherToken,{action:'prepare_roster',operation_id:rosterOp,class_id:classId,
    rows:[{username:'historical.student',first_name:'Maya',last_name:'Santos'}]});
  await accountAction(service,historical.teacherToken,{action:'process_roster',operation_id:rosterOp});
  const credentials = await accountAction(service,historical.teacherToken,{action:'take_credentials',operation_id:rosterOp});
  const login = await studentAction(service,'',{action:'login',username:'historical.student',
    password:credentials.credentials[0].temporary_password},'127.0.0.1');
  const learner = (await service.store.one('lw_students',{username_key:'historical.student'}))!;
  await service.store.update('lw_students',{id:learner.id},{must_change_password:false,enrollment_confirmed:true});
  const lesson = crypto.randomUUID();
  const asTeacher = (body: any) => learningAction(service,historical.teacherToken,{class_id:classId,...body});
  const asStudent = (body: any) => learningAction(service,login.session.access_token,body);
  await asTeacher(write('save_draft',lesson,{version:0,content:{...content,questions:content.questions.slice(0,1)}}));
  await asTeacher(write('publish',lesson,{version:1}));
  const reading = write('reading',lesson,{page:1,complete:true});
  await asStudent(reading);
  await asStudent(write('start_attempt',lesson));
  const answer = write('answer',lesson,{index:0,choice:0});
  const receipt = await asStudent(answer);
  const recorded = '2026-11-26T16:00:00Z';
  for (const operation of [reading,answer]) {
   await service.store.update('lw_learning_operations',{id:operation.operation_id},{created_at:recorded});
  }
  await asStudent(write('reading',lesson,{page:0,complete:false}));
  await applyReportDatesMigration(historical.db);
  await asStudent(write('reading',lesson,{page:0,complete:false}));
  const report = await asTeacher({action:'report',lesson_id:lesson,date_from:'2026-11-27',date_to:'2026-11-27'});
  assert.equal(report.students[0].reading.complete,true);
  assert.equal(report.students[0].attempt.score,1);
  assert.deepEqual(await asStudent(answer),receipt);
 } finally { await historical.db.close(); }
});

test('report adapter reads all pages using a stable cursor', async t => {
 const all = Array.from({length:1101},(_,index)=>({id:String(index).padStart(4,'0')}));
 const cursors: (string | null)[] = [];
 t.mock.method(globalThis,'fetch',async (input: RequestInfo | URL) => {
  const url = new URL(input instanceof Request ? input.url : input);
  const cursor = url.searchParams.get('id');
  cursors.push(cursor);
  assert.equal(url.searchParams.get('order'),'id.asc');
  assert.equal(url.searchParams.get('lesson_id'),'eq.fictional-lesson');
  return Response.json(all.filter(row => !cursor || row.id > cursor.slice(3)).slice(0,Number(url.searchParams.get('limit'))));
 });
 const {store} = supabaseServices('https://example.test','publishable','secret',secret);
 assert.deepEqual(await store.many('lw_activity_attempts',{lesson_id:'fictional-lesson'},'id'),all);
 assert.deepEqual(cursors,[null,'gt.0499','gt.0999']);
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
