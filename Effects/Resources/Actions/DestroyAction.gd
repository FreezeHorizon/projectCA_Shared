class_name DestroyAction
extends EffectAction


func execute(ctx: EffectContext, targets: Array) -> void:
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		unit.current_health = 0
		unit._update_health_visual(true)
		if ctx.effect_manager != null:
			ctx.effect_manager.handle_unit_lethal(unit, ctx)
