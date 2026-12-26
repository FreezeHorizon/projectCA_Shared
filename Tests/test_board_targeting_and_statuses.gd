extends SceneTree

## Headless unit tests for status-aware & Taunt-aware BoardStateManager targeting.
## Run: godot --headless --path . -s res://Shared/Tests/test_board_targeting_and_statuses.gd

var passed_count: int = 0
var failed_count: int = 0


class MockSlotData extends RefCounted:
	var slot_name: StringName
	var grid_position: Vector2i

	func _init(new_name: StringName, new_pos: Vector2i) -> void:
		slot_name = new_name
		grid_position = new_pos


class MockSlot extends Node2D:
	var data: MockSlotData
	var is_occupied: bool = false
	var card_in_slot: BaseCard = null

	func setup(new_name: StringName, new_pos: Vector2i) -> void:
		name = String(new_name)
		data = MockSlotData.new(new_name, new_pos)


class MockPlacement extends Node:
	var slots_by_pos: Dictionary = {}

	func calculate_manhattan_distance(slot_a: Node2D, slot_b: Node2D) -> int:
		var delta: Vector2i = slot_a.data.grid_position - slot_b.data.grid_position
		return absi(delta.x) + absi(delta.y)

	func get_reachable_tiles(start_slot: Node2D, move_range: int) -> Array:
		var reachable: Array = []
		for pos_key in slots_by_pos.keys():
			var candidate: Node2D = slots_by_pos[pos_key]
			if candidate == start_slot or candidate.is_occupied:
				continue
			var dist: int = calculate_manhattan_distance(start_slot, candidate)
			if dist > 0 and dist <= move_range:
				reachable.append({"slot": candidate, "distance": dist})
		return reachable


class MockCard extends BaseCard:
	pass


class MockCardManager extends Node2D:
	var placement: MockPlacement = MockPlacement.new()


func _init() -> void:
	call_deferred("run_all_tests")


func assert_true(condition: bool, test_name: String, detail: String = "") -> void:
	if condition:
		passed_count += 1
		print("[PASS] %s" % test_name)
	else:
		failed_count += 1
		print("[FAIL] %s%s" % [test_name, (" — " + detail) if not detail.is_empty() else ""])


func create_unit(unit_name: String, is_player: bool, slot: MockSlot) -> BaseCard:
	var unit := MockCard.new()
	unit.name = unit_name
	unit.is_player_card = is_player
	unit.card_type_enum = GameConstants.CardType.HERO
	unit.base_attack = 3
	unit.current_attack = 3
	unit.base_health = 5
	unit.current_health = 5
	unit.current_move_range = 1
	unit.current_attack_range = 1
	unit.is_face_down = false
	unit.has_move_action_available = true
	unit.has_attack_action_available = true
	unit.attacks_remaining = 1
	unit.card_is_in_slot = slot
	slot.is_occupied = true
	slot.card_in_slot = unit
	unit.add_to_group("AllCards")
	return unit


func run_all_tests() -> void:
	var test_root := Node2D.new()
	root.add_child(test_root)

	var card_manager := MockCardManager.new()
	test_root.add_child(card_manager)
	card_manager.add_child(card_manager.placement)

	var board_state := BoardStateManager.new()
	test_root.add_child(board_state)
	board_state.initialize(card_manager, test_root)

	# Build a compact 3x2 grid:
	# (0,0)=A1  (1,0)=B1  (2,0)=C1
	# (0,1)=A2  (1,1)=B2  (2,1)=C2
	var slots: Dictionary = {}
	var coords := {
		"A1": Vector2i(0, 0), "B1": Vector2i(1, 0), "C1": Vector2i(2, 0),
		"A2": Vector2i(0, 1), "B2": Vector2i(1, 1), "C2": Vector2i(2, 1),
	}
	for slot_key in coords.keys():
		var slot := MockSlot.new()
		slot.setup(StringName(slot_key), coords[slot_key])
		slot.add_to_group("CardSlots")
		test_root.add_child(slot)
		slots[slot_key] = slot
		card_manager.placement.slots_by_pos[coords[slot_key]] = slot

	# Ally at B2; enemies at B1 (non-Taunt) and A2 (Taunt candidate); C2 empty for movement
	var ally := create_unit("P_1_Ally_1", true, slots["B2"])
	var enemy_normal := create_unit("P_2_Normal_1", false, slots["B1"])
	var enemy_taunt := create_unit("P_2_Taunt_2", false, slots["A2"])
	card_manager.add_child(ally)
	card_manager.add_child(enemy_normal)
	card_manager.add_child(enemy_taunt)

	# 1. Baseline: no statuses -> can move to C2 and attack both B1 and A2
	board_state.precompute_all_movement_maps()
	assert_true(
		board_state.movement_map[ally.name].has("C2") and board_state.attack_map[ally.name].has("B1") and board_state.attack_map[ally.name].has("A2"),
		"Baseline unit has both move and both adjacent enemy attack targets"
	)

	# 2. Paralyzed -> no move, no attack
	ally.synced_status_ids = [GameConstants.StatusType.PARALYZED]
	board_state.precompute_all_movement_maps()
	assert_true(
		board_state.movement_map[ally.name].is_empty() and board_state.attack_map[ally.name].is_empty(),
		"Paralyzed unit has zero move and zero attack options"
	)

	# 3. Grounded -> no move, still can attack
	ally.synced_status_ids = [GameConstants.StatusType.GROUNDED]
	board_state.precompute_all_movement_maps()
	assert_true(
		board_state.movement_map[ally.name].is_empty() and not board_state.attack_map[ally.name].is_empty(),
		"Grounded unit has zero move options but retains attack options"
	)

	# 4. Blindness -> can move, zero attack
	ally.synced_status_ids = [GameConstants.StatusType.BLINDNESS]
	board_state.precompute_all_movement_maps()
	assert_true(
		not board_state.movement_map[ally.name].is_empty() and board_state.attack_map[ally.name].is_empty(),
		"Blinded unit retains move options but has zero attack options"
	)

	# 5. Slumber -> zero move & zero attack; removing Slumber (wake on damage) restores both immediately
	ally.synced_status_ids = [GameConstants.StatusType.SLUMBER]
	board_state.precompute_all_movement_maps()
	var blocked_while_asleep: bool = board_state.movement_map[ally.name].is_empty() and board_state.attack_map[ally.name].is_empty()
	ally.synced_status_ids = []
	board_state.precompute_all_movement_maps()
	var restored_after_wake: bool = board_state.movement_map[ally.name].has("C2") and board_state.attack_map[ally.name].has("B1")
	assert_true(
		blocked_while_asleep and restored_after_wake,
		"Slumber blocks move & attack and waking immediately restores pointers"
	)

	# 6. Taunt -> only Taunt enemy (A2) is targetable; non-Taunt enemy (B1) is excluded
	enemy_taunt.synced_status_ids = [GameConstants.StatusType.TAUNT]
	board_state.precompute_all_movement_maps()
	assert_true(
		board_state.attack_map[ally.name].has("A2") and not board_state.attack_map[ally.name].has("B1"),
		"Taunt restricts attack pointers to only Taunt enemies in range"
	)

	# 7. Ignore Taunt -> both enemies targetable again
	ally.synced_status_ids = [GameConstants.StatusType.IGNORE_TAUNT]
	board_state.precompute_all_movement_maps()
	assert_true(
		board_state.attack_map[ally.name].has("A2") and board_state.attack_map[ally.name].has("B1"),
		"Ignore Taunt allows targeting non-Taunt enemies even when Taunt is in range"
	)

	# 8. Invisibility -> invisible enemy (B1) is not targetable
	ally.synced_status_ids = []
	enemy_taunt.synced_status_ids = []
	enemy_normal.synced_status_ids = [GameConstants.StatusType.INVISIBILITY]
	board_state.precompute_all_movement_maps()
	assert_true(
		not board_state.attack_map[ally.name].has("B1") and board_state.attack_map[ally.name].has("A2"),
		"Invisibility hides enemy unit from attack pointers"
	)

	# 9. Summoned units (ENTER with GAME_RULE, e.g. Mirror Familiars / Satan's Demon) must exhaust actions
	var summoned_token := create_unit("P_1_Mirror_Familiars_1", true, slots["C2"])
	summoned_token.has_move_action_available = true
	summoned_token.has_attack_action_available = true
	summoned_token.has_flip_action_available = true
	summoned_token.use_action(BaseCard.ActionType.ENTER, GameConstants.TriggerSource.GAME_RULE)
	assert_true(
		not summoned_token.has_move_action_available
		and not summoned_token.has_attack_action_available
		and not summoned_token.has_flip_action_available,
		"ENTER triggered by GAME_RULE exhausts move, attack, and flip actions on summoned tokens"
	)
	var token_data: Dictionary = summoned_token.get_current_card_data_dict()
	assert_true(
		token_data.get("can_move", true) == false
		and token_data.get("can_attack", true) == false
		and token_data.get("can_flip", true) == false
		and token_data.get("has_action_available", true) == false,
		"get_current_card_data_dict reports exhausted action flags including can_flip for summoned tokens"
	)

	# 10. Effect-triggered MOVE still does not consume the unit's own turn action budget
	var pushed_unit := create_unit("P_1_Pushed_1", true, slots["C1"])
	pushed_unit.has_move_action_available = true
	pushed_unit.has_attack_action_available = true
	pushed_unit.has_flip_action_available = true
	pushed_unit.use_action(BaseCard.ActionType.MOVE, GameConstants.TriggerSource.EFFECT_ALLY)
	assert_true(
		pushed_unit.has_move_action_available and pushed_unit.has_attack_action_available,
		"Effect-triggered MOVE still preserves the unit's own action budget"
	)

	print("=== Board Targeting & Status Tests Complete: %d passed, %d failed ===" % [passed_count, failed_count])
	quit(0 if failed_count == 0 else 1)
