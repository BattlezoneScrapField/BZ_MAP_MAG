#!/usr/bin/env node
// Read-only deterministic final-state oracle for NS25/T-275 (`cc all`).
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
function check(cond, msg) { if (!cond) { console.error('FINAL_STATE_FAIL: ' + msg); process.exit(1); } }

const CERT_REV = '9bf6794573ca8c78e98ba5e29e326a812b2ae2bf';
const CERT_REV_SHORT = '9bf6794';
const ARTIFACT_REV = '9bf6794-a86032f8bf5c-clean-8b7f31920181';
const MASTER_SHA = '398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2';
const RUN_ID = 'bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0';
const PCK_SHA = '945aa51f387107157525def0cd56845ea3703639522be8b37d31203c17dd7a78';
const EXE_SHA = 'ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b';
const MANIFEST_SHA = '20962e0c16e49bc7d21f078218280c4184de4efdbe437ef901f4af06be7d8298';

const pointer = readJson('BZ_MAP_MAG.release.json');
const manifest = readJson('BZ_MAP_MAG.manifest.json');
const summary = readJson('docs/acceptance-summary.json');
const work = readJson('docs/WORK_REGISTER.json');
const waves = readJson('docs/WAVE_REGISTRY.json');
const checkpointText = fs.readFileSync(rel('docs/ROADMAP_BZMAG_CHECKPOINT.md'), 'utf8');

check(pointer.schema === 'bzmag.release-pointer/2', 'pointer schema');
check(pointer.sourceRevision === CERT_REV, 'pointer sourceRevision');
check(pointer.buildRevision === ARTIFACT_REV, 'pointer buildRevision');
check(pointer.pckSha256 === PCK_SHA && pointer.exeSha256 === EXE_SHA, 'pointer pck/exe hashes');
check(manifest.schema === 'bzmag.build-manifest/5', 'manifest schema');
check(manifest.sourceRevision === CERT_REV && manifest.buildRevision === ARTIFACT_REV, 'manifest revision');
check(manifest.pckSha256 === PCK_SHA && manifest.exeSha256 === EXE_SHA, 'manifest pck/exe');
check(manifest.gitDirty === false, 'manifest gitDirty false');
check(manifest.helpersDigest === pointer.helpersDigest, 'manifest/pointer helpers');
check(pointer.manifestSha256 === sha256(rel('BZ_MAP_MAG.manifest.json')), 'manifestSha256');
check(sha256(rel('BZ_MAP_MAG.manifest.json')) === MANIFEST_SHA, 'manifest file hash');
for (const [f, key] of [['BZ_MAP_MAG.pck', 'pckSha256'], ['BZ_MAP_MAG.exe', 'exeSha256']]) {
  check(sha256(rel(f)) === pointer[key], 'root ' + f + ' hash');
  const rf = 'build/releases/' + ARTIFACT_REV + '/' + f;
  check(fs.existsSync(rel(rf)), 'release file present: ' + rf);
  check(sha256(rel(rf)) === pointer[key], 'release ' + f + ' hash');
}

check(summary.schema === 'bzmag.acceptance-summary/1', 'summary schema');
check(summary.wave === 'NS25', 'summary wave NS25');
check(summary.verdict === 'READY_FOR_RELEASE' && summary.exitCode === 0, 'summary verdict/exit');
check(summary.subjectRevision === CERT_REV, 'summary subjectRevision');
check(summary.gitDirty === false, 'summary gitDirty false');
check(summary.counts.pass === 51 && summary.counts.fail === 0 && summary.counts.timeout === 0
  && summary.counts.blocked === 0 && summary.counts.skipped === 0, 'summary counts 51/0/0/0/0');
check(summary.artifact.buildRevision === ARTIFACT_REV && summary.artifact.verified === true, 'summary artifact verified');
check(summary.syntheticReadiness.strictReleaseReady === true, 'strictReleaseReady');
check(summary.nativeVerification.status === 'PASS' && summary.nativeVerification.requested === true, 'nativeVerification PASS');
check(summary.run.runId === RUN_ID, 'summary runId');
check(summary.run.masterLogSha256 === MASTER_SHA, 'summary master log hash');

const evidence = fs.readFileSync(rel('docs/EVIDENCE.md'), 'utf8');
check(evidence.includes('### T-275'), 'EVIDENCE T-275 section');
check(evidence.includes('VERDICT=READY_FOR_RELEASE, PASS=51 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0'), 'EVIDENCE PASS=51 certificate');
check(evidence.includes(MASTER_SHA), 'EVIDENCE master log hash');
check(evidence.includes(RUN_ID), 'EVIDENCE run id');
check(evidence.includes('nativeVerification.status=PASS'), 'EVIDENCE native PASS');
check(evidence.includes('INDEPENDENT_FINAL_ACCEPTANCE: PASS'), 'EVIDENCE independent acceptance');
check(fs.readFileSync(rel('docs/NIGHT_SHIFT_25_LEDGER.md'), 'utf8').includes('INDEPENDENT_FINAL_ACCEPTANCE: PASS'), 'ledger independent acceptance');
check(work.tasks.some((t) => t.id === 'NS25-V' && t.status === 'VERIFIED'), 'WORK_REGISTER NS25-V VERIFIED');
check(waves.waves.some((w) => w.wave === 'NS25' && w.current === true && w.status === 'CERTIFIED_9BF6794'), 'WAVE_REGISTRY certified');
const block = checkpointText.match(/<!-- bzmag\.release-certificate:([^>]+) -->/);
check(!!block, 'checkpoint certificate block present');
const blockJson = JSON.parse(block[1]);
check(blockJson.sourceRevision === CERT_REV && blockJson.buildRevision === ARTIFACT_REV, 'checkpoint cert revision');
check(String(blockJson.passCount) === '51' && blockJson.runId === RUN_ID && blockJson.masterLogSha256 === MASTER_SHA, 'checkpoint cert receipt');
const nativeEv = readJson('docs/ns25_native_game_evidence.json');
check(nativeEv.schema === 'bzmag.ns25-native-game-evidence/1' && nativeEv.certificateRunId === RUN_ID, 'native evidence artifact');
check(nativeEv.profiles.filter((p) => p.status === 'PASS').length === 3, 'three native PASS profiles');
const perf = readJson('docs/ns25_performance_comparison.json');
check(perf.schema === 'bzmag.ns25-performance-comparison/1' && perf.shader_eval_cost && perf.ns25_edit_cost, 'performance comparison artifact');

const quality = readJson('docs/ns25_quality_evidence.json');
check(quality.schema === 'bzmap.ns25-quality-evidence/1', 'quality evidence schema');
for (const key of ['root_cause_research', 'alternative_evaluation', 'behavioral_verification', 'refinement']) {
  check(typeof quality[key] === 'string' && quality[key].length > 200, 'quality evidence ' + key);
  check(quality.quality_obligations && quality.quality_obligations[key] === true, 'quality obligation flag ' + key);
}
check(quality.narrow_reproduction.prefix_run.exit_code === 1 && quality.narrow_reproduction.prefix_run.failures === 3, 'narrow pre-fix failures');
check(quality.narrow_reproduction.fixed_run.exit_code === 0 && quality.narrow_reproduction.fixed_run.failures === 0, 'narrow fixed pass');
for (const entry of quality.evidence_index || []) {
  check(fs.existsSync(rel(entry.path)), 'quality evidence file present: ' + entry.path);
  if (entry.sha256) check(sha256(rel(entry.path)) === entry.sha256, 'quality evidence hash: ' + entry.path);
}
check(fs.readFileSync(rel('docs/NS25_QUALITY_EVIDENCE.md'), 'utf8').includes('narrow-prefix.log'), 'readable quality report present');

const git = (args) => execFileSync('git', args, { cwd: root, encoding: 'utf8' }).trim();
check(git(['status', '--porcelain']) === '', 'git working tree clean');
const delta = git(['diff', '--name-only', CERT_REV + '..HEAD']).split(/\r?\n/).filter(Boolean);
check(delta.every((p) => p.startsWith('docs/')), 'delta from 9bf6794 is docs-only: ' + delta.join(','));

let tempChecked = 0;
const runDir = path.join('V:/_TEMP_/', RUN_ID);
const reportPath = path.join(runDir, 'acceptance-report.json');
if (fs.existsSync(reportPath)) {
  const rep = JSON.parse(fs.readFileSync(reportPath, 'utf8').replace(/^\uFEFF/, ''));
  check(rep.verdict === 'READY_FOR_RELEASE' && rep.exitCode === 0, 'release report verdict');
  check(rep.sourceRevision === CERT_REV && rep.gitDirty === false, 'release report revision/clean');
  check(rep.counts.pass === 51 && rep.counts.fail === 0 && rep.counts.skipped === 0, 'release report counts');
  const logPath = path.join(runDir, 'godot.log');
  if (fs.existsSync(logPath)) {
    check(sha256(logPath).toUpperCase() === MASTER_SHA, 'recomputed release master log hash');
    tempChecked++;
  }
  for (const stage of ['ns25-architecture', 'ns25-export', 'ns25-desktop-ux', 'ns25-edit-cost', 'ns25-native-game', 'tile-texture-playtest']) {
    const srec = rep.stages.find((s) => s.name === stage);
    check(!!srec && srec.status === 'PASS', stage + ' PASS in report');
    const sp = path.join(runDir, stage, 'godot.log');
    if (fs.existsSync(sp)) {
      const text = fs.readFileSync(sp, 'utf8');
      check(/FAILURES: 0\s*$/.test(text), stage + ' FAILURES: 0');
      check(!/^FAIL:/m.test(text), stage + ' no FAIL lines');
      tempChecked++;
    }
  }
  if (tempChecked) {
    const es = path.join(runDir, 'ns25-native-game', 'ns25-native-game-results.json');
    if (fs.existsSync(es)) {
      const ev = JSON.parse(fs.readFileSync(es, 'utf8').replace(/^\uFEFF/, ''));
      check(ev.status === 'PASS', 'native game results PASS');
      tempChecked++;
    }
  }
}

console.log('FINAL_STATE_OK cert=' + CERT_REV_SHORT + ' artifact=' + ARTIFACT_REV
  + ' release=' + RUN_ID + ' pass=51 fail=0 skipped=0 tempChecks=' + tempChecked
  + ' docsDelta=' + delta.length);
