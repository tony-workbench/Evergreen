// Provisional: what the user can say or tap is not decided; see docs/PREFERENCE.md
import { MemoryUnavailableError } from './errors.mjs';
import { canonicalOrder } from './derive.mjs';
import { FILE_KINDS } from './facts.mjs';
import { recover } from './feedback.mjs';

/** @import { MemoryStore } from './memory-store.mjs' */

const ROLLING_DAILY_SHOWN = 7;

/**
 * Planner prompt text. Every line is a template with a number: file headers and summaries are generated from
 * the file ("## path (N facts)", "- path: N facts"), never from stored text. Pinned files are printed in full,
 * other files only as a count line, after the pinned ones. If a pending journal cannot be recovered this throws:
 * no memory text is returned while memory may still hold a forgotten or half-moved fact.
 * @param {MemoryStore} store
 * @returns {string}
 */
export function memoryIndex(store) {
  if (!recover(store).ok) throw new MemoryUnavailableError('an operation journal could not be recovered');
  const pinned = [];
  const cold = [];
  for (const rel of store.paths()) {
    const name = Object.keys(FILE_KINDS).find((n) => FILE_KINDS[n].path === rel);
    const kind = FILE_KINDS[name];
    // Printed in the canonical order, so the text does not depend on the order the file was written in.
    let facts = canonicalOrder(name, store.read(name).facts, []).facts;
    const total = facts.length;
    let note = '';
    if (name === 'rolling') {
      // The compact rolling view: all weekly lines, the latest 7 daily lines, and how many earlier daily lines are not shown.
      const daily = facts.filter((f) => f.kind === 'daily');
      const omitted = Math.max(0, daily.length - ROLLING_DAILY_SHOWN);
      const hide = new Set(daily.slice(0, omitted));
      facts = facts.filter((f) => !hide.has(f));
      if (omitted) note = `\n- ${rel}: ${omitted} earlier daily lines not shown`;
    }
    const lines = facts.map((f) => `- ${f.text}`);
    if (kind.tier === 'pinned') pinned.push(`## ${rel} (${total} facts)${note}\n${lines.join('\n')}`);
    else cold.push(`- ${rel}: ${total} facts`);
  }
  const parts = [...pinned];
  if (cold.length) parts.push([`## Other memory files (${cold.length} files)`, ...cold].join('\n'));
  return parts.join('\n');
}
