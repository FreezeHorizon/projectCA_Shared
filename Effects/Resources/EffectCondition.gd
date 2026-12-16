@abstract
class_name EffectCondition
extends Resource

## Abstract base class for card/target eligibility predicates.


@abstract
func is_met(effect_context: EffectContext, target: Variant = null) -> bool
