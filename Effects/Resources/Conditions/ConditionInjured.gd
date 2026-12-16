class_name ConditionInjured
extends EffectCondition

@export var check_source_instead_of_target: bool = false
@export var invert: bool = false


func is_met(effect_context: EffectContext, target: Variant = null) -> bool:
	var card: BaseCard = effect_context.source_card if check_source_instead_of_target else (target as BaseCard)
	if not is_instance_valid(card):
		return false
	var injured := card.current_health < card.base_health
	return (not injured) if invert else injured
