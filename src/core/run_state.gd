class_name RunState
extends Resource
## Owns all per-run data. Emits signals — presentation listens, never writes.

signal stats_changed
signal items_changed
signal log_added(message: String, tone: StringName)

var mode: StringName = &"story"
## The Story chapter being played (data/chapters). Null in Endless and in chapterless QA runs: no objective, no win.
var chapter: ChapterData = null
var over: bool = false
var won: bool = false
var over_reason_key: StringName = &""

var score: int = 0
var gold: int = 0
var player_hp: int = GameConfig.INITIAL_PLAYER_HP
var player_max_hp: int = GameConfig.INITIAL_PLAYER_HP
var moves_count: int = 0
var level: int = 1
var kills: int = 0
var kills_since_level: int = 0
var kill_streak: int = 0
var milestones: Dictionary = {}
var start_msec: int = 0
## Horde hits so far (every time the horde timer fires). "Survive N hordes" counts these.
var horde_hits: int = 0
## True when the last horde hit left the player at 0 HP: that hit was not survived (it does not count for the records).
var horde_fatal: bool = false
## Endless: the move after which the last horde hit fell (0 before the first). The next one waits the interval of its hit.
var horde_last_move: int = 0
## > 0: fixed horde damage cap for this run (overrides the chapter's). 0: the chapter's, or the default.
var horde_cap_fixed: int = 0
## Chapter objective counters (the same fields feed the HUD and the save).
var chests_opened: int = 0
var purchases: int = 0
var best_rank: int = 0   # highest goblin rank any merge created

# Run items
var purchased_items: Array[StringName] = []
var damage_bonus: int = 0
var damage_reduction: int = 0
## Poison and the Fire Scroll are switchable: `_active` means "owned AND switched on" (the engine reads only these).
## Owning is `purchased_items`; buying one switches it on, and the player can switch it off and on again for free.
var poison_active: bool = false
var fire_scroll_active: bool = false
var rope_count: int = 0
var bomb_count: int = 0

## The chapter boss. NONE until the objective is met; PENDING while it waits for a free cell; ALIVE once it is on
## the board (its tile holds the HP); DEAD the moment it falls (the chapter is won right after).
const BOSS_NONE := 0
const BOSS_PENDING := 1
const BOSS_ALIVE := 2
const BOSS_DEAD := 3
var boss_phase: int = BOSS_NONE
var boss_countdown: int = 0     # moves until the boss uses its ability (ALIVE, boss with an ability)
var horde_double: bool = false  # the next horde hit does double damage (boss ability)

## The chapter 1 tutorial (TutorialGuide). -1: off; otherwise the step on (STEPS.size() = finished).
var tutorial_step: int = -1
var tutorial_shown: int = -1    # moves_count when the step on first showed (-1: not shown yet)


## `tutorial` is the tutorial step to start on (-1: no tutorial); only chapters that carry one use it.
func reset(new_mode: StringName, new_chapter: ChapterData = null, tutorial: int = -1) -> void:
	mode = new_mode
	chapter = new_chapter
	over = false
	won = false
	over_reason_key = &""
	score = 0
	gold = GameConfig.INITIAL_GOLD
	player_max_hp = GameConfig.INITIAL_PLAYER_HP
	player_hp = player_max_hp
	moves_count = 0
	level = 1
	kills = 0
	kills_since_level = 0
	kill_streak = 0
	milestones = {}
	start_msec = Time.get_ticks_msec()
	horde_hits = 0
	horde_last_move = 0
	horde_fatal = false
	horde_cap_fixed = 0
	chests_opened = 0
	purchases = 0
	best_rank = 0
	purchased_items = []
	damage_bonus = 0
	damage_reduction = 0
	poison_active = false
	fire_scroll_active = false
	rope_count = 0
	bomb_count = 0
	boss_phase = BOSS_NONE
	boss_countdown = 0
	horde_double = false
	tutorial_step = tutorial if new_chapter != null and new_chapter.has_tutorial() else -1
	tutorial_shown = -1
	stats_changed.emit()
	items_changed.emit()


## Rebuild run state from a SaveManager snapshot (Continue feature).
func restore_from(d: Dictionary) -> void:
	mode = StringName(d.get("mode", "story"))
	var chapter_id := int(d.get("chapter", 0))
	chapter = ChapterData.load_chapter(chapter_id) if chapter_id > 0 else null
	over = false
	won = false
	over_reason_key = &""
	score = int(d.get("score", 0))
	gold = int(d.get("gold", GameConfig.INITIAL_GOLD))
	player_max_hp = int(d.get("max_hp", GameConfig.INITIAL_PLAYER_HP))
	player_hp = int(d.get("hp", player_max_hp))
	moves_count = int(d.get("moves", 0))
	level = int(d.get("level", 1))
	kills = int(d.get("kills", 0))
	kills_since_level = int(d.get("kills_since", 0))
	kill_streak = int(d.get("streak", 0))
	milestones = {}
	for m in d.get("milestones", []):
		milestones[int(m)] = true
	start_msec = Time.get_ticks_msec() - int(d.get("elapsed", 0)) * 1000
	horde_cap_fixed = int(d.get("horde_cap_fixed", 0))
	chests_opened = int(d.get("chests_opened", 0))
	purchases = int(d.get("purchases", 0))
	best_rank = int(d.get("best_rank", 0))
	horde_hits = int(d.get("horde_hits", 0))
	horde_last_move = int(d.get("horde_last", 0))
	horde_fatal = false
	purchased_items = []
	for i in d.get("items", []):
		# Retired items (the Torch) are dropped from old runs; ones this build still sells stay.
		if not GoblinDB.item_by_id(StringName(i)).is_empty():
			purchased_items.append(StringName(i))
	damage_bonus = int(d.get("dmg", 0))
	damage_reduction = int(d.get("dr", 0))
	# Switched on only while owned (a snapshot cannot hold a switched-on item the run never bought).
	poison_active = bool(d.get("poison", false)) and purchased_items.has(&"poison")
	fire_scroll_active = bool(d.get("fire", false)) and purchased_items.has(&"fireScroll")
	rope_count = int(d.get("ropes", 0))
	bomb_count = int(d.get("bombs", 0))
	var boss: Variant = d.get("boss", {})
	boss_phase = BOSS_NONE
	boss_countdown = 0
	horde_double = false
	if boss is Dictionary:
		boss_phase = int(boss.get("phase", BOSS_NONE))
		boss_countdown = int(boss.get("countdown", 0))
		horde_double = bool(boss.get("double", false))
	tutorial_step = -1
	tutorial_shown = -1
	var tutorial: Variant = d.get("tutorial", {})
	if tutorial is Dictionary and chapter != null and chapter.has_tutorial():
		tutorial_step = clampi(int(tutorial.get("step", -1)), -1, TutorialGuide.STEPS.size())
		tutorial_shown = int(tutorial.get("shown", -1))
	stats_changed.emit()
	items_changed.emit()


## Horde hits the player lived through: the ones that fired, minus the one that killed (Endless records and milestones).
func hordes_survived() -> int:
	return horde_hits - (1 if horde_fatal else 0)


## True in Endless (no chapter): the horde, the spawns and the shops follow data/endless.json by hit number.
func is_endless() -> bool:
	return mode == &"endless" and chapter == null


## The number (1-based) of the horde hit that comes next: what Endless keys its curve on.
func next_horde_hit() -> int:
	return horde_hits + 1


## Horde damage cap for the NEXT hit: a fixed one wins, then the chapter's, then Endless's curve, then the default.
func horde_cap() -> int:
	if horde_cap_fixed > 0:
		return horde_cap_fixed
	if chapter != null:
		return chapter.horde_cap
	if is_endless():
		return EndlessData.load_data().horde_cap(next_horde_hit())
	return GameConfig.HORDE_DAMAGE_CAP


## Moves between the last horde hit and the next: the chapter's interval, Endless's for the next hit, or the default.
func moves_per_attack() -> int:
	if chapter != null:
		return chapter.horde_interval
	if is_endless():
		return EndlessData.load_data().horde_interval(next_horde_hit())
	return GameConfig.HORDE_INTERVAL_DEFAULT


## Moves left until the horde hits (1 = the next move). Chapters hit on multiples of their interval; Endless counts from
## the last hit, because its interval changes from hit to hit.
func moves_until_horde() -> int:
	var mpa := moves_per_attack()
	if is_endless():
		return maxi(1, horde_last_move + mpa - moves_count)
	return mpa - (moves_count % mpa)


## True when the move just counted (`moves_count` is already up to date) is the one the horde hits on.
func horde_due() -> bool:
	if is_endless():
		return moves_count - horde_last_move >= moves_per_attack()
	return moves_count % moves_per_attack() == 0


## True when a shop appears after the move just counted: the chapter's list, or Endless's cadence.
func shop_due() -> bool:
	if chapter != null:
		return chapter.shop_moves.has(moves_count)
	if is_endless():
		return EndlessData.load_data().is_shop_move(moves_count)
	return false


## Current value of one objective: what the HUD shows and what the goal is compared with.
func objective_value(objective: Dictionary) -> int:
	match objective.type:
		ChapterData.T_KILL: return kills
		ChapterData.T_CHESTS: return chests_opened
		ChapterData.T_BUY: return purchases
		ChapterData.T_RANK: return best_rank
		ChapterData.T_HORDES: return horde_hits
	return 0


## 0..1: how far the chapter objective is (the mean over its parts). Spawn phases can key off it.
func objective_progress() -> float:
	if chapter == null or chapter.objectives.is_empty():
		return 0.0
	var total := 0.0
	for o in chapter.objectives:
		var cur := objective_value(o)
		if o.type == ChapterData.T_RANK:
			# Ranks double: progress is the number of doublings, not the rank itself.
			total += clampf(log(maxf(float(cur), 1.0)) / log(2.0) / (log(float(o.count)) / log(2.0)), 0.0, 1.0)
		else:
			total += clampf(float(cur) / float(o.count), 0.0, 1.0)
	return total / chapter.objectives.size()


## True when every part of the chapter objective is met. Always false without a chapter.
func objective_met() -> bool:
	if chapter == null:
		return false
	for o in chapter.objectives:
		if objective_value(o) < int(o.count):
			return false
	return true


## Stars the run earns if it is won now (1 to 3). 0 without a chapter.
func chapter_stars() -> int:
	if chapter == null:
		return 0
	return chapter.stars_for(moves_count, player_hp, player_max_hp)


## What the next horde hit would do on this board: the same numbers the hit uses.
func forecast_horde(grid: Array) -> Dictionary:
	return GridEngine.forecast_horde_damage(grid, level, mode, horde_cap(), damage_reduction, horde_multiplier())


## 2 for the horde hit that follows the boss's "double horde" ability, 1 otherwise.
func horde_multiplier() -> int:
	return GameConfig.BOSS_HORDE_MULT if horde_double else 1


## True while the first two tutorial steps (fuse, kill) are pending: the run uses the tutorial's board and scripted spawns.
func tutorial_scripted() -> bool:
	return chapter != null and tutorial_step >= 0 and tutorial_step <= TutorialGuide.LAST_SCRIPTED_STEP


func boss_active() -> bool:
	return boss_phase == BOSS_PENDING or boss_phase == BOSS_ALIVE


func combine_damage() -> int:
	return GameConfig.COMBINE_BASE_DAMAGE + damage_bonus


## True for the items the player switches on and off from the HUD (GoblinDB.EFFECT_ITEMS).
static func is_switchable(id: StringName) -> bool:
	return GoblinDB.EFFECT_ITEMS.has(id)


## True when the run owns this switchable item (bought, on or off).
func owns_switchable(id: StringName) -> bool:
	return is_switchable(id) and purchased_items.has(id)


## True when this switchable item is owned and switched on.
func is_item_on(id: StringName) -> bool:
	match id:
		&"poison": return poison_active
		&"fireScroll": return fire_scroll_active
	return false


## Switches an owned Poison / Fire Scroll on or off. Free: it is not a move and nothing ticks. Returns true when the
## state changed (false: not owned, not switchable or already in that state).
func set_item_on(id: StringName, on: bool) -> bool:
	if not owns_switchable(id) or is_item_on(id) == on:
		return false
	match id:
		&"poison": poison_active = on
		&"fireScroll": fire_scroll_active = on
	items_changed.emit()
	return true


## Flips an owned switchable item. Returns the state it is in now, or null when it is not owned (nothing changed).
func toggle_item(id: StringName) -> Variant:
	if not owns_switchable(id):
		return null
	set_item_on(id, not is_item_on(id))
	return is_item_on(id)


func apply_item(id: StringName) -> void:
	match id:
		&"healthPotion":
			player_hp = mini(player_max_hp, player_hp + 5)
		&"sword":
			damage_bonus += 1
		&"shield":
			damage_reduction += 1
		&"poison":
			poison_active = true
		&"fireScroll":
			fire_scroll_active = true
		&"rope":
			rope_count += 1
		&"bomb":
			bomb_count += 1
	purchased_items.append(id)
	purchases += 1
	stats_changed.emit()
	items_changed.emit()


func add_log(message: String, tone: StringName = &"info") -> void:
	log_added.emit(message, tone)


func elapsed_seconds() -> int:
	return int((Time.get_ticks_msec() - start_msec) / 1000.0)


func _touch() -> void:
	stats_changed.emit()
