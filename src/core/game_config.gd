class_name GameConfig
extends RefCounted
## Balance constants — single source of truth, ported 1:1 from the React
## version plus the new extras (variants, golden goblin, streaks).

const GRID_SIZE := 4
const INITIAL_PLAYER_HP := 20
const INITIAL_GOLD := 10
const COMBINE_BASE_DAMAGE := 2
const OVERCROWDING_DAMAGE := 1
const CHEST_SPAWN_CHANCE := 0.05
const CHEST_LIFETIME := 3      # moves an unopened chest stays on the board
const SHOP_LIFETIME := 3       # moves a shop tile stays visitable
const POWERUP_DROP_CHANCE := 0.15
const CHEST_GOLD_REWARD := 20
const DROP_GOLD_REWARD := 10
const MAX_RANK := 256          # the top goblin: it merges with nobody
const KILLS_PER_LEVEL := 10
const HORDE_DAMAGE_CAP := 8    # default horde damage cap (chapterless QA runs); chapters and Endless (data/endless.json) set their own
const HORDE_INTERVAL_DEFAULT := 15   # moves between horde hits in a chapterless QA run
## A merge result of this rank or higher caps the merge damage at hp - 1,
## so those goblins always survive the merge that creates them.
const MERGE_SURVIVAL_MIN_RANK := 32
const CHAPTER_COUNT := 6
const ENDLESS_UNLOCK_CHAPTER := 3   # winning this chapter opens Endless
const MAX_STARS := 3
const RECORDS_KEPT := 10        # entries of each Endless record table
## Story chapters place their own shops (data/chapters/*.json) and Endless places them by move (data/endless.json).
const SHOP_OFFER_COUNT := 3    # base slots of a shop
const SHOP_EFFECT_SLOTS := 1   # extra slot for an open, not owned effect item (Poison / Fire Scroll): up to 4 offers
const SHOP_OFFER_MAX := SHOP_OFFER_COUNT + SHOP_EFFECT_SLOTS
const SHOP_MAX_POTIONS := 1    # health potions per shop (offered and bought)
const POISON_TURNS := 3
const FIRE_AOE_DAMAGE := 1
const BOMB_DAMAGE := 3          # Bomb: damage to the chosen goblin
const BOMB_SPLASH_DAMAGE := 1   # Bomb: damage to each orthogonally adjacent goblin
const HORDE_WARNING_MOVES := 3
# --- Bosses (the numbers per chapter live in data/chapters/*.json, "boss") --------
const BOSS_FAKE_CHEST_DAMAGE := 3   # HP lost when a goblin is pushed into a fake chest
const BOSS_TOXIC_DAMAGE := 1        # HP lost per move while a goblin poisoned by the boss stays poisoned
const BOSS_BLOCK_TURNS := 3         # moves a blocked cell stays blocked
const BOSS_SUMMON_RANK := 4         # rank of the goblins the boss summons
const BOSS_SUMMON_COUNT := 2
const BOSS_HORDE_MULT := 2          # the horde hit after the boss's "double horde" ability
const SWIPE_MIN_DIST_PX := 24.0

# --- Extras ----------------------------------------------------------------
const VARIANT_SPAWN_CHANCE := 0.05   # cosmetic variant skin on new goblins
const GOLDEN_SPAWN_CHANCE := 0.01    # ultra-rare golden goblin
const GOLDEN_GOLD_MULT := 10
const STREAK_GOLD_PCT := 0.10        # +10% kill gold per streak level beyond 1

# --- Input actions (desktop/testing) ---------------------------------------
const DIR_VECTORS := {
	&"left": Vector2i(-1, 0),
	&"right": Vector2i(1, 0),
	&"up": Vector2i(0, -1),
	&"down": Vector2i(0, 1),
}
