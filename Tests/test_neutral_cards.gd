extends SceneTree

## Headless load, compile, and behavioral test suite for Neutral faction cards.
## Run: godot --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_neutral_cards.gd

var tests_run: int = 0
var tests_failed: int = 0
var current_test_name: String = ""
var current_test_failed: bool = false


func _init() -> void:
	call_deferred("run_all")


func run_all() -> void:
	run_test("all_neutral_tres_load_compile_and_execute", test_all_neutral_cards)
	run_test("split_damage_sequential_hits_dullahan_diwe", test_split_damage_sequential_hits)
	run_test("etemmu_distance_damage_rework", test_etemmu_distance_damage)
	run_test("face_down_targeting_drud_sta_au_befana", test_face_down_targeting)
	run_test("zu_ignores_taunt_shield_invis_and_curses", test_zu_ignores_defenses)
	run_test("kalma_and_chonchon_deathrattle_denial", test_deathrattle_denial)
	run_test("culsu_citipati_bystanders_and_orphidon_cost_aura", test_bystanders_and_cost_aura)
	run_test("otso_behind_cain_move_jehu_step_sappo_swap", test_board_positioning_and_team_swap)
	run_test("mahr_randa_waillepen_erzulie_heros_ereshkigal_puadotaci", test_utility_and_stat_mechanics)
	run_test("ispusteke_and_tear_artifact_on_kill", test_ispusteke_and_tear)
	print("=== Neutral Faction Suite: %d run, %d failed ===" % [tests_run, tests_failed])
	quit(1 if tests_failed > 0 else 0)


func run_test(test_name: String, test_callable: Callable) -> void:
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


func make_mock_card(card_id: String, is_player_one: bool) -> BaseCard:
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var template := CardCatalog.find_card_template(card_id)
	assert_true(template != null, "Missing CardData template for '%s'" % card_id)
	var card: BaseCard = test_script.MockCard.new(card_id, is_player_one, template.attack, template.health, template.card_type)
	card.initialize_from_card_data(template.clone_for_match())
	card.is_player_card = is_player_one
	return card


func test_all_neutral_cards() -> void:
	tests_run += 1
	var expected_neutral_ids: Array[String] = [
		"Hai Uri", "Karuhaimu", "Beng", "Baba Yaga", "Lilith", "Fene", "Jall", "Utukku",
		"Hera", "Pulgasari", "Jahi", "Dokkaebi", "Yongkuei", "Lamastu", "Enoch", "Bilwis",
		"Dimme", "Puck", "Aigamuxa", "Apaosha", "Sri", "Matuku", "Belief Crystal",
		"Giribito", "Misfit", "Aesma", "Inguma", "Drud", "Puppeteer: Happy", "Wizard: Cid",
		"Blacksmith: Engel", "Iya", "Chert", "Besu", "Vetehinen", "Nintu", "Pairilas",
		"Diwe", "Itzam Cab Ain", "Lioumere", "Kunda", "Alardi", "Boruta", "Loco",
		"Simbacher", "Jehu", "Camazotz", "Sappo Feruso", "Randa", "Vodnik", "Bushasp",
		"Waillepen", "Mahr", "Irad", "Sta Au", "Torto", "Chonchon", "Tursas", "Oke",
		"Dullahan", "Erge", "Etemmu", "Cherufe", "Drug", "Eratemu", "Kalma", "Legba",
		"Culsu", "Mulla", "Citipati", "Vanth", "Erzulie Dantor", "Buruke", "Befana",
		"Orphidon", "Ljubi", "Grendel", "Heros", "Otso", "Zu", "Mot", "Ereshkigal",
		"Cain", "Puadotaci", "Ispusteke", "Tear",
	]
	var compiler := CardScriptCompiler.new()
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var verified_count := 0

	for card_id in expected_neutral_ids:
		var template := CardCatalog.find_card_template(card_id)
		assert_true(template != null, "Template not found for '%s'" % card_id)
		if template == null:
			continue
		assert_true(template.faction == GameConstants.Faction.NEUTRAL, "'%s' should be NEUTRAL faction" % card_id)
		var schema_issues := template.validate_schema()
		assert_true(schema_issues.is_empty(), "'%s' schema issues: %s" % [card_id, str(schema_issues)])
		if not template.card_script.strip_edges().is_empty():
			var recompile := compiler.compile(template.card_script)
			assert_true(recompile.success, "'%s' script failed recompile: %s" % [card_id, str(recompile.errors)])

		# Smoke-execute every trigger on a mock board
		var test_board = test_script.MockBoard.new(4, 4)
		var effect_manager := EffectManager.new()
		effect_manager.game_board = test_board
		var player1_emperor = test_script.MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
		var player2_emperor = test_script.MockCard.new("EmpP2", false, 0, 20, GameConstants.CardType.EMPEROR)
		var ally_hero = test_script.MockCard.new("AllyDummy", true, 2, 5)
		var enemy_hero = test_script.MockCard.new("EnemyDummy", false, 2, 5)
		var self_card = make_mock_card(card_id, true)
		test_board.place(player1_emperor, 0, 0)
		test_board.place(player2_emperor, 3, 3)
		test_board.place(ally_hero, 0, 1)
		test_board.place(enemy_hero, 2, 1)
		test_board.place(self_card, 1, 1)
		for unit in [player1_emperor, player2_emperor, ally_hero, enemy_hero, self_card]:
			effect_manager.register_unit(unit)
		effect_manager.apply_innate_statuses(self_card)
		for card_effect in self_card.card_data.effects:
			if card_effect == null:
				continue
			if card_effect.trigger == GameConstants.EffectTrigger.ON_ACTIVATE:
				effect_manager.trigger_spell_activation(self_card.card_data, 1, enemy_hero)
			else:
				effect_manager.trigger_card_effects(self_card, card_effect.trigger, enemy_hero, {"attacker": enemy_hero, "trigger_unit": enemy_hero})
		test_board.cleanup()
		for unit in [player1_emperor, player2_emperor, ally_hero, enemy_hero, self_card]:
			if is_instance_valid(unit):
				unit.free()
		verified_count += 1

	print("  -> Verified Neutral cards: %d / %d" % [verified_count, expected_neutral_ids.size()])
	assert_true(verified_count == expected_neutral_ids.size(), "All 84 Neutral cards must load and execute cleanly")


func test_split_damage_sequential_hits() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var recorded_steps: Array = []
	effect_manager.split_damage_step_handler = func(target_unit: BaseCard, damage_event: DamageEvent) -> void:
		recorded_steps.append({"target": target_unit.card_name, "dmg": damage_event.hp_damage_dealt})

	var dullahan := make_mock_card("Dullahan", true)
	var near_enemy := test_script.MockCard.new("NearEnemy", false, 2, 10)
	var far_enemy := test_script.MockCard.new("FarEnemy", false, 2, 10)
	test_board.place(dullahan, 1, 1)
	test_board.place(near_enemy, 2, 1) # Manhattan dist 1 (within 2)
	test_board.place(far_enemy, 3, 3) # Manhattan dist 4 (outside 2)
	effect_manager.register_unit(dullahan)
	effect_manager.register_unit(near_enemy)
	effect_manager.register_unit(far_enemy)

	effect_manager.resolve_card_entry_or_flip(dullahan, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(recorded_steps.size() == 3, "Dullahan must emit 3 sequential 1-damage steps, got %d" % recorded_steps.size())
	assert_true(near_enemy.current_health == 7, "NearEnemy within 2 tiles should take 3 total damage, got HP=%d" % near_enemy.current_health)
	assert_true(far_enemy.current_health == 10, "FarEnemy beyond 2 tiles must take 0 damage, got HP=%d" % far_enemy.current_health)

	# Now test Diwe Deathrattle (4 sequential 1-damage hits across all face-up units)
	recorded_steps.clear()
	var diwe := make_mock_card("Diwe", true)
	test_board.place(diwe, 0, 0)
	effect_manager.register_unit(diwe)
	diwe.current_health = 0
	effect_manager.handle_unit_lethal(diwe, effect_manager.build_context(diwe, GameConstants.EffectTrigger.ON_DEATH))
	assert_true(recorded_steps.size() == 4, "Diwe must emit 4 sequential 1-damage steps, got %d" % recorded_steps.size())

	test_board.cleanup()
	for unit in [dullahan, near_enemy, far_enemy, diwe]:
		if is_instance_valid(unit):
			unit.free()


func test_etemmu_distance_damage() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var etemmu := make_mock_card("Etemmu", true)
	var adj_enemy := test_script.MockCard.new("AdjEnemy", false, 1, 5)
	test_board.place(etemmu, 1, 1)
	test_board.place(adj_enemy, 1, 2) # distance 1
	effect_manager.register_unit(etemmu)
	effect_manager.register_unit(adj_enemy)

	effect_manager.on_turn_end(1)
	assert_true(adj_enemy.current_health == 4, "Etemmu should deal 1 dmg to adjacent enemy, got HP=%d" % adj_enemy.current_health)

	# Move enemy to distance 2 (grid (3, 1))
	test_board.board_slots[1][2].is_occupied = false
	test_board.board_slots[1][2].card_in_slot = null
	test_board.place(adj_enemy, 3, 1) # distance 2
	effect_manager.on_turn_end(1)
	assert_true(adj_enemy.current_health == 2, "Etemmu should deal 2 dmg to enemy 2 tiles away, got HP=%d" % adj_enemy.current_health)

	test_board.cleanup()
	for unit in [etemmu, adj_enemy]:
		if is_instance_valid(unit):
			unit.free()


func test_face_down_targeting() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	# Set up enemy set card (cost 3, has Battlecry that would damage P1 emperor if triggered)
	var enemy_set_low := make_mock_card("Dimme", false) # 4 AP, Battlecry: deal 3 to enemy emperor
	enemy_set_low.is_face_down = true
	var p1_emperor = test_script.MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 0)
	test_board.place(enemy_set_low, 2, 2)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(enemy_set_low)

	# 1. Drud seals enemy set card
	var drud := make_mock_card("Drud", true)
	test_board.place(drud, 1, 1)
	effect_manager.register_unit(drud)
	var drud_targets := effect_manager.get_card_enter_targeting_info(drud, 1)
	assert_true(drud_targets.get("candidates", []).has(enemy_set_low), "Drud must find face-down enemy set card as candidate")
	effect_manager.resolve_card_entry_or_flip(drud, true, GameConstants.TriggerSource.PLAYER_CHOICE, enemy_set_low)
	assert_true(effect_manager.status_system.has_status(enemy_set_low, GameConstants.StatusType.SEALED), "Drud must apply SEALED")
	assert_true(not effect_manager.status_system.can_unit_flip(enemy_set_low), "Sealed unit cannot actively flip")

	# 2. Sta Au flips enemy set card silently (no Dimme Battlecry!)
	var sta_au := make_mock_card("Sta Au", true)
	test_board.place(sta_au, 0, 1)
	effect_manager.register_unit(sta_au)
	effect_manager.resolve_card_entry_or_flip(sta_au, true, GameConstants.TriggerSource.PLAYER_CHOICE, enemy_set_low)
	assert_true(not enemy_set_low.is_face_down, "Sta Au must flip enemy set card face-up")
	assert_true(p1_emperor.current_health == 20, "Silent flip must NOT trigger Dimme Battlecry")

	# 3. Befana (cost 4) flips a cost-4 set card -> destroys target; flips a cost-6 set card -> destroys Befana
	var set_cheap := make_mock_card("Dimme", false) # cost 4
	set_cheap.is_face_down = true
	test_board.place(set_cheap, 3, 2)
	effect_manager.register_unit(set_cheap)
	var befana_win := make_mock_card("Befana", true)
	test_board.place(befana_win, 1, 2)
	effect_manager.register_unit(befana_win)
	effect_manager.resolve_card_entry_or_flip(befana_win, true, GameConstants.TriggerSource.PLAYER_CHOICE, set_cheap)
	assert_true(set_cheap.current_health <= 0 and befana_win.current_health > 0, "Befana must destroy <= 4 cost target")

	var set_expensive := make_mock_card("Mulla", false) # cost 6 > 4
	set_expensive.is_face_down = true
	test_board.place(set_expensive, 3, 1)
	effect_manager.register_unit(set_expensive)
	var befana_lose := make_mock_card("Befana", true)
	test_board.place(befana_lose, 2, 1)
	effect_manager.register_unit(befana_lose)
	effect_manager.resolve_card_entry_or_flip(befana_lose, true, GameConstants.TriggerSource.PLAYER_CHOICE, set_expensive)
	assert_true(befana_lose.current_health <= 0 and set_expensive.current_health > 0, "Befana must destroy self when target costs > 4")

	test_board.cleanup()
	for unit in [enemy_set_low, p1_emperor, drud, sta_au, set_cheap, befana_win, set_expensive, befana_lose]:
		if is_instance_valid(unit):
			unit.free()


func test_zu_ignores_defenses() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var zu := make_mock_card("Zu", true)
	var taunt_enemy := make_mock_card("Hera", false)
	var invis_shield_enemy := make_mock_card("Alardi", false) # Sacred Shield
	test_board.place(zu, 1, 1)
	test_board.place(taunt_enemy, 1, 0)
	test_board.place(invis_shield_enemy, 2, 1)
	for unit in [zu, taunt_enemy, invis_shield_enemy]:
		effect_manager.register_unit(unit)
		effect_manager.apply_innate_statuses(unit)
	effect_manager.status_system.apply_status(invis_shield_enemy, GameConstants.StatusType.INVISIBILITY)

	var valid_targets := effect_manager.status_system.get_valid_attack_targets(zu, test_board)
	assert_true(valid_targets.has(invis_shield_enemy), "Zu must be able to target Invisible enemy past Taunt")

	var hit_event := effect_manager.damage_system.apply_combat_damage(zu, invis_shield_enemy, zu.current_attack, effect_manager.build_context(zu, GameConstants.EffectTrigger.ON_ATTACK))
	assert_true(not hit_event.prevented and invis_shield_enemy.current_health == 0, "Zu must bypass Sacred Shield and deal 5 lethal damage")

	var cursed := effect_manager.status_system.apply_status(zu, GameConstants.StatusType.PARALYZED)
	assert_true(not cursed and not effect_manager.status_system.has_status(zu, GameConstants.StatusType.PARALYZED), "Zu must be immune to Status Effects")

	test_board.cleanup()
	for unit in [zu, taunt_enemy, invis_shield_enemy]:
		if is_instance_valid(unit):
			unit.free()


func test_deathrattle_denial() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var p1_emperor = test_script.MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var kalma := make_mock_card("Kalma", true)
	var utukku := make_mock_card("Utukku", false) # Deathrattle: deal 2 to random enemy
	test_board.place(p1_emperor, 0, 0)
	test_board.place(kalma, 1, 1)
	test_board.place(utukku, 2, 1)
	for unit in [p1_emperor, kalma, utukku]:
		effect_manager.register_unit(unit)
		effect_manager.apply_innate_statuses(unit)

	# Kalma kills Utukku -> Deathrattle suppressed!
	effect_manager.damage_system.apply_combat_damage(kalma, utukku, kalma.current_attack, effect_manager.build_context(kalma, GameConstants.EffectTrigger.ON_ATTACK))
	assert_true(utukku.current_health <= 0, "Kalma should kill Utukku")
	assert_true(p1_emperor.current_health == 20 and kalma.current_health == 4, "Kalma kill must suppress Utukku Deathrattle")

	# Chonchon removes enemy hero's Deathrattle
	var utukku_two := make_mock_card("Utukku", false)
	var chonchon := make_mock_card("Chonchon", true)
	test_board.place(utukku_two, 2, 2)
	test_board.place(chonchon, 1, 2)
	effect_manager.register_unit(utukku_two)
	effect_manager.register_unit(chonchon)
	var chonchon_info := effect_manager.get_card_enter_targeting_info(chonchon, 1)
	assert_true(chonchon_info.get("candidates", []).has(utukku_two), "Chonchon must target enemy hero with Deathrattle")
	effect_manager.resolve_card_entry_or_flip(chonchon, true, GameConstants.TriggerSource.PLAYER_CHOICE, utukku_two)
	utukku_two.current_health = 0
	effect_manager.handle_unit_lethal(utukku_two, effect_manager.build_context(utukku_two, GameConstants.EffectTrigger.ON_DEATH))
	assert_true(p1_emperor.current_health == 20 and chonchon.current_health == 3, "Utukku Deathrattle must be gone after Chonchon")

	test_board.cleanup()
	for unit in [p1_emperor, kalma, utukku, utukku_two, chonchon]:
		if is_instance_valid(unit):
			unit.free()


func test_bystanders_and_cost_aura() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	# 1. Culsu deals 1 damage whenever opponent plays a face-up hero
	var culsu := make_mock_card("Culsu", true)
	test_board.place(culsu, 0, 0)
	effect_manager.register_unit(culsu)
	var enemy_played := make_mock_card("Dokkaebi", false) # 3/4
	test_board.place(enemy_played, 2, 2)
	effect_manager.resolve_card_entry_or_flip(enemy_played, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(enemy_played.current_health == 3, "Culsu must deal 1 dmg to opponent's played face-up hero, got HP=%d" % enemy_played.current_health)

	# 2. Citipati makes both players draw 1 card whenever any set card is flipped up or destroyed
	var deck_filler_one := CardCatalog.find_card_template("Lilith").clone_for_match()
	var deck_filler_two := CardCatalog.find_card_template("Lilith").clone_for_match()
	var deck_filler_three := CardCatalog.find_card_template("Lilith").clone_for_match()
	var deck_filler_four := CardCatalog.find_card_template("Lilith").clone_for_match()
	effect_manager.zone_manager.set_deck(1, [deck_filler_one, deck_filler_two])
	effect_manager.zone_manager.set_deck(2, [deck_filler_three, deck_filler_four])
	var citipati := make_mock_card("Citipati", true)
	var ally_set := make_mock_card("Hai Uri", true)
	var enemy_set := make_mock_card("Hai Uri", false)
	ally_set.is_face_down = true
	enemy_set.is_face_down = true
	test_board.place(citipati, 0, 1)
	test_board.place(ally_set, 1, 1)
	test_board.place(enemy_set, 2, 1)
	effect_manager.register_unit(citipati)
	effect_manager.register_unit(ally_set)
	effect_manager.register_unit(enemy_set)
	ally_set.current_health = 0
	effect_manager.handle_unit_lethal(ally_set, effect_manager.build_context(ally_set, GameConstants.EffectTrigger.ON_DEATH))
	assert_true(
		effect_manager.zone_manager.hands[1].size() == 1 and effect_manager.zone_manager.hands[2].size() == 1,
		"Citipati must make both players draw 1 card on set card death, got P1=%d P2=%d" % [
			effect_manager.zone_manager.hands[1].size(),
			effect_manager.zone_manager.hands[2].size()
		]
	)
	enemy_set.is_face_down = false
	effect_manager.resolve_card_entry_or_flip(enemy_set, false, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(
		effect_manager.zone_manager.hands[1].size() == 2 and effect_manager.zone_manager.hands[2].size() == 2,
		"Citipati must make both players draw 1 card on set card flip-up, got P1=%d P2=%d" % [
			effect_manager.zone_manager.hands[1].size(),
			effect_manager.zone_manager.hands[2].size()
		]
	)

	# 3. Orphidon increases all hero costs by +1 while on board, reverts on death
	var orphidon := make_mock_card("Orphidon", true)
	test_board.place(orphidon, 1, 0)
	effect_manager.register_unit(orphidon)
	var hero_template := CardCatalog.find_card_template("Lilith") # base cost 2
	var spell_template := CardCatalog.find_card_template("Belief Crystal") # base cost 0
	assert_true(effect_manager.get_effective_card_cost(1, hero_template) == 3, "Orphidon must make P1 heroes cost +1")
	assert_true(effect_manager.get_effective_card_cost(2, hero_template) == 3, "Orphidon must make P2 heroes cost +1")
	assert_true(effect_manager.get_effective_card_cost(1, spell_template) == 0, "Orphidon must NOT increase spell cost")
	orphidon.current_health = 0
	effect_manager.handle_unit_lethal(orphidon, effect_manager.build_context(orphidon, GameConstants.EffectTrigger.ON_DEATH))
	assert_true(effect_manager.get_effective_card_cost(1, hero_template) == 2, "Hero cost must revert when Orphidon dies")

	test_board.cleanup()
	for unit in [culsu, enemy_played, citipati, ally_set, enemy_set, orphidon]:
		if is_instance_valid(unit):
			unit.free()


func test_board_positioning_and_team_swap() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	# 1. Otso damages enemy behind target even if primary target dies
	var otso := make_mock_card("Otso", true) # 5/4
	var front_enemy := make_mock_card("Lilith", false) # 3/2 (dies to 5 atk)
	var back_enemy := make_mock_card("Matuku", false)
	var back_initial_hp: int = back_enemy.current_health
	test_board.place(otso, 0, 1)
	test_board.place(front_enemy, 1, 1)
	test_board.place(back_enemy, 2, 1)
	for unit in [otso, front_enemy, back_enemy]:
		effect_manager.register_unit(unit)
	effect_manager.damage_system.apply_combat_damage(otso, front_enemy, otso.current_attack, effect_manager.build_context(otso, GameConstants.EffectTrigger.ON_ATTACK))
	effect_manager.trigger_card_effects(otso, GameConstants.EffectTrigger.ON_ATTACK, front_enemy)
	assert_true(front_enemy.current_health <= 0, "Front enemy should die to Otso")
	assert_true(back_enemy.current_health == back_initial_hp - 5, "Otso must deal 5 dmg to enemy behind target, got HP=%d" % back_enemy.current_health)

	# 2. Cain deals 1 damage to all enemy face-up units after moving
	var cain := make_mock_card("Cain", true)
	test_board.place(cain, 0, 3)
	effect_manager.register_unit(cain)
	effect_manager.notify_unit_moved(cain)
	assert_true(back_enemy.current_health == back_initial_hp - 6, "Cain on_move must deal 1 dmg to enemy face-up units, got HP=%d" % back_enemy.current_health)

	# 3. Jehu moves chosen hero 1 space in a random direction
	var jehu := make_mock_card("Jehu", true)
	test_board.place(jehu, 0, 0)
	effect_manager.register_unit(jehu)
	var before_pos: Vector2i = back_enemy.card_is_in_slot.data.grid_position
	effect_manager.resolve_card_entry_or_flip(jehu, true, GameConstants.TriggerSource.PLAYER_CHOICE, back_enemy)
	var after_pos: Vector2i = back_enemy.card_is_in_slot.data.grid_position
	var step_dist := absi(after_pos.x - before_pos.x) + absi(after_pos.y - before_pos.y)
	assert_true(step_dist == 1, "Jehu must move target exactly 1 orthogonal space, moved %d" % step_dist)

	# 4. Sappo Feruso switches teams with random enemy face-up hero
	var sappo := make_mock_card("Sappo Feruso", true)
	test_board.place(sappo, 3, 3)
	effect_manager.register_unit(sappo)
	effect_manager.resolve_card_entry_or_flip(sappo, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(not sappo.is_player_card and back_enemy.is_player_card, "Sappo Feruso must swap team ownership with enemy hero")

	test_board.cleanup()
	for unit in [otso, front_enemy, back_enemy, cain, jehu, sappo]:
		if is_instance_valid(unit):
			unit.free()


func test_utility_and_stat_mechanics() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	# 1. Ereshkigal doubles allied emperor HP and raises max limit
	var emp := test_script.MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	emp.current_health = 15
	var eresh := make_mock_card("Ereshkigal", true)
	test_board.place(emp, 0, 0)
	test_board.place(eresh, 0, 1)
	effect_manager.register_unit(emp)
	effect_manager.register_unit(eresh)
	effect_manager.resolve_card_entry_or_flip(eresh, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(emp.current_health == 30 and emp.base_health == 30, "Ereshkigal must double 15 HP -> 30/30, got %d/%d" % [emp.current_health, emp.base_health])

	# 2. Mahr swaps ATK & HP with allied hero
	var ally_small := make_mock_card("Hai Uri", true) # 1/1
	var mahr := make_mock_card("Mahr", true) # 4/6
	test_board.place(ally_small, 1, 0)
	test_board.place(mahr, 1, 1)
	effect_manager.register_unit(ally_small)
	effect_manager.register_unit(mahr)
	effect_manager.resolve_card_entry_or_flip(mahr, true, GameConstants.TriggerSource.PLAYER_CHOICE, ally_small)
	assert_true(mahr.current_attack == 1 and mahr.current_health == 1, "Mahr should receive ally's 1/1 stats")
	assert_true(ally_small.current_attack == 4 and ally_small.current_health == 6, "Ally should receive Mahr's 4/6 stats")

	# 3. Randa extends allied artifact duration by +3 turns
	var katar := CardCatalog.find_card_template("Katar").artifact_data.clone_for_match() # 3 turns
	effect_manager.equip_artifact(emp, katar)
	var randa := make_mock_card("Randa", true)
	test_board.place(randa, 2, 0)
	effect_manager.register_unit(randa)
	effect_manager.resolve_card_entry_or_flip(randa, true, GameConstants.TriggerSource.PLAYER_CHOICE, emp)
	var snap := effect_manager.get_artifact_sync_snapshot(emp)
	assert_true(int(snap.get("artifact_turns", 0)) == 6, "Randa must extend 3-turn Katar to 6 turns, got %d" % int(snap.get("artifact_turns", 0)))

	# 4. Waillepen reduces random hand card cost by 3
	effect_manager.zone_manager.add_card_to_hand(1, "Matuku", 1) # cost 10
	var waillepen := make_mock_card("Waillepen", true)
	test_board.place(waillepen, 2, 1)
	effect_manager.register_unit(waillepen)
	waillepen.current_health = 0
	effect_manager.handle_unit_lethal(waillepen, effect_manager.build_context(waillepen, GameConstants.EffectTrigger.ON_DEATH))
	var hand_card: CardData = effect_manager.zone_manager.hands[1][0]
	assert_true(hand_card.ap_cost == 7, "Waillepen must reduce 10-cost hand card to 7, got %d" % hand_card.ap_cost)

	# 5. Erzulie Dantor transforms into 1/1 copy of Puadotaci (keeps Taunt + end-of-turn full heal!)
	var puado := make_mock_card("Puadotaci", false) # 6/8 Taunt
	test_board.place(puado, 3, 3)
	effect_manager.register_unit(puado)
	effect_manager.apply_innate_statuses(puado)
	puado.current_health = 2
	effect_manager.on_turn_end(2)
	assert_true(puado.current_health == 8, "Puadotaci must heal fully at end of turn, got HP=%d" % puado.current_health)

	var erzulie := make_mock_card("Erzulie Dantor", true)
	test_board.place(erzulie, 3, 2)
	effect_manager.register_unit(erzulie)
	effect_manager.resolve_card_entry_or_flip(erzulie, true, GameConstants.TriggerSource.PLAYER_CHOICE, puado)
	assert_true(erzulie.card_name == "Puadotaci" and erzulie.current_attack == 1 and erzulie.current_health == 1, "Erzulie Dantor must transform into 1/1 Puadotaci")
	assert_true(erzulie.is_player_card and effect_manager.status_system.has_status(erzulie, GameConstants.StatusType.TAUNT), "Transformed Erzulie Dantor must keep owner team and copy Taunt")

	# 6. Heros destroys highest-cost face-up hero (Puadotaci 8, Ereshkigal 8, or transformed Erzulie 8 -> one of them dies, Heros survives)
	var heros := make_mock_card("Heros", true)
	test_board.place(heros, 3, 0)
	effect_manager.register_unit(heros)
	effect_manager.resolve_card_entry_or_flip(heros, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(heros.current_health > 0 and (puado.current_health <= 0 or eresh.current_health <= 0 or erzulie.current_health <= 0), "Heros must destroy highest-cost other hero and survive")

	# 7. Mot has attack range 3
	var mot := make_mock_card("Mot", true)
	assert_true(mot.current_attack_range == 3, "Mot must have attack range 3, got %d" % mot.current_attack_range)

	test_board.cleanup()
	for unit in [emp, eresh, ally_small, mahr, randa, waillepen, puado, erzulie, heros, mot]:
		if is_instance_valid(unit):
			unit.free()


func test_ispusteke_and_tear() -> void:
	tests_run += 1
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var ispusteke_data := CardCatalog.find_card_template("Ispusteke")
	var tear_data := CardCatalog.find_card_template("Tear")
	assert_true(ispusteke_data != null and tear_data != null, "Ispusteke and Tear templates must exist")
	assert_true(ispusteke_data.ap_cost == 4 and ispusteke_data.attack == 3 and ispusteke_data.health == 3, "Ispusteke must be 4 AP 3/3")
	assert_true(ispusteke_data.rarity == GameConstants.Rarity.R and ispusteke_data.character_name == "Carol", "Ispusteke must be R rarity with character Carol")
	assert_true(tear_data.card_type == GameConstants.CardType.ARTIFACT and tear_data.is_token and tear_data.ap_cost == 2, "Tear must be 2 AP token Artifact")
	assert_true(tear_data.artifact_data != null and tear_data.artifact_data.allowed_target_type == GameConstants.TargetType.HERO, "Tear must be Hero-only")
	assert_true(tear_data.artifact_data.get_effective_duration() == 3, "Tear duration must be 3 turns")

	var player1_emperor = test_script.MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var player2_emperor = test_script.MockCard.new("EmpP2", false, 0, 20, GameConstants.CardType.EMPEROR)
	var ally_hero = test_script.MockCard.new("AllyHero", true, 4, 5, GameConstants.CardType.HERO)
	var enemy_hero = test_script.MockCard.new("EnemyHero", false, 4, 5, GameConstants.CardType.HERO)
	var enemy_victim_combat = test_script.MockCard.new("EnemyVictimCombat", false, 1, 3, GameConstants.CardType.HERO)
	var enemy_victim_destroy = test_script.MockCard.new("EnemyVictimDestroy", false, 1, 5, GameConstants.CardType.HERO)
	var ally_victim = test_script.MockCard.new("AllyVictim", true, 1, 2, GameConstants.CardType.HERO)
	var ispusteke := make_mock_card("Ispusteke", true)

	test_board.place(player1_emperor, 0, 0)
	test_board.place(player2_emperor, 3, 3)
	test_board.place(ally_hero, 0, 1)
	test_board.place(enemy_hero, 3, 1)
	test_board.place(enemy_victim_combat, 1, 1)
	test_board.place(enemy_victim_destroy, 2, 1)
	test_board.place(ally_victim, 3, 2)
	test_board.place(ispusteke, 0, 2)
	for unit in [player1_emperor, player2_emperor, ally_hero, enemy_hero, enemy_victim_combat, enemy_victim_destroy, ally_victim, ispusteke]:
		effect_manager.register_unit(unit)

	# 1. Tear is Hero-only: cannot be equipped on Emperor
	assert_true(not effect_manager.equip_artifact(player1_emperor, tear_data.artifact_data), "Tear must NOT equip to Emperor")

	# 2. Ispusteke Battlecry equips Tear onto selected allied face-up Hero (and selector is ALLY-only)
	var isp_selector: BoardTargetSelector = ispusteke_data.effects[0].target_selector as BoardTargetSelector
	assert_true(isp_selector != null and isp_selector.team == GameConstants.TargetTeam.ALLY, "Ispusteke Battlecry selector must target ALLY heroes only")
	assert_true("allied Hero" in ispusteke_data.description, "Ispusteke description must specify allied Hero")
	effect_manager.resolve_card_entry_or_flip(ispusteke, true, GameConstants.TriggerSource.PLAYER_CHOICE, ally_hero)
	assert_true(ally_hero.equipped_artifact != null and ally_hero.equipped_artifact.artifact_name == "Tear", "Ispusteke Battlecry must equip Tear to selected Hero")
	var snap := effect_manager.get_artifact_sync_snapshot(ally_hero)
	assert_true(int(snap.get("artifact_turns", 0)) == 3, "Tear must start with 3 turns remaining, got %d" % int(snap.get("artifact_turns", 0)))

	# 3. Damage/combat kill by equipped Hero deals 2 damage to enemy emperor
	var damage_ctx := effect_manager.build_context(ally_hero, GameConstants.EffectTrigger.ON_ATTACK, enemy_victim_combat)
	effect_manager.damage_system.apply_combat_damage(ally_hero, enemy_victim_combat, 4, damage_ctx)
	assert_true(enemy_victim_combat.current_health <= 0, "Combat victim should be destroyed")
	assert_true(player2_emperor.current_health == 18, "Tear must deal 2 damage to P2 emperor on damage kill, got %d" % player2_emperor.current_health)

	# 4. Non-damage instant DestroyAction attributed to alive equipped Hero also triggers ON_KILL
	var destroy_ctx := effect_manager.build_context(ally_hero, GameConstants.EffectTrigger.ON_ATTACK, enemy_victim_destroy)
	var destroy_action := DestroyAction.new()
	destroy_action.execute(destroy_ctx, [enemy_victim_destroy])
	assert_true(enemy_victim_destroy.current_health <= 0, "DestroyAction victim should be destroyed")
	assert_true(player2_emperor.current_health == 16, "Tear must deal 2 damage to P2 emperor on non-damage destroy, got %d" % player2_emperor.current_health)

	# 5. If Tear is equipped to an enemy Hero, kills by that hero damage P1 emperor (enemy relative to holder)
	effect_manager.equip_artifact(enemy_hero, tear_data.artifact_data)
	var enemy_kill_ctx := effect_manager.build_context(enemy_hero, GameConstants.EffectTrigger.ON_ATTACK, ally_victim)
	effect_manager.damage_system.apply_combat_damage(enemy_hero, ally_victim, 4, enemy_kill_ctx)
	assert_true(player1_emperor.current_health == 18, "Enemy Hero with Tear must damage P1 emperor on kill, got %d" % player1_emperor.current_health)

	# 6. Mutual lethal (equipped Hero dies in same batch): ON_KILL must NOT fire
	var mutual_ally = test_script.MockCard.new("MutualAlly", true, 3, 2, GameConstants.CardType.HERO)
	var mutual_enemy = test_script.MockCard.new("MutualEnemy", false, 3, 2, GameConstants.CardType.HERO)
	test_board.place(mutual_ally, 1, 2)
	test_board.place(mutual_enemy, 2, 2)
	effect_manager.register_unit(mutual_ally)
	effect_manager.register_unit(mutual_enemy)
	effect_manager.equip_artifact(mutual_ally, tear_data.artifact_data)
	var mutual_ctx := effect_manager.build_context(mutual_ally, GameConstants.EffectTrigger.ON_ATTACK, mutual_enemy)
	effect_manager.begin_atomic_tick()
	effect_manager.damage_system.apply_combat_damage(mutual_ally, mutual_enemy, 3, mutual_ctx)
	effect_manager.damage_system.apply_combat_damage(mutual_enemy, mutual_ally, 3, mutual_ctx)
	effect_manager.end_atomic_tick(mutual_ctx)
	assert_true(player2_emperor.current_health == 16, "Mutual lethal must NOT trigger Tear ON_KILL, got %d" % player2_emperor.current_health)

	# 7. Tear expires after 3 turns of its owner
	effect_manager.on_turn_end(1)
	assert_true(ally_hero.equipped_artifact != null, "Tear should remain after 1 owner turn")
	effect_manager.on_turn_end(1)
	assert_true(ally_hero.equipped_artifact != null, "Tear should remain after 2 owner turns")
	effect_manager.on_turn_end(1)
	assert_true(ally_hero.equipped_artifact == null, "Tear should expire after 3 owner turns")

	test_board.cleanup()
	for unit in [player1_emperor, player2_emperor, ally_hero, enemy_hero, enemy_victim_combat, enemy_victim_destroy, ally_victim, ispusteke, mutual_ally, mutual_enemy]:
		if is_instance_valid(unit):
			unit.free()
