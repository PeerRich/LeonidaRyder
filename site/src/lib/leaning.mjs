// Geometry and keyframes for the front-view lean. Units are rig units, 800 per
// side, as printed by scripts/build-rig.mjs (900) scaled down.
import { STEPS, TAU, deg, rad, rotate, limb, n } from './pedaling.mjs';

export const LEAN_RIG = 800;
export const PIVOT = [400, 262];
export const SHOULDERS = { left: [329, 137], right: [471, 137] };
const WRISTS = { left: [277, 206], right: [524, 206] };
export const UPPER_ARM = 64;
export const FOREARM = 58;
const MAX_LEAN = 13;
// Matches the app's defaults: 3 degrees of dead zone, full lock at 20.
const DEAD_ZONE = 3, FULL_LOCK = 20, CURVE = 1.3;

// Eases into each side and holds there for a moment.
const lean = (t) => (MAX_LEAN * Math.tanh(1.9 * Math.sin(TAU * t))) / Math.tanh(1.9);
const steer = (a) => Math.sign(a) * Math.max(0, (Math.abs(a) - DEAD_ZONE) / (FULL_LOCK - DEAD_ZONE)) ** CURVE;

function at(t) {
  const a = lean(t);
  const arm = (side, bend) => {
    const [x, y] = rotate([SHOULDERS[side][0] - PIVOT[0], SHOULDERS[side][1] - PIVOT[1]], rad(a));
    const joint = [PIVOT[0] + x, PIVOT[1] + y];
    const [upper, lower] = limb(joint, WRISTS[side], UPPER_ARM, FOREARM, bend).map(deg);
    const move = joint.map((v, i) => `${n(((v - SHOULDERS[side][i]) / LEAN_RIG) * 100)}%`);
    return [`translate(${move}) rotate(${n(upper)}deg)`, `rotate(${n(lower - upper)}deg)`];
  };
  const [la, lf] = arm('left', 1);
  const [ra, rf] = arm('right', -1);
  // The knob is a tenth of the track wide, so 450% reaches either end.
  return { body: `rotate(${n(a)}deg)`, la, lf, ra, rf, knob: `translateX(${n(steer(a) * 700)}%)` };
}

export function leanCss() {
  const frames = Array.from({ length: STEPS + 1 }, (_, i) => at(i / STEPS));
  return Object.keys(frames[0])
    .map((part) => {
      const keys = frames.map((f, i) => `${n((i / STEPS) * 100)}%{transform:${f[part]}}`).join('');
      return `.l-${part}{transform:${at(0.12)[part]};animation-name:l-${part}}@keyframes l-${part}{${keys}}`;
    })
    .join('');
}
