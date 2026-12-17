#!/usr/bin/env node
// Checks that the design guide and the app say the same: every token in the front matter of docs/design/DESIGN.md has
// the same name and value in app/Evergreen/Design/Theme.swift, the other way round too, and each colour's light and dark
// values match its colour set in the asset catalog.
//
//   node app/scripts/check-design-tokens.mjs
//
// Prints one line per difference and exits 1, or says how many tokens match.
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '../..');
const assets = join(root, 'app/Evergreen/Resources/Assets.xcassets');
const problems = [];

const kebab = (name) => name.replace(/([a-z0-9])([A-Z])/g, '$1-$2').toLowerCase();

/** The front matter as { section: { key: value } }: two levels are all the tokens need. */
function frontMatter(text) {
  const end = text.indexOf('\n---', 4);
  if (!text.startsWith('---\n') || end < 0) throw new Error('docs/design/DESIGN.md has no front matter');
  const sections = {};
  let section = null;
  for (const line of text.slice(4, end).split('\n')) {
    const top = line.match(/^([\w-]+):\s*(.*)$/);
    const inner = line.match(/^ {2}([\w-]+):\s*(\S.*)$/);
    if (top) section = top[2] === '' ? (sections[top[1]] = {}) : null;
    else if (inner && section) section[inner[1]] = inner[2].replace(/^"(.*)"$/, '$1');
  }
  return sections;
}

/** The colours and numbers of `enum Theme`, by their names in the guide. */
function theme(text) {
  const colors = {},
    numbers = {};
  for (const [, name, set] of text.matchAll(/static let (\w+) = Color\(\.(\w+)\)/g)) colors[kebab(name)] = kebab(set);
  for (const [, name, value] of text.matchAll(/static let (\w+): (?:CGFloat|Double) = (-?[\d.]+)/g)) numbers[kebab(name)] = Number(value);
  return { colors, numbers };
}

/** A colour set's light and dark values as "#RRGGBB", by its name in the guide. */
function colorSets() {
  const sets = {};
  for (const folder of readdirSync(assets).filter((name) => name.endsWith('.colorset'))) {
    const { colors } = JSON.parse(readFileSync(join(assets, folder, 'Contents.json'), 'utf8'));
    const hex = (dark) => {
      const entry = colors.find((color) => Boolean(color.appearances) === dark);
      if (!entry) return undefined;
      const { red, green, blue } = entry.color.components;
      return '#' + [red, green, blue].map((part) => part.replace(/^0x/i, '').toUpperCase().padStart(2, '0')).join('');
    };
    sets[kebab(folder.replace('.colorset', ''))] = { light: hex(false), dark: hex(true) };
  }
  return sets;
}

/** Says what is only in the guide, only in the code, or different. */
function compare(what, guide, code) {
  for (const key of new Set([...Object.keys(guide), ...Object.keys(code)])) {
    if (!(key in code)) problems.push(`${what} ${key}: in the guide, not in the code`);
    else if (!(key in guide)) problems.push(`${what} ${key}: in the code, not in the guide`);
    else if (guide[key] !== code[key]) problems.push(`${what} ${key}: ${guide[key]} in the guide, ${code[key]} in the code`);
  }
}

const guidePath = join(root, 'docs/design/DESIGN.md');
if (!existsSync(guidePath)) {
  console.error('docs/design/DESIGN.md is missing');
  process.exit(1);
}
const guide = frontMatter(readFileSync(guidePath, 'utf8'));
const code = theme(readFileSync(join(root, 'app/Evergreen/Design/Theme.swift'), 'utf8'));

// Numbers. The guide groups them; in the code a corner's name starts with "radius".
const guideNumbers = {};
for (const section of ['type', 'rounded', 'spacing', 'sizes', 'opacity', 'motion']) {
  if (!guide[section]) {
    problems.push(`${section}: missing from the guide`);
    continue;
  }
  for (const [key, value] of Object.entries(guide[section])) guideNumbers[section === 'rounded' ? `radius-${key}` : key] = Number(value);
}
compare('token', guideNumbers, code.numbers);

// Colours: the guide's hex values against the colour sets, and its names against the code's.
const sets = colorSets();
const guideColors = guide.colors ?? {};
const isDark = (key) => key.startsWith('dark-');
const reference = (value) => value.match(/^\{colors\.([\w-]+)\}$/)?.[1];
const guideNames = {},
  guideHex = {},
  setHex = {};
for (const [key, value] of Object.entries(guideColors)) {
  const other = reference(value);
  if (!isDark(key)) guideNames[key] = other ?? key;
  if (!other) guideHex[key] = value.toUpperCase();
}
for (const [key, { light, dark }] of Object.entries(sets)) Object.assign(setHex, { [key]: light, [`dark-${key}`]: dark });
compare('colour name', guideNames, code.colors);
compare('colour value', guideHex, setHex);

if (problems.length > 0) {
  console.error(problems.join('\n'));
  process.exit(1);
}
console.log(
  `${Object.keys(guideNumbers).length} sizes and ${Object.keys(guideColors).length} colours are the same in the guide and the app`,
);
