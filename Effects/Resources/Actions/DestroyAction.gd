class_name DestroyAction
extends EffectAction


func execute(effect_context: EffectContext, targets: Array) -> void:
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		unit.current_health = 0
		unit._update_health_visual(true)
		if effect_context.effect_manager != null:
			if is_instance_valid(effect_context.source_card) and effect_context.source_card != unit:
				effect_context.effect_manager.notify_unit_killed(effect_context.source_card, unit)
			effect_context.effect_manager.handle_unit_lethal(unit, effect_context, effect_context.source_card)
