class_name Hints
extends RefCounted
## First-time messages: each rule that shows up after the tutorial (chest, shop, poison, Bomb, rope, the boss and
## each of its powers) is explained once, the first time it appears. Pure logic: which message an event or the run
## state calls for, where it points and what numbers its text carries. The scene queues them (one at a time, never
## during the boss notice) and the profile remembers which were shown (`SaveManager.hints_seen`).

const CHEST := &"chest"
const SHOP := &"shop"
const POISON := &"poison"
const TOGGLE := &"toggle"
const BOMB := &"bomb"
const ROPE := &"rope"
const BOSS := &"boss"
const ABILITY_FAKE_CHEST := &"ability_fake_chest"
const ABILITY_SUMMON := &"ability_summon"
const ABILITY_POISON := &"ability_poison"
const ABILITY_DOUBLE_HORDE := &"ability_double_horde"
const ABILITY_BLOCK := &"ability_block"

const ALL: Array[StringName] = [CHEST, SHOP, POISON, TOGGLE, BOMB, ROPE, BOSS,
	ABILITY_FAKE_CHEST, ABILITY_SUMMON, ABILITY_POISON, ABILITY_DOUBLE_HORDE, ABILITY_BLOCK]

## What a player who already knows the basics (an old profile) does not need explained again.
const KNOWN_BY_OLD_PROFILES: Array[StringName] = [CHEST, SHOP, POISON, ROPE]


static func text_key(id: StringName) -> StringName:
	return StringName("hint_%s" % id)


## The message an event calls for, or &"" for none.
static func from_event(e: Dictionary) -> StringName:
	match e.get("type"):
		&"spawn":
			var tile: BoardTile = e.get("tile")
			if tile == null:
				return &""
			if tile.kind == BoardTile.Kind.CHEST and not tile.fake:
				return CHEST
			if tile.kind == BoardTile.Kind.SHOP:
				return SHOP
		&"boss_spawn":
			return BOSS
		&"boss_ability":
			var id := StringName("ability_%s" % e.get("ability", ""))
			if ALL.has(id):
				return id
	return &""


## Messages the run state calls for: owning what needs explaining (the poison, the switch of the Poison and the Fire
## Scroll, the Bomb, the rope). TOGGLE is not in KNOWN_BY_OLD_PROFILES: the switch is new to everybody.
static func from_state(rs: RunState) -> Array[StringName]:
	var out: Array[StringName] = []
	if rs.purchased_items.has(&"poison"):
		out.append(POISON)
	if rs.purchased_items.has(&"poison") or rs.purchased_items.has(&"fireScroll"):
		out.append(TOGGLE)
	if rs.bomb_count > 0:
		out.append(BOMB)
	if rs.rope_count > 0:
		out.append(ROPE)
	return out


## What the pointer marks, same shape as `TutorialGuide.target` but for the ones that point at a tile or a HUD zone:
## {tile: &"chest" | &"fake_chest" | &"shop" | &"boss" | &"blocked" | &"toxic"} or {zone: &"bomb" | &"rope" | &"poison_item" | &"switch_items" | &"horde"}.
static func target(id: StringName) -> Dictionary:
	match id:
		CHEST: return {"tile": &"chest"}
		SHOP: return {"tile": &"shop"}
		BOMB: return {"zone": &"bomb"}
		ROPE: return {"zone": &"rope"}
		POISON: return {"zone": &"poison_item"}
		TOGGLE: return {"zone": &"switch_items"}
		ABILITY_FAKE_CHEST: return {"tile": &"fake_chest"}
		ABILITY_BLOCK: return {"tile": &"blocked"}
		ABILITY_DOUBLE_HORDE: return {"zone": &"horde"}
		ABILITY_POISON: return {"tile": &"toxic"}
	return {"tile": &"boss"}


## Numbers for the text: the damage of the fake chest, what the boss summons, how long a cell stays blocked.
static func params(rs: RunState) -> Dictionary:
	var boss: Dictionary = rs.chapter.boss if rs.chapter != null and rs.chapter.has_boss() else {}
	return {
		"damage": int(boss.get("fake_chest_damage", GameConfig.BOSS_FAKE_CHEST_DAMAGE)),
		"count": int(boss.get("summon_count", GameConfig.BOSS_SUMMON_COUNT)),
		"rank": int(boss.get("summon_rank", GameConfig.BOSS_SUMMON_RANK)),
		"turns": int(boss.get("block_turns", GameConfig.BOSS_BLOCK_TURNS)),
	}
