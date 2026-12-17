class_name ChapterText
extends RefCounted
## Words for chapter objectives: the HUD line with progress and the plain goal for the chapter select.
## One key per objective type (obj_<type> for the goal, objHud_<type> for progress).


## "Goblins slain: 3/10". Several parts are joined with " · ". Counts stop at the goal.
static func progress_line(rs: RunState) -> String:
	if rs.chapter == null:
		return ""
	var parts: Array[String] = []
	for o in rs.chapter.objectives:
		var cur := rs.objective_value(o)
		var shown := str(mini(cur, int(o.count)))
		if o.type == ChapterData.T_RANK:
			shown = str(cur) if cur > 0 else "-"
		parts.append(_tr(StringName("objHud_%s" % o.type)).format({"cur": shown, "n": o.count}))
	return " · ".join(parts)


## What the HUD shows once the objective is met: "Name: hp/max" of the boss, or the notice that it waits for a free
## cell. `hp` < 0 (unknown) shows the name alone.
static func boss_line(rs: RunState, hp := -1, max_hp := -1) -> String:
	if rs.chapter == null or not rs.chapter.has_boss():
		return ""
	if rs.boss_phase == RunState.BOSS_PENDING:
		return _tr(&"log_boss_pending")
	var boss_name := _tr(rs.chapter.boss_name_key())
	if hp < 0:
		return boss_name
	return "%s: %d/%d" % [boss_name, hp, max_hp]


## "Goblins slain: 10" (the goal alone, no progress).
static func goal_line(chapter: ChapterData) -> String:
	var parts: Array[String] = []
	for o in chapter.objectives:
		parts.append(_tr(StringName("obj_%s" % o.type)).format({"n": o.count}))
	return " · ".join(parts)


static func _tr(key: StringName) -> String:
	return TranslationServer.translate(key)
