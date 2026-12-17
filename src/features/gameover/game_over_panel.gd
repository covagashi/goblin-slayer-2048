class_name GameOverPanel
extends CanvasLayer
## Victory / defeat screen with run summary. A won chapter shows its three stars and which ones were earned.

signal restart
signal menu
signal next_chapter

const STAR_ON := Color("f5c65a")
const STAR_OFF := Color(0.55, 0.52, 0.5)


## `record` is what SaveManager.record_chapter_win returned for this win
## ({first_win, previous, best, total_stars, unlocked}). `endless` is the Endless run's extra: {milestones: [ids this
## run earned], places: {score_rank, hordes_rank}} (empty for a chapter run).
func open(rs: RunState, parent: Node, record: Dictionary = {}, endless: Dictionary = {}) -> void:
	var chapter := rs.chapter
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(330, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 10)
	panel.add_child(vb)

	var title_text := tr(&"victory") if rs.won else tr(&"gameOver")
	if rs.won and chapter != null:
		title_text = tr(&"chapterComplete").format({"n": chapter.id})
	var title := PixelUI.heading(title_text, "crown" if rs.won else "skull", 26,
		Color("f5c65a") if rs.won else Color("eb6650"))
	title.name = &"ResultTitle"
	vb.add_child(title)

	if chapter != null:
		var cname := Label.new()
		cname.text = tr(chapter.name_key())
		cname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cname.add_theme_font_size_override(&"font_size", 18)
		cname.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(cname)

	var reason := Label.new()
	reason.text = tr(rs.over_reason_key)
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason.theme_type_variation = &"MutedLabel"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(reason)

	if rs.won and chapter != null:
		vb.add_child(_stars_block(rs, chapter, record))
		var notice := _unlock_block(record)
		if notice != null:
			vb.add_child(notice)

	if not endless.is_empty():
		var places: Dictionary = endless.get("places", {})
		for entry in [["score_rank", &"recordNewScore"], ["hordes_rank", &"recordNewHordes"]]:
			var place := int(places.get(entry[0], 0))
			if place > 0:
				var rec := Label.new()
				rec.name = "Record_%s" % entry[0]
				rec.text = tr(entry[1]).format({"n": place})
				rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				rec.add_theme_color_override(&"font_color", STAR_ON)
				rec.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				vb.add_child(rec)
		var earned: Array = endless.get("milestones", [])
		if not earned.is_empty():
			vb.add_child(_milestones_block(earned))

	var stats := PanelContainer.new()
	stats.theme_type_variation = &"InsetPanel"
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override(&"separation", 6)
	stats.add_child(sv)
	var stitle := Label.new()
	stitle.text = tr(&"runSummary")
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stitle.add_theme_color_override(&"font_color", Color(0.72, 0.53, 0.04))
	sv.add_child(stitle)
	sv.add_child(_stat_row("trophy", tr(&"finalScore"), str(rs.score)))
	sv.add_child(_stat_row("sword", tr(&"goblinsSlain"), str(rs.kills)))
	sv.add_child(_stat_row("clock", tr(&"time"), _fmt_time(rs.elapsed_seconds())))
	if chapter != null or not endless.is_empty():
		sv.add_child(_stat_row("bolt", tr(&"movesPlayed"), str(rs.moves_count)))
	if not endless.is_empty():
		sv.add_child(_stat_row("skull", tr(&"hordesSurvived"), str(rs.hordes_survived())))
	vb.add_child(stats)

	var has_next := rs.won and chapter != null and chapter.id < GameConfig.CHAPTER_COUNT
	if has_next:
		var next := Button.new()
		next.name = &"NextChapterButton"
		next.theme_type_variation = &"GoldButton"
		next.text = tr(&"nextChapter")
		PixelUI.button_icon(next, "play")
		next.custom_minimum_size.y = 48
		next.pressed.connect(func(): next_chapter.emit(); queue_free())
		vb.add_child(next)

	var again := Button.new()
	again.name = &"RetryButton"
	if not has_next:
		again.theme_type_variation = &"GoldButton"
	if chapter != null:
		again.text = tr(&"replayChapter") if rs.won else tr(&"retryChapter")
	else:
		again.text = tr(&"slayAgain") if rs.won else tr(&"playAgain")
	again.custom_minimum_size.y = 48 if not has_next else 44
	again.pressed.connect(func(): restart.emit(); queue_free())
	vb.add_child(again)

	var back := Button.new()
	back.name = &"BackButton"
	back.text = tr(&"backToChapters") if chapter != null else tr(&"back_to_menu")
	back.custom_minimum_size.y = 44
	back.pressed.connect(func(): menu.emit(); queue_free())
	vb.add_child(back)

	parent.add_child(self)
	add_child(ShopPanel.modal_wrap(panel))


## The Endless milestones this run reached: one row each, with its stars and the skin it gave.
func _milestones_block(ids: Array) -> Control:
	var box := PanelContainer.new()
	box.name = &"MilestonesEarned"
	box.theme_type_variation = &"CardPanel"
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override(&"separation", 4)
	box.add_child(sv)
	sv.add_child(PixelUI.heading(tr(&"milestonesEarned"), "star", 16))
	for id in ids:
		var m := EndlessMilestones.by_id(StringName(id))
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		var l := Label.new()
		l.text = EndlessMilestones.label(m)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override(&"font_size", 14)
		row.add_child(l)
		var n := Label.new()
		n.text = "+%d" % int(m.stars)
		n.add_theme_font_size_override(&"font_size", 14)
		n.add_theme_color_override(&"font_color", STAR_ON)
		row.add_child(n)
		row.add_child(PixelUI.icon("star", 16))
		sv.add_child(row)
		if m.skin != &"":
			var skin := Label.new()
			skin.text = tr(&"milestoneSkinGain").format({"name": tr(GoblinSkins.text_key(m.skin))})
			skin.add_theme_font_size_override(&"font_size", 13)
			skin.add_theme_color_override(&"font_color", Color("8fd16a"))
			sv.add_child(skin)
	return box


## Three rows, one per star: lit when this run earned it.
func _stars_block(rs: RunState, chapter: ChapterData, record: Dictionary) -> Control:
	var box := PanelContainer.new()
	box.theme_type_variation = &"InsetPanel"
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override(&"separation", 4)
	box.add_child(sv)
	var earned := rs.chapter_stars()
	var big := HBoxContainer.new()
	big.name = &"StarsRow"
	big.alignment = BoxContainer.ALIGNMENT_CENTER
	big.add_theme_constant_override(&"separation", 8)
	for i in GameConfig.MAX_STARS:
		var star := PixelUI.icon("star" if i < earned else "star_empty", 40)
		big.add_child(star)
	sv.add_child(big)
	if bool(record.get("first_win", false)) or int(record.get("best", 0)) > int(record.get("previous", 0)):
		var best := Label.new()
		best.text = tr(&"starsNewBest")
		best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		best.add_theme_color_override(&"font_color", STAR_ON)
		sv.add_child(best)
	var conditions: Array[Dictionary] = [
		{"on": true, "text": tr(&"starWin")},
		{"on": rs.player_hp * 2 > rs.player_max_hp, "text": tr(&"starHealth")},
		{"on": rs.moves_count <= chapter.star_moves, "text": tr(&"starMoves").format({"n": chapter.star_moves})},
	]
	for c in conditions:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		row.add_child(PixelUI.icon("star" if c.on else "star_empty", 16))
		var l := Label.new()
		l.text = c.text
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override(&"font_size", 14)
		l.add_theme_color_override(&"font_color", STAR_ON if c.on else STAR_OFF)
		row.add_child(l)
		sv.add_child(row)
	return box


## The shop items this win opened ("new in the shop") or, when it opened none, how far the next one is.
func _unlock_block(record: Dictionary) -> Control:
	var opened: Array = record.get("unlocked", [])
	if opened.is_empty():
		var next := GoblinDB.next_star_unlock(int(record.get("total_stars", 0)), SaveManager.unlocked_items())
		if next.is_empty() or not record.has("total_stars"):
			return null
		var hint := Label.new()
		hint.name = &"NextUnlock"
		hint.text = tr(&"unlockNext").format({"item": tr(StringName(String(next.id) + "_name")), "n": next.missing})
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.theme_type_variation = &"MutedLabel"
		hint.add_theme_font_size_override(&"font_size", 14)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return hint
	var box := PanelContainer.new()
	box.name = &"UnlockNotice"
	box.theme_type_variation = &"CardPanel"
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override(&"separation", 6)
	box.add_child(sv)
	sv.add_child(PixelUI.heading(tr(&"unlockNewTitle"), "star", 18))
	for id in opened:
		var item := GoblinDB.item_by_id(StringName(id))
		if item.is_empty():
			continue
		var row := HBoxContainer.new()
		row.name = "Unlocked_%s" % id
		row.add_theme_constant_override(&"separation", 10)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.texture = load("res://assets/sprites/items/" + String(item.sprite))
		row.add_child(icon)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_l := Label.new()
		name_l.text = tr(StringName(String(id) + "_name"))
		name_l.add_theme_font_size_override(&"font_size", 15)
		name_l.add_theme_color_override(&"font_color", STAR_ON)
		info.add_child(name_l)
		var desc_l := Label.new()
		desc_l.text = tr(StringName(String(id) + "_desc"))
		desc_l.theme_type_variation = &"MutedLabel"
		desc_l.add_theme_font_size_override(&"font_size", 13)
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc_l)
		row.add_child(info)
		sv.add_child(row)
	return box


func _stat_row(icon: String, label: String, value: String) -> Control:
	var hb := HBoxContainer.new()
	var i := PixelUI.icon(icon, 16)
	hb.add_child(i)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", 14)
	hb.add_child(l)
	var v := Label.new()
	v.text = value
	v.add_theme_font_size_override(&"font_size", 14)
	v.add_theme_color_override(&"font_color", Color(0.72, 0.53, 0.04))
	hb.add_child(v)
	return hb


func _fmt_time(sec: int) -> String:
	return "%02d:%02d" % [sec / 60, sec % 60]
