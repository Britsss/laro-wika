import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { configureHostedAuth } from '../tools/hosted-auth-config.ts';

test('Auth apply backs up current provider settings before PATCH and reports no SMTP secrets', async () => {
  const cwd = process.cwd(), originalFetch = globalThis.fetch;
  const originalToken = process.env.SUPABASE_ACCESS_TOKEN, originalProject = process.env.SUPABASE_PROJECT_REF;
  const directory = await mkdtemp(join(tmpdir(), 'lw-auth-settings-'));
  const before = { smtp_host: 'fictional.invalid', smtp_pass: 'FICTIONAL-PRIVATE-SMTP', mailer_otp_length: 6 };
  let current: Record<string, unknown> = { ...before }, patches = 0;
  try {
    await mkdir(join(directory, '.local'));
    await mkdir(join(directory, 'supabase/templates'), { recursive: true });
    await writeFile(join(directory, '.local/deployment.env'), 'SUPABASE_PROJECT_REF=wsyzvaukhyclkjtyjezr\nSUPABASE_ACCESS_TOKEN=fictional-management-token\n');
    for (const template of ['confirmation', 'recovery']) await writeFile(join(directory, 'supabase/templates/' + template + '.html'), '<p>{{ .Token }}</p>');
    process.chdir(directory);
    process.env.SUPABASE_ACCESS_TOKEN = 'fictional-management-token';
    process.env.SUPABASE_PROJECT_REF = 'wsyzvaukhyclkjtyjezr';
    globalThis.fetch = async (_input, init) => {
      if (init?.method === 'PATCH') {
        const backups = (await readdir('.local')).filter(name => name.startsWith('auth-settings-before-'));
        assert.equal(backups.length, 1, 'backup exists before the remote write');
        assert.deepEqual(JSON.parse(await readFile('.local/' + backups[0], 'utf8')), before);
        const patch = JSON.parse(String(init.body));
        assert.ok(!('smtp_pass' in patch) && !('smtp_host' in patch));
        current = { ...current, ...patch }; patches++;
      }
      return new Response(JSON.stringify(current), { status: 200 });
    };
    await configureHostedAuth(true);
    assert.equal(patches, 1);
    assert.equal(current.smtp_pass, before.smtp_pass);
    const report = await readFile('output/grade6/hosted-auth-settings.json', 'utf8');
    assert.ok(!report.includes(before.smtp_pass));
    assert.equal(JSON.parse(report).all_requested_fields_match, true);
    assert.equal(JSON.parse(report).resend_interval_seconds, 60);
  } finally {
    globalThis.fetch = originalFetch;
    process.chdir(cwd);
    if (originalToken === undefined) delete process.env.SUPABASE_ACCESS_TOKEN; else process.env.SUPABASE_ACCESS_TOKEN = originalToken;
    if (originalProject === undefined) delete process.env.SUPABASE_PROJECT_REF; else process.env.SUPABASE_PROJECT_REF = originalProject;
    await rm(directory, { recursive: true, force: true });
  }
});
