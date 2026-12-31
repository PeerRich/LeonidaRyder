// The "leonida ryder" wordmark as stroked paths. x-height runs from y=0 to
// y=68, stroke is 15 with round caps.
export const CREAM = '#F5E9E0';
export const PINK = '#F0507A';

const circle = (x) => `M${x} 34a34 34 0 1 0 68 0a34 34 0 1 0 -68 0`;

// [advance width, path]
const GLYPHS = {
  l: [0, (x) => `M${x} -36V68`],
  e: [68, (x) => `M${x} 34H${x + 68}A34 34 0 1 0 ${x + 56} 60`],
  o: [68, circle],
  n: [56, (x) => `M${x} 0V68M${x} 28A28 28 0 0 1 ${x + 56} 28V68`],
  i: [0, (x) => `M${x} 0V68`],
  d: [68, (x) => `${circle(x)}M${x + 68} -36V68`],
  a: [68, (x) => `${circle(x)}M${x + 68} 0V68`],
  y: [64, (x) => `M${x} 0L${x + 33} 60M${x + 64} 0L${x + 19} 100`],
  r: [34, (x) => `M${x} 0V68M${x} 36C${x} 14 ${x + 14} 1 ${x + 34} 1`],
  // Dotted r: the stem lifts off the baseline and a dot takes its place.
  R: [38, (x) => `M${x} 37C${x} 14 ${x + 14} 3 ${x + 38} 3`],
};
const GAP = 27;

function word(text, x0) {
  let x = x0;
  const d = [];
  const dots = [];
  for (const ch of text) {
    const [w, path] = GLYPHS[ch];
    d.push(path(x));
    if (ch === 'R') dots.push([x, 63, 10.5]);
    if (ch === 'i') dots.push([x, -27, 9]);
    x += w + (ch === 'R' ? 17 : GAP);
  }
  return { d: d.join(''), dots, end: x - GAP };
}

const P = 9;
const first = word('leonida', P);
const inline = word('Ryder', first.end + 52);
const stacked = word('Ryder', P);

const draw = ({ d, dots }, color, dy = 0) =>
  `<g transform="translate(0 ${dy})"><path d="${d}" fill="none" stroke="${color}" stroke-width="15" stroke-linecap="round" stroke-linejoin="round"/>` +
  dots.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${color}"/>`).join('') +
  '</g>';

export const wordmark = {
  inline: {
    width: inline.end + P,
    height: 154,
    body: draw(first, CREAM, 45) + draw(inline, PINK, 45),
  },
  stacked: {
    width: first.end + P,
    height: 294,
    body: draw(first, CREAM, 45) + draw(stacked, PINK, 185),
  },
};

// Just the dotted r, for the favicon.
export const dottedR = `<path d="M0 37C0 14 14 3 38 3" fill="none" stroke="${CREAM}" stroke-width="15" stroke-linecap="round"/><circle cx="0" cy="63" r="10.5" fill="${PINK}"/>`;
