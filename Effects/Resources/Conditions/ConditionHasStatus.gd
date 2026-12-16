class_name ConditionHasStatus
extends EffectCondition

@export var status_type: GameConstants.StatusType = GameConstants.StatusType.NONE
@export var any_negative_status: bool = true
@export var check_source_instead_of_target: bool = false
@export var invert: bool = false


func is_met(effect_context: EffectContext, target: Variant = null) -> bool:
	var card: BaseCard = effect_context.source_card if check_source_instead_of_target else (target as BaseCard)
	if not is_instance_valid(card) or effect_context.status_system == null:
		return invert
	var result := false
	if any_negative_status and status_type == GameConstants.StatusType.NONE:
		result = effect_context.status_system.has_negative_status(card)
	elif status_type != GameConstants.StatusType.NONE:
		result = effect_context.status_system.has_status(card, status_type)
	else:
		result = effect_context.status_system.has_any_status(card)
	return (not result) if invert else result
