# File: GameConstants.txt
extends Node

# Collision layer constants
const COLLISION_MASK_CARD:int = 1
const COLLISION_MASK_CARD_SLOT:int = 2
const COLLISION_MASK_DECK:int = 4 # Added from InputManager

# Build & export version (single source of truth across dev-builds and stable channels)
const BUILD_CHANNEL: String = "dev-builds"
const APP_VERSION: String = "v0.1.0-dev.51"

# Set true only during headless Bot-vs-Bot simulations / tuning to skip noisy per-check prints.
static var silent_simulation: bool = false

# Card Type Enum (Sole Source)
enum CardType { 
	EMPEROR = 0, 
	HERO = 1, 
	PLOY = 2, 
	ARTIFACT = 3, 
	SPELL = 4 
}

enum PlacementReply {
	SUCCESS = 0,
	NOT_ENOUGH_AP = 1,
	SLOT_OCCUPIED = 2,
	INVALID_POSITION = 3, # Range issues
	NOT_YOUR_TURN = 4,
	CARD_NOT_FOUND = 5,
	EMPEROR_MISSING = 6
}

enum TriggerSource {
	PLAYER_CHOICE,    # An active choice by the card's owner (e.g., double-click)
	EFFECT_ALLY,      # Caused by an effect from an allied card/spell
	EFFECT_ENEMY,     # Caused by an effect from an enemy card/spell
	COMBAT_REVEAL,    # Revealed by being attacked
	GAME_RULE         # Caused by a core game rule (e.g., end of turn effect)
}

# Faction Enum (Sole Source)
enum Faction {
	NEUTRAL = 0,
	LP = 1,        # Lost Paradise
	ARS = 2,       # Ars Goetia
	ONMYODO = 3,
	VEDA = 4,
	CTHULHU = 5,   # Cthulhu's Call
	PHARAOH = 6,   # Pharaoh's Curse
	OLYMPUS = 7,
	YGGDRASIL = 8,
	# SHEN_ZHOU was in CardResourceMaker but not here, added for completeness if used
	SHEN_ZHOU = 9  # From CardResourceMaker, ensure consistency if this faction is used
}

# Card scaling constants for different states
const DEFAULT_SCALING:Vector2 = Vector2(0.5,0.5)  # Normal card size
const DRAG_SCALING = Vector2(0.52,0.52)          # Slightly larger when dragging
const HIGHLIGHT_SCALING = Vector2(0.52,0.52)     # Slightly larger when highlighted
const DEFAULT_CARD_MOVE_SPEED:float = 0.4        # Speed for card movement animations
const HAND_Y_POSITION:int = 700                  # Y coordinate for cards in player's hand
const MULLIGAN_CARD_SCALE = Vector2(0.7,0.7)

# Game rule constants for unit placement and movement
const EMPEROR_PLACEMENT_RANGE:int = 6            # Initial placement range for emperor (only for initialization)
const HERO_PLACEMENT_FROM_EMPEROR:int = 2        # Heroes must be within 2 tiles of emperor
const HERO_PLACEMENT_FROM_ALLY:int = 1           # Heroes must be within 1 tile of another ally
const EMPEROR_MOVE_RANGE:int = 1                 # Emperor can only move 1 tile at a time

# --- Phase 1: Resource-Based Effect System Enums ---
enum PloySubtype {
	NONE = 0,
	PLOY_UNIT = 1,
	TRAP = 2,
	SWITCH = 3,
	SNARE = 4
}

enum EffectTrigger {
	NONE = 0,
	ON_ENTER = 1,             # Battlecry (when placed/flipped via player choice? See ON_FLIP_UP)
	ON_FLIP_UP = 2,           # Active player flip (Ambush / On-Faceup)
	ON_ATTACK = 3,
	ON_DAMAGED = 4,
	ON_DEATH = 5,             # Deathrattle
	ON_START_TURN = 6,
	ON_END_TURN = 7,
	ON_EQUIP = 8,
	ON_STATUS_APPLIED = 9,
	ON_STATUS_LOST = 10,
	ON_ACTIVATE = 11,         # Spell activation
	ON_SLOT_OCCUPIED = 12,    # Snare trigger when a unit is placed/moved onto slot
	CONTINUOUS = 13,
	PLAYER_ACTIVATION = 14,   # Emperor skill button / manual unit activation
	ON_BEFORE_DAMAGED = 15,   # Pre-damage interceptor (e.g. Shiva low-ATK immunity)
	ON_RETALIATE = 16,        # Fires on defender when it deals retaliation damage
	ON_FACE_UP_ENTRY = 17,    # Fires ONLY when entering board face-up (not flipped later)
	ON_ACTIVE_FLIP = 18,      # Ambush / Switch: active player flip only (PLAYER_CHOICE)
	ON_PASSIVE_FLIP = 19,     # Trap: flipped passively by combat or effect
	ON_DRAWN = 20,            # Executes automatically when drawn from deck
	ON_RETURN_TO_HAND = 21,   # Executes when bounced back to owner's hand
	ON_BANISHED = 22,         # Executes when removed from game (banished, not destroyed)
	ON_ATTACKED = 23,         # Executes on defender when directly attacked (before combat damage)
	ON_KILL = 24,             # Executes on killer when it destroys another unit
	ON_ALLY_EXCESS_DAMAGE = 25, # Executes on watchers when an allied unit deals combat excess damage
	ON_MOVE = 26              # Executes when this unit moves to another slot
}

enum EffectDuration {
	PERMANENT = -1,
	UNTIL_END_OF_TURN = 0,
	UNTIL_NEXT_TURN = 1,
	CUSTOM_TURNS = 2          # Uses exported custom_turns (default 3 for Ploys & Artifacts)
}

enum StatusType {
	NONE = 0,
	BLINDNESS = 1,            # Can move, cannot attack
	GROUNDED = 2,             # Cannot move, can attack
	PARALYZED = 3,            # Cannot move, cannot attack, cannot use Emperor skill
	SLUMBER = 4,             # Cannot move/attack/Emperor skill; wakes when hit
	TAUNT = 5,
	SACRED_SHIELD = 6,        # Blocks 1 damage instance
	INVISIBILITY = 7,         # Cannot be targeted by spells/attacks; does not retaliate
	UNTARGETABLE = 8,         # Cannot be targeted by spells/skills (AoE still hits)
	DAMAGE_IMMUNITY = 9,
	IGNORE_RETALIATION = 10,
	NEGATIVE_EFFECT_IMMUNE = 11,
	BONUS_MOVE_RANGE = 12,
	BONUS_ATTACK_RANGE = 13,
	SILENCED = 14,            # Full Silence: turns unit into pure statstick (leaves Equipped Artifacts)
	CANNOT_ATTACK = 15,       # Cannot actively initiate attacks (can still retaliate)
	CURSE_IMMUNE = 16,        # Immune to the 4 LP Curses (Blindness/Grounded/Paralyzed/Slumber)
	CHARGE = 17,              # When played face-up or actively flipped face-up, can immediately act
	CRIPPLED = 18,            # Deals 0 damage from attacks, retaliation, and card effects
	SEALED = 19,              # Cannot be actively flipped face-up by its owner
	CANNOT_MOVE = 20,         # Cannot move (cancelled by Silence)
	NO_DEATHRATTLE_KILL = 21, # Units destroyed by this card do not trigger their Deathrattle
	IGNORE_TAUNT = 22,        # Ignores Taunt when choosing attack targets
	IGNORE_SACRED_SHIELD = 23,# Damage dealt by this card bypasses Sacred Shield
	IGNORE_INVISIBILITY = 24, # Can attack units with Invisibility
	REFLECT_DAMAGE = 25,      # Reflects incoming damage back to the damaging unit (non-artifact)
	DESTROY_IMMUNE = 26,      # Blocks non-combat instant-destroy / removal effects (DestroyAction)
	HIGH_ATK_COMBAT_ONLY = 27 # Only combat attacks from face-up units with ATK >= self.current_attack deal damage
}

enum TargetTeam {
	ANY = 0,
	ALLY = 1,
	ENEMY = 2,
	SELF = 3
}

enum TargetType {
	ANY_UNIT = 0,
	HERO = 1,
	EMPEROR = 2,
	PLOY = 3,
	SELF = 4
}

enum TargetState {
	ANY = 0,
	FACE_UP = 1,
	FACE_DOWN = 2,
	INJURED = 3,
	HAS_NEGATIVE_STATUS = 4,
	NO_NEGATIVE_STATUS = 5,
	HAS_STATUS = 6,
	HAS_CURSE = 7,
	NO_CURSE = 8
}

enum TargetSelection {
	SELF = 0,
	SELECTED = 1,
	RANDOM = 2,
	ALL = 3,
	TRIGGER_SOURCE = 4,
	ADJACENT = 5,
	AROUND_1_TILE = 6
}

enum DirectionFilter {
	ANY = 0,
	HORIZONTAL = 1,
	VERTICAL = 2,
	DIAGONAL = 3
}

enum ValueSource {
	FIXED = 0,
	MISSING_HP = 1,
	COUNT_INJURED = 2,
	COUNT_STATUS = 3,
	TARGET_ATK = 4,
	TARGET_HP = 5,
	SOURCE_HP = 6,
	EMPEROR_ATK = 7,
	DAMAGE_TAKEN = 8
}

enum StatOp {
	ADD = 0,
	SUBTRACT = 1,
	SET = 2
}

enum Rarity {
	BASIC = 0,
	R = 1,
	SR = 2,
	SSR = 3,
	NORMAL = 4
}

static func get_rarity_short_code(rarity: Rarity, is_token: bool = false) -> String:
	if is_token:
		return "B"
	match rarity:
		Rarity.BASIC: return "B"
		Rarity.NORMAL: return "N"
		Rarity.R: return "R"
		Rarity.SR: return "SR"
		Rarity.SSR: return "SSR"
		_: return "N"

static func get_rarity_display_name(rarity: Rarity) -> String:
	var loc_script := preload("res://Shared/Localization/LocalizationManager.gd")
	match rarity:
		Rarity.BASIC: return loc_script.tr_text("UI_RARITY_BASIC", "Basic")
		Rarity.NORMAL: return loc_script.tr_text("UI_RARITY_NORMAL", "Normal")
		Rarity.R: return loc_script.tr_text("UI_RARITY_RARE", "Rare")
		Rarity.SR: return loc_script.tr_text("UI_RARITY_SR", "Special Rare")
		Rarity.SSR: return loc_script.tr_text("UI_RARITY_SSR", "Super Special Rare")
		_: return loc_script.tr_text("UI_RARITY_NORMAL", "Normal")

static func get_max_copies_for_card(card_type: CardType, rarity: Rarity) -> int:
	if card_type == CardType.EMPEROR:
		return 1
	match rarity:
		Rarity.SSR: return 1
		_: return 2
