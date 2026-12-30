class_name TransformCardAction
extends EffectAction

## Transforms target unit(s) into target_template (or inline stats, e.g. 1/1 Frog or 6/6 Demon).

@export var target_template: CardData = null
@export var new_name: String = "Demon"
@export var new_attack: int = 6
@export var new_health: int = 6
@export var new_innate_statuses: Array[GameConstants.StatusType] = []


func execute(effect_context: EffectContext, targets: Array) -> void:
	var template := build_template()
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		var preserved_is_player_card: bool = unit.is_player_card
		var preserved_can_move: bool = unit.has_move_action_available
		var preserved_can_attack: bool = unit.has_attack_action_available
		var preserved_can_flip: bool = unit.has_flip_action_available
		if effect_context.effect_manager != null:
			effect_context.effect_manager.on_flip_down(unit)
		unit.initialize_from_card_data(template)
		unit.is_player_card = preserved_is_player_card
		unit.has_move_action_available = preserved_can_move
		unit.has_attack_action_available = preserved_can_attack
		unit.has_flip_action_available = preserved_can_flip
		unit.is_face_down = false
		unit._update_attack_visual()
		unit._update_health_visual()
		unit._update_visual_state()
		unit.apply_board_indicator_pose()
		if unit.has_method("apply_owner_bar_color"):
			unit.call("apply_owner_bar_color")
		if effect_context.effect_manager != null:
			effect_context.effect_manager.apply_innate_statuses(unit)
		if CardVFXController.is_visual_runtime():
			var is_demon_transform: bool = new_name.to_lower().contains("demon") or (template != null and template.id.to_lower().contains("demon"))
			CardVFXController.play_transform_vfx(unit, is_demon_transform)


func build_template() -> CardData:
	if target_template != null:
		return target_template
	var data := CardData.new()
	data.id = new_name
	data.display_name = new_name
	data.card_type = GameConstants.CardType.HERO
	data.attack = new_attack
	data.health = new_health
	data.innate_statuses = new_innate_statuses.duplicate()
	return data
