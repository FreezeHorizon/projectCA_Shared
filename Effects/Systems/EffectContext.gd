class_name EffectContext
extends RefCounted

## Runtime execution context passed through TargetSelectors, Conditions,
## ValueProviders, EffectActions, and DamageSystem.

var game_board: Variant = null
var card_manager: Variant = null
var effect_manager: Variant = null
var damage_system: Variant = null
var status_system: Variant = null

var source_card: BaseCard = null
var owner_player_id: int = 0
var selected_target: Variant = null
var selected_targets: Array = []
var selected_slot: Variant = null
var trigger: GameConstants.EffectTrigger = GameConstants.EffectTrigger.NONE
var trigger_unit: BaseCard = null
var attacker: BaseCard = null
var damage_amount: int = 0
var excess_damage: int = 0
var damage_negated: bool = false
var is_combat_damage: bool = false
var is_retaliation: bool = false
var status_applied: GameConstants.StatusType = GameConstants.StatusType.NONE
var active_artifact_source: ArtifactData = null
var extra_units: Array[BaseCard] = []


func get_all_board_units() -> Array[BaseCard]:
	var result: Array[BaseCard] = []
	var seen: Dictionary = {}

	if game_board != null and "board_slots" in game_board:
		for col in game_board.board_slots:
			for slot in col:
				if slot != null and slot.is_occupied and is_instance_valid(slot.card_in_slot):
					var unit: BaseCard = slot.card_in_slot
					if not seen.has(unit):
						seen[unit] = true
						result.append(unit)

	for unit in extra_units:
		if is_instance_valid(unit) and not seen.has(unit):
			seen[unit] = true
			result.append(unit)

	return result


func get_all_board_slots() -> Array:
	var slots: Array = []
	if game_board != null and "board_slots" in game_board:
		for col in game_board.board_slots:
			for slot in col:
				if slot != null:
					slots.append(slot)
	return slots


func get_emperor_for_player(player_id: int) -> BaseCard:
	for unit in get_all_board_units():
		var unit_owner := 1 if unit.is_player_card else 2
		if unit.is_emperor_card and unit_owner == player_id:
			return unit
	return null


func get_owner_for_card(card: BaseCard) -> int:
	if card == null:
		return owner_player_id
	return 1 if card.is_player_card else 2


func get_manhattan_distance(slot_a: Variant, slot_b: Variant) -> int:
	if slot_a == null or slot_b == null:
		return 999
	var pos_a: Vector2i = slot_a.data.grid_position
	var pos_b: Vector2i = slot_b.data.grid_position
	return abs(pos_a.x - pos_b.x) + abs(pos_a.y - pos_b.y)


func get_chebyshev_distance(slot_a: Variant, slot_b: Variant) -> int:
	if slot_a == null or slot_b == null:
		return 999
	var pos_a: Vector2i = slot_a.data.grid_position
	var pos_b: Vector2i = slot_b.data.grid_position
	return max(abs(pos_a.x - pos_b.x), abs(pos_a.y - pos_b.y))
