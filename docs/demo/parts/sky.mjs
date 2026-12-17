// The sky a workout is under, as the app draws it (app/Evergreen/Design/SkyPicture.swift). Its colours are in styles.css.
import { hourOf } from './clock.mjs';
import { s } from './dom.mjs';

const WAVES = [1, 0.76, 0.52];
// Each hill: its height at the left, twice in the middle and at the right.
const HILLS = [
  [0.36, 0.66, 0.2, 0.5],
  [0.2, 0.52, 0.14, 0.34],
  [0.16, 0, 0.26, 0.15],
];
const DROPS = [[0.06, 0.48], [0.08, 0.86], [0.2, 0.3], [0.3, 0.1], [0.36, 0.66], [0.45, 0.8], [0.5, 0.22], [0.64, 0.5], [0.7, 0.05], [0.78, 0.4], [0.88, 0.56], [0.95, 0.74]]; // prettier-ignore
const NARROW = 120;

/** @param {number} time @returns {'morning' | 'noon' | 'evening'} */
export function skyAt(time) {
  const hour = Math.floor(hourOf(time));
  return hour >= 4 && hour < 10 ? 'morning' : hour >= 10 && hour < 16 ? 'noon' : 'evening';
}

/**
 * @param {string} sky - Which one, for its colours.
 * @param {number} width - How wide it is drawn.
 * @param {number} height - How high; a wider place cuts nothing off, the sky goes on above it.
 * @returns {SVGElement} The picture.
 */
export function skyPicture(sky, width, height) {
  const at = (share) => height * (1 - share);
  const waves = WAVES.map((share, index) => {
    const y = at(share);
    const rise = height * 0.06;
    const d = `M0 ${y + rise}C${width * 0.33} ${y - rise} ${width * 0.66} ${y + 3 * rise} ${width} ${y + rise}V${height}H0Z`;
    return s('path', { d, class: `band-${index + 1}` });
  });
  const hills = HILLS.map(([left, first, second, right], index) => {
    const d = `M0 ${at(left)}C${width * 0.35} ${at(first)} ${width * 0.62} ${at(second)} ${width} ${at(right)}V${height}H0Z`;
    return s('path', { d, class: `hill-${index + 1}` });
  });
  const sun = s('circle.sun', { cx: width * (width < NARROW ? 0.5 : 0.78), cy: at(sky === 'noon' ? 0.76 : 0.5), r: height * 0.2 });
  const picture = { viewBox: `0 0 ${width} ${height}`, preserveAspectRatio: 'xMidYMax slice', 'aria-hidden': 'true' };
  return s('svg.sky', picture, waves, sky === 'rain' ? cloud(width, height) : sun, hills, sky === 'rain' && rain(width, height));
}

function cloud(width, height) {
  const [x, y, w, tall] = [width * 0.56, height * 0.06, height * 0.72, height * 0.34];
  const middle = y + tall / 2;
  return s(
    'g.cloud',
    {},
    s('rect', { x, y: middle - tall * 0.02, width: w, height: tall * 0.56, rx: tall * 0.28 }),
    s('circle', { cx: x + w * 0.2 + tall / 2, cy: y + tall / 2, r: tall / 2 }),
    s('circle', { cx: x + w * 0.5 + tall * 0.38, cy: y + tall * 0.58, r: tall * 0.38 }),
  );
}

const rain = (width, height) =>
  s(
    'g.drops',
    {},
    DROPS.map(([x, y]) => s('path', { d: `M${width * x} ${height * y}l${-height * 0.035} ${height * 0.1}` })),
  );
