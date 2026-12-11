#!/usr/bin/env node
// Apple's documentation as data: the exact declaration of a symbol and the iOS it needs. Public pages, nothing of ours is sent.
//   node scripts/typecheck/apple.mjs swiftui 'view/badge(_:)' 'list' ...     prints the declarations (all overloads of a name)
//   node scripts/typecheck/apple.mjs swiftui --find scrollPosition           looks a name up in the index of the framework
// Pages are kept in the temporary folder of the system for a week.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const BASE = 'https://developer.apple.com/tutorials/data/';
const CACHE = path.join(os.tmpdir(), 'nutri-apple-docs');
const WEEK = 7 * 24 * 3600 * 1000;

async function load(p) {
  const file = path.join(CACHE, p.replace(/[^\w.()-]+/g, (c) => '~' + [...c].map((x) => x.charCodeAt(0).toString(16)).join('')) + '.json');
  if (fs.existsSync(file) && Date.now() - fs.statSync(file).mtimeMs < WEEK) return JSON.parse(fs.readFileSync(file, 'utf8'));
  for (let attempt = 0; ; attempt++) {
    try {
      const r = await fetch(BASE + p.split('/').map(encodeURIComponent).join('/').replaceAll('%3A', ':').replaceAll('%2C', ','));
      if (r.status === 404) return null;
      if (!r.ok) throw Error('HTTP ' + r.status);
      const text = await r.text();
      fs.mkdirSync(CACHE, { recursive: true });
      fs.writeFileSync(file, text);
      return JSON.parse(text);
    } catch (e) { if (attempt === 3) throw Error(`${p}: ${e.message}`); await new Promise((r) => setTimeout(r, 500 * 2 ** attempt)); }
  }
}

/** Every Swift symbol of a framework: Map from 'view/font(_:)' (lower case, without the hash of an overload) to its full paths. */
export async function index(module) {
  const json = await load('index/' + module.toLowerCase());
  if (!json) throw Error('Apple has no framework ' + module);
  const found = new Map();
  (function walk(nodes) {
    for (const n of nodes ?? []) {
      const m = n.path?.match(/^\/documentation\/(.+)$/);
      if (m) { const key = m[1].replace(/-[0-9a-z]{4,6}$/, ''); if (!found.has(key)) found.set(key, new Set()); found.get(key).add(m[1]); }
      walk(n.children);
    }
  })(json.interfaceLanguages.swift);
  return found;
}

/** { path, kind, ios, deprecated, beta, declarations: [String], constraints } or null */
export async function symbol(fullPath) {
  const j = await load('documentation/' + fullPath + '.json');
  if (!j) return null;
  const text = (parts) => (parts ?? []).map((t) => t.text ?? t.code ?? '').join('').replace(/\s+/g, ' ').trim();
  const sections = (j.primaryContentSections ?? []).filter((s) => s.kind === 'declarations').flatMap((s) => s.declarations);
  const ios = (j.metadata.platforms ?? []).find((p) => p.name === 'iOS');
  return {
    path: fullPath, kind: j.metadata.symbolKind ?? j.metadata.roleHeading, title: j.metadata.title,
    ios: ios?.introducedAt ?? null, deprecated: ios?.deprecatedAt ?? (ios?.deprecated ? 'yes' : null), beta: !!ios?.beta,
    declarations: sections.filter((d) => !d.languages || d.languages.includes('swift')).map((d) => text(d.tokens)),
    constraints: text(j.metadata.conformance?.constraints), topics: (j.topicSections ?? []).flatMap((s) => s.identifiers ?? []),
  };
}

export async function pool(items, work, size = 16) {
  const results = []; let next = 0;
  await Promise.all(Array.from({ length: size }, async () => { while (next < items.length) { const i = next++; results[i] = await work(items[i]); } }));
  return results;
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [module, ...names] = process.argv.slice(2);
  if (!module || !names.length) { console.error('node scripts/typecheck/apple.mjs <framework> <symbol>... | --find <text>'); process.exit(2); }
  const all = await index(module), prefix = module.toLowerCase() + '/';
  if (names[0] === '--find') {
    for (const key of all.keys()) if (key.includes(names[1].toLowerCase())) console.log(key.slice(prefix.length));
  } else {
    const wanted = names.flatMap((n) => {
      const key = prefix + n.toLowerCase();
      // Pages outside the index exist too: try the path itself.
      return [...(all.get(key) ?? [key])];
    });
    for (const [i, s] of (await pool(wanted, symbol)).entries()) {
      if (!s) { console.log(`-- ${wanted[i]}: no such page`); continue; }
      console.log(`## ${s.path}  [iOS ${s.ios ?? '-'}${s.deprecated ? ', DEPRECATED ' + s.deprecated : ''}${s.beta ? ', beta' : ''}]${s.constraints ? '  when ' + s.constraints : ''}`);
      for (const d of s.declarations) console.log('   ' + d);
    }
  }
}
