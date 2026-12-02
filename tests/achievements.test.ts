import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createFixture, classId, otherClassId, teacherId } from './support.ts';
import { accountAction, studentAction } from '../supabase/functions/_shared/service.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';

type Fixture = Awaited<ReturnType<typeof createFixture>>;
async function learner(f: Fixture, username: string, classroom = classId) {
 const operation_id = crypto.randomUUID();
 await accountAction(f.services,f.teacherToken,{action:'prepare_roster',class_id:classroom,operation_id,rows:[{username,first_name:'Fictional',last_name:'Learner'}]});
 await accountAction(f.services,f.teacherToken,{action:'process_roster',operation_id});
 const handoff = await accountAction(f.services,f.teacherToken,{action:'take_credentials',operation_id});
 const login = await studentAction(f.services,'',{action:'login',username,password:handoff.credentials[0].temporary_password},username);
 const row = (await f.services.store.one('lw_students',{username_key:username}))!;
 await f.services.store.update('lw_students',{id:row.id},{must_change_password:false,enrollment_confirmed:true});
 return { id:row.id as string, authId:row.auth_user_id as string, token:login.session.access_token as string };
}
const lesson = {title:'Fictional badge lesson',description:'',pages:[{text:'Bumasa tayo.'}],glossary:[],questions:[{prompt:'Piliin ang A.',choices:['A','B','C'],correct:0,explanation:'A ang sagot.'}]};
async function publish(f: Fixture, questions = lesson.questions, classroom = classId) {
 const lesson_id = crypto.randomUUID();
 for (const body of [{action:'save_draft',version:0,content:{...lesson,questions}},{action:'publish',version:1}]) {
  await learningAction(f.services,f.teacherToken,{...body,class_id:classroom,lesson_id,operation_id:crypto.randomUUID()});
 }
 return lesson_id;
}
const request = (action: string, lesson_id: string, extra = {}) => ({action,lesson_id,operation_id:crypto.randomUUID(),...extra});
let f: Fixture, student: Awaited<ReturnType<typeof learner>>;
const ids: string[] = [];
const call = (body: any) => learningAction(f.services,student.token,body);
before(async () => { f = await createFixture(); student = await learner(f,'badge.learner'); });
after(async () => { await f?.db.close(); });

test('all six milestones count distinct completions and accept zero scores',async () => {
 const empty = await call({action:'workspace'});
 assert.equal(empty.achievement_catalog.length,6);
 assert.deepEqual(empty.achievement_counts,{reading:0,activity:0});
 for (let n=1;n<=5;n++) {
  const id = await publish(f); ids.push(id);
  const incomplete = await call(request('reading',id,{page:0,complete:false}));
  assert.deepEqual(incomplete.new_achievements,[]);
  const read = await call(request('reading',id,{page:0,complete:true}));
  assert.deepEqual(read.new_achievements.map((a:any)=>a.achievement_id),[1,3,5].includes(n)?[`reading_${n}`]:[]);
  assert.deepEqual((await call(request('reading',id,{page:0,complete:true}))).new_achievements,[]);
  assert.deepEqual((await call(request('start_attempt',id))).new_achievements,[]);
  const last = request('answer',id,{index:0,choice:2});
  const result = await call(last);
  assert.equal(result.attempt.score,0);
  assert.deepEqual(result.new_achievements.map((a:any)=>a.achievement_id),[1,3,5].includes(n)?[`activity_${n}`]:[]);
  assert.deepEqual(await call(last),result);
  assert.deepEqual((await call({action:'operation_status',operation_id:last.operation_id})).result,result);
 }
 const ws = await call({action:'workspace'});
 assert.deepEqual(ws.achievement_counts,{reading:5,activity:5});
 assert.equal(ws.achievements.length,6);
 assert.ok(ws.achievements.every((a:any)=>!a.backfilled && Number.isFinite(Date.parse(a.awarded_at))));
 const report = await learningAction(f.services,f.teacherToken,{action:'report',class_id:classId,lesson_id:ids[0]});
 assert.equal(report.students[0].achievements.length,6);
 assert.equal(report.achievement_catalog.length,6);
});

test('reading-only, competing completion requests and class-scoped counts',async () => {
 const {class: secondClass} = await accountAction(f.services,f.teacherToken,{action:'create_class',name:'Reading-only class',operation_id:crypto.randomUUID()});
 const second = await learner(f,'badge.second',secondClass.id);
 const id = await publish(f,[],secondClass.id);
 const op = request('reading',id,{page:0,complete:true});
 const results = await Promise.all([learningAction(f.services,second.token,op),learningAction(f.services,second.token,request('reading',id,{page:0,complete:true}))]);
 assert.equal(results.reduce((n,r)=>n+r.new_achievements.length,0),1);
 assert.deepEqual(await learningAction(f.services,second.token,op),results[0]);
 await assert.rejects(()=>learningAction(f.services,second.token,request('start_attempt',id)));
 assert.equal((await learningAction(f.services,second.token,{action:'workspace'})).achievements.length,1);
 // A foreign-class record must not contribute, even if historical data contains one.
 await f.services.store.update('lw_lessons',{id},{class_id:otherClassId});
 assert.deepEqual((await learningAction(f.services,second.token,{action:'workspace'})).achievement_counts,{reading:0,activity:0});
 assert.equal((await learningAction(f.services,second.token,{action:'workspace'})).achievements.length,1,'earned badges remain');
 await f.services.store.update('lw_lessons',{id},{class_id:secondClass.id});
});

test('award, progress and receipt roll back together on failure',async () => {
 const third = await learner(f,'badge.rollback');
 const id = ids[0];
 const op = request('reading',id,{page:0,complete:true});
 await f.db.exec(`create function public.fail_badge_receipt() returns trigger language plpgsql as $$ begin raise exception 'fixture receipt failure'; end; $$;
 create trigger fixture_receipt_failure before insert on public.lw_learning_operations for each row execute function public.fail_badge_receipt();`);
 try { await assert.rejects(()=>learningAction(f.services,third.token,op),/fixture receipt failure/); }
 finally { await f.db.exec('drop trigger fixture_receipt_failure on public.lw_learning_operations; drop function public.fail_badge_receipt();'); }
 assert.equal((await f.services.store.many('lw_student_achievements',{student_id:third.id})).length,0);
 assert.equal((await f.services.store.many('lw_reading',{student_id:third.id})).length,0);
 assert.equal((await learningAction(f.services,third.token,{action:'operation_status',operation_id:op.operation_id})).confirmed,false);
 assert.equal((await learningAction(f.services,third.token,op)).new_achievements.length,1);
});

test('authorization and direct database grants protect awards and catalog',async () => {
 await assert.rejects(()=>learningAction(f.services,f.otherToken,{action:'report',class_id:classId,lesson_id:ids[0]}));
 await assert.rejects(()=>call({action:'award',lesson_id:ids[0],operation_id:crypto.randomUUID()}));
 for (const values of [{must_change_password:true},{enrollment_confirmed:false},{status:'inactive'},{password_version:99}]) {
  await f.services.store.update('lw_students',{id:student.id},values);
  await assert.rejects(()=>call({action:'workspace'}));
  await f.services.store.update('lw_students',{id:student.id},{must_change_password:false,enrollment_confirmed:true,status:'active',password_version:1});
 }
 await f.services.store.update('lw_classes',{id:classId},{active:false});
 await assert.rejects(()=>call({action:'workspace'}));
 await f.services.store.update('lw_classes',{id:classId},{active:true});
 const identity = [...f.users.values()].find(u=>u.id===student.authId)!;
 const fresh = await studentAction(f.services,'',{action:'login',username:'badge.learner',password:identity.password},'badge-reactivated');
 student.token = fresh.session.access_token;
 await f.db.query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claims',$2,false)",[student.authId,JSON.stringify({session_id:fresh.session.user.session_id,app_metadata:{lw_password_version:1}})]);
 await f.db.exec('set role authenticated');
 try {
  const own = await f.db.query('select * from public.lw_student_achievements');
  assert.equal(own.rows.length,6);
  assert.ok(own.rows.every((a:any)=>a.student_id===student.id));
  for (const sql of ["insert into public.lw_student_achievements(student_id,achievement_id) values ('"+student.id+"','reading_1')",'update public.lw_student_achievements set backfilled=true','delete from public.lw_student_achievements',"update public.lw_achievement_catalog set threshold=1",`select public.lw_award_achievements('${student.id}',false)`]) await assert.rejects(()=>f.db.exec(sql));
 } finally { await f.db.exec('reset role'); }
 await f.services.store.update('lw_students',{id:student.id},{must_change_password:true});
 await f.db.exec('set role authenticated');
 try {
  assert.equal((await f.db.query('select * from public.lw_student_achievements')).rows.length,0);
  assert.equal((await f.db.query('select * from public.lw_achievement_catalog')).rows.length,0);
 } finally { await f.db.exec('reset role'); }
 await f.services.store.update('lw_students',{id:student.id},{must_change_password:false});
 for (const [token,count] of [[f.teacherToken,8],[f.otherToken,0]] as const) {
  const claims = f.sessions.get(token)!;
  await f.db.query("select set_config('request.jwt.claim.sub',$1,false), set_config('request.jwt.claims',$2,false)",[claims.id,JSON.stringify(claims)]);
  await f.db.exec('set role authenticated');
  try { assert.equal((await f.db.query('select * from public.lw_student_achievements')).rows.length,count); }
  finally { await f.db.exec('reset role'); }
 }
 await f.db.exec('set role anon');
 try { await assert.rejects(()=>f.db.exec('select * from public.lw_student_achievements')); }
 finally { await f.db.exec('reset role'); }
});

test('upgrade backfills multiple milestones once and preserves historical receipts',async () => {
 const old = await createFixture(true,false);
 try {
  const s = await learner(old,'badge.historical');
  let receipt: any, op: any;
  for (let i=0;i<5;i++) {
   const id = await publish(old);
   await learningAction(old.services,s.token,request('reading',id,{page:0,complete:true}));
   await learningAction(old.services,s.token,request('start_attempt',id));
   op = request('answer',id,{index:0,choice:2});
   receipt = await learningAction(old.services,s.token,op);
  }
  const before = Date.now();
  await old.db.exec(await readFile(new URL('../supabase/migrations/202610280001_achievements.sql',import.meta.url),'utf8'));
  const awards = await old.services.store.many('lw_student_achievements',{student_id:s.id});
  assert.equal(awards.length,6);
  assert.ok(awards.every(a=>a.backfilled && Date.parse(a.awarded_at)>=before-1000));
  assert.deepEqual(await old.services.store.rpc('lw_award_achievements',{p_student:s.id,p_backfilled:true}),[]);
  assert.deepEqual(await learningAction(old.services,s.token,op),receipt);
  assert.deepEqual((await learningAction(old.services,s.token,{action:'operation_status',operation_id:op.operation_id})).result,receipt);
 } finally { await old.db.close(); }
});
