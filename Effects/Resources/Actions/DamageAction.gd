class_name DamageAction
extends EffectAction

@export var amount: ValueProvider = null
@export var is_reflected: bool = false


func execute(ctx: EffectContext, targets: Array) -> void:
	if ctx.damage_system == null:
		return
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		var dmg := amount.get_value(ctx, unit) if amount != null else 0
		if dmg <= 0:
			continue
		ctx.damage_system.apply_effect_damage(ctx.source_card, unit, dmg, ctx, is_reflected)
