class_name CardCatalog
extends RefCounted

## Builds, saves, and loads starter CardData .tres resources under Shared/CardResources/.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const CARD_RESOURCES_DIR := "res://Shared/CardResources/"
const RANDOM_POOL_KEYS: Array[String] = [
	"RANDOM_TAUNT_HERO",
	"RANDOM_VEDA_TAUNT_HERO",
	"RANDOM_ARTIFACT",
	"RANDOM_VEDA_ARTIFACT",
	"LP_SPELL",
	"VEDA_SPELL",
	"RANDOM_HERO",
	"RANDOM_ONMYODO_HERO",
	"RANDOM_SPELL",
	"RANDOM_PLOY",
]

static var _all_cards_cache: Array[CardData] = []
static var _silent_all_cards_cache: Array[CardData] = []
static var _cache_invalidated: bool = false
static var _pool_cache: Dictionary = {}
static var _template_cache: Dictionary = {}
static var _starter_presets_cache: Array[CardData] = []


static func invalidate_cache() -> void:
	_all_cards_cache.clear()
	_silent_all_cards_cache.clear()
	_cache_invalidated = true
	_pool_cache.clear()
	_template_cache.clear()
	_starter_presets_cache.clear()


static func is_random_pool_key(card_key: String) -> bool:
	return RANDOM_POOL_KEYS.has(card_key.strip_edges())


static func get_cards_for_pool(pool_key: String) -> Array[CardData]:
	var clean_key := pool_key.strip_edges()
	if _pool_cache.has(clean_key):
		return _pool_cache[clean_key]
	var pool_cards: Array[CardData] = []
	for card_item in load_all_cards():
		if card_item == null or card_item.is_token or card_item.card_type == GameConstants.CardType.EMPEROR:
			continue
		match clean_key:
			"RANDOM_TAUNT_HERO":
				if card_item.card_type == GameConstants.CardType.HERO and card_item.innate_statuses.has(GameConstants.StatusType.TAUNT):
					pool_cards.append(card_item)
			"RANDOM_VEDA_TAUNT_HERO":
				if card_item.card_type == GameConstants.CardType.HERO and card_item.faction == GameConstants.Faction.VEDA and card_item.innate_statuses.has(GameConstants.StatusType.TAUNT) and card_item.id != "Diti":
					pool_cards.append(card_item)
			"RANDOM_ARTIFACT":
				if card_item.card_type == GameConstants.CardType.ARTIFACT:
					pool_cards.append(card_item)
			"RANDOM_VEDA_ARTIFACT":
				if card_item.card_type == GameConstants.CardType.ARTIFACT and card_item.faction == GameConstants.Faction.VEDA:
					pool_cards.append(card_item)
			"LP_SPELL":
				if card_item.faction == GameConstants.Faction.LP and card_item.card_type == GameConstants.CardType.SPELL:
					pool_cards.append(card_item)
			"VEDA_SPELL":
				if card_item.faction == GameConstants.Faction.VEDA and card_item.card_type == GameConstants.CardType.SPELL:
					pool_cards.append(card_item)
			"RANDOM_HERO":
				if card_item.card_type == GameConstants.CardType.HERO:
					pool_cards.append(card_item)
			"RANDOM_ONMYODO_HERO":
				if card_item.card_type == GameConstants.CardType.HERO and card_item.faction == GameConstants.Faction.ONMYODO:
					pool_cards.append(card_item)
			"RANDOM_SPELL":
				if card_item.card_type == GameConstants.CardType.SPELL:
					pool_cards.append(card_item)
			"RANDOM_PLOY":
				if card_item.card_type == GameConstants.CardType.PLOY:
					pool_cards.append(card_item)
	_pool_cache[clean_key] = pool_cards
	return pool_cards


static func pick_random_card_for_pool(pool_key: String) -> CardData:
	var pool_cards := get_cards_for_pool(pool_key)
	if pool_cards.is_empty():
		return null
	return pool_cards[randi() % pool_cards.size()]


static func pick_random_hero_by_cost(target_cost: int) -> CardData:
	var exact_matches: Array[CardData] = []
	var fallback_heroes: Array[CardData] = []
	var closest_delta: int = 999
	for card_item in load_all_cards():
		if card_item == null or card_item.is_token or card_item.card_type != GameConstants.CardType.HERO:
			continue
		if card_item.ap_cost == target_cost:
			exact_matches.append(card_item)
		else:
			var delta: int = absi(card_item.ap_cost - target_cost)
			if delta < closest_delta:
				closest_delta = delta
				fallback_heroes = [card_item]
			elif delta == closest_delta:
				fallback_heroes.append(card_item)
	if not exact_matches.is_empty():
		return exact_matches[randi() % exact_matches.size()]
	if not fallback_heroes.is_empty():
		return fallback_heroes[randi() % fallback_heroes.size()]
	return null


static func ensure_starter_cards() -> Array[CardData]:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CARD_RESOURCES_DIR))
	var presets := _build_starter_presets()
	var results: Array[CardData] = []
	for preset in presets:
		var safe_name := preset.id.replace(" ", "_").replace(":", "").replace("'", "")
		var file_path := CARD_RESOURCES_DIR + safe_name + ".tres"
		if not ResourceLoader.exists(file_path):
			ResourceSaver.save(preset, file_path)
		var loaded := ResourceLoader.load(file_path, "", ResourceLoader.CACHE_MODE_IGNORE) as CardData
		if loaded != null:
			results.append(loaded)
		else:
			results.append(preset)
	return results


static func load_all_cards(force_reload: bool = false) -> Array[CardData]:
	var is_silent: bool = GameConstantsScript.silent_simulation
	var must_reload_from_disk: bool = force_reload or _cache_invalidated
	if not must_reload_from_disk:
		if is_silent and not _silent_all_cards_cache.is_empty():
			return _silent_all_cards_cache
		if not is_silent and not _all_cards_cache.is_empty():
			return _all_cards_cache

	var cards: Array[CardData] = []
	var dir := DirAccess.open(CARD_RESOURCES_DIR)
	if dir == null:
		return ensure_starter_cards()

	var seen_files: Dictionary = {}
	var cache_mode := ResourceLoader.CACHE_MODE_IGNORE if must_reload_from_disk else ResourceLoader.CACHE_MODE_REUSE
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var normalized_name := file_name.trim_suffix(".remap")
			if normalized_name.ends_with(".tres") and not seen_files.has(normalized_name):
				seen_files[normalized_name] = true
				var loaded := ResourceLoader.load(CARD_RESOURCES_DIR + normalized_name, "", cache_mode) as CardData
				if loaded != null:
					cards.append(loaded)
		file_name = dir.get_next()
	dir.list_dir_end()

	if cards.is_empty():
		return ensure_starter_cards()
	cards.sort_custom(compare_cards_by_faction)
	if is_silent:
		_silent_all_cards_cache = cards
	else:
		_all_cards_cache = cards
	_cache_invalidated = false
	return cards


static func get_faction_sort_rank(faction: GameConstants.Faction) -> int:
	match faction:
		GameConstants.Faction.LP:
			return 0
		GameConstants.Faction.VEDA:
			return 1
		GameConstants.Faction.ONMYODO:
			return 2
		GameConstants.Faction.NEUTRAL:
			return 99
		_:
			return 10 + int(faction)


static func compare_cards_by_faction(a: CardData, b: CardData) -> bool:
	var rank_a := get_faction_sort_rank(a.faction)
	var rank_b := get_faction_sort_rank(b.faction)
	if rank_a != rank_b:
		return rank_a < rank_b
	var emp_a := 0 if a.card_type == GameConstants.CardType.EMPEROR else 1
	var emp_b := 0 if b.card_type == GameConstants.CardType.EMPEROR else 1
	if emp_a != emp_b:
		return emp_a < emp_b
	return a.display_name.to_lower() < b.display_name.to_lower()


static func save_card(card_data: CardData) -> String:
	if card_data == null or card_data.id.strip_edges().is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CARD_RESOURCES_DIR))
	var safe_name := card_data.id.strip_edges().replace(" ", "_").replace(":", "").replace("'", "")
	var file_path := CARD_RESOURCES_DIR + safe_name + ".tres"
	var error_code := ResourceSaver.save(card_data, file_path)
	if error_code == OK:
		invalidate_cache()
		return file_path
	return ""


static func find_card_template(card_id: String) -> CardData:
	var clean_id := card_id.strip_edges()
	if clean_id.is_empty():
		return null
	if _template_cache.has(clean_id):
		return _template_cache[clean_id] as CardData
	var safe_name := clean_id.replace(" ", "_").replace(":", "").replace("'", "")
	var file_path := CARD_RESOURCES_DIR + safe_name + ".tres"
	if ResourceLoader.exists(file_path):
		var loaded := ResourceLoader.load(file_path) as CardData
		if loaded != null:
			_template_cache[clean_id] = loaded
			return loaded
	if _starter_presets_cache.is_empty():
		_starter_presets_cache = _build_starter_presets()
	for preset in _starter_presets_cache:
		if preset.id == clean_id or preset.display_name == clean_id:
			_template_cache[clean_id] = preset
			return preset
	return null


static func _build_starter_presets() -> Array[CardData]:
	var presets: Array[CardData] = []

	# 1. Katar (Veda Emperor Skill Artifact: +1/+0 for 3 turns, Emperor only)
	var katar_artifact := ArtifactData.new()
	katar_artifact.artifact_name = "Katar"
	katar_artifact.bonus_attack = 1
	katar_artifact.bonus_health = 0
	katar_artifact.duration_mode = GameConstants.EffectDuration.CUSTOM_TURNS
	katar_artifact.custom_turns = 3
	katar_artifact.allowed_target_type = GameConstants.TargetType.EMPEROR

	var katar_card := _make_card(
		"Katar", "Katar", "", GameConstants.CardType.ARTIFACT, GameConstants.Faction.VEDA,
		1, 1, 0, "res://Assets/CardAtlas/ArtifactAtlas.tres", Rect2i(0, 0, 207, 252),
		"Can only be equipped to the emperor. Gain +1/+0 for 3 turns."
	)
	katar_card.is_token = true
	katar_card.emperor_only = true
	katar_card.artifact_data = katar_artifact
	presets.append(katar_card)

	# 2. Emperor of Veda's Deities (PlayerActivation -> Equip Katar)
	var veda_emperor := _make_card(
		"VedaEmperor1", "Emperor of Veda's Deities", "Gagan Rajput",
		GameConstants.CardType.EMPEROR, GameConstants.Faction.VEDA,
		0, 0, 20, "res://Assets/CardAtlas/VedaUnitAtlas.tres", Rect2i(2, 1176, 207, 252),
		"Skill: Equip self with a 1/0 Katar (3 turns)."
	)
	var equip_action := EquipArtifactAction.new()
	equip_action.artifact_data = katar_artifact.clone_for_match()
	var self_selector := BoardTargetSelector.new()
	self_selector.team = GameConstants.TargetTeam.SELF
	self_selector.selection_mode = GameConstants.TargetSelection.SELF
	var veda_skill := CardEffect.new()
	veda_skill.effect_name = "Equip Katar"
	veda_skill.trigger = GameConstants.EffectTrigger.PLAYER_ACTIVATION
	veda_skill.uses_attack_action = true
	veda_skill.target_selector = self_selector
	veda_skill.actions.append(equip_action)
	veda_emperor.effects.append(veda_skill)
	presets.append(veda_emperor)

	# 3. Ganesa (Battlecry: Deal 1 damage to an allied Face-Up Hero)
	var ganesa := _make_card(
		"Ganesa", "Ganesa", "Mukul", GameConstants.CardType.HERO, GameConstants.Faction.VEDA,
		1, 1, 3, "res://Assets/CardAtlas/VedaUnitAtlas.tres", Rect2i(2, 1176, 207, 252),
		"Battlecry: Deal 1 damage to an allied Face-Up Hero."
	)
	var ganesa_selector := BoardTargetSelector.new()
	ganesa_selector.team = GameConstants.TargetTeam.ALLY
	ganesa_selector.target_type = GameConstants.TargetType.HERO
	ganesa_selector.state_filter = GameConstants.TargetState.FACE_UP
	ganesa_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	ganesa_selector.exclude_self = true
	var ganesa_value := FixedValue.new()
	ganesa_value.amount = 1
	var ganesa_action := DamageAction.new()
	ganesa_action.amount = ganesa_value
	var ganesa_effect := CardEffect.new()
	ganesa_effect.effect_name = "Ally Self-Harm"
	ganesa_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	ganesa_effect.target_selector = ganesa_selector
	ganesa_effect.actions.append(ganesa_action)
	ganesa.effects.append(ganesa_effect)
	presets.append(ganesa)

	# 4. Dasa (Battlecry: Deal 1 damage to all other Face-Up Heroes)
	var dasa := _make_card(
		"Dasa", "Dasa", "Varsha", GameConstants.CardType.HERO, GameConstants.Faction.VEDA,
		2, 2, 2, "res://Assets/CardAtlas/VedaUnitAtlas.tres", Rect2i(2, 1176, 207, 252),
		"Battlecry: Deal 1 damage to all other Face-Up Heroes."
	)
	var dasa_selector := BoardTargetSelector.new()
	dasa_selector.team = GameConstants.TargetTeam.ANY
	dasa_selector.target_type = GameConstants.TargetType.HERO
	dasa_selector.state_filter = GameConstants.TargetState.FACE_UP
	dasa_selector.selection_mode = GameConstants.TargetSelection.ALL
	dasa_selector.exclude_self = true
	var dasa_value := FixedValue.new()
	dasa_value.amount = 1
	var dasa_action := DamageAction.new()
	dasa_action.amount = dasa_value
	var dasa_effect := CardEffect.new()
	dasa_effect.effect_name = "AoE Hero Ping"
	dasa_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	dasa_effect.target_selector = dasa_selector
	dasa_effect.actions.append(dasa_action)
	dasa.effects.append(dasa_effect)
	presets.append(dasa)

	# 5. Tunda (Battlecry: Give allied Emperor Sacred Shield)
	var tunda := _make_card(
		"Tunda", "Tunda", "Pinak", GameConstants.CardType.HERO, GameConstants.Faction.VEDA,
		2, 2, 2, "res://Assets/CardAtlas/VedaUnitAtlas.tres", Rect2i(2, 1176, 207, 252),
		"Battlecry: Give the allied Emperor Sacred Shield."
	)
	var tunda_selector := BoardTargetSelector.new()
	tunda_selector.team = GameConstants.TargetTeam.ALLY
	tunda_selector.target_type = GameConstants.TargetType.EMPEROR
	tunda_selector.selection_mode = GameConstants.TargetSelection.ALL
	var shield_action := ApplyStatusAction.new()
	shield_action.status_type = GameConstants.StatusType.SACRED_SHIELD
	var tunda_effect := CardEffect.new()
	tunda_effect.effect_name = "Grant Sacred Shield"
	tunda_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	tunda_effect.target_selector = tunda_selector
	tunda_effect.actions.append(shield_action)
	tunda.effects.append(tunda_effect)
	presets.append(tunda)

	# 6. Emperor of Lost Paradise (PlayerActivation -> Apply LP Status Queue to Face-Up Unit)
	var lp_emperor := _make_card(
		"Emperor of Lost Paradise", "Emperor of Lost Paradise", "Patricia",
		GameConstants.CardType.EMPEROR, GameConstants.Faction.LP,
		0, 0, 20, "res://Assets/CardAtlas/LostParadiseUnitAtlas.tres", Rect2i(211, 1444, 207, 252),
		"Skill: Give a Face-Up unit the next Status Effect in your LP queue and advance the queue."
	)
	var lp_emp_selector := BoardTargetSelector.new()
	lp_emp_selector.team = GameConstants.TargetTeam.ANY
	lp_emp_selector.target_type = GameConstants.TargetType.ANY_UNIT
	lp_emp_selector.state_filter = GameConstants.TargetState.FACE_UP
	lp_emp_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	lp_emp_selector.is_targeted_spell_or_skill = true
	var queue_status_action := ApplyStatusAction.new()
	queue_status_action.use_lp_queue = true
	queue_status_action.advance_lp_queue = true
	var lp_skill := CardEffect.new()
	lp_skill.effect_name = "Apply Queued Curse"
	lp_skill.trigger = GameConstants.EffectTrigger.PLAYER_ACTIVATION
	lp_skill.uses_attack_action = true
	lp_skill.target_selector = lp_emp_selector
	lp_skill.actions.append(queue_status_action)
	lp_emperor.effects.append(lp_skill)
	presets.append(lp_emperor)

	# 7. Soul Smasher (Spell: 2 dmg to Face-Up Hero, or 4 if target has a negative status)
	var soul_smasher := _make_card(
		"Soul Smasher", "Soul Smasher", "", GameConstants.CardType.SPELL, GameConstants.Faction.LP,
		2, 0, 0, "res://Assets/CardAtlas/SpellAtlas1.tres", Rect2i(0, 0, 207, 252),
		"Deal 2 damage to a Face-Up Hero. If the target has a Status Effect, deal 4 damage instead."
	)
	var smasher_selector := BoardTargetSelector.new()
	smasher_selector.team = GameConstants.TargetTeam.ANY
	smasher_selector.target_type = GameConstants.TargetType.HERO
	smasher_selector.state_filter = GameConstants.TargetState.FACE_UP
	smasher_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	smasher_selector.is_targeted_spell_or_skill = true
	var status_condition := ConditionHasStatus.new()
	status_condition.any_negative_status = true
	var base_dmg := FixedValue.new()
	base_dmg.amount = 2
	var bonus_dmg := FixedValue.new()
	bonus_dmg.amount = 4
	var conditional_dmg := ConditionalValue.new()
	conditional_dmg.condition = status_condition
	conditional_dmg.if_true = bonus_dmg
	conditional_dmg.if_false = base_dmg
	var smasher_action := DamageAction.new()
	smasher_action.amount = conditional_dmg
	var smasher_effect := CardEffect.new()
	smasher_effect.effect_name = "Conditional Smash"
	smasher_effect.trigger = GameConstants.EffectTrigger.ON_ACTIVATE
	smasher_effect.target_selector = smasher_selector
	smasher_effect.actions.append(smasher_action)
	soul_smasher.effects.append(smasher_effect)
	presets.append(soul_smasher)

	# 8. Mammon (Deathrattle: Give all Face-Up Heroes a Status Effect)
	var mammon := _make_card(
		"Mammon", "Mammon", "Cash", GameConstants.CardType.HERO, GameConstants.Faction.LP,
		3, 3, 2, "res://Assets/CardAtlas/LostParadiseUnitAtlas.tres", Rect2i(211, 1444, 207, 252),
		"Deathrattle: Give all Face-Up Heroes on the board a Status Effect."
	)
	var mammon_selector := BoardTargetSelector.new()
	mammon_selector.team = GameConstants.TargetTeam.ANY
	mammon_selector.target_type = GameConstants.TargetType.HERO
	mammon_selector.state_filter = GameConstants.TargetState.FACE_UP
	mammon_selector.selection_mode = GameConstants.TargetSelection.ALL
	var mammon_action := ApplyStatusAction.new()
	mammon_action.use_lp_queue = true
	mammon_action.advance_lp_queue = true
	var mammon_effect := CardEffect.new()
	mammon_effect.effect_name = "Curse All Heroes"
	mammon_effect.trigger = GameConstants.EffectTrigger.ON_DEATH
	mammon_effect.target_selector = mammon_selector
	mammon_effect.actions.append(mammon_action)
	mammon.effects.append(mammon_effect)
	presets.append(mammon)

	# 10. Core Token & Artifact Templates (so scripts can write summon("Demon"), equip_artifact(self, "Katar"), etc.)
	var demon_token := _make_card(
		"Demon", "Demon", "", GameConstants.CardType.HERO, GameConstants.Faction.LP,
		6, 6, 6, "res://Assets/CardAtlas/LostParadiseUnitAtlas.tres", Rect2i(0, 0, 207, 252),
		"6/6 Demon token."
	)
	presets.append(demon_token)

	var mirror_token := _make_card(
		"Mirror Familiars", "Mirror Familiars", "Rosemary", GameConstants.CardType.HERO, GameConstants.Faction.LP,
		1, 0, 1, "res://Assets/CardAtlas/LostParadiseUnitAtlas.tres", Rect2i(0, 0, 207, 252),
		"Taunt."
	)
	mirror_token.innate_statuses.append(GameConstants.StatusType.TAUNT)
	presets.append(mirror_token)

	var frog_token := _make_card(
		"Frog", "Frog", "", GameConstants.CardType.HERO, GameConstants.Faction.LP,
		1, 1, 1, "res://Assets/CardAtlas/LostParadiseUnitAtlas.tres", Rect2i(0, 0, 207, 252),
		"1/1 Frog token."
	)
	frog_token.is_token = true
	presets.append(frog_token)

	var king_ashura := _make_card(
		"King Ashura", "King Ashura", "Jardin", GameConstants.CardType.EMPEROR, GameConstants.Faction.VEDA,
		0, 3, 10, "res://Assets/CardAtlas/VedaUnitAtlas.tres", Rect2i(2, 1176, 207, 252),
		"At the end of your turn, deal 3 damage to a surrounding enemy Face-Up unit."
	)
	presets.append(king_ashura)

	var insane_contract_art := ArtifactData.new()
	insane_contract_art.artifact_name = "Insane Contract"
	insane_contract_art.bonus_attack = 3
	insane_contract_art.bonus_health = 3
	insane_contract_art.duration_mode = GameConstants.EffectDuration.UNTIL_END_OF_TURN
	insane_contract_art.custom_turns = 1
	var insane_contract_card := _make_card(
		"Insane Contract", "Insane Contract", "", GameConstants.CardType.ARTIFACT, GameConstants.Faction.LP,
		2, 3, 3, "res://Assets/CardAtlas/ArtifactAtlas.tres", Rect2i(0, 0, 207, 252),
		"Gain +3/+3. At end of turn, gain a Status Effect and unequip."
	)
	insane_contract_card.card_script = "on_equip(self):\n    equip_artifact(self, \"Insane Contract\", atk=3, hp=3)\n\non_turn_end(ally_turn):\n    apply_lp_curse(self, 0, true)\n    unequip_artifact(self)\n"
	insane_contract_card.artifact_data = insane_contract_art
	var preset_compiler := CardScriptCompiler.new()
	preset_compiler.compile_into_card(insane_contract_card.card_script, insane_contract_card)
	presets.append(insane_contract_card)

	return presets


static func _make_card(
	card_id: String,
	title: String,
	char_name: String,
	card_type: GameConstants.CardType,
	faction: GameConstants.Faction,
	cost: int,
	atk: int,
	hp: int,
	atlas: String,
	region: Rect2i,
	desc: String
) -> CardData:
	var card_data := CardData.new()
	card_data.id = card_id
	card_data.display_name = title
	card_data.character_name = char_name
	card_data.card_type = card_type
	card_data.faction = faction
	card_data.ap_cost = cost
	card_data.attack = atk
	card_data.health = hp
	card_data.atlas_path = atlas
	card_data.atlas_region = region
	card_data.description = desc
	return card_data
