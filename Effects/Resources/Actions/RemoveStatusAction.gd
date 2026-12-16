class_name RemoveStatusAction
extends EffectAction

@export var status_type: GameConstants.StatusType = GameConstants.StatusType.NONE
@export var remove_all_negative: bool = false


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.status_system == null:
		return
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		if remove_all_negative:
			effect_context.status_system.remove_all_negative_statuses(unit, effect_context)
		elif status_type != GameConstants.StatusType.NONE:
			effect_context.status_system.remove_status(unit, status_type, effect_context)
