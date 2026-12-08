import { readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import JSZip from 'jszip';

const path = process.argv.find(arg => arg.startsWith('--apk='))?.slice(6) ?? 'build/Laro-Wika-Accounts-Debug.apk';
const evidence = process.argv.find(arg => arg.startsWith('--evidence='))?.slice('--evidence='.length) ?? 'native-completion';
assert.match(evidence, /^[a-z0-9-]+$/);
const presetName = process.argv.find(arg => arg.startsWith('--preset='))?.slice(9) ?? 'Android Debug';
const presets = await readFile('apps/student-godot/export_presets.cfg', 'utf8');
const preset = presets.split(/^\[preset\.\d+\]\s*$/m)
  .find(section => section.split(/\r?\n/).includes(`name="${presetName}"`));
assert.ok(preset, `Unknown export preset: ${presetName}`);
const versionCode = Number(preset.match(/^version\/code=(\d+)$/m)![1]);
const versionName = preset.match(/^version\/name="([^"]+)"$/m)![1];
const packageId = preset.match(/^package\/unique_name="(com\.larowika\.successor\.(?:dev|beta))"$/m)?.[1];
assert.ok(packageId, 'Expected a Laro’t Wika dev or beta export preset');
const bytes = await readFile(path);
const zip = await JSZip.loadAsync(bytes);
const entries = Object.keys(zip.files);
const forbidden = entries.filter(name => /(?:^|\/)(?:tests|\.local|node_modules)\/|(?:^|\/)\.env(?:\.|$)|fixture/i.test(name));
assert.deepEqual(forbidden, [], 'Private/test entries must be absent');
assert.ok(!zip.file('assets/content/filipino6.json'), 'Starter templates must be absent');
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
assert.ok(!dex.includes(Buffer.from('Lcom/larowika/speech/FilipinoSpeechPlugin;')), 'Legacy Android recognizer must be absent');
const model = zip.file('assets/addons/local_speech/bin/ggml-base-q5_1.bin');
assert.ok(model, 'Offline Whisper model must be packaged');
assert.equal(createHash('sha256').update(await model.async('nodebuffer')).digest('hex'),
  '422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898', 'Unexpected Whisper model');
for (const [abi, name] of [['arm64-v8a', 'arm64'], ['x86_64', 'x86_64']]) {
  const library = zip.file(`lib/${abi}/libgodot_whisper.android.template_release.${name}.so`);
  assert.ok(library, `Whisper library missing for ${abi}`);
  const elf = await library.async('nodebuffer');
  assert.deepEqual(elf.subarray(0, 6), Buffer.from([0x7f, 0x45, 0x4c, 0x46, 2, 1]), 'Expected a 64-bit little-endian ELF');
  const start = Number(elf.readBigUInt64LE(32));
  const size = elf.readUInt16LE(54);
  const count = elf.readUInt16LE(56);
  let loadSegments = 0;
  for (let offset = start; offset < start + size * count; offset += size) {
    if (elf.readUInt32LE(offset) !== 1) continue;
    loadSegments++;
    assert.ok(elf.readBigUInt64LE(offset + 48) >= 16384n, `Whisper library for ${abi} needs 16 KB alignment`);
  }
  assert.ok(loadSegments > 0, `No loadable Whisper segments for ${abi}`);
}
assert.ok(!entries.some(name => /libgodot_whisper.*\.dll$/i.test(name)), 'Windows Whisper library must be absent');
if (versionCode >= 9) for (const method of ['saveLearning', 'loadLearning', 'clearLearning', 'hasLearning']) assert.ok(dex.includes(Buffer.from(method)), `Encrypted learning store method ${method} must be packaged`);
const signature = await readFile(`output/${evidence}-signature.txt`, 'utf8');
assert.match(signature, /Verified using v2 scheme.*true/);
const metadata = await readFile(`output/${evidence}-package.txt`, 'utf8');
assert.ok(metadata.includes(`package: name='${packageId}'`), 'APK package identity differs from the preset');
assert.match(metadata, /uses-permission: name='android\.permission\.RECORD_AUDIO'/);
assert.ok(metadata.includes(`versionCode='${versionCode}'`));
assert.ok(metadata.includes(`versionName='${versionName}'`));
const report = {
  artifact: path, sha256: createHash('sha256').update(bytes).digest('hex').toUpperCase(),
  package: packageId, version: versionName, version_code: versionCode,
  signature_v2: true, configured_project: 'wsyzvaukhyclkjtyjezr',
  native_teacher_workspace: true, native_account_screens: true, activity_editor: true, secure_session_plugin: true, local_whisper: true,
  excluded_private_and_test_entries: true, physical_android: false,
  offline_learning: versionCode >= 9,
};
await writeFile(`output/${evidence}-verification.json`, JSON.stringify(report, null, 2));
console.log(JSON.stringify(report));
