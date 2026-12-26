@tool
class_name CardData
extends Resource

## Unified Resource template for all card types (Emperor, Hero, Ploy, Artifact, Spell).

@export_group("Identity")
@export var id: String = ""
@export var display_name: String = ""
@export var character_name: String = ""
@export var card_type: GameConstants.CardType = GameConstants.CardType.HERO
@export var ploy_subtype: GameConstants.PloySubtype = GameConstants.PloySubtype.NONE
@export var faction: GameConstants.Faction = GameConstants.Faction.NEUTRAL
@export var rarity: GameConstants.Rarity = GameConstants.Rarity.BASIC
@export var is_token: bool = false
@export var cannot_draw_first_turn: bool = false
@export var auto_play_on_draw: bool = false

@export_group("Stats")
@export var ap_cost: int = 0
@export var attack: int = 0
@export var health: int = 1
@export var move_range: int = 1
@export var attack_range: int = 1
@export var can_retaliate: bool = true
@export var attacks_per_turn: int = 1
@export var emperor_only: bool = false
@export var emperor_skill_ap_cost: int = 2

@export_group("Visuals")
@export var atlas_path: String = ""
@export var atlas_region: Rect2i = Rect2i(0, 0, 207, 252)
@export var small_atlas_path: String = ""
@export var small_atlas_region: Rect2i = Rect2i(0, 0, 282, 109)
@export var small_atlas_margin: Rect2i = Rect2i(0, 0, 0, 0)
@export var full_art_path: String = ""
@export_multiline var description: String = ""

@export_group("Effects & Artifact")
@export_multiline var card_script: String = ""
@export var innate_statuses: Array[GameConstants.StatusType] = []
@export var effects: Array[CardEffect] = []
@export var artifact_data: ArtifactData = null

@export_tool_button("Validate Card", "Check")
var validate_card_button: Callable = on_validate_card_pressed


func on_validate_card_pressed() -> void:
	var issues := validate_schema()
	if issues.is_empty():
		print("CardData [", id if not id.is_empty() else display_name, "]: VALID")
	else:
		for issue in issues:
			push_warning("CardData [", id, "]: ", issue)


func validate_schema() -> Array[String]:
	var issues: Array[String] = []
	if id.strip_edges().is_empty():
		issues.append("Missing card 'id' (db_key).")
	if card_type == GameConstants.CardType.ARTIFACT and artifact_data == null:
		issues.append("ARTIFACT card has no ArtifactData assigned.")
	for i in range(effects.size()):
		var card_effect := effects[i]
		if card_effect == null:
			issues.append("Effect slot %d is null." % i)
			continue
		if card_effect.trigger == GameConstants.EffectTrigger.NONE:
			issues.append("Effect %d has trigger NONE." % i)
		var has_scripted_action := card_effect.actions.size() == 1 and card_effect.actions[0] is ScriptedEffectAction
		if card_effect.target_selector == null and not has_scripted_action:
			issues.append("Effect %d has no TargetSelector." % i)
		if card_effect.actions.is_empty():
			issues.append("Effect %d has no EffectActions." % i)
	return issues


func clone_for_match() -> CardData:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as CardData


func get_emperor_skill_ap_cost() -> int:
	return maxi(0, emperor_skill_ap_cost)


func has_active_emperor_skill() -> bool:
	for card_effect in effects:
		if card_effect != null and card_effect.trigger == GameConstants.EffectTrigger.PLAYER_ACTIVATION:
			return true
	return false


func to_legacy_dict() -> Dictionary:
	return {
		"displayName": display_name if not display_name.is_empty() else id,
		"attack": attack,
		"health": health,
		"apCost": ap_cost,
		"type": card_type,
		"subtype": ploy_subtype_string(),
		"atlasPath": atlas_path,
		"atlasRegion": [atlas_region.position.x, atlas_region.position.y, atlas_region.size.x, atlas_region.size.y],
		"faction": faction,
		"rarity": rarity,
		"isToken": is_token,
		"moveRange": move_range,
		"attackRange": attack_range,
		"canRetaliate": can_retaliate,
		"attacksPerTurn": attacks_per_turn,
		"emperorOnly": emperor_only,
	}


func ploy_subtype_string() -> String:
	match ploy_subtype:
		GameConstants.PloySubtype.PLOY_UNIT: return "Ploy"
		GameConstants.PloySubtype.TRAP: return "Trap"
		GameConstants.PloySubtype.SWITCH: return "Switch"
		GameConstants.PloySubtype.SNARE: return "Snare"
		_: return ""
