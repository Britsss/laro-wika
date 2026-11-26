import { closeSync, existsSync, fsyncSync, mkdirSync, openSync, readFileSync, unlinkSync, writeSync } from 'node:fs';
import { join } from 'node:path';

type Entry = Record<string, string | number | boolean | undefined>;
const target = 'wsyzvaukhyclkjtyjezr';

// Append-only, flushed before network I/O. Never accept request/response bodies,
// tokens, credentials or exception messages into the journal.
export class HostedRunLedger {
  readonly run: string;
  readonly directory: string;
  private active: string;
  private journal: string;
  private finished = false;

  constructor(root = '.local/hosted-acceptance') {
    mkdirSync(root, { recursive: true });
    this.active = join(root, 'active.json');
    this.run = 'pilot-' + crypto.randomUUID();
    this.directory = join(root, this.run);
    // Exclusive creation also prevents concurrent acceptance processes.
    let fd: number;
    try { fd = openSync(this.active, 'wx', 0o600); }
    catch { throw new Error('Hosted run blocked: inspect the existing private active ledger before another run.'); }
    try {
      writeSync(fd, JSON.stringify({ project: target, run: this.run }));
      fsyncSync(fd);
    } finally { closeSync(fd); }
    mkdirSync(this.directory);
    this.journal = join(this.directory, 'requests.jsonl');
    this.append({ event: 'started', project: target, run: this.run });
  }

  private append(entry: Entry) {
    const fd = openSync(this.journal, 'a', 0o600);
    try { writeSync(fd, JSON.stringify({ at: new Date().toISOString(), ...entry }) + '\n'); fsyncSync(fd); }
    finally { closeSync(fd); }
  }

  async request<T extends { status: number }>(path: string, body: object, send: () => Promise<T>): Promise<T> {
    if (this.finished) throw new Error('Hosted ledger is already complete.');
    const request_id = crypto.randomUUID();
    const data = body as Record<string, unknown>;
    const ids: Entry = {};
    for (const key of ['operation_id', 'class_id', 'lesson_id', 'student_id', 'attempt_id']) {
      if (typeof data[key] === 'string' && /^[0-9a-f-]{36}$/i.test(data[key])) ids[key] = data[key];
    }
    const action = typeof data.action === 'string' && /^[a-z_]+$/.test(data.action) ? data.action : 'auth_or_transport';
    this.append({ event: 'pending', request_id, path, action, ...ids });
    let result: T;
    try { result = await send(); }
    catch {
      this.append({ event: 'uncertain', request_id });
      throw new Error('Hosted response unavailable; inspect the private run ledger before retrying.');
    }
    this.append({ event: result.status >= 500 ? 'uncertain' : result.status >= 400 ? 'rejected' : 'confirmed', request_id, status: result.status });
    return result;
  }

  complete() {
    if (this.finished) throw new Error('Hosted ledger is already complete.');
    const entries = readFileSync(this.journal, 'utf8').trim().split('\n').map(line => JSON.parse(line));
    const pending = new Set<string>();
    for (const entry of entries) {
      if (entry.event === 'pending') pending.add(entry.request_id);
      if (entry.event === 'confirmed' || entry.event === 'rejected') pending.delete(entry.request_id);
    }
    if (pending.size) throw new Error('Hosted run has uncertain requests; reconcile privately before completing.');
    this.append({ event: 'completed' });
    unlinkSync(this.active);
    this.finished = true;
  }
}

export function inspectHostedRun(root = '.local/hosted-acceptance') {
  const active = join(root, 'active.json');
  if (!existsSync(active)) return { active: false };
  const state = JSON.parse(readFileSync(active, 'utf8'));
  if (state.project !== target || !/^pilot-[0-9a-f-]{36}$/i.test(state.run)) throw new Error('Invalid private ledger; inspect locally.');
  const file = join(root, state.run, 'requests.jsonl');
  const entries = existsSync(file) ? readFileSync(file, 'utf8').trim().split('\n').map(line => JSON.parse(line)) : [];
  return { active: true, run: state.run, entries };
}
