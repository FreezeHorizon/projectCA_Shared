extends SceneTree

## Headless unit tests for Phase 1 Unified Event Stream (Schema, Redactor, Stream).
## Run: godot --headless --path . --script res://Shared/Tests/test_match_event_stream.gd

const SchemaScript := preload("res://Shared/Replay/MatchEventSchema.gd")
const RedactorScript := preload("res://Shared/Replay/MatchEventRedactor.gd")
const StreamScript := preload("res://Shared/Replay/MatchEventStream.gd")

var tests_run: int = 0
var tests_failed: int = 0
var current_test_failed: bool = false


func _init() -> void:
	call_deferred("run_all_tests")


func run_all_tests() -> void:
	run_test("end_of_turn_group_links_child_ticks", test_end_of_turn_group_links_child_ticks)
	run_test("redactor_masks_enemy_hand_set_cards_and_ap_keys", test_redactor_masks_enemy_hand_set_cards_and_ap_keys)
	run_test("redactor_public_mode_hides_both_players_secrets", test_redactor_public_mode_hides_both_players_secrets)
	run_test("redactor_remembers_publicly_revealed_card_on_flip_down", test_redactor_remembers_publicly_revealed_card_on_flip_down)
	run_test("live_join_bundle_returns_current_snapshot_and_history", test_live_join_bundle_returns_current_snapshot_and_history)
	run_test("delayed_and_broadcast_join_respect_turn_delay", test_delayed_and_broadcast_join_respect_turn_delay)
	run_test("owner_disambiguation_handles_mirror_lp_emperors", test_owner_disambiguation_handles_mirror_lp_emperors)
	run_test("combat_stat_change_masks_hidden_defender_stats", test_combat_stat_change_masks_hidden_defender_stats)

	print("MatchEventStream test summary: %d passed, %d failed (total %d)" % [tests_run - tests_failed, tests_failed, tests_run])
	quit(0 if tests_failed == 0 else 1)


func run_test(test_name: String, test_callable: Callable) -> void:
	tests_run += 1
	current_test_failed = false
	test_callable.call()
	if current_test_failed:
		tests_failed += 1
		print("[FAIL] %s" % test_name)
	else:
		print("[PASS] %s" % test_name)


func assert_true(condition: bool, message: String) -> void:
	if not condition:
		current_test_failed = true
		printerr("  ASSERT FAILED: %s" % message)


func assert_equal(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		current_test_failed = true
		printerr("  ASSERT FAILED: %s (expected=%s actual=%s)" % [message, str(expected), str(actual)])


func test_end_of_turn_group_links_child_ticks() -> void:
	var stream: StreamScript = StreamScript.new()
	stream.reset("test_match_eot", {"match_type": "pvp"})

	var parent_id: int = stream.begin_group(
		5,
		1,
		1,
		SchemaScript.PHASE_END_OF_TURN,
		"phase_end_of_turn",
		"",
		"",
		SchemaScript.VISIBILITY_PUBLIC,
		{"summary": "End of Turn"}
	)
	var tick_psychic: int = stream.emit_event(5, 1, 2, SchemaScript.PHASE_END_OF_TURN, "status_tick", "Psychic Bind", "P_2_Psychic_1", SchemaScript.VISIBILITY_PUBLIC, {"slot": "B2", "dmg": 1})
	var tick_ghost: int = stream.emit_event(5, 1, 1, SchemaScript.PHASE_END_OF_TURN, "effect_trigger", "Ghost Curse", "P_1_Ghost_1", SchemaScript.VISIBILITY_PUBLIC, {"slot": "C3", "dmg": 2})
	var tick_jarri: int = stream.emit_event(5, 1, 2, SchemaScript.PHASE_END_OF_TURN, "effect_trigger", "Jarri", "P_2_Jarri_1", SchemaScript.VISIBILITY_PUBLIC, {"slot": "A1", "heal": 1})
	stream.end_group(parent_id)

	assert_equal(stream.events.size(), 4, "Should contain 1 parent + 3 child ticks")
	assert_equal(int(stream.events[0].get("parent_id", -1)), 0, "Parent event must have parent_id 0")
	assert_equal(int(stream.events[0].get("details", {}).get("child_count", -1)), 3, "Parent child_count should be 3")
	for child_index in [1, 2, 3]:
		assert_equal(int(stream.events[child_index].get("parent_id", -1)), parent_id, "Child tick must link to End-of-Turn parent_id")
	assert_true(tick_psychic > parent_id and tick_ghost > tick_psychic and tick_jarri > tick_ghost, "Event IDs must be strictly monotonic")


func test_redactor_masks_enemy_hand_set_cards_and_ap_keys() -> void:
	var raw_set_event: Dictionary = SchemaScript.create_event(
		10,
		0,
		12.5,
		2,
		2,
		2,
		SchemaScript.PHASE_MAIN,
		"play_card",
		"Blood Offering",
		"P_2_Blood_1",
		SchemaScript.VISIBILITY_SLOT_ONLY,
		{
			"slot": "C2",
			"is_face_down": true,
			"ap_cost": 7,
			"ap_spent": 5,
			"ap_before": 7,
			"ap_after": 2,
			"atk": 4,
			"hp": 3,
		}
	)

	var p1_view: Dictionary = RedactorScript.redact_event(raw_set_event, SchemaScript.ViewMode.P1)
	assert_equal(str(p1_view.get("card_key", "")), SchemaScript.HIDDEN_SET_CARD_KEY, "P1 must see hidden Set card placeholder")
	assert_equal(str(p1_view.get("card_instance_id", "")), "HIDDEN_C2", "P1 must not see real enemy instance id")
	var p1_details: Dictionary = p1_view.get("details", {})
	assert_true(not p1_details.has("ap_cost"), "ap_cost must be stripped in P1 view")
	assert_true(not p1_details.has("ap_spent"), "ap_spent must be stripped in P1 view")
	assert_true(not p1_details.has("ap_before"), "ap_before must be stripped in P1 view")
	assert_true(not p1_details.has("ap_after"), "ap_after must be stripped in P1 view")
	assert_true(not p1_details.has("atk") and not p1_details.has("hp"), "Stats must be stripped on hidden Set card")

	var p2_view: Dictionary = RedactorScript.redact_event(raw_set_event, SchemaScript.ViewMode.P2)
	assert_equal(str(p2_view.get("card_key", "")), "Blood Offering", "P2 owner must still see own Set card")
	assert_true(not (p2_view.get("details", {}) as Dictionary).has("ap_cost"), "Dynamic AP keys are stripped from history even for owner")

	var god_view: Dictionary = RedactorScript.redact_event(raw_set_event, SchemaScript.ViewMode.GOD)
	assert_equal(str(god_view.get("card_key", "")), "Blood Offering", "GOD view sees real Set card")
	assert_equal(int(god_view.get("details", {}).get("ap_cost", 0)), 7, "GOD view retains full event data")


func test_redactor_public_mode_hides_both_players_secrets() -> void:
	var raw_snapshot: Dictionary = {
		"p1": {"ap": 3, "hand": [{"card": "Sabina"}], "curse_queue": {"order": ["BLINDNESS"], "index": 0}},
		"p2": {"ap": 4, "hand": [{"card": "Jarri"}, {"card": "Elel"}]},
		"board": [
			{"slot": "A1", "card": "Sabina", "owner": 1, "face_down": true, "atk": 3, "hp": 3},
			{"slot": "D4", "card": "Jarri", "owner": 2, "face_down": false, "atk": 2, "hp": 4},
		],
	}

	var public_snap: Dictionary = RedactorScript.redact_snapshot(raw_snapshot, SchemaScript.ViewMode.PUBLIC)
	assert_equal((public_snap["p1"]["hand"] as Array).size(), 0, "PUBLIC view must hide P1 hand")
	assert_equal(int(public_snap["p1"]["hand_count"]), 1, "PUBLIC view keeps P1 hand_count")
	assert_equal((public_snap["p2"]["hand"] as Array).size(), 0, "PUBLIC view must hide P2 hand")
	assert_equal(int(public_snap["p2"]["hand_count"]), 2, "PUBLIC view keeps P2 hand_count")
	assert_true(not public_snap["p1"].has("curse_queue"), "PUBLIC view hides private curse queue")
	assert_equal(str(public_snap["board"][0]["card"]), SchemaScript.HIDDEN_SET_CARD_KEY, "PUBLIC view hides P1 face-down card")
	assert_equal(str(public_snap["board"][1]["card"]), "Jarri", "PUBLIC view shows face-up card")


func test_redactor_remembers_publicly_revealed_card_on_flip_down() -> void:
	var events: Array[Dictionary] = [
		SchemaScript.create_event(1, 0, 1.0, 1, 2, 2, SchemaScript.PHASE_MAIN, "play_card", "Jarri", "P_2_Jarri_1", SchemaScript.VISIBILITY_PUBLIC, {"slot": "B3", "is_face_down": false}),
		SchemaScript.create_event(2, 0, 2.0, 2, 2, 2, SchemaScript.PHASE_MAIN, "flip_down", "Jarri", "P_2_Jarri_1", SchemaScript.VISIBILITY_SLOT_ONLY, {"slot": "B3", "is_face_down": true}),
		SchemaScript.create_event(3, 0, 3.0, 2, 2, 2, SchemaScript.PHASE_MAIN, "flip_down", "Vodnik", "P_2_Vodnik_1", SchemaScript.VISIBILITY_SLOT_ONLY, {"slot": "C3", "is_face_down": true}),
	]
	var redacted_for_p1: Array[Dictionary] = RedactorScript.redact_event_list(events, SchemaScript.ViewMode.P1)
	assert_equal(str(redacted_for_p1[1]["card_key"]), "Jarri", "Previously face-up card stays remembered on flip_down")
	assert_equal(str(redacted_for_p1[2]["card_key"]), SchemaScript.HIDDEN_SET_CARD_KEY, "Never-revealed card stays masked on flip_down")


func test_live_join_bundle_returns_current_snapshot_and_history() -> void:
	var stream: StreamScript = StreamScript.new()
	stream.reset("live_join_test")
	var turn1_snap: Dictionary = {"p1": {"ap": 1, "hand": [{"card": "Sabina"}]}, "p2": {"ap": 0, "hand": [{"card": "Jarri"}]}, "board": []}
	stream.emit_event(1, 1, 1, SchemaScript.PHASE_TURN_START, "turn_start", "", "", SchemaScript.VISIBILITY_PUBLIC, {}, turn1_snap)
	stream.emit_event(1, 1, 1, SchemaScript.PHASE_MAIN, "play_card", "Sabina", "P_1_Sabina_1", SchemaScript.VISIBILITY_PUBLIC, {"slot": "A2"})
	var live_snap: Dictionary = {
		"p1": {"ap": 0, "hand": []},
		"p2": {"ap": 0, "hand": [{"card": "Jarri"}]},
		"board": [{"slot": "A2", "card": "Sabina", "owner": 1, "face_down": false, "atk": 3, "hp": 3}],
	}
	stream.update_latest_snapshot(live_snap)

	var bundle: Dictionary = stream.get_live_join_bundle(SchemaScript.ViewMode.P1)
	assert_equal(int(bundle.get("joined_at_round", 0)), 1, "Live join should report current round")
	assert_equal(int(bundle.get("last_event_id", 0)), 2, "Live join should report latest event id")
	assert_equal((bundle["snapshot"]["board"] as Array).size(), 1, "Live join sends immediate current board snapshot")
	assert_equal((bundle["snapshot"]["p2"]["hand"] as Array).size(), 0, "Live join redacts enemy hand in P1 view")
	assert_equal((bundle["history"] as Array).size(), 2, "Live join sends silent redacted history list")


func test_delayed_and_broadcast_join_respect_turn_delay() -> void:
	var stream: StreamScript = StreamScript.new()
	stream.reset("delay_test")
	for round_num in range(1, 11):
		var snap: Dictionary = {"round_marker": round_num, "p1": {"hand": []}, "p2": {"hand": []}, "board": []}
		stream.emit_event(round_num, 1, 1, SchemaScript.PHASE_TURN_START, "turn_start", "", "", SchemaScript.VISIBILITY_PUBLIC, {}, snap)

	var delayed_bundle: Dictionary = stream.get_delayed_join_bundle(SchemaScript.SpectatorDelayMode.DELAYED, SchemaScript.ViewMode.PUBLIC)
	assert_equal(int(delayed_bundle["joined_at_round"]), 7, "Delayed 3T at round 10 must show round 7")
	assert_equal(int(delayed_bundle["snapshot"]["round_marker"]), 7, "Delayed snapshot must match round 7 keyframe")
	assert_equal((delayed_bundle["history"] as Array).size(), 7, "Delayed history must stop at round 7")

	var broadcast_bundle: Dictionary = stream.get_delayed_join_bundle(SchemaScript.SpectatorDelayMode.BROADCAST, SchemaScript.ViewMode.PUBLIC)
	assert_equal(int(broadcast_bundle["joined_at_round"]), 2, "Broadcast 8T at round 10 must show round 2")
	assert_equal(int(broadcast_bundle["snapshot"]["round_marker"]), 2, "Broadcast snapshot must match round 2 keyframe")


func test_owner_disambiguation_handles_mirror_lp_emperors() -> void:
	var p1_label: String = SchemaScript.format_disambiguated_card_name("Emperor of Lost Paradise", 1, true)
	var p2_label: String = SchemaScript.format_disambiguated_card_name("Emperor of Lost Paradise", 2, true)
	assert_equal(p1_label, "Emperor of Lost Paradise [P1]", "Mirror P1 emperor appends [P1]")
	assert_equal(p2_label, "Emperor of Lost Paradise [P2]", "Mirror P2 emperor appends [P2]")
	assert_equal(SchemaScript.format_owner_badge(1, SchemaScript.ViewMode.P1), "YOU • P1", "P1 badge in P1 view")
	assert_equal(SchemaScript.format_owner_badge(2, SchemaScript.ViewMode.P1), "OPP • P2", "P2 badge in P1 view")
	assert_equal(SchemaScript.format_owner_badge(2, SchemaScript.ViewMode.GOD), "P2", "GOD view uses seat-stable badge")


func test_combat_stat_change_masks_hidden_defender_stats() -> void:
	var raw_attack: Dictionary = SchemaScript.create_event(
		20,
		0,
		30.0,
		4,
		1,
		1,
		SchemaScript.PHASE_COMBAT,
		"attack",
		"Sabina",
		"P_1_Sabina_1",
		SchemaScript.VISIBILITY_PUBLIC,
		{
			"attacker": SchemaScript.create_stat_change("A2", 1, "Sabina", 3, 3, 3, 0, true, false),
			"defender": {
				"slot": "B2",
				"owner_id": 2,
				"card_key": "Vodnik",
				"face_down": true,
				"atk_before": 2,
				"atk_after": 2,
				"hp_before": 4,
				"hp_after": 1,
				"died": false,
			},
		}
	)
	var p1_view: Dictionary = RedactorScript.redact_event(raw_attack, SchemaScript.ViewMode.P1)
	var defender_info: Dictionary = p1_view["details"]["defender"]
	assert_equal(str(defender_info["card_key"]), SchemaScript.HIDDEN_SET_CARD_KEY, "Hidden defender key masked")
	assert_true(not defender_info.has("hp_before") and not defender_info.has("hp_after"), "Hidden defender HP masked")
	var attacker_info: Dictionary = p1_view["details"]["attacker"]
	assert_equal(int(attacker_info["hp_before"]), 3, "Attacker before HP retained")
	assert_equal(int(attacker_info["hp_after"]), 0, "Attacker after HP retained")
	assert_true(bool(attacker_info["died"]), "Attacker died flag retained")
