// Presence checks only: never prints values, token fragments or provider errors.
try { process.loadEnvFile('.local/deployment.env'); } catch { console.error('Create the private .local/deployment.env file first.'); process.exit(1); }
const groups={
 optional_auth_management:['SUPABASE_ACCESS_TOKEN'],
 optional_smtp_override:['SMTP_HOST','SMTP_PORT','SMTP_USER','SMTP_PASSWORD','SMTP_SENDER_EMAIL'],
 hosting:['HOSTING_FTP_HOST','HOSTING_FTP_USER','HOSTING_FTP_PASSWORD','HOSTING_DOCUMENT_ROOT'],
};
if(process.env.SUPABASE_PROJECT_REF!=='wsyzvaukhyclkjtyjezr') {console.error('The private file must target the designated development project.');process.exit(1);}
for(const [group,fields] of Object.entries(groups)) {
 const missing=fields.filter(x=>!process.env[x]?.trim()||/^(YOUR_|REPLACE_)/.test(process.env[x]!));
 console.log(group+': '+(missing.length?'missing '+missing.join(', '):'fields present; live verification still required'));
}
