extends Node

const GameConstantsRef := preload("res://Shared/CardManager/GameConstants.gd")

var card_manager: Node2D
@onready var game_board_reference: Node = $"../../GameBoard"
var emperor_position: Array[Node] = [null, null] # Explicitly typed array
var player_hand_reference: Array = [null, null]
var battle_manager: Node

func _ready() -> void:
	if not OS.has_feature("server"):
		var p1_hand = get_node_or_null("%PlayerHand")
		var p2_hand = get_node_or_null("%EnemyHand")
		player_hand_reference = [p1_hand, p2_hand]
	else:
		battle_manager = $"../../BattleManager"

func initialize(manager: Node2D, board: Node2D) -> void:
	card_manager = manager
	game_board_reference = board


func is_headless_simulation() -> bool:
	if ConnectionManager.is_dedicated_server:
		return true
	return is_instance_valid(card_manager) and card_manager.get("is_headless_manager") == true

func move_card_to_slot(card: Node2D, target_slot: Node2D) -> void:
	if card.card_is_in_slot != null:
		# Clear the current slot
		var current_slot = card.card_is_in_slot
		current_slot.is_occupied = false
		current_slot.card_in_slot = null

		# Update the card's position and references
		card.card_is_in_slot = target_slot
		if is_headless_simulation():
			card.global_position = target_slot.global_position
		else:
			animate_card_board_glide(card, current_slot, target_slot, 0.32, 12)

		# Mark the new slot as occupied
		target_slot.is_occupied = true
		target_slot.card_in_slot = card
		
		# Special case for emperor cards
		var card_data = card.get_current_card_data_dict()
		if card_data["type"] == 0: # Emperor
			var player_idx = 0 if card.is_player_card else 1
			# On Server use battle_manager.current_player_id if needed, but local index logic is safer for shared code
			card_manager.emperor_position[player_idx] = target_slot
			if not GameConstantsRef.silent_simulation: print("Emperor moved to: ", target_slot.name) 
		if not is_headless_simulation():
			card_manager.reset_all_slot_overlays()
			# We use GameConstants.TriggerSource.PLAYER_CHOICE (0) as the source.
		if card.has_method("use_action"):
			card.use_action(card.ActionType.MOVE, 0)
		if not GameConstantsRef.silent_simulation: print("Updating movement maps for card: ", card.name)
		card_manager.board_state.precompute_all_movement_maps()

func swap_card_positions(card1: Node2D, card2: Node2D) -> void:
	var slot1 = card1.card_is_in_slot
	var slot2 = card2.card_is_in_slot
	
	if slot1 == null or slot2 == null: return
		
	if not card2.can_perform_action(card2.ActionType.MOVE):
		if not is_headless_simulation():
			card_manager.reset_all_slot_overlays()
		return
	
	var card1_data = card1.get_current_card_data_dict()
	var card2_data = card2.get_current_card_data_dict()
	
	if card1_data["type"] == 2 or card2_data["type"] == 2: return # No Ploy Swap
	
	var adjacent = card_manager.placement.is_adjacent(slot1, slot2)
	
	if adjacent:
		# Emperor Logic for Swaps
		if card1_data["type"] == 0:
			var idx = 0 if card1.is_player_card else 1
			card_manager.emperor_position[idx] = slot2
		if card2_data["type"] == 0:
			var idx = 0 if card2.is_player_card else 1
			card_manager.emperor_position[idx] = slot1

		perform_direct_swap(card1, card2, slot1, slot2)
	else:
		if not is_headless_simulation():
			card_manager.reset_all_slot_overlays()
		return
	if not is_headless_simulation():
		card_manager.reset_all_slot_overlays()
	card_manager.board_state.precompute_all_movement_maps()

func perform_direct_swap(card1: Node2D, card2: Node2D, slot1: Node2D, slot2: Node2D) -> void:
	slot1.is_occupied = false
	slot1.card_in_slot = null
	slot2.is_occupied = false
	slot2.card_in_slot = null

	card1.card_is_in_slot = slot2
	slot2.is_occupied = true
	slot2.card_in_slot = card1

	card2.card_is_in_slot = slot1
	slot1.is_occupied = true
	slot1.card_in_slot = card2

	if is_headless_simulation():
		card1.global_position = slot2.global_position
		card2.global_position = slot1.global_position
	else:
		animate_card_board_glide(card1, slot1, slot2, 0.34, 13)
		animate_card_board_glide(card2, slot2, slot1, 0.34, 12)

	card1.use_action(card1.ActionType.MOVE, 0) # Assuming 0 is PLAYER_CHOICE enum value
	card2.use_action(card2.ActionType.MOVE, 0)
	card1.set_meta("original_y", slot2.global_position.y)
	card2.set_meta("original_y", slot1.global_position.y)
	card1.state_machine.transition_to(card1.state_machine.State.ON_BOARD_IDLE, {})
	card2.state_machine.transition_to(card2.state_machine.State.ON_BOARD_IDLE, {})
	card_manager.board_state.precompute_all_movement_maps()


func animate_card_board_glide(card: Node2D, origin_slot: Node2D, target_slot: Node2D, duration: float, travel_z_index: int) -> void:
	if not is_instance_valid(card) or not is_instance_valid(target_slot):
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.play_sfx("move", 0.0, randf_range(0.95, 1.05), 80)
	if "is_animating_move" in card:
		card.is_animating_move = true
	if card.has_method("set_board_lift_visual"):
		card.set_board_lift_visual(false, true)
	if is_instance_valid(origin_slot) and card_manager != null and card_manager.client_event_handler != null:
		if card_manager.client_event_handler.has_method("play_move_trail_puff"):
			card_manager.client_event_handler.play_move_trail_puff(origin_slot)

	var base_scale := Vector2(0.5, 0.5)
	var lifted_scale := Vector2(0.545, 0.545)
	card.z_index = travel_z_index
	card.set_meta("original_y", target_slot.global_position.y)

	var move_tween := card.create_tween()
	move_tween.set_parallel(true)
	move_tween.tween_property(card, "global_position", target_slot.global_position, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	move_tween.tween_property(card, "scale", lifted_scale, duration * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	move_tween.tween_property(card, "scale", base_scale, duration * 0.55).set_delay(duration * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	move_tween.chain().tween_callback(func() -> void:
		if not is_instance_valid(card):
			return
		card.scale = base_scale
		card.z_index = 1
		if "is_animating_move" in card:
			card.is_animating_move = false
		if card_manager != null and card_manager.client_event_handler != null and card_manager.client_event_handler.has_method("refresh_all_board_lift_visuals"):
			card_manager.client_event_handler.refresh_all_board_lift_visuals()
	)
	
func place_card_in_slot(card: Node2D, slot: Node2D, skip_place_animation: bool = false) -> void:
	# 1. Update Hierarchy
	if card.get_parent() != card_manager:
		card.get_parent().remove_child(card)
		card_manager.add_child(card)
	
	# 2. Update Position & Transform
	card.global_position = slot.global_position
	# CRITICAL: Reset transform to ensure animations play correctly
	card.rotation = 0.0 
	card.skew = 0.0
	card.scale = Vector2(0.5, 0.5) 
	
	# 3. Data Links & Metadata
	card.set_meta("original_y", card.position.y)
	card.card_is_in_slot = slot
	
	# --- Snare vs Unit Logic ---
	var is_snare = false
	if card.has_method("get_current_card_data_dict"):
		var d = card.get_current_card_data_dict()
		if d.get("type") == 2 and d.get("subtype") == "Snare": # 2 is PLOY
			is_snare = true

	if is_snare:
		slot.snare_in_slot = card
		if not GameConstantsRef.silent_simulation: print("CMSys: Placed Snare '", card.name, "' in ", slot.name)
	else:
		slot.is_occupied = true
		slot.card_in_slot = card

	# --- Emperor Logic ---
	if card.has_method("get_current_card_data_dict"):
		var data = card.get_current_card_data_dict()
		if data.get("type") == 0: 
			var index = 0 if card.is_player_card else 1
			card_manager.emperor_position[index] = slot
			if not GameConstantsRef.silent_simulation: print("CMSys: Updated Emperor Position for index ", index, " to ", slot.name)

	# 4. Play Animation
	if card.has_node("AnimationPlayer"):
		var anim = card.get_node("AnimationPlayer")
		anim.stop() # Stop any previous hand/hover animations
		if skip_place_animation:
			# Ensure no leftover perspective skew from hand/flip/place tracks when skipping sky-drop.
			# Keep TypeImage at its upright board rotation (PI) and ensure owner indicator bar is visible.
			card.skew = 0.0
			for part_name in ["CardImage", "CardOutline", "CardBackImage"]:
				var part_node := card.get_node_or_null(part_name) as Node2D
				if part_node != null:
					part_node.skew = 0.0
					part_node.rotation = 0.0
			if card.has_method("apply_board_indicator_pose"):
				card.apply_board_indicator_pose()
		elif anim.has_animation("CardAnimations/place_on_board"):
			anim.play("CardAnimations/place_on_board")
		else:
			if not GameConstantsRef.silent_simulation: print("CMSys: 'place_on_board' animation missing on ", card.name)

	# 5. Visuals
	card._update_visual_state() 
	card_manager.board_state.precompute_all_movement_maps()

func reset_all_card_actions() -> void:
	for card in get_tree().get_nodes_in_group("Cards"):
		if card.is_player_card and card.card_is_in_slot != null:
			card.reset_action()

	card_manager.board_state.clear_all_movement_maps()
	card_manager.board_state.precompute_all_movement_maps()
