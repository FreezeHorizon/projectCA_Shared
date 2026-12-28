class_name SummonUnitAction
extends EffectAction

## Summons unit(s) from token_template (or inline stats) onto empty board slots.

@export var token_template: CardData = null
@export var token_id: String = "Mirror Familiars"
@export var token_attack: int = 0
@export var token_health: int = 1
@export var token_innate_statuses: Array[GameConstants.StatusType] = []
@export var adjacent_to_allied_emperor: bool = false
@export var adjacent_to_source: bool = false
@export var around_source: bool = false
@export var on_death_slot: bool = false
@export var randomize_slots: bool = false
@export var summon_count: int = 1
var target_slot: Variant = null


func execute(effect_context: EffectContext, _targets: Array) -> void:
	if effect_context.effect_manager == null:
		return
	var owner_pid := effect_context.owner_player_id
	if owner_pid == 0 and is_instance_valid(effect_context.source_card):
		owner_pid = effect_context.get_owner_for_card(effect_context.source_card)

	var candidate_slots: Array = []
	var all_slots := effect_context.get_all_board_slots()
	if target_slot != null and is_instance_valid(target_slot) and not target_slot.is_occupied:
		candidate_slots.append(target_slot)
	elif on_death_slot:
		var death_pos := get_source_grid_position(effect_context.source_card)
		if death_pos != Vector2i(-1, -1):
			for slot in all_slots:
				if slot != null and not slot.is_occupied and slot.data != null and slot.data.grid_position == death_pos:
					candidate_slots.append(slot)
					break
		if candidate_slots.is_empty():
			for slot in all_slots:
				if slot != null and not slot.is_occupied:
					candidate_slots.append(slot)
			candidate_slots.shuffle()
	elif adjacent_to_allied_emperor:
		var emperor := effect_context.get_emperor_for_player(owner_pid)
		if is_instance_valid(emperor) and emperor.card_is_in_slot != null:
			for slot in all_slots:
				if not slot.is_occupied and effect_context.get_manhattan_distance(emperor.card_is_in_slot, slot) == 1:
					candidate_slots.append(slot)
	elif adjacent_to_source or around_source:
		var source_pos := get_source_grid_position(effect_context.source_card)
		if source_pos != Vector2i(-1, -1):
			for slot in all_slots:
				if slot == null or slot.is_occupied or slot.data == null:
					continue
				var slot_pos: Vector2i = slot.data.grid_position
				var dx := absi(slot_pos.x - source_pos.x)
				var dy := absi(slot_pos.y - source_pos.y)
				if adjacent_to_source:
					if dx + dy == 1:
						candidate_slots.append(slot)
				elif around_source:
					if maxi(dx, dy) == 1:
						candidate_slots.append(slot)
	else:
		for slot in all_slots:
			if not slot.is_occupied:
				candidate_slots.append(slot)

	if randomize_slots or adjacent_to_source or around_source:
		candidate_slots.shuffle()

	var template := build_template()
	var spawned := 0
	for slot in candidate_slots:
		if spawned >= summon_count:
			break
		effect_context.effect_manager.summon_unit_on_slot(template, slot, owner_pid)
		spawned += 1


func get_source_grid_position(source_card: BaseCard) -> Vector2i:
	if not is_instance_valid(source_card):
		return Vector2i(-1, -1)
	if is_instance_valid(source_card.card_is_in_slot) and source_card.card_is_in_slot.data != null:
		return source_card.card_is_in_slot.data.grid_position
	if "last_known_grid_position" in source_card:
		return source_card.last_known_grid_position
	return Vector2i(-1, -1)


func build_template() -> CardData:
	if token_template != null:
		return token_template
	var data := CardData.new()
	data.id = token_id
	data.display_name = token_id
	data.card_type = GameConstants.CardType.HERO
	data.attack = token_attack
	data.health = token_health
	data.innate_statuses = token_innate_statuses.duplicate()
	return data
