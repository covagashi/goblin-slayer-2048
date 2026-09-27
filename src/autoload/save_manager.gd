extends Node
## Persistence for meta-progression: total XP, permanent upgrades,
## leaderboard, settings. All data lives under user:// — never res://.

# Keep the existing filename and mobile application ID so installed builds retain progress.
const SAVE_PATH := "user://goblin_slayer_save.cfg"
const SECTION_META := "meta"
const SECTION_SETTINGS := "settings"
const SECTION_LEADERBOARD := "leaderboard"
const SECTION_RUN := "run"
const RUN_SAVE_VERSION := 1

var save_path := SAVE_PATH
var _cfg := ConfigFile.new()

# -- Meta state (loaded at boot) -------------------------------------------
var total_xp: int = 0
var upgrades: Dictionary = {} # upgrade_id -> level (int)
var leaderboard: Array = []   # Array[Dictionary]
var language: StringName = &"en"
var music_enabled: bool = true
var sfx_enabled: bool = true
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var saved_run: Dictionary = {} # in-progress run snapshot (empty = none)


func _ready() -> void:
	# QA must never write the player's save, even if a test or the machine crashes.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("qa="):
			save_path = "user://qa_goblin_slayer_save.cfg"
			break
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
	total_xp = int(_cfg.get_value(SECTION_META, "total_xp", 0))
	upgrades = _cfg.get_value(SECTION_META, "upgrades", {})
	leaderboard = _cfg.get_value(SECTION_META, "leaderboard", [])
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
	_cfg.set_value(SECTION_META, "total_xp", total_xp)
	_cfg.set_value(SECTION_META, "upgrades", upgrades)
	_cfg.set_value(SECTION_META, "leaderboard", leaderboard)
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


func upgrade_level(id: StringName) -> int:
	return int(upgrades.get(id, 0))


func buy_upgrade(id: StringName, cost: int, max_level: int) -> bool:
	if total_xp < cost or upgrade_level(id) >= max_level:
		return false
	total_xp -= cost
	upgrades[id] = upgrade_level(id) + 1
	save()
	return true


func has_saved_run() -> bool:
	return _valid_run_snapshot(saved_run)


func _valid_run_snapshot(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var run: Dictionary = data
	var version: Variant = run.get("version", RUN_SAVE_VERSION)
	if typeof(version) != TYPE_INT or version != RUN_SAVE_VERSION:
		return false
	var mode: Variant = run.get("mode", "story")
	if not (mode is String or mode is StringName) or String(mode) not in ["story", "endless"]:
		return false
	for key in ["elapsed", "score", "gold", "moves", "kills", "kills_since", "run_xp", "streak", "dmg", "dr", "ropes"]:
		if not _nonnegative_int(run.get(key, 0)):
			return false
	var level: Variant = run.get("level", 1)
	var max_hp: Variant = run.get("max_hp", GameConfig.INITIAL_PLAYER_HP)
	var hp: Variant = run.get("hp", max_hp)
	if not _nonnegative_int(level) or level < 1:
		return false
	if not _nonnegative_int(max_hp) or max_hp < 1 or not _nonnegative_int(hp) or hp < 1 or hp > max_hp:
		return false
	for key in ["torch", "poison", "fire"]:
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
		if not (item is String or item is StringName) or GoblinDB.item_by_id(StringName(item)).is_empty():
			return false
	var tiles: Variant = run.get("tiles", [])
	if not tiles is Array or tiles.is_empty() or tiles.size() > GameConfig.GRID_SIZE * GameConfig.GRID_SIZE:
		return false
	var occupied := {}
	for tile in tiles:
		if not tile is Dictionary:
			return false
		for key in ["kind", "row", "col"]:
			if typeof(tile.get(key)) != TYPE_INT:
				return false
		var kind: int = tile.kind
		var row: int = tile.row
		var col: int = tile.col
		if kind < BoardTile.Kind.GOBLIN or kind > BoardTile.Kind.SHOP:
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
		if typeof(tile.get("golden", false)) != TYPE_BOOL:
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
		else:
			if tile.get("turns", 0) < 1:
				return false
	if run.has("upgrades") and not _valid_upgrade_snapshot(run.upgrades):
		return false
	return true


func _valid_upgrade_snapshot(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for id in data:
		var max_level := -1
		for up in GoblinDB.PERMANENT_UPGRADES:
			if String(up.id) == String(id):
				max_level = int(up.max_level)
				break
		var level: Variant = data[id]
		if max_level < 0 or typeof(level) != TYPE_INT or level < 0 or level > max_level:
			return false
	return true


func _upgrade_snapshot(upgrades: Dictionary) -> Dictionary:
	var out := {}
	for up in GoblinDB.PERMANENT_UPGRADES:
		var level := int(upgrades.get(up.id, upgrades.get(String(up.id), 0)))
		if level > 0:
			out[String(up.id)] = mini(level, int(up.max_level))
	return out


func upgrades_from_snapshot(data: Dictionary) -> Dictionary:
	if not data.has("upgrades"):
		return upgrades.duplicate()
	return _upgrade_snapshot(data.upgrades)


func _nonnegative_int(value: Variant) -> bool:
	return typeof(value) == TYPE_INT and value >= 0


## Snapshot the whole run (grid + state) so it survives app restarts.
func save_run(grid: Array, rs: RunState, run_upgrades: Dictionary = {}) -> void:
	var tiles: Array = []
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = grid[r][c]
			if t == null:
				continue
			tiles.append({
				"kind": int(t.kind), "value": t.value, "hp": t.hp, "max_hp": t.max_hp,
				"poisoned": t.poisoned, "golden": t.is_golden, "variant": t.variant_file,
				"turns": t.turns_left, "row": r, "col": c,
			})
	var ms: Array = []
	for k in rs.milestones.keys():
		ms.append(int(k))
	var items: Array = []
	for i in rs.purchased_items:
		items.append(String(i))
	saved_run = {
		"version": RUN_SAVE_VERSION,
		"mode": String(rs.mode), "elapsed": rs.elapsed_seconds(), "tiles": tiles,
		"score": rs.score, "gold": rs.gold, "hp": rs.player_hp, "max_hp": rs.player_max_hp,
		"moves": rs.moves_count, "level": rs.level, "kills": rs.kills,
		"kills_since": rs.kills_since_level, "run_xp": rs.run_xp, "streak": rs.kill_streak,
		"milestones": ms, "items": items,
		"dmg": rs.damage_bonus, "dr": rs.damage_reduction, "torch": rs.torch_active,
		"poison": rs.poison_active, "fire": rs.fire_scroll_active, "ropes": rs.rope_count,
		"upgrades": _upgrade_snapshot(run_upgrades),
	}
	save()


func clear_run() -> void:
	saved_run = {}
	save()


func add_leaderboard_entry(entry: Dictionary) -> void:
	leaderboard.append(entry)
	leaderboard.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("time", 0)) < int(b.get("time", 0)))
	leaderboard = leaderboard.slice(0, 10)
	save()
