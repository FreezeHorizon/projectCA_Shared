@abstract
class_name EffectCondition
extends Resource

## Abstract base class for card/target eligibility predicates.


@abstract
func is_met(ctx: EffectContext, target: Variant = null) -> bool
