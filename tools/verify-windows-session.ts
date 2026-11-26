// Runs actual DPAPI checks in fresh Godot processes against fictional loopback Auth.
import { spawn, type ChildProcess } from 'node:child_process';
import { createConnection } from 'node:net';
import { mkdir, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const stamp = new Date().toISOString().replace(/[:.]/g, '-');
const output = resolve(root, 'output/windows-session', stamp);
const temporary = resolve(root, 'tmp/windows-session', stamp);
const godot = resolve(root, '.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe');
let fixture: ChildProcess | undefined;
let active: ChildProcess | undefined;
let total = 0;

async function occupied(): Promise<boolean> {
  return new Promise(done => {
    const socket = createConnection({host:'127.0.0.1', port:4181});
    const finish = (value: boolean) => { socket.destroy(); done(value); };
    socket.once('connect', () => finish(true));
    socket.once('error', error => finish((error as NodeJS.ErrnoException).code !== 'ECONNREFUSED'));
    socket.setTimeout(1000, () => finish(true));
  });
}

async function stop(child?: ChildProcess) {
  if (!child || child.exitCode !== null || child.signalCode !== null) return;
  await new Promise<void>(done => { child.once('exit', () => done()); child.kill(); });
}

async function run(phase: string, partition: string) {
  let log = '';
  active = spawn(godot, ['--headless', '--path', join(root, 'apps/student-godot'),
    '--log-file', join(output, `${partition}-${phase}.engine.log`),
    '--script', 'res://tests/windows_session.gd', '--', `--vault-phase=${phase}`,
    `--vault-directory=${join(temporary, partition)}`], {cwd:root, windowsHide:true});
  const child = active;
  await new Promise<void>((done, reject) => {
    const timer = setTimeout(() => { child.kill(); reject(new Error(`${phase} timed out`)); }, 45000);
    child.stdout!.on('data', data => { log += data.toString(); });
    child.stderr!.on('data', data => { log += data.toString(); });
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('exit', code => {
      clearTimeout(timer);
      const match = log.match(/WINDOWS_SESSION_CHECKS=(\d+) FAILURES=0/);
      // This Windows headless host reports a certificate-store warning even for
      // loopback HTTP. It is unrelated to DPAPI and does not verify hosted TLS.
      const unexpected = log.replace(/ERROR: Failed to read the root certificate store\.[\r\n]+\s+at: get_system_ca_certificates[^\r\n]*/g, '');
      if (code !== 0 || !match || /SCRIPT ERROR:|ERROR:/.test(unexpected)) reject(new Error(`${phase} failed; inspect ${output}`));
      else { total += Number(match[1]); done(); }
    });
  }).finally(() => writeFile(join(output, `${partition}-${phase}.log`), log));
  console.log(`${partition}: ${phase} passed`);
}

await mkdir(output, {recursive:true});
try {
  if (process.platform !== 'win32') throw new Error('Windows DPAPI checks require Windows.');
  if (await occupied()) throw new Error('Port 4181 is occupied. Stop the existing fixture first.');
  let fixtureLog = '';
  fixture = spawn(process.execPath, ['--import', 'tsx', 'tools/fixture-server.ts'], {cwd:root, windowsHide:true});
  const child = fixture;
  await new Promise<void>((done, reject) => {
    const timer = setTimeout(() => reject(new Error('Fixture startup timed out')), 30000);
    const receive = (data: Buffer) => {
      fixtureLog += data.toString();
      if (fixtureLog.includes('Fictional account fixture listening on http://127.0.0.1:4181.')) { clearTimeout(timer); done(); }
    };
    child.stdout!.on('data', receive); child.stderr!.on('data', receive);
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('exit', () => { clearTimeout(timer); reject(new Error('Fixture exited')); });
  }).finally(() => writeFile(join(output, 'fixture.log'), fixtureLog));
  for (const phase of ['primitive-save','primitive-read','empty']) await run(phase, 'primitive');
  for (const phase of ['teacher-login','network','fixture','teacher-restore','logout','empty']) await run(phase, 'teacher');
  for (const phase of ['student-login','student-restore','student-change','student-enrollment','student-enroll','student-ready','revoke','invalidated','empty']) await run(phase, 'student');
  await writeFile(join(output, 'report.json'), JSON.stringify({checks:total, failures:[], realWindowsDpapi:true, fictionalHttpOnly:true}, null, 2));
  console.log(`Windows session acceptance passed ${total} checks. Evidence: ${output}`);
} finally {
  await stop(active);
  await stop(fixture);
}
