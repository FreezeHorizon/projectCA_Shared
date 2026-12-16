class_name ConditionStatCompare
extends EffectCondition

enum CompareOp { GREATER, GREATER_OR_EQUAL, LESS, LESS_OR_EQUAL, EQUAL }

@export var stat_source: GameConstants.ValueSource = GameConstants.ValueSource.TARGET_ATK
@export var compare_op: CompareOp = CompareOp.GREATER
@export var compare_against_emperor_atk: bool = false
@export var threshold: int = 2


func is_met(effect_context: EffectContext, target: Variant = null) -> bool:
	var card := target as BaseCard
	if not is_instance_valid(card):
		return false
	var lhs := card.current_attack if stat_source == GameConstants.ValueSource.TARGET_ATK else card.current_health
	var rhs := threshold
	if compare_against_emperor_atk:
		var emperor_unit := effect_context.get_emperor_for_player(effect_context.owner_player_id)
		if not is_instance_valid(emperor_unit):
			return false
		rhs = emperor_unit.current_attack
	match compare_op:
		CompareOp.GREATER: return lhs > rhs
		CompareOp.GREATER_OR_EQUAL: return lhs >= rhs
		CompareOp.LESS: return lhs < rhs
		CompareOp.LESS_OR_EQUAL: return lhs <= rhs
		CompareOp.EQUAL: return lhs == rhs
	return false
