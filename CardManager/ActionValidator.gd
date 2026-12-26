extends Node

const GameConstantsRef := preload("res://Shared/CardManager/GameConstants.gd")

@onready var placement_validator = $"../CardManager/PlacementValidator"
@onready var board_state_manager = $"../CardManager/BoardStateManager"
@onready var battle_manager = get_node_or_null("../BattleManager") if get_node_or_null("../BattleManager") != null else get_node_or_null("/root/Server/BattleManager")

func validate_play_card(player: Player, card: BaseCard, target_slot: Node, is_face_down: bool = false) -> int:
	# Spells cannot be placed on board slots.
	if card.card_type_enum == GameConstants.CardType.SPELL:
		if not GameConstantsRef.silent_simulation: print("Validation Failed: Spells cannot be placed on board slots.")
		return GameConstants.PlacementReply.INVALID_POSITION

	if is_face_down and card.card_type_enum == GameConstants.CardType.HERO:
		if is_instance_valid(battle_manager) and battle_manager.get("effect_manager") != null and battle_manager.effect_manager.has_method("is_face_down_hero_placement_locked"):
			if battle_manager.effect_manager.is_face_down_hero_placement_locked():
				if not GameConstantsRef.silent_simulation: print("Validation Failed: Face-down Hero placement is locked by a unit on board.")
				return GameConstants.PlacementReply.INVALID_POSITION

	# 1. Check if target_slot exists
	if not target_slot: 
		if not GameConstantsRef.silent_simulation: print("Validation Failed: No target slot.")
		return GameConstants.PlacementReply.INVALID_POSITION

	# 2. Check Emperor Requirement
	if not card.is_emperor_card and not player.emperor_on_board:
		if not GameConstantsRef.silent_simulation: print("Validation Failed: Emperor not on board.")
		return GameConstants.PlacementReply.EMPEROR_MISSING
		
	# 3. Check AP Cost (respecting active cost auras like Orphidon)
	var effective_card_cost: int = card.current_cost
	if is_instance_valid(battle_manager) and battle_manager.get("effect_manager") != null:
		effective_card_cost = battle_manager.effect_manager.get_effective_card_cost(player.player_id, card.card_data, card.current_cost)
	if player.current_ap < effective_card_cost:
		if not GameConstantsRef.silent_simulation: print("Validation Failed: Not enough AP.")
		return GameConstants.PlacementReply.NOT_ENOUGH_AP

	# 3b. Artifacts equip directly onto a valid face-up allied unit (Emperor or Hero)
	if card.card_type_enum == GameConstants.CardType.ARTIFACT:
		if not target_slot.is_occupied or not is_instance_valid(target_slot.card_in_slot):
			if not GameConstantsRef.silent_simulation: print("Validation Failed: Artifact requires an occupied allied unit slot.")
			return GameConstants.PlacementReply.INVALID_POSITION
		var target_unit: BaseCard = target_slot.card_in_slot
		var is_player_1: bool = (player.player_id == 1)
		if is_player_1 != target_unit.is_player_card or target_unit.is_face_down or target_unit.current_health <= 0:
			if not GameConstantsRef.silent_simulation: print("Validation Failed: Artifact target must be a face-up living allied unit.")
			return GameConstants.PlacementReply.INVALID_POSITION
		if not (target_unit.card_type_enum in [GameConstants.CardType.EMPEROR, GameConstants.CardType.HERO]):
			if not GameConstantsRef.silent_simulation: print("Validation Failed: Artifact can only equip to an Emperor or Hero.")
			return GameConstants.PlacementReply.INVALID_POSITION
		var emp_only: bool = card.card_data != null and (
			card.card_data.emperor_only
			or (card.card_data.artifact_data != null and card.card_data.artifact_data.allowed_target_type == GameConstants.TargetType.EMPEROR)
		)
		var hero_only: bool = card.card_data != null and card.card_data.artifact_data != null and card.card_data.artifact_data.allowed_target_type == GameConstants.TargetType.HERO
		if emp_only and not target_unit.is_emperor_card:
			if not GameConstantsRef.silent_simulation: print("Validation Failed: Artifact can only be equipped to the Emperor.")
			return GameConstants.PlacementReply.INVALID_POSITION
		if hero_only and target_unit.card_type_enum != GameConstants.CardType.HERO:
			if not GameConstantsRef.silent_simulation: print("Validation Failed: Artifact can only be equipped to a Hero.")
			return GameConstants.PlacementReply.INVALID_POSITION
		return GameConstants.PlacementReply.SUCCESS

	# 4. Check if slot is occupied
	if target_slot.is_occupied:
		if not GameConstantsRef.silent_simulation: print("Validation Failed: Slot occupied.")
		return GameConstants.PlacementReply.SLOT_OCCUPIED
	
	var p1_emp = battle_manager.card_manager.emperor_position[0]
	var p2_emp = battle_manager.card_manager.emperor_position[1]
	
	if not GameConstantsRef.silent_simulation:
		print("ActionValidator DEBUG: Checking P", player.player_id, " Card: ", card.name)
		print("  State: P1_Emp=", p1_emp, " P2_Emp=", p2_emp)
	# 5. Check Placement Rules (Range, etc.)
	if not placement_validator.is_valid_card_placement(target_slot, card, player.player_id, p1_emp, p2_emp):
		if not GameConstantsRef.silent_simulation: print("Validation Failed: Invalid placement position.")
		return GameConstants.PlacementReply.INVALID_POSITION

	# If we passed all checks:
	return GameConstants.PlacementReply.SUCCESS


func validate_cast_spell(player: Player, card: BaseCard) -> int:
	if card == null or card.card_type_enum != GameConstants.CardType.SPELL:
		if not GameConstantsRef.silent_simulation: print("Spell Validation Failed: Card is not a Spell.")
		return GameConstants.PlacementReply.INVALID_POSITION

	if not player.emperor_on_board:
		if not GameConstantsRef.silent_simulation: print("Spell Validation Failed: Emperor not on board.")
		return GameConstants.PlacementReply.EMPEROR_MISSING

	if is_instance_valid(battle_manager) and battle_manager.get("effect_manager") != null and battle_manager.effect_manager.has_method("is_spell_casting_locked"):
		if battle_manager.effect_manager.is_spell_casting_locked():
			if not GameConstantsRef.silent_simulation: print("Spell Validation Failed: Spells are locked by a unit on board.")
			return GameConstants.PlacementReply.INVALID_POSITION

	var effective_cost: int = card.current_cost
	if is_instance_valid(battle_manager) and battle_manager.get("effect_manager") != null and card.card_data != null:
		effective_cost = battle_manager.effect_manager.zone_manager.get_effective_spell_cost(player.player_id, card.card_data)
	if player.current_ap < effective_cost:
		if not GameConstantsRef.silent_simulation: print("Spell Validation Failed: Not enough AP.")
		return GameConstants.PlacementReply.NOT_ENOUGH_AP

	return GameConstants.PlacementReply.SUCCESS

func validate_flip(player: Player, card: BaseCard) -> bool:
	# 1. Check Ownership
	# Logic: If it's Player 1, is_player_card must be true.
	#		 If it's Player 2, is_player_card must be false.
	var is_player_1 = (player.player_id == 1)
	
	if is_player_1 != card.is_player_card:
		if not GameConstantsRef.silent_simulation: print("	 Flip Denied: Not this player's card.")
		return false

	# 2. Check AP Cost
	var flip_ap_cost: int = 1 
	if player.current_ap < flip_ap_cost:
		if not GameConstantsRef.silent_simulation: print("	 Flip Denied: Player does not have enough AP for flip.")
		return false
		
	# 3. Check if actually Face Down (Sanity Check)
	if not card.is_face_down:
		if not GameConstantsRef.silent_simulation: print("	 Flip Denied: Card is already face up.")
		return false

	# 4. Check SEALED status via StatusSystem
	var status_system := get_status_system()
	if status_system != null and status_system.has_status(card, GameConstants.StatusType.SEALED):
		if not GameConstantsRef.silent_simulation: print("	 Flip Denied: Card is SEALED.")
		return false

	return true


func get_status_system() -> StatusSystem:
	if is_instance_valid(battle_manager) and battle_manager.get("effect_manager") != null:
		return battle_manager.effect_manager.status_system
	return null

# Remove the deck_node parameter. The Player object has the deck data.
func validate_extra_draw(player: Player) -> bool:
	# 1. Check if already used this turn
	if player.has_used_extra_draw:
		if not GameConstantsRef.silent_simulation: print("  Draw Denied: Player already used extra draw this turn.")
		return false

	# 2. Check AP Cost
	if player.current_ap < player.extra_draw_cost:
		if not GameConstantsRef.silent_simulation:
			print("  Draw Denied: Not enough AP. Has {ap}, needs {cost}".format({
				"ap": player.current_ap, "cost": player.extra_draw_cost
			}))
		return false

	# 3. Check Max Hand Size (10 cards)
	if player.hand_cards.size() >= 10:
		if not GameConstantsRef.silent_simulation: print("  Draw Denied: Hand is full (max 10 cards).")
		return false

	# 4. Check if Deck is Empty (Using the Player data array)
	if player.deck_cards.is_empty():
		if not GameConstantsRef.silent_simulation: print("  Draw Denied: Deck is empty.")
		return false

	return true


func validate_move(player: Player, card: BaseCard, target_slot: Node2D) -> bool:
	# 1. Check Ownership
	var is_player_1 = (player.player_id == 1)
	if is_player_1 != card.is_player_card:
		if not GameConstantsRef.silent_simulation: print("  Move Denied: Not this player's card.")
		return false

	# 2. Check Action Availability & Movement Statuses (Grounded / Paralyzed / Slumber / Cannot Move)
	var status_system := get_status_system()
	if status_system != null:
		if not status_system.can_unit_move(card):
			if not GameConstantsRef.silent_simulation: print("  Move Denied: Card cannot move (status or exhausted).")
			return false
	elif not card.can_perform_action(BaseCard.ActionType.MOVE):
		if not GameConstantsRef.silent_simulation: print("  Move Denied: Card cannot perform MOVE action.")
		return false

	# 3. Check Self-Move
	if target_slot == card.card_is_in_slot:
		if not GameConstantsRef.silent_simulation: print("  Move Denied: Cannot move to own slot.")
		return false

	# 4. Check Movement Range (Recompute live options so effect-driven deaths/teleports never leave a stale map)
	if is_instance_valid(board_state_manager):
		board_state_manager.precompute_unit_options(card)
	var card_id = card.name
	if not board_state_manager.movement_map.has(card_id) or \
	   not board_state_manager.movement_map[card_id].has(target_slot.name):
		if not GameConstantsRef.silent_simulation: print("  Move Denied: Target slot is out of range.")
		return false
	
	# 5. Check Target Validity (Empty OR Ally Swap)
	if target_slot.is_occupied:
		# If occupied, it MUST be an ally to be valid (for swapping)
		if not placement_validator.is_ally_card(card, target_slot.card_in_slot):
			if not GameConstantsRef.silent_simulation: print("  Move Denied: Target slot occupied by non-ally.")
			return false
			
		# If it is an ally, that ally MUST also be able to move
		var ally_card: BaseCard = target_slot.card_in_slot
		if status_system != null:
			if not status_system.can_unit_move(ally_card):
				if not GameConstantsRef.silent_simulation: print("  Move Denied: Swap target cannot move (status or exhausted).")
				return false
		elif not ally_card.can_perform_action(BaseCard.ActionType.MOVE):
			if not GameConstantsRef.silent_simulation: print("  Move Denied: Swap target cannot move.")
			return false

	return true

func validate_attack(player: Player, attacker: BaseCard, defender: BaseCard) -> bool:
	# 1. Check Ownership
	var is_player_1 = (player.player_id == 1)
	if is_player_1 != attacker.is_player_card:
		if not GameConstantsRef.silent_simulation: print("  Attack Denied: Not this player's card.")
		return false

	# 2. Check Action Availability & Attack Statuses (Blindness / Paralyzed / Slumber / Cannot Attack)
	var status_system := get_status_system()
	if status_system != null:
		if not status_system.can_unit_attack(attacker):
			if not GameConstantsRef.silent_simulation: print("  Attack Denied: Attacker cannot attack (status or exhausted).")
			return false
		if not status_system.is_attack_targetable(defender, attacker):
			if not GameConstantsRef.silent_simulation: print("  Attack Denied: Defender is Invisible.")
			return false
	elif not attacker.can_perform_action(BaseCard.ActionType.ATTACK):
		if not GameConstantsRef.silent_simulation: print("  Attack Denied: Attacker cannot perform ATTACK action.")
		return false

	# 3. Check Enemy Status
	if not placement_validator.is_enemy_card(attacker, defender):
		if not GameConstantsRef.silent_simulation: print("  Attack Denied: Target is not an enemy.")
		return false
		
	# 4. Check Range
	var distance = placement_validator.calculate_manhattan_distance(attacker.card_is_in_slot, defender.card_is_in_slot)
	if distance > attacker.current_attack_range:
		if not GameConstantsRef.silent_simulation: print("  Attack Denied: Target out of range.")
		return false
		
	# 5. Check Target Health
	if defender.current_health <= 0:
		if not GameConstantsRef.silent_simulation: print("  Attack Denied: Target is already dead.")
		return false

	# 6. Check Taunt restriction via StatusSystem
	if status_system != null and is_instance_valid(battle_manager) and battle_manager.effect_manager.game_board != null:
		var valid_targets := status_system.get_valid_attack_targets(attacker, battle_manager.effect_manager.game_board)
		if not valid_targets.is_empty() and not valid_targets.has(defender):
			if not GameConstantsRef.silent_simulation: print("  Attack Denied: Must attack a Taunt target in range.")
			return false
	
	return true
