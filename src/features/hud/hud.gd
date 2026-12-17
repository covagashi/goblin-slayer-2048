class_name GameHud
extends VBoxContainer
## Info panel + items bar + event log. Listens to RunState signals only.

signal rope_pressed
signal bomb_pressed
signal how_to_pressed
signal item_toggled(id: StringName)   # the player tapped a switchable item (Poison, Fire Scroll) in the items row

const LOG_MIN_HEIGHT := 100.0   # four 14 px lines plus the panel padding

const ITEM_ICONS := {
	&"sword": "item-sword.png", &"bomb": "item-bomb.png", &"shield": "item-shield.png",
	&"poison": "item-poison.png", &"fireScroll": "item-fire-scroll.png", &"healthPotion": "item-health-potion.png",
	&"rope": "item-rope.png",
}
const ITEM_DIR := "res://assets/sprites/items/"

var _rs: RunState
var _unlocked: Dictionary   # shop items open for this run

var _hp_bar: ProgressBar
var _hp_label: Label
var _score: Label
var _gold: Label
var _level: Label
var _kills: Label
var _kills_left: Label        # Endless / chapterless: kills to the next level. Chapters: the objective
var _goal_icon: TextureRect
var _star_icon: TextureRect
var _star_moves: Label        # moves played / the limit for the third star
var _moves_left: Label
var _horde_icon: TextureRect  # skull; the boss's double horde swaps it for its own icon
var _warning_row: HBoxContainer
var _x2_label: Label
var _boss_hp := -1            # health of the boss on the board (-1 = none), for the objective line
var _boss_max := -1
var _forecast_heart: TextureRect
var _forecast_label: Label
var _horde_bar: ProgressBar
var _rope_btn: Button
var _bomb_btn: Button
var _bomb_icon: TextureRect
var _forecast: Dictionary = {}   # RunState.forecast_horde() of the board on screen
var _hp_held := false             # the bar waits for the horde strike to land
var _items_row: HBoxContainer
var _items_h: HBoxContainer      # the Rope and Bomb buttons; hidden while neither is open
var _rope_icon: TextureRect
var _log_box: VBoxContainer
var _streak_banner: Label
var board_slot: Control # GameScene inserts the GameBoard here (between items and log)
var _hp_row: Control          # the parts the tutorial points at
var _goal_row: Control
var _log_panel: Control
var _fit_queued := false


func _init() -> void:
	add_theme_constant_override(&"separation", 8)


func bind(rs: RunState, unlocked: Dictionary) -> void:
	var first := _rs == null
	_rs = rs
	_hp_held = false
	_forecast = {}
	_unlocked = unlocked
	if first:
		rs.stats_changed.connect(refresh)
		rs.items_changed.connect(_refresh_items)
		rs.log_added.connect(add_log)
	if _log_box == null:
		_build()
	else:
		for c in _log_box.get_children():
			c.queue_free()
		_streak_banner.visible = false
	refresh()
	_refresh_items()


func _build() -> void:
	# --- Stats panel -------------------------------------------------------
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"CardPanel"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 6)
	panel.add_child(vb)

	# HP
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override(&"separation", 8)
	var heart := PixelUI.icon("heart", 16)
	hp_row.add_child(heart)
	_hp_bar = ProgressBar.new()
	_hp_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_hp_bar.custom_minimum_size.y = 12
	_hp_bar.show_percentage = false
	hp_row.add_child(_hp_bar)
	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override(&"font_size", 14)
	hp_row.add_child(_hp_label)
	vb.add_child(hp_row)
	_hp_row = hp_row

	# Stat cells — two rows: 4 short numbers, then 2 text cells. Separate
	# grids so long translated strings can't stretch the numeric columns.
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override(&"h_separation", 6)
	vb.add_child(grid)
	_score = _stat_cell(grid, "trophy")
	_gold = _stat_cell(grid, "coin")
	_level = _stat_cell(grid, "star")
	_kills = _stat_cell(grid, "sword")
	var goal := HBoxContainer.new()
	goal.name = &"GoalRow"
	goal.add_theme_constant_override(&"separation", 6)
	_goal_icon = PixelUI.icon("target", 16)
	_goal_icon.visible = false
	goal.add_child(_goal_icon)
	_kills_left = Label.new()
	_kills_left.name = &"GoalLabel"
	_kills_left.size_flags_horizontal = SIZE_EXPAND_FILL
	_kills_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kills_left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kills_left.add_theme_font_size_override(&"font_size", 13)
	_kills_left.add_theme_color_override(&"font_color", Color("b0a898"))
	goal.add_child(_kills_left)
	_star_icon = PixelUI.icon("star", 16)
	_star_icon.visible = false
	goal.add_child(_star_icon)
	_star_moves = Label.new()
	_star_moves.name = &"StarMovesLabel"
	_star_moves.visible = false
	_star_moves.add_theme_font_size_override(&"font_size", 13)
	goal.add_child(_star_moves)
	vb.add_child(goal)
	_goal_row = goal
	var warning := HBoxContainer.new()
	warning.add_theme_constant_override(&"separation", 6)
	_warning_row = warning
	_horde_icon = PixelUI.icon("skull", 16)
	warning.add_child(_horde_icon)
	_moves_left = Label.new()
	_moves_left.name = &"HordeCountdown"
	_moves_left.size_flags_horizontal = SIZE_EXPAND_FILL
	_moves_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_moves_left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_moves_left.add_theme_font_size_override(&"font_size", 15)
	warning.add_child(_moves_left)
	# Predicted damage of the next horde hit, in its own piece: [x2] [heart] -X
	_x2_label = Label.new()
	_x2_label.name = &"HordeDouble"
	_x2_label.text = "×2"
	_x2_label.visible = false
	_x2_label.add_theme_font_size_override(&"font_size", 16)
	_x2_label.add_theme_color_override(&"font_color", Color("eb6650"))
	_x2_label.add_theme_constant_override(&"outline_size", 4)
	_x2_label.add_theme_color_override(&"font_outline_color", Color("100e13"))
	warning.add_child(_x2_label)
	_forecast_heart = PixelUI.icon("heart", 16)
	warning.add_child(_forecast_heart)
	_forecast_label = Label.new()
	_forecast_label.name = &"HordeForecast"
	_forecast_label.add_theme_font_size_override(&"font_size", 20)
	_forecast_label.add_theme_color_override(&"font_color", Color("eb6650"))
	_forecast_label.add_theme_constant_override(&"outline_size", 4)
	_forecast_label.add_theme_color_override(&"font_outline_color", Color("100e13"))
	warning.add_child(_forecast_label)
	vb.add_child(warning)
	_horde_bar = ProgressBar.new()
	_horde_bar.custom_minimum_size.y = 8
	_horde_bar.show_percentage = false
	vb.add_child(_horde_bar)

	# streak banner
	_streak_banner = Label.new()
	_streak_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_streak_banner.add_theme_font_size_override(&"font_size", 18)
	_streak_banner.add_theme_color_override(&"font_color", Color(1.0, 0.55, 0.1))
	_streak_banner.visible = false
	vb.add_child(_streak_banner)
	add_child(panel)

	# --- Items bar -----------------------------------------------------------
	var items_panel := PanelContainer.new()
	items_panel.theme_type_variation = &"InsetPanel"
	var items_v := VBoxContainer.new()
	items_v.add_theme_constant_override(&"separation", 6)
	items_panel.add_child(items_v)
	var items_h := HBoxContainer.new()
	items_h.alignment = BoxContainer.ALIGNMENT_CENTER
	items_h.add_theme_constant_override(&"separation", 10)
	items_v.add_child(items_h)

	_items_h = items_h
	_rope_icon = PixelUI.icon("rope", 16)
	items_h.add_child(_rope_icon)
	_rope_btn = Button.new()
	_rope_btn.custom_minimum_size = Vector2(90, 44)
	_rope_btn.pressed.connect(func(): rope_pressed.emit())
	items_h.add_child(_rope_btn)

	_bomb_icon = PixelUI.icon("bomb", 16)
	items_h.add_child(_bomb_icon)
	_bomb_btn = Button.new()
	_bomb_btn.name = &"BombButton"
	_bomb_btn.custom_minimum_size = Vector2(90, 44)
	_bomb_btn.pressed.connect(func(): bomb_pressed.emit())
	items_h.add_child(_bomb_btn)

	# Gear gets its own row so long action labels never widen the game board. The Sword and the Shield sit in it
	# with their bonus ("[sword]+1 [shield]+1 [poison] [scroll]"): one drawing per item.
	_items_row = HBoxContainer.new()
	_items_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_items_row.add_theme_constant_override(&"separation", 10)
	items_v.add_child(_items_row)
	add_child(items_panel)

	# Square playfield, full width. Extra screen space stays under the log.
	board_slot = Control.new()
	board_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(board_slot)

	# --- Event log: 4+ lines, takes the spare height, scrolls for the rest.
	var log_panel := PanelContainer.new()
	log_panel.theme_type_variation = &"CardPanel"
	log_panel.custom_minimum_size.y = LOG_MIN_HEIGHT
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_panel = log_panel
	var scroll := ScrollContainer.new()
	PixelUI.style_scroll(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_log_box = VBoxContainer.new()
	_log_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_log_box.add_theme_constant_override(&"separation", 2)
	scroll.add_child(_log_box)
	log_panel.add_child(scroll)
	add_child(log_panel)
	resized.connect(_queue_fit_board)
	for c in get_children():
		if c != board_slot and not c.minimum_size_changed.is_connected(_queue_fit_board):
			c.minimum_size_changed.connect(_queue_fit_board)
	_queue_fit_board()


## The board is a square of the full width unless the screen is too short to keep the log at its minimum height;
## then the square shrinks to the height that is left.
func _queue_fit_board() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit_board.call_deferred()


func _fit_board() -> void:
	_fit_queued = false
	if board_slot == null or size.x <= 1.0:
		return
	var used := 0.0
	var n := 0
	for c in get_children():
		if c is Control and c != board_slot and c.visible:
			used += (c as Control).get_combined_minimum_size().y
			n += 1
	used += float(n) * float(get_theme_constant(&"separation"))   # gaps around the board slot
	var side := clampf(size.y - used, 0.0, size.x)
	if absf(board_slot.custom_minimum_size.y - side) > 0.5:
		board_slot.custom_minimum_size.y = side


func _stat_cell(parent: Control, icon: String, clip := false) -> Label:
	var cell := PanelContainer.new()
	cell.theme_type_variation = &"InsetPanel"
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.clip_contents = true
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override(&"separation", 4)
	var i := PixelUI.icon(icon, 16)
	hb.add_child(i)
	var l := Label.new()
	l.add_theme_font_size_override(&"font_size", 14)
	l.text = "0"
	if clip:
		l.clip_text = true
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(l)
	cell.add_child(hb)
	parent.add_child(cell)
	return l


## The board on screen changed: recompute what the next horde hit would do (same function the hit uses).
func set_forecast(forecast: Dictionary) -> void:
	_forecast = forecast
	refresh()


## The boss's health for the objective line (call with -1 when there is none).
func set_boss(hp: int, max_hp: int) -> void:
	_boss_hp = hp
	_boss_max = max_hp
	refresh()


## The Horde x2 power goes off: the horde row of the panel shakes.
func shake_horde_row() -> void:
	if _warning_row == null:
		return
	Fx.shake_from_home(_warning_row, 4.0, 0.25)


## Global rect of a part of the panel the tutorial and the messages point at: gold, goal, horde, hp, bomb, rope or
## items. An empty rect when it is not on screen.
func zone_rect(zone: StringName) -> Rect2:
	var node: Control = null
	match zone:
		&"gold": node = _gold.get_parent().get_parent() as Control
		&"goal": node = _goal_row
		&"hp": node = _hp_row
		&"bomb": node = _bomb_btn
		&"rope": node = _rope_btn
		&"items": node = _items_row
		&"poison_item": node = _items_row.get_node_or_null("poison") as Control
		&"switch_items":
			# Every owned switch (Poison, Fire Scroll; the not-owned ones are plain icons) in one frame.
			var rect := Rect2()
			for id in GoblinDB.EFFECT_ITEMS:
				var sw := _items_row.get_node_or_null(String(id)) as Button
				if sw != null and sw.is_visible_in_tree():
					rect = sw.get_global_rect() if rect.size == Vector2.ZERO else rect.merge(sw.get_global_rect())
			return rect
		&"horde":
			if _warning_row != null and _horde_bar != null:
				return _warning_row.get_global_rect().merge(_horde_bar.get_global_rect()).grow(2.0)
	if node == null or not node.is_visible_in_tree():
		return Rect2()
	return node.get_global_rect()


## Where the hint bubbles sit: over the event log, which they replace while they are up.
func log_rect() -> Rect2:
	return _log_panel.get_global_rect() if _log_panel != null else Rect2()


## Where the horde strike lines end: the health bar.
func hp_bar_rect() -> Rect2:
	return _hp_bar.get_global_rect()


## Shows the health as it was until the strike lands, then drops it (and flashes).
func hold_hp(shown_hp: int, seconds: float) -> void:
	_hp_held = true
	_hp_bar.value = shown_hp
	_hp_label.text = "%d/%d" % [shown_hp, _rs.player_max_hp]
	get_tree().create_timer(seconds).timeout.connect(release_hp)


func release_hp() -> void:
	if not _hp_held:
		return
	_hp_held = false
	refresh()
	var tw := _hp_bar.create_tween()
	_hp_bar.modulate = Color(2.2, 0.7, 0.7)
	tw.tween_property(_hp_bar, "modulate", Color.WHITE, 0.3)


func refresh() -> void:
	if _rs == null:
		return
	_hp_bar.max_value = _rs.player_max_hp
	if not _hp_held:
		_hp_bar.value = _rs.player_hp
		_hp_label.text = "%d/%d" % [_rs.player_hp, _rs.player_max_hp]
	_score.text = str(_rs.score)
	_gold.text = str(_rs.gold)
	_level.text = str(_rs.level)
	_kills.text = str(_rs.kills)
	var mpa := _rs.moves_per_attack()
	var moves_left := _rs.moves_until_horde()
	var warning_key: StringName = &"hordeCountdown"
	if moves_left <= GameConfig.HORDE_WARNING_MOVES:
		warning_key = &"hordeSoon"
	if moves_left == 1:
		warning_key = &"hordeNextMove"
	_moves_left.text = tr(warning_key).format({"count": moves_left})
	# Forecast piece: hidden with no goblins; a blue 0 when the shield stops it all.
	var has_goblins := int(_forecast.get("capped", 0)) > 0
	var damage := int(_forecast.get("damage", 0))
	_forecast_heart.visible = has_goblins
	_forecast_label.visible = has_goblins
	_forecast_label.text = "0" if damage == 0 else "-%d" % damage   # already doubled when the boss armed Horde x2
	var doubled := _rs.horde_double and _rs.horde_multiplier() > 1
	_x2_label.visible = doubled
	_horde_icon.texture = PixelUI.icon_texture("ability_double_horde" if doubled else "skull")
	_forecast_label.add_theme_color_override(&"font_color", Color("6cc3ce") if damage == 0 else (Color("ff7359") if doubled else Color("eb6650")))
	_moves_left.add_theme_color_override(&"font_color", Color("eb6650") if moves_left <= GameConfig.HORDE_WARNING_MOVES else Color("f5c65a"))
	_horde_bar.max_value = mpa
	_horde_bar.value = mpa - moves_left
	if _rs.chapter != null:
		# Chapter: the objective with its progress, and the move budget of the third star.
		var boss_on := _rs.boss_phase != RunState.BOSS_NONE and _rs.chapter.has_boss()
		_kills_left.text = ChapterText.boss_line(_rs, _boss_hp, _boss_max) if boss_on else ChapterText.progress_line(_rs)
		_kills_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_kills_left.add_theme_color_override(&"font_color", Color("ff7359") if boss_on else Color("f5c65a"))
		_goal_icon.texture = PixelUI.icon_texture("boss" if boss_on else "target")
		_goal_icon.visible = true
		_star_icon.visible = true
		_star_moves.visible = true
		var in_time := _rs.moves_count <= _rs.chapter.star_moves
		_star_moves.text = "%d/%d" % [_rs.moves_count, _rs.chapter.star_moves]
		_star_moves.add_theme_color_override(&"font_color", Color("f5c65a") if in_time else Color("8a8480"))
		_star_icon.modulate = Color.WHITE if in_time else Color(1, 1, 1, 0.35)
	elif _rs.is_endless():
		# Endless has no goal: the hordes survived are the record the run is playing for.
		_kills_left.text = tr(&"obj_survive_hordes").format({"n": _rs.hordes_survived()})
		_kills_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_kills_left.add_theme_color_override(&"font_color", Color("f5c65a"))
		_goal_icon.visible = false
		_star_icon.visible = false
		_star_moves.visible = false
	else:
		_kills_left.text = "%d %s" % [GameConfig.KILLS_PER_LEVEL - _rs.kills_since_level, tr(&"killsToLevel")]
		_kills_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_kills_left.add_theme_color_override(&"font_color", Color("b0a898"))
		_goal_icon.visible = false
		_star_icon.visible = false
		_star_moves.visible = false
	var has_rope := GoblinDB.is_item_unlocked(&"rope", _unlocked) or _rs.rope_count > 0
	_rope_icon.visible = has_rope
	_rope_btn.visible = has_rope
	_rope_btn.text = "%s (%d)" % [tr(&"use"), _rs.rope_count]
	_rope_btn.disabled = _rs.rope_count <= 0
	var has_bomb := GoblinDB.is_item_unlocked(&"bomb", _unlocked) or _rs.bomb_count > 0
	_bomb_icon.visible = has_bomb
	_bomb_btn.visible = has_bomb
	_bomb_btn.text = "%s (%d)" % [tr(&"use"), _rs.bomb_count]
	_bomb_btn.disabled = _rs.bomb_count <= 0
	_items_h.visible = has_rope or has_bomb


func _refresh_items() -> void:
	for c in _items_row.get_children():
		_items_row.remove_child(c)
		c.queue_free()
	# Gear strip: every unlocked item gets a slot — lit when owned this run,
	# dimmed when available but not bought. Teaches the item system visually.
	for it in GoblinDB.SHOP_ITEMS:
		var id: StringName = it.id
		if id == &"healthPotion" or id == &"rope" or id == &"bomb":
			continue # consumables: potion heals instantly, rope and bomb have their own button
		if not GoblinDB.is_item_unlocked(id, _unlocked):
			continue # still locked — don't reveal
		var tex: Variant = ITEM_ICONS.get(id)
		if tex == null:
			continue
		var owned := _rs.purchased_items.has(id)
		if owned and RunState.is_switchable(id):
			var sb := _switch_button(id, load(ITEM_DIR + tex), _rs.is_item_on(id))
			_items_row.add_child(sb)
			if id == _squash_id:
				_squash_id = &""
				_squash_next_frame(sb)
			continue
		if RunState.is_switchable(id):
			# Not bought yet: same 44x44 cell as the switch, so buying it moves nothing.
			var cell := CenterContainer.new()
			cell.name = String(id)
			cell.custom_minimum_size = Vector2(44, 44)
			cell.tooltip_text = tr(StringName(String(id) + "_name"))
			var ghost := TextureRect.new()
			ghost.custom_minimum_size = Vector2(28, 28)
			ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ghost.texture = load(ITEM_DIR + tex)
			ghost.modulate = Color(1, 1, 1, 0.25)
			cell.add_child(ghost)
			_items_row.add_child(cell)
			continue
		var tr_icon := TextureRect.new()
		tr_icon.custom_minimum_size = Vector2(28, 28)
		tr_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr_icon.texture = load(ITEM_DIR + tex)
		tr_icon.tooltip_text = tr(StringName(String(id) + "_name"))
		if not owned:
			tr_icon.modulate = Color(1, 1, 1, 0.25)
		# Sword and Shield carry their bonus next to the icon; the node is named after the item (zone_rect).
		var bonus := 0
		var bonus_color := Color.WHITE
		if id == &"sword":
			bonus = _rs.damage_bonus
			bonus_color = Color("ead6ac")
		elif id == &"shield":
			bonus = _rs.damage_reduction
			bonus_color = Color("6cc3ce")
		if bonus > 0:
			var box := HBoxContainer.new()
			box.name = String(id)
			box.add_theme_constant_override(&"separation", 2)
			box.alignment = BoxContainer.ALIGNMENT_CENTER
			box.add_child(tr_icon)
			var badge := Label.new()
			badge.name = &"Bonus"
			badge.text = "+%d" % bonus
			badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			badge.add_theme_font_size_override(&"font_size", 14)
			badge.add_theme_color_override(&"font_color", bonus_color)
			badge.add_theme_constant_override(&"outline_size", 4)
			badge.add_theme_color_override(&"font_outline_color", Color("100e13"))
			box.add_child(badge)
			_items_row.add_child(box)
		else:
			tr_icon.name = String(id)   # zone_rect(&"poison_item") finds the Poison icon by it
			_items_row.add_child(tr_icon)
	_items_row.visible = _items_row.get_child_count() > 0


## Colors of the switch frames. ON: bright icon in a gold frame. OFF: dim icon in a gray frame, crossed out in red.
## Not owned (a plain icon at 25% with no frame) is a third look, so the row reads at a glance.
const SWITCH_ON_FRAME := Color("f5c65a")
const SWITCH_ON_BG := Color("3d3016")
const SWITCH_OFF_FRAME := Color("5a5560")
const SWITCH_OFF_BG := Color("1b1820")
const SWITCH_OFF_SLASH := Color("eb6650")


var _squash_id: StringName = &""


## Squash the rebuilt switch once it has its real 44x44 size (one frame after it joined the tree).
func _squash_next_frame(b: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(b):
		Fx.squash(b)


## The button of an owned Poison / Fire Scroll: tap it to switch the item on or off (free, not a move).
func _switch_button(id: StringName, texture: Texture2D, on: bool) -> Button:
	var b := Button.new()
	b.name = String(id)
	b.custom_minimum_size = Vector2(44, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "%s: %s" % [tr(StringName(String(id) + "_name")), tr(&"switch_on" if on else &"switch_off")]
	b.set_meta(&"on", on)
	var box := StyleBoxFlat.new()
	box.bg_color = SWITCH_ON_BG if on else SWITCH_OFF_BG
	box.border_color = SWITCH_ON_FRAME if on else SWITCH_OFF_FRAME
	box.set_border_width_all(2)
	box.set_content_margin_all(0)
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		b.add_theme_stylebox_override(state, box)
	var icon := TextureRect.new()
	icon.name = &"Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = texture
	if not on:
		icon.modulate = Color(0.85, 0.85, 0.9, 0.8)
	b.add_child(icon)
	if not on:
		var slash := Control.new()
		slash.name = &"Slash"
		slash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slash.draw.connect(func():
			slash.draw_line(Vector2(7, slash.size.y - 7), Vector2(slash.size.x - 7, 7), Color("100e13"), 5.0)
			slash.draw_line(Vector2(7, slash.size.y - 7), Vector2(slash.size.x - 7, 7), SWITCH_OFF_SLASH, 3.0))
		b.add_child(slash)
	b.pressed.connect(func():
		_squash_id = id
		item_toggled.emit(id))
	return b


const LOG_COLORS := {
	&"info": Color(0.78, 0.78, 0.78),
	&"dim": Color(0.52, 0.52, 0.56),
	&"gold": Color(0.96, 0.78, 0.32),
	&"danger": Color(0.95, 0.42, 0.36),
	&"warn": Color(0.95, 0.65, 0.3),
	&"good": Color(0.55, 0.9, 0.55),
}


func add_log(message: String, tone: StringName = &"info") -> void:
	var l := Label.new()
	l.text = message
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", 14)
	l.add_theme_color_override(&"font_color", LOG_COLORS.get(tone, LOG_COLORS[&"info"]))
	l.modulate.a = 0.0
	_log_box.add_child(l)
	_log_box.move_child(l, 0)
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.25)
	# queue_free() defers removal — detach first or the while never sees the count drop
	while _log_box.get_child_count() > 50:
		var oldest := _log_box.get_child(_log_box.get_child_count() - 1)
		_log_box.remove_child(oldest)
		oldest.queue_free()


func show_streak(count: int) -> void:
	_streak_banner.text = tr(&"streak_banner").format({"count": count})
	_streak_banner.visible = true
	_streak_banner.scale = Vector2.ZERO
	_streak_banner.pivot_offset = _streak_banner.size / 2.0
	var tw := _streak_banner.create_tween()
	tw.tween_property(_streak_banner, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(1.6).timeout.connect(func(): _streak_banner.visible = false)
