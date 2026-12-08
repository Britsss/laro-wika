import { createHash, randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import JSZip from 'jszip';

const backend = 'https://wsyzvaukhyclkjtyjezr.supabase.co';
const portal = 'https://larotwika.freedev.app/';
const run = randomUUID();
const androidOnly = process.argv.includes('--android-only');
const portalOnly = process.argv.includes('--portal-only');
if (androidOnly && portalOnly) throw new Error('Select one package check or the full gate.');
const apk = process.argv.find(arg => arg.startsWith('--apk='))?.slice(6) || 'build/Laro-Wika-Beta.apk';
const archive = 'build/Teacher-Portal-Pilot.zip';
const sha = data => createHash('sha256').update(data).digest('hex');
const digestFile = path => existsSync(path) ? sha(readFileSync(path)) : null;
const target = { apkSha256: digestFile(apk), portalSha256: digestFile(archive), backend,
  backendRevision: process.env.LW_BETA_BACKEND_REVISION || null };
const checks = {};
const output = 'output/beta-security/' + run;
mkdirSync(output, { recursive: true });
class Finding extends Error {}
class Blocked extends Finding {}
function requireCheck(value, message) { if (!value) throw new Finding(message); }
function need(value, message) { if (!value) throw new Blocked(message); }
async function check(name, action) {
  try { await action(); checks[name] = { status: 'pass' }; }
  catch (err) { checks[name] = { status: err instanceof Blocked ? 'blocked' : 'fail',
    reason: err instanceof Finding ? err.message : 'Inspection failed. Check the artifact and tool installation.' }; }
}
function runTool(command, args) {
  return execFileSync(command, args, { encoding: 'utf8', stdio: ['ignore','pipe','pipe'], windowsHide: true });
}
const cfg = readFileSync('apps/student-godot/config/public.cfg', 'utf8');
const key = cfg.match(/^publishable_key="([^"]+)"\s*$/m)?.[1];
function verifyKey() {
  requireCheck(cfg.match(/^url="([^"]+)"/m)?.[1] === backend && cfg.match(/^teacher_portal_url="([^"]+)"/m)?.[1] === portal, 'Incorrect public endpoints.');
  if (key?.startsWith('sb_publishable_') && !/placeholder|replace_|your_/i.test(key)) return;
  try {
    const claims = JSON.parse(Buffer.from(key.split('.')[1], 'base64url'));
    if (claims.role === 'anon' && claims.ref === new URL(backend).hostname.split('.')[0]) return;
  } catch {}
  throw new Finding('Expected a configured public client key.');
}
async function inspectFiles(zip, isPortal) {
  for (const entry of Object.values(zip.files)) {
    if (entry.dir) continue;
    const name = entry.name;
    requireCheck(entry.unsafeOriginalName === name && !/[\\:]/.test(name), 'Unexpected archive path.');
    requireCheck(!/(^|\/)(\.env($|\.)|\.local\/|\.git\/|tests\/|fixtures?\/)|\.(pem|key|jks|keystore|p12|sql|sqlite|db|xlsx|map)$/i.test(name), 'Private or development file in package.');
    requireCheck(!/\.(csv|docx)$/i.test(name), 'Unexpected standalone roster file.');
    if (isPortal) requireCheck(/^(index\.html|\.htaccess|assets\/[\w.-]+\.(js|css)|brand\/(classroom\.webp|courtyard\.webp|logo\.png|Fredoka\.ttf|Fredoka-OFL\.txt))$/.test(name), 'Unexpected file in portal ZIP.');
    const data = (await entry.async('nodebuffer')).toString('latin1');
    // The Godot binaries contain standalone, null-terminated PEM parser markers.
    const privateKeyHeader = !isPortal && /^lib\/(arm64-v8a|x86_64)\/libgodot_android\.so$/.test(name)
      ? /-----BEGIN (?:\w+ )*PRIVATE KEY-----(?!(?:\r?\n)?\x00)/i
      : /-----BEGIN (?:\w+ )*PRIVATE KEY-----/i;
    requireCheck(!/sb_secret_[a-z0-9_-]{12,}/i.test(data) && !privateKeyHeader.test(data), 'Possible server or signing credential in package.');
    for (const match of data.matchAll(/eyJ[\w-]+\.(eyJ[\w-]+)\.[\w-]+/g)) {
      let claims;
      try { claims = JSON.parse(Buffer.from(match[1], 'base64url')); } catch { continue; }
      requireCheck(claims.role === 'anon' && match[0] === key, 'Unexpected embedded token.');
    }
  }
}
if (!portalOnly) await check('androidRelease', async () => {
  need(target.apkSha256, 'Beta APK unavailable.');
  const sdk = join(process.env.ANDROID_HOME || '.tools/android-sdk','build-tools','36.1.0');
  const aapt = join(sdk, 'aapt.exe');
  const signer = join(sdk, 'lib/apksigner.jar');
  const java = join(process.env.JAVA_HOME || '.tools/jdk-17.0.21+9', 'bin/java.exe');
  need([aapt,signer,java].every(existsSync), 'Android inspection tools unavailable.');
  const metadata = runTool(aapt, ['dump','badging',apk]);
  requireCheck(!/^application-debuggable/m.test(metadata), 'Packaged app is debuggable.');
  const signature = runTool(java, ['-jar',signer,'verify','--verbose','--print-certs',apk]);
  const cert = process.env.LW_BETA_CERT_SHA256?.replaceAll(':','').toLowerCase();
  need(/^[a-f0-9]{64}$/.test(cert || ''), 'Expected beta signing fingerprint unavailable.');
  const signers = [...signature.matchAll(/^Signer #\d+ certificate SHA-256 digest: ([a-f0-9]+)\s*$/gmi)];
  requireCheck(signers.length === 1 && signers[0][1].toLowerCase() === cert && !/certificate DN:.*CN=Android Debug/i.test(signature), 'Unexpected APK signer.');
  const evidence = 'beta-' + run;
  writeFileSync('output/'+evidence+'-package.txt',metadata);
  writeFileSync('output/'+evidence+'-signature.txt',signature);
  runTool(process.execPath,['--import','tsx','tools/inspect-native-apk.ts','--preset=Android Beta','--apk='+apk,'--evidence='+evidence]);
  const zip = await JSZip.loadAsync(readFileSync(apk));
  verifyKey();
  requireCheck((await zip.file('assets/config/public.cfg').async('string')).trim() === cfg.trim(), 'APK configuration differs from project.');
  await inspectFiles(zip, false);
});
let portalZip;
if (!androidOnly) {
  await check('portalPackage', async () => {
    need(target.portalSha256, 'Portal ZIP unavailable.');
    portalZip = await JSZip.loadAsync(readFileSync(archive));
    await inspectFiles(portalZip, true);
    verifyKey();
    const html = await portalZip.file('index.html').async('string');
    const entry = html.match(/<script[^>]*\bsrc="\/(assets\/[^"]+\.js)"/)?.[1];
    requireCheck(entry, 'Portal entry module missing.');
    const js = await portalZip.file(entry).async('string');
    const approvedTemplates = {
      'student-roster.csv': '8296a3c2cb4602d5455845f5680013f3532b2135391056f53e23772f9a2488e8',
      'student-roster.docx': 'f3f25494628923944f30e6ea7b1489cc29ee8bfd044f6dca8b5ed969ddbb7028',
    };
    for (const [name, hash] of Object.entries(approvedTemplates)) {
      const template = readFileSync(join('apps/teacher-web/templates', name));
      requireCheck(sha(template) === hash && js.includes(template.toString('base64')), 'Approved template is missing from the portal bundle: ' + name);
    }
    requireCheck(js.includes(backend) && js.includes(key) && !js.includes('http://127.0.0.1:4181'), 'Portal backend or fixture configuration is incorrect.');
    requireCheck((await portalZip.file('.htaccess').async('string')).trim() === readFileSync('apps/teacher-web/public/.htaccess','utf8').trim(), 'Portal header configuration differs.');
  });
}
if (!androidOnly && !portalOnly) {
  if (process.argv.includes('--online')) await check('publicBoundary', () => {
    try { runTool(process.execPath,['--import','tsx','tools/verify-hosted-boundary.ts']); }
    catch (err) {
      if (/fetch failed|TimeoutError|ENOTFOUND|ETIMEDOUT/.test(String(err.stderr))) throw new Blocked('Hosted backend unreachable.');
      throw new Finding('Hosted public-access checks failed.');
    }
  });
  else checks.publicBoundary = {status:'blocked',reason:'Online backend checks required.'};
  if (process.argv.includes('--online')) await check('deployedPortal', async () => {
    need(checks.portalPackage.status === 'pass', 'Verified portal ZIP required.');
    for (const file of Object.values(portalZip.files)) {
      if (file.dir || file.name === '.htaccess') continue;
      let response;
      try { response = await fetch(new URL(file.name === 'index.html' ? '' : file.name, portal), {redirect:'manual',signal:AbortSignal.timeout(15000)}); }
      catch { throw new Blocked('Portal unreachable.'); }
      requireCheck(response.status === 200 && sha(Buffer.from(await response.arrayBuffer())) === sha(await file.async('nodebuffer')), 'Deployed content differs from the release ZIP.');
      if (file.name === 'index.html') {
        const policy = readFileSync('apps/teacher-web/public/.htaccess','utf8').match(/Content-Security-Policy "([^"]+)"/)[1];
        requireCheck(response.headers.get('content-security-policy') === policy && response.headers.get('x-content-type-options')?.toLowerCase() === 'nosniff', 'Required portal headers missing or different.');
      }
    }
  });
  else checks.deployedPortal = {status:'blocked',reason:'Run with --online to compare the deployed portal.'};
  const reviewPath = process.env.LW_BETA_REVIEW;
  let review;
  try { if (reviewPath) review = JSON.parse(readFileSync(reviewPath,'utf8')); } catch {}
  for (const name of ['hostedIsolation','teacherRecovery','formsAndUpload','credentialsAndLimits','privateDataReview','dependencies','sharedAndroid']) {
    await check(name, () => {
      need(target.apkSha256 && target.portalSha256 && target.backendRevision, 'Exact candidate pair and deployed backend revision required.');
      need(review && Object.keys(target).every(k => review.target?.[k] === target[k]), 'Candidate-specific review required.');
      const result = review.checks?.[name];
      need(result && ['pass','fail','blocked'].includes(result.status) && typeof result.evidence === 'string' && result.evidence.trim(), 'Reviewed evidence reference required.');
      need(result.status !== 'blocked', 'Candidate review records a blocker.');
      requireCheck(result.status === 'pass', 'Candidate review records a failure.');
      need(existsSync(result.evidence), 'Redacted evidence file unavailable.');
      requireCheck(result.sha256 === digestFile(result.evidence), 'Evidence digest differs from the reviewed file.');
      if (name === 'hostedIsolation') {
        const hosted = JSON.parse(readFileSync(result.evidence,'utf8'));
        requireCheck(hosted.project === new URL(backend).hostname.split('.')[0] && hosted.status === 'passed' && hosted.hosted_http === true && [
          'enrolled student cannot read the teacher roster','second teacher cannot read class roster',
          'first teacher cannot read second teacher roster','second teacher cannot reset student password',
          'old student password rejected after reset'
        ].every(label => hosted.passed?.includes(label)), 'Authenticated hosted acceptance evidence incomplete.');
        requireCheck(hosted.betaTarget && Object.keys(target).every(k => hosted.betaTarget[k] === target[k]), 'Hosted run belongs to a different candidate.');
      }
    });
  }
}
requireCheck(digestFile(apk) === target.apkSha256 && digestFile(archive) === target.portalSha256, 'Artifact changed during inspection.');
const passed = Object.values(checks).every(result => result.status === 'pass');
const report = {checkedAt:new Date().toISOString(), scope:androidOnly?'apk':portalOnly?'portal':'beta',target,checks,passed,
  reviewSha256: !androidOnly && process.env.LW_BETA_REVIEW ? digestFile(process.env.LW_BETA_REVIEW) : null};
writeFileSync(join(output,'report.json'),JSON.stringify(report,null,2));
console.log(JSON.stringify(report,null,2), '\nReport:',join(output,'report.json'));
process.exitCode = passed ? 0 : 1;

