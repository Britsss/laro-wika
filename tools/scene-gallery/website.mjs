import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { access, copyFile, mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import { createServer } from 'vite';
import { captureWebsiteScenes } from './website-scenes.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
const viewer = join(root, 'tools/scene-gallery/viewer');
const output = join(root, 'output/scene-gallery');
const origin = 'http://127.0.0.1:4180';
const fixtureOrigin = 'http://127.0.0.1:4181';
const unconfiguredOrigin = 'http://127.0.0.1:4182';
const scenes = new Map();
const sizes = [[390, 844], [720, 1280], [1200, 800]];

await mkdir(output, { recursive: true });
const stage = await mkdtemp(join(output, 'website-capture-'));
const fixture = spawn(process.execPath, ['--import', 'tsx', 'tools/fixture-server.ts'], {
  cwd: root,
  env: { ...process.env, LW_FIXTURE_PORT: '4181' },
  stdio: ['ignore', 'pipe', 'inherit'],
  windowsHide: true,
});
const lines = createInterface({ input: fixture.stdout });
const fixtureReady = new Promise((resolve, reject) => {
  fixture.once('error', reject);
  fixture.once('exit', code => reject(new Error(`Account fixture exited with code ${code}.`)));
  lines.on('line', line => {
    if (line.includes(`fixture listening on ${fixtureOrigin}`)) resolve();
  });
});
const envKeys = ['VITE_FIXTURE_MODE', 'VITE_SUPABASE_URL', 'VITE_SUPABASE_PUBLISHABLE_KEY'];
const envBefore = new Map(envKeys.map(key => [key, process.env[key]]));
let server;
let unconfiguredServer;
let browser;
const timeout = setTimeout(() => fixture.kill(), 30_000);

try {
  await fixtureReady;
  clearTimeout(timeout);
  process.env.VITE_FIXTURE_MODE = 'true';
  process.env.VITE_SUPABASE_URL = '';
  process.env.VITE_SUPABASE_PUBLISHABLE_KEY = '';
  server = await createServer({ server: { host: '127.0.0.1', port: 4180 } });
  await server.listen();
  process.env.VITE_FIXTURE_MODE = 'false';
  unconfiguredServer = await createServer({
    cacheDir: 'node_modules/.vite-gallery-unconfigured',
    server: { host: '127.0.0.1', port: 4182 },
  });
  await unconfiguredServer.listen();
  browser = await chromium.launch({ channel: 'chrome' });
  await mkdir(join(stage, 'images'));

  for (const [width, height] of sizes) {
    const context = await browser.newContext({ viewport: { width, height }, reducedMotion: 'reduce' });
    try {
      await context.route('**/*', route => [origin, fixtureOrigin, unconfiguredOrigin].includes(new URL(route.request().url()).origin)
        ? route.continue() : route.abort());
      const page = await context.newPage();
      page.setDefaultTimeout(15_000);
      const errors = [];
      page.on('pageerror', error => errors.push(error.message));

      await captureWebsiteScenes({ page, origin, unconfiguredOrigin, width, root, async capture(scene, { focus, busy = false } = {}) {
        await page.locator('.working').waitFor({ state: busy ? 'visible' : 'hidden' });
        await page.evaluate(() => document.fonts.ready.then(() => window.scrollTo(0, 0)));
        if (focus) {
          await focus.evaluate(element => {
            const rect = element.getBoundingClientRect();
            if (rect.bottom > innerHeight - 100) window.scrollBy(0, Math.max(0, Math.min(rect.top - 32, rect.bottom - innerHeight + 100)));
          });
        }
        assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${scene.id}: horizontal overflow at ${width}px`);
        const id = `${width}x${height}`;
        const path = `images/${scene.id}-${id}.png`;
        if (!scenes.has(scene.id)) scenes.set(scene.id, { ...scene, role: 'Teacher', captures: [] });
        const entry = scenes.get(scene.id);
        assert.ok(!entry.captures.some(item => item.id === id), `Duplicate capture: ${scene.id}/${id}`);
        await page.screenshot({
          path: join(stage, path), animations: 'disabled',
          mask: [page.locator('.credential-panel code')], maskColor: '#51336d',
        });
        entry.captures.push({ id, label: `${width} × ${height}`, width, height, path });
      } });
      assert.deepEqual(errors, [], `Browser errors at ${width}px`);
      console.log(`Captured ${scenes.size} website scenes at ${width} × ${height}.`);
    } finally {
      await context.close();
    }
  }

  const entries = [...scenes.values()];
  for (const scene of entries) assert.equal(scene.captures.length, sizes.length, `Missing viewport: ${scene.id}`);
  const manifest = {
    title: 'Laro’t Wika Scene Gallery',
    area: 'Website',
    description: 'Explore teacher sign-in, class management, roster upload, import recovery, and password handoff.',
    websiteUrl: 'https://larotwika.freedev.app/',
    conditions: 'Chrome captures with fictional data. Simulated responses and masked passwords are labeled in the scene details.',
    scenes: entries,
  };
  const destination = join(output, 'website');
  await mkdir(join(destination, 'images'), { recursive: true });
  const data = JSON.stringify(manifest, null, 2);
  await Promise.all([
    ...entries.flatMap(scene => scene.captures.map(({ path }) => copyFile(join(stage, path), join(destination, path)))),
    ...['Fredoka.ttf', 'Fredoka-OFL.txt'].map(file => copyFile(join(root, 'apps/student-godot/assets', file), join(destination, file))),
    writeFile(join(destination, 'coverage.json'), data + '\n'),
    writeFile(join(destination, 'coverage.js'), `window.galleryCoverage = ${data};\n`),
  ]);
  for (const section of ['', 'teacher-workspace', 'student-workspace', 'website']) {
    const directory = join(output, section);
    try {
      await access(join(directory, 'coverage.js'));
    } catch (error) {
      if (error.code === 'ENOENT') continue;
      throw error;
    }
    await Promise.all([
      copyFile(join(viewer, 'index.html.in'), join(directory, 'index.html')),
      ...['style.css', 'gallery.js'].map(file => copyFile(join(viewer, file), join(directory, file))),
    ]);
  }
  console.log(`Generated ${entries.length} website scenes. Open ${join(destination, 'index.html')}`);
} finally {
  clearTimeout(timeout);
  lines.close();
  fixture.kill();
  for (const [key, value] of envBefore) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
  await Promise.all([browser?.close(), server?.close(), unconfiguredServer?.close(), rm(stage, { recursive: true, force: true })]);
}
