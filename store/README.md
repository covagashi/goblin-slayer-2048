# Goblin Shift — store materials

`listings.json` contains the title, subtitle, promotional text, short description and full description
for English, Spanish, Brazilian Portuguese, French, German and Italian. The intended
launch model is a single €1.99 purchase with no ads or in-app purchases; pricing is
configured in the store console, not in the game or translated copy.

The fields are bounded to 30 / 30 / 170 / 80 / 4,000 characters respectively. Promotional text is the App Store field above the description. Text was
translated in context and checked against the game's features. No native-speaker
review has been performed yet.

## Screenshots

Run from the project root with a graphical Godot session:

```sh
godot -- qa=locale_visuals
```

This captures 14 actual game screens per language under
`exports/store/screenshots/{en,es,pt_BR,fr,de,it}/`. QA uses a separate save file,
so interrupted captures cannot overwrite player progress. Use `menu.png`, `gameplay.png` and `upgrades.png` as the initial
store selection; the remaining images support localization review. Images contain
the localized interface itself, with no additional promotional text overlays.

The captures are game-viewport previews. App Store Connect screenshots are generated with:

```sh
godot -- qa=store_shots
```

That writes 10 screens in Spanish and English:

- iPhone 6.5-inch, 1284×2778: `exports/store/appstore/iphone-6.5/{es,en}/`
- iPad 13-inch, 2064×2752: `exports/store/appstore/ipad-13/{es,en}/`

The 13-inch set is the one App Store Connect requires before review when the app runs on iPad. Upload those PNGs to the iPad 13-inch screenshot slot (portrait). On a wide screen the phone layout stays centered on the stone floor, which is the framing in the iPad captures. Generated captures and APKs stay under the gitignored `exports/` directory.

## Privacy policy

Public URL for the Play Console privacy field:

https://covaga.xyz/goblin-shift-privacy/

The page lives on covaga.xyz, in the same app list as the other Covaga titles. It states that Goblin Shift is an offline paid game with no account, ads, analytics, or in-app purchases, and that progress, upgrades, local best times, and audio/language settings stay on the device.

## Distribution notes

The displayed app name is **Goblin Shift**. The existing internal mobile identifier
`com.covagashi.goblinslayer2048` and save filename are retained so a debug update
preserves the current installation's progress. The GitHub repository URL is unchanged.

These materials are prepared locally, not published. Release signing, store-account
setup and music-license confirmation remain part of the separate publishing step.
