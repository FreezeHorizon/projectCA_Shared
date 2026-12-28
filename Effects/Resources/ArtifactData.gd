class_name ArtifactData
extends Resource

## Equipable Artifact resource layer: grants ATK/HP shield absorption and optional effects.

@export var artifact_name: String = ""
@export var bonus_attack: int = 0
@export var bonus_health: int = 0
@export var bonus_attacks_per_turn: int = 0
@export var duration_mode: GameConstants.EffectDuration = GameConstants.EffectDuration.CUSTOM_TURNS
@export var custom_turns: int = 3
@export var allowed_target_type: GameConstants.TargetType = GameConstants.TargetType.ANY_UNIT
@export var effects: Array[CardEffect] = []


func get_effective_duration() -> int:
	if duration_mode == GameConstants.EffectDuration.CUSTOM_TURNS:
		return max(1, custom_turns)
	return int(duration_mode)


func clone_for_match() -> ArtifactData:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as ArtifactData
