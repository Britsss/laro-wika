import { readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import JSZip from 'jszip';

const path = process.argv.find(arg => arg.startsWith('--apk='))?.slice(6) ?? 'build/Laro-Wika-Accounts-Debug.apk';
const evidence = process.argv.find(arg => arg.startsWith('--evidence='))?.slice('--evidence='.length) ?? 'native-completion';
assert.match(evidence, /^[a-z0-9-]+$/);
const preset = await readFile('apps/student-godot/export_presets.cfg', 'utf8');
const versionCode = Number(preset.match(/^version\/code=(\d+)$/m)![1]);
const versionName = preset.match(/^version\/name="([^"]+)"$/m)![1];
const bytes = await readFile(path);
const zip = await JSZip.loadAsync(bytes);
const entries = Object.keys(zip.files);
const forbidden = entries.filter(name => /(?:^|\/)(?:tests|\.local|node_modules)\/|(?:^|\/)\.env(?:\.|$)|fixture/i.test(name));
assert.deepEqual(forbidden, [], 'Private/test entries must be absent');
assert.ok(zip.file('assets/scripts/NativeAccounts.gdc'), 'Native account screens must be compiled');
assert.ok(zip.file('assets/scripts/ActivityEditor.gdc'), 'Game editor must be compiled');
assert.ok(zip.file('assets/scripts/TeacherWorkspace.gdc'), 'Teacher workspace must be compiled');
if (versionCode >= 9) assert.ok(zip.file('assets/scripts/OfflineLearning.gdc'), 'Offline learning must be compiled');
const config = await zip.file('assets/config/public.cfg')!.async('string');
assert.ok(config.includes('https://wsyzvaukhyclkjtyjezr.supabase.co'));
assert.ok(!config.includes('sb_secret_') && !config.includes('service_role'));
const publicKey = config.match(/^publishable_key="([^"\r\n]*)"/m)?.[1] ?? '';
if (!publicKey.startsWith('sb_publishable_')) {
  const claims = JSON.parse(Buffer.from(publicKey.split('.')[1], 'base64url').toString('utf8'));
  assert.equal(claims.role, 'anon'); assert.equal(claims.ref, 'wsyzvaukhyclkjtyjezr');
}
const dex = Buffer.concat(await Promise.all(entries.filter(name => /^classes\d*\.dex$/.test(name)).map(name => zip.file(name)!.async('nodebuffer'))));
assert.ok(dex.includes(Buffer.from('SecureSession')));
assert.ok(dex.includes(Buffer.from('FilipinoSpeech')));
if (versionCode >= 9) for (const method of ['saveLearning', 'loadLearning', 'clearLearning', 'hasLearning']) assert.ok(dex.includes(Buffer.from(method)), `Encrypted learning store method ${method} must be packaged`);
const signature = await readFile(`output/${evidence}-signature.txt`, 'utf8');
assert.match(signature, /Verified using v2 scheme.*true/);
const metadata = await readFile(`output/${evidence}-package.txt`, 'utf8');
assert.match(metadata, /name='com\.larowika\.successor\.dev'/);
assert.ok(metadata.includes(`versionCode='${versionCode}'`));
assert.ok(metadata.includes(`versionName='${versionName}'`));
const report = {
  artifact: path, sha256: createHash('sha256').update(bytes).digest('hex').toUpperCase(),
  package: 'com.larowika.successor.dev', version: versionName, version_code: versionCode,
  signature_v2: true, configured_project: 'wsyzvaukhyclkjtyjezr',
  native_teacher_workspace: true, native_account_screens: true, activity_editor: true, secure_session_plugin: true, speech_plugin: true,
  excluded_private_and_test_entries: true, physical_android: false,
  offline_learning: versionCode >= 9,
};
await writeFile(`output/${evidence}-verification.json`, JSON.stringify(report, null, 2));
console.log(JSON.stringify(report));
