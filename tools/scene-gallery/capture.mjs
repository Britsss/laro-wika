import { spawn } from 'node:child_process';
import { cp, mkdir, mkdtemp, readFile, copyFile, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { scenes } from './account-entry.mjs';
import { createFixture } from './fixture.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
const template = fileURLToPath(new URL('./viewer/', import.meta.url));
const output = resolve(root, 'output/scene-gallery');
const godot = process.env.LW_GALLERY_GODOT
  || resolve(root, '.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe');
const stage = await mkdtemp(join(tmpdir(), 'lw-scene-gallery-'));
const userData = join(stage, 'user-data');
await mkdir(join(stage, 'images'));
await mkdir(userData);
await writeFile(join(stage, 'capture-cases.json'), JSON.stringify(scenes));
if (new Set(scenes.map(scene => scene.id)).size !== scenes.length) throw new Error('Duplicate scene ID');

const { server, unexpected } = createFixture(scenes);
await new Promise((ready, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', ready);
});

async function capture() {
  const child = spawn(godot, [
    '--path', resolve(root, 'apps/student-godot'), '--audio-driver', 'Dummy',
    '--resolution', '390x844', '--script', 'res://tests/account_entry_gallery.gd',
  ], {
    cwd: root,
    windowsHide: true,
    stdio: 'inherit',
    env: {
      ...process.env, APPDATA: userData, LOCALAPPDATA: userData, XDG_DATA_HOME: userData,
      LW_GALLERY_ORIGIN: `http://127.0.0.1:${server.address().port}`,
      LW_GALLERY_OUTPUT: stage,
    },
  });
  const kill = () => child.kill();
  process.once('SIGINT', kill);
  process.once('SIGTERM', kill);
  const timeout = setTimeout(kill, 600_000);
  try {
    const [code, signal] = await new Promise((done, reject) => {
      child.once('exit', (...result) => done(result));
      child.once('error', reject);
    });
    if (code !== 0) throw new Error(`Godot capture exited with ${signal || code}. Capture evidence: ${stage}`);
  } finally {
    clearTimeout(timeout);
    process.removeListener('SIGINT', kill);
    process.removeListener('SIGTERM', kill);
  }
}

try {
  await capture();
  const report = JSON.parse(await readFile(join(stage, 'capture-report.json'), 'utf8'));
  if (unexpected.length) throw new Error('Unexpected fixture requests: ' + unexpected.join(', '));
  if (report.failures.length) throw new Error(report.failures.join('\n'));
  const captures = new Map(report.captures.map(capture => [`${capture.id}/${capture.view}`, capture]));
  const expectedCount = scenes.reduce((total, scene) => total + scene.views.length, 0);
  if (report.captures.length !== expectedCount || captures.size !== expectedCount) {
    throw new Error('Capture report does not contain one result per scene and view.');
  }
  const manifest = {
    title: 'Laro’t Wika Scene Gallery',
    area: 'Account entry',
    conditions: 'Fictional accounts and local scripted responses. Physical keyboard and hosted mail delivery are unverified.',
    scenes: scenes.map(({ id, role, flow, title, condition, route, screen, views, simulation }) => ({
      id, role, flow, title, condition, route, screen, simulation,
      captures: views.map(({ id: view, width, height, inline, scroll, keyboard }) => {
        const result = captures.get(`${id}/${view}`);
        const path = `images/${id}-${view}.webp`;
        if (result?.screen !== screen || result.path !== path || result.width !== width || result.height !== height) {
          throw new Error(`Missing or incorrect capture: ${id}/${view}`);
        }
        return {
          id: view, width, height, path,
          label: keyboard ? 'Simulated keyboard' : scroll ? 'Scrolled form' : inline ? 'After dismissing notice' : `${width} × ${height}`,
        };
      }),
    })),
  };
  if (new Set(manifest.scenes.flatMap(scene => scene.captures.map(capture => capture.path))).size !== expectedCount) {
    throw new Error('Capture image paths must be unique.');
  }
  await mkdir(output, { recursive: true });
  await cp(join(stage, 'images'), join(output, 'images'), { recursive: true });
  await Promise.all([
    copyFile(join(template, 'index.html.in'), join(output, 'index.html')),
    ...['style.css', 'gallery.js'].map(file => copyFile(join(template, file), join(output, file))),
    ...['Fredoka.ttf', 'Fredoka-OFL.txt'].map(file => copyFile(join(root, 'apps/student-godot/assets', file), join(output, file))),
    writeFile(join(output, 'coverage.json'), JSON.stringify(manifest, null, 2)),
    writeFile(join(output, 'coverage.js'), 'window.galleryCoverage = ' + JSON.stringify(manifest) + ';\n'),
  ]);
  console.log(`Generated ${scenes.length} scenes and ${captures.size} captures. Open ${join(output, 'index.html')}`);
} finally {
  server.closeAllConnections();
  server.close();
}
