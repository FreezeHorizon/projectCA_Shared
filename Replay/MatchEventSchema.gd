class_name MatchEventSchema
extends RefCounted

## Unified event schema shared by In-Match Turn History, Saved Replays (v3 JSON),
## and Live Spectating across Bot vs Bot, Player vs Bot, and PvP matches.

const SCHEMA_VERSION: int = 3
const HIDDEN_SET_CARD_KEY: String = "__SET_CARD__"
const HIDDEN_INSTANCE_PREFIX: String = "HIDDEN_"

enum ViewMode {
	GOD = 0,
	P1 = 1,
	P2 = 2,
	PUBLIC = 3,
}

enum SpectatorDelayMode {
	REAL_TIME = 0,
	DELAYED = 3,
	BROADCAST = 8,
}

const PHASE_MULLIGAN: String = "mulligan"
const PHASE_TURN_START: String = "turn_start"
const PHASE_MAIN: String = "main"
const PHASE_COMBAT: String = "combat"
const PHASE_END_OF_TURN: String = "end_of_turn"
const PHASE_GAME_OVER: String = "game_over"

const VISIBILITY_PUBLIC: String = "public"
const VISIBILITY_OWNER_ONLY: String = "owner_only"
const VISIBILITY_GOD_ONLY: String = "god_only"
const VISIBILITY_SLOT_ONLY: String = "slot_only"

const KEYFRAME_EVENT_TYPES: Array[String] = [
	"match_start",
	"turn_start",
	"game_over",
	"abandoned",
]


static func create_event(
	event_id: int,
	parent_id: int,
	elapsed_seconds: float,
	round_number: int,
	active_player_id: int,
	owner_player_id: int,
	phase_name: String,
	event_type: String,
	card_key: String = "",
	card_instance_id: String = "",
	visibility: String = VISIBILITY_PUBLIC,
	details: Dictionary = {}
) -> Dictionary:
	return {
		"event_id": event_id,
		"parent_id": parent_id,
		"t_sec": snappedf(maxf(0.0, elapsed_seconds), 0.01),
		"round": round_number,
		"active_player": active_player_id,
		"owner_id": owner_player_id,
		"phase": phase_name,
		"type": event_type,
		"card_key": card_key,
		"card_instance_id": card_instance_id,
		"visibility": visibility,
		"is_keyframe": KEYFRAME_EVENT_TYPES.has(event_type),
		"details": details.duplicate(true),
	}


static func create_stat_change(
	slot_name: String,
	owner_player_id: int,
	card_key: String,
	attack_before: int,
	attack_after: int,
	health_before: int,
	health_after: int,
	died: bool = false,
	shield_popped: bool = false
) -> Dictionary:
	return {
		"slot": slot_name,
		"owner_id": owner_player_id,
		"card_key": card_key,
		"atk_before": attack_before,
		"atk_after": attack_after,
		"hp_before": health_before,
		"hp_after": health_after,
		"died": died,
		"shield_popped": shield_popped,
	}


static func format_view_mode_name(view_mode: int) -> String:
	match view_mode:
		ViewMode.P1:
			return "P1"
		ViewMode.P2:
			return "P2"
		ViewMode.PUBLIC:
			return "PUBLIC"
		_:
			return "GOD"


static func format_delay_mode_name(delay_turns: int) -> String:
	if delay_turns <= SpectatorDelayMode.REAL_TIME:
		return "Real-Time"
	if delay_turns <= SpectatorDelayMode.DELAYED:
		return "Delayed"
	return "Broadcast"


static func format_owner_badge(owner_player_id: int, view_mode: int) -> String:
	if owner_player_id != 1 and owner_player_id != 2:
		return "SYS"
	if view_mode == ViewMode.P1 or view_mode == ViewMode.P2:
		if owner_player_id == view_mode:
			return "YOU • P%d" % owner_player_id
		return "OPP • P%d" % owner_player_id
	return "P%d" % owner_player_id


static func format_disambiguated_card_name(
	display_name: String,
	owner_player_id: int,
	is_mirror_name: bool
) -> String:
	if display_name.is_empty():
		return ""
	if is_mirror_name and (owner_player_id == 1 or owner_player_id == 2):
		return "%s [P%d]" % [display_name, owner_player_id]
	return display_name
