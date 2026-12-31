// Geometry and keyframes for the pedaling hero. Units are rig units: the rig
// is a 900 x 900 square, x right, y down. The ryder faces left, so the crank
// turns counterclockwise and knees point left.
export const RIG = 900;
export const HIP = [622, 306];
export const CRANK = [503, 700];
export const CRANK_LENGTH = 70;
export const THIGH = 214;
export const SHIN = 212;
// From ankle to the middle of the pedal, with the foot level.
export const FOOT = [-44, 82];
// The hands hold the bar, so the upper body rocks around them.
export const HANDS = [246, 236];

export const STEPS = 40;
export const TAU = Math.PI * 2;
export const deg = (r) => (r * 180) / Math.PI;
export const rad = (d) => (d * Math.PI) / 180;
export const rotate = ([x, y], a) => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a)];

// Upper body rock in degrees. Two dips per turn, one for each downstroke.
const rock = (t) => 0.45 * Math.cos(2 * TAU * (t - 0.05));

function hipAt(t) {
  const arm = [HIP[0] - HANDS[0], HIP[1] - HANDS[1]];
  const [x, y] = rotate(arm, rad(rock(t)));
  return [HANDS[0] + x, HANDS[1] + y];
}

// Angles for a two-part limb from a to b, measured from straight down with
// positive swinging left. bend is 1 when the middle joint points left.
export function limb([ax, ay], [bx, by], upper, lower, bend) {
  const dx = bx - ax, dy = by - ay;
  const d = Math.hypot(dx, dy);
  if (d > (upper + lower) * 0.995) throw new Error(`Limb cannot reach: ${d.toFixed(1)}`);
  const line = Math.atan2(-dx, dy);
  return [
    line + bend * Math.acos((upper ** 2 + d ** 2 - lower ** 2) / (2 * upper * d)),
    line - bend * Math.acos((lower ** 2 + d ** 2 - upper ** 2) / (2 * lower * d)),
  ];
}

// t runs 0 to 1 over a full turn, starting with the pedal at the top.
export function pose(t) {
  const pedal = [CRANK[0] - CRANK_LENGTH * Math.sin(TAU * t), CRANK[1] - CRANK_LENGTH * Math.cos(TAU * t)];
  // Heel drops through the downstroke and lifts on the way back up.
  const foot = rad(-15 + 10 * Math.sin(TAU * (t - 0.03)));
  const reach = rotate(FOOT, foot);
  const ankle = [pedal[0] - reach[0], pedal[1] - reach[1]];
  const hip = hipAt(t);
  const [thigh, shin] = limb(hip, ankle, THIGH, SHIN, 1);
  return { hip, thigh: deg(thigh), knee: deg(shin - thigh), ankle: deg(foot - shin), foot: deg(foot), crank: -360 * t };
}

export const n = (v) => +v.toFixed(3);
const pct = (v) => `${n((v / RIG) * 100)}%`;
const at = (t) => {
  const p = pose(t);
  return {
    thigh: `translate(${pct(p.hip[0] - HIP[0])},${pct(p.hip[1] - HIP[1])}) rotate(${n(p.thigh)}deg)`,
    knee: `rotate(${n(p.knee)}deg)`,
    ankle: `rotate(${n(p.ankle)}deg)`,
    crank: `rotate(${n(p.crank)}deg)`,
    pedal: `rotate(${n(p.foot - p.crank)}deg)`,
    body: `rotate(${n(rock(t))}deg)`,
  };
};

// Where the near leg sits when nothing moves.
const REST = 0.2;

export function css() {
  const parts = ['thigh', 'knee', 'ankle', 'crank', 'pedal', 'body'];
  const frames = Array.from({ length: STEPS + 1 }, (_, i) => at(i / STEPS));
  const near = at(REST), far = at((REST + 0.5) % 1);
  return parts
    .map((part) => {
      // The crank turns at constant speed, so two keyframes are enough.
      const keys = part === 'crank'
        ? 'from{transform:rotate(0deg)}to{transform:rotate(-360deg)}'
        : frames.map((f, i) => `${n((i / STEPS) * 100)}%{transform:${f[part]}}`).join('');
      const rest = part === 'body'
        ? `.r-body{transform:${near.body}}`
        : `.r-${part}{transform:${near[part]}}.r-far .r-${part}{transform:${far[part]}}`;
      return `${rest}@keyframes r-${part}{${keys}}`;
    })
    .join('');
}
