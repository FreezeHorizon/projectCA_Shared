class_name ConditionalAction
extends EffectAction

@export var condition: EffectCondition = null
@export var if_true_actions: Array[EffectAction] = []
@export var if_false_actions: Array[EffectAction] = []


func execute(effect_context: EffectContext, targets: Array) -> void:
	for target in targets:
		var single := [target]
		var met := condition != null and condition.is_met(effect_context, target)
		var branch := if_true_actions if met else if_false_actions
		for effect_action in branch:
			if effect_action != null:
				effect_action.execute(effect_context, single)
