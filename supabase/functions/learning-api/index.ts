import { hostedHandler } from '../_shared/hosted-runtime.ts';
Deno.serve(hostedHandler('learning-api',name=>Deno.env.get(name)));
