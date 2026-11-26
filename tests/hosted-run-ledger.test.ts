import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { HostedRunLedger, inspectHostedRun } from '../tools/hosted-run-ledger.ts';

test('ledger flushes operation IDs before sending and excludes secrets and handoff responses', async () => {
  const root = mkdtempSync(join(tmpdir(), 'lw-ledger-'));
  try {
    const ledger = new HostedRunLedger(root);
    const operation_id = crypto.randomUUID();
    const body = { action: 'take_credentials', operation_id, password: 'DO-NOT-SAVE', token: 'DO-NOT-SAVE' };
    await ledger.request('/functions/v1/account-api', body, async () => {
      const entries = inspectHostedRun(root).entries!;
      assert.equal(entries.at(-1).event, 'pending');
      assert.equal(entries.at(-1).operation_id, operation_id);
      return { status: 200, data: { temporary_password: 'DO-NOT-SAVE' } };
    });
    assert.throws(() => new HostedRunLedger(root), /blocked/);
    assert.ok(!readFileSync(join(ledger.directory, 'requests.jsonl'), 'utf8').includes('DO-NOT-SAVE'));
    ledger.complete();
    assert.deepEqual(inspectHostedRun(root), { active: false });
    // Completed historical evidence survives the next run.
    const next = new HostedRunLedger(root);
    assert.notEqual(next.run, ledger.run);
    assert.ok(readFileSync(join(ledger.directory, 'requests.jsonl'), 'utf8').includes('completed'));
    next.complete();
  } finally { rmSync(root, { recursive: true, force: true }); }
});

test('lost responses and server failures retain the lock without replaying one-time writes', async () => {
  for (const status of [0, 503]) {
    const root = mkdtempSync(join(tmpdir(), 'lw-ledger-'));
    try {
      const ledger = new HostedRunLedger(root);
      let sends = 0;
      const request = ledger.request('/functions/v1/account-api', { action: 'reset_password', operation_id: crypto.randomUUID() }, async () => {
        sends++;
        if (!status) throw new Error('DO-NOT-SAVE');
        return { status };
      });
      if (status) await request; else await assert.rejects(request, /response unavailable/);
      assert.equal(sends, 1);
      assert.throws(() => ledger.complete(), /uncertain/);
      assert.throws(() => new HostedRunLedger(root), /blocked/);
      assert.equal(inspectHostedRun(root).entries!.at(-1).event, 'uncertain');
    } finally { rmSync(root, { recursive: true, force: true }); }
  }
});

test('concurrent duplicate requests preserve the same operation ID and separate receipts', async () => {
  const root = mkdtempSync(join(tmpdir(), 'lw-ledger-'));
  try {
    const ledger = new HostedRunLedger(root);
    const operation_id = crypto.randomUUID();
    await Promise.all([200, 409].map(status => ledger.request('/functions/v1/account-api', { action: 'take_credentials', operation_id }, async () => ({ status }))));
    const entries = inspectHostedRun(root).entries!;
    assert.deepEqual(entries.filter(e => e.event === 'pending').map(e => e.operation_id), [operation_id, operation_id]);
    assert.equal(entries.filter(e => e.event === 'confirmed').length, 1);
    assert.equal(entries.filter(e => e.event === 'rejected').length, 1);
    ledger.complete();
  } finally { rmSync(root, { recursive: true, force: true }); }
});
