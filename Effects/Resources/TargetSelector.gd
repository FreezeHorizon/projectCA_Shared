@abstract
class_name TargetSelector
extends Resource

## Abstract base class for selecting effect targets dynamically from game_board.board_slots.

@export var selection_mode: GameConstants.TargetSelection = GameConstants.TargetSelection.SELF
@export var target_count: int = 1


@abstract
func get_candidates(effect_context: EffectContext) -> Array


func resolve_targets(effect_context: EffectContext) -> Array:
	var candidates: Array = get_candidates(effect_context)
	match selection_mode:
		GameConstants.TargetSelection.SELF:
			if is_instance_valid(effect_context.source_card) and candidates.has(effect_context.source_card):
				return [effect_context.source_card]
			return [effect_context.source_card] if is_instance_valid(effect_context.source_card) and candidates.is_empty() else candidates.slice(0, 1)
		GameConstants.TargetSelection.SELECTED:
			if effect_context.selected_target != null and candidates.has(effect_context.selected_target):
				return [effect_context.selected_target]
			if not effect_context.selected_targets.is_empty():
				var valid_selected: Array = []
				for t in effect_context.selected_targets:
					if candidates.has(t):
						valid_selected.append(t)
				return valid_selected.slice(0, maxi(1, target_count))
			return []
		GameConstants.TargetSelection.RANDOM:
			if candidates.is_empty():
				return []
			var pool := candidates.duplicate()
			pool.shuffle()
			return pool.slice(0, mini(pool.size(), maxi(1, target_count)))
		GameConstants.TargetSelection.TRIGGER_SOURCE:
			if is_instance_valid(effect_context.attacker) and candidates.has(effect_context.attacker):
				return [effect_context.attacker]
			if is_instance_valid(effect_context.trigger_unit) and candidates.has(effect_context.trigger_unit):
				return [effect_context.trigger_unit]
			return []
		_:
			return candidates


func requires_player_selection() -> bool:
	return selection_mode == GameConstants.TargetSelection.SELECTED
