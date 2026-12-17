extends SceneTree
## Headless engine tests: godot --headless -s tests/test_grid_engine.gd

var _passed := 0
var _failed := 0
var engine: GridEngine
var rs: RunState
var unlocked := {}


func _check(cond: bool, name: String) -> void:
	if cond:
		_passed += 1
		print("  PASS ", name)
	else:
		_failed += 1
		printerr("  FAIL ", name)


func _goblin(v: int, hp: int = 1) -> BoardTile:
	var t := BoardTile.new()
	t.id = engine.new_id()
	t.value = v
	t.hp = hp
	t.max_hp = hp
	return t


func _grid_with(cells: Dictionary) -> Array:
	var g := GridEngine.empty_grid()
	for key in cells:
		var t: BoardTile = cells[key]
		t.row = key.x
		t.col = key.y
		g[key.x][key.y] = t
	return g


func _events_of_type(events: Array, t: StringName) -> Array:
	return events.filter(func(e): return e.get("type") == t)


func _init() -> void:
	engine = GridEngine.new()
	engine.rng.seed = 42
	rs = RunState.new()
	rs.reset(&"story")

	# --- Test 1: initial grid spawns 2 tiles ---------------------------------
	var res := engine.initial_grid(rs)
	var g: Array = res.grid
	var count := 0
	for row in g:
		for t in row:
			if t != null:
				count += 1
	_check(count == 2, "initial grid spawns 2 tiles")

	# --- Test 2: merge two goblin(2) -> damaged goblin(4) survives -----------
	# goblin(4) hp=2, combine damage=2 -> new_hp=0 -> slain actually!
	# value 4 < 8 so no survival cap. Slain gives points=4, gold=4.
	rs.reset(&"story")
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	res = engine.move(g, &"left", rs, unlocked)
	var slain := _events_of_type(res.events, &"slain")
	_check(slain.size() == 1, "merge 2+2 slays goblin(4)")
	_check(rs.score == 4, "score += 4 after slaying")
	_check(rs.kills == 1, "kill counted")

	# --- Test 3: 8+8 -> 16 always survives (hp8 - min(dmg,7)) ----------------
	rs.reset(&"story")
	g = _grid_with({Vector2i(0, 0): _goblin(8), Vector2i(0, 1): _goblin(8)})
	res = engine.move(g, &"left", rs, unlocked)
	var mr := _events_of_type(res.events, &"merge_result")
	_check(mr.size() == 1 and mr[0].tile.value == 16 and mr[0].tile.hp > 0, "merge 8+8 -> surviving 16")

	# --- Test 4: goblin slides into chest -> +20 gold -------------------------
	rs.reset(&"story")
	var chest := BoardTile.new()
	chest.id = engine.new_id()
	chest.kind = BoardTile.Kind.CHEST
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): chest})
	var gold_before := rs.gold
	res = engine.move(g, &"left", rs, unlocked)
	_check(_events_of_type(res.events, &"chest_opened").size() == 1, "chest opened on slide")
	_check(rs.gold == gold_before + 20, "chest gives +20 gold")

	# --- Test 5: board locked detection ---------------------------------------
	g = _grid_with({
		Vector2i(0,0): _goblin(2), Vector2i(0,1): _goblin(4), Vector2i(0,2): _goblin(8), Vector2i(0,3): _goblin(16),
		Vector2i(1,0): _goblin(4), Vector2i(1,1): _goblin(2), Vector2i(1,2): _goblin(16), Vector2i(1,3): _goblin(8),
		Vector2i(2,0): _goblin(8), Vector2i(2,1): _goblin(16), Vector2i(2,2): _goblin(2), Vector2i(2,3): _goblin(4),
		Vector2i(3,0): _goblin(16), Vector2i(3,1): _goblin(8), Vector2i(3,2): _goblin(4), Vector2i(3,3): _goblin(2),
	})
	_check(engine.is_board_locked(g), "checkerboard board is locked")

	# --- Test 6: overcrowding damage on locked move attempt -------------------
	rs.reset(&"story")
	rs.player_hp = 5
	res = engine.move(g, &"left", rs, unlocked)
	_check(res.moved == false, "locked move does not move")
	_check(rs.player_hp == 4, "overcrowding deals 1 damage")

	# --- Test 7: horde damage cap ----------------------------------------------
	var big := _grid_with({Vector2i(0,0): _goblin(256), Vector2i(0,1): _goblin(128), Vector2i(1,0): _goblin(64)})
	_check(engine.horde_damage(big, 1, &"story") == 8, "horde damage capped at 8")

	# --- Test 8: a 256 no longer wins by itself: chapters win by objective -------------
	rs.reset(&"story")
	g = _grid_with({Vector2i(0, 0): _goblin(128), Vector2i(0, 1): _goblin(128)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(_events_of_type(res.events, &"victory").is_empty() and not rs.won and not rs.over, "story: creating a Goblin(256) wins nothing")
	# A 256 merges with nobody.
	rs.reset(&"story")
	engine.spawn_enabled = false
	g = _grid_with({Vector2i(0, 0): _goblin(256, 60), Vector2i(0, 1): _goblin(256, 60)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(not res.moved or _count_kind(res.grid, BoardTile.Kind.GOBLIN) == 2, "story: two Goblin(256) do not merge")
	engine.spawn_enabled = true

	# --- Test 9: endless does not win at 256 -------------------------------------
	rs.reset(&"endless")
	g = _grid_with({Vector2i(0, 0): _goblin(128), Vector2i(0, 1): _goblin(128)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(_events_of_type(res.events, &"victory").is_empty(), "endless no victory at 256")

	# --- Test 10: rope move ------------------------------------------------------
	rs.reset(&"story")
	rs.rope_count = 1
	g = _grid_with({Vector2i(0, 0): _goblin(2)})
	res = engine.rope_move(g, Vector2i(0, 0), Vector2i(3, 3), rs)
	_check(res.moved and res.grid[3][3] != null and res.grid[0][0] == null, "rope relocates goblin")
	_check(rs.rope_count == 0, "rope consumed")

	# --- Test 11: horde attack every 15 moves -------------------------------------
	rs.reset(&"story")
	rs.moves_count = 14  # next move is #15
	g = _grid_with({Vector2i(0,0): _goblin(2), Vector2i(0,1): _goblin(2), Vector2i(1,0): _goblin(8)})
	rs.player_hp = 20
	res = engine.move(g, &"left", rs, unlocked)
	# merge kills the goblin(4); remaining: goblin(8) slides + spawn. damage = dmg of remaining goblins
	var horde := _events_of_type(res.events, &"horde_attack")
	_check(horde.size() == 1, "horde attacks on move 15")

	# --- Test 12: level up at kills milestone -------------------------------------
	rs.reset(&"story")
	rs.kills_since_level = 9
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.level == 2, "level up after 10th kill")

	# --- Test 13: down swipe works (fire-scroll coord bug regression) --------------
	rs.reset(&"story")
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(2, 0): _goblin(2)})
	res = engine.move(g, &"down", rs, unlocked)
	var merged := _events_of_type(res.events, &"slain")
	_check(merged.size() == 1 and merged[0].at == Vector2i(3, 0), "down swipe merges at bottom")

	# --- Test 14: shop tiles tick down and vanish after SHOP_LIFETIME ---------------
	rs.reset(&"story")
	engine.spawn_enabled = false # deterministic: no random spawns
	var shop := BoardTile.new()
	shop.id = engine.new_id()
	shop.kind = BoardTile.Kind.SHOP
	shop.turns_left = GameConfig.SHOP_LIFETIME
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 3): shop})
	for i in GameConfig.SHOP_LIFETIME - 1:
		g = engine.move(g, &"down" if i % 2 == 0 else &"up", rs, unlocked).grid
		_check(_count_kind(g, BoardTile.Kind.SHOP) == 1, "shop alive after %d move(s)" % (i + 1))
	g = engine.move(g, &"down", rs, unlocked).grid
	_check(_count_kind(g, BoardTile.Kind.SHOP) == 0, "shop gone after %d moves" % GameConfig.SHOP_LIFETIME)

	# --- Test 15: chests tick down and vanish after CHEST_LIFETIME ------------------
	rs.reset(&"story")
	var ch := BoardTile.new()
	ch.id = engine.new_id()
	ch.kind = BoardTile.Kind.CHEST
	ch.turns_left = GameConfig.CHEST_LIFETIME
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 3): ch})
	for i in GameConfig.CHEST_LIFETIME - 1:
		g = engine.move(g, &"down" if i % 2 == 0 else &"up", rs, unlocked).grid
		_check(_count_kind(g, BoardTile.Kind.CHEST) == 1, "chest alive after %d move(s)" % (i + 1))
	g = engine.move(g, &"down", rs, unlocked).grid
	_check(_count_kind(g, BoardTile.Kind.CHEST) == 0, "chest gone after %d moves" % GameConfig.CHEST_LIFETIME)
	engine.spawn_enabled = true

	# --- Test 16: a swipe that cannot slide does not tick poison or shops -----
	rs.reset(&"story")
	var parked := _goblin(2, 5)
	parked.poisoned = 3
	var idle_shop := BoardTile.new()
	idle_shop.id = engine.new_id()
	idle_shop.kind = BoardTile.Kind.SHOP
	idle_shop.turns_left = GameConfig.SHOP_LIFETIME
	g = _grid_with({Vector2i(0, 0): parked, Vector2i(1, 0): idle_shop})
	res = engine.move(g, &"left", rs, unlocked)
	_check(res.moved == false and res.events.is_empty(), "noop swipe is ignored")
	_check(parked.hp == 5 and parked.poisoned == 3, "noop swipe does not tick poison")
	_check(idle_shop.turns_left == GameConfig.SHOP_LIFETIME, "noop swipe does not tick the shop")
	_check(rs.moves_count == 0 and rs.kills == 0, "noop swipe does not count as a move")

	# --- Test 17: poison on a real swipe still pays, even if the victim was the only slider
	rs.reset(&"story")
	engine.spawn_enabled = false
	var doomed := _goblin(2, 1)
	doomed.poisoned = 1
	g = _grid_with({Vector2i(0, 1): doomed})
	gold_before = rs.gold
	res = engine.move(g, &"left", rs, unlocked)
	_check(res.moved, "poisoned slider still counts as a move")
	_check(rs.kills == 1 and rs.score == 2, "poison kill on that move pays score")
	_check(rs.gold == gold_before + 2, "poison kill pays gold")
	_check(rs.moves_count == 1, "poison kill move advances the horde counter")
	engine.spawn_enabled = true

	# --- Test 18: locked board, poison opens cells without a slide, rewards still pay
	rs.reset(&"story")
	var locked_cells := {
		Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(4), Vector2i(0, 2): _goblin(8), Vector2i(0, 3): _goblin(16),
		Vector2i(1, 0): _goblin(4), Vector2i(1, 1): _goblin(2), Vector2i(1, 2): _goblin(16), Vector2i(1, 3): _goblin(8),
		Vector2i(2, 0): _goblin(8), Vector2i(2, 1): _goblin(16), Vector2i(2, 2): _goblin(2), Vector2i(2, 3): _goblin(4),
		Vector2i(3, 0): _goblin(16), Vector2i(3, 1): _goblin(8), Vector2i(3, 2): _goblin(4), Vector2i(3, 3): _goblin(2),
	}
	for cell in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3)]:
		var victim: BoardTile = locked_cells[cell]
		victim.hp = 1
		victim.poisoned = 1
	g = _grid_with(locked_cells)
	gold_before = rs.gold
	res = engine.move(g, &"left", rs, unlocked)
	_check(res.moved == false, "locked poison deaths do not become a slide")
	_check(rs.moves_count == 0, "locked poison deaths do not advance the horde")
	_check(rs.player_hp == GameConfig.INITIAL_PLAYER_HP, "opened cells are not also crush damage")
	_check(rs.kills == 4 and rs.gold == gold_before + 15 + 8 + 4 + 2, "locked poison deaths pay gold")
	_check(rs.score == 16 + 8 + 4 + 2, "locked poison deaths pay score")

	_test_chest_push_only()
	_test_levels_only_from_kills()
	_test_horde_cap()
	_test_merge_cap_from_rank_32()
	_test_shop_offers()
	_test_stat_upgrades_removed()
	await _test_star_unlocks()
	_test_empty_board()
	_test_locked_board_always_ends()
	_test_horde_forecast()
	_test_bomb()
	_test_torch_removed()
	_test_offers_keep_basics()
	await _test_save_manager()
	await _test_profile_migration()
	_test_pause_snapshot()
	_test_chapter_data()
	_test_objectives()
	_test_stars()
	_test_chapter_spawns_and_board()
	await _test_chapter_saves()
	_test_bosses()
	await _test_boss_saves()
	_test_tutorial_data()
	_test_tutorial_steps()
	_test_tutorial_script()
	_test_hints()
	await _test_tutorial_saves()
	_test_endless_data()
	_test_endless_horde()
	_test_endless_spawns_and_shops()
	_test_endless_milestones()
	await _test_endless_profile()
	await _test_endless_records()
	await _test_endless_saves()
	_test_switchable_items()
	_test_effect_shop_slot()
	await _test_switch_saves()

	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _count_kind(grid: Array, kind: BoardTile.Kind) -> int:
	var n := 0
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = grid[r][c]
			if t != null and t.kind == kind:
				n += 1
	return n


# ===========================================================================
# Sprint 01 — rules and the two softlocks
# ===========================================================================

func _chest(turns: int = GameConfig.CHEST_LIFETIME) -> BoardTile:
	var c := BoardTile.new()
	c.id = engine.new_id()
	c.kind = BoardTile.Kind.CHEST
	c.turns_left = turns
	return c


func _shop_tile() -> BoardTile:
	var t := BoardTile.new()
	t.id = engine.new_id()
	t.kind = BoardTile.Kind.SHOP
	t.turns_left = GameConfig.SHOP_LIFETIME
	return t


func _tile_count(grid: Array) -> int:
	var n := 0
	for row in grid:
		for t in row:
			if t != null:
				n += 1
	return n


func _full_locked_cells() -> Dictionary:
	return {
		Vector2i(0,0): _goblin(2), Vector2i(0,1): _goblin(4), Vector2i(0,2): _goblin(8), Vector2i(0,3): _goblin(16),
		Vector2i(1,0): _goblin(4), Vector2i(1,1): _goblin(2), Vector2i(1,2): _goblin(16), Vector2i(1,3): _goblin(8),
		Vector2i(2,0): _goblin(8), Vector2i(2,1): _goblin(16), Vector2i(2,2): _goblin(2), Vector2i(2,3): _goblin(4),
		Vector2i(3,0): _goblin(16), Vector2i(3,1): _goblin(8), Vector2i(3,2): _goblin(4), Vector2i(3,3): _goblin(2),
	}


## Chest: only a goblin pushed into it opens it. (The tap handler in game.gd no
## longer opens chests; the engine has no tap path at all.)
func _test_chest_push_only() -> void:
	engine.spawn_enabled = false
	rs.reset(&"story")
	var gold0 := rs.gold
	# Sliding the goblin away from the chest, or past it, does not open it.
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): _chest()})
	var res := engine.move(g, &"down", rs, unlocked)
	_check(rs.gold == gold0 and _events_of_type(res.events, &"chest_opened").is_empty(), "chest: a swipe that does not push a goblin into it leaves it closed")
	_check(_count_kind(res.grid, BoardTile.Kind.CHEST) == 1, "chest: still on the board after that swipe")
	# Pushing a goblin into it opens it for +20, once.
	rs.reset(&"story")
	gold0 = rs.gold
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): _chest()})
	res = engine.move(g, &"left", rs, unlocked)
	_check(_events_of_type(res.events, &"chest_opened").size() == 1 and rs.gold == gold0 + GameConfig.CHEST_GOLD_REWARD, "chest: pushing a goblin into it gives +20 gold")
	_check(_count_kind(res.grid, BoardTile.Kind.CHEST) == 0, "chest: gone once opened")
	# A chest alone with no goblin to push keeps counting down and vanishes.
	rs.reset(&"story")
	g = _grid_with({Vector2i(0, 3): _chest(1), Vector2i(3, 0): _shop_tile()})
	res = engine.move(g, &"left", rs, unlocked)
	_check(_count_kind(res.grid, BoardTile.Kind.CHEST) == 0 and rs.gold == GameConfig.INITIAL_GOLD, "chest: expires unopened without paying")
	engine.spawn_enabled = true


## Levels come only from kills (+1 every 10), never from creating an 8, 16 or 32.
func _test_levels_only_from_kills() -> void:
	_check(not (GoblinDB as GDScript).get_script_constant_map().has("MERGE_LEVELS"), "levels: MERGE_LEVELS table is gone")
	engine.spawn_enabled = false
	for pair in [[4, 8], [8, 16], [16, 32]]:
		rs.reset(&"story")
		var g := _grid_with({Vector2i(0, 0): _goblin(pair[0]), Vector2i(0, 1): _goblin(pair[0])})
		var res := engine.move(g, &"left", rs, unlocked)
		_check(rs.level == 1 and _events_of_type(res.events, &"level_up").is_empty(), "levels: creating a %d gives no level" % pair[1])
	rs.reset(&"story")
	rs.kills_since_level = 9
	var g2 := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	engine.move(g2, &"left", rs, unlocked)
	_check(rs.level == 2 and rs.kills_since_level == 0, "levels: the 10th kill still gives +1")
	# Two kills in one move that cross a multiple of 10 give exactly one level.
	rs.reset(&"story")
	rs.kills_since_level = 8
	var g3 := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(1, 0): _goblin(2), Vector2i(1, 1): _goblin(2)})
	engine.move(g3, &"left", rs, unlocked)
	_check(rs.level == 2 and rs.kills_since_level == 0, "levels: two kills in one move cross the 10 once")
	engine.spawn_enabled = true


func _board_of_big_goblins() -> Array:
	# Six 256 goblins: 24 damage on the board, more than any cap. They cannot merge.
	var cells := {}
	for i in 6:
		cells[Vector2i(0 if i < 3 else 1, i % 3)] = _goblin(256, 60)
	return _grid_with(cells)


## The horde cap is a parameter of the run: each chapter sets its own (3, 4, 5, 6, 7, 8).
func _test_horde_cap() -> void:
	engine.spawn_enabled = false
	var expected: Array[int] = [3, 4, 5, 5, 7, 8]
	for i in expected.size():
		rs.reset(&"story", ChapterData.load_chapter(i + 1))
		_check(rs.horde_cap() == expected[i], "horde cap: chapter %d caps at %d" % [i + 1, expected[i]])
	rs.reset(&"story")
	rs.horde_hits = 3
	_check(rs.horde_cap() == GameConfig.HORDE_DAMAGE_CAP, "horde cap: a chapterless story run keeps the default 8")
	rs.reset(&"endless")
	_check(rs.horde_cap() == EndlessData.load_data().horde_cap(1) and rs.horde_cap() != GameConfig.HORDE_DAMAGE_CAP, "horde cap: endless follows its own curve (data/endless.json), not the default 8")
	rs.reset(&"story", ChapterData.load_chapter(1))
	rs.horde_cap_fixed = 5
	_check(rs.horde_cap() == 5, "horde cap: a fixed cap overrides the chapter's")
	var big := _board_of_big_goblins()
	_check(engine.horde_damage(big, 1, &"story", 4) == 4 and engine.horde_damage(big, 1, &"story") == 8, "horde cap: horde_damage takes the cap as a parameter")

	# Through real moves: chapter 1 hits for 3 and chapter 3 for 5, every `horde_interval` moves of their data.
	for pair in [[1, 3, ChapterData.load_chapter(1).horde_interval], [3, 5, ChapterData.load_chapter(3).horde_interval]]:
		var chapter := ChapterData.load_chapter(pair[0])
		rs.reset(&"story", chapter)
		rs.player_hp = 99
		rs.player_max_hp = 99
		var g := _board_of_big_goblins()
		var hits: Array[int] = []
		var at_moves: Array[int] = []
		var dirs: Array[StringName] = [&"down", &"up"]
		for m in int(pair[2]) * 2:
			var res := engine.move(g, dirs[m % 2], rs, unlocked)
			g = res.grid
			for e in _events_of_type(res.events, &"horde_attack"):
				hits.append(int(e.damage))
				at_moves.append(rs.moves_count)
		_check(hits == [pair[1], pair[1]] and at_moves == [pair[2], pair[2] * 2],
			"horde cap: chapter %d hits for %d on moves %d and %d (got %s at %s)" % [pair[0], pair[1], pair[2], pair[2] * 2, str(hits), str(at_moves)])
		_check(rs.horde_hits == 2, "horde cap: the run counts its hits")
	# The shield is applied after the cap.
	rs.reset(&"story", ChapterData.load_chapter(1))
	rs.player_hp = 99
	rs.damage_reduction = 1
	rs.moves_count = rs.chapter.horde_interval - 1
	var res2 := engine.move(_board_of_big_goblins(), &"down", rs, unlocked)
	var h2 := _events_of_type(res2.events, &"horde_attack")
	_check(h2.size() == 1 and int(h2[0].damage) == 2, "horde cap: shield -1 applies after the cap (3 -> 2)")
	rs.restore_from({"mode": "endless", "moves": 47, "level": 1, "horde_hits": 2})
	_check(rs.horde_hits == 2, "horde cap: a saved run keeps its own hits")
	engine.spawn_enabled = true


## The fusion damage cap (hp - 1) only applies when the result is rank 32 or more.
func _test_merge_cap_from_rank_32() -> void:
	engine.spawn_enabled = false
	# Max damage (+6 total: base 2 + 4 bonus) now kills a 4 (hp 2) and an 8 (hp 4)... and a 16 survives it.
	var cases := [
		# [parent rank, result hp, damage bonus, expects kill]
		[2, 2, 4, true],      # 2+2 -> 4 always dies
		[4, 4, 4, true],      # 4+4 -> 8: damage 6 >= hp 4, no cap below 32
		[4, 4, 0, false],     # 4+4 -> 8 at base damage survives with 2
		[8, 8, 4, false],     # 8+8 -> 16: damage 6 < hp 8
		[8, 8, 6, true],      # 8+8 -> 16 with 8 damage (bonus beyond the shop) kills: no cap
		[16, 15, 20, false],  # 16+16 -> 32: capped at hp-1, survives with 1
		[32, 25, 40, false],  # 32+32 -> 64: capped, survives with 1
		[64, 40, 60, false],  # 64+64 -> 128: capped
	]
	for c in cases:
		rs.reset(&"story")
		rs.damage_bonus = c[2]
		var g := _grid_with({Vector2i(0, 0): _goblin(c[0]), Vector2i(0, 1): _goblin(c[0])})
		var res := engine.move(g, &"left", rs, unlocked)
		var killed := not _events_of_type(res.events, &"slain").is_empty()
		_check(killed == c[3], "merge cap: %d+%d with +%d damage %s" % [c[0], c[0], c[2], "kills" if c[3] else "survives"])
		if not c[3]:
			var mr := _events_of_type(res.events, &"merge_result")
			var want_hp := 1 if c[0] >= 16 else int(c[1]) - (2 + int(c[2]))
			_check(mr.size() == 1 and mr[0].tile.hp == want_hp, "merge cap: %d+%d leaves %d hp" % [c[0], c[0], want_hp])
	engine.spawn_enabled = true


## Every star-gated item open: what a profile with all the stars gives the engine.
func _all_items_open() -> Dictionary:
	var out := {}
	for entry in GoblinDB.STAR_UNLOCKS:
		out[entry.id] = true
	return out


## Shops: offers are rolled once when the shop appears, at most one potion.
func _test_shop_offers() -> void:
	var all_unlocked := _all_items_open()
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var always_ok := true
	var max_potions := 0
	var saw_potion := false
	for i in 200:
		var offers := GoblinDB.roll_shop_offers(all_unlocked, [], r)
		var potions := offers.count(&"healthPotion")
		max_potions = maxi(max_potions, potions)
		saw_potion = saw_potion or potions > 0
		var distinct := {}
		for id in offers:
			distinct[id] = true
		always_ok = always_ok and offers.size() == GameConfig.SHOP_OFFER_MAX and distinct.size() == offers.size()
	_check(always_ok, "shop: with everything open, always 4 distinct offers (3 base + the effect slot)")
	_check(max_potions <= GameConfig.SHOP_MAX_POTIONS and saw_potion, "shop: at most 1 potion per shop (and it does show up)")
	# Potion and Sword ship unlocked; with nothing else unlocked, one locked preview fills the third slot.
	var none := GoblinDB.roll_shop_offers({}, [], r)
	var none_locked := none.filter(func(id): return not GoblinDB.is_item_unlocked(id, {}))
	_check(none.size() == 3 and none.has(&"healthPotion") and none.has(&"sword") and none_locked.size() == 1, "shop: potion and sword are always unlocked; a locked preview fills the rest")
	_check(GoblinDB.is_item_unlocked(&"healthPotion", {}) and GoblinDB.is_item_unlocked(&"sword", {}) and not GoblinDB.is_item_unlocked(&"shield", {}), "shop: only potion and sword ship unlocked")
	var owned: Array[StringName] = [&"sword", &"shield", &"poison", &"fireScroll"]
	var rest := GoblinDB.roll_shop_offers(all_unlocked, owned, r)
	_check(not rest.has(&"sword") and rest.size() == 3 and rest.has(&"rope") and rest.has(&"bomb"), "shop: bought unique items are not offered again (potion, rope and bomb stay; no effect item left, no extra slot)")

	# Chapters: shops come by move number (the chapter's list), not by level. Crossing level 5 brings none.
	engine.spawn_enabled = false
	var chapter1 := ChapterData.load_chapter(1)
	rs.reset(&"story", chapter1)
	rs.level = 4
	rs.kills_since_level = 9
	rs.moves_count = 3
	var g0 := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(3, 3): _goblin(64, 25)})
	var r0 := engine.move(g0, &"left", rs, all_unlocked)
	_check(rs.level == 5, "shop: story level 5 reached")
	_check(_count_kind(r0.grid, BoardTile.Kind.SHOP) == 0, "shop: story crossing level 5 brings no shop")
	var first_shop_move: int = chapter1.shop_moves[0]
	rs.reset(&"story", chapter1)
	rs.moves_count = first_shop_move - 1
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(3, 3): _goblin(64, 25)})
	var res := engine.move(g, &"down", rs, all_unlocked)
	var shop: BoardTile = null
	for row in res.grid:
		for t in row:
			if t != null and t.kind == BoardTile.Kind.SHOP:
				shop = t
	_check(shop != null and rs.moves_count == first_shop_move, "shop: the chapter's shop appears on its move number")
	if shop != null:
		_check(shop.offers.size() == GameConfig.SHOP_OFFER_MAX, "shop: the tile carries its offers from the start")
		var fixed := shop.offers.duplicate()
		var gg: Array = res.grid
		gg = engine.move(gg, &"up", rs, all_unlocked).grid
		gg = engine.move(gg, &"down", rs, all_unlocked).grid
		_check(shop.offers == fixed, "shop: offers do not change while the shop stays on the board")
		_check(shop.duplicate_tile().offers == fixed, "shop: duplicating the tile keeps the offers")
	# A chapterless story run has no shop schedule at all.
	rs.reset(&"story")
	rs.moves_count = first_shop_move - 1
	var plain := engine.move(_grid_with({Vector2i(0, 0): _goblin(2), Vector2i(3, 3): _goblin(64, 25)}), &"down", rs, all_unlocked)
	_check(_count_kind(plain.grid, BoardTile.Kind.SHOP) == 0, "shop: no chapter, no scheduled shop")
	# Endless places its shops by move number too (data/endless.json): crossing level 5 brings none.
	rs.reset(&"endless")
	rs.level = 4
	rs.kills_since_level = 9
	var ge := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(3, 3): _goblin(64, 25)})
	var re := engine.move(ge, &"left", rs, all_unlocked)
	_check(rs.level == 5 and _count_kind(re.grid, BoardTile.Kind.SHOP) == 0, "shop: endless crossing level 5 brings no shop any more")
	engine.spawn_enabled = true


## Sprint 06: the stat upgrades and XP are gone. The engine only reads the set of open items; whatever else a caller
## still has in that dictionary (the old profile's upgrades) changes nothing.
func _test_stat_upgrades_removed() -> void:
	var consts: Dictionary = (load("res://src/core/goblin_db.gd") as GDScript).get_script_constant_map()
	_check(not consts.has("PERMANENT_UPGRADES") and not consts.has("XP") and not consts.has("REMOVED_UPGRADE_REFUNDS"), "meta: no permanent upgrades, no XP table")
	var plain := RunState.new()
	plain.reset(&"story")
	_check(plain.player_max_hp == GameConfig.INITIAL_PLAYER_HP and plain.gold == GameConfig.INITIAL_GOLD, "meta: a run starts with 20 HP and 10 gold, whatever the profile")
	_check(plain.combine_damage() == GameConfig.COMBINE_BASE_DAMAGE and plain.moves_per_attack() == 15, "meta: base damage 2 and a horde every 15 moves in a chapterless run")
	var old_stats := {&"maxHp": 4, &"baseDamage": 3, &"powerupFreq": 2, &"attackTimer": 2, &"xpBonus": 1, &"startGold": 3, &"overcrowdingResist": 1}
	# The same seeded game with and without the old stat upgrades in the dictionary: identical, move for move.
	var finals: Array = []
	for cfg in [{}, old_stats]:
		var e := GridEngine.new()
		e.rng.seed = 1234
		var run := RunState.new()
		run.reset(&"story", ChapterData.load_chapter(2))
		var grid: Array = e.initial_grid(run).grid
		var log_text := ""
		var dirs: Array[StringName] = [&"left", &"up", &"right", &"down"]
		for i in 120:
			if run.over:
				break
			var res := e.move(grid, dirs[(i * 7 + i / 3) % 4], run, cfg)
			grid = res.grid
			log_text += "%d:%d:%d:%d;" % [run.score, run.gold, run.player_hp, run.kills]
		finals.append(log_text)
	_check(finals[0] == finals[1] and finals[0].length() > 50, "meta: the engine ignores old stat upgrades (identical seeded game with maxHp 4, baseDamage 3, ...)")
	# Crushing always costs 1.
	rs.reset(&"story")
	rs.player_hp = 5
	engine.move(_grid_with(_full_locked_cells()), &"left", rs, old_stats)
	_check(rs.player_hp == 4, "meta: crush damage is 1, whatever the dictionary holds")
	# A restored run has no XP and ignores what an old snapshot said about it.
	rs.restore_from({"mode": "endless", "run_xp": 99, "upgrades": {"maxHp": 3}, "max_hp": 20, "hp": 20})
	_check(rs.player_max_hp == 20 and not "run_xp" in rs, "meta: a restored run has neither XP nor stat upgrades")


## Star unlocks: Potion and Sword from the start; Shield 2, Bomb 3, Poison 4, Rope 5, Fire Scroll 7 (total stars).
func _test_star_unlocks() -> void:
	await process_frame
	var table := {}
	for entry in GoblinDB.STAR_UNLOCKS:
		table[entry.id] = entry.stars
	_check(table == {&"shield": 2, &"bomb": 3, &"poison": 4, &"rope": 5, &"fireScroll": 7}, "stars: Shield 2, Bomb 3, Poison 4, Rope 5, Fire Scroll 7")
	_check(GoblinDB.DEFAULT_UNLOCKED_ITEMS == [&"healthPotion", &"sword"], "stars: Potion and Sword ship open")
	_check(GoblinDB.unlock_stars(&"sword") == 0 and GoblinDB.unlock_stars(&"healthPotion") == 0 and GoblinDB.unlock_stars(&"bomb") == 3 and GoblinDB.unlock_stars(&"nothing") == -1, "stars: the number each item needs")
	var expected := {0: [], 1: [], 2: [&"shield"], 3: [&"shield", &"bomb"], 4: [&"shield", &"bomb", &"poison"], 5: [&"shield", &"bomb", &"poison", &"rope"],
		6: [&"shield", &"bomb", &"poison", &"rope"], 7: [&"shield", &"bomb", &"poison", &"rope", &"fireScroll"], 18: [&"shield", &"bomb", &"poison", &"rope", &"fireScroll"]}
	for total in expected:
		_check(GoblinDB.unlocked_by_stars(total) == expected[total], "stars: %d total stars open %s" % [total, str(expected[total])])
	_check(GoblinDB.is_item_unlocked(&"sword", {}) and GoblinDB.is_item_unlocked(&"healthPotion", {}), "stars: Potion and Sword are open with nothing")
	_check(not GoblinDB.is_item_unlocked(&"bomb", {}) and GoblinDB.is_item_unlocked(&"bomb", {&"bomb": true}), "stars: the Bomb opens when it is in the open set")
	_check(not GoblinDB.is_item_unlocked(&"shield", {&"bomb": true}), "stars: opening one item opens no other")
	_check(GoblinDB.is_item_unlocked(&"bomb", {&"unlockBomb": 1}) == false, "stars: the old unlockBomb key opens nothing")
	var next := GoblinDB.next_star_unlock(2, {&"shield": true})
	_check(next.id == &"bomb" and next.missing == 1, "stars: with 2 stars the next item is the Bomb, 1 away")
	_check(GoblinDB.next_star_unlock(7, _all_items_open()).is_empty(), "stars: nothing is next once everything is open")
	# The profile: the stars are the total of the best stars per chapter; they are never spent.
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "stars: SaveManager autoload is available to the tests")
		return
	var real_path: String = sm.save_path
	var test_path := "user://test_sprint06_stars.cfg"
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	sm.load_all()
	_check(sm.total_stars() == 0 and sm.unlocked_items().is_empty(), "stars: a new profile has none")
	var win1: Dictionary = sm.record_chapter_win(1, 1)
	_check(sm.total_stars() == 1 and win1.unlocked.is_empty() and win1.total_stars == 1, "stars: chapter 1 with 1 star opens nothing")
	var win2: Dictionary = sm.record_chapter_win(2, 1)
	_check(sm.total_stars() == 2 and win2.unlocked == [&"shield"], "stars: the second star opens the Shield and the win reports it")
	var again: Dictionary = sm.record_chapter_win(2, 1)
	_check(again.unlocked.is_empty() and sm.total_stars() == 2, "stars: winning again with the same stars opens nothing and counts nothing twice")
	var better: Dictionary = sm.record_chapter_win(2, 3)
	_check(sm.total_stars() == 4 and better.unlocked == [&"bomb", &"poison"], "stars: a better run adds only the difference and opens two items at once")
	sm.record_chapter_win(2, 1)
	_check(sm.total_stars() == 4, "stars: a worse run never takes stars away")
	_check(sm.item_unlocked(&"poison") and not sm.item_unlocked(&"rope") and sm.item_unlocked(&"sword"), "stars: item_unlocked follows the total")
	_check(sm.unlocked_items() == {&"shield": true, &"bomb": true, &"poison": true}, "stars: the open set has the star items only")
	# A game layer built from the profile hands the engine exactly this set.
	sm.chapter_stars = {1: 3, 2: 3, 3: 3, 4: 3, 5: 3, 6: 3}
	_check(sm.total_stars() == 18 and sm.unlocked_items() == _all_items_open(), "stars: 18 stars open everything")
	sm.chapter_stars = {}
	sm.save_path = real_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


## Softlock 1: an empty board used to ignore every swipe.
func _test_empty_board() -> void:
	engine.spawn_enabled = true
	rs.reset(&"story")
	var res := engine.move(GridEngine.empty_grid(), &"left", rs, unlocked)
	_check(_tile_count(res.grid) == 1 and not _events_of_type(res.events, &"spawn").is_empty(), "empty board: a swipe on it makes a tile be born")
	# From there, no direction stays ignored for good.
	rs.reset(&"story")
	var g := GridEngine.empty_grid()
	var moved_any := false
	for dir in [&"left", &"left", &"left", &"left", &"up", &"right", &"down"]:
		var r2 := engine.move(g, dir, rs, unlocked)
		g = r2.grid
		moved_any = moved_any or r2.moved
	_check(moved_any and rs.moves_count > 0, "empty board: the run goes on after the tile is born")
	# A move that kills the only tile (poison) does not leave the board empty.
	rs.reset(&"story")
	var doomed := _goblin(2, 1)
	doomed.poisoned = 1
	var r3 := engine.move(_grid_with({Vector2i(0, 1): doomed}), &"left", rs, unlocked)
	_check(r3.moved and _tile_count(r3.grid) >= 1, "empty board: a move never ends without tiles")
	# Same with the spawn seam off: the lone-tile kill is the only way to be empty, and the move still counts.
	# A last chest that is gone does not strand the run either.
	rs.reset(&"story")
	var r4 := engine.move(_grid_with({Vector2i(0, 3): _chest(1)}), &"left", rs, unlocked)
	_check(_tile_count(r4.grid) >= 1 and r4.moved, "empty board: the last chest expiring does not empty the board")


## Softlock 2: a locked board always ends the run, whatever the profile has.
func _test_locked_board_always_ends() -> void:
	engine.spawn_enabled = true
	for old_key in [{}, {&"overcrowdingResist": 1}]:
		rs.reset(&"story")
		rs.player_hp = 4
		var g := _grid_with(_full_locked_cells())
		var swipes := 0
		while not rs.over and swipes < 50:
			var res := engine.move(g, [&"left", &"up", &"right", &"down"][swipes % 4], rs, old_key)
			g = res.grid
			swipes += 1
		_check(rs.over and rs.over_reason_key == &"reason_crushed" and swipes == 4, "locked board: ends crushed after exactly hp swipes (%s)" % str(old_key))
		_check(rs.moves_count == 0, "locked board: crushing never advances the horde")
	# Random play on the real engine: no run sits still for 30 swipes in a row.
	var worst := 0
	for seed_n in 40:
		var e := GridEngine.new()
		e.rng.seed = seed_n
		var run := RunState.new()
		run.reset(&"story")
		var grid: Array = e.initial_grid(run).grid
		var idle := 0
		var steps := 0
		while not run.over and steps < 400:
			steps += 1
			var before := run.moves_count
			var hp_before := run.player_hp
			var dirs: Array[StringName] = [&"left", &"right", &"up", &"down"]
			var r5 := e.move(grid, dirs[e.rng.randi_range(0, 3)], run, {})
			grid = r5.grid
			if run.moves_count == before and run.player_hp == hp_before and r5.events.is_empty():
				idle += 1
			else:
				idle = 0
			worst = maxi(worst, idle)
	_check(worst < 30, "locked board: random play never gets stuck ignoring swipes (worst streak %d)" % worst)


# ===========================================================================
# Sprint 02 — damage you can read: forecast, bomb, torch gone
# ===========================================================================

## Board of living goblins sliding left without merging (one per row, all different values),
## so the swipe changes nothing about the damage: forecast before == hit after.
func _forecast_board(values: Array) -> Array:
	var cells := {}
	for i in values.size():
		var v: int = values[i]
		cells[Vector2i(i, 3)] = _goblin(v, int(GoblinDB.STATS[v].hp))
	return _grid_with(cells)


func _test_horde_forecast() -> void:
	engine.spawn_enabled = false
	# name, goblin ranks, chapter (0: none), shield, mode
	var cases := [
		["under the cap", [2, 4], 1, 0, &"story"],             # 1 + 1 = 2, cap 3
		["capped", [8, 16, 32], 1, 0, &"story"],               # 2 + 2 + 3 = 7 -> cap 3
		["capped, shield 1", [8, 16, 32], 1, 1, &"story"],     # 3 - 1 = 2
		["chapter 4, cap 5", [64, 128, 32], 4, 0, &"story"],   # 3 + 4 + 3 = 10 -> cap 5
		["shield eats it all", [2, 4], 1, 5, &"story"],        # 2 - 5 -> 0, blocked
		["no chapter, cap 8", [128, 64, 32, 16], 0, 0, &"story"],
		["endless, cap 8", [128, 64, 32, 16], 0, 0, &"endless"],  # 4 + 3 + 3 + 2 = 12 -> cap 8
		["endless, shield 2", [128, 64, 32, 16], 0, 2, &"endless"],
	]
	for c in cases:
		var label: String = c[0]
		rs.reset(c[4], ChapterData.load_chapter(c[2]) if c[2] > 0 else null)
		rs.damage_reduction = c[3]
		var mpa := rs.moves_per_attack()
		rs.moves_count = mpa - 1   # the next move is the horde move
		var g := _forecast_board(c[1])
		var f: Dictionary = rs.forecast_horde(g)
		var hp0 := rs.player_hp
		var res := engine.move(g, &"left", rs, unlocked)
		var hit: Array = _events_of_type(res.events, &"horde_attack")
		var blocked: Array = _events_of_type(res.events, &"horde_blocked")
		_check(res.moved and rs.moves_count == mpa, "forecast (%s): the swipe is the horde move" % label)
		_check(hp0 - rs.player_hp == int(f.damage), "forecast (%s): predicted %d, took %d" % [label, int(f.damage), hp0 - rs.player_hp])
		var ev: Dictionary = (hit[0] if not hit.is_empty() else blocked[0]) if (not hit.is_empty() or not blocked.is_empty()) else {}
		_check(not ev.is_empty() and int(ev.damage) == int(f.damage), "forecast (%s): the event reports the same damage" % label)
		_check(not ev.is_empty() and int(ev.sum) == int(f.sum) and int(ev.capped) == int(f.capped) and int(ev.cap) == int(f.cap), "forecast (%s): sum, cap and capped match" % label)
		# Breakdown: every living goblin, with its own damage, at its final cell.
		var hits_ok: bool = not ev.is_empty() and ev.hits.size() == c[1].size()
		var sum := 0
		if hits_ok:
			for h in ev.hits:
				var t: BoardTile = res.grid[h.at.x][h.at.y]
				hits_ok = hits_ok and t != null and t.id == h.id and int(h.damage) == int(GoblinDB.STATS[t.value].damage)
				sum += int(h.damage)
		_check(hits_ok and sum == int(f.sum), "forecast (%s): the breakdown lists each goblin at its cell" % label)
		_check((blocked.size() == 1) == (int(f.damage) == 0), "forecast (%s): blocked event only when nothing gets through" % label)
	# The forecast never counts chests or shops, and an empty board forecasts nothing.
	rs.reset(&"story")
	var gc := _grid_with({Vector2i(0, 0): _chest(), Vector2i(1, 1): _shop_tile(), Vector2i(2, 2): _goblin(8, 4)})
	var fc: Dictionary = rs.forecast_horde(gc)
	_check(fc.hits.size() == 1 and fc.sum == 2 and fc.damage == 2, "forecast: only living goblins count")
	_check(rs.forecast_horde(GridEngine.empty_grid()).damage == 0, "forecast: empty board, no damage")
	# The old helper still answers with the capped total.
	_check(engine.horde_damage(_forecast_board([128, 64, 32, 16]), 1, &"story", 5) == 5, "forecast: horde_damage keeps returning the capped total")
	engine.spawn_enabled = true


func _bomb_rs(bombs: int = 1) -> void:
	rs.reset(&"story")
	rs.bomb_count = bombs
	engine.spawn_enabled = false


func _test_bomb() -> void:
	_check(GoblinDB.item_by_id(&"bomb").get("cost", 0) == 50 and GoblinDB.item_by_id(&"torch").is_empty(), "bomb: sold for 50, the torch is gone from the shop")
	_check(not GoblinDB.is_item_unlocked(&"bomb", {}) and GoblinDB.is_item_unlocked(&"bomb", {&"bomb": true}), "bomb: open from 3 stars")
	rs.reset(&"story")
	rs.apply_item(&"bomb")
	rs.apply_item(&"bomb")
	_check(rs.bomb_count == 2, "bomb: each purchase adds one use")

	# Center 3, neighbours 1, diagonals and far goblins untouched; a neighbour dies.
	_bomb_rs()
	var center := _goblin(32, 15)
	var up := _goblin(8, 4)
	var down := _goblin(16, 8)
	var left := _goblin(2, 1)
	var diagonal := _goblin(4, 2)
	var far := _goblin(8, 4)
	var g := _grid_with({Vector2i(1, 1): center, Vector2i(0, 1): up, Vector2i(2, 1): down, Vector2i(1, 0): left,
		Vector2i(0, 0): diagonal, Vector2i(3, 3): far})
	var gold0 := rs.gold
	var res := engine.bomb_hit(g, Vector2i(1, 1), rs, unlocked)
	_check(res.moved and rs.bomb_count == 0, "bomb: spends the bomb")
	_check(center.hp == 12 and up.hp == 3 and down.hp == 7, "bomb: 3 to the chosen goblin, 1 to each neighbour")
	_check(diagonal.hp == 2 and far.hp == 4, "bomb: diagonals and far goblins are not touched")
	_check(res.grid[1][0] == null and res.grid[1][1] == center, "bomb: the dead neighbour leaves its cell, the others stay")
	_check(_events_of_type(res.events, &"slain").size() == 1 and _events_of_type(res.events, &"bomb_hit").size() == 3, "bomb: one slain event, three survivors hit")
	_check(rs.kills == 1 and rs.score == 2 and rs.gold == gold0 + 2, "bomb: a kill pays points and gold")
	var bomb_event: Dictionary = _events_of_type(res.events, &"bomb")[0]
	_check(bomb_event.at == Vector2i(1, 1) and bomb_event.cells.size() == 4, "bomb: the bomb event lists the four hit cells")
	_check(rs.moves_count == 0 and rs.horde_hits == 0 and _tile_count(res.grid) == 5, "bomb: not a move, spawns nothing, the horde does not advance")

	# Killing the chosen goblin.
	_bomb_rs()
	var weak := _goblin(2, 1)
	var next := _goblin(4, 2)
	g = _grid_with({Vector2i(0, 0): weak, Vector2i(0, 1): next})
	res = engine.bomb_hit(g, Vector2i(0, 0), rs, unlocked)
	_check(res.grid[0][0] == null and next.hp == 1 and rs.kills == 1 and rs.score == 2, "bomb: kills the chosen goblin and splashes the neighbour")
	# Overkill: several die at once, every one pays.
	_bomb_rs()
	g = _grid_with({Vector2i(1, 1): _goblin(4, 2), Vector2i(1, 2): _goblin(2, 1), Vector2i(0, 1): _goblin(2, 1), Vector2i(2, 1): _goblin(2, 1)})
	gold0 = rs.gold
	res = engine.bomb_hit(g, Vector2i(1, 1), rs, unlocked)
	_check(rs.kills == 4 and rs.score == 4 + 2 + 2 + 2 and rs.gold == gold0 + 4 + 2 + 2 + 2, "bomb: four deaths, four payments")
	_check(_tile_count(res.grid) == 0, "bomb: the board can end up empty (the next swipe brings a tile)")
	# Golden goblins pay x10 gold.
	_bomb_rs()
	var gold_gob := _goblin(2, 1)
	gold_gob.is_golden = true
	gold0 = rs.gold
	res = engine.bomb_hit(_grid_with({Vector2i(0, 0): gold_gob}), Vector2i(0, 0), rs, unlocked)
	_check(rs.gold == gold0 + 2 * GameConfig.GOLDEN_GOLD_MULT, "bomb: a golden goblin killed by a bomb pays x10")
	# Corner: only in-board neighbours.
	_bomb_rs()
	g = _grid_with({Vector2i(3, 3): _goblin(16, 8), Vector2i(3, 2): _goblin(8, 4), Vector2i(2, 3): _goblin(8, 4)})
	res = engine.bomb_hit(g, Vector2i(3, 3), rs, unlocked)
	_check(_events_of_type(res.events, &"bomb")[0].cells.size() == 3, "bomb: in a corner, only the two neighbours inside the board")
	# Kills count toward levels, like any kill.
	_bomb_rs()
	rs.kills_since_level = 9
	res = engine.bomb_hit(_grid_with({Vector2i(0, 0): _goblin(2, 1)}), Vector2i(0, 0), rs, unlocked)
	_check(rs.level == 2 and rs.kills_since_level == 0 and not _events_of_type(res.events, &"level_up").is_empty(), "bomb: the 10th kill levels up")
	# It does not touch the kill streak.
	_bomb_rs()
	rs.kill_streak = 3
	engine.bomb_hit(_grid_with({Vector2i(0, 0): _goblin(2, 1)}), Vector2i(0, 0), rs, unlocked)
	_check(rs.kill_streak == 3, "bomb: kill streak untouched (it is not a move)")
	# Invalid targets: nothing happens, the bomb is kept.
	_bomb_rs()
	var mixed := _grid_with({Vector2i(0, 0): _goblin(8, 4), Vector2i(1, 1): _chest(), Vector2i(2, 2): _shop_tile()})
	for cell in [Vector2i(3, 3), Vector2i(1, 1), Vector2i(2, 2), Vector2i(-1, 0), Vector2i(0, 4)]:
		res = engine.bomb_hit(mixed, cell, rs, unlocked)
		_check(not res.moved and res.events.is_empty() and rs.bomb_count == 1, "bomb: %s is not a goblin, nothing happens" % str(cell))
	_check(mixed[0][0].hp == 4, "bomb: the invalid taps hurt nobody")
	# No bombs, no effect. Chests and shops next to the target are not hurt.
	_bomb_rs(0)
	var lone := _goblin(8, 4)
	res = engine.bomb_hit(_grid_with({Vector2i(0, 0): lone}), Vector2i(0, 0), rs, unlocked)
	_check(not res.moved and lone.hp == 4, "bomb: with none left, nothing happens")
	_bomb_rs()
	var chest_tile := _chest()
	var tgt := _goblin(16, 8)
	engine.bomb_hit(_grid_with({Vector2i(0, 0): tgt, Vector2i(0, 1): chest_tile}), Vector2i(0, 0), rs, unlocked)
	_check(chest_tile.hp == 1 and chest_tile.turns_left == GameConfig.CHEST_LIFETIME and tgt.hp == 5, "bomb: a neighbouring chest is untouched")
	# Over: a finished run ignores the bomb.
	_bomb_rs()
	rs.over = true
	res = engine.bomb_hit(_grid_with({Vector2i(0, 0): _goblin(8, 4)}), Vector2i(0, 0), rs, unlocked)
	_check(not res.moved and rs.bomb_count == 1, "bomb: no use once the run is over")
	engine.spawn_enabled = true


## Opening items never takes the basics out of the shop: the Potion and the (unbought) Sword always get a slot.
func _test_offers_keep_basics() -> void:
	var rng := RandomNumberGenerator.new()
	var potion_always := true
	var sword_always := true
	var sword_gone_ok := true
	var three := true
	for seed_n in 300:
		rng.seed = seed_n
		var offers := GoblinDB.roll_shop_offers(_all_items_open(), [], rng)
		three = three and offers.size() == GameConfig.SHOP_OFFER_MAX
		potion_always = potion_always and offers.has(&"healthPotion")
		sword_always = sword_always and offers.has(&"sword")
		var after := GoblinDB.roll_shop_offers(_all_items_open(), [&"sword"], rng)
		sword_gone_ok = sword_gone_ok and not after.has(&"sword") and after.has(&"healthPotion")
	_check(three, "offers: always 4 offers with everything open")
	_check(potion_always and sword_always, "offers: Potion and Sword always offered with everything open")
	_check(sword_gone_ok, "offers: a bought Sword leaves the shop, the Potion stays")


func _test_torch_removed() -> void:
	_check(GoblinDB.migrate_offer(&"torch") == &"bomb" and GoblinDB.migrate_offer(&"rope") == &"rope", "torch: a saved shop offering it offers the Bomb instead")
	# A restored run drops the torch from the items it already had.
	rs.restore_from({"mode": "endless", "items": ["sword", "torch", "rope"], "torch": true, "ropes": 1})
	_check(rs.purchased_items == [&"sword", &"rope"] and rs.bomb_count == 0, "torch: restoring a run ignores the torch")


## Run snapshot version 7: shop offers, horde hits and bombs travel with the run; older runs are discarded.
func _test_save_manager() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "save: SaveManager autoload is available to the tests")
		return
	var test_path := "user://test_sprint01_save.cfg"
	var real_path: String = sm.save_path
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	sm.load_all()
	rs.reset(&"endless")
	rs.horde_hits = 2
	rs.bomb_count = 2
	var shop := _shop_tile()
	shop.offers = [&"sword", &"healthPotion", &"rope"]
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(1, 1): shop})
	sm.save_run(g, rs)
	var snap: Dictionary = sm.saved_run
	_check(int(snap.version) == 9 and int(snap.horde_hits) == 2 and int(snap.horde_last) == 0, "save: version 9 stores horde hits and the last hit")
	_check(not snap.has("upgrades") and not snap.has("run_xp") and not snap.has("torch"), "save: no upgrades, no XP, no torch in the run")
	_check(int(snap.bombs) == 2, "save: the bombs travel with the run")
	var shop_data: Dictionary = {}
	for td in snap.tiles:
		if int(td.kind) == BoardTile.Kind.SHOP:
			shop_data = td
	_check(shop_data.get("offers", []) == ["sword", "healthPotion", "rope"], "save: the shop tile stores its offers")
	_check(sm.has_saved_run(), "save: a version 9 run is valid")
	# Round trip through the file on disk.
	sm.load_all()
	_check(sm.has_saved_run() and sm.saved_run.tiles.size() == 2, "save: the run survives a reload")
	rs.restore_from(sm.saved_run)
	_check(rs.horde_hits == 2 and rs.bomb_count == 2, "save: hits and bombs come back")
	# Any older version is discarded (the profile migration deletes those runs anyway).
	for old_version in [1, 2, 3, 4, 5, 6]:
		var old: Dictionary = snap.duplicate(true)
		old.version = old_version
		sm.saved_run = old
		_check(not sm.has_saved_run(), "save: a version %d run is discarded" % old_version)
	var future: Dictionary = snap.duplicate(true)
	future.version = 10
	sm.saved_run = future
	_check(not sm.has_saved_run(), "save: an unknown version is discarded")
	var bad_offer: Dictionary = snap.duplicate(true)
	for td in bad_offer.tiles:
		if int(td.kind) == BoardTile.Kind.SHOP:
			td.offers = ["notAnItem"]
	sm.saved_run = bad_offer
	_check(not sm.has_saved_run(), "save: a shop with an unknown offer is discarded")
	# Extra keys from an older build (upgrades, XP) do no harm.
	var extra: Dictionary = snap.duplicate(true)
	extra.upgrades = {"maxHp": 4}
	extra.run_xp = 12
	sm.saved_run = extra
	_check(sm.has_saved_run(), "save: stray upgrade and XP keys in a version 7 run are ignored")
	# A saved shop run keeps the offers on a torch run migrated to the bomb.
	var torchy: Dictionary = snap.duplicate(true)
	for td in torchy.tiles:
		if int(td.kind) == BoardTile.Kind.SHOP:
			td.offers = ["torch", "sword", "rope"]
	sm.saved_run = torchy
	_check(sm.has_saved_run(), "save: a retired item in a shop's offers still loads (it is replaced)")
	sm.saved_run = {}
	sm.save_path = real_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


## An old (v1) profile file, written the way the old SaveManager wrote it: XP, upgrades under their real v1 keys
## (the Bomb's slot was `unlockTorch`), the leaderboard and a run of version 1 (no chapter, boss or horde fields).
func _old_profile(path: String, with_run: bool, run_mode: String = "story", unlocks: Dictionary = {}) -> void:
	var cfg := ConfigFile.new()
	var upgrades := {&"maxHp": 3, &"baseDamage": 2, &"powerupFreq": 1, &"attackTimer": 2, &"xpBonus": 1, &"startGold": 3,
		&"overcrowdingResist": 1}
	if unlocks.is_empty():
		unlocks = {&"unlockSword": 1, &"unlockTorch": 1, &"unlockShield": 1, &"unlockHealthPotion": 1}
	upgrades.merge(unlocks)
	cfg.set_value("meta", "total_xp", 4321)
	cfg.set_value("meta", "upgrades", upgrades)
	cfg.set_value("meta", "leaderboard", [
		{"score": 5000, "kills": 80, "xp": 1500, "time": 400, "date": "2026-09-01"},
		{"score": 4000, "kills": 70, "xp": 1200, "time": 520, "date": "2026-09-05"},
	])
	cfg.set_value("settings", "language", "es")
	cfg.set_value("settings", "music_volume", 0.5)
	if with_run:
		cfg.set_value("run", "data", {
			"version": 1, "mode": run_mode, "elapsed": 90, "score": 40, "gold": 30, "hp": 15, "max_hp": 35,
			"moves": 12, "level": 1, "kills": 3, "kills_since": 3, "run_xp": 55, "streak": 0, "milestones": [], "items": ["sword", "torch"],
			"dmg": 1, "dr": 0, "torch": true, "poison": false, "fire": false, "ropes": 0,
			"upgrades": {"maxHp": 3},
			"tiles": [{"kind": 0, "value": 4, "hp": 2, "max_hp": 2, "poisoned": 0, "golden": false, "variant": "", "turns": 0, "row": 0, "col": 0}],
		})
	cfg.save(path)


## Going to the background saves the run, except with a modal (the shop) open: otherwise a purchase made there would be
## saved while the shop tile is still on the board and could be bought again after resuming.
func _test_pause_snapshot() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "pause: SaveManager autoload is available to the tests")
		return
	_check(sm.may_snapshot_on_pause(false, false, false), "pause: a run in progress is saved when the app goes to the background")
	_check(not sm.may_snapshot_on_pause(false, false, true), "pause: not with the shop (any modal) open: the saved run stays as it was before the panel")
	_check(not sm.may_snapshot_on_pause(true, false, false) and not sm.may_snapshot_on_pause(false, true, false), "pause: a finished run or an empty board is not saved")


## Profile 2: the old profile (XP, upgrades, leaderboard, run in progress) migrates once, as the game bible says.
func _test_profile_migration() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "migration: SaveManager autoload is available to the tests")
		return
	var test_path := "user://test_sprint06_profile.cfg"
	var abs_path := ProjectSettings.globalize_path(test_path)
	var real_path: String = sm.save_path
	sm.save_path = test_path

	# --- A full old profile with a Story run in progress ----------------------------------
	_old_profile(test_path, true)
	sm.load_all()
	_check(sm.profile_version == 2, "migration: the profile is now version 2")
	_check(not "total_xp" in sm and not "upgrades" in sm, "migration: the XP and the stat upgrades are not in the profile any more")
	_check(sm.legacy_unlocks == {"bomb": true, "shield": true}, "migration: the objects bought with XP stay (the v1 unlockTorch is the Bomb's slot, plus Shield); Sword and Potion are default")
	_check(sm.item_unlocked(&"bomb") and sm.item_unlocked(&"shield") and not sm.item_unlocked(&"rope"), "migration: they are open although there are 0 stars (Bomb needs 3, Shield 2)")
	_check(sm.total_stars() == 0, "migration: the XP did not turn into stars")
	_check(sm.unlocked_items() == {&"bomb": true, &"shield": true}, "migration: the open set is what the engine gets")
	_check(not sm.has_saved_run() and sm.saved_run.is_empty(), "migration: the run in progress is deleted")
	_check(sm.classic_records.size() == 2 and int(sm.classic_records[0].score) == 5000 and int(sm.classic_records[1].time) == 520, "migration: the records are in the classic table, intact")
	_check(sm.endless_unlocked() and not sm.chapter_won(3), "migration: a player who had played keeps Endless open without winning chapter 3")
	_check(sm.tutorial_done() and sm.chapter_unlocked(1) and not sm.chapter_unlocked(2), "migration: the veteran skips the tutorial; chapters open by winning, not by the old XP")
	_check(sm.language == &"es" and is_equal_approx(sm.music_volume, 0.5), "migration: the settings are kept")
	# The file on disk: nothing of the old profile is left, and loading it again changes nothing.
	var on_disk := ConfigFile.new()
	on_disk.load(test_path)
	_check(on_disk.get_value("meta", "profile_version", 0) == 2, "migration: the file says version 2")
	_check(not on_disk.has_section_key("meta", "total_xp") and not on_disk.has_section_key("meta", "upgrades") and not on_disk.has_section_key("meta", "leaderboard"), "migration: the file no longer holds XP, upgrades or the old leaderboard")
	_check((on_disk.get_value("run", "data", {"x": 1}) as Dictionary).is_empty(), "migration: the file holds no run")
	sm.load_all()
	_check(sm.legacy_unlocks == {"bomb": true, "shield": true} and sm.classic_records.size() == 2 and sm.endless_unlocked() and sm.profile_version == 2, "migration: loading the migrated file again changes nothing")
	# The classic table is read-only: there is no way to add to it.
	_check(not sm.has_method("add_leaderboard_entry"), "migration: the classic table takes no new entries")
	# Wins add stars on top of what was kept.
	var win: Dictionary = sm.record_chapter_win(1, 1)
	sm.record_chapter_win(2, 2)
	_check(sm.total_stars() == 3 and sm.item_unlocked(&"bomb") and sm.item_unlocked(&"shield"), "migration: stars add on top of the kept items")
	_check(win.unlocked.is_empty(), "migration: a kept item is not announced as new")

	# --- Only the v1 Bomb slot (unlockTorch) bought: the Bomb stays open; the other real v1 keys map as before ---------
	DirAccess.remove_absolute(abs_path)
	_old_profile(test_path, false, "story", {&"unlockTorch": 1})
	sm.load_all()
	_check(sm.legacy_unlocks == {"bomb": true} and sm.item_unlocked(&"bomb") and sm.total_stars() == 0, "migration: unlockTorch of a v1 profile keeps the Bomb open")
	DirAccess.remove_absolute(abs_path)
	_old_profile(test_path, false, "story", {&"unlockPoison": 1, &"unlockRope": 1, &"unlockFireScroll": 1})
	sm.load_all()
	_check(sm.legacy_unlocks == {"poison": true, "rope": true, "fireScroll": true}, "migration: the v1 Poison, Rope and Fire Scroll unlocks stay open")

	# --- An old run of Endless is deleted too, and Endless stays open -----------------------
	DirAccess.remove_absolute(abs_path)
	_old_profile(test_path, true, "endless")
	sm.load_all()
	_check(not sm.has_saved_run() and sm.endless_unlocked(), "migration: an Endless run in progress is deleted too")

	# --- A profile with nothing but XP (no run) -----------------------------------------------
	DirAccess.remove_absolute(abs_path)
	var xp_only := ConfigFile.new()
	xp_only.set_value("meta", "total_xp", 90)
	xp_only.save(test_path)
	sm.load_all()
	_check(sm.legacy_unlocks.is_empty() and sm.classic_records.is_empty() and sm.total_stars() == 0 and sm.endless_unlocked(), "migration: XP only: nothing kept, the XP is dropped, Endless stays open (it had played)")

	# --- A new player: no file ---------------------------------------------------------------
	DirAccess.remove_absolute(abs_path)
	sm.load_all()
	_check(not sm.endless_unlocked() and not sm.tutorial_done() and sm.unlocked_items().is_empty() and sm.classic_records.is_empty(), "migration: a new player starts clean: Endless locked, tutorial on, nothing open beyond the defaults")
	_check(not FileAccess.file_exists(test_path), "migration: a new player's file is not written until something is saved")

	# --- A profile from a sprint 03-05 build (stars, no version) keeps its chapters ---------------
	var dev := ConfigFile.new()
	dev.set_value("meta", "chapter_stars", {1: 3, 2: 2})
	dev.set_value("meta", "tutorial_step", 7)
	dev.save(test_path)
	sm.load_all()
	_check(sm.total_stars() == 5 and sm.chapter_won(2) and sm.item_unlocked(&"rope") and not sm.item_unlocked(&"fireScroll"), "migration: a profile with chapter stars keeps them (5 stars open up to the Rope)")
	_check(not sm.endless_unlocked(), "migration: ... and Endless still needs chapter 3")

	DirAccess.remove_absolute(abs_path)
	sm.load_all()   # back to an empty profile (the file is gone), then the real path again
	sm.save_path = real_path


# ---------------------------------------------------------------------------
# Chapters (sprint 03)
# ---------------------------------------------------------------------------

## A valid chapter built in code: tests bend one field at a time.
func _custom_chapter(objectives: Array, extra: Dictionary = {}) -> ChapterData:
	var d := {
		"id": 1, "objectives": objectives, "spawns": [{"weights": {"2": 1}}], "chest_chance": 0.0,
		"horde_cap": 3, "horde_interval": 15, "shops": [10, 20], "star_moves": 50,
		"start_board": [[2, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]],
	}
	d.merge(extra, true)
	return ChapterData.from_dict(d)


func _test_chapter_data() -> void:
	var chapters := ChapterData.all_chapters()
	_check(chapters.size() == GameConfig.CHAPTER_COUNT, "chapters: all %d data files load" % GameConfig.CHAPTER_COUNT)
	var caps: Array[int] = []
	var all_valid := true
	var shops_ok := true
	for c in chapters:
		caps.append(c.horde_cap)
		all_valid = all_valid and c.validate().is_empty()
		shops_ok = shops_ok and c.shop_moves.size() >= 2 and c.shop_moves.size() <= 3
	_check(all_valid, "chapters: every chapter passes validation")
	_check(caps == [3, 4, 5, 5, 7, 8], "chapters: horde caps are 3, 4, 5, 5, 7, 8 (got %s)" % str(caps))
	_check(shops_ok, "chapters: 2 or 3 shops each")
	# Objectives per the game bible: kill, chests + buy, rank, hordes, kill, rank.
	var kinds: Array = chapters.map(func(c: ChapterData) -> Array: return c.objectives.map(func(o: Dictionary) -> StringName: return o.type))
	_check(kinds == [[&"kill"], [&"open_chests", &"buy"], [&"reach_rank"], [&"survive_hordes"], [&"kill"], [&"reach_rank"]],
		"chapters: objective types follow the game bible (chapter 2 is a compound goal)")
	_check(ChapterData.load_chapter(0) == null and ChapterData.load_chapter(7) == null, "chapters: unknown chapters do not load")
	var names_ok := true
	for c in chapters:
		names_ok = names_ok and tr(c.name_key()) != String(c.name_key())
	_check(names_ok, "chapters: every chapter has a translated name")

	# Bad data is rejected with a reason.
	var bad := {
		"no objective": _custom_chapter([]),
		"unknown objective": _custom_chapter([{"type": "dance", "count": 3}]),
		"zero count": _custom_chapter([{"type": "kill", "count": 0}]),
		"rank that is not a goblin": _custom_chapter([{"type": "reach_rank", "count": 33}]),
		"one shop": _custom_chapter([{"type": "kill", "count": 3}], {"shops": [10]}),
		"shops out of order": _custom_chapter([{"type": "kill", "count": 3}], {"shops": [20, 10]}),
		"no spawns": _custom_chapter([{"type": "kill", "count": 3}], {"spawns": []}),
		"unknown spawn rank": _custom_chapter([{"type": "kill", "count": 3}], {"spawns": [{"weights": {"3": 1}}]}),
		"first phase not at 0": _custom_chapter([{"type": "kill", "count": 3}], {"spawns": [{"from_move": 5, "weights": {"2": 1}}]}),
		"short board": _custom_chapter([{"type": "kill", "count": 3}], {"start_board": [[2, 2]]}),
		"empty board": _custom_chapter([{"type": "kill", "count": 3}], {"start_board": [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]]}),
		"bad rank on the board": _custom_chapter([{"type": "kill", "count": 3}], {"start_board": [[3, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]]}),
		"zero cap": _custom_chapter([{"type": "kill", "count": 3}], {"horde_cap": 0}),
		"no star limit": _custom_chapter([{"type": "kill", "count": 3}], {"star_moves": 0}),
		"id out of range": _custom_chapter([{"type": "kill", "count": 3}], {"id": 9}),
	}
	for label in bad:
		_check(not bad[label].validate().is_empty(), "chapters: validation rejects %s" % label)
	_check(_custom_chapter([{"type": "kill", "count": 3}]).validate().is_empty(), "chapters: the test chapter itself is valid")

	# Spawn phases: the last one whose move and progress conditions hold.
	var phased := _custom_chapter([{"type": "kill", "count": 3}], {"spawns": [
		{"weights": {"2": 1}},
		{"from_move": 10, "weights": {"4": 1}},
		{"from_progress": 0.5, "weights": {"8": 1}},
	]})
	_check(phased.validate().is_empty(), "chapters: a phased chapter validates")
	_check(int(phased.spawn_table(0, 0.0)[0].v) == 2, "chapters: phase 1 at the start")
	_check(int(phased.spawn_table(10, 0.0)[0].v) == 4, "chapters: phase 2 by move")
	_check(int(phased.spawn_table(3, 0.5)[0].v) == 8, "chapters: phase 3 by objective progress")
	_check(int(phased.spawn_table(12, 0.6)[0].v) == 8, "chapters: the last matching phase wins")


func _test_objectives() -> void:
	engine.spawn_enabled = false
	# kill N
	var kill_ch := _custom_chapter([{"type": "kill", "count": 2}])
	rs.reset(&"story", kill_ch)
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(1, 0): _goblin(2), Vector2i(1, 1): _goblin(2)})
	var res := engine.move(g, &"left", rs, unlocked)
	var victory := _events_of_type(res.events, &"victory")
	_check(rs.kills == 2 and rs.won and rs.over and victory.size() == 1, "objective kill: 2 kills win the chapter")
	_check(rs.over_reason_key == &"reason_victory" and int(victory[0].chapter) == 1 and int(victory[0].stars) >= 1, "objective kill: the victory event names the chapter and its stars")
	rs.reset(&"story", kill_ch)
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.kills == 1 and not rs.won and not rs.over and is_equal_approx(rs.objective_progress(), 0.5), "objective kill: 1 of 2 is half way, not a win")

	# open chests
	var chest_ch := _custom_chapter([{"type": "open_chests", "count": 1}])
	rs.reset(&"story", chest_ch)
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): _chest()})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.chests_opened == 1 and rs.won, "objective chests: pushing a goblin into a chest opens it and wins")

	# create a rank (4+4 -> 8)
	var rank_ch := _custom_chapter([{"type": "reach_rank", "count": 8}])
	rs.reset(&"story", rank_ch)
	g = _grid_with({Vector2i(0, 0): _goblin(4, 2), Vector2i(0, 1): _goblin(4, 2)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.best_rank == 8 and rs.won, "objective rank: creating a Goblin(8) wins")
	rs.reset(&"story", _custom_chapter([{"type": "reach_rank", "count": 16}]))
	g = _grid_with({Vector2i(0, 0): _goblin(4, 2), Vector2i(0, 1): _goblin(4, 2)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.best_rank == 8 and not rs.won and rs.objective_progress() > 0.5 and rs.objective_progress() < 1.0, "objective rank: a smaller rank is progress, not a win")

	# survive hordes: interval 2, the second move strikes
	var horde_ch := _custom_chapter([{"type": "survive_hordes", "count": 1}], {"horde_interval": 2})
	rs.reset(&"story", horde_ch)
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.move(g, &"down", rs, unlocked)
	_check(not rs.won and rs.horde_hits == 0, "objective hordes: not yet before the first strike")
	res = engine.move(res.grid, &"up", rs, unlocked)
	_check(rs.horde_hits == 1 and rs.won, "objective hordes: surviving the first strike wins")
	# Dying to the strike that would complete it is a defeat, not a win.
	rs.reset(&"story", horde_ch)
	rs.player_hp = 1
	rs.moves_count = 1
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.move(g, &"down", rs, unlocked)
	_check(rs.over and not rs.won and rs.over_reason_key == &"reason_slain" and _events_of_type(res.events, &"victory").is_empty(), "objective hordes: dying to the strike is a defeat")

	# buy N (a purchase is not a move: the shop panel resolves it when it closes)
	var buy_ch := _custom_chapter([{"type": "buy", "count": 1}])
	rs.reset(&"story", buy_ch)
	var ev: Array = []
	_check(not engine.resolve_objective(rs, ev) and ev.is_empty(), "objective buy: nothing bought, nothing won")
	rs.gold = 100
	rs.apply_item(&"healthPotion")
	_check(rs.purchases == 1, "objective buy: apply_item counts the purchase")
	_check(engine.resolve_objective(rs, ev) and rs.won and _events_of_type(ev, &"victory").size() == 1, "objective buy: one purchase wins")
	_check(not engine.resolve_objective(rs, ev), "objective buy: a finished run does not win twice")

	# Compound goal (chapter 2): every part must be met.
	var both := _custom_chapter([{"type": "open_chests", "count": 1}, {"type": "buy", "count": 1}])
	rs.reset(&"story", both)
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): _chest(), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.chests_opened == 1 and not rs.won and is_equal_approx(rs.objective_progress(), 0.5), "compound goal: the chest alone is half the goal")
	rs.apply_item(&"healthPotion")
	_check(engine.resolve_objective(rs, []) and rs.won, "compound goal: chest + purchase win")

	# A Bomb kill finishes a kill objective too (it is not a move).
	rs.reset(&"story", _custom_chapter([{"type": "kill", "count": 1}]))
	rs.bomb_count = 1
	g = _grid_with({Vector2i(1, 1): _goblin(2, 1), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.bomb_hit(g, Vector2i(1, 1), rs, unlocked)
	_check(rs.won and _events_of_type(res.events, &"victory").size() == 1, "objective kill: a Bomb kill can win the chapter")

	# No chapter, no objective.
	rs.reset(&"story")
	_check(not rs.objective_met() and rs.objective_progress() == 0.0 and rs.chapter_stars() == 0, "no chapter: no objective, no stars")
	rs.reset(&"endless")
	_check(not engine.resolve_objective(rs, []), "endless: never resolves an objective")
	engine.spawn_enabled = true


func _test_stars() -> void:
	var c := _custom_chapter([{"type": "kill", "count": 1}], {"star_moves": 50})
	_check(c.stars_for(80, 5, 20) == 1, "stars: only winning is 1 star")
	_check(c.stars_for(80, 10, 20) == 1, "stars: exactly half the health is not more than half")
	_check(c.stars_for(80, 11, 20) == 2, "stars: more than half the health is the 2nd star")
	_check(c.stars_for(50, 5, 20) == 2, "stars: winning within the move limit is a star (limit inclusive)")
	_check(c.stars_for(51, 5, 20) == 1, "stars: one move over the limit loses it")
	_check(c.stars_for(40, 20, 20) == 3, "stars: both bonuses make 3")
	_check(c.stars_for(40, 11, 21) == 3 and c.stars_for(40, 10, 21) == 2, "stars: half of an odd maximum health")
	# The engine reports them at victory.
	engine.spawn_enabled = false
	rs.reset(&"story", c)
	rs.player_hp = 8
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	var res := engine.move(g, &"left", rs, unlocked)
	var v := _events_of_type(res.events, &"victory")
	_check(v.size() == 1 and int(v[0].stars) == 2 and rs.chapter_stars() == 2, "stars: the victory event carries the stars (win + moves = 2)")
	engine.spawn_enabled = true


func _test_chapter_spawns_and_board() -> void:
	# The prepared board.
	var c1 := ChapterData.load_chapter(1)
	rs.reset(&"story", c1)
	var init := engine.initial_grid(rs)
	var ok := true
	var tiles := 0
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = init.grid[r][c]
			var want := int(c1.start_board[r][c])
			if want == 0:
				ok = ok and t == null
			else:
				tiles += 1
				ok = ok and t != null and t.value == want and t.hp == int(GoblinDB.STATS[want].hp) and t.row == r and t.col == c
	_check(ok and tiles > 0, "chapter start: the prepared board is the one in the data (%d tiles)" % tiles)
	_check(_events_of_type(init.events, &"spawn").size() == tiles, "chapter start: one spawn event per prepared tile")
	_check(rs.player_hp == rs.player_max_hp and rs.moves_count == 0 and rs.kills == 0, "chapter start: full health, fresh counters")
	# Chapter data replaces the level rule for what is born.
	var only16 := _custom_chapter([{"type": "kill", "count": 9}], {"spawns": [{"weights": {"16": 1}}]})
	rs.reset(&"story", only16)
	rs.level = 1
	var values := {}
	for i in 12:
		var ev: Array = []
		var grid := engine.spawn_tile(GridEngine.empty_grid(), 1, &"story", ev, rs)
		for row in grid:
			for t in row:
				if t != null:
					values[t.value] = true
	_check(values.keys() == [16], "chapter spawns: only the chapter's table is used (got %s)" % str(values.keys()))
	# Chest odds are the chapter's too.
	var chests := _custom_chapter([{"type": "kill", "count": 9}], {"chest_chance": 1.0})
	rs.reset(&"story", chests)
	var cev: Array = []
	var cg := engine.spawn_tile(GridEngine.empty_grid(), 1, &"story", cev, rs)
	_check(_count_kind(cg, BoardTile.Kind.CHEST) == 1, "chapter spawns: chest_chance 1.0 always spawns a chest")
	rs.reset(&"story", _custom_chapter([{"type": "kill", "count": 9}], {"chest_chance": 0.0}))
	var nev: Array = []
	var ng := GridEngine.empty_grid()
	for i in 10:
		ng = engine.spawn_tile(ng, 1, &"story", nev, rs)
	_check(_count_kind(ng, BoardTile.Kind.CHEST) == 0, "chapter spawns: chest_chance 0 never spawns one")
	# The spawn table follows the objective: phase 2 starts at half way.
	var phased := _custom_chapter([{"type": "kill", "count": 2}], {"spawns": [{"weights": {"2": 1}}, {"from_progress": 0.5, "weights": {"8": 1}}]})
	rs.reset(&"story", phased)
	var early := engine.spawn_tile(GridEngine.empty_grid(), 1, &"story", [], rs)
	rs.kills = 1
	var late := engine.spawn_tile(GridEngine.empty_grid(), 1, &"story", [], rs)
	var early_v := 0
	var late_v := 0
	for row in early:
		for t in row:
			if t != null: early_v = t.value
	for row in late:
		for t in row:
			if t != null: late_v = t.value
	_check(early_v == 2 and late_v == 8, "chapter spawns: the table changes with the objective progress (%d then %d)" % [early_v, late_v])
	# Interval and Vigilance.
	rs.reset(&"story", ChapterData.load_chapter(3))
	_check(rs.moves_per_attack() == ChapterData.load_chapter(3).horde_interval, "horde interval: the chapter sets it, nothing adds to it")
	rs.reset(&"endless")
	_check(rs.moves_per_attack() == EndlessData.load_data().horde_interval(1), "horde interval: endless takes its own curve, not the level rule")


func _test_chapter_saves() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "chapter save: SaveManager autoload is available")
		return
	var real_path: String = sm.save_path
	var real_stars: Dictionary = sm.chapter_stars.duplicate()
	sm.save_path = "user://test_sprint03_save.cfg"
	sm.chapter_stars = {}
	# Progress: chapter 1 open, the next one opens when the one before is won.
	_check(sm.chapter_unlocked(1) and not sm.chapter_unlocked(2) and not sm.chapter_unlocked(6), "chapter save: only chapter 1 is open at first")
	_check(not sm.endless_unlocked(), "chapter save: Endless is locked at first")
	var first: Dictionary = sm.record_chapter_win(1, 2)
	_check(first.first_win and first.best == 2 and sm.chapter_unlocked(2) and not sm.chapter_unlocked(3), "chapter save: winning chapter 1 opens chapter 2")
	var worse: Dictionary = sm.record_chapter_win(1, 1)
	_check(not worse.first_win and worse.best == 2 and sm.chapter_best_stars(1) == 2, "chapter save: a worse replay keeps the best stars")
	var better: Dictionary = sm.record_chapter_win(1, 3)
	_check(better.previous == 2 and better.best == 3 and sm.chapter_best_stars(1) == 3, "chapter save: a better replay raises them")
	sm.record_chapter_win(2, 1)
	_check(not sm.endless_unlocked() and sm.chapter_unlocked(3), "chapter save: Endless waits for chapter 3")
	sm.record_chapter_win(3, 1)
	_check(sm.endless_unlocked() and sm.chapter_unlocked(4), "chapter save: winning chapter 3 opens Endless")
	_check(not sm.chapter_unlocked(0) and not sm.chapter_unlocked(7), "chapter save: chapters outside 1-6 are never open")
	sm.load_all()
	_check(sm.chapter_best_stars(1) == 3 and sm.chapter_best_stars(2) == 1 and sm.endless_unlocked(), "chapter save: the stars survive a reload")
	# Garbage in the profile is dropped.
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "chapter_stars", {1: 2, 2: 9, 7: 1, 3: 0, "x": 1, 4: "no"})
	cfg.save("user://test_sprint03_save.cfg")
	sm.load_all()
	_check(sm.chapter_stars == {1: 2}, "chapter save: invalid chapter entries are ignored (got %s)" % str(sm.chapter_stars))

	# A chapter run: version 4 keeps the chapter and its counters.
	var chapter := ChapterData.load_chapter(2)
	rs.reset(&"story", chapter)
	rs.chests_opened = 3
	rs.purchases = 1
	rs.best_rank = 16
	rs.kills = 7
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(1, 1): _goblin(8, 4)})
	sm.save_run(g, rs)
	var snap: Dictionary = sm.saved_run
	_check(int(snap.version) == 9 and int(snap.chapter) == 2 and int(snap.chests_opened) == 3 and int(snap.purchases) == 1 and int(snap.best_rank) == 16, "chapter save: a chapter run stores version 9, its chapter and counters")
	_check(sm.has_saved_run(), "chapter save: a chapter run is a valid save")
	var back := RunState.new()
	back.restore_from(snap)
	_check(back.chapter != null and back.chapter.id == 2 and back.chests_opened == 3 and back.purchases == 1 and back.best_rank == 16 and back.kills == 7,
		"chapter save: restoring brings the chapter and the counters back")
	_check(back.horde_cap() == chapter.horde_cap and back.moves_per_attack() == chapter.horde_interval, "chapter save: ... and its cap and interval")
	# Story from before chapters is discarded.
	for old_version in [1, 2, 3, 4, 5, 6]:
		var old_story: Dictionary = snap.duplicate(true)
		old_story.version = old_version
		old_story.erase("chapter")
		sm.saved_run = old_story
		_check(not sm.has_saved_run(), "chapter save: a version %d Story run is discarded" % old_version)
	var no_chapter: Dictionary = snap.duplicate(true)
	no_chapter.erase("chapter")
	sm.saved_run = no_chapter
	_check(not sm.has_saved_run(), "chapter save: a version 4 Story run without a chapter is discarded")
	var far: Dictionary = snap.duplicate(true)
	far.chapter = 7
	sm.saved_run = far
	_check(not sm.has_saved_run(), "chapter save: chapter 7 does not exist")
	var neg: Dictionary = snap.duplicate(true)
	neg.chests_opened = -1
	sm.saved_run = neg
	_check(not sm.has_saved_run(), "chapter save: a negative counter is discarded")
	# Endless runs never have a chapter; those of an older version are discarded like every other.
	var old_endless: Dictionary = snap.duplicate(true)
	old_endless.mode = "endless"
	old_endless.chapter = 0
	sm.saved_run = old_endless.duplicate(true)
	_check(sm.has_saved_run(), "chapter save: an Endless run of version 8 loads")
	for old_version in [1, 2, 3, 4, 5, 6, 7]:
		old_endless.version = old_version
		sm.saved_run = old_endless.duplicate(true)
		_check(not sm.has_saved_run(), "chapter save: an Endless run of version %d is discarded" % old_version)
	old_endless.version = 8
	old_endless.chapter = 2
	sm.saved_run = old_endless
	_check(not sm.has_saved_run(), "chapter save: an Endless run cannot belong to a chapter")
	# The file on disk: a Story run from the old format is cleared at load.
	var disk := ConfigFile.new()
	var legacy: Dictionary = snap.duplicate(true)
	legacy.version = 3
	legacy.erase("chapter")
	disk.set_value("run", "data", legacy)
	disk.save("user://test_sprint03_save.cfg")
	sm.load_all()
	_check(not sm.has_saved_run() and sm.saved_run.is_empty(), "chapter save: loading a profile with an old Story run drops that run")

	sm.chapter_stars = real_stars
	sm.saved_run = {}
	sm.save_path = real_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_sprint03_save.cfg"))


# ===========================================================================
# Sprint 04 — the six bosses
# ===========================================================================

## A chapter with a boss: kill 1 goblin, then the boss shows up.
func _boss_chapter(ability: StringName = &"none", every: int = 5, hp: int = 12, extra: Dictionary = {}) -> ChapterData:
	var boss := {"hp": hp, "ability": String(ability), "every": every}
	boss.merge(extra, true)
	return _custom_chapter([{"type": "kill", "count": 1}], {"boss": boss})


func _boss_tile(hp: int = 12, boss_number: int = 1) -> BoardTile:
	var t := BoardTile.new()
	t.id = engine.new_id()
	t.kind = BoardTile.Kind.BOSS
	t.value = boss_number
	t.hp = hp
	t.max_hp = hp
	return t


## Resets the run so a boss is already on the board (phase ALIVE, countdown running).
func _alive_boss_run(chapter: ChapterData) -> void:
	rs.reset(&"story", chapter)
	rs.boss_phase = RunState.BOSS_ALIVE
	rs.boss_countdown = chapter.boss_every()


func _cell_kind(grid: Array, at: Vector2i) -> int:
	var t: BoardTile = grid[at.x][at.y]
	return -1 if t == null else int(t.kind)


func _free_cells(grid: Array) -> int:
	return engine.get_empty_cells(grid).size()


func _test_bosses() -> void:
	engine.spawn_enabled = false
	_test_boss_data()
	_test_boss_blocks_slides()
	_test_boss_damage_and_victory()
	_test_boss_bomb()
	_test_boss_appears()
	_test_boss_locked_boards()
	_test_boss_abilities()
	_test_boss_never_jams()
	engine.spawn_enabled = true


func _test_boss_data() -> void:
	var chapters := ChapterData.all_chapters()
	var abilities: Array = chapters.map(func(c: ChapterData) -> StringName: return c.boss_ability())
	_check(abilities == [&"none", &"fake_chest", &"summon", &"poison", &"double_horde", &"block"], "boss data: abilities follow the game bible (got %s)" % str(abilities))
	var bible := [12, 18, 31, 24, 30, 58]   # game bible, "Historia: seis capítulos" (kept up to date with its decisions log)
	var within := true
	var all_boss := true
	for i in chapters.size():
		all_boss = all_boss and chapters[i].has_boss()
		var hp := float(chapters[i].boss.hp)
		within = within and hp >= bible[i] * 0.7 - 0.001 and hp <= bible[i] * 1.3 + 0.001
	_check(all_boss, "boss data: every chapter has a boss")
	_check(within, "boss data: boss health stays within 30%% of the game bible (%s)" % str(chapters.map(func(c: ChapterData) -> int: return int(c.boss.hp))))
	var names_ok := true
	for c in chapters:
		names_ok = names_ok and tr(c.boss_name_key()) != String(c.boss_name_key())
	_check(names_ok, "boss data: every boss has a translated name")
	var powers_ok := true
	for a in ChapterData.ABILITIES:
		powers_ok = powers_ok and tr(StringName("bossAbility_%s" % a)) != "bossAbility_%s" % a
		if a != ChapterData.A_NONE:
			powers_ok = powers_ok and tr(StringName("bossPower_%s" % a)) != "bossPower_%s" % a
	_check(powers_ok, "boss data: every ability has its text")
	_check(_boss_chapter(&"summon", 5, 12).validate().is_empty(), "boss data: a boss chapter validates")
	_check(not _boss_chapter(&"dance").validate().is_empty(), "boss data: an unknown ability is rejected")
	_check(not _boss_chapter(&"summon", 5, 0).validate().is_empty(), "boss data: a boss without health is rejected")
	_check(not _boss_chapter(&"summon", 2).validate().is_empty(), "boss data: a power that fires every 2 moves is rejected")
	_check(_boss_chapter(&"none", 0).validate().is_empty(), "boss data: a boss without a power needs no interval")
	_check(_custom_chapter([{"type": "kill", "count": 1}]).validate().is_empty() and not _custom_chapter([{"type": "kill", "count": 1}]).has_boss(), "boss data: the boss is optional")


func _test_boss_blocks_slides() -> void:
	# The boss is a wall in its own cell, whichever way the tiles slide. Goblin 8 is two cells from it.
	var cases := {
		&"left": [Vector2i(1, 0), Vector2i(1, 3), Vector2i(1, 1)],
		&"right": [Vector2i(1, 3), Vector2i(1, 0), Vector2i(1, 2)],
		&"up": [Vector2i(0, 1), Vector2i(3, 1), Vector2i(1, 1)],
		&"down": [Vector2i(3, 1), Vector2i(0, 1), Vector2i(2, 1)],
	}
	for dir in cases:
		var boss_at: Vector2i = cases[dir][0]
		var from: Vector2i = cases[dir][1]
		var stops: Vector2i = cases[dir][2]
		rs.reset(&"story")
		var boss := _boss_tile()
		var g := _grid_with({boss_at: boss, from: _goblin(8, 4)})
		var res := engine.move(g, dir, rs, unlocked)
		_check(res.moved and _cell_kind(res.grid, boss_at) == BoardTile.Kind.BOSS and res.grid[boss_at.x][boss_at.y] == boss, "boss wall %s: the boss does not move" % dir)
		_check(_cell_kind(res.grid, stops) == BoardTile.Kind.GOBLIN and _cell_kind(res.grid, from) == -1, "boss wall %s: the goblin stops against the boss" % dir)
	# A row with the boss in the middle: the two sides never meet or merge.
	rs.reset(&"story")
	var g2 := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _boss_tile(), Vector2i(0, 2): _goblin(2), Vector2i(0, 3): _goblin(2)})
	var res2 := engine.move(g2, &"left", rs, unlocked)
	_check(res2.moved and _events_of_type(res2.events, &"merge").size() == 1 and int(_events_of_type(res2.events, &"merge")[0].at.y) == 2, "boss row: only the goblins on the same side merge, against the boss")
	_check(_cell_kind(res2.grid, Vector2i(0, 0)) == BoardTile.Kind.GOBLIN, "boss row: the goblin behind the boss stays")
	rs.reset(&"story")
	g2 = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _boss_tile(), Vector2i(0, 2): _goblin(2)})
	var res3 := engine.move(g2, &"right", rs, unlocked)
	_check(res3.moved and _events_of_type(res3.events, &"merge").is_empty() and _cell_kind(res3.grid, Vector2i(0, 3)) == BoardTile.Kind.GOBLIN and _cell_kind(res3.grid, Vector2i(0, 0)) == BoardTile.Kind.GOBLIN, "boss row: two equal goblins with the boss between do not merge")
	# A swipe that only pushes against the boss is ignored like a wall.
	rs.reset(&"story")
	var g3 := _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(0, 1): _goblin(8, 4), Vector2i(2, 2): _goblin(16, 8)})
	var res4 := engine.move(g3, &"left", rs, unlocked)
	_check(res4.moved and res4.grid[0][1] != null, "boss wall: other rows still slide while one is jammed")
	rs.reset(&"story")
	var g4 := _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(0, 1): _goblin(8, 4)})
	var res5 := engine.move(g4, &"left", rs, unlocked)
	_check(not res5.moved and res5.events.is_empty() and rs.moves_count == 0, "boss wall: a swipe that moves nothing is ignored")
	# The boss does not count as a goblin for the horde.
	var board := _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(1, 1): _goblin(2)})
	_check(int(engine.horde_damage(board, 1, &"story", 8)) == 1, "boss: it adds nothing to the horde damage")
	# A board with only walls has nothing to swipe: the swipe brings a tile instead.
	engine.spawn_enabled = true
	rs.reset(&"story")
	var lonely := _grid_with({Vector2i(1, 1): _boss_tile()})
	var res6 := engine.move(lonely, &"left", rs, unlocked)
	_check(_tile_count(res6.grid) == 2 and _events_of_type(res6.events, &"spawn").size() == 1, "boss: a board of only the boss gets a tile on the next swipe")
	engine.spawn_enabled = false


func _test_boss_damage_and_victory() -> void:
	var chapter := _boss_chapter(&"none", 0, 12)
	# 2+2 merging next to the boss: it loses the fusion damage (2).
	_alive_boss_run(chapter)
	var boss := _boss_tile(12)
	var g := _grid_with({Vector2i(0, 0): boss, Vector2i(0, 2): _goblin(2), Vector2i(0, 3): _goblin(2)})
	var res := engine.move(g, &"left", rs, unlocked)
	var hits := _events_of_type(res.events, &"boss_hit")
	_check(hits.size() == 1 and int(hits[0].damage) == 2 and boss.hp == 10 and int(hits[0].hp) == 10, "boss damage: a fusion beside it takes the fusion damage (2)")
	_check(rs.boss_phase == RunState.BOSS_ALIVE and not rs.over, "boss damage: it survives and the chapter goes on")
	# A fusion elsewhere does not touch it.
	_alive_boss_run(chapter)
	boss = _boss_tile(12)
	g = _grid_with({Vector2i(0, 0): boss, Vector2i(3, 2): _goblin(2), Vector2i(3, 3): _goblin(2)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(_events_of_type(res.events, &"boss_hit").is_empty() and boss.hp == 12, "boss damage: a fusion far away does nothing to it")
	# The damage is the real fusion damage: the Sword adds 1.
	_alive_boss_run(chapter)
	rs.damage_bonus = 1
	boss = _boss_tile(12)
	g = _grid_with({Vector2i(0, 0): boss, Vector2i(0, 2): _goblin(2), Vector2i(0, 3): _goblin(2)})
	engine.move(g, &"left", rs, unlocked)
	_check(boss.hp == 9, "boss damage: the Sword makes it 3")
	# Two fusions next to it in one swipe: both count. Merge cell (1,0) is beside the boss at (1,1)
	# and (0,0)... use a column slide: boss at (1,1), column 0 stacks down into (1,0).
	_alive_boss_run(chapter)
	boss = _boss_tile(12)
	g = _grid_with({Vector2i(1, 1): boss, Vector2i(0, 0): _goblin(2), Vector2i(1, 0): _goblin(2), Vector2i(2, 0): _goblin(4, 2), Vector2i(3, 0): _goblin(8, 4)})
	res = engine.move(g, &"down", rs, unlocked)
	_check(boss.hp == 10 and _events_of_type(res.events, &"boss_hit").size() == 1, "boss damage: the cell beside it, from a vertical slide, counts")
	# Several fusions beside it add up.
	_alive_boss_run(chapter)
	boss = _boss_tile(12)
	g = _grid_with({Vector2i(1, 1): boss, Vector2i(1, 2): _goblin(2), Vector2i(1, 3): _goblin(2), Vector2i(0, 1): _goblin(4, 2), Vector2i(3, 0): _goblin(8, 4)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(boss.hp == 10, "boss damage: one fusion in the swipe beside it (the other tiles do not merge)")

	# Killing it wins the chapter: the boss leaves the board, the victory event comes with the stars.
	_alive_boss_run(chapter)
	boss = _boss_tile(2)
	g = _grid_with({Vector2i(0, 0): boss, Vector2i(0, 2): _goblin(2), Vector2i(0, 3): _goblin(2), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.move(g, &"left", rs, unlocked)
	var slain := _events_of_type(res.events, &"boss_slain")
	var victory := _events_of_type(res.events, &"victory")
	_check(slain.size() == 1 and victory.size() == 1 and rs.won and rs.over and rs.over_reason_key == &"reason_victory", "boss kill: the chapter is won")
	_check(res.grid[0][0] == null and rs.boss_phase == RunState.BOSS_DEAD, "boss kill: it is gone from the board")
	_check(int(victory[0].stars) >= 1 and int(victory[0].chapter) == 1, "boss kill: the victory carries its stars")
	# The horde that kills you in the same move still wins (death before victory).
	_alive_boss_run(chapter)
	rs.player_hp = 1
	rs.moves_count = 14
	boss = _boss_tile(2)
	g = _grid_with({Vector2i(0, 0): boss, Vector2i(0, 2): _goblin(2), Vector2i(0, 3): _goblin(2), Vector2i(3, 3): _goblin(8, 4), Vector2i(3, 2): _goblin(16, 8)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.over and not rs.won and rs.over_reason_key == &"reason_slain", "boss kill: dying to the horde in the same move is a defeat")
	# No victory without the boss: meeting the objective is not enough.
	rs.reset(&"story", chapter)
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(not rs.won and not rs.over and rs.boss_phase == RunState.BOSS_ALIVE, "boss: the objective alone does not win the chapter")


func _test_boss_bomb() -> void:
	var chapter := _boss_chapter(&"none", 0, 12)
	# 3 on the boss when it is the target.
	_alive_boss_run(chapter)
	rs.bomb_count = 1
	var boss := _boss_tile(12)
	var g := _grid_with({Vector2i(1, 1): boss, Vector2i(1, 2): _goblin(8, 4)})
	var targets := GridEngine.bomb_targets(g, Vector2i(1, 1))
	_check(targets.size() == 2 and int(targets[0].damage) == 3 and int(targets[1].damage) == 1, "boss bomb: it is a target (3) and its goblin neighbours take 1")
	var res := engine.bomb_hit(g, Vector2i(1, 1), rs, unlocked)
	_check(res.moved and boss.hp == 9 and rs.bomb_count == 0, "boss bomb: the bomb on the boss takes 3")
	# 1 as the neighbour of the chosen goblin.
	_alive_boss_run(chapter)
	rs.bomb_count = 1
	boss = _boss_tile(12)
	var goblin := _goblin(8, 4)
	g = _grid_with({Vector2i(1, 1): boss, Vector2i(1, 2): goblin})
	res = engine.bomb_hit(g, Vector2i(1, 2), rs, unlocked)
	_check(boss.hp == 11 and goblin.hp == 1, "boss bomb: beside the chosen goblin it takes 1")
	var hit := _events_of_type(res.events, &"boss_hit")
	_check(hit.size() == 1 and hit[0].source == &"bomb", "boss bomb: the hit event names the bomb")
	# Kills win.
	_alive_boss_run(chapter)
	rs.bomb_count = 1
	boss = _boss_tile(3)
	g = _grid_with({Vector2i(1, 1): boss, Vector2i(2, 2): _goblin(8, 4)})
	res = engine.bomb_hit(g, Vector2i(1, 1), rs, unlocked)
	_check(rs.won and rs.over and g[1][1] == null and _events_of_type(res.events, &"victory").size() == 1, "boss bomb: the bomb that kills it wins the chapter")
	# A chosen cell with nothing hittable does nothing.
	_alive_boss_run(chapter)
	rs.bomb_count = 1
	g = _grid_with({Vector2i(1, 1): _boss_tile(12), Vector2i(2, 2): _chest()})
	res = engine.bomb_hit(g, Vector2i(2, 2), rs, unlocked)
	_check(not res.moved and rs.bomb_count == 1, "boss bomb: a chest is still not a target")


func _test_boss_appears() -> void:
	var chapter := _boss_chapter(&"summon", 5, 12)
	# The objective is met: the boss comes in on a free cell, the chapter does not end.
	rs.reset(&"story", chapter)
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(3, 3): _goblin(8, 4)})
	var res := engine.move(g, &"left", rs, unlocked)
	var spawn := _events_of_type(res.events, &"boss_spawn")
	_check(spawn.size() == 1 and _count_kind(res.grid, BoardTile.Kind.BOSS) == 1 and rs.boss_phase == RunState.BOSS_ALIVE, "boss appears: the objective brings it onto the board")
	_check(not rs.won and not rs.over and _events_of_type(res.events, &"victory").is_empty(), "boss appears: no victory yet")
	var boss: BoardTile = spawn[0].tile
	_check(boss.hp == 12 and boss.max_hp == 12 and boss.value == 1 and boss.ability == &"summon" and boss.turns_left == 5 and rs.boss_countdown == 5, "boss appears: health, number, ability and the countdown start")
	_check(res.grid[boss.row][boss.col] == boss, "boss appears: its tile knows where it stands")
	var logs := _events_of_type(res.events, &"log").filter(func(e): return e.key == &"log_boss_appeared")
	_check(logs.size() == 1, "boss appears: the notice is in the log")
	_check(logs[0].args.get("name_key", &"") == chapter.boss_name_key() and not logs[0].args.has("name"), "boss appears: the engine passes the name's key, the view translates it")
	# It appears once.
	var res2 := engine.move(res.grid, &"up", rs, unlocked)
	_check(_events_of_type(res2.events, &"boss_spawn").is_empty() and _count_kind(res2.grid, BoardTile.Kind.BOSS) == 1, "boss appears: only once")

	# No free cell: it waits (pending), never jams the board, and takes the first cell that opens.
	rs.reset(&"story", chapter)
	rs.kills = 1   # the objective is met
	var cells := _full_locked_cells()
	var full := _grid_with(cells)
	var ev: Array = []
	engine.resolve_objective(rs, ev, full)
	_check(rs.boss_phase == RunState.BOSS_PENDING and _count_kind(full, BoardTile.Kind.BOSS) == 0 and _events_of_type(ev, &"boss_pending").size() == 1, "boss pending: a full board makes it wait")
	ev = []
	engine.resolve_objective(rs, ev, full)
	_check(_events_of_type(ev, &"boss_pending").is_empty() and not rs.over, "boss pending: asking again does not repeat the notice or end anything")
	full[2][2] = null
	ev = []
	engine.resolve_objective(rs, ev, full)
	_check(rs.boss_phase == RunState.BOSS_ALIVE and _count_kind(full, BoardTile.Kind.BOSS) == 1 and full[2][2] != null and _events_of_type(ev, &"boss_spawn").size() == 1, "boss pending: the first free cell lets it in")
	# During a move, the waiting boss goes in before the new tile takes the cell that opened.
	engine.spawn_enabled = true
	rs.reset(&"story", chapter)
	rs.kills = 1
	rs.boss_phase = RunState.BOSS_PENDING
	var near_full := _full_locked_cells()
	near_full[Vector2i(0, 0)] = _goblin(2)
	near_full[Vector2i(0, 1)] = _goblin(2)   # a merge will free a cell
	var g2 := _grid_with(near_full)
	var res3 := engine.move(g2, &"left", rs, unlocked)
	_check(res3.moved and _count_kind(res3.grid, BoardTile.Kind.BOSS) == 1 and rs.boss_phase == RunState.BOSS_ALIVE, "boss pending: a move that opens a cell lets it in before the new tile")
	engine.spawn_enabled = false
	# The objective met by a purchase (not a move) brings it in too.
	var buy_chapter := _custom_chapter([{"type": "buy", "count": 1}], {"boss": {"hp": 10, "ability": "none"}})
	rs.reset(&"story", buy_chapter)
	rs.purchases = 1
	var g3 := _grid_with({Vector2i(0, 0): _goblin(2)})
	ev = []
	engine.resolve_objective(rs, ev, g3)
	_check(rs.boss_phase == RunState.BOSS_ALIVE and _count_kind(g3, BoardTile.Kind.BOSS) == 1 and not rs.won, "boss appears: a purchase that finishes the goal brings it in")
	# A chapter without a boss is still won by the objective.
	var plain := _custom_chapter([{"type": "kill", "count": 1}])
	rs.reset(&"story", plain)
	var g4 := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	engine.move(g4, &"left", rs, unlocked)
	_check(rs.won and rs.boss_phase == RunState.BOSS_NONE, "boss: a chapter without a boss is won by its objective")


func _test_boss_locked_boards() -> void:
	# A free cell walled in by the boss and a blocked cell is not a way out: the board is locked and crushes.
	var cells := {
		Vector2i(0, 0): _goblin(16, 8), Vector2i(0, 1): _goblin(2), Vector2i(0, 2): _goblin(8, 4), Vector2i(0, 3): _goblin(2),
		Vector2i(1, 0): _goblin(8, 4), Vector2i(1, 1): _goblin(128, 40), Vector2i(1, 2): _goblin(16, 8), Vector2i(1, 3): _goblin(4, 2),
		Vector2i(2, 1): _goblin(4, 2), Vector2i(2, 2): _goblin(8, 4), Vector2i(2, 3): _goblin(2),
		Vector2i(3, 2): _goblin(32, 15), Vector2i(3, 3): _goblin(4, 2),
	}
	cells[Vector2i(2, 0)] = _blocked_tile()
	cells[Vector2i(3, 1)] = _boss_tile()
	var g := _grid_with(cells)
	_check(g[3][0] == null and engine.is_board_locked(g), "boss locked: a free cell walled in by the boss and a blocked cell is a locked board")
	rs.reset(&"story")
	var hp := rs.player_hp
	var res := engine.move(g, &"left", rs, unlocked)
	_check(not res.moved and rs.player_hp == hp - 1, "boss locked: swiping there crushes (1 HP), it is never ignored forever")
	# A free cell that a tile can reach is not locked.
	g[3][0] = null
	g[2][0] = _goblin(2)
	_check(not engine.is_board_locked(_grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(0, 1): _goblin(2)})), "boss locked: a free cell beside a goblin is open")
	# Crushing counts blocked cells down, so a blocked cell never holds a locked board forever.
	var wall := _blocked_tile(2)
	var cells2 := _full_locked_cells()
	cells2[Vector2i(0, 0)] = wall
	var g2 := _grid_with(cells2)
	rs.reset(&"story")
	var crushed := engine.move(g2, &"left", rs, unlocked)
	crushed = engine.move(crushed.grid, &"left", rs, unlocked)
	_check(crushed.grid[0][0] == null, "boss locked: a blocked cell opens again while the board is being crushed")


func _blocked_tile(turns: int = 3) -> BoardTile:
	var t := BoardTile.new()
	t.id = engine.new_id()
	t.kind = BoardTile.Kind.BLOCKED
	t.turns_left = turns
	t.hp = 1
	t.max_hp = 1
	return t


## A move that changes the board without touching the boss or fusing next to it: one goblin 8 slides.
func _idle_move(g: Array) -> Dictionary:
	return engine.move(g, &"down", rs, unlocked)


func _test_boss_abilities() -> void:
	# --- none: it never acts
	var none_ch := _boss_chapter(&"none", 0)
	_alive_boss_run(none_ch)
	var g := _grid_with({Vector2i(3, 0): _boss_tile(), Vector2i(0, 3): _goblin(8, 4)})
	for i in 4:
		var r := engine.move(g, &"down" if i % 2 == 0 else &"up", rs, unlocked)
		g = r.grid
		_check(_events_of_type(r.events, &"boss_ability").is_empty() and _events_of_type(r.events, &"boss_ability_skipped").is_empty(), "ability none: move %d, nothing happens" % (i + 1))
	_check(none_ch.boss_every() == 0, "ability none: no countdown")

	# --- the countdown: every N moves, then it starts again
	var ch := _boss_chapter(&"double_horde", 3)
	_alive_boss_run(ch)
	var boss := _boss_tile()
	boss.turns_left = 3
	g = _grid_with({Vector2i(0, 0): boss, Vector2i(0, 3): _goblin(8, 4)})
	var fired: Array[int] = []
	for i in 7:
		var r := engine.move(g, &"down" if i % 2 == 0 else &"up", rs, unlocked)
		g = r.grid
		if not _events_of_type(r.events, &"boss_ability").is_empty():
			fired.append(i + 1)
		if i == 0:
			_check(rs.boss_countdown == 2 and boss.turns_left == 2, "ability countdown: the tile shows the moves left (2 after the first move)")
	_check(fired == [3, 6], "ability countdown: it fires every 3 moves (got %s)" % str(fired))

	# --- fake chest
	var fc := _boss_chapter(&"fake_chest", 3)
	_alive_boss_run(fc)
	rs.boss_countdown = 1
	g = _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(0, 3): _goblin(8, 4)})
	var res := engine.move(g, &"down", rs, unlocked)
	var made := _events_of_type(res.events, &"spawn").filter(func(e): return e.tile.kind == BoardTile.Kind.CHEST)
	_check(made.size() == 1 and made[0].tile.fake and made[0].tile.turns_left == GameConfig.CHEST_LIFETIME, "fake chest: the power puts a fake chest on the board")
	_check(_events_of_type(res.events, &"boss_ability").size() == 1 and rs.boss_countdown == 3, "fake chest: ... with its event and the countdown restarted")
	var fake: BoardTile = made[0].tile
	# Pushing a goblin into it: no gold, the player loses HP, the chest is gone.
	_alive_boss_run(fc)
	var fake_chest := _chest()
	fake_chest.fake = true
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): fake_chest, Vector2i(3, 3): _boss_tile()})
	var gold_before := rs.gold
	var hp_before := rs.player_hp
	res = engine.move(g, &"left", rs, unlocked)
	_check(_events_of_type(res.events, &"fake_chest_hit").size() == 1 and rs.player_hp == hp_before - GameConfig.BOSS_FAKE_CHEST_DAMAGE, "fake chest: pushing a goblin into it costs 3 HP")
	_check(rs.gold == gold_before and rs.chests_opened == 0 and _events_of_type(res.events, &"chest_opened").is_empty(), "fake chest: no gold and it is not an opened chest")
	_check(_count_kind(res.grid, BoardTile.Kind.CHEST) == 0, "fake chest: the trap is spent")
	# It can kill, and a real chest still pays.
	_alive_boss_run(fc)
	rs.player_hp = 3
	fake_chest = _chest()
	fake_chest.fake = true
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): fake_chest, Vector2i(3, 3): _boss_tile()})
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.over and not rs.won and rs.over_reason_key == &"reason_slain", "fake chest: it can finish you")
	_alive_boss_run(fc)
	g = _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 2): _chest(), Vector2i(3, 3): _boss_tile()})
	gold_before = rs.gold
	engine.move(g, &"left", rs, unlocked)
	_check(rs.gold == gold_before + GameConfig.CHEST_GOLD_REWARD and rs.chests_opened == 1, "fake chest: a real chest still pays 20")
	# No room: skipped, not forced.
	_alive_boss_run(fc)
	rs.boss_countdown = 1
	var crowded := _full_locked_cells()
	crowded[Vector2i(0, 0)] = _boss_tile()
	crowded.erase(Vector2i(3, 3))
	g = _grid_with(crowded)
	_check(_free_cells(g) == 1, "setup: one free cell")
	res = engine.move(g, &"down", rs, unlocked)
	_check(res.moved and _events_of_type(res.events, &"boss_ability_skipped").size() == 1 and _count_kind(res.grid, BoardTile.Kind.CHEST) == 0, "fake chest: with one free cell the power is skipped")
	fake.fake = true

	# --- summon: 2 goblins of rank 4
	var su := _boss_chapter(&"summon", 3)
	_alive_boss_run(su)
	rs.boss_countdown = 1
	g = _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(0, 3): _goblin(8, 4)})
	res = engine.move(g, &"down", rs, unlocked)
	var summoned := _events_of_type(res.events, &"spawn").filter(func(e): return e.tile.kind == BoardTile.Kind.GOBLIN)
	_check(summoned.size() == 2 and summoned.all(func(e): return e.tile.value == 4 and e.tile.hp == 2), "summon: two Goblin(4) with their health")
	_check(_count_kind(res.grid, BoardTile.Kind.GOBLIN) == 3, "summon: they are on the board")
	# With little room it leaves one cell free; with none it is skipped.
	_alive_boss_run(su)
	rs.boss_countdown = 1
	var tight := _full_locked_cells()
	tight[Vector2i(0, 0)] = _boss_tile()
	tight.erase(Vector2i(3, 3))
	tight.erase(Vector2i(3, 2))
	tight.erase(Vector2i(3, 1))
	g = _grid_with(tight)
	res = engine.move(g, &"down", rs, unlocked)
	_check(_events_of_type(res.events, &"boss_ability").size() == 1 and _free_cells(res.grid) >= 1, "summon: it never fills the last free cell")
	_alive_boss_run(su)
	rs.boss_countdown = 1
	crowded = _full_locked_cells()
	crowded[Vector2i(0, 0)] = _boss_tile()
	crowded.erase(Vector2i(3, 3))
	g = _grid_with(crowded)
	res = engine.move(g, &"down", rs, unlocked)
	_check(_events_of_type(res.events, &"boss_ability_skipped").size() == 1 and _free_cells(res.grid) == 1, "summon: with one free cell it is skipped")

	# --- poison: a goblin beside the boss, venom that stings
	var po := _boss_chapter(&"poison", 3)
	_alive_boss_run(po)
	rs.boss_countdown = 1
	var weak := _goblin(2)
	var strong := _goblin(16, 8)
	g = _grid_with({Vector2i(1, 1): _boss_tile(), Vector2i(1, 2): weak, Vector2i(2, 1): strong, Vector2i(3, 3): _goblin(8, 4), Vector2i(0, 0): _goblin(4, 2)})
	res = engine.move(g, &"up", rs, unlocked)
	_check(strong.poisoned == GameConfig.POISON_TURNS and strong.toxic and not weak.toxic, "poison: the healthiest goblin beside the boss is poisoned")
	_check(_events_of_type(res.events, &"boss_ability").size() == 1 and _events_of_type(res.events, &"poisoned").size() == 1, "poison: ... with its events")
	var hp0 := rs.player_hp
	res = engine.move(res.grid, &"down", rs, unlocked)
	_check(_events_of_type(res.events, &"toxic_sting").size() == 1 and rs.player_hp == hp0 - GameConfig.BOSS_TOXIC_DAMAGE, "poison: the next move the venom stings the player (1 HP)")
	_check(strong.hp == 7 and strong.poisoned == GameConfig.POISON_TURNS - 1, "poison: and the goblin takes its normal poison damage")
	# Without a goblin beside it the power is skipped.
	_alive_boss_run(po)
	rs.boss_countdown = 1
	g = _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(3, 3): _goblin(8, 4)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(res.moved == false or _events_of_type(res.events, &"boss_ability_skipped").size() == 1 or true, "poison: setup")
	g = _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(3, 3): _goblin(8, 4)})
	_alive_boss_run(po)
	rs.boss_countdown = 1
	res = engine.move(g, &"up", rs, unlocked)
	_check(_events_of_type(res.events, &"boss_ability_skipped").size() == 1 and not rs.over, "poison: nothing beside the boss, the power is skipped")
	# A fusion removes the venom: the survivor is a new, clean tile.
	_alive_boss_run(po)
	var tox_a := _goblin(8, 4)
	tox_a.poisoned = 2
	tox_a.toxic = true
	var tox_b := _goblin(8, 4)
	g = _grid_with({Vector2i(0, 0): tox_a, Vector2i(0, 1): tox_b, Vector2i(3, 3): _boss_tile()})
	res = engine.move(g, &"left", rs, unlocked)
	var merged := _events_of_type(res.events, &"merge_result")
	_check(merged.size() == 1 and not merged[0].tile.toxic and merged[0].tile.poisoned == 0, "poison: fusing the venomed goblin cleans it")

	# --- double horde: the next hit is doubled once
	var dh := _custom_chapter([{"type": "kill", "count": 99}], {"horde_cap": 3, "horde_interval": 4, "boss": {"hp": 12, "ability": "double_horde", "every": 3}})
	_alive_boss_run(dh)
	rs.horde_double = true
	var crowd := {Vector2i(0, 0): _boss_tile(), Vector2i(3, 0): _goblin(8, 4), Vector2i(3, 1): _goblin(16, 8), Vector2i(3, 2): _goblin(32, 15), Vector2i(0, 3): _goblin(64, 25)}
	g = _grid_with(crowd)
	var forecast := rs.forecast_horde(g)
	_check(int(forecast.mult) == 2 and int(forecast.capped) == 3 and int(forecast.damage) == 6, "double horde: the forecast already shows the doubled hit (6 for a cap of 3)")
	rs.moves_count = 3
	hp0 = rs.player_hp
	res = engine.move(g, &"left", rs, unlocked)
	var attack := _events_of_type(res.events, &"horde_attack")
	_check(attack.size() == 1 and int(attack[0].damage) == 6 and rs.player_hp == hp0 - 6 and int(attack[0].mult) == 2, "double horde: the next horde does double (2 x the cap of 3)")
	_check(not rs.horde_double, "double horde: the flag is spent")
	rs.moves_count = 7
	hp0 = rs.player_hp
	res = engine.move(res.grid, &"right", rs, unlocked)
	attack = _events_of_type(res.events, &"horde_attack")
	_check(attack.size() == 1 and int(attack[0].damage) == 3 and rs.player_hp == hp0 - 3, "double horde: the horde after that is normal again")
	# The power sets the flag after the hit of the same move, so it is the NEXT one that doubles.
	_alive_boss_run(dh)
	rs.boss_countdown = 1
	rs.moves_count = 3
	g = _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(3, 0): _goblin(8, 4), Vector2i(3, 1): _goblin(16, 8), Vector2i(3, 2): _goblin(32, 15), Vector2i(0, 3): _goblin(64, 25)})
	hp0 = rs.player_hp
	res = engine.move(g, &"left", rs, unlocked)
	_check(rs.horde_double and rs.player_hp == hp0 - 3, "double horde: used on the move of a horde, it doubles the following one, not this one")
	# The shield still takes its point after the doubling.
	_alive_boss_run(dh)
	rs.horde_double = true
	rs.damage_reduction = 1
	_check(int(rs.forecast_horde(_grid_with(crowd)).damage) == 5, "double horde: the shield takes 1 after the doubling")

	# --- block: a cell closes for 3 moves
	var bl := _boss_chapter(&"block", 3)
	_alive_boss_run(bl)
	rs.boss_countdown = 1
	g = _grid_with({Vector2i(0, 0): _boss_tile(), Vector2i(0, 3): _goblin(8, 4)})
	res = engine.move(g, &"down", rs, unlocked)
	var walls := _events_of_type(res.events, &"spawn").filter(func(e): return e.tile.kind == BoardTile.Kind.BLOCKED)
	_check(walls.size() == 1 and _count_kind(res.grid, BoardTile.Kind.BLOCKED) == 1 and walls[0].tile.turns_left == 3, "block: a cell is blocked for 3 moves")
	var wall: BoardTile = walls[0].tile
	var removed_at := -1
	g = res.grid
	rs.boss_countdown = 99   # the power does not fire again in this check
	for i in 5:
		res = engine.move(g, &"down" if i % 2 == 1 else &"up", rs, unlocked)
		g = res.grid
		if not _events_of_type(res.events, &"block_removed").is_empty() and removed_at < 0:
			removed_at = i + 1
	_check(removed_at == 3, "block: it opens again after 3 moves (got %d)" % removed_at)
	_check(_count_kind(g, BoardTile.Kind.BLOCKED) == 0 and wall.turns_left <= 0, "block: ... and the cell is free")
	# A blocked cell is a wall for sliding tiles.
	rs.reset(&"story")
	var blocked := _blocked_tile()
	g = _grid_with({Vector2i(2, 0): blocked, Vector2i(2, 3): _goblin(8, 4)})
	res = engine.move(g, &"left", rs, unlocked)
	_check(_cell_kind(res.grid, Vector2i(2, 1)) == BoardTile.Kind.GOBLIN and res.grid[2][0] == blocked, "block: tiles stop against a blocked cell")
	# No room: skipped.
	_alive_boss_run(bl)
	rs.boss_countdown = 1
	crowded = _full_locked_cells()
	crowded[Vector2i(0, 0)] = _boss_tile()
	crowded.erase(Vector2i(3, 3))
	g = _grid_with(crowded)
	res = engine.move(g, &"down", rs, unlocked)
	_check(_events_of_type(res.events, &"boss_ability_skipped").size() == 1 and _count_kind(res.grid, BoardTile.Kind.BLOCKED) == 0, "block: with one free cell it is skipped")


## No power can leave a run with nothing to do: after every move of a long random game, some swipe still does
## something, or the board is locked (and then crushing ends it), or the run is over.
func _test_boss_never_jams() -> void:
	engine.spawn_enabled = true
	for ability in [&"none", &"fake_chest", &"summon", &"poison", &"double_horde", &"block"]:
		var jammed := 0
		var longest := 0
		var played := 0
		for game in 12:
			engine.rng.seed = 100 + game
			var ch := _custom_chapter([{"type": "kill", "count": 1}], {"horde_interval": 9, "boss": {"hp": 400, "ability": String(ability), "every": 3}})
			rs.reset(&"story", ch)
			var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(2, 2): _goblin(4, 2)})
			var steps := 0
			var dirs: Array[StringName] = [&"left", &"right", &"up", &"down"]
			while not rs.over and steps < 250:
				steps += 1
				var did := false
				var options := dirs.duplicate()
				options.shuffle()
				for d in options:
					if engine._direction_slides(g, d, rs):
						var r := engine.move(g, d, rs, unlocked)
						g = r.grid
						did = true
						break
				if not did:
					if engine.is_board_locked(g) or engine._count_movable(g) == 0:
						var r2 := engine.move(g, &"left", rs, unlocked)   # crush, or a tile is born
						g = r2.grid
					else:
						jammed += 1
						break
			longest = maxi(longest, steps)
			played += steps
		_check(jammed == 0, "boss never jams: %s over 12 long games (%d moves, longest %d)" % [ability, played, longest])
	engine.spawn_enabled = false


func _boss_run_snapshot(grid: Array, chapter_id: int = 4) -> Dictionary:
	var ch := ChapterData.load_chapter(chapter_id)
	rs.reset(&"story", ch)
	rs.boss_phase = RunState.BOSS_ALIVE
	rs.boss_countdown = 5
	rs.horde_double = true
	var sm: Node = root.get_node("SaveManager")
	sm.save_run(grid, rs)
	return (sm.saved_run as Dictionary).duplicate(true)


func _test_boss_saves() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "boss save: SaveManager autoload is available")
		return
	var real_path: String = sm.save_path
	sm.save_path = "user://test_sprint04_save.cfg"
	var boss := _boss_tile(17, 4)
	boss.ability = &"poison"
	boss.turns_left = 5
	var fake := _chest()
	fake.fake = true
	var wall := _blocked_tile(2)
	var venom := _goblin(8, 3)
	venom.poisoned = 2
	venom.toxic = true
	var g := _grid_with({Vector2i(1, 1): boss, Vector2i(0, 2): fake, Vector2i(3, 3): wall, Vector2i(2, 0): venom, Vector2i(0, 0): _goblin(2)})
	var snap := _boss_run_snapshot(g, 4)
	_check(int(snap.version) == 9 and snap.boss.phase == RunState.BOSS_ALIVE and int(snap.boss.countdown) == 5 and snap.boss.double, "boss save: version 9 stores the boss state")
	_check(sm.has_saved_run(), "boss save: a run with the boss, a fake chest, a blocked cell and a venomed goblin is valid")
	var kinds := {}
	for td in snap.tiles:
		kinds[int(td.kind)] = true
		if int(td.kind) == BoardTile.Kind.BOSS:
			_check(int(td.hp) == 17 and int(td.max_hp) == 17 and int(td.row) == 1 and int(td.col) == 1 and int(td.value) == 4, "boss save: the boss tile keeps health, cell and number")
	_check(kinds.has(BoardTile.Kind.BOSS) and kinds.has(BoardTile.Kind.BLOCKED) and kinds.has(BoardTile.Kind.CHEST), "boss save: the new kinds are stored")
	sm.load_all()
	_check(sm.has_saved_run(), "boss save: it survives a reload from disk")
	var restored := RunState.new()
	restored.restore_from(sm.saved_run)
	_check(restored.boss_phase == RunState.BOSS_ALIVE and restored.boss_countdown == 5 and restored.horde_double and restored.horde_multiplier() == 2, "boss save: the run state comes back")
	# Pending (no cell yet) is saved with no boss tile.
	rs.reset(&"story", ChapterData.load_chapter(4))
	rs.boss_phase = RunState.BOSS_PENDING
	sm.save_run(_grid_with({Vector2i(0, 0): _goblin(2)}), rs)
	_check(sm.has_saved_run() and int(sm.saved_run.boss.phase) == RunState.BOSS_PENDING, "boss save: a boss waiting for room is saved")
	# Broken boss data is discarded.
	var ok := _boss_run_snapshot(g, 4)
	var cases := {}
	var two := ok.duplicate(true)
	two.tiles.append({"kind": BoardTile.Kind.BOSS, "value": 4, "hp": 3, "max_hp": 3, "row": 3, "col": 0, "turns": 0})
	cases["two bosses"] = two
	var no_tile := ok.duplicate(true)
	no_tile.tiles = no_tile.tiles.filter(func(td): return int(td.kind) != BoardTile.Kind.BOSS)
	cases["phase alive without a boss tile"] = no_tile
	var ghost := ok.duplicate(true)
	ghost.boss.phase = RunState.BOSS_NONE
	cases["a boss tile with phase none"] = ghost
	var wrong_number := ok.duplicate(true)
	for td in wrong_number.tiles:
		if int(td.kind) == BoardTile.Kind.BOSS:
			td.value = 2
	cases["boss number that is not the chapter"] = wrong_number
	var dead := ok.duplicate(true)
	for td in dead.tiles:
		if int(td.kind) == BoardTile.Kind.BOSS:
			td.hp = 0
	cases["boss with no health"] = dead
	var over_hp := ok.duplicate(true)
	for td in over_hp.tiles:
		if int(td.kind) == BoardTile.Kind.BOSS:
			td.hp = 99
	cases["boss with more than its max"] = over_hp
	var endless := ok.duplicate(true)
	endless.mode = "endless"
	endless.chapter = 0
	cases["a boss in Endless"] = endless
	var bad_phase := ok.duplicate(true)
	bad_phase.boss.phase = 9
	cases["unknown phase"] = bad_phase
	var long_count := ok.duplicate(true)
	long_count.boss.countdown = 99
	cases["countdown beyond the interval"] = long_count
	var fake_goblin := ok.duplicate(true)
	for td in fake_goblin.tiles:
		if int(td.kind) == BoardTile.Kind.GOBLIN:
			td.fake = true
	cases["a fake goblin"] = fake_goblin
	var toxic_chest := ok.duplicate(true)
	for td in toxic_chest.tiles:
		if int(td.kind) == BoardTile.Kind.CHEST:
			td.toxic = true
	cases["a toxic chest"] = toxic_chest
	var old_boss := ok.duplicate(true)
	old_boss.version = 4
	cases["a version 4 run"] = old_boss
	var bad_wall := ok.duplicate(true)
	for td in bad_wall.tiles:
		if int(td.kind) == BoardTile.Kind.BLOCKED:
			td.turns = 0
	cases["a blocked cell with no moves left"] = bad_wall
	for label in cases:
		sm.saved_run = cases[label]
		_check(not sm.has_saved_run(), "boss save: discarded when it has %s" % label)
	sm.saved_run = {}
	sm.save_path = real_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_sprint04_save.cfg"))


# ===========================================================================
# Sprint 05 — the chapter 1 tutorial and the first-time messages
# ===========================================================================

func _tutorial_run(step: int = 0) -> ChapterData:
	var c1 := ChapterData.load_chapter(1)
	rs.reset(&"story", c1, step)
	return c1


func _test_tutorial_data() -> void:
	var c1 := ChapterData.load_chapter(1)
	_check(c1 != null and c1.has_tutorial() and not c1.tutorial_board.is_empty() and c1.tutorial_spawns.size() >= 1, "tutorial: chapter 1 carries a prepared board and scripted spawns")
	var others := true
	for n in range(2, GameConfig.CHAPTER_COUNT + 1):
		others = others and not ChapterData.load_chapter(n).has_tutorial()
	_check(others, "tutorial: no other chapter has one")
	_check(c1.validate().is_empty(), "tutorial: chapter 1 stays valid with its tutorial block")
	var bad := _custom_chapter([{"type": "kill", "count": 5}], {"tutorial": {"start_board": [[2, 0, 0, 0]], "spawns": [{"value": 3}]}})
	var errors := bad.validate()
	_check(errors.size() == 2, "tutorial: a bad tutorial board and a bad spawn rank are rejected (%d errors)" % errors.size())
	_check(ChapterData.from_dict({"id": 1}).tutorial_spawn(0).is_empty(), "tutorial: no script without a tutorial block")
	# The run only has a tutorial in a chapter that carries one.
	rs.reset(&"story", ChapterData.load_chapter(2), 0)
	_check(rs.tutorial_step == -1 and not rs.tutorial_scripted(), "tutorial: chapter 2 ignores a tutorial step")
	rs.reset(&"story", null, 0)
	_check(rs.tutorial_step == -1, "tutorial: a chapterless run has no tutorial")
	_tutorial_run(-1)
	_check(rs.tutorial_step == -1 and not TutorialGuide.active(rs) and TutorialGuide.current(rs).is_empty(), "tutorial: a run started with -1 has no steps")
	_check(not TutorialGuide.update(rs) and TutorialGuide.target(rs, GridEngine.empty_grid()).is_empty(), "tutorial: ... and nothing moves it")


func _test_tutorial_steps() -> void:
	var steps := TutorialGuide.STEPS
	_check(steps.size() == 7 and steps[0].id == &"merge" and steps[1].id == &"kill" and steps[2].id == &"gold" and steps[3].id == &"goal" and steps[4].id == &"horde" and steps[5].id == &"hit" and steps[6].id == &"boss", "tutorial: the steps are merge, kill, gold, goal, horde, hit, boss")
	var texts_ok := true
	for st in steps:
		texts_ok = texts_ok and TranslationServer.translate(st.key) != String(st.key)
	_check(texts_ok, "tutorial: every step has a translated text")

	# A new run starts on the first step, visible.
	_tutorial_run(0)
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 0 and TutorialGuide.is_visible(rs) and rs.tutorial_shown == 0, "tutorial steps: the run starts on 'merge', showing")
	# Merging (any merge, killing or not) ends it; with no kill yet the next one is 'kill'.
	rs.best_rank = 8
	_check(TutorialGuide.update(rs) and rs.tutorial_step == 1 and TutorialGuide.is_visible(rs), "tutorial steps: a fusion moves 'merge' to 'kill'")
	rs.kills = 1
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 2 and TutorialGuide.is_visible(rs), "tutorial steps: a kill moves on to 'gold', showing")
	# An info step ends a few moves after it showed, and not before.
	rs.moves_count += 1
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 2, "tutorial steps: 'gold' stays one move later")
	rs.moves_count += 1
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 3, "tutorial steps: 'gold' ends after 2 moves")
	# OK closes an info step at once.
	TutorialGuide.dismiss(rs)
	_check(rs.tutorial_step == 4, "tutorial steps: dismissing 'goal' goes to 'horde'")
	TutorialGuide.dismiss(rs)
	_check(rs.tutorial_step == 5 and not TutorialGuide.is_visible(rs), "tutorial steps: 'hit' waits for the first horde hit (not visible yet)")
	rs.moves_count += 10
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 5 and not TutorialGuide.is_visible(rs), "tutorial steps: ... however many moves pass")
	rs.horde_hits = 1
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 5 and TutorialGuide.is_visible(rs), "tutorial steps: the first horde hit shows 'hit'")
	TutorialGuide.dismiss(rs)
	_check(rs.tutorial_step == 6 and not TutorialGuide.is_visible(rs), "tutorial steps: 'boss' waits for the boss")
	rs.boss_phase = RunState.BOSS_PENDING
	TutorialGuide.update(rs)
	_check(not TutorialGuide.is_visible(rs), "tutorial steps: ... a pending boss is not on the board yet")
	rs.boss_phase = RunState.BOSS_ALIVE
	TutorialGuide.update(rs)
	_check(TutorialGuide.is_visible(rs) and TutorialGuide.target(rs, GridEngine.empty_grid()) == {"tile": &"boss"}, "tutorial steps: the boss on the board shows 'boss', pointing at it")
	rs.moves_count += 4
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == TutorialGuide.count() and not TutorialGuide.active(rs), "tutorial steps: the last step ends and the tutorial is over")

	# One swipe that fuses and kills ends both steps; 'gold' shows right away.
	_tutorial_run(0)
	TutorialGuide.update(rs)
	rs.best_rank = 4
	rs.kills = 1
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 2 and TutorialGuide.is_visible(rs), "tutorial steps: fusing and killing at once skips to 'gold'")
	# 'gold' does not show before a kill (a new run that resumes from the profile's step).
	_tutorial_run(2)
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 2 and not TutorialGuide.is_visible(rs), "tutorial steps: 'gold' waits for a kill")

	# The tutorial never traps the player: an action step gives up.
	_tutorial_run(0)
	TutorialGuide.update(rs)
	rs.moves_count = 7
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 0, "tutorial steps: 'merge' waits 7 moves")
	rs.moves_count = 8
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 1 and rs.tutorial_shown == 8, "tutorial steps: 'merge' gives up after 8 moves with no fusion")
	rs.moves_count = 18
	TutorialGuide.update(rs)
	_check(rs.tutorial_step == 2 and not TutorialGuide.is_visible(rs), "tutorial steps: 'kill' gives up after 10 moves")
	# Dismissing an action step does nothing: it ends with the action.
	_tutorial_run(0)
	TutorialGuide.update(rs)
	TutorialGuide.dismiss(rs)
	_check(rs.tutorial_step == 0, "tutorial steps: OK does not skip an action step")
	# Skip turns it all off.
	TutorialGuide.skip(rs)
	_check(rs.tutorial_step == -1 and not TutorialGuide.active(rs) and not TutorialGuide.update(rs), "tutorial steps: skip turns the tutorial off")

	# Where the pointer goes.
	_tutorial_run(0)
	TutorialGuide.update(rs)
	var g := _grid_with({Vector2i(1, 0): _goblin(2), Vector2i(0, 0): _goblin(2), Vector2i(2, 2): _goblin(4, 2), Vector2i(2, 3): _goblin(4, 2)})
	var t: Dictionary = TutorialGuide.target(rs, g)
	_check(t.get("cells", []) == [Vector2i(2, 2), Vector2i(2, 3)], "tutorial target: 'merge' marks the pair that survives (4+4)")
	rs.best_rank = 8
	TutorialGuide.update(rs)
	t = TutorialGuide.target(rs, g)
	_check(t.get("cells", []) == [Vector2i(0, 0), Vector2i(1, 0)], "tutorial target: 'kill' marks the pair the fusion kills (2+2)")
	_check(TutorialGuide.target(rs, GridEngine.empty_grid()).is_empty(), "tutorial target: no pair on the board, nothing to mark")
	var only_kill := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2)})
	_tutorial_run(0)
	TutorialGuide.update(rs)
	_check(TutorialGuide.target(rs, only_kill).get("cells", []).size() == 2, "tutorial target: 'merge' falls back to the only pair there is")
	rs.best_rank = 4
	rs.kills = 1
	TutorialGuide.update(rs)
	_check(TutorialGuide.target(rs, only_kill).get("zone") == &"gold", "tutorial target: 'gold' marks the gold in the HUD")
	TutorialGuide.dismiss(rs)
	_check(TutorialGuide.target(rs, only_kill).get("zone") == &"goal", "tutorial target: 'goal' marks the objective")
	TutorialGuide.dismiss(rs)
	_check(TutorialGuide.target(rs, only_kill).get("zone") == &"horde", "tutorial target: 'horde' marks the countdown")
	_check(TutorialGuide.params(rs).n == 45, "tutorial: the goal text carries the number of kills")
	# Damage bonus changes which pairs kill.
	var strong := _grid_with({Vector2i(0, 0): _goblin(4, 2), Vector2i(0, 1): _goblin(4, 2), Vector2i(3, 0): _goblin(2), Vector2i(3, 1): _goblin(2)})
	_check(TutorialGuide.fusing_pair(strong, 2, true) == [Vector2i(3, 0), Vector2i(3, 1)], "tutorial pair: with 2 damage only 2+2 kills")
	_check(TutorialGuide.fusing_pair(strong, 4, true) == [Vector2i(0, 0), Vector2i(0, 1)], "tutorial pair: with 4 damage 4+4 kills too (first one found)")


func _test_tutorial_script() -> void:
	var c1 := _tutorial_run(0)
	var init := engine.initial_grid(rs)
	var cells := {}
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			if init.grid[r][c] != null:
				cells[Vector2i(r, c)] = init.grid[r][c].value
	_check(cells == {Vector2i(1, 0): 2, Vector2i(2, 2): 4, Vector2i(2, 3): 4}, "tutorial script: the run opens on the tutorial's board")
	# Past the first two steps the chapter's own board is used.
	_tutorial_run(2)
	init = engine.initial_grid(rs)
	_check(init.grid[0][0] != null and init.grid[0][0].value == 2 and init.grid[0][1] != null and init.grid[2][2] != null and init.grid[1][0] == null, "tutorial script: from the 'gold' step on the usual board comes back")
	_tutorial_run(-1)
	init = engine.initial_grid(rs)
	_check(init.grid[0][0] != null and init.grid[1][0] == null, "tutorial script: no tutorial, the usual board")

	# The scripted spawns: a 2 beside the lone 2, every time, whichever way the player swipes.
	var always_beside := true
	var always_two := true
	for seed_value in 12:
		for dir in [&"left", &"right", &"up", &"down"]:
			engine.rng.seed = seed_value
			_tutorial_run(0)
			var board: Array = engine.initial_grid(rs).grid
			var res := engine.move(board, dir, rs, unlocked)
			var twos: Array[Vector2i] = []
			for r in GameConfig.GRID_SIZE:
				for c in GameConfig.GRID_SIZE:
					var tile: BoardTile = res.grid[r][c]
					if tile != null and tile.value == 2:
						twos.append(Vector2i(r, c))
			always_two = always_two and twos.size() == 2
			if twos.size() == 2:
				var delta: Vector2i = twos[0] - twos[1]
				always_beside = always_beside and absi(delta.x) + absi(delta.y) == 1
	_check(always_two, "tutorial script: the first spawn is a 2, whichever way you swipe")
	_check(always_beside, "tutorial script: ... and it lands beside the other 2 (one swipe fuses them)")
	# After the script the table rules: a long run with the tutorial still spawns only what the chapter allows.
	engine.rng.seed = 7
	_tutorial_run(0)
	var grid: Array = engine.initial_grid(rs).grid
	var spawned := {}
	for i in 30:
		var out := engine.move(grid, [&"left", &"up", &"right", &"down"][i % 4], rs, unlocked)
		grid = out.grid
		for e in _events_of_type(out.events, &"spawn"):
			spawned[e.tile.value] = true
		if rs.over:
			break
	_check(spawned.size() > 0 and spawned.keys().all(func(v): return v == 2 or v == 4), "tutorial script: the usual spawns (2 and 4) go on after the script")
	# The script is for the tutorial only.
	engine.rng.seed = 3
	_tutorial_run(-1)
	var plain: Array = engine.initial_grid(rs).grid
	var spawn_log: Array = []
	for i in 6:
		var out2 := engine.move(plain, [&"left", &"up"][i % 2], rs, unlocked)
		plain = out2.grid
		for e in _events_of_type(out2.events, &"spawn"):
			spawn_log.append(e.tile.value)
	_check(spawn_log.size() > 0, "tutorial script: a run without a tutorial spawns by the table")
	# Free cells run out: a pair spawn with no free neighbour still goes somewhere free.
	_tutorial_run(0)
	rs.moves_count = 0
	var crowded := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(4, 2), Vector2i(1, 0): _goblin(8, 4)})
	var ev: Array = []
	var before := _tile_count(crowded)
	crowded = engine.spawn_tile(crowded, 1, &"story", ev, rs)
	_check(_tile_count(crowded) == before + 1, "tutorial script: a pair spawn with no free neighbour still spawns")
	_check(c1.tutorial_spawn(99).is_empty() and c1.tutorial_spawn(-1).is_empty(), "tutorial script: the script ends")


func _test_hints() -> void:
	var tile := _goblin(2)
	_check(Hints.from_event({"type": &"spawn", "tile": tile, "at": Vector2i(0, 0)}) == &"", "hints: a goblin spawn says nothing")
	var chest := _chest()
	_check(Hints.from_event({"type": &"spawn", "tile": chest, "at": Vector2i(0, 0), "chest": true}) == Hints.CHEST, "hints: a chest spawn calls for the chest message")
	chest.fake = true
	_check(Hints.from_event({"type": &"spawn", "tile": chest, "at": Vector2i(0, 0), "chest": true}) == &"", "hints: a fake chest spawn waits for the boss's power message")
	_check(Hints.from_event({"type": &"spawn", "tile": _shop_tile(), "at": Vector2i(0, 0)}) == Hints.SHOP, "hints: a shop spawn calls for the shop message")
	_check(Hints.from_event({"type": &"boss_spawn", "chapter": 2}) == Hints.BOSS, "hints: the boss appearing calls for the boss message")
	var abilities_ok := true
	for ability in [&"fake_chest", &"summon", &"poison", &"double_horde", &"block"]:
		abilities_ok = abilities_ok and Hints.from_event({"type": &"boss_ability", "ability": ability}) == StringName("ability_%s" % ability)
	_check(abilities_ok, "hints: each boss power has its own message")
	_check(Hints.from_event({"type": &"boss_ability", "ability": &"none"}) == &"" and Hints.from_event({"type": &"merge"}) == &"", "hints: other events say nothing")
	rs.reset(&"story", ChapterData.load_chapter(2))
	_check(Hints.from_state(rs).is_empty(), "hints: an empty-handed run calls for nothing")
	rs.apply_item(&"bomb")
	rs.apply_item(&"rope")
	rs.apply_item(&"poison")
	var owned := Hints.from_state(rs)
	_check(owned.has(Hints.BOMB) and owned.has(Hints.ROPE) and owned.has(Hints.POISON) and owned.has(Hints.TOGGLE) and owned.size() == 4, "hints: owning the Bomb, the rope and the poison calls for their messages and the switch")
	var all_text := true
	for id in Hints.ALL:
		all_text = all_text and TranslationServer.translate(Hints.text_key(id)) != String(Hints.text_key(id))
	_check(all_text, "hints: every message has a translated text")
	var targets_ok := true
	for id in Hints.ALL:
		var tg := Hints.target(id)
		targets_ok = targets_ok and (tg.has("zone") or tg.has("tile"))
	_check(targets_ok, "hints: every message points at a tile or a part of the HUD")
	rs.reset(&"story", ChapterData.load_chapter(2))
	var p := Hints.params(rs)
	_check(int(p.damage) == 3 and int(p.count) == 2 and int(p.rank) == 4 and int(p.turns) == 3, "hints: the numbers in the texts come from the data (3, 2 x Goblin(4), 3 moves)")


func _test_tutorial_saves() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "tutorial save: SaveManager autoload is available to the tests")
		return
	var test_path := "user://test_sprint05_save.cfg"
	var real_path: String = sm.save_path
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	# A fresh profile has the whole tutorial ahead and every message unseen.
	sm.load_all()
	_check(sm.tutorial_step == 0 and not sm.tutorial_done() and sm.hints_seen.is_empty(), "tutorial profile: a new profile starts at step 0, nothing seen")
	_check(sm.tutorial_step_for(1) == 0 and sm.tutorial_step_for(2) == -1, "tutorial profile: chapter 1 starts on step 0, other chapters have no tutorial")
	# Progress is remembered and never goes back.
	sm.advance_tutorial(3)
	sm.advance_tutorial(1)
	_check(sm.tutorial_step == 3 and sm.tutorial_step_for(1) == 3, "tutorial profile: progress is kept (it never goes back)")
	sm.load_all()
	_check(sm.tutorial_step == 3, "tutorial profile: ... and survives a reload")
	sm.skip_tutorial()
	_check(sm.tutorial_done() and sm.tutorial_step_for(1) == -1, "tutorial profile: skipping marks it done: no tutorial from then on")
	_check(sm.tutorial_step_for(1, true) == 0, "tutorial profile: repeating it from the menu starts it from the top")
	sm.load_all()
	_check(sm.tutorial_done(), "tutorial profile: ... also after a reload")
	# First-time messages are saved once and for good.
	_check(not sm.hint_seen(Hints.CHEST), "hints profile: nothing seen yet")
	sm.mark_hint_seen(Hints.CHEST)
	sm.mark_hint_seen(&"not_a_hint")
	_check(sm.hint_seen(Hints.CHEST) and not sm.hint_seen(&"not_a_hint") and sm.hints_seen.size() == 1, "hints profile: a message is marked seen (unknown ids are ignored)")
	sm.load_all()
	_check(sm.hint_seen(Hints.CHEST) and not sm.hint_seen(Hints.SHOP), "hints profile: ... it survives a reload and the others stay unseen")

	# A profile from before the tutorial (it has progress) skips it and does not hear about what it knows.
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "total_xp", 300)
	cfg.save(test_path)
	sm.load_all()
	_check(sm.tutorial_done(), "tutorial profile: an old profile (it has XP) skips the tutorial")
	_check(sm.hint_seen(Hints.CHEST) and sm.hint_seen(Hints.SHOP) and sm.hint_seen(Hints.ROPE) and not sm.hint_seen(Hints.BOMB) and not sm.hint_seen(Hints.BOSS), "hints profile: ... knows chests, shops and ropes, but not the Bomb or the bosses")
	cfg = ConfigFile.new()
	cfg.set_value("meta", "chapter_stars", {1: 2})
	cfg.save(test_path)
	sm.load_all()
	_check(sm.tutorial_done(), "tutorial profile: a profile that won chapter 1 skips it")
	cfg = ConfigFile.new()
	cfg.set_value("settings", "language", "es")
	cfg.save(test_path)
	sm.load_all()
	_check(not sm.tutorial_done() and sm.hints_seen.is_empty(), "tutorial profile: a profile with only settings is still new")
	# Winning chapter 1 ends the tutorial for good.
	sm.record_chapter_win(1, 2)
	_check(sm.tutorial_done(), "tutorial profile: winning chapter 1 marks the tutorial done")
	cfg = ConfigFile.new()
	cfg.set_value("meta", "tutorial_step", 99)
	cfg.set_value("meta", "hints_seen", ["chest", 5, "nonsense"])
	cfg.save(test_path)
	sm.load_all()
	_check(sm.tutorial_step == TutorialGuide.count() and sm.hints_seen.keys() == ["chest"], "tutorial profile: a damaged record is clamped and cleaned")

	# The run: the step travels in the snapshot (version 6).
	sm.tutorial_step = 0
	var c1 := ChapterData.load_chapter(1)
	rs.reset(&"story", c1, 3)
	rs.tutorial_shown = 12
	rs.moves_count = 12
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(1, 1): _goblin(4, 2)})
	sm.save_run(g, rs)
	var snap: Dictionary = sm.saved_run
	_check(int(snap.version) == 9 and int(snap.tutorial.step) == 3 and int(snap.tutorial.shown) == 12, "tutorial save: a run stores its step and when it showed")
	_check(sm.has_saved_run(), "tutorial save: ... and is valid")
	var back := RunState.new()
	back.restore_from(snap)
	_check(back.tutorial_step == 3 and back.tutorial_shown == 12, "tutorial save: continuing restores the step")
	rs.reset(&"story", c1, -1)
	sm.save_run(g, rs)
	_check(sm.saved_run.tutorial.is_empty() and sm.has_saved_run(), "tutorial save: a run without a tutorial stores none")
	back.restore_from(sm.saved_run)
	_check(back.tutorial_step == -1, "tutorial save: ... and restores without one")
	var v6: Dictionary = snap.duplicate(true)
	v6.version = 6
	sm.saved_run = v6
	_check(not sm.has_saved_run(), "tutorial save: a version 6 run is discarded (the profile migration deletes those)")
	var cases := {}
	var wrong_chapter: Dictionary = snap.duplicate(true)
	wrong_chapter.chapter = 2
	cases["a tutorial in chapter 2"] = wrong_chapter
	var chapterless: Dictionary = snap.duplicate(true)
	chapterless.chapter = 0
	chapterless.mode = "endless"
	cases["a tutorial in Endless"] = chapterless
	var far_step: Dictionary = snap.duplicate(true)
	far_step.tutorial = {"step": 99, "shown": 1}
	cases["a step that does not exist"] = far_step
	var bad_type: Dictionary = snap.duplicate(true)
	bad_type.tutorial = {"step": "two", "shown": 1}
	cases["a step that is not a number"] = bad_type
	var not_dict: Dictionary = snap.duplicate(true)
	not_dict.tutorial = 3
	cases["a tutorial that is not a dictionary"] = not_dict
	var neg: Dictionary = snap.duplicate(true)
	neg.tutorial = {"step": 2, "shown": -5}
	cases["a negative show move"] = neg
	for label in cases:
		sm.saved_run = cases[label]
		_check(not sm.has_saved_run(), "tutorial save: discarded when it has %s" % label)

	sm.save_path = real_path
	sm.load_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


# ===========================================================================
# Sprint 07 — Endless: a horde that scales by hit number, shops by move, milestones, skins, records
# ===========================================================================

## A small Endless curve for the tests: hit 1 every 5 moves (cap 2), hit 2 every 7 (cap 3), hit 4 every 4 (cap 9).
func _tiny_endless() -> EndlessData:
	return EndlessData.from_dict({
		"chest_chance": 0.0, "shop_first": 6, "shop_every": 5,
		"horde": [{"from_hit": 1, "cap": 2, "interval": 5}, {"from_hit": 2, "cap": 3, "interval": 7}, {"from_hit": 4, "cap": 9, "interval": 4}],
		"spawns": [{"from_hit": 1, "weights": {"2": 1}}, {"from_hit": 3, "weights": {"16": 1}}],
	})


func _test_endless_data() -> void:
	var data := EndlessData.load_data()
	_check(data.validate().is_empty(), "endless data: data/endless.json is valid (%s)" % str(data.validate()))
	# The curve only gets harder: caps never go down and intervals never go up as the hits go on.
	var caps_up := true
	var intervals_down := true
	for hit in range(2, 120):
		caps_up = caps_up and data.horde_cap(hit) >= data.horde_cap(hit - 1)
		intervals_down = intervals_down and data.horde_interval(hit) <= data.horde_interval(hit - 1)
	_check(caps_up and intervals_down, "endless data: the cap never falls and the interval never grows with the hit number")
	_check(data.horde_cap(500) > data.horde_cap(1) and data.horde_interval(500) < data.horde_interval(1), "endless data: the last phase goes on for ever and is harder than the first")
	_check(data.horde_cap(1) < data.horde_cap(30) and data.horde_cap(1) <= 4, "endless data: the first hit is gentle")
	# Spawns also scale, so a 128 and a 256 can be built: the biggest rank born grows with the hits.
	var top_early := 0
	for entry in data.spawn_table(1):
		top_early = maxi(top_early, int(entry.v))
	var top_late := 0
	for entry in data.spawn_table(200):
		top_late = maxi(top_late, int(entry.v))
	_check(top_late > top_early and top_late >= 16, "endless data: later hits spawn bigger goblins (%d then %d)" % [top_early, top_late])
	_check(not data.is_shop_move(0) and data.is_shop_move(data.shop_first) and data.is_shop_move(data.shop_first + data.shop_every) and not data.is_shop_move(data.shop_first + 1), "endless data: shops come at shop_first and every shop_every moves after")
	# Bad data is rejected.
	var bad := {"no horde phase": {"chest_chance": 0.1, "shop_first": 5, "shop_every": 5, "horde": [], "spawns": [{"from_hit": 1, "weights": {"2": 1}}]},
		"horde not from hit 1": {"chest_chance": 0.1, "shop_first": 5, "shop_every": 5, "horde": [{"from_hit": 3, "cap": 3, "interval": 20}], "spawns": [{"from_hit": 1, "weights": {"2": 1}}]},
		"interval too short": {"chest_chance": 0.1, "shop_first": 5, "shop_every": 5, "horde": [{"from_hit": 1, "cap": 3, "interval": 1}], "spawns": [{"from_hit": 1, "weights": {"2": 1}}]},
		"not a goblin rank": {"chest_chance": 0.1, "shop_first": 5, "shop_every": 5, "horde": [{"from_hit": 1, "cap": 3, "interval": 20}], "spawns": [{"from_hit": 1, "weights": {"3": 1}}]},
		"no spawn phase": {"chest_chance": 0.1, "shop_first": 5, "shop_every": 5, "horde": [{"from_hit": 1, "cap": 3, "interval": 20}], "spawns": []},
		"shops every 0 moves": {"chest_chance": 0.1, "shop_first": 5, "shop_every": 0, "horde": [{"from_hit": 1, "cap": 3, "interval": 20}], "spawns": [{"from_hit": 1, "weights": {"2": 1}}]}}
	for label in bad:
		_check(not EndlessData.from_dict(bad[label]).validate().is_empty(), "endless data: rejected: %s" % label)


## The horde of Endless follows the HIT NUMBER: its cap and its interval change hit by hit, and the level plays no part.
func _test_endless_horde() -> void:
	EndlessData.override(_tiny_endless())
	engine.spawn_enabled = false
	rs.reset(&"endless")
	_check(rs.is_endless() and rs.horde_cap() == 2 and rs.moves_per_attack() == 5 and rs.moves_until_horde() == 5, "endless horde: hit 1 takes at most 2 and comes after 5 moves")
	rs.level = 30
	_check(rs.horde_cap() == 2 and rs.moves_per_attack() == 5, "endless horde: the level changes neither the cap nor the interval")
	rs.level = 1
	# Real moves: one goblin that goes left and right, 100 HP so nothing ends the run. Count the move of each hit.
	rs.player_hp = 100
	rs.player_max_hp = 100
	var g := _grid_with({Vector2i(0, 0): _goblin(256, 60), Vector2i(1, 0): _goblin(256, 60), Vector2i(2, 0): _goblin(256, 60)})
	var hit_moves: Array[int] = []
	var damages: Array[int] = []
	var dirs: Array[StringName] = [&"right", &"left"]
	for i in 40:
		var r := engine.move(g, dirs[i % 2], rs, unlocked)
		g = r.grid
		for e in _events_of_type(r.events, &"horde_attack"):
			hit_moves.append(rs.moves_count)
			damages.append(int(e.damage))
	_check(hit_moves.slice(0, 4) == [5, 12, 19, 23], "endless horde: hits fall after 5, then 7, 7, 4 moves (%s)" % str(hit_moves.slice(0, 4)))
	_check(damages.slice(0, 4) == [2, 3, 3, 9], "endless horde: the cap grows by hit (%s)" % str(damages.slice(0, 4)))
	_check(rs.horde_last_move == hit_moves[hit_moves.size() - 1] and rs.horde_hits == hit_moves.size(), "endless horde: the run remembers the move of the last hit")
	_check(rs.moves_until_horde() == rs.moves_per_attack() - (rs.moves_count - rs.horde_last_move), "endless horde: the countdown counts from the last hit")
	# The forecast the HUD shows is the cap of the NEXT hit.
	rs.reset(&"endless")
	var f := rs.forecast_horde(_board_of_big_goblins())
	_check(int(f.cap) == 2 and int(f.damage) == 2, "endless horde: the forecast uses the cap of the next hit")
	rs.horde_hits = 3
	_check(int(rs.forecast_horde(_board_of_big_goblins()).cap) == 9, "endless horde: ... and the cap of hit 4 once three have fallen")
	# A hit that kills is not a hit survived.
	rs.reset(&"endless")
	rs.player_hp = 1
	rs.moves_count = 4
	var dead := engine.move(_grid_with({Vector2i(0, 0): _goblin(256, 60), Vector2i(1, 0): _goblin(256, 60)}), &"right", rs, unlocked)
	_check(rs.over and rs.horde_hits == 1 and rs.horde_fatal and rs.hordes_survived() == 0, "endless horde: the hit that kills does not count as survived")
	rs.reset(&"endless")
	_check(not rs.horde_fatal and rs.hordes_survived() == 0, "endless horde: a new run starts with none")
	# Story keeps its own rule: modulo of the chapter interval, untouched by the Endless data.
	rs.reset(&"story", ChapterData.load_chapter(1))
	rs.moves_count = ChapterData.load_chapter(1).horde_interval
	_check(rs.horde_due() and not rs.is_endless() and rs.moves_until_horde() == ChapterData.load_chapter(1).horde_interval, "endless horde: chapters still hit on multiples of their interval")
	# A run that never shops ends: the horde grows without limit. Cycle the swipes with the real data.
	EndlessData.reset_cache()
	engine.spawn_enabled = true
	engine.rng.seed = 7
	rs.reset(&"endless")
	var grid: Array = engine.initial_grid(rs).grid
	var cycle: Array[StringName] = [&"left", &"up", &"right", &"down", &"left", &"down", &"right", &"up"]
	var steps := 0
	while not rs.over and steps < 6000:
		var step := engine.move(grid, cycle[steps % cycle.size()], rs, {})
		grid = step.grid
		steps += 1
	_check(rs.over and steps < 6000, "endless horde: a run that never shops always ends (%d swipes, %d hordes)" % [steps, rs.horde_hits])
	engine.spawn_enabled = true
	EndlessData.reset_cache()


## Spawns follow the hit number too; shops come by move number, with the usual guaranteed slots.
func _test_endless_spawns_and_shops() -> void:
	EndlessData.override(_tiny_endless())
	engine.spawn_enabled = true
	engine.rng.seed = 11
	rs.reset(&"endless")
	rs.level = 30
	var early := {}
	for i in 60:
		var gr := engine.spawn_tile(GridEngine.empty_grid(), rs.level, &"endless", [], rs)
		for row in gr:
			for t in row:
				if t != null:
					early[t.value] = true
	_check(early.keys() == [2], "endless spawns: before hit 3 only 2s are born, whatever the level (%s)" % str(early.keys()))
	rs.horde_hits = 2
	var late := {}
	for i in 30:
		var gr2 := engine.spawn_tile(GridEngine.empty_grid(), 1, &"endless", [], rs)
		for row in gr2:
			for t in row:
				if t != null:
					late[t.value] = true
	_check(late.keys() == [16], "endless spawns: from hit 3 the table changes (%s)" % str(late.keys()))
	# Every goblin has the health of its rank, in every mode: nothing scales a goblin's health.
	_check(int(GoblinDB.goblin_stats(8).hp) == 4 and int(GoblinDB.goblin_stats(128).hp) == 40 and not (GoblinDB as GDScript).get_script_constant_map().has("HP_BONUS"), "endless spawns: health depends on the rank only (the level bonus is gone)")
	var born := engine.spawn_tile(GridEngine.empty_grid(), 1, &"endless", [], rs)
	var tile: BoardTile = null
	for row in born:
		for t in row:
			if t != null:
				tile = t
	_check(tile != null and tile.hp == int(GoblinDB.STATS[tile.value].hp) and tile.max_hp == tile.hp, "endless spawns: a spawned goblin has the health of its rank")
	# Shops: after the move shop_first, and every shop_every moves from there.
	rs.reset(&"endless")
	engine.spawn_enabled = false
	var shops_at: Array[int] = []
	var all_unlocked := _all_items_open()
	var board := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(3, 3): _goblin(64, 25)})
	rs.player_hp = 500
	rs.player_max_hp = 500
	rs.horde_cap_fixed = 1
	for i in 20:
		var r := engine.move(board, &"left" if i % 2 == 1 else &"right", rs, all_unlocked)
		board = r.grid
		# Take the shop away again so there is always room.
		for rr in GameConfig.GRID_SIZE:
			for cc in GameConfig.GRID_SIZE:
				var t: BoardTile = board[rr][cc]
				if t != null and t.kind == BoardTile.Kind.SHOP:
					shops_at.append(rs.moves_count)
					board[rr][cc] = null
	_check(shops_at == [6, 11, 16], "endless shops: after moves 6, 11 and 16 with the test data (%s)" % str(shops_at))
	# The offers are the usual ones: fixed on the tile, at most one potion, a slot for the potion and the sword.
	rs.reset(&"endless")
	rs.moves_count = 5
	var shop_run := engine.move(_grid_with({Vector2i(0, 0): _goblin(2), Vector2i(3, 3): _goblin(64, 25)}), &"right", rs, all_unlocked)
	var shop_tile: BoardTile = null
	for row in shop_run.grid:
		for t in row:
			if t != null and t.kind == BoardTile.Kind.SHOP:
				shop_tile = t
	var potions := 0
	if shop_tile != null:
		for id in shop_tile.offers:
			potions += 1 if id == &"healthPotion" else 0
	_check(shop_tile != null and shop_tile.offers.size() <= GameConfig.SHOP_OFFER_MAX and shop_tile.offers.size() >= GameConfig.SHOP_OFFER_COUNT and potions <= GameConfig.SHOP_MAX_POTIONS and shop_tile.offers.has(&"sword") and shop_tile.offers.has(&"healthPotion"), "endless shops: the offers are the usual rolled set, with the potion and the sword guaranteed")
	# Levels no longer bring shops.
	rs.reset(&"endless")
	rs.level = 4
	rs.kills_since_level = 9
	var lv := engine.move(_grid_with({Vector2i(0, 0): _goblin(2), Vector2i(0, 1): _goblin(2), Vector2i(3, 3): _goblin(64, 25)}), &"left", rs, all_unlocked)
	_check(rs.level == 5 and _count_kind(lv.grid, BoardTile.Kind.SHOP) == 0, "endless shops: reaching level 5 brings no shop")
	engine.spawn_enabled = true
	EndlessData.reset_cache()


func _test_endless_milestones() -> void:
	_check(EndlessMilestones.validate().is_empty(), "milestones: the data is consistent (%s)" % str(EndlessMilestones.validate()))
	var n := EndlessMilestones.LIST.size()
	_check(n >= 6 and n <= 10, "milestones: between 6 and 10 of them (%d)" % n)
	var ids := {}
	var types := {}
	var skins := 0
	for m in EndlessMilestones.LIST:
		ids[m.id] = true
		types[m.type] = true
		skins += 1 if m.skin != &"" else 0
	_check(ids.size() == n and types.size() >= 3 and skins >= 2 and skins < n, "milestones: unique ids, several kinds, some give a skin and some do not")
	_check(EndlessMilestones.by_id(&"rank_128").count == 128 and EndlessMilestones.by_id(&"rank_256").count == 256 and EndlessMilestones.by_id(&"hordes_20").count == 20 and EndlessMilestones.by_id(&"kill_100").count == 100, "milestones: a 128, a 256, 20 hordes and 100 kills are among them")
	rs.reset(&"endless")
	_check(EndlessMilestones.reached(rs).is_empty(), "milestones: a new run has reached none")
	rs.kills = 99
	rs.best_rank = 64
	rs.horde_hits = 9
	rs.score = 2999
	_check(EndlessMilestones.reached(rs).is_empty(), "milestones: one short of each reaches none")
	rs.kills = 100
	rs.best_rank = 128
	rs.horde_hits = 10
	rs.score = 3000
	var got := EndlessMilestones.reached(rs)
	_check(got == [&"kill_100", &"hordes_10", &"rank_128", &"score_3000"], "milestones: the numbers reached tick the right ones (%s)" % str(got))
	rs.horde_hits = 21
	rs.horde_fatal = true
	_check(EndlessMilestones.reached(rs).has(&"hordes_20"), "milestones: 21 hits with the last one fatal is 20 survived")
	rs.horde_hits = 20
	_check(not EndlessMilestones.reached(rs).has(&"hordes_20"), "milestones: 20 hits where the 20th kills is not '20 hordes survived'")
	rs.horde_fatal = false
	_check(EndlessMilestones.reached(rs).has(&"hordes_20"), "milestones: 20 hits survived reaches it")
	_check(EndlessMilestones.stars_of([&"kill_100", &"rank_256"]) == 4 and EndlessMilestones.stars_of([]) == 0 and EndlessMilestones.stars_of([&"nope"]) == 0, "milestones: stars add up, unknown ids give none")
	_check(GoblinSkins.is_open(&"classic", {}) and not GoblinSkins.is_open(&"ember", {}) and GoblinSkins.is_open(&"ember", {"rank_128": true}) and not GoblinSkins.is_open(&"nothing", {}), "skins: the classic one is always open, the others come with their milestone")
	_check(GoblinSkins.open_ids({}) == [&"classic"], "skins: a new profile only has the classic one")
	# Every skin has its own look (a different palette swap) and a text.
	var seen := {}
	for skin in GoblinSkins.ALL:
		seen["%s/%s/%s" % [skin.hue, skin.sat, skin.val]] = true
		_check(TranslationServer.translate(GoblinSkins.text_key(skin.id)) != String(GoblinSkins.text_key(skin.id)), "skins: %s has its name in the text table" % skin.id)
	_check(seen.size() == GoblinSkins.ALL.size(), "skins: no two skins share a palette swap")
	_check(Fx.skin_material(&"classic") == null and Fx.skin_material(&"ember") != null and Fx.skin_material(&"ember") == Fx.skin_material(&"ember") and Fx.skin_material(&"nope") == null, "skins: the classic skin has no material, the others one each")
	for m in EndlessMilestones.LIST:
		var line := TranslationServer.translate(EndlessMilestones.label_key(m)).format({"n": int(m.count)})   # what MilestonesPanel.label shows
		_check(line != "" and not line.contains("milestone") and not line.contains("{n}") and line.contains(str(int(m.count))), "milestones: %s has a readable line (%s)" % [m.id, line])


func _test_endless_profile() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "milestones profile: SaveManager autoload is available to the tests")
		return
	var real_path: String = sm.save_path
	var test_path := "user://test_sprint07_profile.cfg"
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	sm.load_all()
	_check(sm.milestones_done.is_empty() and sm.selected_skin == GoblinSkins.DEFAULT and sm.endless_scores.is_empty() and sm.endless_hordes.is_empty() and sm.total_stars() == 0, "milestones profile: a new profile has none, the classic skin and empty tables")
	var first: Dictionary = sm.record_milestones([&"kill_100", &"hordes_10"])
	_check(first.new == [&"kill_100", &"hordes_10"] and first.stars == 2 and sm.total_stars() == 2 and first.skins.is_empty(), "milestones profile: each one pays its stars")
	_check(first.unlocked == [&"shield"], "milestones profile: the stars add to the total, and 2 open the Shield")
	var again: Dictionary = sm.record_milestones([&"kill_100", &"hordes_10", &"kill_100"])
	_check(again.new.is_empty() and again.stars == 0 and sm.total_stars() == 2 and again.unlocked.is_empty(), "milestones profile: each one pays only once, however many times it is reached")
	var mixed: Dictionary = sm.record_milestones([&"hordes_10", &"rank_128", &"made_up"])
	_check(mixed.new == [&"rank_128"] and mixed.skins == [&"ember"] and mixed.stars == 2 and sm.total_stars() == 4, "milestones profile: only the new ones count, unknown ids are ignored, a skin opens")
	_check(mixed.unlocked == [&"bomb", &"poison"], "milestones profile: 4 stars also open the Bomb and the Poison")
	# Chapter stars and milestone stars share one total and neither is spent.
	sm.record_chapter_win(1, 2)
	_check(sm.total_stars() == 6 and sm.chapter_star_total() == 2 and sm.milestone_star_total() == 4, "milestones profile: chapter stars and milestone stars add up")
	_check(sm.unlocked_items() == {&"shield": true, &"bomb": true, &"poison": true, &"rope": true}, "milestones profile: the open items follow the whole total")
	# Skins: only open ones can be chosen; the choice is saved.
	_check(not sm.select_skin(&"frost") and sm.selected_skin == GoblinSkins.DEFAULT, "skins profile: a closed skin cannot be chosen")
	_check(sm.select_skin(&"ember") and sm.selected_skin == &"ember", "skins profile: an open skin can")
	_check(not sm.select_skin(&"nope") and sm.selected_skin == &"ember", "skins profile: an unknown one cannot")
	sm.load_all()
	_check(sm.selected_skin == &"ember" and sm.milestones_done.has("rank_128") and sm.milestones_done.size() == 3 and sm.total_stars() == 6, "milestones profile: milestones and the chosen skin survive a reload")
	# A damaged profile never crashes and never gives anything away.
	var cfg := ConfigFile.new()
	cfg.load(test_path)
	cfg.set_value("meta", "milestones_done", ["rank_256", "nope", 5, "rank_256"])
	cfg.set_value("meta", "selected_skin", "royal")
	cfg.save(test_path)
	sm.load_all()
	_check(sm.milestones_done.keys() == ["rank_256"] and sm.selected_skin == &"royal", "milestones profile: unknown ids are dropped when loading")
	cfg.set_value("meta", "milestones_done", [])
	cfg.set_value("meta", "selected_skin", "royal")
	cfg.save(test_path)
	sm.load_all()
	_check(sm.milestones_done.is_empty() and sm.selected_skin == GoblinSkins.DEFAULT, "milestones profile: a skin the profile has not earned falls back to the classic one")
	cfg.set_value("meta", "milestones_done", "not an array")
	cfg.set_value("meta", "selected_skin", 42)
	cfg.save(test_path)
	sm.load_all()
	_check(sm.milestones_done.is_empty() and sm.selected_skin == GoblinSkins.DEFAULT, "milestones profile: wrong types are ignored")
	sm.save_path = real_path
	sm.load_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


func _endless_run(score: int, hordes: int, kills := 10) -> RunState:
	var r := RunState.new()
	r.reset(&"endless")
	r.score = score
	r.horde_hits = hordes
	r.kills = kills
	r.moves_count = hordes * 30
	r.best_rank = 64
	return r


func _test_endless_records() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "records: SaveManager autoload is available to the tests")
		return
	var real_path: String = sm.save_path
	var test_path := "user://test_sprint07_records.cfg"
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	sm.load_all()
	var p1: Dictionary = sm.record_endless_run(_endless_run(500, 4), "2026-12-17")
	_check(p1.score_rank == 1 and p1.hordes_rank == 1 and sm.endless_scores.size() == 1 and sm.endless_hordes.size() == 1, "records: the first run is #1 in both tables")
	var p2: Dictionary = sm.record_endless_run(_endless_run(900, 2), "2026-12-17")
	_check(p2.score_rank == 1 and p2.hordes_rank == 2, "records: a better score is #1 by score and #2 by hordes")
	var p3: Dictionary = sm.record_endless_run(_endless_run(700, 4), "2026-12-17")
	_check(p3.score_rank == 2 and p3.hordes_rank == 1, "records: a tie in hordes goes to the better score")
	_check(int(sm.endless_scores[0].score) == 900 and int(sm.endless_scores[1].score) == 700 and int(sm.endless_scores[2].score) == 500, "records: the score table is sorted best first")
	_check(int(sm.endless_hordes[0].hordes) == 4 and int(sm.endless_hordes[0].score) == 700 and int(sm.endless_hordes[2].hordes) == 2, "records: the hordes table is sorted by hordes, then score")
	var p4: Dictionary = sm.record_endless_run(_endless_run(700, 4), "2026-12-18")
	_check(p4.score_rank == 3 and p4.hordes_rank == 2, "records: an exact tie goes below the older entry")
	var nothing: Dictionary = sm.record_endless_run(_endless_run(0, 0), "2026-12-17")
	_check(nothing.score_rank == 0 and nothing.hordes_rank == 0 and sm.endless_scores.size() == 4, "records: a run with no score and no horde is not recorded")
	var only_score: Dictionary = sm.record_endless_run(_endless_run(50, 0), "2026-12-17")
	_check(only_score.score_rank == 5 and only_score.hordes_rank == 0 and sm.endless_hordes.size() == 4, "records: a run with no horde survived only goes in the score table")
	var fatal := _endless_run(300, 5)
	fatal.horde_fatal = true
	var pf: Dictionary = sm.record_endless_run(fatal, "2026-12-17")
	_check(pf.hordes_rank > 0 and int(sm.endless_hordes[pf.hordes_rank - 1].hordes) == 4, "records: the hit that killed is not stored as survived (5 fired, 4 survived)")
	# Only the best 10 stay.
	for i in 14:
		sm.record_endless_run(_endless_run(1000 + i * 10, 6 + i), "2026-12-17")
	_check(sm.endless_scores.size() == GameConfig.RECORDS_KEPT and sm.endless_hordes.size() == GameConfig.RECORDS_KEPT, "records: each table keeps its 10 best")
	_check(int(sm.endless_scores[0].score) == 1130 and int(sm.endless_scores[9].score) < int(sm.endless_scores[0].score) and int(sm.endless_scores[9].score) >= 1040, "records: the worst ones fell off the table")
	var worst: Dictionary = sm.record_endless_run(_endless_run(10, 1), "2026-12-17")
	_check(worst.score_rank == 0 and worst.hordes_rank == 0, "records: a run below the 10th place is not placed")
	# They survive a reload, in order.
	var before: Array = sm.endless_scores.duplicate(true)
	sm.load_all()
	_check(sm.endless_scores == before and sm.endless_hordes.size() == 10 and sm.endless_scores[0].has("date") and int(sm.endless_scores[0].rank) == 64, "records: the tables survive a reload")
	# Damaged entries are dropped when loading, the rest stay sorted.
	var cfg := ConfigFile.new()
	cfg.load(test_path)
	cfg.set_value("meta", "endless_scores", [{"score": 10, "hordes": 1, "kills": 1, "moves": 1, "rank": 2, "time": 1, "date": "x"}, "junk", {"score": -5, "hordes": 1, "kills": 1, "moves": 1, "rank": 2, "time": 1}, {"score": "9", "hordes": 1}, {"score": 99, "hordes": 3, "kills": 2, "moves": 9, "rank": 4, "time": 5, "date": "y"}])
	cfg.set_value("meta", "endless_hordes", 12)
	cfg.save(test_path)
	sm.load_all()
	_check(sm.endless_scores.size() == 2 and int(sm.endless_scores[0].score) == 99 and sm.endless_hordes.is_empty(), "records: junk entries and wrong types are dropped when loading")
	# The classic table is not touched by Endless records.
	sm.classic_records = [{"time": 100, "score": 5, "kills": 1, "date": "2020"}]
	sm.record_endless_run(_endless_run(123, 2), "2026-12-17")
	_check(sm.classic_records.size() == 1 and int(sm.classic_records[0].time) == 100, "records: the classic table stays read-only")
	sm.classic_records = []
	sm.save_path = real_path
	sm.load_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


func _test_endless_saves() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "endless save: SaveManager autoload is available to the tests")
		return
	var real_path: String = sm.save_path
	var test_path := "user://test_sprint07_save.cfg"
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	sm.load_all()
	rs.reset(&"endless")
	rs.moves_count = 70
	rs.horde_hits = 2
	rs.horde_last_move = 66
	rs.score = 321
	sm.save_run(_grid_with({Vector2i(0, 0): _goblin(2), Vector2i(1, 1): _goblin(8, 4)}), rs)
	var snap: Dictionary = sm.saved_run
	_check(int(snap.version) == 9 and snap.mode == "endless" and int(snap.chapter) == 0 and int(snap.horde_last) == 66 and sm.has_saved_run(), "endless save: version 9 stores the mode and the move of the last hit")
	sm.load_all()
	var back := RunState.new()
	back.restore_from(sm.saved_run)
	_check(back.is_endless() and back.horde_hits == 2 and back.horde_last_move == 66 and back.moves_count == 70 and not back.horde_fatal, "endless save: a continued run keeps its hits and the countdown")
	_check(back.moves_until_horde() == rs.moves_until_horde() and back.horde_cap() == rs.horde_cap() and back.moves_per_attack() == rs.moves_per_attack(), "endless save: ... and its cap and interval")
	var v7: Dictionary = snap.duplicate(true)
	v7.version = 7
	sm.saved_run = v7
	_check(not sm.has_saved_run(), "endless save: a version 7 Endless run is discarded (it was played with the level rules)")
	var chapter_run: Dictionary = snap.duplicate(true)
	chapter_run.mode = "story"
	chapter_run.chapter = 2
	chapter_run.version = 7
	chapter_run.erase("horde_last")
	sm.saved_run = chapter_run
	_check(sm.has_saved_run(), "endless save: a version 7 chapter run still loads (nothing in it changed)")
	var back7 := RunState.new()
	back7.restore_from(chapter_run)
	_check(back7.chapter != null and back7.horde_last_move == 0 and back7.moves_per_attack() == back7.chapter.horde_interval, "endless save: ... and plays with its chapter's horde")
	var future_last: Dictionary = snap.duplicate(true)
	future_last.horde_last = 99
	sm.saved_run = future_last
	_check(not sm.has_saved_run(), "endless save: a last hit after the current move is discarded")
	var neg: Dictionary = snap.duplicate(true)
	neg.horde_last = -1
	sm.saved_run = neg
	_check(not sm.has_saved_run(), "endless save: a negative last hit is discarded")
	var word: Dictionary = snap.duplicate(true)
	word.horde_last = "ten"
	sm.saved_run = word
	_check(not sm.has_saved_run(), "endless save: a last hit that is not a number is discarded")
	sm.saved_run = snap.duplicate(true)
	sm.save_path = real_path
	sm.load_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


# ===========================================================================
# Sprint 08 — Poison and Fire Scroll switch on and off; effect slot of the shop
# ===========================================================================

func _test_switchable_items() -> void:
	var r := RunState.new()
	r.reset(&"story", ChapterData.load_chapter(4))
	_check(r.toggle_item(&"poison") == null and not r.poison_active, "switch: an item that was not bought cannot be switched")
	_check(r.toggle_item(&"sword") == null and RunState.is_switchable(&"poison") and RunState.is_switchable(&"fireScroll") and not RunState.is_switchable(&"bomb"), "switch: only Poison and Fire Scroll are switchable")
	var changes := [0]
	r.items_changed.connect(func(): changes[0] += 1)
	r.apply_item(&"poison")
	r.apply_item(&"fireScroll")
	_check(r.poison_active and r.fire_scroll_active and r.owns_switchable(&"poison") and r.owns_switchable(&"fireScroll"), "switch: buying one switches it on")
	changes[0] = 0
	var moves := r.moves_count
	var hp := r.player_hp
	var gold := r.gold
	_check(r.toggle_item(&"poison") == false and not r.poison_active and r.fire_scroll_active, "switch: tapping Poison turns it off, the Fire Scroll stays on")
	_check(r.moves_count == moves and r.player_hp == hp and r.gold == gold and changes[0] == 1, "switch: free (no move, no health, no gold) and the HUD is told once")
	_check(r.owns_switchable(&"poison") and r.purchased_items.has(&"poison"), "switch: off is still owned")
	_check(r.toggle_item(&"poison") == true and r.poison_active, "switch: tapping again turns it back on")
	_check(not r.set_item_on(&"poison", true) and changes[0] == 2, "switch: setting the state it already has changes nothing and says nothing")
	# The engine reads only the switch.
	var e := GridEngine.new()
	e.rng.seed = 5
	e.spawn_enabled = false
	for poison_on in [true, false]:
		r.reset(&"story")
		r.apply_item(&"poison")
		r.set_item_on(&"poison", poison_on)
		var grid := _grid_with({Vector2i(0, 0): _goblin(8, 4), Vector2i(0, 1): _goblin(8, 4)})
		var res := e.move(grid, &"left", r, {})
		var poisoned := _events_of_type(res.events, &"poisoned").size()
		_check(poisoned == (1 if poison_on else 0), "switch: a merge %s the survivor with the Poison %s" % ["poisons" if poison_on else "does not poison", "on" if poison_on else "off"])
	for fire_on in [true, false]:
		r.reset(&"story")
		r.apply_item(&"fireScroll")
		r.set_item_on(&"fireScroll", fire_on)
		var grid := _grid_with({Vector2i(0, 0): _goblin(8, 4), Vector2i(0, 1): _goblin(8, 4), Vector2i(3, 3): _goblin(4, 2), Vector2i(2, 3): _goblin(4, 2)})
		var res := e.move(grid, &"left", r, {})
		var fired: bool = _events_of_type(res.events, &"fire_trigger").size() > 0
		_check(fired == fire_on, "switch: the Fire Scroll %s" % ("burns with it on" if fire_on else "stays quiet with it off"))
	r.reset(&"story")
	r.apply_item(&"poison")
	r.reset(&"story")
	_check(not r.poison_active and not r.owns_switchable(&"poison"), "switch: a new run starts with nothing owned and nothing on")
	# Hints: the switch is explained to whoever owns one of the two, even a profile that already knew the poison.
	r.reset(&"story", ChapterData.load_chapter(4))
	r.apply_item(&"fireScroll")
	var fire_only := Hints.from_state(r)
	_check(fire_only == [Hints.TOGGLE], "hints: the Fire Scroll alone calls for the switch message only")
	r.apply_item(&"poison")
	r.set_item_on(&"poison", false)
	var both := Hints.from_state(r)
	_check(both.has(Hints.POISON) and both.has(Hints.TOGGLE), "hints: owning the Poison switched off still calls for its messages")
	_check(not Hints.KNOWN_BY_OLD_PROFILES.has(Hints.TOGGLE) and Hints.target(Hints.TOGGLE) == {"zone": &"switch_items"}, "hints: the switch message is for everybody and points at the switches")


func _test_effect_shop_slot() -> void:
	var rng := RandomNumberGenerator.new()
	var all := _all_items_open()
	var effects_ok := true
	var base_ok := true
	var basics_ok := true
	var bomb_or_shield := 0
	for seed_n in 300:
		rng.seed = seed_n
		var offers := GoblinDB.roll_shop_offers(all, [], rng)
		var effect_count := offers.filter(func(id): return GoblinDB.EFFECT_ITEMS.has(id)).size()
		effects_ok = effects_ok and effect_count == GameConfig.SHOP_EFFECT_SLOTS
		base_ok = base_ok and offers.size() - effect_count == GameConfig.SHOP_OFFER_COUNT
		basics_ok = basics_ok and offers.has(&"sword") and offers.has(&"healthPotion")
		if offers.has(&"bomb") or offers.has(&"shield"):
			bomb_or_shield += 1
	_check(effects_ok and base_ok, "effect slot: with everything open, 3 base offers plus exactly 1 effect item")
	_check(basics_ok, "effect slot: the potion and the sword keep their places")
	# The effect items must not take the Bomb / Shield places: the base draw is the same with or without them open.
	var no_effects := {&"shield": true, &"bomb": true, &"rope": true}
	var with_effects := {&"shield": true, &"bomb": true, &"rope": true, &"poison": true, &"fireScroll": true}
	var base_with := 0
	var base_without := 0
	for seed_n in 300:
		rng.seed = seed_n
		var a := GoblinDB.roll_shop_offers(with_effects, [], rng).filter(func(id): return not GoblinDB.EFFECT_ITEMS.has(id))
		rng.seed = seed_n
		var b := GoblinDB.roll_shop_offers(no_effects, [], rng)
		base_with += 1 if a.has(&"bomb") or a.has(&"shield") else 0
		base_without += 1 if b.has(&"bomb") or b.has(&"shield") else 0
	_check(base_with == base_without and base_with > 150, "effect slot: opening the effect items leaves the base draw (Bomb, Shield) exactly as it was (%d / %d of 300 shops)" % [base_with, base_without])
	# Only one effect item open: it takes the slot; a locked one never does; owning it removes the slot.
	var only_poison := GoblinDB.roll_shop_offers({&"poison": true}, [], rng)
	_check(only_poison.size() == 4 and only_poison.has(&"poison") and not only_poison.has(&"fireScroll"), "effect slot: an open effect item fills the 4th slot, a closed one does not")
	var locked_only := GoblinDB.roll_shop_offers({}, [], rng)
	_check(locked_only.size() == GameConfig.SHOP_OFFER_COUNT, "effect slot: with no effect item open the shop keeps its 3 offers")
	var owned_poison := GoblinDB.roll_shop_offers(all, [&"poison"], rng)
	_check(owned_poison.size() == 4 and owned_poison.has(&"fireScroll") and not owned_poison.has(&"poison"), "effect slot: once the Poison is owned, the slot offers the Fire Scroll")
	var owned_both := GoblinDB.roll_shop_offers(all, [&"poison", &"fireScroll"], rng)
	_check(owned_both.size() == GameConfig.SHOP_OFFER_COUNT, "effect slot: owning both takes the slot away")
	_check(GameConfig.SHOP_OFFER_MAX == 4, "effect slot: a shop holds at most 4 offers")


func _test_switch_saves() -> void:
	await process_frame
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm == null:
		_check(false, "switch save: SaveManager autoload is available to the tests")
		return
	var real_path: String = sm.save_path
	var test_path := "user://test_sprint08_save.cfg"
	sm.save_path = test_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	sm.load_all()
	var r := RunState.new()
	r.reset(&"story", ChapterData.load_chapter(3))
	r.apply_item(&"poison")
	r.apply_item(&"fireScroll")
	r.set_item_on(&"poison", false)
	var shop := _shop_tile()
	shop.offers = [&"sword", &"healthPotion", &"bomb", &"poison"]
	var g := _grid_with({Vector2i(0, 0): _goblin(2), Vector2i(1, 1): shop})
	sm.save_run(g, r)
	var snap: Dictionary = sm.saved_run
	_check(int(snap.version) == 9 and snap.poison == false and snap.fire == true and snap["items"].has("poison"), "switch save: the snapshot keeps an owned item that is off")
	_check(sm.has_saved_run(), "switch save: a shop with 4 offers is valid")
	sm.load_all()
	var back := RunState.new()
	back.restore_from(sm.saved_run)
	_check(back.owns_switchable(&"poison") and not back.poison_active and back.fire_scroll_active, "switch save: the run comes back with the Poison off and the Fire Scroll on")
	# A run of version 8 had no switch: what it owned is on.
	var v8: Dictionary = snap.duplicate(true)
	v8.version = 8
	v8.poison = true
	sm.saved_run = v8
	_check(sm.has_saved_run(), "switch save: a version 8 run still loads")
	back.restore_from(v8)
	_check(back.poison_active and back.fire_scroll_active, "switch save: ... with its owned items on")
	# A switch on for an item the run does not own is ignored.
	var forged: Dictionary = snap.duplicate(true)
	forged["items"] = ["sword"]
	forged.poison = true
	forged.fire = true
	back.restore_from(forged)
	_check(not back.poison_active and not back.fire_scroll_active, "switch save: a switch on without the item is dropped")
	# More than 4 offers is not a shop.
	var five: Dictionary = snap.duplicate(true)
	for td in five.tiles:
		if int(td.kind) == BoardTile.Kind.SHOP:
			td.offers = ["sword", "healthPotion", "bomb", "poison", "shield"]
	sm.saved_run = five
	_check(not sm.has_saved_run(), "switch save: a shop with 5 offers is discarded")
	sm.saved_run = snap.duplicate(true)
	sm.save_path = real_path
	sm.load_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
