class_name CardEffect
extends Resource

## Composes Trigger + Conditions + TargetSelector + EffectActions into one Lego effect block.

@export var effect_name: String = ""
@export var trigger: GameConstants.EffectTrigger = GameConstants.EffectTrigger.ON_ENTER
@export var requires_face_up: bool = true
@export var uses_attack_action: bool = false
@export var duration_mode: GameConstants.EffectDuration = GameConstants.EffectDuration.PERMANENT
@export var custom_turns: int = 3
@export var conditions: Array[EffectCondition] = []
@export var target_selector: TargetSelector = null
@export var actions: Array[EffectAction] = []


func get_effective_duration() -> int:
	if duration_mode == GameConstants.EffectDuration.CUSTOM_TURNS:
		return max(1, custom_turns)
	return int(duration_mode)
