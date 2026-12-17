class_name GoblinSkins
extends RefCounted
## Cosmetic goblin skins. A skin is a palette swap of the rank sprites (one hue, saturation and brightness through
## src/fx/skin_swap.gdshader), so it needs no new art. Golden goblins and the costume variants keep their own look.
## The default skin is always open; every other one is given by an Endless milestone (EndlessMilestones).
##
## ART HOOK: a skin may later carry real sprites. When `sprite_dir` is not empty the board loads
## `<sprite_dir>/goblin-<rank>.png` (and the idle sheets from the same folder) instead of the palette swap. No
## skin sets it yet: the art director designs those sprites (see docs/reglas.md, "Pieles").

const DEFAULT := &"classic"

## hue: the hue the green skin of the goblin moves to, 0..1 on the colour wheel (-1 keeps it); sat and val multiply
## its saturation and brightness. Hoods, helmets, crowns and eyes are not touched (see skin_swap.gdshader).
const ALL: Array[Dictionary] = [
	{"id": &"classic", "milestone": &"", "hue": -1.0, "sat": 1.0, "val": 1.0, "swatch": Color("6fae4a"), "sprite_dir": ""},
	{"id": &"ember", "milestone": &"rank_128", "hue": 0.075, "sat": 1.0, "val": 0.95, "swatch": Color("bf7454"), "sprite_dir": ""},
	{"id": &"frost", "milestone": &"kill_300", "hue": 0.58, "sat": 0.45, "val": 1.25, "swatch": Color("bce6fb"), "sprite_dir": ""},
	{"id": &"violet", "milestone": &"hordes_20", "hue": 0.80, "sat": 0.8, "val": 1.15, "swatch": Color("c37fe7"), "sprite_dir": ""},
	{"id": &"royal", "milestone": &"rank_256", "hue": 0.65, "sat": 0.8, "val": 1.0, "swatch": Color("6f85c9"), "sprite_dir": ""},
	{"id": &"ashen", "milestone": &"hordes_30", "hue": -1.0, "sat": 0.1, "val": 1.0, "swatch": Color("a8a8b0"), "sprite_dir": ""},
]

static func by_id(id: StringName) -> Dictionary:
	for s in ALL:
		if s.id == id:
			return s
	return {}


static func is_known(id: StringName) -> bool:
	return not by_id(id).is_empty()


static func text_key(id: StringName) -> StringName:
	return StringName("skin_%s" % id)


## True when the skin is open for a profile with these milestones done ({id: true}).
static func is_open(id: StringName, milestones_done: Dictionary) -> bool:
	var s := by_id(id)
	if s.is_empty():
		return false
	return s.milestone == &"" or milestones_done.has(String(s.milestone))


static func open_ids(milestones_done: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for s in ALL:
		if is_open(s.id, milestones_done):
			out.append(s.id)
	return out
