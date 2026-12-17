class_name GridEngine
extends RefCounted
## Pure grid logic — no nodes, no signals. Every public op returns
## {grid, events: Array[Dictionary], moved: bool} so the presentation layer
## can animate exactly what happened.
##
## Ported 1:1 from the React App.tsx mechanics, plus variant/golden/streak
## extras. Fixes the original fire-scroll coordinate bug for 'down' swipes.

const S := GameConfig.GRID_SIZE

var rng := RandomNumberGenerator.new()
var spawn_enabled := true # test seam — QA disables to keep boards deterministic
var _id_counter := 0
var _variant_files: PackedStringArray = []


func _init() -> void:
	rng.randomize()
	_load_variant_manifest()


func new_id() -> int:
	_id_counter += 1
	return _id_counter


static func empty_grid() -> Array:
	var g: Array = []
	g.resize(S)
	for r in S:
		var row: Array = []
		row.resize(S)
		g[r] = row
	return g


func _load_variant_manifest() -> void:
	var f := FileAccess.open("res://assets/sprites/variants_manifest.json", FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data is Array:
		for entry in data:
			_variant_files.append(String(entry.get("file", "")))


func _roll_variant() -> String:
	if _variant_files.is_empty():
		return ""
	return _variant_files[rng.randi_range(0, _variant_files.size() - 1)]


# ---------------------------------------------------------------------------
# Grid helpers
# ---------------------------------------------------------------------------

func get_empty_cells(grid: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for r in S:
		for c in S:
			if grid[r][c] == null:
				cells.append(Vector2i(r, c))
	return cells


## No fusion is possible and nothing can slide into a free cell. Without walls that is "no free cell and no two equal
## goblins touching". Walls (the boss, blocked cells) can wall a free cell in, so a free cell only counts when some tile
## can slide into it (a movable tile touches it).
func is_board_locked(grid: Array) -> bool:
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t == null or not t.is_goblin():
				continue
			if c < S - 1:
				var right: BoardTile = grid[r][c + 1]
				if right != null and right.is_goblin() and right.value == t.value and t.value < GameConfig.MAX_RANK:
					return false
			if r < S - 1:
				var down: BoardTile = grid[r + 1][c]
				if down != null and down.is_goblin() and down.value == t.value and t.value < GameConfig.MAX_RANK:
					return false
	for r in S:
		for c in S:
			if grid[r][c] != null:
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var n: Vector2i = Vector2i(r, c) + d
				if n.x < 0 or n.x >= S or n.y < 0 or n.y >= S:
					continue
				var nb: BoardTile = grid[n.x][n.y]
				if nb != null and not nb.is_wall():
					return false
	# Every free cell (if any) is sealed off. An all-empty board is not locked: the swipe brings a tile.
	return not get_empty_cells(grid).size() == S * S


## Sum of goblin damage on the board, capped. `cap` comes from RunState.horde_cap().
func horde_damage(grid: Array, level: int, mode: StringName, cap: int = GameConfig.HORDE_DAMAGE_CAP) -> int:
	return int(forecast_horde_damage(grid, level, mode, cap, 0).capped)


## What a horde hit does on this board. The horde hit itself and the HUD forecast both call this,
## so the number on screen is the number you take.
## Returns {hits: [{at, id, value, damage}] (every living goblin), sum (before the cap), cap,
## capped (after the cap), mult (the boss's double-horde ability: 2 for this hit, else 1),
## reduction (shield), damage (after the cap, the multiplier and the shield)}.
## The boss is not a goblin: it adds no damage to the horde.
## `_level` and `_mode` are kept for the callers: no goblin's damage depends on them any more.
static func forecast_horde_damage(grid: Array, _level: int, _mode: StringName, cap: int, reduction: int = 0, mult: int = 1) -> Dictionary:
	var hits: Array[Dictionary] = []
	var total := 0
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null and t.is_goblin():
				var dmg := int(GoblinDB.goblin_stats(t.value).damage)
				hits.append({"at": Vector2i(r, c), "id": t.id, "value": t.value, "damage": dmg})
				total += dmg
	var capped := mini(total, cap)
	return {"hits": hits, "sum": total, "cap": cap, "capped": capped, "mult": mult,
		"reduction": reduction, "damage": maxi(0, capped * mult - reduction)}


static func _reverse(grid: Array) -> Array:
	var out: Array = []
	for row in grid:
		var r2: Array = row.duplicate()
		r2.reverse()
		out.append(r2)
	return out


static func _transpose(grid: Array) -> Array:
	var out := empty_grid()
	for r in S:
		for c in S:
			out[c][r] = grid[r][c]
	return out


static func _to_work(grid: Array, dir: StringName) -> Array:
	match dir:
		&"right": return _reverse(grid)
		&"up": return _transpose(grid)
		&"down": return _reverse(_transpose(grid))
		_: return grid


static func _from_work(grid: Array, dir: StringName) -> Array:
	match dir:
		&"right": return _reverse(grid)
		&"up": return _transpose(grid)
		&"down": return _transpose(_reverse(grid))
		_: return grid


## Maps a work-space cell back to original coordinates.
static func _work_to_orig(cell: Vector2i, dir: StringName) -> Vector2i:
	match dir:
		&"right": return Vector2i(cell.x, S - 1 - cell.y)
		&"up": return Vector2i(cell.y, cell.x)
		&"down": return Vector2i(S - 1 - cell.y, cell.x)
		_: return cell


# ---------------------------------------------------------------------------
# Spawning
# ---------------------------------------------------------------------------

## With a chapter run (`rs.chapter`), the chapter's spawn table and chest odds replace the level rule. Endless uses the
## table of the horde hit that is next (data/endless.json). Only a chapterless QA run still uses the level rule.
func spawn_tile(grid: Array, level: int, _mode: StringName, events: Array, rs: RunState = null) -> Array:
	var cells := get_empty_cells(grid)
	if cells.is_empty():
		return grid
	var chapter: ChapterData = rs.chapter if rs != null else null
	var at: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
	var scripted := _tutorial_spawn(grid, cells, rs)
	var endless := rs != null and rs.mode == &"endless" and chapter == null
	var chest_chance: float = GameConfig.CHEST_SPAWN_CHANCE
	if chapter != null:
		chest_chance = chapter.chest_chance
	elif endless:
		chest_chance = EndlessData.load_data().chest_chance
	if not scripted.is_empty():
		at = scripted.at
		chest_chance = 0.0
	if rng.randf() < chest_chance:
		var chest := BoardTile.new()
		chest.id = new_id()
		chest.kind = BoardTile.Kind.CHEST
		chest.turns_left = GameConfig.CHEST_LIFETIME
		chest.hp = 1
		chest.max_hp = 1
		chest.row = at.x
		chest.col = at.y
		grid[at.x][at.y] = chest
		events.append({"type": &"spawn", "tile": chest, "at": at, "chest": true})
		events.append({"type": &"log", "key": &"log_chest_appeared"})
	else:
		var value: int
		if not scripted.is_empty():
			value = int(scripted.value)
		elif chapter != null:
			value = GoblinDB.roll_weighted(chapter.spawn_table(rs.moves_count, rs.objective_progress()), rng)
		elif endless:
			value = GoblinDB.roll_weighted(EndlessData.load_data().spawn_table(rs.next_horde_hit()), rng)
		else:
			value = GoblinDB.roll_spawn_value(level, rng)
		var stats := GoblinDB.goblin_stats(value)
		var g := BoardTile.new()
		g.id = new_id()
		g.value = value
		g.hp = int(stats.hp)
		g.max_hp = int(stats.max_hp)
		g.row = at.x
		g.col = at.y
		if rng.randf() < GameConfig.GOLDEN_SPAWN_CHANCE:
			g.is_golden = true
			g.variant_file = "variant_26_gold_collector.png"
			events.append({"type": &"golden_spawn", "at": at})
		elif rng.randf() < GameConfig.VARIANT_SPAWN_CHANCE:
			g.variant_file = _roll_variant()
		grid[at.x][at.y] = g
		events.append({"type": &"spawn", "tile": g, "at": at})
		events.append({"type": &"log", "key": &"log_new_goblin", "args": {"value": value}})
	return grid


## The tutorial's scripted spawn for this move: {value, at}, or {} when the run is not scripted (or the script ran out).
## A `pair` entry goes in a free cell beside a goblin of the same rank, so the next swipe can fuse them; with no such
## goblin it goes where the spawn would have gone anyway (`cells` holds the free cells).
func _tutorial_spawn(grid: Array, cells: Array[Vector2i], rs: RunState) -> Dictionary:
	if rs == null or not rs.tutorial_scripted():
		return {}
	var entry := rs.chapter.tutorial_spawn(rs.moves_count)
	if entry.is_empty():
		return {}
	var value := int(entry.value)
	var options: Array[Vector2i] = []
	if bool(entry.pair):
		for r in S:
			for c in S:
				var t: BoardTile = grid[r][c]
				if t == null or not t.is_goblin() or t.value != value:
					continue
				for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var n: Vector2i = Vector2i(r, c) + d
					if cells.has(n) and not options.has(n):
						options.append(n)
	if options.is_empty():
		options = cells
	return {"value": value, "at": options[rng.randi_range(0, options.size() - 1)]}


## The offers are rolled here, once, and travel with the tile (and the saved run).
## Without a run state the offers stay empty and the shop rolls them when first opened.
func spawn_shop_tile(grid: Array, events: Array, rs: RunState = null, unlocked: Dictionary = {}) -> Array:
	var cells := get_empty_cells(grid)
	if cells.is_empty():
		events.append({"type": &"log", "key": &"log_no_room_for_shop"})
		return grid
	var at: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
	var shop := BoardTile.new()
	shop.id = new_id()
	shop.kind = BoardTile.Kind.SHOP
	shop.turns_left = GameConfig.SHOP_LIFETIME
	if rs != null:
		shop.offers = GoblinDB.roll_shop_offers(unlocked, rs.purchased_items, rng)
	shop.row = at.x
	shop.col = at.y
	grid[at.x][at.y] = shop
	events.append({"type": &"spawn", "tile": shop, "at": at})
	events.append({"type": &"log", "key": &"log_shop_appeared"})
	return grid


func _remove_shops(grid: Array, events: Array) -> Array:
	# Shops tick at the start of a committed swipe and vanish after SHOP_LIFETIME.
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null and t.kind == BoardTile.Kind.SHOP:
				t.turns_left -= 1
				if t.turns_left <= 0:
					grid[r][c] = null
					events.append({"type": &"shop_removed", "id": t.id, "at": Vector2i(r, c)})
					events.append({"type": &"log", "key": &"log_shop_disappeared"})
	return grid


# ---------------------------------------------------------------------------
# Slide + combine (single row, work space — always slides "left")
# ---------------------------------------------------------------------------

## One row in work space (always slides "left"). The boss and blocked cells are walls: they stay where they are
## and cut the row into segments that slide on their own, each against its own wall.
func _slide_row(row: Array, rs: RunState, row_idx: int, dir: StringName, acc: Dictionary, events: Array) -> Array:
	var out: Array = []
	out.resize(S)
	var start := 0
	var segment: Array = []
	for i in S:
		var t: BoardTile = row[i]
		if t != null and t.is_wall():
			_slide_segment(segment, start, out, rs, row_idx, dir, acc, events)
			out[i] = t
			start = i + 1
			segment = []
		elif t != null:
			segment.append(t)
	_slide_segment(segment, start, out, rs, row_idx, dir, acc, events)
	return out


## `filtered` are the tiles of one segment, in order; they land from cell `start` of `out` on.
func _slide_segment(filtered: Array, start: int, out: Array, rs: RunState, row_idx: int, dir: StringName, acc: Dictionary, events: Array) -> void:
	var out_idx := start
	var skip := false

	for i in filtered.size():
		if skip:
			skip = false
			continue
		var cur: BoardTile = filtered[i]
		var nxt: BoardTile = filtered[i + 1] if i + 1 < filtered.size() else null

		# chests/shops slide but never merge
		if cur.kind != BoardTile.Kind.GOBLIN:
			out[out_idx] = cur
			acc.moves.append({"id": cur.id, "to": _work_to_orig(Vector2i(row_idx, out_idx), dir)})
			out_idx += 1
			continue

		if nxt != null and nxt.kind == BoardTile.Kind.CHEST:
			# goblin consumes the chest, keeps sliding into place
			if nxt.fake:
				# The boss's trap: no gold, and it bites the player instead.
				var bite := GameConfig.BOSS_FAKE_CHEST_DAMAGE
				if rs.chapter != null and rs.chapter.has_boss():
					bite = int(rs.chapter.boss.fake_chest_damage)
				acc.fake_damage += bite
				events.append({"type": &"fake_chest_hit", "id": nxt.id, "at": _work_to_orig(Vector2i(row_idx, out_idx), dir), "damage": bite})
				events.append({"type": &"log", "key": &"log_fake_chest_hit", "args": {"damage": bite}})
			else:
				acc.gold += GameConfig.CHEST_GOLD_REWARD
				acc.chest_opened = true
				acc.chests += 1
				events.append({"type": &"chest_opened", "at": _work_to_orig(Vector2i(row_idx, out_idx), dir), "gold": GameConfig.CHEST_GOLD_REWARD})
				events.append({"type": &"log", "key": &"log_chest_opened", "args": {"gold": GameConfig.CHEST_GOLD_REWARD}})
			out[out_idx] = cur
			acc.moves.append({"id": cur.id, "to": _work_to_orig(Vector2i(row_idx, out_idx), dir)})
			acc.consumes.append({"id": nxt.id, "to": _work_to_orig(Vector2i(row_idx, out_idx), dir)})
			out_idx += 1
			skip = true
		elif nxt != null and nxt.is_goblin() and cur.value == nxt.value and cur.value < GameConfig.MAX_RANK:
			var new_value := cur.value * 2
			var merge_at := _work_to_orig(Vector2i(row_idx, out_idx), dir)

			acc.best_rank = maxi(int(acc.best_rank), new_value)

			var stats := GoblinDB.goblin_stats(new_value)
			var total_damage: int = rs.combine_damage()
			# A fusion right next to the boss hurts it, whatever happens to the goblin it makes.
			if acc.boss_at != Vector2i(-1, -1) and absi(merge_at.x - acc.boss_at.x) + absi(merge_at.y - acc.boss_at.y) == 1:
				acc.boss_hits.append({"at": merge_at, "damage": total_damage})
			if new_value >= GameConfig.MERGE_SURVIVAL_MIN_RANK:
				total_damage = mini(total_damage, int(stats.hp) - 1)
			var new_hp: int = int(stats.hp) - total_damage

			events.append({"type": &"merge", "at": merge_at, "value": new_value, "damage": total_damage})
			acc.merge_cells.append(merge_at)
			events.append({"type": &"log", "key": &"log_goblin_combine_damage", "args": {"value": cur.value, "damage": total_damage}})
			acc.consumes.append({"id": cur.id, "to": merge_at})
			acc.consumes.append({"id": nxt.id, "to": merge_at})

			if new_hp <= 0:
				# SLAIN
				var gold_val: int = int(stats.gold) * (GameConfig.GOLDEN_GOLD_MULT if (cur.is_golden or nxt.is_golden) else 1)
				acc.points += new_value
				acc.kill_gold += gold_val
				acc.kills += 1
				events.append({"type": &"slain", "at": merge_at, "value": new_value, "gold": gold_val, "golden": cur.is_golden or nxt.is_golden})
				events.append({"type": &"log", "key": &"log_goblin_slain", "args": {"value": new_value, "score": new_value, "gold": gold_val}})
				if rng.randf() < GameConfig.POWERUP_DROP_CHANCE:
					acc.gold += GameConfig.DROP_GOLD_REWARD
					events.append({"type": &"log", "key": &"log_goblin_drop", "args": {"gold": GameConfig.DROP_GOLD_REWARD}})
			else:
				# SURVIVES with reduced hp
				var survivor := BoardTile.new()
				survivor.id = new_id()
				survivor.value = new_value
				survivor.hp = new_hp
				survivor.max_hp = int(stats.max_hp)
				if cur.is_golden or nxt.is_golden:
					survivor.is_golden = true
					survivor.variant_file = "variant_26_gold_collector.png"
				elif rng.randf() < GameConfig.VARIANT_SPAWN_CHANCE:
					survivor.variant_file = _roll_variant()
				if rs.poison_active:
					survivor.poisoned = GameConfig.POISON_TURNS
					events.append({"type": &"poisoned", "at": merge_at})
					events.append({"type": &"log", "key": &"log_goblin_poisoned", "args": {"value": new_value}})
				out[out_idx] = survivor
				acc.merge_results.append({"tile": survivor, "at": merge_at})
				acc.points += int(new_value / 2)
				events.append({"type": &"log", "key": &"log_goblin_survived", "args": {"value": new_value, "hp": new_hp}})

			if GoblinDB.MILESTONE_REWARDS.has(new_value) and not rs.milestones.has(new_value):
				var reward: int = GoblinDB.MILESTONE_REWARDS[new_value]
				rs.milestones[new_value] = true
				acc.gold += reward
				events.append({"type": &"milestone", "at": merge_at, "value": new_value, "gold": reward})
				events.append({"type": &"log", "key": &"log_milestone", "args": {"value": new_value, "gold": reward}})
			out_idx += 1
			skip = true
		else:
			out[out_idx] = cur
			acc.moves.append({"id": cur.id, "to": _work_to_orig(Vector2i(row_idx, out_idx), dir)})
			out_idx += 1


func _row_signature(row: Array) -> Array:
	var sig: Array = []
	for t in row:
		sig.append(t.id if t != null else -1)
	return sig


# ---------------------------------------------------------------------------
# DoT / AoE passes
# ---------------------------------------------------------------------------

func _apply_poison(grid: Array, rs: RunState, acc: Dictionary, events: Array) -> Array:
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null and t.is_goblin() and t.poisoned > 0:
				t.hp -= 1
				t.poisoned -= 1
				var at := Vector2i(r, c)
				if t.toxic:
					# Poisoned by the boss: the venom reaches you for as long as this goblin lives.
					acc.sting += GameConfig.BOSS_TOXIC_DAMAGE
					events.append({"type": &"toxic_sting", "id": t.id, "at": at, "damage": GameConfig.BOSS_TOXIC_DAMAGE})
					events.append({"type": &"log", "key": &"log_toxic_sting", "args": {"damage": GameConfig.BOSS_TOXIC_DAMAGE}})
					if t.poisoned <= 0:
						t.toxic = false
				if t.hp <= 0:
					var stats := GoblinDB.goblin_stats(t.value)
					var gold_val: int = int(stats.gold) * (GameConfig.GOLDEN_GOLD_MULT if t.is_golden else 1)
					grid[r][c] = null
					acc.points += t.value
					acc.kill_gold += gold_val
					acc.kills += 1
					events.append({"type": &"poison_tick", "at": at, "died": true, "value": t.value, "id": t.id})
					events.append({"type": &"slain", "at": at, "value": t.value, "gold": gold_val, "golden": t.is_golden})
					events.append({"type": &"log", "key": &"log_poison_death", "args": {"value": t.value}})
				else:
					events.append({"type": &"poison_tick", "at": at, "died": false, "id": t.id})
					events.append({"type": &"log", "key": &"log_poison_damage", "args": {"value": t.value}})
	return grid


func _apply_fire(grid: Array, rs: RunState, merge_cells: Array, acc: Dictionary, events: Array) -> Array:
	if merge_cells.is_empty():
		return grid
	events.append({"type": &"fire_trigger", "cells": merge_cells})
	events.append({"type": &"log", "key": &"log_fire_scroll_trigger"})
	var hit := {}
	for mc in merge_cells:
		for dr in range(-1, 2):
			for dc in range(-1, 2):
				var at := Vector2i(mc.x + dr, mc.y + dc)
				if at.x < 0 or at.x >= S or at.y < 0 or at.y >= S or hit.has(at):
					continue
				hit[at] = true
				var t: BoardTile = grid[at.x][at.y]
				if t != null and t.is_goblin():
					t.hp -= GameConfig.FIRE_AOE_DAMAGE
					if t.hp <= 0:
						var stats := GoblinDB.goblin_stats(t.value)
						var gold_val: int = int(stats.gold) * (GameConfig.GOLDEN_GOLD_MULT if t.is_golden else 1)
						grid[at.x][at.y] = null
						acc.points += t.value
						acc.kill_gold += gold_val
						acc.kills += 1
						events.append({"type": &"slain", "at": at, "value": t.value, "gold": gold_val, "golden": t.is_golden, "fire": true})
						events.append({"type": &"log", "key": &"log_splash_death", "args": {"value": t.value}})
					else:
						events.append({"type": &"fire_hit", "at": at, "id": t.id})
						events.append({"type": &"log", "key": &"log_splash_damage", "args": {"value": t.value}})
	return grid


func _blank_acc() -> Dictionary:
	return {"points": 0, "gold": 0, "kill_gold": 0, "kills": 0,
		"moves": [], "consumes": [], "merge_results": [],
		"merge_cells": [], "chest_opened": false, "chests": 0, "best_rank": 0,
		"boss_at": Vector2i(-1, -1), "boss_hits": [], "fake_damage": 0, "sting": 0}


func _count_tiles(grid: Array) -> int:
	var n := 0
	for row in grid:
		for t in row:
			if t != null:
				n += 1
	return n


## Tiles that can slide (goblins, chests, shops). Walls (the boss, blocked cells) do not count: a board of only
## walls has nothing to swipe, so a swipe on it must bring a tile like an empty board does.
func _count_movable(grid: Array) -> int:
	var n := 0
	for row in grid:
		for t in row:
			if t != null and not t.is_wall():
				n += 1
	return n


func _has_reward(acc: Dictionary) -> bool:
	return int(acc.kills) > 0 or int(acc.points) > 0 or int(acc.gold) > 0


## True when this direction would slide or merge the board as it is now.
## Poison and shop timers must not tick on a swipe that does neither.
func _direction_slides(grid: Array, dir: StringName, rs: RunState) -> bool:
	var saved_state := rng.state
	var probe := RunState.new()
	probe.mode = rs.mode
	probe.level = rs.level
	probe.milestones = rs.milestones.duplicate()
	probe.poison_active = rs.poison_active
	probe.damage_bonus = rs.damage_bonus
	var clone := empty_grid()
	for r in S:
		for c in S:
			clone[r][c] = grid[r][c]
	var slid := _slide(clone, dir, probe, _blank_acc(), [])
	rng.state = saved_state
	return bool(slid.moved)


func _slide(grid: Array, dir: StringName, rs: RunState, acc: Dictionary, events: Array) -> Dictionary:
	acc.boss_at = find_boss_cell(grid)
	var work := _to_work(grid, dir)
	var moved := false
	var new_work := empty_grid()
	for r in S:
		var new_row := _slide_row(work[r], rs, r, dir, acc, events)
		new_work[r] = new_row
		if _row_signature(new_row) != _row_signature(work[r]):
			moved = true
	return {"grid": _from_work(new_work, dir), "moved": moved}


func _apply_rewards(grid: Array, rs: RunState, unlocked: Dictionary, acc: Dictionary, events: Array, is_move: bool = true) -> Array:
	var kills_this_move: int = acc.kills
	# Streaks count kills move after move; the Bomb is not a move, so it leaves them alone.
	if is_move:
		if kills_this_move > 0:
			rs.kill_streak += 1
		else:
			rs.kill_streak = 0
	var streak_bonus := 0
	if is_move and rs.kill_streak >= 2:
		streak_bonus = int(round(float(acc.kill_gold) * (rs.kill_streak - 1) * GameConfig.STREAK_GOLD_PCT))
		events.append({"type": &"streak", "count": rs.kill_streak, "gold": streak_bonus})

	var gold_delta: int = acc.gold + acc.kill_gold + streak_bonus
	rs.score += int(acc.points)
	rs.gold += gold_delta
	rs.kills += kills_this_move
	rs.chests_opened += int(acc.chests)
	rs.best_rank = maxi(rs.best_rank, int(acc.best_rank))

	# Levels come only from kills: +1 every KILLS_PER_LEVEL.
	var level_ups := 0
	if kills_this_move > 0:
		rs.kills_since_level += kills_this_move
		var from_kills := int(rs.kills_since_level / GameConfig.KILLS_PER_LEVEL)
		if from_kills > 0:
			level_ups += from_kills
			rs.kills_since_level = rs.kills_since_level % GameConfig.KILLS_PER_LEVEL
			events.append({"type": &"log", "key": &"log_level_up_kills", "args": {"levels": from_kills}})

	if level_ups > 0:
		var old_level := rs.level
		rs.level += level_ups
		events.append({"type": &"level_up", "old": old_level, "new": rs.level})
		# Levels are a count of kills now: shops come by move number (see move()), never by level.
	return grid


# ---------------------------------------------------------------------------
# Main entry: perform a move
# ---------------------------------------------------------------------------

func move(grid: Array, dir: StringName, rs: RunState, unlocked: Dictionary) -> Dictionary:
	var events: Array = []
	var acc := _blank_acc()

	if rs.over:
		return {"grid": grid, "events": events, "moved": false}

	# An empty board has nothing to slide: the swipe brings a tile instead,
	# so a run can never sit there ignoring every swipe. A board of only walls (boss, blocked cells) counts as empty.
	if _count_movable(grid) == 0:
		if spawn_enabled:
			grid = spawn_tile(grid, rs.level, rs.mode, events, rs)
		rs.stats_changed.emit()
		resolve_objective(rs, events, grid)  # a boss waiting for room can come in now
		return {"grid": grid, "events": events, "moved": false}

	var locked := is_board_locked(grid)
	var will_slide := _direction_slides(grid, dir, rs)
	# A swipe into a wall, with merges still available the other way, is ignored.
	if not will_slide and not locked:
		return {"grid": grid, "events": events, "moved": false}

	grid = _remove_shops(grid, events)
	grid = _apply_poison(grid, rs, acc, events)
	rs.player_hp -= int(acc.sting)

	var slid := _slide(grid, dir, rs, acc, events)
	grid = slid.grid
	var moved: bool = slid.moved

	if not moved and not will_slide:
		# Locked board and this swipe still cannot slide. Poison may have opened cells.
		# Being crushed always costs HP, so a locked run always ends.
		if is_board_locked(grid):
			var dmg: int = GameConfig.OVERCROWDING_DAMAGE
			rs.player_hp -= dmg
			events.append({"type": &"overcrowding", "damage": dmg})
			events.append({"type": &"log", "key": &"log_overcrowding_damage", "args": {"damage": dmg}})
			if rs.player_hp <= 0:
				rs.over = true
				rs.over_reason_key = &"reason_crushed"
				events.append({"type": &"game_over", "reason": &"reason_crushed"})
		if _has_reward(acc):
			grid = _apply_rewards(grid, rs, unlocked, acc, events)
		if spawn_enabled and _count_movable(grid) == 0:
			grid = spawn_tile(grid, rs.level, rs.mode, events, rs)
		_tick_blocked(grid, events)  # a locked board must not keep a blocked cell forever
		if rs.player_hp <= 0 and not rs.over:
			rs.over = true
			rs.over_reason_key = &"reason_slain"
			events.append({"type": &"game_over", "reason": &"reason_slain"})
		rs.stats_changed.emit()
		resolve_objective(rs, events, grid)  # poison kills can finish a kill objective
		return {"grid": grid, "events": events, "moved": false}

	# A legal swipe still counts when poison removed the tiles that would have slid.
	moved = true

	# Collect merge cells in original space for the fire scroll
	# (all merges — even when the resulting goblin dies)
	var merge_cells: Array[Vector2i] = []
	for mc in acc.merge_cells:
		merge_cells.append(mc)

	# Fire and poison never touch the boss: only fusions beside it and the Bomb do.
	if rs.fire_scroll_active and not merge_cells.is_empty():
		grid = _apply_fire(grid, rs, merge_cells, acc, events)

	# Unopened chests tick down and vanish (CHEST_LIFETIME moves)
	var chest_vanished := false
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null and t.kind == BoardTile.Kind.CHEST:
				t.turns_left -= 1
				if t.turns_left <= 0:
					grid[r][c] = null
					chest_vanished = true
					events.append({"type": &"chest_vanished", "id": t.id, "at": Vector2i(r, c)})
	if chest_vanished and not acc.chest_opened:
		events.append({"type": &"log", "key": &"log_chest_vanished"})
	_tick_blocked(grid, events)

	# Update tile positions + movement events
	for m in acc.moves:
		events.append({"type": &"tile_move", "id": m.id, "to": m.to})
	for cx in acc.consumes:
		events.append({"type": &"tile_consume", "id": cx.id, "to": cx.to})
	for mr in acc.merge_results:
		mr.tile.row = mr.at.x
		mr.tile.col = mr.at.y
		events.append({"type": &"merge_result", "tile": mr.tile, "at": mr.at})

	# Fusions beside the boss hurt it; a goblin pushed into a fake chest hurts you.
	_apply_boss_hits(grid, rs, acc.boss_hits, events)
	if int(acc.fake_damage) > 0:
		rs.player_hp -= int(acc.fake_damage)

	# A boss that waited for room takes the first cell that opened, before the new tile does.
	if rs.boss_phase == RunState.BOSS_PENDING:
		_spawn_boss(grid, rs, events)

	if spawn_enabled:
		grid = spawn_tile(grid, rs.level, rs.mode, events, rs)

	grid = _apply_rewards(grid, rs, unlocked, acc, events)

	# A move never leaves the board without tiles (e.g. the shop spawn found no room
	# and everything died): one is born.
	if spawn_enabled and _count_movable(grid) == 0:
		grid = spawn_tile(grid, rs.level, rs.mode, events, rs)

	# --- Horde attack -----------------------------------------------------------
	rs.moves_count += 1
	if rs.shop_due():
		grid = spawn_shop_tile(grid, events, rs, unlocked)
	if rs.horde_due():
		var strike := forecast_horde_damage(grid, rs.level, rs.mode, rs.horde_cap(), rs.damage_reduction, rs.horde_multiplier())
		rs.horde_hits += 1
		rs.horde_last_move = rs.moves_count
		rs.horde_double = false   # the boss's ×2 is for this hit only
		var final_damage: int = int(strike.damage)
		if final_damage > 0:
			rs.player_hp -= final_damage
			rs.horde_fatal = rs.player_hp <= 0
			events.append({"type": &"horde_attack", "damage": final_damage, "hits": strike.hits,
				"sum": strike.sum, "cap": strike.cap, "capped": strike.capped, "mult": strike.mult, "reduction": strike.reduction})
			events.append({"type": &"log", "key": &"log_horde_attack", "args": {"damage": final_damage}})
		elif int(strike.capped) > 0:
			events.append({"type": &"horde_blocked", "damage": 0, "hits": strike.hits,
				"sum": strike.sum, "cap": strike.cap, "capped": strike.capped, "mult": strike.mult, "reduction": strike.reduction})
			events.append({"type": &"log", "key": &"log_horde_blocked"})

	# The boss acts after the horde, so "the next horde hits double" really means the next one.
	if rs.player_hp > 0 and rs.boss_phase == RunState.BOSS_ALIVE:
		_boss_tick(grid, rs, events)

	rs.stats_changed.emit()

	# --- End states --------------------------------------------------------------
	if rs.player_hp <= 0:
		rs.over = true
		rs.over_reason_key = &"reason_slain"
		events.append({"type": &"game_over", "reason": &"reason_slain"})
	else:
		resolve_objective(rs, events, grid)

	# Fix positions on every remaining tile
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null:
				t.row = r
				t.col = c

	return {"grid": grid, "events": events, "moved": moved}


## Blocked cells (the boss's "block" ability) tick down each move and open again.
func _tick_blocked(grid: Array, events: Array) -> void:
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null and t.kind == BoardTile.Kind.BLOCKED:
				t.turns_left -= 1
				if t.turns_left <= 0:
					grid[r][c] = null
					events.append({"type": &"block_removed", "id": t.id, "at": Vector2i(r, c)})
					events.append({"type": &"log", "key": &"log_block_removed"})


# ---------------------------------------------------------------------------
# Boss
# ---------------------------------------------------------------------------

static func find_boss(grid: Array) -> BoardTile:
	for row in grid:
		for t in row:
			if t != null and t.kind == BoardTile.Kind.BOSS:
				return t
	return null


## Where the boss stands, or (-1, -1).
static func find_boss_cell(grid: Array) -> Vector2i:
	for r in S:
		for c in S:
			var t: BoardTile = grid[r][c]
			if t != null and t.kind == BoardTile.Kind.BOSS:
				return Vector2i(r, c)
	return Vector2i(-1, -1)


## Hurts the boss for each fusion that happened beside it. Returns true when it fell.
func _apply_boss_hits(grid: Array, rs: RunState, hits: Array, events: Array) -> bool:
	if hits.is_empty():
		return false
	var total := 0
	for h in hits:
		total += int(h.damage)
	return _damage_boss(grid, rs, total, events, &"merge")


## Takes `damage` from the boss on the board. A dead boss leaves the board, the run state goes to DEAD and the next
## `resolve_objective` wins the chapter.
func _damage_boss(grid: Array, rs: RunState, damage: int, events: Array, source: StringName) -> bool:
	var at := find_boss_cell(grid)
	if at == Vector2i(-1, -1) or damage <= 0 or rs.boss_phase != RunState.BOSS_ALIVE:
		return false
	var boss: BoardTile = grid[at.x][at.y]
	boss.hp -= damage
	var died := boss.hp <= 0
	events.append({"type": &"boss_hit", "at": at, "id": boss.id, "damage": damage, "hp": maxi(boss.hp, 0), "max_hp": boss.max_hp, "source": source})
	events.append({"type": &"log", "key": &"log_boss_hit", "args": {"damage": damage, "hp": maxi(boss.hp, 0), "max": boss.max_hp}})
	if died:
		grid[at.x][at.y] = null
		rs.boss_phase = RunState.BOSS_DEAD
		rs.boss_countdown = 0
		events.append({"type": &"boss_slain", "at": at, "id": boss.id, "chapter": rs.chapter.id if rs.chapter != null else 0})
		events.append({"type": &"log", "key": &"log_boss_slain"})
	return died


## The objective is met: the boss comes in on a free cell. With no free cell it waits (PENDING) and takes the first
## one that opens, so the chapter can always go on. Returns true when it appeared now.
func _spawn_boss(grid: Array, rs: RunState, events: Array) -> bool:
	var cells := get_empty_cells(grid)
	if cells.is_empty():
		if rs.boss_phase != RunState.BOSS_PENDING:
			rs.boss_phase = RunState.BOSS_PENDING
			events.append({"type": &"boss_pending", "chapter": rs.chapter.id})
			events.append({"type": &"log", "key": &"log_boss_pending"})
		return false
	var at: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
	var data := rs.chapter.boss
	var boss := BoardTile.new()
	boss.id = new_id()
	boss.kind = BoardTile.Kind.BOSS
	boss.value = rs.chapter.id
	boss.hp = int(data.hp)
	boss.max_hp = int(data.hp)
	boss.row = at.x
	boss.col = at.y
	boss.ability = rs.chapter.boss_ability()
	grid[at.x][at.y] = boss
	rs.boss_phase = RunState.BOSS_ALIVE
	rs.boss_countdown = rs.chapter.boss_every()
	boss.turns_left = rs.boss_countdown
	events.append({"type": &"boss_spawn", "tile": boss, "at": at, "chapter": rs.chapter.id, "ability": rs.chapter.boss_ability(), "every": rs.chapter.boss_every()})
	events.append({"type": &"log", "key": &"log_boss_appeared", "args": {"name": TranslationServer.translate(rs.chapter.boss_name_key())}})
	return true


## One move of the boss's clock: at zero it uses its ability. An ability that has nothing to act on (no room, no
## adjacent goblin) is skipped, never forced, so it can not jam the board.
func _boss_tick(grid: Array, rs: RunState, events: Array) -> void:
	var ability := rs.chapter.boss_ability()
	if ability == ChapterData.A_NONE or find_boss(grid) == null:
		return
	rs.boss_countdown -= 1
	var at := find_boss_cell(grid)
	var boss_tile: BoardTile = grid[at.x][at.y]
	if rs.boss_countdown > 0:
		boss_tile.turns_left = rs.boss_countdown
		return
	rs.boss_countdown = rs.chapter.boss_every()
	boss_tile.turns_left = rs.boss_countdown
	var data := rs.chapter.boss
	var free := get_empty_cells(grid)
	var done := false
	var targets: Array[Vector2i] = []
	match ability:
		ChapterData.A_FAKE_CHEST:
			if free.size() >= 2:
				var cell: Vector2i = free[rng.randi_range(0, free.size() - 1)]
				var chest := BoardTile.new()
				chest.id = new_id()
				chest.kind = BoardTile.Kind.CHEST
				chest.fake = true
				chest.turns_left = GameConfig.CHEST_LIFETIME
				chest.hp = 1
				chest.max_hp = 1
				chest.row = cell.x
				chest.col = cell.y
				grid[cell.x][cell.y] = chest
				targets.append(cell)
				events.append({"type": &"boss_ability", "ability": ability, "at": at, "targets": targets})
				events.append({"type": &"spawn", "tile": chest, "at": cell, "chest": true, "fake": true})
				events.append({"type": &"log", "key": &"log_boss_fake_chest"})
				done = true
		ChapterData.A_SUMMON:
			var count := mini(int(data.summon_count), free.size() - 1)   # never fills the last free cell
			if count > 0:
				var summoned: Array[BoardTile] = []
				for i in count:
					var pick := rng.randi_range(0, free.size() - 1)
					var cell: Vector2i = free[pick]
					free.remove_at(pick)
					var value := int(data.summon_rank)
					var stats := GoblinDB.goblin_stats(value)
					var g := BoardTile.new()
					g.id = new_id()
					g.value = value
					g.hp = int(stats.hp)
					g.max_hp = int(stats.max_hp)
					g.row = cell.x
					g.col = cell.y
					grid[cell.x][cell.y] = g
					targets.append(cell)
					summoned.append(g)
				events.append({"type": &"boss_ability", "ability": ability, "at": at, "targets": targets})
				for g in summoned:
					events.append({"type": &"spawn", "tile": g, "at": Vector2i(g.row, g.col)})
				events.append({"type": &"log", "key": &"log_boss_summon", "args": {"count": count, "value": int(data.summon_rank)}})
				done = true
		ChapterData.A_POISON:
			# The goblin beside the boss with the most health (it lives longest, so it stings longest).
			var victim: BoardTile = null
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var n: Vector2i = at + d
				if n.x < 0 or n.x >= S or n.y < 0 or n.y >= S:
					continue
				var t: BoardTile = grid[n.x][n.y]
				if t != null and t.is_goblin() and (victim == null or t.hp > victim.hp):
					victim = t
			if victim != null:
				victim.poisoned = GameConfig.POISON_TURNS
				victim.toxic = true
				var cell := Vector2i(victim.row, victim.col)
				targets.append(cell)
				events.append({"type": &"boss_ability", "ability": ability, "at": at, "targets": targets})
				events.append({"type": &"poisoned", "at": cell})
				events.append({"type": &"log", "key": &"log_boss_poison", "args": {"value": victim.value}})
				done = true
		ChapterData.A_DOUBLE_HORDE:
			rs.horde_double = true
			events.append({"type": &"boss_ability", "ability": ability, "at": at, "targets": targets})
			events.append({"type": &"log", "key": &"log_boss_double_horde"})
			done = true
		ChapterData.A_BLOCK:
			if free.size() >= 2:
				var cell: Vector2i = free[rng.randi_range(0, free.size() - 1)]
				var wall := BoardTile.new()
				wall.id = new_id()
				wall.kind = BoardTile.Kind.BLOCKED
				wall.turns_left = int(data.block_turns)
				wall.hp = 1
				wall.max_hp = 1
				wall.row = cell.x
				wall.col = cell.y
				grid[cell.x][cell.y] = wall
				targets.append(cell)
				events.append({"type": &"boss_ability", "ability": ability, "at": at, "targets": targets})
				events.append({"type": &"spawn", "tile": wall, "at": cell, "blocked": true})
				events.append({"type": &"log", "key": &"log_boss_block", "args": {"turns": int(data.block_turns)}})
				done = true
	if not done:
		events.append({"type": &"boss_ability_skipped", "ability": ability, "at": at})
		events.append({"type": &"log", "key": &"log_boss_skipped"})


# ---------------------------------------------------------------------------
# Chapter objective
# ---------------------------------------------------------------------------

## Called after every move, Bomb and shop visit while the player is alive. A chapter with a boss: when the objective is
## met the boss appears (`boss_spawn`, or `boss_pending` while no cell is free and again on later calls until it fits);
## killing it wins the chapter (`victory` event with the stars). A chapter without a boss is won when the objective is met.
## `grid` is where the boss goes; without it a boss can not appear yet. Returns true when the run ended in a win.
func resolve_objective(rs: RunState, events: Array, grid: Array = []) -> bool:
	if rs.over or rs.chapter == null:
		return false
	if not rs.chapter.has_boss():
		if rs.objective_met():
			_win(rs, events)
		return rs.won
	match rs.boss_phase:
		RunState.BOSS_DEAD:
			_win(rs, events)
		RunState.BOSS_NONE:
			if rs.objective_met():
				if not grid.is_empty():
					_spawn_boss(grid, rs, events)   # falls back to PENDING (and says so) when no cell is free
				else:
					rs.boss_phase = RunState.BOSS_PENDING
					events.append({"type": &"boss_pending", "chapter": rs.chapter.id})
		RunState.BOSS_PENDING:
			if not grid.is_empty():
				_spawn_boss(grid, rs, events)
	return rs.won


func _win(rs: RunState, events: Array) -> void:
	rs.won = true
	rs.over = true
	rs.over_reason_key = &"reason_victory"
	var stars := rs.chapter_stars()
	events.append({"type": &"victory", "chapter": rs.chapter.id, "stars": stars})
	events.append({"type": &"log", "key": &"log_victory"})


# ---------------------------------------------------------------------------
# Rope: relocate one goblin to an empty cell (not a move — no spawn/attack)
# ---------------------------------------------------------------------------

func rope_move(grid: Array, from: Vector2i, to: Vector2i, rs: RunState) -> Dictionary:
	var events: Array = []
	var t: BoardTile = grid[from.x][from.y]
	if t == null or not t.is_goblin() or grid[to.x][to.y] != null or rs.rope_count <= 0:
		return {"grid": grid, "events": events, "moved": false}
	grid[from.x][from.y] = null
	grid[to.x][to.y] = t
	t.row = to.x
	t.col = to.y
	rs.rope_count -= 1
	events.append({"type": &"tile_move", "id": t.id, "to": to, "rope": true})
	events.append({"type": &"log", "key": &"log_rope_used"})
	rs.stats_changed.emit()
	return {"grid": grid, "events": events, "moved": true}


# ---------------------------------------------------------------------------
# Bomb: 3 damage to the chosen goblin, 1 to each orthogonal neighbour (not a move)
# ---------------------------------------------------------------------------

## Cells a bomb on `at` hurts, with the damage each takes. Only goblins and the boss count.
static func bomb_targets(grid: Array, at: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if at.x < 0 or at.x >= S or at.y < 0 or at.y >= S:
		return out
	var center: BoardTile = grid[at.x][at.y]
	if center == null or not center.is_bomb_target():
		return out
	out.append({"at": at, "damage": GameConfig.BOMB_DAMAGE})
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var n: Vector2i = at + d
		if n.x < 0 or n.x >= S or n.y < 0 or n.y >= S:
			continue
		var t: BoardTile = grid[n.x][n.y]
		if t != null and t.is_bomb_target():
			out.append({"at": n, "damage": GameConfig.BOMB_SPLASH_DAMAGE})
	return out


## Uses one bomb on the goblin at `at`. Does nothing (moved false, no bomb spent) without a bomb
## or when `at` is empty or holds a chest or shop. The boss takes the same 3 / 1 as a goblin (and falling wins the
## chapter, see `resolve_objective`). Kills pay gold and points and count toward
## levels like any kill; it spawns nothing and does not advance the horde.
func bomb_hit(grid: Array, at: Vector2i, rs: RunState, unlocked: Dictionary) -> Dictionary:
	var events: Array = []
	var targets := bomb_targets(grid, at)
	if rs.over or rs.bomb_count <= 0 or targets.is_empty():
		return {"grid": grid, "events": events, "moved": false}
	rs.bomb_count -= 1
	var acc := _blank_acc()
	var cells: Array[Dictionary] = []
	events.append({"type": &"bomb", "at": at, "cells": cells})
	events.append({"type": &"log", "key": &"log_bomb_used"})
	for tg in targets:
		var cell: Vector2i = tg.at
		var t: BoardTile = grid[cell.x][cell.y]
		var dmg: int = tg.damage
		if t.is_boss():
			var boss_died := _damage_boss(grid, rs, dmg, events, &"bomb")
			cells.append({"at": cell, "damage": dmg, "died": boss_died, "boss": true})
			continue
		t.hp -= dmg
		var died := t.hp <= 0
		cells.append({"at": cell, "damage": dmg, "died": died})
		if died:
			var stats := GoblinDB.goblin_stats(t.value)
			var gold_val: int = int(stats.gold) * (GameConfig.GOLDEN_GOLD_MULT if t.is_golden else 1)
			grid[cell.x][cell.y] = null
			acc.points += t.value
			acc.kill_gold += gold_val
			acc.kills += 1
			events.append({"type": &"slain", "at": cell, "value": t.value, "gold": gold_val, "golden": t.is_golden, "bomb": true})
			events.append({"type": &"log", "key": &"log_bomb_death", "args": {"value": t.value}})
		else:
			events.append({"type": &"bomb_hit", "at": cell, "id": t.id, "damage": dmg})
			events.append({"type": &"log", "key": &"log_bomb_damage", "args": {"value": t.value, "damage": dmg}})
	if _has_reward(acc):
		grid = _apply_rewards(grid, rs, unlocked, acc, events, false)
	rs.stats_changed.emit()
	resolve_objective(rs, events, grid)
	return {"grid": grid, "events": events, "moved": true}


# ---------------------------------------------------------------------------
# New game setup
# ---------------------------------------------------------------------------

## A chapter starts on its prepared board; anything else starts with two random tiles.
func initial_grid(rs: RunState) -> Dictionary:
	var events: Array = []
	var grid := empty_grid()
	if rs.chapter != null:
		# The tutorial opens on its own board until its first two steps are done.
		var board: Array = rs.chapter.tutorial_board if rs.tutorial_scripted() and not rs.chapter.tutorial_board.is_empty() else rs.chapter.start_board
		for r in S:
			for c in S:
				var value := int(board[r][c])
				if value == 0:
					continue
				var stats := GoblinDB.goblin_stats(value)
				var g := BoardTile.new()
				g.id = new_id()
				g.value = value
				g.hp = int(stats.hp)
				g.max_hp = int(stats.max_hp)
				g.row = r
				g.col = c
				grid[r][c] = g
				events.append({"type": &"spawn", "tile": g, "at": Vector2i(r, c)})
		return {"grid": grid, "events": events}
	grid = spawn_tile(grid, 1, rs.mode, events, rs)
	grid = spawn_tile(grid, 1, rs.mode, events, rs)
	return {"grid": grid, "events": events}
