class_name BoardStateManager
extends Node

var card_manager: Node2D
var game_board_reference: Node2D

var movement_map = {} 
var attack_map = {}   

func initialize(manager: Node2D, board: Node2D) -> void:
	card_manager = manager
	game_board_reference = board

func precompute_all_movement_maps() -> void:
	# Reset maps
	movement_map.clear()
	attack_map.clear()
	
	# Every unit owned by this CardManager on the board gets its options calculated
	var unit_candidates: Array = card_manager.get_children() if is_instance_valid(card_manager) else get_tree().get_nodes_in_group("AllCards")
	for card in unit_candidates:
		if is_instance_valid(card) and card is BaseCard and card.card_is_in_slot != null:
			_calculate_options_for_unit(card)

func precompute_unit_options(card: BaseCard) -> void:
	if is_instance_valid(card) and is_instance_valid(card.card_is_in_slot):
		_calculate_options_for_unit(card)


func _calculate_options_for_unit(card: BaseCard) -> void:
	var card_key = card.name 
	var start_slot = card.card_is_in_slot
	
	movement_map[card_key] = {}
	attack_map[card_key] = {}

	var unit_statuses: Array = card.synced_status_ids
	var is_action_locked_by_status: bool = (
		unit_statuses.has(GameConstants.StatusType.PARALYZED)
		or unit_statuses.has(GameConstants.StatusType.SLUMBER)
	)
	var is_move_blocked_by_status: bool = (
		is_action_locked_by_status
		or unit_statuses.has(GameConstants.StatusType.GROUNDED)
		or unit_statuses.has(GameConstants.StatusType.CANNOT_MOVE)
	)
	var is_attack_blocked_by_status: bool = (
		is_action_locked_by_status
		or unit_statuses.has(GameConstants.StatusType.BLINDNESS)
		or unit_statuses.has(GameConstants.StatusType.CANNOT_ATTACK)
	)
	
	# 1. MOVEMENT
	if card.can_perform_action(BaseCard.ActionType.MOVE) and not is_move_blocked_by_status:
		var move_range = card.current_move_range
		if card.card_type_enum == GameConstants.CardType.EMPEROR:
			move_range = GameConstants.EMPEROR_MOVE_RANGE
			
		var reachable_tiles = card_manager.placement.get_reachable_tiles(start_slot, move_range)
		for tile_data in reachable_tiles:
			movement_map[card_key][tile_data["slot"].name] = tile_data["distance"]

	# 2. ATTACK
	if card.can_perform_action(BaseCard.ActionType.ATTACK) and not is_attack_blocked_by_status:
		var attack_range = card.current_attack_range
		var ignores_taunt: bool = unit_statuses.has(GameConstants.StatusType.IGNORE_TAUNT)
		var ignores_invisibility: bool = unit_statuses.has(GameConstants.StatusType.IGNORE_INVISIBILITY)
		var valid_enemy_slots: Array = []
		var taunt_enemy_slots: Array = []
		
		var all_board_slots: Array = []
		if is_instance_valid(game_board_reference) and "board_slots" in game_board_reference:
			for column_slots in game_board_reference.board_slots:
				for board_slot in column_slots:
					if is_instance_valid(board_slot):
						all_board_slots.append(board_slot)
		else:
			all_board_slots = get_tree().get_nodes_in_group("CardSlots")

		for slot in all_board_slots:
			if slot == start_slot: continue
			var dist = card_manager.placement.calculate_manhattan_distance(start_slot, slot)
			
			if dist <= attack_range:
				if slot.is_occupied and is_instance_valid(slot.card_in_slot):
					var target = slot.card_in_slot
					
					# 1. Ownership check (Different players)
					var is_enemy = (card.is_player_card != target.is_player_card)
					
					if is_enemy:
						if target.is_face_down:
							valid_enemy_slots.append(slot)
						elif target.current_health > 0:
							var target_statuses: Array = target.synced_status_ids
							if target_statuses.has(GameConstants.StatusType.INVISIBILITY) and not ignores_invisibility:
								continue
							valid_enemy_slots.append(slot)
							if target_statuses.has(GameConstants.StatusType.TAUNT):
								taunt_enemy_slots.append(slot)

		var final_attack_slots: Array = taunt_enemy_slots if (not ignores_taunt and not taunt_enemy_slots.is_empty()) else valid_enemy_slots
		for attack_slot in final_attack_slots:
			attack_map[card_key][attack_slot.name] = true

func clear_all_movement_maps() -> void:
	movement_map.clear()
	attack_map.clear()
