// The pine buddy, on the app's 100 × 130 grid (app/Evergreen/Design/PineBuddy.swift). The numbers are places on that grid.
import { s, still } from './dom.mjs';

const TIERS = [
  [46, 92, 42, 5],
  [24, 68, 32, 4],
  [4, 42, 22, 3],
];
const SHOE = 'M-6 1Q-7 -5 -3 -5L1 -5Q8 -3 9 1Z';
const RAISE = 0.3;
const SWING = 1.3;
const FADE = 0.25;
const GREETING = RAISE + SWING + RAISE;
const HOPS = 3;
const HOP = 0.5;
const STRIDES = 1.1;
const TURN = 2 * Math.PI;

/** A soft tier: rounded tip and corners, and a scalloped hem. */
function tier([tip, base, half, scallops]) {
  const [left, right] = [50 - half + 6, 50 + half - 6];
  const width = (right - left) / scallops;
  const hem = Array.from({ length: scallops }, (_, index) => {
    const from = right - width * index;
    return `Q${from - width / 2} ${base + 6} ${from - width} ${base}`;
  }).join('');
  return `M47 ${tip + 5}Q50 ${tip - 1} 53 ${tip + 5}L${50 + half} ${base - 4}Q${51 + half} ${base + 1} ${50 + half - 6} ${base}${hem}Q${49 - half} ${base + 1} ${50 - half} ${base - 4}Z`;
}

const leg = ([hipX, hipY], [x, y], angle) => [
  s('path.limb', { d: `M${hipX} ${hipY}L${x} ${y}` }),
  s(
    'g.shoe',
    { transform: `translate(${x} ${y})rotate(${angle})` },
    s('path.upper', { d: SHOE }),
    s('rect.sole', { x: -7, y: 0.5, width: 17, height: 3.6, rx: 1.8 }),
    s('path.lace', { d: 'M-1 -4L1 -1.5M2 -4L4 -1.5' }),
  ),
];
const arm = ([[x, y], bend, hand]) => [
  s('path.limb', { d: `M${x} ${y}Q${bend} ${hand}` }),
  s('circle.hand', { cx: hand[0], cy: hand[1], r: 2.6 }),
];
const mix = (a, b, share) => a.map((value, index) => value + (b[index] - value) * share);

/** What a pose moves: where the body is, the feet and the arms. */
const POSES = {
  standing: () => ({ legs: [[[46, 99], [42, 116], 0], [[54, 99], [58, 116], 0]], arms: [] }), // prettier-ignore
  waving: ({ raise, wave }) => {
    const angle = (wave * 28 * Math.PI) / 180;
    const elbow = [89, 54];
    const up = [elbow[0] + 15 * Math.sin(angle), elbow[1] - 15 * Math.cos(angle)];
    return {
      ...POSES.standing(),
      body: `rotate(${wave * raise * 2.5} 50 116)`,
      arms: [[[22, 64], [14, 70], [12, 78]], [[78, 64], mix([86, 70], elbow, raise), mix([88, 78], up, raise)]], // prettier-ignore
      open: true,
    };
  },
  cheering: ({ hop }) => ({
    body: `translate(0 ${6 - hop * 11})`,
    legs: [[[46, 99], [41 - hop * 2, 116 - hop * 4], hop * 14], [[54, 99], [59 + hop * 2, 116 - hop * 4], -hop * 14]], // prettier-ignore
    arms: [[[22, 64], [12, 58 - hop * 3], [8 - hop * 2, 46 - hop * 8]], [[78, 64], [88, 58 - hop * 3], [92 + hop * 2, 46 - hop * 8]]], // prettier-ignore
    open: true,
  }),
  walking: ({ stride }) => ({
    body: `translate(0 ${-Math.abs(stride) * 2.5})rotate(${stride * 3} 50 100)`,
    legs: [
      [[46, 99], [44 + stride * 7, 116 - Math.max(0, stride) * 3], stride * 10],
      [[54, 99], [56 - stride * 7, 116 - Math.max(0, -stride) * 3], -stride * 10],
    ],
    arms: [[[22, 64], [14, 70], [12 - stride * 4, 78]], [[78, 64], [86, 70], [88 + stride * 4, 78]]], // prettier-ignore
  }),
};

function draw(svg, name, move = {}) {
  const { body, legs, arms, open } = POSES[name](move);
  const face = [40, 60].flatMap((x) =>
    name === 'cheering'
      ? s('path.squint', { d: `M${x - 3.4} 77.8A3.6 3.6 0 0 1 ${x + 3.4} 77.8` })
      : [s('ellipse.eye', { cx: x, cy: 77.7, rx: 3.4, ry: 3.7 }), s('circle.gleam', { cx: x - 0.4, cy: 76.4, r: 1.2 })],
  );
  const mouth = open
    ? [s('path.mouth', { d: 'M45 81.5Q50 91 55 81.5Z' }), s('ellipse.blush', { cx: 50, cy: 85.9, rx: 2.4, ry: 1.3 })]
    : s('path.smile', { d: 'M45.8 82.5A4.5 4.5 0 0 0 54.2 82.5' });
  svg.replaceChildren(
    s(
      'g',
      { transform: body },
      legs.map((one) => leg(...one)),
      s('rect.trunk', { x: 44, y: 88, width: 12, height: 12, rx: 2 }),
      arms.map(arm),
      TIERS.map((one) => s('path.tier', { d: tier(one) })),
      face,
      [31, 69].map((x) => s('ellipse.blush', { cx: x, cy: 83.5, rx: 4.5, ry: 2.5 })),
      mouth,
    ),
  );
}

const easeOut = (x) => 1 - (1 - x) ** 2;
/** The pose at a time in each mood; null once it is over and the buddy just stands. */
const MOODS = {
  standing: () => null,
  greeting: (time) => {
    if (time >= GREETING) return null;
    if (time < RAISE) return ['waving', { raise: easeOut(time / RAISE), wave: 0 }];
    const swing = time - RAISE;
    if (swing >= SWING) return ['waving', { raise: 1 - easeOut((swing - SWING) / RAISE), wave: 0 }];
    return ['waving', { raise: 1, wave: Math.sin(swing * TURN * 2) * Math.min(1, (SWING - swing) / FADE) }];
  },
  cheering: (time) => (time < HOPS * HOP ? ['cheering', { hop: Math.sin((Math.PI * (time % HOP)) / HOP) }] : null),
  walking: (time) => ['walking', { stride: Math.sin(time * TURN * STRIDES) }],
};

/**
 * The buddy, moving by itself until its mood is over or it leaves the page.
 *
 * @param {'standing' | 'greeting' | 'cheering' | 'walking'} mood - What it does.
 * @returns {SVGElement} The drawing.
 */
export function pine(mood) {
  const svg = s('svg.pine', { viewBox: '0 0 100 130', 'aria-hidden': 'true' });
  draw(svg, 'standing');
  if (still()) return svg;
  let started;
  const step = (now) => {
    started ??= now;
    const pose = MOODS[mood]((now - started) / 1000);
    draw(svg, ...(pose ?? ['standing']));
    if (pose && svg.isConnected) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
  return svg;
}
