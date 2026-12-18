#!/usr/bin/env node
// Read-only deterministic final-state oracle for NS24/T-274 (`cc all`).
// Run from anywhere: `node docs/verify_final_state.mjs` (exit 0 = all checks pass).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const rel = (p) => path.join(root, p);
const sha256 = (p) => crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
const readJson = (p) => JSON.parse(fs.readFileSync(rel(p), 'utf8').replace(/^\uFEFF/, ''));
function check(cond, msg) {
  if (!cond) { console.error('FINAL_STATE_FAIL: ' + msg); process.exit(1); }
}

const CERT_REV = 'f82a1696cb8d11b1a11d088b92cd56116365e644';
const CERT_REV_SHORT = 'f82a169';
const ARTIFACT_REV = 'f82a169-4c943e4fe7c1-clean-8a7fcba297df';
const MASTER_SHA = '1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1';
const INTEGRATION_SHA = '67B696EEF964547394395BC124D43089E327A80402321C561D9D96F47280D728';

const pointer = readJson('BZ_MAP_MAG.release.json');
const manifest = readJson('BZ_MAP_MAG.manifest.json');
const summary = readJson('docs/acceptance-summary.json');
const work = readJson('docs/WORK_REGISTER.json');
const waves = readJson('docs/WAVE_REGISTRY.json');

check(pointer.schema === 'bzmag.release-pointer/2', 'pointer schema');
check(pointer.sourceRevision === CERT_REV, 'pointer sourceRevision');
check(pointer.buildRevision === ARTIFACT_REV, 'pointer buildRevision');
check(manifest.schema === 'bzmag.build-manifest/5', 'manifest schema');
check(manifest.sourceRevision === CERT_REV, 'manifest sourceRevision');
check(manifest.buildRevision === ARTIFACT_REV, 'manifest buildRevision');
check(manifest.pckSha256 === pointer.pckSha256, 'manifest/pointer pck');
check(manifest.exeSha256 === pointer.exeSha256, 'manifest/pointer exe');
check(manifest.helpersDigest === pointer.helpersDigest, 'manifest/pointer helpers');
check(pointer.manifestSha256 === sha256(rel('BZ_MAP_MAG.manifest.json')), 'manifestSha256');
for (const [f, key] of [['BZ_MAP_MAG.pck', 'pckSha256'], ['BZ_MAP_MAG.exe', 'exeSha256']]) {
  check(sha256(rel(f)) === pointer[key], 'root ' + f + ' hash');
  const rf = 'build/releases/' + ARTIFACT_REV + '/' + f;
  check(fs.existsSync(rel(rf)), 'release file present: ' + rf);
  check(sha256(rel(rf)) === pointer[key], 'release ' + f + ' hash');
}

check(summary.schema === 'bzmag.acceptance-summary/1', 'summary schema');
check(summary.verdict === 'READY_FOR_RELEASE' && summary.exitCode === 0, 'summary verdict/exit');
check(summary.subjectRevision === CERT_REV, 'summary subjectRevision');
check(summary.gitDirty === false, 'summary gitDirty false');
check(summary.counts.pass === 44 && summary.counts.fail === 0 && summary.counts.timeout === 0
  && summary.counts.blocked === 0 && summary.counts.skipped === 2, 'summary counts 44/0/0/0/2');
check(summary.artifact.buildRevision === ARTIFACT_REV && summary.artifact.verified === true, 'summary artifact verified');
check(summary.syntheticReadiness.strictReleaseReady === true, 'strictReleaseReady');
check(summary.nativeVerification.status === 'NOT_REQUESTED', 'native NOT_REQUESTED');
check(summary.run.masterLogSha256 === MASTER_SHA, 'summary master log hash');

const evidence = fs.readFileSync(rel('docs/EVIDENCE.md'), 'utf8');
check(evidence.includes('### T-274'), 'EVIDENCE T-274 section');
check(evidence.includes('VERDICT=READY_FOR_RELEASE, PASS=44'), 'EVIDENCE PASS=44 certificate');
check(evidence.includes(MASTER_SHA), 'EVIDENCE master log hash');
check(evidence.includes('INDEPENDENT_FINAL_ACCEPTANCE: PASS'), 'EVIDENCE independent acceptance');
check(fs.readFileSync(rel('docs/NIGHT_SHIFT_24_LEDGER.md'), 'utf8').includes('Independent final acceptance'), 'ledger independent acceptance');
check(fs.readFileSync(rel('docs/NODE_GRAPH_V2_SCHEMA.md'), 'utf8').includes('Registered node types (18)'), 'schema 18 node types');
check(work.tasks.some((t) => t.id === 'NS24-V' && t.status === 'VERIFIED'), 'WORK_REGISTER NS24-V VERIFIED');
check(waves.waves.some((w) => w.wave === 'NS24' && w.current === true && w.status === 'CERTIFIED_F82A169'), 'WAVE_REGISTRY certified');

const git = (args) => execFileSync('git', args, { cwd: root, encoding: 'utf8' }).trim();
check(git(['status', '--porcelain']) === '', 'git working tree clean');
const delta = git(['diff', '--name-only', CERT_REV + '..HEAD']).split(/\r?\n/).filter(Boolean);
check(delta.every((p) => p.startsWith('docs/')), 'delta from f82a169 is docs-only: ' + delta.join(','));

let tempChecked = 0;
const runDir = (runId) => path.join('V:/_TEMP_', runId);
const relReport = path.join(runDir(summary.run.runId), 'acceptance-report.json');
if (fs.existsSync(relReport)) {
  const rep = JSON.parse(fs.readFileSync(relReport, 'utf8').replace(/^\uFEFF/, ''));
  check(rep.verdict === 'READY_FOR_RELEASE' && rep.exitCode === 0, 'release report verdict');
  check(rep.sourceRevision === CERT_REV && rep.gitDirty === false, 'release report revision/clean');
  check(rep.counts.pass === 44 && rep.counts.fail === 0 && rep.counts.skipped === 2, 'release report counts');
  const logPath = path.join(runDir(summary.run.runId), 'godot.log');
  if (fs.existsSync(logPath)) {
    check(sha256(logPath).toUpperCase() === MASTER_SHA, 'recomputed release master log hash');
    tempChecked++;
  }
  for (const stage of ['shader-draft-safety', 'node-graph-v2']) {
    const sp = path.join(runDir(summary.run.runId), stage, 'godot.log');
    if (fs.existsSync(sp)) {
      const text = fs.readFileSync(sp, 'utf8');
      check(/FAILURES: 0\s*$/.test(text), stage + ' FAILURES: 0');
      check(!/^FAIL:/m.test(text), stage + ' no FAIL lines');
      tempChecked++;
    }
  }
}
const integReport = path.join(runDir('bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c'), 'acceptance-report.json');
if (fs.existsSync(integReport)) {
  const ir = JSON.parse(fs.readFileSync(integReport, 'utf8').replace(/^\uFEFF/, ''));
  check(ir.verdict === 'PASS_PARTIAL' && ir.exitCode === 0, 'integration verdict');
  check(ir.counts.pass === 41 && ir.counts.fail === 0, 'integration counts');
  check(ir.sourceRevision === CERT_REV && ir.gitDirty === false, 'integration revision/clean');
  const ilog = path.join(runDir('bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c'), 'godot.log');
  if (fs.existsSync(ilog)) {
    check(sha256(ilog).toUpperCase() === INTEGRATION_SHA, 'recomputed integration master log hash');
    tempChecked++;
  }
}

console.log('FINAL_STATE_OK cert=' + CERT_REV_SHORT + ' artifact=' + ARTIFACT_REV
  + ' release=' + summary.run.runId + ' pass=44 fail=0 skipped=2 tempChecks=' + tempChecked
  + ' docsDelta=' + delta.length);
