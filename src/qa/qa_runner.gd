class_name QaRunner
extends Node
## Headless e2e scenarios driven through the real UI paths.
## Run: godot --headless -- qa=<scenario>
## Prints "[E2E] PASS/FAIL <label>" lines; exit code 1 on any failure.
## SaveManager uses a separate QA save file; scenarios start with fresh progress.
## QA data is snapshotted and restored without touching the player's real save.

var _main: Control
var _pass := 0
var _fail := 0
var _quiet := false # chaos mode: only failures are printed

var _bak_records: Array = []
var _bak_legacy: Dictionary = {}
var _bak_endless_granted := false
var _bak_lang: StringName = &"es"
var _bak_music := true
var _bak_sfx := true
var _bak_music_volume := 1.0
var _bak_sfx_volume := 1.0
var _bak_run: Dictionary = {}
var _bak_stars: Dictionary = {}
var _bak_tutorial := 0
var _bak_hints: Dictionary = {}
var _bak_milestones: Dictionary = {}
var _bak_skin: StringName = GoblinSkins.DEFAULT
var _bak_endless_scores: Array = []
var _bak_endless_hordes: Array = []


const SCENARIOS: Array[StringName] = [
	&"core",
	&"merge_kill",
	&"chest",
	&"golden",
	&"streak",
	&"shop",
	&"shop_expiry",
	&"rope",
	&"bomb",
	&"legibility",
	&"fire",
	&"gameover",
	&"victory",
	&"endless",
	&"overcrowding",
	&"unlocks",
	&"unlock_notice",
	&"leaderboard",
	&"persistence",
	&"assets",
	&"safe_area",
	&"i18n",
	&"locale_layout",
	&"chaos",
	&"chaos_endless",
	&"menu_cycle",
	&"lang",
	&"clicklang",
	&"swipe_input",
	&"touch_ui",
	&"horde_warning",
	&"info_pages",
	&"audio_settings",
	&"continue",
	&"continue_invalid",
	&"chapters",
	&"chapter_play",
	&"bosses",
	&"tutorial",
	&"first_time_hints",
	&"endless_play",
	&"endless_screens",
	&"switch_items",
]


func run(scenario: StringName, main_ref: Control) -> void:
	_main = main_ref
	_backup_save()
	# Let the initial splash finish attaching before any scenario replaces it.
	await _wait(0.6)
	var selected: Array[StringName] = []
	if scenario == &"all":
		selected.assign(SCENARIOS)
	else:
		selected.append(scenario)
	for current in selected:
		_quiet = false
		SaveManager.classic_records = []
		SaveManager.legacy_unlocks = {}
		SaveManager.endless_granted = false
		SaveManager.saved_run = {}
		SaveManager.chapter_stars = {}
		SaveManager.milestones_done = {}
		SaveManager.selected_skin = GoblinSkins.DEFAULT
		SaveManager.endless_scores = []
		SaveManager.endless_hordes = []
		_silence_hints()
		SaveManager.save()
		if scenario == &"all":
			_main._show_splash()
			await _wait(0.7)
		var passed_before := _pass
		var failed_before := _fail
		await _run_scenario(current)
		await _wait(0.5)
		_restore_save()
		TranslationServer.set_locale(String(_bak_lang))
		print("[E2E] %s => %d passed, %d failed" % [current, _pass - passed_before, _fail - failed_before])
	if scenario == &"all":
		print("[E2E] all => %d passed, %d failed across %d scenarios" % [_pass, _fail, selected.size()])
	AudioManager.stop_all()
	# Give the audio thread time to release MP3 playback before engine teardown.
	await _wait(0.4)
	get_tree().quit(1 if _fail > 0 else 0)


func _run_scenario(scenario: StringName) -> void:
	match scenario:
		&"core": await _s_core()
		&"merge_kill": await _s_merge_kill()
		&"chest": await _s_chest()
		&"golden": await _s_golden()
		&"streak": await _s_streak()
		&"shop": await _s_shop()
		&"shop_expiry": await _s_shop_expiry()
		&"rope": await _s_rope()
		&"bomb": await _s_bomb()
		&"legibility": await _s_legibility()
		&"sprint02_shots": await _s_sprint02_shots()
		&"fire": await _s_fire()
		&"gameover": await _s_gameover()
		&"victory": await _s_victory()
		&"endless": await _s_endless()
		&"overcrowding": await _s_overcrowding()
		&"unlocks": await _s_unlocks()
		&"unlock_notice": await _s_unlock_notice()
		&"leaderboard": await _s_leaderboard()
		&"persistence": _s_persistence()
		&"assets": _s_assets()
		&"safe_area": await _s_safe_area()
		&"i18n": _s_i18n()
		&"locale_layout": await _s_locale_layout()
		&"locale_visuals": await _s_locale_visuals()
		&"store_raw": await _s_store_raw()
		&"chaos": await _s_chaos(&"story")
		&"chaos_endless": await _s_chaos(&"endless")
		&"menu_cycle": await _s_menu_cycle()
		&"lang": await _s_lang()
		&"clicklang": await _s_clicklang()
		&"swipe_input": await _s_swipe_input()
		&"touch_ui": await _s_touch_ui()
		&"horde_warning": await _s_horde_warning()
		&"info_pages": await _s_info_pages()
		&"audio_settings": await _s_audio_settings()
		&"audio_visuals": await _s_audio_visuals()
		&"visual_review": await _s_visual_review()
		&"continue": await _s_continue()
		&"continue_invalid": await _s_continue_invalid()
		&"chapters": await _s_chapters()
		&"chapter_play": await _s_chapter_play()
		&"sprint03_shots": await _s_sprint03_shots()
		&"sprint04_shots": await _s_sprint04_shots()
		&"bosses": await _s_bosses()
		&"tutorial": await _s_tutorial()
		&"first_time_hints": await _s_first_time_hints()
		&"sprint05_shots": await _s_sprint05_shots()
		&"sprint06_shots": await _s_sprint06_shots()
		&"endless_play": await _s_endless_play()
		&"endless_screens": await _s_endless_screens()
		&"sprint07_shots": await _s_sprint07_shots()
		&"switch_items": await _s_switch_items()
		&"sprint08_shots": await _s_sprint08_shots()
		_:
			printerr("[E2E] unknown scenario: %s" % scenario)
			_fail += 1


# ---------------------------------------------------------------------------
# Harness helpers
# ---------------------------------------------------------------------------

func _check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
		if not _quiet:
			print("[E2E] PASS %s" % label)
	else:
		_fail += 1
		printerr("[E2E] FAIL %s" % label)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _start(mode: StringName) -> GameScene:
	var previous: Control = _main._current
	_main._on_mode_selected(mode)
	return await _await_game(previous)


## Starts chapter `n` the way the chapter select does.
func _start_chapter(n: int) -> GameScene:
	var previous: Control = _main._current
	_main._start_chapter(n)
	return await _await_game(previous)


## Waits for the game scene that replaces `previous` (the screen shown when this is called).
func _await_game(previous: Control = _main._current) -> GameScene:
	var tries := 90
	while tries > 0:
		var c: Control = _main._current
		if c != previous and c is GameScene and c._board != null and c._board.get_parent() != null:
			return c
		await get_tree().process_frame
		tries -= 1
	return null


func _goblin(v: int, r: int, c: int, golden := false) -> BoardTile:
	var t := BoardTile.new()
	t.id = randi_range(1000, 999999)
	t.kind = BoardTile.Kind.GOBLIN
	t.value = v
	var st := GoblinDB.goblin_stats(v)
	t.hp = int(st.hp)
	t.max_hp = int(st.max_hp)
	t.row = r
	t.col = c
	t.is_golden = golden
	return t


func _special(kind: BoardTile.Kind, r: int, c: int) -> BoardTile:
	var t := BoardTile.new()
	t.id = randi_range(1000, 999999)
	t.kind = kind
	t.turns_left = GameConfig.CHEST_LIFETIME
	t.row = r
	t.col = c
	return t


func _boss(chapter_id: int, hp: int, r: int, c: int, countdown := 0) -> BoardTile:
	var ch := ChapterData.load_chapter(chapter_id)
	var t := BoardTile.new()
	t.id = randi_range(1000, 999999)
	t.kind = BoardTile.Kind.BOSS
	t.value = chapter_id
	t.hp = hp
	t.max_hp = int(ch.boss.hp)
	t.ability = ch.boss_ability()
	t.turns_left = countdown if countdown > 0 else ch.boss_every()
	t.row = r
	t.col = c
	return t


func _set_board(g: GameScene, tiles: Array) -> void:
	var grid := GridEngine.empty_grid()
	for t in tiles:
		grid[t.row][t.col] = t
	g._grid = grid
	g._board.set_grid(grid)


func _find_panel(g: Node, type_name: String) -> Node:
	for ch in g.get_children():
		if ch.get_class() == type_name or (ch.get_script() != null and ch.is_class("CanvasLayer") and ch.get_script().get_global_name() == type_name):
			return ch
	# class_name scripts report via get_global_name
	for ch in g.get_children():
		if ch.get_script() and String(ch.get_script().get_global_name()) == type_name:
			return ch
	return null


## Scenarios other than the tutorial ones play a profile that has done the tutorial and seen every message, so the
## bubbles never get in the way of what they test.
func _silence_hints() -> void:
	SaveManager.tutorial_step = TutorialGuide.count()
	SaveManager.hints_seen = {}
	for id in Hints.ALL:
		SaveManager.hints_seen[String(id)] = true


## A new player: the whole tutorial ahead, no message seen.
func _fresh_hints() -> void:
	SaveManager.tutorial_step = 0
	SaveManager.hints_seen = {}


func _backup_save() -> void:
	_bak_records = SaveManager.classic_records.duplicate(true)
	_bak_legacy = SaveManager.legacy_unlocks.duplicate(true)
	_bak_endless_granted = SaveManager.endless_granted
	_bak_lang = SaveManager.language
	_bak_music = SaveManager.music_enabled
	_bak_sfx = SaveManager.sfx_enabled
	_bak_music_volume = SaveManager.music_volume
	_bak_sfx_volume = SaveManager.sfx_volume
	_bak_run = SaveManager.saved_run.duplicate(true)
	_bak_stars = SaveManager.chapter_stars.duplicate(true)
	_bak_tutorial = SaveManager.tutorial_step
	_bak_hints = SaveManager.hints_seen.duplicate(true)
	_bak_milestones = SaveManager.milestones_done.duplicate(true)
	_bak_skin = SaveManager.selected_skin
	_bak_endless_scores = SaveManager.endless_scores.duplicate(true)
	_bak_endless_hordes = SaveManager.endless_hordes.duplicate(true)


func _restore_save() -> void:
	SaveManager.classic_records = _bak_records.duplicate(true)
	SaveManager.legacy_unlocks = _bak_legacy.duplicate(true)
	SaveManager.endless_granted = _bak_endless_granted
	SaveManager.language = _bak_lang
	SaveManager.music_enabled = _bak_music
	SaveManager.sfx_enabled = _bak_sfx
	SaveManager.music_volume = _bak_music_volume
	SaveManager.sfx_volume = _bak_sfx_volume
	SaveManager.saved_run = _bak_run.duplicate(true)
	SaveManager.chapter_stars = _bak_stars.duplicate(true)
	SaveManager.tutorial_step = _bak_tutorial
	SaveManager.hints_seen = _bak_hints.duplicate(true)
	SaveManager.milestones_done = _bak_milestones.duplicate(true)
	SaveManager.selected_skin = _bak_skin
	SaveManager.endless_scores = _bak_endless_scores.duplicate(true)
	SaveManager.endless_hordes = _bak_endless_hordes.duplicate(true)
	SaveManager.save()
	AudioManager.apply_settings()


# ---------------------------------------------------------------------------
# Scenarios
# ---------------------------------------------------------------------------

func _s_core() -> void:
	var g := await _start(&"story")
	_check(g != null, "core: game scene starts")
	if g == null:
		return
	var tiles := 0
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			if g._grid[r][c] != null:
				tiles += 1
	_check(tiles >= 2, "core: initial grid spawned %d tiles" % tiles)
	_check(g._hud != null and g._hud._log_box != null, "core: HUD bound")
	for direction in [&"left", &"right", &"up", &"down"]:
		if g._rs.moves_count > 0: break
		g._on_swipe(direction)
	_check(g._rs.moves_count >= 1, "core: a valid opening swipe registers (moves=%d)" % g._rs.moves_count)


func _s_merge_kill() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "merge_kill: boot"); return
	_set_board(g, [_goblin(2, 0, 0), _goblin(2, 0, 1)])
	var gold0: int = g._rs.gold
	g._on_swipe(&"left")
	_check(g._rs.moves_count == 1, "merge_kill: move counted")
	_check(g._rs.kills == 1, "merge_kill: resulting Goblin(4) slain")
	var gold_gained: int = g._rs.gold - gold0
	_check(gold_gained == 4 or gold_gained == 4 + GameConfig.DROP_GOLD_REWARD,
		"merge_kill: base gold plus optional drop (got %d)" % gold_gained)
	_check(g._rs.score >= 4, "merge_kill: score awarded")


func _s_chest() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "chest: boot"); return
	# 1) slide-open still works
	_set_board(g, [_goblin(2, 0, 0), _special(BoardTile.Kind.CHEST, 0, 2)])
	var gold0: int = g._rs.gold
	g._on_swipe(&"left")
	var gained := g._rs.gold - gold0
	_check(gained >= GameConfig.CHEST_GOLD_REWARD, "chest: slide opens +%d gold" % gained)
	# 2) tapping a chest does nothing: it only opens when a goblin is pushed into it
	_set_board(g, [_goblin(2, 0, 0), _special(BoardTile.Kind.CHEST, 3, 3)])
	gold0 = g._rs.gold
	g._on_cell_tapped(3, 3)
	_check(g._rs.gold == gold0, "chest: tap gives no gold")
	_check(g._grid[3][3] != null and g._grid[3][3].kind == BoardTile.Kind.CHEST, "chest: tap leaves it on the board")
	# 3) lifetime: survives CHEST_LIFETIME-1 moves, gone after the last
	g._engine.spawn_enabled = false
	var chest := _special(BoardTile.Kind.CHEST, 0, 3)
	_set_board(g, [_goblin(2, 0, 0), chest])
	g._on_swipe(&"down")
	_check(_count_kind(g._grid, BoardTile.Kind.CHEST) == 1, "chest: alive after move 1")
	g._on_swipe(&"up")
	_check(_count_kind(g._grid, BoardTile.Kind.CHEST) == 1, "chest: alive after move 2")
	g._on_swipe(&"down")
	_check(_count_kind(g._grid, BoardTile.Kind.CHEST) == 0, "chest: vanished after %d moves" % GameConfig.CHEST_LIFETIME)
	g._engine.spawn_enabled = true


func _s_golden() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "golden: boot"); return
	_set_board(g, [_goblin(2, 0, 0, true), _goblin(2, 0, 1)])
	var gold0: int = g._rs.gold
	g._on_swipe(&"left")
	var gained := g._rs.gold - gold0
	# Goblin(4) base gold 4 x10 = 40 (plus possible random drop; require >=40)
	_check(gained >= 40, "golden: x10 gold (got %d)" % gained)


func _s_streak() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "streak: boot"); return
	_set_board(g, [_goblin(2, 0, 0), _goblin(2, 0, 1)])
	g._on_swipe(&"left")
	_check(g._rs.kill_streak == 1, "streak: streak=1 after first kill")
	_set_board(g, [_goblin(2, 1, 0), _goblin(2, 1, 1)])
	g._on_swipe(&"left")
	_check(g._rs.kill_streak == 2, "streak: streak=2 consecutive kills")
	_check(g._hud._streak_banner.visible, "streak: banner shown")


func _s_shop() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "shop: boot"); return
	g._rs.gold = 1000
	# unlock every item for this run so all offers are buyable
	for entry in GoblinDB.STAR_UNLOCKS:
		g._unlocked[entry.id] = true
	_set_board(g, [_special(BoardTile.Kind.SHOP, 0, 0), _goblin(2, 1, 0)])
	g._on_cell_tapped(0, 0)
	await get_tree().process_frame
	var panel: ShopPanel = null
	for ch in g.get_children():
		if ch is ShopPanel:
			panel = ch
	_check(panel != null, "shop: panel opens on tap")
	if panel == null:
		return
	_check(not panel._offers.is_empty(), "shop: offers rolled (%d)" % panel._offers.size())
	var gold0: int = g._rs.gold
	var it: Dictionary = panel._offers[0]
	panel._buy(it)
	_check(g._rs.gold == gold0 - int(it.cost), "shop: gold deducted")
	_check(g._rs.purchased_items.has(it.id), "shop: item applied (%s)" % it.id)
	panel._close()
	await get_tree().process_frame
	_check(not g._modal_open, "shop: modal closed")
	_check(g._grid[0][0] == null, "shop: shopkeeper leaves after purchase")


func _s_shop_expiry() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "shop_expiry: boot"); return
	g._engine.spawn_enabled = false
	var goblin := _goblin(8, 0, 0)
	var shop := _special(BoardTile.Kind.SHOP, 0, 3)
	shop.turns_left = 1
	_set_board(g, [goblin, shop])
	g._on_swipe(&"right")
	await _wait(0.55)
	_check(g._grid[0][3] == goblin, "shop_expiry: goblin enters expired shop cell")
	_check(g._board.view_for(shop.id) == null, "shop_expiry: expired shop has no ghost visual")
	_check(g._board.view_for(goblin.id) != null, "shop_expiry: replacement goblin stays visible")
	_check(g._board._views.size() == _count_tiles(g._grid), "shop_expiry: visual count matches grid")
	# A living shop must remain tappable after a slide updates its coordinates.
	shop = _special(BoardTile.Kind.SHOP, 0, 3)
	_set_board(g, [shop, _goblin(8, 1, 3)])
	g._on_swipe(&"left")
	await _wait(0.4)
	await _touch_tap(g._board.global_position + g._board.cell_center(0, 0))
	var panel := _find_panel(g, "ShopPanel") as ShopPanel
	_check(panel != null, "shop_expiry: moved shop opens at its visible position")
	if panel:
		panel._close()


func _s_rope() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "rope: boot"); return
	g._rs.rope_count = 1
	_set_board(g, [_goblin(8, 0, 0)])
	g._on_rope_button()
	_check(g._board.rope_mode, "rope: mode activated")
	g._on_cell_tapped(0, 0)
	_check(g._rope_selected == Vector2i(0, 0), "rope: tile selected")
	g._on_cell_tapped(2, 2)
	_check(g._grid[2][2] != null and g._grid[2][2].value == 8, "rope: tile relocated")
	_check(g._grid[0][0] == null, "rope: origin cleared")
	_check(g._rs.rope_count == 0, "rope: consumed")
	_check(not g._board.rope_mode, "rope: mode exited")
	_check(g._rs.moves_count == 0, "rope: not a move (no spawn/attack)")


func _s_bomb() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "bomb: boot"); return
	g._engine.spawn_enabled = false
	g._rs.bomb_count = 2
	var target := _goblin(8, 1, 1)       # hp 4
	var side := _goblin(2, 1, 2)         # hp 1: dies from the splash
	var other := _goblin(16, 3, 3)
	_set_board(g, [target, side, other, _special(BoardTile.Kind.CHEST, 0, 0)])
	g._post_move()
	_check(g._hud._bomb_btn.visible and not g._hud._bomb_btn.disabled, "bomb: the HUD button is there with a bomb in the bag")
	g._hud._bomb_btn.pressed.emit()
	_check(g._board.bomb_mode, "bomb: pressing the button arms it")
	var moves0 := g._rs.moves_count
	g._on_swipe(&"left")
	_check(g._rs.moves_count == moves0, "bomb: swipes are ignored while aiming")
	g._on_cell_tapped(2, 2)
	_check(g._board.bomb_mode and g._bomb_selected == Vector2i(-1, -1), "bomb: tapping an empty cell aims nowhere")
	g._on_cell_tapped(0, 0)
	_check(g._board.bomb_mode and g._bomb_selected == Vector2i(-1, -1) and g._rs.bomb_count == 2, "bomb: a chest is not a target")
	g._on_cell_tapped(1, 1)
	_check(g._bomb_selected == Vector2i(1, 1) and g._board.bomb_selected == Vector2i(1, 1) and g._rs.bomb_count == 2, "bomb: first tap on a goblin only aims")
	g._on_cell_tapped(1, 1)
	_check(g._rs.bomb_count == 1 and not g._board.bomb_mode, "bomb: second tap detonates and leaves the aim")
	_check(target.hp == 1 and g._grid[1][2] == null and other.hp == 8, "bomb: 3 to the target, the splash killed the neighbour, the far one is fine")
	_check(g._rs.kills == 1, "bomb: the kill counts")
	_check(g._rs.moves_count == moves0, "bomb: not a move")
	await _wait(0.5)
	# Cancel with the button; no bomb lost.
	g._hud._bomb_btn.pressed.emit()
	_check(g._board.bomb_mode, "bomb: armed again")
	g._hud._bomb_btn.pressed.emit()
	_check(not g._board.bomb_mode and g._rs.bomb_count == 1, "bomb: pressing again cancels without spending")
	# Arming the bomb leaves rope mode and vice versa.
	g._rs.rope_count = 1
	g._on_rope_button()
	g._hud._bomb_btn.pressed.emit()
	_check(g._board.bomb_mode and not g._board.rope_mode, "bomb: arming it drops rope mode")
	g._on_rope_button()
	_check(g._board.rope_mode and not g._board.bomb_mode, "bomb: rope drops bomb mode")
	g._on_rope_button()
	# No bombs: the button is disabled.
	g._rs.bomb_count = 0
	g._post_move()
	_check(g._hud._bomb_btn.disabled, "bomb: no bombs, the button is off")


## Sprint 02: HP on every goblin, the forecast in the HUD, the strike lines at the horde hit.
func _s_legibility() -> void:
	var g := await _start_chapter(1)   # cap 3, a horde every 28 moves
	if g == null: _check(false, "legibility: boot"); return
	g._engine.spawn_enabled = false
	var tiles: Array = []
	var i := 0
	for rank in GoblinDB.STATS:
		tiles.append(_goblin(rank, i / 4, i % 4))
		i += 1
	tiles[1].hp = 1
	_set_board(g, tiles)
	g._post_move()
	await _wait(0.3)
	var ok := true
	for t in tiles:
		var v: TileView = g._board.view_for(t.id)
		ok = ok and v != null and v._hp_label != null and v._hp_label.visible and v._hp_label.text == str(t.hp) and v._hp_bg.visible
	_check(ok, "legibility: every goblin shows its HP number and bar, no torch needed")
	_check(g._board.view_for(tiles[1].id)._hp_label.text == "1" and g._board.view_for(tiles[7].id)._hp_label.text == str(GoblinDB.STATS[256].hp), "legibility: HP follows the tile (damaged 4, full 256)")

	# Forecast: 8 goblins, sum above the first hit's cap of 3.
	var f: Dictionary = g._rs.forecast_horde(g._grid)
	_check(int(f.capped) == 3 and int(f.sum) > 3, "legibility: the board is above the cap (%d -> %d)" % [int(f.sum), int(f.capped)])
	var mpa: int = g._rs.moves_per_attack()
	g._rs.moves_count = 5
	g._post_move()
	_check(g._hud._moves_left.text == tr(&"hordeCountdown").format({"count": mpa - 5}) and g._hud._forecast_label.text == "-3" and g._hud._forecast_label.visible, "legibility: the forecast piece shows the capped damage")
	g._rs.damage_reduction = 1
	g._post_move()
	_check(g._hud._forecast_label.text == "-2", "legibility: ... and the shield")
	g._rs.damage_reduction = 9
	g._post_move()
	_check(g._hud._forecast_label.text == "0" and g._hud._forecast_label.visible, "legibility: a shield that stops it all shows 0")
	g._rs.damage_reduction = 0
	var board_before: Array = g._grid
	g._grid = GridEngine.empty_grid()
	g._post_move()
	_check(not g._hud._forecast_label.visible and not g._hud._forecast_heart.visible, "legibility: no goblins, no forecast")
	g._grid = board_before
	g._post_move()
	g._rs.damage_reduction = 0
	# The real hit: the move that closes the interval. The bar holds its value until the lines land.
	g._rs.moves_count = mpa - 1
	g._post_move()
	var hp0 := g._rs.player_hp
	var predicted := int(g._rs.forecast_horde(g._grid).damage)
	g._on_swipe(&"down")   # both rows are full to the left: only down slides, and merges nothing
	_check(hp0 - g._rs.player_hp == predicted, "legibility: the hit takes exactly the predicted %d" % predicted)
	_check(g._strike_parent.get_child_count() == 1, "legibility: the strike lines are drawn")
	_check(int(g._hud._hp_bar.value) == hp0, "legibility: the HP bar still shows the old HP while the lines travel")
	await _wait(HordeStrike.DURATION + 0.4)
	_check(g._strike_parent.get_child_count() == 0 and int(g._hud._hp_bar.value) == g._rs.player_hp, "legibility: the lines leave and the bar drops")
	# A full shield turns the hit into a block: lines too, no damage.
	g._rs.reset(&"story")
	g._rs.damage_reduction = 9
	g._rs.moves_count = 14
	_set_board(g, [_goblin(2, 0, 3), _goblin(4, 1, 3)])
	var hp1 := g._rs.player_hp
	g._on_swipe(&"left")
	_check(g._rs.player_hp == hp1 and g._strike_parent.get_child_count() == 1, "legibility: a blocked hit still shows its lines, with 0 damage")
	await _wait(HordeStrike.DURATION + 0.4)


## Visual QA for sprint 02. Windowed run (no --headless):
##   GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint02_shots shot_dir=build/shots/sprint02b
func _s_sprint02_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint02b")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	TranslationServer.set_locale("es")
	var g := await _start(&"story")
	if g == null: _check(false, "shots: boot"); return
	g._engine.spawn_enabled = false
	g._unlocked[&"bomb"] = true
	g._rs.bomb_count = 1
	# Ranks 2..128 plus a hurt 64 and a hurt 16: the HP number on every tile.
	var tiles: Array = [_goblin(2, 0, 0), _goblin(4, 0, 1), _goblin(8, 0, 2), _goblin(16, 0, 3),
		_goblin(32, 1, 0), _goblin(64, 1, 1), _goblin(128, 1, 2), _goblin(64, 1, 3),
		_goblin(8, 2, 0), _goblin(16, 2, 1), _goblin(2, 3, 3)]
	tiles[7].hp = 9
	tiles[9].hp = 3
	tiles[8].hp = 1
	_set_board(g, tiles)
	g._rs.moves_count = 5
	g._post_move()
	await _shot(folder, "01_hp_ranks_and_forecast")
	g._rs.moves_count = 12
	g._post_move()
	await _shot(folder, "02_forecast_warning")
	g._rs.moves_count = 14
	g._post_move()
	await _shot(folder, "03_forecast_next_move")
	TranslationServer.set_locale("de")
	g._post_move()
	await _shot(folder, "03_forecast_next_move_de")
	TranslationServer.set_locale("es")
	g._post_move()
	# The strike, frozen halfway and landed.
	var f: Dictionary = g._rs.forecast_horde(g._grid)
	g._rs.player_hp -= int(f.damage)
	g._play_horde_strike({"type": &"horde_attack", "damage": f.damage, "hits": f.hits, "sum": f.sum, "cap": f.cap, "capped": f.capped})
	var strike: HordeStrike = g._strike_parent.get_child(0)
	strike.seek(0.22)
	await _shot(folder, "04_strike_traveling")
	strike.seek(0.62)   # lands: the bar drops to 17/20 and flashes
	await _shot(folder, "05_strike_landed", 0.06)
	strike.queue_free()
	g._rs.player_hp = g._rs.player_max_hp
	g._post_move()
	# A hit with no cap: two goblins, sum 2.
	var few: Array = [_goblin(2, 0, 1), _goblin(4, 2, 3)]
	_set_board(g, few)
	g._rs.moves_count = 14
	g._post_move()
	var f2: Dictionary = g._rs.forecast_horde(g._grid)
	g._rs.player_hp -= int(f2.damage)
	g._play_horde_strike({"type": &"horde_attack", "damage": f2.damage, "hits": f2.hits, "sum": f2.sum, "cap": f2.cap, "capped": f2.capped})
	strike = g._strike_parent.get_child(g._strike_parent.get_child_count() - 1)
	strike.seek(0.62)
	await _shot(folder, "11_strike_no_cap", 0.06)
	strike.queue_free()
	g._rs.player_hp = g._rs.player_max_hp
	_set_board(g, tiles)
	g._rs.moves_count = 14
	g._post_move()
	# Bomb: choose, aim, blast.
	g._on_bomb_button()
	await _shot(folder, "06_bomb_choose")
	g._on_cell_tapped(2, 1)   # the 16 (3 hp) dies, so does the 8 (1 hp) beside it: skulls
	await _shot(folder, "07_bomb_aim")
	g._on_cell_tapped(2, 1)
	await _wait(0.16)
	await _shot(folder, "08_bomb_blast")
	await _wait(0.8)
	await _shot(folder, "09_bomb_after")
	# Shop with the Bomb in it.
	var panel := ShopPanel.new()
	g._rs.gold = 300
	panel.open(g._rs, g._unlocked, g, [&"bomb", &"sword", &"healthPotion"])
	await _shot(folder, "10_shop_with_bomb")
	panel._close()


func _shot(folder: String, name: String, wait := 0.3) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	_check(get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png")) == OK, "shots: " + name)


func _s_fire() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "fire: boot"); return
	g._rs.fire_scroll_active = true
	var victim := _goblin(8, 0, 0)  # hp 4 -> survives 1 AoE damage
	_set_board(g, [victim, _goblin(2, 1, 0), _goblin(2, 1, 1)])
	g._on_swipe(&"left")
	var found: BoardTile = null
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = g._grid[r][c]
			if t != null and t.id == victim.id:
				found = t
	_check(found == null or found.hp < 4, "fire: AoE damaged/killed neighbor")
	_check(g._rs.fire_scroll_active, "fire: scroll stays passive")


func _s_gameover() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "gameover: boot"); return
	# tiles placed at the right edge so the swipe actually moves them
	_set_board(g, [_goblin(2, 0, 3), _goblin(4, 1, 3)])
	g._rs.player_hp = 1
	g._rs.moves_count = g._rs.moves_per_attack() - 1
	g._on_swipe(&"left")
	_check(g._rs.over, "gameover: horde kills player")
	_check(not g._rs.won, "gameover: not a win")
	await _wait(1.1)
	var panel: GameOverPanel = null
	for ch in g.get_children():
		if ch is GameOverPanel:
			panel = ch
	_check(panel != null, "gameover: panel opens")
	if panel == null:
		return
	panel.restart.emit()
	await _wait(0.5)
	_check(not g._rs.over and g._rs.moves_count == 0, "gameover: restart resets run")
	_check(g._hud.get_child_count() == 4, "gameover: HUD not duplicated (children=%d)" % g._hud.get_child_count())


func _s_victory() -> void:
	var records0: int = SaveManager.classic_records.size()
	# A Goblin(256) wins nothing by itself any more: the chapter's objective does.
	var plain := await _start(&"story")
	if plain == null: _check(false, "victory: boot"); return
	_set_board(plain, [_goblin(128, 0, 0), _goblin(128, 0, 1)])
	plain._on_swipe(&"right")
	_check(not plain._rs.won and not plain._rs.over, "victory: creating a Goblin(256) no longer wins")
	# Chapter 1: the 45th kill wins it.
	var g := await _start_chapter(1)
	if g == null: _check(false, "victory: chapter boot"); return
	g._rs.kills = 44
	_set_board(g, [_goblin(2, 0, 0), _goblin(2, 0, 1)])
	g._on_swipe(&"right")
	_check(not g._rs.won and g._rs.boss_phase == RunState.BOSS_ALIVE, "victory: the objective brings the boss, it does not win by itself")
	# Killing the boss is what wins and ends the run.
	var boss := GridEngine.find_boss(g._grid)
	g._skip_intro()
	boss.hp = 2
	boss.row = 1
	boss.col = 3
	_set_board(g, [boss, _goblin(2, 2, 2), _goblin(2, 2, 3)])
	g._on_swipe(&"right")
	_check(g._rs.won and g._rs.over, "victory: killing the boss wins the chapter and ends the run")
	_check(SaveManager.classic_records.size() == records0, "victory: a win adds nothing to the classic table")
	_check(SaveManager.chapter_won(1) and SaveManager.chapter_best_stars(1) == g._rs.chapter_stars(), "victory: the stars are recorded")
	_check(not SaveManager.has_saved_run(), "victory: a won run leaves nothing to continue")
	await _wait(1.8)
	var panel: GameOverPanel = null
	for ch in g.get_children():
		if ch is GameOverPanel:
			panel = ch
	_check(panel != null, "victory: summary panel opens")


func _s_endless() -> void:
	var g := await _start(&"endless")
	if g == null: _check(false, "endless: boot"); return
	_set_board(g, [_goblin(128, 0, 0), _goblin(128, 0, 1)])
	g._on_swipe(&"right")
	_check(not g._rs.won, "endless: 256 does not end the run")
	_check(not g._rs.over, "endless: run continues")


func _s_overcrowding() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "overcrowding: boot"); return
	var tiles: Array = []
	var vals := [2, 4, 8, 16]
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			tiles.append(_goblin(vals[(r + c) % 4], r, c))
	# diagonal checkerboard keeps every orthogonal neighbor different -> no moves
	_set_board(g, tiles)
	var hp0: int = g._rs.player_hp
	g._on_swipe(&"left")
	_check(g._rs.player_hp == hp0 - GameConfig.OVERCROWDING_DAMAGE,
		"overcrowding: locked board costs %d hp" % GameConfig.OVERCROWDING_DAMAGE)


func _s_unlocks() -> void:
	await _wait(0.8)
	var splash: Control = _main._current
	_check(splash is SplashScreen, "unlocks: on splash")
	# A player with 2 stars: Potion and Sword are open, the Shield (2) too; Bomb (3), Poison (4), Rope (5), Fire Scroll (7) are not.
	SaveManager.chapter_stars = {1: 2}
	var button := _find_button(splash, "UnlocksButton")
	_check(button != null, "unlocks: the menu has the Unlocks button")
	var panel := UnlocksPanel.new()
	panel.open(splash)
	await get_tree().process_frame
	_check(panel.find_child("UnlockRow_healthPotion", true, false) != null and panel.find_child("UnlockRow_fireScroll", true, false) != null, "unlocks: every item has a row")
	var rows := UnlocksPanel.listing()
	_check(rows.map(func(r): return r.id) == [&"healthPotion", &"sword", &"shield", &"bomb", &"poison", &"rope", &"fireScroll"], "unlocks: the rows follow the star order")
	var states := {}
	for row in rows:
		var node := panel.find_child("UnlockRow_%s" % row.id, true, false)
		var state := node.find_child("State", true, false) as HBoxContainer
		states[row.id] = state.get_child_count()   # open: just the word; closed: lock, "N to go", star
	_check(states[&"healthPotion"] == 1 and states[&"sword"] == 1 and states[&"shield"] == 1, "unlocks: Potion, Sword and the Shield (2 stars) show as open")
	_check(states[&"bomb"] == 3 and states[&"fireScroll"] == 3, "unlocks: the Bomb and the Fire Scroll show as closed with the stars missing")
	var stars_row := panel.find_child("UnlocksStars", true, false)
	_check(stars_row != null and (stars_row.get_child(1) as Label).text.contains("2"), "unlocks: the screen shows the total of stars earned")
	_check(panel.find_child("UnlocksScroll", true, false) is ScrollContainer, "unlocks: the list scrolls")
	panel.queue_free()
	# Stars are earned, never spent: opening the screen, or the shop, changes nothing.
	_check(SaveManager.total_stars() == 2, "unlocks: the total is still 2 after looking")
	# Items kept from the old profile show as open without the stars.
	SaveManager.legacy_unlocks = {"bomb": true}
	panel = UnlocksPanel.new()
	panel.open(splash)
	await get_tree().process_frame
	var kept := panel.find_child("UnlockRow_bomb", true, false).find_child("State", true, false) as HBoxContainer
	_check(kept.get_child_count() == 1, "unlocks: an item kept from the old profile is open with 2 stars")
	panel.queue_free()


## Winning a chapter that crosses a star number announces the new item on the result screen.
func _s_unlock_notice() -> void:
	SaveManager.chapter_stars = {2: 1}   # 1 star in the bag: the win of chapter 1 brings the total to 2 or more
	var g := await _start_chapter(1)
	if g == null: _check(false, "unlock notice: boot"); return
	_win_chapter_1(g)
	_check(g._rs.won, "unlock notice: chapter 1 is won")
	_check(g._stars_result.get("unlocked", []).has(&"shield"), "unlock notice: the win reports the Shield as new (total %d)" % SaveManager.total_stars())
	await _wait(1.8)
	var panel: GameOverPanel = null
	for ch in g.get_children():
		if ch is GameOverPanel:
			panel = ch
	_check(panel != null, "unlock notice: the result panel opens")
	if panel != null:
		_check(panel.find_child("UnlockNotice", true, false) != null and panel.find_child("Unlocked_shield", true, false) != null, "unlock notice: the result names the Shield")
	_check(SaveManager.item_unlocked(&"shield"), "unlock notice: the Shield is open in the profile")
	# The next run's shop can offer it.
	g._ready_run()
	await _wait(0.3)
	_check(g._unlocked.has(&"shield"), "unlock notice: the next run has the Shield open")


## Plays chapter 1 to the end on a prepared board: the 45th kill brings the boss and one fusion beside it kills it.
func _win_chapter_1(g: GameScene) -> void:
	g._rs.kills = 44
	_set_board(g, [_goblin(2, 0, 0), _goblin(2, 0, 1)])
	g._on_swipe(&"right")
	var boss := GridEngine.find_boss(g._grid)
	g._skip_intro()
	boss.hp = 2
	boss.row = 1
	boss.col = 3
	_set_board(g, [boss, _goblin(2, 2, 2), _goblin(2, 2, 3)])
	g._on_swipe(&"right")


func _s_leaderboard() -> void:
	await _wait(0.8)
	var splash: Control = _main._current
	# With nothing in any table: the Endless empty message, and no classic section.
	var empty_panel := LeaderboardPanel.new()
	empty_panel.open(splash)
	await get_tree().process_frame
	_check(empty_panel.find_child("EndlessEmpty", true, false) != null, "leaderboard: with no Endless runs it says so")
	_check(empty_panel.find_child("ClassicTitle", true, false) == null, "leaderboard: the classic table is hidden while it is empty")
	empty_panel.queue_free()
	await get_tree().process_frame
	# With the classic table filled it shows again, read-only.
	SaveManager.classic_records = [{"score": 999, "kills": 9, "xp": 9, "time": 42, "date": "qa"}]
	var panel := LeaderboardPanel.new()
	panel.open(splash)
	await get_tree().process_frame
	_check(panel.get_child_count() > 0, "leaderboard: panel builds")
	_check(panel.find_child("ClassicTitle", true, false) != null, "leaderboard: the classic section shows when it has entries")
	_check(SaveManager.classic_records.size() == 1 and not SaveManager.has_method("add_leaderboard_entry"), "leaderboard: the classic table is read-only")
	panel.queue_free()
	SaveManager.classic_records = []


func _s_persistence() -> void:
	SaveManager.chapter_stars = {1: 3, 2: 1}
	SaveManager.legacy_unlocks = {"rope": true}
	SaveManager.endless_granted = true
	SaveManager.classic_records = [{"score": 5, "kills": 1, "xp": 0, "time": 9, "date": "qa"}]
	SaveManager.language = &"en"
	SaveManager.music_enabled = false
	SaveManager.save()
	# corrupt memory, reload from disk
	SaveManager.chapter_stars = {}
	SaveManager.legacy_unlocks = {}
	SaveManager.endless_granted = false
	SaveManager.classic_records = []
	SaveManager.language = &"es"
	SaveManager.music_enabled = true
	SaveManager.load_all()
	_check(SaveManager.total_stars() == 4 and SaveManager.chapter_best_stars(1) == 3, "persist: stars round-trip")
	_check(SaveManager.legacy_unlocks == {"rope": true} and SaveManager.endless_granted, "persist: kept items and Endless round-trip")
	_check(SaveManager.classic_records.size() == 1 and SaveManager.profile_version == 2, "persist: the classic table round-trips")
	_check(SaveManager.language == &"en", "persist: language round-trips")
	_check(SaveManager.music_enabled == false, "persist: music flag round-trips")


func _s_assets() -> void:
	var sfx := DirAccess.get_files_at("res://assets/audio/sfx")
	_check(sfx.size() >= 17, "assets: %d sfx files" % sfx.size())
	var bad := 0
	for f in sfx:
		if f.ends_with(".wav") and load("res://assets/audio/sfx/" + f) == null:
			bad += 1
	_check(bad == 0, "assets: all sfx wavs load")
	var vars := DirAccess.get_files_at("res://assets/sprites/variants")
	var pngs: Array = []
	for f in vars:
		if String(f).ends_with(".png"):
			pngs.append(f)
	_check(pngs.size() == 31, "assets: %d variant sprites" % pngs.size())
	bad = 0
	for f in pngs:
		if load("res://assets/sprites/variants/" + f) == null:
			bad += 1
	_check(bad == 0, "assets: all variants load")
	var items := DirAccess.get_files_at("res://assets/sprites/items")
	var item_count := 0
	bad = 0
	for f in items:
		if String(f).ends_with(".png"):
			item_count += 1
			var texture := load("res://assets/sprites/items/" + f) as Texture2D
			if texture == null or texture.get_width() != 32 or texture.get_height() != 32:
				bad += 1
	_check(item_count == 7 and bad == 0, "assets: 7 pixel items load")
	var ui := DirAccess.get_files_at("res://assets/sprites/ui")
	var ui_count := 0
	bad = 0
	for f in ui:
		if String(f).ends_with(".png"):
			ui_count += 1
			if load("res://assets/sprites/ui/" + f) == null:
				bad += 1
	_check(ui_count >= 51 and bad == 0, "assets: at least 51 UI and particle textures load")
	var animated := DirAccess.get_files_at("res://assets/sprites/animated")
	var animated_count := 0
	bad = 0
	for f in animated:
		if String(f).ends_with(".png"):
			animated_count += 1
			var texture := load("res://assets/sprites/animated/" + f) as Texture2D
			if texture == null or texture.get_width() != (228 if String(f).begins_with("variant_") else 192):
				bad += 1
	_check(animated_count == 39 and bad == 0, "assets: 39 six-frame goblin sheets load")
	var vfx := DirAccess.get_files_at("res://assets/sprites/vfx")
	var vfx_count := 0
	bad = 0
	for f in vfx:
		if String(f).ends_with(".png"):
			vfx_count += 1
			var texture := load("res://assets/sprites/vfx/" + f) as Texture2D
			if texture == null or texture.get_width() != 96 or texture.get_height() != 16:
				bad += 1
	_check(vfx_count == 5 and bad == 0, "assets: 5 six-frame VFX sheets load")
	var icons := DirAccess.get_files_at("res://assets/sprites/app_icons")
	var icon_count := 0
	bad = 0
	for f in icons:
		if String(f).ends_with(".png"):
			icon_count += 1
			var texture := load("res://assets/sprites/app_icons/" + f) as Texture2D
			var size := int(String(f).get_basename().get_slice("_", String(f).get_basename().get_slice_count("_") - 1))
			if texture == null or texture.get_width() != size or texture.get_height() != size:
				bad += 1
	_check(icon_count == 17 and bad == 0, "assets: 17 platform icon textures load at target sizes")
	_check(load("res://assets/audio/music/menu-theme.mp3") != null, "assets: menu music loads")
	_check(load("res://assets/audio/music/background-theme.mp3") != null, "assets: game music loads")


func _s_safe_area() -> void:
	await _wait(0.5)
	var viewport := _main.get_viewport_rect().size
	_main._apply_safe_area_rect(Rect2i(12, 48, 365, 772), Vector2i(393, 852))
	await get_tree().process_frame
	var content: Control = _main._content
	_check(_main._current.get_parent() == content, "safe_area: screen is inside safe content")
	_check(is_equal_approx(content.offset_left, 12.0 * viewport.x / 393.0), "safe_area: left inset affects screen")
	_check(is_equal_approx(content.offset_top, 48.0 * viewport.y / 852.0), "safe_area: top inset affects screen")
	_check(is_equal_approx(content.offset_right, -16.0 * viewport.x / 393.0), "safe_area: right inset affects screen")
	_check(is_equal_approx(content.offset_bottom, -32.0 * viewport.y / 852.0), "safe_area: bottom inset affects screen")
	_check(is_equal_approx(content.position.y, content.offset_top), "safe_area: layout moves below top inset")
	_main._apply_safe_area_rect(Rect2i(0, 24, 360, 752), Vector2i(360, 800))
	_check(is_equal_approx(content.offset_top, 24.0 * viewport.y / 800.0)
		and is_equal_approx(content.offset_bottom, -24.0 * viewport.y / 800.0),
		"safe_area: Android-sized display scales both insets")
	_main._apply_safe_area_rect(Rect2i(Vector2i.ZERO, Vector2i(393, 852)), Vector2i(393, 852))
	_check(content.offset_top == 0.0 and content.offset_bottom == 0.0, "safe_area: zero inset restores full screen")


func _s_menu_cycle() -> void:
	var g := await _start(&"story")
	if g == null:
		_check(false, "menu_cycle: boot")
		return
	for d in [&"left", &"right", &"up", &"down"]:
		if g._rs.moves_count > 0:
			break
		g._on_swipe(d)
	_check(g._rs.moves_count >= 1, "menu_cycle: game running")
	g.menu_requested.emit()
	await _wait(0.8)
	_check(_main._current is SplashScreen, "menu_cycle: back at splash")
	var g2 := await _start(&"endless")
	_check(g2 != null and g2 != g, "menu_cycle: second game is a fresh scene")
	if g2 != null:
		_check(g2._rs.mode == &"endless", "menu_cycle: endless mode set")
		_check(g2._rs.moves_count == 0, "menu_cycle: fresh run state")


func _find_button(n: Node, prefix: String) -> Button:
	for c in n.get_children():
		if c is Button and (String(c.text).begins_with(prefix) or String(c.name) == prefix):
			return c
		var r := _find_button(c, prefix)
		if r:
			return r
	return null


func _s_lang() -> void:
	await _wait(0.6)
	_check(_main._current is SplashScreen, "lang: splash is current")
	for locale in GameLocale.NAMES:
		var button := _find_button(_main._current, "LanguageButton")
		_check(button != null, "lang: language button exists")
		if button == null: return
		var before := SaveManager.language
		button.pressed.emit()
		await get_tree().process_frame
		var picker := _find_panel(_main._current, "LanguagePanel") as LanguagePanel
		_check(picker != null and SaveManager.language == before, "lang: opening picker preserves language")
		if picker == null: return
		var current := _find_button(picker, "Locale_" + String(before))
		_check(current != null and current.button_pressed, "lang: current language is selected")
		_find_button(picker, "Locale_" + String(locale)).pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		_check(SaveManager.language == locale and TranslationServer.get_locale() == String(locale), "lang: applies " + String(locale))
		SaveManager.load_all()
		_check(SaveManager.language == locale, "lang: survives disk reload " + String(locale))
		var rebuilt := _find_button(_main._current, "LanguageButton")
		_check(rebuilt != null and rebuilt.text == GameLocale.NAMES[locale], "lang: shows native name " + String(locale))
		_check(_find_panel(_main._current, "LanguagePanel") == null, "lang: selection closes picker")
	var before := SaveManager.language
	_find_button(_main._current, "LanguageButton").pressed.emit()
	await get_tree().process_frame
	var picker := _find_panel(_main._current, "LanguagePanel")
	_find_button(picker, "CloseButton").pressed.emit()
	await get_tree().process_frame
	_check(SaveManager.language == before, "lang: closing without a selection preserves language")


func _s_clicklang() -> void:
	await _wait(0.6)
	var button := _find_button(_main._current, "LanguageButton")
	_check(button != null, "clicklang: language button exists")
	if button == null: return
	var scroll := _main._current.find_child("MenuScroll", true, false) as ScrollContainer
	scroll.ensure_control_visible(button)
	await _wait(0.1)
	var pos := get_viewport().get_screen_transform() * button.get_global_rect().get_center()
	Input.parse_input_event(_mouse_at(pos, true))
	await get_tree().process_frame
	Input.parse_input_event(_mouse_at(pos, false))
	await _wait(0.1)
	var picker := _find_panel(_main._current, "LanguagePanel")
	_check(picker != null, "clicklang: real mouse click opens picker")
	if picker == null: return
	var target := &"fr" if SaveManager.language != &"fr" else &"pt_BR"
	var choice := _find_button(picker, "Locale_" + String(target))
	await _touch_tap(choice.get_global_rect().get_center())
	_check(SaveManager.language == target, "clicklang: native touch selects " + String(target))
	_check(_find_panel(_main._current, "LanguagePanel") == null, "clicklang: native selection dismisses picker")


func _mouse_at(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _s_swipe_input() -> void:
	# Real-input path: a physical mouse drag on the board must reach
	# _gui_input — decorative children must not eat it (mouse_filter).
	var g := await _start(&"story")
	_check(g != null, "swipe_input: game started")
	if g == null:
		return
	await get_tree().process_frame
	var got_swipe := [false]
	var got_tap := [Vector2i(-9, -9)]
	g._board.swiped.connect(func(_d: StringName): got_swipe[0] = true)
	g._board.cell_tapped.connect(func(r: int, c: int): got_tap[0] = Vector2i(r, c))
	var rect := g._board.get_global_rect()
	var xf := get_viewport().get_screen_transform()
	var p0: Vector2 = xf * rect.get_center()
	var p1: Vector2 = xf * (rect.get_center() + Vector2(90, 0))
	Input.parse_input_event(_mouse_at(p0, true))
	await get_tree().process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = p1
	motion.relative = p1 - p0
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(motion)
	await get_tree().process_frame
	Input.parse_input_event(_mouse_at(p1, false))
	await get_tree().process_frame
	await get_tree().process_frame
	_check(got_swipe[0], "swipe_input: mouse drag emits swiped")
	# plain click on the board -> cell_tapped
	Input.parse_input_event(_mouse_at(p0, true))
	await get_tree().process_frame
	Input.parse_input_event(_mouse_at(p0, false))
	await get_tree().process_frame
	await get_tree().process_frame
	_check(got_tap[0].x >= 0, "swipe_input: mouse click emits cell_tapped %s" % got_tap[0])


func _touch_event(pos: Vector2, pressed: bool, index := 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = get_viewport().get_screen_transform() * pos
	event.pressed = pressed
	event.index = index
	return event


func _touch_tap(pos: Vector2) -> void:
	Input.parse_input_event(_touch_event(pos, true))
	await get_tree().process_frame
	Input.parse_input_event(_touch_event(pos, false))
	await get_tree().process_frame
	await get_tree().process_frame


func _touch_drag(from: Vector2, to: Vector2) -> void:
	Input.parse_input_event(_touch_event(from, true))
	await get_tree().process_frame
	var previous := from
	for step in range(1, 9):
		var pos := from.lerp(to, step / 8.0)
		var drag := InputEventScreenDrag.new()
		var xf := get_viewport().get_screen_transform()
		drag.position = xf * pos
		drag.relative = xf.basis_xform(pos - previous)
		Input.parse_input_event(drag)
		previous = pos
		await get_tree().process_frame
	Input.parse_input_event(_touch_event(to, false))
	await get_tree().process_frame
	await get_tree().process_frame


func _s_touch_ui() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "touch_ui: boot"); return
	await _wait(0.4)
	# Exercise native ScreenTouch delivery through viewport hit testing.
	var shop := _special(BoardTile.Kind.SHOP, 1, 1)
	_set_board(g, [shop, _goblin(2, 3, 0)])
	await get_tree().process_frame
	var shop_pos := g._board.global_position + g._board.cell_center(1, 1)
	var before := g._rs.moves_count
	await _touch_tap(shop_pos)
	var panel := _find_panel(g, "ShopPanel") as ShopPanel
	_check(panel != null and g._modal_open, "touch_ui: native tap on lilac tile opens shop")
	_check(g._rs.moves_count == before, "touch_ui: opening shop does not spend a move")
	if panel:
		panel._unlocked = {&"bomb": true}
		panel._rs.purchased_items.clear()
		for i in 12:
			panel._roll_offers()
			_check(panel._offers.any(func(it: Dictionary): return it.id == &"bomb"), "touch_ui: unlocked stock is offered")
		panel._close()
		await get_tree().process_frame
		_check(g._grid[1][1] == shop, "touch_ui: closing without buying preserves shop")
	# A swipe between tap distance and early-commit distance must work on release.
	var swipes: Array[StringName] = []
	g._board.swiped.connect(func(dir: StringName): swipes.append(dir))
	var start := g._board.global_position + g._board.cell_center(3, 0)
	await _touch_drag(start, start + Vector2(GameConfig.SWIPE_MIN_DIST_PX * 1.5, 0))
	_check(swipes.size() == 1 and swipes[0] == &"right", "touch_ui: short drag commits once on release")

	_main._show_splash()
	await _wait(0.6)
	SaveManager.chapter_stars = {1: 2}
	var unlocks := UnlocksPanel.new()
	unlocks.open(_main._current)
	await _wait(0.2)
	var scroll := unlocks._scroll
	var area := scroll.get_global_rect()
	await _touch_drag(area.position + Vector2(40, area.size.y * 0.8), area.position + Vector2(40, 35))
	_check(scroll.scroll_vertical > 40, "touch_ui: drag on an unlock row scrolls the list (%d)" % scroll.scroll_vertical)
	_check(SaveManager.total_stars() == 2, "touch_ui: scrolling the unlocks changes no stars")
	var close := _find_button(unlocks, "CloseButton")
	_check(close != null, "touch_ui: the unlocks screen has its close button")
	unlocks.queue_free()
	await get_tree().process_frame


func _s_horde_warning() -> void:
	var g := await _start(&"story")
	if g == null: _check(false, "horde_warning: boot"); return
	g._engine.spawn_enabled = false
	_set_board(g, [_goblin(8, 0, 0)])
	for locale in ["en", "es"]:
		TranslationServer.set_locale(locale)
		g._rs.moves_count = 12
		g._post_move()
		# One goblin(8) = 2 damage, under the first hit's cap of 3: the warning shows -2.
		_check(g._hud._moves_left.text == tr(&"hordeSoon").format({"count": 3}) and g._hud._forecast_label.text == "-2", "horde_warning: three-move warning with the predicted damage in " + locale)
		_check(g._board._danger.visible, "horde_warning: board border active")
		var tween := g._board._danger_tween
		g._post_move()
		_check(tween == g._board._danger_tween, "horde_warning: refresh does not stack pulse tweens")
		g._rs.moves_count = 14
		g._post_move()
		_check(g._hud._moves_left.text == tr(&"hordeNextMove"), "horde_warning: next-move warning in " + locale)
		var hp0 := g._rs.player_hp
		g._on_swipe(&"right" if locale == "en" else &"left")
		_check(g._rs.player_hp < hp0, "horde_warning: warned move triggers horde damage")
		_check(not g._board._danger.visible and g._hud._horde_bar.value == 0, "horde_warning: countdown and pulse reset after attack")
	TranslationServer.set_locale(String(_bak_lang))


func _s_info_pages() -> void:
	await _wait(0.6)
	for locale in ["en", "es"]:
		TranslationServer.set_locale(locale)
		_main._show_splash()
		await _wait(0.6)
		var splash := _main._current as SplashScreen
		var menu_scroll := splash.find_child("MenuScroll", true, false) as ScrollContainer
		for page in [&"about", &"privacy"]:
			var button := _find_button(splash, String(page).capitalize() + "Button")
			_check(button != null, "info_pages: " + String(page) + " button in " + locale)
			menu_scroll.ensure_control_visible(button)
			await _wait(0.1)
			await _touch_tap(button.get_global_rect().get_center())
			var info := _find_panel(splash, "InfoPanel") as InfoPanel
			_check(info != null and info.page == page, "info_pages: touch opens " + String(page) + " in " + locale)
			if info:
				for section in InfoPanel.SECTIONS[page]:
					_check(tr(section[1]) != String(section[1]), "info_pages: localized body " + String(section[1]))
				var close := _find_button(info, "CloseButton")
				await _touch_tap(close.get_global_rect().get_center())
				_check(_find_panel(splash, "InfoPanel") == null, "info_pages: close returns to menu")
	TranslationServer.set_locale(String(_bak_lang))


func _count_kind(grid: Array, kind: BoardTile.Kind) -> int:
	var n := 0
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = grid[r][c]
			if t != null and t.kind == kind:
				n += 1
	return n


func _count_tiles(grid: Array) -> int:
	var n := 0
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			if grid[r][c] != null:
				n += 1
	return n


func _s_continue() -> void:
	var g := await _start(&"story")
	_check(g != null, "continue: game started")
	if g == null:
		return
	# give the run distinctive state, then snapshot it like a real move does
	g._rs.score = 777
	g._rs.gold = 55
	g._rs.stats_changed.emit()
	SaveManager.save_run(g._grid, g._rs)
	SaveManager.chapter_stars = {1: 3, 2: 1}   # 4 stars earned meanwhile: Shield, Bomb and Poison are open
	_check(SaveManager.has_saved_run(), "continue: run snapshot stored")
	var saved_tiles: int = SaveManager.saved_run.tiles.size()
	# leave to menu → splash should offer ▶ Continuar
	g.menu_requested.emit()
	var tries := 90
	while tries > 0 and not (_main._current is SplashScreen):
		await get_tree().process_frame
		tries -= 1
	var btn := _find_button(_main._current, "ContinueButton")
	_check(btn != null, "continue: ▶ button shown on splash")
	if btn == null:
		return
	btn.pressed.emit()
	tries = 90
	while tries > 0:
		var c: Control = _main._current
		if c is GameScene and c._board != null and c._board.get_parent() != null:
			break
		await get_tree().process_frame
		tries -= 1
	var g2 := _main._current as GameScene
	_check(g2 != null and g2 != g, "continue: resumed into a game scene")
	if g2 == null:
		return
	await get_tree().process_frame
	_check(_count_tiles(g2._grid) == saved_tiles,
		"continue: board restored (%d tiles)" % _count_tiles(g2._grid))
	_check(g2._rs.score == 777 and g2._rs.gold == 55,
		"continue: score/gold restored (%d/%d)" % [g2._rs.score, g2._rs.gold])
	_check(g2._rs.mode == &"story", "continue: mode restored")
	_check(g2._unlocked.has(&"poison") and not g2._unlocked.has(&"rope"), "continue: the open items come from the profile's stars")
	_check(g2._rs.player_max_hp == GameConfig.INITIAL_PLAYER_HP, "continue: the run keeps its own 20 HP, nothing from the profile")
	# finishing the run must clear the snapshot
	g2._rs.over = true
	g2._post_move()
	_check(not SaveManager.has_saved_run(), "continue: snapshot cleared on game end")


func _s_continue_invalid() -> void:
	var g := await _start(&"story")
	if g == null:
		_check(false, "continue_invalid: game started")
		return
	_set_board(g, [_goblin(2, 0, 0), _goblin(4, 1, 1)])
	SaveManager.save_run(g._grid, g._rs)
	var valid := SaveManager.saved_run.duplicate(true)
	_check(SaveManager.has_saved_run(), "continue_invalid: valid snapshot accepted")
	var with_variant := valid.duplicate(true)
	with_variant.tiles[0].variant = "variant_01_goblin.png"
	SaveManager.saved_run = with_variant
	_check(SaveManager.has_saved_run(), "continue_invalid: imported cosmetic sprite accepted")
	var bad := valid.duplicate(true)
	bad.tiles[0].row = -1
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: out-of-range row rejected")
	bad = valid.duplicate(true)
	bad.tiles.append(bad.tiles[0].duplicate())
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: duplicate cell rejected")
	bad = valid.duplicate(true)
	bad.tiles[0].kind = 99
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: unknown tile kind rejected")
	bad = valid.duplicate(true)
	bad.tiles[0].value = 3
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: unknown goblin rank rejected")
	bad = valid.duplicate(true)
	bad.tiles[0].hp = 0
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: dead goblin rejected")
	bad = valid.duplicate(true)
	bad.tiles = "broken"
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: invalid tile collection rejected")
	bad = valid.duplicate(true)
	bad.gold = -1
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: negative currency rejected")
	bad = valid.duplicate(true)
	bad.version = 6   # an old run (it still carried upgrades and XP)
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: a version 6 run is rejected")
	bad = valid.duplicate(true)
	bad.version = 99
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: unknown save version rejected")
	bad = valid.duplicate(true)
	bad.tiles[0].variant = "../ui/heart.png"
	SaveManager.saved_run = bad
	_check(not SaveManager.has_saved_run(), "continue_invalid: asset path traversal rejected")
	_check(not SaveManager._valid_run_snapshot("broken"), "continue_invalid: non-dictionary payload rejected")
	bad = valid.duplicate(true)
	bad.tiles[0].row = GameConfig.GRID_SIZE
	SaveManager.saved_run = bad
	_main._on_mode_selected(&"continue")
	var tries := 90
	while tries > 0:
		var current: Control = _main._current
		if current is GameScene and current != g and current._board != null and current._board.get_parent() != null:
			break
		await get_tree().process_frame
		tries -= 1
	var resumed := _main._current as GameScene
	_check(resumed != null and resumed != g and resumed._rs.score == 0 and _count_tiles(resumed._grid) >= 2,
		"continue_invalid: direct Continue starts a fresh story run")


## Waits for a screen of the given kind to be current. `not_this` skips a screen that is about to go.
func _wait_current(type_check: Callable, not_this: Control = null, tries := 120) -> Control:
	while tries > 0 and (not type_check.call(_main._current) or _main._current == not_this):
		await get_tree().process_frame
		tries -= 1
	return _main._current if type_check.call(_main._current) and _main._current != not_this else null


func _find_game_over(g: Node) -> GameOverPanel:
	for ch in g.get_children():
		if ch is GameOverPanel:
			return ch
	return null


func _s_chapters() -> void:
	await _wait(0.6)
	var splash: Control = _main._current
	_check(splash is SplashScreen, "chapters: on the splash")
	var endless := _find_button(splash, "EndlessButton")
	_check(endless != null and endless.disabled, "chapters: Endless is locked before chapter 3")
	var story := _find_button(splash, "StoryButton")
	_check(story != null and not story.disabled, "chapters: the Story button is open")
	if story == null:
		return
	story.pressed.emit()
	var select := await _wait_current(func(c): return c is ChapterSelect) as ChapterSelect
	_check(select != null, "chapters: Story opens the chapter select")
	if select == null:
		return
	await _wait(0.4)
	var cards_ok := true
	var locked := 0
	for n in range(1, GameConfig.CHAPTER_COUNT + 1):
		var card := select.find_child("Chapter%d" % n, true, false)
		var play := card.find_child("Play", true, false) as Button if card != null else null
		cards_ok = cards_ok and card != null and play != null
		if play != null and play.disabled:
			locked += 1
			cards_ok = cards_ok and card.find_child("LockIcon", true, false) != null
	_check(cards_ok, "chapters: six cards, each with its tap button")
	_check(locked == 5, "chapters: only chapter 1 is open at first (%d locked)" % locked)
	var star_empty := PixelUI.icon_texture("star_empty")
	var star_full := PixelUI.icon_texture("star")
	var row1 := select.find_child("Chapter1", true, false).find_child("Stars", true, false)
	_check(row1.get_child_count() == 3 and row1.get_child(0).texture == star_empty, "chapters: an unplayed chapter shows 3 empty stars")
	_check(select.find_child("StarsTotal", true, false).text == tr(&"starsTotal").format({"n": 0, "max": 18}), "chapters: the star total starts at 0/18")

	# Win chapter 1 with 2 stars: chapter 2 opens and chapter 1 shows its stars.
	SaveManager.record_chapter_win(1, 2)
	_main._show_chapters()
	select = await _wait_current(func(c): return c is ChapterSelect, select) as ChapterSelect
	await _wait(0.4)
	var play2 := select.find_child("Chapter2", true, false).find_child("Play", true, false) as Button
	var play3 := select.find_child("Chapter3", true, false).find_child("Play", true, false) as Button
	_check(not play2.disabled and play3.disabled, "chapters: winning chapter 1 opens chapter 2 only")
	var row1b := select.find_child("Chapter1", true, false).find_child("Stars", true, false)
	_check(row1b.get_child(0).texture == star_full and row1b.get_child(1).texture == star_full and row1b.get_child(2).texture == star_empty, "chapters: chapter 1 shows its 2 stars")
	_check(select.find_child("StarsTotal", true, false).text == tr(&"starsTotal").format({"n": 2, "max": 18}), "chapters: the star total counts them")

	# Tapping a card starts that chapter, with full health and its prepared board.
	play2.pressed.emit()
	var g := await _await_game()
	_check(g != null and g._rs.chapter != null and g._rs.chapter.id == 2, "chapters: tapping chapter 2 starts chapter 2")
	if g == null:
		return
	_check(g._rs.player_hp == g._rs.player_max_hp and g._rs.moves_count == 0 and not g._rs.over, "chapters: a chapter starts with full health and 0 moves")
	_check(_count_tiles(g._grid) == _count_tiles_in_board(g._rs.chapter.start_board), "chapters: ... on the prepared board")
	_check(g._hud._kills_left.text == ChapterText.progress_line(g._rs) and g._hud._goal_icon.visible, "chapters: the HUD shows the objective")

	# Back to the splash, then Endless opens once chapter 3 is won.
	g.menu_requested.emit()
	await _wait_current(func(c): return c is SplashScreen)
	await _wait(0.6)
	SaveManager.record_chapter_win(2, 1)
	SaveManager.record_chapter_win(3, 3)
	_main._show_splash()
	var splash2 := await _wait_current(func(c): return c is SplashScreen, _main._current)
	await _wait(0.5)
	var endless2 := _find_button(splash2, "EndlessButton")
	_check(endless2 != null and not endless2.disabled, "chapters: Endless opens when chapter 3 is won")
	# The chapter select's back button returns to the splash.
	_find_button(splash2, "StoryButton").pressed.emit()
	select = await _wait_current(func(c): return c is ChapterSelect) as ChapterSelect
	await _wait(0.4)
	_find_button(select, "BackButton").pressed.emit()
	var home := await _wait_current(func(c): return c is SplashScreen)
	_check(home != null, "chapters: Back returns to the menu")


func _count_tiles_in_board(board: Array) -> int:
	var n := 0
	for row in board:
		for v in row:
			if int(v) != 0:
				n += 1
	return n


func _s_chapter_play() -> void:
	# Progress in the HUD while playing.
	var g := await _start_chapter(1)
	if g == null: _check(false, "chapter_play: boot"); return
	var goal: int = int(g._rs.chapter.objectives[0].count)
	_check(g._hud._kills_left.text == tr(&"objHud_kill").format({"cur": 0, "n": goal}), "chapter_play: the HUD starts at 0/%d" % goal)
	g._engine.spawn_enabled = false
	_set_board(g, [_goblin(2, 0, 0), _goblin(2, 0, 1), _goblin(8, 3, 3)])
	g._on_swipe(&"left")
	_check(g._rs.kills == 1 and g._hud._kills_left.text == tr(&"objHud_kill").format({"cur": 1, "n": goal}), "chapter_play: one kill moves the HUD to 1/%d" % goal)
	_check(g._hud._star_moves.visible and g._hud._star_moves.text == "1/%d" % g._rs.chapter.star_moves, "chapter_play: the move budget of the 3rd star is shown")

	# Defeat: Try again restarts the chapter, Back goes to the chapter select.
	g._rs.player_hp = 1
	g._rs.moves_count = g._rs.moves_per_attack() - 1
	_set_board(g, [_goblin(2, 0, 3), _goblin(4, 1, 3), _goblin(8, 2, 3)])
	g._on_swipe(&"left")
	_check(g._rs.over and not g._rs.won, "chapter_play: the horde can end the chapter")
	await _wait(1.1)
	var panel := _find_game_over(g)
	_check(panel != null and panel.find_child("StarsRow", true, false) == null, "chapter_play: defeat shows no stars")
	_check(panel != null and panel.find_child("NextChapterButton", true, false) == null, "chapter_play: ... and no next chapter")
	if panel == null:
		return
	_find_button(panel, "RetryButton").pressed.emit()
	await _wait(0.5)
	_check(not g._rs.over and g._rs.moves_count == 0 and g._rs.chapter.id == 1 and g._rs.kills == 0, "chapter_play: Try again restarts the same chapter")
	_check(_count_tiles(g._grid) == _count_tiles_in_board(g._rs.chapter.start_board), "chapter_play: ... on the prepared board again")

	# Victory with stars: kill objective.
	g._engine.spawn_enabled = false
	g._rs.kills = goal - 1
	_set_board(g, [_goblin(2, 0, 0), _goblin(2, 0, 1)])
	g._on_swipe(&"left")
	# The objective brings the boss in; killing it is what wins the chapter.
	var boss_tile := GridEngine.find_boss(g._grid)
	_check(not g._rs.won and boss_tile != null and g._rs.boss_phase == RunState.BOSS_ALIVE, "chapter_play: the last kill brings the boss, not the victory")
	_check(g._hud._kills_left.text == "%s: 12/12" % tr(&"boss1Name"), "chapter_play: the HUD names the boss with its health")
	var banner := g.find_child("BossBanner", true, false)
	_check(banner != null and g._intro_active, "chapter_play: the boss notice is shown and blocks the input")
	if boss_tile == null:
		return
	g._on_swipe(&"left")   # a tap during the notice skips it and is not a move
	_check(not g._intro_active and g._intro_banner == null, "chapter_play: a swipe skips the notice")
	boss_tile.hp = 2
	boss_tile.row = 1
	boss_tile.col = 3
	_set_board(g, [boss_tile, _goblin(2, 2, 2), _goblin(2, 2, 3), _goblin(8, 3, 0)])
	g._on_swipe(&"right")
	_check(g._rs.won and g._rs.boss_phase == RunState.BOSS_DEAD and SaveManager.chapter_won(1), "chapter_play: the fusion beside the boss kills it and wins chapter 1")
	await _wait(1.8)
	panel = _find_game_over(g)
	_check(panel != null, "chapter_play: the result panel opens")
	if panel == null:
		return
	var row := panel.find_child("StarsRow", true, false)
	var earned := 0
	for icon in row.get_children():
		if icon.texture == PixelUI.icon_texture("star"):
			earned += 1
	_check(row != null and row.get_child_count() == 3 and earned == g._rs.chapter_stars() and earned >= 1, "chapter_play: the result shows %d of 3 stars" % earned)
	var next := _find_button(panel, "NextChapterButton")
	_check(next != null, "chapter_play: a won chapter offers the next one")
	next.pressed.emit()
	var g2 := await _await_game()
	_check(g2 != null and g2._rs.chapter != null and g2._rs.chapter.id == 2 and g2._rs.moves_count == 0, "chapter_play: Next chapter starts chapter 2")
	if g2 == null:
		return

	# Chapter 2 is a compound goal: chests AND a purchase. The purchase wins it as the shop closes.
	g2._engine.spawn_enabled = false
	g2._rs.chests_opened = int(g2._rs.chapter.objectives[0].count)
	g2._rs.gold = 200
	g2._rs.stats_changed.emit()
	_check(not g2._rs.won and g2._hud._kills_left.text.contains("/"), "chapter_play: chests alone do not finish chapter 2")
	_set_board(g2, [_goblin(2, 0, 0), _special(BoardTile.Kind.SHOP, 2, 2)])
	g2._on_cell_tapped(2, 2)
	await _wait(0.3)
	var shop: ShopPanel = null
	for ch in g2.get_children():
		if ch is ShopPanel:
			shop = ch
	_check(shop != null, "chapter_play: the shop opens")
	if shop == null:
		return
	shop._buy(GoblinDB.item_by_id(&"healthPotion"))
	_check(g2._rs.purchases == 1 and not g2._rs.won, "chapter_play: buying counts, the chapter ends when the shop closes")
	shop._close()
	await _wait(1.4)
	var boss2 := GridEngine.find_boss(g2._grid)
	_check(not g2._rs.won and boss2 != null and boss2.value == 2, "chapter_play: the purchase that finishes the goal brings in the boss of chapter 2")
	if boss2 == null:
		return
	g2._skip_intro()
	boss2.hp = 2
	boss2.row = 1
	boss2.col = 3
	_set_board(g2, [boss2, _goblin(2, 2, 2), _goblin(2, 2, 3), _goblin(8, 3, 0)])
	g2._on_swipe(&"right")
	await _wait(1.9)
	_check(g2._rs.won and SaveManager.chapter_won(2), "chapter_play: killing the boss wins chapter 2")
	_check(_find_game_over(g2) != null, "chapter_play: ... with its result panel")
	_check(not SaveManager.has_saved_run(), "chapter_play: ... and nothing left to continue")

	# Continue brings a chapter run back, counters and all.
	var g3 := await _start_chapter(4)
	if g3 == null: _check(false, "chapter_play: chapter 4 boot"); return
	g3._rs.horde_hits = 2
	g3._rs.purchases = 1
	g3._post_move()
	_check(SaveManager.has_saved_run() and int(SaveManager.saved_run.chapter) == 4, "chapter_play: a chapter run is saved with its chapter")
	g3.menu_requested.emit()
	await _wait_current(func(c): return c is SplashScreen)
	await _wait(0.6)
	var cont := _find_button(_main._current, "ContinueButton")
	_check(cont != null, "chapter_play: Continue is offered")
	if cont == null:
		return
	cont.pressed.emit()
	var g4 := await _await_game()
	_check(g4 != null and g4._rs.chapter != null and g4._rs.chapter.id == 4 and g4._rs.horde_hits == 2 and g4._rs.purchases == 1, "chapter_play: Continue resumes chapter 4 with its counters")
	_check(g4 != null and g4._hud._kills_left.text == ChapterText.progress_line(g4._rs), "chapter_play: ... and its objective line")
	# A Story run saved before chapters is discarded, not resumed.
	SaveManager.saved_run = {"version": 3, "mode": "story", "score": 5, "gold": 5, "tiles": [{"kind": 0, "value": 2, "hp": 1, "max_hp": 1, "row": 0, "col": 0}]}
	_check(not SaveManager.has_saved_run(), "chapter_play: an old one-run Story save is not resumable")


## Visual QA for sprint 03. Windowed run (no --headless):
##   GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint03_shots shot_dir=build/shots/sprint03
func _s_sprint03_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint03")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	TranslationServer.set_locale("es")
	await _wait(0.8)
	await _shot(folder, "01_menu_endless_locked", 0.5)
	# Chapter select: 3 chapters won with 3, 2 and 1 stars, chapter 4 open, 5 and 6 locked.
	SaveManager.record_chapter_win(1, 3)
	SaveManager.record_chapter_win(2, 2)
	SaveManager.record_chapter_win(3, 1)
	_main._show_chapters()
	await _wait_current(func(c): return c is ChapterSelect)
	await _shot(folder, "02_chapter_select", 0.7)
	SaveManager.chapter_stars = {}
	_main._show_chapters()
	await _wait(0.2)
	await _wait_current(func(c): return c is ChapterSelect)
	await _shot(folder, "03_chapter_select_first_time", 0.7)
	# HUD with the objective in progress: chapter 1 (kills), chapter 2 (two parts), chapter 3 (rank).
	var g := await _start_chapter(1)
	if g == null: _check(false, "shots: boot"); return
	g._rs.kills = 17
	g._rs.moves_count = 61
	g._post_move()
	g._hud.refresh()
	await _shot(folder, "04_hud_chapter1_kills")
	TranslationServer.set_locale("de")
	g._hud.refresh()
	await _shot(folder, "05_hud_chapter1_de")
	TranslationServer.set_locale("es")
	var g2 := await _start_chapter(2)
	g2._rs.chests_opened = 3
	g2._rs.moves_count = 40
	g2._post_move()
	g2._hud.refresh()
	await _shot(folder, "06_hud_chapter2_compound")
	var g3 := await _start_chapter(3)
	g3._rs.best_rank = 16
	g3._rs.moves_count = 33
	g3._post_move()
	g3._hud.refresh()
	await _shot(folder, "07_hud_chapter3_rank")
	# Result panels: a win with 2 stars (first time), a win with 3 stars, a defeat.
	var g4 := await _start_chapter(1)
	g4._engine.spawn_enabled = false
	g4._rs.kills = int(g4._rs.chapter.objectives[0].count) - 1
	g4._rs.moves_count = 90
	g4._rs.player_hp = 8
	_set_board(g4, [_goblin(2, 0, 0), _goblin(2, 0, 1)])
	g4._on_swipe(&"left")
	await _wait(1.2)
	await _shot(folder, "08_result_win_1_star", 0.4)
	g4._rs.player_hp = 17
	g4._rs.moves_count = 70
	var panel := _find_game_over(g4)
	if panel != null:
		panel.queue_free()
	var rec := {"first_win": false, "previous": 2, "best": 3}
	var p2 := GameOverPanel.new()
	p2.open(g4._rs, g4, rec)
	await _shot(folder, "09_result_win_3_stars", 0.4)
	p2.queue_free()
	var g5 := await _start_chapter(2)
	g5._engine.spawn_enabled = false
	_set_board(g5, [_goblin(2, 0, 3), _goblin(4, 1, 3), _goblin(8, 2, 3)])
	g5._rs.player_hp = 1
	g5._rs.moves_count = g5._rs.moves_per_attack() - 1
	g5._on_swipe(&"left")
	await _wait(1.2)
	await _shot(folder, "10_result_defeat", 0.4)


## Boss flow through the real scene: the notice, the HUD line, the power, the fake chest, the Bomb and the kill.
func _s_bosses() -> void:
	var g := await _start_chapter(2)
	if g == null: _check(false, "bosses: boot"); return
	g._engine.spawn_enabled = false
	# The boss waiting for room: a full board shows the notice in the HUD.
	g._rs.kills = 99
	g._rs.chests_opened = 99
	g._rs.purchases = 99
	var full: Array = []
	var vals := [[2, 4, 8, 16], [4, 2, 16, 8], [8, 16, 2, 4], [16, 8, 4, 2]]
	for r in 4:
		for c in 4:
			full.append(_goblin(vals[r][c], r, c))
	_set_board(g, full)
	g._engine.resolve_objective(g._rs, [], g._grid)
	g._post_move()
	_check(g._rs.boss_phase == RunState.BOSS_PENDING and g._hud._kills_left.text == tr(&"log_boss_pending"), "bosses: a full board makes the boss wait, and the HUD says so")
	# Room opens: it comes in with the banner.
	var events: Array = []
	g._grid[3][3] = null
	g._engine.resolve_objective(g._rs, events, g._grid)
	g._board.apply_events(events, g._grid)
	for e in events:
		g._handle_event(e)
	await _wait(0.5)
	var boss := GridEngine.find_boss(g._grid)
	_check(boss != null and g._rs.boss_phase == RunState.BOSS_ALIVE and g.find_child("BossBanner", true, false) != null and g._intro_active, "bosses: it comes in with its banner, and the input waits")
	var bv: TileView = g._board._views.get(boss.id)
	_check(bv != null and not bv.visible, "bosses: the boss is not on the board before the notice ends")
	g._skip_intro()
	_check(bv.visible and not g._intro_active and g._board._zone_cells.size() > 0, "bosses: a tap skips the notice, the boss lands and its attack zone shows")
	_check(bv.find_child("BossChipLabel", true, false) != null and bv.find_child("BossChipLabel", true, false).text == "8", "bosses: its chip shows the countdown")
	# A fusion beside it hurts it and the tile follows.
	g._grid = GridEngine.empty_grid()
	boss = _boss(2, 18, 0, 0, 5)
	g._rs.boss_countdown = 5
	g._grid[0][0] = boss
	_set_board(g, [boss, _goblin(2, 0, 2), _goblin(2, 0, 3), _goblin(8, 3, 3)])
	g._on_swipe(&"left")
	await _wait(0.6)
	_check(boss.hp == 16 and g._rs.boss_countdown == 4, "bosses: a fusion beside it takes 2, the countdown moves")
	# The Bomb on the boss takes 3.
	g._rs.bomb_count = 1
	g._post_move()
	g._hud._bomb_btn.pressed.emit()
	g._on_cell_tapped(boss.row, boss.col)
	g._on_cell_tapped(boss.row, boss.col)
	await _wait(0.8)
	_check(boss.hp == 13 and g._rs.bomb_count == 0, "bosses: the Bomb takes 3 from the boss")
	# A fake chest pushed by a goblin hurts.
	var fake := _special(BoardTile.Kind.CHEST, 2, 3)
	fake.fake = true
	_set_board(g, [boss, _goblin(2, 2, 0), fake, _goblin(8, 3, 3)])
	var hp := g._rs.player_hp
	g._on_swipe(&"left")
	await _wait(0.5)
	_check(g._rs.player_hp == hp - GameConfig.BOSS_FAKE_CHEST_DAMAGE, "bosses: pushing a goblin into a fake chest costs 3 HP")
	# Saving and continuing keeps the boss.
	g._post_move()
	_check(SaveManager.has_saved_run() and int(SaveManager.saved_run.version) == SaveManager.RUN_SAVE_VERSION and int(SaveManager.saved_run.boss.phase) == RunState.BOSS_ALIVE, "bosses: a run with the boss is saved in version 8")


## Brings the boss of the running chapter in through the real objective path (events, banner and landing included).
func _trigger_boss(g: GameScene) -> void:
	g._rs.kills = 999
	g._rs.best_rank = 4096
	g._rs.chests_opened = 99
	g._rs.purchases = 99
	g._rs.horde_hits = 99
	g._rs.boss_phase = RunState.BOSS_NONE
	var events: Array = []
	g._engine.resolve_objective(g._rs, events, g._grid)
	g._board.apply_events(events, g._grid)
	for e in events:
		g._handle_event(e)
	g._post_move()


## A populated board for the boss of chapter `n`, mid-fight: boss at (1, 1) with half its health.
func _fight_board(g: GameScene, n: int, countdown: int) -> BoardTile:
	var ch: ChapterData = g._rs.chapter
	g._engine.spawn_enabled = false
	g._rs.boss_phase = RunState.BOSS_ALIVE
	g._rs.boss_countdown = countdown
	g._rs.moves_count = 40
	g._rs.kills = 20
	var boss := _boss(n, int(ch.boss.hp) / 2, 1, 1, countdown)
	_set_board(g, [boss, _goblin(2, 0, 0), _goblin(4, 2, 1), _goblin(8, 3, 3), _goblin(2, 1, 2), _goblin(16, 0, 3), _goblin(4, 3, 0)])
	g._post_move()
	g._hud.refresh()
	return boss


## Visual QA for sprint 04 (the 17 captures of docs/arte/jefes.md, section 12). Windowed run (no --headless):
##   GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint04_shots shot_dir=build/shots/sprint04c
func _s_sprint04_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint04c")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	TranslationServer.set_locale("es")
	await _wait(0.8)
	# 1-2. The King's notice, then the boss just landed.
	var g6 := await _start_chapter(6)
	if g6 == null: _check(false, "shots: boot"); return
	g6._engine.spawn_enabled = false
	_set_board(g6, [_goblin(2, 0, 0), _goblin(4, 2, 1), _goblin(8, 3, 3), _goblin(16, 0, 3)])
	_trigger_boss(g6)
	await _shot(folder, "01_banner_rey", 0.55)
	await _shot(folder, "02_jefe_aterrizado", 1.6)
	# 3-8. Each boss in a populated board, chip at N >= 2.
	for n in range(1, 7):
		var g := await _start_chapter(n)
		var ch: ChapterData = g._rs.chapter
		_fight_board(g, n, 5 if ch.boss_every() > 0 else 0)
		await _shot(folder, "%02d_boss_%d" % [n + 2, n], 0.5)
	# 9. The chip at 1 move.
	var g9 := await _start_chapter(3)
	_fight_board(g9, 3, 1)
	await _shot(folder, "09_chip_1", 0.4)
	# 10. A hit on the boss: the ghost of the bar and the slash.
	var g10 := await _start_chapter(3)
	var b10 := _fight_board(g10, 3, 4)
	g10._rs.boss_countdown = 4
	_set_board(g10, [b10, _goblin(2, 1, 2), _goblin(2, 1, 3), _goblin(8, 3, 3), _goblin(4, 2, 1)])
	g10._post_move()
	g10._on_swipe(&"left")
	await _shot(folder, "10_golpe_al_jefe", 0.2)
	# 11. A real chest and a fake one side by side.
	var g11 := await _start_chapter(2)
	g11._engine.spawn_enabled = false
	var fake11 := _special(BoardTile.Kind.CHEST, 1, 2)
	fake11.fake = true
	_set_board(g11, [_special(BoardTile.Kind.CHEST, 1, 1), fake11, _goblin(2, 3, 0), _goblin(4, 3, 2)])
	await _shot(folder, "11_cofre_real_y_falso", 0.4)
	# 12. The trap bites.
	var g12 := await _start_chapter(2)
	g12._engine.spawn_enabled = false
	g12._rs.boss_phase = RunState.BOSS_ALIVE
	g12._rs.boss_countdown = 6
	var fake12 := _special(BoardTile.Kind.CHEST, 2, 3)
	fake12.fake = true
	_set_board(g12, [_boss(2, 9, 0, 0, 6), _goblin(2, 2, 0), fake12, _goblin(8, 3, 3)])
	g12._post_move()
	g12._on_swipe(&"left")
	await _shot(folder, "12_mordisco_cofre_falso", 0.3)
	# 13. Blocked cells with 3 and with 1 moves left.
	var g13 := await _start_chapter(6)
	var b13 := _fight_board(g13, 6, 3)
	var wall3 := _special(BoardTile.Kind.BLOCKED, 2, 2)
	wall3.turns_left = 3
	var wall1 := _special(BoardTile.Kind.BLOCKED, 3, 1)
	wall1.turns_left = 1
	_set_board(g13, [b13, wall3, wall1, _goblin(2, 0, 0), _goblin(8, 1, 3), _goblin(4, 3, 3)])
	await _shot(folder, "13_casillas_bloqueadas", 0.5)
	# 14. A venomed goblin and its sting.
	var g14 := await _start_chapter(4)
	g14._engine.spawn_enabled = false
	g14._rs.boss_phase = RunState.BOSS_ALIVE
	g14._rs.boss_countdown = 6
	var venom := _goblin(16, 1, 2)
	venom.poisoned = 3
	venom.toxic = true
	_set_board(g14, [_boss(4, 12, 1, 1, 6), venom, _goblin(2, 3, 3), _goblin(4, 0, 0)])
	g14._post_move()
	await _shot(folder, "14a_goblin_toxic", 0.4)
	g14._on_swipe(&"down")
	await _shot(folder, "14_picadura", 0.42)
	# 15. The HUD with the double horde armed.
	var g15 := await _start_chapter(5)
	var b15 := _fight_board(g15, 5, 6)
	g15._rs.horde_double = true
	g15._post_move()
	g15._hud.refresh()
	await _shot(folder, "15_hud_horda_x2", 0.4)
	# 16. The notice in French.
	TranslationServer.set_locale("fr")
	var g16 := await _start_chapter(5)
	g16._engine.spawn_enabled = false
	_set_board(g16, [_goblin(2, 0, 0), _goblin(8, 3, 3)])
	_trigger_boss(g16)
	await _shot(folder, "16_banner_fr", 0.55)
	# 17. The death of the boss.
	TranslationServer.set_locale("es")
	var g17 := await _start_chapter(1)
	var b17 := _fight_board(g17, 1, 0)
	b17.hp = 2
	_set_board(g17, [b17, _goblin(2, 1, 2), _goblin(2, 1, 3), _goblin(8, 3, 3)])
	g17._post_move()
	g17._on_swipe(&"left")
	await _shot(folder, "17_muerte_del_jefe", 0.2)
	await _shot(folder, "17b_muerte_destellos", 0.21)   # about 0.25 s after the death starts: flashes and bursts


func _s_i18n() -> void:
	var reference := load("res://assets/i18n/translations.en.translation") as Translation
	# OptimizedTranslation cannot enumerate keys; use the explicit source key index.
	var keys := FileAccess.get_file_as_string("res://assets/i18n/keys.txt").strip_edges().split("\n")
	_check(keys.size() >= 208, "i18n: key index covers the entire catalog")
	var font := load("res://assets/fonts/VT323-Regular.ttf") as FontFile
	var tokens := RegEx.new()
	tokens.compile("\\{[a-zA-Z_]+\\}")
	for locale in GameLocale.NAMES:
		var translation := load("res://assets/i18n/translations.%s.translation" % locale) as Translation
		_check(translation != null, "i18n: resource loads " + String(locale))
		if translation == null: continue
		TranslationServer.set_locale(String(locale))
		var missing: Array[String] = []
		var mismatched: Array[String] = []
		var unsupported := ""
		for key in keys:
			var value := String(translation.get_message(key))
			if value.is_empty() or tr(key) != value:
				missing.append(String(key))
			var expected: Array[String] = []
			var actual: Array[String] = []
			for token in tokens.search_all(reference.get_message(key)): expected.append(token.get_string())
			for token in tokens.search_all(value): actual.append(token.get_string())
			expected.sort()
			actual.sort()
			if expected != actual: mismatched.append(String(key))
			for character in value:
				if character.unicode_at(0) > 127 and character not in "→—×" and not font.has_char(character.unicode_at(0)) and not unsupported.contains(character):
					unsupported += character
		_check(missing.is_empty(), "i18n: complete and active %s (%s)" % [locale, ", ".join(missing)])
		_check(mismatched.is_empty(), "i18n: format tokens preserved %s (%s)" % [locale, ", ".join(mismatched)])
		_check(unsupported.is_empty(), "i18n: font covers accented characters %s (%s)" % [locale, unsupported])
		_check(tr(&"splashTitle") == "Goblin Shift" and tr(&"aboutGameTitle") == "Goblin Shift", "i18n: brand " + String(locale))
	var devices := {"es_MX": &"es", "en-GB": &"en", "pt_BR": &"pt_BR", "pt-PT": &"pt_BR", "fr_CA": &"fr", "de_AT": &"de", "it_IT": &"it", "ja_JP": &"en", "": &"en"}
	for device in devices:
		_check(GameLocale.preference("", device) == devices[device], "i18n: first-launch device detection " + device)
	_check(GameLocale.preference("de", "es_ES") == &"de", "i18n: saved choice overrides device locale")
	_check(GameLocale.preference("xx", "it_IT") == &"it", "i18n: unknown saved language uses device locale")
	_check(GameLocale.preference(123, "pt_BR") == &"pt_BR", "i18n: invalid saved language uses device locale")
	var cfg := ConfigFile.new()
	SaveManager.save()
	cfg.load(SaveManager.save_path)
	cfg.erase_section_key("settings", "language")
	cfg.save(SaveManager.save_path)
	SaveManager.load_all()
	_check(SaveManager.language == GameLocale.from_device(OS.get_locale()), "i18n: missing preference loads device language from real save")
	cfg.set_value("settings", "language", "fr")
	cfg.save(SaveManager.save_path)
	SaveManager.load_all()
	_check(SaveManager.language == &"fr", "i18n: real saved choice overrides device after reload")
	TranslationServer.set_locale(String(_bak_lang))


# ---------------------------------------------------------------------------
# Chaos monkey — plays the game for real: random swipes, taps, shop visits,
# rope usage, restarts. Validates board/run invariants after every action.
# ---------------------------------------------------------------------------

func _s_chaos(mode: StringName) -> void:
	_quiet = true
	var g := await _start(mode)
	if g == null:
		_quiet = false
		_check(false, "chaos: boot")
		return
	var rng := RandomNumberGenerator.new()
	# deterministic by default; override with -- qa=chaos&seed=N
	rng.seed = 0xC0FFEE
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("seed="):
			rng.seed = int(String(a).trim_prefix("seed="))
	# richer runs: grant some unlocks + resources so shop buys and ropes happen
	for entry in GoblinDB.STAR_UNLOCKS:
		g._unlocked[entry.id] = true
	g._rs.gold = 400
	g._rs.rope_count = 3
	g._rs.stats_changed.emit() # direct mutations bypass engine event flow — refresh HUD
	var dirs: Array[StringName] = [&"left", &"right", &"up", &"down"]
	var restarts := 0
	var shops := 0
	var ropes := 0
	var wins := 0

	var over_streak := 0
	var t0 := Time.get_ticks_msec()
	for i in 300:
		if i % 25 == 0:
			print("[E2E] chaos step %d (hp=%d moves=%d over=%s)" % [i, g._rs.player_hp, g._rs.moves_count, g._rs.over])
		if Time.get_ticks_msec() - t0 > 180000:
			_quiet = false
			printerr("[E2E] chaos: TIME BUDGET EXCEEDED at step %d — over=%s modal=%s children=%s" %
				[i, g._rs.over, g._modal_open, g.get_children().map(func(c): return c.get_class())])
			_fail += 1
			return
		# --- modal cleanup / restart --------------------------------------
		var shop: ShopPanel = null
		var gameover: GameOverPanel = null
		for ch in g.get_children():
			if ch is ShopPanel: shop = ch
			if ch is GameOverPanel: gameover = ch
		if shop != null:
			shops += 1
			# buy the first buyable offer sometimes, then close
			for it in shop._offers:
				if rng.randf() < 0.6 and g._rs.gold >= int(it.cost):
					var gold0: int = g._rs.gold
					shop._buy(it)
					_check(g._rs.gold <= gold0, "chaos: buy never increases gold")
					break
			shop._close()
			await get_tree().process_frame
			continue
		if g._rs.over:
			over_streak += 1
			await _wait(1.0)
			for ch in g.get_children():
				if ch is GameOverPanel: gameover = ch
			if gameover == null:
				printerr("[E2E] chaos: over but no panel (streak=%d reason=%s modal=%s)" %
					[over_streak, g._rs.over_reason_key, g._modal_open])
				if over_streak > 5:
					_quiet = false
					_fail += 1
					return
				continue
			over_streak = 0
			if g._rs.won: wins += 1
			if gameover != null:
				restarts += 1
				gameover.restart.emit()
				await _wait(0.4)
				_check(not g._rs.over, "chaos: restart clears over flag")
				_check(g._rs.moves_count == 0, "chaos: restart resets moves")
				_check(g._hud.get_child_count() == 4, "chaos: HUD intact after restart #%d" % restarts)
			continue

		# --- random action ---------------------------------------------------
		var roll := rng.randf()
		if roll < 0.80:
			g._on_swipe(dirs[rng.randi() % 4])
		elif roll < 0.90:
			g._on_cell_tapped(rng.randi() % 4, rng.randi() % 4)
		elif roll < 0.97:
			if not g._board.rope_mode:
				g._on_rope_button()
				if g._board.rope_mode:
					ropes += 1
					# pick a random goblin then a random empty cell
					var src := Vector2i(-1, -1)
					for r in GameConfig.GRID_SIZE:
						for c in GameConfig.GRID_SIZE:
							var t: BoardTile = g._grid[r][c]
							if t != null and t.is_goblin() and src == Vector2i(-1, -1):
								src = Vector2i(r, c)
					if src != Vector2i(-1, -1):
						g._on_cell_tapped(src.x, src.y)
						var dst := Vector2i(rng.randi() % 4, rng.randi() % 4)
						g._on_cell_tapped(dst.x, dst.y)
			else:
				g._on_rope_button() # cancel
		else:
			pass # idle frame

		_check_invariants(g, i)
		await get_tree().process_frame

	_quiet = false
	print("[E2E] chaos summary: restarts=%d shops=%d ropes=%d wins=%d moves=%d score=%d" %
		[restarts, shops, ropes, wins, g._rs.moves_count, g._rs.score])
	_check(true, "chaos: session survived %d steps" % 300)


func _check_invariants(g: GameScene, step: int) -> void:
	var rs := g._rs
	var grid := g._grid
	# shape
	_check(grid.size() == GameConfig.GRID_SIZE, "chaos@%d: grid has %d rows" % [step, grid.size()])
	var ids := {}
	var tiles := 0
	for r in grid.size():
		var row: Array = grid[r]
		_check(row.size() == GameConfig.GRID_SIZE, "chaos@%d: row %d width %d" % [step, r, row.size()])
		for c in row.size():
			var t: BoardTile = row[c]
			if t == null:
				continue
			tiles += 1
			_check(not ids.has(t.id), "chaos@%d: duplicate tile id %d" % [step, t.id])
			ids[t.id] = true
			_check(t.row == r and t.col == c, "chaos@%d: tile@%d,%d reports %d,%d" % [step, r, c, t.row, t.col])
			if t.is_goblin():
				_check(t.value >= 2 and t.value <= 256 and (t.value & (t.value - 1)) == 0,
					"chaos@%d: invalid goblin value %d" % [step, t.value])
				_check(t.hp > 0 and t.hp <= t.max_hp, "chaos@%d: bad hp %d/%d" % [step, t.hp, t.max_hp])
	# run-state sanity
	_check(rs.gold >= 0, "chaos@%d: negative gold %d" % [step, rs.gold])
	_check(rs.score >= 0, "chaos@%d: negative score" % step)
	_check(rs.player_hp <= rs.player_max_hp, "chaos@%d: hp %d > max %d" % [step, rs.player_hp, rs.player_max_hp])
	if not rs.over:
		_check(rs.player_hp > 0, "chaos@%d: dead but not over (hp=%d)" % [step, rs.player_hp])
	# HUD reflects state
	_check(g._hud._score.text == str(rs.score), "chaos@%d: HUD score desync (%s vs %d)" % [step, g._hud._score.text, rs.score])
	_check(g._hud._gold.text == str(rs.gold), "chaos@%d: HUD gold desync" % step)


func _review_shot(name: String) -> void:
	await _wait(0.25)
	await RenderingServer.frame_post_draw
	var folder := "/tmp/gs2048_mobile_review"
	DirAccess.make_dir_recursive_absolute(folder)
	_check(get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png")) == OK, "visual_review: " + name)


func _s_visual_review() -> void:
	get_window().size = Vector2i(393, 873)
	SaveManager.saved_run = {}
	TranslationServer.set_locale("es")
	_main._show_splash()
	await _wait(0.7)
	await _review_shot("menu")
	SaveManager.chapter_stars = {1: 2, 2: 1}   # 3 stars: the Shield and the Bomb open
	var unlocks := UnlocksPanel.new()
	unlocks.open(_main._current)
	await _review_shot("unlocks")
	unlocks._scroll.scroll_vertical = 10000
	await _review_shot("unlocks_bottom")
	unlocks.queue_free()
	SaveManager.chapter_stars = {}
	await get_tree().process_frame
	for page in [&"about", &"privacy"]:
		var info := InfoPanel.new()
		info.open(page, _main._current)
		await _review_shot(String(page))
		info.queue_free()
		await get_tree().process_frame
	var g := await _start(&"story")
	var tiles: Array = []
	var index := 0
	for rank in GoblinDB.STATS:
		tiles.append(_goblin(rank, index / 4, index % 4))
		index += 1
	tiles.append(_special(BoardTile.Kind.SHOP, 2, 0))
	tiles.append(_special(BoardTile.Kind.CHEST, 2, 1))
	_set_board(g, tiles)
	g._rs.moves_count = 12
	g._post_move()
	await _review_shot("ranks_warning")
	g._rs.moves_count = 14
	g._post_move()
	await _review_shot("horde_next")
	g._unlocked = {}
	g._open_shop()
	await _review_shot("shop_locked")
	var shop := _find_panel(g, "ShopPanel") as ShopPanel
	shop._close()
	_main._show_splash()
	await _wait(0.6)
	await _review_shot("menu_continue")


func _s_audio_settings() -> void:
	await _wait(0.6)
	SaveManager.set_audio_enabled(&"Music", true)
	SaveManager.set_audio_enabled(&"SFX", true)
	SaveManager.set_audio_volume(&"Music", 1.0)
	SaveManager.set_audio_volume(&"SFX", 1.0)
	var music_bus := AudioServer.get_bus_index(&"Music")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	var splash := _main._current as SplashScreen
	var button := _find_button(splash, "SoundButton")
	await _touch_tap(button.get_global_rect().get_center())
	var panel := _find_panel(splash, "AudioPanel") as AudioPanel
	_check(panel != null, "audio: speaker button opens settings by touch")
	if panel == null: return
	var music_toggle := panel._toggles[&"Music"] as Button
	await _touch_tap(music_toggle.get_global_rect().get_center())
	_check(not SaveManager.music_enabled and AudioServer.is_bus_mute(music_bus), "audio: music toggle mutes Music bus")
	_check(not AudioServer.is_bus_mute(sfx_bus), "audio: music mute leaves SFX audible")
	AudioManager.play_music(&"game")
	_check(AudioServer.is_bus_mute(music_bus), "audio: changing music track preserves mute")
	await _touch_tap(music_toggle.get_global_rect().get_center())
	var music_slider := panel._sliders[&"Music"] as HSlider
	var rect := music_slider.get_global_rect()
	await _touch_drag(rect.position + Vector2(rect.size.x - 8, rect.size.y / 2), rect.position + Vector2(rect.size.x * 0.4, rect.size.y / 2))
	_check(SaveManager.music_volume > 0.25 and SaveManager.music_volume < 0.55, "audio: native drag adjusts music volume")
	_check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), SaveManager.music_volume), "audio: music slider changes actual bus volume")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), 0.0), "audio: music volume leaves SFX unchanged")
	var effects_slider := panel._sliders[&"SFX"] as HSlider
	effects_slider.value = 25
	_check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(sfx_bus)), 0.25), "audio: independent effects volume reaches bus")
	var slot := AudioManager._sfx_idx
	await _touch_tap(panel._preview.get_global_rect().get_center())
	_check(AudioManager._sfx_idx != slot, "audio: test sound uses SFX playback pool")
	await _touch_tap((panel._toggles[&"SFX"] as Button).get_global_rect().get_center())
	_check(not SaveManager.sfx_enabled and AudioServer.is_bus_mute(sfx_bus), "audio: effects toggle mutes SFX bus")
	_check(panel._preview.disabled and not effects_slider.editable, "audio: disabled effects disable preview and slider")
	_check(not AudioServer.is_bus_mute(music_bus), "audio: effects mute leaves music audible")
	slot = AudioManager._sfx_idx
	AudioManager.play_sfx(&"coin")
	_check(AudioManager._sfx_idx == slot, "audio: disabled effects do not start playback")
	_check(is_equal_approx(SaveManager.sfx_volume, 0.25), "audio: muting remembers the volume")
	music_slider.value = 0
	_check(AudioServer.is_bus_mute(music_bus) and is_finite(AudioServer.get_bus_volume_db(music_bus)), "audio: zero percent is silent without infinite gain")
	music_slider.value = 38
	await _touch_tap(_find_button(panel, "CloseButton").get_global_rect().get_center())
	SaveManager.music_volume = 1.0
	SaveManager.sfx_volume = 1.0
	SaveManager.sfx_enabled = true
	SaveManager.load_all()
	AudioManager.apply_settings()
	_check(is_equal_approx(SaveManager.music_volume, 0.38) and is_equal_approx(SaveManager.sfx_volume, 0.25) and not SaveManager.sfx_enabled, "audio: both volumes and mute survive disk reload")

	var g := await _start(&"story")
	await _wait(0.3)
	await _touch_tap(_find_button(g, "SoundButton").get_global_rect().get_center())
	panel = _find_panel(g, "AudioPanel") as AudioPanel
	_check(panel != null and g._modal_open, "audio: in-game speaker opens same settings")
	var moves0 := g._rs.moves_count
	g._on_swipe(&"right")
	_check(g._rs.moves_count == moves0, "audio: settings modal blocks board moves")
	if panel:
		await _touch_tap(_find_button(panel, "CloseButton").get_global_rect().get_center())
		_check(not g._modal_open, "audio: closing settings resumes board input")

	# Old saves have only music_enabled; new fields must default without losing it.
	SaveManager.save()
	var cfg := ConfigFile.new()
	cfg.load(SaveManager.save_path)
	cfg.set_value("settings", "music_enabled", false)
	for key in ["sfx_enabled", "music_volume", "sfx_volume"]:
		cfg.erase_section_key("settings", key)
	cfg.save(SaveManager.save_path)
	SaveManager.load_all()
	AudioManager.apply_settings()
	_check(not SaveManager.music_enabled and SaveManager.sfx_enabled and SaveManager.music_volume == 1.0 and SaveManager.sfx_volume == 1.0, "audio: legacy save keeps music choice and defaults new controls")
	AudioManager.play_music(&"menu")
	_check(AudioServer.is_bus_mute(music_bus), "audio: loaded mute survives returning to menu")
	cfg.set_value("settings", "music_volume", 20)
	cfg.set_value("settings", "sfx_volume", "broken")
	cfg.save(SaveManager.save_path)
	SaveManager.load_all()
	_check(SaveManager.music_volume == 1.0 and SaveManager.sfx_volume == 1.0, "audio: invalid saved volumes are clamped or defaulted")


func _s_audio_visuals() -> void:
	get_window().size = Vector2i(393, 873)
	for locale in ["es", "en"]:
		TranslationServer.set_locale(locale)
		_main._show_splash()
		await _wait(0.6)
		await _review_shot("audio_menu_" + locale)
		var panel := AudioPanel.new()
		panel.open(_main._current)
		await _review_shot("audio_panel_" + locale)
		panel._close()
		await get_tree().process_frame


func _check_locale_layout(root: Node, label: String) -> void:
	var failures: Array[String] = []
	_collect_overflow(root, failures)
	_check(failures.is_empty(), "locale_layout: %s %s" % [label, "; ".join(failures)])


func _collect_overflow(root: Node, failures: Array[String]) -> void:
	if root is Control and root.is_visible_in_tree():
		var rect: Rect2 = root.get_global_rect()
		var width := get_viewport().get_visible_rect().size.x
		if rect.position.x < -1 or rect.end.x > width + 1:
			failures.append("%s x=%.0f width=%.0f" % [root.name, rect.position.x, rect.size.x])
		# Main modal panels must also fit vertically; scroll contents may be taller.
		if root is PanelContainer and root.get_parent() is CenterContainer:
			if rect.position.y < -1 or rect.end.y > get_viewport().get_visible_rect().size.y + 1:
				failures.append("%s y=%.0f height=%.0f" % [root.name, rect.position.y, rect.size.y])
	for child in root.get_children():
		_collect_overflow(child, failures)


var _store_vp: SubViewport


func _mount_store_viewport(pixels: Vector2i, layout: Vector2) -> void:
	var vp := _store_vp
	if vp == null:
		vp = SubViewport.new()
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.disable_3d = true
		vp.transparent_bg = false
		vp.handle_input_locally = true
		var container := SubViewportContainer.new()
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# stretch would resize the viewport down to the desktop window.
		container.stretch = false
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_tree().root.add_child(container)
		container.add_child(vp)
		var parent := _main.get_parent()
		parent.remove_child(_main)
		vp.add_child(_main)
		_store_vp = vp
	vp.size = pixels
	vp.size_2d_override = layout
	vp.size_2d_override_stretch = true
	await get_tree().process_frame
	vp.size = pixels
	vp.size_2d_override = layout
	vp.size_2d_override_stretch = true
	await get_tree().process_frame
	_main._apply_safe_area()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# Store raw material (sprint 09). The compositor (tools/store_shots.py) turns it into the store images.
# `godot -- qa=store_raw` renders, per language and scene, exports/store/raw/<locale>/<NN-id>/:
#   phone.png (1032x2237 over a 393x852 layout), tablet.png (1560x2080 over 639x852), the crops of the 5x pass
#   (hero.png, callout.png, skin_<id>.png) and rects.json (the layout rects of every prop, per pass).
# Debug: `raw_locale=en` and `raw_scene=03` limit the run. The spec is docs/arte/capturas-tienda.md.
# ---------------------------------------------------------------------------

const _RAW_DIR := "res://exports/store/raw"
const _RAW_LOCALES: Array[StringName] = [&"en", &"es", &"pt_BR", &"fr", &"de", &"it"]
const _RAW_SCENES: Array[String] = ["01-merge", "02-boss", "03-horde", "04-shop", "05-chapters", "06-endless", "07-golden"]
const _RAW_PASSES: Array[Dictionary] = [
	{"id": "phone", "pixels": Vector2i(1032, 2237), "layout": Vector2(393, 852)},
	{"id": "tablet", "pixels": Vector2i(1560, 2080), "layout": Vector2(639, 852)},
	{"id": "x5", "pixels": Vector2i(1965, 4260), "layout": Vector2(393, 852)},
]
const _RAW_SCALE := 5.0   # the 5x pass: pixels per layout unit
const _RAW_SKINS: Array[StringName] = [&"frost", &"violet", &"royal"]
const _RAW_MILESTONES: Array[String] = ["rank_128", "kill_300", "hordes_20", "rank_256"]


func _s_store_raw() -> void:
	# The desktop window cannot reach these pixel sizes; every pass renders in a SubViewport.
	var started := Time.get_ticks_msec()
	var only_locale := ""
	var only_scene := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("raw_locale="):
			only_locale = String(a).trim_prefix("raw_locale=")
		elif String(a).begins_with("raw_scene="):
			only_scene = String(a).trim_prefix("raw_scene=")
	DirAccess.make_dir_recursive_absolute(_RAW_DIR)
	# Generated store media must not be imported or included in game exports.
	var ignore := FileAccess.open("res://exports/.gdignore", FileAccess.WRITE)
	if ignore:
		ignore.close()
	for locale in _RAW_LOCALES:
		if only_locale != "" and String(locale) != only_locale:
			continue
		SaveManager.language = locale
		TranslationServer.set_locale(String(locale))
		for scene in _RAW_SCENES:
			if only_scene != "" and not scene.begins_with(only_scene):
				continue
			var dir := "%s/%s/%s" % [_RAW_DIR, String(locale), scene]
			DirAccess.make_dir_recursive_absolute(dir)
			var rects := {}
			for pass_def in _RAW_PASSES:
				await _mount_store_viewport(pass_def.pixels, pass_def.layout)
				_raw_profile()
				var out := {}
				rects[pass_def.id] = out
				await _raw_scene(scene, String(pass_def.id), dir, out)
			var f := FileAccess.open(dir.path_join("rects.json"), FileAccess.WRITE)
			_check(f != null, "store_raw: %s/%s rects.json" % [locale, scene])
			if f != null:
				f.store_string(JSON.stringify(rects, "\t"))
				f.close()
			print("[store_raw] %s %s (%.0f s)" % [locale, scene, (Time.get_ticks_msec() - started) / 1000.0])
	TranslationServer.set_locale(String(_bak_lang))
	print("[store_raw] done in %.0f s" % ((Time.get_ticks_msec() - started) / 1000.0))


## The profile every scene shows: 11 stars of chapters (all the items and chapter 6 open), four Endless milestones, the
## classic skin, no hints and no saved run.
func _raw_profile() -> void:
	_silence_hints()
	SaveManager.chapter_stars = {1: 3, 2: 3, 3: 2, 4: 2, 5: 1}
	SaveManager.milestones_done = {}
	for id in _RAW_MILESTONES:
		SaveManager.milestones_done[id] = true
	SaveManager.selected_skin = GoblinSkins.DEFAULT
	SaveManager.saved_run = {}


func _raw_scene(scene: String, pass_id: String, dir: String, out: Dictionary) -> void:
	match scene:
		"01-merge": await _raw_01(pass_id, dir, out)
		"02-boss": await _raw_02(pass_id, dir, out)
		"03-horde": await _raw_03(pass_id, dir, out)
		"04-shop": await _raw_04(pass_id, dir, out)
		"05-chapters": await _raw_05(pass_id, dir, out)
		"06-endless": await _raw_06(pass_id, dir, out)
		"07-golden": await _raw_07(pass_id, dir, out)


## What the viewport shows now, as RGB8 (the store rejects PNGs that carry alpha).
func _raw_grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := _store_vp.get_texture().get_image()
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	return img


func _raw_save(img: Image, path: String, expected := Vector2i.ZERO) -> void:
	var ok := img.save_png(path) == OK
	if expected != Vector2i.ZERO:
		ok = ok and img.get_size() == expected
	_check(ok, "store_raw: %s %s" % [path.trim_prefix(_RAW_DIR + "/"), img.get_size()])


## The phone and tablet passes save the whole screen; the 5x pass saves the crops its scene asks for.
func _raw_screen(pass_id: String, dir: String) -> void:
	for p in _RAW_PASSES:
		if p.id == pass_id and pass_id != "x5":
			_raw_save(await _raw_grab(), dir.path_join(pass_id + ".png"), p.pixels)


## Crops a layout rect out of the 5x render and saves it as `<name>.png`; the rect goes to rects.json.
func _raw_prop(img: Image, rect: Rect2, name: String, dir: String, out: Dictionary) -> void:
	var box := Rect2i(Vector2i((rect.position * _RAW_SCALE).round()), Vector2i((rect.size * _RAW_SCALE).round()))
	out[name] = _raw_rect(rect)
	_raw_save(img.get_region(box), dir.path_join(name + ".png"))


func _raw_rect(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]


## The board's and the event log panel's layout rects go to rects.json: the compositor keeps the protagonists below the
## board and puts the coin and the hit below the log.
func _raw_board_rect(g: GameScene, out: Dictionary) -> void:
	var board: Rect2 = g._board.get_global_rect()
	var log: Rect2 = g._hud.log_rect()
	out["board"] = _raw_rect(board)
	out["log"] = _raw_rect(log)
	_check(absf(log.end.y - (board.end.y + 71.0)) <= 1.0, "store_raw: the log ends 71 below the board (%.1f)" % (log.end.y - board.end.y))


## A chapter run with the numbers every scene sets; the spawns are off so the board stays as drawn.
func _raw_chapter(n: int, hp: int, gold: int, score: int, kills: int) -> GameScene:
	var g := await _start_chapter(n)
	if g == null:
		_check(false, "store_raw: chapter %d boots" % n)
		return null
	g._engine.spawn_enabled = false
	g._rs.player_hp = hp
	g._rs.gold = gold
	g._rs.score = score
	g._rs.kills = kills
	return g


func _raw_endless(hp: int, gold: int, score: int, kills: int) -> GameScene:
	var g := await _start(&"endless")
	if g == null:
		_check(false, "store_raw: endless boots")
		return null
	g._engine.spawn_enabled = false
	g._rs.player_hp = hp
	g._rs.gold = gold
	g._rs.score = score
	g._rs.kills = kills
	return g


## Puts the tiles `rows[r][c]` on the board: a value (rank), 0 for an empty cell, or a BoardTile as it is.
## `hurt` maps "r,c" to the hit points the goblin has left.
func _raw_board(g: GameScene, rows: Array, hurt := {}) -> void:
	var tiles: Array = []
	for r in 4:
		for c in 4:
			var cell: Variant = rows[r][c]
			if cell is BoardTile:
				cell.row = r
				cell.col = c
				tiles.append(cell)
			elif int(cell) > 0:
				var t := _goblin(int(cell), r, c)
				if hurt.has("%d,%d" % [r, c]):
					t.hp = int(hurt["%d,%d" % [r, c]])
				tiles.append(t)
	_set_board(g, tiles)


## The HUD and the board catch up with the numbers just set. The Endless milestones the numbers reach count as done
## already, so no "milestone reached" notice covers the log.
func _raw_refresh(g: GameScene) -> void:
	for id in EndlessMilestones.reached(g._rs):
		SaveManager.milestones_done[String(id)] = true
	g._rs.stats_changed.emit()
	g._rs.items_changed.emit()
	g._post_move()
	g._hud.refresh()


func _raw_01(pass_id: String, dir: String, out: Dictionary) -> void:
	var g := await _raw_chapter(1, 17, 48, 212, 31)
	if g == null: return
	g._rs.kill_streak = 1
	_raw_board(g, [[2, 2, 4, 8], [2, 2, 16, 0], [8, 4, 32, 0], [64, 0, 4, 2]])
	# 9 moves to the horde once the swipe is played.
	g._rs.moves_count = g._rs.moves_per_attack() - 9 - 1
	_raw_refresh(g)
	await _wait(0.6)
	if pass_id == "x5":
		var img := await _raw_grab()
		_raw_prop(img, g._board.cell_rect_global(0, 0), "hero", dir, out)
		return
	out["hero"] = _raw_rect(g._board.cell_rect_global(0, 0))
	g._on_swipe(&"left")
	await _wait(0.18)
	_raw_board_rect(g, out)   # the massacre banner has pushed the board down by now
	_check(g._rs.kills == 33, "store_raw 01: two kills (%d)" % g._rs.kills)
	_check(g._rs.kill_streak == 2, "store_raw 01: streak 2 (%d)" % g._rs.kill_streak)
	_check(g._rs.moves_until_horde() == 9, "store_raw 01: horde in 9 (%d)" % g._rs.moves_until_horde())
	_check(g._hud._streak_banner.visible, "store_raw 01: the massacre banner is up")
	await _raw_screen(pass_id, dir)


func _raw_02(pass_id: String, dir: String, out: Dictionary) -> void:
	var g := await _raw_chapter(6, 15, 210, 3480, 48)
	if g == null: return
	g._rs.boss_phase = RunState.BOSS_ALIVE
	g._rs.boss_countdown = 3
	var wall := _special(BoardTile.Kind.BLOCKED, 2, 2)
	wall.turns_left = 3
	_raw_board(g, [
		[16, 2, 64, 8],
		[0, _boss(6, 37, 1, 1, 3), 4, 4],
		[4, 2, wall, 8],
		[32, 128, 2, 0]], {"0,2": 18, "3,0": 9, "3,1": 31})
	# 4 moves to the horde once the swipe is played.
	g._rs.moves_count = g._rs.moves_per_attack() - 4 - 1
	_raw_refresh(g)
	await _wait(0.6)
	var boss_rect: Rect2 = g._board.cell_rect_global(1, 1)
	g._on_swipe(&"left")
	var boss := GridEngine.find_boss(g._grid)
	_check(boss != null and boss.hp == 35, "store_raw 02: the boss is at 35 (%s)" % (boss.hp if boss != null else -1))
	_check(g._rs.forecast_horde(g._grid).damage == 8, "store_raw 02: forecast -8 (%d)" % g._rs.forecast_horde(g._grid).damage)
	_check(g._rs.moves_until_horde() == 4, "store_raw 02: horde in 4 (%d)" % g._rs.moves_until_horde())
	out["hero"] = _raw_rect(boss_rect)
	if pass_id == "x5":
		await _wait(1.0)
		boss_rect = g._board.cell_rect_global(1, 1)
		var img := await _raw_grab()
		_raw_prop(img, boss_rect, "hero", dir, out)
		return
	await _wait(0.2)
	_raw_board_rect(g, out)
	await _raw_screen(pass_id, dir)


func _raw_03(pass_id: String, dir: String, out: Dictionary) -> void:
	var g := await _raw_chapter(4, 14, 160, 1290, 22)
	if g == null: return
	_raw_board(g, [
		[2, 4, 8, 16],
		[32, 64, 128, 64],
		[8, 16, 0, 4],
		[0, 2, 0, 8]], {"1,0": 9, "1,2": 22, "1,3": 19})
	g._rs.moves_count = g._rs.moves_per_attack() - 2
	_raw_refresh(g)
	await _wait(0.6)
	var forecast: Dictionary = g._rs.forecast_horde(g._grid)
	_check(g._rs.moves_until_horde() == 2, "store_raw 03: horde in 2 (%d)" % g._rs.moves_until_horde())
	_check(int(forecast.damage) == g._rs.chapter.horde_cap, "store_raw 03: the warning shows the chapter cap (%d)" % int(forecast.damage))
	_check(g._hud._forecast_label.visible and g._hud._forecast_label.text == "-%d" % int(forecast.damage), "store_raw 03: the heart reads %s" % g._hud._forecast_label.text)
	_check(g._board._danger.visible, "store_raw 03: the board has its red frame")
	# The crop is a little wider and taller than the row, so the "-5" does not touch the frame.
	var row: Rect2 = g._hud.zone_rect(&"horde").grow_individual(4, 2, 4, 2)
	_raw_board_rect(g, out)
	out["callout"] = _raw_rect(row)
	if pass_id == "x5":
		var img := await _raw_grab()
		_raw_prop(img, row, "callout", dir, out)
		return
	await _raw_screen(pass_id, dir)


func _raw_04(pass_id: String, dir: String, out: Dictionary) -> void:
	var g := await _raw_chapter(2, 18, 320, 0, 0)
	if g == null: return
	_raw_board(g, [
		[4, 8, 0, 2],
		[_special(BoardTile.Kind.CHEST, 1, 0), 16, 2, 0],
		[0, 4, 0, 8],
		[2, 0, 32, 4]])
	_raw_refresh(g)
	var shop := ShopPanel.new()
	shop.open(g._rs, g._unlocked, g, [&"healthPotion", &"shield", &"bomb", &"poison"])
	await _wait(0.5)
	_check(shop.is_inside_tree(), "store_raw 04: the shop is open")
	_raw_board_rect(g, out)
	if pass_id != "x5":
		await _raw_screen(pass_id, dir)


func _raw_05(pass_id: String, dir: String, _out: Dictionary) -> void:
	# The chapter select totals chapter AND Endless-milestone stars over the chapters' 18, so the milestones stay off
	# here: the screen reads 11/18 (with the four milestones it would read 20/18).
	SaveManager.milestones_done = {}
	_main._show_chapters()
	await _wait(0.7)
	if pass_id == "x5":
		return
	var chapters := 0
	for n in range(1, 7):
		if SaveManager.chapter_unlocked(n):
			chapters += 1
	_check(chapters == 6, "store_raw 05: the 6 chapters are open (%d)" % chapters)
	var expected := tr(&"starsTotal").format({"n": 11, "max": 18})
	_check(_raw_has_label(_main._current, expected), "store_raw 05: the screen says %s" % expected)
	await _raw_screen(pass_id, dir)


func _raw_has_label(root: Node, text: String) -> bool:
	if root is Label and (root as Label).text == text:
		return true
	for child in root.get_children():
		if _raw_has_label(child, text):
			return true
	return false


func _raw_06(pass_id: String, dir: String, out: Dictionary) -> void:
	var g := await _raw_endless(12, 640, 18450, 214)
	if g == null: return
	for id in [&"sword", &"shield", &"bomb"]:
		g._rs.apply_item(id)
	g._rs.horde_hits = 23
	g._rs.moves_count = 300
	# 5 moves to the horde, with the interval of the hit that comes next.
	g._rs.horde_last_move = g._rs.moves_count + 5 - g._rs.moves_per_attack()
	_raw_board(g, [
		[256, 128, 64, 32],
		[8, 16, 64, 4],
		[2, 0, 8, 2],
		[4, 2, 0, 16]], {"0,1": 33, "1,2": 12})
	_raw_refresh(g)
	await _wait(0.6)
	_check(g._rs.moves_until_horde() == 5, "store_raw 06: horde in 5 (%d)" % g._rs.moves_until_horde())
	var tile: Rect2 = g._board.cell_rect_global(0, 0)
	_raw_board_rect(g, out)
	out["hero"] = _raw_rect(tile)
	if pass_id == "x5":
		var img := await _raw_grab()
		_raw_prop(img, tile, "hero", dir, out)
		return
	await _raw_screen(pass_id, dir)


func _raw_07(pass_id: String, dir: String, out: Dictionary) -> void:
	_check(SaveManager.select_skin(&"ember"), "store_raw 07: the ember skin is open")
	var g := await _raw_endless(16, 1180, 9120, 139)
	if g == null:
		SaveManager.selected_skin = GoblinSkins.DEFAULT
		return
	g._rs.horde_hits = 14
	g._rs.moves_count = 200
	g._rs.horde_last_move = g._rs.moves_count + 9 - g._rs.moves_per_attack()
	var gold_tile := _goblin(8, 3, 0, true)
	_raw_board(g, [
		[64, 32, 16, 8],
		[8, 4, 2, 0],
		[0, 16, 0, 4],
		[gold_tile, 0, 2, 0]])
	_raw_refresh(g)
	await _wait(0.6)
	var tile: Rect2 = g._board.cell_rect_global(3, 0)
	_raw_board_rect(g, out)
	out["hero"] = _raw_rect(tile)
	if pass_id == "x5":
		var img := await _raw_grab()
		_raw_prop(img, tile, "hero", dir, out)
		await _raw_skin_props(dir)
	else:
		await _raw_screen(pass_id, dir)
	# Put the skin back: the next scenes and the player's own save see the classic one.
	SaveManager.selected_skin = GoblinSkins.DEFAULT


## goblin-2 with the palette swap of each skin, 32x32 on a transparent background.
func _raw_skin_props(dir: String) -> void:
	var texture := load("res://assets/sprites/goblins/goblin-2.png") as Texture2D
	for id in _RAW_SKINS:
		var vp := SubViewport.new()
		vp.size = Vector2i(32, 32)
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var rect := TextureRect.new()
		rect.texture = texture
		rect.size = Vector2(32, 32)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.material = Fx.skin_material(id)
		vp.add_child(rect)
		get_tree().root.add_child(vp)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		vp.queue_free()
		_check(img.get_size() == Vector2i(32, 32) and rect.material != null, "store_raw 07: skin_%s" % id)
		_raw_save(img, dir.path_join("skin_%s.png" % id), Vector2i(32, 32))


func _locale_capture(locale: StringName, screen: String, capture: bool) -> void:
	# Capture after scene fades finish, with the actual portrait viewport.
	await _wait(0.35)
	_check_locale_layout(_main._current, "%s/%s" % [locale, screen])
	if not capture: return
	await RenderingServer.frame_post_draw
	var folder := "res://exports/store/screenshots/" + String(locale)
	DirAccess.make_dir_recursive_absolute(folder)
	# Generated store media must not be imported or included in game exports.
	var ignore := FileAccess.open("res://exports/.gdignore", FileAccess.WRITE)
	if ignore: ignore.close()
	_check(get_viewport().get_texture().get_image().save_png(folder.path_join(screen + ".png")) == OK,
		"locale_visuals: %s/%s" % [locale, screen])


func _s_locale_visuals() -> void:
	# Confirm a valid opening move before rendering the store review.
	await _s_core()
	await _s_locale_layout(true)


func _s_locale_layout(capture := false, lock_phone := true, locales: Array = []) -> void:
	# Test the phone width in headless runs too. Large macOS windows are clamped
	# by the screen, changing the aspect ratio and concealing narrow-screen bugs.
	if lock_phone:
		get_window().size = Vector2i(393, 852)
		await get_tree().process_frame
	var chosen: Array = GameLocale.NAMES.keys() if locales.is_empty() else locales
	for locale in chosen:
		SaveManager.language = locale
		TranslationServer.set_locale(String(locale))
		SaveManager.saved_run = {}
		SaveManager.chapter_stars = {1: 2, 2: 1}   # 3 stars: some items open, some closed
		SaveManager.classic_records = []
		_main._show_splash()
		await _wait(0.7)
		await _locale_capture(locale, "menu", capture)
		var splash := _main._current as SplashScreen
		var picker := LanguagePanel.new()
		picker.open(splash)
		await _locale_capture(locale, "language", capture)
		picker.queue_free()
		await get_tree().process_frame
		var audio := AudioPanel.new()
		audio.open(splash)
		await _locale_capture(locale, "audio", capture)
		audio._close()
		await get_tree().process_frame
		var unlocks := UnlocksPanel.new()
		unlocks.open(splash)
		await _locale_capture(locale, "unlocks", capture)
		unlocks._scroll.scroll_vertical = 10000
		await _locale_capture(locale, "unlocks_bottom", capture)
		unlocks.queue_free()
		await get_tree().process_frame
		var howto := HowToPanel.new()
		howto.open(splash)
		await _locale_capture(locale, "howto", capture)
		howto.queue_free()
		await get_tree().process_frame
		for page in [&"about", &"privacy"]:
			var info := InfoPanel.new()
			info.open(page, splash)
			await _locale_capture(locale, String(page), capture)
			info.queue_free()
			await get_tree().process_frame
		for populated in [false, true]:
			if populated:
				SaveManager.classic_records = [{"score": 123456, "kills": 123, "xp": 4567, "time": 256, "date": "2026-09-26"}]
			var leaderboard := LeaderboardPanel.new()
			leaderboard.open(splash)
			await _locale_capture(locale, "leaderboard" if populated else "leaderboard_empty", capture)
			leaderboard.queue_free()
			await get_tree().process_frame
		var g := await _start(&"story")
		if g == null: _check(false, "locale_layout: game started"); return
		var tiles: Array = [_goblin(2, 0, 0), _goblin(4, 0, 1), _goblin(8, 0, 2), _goblin(16, 1, 0), _goblin(32, 1, 1), _goblin(64, 1, 2), _special(BoardTile.Kind.SHOP, 2, 0), _special(BoardTile.Kind.CHEST, 2, 1)]
		_set_board(g, tiles)
		g._rs.moves_count = 12
		g._rs.score = 1240
		g._rs.gold = 320
		g._rs.rope_count = 1
		g._rs.damage_bonus = 1   # a possible state: the Sword and the Shield bought, +1 each
		g._rs.damage_reduction = 1
		for item in GoblinDB.SHOP_ITEMS:
			if item.unique:
				var id: StringName = item.id
				g._unlocked[id] = true
				g._rs.purchased_items.append(id)
		g._hud._refresh_items()
		g._post_move()
		await _locale_capture(locale, "gameplay", capture)
		g._rs.moves_count = 14
		g._post_move()
		await _locale_capture(locale, "horde", capture)
		var shop := ShopPanel.new()
		shop.open(g._rs, {}, g)
		shop._offers = [GoblinDB.item_by_id(&"healthPotion"), GoblinDB.item_by_id(&"fireScroll"), GoblinDB.item_by_id(&"shield")]
		for child in shop.get_children():
			shop.remove_child(child)
			child.queue_free()
		shop._build()
		await _locale_capture(locale, "shop", capture)
		shop.queue_free()
		await get_tree().process_frame
		g._rs.over_reason_key = &"reason_slain"
		var gameover := GameOverPanel.new()
		gameover.open(g._rs, g)
		await _locale_capture(locale, "gameover", capture)
		gameover.queue_free()
		await get_tree().process_frame
	TranslationServer.set_locale(String(_bak_lang))


# ---------------------------------------------------------------------------
# Sprint 05 — the chapter 1 tutorial and the first-time messages, through the real scene
# ---------------------------------------------------------------------------

## The swipe that fuses the two goblins of `cells`.
func _fuse_dir(cells: Array) -> StringName:
	return &"left" if cells[0].x == cells[1].x else &"up"


func _hint_visible(g: GameScene, text_key: StringName) -> bool:
	return g._hints.bubble_visible() and g._hints.bubble_text() == tr(text_key).format(TutorialGuide.params(g._rs))


func _s_tutorial() -> void:
	_fresh_hints()
	get_window().size = Vector2i(393, 852)   # the phone layout, also in headless runs
	await get_tree().process_frame
	TranslationServer.set_locale("es")
	var g := await _start_chapter(1)
	if g == null: _check(false, "tutorial: boot"); return
	await _wait(0.4)
	# Step 1: the prepared board, the bubble over the log, the pointer on the pair.
	_check(g._rs.tutorial_step == 0 and g._rs.tutorial_scripted(), "tutorial: a new profile starts chapter 1 on step 1")
	_check(_count_tiles(g._grid) == 3 and g._grid[1][0] != null and g._grid[2][2] != null and g._grid[2][3] != null, "tutorial: ... on the tutorial's board")
	_check(_hint_visible(g, &"tutMerge"), "tutorial: step 1 says to merge two equal goblins")
	var bubble := g._hints.find_child("HintBubble", true, false) as Control
	var log_top := g._hud.log_rect().position.y
	var board_bottom := g._board.global_position.y + g._board.size.y
	_check(bubble != null and bubble.get_global_rect().position.y >= board_bottom - 1.0, "tutorial: the bubble sits below the board, it never covers a tile")
	_check(absf(bubble.get_global_rect().position.y - log_top) <= 1.0, "tutorial: ... and takes the event log's place (same top edge)")
	_check(g._hints.find_child("SkipButton", true, false).visible and not g._hints.find_child("OkButton", true, false).visible, "tutorial: an action step offers Skip and no OK")
	var pointer := g._hints.find_child("HintPointer", true, false) as Control
	var pair_rect: Rect2 = g._board.cell_rect_global(2, 2).merge(g._board.cell_rect_global(2, 3))
	_check(pointer != null and pointer.visible and pointer.get_global_rect().grow(-4).encloses(pair_rect.grow(-1)) and pointer.size.x < pair_rect.size.x + 40, "tutorial: the pointer frames the 4 + 4 pair")
	# The player acts: step 2, a 2 beside the other 2, and the pointer moves to them.
	g._on_swipe(&"left")
	await _wait(0.5)
	_check(g._rs.tutorial_step == 1 and _hint_visible(g, &"tutKill"), "tutorial: the fusion moves on to step 2, the kill")
	var two_cells: Array = TutorialGuide.target(g._rs, g._grid).get("cells", [])
	_check(two_cells.size() == 2 and g._grid[two_cells[0].x][two_cells[0].y].value == 2 and g._grid[two_cells[1].x][two_cells[1].y].value == 2, "tutorial: ... the scripted spawn made a pair of 2s and the pointer marks it")
	_check(g._hud._kills_left.text == tr(&"objHud_kill").format({"cur": 0, "n": 45}), "tutorial: nothing is dead yet")
	g._on_swipe(_fuse_dir(two_cells))
	await _wait(0.5)
	_check(g._rs.kills == 1 and g._rs.tutorial_step == 2 and _hint_visible(g, &"tutGold"), "tutorial: the kill moves on to step 3, the gold")
	_check(g._hints.find_child("OkButton", true, false).visible, "tutorial: an info step offers OK")
	var gold_zone := g._hud.zone_rect(&"gold")
	_check(gold_zone.size != Vector2.ZERO and pointer.visible and absf(pointer.get_global_rect().get_center().y - gold_zone.get_center().y) < 6.0, "tutorial: the pointer is on the gold counter")
	# It never blocks: swiping with the bubble up plays the move.
	var moves_before: int = g._rs.moves_count
	g._on_swipe(&"left")
	g._on_swipe(&"right")
	await _wait(0.3)
	_check(g._rs.moves_count > moves_before and not g._rs.over, "tutorial: swiping with the bubble up plays the moves")
	g._rs.moves_count = moves_before + 2   # two real moves would do it
	g._update_hints()
	await _wait(0.3)
	_check(g._rs.tutorial_step >= 3, "tutorial: an info step ends by itself a couple of moves later")
	# OK closes an info step at once.
	g._rs.tutorial_step = 3
	g._rs.tutorial_shown = g._rs.moves_count
	await _wait(0.3)
	_check(_hint_visible(g, &"tutGoal") and g._hints.bubble_text().contains("45"), "tutorial: step 4 states the goal with its number")
	_check(g._hud.zone_rect(&"goal").size != Vector2.ZERO, "tutorial: ... and the goal row has a rect to point at")
	var ok := g._hints.find_child("OkButton", true, false) as Button
	ok.pressed.emit()
	await _wait(0.3)
	_check(g._rs.tutorial_step == 4 and _hint_visible(g, &"tutHorde"), "tutorial: OK moves on to step 5, the horde countdown")
	var horde_zone := g._hud.zone_rect(&"horde")
	_check(horde_zone.size.x > 200.0 and pointer.visible, "tutorial: the pointer frames the countdown and the forecast")
	ok.pressed.emit()
	await _wait(0.3)
	_check(g._rs.tutorial_step == 5 and not g._hints.bubble_visible(), "tutorial: the first hit is waited for: no bubble until it lands")
	# The first horde hit.
	g._engine.spawn_enabled = false
	_set_board(g, [_goblin(2, 0, 0), _goblin(4, 1, 3), _goblin(8, 3, 0)])
	g._rs.moves_count = g._rs.moves_per_attack() - 1
	g._on_swipe(&"right")
	await _wait(1.0)
	_check(g._rs.horde_hits == 1 and g._rs.tutorial_step == 5 and _hint_visible(g, &"tutHit"), "tutorial: the first horde hit shows step 6")
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.3)
	_check(g._rs.tutorial_step == 6 and not g._hints.bubble_visible(), "tutorial: the boss step waits for the boss")
	# The boss: its step shows after the notice, and the first-time boss message is not repeated.
	_trigger_boss(g)
	await _wait(0.3)
	_check(g._intro_active and not g._hints.bubble_visible(), "tutorial: nothing shows during the boss notice")
	g._skip_intro()
	await _wait(0.5)
	_check(_hint_visible(g, &"tutBoss"), "tutorial: the boss step shows once it has landed")
	_check(SaveManager.hint_seen(Hints.BOSS) and g._hints.queued().is_empty(), "tutorial: ... it stands for the boss message too")
	var boss_rect := g._hint_locate({"tile": &"boss"})
	_check(boss_rect.size != Vector2.ZERO and pointer.visible, "tutorial: the pointer is on the boss")
	g._rs.moves_count += 4
	g._update_hints()
	await _wait(0.3)
	_check(not TutorialGuide.active(g._rs) and SaveManager.tutorial_done() and not g._hints.bubble_visible(), "tutorial: the last step ends the tutorial for good")

	# Skip: from the first bubble, for this run and the next ones.
	_fresh_hints()
	var g2 := await _start_chapter(1)
	await _wait(0.4)
	_check(g2 != null and g2._rs.tutorial_step == 0 and g2._hints.bubble_visible(), "tutorial skip: a new profile gets the tutorial again")
	g2._hints.find_child("SkipButton", true, false).pressed.emit()
	await _wait(0.3)
	_check(g2._rs.tutorial_step == -1 and not g2._hints.bubble_visible() and SaveManager.tutorial_done(), "tutorial skip: Skip ends it")
	_check(int(SaveManager.saved_run.get("tutorial", {"x": 1}).size()) == 0, "tutorial skip: ... the saved run carries no tutorial")
	g2._on_swipe(&"left")
	await _wait(0.3)
	_check(g2._rs.moves_count <= 1, "tutorial skip: the run goes on")
	# Next time chapter 1 plays without it, on the chapter's own board.
	g2.menu_requested.emit()
	await _wait_current(func(c): return c is SplashScreen)
	var g3 := await _start_chapter(1)
	await _wait(0.3)
	_check(g3 != null and g3._rs.tutorial_step == -1 and not g3._hints.bubble_visible(), "tutorial skip: later runs of chapter 1 have no tutorial")
	_check(g3._grid[0][0] != null and g3._grid[0][1] != null and g3._grid[1][0] == null, "tutorial skip: ... and the chapter's usual board")

	# Repeat from the chapter select.
	g3.menu_requested.emit()
	await _wait_current(func(c): return c is SplashScreen)
	await _wait(0.5)
	_find_button(_main._current, "StoryButton").pressed.emit()
	var select := await _wait_current(func(c): return c is ChapterSelect) as ChapterSelect
	await _wait(0.4)
	var repeat := _find_button(select, "RepeatTutorialButton")
	_check(repeat != null, "tutorial repeat: the chapter select offers Repeat tutorial")
	if repeat == null:
		return
	repeat.pressed.emit()
	var g4 := await _await_game()
	await _wait(0.4)
	_check(g4 != null and g4._rs.tutorial_step == 0 and g4._rs.chapter.id == 1 and _hint_visible(g4, &"tutMerge"), "tutorial repeat: chapter 1 starts with its tutorial from step 1")
	_check(g4._grid[1][0] != null and g4._grid[0][1] == null, "tutorial repeat: ... on the tutorial's board")
	_check(SaveManager.tutorial_done(), "tutorial repeat: the profile still says it is done")
	# Try again after a defeat keeps the tutorial of a repeat.
	g4._rs.player_hp = 1
	g4._rs.moves_count = g4._rs.moves_per_attack() - 1
	g4._engine.spawn_enabled = false
	_set_board(g4, [_goblin(2, 0, 3), _goblin(4, 1, 3), _goblin(8, 2, 3)])
	g4._on_swipe(&"left")
	await _wait(1.2)
	var panel := _find_game_over(g4)
	_check(panel != null, "tutorial repeat: a defeat opens the result")
	if panel != null:
		_find_button(panel, "RetryButton").pressed.emit()
		await _wait(0.5)
		_check(g4._rs.tutorial_step == 0 and not g4._rs.over and g4._hints.bubble_visible(), "tutorial repeat: Try again plays the tutorial again")

	# Continue: the step is saved and comes back.
	_fresh_hints()
	var g5 := await _start_chapter(1)
	await _wait(0.4)
	g5._on_swipe(&"left")
	await _wait(0.5)
	var step_then: int = g5._rs.tutorial_step
	_check(step_then >= 1 and int(SaveManager.saved_run.tutorial.step) == step_then, "tutorial continue: the run stores its step (%d)" % step_then)
	g5.menu_requested.emit()
	await _wait_current(func(c): return c is SplashScreen)
	await _wait(0.6)
	_find_button(_main._current, "ContinueButton").pressed.emit()
	var g6 := await _await_game()
	await _wait(0.5)
	_check(g6 != null and g6._rs.tutorial_step == step_then and g6._hints.bubble_visible(), "tutorial continue: Continue brings the same step back, with its bubble")


## First-time messages: queued one at a time, saved, never during the boss notice or over a panel.
func _s_first_time_hints() -> void:
	_fresh_hints()
	get_window().size = Vector2i(393, 852)
	await get_tree().process_frame
	SaveManager.tutorial_step = TutorialGuide.count()   # no tutorial in the way
	var g := await _start_chapter(2)
	if g == null: _check(false, "hints: boot"); return
	await _wait(0.4)
	_check(not g._hints.bubble_visible(), "hints: nothing shows before there is something to explain")
	g._engine.spawn_enabled = false
	var chest := _special(BoardTile.Kind.CHEST, 2, 2)
	var shop := _special(BoardTile.Kind.SHOP, 0, 3)
	_set_board(g, [_goblin(2, 0, 0), _goblin(4, 1, 0), chest, shop])
	g._handle_event({"type": &"spawn", "tile": chest, "at": Vector2i(2, 2), "chest": true})
	g._handle_event({"type": &"spawn", "tile": shop, "at": Vector2i(0, 3)})
	g._post_move()
	await _wait(0.4)
	_check(g._hints.current_hint() == Hints.CHEST and _hint_visible(g, &"hint_chest"), "hints: a chest on the board explains the chest")
	_check(g._hints.queued() == [Hints.SHOP], "hints: the shop waits its turn (one message at a time)")
	var pointer := g._hints.find_child("HintPointer", true, false) as Control
	var chest_rect := g._board.cell_rect_global(2, 2)
	_check(pointer.visible and pointer.get_global_rect().grow(-4).encloses(chest_rect.grow(-1)) and pointer.size.x < chest_rect.size.x + 30, "hints: the pointer frames the chest")
	_check(not g._hints.find_child("SkipButton", true, false).visible and g._hints.find_child("OkButton", true, false).visible, "hints: a message has OK and no Skip")
	_check(absf((g._hints.find_child("HintBubble", true, false) as Control).get_global_rect().position.y - g._hud.log_rect().position.y) <= 1.0, "hints: the bubble hides the whole event log (same top edge)")
	# A panel over the game hides it; it comes back after.
	g._modal_open = true
	await _wait(0.3)
	_check(not g._hints.bubble_visible(), "hints: nothing shows over an open panel")
	g._modal_open = false
	await _wait(0.3)
	_check(g._hints.bubble_visible() and g._hints.current_hint() == Hints.CHEST, "hints: ... and the same message is back when it closes")
	# OK: seen for good, next in line.
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.3)
	_check(SaveManager.hint_seen(Hints.CHEST) and g._hints.current_hint() == Hints.SHOP and _hint_visible(g, &"hint_shop"), "hints: OK marks it seen and the shop message follows")
	# It closes by itself after a few moves.
	g._rs.moves_count += HintLayer.HINT_MOVES
	await _wait(0.3)
	_check(SaveManager.hint_seen(Hints.SHOP) and not g._hints.bubble_visible(), "hints: a message closes by itself a few moves later")
	# Seen messages never come back, not in this run and not in a new one.
	g._handle_event({"type": &"spawn", "tile": chest, "at": Vector2i(2, 2), "chest": true})
	g._post_move()
	await _wait(0.3)
	_check(not g._hints.bubble_visible() and g._hints.queued().is_empty(), "hints: a message already seen is not shown again")
	# The Bomb, the rope and the poison: when the player gets them.
	g._rs.bomb_count = 1
	g._rs.rope_count = 1
	g._rs.apply_item(&"poison")
	g._post_move()
	await _wait(0.3)
	_check(g._hints.current_hint() == Hints.POISON or g._hints.current_hint() == Hints.BOMB or g._hints.current_hint() == Hints.ROPE or g._hints.current_hint() == Hints.TOGGLE, "hints: owning the Bomb, the rope or the poison explains it")
	var order: Array[StringName] = []
	for i in 5:
		var now := g._hints.current_hint()
		if now == &"":
			break
		order.append(now)
		g._hints.find_child("OkButton", true, false).pressed.emit()
		await _wait(0.25)
	_check(order.size() == 4 and order.has(Hints.POISON) and order.has(Hints.TOGGLE) and order.has(Hints.BOMB) and order.has(Hints.ROPE), "hints: ... one by one, each only once (%s)" % [order])
	# The boss: not during its notice, then its message; then each power.
	_trigger_boss(g)
	await _wait(0.3)
	_check(g._intro_active and not g._hints.bubble_visible() and g._hints.queued().has(Hints.BOSS), "hints: the boss message waits for the end of the notice")
	g._skip_intro()
	await _wait(0.5)
	_check(g._hints.current_hint() == Hints.BOSS and _hint_visible(g, &"hint_boss"), "hints: once the boss has landed, its message shows")
	_check(pointer.visible, "hints: ... pointing at the boss")
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.3)
	var boss := GridEngine.find_boss(g._grid)
	# The boss landed on a random free cell: pin it to (1, 1) so the cells below (3, 0), (3, 3), (2, 0) are never its own.
	boss.row = 1
	boss.col = 1
	var fake := _special(BoardTile.Kind.CHEST, 3, 0)
	fake.fake = true
	_set_board(g, [boss, fake, _goblin(2, 3, 3)])
	g._handle_event({"type": &"boss_ability", "ability": &"fake_chest", "at": Vector2i(boss.row, boss.col), "targets": []})
	g._post_move()
	await _wait(0.4)
	_check(g._hints.current_hint() == Hints.ABILITY_FAKE_CHEST and g._hints.bubble_text() == tr(&"hint_ability_fake_chest").format({"damage": 3}), "hints: the fake chest power is explained, with its damage")
	_check(pointer.visible and pointer.get_global_rect().grow(-4).encloses(g._board.cell_rect_global(3, 0).grow(-1)), "hints: ... pointing at the fake chest")
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.2)
	# Each power's frame: block -> the blocked cell, poison -> a poisoned goblin, double horde -> the countdown, with the boss as a fallback.
	_check(Hints.target(Hints.ABILITY_BLOCK) == {"tile": &"blocked"} and Hints.target(Hints.ABILITY_POISON) == {"tile": &"toxic"} \
			and Hints.target(Hints.ABILITY_DOUBLE_HORDE) == {"zone": &"horde"} and Hints.target(Hints.POISON) == {"zone": &"poison_item"}, "hints: the frames of the powers and the Poison")
	_check(g._hint_locate({"tile": &"blocked"}) == g._hint_locate({"tile": &"boss"}) and g._hint_locate({"tile": &"blocked"}).size != Vector2.ZERO, "hints: with no blocked cell the frame falls back to the boss (blocked %s, boss %s, boss on board %s)" % [g._hint_locate({"tile": &"blocked"}), g._hint_locate({"tile": &"boss"}), GridEngine.find_boss(g._grid) != null])
	var toxic_goblin := _goblin(2, 3, 3)
	toxic_goblin.toxic = true
	toxic_goblin.poisoned = 3
	g._grid[3][3] = toxic_goblin
	g._grid[2][0] = null
	_check(g._hint_locate({"tile": &"toxic"}) == g._board.cell_rect_global(3, 3), "hints: the poison frame is on the poisoned goblin")
	for ability in [&"summon", &"poison", &"double_horde", &"block"]:
		g._handle_event({"type": &"boss_ability", "ability": ability, "at": Vector2i(boss.row, boss.col), "targets": []})
	g._post_move()
	await _wait(0.3)
	var powers: Array[StringName] = []
	for i in 6:
		var now2 := g._hints.current_hint()
		if now2 == &"":
			break
		powers.append(now2)
		g._hints.find_child("OkButton", true, false).pressed.emit()
		await _wait(0.25)
	_check(powers == [Hints.ABILITY_SUMMON, Hints.ABILITY_POISON, Hints.ABILITY_DOUBLE_HORDE, Hints.ABILITY_BLOCK], "hints: each power gets its message, one at a time and in order (%s)" % [powers])
	var all_seen := true
	for id in Hints.ALL:
		all_seen = all_seen and SaveManager.hint_seen(id)
	_check(all_seen, "hints: every message ended up saved in the profile")
	# A new run of the same profile hears none of it again.
	g.chapter_requested.emit(2)
	await _wait(0.5)
	var g2 := _main._current as GameScene
	_check(g2 != null and g2._hints != null and not g2._hints.bubble_visible() and g2._hints.queued().is_empty(), "hints: the next run starts silent")
	# A tutorial step takes the bubble's place and the message waits behind it.
	_fresh_hints()
	var g3 := await _start_chapter(1)
	await _wait(0.4)
	var chest3 := _special(BoardTile.Kind.CHEST, 3, 3)
	g3._handle_event({"type": &"spawn", "tile": chest3, "at": Vector2i(3, 3), "chest": true})
	g3._post_move()
	await _wait(0.3)
	_check(_hint_visible(g3, &"tutMerge") and g3._hints.current_hint() == &"" and g3._hints.queued().has(Hints.CHEST), "hints: a tutorial step goes first, the chest message waits")
	g3._hints.find_child("SkipButton", true, false).pressed.emit()
	await _wait(0.4)
	_check(g3._hints.current_hint() == Hints.CHEST, "hints: when the tutorial is skipped the message takes its turn")


## Visual QA for sprint 05: every tutorial step, every first-time message and How to play (Spanish, and German for the
## longest texts). Windowed run (no --headless):
##   GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint05_shots shot_dir=build/shots/sprint05b
func _s_sprint05_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint05b")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	TranslationServer.set_locale("es")
	await _wait(0.8)
	# 01-07. The tutorial, played through the real scene.
	_fresh_hints()
	var g := await _start_chapter(1)
	if g == null: _check(false, "shots: boot"); return
	await _shot(folder, "01_paso1_fusionar", 0.6)
	g._on_swipe(&"left")
	await _shot(folder, "02_paso2_matar", 0.7)
	g._on_swipe(_fuse_dir(TutorialGuide.target(g._rs, g._grid).get("cells", [Vector2i(0, 0), Vector2i(0, 1)])))
	await _shot(folder, "03_paso3_oro", 0.7)
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _shot(folder, "04_paso4_objetivo", 0.4)
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _shot(folder, "05_paso5_horda", 0.4)
	g._hints.find_child("OkButton", true, false).pressed.emit()
	g._engine.spawn_enabled = false
	_set_board(g, [_goblin(2, 0, 0), _goblin(4, 1, 3), _goblin(8, 3, 0), _goblin(2, 2, 2)])
	g._rs.moves_count = g._rs.moves_per_attack() - 1
	g._on_swipe(&"right")
	await _shot(folder, "06a_golpe_lineas", 0.35)
	await _shot(folder, "06_paso6_golpe", 1.1)
	g._hints.find_child("OkButton", true, false).pressed.emit()
	g._engine.spawn_enabled = false
	_set_board(g, [_goblin(2, 0, 0), _goblin(4, 3, 1), _goblin(8, 3, 3)])
	_trigger_boss(g)
	await _wait(0.3)
	g._skip_intro()
	await _shot(folder, "07_paso7_jefe", 0.9)

	# 08-18. First-time messages (chapter 2, no tutorial in the way).
	_fresh_hints()
	SaveManager.tutorial_step = TutorialGuide.count()
	SaveManager.legacy_unlocks = {"poison": true}   # the capture profile has the Poison open, so its icon is on the strip
	var g2 := await _start_chapter(2)
	g2._engine.spawn_enabled = false
	var chest := _special(BoardTile.Kind.CHEST, 2, 2)
	var shop := _special(BoardTile.Kind.SHOP, 0, 3)
	_set_board(g2, [_goblin(2, 0, 0), _goblin(4, 1, 0), _goblin(8, 3, 1), chest, shop])
	g2._handle_event({"type": &"spawn", "tile": chest, "at": Vector2i(2, 2), "chest": true})
	await _hint_shot(g2, folder, "08_cofre")
	g2._handle_event({"type": &"spawn", "tile": shop, "at": Vector2i(0, 3)})
	await _hint_shot(g2, folder, "09_tienda")
	g2._rs.poison_active = true
	g2._rs.purchased_items.append(&"poison")
	g2._hud._refresh_items()
	await _hint_shot(g2, folder, "10_veneno")
	g2._rs.bomb_count = 1
	await _hint_shot(g2, folder, "11_bomba")
	g2._rs.rope_count = 1
	await _hint_shot(g2, folder, "12_cuerda")
	# The boss and its powers on a populated board.
	var boss_ch := await _start_chapter(2)
	var boss := _fight_board(boss_ch, 2, 5)
	boss_ch._hints.enqueue(Hints.BOSS)
	await _hint_shot(boss_ch, folder, "13_jefe", Hints.BOSS)
	var n := 14
	for entry in [[2, Hints.ABILITY_FAKE_CHEST, "cofre_falso"], [3, Hints.ABILITY_SUMMON, "invoca"], [4, Hints.ABILITY_POISON, "veneno_jefe"],
			[5, Hints.ABILITY_DOUBLE_HORDE, "horda_x2"], [6, Hints.ABILITY_BLOCK, "bloqueo"]]:
		var gp := await _start_chapter(entry[0])
		var b := _fight_board(gp, entry[0], 5)
		if entry[1] == Hints.ABILITY_FAKE_CHEST:
			var fake := _special(BoardTile.Kind.CHEST, 3, 2)
			fake.fake = true
			gp._grid[3][2] = fake
			gp._board.set_grid(gp._grid)
		elif entry[1] == Hints.ABILITY_POISON:
			# Venom goes on a goblin orthogonally next to the boss, with the badge showing.
			var marked := false
			for r in GameConfig.GRID_SIZE:
				for c in GameConfig.GRID_SIZE:
					var bt: BoardTile = gp._grid[r][c]
					if marked or bt == null or not bt.is_boss():
						continue
					for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
						var nr := r + d.x
						var nc := c + d.y
						if marked or nr < 0 or nc < 0 or nr >= GameConfig.GRID_SIZE or nc >= GameConfig.GRID_SIZE:
							continue
						var gt: BoardTile = gp._grid[nr][nc]
						if gt != null and gt.is_goblin():
							gt.toxic = true
							gt.poisoned = 3
							marked = true
							var tv: TileView = gp._board._views.get(gt.id)
							if tv != null:
								tv.refresh()
			gp._board.set_grid(gp._grid)
			gp._post_move()
		elif entry[1] == Hints.ABILITY_DOUBLE_HORDE:
			gp._rs.horde_double = true
			gp._post_move()
		elif entry[1] == Hints.ABILITY_BLOCK:
			var blocked := BoardTile.new()
			blocked.id = randi_range(1000, 999999)
			blocked.kind = BoardTile.Kind.BLOCKED
			blocked.turns_left = 3
			blocked.row = 2
			blocked.col = 2
			gp._grid[2][2] = blocked
			gp._board.set_grid(gp._grid)
		gp._hints.enqueue(entry[1])
		await _hint_shot(gp, folder, "%02d_poder_%s" % [n, entry[2]], entry[1])
		n += 1

	# 19-20. German: the longest texts.
	TranslationServer.set_locale("de")
	SaveManager.tutorial_step = TutorialGuide.count() - 1
	SaveManager.hints_seen = {}
	var gd := await _start_chapter(1)
	_trigger_boss(gd)
	await _wait(0.3)
	gd._skip_intro()
	await _shot(folder, "19_de_paso7_jefe", 0.9)
	var gd2 := await _start_chapter(2)
	gd2._engine.spawn_enabled = false
	_set_board(gd2, [_goblin(2, 0, 0), _goblin(4, 1, 0), _goblin(8, 3, 1)])
	gd2._rs.bomb_count = 1
	gd2._post_move()
	await _hint_shot(gd2, folder, "20_de_bomba")
	_fresh_hints()
	var gd3 := await _start_chapter(1)
	await _shot(folder, "20b_de_paso1", 0.6)
	TranslationServer.set_locale("es")

	# 21-26. How to play and the chapter select.
	for locale in [&"es", &"de"]:
		TranslationServer.set_locale(String(locale))
		_main._show_splash()
		await _wait(0.9)
		var howto := HowToPanel.new()
		howto.open(_main._current)
		await _wait(0.4)
		var scroll := _find_scroll(howto)
		var max_scroll := 0
		if scroll != null:
			max_scroll = int(scroll.get_v_scroll_bar().max_value - scroll.size.y)
		var pages := 3 if locale == &"es" else 4
		for i in pages:
			if scroll != null:
				scroll.scroll_vertical = int(float(max_scroll) * float(i) / float(pages - 1))
			await _shot(folder, "%s_comojugar_%s_%d" % ["21" if locale == &"es" else "24", locale, i + 1], 0.4)
		howto.queue_free()
		await get_tree().process_frame
	TranslationServer.set_locale("es")
	_main._show_chapters()
	await _wait(0.9)
	await _shot(folder, "27_selector_repetir_tutorial", 0.3)


## Queues a first-time message (or the one already queued by an event) and captures it, then closes it.
## Visual QA for sprint 06: the unlocks screen (some open, some closed), the notice when a win opens something, and the
## classic records. Spanish, and German for the longest texts. Windowed run (no --headless):
##   GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint06_shots shot_dir=build/shots/sprint06
func _s_sprint06_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint06")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	await _wait(0.8)
	for locale in ["es", "de"]:
		TranslationServer.set_locale(locale)
		SaveManager.language = StringName(locale)
		var tag := "" if locale == "es" else "_de"
		# The menu with the new button, and the unlocks of a player with 2 stars (the Shield is open, the rest is not).
		SaveManager.chapter_stars = {1: 2}
		_main._show_splash()
		await _wait(0.8)
		if locale == "es":
			await _shot(folder, "01_menu", 0.2)
		var unlocks := UnlocksPanel.new()
		unlocks.open(_main._current)
		await _shot(folder, "02_desbloqueos_2_estrellas" + tag, 0.4)
		unlocks._scroll.scroll_vertical = 10000
		await _shot(folder, "03_desbloqueos_abajo" + tag, 0.3)
		unlocks.queue_free()
		await get_tree().process_frame
		if locale == "es":
			# 6 stars: Shield, Bomb, Poison and Rope open, the Fire Scroll (7) still closed.
			SaveManager.chapter_stars = {1: 3, 2: 2, 3: 1}
			unlocks = UnlocksPanel.new()
			unlocks.open(_main._current)
			await _shot(folder, "04_desbloqueos_6_estrellas", 0.4)
			unlocks._scroll.scroll_vertical = 10000
			await _shot(folder, "05_desbloqueos_6_estrellas_abajo", 0.3)
			unlocks.queue_free()
			await get_tree().process_frame
			# A player migrated from the old profile: 0 stars but the Bomb and the Shield were bought with XP.
			SaveManager.chapter_stars = {}
			SaveManager.legacy_unlocks = {"bomb": true, "shield": true}
			unlocks = UnlocksPanel.new()
			unlocks.open(_main._current)
			await _shot(folder, "06_desbloqueos_migrado", 0.4)
			unlocks.queue_free()
			SaveManager.legacy_unlocks = {}
			await get_tree().process_frame
		# Winning chapter 1 with 1 star banked: the total reaches 2 or more and the Shield opens.
		SaveManager.chapter_stars = {2: 1}
		SaveManager.tutorial_step = TutorialGuide.count()
		var g := await _start_chapter(1)
		if g == null: _check(false, "shots: boot"); return
		_win_chapter_1(g)
		await _wait(1.9)
		await _shot(folder, "07_resultado_desbloqueo" + tag, 0.3)
		# A win that opens nothing: the result says how far the next item is.
		SaveManager.chapter_stars = {1: 3, 2: 1}   # 4 stars: nothing opens, the next item is the Rope (5)
		g = await _start_chapter(1)
		_win_chapter_1(g)
		await _wait(1.9)
		await _shot(folder, "08_resultado_sin_desbloqueo" + tag, 0.3)
		# Several items at once (a better run of a chapter already won).
		SaveManager.chapter_stars = {1: 1, 2: 1}
		g = await _start_chapter(1)
		_win_chapter_1(g)
		g._stars_result = {"first_win": false, "previous": 1, "best": 3, "total_stars": 4, "unlocked": [&"bomb", &"poison"]}
		await _wait(1.9)
		await _shot(folder, "09_resultado_dos_objetos" + tag, 0.3)
		# The records: the classic table with entries, and empty.
		_main._show_splash()
		await _wait(0.7)
		SaveManager.classic_records = [
			{"score": 123456, "kills": 123, "xp": 4567, "time": 256, "date": "2026-09-26"},
			{"score": 98765, "kills": 101, "xp": 3000, "time": 301, "date": "2026-09-30"},
			{"score": 55120, "kills": 77, "xp": 2200, "time": 388, "date": "2026-10-04"},
			{"score": 41000, "kills": 64, "xp": 1500, "time": 412, "date": "2026-10-09"},
		]
		var records := LeaderboardPanel.new()
		records.open(_main._current)
		await _shot(folder, "10_records_clasica" + tag, 0.4)
		records.queue_free()
		await get_tree().process_frame
		if locale == "es":
			SaveManager.classic_records = []
			records = LeaderboardPanel.new()
			records.open(_main._current)
			await _shot(folder, "11_records_vacia", 0.4)
			records.queue_free()
			await get_tree().process_frame
	SaveManager.classic_records = []
	# The HUD in play: nothing open (0 stars), Sword and Shield bought, everything bought.
	for locale in ["es", "de", "fr"]:
		TranslationServer.set_locale(locale)
		SaveManager.language = StringName(locale)
		for state in ["0estrellas", "espada_escudo", "todo"]:
			SaveManager.chapter_stars = {} if state == "0estrellas" else {1: 3, 2: 3, 3: 3, 4: 3, 5: 3, 6: 3}
			SaveManager.tutorial_step = TutorialGuide.count()
			var g := await _start_chapter(4)
			if g == null: _check(false, "shots: hud boot"); return
			if state != "0estrellas":
				g._rs.apply_item(&"sword")
				g._rs.apply_item(&"shield")
			if state == "todo":
				for id in [&"poison", &"fireScroll", &"rope", &"bomb"]:
					g._rs.apply_item(id)
			g._rs.gold = 120
			g._post_move()
			await _shot(folder, "12_hud_%s_%s" % [state, locale], 0.5)
			_main._show_splash()
			await _wait(0.5)
	SaveManager.chapter_stars = {}
	TranslationServer.set_locale(String(_bak_lang))


func _hint_shot(g: GameScene, folder: String, name: String, id: StringName = &"") -> void:
	if id != &"":
		g._hints.enqueue(id)
	g._post_move()
	await _shot(folder, name, 0.5)
	g._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.2)


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var r := _find_scroll(c)
		if r != null:
			return r
	return null


func _is_toxic_set(g: GameScene) -> bool:
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = g._grid[r][c]
			if t != null and t.toxic:
				return true
	return false


# ---------------------------------------------------------------------------
# Sprint 07: Endless
# ---------------------------------------------------------------------------

## A board of big goblins at the edge so a swipe moves them: more damage than any cap, no merge possible.
func _crowd(g: GameScene) -> void:
	_set_board(g, [_goblin(256, 0, 3), _goblin(256, 1, 3), _goblin(256, 2, 3), _goblin(256, 3, 3), _goblin(64, 0, 2), _goblin(64, 1, 2)])


## Endless as the player meets it: the horde by hit number, the HUD line, milestones with their notice, the skin on the
## board, the result with its records, and the menus that show all of it.
func _s_endless_play() -> void:
	SaveManager.chapter_stars = {1: 3, 2: 3, 3: 3}   # Endless open and the Bomb among the open items
	var g := await _start(&"endless")
	if g == null: _check(false, "endless play: boot"); return
	var rs := g._rs
	_check(rs.is_endless() and rs.chapter == null and rs.moves_per_attack() == EndlessData.load_data().horde_interval(1), "endless play: the run follows the Endless curve")
	var goal: Label = g._hud.find_child("GoalLabel", true, false)
	_check(goal != null and goal.text.contains("0"), "endless play: the HUD counts the hordes survived (%s)" % (goal.text if goal != null else "-"))
	# Hordes: the countdown reaches the first hit with the cap of hit 1.
	_crowd(g)
	rs.player_hp = 20
	rs.moves_count = rs.moves_per_attack() - 1
	g._post_move()
	var hits_before := rs.horde_hits
	g._on_swipe(&"left")
	_check(rs.horde_hits == hits_before + 1 and rs.horde_last_move == rs.moves_count, "endless play: the first hit falls on its move and sets the countdown")
	_check(rs.player_hp == 20 - EndlessData.load_data().horde_cap(1), "endless play: it took the cap of hit 1 (%d HP left)" % rs.player_hp)
	_check(rs.moves_until_horde() == EndlessData.load_data().horde_interval(2), "endless play: the next hit waits the interval of hit 2")
	# Milestones: a 128 pays its stars once, opens a skin and shows its notice.
	var stars_before := SaveManager.total_stars()
	_set_board(g, [_goblin(64, 0, 2), _goblin(64, 0, 3)])
	g._on_swipe(&"left")
	_check(rs.best_rank == 128 and SaveManager.milestones_done.has("rank_128"), "endless play: creating a 128 reaches its milestone")
	_check(SaveManager.total_stars() == stars_before + 2 and GoblinSkins.is_open(&"ember", SaveManager.milestones_done), "endless play: it paid 2 stars to the total and opened the ember skin")
	await _wait(0.5)
	var banner := g.find_child("MilestoneBanner", true, false)
	_check(banner != null and (banner.find_child("MilestoneName", true, false) as Label).text.contains("128") and banner.find_child("MilestoneSkin", true, false) != null, "endless play: the notice names the milestone and the skin")
	var after_one := SaveManager.total_stars()
	_set_board(g, [_goblin(2, 0, 3), _goblin(4, 1, 3)])
	g._on_swipe(&"left")
	_check(SaveManager.total_stars() == after_one, "endless play: the same milestone pays nothing twice")
	# Two milestones in one move go one after the other.
	rs.kills = 99
	rs.horde_hits = 10
	g._post_move()
	_check(SaveManager.milestones_done.has("hordes_10") and not SaveManager.milestones_done.has("kill_100"), "endless play: 10 hordes survived reaches its milestone")
	rs.kills = 100
	g._post_move()
	_check(SaveManager.milestones_done.has("kill_100"), "endless play: 100 kills reaches its milestone")
	await _wait(0.4)
	_check(g._milestone_banner_on or not g._milestone_banners.is_empty(), "endless play: the second notice waits its turn")
	# The chosen skin dresses the goblins on the board (not golden ones, not costume variants).
	_check(SaveManager.select_skin(&"ember"), "endless play: the skin can be chosen")
	_set_board(g, [_goblin(8, 0, 0), _goblin(2, 1, 1, true)])
	await get_tree().process_frame
	var plain_skinned := 0
	var golden_skinned := 0
	for view in g._board.find_children("*", "Control", true, false):
		if view is TileView and view.tile.kind == BoardTile.Kind.GOBLIN:
			var sprite: TextureRect = view._sprite
			if view.tile.is_golden and sprite.material != null:
				golden_skinned += 1
			elif not view.tile.is_golden and sprite.material != null:
				plain_skinned += 1
	_check(plain_skinned == 1 and golden_skinned == 0, "endless play: the skin dresses the plain goblin and leaves the golden one alone (%d plain, %d golden, skin %s)" % [plain_skinned, golden_skinned, SaveManager.selected_skin])
	SaveManager.select_skin(&"classic")
	# The end: the horde kills, the run goes into the tables and the result says so.
	_crowd(g)
	rs.player_hp = 1
	rs.score = 777
	rs.horde_hits = 12
	rs.horde_last_move = rs.moves_count - rs.moves_per_attack() + 1
	g._on_swipe(&"left")
	_check(rs.over and rs.horde_fatal, "endless play: the horde kills")
	await _wait(1.4)
	_check(SaveManager.endless_scores.size() == 1 and int(SaveManager.endless_scores[0].score) == 777 and int(SaveManager.endless_scores[0].hordes) == 12, "endless play: the run is in the score table (12 hordes survived, the fatal one not counted)")
	var panel := _find_game_over(g)
	_check(panel != null, "endless play: the result opens")
	if panel != null:
		_check(panel.find_child("Record_score_rank", true, false) != null and panel.find_child("Record_hordes_rank", true, false) != null, "endless play: the result announces the new records")
		_check(panel.find_child("MilestonesEarned", true, false) != null, "endless play: the result lists the milestones of the run")
		panel.restart.emit()
		await _wait(0.5)
		_check(not g._rs.over and g._rs.horde_hits == 0 and g._run_milestones.is_empty(), "endless play: playing again starts a clean run")
	# Continue: the countdown of the hordes comes back with the run.
	g._rs.moves_count = 20
	g._rs.horde_hits = 1
	g._rs.horde_last_move = 12
	SaveManager.save_run(g._grid, g._rs)
	_check(SaveManager.has_saved_run() and int(SaveManager.saved_run.horde_last) == 12, "endless play: the run is saved with the move of its last hit")
	g.start_continue()
	await _wait(0.6)
	_check(g._rs.is_endless() and g._rs.horde_last_move == 12 and g._rs.horde_hits == 1, "endless play: continuing keeps the hits and the countdown")


## The menus of Endless: the button, the milestones and skins, the Endless records.
func _s_endless_screens() -> void:
	# Locked: no milestones button on the menu.
	SaveManager.chapter_stars = {}
	_main._show_splash()
	await _wait(0.8)
	_check(_find_button(_main._current, "MilestonesButton") == null, "endless screens: no milestones button while Endless is locked")
	SaveManager.chapter_stars = {1: 1, 2: 1, 3: 1}
	_main._show_splash()
	await _wait(0.8)
	var button := _find_button(_main._current, "MilestonesButton")
	_check(button != null, "endless screens: the milestones button shows once Endless is open")
	var panel := MilestonesPanel.new()
	panel.open(_main._current)
	await get_tree().process_frame
	for m in EndlessMilestones.LIST:
		_check(panel.find_child("Milestone_%s" % m.id, true, false) != null, "endless screens: the list has %s" % m.id)
	_check(panel.find_child("Milestone_rank_128", true, false).find_child("DoneLabel", true, false) == null, "endless screens: nothing is done yet")
	var classic: Button = panel.find_child("Skin_classic", true, false)
	var ember: Button = panel.find_child("Skin_ember", true, false)
	_check(classic != null and not classic.disabled and ember != null and ember.disabled, "endless screens: the classic skin is open and the ember one is locked")
	_check((classic.find_child("State", true, false) as Label).text == tr(&"skinInUse"), "endless screens: the classic skin is in use")
	panel.queue_free()
	await get_tree().process_frame
	# With the 128 done: the milestone shows done and the ember skin can be tapped.
	SaveManager.record_milestones([&"rank_128", &"kill_100"])
	panel = MilestonesPanel.new()
	panel.open(_main._current)
	await get_tree().process_frame
	_check(panel.find_child("Milestone_rank_128", true, false).find_child("DoneLabel", true, false) != null, "endless screens: the done milestone says so")
	_check((panel.find_child("MilestonesSummary", true, false) as Label).text.begins_with("2/%d" % EndlessMilestones.LIST.size()), "endless screens: the summary counts them")
	ember = panel.find_child("Skin_ember", true, false)
	_check(not ember.disabled, "endless screens: the ember skin opened")
	ember.pressed.emit()
	_check(SaveManager.selected_skin == &"ember" and (ember.find_child("State", true, false) as Label).text == tr(&"skinInUse"), "endless screens: tapping a skin chooses it")
	(panel.find_child("Skin_frost", true, false) as Button).pressed.emit()
	_check(SaveManager.selected_skin == &"ember", "endless screens: a closed skin cannot be chosen")
	(panel.find_child("Skin_classic", true, false) as Button).pressed.emit()
	_check(SaveManager.selected_skin == GoblinSkins.DEFAULT, "endless screens: back to the classic skin")
	panel.find_child("CloseButton", true, false).pressed.emit()
	await get_tree().process_frame
	# The Endless records, with the classic table hidden and then shown.
	for i in 12:
		SaveManager.record_endless_run(_qa_endless_run(1000 + i * 111, 3 + i), "2026-12-17")
	var records := LeaderboardPanel.new()
	records.open(_main._current)
	await get_tree().process_frame
	_check(records.find_child("EndlessScoreTitle", true, false) != null and records.find_child("EndlessHordesTitle", true, false) != null, "endless screens: the records have both Endless tables")
	_check(records.find_child("EndlessRow_10", true, false) != null and records.find_child("EndlessRow_11", true, false) == null, "endless screens: each table shows its 10 best")
	_check(records.find_child("ClassicTitle", true, false) == null, "endless screens: the classic table stays hidden while empty")
	records.queue_free()
	await get_tree().process_frame
	SaveManager.classic_records = [{"score": 10, "kills": 1, "time": 5, "date": "qa"}]
	records = LeaderboardPanel.new()
	records.open(_main._current)
	await get_tree().process_frame
	_check(records.find_child("ClassicTitle", true, false) != null and records.find_child("EndlessScoreTitle", true, false) != null, "endless screens: Endless and the classic table side by side when both have entries")
	records.queue_free()
	SaveManager.classic_records = []


func _qa_endless_run(score: int, hordes: int) -> RunState:
	var r := RunState.new()
	r.reset(&"endless")
	r.score = score
	r.horde_hits = hordes
	r.kills = hordes * 9
	r.moves_count = hordes * 31
	r.best_rank = [32, 64, 128, 256][hordes % 4]
	return r


## Screenshots of Endless (build/shots/sprint07): the horde warning, the milestone notice, the result with records,
## the milestones list, the skins and the records.
func _s_sprint07_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint07")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	TranslationServer.set_locale("es")
	SaveManager.language = &"es"
	SaveManager.chapter_stars = {1: 3, 2: 3, 3: 2}
	await _wait(0.8)
	# 1. Endless in play, the horde three moves away with its forecast.
	var g := await _start(&"endless")
	if g == null: _check(false, "shots: boot"); return
	for id in [&"sword", &"shield", &"bomb"]:
		g._rs.apply_item(id)
	g._rs.horde_hits = 7
	g._rs.horde_last_move = 100
	g._rs.moves_count = 100 + g._rs.moves_per_attack() - 3
	g._rs.score = 1840
	g._rs.kills = 42
	g._rs.gold = 95
	g._rs.player_hp = 13
	_set_board(g, [_goblin(64, 0, 0), _goblin(32, 0, 1), _goblin(16, 0, 2), _goblin(8, 0, 3), _goblin(8, 1, 0), _goblin(4, 1, 2), _goblin(2, 2, 1), _goblin(2, 2, 3), _goblin(16, 3, 0), _goblin(4, 3, 2)])
	g._post_move()
	await _shot(folder, "01_infinito_aviso_horda", 0.6)
	# 2. A milestone: the notice over the board.
	_set_board(g, [_goblin(64, 0, 2), _goblin(64, 0, 3), _goblin(8, 1, 0), _goblin(4, 2, 1), _goblin(16, 3, 3)])
	g._on_swipe(&"left")
	await _shot(folder, "02_hito_aviso", 0.55)
	await _wait(2.4)
	# 3. Two at once: the second waits, then shows.
	g._rs.kills = 100
	g._rs.horde_hits = 10
	g._post_move()
	await _wait(2.9)
	await _shot(folder, "03_hito_aviso_segundo", 0.35)
	# 4. The skin on the board.
	SaveManager.select_skin(&"ember")
	_set_board(g, [_goblin(128, 0, 0), _goblin(64, 0, 1), _goblin(32, 0, 2), _goblin(16, 0, 3), _goblin(8, 1, 0), _goblin(4, 1, 1), _goblin(2, 1, 2), _goblin(8, 2, 3), _goblin(2, 3, 0, true)])
	await _wait(2.0)
	await _shot(folder, "04_piel_en_el_tablero", 0.4)
	# Every skin on every rank, to judge the palette swaps.
	SaveManager.milestones_done = {"rank_128": true, "kill_300": true, "hordes_20": true, "rank_256": true, "hordes_30": true}
	for skin in GoblinSkins.ALL:
		SaveManager.selected_skin = skin.id
		_set_board(g, [_goblin(2, 0, 0), _goblin(4, 0, 1), _goblin(8, 0, 2), _goblin(16, 0, 3), _goblin(32, 1, 0), _goblin(64, 1, 1), _goblin(128, 1, 2), _goblin(256, 1, 3)])
		await get_tree().process_frame
		await _shot(folder, "04b_piel_%s" % skin.id, 0.3)
	SaveManager.milestones_done = {"kill_100": true, "hordes_10": true, "rank_128": true}
	SaveManager.select_skin(&"classic")
	# 5. The result: records and milestones of the run.
	_crowd(g)
	g._rs.player_hp = 1
	g._rs.horde_hits = 12
	g._rs.horde_last_move = g._rs.moves_count - g._rs.moves_per_attack() + 1
	g._rs.best_rank = 128
	g._on_swipe(&"left")
	await _wait(1.6)
	await _shot(folder, "05_resultado_infinito", 0.4)
	var panel := _find_game_over(g)
	if panel != null:
		var sc := _find_scroll(panel)
		if sc != null:
			sc.scroll_vertical = 10000
	# 6. The milestones list and the skins.
	_main._show_splash()
	await _wait(0.8)
	SaveManager.milestones_done = {"kill_100": true, "hordes_10": true, "rank_128": true}
	SaveManager.selected_skin = &"ember"
	var ms := MilestonesPanel.new()
	ms.open(_main._current)
	await _shot(folder, "06_hitos", 0.5)
	ms._scroll.scroll_vertical = 10000
	await _shot(folder, "07_hitos_pieles", 0.4)
	ms.queue_free()
	await get_tree().process_frame
	# 7. Records.
	for i in 12:
		SaveManager.record_endless_run(_qa_endless_run(900 + i * 173, 2 + i), "2026-12-%02d" % (1 + i))
	SaveManager.classic_records = [{"score": 123456, "kills": 123, "xp": 4567, "time": 256, "date": "2026-09-26"}]
	var records := LeaderboardPanel.new()
	records.open(_main._current)
	await _shot(folder, "08_records_infinito", 0.5)
	records._scroll.scroll_vertical = 10000
	await _shot(folder, "09_records_clasica_abajo", 0.4)
	records.queue_free()
	await get_tree().process_frame
	SaveManager.classic_records = []
	SaveManager.endless_scores = []
	SaveManager.endless_hordes = []
	records = LeaderboardPanel.new()
	records.open(_main._current)
	await _shot(folder, "10_records_vacios", 0.4)
	records.queue_free()
	# 8. Another language for the longest texts.
	for locale in ["de", "pt_BR"]:
		TranslationServer.set_locale(locale)
		SaveManager.language = StringName(locale)
		_main._show_splash()
		await _wait(0.8)
		ms = MilestonesPanel.new()
		ms.open(_main._current)
		await _shot(folder, "11_hitos_%s" % locale, 0.5)
		ms.queue_free()
		await get_tree().process_frame
	SaveManager.milestones_done = {}
	SaveManager.selected_skin = GoblinSkins.DEFAULT
	TranslationServer.set_locale(String(_bak_lang))


# ---------------------------------------------------------------------------
# Sprint 08: Poison and Fire Scroll switch on and off from the items row; shop with the effect slot
# ---------------------------------------------------------------------------

## The switch button of an owned Poison / Fire Scroll in the HUD row, or null (a plain icon: not owned).
func _switch_of(g: GameScene, id: StringName) -> Button:
	return g._hud._items_row.get_node_or_null(String(id)) as Button


func _s_switch_items() -> void:
	get_window().size = Vector2i(393, 852)
	SaveManager.chapter_stars = {1: 3, 2: 3, 3: 3}   # 9 stars: Poison (4) and Fire Scroll (7) are open
	SaveManager.tutorial_step = TutorialGuide.count()
	var g := await _start_chapter(4)
	if g == null: _check(false, "switch: boot"); return
	g._engine.spawn_enabled = false
	await _wait(0.3)
	# Open but not bought: a plain faded icon, not a button.
	var plain := g._hud._items_row.get_node_or_null("poison")
	_check(plain is CenterContainer and plain.size == Vector2(44, 44) and plain.get_child(0) is TextureRect and plain.get_child(0).modulate.a < 0.3 and _switch_of(g, &"poison") == null, "switch: an open item that is not bought is a faded icon in a 44x44 cell, not a button")
	# Bought: a button, on.
	g._rs.gold = 999
	g._rs.apply_item(&"poison")
	g._rs.apply_item(&"fireScroll")
	await get_tree().process_frame
	var pb := _switch_of(g, &"poison")
	var fb := _switch_of(g, &"fireScroll")
	_check(pb != null and fb != null and pb.get_meta(&"on") == true and fb.get_meta(&"on") == true, "switch: buying them gives two buttons, both on")
	_check(pb.size.x >= 36 and pb.size.y >= 36, "switch: the buttons are big enough for a thumb (%s)" % pb.size)
	_check(pb.find_child("Slash", true, false) == null, "switch: on shows no cross-out")
	var moves := g._rs.moves_count
	var hp := g._rs.player_hp
	# A real tap on the button.
	await _touch_tap(pb.get_global_rect().get_center())
	await get_tree().process_frame
	_check(not g._rs.poison_active and g._rs.fire_scroll_active and g._rs.purchased_items.has(&"poison"), "switch: tapping the Poison turns it off (and keeps it owned)")
	_check(g._rs.moves_count == moves and g._rs.player_hp == hp, "switch: ... for free: no move, no damage")
	pb = _switch_of(g, &"poison")
	_check(pb != null and pb.get_meta(&"on") == false and pb.find_child("Slash", true, false) != null, "switch: the row shows it off (dim, crossed out)")
	var fb_now := _switch_of(g, &"fireScroll")
	_check(fb_now.get_meta(&"on") == true and fb_now.find_child("Slash", true, false) == null, "switch: the Fire Scroll still shows on")
	_check(SaveManager.has_saved_run() and SaveManager.saved_run.poison == false and SaveManager.saved_run.fire == true, "switch: the run is saved with the switch state")
	# A swipe with the Poison off does not poison; back on, it does.
	var a := _goblin(8, 0, 0)
	var b := _goblin(8, 0, 1)
	_set_board(g, [a, b, _goblin(2, 3, 3)])
	g._on_swipe(&"left")
	await _wait(0.4)
	var poisoned_off := false
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = g._grid[r][c]
			if t != null and t.poisoned > 0:
				poisoned_off = true
	_check(not poisoned_off, "switch: a merge with the Poison off poisons nothing")
	await _touch_tap(pb.get_global_rect().get_center())
	await get_tree().process_frame
	_check(g._rs.poison_active and _switch_of(g, &"poison").get_meta(&"on") == true, "switch: tapping again turns it back on")
	_check(g._rs.moves_count == moves + 1, "switch: only the swipe was a move")
	# Closed panels and the end of the run ignore the tap.
	g._modal_open = true
	_switch_of(g, &"poison").pressed.emit()
	_check(g._rs.poison_active, "switch: no toggling under an open panel")
	g._modal_open = false
	g._rs.over = true
	_switch_of(g, &"poison").pressed.emit()
	_check(g._rs.poison_active, "switch: no toggling once the run is over")
	g._rs.over = false
	# The log says it.
	_switch_of(g, &"fireScroll").pressed.emit()
	await get_tree().process_frame
	_check(not g._rs.fire_scroll_active, "switch: the Fire Scroll switches on its own")
	# Continue: a saved run comes back with the same switches.
	SaveManager.save_run(g._grid, g._rs)
	var back := RunState.new()
	back.restore_from(SaveManager.saved_run)
	_check(back.poison_active and not back.fire_scroll_active and back.purchased_items.has(&"fireScroll"), "switch: a saved run comes back with Poison on and Fire Scroll off")
	# The first-time message: new to everybody, pointing at the switches.
	_fresh_hints()
	SaveManager.tutorial_step = TutorialGuide.count()
	SaveManager.hints_seen[String(Hints.CHEST)] = true
	var g2 := await _start_chapter(4)
	g2._engine.spawn_enabled = false
	g2._rs.apply_item(&"fireScroll")
	g2._post_move()
	await _wait(0.4)
	_check(g2._hints.current_hint() == Hints.TOGGLE and g2._hints.bubble_text() == tr(&"hint_toggle"), "switch: owning one for the first time explains the switch")
	var pointer := g2._hints.find_child("HintPointer", true, false) as Control
	var sw := _switch_of(g2, &"fireScroll")
	_check(pointer.visible and sw != null and pointer.get_global_rect().grow(-4).encloses(sw.get_global_rect().grow(-1)), "switch: ... and frames the switch")
	g2._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.2)
	_check(SaveManager.hint_seen(Hints.TOGGLE), "switch: the message is remembered")
	# The shop: an open, not owned effect item gets its own slot (4 offers), and the panel fits on screen in every language.
	var fits := true
	var rows_ok := true
	for locale in GameLocale.NAMES:
		TranslationServer.set_locale(String(locale))
		var gs := await _start_chapter(4)
		gs._rs.gold = 999
		var panel := ShopPanel.new()
		panel.open(gs._rs, gs._unlocked, gs, [&"healthPotion", &"sword", &"bomb", &"poison"])
		await _wait(0.15)
		var layer_panel := _first_panel_container(panel)
		if layer_panel == null or not Rect2(Vector2.ZERO, Vector2(get_window().size)).encloses(layer_panel.get_global_rect()):
			fits = false
			printerr("shop does not fit in %s: %s" % [locale, layer_panel.get_global_rect() if layer_panel != null else "no panel"])
		rows_ok = rows_ok and panel._offers.size() == 4
		panel._close()
		await get_tree().process_frame
	TranslationServer.set_locale(String(_bak_lang))
	_check(fits, "switch: the shop with 4 offers fits the screen in the 6 languages")
	_check(rows_ok, "switch: the shop shows its 4 offers")
	SaveManager.chapter_stars = {}


## The first PanelContainer under a ShopPanel (the modal's card).
func _first_panel_container(n: Node) -> PanelContainer:
	if n is PanelContainer:
		return n
	for c in n.get_children():
		var r := _first_panel_container(c)
		if r != null:
			return r
	return null


## Screenshots of sprint 08 (build/shots/sprint08): the items row in each state, the shop with the effect slot in
## Spanish and German, and the first-time message of the switch. Windowed run (no --headless):
##   GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint08_shots shot_dir=build/shots/sprint08
func _s_sprint08_shots() -> void:
	var folder := ProjectSettings.globalize_path("res://build/shots/sprint08")
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("shot_dir="):
			folder = String(a).trim_prefix("shot_dir=")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(393, 852)
	TranslationServer.set_locale("es")
	SaveManager.language = &"es"
	SaveManager.chapter_stars = {1: 3, 2: 3, 3: 3}
	SaveManager.tutorial_step = TutorialGuide.count()
	await _wait(0.8)
	var g := await _start_chapter(4)
	if g == null: _check(false, "shots: boot"); return
	g._engine.spawn_enabled = false
	for id in [&"sword", &"shield", &"bomb"]:
		g._rs.apply_item(id)
	g._rs.gold = 140
	g._rs.player_hp = 14
	_set_board(g, [_goblin(32, 0, 0), _goblin(16, 0, 1), _goblin(8, 0, 2), _goblin(8, 1, 0), _goblin(4, 1, 2), _goblin(2, 2, 1), _goblin(2, 2, 3), _goblin(4, 3, 0)])
	g._post_move()
	await _shot(folder, "01_fila_no_comprados", 0.5)
	g._rs.apply_item(&"poison")
	await _shot(folder, "02_veneno_encendido_pergamino_no_comprado", 0.3)
	g._rs.apply_item(&"fireScroll")
	await _shot(folder, "03_ambos_encendidos", 0.3)
	g._rs.set_item_on(&"fireScroll", false)
	await _shot(folder, "04_veneno_on_pergamino_off", 0.3)
	g._rs.set_item_on(&"poison", false)
	await _shot(folder, "05_ambos_apagados", 0.3)
	# The real tap, and its log line.
	g._rs.set_item_on(&"poison", true)
	await get_tree().process_frame
	await _touch_tap(_switch_of(g, &"poison").get_global_rect().get_center())
	await _shot(folder, "06_toque_apaga_veneno_log", 0.45)
	# Shop with the effect slot: Spanish and German.
	for locale in ["es", "de"]:
		TranslationServer.set_locale(locale)
		SaveManager.language = StringName(locale)
		var gs := await _start_chapter(4)
		gs._rs.gold = 300
		for id in [&"sword"]:
			gs._rs.apply_item(id)
		gs._rs.gold = 300
		var panel := ShopPanel.new()
		panel.open(gs._rs, gs._unlocked, gs, [&"healthPotion", &"shield", &"bomb", &"poison"])
		await _shot(folder, "07_tienda_4_ofertas_%s" % locale, 0.4)
		panel._close()
	# The first-time message.
	TranslationServer.set_locale("es")
	SaveManager.language = &"es"
	_fresh_hints()
	SaveManager.tutorial_step = TutorialGuide.count()
	var gh := await _start_chapter(4)
	gh._engine.spawn_enabled = false
	_set_board(gh, [_goblin(32, 0, 0), _goblin(16, 0, 1), _goblin(8, 1, 0), _goblin(4, 2, 2), _goblin(2, 3, 3)])
	gh._rs.gold = 300
	gh._rs.apply_item(&"poison")
	gh._rs.apply_item(&"fireScroll")
	gh._post_move()
	await _shot(folder, "08_mensaje_primera_vez_veneno", 0.6)
	gh._hints.find_child("OkButton", true, false).pressed.emit()
	await _wait(0.3)
	await _shot(folder, "09_mensaje_interruptor", 0.6)
	TranslationServer.set_locale("de")
	SaveManager.language = &"de"
	_fresh_hints()
	SaveManager.tutorial_step = TutorialGuide.count()
	var gd := await _start_chapter(4)
	gd._engine.spawn_enabled = false
	gd._rs.apply_item(&"fireScroll")
	gd._post_move()
	await _shot(folder, "10_mensaje_interruptor_de", 0.6)
	# French: the switch message, and a shop with the Fire Scroll as the fourth offer.
	TranslationServer.set_locale("fr")
	SaveManager.language = &"fr"
	_fresh_hints()
	SaveManager.tutorial_step = TutorialGuide.count()
	var gf := await _start_chapter(4)
	gf._engine.spawn_enabled = false
	gf._rs.apply_item(&"poison")
	gf._rs.apply_item(&"fireScroll")
	gf._post_move()
	await _wait(0.6)
	gf._hints.find_child("OkButton", true, false).pressed.emit()   # the Poison message first, then the switch one
	await _shot(folder, "11_mensaje_interruptor_fr", 0.9)
	var gfs := await _start_chapter(4)
	gfs._rs.gold = 300
	gfs._rs.apply_item(&"sword")
	gfs._rs.gold = 300
	var panel_fr := ShopPanel.new()
	panel_fr.open(gfs._rs, gfs._unlocked, gfs, [&"healthPotion", &"shield", &"bomb", &"fireScroll"])
	await _shot(folder, "12_tienda_pergamino_fr", 0.4)
	panel_fr._close()
	SaveManager.chapter_stars = {}
	TranslationServer.set_locale(String(_bak_lang))
