class_name BotSimState
extends RefCounted

## Pure-data, zero-Node2D match state snapshot and deterministic forward simulator
## used by BotTurnPlanner for 1-turn Beam Search and 1-ply opponent reply lookahead.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const BotCardTaggerScript := preload("res://Shared/Bot/BotCardTagger.gd")
const CardCatalogScript := preload("res://Shared/Effects/CardCatalog.gd")

const MAX_EFFECT_CHAIN_DEPTH: int = 32
const OVERALL_MAX_AP: int = 10

static func is_curse_benefit_unit(card_key: String) -> bool:
	return BotCardTaggerScript.is_curse_benefit_unit(card_key)

const STATUS_BLIND: int = GameConstantsScript.StatusType.BLINDNESS
const STATUS_GROUNDED: int = GameConstantsScript.StatusType.GROUNDED
const STATUS_PARALYZED: int = GameConstantsScript.StatusType.PARALYZED
const STATUS_SLUMBER: int = GameConstantsScript.StatusType.SLUMBER
const STATUS_TAUNT: int = GameConstantsScript.StatusType.TAUNT
const STATUS_SHIELD: int = GameConstantsScript.StatusType.SACRED_SHIELD
const STATUS_INVIS: int = GameConstantsScript.StatusType.INVISIBILITY
const STATUS_UNTARGETABLE: int = GameConstantsScript.StatusType.UNTARGETABLE
const STATUS_DMG_IMMUNE: int = GameConstantsScript.StatusType.DAMAGE_IMMUNITY
const STATUS_IGNORE_RETAL: int = GameConstantsScript.StatusType.IGNORE_RETALIATION
const STATUS_NEG_IMMUNE: int = GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE
const STATUS_SILENCED: int = GameConstantsScript.StatusType.SILENCED
const STATUS_CANNOT_ATTACK: int = GameConstantsScript.StatusType.CANNOT_ATTACK
const STATUS_CURSE_IMMUNE: int = GameConstantsScript.StatusType.CURSE_IMMUNE
const STATUS_CHARGE: int = GameConstantsScript.StatusType.CHARGE
const STATUS_CRIPPLED: int = GameConstantsScript.StatusType.CRIPPLED
const STATUS_SEALED: int = GameConstantsScript.StatusType.SEALED
const STATUS_CANNOT_MOVE: int = GameConstantsScript.StatusType.CANNOT_MOVE
const STATUS_NO_DR_KILL: int = GameConstantsScript.StatusType.NO_DEATHRATTLE_KILL
const STATUS_IGNORE_TAUNT: int = GameConstantsScript.StatusType.IGNORE_TAUNT
const STATUS_IGNORE_SHIELD: int = GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD
const STATUS_IGNORE_INVIS: int = GameConstantsScript.StatusType.IGNORE_INVISIBILITY
const STATUS_REFLECT: int = GameConstantsScript.StatusType.REFLECT_DAMAGE
const STATUS_DESTROY_IMMUNE: int = GameConstantsScript.StatusType.DESTROY_IMMUNE
const STATUS_HIGH_ATK_COMBAT_ONLY: int = GameConstantsScript.StatusType.HIGH_ATK_COMBAT_ONLY

const CURSE_MASK: int = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
const DEBUFF_MASK: int = CURSE_MASK | (1 << 14) | (1 << 18) | (1 << 19) | (1 << 20)


class SimUnit extends RefCounted:
	var node_name: String = ""
	var card_key: String = ""
	var owner_id: int = 1
	var card_type: int = 1
	var is_emperor: bool = false
	var is_face_down: bool = false
	var slot_index: int = -1
	var base_cost: int = 0
	var base_attack: int = 0
	var base_health: int = 1
	var max_health: int = 1
	var current_attack: int = 0
	var current_health: int = 1
	var temp_attack_bonus: int = 0
	var move_range: int = 1
	var attack_range: int = 1
	var can_move: bool = false
	var can_attack: bool = false
	var can_flip: bool = false
	var attacks_remaining: int = 1
	var attacks_per_turn: int = 1
	var has_flipped_up_this_turn: bool = false
	var can_retaliate: bool = true
	var status_mask: int = 0
	var temp_status_mask: int = 0
	var artifact_name: String = ""
	var artifact_attack: int = 0
	var artifact_health: int = 0
	var artifact_bonus_attacks: int = 0
	var artifact_turns: int = 0
	var known_set_cost: int = -1
	var public_set_ap_spent: int = -1
	var set_round_placed: int = -1
	var observed_known_card_key: String = ""
	var end_of_turn_self_damage: int = 0
	var injured_passive_triggered: bool = false
	var summoned_this_turn: bool = false
	var alive: bool = true

	func clone_unit() -> SimUnit:
		var copy := SimUnit.new()
		copy.node_name = node_name
		copy.card_key = card_key
		copy.owner_id = owner_id
		copy.card_type = card_type
		copy.is_emperor = is_emperor
		copy.is_face_down = is_face_down
		copy.slot_index = slot_index
		copy.base_cost = base_cost
		copy.base_attack = base_attack
		copy.base_health = base_health
		copy.max_health = max_health
		copy.current_attack = current_attack
		copy.current_health = current_health
		copy.temp_attack_bonus = temp_attack_bonus
		copy.move_range = move_range
		copy.attack_range = attack_range
		copy.can_move = can_move
		copy.can_attack = can_attack
		copy.can_flip = can_flip
		copy.attacks_remaining = attacks_remaining
		copy.attacks_per_turn = attacks_per_turn
		copy.has_flipped_up_this_turn = has_flipped_up_this_turn
		copy.can_retaliate = can_retaliate
		copy.status_mask = status_mask
		copy.temp_status_mask = temp_status_mask
		copy.artifact_name = artifact_name
		copy.artifact_attack = artifact_attack
		copy.artifact_health = artifact_health
		copy.artifact_bonus_attacks = artifact_bonus_attacks
		copy.artifact_turns = artifact_turns
		copy.known_set_cost = known_set_cost
		copy.public_set_ap_spent = public_set_ap_spent
		copy.set_round_placed = set_round_placed
		copy.observed_known_card_key = observed_known_card_key
		copy.end_of_turn_self_damage = end_of_turn_self_damage
		copy.injured_passive_triggered = injured_passive_triggered
		copy.summoned_this_turn = summoned_this_turn
		copy.alive = alive
		return copy

	func get_public_known_card_key(viewer_player_id: int) -> String:
		if owner_id == viewer_player_id or not is_face_down:
			return card_key
		return observed_known_card_key

	func has_status_bit(status_type: int) -> bool:
		if status_type <= 0 or status_type >= 30:
			return false
		return (status_mask & (1 << status_type)) != 0

	func has_any_curse() -> bool:
		return (status_mask & CURSE_MASK) != 0

	func has_any_debuff() -> bool:
		return (status_mask & DEBUFF_MASK) != 0

	func add_status_bit(status_type: int, is_temporary: bool = false) -> void:
		if status_type <= 0 or status_type >= 30:
			return
		var bit: int = 1 << status_type
		status_mask |= bit
		if is_temporary:
			temp_status_mask |= bit

	func clear_status_bit(status_type: int) -> void:
		if status_type <= 0 or status_type >= 30:
			return
		var bit: int = 1 << status_type
		status_mask &= ~bit
		temp_status_mask &= ~bit


class SimHandCard extends RefCounted:
	var node_name: String = ""
	var card_key: String = ""
	var card_type: int = 1
	var effective_cost: int = 0
	var base_cost: int = 0
	var base_attack: int = 0
	var base_health: int = 1
	var move_range: int = 1
	var attack_range: int = 1
	var attacks_per_turn: int = 1
	var innate_status_mask: int = 0
	var emperor_only: bool = false
	var artifact_bonus_attack: int = 0
	var artifact_bonus_health: int = 0
	var artifact_bonus_attacks: int = 0
	var heuristic_effect_bonus: float = 0.0
	var used: bool = false

	func clone_hand_card() -> SimHandCard:
		var copy := SimHandCard.new()
		copy.node_name = node_name
		copy.card_key = card_key
		copy.card_type = card_type
		copy.effective_cost = effective_cost
		copy.base_cost = base_cost
		copy.base_attack = base_attack
		copy.base_health = base_health
		copy.move_range = move_range
		copy.attack_range = attack_range
		copy.attacks_per_turn = attacks_per_turn
		copy.innate_status_mask = innate_status_mask
		copy.emperor_only = emperor_only
		copy.artifact_bonus_attack = artifact_bonus_attack
		copy.artifact_bonus_health = artifact_bonus_health
		copy.artifact_bonus_attacks = artifact_bonus_attacks
		copy.heuristic_effect_bonus = heuristic_effect_bonus
		copy.used = used
		return copy


var grid_cols: int = 4
var grid_rows: int = 4
var slot_names: Array[StringName] = []
var slot_index_by_name: Dictionary = {}
var slot_occupant: PackedInt32Array = PackedInt32Array()

var planning_player_id: int = 1
var active_player_id: int = 1
var game_round: int = 1
var synthetic_unit_counter: int = 0
var effect_chain_depth: int = 0
var bonus_value_accum: float = 0.0
var faceup_heroes_played_this_turn: int = 0
var cursed_by_skill_this_turn: Array[String] = []

var units: Array[SimUnit] = []
var hand_cards: Array[SimHandCard] = []
var player_states: Array[Dictionary] = [{}, {}]


static func status_bit(status_type: int) -> int:
	return (1 << status_type) if (status_type > 0 and status_type < 30) else 0


static func build_status_mask_from_card(unit: BaseCard, status_system: StatusSystem) -> int:
	var mask: int = 0
	for status_id in range(1, 30):
		if status_system.has_status(unit, status_id as GameConstantsScript.StatusType):
			mask |= (1 << status_id)
	return mask


static func build_innate_status_mask(card_data: CardData) -> int:
	var mask: int = 0
	if card_data != null:
		for raw_status in card_data.innate_statuses:
			var status_int: int = int(raw_status)
			if status_int > 0 and status_int < 30:
				mask |= (1 << status_int)
	return mask


static func is_unit_immune_to_damage(target: SimUnit, source: SimUnit, is_combat: bool) -> bool:
	if target == null:
		return false
	if target.has_status_bit(STATUS_DMG_IMMUNE):
		return true
	if not target.is_face_down and target.has_status_bit(STATUS_HIGH_ATK_COMBAT_ONLY):
		var valid_high_atk_attacker: bool = (
			is_combat
			and source != null
			and not source.is_face_down
			and source.current_attack >= target.current_attack
		)
		return not valid_high_atk_attacker
	# Legacy control Shiva rule (on_before_damaged combat-only ATK < self.atk filter)
	if not target.is_face_down and target.card_key == "Shiva" and is_combat and source != null and not source.is_face_down:
		if source.current_attack < target.current_attack:
			return true
	return false


static func is_unit_immune_to_destroy(target: SimUnit) -> bool:
	if target == null:
		return false
	return not target.is_face_down and target.has_status_bit(STATUS_DESTROY_IMMUNE)


static func make_player_state_dict(
	player_obj: Player,
	emperor_skill_already_used: bool,
	emperor_key: String,
	queue_snapshot: Dictionary
) -> Dictionary:
	var raw_order: Array = queue_snapshot.get("order", [])
	var order_packed := PackedInt32Array()
	for entry in raw_order:
		order_packed.append(int(entry))
	if order_packed.is_empty():
		order_packed = PackedInt32Array([STATUS_BLIND, STATUS_GROUNDED, STATUS_PARALYZED, STATUS_SLUMBER])
	return {
		"current_ap": player_obj.current_ap,
		"max_ap": player_obj.max_ap,
		"emperor_on_board": player_obj.emperor_on_board,
		"emperor_skill_used": emperor_skill_already_used,
		"emperor_id": emperor_key,
		"extra_draw_cost": player_obj.extra_draw_cost,
		"has_used_extra_draw": player_obj.has_used_extra_draw,
		"deck_count": player_obj.deck_cards.size(),
		"turns_since_empty_deck": player_obj.turns_since_empty_deck,
		"hand_count": player_obj.hand_cards.size(),
		"virtual_cards_drawn": 0,
		"curse_queue_order": order_packed,
		"curse_queue_index": int(queue_snapshot.get("index", 0)),
		"yokotsu_bonus": 0,
		"next_spell_cost_reduction": 0,
	}


static func get_set_card_ap_bucket(ap_spent: int) -> String:
	if ap_spent < 0:
		return "unknown"
	if ap_spent <= 3:
		return "low"
	if ap_spent <= 5:
		return "mid"
	return "high"


static func capture_from_match_host(
	match_host: Node,
	bot_player_id: int,
	known_set_costs: Dictionary = {},
	heuristic_bonuses_by_key: Dictionary = {},
	public_set_ap_map: Dictionary = {},
	set_round_map: Dictionary = {},
	observed_known_unit_id_map: Dictionary = {}
) -> RefCounted:
	var sim = new()
	sim.planning_player_id = bot_player_id
	sim.active_player_id = bot_player_id
	sim.game_round = int(match_host.game_round)

	var board_slots: Array = match_host.game_board.board_slots
	sim.grid_cols = board_slots.size()
	sim.grid_rows = (board_slots[0] as Array).size() if sim.grid_cols > 0 and board_slots[0] is Array else 0
	var total_slots: int = sim.grid_cols * sim.grid_rows
	sim.slot_names.resize(total_slots)
	sim.slot_occupant.resize(total_slots)
	sim.slot_occupant.fill(-1)

	var status_system: StatusSystem = match_host.effect_manager.status_system

	for col_index in range(sim.grid_cols):
		var col_array: Array = board_slots[col_index]
		for row_index in range(sim.grid_rows):
			var flat_index: int = col_index * sim.grid_rows + row_index
			var slot_node: Node2D = col_array[row_index]
			if not is_instance_valid(slot_node) or slot_node.data == null:
				continue
			var slot_name: StringName = slot_node.data.slot_name
			sim.slot_names[flat_index] = slot_name
			sim.slot_index_by_name[slot_name] = flat_index

			if slot_node.is_occupied and is_instance_valid(slot_node.card_in_slot):
				var board_unit := slot_node.card_in_slot as BaseCard
				if board_unit == null or board_unit.current_health <= 0:
					continue
				var unit := SimUnit.new()
				unit.node_name = str(board_unit.name)
				unit.card_key = board_unit.get_database_key()
				unit.owner_id = board_unit.get_owner_player_id()
				unit.card_type = int(board_unit.card_type_enum)
				unit.is_emperor = board_unit.is_emperor_card
				unit.is_face_down = board_unit.is_face_down
				unit.slot_index = flat_index
				unit.base_cost = board_unit.base_cost
				unit.base_attack = board_unit.base_attack
				unit.base_health = board_unit.base_health
				unit.max_health = board_unit.max_health
				unit.current_attack = board_unit.current_attack
				unit.current_health = board_unit.current_health
				unit.move_range = maxi(0, board_unit.current_move_range)
				unit.attack_range = maxi(1, board_unit.current_attack_range)
				unit.can_move = status_system.can_unit_move(board_unit)
				unit.can_attack = status_system.can_unit_attack(board_unit)
				unit.can_flip = board_unit.is_face_down and board_unit.has_flip_action_available and status_system.can_unit_flip(board_unit)
				unit.attacks_per_turn = maxi(1, board_unit.card_data.attacks_per_turn if board_unit.card_data != null else 1)
				unit.attacks_remaining = board_unit.attacks_remaining if board_unit.attacks_remaining > 0 else (unit.attacks_per_turn if unit.can_attack else 0)
				unit.has_flipped_up_this_turn = board_unit.has_flipped_up_this_turn
				unit.can_retaliate = board_unit.can_retaliate
				unit.status_mask = build_status_mask_from_card(board_unit, status_system)
				unit.injured_passive_triggered = unit.current_health < unit.max_health
				if known_set_costs.has(unit.node_name):
					unit.known_set_cost = int(known_set_costs[unit.node_name])
				if public_set_ap_map.has(unit.node_name):
					unit.public_set_ap_spent = int(public_set_ap_map[unit.node_name])
				if set_round_map.has(unit.node_name):
					unit.set_round_placed = int(set_round_map[unit.node_name])
				if unit.owner_id != bot_player_id and unit.is_face_down:
					if observed_known_unit_id_map.has(unit.node_name):
						unit.observed_known_card_key = str(observed_known_unit_id_map[unit.node_name])
						unit.card_key = unit.observed_known_card_key
						unit.current_attack = unit.base_attack
						unit.current_health = unit.base_health
						unit.max_health = unit.base_health
					else:
						# NEVER peek at hidden card_id or stats of unknown enemy Set cards played face-down from hand!
						unit.observed_known_card_key = ""
						unit.card_key = "__UNKNOWN_SET__"
						var owner_p_for_fd: Player = match_host.get_player_by_id(unit.owner_id)
						var owner_public_cap: int = maxi(1, owner_p_for_fd.max_ap) if owner_p_for_fd != null else 3
						var inferred_cost: int = unit.known_set_cost if unit.known_set_cost >= 0 else (unit.public_set_ap_spent if unit.public_set_ap_spent >= 0 else mini(3, owner_public_cap))
						unit.base_cost = clampi(inferred_cost, 1, 10)
						unit.base_attack = 1 if unit.base_cost <= 2 else 2
						unit.base_health = 3 if unit.base_cost <= 3 else 4
						unit.max_health = unit.base_health
						unit.current_attack = unit.base_attack
						unit.current_health = unit.base_health
						unit.status_mask = 0

				var art_snapshot: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(board_unit)
				if unit.owner_id != bot_player_id and unit.is_face_down:
					unit.artifact_name = ""
					unit.artifact_attack = 0
					unit.artifact_health = 0
					unit.artifact_bonus_attacks = 0
					unit.artifact_turns = 0
				else:
					unit.artifact_name = str(art_snapshot.get("artifact_name", ""))
					unit.artifact_attack = int(art_snapshot.get("artifact_attack", 0))
					unit.artifact_health = int(art_snapshot.get("artifact_health", 0))
					unit.artifact_bonus_attacks = board_unit.equipped_artifact.bonus_attacks_per_turn if board_unit.equipped_artifact != null else 0
					unit.artifact_turns = int(art_snapshot.get("artifact_turns", 0))

				var unit_index: int = sim.units.size()
				sim.units.append(unit)
				sim.slot_occupant[flat_index] = unit_index

	for player_id in [1, 2]:
		var player_obj: Player = match_host.get_player_by_id(player_id)
		var emp_key: String = ""
		var emp_idx: int = sim.get_emperor_unit_index(player_id)
		if emp_idx >= 0:
			emp_key = sim.units[emp_idx].card_key
		elif player_obj.emperor_card_node != null:
			emp_key = player_obj.emperor_card_node.get_database_key()
		var queue_snapshot: Dictionary = status_system.get_player_curse_queue_snapshot(player_id)
		sim.player_states[player_id - 1] = make_player_state_dict(
			player_obj,
			bool(match_host.emperor_skill_used.get(player_id, false)),
			emp_key,
			queue_snapshot
		)

	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	for hand_node in bot_player.hand_cards:
		if not is_instance_valid(hand_node):
			continue
		var sim_card := SimHandCard.new()
		sim_card.node_name = str(hand_node.name)
		sim_card.card_key = hand_node.get_database_key()
		sim_card.card_type = int(hand_node.card_type_enum)
		sim_card.base_cost = hand_node.base_cost
		sim_card.effective_cost = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_node.card_data, hand_node.current_cost)
		sim_card.base_attack = hand_node.base_attack
		sim_card.base_health = hand_node.base_health
		sim_card.move_range = maxi(1, hand_node.card_data.move_range if hand_node.card_data != null else 1)
		sim_card.attack_range = maxi(1, hand_node.card_data.attack_range if hand_node.card_data != null else 1)
		sim_card.attacks_per_turn = maxi(1, hand_node.card_data.attacks_per_turn if hand_node.card_data != null else 1)
		sim_card.innate_status_mask = build_innate_status_mask(hand_node.card_data)
		if hand_node.card_data != null:
			sim_card.emperor_only = hand_node.card_data.emperor_only
			if hand_node.card_data.artifact_data != null:
				sim_card.artifact_bonus_attack = hand_node.card_data.artifact_data.bonus_attack
				sim_card.artifact_bonus_health = hand_node.card_data.artifact_data.bonus_health
				sim_card.artifact_bonus_attacks = maxi(0, hand_node.card_data.artifact_data.bonus_attacks_per_turn)
				sim_card.emperor_only = sim_card.emperor_only or (int(hand_node.card_data.artifact_data.allowed_target_type) == int(GameConstantsScript.TargetType.EMPEROR))
			elif sim_card.card_type == int(GameConstantsScript.CardType.ARTIFACT):
				sim_card.artifact_bonus_attack = hand_node.base_attack
				sim_card.artifact_bonus_health = hand_node.base_health
		if heuristic_bonuses_by_key.has(sim_card.card_key):
			sim_card.heuristic_effect_bonus = float(heuristic_bonuses_by_key[sim_card.card_key])
		sim.hand_cards.append(sim_card)

	return sim


static func compute_live_fingerprint(match_host: Node, bot_player_id: int) -> String:
	var p1: Player = match_host.get_player_by_id(1)
	var p2: Player = match_host.get_player_by_id(2)
	var bot_player: Player = p1 if bot_player_id == 1 else p2
	var status_system: StatusSystem = match_host.effect_manager.status_system
	var unit_tokens: Array[String] = []
	var board_slots: Array = match_host.game_board.board_slots
	for col_array in board_slots:
		for slot_node in col_array:
			if not is_instance_valid(slot_node) or not slot_node.is_occupied or not is_instance_valid(slot_node.card_in_slot):
				continue
			var unit := slot_node.card_in_slot as BaseCard
			if unit == null or unit.current_health <= 0:
				continue
			var art_snap: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(unit)
			var can_mv: int = 1 if status_system.can_unit_move(unit) else 0
			var can_atk: int = 1 if status_system.can_unit_attack(unit) else 0
			var is_enemy_fd: bool = unit.is_face_down and unit.get_owner_player_id() != bot_player_id
			var fp_key: String = "__FD__" if is_enemy_fd else unit.get_database_key()
			var fp_atk: int = 0 if is_enemy_fd else unit.current_attack
			var fp_hp: int = 0 if is_enemy_fd else unit.current_health
			var fp_art: String = "" if is_enemy_fd else str(art_snap.get("artifact_name", ""))
			var fp_art_hp: int = 0 if is_enemy_fd else int(art_snap.get("artifact_health", 0))
			unit_tokens.append("%s:%d:%s:%d:%d:%d:%s:%d:%d:%d" % [
				str(slot_node.data.slot_name),
				unit.get_owner_player_id(),
				fp_key,
				1 if unit.is_face_down else 0,
				fp_atk,
				fp_hp,
				fp_art,
				fp_art_hp,
				can_mv,
				can_atk,
			])
	unit_tokens.sort()
	return "%d|%d|%d|%d|%d|%s" % [
		bot_player_id,
		int(match_host.game_round),
		p1.current_ap,
		p2.current_ap,
		bot_player.hand_cards.size(),
		";".join(unit_tokens),
	]


func compute_state_fingerprint() -> String:
	var p1_state: Dictionary = player_states[0]
	var p2_state: Dictionary = player_states[1]
	var bot_state: Dictionary = player_states[planning_player_id - 1]
	var unit_tokens: Array[String] = []
	for unit in units:
		if not unit.alive or unit.current_health <= 0 or unit.slot_index < 0:
			continue
		var sname: String = str(slot_names[unit.slot_index]) if unit.slot_index < slot_names.size() else ""
		var can_mv: int = 1 if can_sim_unit_move(unit) else 0
		var can_atk: int = 1 if can_sim_unit_attack_flag(unit) else 0
		var is_enemy_fd_sim: bool = unit.is_face_down and unit.owner_id != planning_player_id
		var fp_key_sim: String = "__FD__" if is_enemy_fd_sim else unit.card_key
		var fp_atk_sim: int = 0 if is_enemy_fd_sim else unit.current_attack
		var fp_hp_sim: int = 0 if is_enemy_fd_sim else unit.current_health
		var fp_art_sim: String = "" if is_enemy_fd_sim else unit.artifact_name
		var fp_art_hp_sim: int = 0 if is_enemy_fd_sim else unit.artifact_health
		unit_tokens.append("%s:%d:%s:%d:%d:%d:%s:%d:%d:%d" % [
			sname,
			unit.owner_id,
			fp_key_sim,
			1 if unit.is_face_down else 0,
			fp_atk_sim,
			fp_hp_sim,
			fp_art_sim,
			fp_art_hp_sim,
			can_mv,
			can_atk,
		])
	unit_tokens.sort()
	return "%d|%d|%d|%d|%d|%s" % [
		planning_player_id,
		game_round,
		int(p1_state["current_ap"]),
		int(p2_state["current_ap"]),
		int(bot_state["hand_count"]),
		";".join(unit_tokens),
	]


func compute_transposition_key() -> String:
	var p_state: Dictionary = player_states[active_player_id - 1]
	var unused_keys: Array[String] = []
	for hand_card in hand_cards:
		if not hand_card.used:
			unused_keys.append(hand_card.card_key)
	unused_keys.sort()
	var unit_tokens: Array[String] = []
	for unit in units:
		if not unit.alive or unit.current_health <= 0 or unit.slot_index < 0:
			continue
		unit_tokens.append("%d:%d:%s:%d:%d:%d:%d:%s:%d:%d:%d" % [
			unit.slot_index,
			unit.owner_id,
			unit.card_key,
			1 if unit.is_face_down else 0,
			unit.current_attack,
			unit.current_health,
			unit.status_mask,
			unit.artifact_name,
			unit.artifact_health,
			1 if unit.can_move else 0,
			1 if unit.can_attack else 0,
		])
	unit_tokens.sort()
	return "%d|%d|%d|%d|%s|%s" % [
		int(p_state["current_ap"]),
		1 if bool(p_state["emperor_skill_used"]) else 0,
		int(p_state["virtual_cards_drawn"]),
		int(p_state["deck_count"]),
		",".join(unused_keys),
		";".join(unit_tokens),
	]


func clone_state() -> RefCounted:
	var copy = (get_script() as GDScript).new()
	copy.grid_cols = grid_cols
	copy.grid_rows = grid_rows
	copy.slot_names = slot_names
	copy.slot_index_by_name = slot_index_by_name
	copy.slot_occupant = slot_occupant.duplicate()
	copy.planning_player_id = planning_player_id
	copy.active_player_id = active_player_id
	copy.game_round = game_round
	copy.synthetic_unit_counter = synthetic_unit_counter
	copy.effect_chain_depth = 0
	copy.bonus_value_accum = bonus_value_accum
	copy.faceup_heroes_played_this_turn = faceup_heroes_played_this_turn
	copy.cursed_by_skill_this_turn = cursed_by_skill_this_turn.duplicate()

	copy.units.resize(units.size())
	for idx in range(units.size()):
		copy.units[idx] = units[idx].clone_unit()

	copy.hand_cards.resize(hand_cards.size())
	for idx in range(hand_cards.size()):
		copy.hand_cards[idx] = hand_cards[idx].clone_hand_card()

	for p_idx in range(2):
		var src_dict: Dictionary = player_states[p_idx]
		var dst_dict := src_dict.duplicate()
		dst_dict["curse_queue_order"] = (src_dict["curse_queue_order"] as PackedInt32Array).duplicate()
		copy.player_states[p_idx] = dst_dict
	return copy


func get_player_dict(player_id: int) -> Dictionary:
	return player_states[player_id - 1]


func get_enemy_id(player_id: int) -> int:
	return 2 if player_id == 1 else 1


func get_slot_index_by_name(slot_name: StringName) -> int:
	if slot_index_by_name.has(slot_name):
		return int(slot_index_by_name[slot_name])
	return -1


func compute_grid_distance(slot_a: int, slot_b: int) -> int:
	if slot_a < 0 or slot_b < 0 or grid_rows <= 0:
		return 99
	@warning_ignore("integer_division")
	var col_a: int = slot_a / grid_rows
	var row_a: int = slot_a % grid_rows
	@warning_ignore("integer_division")
	var col_b: int = slot_b / grid_rows
	var row_b: int = slot_b % grid_rows
	return absi(col_a - col_b) + absi(row_a - row_b)


func get_orthogonal_neighbors(slot_index: int) -> PackedInt32Array:
	var neighbors := PackedInt32Array()
	if slot_index < 0 or grid_rows <= 0:
		return neighbors
	@warning_ignore("integer_division")
	var col: int = slot_index / grid_rows
	var row: int = slot_index % grid_rows
	if col > 0:
		neighbors.append((col - 1) * grid_rows + row)
	if col < grid_cols - 1:
		neighbors.append((col + 1) * grid_rows + row)
	if row > 0:
		neighbors.append(col * grid_rows + (row - 1))
	if row < grid_rows - 1:
		neighbors.append(col * grid_rows + (row + 1))
	return neighbors


func is_inner_ring_slot(slot_index: int) -> bool:
	if slot_index < 0 or grid_cols <= 2 or grid_rows <= 2:
		return false
	@warning_ignore("integer_division")
	var col: int = slot_index / grid_rows
	var row: int = slot_index % grid_rows
	return col > 0 and col < grid_cols - 1 and row > 0 and row < grid_rows - 1


func is_corner_slot(slot_index: int) -> bool:
	if slot_index < 0 or grid_cols <= 1 or grid_rows <= 1:
		return false
	@warning_ignore("integer_division")
	var col: int = slot_index / grid_rows
	var row: int = slot_index % grid_rows
	return (col == 0 or col == grid_cols - 1) and (row == 0 or row == grid_rows - 1)


func is_edge_slot(slot_index: int) -> bool:
	if slot_index < 0 or grid_cols <= 1 or grid_rows <= 1:
		return false
	@warning_ignore("integer_division")
	var col: int = slot_index / grid_rows
	var row: int = slot_index % grid_rows
	return col == 0 or col == grid_cols - 1 or row == 0 or row == grid_rows - 1


func get_emperor_unit_index(owner_id: int) -> int:
	for idx in range(units.size()):
		var unit: SimUnit = units[idx]
		if unit.alive and unit.current_health > 0 and unit.is_emperor and unit.owner_id == owner_id:
			return idx
	return -1


func get_emperor_hp(owner_id: int) -> int:
	var emp_idx: int = get_emperor_unit_index(owner_id)
	if emp_idx < 0:
		return 0
	return units[emp_idx].current_health


func has_living_unit_key(owner_id: int, target_key: String) -> bool:
	for unit in units:
		if unit.alive and unit.current_health > 0 and unit.owner_id == owner_id and not unit.is_face_down and unit.card_key == target_key:
			return true
	return false


func is_spell_casting_locked() -> bool:
	for unit in units:
		if unit.alive and unit.current_health > 0 and not unit.is_face_down and not unit.has_status_bit(STATUS_SILENCED) and unit.card_key == "Dera Buranka":
			return true
	return false


func is_face_down_hero_locked() -> bool:
	for unit in units:
		if unit.alive and unit.current_health > 0 and not unit.is_face_down and not unit.has_status_bit(STATUS_SILENCED) and unit.card_key == "Agas":
			return true
	return false


func trigger_citipati_both_draw(excluded_unit_index: int = -1) -> void:
	for idx in range(units.size()):
		if idx == excluded_unit_index:
			continue
		var watcher: SimUnit = units[idx]
		if watcher.alive and watcher.current_health > 0 and not watcher.is_face_down and not watcher.has_status_bit(STATUS_SILENCED) and watcher.card_key == "Citipati":
			for player_idx in range(2):
				var p_dict: Dictionary = player_states[player_idx]
				if int(p_dict["deck_count"]) > 0:
					p_dict["deck_count"] = maxi(0, int(p_dict["deck_count"]) - 1)
					p_dict["hand_count"] = int(p_dict["hand_count"]) + 1
					p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + 1


func find_living_unit_index_by_name(target_node_name: String) -> int:
	for idx in range(units.size()):
		var unit: SimUnit = units[idx]
		if unit.alive and unit.current_health > 0 and unit.node_name == target_node_name:
			return idx
	return -1


func find_first_empty_slot(owner_id: int) -> int:
	var deploy_slots: PackedInt32Array = get_valid_deploy_slots(owner_id)
	if not deploy_slots.is_empty():
		return deploy_slots[0]
	for idx in range(slot_occupant.size()):
		if slot_occupant[idx] == -1:
			return idx
	return -1


func get_effective_attack_damage(unit: SimUnit) -> int:
	if unit == null or not unit.alive:
		return 0
	if unit.has_status_bit(STATUS_CRIPPLED):
		return 0
	var base_damage: int = maxi(0, unit.current_attack)
	if unit.artifact_name == "Vajra":
		base_damage += 2
	return base_damage


func can_sim_unit_move(unit: SimUnit) -> bool:
	if not unit.alive or not unit.can_move:
		return false
	if unit.has_status_bit(STATUS_GROUNDED) or unit.has_status_bit(STATUS_PARALYZED) or unit.has_status_bit(STATUS_SLUMBER) or unit.has_status_bit(STATUS_CANNOT_MOVE):
		return false
	return true


func can_sim_unit_attack_flag(unit: SimUnit) -> bool:
	if not unit.alive or unit.is_face_down or not unit.can_attack or unit.attacks_remaining <= 0:
		return false
	if unit.has_status_bit(STATUS_BLIND) or unit.has_status_bit(STATUS_PARALYZED) or unit.has_status_bit(STATUS_SLUMBER) or unit.has_status_bit(STATUS_CANNOT_ATTACK):
		return false
	return true


func can_sim_unit_flip(unit: SimUnit) -> bool:
	if not unit.alive or not unit.is_face_down or not unit.can_flip:
		return false
	if unit.has_status_bit(STATUS_SEALED):
		return false
	return true


func is_attack_targetable(attacker: SimUnit, defender: SimUnit) -> bool:
	if not defender.alive or defender.current_health <= 0 or defender.slot_index < 0:
		return false
	if defender.owner_id == attacker.owner_id:
		return false
	if defender.is_face_down:
		return true
	if defender.has_status_bit(STATUS_INVIS) and not attacker.has_status_bit(STATUS_IGNORE_INVIS):
		return false
	return true


func can_unit_retaliate(attacker: SimUnit, defender: SimUnit) -> bool:
	if not defender.alive or defender.current_health <= 0:
		return false
	if defender.has_status_bit(STATUS_INVIS) or defender.has_status_bit(STATUS_PARALYZED) or defender.has_status_bit(STATUS_SLUMBER) or defender.has_status_bit(STATUS_CRIPPLED):
		return false
	if attacker.has_status_bit(STATUS_IGNORE_RETAL) or attacker.artifact_name == "Jade Sphere":
		return false
	if not defender.can_retaliate:
		return false
	var dist: int = compute_grid_distance(attacker.slot_index, defender.slot_index)
	return dist <= defender.attack_range


func get_valid_deploy_slots(owner_id: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var emp_idx: int = get_emperor_unit_index(owner_id)
	var emp_slot: int = units[emp_idx].slot_index if emp_idx >= 0 else -1
	for slot_idx in range(slot_occupant.size()):
		if slot_occupant[slot_idx] != -1:
			continue
		var valid: bool = false
		if emp_slot >= 0 and compute_grid_distance(slot_idx, emp_slot) <= 2:
			valid = true
		if not valid:
			var neighbors: PackedInt32Array = get_orthogonal_neighbors(slot_idx)
			for neighbor_slot in neighbors:
				var occ_idx: int = slot_occupant[neighbor_slot]
				if occ_idx >= 0:
					var neighbor_unit: SimUnit = units[occ_idx]
					if neighbor_unit.alive and neighbor_unit.owner_id == owner_id and not neighbor_unit.is_face_down and neighbor_unit.card_type == int(GameConstantsScript.CardType.HERO):
						valid = true
						break
		if valid:
			result.append(slot_idx)
	return result


func get_reachable_move_slots(unit_index: int) -> PackedInt32Array:
	var reachable := PackedInt32Array()
	if unit_index < 0 or unit_index >= units.size():
		return reachable
	var unit: SimUnit = units[unit_index]
	if not can_sim_unit_move(unit) or unit.slot_index < 0:
		return reachable
	var max_steps: int = 1 if unit.is_emperor else maxi(0, unit.move_range)
	if max_steps <= 0:
		return reachable

	var visited: Dictionary = {unit.slot_index: 0}
	var queue: Array[int] = [unit.slot_index]
	var head: int = 0
	while head < queue.size():
		var curr_slot: int = queue[head]
		head += 1
		var curr_dist: int = int(visited[curr_slot])
		if curr_dist >= max_steps:
			continue
		var neighbors: PackedInt32Array = get_orthogonal_neighbors(curr_slot)
		for next_slot in neighbors:
			if visited.has(next_slot):
				continue
			var occ_idx: int = slot_occupant[next_slot]
			if occ_idx == -1:
				visited[next_slot] = curr_dist + 1
				queue.append(next_slot)
				reachable.append(next_slot)
			elif curr_dist == 0:
				var other_unit: SimUnit = units[occ_idx]
				if other_unit.alive and other_unit.owner_id == unit.owner_id and can_sim_unit_move(other_unit):
					if unit.card_type == int(GameConstantsScript.CardType.HERO) or unit.is_emperor:
						if other_unit.card_type == int(GameConstantsScript.CardType.HERO) or other_unit.is_emperor:
							visited[next_slot] = 1
							reachable.append(next_slot)
	return reachable


func can_unit_attack_target(attacker_index: int, defender_index: int) -> bool:
	if attacker_index < 0 or defender_index < 0 or attacker_index >= units.size() or defender_index >= units.size():
		return false
	var attacker: SimUnit = units[attacker_index]
	var defender: SimUnit = units[defender_index]
	if not can_sim_unit_attack_flag(attacker) or get_effective_attack_damage(attacker) <= 0:
		return false
	if not is_attack_targetable(attacker, defender):
		return false
	var dist: int = compute_grid_distance(attacker.slot_index, defender.slot_index)
	if dist <= 0 or dist > attacker.attack_range:
		return false
	if not attacker.has_status_bit(STATUS_IGNORE_TAUNT) and not (not defender.is_face_down and defender.has_status_bit(STATUS_TAUNT)):
		for other in units:
			if other.alive and other.current_health > 0 and other.owner_id == defender.owner_id and not other.is_face_down and other.has_status_bit(STATUS_TAUNT):
				if compute_grid_distance(attacker.slot_index, other.slot_index) <= attacker.attack_range:
					return false
	return true


func peek_curse_queue(player_id: int) -> int:
	var p_dict: Dictionary = player_states[player_id - 1]
	var order: PackedInt32Array = p_dict["curse_queue_order"]
	if order.is_empty():
		return STATUS_BLIND
	var idx: int = posmod(int(p_dict["curse_queue_index"]), order.size())
	return int(order[idx])


func advance_curse_queue(player_id: int, steps: int = 1) -> int:
	var p_dict: Dictionary = player_states[player_id - 1]
	var order: PackedInt32Array = p_dict["curse_queue_order"]
	if order.is_empty():
		return STATUS_BLIND
	p_dict["curse_queue_index"] = posmod(int(p_dict["curse_queue_index"]) + steps, order.size())
	return int(order[int(p_dict["curse_queue_index"])])


func spawn_synthetic_unit(
	card_key: String,
	owner_id: int,
	slot_index: int,
	attack_val: int,
	health_val: int,
	status_mask_val: int = 0,
	is_face_down_val: bool = false,
	card_type_val: int = 1,
	base_cost_val: int = 1,
	move_range_val: int = 1,
	attack_range_val: int = 1
) -> int:
	if slot_index < 0 or slot_index >= slot_occupant.size() or slot_occupant[slot_index] != -1:
		return -1
	synthetic_unit_counter += 1
	var unit := SimUnit.new()
	unit.node_name = "SIM_%d_%s_%d" % [owner_id, card_key.replace(" ", "_"), synthetic_unit_counter]
	unit.card_key = card_key
	unit.owner_id = owner_id
	unit.card_type = card_type_val
	unit.is_face_down = is_face_down_val
	unit.slot_index = slot_index
	unit.base_cost = base_cost_val
	unit.base_attack = attack_val
	unit.base_health = health_val
	unit.max_health = health_val
	unit.current_attack = attack_val
	unit.current_health = health_val
	if card_type_val == int(GameConstantsScript.CardType.HERO) and not is_face_down_val and has_living_unit_key(owner_id, "Soul Chariot"):
		unit.current_attack += 1
		unit.current_health += 1
		unit.max_health += 1
	unit.move_range = move_range_val
	unit.attack_range = attack_range_val
	unit.status_mask = status_mask_val
	unit.attacks_remaining = 0
	var unit_index: int = units.size()
	units.append(unit)
	slot_occupant[slot_index] = unit_index
	return unit_index


func apply_status_to_unit(unit_index: int, status_type: int, is_temporary: bool = false) -> bool:
	if unit_index < 0 or unit_index >= units.size() or effect_chain_depth > MAX_EFFECT_CHAIN_DEPTH:
		return false
	var unit: SimUnit = units[unit_index]
	if not unit.alive or unit.current_health <= 0:
		return false
	var is_curse: bool = (status_type >= 1 and status_type <= 4)
	var is_debuff: bool = is_curse or status_type in [STATUS_SILENCED, STATUS_CRIPPLED, STATUS_SEALED, STATUS_CANNOT_MOVE]
	if is_curse and unit.has_status_bit(STATUS_CURSE_IMMUNE):
		return false
	if is_debuff and unit.has_status_bit(STATUS_NEG_IMMUNE):
		return false
	if status_type == STATUS_SILENCED:
		unit.status_mask = 0
		unit.temp_status_mask = 0
		unit.move_range = 1
		unit.attack_range = 1
		unit.can_retaliate = true
	unit.add_status_bit(status_type, is_temporary)

	if is_curse and not unit.is_face_down:
		effect_chain_depth += 1
		if unit.card_key == "Satan":
			var empty_slot: int = find_first_empty_slot(unit.owner_id)
			if empty_slot >= 0:
				var demon_idx: int = spawn_synthetic_unit("Demon", unit.owner_id, empty_slot, 6, 6, 0, false, int(GameConstantsScript.CardType.HERO), 5, 1, 1)
				if demon_idx >= 0:
					units[demon_idx].add_status_bit(status_type, is_temporary)
		elif unit.card_key == "Dumuzid":
			unit.current_attack += 2
			unit.current_health += 2
			unit.max_health += 2
		elif unit.card_key == "Ashmodai":
			bonus_value_accum += 2.0
		elif unit.card_key == "Sion":
			heal_unit(get_emperor_unit_index(unit.owner_id), 2)
		elif unit.card_key == "Nisroch":
			player_states[unit.owner_id - 1]["virtual_cards_drawn"] = int(player_states[unit.owner_id - 1]["virtual_cards_drawn"]) + 1
		effect_chain_depth -= 1
	return true


func heal_unit(unit_index: int, amount: int) -> int:
	if unit_index < 0 or unit_index >= units.size() or amount <= 0:
		return 0
	var unit: SimUnit = units[unit_index]
	if not unit.alive or unit.current_health <= 0:
		return 0
	var missing: int = maxi(0, unit.max_health - unit.current_health)
	var actual: int = mini(missing, amount)
	unit.current_health += actual
	return actual


func equip_artifact_on_unit(unit_index: int, artifact_name: String, bonus_atk: int, bonus_hp: int, innate_mask: int = 0, bonus_attacks: int = 0) -> void:
	if unit_index < 0 or unit_index >= units.size():
		return
	var unit: SimUnit = units[unit_index]
	if not unit.alive:
		return
	var prev_bonus_attacks: int = maxi(0, unit.artifact_bonus_attacks)
	var is_same_artifact: bool = (unit.artifact_name == artifact_name and not artifact_name.is_empty())
	unit.artifact_name = artifact_name
	unit.artifact_attack = bonus_atk
	unit.artifact_health = bonus_hp
	if artifact_name == "Tengu Feathers":
		unit.artifact_bonus_attacks = maxi(1, bonus_attacks)
	else:
		unit.artifact_bonus_attacks = maxi(0, bonus_attacks)
	unit.artifact_turns = mini(6, maxi(0, unit.artifact_turns) + 3) if is_same_artifact else 3
	if artifact_name == "Jade Sphere":
		unit.add_status_bit(STATUS_IGNORE_RETAL, false)
	elif artifact_name == "Mystical Bell" or artifact_name == "Kaumodaki" or artifact_name == "Insane Contract":
		unit.current_attack += bonus_atk
		if artifact_name == "Insane Contract":
			unit.temp_attack_bonus += bonus_atk
	elif artifact_name == "Prickly Robe":
		unit.current_attack += bonus_atk
	elif bonus_atk > 0 and artifact_name != "Vajra":
		unit.current_attack += bonus_atk
	if innate_mask != 0:
		unit.status_mask |= innate_mask
	var added_attacks: int = maxi(0, unit.artifact_bonus_attacks - prev_bonus_attacks)
	if added_attacks > 0 and unit.can_attack:
		unit.attacks_remaining += added_attacks


func apply_damage_to_unit(
	target_index: int,
	amount: int,
	source_index: int = -1,
	is_combat: bool = false,
	ignores_shield: bool = false
) -> Dictionary:
	var result := {"hp_dealt": 0, "absorbed": 0, "died": false, "shield_popped": false}
	if target_index < 0 or target_index >= units.size() or amount <= 0 or effect_chain_depth > MAX_EFFECT_CHAIN_DEPTH:
		return result
	var target: SimUnit = units[target_index]
	if not target.alive or target.current_health <= 0:
		return result

	var source_unit: SimUnit = units[source_index] if (source_index >= 0 and source_index < units.size()) else null
	if is_unit_immune_to_damage(target, source_unit, is_combat):
		return result

	# Preta redirects damage taken by allied Emperor to itself
	if target.is_emperor and not target.is_face_down:
		for idx in range(units.size()):
			var candidate: SimUnit = units[idx]
			if candidate.alive and candidate.current_health > 0 and candidate.owner_id == target.owner_id and not candidate.is_face_down and candidate.card_key == "Preta":
				effect_chain_depth += 1
				var redir_res := apply_damage_to_unit(idx, amount, source_index, false, ignores_shield)
				effect_chain_depth -= 1
				return redir_res

	var source_ignores_shield: bool = ignores_shield or (source_index >= 0 and source_index < units.size() and units[source_index].has_status_bit(STATUS_IGNORE_SHIELD))
	if not target.is_face_down and target.has_status_bit(STATUS_SHIELD) and not source_ignores_shield:
		target.clear_status_bit(STATUS_SHIELD)
		result["shield_popped"] = true
		return result

	var remaining: int = amount
	if target.artifact_health > 0:
		var absorbed: int = mini(target.artifact_health, remaining)
		target.artifact_health -= absorbed
		remaining -= absorbed
		result["absorbed"] = absorbed
		if target.artifact_health <= 0 and target.artifact_name == "Prickly Robe":
			# Keep artifact_name cleared after break; still trigger damage check below before clearing if > 0
			pass

	var hp_dealt: int = 0
	if remaining > 0:
		hp_dealt = remaining
		target.current_health -= remaining
		# Indrajit prevents allied Emperor from dropping below 1 HP
		if target.is_emperor and target.current_health <= 0 and has_living_unit_key(target.owner_id, "Indrajit"):
			target.current_health = 1
		result["hp_dealt"] = hp_dealt

	var total_hit: int = int(result["hp_dealt"]) + int(result["absorbed"])
	if total_hit > 0 and not target.is_face_down and target.has_status_bit(STATUS_SLUMBER):
		target.clear_status_bit(STATUS_SLUMBER)

	var was_prickly_robe: bool = target.artifact_name == "Prickly Robe"
	if target.artifact_name != "" and target.artifact_health <= 0:
		if target.artifact_name == "Prickly Robe":
			target.current_attack = maxi(0, target.current_attack - target.artifact_attack)
		target.artifact_name = ""
		target.artifact_attack = 0

	if target.current_health <= 0:
		result["died"] = true
		destroy_unit(target_index, true)
		if source_index >= 0 and source_index < units.size() and source_index != target_index:
			var tear_src: SimUnit = units[source_index]
			if tear_src.alive and not tear_src.is_face_down and not tear_src.is_emperor and tear_src.card_type == int(GameConstantsScript.CardType.HERO) and tear_src.artifact_name == "Tear":
				var tear_enemy_emp: int = get_emperor_unit_index(get_enemy_id(tear_src.owner_id))
				if tear_enemy_emp >= 0 and effect_chain_depth < 12:
					effect_chain_depth += 1
					apply_damage_to_unit(tear_enemy_emp, 2, source_index, false, false)
					effect_chain_depth -= 1
		return result

	if total_hit > 0:
		effect_chain_depth += 1
		# Prickly Robe triggers on ally turn when damaged (ping or combat)
		if was_prickly_robe and target.owner_id == active_player_id:
			var enemy_emp_idx: int = get_emperor_unit_index(get_enemy_id(target.owner_id))
			if enemy_emp_idx >= 0:
				apply_damage_to_unit(enemy_emp_idx, 2, target_index, false, false)
		# Alaksmi: when damaged, deals 1 damage to allied Emperor
		if not target.is_face_down and target.card_key == "Alaksmi":
			var ally_emp_idx: int = get_emperor_unit_index(target.owner_id)
			if ally_emp_idx >= 0:
				apply_damage_to_unit(ally_emp_idx, 1, target_index, false, false)
		# Kubera: when another allied face-up hero is damaged during ally turn, heal 1 HP
		if not target.is_face_down and not target.is_emperor and target.card_type == int(GameConstantsScript.CardType.HERO) and target.owner_id == active_player_id:
			for ally in units:
				if ally.alive and ally.current_health > 0 and ally.owner_id == target.owner_id and not ally.is_face_down and ally.card_key == "Kubera" and ally != target:
					heal_unit(target_index, 1)
					break
		# Injured passives: Hariti (+1 ATK & Taunt when injured), Alambusa (+2 ATK when injured), Andhaka (+1 ATK per HP lost)
		if not target.is_face_down and target.alive and target.current_health < target.max_health:
			if target.card_key == "Hariti" and not target.injured_passive_triggered:
				target.injured_passive_triggered = true
				target.current_attack += 1
				target.add_status_bit(STATUS_TAUNT, false)
			elif target.card_key == "Alambusa" and not target.injured_passive_triggered:
				target.injured_passive_triggered = true
				target.current_attack += 2
		if not target.is_face_down and target.alive and target.card_key == "Andhaka" and hp_dealt > 0:
			target.current_attack += hp_dealt
		effect_chain_depth -= 1

	return result


func destroy_unit(target_index: int, trigger_deathrattles: bool = true, is_effect_destroy: bool = false) -> void:
	if target_index < 0 or target_index >= units.size():
		return
	var target: SimUnit = units[target_index]
	if not target.alive:
		return
	if is_effect_destroy and is_unit_immune_to_destroy(target):
		return
	target.alive = false
	target.current_health = 0
	if target.slot_index >= 0 and target.slot_index < slot_occupant.size() and slot_occupant[target.slot_index] == target_index:
		slot_occupant[target.slot_index] = -1
	var died_key: String = target.card_key
	var died_owner: int = target.owner_id
	var died_was_face_down: bool = target.is_face_down
	var died_is_emperor: bool = target.is_emperor
	target.slot_index = -1

	if died_is_emperor or not trigger_deathrattles or effect_chain_depth > MAX_EFFECT_CHAIN_DEPTH:
		return

	effect_chain_depth += 1
	# Jarri: whenever another unit dies, deal 1 dmg to all other face-up heroes
	for idx in range(units.size()):
		var watcher: SimUnit = units[idx]
		if watcher.alive and watcher.current_health > 0 and not watcher.is_face_down and watcher.card_key == "Jarri":
			for victim_idx in range(units.size()):
				if victim_idx == idx:
					continue
				var victim: SimUnit = units[victim_idx]
				if victim.alive and victim.current_health > 0 and not victim.is_face_down and victim.card_type == int(GameConstantsScript.CardType.HERO):
					apply_damage_to_unit(victim_idx, 1, idx, false, false)

	# Camazotz: Deathrattle give all other allied face-up heroes -1 ATK
	if died_key == "Camazotz" and not died_was_face_down:
		for ally in units:
			if ally.alive and ally.current_health > 0 and ally.owner_id == died_owner and not ally.is_face_down and ally.card_type == int(GameConstantsScript.CardType.HERO):
				ally.current_attack = maxi(0, ally.current_attack - 1)

	# Inguma: Deathrattle draw 1 card
	if died_key == "Inguma" and not died_was_face_down:
		var owner_dict: Dictionary = player_states[died_owner - 1]
		if int(owner_dict["deck_count"]) > 0:
			owner_dict["deck_count"] = maxi(0, int(owner_dict["deck_count"]) - 1)
			owner_dict["hand_count"] = int(owner_dict["hand_count"]) + 1
			owner_dict["virtual_cards_drawn"] = int(owner_dict["virtual_cards_drawn"]) + 1

	# Sabina: Deathrattle add a copy of Sabina to both players' decks
	if died_key == "Sabina" and not died_was_face_down:
		player_states[0]["deck_count"] = int(player_states[0]["deck_count"]) + 1
		player_states[1]["deck_count"] = int(player_states[1]["deck_count"]) + 1

	# Futakuchi-onna: Deathrattle deal 2 damage to the enemy emperor
	if died_key == "Futakuchi-onna" and not died_was_face_down:
		var futakuchi_enemy_emp_idx: int = get_emperor_unit_index(get_enemy_id(died_owner))
		if futakuchi_enemy_emp_idx >= 0:
			apply_damage_to_unit(futakuchi_enemy_emp_idx, 2, target_index, false, false)

	# Loco: Deathrattle restore 4 HP to the allied emperor
	if died_key == "Loco" and not died_was_face_down:
		var loco_ally_emp_idx: int = get_emperor_unit_index(died_owner)
		if loco_ally_emp_idx >= 0:
			heal_unit(loco_ally_emp_idx, 4)

	# Kunda: Deathrattle restore 5 HP to the enemy emperor
	if died_key == "Kunda" and not died_was_face_down:
		var kunda_enemy_emp_idx: int = get_emperor_unit_index(get_enemy_id(died_owner))
		if kunda_enemy_emp_idx >= 0:
			heal_unit(kunda_enemy_emp_idx, 5)

	# Kiyohime: whenever an allied face-up Yo Kotsu dies, deal 1 damage to a face-up enemy unit
	if died_key == "Yo Kotsu" and not died_was_face_down:
		var kiyo_enemy_id: int = get_enemy_id(died_owner)
		for kiyo_idx in range(units.size()):
			var kiyo: SimUnit = units[kiyo_idx]
			if kiyo.alive and kiyo.current_health > 0 and kiyo.owner_id == died_owner and not kiyo.is_face_down and kiyo.card_key == "Kiyohime":
				var best_ping_idx: int = -1
				var best_ping_hp: int = 999
				for e_idx in range(units.size()):
					var eu: SimUnit = units[e_idx]
					if eu.alive and eu.current_health > 0 and eu.owner_id == kiyo_enemy_id and not eu.is_face_down:
						if eu.current_health < best_ping_hp:
							best_ping_hp = eu.current_health
							best_ping_idx = e_idx
				if best_ping_idx >= 0:
					apply_damage_to_unit(best_ping_idx, 1, kiyo_idx, false, false)

	# Citipati: Whenever any Set card is flipped or destroyed, both players draw a card
	if died_was_face_down:
		trigger_citipati_both_draw(target_index)

	effect_chain_depth -= 1


func reset_unit_to_face_down(target_index: int) -> void:
	if target_index < 0 or target_index >= units.size():
		return
	var target: SimUnit = units[target_index]
	if not target.alive or target.is_emperor:
		return
	if not target.is_face_down and not target.card_key.is_empty() and target.card_key != "__UNKNOWN_SET__":
		target.observed_known_card_key = target.card_key
	target.known_set_cost = target.base_cost
	target.is_face_down = true
	target.current_attack = target.base_attack
	target.current_health = target.base_health
	target.max_health = target.base_health
	target.temp_attack_bonus = 0
	target.artifact_name = ""
	target.artifact_attack = 0
	target.artifact_health = 0
	target.artifact_turns = 0
	target.status_mask &= CURSE_MASK
	target.temp_status_mask = 0


func transform_unit_to_frog(target_index: int) -> void:
	if target_index < 0 or target_index >= units.size():
		return
	var target: SimUnit = units[target_index]
	if not target.alive or target.is_emperor:
		return
	target.card_key = "Frog"
	target.is_face_down = false
	target.base_cost = 1
	target.base_attack = 1
	target.base_health = 1
	target.max_health = 1
	target.current_attack = 1
	target.current_health = 1
	target.temp_attack_bonus = 0
	target.move_range = 1
	target.attack_range = 1
	target.status_mask = 0
	target.temp_status_mask = 0
	target.artifact_name = ""
	target.artifact_attack = 0
	target.artifact_health = 0


func consume_unit_all_actions(unit: SimUnit) -> void:
	unit.can_move = false
	unit.can_attack = false
	unit.can_flip = false
	unit.attacks_remaining = 0


func find_hand_card_index(card_name: String, card_key: String) -> int:
	for idx in range(hand_cards.size()):
		var card: SimHandCard = hand_cards[idx]
		if not card.used and (card.node_name == card_name or (card_name.is_empty() and card.card_key == card_key)):
			return idx
	for idx in range(hand_cards.size()):
		var card: SimHandCard = hand_cards[idx]
		if not card.used and card.card_key == card_key:
			return idx
	return -1


func apply_action(action: Dictionary, acting_player_id: int) -> bool:
	active_player_id = acting_player_id
	var action_type: String = str(action.get("type", "end_turn"))
	if action_type == "end_turn":
		return true

	match action_type:
		"attack":
			var atk_idx: int = find_living_unit_index_by_name(str(action.get("attacker_name", "")))
			var def_idx: int = find_living_unit_index_by_name(str(action.get("defender_name", "")))
			if atk_idx < 0 or def_idx < 0:
				return false
			if not can_unit_attack_target(atk_idx, def_idx):
				return false
			return apply_combat_attack(atk_idx, def_idx, acting_player_id)

		"move":
			var unit_idx: int = find_living_unit_index_by_name(str(action.get("card_name", "")))
			var dest_slot: int = get_slot_index_by_name(StringName(str(action.get("slot_name", ""))))
			if unit_idx < 0 or dest_slot < 0:
				return false
			var unit: SimUnit = units[unit_idx]
			if unit.owner_id != acting_player_id or not can_sim_unit_move(unit):
				return false
			var src_slot: int = unit.slot_index
			if src_slot == dest_slot:
				return false
			var occ_idx: int = slot_occupant[dest_slot]
			if occ_idx == -1:
				slot_occupant[src_slot] = -1
				slot_occupant[dest_slot] = unit_idx
				unit.slot_index = dest_slot
				unit.can_move = false
			else:
				var ally: SimUnit = units[occ_idx]
				if ally.owner_id != acting_player_id or not can_sim_unit_move(ally):
					return false
				slot_occupant[src_slot] = occ_idx
				slot_occupant[dest_slot] = unit_idx
				unit.slot_index = dest_slot
				ally.slot_index = src_slot
				unit.can_move = false
				ally.can_move = false
			if unit.alive and not unit.is_face_down and unit.card_key == "Cain":
				var cain_enemy_id: int = get_enemy_id(acting_player_id)
				for c_idx in range(units.size()):
					var c_u: SimUnit = units[c_idx]
					if c_u.alive and c_u.current_health > 0 and c_u.owner_id == cain_enemy_id and not c_u.is_face_down:
						apply_damage_to_unit(c_idx, 1, unit_idx, false, false)
			return true

		"flip":
			var p_dict: Dictionary = player_states[acting_player_id - 1]
			if int(p_dict["current_ap"]) < 1:
				return false
			var flip_idx: int = find_living_unit_index_by_name(str(action.get("card_name", "")))
			if flip_idx < 0:
				return false
			var flip_unit: SimUnit = units[flip_idx]
			if flip_unit.owner_id != acting_player_id or not can_sim_unit_flip(flip_unit):
				return false
			p_dict["current_ap"] = int(p_dict["current_ap"]) - 1
			flip_unit.is_face_down = false
			flip_unit.can_flip = false
			var first_flip: bool = not flip_unit.has_flipped_up_this_turn
			flip_unit.has_flipped_up_this_turn = true
			var target_names: Array = action.get("target_card_names", [])
			trigger_citipati_both_draw(flip_idx)
			apply_unit_enter_or_flip_effect(flip_idx, acting_player_id, target_names, false)
			if flip_unit.alive:
				if flip_unit.has_status_bit(STATUS_CHARGE):
					flip_unit.can_move = true
					flip_unit.can_attack = true
					flip_unit.attacks_remaining = maxi(1, flip_unit.attacks_remaining)
				elif first_flip:
					flip_unit.can_attack = true
					flip_unit.attacks_remaining = maxi(1, flip_unit.attacks_remaining)
			return true

		"emperor_skill":
			var p_dict: Dictionary = player_states[acting_player_id - 1]
			if bool(p_dict["emperor_skill_used"]):
				return false
			var emp_idx: int = get_emperor_unit_index(acting_player_id)
			if emp_idx < 0:
				return false
			var emp_unit: SimUnit = units[emp_idx]
			if not can_sim_unit_attack_flag(emp_unit):
				return false
			var emp_key: String = emp_unit.card_key
			var emp_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(emp_key)
			var emp_skill_kind: String = str(emp_profile.get("emperor_skill_kind", "none"))
			var skill_cost: int = 2
			if int(p_dict["current_ap"]) < skill_cost:
				return false
			if emp_skill_kind == "summon_slot":
				var slot_targets: Array = action.get("target_card_names", [])
				if slot_targets.is_empty():
					return false
				var summon_slot_idx: int = get_slot_index_by_name(StringName(str(slot_targets[0])))
				if summon_slot_idx < 0 or slot_occupant[summon_slot_idx] != -1:
					return false
				p_dict["current_ap"] = int(p_dict["current_ap"]) - skill_cost
				p_dict["emperor_skill_used"] = true
				consume_unit_all_actions(emp_unit)
				var token_id: String = str(emp_profile.get("emperor_skill_summon_id", "Yo Kotsu"))
				var token_data: CardData = CardCatalogScript.find_card_template(token_id)
				var token_unit := SimUnit.new()
				token_unit.node_name = "SIM_TOKEN_%d_%s_%d" % [acting_player_id, token_id.replace(" ", "_"), units.size()]
				token_unit.card_key = token_id
				token_unit.owner_id = acting_player_id
				token_unit.card_type = int(GameConstantsScript.CardType.HERO)
				token_unit.base_cost = token_data.ap_cost if token_data != null else 1
				token_unit.base_attack = token_data.attack if token_data != null else 1
				token_unit.current_attack = token_unit.base_attack
				token_unit.base_health = token_data.health if token_data != null else 1
				token_unit.max_health = token_unit.base_health
				token_unit.current_health = token_unit.base_health
				token_unit.move_range = token_data.move_range if token_data != null else 1
				token_unit.attack_range = token_data.attack_range if token_data != null else 1
				token_unit.can_retaliate = token_data.can_retaliate if token_data != null else true
				token_unit.slot_index = summon_slot_idx
				token_unit.summoned_this_turn = true
				var has_token_charge_aura: bool = (token_id == "Yo Kotsu" and has_living_unit_key(acting_player_id, "Zashiki Warashi"))
				if has_token_charge_aura:
					token_unit.add_status_bit(STATUS_CHARGE, false)
				token_unit.can_move = has_token_charge_aura
				token_unit.can_attack = has_token_charge_aura
				token_unit.can_flip = false
				token_unit.attacks_remaining = 1 if has_token_charge_aura else 0
				var token_idx: int = units.size()
				if token_id == "Yo Kotsu":
					var yk_bonus: int = int(p_dict.get("yokotsu_bonus", 0))
					if yk_bonus > 0:
						token_unit.current_attack += yk_bonus
						token_unit.current_health += yk_bonus
						token_unit.max_health += yk_bonus
				if has_living_unit_key(acting_player_id, "Soul Chariot"):
					token_unit.current_attack += 1
					token_unit.current_health += 1
					token_unit.max_health += 1
				units.append(token_unit)
				slot_occupant[summon_slot_idx] = token_idx
				return true
			p_dict["current_ap"] = int(p_dict["current_ap"]) - skill_cost
			p_dict["emperor_skill_used"] = true
			consume_unit_all_actions(emp_unit)
			if emp_key == "Emperor of Lost Paradise" or emp_skill_kind == "curse":
				var target_names: Array = action.get("target_card_names", [])
				if not target_names.is_empty():
					var target_idx: int = find_living_unit_index_by_name(str(target_names[0]))
					if target_idx >= 0:
						var next_curse: int = peek_curse_queue(acting_player_id)
						apply_status_to_unit(target_idx, next_curse, false)
						advance_curse_queue(acting_player_id, 1)
						if units[target_idx].owner_id != acting_player_id:
							cursed_by_skill_this_turn.append(units[target_idx].node_name)
			elif emp_skill_kind == "equip_artifact" or emp_key == "VedaEmperor1":
				equip_artifact_on_unit(emp_idx, "Katar", 1, 0, 0)
			return true

		"play_card":
			var p_dict: Dictionary = player_states[acting_player_id - 1]
			var card_idx: int = find_hand_card_index(str(action.get("card_name", "")), str(action.get("card_key", "")))
			if card_idx < 0:
				return false
			var card: SimHandCard = hand_cards[card_idx]
			if int(p_dict["current_ap"]) < card.effective_cost:
				return false
			var dest_slot: int = get_slot_index_by_name(StringName(str(action.get("slot_name", ""))))
			if dest_slot < 0:
				return false
			if card.card_type == int(GameConstantsScript.CardType.ARTIFACT):
				var target_idx: int = slot_occupant[dest_slot]
				if target_idx < 0:
					return false
				var target_unit: SimUnit = units[target_idx]
				if target_unit.owner_id != acting_player_id or target_unit.is_face_down:
					return false
				if card.emperor_only and not target_unit.is_emperor:
					return false
				p_dict["current_ap"] = int(p_dict["current_ap"]) - card.effective_cost
				p_dict["hand_count"] = maxi(0, int(p_dict["hand_count"]) - 1)
				card.used = true
				equip_artifact_on_unit(target_idx, card.card_key, card.artifact_bonus_attack, card.artifact_bonus_health, card.innate_status_mask, card.artifact_bonus_attacks)
				return true
			if slot_occupant[dest_slot] != -1:
				return false
			var is_face_down_play: bool = bool(action.get("is_face_down", false))
			if is_face_down_play and card.card_type == int(GameConstantsScript.CardType.HERO) and is_face_down_hero_locked():
				return false
			p_dict["current_ap"] = int(p_dict["current_ap"]) - card.effective_cost
			p_dict["hand_count"] = maxi(0, int(p_dict["hand_count"]) - 1)
			card.used = true
			var spawned := SimUnit.new()
			spawned.node_name = card.node_name
			spawned.card_key = card.card_key
			spawned.owner_id = acting_player_id
			spawned.card_type = card.card_type
			spawned.is_emperor = false
			spawned.is_face_down = is_face_down_play
			spawned.slot_index = dest_slot
			spawned.base_cost = card.base_cost
			spawned.base_attack = card.base_attack
			spawned.base_health = card.base_health
			spawned.max_health = card.base_health
			spawned.current_attack = card.base_attack
			spawned.current_health = card.base_health
			spawned.move_range = card.move_range
			spawned.attack_range = card.attack_range
			spawned.attacks_per_turn = maxi(1, card.attacks_per_turn)
			spawned.can_move = false
			spawned.can_attack = false
			spawned.can_flip = false
			spawned.attacks_remaining = 0
			spawned.status_mask = 0 if is_face_down_play else card.innate_status_mask
			spawned.summoned_this_turn = true
			if not is_face_down_play and card.card_type == int(GameConstantsScript.CardType.HERO):
				faceup_heroes_played_this_turn += 1
				if has_living_unit_key(acting_player_id, "Soul Chariot"):
					spawned.current_attack += 1
					spawned.current_health += 1
					spawned.max_health += 1
			var spawned_idx: int = units.size()
			units.append(spawned)
			slot_occupant[dest_slot] = spawned_idx
			if not is_face_down_play:
				var target_names: Array = action.get("target_card_names", [])
				apply_unit_enter_or_flip_effect(spawned_idx, acting_player_id, target_names, true, card.heuristic_effect_bonus)
				if spawned.alive and spawned.has_status_bit(STATUS_CHARGE):
					spawned.can_move = true
					spawned.can_attack = true
					spawned.attacks_remaining = spawned.attacks_per_turn
			return true

		"cast_spell":
			if is_spell_casting_locked():
				return false
			var p_dict: Dictionary = player_states[acting_player_id - 1]
			var card_idx: int = find_hand_card_index(str(action.get("card_name", "")), str(action.get("card_key", "")))
			if card_idx < 0:
				return false
			var card: SimHandCard = hand_cards[card_idx]
			var spell_discount: int = int(p_dict.get("next_spell_cost_reduction", 0))
			var net_spell_cost: int = maxi(0, card.effective_cost - spell_discount)
			if int(p_dict["current_ap"]) < net_spell_cost:
				return false
			p_dict["current_ap"] = int(p_dict["current_ap"]) - net_spell_cost
			if spell_discount > 0:
				p_dict["next_spell_cost_reduction"] = 0
			p_dict["hand_count"] = maxi(0, int(p_dict["hand_count"]) - 1)
			card.used = true
			var target_names: Array = action.get("target_card_names", [])
			apply_spell_effect(card.card_key, acting_player_id, target_names, card.heuristic_effect_bonus)
			return true

		"extra_draw":
			var p_dict: Dictionary = player_states[acting_player_id - 1]
			var draw_cost: int = int(p_dict["extra_draw_cost"])
			if bool(p_dict["has_used_extra_draw"]) or int(p_dict["current_ap"]) < draw_cost or int(p_dict["deck_count"]) <= 0:
				return false
			p_dict["current_ap"] = int(p_dict["current_ap"]) - draw_cost
			p_dict["has_used_extra_draw"] = true
			p_dict["extra_draw_cost"] = mini(10, draw_cost + 2)
			p_dict["deck_count"] = maxi(0, int(p_dict["deck_count"]) - 1)
			p_dict["hand_count"] = int(p_dict["hand_count"]) + 1
			p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + 1
			return true

	return false


func apply_combat_attack(atk_idx: int, def_idx: int, acting_player_id: int) -> bool:
	var attacker: SimUnit = units[atk_idx]
	var defender: SimUnit = units[def_idx]
	var should_retaliate: bool = can_unit_retaliate(attacker, defender)
	var def_was_face_down: bool = defender.is_face_down
	var def_atk_before: int = defender.current_attack
	if attacker.has_status_bit(STATUS_INVIS):
		attacker.clear_status_bit(STATUS_INVIS)
	if defender.is_face_down:
		defender.is_face_down = false
		def_atk_before = defender.base_attack
		defender.current_attack = defender.base_attack
		defender.current_health = defender.base_health
		defender.max_health = defender.base_health
		if attacker.owner_id == planning_player_id and defender.owner_id != planning_player_id:
			# Combat-reveal strips spell-immunity and denies the opponent's On-Faceup / Ambush trigger!
			bonus_value_accum += 4.0

	var atk_damage: int = get_effective_attack_damage(attacker)
	var cleave_hit: bool = (attacker.artifact_name == "Kaumodaki")
	var def_slot_before: int = defender.slot_index
	var def_owner_before: int = defender.owner_id
	var def_key_before: String = defender.card_key

	# Kala triggers on_attacked BEFORE combat damage, dealing its full current HP to the attacker!
	# If the attacker dies from Kala's on_attacked, the attack aborts and Kala takes ZERO damage!
	if not def_was_face_down and def_key_before == "Kala" and defender.current_health > 0:
		apply_damage_to_unit(atk_idx, defender.current_health, def_idx, false, false)
		if not attacker.alive:
			return true

	# Pani triggers on_attacked BEFORE combat damage: self-destructs to deal its full remaining HP
	# to ALL enemy face-up non-Emperor units!
	if not def_was_face_down and def_key_before == "Pani" and defender.current_health > 0:
		var pani_blast_damage: int = defender.current_health
		for victim_idx in range(units.size()):
			var victim: SimUnit = units[victim_idx]
			if victim.alive and victim.current_health > 0 and not victim.is_face_down and victim.owner_id != def_owner_before and not victim.is_emperor:
				apply_damage_to_unit(victim_idx, pani_blast_damage, def_idx, false, false)
		destroy_unit(def_idx, true)
		if attacker.alive:
			consume_unit_all_actions(attacker)
			if attacker.is_emperor:
				player_states[acting_player_id - 1]["emperor_skill_used"] = true
		return true

	apply_damage_to_unit(def_idx, atk_damage, atk_idx, true, false)

	# Onihitokuchi: after taking combat damage from an attacking Hero, destroy the attacking Hero!
	if not def_was_face_down and def_key_before == "Onihitokuchi" and atk_damage > 0 and attacker.alive and not attacker.is_emperor and attacker.card_type == int(GameConstantsScript.CardType.HERO):
		destroy_unit(atk_idx, true, true)

	if cleave_hit and def_slot_before >= 0:
		var neighbors: PackedInt32Array = get_orthogonal_neighbors(def_slot_before)
		for n_slot in neighbors:
			var n_occ: int = slot_occupant[n_slot]
			if n_occ >= 0 and n_occ != def_idx:
				var adj_unit: SimUnit = units[n_occ]
				if adj_unit.alive and adj_unit.owner_id == def_owner_before and not adj_unit.is_face_down:
					apply_damage_to_unit(n_occ, atk_damage, atk_idx, false, false)

	if should_retaliate and attacker.alive and defender.alive and def_key_before != "Kala":
		var retal_dmg: int = def_atk_before
		apply_damage_to_unit(atk_idx, retal_dmg, def_idx, true, false)

	if attacker.alive:
		if attacker.card_key == "Lilith" and defender.is_emperor:
			var lilith_owner_dict: Dictionary = player_states[attacker.owner_id - 1]
			if int(lilith_owner_dict["deck_count"]) > 0:
				lilith_owner_dict["deck_count"] = maxi(0, int(lilith_owner_dict["deck_count"]) - 1)
				lilith_owner_dict["hand_count"] = int(lilith_owner_dict["hand_count"]) + 1
				lilith_owner_dict["virtual_cards_drawn"] = int(lilith_owner_dict["virtual_cards_drawn"]) + 1
		if not attacker.is_face_down and not attacker.has_status_bit(STATUS_SILENCED) and attacker.card_key == "Cherufe" and not defender.alive and defender.card_type == int(GameConstantsScript.CardType.HERO):
			var cherufe_owner_dict: Dictionary = player_states[attacker.owner_id - 1]
			if int(cherufe_owner_dict["deck_count"]) > 0:
				cherufe_owner_dict["deck_count"] = maxi(0, int(cherufe_owner_dict["deck_count"]) - 1)
				cherufe_owner_dict["hand_count"] = int(cherufe_owner_dict["hand_count"]) + 1
				cherufe_owner_dict["virtual_cards_drawn"] = int(cherufe_owner_dict["virtual_cards_drawn"]) + 1
		attacker.attacks_remaining = maxi(0, attacker.attacks_remaining - 1)
		if attacker.attacks_remaining > 0:
			attacker.can_move = false
			attacker.can_flip = false
			attacker.can_attack = true
		else:
			consume_unit_all_actions(attacker)
		if attacker.is_emperor:
			player_states[acting_player_id - 1]["emperor_skill_used"] = true
	return true


func apply_spell_effect(card_key: String, owner_id: int, target_names: Array, fallback_bonus: float) -> void:
	var enemy_id: int = get_enemy_id(owner_id)
	var p_dict: Dictionary = player_states[owner_id - 1]
	var target_idx: int = find_living_unit_index_by_name(str(target_names[0])) if not target_names.is_empty() else -1
	var my_emp_idx: int = get_emperor_unit_index(owner_id)

	match card_key:
		"Fair Trade":
			if target_idx >= 0:
				apply_damage_to_unit(target_idx, 3, -1, false, false)
			heal_unit(my_emp_idx, 3)
		"Forbidden Fruit":
			if target_idx >= 0:
				var tgt: SimUnit = units[target_idx]
				if tgt.owner_id == owner_id:
					heal_unit(target_idx, 4)
				else:
					var pre_hp_ff: int = tgt.current_health
					apply_damage_to_unit(target_idx, 4, -1, false, false)
					# Conservative burn discipline: discourage firing direct-damage burn spells at a healthy enemy
					# Emperor early when it will just be healed back without setting up lethal!
					# (Confirmed lethal plans bypass bonus_value_accum via the 100000.0 lethal shortcut.)
					if tgt.is_emperor and tgt.alive and pre_hp_ff > 12 and tgt.current_health > 8:
						var enemy_p_ff: Dictionary = player_states[enemy_id - 1]
						var early_pen_ff: float = 34.0 if (game_round <= 5 and int(enemy_p_ff["hand_count"]) >= 1) else 24.0
						bonus_value_accum -= early_pen_ff
		"Soul Smasher":
			if target_idx >= 0:
				var dmg_amt: int = 4 if units[target_idx].has_any_debuff() else 2
				apply_damage_to_unit(target_idx, dmg_amt, -1, false, false)
		"Soul Freeze":
			for idx in range(units.size()):
				var unit: SimUnit = units[idx]
				if unit.alive and unit.current_health > 0 and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
					var sf_dmg: int = 3 if unit.has_any_debuff() else 1
					apply_damage_to_unit(idx, sf_dmg, -1, false, false)
		"Calamity":
			if target_idx >= 0 and my_emp_idx >= 0:
				var missing_hp: int = maxi(0, units[my_emp_idx].max_health - units[my_emp_idx].current_health)
				apply_damage_to_unit(target_idx, missing_hp, -1, false, false)
		"Piety Test":
			if target_idx >= 0:
				var tgt: SimUnit = units[target_idx]
				var pt_dmg: int = 5 if tgt.current_health < tgt.max_health else 2
				apply_damage_to_unit(target_idx, pt_dmg, -1, false, false)
		"Blood Offering":
			var victims: Array[int] = []
			for idx in range(units.size()):
				var unit: SimUnit = units[idx]
				if unit.alive and unit.current_health > 0 and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO) and not unit.has_any_debuff():
					victims.append(idx)
			for victim_idx in victims:
				destroy_unit(victim_idx, true, true)
		"Mutating Poison":
			if target_idx >= 0:
				transform_unit_to_frog(target_idx)
		"Scorch", "Evil Fury":
			var empowered: bool = (card_key == "Evil Fury" and my_emp_idx >= 0 and units[my_emp_idx].current_health <= 10)
			var aoe_dmg: int = 3 if empowered else 1
			for idx in range(units.size()):
				var unit: SimUnit = units[idx]
				if unit.alive and unit.current_health > 0 and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
					apply_damage_to_unit(idx, aoe_dmg, -1, false, false)
		"Pious Prayer":
			if target_idx >= 0 and my_emp_idx >= 0:
				heal_unit(my_emp_idx, maxi(0, units[target_idx].current_attack))
		"Sacrificial Heal":
			if target_idx >= 0:
				var sh_target: SimUnit = units[target_idx]
				apply_damage_to_unit(target_idx, 5, -1, false, false)
				# If targeting enemy Emperor and it SURVIVES, it will heal +10 next turn (huge net +5 heal for opponent!)
				if sh_target.alive and sh_target.owner_id != owner_id:
					bonus_value_accum -= 35.0
				elif sh_target.alive and sh_target.owner_id == owner_id:
					# Net +5 self-heal next turn (delayed) when surviving the initial 5 dmg!
					bonus_value_accum += 6.5
		"Vicious Wish":
			var hand_space_vw: int = maxi(0, 10 - int(p_dict["hand_count"]))
			var created_vw: int = mini(3, hand_space_vw)
			p_dict["hand_count"] = int(p_dict["hand_count"]) + created_vw
			bonus_value_accum += float(created_vw) * 3.8
		"Hallucination":
			if target_idx >= 0:
				var hal_target: SimUnit = units[target_idx]
				if hal_target.alive and not hal_target.is_face_down and hal_target.card_type == int(GameConstantsScript.CardType.HERO) and hal_target.has_any_curse():
					if int(p_dict["hand_count"]) < 10:
						p_dict["hand_count"] = int(p_dict["hand_count"]) + 1
					var hal_val: float = clampf(float(hal_target.base_cost) * 1.15 + 1.5, 2.5, 7.5)
					if BotCardTaggerScript.is_hallucination_priority_copy_target(hal_target.card_key):
						hal_val += 3.5
					bonus_value_accum += hal_val
		"Double-Edged Sword":
			if target_idx >= 0:
				var des_target: SimUnit = units[target_idx]
				if des_target.alive and not des_target.is_face_down and des_target.card_type == int(GameConstantsScript.CardType.HERO):
					var des_owner: int = des_target.owner_id
					var des_discount: int = maxi(0, des_target.base_cost)
					var des_owner_dict: Dictionary = player_states[des_owner - 1]
					des_owner_dict["next_spell_cost_reduction"] = maxi(int(des_owner_dict.get("next_spell_cost_reduction", 0)), des_discount)
					destroy_unit(target_idx, true, true)
					if des_owner == owner_id:
						bonus_value_accum += float(mini(6, des_discount)) * 0.65
					else:
						var opp_hand_penalty: float = 0.45 if int(des_owner_dict["hand_count"]) > 0 else 0.15
						bonus_value_accum -= float(mini(6, des_discount)) * opp_hand_penalty
		"Asceticism":
			var injured_count: int = 0
			for unit in units:
				if unit.alive and unit.owner_id == owner_id and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO) and unit.current_health < unit.max_health:
					injured_count += 1
			var drawn: int = mini(injured_count, int(p_dict["deck_count"]))
			p_dict["deck_count"] = maxi(0, int(p_dict["deck_count"]) - drawn)
			p_dict["hand_count"] = int(p_dict["hand_count"]) + drawn
			p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + drawn
		"Curse", "Curse: Paralysis", "Curse: Slumber", "Curse: Grounded", "Curse: Blind":
			if target_idx >= 0:
				var curse_id: int = peek_curse_queue(owner_id)
				if card_key == "Curse: Paralysis": curse_id = STATUS_PARALYZED
				elif card_key == "Curse: Slumber": curse_id = STATUS_SLUMBER
				elif card_key == "Curse: Grounded": curse_id = STATUS_GROUNDED
				elif card_key == "Curse: Blind": curse_id = STATUS_BLIND
				apply_status_to_unit(target_idx, curse_id, false)
				if card_key == "Curse":
					advance_curse_queue(owner_id, 1)
		"Evil Murmur":
			var curse_id: int = peek_curse_queue(owner_id)
			for idx in range(units.size()):
				var unit: SimUnit = units[idx]
				if unit.alive and unit.current_health > 0 and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
					apply_status_to_unit(idx, curse_id, false)
			advance_curse_queue(owner_id, 1)
		"Cursed Mirror":
			if my_emp_idx >= 0:
				var neighbors: PackedInt32Array = get_orthogonal_neighbors(units[my_emp_idx].slot_index)
				for n_slot in neighbors:
					if slot_occupant[n_slot] == -1:
						spawn_synthetic_unit("Mirror Familiars", owner_id, n_slot, 0, 2, status_bit(STATUS_TAUNT), false, int(GameConstantsScript.CardType.HERO), 1, 1, 1)
		"Degenerate":
			if target_idx >= 0:
				var tgt: SimUnit = units[target_idx]
				tgt.card_key = "Demon"
				tgt.current_attack = 6
				tgt.current_health = 6
				tgt.max_health = 6
				tgt.status_mask = 0
		"Shadow Contract":
			var count: int = 0
			for unit in units:
				if unit.alive and unit.owner_id == owner_id and not unit.is_face_down and unit.has_any_debuff():
					count += 1
			p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + count
		"Pipedream Reverb":
			var heroes: int = 0
			for unit in units:
				if unit.alive and unit.owner_id == owner_id and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
					heroes += 1
			if heroes > 0:
				bonus_value_accum += fallback_bonus * 0.25 + float(heroes) * 2.5
		"Heart Devourer":
			if my_emp_idx >= 0:
				units[my_emp_idx].current_attack += 4
				units[my_emp_idx].temp_attack_bonus += 4
		"Monsters Blood":
			for unit in units:
				if unit.alive and unit.owner_id == owner_id and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
					unit.current_attack += 1
					unit.current_health += 1
					unit.max_health += 1
		"100 Evils":
			var yk_count: int = count_allied_tokens_or_heroes(owner_id, "Yo Kotsu")
			if yk_count > 0:
				p_dict["current_ap"] = mini(OVERALL_MAX_AP, int(p_dict["current_ap"]) + yk_count)
				if target_idx >= 0 and units[target_idx].alive:
					units[target_idx].current_attack += yk_count
					units[target_idx].current_health += yk_count
					units[target_idx].max_health += yk_count
		"Naruto":
			if target_idx >= 0:
				var naruto_slot: int = units[target_idx].slot_index
				var naruto_res: Dictionary = apply_damage_to_unit(target_idx, 3, -1, false, true)
				if bool(naruto_res.get("died", false)) and naruto_slot >= 0:
					for n_slot in get_orthogonal_neighbors(naruto_slot):
						var n_occ: int = slot_occupant[n_slot]
						if n_occ >= 0 and units[n_occ].alive and units[n_occ].owner_id == enemy_id and not units[n_occ].is_face_down:
							apply_damage_to_unit(n_occ, 3, -1, false, true)
							break
		"Heavenly Pass":
			if target_idx >= 0:
				var hp_dmg: int = count_allied_heroes(owner_id)
				if hp_dmg > 0:
					apply_damage_to_unit(target_idx, hp_dmg, -1, false, true)
		"Grim Reaper":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down:
				destroy_unit(target_idx, true, true)
		"Mad Nightmare":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down:
				if units[target_idx].has_any_curse():
					destroy_unit(target_idx, true, true)
				else:
					apply_damage_to_unit(target_idx, 4, -1, false, true)
		"Moksha":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down and units[target_idx].current_health < units[target_idx].max_health:
				destroy_unit(target_idx, true, true)
		"Wrath of God":
			if target_idx >= 0 and my_emp_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down:
				if units[target_idx].current_attack <= units[my_emp_idx].current_attack:
					destroy_unit(target_idx, true, true)
		"Spirit Liberation":
			if target_idx >= 0 and units[target_idx].alive:
				units[target_idx].current_attack += 3
				units[target_idx].end_of_turn_self_damage += 3
		"Gospel":
			var gospel_draw: int = mini(2, int(p_dict["deck_count"]))
			p_dict["deck_count"] = maxi(0, int(p_dict["deck_count"]) - gospel_draw)
			p_dict["hand_count"] = int(p_dict["hand_count"]) + gospel_draw
			p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + gospel_draw
		"Purge":
			var purge_targets: Array[int] = []
			for p_idx in range(units.size()):
				var p_u: SimUnit = units[p_idx]
				if p_u.alive and p_u.current_health > 0 and p_u.owner_id == enemy_id and not p_u.is_face_down and p_u.card_type == int(GameConstantsScript.CardType.HERO):
					purge_targets.append(p_idx)
			if not purge_targets.is_empty():
				var purge_damaged: Array[int] = []
				var purge_hits: int = 5
				var p_cursor: int = 0
				while purge_hits > 0 and not purge_targets.is_empty():
					p_cursor = p_cursor % purge_targets.size()
					var pt_idx: int = purge_targets[p_cursor]
					var pt_res: Dictionary = apply_damage_to_unit(pt_idx, 1, -1, false, true)
					if not purge_damaged.has(pt_idx):
						purge_damaged.append(pt_idx)
					if bool(pt_res.get("died", false)) or not units[pt_idx].alive:
						purge_targets.remove_at(p_cursor)
					else:
						p_cursor += 1
					purge_hits -= 1
				for pd_idx in purge_damaged:
					if pd_idx >= 0 and pd_idx < units.size() and units[pd_idx].alive and not units[pd_idx].is_face_down:
						var purge_curse: int = peek_curse_queue(owner_id)
						apply_status_to_unit(pd_idx, purge_curse, false)
						advance_curse_queue(owner_id, 1)
		"Iron Body":
			var taunt_granted: int = 0
			for ib_u in units:
				if ib_u.alive and ib_u.current_health > 0 and ib_u.owner_id == owner_id and not ib_u.is_face_down and ib_u.card_type == int(GameConstantsScript.CardType.HERO):
					if not ib_u.has_status_bit(STATUS_TAUNT):
						ib_u.add_status_bit(STATUS_TAUNT, false)
						taunt_granted += 1
			bonus_value_accum += float(taunt_granted) * 1.4
		"Smelting Oven":
			var oven_draw: int = mini(2, int(p_dict["deck_count"]))
			p_dict["deck_count"] = maxi(0, int(p_dict["deck_count"]) - oven_draw)
			p_dict["hand_count"] = mini(10, int(p_dict["hand_count"]) + oven_draw)
			p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + oven_draw
			bonus_value_accum += float(oven_draw) * 1.8
		"Summoned Wrath":
			var yk_bonus_sw: int = int(p_dict.get("yokotsu_bonus", 0))
			var sw_spawned: int = 0
			for s_idx in range(slot_occupant.size()):
				if sw_spawned >= 4:
					break
				if slot_occupant[s_idx] == -1:
					spawn_synthetic_unit("Yo Kotsu", owner_id, s_idx, 1 + yk_bonus_sw, 1 + yk_bonus_sw, 0, false, int(GameConstantsScript.CardType.HERO), 1, 1, 1)
					sw_spawned += 1
		"Psychic Bind":
			for pb_slot in range(slot_occupant.size()):
				if slot_occupant[pb_slot] == -1:
					spawn_synthetic_unit("Katakirauwa", owner_id, pb_slot, 0, 1, status_bit(STATUS_CANNOT_MOVE), false, int(GameConstantsScript.CardType.HERO), 1, 0, 1)
		"Ghost Curse":
			var gc_allies: int = 0
			for gc_u in units:
				if gc_u.alive and gc_u.owner_id == owner_id and not gc_u.is_emperor and not gc_u.is_face_down and gc_u.card_type == int(GameConstantsScript.CardType.HERO):
					gc_allies += 1
			bonus_value_accum += float(gc_allies) * 2.2
		"Trinity of Souls":
			var tos_victim: int = -1
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == enemy_id and not units[target_idx].is_emperor and not units[target_idx].is_face_down and not is_unit_immune_to_destroy(units[target_idx]):
				tos_victim = target_idx
			else:
				var tos_best: int = -1
				for t_idx in range(units.size()):
					var t_u: SimUnit = units[t_idx]
					if t_u.alive and t_u.current_health > 0 and t_u.owner_id == enemy_id and not t_u.is_emperor and not t_u.is_face_down and t_u.card_type == int(GameConstantsScript.CardType.HERO) and not is_unit_immune_to_destroy(t_u):
						var t_score: int = t_u.current_attack * 2 + t_u.current_health + t_u.base_cost * 2
						if t_score > tos_best:
							tos_best = t_score
							tos_victim = t_idx
			if tos_victim >= 0:
				destroy_unit(tos_victim, true, true)
		"Murder Ritual":
			var mr_victims: Array[int] = []
			var mr_slot: int = -1
			for mr_idx in range(units.size()):
				var mr_u: SimUnit = units[mr_idx]
				if mr_u.alive and mr_u.owner_id == owner_id and not mr_u.is_emperor and mr_u.card_type == int(GameConstantsScript.CardType.HERO):
					if mr_slot < 0 and mr_u.slot_index >= 0:
						mr_slot = mr_u.slot_index
					mr_victims.append(mr_idx)
			var mr_count: int = mr_victims.size()
			for mv_idx in mr_victims:
				destroy_unit(mv_idx, true, true)
			if mr_count > 0:
				var spawn_slot_mr: int = mr_slot if (mr_slot >= 0 and slot_occupant[mr_slot] == -1) else -1
				if spawn_slot_mr < 0:
					for fs in range(slot_occupant.size()):
						if slot_occupant[fs] == -1:
							spawn_slot_mr = fs
							break
				if spawn_slot_mr >= 0:
					var mr_stat: int = mr_count * 2
					spawn_synthetic_unit("Tamamo-no-Mae", owner_id, spawn_slot_mr, mr_stat, mr_stat, 0, false, int(GameConstantsScript.CardType.HERO), 6, 1, 1)
		_:
			apply_generic_tagged_spell_effect(card_key, owner_id, enemy_id, target_idx, my_emp_idx, fallback_bonus)


func apply_generic_tagged_spell_effect(
	card_key: String,
	owner_id: int,
	enemy_id: int,
	target_idx: int,
	my_emp_idx: int,
	fallback_bonus: float
) -> void:
	var profile: Dictionary = BotCardTaggerScript.get_profile_by_id(card_key)
	var tags: int = int(profile.get("tags", 0))
	var p_dict: Dictionary = player_states[owner_id - 1]
	var handled: bool = false

	# 1. Ally-sacrifice into scaled summon (e.g., Murder Ritual)
	if bool(profile.get("is_ally_sacrifice", false)) and (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		var sac_indices: Array[int] = []
		for idx in range(units.size()):
			var u: SimUnit = units[idx]
			if u.alive and u.owner_id == owner_id and not u.is_emperor and u.card_type == int(GameConstantsScript.CardType.HERO):
				sac_indices.append(idx)
		var sac_count: int = sac_indices.size()
		for sac_idx in sac_indices:
			destroy_unit(sac_idx, true)
		var summon_slot: int = find_first_empty_slot_near(my_emp_idx)
		if summon_slot >= 0:
			var stat_val: int = maxi(1, sac_count * 2)
			var summon_name: String = str(profile.get("summon_id", "Token"))
			spawn_synthetic_unit(summon_name, owner_id, summon_slot, stat_val, stat_val, 0, false, int(GameConstantsScript.CardType.HERO), 1, 1, maxi(1, sac_count))
		return

	# 2. AP ramp (including token-scaled ramp+buff like 100 Evils)
	if (tags & BotCardTaggerScript.TAG_AP_RAMP) != 0:
		var ap_gain: int = int(profile.get("ap_gain", 1))
		if (tags & BotCardTaggerScript.TAG_BUFF_ATTACK) != 0 and target_idx >= 0 and units[target_idx].owner_id == owner_id:
			var token_count: int = count_allied_tokens_or_heroes(owner_id, "Yo Kotsu")
			if token_count > 0:
				p_dict["current_ap"] = mini(OVERALL_MAX_AP, int(p_dict["current_ap"]) + token_count)
				units[target_idx].current_attack += token_count
				units[target_idx].current_health += token_count
				units[target_idx].max_health += token_count
			return
		p_dict["current_ap"] = mini(OVERALL_MAX_AP, int(p_dict["current_ap"]) + maxi(1, ap_gain))
		handled = true

	# 2b. Board ally-token transform (e.g., Monster Ball: transform all allied Yo Kotsu into random ~3/3 Onmyodo Heroes)
	if bool(profile.get("is_board_transform_ally", false)):
		var transformed_any: bool = false
		for u in units:
			if u.alive and u.owner_id == owner_id and not u.is_face_down and (u.card_key == "Yo Kotsu" or (u.card_type == int(GameConstantsScript.CardType.HERO) and u.base_cost <= 1)):
				u.card_key = "TransformedHero"
				u.base_cost = 3
				u.current_attack = 3
				u.current_health = 3
				u.max_health = 3
				u.can_move = false
				u.can_attack = false
				u.attacks_remaining = 0
				transformed_any = true
		if transformed_any:
			handled = true
		return

	# 3. Hard removal (targeted or random enemy hero like Trinity of Souls)
	if (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0:
		if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not is_unit_immune_to_destroy(units[target_idx]):
			destroy_unit(target_idx, true, true)
			handled = true
		elif str(profile.get("target_scope", "none")) == "random":
			var best_enemy_idx: int = find_highest_cost_enemy_hero_index(enemy_id)
			if best_enemy_idx >= 0 and not is_unit_immune_to_destroy(units[best_enemy_idx]):
				destroy_unit(best_enemy_idx, true, true)
				handled = true

	# 4. Damage removal (single target, dynamic ally-count, or AoE)
	if (tags & BotCardTaggerScript.TAG_DAMAGE_REMOVAL) != 0:
		var dmg_val: int = int(profile.get("damage_amount", 0))
		if dmg_val <= 0:
			dmg_val = maxi(1, count_allied_heroes(owner_id))
		if (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0 and target_idx < 0:
			for idx in range(units.size()):
				var u: SimUnit = units[idx]
				if u.alive and u.current_health > 0 and not u.is_face_down and u.card_type == int(GameConstantsScript.CardType.HERO):
					if str(profile.get("target_team", "any")) == "enemy" and u.owner_id == owner_id:
						continue
					apply_damage_to_unit(idx, dmg_val, -1, false, false)
			handled = true
		elif target_idx >= 0 and units[target_idx].alive:
			var target_slot_before: int = units[target_idx].slot_index
			apply_damage_to_unit(target_idx, dmg_val, -1, false, false)
			# Chain-on-kill approximation (e.g. Naruto surrounding recast)
			if not units[target_idx].alive and (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0 and target_slot_before >= 0:
				for n_slot in get_orthogonal_neighbors(target_slot_before):
					var occ: int = slot_occupant[n_slot]
					if occ >= 0 and units[occ].alive and units[occ].owner_id == enemy_id and not units[occ].is_face_down:
						apply_damage_to_unit(occ, dmg_val, -1, false, false)
						break
			handled = true

	# 5. Buffs (board-wide, Emperor buff, or single-target ally buff)
	if (tags & (BotCardTaggerScript.TAG_BUFF_ATTACK | BotCardTaggerScript.TAG_BUFF_HEALTH)) != 0:
		var b_atk: int = int(profile.get("buff_attack", 0))
		var b_hp: int = int(profile.get("buff_health", 0))
		var is_temp: bool = bool(profile.get("is_temporary_buff", false))
		if bool(profile.get("is_board_buff", false)):
			for u in units:
				if u.alive and u.owner_id == owner_id and not u.is_face_down and u.card_type == int(GameConstantsScript.CardType.HERO):
					u.current_attack += b_atk
					if is_temp:
						u.temp_attack_bonus += b_atk
					u.current_health += b_hp
					u.max_health += b_hp
			handled = true
		elif (tags & BotCardTaggerScript.TAG_EMPEROR_BUFF) != 0 and my_emp_idx >= 0:
			var emp_u: SimUnit = units[my_emp_idx]
			emp_u.current_attack += b_atk
			if is_temp:
				emp_u.temp_attack_bonus += b_atk
			emp_u.current_health += b_hp
			emp_u.max_health += b_hp
			handled = true
		elif target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id:
			var ally_u: SimUnit = units[target_idx]
			ally_u.current_attack += b_atk
			if is_temp:
				ally_u.temp_attack_bonus += b_atk
			ally_u.current_health += b_hp
			ally_u.max_health += b_hp
			handled = true

	# 6. Token summoning (e.g. Summoned Wrath)
	if (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		var s_id: String = str(profile.get("summon_id", ""))
		var s_count: int = maxi(1, int(profile.get("summon_count", 1)))
		var token_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(s_id) if not s_id.is_empty() else {}
		var t_atk: int = maxi(1, int(token_profile.get("attack", 1)))
		var t_hp: int = maxi(1, int(token_profile.get("health", 1)))
		var t_cost: int = maxi(1, int(token_profile.get("ap_cost", 1)))
		var has_token_charge_aura: bool = (s_id == "Yo Kotsu" and has_living_unit_key(owner_id, "Zashiki Warashi"))
		var token_status_mask: int = status_bit(STATUS_CHARGE) if has_token_charge_aura else 0
		var spawned_any: bool = false
		for _i in range(s_count):
			var empty_slot: int = find_first_empty_slot_near(my_emp_idx)
			if empty_slot < 0:
				break
			var spawned_idx: int = spawn_synthetic_unit(s_id if not s_id.is_empty() else "Token", owner_id, empty_slot, t_atk, t_hp, token_status_mask, false, int(GameConstantsScript.CardType.HERO), 1, 1, t_cost)
			if has_token_charge_aura and spawned_idx >= 0:
				units[spawned_idx].can_move = true
				units[spawned_idx].can_attack = true
				units[spawned_idx].attacks_remaining = 1
			spawned_any = true
		if spawned_any:
			handled = true

	# 7. Draw / add to hand
	if (tags & BotCardTaggerScript.TAG_DRAW) != 0:
		var draw_n: int = maxi(1, int(profile.get("draw_amount", 1)))
		var actual_draw: int = mini(draw_n, maxi(draw_n, int(p_dict["deck_count"])))
		p_dict["deck_count"] = maxi(0, int(p_dict["deck_count"]) - mini(draw_n, int(p_dict["deck_count"])))
		p_dict["hand_count"] = mini(10, int(p_dict["hand_count"]) + actual_draw)
		p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + actual_draw
		handled = true

	# 8. Heal
	if (tags & BotCardTaggerScript.TAG_HEAL) != 0:
		var heal_amt: int = maxi(2, int(profile.get("heal_amount", 2)))
		var heal_idx: int = target_idx if (target_idx >= 0 and units[target_idx].owner_id == owner_id) else my_emp_idx
		if heal_idx >= 0:
			heal_unit(heal_idx, heal_amt)
			handled = true

	# 9. Board Taunt grant (e.g. Iron Body)
	if (tags & BotCardTaggerScript.TAG_TAUNT) != 0:
		for u in units:
			if u.alive and u.owner_id == owner_id and not u.is_face_down and u.card_type == int(GameConstantsScript.CardType.HERO):
				u.add_status_bit(STATUS_TAUNT, false)
		handled = true

	# 10. Deathrattle grant (e.g. Ghost Curse)
	if bool(profile.get("is_grant_deathrattle", false)):
		var ally_heroes: int = count_allied_heroes(owner_id)
		if ally_heroes > 0:
			bonus_value_accum += float(ally_heroes) * 2.4
			handled = true

	if not handled:
		bonus_value_accum += fallback_bonus * 0.35
		if enemy_id > 0 and target_idx >= 0 and units[target_idx].owner_id == enemy_id:
			bonus_value_accum += 2.0


func apply_unit_enter_or_flip_effect(
	unit_idx: int,
	owner_id: int,
	target_names: Array,
	is_enter_trigger: bool,
	fallback_bonus: float = 0.0
) -> void:
	if unit_idx < 0 or unit_idx >= units.size() or (not is_enter_trigger and not units[unit_idx].alive):
		return
	var unit: SimUnit = units[unit_idx]
	var enemy_id: int = get_enemy_id(owner_id)
	var target_idx: int = find_living_unit_index_by_name(str(target_names[0])) if not target_names.is_empty() else -1
	var my_emp_idx: int = get_emperor_unit_index(owner_id)
	var enemy_emp_idx: int = get_emperor_unit_index(enemy_id)

	match unit.card_key:
		"Erge":
			if target_idx >= 0:
				apply_damage_to_unit(target_idx, 2, unit_idx, false, false)
		"Dimme":
			if target_idx >= 0:
				apply_damage_to_unit(target_idx, 3, unit_idx, false, false)
			else:
				var best_idx: int = enemy_emp_idx
				if best_idx >= 0:
					apply_damage_to_unit(best_idx, 3, unit_idx, false, false)
		"Jall":
			if target_idx >= 0:
				apply_damage_to_unit(target_idx, 1, unit_idx, false, false)
		"Irad":
			var face_up_enemies: Array[int] = []
			for idx in range(units.size()):
				var cand: SimUnit = units[idx]
				if cand.alive and cand.current_health > 0 and cand.owner_id == enemy_id and not cand.is_face_down:
					face_up_enemies.append(idx)
			if not face_up_enemies.is_empty():
				apply_damage_to_unit(face_up_enemies[0], 1, unit_idx, false, false)
		"Heros":
			var highest_cost: int = -1
			var top_indices: Array[int] = []
			for idx in range(units.size()):
				var cand: SimUnit = units[idx]
				if cand.alive and cand.current_health > 0 and not cand.is_face_down and cand.card_type == int(GameConstantsScript.CardType.HERO) and idx != unit_idx:
					if cand.base_cost > highest_cost:
						highest_cost = cand.base_cost
						top_indices = [idx]
					elif cand.base_cost == highest_cost:
						top_indices.append(idx)
			for victim_idx in top_indices:
				destroy_unit(victim_idx, true, true)
		"Kuvalayapida":
			var neighbors: PackedInt32Array = get_orthogonal_neighbors(unit.slot_index)
			for n_slot in neighbors:
				var occ_idx: int = slot_occupant[n_slot]
				if occ_idx >= 0:
					var adj_unit: SimUnit = units[occ_idx]
					if adj_unit.alive and adj_unit.owner_id == enemy_id and not adj_unit.is_face_down and adj_unit.card_type == int(GameConstantsScript.CardType.HERO):
						apply_damage_to_unit(occ_idx, maxi(0, adj_unit.current_attack), occ_idx, false, false)
		"Vodnik":
			if target_idx >= 0:
				reset_unit_to_face_down(target_idx)
		"Befana":
			if target_idx >= 0:
				var tgt: SimUnit = units[target_idx]
				if tgt.is_face_down:
					tgt.is_face_down = false
					if tgt.known_set_cost >= 0:
						if tgt.known_set_cost <= unit.base_cost:
							destroy_unit(target_idx, true)
						else:
							destroy_unit(unit_idx, true)
					else:
						# Unknown cost: on T4+/high-AP boards, blind Befana risks flipping a 5+ AP threat (e.g., Kunda)
						# and losing Befana while giving the opponent a free flip-up!
						var enemy_max_ap_bef: int = int(player_states[enemy_id - 1]["max_ap"])
						if enemy_max_ap_bef >= 5 or game_round >= 5:
							bonus_value_accum -= 9.5
						elif enemy_max_ap_bef >= 4 or game_round >= 4:
							bonus_value_accum -= 5.0
						else:
							destroy_unit(target_idx, true)
		"Sappo Feruso":
			var best_enemy_idx: int = -1
			var best_score: float = -1.0
			for idx in range(units.size()):
				var cand: SimUnit = units[idx]
				if cand.alive and cand.current_health > 0 and cand.owner_id == enemy_id and not cand.is_face_down and cand.card_type == int(GameConstantsScript.CardType.HERO):
					var score_val: float = float(cand.current_attack * 2 + cand.current_health)
					if score_val > best_score:
						best_score = score_val
						best_enemy_idx = idx
			if best_enemy_idx >= 0:
				units[best_enemy_idx].owner_id = owner_id
				unit.owner_id = enemy_id
		"Daitya":
			if target_idx >= 0:
				var loops: int = 0
				while loops < 24 and unit.alive and unit.current_health > 0 and units[target_idx].alive and units[target_idx].current_health > 0:
					loops += 1
					apply_damage_to_unit(target_idx, 1, unit_idx, false, false)
					if get_emperor_hp(enemy_id) <= 0 or get_emperor_hp(owner_id) <= 0:
						break
					if unit.alive and unit.current_health > 0:
						apply_damage_to_unit(unit_idx, 1, target_idx, false, false)
					if get_emperor_hp(enemy_id) <= 0 or get_emperor_hp(owner_id) <= 0:
						break
		"Dice":
			var hits: int = 0
			for idx in range(units.size()):
				var cand: SimUnit = units[idx]
				if cand.alive and cand.current_health > 0 and cand.owner_id == enemy_id and not cand.is_face_down and cand.card_type == int(GameConstantsScript.CardType.HERO):
					hits += 1
					apply_damage_to_unit(idx, 1, unit_idx, false, false)
			if hits > 0 and my_emp_idx >= 0:
				heal_unit(my_emp_idx, hits)
		"Carvaka":
			if target_idx >= 0:
				apply_damage_to_unit(target_idx, maxi(0, units[target_idx].current_attack), target_idx, false, false)
		"Camazotz":
			for ally in units:
				if ally.alive and ally.owner_id == owner_id and not ally.is_face_down and ally.card_type == int(GameConstantsScript.CardType.HERO):
					ally.current_attack += 1
		"Ljubi":
			var neighbors: PackedInt32Array = get_orthogonal_neighbors(unit.slot_index)
			for n_slot in neighbors:
				var occ_idx: int = slot_occupant[n_slot]
				if occ_idx >= 0:
					var ally: SimUnit = units[occ_idx]
					if ally.alive and ally.owner_id == owner_id and not ally.is_face_down and ally.card_type == int(GameConstantsScript.CardType.HERO):
						ally.current_attack += 1
						ally.current_health += 1
						ally.max_health += 1
		"Sinhika":
			if my_emp_idx >= 0:
				units[my_emp_idx].current_attack += 3
				units[my_emp_idx].temp_attack_bonus += 3
		"Manibhadra":
			if my_emp_idx >= 0:
				units[my_emp_idx].can_attack = true
				units[my_emp_idx].attacks_remaining = maxi(1, units[my_emp_idx].attacks_remaining)
				player_states[owner_id - 1]["emperor_skill_used"] = false
		"Lamastu":
			if target_idx >= 0:
				heal_unit(target_idx, 3)
		"Nintu":
			heal_unit(my_emp_idx, 4)
		"Ereshkigal":
			if my_emp_idx >= 0:
				var emp: SimUnit = units[my_emp_idx]
				emp.max_health = maxi(emp.max_health, emp.current_health * 2)
				emp.current_health = emp.current_health * 2
		"Tawiskala":
			player_states[owner_id - 1]["deck_count"] = int(player_states[owner_id - 1]["deck_count"]) + 1
			if target_idx >= 0:
				bonus_value_accum += minf(6.0, float(units[target_idx].base_cost) * 0.75)
		"Diti":
			player_states[owner_id - 1]["virtual_cards_drawn"] = int(player_states[owner_id - 1]["virtual_cards_drawn"]) + 1
		"Shiva":
			for idx in range(units.size()):
				var enemy: SimUnit = units[idx]
				if enemy.alive and enemy.current_health > 0 and enemy.owner_id == enemy_id and not enemy.is_face_down and enemy.card_type == int(GameConstantsScript.CardType.HERO):
					if enemy.current_attack < unit.current_attack:
						apply_damage_to_unit(unit_idx, enemy.current_attack, idx, true, false)
						if enemy.alive and unit.alive:
							apply_damage_to_unit(idx, unit.current_attack, unit_idx, true, false)
		"Aesma", "Beng", "Eratemu":
			unit.add_status_bit(STATUS_CHARGE, false)
		"Leviathan":
			var curse_id: int = peek_curse_queue(owner_id)
			for idx in range(units.size()):
				var cand: SimUnit = units[idx]
				if cand.alive and cand.current_health > 0 and cand.owner_id == enemy_id and not cand.is_face_down and cand.card_type == int(GameConstantsScript.CardType.HERO):
					apply_status_to_unit(idx, curse_id, false)
					break
			advance_curse_queue(owner_id, 1)
		"Alardi":
			bonus_value_accum += 3.0
		"Grendel":
			var grendel_victim_idx: int = target_idx
			if grendel_victim_idx < 0:
				# Grendel's Battlecry is mandatory if ANY other face-up Hero exists on board (including allies!).
				var fallback_ally_idx: int = -1
				var fallback_enemy_idx: int = -1
				for cand_idx in range(units.size()):
					if cand_idx == unit_idx:
						continue
					var cand_u: SimUnit = units[cand_idx]
					if cand_u.alive and cand_u.current_health > 0 and not cand_u.is_emperor and not cand_u.is_face_down and cand_u.card_type == int(GameConstantsScript.CardType.HERO):
						if cand_u.owner_id == owner_id and fallback_ally_idx < 0:
							fallback_ally_idx = cand_idx
						elif cand_u.owner_id == enemy_id and fallback_enemy_idx < 0:
							fallback_enemy_idx = cand_idx
				grendel_victim_idx = fallback_ally_idx if fallback_ally_idx >= 0 else fallback_enemy_idx
			if grendel_victim_idx >= 0 and units[grendel_victim_idx].alive and not units[grendel_victim_idx].is_emperor and not units[grendel_victim_idx].is_face_down:
				var self_damage: int = 1 + units[grendel_victim_idx].base_cost
				destroy_unit(grendel_victim_idx, true, true)
				if my_emp_idx >= 0:
					apply_damage_to_unit(my_emp_idx, self_damage, unit_idx, false, false)
		"Legba":
			var stripped_count: int = 0
			for candidate in units:
				if candidate.alive and candidate.current_health > 0 and not candidate.is_face_down and candidate.has_status_bit(STATUS_TAUNT):
					candidate.clear_status_bit(STATUS_TAUNT)
					stripped_count += 1
			if stripped_count > 0:
				var buff_amount: int = stripped_count * 2
				unit.current_attack += buff_amount
				unit.current_health += buff_amount
				unit.max_health += buff_amount
		"Drud":
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].is_face_down:
				apply_status_to_unit(target_idx, STATUS_SEALED, false)
				bonus_value_accum += 3.5
		"Sta Au", "Drug":
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].is_face_down:
				units[target_idx].is_face_down = false
		"Dera Buranka", "Agas":
			var enemy_hand_disrupt: int = int(player_states[enemy_id - 1]["hand_count"])
			var enemy_ap_disrupt: int = mini(OVERALL_MAX_AP, int(player_states[enemy_id - 1]["max_ap"]) + 1)
			if enemy_hand_disrupt >= 2 and enemy_ap_disrupt >= 4:
				bonus_value_accum += 7.5 if enemy_hand_disrupt >= 4 else 5.0
			elif enemy_hand_disrupt >= 2:
				bonus_value_accum += 2.5
		"Asura":
			if my_emp_idx >= 0 and units[my_emp_idx].alive:
				var emp_asura: SimUnit = units[my_emp_idx]
				emp_asura.card_key = "King Ashura"
				emp_asura.base_attack = 3
				emp_asura.current_attack = 3
				emp_asura.base_health = 10
				emp_asura.max_health = 10
				emp_asura.current_health = 10
				emp_asura.temp_attack_bonus = 0
				player_states[owner_id - 1]["emperor_id"] = "King Ashura"
		"Hinoenma":
			player_states[owner_id - 1]["yokotsu_bonus"] = int(player_states[owner_id - 1].get("yokotsu_bonus", 0)) + 1
			for ally_yk in units:
				if ally_yk.alive and ally_yk.owner_id == owner_id and not ally_yk.is_face_down and ally_yk.card_key == "Yo Kotsu":
					ally_yk.current_attack += 1
					ally_yk.current_health += 1
					ally_yk.max_health += 1
		"Nure Onna":
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id and units[target_idx].card_key == "Yo Kotsu":
				var oni_t: SimUnit = units[target_idx]
				oni_t.card_key = "Goriki Oni"
				oni_t.base_attack = 5
				oni_t.current_attack = 5
				oni_t.base_health = 5
				oni_t.max_health = 5
				oni_t.current_health = 5
				oni_t.status_mask = 0
		"Enma":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down:
				units[target_idx].current_health = 1
				units[target_idx].max_health = 1
		"Vanth":
			var other_allied_heroes: int = 0
			for u_idx_v in range(units.size()):
				if u_idx_v == unit_idx:
					continue
				var u_v: SimUnit = units[u_idx_v]
				if u_v.alive and u_v.owner_id == owner_id and not u_v.is_face_down and u_v.card_type == int(GameConstantsScript.CardType.HERO):
					other_allied_heroes += 1
			if other_allied_heroes >= 3:
				unit.current_attack += 3
				unit.current_health += 3
				unit.max_health += 3
		"Aghora":
			var injured_allies_ag: int = 0
			for u_ag in units:
				if u_ag.alive and u_ag.owner_id == owner_id and not u_ag.is_face_down and u_ag.card_type == int(GameConstantsScript.CardType.HERO) and u_ag.current_health < u_ag.max_health:
					injured_allies_ag += 1
			if injured_allies_ag > 0:
				unit.current_attack += injured_allies_ag
				unit.current_health += injured_allies_ag
				unit.max_health += injured_allies_ag
		"Raka":
			if target_idx >= 0 and units[target_idx].alive:
				var injured_allies_rk: int = 0
				for u_rk in units:
					if u_rk.alive and u_rk.owner_id == owner_id and not u_rk.is_face_down and u_rk.current_health < u_rk.max_health:
						injured_allies_rk += 1
				apply_damage_to_unit(target_idx, 1 + injured_allies_rk, unit_idx, false, false)
		"Tunda":
			if my_emp_idx >= 0 and units[my_emp_idx].alive:
				apply_status_to_unit(my_emp_idx, STATUS_SHIELD, false)
		"Aoandon":
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id:
				units[target_idx].current_attack += 2
				units[target_idx].temp_attack_bonus += 2
		"Nurarihyon":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_face_down:
				for yk_idx in range(units.size()):
					if not units[target_idx].alive:
						break
					var yk_u: SimUnit = units[yk_idx]
					if yk_u.alive and yk_u.owner_id == owner_id and not yk_u.is_face_down and yk_u.card_key == "Yo Kotsu":
						var yk_dmg: int = get_effective_attack_damage(yk_u)
						if yk_dmg > 0:
							var def_retal_ok: bool = can_unit_retaliate(yk_u, units[target_idx])
							var def_retal_atk: int = units[target_idx].current_attack
							apply_damage_to_unit(target_idx, yk_dmg, yk_idx, true, false)
							if def_retal_ok and yk_u.alive and units[target_idx].alive and def_retal_atk > 0:
								apply_damage_to_unit(yk_idx, def_retal_atk, target_idx, true, false)
		"Abadon":
			if unit.slot_index >= 0:
				for n_slot_ab in get_orthogonal_neighbors(unit.slot_index):
					var occ_ab: int = slot_occupant[n_slot_ab]
					if occ_ab >= 0:
						var ally_ab: SimUnit = units[occ_ab]
						if ally_ab.alive and ally_ab.owner_id == owner_id and not ally_ab.is_face_down and ally_ab.card_type == int(GameConstantsScript.CardType.HERO):
							ally_ab.status_mask &= ~CURSE_MASK
							ally_ab.current_attack += 1
							ally_ab.current_health += 1
							ally_ab.max_health += 1
		"Belial":
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id and not units[target_idx].is_emperor and units[target_idx].has_any_curse():
				var bel_t: SimUnit = units[target_idx]
				bel_t.card_key = "Demon"
				bel_t.base_attack = 6
				bel_t.current_attack = 6
				bel_t.base_health = 6
				bel_t.max_health = 6
				bel_t.current_health = 6
				bel_t.status_mask = status_bit(STATUS_TAUNT)
		"Beelzebub":
			for bz_idx in range(units.size()):
				if bz_idx == unit_idx:
					continue
				var bz_u: SimUnit = units[bz_idx]
				if bz_u.alive and bz_u.current_health > 0 and not bz_u.is_face_down:
					var bz_dmg: int = 2 if bz_u.has_any_curse() else 1
					apply_damage_to_unit(bz_idx, bz_dmg, unit_idx, false, false)
		"Daagon":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_face_down:
				var cursed_total: int = 0
				for dg_u in units:
					if dg_u.alive and not dg_u.is_face_down and dg_u.has_any_curse():
						cursed_total += 1
				apply_damage_to_unit(target_idx, 1 + cursed_total, unit_idx, false, false)
		"Erzulie Dantor":
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down:
				var ed_src: SimUnit = units[target_idx]
				unit.card_key = ed_src.card_key
				unit.base_cost = ed_src.base_cost
				unit.current_attack = 1
				unit.base_attack = 1
				unit.current_health = 1
				unit.max_health = 1
				unit.base_health = 1
				var ed_val: float = clampf(float(ed_src.base_cost) * 1.1, 2.0, 7.5)
				if BotCardTaggerScript.is_hallucination_priority_copy_target(ed_src.card_key):
					ed_val += 4.0
				bonus_value_accum += ed_val
		"Mastema":
			var mast_victim: int = -1
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == enemy_id and not units[target_idx].is_emperor and not units[target_idx].is_face_down and units[target_idx].current_attack <= 2 and not is_unit_immune_to_destroy(units[target_idx]):
				mast_victim = target_idx
			else:
				var mast_best_score: int = -1
				for m_idx in range(units.size()):
					var m_u: SimUnit = units[m_idx]
					if m_u.alive and m_u.current_health > 0 and m_u.owner_id == enemy_id and not m_u.is_emperor and not m_u.is_face_down and m_u.card_type == int(GameConstantsScript.CardType.HERO) and m_u.current_attack <= 2 and not is_unit_immune_to_destroy(m_u):
						var m_score: int = m_u.current_health * 2 + m_u.base_cost * 3
						if m_score > mast_best_score:
							mast_best_score = m_score
							mast_victim = m_idx
			if mast_victim >= 0:
				destroy_unit(mast_victim, true, true)
		"Buruke":
			var bur_victim: int = -1
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == enemy_id and not units[target_idx].is_emperor and not units[target_idx].is_face_down and units[target_idx].current_attack >= 6 and not is_unit_immune_to_destroy(units[target_idx]):
				bur_victim = target_idx
			else:
				for b_idx in range(units.size()):
					var b_u: SimUnit = units[b_idx]
					if b_u.alive and b_u.current_health > 0 and b_u.owner_id == enemy_id and not b_u.is_emperor and not b_u.is_face_down and b_u.card_type == int(GameConstantsScript.CardType.HERO) and b_u.current_attack >= 6 and not is_unit_immune_to_destroy(b_u):
						bur_victim = b_idx
						break
			if bur_victim >= 0:
				destroy_unit(bur_victim, true, true)
		"Dasa":
			for ds_idx in range(units.size()):
				if ds_idx == unit_idx:
					continue
				var ds_u: SimUnit = units[ds_idx]
				if ds_u.alive and ds_u.current_health > 0 and not ds_u.is_face_down and ds_u.card_type == int(GameConstantsScript.CardType.HERO):
					apply_damage_to_unit(ds_idx, 1, unit_idx, false, false)
		"Ganesa":
			var gan_idx: int = -1
			if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id and not units[target_idx].is_emperor and not units[target_idx].is_face_down:
				gan_idx = target_idx
			else:
				var gan_best_hp: int = 0
				for g_idx in range(units.size()):
					if g_idx == unit_idx:
						continue
					var g_u: SimUnit = units[g_idx]
					if g_u.alive and g_u.owner_id == owner_id and not g_u.is_emperor and not g_u.is_face_down and g_u.card_type == int(GameConstantsScript.CardType.HERO) and g_u.current_health > gan_best_hp:
						gan_best_hp = g_u.current_health
						gan_idx = g_idx
			if gan_idx >= 0:
				apply_damage_to_unit(gan_idx, 1, unit_idx, false, false)
		"Asmodeus":
			var asm_enemy: int = -1
			var asm_ally: int = -1
			for a_idx in range(units.size()):
				if a_idx == unit_idx:
					continue
				var a_u: SimUnit = units[a_idx]
				if a_u.alive and a_u.current_health > 0 and not a_u.is_face_down and a_u.card_type == int(GameConstantsScript.CardType.HERO):
					if a_u.owner_id == enemy_id and asm_enemy < 0:
						asm_enemy = a_idx
					elif a_u.owner_id == owner_id and asm_ally < 0:
						asm_ally = a_idx
			if asm_enemy >= 0:
				apply_status_to_unit(asm_enemy, peek_curse_queue(owner_id), false)
				advance_curse_queue(owner_id, 1)
			if asm_ally >= 0:
				apply_status_to_unit(asm_ally, peek_curse_queue(owner_id), false)
				advance_curse_queue(owner_id, 1)
		"Moloch":
			if not unit.has_status_bit(STATUS_SHIELD):
				unit.add_status_bit(STATUS_SHIELD, false)
			bonus_value_accum += 2.0
		"Adrammelech":
			var converted: int = 0
			for ad_u in units:
				if ad_u.alive and ad_u.owner_id == owner_id and not ad_u.is_face_down and ad_u.has_any_curse():
					if ad_u.has_status_bit(STATUS_BLIND):
						ad_u.add_status_bit(STATUS_SHIELD, false)
					if ad_u.has_status_bit(STATUS_GROUNDED):
						ad_u.add_status_bit(STATUS_INVIS, false)
					ad_u.status_mask &= ~CURSE_MASK
					ad_u.current_attack += 1
					ad_u.current_health += 1
					ad_u.max_health += 1
					converted += 1
			bonus_value_accum += float(converted) * 2.5
		"Orphidon":
			var opp_hand_oph: int = int(player_states[enemy_id - 1]["hand_count"])
			if opp_hand_oph > 0:
				bonus_value_accum += minf(6.0, 2.0 + float(opp_hand_oph) * 0.85)
		"Bali":
			var protected_small: int = 0
			for ba_u in units:
				if ba_u.alive and ba_u.owner_id == owner_id and not ba_u.is_emperor and not ba_u.is_face_down and ba_u.card_type == int(GameConstantsScript.CardType.HERO) and ba_u.base_cost <= 3:
					protected_small += 1
			if my_emp_idx >= 0 and units[my_emp_idx].current_health >= 10:
				bonus_value_accum += 1.5 + float(protected_small) * 1.1
		"Vala":
			if my_emp_idx >= 0:
				var emp_hp_v: int = units[my_emp_idx].current_health
				bonus_value_accum += 4.0 if emp_hp_v <= 14 else 2.2
		"Oitekebori":
			var oi_p: Dictionary = player_states[owner_id - 1]
			var oi_add: int = mini(2, maxi(0, 10 - int(oi_p["hand_count"])))
			oi_p["hand_count"] = int(oi_p["hand_count"]) + oi_add
			bonus_value_accum += float(oi_add) * 1.6
		"Ceremony Ploy":
			var cp_enemies: int = 0
			for cp_u in units:
				if cp_u.alive and cp_u.owner_id == enemy_id and not cp_u.is_face_down:
					cp_enemies += 1
			bonus_value_accum += 2.5 + float(cp_enemies) * 0.8
		"Kurozuka":
			var has_dr_target: bool = false
			for kz_idx in range(units.size()):
				if kz_idx == unit_idx:
					continue
				var kz_u: SimUnit = units[kz_idx]
				if kz_u.alive and not kz_u.is_emperor and not kz_u.is_face_down and kz_u.card_type == int(GameConstantsScript.CardType.HERO):
					has_dr_target = true
					break
			if has_dr_target:
				bonus_value_accum += 2.5
		"Ispusteke":
			var tear_target_idx: int = -1
			if target_idx >= 0 and units[target_idx].alive and not units[target_idx].is_emperor and not units[target_idx].is_face_down and units[target_idx].card_type == int(GameConstantsScript.CardType.HERO):
				tear_target_idx = target_idx
			else:
				tear_target_idx = unit_idx
			if tear_target_idx >= 0 and units[tear_target_idx].alive and not units[tear_target_idx].is_emperor and units[tear_target_idx].card_type == int(GameConstantsScript.CardType.HERO):
				equip_artifact_on_unit(tear_target_idx, "Tear", 0, 0, 0, 0)
		_:
			apply_generic_tagged_battlecry_effect(unit_idx, owner_id, enemy_id, target_idx, my_emp_idx, enemy_emp_idx, fallback_bonus)


func apply_generic_tagged_battlecry_effect(
	unit_idx: int,
	owner_id: int,
	enemy_id: int,
	target_idx: int,
	my_emp_idx: int,
	enemy_emp_idx: int,
	fallback_bonus: float
) -> void:
	var unit: SimUnit = units[unit_idx]
	var profile: Dictionary = BotCardTaggerScript.get_profile_by_id(unit.card_key)
	var tags: int = int(profile.get("tags", 0))
	var handled: bool = false

	if (tags & BotCardTaggerScript.TAG_CHARGE) != 0:
		unit.add_status_bit(STATUS_CHARGE, false)
		handled = true

	# Force-attack battlecry (e.g., Nurarihyon: all allied Yo Kotsu attack target)
	if bool(profile.get("is_force_attack", false)) and target_idx >= 0 and units[target_idx].alive:
		for ally_idx in range(units.size()):
			var ally: SimUnit = units[ally_idx]
			if not ally.alive or ally.owner_id != owner_id or ally.is_face_down or ally_idx == unit_idx:
				continue
			if ally.card_key == "Yo Kotsu" or (ally.card_type == int(GameConstantsScript.CardType.HERO) and ally.base_cost <= 1):
				if units[target_idx].alive:
					apply_damage_to_unit(target_idx, maxi(0, ally.current_attack), ally_idx, true, false)
		handled = true

	# Set HP to low value (e.g., Enma: set_hp(t, 1))
	if bool(profile.get("is_set_hp_low", false)) and target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == enemy_id and not units[target_idx].is_emperor:
		units[target_idx].current_health = mini(units[target_idx].current_health, 1)
		units[target_idx].max_health = mini(units[target_idx].max_health, 1)
		handled = true

	# Ally transform battlecry (e.g., Nure Onna: transform Yo Kotsu -> Goriki Oni)
	if bool(profile.get("is_transform_ally", false)) and target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id:
		var t_id: String = str(profile.get("transform_target_id", ""))
		var t_prof: Dictionary = BotCardTaggerScript.get_profile_by_id(t_id) if not t_id.is_empty() else {}
		var new_atk: int = maxi(4, int(t_prof.get("attack", 5)))
		var new_hp: int = maxi(4, int(t_prof.get("health", 5)))
		units[target_idx].card_key = t_id if not t_id.is_empty() else units[target_idx].card_key
		units[target_idx].current_attack = new_atk
		units[target_idx].current_health = new_hp
		units[target_idx].max_health = new_hp
		handled = true

	# Permanent token buff battlecry (e.g., Hinoenma)
	if (tags & BotCardTaggerScript.TAG_TOKEN_BUFF) != 0:
		var b_atk: int = maxi(1, int(profile.get("buff_attack", 1)))
		var b_hp: int = maxi(1, int(profile.get("buff_health", 1)))
		for ally in units:
			if ally.alive and ally.owner_id == owner_id and not ally.is_face_down and ally.card_key == "Yo Kotsu":
				ally.current_attack += b_atk
				ally.current_health += b_hp
				ally.max_health += b_hp
		bonus_value_accum += 5.5
		handled = true

	# Token summon battlecry (e.g., Umibozu, Tenjokudari)
	if (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		var s_id: String = str(profile.get("summon_id", ""))
		var s_count: int = maxi(1, int(profile.get("summon_count", 1)))
		var token_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(s_id) if not s_id.is_empty() else {}
		var t_atk: int = maxi(1, int(token_profile.get("attack", 1)))
		var t_hp: int = maxi(1, int(token_profile.get("health", 1)))
		var t_cost: int = maxi(1, int(token_profile.get("ap_cost", 1)))
		for _i in range(s_count):
			var empty_slot: int = find_first_empty_slot_near(unit_idx)
			if empty_slot < 0:
				break
			spawn_synthetic_unit(s_id if not s_id.is_empty() else "Token", owner_id, empty_slot, t_atk, t_hp, 0, false, int(GameConstantsScript.CardType.HERO), 1, 1, t_cost)
			handled = true

	# Damage battlecry
	if (tags & BotCardTaggerScript.TAG_DAMAGE_REMOVAL) != 0 and not bool(profile.get("is_force_attack", false)):
		var dmg_val: int = maxi(1, int(profile.get("damage_amount", 1)))
		if target_idx >= 0 and units[target_idx].alive:
			apply_damage_to_unit(target_idx, dmg_val, unit_idx, false, false)
			handled = true
		elif (tags & BotCardTaggerScript.TAG_FACE_BURN) != 0 and enemy_emp_idx >= 0:
			apply_damage_to_unit(enemy_emp_idx, dmg_val, unit_idx, false, false)
			handled = true

	# Hard removal battlecry
	if (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0 and not bool(profile.get("is_transform_ally", false)):
		if target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == enemy_id and not units[target_idx].is_emperor and not is_unit_immune_to_destroy(units[target_idx]):
			destroy_unit(target_idx, true, true)
			handled = true

	# Heal battlecry
	if (tags & BotCardTaggerScript.TAG_HEAL) != 0 and not bool(profile.get("is_set_hp_low", false)):
		var heal_amt: int = maxi(2, int(profile.get("heal_amount", 2)))
		var h_idx: int = target_idx if (target_idx >= 0 and units[target_idx].owner_id == owner_id) else my_emp_idx
		if h_idx >= 0:
			heal_unit(h_idx, heal_amt)
			handled = true

	# Buff battlecry
	if (tags & (BotCardTaggerScript.TAG_BUFF_ATTACK | BotCardTaggerScript.TAG_BUFF_HEALTH)) != 0 and (tags & BotCardTaggerScript.TAG_TOKEN_BUFF) == 0:
		var b_atk: int = int(profile.get("buff_attack", 0))
		var b_hp: int = int(profile.get("buff_health", 0))
		var is_temp: bool = bool(profile.get("is_temporary_buff", false))
		if bool(profile.get("is_board_buff", false)):
			for ally in units:
				if ally.alive and ally.owner_id == owner_id and not ally.is_face_down and ally.card_type == int(GameConstantsScript.CardType.HERO):
					ally.current_attack += b_atk
					if is_temp:
						ally.temp_attack_bonus += b_atk
					ally.current_health += b_hp
					ally.max_health += b_hp
			handled = true
		elif (tags & BotCardTaggerScript.TAG_EMPEROR_BUFF) != 0 and my_emp_idx >= 0:
			units[my_emp_idx].current_attack += b_atk
			if is_temp:
				units[my_emp_idx].temp_attack_bonus += b_atk
			units[my_emp_idx].current_health += b_hp
			units[my_emp_idx].max_health += b_hp
			handled = true
		elif target_idx >= 0 and units[target_idx].alive and units[target_idx].owner_id == owner_id:
			units[target_idx].current_attack += b_atk
			if is_temp:
				units[target_idx].temp_attack_bonus += b_atk
			units[target_idx].current_health += b_hp
			units[target_idx].max_health += b_hp
			handled = true
		elif bool(profile.get("is_self_buff", false)):
			var min_allies: int = int(profile.get("self_buff_min_allies", 0))
			var other_allies: int = maxi(0, count_allied_heroes(owner_id) - 1)
			if min_allies <= 0 or other_allies >= min_allies:
				unit.current_attack += b_atk
				if is_temp:
					unit.temp_attack_bonus += b_atk
				unit.current_health += b_hp
				unit.max_health += b_hp
			handled = true

	# Draw / add_to_hand battlecry (e.g., Oitekebori)
	if (tags & BotCardTaggerScript.TAG_DRAW) != 0:
		var draw_n: int = maxi(1, int(profile.get("draw_amount", 1)))
		var p_dict: Dictionary = player_states[owner_id - 1]
		p_dict["hand_count"] = mini(10, int(p_dict["hand_count"]) + draw_n)
		p_dict["virtual_cards_drawn"] = int(p_dict["virtual_cards_drawn"]) + draw_n
		handled = true

	# Deathrattle copy/grant battlecry (e.g., Kurozuka)
	if bool(profile.get("is_grant_deathrattle", false)):
		bonus_value_accum += 3.5
		handled = true

	if not handled and fallback_bonus > 0.0:
		bonus_value_accum += fallback_bonus * 0.3


func count_allied_heroes(owner_id: int) -> int:
	var count: int = 0
	for u in units:
		if u.alive and u.owner_id == owner_id and not u.is_face_down and u.card_type == int(GameConstantsScript.CardType.HERO):
			count += 1
	return count


func count_allied_tokens_or_heroes(owner_id: int, preferred_key: String) -> int:
	var count: int = 0
	for u in units:
		if u.alive and u.owner_id == owner_id and not u.is_face_down and u.card_type == int(GameConstantsScript.CardType.HERO):
			if preferred_key.is_empty() or u.card_key == preferred_key:
				count += 1
	return count


func find_highest_cost_enemy_hero_index(enemy_id: int) -> int:
	var best_idx: int = -1
	var best_val: int = -1
	for idx in range(units.size()):
		var u: SimUnit = units[idx]
		if u.alive and u.owner_id == enemy_id and not u.is_emperor and u.card_type == int(GameConstantsScript.CardType.HERO):
			var score: int = u.base_cost * 3 + u.current_attack + u.current_health
			if score > best_val:
				best_val = score
				best_idx = idx
	return best_idx


func find_first_empty_slot_near(anchor_unit_idx: int) -> int:
	if anchor_unit_idx >= 0 and anchor_unit_idx < units.size():
		var anchor_slot: int = units[anchor_unit_idx].slot_index
		if anchor_slot >= 0:
			for n_slot in get_orthogonal_neighbors(anchor_slot):
				if slot_occupant[n_slot] == -1:
					return n_slot
	for slot_idx in range(slot_occupant.size()):
		if slot_occupant[slot_idx] == -1:
			return slot_idx
	return -1


func advance_to_opponent_turn(ending_player_id: int) -> void:
	# 1. Deterministic end-of-turn triggers (Elel, Puadotaci, Lucifer, Belphegor, King Ashura, Spirit Liberation)
	for idx in range(units.size()):
		var unit: SimUnit = units[idx]
		if not unit.alive or unit.current_health <= 0 or unit.owner_id != ending_player_id:
			continue
		if unit.end_of_turn_self_damage > 0:
			var self_dmg_eot: int = unit.end_of_turn_self_damage
			unit.end_of_turn_self_damage = 0
			apply_damage_to_unit(idx, self_dmg_eot, -1, false, false)
			if not unit.alive:
				continue
		if unit.is_face_down:
			continue
		if unit.card_key == "Elel":
			var best_inner_ally_idx: int = -1
			for ally_idx in range(units.size()):
				var ally: SimUnit = units[ally_idx]
				if ally.alive and not ally.is_face_down and ally.owner_id == ending_player_id and is_inner_ring_slot(ally.slot_index):
					if ally.current_health < ally.max_health:
						best_inner_ally_idx = ally_idx
						break
					if best_inner_ally_idx < 0:
						best_inner_ally_idx = ally_idx
			if best_inner_ally_idx >= 0:
				heal_unit(best_inner_ally_idx, 4)
			for enemy_idx in range(units.size()):
				var enemy: SimUnit = units[enemy_idx]
				if enemy.alive and not enemy.is_face_down and enemy.owner_id != ending_player_id and not is_inner_ring_slot(enemy.slot_index):
					apply_damage_to_unit(enemy_idx, 4, idx, false, false)
					break
		elif unit.card_key == "Puadotaci":
			if unit.current_health < unit.max_health:
				heal_unit(idx, unit.max_health - unit.current_health)
		elif unit.card_key == "Lucifer":
			unit.current_attack += 1
			unit.current_health += 1
			unit.max_health += 1
		elif unit.card_key == "Belphegor":
			var bel_emp_idx: int = get_emperor_unit_index(ending_player_id)
			if bel_emp_idx >= 0:
				heal_unit(bel_emp_idx, 1)
		elif unit.card_key == "King Ashura" and unit.slot_index >= 0:
			for ka_slot in get_orthogonal_neighbors(unit.slot_index):
				var ka_occ: int = slot_occupant[ka_slot]
				if ka_occ >= 0 and units[ka_occ].alive and units[ka_occ].owner_id != ending_player_id and not units[ka_occ].is_face_down:
					apply_damage_to_unit(ka_occ, 3, idx, false, false)
					break
		elif unit.card_key == "Etemmu" and unit.slot_index >= 0:
			var etemmu_target_idx: int = -1
			var etemmu_target_hp: int = -1
			for e_idx in range(units.size()):
				var eu: SimUnit = units[e_idx]
				if eu.alive and eu.current_health > 0 and eu.owner_id != ending_player_id and not eu.is_face_down and eu.slot_index >= 0:
					if eu.current_health > etemmu_target_hp:
						etemmu_target_hp = eu.current_health
						etemmu_target_idx = e_idx
			if etemmu_target_idx >= 0:
				var etemmu_dist: int = compute_grid_distance(unit.slot_index, units[etemmu_target_idx].slot_index)
				var etemmu_dmg: int = clampi(etemmu_dist, 1, 2)
				apply_damage_to_unit(etemmu_target_idx, etemmu_dmg, idx, false, false)
		elif unit.card_key == "Barren Bones" and unit.slot_index >= 0:
			var bb_bonus: int = int(player_states[ending_player_id - 1].get("yokotsu_bonus", 0))
			for bb_slot in get_orthogonal_neighbors(unit.slot_index):
				if slot_occupant[bb_slot] == -1:
					spawn_synthetic_unit("Yo Kotsu", ending_player_id, bb_slot, 1 + bb_bonus, 1 + bb_bonus, 0, false, int(GameConstantsScript.CardType.HERO), 1, 1, 1)
					break
		elif unit.card_key == "Hone Onna":
			var ho_p: Dictionary = player_states[ending_player_id - 1]
			if int(ho_p["hand_count"]) < 10:
				ho_p["hand_count"] = int(ho_p["hand_count"]) + 1
				bonus_value_accum += 1.6
		elif unit.card_key == "Katakirauwa" and unit.slot_index >= 0:
			var kk_slot: int = unit.slot_index
			destroy_unit(idx, true)
			for kk_n in get_orthogonal_neighbors(kk_slot):
				var kk_occ: int = slot_occupant[kk_n]
				if kk_occ >= 0 and units[kk_occ].alive and units[kk_occ].owner_id != ending_player_id and not units[kk_occ].is_face_down:
					apply_damage_to_unit(kk_occ, 1, -1, false, false)

	# Reset per-turn tracking counters on turn end
	faceup_heroes_played_this_turn = 0
	cursed_by_skill_this_turn.clear()
	for unit_reset in units:
		if unit_reset.alive:
			unit_reset.summoned_this_turn = false

	# 2. Clear temporary end-of-turn buffs/statuses belonging to ending player
	for unit in units:
		if not unit.alive:
			continue
		if unit.owner_id == ending_player_id:
			if unit.temp_attack_bonus != 0:
				unit.current_attack = maxi(0, unit.current_attack - unit.temp_attack_bonus)
				unit.temp_attack_bonus = 0
			if unit.artifact_name == "Insane Contract":
				unit.artifact_name = ""
				unit.artifact_attack = 0
				unit.artifact_health = 0
				unit.artifact_turns = 0
			elif unit.artifact_name != "" and unit.artifact_turns > 0:
				unit.artifact_turns -= 1
				if unit.artifact_turns <= 0:
					unit.artifact_name = ""
					unit.artifact_attack = 0
					unit.artifact_health = 0
					unit.artifact_bonus_attacks = 0
			if unit.temp_status_mask != 0:
				unit.status_mask &= ~unit.temp_status_mask
				unit.temp_status_mask = 0

	# 3. Switch active player, refill AP, and refresh opponent units
	var next_player_id: int = get_enemy_id(ending_player_id)
	active_player_id = next_player_id
	var next_p: Dictionary = player_states[next_player_id - 1]
	next_p["max_ap"] = mini(OVERALL_MAX_AP, int(next_p["max_ap"]) + 1)
	next_p["current_ap"] = int(next_p["max_ap"])
	next_p["emperor_skill_used"] = false
	next_p["has_used_extra_draw"] = false
	if int(next_p["deck_count"]) > 0:
		next_p["deck_count"] = int(next_p["deck_count"]) - 1
		next_p["hand_count"] = int(next_p["hand_count"]) + 1

	for unit in units:
		if not unit.alive or unit.owner_id != next_player_id:
			continue
		unit.has_flipped_up_this_turn = false
		if unit.is_face_down:
			unit.can_flip = not unit.has_status_bit(STATUS_SEALED)
			unit.can_move = not (unit.has_status_bit(STATUS_GROUNDED) or unit.has_status_bit(STATUS_PARALYZED) or unit.has_status_bit(STATUS_SLUMBER) or unit.has_status_bit(STATUS_CANNOT_MOVE))
			unit.can_attack = false
			unit.attacks_remaining = 0
		else:
			unit.can_flip = false
			unit.can_move = not (unit.has_status_bit(STATUS_GROUNDED) or unit.has_status_bit(STATUS_PARALYZED) or unit.has_status_bit(STATUS_SLUMBER) or unit.has_status_bit(STATUS_CANNOT_MOVE))
			unit.can_attack = not (unit.has_status_bit(STATUS_BLIND) or unit.has_status_bit(STATUS_PARALYZED) or unit.has_status_bit(STATUS_SLUMBER) or unit.has_status_bit(STATUS_CANNOT_ATTACK))
			unit.attacks_remaining = (maxi(1, unit.attacks_per_turn) + maxi(0, unit.artifact_bonus_attacks)) if unit.can_attack else 0
