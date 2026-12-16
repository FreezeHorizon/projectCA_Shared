class_name ConditionHasStatus
extends EffectCondition

@export var status_type: GameConstants.StatusType = GameConstants.StatusType.NONE
@export var any_negative_status: bool = true
@export var check_source_instead_of_target: bool = false
@export var invert: bool = false


func is_met(ctx: EffectContext, target: Variant = null) -> bool:
	var card: BaseCard = ctx.source_card if check_source_instead_of_target else (target as BaseCard)
	if not is_instance_valid(card) or ctx.status_system == null:
		return invert
	var result := false
	if any_negative_status and status_type == GameConstants.StatusType.NONE:
		result = ctx.status_system.has_negative_status(card)
	elif status_type != GameConstants.StatusType.NONE:
		result = ctx.status_system.has_status(card, status_type)
	else:
		result = ctx.status_system.has_any_status(card)
	return (not result) if invert else result
