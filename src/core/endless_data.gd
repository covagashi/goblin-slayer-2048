class_name EndlessData
extends RefCounted
## The Endless curve, loaded from data/endless.json. Pure data, like ChapterData: tuning Endless means editing the
## JSON. Everything keys off the HORDE HIT NUMBER (1 = the first hit of the run), not off the player's level.
##
## JSON format (all keys required):
##   chest_chance  odds that a new tile is a chest instead of a goblin
##   shop_first    move after which the first shop appears
##   shop_every    moves between shops from then on (a shop after move shop_first + k * shop_every)
##   horde         phases, in order: {from_hit, cap, interval}. The last one with from_hit <= n rules hit n: its
##                 `cap` is the most HP the hit takes, its `interval` the moves the hit waits after the one before.
##                 The last phase goes on for ever, so the pressure never stops growing.
##   spawns        phases, in order: {from_hit, weights {"rank": weight}}. The last one with from_hit <= n decides what
##                 is born while hit n is the next to come. Higher ranks appear in later phases so a 128 and a 256 can be built.

const PATH := "res://data/endless.json"

static var _cached: EndlessData = null

var chest_chance: float = 0.05
var shop_first: int = 30
var shop_every: int = 40
var horde_phases: Array[Dictionary] = []    # [{from_hit, cap, interval}] sorted by from_hit
var spawn_phases: Array[Dictionary] = []    # [{from_hit, table: [{v, w}]}] sorted by from_hit


## The Endless data of the game. A missing or invalid file is a build error: it is pushed and the defaults rule.
static func load_data() -> EndlessData:
	if _cached != null:
		return _cached
	var file := FileAccess.open(PATH, FileAccess.READ)
	var data: EndlessData = null
	if file == null:
		push_error("EndlessData: cannot open %s" % PATH)
	else:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			data = from_dict(parsed)
			var errors := data.validate()
			if not errors.is_empty():
				push_error("EndlessData: %s is invalid: %s" % [PATH, "; ".join(errors)])
				data = null
		else:
			push_error("EndlessData: %s is not a JSON object" % PATH)
	if data == null:
		data = fallback()
	_cached = data
	return data


## Forget the loaded file (tests and the bot swap the data in and out).
static func reset_cache() -> void:
	_cached = null


## Use `data` as the Endless data until `reset_cache()` (the bot's BOT_ENDLESS_JSON and the tests).
static func override(data: EndlessData) -> void:
	_cached = data


static func fallback() -> EndlessData:
	return from_dict({
		"chest_chance": 0.05, "shop_first": 30, "shop_every": 40,
		"horde": [{"from_hit": 1, "cap": 4, "interval": 30}],
		"spawns": [{"from_hit": 1, "weights": {"2": 60, "4": 40}}],
	})


static func from_dict(d: Dictionary) -> EndlessData:
	var e := EndlessData.new()
	e.chest_chance = float(d.get("chest_chance", 0.05))
	e.shop_first = int(d.get("shop_first", 30))
	e.shop_every = int(d.get("shop_every", 40))
	for p in d.get("horde", []):
		if p is Dictionary:
			e.horde_phases.append({"from_hit": int(p.get("from_hit", 0)), "cap": int(p.get("cap", 0)), "interval": int(p.get("interval", 0))})
	e.horde_phases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.from_hit) < int(b.from_hit))
	for p in d.get("spawns", []):
		if not p is Dictionary:
			continue
		var table: Array[Dictionary] = []
		var weights: Variant = p.get("weights", {})
		if weights is Dictionary:
			for key in weights:
				table.append({"v": int(String(key)), "w": float(weights[key])})
		table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.v) < int(b.v))
		e.spawn_phases.append({"from_hit": int(p.get("from_hit", 0)), "table": table})
	e.spawn_phases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.from_hit) < int(b.from_hit))
	return e


## Human-readable problems with the data. Empty means it is good.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if chest_chance < 0.0 or chest_chance > 0.5:
		errors.append("chest_chance %s out of range" % chest_chance)
	if shop_first < 1 or shop_every < 1:
		errors.append("shop_first and shop_every need >= 1")
	if horde_phases.is_empty():
		errors.append("no horde phase")
	elif int(horde_phases[0].from_hit) != 1:
		errors.append("the first horde phase must start at hit 1")
	for p in horde_phases:
		if int(p.cap) < 1 or int(p.interval) < 3:
			errors.append("horde phase from hit %d needs cap >= 1 and interval >= 3" % int(p.from_hit))
	if spawn_phases.is_empty():
		errors.append("no spawn phase")
	elif int(spawn_phases[0].from_hit) != 1:
		errors.append("the first spawn phase must start at hit 1")
	for p in spawn_phases:
		if p.table.is_empty():
			errors.append("spawn phase from hit %d has no weights" % int(p.from_hit))
		for entry in p.table:
			if not GoblinDB.STATS.has(int(entry.v)) or float(entry.w) <= 0.0:
				errors.append("spawn phase from hit %d: bad entry %d" % [int(p.from_hit), int(entry.v)])
	return errors


func _horde_phase(hit: int) -> Dictionary:
	var found: Dictionary = horde_phases[0]
	for p in horde_phases:
		if int(p.from_hit) <= hit:
			found = p
	return found


## Most HP the horde hit number `hit` (1-based) can take.
func horde_cap(hit: int) -> int:
	return int(_horde_phase(hit).cap)


## Moves the horde waits after the hit before `hit` (or after the start, for hit 1).
func horde_interval(hit: int) -> int:
	return int(_horde_phase(hit).interval)


## What is born while hit number `hit` is the next to come: [{v, w}].
func spawn_table(hit: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = spawn_phases[0].table
	for p in spawn_phases:
		if int(p.from_hit) <= hit:
			found = p.table
	return found


## True when a shop appears after finishing move `moves`.
func is_shop_move(moves: int) -> bool:
	return moves >= shop_first and (moves - shop_first) % shop_every == 0
