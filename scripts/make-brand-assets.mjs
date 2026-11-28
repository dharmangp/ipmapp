// Builds PNG brand assets from brand/ipmapp-logo.webp.
// - brand/ipmapp-logo.png          full logo, lossless
// - brand/ipmapp-icon-1024.png     "P" mark only, centred on white, ~80% height
//   (source has a transparent background; the full logo PNG keeps that transparency)
// - brand/ipmapp-icon-fg-1024.png  "P" mark on transparent, ~66% scale (Android adaptive foreground)
// - brand/ipmapp-mark-512.png      "P" mark, tight crop, transparent (in-app headers)
// The mark is located automatically: the largest run of non-white rows above the wordmark.
import sharp from 'sharp';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const src = path.join(root, 'brand', 'ipmapp-logo.webp');
const out = (name) => path.join(root, 'brand', name);

// The source logo has a transparent background: a pixel is "ink" when it is mostly opaque.
const ALPHA_THRESHOLD = 40;

async function findMarkBox() {
  const { data, info } = await sharp(src).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const { width, height, channels } = info;
  const isInk = (x, y) => data[(y * width + x) * channels + 3] > ALPHA_THRESHOLD;
  const rowHasInk = [];
  for (let y = 0; y < height; y++) {
    let ink = false;
    for (let x = 0; x < width && !ink; x++) ink = isInk(x, y);
    rowHasInk.push(ink);
  }
  // Group rows into bands of ink; the mark is the tallest band, the wordmark is the band below it.
  const bands = [];
  let start = -1;
  for (let y = 0; y <= height; y++) {
    const ink = y < height && rowHasInk[y];
    if (ink && start < 0) start = y;
    if (!ink && start >= 0) { bands.push([start, y - 1]); start = -1; }
  }
  const mark = bands.reduce((a, b) => (b[1] - b[0] > a[1] - a[0] ? b : a));
  let left = width, right = 0;
  for (let y = mark[0]; y <= mark[1]; y++) {
    for (let x = 0; x < width; x++) if (isInk(x, y)) { left = Math.min(left, x); right = Math.max(right, x); }
  }
  return { left, top: mark[0], width: right - left + 1, height: mark[1] - mark[0] + 1, bands };
}

async function main() {
  await sharp(src).png().toFile(out('ipmapp-logo.png'));

  const box = await findMarkBox();
  console.log('ink bands (rows):', JSON.stringify(box.bands), 'mark box:', JSON.stringify({ ...box, bands: undefined }));
  const mark = await sharp(src).extract({ left: box.left, top: box.top, width: box.width, height: box.height }).png().toBuffer();

  const SIZE = 1024;
  const placeOn = async (scale, background) => {
    const target = Math.round(SIZE * scale);
    const resized = await sharp(mark).resize({ width: target, height: target, fit: 'inside' }).png().toBuffer();
    const meta = await sharp(resized).metadata();
    return sharp({ create: { width: SIZE, height: SIZE, channels: 4, background } })
      .composite([{ input: resized, left: Math.round((SIZE - meta.width) / 2), top: Math.round((SIZE - meta.height) / 2) }])
      .png();
  };

  await (await placeOn(0.8, { r: 255, g: 255, b: 255, alpha: 1 })).toFile(out('ipmapp-icon-1024.png'));

  // Transparent foreground: the mark is already on a transparent background.
  const target = Math.round(SIZE * 0.66);
  const fg = await sharp(mark).resize({ width: target, height: target, fit: 'inside' }).png().toBuffer();
  const fgMeta = await sharp(fg).metadata();
  await sharp({ create: { width: SIZE, height: SIZE, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } })
    .composite([{ input: fg, left: Math.round((SIZE - fgMeta.width) / 2), top: Math.round((SIZE - fgMeta.height) / 2) }])
    .png()
    .toFile(out('ipmapp-icon-fg-1024.png'));

  // Tight-cropped mark on transparent, for in-app headers (the wordmark is set as text so it
  // follows light/dark theme colours).
  await sharp(mark).resize({ height: 512, fit: 'inside' }).png().toFile(out('ipmapp-mark-512.png'));

  console.log('wrote ipmapp-logo.png, ipmapp-icon-1024.png, ipmapp-icon-fg-1024.png, ipmapp-mark-512.png');
}

main().catch((e) => { console.error(e); process.exit(1); });
