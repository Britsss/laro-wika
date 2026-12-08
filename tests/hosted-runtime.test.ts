import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createHostedServices,hostedHandler } from '../supabase/functions/_shared/hosted-runtime.ts';
import { createFixture } from './support.ts';
import { authPatch } from '../tools/hosted-auth-config.ts';
const fictional='fictional-only-stable-roster-secret-for-local-tests';
const env=(values:Record<string,string>)=>(key:string)=>values[key];
test('auth settings use code-only templates, require confirmation and leave SMTP credentials untouched',()=>{
 const p=authPatch('<p>{{ .Token }}</p>','<p>{{ .Token }}</p>');
 assert.equal(p.mailer_otp_length,8);assert.equal(p.mailer_otp_exp,600);assert.equal(p.password_min_length,8);assert.ok(p.password_required_characters.startsWith("abcdefghijklmnopqrstuvwxyz:ABCDEFGHIJKLMNOPQRSTUVWXYZ:0123456789:!"));assert.equal(p.mailer_autoconfirm,false);
 assert.equal(authPatch('{{ .Token }}','{{ .Token }}',true).password_hibp_enabled,true);
 assert.ok(!('smtp_pass' in p));assert.ok(!('smtp_host' in p));assert.throws(()=>authPatch('<a>link only</a>','{{ .Token }}'));
});
test('hosted runtime reads built-in modern keys and a server-only Vault secret',async()=>{
 let reads=0;
 const services=await createHostedServices(env({SUPABASE_URL:'https://fictional.supabase.co',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'fictional-public-key'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'fictional-server-key'})}),async(url,key)=>{
  reads++;assert.equal(url,'https://fictional.supabase.co');assert.equal(key,'fictional-server-key');return fictional;
 });
 assert.equal(services.secret,fictional);assert.equal(reads,1);
});
test('explicit private environment overrides remain compatible and malformed/missing keys fail closed',async()=>{
 const services=await createHostedServices(env({SUPABASE_URL:'https://fictional.supabase.co',LW_PUBLISHABLE_KEY:'fictional-public-key',LW_SECRET_KEY:'fictional-server-key',ROSTER_PASSWORD_SECRET:fictional,SUPABASE_SECRET_KEYS:'invalid JSON'}),async()=>{throw new Error('Vault must not be used for explicit override');});
 assert.equal(services.secret,fictional);
 await assert.rejects(()=>createHostedServices(env({SUPABASE_URL:'https://fictional.supabase.co',SUPABASE_PUBLISHABLE_KEYS:'invalid JSON'})),/configuration/);
 await assert.rejects(()=>createHostedServices(env({SUPABASE_URL:'https://fictional.supabase.co',SUPABASE_ANON_KEY:'fictional-anon',SUPABASE_SERVICE_ROLE_KEY:'fictional-role'}),async()=>null),/unavailable/);
});
test('initialization failures do not leak errors, cache a failed boot or bypass handler authorization',async()=>{
 const f=await createFixture();let starts=0;
 try {
  const serve=hostedHandler('account-api',env({}),async()=>{starts++;if(starts===1)throw new Error('fictional-sensitive-marker');return f.services;});
  const request=()=>new Request('https://fictional/account-api',{method:'POST',headers:{origin:'https://larotwika.freedev.app'},body:JSON.stringify({action:'me'})});
  const first=await serve(request());assert.equal(first.status,503);assert.ok(!(await first.text()).includes('fictional-sensitive-marker'));
  assert.equal((await serve(request())).status,401);assert.equal((await serve(request())).status,401);assert.equal(starts,2);
  assert.equal((await serve(new Request('https://fictional/account-api',{method:'POST',headers:{origin:'https://untrusted.example'},body:'{}'}))).status,403);
 } finally {await f.db.close();}
});
test('Vault reader migration creates a stable secret and excludes public/learner execution',async()=>{
 const f=await createFixture();
 try {
  // SQL-only fixture for grants/idempotence. It does NOT emulate managed Vault encryption.
  await f.db.exec(`create schema vault;create schema extensions;
   create table vault.secrets(name text primary key,decrypted_secret text);
   create view vault.decrypted_secrets as select name,decrypted_secret from vault.secrets;
   create function extensions.gen_random_bytes(n integer) returns bytea language sql as $$select decode(repeat('ab',n),'hex')$$;
   create function vault.create_secret(value text,secret_name text,description text) returns uuid language plpgsql as $$begin insert into vault.secrets values(secret_name,value);return gen_random_uuid();end;$$;`);
  const migration=await readFile(new URL('../supabase/migrations/20261030100708_hosted_runtime_bootstrap.sql',import.meta.url),'utf8');
  await f.db.exec(migration);
  assert.equal((await f.db.query<{n:number}>('select count(*)::int as n from vault.secrets')).rows[0].n,1);
  for(const role of ['anon','authenticated']) {await f.db.exec('set role '+role);await assert.rejects(()=>f.db.exec('select public.lw_runtime_roster_secret()'));await f.db.exec('reset role');}
  await f.db.exec('set role service_role');
  assert.equal((await f.db.query<{n:number}>('select length(public.lw_runtime_roster_secret())::int as n')).rows[0].n,64);
  await f.db.exec('reset role');
 } finally {await f.db.close();}
});
