// Writes the favicon, touch icon, map texture and Open Graph image to public/.
import { writeFile } from 'node:fs/promises';
import sharp from 'sharp';
import { dottedR, wordmark, PINK } from '../src/lib/wordmark.mjs';

const root = new URL('../', import.meta.url);
const pub = (f) => new URL(`public/${f}`, root).pathname;

const icon = (radius) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128"><rect width="128" height="128" rx="${radius}" fill="#2B2D5E"/><g transform="translate(43 21) scale(1.28)">${dottedR}</g></svg>`;
await writeFile(pub('favicon.svg'), icon(28));
await sharp(Buffer.from(icon(0)), { density: 300 }).resize(180).png().toFile(pub('apple-touch-icon.png'));

// Street map. Avenues start and end at the same x, and each street ends at the
// height where the next one starts, so the tile repeats in both directions.
const W = 1440, H = 1600, step = 200;
const lines = [];
for (const [x, bend] of [[90, 30], [330, 44], [610, 36], [850, 50], [1190, 28]]) {
  lines.push(`M${x} 0C${x + bend} ${H * 0.3} ${x + bend} ${H * 0.45} ${x + 12} ${H / 2}S${x - bend} ${H * 0.7} ${x} ${H}`);
}
for (let y = 0; y <= H + step; y += step) {
  const k = 30 + ((y / step) * 37) % 60;
  lines.push(`M0 ${y}C${W * 0.35} ${y - k} ${W * 0.6} ${y - step + k} ${W} ${y - step}`);
}
const blocks = [];
for (const [c, r] of [[0,0],[2,0],[0,1],[1,1],[2,1],[3,1],[0,2],[1,2],[3,2],[1,3],[3,3],[0,4],[2,4],[3,4],[2,5],[3,5]]) {
  const x = 880 + c * 118, y = 380 + r * 170;
  blocks.push(`M${x + 6} ${y + 166}L${x} ${y}L${x + 114} ${y + 9}`);
}
const park = 'M240 470C240 330 330 300 560 300C690 300 700 450 560 486C420 508 290 522 240 470Z';
await writeFile(
  pub('map.svg'),
  `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><path d="${lines.join('')}${blocks.join('')}${park}" fill="none" stroke="#8A8FD6" stroke-opacity=".14" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
);

const mark = wordmark.stacked;
const og = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630"><rect x="24" y="24" width="1152" height="582" rx="32" fill="none" stroke="${PINK}" stroke-width="6"/><g transform="translate(84 180) scale(.92)">${mark.body}</g></svg>`;
await sharp(new URL('src/assets/art/hero.webp', root).pathname)
  .resize(1200, 630, { fit: 'cover', position: 'right' })
  .composite([{ input: Buffer.from(og) }])
  .jpeg({ quality: 86, mozjpeg: true })
  .toFile(pub('og.jpg'));
