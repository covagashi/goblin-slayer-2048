# Goblin Shift

**Swipe. Merge. Survive.** A tactical fantasy puzzle inspired by 2048.
Merge goblins to slay them. Built with **Godot 4.7** for **iOS & Android** (iPhone 16 portrait layout, expandable to other screens).

## Game Features

- **Merging is attacking**: each merge hits the goblin it creates. Kill it for gold and progress; the ones left alive hit back.
- **Story**: six short chapters (about 10 minutes each), each with a goal and a boss with its own power: Chief Snotnose, the Treasurer, the Shaman, the Poisoner, the Warlord and the Goblin King. Up to 3 stars per chapter. Chapter 1 is the tutorial.
- **Visible rules**: every goblin shows its health, and the horde countdown shows the damage it will deal ("3 moves · -5 HP").
- **Stars unlock items**: Potion and Sword from the start; Shield, Bomb, Poison, Rope and Fire Scroll with stars. Poison and Fire Scroll switch on and off with a tap.
- **Endless**: unlocked after chapter 3. No bosses and no end; the horde scales with every hit. Milestones give stars and unlock goblin skins; records are kept by score and by hordes survived.
- **Extras**: rare goblin faces, the ultra-rare Golden Goblin (10x gold), kill streaks, haptics, particles, screen shake.
- **Save anywhere**, **EN / ES / PT-BR / FR / DE / IT** translations, music and generated chiptune SFX. Offline, no ads, no account.

## 🛠️ Tech Stack

- **Engine**: Godot 4.7.1 (Compatibility/GLES3 renderer — required for wide iOS/Android support)
- **Language**: GDScript (typed)
- **Viewport**: 393×852 (iPhone 16 logical), `canvas_items` + `expand`, portrait
- **Persistence**: `user://` ConfigFile (stars, unlocks, chapter progress, records, settings, saved run)

## 📁 Project Structure

```
project.godot              # 4.7 config: renderer, viewport, autoloads
export_presets.cfg         # iOS + Android presets
src/
  main.tscn / main.gd      # root scene: splash↔game swap, safe area, QA hooks
  autoload/                # SignalBus, SaveManager (user:// saves), AudioManager
  core/                    # pure logic: grid_engine, run_state, board_tile,
                           #   goblin_db (balance tables), game_config
  features/
    board/                 # GameBoard (swipe/tap, event-driven anims) + TileView
    hud/                   # stats panel, items bar, event log, streak banner
    game/                  # GameScene orchestrator
    menu/                  # SplashScreen (modes, meta, language, music)
    shop/ upgrades/ chapters/ endless/ gameover/ leaderboard/ howto/  # modals
  fx/                      # particles, floating text, squash/shake helpers
assets/
  sprites/                 # pixel goblins (8 tiers), variants (31), items,
                           # 39 idle strips, five VFX strips and pixel GUI
  audio/                   # music (mp3) + sfx (generated wavs)
  i18n/                    # translations.csv (6 languages)
tests/                     # headless engine tests
tools/                     # generate_sfx.py, screenshot.sh
```

## 🚀 Running

Open the project in **Godot 4.7.1+** and press Play (F5). On desktop, swipes are
emulated from mouse drags (`emulate_touch_from_mouse`).

### Headless engine tests

```bash
tools/dev.sh test   # headless engine tests (rules, chapters, bosses, save)

# Balance bot (plays with the real engine, writes to build/balance/):
tools/dev.sh bot greedy none 300
```

### Headless e2e scenarios

```bash
tools/e2e.sh    # scenarios driving the real UI (shop, items, bosses, tutorial,
                # chapters, endless, game over + restart, persistence, assets,
                # safe area, i18n, audio controls, horde warnings, About/Privacy,
                # and chaos runs with random played moves)

# extra chaos seeds: godot --headless -- qa=chaos seed=<n>
```

QA uses a separate save file and fresh progress for each scenario. It does not
modify the player's save, even if a test is interrupted.

### Visual QA snapshots

```bash
tools/screenshot.sh /tmp/shots   # boots the game, self-captures viewport PNGs
godot -- qa=visual_review       # touch UI/rank review in /tmp/gs2048_mobile_review
godot -- qa=locale_visuals      # 6-language screenshots in exports/store/screenshots/
```

## 📱 Exporting

Presets are configured in `export_presets.cfg` (portrait-locked, arm64,
`com.covagashi.goblinslayer2048`, retained as the internal ID for updates that preserve existing saves):

- **Android**: install export templates + Android SDK, then `Project → Export → Android`
  (set your release keystore in the preset).
- **iOS**: export from macOS with Xcode installed — `Project → Export → iOS`
  (iOS 15+, fill in your Team ID / provisioning profile).

### Install a debug build on Android over USB

Configure the Java and Android SDK paths in Godot's Editor Settings. The preset
uses the editor's debug keystore; leave all three debug signing fields empty
unless supplying a complete custom keystore configuration.

Enable USB debugging on the phone and accept its authorization prompt, then run:

```bash
mkdir -p exports
godot --headless --path . --export-debug Android exports/goblin-shift.apk
adb -d install -r exports/goblin-shift.apk
adb -d shell am start -W -n com.covagashi.goblinslayer2048/com.godot.game.GodotAppLauncher
```

## 🎯 How to Play

1. **Swipe** to slide goblins; equal numbers merge.
2. A merge **damages** the goblin it creates. If it dies you get gold and progress; if it survives, it stays on the board. Survivors always keep at least 1 HP from rank 32 up.
3. Every few moves the **horde** attacks. The countdown shows how many moves are left and how much HP you will lose. Kill goblins to keep the board clear; a full board with no moves also hurts.
4. **Chests** open only when you push a goblin into them. Shops are placed in each chapter with fixed offers; spend gold on Potion, Sword, Shield, Bomb, Poison, Rope or Fire Scroll.
5. Each chapter has a goal, then a **boss**: it never moves or merges, and merges next to it hit it. Kill it to win and earn up to 3 stars.
6. **Stars** unlock shop items. Winning chapter 3 opens **Endless**, the record mode.

## Languages and store materials

The first launch detects the device language (English fallback). The language picker
uses native language names and persists the player's choice. Portuguese devices
use the Brazilian Portuguese translation. Existing language preferences are preserved.
Desktop saves from the previous project title are imported without deleting the original.

All translation keys live in `assets/i18n/translations.csv`. QA checks coverage,
format placeholders, accented glyphs, locale selection and the layout of 14 screens
in each language. Store copy and screenshot instructions are in [store/README.md](store/README.md).

## Artwork and license

The goblin portraits, item sprites, UI art, animations, VFX, and app icons are
original pixel art created for this project with Pillow. Their sources and
technical details are in [assets/PIXEL_ART.md](assets/PIXEL_ART.md). The VT323
font is licensed under SIL OFL 1.1; see [assets/fonts/OFL.txt](assets/fonts/OFL.txt).

Project code is MIT licensed; see [LICENSE](LICENSE).
