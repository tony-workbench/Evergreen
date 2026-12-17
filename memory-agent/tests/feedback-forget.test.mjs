// Forgetting feedback and preferences: what goes, and that a replayed id brings nothing back.
/** @import { StoreFact, StoreSource } from '../src/types.mjs' */
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import crypto from 'node:crypto';
import path from 'node:path';
import {
  MemoryUnavailableError,
  changePreference,
  forget,
  forgetRecommendation,
  memoryIndex,
  factLines,
  F,
  S,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { DERIVE } from '../src/store/memory-store.mjs';
import { NOW, R, U } from './store-helpers.mjs';
import {
  mk,
  later,
  tap,
  all,
  snapshot,
  flaky,
  changeScenario,
  assertLintedAndSourced,
  changeAt,
  base,
  outcome,
} from './helpers/feedback.mjs';

test('forget a standing preference deletes every fact and source about it in feedback, preferences and history', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  tap(s, R(3), 'too_early', later);
  tap(s, R(4), 'too_early', later); // a new standing entry after the change
  tap(s, R(201), 'too_long'); // unrelated, must survive
  assert.ok(factLines(s.view(PREFS_FILE)).some((l) => l.startsWith('- Declined 2 suggestions as too early')));
  assert.equal(forget(s, PREFS_FILE, 'Declined 2 suggestions as too early'), true);
  const text = all(s);
  assert.ok(!/too early|too_early/.test(text), text);
  assert.ok(!/recommendation[: ]r[1-4]/.test(text));
  assert.equal(s.view(HISTORY_FILE), null);
  assert.ok(!/too early/.test(memoryIndex(s)));
  assert.ok(s.view(FEEDBACK_FILE).includes(`too long (recommendation ${R(201)})`)); // unrelated tap kept
  // forgotten facts cannot regenerate from old feedback; only new taps count
  assert.equal(tap(s, R(5)).promoted, null);
  assert.equal(s.view(PREFS_FILE), null);
  assert.equal(tap(s, R(6)).promoted, 'Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)');
});

test('forget through a history entry also removes the preference and the taps', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  tap(s, R(3));
  tap(s, R(4));
  assert.equal(forget(s, HISTORY_FILE, 'Recorded 2 declines as too early'), true);
  assert.ok(!/too early|too_early|r[1-4]\b/.test(all(s)));
  assert.deepEqual(s.paths(), []);
});

test('forgetting one tap removes it with its source and recounts the standing entry', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3));
  assert.equal(forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(2)})`), true);
  assert.ok(!all(s).includes(R(2)));
  assert.ok(factLines(s.view(PREFS_FILE))[0].startsWith('- Declined 2 suggestions'));
  assert.equal(forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(3)})`), true);
  assert.equal(s.view(PREFS_FILE), null); // below two taps, no standing entry
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 1);
});

test('forget of a missing fact or file fails without writing', (t) => {
  const s = mk(t);
  assert.equal(forget(s, PREFS_FILE, 'x 1'), false);
  tap(s, R(1));
  tap(s, R(2));
  const before = all(s);
  assert.equal(forget(s, PREFS_FILE, 'Not there 1'), false);
  assert.equal(forget(s, PREFS_FILE, ''), false);
  assert.equal(all(s), before);
});

test('forget fails and can be retried when a write fails part way', (t) => {
  let bad = false;
  const s = mk(t, U(1), { writeFile: (p, x) => fs.writeFileSync(p, bad ? 'junk' : x) });
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(201), 'too_long');
  bad = true;
  assert.equal(forget(s, PREFS_FILE, 'Declined 2 suggestions'), false);
  assert.ok(s.view(PREFS_FILE).includes('Declined 2 suggestions'));
  bad = false;
  assert.equal(forget(s, PREFS_FILE, 'Declined 2 suggestions'), true);
  assert.ok(!/too early/.test(all(s)));
  assert.ok(s.view(FEEDBACK_FILE).includes(R(201)));
});

const sha = (x) => crypto.createHash('sha256').update(x).digest('hex');

test('forget a tap, then replay its id: nothing comes back', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(201), 'too_long');
  assert.equal(forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(1)})`), true);
  const r = tap(s, R(1));
  assert.equal(r.written, false);
  assert.equal(r.suppressed, true);
  assert.ok(!all(s).includes(`recommendation ${R(1)})`));
  assert.equal(s.view(PREFS_FILE), null);
});

test('forget a standing preference, then replay one id and then two ids: nothing comes back', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(201), 'too_long');
  assert.equal(forget(s, PREFS_FILE, 'Declined 2 suggestions as too early'), true);
  assert.equal(tap(s, R(1)).written, false);
  assert.equal(s.view(PREFS_FILE), null);
  assert.equal(tap(s, R(2)).written, false);
  assert.equal(s.view(PREFS_FILE), null);
  assert.ok(!/too early/.test(all(s)) && !/too early/.test(memoryIndex(s)));
  // a different id is a new tap and counts from zero
  assert.equal(tap(s, R(9)).promoted, null);
});

test('the suppression marker holds only sha256 hashes, never content, and is never indexed', (t) => {
  const s = mk(t);
  tap(s, R(77));
  tap(s, R(2));
  tap(s, R(201), 'too_long');
  forget(s, PREFS_FILE, 'Declined 2 suggestions as too early');
  const raw = fs.readFileSync(path.join(s.dir, 'forgotten.json'), 'utf8');
  assert.deepEqual(JSON.parse(raw), [sha(R(2)), sha(R(77)), sha(`forgotten:${R(2)}`), sha(`forgotten:${R(77)}`)].sort()); // each forgotten id: suppressed and marked forgotten
  assert.ok(!/early|rec_|run|Wed/.test(raw));
  assert.ok(!memoryIndex(s).includes('forgotten'));
  assert.ok(!s.paths().some((p) => p.includes('forgotten')));
});

test('forget is recoverable after a failure at any write', (t) => {
  const run = (s) => forget(s, PREFS_FILE, 'Declined 2 suggestions as too early');
  const clean = flaky(t);
  changeScenario(clean.s);
  clean.ctl.n = 0;
  assert.equal(run(clean.s), true);
  const total = clean.ctl.n;
  const want = snapshot(clean.s);
  for (let k = 1; k <= total; k++) {
    const { s, ctl } = flaky(t);
    changeScenario(s);
    ctl.n = 0;
    ctl.k = k;
    assert.equal(run(s), false, `k=${k}`);
    ctl.k = null;
    run(s); // finishes the journal (or runs the whole forget again)
    assert.deepEqual(snapshot(s), want, `k=${k}`);
    assert.ok(!/too early/.test(all(s)));
  }
});

test('forgetting a tap is recoverable after a failure at any write', (t) => {
  const run = (s) => forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(1)})`);
  const clean = flaky(t);
  changeScenario(clean.s);
  clean.ctl.n = 0;
  assert.equal(run(clean.s), true);
  const total = clean.ctl.n;
  const want = snapshot(clean.s);
  for (let k = 1; k <= total; k++) {
    const { s, ctl } = flaky(t);
    changeScenario(s);
    ctl.n = 0;
    ctl.k = k;
    assert.equal(run(s), false, `k=${k}`);
    ctl.k = null;
    run(s);
    assert.deepEqual(snapshot(s), want, `k=${k}`);
    assert.equal(tap(s, R(1)).written, false);
  }
});

// ---------- suppression at the single commit boundary ----------
test('a forgotten recommendation id cannot be written back through any public write method', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  assert.equal(forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(1)})`), true);
  const fact = F.tap({ recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: 'too_early' });
  const src = S.tap({ recId: R(1), reason: 'too_early', at: NOW });
  const doc = s.read(FEEDBACK_FILE);
  const before = snapshot(s);
  assert.equal(s.insert(FEEDBACK_FILE, fact, src), false);
  assert.match(s.lastError, /forgotten recommendation id/);
  assert.equal(s.replaceFacts(FEEDBACK_FILE, [...doc.facts, fact], [...doc.sources, src]), false);
  assert.equal(s.replaceFacts(FEEDBACK_FILE, doc.facts, [...doc.sources, src]), false); // the source alone
  assert.equal(s.strReplace(FEEDBACK_FILE, doc.facts[0].text, fact, src), false);
  assert.deepEqual(snapshot(s), before);
  assert.ok(!all(s).includes(R(1)));
  // after the last tap is gone the file does not exist, and create is refused too
  forget(s, FEEDBACK_FILE, 'Declined 1 run suggested for Wed 07:00 as too early');
  forget(s, FEEDBACK_FILE, 'Declined 1 run suggested for Wed 07:00 as too long');
  assert.equal(s.view(FEEDBACK_FILE), null);
  assert.equal(s.create(FEEDBACK_FILE, [fact], [src]), false);
  assert.equal(s.view(FEEDBACK_FILE), null);
  // ids moved to history by a change are covered too
  tap(s, R(11));
  tap(s, R(12));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  const t11 = F.tap({ recId: R(11), activity: 'run', weekday: 3, hour: 7, reason: 'too_early' });
  assert.equal(s.create(FEEDBACK_FILE, [t11], [S.tap({ recId: R(11), reason: 'too_early', at: NOW })]), false);
});

test('forget a recommendation inside a history entry: the count goes down, the entry goes at zero, the ids stay suppressed', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  assert.equal(changeAt(s), true);
  assert.deepEqual(factLines(s.view(HISTORY_FILE)), [
    '- Recorded 2 declines as too early; changed on 2026-11-18T12:00:00.000Z (reason given: other)',
  ]);
  assert.ok(s.view(HISTORY_FILE).includes(`ids=${R(1)},${R(2)}`)); // the source lists what the entry aggregated
  assert.deepEqual(factLines(s.view(PREFS_FILE)), [
    '- At the change on 2026-11-18T12:00:00.000Z: 2 declines as too early moved to history; new count starts at 0',
  ]);
  assert.equal(forgetRecommendation(s, R(1)), true);
  assert.deepEqual(factLines(s.view(HISTORY_FILE)), [
    '- Recorded 1 declines as too early; changed on 2026-11-18T12:00:00.000Z (reason given: other)',
  ]);
  // the change fact is recomputed with it (same journaled op): it no longer claims two were moved
  assert.deepEqual(factLines(s.view(PREFS_FILE)), [
    '- At the change on 2026-11-18T12:00:00.000Z: 1 declines as too early moved to history; new count starts at 0',
  ]);
  assert.ok(!all(s).includes(R(1)));
  assert.ok(s.view(HISTORY_FILE).includes(`ids=${R(2)}\n`));
  assert.equal(tap(s, R(1), 'too_early', later).written, false); // replaying it is ignored
  assert.equal(tap(s, R(1), 'too_early', later).suppressed, true);
  assertLintedAndSourced(s);
  assert.equal(forgetRecommendation(s, R(2)), true);
  assert.equal(s.view(HISTORY_FILE), null); // zero left: the entry and its source are gone
  assert.ok(!all(s).includes(R(2)));
  assert.equal(tap(s, R(2), 'too_early', later).written, false);
  assert.equal(s.view(PREFS_FILE), null); // zero moved: the change fact is gone too, nothing says two were moved
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(s.dir, 'forgotten.json'), 'utf8')).length, 4); // both ids still suppressed, and marked forgotten
  assert.equal(forgetRecommendation(s, R(2)), false); // nothing left to forget
  assert.equal(forgetRecommendation(s, R(3)), true); // an ordinary decline still works
  assertLintedAndSourced(s);
});

test('a history source must list exactly the declines its entry counts', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changeAt(s);
  const f = path.join(s.dir, 'history/preferences.md');
  const good = fs.readFileSync(f, 'utf8');
  const line = good.split('\n').find((l) => l.startsWith('- [H-too_early]'));
  /** @type {Record<string, [string, RegExp]>} */
  const shapes = {
    'one id listed, two counted': [good.replace(line, line.replace(`,${R(2)}`, '')), /different number/],
    'three ids listed': [good.replace(line, `${line},${R(3)}`), /different number/],
    'ids not sorted': [good.replace(line, line.replace(`${R(1)},${R(2)}`, `${R(2)},${R(1)}`)), /constructor/],
    'an id twice': [good.replace(line, line.replace(`${R(1)},${R(2)}`, `${R(1)},${R(1)}`)), /constructor/],
    'a bad id': [good.replace(line, line.replace(R(2), 'heart_rate_180')), /constructor|history source/],
    'no ids at all': [good.replace(line, line.replace(/; ids=.*/, '')), /constructor|history source/],
    'no source': [good.replace(`${line}\n`, ''), /no source listing/],
    'a source for no entry': [`${good}${line.replace('2026-11-18', '2026-11-19')}\n`, /no entry/],
  };
  for (const [name, [text, why]] of Object.entries(shapes)) {
    fs.writeFileSync(f, text);
    assert.throws(
      () => s.view(HISTORY_FILE),
      (e) => e instanceof MemoryUnavailableError && why.test(e.message),
      name,
    );
  }
  fs.writeFileSync(f, good);
  assert.ok(s.view(HISTORY_FILE));
});

test('forgetting a recommendation inside history survives a stop at any write', (t) => {
  const setup = (s) => {
    tap(s, R(1));
    tap(s, R(2));
    tap(s, R(3));
    changeAt(s);
  };
  const clean = flaky(t);
  setup(clean.s);
  clean.ctl.n = 0;
  assert.equal(forgetRecommendation(clean.s, R(1)), true);
  const total = clean.ctl.n;
  const want = snapshot(clean.s);
  assert.ok(total >= 1); // the id is already suppressed, so the history rewrite is the one write
  for (let k = 1; k <= total; k++) {
    const { s, ctl } = flaky(t);
    setup(s);
    ctl.n = 0;
    ctl.k = k;
    assert.equal(forgetRecommendation(s, R(1)), false, `k=${k}`);
    ctl.k = null;
    assert.equal(forgetRecommendation(s, R(1)), true, `retry k=${k}`);
    assert.deepEqual(snapshot(s), want, `k=${k}`);
    assert.ok(!all(s).includes(R(1)));
  }
});

test('a forgotten id cannot be written back inside a fold or history source; a moved id is still listed there', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 45; i++) outcome(s, i);
  assert.equal(forgetRecommendation(s, R(3)), true); // a folded accept
  const doc = s.read(FEEDBACK_FILE);
  const fold = doc.sources.find((x) => x.text.startsWith('[E-accept]'));
  const at = new Date(base + 3 * 60000);
  /** @returns {[StoreFact, StoreSource]} */
  const withBack = () => {
    const rows = [
      ...fold.text
        .match(/ids=(\S+)/)[1]
        .split(',')
        .map((x) => ({ id: x.split('@')[0], at: Date.parse(x.split('@')[1]) })),
      { id: R(3), at: at.getTime() },
    ];
    return [F.earlier({ action: 'accepted', count: rows.length }), S.earlier({ code: 'accept', ids: rows, at })];
  };
  const [bf, bs] = withBack();
  const others = doc.facts.filter((f) => f.key !== 'earlier:accept');
  const otherSources = doc.sources.filter((x) => !x.text.startsWith('[E-accept]'));
  assert.equal(s.replaceFacts(FEEDBACK_FILE, [...others, bf], [...otherSources, bs]), false);
  assert.match(s.lastError, /forgotten recommendation id in a fold or history source/);
  assert.ok(!s.view(FEEDBACK_FILE).includes(R(3)));
  // a fresh file with the same source is refused too
  const u = mk(t, U(2));
  for (let i = 1; i <= 45; i++) outcome(u, i);
  forgetRecommendation(u, R(3));
  assert.equal(
    u.create(
      'history',
      [F.history({ reason: 'too_early', count: 1, at: '2026-11-18T12:00:00.000Z', why: 'other' })],
      [S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [R(3)], at: NOW })],
    ),
    false,
  );
  // history sources: an id moved by a change is suppressed but not forgotten, so it is listed; once forgotten it cannot come back
  const h = mk(t, U(3));
  tap(h, R(1));
  tap(h, R(2));
  assert.equal(changeAt(h), true);
  assert.ok(h.view(HISTORY_FILE).includes(`ids=${R(1)},${R(2)}`)); // moved ids are listed
  assert.equal(forgetRecommendation(h, R(1)), true);
  const e = h.read(HISTORY_FILE);
  /** @type {[StoreFact, StoreSource]} */
  const back = [
    F.history({ reason: 'too_early', count: 2, at: '2026-11-18T12:00:00.000Z', why: 'other' }),
    S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [R(1), R(2)], at: NOW }),
  ];
  assert.equal(
    h[DERIVE](() => h.replaceFacts(HISTORY_FILE, [back[0]], [back[1]])),
    false,
  ); // even the store's own path refuses it
  assert.match(h.lastError, /forgotten recommendation id in a fold or history source/);
  assert.equal(e.facts.length, 1);
  assert.ok(!h.view(HISTORY_FILE).includes(R(1)));
});
