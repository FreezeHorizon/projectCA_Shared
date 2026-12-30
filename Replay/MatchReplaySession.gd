class_name MatchReplaySession
extends RefCounted

## Pure replay playback & perspective controller for saved match replays.
## Supports both schema v3 (unified event stream with parent_id) and legacy v2
## (MatchTelemetryRecorder JSON) without requiring a live match or scene tree.

const SchemaScript := preload("res://Shared/Replay/MatchEventSchema.gd")
const RedactorScript := preload("res://Shared/Replay/MatchEventRedactor.gd")

var schema_version: int = SchemaScript.SCHEMA_VERSION
var match_id: String = ""
var metadata: Dictionary = {}
var raw_events: Array[Dictionary] = []
var top_level_indices: Array[int] = []
var keyframes_by_round: Dictionary = {} # round (int) -> Dictionary raw snapshot
var round_first_step_index: Dictionary = {} # round (int) -> step index in top_level_indices
var available_rounds: Array[int] = []

var current_step_index: int = 0
var current_view_mode: int = SchemaScript.ViewMode.PUBLIC
var is_playing: bool = false
var playback_speed: float = 1.0


func clear() -> void:
	schema_version = SchemaScript.SCHEMA_VERSION
	match_id = ""
	metadata.clear()
	raw_events.clear()
	top_level_indices.clear()
	keyframes_by_round.clear()
	round_first_step_index.clear()
	available_rounds.clear()
	current_step_index = 0
	is_playing = false
	playback_speed = 1.0


func load_from_file(file_path: String) -> Error:
	if not FileAccess.file_exists(file_path):
		return ERR_FILE_NOT_FOUND
	var file_handle: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file_handle == null:
		return FileAccess.get_open_error()
	var json_text: String = file_handle.get_as_text()
	file_handle.close()

	var parser := JSON.new()
	var parse_error: Error = parser.parse(json_text)
	if parse_error != OK:
		return parse_error
	if not (parser.data is Dictionary):
		return ERR_INVALID_DATA
	return load_from_dictionary(parser.data as Dictionary)


func load_from_dictionary(payload: Dictionary) -> Error:
	clear()
	if payload.is_empty():
		return ERR_INVALID_DATA

	schema_version = int(payload.get("schema_version", 2))
	match_id = str(payload.get("match_id", "replay"))
	metadata = payload.duplicate(true)
	metadata.erase("events")

	var raw_event_list: Array = payload.get("events", []) if payload.get("events", null) is Array else []
	var synthetic_id: int = 1
	for item_variant in raw_event_list:
		if not (item_variant is Dictionary):
			continue
		var normalized_event: Dictionary = normalize_event(item_variant as Dictionary, synthetic_id)
		synthetic_id = maxi(synthetic_id + 1, int(normalized_event.get("event_id", synthetic_id)) + 1)

		var raw_index: int = raw_events.size()
		raw_events.append(normalized_event)

		var round_number: int = maxi(1, int(normalized_event.get("round", 1)))
		if normalized_event.has("state") and normalized_event["state"] is Dictionary:
			var state_snapshot: Dictionary = normalized_event["state"] as Dictionary
			if not state_snapshot.is_empty():
				if not keyframes_by_round.has(round_number) or bool(normalized_event.get("is_keyframe", false)):
					keyframes_by_round[round_number] = state_snapshot.duplicate(true)

		if int(normalized_event.get("parent_id", 0)) == 0:
			var step_index: int = top_level_indices.size()
			top_level_indices.append(raw_index)
			if not round_first_step_index.has(round_number):
				round_first_step_index[round_number] = step_index
				available_rounds.append(round_number)

	available_rounds.sort()
	current_step_index = 0
	return OK


func normalize_event(source_event: Dictionary, fallback_event_id: int) -> Dictionary:
	var event_copy: Dictionary = source_event.duplicate(true)
	if not event_copy.has("event_id"):
		event_copy["event_id"] = fallback_event_id
	if not event_copy.has("parent_id"):
		event_copy["parent_id"] = 0
	if not event_copy.has("round"):
		event_copy["round"] = int(event_copy.get("turn", 1))
	if not event_copy.has("active_player"):
		event_copy["active_player"] = int(event_copy.get("player_id", event_copy.get("owner_id", 0)))
	if not event_copy.has("owner_id"):
		event_copy["owner_id"] = int(event_copy.get("player_id", event_copy.get("active_player", 0)))
	if not event_copy.has("phase"):
		event_copy["phase"] = SchemaScript.PHASE_MAIN
	if not event_copy.has("type"):
		event_copy["type"] = str(event_copy.get("event", "event"))
	if not event_copy.has("card_key"):
		event_copy["card_key"] = str(event_copy.get("card", ""))
	if not event_copy.has("visibility"):
		event_copy["visibility"] = SchemaScript.VISIBILITY_PUBLIC
	if not event_copy.has("details") or not (event_copy["details"] is Dictionary):
		event_copy["details"] = {}
	return event_copy


func get_total_steps() -> int:
	return top_level_indices.size()


func get_total_rounds() -> int:
	if available_rounds.is_empty():
		return 0
	return available_rounds[available_rounds.size() - 1]


func get_current_round() -> int:
	if top_level_indices.is_empty():
		return 0
	var clamped_step: int = clampi(current_step_index, 0, top_level_indices.size() - 1)
	var current_event: Dictionary = raw_events[top_level_indices[clamped_step]]
	return maxi(1, int(current_event.get("round", 1)))


func step_forward() -> bool:
	if top_level_indices.is_empty():
		return false
	if current_step_index >= top_level_indices.size() - 1:
		is_playing = false
		return false
	current_step_index += 1
	return true


func step_back() -> bool:
	if top_level_indices.is_empty():
		return false
	if current_step_index <= 0:
		return false
	current_step_index -= 1
	return true


func jump_to_step(step_index: int) -> bool:
	if top_level_indices.is_empty():
		current_step_index = 0
		return false
	var clamped: int = clampi(step_index, 0, top_level_indices.size() - 1)
	var changed: bool = clamped != current_step_index
	current_step_index = clamped
	return changed


func jump_to_round(round_number: int) -> bool:
	if available_rounds.is_empty():
		return false
	var chosen_round: int = available_rounds[0]
	for candidate_round in available_rounds:
		if candidate_round <= round_number:
			chosen_round = candidate_round
	var target_step: int = int(round_first_step_index.get(chosen_round, 0))
	return jump_to_step(target_step)


func set_view_mode(view_mode: int) -> void:
	current_view_mode = view_mode


func get_visible_raw_events_through_cursor() -> Array[Dictionary]:
	if top_level_indices.is_empty():
		return []
	var clamped_step: int = clampi(current_step_index, 0, top_level_indices.size() - 1)
	var cutoff_raw_index: int = top_level_indices[clamped_step]
	var allowed_parent_ids: Dictionary = {}
	var collected: Array[Dictionary] = []

	for index in range(raw_events.size()):
		var event_entry: Dictionary = raw_events[index]
		var parent_id: int = int(event_entry.get("parent_id", 0))
		if index <= cutoff_raw_index and parent_id == 0:
			collected.append(event_entry)
			var event_id: int = int(event_entry.get("event_id", 0))
			if event_id != 0:
				allowed_parent_ids[event_id] = true
		elif parent_id != 0 and allowed_parent_ids.has(parent_id):
			collected.append(event_entry)
	return collected


func get_redacted_history_through_cursor() -> Array[Dictionary]:
	var visible_raw: Array[Dictionary] = get_visible_raw_events_through_cursor()
	return RedactorScript.redact_event_list(visible_raw, current_view_mode)


func get_redacted_snapshot_at_cursor() -> Dictionary:
	if raw_events.is_empty():
		return {}
	var clamped_step: int = clampi(current_step_index, 0, top_level_indices.size() - 1)
	var cutoff_raw_index: int = top_level_indices[clamped_step]
	var best_snapshot: Dictionary = {}

	for index in range(cutoff_raw_index, -1, -1):
		var event_entry: Dictionary = raw_events[index]
		if event_entry.has("state") and event_entry["state"] is Dictionary:
			var candidate: Dictionary = event_entry["state"] as Dictionary
			if not candidate.is_empty():
				best_snapshot = candidate
				break

	if best_snapshot.is_empty():
		var current_round: int = get_current_round()
		best_snapshot = keyframes_by_round.get(current_round, {}) as Dictionary

	return RedactorScript.redact_snapshot(best_snapshot, current_view_mode)
