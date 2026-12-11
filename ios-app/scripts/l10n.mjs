#!/usr/bin/env node
// Builds the String Catalogs from the translations and checks them. The catalogs are never edited by hand.
//   i18n/InfoPlist.json          -> Nutri/Resources/InfoPlist.xcstrings     (permission texts; "en" must repeat project.yml)
//   i18n/AppShortcuts.json       -> Nutri/Resources/AppShortcuts.xcstrings  (what people say to Siri: lists of phrases, en as in NutriShortcuts.swift)
//   ../apps-shared/i18n/*.json   -> Nutri/Resources/Localizable.xcstrings   (app and widgets; the Android app makes its texts of the same files)
//
// The key is the English text exactly as in Swift, with the placeholder the compiler makes of an interpolation:
// Int -> %lld, String -> %@, Double -> %lf; a real percent sign next to a placeholder is %%.
//   "Log it?": { "ru": "Записать?", "lt": "Įrašyti?" }
//   "%lld grams": { "en": {"one": "%lld gram", "other": "%lld grams"}, "ru": {"one", "few", "many", "other"}, "lt": {"one", "few", "many", "other"} }
//   "_verbatim": ["nutri", "EAN-13"]    the same in every language
// Two placeholders in another order: "%2$@ ... %1$lld".
//
//   node scripts/l10n.mjs              writes the catalogs
//   node scripts/l10n.mjs --check      changes nothing, fails when they differ or a text is not complete
//   node scripts/l10n.mjs --extracted build/l10n     on a Mac, after `xcodebuild -exportLocalizations -localizationPath build/l10n`:
//                                      what the compiler found in the code and the catalogs do not have (a wrong %lld or %@ shows up here)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const LANGS = ['ru', 'lt'];
const PLURALS = { en: ['one', 'other'], ru: ['one', 'few', 'many', 'other'], lt: ['one', 'few', 'many', 'other'] };
const SPEC = /%(?:(\d+)\$)?(lld|ld|lu|d|@|lf|f)/g;

/** The placeholders by position: "%2$@ %1$lld" and "%lld %@" are the same set. */
export function placeholders(text) {
  let next = 0;
  return [...text.replaceAll('%%', '').matchAll(SPEC)].map(([, at, type]) => `${at ?? ++next}:${type}`).sort().join(' ');
}

/** Siri has Russian and no Lithuanian: https://www.apple.com/ios/feature-availability/ */
const SIRI = ['en', 'ru'];
/** The phrases of one App Shortcut. The key is the first English one; another language may have more or fewer. Xcode writes the same shape. */
function phrases(id, key, entry, problems) {
  if (entry.en?.[0] !== key) problems.push(`${id}: the key must be the first English phrase`);
  for (const lang of new Set([...SIRI, ...Object.keys(entry)])) {
    if (!SIRI.includes(lang)) problems.push(`${id}: Siri does not speak ${lang}`);
    if (!entry[lang]?.length) problems.push(`${id}: no ${lang}`);
    for (const p of entry[lang] ?? []) if (p.split('${applicationName}').length !== 2) problems.push(`${id}: ${JSON.stringify(p)} must name the app once`);
  }
  return { extractionState: 'manual', localizations: Object.fromEntries(Object.entries(entry).map(([lang, values]) => [lang, { stringSet: { state: 'translated', values } }])) };
}

export function build(problems = []) {
  const texts = { AppShortcuts: {}, InfoPlist: {}, Localizable: {} };
  const files = ['i18n', '../apps-shared/i18n'].flatMap((dir) => fs.readdirSync(path.join(root, dir)).filter((n) => n.endsWith('.json')).sort().map((n) => [dir, n]));
  for (const [dir, name] of files) {
    const table = texts[name.slice(0, -5)] ?? texts.Localizable;
    const { _verbatim = [], ...entries } = JSON.parse(fs.readFileSync(path.join(root, dir, name), 'utf8'));
    for (const key of _verbatim) entries[key] = { verbatim: true };
    for (const [key, entry] of Object.entries(entries)) {
      if (table[key] && JSON.stringify(table[key]) !== JSON.stringify(entry)) problems.push(`${dir}/${name}: another translation of ${JSON.stringify(key)} is in a file before it`);
      table[key] = entry;
    }
  }
  const unit = (value) => ({ stringUnit: { state: 'translated', value } });
  const catalogs = {};
  for (const [table, entries] of Object.entries(texts)) {
    const strings = {};
    for (const key of Object.keys(entries).sort()) {
      const entry = entries[key], id = `${table} ${JSON.stringify(key)}`;
      if (table === 'AppShortcuts') { strings[key] = phrases(id, key, entry, problems); continue; }
      if (entry.verbatim) { strings[key] = { extractionState: 'manual', shouldTranslate: false }; continue; }
      const localizations = {}, want = placeholders(table === 'InfoPlist' ? '' : key);
      for (const lang of ['en', ...LANGS]) {
        const value = entry[lang];
        if (value === undefined) {
          if (lang !== 'en' || table === 'InfoPlist') problems.push(`${id}: no ${lang}`);
          continue;
        }
        const forms = typeof value === 'string' ? { '': value } : value;
        if (typeof value !== 'string') {
          const missing = PLURALS[lang].filter((c) => typeof value[c] !== 'string'), extra = Object.keys(value).filter((c) => !PLURALS[lang].includes(c));
          if (missing.length || extra.length) problems.push(`${id}: ${lang} plural needs ${PLURALS[lang].join(', ')}`);
        }
        for (const [form, text] of Object.entries(forms)) {
          if (!String(text).trim()) problems.push(`${id}: ${lang} is empty`);
          if (placeholders(String(text)) !== want) problems.push(`${id}: placeholders of ${lang} ${form} differ: ${JSON.stringify(text)}`);
        }
        localizations[lang] = typeof value === 'string' ? unit(value) : { variations: { plural: Object.fromEntries(PLURALS[lang].map((c) => [c, unit(value[c] ?? '')])) } };
      }
      strings[key] = { extractionState: 'manual', localizations };
    }
    catalogs[table] = { sourceLanguage: 'en', strings, version: '1.0' };
  }
  return catalogs;
}
export const catalogPath = (table) => path.join(root, `Nutri/Resources/${table}.xcstrings`);

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2), problems = [], catalogs = build(problems);
  if (args[0] === '--extracted') {
    const unescape = (s) => s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll('&#10;', '\n').replaceAll('&amp;', '&');
    const files = fs.readdirSync(args[1], { recursive: true }).filter((f) => String(f).endsWith('en.xliff'));
    if (!files.length) problems.push(`no en.xliff in ${args[1]}`);
    for (const f of files) {
      for (const [, original, body] of fs.readFileSync(path.join(args[1], String(f)), 'utf8').matchAll(/<file original="([^"]+)"([\s\S]*?)<\/file>/g)) {
        // Phrases come out one by one: static-check compares them with the code.
        if (original.includes('AppShortcuts')) continue;
        const table = original.includes('InfoPlist') ? 'InfoPlist' : 'Localizable';
        // "key|==|plural.one" is one form of a plural.
        for (const [, id] of body.matchAll(/<trans-unit id="([^"]*)"/g)) {
          const key = unescape(id).split('|==|')[0];
          // The name of the app is the same in every language.
          if (table === 'InfoPlist' && /^CFBundle(Display)?Name$/.test(key)) continue;
          if (!Object.hasOwn(catalogs[table].strings, key) && /\p{L}/u.test(key.replace(SPEC, ''))) problems.push(`in the code, not in i18n (${original}): ${JSON.stringify(key)}`);
        }
      }
    }
  } else {
    for (const [table, catalog] of Object.entries(catalogs)) {
      const file = catalogPath(table), content = JSON.stringify(catalog, null, 2) + '\n';
      const old = fs.existsSync(file) ? fs.readFileSync(file, 'utf8').replaceAll('\r', '') : '';
      if (args.includes('--check')) { if (old !== content) problems.push(`${table}.xcstrings is out of date: run node scripts/l10n.mjs`); }
      else if (old !== content) { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, content); }
    }
  }
  if (problems.length) { console.error([...new Set(problems)].join('\n')); process.exit(1); }
  console.log(Object.entries(catalogs).map(([t, c]) => `${t}: ${Object.keys(c.strings).length} texts`).join(', '));
}
