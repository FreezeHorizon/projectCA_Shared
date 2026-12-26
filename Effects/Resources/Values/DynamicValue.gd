class_name DynamicValue
extends ValueProvider

@export var value_source: GameConstants.ValueSource = GameConstants.ValueSource.MISSING_HP
@export var base_offset: int = 0
@export var multiplier: int = 1
@export var count_selector: TargetSelector = null
@export var use_allied_emperor: bool = true


func get_value(effect_context: EffectContext, target: Variant = null) -> int:
	var raw := 0
	var card := target as BaseCard
	match value_source:
		GameConstants.ValueSource.FIXED:
			raw = 0
		GameConstants.ValueSource.MISSING_HP:
			var subject := effect_context.get_emperor_for_player(effect_context.owner_player_id) if use_allied_emperor else (card if is_instance_valid(card) else effect_context.source_card)
			if is_instance_valid(subject):
				raw = max(0, maxi(subject.base_health, subject.max_health) - subject.current_health)
		GameConstants.ValueSource.COUNT_INJURED, GameConstants.ValueSource.COUNT_STATUS:
			if count_selector != null:
				raw = count_selector.get_candidates(effect_context).size()
		GameConstants.ValueSource.TARGET_ATK:
			if is_instance_valid(card):
				raw = card.current_attack
		GameConstants.ValueSource.TARGET_HP:
			if is_instance_valid(card):
				raw = card.current_health
		GameConstants.ValueSource.SOURCE_HP:
			if is_instance_valid(effect_context.source_card):
				raw = effect_context.source_card.current_health
		GameConstants.ValueSource.EMPEROR_ATK:
			var emperor_unit := effect_context.get_emperor_for_player(effect_context.owner_player_id)
			if is_instance_valid(emperor_unit):
				raw = emperor_unit.current_attack
		GameConstants.ValueSource.DAMAGE_TAKEN:
			raw = effect_context.damage_amount
	return base_offset + (raw * multiplier)
