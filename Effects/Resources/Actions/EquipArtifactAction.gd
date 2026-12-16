class_name EquipArtifactAction
extends EffectAction

@export var artifact_data: ArtifactData = null


func execute(ctx: EffectContext, targets: Array) -> void:
	if artifact_data == null or ctx.effect_manager == null:
		return
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		ctx.effect_manager.equip_artifact(unit, artifact_data)
