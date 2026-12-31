// Generates the site artwork with the OpenAI images API.
//
//   node scripts/generate-art.mjs                 all pieces
//   node scripts/generate-art.mjs hero lean       only these
//   MODEL=gpt-image-2.5-sunburst QUALITY=low SUFFIX=-draft node scripts/generate-art.mjs hero
//
// Reads OPENAI_API_KEY from the repo root .env.local (gitignored).
// Raw PNGs go to .art-raw (gitignored), optimized webp to src/assets/art.
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { parseEnv } from 'node:util';
import sharp from 'sharp';

const root = new URL('../', import.meta.url);
const env = parseEnv(await readFile(new URL('../.env.local', root), 'utf8'));
const model = process.env.MODEL ?? 'gpt-image-2.5-flare';
const quality = process.env.QUALITY ?? 'high';
const suffix = process.env.SUFFIX ?? '';

const STYLE = `Style: flat, clean vector-like editorial illustration. Large simple shapes, smooth rounded forms, no outlines except thin map lines, no gradients except a subtle navy one, no texture. Strict palette: deep navy indigo (#24264F to #34366B) dominates every background, muted lavender (#8A8FD6) for thin lines and secondary shapes, hot pink (#F0507A) as the single strong accent, warm cream (#F5E9E0) for highlights and light. Subtropical Florida coast at night. Natural human anatomy and mechanically believable equipment. No text, no letters, no numbers, no logos, no brand marks, no watermarks, no frames or borders.`;

const BIKE = `stationary upright exercise bike (round enclosed flywheel housing at the front, one crank with two pedals, saddle on a post, upright handlebar, flat floor stabilizer feet, absolutely no road wheels)`;

// Pieces marked raw are sources for generate-rig.mjs and stay in .art-raw.
const PIECES = {
  hero: {
    size: '2048x1152',
    prompt: `Wide scene. An adult cyclist, a woman in her thirties in a cream tank top and pink shorts, ryding a ${BIKE}. Seen from the side, facing left, leaning into the pedals with effort. She and the bike sit in the right 40 percent of the frame, large, on a flat dark navy ground. Behind her a large flat hot pink sun disc sits low, with a few navy and lavender palm silhouettes and a very low simple skyline. The left 55 percent of the frame is empty plain deep navy with only a few very faint thin lavender lines, like streets on a city map.`,
  },
  'hero-tall': {
    size: '1024x1536',
    prompt: `Tall scene. An adult cyclist, a woman in her thirties in a cream tank top and pink shorts, ryding a ${BIKE}. Seen from the side, facing left, leaning into the pedals with effort. She and the bike fill the lower half of the frame, on a flat dark navy ground, fully visible. Behind her a large flat hot pink sun disc sits low, with a few navy and lavender palm silhouettes. The top half of the frame is empty plain deep navy with only a few very faint thin lavender lines, like streets on a city map.`,
  },
  'lean-front': {
    size: '1536x1536',
    raw: true,
    prompt: `An adult man in a plain hot pink t-shirt and navy shorts sitting perfectly upright and symmetrical on a ${BIKE}, seen from exactly the front, facing the viewer, calm focused expression, short dark hair. Both hands hold the two ends of a wide upright handlebar at hip height, arms slightly bent, elbows pointing outward and clearly separated from his torso, so there is empty space between each arm and his body. Both knees are visible either side of the slim bike frame. Whole figure and whole bike visible, centered, with margin on all sides. Plain flat navy background with nothing else in it.`,
  },
  'room-plate': {
    size: '1536x1024',
    raw: true,
    prompt: `Living room at night, straight-on frontal view of the back wall, no people and no exercise equipment. On the left third: a large television mounted flat on the wall, exactly rectangular and parallel to the picture plane, its screen a plain uniform dark navy rectangle, above a long low media shelf holding one generic plain cream game console box. On the right half: a large sliding window showing navy palm silhouettes and a low hot pink sun over water. The entire lower part and the right half of the floor are empty open floor, plain navy with one flat lavender rug. A small potted plant at the far right edge. Calm, wide, uncluttered.`,
  },
  pedal: {
    size: '1536x1024',
    prompt: `Close-up side view of an adult ryder's lower legs and cream sneakers on the two pedals of a ${BIKE}. The crank and round flywheel housing are centered. One pink arc sweeps around the crank to suggest rotation. Plain navy background with a few faint lavender street-map lines.`,
  },
  lean: {
    size: '1536x1024',
    prompt: `Three-quarter front view from slightly behind and to the side of an adult man in a pink t-shirt sitting on a ${BIKE}. Directly in front of the handlebar, centered on the bike and facing him, is a plain laptop on a stand at his eye level with its webcam pointed at him. His whole upper body leans clearly to one side, about 20 degrees, while the bike itself stays upright. The laptop screen shows only an abstract cream road curving in the same direction through navy land under a pink sun. Plain navy room with a few faint lavender street-map lines on the wall and one palm silhouette.`,
  },
  room: {
    size: '1536x1024',
    prompt: `Living room at night with no people: a ${BIKE} facing a small desk with a plain unbranded laptop whose lid is open, and across the room a low shelf with a generic plain cream game console box beside a television that is switched off. A thin pink line runs along the floor from the console to the laptop. Large window with palm silhouettes and a low pink sun disc. Calm, wide, architectural composition in navy and lavender.`,
  },
};

const wanted = process.argv.slice(2);
const names = wanted.length ? wanted : Object.keys(PIECES);
await mkdir(new URL('.art-raw/', root), { recursive: true });
await mkdir(new URL('src/assets/art/', root), { recursive: true });

await Promise.all(
  names.map(async (name) => {
    const { size, prompt } = PIECES[name];
    const res = await fetch('https://api.openai.com/v1/images/generations', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${env.OPENAI_API_KEY}` },
      body: JSON.stringify({ model, quality, size, prompt: `${prompt}\n\n${STYLE}` }),
    });
    const json = await res.json();
    if (!res.ok) throw new Error(`${name}: ${res.status} ${json.error?.code ?? ''} ${json.error?.type ?? ''}`);
    const png = Buffer.from(json.data[0].b64_json, 'base64');
    await writeFile(new URL(`.art-raw/${name}${suffix}.png`, root), png);
    if (!suffix && !PIECES[name].raw) {
      // The model renders navy a little bluer than the page; lift it toward #2B2D5E.
      await sharp(png).removeAlpha().linear([0.95, 0.93, 0.95], [12, 13, 8]).webp({ quality: 82, effort: 6 }).toFile(new URL(`src/assets/art/${name}.webp`, root).pathname);
    }
    console.log(`${name}${suffix}: ${model} ${quality} ${size}`);
  }),
);
