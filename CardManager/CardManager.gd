class_name CardManager extends Node2D

signal card_drag_placement_attempted(dragged_card_node: BaseCard, target_slot_node: Node2D)
signal spell_drag_cast_attempted(dragged_spell_card: BaseCard, target_slot_node: Node2D, is_in_cast_zone: bool)

const SPELL_CAST_Y_THRESHOLD: float = 540.0
## Higher = snappier. Lower = heavier, more "weighted" drag that settles behind the cursor.
const DRAG_FOLLOW_SHARPNESS: float = 11.0
const DRAG_MAX_TILT: float = 0.16
const DRAG_TILT_PER_PIXEL_SPEED: float = 0.00035

# Core game state variables
var screen_size:Vector2
var card_being_dragged: BaseCard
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
			elif client_event_handler and client_event_handler.has_method("update_drag_hover_slot"):
				var hovered_slot: Node2D = raycast_check_for_card_slot()
				if is_instance_valid(hovered_slot) and hovered_slot.is_highlighted and not hovered_slot.is_occupied:
					client_event_handler.update_drag_hover_slot(hovered_slot)
				else:
					client_event_handler.update_drag_hover_slot(null)

# Handle mouse release events - primarily for finishing card drags
func on_left_click_released():
	if card_being_dragged: # Check if card_being_dragged is valid
		var target_slot: Node2D = raycast_check_for_card_slot()
		var target_slot_name_str: String
		if is_instance_valid(target_slot):
			target_slot_name_str = target_slot.name
		else:
			target_slot_name_str = "None"
		print("CardManager: Drag released for ", card_being_dragged.name, ". Target slot: ", target_slot_name_str)
		
		# We still need to know which card was dragged and where it was attempted
		var card_that_was_dragged = card_being_dragged 
		card_being_dragged = null # Clear the reference for the next drag
		card_that_was_dragged.rotation = 0.0
		if client_event_handler and client_event_handler.has_method("on_card_drag_ended"):
			client_event_handler.on_card_drag_ended(card_that_was_dragged)

		if card_that_was_dragged.card_type_enum == GameConstants.CardType.SPELL:
			if client_event_handler and client_event_handler.has_method("hide_spell_cast_indicator"):
				client_event_handler.hide_spell_cast_indicator()
			var is_in_cast_zone: bool = get_global_mouse_position().y <= SPELL_CAST_Y_THRESHOLD
			emit_signal("spell_drag_cast_attempted", card_that_was_dragged as BaseCard, target_slot, is_in_cast_zone)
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

func _perform_raycast(collision_mask: int) -> Array: # Returns Array[Dictionary]
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var parameters: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	parameters.position = get_global_mouse_position()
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
	var results: Array = _perform_raycast(GameConstants.COLLISION_MASK_CARD_SLOT) # Use your constant
	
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
