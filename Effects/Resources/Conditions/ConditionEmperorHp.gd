class_name ConditionEmperorHp
extends EffectCondition

@export var team: GameConstants.TargetTeam = GameConstants.TargetTeam.ALLY
@export var max_hp_threshold: int = 10
@export var check_less_or_equal: bool = true


func is_met(effect_context: EffectContext, _target: Variant = null) -> bool:
	var player_id := effect_context.owner_player_id
	if player_id == 0 and is_instance_valid(effect_context.source_card):
		player_id = effect_context.get_owner_for_card(effect_context.source_card)
	if team == GameConstants.TargetTeam.ENEMY:
		player_id = 2 if player_id == 1 else 1
	var emperor_unit := effect_context.get_emperor_for_player(player_id)
	if not is_instance_valid(emperor_unit):
		return false
	return emperor_unit.current_health <= max_hp_threshold if check_less_or_equal else emperor_unit.current_health >= max_hp_threshold
