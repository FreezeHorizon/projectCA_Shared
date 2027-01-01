extends SceneTree

## Headless compiler + execution test suite for ALL Veda's Deities cards.
## Run: godot --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_veda_cards.gd

var tests_run: int = 0
var tests_failed: int = 0
var current_test_name: String = ""
var current_test_failed: bool = false


func _init() -> void:
	call_deferred("run_all")


func run_all() -> void:
	run_test("all_veda_cards_compile_and_execute", test_all_veda_cards)
	run_test("veda_signature_mechanics", test_veda_signature_mechanics)
	run_test("veda_damage_interceptors", test_veda_damage_interceptors)
	print("=== Veda's Deities Script Suite: %d run, %d failed ===" % [tests_run, tests_failed])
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


func test_all_veda_cards() -> void:
	tests_run += 1
	var compiler := CardScriptCompiler.new()
	var veda_scripts: Dictionary = get_all_veda_card_scripts()
	var compiled_count := 0
	var executed_count := 0

	for card_name in veda_scripts.keys():
		var script_text: String = veda_scripts[card_name]
		var card_data := CardData.new()
		card_data.id = card_name
		card_data.display_name = card_name
		card_data.faction = GameConstants.Faction.VEDA
		card_data.attack = 2
		card_data.health = 4

		var compile_result := compiler.compile_into_card(script_text, card_data)
		assert_true(compile_result.success, "Card '%s' failed to compile: %s" % [card_name, ", ".join(compile_result.errors)])
		if not compile_result.success:
			continue
		compiled_count += 1

		var ok := execute_card_smoke(card_data)
		assert_true(ok, "Card '%s' failed during execution" % card_name)
		if ok:
			executed_count += 1

	print("  -> Compiled: %d / %d, Executed cleanly: %d / %d" % [
		compiled_count, veda_scripts.size(), executed_count, veda_scripts.size()
	])
	assert_true(
		compiled_count == veda_scripts.size() and executed_count == veda_scripts.size(),
		"All Veda cards must compile and execute"
	)


func execute_card_smoke(card_data: CardData) -> bool:
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var spawned_units: Array = []
	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_pid: int) -> BaseCard:
		var token = test_script.MockCard.new(template_data.id, owner_pid == 1, template_data.attack, template_data.health)
		token.initialize_from_card_data(template_data)
		test_board.place(token, slot_node.data.grid_position.x, slot_node.data.grid_position.y)
		effect_manager.register_unit(token)
		effect_manager.apply_innate_statuses(token)
		spawned_units.append(token)
		return token

	var player1_emperor = test_script.MockCard.new("EmpVeda", true, 1, 20, GameConstants.CardType.EMPEROR)
	player1_emperor.current_health = 10
	var player2_emperor = test_script.MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var ally_hero = test_script.MockCard.new("AllyHero", true, 2, 5)
	ally_hero.current_health = 3 # injured
	var enemy_hero = test_script.MockCard.new("EnemyHero", false, 2, 5)
	enemy_hero.current_health = 3 # injured
	var self_card = test_script.MockCard.new(card_data.id, true, 3, 4)
	self_card.initialize_from_card_data(card_data)

	test_board.place(player1_emperor, 0, 0)
	test_board.place(player2_emperor, 3, 3)
	test_board.place(ally_hero, 0, 1)
	test_board.place(enemy_hero, 2, 1)
	test_board.place(self_card, 1, 1)

	effect_manager.register_unit(player1_emperor)
	effect_manager.register_unit(player2_emperor)
	effect_manager.register_unit(ally_hero)
	effect_manager.register_unit(enemy_hero)
	effect_manager.register_unit(self_card)
	effect_manager.apply_innate_statuses(self_card)
	effect_manager.status_system.apply_status(enemy_hero, GameConstants.StatusType.TAUNT)

	for card_effect in card_data.effects:
		if card_effect == null:
			continue
		if card_effect.trigger == GameConstants.EffectTrigger.ON_ACTIVATE:
			effect_manager.trigger_spell_activation(card_data, 1, enemy_hero)
		else:
			effect_manager.trigger_card_effects(self_card, card_effect.trigger, enemy_hero, {"attacker": enemy_hero, "trigger_unit": enemy_hero})

	test_board.cleanup()
	for unit in [player1_emperor, player2_emperor, ally_hero, enemy_hero, self_card]:
		if is_instance_valid(unit):
			unit.free()
	for token in spawned_units:
		if is_instance_valid(token):
			token.free()
	return true


func test_veda_signature_mechanics() -> void:
	tests_run += 1
	var compiler := CardScriptCompiler.new()
	var scripts: Dictionary = get_all_veda_card_scripts()
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var player1_emperor = test_script.MockCard.new("EmpVeda", true, 0, 20, GameConstants.CardType.EMPEROR)
	player1_emperor.current_health = 14 # 6 missing HP
	var player2_emperor = test_script.MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var enemy_hero = test_script.MockCard.new("EnemyHero", false, 2, 7)
	var taunt_hero = test_script.MockCard.new("TauntHero", true, 1, 4)
	test_board.place(player1_emperor, 0, 0)
	test_board.place(player2_emperor, 3, 3)
	test_board.place(enemy_hero, 2, 2)
	test_board.place(taunt_hero, 1, 0)
	effect_manager.register_unit(player1_emperor)
	effect_manager.register_unit(player2_emperor)
	effect_manager.register_unit(enemy_hero)
	effect_manager.register_unit(taunt_hero)
	effect_manager.status_system.apply_status(taunt_hero, GameConstants.StatusType.TAUNT)

	# 1. Dvivida: swap_stats turns 2/7 EnemyHero into 7/2
	var dvivida_data := CardData.new()
	dvivida_data.id = "Dvivida"
	compiler.compile_into_card(scripts["Dvivida"], dvivida_data)
	var dvivida_unit = test_script.MockCard.new("Dvivida", true, 2, 3)
	dvivida_unit.initialize_from_card_data(dvivida_data)
	test_board.place(dvivida_unit, 1, 1)
	effect_manager.trigger_card_effects(dvivida_unit, GameConstants.EffectTrigger.ON_ENTER, enemy_hero)
	assert_true(enemy_hero.current_attack == 7 and enemy_hero.current_health == 2, "Dvivida should swap 2/7 -> 7/2")

	# 2. Best Defense: removes TAUNT and gives +2/+2 (1/4 -> 3/6)
	var best_defense_data := CardData.new()
	best_defense_data.id = "Best Defense"
	best_defense_data.card_type = GameConstants.CardType.SPELL
	compiler.compile_into_card(scripts["Best Defense"], best_defense_data)
	effect_manager.trigger_spell_activation(best_defense_data, 1, taunt_hero)
	assert_true(
		not effect_manager.status_system.has_status(taunt_hero, GameConstants.StatusType.TAUNT)
		and taunt_hero.current_attack == 3
		and taunt_hero.current_health == 6,
		"Best Defense should remove Taunt and grant +2/+2"
	)

	# 3. Calamity: deals allied_emperor.missing_hp (= 6) to enemy hero (reset enemy_hero HP to 8 -> 2)
	enemy_hero.current_health = 8
	var calamity_data := CardData.new()
	calamity_data.id = "Calamity"
	calamity_data.card_type = GameConstants.CardType.SPELL
	compiler.compile_into_card(scripts["Calamity"], calamity_data)
	effect_manager.trigger_spell_activation(calamity_data, 1, enemy_hero)
	assert_true(enemy_hero.current_health == 2, "Calamity should deal Emperor's 6 missing HP (8 -> 2)")

	# 4. Heart Devourer: +4 ATK UNTIL_END_OF_TURN, then reverts on turn end
	var heart_devourer_data := CardData.new()
	heart_devourer_data.id = "Heart Devourer"
	heart_devourer_data.card_type = GameConstants.CardType.SPELL
	compiler.compile_into_card(scripts["Heart Devourer"], heart_devourer_data)
	effect_manager.trigger_spell_activation(heart_devourer_data, 1, null)
	assert_true(player1_emperor.current_attack == 4, "Heart Devourer should grant Emperor +4 ATK (0 -> 4)")
	effect_manager.on_turn_end(1)
	assert_true(player1_emperor.current_attack == 0, "Heart Devourer buff should expire at end of turn (4 -> 0)")

	# 5. Daitya: deals 1 dmg back and forth until one dies (Daitya 3 HP vs enemy_hero 2 HP -> enemy dies, Daitya at 1 HP)
	var daitya_data := CardData.new()
	daitya_data.id = "Daitya"
	daitya_data.attack = 2
	daitya_data.health = 3
	compiler.compile_into_card(scripts["Daitya"], daitya_data)
	var daitya_unit = test_script.MockCard.new("Daitya", true, 2, 3)
	daitya_unit.initialize_from_card_data(daitya_data)
	test_board.place(daitya_unit, 2, 1)
	effect_manager.trigger_card_effects(daitya_unit, GameConstants.EffectTrigger.ON_ENTER, enemy_hero)
	assert_true(enemy_hero.current_health == 0 and daitya_unit.current_health == 1, "Daitya while-loop should trade 1 dmg until enemy dies (2->0, Daitya 3->1)")

	# 6. Asura: transforms allied Emperor into 3/10 King Ashura
	var asura_data := CardData.new()
	asura_data.id = "Asura"
	compiler.compile_into_card(scripts["Asura"], asura_data)
	var asura_unit = test_script.MockCard.new("Asura", true, 4, 4)
	asura_unit.initialize_from_card_data(asura_data)
	test_board.place(asura_unit, 0, 2)
	effect_manager.trigger_card_effects(asura_unit, GameConstants.EffectTrigger.ON_ENTER, null)
	assert_true(
		player1_emperor.db_key == "King Ashura"
		and player1_emperor.current_attack == 3
		and player1_emperor.current_health == 10,
		"Asura should transform allied Emperor into 3/10 King Ashura"
	)

	test_board.cleanup()
	for unit in [player1_emperor, player2_emperor, enemy_hero, taunt_hero, dvivida_unit, daitya_unit, asura_unit]:
		if is_instance_valid(unit):
			unit.free()


func get_all_veda_card_scripts() -> Dictionary:
	return {
		"Emperor of Veda's Deities": """
on_player_skill():
    equip_artifact(self, "Katar")
""",
		"Katar": """
on_equip(self):
    equip_artifact(allied_emperor, "Katar")
""",
		"Ganesa": """
on_enter(self):
    target = select_one(ALLY, HERO, FACE_UP, exclude(self))
    damage(target, 1)
""",
		"Scorch": """
on_activate():
    damage(all(HERO, FACE_UP), 1)
""",
		"Nivatakavaca": """
continuous(self):
    if self.is_injured:
        apply_status(self, UNTARGETABLE)
""",
		"Bhuta": """
on_enter(self):
    apply_status(allied_emperor, DAMAGE_IMMUNITY, duration=UNTIL_END_OF_TURN)
""",
		"Jade Sphere": """
innate:
    keywords = [IGNORE_RETALIATION]

on_equip(self):
    equip_artifact(allied_emperor, "Jade Sphere", atk=1, hp=3)
""",
		"Alambusa": """
continuous(self):
    if self.is_injured:
        buff(self, atk=2, hp=0)
""",
		"Ahi": """
on_enter(self):
    buff(all(ALLY, HERO, FACE_UP, INJURED), atk=1, hp=1)
""",
		"Vajra": """
on_attack(self):
    damage(selected, 2)
""",
		"Tunda": """
on_enter(self):
    apply_status(allied_emperor, SACRED_SHIELD)
""",
		"Mystical Bell": """
on_equip(self):
    equip_artifact(allied_emperor, "Mystical Bell", atk=2, hp=2)

on_kill(self):
    buff(self, atk=-1, hp=0)
""",
		"Dasa": """
on_enter(self):
    damage(all(HERO, FACE_UP, exclude(self)), 1)
""",
		"Dvivida": """
on_enter(self):
    target = select_one(HERO, FACE_UP)
    swap_stats(target)
""",
		"Asceticism": """
on_activate():
    draw(count(ALLY, HERO, FACE_UP, INJURED))
""",
		"Moksha": """
on_activate():
    target = select_one(HERO, FACE_UP, INJURED)
    destroy(target)
""",
		"Piety Test": """
on_activate():
    target = select_one(HERO, FACE_UP)
    if target.is_injured:
        damage(target, 5)
    else:
        damage(target, 2)
""",
		"Calamity": """
on_activate():
    target = select_one(ENEMY, HERO, FACE_UP)
    damage(target, allied_emperor.missing_hp)
""",
		"Evil Fury": """
on_activate():
    if allied_emperor.hp <= 10:
        damage(all(HERO, FACE_UP), 3)
    else:
        damage(all(HERO, FACE_UP), 1)
""",
		"Smelting Oven": """
on_activate():
    add_to_hand("RANDOM_ARTIFACT", count=2)
""",
		"Alaksmi": """
innate:
    keywords = [TAUNT]

on_damaged(self):
    damage(allied_emperor, 1)
""",
		"Raka": """
on_enter(self):
    target = select_one(ENEMY, UNIT, FACE_UP)
    damage(target, 1 + count(ALLY, UNIT, FACE_UP, INJURED))
""",
		"Sinhika": """
on_enter(self):
    buff(allied_emperor, atk=3, hp=0, duration=UNTIL_END_OF_TURN)
""",
		"Trijata": """
on_enter(self):
    if allied_emperor.hp <= 10:
        buff(self, atk=3, hp=3)
        apply_status(self, TAUNT)
""",
		"Kaumodaki": """
on_equip(self):
    equip_artifact(allied_emperor, "Kaumodaki", atk=2, hp=1)

on_attack(self):
    damage(adjacent(ENEMY, UNIT, from=selected), self.atk)
""",
		"Andhaka": """
on_enter(self):
    injured_count = count(ALLY, HERO, FACE_UP, INJURED)
    buff(self, atk=injured_count, hp=injured_count)
""",
		"Hariti": """
continuous(self):
    if self.is_injured:
        buff(self, atk=1, hp=0)
        apply_status(self, TAUNT)
""",
		"Kala": """
innate:
    keywords = [TAUNT]
    can_retaliate = false

on_attacked(self):
    damage(attacker, self.hp)
""",
		"Pani": """
on_attacked(self):
    remaining_hp = self.hp
    destroy(self)
    damage(all(ENEMY, UNIT, FACE_UP, exclude(EMPEROR)), remaining_hp)
""",
		"Vala": """
continuous(self):
    apply_status(allied_emperor, DAMAGE_IMMUNITY, chance=50)
""",
		"Indrajit": """
on_enter(self):
    clamp_hp(allied_emperor, 1)
""",
		"Preta": """
on_enter(self):
    redirect_damage(allied_emperor, self)
""",
		"Asura": """
on_enter(self):
    transform(allied_emperor, "King Ashura", atk=3, hp=10)
""",
		"King Ashura": """
on_turn_end(ally_turn):
    target = random_one(around(1, ENEMY, UNIT, FACE_UP))
    damage(target, 3)
""",
		"Dhanuka": """
on_enter(self):
    target = select_one(HERO, FACE_UP, exclude(self))
    apply_status(target, TAUNT)
""",
		"Pious Prayer": """
on_activate():
    target = select_one(HERO, FACE_UP)
    heal(allied_emperor, target.atk)
""",
		"Diti": """
innate:
    keywords = [TAUNT]

on_enter(self):
    add_to_hand("RANDOM_VEDA_TAUNT_HERO", count=1)
""",
		"Jarrah": """
on_death(self):
    draw(1, status=TAUNT)
""",
		"Iron Body": """
on_activate():
    apply_status(all(ALLY, HERO, FACE_UP), TAUNT)
""",
		"Danava": """
on_enter(self):
    equip_artifact(allied_emperor, "Thorns")
""",
		"Manibhadra": """
on_enter(self):
    buff(allied_emperor, atk=1, hp=0)
""",
		"Shiva": """
on_before_damaged(self):
    if attacker.is_face_up and attacker.atk < self.atk:
        negate_damage()

on_enter(self):
    force_attack(all(ENEMY, HERO, FACE_UP), source)
""",
		"Heart Devourer": """
on_activate():
    buff(allied_emperor, atk=4, hp=0, duration=UNTIL_END_OF_TURN)
""",
		"Best Defense": """
on_activate():
    target = select_one(HERO, FACE_UP, where=(has_taunt))
    remove_status(target, TAUNT)
    buff(target, atk=2, hp=2)
""",
		"Wrath of God": """
on_activate():
    target = select_one(HERO, FACE_UP, where=(atk <= allied_emperor.atk))
    destroy(target)
""",
		"Prickly Robe": """
on_equip(self):
    equip_artifact(allied_emperor, "Prickly Robe", atk=1, hp=4)

on_attacked(self):
    if is_ally_turn:
        damage(enemy_emperor, 2)
""",
		"Kubera": """
on_damaged(ALLY, HERO, FACE_UP, exclude(self)):
    if is_ally_turn:
        heal(trigger_source, 1)
""",
		"Bali": """
on_enter(self):
    redirect_damage(all(ALLY, HERO, FACE_UP, where=(ap_cost <= 3)), allied_emperor, duration=UNTIL_END_OF_TURN)
""",
		"Daitya": """
on_enter(self):
    target = select_one(HERO, FACE_UP, exclude(self))
    while self.is_alive and target.is_alive:
        damage(target, 1)
        damage(self, 1)
""",
		"Kuvalayapida": """
on_enter(self):
    force_attack(adjacent(ENEMY, HERO, FACE_UP), self)
""",
		"Carvaka": """
innate:
    keywords = [TAUNT]

on_enter(self):
    target = select_one(HERO, FACE_UP)
    force_attack(target, self)
""",
	}


func test_veda_damage_interceptors() -> void:
	tests_run += 1
	var compiler := CardScriptCompiler.new()
	var scripts: Dictionary = get_all_veda_card_scripts()
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var player1_emperor = test_script.MockCard.new("EmpVeda", true, 0, 20, GameConstants.CardType.EMPEROR)
	var player2_emperor = test_script.MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var low_atk_enemy = test_script.MockCard.new("WeakEnemy", false, 2, 6)
	var high_atk_enemy = test_script.MockCard.new("StrongEnemy", false, 6, 8)
	var cheap_ally = test_script.MockCard.new("CheapAlly", true, 2, 4)
	cheap_ally.current_cost = 2
	test_board.place(player1_emperor, 0, 0)
	test_board.place(player2_emperor, 3, 3)
	test_board.place(low_atk_enemy, 2, 2)
	test_board.place(high_atk_enemy, 3, 2)
	test_board.place(cheap_ally, 0, 1)
	effect_manager.register_unit(player1_emperor)
	effect_manager.register_unit(player2_emperor)
	effect_manager.register_unit(low_atk_enemy)
	effect_manager.register_unit(high_atk_enemy)
	effect_manager.register_unit(cheap_ally)

	# 1. Vala: additive continuous dodge aura (+50% per active face-up Vala, clamped at 100%)
	var vala_data := CardData.new()
	vala_data.id = "Vala"
	compiler.compile_into_card(scripts["Vala"], vala_data)
	var vala_unit = test_script.MockCard.new("Vala", true, 2, 3)
	vala_unit.initialize_from_card_data(vala_data)
	effect_manager.register_unit(vala_unit)
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 50,
		"1 Vala should grant 50% continuous dodge aura on allied Emperor"
	)
	var vala_unit_2 = test_script.MockCard.new("Vala_2", true, 2, 3)
	vala_unit_2.initialize_from_card_data(vala_data)
	effect_manager.register_unit(vala_unit_2)
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 100,
		"2 Valas should stack additively to 100% dodge aura on allied Emperor"
	)
	# With 2 Valas (100% dodge), combat attacks, pings, and self-damage must ALL be dodged
	var emperor_hp_before_dodge: int = player1_emperor.current_health
	var vala_dmg_ctx := effect_manager.build_context(high_atk_enemy, GameConstants.EffectTrigger.ON_ATTACK)
	var combat_evt := effect_manager.damage_system.apply_combat_damage(high_atk_enemy, player1_emperor, 5, vala_dmg_ctx)
	var ping_evt := effect_manager.damage_system.apply_effect_damage(high_atk_enemy, player1_emperor, 3, vala_dmg_ctx)
	var self_dmg_evt := effect_manager.damage_system.apply_effect_damage(player1_emperor, player1_emperor, 2, vala_dmg_ctx)
	assert_true(
		combat_evt.prevented and combat_evt.prevent_reason == "DODGE_AURA"
		and ping_evt.prevented and ping_evt.prevent_reason == "DODGE_AURA"
		and self_dmg_evt.prevented and self_dmg_evt.prevent_reason == "DODGE_AURA"
		and player1_emperor.current_health == emperor_hp_before_dodge,
		"2 Valas (100% dodge) must block combat attacks, pings, and self-damage"
	)
	# Flipping 1 Vala face-down drops dodge from 100% -> 50%
	vala_unit_2.is_face_down = true
	effect_manager.refresh_continuous_auras()
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 50,
		"Flipping 1 of 2 Valas face-down should drop dodge aura from 100% to 50%"
	)
	# Restoring face-up brings it back to 100%, silencing 1 drops it to 50%
	vala_unit_2.is_face_down = false
	effect_manager.refresh_continuous_auras()
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 100,
		"Restoring 2nd Vala face-up should return dodge aura to 100%"
	)
	effect_manager.status_system.apply_status(vala_unit_2, GameConstants.StatusType.SILENCED, GameConstants.EffectDuration.PERMANENT, 1, vala_dmg_ctx)
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 50,
		"Silencing 1 of 2 Valas should drop dodge aura from 100% to 50%"
	)
	effect_manager.unregister_unit(vala_unit_2)
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 50,
		"Removing 1 of 2 Valas should leave dodge aura at 50%"
	)
	effect_manager.unregister_unit(vala_unit)
	assert_true(
		effect_manager.damage_system.get_dodge_aura_chance(player1_emperor) == 0,
		"Removing both Valas should drop dodge aura to 0%"
	)
	vala_unit_2.free()

	# 2. Indrajit: clamps allied Emperor HP >= 1; clears when Indrajit dies
	var indrajit_data := CardData.new()
	indrajit_data.id = "Indrajit"
	compiler.compile_into_card(scripts["Indrajit"], indrajit_data)
	var indrajit_unit = test_script.MockCard.new("Indrajit", true, 2, 3)
	indrajit_unit.initialize_from_card_data(indrajit_data)
	effect_manager.trigger_card_effects(indrajit_unit, GameConstants.EffectTrigger.ON_ENTER, null)
	var dmg_ctx := effect_manager.build_context(high_atk_enemy, GameConstants.EffectTrigger.ON_ATTACK)
	effect_manager.damage_system.apply_effect_damage(high_atk_enemy, player1_emperor, 99, dmg_ctx)
	assert_true(player1_emperor.current_health == 1, "Indrajit should clamp allied Emperor HP at 1")
	effect_manager.handle_unit_lethal(indrajit_unit, dmg_ctx)
	player1_emperor.current_health = 20

	# 3. Preta: redirects Emperor damage to Preta without transferring excess lethal damage
	var preta_data := CardData.new()
	preta_data.id = "Preta"
	preta_data.attack = 1
	preta_data.health = 2
	compiler.compile_into_card(scripts["Preta"], preta_data)
	var preta_unit = test_script.MockCard.new("Preta", true, 1, 2)
	preta_unit.initialize_from_card_data(preta_data)
	effect_manager.trigger_card_effects(preta_unit, GameConstants.EffectTrigger.ON_ENTER, null)
	effect_manager.damage_system.apply_effect_damage(high_atk_enemy, player1_emperor, 10, dmg_ctx)
	assert_true(
		preta_unit.current_health == 0 and player1_emperor.current_health == 20,
		"Preta should absorb lethal damage meant for Emperor without excess carryover"
	)

	# 4. Danava: equips Thorns artifact on Emperor; attacker takes equal damage back
	var danava_data := CardData.new()
	danava_data.id = "Danava"
	compiler.compile_into_card(scripts["Danava"], danava_data)
	var danava_unit = test_script.MockCard.new("Danava", true, 2, 3)
	danava_unit.initialize_from_card_data(danava_data)
	effect_manager.trigger_card_effects(danava_unit, GameConstants.EffectTrigger.ON_ENTER, null)
	assert_true(player1_emperor.equipped_artifact != null and player1_emperor.equipped_artifact.artifact_name == "Thorns", "Danava should equip Thorns artifact on Emperor")
	effect_manager.damage_system.apply_effect_damage(low_atk_enemy, player1_emperor, 3, dmg_ctx)
	assert_true(low_atk_enemy.current_health == 3, "Thorns artifact should reflect 3 damage back to attacker (6 -> 3)")
	effect_manager.unequip_artifact(player1_emperor)

	# 5. Shiva: ignores damage from face-up units with ATK < Shiva's ATK (5), takes damage from ATK >= 5
	var shiva_data := CardData.new()
	shiva_data.id = "Shiva"
	shiva_data.attack = 5
	shiva_data.health = 8
	compiler.compile_into_card(scripts["Shiva"], shiva_data)
	var shiva_unit = test_script.MockCard.new("Shiva", true, 5, 8)
	shiva_unit.initialize_from_card_data(shiva_data)
	effect_manager.register_unit(shiva_unit)
	effect_manager.damage_system.apply_combat_damage(low_atk_enemy, shiva_unit, 2, dmg_ctx)
	assert_true(shiva_unit.current_health == 8, "Shiva (5 ATK) should ignore damage from 2 ATK face-up unit")
	effect_manager.damage_system.apply_combat_damage(high_atk_enemy, shiva_unit, 6, dmg_ctx)
	assert_true(shiva_unit.current_health == 2, "Shiva (5 ATK) should take damage from 6 ATK unit (8 -> 2)")

	# 6. Bali: redirects damage from <=3 AP allied heroes to Emperor UNTIL_END_OF_TURN
	player1_emperor.current_health = 20
	var bali_data := CardData.new()
	bali_data.id = "Bali"
	compiler.compile_into_card(scripts["Bali"], bali_data)
	var bali_unit = test_script.MockCard.new("Bali", true, 2, 3)
	bali_unit.initialize_from_card_data(bali_data)
	effect_manager.trigger_card_effects(bali_unit, GameConstants.EffectTrigger.ON_ENTER, null)
	effect_manager.damage_system.apply_effect_damage(low_atk_enemy, cheap_ally, 2, dmg_ctx)
	assert_true(cheap_ally.current_health == 4 and player1_emperor.current_health == 18, "Bali should redirect 2 dmg from 2-AP ally to Emperor")
	effect_manager.on_turn_end(1)
	effect_manager.damage_system.apply_effect_damage(low_atk_enemy, cheap_ally, 2, dmg_ctx)
	assert_true(cheap_ally.current_health == 2 and player1_emperor.current_health == 18, "Bali redirection should expire at end of turn")

	test_board.cleanup()
	for unit in [player1_emperor, player2_emperor, low_atk_enemy, high_atk_enemy, cheap_ally, vala_unit, indrajit_unit, preta_unit, danava_unit, shiva_unit, bali_unit]:
		if is_instance_valid(unit):
			unit.free()
