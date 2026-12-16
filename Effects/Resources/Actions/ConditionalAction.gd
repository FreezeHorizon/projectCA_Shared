class_name ConditionalAction
extends EffectAction

@export var condition: EffectCondition = null
@export var if_true_actions: Array[EffectAction] = []
@export var if_false_actions: Array[EffectAction] = []


func execute(ctx: EffectContext, targets: Array) -> void:
	for target in targets:
		var single := [target]
		var met := condition != null and condition.is_met(ctx, target)
		var branch := if_true_actions if met else if_false_actions
		for act in branch:
			if act != null:
				act.execute(ctx, single)
