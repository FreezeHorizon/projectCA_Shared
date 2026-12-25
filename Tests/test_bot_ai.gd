extends SceneTree

## Headless unit & simulation test suite for ProjectCA Bot AI, Preset Decks, and LocalMatchHost.
## Run via:
##   Godot_v4.8-stable_mono_win64_console.exe --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_bot_ai.gd

var bot_presets_script: GDScript = null
var bot_ai_script: GDScript = null
var local_match_host_script: GDScript = null
var local_match_entities_script: GDScript = null
var game_constants_script: GDScript = null

var passed_count: int = 0
var failed_count: int = 0


func _init() -> void:
	call_deferred("run_all_tests")


func record_result(test_name: String, condition: bool, detail: String = "") -> void:
	if condition:
		passed_count += 1
		print("[PASS] %s%s" % [test_name, (" — " + detail) if not detail.is_empty() else ""])
	else:
		failed_count += 1
		printerr("[FAIL] %s%s" % [test_name, (" — " + detail) if not detail.is_empty() else ""])


func run_all_tests() -> void:
	bot_presets_script = load("res://Shared/Bot/BotPresetDecks.gd") as GDScript
	bot_ai_script = load("res://Shared/Bot/BotAI.gd") as GDScript
	local_match_host_script = load("res://Shared/Bot/LocalMatchHost.gd") as GDScript
	local_match_entities_script = load("res://Shared/Bot/LocalMatchEntities.gd") as GDScript
	game_constants_script = load("res://Shared/CardManager/GameConstants.gd") as GDScript

	print("=== ProjectCA Bot AI & LocalMatchHost Test Suite ===")
	test_all_preset_decks_are_legal_and_have_art()
	test_mulligan_keeps_early_curve_and_returns_bricks()
	test_emperor_placed_first_on_turn_one()
	test_bot_detects_and_executes_emperor_lethal()
	test_bot_executes_combined_board_plus_burn_lethal()
	test_bot_avoids_suiciding_low_atk_into_shiva()
	test_bot_pops_sacred_shield_with_smallest_attacker_first()
	test_bot_smart_satan_curse_awareness()
	test_stall4robe_prickly_robe_otk_combo()
	test_bot_heros_does_not_destroy_own_highest_cost_unit()
	test_full_bot_vs_bot_match_simulation("lp_curse_control", "veda_injured_fury", "LP_Curse_vs_Veda_Fury")
	test_full_bot_vs_bot_match_simulation("lp_demon_tempo", "veda_iron_fortress", "LP_Demon_vs_Veda_Fortress")

	print("=== Bot AI Summary: %d PASSED, %d FAILED ===" % [passed_count, failed_count])
	quit(0 if failed_count == 0 else 1)


func create_headless_host(p1_preset: String, p2_preset: String) -> Node:
	var host: Node = local_match_host_script.new()
	root.add_child(host)
	var p1_deck: DeckData = bot_presets_script.call("build_deck_data", p1_preset)
	var p2_deck: DeckData = bot_presets_script.call("build_deck_data", p2_preset)
	host.call("configure_match", p1_deck, p2_preset, 1, true, p2_deck)
	return host


func place_test_unit_direct(host: Node, card_id: String, owner_id: int, slot_name: StringName) -> BaseCard:
	var card_res: CardData = host.call("load_card_template_clone", card_id)
	var unique_name: String = "TEST_P%d_%s_%s" % [owner_id, card_id.replace(" ", "_"), str(slot_name)]
	var card_node: BaseCard = local_match_entities_script.call("create_headless_card", unique_name, card_res, owner_id)
	card_node.is_face_down = false
	host.get("card_manager").add_child(card_node)
	var slot_node: Node2D = host.get("game_board").call("get_slot_by_name", slot_name)
	slot_node.set("is_occupied", true)
	slot_node.set("card_in_slot", card_node)
	card_node.card_is_in_slot = slot_node
	card_node.state_machine.transition_to(card_node.state_machine.State.ON_BOARD_ENTER, {"trigger_source": 1})
	card_node.reset_action()
	host.call("connect_card_signals", card_node)
	host.get("effect_manager").register_unit(card_node)
	host.get("effect_manager").apply_innate_statuses(card_node)
	if card_node.is_emperor_card:
		var owner_player: Player = host.call("get_player_by_id", owner_id)
		owner_player.emperor_on_board = true
		owner_player.emperor_card_node = card_node
		host.get("card_manager").emperor_position[owner_id - 1] = slot_node
	host.call("broadcast_board_units_sync")
	return card_node


func test_all_preset_decks_are_legal_and_have_art() -> void:
	var presets: Array = bot_presets_script.call("get_all_presets")
	var all_ok: bool = presets.size() >= 7
	var details: Array[String] = []
	for preset in presets:
		var preset_id: String = str(preset.get("preset_id", ""))
		var deck: DeckData = bot_presets_script.call("build_deck_data", preset_id)
		var validation: Dictionary = DeckValidator.validate_deck(deck)
		if not bool(validation.get("valid", false)):
			all_ok = false
			details.append("%s invalid: %s" % [preset_id, str(validation.get("errors", []))])
			continue
		for cid in deck.card_ids:
			var card_res: CardData = CardCatalog.find_card_template(cid)
			if card_res == null or card_res.atlas_region.size == Vector2i.ZERO:
				all_ok = false
				details.append("%s card '%s' missing atlas_region" % [preset_id, cid])
				break
	record_result("test_all_preset_decks_are_legal_and_have_art", all_ok, "%d curated decks validated" % presets.size() if all_ok else "; ".join(details))


func test_mulligan_keeps_early_curve_and_returns_bricks() -> void:
	var host: Node = create_headless_host("lp_curse_control", "lp_curse_control")
	var ai: RefCounted = bot_ai_script.new(1, "control")

	var early_card: BaseCard = local_match_entities_script.call("create_headless_card", "P_2_Moloch_0", host.call("load_card_template_clone", "Moloch"), 2)
	var heavy_card: BaseCard = local_match_entities_script.call("create_headless_card", "P_2_Lucifer_1", host.call("load_card_template_clone", "Lucifer"), 2)
	var brick_card: BaseCard = local_match_entities_script.call("create_headless_card", "P_2_Beelzebub_2", host.call("load_card_template_clone", "Beelzebub"), 2)
	host.get("card_manager").add_child(early_card)
	host.get("card_manager").add_child(heavy_card)
	host.get("card_manager").add_child(brick_card)

	var returns: Array = ai.call("choose_mulligan_returns", [early_card, heavy_card, brick_card])
	var ok: bool = (not returns.has(early_card.name)) and returns.has(heavy_card.name) and returns.has(brick_card.name)
	record_result("test_mulligan_keeps_early_curve_and_returns_bricks", ok, "returned=%s" % str(returns))
	host.queue_free()


func test_emperor_placed_first_on_turn_one() -> void:
	var host: Node = create_headless_host("veda_injured_fury", "lp_curse_control")
	host.call("start_new_match")
	host.call("execute_mulligan_resolution", 1, [])
	host.call("resolve_bot_mulligan", 2)
	if int(host.get("current_player_id")) == 1:
		var p1_emp: BaseCard = host.get("player1").emperor_card_node
		host.call("handle_play_card_request", 1, p1_emp.get_database_key(), &"D2", false)
		host.call("execute_end_turn", 1)

	var actions: Array = host.call("run_bot_turn_sync", 2)
	var first_action_is_emperor: bool = not actions.is_empty() and str(actions[0].get("type", "")) == "play_card" and str(actions[0].get("card_key", "")) == "Emperor of Lost Paradise"
	var ok: bool = first_action_is_emperor and bool(host.get("player2").emperor_on_board)
	record_result("test_emperor_placed_first_on_turn_one", ok, "bot_actions=%d, emperor_on_board=%s" % [actions.size(), str(host.get("player2").emperor_on_board)])
	host.queue_free()


func test_bot_detects_and_executes_emperor_lethal() -> void:
	var host: Node = create_headless_host("veda_injured_fury", "lp_demon_tempo")
	host.call("build_subsystems")
	host.set("current_game_phase", 3) # OPPONENT_TURN
	host.set("current_player_id", 2)
	host.get("player2").current_ap = 5

	var p1_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"C2")
	p1_emp.current_health = 4
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A2")
	var lethal_attacker: BaseCard = place_test_unit_direct(host, "Samael", 2, &"C3")
	lethal_attacker.reset_action()
	place_test_unit_direct(host, "Lucifer", 1, &"B3")

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var is_lethal_attack: bool = str(chosen.get("type", "")) == "attack" and str(chosen.get("defender_name", "")) == p1_emp.name
	if is_lethal_attack:
		host.call("execute_bot_action", 2, chosen)
	var ok: bool = is_lethal_attack and int(host.get("current_game_phase")) == 4 and int(host.get("winner_player_id")) == 2
	record_result("test_bot_detects_and_executes_emperor_lethal", ok, "chosen=%s, winner=%d" % [str(chosen.get("reason", "")), int(host.get("winner_player_id"))])
	host.queue_free()


func test_bot_executes_combined_board_plus_burn_lethal() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host.call("build_subsystems")
	host.set("current_game_phase", 3) # OPPONENT_TURN
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2
	host.get("player2").current_ap = 5

	var enemy_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C2")
	enemy_emp.current_health = 7
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	# 4 ATK attacker adjacent to Enemy Emperor (not lethal on its own: 4 < 7)
	var striker: BaseCard = place_test_unit_direct(host, "Diti", 2, &"C3")
	striker.current_attack = 4
	striker.base_attack = 4
	striker.reset_action()
	# Tempting adjacent 3/2 enemy hero to verify Bot goes face instead of trading!
	var bait_enemy: BaseCard = place_test_unit_direct(host, "Moloch", 1, &"B3")
	bait_enemy.current_health = 2
	# Dimme (3 damage battlecry to Enemy Emperor) in hand -> 4 + 3 = 7 combined lethal!
	var dimme_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Dimme_Hand", host.call("load_card_template_clone", "Dimme"), 2)
	host.get("card_manager").add_child(dimme_card)
	host.get("player2").hand_cards.append(dimme_card)

	var actions: Array = []
	for _step in range(5):
		if int(host.get("current_game_phase")) == 4:
			break
		var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
		if str(chosen.get("type", "")) == "end_turn":
			break
		actions.append(str(chosen.get("type", "")) + ":" + str(chosen.get("reason", "")))
		host.call("execute_bot_action", 2, chosen)

	var enemy_emp_hp: int = enemy_emp.current_health if is_instance_valid(enemy_emp) else 0
	var ok: bool = int(host.get("current_game_phase")) == 4 and int(host.get("winner_player_id")) == 2 and enemy_emp_hp <= 0
	record_result(
		"test_bot_executes_combined_board_plus_burn_lethal",
		ok,
		"enemy_emp_hp=%d, winner=%d, actions=%s" % [enemy_emp_hp, int(host.get("winner_player_id")), str(actions)]
	)
	host.queue_free()


func test_bot_avoids_suiciding_low_atk_into_shiva() -> void:
	var host: Node = create_headless_host("veda_injured_fury", "lp_curse_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("player2").current_ap = 0

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	var shiva: BaseCard = place_test_unit_direct(host, "Shiva", 1, &"B2")
	var small_unit: BaseCard = place_test_unit_direct(host, "Fog Raven", 2, &"B3")
	small_unit.reset_action()

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var attacked_shiva: bool = str(chosen.get("type", "")) == "attack" and str(chosen.get("defender_name", "")) == shiva.name
	record_result("test_bot_avoids_suiciding_low_atk_into_shiva", not attacked_shiva, "chosen=%s (%s)" % [str(chosen.get("type", "")), str(chosen.get("reason", ""))])
	host.queue_free()


func test_bot_pops_sacred_shield_with_smallest_attacker_first() -> void:
	var host: Node = create_headless_host("veda_iron_fortress", "lp_demon_tempo")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("player2").current_ap = 0

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	var shielded_enemy: BaseCard = place_test_unit_direct(host, "Lucifer", 1, &"B2")
	var small_bot: BaseCard = place_test_unit_direct(host, "Moloch", 2, &"B3")
	var big_bot: BaseCard = place_test_unit_direct(host, "Beelzebub", 2, &"C2")
	small_bot.reset_action()
	big_bot.reset_action()

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var ok: bool = str(chosen.get("type", "")) == "attack" and str(chosen.get("attacker_name", "")) == small_bot.name and str(chosen.get("defender_name", "")) == shielded_enemy.name
	record_result("test_bot_pops_sacred_shield_with_smallest_attacker_first", ok, "attacker=%s (expected %s)" % [str(chosen.get("attacker_name", "")), small_bot.name])
	host.queue_free()


func test_bot_smart_satan_curse_awareness() -> void:
	var host: Node = create_headless_host("lp_demon_tempo", "lp_curse_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("player2").current_ap = 4

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	var bot_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	bot_emp.reset_action()
	var enemy_satan: BaseCard = place_test_unit_direct(host, "Satan", 1, &"D2")
	var own_satan: BaseCard = place_test_unit_direct(host, "Satan", 2, &"B1")

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var targets: Array = chosen.get("target_card_names", [])
	var cursed_enemy_satan: bool = targets.has(enemy_satan.name)
	var cursed_own_satan: bool = str(chosen.get("type", "")) == "emperor_skill" and targets.has(own_satan.name)
	var ok: bool = (not cursed_enemy_satan) and cursed_own_satan
	record_result("test_bot_smart_satan_curse_awareness", ok, "chosen=%s targets=%s" % [str(chosen.get("type", "")), str(targets)])
	host.queue_free()


func test_stall4robe_prickly_robe_otk_combo() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_stall4robe_otk")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2
	host.get("player2").current_ap = 6

	var enemy_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	enemy_emp.current_health = 20
	var bot_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	var robe_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	host.get("effect_manager").equip_artifact(bot_emp, robe_res.artifact_data, robe_res.innate_statuses)
	var alaksmi: BaseCard = place_test_unit_direct(host, "Alaksmi", 2, &"B2")
	place_test_unit_direct(host, "Kubera", 2, &"A3")

	var daitya_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Daitya_Hand", host.call("load_card_template_clone", "Daitya"), 2)
	host.get("card_manager").add_child(daitya_card)
	host.get("player2").hand_cards.append(daitya_card)

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var picked_otk: bool = (
		str(chosen.get("type", "")) == "play_card"
		and str(chosen.get("card_key", "")) == "Daitya"
		and (chosen.get("target_card_names", []) as Array).has(alaksmi.name)
	)
	if picked_otk:
		host.call("execute_bot_action", 2, chosen)
	var enemy_emp_hp: int = enemy_emp.current_health if is_instance_valid(enemy_emp) else 0
	var bot_emp_hp: int = bot_emp.current_health if is_instance_valid(bot_emp) else 0
	var ok: bool = picked_otk and int(host.get("current_game_phase")) == 4 and int(host.get("winner_player_id")) == 2 and enemy_emp_hp <= 0
	record_result(
		"test_stall4robe_prickly_robe_otk_combo",
		ok,
		"picked_otk=%s, enemy_emp_hp=%d, bot_emp_hp=%d, winner=%d" % [str(picked_otk), enemy_emp_hp, bot_emp_hp, int(host.get("winner_player_id"))]
	)
	host.queue_free()


func test_bot_heros_does_not_destroy_own_highest_cost_unit() -> void:
	var host: Node = create_headless_host("veda_iron_fortress", "lp_meta_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("player2").current_ap = 5

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A2")
	place_test_unit_direct(host, "Puadotaci", 2, &"B2") # 8 AP ally — highest on board!
	place_test_unit_direct(host, "Dasa", 1, &"C2") # 2 AP enemy

	var heros_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Heros_Hand", host.call("load_card_template_clone", "Heros"), 2)
	host.get("card_manager").add_child(heros_card)
	host.get("player2").hand_cards.append(heros_card)

	var choice_own_highest: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var skipped_own: bool = not (str(choice_own_highest.get("type", "")) == "play_card" and str(choice_own_highest.get("card_key", "")) == "Heros")

	# Now put an 8 AP enemy Satan while Bot removes its own 8 AP Puadotaci
	var own_puado: BaseCard = host.get("card_manager").call("find_card_by_name", "TEST_P2_Puadotaci_B2")
	own_puado.card_is_in_slot.is_occupied = false
	own_puado.card_is_in_slot.card_in_slot = null
	own_puado.card_is_in_slot = null
	place_test_unit_direct(host, "Satan", 1, &"C3")

	var choice_enemy_highest: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var played_against_enemy: bool = str(choice_enemy_highest.get("type", "")) == "play_card" and str(choice_enemy_highest.get("card_key", "")) == "Heros"

	record_result(
		"test_bot_heros_does_not_destroy_own_highest_cost_unit",
		skipped_own and played_against_enemy,
		"skipped_own=%s, played_vs_enemy=%s" % [str(skipped_own), str(played_against_enemy)]
	)
	host.queue_free()


func test_full_bot_vs_bot_match_simulation(p1_preset: String, p2_preset: String, label: String) -> void:
	var host: Node = create_headless_host(p1_preset, p2_preset)
	var p1_preset_info: Dictionary = bot_presets_script.call("get_preset_by_id", p1_preset)
	var p1_ai: RefCounted = bot_ai_script.new(1, str(p1_preset_info.get("archetype", "control")))
	host.call("start_new_match")
	host.call("resolve_bot_mulligan", 1, p1_ai)
	host.call("resolve_bot_mulligan", 2, host.get("bot_ai"))

	var total_actions: int = 0
	var turns_played: int = 0
	var max_turns: int = 44

	while int(host.get("current_game_phase")) != 4 and turns_played < max_turns:
		var active_id: int = int(host.get("current_player_id"))
		var active_ai: RefCounted = p1_ai if active_id == 1 else host.get("bot_ai")
		var turn_actions: Array = host.call("run_bot_turn_sync", active_id, active_ai)
		total_actions += turn_actions.size()
		turns_played += 1

	var p1_obj: Player = host.get("player1")
	var p2_obj: Player = host.get("player2")
	var both_emperors_placed: bool = p1_obj.emperor_on_board and p2_obj.emperor_on_board
	var p1_hp: int = p1_obj.emperor_card_node.current_health if is_instance_valid(p1_obj.emperor_card_node) else 0
	var p2_hp: int = p2_obj.emperor_card_node.current_health if is_instance_valid(p2_obj.emperor_card_node) else 0
	var combat_happened: bool = (p1_hp < 20 or p2_hp < 20) and total_actions >= 12
	var ok: bool = both_emperors_placed and combat_happened
	record_result(
		"test_full_bot_vs_bot_%s" % label,
		ok,
		"turns=%d, actions=%d, P1_HP=%d, P2_HP=%d, winner=%d (%s)" % [turns_played, total_actions, p1_hp, p2_hp, int(host.get("winner_player_id")), str(host.get("game_over_reason"))]
	)
	host.queue_free()
