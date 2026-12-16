class_name SummonUnitAction
extends EffectAction

## Summons unit(s) from token_template (or inline stats) onto empty board slots.

@export var token_template: CardData = null
@export var token_id: String = "Mirror Familiars"
@export var token_attack: int = 0
@export var token_health: int = 1
@export var token_traits: Array[String] = []
@export var token_innate_statuses: Array[GameConstants.StatusType] = []
@export var adjacent_to_allied_emperor: bool = false
@export var summon_count: int = 1


func execute(effect_context: EffectContext, _targets: Array) -> void:
	if effect_context.effect_manager == null:
		return
	var owner_pid := effect_context.owner_player_id
	if owner_pid == 0 and is_instance_valid(effect_context.source_card):
		owner_pid = effect_context.get_owner_for_card(effect_context.source_card)

	var candidate_slots: Array = []
	var all_slots := effect_context.get_all_board_slots()
	if adjacent_to_allied_emperor:
		var emperor := effect_context.get_emperor_for_player(owner_pid)
		if is_instance_valid(emperor) and emperor.card_is_in_slot != null:
			for slot in all_slots:
				if not slot.is_occupied and effect_context.get_manhattan_distance(emperor.card_is_in_slot, slot) == 1:
					candidate_slots.append(slot)
	else:
		for slot in all_slots:
			if not slot.is_occupied:
				candidate_slots.append(slot)

	var template := _build_template()
	var spawned := 0
	for slot in candidate_slots:
		if spawned >= summon_count:
			break
		effect_context.effect_manager.summon_unit_on_slot(template, slot, owner_pid)
		spawned += 1


func _build_template() -> CardData:
	if token_template != null:
		return token_template
	var data := CardData.new()
	data.id = token_id
	data.display_name = token_id
	data.card_type = GameConstants.CardType.HERO
	data.attack = token_attack
	data.health = token_health
	data.traits = token_traits.duplicate()
	data.innate_statuses = token_innate_statuses.duplicate()
	return data
