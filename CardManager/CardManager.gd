class_name CardManager extends Node2D

signal card_drag_placement_attempted(dragged_card_node: BaseCard, target_slot_node: Node2D)
signal spell_drag_cast_attempted(dragged_spell_card: BaseCard, target_slot_node: Node2D, is_in_cast_zone: bool)
signal board_unit_drag_move_attempted(dragged_unit: BaseCard, target_slot_node: Node2D)
signal board_unit_drag_attack_attempted(attacking_unit: BaseCard, defending_unit: BaseCard)

const SPELL_CAST_Y_THRESHOLD: float = 540.0
## Higher = snappier. Lower = heavier, more "weighted" drag that settles behind the cursor.
const DRAG_FOLLOW_SHARPNESS: float = 11.0
const DRAG_MAX_TILT: float = 0.16
const DRAG_TILT_PER_PIXEL_SPEED: float = 0.00035
## Board unit drags feel tighter/stronger and stay tethered to reachable move/attack tiles.
const BOARD_DRAG_FOLLOW_SHARPNESS: float = 20.0
const BOARD_DRAG_MAX_TILT: float = 0.08
const BOARD_DRAG_SLOT_HALF_EXTENTS := Vector2(56.0, 68.0)
const BOARD_DRAG_OVERSHOOT_FACTOR: float = 0.12
const BOARD_DRAG_MAX_OVERSHOOT_PX: float = 18.0

# Core game state variables
var screen_size:Vector2
var card_being_dragged: BaseCard
var board_unit_being_dragged: BaseCard = null
var is_hovering_on_card:bool
var player_hand_reference:Node2D
var game_board_reference:Node2D
var emperor_position: Array[Node] = [null, null]
var client_event_handler: Node
# References to subsystems
var movement: Node
var board_state: Node
var placement: Node
var selection: Node
var mulligan_manager: Control
var input_manager 
var input_locked: bool = false

# Initialize components
func _ready() -> void:
	# These are direct children of CardManager, so no path prefix needed
	movement = get_node_or_null("CardMovementSystem")
	board_state = get_node_or_null("BoardStateManager")
	placement = get_node_or_null("PlacementValidator")
	
	# Client Side Logic
	if not OS.has_feature("server"):
		# 1. Selection is a DIRECT CHILD of CardManager
		selection = get_node_or_null("CardSelectionManager") 
		print("DEBUG: Searching for CardSelectionManager...")
		var test_node = get_node_or_null("CardSelectionManager")
		print("DEBUG: Found: ", test_node)
		selection = test_node
		# 2. GameBoard is a SIBLING of CardManager
		game_board_reference = get_node_or_null("../GameBoard")
		client_event_handler = get_node("..")
		# 3. These are CHILDREN OF GAMEBOARD (Sibling -> Child)
		if not client_event_handler:
			printerr("CardManager: Could not find Client_EventHandler (Parent)!")
		else:
			print("CardManager: Found Client_EventHandler: ", client_event_handler.name)
		if game_board_reference:
			mulligan_manager = game_board_reference.get_node_or_null("MulliganManager")
			player_hand_reference = game_board_reference.get_node_or_null("PlayerHand")
			input_manager = game_board_reference.get_node_or_null("InputManager")
		if not client_event_handler:
			printerr("Client CardManager: Could not find ClientEventHandler!")

		# 4. Connect Signals (Only if input_manager was found)
		if input_manager:
			input_manager.connect("left_mouse_button_released", Callable(self, "on_left_click_released"))
			input_manager.connect("left_mouse_button_clicked", Callable(self, "left_mouse_button_clicked"))
		
		screen_size = get_viewport_rect().size

	# Initialize subsystems and pass references
	initialize_subsystems()

# Initialize all subsystems with necessary references
func initialize_subsystems() -> void:
	# Shared subsystems (Movement, BoardState, Placement) are always valid
	if movement: movement.initialize(self, game_board_reference)
	if board_state: board_state.initialize(self, game_board_reference)
	if placement: placement.initialize(self, game_board_reference)
	
	# Client-only subsystem
	if selection: 
		selection.initialize(self, game_board_reference)

	# Initialize board state
	if board_state:
		board_state.movement_map = {}

# Update dragged card position to follow the mouse cursor



func _process(delta: float) -> void:
	if not OS.has_feature("server"):
		if card_being_dragged:
			var mouse_pos:Vector2 = get_global_mouse_position()
			# Ensure card stays within screen boundaries
			var target_position := Vector2(clamp(mouse_pos.x,0,screen_size.x), clamp(mouse_pos.y,0,screen_size.y))
			# Heavy drag: card eases toward the cursor and tilts with horizontal speed.
			var follow_weight: float = 1.0 - exp(-DRAG_FOLLOW_SHARPNESS * delta)
			var previous_position: Vector2 = card_being_dragged.position
			card_being_dragged.position = previous_position.lerp(target_position, follow_weight)
			var horizontal_speed: float = (card_being_dragged.position.x - previous_position.x) / maxf(delta, 0.0001)
			var target_tilt: float = clampf(horizontal_speed * DRAG_TILT_PER_PIXEL_SPEED, -DRAG_MAX_TILT, DRAG_MAX_TILT)
			card_being_dragged.rotation = lerpf(card_being_dragged.rotation, target_tilt, follow_weight)
			if card_being_dragged.card_type_enum == GameConstants.CardType.SPELL and client_event_handler and client_event_handler.has_method("update_spell_cast_indicator"):
				client_event_handler.update_spell_cast_indicator(card_being_dragged, mouse_pos.y <= SPELL_CAST_Y_THRESHOLD)
			elif card_being_dragged.card_type_enum == GameConstants.CardType.ARTIFACT and client_event_handler and client_event_handler.has_method("update_artifact_equip_indicator"):
				client_event_handler.update_artifact_equip_indicator(card_being_dragged)
			elif client_event_handler and client_event_handler.has_method("update_drag_hover_slot"):
				# Use the card's visual position so the highlighted tile always matches where the card drops.
				var hovered_slot: Node2D = raycast_check_for_card_slot_at(card_being_dragged.global_position)
				var slot_blocked: bool = placement.is_slot_occupied_by_living_unit(hovered_slot) if (is_instance_valid(placement) and is_instance_valid(hovered_slot)) else (is_instance_valid(hovered_slot) and hovered_slot.is_occupied)
				if is_instance_valid(hovered_slot) and hovered_slot.is_highlighted and not slot_blocked:
					client_event_handler.update_drag_hover_slot(hovered_slot)
				else:
					client_event_handler.update_drag_hover_slot(null)
		elif is_instance_valid(board_unit_being_dragged):
			var mouse_pos: Vector2 = get_global_mouse_position()
			var bounded_mouse_pos := Vector2(clamp(mouse_pos.x, 0, screen_size.x), clamp(mouse_pos.y, 0, screen_size.y))
			var target_position: Vector2 = clamp_board_drag_position(board_unit_being_dragged, bounded_mouse_pos)
			if client_event_handler and client_event_handler.has_method("update_board_drag_ghost_position"):
				client_event_handler.update_board_drag_ghost_position(target_position, delta, BOARD_DRAG_FOLLOW_SHARPNESS, DRAG_TILT_PER_PIXEL_SPEED, BOARD_DRAG_MAX_TILT)
			if client_event_handler and client_event_handler.has_method("update_board_drag_visuals"):
				var hovered_slot: Node2D = raycast_check_for_card_slot()
				var hover_mode: String = ""
				if is_instance_valid(hovered_slot) and hovered_slot.is_highlighted:
					if hovered_slot.attack_circle.visible and hovered_slot.is_occupied and is_instance_valid(hovered_slot.card_in_slot):
						hover_mode = "attack"
					elif hovered_slot.move_circle.visible and hovered_slot != board_unit_being_dragged.card_is_in_slot:
						hover_mode = "move"
				client_event_handler.update_board_drag_visuals(board_unit_being_dragged, hovered_slot if hover_mode != "" else null, hover_mode)

# Handle mouse release events - primarily for finishing card drags
func on_left_click_released():
	if is_instance_valid(board_unit_being_dragged):
		finish_board_unit_drag()
		return
	if card_being_dragged: # Check if card_being_dragged is valid
		var card_that_was_dragged: BaseCard = card_being_dragged
		var target_slot: Node2D
		if card_that_was_dragged.card_type_enum == GameConstants.CardType.SPELL:
			target_slot = raycast_check_for_card_slot()
		else:
			# Match the release drop to the dragged card's visual position (what was highlighted),
			# preventing fast mouse flicks from dropping onto a different tile than the one shown.
			target_slot = raycast_check_for_card_slot_at(card_that_was_dragged.global_position)
		var target_slot_name_str: String
		if is_instance_valid(target_slot):
			target_slot_name_str = target_slot.name
		else:
			target_slot_name_str = "None"
		print("CardManager: Drag released for ", card_that_was_dragged.name, ". Target slot: ", target_slot_name_str)
		
		# Clear the reference for the next drag
		card_being_dragged = null
		card_that_was_dragged.rotation = 0.0
		if client_event_handler and client_event_handler.has_method("on_card_drag_ended"):
			client_event_handler.on_card_drag_ended(card_that_was_dragged)

		if card_that_was_dragged.card_type_enum == GameConstants.CardType.SPELL:
			if client_event_handler and client_event_handler.has_method("hide_spell_cast_indicator"):
				client_event_handler.hide_spell_cast_indicator()
			var is_in_cast_zone: bool = get_global_mouse_position().y <= SPELL_CAST_Y_THRESHOLD
			emit_signal("spell_drag_cast_attempted", card_that_was_dragged as BaseCard, target_slot, is_in_cast_zone)
		elif card_that_was_dragged.card_type_enum == GameConstants.CardType.ARTIFACT:
			if client_event_handler and client_event_handler.has_method("hide_artifact_equip_indicator"):
				client_event_handler.hide_artifact_equip_indicator()
			emit_signal("card_drag_placement_attempted", card_that_was_dragged as BaseCard, target_slot)
		else:
			emit_signal("card_drag_placement_attempted", card_that_was_dragged as BaseCard, target_slot)
		
		# CardManager no longer decides if it goes back to hand or board. BattleManager does.
		# It also shouldn't directly transition card state here. BattleManager will.
		
		# We can still reset overlays as a general cleanup after a drag interaction.
		#reset_all_slot_overlays()
		card_being_dragged = null # Clear the reference

# Remove all visual overlays from board slots
func reset_all_slot_overlays() -> void:
	if not OS.has_feature("server"):
		for slot in get_tree().get_nodes_in_group("CardSlots"):
			slot.reset_overlays()

# Begin dragging a card if it's in a state that allows dragging
func start_drag(card: Node2D) -> void:
	if input_locked: return
	if OS.has_feature("server"): return # Safety guard
	if player_hand_reference.processing_paused == true: return
	# Check if card can be dragged
	if card.state_machine.can_drag() and not card.state_machine.get_current_state() == card.state_machine.State.MULLIGAN:
		selection.deselect_all_cards()
		print("CardManager: Starting drag for ", card.name)

		# Visual Hand Logic (leave grayed shadow in place so hand stays still while dragging)
		if player_hand_reference and player_hand_reference.has_method("begin_card_drag"):
			player_hand_reference.begin_card_drag(card)
		elif player_hand_reference and player_hand_reference.has_method("remove_card_from_hand"):
			player_hand_reference.remove_card_from_hand(card)
		else:
			print("  ERROR: player_hand_reference missing or invalid")

		# State Logic
		card_being_dragged = card
		card.state_machine.transition_to(card.state_machine.State.DRAGGING, {"trigger_source": GameConstants.TriggerSource.PLAYER_CHOICE})
		if client_event_handler and client_event_handler.has_method("on_card_drag_started"):
			client_event_handler.on_card_drag_started(card)
		
		# Visual Overlays
		reset_all_slot_overlays()
		
		if card.card_type_enum == GameConstants.CardType.SPELL:
			if client_event_handler and client_event_handler.has_method("update_spell_cast_indicator"):
				client_event_handler.update_spell_cast_indicator(card, get_global_mouse_position().y <= SPELL_CAST_Y_THRESHOLD)
		elif card.card_type_enum == GameConstants.CardType.ARTIFACT:
			if client_event_handler and client_event_handler.has_method("update_artifact_equip_indicator"):
				client_event_handler.update_artifact_equip_indicator(card)
		elif client_event_handler:
			# Get Game State for Validation
			var my_id = ConnectionManager.my_player_number
			var my_emp = emperor_position[0]
			var enemy_emp = emperor_position[1]
			
			var p1_arg = my_emp if my_id == 1 else enemy_emp
			var p2_arg = my_emp if my_id == 2 else enemy_emp
			
			placement.display_valid_placements(card, my_id, p1_arg, p2_arg)
		else:
			printerr("CardManager: Cannot display placements - ClientEventHandler is missing!")


func can_start_board_unit_drag(card: BaseCard) -> bool:
	if input_locked or OS.has_feature("server"):
		return false
	if not is_instance_valid(card) or not card.is_player_card or not is_instance_valid(card.card_is_in_slot):
		return false
	if card.current_health <= 0 and card.base_health > 0:
		return false
	if board_state == null:
		return false
	if not board_state.movement_map.has(card.name) or not board_state.attack_map.has(card.name):
		board_state.precompute_unit_options(card)
	var valid_moves: Dictionary = board_state.movement_map.get(card.name, {})
	var valid_attacks: Dictionary = board_state.attack_map.get(card.name, {})
	return (not valid_moves.is_empty()) or (not valid_attacks.is_empty())


func start_board_unit_drag(card: BaseCard) -> void:
	if not can_start_board_unit_drag(card):
		return
	if selection != null:
		selection.deselect_all_cards()
	board_unit_being_dragged = card
	if card.has_method("set_board_lift_visual"):
		card.set_board_lift_visual(false, true)
	# Keep the real card anchored on its origin tile (subtly tinted) while dragging the ghost preview.
	card.modulate = Color(0.75, 0.86, 1.0, 0.65)
	reset_all_slot_overlays()
	if selection != null and selection.has_method("display_valid_actions_for_card"):
		selection.display_valid_actions_for_card(card)
	if client_event_handler != null and client_event_handler.has_method("on_board_drag_started"):
		client_event_handler.on_board_drag_started(card)


func finish_board_unit_drag() -> void:
	var dragged_unit: BaseCard = board_unit_being_dragged
	board_unit_being_dragged = null
	if not is_instance_valid(dragged_unit):
		reset_all_slot_overlays()
		return

	var target_slot: Node2D = raycast_check_for_card_slot()
	var is_valid_attack: bool = false
	var is_valid_move: bool = false
	var target_defender: BaseCard = null

	if is_instance_valid(target_slot) and target_slot.is_highlighted:
		if target_slot.attack_circle.visible and target_slot.is_occupied and is_instance_valid(target_slot.card_in_slot):
			if placement != null and placement.is_enemy_card(dragged_unit, target_slot.card_in_slot):
				is_valid_attack = true
				target_defender = target_slot.card_in_slot as BaseCard
		elif target_slot.move_circle.visible and target_slot != dragged_unit.card_is_in_slot:
			is_valid_move = true

	if client_event_handler != null and client_event_handler.has_method("on_board_drag_ended"):
		client_event_handler.on_board_drag_ended(dragged_unit)

	dragged_unit.modulate = Color.WHITE
	reset_all_slot_overlays()

	if is_valid_attack and is_instance_valid(target_defender):
		emit_signal("board_unit_drag_attack_attempted", dragged_unit, target_defender)
	elif is_valid_move and is_instance_valid(target_slot):
		emit_signal("board_unit_drag_move_attempted", dragged_unit, target_slot)
	elif client_event_handler != null and client_event_handler.has_method("refresh_all_board_lift_visuals"):
		client_event_handler.refresh_all_board_lift_visuals()


## Clamps a dragged board-unit ghost to the union of its origin slot and valid move/attack slots,
## allowing only a slight rubber-band pull past the boundary so dragging feels tethered and grounded.
func clamp_board_drag_position(dragged_unit: BaseCard, raw_mouse_pos: Vector2) -> Vector2:
	var closest_point: Vector2 = raw_mouse_pos
	var shortest_distance_sq: float = INF
	var found_any_slot: bool = false

	for slot in get_tree().get_nodes_in_group("CardSlots"):
		if not is_instance_valid(slot):
			continue
		var is_origin: bool = (slot == dragged_unit.card_is_in_slot)
		if not is_origin and not slot.is_highlighted:
			continue
		found_any_slot = true
		var slot_center: Vector2 = slot.global_position
		var clamped_x: float = clampf(raw_mouse_pos.x, slot_center.x - BOARD_DRAG_SLOT_HALF_EXTENTS.x, slot_center.x + BOARD_DRAG_SLOT_HALF_EXTENTS.x)
		var clamped_y: float = clampf(raw_mouse_pos.y, slot_center.y - BOARD_DRAG_SLOT_HALF_EXTENTS.y, slot_center.y + BOARD_DRAG_SLOT_HALF_EXTENTS.y)
		var candidate_point := Vector2(clamped_x, clamped_y)
		var distance_sq: float = raw_mouse_pos.distance_squared_to(candidate_point)
		if distance_sq < shortest_distance_sq:
			shortest_distance_sq = distance_sq
			closest_point = candidate_point
			if distance_sq == 0.0:
				return raw_mouse_pos

	if not found_any_slot:
		return raw_mouse_pos
	var pull_offset: Vector2 = raw_mouse_pos - closest_point
	var resisted_length: float = minf(pull_offset.length() * BOARD_DRAG_OVERSHOOT_FACTOR, BOARD_DRAG_MAX_OVERSHOOT_PX)
	return closest_point + pull_offset.normalized() * resisted_length

func _perform_raycast(collision_mask: int) -> Array: # Returns Array[Dictionary]
	return _perform_raycast_at(collision_mask, get_global_mouse_position())


func _perform_raycast_at(collision_mask: int, world_position: Vector2) -> Array: # Returns Array[Dictionary]
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var parameters: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	parameters.position = world_position
	parameters.collide_with_areas = true
	parameters.collision_mask = collision_mask
	return space_state.intersect_point(parameters)

# Gets the topmost Card node from a list of raycast results
func _get_topmost_card_from_results(raycast_results: Array) -> Card: # Returns Card or null
	var actual_cards: Array[Card] = []
	for r_data in raycast_results:
		if r_data.has("collider"):
			var obj = r_data.collider.get_parent()
			if obj is Card: # Type check for Card
				actual_cards.append(obj as Card)

	if actual_cards.is_empty():
		return null

	var highest_z_card: Card = actual_cards[0]
	for i in range(1, actual_cards.size()):
		var current_card: Card = actual_cards[i]
		if current_card.z_index > highest_z_card.z_index:
			highest_z_card = current_card
	
	return highest_z_card

# raycasting to check for a card slot at the mouse position
func raycast_check_for_card_slot() -> Node2D: # Stays Node2D as CardSlot might not have class_name
	return raycast_check_for_card_slot_at(get_global_mouse_position())


# raycasting to check for a card slot at an explicit world position
func raycast_check_for_card_slot_at(world_position: Vector2) -> Node2D:
	var results: Array = _perform_raycast_at(GameConstants.COLLISION_MASK_CARD_SLOT, world_position)
	
	if results.size() > 0:
		# Assuming the first result is sufficient and its parent is the CardSlot node
		if results[0].has("collider"):
			var slot_area = results[0].collider 
			if slot_area != null and slot_area.get_parent() is Node2D: # Basic check
				return slot_area.get_parent() 
	return null

# raycasting to check for a card at the mouse position
func raycast_check_for_card() -> BaseCard: # Returns Card or null
	var results: Array = _perform_raycast(GameConstants.COLLISION_MASK_CARD) # Use your constant
	# No need for 'if results.size() > 0:' here, _get_topmost_card_from_results handles empty actual_cards
	return _get_topmost_card_from_results(results)
