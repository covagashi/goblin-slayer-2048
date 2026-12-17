class_name BoardTile
extends RefCounted
## A single board cell occupant. Logic packet — NOT a node.

## BOSS never moves or merges (a wall on its cell); BLOCKED is a temporary wall the boss puts down.
## A boss tile keeps its boss number (the chapter, 1..6) in `value`.
enum Kind { GOBLIN, CHEST, SHOP, BOSS, BLOCKED }

var id: int = -1
var kind: Kind = Kind.GOBLIN
var value: int = 0
var hp: int = 1
var max_hp: int = 1
var poisoned: int = 0
var variant_file: String = ""   # cosmetic rare skin (filename in variants/)
var is_golden: bool = false     # ultra-rare: gold x10
var turns_left: int = 0         # chests/shops/blocked cells: moves before vanishing
var fake: bool = false          # chests: a boss trap, hurts the player when a goblin is pushed in
var toxic: bool = false         # goblins: poisoned by the boss, stings the player each move while poisoned
var ability: StringName = &""   # boss: its ability id (ChapterData.A_*). Its `turns_left` is the countdown to using it
var offers: Array[StringName] = []  # shops: item ids, rolled once when the shop appears

var row: int = 0
var col: int = 0


func duplicate_tile() -> BoardTile:
	var t := BoardTile.new()
	t.id = id
	t.kind = kind
	t.value = value
	t.hp = hp
	t.max_hp = max_hp
	t.poisoned = poisoned
	t.variant_file = variant_file
	t.is_golden = is_golden
	t.turns_left = turns_left
	t.fake = fake
	t.toxic = toxic
	t.ability = ability
	t.offers = offers.duplicate()
	t.row = row
	t.col = col
	return t


func is_goblin() -> bool:
	return kind == Kind.GOBLIN


func is_boss() -> bool:
	return kind == Kind.BOSS


## Immovable tiles: sliding tiles stop against them.
func is_wall() -> bool:
	return kind == Kind.BOSS or kind == Kind.BLOCKED


## What the Bomb can hit: goblins and the boss.
func is_bomb_target() -> bool:
	return kind == Kind.GOBLIN or kind == Kind.BOSS


func label() -> String:
	if is_golden:
		return "Golden Goblin(%d)" % value
	return "Goblin(%d)" % value
