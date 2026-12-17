class_name ChapterData
extends RefCounted
## One Story chapter, loaded from data/chapters/chapter_<n>.json. Pure data: the engine and the run
## state read it, nothing here touches nodes. Tuning a chapter means editing its JSON, not code.
##
## JSON format (all keys required except the optional ones):
##   id            1..CHAPTER_COUNT
##   objectives    [{type, count}] ALL must be met. type: kill | open_chests | buy | reach_rank | survive_hordes
##   spawns        phases, in order; the last one whose conditions hold decides what is born:
##                 {from_move (optional), from_progress (optional, 0..1 of the objective), weights {"rank": weight}}
##   chest_chance  odds that a new tile is a chest instead of a goblin
##   horde_cap     most HP one horde hit takes
##   horde_interval  moves between horde hits
##   shops         move numbers after which a shop tile appears (2-3 per chapter)
##   star_moves    third star: win in this many moves or fewer
##   start_board   4x4 rows of goblin ranks, 0 = empty: the prepared board
##   tutorial      (optional, chapter 1 only) the prepared run of the tutorial: {start_board, spawns}.
##                 start_board replaces the chapter's board while the first two tutorial steps are pending.
##                 spawns: [{value, pair}] the first tiles to be born, in order (the move number picks the entry); `pair`
##                 puts the tile beside a goblin of the same rank so the next swipe can fuse them. After them the spawn table rules.
##   boss          (optional; a chapter without it is won as soon as the objective is met)
##                 {hp, ability, every, ...}: the boss that appears when the objective is met. Killing it wins.
##                 ability: none | fake_chest | summon | poison | double_horde | block, used every `every` moves
##                 (every is ignored for "none"). Optional tuning: fake_chest_damage, summon_count, summon_rank, block_turns.

const DIR := "res://data/chapters/"

const T_KILL := &"kill"
const T_CHESTS := &"open_chests"
const T_BUY := &"buy"
const T_RANK := &"reach_rank"
const T_HORDES := &"survive_hordes"
const OBJECTIVE_TYPES: Array[StringName] = [T_KILL, T_CHESTS, T_BUY, T_RANK, T_HORDES]

const A_NONE := &"none"
const A_FAKE_CHEST := &"fake_chest"
const A_SUMMON := &"summon"
const A_POISON := &"poison"
const A_DOUBLE_HORDE := &"double_horde"
const A_BLOCK := &"block"
const ABILITIES: Array[StringName] = [A_NONE, A_FAKE_CHEST, A_SUMMON, A_POISON, A_DOUBLE_HORDE, A_BLOCK]

static var _cache: Dictionary = {}

var id: int = 0
var objectives: Array[Dictionary] = []     # [{type: StringName, count: int}]
var spawn_phases: Array[Dictionary] = []   # [{from_move: int, from_progress: float, table: [{v, w}]}]
var chest_chance: float = 0.0
var horde_cap: int = 8
var horde_interval: int = 15
var shop_moves: Array[int] = []
var star_moves: int = 0
var start_board: Array = []                # 4 rows of 4 ints
var tutorial_board: Array = []             # 4 rows of 4 ints, or empty: the tutorial's own opening board
var tutorial_spawns: Array[Dictionary] = []  # [{value: int, pair: bool}], scripted spawns of the tutorial
var boss: Dictionary = {}                  # {hp, ability: StringName, every, fake_chest_damage, summon_count, summon_rank, block_turns}; empty = no boss


## The chapter `n`, or null when its file is missing or invalid (the error is pushed).
static func load_chapter(n: int) -> ChapterData:
	if n < 1 or n > GameConfig.CHAPTER_COUNT:
		return null
	if _cache.has(n):
		return _cache[n]
	var path := "%schapter_%d.json" % [DIR, n]
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ChapterData: cannot open %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("ChapterData: %s is not a JSON object" % path)
		return null
	var chapter := from_dict(parsed)
	var errors := chapter.validate()
	if not errors.is_empty() or chapter.id != n:
		push_error("ChapterData: %s is invalid: %s" % [path, "; ".join(errors)])
		return null
	_cache[n] = chapter
	return chapter


## Plays `chapter` in place of its file for the rest of the process (the balance bot tunes a chapter without touching data/).
static func override(chapter: ChapterData) -> void:
	_cache[chapter.id] = chapter


static func all_chapters() -> Array[ChapterData]:
	var out: Array[ChapterData] = []
	for n in range(1, GameConfig.CHAPTER_COUNT + 1):
		var c := load_chapter(n)
		if c != null:
			out.append(c)
	return out


static func from_dict(d: Dictionary) -> ChapterData:
	var c := ChapterData.new()
	c.id = int(d.get("id", 0))
	for o in d.get("objectives", []):
		if o is Dictionary:
			c.objectives.append({"type": StringName(String(o.get("type", ""))), "count": int(o.get("count", 0))})
	for p in d.get("spawns", []):
		if not p is Dictionary:
			continue
		var table: Array[Dictionary] = []
		var weights: Variant = p.get("weights", {})
		if weights is Dictionary:
			for key in weights:
				table.append({"v": int(String(key)), "w": float(weights[key])})
		table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.v) < int(b.v))
		c.spawn_phases.append({"from_move": int(p.get("from_move", 0)),
			"from_progress": float(p.get("from_progress", 0.0)), "table": table})
	c.chest_chance = float(d.get("chest_chance", 0.0))
	c.horde_cap = int(d.get("horde_cap", 8))
	c.horde_interval = int(d.get("horde_interval", 15))
	for m in d.get("shops", []):
		c.shop_moves.append(int(m))
	c.star_moves = int(d.get("star_moves", 0))
	c.start_board = d.get("start_board", [])
	var tut: Variant = d.get("tutorial", {})
	if tut is Dictionary:
		c.tutorial_board = tut.get("start_board", [])
		for sp in tut.get("spawns", []):
			if sp is Dictionary:
				c.tutorial_spawns.append({"value": int(sp.get("value", 0)), "pair": bool(sp.get("pair", false))})
	var b: Variant = d.get("boss", {})
	if b is Dictionary and not b.is_empty():
		c.boss = {
			"hp": int(b.get("hp", 0)),
			"ability": StringName(String(b.get("ability", "none"))),
			"every": int(b.get("every", 0)),
			"fake_chest_damage": int(b.get("fake_chest_damage", GameConfig.BOSS_FAKE_CHEST_DAMAGE)),
			"summon_count": int(b.get("summon_count", GameConfig.BOSS_SUMMON_COUNT)),
			"summon_rank": int(b.get("summon_rank", GameConfig.BOSS_SUMMON_RANK)),
			"block_turns": int(b.get("block_turns", GameConfig.BOSS_BLOCK_TURNS)),
		}
	return c


## Human-readable problems with this chapter. Empty means the data is good.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if id < 1 or id > GameConfig.CHAPTER_COUNT:
		errors.append("id %d out of range" % id)
	if objectives.is_empty():
		errors.append("no objective")
	for o in objectives:
		if not OBJECTIVE_TYPES.has(o.type):
			errors.append("unknown objective type '%s'" % o.type)
		elif int(o.count) < 1:
			errors.append("objective '%s' needs count >= 1" % o.type)
		elif o.type == T_RANK and not GoblinDB.STATS.has(int(o.count)):
			errors.append("reach_rank %d is not a goblin rank" % int(o.count))
	if spawn_phases.is_empty():
		errors.append("no spawn phase")
	for i in spawn_phases.size():
		var p: Dictionary = spawn_phases[i]
		if i == 0 and (int(p.from_move) != 0 or float(p.from_progress) != 0.0):
			errors.append("the first spawn phase must start at move 0 and progress 0")
		if int(p.from_move) < 0 or float(p.from_progress) < 0.0 or float(p.from_progress) > 1.0:
			errors.append("spawn phase %d has a bad start" % i)
		var table: Array = p.table
		var total := 0.0
		for e in table:
			if not GoblinDB.STATS.has(int(e.v)) or float(e.w) < 0.0:
				errors.append("spawn phase %d has a bad entry %s" % [i, e])
			total += float(e.w)
		if table.is_empty() or total <= 0.0:
			errors.append("spawn phase %d has no weight" % i)
	if chest_chance < 0.0 or chest_chance > 1.0:
		errors.append("chest_chance out of range")
	if horde_cap < 1:
		errors.append("horde_cap must be >= 1")
	if horde_interval < 2:
		errors.append("horde_interval must be >= 2")
	if shop_moves.size() < 2 or shop_moves.size() > 3:
		errors.append("a chapter has 2 or 3 shops, not %d" % shop_moves.size())
	for i in shop_moves.size():
		if shop_moves[i] < 1 or (i > 0 and shop_moves[i] <= shop_moves[i - 1]):
			errors.append("shop moves must be positive and increasing")
			break
	if star_moves < 1:
		errors.append("star_moves must be >= 1")
	if start_board.size() != GameConfig.GRID_SIZE:
		errors.append("start_board needs %d rows" % GameConfig.GRID_SIZE)
	else:
		var tiles := 0
		for row in start_board:
			if not row is Array or row.size() != GameConfig.GRID_SIZE:
				errors.append("start_board rows need %d cells" % GameConfig.GRID_SIZE)
				break
			for cell in row:
				if typeof(cell) not in [TYPE_INT, TYPE_FLOAT] or (int(cell) != 0 and not GoblinDB.STATS.has(int(cell))):
					errors.append("start_board has an invalid cell %s" % str(cell))
					break
				if int(cell) != 0:
					tiles += 1
		if tiles == 0:
			errors.append("start_board is empty")
	if not tutorial_board.is_empty():
		if tutorial_board.size() != GameConfig.GRID_SIZE:
			errors.append("tutorial start_board needs %d rows" % GameConfig.GRID_SIZE)
		else:
			var tutorial_tiles := 0
			for row in tutorial_board:
				if not row is Array or row.size() != GameConfig.GRID_SIZE:
					errors.append("tutorial start_board rows need %d cells" % GameConfig.GRID_SIZE)
					break
				for cell in row:
					if typeof(cell) not in [TYPE_INT, TYPE_FLOAT] or (int(cell) != 0 and not GoblinDB.STATS.has(int(cell))):
						errors.append("tutorial start_board has an invalid cell %s" % str(cell))
						break
					if int(cell) != 0:
						tutorial_tiles += 1
			if tutorial_tiles == 0:
				errors.append("tutorial start_board is empty")
	for sp in tutorial_spawns:
		if not GoblinDB.STATS.has(int(sp.value)):
			errors.append("tutorial spawn %d is not a goblin rank" % int(sp.value))
	if not boss.is_empty():
		if int(boss.hp) < 1:
			errors.append("boss hp must be >= 1")
		if not ABILITIES.has(boss.ability):
			errors.append("unknown boss ability '%s'" % boss.ability)
		elif boss.ability != A_NONE and int(boss.every) < 3:
			errors.append("boss 'every' must be >= 3 moves")
		if int(boss.fake_chest_damage) < 1 or int(boss.summon_count) < 1 or int(boss.block_turns) < 1:
			errors.append("boss ability numbers must be >= 1")
		if not GoblinDB.STATS.has(int(boss.summon_rank)):
			errors.append("boss summon_rank %d is not a goblin rank" % int(boss.summon_rank))
	return errors


## The scripted spawn for the tile born at move number `moves` (moves played so far), or {} when none is scripted.
func tutorial_spawn(moves: int) -> Dictionary:
	if moves < 0 or moves >= tutorial_spawns.size():
		return {}
	return tutorial_spawns[moves]


## True when this chapter carries a tutorial (chapter 1).
func has_tutorial() -> bool:
	return not tutorial_board.is_empty() or not tutorial_spawns.is_empty()


func name_key() -> StringName:
	return StringName("chapter%dName" % id)


func has_boss() -> bool:
	return not boss.is_empty()


## The boss's name (translation key) and its ability (key of the short name).
func boss_name_key() -> StringName:
	return StringName("boss%dName" % id)


func boss_ability() -> StringName:
	return boss.get("ability", A_NONE)


func boss_every() -> int:
	return int(boss.get("every", 0)) if boss_ability() != A_NONE else 0


## The spawn table for this moment of the run: the last phase whose conditions hold.
func spawn_table(moves: int, progress: float) -> Array[Dictionary]:
	var current: Array[Dictionary] = spawn_phases[0].table
	for p in spawn_phases:
		if moves >= int(p.from_move) and progress >= float(p.from_progress):
			current = p.table
	return current


## 1 star for winning, +1 with more than half the health left, +1 within star_moves.
func stars_for(moves: int, hp: int, max_hp: int) -> int:
	var stars := 1
	if hp * 2 > max_hp:
		stars += 1
	if moves <= star_moves:
		stars += 1
	return stars
