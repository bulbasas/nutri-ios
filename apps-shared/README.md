# What the apps of nutri share

Both apps are made from these files, so a color, a picture or a word is changed in one place. Nothing here is compiled; the scripts of each app turn it into what its platform wants and can check that it is up to date.

| Path | What |
|---|---|
| `tokens.json` | colors, spacing, corners, line widths, the sizes of the numbers, movement |
| `icon.svg` | the icon of the app, 1024 × 1024; its parts have the ids `field`, `track`, `arc`, `cuts`, `leaf`, `stem`, `veins` |
| `art/` | the drawings: square, transparent PNG or WebP; `welcome.jpg` is the wide picture of the first screen |
| `i18n/*.json` | the texts in English, Russian and Lithuanian |
| `package.json` | `sharp`, the picture library of the scripts: `npm ci --prefix apps-shared` |

For iPhone: `node ios-app/scripts/assets.mjs` and `node ios-app/scripts/l10n.mjs`; with `--check` they change nothing.

## tokens.json

- `colors`: `light`, `dark` and, where Increase Contrast changes something, `lightHighContrast` and `darkHighContrast`; always `#RRGGBB`. Screens name the role, never the value.
- `space`, `radius`, `rule`: `value` in points (iPhone) or dp (Android).
- `numbers`: `size` in points or sp, `weight` as in CSS (500 to 800). Numbers are rounded, with digits of equal width, and grow with the text size of the system.
- `motion`: `easeOut` is a duration in seconds; `spring` has `response` (seconds) and `damping` (a share of the critical one). For a spring given by its stiffness that is (2π / response)² at mass 1.
- `use` says what it is for, in one sentence. It becomes the comment in the code.

## i18n

One object per file, split by screen; the same key may stand in two files only with the same translation.

```json
{
  "Log it?": { "ru": "Записать?", "lt": "Įrašyti?" },
  "%lld grams": {
    "en": { "one": "%lld gram", "other": "%lld grams" },
    "ru": { "one": "…", "few": "…", "many": "…", "other": "…" },
    "lt": { "one": "…", "few": "…", "many": "…", "other": "…" }
  },
  "_verbatim": ["Apple", "Google"]
}
```

- The key is the English text itself. `en` stands there only when the number changes the words.
- Placeholders: `%lld` a whole number, `%@` a text, `%lf` a fraction; `%2$@` when the order differs; `%%` is a percent sign next to a placeholder. On Android they are `%d`, `%s`, `%f`.
- `_verbatim`: the same in every language.
- Only what both apps may say is here. The permission texts and the phrases for Siri are in `ios-app/i18n`; words that only Android needs belong to the Android app.

## The four signs

The language of the product, the same everywhere:

| Sign | Meaning |
|---|---|
| `≈` | an estimate: an AI or a person named the number by eye |
| `≥` | at least: some entries do not know this value. What remains has `≤` |
| `—` | unknown. Zero is written only when it is zero |
| `◆` | an AI connection wrote this entry |
