#!/usr/bin/env node
// Deterministic read-only final-state oracle for Night Hunt 7/10 (The stranger's eyes).
// Run from anywhere: node docs/verify_nh7_final_state.mjs
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const rel = (p) => path.join(root, p);
const sha256 = (p) => crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
const readText = (p) => fs.readFileSync(rel(p), 'utf8').replace(/^\uFEFF/, '');
const readJson = (p) => JSON.parse(readText(p));
let checks = 0;
function check(cond, msg) {
  if (!cond) { console.error('NH7_FINAL_STATE_FAIL: ' + msg); process.exit(1); }
  checks++;
  console.log('PASS ' + msg);
}

const quality = readJson('docs/nh7_quality_evidence.json');
check(quality.schema === 'bzmap.nh7-quality-evidence/1', 'quality evidence schema');
for (const key of ['root_cause_research', 'alternative_evaluation', 'implementation', 'behavioral_verification', 'refinement']) {
  check(typeof quality[key] === 'string' && quality[key].length > 200, 'quality evidence ' + key);
  check(quality.quality_obligations && quality.quality_obligations[key] === true, 'quality obligation flag ' + key);
}
check(Array.isArray(quality.evidence_index) && quality.evidence_index.length >= 24, 'evidence index has >= 24 entries');
for (const entry of quality.evidence_index) {
  check(fs.existsSync(rel(entry.path)), 'evidence file present: ' + entry.path);
  if (entry.sha256) check(sha256(rel(entry.path)) === entry.sha256, 'evidence hash: ' + entry.path);
}
check(readText('docs/NH7_QUALITY_EVIDENCE.md').includes('narrow-prefix.log'), 'readable quality report present');

const nr = quality.narrow_reproduction;
check(nr.prefix_run.exit_code === 1 && nr.prefix_run.failures === 6, 'narrow prefix 6 failures');
check(nr.fixed_run.exit_code === 0 && nr.fixed_run.failures === 0, 'narrow fixed 0 failures');
const single = nr.single_defect_reproduction;
check(single.prefix_run.exit_code === 1 && readText(single.prefix_run.log).includes('DOMAIN=terrain_material'), 'single-defect prefix terrain_material');
check(single.fixed_run.exit_code === 0 && readText(single.fixed_run.log).includes('DOMAIN=terrain_height'), 'single-defect fixed terrain_height');
check(readText(nr.prefix_run.log).includes('FAILURES: 6'), 'narrow prefix log records FAILURES: 6');
check(readText(nr.fixed_run.log).includes('FAILURES: 0'), 'narrow fixed log records FAILURES: 0');

const seLog = readText('docs/acceptance-evidence/nh7-quality/stranger-eyes.log');
check((seLog.match(/^PASS /gm) || []).length === 50 && /FAILURES: 0\s*$/m.test(seLog), 'stranger-eyes 50 PASS / FAILURES: 0');
const iaLog = readText('docs/acceptance-evidence/nh7-quality/interaction-audit.log');
check(iaLog.includes('AUDIT COMPLETE shots=19 failures=0') && /FAILURES: 0\s*$/m.test(iaLog), 'interaction-audit 19 scenarios / FAILURES: 0');
const terrainLog = readText('docs/acceptance-evidence/nh7-quality/terrain.log');
check((terrainLog.match(/FAILURES: 0/g) || []).length >= 3 && terrainLog.includes('EXIT=0'), 'Test-Terrain three FAILURES: 0 and exit 0');
for (const [name, needle] of [
  ['workspace-dock.log', 'FAILURES: 0'], ['layer-history.log', 'FAILURES: 0'],
  ['ns24-node-graph-v2.log', 'FAILURES: 0'], ['node-studio-ux.log', 'FAILURES: 0'],
  ['node-onboarding.log', 'FAILURES: 0'], ['verdict.log', 'FAILURES: 0'],
  ['graphics.log', 'FAILURES: 0'], ['release-identity-fixtures.log', 'FAILURES: 0'],
]) {
  check(readText('docs/acceptance-evidence/nh7-quality/' + name).includes(needle), name + ' records FAILURES: 0');
}
check(readText('docs/acceptance-evidence/nh7-quality/disabled-controls-prefix.log').includes('missing=14'), 'disabled-controls prefix records missing=14');
check(readText('docs/acceptance-evidence/nh7-quality/disabled-controls-final.log').includes('missing=0'), 'disabled-controls final records missing=0');
check(readText('docs/acceptance-evidence/nh7-quality/layers-width-prefix.log').includes('min=(346.0'), 'layers-width prefix 346 px');
check(readText('docs/acceptance-evidence/nh7-quality/layers-width-final.log').includes('min=(122.0'), 'layers-width final panel min width');

const qeRoot = 'quality_evidence/';
for (const file of ['root_cause_research.md', 'alternative_evaluation.md', 'refinement.md', 'implementation.md', 'behavioral_verification.md']) {
  check(fs.existsSync(rel(qeRoot + file)) && fs.statSync(rel(qeRoot + file)).size > 500, 'quality artifact present: ' + qeRoot + file);
}
const refinementText = readText(qeRoot + 'refinement.md').toLowerCase();
const refineHits = ['refined', 'revised', 'strengthened', 'tightened', 'simplified', 'follow-up', 'second pass'].filter((w) => refinementText.includes(w));
check(refineHits.length >= 2, 'refinement artifact contains refinement keywords: ' + refineHits.join(','));

const head = execFileSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: root, encoding: 'utf8' }).trim();
check(head.startsWith('4954a00') || /^[0-9a-f]{7,}$/.test(head), 'git HEAD readable: ' + head);
for (const c of ['954f7c4', 'eb14f45', '4954a00', '51b9a45']) {
  let ok = true;
  try { execFileSync('git', ['cat-file', '-e', c + '^{commit}'], { cwd: root, stdio: 'ignore' }); } catch { ok = false; }
  check(ok, 'commit exists: ' + c);
}
const status = execFileSync('git', ['status', '--porcelain'], { cwd: root, encoding: 'utf8' }).trim().split(/\r?\n/).filter(Boolean);
check(status.length === 1 && status[0] === ' M NIGHT_HUNT.md', 'working tree has only uncommitted M NIGHT_HUNT.md: ' + JSON.stringify(status));
const night = readText('NIGHT_HUNT.md');
check(night.includes('Night Hunt 7/10') && night.includes('narrow-single-fixed.log') && night.includes('### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED'), 'night log has Stage 7 section');
check(night.includes('No windowed screenshot was taken this pass'), 'night log records deferred windowed verification');
check(fs.existsSync(rel('app/tests/stranger_eyes.gd')), 'stranger_eyes test exists');
check(readText('app/tests/stranger_eyes.gd').includes('Node Graph workspace at font 24'), 'stranger_eyes covers Node Graph font-24 layout');

console.log('NH7_FINAL_STATE_OK checks=' + checks + ' head=' + head + ' evidence=' + quality.evidence_index.length
  + ' narrow=6->0 single=1->0 stranger_eyes=50PASS terrain=3xFAILURES0');
