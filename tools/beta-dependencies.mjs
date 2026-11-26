import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import assert from 'node:assert/strict';

const output = 'output/beta-dependencies.json';
mkdirSync('output', {recursive:true});
const report = {checkedAt:new Date().toISOString(),status:'blocked',packages:0,findings:[]};
try {
  const raw = readFileSync('output/beta-android-dependencies.txt');
  const tree = raw.toString(raw[0] === 255 ? 'utf16le' : 'utf8');
  assert.ok(tree.includes('standardReleaseRuntimeClasspath') && tree.includes('BUILD SUCCESSFUL') && !tree.includes(' FAILED'), 'Incomplete Android graph');
  const unique = new Map();
  function add(ecosystem,name,version) {
    unique.set(ecosystem+'/'+name+'@'+version,{package:{ecosystem,name},version});
  }
  for (const m of tree.matchAll(/--- ([\w.-]+:[\w.-]+):([^\s]+)(?: -> ([^\s]+))?/g)) {
    const selected = m[3] || m[2];
    assert.ok(/^[\w.-]+$/.test(selected), 'Unexpected Gradle substitution');
    add('Maven',m[1],selected);
  }
  assert.ok(unique.size > 0);
  const deno = JSON.parse(readFileSync('supabase/functions/deno.lock','utf8'));
  for (const id of Object.keys(deno.npm)) {
    const index = id.lastIndexOf('@');
    add('npm',id.slice(0,index),id.slice(index+1));
  }
  const queries = [...unique.values()];
  report.packages = queries.length;
  const response = await fetch('https://api.osv.dev/v1/querybatch',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({queries}),signal:AbortSignal.timeout(30000)});
  assert.ok(response.ok);
  const {results} = await response.json();
  assert.equal(results.length,queries.length);
  results.forEach((result,i) => {
    for (const finding of result.vulns || []) report.findings.push({...queries[i],id:finding.id});
  });
  report.status = report.findings.length ? 'review required' : 'pass';
} catch { report.reason = 'Resolved Gradle report or advisory service unavailable.'; }
writeFileSync(output,JSON.stringify(report,null,2));
console.log(JSON.stringify(report));
process.exitCode = report.status === 'pass' ? 0 : 1;

