// Local rendered acceptance only. Never loads hosted credentials or operation ledgers.
import { spawn, type ChildProcess } from 'node:child_process';
import { createConnection } from 'node:net';
import { mkdir, readFile, writeFile, copyFile } from 'node:fs/promises';
import { resolve, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const output = resolve(root, 'output/native-acceptance', new Date().toISOString().replace(/[:.]/g, '-'));
const godot = resolve(root, '.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe');
const allSuites = [
  { name: 'ui-audio', script: 'ui_audio', fixture: false },
  { name: 'tab-navigation', script: 'tab_navigation', fixture: false },
  { name: 'student-remake', script: 'student_remake', fixture: false },
  { name: 'teacher-workspace', script: 'teacher_workspace', fixture: false },
  { name: 'teacher-performance', script: 'teacher_performance', fixture: false },
  { name: 'typography', script: 'typography', fixture: false },
  { name: 'keyboard-layout', script: 'keyboard_layout', fixture: false },
  { name: 'notifications', script: 'notifications', fixture: false },
  { name: 'accounts', script: 'account_flow', fixture: true },
  { name: 'learning', script: 'learning_flow', fixture: true },
  { name: 'eight-games', script: 'eight_games', fixture: true },
  { name: 'native-completion', script: 'native_completion', fixture: true },
  { name: 'offline-learning', script: 'offline_learning', fixture: true },
  { name: 'lesson-revisions', script: 'lesson_revisions', fixture: true },
  { name: 'sessions', script: 'session_flow', fixture: false },
  { name: 'session-http', script: 'session_http', fixture: true },
  { name: 'state-cleanup', script: 'grade6_state', fixture: false },
  { name: 'motion', script: 'motion_flow', fixture: false },
];
const requestedSuites = process.env.LW_NATIVE_SUITES?.split(',').map(name => name.trim());
if (requestedSuites?.some(name => !allSuites.some(suite => suite.name === name))) throw new Error('Unknown LW_NATIVE_SUITES entry.');
const suites = requestedSuites ? allSuites.filter(suite => requestedSuites.includes(suite.name)) : allSuites;
const fixturePort = Number(process.env.LW_FIXTURE_PORT ?? 4181);
if (!Number.isInteger(fixturePort) || fixturePort < 1024 || fixturePort > 65535) throw new Error('Invalid LW_FIXTURE_PORT.');
const results: Array<{ name: string; passed: boolean; checks: number; error?: string }> = [];
let fixture: ChildProcess | undefined;
let active: ChildProcess | undefined;
let failure: string | undefined;

function portOccupied(): Promise<boolean> {
  return new Promise(resolvePort => {
    const socket = createConnection({ host: '127.0.0.1', port: fixturePort });
    const finish = (occupied: boolean) => { socket.destroy(); resolvePort(occupied); };
    socket.once('connect', () => finish(true));
    socket.once('error', error => finish((error as NodeJS.ErrnoException).code !== 'ECONNREFUSED'));
    socket.setTimeout(1000, () => finish(true)); // Unknown state must not be treated as free.
  });
}

async function stop(child?: ChildProcess) {
  if (!child || child.exitCode !== null || child.signalCode !== null) return;
  await new Promise<void>(done => { child.once('exit', () => done()); child.kill(); });
}

async function startFixture(directory: string) {
  if (await portOccupied()) throw new Error(`Port ${fixturePort} is occupied. Stop your fixture first; this runner never terminates unrelated processes.`);
  let log = '';
  fixture = spawn(process.execPath, ['--import', 'tsx', 'tools/fixture-server.ts'], { cwd: root, windowsHide: true });
  const child = fixture;
  await new Promise<void>((ready, reject) => {
    const timer = setTimeout(() => reject(new Error('Fixture startup timed out')), 30_000);
    const receive = (data: Buffer) => {
      log += data.toString();
      if (log.includes(`Fictional account fixture listening on http://127.0.0.1:${fixturePort}.`)) {
        clearTimeout(timer);
        ready();
      }
    };
    child.stdout!.on('data', receive);
    child.stderr!.on('data', receive);
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('exit', () => { clearTimeout(timer); reject(new Error('Fixture exited before acceptance completed')); });
  }).finally(async () => { await writeFile(join(directory, 'fixture.log'), log); });
}

async function run(executable: string, args: string[], directory: string, timeout = 300_000) {
  let log = '';
  const child = spawn(executable, args, {
    cwd: root, windowsHide: true,
    env: { ...process.env, LW_QA_OUTPUT: directory },
  });
  active = child;
  const exitCode = await new Promise<number | null>((done, reject) => {
    const timer = setTimeout(() => { child.kill(); reject(new Error('Acceptance command timed out')); }, timeout);
    child.stdout!.on('data', data => { log += data.toString(); });
    child.stderr!.on('data', data => { log += data.toString(); });
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('exit', code => { clearTimeout(timer); done(code); });
  }).finally(async () => { await writeFile(join(directory, 'console.log'), log); });
  active = undefined;
  if (exitCode !== 0) throw new Error(`Acceptance command exited with ${exitCode}; inspect ${relative(root, directory)}/console.log`);
  return log;
}

async function checksIn(directory: string, log: string): Promise<number> {
  try {
    const report = JSON.parse(await readFile(join(directory, 'report.json'), 'utf8'));
    if (!Array.isArray(report.failures) || report.failures.length) throw new Error('Native report contains failures');
    if (!(report.checks > 0)) throw new Error('Native report contains no checks');
    return report.checks;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
  }
  const session = log.match(/(?:SESSION(?:_HTTP)?|OFFLINE)_CHECKS=(\d+) FAILURES=0/);
  if (session) return Number(session[1]);
  const state = log.split(/\r?\n/).find(line => line.startsWith('{"checks":'));
  if (state) {
    const report = JSON.parse(state);
    if (report.checks > 0 && Array.isArray(report.failures) && !report.failures.length) return report.checks;
  }
  throw new Error('No successful native assertion report found');
}

process.once('SIGINT', () => { void stop(active).then(() => stop(fixture)).then(() => process.exit(130)); });
process.once('SIGTERM', () => { void stop(active).then(() => stop(fixture)).then(() => process.exit(143)); });

await mkdir(output, { recursive: true });
try {
  if (await portOccupied()) throw new Error(`Port ${fixturePort} is occupied. Stop the existing fixture before running acceptance.`);
  await run(process.execPath, ['--import', 'tsx', 'tools/grade6-review.ts'], output);
  for (const suite of suites) {
    const directory = join(output, suite.name);
    await mkdir(directory, { recursive: true });
    console.log(`Native desktop acceptance: ${suite.name}`);
    try {
      if (suite.fixture) await startFixture(directory);
      let entry = `res://tests/${suite.script}.gd`;
      if (suite.fixture && fixturePort !== 4181) {
        // Test-only wrapper selects an isolated loopback fixture. Production clients stay unchanged.
        entry = join(directory, 'fixture-entry.gd');
        const method = suite.script === 'account_flow' ? '_run' : 'run';
        await writeFile(entry, `extends "res://tests/${suite.script}.gd"
func ${method}() -> void:
\troot.get_node("Backend").base_url = "http://127.0.0.1:${fixturePort}"
\tawait super.${method}()
`);
      }
      const args = ['--path', 'apps/student-godot', '--log-file', join(directory, 'engine.log'), '--script', entry];
      if (['typography', 'sessions', 'session-http', 'state-cleanup', 'offline-learning', 'lesson-revisions'].includes(suite.name)) args.unshift('--headless');
      if (suite.fixture) args.push('--', '--fixture');
      const log = await run(godot, args, directory);
      results.push({ name: suite.name, passed: true, checks: await checksIn(directory, log) });
    } catch (error) {
      results.push({ name: suite.name, passed: false, checks: 0, error: String(error) });
      throw error;
    } finally {
      await stop(fixture);
      fixture = undefined;
    }
  }
  // A compact gallery alongside complete, separate suite captures.
  const gallery = join(output, 'representative');
  await mkdir(gallery, { recursive: true });
  for (const [suite, filename] of [
    ['keyboard-layout', 'student-sign-in-320-keyboard.png'],
    ['accounts', 'entry-student-login-320-500.png'],
    ['accounts', 'entry-teacher-verify-390-844.png'],
    ['accounts', 'entry-student-login-720-1280.png'],
    ['learning', 'student-home-390x844.png'],
    ['learning', 'reader-large-480.png'],
    ['learning', 'pending-save-480.png'],
    ['learning', 'teacher-report-480.png'],
    ['learning', 'teacher-tab-0-1200x800.png'],
    ['eight-games', 'teacher-report-detail.png'],
    ['eight-games', 'teacher-report-detail-scrolled.png'],
    ['eight-games', 'result-multiple_choice-320x500.png'],
  ]) {
    if (suites.some(selected => selected.name === suite)) await copyFile(join(output, suite, filename), join(gallery, filename));
  }
} catch (error) {
  failure = String(error);
  console.error(failure);
  process.exitCode = 1;
} finally {
  await stop(active);
  await stop(fixture);
  const report = {
    completed_at: new Date().toISOString(),
    requested_suites: suites.map(suite => suite.name),
    full_suite: suites.length === allSuites.length,
    automated_passed: results.length === suites.length && results.every(result => result.passed) && !process.exitCode,
    checks: results.reduce((total, result) => total + result.checks, 0), suites: results,
    evidence: relative(root, output).replaceAll('\\', '/'),
    error: failure,
    manual_interaction: 'not_verified_by_this_runner',
    hosted_auth: false, physical_android: false, classroom_ready: false,
  };
  await writeFile(join(output, 'acceptance.json'), JSON.stringify(report, null, 2) + '\n');
  console.log(JSON.stringify(report, null, 2));
}
