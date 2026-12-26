class_name BoardTargetSelector
extends TargetSelector

## Queries board units dynamically via EffectContext/game_board.board_slots (no hardcoded grid bounds).

@export var team: GameConstants.TargetTeam = GameConstants.TargetTeam.ANY
@export var target_type: GameConstants.TargetType = GameConstants.TargetType.ANY_UNIT
@export var state_filter: GameConstants.TargetState = GameConstants.TargetState.ANY
@export var required_status: GameConstants.StatusType = GameConstants.StatusType.NONE
@export var required_card_name: String = ""
@export var exclude_self: bool = false
@export var exclude_emperor: bool = false
@export var is_targeted_spell_or_skill: bool = false
@export var max_range: int = -1
@export var include_diagonals: bool = false
@export var direction_filter: GameConstants.DirectionFilter = GameConstants.DirectionFilter.ANY

var anchor_card: BaseCard = null


func get_candidates(effect_context: EffectContext) -> Array:
	if selection_mode == GameConstants.TargetSelection.SELF:
		if is_instance_valid(effect_context.source_card) and matches_card(effect_context, effect_context.source_card):
			return [effect_context.source_card]
		return []

	if selection_mode == GameConstants.TargetSelection.TRIGGER_SOURCE:
		var trigger_card: BaseCard = effect_context.attacker if is_instance_valid(effect_context.attacker) else effect_context.trigger_unit
		if is_instance_valid(trigger_card) and matches_card(effect_context, trigger_card):
			return [trigger_card]
		return []

	var results: Array = []
	var source_owner := effect_context.owner_player_id
	if source_owner == 0 and is_instance_valid(effect_context.source_card):
		source_owner = effect_context.get_owner_for_card(effect_context.source_card)

	for unit in effect_context.get_all_board_units():
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		if exclude_self and unit == effect_context.source_card:
			continue
		if exclude_emperor and (unit.is_emperor_card or unit.card_type_enum == GameConstants.CardType.EMPEROR):
			continue
		if not matches_team(effect_context, unit, source_owner):
			continue
		if not matches_type(unit):
			continue
		if not matches_range(effect_context, unit):
			continue
		if not matches_state(effect_context, unit):
			continue
		if not required_card_name.is_empty() and not matches_card_name(unit, required_card_name):
			continue
		if is_targeted_spell_or_skill and effect_context.status_system != null:
			var allow_face_down := (state_filter == GameConstants.TargetState.FACE_DOWN)
			if not effect_context.status_system.is_spell_targetable(unit, allow_face_down):
				continue
		results.append(unit)

	return results


func matches_card_name(unit: BaseCard, expected_name: String) -> bool:
	var target_lower := expected_name.to_lower()
	if unit.db_key.to_lower() == target_lower or unit.card_name.to_lower() == target_lower:
		return true
	if unit.card_data != null and (unit.card_data.id.to_lower() == target_lower or unit.card_data.display_name.to_lower() == target_lower):
		return true
	return false


func matches_team(effect_context: EffectContext, unit: BaseCard, source_owner: int) -> bool:
	var unit_owner := effect_context.get_owner_for_card(unit)
	match team:
		GameConstants.TargetTeam.SELF:
			return unit == effect_context.source_card
		GameConstants.TargetTeam.ALLY:
			return unit_owner == source_owner
		GameConstants.TargetTeam.ENEMY:
			return unit_owner != source_owner
		_:
			return true


func matches_type(unit: BaseCard) -> bool:
	match target_type:
		GameConstants.TargetType.SELF:
			return true
		GameConstants.TargetType.HERO:
			return unit.card_type_enum == GameConstants.CardType.HERO
		GameConstants.TargetType.EMPEROR:
			return unit.card_type_enum == GameConstants.CardType.EMPEROR
		GameConstants.TargetType.PLOY:
			return unit.card_type_enum == GameConstants.CardType.PLOY
		_:
			return true


func matches_range(effect_context: EffectContext, unit: BaseCard) -> bool:
	var effective_range := max_range
	if effective_range < 0:
		if selection_mode == GameConstants.TargetSelection.ADJACENT or selection_mode == GameConstants.TargetSelection.AROUND_1_TILE:
			effective_range = 1

	if effective_range < 0 and direction_filter == GameConstants.DirectionFilter.ANY:
		return true

	var anchor: BaseCard = anchor_card if is_instance_valid(anchor_card) else effect_context.source_card
	if not is_instance_valid(anchor) or unit.card_is_in_slot == null:
		return false

	var pos_a: Vector2i = Vector2i(-1, -1)
	if is_instance_valid(anchor.card_is_in_slot):
		pos_a = anchor.card_is_in_slot.data.grid_position
	elif "last_known_grid_position" in anchor and anchor.last_known_grid_position != Vector2i(-1, -1):
		pos_a = anchor.last_known_grid_position
	else:
		return false
	var pos_b: Vector2i = unit.card_is_in_slot.data.grid_position
	var dx: int = absi(pos_a.x - pos_b.x)
	var dy: int = absi(pos_a.y - pos_b.y)

	match direction_filter:
		GameConstants.DirectionFilter.HORIZONTAL:
			return dy == 0 and dx > 0 and (effective_range < 0 or dx <= effective_range)
		GameConstants.DirectionFilter.VERTICAL:
			return dx == 0 and dy > 0 and (effective_range < 0 or dy <= effective_range)
		GameConstants.DirectionFilter.DIAGONAL:
			return dx == dy and dx > 0 and (effective_range < 0 or dx <= effective_range)
		_:
			var use_diag := include_diagonals or selection_mode == GameConstants.TargetSelection.AROUND_1_TILE
			var dist: int = maxi(dx, dy) if use_diag else (dx + dy)
			return dist > 0 and dist <= effective_range


func matches_state(effect_context: EffectContext, unit: BaseCard) -> bool:
	match state_filter:
		GameConstants.TargetState.FACE_UP:
			return not unit.is_face_down
		GameConstants.TargetState.FACE_DOWN:
			return unit.is_face_down
		GameConstants.TargetState.INJURED:
			return (not unit.is_face_down) and unit.current_health < maxi(unit.base_health, unit.max_health)
		GameConstants.TargetState.HAS_NEGATIVE_STATUS:
			return effect_context.status_system != null and effect_context.status_system.has_debuff(unit)
		GameConstants.TargetState.NO_NEGATIVE_STATUS:
			return effect_context.status_system == null or not effect_context.status_system.has_debuff(unit)
		GameConstants.TargetState.HAS_CURSE:
			return effect_context.status_system != null and effect_context.status_system.has_curse(unit)
		GameConstants.TargetState.NO_CURSE:
			return effect_context.status_system == null or not effect_context.status_system.has_curse(unit)
		GameConstants.TargetState.HAS_STATUS:
			if required_status == GameConstants.StatusType.NONE:
				return effect_context.status_system != null and effect_context.status_system.has_any_status(unit)
			return effect_context.status_system != null and effect_context.status_system.has_status(unit, required_status)
		_:
			return true


func matches_card(effect_context: EffectContext, unit: BaseCard) -> bool:
	return matches_type(unit) and matches_state(effect_context, unit)
