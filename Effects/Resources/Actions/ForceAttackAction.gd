class_name ForceAttackAction
extends EffectAction

## Forces target unit(s) to attack themselves (Carvaka/Kuvalayapida) or source_card (Shiva).

@export var attack_self: bool = true


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.damage_system == null:
		return
	var effect_mgr = effect_context.effect_manager
	for target in targets:
		var attacker := target as BaseCard
		if not is_instance_valid(attacker) or attacker.current_health <= 0:
			continue
		var victim: BaseCard = attacker if attack_self else effect_context.source_card
		if not is_instance_valid(victim) or victim.current_health <= 0:
			if not attack_self:
				break
			continue

		var should_retaliate: bool = (
			not attack_self
			and effect_context.status_system != null
			and effect_context.status_system.can_unit_retaliate(attacker, victim, true)
		)
		var victim_retaliate_attack: int = victim.current_attack

		if effect_mgr != null:
			effect_mgr.notify_unit_attacked(victim, attacker)

		var combat_occurred: bool = (
			is_instance_valid(attacker)
			and attacker.current_health > 0
			and is_instance_valid(victim)
			and victim.current_health > 0
		)
		if combat_occurred:
			var attack_context: EffectContext = effect_mgr.build_context(attacker, GameConstants.EffectTrigger.ON_ATTACK, victim) if effect_mgr != null else effect_context
			effect_context.damage_system.apply_combat_damage(attacker, victim, attacker.current_attack, attack_context)
			if not attack_self and is_instance_valid(attacker) and effect_mgr != null:
				effect_mgr.trigger_card_effects(attacker, GameConstants.EffectTrigger.ON_ATTACK, victim)
			if should_retaliate and is_instance_valid(victim) and is_instance_valid(attacker) and attacker.current_health > 0:
				var retaliate_context: EffectContext = effect_mgr.build_context(victim, GameConstants.EffectTrigger.ON_RETALIATE, attacker, {
					"attacker": attacker,
					"is_retaliation": true,
				}) if effect_mgr != null else effect_context
				var retaliation_event: DamageEvent = effect_context.damage_system.apply_combat_damage(victim, attacker, victim_retaliate_attack, retaliate_context, true)
				if effect_mgr != null:
					effect_mgr.notify_unit_retaliated(victim, attacker, retaliation_event.hp_damage_dealt)

			if effect_mgr != null and effect_mgr.has_method("notify_force_attack_step"):
				var atk_hp: int = maxi(0, attacker.current_health) if is_instance_valid(attacker) else 0
				var def_hp: int = maxi(0, victim.current_health) if is_instance_valid(victim) else 0
				var atk_dead: bool = (not is_instance_valid(attacker)) or (attacker.current_health <= 0)
				var def_dead: bool = (not is_instance_valid(victim)) or (victim.current_health <= 0)
				effect_mgr.notify_force_attack_step(attacker, victim, atk_hp, def_hp, atk_dead, def_dead)

		if not attack_self and (not is_instance_valid(victim) or victim.current_health <= 0):
			break
