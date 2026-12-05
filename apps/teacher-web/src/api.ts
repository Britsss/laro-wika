import type { SupabaseClient } from '@supabase/supabase-js';
const fixture = import.meta.env.DEV && import.meta.env.VITE_FIXTURE_MODE === 'true';
const url = fixture ? 'http://127.0.0.1:4181' : (import.meta.env.VITE_SUPABASE_URL ?? '').replace(/\/$/, '');
const key = fixture ? 'local-fixture' : import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY;
export const configured = Boolean(url && key && !url.includes('YOUR_PROJECT') && !key.includes('YOUR_'));
export const fixtureMode = fixture;
export const authStorageKey = `lw-teacher-portal-auth:${url}`;
let client: Promise<SupabaseClient> | undefined;
function getClient() {
  client ??= import('@supabase/supabase-js').then(({ createClient }) => createClient(url, key, {
    auth: { storageKey: authStorageKey, persistSession: true, autoRefreshToken: true, detectSessionInUrl: false },
  }));
  return client;
}
export class ApiError extends Error {
  constructor(public code: string, message: string, public status = 0) { super(message); }
}
export async function signIn(email: string, password: string) {
  if (!configured) throw new ApiError('configuration', 'Connect the development backend before signing in.');
  const { error } = await (await getClient()).auth.signInWithPassword({ email: email.trim(), password });
  if (error) throw new ApiError('credentials', 'Email or password did not match, or the account is unavailable.');
}
export async function signOut() {
  if (!client) return;
  const { error } = await (await client).auth.signOut({ scope: 'local' });
  if (error) throw new ApiError('sign_out', 'Sign-out could not be completed. Check your connection and try again.');
}
export async function getAccessToken() {
  if (!configured) return;
  const { data, error } = await (await getClient()).auth.getSession();
  if (error?.name === 'AuthRetryableFetchError') {
    throw new ApiError('unconfirmed', 'Could not check your session. Check your connection and reload to try again.');
  }
  return data.session?.access_token;
}
export async function api<T = any>(body: Record<string, unknown>): Promise<T> {
  const token = await getAccessToken();
  if (!token) throw new ApiError('session_expired', 'Your session expired. Sign in again.', 401);
  let response: Response;
  try {
    response = await fetch(url + '/functions/v1/account-api', { method: 'POST', signal: AbortSignal.timeout(30000),
      headers: { 'Content-Type': 'application/json', apikey: key, Authorization: `Bearer ${token}` }, body: JSON.stringify(body) });
  } catch { throw new ApiError('unconfirmed', 'No response received. Check your connection and try again.'); }
  const data = await response.json().catch(() => ({ error: { code: 'unconfirmed', message: 'The service response could not be read.' } }));
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw new ApiError('unconfirmed', 'The service response could not be read.', response.status);
  if (!response.ok || data.error) throw new ApiError(data.error?.code ?? 'service', data.error?.message ?? 'The account service is unavailable.', response.status);
  return data;
}
