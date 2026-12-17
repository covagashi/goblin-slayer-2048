class_name MilestonesPanel
extends CanvasLayer
## Endless milestones and goblin skins: what each milestone asks for and gives, which are done, and the skins the
## player can dress the goblins with (one tap chooses it; the choice is saved in the profile).

signal closed

const PREVIEW := "res://assets/sprites/goblins/goblin-2.png"

var _scroll: ScrollContainer
var _skin_cards: Dictionary = {}   # skin id -> its card (the chosen one is marked)


## "Create a Goblin 128", "Survive 20 hordes"...: the one line that names a milestone (the screens and the notice use it).
static func label(m: Dictionary) -> String:
	return TranslationServer.translate(EndlessMilestones.label_key(m)).format({"n": int(m.count)})


func open(parent: Node) -> void:
	parent.add_child(self)
	_build()


func _build() -> void:
	var done := SaveManager.milestones_done
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(352, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 8)
	panel.add_child(vb)

	vb.add_child(PixelUI.heading(tr(&"milestonesTitle"), "star", 20))

	var summary := Label.new()
	summary.name = &"MilestonesSummary"
	summary.text = tr(&"milestonesSummary").format({
		"done": done.size(), "total": EndlessMilestones.LIST.size(), "stars": SaveManager.milestone_star_total()})
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_theme_font_size_override(&"font_size", 15)
	summary.add_theme_color_override(&"font_color", Color("f5c65a"))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(summary)

	var sub := Label.new()
	sub.text = tr(&"milestonesDesc")
	sub.theme_type_variation = &"MutedLabel"
	sub.add_theme_font_size_override(&"font_size", 13)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)

	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.name = &"MilestonesScroll"
	PixelUI.style_scroll(scroll)
	scroll.custom_minimum_size = Vector2(0, minf(470, get_viewport().get_visible_rect().size.y - 260))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 6)
	scroll.add_child(list)
	vb.add_child(scroll)

	for m in EndlessMilestones.LIST:
		list.add_child(_milestone_row(m, done.has(String(m.id))))

	list.add_child(HSeparator.new())
	var skins_title := Label.new()
	skins_title.name = &"SkinsTitle"
	skins_title.text = tr(&"skinsTitle")
	skins_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skins_title.add_theme_font_size_override(&"font_size", 18)
	skins_title.add_theme_color_override(&"font_color", Color("f5c65a"))
	list.add_child(skins_title)
	var skins_desc := Label.new()
	skins_desc.text = tr(&"skinsDesc")
	skins_desc.theme_type_variation = &"MutedLabel"
	skins_desc.add_theme_font_size_override(&"font_size", 13)
	skins_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skins_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(skins_desc)
	var grid := GridContainer.new()
	grid.name = &"SkinGrid"
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for skin in GoblinSkins.ALL:
		var card := _skin_card(skin, GoblinSkins.is_open(skin.id, done))
		_skin_cards[skin.id] = card
		grid.add_child(card)
	_mark_selected()
	PixelUI.pass_scroll_gestures(list)

	var close_btn := Button.new()
	close_btn.name = &"CloseButton"
	close_btn.text = tr(&"close")
	close_btn.custom_minimum_size.y = 44
	close_btn.pressed.connect(func(): closed.emit(); queue_free())
	vb.add_child(close_btn)

	add_child(ShopPanel.modal_wrap(panel))


func _milestone_row(m: Dictionary, is_done: bool) -> Control:
	var row := PanelContainer.new()
	row.name = "Milestone_%s" % m.id
	row.theme_type_variation = &"InsetPanel"
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 8)
	row.add_child(hb)
	var mark := PixelUI.icon("star" if is_done else "star_empty", 24)
	mark.name = &"Mark"
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(mark)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := Label.new()
	name_l.name = &"Name"
	name_l.text = MilestonesPanel.label(m)
	name_l.add_theme_font_size_override(&"font_size", 15)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not is_done:
		name_l.add_theme_color_override(&"font_color", Color("c8c0b0"))
	info.add_child(name_l)
	if m.skin != &"":
		var skin_l := Label.new()
		skin_l.name = &"SkinReward"
		skin_l.text = tr(&"milestoneSkinGain").format({"name": tr(GoblinSkins.text_key(m.skin))})
		skin_l.theme_type_variation = &"MutedLabel"
		skin_l.add_theme_font_size_override(&"font_size", 13)
		skin_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(skin_l)
	if is_done:
		var done_l := Label.new()
		done_l.name = &"DoneLabel"
		done_l.text = tr(&"milestoneDone")
		done_l.add_theme_font_size_override(&"font_size", 13)
		done_l.add_theme_color_override(&"font_color", Color("8fd16a"))
		info.add_child(done_l)
	hb.add_child(info)
	var reward := HBoxContainer.new()
	reward.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reward.add_theme_constant_override(&"separation", 3)
	var stars_l := Label.new()
	stars_l.name = &"Stars"
	stars_l.text = "+%d" % int(m.stars)
	stars_l.add_theme_font_size_override(&"font_size", 16)
	stars_l.add_theme_color_override(&"font_color", Color("f5c65a") if is_done else Color("8a8480"))
	reward.add_child(stars_l)
	var star_icon := PixelUI.icon("star", 16)
	star_icon.modulate = Color.WHITE if is_done else Color(1, 1, 1, 0.4)
	reward.add_child(star_icon)
	hb.add_child(reward)
	return row


func _skin_card(skin: Dictionary, is_open: bool) -> Control:
	var card := Button.new()
	card.name = "Skin_%s" % skin.id
	card.custom_minimum_size = Vector2(104, 112)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.disabled = not is_open
	card.focus_mode = Control.FOCUS_NONE
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override(&"separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(56, 56)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.texture = load(PREVIEW)
	preview.material = Fx.skin_material(skin.id)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not is_open:
		preview.modulate = Color(0.4, 0.4, 0.45)
	vb.add_child(preview)
	var name_l := Label.new()
	name_l.text = tr(GoblinSkins.text_key(skin.id))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_size_override(&"font_size", 14)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_l)
	var state := Label.new()
	state.name = &"State"
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state.add_theme_font_size_override(&"font_size", 12)
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state.text = "" if is_open else tr(&"skinLocked")
	state.add_theme_color_override(&"font_color", Color("8a8480"))
	vb.add_child(state)
	card.pressed.connect(func():
		if SaveManager.select_skin(skin.id):
			AudioManager.play_sfx(&"ui_click")
			_mark_selected())
	PixelUI.pass_scroll_gestures(card)
	return card


## The chosen skin says "In use"; the others of the open ones say nothing.
func _mark_selected() -> void:
	for id in _skin_cards:
		var card: Button = _skin_cards[id]
		var state: Label = card.find_child("State", true, false)
		var chosen: bool = id == SaveManager.selected_skin
		card.theme_type_variation = &"GoldButton" if chosen else &""
		if GoblinSkins.is_open(id, SaveManager.milestones_done):
			state.text = tr(&"skinInUse") if chosen else ""
			state.add_theme_color_override(&"font_color", Color("8fd16a"))
