class_name GameScene
extends Control
## Orchestrates a run: owns RunState + GridEngine, wires board input to
## engine results, routes events to HUD/FX/audio, opens modals.

signal menu_requested
signal chapters_requested            # back to the chapter select (Story runs)
signal chapter_requested(chapter: int)  # play another chapter (next one after a win)

var _rs := RunState.new()
var _engine := GridEngine.new()
var _grid: Array = []
var _mode: StringName = &"story"
var _chapter_id := 0   # 0: no chapter (Endless, chapterless QA runs)
var _stars_result: Dictionary = {}   # what recording the win returned: {first_win, previous, best, total_stars, unlocked}

var _board: GameBoard
var _hud: GameHud
var _strike_parent: Control   # horde strike lines are drawn over everything else

var _rope_selected := Vector2i(-1, -1)
var _bomb_selected := Vector2i(-1, -1)
var _modal_open := false
var _intro_active := false       # the boss notice and landing: input is blocked and a tap skips it
var _intro_tween: Tween
var _intro_veil: ColorRect
var _intro_banner: Control
var _pending_hits: Array = []    # stings and fake-chest bites of this move, drawn with the horde strike if it comes
var _boss_slain := false
var _unlocked: Dictionary         # shop items open for this run: {item id: true} (the profile's stars)
var _last_warning_move := -1
var _hints: HintLayer            # tutorial bubble and first-time messages
var _pending_hints: Array[StringName] = []   # first-time messages the events of this move called for
var _force_tutorial := false     # repeating the tutorial from the chapter select
var _run_milestones: Array[StringName] = []   # Endless milestones this run earned (the result lists them)
var _endless_places: Dictionary = {}          # where the finished Endless run landed: {score_rank, hordes_rank}
var _milestone_banners: Array[Dictionary] = []   # notices waiting for the one on screen to leave
var _milestone_banner_on := false


## `tutorial`: play chapter 1 with its tutorial even when the profile has done it (the chapter select's Repeat).
func start(mode: StringName, chapter_id: int = 0, tutorial := false) -> void:
	_mode = mode
	_chapter_id = chapter_id if mode == &"story" else 0
	_force_tutorial = tutorial and _chapter_id == 1
	if is_inside_tree():
		_ready_run.call_deferred()
	else:
		ready.connect(func(): _ready_run.call_deferred(), CONNECT_ONE_SHOT)


func start_continue() -> void:
	if is_inside_tree():
		_ready_continue.call_deferred()
	else:
		ready.connect(func(): _ready_continue.call_deferred(), CONNECT_ONE_SHOT)


func _ready() -> void:
	_build_layout()


func _build_layout() -> void:
	var safe := MarginContainer.new()
	safe.set_anchors_preset(PRESET_FULL_RECT)
	safe.add_theme_constant_override(&"margin_left", 8)
	safe.add_theme_constant_override(&"margin_top", 8)
	safe.add_theme_constant_override(&"margin_right", 8)
	safe.add_theme_constant_override(&"margin_bottom", 8)
	add_child(safe)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(PRESET_FULL_RECT)
	vb.add_theme_constant_override(&"separation", 8)
	safe.add_child(vb)

	# Header
	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = tr(&"headerTitle")
	title.add_theme_font_size_override(&"font_size", 20)
	title.add_theme_color_override(&"font_color", Color("eb6650"))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var music := Button.new()
	music.name = &"SoundButton"
	music.tooltip_text = tr(&"soundSettings")
	PixelUI.button_icon(music, "mute" if AudioManager.is_silent() else "volume")
	music.custom_minimum_size = Vector2(44, 36)
	music.pressed.connect(func():
		if _modal_open:
			return
		_modal_open = true
		AudioManager.play_sfx(&"ui_click")
		var audio := AudioPanel.new()
		audio.closed.connect(func():
			_modal_open = false
			PixelUI.button_icon(music, "mute" if AudioManager.is_silent() else "volume")
		)
		audio.open(self)
	)
	header.add_child(music)
	var menu := Button.new()
	PixelUI.button_icon(menu, "menu")
	menu.custom_minimum_size = Vector2(44, 36)
	menu.pressed.connect(func():
		if _rs.over or _modal_open:
			return
		AudioManager.play_sfx(&"ui_click")
		menu_requested.emit()
	)
	header.add_child(menu)
	vb.add_child(header)

	# HUD
	_hud = GameHud.new()
	_hud.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hud.rope_pressed.connect(_on_rope_button)
	_hud.bomb_pressed.connect(_on_bomb_button)
	_hud.item_toggled.connect(_on_item_toggled)
	vb.add_child(_hud)

	# Board — inserted into the HUD's slot once bound (between items and log)
	_board = GameBoard.new()
	_board.swiped.connect(_on_swipe)
	_board.cell_tapped.connect(_on_cell_tapped)
	_board.boss_landed.connect(_end_intro)
	_board.ability_used.connect(func(ability: StringName):
		if ability == &"double_horde":
			_hud.shake_horde_row())

	# Hints sit under the horde strike and the boss notice, which are drawn over everything else.
	_hints = HintLayer.new()
	_hints.name = &"Hints"
	_hints.setup(_rs, _hints_busy, _hint_locate, _tutorial_target, _hud.log_rect)
	_hints.tutorial_dismissed.connect(_on_tutorial_dismissed)
	_hints.tutorial_skipped.connect(_on_tutorial_skipped)
	add_child(_hints)

	_strike_parent = Control.new()
	_strike_parent.set_anchors_preset(PRESET_FULL_RECT)
	_strike_parent.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_strike_parent)


func _attach_board() -> void:
	if _board.get_parent() != null:
		_board.get_parent().remove_child(_board)
	_hud.board_slot.add_child(_board)
	if not _hud.board_slot.resized.is_connected(_board._fit_square):
		_hud.board_slot.resized.connect(_board._fit_square)
	_board._fit_square()


func _ready_run() -> void:
	_last_warning_move = -1
	_exit_bomb()
	_end_intro()
	_pending_hits.clear()
	_boss_slain = false
	_unlocked = SaveManager.unlocked_items()
	_stars_result = {}
	_reset_endless_run()
	_hints.reset()
	_pending_hints.clear()
	var chapter: ChapterData = ChapterData.load_chapter(_chapter_id) if _chapter_id > 0 else null
	_rs.reset(_mode, chapter, SaveManager.tutorial_step_for(_chapter_id, _force_tutorial))
	_hud.bind(_rs, _unlocked)
	_attach_board()
	_rs.add_log(tr(&"log_game_start").format({"gameMode": _mode_label()}))
	var res := _engine.initial_grid(_rs)
	_grid = res.grid
	_board.set_grid(_grid)
	for e in res.events:
		_handle_event(e)
	AudioManager.play_music(&"game")
	_post_move()
	_qa_hooks()


## Resume an in-progress run saved by SaveManager.save_run.
func _ready_continue() -> void:
	if not SaveManager.has_saved_run():
		# Nothing valid to resume (an old Story run is discarded): start chapter 1 fresh.
		SaveManager.clear_run()
		_mode = &"story"
		_chapter_id = 1
		_ready_run()
		return
	var data: Dictionary = SaveManager.saved_run
	_unlocked = SaveManager.unlocked_items()
	_mode = StringName(data.get("mode", "story"))
	_chapter_id = int(data.get("chapter", 0))
	_stars_result = {}
	_reset_endless_run()
	_hints.reset()
	_pending_hints.clear()
	_force_tutorial = false
	_rs.restore_from(data)
	_hud.bind(_rs, _unlocked)
	_attach_board()
	_grid = GridEngine.empty_grid()
	for td in data.get("tiles", []):
		var t := BoardTile.new()
		t.id = _engine.new_id()
		t.kind = int(td.kind) as BoardTile.Kind
		t.value = int(td.get("value", 0))
		t.hp = int(td.get("hp", 1))
		t.max_hp = int(td.get("max_hp", 1))
		t.poisoned = int(td.get("poisoned", 0))
		t.variant_file = String(td.get("variant", ""))
		t.is_golden = bool(td.get("golden", false))
		t.turns_left = int(td.get("turns", 0))
		t.fake = bool(td.get("fake", false))
		t.toxic = bool(td.get("toxic", false))
		for offer in td.get("offers", []):
			t.offers.append(GoblinDB.migrate_offer(StringName(offer)))
		if t.kind == BoardTile.Kind.SHOP and t.offers.is_empty():
			# A shop saved without offers: roll them now, once.
			t.offers = GoblinDB.roll_shop_offers(_unlocked, _rs.purchased_items, _engine.rng)
		t.row = int(td.get("row", 0))
		t.col = int(td.get("col", 0))
		_grid[t.row][t.col] = t
		if t.kind == BoardTile.Kind.BOSS and _rs.chapter != null:
			t.ability = _rs.chapter.boss_ability()
			t.turns_left = _rs.boss_countdown
	_board.set_grid(_grid)
	_rs.add_log(tr(&"log_continued"), &"good")
	_post_move()
	AudioManager.play_music(&"game")
	_qa_hooks()


func _mode_label() -> String:
	if _mode == &"story" and _chapter_id > 0:
		return "%s %d" % [tr(&"chapter"), _chapter_id]
	return tr(&"storyMode") if _mode == &"story" else tr(&"endlessMode")


func _qa_hooks() -> void:
	# QA hooks: godot -- auto_moves → scripted swipes; shot_* → force a screen for visual QA
	var qa := OS.get_cmdline_user_args()
	if qa.has(&"auto_moves"):
		_auto_moves()
	if qa.has(&"shot_chest"):
		var cells := _engine.get_empty_cells(_grid)
		if not cells.is_empty():
			var chest := BoardTile.new()
			chest.id = _engine.new_id()
			chest.kind = BoardTile.Kind.CHEST
			chest.turns_left = GameConfig.CHEST_LIFETIME
			chest.row = cells[0].x
			chest.col = cells[0].y
			_grid[cells[0].x][cells[0].y] = chest
			_board.set_grid(_grid)
	if qa.has(&"shot_shop"):
		var ev: Array = []
		_grid = _engine.spawn_shop_tile(_grid, ev, _rs, _unlocked)
		_board.set_grid(_grid)
		get_tree().create_timer(0.5).timeout.connect(func(): _open_shop())
	if qa.has(&"shot_gameover"):
		_rs.score = 1240
		_rs.kills = 37
		_hud.refresh()
		get_tree().create_timer(0.5).timeout.connect(func(): _on_game_over())


func _notification(what: int) -> void:
	# Mobile: keep the run snapshot fresh when the app goes to background
	if what == NOTIFICATION_APPLICATION_PAUSED and SaveManager.may_snapshot_on_pause(_rs.over, _grid.is_empty(), _modal_open):
		SaveManager.save_run(_grid, _rs)


func _auto_moves() -> void:
	var dirs: Array[StringName] = [&"left", &"up", &"left", &"down", &"right", &"up",
		&"left", &"down", &"right", &"down", &"up", &"left", &"right", &"up", &"down", &"left"]
	for i in dirs.size():
		await get_tree().create_timer(0.28).timeout
		_on_swipe(dirs[i])


func _on_swipe(dir: StringName) -> void:
	if _intro_active:
		_skip_intro()   # a tap or swipe during the boss notice skips it and is not a move
		return
	if _rs.over or _modal_open or _board.rope_mode or _board.bomb_mode:
		return
	var res: Dictionary = _engine.move(_grid, dir, _rs, _unlocked)
	if not res.moved and res.events.is_empty():
		return
	_grid = res.grid
	_board.apply_events(res.events, _grid)
	for e in res.events:
		_handle_event(e)
	_post_move()


func _post_move() -> void:
	_update_hints()
	_check_milestones()
	var boss := GridEngine.find_boss(_grid)
	_hud.set_boss(boss.hp if boss != null else -1, boss.max_hp if boss != null else -1)
	_hud.set_forecast(_rs.forecast_horde(_grid))
	# Danger glow when horde is close
	var left := _rs.moves_until_horde()
	_board.set_danger(left <= GameConfig.HORDE_WARNING_MOVES)
	if left <= GameConfig.HORDE_WARNING_MOVES and _last_warning_move != _rs.moves_count and not _rs.over:
		_last_warning_move = _rs.moves_count
		SignalBus.haptic.emit(0.35 if left > 1 else 0.65)
	# Run finished → nothing to resume; otherwise snapshot for Continue
	if _rs.over:
		SaveManager.clear_run()
	else:
		SaveManager.save_run(_grid, _rs)


## Log key -> color tone (data-driven: survives localization, single table)
const LOG_TONES := {
	&"log_goblin_slain": &"gold", &"log_goblin_drop": &"gold",
	&"log_chest_opened": &"gold", &"log_milestone": &"gold", &"log_victory": &"gold",
	&"log_golden_appeared": &"gold", &"log_purchase": &"gold",
	&"log_chest_appeared": &"gold", &"log_shop_appeared": &"gold",
	&"log_horde_attack": &"danger", &"log_bomb_used": &"warn",
	&"log_bomb_death": &"good", &"log_bomb_damage": &"warn", &"log_overcrowding_damage": &"danger",
	&"log_goblin_survived": &"warn", &"log_chest_vanished": &"dim",
	&"log_shop_disappeared": &"dim",
	&"log_level_up_kills": &"good",
	&"log_heal": &"good", &"log_goblin_poisoned": &"good",
	&"log_poison_death": &"good", &"log_splash_death": &"good",
	&"log_fire_scroll_trigger": &"good", &"log_horde_blocked": &"good",
	&"log_boss_appeared": &"danger", &"log_boss_pending": &"warn", &"log_boss_hit": &"good", &"log_boss_slain": &"gold",
	&"log_boss_fake_chest": &"warn", &"log_fake_chest_hit": &"danger", &"log_boss_summon": &"warn",
	&"log_boss_poison": &"danger", &"log_toxic_sting": &"danger", &"log_boss_double_horde": &"danger",
	&"log_boss_block": &"warn", &"log_block_removed": &"dim", &"log_boss_skipped": &"dim",
	&"log_poison_damage": &"warn", &"log_splash_damage": &"warn",
}


func _handle_event(e: Dictionary) -> void:
	var hint := Hints.from_event(e)
	if hint != &"":
		_pending_hints.append(hint)
	match e.type:
		&"log":
			var log_args: Dictionary = e.get("args", {})
			if log_args.has("name_key"):   # the engine passes keys, the view translates them
				log_args = log_args.duplicate()
				log_args["name"] = tr(log_args["name_key"])
			_rs.add_log(tr(e.key).format(log_args), LOG_TONES.get(e.key, &"info"))
		&"merge":
			AudioManager.play_sfx(&"merge")
			SignalBus.haptic.emit(0.3)
		&"slain":
			AudioManager.play_sfx(&"kill")
			SignalBus.haptic.emit(0.5)
		&"spawn":
			if e.get("chest"):
				AudioManager.play_sfx(&"chest")
			else:
				AudioManager.play_sfx(&"spawn")
		&"golden_spawn":
			AudioManager.play_sfx(&"golden")
			_rs.add_log(tr(&"log_golden_appeared"), &"gold")
		&"chest_opened":
			AudioManager.play_sfx(&"coin")
		&"horde_attack", &"horde_blocked":
			_play_horde_strike(e)
		&"bomb":
			AudioManager.play_sfx(&"bomb")
			Fx.shake(_board, 6.0, 0.28)
			SignalBus.haptic.emit(0.9)
		&"overcrowding":
			AudioManager.play_sfx(&"hurt")
			Fx.shake(_board, 4.0, 0.2)
			SignalBus.haptic.emit(0.8)
		&"level_up":
			AudioManager.play_sfx(&"levelup")
		&"milestone":
			AudioManager.play_sfx(&"coin", 1.2)
		&"streak":
			_hud.show_streak(e.count)
			AudioManager.play_sfx(&"streak")
		&"fire_trigger":
			AudioManager.play_sfx(&"fire")
		&"poisoned", &"poison_tick":
			AudioManager.play_sfx(&"poison", 1.1)
		&"boss_spawn":
			SignalBus.haptic.emit(1.0)
			_start_intro(e)
		&"boss_hit":
			AudioManager.play_sfx(&"hurt", 1.3)
			SignalBus.haptic.emit(0.4)
		&"boss_slain":
			_boss_slain = true
			AudioManager.play_sfx(&"kill", 0.8)
			SignalBus.haptic.emit(1.0)
		&"boss_ability":
			AudioManager.play_sfx(BOSS_POWER_SFX.get(e.ability, &"spawn"), 0.85)
			SignalBus.haptic.emit(0.5)
		&"fake_chest_hit":
			AudioManager.play_sfx(&"hurt", 0.9)
			Fx.shake(_board, 6.0, 0.2)
			SignalBus.haptic.emit(0.8)
			_queue_hit(e.at, int(e.damage))
		&"toxic_sting":
			AudioManager.play_sfx(&"poison", 0.9)
			_queue_hit(e.at, int(e.damage), int(e.get("id", -1)))
		&"victory":
			_on_victory()
		&"game_over":
			_on_game_over()


const BOSS_POWER_SFX := {
	&"fake_chest": &"chest", &"summon": &"spawn", &"poison": &"poison", &"double_horde": &"horde_attack", &"block": &"rope",
}
const BANNER_SIZE := Vector2(373, 100)


## The boss notice (art spec section 9). Input is blocked until the boss has landed; a tap skips it.
##   0.00        veil in (0.15 s) and the horde sound
##   0.00-0.22   the banner slides in from the left
##   0.22        the banner shakes
##   1.30-1.48   the banner leaves to the right and the veil lifts
##   1.48-1.94   the board blinks the cell, then the boss drops and lands (GameBoard._start_boss_entrance)
func _start_intro(e: Dictionary) -> void:
	var chapter := ChapterData.load_chapter(int(e.chapter))
	if chapter == null:
		return
	_end_intro_visuals()
	_intro_active = true
	AudioManager.play_sfx(&"horde_attack")
	_intro_veil = ColorRect.new()
	_intro_veil.name = &"BossVeil"
	_intro_veil.color = Color(0.06, 0.05, 0.07, 0.0)
	_intro_veil.set_anchors_preset(PRESET_FULL_RECT)
	_intro_veil.mouse_filter = MOUSE_FILTER_IGNORE
	_strike_parent.add_child(_intro_veil)
	_intro_banner = _build_boss_banner(chapter, int(e.chapter), int(e.tile.hp))
	_strike_parent.add_child(_intro_banner)
	var center := _strike_local(_board.global_position + _board.size / 2.0)
	var home := (center - BANNER_SIZE / 2.0).round()
	_intro_banner.position = Vector2(-BANNER_SIZE.x - 10.0, home.y)
	var banner := _intro_banner
	var veil := _intro_veil
	_intro_tween = create_tween()
	_intro_tween.tween_property(veil, "color:a", 0.6, 0.15)
	_intro_tween.parallel().tween_property(banner, "position:x", home.x, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_intro_tween.tween_callback(func(): Fx.shake_from_home(banner, 4.0, 0.15))
	_intro_tween.tween_interval(1.08)
	_intro_tween.tween_property(banner, "position:x", size.x + 10.0, 0.18).set_ease(Tween.EASE_IN)
	_intro_tween.parallel().tween_property(veil, "color:a", 0.0, 0.18)
	_intro_tween.tween_callback(_end_intro_visuals)
	_intro_tween.tween_interval(0.55)   # the board lands the boss at 1.94 s; this is only a safety net
	_intro_tween.tween_callback(_end_intro)


func _skip_intro() -> void:
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.custom_step(10.0)
	_board.skip_entrance()
	_end_intro()


func _end_intro_visuals() -> void:
	if _intro_banner != null and is_instance_valid(_intro_banner):
		_intro_banner.queue_free()
	if _intro_veil != null and is_instance_valid(_intro_veil):
		_intro_veil.queue_free()
	_intro_banner = null
	_intro_veil = null


func _end_intro() -> void:
	_intro_active = false
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()
	_intro_tween = null
	_end_intro_visuals()


## The banner: bone frame, portrait, the notice, the name, health and the power in short.
func _build_boss_banner(chapter: ChapterData, n: int, hp: int) -> Control:
	var root := Control.new()
	root.name = &"BossBanner"
	root.size = BANNER_SIZE
	root.custom_minimum_size = BANNER_SIZE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override(&"panel", PixelUI.frame("tile_boss"))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	var portrait := TextureRect.new()
	portrait.texture = load("res://assets/sprites/bosses/boss_%d.png" % n)
	portrait.position = Vector2(14, 18)
	portrait.size = Vector2(64, 64)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(portrait)
	var skull := PixelUI.icon("boss", 16)
	skull.position = Vector2(92, 14)
	root.add_child(skull)
	var notice := Label.new()
	notice.name = &"BossNotice"
	notice.text = tr(&"bossAppears")
	notice.position = Vector2(112, 11)
	notice.add_theme_font_size_override(&"font_size", 16)
	notice.add_theme_color_override(&"font_color", Color("eb6650"))
	notice.add_theme_constant_override(&"outline_size", 4)
	notice.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	root.add_child(notice)
	var title := Label.new()
	title.name = &"BossName"
	title.text = tr(chapter.boss_name_key())
	var room := BANNER_SIZE.x - 104.0
	var title_size := 30
	if title.get_theme_default_font().get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x > room:
		title_size = 24
	title.add_theme_font_size_override(&"font_size", title_size)
	title.position = Vector2(92, 28 if title_size == 30 else 31)
	title.add_theme_color_override(&"font_color", Color("f5c65a"))
	title.add_theme_constant_override(&"outline_size", 6)
	title.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	root.add_child(title)
	var heart := PixelUI.icon("heart", 16)
	heart.position = Vector2(92, 71)
	root.add_child(heart)
	var hp_label := Label.new()
	hp_label.text = str(hp)
	hp_label.position = Vector2(111, 67)
	hp_label.add_theme_font_size_override(&"font_size", 18)
	hp_label.add_theme_constant_override(&"outline_size", 4)
	hp_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	root.add_child(hp_label)
	var ability := chapter.boss_ability()
	if ability != ChapterData.A_NONE:
		var icon := PixelUI.icon("ability_%s" % ability, 16)
		icon.position = Vector2(144, 71)
		root.add_child(icon)
		var power := Label.new()
		power.name = &"BossPower"
		power.text = tr(StringName("bossShort_%s" % ability))
		power.position = Vector2(164, 69)
		power.add_theme_font_size_override(&"font_size", 16)
		power.add_theme_color_override(&"font_color", Color("ead6ac"))
		root.add_child(power)
	return root


# ---------------------------------------------------------------------------
# Tutorial and first-time messages
# ---------------------------------------------------------------------------

## After every move: the tutorial moves on, and the messages the move called for go to the queue.
func _update_hints() -> void:
	if _hints == null:
		return
	TutorialGuide.update(_rs)
	if _rs.tutorial_step >= 0:
		SaveManager.advance_tutorial(_rs.tutorial_step)
	# The tutorial's own boss step explains the boss: the first-time message would say the same twice.
	var tutorial_boss := TutorialGuide.active(_rs)
	if tutorial_boss and TutorialGuide.current(_rs).id == &"boss" and TutorialGuide.is_visible(_rs):
		SaveManager.mark_hint_seen(Hints.BOSS)
	for id in _pending_hints:
		if id == Hints.BOSS and tutorial_boss:
			continue
		_hints.enqueue(id)
	_pending_hints.clear()
	for id in Hints.from_state(_rs):
		_hints.enqueue(id)


func _hints_busy() -> bool:
	return _modal_open or _intro_active or _rs.over or _board.is_entrance_running()


func _tutorial_target() -> Dictionary:
	return TutorialGuide.target(_rs, _grid)


## Global rect of what a hint points at: a HUD zone, board cells, or the first tile of a kind. Empty when absent.
func _hint_locate(target: Dictionary) -> Rect2:
	if target.has("zone"):
		return _hud.zone_rect(target.zone)
	var cells: Array = target.get("cells", [])
	if target.has("tile"):
		cells = _cells_of(target.tile)
		if cells.is_empty():
			cells = _cells_of(&"boss")   # the power's own mark is gone (a block expired): the boss still shows where it comes from
	if cells.is_empty():
		return Rect2()
	var rect := _board.cell_rect_global(cells[0].x, cells[0].y)
	for i in range(1, cells.size()):
		rect = rect.merge(_board.cell_rect_global(cells[i].x, cells[i].y))
	return rect


## The first cell holding a chest (real), a fake chest, a shop, the boss, a blocked cell or a poisoned goblin.
func _cells_of(kind: StringName) -> Array:
	var out: Array = []
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = _grid[r][c]
			if t == null:
				continue
			if (kind == &"chest" and t.kind == BoardTile.Kind.CHEST and not t.fake) \
					or (kind == &"fake_chest" and t.kind == BoardTile.Kind.CHEST and t.fake) \
					or (kind == &"shop" and t.kind == BoardTile.Kind.SHOP) \
					or (kind == &"boss" and t.kind == BoardTile.Kind.BOSS) \
					or (kind == &"blocked" and t.kind == BoardTile.Kind.BLOCKED) \
					or (kind == &"toxic" and t.is_goblin() and t.toxic and t.poisoned > 0):
				out.append(Vector2i(r, c))
				break
	return out


func _on_tutorial_dismissed() -> void:
	TutorialGuide.dismiss(_rs)
	_update_hints()
	if not _rs.over:
		SaveManager.save_run(_grid, _rs)


## "Skip tutorial": off for this run and for good (the chapter select can repeat it).
func _on_tutorial_skipped() -> void:
	TutorialGuide.skip(_rs)
	SaveManager.skip_tutorial()
	_force_tutorial = false
	if not _rs.over:
		SaveManager.save_run(_grid, _rs)


## A sting or a trap bite of this move: drawn with the horde strike when one comes in the same move, alone otherwise.
func _queue_hit(at: Vector2i, damage: int, tile_id := -1) -> void:
	_pending_hits.append({"at": at, "damage": damage, "id": tile_id})
	_flush_hits.call_deferred()


func _flush_hits() -> void:
	if _pending_hits.is_empty():
		return
	_play_strike([], false, 0, 0)


## The horde hit, readable: a line from every living goblin to the health bar with its damage.
## The sound, shake and the drop of the bar wait for the lines to land. Stings and bites of the same move
## ride along as extra lines.
func _play_horde_strike(e: Dictionary) -> void:
	_play_strike(e.hits, e.type == &"horde_blocked", int(e.damage), int(e.sum))


func _play_strike(hits: Array, blocked: bool, damage: int, sum: int) -> void:
	var starts: Array[Vector2] = []
	var ends: Array[Vector2] = []
	var damages: Array[int] = []
	var bar := _hud.hp_bar_rect()
	var lines: Array = []
	for h in hits:
		lines.append({"at": h.at, "damage": int(h.damage)})
	var extra := 0
	for h in _pending_hits:
		lines.append(h)
		extra += int(h.damage)
	_pending_hits.clear()
	var is_horde := not hits.is_empty() or damage > 0 or blocked
	damage += extra
	sum += extra
	if extra > 0:
		blocked = false
	for h in lines:
		var at: Vector2i = h.at
		# A sting names its goblin: the line starts where that goblin stands now (it may have slid this move).
		var view := _board.view_for(int(h.get("id", -1)))
		if view != null:
			at = Vector2i(view.tile.row, view.tile.col)
		var from := _board.global_position + _board.cell_center(at.x, at.y)
		starts.append(_strike_local(from))
		# The lines fan out over the bar: by column, nudged by row so a column does not pile up.
		var land_x := bar.get_center().x + (at.y - 1.5) * 18.0 + (at.x - 1.5) * 4.0
		ends.append(_strike_local(Vector2(land_x, bar.get_center().y)))
		damages.append(int(h.damage))
	var strike := HordeStrike.new()
	_strike_parent.add_child(strike)
	var landed := func():
		if blocked:
			AudioManager.play_sfx(&"coin", 0.8)
		else:
			if is_horde:
				AudioManager.play_sfx(&"horde_attack")
				AudioManager.play_sfx(&"hurt", 0.9)
				Fx.shake(_board, 7.0, 0.3)
			SignalBus.haptic.emit(1.0 if is_horde else 0.6)
		_hud.release_hp()
	strike.on_hit = landed
	if not blocked:
		_hud.hold_hp(_rs.player_hp + damage, HordeStrike.DURATION)
	strike.play(starts, ends, damages, _strike_local(bar.get_center()), damage, sum, blocked)


func _strike_local(global_point: Vector2) -> Vector2:
	return global_point - _strike_parent.global_position


func _on_victory() -> void:
	AudioManager.play_sfx(&"victory")
	SignalBus.haptic.emit(1.0)
	# The chapter is won: keep the best stars (the next chapter opens, and the stars total may open shop items).
	if _rs.chapter != null:
		_stars_result = SaveManager.record_chapter_win(_rs.chapter.id, _rs.chapter_stars())
	_open_game_over()


func _on_game_over() -> void:
	AudioManager.play_sfx(&"gameover")
	# An Endless run that ends goes into the record tables (score and hordes survived).
	if _rs.is_endless() and _endless_places.is_empty():
		_endless_places = SaveManager.record_endless_run(_rs)
	_open_game_over()


func _open_game_over() -> void:
	_modal_open = true
	# A boss kill has its own death animation (about 0.45 s) and then a beat before the result.
	await get_tree().create_timer(1.3 if _boss_slain and _rs.won else 0.8).timeout
	if not is_inside_tree():
		return
	var p := GameOverPanel.new()
	p.restart.connect(func(): _modal_open = false; _ready_run())
	p.menu.connect(func():
		_modal_open = false
		if _chapter_id > 0:
			chapters_requested.emit()
		else:
			menu_requested.emit()
	)
	p.next_chapter.connect(func(): _modal_open = false; chapter_requested.emit(_chapter_id + 1))
	p.open(_rs, self, _stars_result, {"milestones": _run_milestones, "places": _endless_places} if _rs.is_endless() else {})


# ---------------------------------------------------------------------------
# Endless milestones
# ---------------------------------------------------------------------------

func _reset_endless_run() -> void:
	_run_milestones = []
	_endless_places = {}
	_milestone_banners.clear()
	_milestone_banner_on = false


## After every move, Bomb and shop: the milestones the run's numbers reach go to the profile (each pays once, at once,
## so a run that ends in the next move keeps them) and a notice tells the player.
func _check_milestones() -> void:
	if not _rs.is_endless():
		return
	var res := SaveManager.record_milestones(EndlessMilestones.reached(_rs))
	for id in res.new:
		_run_milestones.append(id)
		var m := EndlessMilestones.by_id(id)
		AudioManager.play_sfx(&"levelup", 1.2)
		SignalBus.haptic.emit(0.6)
		_rs.add_log(tr(&"log_milestone_endless").format({"name": MilestonesPanel.label(m), "n": int(m.stars)}), &"gold")
		_milestone_banners.append({"milestone": m})
	if not res.new.is_empty():
		_next_milestone_banner()


## The notice of a milestone: a pixel panel that rises over the log, stays about two seconds and leaves.
## Several in one move go one after another.
func _next_milestone_banner() -> void:
	if _milestone_banner_on or _milestone_banners.is_empty() or _strike_parent == null:
		return
	_milestone_banner_on = true
	var m: Dictionary = _milestone_banners.pop_front().milestone
	var banner := _build_milestone_banner(m)
	_strike_parent.add_child(banner)
	# It sits over the log at the bottom, so the health bar, the horde countdown and the board stay in view.
	var home_y := size.y - banner.size.y - 36.0
	banner.position = Vector2(8, size.y + 4.0)
	AudioManager.play_sfx(&"coin", 1.3)
	var tw := banner.create_tween()
	tw.tween_property(banner, "position:y", home_y, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.1)
	tw.tween_property(banner, "position:y", size.y + 4.0, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		banner.queue_free()
		_milestone_banner_on = false
		_next_milestone_banner())


func _build_milestone_banner(m: Dictionary) -> Control:
	var root := Control.new()
	root.name = &"MilestoneBanner"
	root.custom_minimum_size = Vector2(377, 64)
	root.size = Vector2(377, 64)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override(&"panel", PixelUI.frame("tile_gold"))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	var star := PixelUI.icon("star", 32)
	star.position = Vector2(12, 16)
	root.add_child(star)
	var head := Label.new()
	head.name = &"MilestoneTitle"
	head.text = tr(&"milestoneBanner")
	head.position = Vector2(54, 5)
	head.add_theme_font_size_override(&"font_size", 14)
	head.add_theme_color_override(&"font_color", Color("f5c65a"))
	head.add_theme_constant_override(&"outline_size", 4)
	head.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	root.add_child(head)
	var line := Label.new()
	line.name = &"MilestoneName"
	line.text = MilestonesPanel.label(m)
	line.position = Vector2(54, 22)
	line.size = Vector2(250, 22)
	line.add_theme_font_size_override(&"font_size", 17)
	line.add_theme_constant_override(&"outline_size", 4)
	line.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	root.add_child(line)
	var skin: StringName = m.skin
	if skin != &"":
		var gain := Label.new()
		gain.name = &"MilestoneSkin"
		gain.text = tr(&"milestoneSkinGain").format({"name": tr(GoblinSkins.text_key(skin))})
		gain.position = Vector2(54, 42)
		gain.add_theme_font_size_override(&"font_size", 13)
		gain.add_theme_color_override(&"font_color", Color("8fd16a"))
		gain.add_theme_constant_override(&"outline_size", 4)
		gain.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
		root.add_child(gain)
	var stars := Label.new()
	stars.name = &"MilestoneStars"
	stars.text = "+%d" % int(m.stars)
	stars.position = Vector2(312, 12)
	stars.size = Vector2(36, 40)
	stars.add_theme_font_size_override(&"font_size", 26)
	stars.add_theme_color_override(&"font_color", Color("f5c65a"))
	stars.add_theme_constant_override(&"outline_size", 5)
	stars.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	root.add_child(stars)
	var star2 := PixelUI.icon("star", 20)
	star2.position = Vector2(346, 22)
	root.add_child(star2)
	return root


# ---------------------------------------------------------------------------
# Taps: rope mode + shop tiles
# ---------------------------------------------------------------------------

func _on_cell_tapped(r: int, c: int) -> void:
	if _intro_active:
		_skip_intro()
		return
	if _rs.over or _modal_open:
		return
	var t: BoardTile = _grid[r][c]

	if _board.rope_mode:
		if _rope_selected == Vector2i(-1, -1):
			if t != null and t.is_goblin():
				_rope_selected = Vector2i(r, c)
				_board.set_rope_mode(true, _rope_selected)
				_rs.add_log(tr(&"log_rope_selected").format({"value": t.value}))
				AudioManager.play_sfx(&"ui_click")
		else:
			if t == null:
				var res := _engine.rope_move(_grid, _rope_selected, Vector2i(r, c), _rs)
				if res.moved:
					_grid = res.grid
					_board.apply_events(res.events, _grid)
					for e in res.events:
						_handle_event(e)
					AudioManager.play_sfx(&"rope")
					SignalBus.haptic.emit(0.4)
					SaveManager.save_run(_grid, _rs)
				_exit_rope()
			else:
				_rope_selected = Vector2i(-1, -1)
				_board.set_rope_mode(true)
				_rs.add_log(tr(&"log_rope_cancelled_selection"), &"dim")
		return

	if _board.bomb_mode:
		_on_bomb_cell(r, c, t)
		return

	if t != null and t.kind == BoardTile.Kind.SHOP:
		_open_shop(t)
	# Chests no longer open on tap: they open when a goblin is pushed into them.


func _open_shop(shop_tile: BoardTile = null) -> void:
	if shop_tile == null:
		for row in _grid:
			for cell in row:
				if cell != null and (cell as BoardTile).kind == BoardTile.Kind.SHOP:
					shop_tile = cell
	# Offers are fixed once the shop appears; tiles from before that (QA, old
	# saves) get theirs the first time they are opened and keep them after.
	if shop_tile != null and shop_tile.offers.is_empty():
		shop_tile.offers = GoblinDB.roll_shop_offers(_unlocked, _rs.purchased_items, _engine.rng)
	_modal_open = true
	_rs.add_log(tr(&"log_enter_shop"), &"gold")
	var p := ShopPanel.new()
	p.closed.connect(_on_shop_closed.bind(shop_tile))
	p.open(_rs, _unlocked, self, shop_tile.offers if shop_tile != null else [])


func _on_shop_closed(made: bool, shop_tile: BoardTile) -> void:
	_modal_open = false
	if made:
		# shopkeeper leaves after a purchase: clear the tile
		for r in GameConfig.GRID_SIZE:
			for c in GameConfig.GRID_SIZE:
				var t: BoardTile = _grid[r][c]
				if t != null and t.kind == BoardTile.Kind.SHOP and (shop_tile == null or t == shop_tile):
					_grid[r][c] = null
					_board.set_grid(_grid)
					_rs.add_log(tr(&"log_shop_purchase_leaves"), &"dim")
					break
	else:
		_rs.add_log(tr(&"log_leave_shop"), &"dim")
	# A purchase can finish a "buy N times" objective: the boss comes in as the shop closes.
	var events: Array = []
	if made:
		_engine.resolve_objective(_rs, events, _grid)
		if not events.is_empty():
			_board.apply_events(events, _grid)
			for e in events:
				_handle_event(e)
	_post_move()


## Tap on the Poison / Fire Scroll icon: switch the item on or off. Free: not a move, nothing ticks.
func _on_item_toggled(id: StringName) -> void:
	if _rs.over or _modal_open or _intro_active:
		return
	var now: Variant = _rs.toggle_item(id)
	if now == null:
		return
	var on := bool(now)
	_rs.add_log(tr(&"log_item_on" if on else &"log_item_off").format({"item": tr(StringName(String(id) + "_name"))}),
		&"good" if on else &"dim")
	AudioManager.play_sfx(&"ui_click", 1.2 if on else 0.8)
	SignalBus.haptic.emit(0.2)
	SaveManager.save_run(_grid, _rs)


func _exit_rope() -> void:
	_rope_selected = Vector2i(-1, -1)
	_board.set_rope_mode(false)


func _on_rope_button() -> void:
	if _rs.rope_count <= 0:
		_hud.add_log(tr(&"toast_no_ropes"))
		return
	if _board.rope_mode:
		_exit_rope()
		_rs.add_log(tr(&"log_rope_cancelled"), &"dim")
	else:
		_exit_bomb()
		_board.set_rope_mode(true)
		_rs.add_log(tr(&"log_rope_activated"))
		AudioManager.play_sfx(&"ui_click")


# ---------------------------------------------------------------------------
# Bomb: tap a goblin to aim (the board shows the blast), tap it again to detonate
# ---------------------------------------------------------------------------

func _on_bomb_button() -> void:
	if _rs.over or _modal_open or _intro_active:
		return
	if _rs.bomb_count <= 0:
		_hud.add_log(tr(&"toast_no_bombs"))
		return
	if _board.bomb_mode:
		_exit_bomb()
		_rs.add_log(tr(&"log_bomb_cancelled"), &"dim")
	else:
		_exit_rope()
		_bomb_selected = Vector2i(-1, -1)
		_board.set_bomb_mode(true)
		_rs.add_log(tr(&"log_bomb_activated"))
		AudioManager.play_sfx(&"ui_click")


func _exit_bomb() -> void:
	_bomb_selected = Vector2i(-1, -1)
	_board.set_bomb_mode(false)


func _on_bomb_cell(r: int, c: int, t: BoardTile) -> void:
	var cell := Vector2i(r, c)
	if t == null or not t.is_bomb_target():
		# Tapping anything else drops the aim but keeps the bomb armed.
		_bomb_selected = Vector2i(-1, -1)
		_board.set_bomb_mode(true)
		return
	if _bomb_selected != cell:
		_bomb_selected = cell
		_board.set_bomb_mode(true, cell)
		AudioManager.play_sfx(&"ui_click")
		return
	var res := _engine.bomb_hit(_grid, cell, _rs, _unlocked)
	_exit_bomb()
	if not res.moved:
		return
	_grid = res.grid
	_board.apply_events(res.events, _grid)
	for e in res.events:
		_handle_event(e)
	_post_move()
