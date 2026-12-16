class_name ConditionEmperorHp
extends EffectCondition

@export var team: GameConstants.TargetTeam = GameConstants.TargetTeam.ALLY
@export var max_hp_threshold: int = 10
@export var check_less_or_equal: bool = true


func is_met(ctx: EffectContext, _target: Variant = null) -> bool:
	var pid := ctx.owner_player_id
	if pid == 0 and is_instance_valid(ctx.source_card):
		pid = ctx.get_owner_for_card(ctx.source_card)
	if team == GameConstants.TargetTeam.ENEMY:
		pid = 2 if pid == 1 else 1
	var emp := ctx.get_emperor_for_player(pid)
	if not is_instance_valid(emp):
		return false
	return emp.current_health <= max_hp_threshold if check_less_or_equal else emp.current_health >= max_hp_threshold
