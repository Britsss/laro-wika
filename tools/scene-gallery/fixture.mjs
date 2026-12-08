import { createServer } from 'node:http';
import { setTimeout } from 'node:timers/promises';

const classroom = { id: 'gallery-class', name: 'Baitang 6 – Sampaguita', code: 'BUKAS6' };
const messages = {
  network: 'Hindi makakonekta. Suriin ang internet bago subukan muli.',
  invalid_credentials: 'Hindi tugma ang username at password.',
  rate_limited: 'Maghintay bago subukan muli.',
  class_code: 'Hindi makita ang klase. Suriin ang code o lumapit sa guro.',
  weak_password: 'Pumili ng ibang password.',
  current_password: 'Hindi tama ang kasalukuyang password.',
  not_allowed: 'Hindi na maaaring salihan ang klase. Suriin ang code o lumapit sa guro.',
};

export function createFixture(scenes) {
  const cases = new Map(scenes.map(scene => [scene.id, scene.fixture]));
  let settings = {};
  let role;
  let enrollment;
  let failure;
  const unexpected = [];
  function session() {
    return {
      access_token: 'gallery-access', refresh_token: 'gallery-refresh', expires_in: 3600,
      user: { id: 'gallery-user', user_metadata: { display_name: 'Ana Demo' } },
    };
  }
  function error(response, code) {
    const status = code.includes('rate_limit') ? 429 : code === 'network' ? 503 : 400;
    response.writeHead(status).end(JSON.stringify({ error: { code, message: messages[code] } }));
  }
  const server = createServer(async (request, response) => {
    try {
      const buffers = [];
      for await (const chunk of request) buffers.push(chunk);
      const input = JSON.parse(Buffer.concat(buffers).toString() || '{}');
      const path = request.url;
      const send = result => response.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(result));
      if (path === '/gallery-scenario' && cases.has(input.id)) {
        settings = cases.get(input.id);
        role = 'student';
        enrollment = settings.enrollment || 'first';
        failure = settings.code;
        send({});
        return;
      }
      const action = path === '/auth/v1/token?grant_type=refresh_token' ? 'refresh'
        : path === '/auth/v1/token?grant_type=password' ? 'teacher-login'
        : path === '/auth/v1/user' ? 'reset'
        : path === '/functions/v1/student-session' && input.action === 'login' ? 'student-login'
        : path.startsWith('/auth/v1/') ? path.split('/').at(-1).split('?')[0]
        : input.action;
      if (action === settings.request) {
        if (settings.delay) await setTimeout(1300);
        if (failure) {
          const code = failure;
          failure = undefined;
          if (code === 'committed') {
            enrollment = 'ready';
            request.socket.destroy();
          } else if (code === 'duplicate') {
            send({ identities: [] });
          } else if (code === 'network' && action === 'join_class') {
            request.socket.destroy();
          } else {
            error(response, code);
          }
          return;
        }
      }
      switch (action) {
        case 'teacher-login':
          role = 'teacher';
          send(session());
          break;
        case 'verify':
          if (input.type !== 'recovery') role = 'teacher';
          send(session());
          break;
        case 'refresh':
          send(session());
          break;
        case 'student-login':
          send({ session: session() });
          break;
        case 'change_password':
          enrollment = 'pending';
          send({ session: session() });
          break;
        case 'me':
          send(role === 'teacher' ? { role, profile: { id: 'gallery-teacher', display_name: 'Ana Demo' } } : {
            role,
            profile: { id: 'gallery-student', username: 'sample.learner', first_name: 'Maya', last_name: 'Santos', status: 'active', must_change_password: enrollment === 'first', enrollment_confirmed: enrollment === 'ready' },
            class: enrollment === 'ready' ? classroom : null,
          });
          break;
        case 'lookup_class':
          send({ class: classroom });
          break;
        case 'join_class':
          enrollment = 'ready';
          send({ class: classroom });
          break;
        case 'classes':
          send({ classes: [] });
          break;
        case 'workspace':
          send({ class: classroom, lessons: [], progress: [], achievements: [] });
          break;
        case 'signup':
        case 'recover':
        case 'resend':
        case 'reset':
        case 'logout':
        case 'onboard_teacher':
          send({});
          break;
        default:
          unexpected.push(`${path} ${action}`);
          response.writeHead(404).end('{}');
      }
    } catch (err) {
      unexpected.push(String(err));
      response.writeHead(500).end('{}');
    }
  });
  return { server, unexpected };
}
