import { before,after,test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture,classId } from './support.ts';
import { accountAction,studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
import { MODES,validateActivities,normalizeWritten } from '../supabase/functions/_shared/activities.ts';
import { validateLesson } from '../supabase/functions/_shared/learning-contracts.ts';
import { MODE_FIXTURES } from '../tests/mode-fixtures.ts';
import { STARTER_LESSONS,approvedStarters } from '../supabase/functions/_shared/starter-library.ts';
let f:Awaited<ReturnType<typeof createFixture>>,token='',studentId='';
const lessonId=crypto.randomUUID();
const activities=MODE_FIXTURES.map(x=>structuredClone(x.content.activities![0]));
const writtenActivity = activities.find(activity => activity.mode === 'typed_answer')!;
activities.push({ ...structuredClone(writtenActivity), id: 'spoken-answer', mode: 'spoken_answer', title: 'Sabihin ang Salita' });
const content={...MODE_FIXTURES[0].content,activities};
const call=(t:string,body:any)=>learningAction(f.services,t,{class_id:classId,...body});
const op=(action:string,extra:any={})=>({action,lesson_id:lessonId,operation_id:crypto.randomUUID(),...extra});
const student=(action:string,a:any,extra:any={})=>call(token,op(action,{activity_id:a.id,...extra}));
before(async()=>{
 f=await createFixture();
 const batch=crypto.randomUUID();
 await accountAction(f.services,f.teacherToken,{action:'prepare_roster',class_id:classId,operation_id:batch,rows:[{username:'eight.games',first_name:'Fictional',last_name:'Learner'}]});
 await accountAction(f.services,f.teacherToken,{action:'process_roster',operation_id:batch});
 const creds=await accountAction(f.services,f.teacherToken,{action:'take_credentials',operation_id:batch});
 const login=await studentAction(f.services,'',{action:'login',username:'eight.games',password:creds.credentials[0].temporary_password},'127.0.0.1'); token=login.session.access_token;
 const s=(await f.services.store.one('lw_students',{username_key:'eight.games'}))!;studentId=s.id;
 await f.services.store.update('lw_students',{id:s.id},{must_change_password:false,enrollment_confirmed:true});
});
after(async()=>{await f?.db.close();});
test('typed content validates all modes, one per type, IDs, board integrity and size',()=>{
 assert.equal(validateLesson(content,true).activities!.length,9);
 assert.deepEqual(activities.map(a=>a.mode),[...MODES]);
 assert.throws(()=>validateActivities([...activities,activities[0]]));
 assert.throws(()=>validateActivities([{...activities[1],items:[{...activities[1].items[0],solution:{l1:'foreign',l2:'r2'}}]}]));
 assert.throws(()=>validateActivities([{...activities[7],items:[{...activities[7].items[0],accepted:['SALITA',' salita ']}]}]));
 assert.throws(()=>validateLesson({...content,description:'x'.repeat(59000)}));
 assert.equal(normalizeWritten('  MGA\tBATA  '),'mga bata');assert.notEqual(normalizeWritten('pino'),normalizeWritten('piño'));
});
test('publication atomically strips all mode keys; draft and SQL key grants stay private',async()=>{
 await call(f.teacherToken,op('save_draft',{version:0,content}));
 const publish=op('publish',{version:1});await call(f.teacherToken,publish);await call(f.teacherToken,publish);
 const ws=await call(token,{action:'workspace'});
 for(const a of ws.lessons[0].content.activities) for(const item of a.items) for(const key of ['solution','accepted','explanation','example']) assert.equal(item[key],undefined);
 assert.equal((await f.services.store.many('lw_activity_keys')).length,9);
 await f.db.exec('set role authenticated');
 for(const sql of ['select * from public.lw_activity_keys','update public.lw_activity_attempts set score=99',`select public.lw_activity_write('${studentId}',1,'start_activity','{}','{}')`]) await assert.rejects(()=>f.db.exec(sql));
 await f.db.exec('reset role');
 await assert.rejects(()=>student('start_activity',activities[0]));
 await call(token,op('reading',{page:0,complete:true}));
});
test('each mode commits server feedback, protects the first result, and reconciles lost replies',async()=>{
 for(const a of activities){
  const initial=await student('start_activity',a);const attempt=initial.activity_attempt;
  const item=a.items[0]; const response=a.mode==='flashcard'?'review':(a.mode==='typed_answer'||a.mode==='spoken_answer')?' HINUHA ':item.solution;
  const payload=op('submit_activity',{activity_id:a.id,attempt_id:attempt.id,index:0,response});
  const result=await call(token,payload);
  assert.deepEqual(await call(token,payload),result);
  assert.equal(result.activity_attempt.complete,true,a.mode);
  assert.equal(result.activity_attempt.kind,['flashcard','typing'].includes(a.mode)?'practice':'assessment');
  assert.equal(result.activity_attempt.score,['flashcard','typing'].includes(a.mode)?null:['matching','drag_match'].includes(a.mode)?item.left.length:1);
  assert.ok(result.activity_attempt.answers[0].explanation);
  await assert.rejects(()=>student('submit_activity',a,{attempt_id:attempt.id,index:0,response}));
  assert.deepEqual((await call(token,{action:'operation_status',operation_id:payload.operation_id})).result,result);
  assert.equal((await call(f.otherToken,{action:'operation_status',operation_id:payload.operation_id})).confirmed,false);
 }
 const report=await call(f.teacherToken,{action:'report',lesson_id:lessonId});
 assert.equal(report.students[0].activity_attempts.length,9);
 assert.equal((await call(f.teacherToken,{action:'report',lesson_id:lessonId,mode:'spoken_answer',completion:'complete'})).students.length,1);
 assert.equal((await f.services.store.many('lw_attempts',{student_id:studentId})).length,1,'only Pili-salita bridges the original badge contract');
});
test('practice replay cannot replace assessment or create duplicate badges; foreign attempts fail',async()=>{
 const before=await f.services.store.many('lw_student_achievements',{student_id:studentId});
 const a=activities[0]; const primary=(await student('start_activity',a)).activity_attempt;
 const practice=(await student('start_activity',a,{practice:true})).activity_attempt;
 assert.notEqual(practice.id,primary.id);assert.equal(practice.kind,'practice');
 const x=await student('submit_activity',a,{attempt_id:practice.id,index:0,response:2});assert.equal(x.activity_attempt.score,null);
 assert.deepEqual((await student('start_activity',a)).activity_attempt,primary);
 assert.deepEqual(await f.services.store.many('lw_student_achievements',{student_id:studentId}),before);
 await assert.rejects(()=>student('submit_activity',activities[1],{attempt_id:practice.id,index:0,response:{l1:'r1',l2:'r2'}}));
 await assert.rejects(()=>call(f.teacherToken,op('start_activity',{activity_id:a.id})));
});
test('multi-item assessments require deliberate advance, resume paused attempts and keep zero distinct from unfinished',async()=>{
 const a=structuredClone(activities[0]);a.items.push({...structuredClone(a.items[0]),id:'item-2'});
 const lid=crypto.randomUUID();
 const c=(action:string,extra={})=>call(token,{...op(action,{activity_id:a.id,...extra}),lesson_id:lid});
 await call(f.teacherToken,{...op('save_draft',{version:0,content:{...content,activities:[a]}}),lesson_id:lid});
 await call(f.teacherToken,{...op('publish',{version:1}),lesson_id:lid});await c('reading',{page:0,complete:true});
 const started=await c('start_activity');const id=started.activity_attempt.id;
 const first=await c('submit_activity',{attempt_id:id,index:0,response:2});assert.equal(first.activity_attempt.score,null);assert.equal(first.activity_attempt.state,'feedback');
 await assert.rejects(()=>c('submit_activity',{attempt_id:id,index:1,response:2}));
 await c('advance_activity',{attempt_id:id});await c('pause_activity',{attempt_id:id});await c('resume_activity',{attempt_id:id});
 const last=await c('submit_activity',{attempt_id:id,index:1,response:2});assert.equal(last.activity_attempt.score,0);assert.equal(last.activity_attempt.complete,true);
});
test('timed challenge pauses/resumes server time and records timeout without a fabricated answer',async()=>{
 const lid=crypto.randomUUID();const a=activities[5];
 await call(f.teacherToken,{...op('save_draft',{version:0,content:{...content,activities:[a]}}),lesson_id:lid});
 await call(f.teacherToken,{...op('publish',{version:1}),lesson_id:lid});
 await call(token,{...op('reading',{page:0,complete:true}),lesson_id:lid});
 const start=await call(token,{...op('start_activity',{activity_id:a.id}),lesson_id:lid});const attempt=start.activity_attempt;
 const c=(action:string,extra={})=>call(token,{...op(action,{activity_id:a.id,attempt_id:attempt.id,...extra}),lesson_id:lid});
 const paused=await c('pause_activity');assert.equal(paused.activity_attempt.state,'paused');assert.equal(paused.activity_attempt.deadline,null);
 await assert.rejects(()=>c('submit_activity',{index:0,response:0}));
 await c('resume_activity');await assert.rejects(()=>c('submit_activity',{index:0,response:null}));
 await f.db.query("update public.lw_activity_attempts set deadline=clock_timestamp()-interval '1 second' where id=$1",[attempt.id]);
 const timeout=await c('submit_activity',{index:0,response:0});assert.equal(timeout.activity_attempt.score,0);assert.equal(timeout.activity_attempt.answers[0].timeout,true);assert.equal(timeout.activity_attempt.answers[0].response,null);
});
test('concurrent submissions commit one response and preserve individual board feedback',async()=>{
 const a=activities[1];const attempt=(await student('start_activity',a,{practice:true})).activity_attempt;
 const results=await Promise.allSettled([student('submit_activity',a,{attempt_id:attempt.id,index:0,response:{l1:'r1',l2:'r2'}}),student('submit_activity',a,{attempt_id:attempt.id,index:0,response:{l1:'r2',l2:'r1'}})]);
 assert.equal(results.filter(x=>x.status==='fulfilled').length,1);
 const saved=(await f.services.store.one('lw_activity_attempts',{id:attempt.id}))!;assert.equal(saved.answers[0].verdicts.length,2);
});
test('legacy Pili-salita replay adapts privately and never changes its historical first result',async()=>{
 const lid=crypto.randomUUID();
 const legacy={title:'Legacy compatibility',description:'Fictional migration compatibility',pages:[{text:'Nagtulungan ang mga bata.'}],glossary:[],questions:[{prompt:'Ano ang ginawa?',choices:['Nagtulungan','Natulog','Naglakad'],correct:0,explanation:'Nagtulungan ang mga bata.'}]};
 const c=(t:string,action:string,extra={})=>call(t,{...op(action,extra),lesson_id:lid});
 await c(f.teacherToken,'save_draft',{version:0,content:legacy});
 await c(f.teacherToken,'publish',{version:1});
 for (const publication of (await c(token,'workspace')).lessons) {
  if (publication.content.kind === 'game') continue;
  await call(token,{...op('reading',{page:publication.content.pages.length-1,complete:true}),lesson_id:publication.id});
  if (publication.id === lid) break;
 }
 await assert.rejects(()=>c(token,'start_activity',{activity_id:'legacy-pili',practice:true}));
 await c(token,'start_attempt');await c(token,'answer',{index:0,choice:2});
 const historical=await f.services.store.one('lw_attempts',{student_id:studentId,lesson_id:lid});
 const badges=await f.services.store.many('lw_student_achievements',{student_id:studentId});
 await assert.rejects(()=>c(token,'start_activity',{activity_id:'legacy-pili',practice:false}));
 const practice=(await c(token,'start_activity',{activity_id:'legacy-pili',practice:true})).activity_attempt;
 const saved=await c(token,'submit_activity',{activity_id:'legacy-pili',attempt_id:practice.id,index:0,response:0});
 assert.equal(saved.activity_attempt.kind,'practice');assert.equal(saved.activity_attempt.score,null);
 assert.deepEqual(await f.services.store.one('lw_attempts',{student_id:studentId,lesson_id:lid}),historical);
 assert.deepEqual(await f.services.store.many('lw_student_achievements',{student_id:studentId}),badges);
 const publicLesson=(await c(token,'workspace')).lessons.find((x:any)=>x.id===lid);assert.equal(publicLesson.content.activities,undefined);
});
test('class archive preserves reports, blocks writes and requires new student login after reactivation',async()=>{
 const payload={action:'archive_class',class_id:classId,operation_id:crypto.randomUUID()};
 await assert.rejects(()=>accountAction(f.services,f.otherToken,payload));
 await accountAction(f.services,f.teacherToken,payload);await accountAction(f.services,f.teacherToken,payload);
 assert.equal((await accountAction(f.services,f.teacherToken,{action:'classes'})).classes.length,0);
 assert.equal((await accountAction(f.services,f.teacherToken,{action:'classes',include_archived:true})).classes[0].active,false);
 assert.equal((await call(f.teacherToken,{action:'report',lesson_id:lessonId})).students.length,1);
 await assert.rejects(()=>call(token,{action:'workspace'}));
 await assert.rejects(()=>call(f.teacherToken,op('save_draft',{version:0,content})));
 await accountAction(f.services,f.teacherToken,{action:'reactivate_class',class_id:classId,operation_id:crypto.randomUUID()});
 await assert.rejects(()=>call(token,{action:'workspace'}));
 const user=f.users.get(''+(await f.services.store.one('lw_students',{id:studentId}))!.id+'@students.larowika.invalid')!;
 const login=await studentAction(f.services,'',{action:'login',username:'eight.games',password:user.password},'127.0.0.1');token=login.session.access_token;
 assert.equal((await call(token,{action:'workspace'})).lessons.length,4);
});
test('deactivate/reactivate revokes sessions, retains onboarding and rejects ambiguous roster states',async()=>{
 const c=(action:string,extra={})=>accountAction(f.services,f.teacherToken,{action,class_id:classId,student_id:studentId,operation_id:crypto.randomUUID(),...extra});
 await c('rename_class',{name:'Grade 6 · Revised'});assert.equal((await f.services.store.one('lw_classes',{id:classId}))!.name,'Grade 6 · Revised');
 await c('deactivate_student');await assert.rejects(()=>call(token,{action:'workspace'}));
 await c('reactivate_student');await assert.rejects(()=>call(token,{action:'workspace'}));
 assert.equal((await f.services.store.one('lw_students',{id:studentId}))!.enrollment_confirmed,true);
 await f.services.store.update('lw_students',{id:studentId},{status:'resetting'});
 await assert.rejects(()=>c('deactivate_student'));
 await f.services.store.update('lw_students',{id:studentId},{status:'active'});
});
test('unreviewed curriculum drafts cannot be copied into classroom lessons',async()=>{
 assert.ok(STARTER_LESSONS.length > 0);
 assert.deepEqual(await call(f.teacherToken, { action: 'starter_library' }), {
   lessons: [], pending_review: STARTER_LESSONS.length,
 });
 for (const entry of STARTER_LESSONS) {
   assert.equal(entry.grade, 6);
   assert.equal(entry.status, 'awaiting_teacher_review');
   validateLesson(entry.content, true);
   await assert.rejects(
     () => call(f.teacherToken, op('copy_starter', { starter_id: entry.id, lesson_id: crypto.randomUUID() })),
     { code: 'starter_unavailable' },
   );
 }
});
test('reviewed starter copies become private independent drafts, not automatic publications',async()=>{
 const entry=STARTER_LESSONS[0];const prior={status:entry.status,reviewer:entry.reviewer,reviewed_at:entry.reviewed_at,curriculum_alignment:entry.curriculum_alignment};
 try {
  Object.assign(entry,{status:'approved',reviewer:'Fictional SQL test reviewer',reviewed_at:'2026-10-30'});
  assert.equal(approvedStarters().length,0,'review without verified curriculum mapping is insufficient');
  entry.curriculum_alignment={edition:'Fictional test edition',page:'test page',competency:'Fictional test competency',quarter_verified:true};
  assert.equal((await call(f.teacherToken,{action:'starter_library'})).lessons.length,1);
  const copied=await call(f.teacherToken,op('copy_starter',{lesson_id:crypto.randomUUID(),starter_id:entry.id}));
  assert.equal(copied.draft.published,false);assert.deepEqual(copied.draft.content,entry.content);
  assert.equal(await f.services.store.one('lw_lessons',{id:copied.draft.id}),null);
  await assert.rejects(()=>call(f.otherToken,op('copy_starter',{lesson_id:crypto.randomUUID(),starter_id:entry.id})));
 } finally {Object.assign(entry,prior);}
});
