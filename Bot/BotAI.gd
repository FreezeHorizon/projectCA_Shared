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
	"Jarri": 6.5,
	"Elel": 8.0,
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
	"Jarri",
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

## High-value Battlecry / Boss / fragile removal units that must NEVER be wasted face-down as generic blockers.
const NO_SET_FACE_DOWN_CARDS: Array[String] = [
	"Heros",
	"Befana",
	"Dimme",
	"Vodnik",
	"Daitya",
	"Belial",
	"Remmon",
	"Erge",
	"Aghora",
	"Andhaka",
	"Ereshkigal",
	"Lucifer",
	"Satan",
	"Shiva",
	"Beelzebub",
	"Elel",
	"Jarri",
	"Puadotaci",
]

var difficulty: Difficulty = Difficulty.TACTICAL
var deck_archetype: String = "control"
var current_lethal_plan: Dictionary = {}
var current_enemy_threat_info: Dictionary = {}
var reserved_attack_move_slots: Dictionary = {}
## Remembers base AP cost of enemy units this Bot itself set face-down via Vodnik.
var known_set_card_costs: Dictionary = {}
## Per-decision O(1) board snapshot cache (built once per choose_next_action, cleared before return).
var decision_cache_active: bool = false
var cached_all_units: Array[BaseCard] = []
var cached_p1_units: Array[BaseCard] = []
var cached_p2_units: Array[BaseCard] = []
var cached_all_slots: Array[Node2D] = []
var cached_p1_emperor: BaseCard = null
var cached_p2_emperor: BaseCard = null


func _init(bot_difficulty: Difficulty = Difficulty.TACTICAL, archetype: String = "control") -> void:
	difficulty = bot_difficulty
	deck_archetype = archetype


func is_aggro_archetype() -> bool:
	return deck_archetype in ["aggro_meta", "tempo", "aggro_synergy"]


func choose_mulligan_returns(mulligan_cards: Array) -> Array[String]:
	var returned_names: Array[String] = []
	var kept_mid_cost_count: int = 0
	var is_aggro: bool = is_aggro_archetype()

	for raw_card in mulligan_cards:
		var card := raw_card as BaseCard
		if not is_instance_valid(card):
			continue
		var card_id: String = card.get_database_key()
		var cost: int = card.current_cost

		if card.is_emperor_card:
			continue
		if is_aggro:
			if card_id in ["Heart Devourer", "Moksha", "Bhuta", "Danava", "Prickly Robe", "Soul Freeze", "Evil Fury", "Best Defense", "Cursed Mirror"]:
				returned_names.append(card.name)
				continue
			if cost >= 4:
				returned_names.append(card.name)
				continue
			if cost == 3:
				if kept_mid_cost_count >= 1:
					returned_names.append(card.name)
				else:
					kept_mid_cost_count += 1
				continue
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

	refresh_decision_board_cache(match_host)

	# Prune stale Vodnik set-card cost memory (no longer valid or no longer face-down)
	if not known_set_card_costs.is_empty():
		var stale_keys: Array[String] = []
		for known_name in known_set_card_costs.keys():
			var known_node: BaseCard = find_card_node_safe(match_host, str(known_name))
			if not is_instance_valid(known_node) or not is_instance_valid(known_node.card_is_in_slot) or not known_node.is_face_down:
				stale_keys.append(str(known_name))
		for stale_key in stale_keys:
			known_set_card_costs.erase(stale_key)

	var candidates: Array[Dictionary] = []

	# 1. Compute combined board + movement + hand burn/buff lethal plan AND incoming enemy lethal danger.
	current_lethal_plan = compute_combined_lethal_plan(match_host, bot_player_id)
	current_enemy_threat_info = compute_enemy_lethal_threat(match_host, bot_player_id)
	reserved_attack_move_slots = compute_ready_attacker_move_lanes(match_host, bot_player_id)

	# 1b. Strict value-gated Belief Crystal (+1 AP ramp) check
	var crystal_action := evaluate_belief_crystal(match_host, bot_player)
	if not crystal_action.is_empty():
		clear_decision_board_cache()
		return crystal_action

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
		clear_decision_board_cache()
		return {"type": "end_turn"}

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("score", -9999.0)) > float(b.get("score", -9999.0))
	)

	var best_action: Dictionary = candidates[0]
	if float(best_action.get("score", 0.0)) <= 0.25:
		clear_decision_board_cache()
		return {"type": "end_turn"}

	# In NORMAL (Mediocre) difficulty, always take lethal/mandatory moves (>= 500),
	# otherwise pick a weighted mix of the 1st, 2nd, and 3rd best positive-scoring moves.
	if difficulty == Difficulty.NORMAL and float(best_action.get("score", 0.0)) < 500.0:
		var viable_top: Array[Dictionary] = []
		for candidate in candidates:
			if float(candidate.get("score", 0.0)) > 0.25:
				viable_top.append(candidate)
				if viable_top.size() >= 3:
					break
		if viable_top.size() >= 3:
			var roll: float = randf()
			if roll < 0.55:
				best_action = viable_top[0]
			elif roll < 0.85:
				best_action = viable_top[1]
			else:
				best_action = viable_top[2]
		elif viable_top.size() == 2:
			best_action = viable_top[0] if randf() < 0.65 else viable_top[1]

	# Remember enemy unit's cost when Tactical Bot sets it face-down with Vodnik (for Befana combo!)
	if difficulty == Difficulty.TACTICAL and str(best_action.get("type", "")) == "play_card" and str(best_action.get("card_key", "")) == "Vodnik":
		var vodnik_targets: Array = best_action.get("target_card_names", [])
		if not vodnik_targets.is_empty():
			var set_target: BaseCard = find_card_node_safe(match_host, str(vodnik_targets[0]))
			if is_instance_valid(set_target) and set_target.get_owner_player_id() == enemy_player_id:
				known_set_card_costs[str(set_target.name)] = set_target.base_cost

	clear_decision_board_cache()
	return best_action


func find_card_node_safe(match_host: Node, card_node_name: String) -> BaseCard:
	if match_host == null or match_host.card_manager == null or card_node_name.is_empty():
		return null
	var direct := match_host.card_manager.get_node_or_null(card_node_name) as BaseCard
	if is_instance_valid(direct):
		return direct
	if match_host.card_manager.has_method("find_card_by_name"):
		return match_host.card_manager.find_card_by_name(card_node_name) as BaseCard
	if match_host.card_manager.has_method("_find_card_by_name"):
		return match_host.card_manager._find_card_by_name(card_node_name) as BaseCard
	return null


## Estimates visible incoming board lethal threat to our Emperor on the opponent's next turn.
func compute_enemy_lethal_threat(match_host: Node, bot_player_id: int) -> Dictionary:
	var result: Dictionary = {
		"is_in_danger": false,
		"incoming_damage": 0,
		"threatening_units": {},
		"my_emperor_hp": 20,
	}
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emperor) or not is_instance_valid(my_emperor.card_is_in_slot):
		return result
	var emp_hp: int = my_emperor.current_health
	result["my_emperor_hp"] = emp_hp
	if is_emperor_protected_from_lethal(match_host, bot_player_id):
		return result
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_units := get_board_units(match_host, bot_player_id)
	var taunt_hp_buffer: int = 0
	for ally in my_units:
		if not ally.is_face_down and not ally.is_emperor_card and status_sys.has_status(ally, GameConstantsScript.StatusType.TAUNT):
			taunt_hp_buffer += ally.current_health
	var total_threat: int = 0
	var threat_map: Dictionary = {}
	for enemy in get_board_units(match_host, enemy_id):
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		if enemy.is_face_down:
			continue
		if status_sys.has_status(enemy, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(enemy, GameConstantsScript.StatusType.SLUMBER):
			continue
		var eff_atk: int = get_effective_attack_damage(match_host, enemy)
		if eff_atk <= 0:
			continue
		var reach: int = enemy.current_attack_range + (0 if status_sys.has_status(enemy, GameConstantsScript.StatusType.GROUNDED) else enemy.current_move_range)
		var dist: int = calculate_grid_distance(enemy.card_is_in_slot, my_emperor.card_is_in_slot)
		if dist <= reach:
			total_threat += eff_atk
			threat_map[str(enemy.name)] = eff_atk
	var effective_threat: int = maxi(0, total_threat - taunt_hp_buffer)
	result["incoming_damage"] = effective_threat
	result["threatening_units"] = threat_map
	result["is_in_danger"] = (effective_threat >= emp_hp) or (emp_hp <= 8 and effective_threat >= emp_hp - 2)
	return result


## Maps empty board slot names that a ready allied unit wants to step onto in order to attack immediately.
func compute_ready_attacker_move_lanes(match_host: Node, bot_player_id: int) -> Dictionary:
	var lanes: Dictionary = {}
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	for ally in get_board_units(match_host, bot_player_id):
		if ally.is_face_down or ally.is_emperor_card:
			continue
		if not status_sys.can_unit_move(ally) or not status_sys.can_unit_attack(ally):
			continue
		var eff_atk: int = get_effective_attack_damage(match_host, ally)
		if eff_atk < 2:
			continue
		var reachable_dict: Dictionary = match_host.card_manager.board_state.movement_map.get(ally.name, {})
		if reachable_dict.is_empty():
			continue
		for slot_name in reachable_dict.keys():
			var dest_slot: Node2D = match_host.game_board.get_slot_by_name(slot_name)
			if not is_instance_valid(dest_slot) or dest_slot.is_occupied:
				continue
			for enemy in enemy_units:
				if not is_instance_valid(enemy.card_is_in_slot) or not status_sys.is_attack_targetable(enemy, ally):
					continue
				if calculate_grid_distance(dest_slot, enemy.card_is_in_slot) <= ally.current_attack_range:
					if enemy.is_emperor_card or eff_atk >= enemy.current_health:
						lanes[slot_name] = maxf(float(lanes.get(slot_name, 0.0)), float(eff_atk) + (4.0 if enemy.is_emperor_card else 2.0))
						break
	return lanes


func refresh_decision_board_cache(match_host: Node) -> void:
	cached_all_units.clear()
	cached_p1_units.clear()
	cached_p2_units.clear()
	cached_all_slots.clear()
	cached_p1_emperor = null
	cached_p2_emperor = null
	if match_host.game_board != null:
		for column_array in match_host.game_board.board_slots:
			for slot_node in column_array:
				if is_instance_valid(slot_node):
					cached_all_slots.append(slot_node)
					if slot_node.is_occupied and is_instance_valid(slot_node.card_in_slot):
						var unit := slot_node.card_in_slot as BaseCard
						if unit != null and unit.current_health > 0:
							cached_all_units.append(unit)
							var owner_id: int = unit.get_owner_player_id()
							if owner_id == 1:
								cached_p1_units.append(unit)
								if unit.is_emperor_card:
									cached_p1_emperor = unit
							elif owner_id == 2:
								cached_p2_units.append(unit)
								if unit.is_emperor_card:
									cached_p2_emperor = unit
	decision_cache_active = true


func clear_decision_board_cache() -> void:
	decision_cache_active = false
	cached_all_units.clear()
	cached_p1_units.clear()
	cached_p2_units.clear()
	cached_all_slots.clear()
	cached_p1_emperor = null
	cached_p2_emperor = null


# ---------------------------------------------------------------------------
# BOARD INSPECTION & SCORING HELPERS
# ---------------------------------------------------------------------------

func get_board_units(match_host: Node, filter_player_id: int = 0) -> Array[BaseCard]:
	if decision_cache_active:
		if filter_player_id == 1:
			return cached_p1_units
		if filter_player_id == 2:
			return cached_p2_units
		return cached_all_units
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
	if decision_cache_active:
		return cached_all_slots
	var slots: Array[Node2D] = []
	if match_host.game_board == null:
		return slots
	for column_array in match_host.game_board.board_slots:
		for slot_node in column_array:
			if is_instance_valid(slot_node):
				slots.append(slot_node)
	return slots


func get_emperor_on_board(match_host: Node, player_id: int) -> BaseCard:
	if decision_cache_active:
		return cached_p1_emperor if player_id == 1 else (cached_p2_emperor if player_id == 2 else null)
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


func get_unit_artifact_name(match_host: Node, unit: BaseCard) -> String:
	if not is_instance_valid(unit):
		return ""
	if match_host != null and match_host.get("effect_manager") != null:
		var snapshot: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(unit)
		var snap_name: String = str(snapshot.get("artifact_name", ""))
		if not snap_name.is_empty():
			return snap_name
	if unit.equipped_artifact != null:
		return unit.equipped_artifact.artifact_name
	return ""


func get_effective_attack_damage(match_host: Node, unit: BaseCard) -> int:
	if not is_instance_valid(unit):
		return 0
	var base_dmg: int = maxi(0, unit.current_attack)
	if get_unit_artifact_name(match_host, unit) == "Vajra":
		base_dmg += 2
	return base_dmg


func has_unit_attack_threat(match_host: Node, unit: BaseCard) -> bool:
	return get_effective_attack_damage(match_host, unit) > 0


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
				var emp_eff_dmg: int = get_effective_attack_damage(match_host, unit)
				if emp_eff_dmg > 0:
					if my_emp_needs_move:
						move_attackers[unit.name] = my_emp_move_slot
					else:
						direct_attackers.append(unit.name)
					if my_emp_pierces:
						piercing_damage += emp_eff_dmg
					else:
						my_emp_hit_index = shieldable_hits.size()
						shieldable_hits.append(emp_eff_dmg)
			continue

		var unit_eff_dmg: int = get_effective_attack_damage(match_host, unit)
		if unit_eff_dmg <= 0:
			continue
		var unit_pierces: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
		if match_host.action_validator.validate_attack(bot_player, unit, enemy_emperor):
			direct_attackers.append(unit.name)
			if unit_pierces:
				piercing_damage += unit_eff_dmg
			else:
				shieldable_hits.append(unit_eff_dmg)
		else:
			var dest_slot := can_unit_attack_target_after_move(match_host, bot_player_id, unit, enemy_emperor)
			if dest_slot != &"":
				move_attackers[unit.name] = dest_slot
				if unit_pierces:
					piercing_damage += unit_eff_dmg
				else:
					shieldable_hits.append(unit_eff_dmg)

	# Collect empty slot availability for hand unit burn cards
	var empty_slot_count: int = 0
	for slot_node in get_all_board_slots(match_host):
		if not slot_node.is_occupied:
			empty_slot_count += 1
	var any_valid_unit_slot: bool = false
	var any_charge_face_slot: bool = false
	for slot_node in get_all_board_slots(match_host):
		if slot_node.is_occupied:
			continue
		var valid_deploy: bool = false
		if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot):
			if calculate_grid_distance(slot_node, my_emperor.card_is_in_slot) <= 2:
				valid_deploy = true
		if not valid_deploy:
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO and is_instance_valid(ally.card_is_in_slot):
					for adj_slot in match_host.card_manager.placement.get_adjacent_slots(ally.card_is_in_slot):
						if adj_slot == slot_node:
							valid_deploy = true
							break
				if valid_deploy:
					break
		if valid_deploy:
			any_valid_unit_slot = true
			if is_instance_valid(enemy_emperor.card_is_in_slot) and calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) == 1:
				any_charge_face_slot = true

	var any_ready_hero_faces: bool = false
	for unit in my_units:
		if not unit.is_emperor_card and not unit.is_face_down and status_sys.can_unit_attack(unit):
			if match_host.action_validator.validate_attack(bot_player, unit, enemy_emperor) or can_unit_attack_target_after_move(match_host, bot_player_id, unit, enemy_emperor) != &"":
				any_ready_hero_faces = true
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
			"Vajra":
				if my_emp_can_reach_face and get_unit_artifact_name(match_host, my_emperor) != "Vajra":
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 2, "cost": cost, "needs_slot": false})
			"Mystical Bell":
				if my_emp_can_reach_face and get_unit_artifact_name(match_host, my_emperor) == "":
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 2, "cost": cost, "needs_slot": false})
			"Kaumodaki":
				if my_emp_can_reach_face and get_unit_artifact_name(match_host, my_emperor) != "Kaumodaki":
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 2, "cost": cost, "needs_slot": false})
			"Insane Contract":
				if any_ready_hero_faces:
					burst_options.append({"id": cid, "kind": "hero_buff", "dmg": 3, "cost": cost, "needs_slot": false})
			"Forbidden Fruit":
				if emp_spell_targetable and match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 4, "cost": cost, "needs_slot": false})
			"Dimme":
				if any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 3, "cost": cost, "needs_slot": true})
			"Erge":
				if emp_spell_targetable and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 2, "cost": cost, "needs_slot": true})
			"Jall":
				if emp_spell_targetable and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 1, "cost": cost, "needs_slot": true})
			"Beng":
				if any_charge_face_slot:
					burst_options.append({"id": cid, "kind": "charge", "dmg": 1, "cost": cost, "needs_slot": true})
			"Aesma":
				if any_charge_face_slot:
					burst_options.append({"id": cid, "kind": "charge", "dmg": 2, "cost": cost, "needs_slot": true})
			"Eratemu":
				if any_charge_face_slot:
					burst_options.append({"id": cid, "kind": "charge", "dmg": 4, "cost": cost, "needs_slot": true})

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
		var opt_kind: String = str(opt["kind"])
		if opt_kind == "emp_buff":
			emp_buff_total += int(opt["dmg"])
			needs_emperor_buff_cards.append(str(opt["id"]))
		elif opt_kind == "hero_buff":
			needs_emperor_buff_cards.append(str(opt["id"]))
			if not shieldable_hits.is_empty():
				shieldable_hits[0] += int(opt["dmg"])
			else:
				shieldable_hits.append(int(opt["dmg"]))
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
			shieldable_hits.append(get_effective_attack_damage(match_host, my_emperor) + emp_buff_total)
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
	var is_aggro: bool = is_aggro_archetype()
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
		if is_aggro:
			# Aggro Emperors deploy on mid-row center to bring weapons/buffs into face range faster!
			if bot_player_id == 2:
				if pos.y == 1:
					score += 5.0
				elif pos.y == 2:
					score += 3.0
				elif pos.y == 0:
					score += 1.0
			else:
				if pos.y == 2:
					score += 5.0
				elif pos.y == 1:
					score += 3.0
				elif pos.y == 3:
					score += 1.0
			if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
				var aggro_dist := calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot)
				score += float(4 - mini(aggro_dist, 4)) * 1.4
		else:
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
# CATEGORY 1: BELIEF CRYSTAL (STRICT VALUE DISCIPLINE)
# ---------------------------------------------------------------------------

const CRYSTAL_R1_ENGINE_CARDS: Array[String] = [
	"Tunda", "Diti", "Ashmodai", "Blacksmith: Engel", "Alaksmi", "Jarrah"
]

const CRYSTAL_S_TIER_SWINGS: Array[String] = [
	"Blood Offering", "Ereshkigal", "Elel", "Satan", "Puadotaci", "Indrajit",
	"Jarri", "Kuvalayapida", "Kubera", "Leviathan", "Prickly Robe", "Nintu", "Heros"
]

const CRYSTAL_A_TIER_SPIKES: Array[String] = [
	"Pulgasari", "Daitya", "Belphegor", "Nisroch", "Lucifer", "Shiva",
	"Orphidon", "Preta", "Pani", "Carvaka", "Trijata", "Manibhadra",
	"Eratemu", "Kaumodaki", "Jade Sphere", "Heart Devourer", "Vicious Wish",
	"Tawiskala", "Mutating Poison", "Vodnik", "Sappo Feruso", "Befana"
]

const CRYSTAL_LETHAL_UNLOCK_CARDS: Dictionary = {
	"Dimme": 3,
	"Raka": 2,
	"Dullahan": 2,
	"Heart Devourer": 4,
	"Insane Contract": 3,
	"Kaumodaki": 3,
	"Sinhika": 2,
	"Aesma": 2,
	"Eratemu": 4,
	"Beng": 2,
	"Soul Smasher": 2,
	"Scorch": 2,
	"Evil Fury": 3,
}

const BLOOD_OFFERING_BAIT_EXEMPT_BATTLECRIES: Array[String] = [
	"Heros", "Befana", "Vodnik", "Sappo Feruso", "Tawiskala"
]


func evaluate_belief_crystal(match_host: Node, bot_player: Player) -> Dictionary:
	if bot_player.current_ap >= match_host.OVERALL_MAX_AP:
		return {}
	var crystal_card: BaseCard = null
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		var key: String = hand_card.get_database_key()
		if key == "Belief Crystal" or key == "BeliefCrystal":
			crystal_card = hand_card
			break
	if crystal_card == null:
		return {}
	if match_host.action_validator.validate_cast_spell(bot_player, crystal_card) != GameConstantsScript.PlacementReply.SUCCESS:
		return {}

	var spend_reason: String = ""
	# 1. Hand overflow guard
	if bot_player.hand_cards.size() >= 9:
		spend_reason = "hand overflow"
	# 2. Immediate lethal unlock
	elif not bool(current_lethal_plan.get("is_lethal", false)) and can_crystal_unlock_lethal(match_host, bot_player, crystal_card):
		spend_reason = "lethal unlock"
	# 3. Emergency survival unlock
	elif is_crystal_emergency_unlock(match_host, bot_player, crystal_card):
		spend_reason = "emergency survival"
	# 4. Curated high-value power spike (never burned on filler or when a strong on-curve play exists for A-tier!)
	else:
		var spike_card_key: String = find_high_value_crystal_spike(match_host, bot_player, crystal_card)
		if not spike_card_key.is_empty():
			spend_reason = "spike into %s" % spike_card_key

	if spend_reason.is_empty():
		return {}

	return {
		"type": "cast_spell",
		"card_name": crystal_card.name,
		"card_key": crystal_card.get_database_key(),
		"target_card_names": [],
		"score": 120.0,
		"reason": "Ramp +1 AP with Belief Crystal (%s)" % spend_reason,
	}


func has_strong_on_curve_play(match_host: Node, bot_player: Player) -> bool:
	var bot_player_id: int = bot_player.player_id
	var cur_ap: int = bot_player.current_ap
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.is_emperor_card:
			continue
		var key: String = hand_card.get_database_key()
		if key == "Belief Crystal" or key == "BeliefCrystal":
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		var matches_curve: bool = (eff_cost == cur_ap) or (cur_ap >= 5 and eff_cost == cur_ap - 1)
		if not matches_curve:
			continue
		if hand_card.card_type_enum == GameConstantsScript.CardType.HERO:
			if key in ["Camazotz", "Aesma", "Belial", "Vodnik", "Sappo Feruso", "Befana", "Tawiskala"]:
				var bc_check := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, hand_card)
				if bool(bc_check.get("hold_face_up", false)):
					continue
			if key in ["Aghora", "Andhaka"] and count_injured_allied_heroes(match_host, bot_player_id) == 0:
				continue
			return true
		elif hand_card.card_type_enum == GameConstantsScript.CardType.ARTIFACT:
			if not get_board_units(match_host, bot_player_id).is_empty():
				return true
		elif key in ENGINE_THREAT_BONUSES or key in CRYSTAL_S_TIER_SWINGS or key in CRYSTAL_R1_ENGINE_CARDS or key in ["Gospel", "Smelting Oven", "Vicious Wish"]:
			return true
	return false


func count_uncursed_face_up_heroes(match_host: Node, owner_id: int) -> int:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var count: int = 0
	for unit in get_board_units(match_host, owner_id):
		if not unit.is_face_down and unit.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(unit):
			count += 1
	return count


func can_crystal_unlock_lethal(match_host: Node, bot_player: Player, crystal_card: BaseCard) -> bool:
	var bot_player_id: int = bot_player.player_id
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	if not is_instance_valid(enemy_emperor) or is_emperor_protected_from_lethal(match_host, enemy_id):
		return false

	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_units := get_board_units(match_host, bot_player_id)
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var emp_shielded: bool = status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD)

	# Compute ready damage already able to reach enemy Emperor this turn
	var hit_damages: Array[int] = []
	var emp_can_reach: bool = false
	for attacker in my_units:
		if not has_unit_attack_threat(match_host, attacker) or not status_sys.can_unit_attack(attacker):
			continue
		var reaches: bool = match_host.action_validator.validate_attack(bot_player, attacker, enemy_emperor) or (can_unit_attack_target_after_move(match_host, bot_player_id, attacker, enemy_emperor) != &"")
		if reaches:
			hit_damages.append(get_effective_attack_damage(match_host, attacker))
			if attacker.is_emperor_card:
				emp_can_reach = true
	if not emp_can_reach and is_instance_valid(my_emperor):
		var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, get_board_units(match_host, enemy_id))
		emp_can_reach = bool(emp_reach.get("hits_emperor", false))

	hit_damages.sort()
	var base_damage: int = 0
	for idx in range(hit_damages.size()):
		if emp_shielded and idx == 0:
			continue
		base_damage += hit_damages[idx]

	var unlocked_ap: int = bot_player.current_ap + 1
	for other_card in bot_player.hand_cards:
		if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
			continue
		var other_key: String = other_card.get_database_key()
		if not CRYSTAL_LETHAL_UNLOCK_CARDS.has(other_key):
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
		if eff_cost != unlocked_ap:
			continue
		var extra_dmg: int = int(CRYSTAL_LETHAL_UNLOCK_CARDS[other_key])
		if other_key in ["Heart Devourer", "Kaumodaki", "Sinhika"]:
			if not emp_can_reach or not is_instance_valid(my_emperor) or not status_sys.can_unit_attack(my_emperor):
				continue
		elif other_key == "Insane Contract":
			if hit_damages.is_empty():
				continue
		elif other_key in ["Aesma", "Eratemu", "Beng"]:
			var has_open_adj: bool = false
			if is_instance_valid(enemy_emperor.card_is_in_slot):
				for slot_node in get_all_board_slots(match_host):
					if not slot_node.is_occupied and calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) == 1:
						has_open_adj = true
						break
			if not has_open_adj:
				continue
		elif other_key == "Soul Smasher":
			if status_sys.has_negative_status(enemy_emperor):
				extra_dmg = 4
		if emp_shielded and hit_damages.is_empty():
			continue # Single unlocked hit would only pop Sacred Shield
		if base_damage + extra_dmg >= enemy_emperor.current_health:
			return true
	return false


func is_crystal_emergency_unlock(match_host: Node, bot_player: Player, crystal_card: BaseCard) -> bool:
	var bot_player_id: int = bot_player.player_id
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emperor):
		return false
	var enemy_units := get_board_units(match_host, enemy_id)
	var enemy_board_atk: int = 0
	for enemy in enemy_units:
		if not enemy.is_face_down:
			enemy_board_atk += maxi(0, enemy.current_attack)
	var in_danger: bool = my_emperor.current_health <= 11 or enemy_board_atk >= my_emperor.current_health - 2
	if not in_danger:
		return false

	var unlocked_ap: int = bot_player.current_ap + 1
	for other_card in bot_player.hand_cards:
		if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
		if eff_cost != unlocked_ap:
			continue
		var key: String = other_card.get_database_key()
		if other_card.card_data != null and other_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.TAUNT):
			return true
		if key in ["Sion", "Pious Prayer", "Dice", "Ereshkigal", "Puadotaci", "Hariti"]:
			return true
		if key == "Blood Offering" and count_uncursed_face_up_heroes(match_host, enemy_id) >= 1:
			return true
		if key in ["Heros", "Befana", "Soul Freeze", "Mutating Poison", "Kuvalayapida", "Sappo Feruso", "Vodnik"] and not enemy_units.is_empty():
			return true
	return false


func find_high_value_crystal_spike(match_host: Node, bot_player: Player, crystal_card: BaseCard) -> String:
	var bot_player_id: int = bot_player.player_id
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var unlocked_ap: int = bot_player.current_ap + 1
	var is_round_one: bool = bot_player.current_ap <= 1
	var has_on_curve: bool = has_strong_on_curve_play(match_host, bot_player)
	var enemy_units := get_board_units(match_host, enemy_id)
	var my_units := get_board_units(match_host, bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system

	if is_round_one:
		if has_on_curve:
			return ""
		for other_card in bot_player.hand_cards:
			if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
				continue
			var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
			if eff_cost != unlocked_ap:
				continue
			var key: String = other_card.get_database_key()
			if key in CRYSTAL_R1_ENGINE_CARDS:
				return key
			if key == "Aesma":
				for enemy in enemy_units:
					if enemy.is_face_down:
						return key
			if is_aggro_archetype() and key in ["Irad", "Vajra"]:
				if key == "Vajra" and not my_units.is_empty():
					return key
				if key == "Irad" and not enemy_units.is_empty():
					return key
		return ""

	# Round 2+ (current_ap >= 2): check S-tier swings first (allowed even on-curve), then A-tier only when off-curve.
	var a_tier_match: String = ""
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var is_lp_mirror: bool = is_instance_valid(my_emperor) and my_emperor.get_database_key() == "Emperor of Lost Paradise"
	var enemy_has_curse_benefit: bool = false
	for enemy in enemy_units:
		if not enemy.is_face_down and enemy.get_database_key() in CURSE_BENEFIT_UNITS:
			enemy_has_curse_benefit = true
			break

	for other_card in bot_player.hand_cards:
		if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
		if eff_cost != unlocked_ap:
			continue
		var key: String = other_card.get_database_key()

		# S-tier swings
		if key in CRYSTAL_S_TIER_SWINGS:
			if key == "Blood Offering":
				var enemy_unc: int = count_uncursed_face_up_heroes(match_host, enemy_id)
				var ally_unc: int = count_uncursed_face_up_heroes(match_host, bot_player_id)
				if enemy_unc >= 2 and enemy_unc > ally_unc:
					return key
				continue
			if key == "Kuvalayapida":
				var has_fu_enemy: bool = false
				for enemy in enemy_units:
					if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO:
						has_fu_enemy = true
						break
				if has_fu_enemy:
					return key
				continue
			if key == "Leviathan" and is_lp_mirror and enemy_has_curse_benefit:
				continue
			if key == "Prickly Robe":
				if deck_archetype == "otk_combo" or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya"):
					return key
				continue
			if key == "Heros":
				var top_cost: int = -1
				var top_is_enemy: bool = false
				var top_val: float = 0.0
				for u in my_units:
					if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and u.base_cost > top_cost:
						top_cost = u.base_cost
						top_is_enemy = false
						top_val = evaluate_unit_value(match_host, u)
				for u in enemy_units:
					if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and u.base_cost >= top_cost:
						top_cost = u.base_cost
						top_is_enemy = true
						top_val = evaluate_unit_value(match_host, u)
				if top_is_enemy and top_val >= 11.0:
					return key
				continue
			return key

		# A-tier power spikes (only when we have NO strong on-curve play!)
		if not has_on_curve and a_tier_match.is_empty() and key in CRYSTAL_A_TIER_SPIKES:
			if key == "Daitya":
				var has_robe: bool = is_instance_valid(my_emperor) and str(match_host.effect_manager.get_artifact_sync_snapshot(my_emperor).get("artifact_name", "")) == "Prickly Robe"
				if has_robe or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_board_unit_by_id(match_host, bot_player_id, "Kubera"):
					a_tier_match = key
				continue
			if key == "Heart Devourer":
				if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
					a_tier_match = key
				continue
			if key in ["Eratemu", "Jade Sphere"]:
				if is_aggro_archetype():
					a_tier_match = key
				continue
			if key == "Vicious Wish":
				if bot_player.hand_cards.size() <= 6:
					a_tier_match = key
				continue
			if key == "Tawiskala":
				for u in my_units + enemy_units:
					if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and evaluate_unit_value(match_host, u) >= 9.0:
						a_tier_match = key
						break
				continue
			if key in ["Mutating Poison", "Vodnik", "Sappo Feruso", "Befana"]:
				for enemy in enemy_units:
					if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO and evaluate_unit_value(match_host, enemy) >= 8.5:
						a_tier_match = key
						break
				continue
			a_tier_match = key

	return a_tier_match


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
		if not has_unit_attack_threat(match_host, attacker) or not status_sys.can_unit_attack(attacker):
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
			var a_dmg: int = get_effective_attack_damage(match_host, emp_attacker as BaseCard)
			if a_dmg > 0:
				atk_values.append(a_dmg)
		atk_values.sort()
		for idx in range(atk_values.size()):
			if emp_shielded and idx == 0:
				continue # Smallest attacker pops Sacred Shield
			total_emperor_damage += atk_values[idx]
	var has_board_lethal: bool = (is_instance_valid(enemy_emperor) and not enemy_emp_protected and total_emperor_damage >= enemy_emperor.current_health) or bool(current_lethal_plan.get("is_lethal", false))

	for attacker in my_units:
		if not has_unit_attack_threat(match_host, attacker) or not status_sys.can_unit_attack(attacker):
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
				var final_attack_score: float = score
				if not attacker.is_emperor_card and score >= 10.0 and score < 500.0:
					final_attack_score += 19.0 # Complete high-value board attacks (including after Move -> Attack) before generic unit drops
				candidates.append({
					"type": "attack",
					"attacker_name": attacker.name,
					"defender_name": defender.name,
					"score": final_attack_score,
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
	var atk_damage: int = get_effective_attack_damage(match_host, attacker)
	var ignores_shield: bool = status_sys.has_status(attacker, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
	var def_has_shield: bool = (not defender.is_face_down) and status_sys.has_status(defender, GameConstantsScript.StatusType.SACRED_SHIELD) and not ignores_shield
	var attacker_has_shield: bool = status_sys.has_status(attacker, GameConstantsScript.StatusType.SACRED_SHIELD)
	var attacker_artifact: String = get_unit_artifact_name(match_host, attacker)

	# Hard hazard check: NEVER attack Shiva with ATK < Shiva's ATK!
	if not can_damage_shiva(attacker, defender):
		return -80.0

	# Lethal override on Enemy Emperor!
	if defender.is_emperor_card and has_board_lethal and not enemy_emp_protected:
		var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", [])
		if attacker.is_emperor_card and not pending_emp_buffs.is_empty():
			# Wait to attack with our Emperor until Heart Devourer / Sinhika / weapon buff is played!
			return 1850.0
		if def_has_shield:
			# Send the smallest attacker first to pop the Emperor's shield
			var smallest_atk: int = 999
			for a in all_attackers_on_defender:
				smallest_atk = mini(smallest_atk, get_effective_attack_damage(match_host, a as BaseCard))
			if bool(current_lethal_plan.get("pop_shield_with_erge", false)):
				return 1900.0
			return 2250.0 if atk_damage == smallest_atk else 1400.0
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
				smallest_atk = mini(smallest_atk, get_effective_attack_damage(match_host, a as BaseCard))
			if atk_damage == smallest_atk:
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
					score += float(effective_damage) * 6.5 + 10.0
					if defender.current_health <= 14:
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

	# Defensive danger override: if opponent threatens lethal on our Emperor next turn, prioritize clearing threatening attackers!
	if bool(current_enemy_threat_info.get("is_in_danger", false)) and not defender.is_emperor_card:
		var threat_units: Dictionary = current_enemy_threat_info.get("threatening_units", {})
		if threat_units.has(str(defender.name)) and defender_dies:
			score += 32.0 + float(int(threat_units[str(defender.name)])) * 3.5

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

	# Kaumodaki cleave bonus against enemies adjacent to defender!
	if attacker_artifact == "Kaumodaki" and is_instance_valid(defender.card_is_in_slot):
		var adj_enemies := 0
		for adj_slot in match_host.card_manager.placement.get_adjacent_slots(defender.card_is_in_slot):
			if adj_slot.is_occupied and is_instance_valid(adj_slot.card_in_slot):
				var adj_unit := adj_slot.card_in_slot as BaseCard
				if adj_unit != defender and adj_unit.get_owner_player_id() == defender.get_owner_player_id() and not adj_unit.is_face_down:
					adj_enemies += 1
					if adj_unit.is_emperor_card and not enemy_emp_protected:
						if atk_damage >= adj_unit.current_health and not status_sys.has_status(adj_unit, GameConstantsScript.StatusType.SACRED_SHIELD):
							score += 2000.0
						else:
							score += 18.0
					else:
						score += 6.5
		if adj_enemies > 0:
			score += float(adj_enemies) * 2.5

	# Prickly Robe Emperor retaliation burn bonus when taking non-lethal damage on our own turn!
	if attacker.is_emperor_card and attacker_artifact == "Prickly Robe" and expected_retaliation > 0 and not attacker_dies and not enemy_emp_protected:
		score += 9.0

	# Don't wake up a Sleeping high-ATK enemy unless we can kill it!
	if not defender.is_face_down and status_sys.has_status(defender, GameConstantsScript.StatusType.SLUMBER) and not defender_dies:
		score -= 14.0

	# Disrupt enemy face-down Set cards via COMBAT_REVEAL (cancels On-Faceup/Battlecry!)
	if defender.is_face_down and not attacker.is_emperor_card:
		if attacker.get_database_key() == "Aesma":
			score += 14.0
		elif not attacker_dies:
			score += 4.5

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
		if card_id == "Belief Crystal" or card_id == "BeliefCrystal":
			continue # Managed solely by evaluate_belief_crystal()
		if seen_keys.has(card_id):
			continue
		if match_host.action_validator.validate_cast_spell(bot_player, hand_card) != GameConstantsScript.PlacementReply.SUCCESS:
			continue
		seen_keys[card_id] = true

		var eval_result := evaluate_spell_cast(match_host, bot_player_id, hand_card)
		var score: float = float(eval_result.get("score", -999.0))
		if score > 0.5:
			var spell_candidate: Dictionary = {
				"type": "cast_spell",
				"card_name": hand_card.name,
				"card_key": card_id,
				"target_card_names": eval_result.get("targets", []),
				"score": score,
				"reason": "Cast %s" % hand_card.card_name,
			}
			if eval_result.has("meta_enemy_kills"):
				spell_candidate["meta_enemy_kills"] = int(eval_result["meta_enemy_kills"])
			if eval_result.has("meta_ally_kills"):
				spell_candidate["meta_ally_kills"] = int(eval_result["meta_ally_kills"])
			candidates.append(spell_candidate)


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
			var ff_in_danger: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
			var ff_threat_units: Dictionary = current_enemy_threat_info.get("threatening_units", {})
			var ff_is_aggro: bool = is_aggro_archetype()
			var ff_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
			for cand in valid_candidates:
				var unit := cand as BaseCard
				var s: float = -10.0
				if unit.get_owner_player_id() == enemy_id:
					if ff_lethal and unit.is_emperor_card:
						s = 2000.0
					elif ff_is_aggro and unit.is_emperor_card and not ff_emp_protected and not status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD):
						if unit.current_health <= 4:
							s = 2100.0
						else:
							# Aggro decks strongly prefer 4 direct face damage to race a 2-3 turn lethal clock.
							s = 42.0 + (10.0 if unit.current_health <= 14 else 0.0)
					elif ff_is_aggro and not unit.is_emperor_card:
						var target_id: String = unit.get_database_key()
						var stops_lethal: bool = ff_in_danger and ff_threat_units.has(str(unit.name)) and 4 >= unit.current_health
						var must_remove: bool = stops_lethal or status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT) or ENGINE_THREAT_BONUSES.has(target_id)
						s = score_spell_damage_target(match_host, unit, 4)
						if not must_remove and not ff_emp_protected:
							s -= 14.0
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
			var is_frog: bool = card_id == "Mutating Poison"
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var unit_val := evaluate_unit_value(match_host, unit)
				var s: float = unit_val * 1.55 + 6.0
				if is_frog:
					# Frog transform bypasses Sacred Shield AND denies Deathrattles / passive engines!
					if status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD):
						s += 7.5
					if unit.get_database_key() in ["Elel", "Indrajit", "Kuvalayapida", "Puadotaci", "Preta", "Jarri", "Kubera", "Alaksmi", "Daitya", "Sion", "Nisroch", "Pani", "Blacksmith: Engel", "Inguma"]:
						s += 5.5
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
						if (get_effective_attack_damage(match_host, my_emperor) + 4) >= enemy_emperor.current_health and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
							return {"score": 2400.0, "targets": []}
						return {"score": 56.0 if is_aggro_archetype() else 42.0, "targets": []}
				if bool(emp_reach["can_reach"]):
					return {"score": 46.0 if is_aggro_archetype() else 30.0, "targets": []}
			return {"score": -10.0, "targets": []}

		"Shadow Contract":
			var cursed_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and status_sys.has_negative_status(ally):
					cursed_allies += 1
			return {"score": float(cursed_allies) * 8.0 - 4.0, "targets": []}

		"Pipedream Reverb":
			var face_up_allied_heroes: int = 0
			var synergy_count: int = 0
			var has_asmodeus_or_satan: bool = false
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
					face_up_allied_heroes += 1
					var ally_key: String = ally.get_database_key()
					if ally_key in CURSE_BENEFIT_UNITS:
						synergy_count += 1
					elif ally_key in ["Asmodeus", "Satan"]:
						has_asmodeus_or_satan = true
			if face_up_allied_heroes <= 0:
				return {"score": -10.0, "targets": []}
			if synergy_count > 0:
				# Repeats once per allied face-up hero, multiplying Nisroch/Dumuzid/Ashmodai/Sion triggers!
				return {"score": float(synergy_count * face_up_allied_heroes) * 11.0 + 4.0, "targets": []}
			if has_asmodeus_or_satan and face_up_allied_heroes >= 2:
				return {"score": float(face_up_allied_heroes) * 6.5, "targets": []}
			return {"score": -10.0, "targets": []}

		"Blood Offering":
			var enemy_loss: float = 0.0
			var ally_loss: float = 0.0
			var enemy_uncursed_count: int = 0
			var ally_uncursed_count: int = 0
			var enemy_uncursed_atk: int = 0
			for u in enemy_units:
				if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(u):
					enemy_uncursed_count += 1
					enemy_loss += evaluate_unit_value(match_host, u)
					enemy_uncursed_atk += maxi(0, u.current_attack)
			for u in my_units:
				if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(u):
					ally_uncursed_count += 1
					ally_loss += evaluate_unit_value(match_host, u)
			if enemy_uncursed_count <= 0:
				return {"score": -20.0, "targets": []}
			var in_immediate_danger: bool = (is_instance_valid(my_emperor) and (my_emperor.current_health <= 9 or enemy_uncursed_atk >= my_emperor.current_health)) or enemy_loss >= 15.5
			if enemy_uncursed_count == 1 and not in_immediate_danger:
				return {"score": -6.0, "targets": []}
			if (enemy_uncursed_count - ally_uncursed_count) <= 0 and not in_immediate_danger and (enemy_loss - ally_loss) < 6.0:
				return {"score": -6.0, "targets": []}
			var sweep_score: float = (enemy_loss - ally_loss) * 1.25 - float(ally_uncursed_count) * 4.5 - 3.0
			if enemy_uncursed_count == 2:
				sweep_score += 10.0
			elif enemy_uncursed_count >= 3:
				sweep_score += 22.0
			return {
				"score": sweep_score,
				"targets": [],
				"meta_enemy_kills": enemy_uncursed_count,
				"meta_ally_kills": ally_uncursed_count,
			}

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
			return float(damage_amount) * 6.5 + (14.0 if target.current_health <= 14 else 6.0)
		return float(damage_amount) * 3.5 + (8.0 if target.current_health <= 8 else 0.0)
	if damage_amount >= target.current_health:
		var target_id: String = target.get_database_key()
		var in_danger_kill: bool = bool(current_enemy_threat_info.get("is_in_danger", false)) and (current_enemy_threat_info.get("threatening_units", {}) as Dictionary).has(str(target.name))
		var is_priority_kill: bool = in_danger_kill or status_sys.has_status(target, GameConstantsScript.StatusType.TAUNT) or ENGINE_THREAT_BONUSES.has(target_id)
		var kill_score: float = (10.0 + target_value * 1.05) if (is_aggro_archetype() and not is_priority_kill) else (13.0 + target_value * 1.45)
		if in_danger_kill:
			var threat_units: Dictionary = current_enemy_threat_info.get("threatening_units", {})
			kill_score += 32.0 + float(int(threat_units[str(target.name)])) * 3.5
		return kill_score
	return float(damage_amount) * 2.1 + target_value * 0.25


func pick_best_curse_target(match_host: Node, bot_player_id: int, valid_candidates: Array, curse_status: int, base_bonus: float) -> Dictionary:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var protect_blood_offering: bool = bot_player != null and bot_player.current_ap >= 7 and has_card_in_hand_by_id(bot_player, "Blood Offering") and count_uncursed_face_up_heroes(match_host, enemy_id) >= 2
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

		# Smart self-curse synergy! (Cursing own Satan pops a FREE 6/6 Demon, and cursing own hero shields it from Blood Offering!)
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
			elif protect_blood_offering and unit.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(unit):
				var shield_score := 9.0 + base_bonus
				if shield_score > best_score:
					best_score = shield_score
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
			var unit_val: float = evaluate_unit_value(match_host, unit)
			score += unit_val * 0.95
			if curse_status == GameConstantsScript.StatusType.PARALYZED or curse_status == GameConstantsScript.StatusType.SLUMBER:
				score += float(unit.current_attack) * 1.5
			elif curse_status == GameConstantsScript.StatusType.BLINDNESS:
				score += float(unit.current_attack) * 1.3
			elif curse_status == GameConstantsScript.StatusType.GROUNDED:
				score += float(unit.current_move_range) * 2.2
			if protect_blood_offering and unit_val >= 7.0:
				score -= 14.0
		if status_sys.has_status(unit, curse_status):
			score -= 12.0
		if not status_sys.has_negative_status(unit):
			score += 5.5

		if score > best_score:
			best_score = score
			best_target = unit

	return {"score": best_score, "targets": [best_target.name] if best_target != null else []}


func should_bait_for_blood_offering(match_host: Node, bot_player_id: int) -> bool:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bot_player == null or bot_player.max_ap < 6:
		return false
	if not has_card_in_hand_by_id(bot_player, "Blood Offering"):
		return false
	if count_uncursed_face_up_heroes(match_host, bot_player_id) > 1:
		return false
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_uncursed_count: int = count_uncursed_face_up_heroes(match_host, enemy_id)
	# Once the enemy has committed 2+ uncursed heroes and Blood Offering is castable now, sweep instead of baiting!
	if bot_player.current_ap >= 7 and enemy_uncursed_count >= 2:
		return false
	var enemy_player: Player = match_host.get_player_by_id(enemy_id)
	var enemy_has_uncursed: bool = enemy_uncursed_count >= 1
	var enemy_has_hand: bool = enemy_player != null and enemy_player.hand_cards.size() >= 2
	return enemy_has_uncursed or enemy_has_hand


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
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var is_aggro: bool = is_aggro_archetype()
	var seen_keys: Dictionary = {}

	var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
	var has_otk_robe_synergy: bool = deck_archetype == "otk_combo" or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya")
	var best_artifact_per_ally: Dictionary = {} # ally.name -> best candidate Dictionary (prevents same-turn overwrite!)

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.card_type_enum != GameConstantsScript.CardType.ARTIFACT:
			continue
		var card_id: String = hand_card.get_database_key()
		if card_id == "Belief Crystal" or card_id == "BeliefCrystal":
			continue # Managed solely by evaluate_belief_crystal()
		if seen_keys.has(card_id):
			continue
		seen_keys[card_id] = true

		for ally in my_units:
			if not is_instance_valid(ally.card_is_in_slot):
				continue
			if match_host.action_validator.validate_play_card(bot_player, hand_card, ally.card_is_in_slot) != GameConstantsScript.PlacementReply.SUCCESS:
				continue
			var existing: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(ally)
			var existing_name: String = str(existing.get("artifact_name", ""))
			var existing_turns: int = int(existing.get("artifact_turns", 0))
			var existing_hp: int = int(existing.get("artifact_health", 0))
			var existing_power: float = float(int(existing.get("artifact_attack", 0))) * 2.2 + float(existing_hp) * 1.4
			if existing_name == "Vajra":
				existing_power += 5.0
			elif existing_name == "Kaumodaki":
				existing_power += 5.5
			elif existing_name == "Jade Sphere":
				existing_power += 4.5
			var new_atk: int = hand_card.card_data.artifact_data.bonus_attack if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else hand_card.base_attack
			var new_hp: int = hand_card.card_data.artifact_data.bonus_health if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else hand_card.base_health
			var new_power: float = float(new_atk) * 2.4 + float(new_hp) * 1.6

			var cand_score: float = -10.0
			if card_id == "Insane Contract":
				# Insane Contract expires at end of turn — only equip onto a hero that can attack NOW!
				if ally.is_emperor_card or ally.is_face_down or not status_sys.can_unit_attack(ally):
					continue
				var can_hit_now: bool = false
				var hits_face_now: bool = false
				for enemy in enemy_units:
					if match_host.action_validator.validate_attack(bot_player, ally, enemy) or can_unit_attack_target_after_move(match_host, bot_player_id, ally, enemy) != &"":
						can_hit_now = true
						if enemy.is_emperor_card:
							hits_face_now = true
				if not can_hit_now:
					continue
				cand_score = 2420.0 if pending_emp_buffs.has("Insane Contract") else (38.0 + (12.0 if hits_face_now else 0.0))
			else:
				if card_id == "Vajra":
					new_power = 9.5 + (4.5 if existing_name == "" else 0.0)
				elif card_id == "Mystical Bell":
					new_power += (7.5 if is_aggro else 4.0)
				elif card_id == "Kaumodaki":
					new_power += 9.0
				elif card_id == "Jade Sphere":
					new_power += 7.5

				# Only protect/prioritize Prickly Robe in OTK decks or when Alaksmi/Daitya synergy is present!
				if existing_name == "Prickly Robe" and card_id != "Prickly Robe" and has_otk_robe_synergy:
					continue
				var robe_combo_live_now: bool = card_id == "Prickly Robe" and (has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya"))
				if card_id == "Prickly Robe" and has_otk_robe_synergy:
					new_power += 11.0
					if existing_name != "Prickly Robe" and robe_combo_live_now:
						new_power += 12.0

				# Heavily penalize overwriting a fresh undamaged artifact (e.g. Jade Sphere equipped this turn) unless lethal or OTK combo is live now!
				var overwrite_penalty: float = 0.0
				if not existing_name.is_empty() and existing_name != "Katar" and existing_turns >= 2 and not pending_emp_buffs.has(card_id) and not robe_combo_live_now:
					overwrite_penalty = 12.0

				var gain: float = new_power - existing_power - overwrite_penalty
				if gain >= 2.0:
					cand_score = 9.0 + gain
					if pending_emp_buffs.has(card_id) and ally.is_emperor_card:
						cand_score = 2415.0
					elif ally.is_emperor_card and card_id in ["Kaumodaki", "Mystical Bell", "Vajra", "Jade Sphere"]:
						var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, ally, enemy_units)
						if bool(emp_reach["can_reach"]):
							cand_score += 34.0

			if cand_score > 0.25:
				var ally_key: String = str(ally.name)
				var prev_best: Dictionary = best_artifact_per_ally.get(ally_key, {})
				if prev_best.is_empty() or cand_score > float(prev_best.get("score", -9999.0)):
					best_artifact_per_ally[ally_key] = {
						"type": "play_card",
						"card_key": card_id,
						"card_name": hand_card.name,
						"slot_name": ally.card_is_in_slot.data.slot_name,
						"is_face_down": false,
						"target_card_names": [],
						"score": cand_score,
						"reason": "Equip %s" % hand_card.card_name,
					}

	for ally_key in best_artifact_per_ally.keys():
		candidates.append(best_artifact_per_ally[ally_key])


# ---------------------------------------------------------------------------
# CATEGORY 6: PLAY UNITS (FACE-UP & SET) + SMART POSITIONING + BATTLECRY TARGETS
# ---------------------------------------------------------------------------

func collect_play_unit_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var all_slots := get_all_board_slots(match_host)
	var seen_keys: Dictionary = {}
	var shared_unit_slots: Array[Node2D] = []
	var has_shared_unit_slots: bool = false
	var holding_blood_offering: bool = should_bait_for_blood_offering(match_host, bot_player_id)

	# Detect board-wide one-shot buff unit (Camazotz) so other affordable heroes spawn first
	# and receive its +1 ATK on_enter buff before any allies attack.
	var pending_board_buff_cost: int = -1
	var pending_board_buff_card: BaseCard = null
	var has_hero_before_board_buff: bool = false
	if not bool(current_lethal_plan.get("is_lethal", false)):
		for hand_check in bot_player.hand_cards:
			if is_instance_valid(hand_check) and hand_check.get_database_key() == "Camazotz":
				var cam_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_check.card_data, hand_check.current_cost)
				if bot_player.current_ap >= cam_cost:
					pending_board_buff_cost = cam_cost
					pending_board_buff_card = hand_check
					break
		if pending_board_buff_cost >= 0 and is_instance_valid(pending_board_buff_card):
			var free_slot_count: int = 0
			for s_node in all_slots:
				if not s_node.is_occupied and match_host.action_validator.validate_play_card(bot_player, pending_board_buff_card, s_node) == GameConstantsScript.PlacementReply.SUCCESS:
					free_slot_count += 1
					if free_slot_count >= 2:
						break
			if free_slot_count >= 2:
				for hand_check in bot_player.hand_cards:
					if not is_instance_valid(hand_check) or hand_check.card_type_enum != GameConstantsScript.CardType.HERO:
						continue
					var other_id: String = hand_check.get_database_key()
					if other_id == "Camazotz" or other_id == "Belief Crystal" or other_id == "BeliefCrystal":
						continue
					var other_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_check.card_data, hand_check.current_cost)
					if bot_player.current_ap >= pending_board_buff_cost + other_cost:
						has_hero_before_board_buff = true
						break

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		if hand_card.card_type_enum in [GameConstantsScript.CardType.EMPEROR, GameConstantsScript.CardType.SPELL, GameConstantsScript.CardType.ARTIFACT]:
			continue
		var card_id: String = hand_card.get_database_key()
		if card_id == "Belief Crystal" or card_id == "BeliefCrystal":
			continue # Managed solely by evaluate_belief_crystal()
		if seen_keys.has(card_id):
			continue
		seen_keys[card_id] = true

		# Fast AP pre-check before querying all 16 board slots
		var effective_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		if bot_player.current_ap < effective_cost:
			continue

		# Collect all valid slots (cache once for standard HERO/PLOY units — identical placement rules!)
		var valid_slots: Array[Node2D] = []
		var is_standard_unit: bool = hand_card.card_type_enum == GameConstantsScript.CardType.HERO
		if is_standard_unit and has_shared_unit_slots:
			valid_slots = shared_unit_slots
		else:
			for slot_node in all_slots:
				if slot_node.is_occupied:
					continue
				if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
					valid_slots.append(slot_node)
			if is_standard_unit:
				shared_unit_slots = valid_slots
				has_shared_unit_slots = true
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
			var is_defensive_archetype: bool = deck_archetype in ["meta_control", "control", "fortress", "otk_combo", "fatigue"]
			var bot_deck_left: int = bot_player.deck_cards.size()
			var is_charge_unit: bool = hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.CHARGE)
			var is_taunt_unit: bool = hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.TAUNT)
			var in_lethal_danger: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
			var danger_bonus: float = 0.0
			if in_lethal_danger:
				if is_taunt_unit:
					danger_bonus += 26.0
				if card_id in ["Sion", "Puck", "Dice", "Forbidden Fruit", "Alaksmi", "Puadotaci"]:
					danger_bonus += 16.0
			var bait_face_up_penalty: float = 0.0
			if holding_blood_offering and not is_charge_unit and not is_taunt_unit and not (card_id in CURSE_BENEFIT_UNITS) and not (card_id in BLOOD_OFFERING_BAIT_EXEMPT_BATTLECRIES):
				bait_face_up_penalty = -5.5 if effective_cost >= 3 else -3.5

			# Anti-flood / board-value discipline: non-Aggro decks don't mindlessly dump hand onto an already-won board!
			var board_flood_penalty: float = 0.0
			var my_faceup_heroes: int = 0
			var enemy_faceup_heroes: int = 0
			var enemy_id_for_board: int = 2 if bot_player_id == 1 else 1
			for u in get_board_units(match_host, bot_player_id):
				if not u.is_emperor_card and not u.is_face_down:
					my_faceup_heroes += 1
			for u in get_board_units(match_host, enemy_id_for_board):
				if not u.is_emperor_card and not u.is_face_down:
					enemy_faceup_heroes += 1
			if not is_aggro_archetype() and not in_lethal_danger and not bool(current_lethal_plan.get("is_lethal", false)):
				var is_value_or_removal_play: bool = bc_bonus >= 8.0 or (card_id in ["Jarri", "Leviathan", "Elel", "Ereshkigal", "Nintu", "Erge", "Heros", "Befana", "Vodnik", "Sappo Feruso"])
				if not is_charge_unit and not is_value_or_removal_play:
					if my_faceup_heroes >= 3 and enemy_faceup_heroes <= 1:
						board_flood_penalty = -26.0
					elif my_faceup_heroes >= 2 and my_faceup_heroes >= enemy_faceup_heroes + 2:
						board_flood_penalty = -15.0

			var allow_set_face_down: bool = not (card_id in NO_SET_FACE_DOWN_CARDS) and not (hand_card.base_health <= 3 and effective_cost >= 4)
			var enemy_emp_for_set := get_emperor_on_board(match_host, enemy_id_for_board)
			var enemy_is_lp: bool = is_instance_valid(enemy_emp_for_set) and enemy_emp_for_set.get_database_key() == "Emperor of Lost Paradise"
			var is_good_ambush_set: bool = (
				(is_defensive_archetype or deck_archetype == "midrange")
				and is_standard_unit
				and not is_charge_unit
				and (
					card_id in ["Sappo Feruso", "Chert", "Diti", "Sion", "Pani", "Nisroch", "Moloch", "Adrammelech"]
					or (enemy_is_lp and hand_card.base_health >= 3 and bc_bonus < 4.0 and my_faceup_heroes == 0 and enemy_faceup_heroes == 0)
				)
			)
			if not should_hold_face_up:
				var buff_order_adjust: float = 0.0
				if has_hero_before_board_buff:
					if card_id == "Camazotz":
						buff_order_adjust = -32.0
					elif is_standard_unit and bot_player.current_ap >= pending_board_buff_cost + effective_cost:
						buff_order_adjust = 38.0
				var face_up_total_score: float = base_play_score + best_slot_score + bait_face_up_penalty + danger_bonus + board_flood_penalty + buff_order_adjust
				if face_up_total_score > 0.25:
					candidates.append({
						"type": "play_card",
						"card_key": card_id,
						"card_name": hand_card.name,
						"slot_name": best_slot.data.slot_name,
						"is_face_down": false,
						"target_card_names": bc_targets,
						"score": face_up_total_score,
						"reason": "Play %s at %s" % [hand_card.card_name, str(best_slot.data.slot_name)],
					})
				# Control / Midrange / LP decks can Set spell-proof units face-down to dodge Curses/removal and flip later!
				if allow_set_face_down and ((is_defensive_archetype and bot_deck_left <= 10) or is_good_ambush_set or (holding_blood_offering and is_standard_unit and not is_charge_unit)):
					var set_score: float = 10.0 + float(hand_card.base_health) * 0.95 + best_slot_score * 0.65 + (board_flood_penalty * 0.5)
					if bot_deck_left <= 10 and is_defensive_archetype:
						set_score += 4.5
					if enemy_is_lp and my_faceup_heroes == 0 and enemy_faceup_heroes == 0 and bc_bonus < 3.0:
						set_score += 5.0 # Avoid exposing first hero to LP Curse/removal on an empty board
					if holding_blood_offering:
						set_score += 5.5
					if set_score > 0.25:
						candidates.append({
							"type": "play_card",
							"card_key": card_id,
							"card_name": hand_card.name,
							"slot_name": best_slot.data.slot_name,
							"is_face_down": true,
							"target_card_names": [],
							"score": set_score,
							"reason": "Set %s face-down as blocker at %s" % [hand_card.card_name, str(best_slot.data.slot_name)],
						})
			elif allow_set_face_down and bot_player.current_ap >= effective_cost and (get_board_units(match_host, bot_player_id).size() <= 3 or is_defensive_archetype or holding_blood_offering):
				# Preserve situational Battlecry (Sappo Feruso, Leviathan in LP mirror, Dice on empty board)
				# by Setting face-down as a spell-proof blocker / Ambush threat!
				var hold_set_score: float = 9.0 + float(hand_card.base_health) * 0.85 + best_slot_score * 0.6 + (board_flood_penalty * 0.5)
				if card_id == "Sappo Feruso":
					hold_set_score += 4.5 # 3/3 face-down blocker that flips into team-swap removal later!
				if holding_blood_offering:
					hold_set_score += 5.5
				if hold_set_score > 0.25:
					candidates.append({
						"type": "play_card",
						"card_key": card_id,
						"card_name": hand_card.name,
						"slot_name": best_slot.data.slot_name,
						"is_face_down": true,
						"target_card_names": [],
						"score": hold_set_score,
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
			var dmg := 1 + injured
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
			var bot_player: Player = match_host.get_player_by_id(bot_player_id)
			var has_befana_combo: bool = (
				difficulty == Difficulty.TACTICAL
				and bot_player != null
				and bot_player.current_ap >= 8
				and has_card_in_hand_by_id(bot_player, "Befana")
			)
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
				if has_befana_combo and e.base_cost <= 4:
					s += 18.0 # Setup guaranteed Vodnik -> Befana kill!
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
				if u.get_owner_player_id() != enemy_id or not u.is_face_down:
					continue
				var s: float = 10.5
				if difficulty == Difficulty.TACTICAL and known_set_card_costs.has(str(u.name)):
					var known_cost: int = int(known_set_card_costs[str(u.name)])
					if known_cost <= 4:
						s = 24.0 # Guaranteed kill + 5/4 body from Vodnik+Befana combo!
					else:
						continue # Never suicide Befana into a known 5+ cost unit!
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
			# No valuable enemy hero to steal yet -> Set face-down as a 3/3 blocker instead of giving away a free 3/3!
			return {"bonus": -12.0, "targets": [], "hold_face_up": true}

		"Dice":
			var enemy_face_up_heroes: int = 0
			var one_hp_kills: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					enemy_face_up_heroes += 1
					if e.current_health <= 1 and not status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD):
						one_hp_kills += 1
			if enemy_face_up_heroes <= 0:
				return {"bonus": -8.0, "targets": [], "hold_face_up": true}
			var missing_emp_hp: int = maxi(0, my_emperor.max_health - my_emperor.current_health) if is_instance_valid(my_emperor) else 0
			var heal_val: float = float(mini(enemy_face_up_heroes, missing_emp_hp)) * 2.4
			return {"bonus": float(enemy_face_up_heroes) * 3.8 + float(one_hp_kills) * 5.5 + heal_val, "targets": [], "hold_face_up": false}

		"Leviathan":
			# Avoid feeding enemy LP Curse-benefit units (Satan, Sion, Nisroch, Dumuzid, Ashmodai) in LP mirrors!
			var enemy_curse_beneficiaries: int = 0
			var enemy_regular_heroes: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					if e.get_database_key() in CURSE_BENEFIT_UNITS:
						enemy_curse_beneficiaries += 1
					else:
						enemy_regular_heroes += 1
			if enemy_curse_beneficiaries > 0 and enemy_regular_heroes <= enemy_curse_beneficiaries:
				return {"bonus": -10.0, "targets": [], "hold_face_up": true}
			return {"bonus": 5.5 + float(mini(enemy_regular_heroes, 3)) * 2.0, "targets": [], "hold_face_up": false}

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

		"Tawiskala":
			var bot_p: Player = match_host.get_player_by_id(bot_player_id)
			var deck_left: int = bot_p.deck_cards.size() if bot_p != null else 15
			var fatigue_urgency: float = 0.0
			if deck_left == 0:
				fatigue_urgency = 24.0
			elif deck_left <= 4:
				fatigue_urgency = 14.0
			elif deck_left <= 8:
				fatigue_urgency = 6.5
			var best_copy: BaseCard = null
			var best_copy_score: float = -999.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if not is_instance_valid(u) or u.is_emperor_card or u.is_face_down:
					continue
				var u_key: String = u.get_database_key()
				var copy_val: float = float(u.base_cost) * 1.6 + float(u.base_attack + u.base_health) * 0.45
				if u_key in ["Ereshkigal", "Puadotaci", "Elel", "Indrajit", "Kuvalayapida", "Satan", "Orphidon", "Shiva", "Lucifer", "Beelzebub", "Jarri"]:
					copy_val += 9.5
				elif u_key in ["Nintu", "Belphegor", "Carvaka", "Heros", "Pani", "Kubera", "Alaksmi", "Vodnik", "Aghora", "Trijata"]:
					copy_val += 5.0
				elif u_key == "Tawiskala" and deck_left <= 5:
					copy_val += 12.0
				if copy_val > best_copy_score:
					best_copy_score = copy_val
					best_copy = u
			if best_copy != null:
				return {"bonus": clampf(best_copy_score * 0.55, 2.0, 14.0) + fatigue_urgency, "targets": [best_copy.name], "hold_face_up": false}
			# No other face-up hero yet — still worth playing if avoiding imminent deck-out (copies itself) or curving out in aggro
			if fatigue_urgency > 0.0:
				return {"bonus": fatigue_urgency, "targets": [], "hold_face_up": false}
			return {"bonus": -2.0 if not is_aggro_archetype() else 1.0, "targets": [], "hold_face_up": false}

		"Sinhika":
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				var sh_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("needs_emperor_buff_cards", []) as Array).has("Sinhika")
				if sh_lethal:
					return {"bonus": 2400.0, "targets": [], "hold_face_up": false}
				var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, enemy_units)
				if bool(emp_reach["hits_emperor"]):
					var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)
					if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
						if (get_effective_attack_damage(match_host, my_emperor) + 3) >= enemy_emperor.current_health and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
							return {"bonus": 2390.0, "targets": [], "hold_face_up": false}
						return {"bonus": 42.0 if is_aggro_archetype() else 30.0, "targets": [], "hold_face_up": false}
				if bool(emp_reach["can_reach"]):
					return {"bonus": 32.0 if is_aggro_archetype() else 22.0, "targets": [], "hold_face_up": false}
			return {"bonus": 2.0, "targets": [], "hold_face_up": false}

		"Camazotz":
			var ready_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO and status_sys.can_unit_attack(ally):
					ready_allies += 1
			if ready_allies >= 2:
				return {"bonus": 28.0 + float(ready_allies) * 4.5, "targets": [], "hold_face_up": false}
			if ready_allies == 1:
				return {"bonus": 12.0, "targets": [], "hold_face_up": false}
			return {"bonus": 3.0, "targets": [], "hold_face_up": false}

		"Jall":
			var jall_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Jall")
			if jall_lethal and is_instance_valid(enemy_emperor) and valid_candidates.has(enemy_emperor):
				return {"bonus": 2002.0, "targets": [enemy_emperor.name], "hold_face_up": false}
			var best_jall_target: BaseCard = null
			var best_jall_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() != enemy_id:
					continue
				var s := score_spell_damage_target(match_host, u, 1)
				if s > best_jall_s:
					best_jall_s = s
					best_jall_target = u
			if best_jall_target != null:
				return {"bonus": best_jall_s * 0.85, "targets": [best_jall_target.name], "hold_face_up": false}
			return {"bonus": 0.5, "targets": [], "hold_face_up": false}

		"Dullahan":
			var enemies_within_2: int = 0
			for e in enemy_units:
				if not e.is_face_down and is_instance_valid(e.card_is_in_slot):
					enemies_within_2 += 1
			return {"bonus": 8.0 + float(mini(enemies_within_2, 3)) * 3.0, "targets": [], "hold_face_up": false}

		"Manibhadra":
			var mani_bonus: float = 11.0
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				mani_bonus += 16.0
			return {"bonus": mani_bonus, "targets": [], "hold_face_up": false}

		"Zu":
			var zu_bonus: float = 10.0
			for e in enemy_units:
				if not e.is_face_down:
					if status_sys.has_status(e, GameConstantsScript.StatusType.TAUNT) or status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD) or status_sys.has_status(e, GameConstantsScript.StatusType.INVISIBILITY):
						zu_bonus += 6.0
			if is_instance_valid(enemy_emperor) and enemy_emperor.get_database_key() == "Emperor of Lost Paradise":
				zu_bonus += 4.5
			return {"bonus": zu_bonus, "targets": [], "hold_face_up": false}

		"Vanth":
			var ally_hero_count: int = 0
			for a in my_units:
				if not a.is_face_down and a.card_type_enum == GameConstantsScript.CardType.HERO:
					ally_hero_count += 1
			return {"bonus": 14.0 if ally_hero_count >= 3 else -6.0, "targets": [], "hold_face_up": false}

		"Jahi":
			var has_ally_hero: bool = false
			for a in my_units:
				if not a.is_face_down and a.card_type_enum == GameConstantsScript.CardType.HERO:
					has_ally_hero = true
					break
			return {"bonus": 6.0 if has_ally_hero else 0.0, "targets": [], "hold_face_up": false}

		"Beng", "Aesma", "Eratemu":
			var charge_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has(card_id)
			if charge_lethal:
				return {"bonus": 2010.0, "targets": [], "hold_face_up": false}
			var charge_bonus: float = 4.0
			var bot_player: Player = match_host.get_player_by_id(bot_player_id)
			# Aesma excels at disrupting enemy face-down Set cards immediately via Charge (COMBAT_REVEAL cancels On-Faceup/Battlecry!)
			if card_id == "Aesma":
				for e in enemy_units:
					if e.is_face_down and is_instance_valid(e.card_is_in_slot):
						for slot_node in get_all_board_slots(match_host):
							if not slot_node.is_occupied and calculate_grid_distance(slot_node, e.card_is_in_slot) == 1:
								if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
									charge_bonus = maxf(charge_bonus, 14.5)
									break
			if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot) and not is_emperor_protected_from_lethal(match_host, enemy_id):
				for slot_node in get_all_board_slots(match_host):
					if not slot_node.is_occupied and calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) == 1:
						if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
							charge_bonus = maxf(charge_bonus, 16.0 if is_aggro_archetype() else 12.0)
							break
			return {"bonus": charge_bonus, "targets": [], "hold_face_up": false}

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

	if card_id == "Elel":
		# Elel buffs a random allied unit on the inner ring at turn end — prefer placing Elel on the inner ring!
		var grid_ref: Array = match_host.game_board.board_slots if match_host.game_board != null else []
		var cols: int = grid_ref.size()
		var rows: int = (grid_ref[0] as Array).size() if cols > 0 and grid_ref[0] is Array else 0
		if cols > 2 and rows > 2 and slot_node.data != null:
			var sp: Vector2i = slot_node.data.grid_position
			var is_inner: bool = sp.x > 0 and sp.x < cols - 1 and sp.y > 0 and sp.y < rows - 1
			if is_inner:
				score += 4.5
	if card_id == "Kuvalayapida":
		for enemy in enemy_units:
			if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO and enemy.current_attack >= 3 and is_instance_valid(enemy.card_is_in_slot):
				if calculate_grid_distance(slot_node, enemy.card_is_in_slot) == 1:
					score += 9.0

	if is_defender:
		# Place Taunt walls adjacent to allied Emperor and confronting enemy attackers!
		if dist_to_my_emp == 1:
			score += 5.5 + (10.0 if bool(current_enemy_threat_info.get("is_in_danger", false)) else 0.0)
		if adjacent_enemy_count > 0:
			score += 3.5
		score += float(4 - mini(dist_to_enemy_emp, 4)) * 0.8
	elif is_backline:
		# Keep engines & ranged units safe away from adjacent enemies
		score += float(mini(min_dist_to_enemy, 4)) * 2.2
		if adjacent_enemy_count > 0:
			score -= 5.0
	elif is_charge:
		# Charge units want immediate targets in attack range — especially Enemy Emperor!
		if dist_to_enemy_emp == 1:
			score += 12.0
		if adjacent_enemy_count > 0:
			score += 8.0
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 2.0
	else:
		# Standard tempo/bruiser units advance toward the enemy board while protecting center control
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 1.4
		if is_aggro_archetype() and dist_to_enemy_emp == 1:
			score += 4.5
		if min_dist_to_enemy == 2:
			score += 1.5 # Threatens next-turn move+attack without taking free hits

	if card_id == "Dullahan" and dist_to_enemy_emp <= 2:
		score += 6.0

	# Slight center-board preference for better mobility
	var pos: Vector2i = slot_node.data.grid_position
	if (pos.x == 1 or pos.x == 2) and (pos.y == 1 or pos.y == 2):
		score += 0.9

	# Never block a landing tile reserved by a lethal move-attacker!
	if bool(current_lethal_plan.get("is_lethal", false)):
		var reserved_slots: Array = (current_lethal_plan.get("move_attackers", {}) as Dictionary).values()
		if reserved_slots.has(slot_node.data.slot_name):
			score -= 200.0
	# Avoid cluttering an attack lane that a ready ally can step into and swing this turn!
	elif not is_charge and reserved_attack_move_slots.has(slot_node.data.slot_name):
		score -= 14.0

	return score


# ---------------------------------------------------------------------------
# CATEGORY 7: FLIP OWN SET CARDS (PATIENT AMBUSH & FLIP -> MOVE -> ATTACK)
# ---------------------------------------------------------------------------

func estimate_best_post_flip_attack_score(match_host: Node, bot_player_id: int, unit: BaseCard) -> float:
	if not is_instance_valid(unit) or not is_instance_valid(unit.card_is_in_slot):
		return 0.0
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var atk_val: int = maxi(unit.current_attack, unit.base_attack)
	if atk_val <= 0:
		return 0.0
	var move_reach: int = unit.current_move_range if status_sys.can_unit_move(unit) else 0
	var max_reach: int = unit.current_attack_range + move_reach
	var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
	var best_score: float = 0.0
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		if not status_sys.is_attack_targetable(enemy, unit):
			continue
		if not can_damage_shiva(unit, enemy):
			continue
		var dist: int = calculate_grid_distance(unit.card_is_in_slot, enemy.card_is_in_slot)
		if dist > max_reach:
			continue
		var s: float = 0.0
		if enemy.is_emperor_card:
			if not enemy_emp_protected:
				if atk_val >= enemy.current_health:
					s = 1200.0
				else:
					s = float(atk_val) * (4.2 if is_aggro_archetype() else 2.8) + 4.0
		else:
			var def_val: float = evaluate_unit_value(match_host, enemy)
			var dies: bool = (not enemy.is_face_down) and atk_val >= enemy.current_health and not status_sys.has_status(enemy, GameConstantsScript.StatusType.SACRED_SHIELD)
			var retal: int = enemy.current_attack if not enemy.is_face_down else 2
			if dies:
				s = 12.0 + def_val * 1.15 - (float(retal) * 0.9 if retal < unit.current_health else evaluate_unit_value(match_host, unit) * 0.8)
			elif retal < unit.current_health:
				s = float(atk_val) * 1.5 - float(retal) * 0.9
		best_score = maxf(best_score, s)
	return best_score


func collect_flip_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emp := get_emperor_on_board(match_host, enemy_id)
	var enemy_is_lp: bool = is_instance_valid(enemy_emp) and enemy_emp.get_database_key() == "Emperor of Lost Paradise"
	for unit in get_board_units(match_host, bot_player_id):
		if not unit.is_face_down:
			continue
		if not match_host.action_validator.validate_flip(bot_player, unit):
			continue
		var bc_eval := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, unit)
		if bool(bc_eval.get("hold_face_up", false)):
			continue
		var bc_bonus: float = float(bc_eval.get("bonus", 0.0))
		var post_flip_atk: float = estimate_best_post_flip_attack_score(match_host, bot_player_id, unit)
		if deck_archetype in ["meta_control", "fatigue"] and bot_player.deck_cards.size() <= 8 and bc_bonus < 4.0 and post_flip_atk < 12.0:
			continue
		# Patient Set discipline: keep Set cards face-down (spell/curse-proof) unless flipping unlocks a strong Battlecry or immediate (Move->)Attack!
		if not is_aggro_archetype() and bc_bonus < 4.0 and post_flip_atk < (10.0 if enemy_is_lp else 8.0):
			continue
		var flip_score: float = 9.5 + bc_bonus + post_flip_atk * 0.65 + float(unit.base_attack) * 0.9
		if post_flip_atk >= 1000.0:
			flip_score = 2120.0
		candidates.append({
			"type": "flip",
			"card_name": unit.name,
			"target_card_names": bc_eval.get("targets", []),
			"score": flip_score,
			"reason": "Flip %s face-up" % unit.card_name,
		})


# ---------------------------------------------------------------------------
# CATEGORY 8: TACTICAL MOVEMENT & SWAPS (MOVE -> ATTACK, MOVE -> EMPEROR SKILL, MOVE -> FLIP -> ATTACK)
# ---------------------------------------------------------------------------

func compute_best_attack_score_from_slot(
	match_host: Node,
	unit: BaseCard,
	candidate_slot: Node2D,
	enemy_units: Array[BaseCard]
) -> float:
	if not is_instance_valid(unit) or not is_instance_valid(candidate_slot) or unit.is_face_down:
		return 0.0
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	if not status_sys.can_unit_attack(unit) or get_effective_attack_damage(match_host, unit) <= 0:
		return 0.0
	var enemy_id: int = 2 if unit.get_owner_player_id() == 1 else 1
	var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
	var enemy_has_taunt_adjacent: bool = false
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot) or enemy.is_face_down:
			continue
		if status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT) and calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) <= unit.current_attack_range:
			enemy_has_taunt_adjacent = true
			break
	var best_atk: float = 0.0
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		if calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) > unit.current_attack_range:
			continue
		if not status_sys.is_attack_targetable(enemy, unit):
			continue
		if enemy_has_taunt_adjacent and not status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT):
			continue
		var pair_score: float = score_attack_pair(match_host, unit, enemy, [unit], false, enemy_emp_protected)
		if pair_score > best_atk:
			best_atk = pair_score
	return best_atk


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

	# Check if Emperor Skill is already queued as a candidate so Emperor can Move FIRST, then cast Emperor Skill!
	var pending_emp_skill_score: float = -1.0
	for cand in candidates:
		if str(cand.get("type", "")) == "emperor_skill":
			pending_emp_skill_score = maxf(pending_emp_skill_score, float(cand.get("score", -1.0)))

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
		var current_atk_score: float = compute_best_attack_score_from_slot(match_host, unit, current_slot, enemy_units)

		var best_dest: Node2D = null
		var best_gain: float = 1.6 # Minimum gain threshold so units never shuffle pointlessly!
		var best_dest_atk_score: float = 0.0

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
				best_dest_atk_score = compute_best_attack_score_from_slot(match_host, unit, dest_slot, enemy_units)

		if is_instance_valid(best_dest):
			var move_final_score: float = best_gain
			# 1. Move -> Attack mastery: prioritize stepping into a strong immediate attack AHEAD of generic non-removal unit plays!
			if not unit.is_face_down and best_dest_atk_score >= 10.0 and best_dest_atk_score > current_atk_score + 3.0:
				move_final_score = maxf(move_final_score, best_dest_atk_score + 18.0)
			elif not unit.is_face_down and best_dest_atk_score >= 6.0 and best_dest_atk_score > current_atk_score + 3.0:
				move_final_score = maxf(move_final_score, best_dest_atk_score + 6.0)
			elif not unit.is_face_down and not unit.is_emperor_card and status_sys.can_unit_attack(unit) and get_effective_attack_damage(match_host, unit) >= 2:
				if reserved_attack_move_slots.has(best_dest.data.slot_name):
					move_final_score += 10.0
			# 2. Move Emperor -> Use Emperor Skill mastery: move Emperor FIRST before Emperor Skill consumes remaining actions!
			if unit.is_emperor_card and pending_emp_skill_score > 0.25 and best_gain >= 2.2:
				move_final_score = maxf(move_final_score, pending_emp_skill_score + 2.0)
			candidates.append({
				"type": "move",
				"card_name": unit.name,
				"slot_name": best_dest.data.slot_name,
				"score": move_final_score,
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
		var emp_eff_atk: int = get_effective_attack_damage(match_host, unit)
		var owner_player: Player = match_host.get_player_by_id(unit.get_owner_player_id())
		var has_emp_buff_in_hand: bool = false
		if owner_player != null:
			for h_card in owner_player.hand_cards:
				if is_instance_valid(h_card) and h_card.get_database_key() in ["Heart Devourer", "Sinhika", "Kaumodaki", "Mystical Bell", "Vajra", "Jade Sphere", "Manibhadra"]:
					has_emp_buff_in_hand = true
					break
		var threat_adjacent: float = 0.0
		var emp_in_danger: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
		for enemy in enemy_units:
			if not is_instance_valid(enemy.card_is_in_slot):
				continue
			var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
			var enemy_reach: int = enemy.current_attack_range + (0 if status_sys.has_status(enemy, GameConstantsScript.StatusType.GROUNDED) else enemy.current_move_range)
			if dist <= enemy.current_attack_range:
				threat_adjacent += float(maxi(1, enemy.current_attack)) * (4.5 if emp_in_danger else (0.9 if (has_jade_sphere and unit.current_health >= 10) else 2.2))
			elif emp_in_danger and dist <= enemy_reach:
				threat_adjacent += float(maxi(1, enemy.current_attack)) * 2.5
		score -= threat_adjacent
		var is_armed_aggro_emp: bool = emp_eff_atk >= 2 or (is_aggro_archetype() and (emp_eff_atk >= 1 or has_jade_sphere or unit.equipped_artifact != null or has_emp_buff_in_hand))
		if can_attack_after_move and is_armed_aggro_emp:
			for enemy in enemy_units:
				if is_instance_valid(enemy.card_is_in_slot) and calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) <= unit.current_attack_range:
					if enemy.is_emperor_card and not is_emperor_protected_from_lethal(match_host, enemy.get_owner_player_id()):
						if emp_eff_atk > 0 and enemy.current_health <= emp_eff_atk:
							score += 900.0
						elif emp_eff_atk >= 1:
							score += 22.0 + float(emp_eff_atk) * 3.5
					elif emp_eff_atk > 0 and enemy.current_health <= emp_eff_atk and (enemy.current_attack <= 2 or has_jade_sphere):
						score += 9.0
		if is_aggro_archetype() and unit.current_health >= 9 and (emp_eff_atk >= 1 or unit.equipped_artifact != null or has_emp_buff_in_hand) and is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
			var dist_to_emp := calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot)
			score += float(5 - mini(dist_to_emp, 5)) * 2.6
		return score

	# 2. Fragile backline engines prioritize staying out of melee danger
	if card_id in BACKLINE_ENGINE_UNITS and unit.current_attack <= 3:
		for enemy in enemy_units:
			if is_instance_valid(enemy.card_is_in_slot):
				var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
				if dist <= enemy.current_attack_range:
					score -= float(maxi(2, enemy.current_attack)) * 2.0
		return score

	# 3. Ready attackers strongly value stepping into attack range of a high-value target (true score_attack_pair evaluation!)
	if can_attack_after_move:
		var true_attack_score: float = compute_best_attack_score_from_slot(match_host, unit, candidate_slot, enemy_units)
		if true_attack_score > 0.25:
			score += minf(true_attack_score, 900.0)
	elif unit.is_face_down and unit.has_flip_action_available:
		# Move Set -> Flip (1 AP) -> Attack awareness!
		var owner_p: Player = match_host.get_player_by_id(unit.get_owner_player_id())
		if owner_p != null and owner_p.current_ap >= 1 and unit.base_attack >= 2:
			var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, 2 if unit.get_owner_player_id() == 1 else 1)
			var best_set_strike: float = 0.0
			for enemy in enemy_units:
				if not is_instance_valid(enemy.card_is_in_slot):
					continue
				if calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) > unit.current_attack_range:
					continue
				if not status_sys.is_attack_targetable(enemy, unit):
					continue
				if enemy.is_emperor_card and not enemy_emp_protected:
					best_set_strike = maxf(best_set_strike, 900.0 if unit.base_attack >= enemy.current_health else float(unit.base_attack) * 3.0 + 5.0)
				elif not enemy.is_face_down and unit.base_attack >= enemy.current_health:
					best_set_strike = maxf(best_set_strike, 10.0 + evaluate_unit_value(match_host, enemy) * 0.7)
			score += best_set_strike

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
