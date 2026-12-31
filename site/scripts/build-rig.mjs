// Turns the raw rig layers into the webp files the hero uses.
import sharp from 'sharp';

const root = new URL('../', import.meta.url);
const raw = (f) => new URL(`.art-raw/rig/${f}.png`, root).pathname;
const out = (f) => new URL(`src/assets/art/${f}.webp`, root).pathname;

// Same navy correction as generate-art.mjs.
const GAIN = [0.95, 0.93, 0.95];
const LIFT = [12, 13, 8];
// The plates came back a touch greener than the page navy.
const PLATE_LIFT = [18, 13, 8];

// Pull the model's hot pink to the site pink, #F0507A, keeping darker folds darker.
function sitePink(data, i) {
  const amount = Math.max(0, Math.min(1, (data[i] - data[i + 1] - 70) / 110));
  const shade = Math.min(1, data[i] / 240);
  [240, 80, 122].forEach((v, c) => { data[i + c] += (v * shade - data[i + c]) * amount; });
}

for (const name of ['plate-wide', 'plate-tall', 'room-plate']) {
  const file = name === 'room-plate' ? raw(name).replace('/rig/', '/') : raw(name);
  const { data, info } = await sharp(file).removeAlpha().linear(GAIN, PLATE_LIFT).raw().toBuffer({ resolveWithObject: true });
  for (let i = 0; i < data.length; i += 3) sitePink(data, i);
  await sharp(data, { raw: info }).webp({ quality: 82, effort: 6 }).toFile(out(name));
}

// The transparent layers carry faint haze, so cut the low end of the alpha,
// then trim to the artwork. Bounds are printed in rig units (900 per side)
// for src/lib/pedaling.mjs.
for (const name of ['bike', 'torso', 'lean-bike', 'lean-body']) {
  const { data, info } = await sharp(raw(name)).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const { width, height } = info;
  let [x0, y0, x1, y1] = [width, height, 0, 0];
  for (let i = 0; i < data.length; i += 4) {
    const a = Math.max(0, Math.min(255, ((data[i + 3] - 70) * 255) / 150));
    data[i + 3] = a;
    for (let c = 0; c < 3; c++) data[i + c] = Math.min(255, data[i + c] * GAIN[c] + LIFT[c]);
    if (name === 'lean-body') sitePink(data, i);
    if (a > 200) {
      const x = (i / 4) % width, y = Math.floor(i / 4 / width);
      x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
    }
  }
  const box = { left: x0 - 2, top: y0 - 2, width: x1 - x0 + 5, height: y1 - y0 + 5 };
  await sharp(data, { raw: { width, height, channels: 4 } }).extract(box).webp({ quality: 84, alphaQuality: 90, effort: 6 }).toFile(out(name));
  const u = (v) => +((v * 900) / width).toFixed(1);
  console.log(name, { x: u(box.left), y: u(box.top), w: u(box.width), h: u(box.height) }, box);
}
