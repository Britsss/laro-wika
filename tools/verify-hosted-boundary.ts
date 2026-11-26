// Public-key-only hosted probe. No teacher provisioning, passwords or tokens logged.
import assert from 'node:assert/strict';
import { mkdir,readFile,writeFile } from 'node:fs/promises';
const url='https://wsyzvaukhyclkjtyjezr.supabase.co';
const config=await readFile('apps/student-godot/config/public.cfg','utf8');
const key=config.match(/^publishable_key="([^"]+)"/m)?.[1];
if(!key?.startsWith('sb_publishable_'))throw new Error('Configure the verified public key first.');
const checks:Array<{name:string;status:number}>=[];
async function request(path:string,body?:unknown,origin?:string,method='POST'){
 return fetch(url+path,{method,headers:{apikey:key!,'Content-Type':'application/json',...(origin?{Origin:origin}:{})},...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(30000)});
}
async function expect(name:string,response:Response,status:number|number[]){
 assert.ok((Array.isArray(status)?status:[status]).includes(response.status),name+' returned '+response.status);
 checks.push({name,status:response.status});
}
await expect('account rejects missing session',await request('/functions/v1/account-api',{action:'me'}),401);
await expect('learning rejects missing session',await request('/functions/v1/learning-api',{action:'workspace'}),401);
await expect('offline manifest rejects missing session',await request('/functions/v1/learning-api',{action:'content_manifest'}),401);
await expect('offline download rejects missing session',await request('/functions/v1/learning-api',{action:'download_content',lesson_id:'00000000-0000-4000-8000-000000000000'}),401);
await expect('fictional nonexistent student login fails generically',await request('/functions/v1/student-session',{action:'login',username:'qa.boundary.absent',password:'FictionalBoundary!2026'}),401);
const allowed=await request('/functions/v1/account-api',{action:'me'},'https://larotwika.freedev.app');
await expect('portal origin reaches authenticated handler',allowed,401);
assert.equal(allowed.headers.get('access-control-allow-origin'),'https://larotwika.freedev.app');
await expect('untrusted origin rejected',await request('/functions/v1/account-api',{action:'me'},'https://untrusted.example'),403);
const options=await request('/functions/v1/account-api',undefined,'https://larotwika.freedev.app','OPTIONS');
await expect('portal preflight accepted',options,204);assert.equal(options.headers.get('access-control-allow-origin'),'https://larotwika.freedev.app');
await expect('public cannot call Vault reader',await request('/rest/v1/rpc/lw_runtime_roster_secret',{}),[401,403,404]);
await expect('public cannot read private drafts',await request('/rest/v1/lw_lesson_drafts?select=id&limit=1',undefined,undefined,'GET'),[401,403]);
await expect('public cannot read students',await request('/rest/v1/lw_students?select=id&limit=1',undefined,undefined,'GET'),[401,403]);
await expect('public cannot read answer keys',await request('/rest/v1/lw_activity_keys?select=activity_id&limit=1',undefined,undefined,'GET'),[401,403]);
await mkdir('output/grade6',{recursive:true});
await writeFile('output/grade6/hosted-boundary.json',JSON.stringify({project:'wsyzvaukhyclkjtyjezr',checks,scope:'Public HTTP boundary only; teacher/student/email/browser/device acceptance remains pending.'},null,2));
console.log(JSON.stringify({passed:checks.length,report:'output/grade6/hosted-boundary.json'}));
