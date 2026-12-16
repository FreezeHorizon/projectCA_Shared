class_name TransformCardAction
extends EffectAction

## Transforms target unit(s) into target_template (or inline stats, e.g. 1/1 Frog or 6/6 Demon).

@export var target_template: CardData = null
@export var new_name: String = "Demon"
@export var new_attack: int = 6
@export var new_health: int = 6
@export var new_traits: Array[String] = ["Demon"]
@export var new_innate_statuses: Array[GameConstants.StatusType] = []


func execute(effect_context: EffectContext, targets: Array) -> void:
	var template := _build_template()
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		if effect_context.effect_manager != null:
			effect_context.effect_manager.on_flip_down(unit)
		unit.initialize_from_card_data(template)
		unit.is_face_down = false
		unit._update_attack_visual()
		unit._update_health_visual()
		unit._update_visual_state()
		if effect_context.effect_manager != null:
			effect_context.effect_manager.apply_innate_statuses(unit)


func _build_template() -> CardData:
	if target_template != null:
		return target_template
	var data := CardData.new()
	data.id = new_name
	data.display_name = new_name
	data.card_type = GameConstants.CardType.HERO
	data.attack = new_attack
	data.health = new_health
	data.traits = new_traits.duplicate()
	data.innate_statuses = new_innate_statuses.duplicate()
	return data
