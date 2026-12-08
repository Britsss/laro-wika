import { createClient } from '@supabase/supabase-js';
import { jsonHeaders } from './response-headers.ts';
import { handler, supabaseServices } from './http.ts';
import type { Services } from './service.ts';
export type EnvironmentReader = (name: string) => string | undefined;
function namedKey(read:EnvironmentReader, name:string):string|undefined {
 const raw=read(name);if(!raw)return undefined;
 try {const keys=JSON.parse(raw);return typeof keys?.default==='string'?keys.default:undefined;} catch {throw new Error('Hosted API key configuration is invalid.');}
}
export async function createHostedServices(read:EnvironmentReader, readVault?: (url:string,key:string)=>Promise<unknown>):Promise<Services> {
 const url=read('SUPABASE_URL')??'';
 const publishable=read('LW_PUBLISHABLE_KEY')||namedKey(read,'SUPABASE_PUBLISHABLE_KEYS')||read('SUPABASE_ANON_KEY')||'';
 const server=read('LW_SECRET_KEY')||namedKey(read,'SUPABASE_SECRET_KEYS')||read('SUPABASE_SERVICE_ROLE_KEY')||'';
 if(!url||!publishable||!server)throw new Error('Hosted API configuration is incomplete.');
 let secret=read('ROSTER_PASSWORD_SECRET');
 if(!secret) {
  const load=readVault??(async (url:string,key:string)=>{
   const admin=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false},global:{fetch:(input,init)=>fetch(input,{...init,signal:AbortSignal.timeout(10000)})}});
   const result=await admin.rpc('lw_runtime_roster_secret');
   if(result.error)throw new Error('Hosted roster configuration is unavailable.');
   return result.data;
  });
  const stored=await load(url,server);
  if(typeof stored!=='string'||stored.length<32)throw new Error('Hosted roster configuration is unavailable.');
  secret=stored;
 }
 return supabaseServices(url,publishable,server,secret);
}
export function hostedHandler(endpoint:'account-api'|'student-session'|'learning-api',read:EnvironmentReader,load:()=>Promise<Services>=()=>createHostedServices(read)) {
 let services:Promise<Services>|undefined;
 return async(request:Request)=>{
  const origins=(read('ALLOWED_ORIGINS')??'https://larotwika.freedev.app').split(',').map(x=>x.trim());
  try {services??=load();return await handler(await services,endpoint,origins,read('LW_TRUST_CLOUDFLARE_CLIENT_IP') === 'true')(request);}
  catch {
   services=undefined; // Configuration can recover without caching a failed init.
   const origin=request.headers.get('origin');
   return new Response(JSON.stringify({error:{code:'service_unavailable',message:'Hindi pa available ang serbisyo. Subukan muli mamaya.'}}),{status:503,headers:{...jsonHeaders,Vary:'Origin',...(origin&&origins.includes(origin)?{'Access-Control-Allow-Origin':origin}:{})}});
  }
 };
}
