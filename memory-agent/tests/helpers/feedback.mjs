// What the feedback tests share: a store in a temporary folder, taps, times and the checks on stored lines.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  FILE_KINDS,
  recordFeedback,
  changePreference,
  memoryIndex,
  factLines,
  classifyFact,
  classifySource,
  parseTap,
  REASONS,
} from '../../src/store/index.mjs';
import { MemoryStore, tempRoot, cleanup, NOW, R, U } from '../store-helpers.mjs';

export const mk = (t, user = U(1), opts) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  return new MemoryStore(root, user, opts);
};
// Declines observed after a change must be later than the change (the change is a boundary in time).
export const LATER = new Date('2026-11-19T12:00:00Z');
export const later = { now: LATER };
// weekday 3 = Wed, 5 = Fri
export const tap = (s, recId, reason = 'too_early', o = {}) =>
  recordFeedback(s, { action: 'declined', recId, activity: 'run', weekday: 3, hour: 7, reason, now: NOW, ...o });
export const all = (s) =>
  s
    .paths()
    .map((p) => s.viewPath(p))
    .join('\n');
export const BANNED = /\b(should|try|rest|great|a lot|too much|will|improve|advice|must|need to|recommend)\b/i;
export const reasonIn = (line) => Object.keys(REASONS).find((k) => new RegExp(`\\bas ${REASONS[k]}\\b`).test(line));
export function sourceIdFor(fact) {
  const kind = classifyFact(fact);
  if (kind === 'tap') return `S${parseTap(fact).recId}`;
  if (kind === 'earlier') return `E-${/accepts$/.test(fact) ? 'accept' : /no reason given$/.test(fact) ? 'none' : reasonIn(fact)}`;
  if (kind === 'accept' || kind === 'decline') return `S${/\(recommendation (rec_[0-9a-f]+)[,)]/.exec(fact)[1]}`;
  if (kind === 'standing') return `P-${reasonIn(fact)}`;
  if (kind === 'change') return `C-${reasonIn(fact)}`;
  if (kind === 'history') return `H-${reasonIn(fact)}`;
  return 'S-roll';
}
/** Every fact line is a template line with no advice words and has a matching source line. */
export const PATHS = Object.values(FILE_KINDS)
  .map((k) => k.path.replace(/[./]/g, '\\$&'))
  .join('|');
export const INDEX_LINE = new RegExp(
  `^(?:## (?:${PATHS}) \\(\\d+ facts\\)|## Other memory files \\(\\d+ files\\)|- (?:${PATHS}): \\d+ facts|- (?:${PATHS}): \\d+ earlier daily lines not shown)$`,
);
/** Every line memoryIndex prints is a header or count line with a number, or a templated fact; no advice words. */
export function assertIndexLines(s) {
  const out = memoryIndex(s);
  for (const line of out.split('\n')) {
    const ok = INDEX_LINE.test(line) || (line.startsWith('- ') && classifyFact(line.slice(2)));
    assert.ok(ok, `index line not allowed: ${line}`);
    assert.match(line, /\d/, line);
    if (line.startsWith('- ') && classifyFact(line.slice(2))) assert.ok(measure(line.slice(2)), `no measurement in: ${line}`);
    assert.ok(!BANNED.test(line), line);
  }
  return out;
}
export function assertLintedAndSourced(s) {
  if (s.paths().length) assertIndexLines(s);
  for (const p of s.paths()) {
    const text = s.viewPath(p);
    const sources = text.split('## Sources\n')[1].split('\n').filter(Boolean);
    for (const l of factLines(text)) {
      const f = l.slice(2);
      assert.ok(classifyFact(f), `${p}: ${f}`);
      assert.ok(!BANNED.test(f), `${p}: ${f}`);
      assert.ok(
        sources.some((x) => x.startsWith(`- [${sourceIdFor(f)}] `)),
        `no source for ${p}: ${f}`,
      );
    }
    for (const x of sources) assert.ok(classifySource(x.slice(2)), `${p}: ${x}`);
  }
}
export const snapshot = (s) => {
  const out = {};
  for (const n of fs.readdirSync(s.dir, { recursive: true, encoding: 'utf8' })) {
    const f = path.join(s.dir, n);
    if (fs.statSync(f).isFile()) out[n] = fs.readFileSync(f, 'utf8');
  }
  return out;
};
/** A store whose writer counts writes and can go down from the k-th write on. */
export function flaky(t) {
  const ctl = { n: 0, k: null };
  const s = mk(t, U(1), {
    writeFile: (p, x) => {
      ctl.n++;
      if (ctl.k !== null && ctl.n >= ctl.k) throw new Error('down');
      fs.writeFileSync(p, x);
    },
    remove: (p) => {
      // deletions are steps too
      ctl.n++;
      if (ctl.k !== null && ctl.n >= ctl.k) throw new Error('down');
      fs.rmSync(p, { force: true });
    },
  });
  return { s, ctl };
}
export function changeScenario(s) {
  tap(s, R(1));
  tap(s, R(2), 'too_early', { weekday: 5, hour: 6 });
  tap(s, R(201), 'too_long');
}
export const changeOp = (s) => changePreference(s, { reason: 'too_early', why: 'schedule_change', now: NOW });
// ---------- the measurement of each template: a count, minutes or an average, never a date, id or time ----------
export const sanitize = (t) =>
  t
    .replace(/\d{4}-\d{2}-\d{2}/g, 'DATE')
    .replace(/rec_[0-9a-f]+/g, 'ID')
    .replace(/\b\d\d:00\b/g, 'TIME')
    .replace(/latest \d/, 'latest');
export const MEASURE = {
  tap: [/^Declined (\d+) [a-z]+ suggested/, /(?<=^Declined )\d+ /],
  earlier: [/^Earlier: (\d+) /, /(?<=^Earlier: )\d+ /],
  decline: [/^Declined (\d+) [a-z]+ suggested/, /(?<=^Declined )\d+ /],
  accept: [/^Accepted (\d+) [a-z]+ suggested/, /(?<=^Accepted )\d+ /],
  standing: [/^Declined (\d+) suggestions/, /(?<=^Declined )\d+ (?=suggestions)/],
  history: [/^Recorded (\d+) declines/, /(?<=^Recorded )\d+ /],
  change: [/: (\d+) declines as/, /(?<=: )\d+ (?=declines)/],
  daily: [/(\d+) min/, / \d+ min/g],
  weekly: [/(\d+) workouts, (\d+) min/, /\d+ workouts, \d+ min/],
  profile: [/: (\d+(?:\.\d+)?) workouts per week/, /\d+(?:\.\d+)? (?=workouts per week)/],
  mix: [/by type: (?:[A-Za-z ]+ \d+)/, / \d+(?=,| \()/g],
  coverage: [/(\d+) of the (\d+) days/, /\d+ of the \d+ /],
  thin: [/Days of data: (\d+)/, /(?<=Days of data: )\d+ /],
};
/** The numeric measurement of a stored sentence, or null. Digits in dates, ids and times never count. */
export function measure(text) {
  const kind = classifyFact(text) ?? Object.keys(MEASURE).find((k) => MEASURE[k][0].test(sanitize(text)));
  return kind && MEASURE[kind][0].exec(sanitize(text))?.[0] ? kind : null;
}
// ---------- accepted and declined recommendations ----------
export const acc = (s, recId, o = {}) =>
  recordFeedback(s, { action: 'accepted', recId, activity: 'run', weekday: 3, hour: 7, now: NOW, ...o });
// ---------- a decline without a reason (one tap on the watch) ----------
export const dec = (s, recId, o = {}) =>
  recordFeedback(s, { action: 'declined', recId, activity: 'run', weekday: 3, hour: 7, now: NOW, ...o });
// ---------- forgetting a recommendation that a change already moved into a history entry ----------
export const changeAt = (s, o = {}) => changePreference(s, { reason: 'too_early', why: 'other', now: NOW, ...o });
// ---------- bounded feedback: the latest 30 outcomes stay, older ones fold into counts ----------
export const base = Date.parse('2026-11-01T00:00:00Z');
export const minute = (i) => ({ now: new Date(base + i * 60000) });
/** Outcome i: an accept when i % 3 === 0, a decline without a reason when i % 3 === 1, a decline as too early otherwise. */
export const outcome = (s, i) =>
  i % 3 === 0
    ? acc(s, R(i), minute(i))
    : i % 3 === 1
      ? dec(s, R(i), minute(i))
      : tap(s, R(i), 'too_early', { hour: 5 + (i % 10), ...minute(i) });
