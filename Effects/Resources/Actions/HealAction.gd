class_name HealAction
extends EffectAction

@export var amount: ValueProvider = null


func execute(ctx: EffectContext, targets: Array) -> void:
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		var heal_val := amount.get_value(ctx, unit) if amount != null else 0
		if heal_val > 0:
			unit.heal(heal_val)
