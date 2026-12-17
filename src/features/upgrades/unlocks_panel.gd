class_name UnlocksPanel
extends CanvasLayer
## Shop unlocks: every item with its star number and whether it is open. Stars are earned, never spent: the total
## of stars won in the chapters opens each item when it reaches the item's number.

signal closed

const ITEM_DIR := "res://assets/sprites/items/"

var _scroll: ScrollContainer


func open(parent: Node) -> void:
	parent.add_child(self)
	_build()


## The items in the order the screen lists them: the ones that ship open, then by star number.
static func listing() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in GoblinDB.DEFAULT_UNLOCKED_ITEMS:
		out.append({"id": id, "stars": 0})
	for entry in GoblinDB.STAR_UNLOCKS:
		out.append({"id": entry.id, "stars": int(entry.stars)})
	return out


func _build() -> void:
	var total := SaveManager.total_stars()
	var unlocked := SaveManager.unlocked_items()
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(352, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 8)
	panel.add_child(vb)

	vb.add_child(PixelUI.heading(tr(&"unlocksTitle"), "star", 22))

	var stars_row := HBoxContainer.new()
	stars_row.name = &"UnlocksStars"
	stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stars_row.add_theme_constant_override(&"separation", 6)
	stars_row.add_child(PixelUI.icon("star", 20))
	var stars_label := Label.new()
	stars_label.text = tr(&"unlocksStars").format({"n": total})
	stars_label.add_theme_font_size_override(&"font_size", 18)
	stars_label.add_theme_color_override(&"font_color", Color("f5c65a"))
	stars_row.add_child(stars_label)
	vb.add_child(stars_row)

	var sub := Label.new()
	sub.text = tr(&"unlocksDesc")
	sub.theme_type_variation = &"MutedLabel"
	sub.add_theme_font_size_override(&"font_size", 14)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub)

	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.name = &"UnlocksScroll"
	PixelUI.style_scroll(scroll)
	scroll.custom_minimum_size = Vector2(0, minf(430, get_viewport().get_visible_rect().size.y - 280))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 6)
	scroll.add_child(list)
	vb.add_child(scroll)
	for entry in listing():
		list.add_child(_row(entry, total, unlocked.has(entry.id) or entry.stars == 0))

	var close_btn := Button.new()
	close_btn.name = &"CloseButton"
	close_btn.text = tr(&"close")
	close_btn.custom_minimum_size.y = 44
	close_btn.pressed.connect(func(): closed.emit(); queue_free())
	vb.add_child(close_btn)

	add_child(ShopPanel.modal_wrap(panel))


func _row(entry: Dictionary, total: int, is_open: bool) -> Control:
	var id: StringName = entry.id
	var needed: int = entry.stars
	var item := GoblinDB.item_by_id(id)
	var row := PanelContainer.new()
	row.name = "UnlockRow_%s" % id
	row.theme_type_variation = &"InsetPanel"
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 10)
	row.add_child(hb)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = load(ITEM_DIR + String(item.sprite))
	icon.modulate = Color.WHITE if is_open else Color(0.45, 0.45, 0.5)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := Label.new()
	name_l.text = tr(StringName(String(id) + "_name"))
	name_l.add_theme_font_size_override(&"font_size", 15)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_l)
	var desc_l := Label.new()
	desc_l.text = tr(StringName(String(id) + "_desc"))
	desc_l.theme_type_variation = &"MutedLabel"
	desc_l.add_theme_font_size_override(&"font_size", 14)
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(desc_l)
	var need_l := Label.new()
	if needed == 0:
		need_l.text = tr(&"unlockDefault")
	elif is_open and total < needed:
		need_l.text = tr(&"unlockKept")   # kept from the old profile: open although the stars do not reach it yet
	else:
		need_l.text = tr(&"unlockAtStars").format({"n": needed})
	need_l.theme_type_variation = &"MutedLabel"
	need_l.add_theme_font_size_override(&"font_size", 13)
	need_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(need_l)
	hb.add_child(info)

	var state := HBoxContainer.new()
	state.name = &"State"
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	state.alignment = BoxContainer.ALIGNMENT_END
	state.add_theme_constant_override(&"separation", 4)
	var state_l := Label.new()
	state_l.add_theme_font_size_override(&"font_size", 14)
	state_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if is_open:
		state_l.text = tr(&"unlockOpen")
		state_l.add_theme_color_override(&"font_color", Color("8fd16a"))
		state.add_child(state_l)
	else:
		state.add_child(PixelUI.icon("lock", 16))
		state_l.text = tr(&"unlockMissing").format({"n": needed - total})
		state_l.add_theme_color_override(&"font_color", Color("f5c65a"))
		state.add_child(state_l)
		state.add_child(PixelUI.icon("star", 16))
	hb.add_child(state)
	PixelUI.pass_scroll_gestures(row)
	return row
