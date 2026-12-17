class_name GoblinDB
extends RefCounted
## Static data tables — goblin stats, shop catalog, star unlocks.

const STATS := {
	2: {"hp": 1, "gold": 2, "damage": 1},
	4: {"hp": 2, "gold": 4, "damage": 1},
	8: {"hp": 4, "gold": 8, "damage": 2},
	16: {"hp": 8, "gold": 15, "damage": 2},
	32: {"hp": 15, "gold": 25, "damage": 3},
	64: {"hp": 25, "gold": 40, "damage": 3},
	128: {"hp": 40, "gold": 60, "damage": 4},
	256: {"hp": 60, "gold": 100, "damage": 4},
}

const MILESTONE_REWARDS := {32: 50, 128: 200}

const SHOP_ITEMS: Array[Dictionary] = [
	{"id": &"healthPotion", "cost": 60, "sprite": "item-health-potion.png", "unique": false},
	{"id": &"bomb", "cost": 50, "sprite": "item-bomb.png", "unique": false},  # one use per copy; took the Torch slot
	{"id": &"sword", "cost": 120, "sprite": "item-sword.png", "unique": true},
	{"id": &"shield", "cost": 150, "sprite": "item-shield.png", "unique": true},
	{"id": &"poison", "cost": 180, "sprite": "item-poison.png", "unique": true},
	{"id": &"rope", "cost": 200, "sprite": "item-rope.png", "unique": false},
	{"id": &"fireScroll", "cost": 250, "sprite": "item-fire-scroll.png", "unique": true},
]

## Items the player switches on and off from the HUD once bought (RunState.set_item_on). They get their own shop slot,
## so opening them never takes a place from the Bomb, the Shield or the basics.
const EFFECT_ITEMS: Array[StringName] = [&"poison", &"fireScroll"]

## Shop items available from the start (game bible: "De serie: Poción y Espada").
const DEFAULT_UNLOCKED_ITEMS: Array[StringName] = [&"healthPotion", &"sword"]

## Items that open with stars. Stars are earned, never spent: an item is open once the TOTAL of stars earned reaches
## its number (game bible, "Meta-progresión"). In the order they open.
const STAR_UNLOCKS: Array[Dictionary] = [
	{"id": &"shield", "stars": 2},
	{"id": &"bomb", "stars": 3},
	{"id": &"poison", "stars": 4},
	{"id": &"rope", "stars": 5},
	{"id": &"fireScroll", "stars": 7},
]

## The XP-bought unlocks of the old profile and the item each one opened. Used once, by the profile migration:
## who paid for an item keeps it even below its star number.
const LEGACY_UNLOCK_UPGRADES := {
	&"unlockSword": &"sword", &"unlockHealthPotion": &"healthPotion", &"unlockShield": &"shield", &"unlockBomb": &"bomb",
	&"unlockPoison": &"poison", &"unlockRope": &"rope", &"unlockFireScroll": &"fireScroll",
}

## Shop items that were retired, and what takes their place in old saved runs
## (shop offers). A retired item already bought in a saved run is just ignored.
const RETIRED_ITEMS := {&"torch": &"bomb"}


## Health, gold and horde damage of a goblin of this rank. The same in every mode: nothing scales a goblin's health.
static func goblin_stats(value: int) -> Dictionary:
	var base: Dictionary = STATS.get(value, {"hp": 1, "gold": 1, "damage": 1})
	return {"hp": base.hp, "max_hp": base.hp, "gold": base.gold, "damage": base.damage}


## Spawn odds by level, for the chapterless QA run only. Chapters and Endless have their own tables (data/).
static func spawn_config(level: int) -> Array[Dictionary]:
	if level >= 16:
		return [{"v": 2, "w": 0.30}, {"v": 4, "w": 0.30}, {"v": 8, "w": 0.25}, {"v": 16, "w": 0.10}, {"v": 32, "w": 0.05}]
	if level >= 11:
		return [{"v": 2, "w": 0.50}, {"v": 4, "w": 0.30}, {"v": 8, "w": 0.15}, {"v": 16, "w": 0.05}]
	if level >= 6:
		return [{"v": 2, "w": 0.70}, {"v": 4, "w": 0.25}, {"v": 8, "w": 0.05}]
	return [{"v": 2, "w": 0.85}, {"v": 4, "w": 0.15}]


static func roll_spawn_value(level: int, rng: RandomNumberGenerator) -> int:
	return roll_weighted(spawn_config(level), rng)


## Picks a rank from [{v, w}] by weight. Chapters pass their own table.
static func roll_weighted(cfg: Array, rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for item in cfg:
		total += item.w
	var roll := rng.randf() * total
	for item in cfg:
		if roll < item.w:
			return int(item.v)
		roll -= item.w
	return 2


## True for a shop item that exists now or one that old saves may still name.
static func is_known_item(id: StringName) -> bool:
	return not item_by_id(id).is_empty() or RETIRED_ITEMS.has(id)


## Old saved shops may offer a retired item: the replacement takes its slot.
static func migrate_offer(id: StringName) -> StringName:
	return StringName(RETIRED_ITEMS.get(id, id))


static func item_by_id(id: StringName) -> Dictionary:
	for it in SHOP_ITEMS:
		if it.id == id:
			return it
	return {}


## Stars the total must reach to open an item: 0 = open from the start, -1 = not a shop item.
static func unlock_stars(item_id: StringName) -> int:
	for entry in STAR_UNLOCKS:
		if entry.id == item_id:
			return int(entry.stars)
	return 0 if DEFAULT_UNLOCKED_ITEMS.has(item_id) else -1


## The items a profile with `total_stars` has open by its stars alone (the defaults are not listed).
static func unlocked_by_stars(total_stars: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for entry in STAR_UNLOCKS:
		if total_stars >= int(entry.stars):
			out.append(entry.id)
	return out


## The next item still closed: {id, missing} with the stars it needs on top of `total_stars`. {} when all are open.
static func next_star_unlock(total_stars: int, unlocked: Dictionary) -> Dictionary:
	for entry in STAR_UNLOCKS:
		if not unlocked.get(entry.id, false):
			return {"id": entry.id, "missing": maxi(1, int(entry.stars) - total_stars)}
	return {}


## `unlocked` is the set the game layer builds from the profile: {item id: true}. The defaults are always open.
static func is_item_unlocked(item_id: StringName, unlocked: Dictionary) -> bool:
	if DEFAULT_UNLOCKED_ITEMS.has(item_id):
		return true
	for entry in STAR_UNLOCKS:
		if entry.id == item_id:
			return bool(unlocked.get(item_id, false))
	return true


## Rolls the fixed offers of one shop (called once, when the shop appears).
## Base slots (SHOP_OFFER_COUNT): unlocked items that can still be bought come first; if fewer, locked ones fill in
## (visible, not buyable). At most SHOP_MAX_POTIONS potions per shop. Effect items (Poison, Fire Scroll) never use a
## base slot: when one is open and not owned, the shop gets one extra slot (SHOP_EFFECT_SLOTS) holding one of them.
static func roll_shop_offers(unlocked: Dictionary, purchased: Array, rng: RandomNumberGenerator) -> Array[StringName]:
	var available: Array[StringName] = []
	var locked: Array[StringName] = []
	var effects: Array[StringName] = []
	for item in SHOP_ITEMS:
		if item.unique and purchased.has(item.id):
			continue
		if is_item_unlocked(item.id, unlocked):
			if EFFECT_ITEMS.has(item.id):
				effects.append(item.id)
			else:
				available.append(item.id)
		else:
			locked.append(item.id)
	_shuffle(available, rng)
	_shuffle(locked, rng)
	_shuffle(effects, rng)
	# Pillar 4 ("you grow in options"): opening an item must never take the basics out of the shop. The Potion and
	# the Sword (while not bought) always get a slot; the other open items share the rest at random.
	for guaranteed in [&"sword", &"healthPotion"]:
		if available.has(guaranteed):
			available.erase(guaranteed)
			available.push_front(guaranteed)
	available.append_array(locked)
	var offers: Array[StringName] = []
	var potions := 0
	for id in available:
		if id == &"healthPotion":
			if potions >= GameConfig.SHOP_MAX_POTIONS:
				continue
			potions += 1
		offers.append(id)
		if offers.size() >= GameConfig.SHOP_OFFER_COUNT:
			break
	for i in mini(GameConfig.SHOP_EFFECT_SLOTS, effects.size()):
		offers.append(effects[i])
	return offers


static func _shuffle(arr: Array[StringName], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
