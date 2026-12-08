// Explicit, opt-in acceptance writes against the verified disposable development
// project. No service key, passwords, tokens or credential handoffs are logged.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import { MODE_FIXTURES } from '../tests/mode-fixtures.ts';
import { HostedRunLedger, inspectHostedRun } from './hosted-run-ledger.ts';

if (process.argv.includes('--inspect')) {
  console.log(JSON.stringify(inspectHostedRun(), null, 2));
  process.exit(0);
}
const evidence = 'output/connected-accounts/' + new Date().toISOString().replace(/[:.]/g, '-');
await mkdir(evidence, { recursive: true });

const target = 'wsyzvaukhyclkjtyjezr';
try { process.loadEnvFile(process.env.LW_HOSTED_ENV_FILE ?? '.local/hosted.env'); } catch { /* Validate below without logging file contents. */ }
const env = process.env;
function candidateHash(path: string) {
  return existsSync(path) ? createHash('sha256').update(readFileSync(path)).digest('hex') : null;
}
const betaTarget = {apkSha256:candidateHash('build/Laro-Wika-Beta.apk'),portalSha256:candidateHash('build/Teacher-Portal-Pilot.zip'),
  backend:`https://${target}.supabase.co`,backendRevision:env.LW_BETA_BACKEND_REVISION || null};
const url = env.SUPABASE_URL;
const key = env.SUPABASE_PUBLISHABLE_KEY;
function publicKey(value: string | undefined) {
  if (!value || /YOUR_|REPLACE_|PLACEHOLDER/.test(value)) return false;
  if (value.startsWith('sb_publishable_')) return true;
  try {
    const claims = JSON.parse(Buffer.from(value.split('.')[1],'base64url').toString('utf8'));
    return claims.role==='anon' && claims.ref===target;
  } catch { return false; }
}
if (env.CONFIRM_DEVELOPMENT_PROJECT !== target || env.CONFIRM_HOSTED_PREFLIGHT !== 'reviewed-disposable-project' || url !== `https://${target}.supabase.co` ||
    !publicKey(key) ||
    !env.HOSTED_TEACHER_EMAIL || !env.HOSTED_TEACHER_PASSWORD || !env.HOSTED_OTHER_TEACHER_EMAIL || !env.HOSTED_OTHER_TEACHER_PASSWORD) {
  console.error('Hosted verification blocked: configure the ignored acceptance environment and complete the project preflight.');
  await writeFile(evidence + '/hosted.json', JSON.stringify({ project: target, status: 'blocked', reason: 'private two-teacher configuration or reviewed preflight unavailable', hosted_http: false, inbox_delivery: false, manual_native_ui: false, physical_android: false }, null, 2));
  process.exit(1);
}
let ledger: HostedRunLedger;
try { ledger = new HostedRunLedger(); }
catch {
  await writeFile(evidence + '/hosted.json', JSON.stringify({ project: target, status: 'blocked', reason: 'private ledger could not be exclusively created; inspect before retrying', hosted_http: false, inbox_delivery: false, manual_native_ui: false }, null, 2));
  console.error('Hosted run blocked. Inspect the private ledger before retrying.');
  process.exit(1);
}
const run = ledger.run;
await writeFile(evidence + '/hosted.json', JSON.stringify({run,project:target,status:'running',hosted_http:false,inbox_delivery:false,manual_native_ui:false,physical_android:false}, null, 2));
const passed: string[] = [];
const sessions: any[] = [];
let step = 'teacher login';
let completed = false;
async function request(path: string, body: object, token = '', origin?: string) {
  return ledger.request(path, body, async () => {
    const response = await fetch(url + path, { method:'POST', signal:AbortSignal.timeout(30000),
      headers:{'Content-Type':'application/json',apikey:key!,...(token?{Authorization:`Bearer ${token}`} : {}),...(origin?{Origin:origin}: {})}, body:JSON.stringify(body) });
    const data = response.status === 204 ? {} : await response.json();
    return {status:response.status,data,headers:response.headers};
  });
}
async function call(endpoint: string, body: object, token = '') {
  const result = await request('/functions/v1/' + endpoint,body,token);
  if (result.status >= 400 || result.data.error) throw new Error('Hosted request failed');
  return result.data;
}
async function auth(email: string, password: string) {
  const result = await request('/auth/v1/token?grant_type=password',{email,password});
  if (result.status !== 200 || !result.data.access_token) throw new Error('Acceptance teacher sign-in failed');
  sessions.push(result.data); return result.data;
}
function check(condition: unknown, name: string) { assert.ok(condition); passed.push(name); }
const account = (token: string, body: object) => call('account-api',body,token);
const learning = (token: string, body: object) => call('learning-api',body,token);
try {
  const teacher = await auth(env.HOSTED_TEACHER_EMAIL!,env.HOSTED_TEACHER_PASSWORD!);
  const other = await auth(env.HOSTED_OTHER_TEACHER_EMAIL!,env.HOSTED_OTHER_TEACHER_PASSWORD!);
  check((await account(teacher.access_token,{action:'me'})).role==='teacher','first teacher authorized');
  check((await account(other.access_token,{action:'me'})).role==='teacher','second teacher authorized');
  check(teacher.user.id!==other.user.id,'teachers use distinct identities');
  const {class:otherClass} = await account(other.access_token,{action:'create_class',operation_id:crypto.randomUUID(),name:run+' isolation'});
  check(Array.isArray((await account(other.access_token,{action:'students',class_id:otherClass.id})).students),'second teacher can read own roster');
  check((await request('/functions/v1/account-api',{action:'students',class_id:otherClass.id},teacher.access_token)).status===403,'first teacher cannot read second teacher roster');
  step = 'class and roster';
  const create = {action:'create_class',operation_id:crypto.randomUUID(),name:run};
  const {class:classroom} = await account(teacher.access_token,create);
  check((await account(teacher.access_token,create)).class.id===classroom.id,'class creation retry is idempotent');
  const username = 'qa.' + run.slice(6, 26).replaceAll('-', '');
  const operation_id = crypto.randomUUID();
  const roster = {action:'prepare_roster',class_id:classroom.id,operation_id,rows:[{username,first_name:'Fictional',last_name:'Pilot'}]};
  await account(teacher.access_token,roster);
  await account(teacher.access_token,roster);
  const processed = await account(teacher.access_token,{action:'process_roster',operation_id});
  check(processed.batch.state==='complete','fictional student provisioned');
  check((await request('/functions/v1/account-api',{action:'take_credentials',operation_id},other.access_token)).status===403,'second teacher cannot consume credential handoff');
  check((await request('/functions/v1/account-api',{action:'process_roster',operation_id},other.access_token)).status===403,'second teacher cannot process another roster');
  const handoff = await account(teacher.access_token,{action:'take_credentials',operation_id});
  const claimed = await request('/functions/v1/account-api',{action:'take_credentials',operation_id},teacher.access_token);
  check(claimed.status===409,'credentials are returned only once');
  const students = (await account(teacher.access_token,{action:'students',class_id:classroom.id})).students;
  const studentId = students.find((s:any)=>s.username===username).id;
  check((await request('/functions/v1/account-api',{action:'reset_password',student_id:studentId,operation_id:crypto.randomUUID()},other.access_token)).status===403,'second teacher cannot reset student password');
  const isolation = await request('/functions/v1/account-api',{action:'students',class_id:classroom.id},other.access_token);
  check(isolation.status===403,'second teacher cannot read class roster');
  step = 'student password and enrollment';
  let student = (await call('student-session',{action:'login',username,password:handoff.credentials[0].temporary_password})).session;
  const blocked = await request('/functions/v1/learning-api',{action:'workspace'},student.access_token);
  check(blocked.status===403,'temporary-password student cannot access learning');
  const password = 'Fictional!' + crypto.randomUUID();
  student = (await call('student-session',{action:'change_password',current_password:handoff.credentials[0].temporary_password,new_password:password},student.access_token)).session;
  sessions.push(student);
  await account(student.access_token,{action:'join_class',code:classroom.code});
  check((await request('/functions/v1/account-api',{action:'students',class_id:classroom.id},student.access_token)).status===403,'enrolled student cannot read the teacher roster');
  const rotated = await request('/auth/v1/token?grant_type=refresh_token',{refresh_token:student.refresh_token});
  check(rotated.status===200 && !!rotated.data.refresh_token,'hosted refresh returns rotated session');
  student = rotated.data; sessions.push(student);
  check((await account(student.access_token,{action:'me'})).profile.enrollment_confirmed,'refreshed session retains enrolled access');
  step = 'lesson publication and completion';
  const lesson_id = crypto.randomUUID();
  const content = {title:run,description:'Fictional hosted acceptance only',pages:[{text:'Nagtulungan ang mga bata.'}],glossary:[],questions:[{prompt:'Ano ang ginawa ng mga bata?',choices:['Nagtulungan','Natulog','Naglaro'],correct:0,explanation:'Sila ay nagtulungan.'}]};
  await learning(teacher.access_token,{action:'save_draft',class_id:classroom.id,lesson_id,version:0,operation_id:crypto.randomUUID(),content});
  for (const action of ['save_draft', 'publish', 'report']) {
    check((await request('/functions/v1/learning-api',{action,class_id:classroom.id,lesson_id,version:1,operation_id:crypto.randomUUID(),...(action==='save_draft'?{content}:{})},other.access_token)).status===403,'second teacher cannot '+action+' another lesson');
  }
  const otherWorkspace = await learning(other.access_token,{action:'workspace',class_id:otherClass.id});
  check(!otherWorkspace.lessons.some((lesson:any)=>lesson.id===lesson_id) && !otherWorkspace.drafts.some((draft:any)=>draft.id===lesson_id),'second teacher workspace excludes private lesson and draft');
  check((await request('/functions/v1/learning-api',{action:'workspace',class_id:classroom.id},other.access_token)).status===403,'second teacher cannot open another classroom workspace');
  await learning(teacher.access_token,{action:'publish',class_id:classroom.id,lesson_id,version:1,operation_id:crypto.randomUUID()});
  const workspace = await learning(student.access_token,{action:'workspace'});
  check(!('correct' in workspace.lessons[0].content.questions[0]),'published question hides answer key');
  const reading = {action:'reading',lesson_id,page:0,complete:true,operation_id:crypto.randomUUID()};
  const [receipt,duplicate] = await Promise.all([learning(student.access_token,reading),learning(student.access_token,reading)]);
  check(JSON.stringify(receipt)===JSON.stringify(duplicate),'duplicate completion returns immutable receipt');
  check((await learning(student.access_token,{action:'operation_status',operation_id:reading.operation_id})).confirmed,'lost-response lookup finds completion');
  await learning(student.access_token,{action:'start_attempt',lesson_id,operation_id:crypto.randomUUID()});
  await learning(student.access_token,{action:'answer',lesson_id,index:0,choice:0,operation_id:crypto.randomUUID()});
  const report = await learning(teacher.access_token,{action:'report',class_id:classroom.id,lesson_id});
  const record = report.students.find((s:any)=>s.id===studentId);
  check(record.reading.complete && record.attempt.score===1 && record.achievements.length===2,'teacher sees reading, result and both first-completion badges');
  const direct = await request('/rest/v1/lw_student_achievements',{student_id:studentId,achievement_id:'reading_5'},student.access_token);
  check(direct.status===401 || direct.status===403,'direct award writes rejected by database grants');
  step = 'eight-mode hosted acceptance';
  const eightId=crypto.randomUUID();
  const eightContent={...MODE_FIXTURES[0].content,title:run+' eight-mode fictional QA',activities:MODE_FIXTURES.flatMap(x=>x.content.activities!)};
  await learning(teacher.access_token,{action:'save_draft',class_id:classroom.id,lesson_id:eightId,version:0,operation_id:crypto.randomUUID(),content:eightContent});
  await learning(teacher.access_token,{action:'publish',class_id:classroom.id,lesson_id:eightId,version:1,operation_id:crypto.randomUUID()});
  const publicLesson=(await learning(student.access_token,{action:'workspace'})).lessons.find((x:any)=>x.id===eightId);
  check(publicLesson.content.activities.every((a:any)=>a.items.every((i:any)=>!('solution' in i)&&!('accepted' in i)&&!('rationales' in i))),'eight-mode answer keys remain private');
  await learning(student.access_token,{action:'reading',lesson_id:eightId,page:0,complete:true,operation_id:crypto.randomUUID()});
  for(const a of eightContent.activities){
    const started=await learning(student.access_token,{action:'start_activity',lesson_id:eightId,activity_id:a.id,operation_id:crypto.randomUUID(),practice:false});
    const item=a.items[0];
    const response=a.mode==='typing'?item.solution[0]:a.mode==='typed_answer'?' HINUHA ':item.solution;
    const submit={action:'submit_activity',lesson_id:eightId,activity_id:a.id,attempt_id:started.activity_attempt.id,index:0,response,operation_id:crypto.randomUUID()};
    const [first,retry]=await Promise.all([learning(student.access_token,submit),learning(student.access_token,submit)]);
    check(JSON.stringify(first)===JSON.stringify(retry)&&first.activity_attempt.complete,'hosted '+a.mode+' completion and duplicate receipt');
    check(first.activity_attempt.kind==='assessment'||first.activity_attempt.score===null,'practice '+a.mode+' does not claim an assessment grade');
  }
  const eightReport=await learning(teacher.access_token,{action:'report',class_id:classroom.id,lesson_id:eightId});
  check(eightReport.students.find((s:any)=>s.id===studentId).activity_attempts.length===8,'hosted teacher report includes all eight modes');
  await account(teacher.access_token,{action:'rename_class',class_id:classroom.id,name:run+' verified',operation_id:crypto.randomUUID()});
  await account(teacher.access_token,{action:'archive_class',class_id:classroom.id,operation_id:crypto.randomUUID()});
  check((await request('/functions/v1/learning-api',{action:'workspace'},student.access_token)).status>=400,'archived class rejects student access');
  check((await learning(teacher.access_token,{action:'report',class_id:classroom.id,lesson_id:eightId})).students.length===1,'archived class retains owner reports');
  await account(teacher.access_token,{action:'reactivate_class',class_id:classroom.id,operation_id:crypto.randomUUID()});
  check((await request('/functions/v1/account-api',{action:'me'},student.access_token)).status===401,'archive/reactivate requires fresh student login');
  student=(await call('student-session',{action:'login',username,password})).session;sessions.push(student);
  await account(teacher.access_token,{action:'deactivate_student',class_id:classroom.id,student_id:studentId,operation_id:crypto.randomUUID()});
  await account(teacher.access_token,{action:'reactivate_student',class_id:classroom.id,student_id:studentId,operation_id:crypto.randomUUID()});
  check((await request('/functions/v1/account-api',{action:'me'},student.access_token)).status===401,'deactivate/reactivate revokes old sessions');
  student=(await call('student-session',{action:'login',username,password})).session;sessions.push(student);
  step = 'password reset and old refresh rejection';
  const resetId = crypto.randomUUID();
  const reset = await account(teacher.access_token,{action:'reset_password',student_id:studentId,operation_id:resetId});
  const resetRetry = await account(teacher.access_token,{action:'reset_password',student_id:studentId,operation_id:resetId});
  check(resetRetry.delivered===true && resetRetry.credentials.length===0,'reset credentials cannot be retrieved twice');
  check((await request('/functions/v1/student-session',{action:'login',username,password})).status===401,'old student password rejected after reset');
  const old = await request('/functions/v1/account-api',{action:'me'},student.access_token);
  check(old.status===401,'pre-reset access token rejected');
  const refreshed = await request('/auth/v1/token?grant_type=refresh_token',{refresh_token:student.refresh_token});
  if (refreshed.status===200) {
    const rejected = await request('/functions/v1/account-api',{action:'me'},refreshed.data.access_token);
    check(rejected.status===401,'pre-reset refresh cannot regain application access');
  } else check(refreshed.status>=400,'pre-reset refresh revoked by Auth');
  const resetPassword = reset.credentials[0]?.temporary_password;
  check(typeof resetPassword==='string','reset returns a private temporary password');
  student=(await call('student-session',{action:'login',username,password:resetPassword})).session;sessions.push(student);
  check((await account(student.access_token,{action:'me'})).profile.must_change_password,'reset student must replace temporary password again');
  step = 'portal origin enforcement';
  const cors = await request('/functions/v1/account-api',{action:'me'},teacher.access_token,'https://larotwika.freedev.app');
  check(cors.status===200 && cors.headers.get('access-control-allow-origin')==='https://larotwika.freedev.app','deployed portal origin allowed');
  check((await request('/functions/v1/account-api',{action:'me'},teacher.access_token,'https://untrusted.example')).status===403,'untrusted origin blocked');
  completed = true;
} catch {
  console.error(`Hosted verification failed at: ${step}. No credentials were logged. Fictional records tagged ${run} may remain; inspect privately before retrying.`);
  process.exitCode = 1;
} finally {
  for (const session of sessions) await request('/auth/v1/logout?scope=local',{},session.access_token).catch(()=>{});
  await writeFile(evidence + '/hosted.json',JSON.stringify({run,project:target,betaTarget,status:completed?'passed':'failed',step,passed,hosted_http:completed,inbox_delivery:false,manual_native_ui:false,physical_android:false,scope:'Two-teacher HTTP acceptance; inbox and hands-on native acceptance are separate'},null,2));
  if (completed) {
    try { ledger.complete(); }
    catch {
      completed=false; process.exitCode=1;
      await writeFile(evidence + '/hosted.json',JSON.stringify({run,project:target,status:'failed',step:'private ledger reconciliation required',passed,hosted_http:false,inbox_delivery:false,manual_native_ui:false,physical_android:false},null,2));
    }
  }
  console.log(JSON.stringify({run,status:completed?'passed':'failed',passed:passed.length,report:evidence+'/hosted.json'}));
}
