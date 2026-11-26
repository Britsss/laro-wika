import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createFixture, classId } from './support.ts';
import { accountAction, actor, studentAction } from '../supabase/functions/_shared/service.ts';
import { AppError } from '../supabase/functions/_shared/contracts.ts';

async function scenario(run: (f: Awaited<ReturnType<typeof createFixture>>, student: any, session: any, password: string) => Promise<void>) {
  const f = await createFixture();
  try {
    const operation_id = crypto.randomUUID();
    await accountAction(f.services, f.teacherToken, { action:'prepare_roster', operation_id, class_id:classId, rows:[{username:'session.learner',first_name:'Fictional',last_name:'Learner'}] });
    await accountAction(f.services, f.teacherToken, {action:'process_roster',operation_id});
    const password = (await accountAction(f.services,f.teacherToken,{action:'take_credentials',operation_id})).credentials[0].temporary_password;
    const session = (await studentAction(f.services,'',{action:'login',username:'session.learner',password},'session-test')).session;
    const student = (await f.services.store.one('lw_students',{username_key:'session.learner'}))!;
    await run(f,student,session,password);
  } finally { await f.db.close(); }
}
const invalid = (e: unknown) => e instanceof AppError && e.code === 'session_invalid';

test('password-verified sessions survive rotation and lost refresh replies without new bindings', async () => scenario(async (f,student,session) => {
  const request = {refresh_token:session.refresh_token};
  const rotated = await f.authRequest('token?grant_type=refresh_token',request);
  assert.notEqual(rotated.refresh_token,session.refresh_token);
  assert.equal(rotated.user.session_id,session.user.session_id);
  assert.deepEqual(await f.authRequest('token?grant_type=refresh_token',request),rotated);
  assert.equal((await actor(f.services,rotated.access_token)).profile.id,student.id);
  assert.equal((await f.services.store.many('lw_student_sessions',{student_id:student.id})).length,1);
}));

test('teacher reset rejects old access and refreshed old sessions even with current JWT metadata', async () => scenario(async (f,student,session) => {
  await accountAction(f.services,f.teacherToken,{action:'reset_password',operation_id:crypto.randomUUID(),student_id:student.id});
  await assert.rejects(()=>actor(f.services,session.access_token),invalid);
  const rotated = await f.authRequest('token?grant_type=refresh_token',{refresh_token:session.refresh_token});
  assert.equal(rotated.user.app_metadata.lw_password_version,2);
  await assert.rejects(()=>actor(f.services,rotated.access_token),invalid);
  await f.db.query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claims',$2,false)",[student.auth_user_id,JSON.stringify({session_id:rotated.user.session_id,app_metadata:rotated.user.app_metadata})]);
  await f.db.exec('set role authenticated');
  try {
    assert.equal((await f.db.query<{ready:boolean}>('select lw_student_ready() ready')).rows[0].ready,false);
    assert.equal((await f.db.query('select username from lw_students')).rows.length,0);
    await assert.rejects(()=>f.db.query('select * from lw_student_sessions'));
    await assert.rejects(()=>f.db.query('select lw_bind_student_session($1,$2,2)',[student.id,session.user.session_id]));
  } finally { await f.db.exec('reset role'); }
}));

test('password change binds only the replacement session and logout revokes every student binding', async () => scenario(async (f,student,session,password) => {
  const changed = (await studentAction(f.services,session.access_token,{action:'change_password',current_password:password,new_password:'FictionalChanged!2026'},'session-change')).session;
  await assert.rejects(()=>actor(f.services,session.access_token),invalid);
  const refreshedOld = await f.authRequest('token?grant_type=refresh_token',{refresh_token:session.refresh_token});
  await assert.rejects(()=>actor(f.services,refreshedOld.access_token),invalid);
  assert.equal((await actor(f.services,changed.access_token)).profile.id,student.id);
  const second = (await studentAction(f.services,'',{action:'login',username:'session.learner',password:'FictionalChanged!2026'},'session-second')).session;
  await studentAction(f.services,changed.access_token,{action:'logout'},'session-logout');
  await assert.rejects(()=>actor(f.services,second.access_token));
  await assert.rejects(()=>f.authRequest('token?grant_type=refresh_token',{refresh_token:second.refresh_token}));
  assert.equal((await f.services.store.many('lw_student_sessions',{student_id:student.id})).length,0);
}));

test('direct Auth login without service credential verification cannot bypass student bindings', async () => scenario(async (f,student,_session,password) => {
  const email = [...f.users.values()].find(u=>u.id===student.auth_user_id)!.email;
  const direct = (await f.services.auth.signIn(email,password))!;
  await assert.rejects(()=>actor(f.services,direct.access_token),invalid);
  assert.equal(await f.services.store.rpc('lw_bind_student_session',{p_student:student.id,p_session:crypto.randomUUID(),p_version:99}),false);
}));

test('reusing an older rotated ancestor outside the interval revokes its refresh chain', async () => scenario(async (f,_student,session) => {
  const child = await f.authRequest('token?grant_type=refresh_token',{refresh_token:session.refresh_token});
  const grandchild = await f.authRequest('token?grant_type=refresh_token',{refresh_token:child.refresh_token});
  f.refreshTokens.get(session.refresh_token)!.usedAt = Date.now()-11000;
  await assert.rejects(()=>f.authRequest('token?grant_type=refresh_token',{refresh_token:session.refresh_token}));
  await assert.rejects(()=>f.authRequest('token?grant_type=refresh_token',{refresh_token:grandchild.refresh_token}));
  assert.equal(await f.services.auth.user(grandchild.access_token),null);
}));
