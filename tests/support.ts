import { PGlite } from '@electric-sql/pglite';
import { readFile } from 'node:fs/promises';
import { AppError, assertPassword } from '../supabase/functions/_shared/contracts.ts';
import type { AuthProvider, RecordData, Services, Store } from '../supabase/functions/_shared/service.ts';

export const teacherId = '11111111-1111-4111-8111-111111111111';
export const otherTeacherId = '22222222-2222-4222-8222-222222222222';
export const classId = '33333333-3333-4333-8333-333333333333';
export const otherClassId = '44444444-4444-4444-8444-444444444444';
export const secret = 'fictional-test-only-secret-not-for-hosted-use-2026';
function identifier(input: string) { if (!/^[a-z_]+$/.test(input)) throw new Error('Invalid SQL identifier'); return '"' + input + '"'; }
export async function applyReportDatesMigration(db: PGlite) {
  await db.exec(await readFile(new URL('../supabase/migrations/20261127141159_ulat_result_dates.sql', import.meta.url), 'utf8'));
}
export async function applyLessonSequenceMigration(db: PGlite) {
  await db.exec(await readFile(new URL('../supabase/migrations/20261127144852_lesson_sequence.sql', import.meta.url), 'utf8'));
}
export async function applyExpandedBadgesMigration(db: PGlite) {
  await db.exec(await readFile(new URL('../supabase/migrations/20261203020420_expanded_achievement_badges.sql', import.meta.url), 'utf8'));
}
export async function applyAchievementCollectionMigration(db: PGlite) {
  await db.exec(await readFile(new URL('../supabase/migrations/20261203120000_achievement_collection.sql', import.meta.url), 'utf8'));
}
export async function createFixture(entryMigration = true, achievementsMigration = true, temporaryPasswordMigration = true, reportDatesMigration = true, lessonSequenceMigration = true, expandedBadgesMigration = true, achievementCollectionMigration = true) {
  const db = new PGlite();
  await db.exec(`create role anon; create role authenticated; create role service_role bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, email text unique);
    create table auth.sessions(id uuid primary key, user_id uuid not null references auth.users(id), not_after timestamptz);
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid; $$;
    create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb; $$;
    grant usage on schema public,auth to anon,authenticated,service_role;
    grant execute on function auth.uid(),auth.jwt() to anon,authenticated,service_role;`);
  await db.exec(await readFile(new URL('../supabase/migrations/202610200001_account_foundation.sql', import.meta.url), 'utf8'));
  if (entryMigration) await db.exec(await readFile(new URL('../supabase/migrations/202610200002_entry_flows.sql', import.meta.url), 'utf8'));
  if (entryMigration) await db.exec(await readFile(new URL('../supabase/migrations/202610200003_learning.sql', import.meta.url), 'utf8'));
  if (entryMigration && achievementsMigration) await db.exec(await readFile(new URL('../supabase/migrations/202610280001_achievements.sql', import.meta.url), 'utf8'));
  if (entryMigration) await db.exec(await readFile(new URL('../supabase/migrations/202610290001_session_security.sql', import.meta.url), 'utf8'));
  if (entryMigration && achievementsMigration) {
    await db.exec(await readFile(new URL('../supabase/migrations/202610300001_eight_activities.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/202610300002_class_lifecycle.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/20261111031357_native_accounts_standalone_games.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/20261201140241_student_avatars.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/202612050001_student_nicknames.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/20261201134709_voice_answer_retry.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/20261201150721_spoken_answer_retry.sql', import.meta.url), 'utf8'));
    await db.exec(await readFile(new URL('../supabase/migrations/202612030001_published_lesson_revisions.sql', import.meta.url), 'utf8'));
  }
  if (temporaryPasswordMigration) await db.exec(await readFile(new URL('../supabase/migrations/20261113035138_shorter_temporary_passwords.sql', import.meta.url), 'utf8'));
  if (entryMigration && achievementsMigration && reportDatesMigration) await applyReportDatesMigration(db);
  if (entryMigration && achievementsMigration && lessonSequenceMigration) await applyLessonSequenceMigration(db);
  await db.exec(await readFile(new URL('../supabase/migrations/202611280001_teacher_entry_security.sql', import.meta.url), 'utf8'));
  if (entryMigration && achievementsMigration && expandedBadgesMigration) await applyExpandedBadgesMigration(db);
  if (entryMigration && achievementsMigration && lessonSequenceMigration) {
    await db.exec(await readFile(new URL('../supabase/migrations/20261203030000_lesson_archive.sql', import.meta.url), 'utf8'));
  }
  if (entryMigration && achievementsMigration && expandedBadgesMigration) {
    await db.exec(await readFile(new URL('../supabase/migrations/20261203113203_recorded_game_attempts.sql', import.meta.url), 'utf8'));
    if (achievementCollectionMigration) await applyAchievementCollectionMigration(db);
  }
  const where = (filters: RecordData) => {
    const entries = Object.entries(filters);
    return { sql: entries.length ? ' where ' + entries.map(([k, v], i) => `${identifier(k)} is not distinct from $${i + 1}`).join(' and ') : '', values: entries.map(x => x[1]) };
  };
  const store: Store = {
    many: async (table, filters = {}) => { const w = where(filters); return (await db.query(`select * from public.${identifier(table)}${w.sql}`, w.values)).rows as RecordData[]; },
    one: async (table, filters) => { const w = where(filters); return ((await db.query(`select * from public.${identifier(table)}${w.sql} limit 1`, w.values)).rows[0] as RecordData) ?? null; },
    insert: async (table, row) => (await db.query(`insert into public.${identifier(table)} (${Object.keys(row).map(identifier).join(',')}) values (${Object.keys(row).map((_, i) => '$' + (i + 1)).join(',')}) returning *`, Object.values(row))).rows[0] as RecordData,
    update: async (table, filters, values) => {
      const keys = Object.keys(values), w = where(filters); const shifted = w.sql.replace(/\$(\d+)/g, (_, n) => '$' + (Number(n) + keys.length));
      await db.query(`update public.${identifier(table)} set ${keys.map((k, i) => `${identifier(k)}=$${i + 1}`).join(',')}${shifted}`, [...Object.values(values), ...w.values]);
    },
    rpc: async (name, args) => {
      try {
        const params = Object.entries(args);
        const result = await db.query(`select public.${identifier(name)}(${params.map(([k], i) => `${identifier(k)} => $${i + 1}`).join(',')}) as value`, params.map(([, v]) => Array.isArray(v) ? JSON.stringify(v) : v));
        return (result.rows[0] as RecordData).value;
      } catch (e) {
        const message = e instanceof Error ? e.message : '';
        if (message.includes('duplicate key')) throw new AppError(409, 'duplicate', 'Duplicate key.');
        if (message.includes('credentials_unavailable')) throw new AppError(409, 'credentials_unavailable', 'Credentials have already been retrieved.');
        if (message.includes('operation_conflict')) throw new AppError(409, 'operation_conflict', 'Operation conflict.');
        if (message === 'lesson_locked') throw new AppError(409, 'lesson_locked', 'Tapusin muna ang pagbasa sa naunang aralin.');
        if (message === 'lesson_archived') throw new AppError(409, 'lesson_archived', 'Naka-archive ang aralin.');
        if (message.includes('not_owned')) throw new AppError(403, 'not_allowed', 'This class belongs to a different teacher.');
        throw e;
      }
    },
  };
  const users = new Map<string, { id: string; email: string; password: string; app_metadata: RecordData; confirmed?: boolean; name?: string }>();
  const sessions = new Map<string, RecordData>();
  const failures = { creates: 0, afterAuth: 0, passwordReplies: 0 };
  const refreshTokens = new Map<string, { userId: string; sessionId: string; method: string; next?: RecordData; usedAt?: number }>();
  async function session(user: RecordData, sessionId: string = crypto.randomUUID(), method = 'password') {
    await db.query('insert into auth.sessions(id,user_id) values($1,$2) on conflict do nothing', [sessionId, user.id]);
    const access_token = crypto.randomUUID();
    const safe = { id: user.id, session_id: sessionId, amr: [{ method }], user_metadata: { display_name: user.name }, email: user.email, email_confirmed_at: user.confirmed === false ? null : new Date().toISOString(), app_metadata: { ...user.app_metadata } };
    sessions.set(access_token, safe);
    const refresh_token = crypto.randomUUID();
    refreshTokens.set(refresh_token, { userId: user.id, sessionId, method });
    return { access_token, refresh_token, token_type: 'bearer', expires_in: 3600, expires_at: Math.floor(Date.now()/1000)+3600, user: safe };
  }
  async function revokeSessions(token: string, local = false) {
    const owner = sessions.get(token);
    if (!owner) return;
    if (local) await db.query('delete from auth.sessions where id = $1', [owner.session_id]);
    else await db.query('delete from auth.sessions where user_id = $1', [owner.id]);
    for (const [key, value] of sessions)
      if (local ? value.session_id === owner.session_id : value.id === owner.id) sessions.delete(key);
    for (const [key, value] of refreshTokens)
      if (local ? value.sessionId === owner.session_id : value.userId === owner.id) refreshTokens.delete(key);
  }
  const auth: AuthProvider = {
    passwordCompromised: async () => false,
    user: async token => sessions.get(token) ?? null,
    signIn: async (email, password) => { const user = users.get(email); return user?.password === password && user.confirmed !== false ? session(user) : null; },
    create: async (email, password, metadata) => {
      if (failures.creates > 0) { failures.creates--; throw new Error('Simulated provider unavailable'); }
      if (users.has(email)) throw new Error('Already created');
      const id = crypto.randomUUID();
      await db.query('insert into auth.users(id,email) values($1,$2)', [id, email]);
      users.set(email, { id, email, password, app_metadata: metadata });
      if (failures.afterAuth > 0) { failures.afterAuth--; throw new Error('Simulated lost Auth reply'); }
      return id;
    },
    setPassword: async (id, password, metadata) => {
      const user = [...users.values()].find(x => x.id === id); if (!user) throw new Error('Unknown user');
      user.password = password; user.app_metadata = { ...user.app_metadata, ...metadata };
      if (failures.passwordReplies > 0) { failures.passwordReplies--; throw new Error('Simulated lost password reply'); }
    },
    signOut: revokeSessions,
  };
  for (const [id, email, display] of [[teacherId,'teacher@example.test','Teacher Sam'],[otherTeacherId,'other@example.test','Teacher Lee']]) {
    await db.query('insert into auth.users(id,email) values($1,$2)', [id, email]);
    await store.insert('lw_teachers', { id, display_name: display });
    users.set(email, { id, email, password: 'FictionalTeacher!2026', app_metadata: {} });
  }
  await store.insert('lw_classes', { id: classId, teacher_id: teacherId, name: 'Grade 6 · Sampaguita' });
  await store.insert('lw_classes', { id: otherClassId, teacher_id: otherTeacherId, name: 'Grade 6 · Ilang-ilang' });
  const teacherToken = (await auth.signIn('teacher@example.test', 'FictionalTeacher!2026'))!.access_token as string;
  const otherToken = (await auth.signIn('other@example.test', 'FictionalTeacher!2026'))!.access_token as string;
  const services: Services = { store, auth, secret };
  const emailCodes = new Map<string, { code: string; type: string; expires: number; sent: number }>();
  async function authRequest(path: string, body: RecordData, token = ''): Promise<RecordData> {
    const email = String(body.email ?? '').trim().toLowerCase();
    const key = path.split('?')[0];
    if (key === 'token' && path.includes('grant_type=refresh_token')) {
      const prior = refreshTokens.get(body.refresh_token);
      if (!prior) throw new AppError(400, 'refresh_token_not_found', 'Sign in again.');
      if (prior.next) {
        // Match Auth's short reuse interval and direct-parent lost-response recovery.
        if (Date.now() - (prior.usedAt ?? 0) <= 10000 || !refreshTokens.get(prior.next.refresh_token)?.next) return prior.next;
        for (const [key, value] of refreshTokens) if (value.sessionId === prior.sessionId) refreshTokens.delete(key);
        for (const [key, value] of sessions) if (value.session_id === prior.sessionId) sessions.delete(key);
        await db.query('delete from auth.sessions where id = $1', [prior.sessionId]);
        throw new AppError(400, 'refresh_token_already_used', 'Sign in again.');
      }
      const user = [...users.values()].find(x => x.id === prior.userId);
      if (!user) throw new AppError(400, 'refresh_token_not_found', 'Sign in again.');
      prior.next = await session(user, prior.sessionId, prior.method);
      prior.usedAt = Date.now();
      return prior.next;
    }
    if (key === 'signup' || key === 'recover' || key === 'resend') {
      // Hosted Auth accepts these requests without sending a signup email.
      if (key !== 'recover' && users.has(email) && users.get(email)!.confirmed !== false)
        return key === 'signup' ? { id: crypto.randomUUID(), identities: [] } : {};
      if (key === 'resend' && !users.has(email)) return {};
      const previous = emailCodes.get(email);
      if (previous && previous.sent + 60000 > Date.now()) throw new AppError(429, 'rate_limited', 'Wait before requesting another code.');
      if (key === 'signup') {
        assertPassword(body.password);
        if (!users.has(email)) {
          await auth.create(email, body.password, {});
          users.get(email)!.confirmed = false;
          users.get(email)!.name = body.data?.display_name;
        }
      }
      if (users.has(email)) emailCodes.set(email, { code: '12345678', type: key === 'recover' ? 'recovery' : 'signup', expires: Date.now() + 600000, sent: Date.now() });
      if (key === 'signup') return { id: users.get(email)!.id, identities: [{ provider: 'email' }] };
      return {};
    }
    if (key === 'verify') {
      const code = emailCodes.get(email);
      if (!code || code.code !== body.token || code.type !== body.type || code.expires < Date.now()) throw new AppError(400, 'otp_expired', 'Wrong or expired code.');
      emailCodes.delete(email);
      const user = users.get(email)!; user.confirmed = true;
      return session(user, undefined, 'otp');
    }
    if (key === 'user') {
      const user = await auth.user(token);
      if (!user) throw new AppError(401, 'session', 'Verify the reset code again.');
      assertPassword(body.password);
      await auth.setPassword(user.id, body.password, {}); return { id: user.id };
    }
    if (key === 'logout') {
      await revokeSessions(token, path.includes('scope=local'));
      return {};
    }
    throw new AppError(404, 'route', 'Unknown fictional Auth route.');
  }
  return { db, services, users, sessions, failures, teacherToken, otherToken, authRequest, emailCodes, refreshTokens };
}
