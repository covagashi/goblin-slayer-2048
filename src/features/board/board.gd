class_name GameBoard
extends Control
## 4×4 board: background cells, tile views, swipe/tap input, event-driven
## animations. Owns TileView nodes — the engine owns the data.

signal swiped(dir: StringName)
signal cell_tapped(r: int, c: int)
signal boss_landed
signal ability_used(ability: StringName)

const SLIDE := 0.11
const IMPACT_DELAY := 0.08
const SPAWN_DELAY := 0.12

var rope_mode := false
var rope_selected := Vector2i(-1, -1)
var bomb_mode := false
var bomb_selected := Vector2i(-1, -1)
var input_enabled := true

var _grid: Array = []
var _views := {} # tile.id -> TileView
var _bg_cells := []
var _tiles_layer: Control
var _fx_layer: Control
var _rope_layer: Control
var _bomb_layer: Control
var _danger: Panel
var _touch_start := Vector2.INF
var _touch_index := -1
var _danger_tween: Tween
var _cell := 0.0
var _entrance: Tween              # the boss landing: marker blinks, then the drop
var _entrance_view: TileView
var _entrance_marker: Control
var _zone_cells: Array[Vector2i] = []   # the four cells beside the boss: where a fusion hurts it
var _zone_style: StyleBoxFlat
var _floor_style: StyleBoxFlat


func _ready() -> void:
	clip_contents = true

	var bg := GridContainer.new()
	bg.columns = GameConfig.GRID_SIZE
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.add_theme_constant_override(&"h_separation", 4)
	bg.add_theme_constant_override(&"v_separation", 4)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	for i in GameConfig.GRID_SIZE * GameConfig.GRID_SIZE:
		var cell := Panel.new()
		var floor := StyleBoxFlat.new()
		floor.bg_color = Color("16141a")
		floor.border_color = Color("2c2830")
		floor.set_border_width_all(2)
		floor.set_corner_radius_all(2)
		_floor_style = floor
		cell.add_theme_stylebox_override(&"panel", floor)
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.size_flags_vertical = SIZE_EXPAND_FILL
		cell.mouse_filter = MOUSE_FILTER_IGNORE # decorative — board owns input
		bg.add_child(cell)
		_bg_cells.append(cell)

	_zone_style = StyleBoxFlat.new()
	_zone_style.bg_color = Color("261619")
	_zone_style.border_color = Color("5b3740")
	_zone_style.set_border_width_all(2)
	_zone_style.set_corner_radius_all(2)

	_tiles_layer = Control.new()
	_tiles_layer.set_anchors_preset(PRESET_FULL_RECT)
	_tiles_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_tiles_layer)

	_fx_layer = Control.new()
	_fx_layer.set_anchors_preset(PRESET_FULL_RECT)
	_fx_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_fx_layer)

	_rope_layer = Control.new()
	_rope_layer.set_anchors_preset(PRESET_FULL_RECT)
	_rope_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_rope_layer.draw.connect(_draw_rope_hints)
	add_child(_rope_layer)

	_bomb_layer = Control.new()
	_bomb_layer.set_anchors_preset(PRESET_FULL_RECT)
	_bomb_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_bomb_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bomb_layer.draw.connect(_draw_bomb_hints)
	add_child(_bomb_layer)

	_danger = Panel.new()
	_danger.set_anchors_preset(PRESET_FULL_RECT)
	var dst := StyleBoxFlat.new()
	dst.bg_color = Color(0, 0, 0, 0)
	dst.border_color = Color(0.85, 0.1, 0.1, 0.9)
	dst.set_border_width_all(3)
	_danger.add_theme_stylebox_override(&"panel", dst)
	_danger.mouse_filter = MOUSE_FILTER_IGNORE
	_danger.visible = false
	add_child(_danger)

	resized.connect(_on_resized)


## Square as wide as its slot is tall (full width unless the screen is short), pinned to the top of the slot.
func _fit_square() -> void:
	var p := get_parent() as Control
	if p == null or p.size.x <= 1.0:
		return
	# The HUD sizes the slot's height: full width, or less on a short screen. Centered when narrower than the slot.
	var side := minf(p.size.x, maxf(p.custom_minimum_size.y, 1.0))
	size = Vector2(side, side)
	position = Vector2((p.size.x - side) / 2.0, 0.0)
	_on_resized()


func _on_resized() -> void:
	_cell = size.x / GameConfig.GRID_SIZE
	for id in _views:
		var v: TileView = _views[id]
		v.size = Vector2(_cell - 6, _cell - 6)
		v.position = _cell_pos(v.tile.row, v.tile.col)
	_rope_layer.queue_redraw()
	_bomb_layer.queue_redraw()


func _cell_pos(r: int, c: int) -> Vector2:
	return Vector2(c * _cell + 3, r * _cell + 3)


func cell_center(r: int, c: int) -> Vector2:
	return _cell_pos(r, c) + Vector2(_cell, _cell) / 2.0


## Global rect of a cell (the tile's own size, without the gap), for the tutorial pointer.
func cell_rect_global(r: int, c: int) -> Rect2:
	return Rect2(global_position + _cell_pos(r, c), Vector2(_cell - 6.0, _cell - 6.0))


func set_grid(grid: Array) -> void:
	_grid = grid
	_sync_views()


func _sync_views() -> void:
	var alive := {}
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = _grid[r][c]
			if t == null:
				continue
			alive[t.id] = true
			var v: TileView = _views.get(t.id)
			if v == null:
				v = _spawn_view(t, false)
			elif v.tile != t:
				v.tile = t
				v.refresh()
			v.position = _cell_pos(r, c)
	for id in _views.keys():
		if not alive.has(id):
			_views[id].queue_free()
			_views.erase(id)
	if _entrance == null:   # a boss still dropping in does not mark its zone yet
		var boss_cell := GridEngine.find_boss_cell(_grid)
		set_boss_zone(boss_cell if boss_cell.x >= 0 else Vector2i(-1, -1))


func _spawn_view(t: BoardTile, animate := true) -> TileView:
	var v := TileView.new()
	v.setup(t, _cell - 6)
	v.position = _cell_pos(t.row, t.col)
	_tiles_layer.add_child(v)
	_views[t.id] = v
	if animate:
		Fx.pop(v)
	return v


# ---------------------------------------------------------------------------
# Input — swipe + taps (touch via InputEventScreen*, mouse via emulate_touch)
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			_touch_start = event.position
		elif not event.pressed and event.index == _touch_index:
			if not event.canceled and _touch_start != Vector2.INF:
				_release(event.position)
			_touch_start = Vector2.INF
			_touch_index = -1
	elif event is InputEventScreenDrag and event.index == _touch_index and _touch_start != Vector2.INF:
		# Commit swipe early once past threshold — feels snappier
		var d: Vector2 = event.position - _touch_start
		if d.length() > GameConfig.SWIPE_MIN_DIST_PX * 2.0:
			_commit_swipe(d)


func _release(pos: Vector2) -> void:
	var d: Vector2 = pos - _touch_start
	if d.length() < GameConfig.SWIPE_MIN_DIST_PX:
		_tap(pos)
	else:
		_commit_swipe(d)
	_touch_start = Vector2.INF


func _commit_swipe(d: Vector2) -> void:
	if _touch_start == Vector2.INF:
		return
	_touch_start = Vector2.INF
	if rope_mode or bomb_mode:
		return
	var dir: StringName = &"left"
	if absf(d.x) > absf(d.y):
		dir = &"right" if d.x > 0 else &"left"
	else:
		dir = &"down" if d.y > 0 else &"up"
	swiped.emit(dir)


func _tap(pos: Vector2) -> void:
	if _cell <= 0 or not Rect2(Vector2.ZERO, size).has_point(pos):
		return
	var r := int(pos.y / _cell)
	var c := int(pos.x / _cell)
	if r >= 0 and r < GameConfig.GRID_SIZE and c >= 0 and c < GameConfig.GRID_SIZE:
		cell_tapped.emit(r, c)


# ---------------------------------------------------------------------------
# Rope mode visuals
# ---------------------------------------------------------------------------

func set_rope_mode(active: bool, selected := Vector2i(-1, -1)) -> void:
	rope_mode = active
	rope_selected = selected
	_rope_layer.queue_redraw()
	for id in _views:
		var v: TileView = _views[id]
		v.modulate = Color(1.4, 1.4, 0.6) if (active and v.tile.row == selected.x and v.tile.col == selected.y) else Color.WHITE


func _draw_rope_hints() -> void:
	if not rope_mode or _grid.is_empty():
		return
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			if _grid[r][c] == null:
				_rope_layer.draw_rect(Rect2(_cell_pos(r, c), Vector2(_cell - 6, _cell - 6)), Color(0.3, 0.9, 0.3, 0.18), true)
				_rope_layer.draw_rect(Rect2(_cell_pos(r, c), Vector2(_cell - 6, _cell - 6)), Color(0.3, 0.9, 0.3, 0.5), false, 2.0)


# ---------------------------------------------------------------------------
# Bomb mode visuals: every goblin is a valid target; the chosen one shows its blast
# ---------------------------------------------------------------------------

func set_bomb_mode(active: bool, selected := Vector2i(-1, -1)) -> void:
	bomb_mode = active
	bomb_selected = selected if active else Vector2i(-1, -1)
	if _bomb_layer != null:   # not built until the board enters the tree
		_bomb_layer.queue_redraw()


func _draw_bomb_hints() -> void:
	if not bomb_mode or _grid.is_empty():
		return
	var blast := {}
	if bomb_selected != Vector2i(-1, -1):
		for tg in GridEngine.bomb_targets(_grid, bomb_selected):
			blast[tg.at] = int(tg.damage)
	var font := _bomb_layer.get_theme_default_font()
	var side := Vector2(_cell - 6, _cell - 6)
	for r in GameConfig.GRID_SIZE:
		for c in GameConfig.GRID_SIZE:
			var t: BoardTile = _grid[r][c]
			if t == null or not t.is_bomb_target():
				continue
			var rect := Rect2(_cell_pos(r, c), side)
			var at := Vector2i(r, c)
			if blast.has(at):
				var main: bool = at == bomb_selected
				var col := Color(0.95, 0.2, 0.12) if main else Color(1.0, 0.6, 0.1)
				_bomb_layer.draw_rect(rect, Color(col, 0.38), true)
				_bomb_layer.draw_rect(rect, Color(col, 1.0), false, 3.0)
				if blast[at] >= t.hp:
					# This one dies: a skull (x2 of the 16 px icon) instead of the damage.
					var skull := PixelUI.icon_texture("skull")
					_bomb_layer.draw_texture_rect(skull, Rect2((rect.get_center() - Vector2(16, 16)).round(), Vector2(32, 32)), false)
				else:
					var text := "-%d" % blast[at]
					var size := 30 if main else 24
					var pos := rect.get_center() + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0, size * 0.3)
					_bomb_layer.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color(0, 0, 0, 0.95))
					_bomb_layer.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("fff1c9"))
			else:
				_bomb_layer.draw_rect(rect, Color(1.0, 0.55, 0.1, 0.14), true)
				_bomb_layer.draw_rect(rect, Color(1.0, 0.55, 0.1, 0.6), false, 2.0)


# ---------------------------------------------------------------------------
# Danger border (horde incoming)
# ---------------------------------------------------------------------------

func set_danger(on: bool) -> void:
	if _danger.visible == on:
		return
	if _danger_tween:
		_danger_tween.kill()
	_danger.visible = on
	if on:
		_danger_tween = _danger.create_tween().set_loops()
		_danger_tween.tween_property(_danger, "modulate:a", 0.25, 0.4)
		_danger_tween.tween_property(_danger, "modulate:a", 1.0, 0.4)
	else:
		_danger.modulate.a = 1.0


func view_for(id: int) -> TileView:
	return _views.get(id)


# ---------------------------------------------------------------------------
# Event application — the juice orchestration
# ---------------------------------------------------------------------------

func apply_events(events: Array, final_grid: Array) -> void:
	_grid = final_grid

	# Phase 1 — slides
	for e in events:
		match e.type:
			&"tile_move":
				var v: TileView = _views.get(e.id)
				if v:
					v.tile.row = e.to.x
					v.tile.col = e.to.y
					var tw := v.create_tween()
					tw.tween_property(v, "position", _cell_pos(e.to.x, e.to.y), SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			&"tile_consume":
				var v: TileView = _views.get(e.id)
				if v:
					var tw := v.create_tween()
					tw.tween_property(v, "position", _cell_pos(e.to.x, e.to.y), SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
					if v.tile.kind == BoardTile.Kind.CHEST and v.tile.fake:
						_bite_views[e.id] = v     # the trap stays to bite; fake_chest_hit frees it
					else:
						tw.tween_callback(v.queue_free)
					_views.erase(e.id)

	# Phase 2 — impacts (after tiles land)
	for e in events:
		match e.type:
			&"merge":
				_delayed(func():
					Fx.play_sprite(_fx_layer, cell_center(e.at.x, e.at.y), "impact")
					Fx.burst(_fx_layer, cell_center(e.at.x, e.at.y), Color(1.0, 0.6, 0.15), 10, 60.0, "particle_spark")
				, IMPACT_DELAY)
			&"merge_result":
				_delayed(func():
					var v := _spawn_view(e.tile)
					Fx.squash(v)
				, IMPACT_DELAY)
			&"slain":
				_delayed(func():
					_kill_view_at(e.at)
					Fx.play_sprite(_fx_layer, cell_center(e.at.x, e.at.y), "flame" if e.get("fire") else "slash")
					Fx.burst(_fx_layer, cell_center(e.at.x, e.at.y), Color(0.8, 0.1, 0.1) if not e.get("fire") else Color(1.0, 0.45, 0.05), 14, 60.0, "particle_ember" if e.get("fire") else "particle_chunk")
					Fx.floating_text(_fx_layer, cell_center(e.at.x, e.at.y), "+%d" % e.gold, Color(0.95, 0.75, 0.2), 16)
				, IMPACT_DELAY)
			&"chest_opened":
				_delayed(func():
					Fx.play_sprite(_fx_layer, cell_center(e.at.x, e.at.y), "gold")
					Fx.burst(_fx_layer, cell_center(e.at.x, e.at.y), Color(0.95, 0.75, 0.2), 12, 60.0, "particle_spark")
					Fx.floating_text(_fx_layer, cell_center(e.at.x, e.at.y), "+%d" % int(e.get("gold", 0)), Color(0.95, 0.75, 0.2), 16)
				, IMPACT_DELAY)
			&"spawn":
				_delayed(func():
					var sv := _spawn_view(e.tile, e.tile.kind != BoardTile.Kind.BLOCKED)
					if e.tile.kind == BoardTile.Kind.BLOCKED:
						_drop_wall(sv, e.tile)
				, SPAWN_DELAY)
			&"golden_spawn":
				_delayed(func():
					Fx.play_sprite(_fx_layer, cell_center(e.at.x, e.at.y), "gold")
					Fx.burst(_fx_layer, cell_center(e.at.x, e.at.y), Color(1.0, 0.9, 0.3), 18, 90.0, "particle_spark")
				, SPAWN_DELAY)
			&"poison_tick":
				var v := _view_at(e.at)
				if v:
					Fx.play_sprite(_fx_layer, cell_center(e.at.x, e.at.y), "poison")
					Fx.burst(_fx_layer, cell_center(e.at.x, e.at.y), Color(0.5, 0.85, 0.24), 6, 35.0, "particle_poison")
					if e.died:
						_delayed(func(): _kill_view_at(e.at), IMPACT_DELAY)
					else:
						v.flash_damage()
						v.refresh()
			&"bomb":
				_delayed(func():
					for cell in e.cells:
						var at: Vector2i = cell.at
						var main: bool = at == e.at
						Fx.play_sprite(_fx_layer, cell_center(at.x, at.y), "flame" if main else "impact")
						Fx.burst(_fx_layer, cell_center(at.x, at.y), Color(1.0, 0.45, 0.05), 16 if main else 8, 100.0 if main else 60.0, "particle_ember")
						Fx.floating_text(_fx_layer, cell_center(at.x, at.y) + Vector2(0, -14), "-%d" % int(cell.damage), Color("fff1c9"), 20)
				, IMPACT_DELAY)
			&"bomb_hit":
				_delayed(func():
					var v := _view_at(e.at)
					if v:
						v.flash_damage()
						v.refresh()
				, IMPACT_DELAY)
			&"fire_hit":
				var v := _view_at(e.at)
				if v:
					v.flash_damage()
					v.refresh()
			&"fire_trigger":
				for mc in e.cells:
					Fx.play_sprite(_fx_layer, cell_center(mc.x, mc.y), "flame")
					Fx.burst(_fx_layer, cell_center(mc.x, mc.y), Color(1.0, 0.45, 0.05), 16, 110.0, "particle_ember")
			&"shop_removed", &"chest_vanished":
				# Another tile may already be sliding into the expired tile's cell.
				_delayed(func(): _kill_view_id(e.id), SPAWN_DELAY)
			&"block_removed":
				_delayed(func():
					var wv: TileView = _views.get(e.id)
					if wv:
						_views.erase(e.id)
						wv.rise_out()
				, SPAWN_DELAY)
			&"boss_spawn":
				_start_boss_entrance(e)
			&"boss_hit":
				_delayed(func():
					var at: Vector2i = e.at
					var bv: TileView = _views.get(e.id)
					if bv == null:
						bv = _view_at(at)
					if bv:
						bv.flash_damage()
						bv.refresh()
						if e.source == &"merge":
							var from := _merge_beside(events, at)
							if from.x >= 0:
								bv.recoil(Vector2(at.y - from.y, at.x - from.x))
					Fx.play_sprite(_fx_layer, cell_center(at.x, at.y), "slash")
					Fx.floating_text(_fx_layer, cell_center(at.x, at.y) + Vector2(0, -22), "-%d" % int(e.damage), Color("eb6650"), 22)
				, IMPACT_DELAY)
			&"boss_slain":
				_delayed(func(): _play_boss_death(e), IMPACT_DELAY * 2.0)
			&"boss_ability":
				_delayed(func(): _play_boss_ability(e), IMPACT_DELAY)
			&"fake_chest_hit":
				_delayed(func():
					var cv: TileView = _bite_views.get(int(e.get("id", -1)))
					if cv:
						_bite_views.erase(int(e.id))
						cv.bite()
				, IMPACT_DELAY)
			&"toxic_sting":
				# The poison ticks before the slide: the sting shows where the goblin ends up, not where it was.
				_delayed(func():
					var tv: TileView = _views.get(int(e.get("id", -1)))
					var spot: Vector2i = e.at
					if tv != null:
						spot = Vector2i(tv.tile.row, tv.tile.col)
						tv.flash_damage()
					Fx.burst(_fx_layer, cell_center(spot.x, spot.y), Color("9e6bc4"), 6, 35.0, "particle_poison")
				, SLIDE)
			&"poisoned":
				var v := _view_at(e.at)
				if v:
					v.refresh()

	# Safety resync after animations settle
	var resync := func():
		for r in GameConfig.GRID_SIZE:
			for c in GameConfig.GRID_SIZE:
				var t: BoardTile = _grid[r][c]
				if t == null:
					continue
				var v: TileView = _views.get(t.id)
				if v != null:
					v.position = _cell_pos(r, c)
					v.refresh()
	get_tree().create_timer(SPAWN_DELAY + POP_SLACK).timeout.connect(resync)


const POP_SLACK := 0.15
var _bite_views := {}   # fake chests that were pushed into and are about to bite
const POWER_COLORS := {
	&"fake_chest": Color("f5c65a"), &"summon": Color("6cc3ce"), &"poison": Color("b997de"),
	&"double_horde": Color("eb6650"), &"block": Color("b0c0ba"),
}


## The fusion in this swipe that hurt the boss: the merge cell orthogonally beside it.
func _merge_beside(events: Array, boss_at: Vector2i) -> Vector2i:
	for ev in events:
		if ev.type == &"merge":
			var d: Vector2i = ev.at - boss_at
			if absi(d.x) + absi(d.y) == 1:
				return ev.at
	return Vector2i(-1, -1)


## Marks the four cells where a fusion hurts the boss (art spec section 8). (-1, -1) clears them.
func set_boss_zone(boss_at: Vector2i) -> void:
	var want: Array[Vector2i] = []
	if boss_at.x >= 0:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c: Vector2i = boss_at + d
			if c.x >= 0 and c.x < GameConfig.GRID_SIZE and c.y >= 0 and c.y < GameConfig.GRID_SIZE:
				want.append(c)
	if want == _zone_cells:
		return
	for c in _zone_cells:
		_bg_cells[c.x * GameConfig.GRID_SIZE + c.y].add_theme_stylebox_override(&"panel", _floor_style)
	_zone_cells = want
	for c in _zone_cells:
		_bg_cells[c.x * GameConfig.GRID_SIZE + c.y].add_theme_stylebox_override(&"panel", _zone_style)


func is_entrance_running() -> bool:
	return _entrance != null


## Finishes the boss landing at once (a tap skips the notice).
func skip_entrance() -> void:
	if _entrance != null and _entrance.is_valid():
		_entrance.custom_step(10.0)


## The boss landing (art spec section 9, from t = 0 of the notice): after the banner has gone (1.48 s) the cell
## blinks a dashed frame three times, then the boss falls in (1.6 -> 1.0 scale, fading in, 0.16 s) and lands.
func _start_boss_entrance(e: Dictionary) -> void:
	var at: Vector2i = e.at
	_entrance_view = _spawn_view(e.tile, false)
	_entrance_view.visible = false
	_entrance_view.pivot_offset = _entrance_view.size / 2.0
	_entrance_marker = Control.new()
	_entrance_marker.mouse_filter = MOUSE_FILTER_IGNORE
	_entrance_marker.position = _cell_pos(at.x, at.y)
	_entrance_marker.size = Vector2(_cell - 6, _cell - 6)
	_entrance_marker.visible = false
	_entrance_marker.draw.connect(_draw_marker)
	_fx_layer.add_child(_entrance_marker)
	_entrance = create_tween()
	_entrance.tween_interval(1.48)
	for i in 3:
		_entrance.tween_callback(func(): _entrance_marker.visible = true)
		_entrance.tween_interval(0.05)
		_entrance.tween_callback(func(): _entrance_marker.visible = false)
		_entrance.tween_interval(0.05)
	_entrance.tween_callback(func():
		_entrance_view.visible = true
		_entrance_view.scale = Vector2(1.6, 1.6)
		_entrance_view.modulate.a = 0.0)
	_entrance.tween_property(_entrance_view, "scale", Vector2.ONE, 0.16)
	_entrance.parallel().tween_property(_entrance_view, "modulate:a", 1.0, 0.16)
	_entrance.tween_callback(func(): _land_boss(at))


func _draw_marker() -> void:
	# A dashed 4 px frame in the boss red.
	var w := _entrance_marker.size.x
	var h := _entrance_marker.size.y
	var col := Color("eb6650")
	var x := 0.0
	while x < w:
		var len := minf(10.0, w - x)
		_entrance_marker.draw_rect(Rect2(x, 0, len, 4), col)
		_entrance_marker.draw_rect(Rect2(x, h - 4, len, 4), col)
		x += 16.0
	var y := 0.0
	while y < h:
		var len := minf(10.0, h - y)
		_entrance_marker.draw_rect(Rect2(0, y, 4, len), col)
		_entrance_marker.draw_rect(Rect2(w - 4, y, 4, len), col)
		y += 16.0


func _land_boss(at: Vector2i) -> void:
	if _entrance_marker != null:
		_entrance_marker.queue_free()
		_entrance_marker = null
	if _entrance_view != null and is_instance_valid(_entrance_view):
		_entrance_view.scale = Vector2.ONE
		_entrance_view.modulate.a = 1.0
		_entrance_view.visible = true
	_entrance = null
	_entrance_view = null
	var boss_cell := GridEngine.find_boss_cell(_grid)
	set_boss_zone(boss_cell if boss_cell.x >= 0 else at)
	Fx.shake(self, 8.0, 0.3)
	Fx.burst(_fx_layer, cell_center(at.x, at.y), Color("4a4145"), 18, 90.0, "particle_chunk")
	Fx.play_sprite(_fx_layer, cell_center(at.x, at.y), "impact")
	AudioManager.play_sfx(&"bomb")
	boss_landed.emit()


## A blocked cell appears: the portcullis drops, the board shakes and dust flies (art spec section 5).
func _drop_wall(v: TileView, t: BoardTile) -> void:
	v.drop_in()
	get_tree().create_timer(0.16).timeout.connect(func():
		Fx.shake(self, 4.0, 0.15)
		Fx.burst(_fx_layer, cell_center(t.row, t.col), Color("75838b"), 10, 50.0, "particle_chunk"))


## The boss dies (art spec section 10): three white flashes, a shake, bone and gold bursts, and it is gone.
func _play_boss_death(e: Dictionary) -> void:
	var at: Vector2i = e.at
	var bv: TileView = _views.get(e.id)
	set_boss_zone(Vector2i(-1, -1))
	if bv != null:
		var tw := bv.create_tween()
		for i in 3:
			tw.tween_callback(func(): bv.modulate = Color(2.5, 2.5, 2.5))
			tw.tween_property(bv, "modulate", Color.WHITE, 0.08)
		tw.tween_callback(func():
			_views.erase(e.id)
			bv.die_then_free())
	Fx.shake(self, 10.0, 0.4)
	Fx.burst(_fx_layer, cell_center(at.x, at.y), Color("ead6ac"), 24, 120.0, "particle_chunk")
	Fx.burst(_fx_layer, cell_center(at.x, at.y), Color("f5c65a"), 20, 100.0, "particle_spark")
	Fx.play_sprite(_fx_layer, cell_center(at.x, at.y), "impact")


## A boss power going off (art spec section 10): the boss squashes, its chip flashes, a short name rises over it in
## the power's colour, and each power adds its own effect.
func _play_boss_ability(e: Dictionary) -> void:
	var at: Vector2i = e.at
	var col: Color = POWER_COLORS.get(e.ability, Color.WHITE)
	var bv := _view_at(at)
	if bv:
		Fx.squash(bv)
		bv.flash_chip()
		bv.refresh()
	Fx.floating_text(_fx_layer, cell_center(at.x, at.y) + Vector2(0, -30), tr(StringName("bossPower_%s" % e.ability)), col, 20)
	match e.ability:
		&"fake_chest":
			Fx.burst(_fx_layer, cell_center(at.x, at.y), col, 14, 80.0, "particle_spark")
			for cell in e.targets:
				Fx.burst(_fx_layer, cell_center(cell.x, cell.y), col, 10, 60.0, "particle_spark")
		&"summon":
			for cell in e.targets:
				Fx.burst(_fx_layer, cell_center(cell.x, cell.y), col, 12, 60.0, "particle_spark")
		&"poison":
			Fx.play_sprite(_fx_layer, cell_center(at.x, at.y), "poison")
			Fx.burst(_fx_layer, cell_center(at.x, at.y), Color("9e6bc4"), 12, 60.0, "particle_poison")
			for cell in e.targets:
				Fx.play_sprite(_fx_layer, cell_center(cell.x, cell.y), "poison")
				Fx.burst(_fx_layer, cell_center(cell.x, cell.y), Color("9e6bc4"), 10, 50.0, "particle_poison")
		&"double_horde":
			Fx.burst(_fx_layer, cell_center(at.x, at.y), col, 14, 80.0, "particle_spark")
			ability_used.emit(e.ability)
		&"block":
			pass   # the portcullis falls on its own through the spawn event


func _view_at(at: Vector2i) -> TileView:
	for id in _views:
		var v: TileView = _views[id]
		if v.tile.row == at.x and v.tile.col == at.y:
			return v
	return null


func _kill_view_at(at: Vector2i) -> void:
	var v := _view_at(at)
	if v:
		_kill_view_id(v.tile.id)


func _kill_view_id(id: int) -> void:
	var view: TileView = _views.get(id)
	if view:
		_views.erase(id)
		view.die_then_free()


func _delayed(cb: Callable, delay: float) -> void:
	get_tree().create_timer(delay).timeout.connect(cb)
