// What the store tests share.
import fs from 'node:fs';
import { TEMP_SUFFIX, F } from '../../src/store/index.mjs';
import { MemoryStore, tempRoot, cleanup, ROLL_SRC, U } from '../store-helpers.mjs';

export const D = (n, m = 30) => F.daily({ date: `2026-10-${String(n).padStart(2, '0')}`, items: [{ activity: 'Running', minutes: m }] });
export const mk = (t, user = U(1), opts) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  return { root, s: new MemoryStore(root, user, opts) };
};
export const create = (s, kind = 'rolling') => s.create(kind, [D(1), D(2)], [ROLL_SRC()]);
export const SRC = () => ROLL_SRC();
// The store's temp files end in TEMP_SUFFIX (not .tmp).
export const leftovers = (s) => fs.readdirSync(s.dir, { recursive: true }).filter((n) => String(n).endsWith(TEMP_SUFFIX));
