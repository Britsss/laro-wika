import { createClient } from '@supabase/supabase-js';
import { assertPassword } from '../supabase/functions/_shared/contracts.ts';
const { SUPABASE_URL, SUPABASE_SECRET_KEY, BOOTSTRAP_TEACHER_EMAIL, BOOTSTRAP_TEACHER_PASSWORD, BOOTSTRAP_TEACHER_NAME } = process.env;
if (!SUPABASE_URL || !SUPABASE_SECRET_KEY || !BOOTSTRAP_TEACHER_EMAIL || !BOOTSTRAP_TEACHER_PASSWORD || !BOOTSTRAP_TEACHER_NAME)
  throw new Error('Load the ignored server environment before bootstrapping a teacher.');
if (process.env.CONFIRM_DEVELOPMENT_PROJECT !== 'wsyzvaukhyclkjtyjezr' || new URL(SUPABASE_URL).hostname !== 'wsyzvaukhyclkjtyjezr.supabase.co')
  throw new Error('Verify the designated disposable development project and set CONFIRM_DEVELOPMENT_PROJECT before running this tool.');
assertPassword(BOOTSTRAP_TEACHER_PASSWORD);
const client = createClient(SUPABASE_URL, SUPABASE_SECRET_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
// Reuse an existing authenticated teacher identity; never reset an existing password.
let id: string | undefined;
for (let page = 1; !id; page++) {
  const { data, error } = await client.auth.admin.listUsers({ page, perPage: 100 });
  if (error) throw new Error('Could not inspect development Auth identities.');
  id = data.users.find(u => u.email?.toLowerCase() === BOOTSTRAP_TEACHER_EMAIL.toLowerCase())?.id;
  if (data.users.length < 100) break;
}
if (!id) {
  const { data, error } = await client.auth.admin.createUser({ email: BOOTSTRAP_TEACHER_EMAIL, password: BOOTSTRAP_TEACHER_PASSWORD, email_confirm: true });
  if (error) throw new Error('Could not create the development teacher identity.'); id = data.user.id;
}
const { error } = await client.from('lw_teachers').upsert({ id, display_name: BOOTSTRAP_TEACHER_NAME, active: true });
if (error) throw new Error('Could not prepare the teacher profile. Check that the account migration is installed.');
console.log('Development teacher account is ready. No credentials were printed.');
