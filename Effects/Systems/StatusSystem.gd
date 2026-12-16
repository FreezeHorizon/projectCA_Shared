class_name StatusSystem
extends RefCounted

## Manages unit statuses/buffs, durations, and Lost Paradise's 4-status queue.

const NEGATIVE_STATUSES := [
	GameConstants.StatusType.BLINDNESS,
	GameConstants.StatusType.GROUNDED,
	GameConstants.StatusType.PARALYZED,
	GameConstants.StatusType.SLEEPING,
]

# { card: { StatusType: { "duration": int, "owner": int, "magnitude": int } } }
var _unit_statuses: Dictionary = {}

# { player_id: { "order": Array[StatusType], "index": int } }
var _lp_queues: Dictionary = {}

var effect_manager: Variant = null


func set_lp_queue(player_id: int, order: Array) -> void:
	var typed_order: Array = []
	for s in order:
		typed_order.append(s)
	if typed_order.is_empty():
		typed_order = NEGATIVE_STATUSES.duplicate()
	_lp_queues[player_id] = {"order": typed_order, "index": 0}


func peek_lp_queue(player_id: int) -> GameConstants.StatusType:
	if not _lp_queues.has(player_id):
		set_lp_queue(player_id, NEGATIVE_STATUSES)
	var q: Dictionary = _lp_queues[player_id]
	var order: Array = q["order"]
	if order.is_empty():
		return GameConstants.StatusType.NONE
	return order[q["index"] % order.size()]


func advance_lp_queue(player_id: int, steps: int = 1) -> GameConstants.StatusType:
	if not _lp_queues.has(player_id):
		set_lp_queue(player_id, NEGATIVE_STATUSES)
	var q: Dictionary = _lp_queues[player_id]
	var order: Array = q["order"]
	if order.is_empty():
		return GameConstants.StatusType.NONE
	q["index"] = (q["index"] + steps) % order.size()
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

	if is_negative_status(status) and has_status(unit, GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE):
		return false

	if not _unit_statuses.has(unit):
		_unit_statuses[unit] = {}

	var owner_pid := effect_context.owner_player_id if effect_context != null else (1 if unit.is_player_card else 2)
	_unit_statuses[unit][status] = {
		"duration": duration,
		"owner": owner_pid,
		"magnitude": magnitude,
	}

	if effect_manager != null and effect_context != null:
		effect_manager.notify_status_applied(unit, status, effect_context)
	return true


func remove_status(unit: BaseCard, status: GameConstants.StatusType, effect_context: EffectContext = null) -> bool:
	if not _unit_statuses.has(unit):
		return false
	var statuses: Dictionary = _unit_statuses[unit]
	if not statuses.has(status):
		return false
	statuses.erase(status)
	if effect_manager != null and effect_context != null:
		effect_manager.notify_status_lost(unit, status, effect_context)
	return true


func remove_all_negative_statuses(unit: BaseCard, effect_context: EffectContext = null) -> int:
	var removed := 0
	for neg in NEGATIVE_STATUSES:
		if remove_status(unit, neg, effect_context):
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
	return _unit_statuses.has(unit) and _unit_statuses[unit].has(status)


func has_any_status(unit: BaseCard) -> bool:
	return _unit_statuses.has(unit) and not _unit_statuses[unit].is_empty()


func has_negative_status(unit: BaseCard) -> bool:
	for neg in NEGATIVE_STATUSES:
		if has_status(unit, neg):
			return true
	return false


func is_negative_status(status: GameConstants.StatusType) -> bool:
	return NEGATIVE_STATUSES.has(status)


func can_unit_move(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	if has_status(unit, GameConstants.StatusType.GROUNDED):
		return false
	if has_status(unit, GameConstants.StatusType.PARALYZED):
		return false
	if has_status(unit, GameConstants.StatusType.SLEEPING):
		return false
	return unit.can_perform_action(BaseCard.ActionType.MOVE)


func can_unit_attack(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	if has_status(unit, GameConstants.StatusType.BLINDNESS):
		return false
	if has_status(unit, GameConstants.StatusType.PARALYZED):
		return false
	if has_status(unit, GameConstants.StatusType.SLEEPING):
		return false
	return unit.can_perform_action(BaseCard.ActionType.ATTACK)


func can_use_emperor_skill(emperor: BaseCard) -> bool:
	if not is_instance_valid(emperor) or not emperor.is_emperor_card:
		return false
	if has_status(emperor, GameConstants.StatusType.PARALYZED):
		return false
	if has_status(emperor, GameConstants.StatusType.SLEEPING):
		return false
	return true


func is_spell_targetable(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	if unit.is_face_down:
		return false
	if has_status(unit, GameConstants.StatusType.INVISIBILITY):
		return false
	if has_status(unit, GameConstants.StatusType.UNTARGETABLE):
		return false
	return true


func is_attack_targetable(unit: BaseCard) -> bool:
	if not is_instance_valid(unit):
		return false
	if has_status(unit, GameConstants.StatusType.INVISIBILITY):
		return false
	return true


func wake_on_damage(unit: BaseCard, effect_context: EffectContext = null) -> bool:
	return remove_status(unit, GameConstants.StatusType.SLEEPING, effect_context)
