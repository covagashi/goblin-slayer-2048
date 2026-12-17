extends Control
## Root: swaps Splash <-> Game with a fade. Applies safe-area margins.

var _current: Control
var _fade: ColorRect
var _content: Control

# Phones stay under ~0.58. iPad portrait viewports land around 0.65–0.75.
const _WIDE_ASPECT := 0.62
const _PHONE_SIZE := Vector2(393, 852)


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	_fit_desktop_window()
	# One floor for the whole window. Wide screens keep the phone column centered on it.
	add_child(PixelUI.backdrop())
	_content = Control.new()
	_content.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_content)
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.modulate.a = 0.0
	_fade.mouse_filter = MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(PRESET_FULL_RECT)
	_fade.z_index = 100

	TranslationServer.set_locale(String(SaveManager.language))
	AudioManager.apply_settings()
	_show_splash()

	# QA hook: godot -- auto_story → skip splash (used by tools/screenshot.sh)
	var qa := OS.get_cmdline_user_args()
	for a in qa:
		if String(a).begins_with("qa="):
			var runner := QaRunner.new()
			add_child(runner)
			runner.run.call_deferred(StringName(String(a).trim_prefix("qa=")), self)
	if qa.has(&"auto_story"):
		get_tree().create_timer(0.6).timeout.connect(func(): _on_mode_selected(&"story"))
	# QA hooks: open a panel over the splash for screenshot coverage
	if qa.has(&"shot_unlocks"):
		get_tree().create_timer(0.9).timeout.connect(func(): UnlocksPanel.new().open(_current))
	if qa.has(&"shot_milestones"):
		get_tree().create_timer(0.9).timeout.connect(func(): MilestonesPanel.new().open(_current))
	if qa.has(&"shot_leaderboard"):
		get_tree().create_timer(0.9).timeout.connect(func(): LeaderboardPanel.new().open(_current))
	if qa.has(&"shot_howto"):
		get_tree().create_timer(0.9).timeout.connect(func():
			var p := HowToPanel.new()
			p.open(_current)
			var sc := p.find_child("*ScrollContainer*", true, false) as ScrollContainer
			if sc:
				get_tree().create_timer(0.3).timeout.connect(func(): sc.scroll_vertical = 100000)
		)
	if qa.has(&"shot_lang_en"):
		get_tree().create_timer(1.0).timeout.connect(func():
			SaveManager.set_language(&"en")
			_show_splash()
		)
	if qa.has(&"shot_continue"):
		# fake mid-run snapshot so the splash offers ▶ Continuar
		SaveManager.saved_run = {
			"version": SaveManager.RUN_SAVE_VERSION, "mode": "story", "chapter": 1, "score": 120, "gold": 30, "elapsed": 95,
			"tiles": [
				{"kind": 0, "value": 4, "hp": 3, "max_hp": 3, "row": 0, "col": 0},
				{"kind": 0, "value": 2, "hp": 1, "max_hp": 1, "row": 1, "col": 1},
			],
		}
		get_tree().create_timer(0.5).timeout.connect(func(): _show_splash())
	if qa.has(&"auto_shot"):
		var dir := "/tmp/gs2048_shots"
		for a in qa:
			if String(a).begins_with("shot_dir="):
				dir = String(a).trim_prefix("shot_dir=")
		var t := 0.4
		var i := 0
		while t <= 12.0:
			i += 1
			var name := "%s/shot_%02d.png" % [dir, i]
			get_tree().create_timer(t).timeout.connect(func(): _save_shot(name))
			t += 1.5
	if qa.has(&"auto_quit"):
		get_tree().create_timer(12.6).timeout.connect(func(): AudioManager.stop_all())
		get_tree().create_timer(13.0).timeout.connect(func(): get_tree().quit())


func _find_btn(n: Node, prefix: String) -> Button:
	for c in n.get_children():
		if c is Button and (String(c.text).begins_with(prefix) or String(c.name) == prefix):
			return c
		var r := _find_btn(c, prefix)
		if r:
			return r
	return null


func _save_shot(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	if err != OK:
		push_error("shot failed: %s" % path)


func _fit_desktop_window() -> void:
	# Desktop preview only: show the 393x852 iPhone-16 viewport at up to 2x,
	# clamped so the window fits the screen. Mobile ignores this (fullscreen).
	if OS.has_feature(&"mobile") or OS.has_feature(&"web"):
		return
	var win := get_window()
	var screen := DisplayServer.screen_get_usable_rect(win.current_screen).size
	if screen.x <= 0 or screen.y <= 0:
		return
	var scale := minf(2.0, minf(screen.x * 0.9 / 393.0, screen.y * 0.9 / 852.0))
	win.size = Vector2i(int(393.0 * scale), int(852.0 * scale))
	win.move_to_center()


func _apply_safe_area() -> void:
	# Notch / dynamic island / gesture bar margins (mobile).
	var left := 0.0
	var top := 0.0
	var right := 0.0
	var bottom := 0.0
	if OS.has_feature(&"mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var win := DisplayServer.window_get_size()
		if win.x > 0 and win.y > 0 and safe.size != Vector2i.ZERO:
			# DisplayServer reports physical pixels; Control offsets use viewport units.
			var factor := get_viewport_rect().size / Vector2(win)
			left = maxf(safe.position.x, 0) * factor.x
			top = maxf(safe.position.y, 0) * factor.y
			right = maxf(win.x - safe.end.x, 0) * factor.x
			bottom = maxf(win.y - safe.end.y, 0) * factor.y
	# iPad portrait is much wider than the phone layout. Keep that column centered.
	var side := _wide_side_inset(get_viewport_rect().size)
	_content.offset_left = left + side
	_content.offset_top = top
	_content.offset_right = -(right + side)
	_content.offset_bottom = -bottom


func _apply_safe_area_rect(safe: Rect2i, win: Vector2i) -> void:
	if win.x <= 0 or win.y <= 0 or safe.size == Vector2i.ZERO:
		return
	# DisplayServer reports physical pixels; Control offsets use viewport units.
	var factor := get_viewport_rect().size / Vector2(win)
	_content.offset_left = maxf(safe.position.x, 0) * factor.x
	_content.offset_top = maxf(safe.position.y, 0) * factor.y
	_content.offset_right = -maxf(win.x - safe.end.x, 0) * factor.x
	_content.offset_bottom = -maxf(win.y - safe.end.y, 0) * factor.y


func _wide_side_inset(vp: Vector2) -> float:
	if vp.y <= 1.0 or vp.x / vp.y <= _WIDE_ASPECT:
		return 0.0
	var column := vp.y * _PHONE_SIZE.x / _PHONE_SIZE.y
	return maxf((vp.x - column) * 0.5, 0.0)


func _swap(next: Control) -> void:
	if _fade.get_parent() == null:
		add_child(_fade)
	var tw := _fade.create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.2)
	tw.tween_callback(func():
		if _current:
			_current.queue_free()
		_current = next
		next.set_anchors_preset(PRESET_FULL_RECT)
		_content.add_child(next)
	)
	tw.tween_property(_fade, "modulate:a", 0.0, 0.25)


func _show_splash() -> void:
	var s := SplashScreen.new()
	s.mode_selected.connect(_on_mode_selected)
	_swap(s)


func _show_chapters() -> void:
	var c := ChapterSelect.new()
	c.chapter_selected.connect(_start_chapter)
	c.tutorial_requested.connect(func(): _start_game(&"story", 1, true))
	c.back.connect(_show_splash)
	_swap(c)


## Starts chapter `n` (the chapter select only offers the open ones).
func _start_chapter(n: int) -> void:
	_start_game(&"story", n)


## `&"chapters"` opens the chapter select. `&"story"` is the chapterless run QA and the screenshot
## hooks use (no objective, no win); Story as players meet it is always a chapter.
func _on_mode_selected(mode: StringName) -> void:
	if mode == &"chapters":
		_show_chapters()
	else:
		_start_game(mode, 0)


func _start_game(mode: StringName, chapter: int, tutorial := false) -> void:
	var g := GameScene.new()
	g.menu_requested.connect(_show_splash)
	g.chapters_requested.connect(_show_chapters)
	g.chapter_requested.connect(_start_chapter)
	if mode == &"continue":
		g.start_continue()
	else:
		g.start(mode, chapter, tutorial)
	_swap(g)
