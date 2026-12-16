class_name ForceAttackAction
extends EffectAction

## Forces target unit(s) to attack themselves (Carvaka/Kuvalayapida) or source_card (Shiva).

@export var attack_self: bool = true


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.damage_system == null:
		return
	for target in targets:
		var attacker := target as BaseCard
		if not is_instance_valid(attacker) or attacker.current_health <= 0:
			continue
		var victim: BaseCard = attacker if attack_self else effect_context.source_card
		if not is_instance_valid(victim) or victim.current_health <= 0:
			continue
		effect_context.damage_system.apply_combat_damage(attacker, victim, attacker.current_attack, effect_context)
