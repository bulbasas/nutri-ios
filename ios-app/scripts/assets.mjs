#!/usr/bin/env node
// Makes the asset catalogs and Shared/Tokens.swift from ../apps-shared, what both apps have in common: the colors and sizes of tokens.json, icon.svg
// and the pictures of art/ (an asset catalog takes no WebP).
//   node scripts/assets.mjs            writes Nutri/Resources/{Assets,Theme}.xcassets and Shared/Tokens.swift
//   node scripts/assets.mjs --check    changes nothing, fails when they differ from apps-shared
// Assets.xcassets (the icon, the pictures) belongs to the app; Theme.xcassets (colors, the small glyph) to the app and the widgets.
// The PNGs need sharp: `npm ci --prefix ../apps-shared` once; --check works without it.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..'), shared = path.join(root, '../apps-shared');
const check = process.argv.includes('--check');
const problems = [];

const tokens = JSON.parse(fs.readFileSync(path.join(shared, 'tokens.json'), 'utf8'));
for (const [name, c] of Object.entries(tokens.colors)) {
  for (const hex of [c.light, c.dark, ...(c.lightHighContrast || c.darkHighContrast ? [c.lightHighContrast, c.darkHighContrast] : [])]) {
    if (!/^#[0-9A-F]{6}$/.test(hex)) throw Error(`tokens.json, ${name}: ${hex} is not a color like #12ABEF`);
  }
}

const info = { author: 'xcode', version: 1 };
const dark = { appearance: 'luminosity', value: 'dark' }, contrast = { appearance: 'contrast', value: 'high' };
function colorSet({ light, dark: night, lightHighContrast: lightHigh, darkHighContrast: nightHigh }) {
  const entry = (hex, ...appearances) => ({
    ...(appearances.length ? { appearances } : {}),
    color: { 'color-space': 'srgb', components: { alpha: '1.000', red: `0x${hex.slice(1, 3)}`, green: `0x${hex.slice(3, 5)}`, blue: `0x${hex.slice(5, 7)}` } },
    idiom: 'universal',
  });
  return { colors: [entry(light), entry(night, dark), ...(lightHigh ? [entry(lightHigh, contrast), entry(nightHigh, dark, contrast)] : [])], info };
}

function put(file, content) {
  const full = path.join(root, file), old = fs.existsSync(full) ? fs.readFileSync(full, 'utf8').replaceAll('\r', '') : null;
  if (old === content) return;
  if (check) { problems.push(`${file}: ${old === null ? 'missing' : 'differs'}, run node scripts/assets.mjs`); return; }
  fs.mkdirSync(path.dirname(full), { recursive: true });
  fs.writeFileSync(full, content);
}
const json = (o) => JSON.stringify(o, null, 2) + '\n';

const APP = 'Nutri/Resources/Assets.xcassets', THEME = 'Nutri/Resources/Theme.xcassets';
put(`${APP}/Contents.json`, json({ info }));
put(`${THEME}/Contents.json`, json({ info }));
for (const [name, color] of Object.entries(tokens.colors)) put(`${THEME}/${name}.colorset/Contents.json`, json(colorSet(color)));

// ---------- the same names in Swift ----------
const WEIGHTS = { 500: '.medium', 600: '.semibold', 700: '.bold', 800: '.heavy' };
const group = (head, entries, line) => [`${head} {`, ...Object.entries(entries).flatMap(([name, t]) => [...(t.use ? [`    /// ${t.use}`] : []), `    ${line(name, t)}`]), '}', ''].join('\n');
const cases = (name, type, value) => [`    var ${name}: ${type} {`, '        switch self {', ...Object.entries(tokens.numbers).map(([n, t]) => `        case .${n}: ${value(t)}`), '        }', '    }'].join('\n');
const size = (name, t) => `static let ${name}: CGFloat = ${t.value}`;
put('Shared/Tokens.swift', [
  '// Made by scripts/assets.mjs from apps-shared/tokens.json, which the Android app reads too. Do not edit.',
  'import SwiftUI\n',
  '/// Colors by role. The values live in Theme.xcassets (light, dark and Increase Contrast).',
  group('enum Theme', tokens.colors, (name) => `static let ${name} = Color("${name}")`),
  '/// The 4-point grid.',
  group('enum Space', tokens.space, size),
  group('enum Radius', tokens.radius, size),
  '/// Line widths. There are no strong lines around things.',
  group('enum Rule', tokens.rule, size),
  `extension NumberStyle {\n${cases('size', 'CGFloat', (t) => t.size)}\n${cases('weight', 'Font.Weight', (t) => WEIGHTS[t.weight])}\n}\n`,
  group('extension Motion', tokens.motion, (name, t) => `static let ${name} = Animation.${t.spring ? `spring(response: ${t.spring.response}, dampingFraction: ${t.spring.damping})` : `easeOut(duration: ${t.easeOut})`}`),
].join('\n').trimEnd() + '\n');

// ---------- the icon ----------
const svg = fs.readFileSync(path.join(shared, 'icon.svg'), 'utf8').replaceAll('\r', '');
/** Other colors for the elements with these ids; null takes the element away. */
const paint = (colors) => Object.entries(colors).reduce((s, [id, color]) => {
  const element = new RegExp(` *<\\w+ id="${id}"[^>]*/>\\n`);
  if (!element.test(s)) throw Error(`icon.svg: no element "${id}"`);
  return s.replace(element, (tag) => (color ? tag.replace(/(fill|stroke)="(?!none)[^"]*"( stroke-opacity="[^"]*")?/, `$1="${color}"`) : ''));
}, svg);
const variants = {
  // The App Store takes this one: opaque, no alpha channel.
  'AppIcon.png': { svg, opaque: true },
  // Without the field: iOS puts its own dark background behind it.
  'AppIcon-dark.png': { svg: paint({ field: null, cuts: null, track: '#4A4F4B' }), opaque: false },
  // Grayscale: iOS turns brightness into the tint the person chose.
  'AppIcon-tinted.png': { svg: paint({ field: '#000000', track: '#3A3A3A', arc: '#D8D8D8', cuts: '#000000', leaf: '#FFFFFF', stem: '#000000', veins: '#000000' }), opaque: true },
};
const ICON = `${APP}/AppIcon.appiconset`;
const image = (filename, value) => ({ ...(value ? { appearances: [{ appearance: 'luminosity', value }] } : {}), filename, idiom: 'universal', platform: 'ios', size: '1024x1024' });
put(`${ICON}/Contents.json`, json({ images: [image('AppIcon.png'), image('AppIcon-dark.png', 'dark'), image('AppIcon-tinted.png', 'tinted')], info }));
// The same picture as a vector, for the sign-in screen and the widgets; the view rounds its corners.
put(`${THEME}/appGlyph.imageset/appGlyph.svg`, svg);
put(`${THEME}/appGlyph.imageset/Contents.json`, json({ images: [{ filename: 'appGlyph.svg', idiom: 'universal' }], info, properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'original' } }));

// ---------- the pictures ----------
// One file for all screens, at 3x: 48 points next to a heading, 96 on an empty screen and over a form.
const SMALL = 48 * 3, LARGE = 96 * 3;
const PICTURES = [
  ...['meal-breakfast', 'meal-lunch', 'meal-dinner', 'meal-snack', 'exercise', 'empty-plate', 'weight'].map((name) => ({ name, from: `art/${name}.webp`, side: SMALL })),
  ...['plan-balanced', 'plan-protein', 'plan-lowcarb', 'plan-keto', 'medal', 'vitamins'].map((name) => ({ name, from: `art/${name}.png`, side: SMALL })),
  ...['goal', 'ai-note', 'recipes', 'barcode', 'photo'].map((name) => ({ name, from: `art/${name}.png`, side: LARGE })),
];
// The still life of the sign-in screen: its lower part, without the empty field above. Its ground (#F5F2EB) is moved to `bg`, so that no edge
// shows in the light look.
const WELCOME = { name: 'welcome', from: `art/welcome.jpg`, part: { left: 200, top: 270, width: 944, height: 450 }, ground: ['#F5F2EB', tokens.colors.bg.light] };
const pictureFile = (name, type = 'png') => `${APP}/${name}.imageset/${name}.${type}`;
for (const file of [...PICTURES.map((p) => `${p.name}.png`), `${WELCOME.name}.jpg`]) {
  put(`${APP}/${file.split('.')[0]}.imageset/Contents.json`, json({ images: [1, 2, 3].map((x) => ({ ...(x === 3 ? { filename: file } : {}), idiom: 'universal', scale: `${x}x` })), info }));
}

if (check) {
  const look = (file, side, opaque) => {
    const full = path.join(root, file);
    if (!fs.existsSync(full)) { problems.push(`${file}: missing, run node scripts/assets.mjs`); return; }
    const b = fs.readFileSync(full);
    const width = b.readUInt32BE(16), height = b.readUInt32BE(20), alpha = b[25] === 4 || b[25] === 6;
    if (width !== side || height !== side) problems.push(`${file}: ${width}x${height}, ${side}x${side} expected`);
    if (alpha === opaque) problems.push(`${file}: ${opaque ? 'must have no alpha channel' : 'must be transparent around the figure'}`);
  };
  for (const [file, { opaque }] of Object.entries(variants)) look(`${ICON}/${file}`, 1024, opaque);
  for (const { name, side } of PICTURES) look(pictureFile(name), side, false);
  const welcome = path.join(root, pictureFile(WELCOME.name, 'jpg'));
  if (!fs.existsSync(welcome)) problems.push(`${pictureFile(WELCOME.name, 'jpg')}: missing, run node scripts/assets.mjs`);
  else {
    // The size stands in the frame header of a JPEG, after the marker C0 (or C2 of a progressive one).
    const b = fs.readFileSync(welcome);
    let at = 2;
    while (at + 9 < b.length && b[at + 1] !== 0xc0 && b[at + 1] !== 0xc2) at += 2 + b.readUInt16BE(at + 2);
    const height = b.readUInt16BE(at + 5), width = b.readUInt16BE(at + 7), { part } = WELCOME;
    if (width !== part.width || height !== part.height) problems.push(`${pictureFile(WELCOME.name, 'jpg')}: ${width}x${height}, ${part.width}x${part.height} expected`);
  }
} else {
  const sharp = createRequire(path.join(shared, 'package.json'))('sharp');
  for (const [file, { svg: source, opaque }] of Object.entries(variants)) {
    let picture = sharp(Buffer.from(source)).resize(1024, 1024).toColourspace('srgb');
    if (opaque) picture = picture.flatten({ background: '#000000' }).removeAlpha();
    await picture.png({ compressionLevel: 9 }).toFile(path.join(root, ICON, file));
  }
  for (const { name, from, side } of PICTURES) {
    await sharp(path.join(shared, from)).resize(side, side).ensureAlpha().png({ compressionLevel: 9 }).toFile(path.join(root, pictureFile(name)));
  }
  const channels = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)), [was, is] = WELCOME.ground.map(channels);
  await sharp(path.join(shared, WELCOME.from)).extract(WELCOME.part).linear(is.map((v, i) => v / was[i]), [0, 0, 0]).jpeg({ quality: 88 })
    .toFile(path.join(root, pictureFile(WELCOME.name, 'jpg')));
}

if (problems.length) { console.error(problems.join('\n')); process.exit(1); }
console.log(`${check ? 'checked' : 'wrote'} ${Object.keys(tokens.colors).length} colors, the icon and ${PICTURES.length + 1} pictures`);
