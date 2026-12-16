@abstract
class_name ValueProvider
extends Resource

## Abstract base class for static or dynamic integer effect values (damage, heal, buffs).


@abstract
func get_value(effect_context: EffectContext, target: Variant = null) -> int
