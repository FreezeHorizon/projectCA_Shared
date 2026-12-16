class_name FixedValue
extends ValueProvider

@export var amount: int = 1


func get_value(_ctx: EffectContext, _target: Variant = null) -> int:
	return amount
