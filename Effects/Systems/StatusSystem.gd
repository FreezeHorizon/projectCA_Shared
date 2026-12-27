class_name StatusSystem
extends RefCounted

## Manages unit statuses/buffs, durations, and Lost Paradise's 4-status queue.

const CURSE_STATUSES := [
	GameConstants.StatusType.BLINDNESS,
	GameConstants.StatusType.GROUNDED,
	GameConstants.StatusType.PARALYZED,
	GameConstants.StatusType.SLUMBER,
]

## Backwards-compatible alias for the 4 Lost Paradise Curses.
const NEGATIVE_STATUSES := CURSE_STATUSES

## All negative statuses / debuffs (the 4 Curses + Silence + Crippled + Sealed + Cannot Move).
const DEBUFF_STATUSES := [
	GameConstants.StatusType.BLINDNESS,
	GameConstants.StatusType.GROUNDED,
	GameConstants.StatusType.PARALYZED,
	GameConstants.StatusType.SLUMBER,
	GameConstants.StatusType.SILENCED,
	GameConstants.StatusType.CRIPPLED,
	GameConstants.StatusType.SEALED,
	GameConstants.StatusType.CANNOT_MOVE,
]

# { card: { StatusType: { "duration": int, "owner": int, "magnitude": int } } }
var _unit_statuses: Dictionary = {}

# { player_id: { "order": Array[StatusType], "index": int } }
var _lp_queues: Dictionary = {}
# Tracks whether a player has executed a queue-driven effect (e.g., "random status")
var _curse_queue_used_by_player: Dictionary = {}

var effect_manager: Variant = null


func set_lp_queue(player_id: int, order: Array) -> void:
	var typed_order: Array = []
	for s in order:
		typed_order.append(s)
	if typed_order.is_empty():
		typed_order = NEGATIVE_STATUSES.duplicate()
	_lp_queues[player_id] = {"order": typed_order, "index": 0}
	_curse_queue_used_by_player[player_id] = false


func peek_lp_queue(player_id: int, offset: int = 0) -> GameConstants.StatusType:
	if not _lp_queues.has(player_id):
		set_lp_queue(player_id, NEGATIVE_STATUSES)
	var q: Dictionary = _lp_queues[player_id]
	var order: Array = q["order"]
	if order.is_empty():
		return GameConstants.StatusType.NONE
	return order[posmod(int(q["index"]) + offset, order.size())]


func get_player_curse_queue_snapshot(player_id: int) -> Dictionary:
	if not _lp_queues.has(player_id):
		set_lp_queue(player_id, NEGATIVE_STATUSES)
	var queue_state: Dictionary = _lp_queues[player_id]
	var raw_order: Array = queue_state["order"]
	var order_ids: Array[int] = []
	for status_entry in raw_order:
		order_ids.append(int(status_entry))
	return {
		"order": order_ids,
		"index": int(queue_state["index"]),
		"has_been_used": bool(_curse_queue_used_by_player.get(player_id, false)),
	}


func advance_lp_queue(player_id: int, steps: int = 1) -> GameConstants.StatusType:
	if not _lp_queues.has(player_id):
		set_lp_queue(player_id, NEGATIVE_STATUSES)
	var q: Dictionary = _lp_queues[player_id]
	var order: Array = q["order"]
	if order.is_empty():
		return GameConstants.StatusType.NONE
	_curse_queue_used_by_player[player_id] = true
	q["index"] = posmod(int(q["index"]) + steps, order.size())
	return order[q["index"]]


func apply_status(
	unit: BaseCard,
	status: GameConstants.StatusType,
	duration: int = GameConstants.EffectDuration.PERMANENT,
	magnitude: int = 1,
	effect_context: EffectContext = null
) -> bool:
	if not is_instance_valid(unit) or status == GameConstants.StatusType.NONE:
		return false

	if is_curse(status) and has_status(unit, GameConstants.StatusType.CURSE_IMMUNE):
		return false

	if is_debuff(status) and has_status(unit, GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE):
		return false

	if status == GameConstants.StatusType.SILENCED:
		# Silence turns a unit into a pure statstick: strip all other keywords/statuses,
		# restore default 1-tile move/attack/retaliate, and clear passive damage auras.
		_unit_statuses[unit] = {}
		unit.current_move_range = 1
		unit.current_attack_range = 1
		unit.can_retaliate = true
		if effect_manager != null and effect_manager.damage_system != null:
			effect_manager.damage_system.clear_redirections_for(unit)
			effect_manager.damage_system.clear_min_hp_clamps_from(unit)
			effect_manager.damage_system.clear_dodge_auras_from(unit)

	if not _unit_statuses.has(unit):
		_unit_statuses[unit] = {}

	var owner_pid := effect_context.owner_player_id if effect_context != null else (1 if unit.is_player_card else 2)
	_unit_statuses[unit][status] = {
		"duration": duration,
		"owner": owner_pid,
		"magnitude": magnitude,
	}

	if status == GameConstants.StatusType.SILENCED and effect_manager != null and effect_manager.has_method("refresh_continuous_auras"):
		effect_manager.refresh_continuous_auras()

	if effect_manager != null and effect_context != null and is_curse(status):
		effect_manager.notify_status_applied(unit, status, effect_context)
	return true


func remove_status(unit: BaseCard, status: GameConstants.StatusType, effect_context: EffectContext = null) -> bool:
	if not _unit_statuses.has(unit):
		return false
	var statuses: Dictionary = _unit_statuses[unit]
	if not statuses.has(status):
		return false
	statuses.erase(status)
	if status == GameConstants.StatusType.SILENCED and effect_manager != null and effect_manager.has_method("refresh_continuous_auras"):
		effect_manager.refresh_continuous_auras()
	if effect_manager != null and effect_context != null:
		effect_manager.notify_status_lost(unit, status, effect_context)
	return true


func remove_all_curses(unit: BaseCard, effect_context: EffectContext = null) -> int:
	var removed := 0
	for curse in CURSE_STATUSES:
		if remove_status(unit, curse, effect_context):
			removed += 1
	return removed


func remove_all_negative_statuses(unit: BaseCard, effect_context: EffectContext = null) -> int:
	var removed := 0
	for debuff in DEBUFF_STATUSES:
		if remove_status(unit, debuff, effect_context):
			removed += 1
	return removed


func clear_temporary_on_flip_down(unit: BaseCard) -> void:
	if not _unit_statuses.has(unit):
		return
	var statuses: Dictionary = _unit_statuses[unit]
	var to_remove: Array = []
	for s in statuses.keys():
		if not is_negative_status(s):
			to_remove.append(s)
	for s in to_remove:
		statuses.erase(s)


func clear_unit(unit: BaseCard) -> void:
	_unit_statuses.erase(unit)


func tick_turn_end(ending_player_id: int) -> void:
	for unit in _unit_statuses.keys():
		if not is_instance_valid(unit):
			_unit_statuses.erase(unit)
			continue
		var statuses: Dictionary = _unit_statuses[unit]
		var to_remove: Array = []
		for s in statuses.keys():
			var info: Dictionary = statuses[s]
			var remaining_duration: int = info["duration"]
			if remaining_duration == GameConstants.EffectDuration.UNTIL_END_OF_TURN and info["owner"] == ending_player_id:
				to_remove.append(s)
			elif remaining_duration >= 2 and info["owner"] == ending_player_id:
				info["duration"] = remaining_duration - 1
				if info["duration"] <= 0:
					to_remove.append(s)
		for s in to_remove:
			remove_status(unit, s, null)


func tick_turn_start(starting_player_id: int) -> void:
	for unit in _unit_statuses.keys():
		if not is_instance_valid(unit):
			_unit_statuses.erase(unit)
			continue
		var statuses: Dictionary = _unit_statuses[unit]
		var to_remove: Array = []
		for s in statuses.keys():
			var info: Dictionary = statuses[s]
			if info["duration"] == GameConstants.EffectDuration.UNTIL_NEXT_TURN and info["owner"] == starting_player_id:
				to_remove.append(s)
		for s in to_remove:
			remove_status(unit, s, null)


func has_status(unit: BaseCard, status: GameConstants.StatusType) -> bool:
	if _unit_statuses.has(unit):
		return _unit_statuses[unit].has(status)
	if not OS.has_feature("server") and is_instance_valid(unit) and "synced_status_ids" in unit:
		return unit.synced_status_ids.has(int(status))
	return false


func get_status_magnitude(unit: BaseCard, status: GameConstants.StatusType, default_value: int = 100) -> int:
	if not has_status(unit, status):
		return default_value
	return int(_unit_statuses[unit][status].get("magnitude", default_value))


func get_status_entry(unit: BaseCard, status: GameConstants.StatusType) -> Dictionary:
	if _unit_statuses.has(unit) and _unit_statuses[unit].has(status):
		return (_unit_statuses[unit][status] as Dictionary).duplicate()
	return {}


func set_status_owner(unit: BaseCard, status: GameConstants.StatusType, owner_player_id: int) -> void:
	if _unit_statuses.has(unit) and _unit_statuses[unit].has(status):
		_unit_statuses[unit][status]["owner"] = owner_player_id


func convert_debuffs(unit: BaseCard, effect_context: EffectContext = null) -> int:
	if not is_instance_valid(unit):
		return 0
	var converted_count := 0
	if remove_status(unit, GameConstants.StatusType.PARALYZED, effect_context):
		unit.current_move_range = maxi(unit.current_move_range, 2)
		converted_count += 1
	if remove_status(unit, GameConstants.StatusType.SLUMBER, effect_context):
		unit.current_attack_range = maxi(unit.current_attack_range, 2)
		converted_count += 1
	if remove_status(unit, GameConstants.StatusType.GROUNDED, effect_context):
		apply_status(unit, GameConstants.StatusType.INVISIBILITY, GameConstants.EffectDuration.PERMANENT, 1, effect_context)
		converted_count += 1
	if remove_status(unit, GameConstants.StatusType.BLINDNESS, effect_context):
		apply_status(unit, GameConstants.StatusType.SACRED_SHIELD, GameConstants.EffectDuration.PERMANENT, 1, effect_context)
		converted_count += 1
	return converted_count


func has_any_status(unit: BaseCard) -> bool:
	if _unit_statuses.has(unit) and not _unit_statuses[unit].is_empty():
		return true
	if not OS.has_feature("server") and is_instance_valid(unit) and "synced_status_ids" in unit:
		return not unit.synced_status_ids.is_empty()
	return false


func get_first_active_curse(unit: BaseCard) -> GameConstants.StatusType:
	for curse in CURSE_STATUSES:
		if has_status(unit, curse):
			return curse
	return GameConstants.StatusType.NONE


static func get_curse_card_id_for_status(status: GameConstants.StatusType) -> String:
	match status:
		GameConstants.StatusType.PARALYZED:
			return "Curse: Paralysis"
		GameConstants.StatusType.SLUMBER:
			return "Curse: Slumber"
		GameConstants.StatusType.GROUNDED:
			return "Curse: Grounded"
		GameConstants.StatusType.BLINDNESS:
			return "Curse: Blind"
		_:
			return "Curse"


func has_curse(unit: BaseCard) -> bool:
	for curse in CURSE_STATUSES:
		if has_status(unit, curse):
			return true
	return false


func get_active_curse_count(unit: BaseCard) -> int:
	var total: int = 0
	for curse in CURSE_STATUSES:
		if has_status(unit, curse):
			total += 1
	return total


func has_debuff(unit: BaseCard) -> bool:
	for debuff in DEBUFF_STATUSES:
		if has_status(unit, debuff):
			return true
	return false


func has_negative_status(unit: BaseCard) -> bool:
	return has_debuff(unit)


func is_negative_status(status: GameConstants.StatusType) -> bool:
	return is_debuff(status)


static func is_curse(status: GameConstants.StatusType) -> bool:
	return CURSE_STATUSES.has(status)


static func is_debuff(status: GameConstants.StatusType) -> bool:
	return DEBUFF_STATUSES.has(status)


func can_unit_move(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	if has_status(unit, GameConstants.StatusType.CANNOT_MOVE) and not has_status(unit, GameConstants.StatusType.SILENCED):
		return false
	if has_status(unit, GameConstants.StatusType.GROUNDED):
		return false
	if has_status(unit, GameConstants.StatusType.PARALYZED):
		return false
	if has_status(unit, GameConstants.StatusType.SLUMBER):
		return false
	return unit.can_perform_action(BaseCard.ActionType.MOVE)


func can_unit_flip(unit: BaseCard) -> bool:
	if not is_instance_valid(unit) or not unit.is_face_down:
		return false
	if has_status(unit, GameConstants.StatusType.SEALED):
		return false
	return unit.can_perform_action(BaseCard.ActionType.FLIP)


func can_unit_attack(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	if has_status(unit, GameConstants.StatusType.CANNOT_ATTACK) and not has_status(unit, GameConstants.StatusType.SILENCED):
		return false
	if has_status(unit, GameConstants.StatusType.BLINDNESS):
		return false
	if has_status(unit, GameConstants.StatusType.PARALYZED):
		return false
	if has_status(unit, GameConstants.StatusType.SLUMBER):
		return false
	return unit.can_perform_action(BaseCard.ActionType.ATTACK)


func has_charge(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	return has_status(unit, GameConstants.StatusType.CHARGE) and not has_status(unit, GameConstants.StatusType.SILENCED)


func apply_charge_if_eligible(unit: BaseCard, trigger_source: GameConstants.TriggerSource = GameConstants.TriggerSource.PLAYER_CHOICE) -> bool:
	if not is_instance_valid(unit) or unit.is_face_down:
		return false
	if trigger_source != GameConstants.TriggerSource.PLAYER_CHOICE:
		return false
	if not has_charge(unit):
		return false
	unit.has_move_action_available = true
	unit.has_attack_action_available = true
	unit._reset_action_visuals()
	return true


func can_use_emperor_skill(emperor: BaseCard) -> bool:
	if not is_instance_valid(emperor) or not emperor.is_emperor_card:
		return false
	if has_status(emperor, GameConstants.StatusType.PARALYZED):
		return false
	if has_status(emperor, GameConstants.StatusType.SLUMBER):
		return false
	return true


func is_spell_targetable(unit: BaseCard, allow_face_down: bool = false) -> bool:
	if not is_instance_valid(unit):
		return false
	if unit.is_face_down and not allow_face_down:
		return false
	if has_status(unit, GameConstants.StatusType.INVISIBILITY):
		return false
	if has_status(unit, GameConstants.StatusType.UNTARGETABLE):
		return false
	return true


func is_attack_targetable(unit: BaseCard, attacker: BaseCard = null) -> bool:
	if not is_instance_valid(unit):
		return false
	if has_status(unit, GameConstants.StatusType.INVISIBILITY):
		if is_instance_valid(attacker) and has_status(attacker, GameConstants.StatusType.IGNORE_INVISIBILITY):
			return true
		return false
	return true


func can_unit_retaliate(attacker: BaseCard, defender: BaseCard, ignore_range: bool = false) -> bool:
	if not is_instance_valid(defender) or not defender.can_retaliate:
		return false
	if has_status(defender, GameConstants.StatusType.INVISIBILITY):
		return false
	if is_instance_valid(attacker) and has_status(attacker, GameConstants.StatusType.IGNORE_RETALIATION):
		return false
	if not ignore_range and is_instance_valid(attacker) and attacker.card_is_in_slot != null and defender.card_is_in_slot != null:
		var temp_context := EffectContext.new()
		var dist := temp_context.get_manhattan_distance(attacker.card_is_in_slot, defender.card_is_in_slot)
		if dist > defender.current_attack_range:
			return false
	return true


func get_valid_attack_targets(attacker: BaseCard, game_board: Variant) -> Array:
	if not is_instance_valid(attacker) or attacker.is_face_down:
		return []
	if attacker.card_type_enum == GameConstants.CardType.PLOY:
		return []
	if not can_unit_attack(attacker):
		return []
	if attacker.card_is_in_slot == null or game_board == null:
		return []

	var temp_context := EffectContext.new()
	temp_context.game_board = game_board
	var attacker_owner := attacker.get_owner_player_id()
	var in_range_enemies: Array = []
	var taunt_enemies: Array = []

	for unit in temp_context.get_all_board_units():
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		if unit.get_owner_player_id() == attacker_owner:
			continue
		if not is_attack_targetable(unit, attacker):
			continue
		if unit.card_is_in_slot == null:
			continue
		var distance := temp_context.get_manhattan_distance(attacker.card_is_in_slot, unit.card_is_in_slot)
		if distance <= 0 or distance > attacker.current_attack_range:
			continue
		in_range_enemies.append(unit)
		if not unit.is_face_down and has_status(unit, GameConstants.StatusType.TAUNT):
			taunt_enemies.append(unit)

	if has_status(attacker, GameConstants.StatusType.IGNORE_TAUNT):
		return in_range_enemies
	if not taunt_enemies.is_empty():
		return taunt_enemies
	return in_range_enemies


func wake_on_damage(unit: BaseCard, effect_context: EffectContext = null) -> bool:
	return remove_status(unit, GameConstants.StatusType.SLUMBER, effect_context)


func get_active_status_ids(unit: BaseCard) -> Array[int]:
	var active_ids: Array[int] = []
	if not _unit_statuses.has(unit):
		return active_ids
	var statuses: Dictionary = _unit_statuses[unit]
	for status_key in statuses.keys():
		active_ids.append(int(status_key))
	return active_ids


func get_sealed_layer_count(unit: BaseCard) -> int:
	if not has_status(unit, GameConstants.StatusType.SEALED):
		return 0
	var entry := get_status_entry(unit, GameConstants.StatusType.SEALED)
	var dur: int = int(entry.get("duration", GameConstants.EffectDuration.UNTIL_NEXT_TURN))
	if dur == GameConstants.EffectDuration.PERMANENT or dur >= 2:
		return 2
	return 1
