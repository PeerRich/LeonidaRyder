// Splits the hero art into layers for the pedaling animation, using image edits.
//
//   node scripts/generate-rig.mjs                 all layers
//   node scripts/generate-rig.mjs bike torso      only these
//
// Needs .art-raw/hero.png and .art-raw/hero-tall.png from generate-art.mjs.
// Writes raw layers to .art-raw/rig. build-rig.mjs turns them into webp.
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { parseEnv } from 'node:util';
import sharp from 'sharp';

const root = new URL('../', import.meta.url);
const raw = (f) => new URL(`.art-raw/${f}`, root).pathname;
const env = parseEnv(await readFile(new URL('../.env.local', root), 'utf8'));
const model = process.env.MODEL ?? 'gpt-image-2.5-flare';

// The square around the ryder in the wide hero.
const CROP = { left: 896, top: 0, width: 1152, height: 1152 };
const KEEP = 'Keep every remaining element at exactly the same position, size, shape and color as in the input image. Same flat illustration style. No text.';

const LAYERS = {
  'plate-wide': {
    src: () => sharp(raw('hero.png')).png().toBuffer(),
    size: '2048x1152',
    prompt: `Remove the woman and the entire exercise bike, including its shadow. Also remove every thin street-map line and coastline line from the sky and ground, leaving plain flat navy. Fill the space with what is behind them: the complete full hot pink sun disc, the navy sky, the low lavender skyline, the bay with its water reflections and the plain dark navy ground. ${KEEP}`,
  },
  'plate-tall': {
    src: () => sharp(raw('hero-tall.png')).png().toBuffer(),
    size: '1024x1536',
    prompt: `Remove the woman and the entire exercise bike, including its shadow. Also remove every thin street-map line and coastline line from the sky and ground, leaving plain flat navy. Fill the space with what is behind them: the complete full hot pink sun disc, the navy sky, the bay with its water reflections, the distant shore and the plain dark navy ground. ${KEEP}`,
  },
  bike: {
    src: () => sharp(raw('hero.png')).extract(CROP).png().toBuffer(),
    size: '1536x1536',
    transparent: true,
    prompt: `Isolate only the exercise bike on a fully transparent background. Remove the woman, the sun, the palms, the skyline, the water, the ground and the shadow. Also remove both crank arms, both pedals and the small round crank hub, leaving a smooth plain housing there. Remove the thin ring drawn on the flywheel housing. Complete the parts of the frame, saddle, saddle post and handlebar that the woman was covering. ${KEEP}`,
  },
  torso: {
    src: () => sharp(raw('hero.png')).extract(CROP).png().toBuffer(),
    size: '1536x1536',
    transparent: true,
    prompt: `Isolate only the woman's upper body on a fully transparent background: head, hair, both arms, both hands, cream tank top, and her hips in pink shorts. Remove both legs completely, from the hip joint down: no thighs, no knees, no shins, no shoes. The pink shorts end as a smooth rounded hip shape. Remove the exercise bike, handlebar, saddle, sun, palms, skyline and ground. ${KEEP}`,
  },
  'lean-bike': {
    src: () => sharp(raw('lean-front.png')).png().toBuffer(),
    size: '1536x1536',
    transparent: true,
    prompt: `Isolate the exercise bike, the man's hips in navy shorts, both legs, both shoes and only his two hands gripping the handlebar on a fully transparent background. Remove his head, neck, torso, pink t-shirt, upper arms, elbows and forearms completely; each hand ends cleanly at the wrist. Remove the navy background. ${KEEP}`,
  },
  'lean-body': {
    src: () => sharp(raw('lean-front.png')).png().toBuffer(),
    size: '1536x1536',
    transparent: true,
    prompt: `Isolate only the man's head, neck and torso in the pink t-shirt on a fully transparent background. Remove both arms completely, including both t-shirt sleeves, so that the shirt ends as a smooth rounded shoulder on each side. Remove his legs, shorts, hands and the entire bike, and complete the lower front of the t-shirt that the bike was covering, ending in a straight hem. Remove the navy background. ${KEEP}`,
  },
};

const names = process.argv.slice(2);
await mkdir(raw('rig'), { recursive: true });
await Promise.all(
  (names.length ? names : Object.keys(LAYERS)).map(async (name) => {
    const { src, size, prompt, transparent } = LAYERS[name];
    const form = new FormData();
    form.set('model', model);
    form.set('quality', 'high');
    form.set('size', size);
    form.set('prompt', prompt);
    form.set('output_format', 'png');
    if (transparent) form.set('background', 'transparent');
    form.append('image[]', new Blob([await src()], { type: 'image/png' }), `${name}.png`);
    const res = await fetch('https://api.openai.com/v1/images/edits', {
      method: 'POST',
      headers: { Authorization: `Bearer ${env.OPENAI_API_KEY}` },
      body: form,
    });
    const json = await res.json();
    if (!res.ok) throw new Error(`${name}: ${res.status} ${json.error?.code ?? json.error?.type ?? ''}`);
    await writeFile(raw(`rig/${name}.png`), Buffer.from(json.data[0].b64_json, 'base64'));
    console.log(name, size);
  }),
);
