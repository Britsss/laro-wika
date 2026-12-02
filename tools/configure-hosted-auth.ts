import { configureHostedAuth } from './hosted-auth-config.ts';
import { mkdir,writeFile } from 'node:fs/promises';
const output='output/connected-accounts/'+new Date().toISOString().replace(/[:.]/g,'-');
await mkdir(output,{recursive:true});
try {
 await configureHostedAuth(process.argv.includes('--apply'),process.argv.includes('--compromised-passwords'));
 // Keep each audit distinct from older successful reports.
 const { readFile } = await import('node:fs/promises');
 await writeFile(output+'/auth-settings.json',await readFile('output/grade6/hosted-auth-settings.json'));
} catch {
 console.error('Auth settings could not be confirmed. Check private Management API access and project configuration; no credentials were logged.');
 await writeFile(output+'/auth-settings.json',JSON.stringify({project:'wsyzvaukhyclkjtyjezr',status:'blocked',settings_verified:false,reason:'Auth settings access or verification unavailable; inspect privately before retrying an update'},null,2));
 process.exitCode=1;
}
