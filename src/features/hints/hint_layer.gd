class_name HintLayer
extends Control
## The tutorial bubble and the first-time messages of a run: one bubble at a time over the event log (never over
## the board), and a pulsing frame around what it talks about. It never blocks the run: the board keeps taking
## swipes while a bubble is up.
##
## What shows, in order: the tutorial step on (TutorialGuide) and, when there is none, the next first-time message
## (Hints) of the queue. Nothing shows while the scene says it is busy (a panel is open, the boss notice runs, the
## run is over); the queue waits. A first-time message counts as seen when it closes: with OK or a few moves later.

signal tutorial_dismissed   # OK on an info step of the tutorial
signal tutorial_skipped     # "Skip tutorial"

const HINT_MOVES := 3       # a first-time message closes by itself this many moves after it showed
const MARGIN := 8.0

var _rs: RunState
var _blocked: Callable       # () -> bool: the scene is busy
var _locate: Callable        # (target: Dictionary) -> Rect2 in global coordinates (empty: nothing to mark)
var _tutorial_target: Callable   # () -> Dictionary: what the tutorial step marks now
var _log_rect: Callable      # () -> Rect2: the event log in global coordinates; the bubble takes its place
var _queue: Array[StringName] = []
var _hint: StringName = &""  # the first-time message on screen (&"": none)
var _hint_move := 0          # moves_count when it showed
var _shown := ""             # what the bubble holds now: "t<step>" / "h<id>" / ""
var _pointer_target: Dictionary = {}

var _bubble: PanelContainer
var _title: Label
var _body: Label
var _skip_btn: Button
var _ok_btn: Button
var _pointer: Control
var _pointer_tween: Tween
var _bubble_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_build()


func setup(rs: RunState, blocked: Callable, locate: Callable, tutorial_target: Callable, log_rect: Callable) -> void:
	_rs = rs
	_log_rect = log_rect
	_blocked = blocked
	_locate = locate
	_tutorial_target = tutorial_target


func _build() -> void:
	_pointer = Control.new()
	_pointer.name = &"HintPointer"
	_pointer.mouse_filter = MOUSE_FILTER_IGNORE
	_pointer.visible = false
	_pointer.draw.connect(_draw_pointer)
	add_child(_pointer)

	_bubble = PanelContainer.new()
	_bubble.name = &"HintBubble"
	_bubble.theme_type_variation = &"CardPanel"
	_bubble.visible = false
	_bubble.anchor_left = 0.0
	_bubble.anchor_right = 1.0
	_bubble.anchor_top = 1.0
	_bubble.anchor_bottom = 1.0
	_bubble.offset_left = MARGIN
	_bubble.offset_right = -MARGIN
	_bubble.offset_bottom = -MARGIN
	_bubble.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bubble)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 4)
	_bubble.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 6)
	column.add_child(head)
	head.add_child(PixelUI.icon("book", 16))
	_title = Label.new()
	_title.name = &"HintTitle"
	_title.add_theme_font_size_override(&"font_size", 16)
	_title.add_theme_color_override(&"font_color", Color("f5c65a"))
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_title)
	_skip_btn = _small_button(&"SkipButton", tr(&"tutSkip"))
	_skip_btn.pressed.connect(func():
		AudioManager.play_sfx(&"ui_click")
		tutorial_skipped.emit()
	)
	head.add_child(_skip_btn)
	_ok_btn = _small_button(&"OkButton", tr(&"hintOk"))
	_ok_btn.theme_type_variation = &"GoldButton"
	_ok_btn.pressed.connect(_on_ok)
	head.add_child(_ok_btn)

	_body = Label.new()
	_body.name = &"HintBody"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_size_override(&"font_size", 18)
	_body.add_theme_color_override(&"font_color", Color("ead6ac"))
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_child(_body)


func _small_button(button_name: StringName, text: String) -> Button:
	var b := Button.new()
	b.name = button_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", 15)
	b.custom_minimum_size = Vector2(0, 44)   # a comfortable touch target
	b.focus_mode = Control.FOCUS_NONE
	return b


## Starts over (a new run): no queue, no bubble.
func reset() -> void:
	_queue.clear()
	_hint = &""
	_shown = ""
	_pointer_target = {}
	if _bubble != null:
		_bubble.visible = false
		_pointer.visible = false


## Puts a first-time message in the queue (ignored when it was seen, or is already queued or on screen).
func enqueue(id: StringName) -> void:
	if SaveManager.hint_seen(id) or _queue.has(id) or _hint == id:
		return
	_queue.append(id)


func queued() -> Array[StringName]:
	return _queue


## The first-time message on screen, or &"".
func current_hint() -> StringName:
	return _hint


## True when the bubble is up.
func bubble_visible() -> bool:
	return _bubble != null and _bubble.visible


func bubble_text() -> String:
	return _body.text if _body != null else ""


func _on_ok() -> void:
	AudioManager.play_sfx(&"ui_click")
	if _hint != &"":
		_close_hint()
	else:
		tutorial_dismissed.emit()


func _close_hint() -> void:
	if _hint != &"":
		SaveManager.mark_hint_seen(_hint)
	_hint = &""
	_shown = ""


func _process(_delta: float) -> void:
	if _rs == null or _bubble == null:
		return
	var tutorial := TutorialGuide.is_visible(_rs)
	if _blocked.call():
		_bubble.visible = false
		_pointer.visible = false
		_shown = ""   # it pops in again when the scene is free
		return
	if tutorial:
		if _hint != &"":
			_queue.push_front(_hint)   # the tutorial goes first; the message waits its turn
			_hint = &""
		_show_tutorial()
		return
	if _hint != &"" and _rs.moves_count - _hint_move >= HINT_MOVES:
		_close_hint()
	if _hint == &"":
		while not _queue.is_empty() and SaveManager.hint_seen(_queue[0]):
			_queue.pop_front()
		if not _queue.is_empty():
			_hint = _queue.pop_front()
			_hint_move = _rs.moves_count
			_shown = ""
	if _hint != &"":
		_show_hint()
	else:
		_bubble.visible = false
		_pointer.visible = false
		_shown = ""


func _show_tutorial() -> void:
	var step := TutorialGuide.current(_rs)
	var key := "t%d" % _rs.tutorial_step
	if _shown != key:
		_shown = key
		_title.text = tr(&"tutTitle").format({"n": _rs.tutorial_step + 1, "total": TutorialGuide.count()})
		_body.text = tr(step.key).format(TutorialGuide.params(_rs))
		_skip_btn.visible = true
		_ok_btn.visible = int(step.moves) > 0
		_pop_in()
	_pointer_target = _tutorial_target.call()
	_follow_target()


func _show_hint() -> void:
	var key := "h%s" % _hint
	if _shown != key:
		_shown = key
		_title.text = tr(&"hintTitle")
		_body.text = tr(Hints.text_key(_hint)).format(Hints.params(_rs))
		_skip_btn.visible = false
		_ok_btn.visible = true
		_pop_in()
	_pointer_target = Hints.target(_hint)
	_follow_target()


## The bubble replaces the whole event log: its top edge is the log's, its height fixed, down to the screen margin.
func _fit_to_log() -> void:
	if not _log_rect.is_valid():
		return
	var log_rect: Rect2 = _log_rect.call()
	if log_rect.size == Vector2.ZERO:
		return
	_bubble.offset_top = log_rect.position.y - get_global_rect().end.y


func _pop_in() -> void:
	_fit_to_log()
	_bubble.visible = true
	if _bubble_tween != null and _bubble_tween.is_valid():
		_bubble_tween.kill()
	_bubble.modulate.a = 0.0
	_bubble_tween = _bubble.create_tween()
	_bubble_tween.tween_property(_bubble, "modulate:a", 1.0, 0.18)
	AudioManager.play_sfx(&"ui_click", 1.3)


## The frame sits on what the bubble talks about, and follows it if it moves (the HUD reflows, a tile slides).
func _follow_target() -> void:
	_bubble.visible = true
	_fit_to_log()
	var rect := Rect2()
	if not _pointer_target.is_empty():
		rect = _locate.call(_pointer_target)
	if rect.size == Vector2.ZERO:
		_pointer.visible = false
		return
	var zone: Variant = _pointer_target.get("zone", &"")
	var corners: bool = zone == &"poison_item" or zone == &"switch_items"
	var pad: Vector2 = Vector2(6, 3) if corners else Vector2(3, 3)
	_pointer.set_meta(&"corners", corners)
	_pointer.position = rect.position - global_position - pad
	_pointer.size = rect.size + pad * 2.0
	if not _pointer.visible:
		_pointer.visible = true
		_pointer.queue_redraw()
		if _pointer_tween != null and _pointer_tween.is_valid():
			_pointer_tween.kill()
		_pointer.modulate.a = 1.0
		_pointer_tween = _pointer.create_tween().set_loops()
		_pointer_tween.tween_property(_pointer, "modulate:a", 0.45, 0.45)
		_pointer_tween.tween_property(_pointer, "modulate:a", 1.0, 0.45)
	elif _pointer.size != _pointer.get_meta(&"drawn", Vector2.ZERO):
		_pointer.queue_redraw()


## A square frame in two layers (dark outline, gold line), like the rest of the pixel UI.
func _draw_pointer() -> void:
	var r := Rect2(Vector2.ZERO, _pointer.size)
	_pointer.set_meta(&"drawn", _pointer.size)
	if _pointer.get_meta(&"corners", false):
		_draw_corners(r)
		return
	_pointer.draw_rect(r, Color("100e13"), false, 3.0)
	_pointer.draw_rect(r.grow(-1.0), Color("f5c65a"), false, 2.0)
	# corner studs
	var s := 5.0
	for corner in [r.position, Vector2(r.end.x - s, r.position.y), Vector2(r.position.x, r.end.y - s), r.end - Vector2(s, s)]:
		_pointer.draw_rect(Rect2(corner, Vector2(s, s)), Color("f5c65a"))


## Four L-shaped corners (8 px arms, 2 px thick) with a 1 px dark outline: for the small switch targets,
## where a full frame would crowd the icons.
func _draw_corners(r: Rect2) -> void:
	var gold := Color("f5c65a")
	var dark := Color("100e13")
	var a := 8.0
	var t := 2.0
	var l := r.position.x
	var tp := r.position.y
	var rt := r.end.x
	var bt := r.end.y
	# Each corner: [corner point, horizontal direction, vertical direction].
	for c in [[Vector2(l, tp), 1.0, 1.0], [Vector2(rt, tp), -1.0, 1.0], [Vector2(l, bt), 1.0, -1.0], [Vector2(rt, bt), -1.0, -1.0]]:
		var p: Vector2 = c[0]
		var d := Vector2(c[1], c[2])
		# Dark L (10 long, 4 thick) shifted 1 px outward, then the gold L (8 long, 2 thick) on top.
		_pointer.draw_rect(_corner_rect(p - d, d, a + 2.0, t + 2.0), dark)
		_pointer.draw_rect(_corner_rect(p - d, d, t + 2.0, a + 2.0), dark)
		_pointer.draw_rect(_corner_rect(p, d, a, t), gold)
		_pointer.draw_rect(_corner_rect(p, d, t, a), gold)


## Rect of size (w, h) anchored at p, growing in the direction d (each axis +1 or -1).
func _corner_rect(p: Vector2, d: Vector2, w: float, h: float) -> Rect2:
	return Rect2(p.x if d.x > 0.0 else p.x - w, p.y if d.y > 0.0 else p.y - h, w, h)
