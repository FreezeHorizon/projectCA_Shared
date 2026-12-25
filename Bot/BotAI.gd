class_name BotAI
extends RefCounted

## Tactical AI decision engine for ProjectCA.
## Evaluates Mulligan choices, lethal checks, card synergies, spell/battlecry/Emperor skill
## targeting, board positioning, combat trade math, flips, tactical movement/swaps, and draws.

enum Difficulty {
	NORMAL = 0,
	TACTICAL = 1,
}

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")

## Cards whose passive effects make them top-priority threats on the board.
const ENGINE_THREAT_BONUSES: Dictionary = {
	"Indrajit": 8.5,
	"Preta": 7.5,
	"Shiva": 7.5,
	"Lucifer": 7.5,
	"Satan": 7.5,
	"Vala": 6.5,
	"Orphidon": 6.5,
	"Kubera": 5.5,
	"Leviathan": 5.0,
	"Puadotaci": 5.5,
	"Mot": 5.0,
	"Zu": 5.5,
	"Kala": 4.5,
	"Pani": 4.5,
	"Belphegor": 4.0,
	"Astaroth": 4.0,
	"Mulciber": 4.5,
	"Sion": 4.0,
	"Hariti": 4.0,
	"Alambusa": 4.0,
	"Ashmodai": 4.0,
	"Dumuzid": 4.5,
	"Nisroch": 4.0,
	"Etemmu": 4.5,
	"Alaksmi": 4.5,
}

## Units that actively benefit from receiving a Curse — avoid cursing enemy copies,
## and consider cursing allied copies when advantageous!
const CURSE_BENEFIT_UNITS: Array[String] = [
	"Satan",
	"Dumuzid",
	"Ashmodai",
	"Sion",
	"Nisroch",
]

## Units that prefer safer backline positioning away from enemy melee attackers.
const BACKLINE_ENGINE_UNITS: Array[String] = [
	"Indrajit",
	"Vala",
	"Preta",
	"Kubera",
	"Leviathan",
	"Orphidon",
	"Lucifer",
	"Satan",
	"Belphegor",
	"Astaroth",
	"Mot",
	"Nisroch",
	"Etemmu",
]

## Units that serve best as frontline protectors near the allied Emperor.
const DEFENDER_UNITS: Array[String] = [
	"Azrael",
	"Sion",
	"Kala",
	"Pani",
	"Alaksmi",
	"Hariti",
	"Diti",
	"Puadotaci",
	"Mulciber",
	"Carvaka",
	"Chert",
	"Mirror Familiars",
]

## Cards that should rarely be kept in the opening mulligan hand.
const MULLIGAN_RETURN_CARDS: Array[String] = [
	"Moksha",
	"Wrath of God",
	"Calamity",
	"Asceticism",
	"Blood Offering",
	"Iron Body",
	"Belial",
	"Degenerate",
	"Remmon",
	"Adrammelech",
	"Pipedream Reverb",
	"Shadow Contract",
	"Sacrificial Heal",
	"Aghora",
	"Andhaka",
	"Ahi",
	"Beelzebub",
	"Shiva",
	"Lucifer",
	"Satan",
	"Mulciber",
	"Puadotaci",
	"Preta",
	"Indrajit",
	"Vala",
	"Carvaka",
]

var difficulty: Difficulty = Difficulty.TACTICAL
var deck_archetype: String = "control"
var current_lethal_plan: Dictionary = {}


func _init(bot_difficulty: Difficulty = Difficulty.TACTICAL, archetype: String = "control") -> void:
	difficulty = bot_difficulty
	deck_archetype = archetype


func is_aggro_archetype() -> bool:
	return deck_archetype in ["aggro_meta", "tempo", "aggro_synergy"]


func choose_mulligan_returns(mulligan_cards: Array) -> Array[String]:
	var returned_names: Array[String] = []
	var kept_mid_cost_count: int = 0

	for raw_card in mulligan_cards:
		var card := raw_card as BaseCard
		if not is_instance_valid(card):
			continue
		var card_id: String = card.get_database_key()
		var cost: int = card.current_cost

		if card.is_emperor_card:
			continue
		if card_id in MULLIGAN_RETURN_CARDS:
			returned_names.append(card.name)
			continue
		if cost >= 5:
			returned_names.append(card.name)
			continue
		if cost == 4:
			returned_names.append(card.name)
			continue
		if cost == 3:
			# Keep at most one solid 3-AP engine/curve play; mulligan extras to hit 1-2 AP curve.
			if kept_mid_cost_count >= 1:
				returned_names.append(card.name)
			else:
				kept_mid_cost_count += 1
			continue
		# 0-2 AP proactive cards are kept (except situational reactions handled above).
		if card_id in ["Soul Freeze", "Evil Fury", "Best Defense", "Cursed Mirror"]:
			returned_names.append(card.name)

	return returned_names


## Chooses the single highest-value legal action for bot_player_id in the current match state.
## Returns a Dictionary with key "type" in:
##   "play_card", "cast_spell", "emperor_skill", "flip", "attack", "move", "extra_draw", "end_turn"
func choose_next_action(match_host: Node, bot_player_id: int) -> Dictionary:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_player_id: int = 2 if bot_player_id == 1 else 1
	var enemy_player: Player = match_host.get_player_by_id(enemy_player_id)
	if bot_player == null or enemy_player == null:
		return {"type": "end_turn"}

	# --- PRIORITY 0: MUST PLACE EMPEROR FIRST ---
	if not bot_player.emperor_on_board:
		var emperor_in_hand: BaseCard = find_emperor_in_hand(bot_player)
		if is_instance_valid(emperor_in_hand):
			var best_emperor_slot: Node2D = choose_best_emperor_slot(match_host, bot_player_id)
			if is_instance_valid(best_emperor_slot):
				return {
					"type": "play_card",
					"card_key": emperor_in_hand.get_database_key(),
					"card_name": emperor_in_hand.name,
					"slot_name": best_emperor_slot.data.slot_name,
					"is_face_down": false,
					"target_card_names": [],
					"score": 10000.0,
					"reason": "Place Emperor first",
				}
		return {"type": "end_turn"}

	# Refresh board movement & attack maps before scoring
	if match_host.card_manager != null and match_host.card_manager.board_state != null:
		match_host.card_manager.board_state.precompute_all_movement_maps()

	var candidates: Array[Dictionary] = []

	# 1. Check immediate Belief Crystal (+1 AP ramp) first
	var crystal_action := evaluate_belief_crystal(match_host, bot_player)
	if not crystal_action.is_empty():
		return crystal_action

	# 1b. Compute combined board + movement + hand burn/buff lethal plan for this tick
	current_lethal_plan = compute_combined_lethal_plan(match_host, bot_player_id)

	# 2. Gather & score all legal actions across categories
	collect_attack_candidates(match_host, bot_player_id, candidates)
	collect_spell_candidates(match_host, bot_player_id, candidates)
	collect_emperor_skill_candidates(match_host, bot_player_id, candidates)
	collect_artifact_candidates(match_host, bot_player_id, candidates)
	collect_play_unit_candidates(match_host, bot_player_id, candidates)
	collect_flip_candidates(match_host, bot_player_id, candidates)
	collect_move_candidates(match_host, bot_player_id, candidates)
	collect_extra_draw_candidate(match_host, bot_player_id, candidates)

	if candidates.is_empty():
		return {"type": "end_turn"}

	# In NORMAL difficulty, add small jitter so the Bot is slightly softer while still coherent.
	if difficulty == Difficulty.NORMAL:
		for candidate in candidates:
			if float(candidate.get("score", 0.0)) < 500.0:
				candidate["score"] = float(candidate.get("score", 0.0)) + randf_range(-2.2, 2.2)

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("score", -9999.0)) > float(b.get("score", -9999.0))
	)

	var best_action: Dictionary = candidates[0]
	if float(best_action.get("score", 0.0)) <= 0.25:
		return {"type": "end_turn"}
	return best_action


# ---------------------------------------------------------------------------
# BOARD INSPECTION & SCORING HELPERS
# ---------------------------------------------------------------------------

func get_board_units(match_host: Node, filter_player_id: int = 0) -> Array[BaseCard]:
	var units: Array[BaseCard] = []
	if match_host.card_manager == null:
		return units
	for child in match_host.card_manager.get_children():
		if not (child is BaseCard):
			continue
		var unit := child as BaseCard
		if not is_instance_valid(unit.card_is_in_slot) or unit.current_health <= 0:
			continue
		if filter_player_id != 0 and unit.get_owner_player_id() != filter_player_id:
			continue
		units.append(unit)
	return units


func get_all_board_slots(match_host: Node) -> Array[Node2D]:
	var slots: Array[Node2D] = []
	if match_host.game_board == null:
		return slots
	for column_array in match_host.game_board.board_slots:
		for slot_node in column_array:
			if is_instance_valid(slot_node):
				slots.append(slot_node)
	return slots


func get_emperor_on_board(match_host: Node, player_id: int) -> BaseCard:
	for unit in get_board_units(match_host, player_id):
		if unit.is_emperor_card:
			return unit
	return null


func find_emperor_in_hand(player_obj: Player) -> BaseCard:
	for card in player_obj.hand_cards:
		if is_instance_valid(card) and card.is_emperor_card:
			return card
	return null


func has_board_unit_by_id(match_host: Node, owner_id: int, card_id: String) -> bool:
	for unit in get_board_units(match_host, owner_id):
		if not unit.is_face_down and unit.get_database_key() == card_id:
			return true
	return false


func count_injured_allied_heroes(match_host: Node, player_id: int) -> int:
	var count: int = 0
	for unit in get_board_units(match_host, player_id):
		if not unit.is_face_down and unit.card_type_enum == GameConstantsScript.CardType.HERO and unit.current_health < unit.max_health:
			count += 1
	return count


func count_cursed_units(match_host: Node, owner_filter: int = 0) -> int:
	var count: int = 0
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	for unit in get_board_units(match_host, owner_filter):
		if not unit.is_face_down and status_sys.has_negative_status(unit):
			count += 1
	return count


func is_emperor_protected_from_lethal(match_host: Node, emperor_owner_id: int) -> bool:
	return has_board_unit_by_id(match_host, emperor_owner_id, "Indrajit") or has_board_unit_by_id(match_host, emperor_owner_id, "Preta")


func evaluate_unit_value(match_host: Node, unit: BaseCard) -> float:
	if not is_instance_valid(unit) or unit.current_health <= 0:
		return 0.0
	if unit.is_face_down:
		return 5.5
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var value: float = float(unit.current_attack) * 1.6 + float(unit.current_health) * 1.15
	if unit.is_emperor_card:
		value += 28.0
	var card_id: String = unit.get_database_key()
	if ENGINE_THREAT_BONUSES.has(card_id):
		value += float(ENGINE_THREAT_BONUSES[card_id])
	if status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD):
		value += 3.5
	if status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT):
		value += 2.2
	if status_sys.has_status(unit, GameConstantsScript.StatusType.INVISIBILITY):
		value += 2.8
	if unit.current_attack_range >= 2:
		value += 2.0
	if unit.current_move_range >= 2:
		value += 1.2
	if status_sys.has_status(unit, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(unit, GameConstantsScript.StatusType.SLUMBER):
		value *= 0.65
	elif status_sys.has_status(unit, GameConstantsScript.StatusType.BLINDNESS):
		value *= 0.78
	return value


func can_damage_shiva(attacker: BaseCard, defender: BaseCard) -> bool:
	if not is_instance_valid(defender) or defender.is_face_down:
		return true
	if defender.get_database_key() != "Shiva":
		return true
	return attacker.current_attack >= defender.current_attack


func calculate_grid_distance(slot_a: Node2D, slot_b: Node2D) -> int:
	if not is_instance_valid(slot_a) or not is_instance_valid(slot_b):
		return 99
	var pos_a: Vector2i = slot_a.data.grid_position
	var pos_b: Vector2i = slot_b.data.grid_position
	return absi(pos_a.x - pos_b.x) + absi(pos_a.y - pos_b.y)


func can_unit_attack_target_after_move(match_host: Node, bot_player_id: int, unit: BaseCard, target_unit: BaseCard) -> StringName:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	if not is_instance_valid(unit) or not is_instance_valid(target_unit):
		return &""
	if not is_instance_valid(unit.card_is_in_slot) or not is_instance_valid(target_unit.card_is_in_slot):
		return &""
	if unit.is_face_down or not status_sys.can_unit_move(unit) or not status_sys.can_unit_attack(unit):
		return &""
	if not status_sys.is_attack_targetable(target_unit, unit):
		return &""

	var ignores_taunt: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_TAUNT)
	var target_is_taunt: bool = (not target_unit.is_face_down) and status_sys.has_status(target_unit, GameConstantsScript.StatusType.TAUNT)
	var enemy_id: int = target_unit.get_owner_player_id()
	var enemy_taunts: Array[BaseCard] = []
	if not ignores_taunt and not target_is_taunt:
		for enemy in get_board_units(match_host, enemy_id):
			if not enemy.is_face_down and status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT) and is_instance_valid(enemy.card_is_in_slot):
				enemy_taunts.append(enemy)

	match_host.card_manager.board_state.precompute_unit_options(unit)
	var reachable_dict: Dictionary = match_host.card_manager.board_state.movement_map.get(unit.name, {})
	for slot_name in reachable_dict.keys():
		var dest_slot: Node2D = match_host.game_board.get_slot_by_name(slot_name)
		if not is_instance_valid(dest_slot):
			continue
		if not match_host.action_validator.validate_move(bot_player, unit, dest_slot):
			continue
		var dist_to_target := calculate_grid_distance(dest_slot, target_unit.card_is_in_slot)
		if dist_to_target <= 0 or dist_to_target > unit.current_attack_range:
			continue
		var blocked_by_taunt: bool = false
		for taunt_unit in enemy_taunts:
			if calculate_grid_distance(dest_slot, taunt_unit.card_is_in_slot) <= unit.current_attack_range:
				blocked_by_taunt = true
				break
		if blocked_by_taunt:
			continue
		return dest_slot.data.slot_name
	return &""


func can_emperor_reach_any_attack_this_turn(match_host: Node, bot_player_id: int, my_emperor: BaseCard, enemy_units: Array[BaseCard]) -> Dictionary:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var result := {"can_reach": false, "hits_emperor": false, "needs_move": false, "dest_slot": &""}
	if not is_instance_valid(my_emperor) or not is_instance_valid(my_emperor.card_is_in_slot):
		return result
	if not status_sys.can_unit_attack(my_emperor):
		return result

	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)

	# 1. Check direct range (allow 0 ATK Emperor if we're about to buff it with Heart Devourer / Sinhika!)
	var ignores_taunt: bool = status_sys.has_status(my_emperor, GameConstantsScript.StatusType.IGNORE_TAUNT)
	var in_range_enemies: Array[BaseCard] = []
	var taunt_enemies: Array[BaseCard] = []
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot) or not status_sys.is_attack_targetable(enemy, my_emperor):
			continue
		var dist := calculate_grid_distance(my_emperor.card_is_in_slot, enemy.card_is_in_slot)
		if dist > 0 and dist <= my_emperor.current_attack_range:
			in_range_enemies.append(enemy)
			if not enemy.is_face_down and status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT):
				taunt_enemies.append(enemy)
	var valid_direct: Array[BaseCard] = in_range_enemies if (ignores_taunt or taunt_enemies.is_empty()) else taunt_enemies
	if not valid_direct.is_empty():
		result["can_reach"] = true
		for enemy in valid_direct:
			if enemy.is_emperor_card and not enemy_emp_protected:
				result["hits_emperor"] = true
				return result

	# 2. Check move + attack reach
	for enemy in enemy_units:
		var dest_slot := can_unit_attack_target_after_move(match_host, bot_player_id, my_emperor, enemy)
		if dest_slot != &"":
			result["can_reach"] = true
			if enemy.is_emperor_card and not enemy_emp_protected:
				result["hits_emperor"] = true
				result["needs_move"] = true
				result["dest_slot"] = dest_slot
				return result
			if result["dest_slot"] == &"":
				result["needs_move"] = true
				result["dest_slot"] = dest_slot
	return result


func compute_combined_lethal_plan(match_host: Node, bot_player_id: int) -> Dictionary:
	var empty_plan := {
		"is_lethal": false,
		"needs_emperor_buff_cards": [],
		"move_attackers": {},
		"burn_cards": [],
		"direct_attackers": [],
		"pop_shield_with_erge": false,
	}
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	if not is_instance_valid(enemy_emperor) or enemy_emperor.current_health <= 0:
		return empty_plan
	if is_emperor_protected_from_lethal(match_host, enemy_id):
		return empty_plan

	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var emp_has_shield: bool = status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD)
	var emp_spell_targetable: bool = status_sys.is_spell_targetable(enemy_emperor, false)

	var direct_attackers: Array[String] = []
	var move_attackers: Dictionary = {}
	var shieldable_hits: Array[int] = []
	var piercing_damage: int = 0
	var my_emp_hit_index: int = -1
	var my_emp_pierces: bool = is_instance_valid(my_emperor) and status_sys.has_status(my_emperor, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
	var my_emp_can_reach_face: bool = false
	var my_emp_needs_move: bool = false
	var my_emp_move_slot: StringName = &""

	for unit in my_units:
		if not status_sys.can_unit_attack(unit):
			continue
		if unit.is_emperor_card:
			var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, unit, enemy_units)
			if bool(emp_reach["hits_emperor"]):
				my_emp_can_reach_face = true
				my_emp_needs_move = bool(emp_reach["needs_move"])
				my_emp_move_slot = emp_reach["dest_slot"]
				if unit.current_attack > 0:
					if my_emp_needs_move:
						move_attackers[unit.name] = my_emp_move_slot
					else:
						direct_attackers.append(unit.name)
					if my_emp_pierces:
						piercing_damage += unit.current_attack
					else:
						my_emp_hit_index = shieldable_hits.size()
						shieldable_hits.append(unit.current_attack)
			continue

		if unit.current_attack <= 0:
			continue
		var unit_pierces: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
		if match_host.action_validator.validate_attack(bot_player, unit, enemy_emperor):
			direct_attackers.append(unit.name)
			if unit_pierces:
				piercing_damage += unit.current_attack
			else:
				shieldable_hits.append(unit.current_attack)
		else:
			var dest_slot := can_unit_attack_target_after_move(match_host, bot_player_id, unit, enemy_emperor)
			if dest_slot != &"":
				move_attackers[unit.name] = dest_slot
				if unit_pierces:
					piercing_damage += unit.current_attack
				else:
					shieldable_hits.append(unit.current_attack)

	# Collect empty slot availability for hand unit burn cards
	var empty_slot_count: int = 0
	for slot_node in get_all_board_slots(match_host):
		if not slot_node.is_occupied:
			empty_slot_count += 1
	var any_valid_unit_slot: bool = false
	for slot_node in get_all_board_slots(match_host):
		if not slot_node.is_occupied and is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot):
			if calculate_grid_distance(slot_node, my_emperor.card_is_in_slot) <= 2:
				any_valid_unit_slot = true
				break
	if not any_valid_unit_slot:
		for ally in my_units:
			if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO and is_instance_valid(ally.card_is_in_slot):
				for adj_slot in match_host.card_manager.placement.get_adjacent_slots(ally.card_is_in_slot):
					if not adj_slot.is_occupied:
						any_valid_unit_slot = true
						break
			if any_valid_unit_slot:
				break

	# Collect affordable hand burst options
	var burst_options: Array[Dictionary] = []
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.is_emperor_card:
			continue
		var cid: String = hand_card.get_database_key()
		var cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		if cost > bot_player.current_ap:
			continue
		match cid:
			"Heart Devourer":
				if my_emp_can_reach_face and match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS:
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 4, "cost": cost, "needs_slot": false})
			"Sinhika":
				if my_emp_can_reach_face and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 3, "cost": cost, "needs_slot": true})
			"Forbidden Fruit":
				if emp_spell_targetable and match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 4, "cost": cost, "needs_slot": false})
			"Dimme":
				if any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 3, "cost": cost, "needs_slot": true})
			"Erge":
				if emp_spell_targetable and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 2, "cost": cost, "needs_slot": true})

	burst_options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var eff_a: float = float(a["dmg"]) / maxf(0.5, float(a["cost"]))
		var eff_b: float = float(b["dmg"]) / maxf(0.5, float(b["cost"]))
		if absf(eff_a - eff_b) > 0.01:
			return eff_a > eff_b
		return int(a["dmg"]) > int(b["dmg"])
	)

	var remaining_ap: int = bot_player.current_ap
	var slots_left: int = empty_slot_count
	var emp_buff_total: int = 0
	var needs_emperor_buff_cards: Array[String] = []
	var burn_cards: Array[String] = []
	var used_erge_for_shield: bool = false

	for opt in burst_options:
		var opt_cost: int = int(opt["cost"])
		if opt_cost > remaining_ap:
			continue
		if bool(opt["needs_slot"]) and slots_left <= 0:
			continue
		remaining_ap -= opt_cost
		if bool(opt["needs_slot"]):
			slots_left -= 1
		if str(opt["kind"]) == "emp_buff":
			emp_buff_total += int(opt["dmg"])
			needs_emperor_buff_cards.append(str(opt["id"]))
		else:
			burn_cards.append(str(opt["id"]))
			shieldable_hits.append(int(opt["dmg"]))

	# Fold Emperor buff damage into Emperor's single attack hit (if Emperor reaches face)
	if emp_buff_total > 0 and my_emp_can_reach_face and is_instance_valid(my_emperor):
		if my_emp_pierces:
			piercing_damage += emp_buff_total
		elif my_emp_hit_index >= 0:
			shieldable_hits[my_emp_hit_index] += emp_buff_total
		else:
			shieldable_hits.append(my_emperor.current_attack + emp_buff_total)
		if my_emp_needs_move:
			move_attackers[my_emperor.name] = my_emp_move_slot
		elif not direct_attackers.has(my_emperor.name):
			direct_attackers.append(my_emperor.name)

	# Compute total damage after Sacred Shield absorption
	var shieldable_sorted := shieldable_hits.duplicate()
	shieldable_sorted.sort()
	var total_damage: int = piercing_damage
	for h in shieldable_sorted:
		total_damage += h
	if emp_has_shield and piercing_damage < enemy_emperor.current_health and not shieldable_sorted.is_empty():
		var popped_dmg: int = shieldable_sorted[0]
		total_damage -= popped_dmg
		if popped_dmg == 2 and burn_cards.has("Erge"):
			used_erge_for_shield = true

	if total_damage >= enemy_emperor.current_health:
		return {
			"is_lethal": true,
			"needs_emperor_buff_cards": needs_emperor_buff_cards,
			"move_attackers": move_attackers,
			"burn_cards": burn_cards,
			"direct_attackers": direct_attackers,
			"pop_shield_with_erge": used_erge_for_shield,
		}
	return empty_plan


func choose_best_emperor_slot(match_host: Node, bot_player_id: int) -> Node2D:
	var preferred_names: Array[StringName] = []
	if bot_player_id == 2:
		# Top/backline center tiles give maximum 2-tile placement reach across the 4x4 board.
		preferred_names = [&"B2", &"B3", &"A2", &"A3", &"C2", &"C3"]
	else:
		preferred_names = [&"C2", &"C3", &"D2", &"D3", &"B2", &"B3"]

	var enemy_emperor := get_emperor_on_board(match_host, 2 if bot_player_id == 1 else 1)
	var best_slot: Node2D = null
	var best_score: float = -9999.0

	for slot_node in get_all_board_slots(match_host):
		if slot_node.is_occupied:
			continue
		var score: float = 0.0
		var pos: Vector2i = slot_node.data.grid_position
		# Prefer center columns (x=1,2) for wider 2-tile deployment coverage
		if pos.x == 1 or pos.x == 2:
			score += 3.5
		# Prefer own side of the board (y=0,1 for P2; y=2,3 for P1)
		if bot_player_id == 2:
			if pos.y == 0:
				score += 4.0
			elif pos.y == 1:
				score += 2.5
		else:
			if pos.y == 3:
				score += 4.0
			elif pos.y == 2:
				score += 2.5
		if preferred_names.has(slot_node.data.slot_name):
			score += 2.0
		if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
			var dist := calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot)
			score += float(mini(dist, 4)) * 1.1
		score += randf_range(0.0, 0.35)
		if score > best_score:
			best_score = score
			best_slot = slot_node
	return best_slot


# ---------------------------------------------------------------------------
# CATEGORY 1: BELIEF CRYSTAL
# ---------------------------------------------------------------------------

func evaluate_belief_crystal(match_host: Node, bot_player: Player) -> Dictionary:
	if bot_player.current_ap >= match_host.OVERALL_MAX_AP:
		return {}
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		if hand_card.get_database_key() == "Belief Crystal" or hand_card.get_database_key() == "BeliefCrystal":
			# Use Belief Crystal when +1 AP unlocks a card in hand that we couldn't otherwise play!
			var unlocks_card: bool = false
			for other_card in bot_player.hand_cards:
				if other_card == hand_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
					continue
				var effective_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player.player_id, other_card.card_data, other_card.current_cost)
				if effective_cost == bot_player.current_ap + 1:
					unlocks_card = true
					break
			if unlocks_card or bot_player.hand_cards.size() >= 7:
				if match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS:
					return {
						"type": "cast_spell",
						"card_name": hand_card.name,
						"card_key": hand_card.get_database_key(),
						"target_card_names": [],
						"score": 120.0,
						"reason": "Ramp +1 AP with Belief Crystal",
					}
	return {}


# ---------------------------------------------------------------------------
# CATEGORY 2: COMBAT ATTACKS
# ---------------------------------------------------------------------------

func collect_attack_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_player_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemy_emperor := get_emperor_on_board(match_host, enemy_player_id)
	var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_player_id)

	# Precompute how many of our attackers can reach each shielded enemy (for shield-pop ordering)
	var attackers_reaching_defender: Dictionary = {}
	for attacker in my_units:
		if attacker.current_attack <= 0 or not status_sys.can_unit_attack(attacker):
			continue
		for defender in enemy_units:
			if match_host.action_validator.validate_attack(bot_player, attacker, defender):
				var list: Array = attackers_reaching_defender.get(defender.name, [])
				list.append(attacker)
				attackers_reaching_defender[defender.name] = list

	# Check combined direct attack lethal on Enemy Emperor
	var total_emperor_damage: int = 0
	if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
		var emp_shielded: bool = status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD)
		var emp_attackers: Array = attackers_reaching_defender.get(enemy_emperor.name, [])
		var atk_values: Array[int] = []
		for emp_attacker in emp_attackers:
			var a_unit := emp_attacker as BaseCard
			if a_unit.current_attack > 0:
				atk_values.append(a_unit.current_attack)
		atk_values.sort()
		for idx in range(atk_values.size()):
			if emp_shielded and idx == 0:
				continue # Smallest attacker pops Sacred Shield
			total_emperor_damage += atk_values[idx]
	var has_board_lethal: bool = (is_instance_valid(enemy_emperor) and not enemy_emp_protected and total_emperor_damage >= enemy_emperor.current_health) or bool(current_lethal_plan.get("is_lethal", false))

	for attacker in my_units:
		if attacker.current_attack <= 0 or not status_sys.can_unit_attack(attacker):
			continue
		for defender in enemy_units:
			if not match_host.action_validator.validate_attack(bot_player, attacker, defender):
				continue

			var score := score_attack_pair(
				match_host,
				attacker,
				defender,
				attackers_reaching_defender.get(defender.name, []),
				has_board_lethal,
				enemy_emp_protected
			)
			if score > 0.25:
				candidates.append({
					"type": "attack",
					"attacker_name": attacker.name,
					"defender_name": defender.name,
					"score": score,
					"reason": "Attack %s with %s" % [defender.card_name, attacker.card_name],
				})


func score_attack_pair(
	match_host: Node,
	attacker: BaseCard,
	defender: BaseCard,
	all_attackers_on_defender: Array,
	has_board_lethal: bool,
	enemy_emp_protected: bool
) -> float:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var def_id: String = defender.get_database_key() if not defender.is_face_down else ""
	var atk_damage: int = attacker.current_attack
	var ignores_shield: bool = status_sys.has_status(attacker, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
	var def_has_shield: bool = (not defender.is_face_down) and status_sys.has_status(defender, GameConstantsScript.StatusType.SACRED_SHIELD) and not ignores_shield
	var attacker_has_shield: bool = status_sys.has_status(attacker, GameConstantsScript.StatusType.SACRED_SHIELD)

	# Hard hazard check: NEVER attack Shiva with ATK < Shiva's ATK!
	if not can_damage_shiva(attacker, defender):
		return -80.0

	# Lethal override on Enemy Emperor!
	if defender.is_emperor_card and has_board_lethal and not enemy_emp_protected:
		var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", [])
		if attacker.is_emperor_card and not pending_emp_buffs.is_empty():
			# Wait to attack with our Emperor until Heart Devourer / Sinhika buff is played!
			return 1850.0
		if def_has_shield:
			# Send the smallest attacker first to pop the Emperor's shield
			var smallest_atk: int = 999
			for a in all_attackers_on_defender:
				smallest_atk = mini(smallest_atk, (a as BaseCard).current_attack)
			if bool(current_lethal_plan.get("pop_shield_with_erge", false)):
				return 1900.0
			return 2250.0 if attacker.current_attack == smallest_atk else 1400.0
		return 2050.0 + float(atk_damage) * 10.0

	# Check retaliation damage
	var can_retaliate: bool = status_sys.can_unit_retaliate(attacker, defender)
	var expected_retaliation: int = defender.current_attack if (can_retaliate and not defender.is_face_down) else (2 if (can_retaliate and defender.is_face_down) else 0)
	if attacker_has_shield:
		expected_retaliation = 0
	# Kala reflects remaining HP on attack!
	if def_id == "Kala":
		expected_retaliation = maxi(0, defender.current_health - (0 if def_has_shield else atk_damage))
		if attacker_has_shield:
			expected_retaliation = 0

	var effective_damage: int = 0 if def_has_shield else atk_damage
	var defender_dies: bool = (not def_has_shield) and effective_damage >= defender.current_health
	var attacker_dies: bool = expected_retaliation >= attacker.current_health

	# Never suicide our own Emperor!
	if attacker.is_emperor_card and attacker_dies:
		return -500.0
	# Be very cautious attacking with our Emperor if taking heavy retaliation (never applies to 0-retaliation Enemy Emperor!)
	if attacker.is_emperor_card and expected_retaliation >= 4 and not defender.is_emperor_card:
		return -25.0

	var score: float = 0.0
	var defender_value: float = evaluate_unit_value(match_host, defender)
	var attacker_value: float = evaluate_unit_value(match_host, attacker)
	var is_aggro: bool = is_aggro_archetype()

	if def_has_shield:
		# Popping Sacred Shield is great — strongly prefer popping with our weakest attacker!
		score += 8.0 + defender_value * 0.35
		if all_attackers_on_defender.size() >= 2:
			var smallest_atk: int = 999
			for a in all_attackers_on_defender:
				smallest_atk = mini(smallest_atk, (a as BaseCard).current_attack)
			if attacker.current_attack == smallest_atk:
				score += 18.0
			else:
				score -= 10.0
	else:
		if defender.is_emperor_card:
			if enemy_emp_protected:
				# Indrajit/Preta on board — hitting Emperor is much lower priority than removing them!
				score += float(effective_damage) * 0.6 - 8.0
			else:
				if is_aggro:
					score += float(effective_damage) * 5.8 + 8.0
					if defender.current_health <= 10:
						score += 14.0
				else:
					score += float(effective_damage) * 3.8
					if defender.current_health <= 8:
						score += 12.0
				if defender_dies:
					score += 2000.0
		else:
			var is_priority_blocker: bool = status_sys.has_status(defender, GameConstantsScript.StatusType.TAUNT) or ENGINE_THREAT_BONUSES.has(def_id)
			if defender_dies:
				if is_aggro and not is_priority_blocker and attacker_dies:
					score += 11.0 + defender_value * 1.15
				else:
					score += 14.0 + defender_value * 1.45
			else:
				score += float(effective_damage) * 1.7 + defender_value * 0.25

	# Pani self-destructs and AoEs all our non-Emperor face-up units for Pani's remaining HP!
	if def_id == "Pani":
		var my_heroes_count: int = 0
		for u in get_board_units(match_host, attacker.get_owner_player_id()):
			if not u.is_emperor_card and not u.is_face_down:
				my_heroes_count += 1
		if my_heroes_count >= 2:
			score -= float(defender.current_health) * float(my_heroes_count) * 1.6

	# Retaliation & survival cost
	if attacker_dies:
		score -= attacker_value * 1.25
		# Good trade if we kill a more valuable threat or finish an engine!
		if defender_dies and defender_value >= attacker_value * 0.9:
			score += 6.0
	else:
		score -= float(expected_retaliation) * 1.15
		if defender_dies:
			# Free kill (clean value trade)!
			score += 10.0

	# Don't wake up a Sleeping high-ATK enemy unless we can kill it!
	if not defender.is_face_down and status_sys.has_status(defender, GameConstantsScript.StatusType.SLUMBER) and not defender_dies:
		score -= 14.0

	return score


# ---------------------------------------------------------------------------
# CATEGORY 3: SPELLS
# ---------------------------------------------------------------------------

func collect_spell_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var seen_keys: Dictionary = {}

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.card_type_enum != GameConstantsScript.CardType.SPELL:
			continue
		var card_id: String = hand_card.get_database_key()
		if seen_keys.has(card_id):
			continue
		if match_host.action_validator.validate_cast_spell(bot_player, hand_card) != GameConstantsScript.PlacementReply.SUCCESS:
			continue
		seen_keys[card_id] = true

		var eval_result := evaluate_spell_cast(match_host, bot_player_id, hand_card)
		var score: float = float(eval_result.get("score", -999.0))
		if score > 0.5:
			candidates.append({
				"type": "cast_spell",
				"card_name": hand_card.name,
				"card_key": card_id,
				"target_card_names": eval_result.get("targets", []),
				"score": score,
				"reason": "Cast %s" % hand_card.card_name,
			})


func evaluate_spell_cast(match_host: Node, bot_player_id: int, spell_card: BaseCard) -> Dictionary:
	var card_id: String = spell_card.get_database_key()
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)

	var targeting_info: Dictionary = match_host.effect_manager.get_spell_targeting_info(spell_card.card_data, bot_player_id)
	var mode: String = str(targeting_info.get("mode", "none"))
	var valid_candidates: Array = targeting_info.get("candidates", [])
	if mode != "none" and valid_candidates.is_empty():
		return {"score": -999.0, "targets": []}

	match card_id:
		"Gospel":
			if bot_player.hand_cards.size() >= 9 or bot_player.deck_cards.is_empty():
				return {"score": -10.0, "targets": []}
			var hand_bonus: float = 16.0 if bot_player.hand_cards.size() <= 4 else 8.5
			return {"score": hand_bonus, "targets": []}

		"Asceticism":
			var injured_count := count_injured_allied_heroes(match_host, bot_player_id)
			if injured_count <= 0 or bot_player.hand_cards.size() >= 9 or bot_player.deck_cards.is_empty():
				return {"score": -10.0, "targets": []}
			var draw_score: float = float(injured_count) * 11.0 - (4.0 if injured_count == 1 else 0.0)
			return {"score": draw_score, "targets": []}

		"Smelting Oven":
			if bot_player.hand_cards.size() >= 9:
				return {"score": -10.0, "targets": []}
			return {"score": 13.5 if bot_player.hand_cards.size() <= 5 else 7.0, "targets": []}

		"Cursed Mirror":
			if not is_instance_valid(my_emperor) or not is_instance_valid(my_emperor.card_is_in_slot):
				return {"score": -10.0, "targets": []}
			var empty_adj: int = 0
			for adj_slot in match_host.card_manager.placement.get_adjacent_slots(my_emperor.card_is_in_slot):
				if not adj_slot.is_occupied:
					empty_adj += 1
			if empty_adj == 0:
				return {"score": -10.0, "targets": []}
			var mirror_score: float = float(empty_adj) * 6.5
			if my_emperor.current_health <= 12 or enemy_units.size() >= 2:
				mirror_score += 7.0
			return {"score": mirror_score, "targets": []}

		"Curse", "Curse: Paralysis", "Curse: Slumber", "Curse: Grounded", "Curse: Blind":
			var next_curse: int = int(status_sys.peek_lp_queue(bot_player_id, 0))
			if card_id == "Curse: Paralysis": next_curse = GameConstantsScript.StatusType.PARALYZED
			elif card_id == "Curse: Slumber": next_curse = GameConstantsScript.StatusType.SLUMBER
			elif card_id == "Curse: Grounded": next_curse = GameConstantsScript.StatusType.GROUNDED
			elif card_id == "Curse: Blind": next_curse = GameConstantsScript.StatusType.BLINDNESS
			return pick_best_curse_target(match_host, bot_player_id, valid_candidates, next_curse, 0.0)

		"Evil Murmur":
			var score: float = 0.0
			for unit in enemy_units:
				if unit.is_face_down or unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				if unit.get_database_key() in CURSE_BENEFIT_UNITS:
					score -= 14.0
				elif not status_sys.has_status(unit, GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE) and not status_sys.has_status(unit, GameConstantsScript.StatusType.CURSE_IMMUNE):
					score += 7.5 if not status_sys.has_negative_status(unit) else 2.5
			for ally in my_units:
				if ally.is_face_down or ally.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				if ally.get_database_key() in CURSE_BENEFIT_UNITS:
					score += 9.5
				elif not status_sys.has_status(ally, GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE):
					score -= 5.0
			return {"score": score, "targets": []}

		"Soul Smasher":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var is_cursed: bool = status_sys.has_negative_status(unit)
				var dmg: int = 4 if is_cursed else 2
				var s := score_spell_damage_target(match_host, unit, dmg)
				if is_cursed:
					s += 7.0
				elif not (dmg >= unit.current_health):
					s -= 5.0 # Prefer holding Soul Smasher for a cursed target or a clean kill
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Soul Freeze":
			var net_value: float = 0.0
			for unit in enemy_units:
				if unit.is_face_down or unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				var dmg: int = 3 if status_sys.has_negative_status(unit) else 1
				net_value += score_spell_damage_target(match_host, unit, dmg) * 0.75
			for ally in my_units:
				if ally.is_face_down or ally.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				var dmg: int = 3 if status_sys.has_negative_status(ally) else 1
				if dmg >= ally.current_health and not status_sys.has_status(ally, GameConstantsScript.StatusType.SACRED_SHIELD):
					net_value -= evaluate_unit_value(match_host, ally) * 1.15
				else:
					net_value -= float(dmg) * 1.2
			return {"score": net_value - 2.0, "targets": []}

		"Fair Trade":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			var heal_bonus: float = float(mini(3, my_emperor.max_health - my_emperor.current_health)) * 2.2 if is_instance_valid(my_emperor) else 0.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var s := score_spell_damage_target(match_host, unit, 3) + heal_bonus
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Forbidden Fruit":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			var ff_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Forbidden Fruit")
			for cand in valid_candidates:
				var unit := cand as BaseCard
				var s: float = -10.0
				if unit.get_owner_player_id() == enemy_id:
					if ff_lethal and unit.is_emperor_card:
						s = 2000.0
					else:
						s = score_spell_damage_target(match_host, unit, 4)
				else:
					var missing_hp: int = unit.max_health - unit.current_health
					if missing_hp >= 3:
						s = float(mini(4, missing_hp)) * (4.2 if unit.is_emperor_card else 2.4)
						if unit.is_emperor_card and unit.current_health <= 10:
							s += 14.0
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Degenerate":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.get_owner_player_id() != bot_player_id:
					continue
				var current_val := evaluate_unit_value(match_host, ally)
				# 6/6 Demon is worth ~16.5; transform weak/damaged allies into a 6/6 powerhouse!
				var upgrade_gain: float = 18.0 - current_val
				if upgrade_gain > 5.0 and upgrade_gain > best_score:
					best_score = upgrade_gain + 6.0
					best_target = ally
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Scorch", "Evil Fury":
			var is_empowered: bool = (card_id == "Evil Fury" and is_instance_valid(my_emperor) and my_emperor.current_health <= 10)
			var dmg: int = 3 if is_empowered else 1
			var net_value: float = 0.0
			for unit in enemy_units:
				if unit.is_face_down or unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				net_value += score_spell_damage_target(match_host, unit, dmg) * 0.72
			var newly_injured_allies: int = 0
			for ally in my_units:
				if ally.is_face_down or ally.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				if dmg >= ally.current_health and not status_sys.has_status(ally, GameConstantsScript.StatusType.SACRED_SHIELD):
					net_value -= evaluate_unit_value(match_host, ally) * 1.2
				else:
					if ally.current_health == ally.max_health:
						newly_injured_allies += 1
						var ally_id := ally.get_database_key()
						if ally_id in ["Alambusa", "Hariti", "Nivatakavaca"]:
							net_value += 5.0
					net_value -= float(dmg) * 0.65
			if newly_injured_allies > 0 and has_injured_payoff_in_hand(bot_player):
				net_value += float(newly_injured_allies) * 3.8
			return {"score": net_value - 1.5, "targets": []}

		"Moksha", "Grim Reaper", "Wrath of God", "Mutating Poison":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var unit_val := evaluate_unit_value(match_host, unit)
				var s: float = unit_val * 1.55 + 6.0
				if unit_val < 5.0:
					s -= 9.0 # Save hard removal for real threats
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Piety Test":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var is_injured: bool = unit.current_health < unit.max_health
				var dmg: int = 5 if is_injured else 2
				var s := score_spell_damage_target(match_host, unit, dmg)
				if is_injured:
					s += 7.0
				elif dmg < unit.current_health:
					s -= 5.0
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Calamity":
			var missing_emp_hp: int = maxi(0, my_emperor.max_health - my_emperor.current_health) if is_instance_valid(my_emperor) else 0
			if missing_emp_hp <= 1:
				return {"score": -10.0, "targets": []}
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var s := score_spell_damage_target(match_host, unit, missing_emp_hp)
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Iron Body":
			var non_taunt_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
					if not status_sys.has_status(ally, GameConstantsScript.StatusType.TAUNT):
						non_taunt_allies += 1
			if non_taunt_allies == 0:
				return {"score": -10.0, "targets": []}
			return {"score": float(non_taunt_allies) * 5.5 + (5.0 if enemy_units.size() >= 2 else 0.0), "targets": []}

		"Heart Devourer":
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				var hd_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("needs_emperor_buff_cards", []) as Array).has("Heart Devourer")
				if hd_lethal:
					return {"score": 2420.0, "targets": []}
				var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, enemy_units)
				if bool(emp_reach["hits_emperor"]):
					var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)
					if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
						if (my_emperor.current_attack + 4) >= enemy_emperor.current_health and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
							return {"score": 2400.0, "targets": []}
						return {"score": 24.0 if is_aggro_archetype() else 18.0, "targets": []}
				if bool(emp_reach["can_reach"]):
					return {"score": 16.0 if not bool(emp_reach["needs_move"]) else 14.0, "targets": []}
			return {"score": -10.0, "targets": []}

		"Shadow Contract":
			var cursed_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and status_sys.has_negative_status(ally):
					cursed_allies += 1
			return {"score": float(cursed_allies) * 8.0 - 4.0, "targets": []}

		"Pipedream Reverb":
			var synergy_count: int = 0
			for ally in my_units:
				if not ally.is_face_down and ally.get_database_key() in CURSE_BENEFIT_UNITS:
					synergy_count += 1
			if synergy_count <= 0:
				return {"score": -10.0, "targets": []}
			return {"score": float(synergy_count) * 14.0, "targets": []}

		"Blood Offering":
			var enemy_loss: float = 0.0
			var ally_loss: float = 0.0
			for u in enemy_units:
				if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(u):
					enemy_loss += evaluate_unit_value(match_host, u)
			for u in my_units:
				if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(u):
					ally_loss += evaluate_unit_value(match_host, u)
			return {"score": (enemy_loss - ally_loss) * 1.15 - 4.0, "targets": []}

		"Pious Prayer":
			if not is_instance_valid(my_emperor) or my_emperor.current_health >= my_emperor.max_health - 2:
				return {"score": -10.0, "targets": []}
			var best_target: BaseCard = null
			var best_atk: int = 0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.current_attack > best_atk:
					best_atk = u.current_attack
					best_target = u
			if best_target == null or best_atk < 3:
				return {"score": -10.0, "targets": []}
			return {"score": float(mini(best_atk, my_emperor.max_health - my_emperor.current_health)) * 3.0, "targets": [best_target.name]}

		"Vicious Wish":
			if bot_player.hand_cards.size() >= 8:
				return {"score": -10.0, "targets": []}
			return {"score": 14.0, "targets": []}

		_:
			# Generic fallback for any other spell (e.g. Purge, Vicious Wish, Best Defense, Hallucination)
			if mode == "none":
				return {"score": 7.0 if not enemy_units.is_empty() else 1.5, "targets": []}
			var best_enemy: BaseCard = null
			var best_val: float = -1.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() == enemy_id:
					var v := evaluate_unit_value(match_host, u)
					if v > best_val:
						best_val = v
						best_enemy = u
			if best_enemy != null:
				return {"score": best_val * 0.9, "targets": [best_enemy.name]}
			return {"score": -5.0, "targets": []}


func score_spell_damage_target(match_host: Node, target: BaseCard, damage_amount: int) -> float:
	if not is_instance_valid(target) or target.current_health <= 0:
		return -10.0
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var target_value: float = evaluate_unit_value(match_host, target)
	if status_sys.has_status(target, GameConstantsScript.StatusType.SACRED_SHIELD):
		return 5.0 + target_value * 0.25 if damage_amount <= 2 else 2.0
	if target.is_emperor_card:
		if is_emperor_protected_from_lethal(match_host, target.get_owner_player_id()):
			return float(damage_amount) * 0.8
		if damage_amount >= target.current_health:
			return 2100.0
		if is_aggro_archetype():
			return float(damage_amount) * 4.8 + (10.0 if target.current_health <= 10 else 4.0)
		return float(damage_amount) * 3.5 + (8.0 if target.current_health <= 8 else 0.0)
	if damage_amount >= target.current_health:
		return 13.0 + target_value * 1.45
	return float(damage_amount) * 2.1 + target_value * 0.25


func pick_best_curse_target(match_host: Node, bot_player_id: int, valid_candidates: Array, curse_status: int, base_bonus: float) -> Dictionary:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var best_target: BaseCard = null
	var best_score: float = -10.0
	var has_empty_slot: bool = false
	for slot_node in get_all_board_slots(match_host):
		if not slot_node.is_occupied:
			has_empty_slot = true
			break

	for cand in valid_candidates:
		var unit := cand as BaseCard
		if not is_instance_valid(unit) or unit.is_face_down:
			continue
		if status_sys.has_status(unit, GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE) or status_sys.has_status(unit, GameConstantsScript.StatusType.CURSE_IMMUNE):
			continue
		var unit_id: String = unit.get_database_key()

		# Smart self-curse synergy! (Cursing own Satan pops a FREE 6/6 Demon!)
		if unit.get_owner_player_id() == bot_player_id:
			if unit_id == "Satan" and has_empty_slot:
				var satan_score := 38.0 + base_bonus
				if satan_score > best_score:
					best_score = satan_score
					best_target = unit
			elif unit_id == "Dumuzid":
				var d_score := 17.0 + base_bonus
				if d_score > best_score:
					best_score = d_score
					best_target = unit
			elif unit_id == "Sion":
				var my_emp := get_emperor_on_board(match_host, bot_player_id)
				if is_instance_valid(my_emp) and my_emp.current_health <= my_emp.max_health - 3:
					var s_score := 13.0 + base_bonus
					if s_score > best_score:
						best_score = s_score
						best_target = unit
			continue

		# Enemy target: NEVER curse enemy Satan/Dumuzid/Ashmodai/Sion!
		if unit.get_owner_player_id() != enemy_id:
			continue
		if unit_id in CURSE_BENEFIT_UNITS:
			continue

		var score: float = base_bonus
		if unit.is_emperor_card:
			# Score cursing an enemy Emperor by actual disruption rather than raw 20 HP stat weight
			if curse_status == GameConstantsScript.StatusType.PARALYZED or curse_status == GameConstantsScript.StatusType.SLUMBER:
				score += 11.0 + float(unit.current_attack) * 2.2
			elif curse_status == GameConstantsScript.StatusType.BLINDNESS:
				score += float(unit.current_attack) * 2.2 - (4.0 if unit.current_attack <= 0 else 0.0)
			else:
				score += 3.5
		else:
			score += evaluate_unit_value(match_host, unit) * 0.95
			if curse_status == GameConstantsScript.StatusType.PARALYZED or curse_status == GameConstantsScript.StatusType.SLUMBER:
				score += float(unit.current_attack) * 1.5
			elif curse_status == GameConstantsScript.StatusType.BLINDNESS:
				score += float(unit.current_attack) * 1.3
			elif curse_status == GameConstantsScript.StatusType.GROUNDED:
				score += float(unit.current_move_range) * 2.2
		if status_sys.has_status(unit, curse_status):
			score -= 12.0
		if not status_sys.has_negative_status(unit):
			score += 5.5

		if score > best_score:
			best_score = score
			best_target = unit

	return {"score": best_score, "targets": [best_target.name] if best_target != null else []}


func has_injured_payoff_in_hand(bot_player: Player) -> bool:
	for card in bot_player.hand_cards:
		if is_instance_valid(card) and card.get_database_key() in ["Aghora", "Andhaka", "Raka", "Ahi", "Asceticism", "Moksha", "Piety Test"]:
			return true
	return false


func has_card_in_hand_by_id(bot_player: Player, target_card_id: String) -> bool:
	for card in bot_player.hand_cards:
		if is_instance_valid(card) and card.get_database_key() == target_card_id:
			return true
	return false


# ---------------------------------------------------------------------------
# CATEGORY 4: EMPEROR SKILL
# ---------------------------------------------------------------------------

func collect_emperor_skill_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bool(match_host.emperor_skill_used.get(bot_player_id, false)):
		return
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emperor) or my_emperor.card_data == null:
		return
	if not my_emperor.card_data.has_active_emperor_skill():
		return
	if not match_host.effect_manager.status_system.can_use_emperor_skill(my_emperor):
		return
	if not my_emperor.can_perform_action(BaseCard.ActionType.ATTACK):
		return
	var skill_cost: int = my_emperor.card_data.get_emperor_skill_ap_cost()
	if bot_player.current_ap < skill_cost:
		return

	var targeting_info: Dictionary = match_host.effect_manager.get_emperor_skill_targeting_info(my_emperor, bot_player_id)
	var mode: String = str(targeting_info.get("mode", "none"))
	var valid_candidates: Array = targeting_info.get("candidates", [])

	if my_emperor.get_database_key() == "Emperor of Lost Paradise":
		if mode != "none" and valid_candidates.is_empty():
			return
		var next_curse: int = int(match_host.effect_manager.status_system.peek_lp_queue(bot_player_id, 0))
		var pick := pick_best_curse_target(match_host, bot_player_id, valid_candidates, next_curse, 5.5)
		if float(pick.get("score", -1.0)) > 4.0:
			candidates.append({
				"type": "emperor_skill",
				"target_card_names": pick.get("targets", []),
				"score": float(pick["score"]),
				"reason": "Use Patricia Emperor Skill",
			})
	else:
		# Veda Emperor (Equip 1/0 Katar) — only use if no stronger artifact is equipped
		# and Emperor has no good immediate attack right now.
		var equipped_snapshot: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(my_emperor)
		var existing_bonus_atk: int = int(equipped_snapshot.get("artifact_attack", 0))
		var existing_bonus_hp: int = int(equipped_snapshot.get("artifact_health", 0))
		if existing_bonus_atk >= 1 or existing_bonus_hp >= 1 or bool(equipped_snapshot.get("has_artifact", false)):
			return
		# If Emperor already has ATK > 0 and can attack something right now, let attack compete first
		var has_good_attack_now: bool = false
		if my_emperor.current_attack > 0:
			for enemy in get_board_units(match_host, 2 if bot_player_id == 1 else 1):
				if match_host.action_validator.validate_attack(bot_player, my_emperor, enemy):
					has_good_attack_now = true
					break
		if not has_good_attack_now:
			candidates.append({
				"type": "emperor_skill",
				"target_card_names": [],
				"score": 8.5,
				"reason": "Equip Katar via Veda Emperor Skill",
			})


# ---------------------------------------------------------------------------
# CATEGORY 5: ARTIFACTS
# ---------------------------------------------------------------------------

func collect_artifact_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var my_units := get_board_units(match_host, bot_player_id)
	var seen_keys: Dictionary = {}

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.card_type_enum != GameConstantsScript.CardType.ARTIFACT:
			continue
		var card_id: String = hand_card.get_database_key()
		if seen_keys.has(card_id):
			continue
		seen_keys[card_id] = true

		var best_slot: Node2D = null
		var best_score: float = -10.0

		for ally in my_units:
			if not is_instance_valid(ally.card_is_in_slot):
				continue
			if match_host.action_validator.validate_play_card(bot_player, hand_card, ally.card_is_in_slot) != GameConstantsScript.PlacementReply.SUCCESS:
				continue
			var existing: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(ally)
			var existing_name: String = str(existing.get("artifact_name", ""))
			var existing_power: float = float(int(existing.get("artifact_attack", 0))) * 2.2 + float(int(existing.get("artifact_health", 0))) * 1.4
			var new_atk: int = hand_card.card_data.artifact_data.bonus_attack if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else hand_card.base_attack
			var new_hp: int = hand_card.card_data.artifact_data.bonus_health if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else hand_card.base_health
			var new_power: float = float(new_atk) * 2.4 + float(new_hp) * 1.6
			if card_id in ["Kaumodaki", "Jade Sphere", "Prickly Robe", "Vajra"]:
				new_power += 5.0
			# Protect Prickly Robe on OTK/aggro decks when combo pieces are available
			if existing_name == "Prickly Robe" and card_id != "Prickly Robe" and (deck_archetype == "otk_combo" or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya")):
				continue
			if card_id == "Prickly Robe" and (deck_archetype == "otk_combo" or deck_archetype == "aggro_meta"):
				new_power += 11.0
				if existing_name != "Prickly Robe" and (has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya")):
					new_power += 12.0
			var gain: float = new_power - existing_power
			if gain >= 2.0:
				var score: float = 9.0 + gain
				if score > best_score:
					best_score = score
					best_slot = ally.card_is_in_slot

		if is_instance_valid(best_slot):
			candidates.append({
				"type": "play_card",
				"card_key": card_id,
				"card_name": hand_card.name,
				"slot_name": best_slot.data.slot_name,
				"is_face_down": false,
				"target_card_names": [],
				"score": best_score,
				"reason": "Equip %s" % hand_card.card_name,
			})


# ---------------------------------------------------------------------------
# CATEGORY 6: PLAY UNITS (FACE-UP & SET) + SMART POSITIONING + BATTLECRY TARGETS
# ---------------------------------------------------------------------------

func collect_play_unit_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var all_slots := get_all_board_slots(match_host)
	var seen_keys: Dictionary = {}

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		if hand_card.card_type_enum in [GameConstantsScript.CardType.EMPEROR, GameConstantsScript.CardType.SPELL, GameConstantsScript.CardType.ARTIFACT]:
			continue
		var card_id: String = hand_card.get_database_key()
		if seen_keys.has(card_id):
			continue
		seen_keys[card_id] = true

		# Fast AP pre-check before querying all 16 board slots
		var effective_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		if bot_player.current_ap < effective_cost:
			continue

		# Collect all valid slots for this unit
		var valid_slots: Array[Node2D] = []
		for slot_node in all_slots:
			if slot_node.is_occupied:
				continue
			if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
				valid_slots.append(slot_node)
		if valid_slots.is_empty():
			continue

		# Evaluate Battlecry targeting & synergy bonus
		var bc_eval := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, hand_card)
		var bc_bonus: float = float(bc_eval.get("bonus", 0.0))
		var bc_targets: Array = bc_eval.get("targets", [])
		var should_hold_face_up: bool = bool(bc_eval.get("hold_face_up", false))

		# Base card play value: favors playing on-curve stats + effects
		var base_play_score: float = 8.0 + float(hand_card.base_attack) * 1.45 + float(hand_card.base_health) * 1.05 + float(effective_cost) * 1.35 + bc_bonus
		if ENGINE_THREAT_BONUSES.has(card_id):
			base_play_score += float(ENGINE_THREAT_BONUSES[card_id]) * 0.65

		# Pick best placement slot for this unit
		var best_slot: Node2D = null
		var best_slot_score: float = -9999.0
		for slot_node in valid_slots:
			var pos_score := score_unit_placement_slot(match_host, bot_player_id, hand_card, slot_node)
			if pos_score > best_slot_score:
				best_slot_score = pos_score
				best_slot = slot_node

		if is_instance_valid(best_slot):
			if not should_hold_face_up:
				candidates.append({
					"type": "play_card",
					"card_key": card_id,
					"card_name": hand_card.name,
					"slot_name": best_slot.data.slot_name,
					"is_face_down": false,
					"target_card_names": bc_targets,
					"score": base_play_score + best_slot_score,
					"reason": "Play %s at %s" % [hand_card.card_name, str(best_slot.data.slot_name)],
				})
			elif bot_player.current_ap >= effective_cost and get_board_units(match_host, bot_player_id).size() <= 2:
				# If Battlecry has no valid target yet (e.g. Belial with no cursed ally),
				# optionally Set face-down to preserve Battlecry for a future Flip!
				candidates.append({
					"type": "play_card",
					"card_key": card_id,
					"card_name": hand_card.name,
					"slot_name": best_slot.data.slot_name,
					"is_face_down": true,
					"target_card_names": [],
					"score": 6.0 + best_slot_score * 0.5,
					"reason": "Set %s face-down at %s" % [hand_card.card_name, str(best_slot.data.slot_name)],
				})


func evaluate_unit_battlecry_and_targets(match_host: Node, bot_player_id: int, hand_card: BaseCard) -> Dictionary:
	var card_id: String = hand_card.get_database_key()
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)

	var enter_info: Dictionary = match_host.effect_manager.get_card_enter_targeting_info(hand_card, bot_player_id)
	var mode: String = str(enter_info.get("mode", "none"))
	var valid_candidates: Array = enter_info.get("candidates", [])

	match card_id:
		"Dimme":
			if is_instance_valid(enemy_emperor) and not is_emperor_protected_from_lethal(match_host, enemy_id):
				var dimme_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Dimme")
				if dimme_lethal:
					return {"bonus": 2020.0, "targets": [], "hold_face_up": false}
				if enemy_emperor.current_health <= 3 and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
					return {"bonus": 2050.0, "targets": [], "hold_face_up": false}
				return {"bonus": 14.0 if is_aggro_archetype() else 10.5, "targets": [], "hold_face_up": false}
			return {"bonus": 2.0, "targets": [], "hold_face_up": false}

		"Tunda":
			if is_instance_valid(my_emperor) and not status_sys.has_status(my_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
				return {"bonus": 9.5, "targets": [], "hold_face_up": false}
			return {"bonus": 1.0, "targets": [], "hold_face_up": false}

		"Ganesa":
			if valid_candidates.is_empty():
				return {"bonus": 0.0, "targets": [], "hold_face_up": false}
			var best_ally: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.current_health <= 1:
					continue # Don't kill our own 1 HP ally!
				var s: float = float(ally.current_health) * 1.2
				if ally.get_database_key() in ["Alambusa", "Hariti", "Nivatakavaca"] and ally.current_health == ally.max_health:
					s += 12.0
				elif ally.current_health == ally.max_health:
					s += 4.5
				if s > best_s:
					best_s = s
					best_ally = ally
			if best_ally != null:
				return {"bonus": 6.5, "targets": [best_ally.name], "hold_face_up": false}
			return {"bonus": -2.0, "targets": [valid_candidates[0].name], "hold_face_up": false}

		"Dasa":
			var net: float = 0.0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					net += 6.5 if e.current_health == 1 else 2.2
			for a in my_units:
				if not a.is_face_down and a.card_type_enum == GameConstantsScript.CardType.HERO:
					if a.current_health == 1 and not status_sys.has_status(a, GameConstantsScript.StatusType.SACRED_SHIELD):
						net -= evaluate_unit_value(match_host, a) * 1.1
					elif a.get_database_key() in ["Alambusa", "Hariti", "Nivatakavaca"] and a.current_health == a.max_health:
						net += 5.5
			return {"bonus": net, "targets": [], "hold_face_up": false}

		"Beelzebub":
			var net: float = 0.0
			for e in enemy_units:
				if e.is_face_down:
					continue
				var dmg: int = 2 if status_sys.has_negative_status(e) else 1
				net += score_spell_damage_target(match_host, e, dmg) * 0.65
			for a in my_units:
				if a.is_face_down:
					continue
				var dmg: int = 2 if status_sys.has_negative_status(a) else 1
				if a.is_emperor_card:
					net -= float(dmg) * 2.0
				elif dmg >= a.current_health and not status_sys.has_status(a, GameConstantsScript.StatusType.SACRED_SHIELD):
					net -= evaluate_unit_value(match_host, a) * 0.9
			return {"bonus": net, "targets": [], "hold_face_up": false}

		"Daagon":
			var total_cursed := count_cursed_units(match_host, 0)
			var dmg := 1 + total_cursed
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() == enemy_id:
					var s := score_spell_damage_target(match_host, e, dmg)
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.75, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": -3.0, "targets": [], "hold_face_up": false}

		"Raka":
			var injured := count_injured_allied_heroes(match_host, bot_player_id)
			var dmg := 2 + injured
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() == enemy_id:
					var s := score_spell_damage_target(match_host, e, dmg)
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.8 + float(injured) * 2.5, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": -2.0, "targets": [], "hold_face_up": false}

		"Bunny Mastema":
			var best_target: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				var s: float = -10.0
				if u.get_owner_player_id() == enemy_id and u.current_attack > 2:
					s = score_spell_damage_target(match_host, u, 2)
				elif u.get_owner_player_id() == bot_player_id and u.current_attack <= 2:
					s = 7.5 + evaluate_unit_value(match_host, u) * 0.2
				if s > best_s:
					best_s = s
					best_target = u
			if best_target != null:
				return {"bonus": best_s * 0.65, "targets": [best_target.name], "hold_face_up": false}
			return {"bonus": -1.5, "targets": [], "hold_face_up": false}

		"Belial":
			if valid_candidates.is_empty():
				return {"bonus": -15.0, "targets": [], "hold_face_up": true}
			var best_ally: BaseCard = null
			var best_gain: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.get_owner_player_id() != bot_player_id:
					continue
				var gain := 19.0 - evaluate_unit_value(match_host, ally)
				if gain > best_gain:
					best_gain = gain
					best_ally = ally
			if best_ally != null and best_gain > 3.0:
				return {"bonus": best_gain + 8.0, "targets": [best_ally.name], "hold_face_up": false}
			return {"bonus": -10.0, "targets": [], "hold_face_up": true}

		"Adrammelech":
			var cursed_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and status_sys.has_negative_status(ally):
					cursed_allies += 1
			return {"bonus": float(cursed_allies) * 9.5 - (3.0 if cursed_allies == 0 else 0.0), "targets": [], "hold_face_up": false}

		"Remmon":
			var has_demon: bool = has_board_unit_by_id(match_host, bot_player_id, "Demon")
			var cursed_allies := count_cursed_units(match_host, bot_player_id)
			return {"bonus": (10.0 + float(cursed_allies) * 6.0) if (has_demon and cursed_allies > 0) else 0.0, "targets": [], "hold_face_up": false}

		"Aghora", "Andhaka":
			var injured := count_injured_allied_heroes(match_host, bot_player_id)
			return {"bonus": float(injured) * 5.5, "targets": [], "hold_face_up": false}

		"Ahi":
			var injured := count_injured_allied_heroes(match_host, bot_player_id)
			return {"bonus": float(injured) * 6.0 - (4.0 if injured == 0 else 0.0), "targets": [], "hold_face_up": false}

		"Shiva":
			var small_enemies: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO and e.current_attack < 5:
					small_enemies += 1
			return {"bonus": 10.0 + float(small_enemies) * 11.0, "targets": [], "hold_face_up": false}

		"Carvaka":
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() == enemy_id:
					var self_dmg := e.current_attack
					var s := score_spell_damage_target(match_host, e, self_dmg)
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.7, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": 2.0, "targets": [], "hold_face_up": false}

		"Daitya":
			# Stall4Robe OTK check: Prickly Robe on Emperor + Daitya targeting allied Alaksmi (+ Kubera = infinite ping loop!)
			var has_prickly_robe: bool = false
			if is_instance_valid(my_emperor):
				var emp_artifact: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(my_emperor)
				has_prickly_robe = str(emp_artifact.get("artifact_name", "")) == "Prickly Robe"
			var has_kubera: bool = has_board_unit_by_id(match_host, bot_player_id, "Kubera")
			var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)

			if has_prickly_robe and is_instance_valid(enemy_emperor) and not enemy_emp_protected:
				var best_alaksmi: BaseCard = null
				for cand in valid_candidates:
					var u := cand as BaseCard
					if u.get_owner_player_id() == bot_player_id and not u.is_face_down and u.get_database_key() == "Alaksmi":
						if best_alaksmi == null or u.current_health > best_alaksmi.current_health:
							best_alaksmi = u
				if best_alaksmi != null:
					if has_kubera:
						return {"bonus": 2500.0, "targets": [best_alaksmi.name], "hold_face_up": false}
					if best_alaksmi.current_health >= 3:
						var expected_hits: int = mini(hand_card.base_health, best_alaksmi.current_health)
						var expected_burn: int = expected_hits * 2
						var burn_bonus: float = 2200.0 if expected_burn >= enemy_emperor.current_health else (float(expected_burn) * 4.5 + 8.0)
						return {"bonus": burn_bonus, "targets": [best_alaksmi.name], "hold_face_up": false}

			# Otherwise use Daitya as strong removal against an enemy hero with <= 4 HP
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() != enemy_id:
					continue
				if e.current_health <= hand_card.base_health:
					var s := evaluate_unit_value(match_host, e) * 1.35 + 4.0
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.65, "targets": [best_enemy.name], "hold_face_up": false}
			if deck_archetype == "otk_combo":
				return {"bonus": -14.0, "targets": [], "hold_face_up": true}
			return {"bonus": -3.0, "targets": [], "hold_face_up": false}

		"Erge":
			var erge_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Erge")
			if erge_lethal and is_instance_valid(enemy_emperor) and valid_candidates.has(enemy_emperor):
				var erge_bonus: float = 2220.0 if bool(current_lethal_plan.get("pop_shield_with_erge", false)) else 2005.0
				return {"bonus": erge_bonus, "targets": [enemy_emperor.name], "hold_face_up": false}
			var best_target: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() != enemy_id:
					continue
				var s := score_spell_damage_target(match_host, u, 2)
				if s > best_s:
					best_s = s
					best_target = u
			if best_target != null:
				return {"bonus": best_s * (0.95 if is_aggro_archetype() else 0.78), "targets": [best_target.name], "hold_face_up": false}
			return {"bonus": -1.0, "targets": [], "hold_face_up": false}

		"Vodnik":
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() != enemy_id or e.is_emperor_card:
					continue
				var s := evaluate_unit_value(match_host, e) * 1.2
				if status_sys.has_status(e, GameConstantsScript.StatusType.TAUNT) or status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD):
					s += 6.0
				if e.equipped_artifact != null:
					s += 5.0
				if e.current_attack > e.base_attack or e.current_health > e.base_health:
					s += 4.5
				if s > best_s:
					best_s = s
					best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.7, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": 1.0, "targets": [], "hold_face_up": false}

		"Befana":
			var best_set: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() == enemy_id and u.is_face_down:
					var s := 10.5
					if s > best_s:
						best_s = s
						best_set = u
			if best_set != null:
				return {"bonus": best_s, "targets": [best_set.name], "hold_face_up": false}
			return {"bonus": 0.5, "targets": [], "hold_face_up": false}

		"Heros":
			var highest_cost: int = -1
			var all_heroes: Array[BaseCard] = []
			for u in get_board_units(match_host, 0):
				if u.is_face_down or u.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				all_heroes.append(u)
				var u_cost: int = u.base_cost
				if u_cost > highest_cost:
					highest_cost = u_cost
			if highest_cost < 0:
				return {"bonus": -20.0, "targets": [], "hold_face_up": false}
			var any_ally_tied: bool = false
			var highest_enemy_val: float = 0.0
			for u in all_heroes:
				if u.base_cost == highest_cost:
					if u.get_owner_player_id() == bot_player_id:
						any_ally_tied = true
					else:
						highest_enemy_val = maxf(highest_enemy_val, evaluate_unit_value(match_host, u))
			if any_ally_tied:
				return {"bonus": -40.0, "targets": [], "hold_face_up": false}
			return {"bonus": 22.0 + highest_enemy_val * 0.9, "targets": [], "hold_face_up": false}

		"Sappo Feruso":
			var best_enemy_val: float = 0.0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					best_enemy_val = maxf(best_enemy_val, evaluate_unit_value(match_host, e))
			if best_enemy_val >= 7.0:
				return {"bonus": best_enemy_val * 1.15 - 4.0, "targets": [], "hold_face_up": false}
			return {"bonus": -12.0, "targets": [], "hold_face_up": false}

		"Lamastu":
			var best_ally: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.get_owner_player_id() != bot_player_id:
					continue
				var missing_hp: int = ally.max_health - ally.current_health
				if missing_hp <= 0:
					continue
				var s: float = float(mini(3, missing_hp)) * (3.6 if ally.is_emperor_card else 2.2)
				if s > best_s:
					best_s = s
					best_ally = ally
			if best_ally != null:
				return {"bonus": best_s, "targets": [best_ally.name], "hold_face_up": false}
			return {"bonus": -1.5, "targets": [], "hold_face_up": false}

		"Nintu":
			if is_instance_valid(my_emperor):
				var missing_emp_hp: int = my_emperor.max_health - my_emperor.current_health
				if missing_emp_hp >= 2:
					return {"bonus": float(mini(4, missing_emp_hp)) * 3.2, "targets": [], "hold_face_up": false}
			return {"bonus": 0.0, "targets": [], "hold_face_up": false}

		"Ereshkigal":
			if is_instance_valid(my_emperor):
				var heal_gain: int = my_emperor.current_health
				return {"bonus": 14.0 + float(mini(heal_gain, 16)) * 1.4, "targets": [], "hold_face_up": false}
			return {"bonus": 4.0, "targets": [], "hold_face_up": false}

		"Sinhika":
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				var sh_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("needs_emperor_buff_cards", []) as Array).has("Sinhika")
				if sh_lethal:
					return {"bonus": 2400.0, "targets": [], "hold_face_up": false}
				var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, enemy_units)
				if bool(emp_reach["hits_emperor"]):
					var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)
					if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
						if (my_emperor.current_attack + 3) >= enemy_emperor.current_health and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
							return {"bonus": 2390.0, "targets": [], "hold_face_up": false}
						return {"bonus": 20.0 if is_aggro_archetype() else 16.0, "targets": [], "hold_face_up": false}
				if bool(emp_reach["can_reach"]):
					return {"bonus": 15.0 if not bool(emp_reach["needs_move"]) else 13.0, "targets": [], "hold_face_up": false}
			return {"bonus": 2.0, "targets": [], "hold_face_up": false}

		"Bhuta", "Danava":
			var emp_danger: float = 4.5
			if is_instance_valid(my_emperor) and my_emperor.current_health <= 12:
				emp_danger += 6.5
			if enemy_units.size() >= 2:
				emp_danger += 3.5
			return {"bonus": emp_danger, "targets": [], "hold_face_up": false}

		"Irad":
			var face_up_enemies: int = 0
			for e in enemy_units:
				if not e.is_face_down:
					face_up_enemies += 1
			return {"bonus": 4.0 if face_up_enemies > 0 else 0.0, "targets": [], "hold_face_up": false}

		_:
			# Generic targeted Battlecry support for any remaining cards
			if mode != "none" and not valid_candidates.is_empty():
				var best_enemy: BaseCard = null
				var best_val: float = -1.0
				for cand in valid_candidates:
					var u := cand as BaseCard
					if u.get_owner_player_id() == enemy_id:
						var v := evaluate_unit_value(match_host, u)
						if v > best_val:
							best_val = v
							best_enemy = u
				if best_enemy != null:
					return {"bonus": 4.0, "targets": [best_enemy.name], "hold_face_up": false}
				return {"bonus": 1.0, "targets": [valid_candidates[0].name], "hold_face_up": false}
			return {"bonus": 0.0, "targets": [], "hold_face_up": false}


func score_unit_placement_slot(match_host: Node, bot_player_id: int, hand_card: BaseCard, slot_node: Node2D) -> float:
	var card_id: String = hand_card.get_database_key()
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var enemy_units := get_board_units(match_host, enemy_id)

	var score: float = 0.0
	var is_defender: bool = (card_id in DEFENDER_UNITS) or (hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.TAUNT))
	var is_backline: bool = (card_id in BACKLINE_ENGINE_UNITS) or hand_card.base_attack_range >= 2
	var is_charge: bool = hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.CHARGE)

	var dist_to_my_emp: int = calculate_grid_distance(slot_node, my_emperor.card_is_in_slot) if (is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot)) else 2
	var dist_to_enemy_emp: int = calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) if (is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot)) else 3

	var min_dist_to_enemy: int = 6
	var adjacent_enemy_count: int = 0
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		var d := calculate_grid_distance(slot_node, enemy.card_is_in_slot)
		min_dist_to_enemy = mini(min_dist_to_enemy, d)
		if d == 1:
			adjacent_enemy_count += 1

	if card_id == "Kuvalayapida":
		for enemy in enemy_units:
			if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO and enemy.current_attack >= 3 and is_instance_valid(enemy.card_is_in_slot):
				if calculate_grid_distance(slot_node, enemy.card_is_in_slot) == 1:
					score += 9.0

	if is_defender:
		# Place Taunt walls adjacent to allied Emperor and confronting enemy attackers!
		if dist_to_my_emp == 1:
			score += 5.5
		if adjacent_enemy_count > 0:
			score += 3.5
		score += float(4 - mini(dist_to_enemy_emp, 4)) * 0.8
	elif is_backline:
		# Keep engines & ranged units safe away from adjacent enemies
		score += float(mini(min_dist_to_enemy, 4)) * 2.2
		if adjacent_enemy_count > 0:
			score -= 5.0
	elif is_charge:
		# Charge units want immediate targets in attack range!
		if adjacent_enemy_count > 0:
			score += 8.0
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 2.0
	else:
		# Standard tempo/bruiser units advance toward the enemy board while protecting center control
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 1.4
		if min_dist_to_enemy == 2:
			score += 1.5 # Threatens next-turn move+attack without taking free hits

	# Slight center-board preference for better mobility
	var pos: Vector2i = slot_node.data.grid_position
	if (pos.x == 1 or pos.x == 2) and (pos.y == 1 or pos.y == 2):
		score += 0.9

	# Never block a landing tile reserved by a lethal move-attacker!
	if bool(current_lethal_plan.get("is_lethal", false)):
		var reserved_slots: Array = (current_lethal_plan.get("move_attackers", {}) as Dictionary).values()
		if reserved_slots.has(slot_node.data.slot_name):
			score -= 200.0

	return score


# ---------------------------------------------------------------------------
# CATEGORY 7: FLIP OWN SET CARDS
# ---------------------------------------------------------------------------

func collect_flip_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	for unit in get_board_units(match_host, bot_player_id):
		if not unit.is_face_down:
			continue
		if not match_host.action_validator.validate_flip(bot_player, unit):
			continue
		var bc_eval := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, unit)
		if bool(bc_eval.get("hold_face_up", false)):
			continue
		var flip_score: float = 7.5 + float(bc_eval.get("bonus", 0.0)) + float(unit.base_attack) * 1.2
		candidates.append({
			"type": "flip",
			"card_name": unit.name,
			"target_card_names": bc_eval.get("targets", []),
			"score": flip_score,
			"reason": "Flip %s face-up" % unit.card_name,
		})


# ---------------------------------------------------------------------------
# CATEGORY 8: TACTICAL MOVEMENT & SWAPS
# ---------------------------------------------------------------------------

func collect_move_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)

	var lethal_moves: Dictionary = current_lethal_plan.get("move_attackers", {}) if bool(current_lethal_plan.get("is_lethal", false)) else {}
	var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", []) if bool(current_lethal_plan.get("is_lethal", false)) else []

	for unit in my_units:
		if not status_sys.can_unit_move(unit) or not is_instance_valid(unit.card_is_in_slot):
			continue
		match_host.card_manager.board_state.precompute_unit_options(unit)
		var reachable_dict: Dictionary = match_host.card_manager.board_state.movement_map.get(unit.name, {})
		if reachable_dict.is_empty():
			continue

		if lethal_moves.has(unit.name):
			var lethal_slot_name: StringName = lethal_moves[unit.name]
			var lethal_slot: Node2D = match_host.game_board.get_slot_by_name(lethal_slot_name)
			if is_instance_valid(lethal_slot) and match_host.action_validator.validate_move(bot_player, unit, lethal_slot):
				# If our Emperor still needs Heart Devourer / Sinhika, let the buff fire first!
				var move_lethal_score: float = 1860.0 if (unit.is_emperor_card and not pending_emp_buffs.is_empty()) else 2150.0
				candidates.append({
					"type": "move",
					"card_name": unit.name,
					"slot_name": lethal_slot_name,
					"score": move_lethal_score,
					"reason": "Move %s to %s for combined lethal" % [unit.card_name, str(lethal_slot_name)],
				})
				continue

		var current_slot: Node2D = unit.card_is_in_slot
		var current_pos_score := evaluate_board_position_for_unit(match_host, unit, current_slot, enemy_units, my_emperor, enemy_emperor)

		var best_dest: Node2D = null
		var best_gain: float = 1.6 # Minimum gain threshold so units never shuffle pointlessly!

		for slot_name in reachable_dict.keys():
			var dest_slot: Node2D = match_host.game_board.get_slot_by_name(slot_name)
			if not is_instance_valid(dest_slot):
				continue
			if not match_host.action_validator.validate_move(bot_player, unit, dest_slot):
				continue

			var dest_pos_score := evaluate_board_position_for_unit(match_host, unit, dest_slot, enemy_units, my_emperor, enemy_emperor)
			var gain: float = dest_pos_score - current_pos_score

			# If swapping with an ally, account for the ally's positional delta too
			if dest_slot.is_occupied and is_instance_valid(dest_slot.card_in_slot):
				var ally_unit := dest_slot.card_in_slot as BaseCard
				var ally_before := evaluate_board_position_for_unit(match_host, ally_unit, dest_slot, enemy_units, my_emperor, enemy_emperor)
				var ally_after := evaluate_board_position_for_unit(match_host, ally_unit, current_slot, enemy_units, my_emperor, enemy_emperor)
				gain += (ally_after - ally_before) - 1.0 # Slight friction so we only swap when genuinely helpful

			if gain > best_gain:
				best_gain = gain
				best_dest = dest_slot

		if is_instance_valid(best_dest):
			candidates.append({
				"type": "move",
				"card_name": unit.name,
				"slot_name": best_dest.data.slot_name,
				"score": best_gain,
				"reason": "Move %s to %s" % [unit.card_name, str(best_dest.data.slot_name)],
			})


func evaluate_board_position_for_unit(
	match_host: Node,
	unit: BaseCard,
	candidate_slot: Node2D,
	enemy_units: Array[BaseCard],
	my_emperor: BaseCard,
	enemy_emperor: BaseCard
) -> float:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var can_attack_after_move: bool = (not unit.is_face_down) and unit.current_attack > 0 and status_sys.can_unit_attack(unit)
	var score: float = 0.0
	var card_id: String = unit.get_database_key()

	# 1. Emperor positioning: cautious normally, but armed/Jade Sphere aggro Emperors pressure face!
	if unit.is_emperor_card:
		var has_jade_sphere: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_RETALIATION)
		var threat_adjacent: float = 0.0
		for enemy in enemy_units:
			if not is_instance_valid(enemy.card_is_in_slot):
				continue
			var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
			if dist <= enemy.current_attack_range:
				threat_adjacent += float(maxi(1, enemy.current_attack)) * (0.9 if (has_jade_sphere and unit.current_health >= 12) else 2.2)
		score -= threat_adjacent
		var is_armed_aggro_emp: bool = unit.current_attack >= 2 or (is_aggro_archetype() and (has_jade_sphere or unit.equipped_artifact != null))
		if can_attack_after_move and is_armed_aggro_emp:
			for enemy in enemy_units:
				if is_instance_valid(enemy.card_is_in_slot) and calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) <= unit.current_attack_range:
					if enemy.is_emperor_card and not is_emperor_protected_from_lethal(match_host, enemy.get_owner_player_id()):
						if enemy.current_health <= unit.current_attack:
							score += 900.0
						elif unit.current_attack >= 2:
							score += 22.0 + float(unit.current_attack) * 3.5
					elif enemy.current_health <= unit.current_attack and (enemy.current_attack <= 2 or has_jade_sphere):
						score += 9.0
		if is_aggro_archetype() and unit.current_attack >= 2 and unit.current_health >= 10 and is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
			var dist_to_emp := calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot)
			score += float(5 - mini(dist_to_emp, 5)) * 2.2
		return score

	# 2. Fragile backline engines prioritize staying out of melee danger
	if card_id in BACKLINE_ENGINE_UNITS and unit.current_attack <= 3:
		for enemy in enemy_units:
			if is_instance_valid(enemy.card_is_in_slot):
				var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
				if dist <= enemy.current_attack_range:
					score -= float(maxi(2, enemy.current_attack)) * 2.0
		return score

	# 3. Ready attackers strongly value stepping into attack range of a good target!
	if can_attack_after_move:
		var best_target_bonus: float = 0.0
		for enemy in enemy_units:
			if not is_instance_valid(enemy.card_is_in_slot):
				continue
			if not status_sys.is_attack_targetable(enemy, unit):
				continue
			if not can_damage_shiva(unit, enemy):
				continue
			var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
			if dist <= unit.current_attack_range:
				var target_val: float = evaluate_unit_value(match_host, enemy)
				var bonus: float = 0.0
				if enemy.is_emperor_card and not is_emperor_protected_from_lethal(match_host, enemy.get_owner_player_id()):
					bonus = 900.0 if unit.current_attack >= enemy.current_health else (14.0 + float(unit.current_attack) * 2.5)
				elif unit.current_attack >= enemy.current_health:
					bonus = 12.0 + target_val * 0.9
				else:
					bonus = 5.5 + float(unit.current_attack) * 1.4
				best_target_bonus = maxf(best_target_bonus, bonus)
		score += best_target_bonus

	# 4. Taunt defenders prefer standing adjacent to our Emperor
	if status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT) and is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot):
		if calculate_grid_distance(candidate_slot, my_emperor.card_is_in_slot) == 1:
			score += 4.5

	# 5. Otherwise advance gradually toward the Enemy Emperor to build board pressure
	if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
		var dist_emp := calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot)
		score += float(6 - mini(dist_emp, 6)) * 2.1

	return score


# ---------------------------------------------------------------------------
# CATEGORY 9: EXTRA DRAW
# ---------------------------------------------------------------------------

func collect_extra_draw_candidate(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if not match_host.action_validator.validate_extra_draw(bot_player):
		return
	if bot_player.deck_cards.size() <= 3:
		return # Don't accelerate deck-out!
	if bot_player.hand_cards.size() <= 3:
		var score: float = 6.5 if bot_player.hand_cards.size() <= 1 else 4.2
		candidates.append({
			"type": "extra_draw",
			"score": score,
			"reason": "Use Extra Draw to refill hand",
		})
