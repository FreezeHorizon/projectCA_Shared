extends SceneTree

## Headless verification & audit test suite for Onmyodo faction cards and mechanics.
## Run: godot --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_onmyodo_cards.gd

const EffectTestScript := preload("res://Shared/Tests/test_effect_system.gd")

var tests_run: int = 0
var tests_failed: int = 0
var current_test_name: String = ""
var current_test_failed: bool = false


func _init() -> void:
	call_deferred("run_all")


func run_all() -> void:
	run_test("all_55_onmyodo_resources_load_and_compile", test_all_55_onmyodo_resources_load_and_compile)
	run_test("emperor_skill_summons_yo_kotsu", test_emperor_skill_summons_yo_kotsu)
	run_test("aoandon_within_2_temp_atk_buff", test_aoandon_within_2_temp_atk_buff)
	run_test("ao_oni_aka_oni_deck_summon_pair", test_ao_oni_aka_oni_deck_summon_pair)
	run_test("umibozu_adjacent_and_tenjokudari_around", test_umibozu_adjacent_and_tenjokudari_around)
	run_test("hannya_enma_ameonna_futakuchi", test_hannya_enma_ameonna_futakuchi)
	run_test("ibaraki_douji_and_kiyohime_death_watchers", test_ibaraki_douji_and_kiyohime_death_watchers)
	run_test("yamauba_1hp_enter_watcher", test_yamauba_1hp_enter_watcher)
	run_test("hashihime_and_zashiki_warashi_continuous_auras", test_hashihime_and_zashiki_warashi_continuous_auras)
	run_test("onihitokuchi_and_enenra_combat_triggers", test_onihitokuchi_and_enenra_combat_triggers)
	run_test("nure_onna_and_kitsunebi_transforms", test_nure_onna_and_kitsunebi_transforms)
	run_test("onmyodo_artifacts_spear_onikiri_tengu", test_onmyodo_artifacts_spear_onikiri_tengu)
	run_test("onmyodo_spells_buff_removal_swarm", test_onmyodo_spells_buff_removal_swarm)
	run_test("psychic_bind_and_katakirauwa_self_destruct", test_psychic_bind_and_katakirauwa_self_destruct)
	run_test("murder_ritual_tamamo_hiyo_and_spirit_liberation", test_murder_ritual_tamamo_hiyo_and_spirit_liberation)
	run_test("hundred_evils_and_naruto_chain", test_hundred_evils_and_naruto_chain)
	run_test("ghost_curse_in_place_death_chain_and_freed_buff_safety", test_ghost_curse_in_place_death_chain_and_freed_buff_safety)
	run_test("kurozuka_wanyudo_nurarihyon", test_kurozuka_wanyudo_nurarihyon)
	run_test("hinoenma_persistent_buff_and_yo_kotsu_offering", test_hinoenma_persistent_buff_and_yo_kotsu_offering)
	run_test("onmyodo_ploys_ceremony_barren_soul_chariot", test_onmyodo_ploys_ceremony_barren_soul_chariot)
	run_test("onmyodo_deck_validation", test_onmyodo_deck_validation)
	run_test("naruto_sequential_hops_with_jarri", test_naruto_sequential_hops_with_jarri)
	run_test("nurarihyon_per_hit_force_attack_steps", test_nurarihyon_per_hit_force_attack_steps)
	run_test("katakirauwa_self_destruct_deathrattle_dedup", test_katakirauwa_self_destruct_deathrattle_dedup)

	print("=== Onmyodo Faction Test Suite: %d run, %d failed ===" % [tests_run, tests_failed])
	quit(1 if tests_failed > 0 else 0)


func run_test(test_name: String, test_callable: Callable) -> void:
	tests_run += 1
	current_test_name = test_name
	current_test_failed = false
	test_callable.call()
	if current_test_failed:
		tests_failed += 1
		print("  [FAIL] ", test_name)
	else:
		print("  [PASS] ", test_name)


func assert_true(condition: bool, failure_message: String) -> void:
	if not condition:
		current_test_failed = true
		printerr("    ASSERT FAILED (%s): %s" % [current_test_name, failure_message])


func assert_equal(actual: Variant, expected: Variant, failure_message: String) -> void:
	if actual != expected:
		current_test_failed = true
		printerr("    ASSERT FAILED (%s): %s (expected=%s, actual=%s)" % [
			current_test_name, failure_message, str(expected), str(actual)
		])


func create_test_env() -> Dictionary:
	var board = EffectTestScript.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = board
	var spawned_units: Array = []

	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_pid: int) -> BaseCard:
		var token = EffectTestScript.MockCard.new(template_data.id, owner_pid == 1, template_data.attack, template_data.health, template_data.card_type)
		token.initialize_from_card_data(template_data)
		board.place(token, slot_node.data.grid_position.x, slot_node.data.grid_position.y)
		effect_manager.register_unit(token)
		effect_manager.apply_innate_statuses(token)
		spawned_units.append(token)
		return token

	return {
		"board": board,
		"em": effect_manager,
		"spawned": spawned_units,
	}


func spawn_unit(env: Dictionary, card_id: String, is_player1: bool, col: int, row: int, trigger_enter: bool = false, selected_target: Variant = null):
	var card_data := CardCatalog.find_card_template(card_id)
	assert_true(card_data != null, "Template '%s' must exist in CardCatalog" % card_id)
	var unit = EffectTestScript.MockCard.new(card_data.id, is_player1, card_data.attack, card_data.health, card_data.card_type)
	unit.initialize_from_card_data(card_data)
	env["board"].place(unit, col, row)
	env["em"].register_unit(unit)
	env["em"].apply_innate_statuses(unit)
	if trigger_enter:
		env["em"].trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ENTER, selected_target)
	return unit


func test_all_55_onmyodo_resources_load_and_compile() -> void:
	CardCatalog.invalidate_cache()
	var all_cards := CardCatalog.load_all_cards()
	var onmyodo_cards: Array[CardData] = []
	for card_item in all_cards:
		if card_item != null and card_item.faction == GameConstants.Faction.ONMYODO:
			onmyodo_cards.append(card_item)
	assert_equal(onmyodo_cards.size(), 58, "Expected all 58 Onmyodo CardData resources (including 3 Ploys)")

	var compiler := CardScriptCompiler.new()
	for card_data in onmyodo_cards:
		var schema_issues := card_data.validate_schema()
		assert_true(schema_issues.is_empty(), "Schema issues on '%s': %s" % [card_data.id, str(schema_issues)])
		assert_true(not card_data.atlas_path.is_empty(), "Missing atlas_path on '%s'" % card_data.id)
		assert_true(not card_data.full_art_path.is_empty(), "Missing full_art_path on '%s'" % card_data.id)
		if not card_data.card_script.strip_edges().is_empty():
			var probe := card_data.clone_for_match()
			var compile_res := compiler.compile_into_card(card_data.card_script, probe, true)
			assert_true(compile_res.success, "Card '%s' failed strict recompile: %s" % [card_data.id, str(compile_res.errors)])

	var shuten := CardCatalog.find_card_template("Shuten Douji")
	assert_true(shuten != null, "Shuten Douji must load")
	assert_equal(shuten.move_range, 2, "Shuten Douji move_range must be 2")
	assert_equal(shuten.attacks_per_turn, 2, "Shuten Douji attacks_per_turn must be 2")
	assert_true(shuten.innate_statuses.has(GameConstants.StatusType.CHARGE), "Shuten Douji must have CHARGE")
	assert_true(shuten.innate_statuses.has(GameConstants.StatusType.SACRED_SHIELD), "Shuten Douji must have SACRED_SHIELD")


func test_emperor_skill_summons_yo_kotsu() -> void:
	var env := create_test_env()
	var emp = spawn_unit(env, "Emperor of Onmyodo", true, 0, 0)
	var targeting: Dictionary = env["em"].get_emperor_skill_targeting_info(emp, 1)
	assert_equal(str(targeting.get("mode", "")), "slot", "Emperor of Onmyodo skill must use empty-slot targeting mode")
	var candidates: Array = targeting.get("candidates", [])
	assert_equal(candidates.size(), 15, "Emperor of Onmyodo should offer all 15 empty slots on 4x4 board")
	var chosen_slot = env["board"].board_slots[2][3]
	assert_true(candidates.has(chosen_slot), "Chosen empty slot (2,3) must be in candidates")
	env["em"].resolve_emperor_skill(emp, 1, [chosen_slot])
	assert_equal(env["spawned"].size(), 1, "Emperor of Onmyodo skill should summon 1 Yo Kotsu")
	if env["spawned"].size() == 1:
		var token: BaseCard = env["spawned"][0]
		assert_equal(token.card_data.id, "Yo Kotsu", "Summoned token should be Yo Kotsu")
		assert_equal(token.current_attack, 1, "Yo Kotsu ATK should be 1")
		assert_equal(token.current_health, 1, "Yo Kotsu HP should be 1")
		assert_equal(token.card_is_in_slot.data.grid_position, Vector2i(2, 3), "Yo Kotsu must be placed on the exact selected slot (2,3)")


func test_aoandon_within_2_temp_atk_buff() -> void:
	var env := create_test_env()
	var near_ally = spawn_unit(env, "Kappa", true, 1, 1)
	var far_ally = spawn_unit(env, "Kappa", true, 3, 3)
	var aoandon = spawn_unit(env, "Aoandon", true, 0, 0)
	var targeting: Dictionary = env["em"].get_card_enter_targeting_info(aoandon, 1)
	var candidates: Array = targeting.get("candidates", [])
	assert_true(candidates.has(near_ally), "Aoandon should be able to target ally at Manhattan distance 2")
	assert_true(not candidates.has(far_ally), "Aoandon must NOT target ally beyond distance 2")
	env["em"].trigger_card_effects(aoandon, GameConstants.EffectTrigger.ON_ENTER, near_ally)
	assert_equal(near_ally.current_attack, 4, "Near ally should gain +2 ATK (2 -> 4)")
	env["em"].on_turn_end(1)
	assert_equal(near_ally.current_attack, 2, "Aoandon +2 ATK buff should expire at end of turn")


func test_ao_oni_aka_oni_deck_summon_pair() -> void:
	var env := create_test_env()
	env["em"].zone_manager.decks[1] = [CardCatalog.find_card_template("Aka-Oni")]
	var ao_oni = spawn_unit(env, "Ao-Oni", true, 1, 1)
	var ctx: EffectContext = env["em"].build_context(ao_oni, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, ao_oni, 5, ctx)
	assert_true(env["em"].zone_manager.decks[1].is_empty(), "Ao-Oni deathrattle should pull Aka-Oni from deck")
	var found_hook := false
	for entry in env["em"].script_hook_log:
		if entry.get("hook") == "summon_from_deck" and entry.get("args", [""])[0] == "Aka-Oni":
			found_hook = true
	assert_true(found_hook, "Ao-Oni should record summon_from_deck('Aka-Oni')")


func test_umibozu_adjacent_and_tenjokudari_around() -> void:
	var env := create_test_env()
	var umi = spawn_unit(env, "Umibozu", true, 1, 1, true)
	assert_equal(env["spawned"].size(), 1, "Umibozu should summon 1 Umi-Yurei")
	if env["spawned"].size() == 1:
		var token: BaseCard = env["spawned"][0]
		assert_equal(token.card_data.id, "Umi-Yurei", "Token should be Umi-Yurei")
		var dist: int = abs(token.card_is_in_slot.data.grid_position.x - 1) + abs(token.card_is_in_slot.data.grid_position.y - 1)
		assert_equal(dist, 1, "Umi-Yurei must be summoned orthogonally adjacent to Umibozu")

	var env2 := create_test_env()
	var tenjo = spawn_unit(env2, "Tenjokudari", true, 2, 2, true)
	assert_equal(env2["spawned"].size(), 1, "Tenjokudari should summon 1 copy of itself")
	if env2["spawned"].size() == 1:
		var copy_unit: BaseCard = env2["spawned"][0]
		assert_equal(copy_unit.card_data.id, "Tenjokudari", "Summoned copy must be Tenjokudari")
		var dx: int = abs(copy_unit.card_is_in_slot.data.grid_position.x - 2)
		var dy: int = abs(copy_unit.card_is_in_slot.data.grid_position.y - 2)
		assert_equal(maxi(dx, dy), 1, "Tenjokudari copy must be in a surrounding 1-tile space")


func test_hannya_enma_ameonna_futakuchi() -> void:
	var env := create_test_env()
	var enemy_emp = spawn_unit(env, "Emperor of Onmyodo", false, 3, 3)
	var enemy_kappa = spawn_unit(env, "Kappa", false, 2, 2)
	var enemy_big = spawn_unit(env, "Enenra", false, 2, 1)
	assert_true(env["em"].status_system.has_status(enemy_kappa, GameConstants.StatusType.TAUNT), "Enemy Kappa starts with TAUNT")

	spawn_unit(env, "Hannya", true, 0, 2, true, enemy_kappa)
	assert_true(not env["em"].status_system.has_status(enemy_kappa, GameConstants.StatusType.TAUNT), "Hannya must remove TAUNT")

	spawn_unit(env, "Enma", true, 0, 1, true, enemy_big)
	assert_equal(enemy_big.current_health, 1, "Enma must set enemy Hero HP to 1")

	var adj_ally = spawn_unit(env, "Yo Kotsu", true, 1, 0)
	spawn_unit(env, "Ameonna", true, 0, 0, true)
	assert_equal(adj_ally.current_attack, 2, "Ameonna must buff adjacent allied Hero ATK (+1)")

	var futakuchi = spawn_unit(env, "Futakuchi-onna", true, 1, 1)
	var ctx: EffectContext = env["em"].build_context(futakuchi, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, futakuchi, 5, ctx)
	assert_equal(enemy_emp.current_health, 18, "Futakuchi-onna Deathrattle must deal 2 damage to enemy Emperor")


func test_ibaraki_douji_and_kiyohime_death_watchers() -> void:
	var env := create_test_env()
	var enemy_emp = spawn_unit(env, "Emperor of Onmyodo", false, 3, 3)
	var ibaraki = spawn_unit(env, "Ibaraki Douji", true, 0, 0)
	var kiyohime = spawn_unit(env, "Kiyohime", true, 0, 1)
	var kappa = spawn_unit(env, "Kappa", true, 1, 0)
	var yo_kotsu = spawn_unit(env, "Yo Kotsu", true, 1, 1)

	var ctx1: EffectContext = env["em"].build_context(kappa, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, kappa, 5, ctx1)
	assert_equal(ibaraki.current_attack, 4, "Ibaraki Douji gains +1 ATK when Kappa dies")
	assert_equal(enemy_emp.current_health, 20, "Kiyohime must NOT fire when non-Yo-Kotsu ally dies")

	var ctx2: EffectContext = env["em"].build_context(yo_kotsu, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, yo_kotsu, 5, ctx2)
	assert_equal(ibaraki.current_attack, 5, "Ibaraki Douji gains +1 ATK when Yo Kotsu dies")
	assert_equal(enemy_emp.current_health, 19, "Kiyohime must deal 1 damage to enemy unit when Yo Kotsu dies")


func test_yamauba_1hp_enter_watcher() -> void:
	var env := create_test_env()
	spawn_unit(env, "Yamauba", true, 0, 0)
	var one_hp_ally = spawn_unit(env, "Kappa", true, 1, 0, true)
	var two_hp_ally = spawn_unit(env, "Futakuchi-onna", true, 0, 1, true)
	assert_equal(one_hp_ally.current_health, 2, "Yamauba must give entering 1-HP allied Hero +1 HP (1 -> 2)")
	assert_equal(two_hp_ally.current_health, 2, "Yamauba must NOT buff entering 2-HP allied Hero")


func test_hashihime_and_zashiki_warashi_continuous_auras() -> void:
	var env := create_test_env()
	var hashi = spawn_unit(env, "Hashihime", true, 0, 0)
	var zashiki = spawn_unit(env, "Zashiki Warashi", true, 0, 1)
	var yo_kotsu = spawn_unit(env, "Yo Kotsu", true, 1, 0)
	env["em"].refresh_continuous_auras()
	assert_equal(hashi.current_attack, 2, "Hashihime should gain +2 ATK from 2 other allied Heroes")
	assert_true(env["em"].status_system.has_status(yo_kotsu, GameConstants.StatusType.CHARGE), "Zashiki Warashi must grant Yo Kotsu CHARGE")

	var ctx: EffectContext = env["em"].build_context(yo_kotsu, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, yo_kotsu, 5, ctx)
	env["em"].refresh_continuous_auras()
	assert_equal(hashi.current_attack, 1, "Hashihime ATK should drop to +1 when 1 ally dies")


func test_onihitokuchi_and_enenra_combat_triggers() -> void:
	var env := create_test_env()
	var oni = spawn_unit(env, "Onihitokuchi", true, 1, 1)
	var enemy_attacker = spawn_unit(env, "Enenra", false, 2, 1)

	# Spell damage must NOT trigger Onihitokuchi's combat destroy
	var spell_ctx: EffectContext = env["em"].build_context(enemy_attacker, GameConstants.EffectTrigger.ON_DAMAGED)
	env["em"].damage_system.apply_effect_damage(enemy_attacker, oni, 1, spell_ctx)
	assert_true(enemy_attacker.current_health > 0, "Spell damage must NOT trigger Onihitokuchi destroy")

	# Combat attack MUST deal damage to Onihitokuchi AND destroy the attacking Hero
	var combat_ctx: EffectContext = env["em"].build_context(enemy_attacker, GameConstants.EffectTrigger.ON_ATTACK)
	env["em"].damage_system.apply_combat_damage(enemy_attacker, oni, 2, combat_ctx, false)
	assert_equal(oni.current_health, 1, "Onihitokuchi should still take combat damage (3 -> 1)")
	assert_true(enemy_attacker.current_health <= 0, "Onihitokuchi must destroy the attacking Hero after combat damage")

	# Enenra transfers incoming combat damage to random allied Yo Kotsu
	var env2 := create_test_env()
	var enenra = spawn_unit(env2, "Enenra", true, 1, 1)
	var yo_kotsu = spawn_unit(env2, "Yo Kotsu", true, 0, 1)
	var attacker = spawn_unit(env2, "Kasha", false, 2, 1)
	var combat_ctx2: EffectContext = env2["em"].build_context(attacker, GameConstants.EffectTrigger.ON_ATTACK)
	env2["em"].damage_system.apply_combat_damage(attacker, enenra, 3, combat_ctx2, false)
	assert_equal(enenra.current_health, 4, "Enenra must take 0 damage when Yo Kotsu absorbs the hit")
	assert_true(yo_kotsu.current_health <= 0, "Allied Yo Kotsu must take the transferred 3 damage and die")


func test_nure_onna_and_kitsunebi_transforms() -> void:
	var env := create_test_env()
	var yo_kotsu = spawn_unit(env, "Yo Kotsu", true, 1, 1)
	spawn_unit(env, "Nure Onna", true, 0, 1, true, yo_kotsu)
	assert_equal(yo_kotsu.card_data.id, "Goriki Oni", "Nure Onna must transform Yo Kotsu into Goriki Oni")
	assert_equal(yo_kotsu.current_attack, 5, "Goriki Oni ATK must be 5")
	assert_equal(yo_kotsu.current_health, 5, "Goriki Oni HP must be 5")

	var env2 := create_test_env()
	var kitsunebi = spawn_unit(env2, "Kitsunebi", true, 0, 0)
	spawn_unit(env2, "Shuten Douji", true, 1, 0)
	env2["em"].on_turn_start(1)
	assert_equal(kitsunebi.card_data.id, "Shuten Douji", "Kitsunebi must transform into random allied Hero at start of turn")


func test_onmyodo_artifacts_spear_onikiri_tengu() -> void:
	var env := create_test_env()
	var holder = spawn_unit(env, "Kappa", true, 1, 1)
	var adj_ally = spawn_unit(env, "Yo Kotsu", true, 1, 2)

	var spear := CardCatalog.find_card_template("Spirit Spear")
	env["em"].equip_artifact(holder, spear.artifact_data)
	assert_equal(holder.current_attack, 5, "Spirit Spear must grant +3 ATK (2 -> 5)")

	var tengu := CardCatalog.find_card_template("Tengu Feathers")
	env["em"].equip_artifact(holder, tengu.artifact_data)
	assert_equal(holder.current_attack, 2, "Replacing Spirit Spear with Tengu Feathers restores ATK to 2")
	assert_equal(holder.base_attacks_per_turn, 2, "Tengu Feathers must grant 2 attacks per turn")
	env["em"].remove_equipped_artifact(holder)
	assert_equal(holder.base_attacks_per_turn, 1, "Unequipping Tengu Feathers must restore 1 attack per turn")

	var onikiri := CardCatalog.find_card_template("Onikiri")
	env["em"].equip_artifact(holder, onikiri.artifact_data)
	assert_equal(holder.current_attack, 3, "Onikiri must grant +1 ATK (2 -> 3)")
	var ctx: EffectContext = env["em"].build_context(holder, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, holder, 5, ctx)
	assert_equal(adj_ally.current_attack, 2, "Onikiri Deathrattle must give surrounding allied Hero +1 ATK")


func test_onmyodo_spells_buff_removal_swarm() -> void:
	var env := create_test_env()
	var a1 = spawn_unit(env, "Yo Kotsu", true, 0, 0)
	var a2 = spawn_unit(env, "Yo Kotsu", true, 1, 0)
	var e1 = spawn_unit(env, "Enenra", false, 3, 3)

	var blood := CardCatalog.find_card_template("Monsters Blood")
	env["em"].trigger_spell_activation(blood, 1)
	assert_equal(a1.current_attack, 2, "Monster's Blood must buff allied Heroes +1/+1")
	assert_equal(a2.current_health, 2, "Monster's Blood must buff allied Heroes +1/+1")

	var pass_spell := CardCatalog.find_card_template("Heavenly Pass")
	env["em"].trigger_spell_activation(pass_spell, 1, e1, [e1])
	assert_equal(e1.current_health, 2, "Heavenly Pass must deal 2 damage (= 2 allied Heroes) to Enenra (4 -> 2)")

	var trinity := CardCatalog.find_card_template("Trinity of Souls")
	env["em"].trigger_spell_activation(trinity, 1)
	assert_true(e1.current_health <= 0, "Trinity of Souls must destroy random enemy Hero")

	var wrath := CardCatalog.find_card_template("Summoned Wrath")
	env["em"].trigger_spell_activation(wrath, 1)
	assert_equal(env["spawned"].size(), 4, "Summoned Wrath must summon 4 Yo Kotsu")

	var mball := CardCatalog.find_card_template("Monster Ball")
	env["em"].trigger_spell_activation(mball, 1)
	assert_true(a1.card_data.id != "Yo Kotsu" and a1.card_data.faction == GameConstants.Faction.ONMYODO, "Monster Ball must transform Yo Kotsu into an Onmyodo Hero")


func test_psychic_bind_and_katakirauwa_self_destruct() -> void:
	var env := create_test_env()
	var enemy_emp = spawn_unit(env, "Emperor of Onmyodo", false, 1, 1)
	var pbind := CardCatalog.find_card_template("Psychic Bind")
	env["em"].trigger_spell_activation(pbind, 1)
	assert_equal(env["spawned"].size(), 15, "Psychic Bind must fill all 15 empty slots on 4x4 board with Katakirauwa")
	env["em"].on_turn_end(1)
	# 4 orthogonally adjacent Katakirauwas around (1,1) self-destruct and deal 1 damage each = 4 damage
	assert_equal(enemy_emp.current_health, 16, "4 adjacent Katakirauwas must self-destruct at end of turn for 4 total damage (20 -> 16)")


func test_murder_ritual_tamamo_hiyo_and_spirit_liberation() -> void:
	var env := create_test_env()
	spawn_unit(env, "Yo Kotsu", true, 0, 0)
	spawn_unit(env, "Yo Kotsu", true, 1, 0)
	spawn_unit(env, "Yo Kotsu", true, 2, 0)
	var ritual := CardCatalog.find_card_template("Murder Ritual")
	env["em"].trigger_spell_activation(ritual, 1)
	assert_equal(env["spawned"].size(), 1, "Murder Ritual must summon 1 Tamamo-no-Mae")
	if env["spawned"].size() == 1:
		var tamamo: BaseCard = env["spawned"][0]
		assert_equal(tamamo.card_data.id, "Tamamo-no-Mae", "Summoned unit must be Tamamo-no-Mae")
		assert_equal(tamamo.current_attack, 6, "Tamamo ATK must be 2x3 = 6")
		assert_equal(tamamo.current_health, 6, "Tamamo HP must be 2x3 = 6")
		var ctx: EffectContext = env["em"].build_context(tamamo, GameConstants.EffectTrigger.ON_DEATH)
		env["em"].damage_system.apply_effect_damage(null, tamamo, 10, ctx)
		var hiyo_count := 0
		for deck_item in env["em"].zone_manager.decks[1]:
			if deck_item is CardData and (deck_item as CardData).id == "Hiyo":
				hiyo_count += 1
		assert_equal(hiyo_count, 3, "Tamamo-no-Mae Deathrattle must shuffle 3 Hiyos into deck")

	# Spirit Liberation: +3 ATK now, 3 damage at end of turn
	var env2 := create_test_env()
	var ally = spawn_unit(env2, "Enenra", true, 0, 0)
	var lib := CardCatalog.find_card_template("Spirit Liberation")
	env2["em"].trigger_spell_activation(lib, 1, ally, [ally])
	assert_equal(ally.current_attack, 9, "Spirit Liberation must give +3 ATK (6 -> 9)")
	assert_equal(ally.current_health, 4, "Spirit Liberation must not damage before end of turn")
	env2["em"].on_turn_end(1)
	assert_equal(ally.current_health, 1, "Spirit Liberation must deal 3 damage at end of turn (4 -> 1)")


func test_hundred_evils_and_naruto_chain() -> void:
	var env := create_test_env()
	env["em"].zone_manager.player_ap[1] = 2
	spawn_unit(env, "Yo Kotsu", true, 0, 0)
	spawn_unit(env, "Yo Kotsu", true, 0, 1)
	var target_hero = spawn_unit(env, "Kappa", true, 1, 0)
	var evils := CardCatalog.find_card_template("100 Evils")
	env["em"].trigger_spell_activation(evils, 1, target_hero, [target_hero])
	assert_equal(int(env["em"].zone_manager.player_ap[1]), 4, "100 Evils must grant +2 AP for 2 Yo Kotsu (2 -> 4)")
	assert_equal(target_hero.current_attack, 4, "100 Evils must give +2/+2 for 2 Yo Kotsu (ATK 2 -> 4)")
	assert_equal(target_hero.current_health, 3, "100 Evils must give +2/+2 for 2 Yo Kotsu (HP 1 -> 3)")

	# Naruto chain: 3 enemies adjacent in a line with 2 HP each -> all 3 die in chain!
	var env2 := create_test_env()
	var e1 = spawn_unit(env2, "Futakuchi-onna", false, 1, 1)
	var e2 = spawn_unit(env2, "Futakuchi-onna", false, 2, 1)
	var e3 = spawn_unit(env2, "Futakuchi-onna", false, 3, 1)
	var naruto := CardCatalog.find_card_template("Naruto")
	env2["em"].trigger_spell_activation(naruto, 1, e1, [e1])
	assert_true(e1.current_health <= 0, "Naruto must kill first 2-HP enemy")
	assert_true(e2.current_health <= 0, "Naruto must chain to surrounding second 2-HP enemy")
	assert_true(e3.current_health <= 0, "Naruto must chain to surrounding third 2-HP enemy")


func test_ghost_curse_in_place_death_chain_and_freed_buff_safety() -> void:
	var env := create_test_env()
	var h1 = spawn_unit(env, "Hashihime", true, 1, 1)
	var h2 = spawn_unit(env, "Kappa", true, 2, 1)
	var aoandon = spawn_unit(env, "Aoandon", true, 0, 1)
	env["em"].trigger_card_effects(aoandon, GameConstants.EffectTrigger.ON_ENTER, h2)
	assert_equal(h2.current_attack, 4, "Aoandon should give Kappa +2 temp ATK")

	var ghost_curse := CardCatalog.find_card_template("Ghost Curse")
	env["em"].trigger_spell_activation(ghost_curse, 1)

	# Destroy Kappa -> Yo Kotsu must spawn in Kappa's EXACT freed slot (2,1)
	var ctx1: EffectContext = env["em"].build_context(h2, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, h2, 5, ctx1)
	h2.free() # Simulate freed node before end-of-turn temp buff expiration!
	var slot_21 = env["board"].board_slots[2][1]
	assert_true(slot_21.is_occupied and is_instance_valid(slot_21.card_in_slot), "Ghost Curse must spawn Yo Kotsu in Kappa's freed slot (2,1)")
	if is_instance_valid(slot_21.card_in_slot):
		assert_equal(slot_21.card_in_slot.card_data.id, "Yo Kotsu", "Unit spawned at (2,1) must be Yo Kotsu")

	# Destroy Hashihime -> Yo Kotsu must spawn in Hashihime's EXACT freed slot (1,1)
	var ctx2: EffectContext = env["em"].build_context(h1, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, h1, 10, ctx2)
	var slot_11 = env["board"].board_slots[1][1]
	assert_true(slot_11.is_occupied and is_instance_valid(slot_11.card_in_slot), "Ghost Curse must spawn Yo Kotsu in Hashihime's freed slot (1,1)")
	if is_instance_valid(slot_11.card_in_slot):
		assert_equal(slot_11.card_in_slot.card_data.id, "Yo Kotsu", "Unit spawned at (1,1) must be Yo Kotsu")

	# End turn must NOT crash on freed h2 in _temporary_stat_buffs
	env["em"].on_turn_end(1)
	assert_true(true, "on_turn_end survived freed unit in _temporary_stat_buffs")


func test_kurozuka_wanyudo_nurarihyon() -> void:
	# Kurozuka copies Futakuchi-onna's Deathrattle (deal 2 dmg to enemy Emperor)
	var env := create_test_env()
	var enemy_emp = spawn_unit(env, "Emperor of Onmyodo", false, 3, 3)
	var futa = spawn_unit(env, "Futakuchi-onna", false, 2, 2)
	var kuro = spawn_unit(env, "Kurozuka", true, 0, 0, true, futa)
	var ctx: EffectContext = env["em"].build_context(kuro, GameConstants.EffectTrigger.ON_DEATH)
	env["em"].damage_system.apply_effect_damage(null, kuro, 5, ctx)
	assert_equal(enemy_emp.current_health, 18, "Kurozuka must execute copied Futakuchi-onna Deathrattle (20 -> 18)")

	# Wanyudo destroys allied Yo Kotsu, moves to its space (1,1), and deals 2 damage to adjacent enemy at (2,1)
	var env2 := create_test_env()
	var yoko = spawn_unit(env2, "Yo Kotsu", true, 1, 1)
	var enemy_adj = spawn_unit(env2, "Enenra", false, 2, 1)
	var wanyudo = spawn_unit(env2, "Wanyudo", true, 0, 0, true, yoko)
	assert_true(yoko.current_health <= 0, "Wanyudo must destroy selected Yo Kotsu")
	assert_equal(wanyudo.card_is_in_slot.data.grid_position, Vector2i(1, 1), "Wanyudo must move onto destroyed Yo Kotsu's slot (1,1)")
	assert_equal(enemy_adj.current_health, 2, "Wanyudo must deal 2 damage to adjacent enemy Enenra (4 -> 2)")

	# Nurarihyon forces all allied Yo Kotsu to attack selected enemy unit
	var env3 := create_test_env()
	spawn_unit(env3, "Yo Kotsu", true, 0, 0)
	spawn_unit(env3, "Yo Kotsu", true, 0, 1)
	spawn_unit(env3, "Yo Kotsu", true, 0, 2)
	var enemy_emp3 = spawn_unit(env3, "Emperor of Onmyodo", false, 3, 3)
	spawn_unit(env3, "Nurarihyon", true, 1, 1, true, enemy_emp3)
	assert_equal(enemy_emp3.current_health, 17, "3 allied Yo Kotsu must attack enemy Emperor for 3 total damage (20 -> 17)")


func test_hinoenma_persistent_buff_and_yo_kotsu_offering() -> void:
	var env := create_test_env()
	var existing_yoko = spawn_unit(env, "Yo Kotsu", true, 0, 0)
	spawn_unit(env, "Hinoenma", true, 1, 0, true)
	assert_equal(existing_yoko.current_attack, 2, "Hinoenma must buff existing Yo Kotsu ATK (1 -> 2)")
	assert_equal(existing_yoko.current_health, 2, "Hinoenma must buff existing Yo Kotsu HP (1 -> 2)")

	# Future summoned Yo Kotsu must ALSO receive +1/+1 automatically!
	var emp = spawn_unit(env, "Emperor of Onmyodo", true, 0, 1)
	var chosen_slot = env["board"].board_slots[2][2]
	env["em"].resolve_emperor_skill(emp, 1, [chosen_slot])
	var future_yoko: BaseCard = chosen_slot.card_in_slot
	assert_true(is_instance_valid(future_yoko), "Emperor skill should summon future Yo Kotsu")
	if is_instance_valid(future_yoko):
		assert_equal(future_yoko.current_attack, 2, "Future summoned Yo Kotsu must inherit Hinoenma +1 ATK")
		assert_equal(future_yoko.current_health, 2, "Future summoned Yo Kotsu must inherit Hinoenma +1 HP")

	# Yo Kotsu Offering: destroys 2 Yo Kotsu and summons a random 2-cost Hero
	var env2 := create_test_env()
	spawn_unit(env2, "Yo Kotsu", true, 0, 0)
	spawn_unit(env2, "Yo Kotsu", true, 0, 1)
	var offering := CardCatalog.find_card_template("Yo Kotsu Offering")
	env2["em"].trigger_spell_activation(offering, 1)
	assert_equal(env2["spawned"].size(), 1, "Yo Kotsu Offering must summon 1 random Hero")
	if env2["spawned"].size() == 1:
		var summoned_hero: BaseCard = env2["spawned"][0]
		assert_equal(summoned_hero.card_data.ap_cost, 2, "Summoned Hero cost must equal number of Yo Kotsu destroyed (2)")


func test_onmyodo_ploys_ceremony_barren_soul_chariot() -> void:
	var env := create_test_env()
	var enemy_emp = spawn_unit(env, "Emperor of Onmyodo", false, 3, 3)
	var ceremony = spawn_unit(env, "Ceremony Ploy", true, 0, 0)
	var barren = spawn_unit(env, "Barren Bones", true, 1, 1)
	var chariot = spawn_unit(env, "Soul Chariot", true, 0, 2)
	assert_true(not ceremony.can_retaliate and not barren.can_retaliate and not chariot.can_retaliate, "All 3 Onmyodo Ploys must have can_retaliate = false")

	env["em"].register_timed_ploy(ceremony, 1, 3)
	env["em"].register_timed_ploy(barren, 1, 3)
	env["em"].register_timed_ploy(chariot, 1, 3)
	assert_equal(env["em"].get_timed_ploy_turns_remaining(ceremony), 3, "Ploy timer must start at 3 turns")

	# Playing a Hero triggers Soul Chariot (+1/+1) AND Ceremony Ploy (-1 self, -1 random enemy)
	var kappa = spawn_unit(env, "Kappa", true, 0, 1, true)
	assert_equal(kappa.current_attack, 3, "Soul Chariot must give entered Hero +1 ATK (2 -> 3)")
	assert_equal(kappa.current_health, 2, "Soul Chariot must give entered Hero +1 HP (1 -> 2)")
	assert_equal(ceremony.current_health, 7, "Ceremony Ploy must take 1 self-damage (8 -> 7)")
	assert_equal(enemy_emp.current_health, 19, "Ceremony Ploy must deal 1 damage to enemy unit (20 -> 19)")

	# End of turn 1: Barren Bones summons Yo Kotsu (which ALSO triggers Soul Chariot & Ceremony Ploy!), timer ticks 3 -> 2
	env["em"].on_turn_end(1)
	assert_equal(env["spawned"].size(), 1, "Barren Bones must summon 1 Yo Kotsu at end of turn")
	if env["spawned"].size() == 1:
		var spawned_yoko: BaseCard = env["spawned"][0]
		assert_equal(spawned_yoko.current_attack, 2, "Barren Bones Yo Kotsu must get Soul Chariot +1/+1 (ATK 1 -> 2)")
		assert_equal(spawned_yoko.current_health, 2, "Barren Bones Yo Kotsu must get Soul Chariot +1/+1 (HP 1 -> 2)")
	assert_equal(env["em"].get_timed_ploy_turns_remaining(ceremony), 2, "Ploy timer must tick down to 2 after 1 turn")

	# 2 more turns -> Ploys expire after 3 turns total
	env["em"].on_turn_end(1)
	env["em"].on_turn_end(1)
	assert_true(ceremony.current_health <= 0 and barren.current_health <= 0 and chariot.current_health <= 0, "All 3 timed Ploys must expire after 3 turns")


func test_onmyodo_deck_validation() -> void:
	var deck := DeckData.new()
	deck.deck_name = "Onmyodo Test Deck"
	deck.emperor_id = "Emperor of Onmyodo"
	deck.card_ids = [
		"Kappa", "Kappa", "Nekomata", "Nekomata", "Oitekebori", "Oitekebori",
		"Futakuchi-onna", "Futakuchi-onna", "Aoandon", "Aoandon",
		"Ao-Oni", "Ao-Oni", "Aka-Oni", "Aka-Oni", "Spirit Spear", "Spirit Spear",
		"Ameonna", "Ameonna", "Kasha", "Kasha", "Ibaraki Douji", "Ibaraki Douji",
		"Monsters Blood", "Monsters Blood", "Heavenly Pass", "Heavenly Pass",
		"Spirit Liberation", "Spirit Liberation", "Shuten Douji", "Murder Ritual"
	]
	var res := DeckValidator.validate_deck(deck)
	assert_true(bool(res.get("valid", false)), "Valid 30-card Onmyodo deck failed validation: %s" % str(res.get("errors", [])))

	# Cross-faction card must be rejected
	deck.card_ids[0] = "Asmodeus"
	var bad_res := DeckValidator.validate_deck(deck)
	assert_true(not bool(bad_res.get("valid", false)), "LP card in Onmyodo deck must fail validation")


func test_naruto_sequential_hops_with_jarri() -> void:
	var env := create_test_env()
	var jarri = spawn_unit(env, "Jarri", true, 0, 0)
	var enemy_a = spawn_unit(env, "Enenra", false, 1, 1)
	enemy_a.current_health = 3
	enemy_a.max_health = 3
	var enemy_b = spawn_unit(env, "Kappa", false, 1, 2)
	enemy_b.current_health = 1
	enemy_b.max_health = 1
	var enemy_c = spawn_unit(env, "Enenra", false, 2, 1)
	enemy_c.current_health = 3
	enemy_c.max_health = 3

	var damage_log: Array[Dictionary] = []
	env["em"].split_damage_step_handler = func(target_unit: BaseCard, damage_event: DamageEvent) -> void:
		damage_log.append({
			"target": target_unit,
			"amount": damage_event.amount,
			"hp_dealt": damage_event.hp_damage_dealt,
			"died": damage_event.target_died,
		})

	var naruto := CardCatalog.find_card_template("Naruto")
	env["em"].trigger_spell_activation(naruto, 1, enemy_a, [enemy_a])

	assert_true(enemy_a.current_health <= 0, "Naruto hop 0 must kill Enemy A")
	assert_true(enemy_b.current_health <= 0, "Jarri death trigger after hop 0 must kill 1-HP Enemy B")
	assert_true(enemy_c.current_health <= 0, "Naruto hop 1 must recast onto surviving Enemy C and kill it")
	assert_true(jarri.current_health > 0, "Jarri must survive its own exclude(self) triggers")

	# Verify exact causal ordering: Hop 0 on enemy_a MUST be followed by Jarri 1-dmg ping BEFORE Hop 1 (3-dmg) hits enemy_c!
	var hop0_idx: int = -1
	var first_jarri_idx: int = -1
	var hop1_idx: int = -1
	for log_idx in range(damage_log.size()):
		var entry: Dictionary = damage_log[log_idx]
		if hop0_idx == -1 and entry["target"] == enemy_a and int(entry["amount"]) == 3:
			hop0_idx = log_idx
		elif hop0_idx != -1 and first_jarri_idx == -1 and int(entry["amount"]) == 1:
			first_jarri_idx = log_idx
		elif hop0_idx != -1 and hop1_idx == -1 and entry["target"] == enemy_c and int(entry["amount"]) == 3:
			hop1_idx = log_idx

	assert_true(hop0_idx == 0, "First damage event must be Naruto Hop 0 on Enemy A (got idx %d)" % hop0_idx)
	assert_true(first_jarri_idx > hop0_idx and first_jarri_idx < hop1_idx, "Jarri trigger (idx %d) must resolve sequentially AFTER Hop 0 (%d) and BEFORE Naruto Hop 1 (%d)" % [first_jarri_idx, hop0_idx, hop1_idx])


func test_nurarihyon_per_hit_force_attack_steps() -> void:
	var env := create_test_env()
	var yoko_1 = spawn_unit(env, "Yo Kotsu", true, 0, 0)
	var yoko_2 = spawn_unit(env, "Yo Kotsu", true, 0, 1)
	var yoko_3 = spawn_unit(env, "Yo Kotsu", true, 0, 2)
	var target_enemy = spawn_unit(env, "Enenra", false, 2, 1)
	target_enemy.current_attack = 0
	target_enemy.current_health = 5
	target_enemy.max_health = 5

	var step_def_hps: Array[int] = []
	var step_attackers: Array[BaseCard] = []
	env["em"].force_attack_step_handler = func(attacker: BaseCard, _defender: BaseCard, _atk_hp: int, def_hp: int, _atk_dead: bool, _def_dead: bool) -> void:
		step_attackers.append(attacker)
		step_def_hps.append(def_hp)

	var nurarihyon = spawn_unit(env, "Nurarihyon", true, 1, 0)
	env["em"].trigger_card_effects(nurarihyon, GameConstants.EffectTrigger.ON_ENTER, target_enemy)

	assert_equal(step_def_hps.size(), 3, "Nurarihyon must emit 3 per-hit force_attack steps for 3 Yo Kotsu")
	assert_equal(step_def_hps, [4, 3, 2], "Nurarihyon must sync defender HP per strike (5 -> 4 -> 3 -> 2), not all up-front")
	assert_true(step_attackers.has(yoko_1) and step_attackers.has(yoko_2) and step_attackers.has(yoko_3), "All 3 Yo Kotsu must report individual attack steps")


func test_katakirauwa_self_destruct_deathrattle_dedup() -> void:
	var env := create_test_env()
	var enemy_emp = spawn_unit(env, "Emperor of Onmyodo", false, 1, 1)
	var kata = spawn_unit(env, "Katakirauwa", true, 1, 0)
	env["em"].on_turn_end(1)
	assert_equal(enemy_emp.current_health, 19, "Katakirauwa self-destruct must deal 1 damage (20 -> 19)")
	# Calling handle_unit_lethal a second time on the already self-destructed Katakirauwa must be a no-op
	env["em"].handle_unit_lethal(kata, env["em"].build_context(kata, GameConstants.EffectTrigger.ON_DEATH))
	assert_equal(enemy_emp.current_health, 19, "Duplicate lethal call on Katakirauwa must not trigger Deathrattle twice")

	# CombatUtil batch visual dedup helper: only first Katakirauwa in a simultaneous batch triggers the pop
	assert_true(CombatUtil.should_play_katakirauwa_deathrattle_pop("Katakirauwa", false), "First Katakirauwa in batch must allow deathrattle pop")
	assert_true(not CombatUtil.should_play_katakirauwa_deathrattle_pop("Katakirauwa", true), "Subsequent Katakirauwa in same batch must deduplicate deathrattle pop")
	assert_true(CombatUtil.should_play_katakirauwa_deathrattle_pop("Sabina", true), "Non-Katakirauwa deathrattles must remain unaffected")
