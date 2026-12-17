// The guarded executor: a model proposes one operation per slot (ADD, NOOP, MERGE, SUPERSEDE, REVIEW); `applyDaily` checks
// each proposal and either drops it with a code, turns it into a REVIEW with a code, or executes it. `checkDaily` runs the
// same checks on a copy, so the host can send what would be refused back to the model before anything is applied.
//
// The confidence and the decision to ask the person come from the evidence (days of support, weeks seen), never from the model.
// Nothing the model writes is trusted: the row data comes from the evidence, and every number in a statement must be in the
// cited evidence.
import { lintWords } from '../facts/index.mjs';
import {
  CANDIDATE,
  SAVED,
  REJECTED,
  SUPERSEDED,
  INACTIVE,
  OPEN,
  OPS,
  GROUPS,
  KINDS,
  SLOT_RE,
  groupOf,
  MAX_PROPOSALS,
  MAX_STATEMENT,
  MIN_CONFIDENCE,
  STRONG_DAYS,
  ADD_DAYS,
  SLOT_WEEKS,
  EXPIRE_DAYS,
  EVIDENCE_KEPT,
  VERSIONS_KEPT,
  SUPERSEDED_KEPT,
  CODE_TEXT,
  ERROR_TEXT,
  fail,
} from './schema.mjs';
import { PLACE_KIND, PLACE_STATEMENT } from './place.mjs';
import { allowedNumbers, numbersNotIn, addDays, isDay } from './evidence.mjs';
import { current, norm, inSlot, usableIn, candidateIn, byId, log, move, closeReviews, removeMemories } from './state.mjs';
import { dayEvidence, hashOf, shown, supportDays, neighborsFor } from './day-evidence.mjs';
import { reviewQueue } from './person.mjs';

/**
 * @import { AgentState, Applied, CheckRefusal, DailyApplied, DailyChecked, EvidenceItem, EvidenceSlot, Failure, Group, Kind, Memory, Moment,
 *   Op, Proposal, ProposalAnswer, Refusal, Result, RowData, State } from '../types.mjs'
 */
/** @typedef {Proposal & { confidence: number }} Rated a proposal with code's own confidence */
/**
 * One day's run: the day's evidence by id, the memories the model was shown, and what it did so far.
 * @typedef {{ state: AgentState, ctx: Moment, evidence: Record<string, EvidenceItem>, neighbors: Set<string>, seen: Set<string>,
 *   applied: Applied[], rejected: Refusal[], asked: string[] }} Run
 */
/** @typedef {{ usable: Memory | null, candidate: Memory | null, target: Memory | null }} Aim the memories a proposal acts on */
/** @typedef {Aim & { group: Group, support: EvidenceSlot }} Checked */
/** @typedef {{ p: Rated, op: Op, guard: string | null }} Guarded */

const REFS_KEPT = 40;
const REVIEW_ID_DIGITS = 4; // rev_0001
const MIN_STATEMENT = 8; // characters
const MAX_CITED = 6;

const isObj = (x) => x !== null && typeof x === 'object' && !Array.isArray(x);
function shapeOk(p) {
  if (!isObj(p) || !OPS.includes(p.op) || typeof p.slot !== 'string' || !KINDS.includes(p.kind)) return false;
  if (
    typeof p.statement !== 'string' ||
    p.statement.length < MIN_STATEMENT ||
    p.statement.length > MAX_STATEMENT ||
    /[|\r\n]/.test(p.statement)
  )
    return false;
  if (
    !Array.isArray(p.evidenceIds) ||
    p.evidenceIds.length < 1 ||
    p.evidenceIds.length > MAX_CITED ||
    !p.evidenceIds.every((x) => typeof x === 'string')
  )
    return false;
  if (p.targetMemoryId !== undefined && p.targetMemoryId !== null && typeof p.targetMemoryId !== 'string') return false;
  if (p.op === 'ADD' && typeof p.targetMemoryId === 'string') return false;
  if (p.numbers !== undefined && !(isObj(p.numbers) && Object.values(p.numbers).every((v) => typeof v === 'number' && Number.isFinite(v))))
    return false;
  return true;
}

/**
 * How sure the memory is, from the evidence alone: a usual slot by the share of weeks it was seen in, gear and goal 1
 * (the person told the app), anything else 0.5 on its first day of support, 0.75 on the second and 1 from the third.
 * A confidence the model sends is ignored.
 * @param {Kind} kind
 * @param {RowData} data
 * @param {number} days
 * @returns {number}
 */
export function confidenceOf(kind, data, days) {
  if (kind === 'usual_slot') return Math.round((data.weeksSeen / data.weeksTotal) * 100) / 100;
  if (kind === 'gear' || kind === 'goal') return 1;
  return Math.max(0, Math.min(1, 0.25 + 0.25 * days));
}

function newMemory(state, p, support, st, ctx, supersedes = null) {
  state.seq += 1;
  const m = {
    id: `mem_${String(state.seq).padStart(4, '0')}`,
    slot: p.slot,
    kind: p.kind,
    state: st,
    since: ctx.day,
    updated: ctx.day,
    supersedes,
    supersededBy: null,
    versions: [
      {
        n: 1,
        statement: p.statement,
        data: support.data,
        confidence: p.confidence,
        day: ctx.day,
        evidence: [{ day: ctx.day, ids: [...p.evidenceIds] }],
      },
    ],
  };
  state.memories.push(m);
  return m;
}
function addRef(m, p, ctx) {
  const v = current(m);
  v.evidence = [...v.evidence.filter((r) => r.day !== ctx.day), { day: ctx.day, ids: [...p.evidenceIds] }].slice(-REFS_KEPT);
  if (ctx.day > m.updated) m.updated = ctx.day;
}
function newVersion(m, p, support, ctx) {
  m.versions.push({
    n: current(m).n + 1,
    statement: p.statement,
    data: support.data,
    confidence: p.confidence,
    day: ctx.day,
    evidence: [{ day: ctx.day, ids: [...p.evidenceIds] }],
  });
  if (m.versions.length > VERSIONS_KEPT) m.versions.splice(0, m.versions.length - VERSIONS_KEPT);
  if (ctx.day > m.updated) m.updated = ctx.day;
}

// Without evidence for 35 days a memory is no longer used; superseded memories beyond the latest 3 of a slot are dropped.
function sweep(state, ctx) {
  const limit = addDays(ctx.day, -EXPIRE_DAYS);
  for (const m of state.memories) {
    if (OPEN.includes(m.state) && m.updated < limit && move(state, m, INACTIVE, 'system', ctx, 'EXPIRE')) closeReviews(state, m.id);
  }
  const old = new Map();
  for (const m of state.memories) if (m.state === SUPERSEDED) old.set(m.slot, [...(old.get(m.slot) ?? []), m.id]);
  const drop = new Set([...old.values()].flatMap((ids) => ids.slice(0, Math.max(0, ids.length - SUPERSEDED_KEPT))));
  if (drop.size > 0) removeMemories(state, drop);
}

/**
 * The evidence of a day contradicts the memory in a slot (a gym workout under "you train at home"): every open memory
 * there becomes inactive at once, as an expired one does, and its question is closed. A later day's evidence can ADD it again.
 * @param {AgentState} state
 * @param {string} slot
 * @param {Moment} ctx
 * @returns {boolean}
 */
export function retireSlot(state, slot, ctx) {
  let any = false;
  for (const m of inSlot(state, slot))
    if (OPEN.includes(m.state) && move(state, m, INACTIVE, 'system', ctx, 'RETIRE')) {
      closeReviews(state, m.id);
      any = true;
    }
  return any;
}

/** @param {ProposalAnswer | Proposal[]} answer @returns {Proposal[] | null} */
const listOf = (answer) => {
  const list = Array.isArray(answer) ? answer : isObj(answer) ? answer.proposals : null;
  return Array.isArray(list) ? list : null;
};

/**
 * Apply the model's proposals for one day. `guard` in an applied entry is the code that turned the proposal into a REVIEW.
 * Each (day, evidence) pair is applied once. An answer with more proposals than allowed is refused whole and changes nothing.
 * @param {AgentState} state
 * @param {{ day: string, proposals: ProposalAnswer | Proposal[], at: string, sha256: (text: string) => string }} answer
 * @returns {Result<DailyApplied>}
 */
export function applyDaily(state, { day, proposals, at, sha256 }) {
  if (state.off) return fail('memory_off');
  if (!isDay(day)) return fail('bad_arguments');
  const all = dayEvidence(state, day);
  if (all === null) return fail('no_evidence');
  const hash = hashOf(all, sha256);
  if (state.processed[day] === hash) return { ok: true, day, alreadyDone: true, applied: [], rejected: [], review: [] };
  const list = listOf(proposals);
  if (list === null) return fail('bad_proposals');
  if (list.length > MAX_PROPOSALS) return fail('too_many_proposals');
  const run = startRun(state, { day, at }, all);
  list.forEach((p, index) => applyProposal(run, p, index));
  state.processed[day] = hash;
  for (const d of Object.keys(state.processed)) if (d <= addDays(day, -EVIDENCE_KEPT)) delete state.processed[d];
  return {
    ok: true,
    day,
    alreadyDone: false,
    applied: run.applied,
    rejected: run.rejected,
    review: reviewQueue(state).filter((r) => run.asked.includes(r.memoryId)),
  };
}

/**
 * What applyDaily would refuse, without changing anything: it runs on a copy. `fix` is one line to send back to the model. A
 * problem with the whole answer is one entry with no index.
 * @param {AgentState} state
 * @param {{ day: string, proposals: ProposalAnswer | Proposal[], at: string, sha256: (text: string) => string }} answer
 * @returns {Result<DailyChecked>}
 */
export function checkDaily(state, answer) {
  const list = listOf(answer.proposals);
  const r = applyDaily(JSON.parse(JSON.stringify(state)), answer);
  if (!r.ok) {
    const { code, text } = r.error;
    if (!WHOLE_ANSWER.includes(code)) return { ok: false, error: r.error };
    return { ok: true, day: answer.day, alreadyDone: false, rejected: [{ index: null, slot: null, code, text, fix: WHOLE_FIX[code] }] };
  }
  const shownIds = new Set((dayEvidence(state, answer.day) ?? []).map((i) => i.id));
  return { ok: true, day: r.day, alreadyDone: r.alreadyDone, rejected: r.rejected.map((x) => withFix(x, list[x.index], shownIds)) };
}

const WHOLE_FIX = {
  bad_proposals: 'The answer must be a JSON object with a list called proposals.',
  too_many_proposals: `${ERROR_TEXT.too_many_proposals} Send at most ${MAX_PROPOSALS}, the ones a planner can use most.`,
};
const WHOLE_ANSWER = Object.keys(WHOLE_FIX);

/** @param {Refusal} refusal @param {Proposal} p @param {Set<string>} ids @returns {CheckRefusal} */
function withFix({ index, code, text }, p, ids) {
  const slot = slotNamed(p);
  const unknown =
    code === 'unknown_evidence'
      ? ` Unknown: ${p.evidenceIds
          .filter((id) => !ids.has(id))
          .map((id) => JSON.stringify(id))
          .join(', ')}.`
      : '';
  return { index, slot, code, text, fix: `Proposal ${index + 1}${slot ? ` (${slot})` : ''}: ${text}${unknown}` };
}

/** @param {AgentState} state @param {Moment} ctx @param {EvidenceItem[]} all @returns {Run} */
function startRun(state, ctx, all) {
  sweep(state, ctx);
  const evidence = Object.fromEntries(all.map((i) => [i.id, i]));
  const neighbors = new Set(neighborsFor(state, shown(state, all)).map((n) => n.memoryId));
  return { state, ctx, evidence, neighbors, seen: new Set(), applied: [], rejected: [], asked: [] };
}

// One proposal: dropped with a code, or executed (perhaps as a REVIEW) and recorded as applied.
function applyProposal(run, p, index) {
  const drop = slotDrop(run, p);
  if (drop) return dropProposal(run, p, { index, code: drop });
  const group = groupOf(p.slot);
  const cited = evidenceCheck(run, p, group);
  if (cited.drop) return dropProposal(run, p, { index, code: cited.drop });
  const aimed = targetCheck(run, p);
  if (aimed.drop) return dropProposal(run, p, { index, code: aimed.drop });
  const c = { group, support: cited.support, ...aimed };
  const g = guardOf(run, p, c);
  const m = execute(run, c, g);
  run.applied.push({ index, op: g.op, slot: m.slot, memoryId: m.id, version: current(m).n, ...(g.guard ? { guard: g.guard } : {}) });
}

// The slot a proposal names, when it is one that can be shown; the model's own text otherwise stays out.
const slotNamed = (p) => (isObj(p) && typeof p.slot === 'string' && SLOT_RE.test(p.slot) ? p.slot : null);

function dropProposal(run, p, { index, code }) {
  const { day, at } = run.ctx;
  run.rejected.push({ index, code, text: CODE_TEXT[code] });
  log(run.state, { day, at, actor: 'system', op: 'DROP', slot: slotNamed(p), code });
}

// The first checks: the proposal's shape and its slot. A drop code, or null.
function slotDrop(run, p) {
  if (!shapeOk(p)) return 'bad_shape';
  if (!SLOT_RE.test(p.slot)) return 'bad_slot';
  if (!GROUPS.includes(groupOf(p.slot))) return 'slot_family';
  if (run.seen.has(p.slot)) return 'duplicate_slot';
  run.seen.add(p.slot);
  if (run.state.stopped[p.slot]) return 'slot_stopped';
  return null;
}

// What the proposal cites: ids in the day's evidence, an item backing its slot and kind, numbers and words from it.
// { drop } or { support }: the slot entry of the item that backs it.
function evidenceCheck(run, p, group) {
  const cited = p.evidenceIds.map((id) => run.evidence[id]);
  if (cited.some((c) => c === undefined)) return { drop: 'unknown_evidence' };
  const supporting = cited.filter((c) => c.slots.some((s) => s.slot === p.slot));
  if (supporting.length === 0) return { drop: 'slot_not_supported' };
  const support = (supporting.find((c) => c.window !== 'day') ?? supporting[0]).slots.find((s) => s.slot === p.slot);
  if (support.kind !== p.kind) return { drop: 'kind_mismatch' };
  const drop = statementDrop(p, cited, group);
  if (drop) return { drop };
  if (group !== 'response' && supporting.every((c) => c.window === 'day')) return { drop: 'raw_reading' };
  if (inSlot(run.state, p.slot).some((m) => m.state === REJECTED && norm(current(m).statement) === norm(p.statement)))
    return { drop: 'rejected_before' };
  return { support };
}

function statementDrop(p, cited, group) {
  const allowed = allowedNumbers(cited);
  if (numbersNotIn(p.statement, allowed).length > 0 || Object.values(p.numbers ?? {}).some((v) => v < 0 || !allowed.numbers.has(String(v))))
    return 'number_not_in_evidence';
  // A goal may have no date, so its sentence may have no number; everything else the fact lint asks still holds.
  // Where the person trains has one fixed sentence, written by code (place.mjs); any other wording is dropped.
  if (
    p.kind === PLACE_KIND
      ? p.statement !== PLACE_STATEMENT
      : lintWords(p.statement).filter((x) => !(group === 'goal' && /number/.test(x))).length > 0
  )
    return 'not_a_fact';
  return null;
}

// The memory the proposal acts on: a target must be a neighbor the model was shown, in the slot, and still open.
// { drop } or { usable, candidate, target }.
function targetCheck(run, p) {
  const usable = usableIn(run.state, p.slot);
  const candidate = candidateIn(run.state, p.slot);
  let target = null;
  if (typeof p.targetMemoryId === 'string') {
    target = byId(run.state, p.targetMemoryId);
    if (!run.neighbors.has(p.targetMemoryId) || target === null || target.slot !== p.slot) return { drop: 'target_not_neighbor' };
    if (!OPEN.includes(target.state)) return { drop: 'target_not_open' };
  } else if (p.op === 'NOOP' || p.op === 'MERGE' || p.op === 'SUPERSEDE') return { drop: 'target_missing' };
  if (p.op === 'ADD' && (usable || candidate)) return { drop: 'slot_occupied' };
  return { usable, candidate, target };
}

// Guards that ask the person instead of writing: { p (with code's confidence), op, guard }; a guard makes the op a REVIEW.
function guardOf(run, proposal, c) {
  const days = supportDays(run.state, proposal.slot, run.ctx.day);
  const p = { ...proposal, confidence: confidenceOf(proposal.kind, c.support.data, days) }; // code's number, not the model's
  const strong = (need) => (p.kind === 'usual_slot' ? c.support.data.weeksSeen >= SLOT_WEEKS : days >= need[c.group]);
  let guard = null;
  if (p.op === 'ADD' || ((p.op === 'MERGE' || p.op === 'SUPERSEDE') && c.target.state !== CANDIDATE)) {
    if (p.confidence < MIN_CONFIDENCE) guard = 'low_confidence';
    else if (!strong(p.op === 'ADD' ? ADD_DAYS : STRONG_DAYS)) guard = 'weak_evidence';
    else if (p.op !== 'ADD' && c.target.updated > run.ctx.day) guard = 'older_evidence';
  }
  return { p, op: guard ? 'REVIEW' : p.op, guard };
}

// Carries out the op and returns the memory it wrote.
function execute(run, c, g) {
  const { op, p } = g;
  if (op === 'ADD') return addMemory(run, p, c.support);
  if (op === 'NOOP') return corroborate(run, p, c.target);
  if (op === 'MERGE' || (op === 'SUPERSEDE' && c.target.state === CANDIDATE)) return merge(run, p, c);
  if (op === 'SUPERSEDE') return supersede(run, p, c);
  return review(run, g, c);
}

function addMemory(run, p, support) {
  const m = newMemory(run.state, p, support, SAVED, run.ctx);
  log(run.state, {
    day: run.ctx.day,
    at: run.ctx.at,
    actor: 'system',
    op: 'ADD',
    memoryId: m.id,
    slot: m.slot,
    from: null,
    to: SAVED,
    version: 1,
  });
  return m;
}

function corroborate(run, p, m) {
  addRef(m, p, run.ctx);
  current(m).confidence = p.confidence;
  log(run.state, {
    day: run.ctx.day,
    at: run.ctx.at,
    actor: 'system',
    op: 'CORROBORATE',
    memoryId: m.id,
    slot: m.slot,
    from: m.state,
    to: m.state,
    version: current(m).n,
  });
  return m;
}

// The same memory, a new version; its state stays.
function merge(run, p, c) {
  const m = c.target;
  newVersion(m, p, c.support, run.ctx);
  log(run.state, {
    day: run.ctx.day,
    at: run.ctx.at,
    actor: 'system',
    op: 'MERGE',
    memoryId: m.id,
    slot: m.slot,
    from: m.state,
    to: m.state,
    version: current(m).n,
  });
  return m;
}

// A new saved memory in place of the target, even when the old one was confirmed: the person confirmed the old wording.
function supersede(run, p, c) {
  const { state, ctx } = run;
  const { target } = c;
  const m = newMemory(state, p, c.support, SAVED, ctx, target.id);
  log(state, { day: ctx.day, at: ctx.at, actor: 'system', op: 'ADD', memoryId: m.id, slot: m.slot, from: null, to: SAVED, version: 1 });
  move(state, target, SUPERSEDED, 'system', ctx, 'SUPERSEDE');
  target.supersededBy = m.id;
  for (const r of state.reviews) if (r.targetMemoryId === target.id) r.targetMemoryId = m.id;
  return m;
}

// REVIEW: a candidate the table never shows, and a question for the person. The memory in use is not touched.
function review(run, g, c) {
  const { state, ctx } = run;
  const m = reviewCandidate(run, g.p, c);
  const reason = g.guard ?? 'model_unsure';
  const open = state.reviews.find((r) => r.memoryId === m.id);
  if (open) Object.assign(open, { reason, day: ctx.day, targetMemoryId: c.usable?.id ?? null });
  else {
    state.seq += 1;
    state.reviews.push({
      id: `rev_${String(state.seq).padStart(REVIEW_ID_DIGITS, '0')}`,
      memoryId: m.id,
      targetMemoryId: c.usable?.id ?? null,
      reason,
      day: ctx.day,
    });
  }
  log(state, {
    day: ctx.day,
    at: ctx.at,
    actor: 'system',
    op: 'REVIEW',
    memoryId: m.id,
    slot: m.slot,
    from: null,
    to: CANDIDATE,
    version: current(m).n,
    code: g.guard,
  });
  run.asked.push(m.id);
  return m;
}

// The slot's open candidate, with this wording as a new reference or a new version, or a new candidate.
function reviewCandidate(run, p, c) {
  const m = c.candidate;
  if (!m) return newMemory(run.state, p, c.support, CANDIDATE, run.ctx);
  if (norm(current(m).statement) === norm(p.statement)) addRef(m, p, run.ctx);
  else newVersion(m, p, c.support, run.ctx);
  return m;
}
