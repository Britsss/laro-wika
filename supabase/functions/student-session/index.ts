import { hostedHandler } from '../_shared/hosted-runtime.ts';
Deno.serve(hostedHandler('student-session',name=>Deno.env.get(name)));
