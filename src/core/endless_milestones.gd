class_name EndlessMilestones
extends RefCounted
## Endless milestones: records a run can reach. Each one gives its stars ONCE for the whole profile (they add to the
## stars total that opens shop items) and some also give a cosmetic skin (GoblinSkins). Pure data and checks: the
## game layer asks `reached(rs)` after every move and the profile (SaveManager.record_milestones) keeps the ones done.

const T_KILL := &"kill"
const T_HORDES := &"survive_hordes"
const T_RANK := &"reach_rank"
const T_SCORE := &"score"

## In the order the screen lists them (easiest first). `skin` is the id of the GoblinSkins entry the milestone gives.
const LIST: Array[Dictionary] = [
	{"id": &"kill_100", "type": T_KILL, "count": 100, "stars": 1, "skin": &""},
	{"id": &"hordes_10", "type": T_HORDES, "count": 10, "stars": 1, "skin": &""},
	{"id": &"rank_128", "type": T_RANK, "count": 128, "stars": 2, "skin": &"ember"},
	{"id": &"kill_300", "type": T_KILL, "count": 300, "stars": 2, "skin": &"frost"},
	{"id": &"hordes_20", "type": T_HORDES, "count": 20, "stars": 2, "skin": &"violet"},
	{"id": &"score_3000", "type": T_SCORE, "count": 3000, "stars": 2, "skin": &""},
	{"id": &"rank_256", "type": T_RANK, "count": 256, "stars": 3, "skin": &"royal"},
	{"id": &"hordes_30", "type": T_HORDES, "count": 30, "stars": 3, "skin": &"ashen"},
]


static func by_id(id: StringName) -> Dictionary:
	for m in LIST:
		if m.id == id:
			return m
	return {}


static func is_known(id: StringName) -> bool:
	return not by_id(id).is_empty()


## Translation key of the line that names a milestone ("Create a Goblin {n}", "Survive {n} hordes"...). It takes the
## parameter `{"n": m.count}`; the view translates and formats it (`MilestonesPanel.label`): the engine never translates.
static func label_key(m: Dictionary) -> StringName:
	match m.type:
		T_HORDES: return &"milestoneHordes"
		T_RANK: return &"obj_reach_rank"
		T_SCORE: return &"milestoneScore"
	return &"milestoneKill"


## The number a run has toward this milestone.
static func value_of(m: Dictionary, rs: RunState) -> int:
	match m.type:
		T_KILL: return rs.kills
		T_HORDES: return rs.hordes_survived()
		T_RANK: return rs.best_rank
		T_SCORE: return rs.score
	return 0


## Every milestone this run's numbers reach (including the ones the profile already has: it dedupes).
static func reached(rs: RunState) -> Array[StringName]:
	var out: Array[StringName] = []
	for m in LIST:
		if value_of(m, rs) >= int(m.count):
			out.append(m.id)
	return out


## Stars the milestones in `ids` are worth.
static func stars_of(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += int(by_id(StringName(id)).get("stars", 0))
	return total


## The skin a milestone gives, or &"".
static func skin_of(id: StringName) -> StringName:
	return StringName(by_id(id).get("skin", &""))


## Milestones that no one can lose: the data is checked by the tests.
static func validate() -> Array[String]:
	var errors: Array[String] = []
	var seen := {}
	for m in LIST:
		if seen.has(m.id):
			errors.append("duplicate milestone %s" % m.id)
		seen[m.id] = true
		if int(m.count) < 1 or int(m.stars) < 1:
			errors.append("milestone %s needs count and stars >= 1" % m.id)
		if m.skin != &"" and not GoblinSkins.is_known(m.skin):
			errors.append("milestone %s names an unknown skin" % m.id)
	for skin in GoblinSkins.ALL:
		if skin.milestone != &"" and skin_of(skin.milestone) != skin.id:
			errors.append("skin %s is not given by its milestone" % skin.id)
	return errors
