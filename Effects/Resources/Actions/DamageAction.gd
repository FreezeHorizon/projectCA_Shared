class_name DamageAction
extends EffectAction

@export var amount: ValueProvider = null
@export var is_reflected: bool = false


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.damage_system == null:
		return
	if effect_context.effect_manager != null:
		effect_context.effect_manager.begin_atomic_tick()
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		var damage_amount := amount.get_value(effect_context, unit) if amount != null else 0
		if damage_amount <= 0:
			continue
		effect_context.damage_system.apply_effect_damage(effect_context.source_card, unit, damage_amount, effect_context, is_reflected)
	if effect_context.effect_manager != null:
		effect_context.effect_manager.end_atomic_tick(effect_context)
