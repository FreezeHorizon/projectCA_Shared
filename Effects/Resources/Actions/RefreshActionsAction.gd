class_name RefreshActionsAction
extends EffectAction

## Refreshes Move/Attack actions on target unit(s), or resets the allied Emperor skill.

@export var refresh_move: bool = true
@export var refresh_attack: bool = true
@export var refresh_emperor_skill: bool = false


func execute(effect_context: EffectContext, targets: Array) -> void:
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		if refresh_move:
			unit.has_move_action_available = true
		if refresh_attack:
			unit.has_attack_action_available = true
		unit._reset_action_visuals()
		if refresh_emperor_skill and effect_context.game_board != null and "emperor_skill_used" in effect_context.game_board:
			var owner_pid := effect_context.get_owner_for_card(unit)
			effect_context.game_board.emperor_skill_used[owner_pid] = false
