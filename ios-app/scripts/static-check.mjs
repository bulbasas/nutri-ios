#!/usr/bin/env node
// What can be checked without a Mac: run it before every commit; CI does too.
//   node scripts/static-check.mjs             everything must be in place
//   node scripts/static-check.mjs --partial   while the app is being written: folders that do not exist yet and unused translations are not errors
//
// 1. Every .swift file is in exactly the targets its folder says, and no target has two files of one name (Xcode refuses that).
// 2. Every text on the screen is in the catalog with en, ru and lt, and the catalogs are up to date (scripts/l10n.mjs).
// 3. No names of competitors, no medical promises.
// 4. The privacy manifest is in the app and in the widgets and names every "required reason" API the code uses.
// 5. Permission texts, versions, colors.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { build, LANGS } from './l10n.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const partial = process.argv.includes('--partial');
const errors = [], notes = [];
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8').replaceAll('\r', '');
const exists = (f) => fs.existsSync(path.join(root, f));
const SKIP = new Set(['.build', '.swiftpm', 'DerivedData', 'build', '.git', 'node_modules']);
function walk(dir) {
  if (!exists(dir)) return [];
  return fs.readdirSync(path.join(root, dir), { withFileTypes: true }).flatMap((e) => {
    const f = path.posix.join(dir, e.name);
    return e.isDirectory() ? (SKIP.has(e.name) || e.name.endsWith('.xcodeproj') ? [] : walk(f)) : [f];
  });
}
// scripts/typecheck has stubs of Apple's frameworks: not a part of the app.
const files = walk('.'), shared = walk('../apps-shared'), swift = files.filter((f) => f.endsWith('.swift') && !f.startsWith('scripts/typecheck/'));

// ---------- 1. targets ----------
// Reads only the part of YAML project.yml uses for sources; anything else there is an error, not a silent skip.
const spec = read('project.yml').replace(/^\s*#.*\n/gm, '');
const targets = {};
const tree = spec.match(/^targets:\n([\s\S]*?)(?=^\S)/m)?.[1] ?? '';
for (const [, name, config] of tree.matchAll(/^ {2}(\w+):\n([\s\S]*?)(?=^ {2}\w+:|(?![\s\S]))/gm)) {
  const block = (key) => config.match(new RegExp(`^ {4}${key}:\\n([\\s\\S]*?)(?=^ {4}\\S|(?![\\s\\S]))`, 'm'))?.[1] ?? '';
  const sources = [];
  for (const line of block('sources').replace(/^ *#.*\n/gm, '').split('\n').map((s) => s.trim()).filter(Boolean)) {
    if (line.startsWith('- path: ')) sources.push({ path: line.slice(8), excludes: [] });
    else if (line.startsWith('excludes: [')) sources.at(-1).excludes = line.slice(11, -1).split(',').map((s) => s.trim());
    else if (line === 'buildPhase: resources') sources.at(-1).resources = true;
    else throw Error(`project.yml, ${name}: static-check does not know the sources line "${line}"`);
  }
  targets[name] = { sources, info: block('info'), dependencies: block('dependencies') };
}
const WANT = ['Nutri', 'NutriTests', 'NutriUITests', 'NutriWidgets'];
if (Object.keys(targets).sort().join() !== WANT.join()) errors.push(`project.yml: targets ${Object.keys(targets)}, expected ${WANT}`);
const membership = {};
for (const [name, { sources }] of Object.entries(targets)) {
  const names = new Map();
  for (const s of sources) {
    if (!exists(s.path)) { (partial ? notes : errors).push(`project.yml, ${name}: ${s.path} does not exist`); continue; }
    const inside = files.filter((f) => (f === s.path || f.startsWith(s.path + '/')) && !s.excludes.some((x) => f === `${s.path}/${x}` || f.startsWith(`${s.path}/${x}/`)));
    for (const f of inside.filter((f) => f.endsWith('.swift'))) {
      if (s.resources) errors.push(`${f}: Swift among the resources of ${name}`);
      (membership[f] ??= []).push(name);
      const base = path.posix.basename(f);
      if (names.has(base)) errors.push(`${name}: two files named ${base}: ${names.get(base)} and ${f}`);
      names.set(base, f);
    }
  }
  if (!sources.some((s) => exists(s.path) && files.some((f) => f.startsWith(s.path + '/') && f.endsWith('.swift')))) notes.push(`${name}: no Swift files yet`);
}
// Files outside Shared/ that the widgets need as well.
const ALSO_IN_WIDGETS = ['Nutri/Platform/StorageFolders.swift'];
for (const f of swift) {
  const dir = f.split('/')[0];
  const want = ALSO_IN_WIDGETS.includes(f) ? ['Nutri', 'NutriWidgets'] : { NutriKit: [], Shared: ['Nutri', 'NutriWidgets'] }[dir] ?? (WANT.includes(dir) ? [dir] : null);
  if (!want) errors.push(`${f}: no target takes files of ${dir}/`);
  else if ((membership[f] ?? []).sort().join() !== want.join()) errors.push(`${f}: in [${membership[f] ?? ''}], expected [${want}]`);
}

// ---------- 2. texts ----------
const catalogs = build(errors);
const texts = catalogs.Localizable.strings;
try { execFileSync(process.execPath, [path.join(root, 'scripts/l10n.mjs'), '--check'], { stdio: 'pipe' }); } catch (e) { errors.push(String(e.stderr).trim()); }

/** The Swift literal that starts at `source[start]` (after the opening quote). Interpolations become {expression}. */
function literal(source, start) {
  const parts = [''];
  for (let i = start; i < source.length; i++) {
    const ch = source[i];
    if (ch === '"') return { parts, end: i };
    if (ch === '\n') return null;
    if (ch !== '\\') { parts[parts.length - 1] += ch; continue; }
    const next = source[++i];
    if (next === 'u') { const m = /^\{([0-9A-Fa-f]+)\}/.exec(source.slice(i + 1)); parts[parts.length - 1] += String.fromCodePoint(parseInt(m[1], 16)); i += m[0].length; continue; }
    if (next !== '(') { parts[parts.length - 1] += { n: '\n', t: '\t', 0: '\0' }[next] ?? next; continue; }
    let depth = 1, from = i + 1;
    while (depth && ++i < source.length) {
      if (source[i] === '"') { const inner = literal(source, i + 1); if (!inner) return null; i = inner.end; }
      else if (source[i] === '(') depth++;
      else if (source[i] === ')') depth--;
    }
    parts.push({ expression: source.slice(from, i).trim() }, '');
  }
  return null;
}
const escapeRegExp = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
/** The key in the catalog. Without a compiler the type of an interpolation is a guess: an obvious Int must be %lld, the rest may be any. */
function findKey(parts) {
  if (parts.length === 1) return Object.hasOwn(texts, parts[0]) ? parts[0] : null;
  const pattern = parts.map((p) => typeof p === 'string' ? escapeRegExp(p.replaceAll('%', '%%'))
    : /^(?:Int\(|whole\()|\.count$/.test(p.expression) ? '%lld' : '%(?:lld|@|lf)').join('');
  return Object.keys(texts).find((k) => new RegExp(`^${pattern}$`).test(k)) ?? null;
}
// SwiftUI and App Intents take their first text as a key to translate; `Text(verbatim:)` does not.
const CALLS = new RegExp(String.raw`(?:\b(?:Text|Label|Button|Toggle|Link|TextField|SecureField|Picker|Section|DatePicker|Stepper|Menu|NavigationLink|Tab|` +
  String.raw`LabeledContent|ProgressView|Gauge|DisclosureGroup|GroupBox|ContentUnavailableView|ShareLink|LocalizedStringKey|LocalizedStringResource|IntentDescription|IntentDialog|DisplayRepresentation|TypeDisplayRepresentation|Parameter)|` +
  String.raw`\.(?:navigationTitle|navigationBarTitle|accessibilityLabel|accessibilityHint|accessibilityValue|accessibilityAction|alert|confirmationDialog|help|` +
  String.raw`configurationDisplayName|description|displayName|navigationSubtitle|badge))\(\s*(?:(?:localized|named|title|name):\s*)?` +
  String.raw`|\bString\(\s*localized:\s*|\bprompt:\s*|\bshortTitle:\s*|: LocalizedStringResource\??\s*=\s*|: LocalizedStringKey\s*=\s*`, 'g');
/** Previews are not shipped: their sample texts need no translation. Blanked out, so that line numbers stay. */
function withoutPreviews(source) {
  for (let at; (at = source.search(/^(?:#Preview\b|(?:private )?struct \w+Preview\b)/m)) >= 0;) {
    const open = source.indexOf('{', at);
    let depth = 1, i = open;
    while (depth && ++i < source.length) {
      if (source[i] === '"') { const l = literal(source, i + 1); if (l) i = l.end; }
      else if (source[i] === '{') depth++;
      else if (source[i] === '}') depth--;
    }
    source = source.slice(0, at) + source.slice(at, i + 1).replace(/[^\n]/g, ' ') + source.slice(i + 1);
  }
  return source;
}
const used = new Set();
let literals = 0;
for (const f of swift.filter((f) => /^(Nutri|Shared|NutriWidgets)\//.test(f))) {
  const source = withoutPreviews(read(f).replace(/^\s*\/\/.*$/gm, (m) => ' '.repeat(m.length)));
  const check = (start) => {
    const l = literal(source, start);
    const where = `${f}:${source.slice(0, start).split('\n').length}`;
    if (!l) { errors.push(`${where}: a text over several lines, static-check cannot read it`); return start; }
    if (!l.parts.some((p) => typeof p === 'string' && /\p{L}/u.test(p))) return l.end;
    literals++;
    const key = findKey(l.parts), shown = l.parts.map((p) => typeof p === 'string' ? p : `\\(${p.expression})`).join('');
    if (!key) errors.push(`${where}: no translation of "${shown}"`);
    else {
      used.add(key);
      if (texts[key].shouldTranslate !== false && LANGS.some((x) => !texts[key].localizations[x])) errors.push(`${where}: "${shown}" is not complete`);
    }
    return l.end;
  };
  for (const call of source.matchAll(CALLS)) {
    let i = call.index + call[0].length;
    if (source[i] === '"') { check(i + 1); continue; }
    if (source.startsWith('verbatim:', i)) continue;
    // Text(isOn ? "On" : "Off"): both are keys. Looks only at the first argument.
    const argument = /^[^"(){},\n]*(?:\([^()"\n]*\)[^"(){},\n]*)*\? "/.exec(source.slice(i));
    if (argument) {
      const end = check(i + argument[0].length), other = /^\s*:\s*"/.exec(source.slice(end + 1));
      if (other) check(end + 1 + other[0].length);
    }
  }
}
const unused = Object.keys(texts).filter((k) => !used.has(k) && texts[k].shouldTranslate !== false);
if (unused.length) notes.push(`${unused.length} translations not found in the code by static-check: ${unused.slice(0, 8).map((k) => JSON.stringify(k)).join(', ')}${unused.length > 8 ? ' ...' : ''}`);

// What people say to Siri: the English phrases stand in the code and in i18n/AppShortcuts.json.
const spoken = [];
for (const f of swift) for (const [, list] of read(f).matchAll(/\bphrases: \[([\s\S]*?)\]/g)) spoken.push([...list.matchAll(/"(.*)"/g)].map((m) => m[1].replaceAll('\\(.applicationName)', '${applicationName}')));
const written = Object.values(catalogs.AppShortcuts.strings).map((s) => s.localizations.en?.stringSet.values ?? []);
for (const p of spoken) if (!written.some((w) => w.join('|') === p.join('|'))) errors.push(`i18n/AppShortcuts.json: the English phrases differ from the code: ${p.join(' | ')}`);
if (written.length !== spoken.length) errors.push(`i18n/AppShortcuts.json: ${written.length} shortcuts, in the code ${spoken.length}`);

// ---------- 3. words that must not appear ----------
// The dots keep this list itself out of a search for the names.
const COMPETITORS = ['life.sum', 'my.fitness.pal', 'ya.zio', 'crono.meter', 'fat.secret', 'macro.factor', 'food.noms', 'lose.it!', 'no.om', 'calorie.cub', 'cal.. ai']
  .map((w) => new RegExp(`(?<![\\p{L}])${escapeRegExp(w.replaceAll('.', ''))}(?![\\p{L}])`, 'iu'));
const MEDICAL = /\b(?:cures?|cured|heals?|diagnos\w*|treats?|treatments?|therap\w*|prevents? (?:disease|diabetes|cancer)|(?<!not )medical advice|doctor.approved|clinically|guaranteed)\b|лечени|лечит|вылечи|исцел|диагно|терапи|гарантиру|клинически|предотвраща|gydym|gydo|išgyd|diagnoz|terapij|garantuo|kliniškai/iu;
for (const f of [...files, ...shared]) {
  if (!/\.(swift|json|yml|md|mjs|sh|plist|xcprivacy|xcstrings|svg|txt)$/.test(f) || /\/Fixtures\//.test(f)) continue;
  read(f).split('\n').forEach((line, i) => { for (const w of COMPETITORS) if (w.test(line)) errors.push(`${f}:${i + 1}: the name of a competitor: ${line.trim().slice(0, 100)}`); });
}
for (const [table, { strings }] of Object.entries(catalogs)) {
  for (const [key, entry] of Object.entries(strings)) {
    const all = [key, JSON.stringify(Object.values(entry.localizations ?? {}))].join(' ');
    if (MEDICAL.test(all)) errors.push(`${table} ${JSON.stringify(key)}: sounds like a medical promise: "${MEDICAL.exec(all)[0]}"`);
  }
}

// ---------- 4. the privacy manifest ----------
const PRIVACY = 'Nutri/Resources/PrivacyInfo.xcprivacy';
const manifest = exists(PRIVACY) ? read(PRIVACY) : '';
if (!manifest) errors.push(`${PRIVACY} is missing`);
for (const name of ['Nutri', 'NutriWidgets']) {
  if (!targets[name]?.sources.some((s) => s.path === PRIVACY && s.resources)) errors.push(`project.yml, ${name}: ${PRIVACY} must be there with buildPhase: resources`);
}
const REASONS = {
  UserDefaults: /\bUserDefaults\b|@AppStorage/,
  FileTimestamp: /\.(?:creationDate|modificationDate|contentModificationDate|creationDateKey|contentModificationDateKey|attributeModificationDateKey)\b|\b(?:f|l)?stat\(/,
  SystemBootTime: /\bsystemUptime\b|\bmach_absolute_time\b/,
  DiskSpace: /volumeAvailableCapacity|systemFreeSize|systemSize\b|\bstatv?fs\(/,
  ActiveKeyboards: /\bactiveInputModes\b/,
};
for (const [category, pattern] of Object.entries(REASONS)) {
  const where = swift.filter((f) => !/Tests\//.test(f) && pattern.test(read(f)));
  if (where.length && !manifest.includes(`NSPrivacyAccessedAPICategory${category}<`)) errors.push(`PrivacyInfo: ${category} is used in ${where[0]} and not declared`);
}

// ---------- 5. the rest of project.yml ----------
for (const [key, entry] of Object.entries(catalogs.InfoPlist.strings)) {
  // A YAML string in double quotes: \" is a quote and \\ a backslash.
  const inSpec = spec.match(new RegExp(`^ *${key}: "(.*)"$`, 'm'))?.[1].replace(/\\(["\\])/g, '$1');
  if (inSpec !== entry.localizations?.en?.stringUnit.value) errors.push(`${key}: the English text in project.yml and in i18n/InfoPlist.json differ`);
}
for (const key of ['NSHealthShareUsageDescription', 'NSHealthUpdateUsageDescription', 'NSCameraUsageDescription']) {
  if (!catalogs.InfoPlist.strings[key]) errors.push(`i18n/InfoPlist.json: ${key} is missing`);
}
for (const name of ['Nutri', 'NutriWidgets']) {
  for (const line of ['CFBundleShortVersionString: "$(MARKETING_VERSION)"', 'CFBundleVersion: "$(CURRENT_PROJECT_VERSION)"']) {
    if (!targets[name]?.info.includes(line)) errors.push(`project.yml, ${name}: ${line} is missing, App Store Connect wants equal versions`);
  }
}
const colors = new Set(files.map((f) => /Theme\.xcassets\/(\w+)\.colorset\//.exec(f)?.[1]).filter(Boolean));
for (const f of swift) for (const [, name] of read(f).matchAll(/\bColor\("(\w+)"/g)) if (!colors.has(name)) errors.push(`${f}: no color "${name}" in Theme.xcassets`);
try { execFileSync(process.execPath, [path.join(root, 'scripts/assets.mjs'), '--check'], { stdio: 'pipe' }); } catch (e) { errors.push(String(e.stderr).trim()); }

for (const n of notes) console.log('note: ' + n);
if (errors.length) { console.error([...new Set(errors)].join('\n')); console.error(`\n${new Set(errors).size} problems`); process.exit(1); }
console.log(`static checks passed: ${swift.length} Swift files, ${literals} texts in the code, ${Object.keys(texts).length} in the catalog`);
