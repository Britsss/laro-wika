import { createHostedServices } from '../_shared/hosted-runtime.ts';
import { actor } from '../_shared/service.ts';
import { AppError, digest } from '../_shared/contracts.ts';
import { transcribeFilipino } from '../_shared/google-speech.ts';
import { jsonHeaders as headers } from '../_shared/response-headers.ts';

Deno.serve(async request => {
  try {
    if (request.method !== 'POST') throw new AppError(405,'method','Use POST.');
    const services = await createHostedServices(name=>Deno.env.get(name));
    const who = await actor(services, request.headers.get('authorization')?.replace(/^Bearer\s+/i,'') ?? '');
    if (who.role !== 'student' || who.profile.must_change_password || !who.profile.enrollment_confirmed) throw new AppError(403,'not_allowed','Hindi available ang pagkilala sa boses.');
    if (!await services.store.rpc('lw_rate_limit',{p_key:'speech:'+await digest(services.secret+who.profile.id),p_limit:30})) throw new AppError(429,'busy','Maghintay bago subukan muli.');
    const reader = request.body?.getReader();
    if (!reader) throw new AppError(400,'audio','Walang audio.');
    const chunks: Uint8Array[] = []; let size=0;
    while (true) {
      const chunk=await reader.read(); if(chunk.done) break;
      size+=chunk.value.length;
      if(size>1280100) {await reader.cancel();throw new AppError(413,'audio','Masyadong mahaba ang audio.');}
      chunks.push(chunk.value);
    }
    const bytes=new Uint8Array(size);let offset=0;
    for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}
    let body;
    try {body=JSON.parse(new TextDecoder().decode(bytes));} catch {throw new AppError(400,'audio','Hindi mabasa ang audio.');}
    if(typeof body?.audio !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(body.audio) || body.audio.length>1280000) throw new AppError(400,'audio','Hindi mabasa ang audio.');
    const pcm=atob(body.audio);
    if(pcm.length<3200 || pcm.length>960000 || pcm.length%2!==0) throw new AppError(400,'audio','Hindi wastong haba ng audio.');
    const transcript=await transcribeFilipino(body.audio,name=>Deno.env.get(name));
    if(!transcript) throw new AppError(422,'silence','Walang malinaw na salitang narinig.');
    return new Response(JSON.stringify({transcript}),{headers});
  } catch(error) {
    const safe=error instanceof AppError?error:new AppError(503,'network','Hindi makakonekta ang speech service. Subukan muli.');
    return new Response(JSON.stringify({error:{code:safe.code,message:safe.message}}),{status:safe.status,headers});
  }
});
