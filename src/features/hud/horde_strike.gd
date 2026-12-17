class_name HordeStrike
extends Control
## The horde hit, drawn: a line from every living goblin to the health bar, each with its
## damage, then the total on the bar. Everything is a function of `t`, so QA can freeze it
## halfway with seek(). Pixel look: square dashes with a dark outline, no anti-aliasing.

const TRAVEL := 0.4     # lines grow from the goblins to the bar
const HOLD := 0.7       # damage numbers stay, lines fade
const DURATION := TRAVEL + HOLD
const STEP := 6.0
const INK := Color(0.06, 0.05, 0.07, 0.95)
const LINE := Color("d64d3a")
const LINE_LIT := Color("f07856")
const HEAD := Color("fff1c9")
const DAMAGE := Color("eb6650")
const SUM_OLD := Color("b0a898")
const GOBLIN_NUM := Color("ff7359")
const BLOCKED := Color("6cc3ce")

var t := 0.0
var paused := false
var on_hit: Callable = Callable()   # called once when the lines reach the bar

var _starts: Array[Vector2] = []
var _ends: Array[Vector2] = []
var _damages: Array[int] = []
var _target := Vector2.ZERO
var _total := 0
var _sum := 0
var _blocked := false
var _hit_fired := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	z_index = 100


## `total` is what you take; `sum` what the goblins add up to before the cap (shown struck out
## when larger). `starts` (one per goblin), `ends` (where each line lands on the bar) and `target` (where the
## total shows) are in this control's own coordinates.
func play(starts: Array[Vector2], ends: Array[Vector2], damages: Array[int], target: Vector2, total: int, sum: int, blocked := false) -> void:
	_starts = starts
	_ends = ends
	_damages = damages
	_target = target
	_total = total
	_sum = sum
	_blocked = blocked
	t = 0.0
	_hit_fired = false
	set_process(true)
	queue_redraw()


## Freezes the animation at `time` seconds (QA captures). Passing TRAVEL fires the landing once.
func seek(time: float) -> void:
	paused = true
	t = time
	if not _hit_fired and t >= TRAVEL:
		_hit_fired = true
		if on_hit.is_valid():
			on_hit.call()
	queue_redraw()


func _process(delta: float) -> void:
	if paused:
		return
	t += delta
	if not _hit_fired and t >= TRAVEL:
		_hit_fired = true
		if on_hit.is_valid():
			on_hit.call()
	if t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _starts.is_empty():
		return
	var k := clampf(t / TRAVEL, 0.0, 1.0)
	var grow := 1.0 - (1.0 - k) * (1.0 - k)
	var line_alpha := 1.0 - clampf((t - TRAVEL - 0.1) / (HOLD - 0.1), 0.0, 1.0)
	var heads: Array[Vector2] = []
	# Outline pass first so the dashes of overlapping lines do not cut each other.
	for pass_index in 2:
		for i in _starts.size():
			var s := _starts[i]
			var head := s.lerp(_ends[i], grow)
			var dist := s.distance_to(head)
			var dir := (head - s).normalized() if dist > 0.5 else Vector2.ZERO
			var n := int(dist / STEP)
			for j in n + 1:
				var p := (s + dir * (float(j) * STEP)).round()
				if pass_index == 0:
					draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(INK, INK.a * line_alpha))
				else:
					var c := LINE_LIT if j % 3 == 0 else LINE
					draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(c, line_alpha))
			if pass_index == 0:
				heads.append(head.round())
	for h in heads:
		if k < 1.0:
			draw_rect(Rect2(h - Vector2(5, 5), Vector2(10, 10)), Color(INK, line_alpha))
			draw_rect(Rect2(h - Vector2(3, 3), Vector2(6, 6)), Color(HEAD, line_alpha))
	# Damage of each goblin, over its face.
	var font := get_theme_default_font()
	for i in _starts.size():
		var rise := minf(t / 0.35, 1.0) * 8.0
		var a := 1.0 - clampf((t - 0.7) / 0.4, 0.0, 1.0)
		_text("-%d" % _damages[i], _starts[i] + Vector2(0, 2.0 - rise), 20, Color(GOBLIN_NUM, a), a, font)
	# The total lands on the health bar once the lines arrive; a capped hit shows the struck sum beside it.
	if t >= TRAVEL:
		var u := (t - TRAVEL) / (DURATION - TRAVEL)
		var ta := 1.0 - clampf((u - 0.6) / 0.4, 0.0, 1.0)
		var y := -18.0 - u * 14.0
		if _blocked:
			_text("0", _target + Vector2(0, y), 34, Color(BLOCKED, ta), ta, font)
		elif _sum > _total:
			var sum_text := "-%d" % _sum
			var sum_center := _target + Vector2(-38.0, y)
			_text(sum_text, sum_center, 22, Color(SUM_OLD, ta), ta, font)
			var w := font.get_string_size(sum_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			var line_y := roundf(sum_center.y - 22 * 0.3)
			draw_rect(Rect2(roundf(sum_center.x - w / 2.0) - 2.0, line_y, w + 4.0, 2.0), Color(DAMAGE, ta))
			_text("-%d" % _total, _target + Vector2(14.0, y), 34, Color(DAMAGE, ta), ta, font)
		else:
			_text("-%d" % _total, _target + Vector2(0, y), 34, Color(DAMAGE, ta), ta, font)


func _text(text: String, center: Vector2, size: int, color: Color, alpha: float, font: Font) -> void:
	if alpha <= 0.01:
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := (center - Vector2(w / 2.0, 0.0)).round()
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color(0, 0, 0, 0.95 * alpha))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
