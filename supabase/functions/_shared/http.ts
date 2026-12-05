import { AppError } from './contracts.ts';
import { jsonHeaders } from './response-headers.ts';
import { createClient } from '@supabase/supabase-js';
import { accountAction, studentAction, type Services, type Store, type AuthProvider, type RecordData } from './service.ts';
import { learningAction } from './learning.ts';
import { passwordCompromised } from './password-screening.ts';

function avatarErrorMessage(code: string): string {
  switch (code) {
    case 'avatar_id': return 'Pumili ng avatar mula sa listahan.';
    case 'not_allowed': return 'Hindi mapalitan ang avatar gamit ang account na ito. Humingi ng tulong sa guro.';
    case 'session_expired':
    case 'session_invalid': return 'Mag-sign in muli para mapalitan ang iyong avatar.';
    case 'operation_conflict': return 'Hindi tugma ang kahilingan. Subukang i-save muli ang avatar.';
    default: return 'Hindi ma-save ang avatar. Subukan muli mamaya.';
  }
}

export function handler(s: Services, endpoint: 'account-api' | 'student-session' | 'learning-api', origins: string[], trustCloudflareClientIp = false) {
  return async (request: Request) => {
    const origin = request.headers.get('origin');
    const headers: Record<string, string> = { ...jsonHeaders, 'Pragma': 'no-cache',
      'Vary': 'Origin', 'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
    if (origin && origins.includes(origin)) headers['Access-Control-Allow-Origin'] = origin;
    if (origin && !origins.includes(origin)) return new Response(JSON.stringify({ error: { code: 'origin', message: 'This portal origin is not allowed.' } }), { status: 403, headers });
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers });
    let avatarRequest = false;
    try {
      if (request.method !== 'POST') throw new AppError(405, 'method', 'Use POST for account requests.');
      if (Number(request.headers.get('content-length') ?? 0) > 65536) throw new AppError(413, 'body_size', 'The roster is too large.');
      const reader = request.body?.getReader(); let size = 0, chunks: Uint8Array[] = [];
      if (reader) while (true) {
        const chunk = await reader.read(); if (chunk.done) break;
        size += chunk.value.length;
        if (size > 65536) { await reader.cancel(); throw new AppError(413, 'body_size', 'The roster is too large.'); }
        chunks.push(chunk.value);
      }
      const data = new Uint8Array(size); let offset = 0;
      for (const chunk of chunks) { data.set(chunk, offset); offset += chunk.length; }
      let body: RecordData;
      try { body = JSON.parse(new TextDecoder().decode(data)); } catch { throw new AppError(400, 'json', 'Invalid request body.'); }
      if (!body || typeof body !== 'object' || Array.isArray(body)) throw new AppError(400, 'json', 'Invalid request body.');
      avatarRequest = endpoint === 'account-api' && body.action === 'update_student_avatar';
      const token = request.headers.get('authorization')?.replace(/^Bearer\s+/i, '') ?? '';
      const ip = trustCloudflareClientIp ? request.headers.get('cf-connecting-ip')?.trim() : undefined;
      const result = endpoint === 'learning-api' ? await learningAction(s, token, body) : endpoint === 'account-api' ? await accountAction(s, token, body) : await studentAction(s, token, body, ip);
      return new Response(JSON.stringify(result), { headers });
    } catch (error) {
      const safe = error instanceof AppError ? error : new AppError(503, 'service_unavailable', 'The request could not be confirmed. Check its status before trying again.');
      const message = avatarRequest ? avatarErrorMessage(safe.code) : safe.message;
      return new Response(JSON.stringify({ error: { code: safe.code, message } }), { status: safe.status, headers });
    }
  };
}

export function supabaseServices(url: string, publishable: string, secretKey: string, passwordSecret: string): Services {
  if (!/^https:\/\//.test(url) && !/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(url)) throw new Error('Use HTTPS for Supabase.');
  if (passwordSecret.length < 32 || passwordSecret.startsWith('REPLACE_')) throw new Error('Configure the stable roster password secret.');
  const options = { auth: { persistSession: false, autoRefreshToken: false }, global: {
    fetch: (input: RequestInfo | URL, init?: RequestInit) => fetch(input, { ...init, signal: AbortSignal.timeout(10000) }),
  } };
  // Never sign a user into the privileged client. Each Auth request gets its own client.
  const admin = createClient(url, secretKey, options);
  const publicClient = () => createClient(url, publishable, options);
  function providerError(error: { code?: string; message?: string }): never {
    if (error.code === '23505') throw new AppError(409, 'duplicate', 'A username or request is already reserved. Recheck the roster.');
    if (error.message?.includes('operation_conflict')) throw new AppError(409, 'operation_conflict', 'This request ID belongs to different details.');
    if (error.message?.includes('credentials_unavailable')) throw new AppError(409, 'credentials_unavailable', 'These credentials were already retrieved. Reset the password if the handoff was lost.');
    if (error.message?.includes('account_busy')) throw new AppError(409, 'account_busy', 'A password operation is still in progress. Wait two minutes before retrying the same request.');
    if (error.message === 'lesson_locked') throw new AppError(409, 'lesson_locked', 'Tapusin muna ang pagbasa sa naunang aralin.');
    if (error.message === 'lesson_archived') throw new AppError(409, 'lesson_archived', 'Naka-archive ang aralin. Maipapasa ang nakabinbing gawain kapag ibinalik ito.');
    if (error.message?.includes('not_owned')) throw new AppError(403, 'not_allowed', 'This account cannot access that request.');
    throw new AppError(503, 'provider', 'The account service could not confirm this request. Check its status before retrying.');
  }
  function filtered(builder: any, filters: RecordData) {
    for (const [key, value] of Object.entries(filters)) builder = value === null ? builder.is(key, null) : builder.eq(key, value);
    return builder;
  }
  const store: Store = {
    many: async (table, filters = {}, pageKey) => {
      const query = () => filtered(admin.from(table).select('*'), filters);
      if (!pageKey) {
        const { data, error } = await query();
        if (error) providerError(error);
        return data;
      }
      const rows: RecordData[] = [];
      const pageSize = 500;
      let cursor: string | undefined;
      for (;;) {
        const page = query().order(pageKey).limit(pageSize);
        const { data, error } = await (cursor === undefined ? page : page.gt(pageKey, cursor));
        if (error) providerError(error);
        rows.push(...data);
        if (data.length < pageSize) return rows;
        cursor = data[data.length - 1][pageKey];
      }
    },
    one: async (table, filters) => { const { data, error } = await filtered(admin.from(table).select('*'), filters).limit(1).maybeSingle(); if (error) providerError(error); return data; },
    insert: async (table, row) => { const { data, error } = await admin.from(table).insert(row).select('*').single(); if (error) providerError(error); return data!; },
    update: async (table, filters, values) => { const { error } = await filtered(admin.from(table).update(values), filters); if (error) providerError(error); },
    rpc: async (name, args) => { const { data, error } = await admin.rpc(name, args); if (error) providerError(error); return data; },
  };
  const auth: AuthProvider = {
    passwordCompromised,
    user: async token => {
      if (!token) return null;
      const { data, error } = await publicClient().auth.getUser(token);
      if (error) { if (error.status === 401 || error.status === 403) return null; providerError(error); }
      if (!data.user) return null;
      // getUser authenticates the bearer, but returns CURRENT metadata. Authorization
      // must use the metadata carried by that verified JWT so old tokens stay invalid.
      try {
        const encoded = token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
        const claims = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(encoded), c => c.charCodeAt(0))));
        if (claims.sub !== data.user.id || !Number.isFinite(claims.exp) || claims.exp <= Date.now() / 1000) return null;
        return { ...data.user, session_id: claims.session_id, amr: claims.amr, app_metadata: claims.app_metadata ?? {} };
      } catch { return null; }
    },
    signIn: async (email, password) => { const { data, error } = await publicClient().auth.signInWithPassword({ email, password }); if (error) { if (error.status === 400 || error.status === 401) return null; if (error.status === 429) throw new AppError(429, 'rate_limited', 'Maghintay bago subukan muli.'); providerError(error); } return data.session; },
    create: async (email, password, metadata) => { const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true, app_metadata: metadata }); if (error) providerError(error); return data.user!.id; },
    setPassword: async (id, password, metadata) => { const { error } = await admin.auth.admin.updateUserById(id, { password, app_metadata: metadata }); if (error) providerError(error); },
    signOut: async token => { const { error } = await admin.auth.admin.signOut(token, 'global'); if (error) providerError(error); },
  };
  return { store, auth, secret: passwordSecret };
}
