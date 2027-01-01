class_name ShivaVariants
extends RefCounted

## Non-destructive test variants for benchmarking Shiva buff proposals against live Shiva.tres:
## - "control":   Live Shiva.tres (on_before_damaged combat-only ATK < self.atk filter).
## - "version_a": Damage-only — HIGH_ATK_COMBAT_ONLY (blocks pings, spells, AoEs, face-down & weak < ATK attacks).
## - "version_b": Damage + Destroy Immunity — HIGH_ATK_COMBAT_ONLY + DESTROY_IMMUNE.

const SHIVA_TRES_PATH := "res://Shared/CardResources/Shiva.tres"

const VARIANT_CONTROL := "control"
const VARIANT_A := "version_a"
const VARIANT_B := "version_b"

const VARIANT_A_DESCRIPTION := "Can only be damaged by combat attacks from face-up units with ATK equal to or higher than itself; Battlecry: Make all enemy {face_up} Face Up heroes attack Shiva."
const VARIANT_B_DESCRIPTION := "Can only be damaged by combat attacks from face-up units with ATK equal to or higher than itself. Cannot be destroyed by effects; Battlecry: Make all enemy {face_up} Face Up heroes attack Shiva."


static func get_variant_names() -> Array[String]:
	return [VARIANT_CONTROL, VARIANT_A, VARIANT_B]


static func get_variant(variant_name: String) -> CardData:
	var base_shiva := load(SHIVA_TRES_PATH) as CardData
	if base_shiva == null:
		push_error("ShivaVariants: Failed to load %s" % SHIVA_TRES_PATH)
		return null
	var cloned := base_shiva.clone_for_match()
	apply_variant_to_card_data(cloned, variant_name)
	return cloned


static func apply_variant_to_card_data(card_data: CardData, variant_name: String) -> void:
	if card_data == null:
		return
	var normalized := variant_name.strip_edges().to_lower()
	if normalized == VARIANT_CONTROL or normalized.is_empty():
		return

	# Remove live on_before_damaged effect so the generic status filter is the sole damage rule
	var filtered_effects: Array[CardEffect] = []
	for card_effect in card_data.effects:
		if card_effect != null and card_effect.trigger == GameConstants.EffectTrigger.ON_BEFORE_DAMAGED:
			continue
		filtered_effects.append(card_effect)
	card_data.effects = filtered_effects

	var statuses: Array[GameConstants.StatusType] = []
	match normalized:
		VARIANT_A:
			statuses.append(GameConstants.StatusType.HIGH_ATK_COMBAT_ONLY)
			card_data.description = VARIANT_A_DESCRIPTION
		VARIANT_B:
			statuses.append(GameConstants.StatusType.HIGH_ATK_COMBAT_ONLY)
			statuses.append(GameConstants.StatusType.DESTROY_IMMUNE)
			card_data.description = VARIANT_B_DESCRIPTION
		_:
			push_warning("ShivaVariants: Unknown variant '%s', leaving as control." % variant_name)
			return
	card_data.innate_statuses = statuses
