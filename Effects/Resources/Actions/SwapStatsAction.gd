class_name SwapStatsAction
extends EffectAction


func execute(_ctx: EffectContext, targets: Array) -> void:
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		var old_atk := unit.current_attack
		var old_hp := unit.current_health
		unit.current_attack = max(0, old_hp)
		unit.base_health = max(1, old_atk)
		unit.current_health = max(0, old_atk)
		unit._update_attack_visual()
		unit._update_health_visual()
