// Controlled inbox only. Passwords, OTPs and sessions stay out of tool output.
import { readFile,writeFile,mkdir } from 'node:fs/promises';
const url='https://wsyzvaukhyclkjtyjezr.supabase.co';
const config=await readFile('apps/student-godot/config/public.cfg','utf8');
const key=config.match(/^publishable_key="([^"]+)"/m)?.[1];
if(!key?.startsWith('sb_publishable_'))throw new Error('Verified public connection required.');
const state=JSON.parse(await readFile('.local/teacher-verification.json','utf8'));
const headers={apikey:key,'Content-Type':'application/json'};
async function call(path:string,body:unknown,token?:string){
 const response=await fetch(url+path,{method:'POST',headers:{...headers,...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify(body),signal:AbortSignal.timeout(30000)});
 const data=response.status===204?{}:await response.json();
 if(!response.ok)throw new Error('Verification step failed (HTTP '+response.status+', '+String(data.error_code??data.error?.code??'request_failed')+').');
 return data;
}
try{
 await mkdir('output/grade6',{recursive:true});
 if(process.argv.includes('--resend')){
  if(!process.argv.includes('--settings-reviewed'))throw new Error('Confirm that the eight-digit code settings were saved before resending.');
  if(state.code_resend_attempted_at)throw new Error('A code resend was already attempted. Inspect its outcome before sending another email.');
  state.code_resend_attempted_at=new Date().toISOString();
  await writeFile('.local/teacher-verification.json',JSON.stringify(state,null,2));
  await call('/auth/v1/resend',{type:'signup',email:state.email});
  console.log('Fresh verification email requested. Enter its code only in the private teacher-code.env file.');
 } else {
  process.loadEnvFile('.local/teacher-code.env');const code=process.env.TEACHER_OTP??'';
  if(!/^\d{8}$/.test(code))throw new Error('Enter the eight-digit code privately in .local/teacher-code.env first.');
  const password=process.env.LW_HOSTED_TEACHER_PASSWORD;
  if(!password)throw new Error('Supply LW_HOSTED_TEACHER_PASSWORD privately before verifying the signup code.');
  let verification:any;
  try{verification=await call('/auth/v1/verify',{email:state.email,token:code,type:'signup'});}
  finally{await writeFile('.local/teacher-code.env','TEACHER_OTP=\n');}
  if(!verification.access_token)throw new Error('Verification did not return an email-code session.');
  await call('/auth/v1/logout?scope=local',{},verification.access_token);
  const session=await call('/auth/v1/token?grant_type=password',{email:state.email,password});
  if(!session.access_token)throw new Error('Password sign-in did not return an authenticated session.');
  await call('/functions/v1/account-api',{action:'onboard_teacher',display_name:'Gurong Pagsubok'},session.access_token);
  const me=await call('/functions/v1/account-api',{action:'me'},session.access_token);
  if(me.role!=='teacher')throw new Error('Verified profile is not a teacher.');
  state.verified_at=new Date().toISOString();await writeFile('.local/teacher-verification.json',JSON.stringify(state,null,2));
  await writeFile('output/grade6/hosted-teacher-verification.json',JSON.stringify({project:'wsyzvaukhyclkjtyjezr',eight_digit_code_verified:true,teacher_profile_verified:true,full_learning_journey:false},null,2));
  console.log('Eight-digit verification and authenticated teacher profile passed. No credential or session was logged.');
 }
}catch(error){console.error(error instanceof Error?error.message:'Teacher verification could not be confirmed.');process.exitCode=1;}
