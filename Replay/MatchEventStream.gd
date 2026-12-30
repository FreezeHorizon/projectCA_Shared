class_name MatchEventStream
extends RefCounted

## Authoritative in-memory event stream for a single match.
## Keeps ALL events from Turn 1 onward in a flat array linked by parent_id,
## stores per-turn keyframes for replay scrubbing & delayed spectating,
## and builds redacted bundles for live late-join spectators.

const SchemaScript := preload("res://Shared/Replay/MatchEventSchema.gd")
const RedactorScript := preload("res://Shared/Replay/MatchEventRedactor.gd")

var match_id: String = ""
var header_metadata: Dictionary = {}
var started_unix_time: float = 0.0
var events: Array[Dictionary] = []
var keyframes_by_round: Dictionary = {} # round_number (int) -> Dictionary snapshot
var keyframe_event_ids_by_round: Dictionary = {} # round_number (int) -> event_id (int)
var latest_state_snapshot: Dictionary = {}
var open_parent_stack: Array[int] = []
var next_event_id: int = 1
var current_round: int = 0
var current_active_player_id: int = 0
var publicly_revealed_instances: Dictionary = {}


func reset(new_match_id: String, metadata: Dictionary = {}) -> void:
	match_id = new_match_id
	header_metadata = metadata.duplicate(true)
	started_unix_time = Time.get_unix_time_from_system()
	events.clear()
	keyframes_by_round.clear()
	keyframe_event_ids_by_round.clear()
	latest_state_snapshot.clear()
	open_parent_stack.clear()
	publicly_revealed_instances.clear()
	next_event_id = 1
	current_round = 0
	current_active_player_id = 0


func get_active_parent_id() -> int:
	if open_parent_stack.is_empty():
		return 0
	return open_parent_stack[open_parent_stack.size() - 1]


func update_latest_snapshot(state_snapshot: Dictionary) -> void:
	latest_state_snapshot = state_snapshot.duplicate(true)


func begin_group(
	round_number: int,
	active_player_id: int,
	owner_player_id: int,
	phase_name: String,
	event_type: String,
	card_key: String = "",
	card_instance_id: String = "",
	visibility: String = SchemaScript.VISIBILITY_PUBLIC,
	details: Dictionary = {},
	state_snapshot: Dictionary = {}
) -> int:
	var parent_event_id: int = emit_event(
		round_number,
		active_player_id,
		owner_player_id,
		phase_name,
		event_type,
		card_key,
		card_instance_id,
		visibility,
		details,
		state_snapshot
	)
	open_parent_stack.append(parent_event_id)
	return parent_event_id


func end_group(expected_parent_id: int = 0) -> void:
	if open_parent_stack.is_empty():
		return
	var closed_parent_id: int = open_parent_stack.pop_back()
	if expected_parent_id > 0 and closed_parent_id != expected_parent_id:
		# Unwind safely if nested callers mismatched end_group order.
		var found_index: int = open_parent_stack.rfind(expected_parent_id)
		if found_index >= 0:
			closed_parent_id = expected_parent_id
			open_parent_stack.remove_at(found_index)
	refresh_group_child_count(closed_parent_id)


func refresh_group_child_count(parent_event_id: int) -> void:
	var child_count: int = 0
	var parent_index: int = -1
	for index in range(events.size()):
		var event_entry: Dictionary = events[index]
		if int(event_entry.get("event_id", 0)) == parent_event_id:
			parent_index = index
		elif int(event_entry.get("parent_id", 0)) == parent_event_id:
			child_count += 1
	if parent_index >= 0:
		var parent_entry: Dictionary = events[parent_index]
		var parent_details: Dictionary = parent_entry.get("details", {}) if parent_entry.get("details", null) is Dictionary else {}
		parent_details["child_count"] = child_count
		parent_entry["details"] = parent_details
		events[parent_index] = parent_entry


func emit_event(
	round_number: int,
	active_player_id: int,
	owner_player_id: int,
	phase_name: String,
	event_type: String,
	card_key: String = "",
	card_instance_id: String = "",
	visibility: String = SchemaScript.VISIBILITY_PUBLIC,
	details: Dictionary = {},
	state_snapshot: Dictionary = {}
) -> int:
	var assigned_id: int = next_event_id
	next_event_id += 1
	current_round = maxi(current_round, round_number)
	current_active_player_id = active_player_id

	var elapsed_seconds: float = maxf(0.0, Time.get_unix_time_from_system() - started_unix_time)
	var event_entry: Dictionary = SchemaScript.create_event(
		assigned_id,
		get_active_parent_id(),
		elapsed_seconds,
		round_number,
		active_player_id,
		owner_player_id,
		phase_name,
		event_type,
		card_key,
		card_instance_id,
		visibility,
		details
	)

	if not state_snapshot.is_empty():
		latest_state_snapshot = state_snapshot.duplicate(true)
		if bool(event_entry.get("is_keyframe", false)):
			event_entry["state"] = state_snapshot.duplicate(true)
			keyframes_by_round[round_number] = state_snapshot.duplicate(true)
			keyframe_event_ids_by_round[round_number] = assigned_id

	if visibility == SchemaScript.VISIBILITY_PUBLIC and not bool(details.get("is_face_down", false)) and not card_instance_id.is_empty():
		if event_type in ["play_card", "flip_up", "combat_reveal", "attack", "spell_cast"]:
			publicly_revealed_instances[card_instance_id] = true

	events.append(event_entry)
	return assigned_id


func get_redacted_event(event_id: int, view_mode: int) -> Dictionary:
	for event_entry in events:
		if int(event_entry.get("event_id", 0)) == event_id:
			return RedactorScript.redact_event(event_entry, view_mode, publicly_revealed_instances)
	return {}


func get_live_join_bundle(view_mode: int) -> Dictionary:
	var last_event_id: int = 0 if events.is_empty() else int(events[events.size() - 1].get("event_id", 0))
	return {
		"match_id": match_id,
		"view_mode": view_mode,
		"delay_turns": SchemaScript.SpectatorDelayMode.REAL_TIME,
		"joined_at_round": current_round,
		"joined_at_active_player": current_active_player_id,
		"last_event_id": last_event_id,
		"snapshot": RedactorScript.redact_snapshot(latest_state_snapshot, view_mode),
		"history": RedactorScript.redact_event_list(events, view_mode),
	}


func get_delayed_join_bundle(delay_turns: int, view_mode: int) -> Dictionary:
	var target_round: int = maxi(1, current_round - maxi(0, delay_turns))
	if not keyframes_by_round.has(target_round):
		var available_rounds: Array = keyframes_by_round.keys()
		available_rounds.sort()
		target_round = 0
		for candidate_round in available_rounds:
			if int(candidate_round) <= maxi(1, current_round - maxi(0, delay_turns)):
				target_round = int(candidate_round)

	var delayed_events: Array[Dictionary] = []
	var last_event_id: int = 0
	for event_entry in events:
		if int(event_entry.get("round", 0)) <= target_round:
			delayed_events.append(event_entry)
			last_event_id = int(event_entry.get("event_id", 0))

	var chosen_snapshot: Dictionary = keyframes_by_round.get(target_round, {}) as Dictionary
	return {
		"match_id": match_id,
		"view_mode": view_mode,
		"delay_turns": delay_turns,
		"joined_at_round": target_round,
		"joined_at_active_player": 0 if delayed_events.is_empty() else int(delayed_events[delayed_events.size() - 1].get("active_player", 0)),
		"last_event_id": last_event_id,
		"snapshot": RedactorScript.redact_snapshot(chosen_snapshot, view_mode),
		"history": RedactorScript.redact_event_list(delayed_events, view_mode),
	}


func get_keyframe_for_round(round_number: int, view_mode: int) -> Dictionary:
	var raw_keyframe: Dictionary = keyframes_by_round.get(round_number, {}) as Dictionary
	return RedactorScript.redact_snapshot(raw_keyframe, view_mode)


func build_replay_payload(result_metadata: Dictionary = {}) -> Dictionary:
	var payload: Dictionary = header_metadata.duplicate(true)
	payload["schema_version"] = SchemaScript.SCHEMA_VERSION
	payload["match_id"] = match_id
	payload["events"] = events.duplicate(true)
	payload["total_events"] = events.size()
	if not result_metadata.is_empty():
		payload["result"] = result_metadata.duplicate(true)
	return payload
