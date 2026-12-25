class_name PlacementValidator
extends Node

const GameConstantsRef := preload("res://Shared/CardManager/GameConstants.gd")

var card_manager: Node2D
var game_board_reference: Node
var battle_manager: Node
# Initialize with references to key systems
func _ready() -> void:
	battle_manager = get_node_or_null("../../BattleManager")
	
func initialize(manager: Node2D, board: Node) -> void:
	card_manager = manager
	game_board_reference = board

func is_slot_occupied_by_living_unit(slot: Node) -> bool:
	if not is_instance_valid(slot) or not slot.is_occupied:
		return false
	if not is_instance_valid(slot.card_in_slot):
		return false
	var occupant = slot.card_in_slot
	if occupant is BaseCard and occupant.base_health > 0 and occupant.current_health <= 0:
		return false
	return true


# Check if a card can be legally placed at a given slot according to game rules
func is_valid_card_placement(slot: Node, card: BaseCard, current_player_id: int, p1_emperor_slot: Node, p2_emperor_slot: Node) -> bool:
	# --- 1. THE MOST IMPORTANT CHECK (Must be first) ---
	if is_slot_occupied_by_living_unit(slot):
		return false
	
	var card_data = card.get_current_card_data_dict()
	# Spells and Artifacts are never placed as standalone board units.
	if card_data["type"] == GameConstants.CardType.SPELL or card_data["type"] == GameConstants.CardType.ARTIFACT:
		return false
	var active_emperor_slot = p1_emperor_slot if current_player_id == 1 else p2_emperor_slot

	# Rule: Cannot place non-emperor if no emperor exists yet
	if active_emperor_slot == null and card_data["type"] != GameConstants.CardType.EMPEROR:
		return false
	
	# Rule: Emperor can only be placed if no emperor exists
	if card_data["type"] == GameConstants.CardType.EMPEROR:
		return active_emperor_slot == null
	
	# Rule 1: Range from Emperor
	if active_emperor_slot != null:
		var distance_to_emperor = calculate_manhattan_distance(slot, active_emperor_slot)
		if distance_to_emperor <= GameConstants.HERO_PLACEMENT_FROM_EMPEROR:
			return true
	
	# Rule 2: Adjacency to Hero
	for neighbor_slot in get_adjacent_slots(slot):
		if neighbor_slot.is_occupied and neighbor_slot.card_in_slot != null:
			var neighbor_card = neighbor_slot.card_in_slot
			if not neighbor_card.is_face_down and is_ally_card(neighbor_card, card) and neighbor_card.card_type_enum == GameConstants.CardType.HERO:
				if not GameConstantsRef.silent_simulation: print("Checking neighbor ", neighbor_card.name, " FaceDown: ", neighbor_card.is_face_down)
				return true
	return false

# Visually highlight valid placement locations for a card being dragged
func display_valid_placements(card: Node, current_player_id: int, p1_emperor_slot: Node, p2_emperor_slot: Node):
	if OS.has_feature("server"): return
	# Iterate through all board slots to check valid placements
	var card_slots = get_tree().get_nodes_in_group("CardSlots")
	
	for slot in card_slots:
		var valid_placement = is_valid_card_placement(slot, card, current_player_id, p1_emperor_slot, p2_emperor_slot)
		
		# Update the slot's visual state if it's a valid placement and not occupied by a living unit
		if valid_placement and not is_slot_occupied_by_living_unit(slot):
			slot.update_highlight("placement", true)

# Calculate Manhattan distance between two slots (used for placement and attack range)
func calculate_manhattan_distance(slot1: Node2D, slot2: Node2D) -> int:
	var pos1 = slot1.data.grid_position
	var pos2 = slot2.data.grid_position

	# Manhattan Distance formula for grid: |x1 - x2| + |y1 - y2|
	return abs(pos1.x - pos2.x) + abs(pos1.y - pos2.y)

# Convert a slot's name (like "A1", "B2") to grid coordinates (0,0), (1,1), etc.
func get_slot_grid_position(slot: Node2D) -> Vector2i:
	return slot.data.grid_position

# Check if two cards belong to the same faction (are allies)
func is_ally_card(card1: Node2D, card2: Node2D) -> bool:
	if card1 == null or card2 == null:
		return false
		
	# Cards are allies if they belong to the same player
	return card1.is_player_card == card2.is_player_card

# Check if two cards are enemies (different factions)
func is_enemy_card(card1: Node2D, card2: Node2D) -> bool:
	if card1 == null or card2 == null:
		return false
		
	# Cards are enemies if they belong to different players
	return card1.is_player_card != card2.is_player_card

# Check if two slots are adjacent
func is_adjacent(slot1: Node2D, slot2: Node2D) -> bool:
	var distance = calculate_manhattan_distance(slot1, slot2)
	return distance == 1
# Get the four orthogonally adjacent slots (up, down, left, right) for a given slot
func get_adjacent_slots(slot: Node2D) -> Array:
	var adjacents = []
	var slot_pos = get_slot_grid_position(slot)
	# The four cardinal directions
	var directions = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]

	for dir in directions:
		var new_pos = slot_pos + dir
		# Ensure position is within the 4x4 game board
		if new_pos.x >= 0 and new_pos.x < 4 and new_pos.y >= 0 and new_pos.y < 4:
			var adjacent_slot = game_board_reference.board_slots[new_pos.x][new_pos.y]
			adjacents.append(adjacent_slot)
	return adjacents

# Calculate all tiles a unit can move to, accounting for obstacles
func get_reachable_tiles(start_slot: Node2D, move_range: int) -> Array:
	var reachable_slots = []
	var visited = {}
	var queue = []
	
	# Start BFS from the starting slot
	queue.push_back({"slot": start_slot, "distance": 0})
	visited[start_slot.name] = true	 # Change to use slot name as the key
	
	while queue.size() > 0:
		var current = queue.pop_front()
		var current_slot = current["slot"]
		var current_distance = current["distance"]
		
		# Add to reachable slots if not the starting position
		if current_slot != start_slot:
			reachable_slots.append({"slot": current_slot, "distance": current_distance})
		
		# Stop searching if we've reached maximum move range
		if current_distance >= move_range:
			continue
		
		# Check only orthogonally adjacent slots (no diagonals)
		for adjacent_slot in get_adjacent_slots(current_slot):
			if visited.has(adjacent_slot.name):	 # Change to use slot name as the key
				continue  # Skip already visited slots
			
			# Check if the adjacent slot is occupied
			if adjacent_slot.is_occupied:
				var occupying_card = adjacent_slot.card_in_slot
				
				# We can only swap with allied units in orthogonally adjacent slots
				if occupying_card != null and is_ally_card(start_slot.card_in_slot, occupying_card) and occupying_card.can_perform_action(occupying_card.ActionType.MOVE):
					# Ensure this is an orthogonally adjacent slot (should be redundant with get_adjacent_slots)
					if is_adjacent(start_slot, adjacent_slot):
						reachable_slots.append({"slot": adjacent_slot, "distance": current_distance + 1})
				
				# Either way, don't continue BFS through occupied slots
				continue
			
			# For empty slots, add them to the search queue
			queue.push_back({"slot": adjacent_slot, "distance": current_distance + 1})
			visited[adjacent_slot.name] = true	# Change to use slot name as the key
	
	return reachable_slots

# Find player cards near a given slot that might have their movement affected
func get_nearby_player_cards(slot: Node2D, card:Node2D = null) -> Array:
	if not GameConstantsRef.silent_simulation:
		print("Debugging nearby cards search")
		print("Starting slot: ", slot.name)
	var nearby_cards = []
	
	# Increased search range for more comprehensive detection
	var search_range = 8  # Increased from 6
	
	if card != null:
		var card_data = card.get_current_card_data_dict()
		search_range = max(card_data["moveRange"] + 2, 8)
		
		if card_data["type"] == 0:	# Emperor type
			search_range = GameConstants.EMPEROR_MOVE_RANGE + 2
	
	var visited = {}
	var queue = []
	
	queue.push_back({"slot": slot, "distance": 0})
	visited[slot] = true
	
	while queue.size() > 0:
		var current = queue.pop_front()
		var current_slot = current["slot"]
		var current_distance = current["distance"]
		
		# Include cards within a wider search range
		if current_slot.is_occupied and current_slot.card_in_slot.is_player_card and current_slot != slot:
			nearby_cards.append(current_slot.card_in_slot)
		
		if current_distance >= search_range:
			continue
		
		for adjacent_slot in get_adjacent_slots(current_slot):
			if visited.has(adjacent_slot):
				continue
			
			queue.push_back({"slot": adjacent_slot, "distance": current_distance + 1})
			visited[adjacent_slot] = true
	
	if not GameConstantsRef.silent_simulation:
		print("Found nearby cards: ", nearby_cards.size())
		for nearby_card in nearby_cards:
			print("Nearby card: ", nearby_card.name)
	
	return nearby_cards
