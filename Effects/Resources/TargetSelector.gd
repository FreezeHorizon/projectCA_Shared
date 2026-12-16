@abstract
class_name TargetSelector
extends Resource

## Abstract base class for selecting effect targets dynamically from game_board.board_slots.

@export var selection_mode: GameConstants.TargetSelection = GameConstants.TargetSelection.SELF


@abstract
func get_candidates(ctx: EffectContext) -> Array


func resolve_targets(ctx: EffectContext) -> Array:
	var candidates: Array = get_candidates(ctx)
	match selection_mode:
		GameConstants.TargetSelection.SELF:
			if is_instance_valid(ctx.source_card) and candidates.has(ctx.source_card):
				return [ctx.source_card]
			return [ctx.source_card] if is_instance_valid(ctx.source_card) and candidates.is_empty() else candidates.slice(0, 1)
		GameConstants.TargetSelection.SELECTED:
			if ctx.selected_target != null and candidates.has(ctx.selected_target):
				return [ctx.selected_target]
			if not ctx.selected_targets.is_empty():
				var valid_selected: Array = []
				for t in ctx.selected_targets:
					if candidates.has(t):
						valid_selected.append(t)
				return valid_selected
			return []
		GameConstants.TargetSelection.RANDOM:
			if candidates.is_empty():
				return []
			return [candidates[randi() % candidates.size()]]
		GameConstants.TargetSelection.TRIGGER_SOURCE:
			if is_instance_valid(ctx.attacker) and candidates.has(ctx.attacker):
				return [ctx.attacker]
			if is_instance_valid(ctx.trigger_unit) and candidates.has(ctx.trigger_unit):
				return [ctx.trigger_unit]
			return []
		_:
			return candidates


func requires_player_selection() -> bool:
	return selection_mode == GameConstants.TargetSelection.SELECTED
