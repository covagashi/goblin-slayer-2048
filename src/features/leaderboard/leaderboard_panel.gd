class_name LeaderboardPanel
extends CanvasLayer
## Records: the Endless tables (Top 10 by score and Top 10 by hordes survived, local) and, only when it has entries,
## the classic one (the 10 fastest wins of the old Story, from before the chapters, read-only).

signal closed

var _scroll: ScrollContainer


func open(parent: Node) -> void:
	parent.add_child(self)
	_build()


func _build() -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(352, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 8)
	panel.add_child(vb)

	vb.add_child(PixelUI.heading(tr(&"leaderboardTitle"), "trophy", 20))

	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.name = &"RecordsScroll"
	PixelUI.style_scroll(scroll)
	var has_entries := not SaveManager.endless_scores.is_empty() or not SaveManager.endless_hordes.is_empty() or not SaveManager.classic_records.is_empty()
	# With nothing to list the panel shrinks to the height of its message instead of leaving a big empty frame.
	scroll.custom_minimum_size = Vector2(0, minf(500, get_viewport().get_visible_rect().size.y - 200) if has_entries else 84)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 6)
	scroll.add_child(list)
	vb.add_child(scroll)

	var has_endless := not SaveManager.endless_scores.is_empty() or not SaveManager.endless_hordes.is_empty()
	if has_endless:
		_section(list, &"EndlessScoreTitle", tr(&"endlessScoreTitle"), SaveManager.endless_scores, true)
		_section(list, &"EndlessHordesTitle", tr(&"endlessHordesTitle"), SaveManager.endless_hordes, false)
	else:
		var empty := Label.new()
		empty.name = &"EndlessEmpty"
		empty.text = tr(&"endlessRecordsEmpty")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 60
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(empty)

	# The classic table only exists for players who had records before the chapters: no entries, no section.
	if not SaveManager.classic_records.is_empty():
		var section := Label.new()
		section.name = &"ClassicTitle"
		section.text = tr(&"classicTitle")
		section.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		section.add_theme_font_size_override(&"font_size", 18)
		section.add_theme_color_override(&"font_color", Color("b0a898"))
		list.add_child(section)
		var desc := Label.new()
		desc.text = tr(&"leaderboardDesc")
		desc.theme_type_variation = &"MutedLabel"
		desc.add_theme_font_size_override(&"font_size", 14)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(desc)
		var i := 0
		for entry in SaveManager.classic_records:
			i += 1
			list.add_child(_classic_row(i, entry))
	PixelUI.pass_scroll_gestures(list)

	var close_btn := Button.new()
	close_btn.name = &"CloseButton"
	close_btn.text = tr(&"close")
	close_btn.custom_minimum_size.y = 44
	close_btn.pressed.connect(func(): closed.emit(); queue_free())
	vb.add_child(close_btn)

	add_child(ShopPanel.modal_wrap(panel))


## One Endless table: its title and up to 10 rows. `by_score` picks the headline number of each row.
func _section(list: VBoxContainer, node_name: StringName, title: String, entries: Array, by_score: bool) -> void:
	var section := Label.new()
	section.name = node_name
	section.text = title
	section.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	section.add_theme_font_size_override(&"font_size", 18)
	section.add_theme_color_override(&"font_color", Color("f5c65a"))
	list.add_child(section)
	if entries.is_empty():
		var empty := Label.new()
		empty.text = tr(&"endlessRecordsEmpty")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.theme_type_variation = &"MutedLabel"
		list.add_child(empty)
		return
	var i := 0
	for entry in entries:
		i += 1
		list.add_child(_endless_row(i, entry, by_score))


func _rank_cell(hb: HBoxContainer, rank: int) -> void:
	if rank <= 3:
		var cell := CenterContainer.new()
		cell.custom_minimum_size.x = 34
		cell.add_child(PixelUI.icon(["crown", "trophy", "star"][rank - 1], 24))
		hb.add_child(cell)
	else:
		var r := Label.new()
		r.text = "#%d" % rank
		r.custom_minimum_size.x = 34
		hb.add_child(r)


func _endless_row(rank: int, e: Dictionary, by_score: bool) -> Control:
	var row := PanelContainer.new()
	row.name = "EndlessRow_%d" % rank
	row.theme_type_variation = &"InsetPanel"
	var hb := HBoxContainer.new()
	row.add_child(hb)
	_rank_cell(hb, rank)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := Label.new()
	t.name = &"Line"
	t.text = tr(&"recordLineScore" if by_score else &"recordLineHordes").format({"score": int(e.get("score", 0)), "hordes": int(e.get("hordes", 0))})
	t.add_theme_font_size_override(&"font_size", 14)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(t)
	var d := Label.new()
	d.text = "%s · %s %d · Goblin %d" % [str(e.get("date", "")), tr(&"kills"), int(e.get("kills", 0)), int(e.get("rank", 0))]
	d.theme_type_variation = &"MutedLabel"
	d.add_theme_font_size_override(&"font_size", 13)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(d)
	hb.add_child(mid)
	return row


func _classic_row(rank: int, e: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.theme_type_variation = &"InsetPanel"
	var hb := HBoxContainer.new()
	row.add_child(hb)
	_rank_cell(hb, rank)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := Label.new()
	t.text = "%s  ·  %d" % [_fmt_time(int(e.get("time", 0))), int(e.get("score", 0))]
	t.add_theme_font_size_override(&"font_size", 14)
	mid.add_child(t)
	var d := Label.new()
	d.text = "%s · %s %d" % [str(e.get("date", "")), tr(&"kills"), int(e.get("kills", 0))]
	d.theme_type_variation = &"MutedLabel"
	d.add_theme_font_size_override(&"font_size", 14)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(d)
	hb.add_child(mid)
	return row


func _fmt_time(sec: int) -> String:
	return "%02d:%02d" % [sec / 60, sec % 60]
