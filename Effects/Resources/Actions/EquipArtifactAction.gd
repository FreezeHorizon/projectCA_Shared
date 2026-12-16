class_name EquipArtifactAction
extends EffectAction

@export var artifact_data: ArtifactData = null


func execute(effect_context: EffectContext, targets: Array) -> void:
	if artifact_data == null or effect_context.effect_manager == null:
		return
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		effect_context.effect_manager.equip_artifact(unit, artifact_data)
