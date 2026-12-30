extends SceneTree

## Headless unit tests for MatchReplaySession (schema v3 & legacy v2 loading,
## round scrubbing keyframes, step navigation, and instant perspective redaction).

const SchemaScript := preload("res://Shared/Replay/MatchEventSchema.gd")
const SessionScript := preload("res://Shared/Replay/MatchReplaySession.gd")

var passed_count: int = 0
var failed_count: int = 0


func _init() -> void:
	test_v3_load_and_round_scrub()
	test_perspective_toggle_masks_without_leaks()
	test_step_navigation_and_parent_grouping()
	test_legacy_v2_normalization()
	print("MatchReplaySession test summary: %d passed, %d failed (total %d)" % [
		passed_count,
		failed_count,
		passed_count + failed_count,
	])
	quit(0 if failed_count == 0 else 1)


func assert_true(condition: bool, test_name: String, detail: String = "") -> void:
	if condition:
		passed_count += 1
		print("[PASS] %s" % test_name)
	else:
		failed_count += 1
		print("[FAIL] %s %s" % [test_name, detail])


func build_sample_v3_replay() -> Dictionary:
	return {
		"schema_version": 3,
		"match_id": "test_match_001",
		"events": [
			{
				"event_id": 1,
				"parent_id": 0,
				"round": 1,
				"active_player": 1,
				"owner_id": 1,
				"phase": "turn_start",
				"type": "turn_start",
				"is_keyframe": true,
				"visibility": "public",
				"details": {"summary": "Turn 1 start"},
				"state": {
					"p1": {"ap": 1, "max_ap": 1, "hand": ["CARD_A", "CARD_B"]},
					"p2": {"ap": 0, "max_ap": 0, "hand": ["CARD_X"]},
					"board": [
						{"slot": "B1", "card": "P1_EMP", "owner": 1, "face_down": false, "atk": 3, "hp": 25},
						{"slot": "C4", "card": "SECRET_TRAP", "owner": 2, "face_down": true, "atk": 0, "hp": 10},
					],
				},
			},
			{
				"event_id": 2,
				"parent_id": 0,
				"round": 1,
				"active_player": 1,
				"owner_id": 2,
				"phase": "main",
				"type": "play_card",
				"card_key": "SECRET_TRAP",
				"card_instance_id": "P_2_SECRET_TRAP_1",
				"visibility": "slot_only",
				"details": {"slot": "C4", "is_face_down": true, "ap_cost": 4, "ap_spent": 4},
			},
			{
				"event_id": 3,
				"parent_id": 0,
				"round": 1,
				"active_player": 1,
				"owner_id": 1,
				"phase": "end_of_turn",
				"type": "phase_end_of_turn",
				"visibility": "public",
				"details": {"summary": "End of Turn (2 triggers)"},
			},
			{
				"event_id": 4,
				"parent_id": 3,
				"round": 1,
				"active_player": 1,
				"owner_id": 1,
				"phase": "end_of_turn",
				"type": "eot_tick",
				"card_key": "PSYCHIC_BIND",
				"visibility": "public",
				"details": {"summary": "Psychic Bind"},
			},
			{
				"event_id": 5,
				"parent_id": 3,
				"round": 1,
				"active_player": 1,
				"owner_id": 1,
				"phase": "end_of_turn",
				"type": "eot_tick",
				"card_key": "GHOST_CURSE",
				"visibility": "public",
				"details": {"summary": "Ghost Curse"},
			},
			{
				"event_id": 6,
				"parent_id": 0,
				"round": 2,
				"active_player": 2,
				"owner_id": 2,
				"phase": "turn_start",
				"type": "turn_start",
				"is_keyframe": true,
				"visibility": "public",
				"details": {"summary": "Turn 2 start"},
				"state": {
					"p1": {"ap": 1, "max_ap": 1, "hand": ["CARD_A"]},
					"p2": {"ap": 2, "max_ap": 2, "hand": ["CARD_X", "CARD_Y"]},
					"board": [
						{"slot": "B1", "card": "P1_EMP", "owner": 1, "face_down": false, "atk": 3, "hp": 22},
					],
				},
			},
		],
	}


func test_v3_load_and_round_scrub() -> void:
	var session = SessionScript.new()
	var err: Error = session.load_from_dictionary(build_sample_v3_replay())
	assert_true(err == OK, "v3 load succeeds")
	assert_true(session.get_total_steps() == 4, "top-level steps exclude child ticks", "got %d" % session.get_total_steps())
	assert_true(session.get_total_rounds() == 2, "total rounds is 2")
	var jumped: bool = session.jump_to_round(2)
	assert_true(jumped, "jump_to_round(2) moves cursor")
	assert_true(session.get_current_round() == 2, "cursor is at round 2")


func test_perspective_toggle_masks_without_leaks() -> void:
	var session = SessionScript.new()
	session.load_from_dictionary(build_sample_v3_replay())
	session.jump_to_step(1) # P2 hidden set play

	session.set_view_mode(SchemaScript.ViewMode.P1)
	var p1_snap: Dictionary = session.get_redacted_snapshot_at_cursor()
	var p1_history: Array[Dictionary] = session.get_redacted_history_through_cursor()
	var p2_state_from_p1: Dictionary = p1_snap.get("p2", {}) as Dictionary
	var p1_set_event: Dictionary = p1_history[1]
	var p1_set_details: Dictionary = p1_set_event.get("details", {}) as Dictionary
	assert_true((p2_state_from_p1.get("hand", []) as Array).is_empty(), "P1 view hides P2 hand")
	assert_true(int(p2_state_from_p1.get("hand_count", 0)) == 1, "P1 view exposes P2 hand_count")
	assert_true(str(p1_set_event.get("card_key", "")) == SchemaScript.HIDDEN_SET_CARD_KEY, "P1 view masks P2 Set card_key")
	assert_true(not p1_set_details.has("ap_cost") and not p1_set_details.has("ap_spent"), "P1 view strips dynamic AP keys")

	session.set_view_mode(SchemaScript.ViewMode.GOD)
	var god_history: Array[Dictionary] = session.get_redacted_history_through_cursor()
	assert_true(str(god_history[1].get("card_key", "")) == "SECRET_TRAP", "GOD view reveals Set card_key")


func test_step_navigation_and_parent_grouping() -> void:
	var session = SessionScript.new()
	session.load_from_dictionary(build_sample_v3_replay())
	session.jump_to_step(2) # End of Turn parent group
	var history: Array[Dictionary] = session.get_redacted_history_through_cursor()
	var child_count: int = 0
	for item in history:
		if int(item.get("parent_id", 0)) == 3:
			child_count += 1
	assert_true(child_count == 2, "End of Turn includes both child ticks", "got %d" % child_count)
	assert_true(session.step_back() and session.current_step_index == 1, "step_back moves one top-level step")


func test_legacy_v2_normalization() -> void:
	var session = SessionScript.new()
	var legacy_payload: Dictionary = {
		"schema_version": 2,
		"match_id": "legacy_001",
		"events": [
			{"turn": 1, "player_id": 1, "event": "play_card", "card": "LEGACY_CARD"},
		],
	}
	var err: Error = session.load_from_dictionary(legacy_payload)
	assert_true(err == OK, "legacy v2 load succeeds")
	assert_true(session.get_total_steps() == 1, "legacy v2 maps to 1 top-level step")
	var history: Array[Dictionary] = session.get_redacted_history_through_cursor()
	assert_true(str(history[0].get("card_key", "")) == "LEGACY_CARD", "legacy card field normalized to card_key")
