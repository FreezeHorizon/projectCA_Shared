class_name DestroyAction
extends EffectAction


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.effect_manager != null:
		effect_context.effect_manager.begin_atomic_tick()
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		if (
			not unit.is_face_down
			and effect_context.status_system != null
			and effect_context.status_system.has_status(unit, GameConstants.StatusType.DESTROY_IMMUNE)
		):
			continue
		unit.current_health = 0
		unit._update_health_visual(true)
		if effect_context.effect_manager != null:
			effect_context.effect_manager.record_unit_lethal(unit, effect_context, effect_context.source_card)
	if effect_context.effect_manager != null:
		effect_context.effect_manager.end_atomic_tick(effect_context)
