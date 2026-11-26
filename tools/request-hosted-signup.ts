import { randomBytes } from 'node:crypto';
import { mkdir,readFile,writeFile } from 'node:fs/promises';
const url='https://wsyzvaukhyclkjtyjezr.supabase.co';
process.loadEnvFile('.local/teacher-verification.env');
const email=process.env.TEACHER_EMAIL?.trim();
if(!email||!email.endsWith('@gmail.com'))throw new Error('Set the controlled Gmail inbox privately first.');
const config=await readFile('apps/student-godot/config/public.cfg','utf8');
const key=config.match(/^publishable_key="([^"]+)"/m)?.[1];
if(!key?.startsWith('sb_publishable_'))throw new Error('Verified public connection required.');
await mkdir('.local',{recursive:true});
let privateState:any;
try{privateState=JSON.parse(await readFile('.local/teacher-verification.json','utf8'));}catch{privateState={email,password:'Lw!'+randomBytes(24).toString('base64url')};}
if(privateState.email!==email)throw new Error('A different private verification run exists; review it before requesting another signup.');
if(privateState.requested_at)throw new Error('Signup was already requested. Inspect the inbox before resending.');
await writeFile('.local/teacher-verification.json',JSON.stringify(privateState,null,2));
const headers={apikey:key,'Content-Type':'application/json'};
const settingsResponse=await fetch(url+'/auth/v1/settings',{headers,signal:AbortSignal.timeout(20000)});
const settings=await settingsResponse.json();
if(!settingsResponse.ok||settings.mailer_autoconfirm!==false)throw new Error('Email-confirmation configuration must be reviewed before signup.');
const response=await fetch(url+'/auth/v1/signup',{method:'POST',headers,body:JSON.stringify({email,password:privateState.password,data:{display_name:'Gurong Pagsubok'}}),signal:AbortSignal.timeout(30000)});
const data=await response.json();
const report={project:'wsyzvaukhyclkjtyjezr',http_status:response.status,error_code:response.ok?null:(data.error_code??data.code??'signup_failed'),confirmation_required:settings.mailer_autoconfirm===false,signup_requested:response.ok,inbox_delivery_verified:false};
if(response.ok){privateState.requested_at=new Date().toISOString();privateState.user_id=data.user?.id??data.id;await writeFile('.local/teacher-verification.json',JSON.stringify(privateState,null,2));}
await mkdir('output/grade6',{recursive:true});await writeFile('output/grade6/hosted-signup-request.json',JSON.stringify(report,null,2));
console.log(JSON.stringify(report));if(!response.ok)process.exitCode=1;
