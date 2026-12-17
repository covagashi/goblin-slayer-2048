extends Node
## Persistence for meta-progression: stars per chapter and Endless milestone (they open shop items), Endless and
## classic records, the chosen goblin skin, tutorial, settings. All data lives under user:// — never res://.

# Keep the existing filename and mobile application ID so installed builds retain progress.
const SAVE_PATH := "user://goblin_slayer_save.cfg"
const SECTION_META := "meta"
const SECTION_SETTINGS := "settings"
const SECTION_RUN := "run"
## Profile format. 2: stars open the shop items (no XP, no stat upgrades), `classic_records`, `legacy_unlocks`.
## The Endless keys (`milestones_done`, `selected_skin`, `endless_scores`, `endless_hordes`, sprint 07) are optional
## inside version 2: a profile without them just has none yet, so no migration is needed.
## 1 (no `profile_version` key): XP, permanent upgrades and the Story leaderboard; migrated once on load.
const PROFILE_VERSION := 2
## Run snapshot format. 9: `poison` and `fire` mean "switched on" (the player can switch the owned Poison and Fire Scroll
## off from the HUD); before, owning them meant on. A run of version 7 or 8 loads as it is: its owned items come back on.
## Shops can carry up to SHOP_OFFER_MAX (4) offers. 8: adds `horde_last` (Endless counts its horde from the last hit, and its curve follows the hit
## number). A version 7 CHAPTER run loads as it is (nothing it holds changed); a version 7 ENDLESS run is discarded:
## it was played with the old level rules (interval, health and shops by level). 7: no XP and no stat upgrades. Older
## runs (the profile migration deletes them) are rejected: 6 had the chapter 1 tutorial step; 5 the boss, blocked
## cells and fake chests; 4 Story runs per chapter.
const RUN_SAVE_VERSION := 9
const MIN_RUN_SAVE_VERSION := 7
const ENDLESS_MIN_RUN_SAVE_VERSION := 8

var save_path := SAVE_PATH
var _cfg := ConfigFile.new()

# -- Meta state (loaded at boot) -------------------------------------------
var profile_version: int = PROFILE_VERSION
var classic_records: Array = []   # Array[Dictionary]: the Top 10 of the old Story, read-only (no new entries)
var legacy_unlocks: Dictionary = {}   # item id (String) -> true: bought with XP in the old profile, kept below its star number
var endless_granted: bool = false     # an old profile that had played keeps Endless open without winning chapter 3
var milestones_done: Dictionary = {}  # Endless milestone id (String) -> true: reached once, their stars are in the total
var selected_skin: StringName = GoblinSkins.DEFAULT   # the goblin skin on the board (one the milestones opened)
var endless_scores: Array = []        # Top 10 Endless runs by score: [{score, hordes, kills, moves, rank, time, date}]
var endless_hordes: Array = []        # Top 10 Endless runs by hordes survived (same entries)
var language: StringName = &"en"
var music_enabled: bool = true
var sfx_enabled: bool = true
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var saved_run: Dictionary = {} # in-progress run snapshot (empty = none)
var chapter_stars: Dictionary = {} # chapter id (int) -> best stars (1..3); a key means the chapter is won
var tutorial_step: int = 0         # tutorial steps the player has seen (TutorialGuide.count() = done or skipped)
var hints_seen: Dictionary = {}    # first-time message id (String) -> true: shown once, never again


func _ready() -> void:
	# QA must never write the player's save, even if a test or the machine crashes.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("qa="):
			save_path = "user://qa_goblin_slayer_save.cfg"
			break
	# tools/dev.sh (tests, bot), tools/e2e.sh and tools/screenshot.sh set this: they run on a
	# throwaway profile that starts empty, so they never read, migrate or overwrite the real one.
	# Debug builds only: a release build ignores it, so a stray variable can never hide the player's save.
	if OS.is_debug_build() and OS.get_environment("GOBLIN_SHIFT_ISOLATED") != "":
		save_path = "user://isolated_goblin_slayer_save.cfg"
		if FileAccess.file_exists(save_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	load_all()


func load_all() -> void:
	# ConfigFile.load merges keys; start fresh so missing legacy settings use defaults.
	_cfg.clear()
	var migrated := false
	if save_path == SAVE_PATH and not FileAccess.file_exists(save_path) and not OS.has_feature("mobile"):
		# Desktop user:// is named after the project. Import the previous title's save once.
		var legacy := OS.get_user_data_dir().get_base_dir().path_join("Goblin Slayer 2048/goblin_slayer_save.cfg")
		if FileAccess.file_exists(legacy):
			migrated = _cfg.load(legacy) == OK
	if not migrated:
		_cfg.load(save_path)
	var old_progress := false   # the profile played before the chapters (XP, upgrades, records or a run in progress)
	var version: Variant = _cfg.get_value(SECTION_META, "profile_version", 1)
	profile_version = int(version) if typeof(version) == TYPE_INT else 1
	if profile_version < PROFILE_VERSION:
		var had_file := not _cfg.get_sections().is_empty()   # a new player has no file yet: nothing to rewrite
		old_progress = _migrate_profile()
		migrated = migrated or had_file
	else:
		classic_records = _sanitize_records(_cfg.get_value(SECTION_META, "classic_records", []))
		legacy_unlocks = _sanitize_legacy_unlocks(_cfg.get_value(SECTION_META, "legacy_unlocks", []))
		endless_granted = bool(_cfg.get_value(SECTION_META, "endless_granted", false))
	chapter_stars = _sanitize_chapter_stars(_cfg.get_value(SECTION_META, "chapter_stars", {}))
	milestones_done = _sanitize_milestones(_cfg.get_value(SECTION_META, "milestones_done", []))
	selected_skin = _sanitize_skin(_cfg.get_value(SECTION_META, "selected_skin", ""), milestones_done)
	endless_scores = _sanitize_endless_records(_cfg.get_value(SECTION_META, "endless_scores", []), &"score")
	endless_hordes = _sanitize_endless_records(_cfg.get_value(SECTION_META, "endless_hordes", []), &"hordes")
	hints_seen = _sanitize_hints(_cfg.get_value(SECTION_META, "hints_seen", []))
	language = GameLocale.preference(_cfg.get_value(SECTION_SETTINGS, "language", ""), OS.get_locale())
	music_enabled = bool(_cfg.get_value(SECTION_SETTINGS, "music_enabled", true))
	sfx_enabled = bool(_cfg.get_value(SECTION_SETTINGS, "sfx_enabled", true))
	music_volume = _load_volume("music_volume")
	sfx_volume = _load_volume("sfx_volume")
	var loaded_run: Variant = _cfg.get_value(SECTION_RUN, "data", {})
	if _valid_run_snapshot(loaded_run):
		saved_run = loaded_run
	else:
		saved_run = {}
		if loaded_run != {}:
			_cfg.set_value(SECTION_RUN, "data", {})
			_cfg.save(save_path)
	# The tutorial is for new players. A profile from before it existed (it has progress but no tutorial record)
	# skips it, and does not get the first-time messages about things it already knows.
	var recorded_step: Variant = _cfg.get_value(SECTION_META, "tutorial_step", -1)
	if typeof(recorded_step) == TYPE_INT and recorded_step >= 0:
		tutorial_step = clampi(recorded_step, 0, TutorialGuide.count())
	elif old_progress or _has_progress():
		tutorial_step = TutorialGuide.count()
		for id in Hints.KNOWN_BY_OLD_PROFILES:
			hints_seen[String(id)] = true
		migrated = true
	else:
		tutorial_step = 0
	if migrated:
		save()


func set_language(locale: StringName) -> void:
	if not GameLocale.NAMES.has(locale):
		return
	language = locale
	save()
	TranslationServer.set_locale(String(locale))
	SignalBus.language_changed.emit(locale)


func save() -> void:
	_cfg.set_value(SECTION_META, "profile_version", PROFILE_VERSION)
	_cfg.set_value(SECTION_META, "classic_records", classic_records)
	_cfg.set_value(SECTION_META, "legacy_unlocks", legacy_unlocks.keys())
	_cfg.set_value(SECTION_META, "endless_granted", endless_granted)
	_cfg.set_value(SECTION_META, "chapter_stars", chapter_stars)
	_cfg.set_value(SECTION_META, "milestones_done", milestones_done.keys())
	_cfg.set_value(SECTION_META, "selected_skin", String(selected_skin))
	_cfg.set_value(SECTION_META, "endless_scores", endless_scores)
	_cfg.set_value(SECTION_META, "endless_hordes", endless_hordes)
	_cfg.set_value(SECTION_META, "tutorial_step", tutorial_step)
	_cfg.set_value(SECTION_META, "hints_seen", hints_seen.keys())
	_cfg.set_value(SECTION_SETTINGS, "language", String(language))
	_cfg.set_value(SECTION_SETTINGS, "music_enabled", music_enabled)
	_cfg.set_value(SECTION_SETTINGS, "sfx_enabled", sfx_enabled)
	_cfg.set_value(SECTION_SETTINGS, "music_volume", music_volume)
	_cfg.set_value(SECTION_SETTINGS, "sfx_volume", sfx_volume)
	_cfg.set_value(SECTION_RUN, "data", saved_run)
	var err := _cfg.save(save_path)
	if err != OK:
		push_error("SaveManager: failed to write save file (%s)" % error_string(err))


func _load_volume(key: String) -> float:
	var value: Variant = _cfg.get_value(SECTION_SETTINGS, key, 1.0)
	if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)):
		return 1.0
	return clampf(float(value), 0.0, 1.0)


func set_audio_enabled(channel: StringName, enabled: bool) -> void:
	if channel == &"Music":
		music_enabled = enabled
	elif channel == &"SFX":
		sfx_enabled = enabled
	else:
		return
	SignalBus.audio_settings_changed.emit()


func set_audio_volume(channel: StringName, volume: float) -> void:
	if not is_finite(volume):
		return
	if channel == &"Music":
		music_volume = clampf(volume, 0.0, 1.0)
	elif channel == &"SFX":
		sfx_volume = clampf(volume, 0.0, 1.0)
	else:
		return
	SignalBus.audio_settings_changed.emit()


# -- Chapters ----------------------------------------------------------------

func _sanitize_chapter_stars(data: Variant) -> Dictionary:
	var out := {}
	if not data is Dictionary:
		return out
	for key in data:
		var stars: Variant = data[key]
		if typeof(key) == TYPE_INT and key >= 1 and key <= GameConfig.CHAPTER_COUNT \
				and typeof(stars) == TYPE_INT and stars >= 1 and stars <= GameConfig.MAX_STARS:
			out[key] = stars
	return out


func _sanitize_hints(data: Variant) -> Dictionary:
	var out := {}
	if data is Array:
		for id in data:
			if (id is String or id is StringName) and Hints.ALL.has(StringName(id)):
				out[String(id)] = true
	return out


func _sanitize_milestones(data: Variant) -> Dictionary:
	var out := {}
	if data is Array:
		for id in data:
			if (id is String or id is StringName) and EndlessMilestones.is_known(StringName(id)):
				out[String(id)] = true
	return out


## The skin the profile chose, or the default when it is unknown or not open yet.
func _sanitize_skin(value: Variant, done: Dictionary) -> StringName:
	if (value is String or value is StringName) and GoblinSkins.is_open(StringName(value), done):
		return StringName(value)
	return GoblinSkins.DEFAULT


## One Endless table: well-formed entries only, best first by `key` (the older entry wins a tie), at most 10.
func _sanitize_endless_records(data: Variant, key: StringName) -> Array:
	var out: Array = []
	if data is Array:
		for entry in data:
			if not entry is Dictionary:
				continue
			var clean := {"date": String(entry.get("date", "")) if entry.get("date", "") is String else ""}
			var valid := true
			for field in ["score", "hordes", "kills", "moves", "rank", "time"]:
				var v: Variant = entry.get(field, 0)
				if typeof(v) != TYPE_INT or v < 0:
					valid = false
					break
				clean[field] = v
			if valid:
				out.append(clean)
	return _top_records(out, key)


static func _top_records(entries: Array, key: StringName) -> Array:
	var indexed: Array = []
	for i in entries.size():
		indexed.append({"i": i, "e": entries[i]})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := int(a.e.get(key, 0))
		var bv := int(b.e.get(key, 0))
		if av != bv:
			return av > bv
		# The tie: the other number, then the older entry.
		var other: StringName = &"score" if key == &"hordes" else &"hordes"
		var ao := int(a.e.get(other, 0))
		var bo := int(b.e.get(other, 0))
		if ao != bo:
			return ao > bo
		return int(a.i) < int(b.i))
	var out: Array = []
	for item in indexed:
		out.append(item.e)
	return out.slice(0, GameConfig.RECORDS_KEPT)


func _sanitize_records(data: Variant) -> Array:
	var out: Array = []
	if data is Array:
		for entry in data:
			if entry is Dictionary:
				out.append(entry)
	return out.slice(0, 10)


func _sanitize_legacy_unlocks(data: Variant) -> Dictionary:
	var out := {}
	if data is Array:
		for id in data:
			if (id is String or id is StringName) and GoblinDB.STAR_UNLOCKS.any(func(e: Dictionary) -> bool: return e.id == StringName(id)):
				out[String(id)] = true
	return out


## True when the profile has played before: a won chapter, an item kept from the old profile or a classic record.
func _has_progress() -> bool:
	return not chapter_stars.is_empty() or not legacy_unlocks.is_empty() or not classic_records.is_empty()


## Profile 1 -> 2, once. XP and the stat upgrades are dropped (the XP is not refunded: it buys nothing now), the items
## bought with XP stay open (`legacy_unlocks`), the run in progress of any mode is deleted, and the Story
## leaderboard becomes the read-only classic table. Whoever had played before keeps Endless open: the old profile
## cannot tell whether they played it (it kept no Endless records), and it was open from the start.
## Returns true when the old profile had progress.
func _migrate_profile() -> bool:
	var old_xp: Variant = _cfg.get_value(SECTION_META, "total_xp", 0)
	var old_upgrades: Variant = _cfg.get_value(SECTION_META, "upgrades", {})
	var old_records: Variant = _cfg.get_value(SECTION_META, "leaderboard", [])
	var old_run: Variant = _cfg.get_value(SECTION_RUN, "data", {})
	classic_records = _sanitize_records(old_records)
	legacy_unlocks = {}
	if old_upgrades is Dictionary:
		for key in old_upgrades:
			var item_id: StringName = GoblinDB.LEGACY_UNLOCK_UPGRADES.get(StringName(String(key)), &"")
			if item_id == &"" and key == &"unlockTorch":
				# The v1 upgrade of the Bomb's slot was called after the Torch, now retired: it opens the Bomb.
				item_id = GoblinDB.RETIRED_ITEMS.get(&"torch", &"")
			if item_id != &"" and typeof(old_upgrades[key]) == TYPE_INT and old_upgrades[key] > 0 \
					and not GoblinDB.DEFAULT_UNLOCKED_ITEMS.has(item_id):
				legacy_unlocks[String(item_id)] = true
	var played: bool = (typeof(old_xp) == TYPE_INT and old_xp > 0) or (old_upgrades is Dictionary and not old_upgrades.is_empty()) \
		or not classic_records.is_empty() or (old_run is Dictionary and not old_run.is_empty())
	endless_granted = played
	saved_run = {}
	for key in ["total_xp", "upgrades", "leaderboard"]:
		if _cfg.has_section_key(SECTION_META, key):
			_cfg.erase_section_key(SECTION_META, key)
	_cfg.set_value(SECTION_RUN, "data", {})
	profile_version = PROFILE_VERSION
	return played


# -- Tutorial and first-time messages ----------------------------------------

func tutorial_done() -> bool:
	return tutorial_step >= TutorialGuide.count()


## The tutorial step a new run of `chapter` starts on: -1 (no tutorial) outside chapter 1 and once it is done;
## `force` (repeating it from the menu) starts it from the top.
func tutorial_step_for(chapter: int, force := false) -> int:
	if chapter != 1:
		return -1
	if force:
		return 0
	return -1 if tutorial_done() else tutorial_step


## The player reached `step` in the tutorial: the profile remembers how far it got (it never goes back).
func advance_tutorial(step: int) -> void:
	step = clampi(step, 0, TutorialGuide.count())
	if step > tutorial_step:
		tutorial_step = step
		save()


func skip_tutorial() -> void:
	advance_tutorial(TutorialGuide.count())


func hint_seen(id: StringName) -> bool:
	return hints_seen.has(String(id))


func mark_hint_seen(id: StringName) -> void:
	if Hints.ALL.has(id) and not hint_seen(id):
		hints_seen[String(id)] = true
		save()


## Best stars on a chapter (0 = never won).
func chapter_best_stars(chapter: int) -> int:
	return int(chapter_stars.get(chapter, 0))


func chapter_won(chapter: int) -> bool:
	return chapter_best_stars(chapter) > 0


## Chapter 1 is always open; every other one opens when the one before is won.
func chapter_unlocked(chapter: int) -> bool:
	return chapter == 1 or (chapter > 1 and chapter <= GameConfig.CHAPTER_COUNT and chapter_won(chapter - 1))


## Endless opens when chapter 3 is won (or was open already in the old profile, see `_migrate_profile`).
func endless_unlocked() -> bool:
	return endless_granted or chapter_won(GameConfig.ENDLESS_UNLOCK_CHAPTER)


## Every star earned: the best of each chapter and each Endless milestone (once). Stars are never spent: this total
## opens the shop items.
func total_stars() -> int:
	return chapter_star_total() + milestone_star_total()


## The stars of the chapters alone (18 at most).
func chapter_star_total() -> int:
	var total := 0
	for chapter in chapter_stars:
		total += int(chapter_stars[chapter])
	return total


## The stars of the Endless milestones reached so far.
func milestone_star_total() -> int:
	return EndlessMilestones.stars_of(milestones_done.keys())


## The shop items open for a profile with `stars` stars: the ones its stars reach and the ones kept from the old profile.
## {item id: true}; the defaults (Potion, Sword) are always open and not listed.
func unlocked_items(stars: int = -1) -> Dictionary:
	var out := {}
	for id in GoblinDB.unlocked_by_stars(total_stars() if stars < 0 else stars):
		out[id] = true
	for id in legacy_unlocks:
		out[StringName(id)] = true
	return out


func item_unlocked(item_id: StringName) -> bool:
	return GoblinDB.is_item_unlocked(item_id, unlocked_items())


## Records a win. Returns {first_win, previous, best, total_stars, unlocked}: `best` never goes down and `unlocked`
## lists the shop items this win opened (the result screen announces them).
func record_chapter_win(chapter: int, stars: int) -> Dictionary:
	var previous := chapter_best_stars(chapter)
	var before := unlocked_items()
	var best := maxi(previous, clampi(stars, 1, GameConfig.MAX_STARS))
	chapter_stars[chapter] = best
	if chapter == 1:
		tutorial_step = TutorialGuide.count()   # who won chapter 1 does not need the tutorial
	var opened: Array[StringName] = []
	var after := unlocked_items()
	for entry in GoblinDB.STAR_UNLOCKS:
		if after.has(entry.id) and not before.has(entry.id):
			opened.append(entry.id)
	save()
	return {"first_win": previous == 0, "previous": previous, "best": best, "total_stars": total_stars(), "unlocked": opened}


## Endless milestones: records the ones in `ids` that the profile does not have yet (each pays its stars once). Returns
## {new: [ids], stars: stars they give, skins: skins they open, unlocked: shop items the new total opens, total_stars}.
## Saves right away, so a run that ends in the next move keeps them.
func record_milestones(ids: Array) -> Dictionary:
	var before_items := unlocked_items()
	var fresh: Array[StringName] = []
	for id in ids:
		var key := StringName(id)
		if EndlessMilestones.is_known(key) and not milestones_done.has(String(key)):
			milestones_done[String(key)] = true
			fresh.append(key)
	var skins: Array[StringName] = []
	for id in fresh:
		var skin := EndlessMilestones.skin_of(id)
		if skin != &"":
			skins.append(skin)
	var opened: Array[StringName] = []
	if not fresh.is_empty():
		var after_items := unlocked_items()
		for entry in GoblinDB.STAR_UNLOCKS:
			if after_items.has(entry.id) and not before_items.has(entry.id):
				opened.append(entry.id)
		save()
	return {"new": fresh, "stars": EndlessMilestones.stars_of(fresh), "skins": skins, "unlocked": opened, "total_stars": total_stars()}


func open_skins() -> Array[StringName]:
	return GoblinSkins.open_ids(milestones_done)


## Chooses the skin of the goblins on the board. False when the skin is unknown or not open yet.
func select_skin(id: StringName) -> bool:
	if not GoblinSkins.is_open(id, milestones_done):
		return false
	selected_skin = id
	save()
	return true


## Puts a finished Endless run in both record tables (score and hordes survived). Returns the places it took
## ({score_rank, hordes_rank}, 1 to 10; 0 = not in the table). A run with no score or no horde survived (the hit that
## kills does not count) is not recorded in that table. `date` is for the tests; by default it is today.
func record_endless_run(rs: RunState, date: String = "") -> Dictionary:
	var entry := {
		"score": rs.score, "hordes": rs.hordes_survived(), "kills": rs.kills, "moves": rs.moves_count, "rank": rs.best_rank,
		"time": rs.elapsed_seconds(), "date": date if date != "" else Time.get_date_string_from_system(),
	}
	var places := {"score_rank": 0, "hordes_rank": 0}
	if rs.score > 0:
		endless_scores.append(entry)
		endless_scores = _top_records(endless_scores, &"score")
		places.score_rank = _place_of(endless_scores, entry)
	if rs.hordes_survived() > 0:
		endless_hordes.append(entry)
		endless_hordes = _top_records(endless_hordes, &"hordes")
		places.hordes_rank = _place_of(endless_hordes, entry)
	save()
	return places


## 1-based place of this very entry (compared by identity) in a table, 0 when it did not make it.
func _place_of(table: Array, entry: Dictionary) -> int:
	for i in table.size():
		if is_same(table[i], entry):
			return i + 1
	return 0


## Whether going to the background may save the run. Not with a modal open: the shop spends gold and applies the item
## at once, but its tile only leaves the board when it closes, so a snapshot then would let you buy the same item twice.
## Without it the saved run stays the one from before the panel opened.
func may_snapshot_on_pause(over: bool, grid_empty: bool, modal_open: bool) -> bool:
	return not over and not grid_empty and not modal_open


func has_saved_run() -> bool:
	return _valid_run_snapshot(saved_run)


func _valid_run_snapshot(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var run: Dictionary = data
	var version: Variant = run.get("version", RUN_SAVE_VERSION)
	if typeof(version) != TYPE_INT or version < MIN_RUN_SAVE_VERSION or version > RUN_SAVE_VERSION:
		return false
	var mode: Variant = run.get("mode", "story")
	if not (mode is String or mode is StringName) or String(mode) not in ["story", "endless"]:
		return false
	if String(mode) == "endless" and version < ENDLESS_MIN_RUN_SAVE_VERSION:
		return false
	var chapter: Variant = run.get("chapter", 0)
	if typeof(chapter) != TYPE_INT or chapter < 0 or chapter > GameConfig.CHAPTER_COUNT:
		return false
	if String(mode) == "story":
		# Chapter 0 is the chapterless run QA uses.
		if not run.has("chapter"):
			return false
	elif chapter != 0:
		return false
	for key in ["elapsed", "score", "gold", "moves", "kills", "kills_since", "streak", "dmg", "dr", "ropes", "bombs", "horde_hits", "horde_last", "horde_cap_fixed", "chests_opened", "purchases", "best_rank"]:
		if not _nonnegative_int(run.get(key, 0)):
			return false
	if run.get("horde_last", 0) > run.get("moves", 0):
		return false
	var level: Variant = run.get("level", 1)
	var max_hp: Variant = run.get("max_hp", GameConfig.INITIAL_PLAYER_HP)
	var hp: Variant = run.get("hp", max_hp)
	if not _nonnegative_int(level) or level < 1:
		return false
	if not _nonnegative_int(max_hp) or max_hp < 1 or not _nonnegative_int(hp) or hp < 1 or hp > max_hp:
		return false
	# "torch" may still be in older runs: it is ignored.
	for key in ["poison", "fire"]:
		if typeof(run.get(key, false)) != TYPE_BOOL:
			return false
	var milestones: Variant = run.get("milestones", [])
	if not milestones is Array:
		return false
	for milestone in milestones:
		if not _nonnegative_int(milestone):
			return false
	var items: Variant = run.get("items", [])
	if not items is Array:
		return false
	for item in items:
		if not (item is String or item is StringName) or not GoblinDB.is_known_item(StringName(item)):
			return false
	var tiles: Variant = run.get("tiles", [])
	if not tiles is Array or tiles.is_empty() or tiles.size() > GameConfig.GRID_SIZE * GameConfig.GRID_SIZE:
		return false
	var occupied := {}
	var boss_tiles := 0
	for tile in tiles:
		if not tile is Dictionary:
			return false
		for key in ["kind", "row", "col"]:
			if typeof(tile.get(key)) != TYPE_INT:
				return false
		var kind: int = tile.kind
		var row: int = tile.row
		var col: int = tile.col
		if kind < BoardTile.Kind.GOBLIN or kind > BoardTile.Kind.BLOCKED:
			return false
		if row < 0 or row >= GameConfig.GRID_SIZE or col < 0 or col >= GameConfig.GRID_SIZE:
			return false
		var cell := row * GameConfig.GRID_SIZE + col
		if occupied.has(cell):
			return false
		occupied[cell] = true
		for key in ["value", "hp", "max_hp", "poisoned", "turns"]:
			if not _nonnegative_int(tile.get(key, 0)):
				return false
		for flag in ["golden", "fake", "toxic"]:
			if typeof(tile.get(flag, false)) != TYPE_BOOL:
				return false
		if (tile.get("fake", false) and kind != BoardTile.Kind.CHEST) or (tile.get("toxic", false) and kind != BoardTile.Kind.GOBLIN):
			return false
		var variant: Variant = tile.get("variant", "")
		if not variant is String:
			return false
		if variant != "" and (not variant.begins_with("variant_") or not variant.ends_with(".png")
				or variant.get_file() != variant or not ResourceLoader.exists("res://assets/sprites/variants/" + variant, "Texture2D")):
			return false
		if kind == BoardTile.Kind.GOBLIN:
			if not GoblinDB.STATS.has(tile.get("value", 0)):
				return false
			var goblin_max_hp: int = tile.get("max_hp", 1)
			var goblin_hp: int = tile.get("hp", 1)
			if goblin_max_hp < 1 or goblin_hp < 1 or goblin_hp > goblin_max_hp:
				return false
		elif kind == BoardTile.Kind.BOSS:
			# One boss at most, in a chapter run whose chapter has one; `value` is the boss number (= the chapter).
			boss_tiles += 1
			var boss_chapter := ChapterData.load_chapter(chapter) if chapter > 0 else null
			if boss_tiles > 1 or boss_chapter == null or not boss_chapter.has_boss() or tile.get("value", 0) != chapter:
				return false
			var boss_max_hp: int = tile.get("max_hp", 1)
			var boss_hp: int = tile.get("hp", 1)
			if boss_max_hp < 1 or boss_hp < 1 or boss_hp > boss_max_hp:
				return false
		else:
			if tile.get("turns", 0) < 1:
				return false
		var offers: Variant = tile.get("offers", [])
		if not offers is Array or offers.size() > GameConfig.SHOP_OFFER_MAX:
			return false
		if kind != BoardTile.Kind.SHOP and not offers.is_empty():
			return false
		for offer in offers:
			if not (offer is String or offer is StringName) or not GoblinDB.is_known_item(StringName(offer)):
				return false
	# The boss: phase 0 none, 1 waiting for room, 2 on the board (exactly one boss tile), 3 never saved (the win ends the run).
	var boss: Variant = run.get("boss", {})
	if not boss is Dictionary:
		return false
	var phase: Variant = boss.get("phase", 0)
	if typeof(phase) != TYPE_INT or phase < RunState.BOSS_NONE or phase > RunState.BOSS_ALIVE:
		return false
	if not _nonnegative_int(boss.get("countdown", 0)) or typeof(boss.get("double", false)) != TYPE_BOOL:
		return false
	if (phase == RunState.BOSS_ALIVE) != (boss_tiles == 1):
		return false
	if phase != RunState.BOSS_NONE:
		var boss_run_chapter := ChapterData.load_chapter(chapter)
		if boss_run_chapter == null or not boss_run_chapter.has_boss():
			return false
	if phase == RunState.BOSS_ALIVE and boss.get("countdown", 0) > ChapterData.load_chapter(chapter).boss_every():
		return false
	# The tutorial step (version 6): only a chapter run whose chapter has a tutorial can carry one.
	var tutorial: Variant = run.get("tutorial", {})
	if not tutorial is Dictionary:
		return false
	if not tutorial.is_empty():
		var tutorial_chapter := ChapterData.load_chapter(chapter) if chapter > 0 else null
		var step: Variant = tutorial.get("step", -1)
		var shown: Variant = tutorial.get("shown", -1)
		if tutorial_chapter == null or not tutorial_chapter.has_tutorial():
			return false
		if typeof(step) != TYPE_INT or step < -1 or step > TutorialGuide.count() or typeof(shown) != TYPE_INT or shown < -1:
			return false
	return true


func _nonnegative_int(value: Variant) -> bool:
	return typeof(value) == TYPE_INT and value >= 0


## Snapshot the whole run (grid + state) so it survives app restarts.
func save_run(grid: Array, rs: RunState) -> void:
	var tiles: Array = []
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = grid[r][c]
			if t == null:
				continue
			tiles.append({
				"kind": int(t.kind), "value": t.value, "hp": t.hp, "max_hp": t.max_hp,
				"poisoned": t.poisoned, "golden": t.is_golden, "variant": t.variant_file,
				"turns": t.turns_left, "row": r, "col": c, "fake": t.fake, "toxic": t.toxic,
				"offers": t.offers.map(func(id: StringName) -> String: return String(id)),
			})
	var ms: Array = []
	for k in rs.milestones.keys():
		ms.append(int(k))
	var items: Array = []
	for i in rs.purchased_items:
		items.append(String(i))
	saved_run = {
		"version": RUN_SAVE_VERSION,
		"mode": String(rs.mode), "chapter": rs.chapter.id if rs.chapter != null else 0, "elapsed": rs.elapsed_seconds(), "tiles": tiles,
		"score": rs.score, "gold": rs.gold, "hp": rs.player_hp, "max_hp": rs.player_max_hp,
		"moves": rs.moves_count, "level": rs.level, "kills": rs.kills,
		"kills_since": rs.kills_since_level, "streak": rs.kill_streak,
		"milestones": ms, "items": items,
		"dmg": rs.damage_bonus, "dr": rs.damage_reduction,
		"poison": rs.poison_active, "fire": rs.fire_scroll_active, "ropes": rs.rope_count, "bombs": rs.bomb_count,
		"horde_hits": rs.horde_hits, "horde_last": rs.horde_last_move, "horde_cap_fixed": rs.horde_cap_fixed,
		"chests_opened": rs.chests_opened, "purchases": rs.purchases, "best_rank": rs.best_rank,
		"boss": {"phase": rs.boss_phase, "countdown": rs.boss_countdown, "double": rs.horde_double},
		"tutorial": {"step": rs.tutorial_step, "shown": rs.tutorial_shown} if rs.tutorial_step >= 0 else {},
	}
	save()


func clear_run() -> void:
	saved_run = {}
	save()
