class_name TutorialGuide
extends RefCounted
## The chapter 1 tutorial as pure logic on the run state: a short list of steps, one rule each. Nothing here touches
## nodes. The run keeps the step on (`RunState.tutorial_step`) and the move it first showed on (`tutorial_shown`);
## the scene asks what to say, and where to point, after every move.
##
## Steps never block the run. An action step (fuse, kill) ends when the player does it, or after `give_up` moves
## without doing it. An info step ends a few moves after it showed, or when the player dismisses it. A step that
## waits for something (the first horde hit, the boss) shows only when it happens.

## The two steps the scripted board and spawns serve: after them the chapter plays as usual.
const LAST_SCRIPTED_STEP := 1

## id: the step. key: translation key of its text. target: what the pointer marks (see `target`).
## give_up: action steps give up after this many moves (0: never). moves: info steps end after this many moves.
const STEPS: Array[Dictionary] = [
	{"id": &"merge", "key": &"tutMerge", "target": &"pair", "give_up": 8, "moves": 0},
	{"id": &"kill", "key": &"tutKill", "target": &"lethal_pair", "give_up": 10, "moves": 0},
	{"id": &"gold", "key": &"tutGold", "target": &"gold", "give_up": 0, "moves": 2},
	{"id": &"goal", "key": &"tutGoal", "target": &"goal", "give_up": 0, "moves": 2},
	{"id": &"horde", "key": &"tutHorde", "target": &"horde", "give_up": 0, "moves": 3},
	{"id": &"hit", "key": &"tutHit", "target": &"hp", "give_up": 0, "moves": 2},
	{"id": &"boss", "key": &"tutBoss", "target": &"boss", "give_up": 0, "moves": 4},
]


static func count() -> int:
	return STEPS.size()


## True while the run has a tutorial step on.
static func active(rs: RunState) -> bool:
	return rs.tutorial_step >= 0 and rs.tutorial_step < STEPS.size()


## The step on, or {} when there is none.
static func current(rs: RunState) -> Dictionary:
	return STEPS[rs.tutorial_step] if active(rs) else {}


## True when the step on has something to say right now (a waiting step is not visible yet).
static func is_visible(rs: RunState) -> bool:
	return active(rs) and rs.tutorial_shown >= 0


static func _can_show(step_id: StringName, rs: RunState) -> bool:
	match step_id:
		&"gold": return rs.kills >= 1
		&"hit": return rs.horde_hits >= 1
		&"boss": return rs.boss_phase == RunState.BOSS_ALIVE
	return true


static func _complete(step: Dictionary, rs: RunState) -> bool:
	if rs.tutorial_shown < 0:
		return false
	var since := rs.moves_count - rs.tutorial_shown
	match step.id:
		&"merge":
			return rs.best_rank > 0 or since >= int(step.give_up)
		&"kill":
			return rs.kills >= 1 or since >= int(step.give_up)
	return since >= int(step.moves)


## Moves the tutorial on after a move (or at the start of the run): shows the step when it can, ends the ones
## that are done. Several steps can end at once (the player fused and killed in one swipe). Returns true when the
## step on changed.
static func update(rs: RunState) -> bool:
	var changed := false
	while active(rs):
		var step := STEPS[rs.tutorial_step]
		if rs.tutorial_shown < 0 and _can_show(step.id, rs):
			rs.tutorial_shown = rs.moves_count
		if not _complete(step, rs):
			break
		rs.tutorial_step += 1
		rs.tutorial_shown = -1
		changed = true
	return changed


## The player closed the step on ("OK"). Action steps ignore it: they end with the action.
static func dismiss(rs: RunState) -> void:
	if not is_visible(rs):
		return
	if int(STEPS[rs.tutorial_step].moves) > 0:
		rs.tutorial_step += 1
		rs.tutorial_shown = -1
		update(rs)


## Turns the tutorial off for this run.
static func skip(rs: RunState) -> void:
	rs.tutorial_step = -1
	rs.tutorial_shown = -1


## What the pointer marks for the step on: {cells: [Vector2i]} (board cells), {zone: StringName} (a part of the HUD:
## gold, goal, horde, hp) or {tile: StringName} (the boss tile). {} when there is nothing to mark.
static func target(rs: RunState, grid: Array) -> Dictionary:
	if not is_visible(rs):
		return {}
	var step := STEPS[rs.tutorial_step]
	match step.target:
		&"pair", &"lethal_pair":
			var cells := fusing_pair(grid, rs.combine_damage(), step.target == &"lethal_pair")
			return {"cells": cells} if not cells.is_empty() else {}
		&"boss":
			return {"tile": &"boss"}
	return {"zone": step.target}


## Two goblins side by side that a swipe fuses: [a, b], or [] when there is no such pair. `lethal` picks a pair
## whose fusion kills the result (with `damage` per fusion) when there is one, a pair that does not when false;
## with only the other kind on the board it returns that.
static func fusing_pair(grid: Array, damage: int, lethal: bool) -> Array[Vector2i]:
	var fallback: Array[Vector2i] = []
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var a: BoardTile = grid[r][c]
			if a == null or not a.is_goblin() or a.value >= GameConfig.MAX_RANK:
				continue
			for d in [Vector2i(0, 1), Vector2i(1, 0)]:
				var n: Vector2i = Vector2i(r, c) + d
				if n.x >= GameConfig.GRID_SIZE or n.y >= GameConfig.GRID_SIZE:
					continue
				var b: BoardTile = grid[n.x][n.y]
				if b == null or not b.is_goblin() or b.value != a.value:
					continue
				var kills := int(GoblinDB.goblin_stats(a.value * 2).hp) <= damage
				var pair: Array[Vector2i] = [Vector2i(r, c), n]
				if kills == lethal:
					return pair
				if fallback.is_empty():
					fallback = pair
	return fallback


## Values for the step's text ({n}: how many kills call the boss).
static func params(rs: RunState) -> Dictionary:
	var n := 0
	if rs.chapter != null:
		for o in rs.chapter.objectives:
			if o.type == ChapterData.T_KILL:
				n = int(o.count)
	return {"n": n}
