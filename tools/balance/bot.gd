extends SceneTree
## Balance bot. Usage:
## godot --headless --path <sim> -s bot.gd -- <policy:random|greedy> <config:none|all> <n_games> <seed0> <out.jsonl>

const S := 4
const MAX_MOVES := 3000
const DIRS: Array[StringName] = [&"left", &"right", &"up", &"down"]
const W := [[15, 14, 13, 12], [8, 9, 10, 11], [7, 6, 5, 4], [0, 1, 2, 3]]

var ALL_UPGRADES := {
	&"maxHp": 4, &"baseDamage": 3, &"powerupFreq": 2, &"attackTimer": 2, &"xpBonus": 1,
	&"startGold": 3, &"overcrowdingResist": 1, &"unlockSword": 1, &"unlockTorch": 1,
	&"unlockShield": 1, &"unlockHealthPotion": 1, &"unlockPoison": 1, &"unlockRope": 1,
	&"unlockFireScroll": 1,
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var policy: String = args[0]
	var cfg: String = args[1]
	var n := int(args[2])
	var seed0 := int(args[3])
	var out := FileAccess.open(args[4], FileAccess.WRITE)
	var ups: Dictionary = ALL_UPGRADES.duplicate() if cfg == "all" else {}
	if cfg == "all_noskin":
		ups = ALL_UPGRADES.duplicate()
		ups.erase(&"overcrowdingResist")
	if cfg.begins_with("c:"):
		ups = {}
		for kv in cfg.substr(2).split(","):
			var parts := kv.split("=")
			ups[StringName(parts[0])] = int(parts[1])
	if cfg == "campaign":
		campaign(policy, n, seed0, out)
		out.close()
		quit(0)
		return
	for i in n:
		var res := play(policy, ups, seed0 + i)
		res["policy"] = policy
		res["config"] = cfg
		out.store_line(JSON.stringify(res))
	out.close()
	quit(0)


# ---------------------------------------------------------------- int model
func to_ints(grid: Array) -> Array:
	var g := []
	for r in S:
		var row := []
		for c in S:
			var t: BoardTile = grid[r][c]
			if t == null: row.append(0)
			elif t.kind == BoardTile.Kind.GOBLIN: row.append(t.value)
			else: row.append(-1)
		g.append(row)
	return g


func slide_ints(g: Array, dir: StringName) -> Dictionary:
	# returns {g, moved, kills, merges}
	var out := []
	for r in S:
		out.append([0, 0, 0, 0])
	var kills := 0
	var merges := 0
	var moved := false
	for line in S:
		var cells := []
		for k in S:
			cells.append(_coord(line, k, dir))
		var filtered := []
		for p in cells:
			if g[p.x][p.y] != 0:
				filtered.append(g[p.x][p.y])
		var res := [0, 0, 0, 0]
		var idx := 0
		var i := 0
		while i < filtered.size():
			var cur: int = filtered[i]
			var nxt: int = filtered[i + 1] if i + 1 < filtered.size() else 0
			if cur > 0 and nxt > 0 and cur == nxt and cur < 256:
				merges += 1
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
		for k in S:
			var p: Vector2i = cells[k]
			out[p.x][p.y] = res[k]
			if res[k] != g[p.x][p.y]:
				moved = true
	return {"g": out, "moved": moved, "kills": kills, "merges": merges}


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
				follow = maxf(follow, evaluate(s2.g) + s2.kills * 25.0)
		var score: float = follow + s1.kills * 40.0
		if score > best:
			best = score
			best_dir = d
	return best_dir


# ---------------------------------------------------------------- game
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


func play(policy: String, ups: Dictionary, sd: int) -> Dictionary:
	seed(sd)
	var engine := GridEngine.new()
	engine.rng.seed = sd
	var rs := RunState.new()
	rs.reset(&"story", ups)
	var grid: Array = engine.initial_grid(rs).grid
	var st := {
		"seed": sd, "gold_earned": 0, "gold_spent": 0, "chests": 0, "shops": 0,
		"shop_no_room": 0, "shop_gold": [], "shop_affordable": 0, "buys": [],
		"first_horde": -1, "horde_hits": 0, "horde_dmg": 0, "crush_dmg": 0,
		"hp_at": {}, "lvl_at": {}, "goblins_at": {}, "max_rank": 0, "first_rank_at": {},
		"horde_dmg_list": [], "start_gold": rs.gold, "chest_tap_would_softlock": 0, "softlock": "",
	}
	var checkpoints := [15, 30, 45, 50, 60, 75, 100, 150, 200, 300, 400]
	var seen_shops := {}
	var steps := 0
	while not rs.over and steps < MAX_MOVES:
		steps += 1
		# tap chests (free), visit new shops
		for r in S:
			for c in S:
				var t: BoardTile = grid[r][c]
				if t == null: continue
				if t.kind == BoardTile.Kind.CHEST:
					if _goblin_count(grid) == 0:
						st.chest_tap_would_softlock += 1
						continue
					grid[r][c] = null
					rs.gold += GameConfig.CHEST_GOLD_REWARD
					st.gold_earned += GameConfig.CHEST_GOLD_REWARD
					st.chests += 1
				elif t.kind == BoardTile.Kind.SHOP and not seen_shops.has(t.id):
					seen_shops[t.id] = true
					if _visit_shop(rs, ups, st):
						grid[r][c] = null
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
			if engine.is_board_locked(grid) and int(ups.get(&"overcrowdingResist", 0)) > 0:
				var any_poison := false
				for row in grid:
					for t in row:
						if t != null and t.poisoned > 0: any_poison = true
				if not any_poison:
					st.softlock = "thickskin_locked"
					break
		var gold_before := rs.gold
		var hp_before := rs.player_hp
		var res: Dictionary = engine.move(grid, dir, rs, ups)
		grid = res.grid
		if rs.gold > gold_before:
			st.gold_earned += rs.gold - gold_before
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
				&"log":
					if e.key == &"log_shop_appeared":
						st.shops += 1
						st.shop_gold.append(rs.gold)
					elif e.key == &"log_no_room_for_shop":
						st.shop_no_room += 1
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
	st["reason"] = String(rs.over_reason_key) if rs.over else (st.softlock if st.softlock != "" else "cap")
	st["xp"] = rs.run_xp
	st["kills"] = rs.kills
	st["level"] = rs.level
	st["final_gold"] = rs.gold
	st["max_hp"] = rs.player_max_hp
	return st


func _unlocked(ups: Dictionary, id: StringName) -> bool:
	var uid := StringName("unlock" + String(id).substr(0, 1).to_upper() + String(id).substr(1))
	return int(ups.get(uid, 0)) > 0


func _visit_shop(rs: RunState, ups: Dictionary, st: Dictionary) -> bool:
	# mirror ShopPanel._roll_offers
	var available: Array = []
	for item in GoblinDB.SHOP_ITEMS:
		if item.unique and rs.purchased_items.has(item.id):
			continue
		if _unlocked(ups, item.id):
			available.append(item)
	available.shuffle()
	var offers := available.slice(0, mini(3, available.size()))
	var cheapest := 99999
	for it in offers:
		cheapest = mini(cheapest, int(it.cost))
	if rs.gold >= cheapest:
		st.shop_affordable += 1
	var made := false
	var prio := [&"shield", &"fireScroll", &"poison", &"sword"]
	var bought := true
	while bought:
		bought = false
		var want: Array = []
		if rs.player_max_hp - rs.player_hp >= 5:
			want.append(&"healthPotion")
		want.append_array(prio)
		if rs.player_max_hp - rs.player_hp >= 3:
			want.append(&"healthPotion")
		for id in want:
			for it in offers:
				if it.id == id and rs.gold >= int(it.cost) and not (it.unique and rs.purchased_items.has(it.id)):
					rs.gold -= int(it.cost)
					st.gold_spent += int(it.cost)
					rs.apply_item(it.id)
					st.buys.append(String(it.id))
					made = true
					bought = true
					break
			if bought:
				break
	return made


const ORDER := [&"maxHp", &"maxHp", &"unlockHealthPotion", &"maxHp", &"maxHp", &"unlockShield",
	&"attackTimer", &"xpBonus", &"attackTimer", &"startGold", &"unlockSword", &"unlockPoison",
	&"startGold", &"unlockFireScroll", &"startGold", &"powerupFreq", &"powerupFreq", &"baseDamage",
	&"baseDamage", &"baseDamage", &"unlockTorch", &"unlockRope", &"overcrowdingResist"]


func _cost(id: StringName) -> int:
	for up in GoblinDB.PERMANENT_UPGRADES:
		if up.id == id: return int(up.cost)
	return 0


func campaign(policy: String, n_campaigns: int, seed0: int, out: FileAccess) -> void:
	for ci in n_campaigns:
		var ups := {}
		var bank := 0
		var k := 0
		var run := 0
		var bought_at := []
		var wins := []
		var xps := []
		while k < ORDER.size() and run < 1000:
			var res := play(policy, ups, seed0 + ci * 10000 + run)
			run += 1
			bank += int(res.xp)
			xps.append(int(res.xp))
			wins.append(1 if res.won else 0)
			while k < ORDER.size() and bank >= _cost(ORDER[k]):
				bank -= _cost(ORDER[k])
				ups[ORDER[k]] = int(ups.get(ORDER[k], 0)) + 1
				bought_at.append([String(ORDER[k]), run])
				k += 1
		out.store_line(JSON.stringify({"policy": policy, "campaign": ci, "runs": run, "bought_at": bought_at, "wins": wins, "xps": xps}))
