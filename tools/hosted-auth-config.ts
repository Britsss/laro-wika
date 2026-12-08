import { mkdir,readFile,writeFile } from 'node:fs/promises';
export function authPatch(confirmation:string,recovery:string,enableCompromisedPasswords=false) {
 if(!confirmation.includes('{{ .Token }}')||!recovery.includes('{{ .Token }}'))throw new Error('Both templates must show the code.');
 return {site_url:'https://larotwika.freedev.app/',disable_signup:false,mailer_autoconfirm:false,password_min_length:8,password_required_characters:"abcdefghijklmnopqrstuvwxyz:ABCDEFGHIJKLMNOPQRSTUVWXYZ:0123456789:!@#$%^&*()_+-=[]{};'\\\\:\"|<>?,./`~",
  ...(enableCompromisedPasswords?{password_hibp_enabled:true}:{}),mailer_otp_length:8,mailer_otp_exp:600,smtp_max_frequency:60,
  mailer_subjects_confirmation:'Patunayan ang iyong Laro’t Wika email',mailer_subjects_recovery:'Ibalik ang iyong Laro’t Wika access',
  mailer_templates_confirmation_content:confirmation,mailer_templates_recovery_content:recovery};
}
export async function configureHostedAuth(apply:boolean,enableCompromisedPasswords=false) {
 try {process.loadEnvFile('.local/deployment.env');} catch {throw new Error('Create the ignored private deployment file first.');}
 const token=process.env.SUPABASE_ACCESS_TOKEN;
 if(!token)throw new Error('Set SUPABASE_ACCESS_TOKEN privately in .local/deployment.env, or apply the prepared settings manually in the dashboard.');
 if(process.env.SUPABASE_PROJECT_REF!=='wsyzvaukhyclkjtyjezr')throw new Error('Only the designated development project is supported.');
 const endpoint='https://api.supabase.com/v1/projects/wsyzvaukhyclkjtyjezr/config/auth';
 const headers={Authorization:'Bearer '+token,'Content-Type':'application/json'};
 const get=async()=>{const r=await fetch(endpoint,{headers,signal:AbortSignal.timeout(30000)});if(!r.ok)throw new Error('Auth settings access failed (HTTP '+r.status+').');return r.json();};
 const before=await get();
 const patch=authPatch(await readFile('supabase/templates/confirmation.html','utf8'),await readFile('supabase/templates/recovery.html','utf8'),enableCompromisedPasswords);
 if(apply){
  await mkdir('.local',{recursive:true});
  const backup='.local/auth-settings-before-'+new Date().toISOString().replace(/[:.]/g,'-')+'.json';
  try{await writeFile(backup,JSON.stringify(before,null,2),{flag:'wx',mode:0o600,flush:true});}catch{throw new Error('Private auth-settings backup failed; no settings were changed.');}
  const response=await fetch(endpoint,{method:'PATCH',headers,body:JSON.stringify(patch),signal:AbortSignal.timeout(30000)});
  if(!response.ok)throw new Error('Auth settings update failed (HTTP '+response.status+').');
 }
 const current=apply?await get():before;
 const report={project:'wsyzvaukhyclkjtyjezr',applied:apply,confirmation_code_template:String(current.mailer_templates_confirmation_content??'').includes('{{ .Token }}'),recovery_code_template:String(current.mailer_templates_recovery_content??'').includes('{{ .Token }}'),otp_length:current.mailer_otp_length,expiry_seconds:current.mailer_otp_exp,resend_interval_seconds:current.smtp_max_frequency,min_password_length:current.password_min_length,email_confirmation_required:current.mailer_autoconfirm===false,compromised_password_screening:current.password_hibp_enabled===true,custom_smtp_host_configured:!!current.smtp_host,all_requested_fields_match:Object.entries(patch).every(([k,v])=>current[k]===v)};
 await mkdir('output/grade6',{recursive:true});await writeFile('output/grade6/hosted-auth-settings.json',JSON.stringify(report,null,2));
 console.log(JSON.stringify(report));
 if(apply&&!report.all_requested_fields_match)throw new Error('Auth settings did not match after saving.');
}
