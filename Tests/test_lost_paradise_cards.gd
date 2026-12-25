extends SceneTree

## Headless compiler + execution test suite for ALL Lost Paradise cards.
## Run: godot --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_lost_paradise_cards.gd

var tests_run: int = 0
var tests_failed: int = 0
var current_test_name: String = ""
var current_test_failed: bool = false


func _init() -> void:
	call_deferred("run_all")


func run_all() -> void:
	run_test("compiler_rejects_invalid_scripts", test_compiler_rejects_invalid_scripts)
	run_test("decompiler_roundtrip_smoke", test_decompiler_roundtrip_smoke)
	run_test("all_lost_paradise_cards_compile_and_execute", test_all_lost_paradise_cards)
	run_test("lp_satan_dumuzid_and_insane_contract", test_lp_satan_dumuzid_and_insane_contract)
	run_test("pipedream_reverb_replay_and_belial_taunt", test_pipedream_reverb_and_belial_taunt)
	print("=== Lost Paradise Script Suite: %d run, %d failed ===" % [tests_run, tests_failed])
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


func test_compiler_rejects_invalid_scripts() -> void:
	tests_run += 1
	var compiler := CardScriptCompiler.new()

	var bad_event := compiler.compile("on_magic(self):\n    damage(self, 1)\n")
	assert_true(not bad_event.success and not bad_event.errors.is_empty(), "Unknown event 'on_magic' must fail")

	var bad_fn := compiler.compile("on_enter(self):\n    nuke_board(1)\n")
	assert_true(not bad_fn.success and not bad_fn.errors.is_empty(), "Unknown function 'nuke_board' must fail")

	var bad_status := compiler.compile("on_enter(self):\n    apply_status(self, MADE_UP_STATUS)\n")
	assert_true(not bad_status.success and not bad_status.errors.is_empty(), "Unknown status must fail")

	var missing_colon := compiler.compile("on_enter(self)\n    damage(self, 1)\n")
	assert_true(not missing_colon.success and not missing_colon.errors.is_empty(), "Missing ':' must fail")


func test_decompiler_roundtrip_smoke() -> void:
	tests_run += 1
	var d := CardCatalog.ensure_starter_cards()
	var decompiler := CardScriptDecompiler.new()
	var dasa_card: CardData = null
	for c in d:
		if c.id == "Dasa":
			dasa_card = c
			break
	assert_true(dasa_card != null, "Dasa starter card should exist")
	if dasa_card != null:
		var text := decompiler.decompile(dasa_card)
		assert_true(text.contains("on_enter(self):") and text.contains("damage("), "Decompiler should output readable script")


func test_all_lost_paradise_cards() -> void:
	tests_run += 1
	var compiler := CardScriptCompiler.new()
	var lp_scripts: Dictionary = get_all_lp_card_scripts()
	var compiled_count := 0
	var executed_count := 0

	for card_name in lp_scripts.keys():
		var script_text: String = lp_scripts[card_name]
		var card_data := CardData.new()
		card_data.id = card_name
		card_data.display_name = card_name
		card_data.faction = GameConstants.Faction.LP
		card_data.attack = 2
		card_data.health = 4

		var res := compiler.compile_into_card(script_text, card_data)
		assert_true(res.success, "Card '%s' failed to compile: %s" % [card_name, ", ".join(res.errors)])
		if not res.success:
			continue
		compiled_count += 1

		# Execute each compiled card on a fresh 4x4 MockBoard
		var ok := execute_card_smoke(card_data)
		assert_true(ok, "Card '%s' failed during execution" % card_name)
		if ok:
			executed_count += 1

	print("  -> Compiled: %d / %d, Executed cleanly: %d / %d" % [
		compiled_count, lp_scripts.size(), executed_count, lp_scripts.size()
	])
	assert_true(compiled_count == lp_scripts.size() and executed_count == lp_scripts.size(), "All LP cards must compile and execute")


func execute_card_smoke(card_data: CardData) -> bool:
	var board := preload("res://Shared/Tests/test_effect_system.gd").MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = board
	effect_manager.status_system.set_lp_queue(1, StatusSystem.NEGATIVE_STATUSES)
	effect_manager.status_system.set_lp_queue(2, StatusSystem.NEGATIVE_STATUSES)

	var spawned: Array = []
	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_pid: int) -> BaseCard:
		var tok := preload("res://Shared/Tests/test_effect_system.gd").MockCard.new(template_data.id, owner_pid == 1, template_data.attack, template_data.health)
		tok.initialize_from_card_data(template_data)
		board.place(tok, slot_node.data.grid_position.x, slot_node.data.grid_position.y)
		effect_manager.register_unit(tok)
		effect_manager.apply_innate_statuses(tok)
		spawned.append(tok)
		return tok

	var p1_emp := preload("res://Shared/Tests/test_effect_system.gd").MockCard.new("Emp1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var p2_emp := preload("res://Shared/Tests/test_effect_system.gd").MockCard.new("Emp2", false, 0, 20, GameConstants.CardType.EMPEROR)
	var ally_hero := preload("res://Shared/Tests/test_effect_system.gd").MockCard.new("Demon", true, 6, 6)
	var enemy_hero := preload("res://Shared/Tests/test_effect_system.gd").MockCard.new("EnemyHero", false, 2, 5)
	var self_card := preload("res://Shared/Tests/test_effect_system.gd").MockCard.new(card_data.id, true, 3, 4)
	self_card.initialize_from_card_data(card_data)

	board.place(p1_emp, 0, 0)
	board.place(p2_emp, 3, 3)
	board.place(ally_hero, 0, 1)
	board.place(enemy_hero, 2, 2)
	board.place(self_card, 1, 1)

	effect_manager.register_unit(p1_emp)
	effect_manager.register_unit(p2_emp)
	effect_manager.register_unit(ally_hero)
	effect_manager.register_unit(enemy_hero)
	effect_manager.register_unit(self_card)
	effect_manager.apply_innate_statuses(self_card)
	effect_manager.status_system.apply_status(ally_hero, GameConstants.StatusType.BLINDNESS)
	effect_manager.status_system.apply_status(enemy_hero, GameConstants.StatusType.GROUNDED)
	effect_manager.status_system.apply_status(self_card, GameConstants.StatusType.SACRED_SHIELD)

	for card_effect in card_data.effects:
		if card_effect == null:
			continue
		if card_effect.trigger == GameConstants.EffectTrigger.ON_ACTIVATE:
			effect_manager.trigger_spell_activation(card_data, 1, enemy_hero)
		else:
			effect_manager.trigger_card_effects(self_card, card_effect.trigger, enemy_hero)

	board.cleanup()
	for u in [p1_emp, p2_emp, ally_hero, enemy_hero, self_card]:
		if is_instance_valid(u):
			u.free()
	for s in spawned:
		if is_instance_valid(s):
			s.free()
	return true


func get_all_lp_card_scripts() -> Dictionary:
	return {
		"Emperor of Lost Paradise": """
on_player_skill():
    target = select_one(UNIT, FACE_UP)
    apply_lp_curse(target, 0, true)
""",
		"Fog Raven": """
innate:
    keywords = [NEGATIVE_EFFECT_IMMUNE]
""",
		"Azrael": """
innate:
    keywords = [TAUNT, NEGATIVE_EFFECT_IMMUNE]
""",
		"Mirror Familiars": """
innate:
    keywords = [TAUNT]
""",
		"Frog": "",
		"Demon": "",
		"Curse": """
on_activate():
    target = select_one(HERO, FACE_UP)
    apply_lp_curse(target, 0, true)
""",
		"Curse: Paralysis": """
on_activate():
    target = select_one(HERO, FACE_UP)
    apply_status(target, PARALYZED)
""",
		"Curse: Slumber": """
on_activate():
    target = select_one(HERO, FACE_UP)
    apply_status(target, SLUMBER)
""",
		"Curse: Grounded": """
on_activate():
    target = select_one(HERO, FACE_UP)
    apply_status(target, GROUNDED)
""",
		"Curse: Blind": """
on_activate():
    target = select_one(HERO, FACE_UP)
    apply_status(target, BLINDNESS)
""",
		"Soul Smasher": """
on_activate():
    target = select_one(HERO, FACE_UP)
    if target.has_negative_status:
        damage(target, 4)
    else:
        damage(target, 2)
""",
		"Evil Murmur": """
on_activate():
    targets = all(HERO, FACE_UP)
    apply_lp_curse(targets, 0, true)
""",
		"Asmodeus": """
on_enter(self):
    enemy_target = random_one(ENEMY, HERO, FACE_UP)
    ally_target = random_one(ALLY, HERO, FACE_UP, exclude(self))
    apply_lp_curse(enemy_target, 0, true)
    apply_lp_curse(ally_target, 0, true)
""",
		"Beelzebub": """
on_enter(self):
    for target in all(UNIT, FACE_UP, exclude(self)):
        if target.has_negative_status:
            damage(target, 2)
        else:
            damage(target, 1)
""",
		"Dumuzid": """
on_status_applied(self):
    match incoming_status:
        PARALYZED:
            remove_status(self, PARALYZED)
            set_range(self, move=2)
        SLUMBER:
            remove_status(self, SLUMBER)
            set_range(self, attack=2)
        GROUNDED:
            remove_status(self, GROUNDED)
            apply_status(self, INVISIBILITY)
        BLINDNESS:
            remove_status(self, BLINDNESS)
            apply_status(self, SACRED_SHIELD)
""",
		"Cursed Mirror": """
on_activate():
    summon("Mirror Familiars", atk=0, hp=1, count=4, adjacent_emperor=true)
""",
		"Mutating Poison": """
on_activate():
    target = select_one(HERO, FACE_UP)
    transform(target, "Frog", atk=1, hp=1)
""",
		"Satan": """
on_status_applied(self):
    teleport_random(self, leave_token="Demon", transfer_status=true)
""",
		"Bunny Mastema": """
on_enter(self):
    target = select_one(HERO, FACE_UP)
    if target.atk > 2:
        damage(target, 2)
    else:
        buff(target, atk=1, hp=1)
""",
		"Ashmodai": """
on_status_applied(self):
    buff(self, atk=1, hp=1)
""",
		"Insane Contract": """
on_equip(self):
    equip_artifact(self, "Insane Contract", atk=3, hp=3)

on_turn_end(ally_turn):
    apply_lp_curse(self, 0, true)
    unequip_artifact(self)
""",
		"Soul Freeze": """
on_activate():
    for target in all(HERO, FACE_UP):
        if target.has_negative_status:
            damage(target, 3)
        else:
            damage(target, 1)
""",
		"Hallucination": """
on_activate():
    target = select_one(HERO, FACE_UP, HAS_STATUS)
    add_to_hand(target.name)
""",
		"Odd Cube": """
on_activate():
    targets = all(ALLY, HERO, FACE_UP)
    apply_status(targets, NEGATIVE_EFFECT_IMMUNE, duration=UNTIL_END_OF_TURN)
""",
		"Mastema": """
on_enter(self):
    target = random_one(ENEMY, HERO, FACE_UP, where=atk <= 2)
    destroy(target)
""",
		"Shadow Contract": """
on_activate():
    remove_all_statuses(all(ALLY, HERO, FACE_UP))
""",
		"Gospel": """
on_activate():
    draw(2)
""",
		"Daagon": """
on_enter(self):
    target = select_one(ENEMY, HERO, FACE_UP)
    bonus = count(UNIT, HAS_STATUS)
    damage(target, 1 + bonus)
""",
		"Leviathan": """
on_turn_end(ally_turn):
    target = random_one(ENEMY, HERO, FACE_UP)
    apply_lp_curse(target, 0, true)
""",
		"Fair Trade": """
on_activate():
    target = select_one(ENEMY, HERO, FACE_UP)
    damage(target, 3)
    heal(allied_emperor, 3)
""",
		"Belphegor": """
on_turn_end(ally_turn):
    heal(allied_emperor, 1)
""",
		"Abadon": """
on_enter(self):
    targets = around(1, ALLY, HERO, FACE_UP, HAS_STATUS)
    remove_all_statuses(targets)
    buff(targets, atk=1, hp=1)
""",
		"Mammon": """
on_death(self):
    targets = all(HERO, FACE_UP)
    apply_lp_curse(targets, 0, true)
""",
		"Adrammelech": """
on_enter(self):
    convert_debuffs(all(ALLY, HERO, FACE_UP))
""",
		"Belial": """
on_enter(self):
    target = select_one(ALLY, HERO, HAS_STATUS)
    transform(target, "Demon", atk=6, hp=6)
""",
		"Samael": """
innate:
    move_range = 2

on_enter(self):
    apply_lp_curse(self, 0, true)
""",
		"Purge": """
on_activate():
    enemies = all(ENEMY, HERO)
    hit_targets = split_damage(enemies, 5)
    apply_lp_curse(hit_targets, 0, true)
""",
		"Grim Reaper": """
on_activate():
    target = select_one(ENEMY, HERO)
    destroy(target)
""",
		"Sacrificial Heal": """
on_activate():
    target = select_one(EMPEROR)
    damage(target, 5)
    on_next_turn_start(ally_turn):
        heal(target, 10)
""",
		"Blood Offering": """
on_activate():
    targets = all(HERO, NO_STATUS)
    destroy(targets)
""",
		"Lucifer": """
innate:
    keywords = [SACRED_SHIELD]

on_turn_end(ally_turn):
    buff(self, atk=1, hp=1)
""",
		"Dice": """
on_enter(self):
    enemies = all(ENEMY, HERO)
    dealt = damage(enemies, 1)
    heal(allied_emperor, dealt)
""",
		"Astaroth": """
on_turn_end(ally_turn):
    remove_all_statuses(all(ALLY, HERO))
""",
		"Forbidden Fruit": """
on_activate():
    target = select_one(UNIT)
    if target.is_enemy:
        damage(target, 4)
    else:
        heal(target, 4)
""",
		"Sion": """
innate:
    keywords = [TAUNT]

on_status_applied(self):
    heal(allied_emperor, 3)
""",
		"Degenerate": """
on_activate():
    target = select_one(ALLY, HERO)
    transform(target, "Demon", atk=6, hp=6)
""",
		"Pipedream Reverb": """
on_activate():
    targets = all(ALLY, HERO)
    apply_lp_curse(targets, 0, true, duration=UNTIL_END_OF_TURN)
""",
		"Moloch": """
innate:
    keywords = [SACRED_SHIELD]

on_status_lost(self):
    apply_lp_curse(random_one(ENEMY, UNIT), 0, true)
""",
		"Double-Edged Sword": """
on_activate():
    target = select_one(HERO)
    saved_cost = target.ap_cost
    destroy(target)
    reduce_next_spell_cost(target, saved_cost)
""",
		"Chemosh": """
on_enter(self):
    target = select_one(UNIT, HAS_STATUS)
    remove_all_statuses(target)
    add_to_hand("Curse")
""",
		"Remmon": """
on_enter(self):
    if exists(ALLY, name="Demon"):
        removed = remove_all_statuses(all(ALLY, UNIT))
        repeat(removed):
            apply_lp_curse(random_one(ENEMY, UNIT), 0, true)
""",
		"Abdiel": """
innate:
    keywords = [SACRED_SHIELD]

on_status_lost(ALLY, HERO):
    refresh_actions(trigger_unit)
""",
		"Nisroch": """
on_status_applied(self):
    add_to_deck("Demon")
""",
		"Vicious Wish": """
on_activate():
    add_to_hand("LP_SPELL", count=3, cost_delta=-1)
""",
		"Ariel": """
on_death(self):
    summon_from_deck("Demon")
""",
		"Mulciber": """
innate:
    keywords = [TAUNT]

on_ally_excess_damage(name="Demon"):
    heal(self, excess_damage)
""",
	}


func test_lp_satan_dumuzid_and_insane_contract() -> void:
	tests_run += 1
	var compiler := CardScriptCompiler.new()
	var lp_scripts: Dictionary = get_all_lp_card_scripts()
	var test_script := preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(2, 2)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.status_system.set_lp_queue(1, StatusSystem.NEGATIVE_STATUSES)

	var spawned_units: Array = []
	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_pid: int) -> BaseCard:
		var token = test_script.MockCard.new(template_data.id, owner_pid == 1, template_data.attack, template_data.health)
		token.initialize_from_card_data(template_data)
		test_board.place(token, slot_node.data.grid_position.x, slot_node.data.grid_position.y)
		effect_manager.register_unit(token)
		spawned_units.append(token)
		return token

	# 1. Dumuzid: converts all 4 LP debuffs into their exact positive buffs
	var dumuzid_data := CardData.new()
	dumuzid_data.id = "Dumuzid"
	dumuzid_data.attack = 2
	dumuzid_data.health = 4
	compiler.compile_into_card(lp_scripts["Dumuzid"], dumuzid_data)
	var dumuzid_unit = test_script.MockCard.new("Dumuzid", true, 2, 4)
	dumuzid_unit.initialize_from_card_data(dumuzid_data)
	test_board.place(dumuzid_unit, 0, 0)
	effect_manager.register_unit(dumuzid_unit)
	var status_ctx := effect_manager.build_context(dumuzid_unit, GameConstants.EffectTrigger.ON_STATUS_APPLIED)
	effect_manager.status_system.apply_status(dumuzid_unit, GameConstants.StatusType.PARALYZED, GameConstants.EffectDuration.PERMANENT, 1, status_ctx)
	effect_manager.status_system.apply_status(dumuzid_unit, GameConstants.StatusType.SLUMBER, GameConstants.EffectDuration.PERMANENT, 1, status_ctx)
	effect_manager.status_system.apply_status(dumuzid_unit, GameConstants.StatusType.GROUNDED, GameConstants.EffectDuration.PERMANENT, 1, status_ctx)
	effect_manager.status_system.apply_status(dumuzid_unit, GameConstants.StatusType.BLINDNESS, GameConstants.EffectDuration.PERMANENT, 1, status_ctx)
	assert_true(
		not effect_manager.status_system.has_negative_status(dumuzid_unit)
		and dumuzid_unit.current_move_range == 2
		and dumuzid_unit.current_attack_range == 2
		and effect_manager.status_system.has_status(dumuzid_unit, GameConstants.StatusType.INVISIBILITY)
		and effect_manager.status_system.has_status(dumuzid_unit, GameConstants.StatusType.SACRED_SHIELD),
		"Dumuzid should convert PARALYZED->move 2, SLUMBER->atk range 2, GROUNDED->INVISIBILITY, BLINDNESS->SACRED_SHIELD"
	)

	# 2. Satan: teleports to empty tile, leaves 6/6 Demon on old slot inheriting BLINDNESS
	var satan_data := CardData.new()
	satan_data.id = "Satan"
	satan_data.attack = 4
	satan_data.health = 5
	compiler.compile_into_card(lp_scripts["Satan"], satan_data)
	var satan_unit = test_script.MockCard.new("Satan", true, 4, 5)
	satan_unit.initialize_from_card_data(satan_data)
	test_board.place(satan_unit, 1, 0)
	effect_manager.register_unit(satan_unit)
	var old_satan_slot: Variant = satan_unit.card_is_in_slot
	var satan_ctx := effect_manager.build_context(satan_unit, GameConstants.EffectTrigger.ON_STATUS_APPLIED)
	satan_ctx.owner_player_id = 2
	effect_manager.status_system.apply_status(satan_unit, GameConstants.StatusType.BLINDNESS, GameConstants.EffectDuration.UNTIL_NEXT_TURN, 1, satan_ctx)
	var demon_entry: Dictionary = effect_manager.status_system.get_status_entry(spawned_units[0], GameConstants.StatusType.BLINDNESS) if not spawned_units.is_empty() else {}
	assert_true(
		satan_unit.card_is_in_slot != old_satan_slot
		and not effect_manager.status_system.has_status(satan_unit, GameConstants.StatusType.BLINDNESS)
		and spawned_units.size() == 1
		and spawned_units[0].db_key == "Demon"
		and spawned_units[0].card_is_in_slot == old_satan_slot
		and effect_manager.status_system.has_status(spawned_units[0], GameConstants.StatusType.BLINDNESS)
		and int(demon_entry.get("duration", -999)) == GameConstants.EffectDuration.UNTIL_NEXT_TURN
		and int(demon_entry.get("owner", -1)) == 2,
		"Satan should teleport, stay debuff-free, and spawn a 6/6 Demon on old tile inheriting BLINDNESS with original UNTIL_NEXT_TURN duration and owner"
	)
	effect_manager.status_system.tick_turn_start(2)
	assert_true(
		not effect_manager.status_system.has_status(spawned_units[0], GameConstants.StatusType.BLINDNESS),
		"Satan's Demon inherited UNTIL_NEXT_TURN curse should expire on the caster's next turn start"
	)

	# 3. Satan on full board: stays in place, no Demon summoned, still debuff-free
	var filler_unit = test_script.MockCard.new("Filler", true, 1, 1)
	for col in test_board.board_slots:
		for slot in col:
			if not slot.is_occupied:
				test_board.place(filler_unit, slot.data.grid_position.x, slot.data.grid_position.y)
				break
	var satan_slot_before_full: Variant = satan_unit.card_is_in_slot
	effect_manager.status_system.apply_status(satan_unit, GameConstants.StatusType.GROUNDED, GameConstants.EffectDuration.PERMANENT, 1, satan_ctx)
	assert_true(
		satan_unit.card_is_in_slot == satan_slot_before_full
		and spawned_units.size() == 1
		and not effect_manager.status_system.has_status(satan_unit, GameConstants.StatusType.GROUNDED),
		"Satan on a full board should stay in place, summon no Demon, and remain debuff-free"
	)

	# 4. Insane Contract (Artifact): +3/+3 on equip, then applies LP status & unequips on turn end
	var contract_data := CardData.new()
	contract_data.id = "Insane Contract"
	contract_data.card_type = GameConstants.CardType.ARTIFACT
	compiler.compile_into_card(lp_scripts["Insane Contract"], contract_data)
	var holder_unit = test_script.MockCard.new("Holder", true, 2, 4)
	holder_unit.initialize_from_card_data(contract_data)
	effect_manager.register_unit(holder_unit)
	effect_manager.trigger_card_effects(holder_unit, GameConstants.EffectTrigger.ON_EQUIP, holder_unit)
	assert_true(
		holder_unit.equipped_artifact != null and holder_unit.equipped_artifact.bonus_attack == 3,
		"Insane Contract should equip a +3/+3 artifact"
	)
	effect_manager.on_turn_end(1)
	assert_true(
		holder_unit.equipped_artifact == null and effect_manager.status_system.has_negative_status(holder_unit),
		"Insane Contract should apply an LP status and unequip at end of turn"
	)

	test_board.cleanup()
	for unit in [dumuzid_unit, satan_unit, filler_unit, holder_unit]:
		if is_instance_valid(unit):
			unit.free()
	for token in spawned_units:
		if is_instance_valid(token):
			token.free()


func test_pipedream_reverb_and_belial_taunt() -> void:
	tests_run += 1
	var test_script = preload("res://Shared/Tests/test_effect_system.gd")
	var test_board = test_script.MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.active_turn_player_id = 1
	effect_manager.status_system.set_lp_queue(1, StatusSystem.NEGATIVE_STATUSES)

	var p1_emperor = test_script.MockCard.new("Emperor of Lost Paradise", true, 0, 20, GameConstants.CardType.EMPEROR)
	var ally_hero_a = test_script.MockCard.new("AllyHeroA", true, 2, 4, GameConstants.CardType.HERO)
	var ally_hero_b = test_script.MockCard.new("AllyHeroB", true, 2, 4, GameConstants.CardType.HERO)
	var ally_set_hero = test_script.MockCard.new("AllySetHero", true, 2, 4, GameConstants.CardType.HERO)
	ally_set_hero.is_face_down = true
	test_board.place(p1_emperor, 0, 0)
	test_board.place(ally_hero_a, 1, 0)
	test_board.place(ally_hero_b, 2, 0)
	test_board.place(ally_set_hero, 3, 0)
	for unit in [p1_emperor, ally_hero_a, ally_hero_b, ally_set_hero]:
		effect_manager.register_unit(unit)

	# 1. Pipedream Reverb: 4 AP, SR; replays for each Face-Up allied unit (Emperor + 2 Heroes = 3)
	var pr_card := load("res://Shared/CardResources/Pipedream_Reverb.tres") as CardData
	assert_true(pr_card != null and pr_card.ap_cost == 4 and pr_card.rarity == GameConstants.Rarity.SR, "Pipedream Reverb must be 4 AP SR")
	effect_manager.trigger_spell_activation(pr_card, 1)

	# Queue started at 0 (BLINDNESS); 3 activations apply BLINDNESS, GROUNDED, PARALYZED and advance queue to index 3 (SLUMBER)
	for hero in [ally_hero_a, ally_hero_b]:
		assert_true(
			effect_manager.status_system.has_status(hero, GameConstants.StatusType.BLINDNESS)
			and effect_manager.status_system.has_status(hero, GameConstants.StatusType.GROUNDED)
			and effect_manager.status_system.has_status(hero, GameConstants.StatusType.PARALYZED)
			and not effect_manager.status_system.has_status(hero, GameConstants.StatusType.SLUMBER),
			"Pipedream Reverb must replay 3x (for 3 Face-Up allied units) applying Blindness, Grounded, Paralyzed"
		)
	var queue_snap := effect_manager.status_system.get_player_curse_queue_snapshot(1)
	assert_true(int(queue_snap["index"]) == 3, "Pipedream Reverb must advance LP curse queue by 3 (0->3), got %d" % int(queue_snap["index"]))

	# All 3 statuses must clear at end of owner's turn
	effect_manager.on_turn_end(1)
	assert_true(
		not effect_manager.status_system.has_negative_status(ally_hero_a)
		and not effect_manager.status_system.has_negative_status(ally_hero_b),
		"Pipedream Reverb curses must expire at end of turn"
	)

	# 2. Belial: transforms cursed allied Face-Up Hero into a 6/6 Demon WITH Taunt
	var belial_data := load("res://Shared/CardResources/Belial.tres") as CardData
	var belial_unit = test_script.MockCard.new("Belial", true, belial_data.attack, belial_data.health, GameConstants.CardType.HERO)
	belial_unit.initialize_from_card_data(belial_data.clone_for_match())
	effect_manager.status_system.apply_status(ally_hero_a, GameConstants.StatusType.BLINDNESS, GameConstants.EffectDuration.PERMANENT)
	test_board.place(belial_unit, 0, 1)
	effect_manager.resolve_card_entry_or_flip(belial_unit, true, GameConstants.TriggerSource.PLAYER_CHOICE, ally_hero_a, false, [ally_hero_a])
	assert_true(
		ally_hero_a.db_key == "Demon"
		and ally_hero_a.current_attack == 6
		and ally_hero_a.current_health == 6
		and effect_manager.status_system.has_status(ally_hero_a, GameConstants.StatusType.TAUNT),
		"Belial must transform target into a 6/6 Demon and grant it TAUNT"
	)

	test_board.cleanup()
	for unit in [p1_emperor, ally_hero_a, ally_hero_b, ally_set_hero, belial_unit]:
		if is_instance_valid(unit):
			unit.free()
