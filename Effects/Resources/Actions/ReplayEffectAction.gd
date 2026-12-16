class_name ReplayEffectAction
extends EffectAction

## Replays the last Hero Battlecry, allied Emperor Skill, or a target's effects.

enum ReplayMode {
	LAST_HERO_BATTLECRY = 0,
	EMPEROR_SKILL = 1,
	TARGET_EFFECTS = 2,
}

@export var replay_mode: ReplayMode = ReplayMode.LAST_HERO_BATTLECRY
@export var trigger_to_replay: GameConstants.EffectTrigger = GameConstants.EffectTrigger.ON_ENTER


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.effect_manager == null:
		return
	match replay_mode:
		ReplayMode.LAST_HERO_BATTLECRY:
			var selected_target: Variant = targets[0] if not targets.is_empty() else null
			effect_context.effect_manager.replay_last_hero_battlecry(
				effect_context.source_card,
				effect_context.owner_player_id,
				selected_target
			)
		ReplayMode.EMPEROR_SKILL:
			effect_context.effect_manager.replay_emperor_skill(effect_context.owner_player_id, targets)
		ReplayMode.TARGET_EFFECTS:
			for target in targets:
				var unit := target as BaseCard
				if is_instance_valid(unit) and unit.current_health > 0:
					effect_context.effect_manager.trigger_card_effects(unit, trigger_to_replay)
