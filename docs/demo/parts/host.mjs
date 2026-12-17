// What the memory engine asks of the phone it runs on (memory-agent/docs/PHONE.md): a small file store and SHA-256, both in
// this page's memory. Nothing is kept once the page is closed.

/**
 * SHA-256 of a text, as hex. The browser's own is asynchronous, and the engine needs the answer at once.
 *
 * @param {string} text - The text.
 * @returns {string} 64 hex letters.
 */
export function sha256(text) {
  const { state: initial, round } = constants();
  const bytes = new TextEncoder().encode(text);
  const padded = new Uint8Array(((bytes.length + 72) >> 6) << 6);
  padded.set(bytes);
  padded[bytes.length] = 0x80;
  const view = new DataView(padded.buffer);
  view.setUint32(padded.length - 8, Math.floor(bytes.length / 0x20000000));
  view.setUint32(padded.length - 4, bytes.length << 3);
  const state = [...initial];
  const w = new Uint32Array(64);
  const turn = (x, n) => (x >>> n) | (x << (32 - n));
  for (let block = 0; block < padded.length; block += 64) {
    for (let i = 0; i < 64; i += 1) {
      if (i < 16) w[i] = view.getUint32(block + i * 4);
      else {
        const s0 = turn(w[i - 15], 7) ^ turn(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        const s1 = turn(w[i - 2], 17) ^ turn(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
      }
    }
    let [a, b, c, d, e, f, g, h] = state;
    for (let i = 0; i < 64; i += 1) {
      const t1 = (h + (turn(e, 6) ^ turn(e, 11) ^ turn(e, 25)) + ((e & f) ^ (~e & g)) + round[i] + w[i]) | 0;
      const t2 = ((turn(a, 2) ^ turn(a, 13) ^ turn(a, 22)) + ((a & b) ^ (a & c) ^ (b & c))) | 0;
      [h, g, f, e, d, c, b, a] = [g, f, e, (d + t1) | 0, c, b, a, (t1 + t2) | 0];
    }
    [a, b, c, d, e, f, g, h].forEach((value, i) => (state[i] = (state[i] + value) | 0));
  }
  return state.map((word) => (word >>> 0).toString(16).padStart(8, '0')).join('');
}

// The standard's constants: the fractional parts of the square and cube roots of the first primes.
let kept;
function constants() {
  if (kept) return kept;
  const primes = [];
  for (let n = 2; primes.length < 64; n += 1) if (primes.every((p) => n % p)) primes.push(n);
  const part = (x) => ((x - Math.floor(x)) * 0x100000000) | 0;
  kept = { state: primes.slice(0, 8).map((p) => part(Math.sqrt(p))), round: primes.map((p) => part(Math.cbrt(p))) };
  return kept;
}

/**
 * An empty file store for one person's memory.
 *
 * @returns {object} The `memoryIO` the engine reads.
 */
export function memoryHost() {
  const files = new Map();
  const fail = (code) => {
    throw Object.assign(new Error(code), { code });
  };
  const get = (path) => files.get(path) ?? fail('ENOENT');
  const put = (path, entry) => {
    if (files.has(path)) fail('EEXIST');
    files.set(path, { isFile: !entry.dir, isDirectory: Boolean(entry.dir), isSymbolicLink: false, dev: 1, ino: files.size, ...entry });
  };
  put('/', { dir: true });
  return {
    platform: 'posix',
    readFile: (path) => get(path).text,
    writeFile: (path, text) => put(path, { text }),
    fsyncFile() {},
    fsyncDir() {},
    rename: (from, to) => {
      files.set(to, get(from));
      files.delete(from);
    },
    remove: (path) => void files.delete(path),
    mkdir: (path) => put(path, { dir: true }),
    lstat: get,
    realpath: (path) => (get(path), path),
    readdir: (path) =>
      [...files.keys()]
        .filter((key) => key.startsWith(`${path}/`) && !/\/./.test(key.slice(path.length + 1)))
        .map((key) => ({ name: key.slice(path.length + 1), ...files.get(key) })),
    sha256,
  };
}
