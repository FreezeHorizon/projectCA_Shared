class_name ConditionalValue
extends ValueProvider

@export var condition: EffectCondition = null
@export var if_true: ValueProvider = null
@export var if_false: ValueProvider = null


func get_value(effect_context: EffectContext, target: Variant = null) -> int:
	var met := condition != null and condition.is_met(effect_context, target)
	var chosen := if_true if met else if_false
	return chosen.get_value(effect_context, target) if chosen != null else 0
