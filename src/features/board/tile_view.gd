class_name TileView
extends Control
## Visual representation of one BoardTile. Stateless — renders its `tile`.

const GOBLIN_TEX := "res://assets/sprites/goblins/goblin-%d.png"
const VARIANT_DIR := "res://assets/sprites/variants/"
const ANIM_DIR := "res://assets/sprites/animated/"
const TWEEN_SLIDE := 0.11
const RANK_COLORS := {
	2: Color("a1c958"), 4: Color("eb6650"), 8: Color("b0c0ba"),
	16: Color("6cc3ce"), 32: Color("f18a57"), 64: Color("b997de"),
	128: Color("eb6650"), 256: Color("f5c65a"),
}

var tile: BoardTile

var _sprite: TextureRect
var _idle_frames: Array[AtlasTexture] = []
var _idle_frame := 0
var _hp_bar: ColorRect
var _hp_bg: ColorRect
var _hp_label: Label
var _hp_heart: TextureRect
var _border: Panel
var _badge_icon: TextureRect
var _hp_ghost: ColorRect
var _ghost_pct := 1.0
var _ghost_tween: Tween
var _chip: PanelContainer
var _chip_label: Label
var _chip_icon: TextureRect
var _wall_holder: Control     # blocked cell: clips the portcullis while it drops and rises
var _wall_sprite: TextureRect
var _wall_raised := false
var _chest_icon: TextureRect
var _blink_timer: Timer

const BOSS_DIR := "res://assets/sprites/bosses/"
const BOSS_IDLE_STEP := 0.22
const BLINK_EVERY := 2.6
const BLINK_FOR := 0.12


func setup(t: BoardTile, cell_size: float) -> void:
	tile = t
	custom_minimum_size = Vector2(cell_size, cell_size)
	size = Vector2(cell_size, cell_size)
	_build()
	_ignore_mouse(self)


## Tiles are pure presentation — the board owns all input. Without this every
## child (border panel, sprite, labels) eats swipes/taps before _gui_input.
func _ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)


func _build() -> void:
	_border = Panel.new()
	_border.set_anchors_preset(PRESET_FULL_RECT)
	var frame_name := "tile"
	match tile.kind:
		BoardTile.Kind.CHEST:
			frame_name = "tile_chest"
		BoardTile.Kind.SHOP:
			frame_name = "tile_shop"
	if tile.is_golden:
		frame_name = "tile_gold"
	_border.add_theme_stylebox_override(&"panel", PixelUI.frame(frame_name))
	# The boss and the blocked cell have their own frames. A fake chest is a chest in every respect but its icon.
	if tile.kind == BoardTile.Kind.BOSS:
		_border.add_theme_stylebox_override(&"panel", PixelUI.frame("tile_boss"))
	elif tile.kind == BoardTile.Kind.BLOCKED:
		_border.add_theme_stylebox_override(&"panel", PixelUI.frame("tile_blocked"))
	add_child(_border)

	if tile.kind == BoardTile.Kind.GOBLIN:
		_sprite = TextureRect.new()
		_sprite.set_anchors_preset(PRESET_FULL_RECT)
		_sprite.offset_bottom = -16
		_sprite.offset_top = 4
		_sprite.offset_left = 4
		_sprite.offset_right = -4
		_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# The chosen skin dresses the plain rank sprites; golden goblins and costume variants keep their own look.
		var skin := GoblinSkins.by_id(SaveManager.selected_skin) if tile.variant_file == "" and not tile.is_golden else {}
		var skin_dir := String(skin.get("sprite_dir", ""))   # art hook: a skin with its own sprites (none yet)
		var path := VARIANT_DIR + tile.variant_file if tile.variant_file != "" else GOBLIN_TEX % tile.value
		var own_art := skin_dir != "" and ResourceLoader.exists("%s/goblin-%d.png" % [skin_dir, tile.value])
		if own_art:
			path = "%s/goblin-%d.png" % [skin_dir, tile.value]
		_sprite.texture = load(path)
		if not skin.is_empty() and not own_art:
			_sprite.material = Fx.skin_material(StringName(skin.id))
		add_child(_sprite)
		var sheet_name := tile.variant_file if tile.variant_file != "" else "goblin-%d.png" % tile.value
		var sheet := load(ANIM_DIR + sheet_name) as Texture2D if not own_art else null   # own art: static for now
		if sheet != null:
			var frame_size := 38 if tile.variant_file != "" else 32
			for index in 6:
				var frame := AtlasTexture.new()
				frame.atlas = sheet
				frame.region = Rect2(index * frame_size, 0, frame_size, frame_size)
				_idle_frames.append(frame)
			_sprite.texture = _idle_frames[0]
			var idle_timer := Timer.new()
			idle_timer.wait_time = 0.19
			idle_timer.autostart = true
			idle_timer.timeout.connect(_advance_idle)
			add_child(idle_timer)

		# HP: always visible — a bar on top and the number (with a heart) at the bottom-left,
		# opposite the rank, so both read on every costume.
		_hp_bg = ColorRect.new()
		_hp_bg.color = Color(0, 0, 0, 0.7)
		_hp_bg.set_anchors_preset(PRESET_TOP_WIDE)
		_hp_bg.offset_top = 3
		_hp_bg.offset_left = 3
		_hp_bg.offset_right = -3
		_hp_bg.offset_bottom = 9
		_hp_bar = ColorRect.new()
		_hp_bar.color = Color(0.85, 0.12, 0.12)
		_hp_bar.set_anchors_preset(PRESET_FULL_RECT)
		_hp_bar.offset_left = 1
		_hp_bar.offset_top = 1
		_hp_bar.offset_bottom = -1
		_hp_bg.add_child(_hp_bar)
		add_child(_hp_bg)

		_hp_heart = PixelUI.icon("heart", 16)
		_hp_heart.set_anchors_preset(PRESET_BOTTOM_LEFT)
		_hp_heart.offset_left = 3
		_hp_heart.offset_top = -20
		_hp_heart.offset_right = 19
		_hp_heart.offset_bottom = -4
		add_child(_hp_heart)
		_hp_label = Label.new()
		_hp_label.set_anchors_preset(PRESET_BOTTOM_LEFT)
		_hp_label.offset_left = 21
		_hp_label.offset_top = -24
		_hp_label.offset_right = 52
		_hp_label.offset_bottom = -1
		_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_hp_label.add_theme_font_size_override(&"font_size", 17)
		_hp_label.add_theme_constant_override(&"outline_size", 6)
		_hp_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
		add_child(_hp_label)
		_update_hp_bar()

		# Rank sits in a corner so the face stays visible on every costume.
		var lvl := Label.new()
		lvl.set_anchors_preset(PRESET_BOTTOM_RIGHT)
		lvl.offset_left = -36
		lvl.offset_top = -22
		lvl.offset_right = -2
		lvl.offset_bottom = -1
		lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lvl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		lvl.add_theme_font_size_override(&"font_size", 18)
		lvl.add_theme_color_override(&"font_color", RANK_COLORS.get(tile.value, Color.WHITE))
		lvl.add_theme_constant_override(&"outline_size", 6)
		lvl.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
		lvl.text = str(tile.value)
		lvl.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(lvl)
	elif tile.kind == BoardTile.Kind.BOSS:
		_build_boss()
	elif tile.kind == BoardTile.Kind.BLOCKED:
		_build_blocked()
	else:
		var icon := PixelUI.icon(("chest_fake" if tile.fake else "chest") if tile.kind == BoardTile.Kind.CHEST else "shop", 36)
		if tile.kind == BoardTile.Kind.CHEST:
			_chest_icon = icon
		icon.set_anchors_preset(PRESET_FULL_RECT)
		icon.offset_top = 14
		var is_chest := tile.kind == BoardTile.Kind.CHEST
		icon.offset_bottom = -24 if is_chest else -18
		add_child(icon)
		var action := Label.new()
		action.set_anchors_preset(PRESET_BOTTOM_WIDE)
		action.offset_top = -26 if is_chest else -20
		action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if is_chest:
			# "PUSH A GOBLIN" is longer than the shop hint: let it take two lines.
			action.offset_bottom = -2
			action.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		action.text = tr(&"pushChest") if is_chest else tr(&"tapShop")
		action.add_theme_font_size_override(&"font_size", 12 if is_chest else 14)
		action.add_theme_color_override(&"font_color", Color("ead6ac"))
		add_child(action)
		# Lifetime countdown — expires in `turns_left` moves
		var ttl := Label.new()
		ttl.set_anchors_preset(PRESET_TOP_WIDE)
		ttl.offset_top = 2
		ttl.offset_bottom = 18
		ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ttl.add_theme_font_size_override(&"font_size", 13)
		ttl.add_theme_constant_override(&"outline_size", 4)
		ttl.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
		ttl.add_theme_color_override(&"font_color", Color(1.0, 0.85, 0.45))
		ttl.name = &"TtlLabel"
		add_child(ttl)
		if tile.fake:
			# The eye shuts for a moment now and then: the only tell.
			_blink_timer = Timer.new()
			_blink_timer.wait_time = BLINK_EVERY
			_blink_timer.autostart = true
			_blink_timer.timeout.connect(_blink)
			add_child(_blink_timer)

	# Poison / golden badge
	_badge_icon = PixelUI.icon("sparkle", 16)
	_badge_icon.set_anchors_preset(PRESET_TOP_RIGHT)
	_badge_icon.offset_left = -20
	_badge_icon.offset_top = 3
	_badge_icon.offset_right = -4
	_badge_icon.offset_bottom = 19
	add_child(_badge_icon)
	_update_badge()


## The boss (art spec docs/arte/jefes.md, sections 3 and 4): animated bust, health bar with a ghost, ability chip.
func _build_boss() -> void:
	_sprite = TextureRect.new()
	_sprite.set_anchors_preset(PRESET_FULL_RECT)
	_sprite.offset_left = 4
	_sprite.offset_right = -4
	_sprite.offset_top = 10
	_sprite.offset_bottom = -10
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.texture = load(BOSS_DIR + "boss_%d.png" % tile.value)
	add_child(_sprite)
	var sheet := load(BOSS_DIR + "boss_%d_idle.png" % tile.value) as Texture2D
	if sheet != null:
		for index in 6:
			var frame := AtlasTexture.new()
			frame.atlas = sheet
			frame.region = Rect2(index * 32, 0, 32, 32)
			_idle_frames.append(frame)
		_sprite.texture = _idle_frames[0]
		var idle_timer := Timer.new()
		idle_timer.wait_time = BOSS_IDLE_STEP
		idle_timer.autostart = true
		idle_timer.timeout.connect(_advance_idle)
		add_child(idle_timer)
	# Health bar, outside in: dark back, gold border, track, then ghost, fill and a highlight line.
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color("100e13")
	_hp_bg.set_anchors_preset(PRESET_TOP_WIDE)
	_hp_bg.offset_left = 3
	_hp_bg.offset_right = -3
	_hp_bg.offset_top = 3
	_hp_bg.offset_bottom = 13
	add_child(_hp_bg)
	var border := ColorRect.new()
	border.color = Color("976226")
	border.set_anchors_preset(PRESET_FULL_RECT)
	border.offset_left = 1
	border.offset_top = 1
	border.offset_right = -1
	border.offset_bottom = -1
	_hp_bg.add_child(border)
	var track := ColorRect.new()
	track.color = Color("1b1921")
	track.set_anchors_preset(PRESET_FULL_RECT)
	track.offset_left = 1
	track.offset_top = 1
	track.offset_right = -1
	track.offset_bottom = -1
	border.add_child(track)
	_hp_ghost = ColorRect.new()
	_hp_ghost.color = Color("ead6ac")
	_hp_ghost.set_anchors_preset(PRESET_FULL_RECT)
	track.add_child(_hp_ghost)
	_hp_bar = ColorRect.new()
	_hp_bar.color = Color("d64d3a")
	_hp_bar.set_anchors_preset(PRESET_FULL_RECT)
	track.add_child(_hp_bar)
	var shine := ColorRect.new()
	shine.color = Color("eb6650")
	shine.set_anchors_preset(PRESET_TOP_WIDE)
	shine.offset_bottom = 1
	_hp_bar.add_child(shine)
	# Health: heart and number, as on the goblins.
	_hp_heart = PixelUI.icon("heart", 16)
	_hp_heart.set_anchors_preset(PRESET_BOTTOM_LEFT)
	_hp_heart.offset_left = 3
	_hp_heart.offset_top = -20
	_hp_heart.offset_right = 19
	_hp_heart.offset_bottom = -4
	add_child(_hp_heart)
	_hp_label = Label.new()
	_hp_label.name = &"BossHpLabel"
	_hp_label.set_anchors_preset(PRESET_BOTTOM_LEFT)
	_hp_label.offset_left = 21
	_hp_label.offset_top = -24
	_hp_label.offset_right = 52
	_hp_label.offset_bottom = -1
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hp_label.add_theme_font_size_override(&"font_size", 17)
	_hp_label.add_theme_constant_override(&"outline_size", 6)
	_hp_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	add_child(_hp_label)
	# The ability chip, bottom right where a goblin shows its rank. A boss without a power has no chip.
	if tile.ability != &"" and tile.ability != &"none":
		_chip = PanelContainer.new()
		_chip.name = &"BossChip"
		_chip.set_anchors_preset(PRESET_BOTTOM_RIGHT)
		_chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_chip.offset_right = -3
		_chip.offset_bottom = -3
		_chip.offset_top = -22
		var chip_style := StyleBoxFlat.new()
		chip_style.bg_color = Color("100e13")
		chip_style.set_border_width_all(1)
		chip_style.border_color = Color("4a4145")
		chip_style.set_corner_radius_all(0)
		chip_style.content_margin_left = 2
		chip_style.content_margin_top = 1
		chip_style.content_margin_right = 3
		chip_style.content_margin_bottom = 1
		_chip.add_theme_stylebox_override(&"panel", chip_style)
		var box := HBoxContainer.new()
		box.add_theme_constant_override(&"separation", 2)
		_chip.add_child(box)
		_chip_icon = PixelUI.icon("ability_%s" % tile.ability, 16)
		box.add_child(_chip_icon)
		_chip_label = Label.new()
		_chip_label.name = &"BossChipLabel"
		_chip_label.add_theme_font_size_override(&"font_size", 18)
		_chip_label.add_theme_color_override(&"font_color", Color("ead6ac"))
		box.add_child(_chip_label)
		add_child(_chip)
	_ghost_pct = clampf(float(tile.hp) / float(maxi(tile.max_hp, 1)), 0.0, 1.0)
	_update_hp_bar()


## A cell the boss has blocked (spec section 5): the portcullis in a clipped holder and the moves it has left.
func _build_blocked() -> void:
	_wall_holder = Control.new()
	_wall_holder.set_anchors_preset(PRESET_FULL_RECT)
	_wall_holder.offset_left = 5
	_wall_holder.offset_top = 5
	_wall_holder.offset_right = -5
	_wall_holder.offset_bottom = -5
	_wall_holder.clip_contents = true
	add_child(_wall_holder)
	_wall_sprite = TextureRect.new()
	_wall_sprite.set_anchors_preset(PRESET_FULL_RECT)
	_wall_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_wall_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wall_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_wall_sprite.texture = load(BOSS_DIR + "blocked.png")
	_wall_holder.add_child(_wall_sprite)
	var ttl := Label.new()
	ttl.set_anchors_preset(PRESET_BOTTOM_WIDE)
	ttl.offset_top = -30
	ttl.offset_bottom = -2
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	ttl.add_theme_font_size_override(&"font_size", 26)
	ttl.add_theme_constant_override(&"outline_size", 8)
	ttl.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
	ttl.add_theme_color_override(&"font_color", Color("ead6ac"))
	ttl.name = &"TtlLabel"
	add_child(ttl)
	_update_wall()


## The portcullis lifts 10 px when its last move is up.
func _update_wall() -> void:
	if _wall_sprite == null:
		return
	var raised := tile.turns_left <= 1
	if raised == _wall_raised:
		return
	_wall_raised = raised
	var shift := -10.0 if raised else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wall_sprite, "offset_top", shift, 0.15)
	tw.tween_property(_wall_sprite, "offset_bottom", shift, 0.15)


## Appearing: the portcullis falls from above the cell (0.16 s, ease in).
func drop_in() -> void:
	if _wall_sprite == null:
		return
	_wall_sprite.offset_top = -90.0
	_wall_sprite.offset_bottom = -90.0
	var rest := -10.0 if _wall_raised else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wall_sprite, "offset_top", rest, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_wall_sprite, "offset_bottom", rest, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Expiring: the portcullis rises out of the cell in 0.2 s and the tile is freed.
func rise_out() -> void:
	if _wall_sprite == null:
		queue_free()
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wall_sprite, "offset_top", -90.0, 0.2).set_ease(Tween.EASE_IN)
	tw.tween_property(_wall_sprite, "offset_bottom", -90.0, 0.2).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)


## The fake chest shuts its eye for a blink.
func _blink() -> void:
	if _chest_icon == null or not tile.fake:
		return
	_chest_icon.texture = PixelUI.icon_texture("chest_fake_blink")
	get_tree().create_timer(BLINK_FOR).timeout.connect(func():
		if is_instance_valid(_chest_icon):
			_chest_icon.texture = PixelUI.icon_texture("chest_fake"))


## The trap bites: the mimic shows its teeth, a squash, and the chest is gone 0.35 s later.
func bite() -> void:
	if _chest_icon != null:
		_chest_icon.texture = PixelUI.icon_texture("chest_mimic")
	if _blink_timer != null:
		_blink_timer.stop()
	Fx.squash(self)
	get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(self):
			die_then_free())


## The boss steps back 3 px from the blow (0.05 s) and returns (0.10 s).
func recoil(direction: Vector2) -> void:
	var home := position
	var tw := create_tween()
	tw.tween_property(self, "position", home + direction.normalized() * 3.0, 0.05)
	tw.tween_property(self, "position", home, 0.10)


## The chip lights up when the power fires.
func flash_chip() -> void:
	if _chip == null:
		return
	_chip.modulate = Color(2.5, 2.5, 2.5)
	create_tween().tween_property(_chip, "modulate", Color.WHITE, 0.18)


func _advance_idle() -> void:
	if _sprite == null or _idle_frames.is_empty():
		return
	_idle_frame = (_idle_frame + 1) % _idle_frames.size()
	_sprite.texture = _idle_frames[_idle_frame]


func _update_hp_bar() -> void:
	if _hp_bar == null:
		return
	var pct := clampf(float(tile.hp) / float(maxi(tile.max_hp, 1)), 0.0, 1.0)
	if tile.kind == BoardTile.Kind.BOSS:
		# The fill jumps to the new value; the ghost of the old one waits 0.15 s and then drains in 0.35 s.
		_hp_bar.anchor_right = pct
		if pct < _ghost_pct - 0.001:
			if _ghost_tween:
				_ghost_tween.kill()
			_hp_ghost.anchor_right = _ghost_pct
			_ghost_tween = create_tween()
			_ghost_tween.tween_interval(0.15)
			_ghost_tween.tween_property(_hp_ghost, "anchor_right", pct, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		elif _ghost_tween == null or not _ghost_tween.is_running():
			_hp_ghost.anchor_right = pct
		_ghost_pct = pct
		_hp_label.text = str(maxi(tile.hp, 0))
		_hp_label.add_theme_color_override(&"font_color", Color.WHITE if tile.hp >= tile.max_hp else Color("ff8f7a"))
		if _chip_label != null:
			_chip_label.text = str(tile.turns_left)
			var urgent := tile.turns_left <= 1
			_chip_label.add_theme_color_override(&"font_color", Color("ff7359") if urgent else Color("ead6ac"))
			var chip_style := _chip.get_theme_stylebox(&"panel") as StyleBoxFlat
			chip_style.border_color = Color("eb6650") if urgent else Color("4a4145")
			if urgent:
				var tw := create_tween()   # a beat each time the count lands on 1
				tw.tween_property(_chip, "modulate", Color(1.7, 0.6, 0.4), 0.15)
				tw.tween_property(_chip, "modulate", Color.WHITE, 0.15)
		return
	_hp_bar.anchor_right = pct
	_hp_label.text = str(maxi(tile.hp, 0))
	# White at full health, warm red once hurt.
	_hp_label.add_theme_color_override(&"font_color", Color.WHITE if tile.hp >= tile.max_hp else Color("ff8f7a"))


func refresh() -> void:
	_update_hp_bar()
	_update_badge()
	# Last-turn urgency: chests/shops/blocked cells throb when about to vanish
	_update_wall()
	if tile.kind != BoardTile.Kind.GOBLIN and tile.kind != BoardTile.Kind.BOSS and tile.kind != BoardTile.Kind.BLOCKED and tile.turns_left <= 1:
		var tw := create_tween()
		tw.tween_property(_border, "modulate", Color(1.7, 0.6, 0.4), 0.15)
		tw.tween_property(_border, "modulate", Color.WHITE, 0.15)


func _update_badge() -> void:
	if tile.kind != BoardTile.Kind.GOBLIN:
		_badge_icon.visible = false
		var ttl := get_node_or_null(^"TtlLabel") as Label
		if ttl:
			ttl.text = str(tile.turns_left)
		return
	if tile.toxic and tile.poisoned > 0:
		_badge_icon.texture = PixelUI.icon_texture("toxic")   # the boss's venom: violet, and it stings you
		_badge_icon.visible = true
	elif tile.poisoned > 0:
		_badge_icon.texture = PixelUI.icon_texture("poison")
		_badge_icon.visible = true
	elif tile.is_golden:
		_badge_icon.texture = PixelUI.icon_texture("sparkle")
		_badge_icon.visible = true
	else:
		_badge_icon.visible = false


func flash_damage() -> void:
	modulate = Color(2.5, 2.5, 2.5)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color.WHITE, 0.18)


func die_then_free() -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector2(1.3, 0.1), 0.18).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(queue_free)
