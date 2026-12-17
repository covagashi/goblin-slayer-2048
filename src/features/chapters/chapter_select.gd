class_name ChapterSelect
extends Control
## The six chapters: each opens when the one before is won, and shows its best stars.

signal chapter_selected(chapter: int)
signal tutorial_requested   # play chapter 1 again with its tutorial
signal back


func _ready() -> void:
	_build()
	AudioManager.play_music(&"menu")


func _build() -> void:
	var outer := MarginContainer.new()
	outer.set_anchors_preset(PRESET_FULL_RECT)
	outer.add_theme_constant_override(&"margin_left", 16)
	outer.add_theme_constant_override(&"margin_right", 16)
	outer.add_theme_constant_override(&"margin_top", 16)
	outer.add_theme_constant_override(&"margin_bottom", 12)
	add_child(outer)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 10)
	outer.add_child(vb)

	vb.add_child(PixelUI.heading(tr(&"chapters"), "sword", 26, Color("eb6650")))
	var total := SaveManager.total_stars()
	var total_label := Label.new()
	total_label.name = &"StarsTotal"
	total_label.text = tr(&"starsTotal").format({"n": total, "max": GameConfig.CHAPTER_COUNT * GameConfig.MAX_STARS})
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total_label.theme_type_variation = &"MutedLabel"
	vb.add_child(total_label)

	var scroll := ScrollContainer.new()
	scroll.name = &"ChapterScroll"
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	PixelUI.style_scroll(scroll)
	vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 8)
	scroll.add_child(list)
	for n in range(1, GameConfig.CHAPTER_COUNT + 1):
		var chapter := ChapterData.load_chapter(n)
		if chapter != null:
			list.add_child(_card(chapter))
	PixelUI.pass_scroll_gestures(list)

	var repeat_btn := Button.new()
	repeat_btn.name = &"RepeatTutorialButton"
	repeat_btn.text = tr(&"tutRepeat")
	PixelUI.button_icon(repeat_btn, "book")
	repeat_btn.custom_minimum_size.y = 44
	repeat_btn.pressed.connect(func(): AudioManager.play_sfx(&"ui_click"); tutorial_requested.emit())
	vb.add_child(repeat_btn)

	var back_btn := Button.new()
	back_btn.name = &"BackButton"
	back_btn.text = tr(&"back_to_menu")
	back_btn.custom_minimum_size.y = 48
	back_btn.pressed.connect(func(): AudioManager.play_sfx(&"ui_click"); back.emit())
	vb.add_child(back_btn)


func _card(chapter: ChapterData) -> Control:
	var open := SaveManager.chapter_unlocked(chapter.id)
	var stars := SaveManager.chapter_best_stars(chapter.id)
	var card := PanelContainer.new()
	card.name = "Chapter%d" % chapter.id
	card.theme_type_variation = &"CardPanel" if open else &"InsetPanel"
	card.custom_minimum_size.y = 84
	card.size_flags_horizontal = SIZE_EXPAND_FILL

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 10)
	card.add_child(hb)

	# Badge: the chapter number, or a lock.
	var badge := CenterContainer.new()
	badge.custom_minimum_size = Vector2(40, 0)
	if open:
		var num := Label.new()
		num.text = str(chapter.id)
		num.add_theme_font_size_override(&"font_size", 34)
		num.add_theme_color_override(&"font_color", Color("f5c65a") if stars > 0 else Color("eb6650"))
		badge.add_child(num)
	else:
		var lock := PixelUI.icon("lock", 32)
		lock.name = &"LockIcon"
		badge.add_child(lock)
	hb.add_child(badge)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override(&"separation", 2)
	var name_l := Label.new()
	name_l.text = tr(chapter.name_key())
	name_l.add_theme_font_size_override(&"font_size", 19)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not open:
		name_l.add_theme_color_override(&"font_color", Color("8a8480"))
	info.add_child(name_l)
	var detail := Label.new()
	detail.theme_type_variation = &"MutedLabel"
	detail.add_theme_font_size_override(&"font_size", 14)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.text = ChapterText.goal_line(chapter) if open else tr(&"chapterLocked").format({"n": chapter.id - 1})
	info.add_child(detail)
	hb.add_child(info)

	var star_row := HBoxContainer.new()
	star_row.name = &"Stars"
	star_row.add_theme_constant_override(&"separation", 2)
	star_row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in GameConfig.MAX_STARS:
		star_row.add_child(PixelUI.icon("star" if i < stars else "star_empty", 20))
	var star_box := CenterContainer.new()
	star_box.add_child(star_row)
	hb.add_child(star_box)

	# A flat button over the whole card does the tapping and the press feedback.
	var tap := Button.new()
	tap.name = &"Play"
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.disabled = not open
	tap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if open else Control.CURSOR_ARROW
	tap.button_down.connect(func(): card.modulate = Color(0.8, 0.8, 0.8))
	tap.button_up.connect(func(): card.modulate = Color.WHITE)
	tap.pressed.connect(func():
		AudioManager.play_sfx(&"ui_click")
		chapter_selected.emit(chapter.id)
	)
	card.add_child(tap)
	for c in [badge, info, star_box, name_l, detail, star_row]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in star_row.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card
