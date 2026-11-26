import { hostedHandler } from '../_shared/hosted-runtime.ts';
Deno.serve(hostedHandler('account-api',name=>Deno.env.get(name)));
