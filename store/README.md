# Goblin Shift — store materials

`listings.json` contains the title, subtitle, promotional text, short description and full description
for English, Spanish, Brazilian Portuguese, French, German and Italian. The intended
launch model is a single €1.99 purchase with no ads or in-app purchases; pricing is
configured in the store console, not in the game or translated copy.

The fields are bounded to 30 / 30 / 170 / 80 / 4,000 characters respectively. Promotional text is the App Store field above the description. Text was
translated in context and checked against the game's features. No native-speaker
review has been performed yet.

## Screenshots

### Raw game screens (localization review)

```sh
godot -- qa=locale_visuals
```

This captures 14 actual game screens per language under
`exports/store/screenshots/{en,es,pt_BR,fr,de,it}/`. QA uses a separate save file, so interrupted captures cannot
overwrite player progress. These are game-viewport previews for localization review, not store images.

### Store images (App Store and Google Play)

One command makes everything, in the 6 languages, from the project root (it opens a Godot window for about two
minutes, then composes in about 20 seconds):

```sh
tools/dev.sh tiendas            # Godot (raw material) + compositor
tools/dev.sh tiendas componer   # only the compositor, from the raw material already in exports/store/raw/
```

The design lives in `docs/arte/capturas-tienda.md`. 4 shots, one idea each: merge, boss, horde warning and chapters
(`01-merge`, `02-boss`, `03-horde`, `05-chapters`; shop, Endless and golden goblins were dropped on 2026-12-17 and the
numbers were not reused).

1. `godot -- qa=store_raw` (scenario `store_raw` of `src/qa/qa_runner.gd`) stages the 4 scenes with the real game and
   saves `exports/store/raw/<locale>/<NN-id>/`: `phone.png` (1032x2237), `tablet.png` (1560x2080), the crops of a 5x pass
   (`hero.png`, `callout.png`) and `rects.json`. Its checks print `[E2E] FAIL` if a scene does not show
   what it must (kills, forecast, banner...). To debug: `godot -- qa=store_raw raw_locale=en raw_scene=03`.
2. `tools/store_shots.py` (PIL + numpy) draws the wall, the pixel phone or tablet frame, the headline and the protagonists
   over each screen. It fails if a headline does not fit, a cell of `store/headlines.csv` is empty, the raw material is
   missing or has the wrong size, or an output is not exactly the right size and RGB with no alpha.
   `python3 tools/store_shots.py --locale en --shot 03` composes just a part and keeps the other outputs.

Output, under the gitignored `exports/store/` (a previous `appstore/`, `play/` and `contact/` are deleted first):

| Folder | Size | Upload to |
|---|---|---|
| `appstore/iphone-6.9/<locale>/NN-id.png` | 1320x2868 | App Store Connect, iPhone 6.9" display (portrait) |
| `appstore/ipad-13/<locale>/NN-id.png` | 2064x2752 | App Store Connect, iPad 13" display (portrait). Required before review when the app runs on iPad. The frame is a tablet one on purpose: an iPhone in an iPad shot is rejected (guideline 2.3.3) |
| `play/phone/<locale>/NN-id.png` | 1080x1920 | Play Console, Store listing, Phone screenshots |
| `play/feature-graphic.png` | 1024x500 | Play Console, Store listing, Feature graphic (one image, not localized) |
| `contact/{iphone-6.9,ipad-13,play-phone}.png` | 1/5 | Not uploaded: one row per language, one column per shot, for review |

`<locale>` is `en-US`, `es-ES`, `pt-BR`, `fr-FR`, `de-DE` or `it-IT`: in App Store Connect each folder goes to its
language; in Play Console, to the matching translation of the listing. Upload the 4 shots in numeric order.

#### Editing the headlines

`store/headlines.csv` has one row per shot and one column per language. A `|` is the line break (always two lines). Write
them in sentence case: the compositor upper-cases them. At most 16 characters per line is the aim; more than 19 makes the
compositor fail. In French put a no-break space (U+00A0) before ":". After editing, `tools/dev.sh tiendas componer`
re-renders everything (no Godot needed).

The shots are generated, never retouched by hand: edit the scene in `qa_runner.gd` or the layout in `store_shots.py` and
run the command again. Generated captures and APKs stay under the gitignored `exports/` directory.

## Privacy policy

Public URL for the Play Console privacy field:

https://covaga.xyz/goblin-shift-privacy/

The page lives on covaga.xyz, in the same app list as the other Covaga titles. It states that Goblin Shift is an offline paid game with no account, ads, analytics, or in-app purchases, and that progress, unlocks, local records, and audio/language settings stay on the device.

## Distribution notes

The displayed app name is **Goblin Shift**. The existing internal mobile identifier
`com.covagashi.goblinslayer2048` and save filename are retained so a debug update
preserves the current installation's progress. The GitHub repository URL is unchanged.

These materials are prepared locally, not published. Release signing, store-account
setup and music-license confirmation remain part of the separate publishing step.
