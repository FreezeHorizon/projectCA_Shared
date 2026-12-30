class_name MatchEventRedactor
extends RefCounted

## Pure stateless redactor used by BOTH the authoritative Server (before live RPCs)
## and the Client Replay Player (when toggling P1 / P2 / GOD / PUBLIC perspectives).
## Guarantees hidden enemy hands, Set cards, and dynamic AP costs never leak outside GOD view.

const SchemaScript := preload("res://Shared/Replay/MatchEventSchema.gd")

const FORBIDDEN_AP_DETAIL_KEYS: Array[String] = [
	"ap_cost",
	"ap_spent",
	"ap_before",
	"ap_after",
	"effective_cost",
	"cost_modifier",
]


static func can_viewer_see_owner(owner_player_id: int, view_mode: int) -> bool:
	if view_mode == SchemaScript.ViewMode.GOD:
		return true
	if view_mode == SchemaScript.ViewMode.PUBLIC:
		return false
	return owner_player_id == view_mode


static func redact_event(
	raw_event: Dictionary,
	view_mode: int,
	publicly_revealed_instances: Dictionary = {}
) -> Dictionary:
	if view_mode == SchemaScript.ViewMode.GOD:
		return raw_event.duplicate(true)

	var redacted: Dictionary = raw_event.duplicate(true)
	var owner_player_id: int = int(redacted.get("owner_id", 0))
	var visibility: String = str(redacted.get("visibility", SchemaScript.VISIBILITY_PUBLIC))
	var event_type: String = str(redacted.get("type", ""))
	var instance_id: String = str(redacted.get("card_instance_id", ""))
	var viewer_owns_card: bool = can_viewer_see_owner(owner_player_id, view_mode)
	var details: Dictionary = redacted.get("details", {}) if redacted.get("details", null) is Dictionary else {}

	# Never carry dynamic AP cost/delta keys in Turn History or spectator event payloads.
	strip_forbidden_ap_keys(details)

	var is_hidden_set_event: bool = (
		not viewer_owns_card
		and (
			visibility == SchemaScript.VISIBILITY_SLOT_ONLY
			or visibility == SchemaScript.VISIBILITY_GOD_ONLY
			or bool(details.get("is_face_down", false))
			or (visibility == SchemaScript.VISIBILITY_OWNER_ONLY and event_type != "draw" and event_type != "extra_draw")
		)
	)

	if event_type == "flip_down" and not viewer_owns_card:
		# A card flipped down AFTER being publicly face-up keeps its remembered identity.
		if publicly_revealed_instances.has(instance_id):
			is_hidden_set_event = false

	if event_type == "draw" or event_type == "extra_draw":
		if not viewer_owns_card:
			redacted["card_key"] = ""
			redacted["card_instance_id"] = ""
			details["hidden"] = true
			details.erase("drawn_card")
			details.erase("card_key")
	elif event_type == "mulligan_resolved":
		if not viewer_owns_card:
			var returned_list: Array = details.get("returned", []) if details.get("returned", null) is Array else []
			details["returned_count"] = returned_list.size()
			details.erase("offered")
			details.erase("kept")
			details.erase("returned")
			details.erase("final_hand")
	elif is_hidden_set_event:
		var slot_name: String = str(details.get("slot", ""))
		redacted["card_key"] = SchemaScript.HIDDEN_SET_CARD_KEY
		redacted["card_instance_id"] = "%s%s" % [SchemaScript.HIDDEN_INSTANCE_PREFIX, slot_name if not slot_name.is_empty() else "UNKNOWN"]
		details["hidden"] = true
		details.erase("card_key")
		details.erase("source_key")
		details.erase("atk")
		details.erase("hp")
		details.erase("statuses")
		details.erase("artifact")

	# Redact hidden unit identities inside compact before/after combat stat diffs.
	for stat_key in ["attacker", "defender", "target"]:
		if details.has(stat_key) and details[stat_key] is Dictionary:
			var stat_entry: Dictionary = details[stat_key] as Dictionary
			var stat_owner: int = int(stat_entry.get("owner_id", 0))
			if not can_viewer_see_owner(stat_owner, view_mode) and bool(stat_entry.get("face_down", false)):
				stat_entry["card_key"] = SchemaScript.HIDDEN_SET_CARD_KEY
				stat_entry.erase("atk_before")
				stat_entry.erase("atk_after")
				stat_entry.erase("hp_before")
				stat_entry.erase("hp_after")

	if redacted.has("state") and redacted["state"] is Dictionary:
		redacted["state"] = redact_snapshot(redacted["state"] as Dictionary, view_mode)

	redacted["details"] = details
	return redacted


static func redact_snapshot(raw_snapshot: Dictionary, view_mode: int) -> Dictionary:
	if view_mode == SchemaScript.ViewMode.GOD:
		return raw_snapshot.duplicate(true)

	var redacted: Dictionary = raw_snapshot.duplicate(true)

	# Redact player hands unless the viewer owns that seat.
	for player_key in ["p1", "p2"]:
		if not redacted.has(player_key) or not (redacted[player_key] is Dictionary):
			continue
		var seat_player_id: int = 1 if player_key == "p1" else 2
		var player_state: Dictionary = redacted[player_key] as Dictionary
		if not can_viewer_see_owner(seat_player_id, view_mode):
			var raw_hand: Array = player_state.get("hand", []) if player_state.get("hand", null) is Array else []
			player_state["hand_count"] = raw_hand.size()
			player_state["hand"] = []
			player_state.erase("curse_queue")

	# Redact face-down enemy units and snares on the board.
	if redacted.has("board") and redacted["board"] is Array:
		var redacted_board: Array[Dictionary] = []
		for unit_variant in redacted["board"] as Array:
			if not (unit_variant is Dictionary):
				continue
			var unit_entry: Dictionary = (unit_variant as Dictionary).duplicate(true)
			var unit_owner_id: int = int(unit_entry.get("owner", 0))
			var is_face_down: bool = bool(unit_entry.get("face_down", false))
			if is_face_down and not can_viewer_see_owner(unit_owner_id, view_mode):
				var slot_name: String = str(unit_entry.get("slot", ""))
				unit_entry = {
					"slot": slot_name,
					"card": SchemaScript.HIDDEN_SET_CARD_KEY,
					"instance_id": "%s%s" % [SchemaScript.HIDDEN_INSTANCE_PREFIX, slot_name],
					"owner": unit_owner_id,
					"face_down": true,
					"is_snare": bool(unit_entry.get("is_snare", false)),
				}
			redacted_board.append(unit_entry)
		redacted["board"] = redacted_board

	return redacted


static func strip_forbidden_ap_keys(details: Dictionary) -> void:
	for forbidden_key in FORBIDDEN_AP_DETAIL_KEYS:
		if details.has(forbidden_key):
			details.erase(forbidden_key)


static func redact_event_list(
	raw_events: Array,
	view_mode: int
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var publicly_revealed_instances: Dictionary = {}
	for raw_variant in raw_events:
		if not (raw_variant is Dictionary):
			continue
		var raw_event: Dictionary = raw_variant as Dictionary
		var visibility: String = str(raw_event.get("visibility", SchemaScript.VISIBILITY_PUBLIC))
		var instance_id: String = str(raw_event.get("card_instance_id", ""))
		var details: Dictionary = raw_event.get("details", {}) if raw_event.get("details", null) is Dictionary else {}
		if visibility == SchemaScript.VISIBILITY_PUBLIC and not bool(details.get("is_face_down", false)) and not instance_id.is_empty():
			var event_type: String = str(raw_event.get("type", ""))
			if event_type in ["play_card", "flip_up", "combat_reveal", "attack", "spell_cast"]:
				publicly_revealed_instances[instance_id] = true
		result.append(redact_event(raw_event, view_mode, publicly_revealed_instances))
	return result
