class_name BoardTargetSelector
extends TargetSelector

## Queries board units dynamically via EffectContext/game_board.board_slots (no hardcoded grid bounds).

@export var team: GameConstants.TargetTeam = GameConstants.TargetTeam.ANY
@export var target_type: GameConstants.TargetType = GameConstants.TargetType.ANY_UNIT
@export var state_filter: GameConstants.TargetState = GameConstants.TargetState.ANY
@export var required_status: GameConstants.StatusType = GameConstants.StatusType.NONE
@export var exclude_self: bool = false
@export var is_targeted_spell_or_skill: bool = false
@export var max_range: int = -1
@export var include_diagonals: bool = false


func get_candidates(ctx: EffectContext) -> Array:
	if selection_mode == GameConstants.TargetSelection.SELF:
		if is_instance_valid(ctx.source_card) and _matches_card(ctx, ctx.source_card):
			return [ctx.source_card]
		return []

	if selection_mode == GameConstants.TargetSelection.TRIGGER_SOURCE:
		var trig: BaseCard = ctx.attacker if is_instance_valid(ctx.attacker) else ctx.trigger_unit
		if is_instance_valid(trig) and _matches_card(ctx, trig):
			return [trig]
		return []

	var results: Array = []
	var source_owner := ctx.owner_player_id
	if source_owner == 0 and is_instance_valid(ctx.source_card):
		source_owner = ctx.get_owner_for_card(ctx.source_card)

	for unit in ctx.get_all_board_units():
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		if exclude_self and unit == ctx.source_card:
			continue
		if not _matches_team(ctx, unit, source_owner):
			continue
		if not _matches_type(unit):
			continue
		if not _matches_range(ctx, unit):
			continue
		if not _matches_state(ctx, unit):
			continue
		if is_targeted_spell_or_skill and ctx.status_system != null:
			if not ctx.status_system.is_spell_targetable(unit):
				continue
		results.append(unit)

	return results


func _matches_team(ctx: EffectContext, unit: BaseCard, source_owner: int) -> bool:
	var unit_owner := ctx.get_owner_for_card(unit)
	match team:
		GameConstants.TargetTeam.SELF:
			return unit == ctx.source_card
		GameConstants.TargetTeam.ALLY:
			return unit_owner == source_owner
		GameConstants.TargetTeam.ENEMY:
			return unit_owner != source_owner
		_:
			return true


func _matches_type(unit: BaseCard) -> bool:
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


func _matches_range(ctx: EffectContext, unit: BaseCard) -> bool:
	var effective_range := max_range
	if selection_mode == GameConstants.TargetSelection.ADJACENT:
		effective_range = 1
	elif selection_mode == GameConstants.TargetSelection.AROUND_1_TILE:
		effective_range = 1

	if effective_range < 0:
		return true
	if not is_instance_valid(ctx.source_card) or ctx.source_card.card_is_in_slot == null or unit.card_is_in_slot == null:
		return false

	var use_diag := include_diagonals or selection_mode == GameConstants.TargetSelection.AROUND_1_TILE
	var dist := ctx.get_chebyshev_distance(ctx.source_card.card_is_in_slot, unit.card_is_in_slot) if use_diag else ctx.get_manhattan_distance(ctx.source_card.card_is_in_slot, unit.card_is_in_slot)
	return dist > 0 and dist <= effective_range


func _matches_state(ctx: EffectContext, unit: BaseCard) -> bool:
	match state_filter:
		GameConstants.TargetState.FACE_UP:
			return not unit.is_face_down
		GameConstants.TargetState.FACE_DOWN:
			return unit.is_face_down
		GameConstants.TargetState.INJURED:
			return (not unit.is_face_down) and unit.current_health < unit.base_health
		GameConstants.TargetState.HAS_NEGATIVE_STATUS:
			return ctx.status_system != null and ctx.status_system.has_negative_status(unit)
		GameConstants.TargetState.NO_NEGATIVE_STATUS:
			return ctx.status_system == null or not ctx.status_system.has_negative_status(unit)
		GameConstants.TargetState.HAS_STATUS:
			if required_status == GameConstants.StatusType.NONE:
				return ctx.status_system != null and ctx.status_system.has_any_status(unit)
			return ctx.status_system != null and ctx.status_system.has_status(unit, required_status)
		_:
			return true


func _matches_card(ctx: EffectContext, unit: BaseCard) -> bool:
	return _matches_type(unit) and _matches_state(ctx, unit)
