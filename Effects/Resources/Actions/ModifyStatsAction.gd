class_name ModifyStatsAction
extends EffectAction

@export var atk_delta: ValueProvider = null
@export var hp_delta: ValueProvider = null
@export var stat_op: GameConstants.StatOp = GameConstants.StatOp.ADD


func execute(effect_context: EffectContext, targets: Array) -> void:
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		var da := atk_delta.get_value(effect_context, unit) if atk_delta != null else 0
		var dh := hp_delta.get_value(effect_context, unit) if hp_delta != null else 0
		match stat_op:
			GameConstants.StatOp.ADD:
				unit.current_attack = max(0, unit.current_attack + da)
				if dh != 0:
					var effective_max_hp: int = maxi(unit.base_health, unit.max_health)
					unit.max_health = max(1, effective_max_hp + dh)
					unit.current_health = max(0, unit.current_health + dh)
			GameConstants.StatOp.SUBTRACT:
				unit.current_attack = max(0, unit.current_attack - da)
				if dh != 0:
					unit.current_health = max(0, unit.current_health - dh)
			GameConstants.StatOp.SET:
				if atk_delta != null:
					unit.current_attack = max(0, da)
				if hp_delta != null:
					unit.max_health = max(1, dh)
					unit.current_health = max(0, dh)
		unit._update_attack_visual()
		unit._update_health_visual()
