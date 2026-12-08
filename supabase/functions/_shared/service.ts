import { AppError, assertPassword, digest, normalizeUsername, requireUuid, studentEmail, temporaryPassword, validateRoster, type Batch, type RosterRow } from './contracts.ts';

export type RecordData = Record<string, any>;
export interface Store {
  one(table: string, filters: RecordData): Promise<RecordData | null>;
  many(table: string, filters?: RecordData, pageKey?: string): Promise<RecordData[]>;
  insert(table: string, row: RecordData): Promise<RecordData>;
  update(table: string, filters: RecordData, values: RecordData): Promise<void>;
  rpc(name: string, args: RecordData): Promise<any>;
}
export interface AuthProvider {
  user(token: string): Promise<RecordData | null>;
  signIn(email: string, password: string): Promise<RecordData | null>;
  create(email: string, password: string, metadata: RecordData): Promise<string>;
  setPassword(userId: string, password: string, metadata: RecordData): Promise<void>;
  signOut(token: string): Promise<void>;
  passwordCompromised(password: string): Promise<boolean>;
}
export type Services = { store: Store; auth: AuthProvider; secret: string };
const denied = () => new AppError(403, 'not_allowed', 'This account cannot access that request.');
const avatarIds = new Set(['christian', 'irah', 'jeremia', 'lein', 'mariella', 'addie']);
const invalidLogin = () => new AppError(401, 'invalid_credentials', 'Hindi tugma ang username at password, o hindi aktibo ang account.');
async function requireTeacherSession(s: Services, user: RecordData) {
  if (!Array.isArray(user.amr) || !user.amr.some(entry => entry?.method === 'password')
      || typeof user.session_id !== 'string'
      || !await s.store.rpc('lw_teacher_session_exists', { p_user: user.id, p_session: user.session_id }))
    throw new AppError(401, 'session_invalid', 'Pumasok muli gamit ang password ng guro.');
}
export async function actor(services: Services, token: string) {
  const user = await services.auth.user(token);
  if (!user) throw new AppError(401, 'session_expired', 'Your session expired. Please sign in again.');
  const teacher = await services.store.one('lw_teachers', { id: user.id, active: true });
  if (teacher) {
    await requireTeacherSession(services, user);
    return { role: 'teacher', user, profile: teacher };
  }
  const student = await services.store.one('lw_students', { auth_user_id: user.id, status: 'active' });
  if (!student) throw denied();
  const binding = typeof user.session_id === 'string' ? await services.store.one('lw_student_sessions', { session_id: user.session_id, student_id: student.id }) : null;
  if (!binding || binding.password_version !== student.password_version || user.app_metadata?.lw_password_version !== student.password_version)
    throw new AppError(401, 'session_invalid', 'Your session is no longer valid. Please sign in again.');
  if (!await services.store.one('lw_teachers', { id: student.issuing_teacher_id, active: true })) throw denied();
  const classroom = await services.store.one('lw_classes', { id: student.class_id, active: true });
  if (student.enrollment_confirmed && !classroom) throw denied();
  return { role: 'student', user, profile: student };
}
async function ownClass(s: Services, teacher: string, classId: string) {
  if (!await s.store.one('lw_classes', { id: classId, teacher_id: teacher, active: true })) throw denied();
}
function studentView(row: RecordData) {
  return { id: row.id, class_id: row.class_id, username: row.username, first_name: row.first_name,
    last_name: row.last_name, display_name: `${row.first_name} ${row.last_name}`,
    status: row.status, must_change_password: row.must_change_password, enrollment_confirmed: row.enrollment_confirmed };
}
async function setPasswordConfirmed(s: Services, accountId: string, authId: string, password: string, version: number) {
  try { await s.auth.setPassword(authId, password, { lw_password_version: version, lw_role: 'student' }); }
  catch (error) {
    // An Auth write may have succeeded before a timeout. Confirm that exact
    // password/version instead of rotating credentials or leaving a false failure.
    const receipt = await s.auth.signIn(studentEmail(accountId), password).catch(() => null);
    if (!receipt || receipt.user.id !== authId || receipt.user.app_metadata?.lw_password_version !== version) throw error;
  }
}
export async function batchStatus(s: Services, id: string, teacher: string): Promise<Batch> {
  const batch = await s.store.one('lw_roster_batches', { id, teacher_id: teacher });
  if (!batch) throw denied();
  const students = await s.store.many('lw_students', { batch_id: id });
  const completed = students.filter(x => x.status === 'active').length;
  return { id, class_id: batch.class_id, state: batch.state, total: students.length, completed,
    failed: students.filter(x => x.provisioning_error).length,
    credentials_available: batch.state === 'complete' && !batch.credentials_claimed_at,
    students: students.map(x => ({ username: x.username, status: x.status, error: x.provisioning_error })) };
}
export async function accountAction(s: Services, token: string, body: RecordData): Promise<RecordData> {
  if (body.action === 'onboard_teacher') {
    const user = await s.auth.user(token);
    if (!user) throw new AppError(401, 'session_expired', 'Please sign in again.');
    if (!user.email_confirmed_at || !user.email || user.email.endsWith('.invalid') || user.app_metadata?.lw_role === 'student'
      || await s.store.one('lw_students', { auth_user_id: user.id })) throw denied();
    await requireTeacherSession(s, user);
    const name = typeof body.display_name === 'string' ? body.display_name.trim() : '';
    if (!name || name.length > 120 || /[\x00-\x1f]/.test(name)) throw new AppError(400, 'name', 'Enter your name (1–120 characters).');
    await s.store.rpc('lw_onboard_teacher', { p_id: user.id, p_name: name });
  }
  const who = await actor(s, token);
  if (body.action === 'me') {
    if (who.role === 'teacher') return { role: 'teacher', profile: { id: who.profile.id, display_name: who.profile.display_name, email: who.user.email } };
    const classroom = await s.store.one('lw_classes', { id: who.profile.class_id });
    return { role: 'student', profile: { ...studentView(who.profile), nickname: who.profile.nickname ?? '', avatar_id: who.profile.avatar_id ?? 'mariella' }, enrollment_confirmed: who.profile.enrollment_confirmed,
      class: who.profile.enrollment_confirmed ? { id: classroom!.id, name: classroom!.name, active: classroom!.active, code: classroom!.code } : null };
  }
  if (body.action === 'onboard_teacher' && who.role === 'teacher') return { role: 'teacher', profile: who.profile };
  if (body.action === 'update_student_profile')
    throw new AppError(400, 'display_name', 'I-update ang app para makapagtakda ng palayaw.');
  if (body.action === 'update_student_nickname') {
    if (who.role !== 'student' || who.profile.must_change_password || !who.profile.enrollment_confirmed) throw denied();
    const nickname = typeof body.nickname === 'string' ? body.nickname.trim() : null;
    if (nickname === null || [...nickname].length > 120 || /[\x00-\x1f\x7f]/.test(nickname))
      throw new AppError(400, 'nickname', 'Hanggang 120 karakter ang palayaw. Gumamit ng iisang linya.');
    return await s.store.rpc('lw_update_student_profile', { p_actor: who.user.id, p_version: who.profile.password_version,
      p_body: { action: body.action, nickname, operation_id: requireUuid(body.operation_id) } });
  }
  if (body.action === 'update_student_avatar') {
    if (who.role !== 'student' || who.profile.must_change_password || !who.profile.enrollment_confirmed) throw denied();
    if (typeof body.avatar_id !== 'string' || !avatarIds.has(body.avatar_id))
      throw new AppError(400, 'avatar_id', 'Pumili ng avatar mula sa listahan.');
    return await s.store.rpc('lw_update_student_profile', { p_actor: who.user.id, p_version: who.profile.password_version,
      p_body: { action: body.action, avatar_id: body.avatar_id, operation_id: requireUuid(body.operation_id) } });
  }
  if (who.role === 'student' && ['lookup_class', 'join_class'].includes(body.action)) {
    if (who.profile.must_change_password) throw denied();
    if (!await s.store.rpc('lw_rate_limit', { p_key: 'class:' + await digest(s.secret + who.profile.id), p_limit: 30 }))
      throw new AppError(429, 'rate_limited', 'Maghintay bago subukan muli.');
    const code = typeof body.code === 'string' ? body.code.replace(/\s/g, '').toUpperCase() : '';
    const classroom = /^[A-Z0-9]{6}$/.test(code) ? await s.store.one('lw_classes', { code, teacher_id: who.profile.issuing_teacher_id, active: true }) : null;
    if (!classroom) throw new AppError(404, 'class_code', 'Hindi makita ang klase. Suriin ang code o lumapit sa guro.');
    if (body.action === 'join_class') await s.store.rpc('lw_join_class', { p_student: who.profile.id, p_class: classroom.id });
    return { class: { id: classroom.id, name: classroom.name, active: true }, enrolled: body.action === 'join_class' };
  }
  if (who.role !== 'teacher') throw denied();
  const teacher = who.profile.id as string;
  if (body.action === 'classes') return { classes: (await s.store.many('lw_classes', body.include_archived === true ? { teacher_id: teacher } : { teacher_id: teacher, active: true })).map(x => ({ id: x.id, name: x.name, active: x.active, code: x.code })) };
  if (['rename_class','archive_class','reactivate_class','deactivate_student','reactivate_student'].includes(body.action)) {
    requireUuid(body.class_id); requireUuid(body.operation_id);
    if (body.action.endsWith('_student')) requireUuid(body.student_id);
    if (body.action === 'rename_class' && (typeof body.name !== 'string' || !body.name.trim() || body.name.trim().length>100 || /[\x00-\x1f]/.test(body.name))) throw new AppError(400,'class_name','Gumamit ng pangalan na may 1–100 character.');
    return await s.store.rpc('lw_class_lifecycle',{p_actor:teacher,p_action:body.action,p_body:body});
  }
  if (body.action === 'create_class') {
    const name = typeof body.name === 'string' ? body.name.trim() : '';
    if (!name || name.length > 100 || /[\x00-\x1f]/.test(name)) throw new AppError(400, 'class_name', 'Enter a class name with 1–100 characters.');
    const id = requireUuid(body.operation_id);
    const existing = await s.store.one('lw_classes', { id });
    if (existing) {
      if (existing.teacher_id !== teacher || existing.name !== name) throw new AppError(409, 'operation_conflict', 'This request belongs to different class details.');
      return { class: existing };
    }
    for (let attempt = 0; attempt < 5; attempt++) {
      try { return { class: await s.store.insert('lw_classes', { id, teacher_id: teacher, name }) }; }
      catch (error) {
        if (!(error instanceof AppError) || error.code !== 'duplicate') throw error;
        const retry = await s.store.one('lw_classes', { id, teacher_id: teacher, name });
        if (retry) return { class: retry };
      }
    }
    throw new AppError(503, 'class_code', 'Class code creation was interrupted. Retry the same request.');
  }
  if (body.action === 'students') {
    const classId = requireUuid(body.class_id); await ownClass(s, teacher, classId);
    return { students: (await s.store.many('lw_students', { class_id: classId })).map(studentView) };
  }
  if (body.action === 'validate_roster' || body.action === 'prepare_roster') {
    const classId = requireUuid(body.class_id); await ownClass(s, teacher, classId);
    const { rows, issues } = validateRoster(body.rows);
    if (issues.length) return { rows, issues };
    // Resume the exact immutable operation before checking its reserved usernames.
    const id = body.action === 'prepare_roster' ? requireUuid(body.operation_id) : null;
    const fingerprint = await digest(JSON.stringify(rows));
    const existing = id ? await s.store.one('lw_roster_batches', { id }) : null;
    if (existing) {
      if (existing.teacher_id !== teacher || existing.class_id !== classId || existing.fingerprint !== fingerprint)
        throw new AppError(409, 'operation_conflict', 'This import ID belongs to different roster details.');
      return { batch: await batchStatus(s, id!, teacher) };
    }
    const conflicts: string[] = await s.store.rpc('lw_username_conflicts', { p_keys: rows.map(row => normalizeUsername(row.username)) });
    for (let i = 0; i < rows.length; i++)
      if (conflicts.includes(normalizeUsername(rows[i].username)))
        issues.push({ row: i + 2, field: 'username', message: 'This username is already reserved. Choose a different username.' });
    if (issues.length || body.action === 'validate_roster') return { rows, issues };
    await s.store.rpc('lw_prepare_roster', { p_id: id, p_teacher: teacher, p_class: classId, p_fingerprint: fingerprint, p_rows: rows });
    return { batch: await batchStatus(s, id!, teacher) };
  }
  if (body.action === 'process_roster') {
    const id = requireUuid(body.operation_id), lease = crypto.randomUUID();
    const before = await batchStatus(s, id, teacher); await ownClass(s, teacher, before.class_id);
    if (!await s.store.rpc('lw_claim_batch', { p_id: id, p_teacher: teacher, p_lease: lease })) return { batch: before, busy: before.state !== 'complete' };
    try {
      const pending = (await s.store.many('lw_students', { batch_id: id, status: 'provisioning' })).slice(0, 10);
      const deadline = Date.now() + 45000;
      for (const row of pending) {
        if (Date.now() > deadline) break;
        try {
          const email = studentEmail(row.id);
          let authId = await s.store.rpc('lw_find_auth', { p_email: email });
          if (!authId) authId = await s.auth.create(email, await temporaryPassword(s.secret, row.id, row.password_version, row.temporary_password_format ?? 1), { lw_password_version: 1, lw_role: 'student' });
          await s.store.rpc('lw_finish_account', { p_id: row.id, p_auth: authId, p_batch: id, p_lease: lease });
        } catch {
          // No provider response, password or learner detail is included in diagnostics.
          await s.store.update('lw_students', { id: row.id, status: 'provisioning' }, { provisioning_error: 'Account setup was interrupted. Retry this import.' });
        }
      }
    } finally { await s.store.rpc('lw_release_batch', { p_id: id, p_lease: lease }); }
    return { batch: await batchStatus(s, id, teacher) };
  }
  if (body.action === 'roster_status') return { batch: await batchStatus(s, requireUuid(body.operation_id), teacher) };
  if (body.action === 'roster_history') {
    const classId = requireUuid(body.class_id); await ownClass(s, teacher, classId);
    return { batches: (await s.store.many('lw_roster_batches', { teacher_id: teacher, class_id: classId })).map(x => ({ id: x.id, state: x.state, created_at: x.created_at })) };
  }
  if (body.action === 'take_credentials') {
    const id = requireUuid(body.operation_id), batch = await batchStatus(s, id, teacher);
    await ownClass(s, teacher, batch.class_id);
    const rows = await s.store.rpc('lw_take_credentials', { p_id: id, p_teacher: teacher }) as Array<{ id: string; username: string; password_version: number; temporary_password_format: number }>;
    return { credentials: await Promise.all(rows.map(async row => ({ username: row.username,
      temporary_password: await temporaryPassword(s.secret, row.id, row.password_version, row.temporary_password_format ?? 1) }))) };
  }
  if (body.action === 'reset_password') {
    const id = requireUuid(body.operation_id), studentId = requireUuid(body.student_id);
    const op = await s.store.rpc('lw_begin_reset', { p_id: id, p_student: studentId, p_teacher: teacher });
    if (op.claimed) return { delivered: true, credentials: [] };
    const password = await temporaryPassword(s.secret, studentId, op.password_version, op.temporary_password_format ?? 1);
    if (op.state !== 'complete') {
      await setPasswordConfirmed(s, studentId, op.auth_user_id, password, op.password_version);
      await s.store.rpc('lw_finish_reset', { p_id: id, p_teacher: teacher });
    }
    const claimed = await s.store.rpc('lw_take_reset', { p_id: id, p_teacher: teacher });
    return { delivered: !claimed, credentials: claimed ? [{ username: op.username, temporary_password: password }] : [] };
  }
  throw new AppError(400, 'unknown_action', 'Unknown account request.');
}

export async function studentAction(s: Services, token: string, body: RecordData, clientIp?: string): Promise<RecordData> {
  if (body.action === 'login') {
    const username = typeof body.username === 'string' ? normalizeUsername(body.username) : '';
    const password = typeof body.password === 'string' ? body.password : '';
    const usernameHash = await digest(s.secret + ':username:' + username);
    const ipAllowed = !clientIp || await s.store.rpc('lw_rate_limit', { p_key: 'ip:' + await digest(s.secret + ':' + clientIp), p_limit: 60 });
    const userAllowed = ipAllowed && await s.store.rpc('lw_rate_limit', { p_key: `login:${usernameHash}`, p_limit: 8 });
    if (!ipAllowed || !userAllowed) throw new AppError(429, 'rate_limited', 'Maraming pagtatangka. Maghintay ng 15 minuto bago subukan muli.');
    if (username.length > 32 || password.length > 128 || !password) throw invalidLogin();
    const account = await s.store.one('lw_students', { username_key: username, status: 'active' });
    // Use the same Auth path for unknown usernames to reduce timing disclosure.
    const session = await s.auth.signIn(studentEmail(account?.id ?? '00000000-0000-4000-8000-000000000000'), password);
    if (!session || !account || session.user.id !== account.auth_user_id) throw invalidLogin();
    const verified = await s.auth.user(session.access_token);
    if (!verified?.session_id || verified.app_metadata?.lw_password_version !== account.password_version) throw invalidLogin();
    if (!await s.store.rpc('lw_bind_student_session', { p_student: account.id, p_session: verified.session_id, p_version: account.password_version })) throw invalidLogin();
    try { await actor(s, session.access_token); } catch { throw invalidLogin(); }
    return { session, must_change_password: account.must_change_password };
  }
  const who = await actor(s, token);
  if (who.role !== 'student') throw denied();
  if (body.action === 'logout') {
    await s.store.rpc('lw_revoke_student_sessions', { p_student: who.profile.id });
    await s.auth.signOut(token); return { signed_out: true };
  }
  if (body.action !== 'change_password') throw new AppError(400, 'unknown_action', 'Unknown account request.');
  const permitted = await s.store.rpc('lw_rate_limit', { p_key: 'password:' + await digest(s.secret + who.profile.id), p_limit: 8 });
  if (!permitted) throw new AppError(429, 'rate_limited', 'Maghintay ng 15 minuto bago subukan muli.');
  assertPassword(body.new_password);
  if (body.new_password === body.current_password) throw new AppError(400, 'same_password', 'Choose a new password, different from the temporary password.');
  const email = studentEmail(who.profile.id);
  const verified = await s.auth.signIn(email, typeof body.current_password === 'string' ? body.current_password : '');
  if (!verified) throw new AppError(401, 'current_password', 'Hindi tama ang kasalukuyang password.');
  if (await s.auth.passwordCompromised(body.new_password))
    throw new AppError(400, 'weak_password', 'Pumili ng ibang password. Lumitaw na ito sa talaan ng mga nakompromisong password.');
  const version = await s.store.rpc('lw_reserve_password', { p_id: who.profile.id, p_version: who.profile.password_version });
  await setPasswordConfirmed(s, who.profile.id, who.user.id, body.new_password, version);
  await s.store.update('lw_students', { id: who.profile.id, password_version: version }, { status: 'active', must_change_password: false });
  const session = await s.auth.signIn(email, body.new_password);
  if (!session) throw new AppError(503, 'sign_in_again', 'Password changed. Please sign in again with your new password.');
  const fresh = await s.auth.user(session.access_token);
  if (!fresh?.session_id || fresh.app_metadata?.lw_password_version !== version ||
      !await s.store.rpc('lw_bind_student_session', { p_student: who.profile.id, p_session: fresh.session_id, p_version: version }))
    throw new AppError(401, 'session_invalid', 'Please sign in again with your new password.');
  return { session, must_change_password: false };
}
