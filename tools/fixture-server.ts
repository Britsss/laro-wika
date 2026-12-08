// Loopback test adapter. Not a replacement for Supabase Auth or a deployable backend.
import { createServer } from 'node:http';
import { createFixture, classId } from '../tests/support.ts';
import { accountAction } from '../supabase/functions/_shared/service.ts';
import { studentEmail } from '../supabase/functions/_shared/contracts.ts';
import { AppError } from '../supabase/functions/_shared/contracts.ts';
import { handler } from '../supabase/functions/_shared/http.ts';
import { learningAction } from '../supabase/functions/_shared/learning.ts';
const fixturePort = Number(process.env.LW_FIXTURE_PORT ?? 4181);
if (!Number.isInteger(fixturePort) || fixturePort < 1024 || fixturePort > 65535) throw new Error('LW_FIXTURE_PORT must be an unprivileged TCP port.');
const fixtureOrigin = 'http://127.0.0.1:' + fixturePort;
const fixture = await createFixture();
const id = crypto.randomUUID();
await accountAction(fixture.services, fixture.teacherToken, { action: 'prepare_roster', operation_id: id, class_id: classId, rows: [{ username: 'sample.learner', first_name: 'Maya', last_name: 'Santos' }] });
await accountAction(fixture.services, fixture.teacherToken, { action: 'process_roster', operation_id: id });
await accountAction(fixture.services, fixture.teacherToken, { action: 'take_credentials', operation_id: id });
const learner = await fixture.services.store.one('lw_students', { username_key: 'sample.learner' });
await fixture.services.store.update('lw_classes', { id: classId }, { code: 'BUKAS6' });
await fixture.services.auth.setPassword(learner!.auth_user_id, 'FictionalStudent!2026', { lw_password_version: 1, lw_role: 'student' });
// Source-only fictional lessons exercise the real learning service.
for (const [lessonId, title, questions] of [
  ['55555555-5555-4555-8555-555555555555', 'Bayanihan sa hardin', [{ prompt: 'Ano ang bayanihan?', choices: ['Pagtutulungan', 'Pag-iisa', 'Pagtulog'], correct: 0, explanation: 'Ang bayanihan ay pagtutulungan para sa kabutihan ng lahat.' }, { prompt: 'Ano ang inalagaan ng mga bata?', choices: ['Daan', 'Hardin', 'Bahay'], correct: 1, explanation: 'Ang hardin ang inalagaan sa ating kuwento.' }]],
  ['66666666-6666-4666-8666-666666666666', 'Ang liham ni Lolo', []],
] as const) {
  const content = { title, description: 'Kathang-isip na aralin para sa lokal na pagsubok.', pages: [{ text: 'Nagtulungan sina Maya at Luis sa hardin ng paaralan. Tinulungan nila ang kanilang mga kaibigan.' }, { text: 'Diniligan nila ang mga halaman. Lumago ang hardin dahil sa kanilang bayanihan.' }], glossary: [{word:'bayanihan',meaning:'Pagtutulungan para sa kabutihan ng lahat.'}], questions };
  await learningAction(fixture.services, fixture.teacherToken, {action:'save_draft',class_id:classId,lesson_id:lessonId,version:0,operation_id:crypto.randomUUID(),content});
  await learningAction(fixture.services, fixture.teacherToken, {action:'publish',class_id:classId,lesson_id:lessonId,version:1,operation_id:crypto.randomUUID()});
}
const routes = {
  'learning-api': handler(fixture.services, 'learning-api', ['http://127.0.0.1:4180', 'http://localhost:4180']),
  'account-api': handler(fixture.services, 'account-api', ['http://127.0.0.1:4180', 'http://localhost:4180']),
  'student-session': handler(fixture.services, 'student-session', ['http://127.0.0.1:4180', 'http://localhost:4180']),
};
const server = createServer(async (request, response) => {
  const origin = request.headers.origin;
  const authRoute = request.url?.startsWith('/auth/v1/');
  if (authRoute && origin && ['http://127.0.0.1:4180', 'http://localhost:4180'].includes(origin)) {
    response.setHeader('Access-Control-Allow-Origin', origin);
  }
  try {
    const buffers: Buffer[] = []; let size = 0;
    for await (const chunk of request) { size += chunk.length; if (size > 65536) { response.writeHead(413).end(); return; } buffers.push(chunk); }
    const body = Buffer.concat(buffers);
    if (request.method === 'OPTIONS' && authRoute) {
      response.writeHead(204, { 'Access-Control-Allow-Headers': 'content-type, apikey, authorization, x-client-info, x-supabase-api-version', 'Access-Control-Allow-Methods': 'POST,OPTIONS' }).end(); return;
    }
    if (request.url?.startsWith('/auth/v1/token')) {
      const input = JSON.parse(body.toString());
      const session = request.url.includes('grant_type=refresh_token')
        ? await fixture.authRequest('token?grant_type=refresh_token', input)
        : await fixture.services.auth.signIn(input.email, input.password);
      response.writeHead(session ? 200 : 400, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      response.end(JSON.stringify(session ?? { error: 'invalid_credentials' })); return;
    }
    if (request.url?.startsWith('/auth/v1/')) {
      const result = await fixture.authRequest(request.url.slice('/auth/v1/'.length), JSON.parse(body.toString() || '{}'), request.headers.authorization?.replace(/^Bearer\s+/i, '') ?? '');
      response.writeHead(200, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      response.end(JSON.stringify(result)); return;
    }
    const endpoint = request.url?.split('/').at(-1) as keyof typeof routes;
    if (!routes[endpoint]) { response.writeHead(404).end(); return; }
    const input = new Request(fixtureOrigin + request.url, { method: request.method, headers: request.headers as Record<string,string>, body: request.method === 'POST' ? body : undefined });
    const result = await routes[endpoint](input);
    response.writeHead(result.status, Object.fromEntries(result.headers)); response.end(Buffer.from(await result.arrayBuffer()));
  } catch (error) { response.writeHead(error instanceof AppError ? error.status : 500, { 'Content-Type': 'application/json' }).end(JSON.stringify({ error: { code: error instanceof AppError ? error.code : 'fixture_error', message: error instanceof AppError ? error.message : 'Local fixture request failed.' } })); }
});
server.listen(fixturePort, '127.0.0.1', () => console.log('Fictional account fixture listening on ' + fixtureOrigin + '. Memory only; never deploy this adapter.'));
for (const signal of ['SIGINT','SIGTERM'] as const) process.on(signal, () => server.close(() => { void fixture.db.close().then(() => process.exit()); }));
