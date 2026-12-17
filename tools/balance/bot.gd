extends SceneTree
## Balance bot. Usage:
## godot --headless --path <sim> -s bot.gd -- <policy:random|greedy> <config> <n_games> <seed0> <out.jsonl>
## config: none | all | all_noskin | stars:<N> | min | max | campaign   (which shop items are open; plays Story without chapters)
##         none     only what ships open (Potion, Sword)        all    every item open (all_noskin is the same)
##         stars:N  the items N total stars open                min    a player who reaches the chapter with the fewest stars: 1 per chapter won, so chapter n has n-1
##         max      the most stars before chapter n: 3 per chapter won (capped at 18)
##         campaign chapters 1 to 6 in order, the stars of each win opening items as they would for a player
##         endless[:<config>]  Endless (data/endless.json), with that open set (default all); BOT_ENDLESS_JSON=<file> swaps the curve
##         BOT_CHAPTER_JSON=<file> swaps the data of the chapter named by cap:<n>
##         cap:<n>[:<config>[:tutorial]]   one Story chapter n (1-6) with that open set (default none), e.g. cap:3 or cap:4:min
##                                         `tutorial` (chapter 1): the tutorial's prepared board and scripted spawns, as a new player gets them

const S := 4
const MAX_MOVES := 3000
const DIRS: Array[StringName] = [&"left", &"right", &"up", &"down"]
var BOSS_HIT_VALUE := float(OS.get_environment("BOT_BOSS_W")) if OS.get_environment("BOT_BOSS_W") != "" else 160.0  # a fusion beside the boss is worth this much to the greedy bot
const FAKE_CHEST_PENALTY := 220.0  # a careful player sees the fake chest and does not push it
const W := [[15, 14, 13, 12], [8, 9, 10, 11], [7, 6, 5, 4], [0, 1, 2, 3]]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var policy: String = args[0]
	var cfg: String = args[1]
	var out_cfg := cfg
	var n := int(args[2])
	var seed0 := int(args[3])
	var out := FileAccess.open(args[4], FileAccess.WRITE)
	var chapter_id := 0
	var tutorial := false
	var endless := false
	if cfg == "endless" or cfg.begins_with("endless:"):
		endless = true
		cfg = cfg.substr(8) if cfg.length() > 8 else "all"
		out_cfg = "endless:%s" % cfg
		_load_endless_override()
	if cfg.begins_with("cap:"):
		var bits := Array(cfg.split(":"))
		chapter_id = int(bits[1])
		tutorial = bits.size() > 2 and bits[bits.size() - 1] == "tutorial"
		if tutorial:
			bits.pop_back()
		cfg = ":".join(bits.slice(2)) if bits.size() > 2 else "none"
		out_cfg = "cap:%d:%s%s" % [chapter_id, cfg, ":tutorial" if tutorial else ""]
	_load_chapter_override(chapter_id)
	var ups := open_items(cfg, chapter_id)
	if cfg == "campaign":
		campaign(policy, n, seed0, out)
		out.close()
		quit(0)
		return
	for i in n:
		var res := play(policy, ups, seed0 + i, chapter_id, tutorial, endless)
		res["open_items"] = ups.keys().map(func(id): return String(id))
		res["policy"] = policy
		res["config"] = out_cfg
		res["chapter"] = chapter_id
		res["endless"] = endless
		out.store_line(JSON.stringify(res))
	out.close()
	quit(0)


## The open shop items of a config: {item id: true} (Potion and Sword are always open and not listed).
func open_items(cfg: String, chapter_id: int) -> Dictionary:
	var stars := 0
	if cfg == "all" or cfg == "all_noskin":
		stars = 18
	elif cfg.begins_with("stars:"):
		stars = int(cfg.substr(6))
	elif cfg == "min":
		stars = maxi(chapter_id - 1, 0)
	elif cfg == "max":
		stars = mini(maxi(chapter_id - 1, 0) * GameConfig.MAX_STARS, 18)
	var out := {}
	for id in GoblinDB.unlocked_by_stars(stars):
		out[id] = true
	return out


# ---------------------------------------------------------------- int model
# Cell values: 0 empty, >0 goblin rank, -1 chest, -2 shop, -3 boss, -4 blocked cell, -5 fake chest.
const BOSS := -3
const BLOCKED := -4
const FAKE := -5


func to_ints(grid: Array) -> Array:
	var g := []
	for r in S:
		var row := []
		for c in S:
			var t: BoardTile = grid[r][c]
			if t == null: row.append(0)
			elif t.kind == BoardTile.Kind.GOBLIN: row.append(t.value)
			elif t.kind == BoardTile.Kind.CHEST: row.append(FAKE if t.fake else -1)
			elif t.kind == BoardTile.Kind.BOSS: row.append(BOSS)
			elif t.kind == BoardTile.Kind.BLOCKED: row.append(BLOCKED)
			else: row.append(-2)
		g.append(row)
	return g


func slide_ints(g: Array, dir: StringName) -> Dictionary:
	# returns {g, moved, kills, merges, chests, fakes, boss_hits}. The boss and blocked cells are walls that cut
	# a line into segments; a fusion next to the boss counts as a boss hit.
	var boss_pos := Vector2i(-1, -1)
	for r in S:
		for c in S:
			if g[r][c] == BOSS:
				boss_pos = Vector2i(r, c)
	var out := []
	for r in S:
		out.append([0, 0, 0, 0])
	var kills := 0
	var merges := 0
	var chests := 0
	var fakes := 0
	var boss_hits := 0
	var moved := false
	for line in S:
		var cells := []
		for k in S:
			cells.append(_coord(line, k, dir))
		var res := [0, 0, 0, 0]
		var seg := []
		var seg_start := 0
		for k in S + 1:
			var at_end := k == S
			if not at_end:
				var pk: Vector2i = cells[k]
				var v: int = g[pk.x][pk.y]
				if v == BOSS or v == BLOCKED:
					res[k] = v
				elif v != 0:
					seg.append(v)
					continue
				else:
					continue
			# A segment ended: it slides against its own wall (where it started).
			var idx := seg_start
			var i := 0
			while i < seg.size():
				var cur: int = seg[i]
				var nxt: int = seg[i + 1] if i + 1 < seg.size() else 0
				if cur > 0 and (nxt == -1 or nxt == FAKE):
					# a goblin pushed into a chest opens it (a fake one bites) and keeps sliding
					if nxt == FAKE:
						fakes += 1
					else:
						chests += 1
					res[idx] = cur
					idx += 1
					i += 2
				elif cur > 0 and nxt > 0 and cur == nxt and cur < 256:
					merges += 1
					var at: Vector2i = cells[idx]
					if boss_pos.x >= 0 and absi(at.x - boss_pos.x) + absi(at.y - boss_pos.y) == 1:
						boss_hits += 1
					if cur * 2 == 4:
						kills += 1
						res[idx] = 0
					else:
						res[idx] = cur * 2
					idx += 1
					i += 2
				else:
					res[idx] = cur
					idx += 1
					i += 1
			seg = []
			seg_start = k + 1
		for k in S:
			var p: Vector2i = cells[k]
			out[p.x][p.y] = res[k]
			if res[k] != g[p.x][p.y]:
				moved = true
	return {"g": out, "moved": moved, "kills": kills, "merges": merges, "chests": chests, "fakes": fakes, "boss_hits": boss_hits}


func _coord(line: int, k: int, dir: StringName) -> Vector2i:
	match dir:
		&"left": return Vector2i(line, k)
		&"right": return Vector2i(line, S - 1 - k)
		&"up": return Vector2i(k, line)
		_: return Vector2i(S - 1 - k, line)


func evaluate(g: Array) -> float:
	var empties := 0
	var pos := 0.0
	var smooth := 0.0
	var count := 0
	for r in S:
		for c in S:
			var v: int = g[r][c]
			if v == 0:
				empties += 1
				continue
			if v < 0:
				continue
			count += 1
			var lv := log(float(v)) / log(2.0)
			pos += lv * lv * W[r][c]
			if c < S - 1 and g[r][c + 1] > 0:
				var lv2 := log(float(g[r][c + 1])) / log(2.0)
				smooth -= absf(lv - lv2)
				if g[r][c + 1] == v: smooth += 2.0
			if r < S - 1 and g[r + 1][c] > 0:
				var lv3 := log(float(g[r + 1][c])) / log(2.0)
				smooth -= absf(lv - lv3)
				if g[r + 1][c] == v: smooth += 2.0
	return pos * 1.0 + empties * 60.0 + smooth * 6.0


func greedy_dir(grid: Array) -> StringName:
	var g := to_ints(grid)
	var best := -INF
	var best_dir: StringName = &""
	for d in DIRS:
		var s1 := slide_ints(g, d)
		if not s1.moved:
			continue
		# 2-ply lookahead (no spawn): best follow-up
		var follow := evaluate(s1.g)
		for d2 in DIRS:
			var s2 := slide_ints(s1.g, d2)
			if s2.moved:
				follow = maxf(follow, evaluate(s2.g) + s2.kills * 25.0 + s2.chests * 30.0
					+ s2.boss_hits * BOSS_HIT_VALUE * 0.6 - s2.fakes * FAKE_CHEST_PENALTY * 0.5)
		# Beside the boss every fusion is damage on it; a fake chest is skipped unless the swipe is worth its bite.
		var score: float = follow + s1.kills * 40.0 + s1.chests * 60.0 + s1.boss_hits * BOSS_HIT_VALUE - s1.fakes * FAKE_CHEST_PENALTY
		if score > best:
			best = score
			best_dir = d
	return best_dir


# ---------------------------------------------------------------- game
## Counts the boss events of one batch (a move, a Bomb or a purchase that finished the goal).
func _scan(st: Dictionary, rs: RunState, events: Array) -> void:
	for e in events:
		match e.type:
			&"boss_spawn":
				st.boss_spawn_move = rs.moves_count
				st.boss_spawn_hp = rs.player_hp
			&"boss_pending":
				st.boss_pending += 1
			&"boss_hit":
				st.boss_dmg += int(e.damage)
				if e.source == &"bomb":
					st.boss_hits_bomb += 1
				else:
					st.boss_hits_merge += 1
			&"boss_ability":
				st.abilities += 1
			&"boss_ability_skipped":
				st.abilities_skipped += 1
			&"fake_chest_hit":
				st.fake_hits += 1
			&"toxic_sting":
				st.stings += 1


func _max_rank(grid: Array) -> int:
	var m := 0
	for row in grid:
		for t in row:
			if t != null and t.is_goblin():
				m = maxi(m, t.value)
	return m


func _goblin_count(grid: Array) -> int:
	var n := 0
	for row in grid:
		for t in row:
			if t != null and t.is_goblin():
				n += 1
	return n


## BOT_CHAPTER_JSON=<file> plays that chapter file instead of data/chapters (tuning without touching the data).
func _load_chapter(chapter_id: int) -> ChapterData:
	if chapter_id <= 0:
		return null
	var override_path := OS.get_environment("BOT_CHAPTER_JSON")
	if override_path != "":
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(override_path))
		if parsed is Dictionary:
			var c := ChapterData.from_dict(parsed)
			var errors := c.validate()
			if errors.is_empty():
				return c
			push_error("BOT_CHAPTER_JSON invalid: %s" % "; ".join(errors))
		return null
	return ChapterData.load_chapter(chapter_id)


## BOT_CHAPTER_JSON=<file> plays that chapter (the one named in the config) instead of its file in data/chapters.
func _load_chapter_override(chapter_id: int) -> void:
	var override_path := OS.get_environment("BOT_CHAPTER_JSON")
	if override_path == "" or chapter_id < 1:
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(override_path))
	if parsed is Dictionary:
		var chapter := ChapterData.from_dict(parsed)
		var errors := chapter.validate()
		if errors.is_empty() and chapter.id == chapter_id:
			ChapterData.override(chapter)
			return
		push_error("BOT_CHAPTER_JSON invalid: %s" % "; ".join(errors))
	quit(1)


## BOT_ENDLESS_JSON=<file> plays that curve instead of data/endless.json (tuning without touching the data).
func _load_endless_override() -> void:
	var override_path := OS.get_environment("BOT_ENDLESS_JSON")
	if override_path == "":
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(override_path))
	if parsed is Dictionary:
		var data := EndlessData.from_dict(parsed)
		var errors := data.validate()
		if errors.is_empty():
			EndlessData.override(data)
			return
		push_error("BOT_ENDLESS_JSON invalid: %s" % "; ".join(errors))
	quit(1)


func play(policy: String, ups: Dictionary, sd: int, chapter_id: int = 0, tutorial := false, endless := false) -> Dictionary:
	seed(sd)
	var engine := GridEngine.new()
	engine.rng.seed = sd
	var rs := RunState.new()
	var chapter: ChapterData = _load_chapter(chapter_id)
	if chapter_id > 0 and chapter == null:
		push_error("bot: chapter %d does not load" % chapter_id)
		quit(1)
		return {}
	rs.reset(&"endless" if endless else &"story", chapter, 0 if tutorial else -1)   # step 0: the tutorial's board and scripted spawns
	var grid: Array = engine.initial_grid(rs).grid
	var st := {
		"seed": sd, "gold_earned": 0, "gold_spent": 0, "chests": 0, "shops": 0,
		"shop_no_room": 0, "shop_gold": [], "shop_affordable": 0, "buys": [],
		"first_horde": -1, "horde_hits": 0, "horde_dmg": 0, "crush_dmg": 0,
		"hp_at": {}, "lvl_at": {}, "goblins_at": {}, "max_rank": 0, "first_rank_at": {},
		"horde_dmg_list": [], "start_gold": rs.gold, "softlock": "",
		"bombs_used": 0, "bomb_kills": 0,
		"boss_spawn_move": -1, "boss_spawn_hp": 0, "boss_hits_merge": 0, "boss_hits_bomb": 0, "boss_dmg": 0, "abilities": 0,
		"abilities_skipped": 0, "fake_hits": 0, "stings": 0, "boss_pending": 0,
		"milestones": {}, "potions": 0,
	}
	var checkpoints := [15, 30, 45, 50, 60, 75, 100, 150, 200, 300, 400]
	var seen_shops := {}
	var steps := 0
	var idle_swipes := 0
	while not rs.over and steps < MAX_MOVES:
		steps += 1
		# Chests open only by pushing a goblin into them (the engine does it); the bot
		# visits each new shop once, with the offers fixed on the tile.
		for r in S:
			for c in S:
				var t: BoardTile = grid[r][c]
				if t != null and t.kind == BoardTile.Kind.SHOP and not seen_shops.has(t.id):
					seen_shops[t.id] = true
					if _visit_shop(rs, ups, st, t.offers):
						grid[r][c] = null
						var shop_events: Array = []
						engine.resolve_objective(rs, shop_events, grid)  # a purchase can finish "buy N times"
						_scan(st, rs, shop_events)
		if rs.over:
			break
		_toggle_items(grid, rs, st)
		grid = _use_bomb(engine, grid, rs, ups, st)
		var dir: StringName
		if policy == "greedy":
			dir = greedy_dir(grid)
		else:
			var opts := DIRS.duplicate()
			opts.shuffle()
			dir = &""
			for d in opts:
				if slide_ints(to_ints(grid), d).moved:
					dir = d
					break
		if dir == &"":
			dir = &"left" # locked board: any swipe -> crush
		var gold_before := rs.gold
		var hp_before := rs.player_hp
		var res: Dictionary = engine.move(grid, dir, rs, ups)
		grid = res.grid
		# Stuck detector: a swipe that changes nothing, over and over, is a softlock.
		if not res.moved and res.events.is_empty() and rs.player_hp == hp_before:
			idle_swipes += 1
			if idle_swipes >= 8:
				st.softlock = "ignored_swipes"
				break
		else:
			idle_swipes = 0
		if rs.gold > gold_before:
			st.gold_earned += rs.gold - gold_before
		_scan(st, rs, res.events)
		for e in res.events:
			match e.type:
				&"horde_attack":
					st.horde_hits += 1
					st.horde_dmg += int(e.damage)
					st.horde_dmg_list.append(int(e.damage))
					if st.first_horde < 0:
						st.first_horde = rs.moves_count
				&"overcrowding":
					st.crush_dmg += int(e.damage)
				&"chest_opened":
					st.chests += 1
				&"log":
					if e.key == &"log_shop_appeared":
						st.shops += 1
						st.shop_gold.append(rs.gold)
					elif e.key == &"log_no_room_for_shop":
						st.shop_no_room += 1
		if endless:
			for id in EndlessMilestones.reached(rs):
				if not st.milestones.has(String(id)):
					st.milestones[String(id)] = rs.moves_count
		var mr := _max_rank(grid)
		if mr > st.max_rank:
			st.max_rank = mr
		if not st.first_rank_at.has(str(mr)):
			st.first_rank_at[str(mr)] = rs.moves_count
		if res.moved and checkpoints.has(rs.moves_count):
			st.hp_at[str(rs.moves_count)] = rs.player_hp
			st.lvl_at[str(rs.moves_count)] = rs.level
			st.goblins_at[str(rs.moves_count)] = _goblin_count(grid)
	st["moves"] = rs.moves_count
	st["final_grid"] = to_ints(grid)
	st["locked"] = engine.is_board_locked(grid)
	st["hp"] = rs.player_hp
	st["won"] = rs.won
	var boss_left := GridEngine.find_boss(grid)
	st["boss_reached"] = rs.boss_phase != RunState.BOSS_NONE
	st["boss_hp_left"] = boss_left.hp if boss_left != null else 0
	st["boss_hp_max"] = int(chapter.boss.hp) if chapter != null and chapter.has_boss() else 0
	st["boss_moves"] = rs.moves_count - st.boss_spawn_move if st.boss_spawn_move >= 0 else 0
	st["stars"] = rs.chapter_stars() if rs.won else 0
	st["chests_opened"] = rs.chests_opened
	st["hordes"] = rs.hordes_survived() if endless else rs.horde_hits
	st["score"] = rs.score
	st["reason"] = String(rs.over_reason_key) if rs.over else (st.softlock if st.softlock != "" else "cap")
	st["kills"] = rs.kills
	st["level"] = rs.level
	st["final_gold"] = rs.gold
	st["max_hp"] = rs.player_max_hp
	return st


## Bomb heuristic: aim at the goblin whose blast kills the most (then hurts the most), and fire
## when it kills 2 or more, or 1 when the board is nearly full. With the boss on the board the bomb goes to the boss
## at once: 3 damage (and 1 to each goblin beside it) is the most a bomb can do against its health bar.
## Returns the (same) grid.
func _use_bomb(engine: GridEngine, grid: Array, rs: RunState, ups: Dictionary, st: Dictionary) -> Array:
	if rs.bomb_count <= 0:
		return grid
	var boss_cell := GridEngine.find_boss_cell(grid)
	if boss_cell.x >= 0:
		var boss_res := engine.bomb_hit(grid, boss_cell, rs, ups)
		if boss_res.moved:
			st.bombs_used += 1
			_scan(st, rs, boss_res.events)
		return boss_res.grid
	var best_cell := Vector2i(-1, -1)
	var best_kills := 0
	var best_damage := 0
	for r in S:
		for c in S:
			var kills := 0
			var damage := 0
			for tg in GridEngine.bomb_targets(grid, Vector2i(r, c)):
				var t: BoardTile = grid[tg.at.x][tg.at.y]
				damage += mini(int(tg.damage), t.hp)
				if t.hp <= int(tg.damage):
					kills += 1
			if kills > best_kills or (kills == best_kills and kills > 0 and damage > best_damage):
				best_cell = Vector2i(r, c)
				best_kills = kills
				best_damage = damage
	if best_kills == 0:
		return grid
	if best_kills < 2 and engine.get_empty_cells(grid).size() > 3:
		return grid
	var kills_before := rs.kills
	var res := engine.bomb_hit(grid, best_cell, rs, ups)
	if res.moved:
		st.bombs_used += 1
		st.bomb_kills += rs.kills - kills_before
		_scan(st, rs, res.events)
	return res.grid


## Switch policy for the Poison and the Fire Scroll (measured in docs/balance-veneno-fuego.md): on only while thinning the
## board helps, off otherwise. On when the board is crowded (3 or fewer empty cells: crush danger) or a kill objective is
## still open; off while building a rank or racing the boss with room to merge, because they remove goblins without
## merging them. `on_moves` counts the moves played with something on.
func _toggle_items(grid: Array, rs: RunState, st: Dictionary) -> void:
	var owned_p := rs.owns_switchable(&"poison")
	var owned_f := rs.owns_switchable(&"fireScroll")
	if not owned_p and not owned_f:
		return
	var want := GridEngine.new().get_empty_cells(grid).size() <= 3
	if rs.chapter != null and rs.boss_phase == RunState.BOSS_NONE:
		for o in rs.chapter.objectives:
			if o.type == ChapterData.T_KILL and rs.kills < int(o.count):
				want = true
	if owned_p:
		rs.set_item_on(&"poison", want)
	if owned_f:
		rs.set_item_on(&"fireScroll", want)
	if want:
		st.on_moves = st.get("on_moves", 0) + 1


func _unlocked(ups: Dictionary, id: StringName) -> bool:
	return GoblinDB.is_item_unlocked(id, ups)


func _visit_shop(rs: RunState, ups: Dictionary, st: Dictionary, offer_ids: Array) -> bool:
	# The offers are the ones fixed on the shop tile; locked ones are shown but cannot be bought.
	var offers: Array = []
	for id in offer_ids:
		var it := GoblinDB.item_by_id(StringName(id))
		if not it.is_empty() and _unlocked(ups, it.id):
			offers.append(it)
	var potion_bought := false
	var bomb_bought := false
	var cheapest := 99999
	for it in offers:
		cheapest = mini(cheapest, int(it.cost))
	if rs.gold >= cheapest:
		st.shop_affordable += 1
	var made := false
	# The bot buys everything it is offered and can pay. Poison and the Fire Scroll are switchable (see
	# `_toggle_items`): it keeps them on only while thinning the board helps.
	var prio := [&"sword", &"shield", &"bomb", &"poison", &"fireScroll"]
	var bought := true
	while bought:
		bought = false
		var sword_pending := false
		for it in offers:
			if it.id == &"sword" and not rs.purchased_items.has(&"sword"):
				sword_pending = true
		var want: Array = []
		# A potion first as soon as 3 HP are missing (+5 for 60 gold): opening more items must not make the bot
		# spend its gold on a Bomb while it bleeds (it made `max` play worse than `none` in chapter 3).
		if rs.player_max_hp - rs.player_hp >= 3:
			want.append(&"healthPotion")
		want.append_array(prio)
		for id in want:
			# Saving up: the Sword is the best buy there is, so while it is offered and not yet paid for the
			# bot does not spend its gold on cheaper extras (a Bomb at 50 would delay it by a whole shop).
			if id != &"healthPotion" and id != &"sword" and sword_pending:
				continue
			for it in offers:
				if it.id == id and rs.gold >= int(it.cost) and not (it.unique and rs.purchased_items.has(it.id)) \
						and not (it.id == &"healthPotion" and potion_bought) \
						and not (it.id == &"bomb" and bomb_bought):
					rs.gold -= int(it.cost)
					st.gold_spent += int(it.cost)
					rs.apply_item(it.id)
					if it.id == &"healthPotion":
						potion_bought = true
					if it.id == &"bomb":
						bomb_bought = true
					st.buys.append(String(it.id))
					made = true
					bought = true
					break
			if bought:
				break
	# A chapter that asks for a purchase: a bot that bought nothing takes the cheapest thing it can pay.
	if not made and _needs_purchase(rs):
		var cheapest_item: Dictionary = {}
		for it in offers:
			if rs.gold >= int(it.cost) and not (it.unique and rs.purchased_items.has(it.id)):
				if cheapest_item.is_empty() or int(it.cost) < int(cheapest_item.cost):
					cheapest_item = it
		if not cheapest_item.is_empty():
			rs.gold -= int(cheapest_item.cost)
			st.gold_spent += int(cheapest_item.cost)
			rs.apply_item(cheapest_item.id)
			st.buys.append(String(cheapest_item.id))
			made = true
	return made


func _needs_purchase(rs: RunState) -> bool:
	if rs.chapter == null:
		return false
	for o in rs.chapter.objectives:
		if o.type == ChapterData.T_BUY and rs.purchases < int(o.count):
			return true
	return false


## A whole Story: chapters 1 to 6 in order, the way a player meets them. The best stars of each chapter add up
## (they are never spent) and the total opens the shop items before every run. A win moves on to the next chapter,
## a defeat repeats it. Stops when chapter 6 is won or after MAX_CAMPAIGN_RUNS runs. Each line is one campaign.
const MAX_CAMPAIGN_RUNS := 400

func campaign(policy: String, n_campaigns: int, seed0: int, out: FileAccess) -> void:
	for ci in n_campaigns:
		var best := {}   # chapter -> best stars
		var run := 0
		var chapter := 1
		var unlocks_at := []
		var wins := []
		var chapters := []
		var stars_won := []
		var moves := []
		var open: Dictionary = {}
		while chapter <= 6 and run < MAX_CAMPAIGN_RUNS:
			var res := play(policy, open, seed0 + ci * 10000 + run, chapter)
			run += 1
			wins.append(1 if res.won else 0)
			chapters.append(chapter)
			stars_won.append(int(res.stars))
			moves.append(int(res.moves))
			if res.won:
				best[chapter] = maxi(int(best.get(chapter, 0)), int(res.stars))
				var total := 0
				for c in best:
					total += int(best[c])
				for id in GoblinDB.unlocked_by_stars(total):
					if not open.has(id):
						open[id] = true
						unlocks_at.append([String(id), run, total])
				chapter += 1
		var total_stars := 0
		for c in best:
			total_stars += int(best[c])
		out.store_line(JSON.stringify({"policy": policy, "campaign": ci, "runs": run, "completed": chapter > 6, "unlocks_at": unlocks_at,
			"wins": wins, "chapters": chapters, "stars": stars_won, "moves": moves, "total_stars": total_stars}))
