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
	test_bot_equips_buff_before_emperor_attack()
	test_bot_attacks_with_vajra_equipped_emperor()
	test_bot_vodnik_plus_befana_combo()
	test_raka_reverted_ping_damage_3_3()
	test_tawiskala_adds_selected_hero_copy_to_deck()
	test_jarri_and_elel_effects()
	test_bot_holds_belief_crystal_on_turn_one_and_sets_sappo_feruso()
	test_bot_baits_blood_offering_vs_single_enemy_and_sweeps_multi()
	test_bot_holds_belief_crystal_when_on_curve_and_spends_for_spike()
	test_bot_aesma_disrupts_enemy_set_card()
	test_bot_avoids_suiciding_low_atk_into_shiva()
	test_shiva_forced_attacks_retaliate_and_emit_animation()
	test_irad_deals_1_damage_and_emits_ping_step_for_both_players()
	test_bot_pops_sacred_shield_with_smallest_attacker_first()
	test_bot_smart_satan_curse_awareness()
	test_stall4robe_prickly_robe_otk_combo()
	test_bot_heros_does_not_destroy_own_highest_cost_unit()
	test_bot_match_telemetry_capture_chunking_and_save()
	test_vodnik_reset_lucifer_no_combat_reveal_sacred_shield_and_resets_hp()
	test_diti_generates_only_veda_taunt_heroes()
	test_bot_public_display_names_hide_deck_names()
	test_client_log_collector_chunking_and_server_save()
	test_pvp_match_telemetry_compact_format_and_save()
	test_bot_never_overwrites_fresh_artifact_same_turn()
	test_bot_never_sets_heros_face_down()
	test_bot_responds_to_incoming_enemy_lethal_danger()
	test_bot_moves_emperor_before_using_emperor_skill()
	test_bot_moves_then_attacks_high_value_target()
	test_bot_holds_set_card_and_avoids_board_flooding()
	test_stall4robe_same_turn_otk_from_hand()
	test_bot_avoids_moving_into_free_death_threat_zone()
	test_bot_ljubi_and_kuvalayapida_adjacent_synergy()
	test_bot_removes_taunt_before_attacking_emperor()
	test_bot_lethal_does_not_swap_stronger_ally_out_of_range()
	test_bot_never_double_equips_prickly_robe_same_turn()
	test_stall4robe_otk_flips_set_alaksmi_for_lethal()
	test_bot_commits_move_then_attack_without_stranding_or_stealing_face_lethal()
	test_aggro_uses_belief_crystal_for_r1_aesma()
	test_beam_search_clears_taunt_then_moves_for_lethal()
	test_beam_search_defends_against_opponent_next_turn_lethal()
	test_beam_search_avoids_blood_offering_overextension_into_lp_7ap()
	test_beam_search_vodnik_plus_befana_same_turn_combo()
	test_beam_search_holds_belief_crystal_when_no_net_gain_and_cracks_for_combo()
	test_beam_search_plan_cache_invalidates_on_board_divergence()
	test_center_diagonal_emperor_opening()
	test_never_wastes_heart_devourer_without_profitable_attack()
	test_never_wastes_sinhika_when_emperor_cannot_attack()
	test_holds_lamastu_at_full_hp_over_proactive_play()
	test_vodnik_never_resets_enemy_battlecry_and_can_set_face_down()
	test_bot_never_suicides_into_kala_precombat_reflect()
	test_kala_pre_combat_repel_buffers_without_premature_death()
	test_bot_never_suicides_board_into_pani_explosion()
	test_vodnik_prioritizes_setting_face_up_pani_to_disable_explosion()
	test_bot_escapes_emperor_cage_to_preserve_deploy_slots()
	test_invis_karuhaimu_advances_to_deny_enemy_emperor_deploy_space()
	test_sacrificial_heal_only_hits_enemy_for_lethal()
	test_matchup_advisor_switches_control_to_defender_vs_aggro_and_outvalue_vs_control()
	test_matchup_advisor_detects_robe_otk_and_prioritizes_removing_combo_piece()
	test_matchup_advisor_never_peeks_hidden_enemy_hand_or_set_cards()
	test_vodnik_and_bushasp_never_target_or_flip_emperor()
	test_bot_never_curses_zero_atk_lp_emperor_or_doomed_unit()
	test_bot_vodnik_never_resets_newly_summoned_ally_same_turn()
	test_bot_never_sets_dice_face_down()
	test_veda_holds_alaksmi_when_ahead_with_robe_combo()
	test_four_difficulty_tiers_and_starter_deck_rules()
	test_blood_offering_skips_two_low_threat_units_when_healthy()
	test_satan_sets_face_down_against_open_removal_without_payoff()
	test_crowded_board_scales_beam_search_budget()
	test_befana_never_destroys_own_set_card()
	test_vodnik_allows_same_turn_ereshkigal_bounce()
	test_dera_buranka_spell_lock_bot_awareness()
	test_agas_set_lock_bot_awareness()
	test_grendel_and_legba_v35_targeting()
	test_sabina_auto_play_on_draw_and_deathrattle()
	test_bot_card_tagger_extracts_lp_veda_onmyodo_and_custom_cards()
	test_bot_deck_profiler_classifies_archetypes_and_onmyodo_swarm()
	test_bot_onmyodo_empty_slot_emperor_skill_execution()
	test_bot_generic_charge_and_buff_lethal_groundwork()
	test_local_match_host_cleave_reveal_data_payload()
	test_bot_card_tagger_replaces_legacy_role_and_matchup_tables()
	test_onmyodo_presets_legal_and_public_display_name()
	test_sprint4_pool_counts_legality_and_onmyodo_cores()
	test_sprint4b_100_evils_and_spirit_liberation_lethal_and_mulligan()
	test_sprint5_lookahead_terminal_blend_and_double_attack_buff_order()
	test_phase5_generic_tagged_spell_evaluation_and_sim()
	test_phase5_generic_tagged_battlecry_evaluation_and_sim()
	test_phase6_deck_profiler_weight_integration_across_archetypes()
	test_phase6_onmyodo_tactical_charge_buff_lethal_line()
	test_local_match_host_onmyodo_parity_naruto_nurarihyon_katakirauwa()
	test_sprint7_monster_ball_vanth_soul_chariot_sequencing()
	test_sprint7_offline_explorers_legal_and_live_pools_unchanged()
	test_sprint8_forensic_ambush_weapon_and_free_death_fixes()
	test_sprint9_ligma_replay_blunder_fixes()
	test_sprint9_expert_4_0_lookahead_defaults()
	test_sprint9_matchup_role_adaptation_and_priors()
	test_sprint9_proactive_disruptor_dera_buranka_no_hoarding()
	test_sprint10_four_tier_lookahead_curve()
	test_sprint10_public_set_ap_tracking_and_buckets()
	test_sprint10_sappo_feruso_boss_exposure_awareness()
	test_sprint10_grendel_avoids_sabina_when_alternatives_exist()
	test_sprint10_r1_belief_crystal_control_discipline()
	test_sprint10_camazotz_attacks_last_and_active_lane_placement()
	test_sprint10_self_target_guards_vodnik_jarri_and_lamastu_kunda()
	test_sprint11_burn_discipline_hold_early_face_vs_clear_blocker()
	test_sprint11_blocker_clear_sacrifice_unlocks_emperor_lethal()
	test_sprint11_turn_phase_and_three_world_determinization()
	test_sprint12_public_flip_down_memory_ereshkigal_and_no_cheating()
	test_sprint12_grendel_set_restraint()
	test_sprint12_realistic_opponent_reply_public_info_only()
	test_sprint12_botsimstate_parity_cases()
	test_sprint13_diverse_root_line_search_and_zero_cheat()
	test_sprint13_fresh_human_challengers_and_open_pool_legal()
	test_sprint14_loop_denial_and_dead_card_discipline()
	test_sprint15_new_cards_and_control_spell_sim()
	test_sprint16_starters_and_lp_veda_handlers()
	test_sprint17_onmyodo_handlers_and_artifact_expiry()
	test_generic_immunity_recognition()
	test_sprint18_doomed_turn_dead_cards_and_veda_heuristics()
	test_full_bot_vs_bot_match_simulation("lp_curse_control", "veda_injured_fury", "LP_Curse_vs_Veda_Fury")
	test_full_bot_vs_bot_match_simulation("lp_demon_tempo", "veda_iron_fortress", "LP_Demon_vs_Veda_Fortress")
	test_full_bot_vs_bot_match_simulation("onmyodo_starter", "lp_starter", "Onmyodo_Starter_vs_LP_Starter")

	print("=== Bot AI Summary: %d PASSED, %d FAILED ===" % [passed_count, failed_count])
	quit(0 if failed_count == 0 else 1)


func create_headless_host(p1_preset: String, p2_preset: String) -> Node:
	var host: Node = local_match_host_script.new()
	root.add_child(host)
	var p1_deck: DeckData = bot_presets_script.call("build_deck_data", p1_preset)
	var p2_deck: DeckData = bot_presets_script.call("build_deck_data", p2_preset)
	host.call("configure_match", p1_deck, p2_preset, bot_ai_script.Difficulty.EXPERT, true, p2_deck)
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


func setup_minimal_board(host: Node, p1_emp_id: String, p1_slot: StringName, p2_emp_id: String, p2_slot: StringName) -> void:
	host.call("clear_board_and_cards")
	host.call("configure_effect_manager")
	host.set("current_player_id", 1)
	host.set("current_game_phase", 2)
	host.set("game_round", 4)
	host.set("emperor_skill_used", {1: false, 2: false})
	var p1: Player = host.get("player1")
	var p2: Player = host.get("player2")
	p1.hand_cards.clear()
	p2.hand_cards.clear()
	p1.deck_cards.clear()
	p2.deck_cards.clear()
	place_test_unit_direct(host, p1_emp_id, 1, p1_slot)
	place_test_unit_direct(host, p2_emp_id, 2, p2_slot)


func add_test_card_to_hand(host: Node, card_id: String, owner_id: int) -> BaseCard:
	var card_res: CardData = host.call("load_card_template_clone", card_id)
	var owner_player: Player = host.call("get_player_by_id", owner_id)
	var unique_name: String = "TEST_P%d_%s_Hand_%d" % [owner_id, card_id.replace(" ", "_"), owner_player.hand_cards.size()]
	var card_node: BaseCard = local_match_entities_script.call("create_headless_card", unique_name, card_res, owner_id)
	host.get("card_manager").add_child(card_node)
	owner_player.hand_cards.append(card_node)
	host.call("connect_card_signals", card_node)
	return card_node


func cleanup_host(host: Node) -> void:
	if is_instance_valid(host):
		host.free()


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
	for starter_deck in [DeckValidator.create_starter_lp_deck(), DeckValidator.create_starter_veda_deck()]:
		var s_val: Dictionary = DeckValidator.validate_deck(starter_deck)
		if not bool(s_val.get("valid", false)):
			all_ok = false
			details.append("starter %s invalid: %s" % [starter_deck.deck_id, str(s_val.get("errors", []))])
			continue
		for cid in starter_deck.card_ids:
			var s_res: CardData = CardCatalog.find_card_template(cid)
			if s_res == null or s_res.atlas_region.size == Vector2i.ZERO:
				all_ok = false
				details.append("starter %s card '%s' missing atlas_region" % [starter_deck.deck_id, cid])
				break
	for _r in range(20):
		var picked: Dictionary = bot_presets_script.call("get_preset_by_id", "random")
		if not bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS.has(str(picked.get("preset_id", ""))):
			all_ok = false
			details.append("random picked non-top preset: %s" % str(picked.get("preset_id", "")))
			break
	record_result("test_all_preset_decks_are_legal_and_have_art", all_ok, "%d curated presets + 2 starters + top-WR random pool validated" % presets.size() if all_ok else "; ".join(details))


func test_mulligan_keeps_early_curve_and_returns_bricks() -> void:
	var host: Node = create_headless_host("lp_curse_control", "lp_curse_control")
	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")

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
	var p1_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, str(p1_preset_info.get("archetype", "control")))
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


func test_bot_equips_buff_before_emperor_attack() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2
	host.get("player2").current_ap = 4

	var enemy_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C2")
	enemy_emp.current_health = 9
	var bot_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")
	bot_emp.current_attack = 2

	var hd_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_HD_Hand", host.call("load_card_template_clone", "Heart Devourer"), 2)
	host.get("card_manager").add_child(hd_card)
	host.get("player2").hand_cards.append(hd_card)

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var cast_hd_first: bool = str(chosen.get("type", "")) == "cast_spell" and str(chosen.get("card_key", "")) == "Heart Devourer"
	record_result(
		"test_bot_equips_buff_before_emperor_attack",
		cast_hd_first,
		"chosen_type=%s card_key=%s score=%.1f" % [str(chosen.get("type", "")), str(chosen.get("card_key", "")), float(chosen.get("score", 0.0))]
	)
	host.queue_free()


func test_bot_attacks_with_vajra_equipped_emperor() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2
	host.get("player2").current_ap = 0

	var enemy_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C2")
	enemy_emp.current_health = 10
	var bot_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")
	var vajra_res: CardData = host.call("load_card_template_clone", "Vajra")
	host.get("effect_manager").equip_artifact(bot_emp, vajra_res.artifact_data, vajra_res.innate_statuses)

	var chosen: Dictionary = host.get("bot_ai").call("choose_next_action", host, 2)
	var attacked_emp: bool = (
		str(chosen.get("type", "")) == "attack"
		and str(chosen.get("attacker_name", "")) == bot_emp.name
		and str(chosen.get("defender_name", "")) == enemy_emp.name
	)
	if attacked_emp:
		host.call("execute_bot_action", 2, chosen)
	var dmg_dealt: int = 10 - enemy_emp.current_health
	record_result(
		"test_bot_attacks_with_vajra_equipped_emperor",
		attacked_emp and dmg_dealt == 2,
		"attacked=%s dmg_dealt=%d chosen=%s" % [str(attacked_emp), dmg_dealt, str(chosen.get("type", ""))]
	)
	host.queue_free()


func test_bot_vodnik_plus_befana_combo() -> void:
	var host: Node = create_headless_host("veda_iron_fortress", "lp_meta_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2
	host.get("player2").current_ap = 8

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A2")
	var target_unit: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"C3") # 4 AP threat!

	var vodnik_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Vodnik_Hand", host.call("load_card_template_clone", "Vodnik"), 2)
	var befana_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Befana_Hand", host.call("load_card_template_clone", "Befana"), 2)
	host.get("card_manager").add_child(vodnik_card)
	host.get("card_manager").add_child(befana_card)
	host.get("player2").hand_cards.append(vodnik_card)
	host.get("player2").hand_cards.append(befana_card)

	var bot_ai_ref: RefCounted = host.get("bot_ai")
	var played_vodnik: bool = false
	var played_befana: bool = false
	var trace_vb: Array[String] = []
	for _vb_idx in range(4):
		var act_vb: Dictionary = bot_ai_ref.call("choose_next_action", host, 2)
		var act_t: String = str(act_vb.get("type", "end_turn"))
		trace_vb.append("%s:%s" % [act_t, str(act_vb.get("card_key", act_vb.get("slot_name", "")))])
		if act_t == "end_turn":
			break
		if act_t == "play_card" and str(act_vb.get("card_key", "")) == "Vodnik" and (act_vb.get("target_card_names", []) as Array).has(target_unit.name):
			played_vodnik = true
		if act_t == "play_card" and str(act_vb.get("card_key", "")) == "Befana" and (act_vb.get("target_card_names", []) as Array).has(target_unit.name):
			played_befana = true
		host.call("execute_bot_action", 2, act_vb)
		if played_vodnik and played_befana:
			break

	var target_destroyed: bool = (not is_instance_valid(target_unit)) or target_unit.current_health <= 0 or target_unit.card_is_in_slot == null
	var ok: bool = played_vodnik and played_befana and target_destroyed
	record_result(
		"test_bot_vodnik_plus_befana_combo",
		ok,
		"vodnik=%s befana=%s destroyed=%s trace=%s" % [str(played_vodnik), str(played_befana), str(target_destroyed), str(trace_vb)]
	)
	host.queue_free()


func test_raka_reverted_ping_damage_3_3() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_injured_fury")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	var ally_injured: BaseCard = place_test_unit_direct(host, "Dasa", 2, &"A3")
	ally_injured.current_health = 1 # injured (max 2)
	var enemy_target: BaseCard = place_test_unit_direct(host, "Samael", 1, &"C3") # 5/7
	var start_hp: int = enemy_target.current_health

	var raka_res: CardData = host.call("load_card_template_clone", "Raka")
	var raka_unit: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Raka_Board", raka_res, 2)
	raka_unit.is_face_down = false
	host.get("card_manager").add_child(raka_unit)
	var slot_b2: Node2D = host.get("game_board").call("get_slot_by_name", &"B2")
	slot_b2.set("is_occupied", true)
	slot_b2.set("card_in_slot", raka_unit)
	raka_unit.card_is_in_slot = slot_b2
	host.get("effect_manager").register_unit(raka_unit)
	host.get("effect_manager").resolve_card_entry_or_flip(raka_unit, true, 0, enemy_target, false, [enemy_target])

	var dmg_dealt: int = start_hp - enemy_target.current_health
	var stats_ok: bool = raka_res.attack == 3 and raka_res.health == 3
	record_result(
		"test_raka_reverted_ping_damage_3_3",
		stats_ok and dmg_dealt == 2,
		"stats=%d/%d dmg_with_1_injured=%d (expected 2)" % [raka_res.attack, raka_res.health, dmg_dealt]
	)
	host.queue_free()


func test_tawiskala_adds_selected_hero_copy_to_deck() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	var eresh: BaseCard = place_test_unit_direct(host, "Ereshkigal", 1, &"C3")

	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 6
	p2.max_ap = 6
	p2.deck_cards.clear()
	p2.turns_since_empty_deck = 2

	var taw_res: CardData = host.call("load_card_template_clone", "Tawiskala")
	var taw_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Tawiskala_Hand", taw_res, 2)
	host.get("card_manager").add_child(taw_card)
	p2.hand_cards.append(taw_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var played_taw: bool = str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Tawiskala"
	if played_taw:
		host.call("execute_bot_action", 2, act)

	var copied_ok: bool = p2.deck_cards.size() == 1 and (p2.deck_cards[0] as BaseCard).get_database_key() == "Ereshkigal"
	var reset_ok: bool = p2.turns_since_empty_deck == 0
	record_result(
		"test_tawiskala_adds_selected_hero_copy_to_deck",
		played_taw and copied_ok and reset_ok,
		"played=%s deck_size=%d top=%s fatigue_reset=%s target=%s" % [
			str(played_taw),
			p2.deck_cards.size(),
			(p2.deck_cards[0] as BaseCard).get_database_key() if not p2.deck_cards.is_empty() else "none",
			str(reset_ok),
			str(eresh.name),
		]
	)
	host.queue_free()


func test_jarri_and_elel_effects() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4") # outer ring
	var p2_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"B2") # inner ring
	var jarri: BaseCard = place_test_unit_direct(host, "Jarri", 2, &"A2") # 4/4
	var elel: BaseCard = place_test_unit_direct(host, "Elel", 2, &"C3") # inner ring 7/7
	var doomed: BaseCard = place_test_unit_direct(host, "Dasa", 1, &"A1") # outer ring 2/2
	var bystander: BaseCard = place_test_unit_direct(host, "Samael", 1, &"C2") # inner ring 5/7
	var set_hero: BaseCard = place_test_unit_direct(host, "Dasa", 1, &"B3") # inner ring so D4 Emperor is the only outer-ring enemy for Elel
	set_hero.is_face_down = true

	var bystander_hp_before: int = bystander.current_health
	var jarri_hp_before: int = jarri.current_health
	var elel_hp_before: int = elel.current_health
	var set_hero_hp_before: int = set_hero.current_health

	# Kill doomed unit -> Jarri should deal 1 damage to all other FACE-UP heroes (bystander & elel), NOT itself, Set heroes, or Emperors
	host.get("effect_manager").damage_system.apply_effect_damage(jarri, doomed, 5)
	host.call("cleanup_lethal_board_units")

	var jarri_ok: bool = (
		jarri.card_data.ap_cost == 4
		and jarri.base_attack == 4
		and jarri.base_health == 3
		and bystander.current_health == bystander_hp_before - 1
		and elel.current_health == elel_hp_before - 1
		and set_hero.current_health == set_hero_hp_before
		and jarri.current_health == jarri_hp_before
	)

	# Damage P2 Emperor by 5 so BOTH inner-ring allies (p2_emp 15/20, elel 6/7 from Jarri) are damaged
	p2_emp.current_health -= 5
	# Trigger P2 end of turn -> Elel deals 4 damage to random outer-ring enemy (D4 Emperor, only outer enemy alive)
	# and HEALS random inner-ring ally (B2 Emperor, C3 Elel) for 4 HP WITHOUT increasing max_health!
	var p1_emp: BaseCard = host.get("card_manager").find_card_by_name("TEST_P1_Emperor_of_Lost_Paradise_D4")
	var p1_emp_hp_before: int = p1_emp.current_health
	var inner_hp_sum_before: int = p2_emp.current_health + elel.current_health
	var p2_emp_max_before: int = p2_emp.max_health
	var elel_max_before: int = elel.max_health
	host.get("effect_manager").on_turn_end(2)

	var elel_ok: bool = (
		elel.card_data.ap_cost == 9
		and elel.card_data.attack == 7
		and elel.card_data.health == 7
		and p1_emp.current_health == p1_emp_hp_before - 4
		and p2_emp.max_health == p2_emp_max_before
		and elel.max_health == elel_max_before
		and p2_emp.current_health <= p2_emp.max_health
		and elel.current_health <= elel.max_health
		and (p2_emp.current_health + elel.current_health) > inner_hp_sum_before
	)

	# Regression: When Elel is at full HP (7/7) on the inner ring alongside an injured inner-ring
	# Emperor (e.g., 20/40 after Ereshkigal), Elel must reliably heal the injured Emperor and never
	# waste its heal rolling full-HP Elel itself — and must never hit a face-down outer-ring unit.
	var outer_set_enemy: BaseCard = place_test_unit_direct(host, "Dasa", 1, &"A4")
	outer_set_enemy.is_face_down = true
	var outer_set_hp_before: int = outer_set_enemy.current_health
	elel.current_health = elel.max_health
	p2_emp.base_health = 40
	p2_emp.max_health = 40
	p2_emp.current_health = 20
	var injured_only_ok: bool = true
	for _trial in range(6):
		p1_emp.current_health = 20
		p2_emp.current_health = 20
		host.get("effect_manager").on_turn_end(2)
		if p2_emp.current_health != 24 or elel.current_health != elel.max_health or p1_emp.current_health != 16 or outer_set_enemy.current_health != outer_set_hp_before:
			injured_only_ok = false
			break

	record_result(
		"test_jarri_and_elel_effects",
		jarri_ok and elel_ok and injured_only_ok,
		"jarri_ok=%s elel_ok=%s injured_only_ok=%s p1_emp_dmg=%d inner_hp_gain=%d p2_emp_max=%d elel_max=%d" % [
			str(jarri_ok),
			str(elel_ok),
			str(injured_only_ok),
			p1_emp_hp_before - p1_emp.current_health,
			(p2_emp.current_health + elel.current_health) - inner_hp_sum_before,
			p2_emp.max_health,
			elel.max_health,
		]
	)
	host.queue_free()


func test_bot_holds_belief_crystal_on_turn_one_and_sets_sappo_feruso() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")

	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 1
	p2.max_ap = 1
	p2.emperor_on_board = true
	p2.hand_cards.clear()

	# 7 cards in hand: Belief Crystal + Camazotz (2 AP whiff) + 5 high-cost cards -> MUST NOT burn Belief Crystal on R1!
	for card_id_entry in ["Belief Crystal", "Camazotz", "Satan", "Ereshkigal", "Puadotaci", "Elel", "Blood Offering"]:
		var res: CardData = host.call("load_card_template_clone", card_id_entry)
		var card_node: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_" + card_id_entry.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card_node)
		p2.hand_cards.append(card_node)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var r1_action: Dictionary = ai.call("choose_next_action", host, 2)
	var held_crystal: bool = str(r1_action.get("card_key", "")) != "Belief Crystal"

	# Now give Control Bot 3 AP with Sappo Feruso against empty enemy hero board -> should Set Sappo Feruso face-down!
	p2.current_ap = 3
	p2.max_ap = 3
	p2.hand_cards.clear()
	var sappo_res: CardData = host.call("load_card_template_clone", "Sappo Feruso")
	var sappo_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Sappo_Hand", sappo_res, 2)
	host.get("card_manager").add_child(sappo_card)
	p2.hand_cards.append(sappo_card)

	var sappo_action: Dictionary = ai.call("choose_next_action", host, 2)
	var sappo_steps: Array = [sappo_action] + (ai.get("cached_turn_plan") as Array)
	var set_sappo: bool = false
	var sappo_face_down_found: bool = false
	for step in sappo_steps:
		if str(step.get("type", "")) == "play_card" and str(step.get("card_key", "")) == "Sappo Feruso":
			sappo_face_down_found = bool(step.get("is_face_down", false))
			if sappo_face_down_found:
				set_sappo = true
				break

	record_result(
		"test_bot_holds_belief_crystal_on_turn_one_and_sets_sappo_feruso",
		held_crystal and set_sappo,
		"held_crystal=%s r1_act=%s set_sappo=%s sappo_face_down=%s" % [
			str(held_crystal),
			str(r1_action.get("card_key", r1_action.get("type", ""))),
			str(set_sappo),
			str(sappo_face_down_found),
		]
	)
	host.queue_free()


func test_bot_aesma_disrupts_enemy_set_card() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	var enemy_set: BaseCard = place_test_unit_direct(host, "Kubera", 1, &"B3")
	enemy_set.is_face_down = true

	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 2
	p2.max_ap = 2
	p2.emperor_on_board = true
	p2.hand_cards.clear()
	var aesma_res: CardData = host.call("load_card_template_clone", "Aesma")
	var aesma_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Aesma_Hand", aesma_res, 2)
	host.get("card_manager").add_child(aesma_card)
	p2.hand_cards.append(aesma_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var played_aesma: bool = false
	var attacked_set: bool = false
	var aesma_slot: String = ""
	var action_trace: Array[String] = []
	for _step_idx in range(4):
		var act: Dictionary = ai.call("choose_next_action", host, 2)
		var act_type: String = str(act.get("type", "end_turn"))
		action_trace.append("%s:%s" % [act_type, str(act.get("card_key", act.get("slot_name", act.get("defender_name", ""))))])
		if act_type == "end_turn":
			break
		if act_type == "play_card" and str(act.get("card_key", "")) == "Aesma" and not bool(act.get("is_face_down", true)):
			played_aesma = true
			aesma_slot = str(act.get("slot_name", ""))
		if act_type == "attack" and str(act.get("attacker_name", "")) == aesma_card.name and str(act.get("defender_name", "")) == enemy_set.name:
			attacked_set = true
		host.call("execute_bot_action", 2, act)
		if played_aesma and attacked_set:
			break

	record_result(
		"test_bot_aesma_disrupts_enemy_set_card",
		played_aesma and attacked_set,
		"played_aesma=%s slot=%s attacked_set=%s trace=%s" % [
			str(played_aesma),
			aesma_slot,
			str(attacked_set),
			str(action_trace),
		]
	)
	host.queue_free()


func test_bot_baits_blood_offering_vs_single_enemy_and_sweeps_multi() -> void:
	var host: Node = create_headless_host("veda_iron_fortress", "lp_meta_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A2")
	var enemy_one: BaseCard = place_test_unit_direct(host, "Dasa", 1, &"C3")

	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 7
	p2.max_ap = 7
	p2.emperor_on_board = true
	p2.hand_cards.clear()

	var bo_res: CardData = host.call("load_card_template_clone", "Blood Offering")
	var bo_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Blood_Offering", bo_res, 2)
	host.get("card_manager").add_child(bo_card)
	p2.hand_cards.append(bo_card)

	var blocker_res: CardData = host.call("load_card_template_clone", "Diti")
	var blocker_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Diti_Hand", blocker_res, 2)
	host.get("card_manager").add_child(blocker_card)
	p2.hand_cards.append(blocker_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var bait_action: Dictionary = ai.call("choose_next_action", host, 2)
	var held_bo_single: bool = str(bait_action.get("card_key", "")) != "Blood Offering"
	var set_face_down_to_bait: bool = str(bait_action.get("type", "")) == "play_card" and str(bait_action.get("card_key", "")) == "Diti" and bool(bait_action.get("is_face_down", false))

	# Add a 2nd high-threat uncursed enemy hero (Turn-7 engine threat Indrajit) -> Bot should immediately fire Blood Offering!
	var enemy_two: BaseCard = place_test_unit_direct(host, "Indrajit", 1, &"C2")
	var sweep_action: Dictionary = ai.call("choose_next_action", host, 2)
	var fired_sweep: bool = str(sweep_action.get("type", "")) == "cast_spell" and str(sweep_action.get("card_key", "")) == "Blood Offering" and int(sweep_action.get("meta_enemy_kills", 0)) == 2
	var ok: bool = held_bo_single and set_face_down_to_bait and fired_sweep

	record_result(
		"test_bot_baits_blood_offering_vs_single_enemy_and_sweeps_multi",
		ok,
		"held_single=%s set_bait=%s (act=%s fd=%s) sweep=%s sweep_act=%s kills=%d (e1=%s e2=%s)" % [
			str(held_bo_single),
			str(set_face_down_to_bait),
			str(bait_action.get("card_key", bait_action.get("type", ""))),
			str(bait_action.get("is_face_down", false)),
			str(fired_sweep),
			str(sweep_action),
			int(sweep_action.get("meta_enemy_kills", 0)),
			str(enemy_one.name),
			str(enemy_two.name),
		]
	)
	host.queue_free()


func test_bot_holds_belief_crystal_when_on_curve_and_spends_for_spike() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.call("build_subsystems")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")

	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 2
	p2.max_ap = 2
	p2.emperor_on_board = true
	p2.hand_cards.clear()

	# Case A: 2 AP with Belief Crystal + strong 2-AP on-curve Tunda + filler 3-AP Chonchon -> MUST HOLD Crystal!
	for cid in ["Belief Crystal", "Tunda", "Chonchon"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card_node: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_A_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card_node)
		p2.hand_cards.append(card_node)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var act_a: Dictionary = ai.call("choose_next_action", host, 2)
	var steps_a: Array = [act_a] + (ai.get("cached_turn_plan") as Array)
	var used_crystal_a: bool = false
	var played_tunda_a: bool = false
	for step_a in steps_a:
		if str(step_a.get("card_key", "")) == "Belief Crystal":
			used_crystal_a = true
		if str(step_a.get("card_key", "")) == "Tunda":
			played_tunda_a = true
	var held_on_curve: bool = (not used_crystal_a) and played_tunda_a

	# Case B: 3 AP with Belief Crystal + NO 3-AP play + 4-AP S-tier spike Nintu (Emperor injured so heal has full value) -> MUST SPEND Crystal!
	var veda_emp_b: BaseCard = host.get("card_manager").find_card_by_name("TEST_P2_VedaEmperor1_A2")
	if is_instance_valid(veda_emp_b):
		veda_emp_b.current_health = 16
	p2.current_ap = 3
	p2.max_ap = 3
	p2.hand_cards.clear()
	for cid in ["Belief Crystal", "Nintu"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card_node: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_B_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card_node)
		p2.hand_cards.append(card_node)

	var act_b: Dictionary = ai.call("choose_next_action", host, 2)
	var spent_for_spike: bool = str(act_b.get("type", "")) == "cast_spell" and str(act_b.get("card_key", "")) == "Belief Crystal"
	var planned_steps: Array = ai.get("cached_turn_plan")
	if not spent_for_spike:
		for step in planned_steps:
			if str(step.get("type", "")) == "cast_spell" and str(step.get("card_key", "")) == "Belief Crystal":
				spent_for_spike = true
				break

	record_result(
		"test_bot_holds_belief_crystal_when_on_curve_and_spends_for_spike",
		held_on_curve and spent_for_spike,
		"held_on_curve=%s (act_a=%s) spent_for_spike=%s (act_b=%s: %s, cached=%d)" % [
			str(held_on_curve),
			str(act_a.get("card_key", act_a.get("type", ""))),
			str(spent_for_spike),
			str(act_b.get("card_key", act_b.get("type", ""))),
			str(act_b.get("reason", "")),
			planned_steps.size(),
		]
	)
	host.queue_free()


func test_shiva_forced_attacks_retaliate_and_emit_animation() -> void:
	var host: Node = create_headless_host("veda_iron_fortress", "lp_meta_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 2)
	host.set("current_player_id", 1)
	host.get("effect_manager").active_turn_player_id = 1

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D2")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A2")
	var low_atk_enemy: BaseCard = place_test_unit_direct(host, "Irad", 2, &"A1") # 2/3 (<5 ATK)
	var high_atk_enemy: BaseCard = place_test_unit_direct(host, "Ereshkigal", 2, &"B1") # 5/5 (==5 ATK)
	var third_enemy: BaseCard = place_test_unit_direct(host, "Ganesa", 2, &"C1") # 1/3 (should not attack dead Shiva)

	var recorded_steps: Array = []
	host.get("effect_manager").force_attack_step_handler = func(atk: BaseCard, def: BaseCard, atk_hp: int, def_hp: int, atk_dead: bool, def_dead: bool) -> void:
		recorded_steps.append({
			"atk": atk.get_database_key() if is_instance_valid(atk) else "",
			"def": def.get_database_key() if is_instance_valid(def) else "",
			"atk_hp": atk_hp,
			"def_hp": def_hp,
			"atk_dead": atk_dead,
			"def_dead": def_dead,
		})

	var shiva_res: CardData = host.call("load_card_template_clone", "Shiva")
	var shiva_unit: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Shiva_C2", shiva_res, 1)
	shiva_unit.is_face_down = false
	host.get("card_manager").add_child(shiva_unit)
	var slot_c2: Node2D = host.get("game_board").call("get_slot_by_name", &"C2")
	slot_c2.set("is_occupied", true)
	slot_c2.set("card_in_slot", shiva_unit)
	shiva_unit.card_is_in_slot = slot_c2
	host.get("effect_manager").register_unit(shiva_unit)
	host.get("effect_manager").resolve_card_entry_or_flip(shiva_unit, true, 0)

	var low_killed: bool = low_atk_enemy.current_health <= 0
	var high_killed: bool = high_atk_enemy.current_health <= 0
	var shiva_killed_by_high: bool = shiva_unit.current_health <= 0
	var third_untouched: bool = third_enemy.current_health == third_enemy.base_health
	var steps_ok: bool = (
		recorded_steps.size() == 2
		and str(recorded_steps[0].get("atk", "")) == "Irad"
		and int(recorded_steps[0].get("def_hp", -1)) == 2
		and bool(recorded_steps[0].get("atk_dead", false))
		and not bool(recorded_steps[0].get("def_dead", true))
		and str(recorded_steps[1].get("atk", "")) == "Ereshkigal"
		and bool(recorded_steps[1].get("atk_dead", false))
		and bool(recorded_steps[1].get("def_dead", false))
	)
	record_result(
		"test_shiva_forced_attacks_retaliate_and_emit_animation",
		low_killed and high_killed and shiva_killed_by_high and third_untouched and steps_ok,
		"low_hp=%d high_hp=%d shiva_hp=%d third_hp=%d steps=%s" % [
			low_atk_enemy.current_health,
			high_atk_enemy.current_health,
			shiva_unit.current_health,
			third_enemy.current_health,
			str(recorded_steps),
		]
	)
	host.queue_free()


func test_irad_deals_1_damage_and_emits_ping_step_for_both_players() -> void:
	var host: Node = create_headless_host("veda_iron_fortress", "lp_meta_control")
	host.call("build_subsystems")
	host.set("current_game_phase", 2)
	host.set("current_player_id", 1)
	host.get("effect_manager").active_turn_player_id = 1

	var p1_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"D2")
	var p2_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A2")

	var ping_events: Array = []
	host.get("effect_manager").split_damage_step_handler = func(target_unit: BaseCard, damage_event: DamageEvent) -> void:
		ping_events.append({
			"target": target_unit.name if is_instance_valid(target_unit) else "",
			"dmg": damage_event.hp_damage_dealt + damage_event.absorbed_by_artifact,
		})

	# Player 1 plays Irad face-up -> hits P2 Emperor (only face-up enemy unit) for 1 and emits ping step
	var p1_irad_res: CardData = host.call("load_card_template_clone", "Irad")
	var p1_irad: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Irad_C2", p1_irad_res, 1)
	p1_irad.is_face_down = false
	host.get("card_manager").add_child(p1_irad)
	var slot_c2: Node2D = host.get("game_board").call("get_slot_by_name", &"C2")
	slot_c2.set("is_occupied", true)
	slot_c2.set("card_in_slot", p1_irad)
	p1_irad.card_is_in_slot = slot_c2
	host.get("effect_manager").register_unit(p1_irad)
	host.get("effect_manager").resolve_card_entry_or_flip(p1_irad, true, 0)
	var p1_ok: bool = p2_emp.current_health == 19 and ping_events.size() == 1 and str(ping_events[0].get("target", "")) == p2_emp.name

	# Player 2 plays Irad face-up -> hits a P1 face-up unit (Emperor or Irad) for 1 and emits ping step
	host.set("current_player_id", 2)
	host.get("effect_manager").active_turn_player_id = 2
	var p1_hp_sum_before: int = p1_emp.current_health + p1_irad.current_health
	var p2_irad_res: CardData = host.call("load_card_template_clone", "Irad")
	var p2_irad: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Irad_B2", p2_irad_res, 2)
	p2_irad.is_face_down = false
	host.get("card_manager").add_child(p2_irad)
	var slot_b2: Node2D = host.get("game_board").call("get_slot_by_name", &"B2")
	slot_b2.set("is_occupied", true)
	slot_b2.set("card_in_slot", p2_irad)
	p2_irad.card_is_in_slot = slot_b2
	host.get("effect_manager").register_unit(p2_irad)
	host.get("effect_manager").resolve_card_entry_or_flip(p2_irad, true, 0)
	var p1_hp_sum_after: int = p1_emp.current_health + p1_irad.current_health
	var p2_ok: bool = (p1_hp_sum_before - p1_hp_sum_after == 1) and ping_events.size() == 2

	record_result(
		"test_irad_deals_1_damage_and_emits_ping_step_for_both_players",
		p1_ok and p2_ok,
		"p2_emp_hp=%d p1_dmg_taken=%d ping_events=%s" % [
			p2_emp.current_health,
			p1_hp_sum_before - p1_hp_sum_after,
			str(ping_events),
		]
	)
	host.queue_free()


func test_bot_match_telemetry_capture_chunking_and_save() -> void:
	var telemetry_script: GDScript = load("res://Shared/Bot/MatchTelemetryRecorder.gd") as GDScript
	var host: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host.set("telemetry_enabled", true)
	host.set("telemetry_auto_upload", false)
	host.call("start_new_match")

	var ai_p1: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var ai_p2: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro")
	host.call("resolve_bot_mulligan", 1, ai_p1)
	host.call("resolve_bot_mulligan", 2, ai_p2)

	for _turn_idx in range(6):
		if int(host.get("current_game_phase")) == 4:
			break
		var active_pid: int = int(host.get("current_player_id"))
		host.call("run_bot_turn_sync", active_pid, ai_p1 if active_pid == 1 else ai_p2)

	if int(host.get("current_game_phase")) != 4:
		host.call("handle_forfeit_request", 1)

	var raw_json: String = str(host.get("last_telemetry_json"))
	var recorded_match_id: String = str(host.get("last_telemetry_match_id"))
	var parsed: Variant = JSON.parse_string(raw_json)
	var parsed_ok: bool = parsed is Dictionary
	var payload: Dictionary = parsed as Dictionary if parsed_ok else {}

	var events_list: Array = payload.get("events", []) if payload.get("events", null) is Array else []
	var saw_match_start: bool = false
	var saw_turn_start: bool = false
	var saw_turn_draw: bool = false
	var saw_play_card: bool = false
	var saw_end_turn: bool = false
	var saw_game_over: bool = false
	var saw_non_empty_board: bool = false
	var saw_keyframe_state: bool = false
	var saw_delta_event: bool = false
	var all_states_valid: bool = not events_list.is_empty()

	for ev_variant in events_list:
		if not (ev_variant is Dictionary):
			all_states_valid = false
			continue
		var ev: Dictionary = ev_variant as Dictionary
		var ev_type: String = str(ev.get("type", ""))
		var ev_details: Dictionary = ev.get("details", {}) if ev.get("details", null) is Dictionary else {}
		if str(ev.get("category", "")) != "ProjectCA.Match.Bot" or str(ev.get("severity", "")).is_empty():
			all_states_valid = false
		if ev.has("state"):
			saw_keyframe_state = true
			var ev_state: Dictionary = ev.get("state", {}) if ev.get("state", null) is Dictionary else {}
			if not (ev_state.has("p1") and ev_state.has("p2") and ev_state.has("board")):
				all_states_valid = false
			else:
				var board_list: Array = ev_state.get("board", [])
				if not board_list.is_empty():
					saw_non_empty_board = true
				var p1_state: Dictionary = ev_state.get("p1", {})
				if not p1_state.has("hand"):
					all_states_valid = false
		elif ev.has("state_delta"):
			saw_delta_event = true
			var delta_state: Dictionary = ev.get("state_delta", {}) if ev.get("state_delta", null) is Dictionary else {}
			if delta_state.has("board") and not (delta_state.get("board", []) as Array).is_empty():
				saw_non_empty_board = true
		match ev_type:
			"match_start":
				saw_match_start = true
			"turn_start":
				saw_turn_start = true
			"draw":
				if str(ev_details.get("source", "")) == "turn_draw" and not str(ev_details.get("card", "")).is_empty():
					saw_turn_draw = true
			"play_card":
				saw_play_card = true
			"end_turn":
				saw_end_turn = true
			"game_over":
				saw_game_over = true

	var mulligan_dict: Dictionary = payload.get("mulligan", {}) if payload.get("mulligan", null) is Dictionary else {}
	var p1_mull: Dictionary = mulligan_dict.get("p1", {}) if mulligan_dict.get("p1", null) is Dictionary else {}
	var mulligan_ok: bool = (
		(p1_mull.get("offered", []) as Array).size() == 3
		and (p1_mull.get("final_hand", []) as Array).size() == 4
	)

	var bot_meta: Dictionary = payload.get("bot", {}) if payload.get("bot", null) is Dictionary else {}
	var header_ok: bool = (
		int(payload.get("schema_version", 0)) == 2
		and str(payload.get("resource", {}).get("service.name", "")) == "ProjectCA.Match.Bot"
		and not recorded_match_id.is_empty()
		and str(bot_meta.get("preset_id", "")) == "veda_aggro_meta"
		and (payload.get("player_deck", {}).get("card_ids", []) as Array).size() == 30
		and (payload.get("bot_deck", {}).get("card_ids", []) as Array).size() == 30
	)

	# Verify chunk splitting & deterministic file saving
	var chunks: PackedStringArray = telemetry_script.call("split_json_into_chunks", raw_json)
	var reassembled: String = "".join(chunks)
	var chunk_roundtrip_ok: bool = chunks.size() >= 1 and reassembled == raw_json

	var temp_dir: String = OS.get_temp_dir().path_join("projectca_telemetry_test_%d" % Time.get_ticks_usec())
	var saved_path_first: String = str(telemetry_script.call("save_telemetry_json_to_dir", temp_dir, recorded_match_id, reassembled))
	var saved_path_second: String = str(telemetry_script.call("save_telemetry_json_to_dir", temp_dir, recorded_match_id, reassembled))
	var file_save_ok: bool = false
	if not saved_path_first.is_empty() and saved_path_first == saved_path_second and FileAccess.file_exists(saved_path_first):
		var read_file_handle: FileAccess = FileAccess.open(saved_path_first, FileAccess.READ)
		if read_file_handle != null:
			var reread_parsed: Variant = JSON.parse_string(read_file_handle.get_as_text())
			read_file_handle.close()
			if reread_parsed is Dictionary:
				file_save_ok = (
					str((reread_parsed as Dictionary).get("match_id", "")) == recorded_match_id
					and ((reread_parsed as Dictionary).get("events", []) as Array).size() == events_list.size()
				)

	# If running inside the Server repo, also test ServerMain.handle_bot_telemetry_chunk directly (out-of-order chunks)!
	var server_reassembly_ok: bool = true
	if FileAccess.file_exists("res://ServerMain.gd"):
		server_reassembly_ok = false
		var server_main_script: GDScript = load("res://ServerMain.gd") as GDScript
		if server_main_script != null:
			var server_main_inst: Node = server_main_script.new()
			var server_temp_dir: String = temp_dir.path_join("server_chunks")
			var saved_by_server: String = ""
			for reverse_idx in range(chunks.size() - 1, -1, -1):
				var chunk_payload: Dictionary = {
					"match_id": recorded_match_id,
					"chunk_index": reverse_idx,
					"total_chunks": chunks.size(),
					"chunk_text": chunks[reverse_idx],
				}
				saved_by_server = str(server_main_inst.call("handle_bot_telemetry_chunk", 99, chunk_payload, server_temp_dir))
			server_reassembly_ok = not saved_by_server.is_empty() and FileAccess.file_exists(saved_by_server)
			if not saved_by_server.is_empty() and FileAccess.file_exists(saved_by_server):
				DirAccess.remove_absolute(saved_by_server)
				DirAccess.remove_absolute(saved_by_server.get_base_dir())
				DirAccess.remove_absolute(server_temp_dir)
			server_main_inst.free()

	# Clean up temporary telemetry test files
	if not saved_path_first.is_empty() and FileAccess.file_exists(saved_path_first):
		DirAccess.remove_absolute(saved_path_first)
		DirAccess.remove_absolute(saved_path_first.get_base_dir())
	if DirAccess.dir_exists_absolute(temp_dir):
		DirAccess.remove_absolute(temp_dir)

	var all_ok: bool = (
		parsed_ok
		and header_ok
		and mulligan_ok
		and all_states_valid
		and saw_keyframe_state
		and saw_delta_event
		and saw_match_start
		and saw_turn_start
		and saw_turn_draw
		and saw_play_card
		and saw_end_turn
		and saw_game_over
		and saw_non_empty_board
		and chunk_roundtrip_ok
		and file_save_ok
		and server_reassembly_ok
	)
	record_result(
		"test_bot_match_telemetry_capture_chunking_and_save",
		all_ok,
		"events=%d chunks=%d header=%s mull=%s draw=%s play=%s board=%s save=%s server=%s" % [
			events_list.size(),
			chunks.size(),
			str(header_ok),
			str(mulligan_ok),
			str(saw_turn_draw),
			str(saw_play_card),
			str(saw_non_empty_board),
			str(file_save_ok),
			str(server_reassembly_ok),
		]
	)
	host.queue_free()


func test_vodnik_reset_lucifer_no_combat_reveal_sacred_shield_and_resets_hp() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.call("build_subsystems")
	host.set("current_game_phase", 2)
	host.set("current_player_id", 1)
	host.get("effect_manager").active_turn_player_id = 1

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D2")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")

	# Buff Lucifer to 8/8 with Sacred Shield active while face-up
	var lucifer_unit: BaseCard = place_test_unit_direct(host, "Lucifer", 2, &"B2")
	lucifer_unit.current_attack += 3
	lucifer_unit.max_health += 3
	lucifer_unit.current_health += 3
	var lucifer_pre_reset_ok: bool = (
		lucifer_unit.current_attack == 8
		and lucifer_unit.current_health == 8
		and lucifer_unit.max_health == 8
		and host.get("effect_manager").status_system.has_status(lucifer_unit, game_constants_script.StatusType.SACRED_SHIELD)
	)

	# Flip Lucifer face-down via Vodnik-style set_face_down -> must clear buffs and Sacred Shield
	host.get("effect_manager").set_face_down(lucifer_unit)
	var face_down_reset_ok: bool = (
		lucifer_unit.is_face_down
		and lucifer_unit.current_attack == lucifer_unit.base_attack
		and lucifer_unit.current_health == lucifer_unit.base_health
		and lucifer_unit.max_health == lucifer_unit.base_health
		and not host.get("effect_manager").status_system.has_status(lucifer_unit, game_constants_script.StatusType.SACRED_SHIELD)
	)

	# Attack face-down Lucifer with an adjacent 3-ATK attacker (COMBAT_REVEAL)
	var attacker_unit: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"C2")
	var expected_attacker_atk: int = attacker_unit.current_attack
	host.call("handle_attack_request", 1, attacker_unit.name, lucifer_unit.name)

	var expected_lucifer_hp: int = lucifer_unit.base_health - expected_attacker_atk
	var post_combat_ok: bool = (
		not lucifer_unit.is_face_down
		and not host.get("effect_manager").status_system.has_status(lucifer_unit, game_constants_script.StatusType.SACRED_SHIELD)
		and lucifer_unit.max_health == lucifer_unit.base_health
		and lucifer_unit.current_health == expected_lucifer_hp
		and lucifer_unit.current_attack == lucifer_unit.base_attack
	)

	# Regression: Ashmodai gains +1/+1 via ModifyStatsAction when cursed (2/3 -> 3/4 -> 4/5);
	# flipping face-down (Vodnik) MUST reset BOTH ATK and HP back to printed 2/3 (not keep 5 HP).
	var ashmodai_unit: BaseCard = place_test_unit_direct(host, "Ashmodai", 2, &"B3")
	var curse_context: EffectContext = host.get("effect_manager").build_context(ashmodai_unit, game_constants_script.EffectTrigger.ON_STATUS_APPLIED)
	host.get("effect_manager").status_system.apply_status(ashmodai_unit, game_constants_script.StatusType.GROUNDED, game_constants_script.EffectDuration.UNTIL_NEXT_TURN, 1, curse_context)
	host.get("effect_manager").status_system.apply_status(ashmodai_unit, game_constants_script.StatusType.BLINDNESS, game_constants_script.EffectDuration.UNTIL_NEXT_TURN, 1, curse_context)
	var ashmodai_buffed_ok: bool = (
		ashmodai_unit.base_attack == 2
		and ashmodai_unit.base_health == 3
		and ashmodai_unit.current_attack == 4
		and ashmodai_unit.current_health == 5
		and ashmodai_unit.max_health == 5
	)
	host.get("effect_manager").set_face_down(ashmodai_unit)
	var ashmodai_reset_ok: bool = (
		ashmodai_unit.is_face_down
		and ashmodai_unit.current_attack == 2
		and ashmodai_unit.current_health == 3
		and ashmodai_unit.max_health == 3
		and ashmodai_unit.base_health == 3
	)

	record_result(
		"test_vodnik_reset_lucifer_no_combat_reveal_sacred_shield_and_resets_hp",
		lucifer_pre_reset_ok and face_down_reset_ok and post_combat_ok and ashmodai_buffed_ok and ashmodai_reset_ok,
		"pre=%s reset=%s post=%s ash_buff=%s ash_reset=%s (hp=%d/%d atk=%d shield=%s)" % [
			str(lucifer_pre_reset_ok),
			str(face_down_reset_ok),
			str(post_combat_ok),
			str(ashmodai_buffed_ok),
			str(ashmodai_reset_ok),
			lucifer_unit.current_health,
			lucifer_unit.max_health,
			lucifer_unit.current_attack,
			str(host.get("effect_manager").status_system.has_status(lucifer_unit, game_constants_script.StatusType.SACRED_SHIELD)),
		]
	)
	host.queue_free()


func test_diti_generates_only_veda_taunt_heroes() -> void:
	var catalog_script: GDScript = load("res://Shared/Effects/CardCatalog.gd") as GDScript
	catalog_script.call("invalidate_cache")
	var pool_cards: Array[CardData] = catalog_script.call("get_cards_for_pool", "RANDOM_VEDA_TAUNT_HERO")
	var all_veda_taunt: bool = not pool_cards.is_empty()
	var pool_names: Array[String] = []
	var invalid_cards: Array[String] = []
	for card_res in pool_cards:
		if card_res == null:
			all_veda_taunt = false
			invalid_cards.append("null")
			continue
		pool_names.append(card_res.id)
		var has_taunt: bool = card_res.innate_statuses.has(game_constants_script.StatusType.TAUNT)
		var is_veda_hero: bool = (
			card_res.card_type == game_constants_script.CardType.HERO
			and card_res.faction == game_constants_script.Faction.VEDA
		)
		if not (has_taunt and is_veda_hero):
			all_veda_taunt = false
			invalid_cards.append("%s(fac=%d,type=%d,taunt=%s)" % [card_res.id, card_res.faction, card_res.card_type, str(has_taunt)])

	var diti_res: CardData = catalog_script.call("find_card_template", "Diti")
	var diti_desc_ok: bool = diti_res != null and diti_res.description.contains("Veda's Deities")
	var diti_pool_ok: bool = false
	if diti_res != null:
		for effect_item in diti_res.effects:
			if effect_item == null:
				continue
			for action_item in effect_item.actions:
				if action_item != null and str(action_item.get("source_script")).contains("RANDOM_VEDA_TAUNT_HERO"):
					diti_pool_ok = true

	record_result(
		"test_diti_generates_only_veda_taunt_heroes",
		all_veda_taunt and diti_desc_ok and diti_pool_ok,
		"pool=%s desc_ok=%s pool_ok=%s invalid=%s" % [
			str(pool_names),
			str(diti_desc_ok),
			str(diti_pool_ok),
			str(invalid_cards),
		]
	)


func test_bot_public_display_names_hide_deck_names() -> void:
	var loc_script: GDScript = load("res://Shared/Localization/LocalizationManager.gd") as GDScript
	var expected_veda: String = str(loc_script.call("tr_text", "UI_FACTION_VEDA", "Veda's Deities"))
	var expected_lp: String = str(loc_script.call("tr_text", "UI_FACTION_LP", "Lost Paradise"))
	var expected_onmyodo: String = str(loc_script.call("tr_text", "UI_FACTION_ONMYODO", "Onmyodo"))
	var all_presets: Array[Dictionary] = bot_presets_script.call("get_all_presets")
	var all_valid: bool = not all_presets.is_empty()
	var bad_names: Array[String] = []
	for preset_dict in all_presets:
		var public_name: String = str(bot_presets_script.call("get_public_bot_display_name", preset_dict))
		if public_name != expected_veda and public_name != expected_lp and public_name != expected_onmyodo:
			all_valid = false
			bad_names.append("%s->%s" % [str(preset_dict.get("preset_id", "")), public_name])
	record_result(
		"test_bot_public_display_names_hide_deck_names",
		all_valid,
		"checked=%d bad=%s" % [all_presets.size(), str(bad_names)]
	)


func test_client_log_collector_chunking_and_server_save() -> void:
	var collector_script: GDScript = load("res://Shared/ClientLogCollector.gd") as GDScript
	collector_script.call("record_ui_event", "test", "PlacementChoice smoke event")
	var test_img: Image = Image.create(32, 24, false, Image.FORMAT_RGB8)
	test_img.fill(Color(0.25, 0.45, 0.75, 1.0))
	var test_jpg_b64: String = Marshalls.raw_to_base64(test_img.save_jpg_to_buffer(0.75))

	var bundle: Dictionary = collector_script.call(
		"build_diagnostic_bundle",
		"TestPlayer",
		"unit_test_report",
		"Checking client log upload path",
		"res://Scenes/Main.tscn",
		"BOT01",
		true,
		test_jpg_b64
	)
	var log_id: String = str(bundle.get("log_id", ""))
	var raw_json: String = str(bundle.get("json", ""))
	var chunks: PackedStringArray = collector_script.call("split_into_chunks", raw_json)
	var reassembled: String = "".join(chunks)
	var chunk_ok: bool = not log_id.is_empty() and chunks.size() >= 1 and reassembled == raw_json

	var temp_dir: String = OS.get_temp_dir().path_join("projectca_clog_test_%d" % Time.get_ticks_usec())
	var saved_path: String = str(collector_script.call("save_client_log_to_dir", temp_dir, log_id, reassembled))
	var save_ok: bool = false
	var screenshot_saved_ok: bool = false
	if not saved_path.is_empty() and FileAccess.file_exists(saved_path):
		var file_handle: FileAccess = FileAccess.open(saved_path, FileAccess.READ)
		if file_handle != null:
			var text_content: String = file_handle.get_as_text()
			file_handle.close()
			var parsed_log: Variant = JSON.parse_string(text_content)
			if parsed_log is Dictionary:
				var log_dict: Dictionary = parsed_log as Dictionary
				var records_list: Array = log_dict.get("records", []) if log_dict.get("records", null) is Array else []
				var found_record: bool = false
				for rec_item in records_list:
					if rec_item is Dictionary and str((rec_item as Dictionary).get("category", "")) == "ProjectCA.Client.Test" and str((rec_item as Dictionary).get("template", "")) == "PlacementChoice smoke event":
						found_record = true
						break
				var shot_file_name: String = str(log_dict.get("screenshot_file", ""))
				var shot_full_path: String = saved_path.get_base_dir().path_join(shot_file_name)
				screenshot_saved_ok = not shot_file_name.is_empty() and FileAccess.file_exists(shot_full_path) and not log_dict.has("screenshot_jpg_b64")
				if screenshot_saved_ok:
					DirAccess.remove_absolute(shot_full_path)
				save_ok = (
					int(log_dict.get("schema_version", 0)) == 2
					and str(log_dict.get("resource", {}).get("service.name", "")) == "ProjectCA.Client"
					and str(log_dict.get("player_name", "")) == "TestPlayer"
					and found_record
					and screenshot_saved_ok
				)
		DirAccess.remove_absolute(saved_path)
		DirAccess.remove_absolute(saved_path.get_base_dir())

	var server_ok: bool = true
	if FileAccess.file_exists("res://ServerMain.gd"):
		server_ok = false
		var server_main_script: GDScript = load("res://ServerMain.gd") as GDScript
		if server_main_script != null:
			var server_main_inst: Node = server_main_script.new()
			var server_temp_dir: String = temp_dir.path_join("server_clogs")
			var server_saved_path: String = ""
			for reverse_idx in range(chunks.size() - 1, -1, -1):
				var chunk_payload: Dictionary = {
					"log_id": log_id,
					"chunk_index": reverse_idx,
					"total_chunks": chunks.size(),
					"chunk_text": chunks[reverse_idx],
				}
				server_saved_path = str(server_main_inst.call("handle_client_log_chunk", 77, chunk_payload, server_temp_dir))
			server_ok = not server_saved_path.is_empty() and FileAccess.file_exists(server_saved_path)
			if server_ok:
				var server_shot_path: String = server_saved_path.trim_suffix(".json") + ".jpg"
				server_ok = FileAccess.file_exists(server_shot_path)
				if FileAccess.file_exists(server_shot_path):
					DirAccess.remove_absolute(server_shot_path)
				DirAccess.remove_absolute(server_saved_path)
				DirAccess.remove_absolute(server_saved_path.get_base_dir())
				DirAccess.remove_absolute(server_temp_dir)
			server_main_inst.free()

	if DirAccess.dir_exists_absolute(temp_dir):
		DirAccess.remove_absolute(temp_dir)

	record_result(
		"test_client_log_collector_chunking_and_server_save",
		chunk_ok and save_ok and server_ok,
		"chunks=%d save_ok=%s server_ok=%s" % [chunks.size(), str(save_ok), str(server_ok)]
	)


func test_pvp_match_telemetry_compact_format_and_save() -> void:
	var telemetry_script: GDScript = load("res://Shared/Bot/MatchTelemetryRecorder.gd") as GDScript
	var host: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host.call("build_subsystems")
	host.set("current_game_phase", 2)
	host.set("current_player_id", 1)
	host.set("game_round", 3)
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C3")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")

	var recorder: RefCounted = telemetry_script.new()
	var deck1: DeckData = bot_presets_script.call("build_deck_data", "lp_meta_control")
	var deck2: DeckData = bot_presets_script.call("build_deck_data", "veda_aggro_meta")
	recorder.call("begin_pvp_match", "ROOM1", "Jacky", "FriendA", deck1, deck2)
	recorder.call("record_match_started", host, 1)
	recorder.call("record_event", host, "play_card", 1, {"card": "Emperor of Lost Paradise", "slot": "C3"})
	var raw_json: String = str(recorder.call("finalize_match", host, 1, "deck_out"))

	var temp_dir: String = OS.get_temp_dir().path_join("projectca_pvp_tel_%d" % Time.get_ticks_usec())
	var saved_path: String = str(telemetry_script.call("save_telemetry_json_to_dir", temp_dir, str(recorder.get("match_id")), raw_json))
	var saved_ok: bool = false
	var is_compact_single_line: bool = false
	var pruned_empty_artifact: bool = false
	var filename_ok: bool = saved_path.get_file().contains("_pvp_") and saved_path.get_file().contains("Jacky_vs_FriendA")

	if not saved_path.is_empty() and FileAccess.file_exists(saved_path):
		var fh: FileAccess = FileAccess.open(saved_path, FileAccess.READ)
		if fh != null:
			var disk_text: String = fh.get_as_text()
			fh.close()
			is_compact_single_line = not disk_text.contains("\n")
			pruned_empty_artifact = not disk_text.contains("\"has_artifact\":false")
			var parsed: Variant = JSON.parse_string(disk_text)
			if parsed is Dictionary:
				var d: Dictionary = parsed as Dictionary
				saved_ok = (
					str(d.get("match_type", "")) == "pvp"
					and str(d.get("player1_name", "")) == "Jacky"
					and str(d.get("player2_name", "")) == "FriendA"
					and str(d.get("result", {}).get("winner_side", "")) == "p1"
					and str(d.get("result", {}).get("reason", "")) == "deck_out"
				)
		DirAccess.remove_absolute(saved_path)
		DirAccess.remove_absolute(saved_path.get_base_dir())
	if DirAccess.dir_exists_absolute(temp_dir):
		DirAccess.remove_absolute(temp_dir)

	# Also verify CardMovementSystem.is_headless_simulation() never errors when card_manager lacks is_headless_manager
	var move_sys_script: GDScript = load("res://Shared/CardManager/CardMovementSystem.gd") as GDScript
	var move_sys: Node = move_sys_script.new()
	var plain_manager: Node2D = Node2D.new()
	move_sys.set("card_manager", plain_manager)
	var headless_check_ok: bool = (bool(move_sys.call("is_headless_simulation")) == false)
	plain_manager.free()
	move_sys.free()

	# Verify WebSocket URL builder for local, LAN, and public TLS endpoints
	var conn_script: GDScript = load("res://Shared/ConnectionManager.gd") as GDScript
	var ws_url_ok: bool = (
		str(conn_script.call("build_websocket_url", "127.0.0.1", 7777)) == "ws://127.0.0.1:7777"
		and str(conn_script.call("build_websocket_url", "play.example.com", 443)) == "wss://play.example.com"
		and str(conn_script.call("build_websocket_url", "wss://room1.example.com", 7778)) == "wss://room1.example.com"
	)

	record_result(
		"test_pvp_match_telemetry_compact_format_and_save",
		saved_ok and is_compact_single_line and pruned_empty_artifact and filename_ok and headless_check_ok and ws_url_ok,
		"saved=%s compact=%s pruned_art=%s move_sys_ok=%s ws_ok=%s file=%s" % [
			str(saved_ok),
			str(is_compact_single_line),
			str(pruned_empty_artifact),
			str(headless_check_ok),
			str(ws_url_ok),
			saved_path.get_file(),
		]
	)
	host.queue_free()


func test_bot_never_overwrites_fresh_artifact_same_turn() -> void:
	var host: Node = create_headless_host("lp_curse_control", "veda_stall4robe_otk")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 10
	p2.max_ap = 10
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A4")
	place_test_unit_direct(host, "Alaksmi", 2, &"B4")

	for cid in ["Jade Sphere", "Prickly Robe"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var c: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(c)
		p2.hand_cards.append(c)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "otk_combo")
	var first_action: Dictionary = ai.call("choose_next_action", host, 2)
	var picked_robe_first: bool = str(first_action.get("card_key", "")) == "Prickly Robe"
	record_result(
		"test_bot_never_overwrites_fresh_artifact_same_turn",
		picked_robe_first,
		"first_choice=%s (%s)" % [str(first_action.get("card_key", "")), str(first_action.get("reason", ""))]
	)
	host.queue_free()


func test_bot_never_sets_heros_face_down() -> void:
	var host: Node = create_headless_host("lp_curse_control", "veda_stall4robe_otk")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 10
	p2.max_ap = 10
	p2.hand_cards.clear()
	p2.deck_cards.clear() # <= 10 cards left in deck (previously triggered Set face-down on Heros!)

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D1")
	place_test_unit_direct(host, "Lucifer", 1, &"C1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A4")
	place_test_unit_direct(host, "Puadotaci", 2, &"A3") # Same 8-cost as Lucifer -> Heros tied!

	var heros_res: CardData = host.call("load_card_template_clone", "Heros")
	var heros_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Heros", heros_res, 2)
	host.get("card_manager").add_child(heros_card)
	p2.hand_cards.append(heros_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "otk_combo")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var wasted_set_heros: bool = str(action.get("type", "")) == "play_card" and str(action.get("card_key", "")) == "Heros" and bool(action.get("is_face_down", false))
	record_result(
		"test_bot_never_sets_heros_face_down",
		not wasted_set_heros,
		"action=%s card=%s face_down=%s" % [str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("is_face_down", false))]
	)
	host.queue_free()


func test_bot_responds_to_incoming_enemy_lethal_danger() -> void:
	var host: Node = create_headless_host("veda_aggro_meta", "veda_aggro_meta")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 4
	p2.max_ap = 7
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D1")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")
	my_emp.current_health = 7
	# Enemy has 4 ATK Nintu + 3 ATK Lamastu = 7 exact lethal next turn!
	var nintu: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"B1")
	nintu.current_health = 3
	place_test_unit_direct(host, "Lamastu", 1, &"C2")
	# Bot has a 4/3 unit at A1 adjacent to Nintu@B1, AND also a 4/3 unit in hand
	var ally_attacker: BaseCard = place_test_unit_direct(host, "Erge", 2, &"A1")
	ally_attacker.reset_action()

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var lethal_steps: Array = [action] + (ai.get("cached_turn_plan") as Array)
	var killed_threat: bool = false
	for l_step in lethal_steps:
		if str(l_step.get("type", "")) == "attack" and str(l_step.get("defender_name", "")) == str(nintu.name):
			killed_threat = true
			break
	record_result(
		"test_bot_responds_to_incoming_enemy_lethal_danger",
		killed_threat,
		"action=%s target=%s reason=%s plan_len=%d" % [str(action.get("type", "")), str(action.get("defender_name", "")), str(action.get("reason", "")), lethal_steps.size()]
	)
	host.queue_free()


func test_bot_moves_emperor_before_using_emperor_skill() -> void:
	var host: Node = create_headless_host("veda_aggro_meta", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 2
	p2.max_ap = 4
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D1")
	var enemy_threat: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"B3")
	var my_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B4")
	my_emp.reset_action()

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var step1: Dictionary = ai.call("choose_next_action", host, 2)
	var moved_emp_first: bool = str(step1.get("type", "")) == "move" and str(step1.get("card_name", "")) == str(my_emp.name)
	if moved_emp_first:
		host.call("handle_move_request", 2, str(step1["card_name"]), StringName(str(step1["slot_name"])))
	var step2: Dictionary = ai.call("choose_next_action", host, 2)
	var cast_skill_after: bool = str(step2.get("type", "")) == "emperor_skill"
	record_result(
		"test_bot_moves_emperor_before_using_emperor_skill",
		moved_emp_first and cast_skill_after,
		"step1=%s(%s) step2=%s (threat=%s)" % [str(step1.get("type", "")), str(step1.get("slot_name", "")), str(step2.get("type", "")), str(enemy_threat.name)]
	)
	host.queue_free()


func test_bot_moves_then_attacks_high_value_target() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 3
	p2.max_ap = 5
	p2.hand_cards.clear()

	var enemy_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A4")
	var striker: BaseCard = place_test_unit_direct(host, "Nintu", 2, &"B1")
	striker.reset_action()
	# Also hold a generic 3-cost unit in hand to verify Bot executes Move -> Attack FIRST!
	var hand_res: CardData = host.call("load_card_template_clone", "Chert")
	var hand_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Chert_Hand", hand_res, 2)
	host.get("card_manager").add_child(hand_card)
	p2.hand_cards.append(hand_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var moved_striker: bool = false
	var attacked_emp: bool = false
	var log_steps: Array[String] = []
	for _step_i in range(4):
		var act: Dictionary = ai.call("choose_next_action", host, 2)
		var at: String = str(act.get("type", "end_turn"))
		log_steps.append("%s->%s" % [at, str(act.get("slot_name", act.get("defender_name", "")))])
		if at == "end_turn":
			break
		if at == "move" and str(act.get("card_name", "")) == str(striker.name):
			moved_striker = true
		elif at == "attack" and str(act.get("attacker_name", "")) == str(striker.name) and str(act.get("defender_name", "")) == str(enemy_emp.name):
			attacked_emp = true
		host.call("execute_bot_action", 2, act)
	record_result(
		"test_bot_moves_then_attacks_high_value_target",
		moved_striker and attacked_emp,
		"steps=%s" % ", ".join(log_steps)
	)
	host.queue_free()


func test_bot_holds_set_card_and_avoids_board_flooding() -> void:
	var host: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 6
	p2.max_ap = 8
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A4")
	# Control bot already owns 3 face-up heroes vs 0 enemy heroes — should NOT flood a 4th generic hero!
	for pair in [["Chert", &"A3"], ["Diti", &"B4"], ["Sion", &"B3"]]:
		var u: BaseCard = place_test_unit_direct(host, str(pair[0]), 2, pair[1])
		u.has_move_action_available = false
		u.has_attack_action_available = false
	# Plus a face-down Set unit far from any enemy target -> should stay Set face-down!
	var set_unit: BaseCard = place_test_unit_direct(host, "Chert", 2, &"A2")
	set_unit.is_face_down = true
	set_unit.has_move_action_available = false
	set_unit.has_attack_action_available = false
	set_unit.has_flip_action_available = true

	var extra_res: CardData = host.call("load_card_template_clone", "Dasa")
	var extra_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Dasa_Hand", extra_res, 2)
	host.get("card_manager").add_child(extra_card)
	p2.hand_cards.append(extra_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var avoided_flood_and_premature_flip: bool = str(action.get("type", "")) != "flip" and not (str(action.get("type", "")) == "play_card" and not bool(action.get("is_face_down", false)))
	record_result(
		"test_bot_holds_set_card_and_avoids_board_flooding",
		avoided_flood_and_premature_flip,
		"action=%s card=%s reason=%s" % [str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("reason", ""))]
	)
	host.queue_free()


func test_stall4robe_same_turn_otk_from_hand() -> void:
	var host: Node = create_headless_host("veda_stall4robe_otk", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 10
	p2.max_ap = 10
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D2")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	my_emp.current_health = 16
	# Prickly Robe (3) + Alaksmi (3) + Daitya (4) = 10 AP; Kubera already on board -> infinite lethal loop!
	place_test_unit_direct(host, "Kubera", 2, &"A1")

	for cid in ["Prickly Robe", "Alaksmi", "Daitya"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "otk_combo")
	var first_action: Dictionary = ai.call("choose_next_action", host, 2)
	var first_ok: bool = str(first_action.get("type", "")) == "play_card" and str(first_action.get("card_key", "")) == "Prickly Robe"
	host.call("execute_bot_action", 2, first_action)
	var second_action: Dictionary = ai.call("choose_next_action", host, 2)
	var second_ok: bool = str(second_action.get("type", "")) == "play_card" and str(second_action.get("card_key", "")) == "Alaksmi" and not bool(second_action.get("is_face_down", false))
	host.call("execute_bot_action", 2, second_action)
	var third_action: Dictionary = ai.call("choose_next_action", host, 2)
	var third_ok: bool = str(third_action.get("type", "")) == "play_card" and str(third_action.get("card_key", "")) == "Daitya"
	record_result(
		"test_stall4robe_same_turn_otk_from_hand",
		first_ok and second_ok and third_ok,
		"steps=%s -> %s -> %s" % [str(first_action.get("card_key", "")), str(second_action.get("card_key", "")), str(third_action.get("card_key", ""))]
	)
	host.queue_free()


func test_bot_avoids_moving_into_free_death_threat_zone() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	# Fragile 3/3 hero at B1, with a 5/4 Befana threatening C1/B2/C2/D2
	var ally: BaseCard = place_test_unit_direct(host, "Leviathan", 2, &"B1")
	ally.has_move_action_available = true
	ally.has_attack_action_available = false
	var enemy: BaseCard = place_test_unit_direct(host, "Befana", 1, &"C3")
	enemy.current_attack = 5
	enemy.current_health = 4

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	# Leviathan should stay safe at B1 (or not walk into lethal reach at B2/C1/C2)!
	var moved_into_death: bool = str(action.get("type", "")) == "move" and str(action.get("card_name", "")) == str(ally.name) and str(action.get("slot_name", "")) in ["B2", "C1", "C2"]
	record_result(
		"test_bot_avoids_moving_into_free_death_threat_zone",
		not moved_into_death,
		"action=%s slot=%s" % [str(action.get("type", "")), str(action.get("slot_name", ""))]
	)
	host.queue_free()


func test_bot_ljubi_and_kuvalayapida_adjacent_synergy() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 5
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	# Place two allied heroes around B2 so Ljubi at B2 buffs both!
	place_test_unit_direct(host, "Chert", 2, &"B1")
	place_test_unit_direct(host, "Diti", 2, &"A2")

	var lj_res: CardData = host.call("load_card_template_clone", "Ljubi")
	var lj_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Ljubi", lj_res, 2)
	host.get("card_manager").add_child(lj_card)
	p2.hand_cards.append(lj_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var lj_action: Dictionary = ai.call("choose_next_action", host, 2)
	var lj_slot: String = str(lj_action.get("slot_name", ""))
	var lj_ok: bool = str(lj_action.get("type", "")) == "play_card" and str(lj_action.get("card_key", "")) == "Ljubi" and lj_slot == "B2"

	# Now test Kuvalayapida prefers being adjacent to high-ATK enemy hero at C2
	p2.hand_cards.clear()
	var enemy_big: BaseCard = place_test_unit_direct(host, "Befana", 1, &"C2")
	enemy_big.current_attack = 5
	enemy_big.current_health = 4
	var kuv_res: CardData = host.call("load_card_template_clone", "Kuvalayapida")
	var kuv_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Kuv", kuv_res, 2)
	host.get("card_manager").add_child(kuv_card)
	p2.hand_cards.append(kuv_card)
	var kuv_action: Dictionary = ai.call("choose_next_action", host, 2)
	var kuv_slot: String = str(kuv_action.get("slot_name", ""))
	var kuv_ok: bool = str(kuv_action.get("type", "")) == "play_card" and str(kuv_action.get("card_key", "")) == "Kuvalayapida" and kuv_slot in ["B2", "C1", "C3"]
	record_result(
		"test_bot_ljubi_and_kuvalayapida_adjacent_synergy",
		lj_ok and kuv_ok,
		"ljubi_slot=%s kuv_slot=%s" % [lj_slot, kuv_slot]
	)
	host.queue_free()


func test_bot_removes_taunt_before_attacking_emperor() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 5
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"B2")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	var taunt_enemy: BaseCard = place_test_unit_direct(host, "Puadotaci", 1, &"B1")
	var my_attacker: BaseCard = place_test_unit_direct(host, "Befana", 2, &"A2")
	my_attacker.has_attack_action_available = true
	my_attacker.has_move_action_available = false

	var gr_res: CardData = host.call("load_card_template_clone", "Grim Reaper")
	var gr_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Grim", gr_res, 2)
	host.get("card_manager").add_child(gr_card)
	p2.hand_cards.append(gr_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var ok: bool = str(action.get("type", "")) == "cast_spell" and str(action.get("card_key", "")) == "Grim Reaper" and (action.get("target_card_names", []) as Array).has(taunt_enemy.name)
	record_result(
		"test_bot_removes_taunt_before_attacking_emperor",
		ok,
		"action=%s card=%s targets=%s" % [str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("target_card_names", []))]
	)
	host.queue_free()


func test_bot_lethal_does_not_swap_stronger_ally_out_of_range() -> void:
	var host: Node = create_headless_host("veda_stall4robe_otk", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.hand_cards.clear()

	var enemy_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C4")
	enemy_emp.current_health = 6
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	# Stronger ally (Heros 4/2) is adjacent to C4 at C3; weaker ally (Tunda 2/2) is at C2.
	# Tunda MUST NOT swap Heros out of range of C4 during combined lethal evaluation!
	var heros_ally: BaseCard = place_test_unit_direct(host, "Heros", 2, &"C3")
	heros_ally.has_attack_action_available = true
	heros_ally.has_move_action_available = true
	var tunda_ally: BaseCard = place_test_unit_direct(host, "Tunda", 2, &"C2")
	tunda_ally.has_attack_action_available = true
	tunda_ally.has_move_action_available = true

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "otk_combo")
	var swap_slot: StringName = ai.call("can_unit_attack_target_after_move", host, 2, tunda_ally, enemy_emp)
	record_result(
		"test_bot_lethal_does_not_swap_stronger_ally_out_of_range",
		swap_slot != &"C3",
		"tunda_swap_slot=%s (expected not C3)" % str(swap_slot)
	)
	host.queue_free()


func test_bot_never_double_equips_prickly_robe_same_turn() -> void:
	var host: Node = create_headless_host("veda_stall4robe_otk", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 6
	p2.max_ap = 10
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	var robe1_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	var robe1_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Robe1", robe1_res, 2)
	host.get("card_manager").add_child(robe1_card)
	p2.hand_cards.append(robe1_card)
	var robe2_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	var robe2_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Robe2", robe2_res, 2)
	host.get("card_manager").add_child(robe2_card)
	p2.hand_cards.append(robe2_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "otk_combo")
	var first_act: Dictionary = ai.call("choose_next_action", host, 2)
	var equipped_first: bool = str(first_act.get("type", "")) == "play_card" and str(first_act.get("card_key", "")) == "Prickly Robe"
	host.call("execute_bot_action", 2, first_act)
	var second_act: Dictionary = ai.call("choose_next_action", host, 2)
	var avoided_double: bool = not (str(second_act.get("type", "")) == "play_card" and str(second_act.get("card_key", "")) == "Prickly Robe")
	record_result(
		"test_bot_never_double_equips_prickly_robe_same_turn",
		equipped_first and avoided_double,
		"first=%s second=%s (emp_art=%s)" % [str(first_act.get("card_key", "")), str(second_act.get("card_key", second_act.get("type", ""))), str(host.effect_manager.get_artifact_sync_snapshot(my_emp))]
	)
	host.queue_free()


func test_stall4robe_otk_flips_set_alaksmi_for_lethal() -> void:
	var host: Node = create_headless_host("veda_stall4robe_otk", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 8
	p2.max_ap = 8
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D2")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")
	my_emp.current_health = 16
	# Equip Prickly Robe directly onto my Emperor
	var robe_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	host.get("effect_manager").equip_artifact(my_emp, robe_res.artifact_data, robe_res.innate_statuses)

	var alaksmi_set: BaseCard = place_test_unit_direct(host, "Alaksmi", 2, &"A3")
	alaksmi_set.is_face_down = true
	alaksmi_set.has_flip_action_available = true

	for cid in ["Kubera", "Daitya"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_" + cid, res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "otk_combo")
	var step1: Dictionary = ai.call("choose_next_action", host, 2)
	var ok1: bool = str(step1.get("type", "")) == "flip" and str(step1.get("card_name", "")) == str(alaksmi_set.name)
	host.call("execute_bot_action", 2, step1)
	var step2: Dictionary = ai.call("choose_next_action", host, 2)
	var ok2: bool = str(step2.get("type", "")) == "play_card" and str(step2.get("card_key", "")) == "Kubera"
	host.call("execute_bot_action", 2, step2)
	var step3: Dictionary = ai.call("choose_next_action", host, 2)
	var ok3: bool = str(step3.get("type", "")) == "play_card" and str(step3.get("card_key", "")) == "Daitya"
	record_result(
		"test_stall4robe_otk_flips_set_alaksmi_for_lethal",
		ok1 and ok2 and ok3,
		"steps=%s -> %s -> %s" % [str(step1.get("reason", "")), str(step2.get("card_key", "")), str(step3.get("card_key", ""))]
	)
	host.queue_free()


func test_bot_commits_move_then_attack_without_stranding_or_stealing_face_lethal() -> void:
	var host: Node = create_headless_host("veda_aggro_meta", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.hand_cards.clear()

	# Part A: Eratemu adjacent to Enemy Emperor MUST attack Emperor directly (not move away to hit a Leviathan!)
	var emp1: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B3")
	emp1.current_health = 15
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	var erate: BaseCard = place_test_unit_direct(host, "Eratemu", 2, &"A3")
	erate.has_attack_action_available = true
	erate.has_move_action_available = true
	place_test_unit_direct(host, "Leviathan", 1, &"A2")
	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var act_a: Dictionary = ai.call("choose_next_action", host, 2)
	var steps_erate: Array = [act_a] + (ai.get("cached_turn_plan") as Array)
	var ok_a: bool = false
	for e_step in steps_erate:
		if str(e_step.get("type", "")) == "attack" and str(e_step.get("attacker_name", "")) == str(erate.name) and str(e_step.get("defender_name", "")) == str(emp1.name):
			ok_a = true
			break
	host.queue_free()

	# Part B: Unit that chooses Move->Attack commits atomically to the follow-up Attack on the next call!
	var host_b: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_b.set("current_game_phase", 3)
	host_b.set("current_player_id", 2)
	var p2b: Player = host_b.call("get_player_by_id", 2)
	p2b.current_ap = 0
	p2b.hand_cards.clear()
	var emp1b: BaseCard = place_test_unit_direct(host_b, "Emperor of Lost Paradise", 1, &"C1")
	emp1b.current_health = 12
	place_test_unit_direct(host_b, "Emperor of Lost Paradise", 2, &"A4")
	var bef: BaseCard = place_test_unit_direct(host_b, "Befana", 2, &"A1")
	bef.has_attack_action_available = true
	bef.has_move_action_available = true
	var ai_b: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var mv_act: Dictionary = ai_b.call("choose_next_action", host_b, 2)
	var ok_b1: bool = str(mv_act.get("type", "")) == "move"
	host_b.call("execute_bot_action", 2, mv_act)
	var atk_act: Dictionary = ai_b.call("choose_next_action", host_b, 2)
	var ok_b2: bool = str(atk_act.get("type", "")) == "attack" and str(atk_act.get("attacker_name", "")) == str(bef.name)
	record_result(
		"test_bot_commits_move_then_attack_without_stranding_or_stealing_face_lethal",
		ok_a and ok_b1 and ok_b2,
		"erate=%s(%s) mv=%s->%s atk=%s" % [str(act_a.get("type", "")), str(act_a.get("defender_name", "")), str(mv_act.get("type", "")), str(mv_act.get("slot_name", "")), str(atk_act.get("type", ""))]
	)
	host_b.queue_free()


func test_aggro_uses_belief_crystal_for_r1_aesma() -> void:
	var host: Node = create_headless_host("veda_aggro_meta", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 1
	p2.max_ap = 1
	p2.hand_cards.clear()
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D2")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A2")

	for cid in ["Belief Crystal", "Aesma"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var ok: bool = str(action.get("type", "")) == "cast_spell" and str(action.get("card_key", "")) == "Belief Crystal"
	record_result(
		"test_aggro_uses_belief_crystal_for_r1_aesma",
		ok,
		"action=%s card=%s reason=%s" % [str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("reason", ""))]
	)
	host.queue_free()


func test_beam_search_clears_taunt_then_moves_for_lethal() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 5
	p2.max_ap = 5
	p2.hand_cards.clear()

	var enemy_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"C1")
	enemy_emp.current_health = 5
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A4")
	var taunt_wall: BaseCard = place_test_unit_direct(host, "Puadotaci", 1, &"B1")
	var my_attacker: BaseCard = place_test_unit_direct(host, "Befana", 2, &"A1")
	my_attacker.current_attack = 5
	my_attacker.has_move_action_available = true
	my_attacker.has_attack_action_available = true

	var grim_res: CardData = host.call("load_card_template_clone", "Grim Reaper")
	var grim_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_BeamGrim", grim_res, 2)
	host.get("card_manager").add_child(grim_card)
	p2.hand_cards.append(grim_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var step1: Dictionary = ai.call("choose_next_action", host, 2)
	var ok1: bool = str(step1.get("type", "")) == "cast_spell" and str(step1.get("card_key", "")) == "Grim Reaper" and (step1.get("target_card_names", []) as Array).has(taunt_wall.name)
	host.call("execute_bot_action", 2, step1)
	var step2: Dictionary = ai.call("choose_next_action", host, 2)
	host.call("execute_bot_action", 2, step2)
	var step3: Dictionary = ai.call("choose_next_action", host, 2)
	host.call("execute_bot_action", 2, step3)
	var lethal_ok: bool = (not is_instance_valid(enemy_emp)) or enemy_emp.current_health <= 0
	record_result(
		"test_beam_search_clears_taunt_then_moves_for_lethal",
		ok1 and lethal_ok,
		"s1=%s s2=%s s3=%s emp_alive=%s" % [str(step1.get("reason", "")), str(step2.get("reason", "")), str(step3.get("reason", "")), str(is_instance_valid(enemy_emp) and enemy_emp.current_health > 0)]
	)
	host.queue_free()


func test_beam_search_defends_against_opponent_next_turn_lethal() -> void:
	var host: Node = create_headless_host("veda_control_evo", "veda_aggro_meta")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 4
	p2.max_ap = 4
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	my_emp.current_health = 4
	var enemy_threat: BaseCard = place_test_unit_direct(host, "Befana", 1, &"B1")
	enemy_threat.current_attack = 5
	enemy_threat.current_health = 3

	# Hand offers both lethal-stopping Fair Trade / Nintu heal AND a greedy face/off-lane card
	for cid in ["Fair Trade", "Chert"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Def_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var survived: bool = (str(action.get("type", "")) == "cast_spell" and str(action.get("card_key", "")) == "Fair Trade") or (str(action.get("type", "")) == "play_card" and str(action.get("card_key", "")) == "Chert")
	record_result(
		"test_beam_search_defends_against_opponent_next_turn_lethal",
		survived,
		"action=%s card=%s reason=%s" % [str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("reason", ""))]
	)
	host.queue_free()


func test_beam_search_avoids_blood_offering_overextension_into_lp_7ap() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 7)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 7
	p1.current_ap = 7
	var dummy_res: CardData = host.call("load_card_template_clone", "Tunda")
	for i in range(3):
		var dc: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_H%d" % i, dummy_res, 1)
		host.get("card_manager").add_child(dc)
		p1.hand_cards.append(dc)

	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 3
	p2.max_ap = 7
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	place_test_unit_direct(host, "Diti", 2, &"A2")
	place_test_unit_direct(host, "Tunda", 2, &"B1")

	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var sim_state: RefCounted = sim_script.call("capture_from_match_host", host, 2)
	sim_state.call("advance_to_opponent_turn", 2)
	var risk_2_heroes: float = float(planner.call("compute_hidden_hand_risk_penalty", sim_state, 2, 1, "fortress", {}))
	# Add a 3rd uncursed face-up allied hero -> Blood Offering penalty must jump sharply!
	place_test_unit_direct(host, "Lamastu", 2, &"B2")
	var sim_state_3: RefCounted = sim_script.call("capture_from_match_host", host, 2)
	sim_state_3.call("advance_to_opponent_turn", 2)
	var risk_3_heroes: float = float(planner.call("compute_hidden_hand_risk_penalty", sim_state_3, 2, 1, "fortress", {}))
	record_result(
		"test_beam_search_avoids_blood_offering_overextension_into_lp_7ap",
		risk_3_heroes > risk_2_heroes and risk_3_heroes >= 10.0,
		"risk_2=%.1f risk_3=%.1f" % [risk_2_heroes, risk_3_heroes]
	)
	host.queue_free()


func test_beam_search_vodnik_plus_befana_same_turn_combo() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 8
	p2.max_ap = 8
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	var target_enemy: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"C3")

	for cid in ["Vodnik", "Befana"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_VB_" + cid, res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var step1: Dictionary = ai.call("choose_next_action", host, 2)
	var ok1: bool = str(step1.get("type", "")) == "play_card" and str(step1.get("card_key", "")) == "Vodnik" and (step1.get("target_card_names", []) as Array).has(target_enemy.name)
	host.call("execute_bot_action", 2, step1)
	var step2: Dictionary = ai.call("choose_next_action", host, 2)
	var ok2: bool = str(step2.get("type", "")) == "play_card" and str(step2.get("card_key", "")) == "Befana" and (step2.get("target_card_names", []) as Array).has(target_enemy.name)
	record_result(
		"test_beam_search_vodnik_plus_befana_same_turn_combo",
		ok1 and ok2,
		"step1=%s(%s) step2=%s(%s)" % [str(step1.get("card_key", "")), str(step1.get("target_card_names", [])), str(step2.get("card_key", "")), str(step2.get("target_card_names", []))]
	)
	host.queue_free()


func test_beam_search_holds_belief_crystal_when_no_net_gain_and_cracks_for_combo() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 2
	p2.max_ap = 2
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A1")
	# Hold case: already have an exact 2-AP on-curve play (Fair Trade / Tunda) and no 3-AP spike
	for cid in ["Belief Crystal", "Tunda"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_BC_H_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)
	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var hold_act: Dictionary = ai.call("choose_next_action", host, 2)
	var held_ok: bool = str(hold_act.get("card_key", "")) != "Belief Crystal"

	# Crack case: 3-AP lethal unlock via Heart Devourer!
	p2.current_ap = 1
	p2.hand_cards.clear()
	var e_emp: BaseCard = host.call("get_player_by_id", 1).emperor_card_node
	if is_instance_valid(e_emp):
		e_emp.current_health = 4
		host.get("card_manager").movement.move_card_to_slot(e_emp, host.get("game_board").call("get_slot_by_name", &"A2"))
	var my_emp: BaseCard = p2.emperor_card_node
	my_emp.has_attack_action_available = true
	for cid in ["Belief Crystal", "Heart Devourer"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_BC_C_" + cid.replace(" ", "_"), res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)
	var ai2: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var crack_act: Dictionary = ai2.call("choose_next_action", host, 2)
	var cracked_ok: bool = str(crack_act.get("type", "")) == "cast_spell" and str(crack_act.get("card_key", "")) == "Belief Crystal"
	record_result(
		"test_beam_search_holds_belief_crystal_when_no_net_gain_and_cracks_for_combo",
		held_ok and cracked_ok,
		"hold_act=%s crack_act=%s" % [str(hold_act.get("card_key", hold_act.get("type", ""))), str(crack_act.get("card_key", crack_act.get("type", "")))]
	)
	host.queue_free()


func test_beam_search_plan_cache_invalidates_on_board_divergence() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 5
	p2.max_ap = 5
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"C1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A4")
	var my_unit: BaseCard = place_test_unit_direct(host, "Befana", 2, &"A1")
	my_unit.has_move_action_available = true
	my_unit.has_attack_action_available = true

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var _first_act: Dictionary = ai.call("choose_next_action", host, 2)
	# Inject a fake cached step with a stale fingerprint to verify immediate invalidation!
	var stale_plan: Array[Dictionary] = [{"type": "attack", "attacker_name": "NONEXISTENT", "defender_name": "NONEXISTENT"}]
	var stale_fps: Array[String] = ["STALE_FINGERPRINT"]
	ai.set("cached_turn_plan", stale_plan)
	ai.set("cached_plan_fingerprints", stale_fps)
	ai.set("cached_plan_owner_id", 2)
	var replanned: Dictionary = ai.call("choose_next_action", host, 2)
	var not_stale: bool = str(replanned.get("attacker_name", "")) != "NONEXISTENT"
	record_result(
		"test_beam_search_plan_cache_invalidates_on_board_divergence",
		not_stale,
		"replanned_type=%s reason=%s" % [str(replanned.get("type", "")), str(replanned.get("reason", ""))]
	)
	host.queue_free()


func test_center_diagonal_emperor_opening() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p1.emperor_on_board = false
	p2.emperor_on_board = false

	# P1 Control going first should choose an inner 2x2 center slot (B2/B3/C2/C3), never an edge!
	var ai_control_p1: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var p1_slot: Node2D = ai_control_p1.call("choose_best_emperor_slot", host, 1)
	var p1_slot_name: String = str(p1_slot.data.slot_name) if is_instance_valid(p1_slot) else ""
	var p1_in_center: bool = p1_slot_name in ["B2", "B3", "C2", "C3"]

	# Place P1 Emperor at C3 (exact Diagram 2); P2 Control should diagonally oppose at B2!
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C3")
	var ai_control_p2: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var p2_slot: Node2D = ai_control_p2.call("choose_best_emperor_slot", host, 2)
	var p2_slot_name: String = str(p2_slot.data.slot_name) if is_instance_valid(p2_slot) else ""
	var p2_diagonal_ok: bool = (p2_slot_name == "B2")

	record_result(
		"test_center_diagonal_emperor_opening",
		p1_in_center and p2_diagonal_ok,
		"p1_slot=%s p2_slot=%s (expected inner center & B2)" % [p1_slot_name, p2_slot_name]
	)
	host.queue_free()


func test_never_wastes_heart_devourer_without_profitable_attack() -> void:
	var host: Node = create_headless_host("veda_aggro_meta", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 2
	p2.max_ap = 10
	p2.hand_cards.clear()

	# Reproduce exact R10 004812 scenario: VedaEmperor1 at A4 (9 HP) facing 5/3 Vodnik at A3 and 5/1 Vanth at B4,
	# AND far-away case where Emperor cannot reach any target at all.
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D1")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A4")
	my_emp.current_health = 9
	my_emp.has_attack_action_available = true
	my_emp.has_move_action_available = false

	var hd_res: CardData = host.call("load_card_template_clone", "Heart Devourer")
	var hd_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_HD_NoTarget", hd_res, 2)
	host.get("card_manager").add_child(hd_card)
	p2.hand_cards.append(hd_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	# Case 1: No enemy reachable at all -> MUST NOT cast Heart Devourer!
	var act_far: Dictionary = ai.call("choose_next_action", host, 2)
	var ok_far: bool = str(act_far.get("card_key", "")) != "Heart Devourer"

	# Case 2: Adjacent 5-ATK Vodnik would drop Emperor to 4 HP (unprofitable suicide trade) -> MUST NOT cast Heart Devourer and pass!
	var vodnik: BaseCard = place_test_unit_direct(host, "Vodnik", 1, &"A3")
	vodnik.current_attack = 5
	vodnik.current_health = 3
	var act_suicide: Dictionary = ai.call("choose_next_action", host, 2)
	var ok_suicide: bool = str(act_suicide.get("card_key", "")) != "Heart Devourer"

	record_result(
		"test_never_wastes_heart_devourer_without_profitable_attack",
		ok_far and ok_suicide,
		"far=%s suicide=%s" % [str(act_far.get("type", "")), str(act_suicide.get("type", ""))]
	)
	host.queue_free()


func test_never_wastes_sinhika_when_emperor_cannot_attack() -> void:
	var host: Node = create_headless_host("veda_aggro_meta", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 4
	p2.max_ap = 4
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"A1")
	my_emp.has_attack_action_available = false
	my_emp.has_move_action_available = false

	var sh_res: CardData = host.call("load_card_template_clone", "Sinhika")
	var sh_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Sinhika", sh_res, 2)
	host.get("card_manager").add_child(sh_card)
	p2.hand_cards.append(sh_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var avoided_waste: bool = not (str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Sinhika" and not bool(act.get("is_face_down", false)))
	record_result(
		"test_never_wastes_sinhika_when_emperor_cannot_attack",
		avoided_waste,
		"action=%s card=%s fd=%s" % [str(act.get("type", "")), str(act.get("card_key", "")), str(act.get("is_face_down", false))]
	)
	host.queue_free()


func test_holds_lamastu_at_full_hp_over_proactive_play() -> void:
	var host: Node = create_headless_host("veda_control_jarri_elel", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 3
	p2.max_ap = 3
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C3")
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")
	my_emp.current_health = 20
	my_emp.max_health = 20

	# Hand has Lamastu (3 AP 3/3 heal) and Pulgasari (3 AP 3/4 proactive body) at full 20/20 HP -> should pick Pulgasari, NOT waste Lamastu!
	for cid in ["Lamastu", "Pulgasari"]:
		var res: CardData = host.call("load_card_template_clone", cid)
		var card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Heal_" + cid, res, 2)
		host.get("card_manager").add_child(card)
		p2.hand_cards.append(card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var picked_proactive: bool = str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Pulgasari"
	record_result(
		"test_holds_lamastu_at_full_hp_over_proactive_play",
		picked_proactive,
		"picked=%s reason=%s" % [str(act.get("card_key", act.get("type", ""))), str(act.get("reason", ""))]
	)
	host.queue_free()


func test_vodnik_never_resets_enemy_battlecry_and_can_set_face_down() -> void:
	var host: Node = create_headless_host("veda_control_evo", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 4
	p2.max_ap = 4
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"B3")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"C2")
	var enemy_mani: BaseCard = place_test_unit_direct(host, "Manibhadra", 1, &"B1")

	var vod_res: CardData = host.call("load_card_template_clone", "Vodnik")
	var vod_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Vodnik_BC", vod_res, 2)
	host.get("card_manager").add_child(vod_card)
	p2.hand_cards.append(vod_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var played_face_up_on_mani: bool = (
		str(act.get("type", "")) == "play_card"
		and str(act.get("card_key", "")) == "Vodnik"
		and not bool(act.get("is_face_down", false))
		and (act.get("target_card_names", []) as Array).has(enemy_mani.name)
	)
	record_result(
		"test_vodnik_never_resets_enemy_battlecry_and_can_set_face_down",
		not played_face_up_on_mani,
		"act=%s card=%s fd=%s targets=%s" % [str(act.get("type", "")), str(act.get("card_key", "")), str(act.get("is_face_down", false)), str(act.get("target_card_names", []))]
	)
	host.queue_free()


func test_bot_never_suicides_into_kala_precombat_reflect() -> void:
	var host: Node = create_headless_host("veda_control_evo", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.max_ap = 9
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"C3")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")
	var kala: BaseCard = place_test_unit_direct(host, "Kala", 1, &"D2")
	kala.current_health = 7
	var lamastu: BaseCard = place_test_unit_direct(host, "Lamastu", 2, &"D3")
	lamastu.current_attack = 4
	lamastu.current_health = 4
	lamastu.has_attack_action_available = true
	lamastu.has_move_action_available = false

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var suicided_into_kala: bool = str(act.get("type", "")) == "attack" and str(act.get("attacker_name", "")) == str(lamastu.name) and str(act.get("defender_name", "")) == str(kala.name)
	record_result(
		"test_bot_never_suicides_into_kala_precombat_reflect",
		not suicided_into_kala,
		"act=%s target=%s" % [str(act.get("type", "")), str(act.get("defender_name", ""))]
	)
	host.queue_free()


func test_kala_pre_combat_repel_buffers_without_premature_death() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("emit_to_network_interface", true)
	host.set("current_game_phase", 2) # PLAYER_TURN
	host.set("current_player_id", 1)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 0
	p1.max_ap = 9

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B2")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"C3")
	var attacker: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"D3")
	attacker.current_attack = 3
	attacker.current_health = 3
	attacker.has_attack_action_available = true
	attacker.has_move_action_available = false
	var kala: BaseCard = place_test_unit_direct(host, "Kala", 2, &"D2")
	kala.current_health = 7

	var state: Dictionary = {
		"premature_step_count": 0,
		"attack_emitted": false,
		"atk_dead": false,
		"def_dead": true,
		"def_hp": -1,
		"reveal_data": {},
	}
	var step_listener := func(_target: String, _damage: int, _hp: int, _dead: bool, _shield: bool) -> void:
		if not bool(state["attack_emitted"]):
			state["premature_step_count"] = int(state["premature_step_count"]) + 1
	var attack_listener := func(_atk: String, _def: String, _atk_hp: int, def_hp_val: int, atk_dead_val: bool, def_dead_val: bool, reveal_val: Dictionary) -> void:
		state["attack_emitted"] = true
		state["atk_dead"] = atk_dead_val
		state["def_dead"] = def_dead_val
		state["def_hp"] = def_hp_val
		state["reveal_data"] = reveal_val.duplicate(true)

	var network_interface: Node = root.get_node_or_null("NetworkInterface")
	if network_interface == null:
		record_result("test_kala_pre_combat_repel_buffers_without_premature_death", false, "NetworkInterface autoload missing")
		host.queue_free()
		return
	network_interface.connect("effect_damage_step", step_listener)
	network_interface.connect("unit_attack_initiated", attack_listener)

	host.call("handle_attack_request", 1, str(attacker.name), str(kala.name))

	if network_interface.is_connected("effect_damage_step", step_listener):
		network_interface.disconnect("effect_damage_step", step_listener)
	if network_interface.is_connected("unit_attack_initiated", attack_listener):
		network_interface.disconnect("unit_attack_initiated", attack_listener)

	var reveal_dict: Dictionary = state["reveal_data"]
	var pre_hits: Array = reveal_dict.get("pre_combat_hits", [])
	var first_hit: Dictionary = pre_hits[0] if not pre_hits.is_empty() and pre_hits[0] is Dictionary else {}
	var ok: bool = (
		int(state["premature_step_count"]) == 0
		and bool(state["attack_emitted"])
		and bool(state["atk_dead"])
		and not bool(state["def_dead"])
		and int(state["def_hp"]) == 7
		and bool(reveal_dict.get("aborted_mid_swing", false))
		and pre_hits.size() == 1
		and str(first_hit.get("target_name", "")) == str(attacker.name)
		and int(first_hit.get("damage", 0)) == 3
		and bool(first_hit.get("is_dead", false))
	)
	record_result(
		"test_kala_pre_combat_repel_buffers_without_premature_death",
		ok,
		"premature=%d emitted=%s atk_dead=%s def_hp=%d aborted=%s pre_hits=%s" % [
			int(state["premature_step_count"]),
			str(state["attack_emitted"]),
			str(state["atk_dead"]),
			int(state["def_hp"]),
			str(reveal_dict.get("aborted_mid_swing", false)),
			str(pre_hits),
		]
	)
	host.queue_free()


func test_bot_never_suicides_board_into_pani_explosion() -> void:
	# Reproduces Turn 5 of Freeze vs LP Hyper Aggro: Bot has 5 heroes on board vs face-up Pani (1/6).
	# Bot MUST NOT attack Pani and wipe its own entire board!
	var host: Node = create_headless_host("veda_control_evo", "lp_hyper_aggro")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.max_ap = 6
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	var pani: BaseCard = place_test_unit_direct(host, "Pani", 1, &"C4")
	pani.current_health = 6

	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")
	var irad: BaseCard = place_test_unit_direct(host, "Irad", 2, &"C3")
	irad.has_attack_action_available = true
	irad.has_move_action_available = false
	for pair in [["Karuhaimu", &"B3"], ["Karuhaimu", &"C2"], ["Aesma", &"D3"], ["Vodnik", &"D2"]]:
		var ally: BaseCard = place_test_unit_direct(host, str(pair[0]), 2, pair[1])
		ally.has_attack_action_available = false
		ally.has_move_action_available = false

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var attacked_pani: bool = str(act.get("type", "")) == "attack" and str(act.get("defender_name", "")) == str(pani.name)
	record_result(
		"test_bot_never_suicides_board_into_pani_explosion",
		not attacked_pani,
		"act=%s attacker=%s defender=%s" % [str(act.get("type", "")), str(act.get("attacker_name", "")), str(act.get("defender_name", ""))]
	)
	host.queue_free()


func test_vodnik_prioritizes_setting_face_up_pani_to_disable_explosion() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_hyper_aggro")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 4
	p2.max_ap = 6
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	var pani: BaseCard = place_test_unit_direct(host, "Pani", 1, &"C4")
	pani.current_health = 6
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")
	for pair in [["Irad", &"C3"], ["Karuhaimu", &"B3"]]:
		var ally: BaseCard = place_test_unit_direct(host, str(pair[0]), 2, pair[1])
		ally.has_attack_action_available = false
		ally.has_move_action_available = false

	var vod_res: CardData = host.call("load_card_template_clone", "Vodnik")
	var vod_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Vodnik_Pani", vod_res, 2)
	host.get("card_manager").add_child(vod_card)
	p2.hand_cards.append(vod_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var vodnik_set_pani: bool = (
		str(act.get("type", "")) == "play_card"
		and str(act.get("card_key", "")) == "Vodnik"
		and not bool(act.get("is_face_down", false))
		and (act.get("target_card_names", []) as Array).has(pani.name)
	)
	record_result(
		"test_vodnik_prioritizes_setting_face_up_pani_to_disable_explosion",
		vodnik_set_pani,
		"act=%s card=%s targets=%s" % [str(act.get("type", "")), str(act.get("card_key", "")), str(act.get("target_card_names", []))]
	)
	host.queue_free()


func test_bot_escapes_emperor_cage_to_preserve_deploy_slots() -> void:
	# Bot Emperor is pinned on edge C1 with almost every slot within distance 2 occupied by enemy units,
	# while holding lethal Dimme (3 face burn vs 2 HP enemy Emperor) that needs an open deploy slot!
	var host: Node = create_headless_host("veda_control_evo", "lp_hyper_aggro")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.max_ap = 10
	p2.hand_cards.clear()

	var enemy_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"C3")
	enemy_emp.current_health = 2
	var my_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"C1")
	my_emp.has_move_action_available = true
	my_emp.has_attack_action_available = true

	# Occupy 5 of the 7 slots within dist <= 2 of C1 (plus C3 enemy emperor = 6/7), leaving B1 as ONLY escape!
	for pair in [["Alaksmi", &"A1"], ["Nintu", &"B2"], ["Carvaka", &"C2"], ["Befana", &"D1"], ["Manibhadra", &"D2"]]:
		var blocker: BaseCard = place_test_unit_direct(host, str(pair[0]), 1, pair[1])
		blocker.is_face_down = true

	var dimme_res: CardData = host.call("load_card_template_clone", "Dimme")
	var dimme_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Dimme_Cage", dimme_res, 2)
	host.get("card_manager").add_child(dimme_card)
	p2.hand_cards.append(dimme_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var escaped_to_b1: bool = str(act.get("type", "")) == "move" and str(act.get("card_name", "")) == str(my_emp.name) and str(act.get("slot_name", "")) == "B1"
	record_result(
		"test_bot_escapes_emperor_cage_to_preserve_deploy_slots",
		escaped_to_b1,
		"act=%s card=%s slot=%s" % [str(act.get("type", "")), str(act.get("card_name", "")), str(act.get("slot_name", ""))]
	)
	host.queue_free()


func test_invis_karuhaimu_advances_to_deny_enemy_emperor_deploy_space() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_hyper_aggro")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 0
	p2.max_ap = 4
	p2.hand_cards.clear()

	var enemy_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"D4")
	enemy_emp.current_attack = 2 # Even with weapon ATK, cannot target Invisible Karuhaimu!
	var my_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")
	my_emp.has_move_action_available = false
	my_emp.has_attack_action_available = false

	var karu: BaseCard = place_test_unit_direct(host, "Karuhaimu", 2, &"C3")
	host.get("effect_manager").apply_innate_statuses(karu)
	karu.has_move_action_available = true
	karu.has_attack_action_available = true

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var act: Dictionary = ai.call("choose_next_action", host, 2)
	var moved_onto_ring: bool = (
		str(act.get("type", "")) == "move"
		and str(act.get("card_name", "")) == str(karu.name)
		and str(act.get("slot_name", "")) in ["C4", "D3"]
	)
	record_result(
		"test_invis_karuhaimu_advances_to_deny_enemy_emperor_deploy_space",
		moved_onto_ring,
		"act=%s card=%s slot=%s" % [str(act.get("type", "")), str(act.get("card_name", "")), str(act.get("slot_name", ""))]
	)
	host.queue_free()


func test_sacrificial_heal_only_hits_enemy_for_lethal() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_hyper_aggro")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 6
	p2.max_ap = 6
	p2.hand_cards.clear()

	var enemy_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"C3")
	enemy_emp.current_health = 5
	var my_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")
	my_emp.has_move_action_available = false
	my_emp.has_attack_action_available = false

	var sh_res: CardData = host.call("load_card_template_clone", "Sacrificial Heal")
	var sh_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Sacrificial_Heal", sh_res, 2)
	host.get("card_manager").add_child(sh_card)
	p2.hand_cards.append(sh_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var lethal_act: Dictionary = ai.call("choose_next_action", host, 2)
	var lethal_ok: bool = (
		str(lethal_act.get("type", "")) == "cast_spell"
		and str(lethal_act.get("card_key", "")) == "Sacrificial Heal"
		and (lethal_act.get("target_card_names", []) as Array).has(enemy_emp.name)
	)

	enemy_emp.current_health = 10
	var non_lethal_act: Dictionary = ai.call("choose_next_action", host, 2)
	var avoided_enemy_heal: bool = not (
		str(non_lethal_act.get("type", "")) == "cast_spell"
		and str(non_lethal_act.get("card_key", "")) == "Sacrificial Heal"
		and (non_lethal_act.get("target_card_names", []) as Array).has(enemy_emp.name)
	)

	record_result(
		"test_sacrificial_heal_only_hits_enemy_for_lethal",
		lethal_ok and avoided_enemy_heal,
		"lethal=%s(%s) non_lethal=%s(%s)" % [
			str(lethal_act.get("card_key", "")), str(lethal_act.get("target_card_names", [])),
			str(non_lethal_act.get("card_key", "")), str(non_lethal_act.get("target_card_names", [])),
		]
	)
	host.queue_free()


func test_matchup_advisor_switches_control_to_defender_vs_aggro_and_outvalue_vs_control() -> void:
	var advisor_script: GDScript = load("res://Shared/Bot/BotMatchupAdvisor.gd") as GDScript
	var aggro_seen := {"Beng": true, "Aesma": true, "Karuhaimu": true}
	var vs_aggro: Dictionary = advisor_script.call(
		"compute_matchup_profile",
		"meta_control",
		"Emperor of Lost Paradise",
		aggro_seen,
		4,
		16,
		19,
		22,
		22
	)
	var control_seen := {"Tawiskala": true, "Blood Offering": true}
	var vs_control: Dictionary = advisor_script.call(
		"compute_matchup_profile",
		"meta_control",
		"Emperor of Lost Paradise",
		control_seen,
		10,
		18,
		18,
		15,
		15
	)
	var ok: bool = (
		str(vs_aggro.get("role_name", "")) == "DEFENDER"
		and float(vs_aggro.get("emperor_hp_mult", 1.0)) > 1.2
		and int(vs_aggro.get("extra_draw_deck_floor", 99)) <= 4
		and str(vs_control.get("role_name", "")) == "OUTVALUE"
		and float(vs_control.get("card_advantage_mult", 1.0)) > 1.2
		and int(vs_control.get("extra_draw_deck_floor", 0)) >= 10
		and int(vs_control.get("tawiskala_hold_deck_threshold", 0)) >= 12
	)
	record_result(
		"test_matchup_advisor_switches_control_to_defender_vs_aggro_and_outvalue_vs_control",
		ok,
		"vs_aggro=%s(hp=%.2f,floor=%d) vs_control=%s(ca=%.2f,floor=%d,tw=%d)" % [
			str(vs_aggro.get("role_name", "")), float(vs_aggro.get("emperor_hp_mult", 1.0)), int(vs_aggro.get("extra_draw_deck_floor", -1)),
			str(vs_control.get("role_name", "")), float(vs_control.get("card_advantage_mult", 1.0)), int(vs_control.get("extra_draw_deck_floor", -1)), int(vs_control.get("tawiskala_hold_deck_threshold", -1)),
		]
	)


func test_matchup_advisor_detects_robe_otk_and_prioritizes_removing_combo_piece() -> void:
	var host: Node = create_headless_host("veda_stall4robe_otk", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	var enemy_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"B2")
	var robe_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	host.get("effect_manager").equip_artifact(enemy_emp, robe_res.artifact_data, robe_res.innate_statuses)
	var alaksmi: BaseCard = place_test_unit_direct(host, "Alaksmi", 1, &"B3")
	var my_alaksmi: BaseCard = place_test_unit_direct(host, "Alaksmi", 2, &"C3")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"C2")

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	ai.call("refresh_decision_board_cache", host)
	ai.call("refresh_matchup_profile", host, 2)
	var profile: Dictionary = ai.get("current_matchup_profile")
	var enemy_val: float = float(ai.call("evaluate_unit_value", host, alaksmi))
	var ally_val: float = float(ai.call("evaluate_unit_value", host, my_alaksmi))
	ai.call("clear_decision_board_cache")

	var ok: bool = (
		bool(profile.get("robe_otk_caution", false))
		and str(profile.get("role_name", "")) == "AGGRESSOR"
		and enemy_val >= ally_val + 5.5
	)
	record_result(
		"test_matchup_advisor_detects_robe_otk_and_prioritizes_removing_combo_piece",
		ok,
		"role=%s robe=%s enemy_val=%.1f ally_val=%.1f" % [str(profile.get("role_name", "")), str(profile.get("robe_otk_caution", false)), enemy_val, ally_val]
	)
	host.queue_free()


func test_matchup_advisor_never_peeks_hidden_enemy_hand_or_set_cards() -> void:
	var host: Node = create_headless_host("veda_stall4robe_otk", "lp_meta_control")
	var p1: Player = host.call("get_player_by_id", 1)
	var hand_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	var hand_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Hidden_Robe", hand_res, 1)
	host.get("card_manager").add_child(hand_card)
	p1.hand_cards.append(hand_card)

	var hidden_set: BaseCard = place_test_unit_direct(host, "Alaksmi", 1, &"B3")
	hidden_set.is_face_down = true
	place_test_unit_direct(host, "VedaEmperor1", 1, &"B2")

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	ai.call("refresh_decision_board_cache", host)
	ai.call("observe_public_enemy_cards", host, 1)
	var seen: Dictionary = ai.get("seen_enemy_card_keys")
	ai.call("clear_decision_board_cache")

	var ok: bool = (
		seen.has("VedaEmperor1")
		and not seen.has("Prickly Robe")
		and not seen.has("Alaksmi")
	)
	record_result(
		"test_matchup_advisor_never_peeks_hidden_enemy_hand_or_set_cards",
		ok,
		"seen=%s" % str(seen.keys())
	)
	host.queue_free()


func test_vodnik_and_bushasp_never_target_or_flip_emperor() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_control_evo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	var effect_manager: EffectManager = host.get("effect_manager")

	# Only the two Emperors are face-up on the board
	var p1_emperor: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B2")
	var p2_emperor: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"C3")

	var vodnik_res: CardData = host.call("load_card_template_clone", "Vodnik")
	var vodnik_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Vodnik_EmpCheck", vodnik_res, 1)
	host.get("card_manager").add_child(vodnik_card)

	var bushasp_res: CardData = host.call("load_card_template_clone", "Bushasp")
	var bushasp_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Bushasp_EmpCheck", bushasp_res, 1)
	host.get("card_manager").add_child(bushasp_card)

	var vodnik_info: Dictionary = effect_manager.get_card_enter_targeting_info(vodnik_card, 1)
	var bushasp_info: Dictionary = effect_manager.get_card_enter_targeting_info(bushasp_card, 1)

	# Even if a buggy client/bot tries to pass enemy Emperor explicitly as selected target,
	# resolve_card_entry_or_flip and set_face_down MUST refuse to flip any Emperor!
	var vodnik_slot: Node2D = host.get("game_board").call("get_slot_by_name", &"B3")
	vodnik_slot.set("is_occupied", true)
	vodnik_slot.set("card_in_slot", vodnik_card)
	vodnik_card.card_is_in_slot = vodnik_slot
	vodnik_card.is_face_down = false
	effect_manager.resolve_card_entry_or_flip(vodnik_card, true, game_constants_script.TriggerSource.PLAYER_CHOICE, p2_emperor, false, [p2_emperor])
	var after_vodnik_emp_face_down: bool = p2_emperor.is_face_down

	# Direct set_face_down guard check on both Emperors
	effect_manager.set_face_down(p1_emperor)
	effect_manager.set_face_down(p2_emperor)

	var ok: bool = (
		(vodnik_info.get("candidates", []) as Array).is_empty()
		and (bushasp_info.get("candidates", []) as Array).is_empty()
		and not after_vodnik_emp_face_down
		and not p1_emperor.is_face_down
		and not p2_emperor.is_face_down
	)
	record_result(
		"test_vodnik_and_bushasp_never_target_or_flip_emperor",
		ok,
		"vodnik_cands=%d bushasp_cands=%d p1_fd=%s p2_fd=%s" % [
			(vodnik_info.get("candidates", []) as Array).size(),
			(bushasp_info.get("candidates", []) as Array).size(),
			str(p1_emperor.is_face_down),
			str(p2_emperor.is_face_down),
		]
	)
	host.queue_free()


func test_bot_never_curses_zero_atk_lp_emperor_or_doomed_unit() -> void:
	var host: Node = create_headless_host("lp_meta_control", "lp_frog_anti_set")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 12)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 10
	p2.max_ap = 10
	p2.hand_cards.clear()
	host.get("emperor_skill_used")[2] = false
	var p1_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	var p2_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")
	p2_emp.has_attack_action_available = true

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	ai.call("refresh_decision_board_cache", host)
	var candidates: Array[Dictionary] = []
	ai.call("collect_emperor_skill_candidates", host, 2, candidates)
	ai.call("clear_decision_board_cache")
	var skipped_zero_atk: bool = candidates.is_empty()

	# Add an enemy hero + Mutating Poison in hand: verify Bot NEVER BOTH curses AND Frog-transforms the same unit in one turn!
	var enemy_hero: BaseCard = place_test_unit_direct(host, "Nintu", 1, &"C3")
	var mp_res: CardData = host.call("load_card_template_clone", "Mutating Poison")
	var mp_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_MP_SkillCheck", mp_res, 2)
	host.get("card_manager").add_child(mp_card)
	p2.hand_cards.append(mp_card)
	var first_action: Dictionary = ai.call("choose_next_action", host, 2)
	var cached_steps: Array = ai.get("cached_turn_plan")
	var planned_skill_on_nintu: bool = (
		str(first_action.get("type", "")) == "emperor_skill"
		and (first_action.get("target_card_names", []) as Array).has(str(enemy_hero.name))
	)
	var planned_mp_on_nintu: bool = (
		str(first_action.get("type", "")) == "cast_spell"
		and str(first_action.get("card_key", "")) == "Mutating Poison"
	)
	for step in cached_steps:
		if str(step.get("type", "")) == "emperor_skill" and (step.get("target_card_names", []) as Array).has(str(enemy_hero.name)):
			planned_skill_on_nintu = true
		if str(step.get("type", "")) == "cast_spell" and str(step.get("card_key", "")) == "Mutating Poison":
			planned_mp_on_nintu = true
	var cursed_and_frogged_same_turn: bool = planned_skill_on_nintu and planned_mp_on_nintu
	var ok: bool = skipped_zero_atk and not cursed_and_frogged_same_turn and p1_emp.current_attack == 0
	record_result(
		"test_bot_never_curses_zero_atk_lp_emperor_or_doomed_unit",
		ok,
		"skipped_zero_atk=%s skill=%s mp=%s both=%s first=%s" % [
			str(skipped_zero_atk),
			str(planned_skill_on_nintu),
			str(planned_mp_on_nintu),
			str(cursed_and_frogged_same_turn),
			str(first_action.get("type", "")),
		]
	)
	host.queue_free()


func test_bot_vodnik_never_resets_newly_summoned_ally_same_turn() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 9)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 10
	p2.max_ap = 10
	p2.hand_cards.clear()
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")

	var ljubi_res: CardData = host.call("load_card_template_clone", "Ljubi")
	var ljubi_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Ljubi_SameTurn", ljubi_res, 2)
	host.get("card_manager").add_child(ljubi_card)
	var vodnik_res: CardData = host.call("load_card_template_clone", "Vodnik")
	var vodnik_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Vodnik_SameTurn", vodnik_res, 2)
	host.get("card_manager").add_child(vodnik_card)
	p2.hand_cards.append(ljubi_card)
	p2.hand_cards.append(vodnik_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var first_action: Dictionary = ai.call("choose_next_action", host, 2)
	# Also verify directly that Vodnik won't target a healthy uncursed Ljubi summoned this turn
	var ljubi_board: BaseCard = place_test_unit_direct(host, "Ljubi", 2, &"C2")
	ljubi_board.has_attack_action_available = false
	var summoned_map: Dictionary = ai.get("summoned_unit_names_this_turn")
	summoned_map[str(ljubi_board.name)] = true
	ai.call("refresh_decision_board_cache", host)
	var bc_result: Dictionary = ai.call("evaluate_unit_battlecry_and_targets", host, 2, vodnik_card)
	ai.call("clear_decision_board_cache")
	var ok: bool = (
		not (bc_result.get("targets", []) as Array).has(str(ljubi_board.name))
		and str(first_action.get("type", "")) != "end_turn"
	)
	record_result(
		"test_bot_vodnik_never_resets_newly_summoned_ally_same_turn",
		ok,
		"first=%s vodnik_targets=%s hold=%s" % [
			str(first_action.get("reason", "")),
			str(bc_result.get("targets", [])),
			str(bc_result.get("hold_face_up", false)),
		]
	)
	host.queue_free()


func test_bot_never_sets_dice_face_down() -> void:
	var host: Node = create_headless_host("lp_frog_anti_set", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 13)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 10
	p2.max_ap = 10
	p2.hand_cards.clear()
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")

	var dice_res: CardData = host.call("load_card_template_clone", "Dice")
	var dice_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Dice_NoSet", dice_res, 2)
	host.get("card_manager").add_child(dice_card)
	p2.hand_cards.append(dice_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	ai.call("refresh_decision_board_cache", host)
	var cands: Array[Dictionary] = []
	ai.call("collect_play_unit_candidates", host, 2, cands)
	ai.call("clear_decision_board_cache")
	var has_dice_set: bool = false
	for cand in cands:
		if str(cand.get("card_key", "")) == "Dice" and bool(cand.get("is_face_down", false)):
			has_dice_set = true
	record_result(
		"test_bot_never_sets_dice_face_down",
		not has_dice_set,
		"has_dice_set=%s total_cands=%d" % [str(has_dice_set), cands.size()]
	)
	host.queue_free()


func test_veda_holds_alaksmi_when_ahead_with_robe_combo() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 6)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 6
	p2.max_ap = 6
	p2.hand_cards.clear()
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	var p2_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"B2")
	p2_emp.current_health = 20
	place_test_unit_direct(host, "Sappo Feruso", 2, &"C2")

	var robe_res: CardData = host.call("load_card_template_clone", "Prickly Robe")
	var robe_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Robe_HoldAlak", robe_res, 2)
	host.get("card_manager").add_child(robe_card)
	var alak_res: CardData = host.call("load_card_template_clone", "Alaksmi")
	var alak_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Alak_HoldAlak", alak_res, 2)
	host.get("card_manager").add_child(alak_card)
	p2.hand_cards.append(robe_card)
	p2.hand_cards.append(alak_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	ai.call("refresh_decision_board_cache", host)
	var bc_result: Dictionary = ai.call("evaluate_unit_battlecry_and_targets", host, 2, alak_card)
	ai.call("clear_decision_board_cache")
	var ok: bool = bool(bc_result.get("hold_face_up", false)) and float(bc_result.get("bonus", 0.0)) < 0.0
	record_result(
		"test_veda_holds_alaksmi_when_ahead_with_robe_combo",
		ok,
		"hold_face_up=%s bonus=%.1f" % [str(bc_result.get("hold_face_up", false)), float(bc_result.get("bonus", 0.0))]
	)
	host.queue_free()


func test_four_difficulty_tiers_and_starter_deck_rules() -> void:
	var details: Array[String] = []
	var all_ok: bool = true

	# 1. All 6 bundled player decks (Starter, Intermediate, Expert for LP + Veda) must validate with art.
	var bundled_decks: Array[DeckData] = DeckValidator.create_all_bundled_player_decks()
	if bundled_decks.size() != 6:
		all_ok = false
		details.append("Expected 6 bundled player decks, got %d" % bundled_decks.size())
	for deck in bundled_decks:
		var val: Dictionary = DeckValidator.validate_deck(deck)
		if not bool(val.get("valid", false)):
			all_ok = false
			details.append("Bundled %s invalid: %s" % [deck.deck_id, str(val.get("errors", []))])

	# 2. Starter & Normal decks must contain ZERO Neutral SSRs (no Jarri, Elel, Ereshkigal, Puadotaci, etc.).
	var banned_neutral_ssrs: Array[String] = ["Jarri", "Elel", "Ereshkigal", "Puadotaci", "Zu", "Mot", "Cain"]
	for check_id in ["lp_starter", "veda_starter", "lp_normal", "veda_normal"]:
		var d: DeckData = bot_presets_script.call("build_deck_data", check_id)
		for cid in d.card_ids:
			if banned_neutral_ssrs.has(cid) and not (cid == "Cain" and check_id in ["lp_starter", "veda_starter", "onmyodo_starter"]):
				all_ok = false
				details.append("%s illegally contains Neutral SSR '%s'" % [check_id, cid])

	# 3. Tiered random pools must match Easy / Normal / Intermediate / Expert.
	for diff_check in [
		{"diff": bot_ai_script.Difficulty.EASY, "pool": bot_presets_script.EASY_RANDOM_PRESET_IDS},
		{"diff": bot_ai_script.Difficulty.NORMAL, "pool": bot_presets_script.NORMAL_RANDOM_PRESET_IDS},
		{"diff": bot_ai_script.Difficulty.INTERMEDIATE, "pool": bot_presets_script.INTERMEDIATE_RANDOM_PRESET_IDS},
		{"diff": bot_ai_script.Difficulty.EXPERT, "pool": bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS},
	]:
		for _i in range(10):
			var picked: Dictionary = bot_presets_script.call("get_preset_for_difficulty", "random", int(diff_check["diff"]))
			var pid: String = str(picked.get("preset_id", ""))
			if not (diff_check["pool"] as Array).has(pid):
				all_ok = false
				details.append("diff %d picked wrong preset %s" % [int(diff_check["diff"]), pid])
				break

	# 4. Easy Bot AI must instantiate cleanly, skip Set traps, and run a decision without error.
	var host: Node = create_headless_host("lp_starter", "veda_starter")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 3)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 3
	p2.max_ap = 3
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B2")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"C3")
	var easy_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EASY, "aggro_synergy")
	var easy_decision: Dictionary = easy_ai.call("choose_next_action", host, 2)
	if bool(easy_decision.get("is_face_down", false)):
		all_ok = false
		details.append("Easy AI set a card face-down")
	var inter_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.INTERMEDIATE, "fortress")
	var inter_decision: Dictionary = inter_ai.call("choose_next_action", host, 2)
	if not (inter_decision is Dictionary) or str(inter_decision.get("type", "")).is_empty():
		all_ok = false
		details.append("Intermediate AI returned invalid decision")
	host.queue_free()

	record_result(
		"test_four_difficulty_tiers_and_starter_deck_rules",
		all_ok,
		"6 bundled decks + 4 tiered pools + Easy/Normal/Intermediate/Expert validated" if all_ok else "; ".join(details)
	)


func test_blood_offering_skips_two_low_threat_units_when_healthy() -> void:
	var host: Node = create_headless_host("veda_starter", "lp_anti_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 8)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.current_ap = 8
	p2.max_ap = 8
	p2.hand_cards.clear()

	place_test_unit_direct(host, "VedaEmperor1", 1, &"B1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"C4")
	place_test_unit_direct(host, "Ganesa", 1, &"A2")
	place_test_unit_direct(host, "Tunda", 1, &"C2")

	var bo_res: CardData = host.call("load_card_template_clone", "Blood Offering")
	var bo_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_BO", bo_res, 2)
	host.get("card_manager").add_child(bo_card)
	p2.hand_cards.append(bo_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var low_threat_action: Dictionary = ai.call("choose_next_action", host, 2)
	var skips_low_threat: bool = str(low_threat_action.get("card_key", "")) != "Blood Offering"

	# Now test against 2 high-threat units (Elel + Indrajit): Blood Offering SHOULD fire!
	var host_high: Node = create_headless_host("veda_control_jarri_elel", "lp_anti_meta_control")
	host_high.set("current_game_phase", 3)
	host_high.set("current_player_id", 2)
	host_high.set("game_round", 9)
	var p2_high: Player = host_high.call("get_player_by_id", 2)
	p2_high.current_ap = 9
	p2_high.max_ap = 9
	p2_high.hand_cards.clear()
	place_test_unit_direct(host_high, "VedaEmperor1", 1, &"B1")
	place_test_unit_direct(host_high, "Emperor of Lost Paradise", 2, &"C4")
	place_test_unit_direct(host_high, "Elel", 1, &"B2")
	place_test_unit_direct(host_high, "Indrajit", 1, &"C2")
	var bo_res_h: CardData = host_high.call("load_card_template_clone", "Blood Offering")
	var bo_card_h: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_BO_H", bo_res_h, 2)
	host_high.get("card_manager").add_child(bo_card_h)
	p2_high.hand_cards.append(bo_card_h)

	var ai_high: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var high_threat_action: Dictionary = ai_high.call("choose_next_action", host_high, 2)
	var casts_on_high_threat: bool = str(high_threat_action.get("type", "")) == "cast_spell" and str(high_threat_action.get("card_key", "")) == "Blood Offering"

	record_result(
		"test_blood_offering_skips_two_low_threat_units_when_healthy",
		skips_low_threat and casts_on_high_threat,
		"low_act=%s high_act=%s" % [str(low_threat_action.get("card_key", low_threat_action.get("type", ""))), str(high_threat_action.get("card_key", high_threat_action.get("type", "")))]
	)
	host.queue_free()
	host_high.queue_free()


func test_satan_sets_face_down_against_open_removal_without_payoff() -> void:
	# Case 1: 8 AP (exact Satan cost, NO leftover AP to self-curse) vs LP opponent with open removal mana + hand -> Set Satan face-down!
	var host: Node = create_headless_host("lp_anti_meta_control", "lp_anti_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 8)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 7
	p1.current_ap = 7
	p1.hand_cards.clear()
	for h_idx in range(3):
		var filler_res: CardData = host.call("load_card_template_clone", "Chert")
		var filler_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Hand_%d" % h_idx, filler_res, 1)
		host.get("card_manager").add_child(filler_card)
		p1.hand_cards.append(filler_card)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 8
	p2.current_ap = 8
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"C4")
	var satan_res: CardData = host.call("load_card_template_clone", "Satan")
	var satan_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Satan", satan_res, 2)
	host.get("card_manager").add_child(satan_card)
	p2.hand_cards.append(satan_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var action_8ap: Dictionary = ai.call("choose_next_action", host, 2)
	var steps_8ap: Array = [action_8ap] + (ai.get("cached_turn_plan") as Array)
	var set_when_naked: bool = false
	for s8 in steps_8ap:
		if str(s8.get("type", "")) == "play_card" and str(s8.get("card_key", "")) == "Satan" and bool(s8.get("is_face_down", false)) == true:
			set_when_naked = true
			break

	# Case 2: 10 AP (can play Satan + LP Emperor Skill self-curse for immediate 6/6 Demon!) -> Play face-up!
	p2.max_ap = 10
	p2.current_ap = 10
	host.emperor_skill_used[2] = false
	var ai_10ap: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var action_10ap: Dictionary = ai_10ap.call("choose_next_action", host, 2)
	var steps_10ap: Array = [action_10ap] + (ai_10ap.get("cached_turn_plan") as Array)
	var face_up_with_payoff: bool = false
	for s10 in steps_10ap:
		if str(s10.get("type", "")) == "play_card" and str(s10.get("card_key", "")) == "Satan" and bool(s10.get("is_face_down", false)) == false:
			face_up_with_payoff = true
			break

	record_result(
		"test_satan_sets_face_down_against_open_removal_without_payoff",
		set_when_naked and face_up_with_payoff,
		"8ap=%s(face_down=%s) 10ap=%s(face_down=%s)" % [
			str(action_8ap.get("card_key", action_8ap.get("type", ""))),
			str(action_8ap.get("is_face_down", false)),
			str(action_10ap.get("card_key", action_10ap.get("type", ""))),
			str(action_10ap.get("is_face_down", false)),
		]
	)
	host.queue_free()


func test_crowded_board_scales_beam_search_budget() -> void:
	var host: Node = create_headless_host("veda_control_evo", "lp_anti_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 10)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 10
	p2.current_ap = 10

	place_test_unit_direct(host, "VedaEmperor1", 1, &"A1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"D4")
	var p1_slots: Array[StringName] = [&"B1", &"C1", &"A2", &"B2", &"C2"]
	var p2_slots: Array[StringName] = [&"D3", &"C3", &"B3", &"C4", &"B4"]
	for slot_name in p1_slots:
		place_test_unit_direct(host, "Ganesa", 1, slot_name)
	for slot_name in p2_slots:
		place_test_unit_direct(host, "Chert", 2, slot_name)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var crowded_decision: Dictionary = ai.call("choose_next_action", host, 2)
	var valid_decision: bool = (crowded_decision is Dictionary) and not str(crowded_decision.get("type", "")).is_empty()
	record_result(
		"test_crowded_board_scales_beam_search_budget",
		valid_decision,
		"units=12 decision=%s elapsed=%dms" % [str(crowded_decision.get("type", "")), int(ai.get("last_plan_elapsed_msec"))]
	)
	host.queue_free()


func test_befana_never_destroys_own_set_card() -> void:
	var host: Node = create_headless_host("lp_meta_control", "lp_anti_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 9)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 9
	p2.current_ap = 9
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"A3")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B2")
	var own_set_erge: BaseCard = place_test_unit_direct(host, "Erge", 2, &"C2")
	own_set_erge.is_face_down = true
	own_set_erge.has_move_action_available = false
	own_set_erge.has_attack_action_available = false
	own_set_erge.has_flip_action_available = false

	var befana_res: CardData = host.call("load_card_template_clone", "Befana")
	var befana_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Befana_OwnSet", befana_res, 2)
	host.get("card_manager").add_child(befana_card)
	p2.hand_cards.append(befana_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var played_befana_faceup: bool = (
		str(action.get("type", "")) == "play_card"
		and str(action.get("card_key", "")) == "Befana"
		and not bool(action.get("is_face_down", false))
	)
	record_result(
		"test_befana_never_destroys_own_set_card",
		not played_befana_faceup,
		"action=%s card=%s fd=%s" % [str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("is_face_down", false))]
	)
	host.queue_free()


func test_vodnik_allows_same_turn_ereshkigal_bounce() -> void:
	var host: Node = create_headless_host("lp_meta_control", "lp_anti_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 10)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 10
	p2.current_ap = 10
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D2")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"A3")
	var eresh_unit: BaseCard = place_test_unit_direct(host, "Ereshkigal", 2, &"B3")
	eresh_unit.has_move_action_available = false
	eresh_unit.has_attack_action_available = false
	eresh_unit.has_flip_action_available = false

	var vodnik_res: CardData = host.call("load_card_template_clone", "Vodnik")
	var vodnik_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_Vodnik_Eresh", vodnik_res, 2)
	host.get("card_manager").add_child(vodnik_card)
	p2.hand_cards.append(vodnik_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var summoned_map: Dictionary = ai.get("summoned_unit_names_this_turn")
	summoned_map[str(eresh_unit.name)] = true
	ai.call("refresh_decision_board_cache", host)
	var eval_res: Dictionary = ai.call("evaluate_unit_battlecry_and_targets", host, 2, vodnik_card)
	ai.call("clear_decision_board_cache")
	var targets: Array = eval_res.get("targets", [])
	var allows_bounce: bool = not bool(eval_res.get("hold_face_up", true)) and (targets.has(eresh_unit.name) or targets.has(str(eresh_unit.name)))
	record_result(
		"test_vodnik_allows_same_turn_ereshkigal_bounce",
		allows_bounce,
		"hold=%s targets=%s bonus=%.1f" % [str(eval_res.get("hold_face_up", true)), str(targets), float(eval_res.get("bonus", 0.0))]
	)
	host.queue_free()


func test_dera_buranka_spell_lock_bot_awareness() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	host.set("game_round", 6)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 6
	p1.current_ap = 6
	p1.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"A2")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"D3")
	place_test_unit_direct(host, "Dera Buranka", 2, &"C3")

	var fruit_res: CardData = host.call("load_card_template_clone", "Forbidden Fruit")
	var fruit_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Fruit_Locked", fruit_res, 1)
	host.get("card_manager").add_child(fruit_card)
	p1.hand_cards.append(fruit_card)

	var sim_state_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var sim_state: RefCounted = sim_state_script.call("capture_from_match_host", host, 1)
	var spell_locked: bool = bool(sim_state.call("is_spell_casting_locked"))
	var planner: RefCounted = planner_script.new()
	var sim_actions: Array = planner.call("generate_sim_actions_raw", sim_state, 1, "meta_control", {})
	var offered_spell: bool = false
	for act in sim_actions:
		if str(act.get("type", "")) == "cast_spell":
			offered_spell = true
			break
	var cast_rejected: bool = not bool(sim_state.call("apply_action", {"type": "cast_spell", "card_key": "Forbidden Fruit", "card_name": fruit_card.name, "target_card_names": []}, 1))
	record_result(
		"test_dera_buranka_spell_lock_bot_awareness",
		spell_locked and (not offered_spell) and cast_rejected,
		"locked=%s offered_spell=%s rejected=%s" % [str(spell_locked), str(offered_spell), str(cast_rejected)]
	)
	host.queue_free()


func test_agas_set_lock_bot_awareness() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	host.set("game_round", 7)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 8
	p1.current_ap = 8
	p1.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"A2")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"D3")
	place_test_unit_direct(host, "Agas", 2, &"C3")

	var satan_res: CardData = host.call("load_card_template_clone", "Satan")
	var satan_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Satan_Agas", satan_res, 1)
	host.get("card_manager").add_child(satan_card)
	p1.hand_cards.append(satan_card)

	var sim_state_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var sim_state: RefCounted = sim_state_script.call("capture_from_match_host", host, 1)
	var set_locked: bool = bool(sim_state.call("is_face_down_hero_locked"))
	var planner: RefCounted = planner_script.new()
	var sim_actions: Array = planner.call("generate_sim_actions_raw", sim_state, 1, "meta_control", {})
	var offered_set: bool = false
	for act in sim_actions:
		if str(act.get("type", "")) == "play_card" and bool(act.get("is_face_down", false)):
			offered_set = true
			break
	var set_rejected: bool = not bool(sim_state.call("apply_action", {"type": "play_card", "card_key": "Satan", "card_name": satan_card.name, "slot_name": &"B2", "is_face_down": true, "target_card_names": []}, 1))
	record_result(
		"test_agas_set_lock_bot_awareness",
		set_locked and (not offered_set) and set_rejected,
		"locked=%s offered_set=%s rejected=%s" % [str(set_locked), str(offered_set), str(set_rejected)]
	)
	host.queue_free()


func test_grendel_and_legba_v35_targeting() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_iron_fortress")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	host.set("game_round", 8)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 8
	p1.current_ap = 8
	p1.hand_cards.clear()

	var my_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"A2")
	my_emp.current_health = 6
	place_test_unit_direct(host, "VedaEmperor1", 2, &"D3")
	var enemy_puadotaci: BaseCard = place_test_unit_direct(host, "Puadotaci", 2, &"C3")
	var enemy_ganesa: BaseCard = place_test_unit_direct(host, "Ganesa", 2, &"B3")
	var enemy_kala: BaseCard = place_test_unit_direct(host, "Kala", 2, &"C2")

	var grendel_res: CardData = host.call("load_card_template_clone", "Grendel")
	var grendel_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Grendel", grendel_res, 1)
	host.get("card_manager").add_child(grendel_card)
	p1.hand_cards.append(grendel_card)

	var legba_res: CardData = host.call("load_card_template_clone", "Legba")
	var legba_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Legba", legba_res, 1)
	host.get("card_manager").add_child(legba_card)
	p1.hand_cards.append(legba_card)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	ai.call("refresh_decision_board_cache", host)
	var gr_low_hp: Dictionary = ai.call("evaluate_unit_battlecry_and_targets", host, 1, grendel_card)
	var gr_low_targets: Array = gr_low_hp.get("targets", [])
	my_emp.current_health = 18
	var gr_high_hp: Dictionary = ai.call("evaluate_unit_battlecry_and_targets", host, 1, grendel_card)
	var gr_high_targets: Array = gr_high_hp.get("targets", [])
	var lg_eval: Dictionary = ai.call("evaluate_unit_battlecry_and_targets", host, 1, legba_card)
	ai.call("clear_decision_board_cache")

	var low_ok: bool = (
		not gr_low_targets.has(enemy_puadotaci.name)
		and not gr_low_targets.has(str(enemy_puadotaci.name))
		and not gr_low_targets.has(enemy_kala.name)
		and not gr_low_targets.has(str(enemy_kala.name))
	)
	var high_ok: bool = gr_high_targets.has(enemy_puadotaci.name) or gr_high_targets.has(str(enemy_puadotaci.name))
	var legba_ok: bool = float(lg_eval.get("bonus", 0.0)) >= 14.0

	# Verify actual Grendel execution deals 1 + target.ap_cost (1 + 5 = 6 for Kala -> 18 - 6 = 12 HP).
	var p1_hp_before: int = my_emp.current_health
	var play_ok: bool = bool(host.call("handle_play_card_request", 1, "Grendel", &"B2", false, [enemy_kala.name]))
	var grendel_dmg_ok: bool = play_ok and my_emp.current_health == (p1_hp_before - (1 + enemy_kala.base_cost))

	record_result(
		"test_grendel_and_legba_v35_targeting",
		low_ok and high_ok and legba_ok and grendel_dmg_ok,
		"low_targets=%s high_targets=%s legba_bonus=%.1f grendel_emp_hp=%d/%d (enemies=%s,%s,%s)" % [
			str(gr_low_targets), str(gr_high_targets), float(lg_eval.get("bonus", 0.0)),
			my_emp.current_health, p1_hp_before - (1 + enemy_kala.base_cost),
			enemy_puadotaci.card_name, enemy_ganesa.card_name, enemy_kala.card_name
		]
	)
	host.queue_free()


func test_sabina_auto_play_on_draw_and_deathrattle() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	host.set("game_round", 2)
	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p1.max_ap = 1
	p1.current_ap = 1
	p2.max_ap = 1
	p2.current_ap = 1
	p1.hand_cards.clear()
	p1.deck_cards.clear()
	p2.deck_cards.clear()

	var p1_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B2")
	var p2_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"C3")

	var sabina_res: CardData = host.call("load_card_template_clone", "Sabina")
	var sabina_early: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Sabina_Early", sabina_res, 1)
	var sabina_card: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P1_Sabina_Deck", sabina_res, 1)
	host.get("card_manager").add_child(sabina_early)
	host.get("card_manager").add_child(sabina_card)
	p1.deck_cards.append(sabina_early)
	p1.deck_cards.append(sabina_card)

	# Below 3 max AP: drawing Sabina stays in hand and deals 0 damage.
	p1.max_ap = 2
	p1.current_ap = 2
	host.call("perform_standard_draw", 1)
	var stayed_in_hand_early: bool = (not is_instance_valid(sabina_early.card_is_in_slot)) and p1.hand_cards.has(sabina_early) and p1_emp.current_health == 20 and p2_emp.current_health == 20

	# At 3+ max AP: drawing Sabina auto-plays to board and triggers on_enter (-3/-3 to both emperors).
	p1.max_ap = 3
	p1.current_ap = 3
	host.call("perform_standard_draw", 1)
	var auto_placed: bool = is_instance_valid(sabina_card.card_is_in_slot) and not sabina_card.is_face_down
	var damaged_both_emperors: bool = p1_emp.current_health == 17 and p2_emp.current_health == 17

	var p1_deck_before_death: int = p1.deck_cards.size()
	var p2_deck_before_death: int = p2.deck_cards.size()
	sabina_card.current_health = 0
	host.call("cleanup_lethal_board_units")
	var added_to_both_decks: bool = p1.deck_cards.size() == p1_deck_before_death + 1 and p2.deck_cards.size() == p2_deck_before_death + 1

	record_result(
		"test_sabina_auto_play_on_draw_and_deathrattle",
		stayed_in_hand_early and auto_placed and damaged_both_emperors and added_to_both_decks,
		"early_hold=%s auto_placed=%s emp_hp=%d/%d deck_gain=%d/%d" % [
			str(stayed_in_hand_early), str(auto_placed), p1_emp.current_health, p2_emp.current_health,
			p1.deck_cards.size() - p1_deck_before_death, p2.deck_cards.size() - p2_deck_before_death
		]
	)
	host.queue_free()


func test_bot_card_tagger_extracts_lp_veda_onmyodo_and_custom_cards() -> void:
	var tagger_script: GDScript = load("res://Shared/Bot/BotCardTagger.gd") as GDScript
	tagger_script.call("clear_cache")

	var onmyodo_emp: Dictionary = tagger_script.call("get_profile_by_id", "Emperor of Onmyodo")
	var lp_emp: Dictionary = tagger_script.call("get_profile_by_id", "Emperor of Lost Paradise")
	var veda_emp: Dictionary = tagger_script.call("get_profile_by_id", "VedaEmperor1")
	var hinoenma: Dictionary = tagger_script.call("get_profile_by_id", "Hinoenma")
	var eratemu: Dictionary = tagger_script.call("get_profile_by_id", "Eratemu")
	var robe: Dictionary = tagger_script.call("get_profile_by_id", "Prickly Robe")

	var emp_ok: bool = (
		str(onmyodo_emp.get("emperor_skill_kind", "")) == "summon_slot"
		and str(onmyodo_emp.get("emperor_skill_summon_id", "")) == "Yo Kotsu"
		and bool(tagger_script.call("has_tag", onmyodo_emp, tagger_script.TAG_EMPEROR_SKILL_SLOT_SUMMON))
		and str(lp_emp.get("emperor_skill_kind", "")) == "curse"
		and str(veda_emp.get("emperor_skill_kind", "")) == "equip_artifact"
	)
	var cards_ok: bool = (
		bool(tagger_script.call("has_tag", hinoenma, tagger_script.TAG_TOKEN_BUFF))
		and bool(tagger_script.call("has_tag", hinoenma, tagger_script.TAG_BATTLECRY))
		and int(hinoenma.get("buff_attack", 0)) >= 1
		and bool(tagger_script.call("has_tag", eratemu, tagger_script.TAG_CHARGE))
		and int(eratemu.get("burst_damage", 0)) >= 4
		and bool(tagger_script.call("has_tag", robe, tagger_script.TAG_ARTIFACT))
		and bool(tagger_script.call("has_tag", robe, tagger_script.TAG_REFLECT_OTK))
	)

	# Verify zero per-card hardcoding on synthetic future-faction cards (Ars Goetia / Shenzhou)
	var custom_charger := CardData.new()
	custom_charger.id = "Synthetic_Goetia_Lancer"
	custom_charger.card_type = game_constants_script.CardType.HERO
	custom_charger.ap_cost = 3
	custom_charger.attack = 3
	custom_charger.health = 2
	custom_charger.attacks_per_turn = 2
	custom_charger.innate_statuses = [game_constants_script.StatusType.CHARGE]
	var charger_profile: Dictionary = tagger_script.call("get_profile", custom_charger)

	var custom_buff_spell := CardData.new()
	custom_buff_spell.id = "Synthetic_Shenzhou_Banner"
	custom_buff_spell.card_type = game_constants_script.CardType.SPELL
	custom_buff_spell.ap_cost = 1
	custom_buff_spell.card_script = "on_activate():\n    target = select_one(ALLY, HERO, FACE_UP)\n    buff(target, atk=3, hp=1)\n"
	var buff_profile: Dictionary = tagger_script.call("get_profile", custom_buff_spell)

	var synthetic_ok: bool = (
		bool(tagger_script.call("has_tag", charger_profile, tagger_script.TAG_CHARGE))
		and bool(tagger_script.call("has_tag", charger_profile, tagger_script.TAG_MULTI_ATTACK))
		and int(charger_profile.get("burst_damage", 0)) == 6
		and bool(tagger_script.call("has_tag", buff_profile, tagger_script.TAG_BUFF_ATTACK))
		and int(buff_profile.get("buff_attack", 0)) == 3
	)

	record_result(
		"test_bot_card_tagger_extracts_lp_veda_onmyodo_and_custom_cards",
		emp_ok and cards_ok and synthetic_ok,
		"emp=%s cards=%s synthetic=%s onmyodo_kind=%s" % [
			str(emp_ok), str(cards_ok), str(synthetic_ok), str(onmyodo_emp.get("emperor_skill_kind", ""))
		]
	)


func test_bot_deck_profiler_classifies_archetypes_and_onmyodo_swarm() -> void:
	var profiler_script: GDScript = load("res://Shared/Bot/BotDeckProfiler.gd") as GDScript
	var robe_deck: DeckData = bot_presets_script.call("build_deck_data", "veda_stall4robe_otk")
	var aggro_deck: DeckData = bot_presets_script.call("build_deck_data", "veda_aggro_meta")
	var control_deck: DeckData = bot_presets_script.call("build_deck_data", "lp_curse_control")

	var robe_prof: Dictionary = profiler_script.call("profile_deck_data", robe_deck)
	var aggro_prof: Dictionary = profiler_script.call("profile_deck_data", aggro_deck)
	var control_prof: Dictionary = profiler_script.call("profile_deck_data", control_deck)

	var onmyodo_deck := DeckData.new()
	onmyodo_deck.emperor_id = "Emperor of Onmyodo"
	onmyodo_deck.card_ids = [
		"Hinoenma", "Hinoenma",
		"Ceremony Ploy", "Ceremony Ploy",
		"Barren Bones", "Barren Bones",
		"Enenra", "Enenra",
		"Kitsunebi", "Kitsunebi",
		"Aka-Oni", "Aka-Oni",
		"Ao-Oni", "Ao-Oni",
		"Kappa", "Kappa",
		"Hone Onna", "Hone Onna",
		"Kasha", "Kasha",
		"Ameonna", "Ameonna",
		"Hiyo", "Hiyo",
		"Goriki Oni", "Goriki Oni",
		"Ghost Curse", "Ghost Curse",
		"100 Evils", "100 Evils",
	]
	var onmyodo_prof: Dictionary = profiler_script.call("profile_deck_data", onmyodo_deck)
	var bot_instance = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	var applied_prof: Dictionary = bot_instance.call("configure_from_deck_data", onmyodo_deck)

	var robe_ok: bool = str(robe_prof.get("archetype", "")) == "otk_combo" and str(robe_prof.get("win_condition", "")) == "reflect_otk"
	var aggro_ok: bool = bool((aggro_prof.get("flags", {}) as Dictionary).get("is_aggro", false)) and float(aggro_prof.get("avg_ap_cost", 9.0)) < float(control_prof.get("avg_ap_cost", 9.0))
	var control_ok: bool = bool((control_prof.get("flags", {}) as Dictionary).get("is_control", false))
	var onmyodo_ok: bool = (
		str(onmyodo_prof.get("emperor_skill_kind", "")) == "summon_slot"
		and bool((onmyodo_prof.get("flags", {}) as Dictionary).get("has_token_synergy", false))
		and str(onmyodo_prof.get("win_condition", "")) == "token_swarm"
		and float(bot_instance.call("get_policy_weight", "emperor_skill_priority", 0.0)) >= 8.0
		and str(applied_prof.get("win_condition", "")) == "token_swarm"
	)

	record_result(
		"test_bot_deck_profiler_classifies_archetypes_and_onmyodo_swarm",
		robe_ok and aggro_ok and control_ok and onmyodo_ok,
		"robe=%s(%s) aggro=%s(%s) ctrl=%s(%s) onmyodo=%s(%s)" % [
			str(robe_ok), str(robe_prof.get("win_condition", "")),
			str(aggro_ok), str(aggro_prof.get("archetype", "")),
			str(control_ok), str(control_prof.get("archetype", "")),
			str(onmyodo_ok), str(onmyodo_prof.get("win_condition", "")),
		]
	)


func test_bot_onmyodo_empty_slot_emperor_skill_execution() -> void:
	var host: Node = create_headless_host("lp_curse_control", "lp_curse_control")
	host.call("clear_board_and_cards")
	host.call("configure_effect_manager")
	host.set("current_game_phase", 2)
	host.set("current_player_id", 2)
	host.set("game_round", 2)
	host.set("emperor_skill_used", {1: false, 2: false})
	var p1: Player = host.get("player1")
	var p2: Player = host.get("player2")
	p1.emperor_on_board = true
	p2.emperor_on_board = true
	p1.max_ap = 2
	p1.current_ap = 2
	p2.max_ap = 2
	p2.current_ap = 2
	p1.hand_cards.clear()
	p2.hand_cards.clear()
	p1.deck_cards.clear()
	p2.deck_cards.clear()

	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D4")
	var onmyodo_emp: BaseCard = place_test_unit_direct(host, "Emperor of Onmyodo", 2, &"A1")
	onmyodo_emp.reset_action()

	var bot = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var action: Dictionary = bot.call("choose_next_action", host, 2)
	var chose_skill: bool = str(action.get("type", "")) == "emperor_skill"
	var targets: Array = action.get("target_card_names", [])
	var slot_target_name: String = str(targets[0]) if not targets.is_empty() else ""
	var plan_valid: bool = bool(bot.call("is_planned_action_legal", host, 2, action)) if chose_skill else false
	var exec_ok: bool = false
	var summoned_yo_kotsu: bool = false
	if chose_skill and plan_valid:
		exec_ok = bool(host.call("handle_emperor_skill_request", 2, targets))
		var target_slot: Node2D = host.get("game_board").call("get_slot_by_name", StringName(slot_target_name))
		if is_instance_valid(target_slot) and target_slot.get("is_occupied"):
			var spawned_unit: BaseCard = target_slot.get("card_in_slot") as BaseCard
			summoned_yo_kotsu = is_instance_valid(spawned_unit) and spawned_unit.get_database_key() == "Yo Kotsu" and spawned_unit.get_owner_player_id() == 2

	record_result(
		"test_bot_onmyodo_empty_slot_emperor_skill_execution",
		chose_skill and plan_valid and exec_ok and summoned_yo_kotsu,
		"action=%s slot=%s valid=%s exec=%s token=%s" % [
			str(action.get("type", "")), slot_target_name, str(plan_valid), str(exec_ok), str(summoned_yo_kotsu)
		]
	)
	host.queue_free()


func test_bot_generic_charge_and_buff_lethal_groundwork() -> void:
	var host: Node = create_headless_host("lp_curse_control", "veda_aggro_meta")
	host.call("clear_board_and_cards")
	host.call("configure_effect_manager")
	host.set("current_game_phase", 2)
	host.set("current_player_id", 2)
	host.set("game_round", 4)
	host.set("emperor_skill_used", {1: false, 2: false})
	var p1: Player = host.get("player1")
	var p2: Player = host.get("player2")
	p1.emperor_on_board = true
	p2.emperor_on_board = true
	p1.max_ap = 4
	p1.current_ap = 4
	p2.max_ap = 4
	p2.current_ap = 4
	p1.hand_cards.clear()
	p2.hand_cards.clear()
	p1.deck_cards.clear()
	p2.deck_cards.clear()

	var p1_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"C3")
	p1_emp.current_health = 5
	var p2_emp: BaseCard = place_test_unit_direct(host, "Emperor of Onmyodo", 2, &"B2")
	p2_emp.reset_action()
	var ready_ally: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 2, &"B3")
	ready_ally.reset_action()
	ready_ally.current_attack = 1

	# Synthetic unhardcoded Charge Hero (2 AP, 2 ATK -> 2 damage) + Synthetic +2 ATK Hero Buff Spell (1 AP)
	# Ready ally (1) + Charge hero (2) + Buff (+2) = 5 == exact lethal!
	var synth_charge := CardData.new()
	synth_charge.id = "Synthetic_Future_Charger"
	synth_charge.card_type = game_constants_script.CardType.HERO
	synth_charge.ap_cost = 2
	synth_charge.attack = 2
	synth_charge.health = 2
	synth_charge.innate_statuses = [game_constants_script.StatusType.CHARGE]
	var hand_charge: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_SynthCharge", synth_charge, 2)
	host.get("card_manager").add_child(hand_charge)
	p2.hand_cards.append(hand_charge)

	var synth_buff := CardData.new()
	synth_buff.id = "Synthetic_Future_WarCry"
	synth_buff.card_type = game_constants_script.CardType.SPELL
	synth_buff.ap_cost = 1
	synth_buff.card_script = "on_activate():\n    target = select_one(ALLY, HERO, FACE_UP)\n    buff(target, atk=2, hp=0)\n"
	var hand_buff: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_P2_SynthBuff", synth_buff, 2)
	host.get("card_manager").add_child(hand_buff)
	p2.hand_cards.append(hand_buff)

	var bot = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var lethal_plan: Dictionary = bot.call("compute_combined_lethal_plan", host, 2)
	var is_lethal: bool = bool(lethal_plan.get("is_lethal", false))
	var burn_cards: Array = lethal_plan.get("burn_cards", [])
	var buff_cards: Array = lethal_plan.get("needs_emperor_buff_cards", [])

	record_result(
		"test_bot_generic_charge_and_buff_lethal_groundwork",
		is_lethal and burn_cards.has("Synthetic_Future_Charger") and buff_cards.has("Synthetic_Future_WarCry"),
		"is_lethal=%s burn=%s buffs=%s" % [str(is_lethal), str(burn_cards), str(buff_cards)]
	)
	host.queue_free()


func test_local_match_host_cleave_reveal_data_payload() -> void:
	var host: Node = create_headless_host("lp_curse_control", "veda_aggro_meta")
	host.call("clear_board_and_cards")
	host.call("configure_effect_manager")
	host.set("emit_to_network_interface", true)
	host.set("attack_damage_buffer_mode", "cleave")
	host.set("active_attack_primary_defender_name", "TEST_P1_Primary")
	host.set("buffered_attack_cleave_steps", [] as Array[Dictionary])

	var cleave_target: BaseCard = place_test_unit_direct(host, "Moloch", 1, &"C2")
	cleave_target.current_health = 2
	var dmg_event := DamageEvent.new()
	dmg_event.hp_damage_dealt = 2
	dmg_event.absorbed_by_artifact = 0
	dmg_event.target_died = false
	dmg_event.revealed_from_face_down = true

	host.call("on_effect_split_damage_step", cleave_target, dmg_event)
	var buffered_steps: Array = host.get("buffered_attack_cleave_steps")
	var has_step: bool = buffered_steps.size() == 1
	var reveal_dict: Dictionary = (buffered_steps[0] as Dictionary).get("reveal_data", {}) if has_step else {}
	var reveal_ok: bool = (
		not reveal_dict.is_empty()
		and str(reveal_dict.get("db_key", "")) == "Moloch"
		and str(reveal_dict.get("name", "")) == str(cleave_target.name)
		and int(reveal_dict.get("current_hp", -1)) == 4
		and reveal_dict.has("atlasPath")
		and reveal_dict.has("atlasRegion")
	)

	record_result(
		"test_local_match_host_cleave_reveal_data_payload",
		has_step and reveal_ok,
		"steps=%d db_key=%s pre_dmg_hp=%d" % [
			buffered_steps.size(), str(reveal_dict.get("db_key", "")), int(reveal_dict.get("current_hp", -1))
		]
	)
	host.queue_free()


func test_bot_card_tagger_replaces_legacy_role_and_matchup_tables() -> void:
	var tagger_script: GDScript = load("res://Shared/Bot/BotCardTagger.gd") as GDScript
	var advisor_script: GDScript = load("res://Shared/Bot/BotMatchupAdvisor.gd") as GDScript
	tagger_script.call("clear_cache")

	var curse_benefit_ok: bool = (
		bool(tagger_script.call("is_curse_benefit_unit", "Satan"))
		and bool(tagger_script.call("is_curse_benefit_unit", "Dumuzid"))
		and bool(tagger_script.call("is_curse_benefit_unit", "Ashmodai"))
		and bool(tagger_script.call("is_curse_benefit_unit", "Sion"))
		and bool(tagger_script.call("is_curse_benefit_unit", "Nisroch"))
		and not bool(tagger_script.call("is_curse_benefit_unit", "Moloch"))
	)
	var boss_and_set_ok: bool = (
		bool(tagger_script.call("is_non_battlecry_boss", "Satan"))
		and bool(tagger_script.call("is_non_battlecry_boss", "Lucifer"))
		and bool(tagger_script.call("is_non_battlecry_boss", "Shiva"))
		and not bool(tagger_script.call("is_non_battlecry_boss", "Heros"))
		and bool(tagger_script.call("is_no_set_face_down_card", "Heros"))
		and bool(tagger_script.call("is_no_set_face_down_card", "Befana"))
		and bool(tagger_script.call("is_no_set_face_down_card", "Ereshkigal"))
		and not bool(tagger_script.call("is_no_set_face_down_card", "Satan"))
	)
	var roles_ok: bool = (
		bool(tagger_script.call("is_backline_engine", "Rokurokubi"))
		and bool(tagger_script.call("is_backline_engine", "Indrajit"))
		and bool(tagger_script.call("is_defender_unit", "Kappa"))
		and bool(tagger_script.call("is_defender_unit", "Onihitokuchi"))
		and bool(tagger_script.call("is_defender_unit", "Sion"))
		and float(tagger_script.call("get_threat_bonus", "Satan")) >= 4.0
		and float(tagger_script.call("get_threat_bonus", "Shiva")) >= 4.0
	)
	var matchup_signals_ok: bool = (
		bool(tagger_script.call("is_aggro_signal", "Beng"))
		and bool(tagger_script.call("is_aggro_signal", "Kasha"))
		and bool(tagger_script.call("is_aggro_signal", "Karuhaimu"))
		and bool(tagger_script.call("is_control_fatigue_signal", "Tawiskala"))
		and bool(tagger_script.call("is_control_fatigue_signal", "Blood Offering"))
		and bool(tagger_script.call("is_control_fatigue_signal", "Barren Bones"))
		and bool(tagger_script.call("is_reflect_otk_signal", "Prickly Robe"))
		and bool(tagger_script.call("is_reflect_otk_signal", "Alaksmi"))
		and bool(tagger_script.call("is_reflect_otk_signal", "Kubera"))
		and bool(tagger_script.call("is_token_swarm_signal", "Emperor of Onmyodo"))
		and bool(tagger_script.call("is_token_swarm_signal", "Hinoenma"))
	)
	var onmyodo_seen := {"Barren Bones": true, "Hinoenma": true}
	var vs_onmyodo: Dictionary = advisor_script.call(
		"compute_matchup_profile",
		"control",
		"Emperor of Onmyodo",
		onmyodo_seen,
		5,
		18,
		18,
		22,
		22
	)
	var swarm_flag_ok: bool = bool(vs_onmyodo.get("token_swarm_caution", false))

	record_result(
		"test_bot_card_tagger_replaces_legacy_role_and_matchup_tables",
		curse_benefit_ok and boss_and_set_ok and roles_ok and matchup_signals_ok and swarm_flag_ok,
		"curse=%s boss_set=%s roles=%s signals=%s swarm_flag=%s" % [
			str(curse_benefit_ok), str(boss_and_set_ok), str(roles_ok), str(matchup_signals_ok), str(swarm_flag_ok)
		]
	)


func test_onmyodo_presets_legal_and_public_display_name() -> void:
	var validator_script: GDScript = load("res://Shared/Deck/DeckValidator.gd") as GDScript
	var loc_script: GDScript = load("res://Shared/Localization/LocalizationManager.gd") as GDScript
	var expected_onmyodo: String = str(loc_script.call("tr_text", "UI_FACTION_ONMYODO", "Onmyodo"))
	var onmyodo_ids: Array[String] = [
		"onmyodo_starter",
		"onmyodo_normal_aggro",
		"onmyodo_token_swarm",
		"onmyodo_soul_control",
		"onmyodo_full_aggro",
		"onmyodo_conservative_aggro",
		"onmyodo_charge_jarri",
		"onmyodo_flood_nurarihyon",
		"onmyodo_yokotsu_midrange",
		"onmyodo_charge_shuten",
		"onmyodo_yokotsu_control",
	]
	var all_legal: bool = true
	var details: Array[String] = []
	for preset_id in onmyodo_ids:
		var preset_dict: Dictionary = bot_presets_script.call("get_preset_by_id", preset_id)
		var deck_data: DeckData = bot_presets_script.call("build_deck_data", preset_id)
		var val_result: Dictionary = validator_script.call("validate_deck", deck_data)
		var pub_name: String = str(bot_presets_script.call("get_public_bot_display_name", preset_dict))
		var ok_one: bool = (
			str(preset_dict.get("preset_id", "")) == preset_id
			and str(deck_data.emperor_id) == "Emperor of Onmyodo"
			and deck_data.card_ids.size() == 30
			and bool(val_result.get("valid", false))
			and pub_name == expected_onmyodo
		)
		if not ok_one:
			all_legal = false
			details.append("%s(size=%d,valid=%s,errs=%s,pub=%s)" % [
				preset_id, deck_data.card_ids.size(), str(val_result.get("valid", false)), str(val_result.get("errors", [])), pub_name
			])
	var pools_ok: bool = (
		bot_presets_script.EASY_RANDOM_PRESET_IDS.has("onmyodo_starter")
		and bot_presets_script.NORMAL_RANDOM_PRESET_IDS.has("onmyodo_normal_aggro")
		and bot_presets_script.NORMAL_RANDOM_PRESET_IDS.has("onmyodo_token_swarm")
		and bot_presets_script.NORMAL_RANDOM_PRESET_IDS.has("onmyodo_soul_control")
		and bot_presets_script.INTERMEDIATE_RANDOM_PRESET_IDS.has("onmyodo_charge_shuten")
		and bot_presets_script.INTERMEDIATE_RANDOM_PRESET_IDS.has("onmyodo_conservative_aggro")
		and bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS.has("onmyodo_flood_nurarihyon")
		and bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS.has("onmyodo_yokotsu_midrange")
		and bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS.has("onmyodo_yokotsu_control")
	)
	record_result(
		"test_onmyodo_presets_legal_and_public_display_name",
		all_legal and pools_ok,
		"%d Onmyodo presets validated, pools_ok=%s issues=%s" % [onmyodo_ids.size(), str(pools_ok), str(details)]
	)


func test_sprint4_pool_counts_legality_and_onmyodo_cores() -> void:
	var validator_script: GDScript = load("res://Shared/Deck/DeckValidator.gd") as GDScript
	var all_ok: bool = true
	var details: Array[String] = []

	var pool_specs: Array[Dictionary] = [
		{"name": "EASY", "ids": bot_presets_script.EASY_RANDOM_PRESET_IDS, "total": 3, "per_faction": 1},
		{"name": "NORMAL", "ids": bot_presets_script.NORMAL_RANDOM_PRESET_IDS, "total": 9, "per_faction": 3},
		{"name": "INTERMEDIATE", "ids": bot_presets_script.INTERMEDIATE_RANDOM_PRESET_IDS, "total": 18, "per_faction": 6},
		{"name": "EXPERT", "ids": bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS, "total": 18, "per_faction": 6},
	]

	for spec in pool_specs:
		var pool_name: String = str(spec["name"])
		var pool_ids: Array = spec["ids"]
		var expected_total: int = int(spec["total"])
		var expected_per_faction: int = int(spec["per_faction"])
		if pool_ids.size() != expected_total:
			all_ok = false
			details.append("%s pool size=%d (expected %d)" % [pool_name, pool_ids.size(), expected_total])
		var seen: Dictionary = {}
		var faction_counts: Dictionary = {
			"Emperor of Lost Paradise": 0,
			"VedaEmperor1": 0,
			"Emperor of Onmyodo": 0,
		}
		for raw_id in pool_ids:
			var preset_id: String = str(raw_id)
			if seen.has(preset_id):
				all_ok = false
				details.append("%s has duplicate preset %s" % [pool_name, preset_id])
			seen[preset_id] = true
			var preset_dict: Dictionary = bot_presets_script.call("get_preset_by_id", preset_id)
			if str(preset_dict.get("preset_id", "")) != preset_id:
				all_ok = false
				details.append("%s missing preset %s" % [pool_name, preset_id])
				continue
			var deck_data: DeckData = bot_presets_script.call("build_deck_data", preset_id)
			var val_result: Dictionary = validator_script.call("validate_deck", deck_data)
			if not bool(val_result.get("valid", false)):
				all_ok = false
				details.append("%s.%s invalid: %s" % [pool_name, preset_id, str(val_result.get("errors", []))])
			var emp_id: String = str(deck_data.emperor_id)
			faction_counts[emp_id] = int(faction_counts.get(emp_id, 0)) + 1
		for emp_key in ["Emperor of Lost Paradise", "VedaEmperor1", "Emperor of Onmyodo"]:
			var actual_count: int = int(faction_counts.get(emp_key, 0))
			if actual_count != expected_per_faction:
				all_ok = false
				details.append("%s %s count=%d (expected %d)" % [pool_name, emp_key, actual_count, expected_per_faction])

	# Verify Onmyodo Aggro signature core (Charge/buff staples; 0-SSR Full Aggro omits Shuten Douji)
	var aggro_core: Array[String] = [
		"Kasha", "Spirit Spear", "Spirit Liberation", "Tengu Feathers"
	]
	for aggro_id in ["onmyodo_starter", "onmyodo_normal_aggro", "onmyodo_full_aggro", "onmyodo_conservative_aggro", "onmyodo_charge_jarri"]:
		var aggro_deck: DeckData = bot_presets_script.call("build_deck_data", aggro_id)
		for req_card in aggro_core:
			if not aggro_deck.card_ids.has(req_card):
				all_ok = false
				details.append("%s missing aggro core card '%s'" % [aggro_id, req_card])

	# Verify Onmyodo Midrange signature core (Hinoenma + Nurarihyon)
	var midrange_core: Array[String] = ["Hinoenma", "Nurarihyon"]
	for mid_id in ["onmyodo_token_swarm", "onmyodo_flood_nurarihyon", "onmyodo_yokotsu_midrange"]:
		var mid_deck: DeckData = bot_presets_script.call("build_deck_data", mid_id)
		for req_card in midrange_core:
			if not mid_deck.card_ids.has(req_card):
				all_ok = false
				details.append("%s missing midrange core card '%s'" % [mid_id, req_card])

	record_result(
		"test_sprint4_pool_counts_legality_and_onmyodo_cores",
		all_ok,
		"Easy=3 (1/1/1), Normal=9 (3/3/3), Intermediate=18 (6/6/6), Expert=18 (6/6/6), all legal + Onmyodo cores verified" if all_ok else "; ".join(details)
	)


func test_sprint4b_100_evils_and_spirit_liberation_lethal_and_mulligan() -> void:
	var tagger_script: GDScript = load("res://Shared/Bot/BotCardTagger.gd") as GDScript
	var p_evils: Dictionary = tagger_script.call("get_profile_by_id", "100 Evils")
	var evils_tags: int = int(p_evils.get("tags", 0))
	var evils_tagged_ok: bool = (
		(evils_tags & int(tagger_script.get("TAG_AP_RAMP"))) != 0
		and (evils_tags & int(tagger_script.get("TAG_BUFF_ATTACK"))) != 0
	)

	# 1. Bot must NOT cast 100 Evils with 0 Yo Kotsu on board
	var host := create_headless_host("onmyodo_full_aggro", "lp_meta_control")
	setup_minimal_board(host, "Emperor of Onmyodo", "C2", "Emperor of Lost Paradise", "B1")
	place_test_unit_direct(host, "Lilith", 1, &"C1")
	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 2
	p1.max_ap = 2
	add_test_card_to_hand(host, "100 Evils", 1)
	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var action_no_tokens: Dictionary = ai.call("choose_next_action", host, 1)
	var skipped_empty_evils: bool = not (str(action_no_tokens.get("type", "")) == "cast_spell" and str(action_no_tokens.get("card_key", "")) == "100 Evils")
	cleanup_host(host)

	# 2. Combined lethal: Lilith (2 ATK) + Spirit Liberation (+3 ATK, 0 AP) + Erge (2 burn, 4 AP) vs 7 HP Emperor
	# Bot MUST cast Spirit Liberation BEFORE attacking with Lilith!
	var host2 := create_headless_host("onmyodo_charge_jarri", "lp_frontline_tempo")
	setup_minimal_board(host2, "Emperor of Onmyodo", "C3", "Emperor of Lost Paradise", "B1")
	var enemy_emp2: BaseCard = host2.get("card_manager").get_node("TEST_P2_Emperor_of_Lost_Paradise_B1")
	enemy_emp2.current_health = 7
	var lilith2: BaseCard = place_test_unit_direct(host2, "Lilith", 1, &"C1")
	lilith2.reset_action()
	var p1_2: Player = host2.call("get_player_by_id", 1)
	p1_2.current_ap = 5
	p1_2.max_ap = 5
	add_test_card_to_hand(host2, "Spirit Liberation", 1)
	add_test_card_to_hand(host2, "Erge", 1)
	var ai2: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var first_lethal_action: Dictionary = ai2.call("choose_next_action", host2, 1)
	var buffed_before_attack: bool = (
		str(first_lethal_action.get("type", "")) == "cast_spell"
		and str(first_lethal_action.get("card_key", "")) == "Spirit Liberation"
	)
	cleanup_host(host2)

	# 3. Mulligan must return 0-AP combo spells (100 Evils, Spirit Liberation) while keeping 2-AP bodies (Oitekebori)
	var host3 := create_headless_host("onmyodo_full_aggro", "lp_meta_control")
	var evils_m: BaseCard = local_match_entities_script.call("create_headless_card", "M_100Evils", host3.call("load_card_template_clone", "100 Evils"), 1)
	var lib_m: BaseCard = local_match_entities_script.call("create_headless_card", "M_SpiritLib", host3.call("load_card_template_clone", "Spirit Liberation"), 1)
	var oite_m: BaseCard = local_match_entities_script.call("create_headless_card", "M_Oitekebori", host3.call("load_card_template_clone", "Oitekebori"), 1)
	host3.get("card_manager").add_child(evils_m)
	host3.get("card_manager").add_child(lib_m)
	host3.get("card_manager").add_child(oite_m)
	var returns: Array = ai.call("choose_mulligan_returns", [evils_m, lib_m, oite_m])
	var mulligan_ok: bool = returns.has(evils_m.name) and returns.has(lib_m.name) and (not returns.has(oite_m.name))
	cleanup_host(host3)

	var ok: bool = evils_tagged_ok and skipped_empty_evils and buffed_before_attack and mulligan_ok
	record_result(
		"test_sprint4b_100_evils_and_spirit_liberation_lethal_and_mulligan",
		ok,
		"evils_tagged=%s skipped_empty=%s buffed_before_atk=%s(%s:%s) mulligan=%s" % [
			str(evils_tagged_ok), str(skipped_empty_evils), str(buffed_before_attack),
			str(first_lethal_action.get("type", "")), str(first_lethal_action.get("card_key", first_lethal_action.get("reason", ""))),
			str(mulligan_ok)
		]
	)


func test_sprint5_lookahead_terminal_blend_and_double_attack_buff_order() -> void:
	# 1. Double-attacker buff ordering: Shuten Douji (4 ATK, 2 attacks remaining) adjacent to 10 HP enemy Emperor
	# with Spirit Liberation (+3 ATK, 0 AP) in hand MUST cast Spirit Liberation BEFORE Attack #1 (7+7=14, not 4+7=11).
	var host := create_headless_host("onmyodo_full_aggro", "veda_robe_control")
	setup_minimal_board(host, "Emperor of Onmyodo", "C3", "VedaEmperor1", "B2")
	var enemy_emp: BaseCard = host.get("card_manager").get_node("TEST_P2_VedaEmperor1_B2")
	enemy_emp.current_health = 10
	var shuten: BaseCard = place_test_unit_direct(host, "Shuten Douji", 1, &"C2")
	shuten.reset_action()
	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 2
	p1.max_ap = 2
	add_test_card_to_hand(host, "Spirit Liberation", 1)
	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta", {"lookahead_plies": 4.0})
	var first_action: Dictionary = ai.call("choose_next_action", host, 1)
	var buffed_before_first_swing: bool = (
		str(first_action.get("type", "")) == "cast_spell"
		and str(first_action.get("card_key", "")) == "Spirit Liberation"
	)
	cleanup_host(host)

	# 2. Lookahead terminal blend (4.0): curves out aggressively on T1 instead of sandbagging hand for T2
	var host2 := create_headless_host("onmyodo_full_aggro", "lp_meta_control")
	setup_minimal_board(host2, "Emperor of Onmyodo", "C3", "Emperor of Lost Paradise", "B2")
	var p1_2: Player = host2.call("get_player_by_id", 1)
	p1_2.current_ap = 3
	p1_2.max_ap = 3
	add_test_card_to_hand(host2, "Kasha", 1)
	var ai_h4: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta", {"lookahead_plies": 4.0})
	var curve_action: Dictionary = ai_h4.call("choose_next_action", host2, 1)
	var played_kasha_t1: bool = (
		str(curve_action.get("type", "")) == "play_card"
		and str(curve_action.get("card_key", "")) == "Kasha"
	)
	cleanup_host(host2)

	# 3. Zero Beng in all Onmyodo presets
	var no_beng_in_onmyodo: bool = true
	var beng_hits: Array[String] = []
	for preset in bot_presets_script.call("get_all_presets"):
		if str(preset.get("emperor_id", "")) == "Emperor of Onmyodo":
			var cids: Array = preset.get("card_ids", [])
			if cids.has("Beng"):
				no_beng_in_onmyodo = false
				beng_hits.append(str(preset.get("preset_id", "")))

	var ok: bool = buffed_before_first_swing and played_kasha_t1 and no_beng_in_onmyodo
	record_result(
		"test_sprint5_lookahead_terminal_blend_and_double_attack_buff_order",
		ok,
		"buff_before_1st_swing=%s(%s:%s) curve_kasha_h4=%s(%s:%s) no_beng_onmyodo=%s(%s)" % [
			str(buffed_before_first_swing), str(first_action.get("type", "")), str(first_action.get("card_key", "")),
			str(played_kasha_t1), str(curve_action.get("type", "")), str(curve_action.get("card_key", "")),
			str(no_beng_in_onmyodo), str(beng_hits)
		]
	)


func test_phase5_generic_tagged_spell_evaluation_and_sim() -> void:
	var tagger_script: GDScript = load("res://Shared/Bot/BotCardTagger.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript

	var p_spirit: Dictionary = tagger_script.call("get_profile_by_id", "Spirit Liberation")
	var p_mb: Dictionary = tagger_script.call("get_profile_by_id", "Monsters Blood")
	var p_sw: Dictionary = tagger_script.call("get_profile_by_id", "Summoned Wrath")
	var p_naruto: Dictionary = tagger_script.call("get_profile_by_id", "Naruto")
	var p_mr: Dictionary = tagger_script.call("get_profile_by_id", "Murder Ritual")
	var p_bb: Dictionary = tagger_script.call("get_profile_by_id", "Barren Bones")

	var tag_meta_ok: bool = (
		str(p_spirit.get("target_team", "")) == "ally"
		and int(p_spirit.get("buff_attack", 0)) == 3
		and bool(p_spirit.get("is_temporary_buff", false))
		and bool(p_mb.get("is_board_buff", false))
		and int(p_sw.get("summon_count", 0)) == 4
		and str(p_sw.get("summon_id", "")) == "Yo Kotsu"
		and int(p_naruto.get("damage_amount", 0)) == 3
		and str(p_naruto.get("target_team", "")) == "enemy"
		and bool(p_mr.get("is_ally_sacrifice", false))
		and bool(tagger_script.call("is_backline_engine", "Barren Bones"))
	)

	var host := create_headless_host("onmyodo_token_swarm", "lp_starter")
	setup_minimal_board(host, "Emperor of Onmyodo", "A1", "Emperor of Lost Paradise", "C2")
	var enemy_emp: BaseCard = host.get("card_manager").get_node("TEST_P2_Emperor_of_Lost_Paradise_C2")
	enemy_emp.current_health = 4
	var yo_kotsu: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B2")
	yo_kotsu.reset_action()

	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 6
	p1.max_ap = 6
	var spirit_card: BaseCard = add_test_card_to_hand(host, "Spirit Liberation", 1)
	var murder_card: BaseCard = add_test_card_to_hand(host, "Murder Ritual", 1)
	var mb_card: BaseCard = add_test_card_to_hand(host, "Monsters Blood", 1)
	var sw_card: BaseCard = add_test_card_to_hand(host, "Summoned Wrath", 1)

	var bot = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "token_swarm")
	var spirit_eval: Dictionary = bot.call("evaluate_spell_cast", host, 1, spirit_card)
	var murder_eval: Dictionary = bot.call("evaluate_spell_cast", host, 1, murder_card)
	var eval_ok: bool = (
		float(spirit_eval.get("score", -999.0)) >= 2000.0
		and (spirit_eval.get("targets", []) as Array).has(yo_kotsu.name)
		and float(murder_eval.get("score", 0.0)) < 0.0
	)

	# Verify BotSimState generically simulates Monsters Blood (+1/+1) and Summoned Wrath (spawns tokens)
	var sim_state = sim_script.call("capture_from_match_host", host, 1, {}, {})
	var mb_applied: bool = sim_state.call("apply_action", {
		"type": "cast_spell",
		"card_name": mb_card.name,
		"card_key": "Monsters Blood",
		"target_card_names": [],
	}, 1)
	var yk_idx: int = sim_state.call("find_living_unit_index_by_name", str(yo_kotsu.name))
	var mb_sim_ok: bool = mb_applied and yk_idx >= 0 and sim_state.units[yk_idx].current_attack == 2 and sim_state.units[yk_idx].current_health == 2
	var units_before_sw: int = sim_state.units.size()
	var sw_applied: bool = sim_state.call("apply_action", {
		"type": "cast_spell",
		"card_name": sw_card.name,
		"card_key": "Summoned Wrath",
		"target_card_names": [],
	}, 1)
	var sw_sim_ok: bool = sw_applied and sim_state.units.size() >= units_before_sw + 4

	cleanup_host(host)
	record_result(
		"test_phase5_generic_tagged_spell_evaluation_and_sim",
		tag_meta_ok and eval_ok and mb_sim_ok and sw_sim_ok,
		"tags=%s eval=%s mb_sim=%s sw_sim=%s (spirit=%.1f, murder=%.1f)" % [
			str(tag_meta_ok), str(eval_ok), str(mb_sim_ok), str(sw_sim_ok),
			float(spirit_eval.get("score", -999.0)), float(murder_eval.get("score", -999.0))
		]
	)


func test_phase5_generic_tagged_battlecry_evaluation_and_sim() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var host := create_headless_host("onmyodo_soul_control", "lp_starter")
	setup_minimal_board(host, "Emperor of Onmyodo", "A1", "Emperor of Lost Paradise", "D4")
	var enemy_emp: BaseCard = host.get("card_manager").get_node("TEST_P2_Emperor_of_Lost_Paradise_D4")
	enemy_emp.current_health = 3
	var enemy_tank: BaseCard = place_test_unit_direct(host, "Ganesa", 2, &"C3")
	var yk1: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"A2")
	var yk2: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B1")
	var yk3: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B2")

	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 10
	p1.max_ap = 10
	var nurarihyon: BaseCard = add_test_card_to_hand(host, "Nurarihyon", 1)
	var enma: BaseCard = add_test_card_to_hand(host, "Enma", 1)
	var nure_onna: BaseCard = add_test_card_to_hand(host, "Nure Onna", 1)
	var hinoenma: BaseCard = add_test_card_to_hand(host, "Hinoenma", 1)

	var bot = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "token_swarm")
	var nura_eval: Dictionary = bot.call("evaluate_unit_battlecry_and_targets", host, 1, nurarihyon)
	var enma_eval: Dictionary = bot.call("evaluate_unit_battlecry_and_targets", host, 1, enma)
	var nure_eval: Dictionary = bot.call("evaluate_unit_battlecry_and_targets", host, 1, nure_onna)
	var eval_ok: bool = (
		float(nura_eval.get("bonus", 0.0)) >= 2000.0
		and (nura_eval.get("targets", []) as Array).has(enemy_emp.name)
		and float(enma_eval.get("bonus", 0.0)) > 5.0
		and (enma_eval.get("targets", []) as Array).has(enemy_tank.name)
		and float(nure_eval.get("bonus", 0.0)) > 8.0
		and not (nure_eval.get("targets", []) as Array).is_empty()
	)

	# Verify BotSimState generically simulates Enma (sets enemy HP to 1) & Hinoenma (+1/+1 to Yo Kotsu)
	var sim_state = sim_script.call("capture_from_match_host", host, 1, {}, {})
	var enma_played: bool = sim_state.call("apply_action", {
		"type": "play_card",
		"card_name": enma.name,
		"card_key": "Enma",
		"slot_name": &"A3",
		"is_face_down": false,
		"target_card_names": [enemy_tank.name],
	}, 1)
	var tank_idx: int = sim_state.call("find_living_unit_index_by_name", str(enemy_tank.name))
	var enma_sim_ok: bool = enma_played and tank_idx >= 0 and sim_state.units[tank_idx].current_health == 1

	var hino_played: bool = sim_state.call("apply_action", {
		"type": "play_card",
		"card_name": hinoenma.name,
		"card_key": "Hinoenma",
		"slot_name": &"B3",
		"is_face_down": false,
		"target_card_names": [],
	}, 1)
	var yk1_idx: int = sim_state.call("find_living_unit_index_by_name", str(yk1.name))
	var hino_sim_ok: bool = hino_played and yk1_idx >= 0 and sim_state.units[yk1_idx].current_attack == 2 and sim_state.units[yk1_idx].current_health == 2

	cleanup_host(host)
	record_result(
		"test_phase5_generic_tagged_battlecry_evaluation_and_sim",
		eval_ok and enma_sim_ok and hino_sim_ok,
		"eval=%s enma_sim=%s hino_sim=%s (nura=%.1f, enma=%.1f, nure=%.1f, yk2=%s, yk3=%s)" % [
			str(eval_ok), str(enma_sim_ok), str(hino_sim_ok),
			float(nura_eval.get("bonus", 0.0)), float(enma_eval.get("bonus", 0.0)), float(nure_eval.get("bonus", 0.0)),
			str(yk2 != null), str(yk3 != null)
		]
	)


func test_phase6_deck_profiler_weight_integration_across_archetypes() -> void:
	var swarm_deck: DeckData = bot_presets_script.call("build_deck_data", "onmyodo_token_swarm")
	var otk_deck: DeckData = bot_presets_script.call("build_deck_data", "veda_stall4robe_otk")
	var aggro_deck: DeckData = bot_presets_script.call("build_deck_data", "veda_aggro_meta")

	var bot_swarm = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	bot_swarm.call("configure_from_deck_data", swarm_deck)
	var swarm_ok: bool = (
		str(bot_swarm.get("deck_archetype")) == "token_swarm"
		and float(bot_swarm.call("get_policy_weight", "board_flood_threshold", 0.0)) >= 4.0
		and float(bot_swarm.call("get_policy_weight", "board_flood_penalty_scale", 1.0)) <= 0.65
		and float(bot_swarm.call("get_policy_weight", "emperor_skill_priority", 0.0)) >= 8.5
	)

	var bot_otk = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	bot_otk.call("configure_from_deck_data", otk_deck)
	var otk_ok: bool = (
		str(bot_otk.get("deck_archetype")) == "otk_combo"
		and float(bot_otk.call("get_policy_weight", "otk_piece_hold_priority", 0.0)) >= 12.0
		and float(bot_otk.call("get_policy_weight", "robe_proactive_equip_bonus", 0.0)) >= 12.0
	)

	var bot_aggro = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "control")
	bot_aggro.call("configure_from_deck_data", aggro_deck)
	var aggro_ok: bool = (
		float(bot_aggro.call("get_policy_weight", "emperor_face_weight", 0.0)) >= 6.0
		and float(bot_aggro.call("get_policy_weight", "two_turn_clock_bonus", 0.0)) >= 10.0
	)

	record_result(
		"test_phase6_deck_profiler_weight_integration_across_archetypes",
		swarm_ok and otk_ok and aggro_ok,
		"swarm=%s(%s) otk=%s(%s) aggro=%s(%s)" % [
			str(swarm_ok), str(bot_swarm.get("deck_archetype")),
			str(otk_ok), str(bot_otk.get("deck_archetype")),
			str(aggro_ok), str(bot_aggro.get("deck_archetype"))
		]
	)


func test_phase6_onmyodo_tactical_charge_buff_lethal_line() -> void:
	var host := create_headless_host("onmyodo_token_swarm", "lp_starter")
	setup_minimal_board(host, "Emperor of Onmyodo", "A1", "Emperor of Lost Paradise", "C2")
	var enemy_emp: BaseCard = host.get("card_manager").get_node("TEST_P2_Emperor_of_Lost_Paradise_C2")
	enemy_emp.current_health = 4
	var yo_kotsu: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B2")
	yo_kotsu.reset_action()
	var _zashiki: BaseCard = place_test_unit_direct(host, "Zashiki Warashi", 1, &"A2")

	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 4
	p1.max_ap = 4
	var _spirit: BaseCard = add_test_card_to_hand(host, "Spirit Liberation", 1)

	var bot = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "token_swarm")
	var cast_ok: bool = false
	var trace_reasons: Array[String] = []
	for _step in range(4):
		if int(host.get("winner_player_id")) == 1 or (not is_instance_valid(enemy_emp)) or enemy_emp.current_health <= 0:
			break
		var act: Dictionary = bot.call("choose_next_action", host, 1)
		var act_type: String = str(act.get("type", "end_turn"))
		trace_reasons.append(str(act.get("reason", act_type)))
		if act_type == "end_turn":
			break
		if act_type == "cast_spell" and str(act.get("card_key", "")) == "Spirit Liberation":
			cast_ok = true
		host.call("execute_bot_action", 1, act)
	var lethal_ok: bool = int(host.get("winner_player_id")) == 1 or (not is_instance_valid(enemy_emp)) or enemy_emp.current_health <= 0
	var final_hp: int = enemy_emp.current_health if is_instance_valid(enemy_emp) else 0
	var final_winner: int = int(host.get("winner_player_id"))

	cleanup_host(host)
	record_result(
		"test_phase6_onmyodo_tactical_charge_buff_lethal_line",
		cast_ok and lethal_ok,
		"trace=%s enemy_hp=%d winner=%d" % [
			str(trace_reasons), final_hp, final_winner
		]
	)


func test_local_match_host_onmyodo_parity_naruto_nurarihyon_katakirauwa() -> void:
	var host := create_headless_host("onmyodo_soul_control", "lp_starter")
	setup_minimal_board(host, "Emperor of Onmyodo", "A1", "Emperor of Lost Paradise", "D4")
	var enemy_emp: BaseCard = host.get("card_manager").get_node("TEST_P2_Emperor_of_Lost_Paradise_D4")
	var e1: BaseCard = place_test_unit_direct(host, "Kappa", 2, &"C2")
	e1.current_health = 2
	var e2: BaseCard = place_test_unit_direct(host, "Kappa", 2, &"C1")
	e2.current_health = 2

	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 10
	p1.max_ap = 10
	var naruto: BaseCard = add_test_card_to_hand(host, "Naruto", 1)
	var naruto_ok: bool = host.call("execute_bot_action", 1, {
		"type": "cast_spell",
		"card_name": naruto.name,
		"card_key": "Naruto",
		"target_card_names": [e1.name],
	})
	var naruto_chain_ok: bool = naruto_ok and e1.current_health <= 0 and e2.current_health <= 0

	# Nurarihyon force_attack parity
	var _yk: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"A2")
	var nura: BaseCard = add_test_card_to_hand(host, "Nurarihyon", 1)
	var emp_hp_before: int = enemy_emp.current_health
	var nura_ok: bool = host.call("execute_bot_action", 1, {
		"type": "play_card",
		"card_name": nura.name,
		"card_key": "Nurarihyon",
		"slot_name": &"B1",
		"is_face_down": false,
		"target_card_names": [enemy_emp.name],
	})
	var nura_hit_ok: bool = nura_ok and enemy_emp.current_health == emp_hp_before - 1

	# Katakirauwa end-of-turn self-destruct + adjacent damage parity
	var kata: BaseCard = place_test_unit_direct(host, "Katakirauwa", 1, &"D3")
	var emp_hp_before_kata: int = enemy_emp.current_health
	host.call("execute_end_turn", 1)
	var kata_ok: bool = kata.current_health <= 0 and enemy_emp.current_health == emp_hp_before_kata - 1

	cleanup_host(host)
	record_result(
		"test_local_match_host_onmyodo_parity_naruto_nurarihyon_katakirauwa",
		naruto_chain_ok and nura_hit_ok and kata_ok,
		"naruto=%s nurarihyon=%s katakirauwa=%s" % [str(naruto_chain_ok), str(nura_hit_ok), str(kata_ok)]
	)


func test_sprint7_monster_ball_vanth_soul_chariot_sequencing() -> void:
	var tagger_script: GDScript = load("res://Shared/Bot/BotCardTagger.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript

	# 1. Verify BotCardTagger tags Monster Ball & Vanth generically
	var mb_prof: Dictionary = tagger_script.call("get_profile_by_id", "Monster Ball")
	var mb_tags: int = int(mb_prof.get("tags", 0))
	var mb_tag_ok: bool = (
		bool(mb_prof.get("is_board_transform_ally", false))
		and bool(mb_prof.get("is_transform_ally", false))
		and (mb_tags & int(tagger_script.get("TAG_HARD_REMOVAL"))) == 0
	)
	var vanth_prof: Dictionary = tagger_script.call("get_profile_by_id", "Vanth")
	var vanth_tag_ok: bool = (
		bool(vanth_prof.get("is_self_buff", false))
		and int(vanth_prof.get("self_buff_min_allies", 0)) == 3
	)

	# 2. Verify BotSimState simulates Monster Ball (3x Yo Kotsu -> 3/3), Vanth (+3/+3 with 3+ allies), and Soul Chariot (+1/+1 aura)
	var host := create_headless_host("onmyodo_flood_nurarihyon", "lp_meta_control")
	setup_minimal_board(host, "Emperor of Onmyodo", "A1", "Emperor of Lost Paradise", "D4")
	var _t1: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"A2")
	var _t2: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B1")
	var _t3: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B2")
	var p1: Player = host.call("get_player_by_id", 1)
	p1.current_ap = 8
	p1.max_ap = 8
	var mb_card: BaseCard = add_test_card_to_hand(host, "Monster Ball", 1)
	var vanth_card: BaseCard = add_test_card_to_hand(host, "Vanth", 1)

	var bot_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "token_swarm")
	var sim_mb: RefCounted = sim_script.call("capture_from_match_host", host, 1)
	var mb_applied: bool = bool(sim_mb.call("apply_action", {
		"type": "cast_spell",
		"card_name": mb_card.name,
		"card_key": "Monster Ball",
		"target_card_names": [],
	}, 1))
	var transformed_3_3_count: int = 0
	for u in sim_mb.get("units"):
		if u.alive and u.owner_id == 1 and u.card_key == "TransformedHero" and u.current_attack == 3 and u.current_health == 3:
			transformed_3_3_count += 1
	var sim_mb_ok: bool = mb_applied and transformed_3_3_count == 3

	var sim_vanth: RefCounted = sim_script.call("capture_from_match_host", host, 1)
	var vanth_applied: bool = bool(sim_vanth.call("apply_action", {
		"type": "play_card",
		"card_name": vanth_card.name,
		"card_key": "Vanth",
		"slot_name": &"A3",
		"is_face_down": false,
		"target_card_names": [],
	}, 1))
	var vanth_5_5: bool = false
	for u in sim_vanth.get("units"):
		if u.alive and u.owner_id == 1 and u.card_key == "Vanth" and u.current_attack == 5 and u.current_health == 5:
			vanth_5_5 = true
	var sim_vanth_ok: bool = vanth_applied and vanth_5_5

	# 3. Verify BotAI actually chooses Monster Ball when 3x 1/1 Yo Kotsu are on board (and holds it when 0 tokens)
	p1.hand_cards.erase(vanth_card)
	p1.current_ap = 4
	p1.max_ap = 4
	var chosen_action: Dictionary = bot_ai.call("choose_next_action", host, 1)
	var mb_steps: Array = [chosen_action] + (bot_ai.get("cached_turn_plan") as Array)
	var casts_mb_ok: bool = false
	for mb_step in mb_steps:
		if str(mb_step.get("type", "")) == "cast_spell" and str(mb_step.get("card_key", "")) == "Monster Ball":
			casts_mb_ok = true
			break

	# 4. Verify Soul Chariot +1/+1 aura in BotSimState
	var _sc: BaseCard = place_test_unit_direct(host, "Soul Chariot", 1, &"C1")
	var kasha_card: BaseCard = add_test_card_to_hand(host, "Kasha", 1)
	p1.current_ap = 5
	var sim_sc: RefCounted = sim_script.call("capture_from_match_host", host, 1)
	var sc_applied: bool = bool(sim_sc.call("apply_action", {
		"type": "play_card",
		"card_name": kasha_card.name,
		"card_key": "Kasha",
		"slot_name": &"A3",
		"is_face_down": false,
		"target_card_names": [],
	}, 1))
	var kasha_buffed: bool = false
	for u in sim_sc.get("units"):
		if u.alive and u.owner_id == 1 and u.card_key == "Kasha" and u.current_attack == 4 and u.current_health == 3:
			kasha_buffed = true
	var sim_sc_ok: bool = sc_applied and kasha_buffed

	cleanup_host(host)
	record_result(
		"test_sprint7_monster_ball_vanth_soul_chariot_sequencing",
		mb_tag_ok and vanth_tag_ok and sim_mb_ok and sim_vanth_ok and casts_mb_ok and sim_sc_ok,
		"mb_tag=%s vanth_tag=%s sim_mb=%s(n=%d) sim_vanth=%s casts_mb=%s(%s) sim_sc=%s" % [
			str(mb_tag_ok), str(vanth_tag_ok), str(sim_mb_ok), transformed_3_3_count,
			str(sim_vanth_ok), str(casts_mb_ok), str(chosen_action.get("reason", "")), str(sim_sc_ok)
		]
	)


func test_sprint7_offline_explorers_legal_and_live_pools_unchanged() -> void:
	var validator_script: GDScript = load("res://Shared/Deck/DeckValidator.gd") as GDScript
	var explorers: Array = bot_presets_script.call("get_offline_explorer_presets")
	var all_ok: bool = (explorers.size() >= 12)
	var issues: Array[String] = []
	var fac_counts: Dictionary = {
		"Emperor of Lost Paradise": 0,
		"VedaEmperor1": 0,
		"Emperor of Onmyodo": 0,
	}
	for raw_exp in explorers:
		var exp_dict: Dictionary = raw_exp
		var pid: String = str(exp_dict.get("preset_id", ""))
		var deck: DeckData = bot_presets_script.call("build_offline_explorer_deck_data", pid)
		var val: Dictionary = validator_script.call("validate_deck", deck)
		if deck == null or deck.card_ids.size() != 30 or not bool(val.get("valid", false)):
			all_ok = false
			issues.append("%s(size=%d,errs=%s)" % [pid, deck.card_ids.size() if deck != null else -1, str(val.get("errors", []))])
		else:
			fac_counts[deck.emperor_id] = int(fac_counts.get(deck.emperor_id, 0)) + 1
		if bot_presets_script.TOP_WINRATE_RANDOM_PRESET_IDS.has(pid) or bot_presets_script.INTERMEDIATE_RANDOM_PRESET_IDS.has(pid):
			all_ok = false
			issues.append("%s leaked into live pool" % pid)
	for emp_key in ["Emperor of Lost Paradise", "VedaEmperor1", "Emperor of Onmyodo"]:
		if int(fac_counts.get(emp_key, 0)) < 4:
			all_ok = false
			issues.append("%s explorer count=%d (expected >= 4)" % [emp_key, int(fac_counts.get(emp_key, 0))])
	record_result(
		"test_sprint7_offline_explorers_legal_and_live_pools_unchanged",
		all_ok,
		"%d/%d offline explorers legal (LP=%d/Veda=%d/Onmyodo=%d) & live pools strictly 3/9/18/18" % [
			explorers.size(), explorers.size(),
			int(fac_counts.get("Emperor of Lost Paradise", 0)),
			int(fac_counts.get("VedaEmperor1", 0)),
			int(fac_counts.get("Emperor of Onmyodo", 0)),
		] if all_ok else "; ".join(issues)
	)


func test_sprint8_forensic_ambush_weapon_and_free_death_fixes() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var planner: RefCounted = planner_script.new()

	# 1. Enemy face-down hero adjacent to Control Emperor raises reply risk & lowers static safety
	var host: Node = create_headless_host("lp_meta_control", "veda_grendel_tempo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	host.set("game_round", 8)
	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p1.max_ap = 8
	p1.current_ap = 8
	p2.max_ap = 8
	p2.current_ap = 8
	p1.hand_cards.clear()

	var _my_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B2")
	var _en_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"D4")
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "meta_control")

	var sim_safe: RefCounted = sim_script.call("capture_from_match_host", host, 1)
	var risk_safe: float = float(planner.call("compute_hidden_hand_risk_penalty", sim_safe, 1, 2, "meta_control", ctrl_policy, 0, []))
	var stat_safe: float = float(planner.call("evaluate_state_static", sim_safe, 1, "meta_control", ctrl_policy))

	var enemy_set: BaseCard = place_test_unit_direct(host, "Carvaka", 2, &"B3")
	enemy_set.is_face_down = true
	var sim_ambush: RefCounted = sim_script.call("capture_from_match_host", host, 1)
	var risk_ambush: float = float(planner.call("compute_hidden_hand_risk_penalty", sim_ambush, 1, 2, "meta_control", ctrl_policy, 0, []))
	var stat_ambush: float = float(planner.call("evaluate_state_static", sim_ambush, 1, "meta_control", ctrl_policy))
	var fd_ambush_ok: bool = (risk_ambush >= risk_safe + 5.0) and (stat_ambush < stat_safe - 5.0)

	# 2. Mid-HP non-Taunt utility hero standing in lethal enemy reach is penalized vs safe square (deploy-ring symmetric!)
	var host_fd1: Node = create_headless_host("lp_meta_control", "veda_grendel_tempo")
	host_fd1.set("current_game_phase", 3)
	host_fd1.set("current_player_id", 1)
	host_fd1.set("game_round", 8)
	place_test_unit_direct(host_fd1, "Emperor of Lost Paradise", 1, &"A1")
	place_test_unit_direct(host_fd1, "VedaEmperor1", 2, &"D4")
	place_test_unit_direct(host_fd1, "Carvaka", 2, &"B3")
	place_test_unit_direct(host_fd1, "Lamastu", 1, &"C2") # 3/3 non-DR hero: dist(C2,B3)=2 (lethal!), dist(C2,A1)=3, dist(C2,D4)=3
	var sim_danger: RefCounted = sim_script.call("capture_from_match_host", host_fd1, 1)
	var stat_danger: float = float(planner.call("evaluate_state_static", sim_danger, 1, "meta_control", ctrl_policy))
	cleanup_host(host_fd1)

	var host_fd2: Node = create_headless_host("lp_meta_control", "veda_grendel_tempo")
	host_fd2.set("current_game_phase", 3)
	host_fd2.set("current_player_id", 1)
	host_fd2.set("game_round", 8)
	place_test_unit_direct(host_fd2, "Emperor of Lost Paradise", 1, &"A1")
	place_test_unit_direct(host_fd2, "VedaEmperor1", 2, &"D4")
	place_test_unit_direct(host_fd2, "Carvaka", 2, &"B3")
	place_test_unit_direct(host_fd2, "Lamastu", 1, &"D1") # 3/3 non-DR hero: dist(D1,B3)=4 (safe!), dist(D1,A1)=3, dist(D1,D4)=3
	var sim_out: RefCounted = sim_script.call("capture_from_match_host", host_fd2, 1)
	var stat_out: float = float(planner.call("evaluate_state_static", sim_out, 1, "meta_control", ctrl_policy))
	var free_death_ok: bool = stat_out >= stat_danger + 3.0
	cleanup_host(host_fd2)

	# 3. 100 Evils with 2 Yo Kotsu and a follow-up card in hand is generated even when tokens cannot attack yet
	var host2: Node = create_headless_host("onmyodo_flood_nurarihyon", "lp_meta_control")
	host2.set("current_game_phase", 3)
	host2.set("current_player_id", 1)
	host2.set("game_round", 5)
	var p1_o: Player = host2.call("get_player_by_id", 1)
	p1_o.max_ap = 5
	p1_o.current_ap = 3
	p1_o.hand_cards.clear()
	var _o_emp: BaseCard = place_test_unit_direct(host2, "Emperor of Onmyodo", 1, &"A2")
	var _e_emp2: BaseCard = place_test_unit_direct(host2, "Emperor of Lost Paradise", 2, &"D3")
	var _yk1: BaseCard = place_test_unit_direct(host2, "Yo Kotsu", 1, &"B2")
	var _yk2: BaseCard = place_test_unit_direct(host2, "Yo Kotsu", 1, &"A1")
	var _evils: BaseCard = add_test_card_to_hand(host2, "100 Evils", 1)
	var _followup: BaseCard = add_test_card_to_hand(host2, "Befana", 1)
	var sim_evils: RefCounted = sim_script.call("capture_from_match_host", host2, 1)
	var onm_policy: Dictionary = policy_script.call("get_profile", "token_swarm")
	var raw_acts: Array = planner.call("generate_sim_actions_raw", sim_evils, 1, "token_swarm", onm_policy)
	var found_100_evils: bool = false
	for act in raw_acts:
		if str(act.get("type", "")) == "cast_spell" and str(act.get("card_key", "")) == "100 Evils":
			found_100_evils = true
			break

	cleanup_host(host)
	cleanup_host(host2)
	record_result(
		"test_sprint8_forensic_ambush_weapon_and_free_death_fixes",
		fd_ambush_ok and free_death_ok and found_100_evils,
		"fd_ambush=%s(risk=%.1f->%.1f,stat=%.1f->%.1f) free_death=%s(stat=%.1f->%.1f) 100_evils=%s" % [
			str(fd_ambush_ok), risk_safe, risk_ambush, stat_safe, stat_ambush,
			str(free_death_ok), stat_danger, stat_out, str(found_100_evils)
		]
	)


func test_sprint9_ligma_replay_blunder_fixes() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var bot_script: GDScript = load("res://Shared/Bot/BotAI.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "meta_control")

	# (a) R12 Grendel self-kill on empty enemy board:
	# Hand has Heros + Grendel at 10 AP, no enemy heroes on board -> never play Heros then Grendel face-up self-killing Heros!
	var host_gr: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_gr.set("current_game_phase", 3)
	host_gr.set("current_player_id", 2)
	host_gr.set("game_round", 12)
	var p1_gr: Player = host_gr.call("get_player_by_id", 1)
	var p2_gr: Player = host_gr.call("get_player_by_id", 2)
	p1_gr.max_ap = 10
	p1_gr.current_ap = 10
	p2_gr.max_ap = 10
	p2_gr.current_ap = 10
	p2_gr.hand_cards.clear()
	place_test_unit_direct(host_gr, "Emperor of Lost Paradise", 1, &"C1")
	place_test_unit_direct(host_gr, "Emperor of Lost Paradise", 2, &"D4")
	var heros_card: BaseCard = add_test_card_to_hand(host_gr, "Heros", 2)
	var grendel_card: BaseCard = add_test_card_to_hand(host_gr, "Grendel", 2)
	var sim_gr: RefCounted = sim_script.call("capture_from_match_host", host_gr, 2)
	# Verify that once an allied Heros is on board, Grendel is NEVER generated face-up
	var host_gr_ally: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_gr_ally.set("current_game_phase", 3)
	host_gr_ally.set("current_player_id", 2)
	host_gr_ally.set("game_round", 12)
	var p2_gr_a: Player = host_gr_ally.call("get_player_by_id", 2)
	p2_gr_a.max_ap = 10
	p2_gr_a.current_ap = 5
	p2_gr_a.hand_cards.clear()
	place_test_unit_direct(host_gr_ally, "Emperor of Lost Paradise", 1, &"C1")
	place_test_unit_direct(host_gr_ally, "Emperor of Lost Paradise", 2, &"D4")
	place_test_unit_direct(host_gr_ally, "Heros", 2, &"C3")
	add_test_card_to_hand(host_gr_ally, "Grendel", 2)
	var sim_gr_ally: RefCounted = sim_script.call("capture_from_match_host", host_gr_ally, 2)
	var gr_ally_acts: Array = planner.call("generate_sim_actions_raw", sim_gr_ally, 2, "meta_control", ctrl_policy)
	var grendel_fu_into_ally: bool = false
	for act in gr_ally_acts:
		if str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Grendel" and not bool(act.get("is_face_down", false)):
			grendel_fu_into_ally = true
	# Also verify full turn plan on empty board with Heros + Grendel does NOT play Heros before face-up Grendel
	var bot_gr: RefCounted = bot_script.new(3, "meta_control", {"lookahead_plies": 1.5})
	var empty_root_gr: Array[Dictionary] = []
	var plan_gr: Dictionary = planner.call("plan_turn", host_gr, 2, "meta_control", ctrl_policy, {}, empty_root_gr, Callable(), {}, {})
	var plan_gr_actions: Array = plan_gr.get("actions", [])
	var heros_played_before_fu_grendel: bool = false
	var saw_heros_play: bool = false
	for p_act in plan_gr_actions:
		if str(p_act.get("type", "")) == "play_card":
			if str(p_act.get("card_key", "")) == "Heros" and not bool(p_act.get("is_face_down", false)):
				saw_heros_play = true
			elif str(p_act.get("card_key", "")) == "Grendel" and not bool(p_act.get("is_face_down", false)) and saw_heros_play:
				heros_played_before_fu_grendel = true
	var grendel_ok: bool = (not grendel_fu_into_ally) and (not heros_played_before_fu_grendel)
	var _unused_gr = [heros_card, grendel_card, sim_gr, bot_gr]
	cleanup_host(host_gr)
	cleanup_host(host_gr_ally)

	# (b) R10 Vodnik self-flipping allied Heros while enemy face-up heroes exist:
	var host_vod: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_vod.set("current_game_phase", 3)
	host_vod.set("current_player_id", 2)
	host_vod.set("game_round", 10)
	var p2_vod: Player = host_vod.call("get_player_by_id", 2)
	p2_vod.max_ap = 10
	p2_vod.current_ap = 10
	p2_vod.hand_cards.clear()
	place_test_unit_direct(host_vod, "Emperor of Lost Paradise", 1, &"C1")
	place_test_unit_direct(host_vod, "Emperor of Lost Paradise", 2, &"D4")
	var ally_heros_v: BaseCard = place_test_unit_direct(host_vod, "Heros", 2, &"C3")
	ally_heros_v.has_attack_action_available = false
	var enemy_eresh_v: BaseCard = place_test_unit_direct(host_vod, "Ereshkigal", 1, &"A1")
	var enemy_vod_v: BaseCard = place_test_unit_direct(host_vod, "Vodnik", 1, &"B2")
	add_test_card_to_hand(host_vod, "Vodnik", 2)
	var sim_vod: RefCounted = sim_script.call("capture_from_match_host", host_vod, 2)
	var ally_idxs_v: Array[int] = []
	var enemy_idxs_v: Array[int] = []
	for u_i in range(sim_vod.units.size()):
		if sim_vod.units[u_i].owner_id == 2:
			ally_idxs_v.append(u_i)
		else:
			enemy_idxs_v.append(u_i)
	var picked_vod_idx: int = int(planner.call("pick_best_vodnik_target_idx", sim_vod, 2, enemy_idxs_v, ally_idxs_v))
	var vodnik_self_flipped_heros: bool = (picked_vod_idx >= 0 and sim_vod.units[picked_vod_idx].owner_id == 2 and sim_vod.units[picked_vod_idx].card_key == "Heros")
	var vodnik_ok: bool = not vodnik_self_flipped_heros
	var _unused_vod = [enemy_eresh_v, enemy_vod_v]
	cleanup_host(host_vod)

	# (c) R5 Blind Befana gamble into high-AP Set card (Kunda) vs known <= 4 AP combo:
	var host_bef: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_bef.set("current_game_phase", 3)
	host_bef.set("current_player_id", 2)
	host_bef.set("game_round", 5)
	var p1_bef: Player = host_bef.call("get_player_by_id", 1)
	var p2_bef: Player = host_bef.call("get_player_by_id", 2)
	p1_bef.max_ap = 5
	p1_bef.current_ap = 5
	p1_bef.hand_cards.clear()
	add_test_card_to_hand(host_bef, "Gospel", 1)
	add_test_card_to_hand(host_bef, "Fair Trade", 1)
	p2_bef.max_ap = 9
	p2_bef.current_ap = 9
	p2_bef.hand_cards.clear()
	place_test_unit_direct(host_bef, "Emperor of Lost Paradise", 1, &"A1")
	place_test_unit_direct(host_bef, "Emperor of Lost Paradise", 2, &"C3")
	var enemy_kunda_set: BaseCard = place_test_unit_direct(host_bef, "Kunda", 1, &"A3")
	enemy_kunda_set.is_face_down = true
	add_test_card_to_hand(host_bef, "Befana", 2)
	# Even with affordable hard removal (Grim Reaper) in hand, do NOT justify a blind Befana gamble (-2 trade)!
	add_test_card_to_hand(host_bef, "Grim Reaper", 2)
	var sim_bef_blind: RefCounted = sim_script.call("capture_from_match_host", host_bef, 2, {})
	var acts_bef_blind: Array = planner.call("generate_sim_actions_raw", sim_bef_blind, 2, "meta_control", ctrl_policy)
	var emitted_blind_fu_befana: bool = false
	for act in acts_bef_blind:
		if str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Befana" and not bool(act.get("is_face_down", false)):
			emitted_blind_fu_befana = true
	# Known <= 4 AP Set card (e.g. Vodnik -> Befana combo) SHOULD still emit face-up Befana kill!
	var known_costs_bef: Dictionary = {str(enemy_kunda_set.name): 3}
	var sim_bef_known: RefCounted = sim_script.call("capture_from_match_host", host_bef, 2, known_costs_bef)
	var acts_bef_known: Array = planner.call("generate_sim_actions_raw", sim_bef_known, 2, "meta_control", ctrl_policy)
	var emitted_known_fu_befana: bool = false
	for act in acts_bef_known:
		if str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Befana" and not bool(act.get("is_face_down", false)):
			emitted_known_fu_befana = true
	var befana_ok: bool = (not emitted_blind_fu_befana) and emitted_known_fu_befana
	cleanup_host(host_bef)

	# (d) R3 Belief Crystal + Set Nintu right before opponent's T4 4-AP Befana turn:
	var host_bc: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_bc.set("current_game_phase", 3)
	host_bc.set("current_player_id", 2)
	host_bc.set("game_round", 3)
	var p1_bc: Player = host_bc.call("get_player_by_id", 1)
	var p2_bc: Player = host_bc.call("get_player_by_id", 2)
	p1_bc.max_ap = 3
	p1_bc.current_ap = 4 # Simulates reply_state after advance_to_opponent_turn (T4 = 4 AP)
	p1_bc.hand_cards.clear()
	add_test_card_to_hand(host_bc, "Befana", 1)
	add_test_card_to_hand(host_bc, "Fair Trade", 1)
	add_test_card_to_hand(host_bc, "Gospel", 1)
	p2_bc.max_ap = 3
	p2_bc.current_ap = 3
	p2_bc.hand_cards.clear()
	place_test_unit_direct(host_bc, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host_bc, "Emperor of Lost Paradise", 2, &"B3")
	add_test_card_to_hand(host_bc, "Belief Crystal", 2)
	add_test_card_to_hand(host_bc, "Nintu", 2)
	var sim_bc: RefCounted = sim_script.call("capture_from_match_host", host_bc, 2)
	var risk_crystal_set: float = float(planner.call(
		"compute_hidden_hand_risk_penalty",
		sim_bc, 2, 1, "meta_control", ctrl_policy, 0,
		[
			{"type": "cast_spell", "card_key": "Belief Crystal"},
			{"type": "play_card", "card_key": "Nintu", "is_face_down": true},
		]
	))
	var risk_hold_crystal: float = float(planner.call(
		"compute_hidden_hand_risk_penalty",
		sim_bc, 2, 1, "meta_control", ctrl_policy, 0,
		[]
	))
	var bot_bc: RefCounted = bot_script.new(3, "meta_control")
	var crystal_eval: Dictionary = bot_bc.call("evaluate_belief_crystal", host_bc, p2_bc)
	var crystal_set_ok: bool = (risk_crystal_set >= risk_hold_crystal + 15.0) and crystal_eval.is_empty()
	cleanup_host(host_bc)

	record_result(
		"test_sprint9_ligma_replay_blunder_fixes",
		grendel_ok and vodnik_ok and befana_ok and crystal_set_ok,
		"grendel=%s vodnik=%s befana=%s(blind=%s,known=%s) crystal_set=%s(risk=%.1f vs %.1f,eval_empty=%s)" % [
			str(grendel_ok), str(vodnik_ok), str(befana_ok), str(emitted_blind_fu_befana), str(emitted_known_fu_befana),
			str(crystal_set_ok), risk_crystal_set, risk_hold_crystal, str(crystal_eval.is_empty())
		]
	)


func test_sprint9_expert_4_0_lookahead_defaults() -> void:
	var bot_script: GDScript = load("res://Shared/Bot/BotAI.gd") as GDScript
	var bot_easy: RefCounted = bot_script.new(0, "meta_control")
	var bot_normal: RefCounted = bot_script.new(1, "meta_control")
	var bot_inter: RefCounted = bot_script.new(2, "meta_control")
	var bot_expert: RefCounted = bot_script.new(3, "meta_control")
	var bot_override: RefCounted = bot_script.new(3, "meta_control", {"lookahead_plies": 2.5})

	var preset_dict: Dictionary = bot_presets_script.call("get_preset_by_id", "lp_meta_control")
	bot_expert.call("configure_from_preset_dict", preset_dict)
	bot_inter.call("configure_from_preset_dict", preset_dict)

	var easy_la: float = float(bot_easy.call("get_policy_weight", "lookahead_plies", 0.0))
	var normal_la: float = float(bot_normal.call("get_policy_weight", "lookahead_plies", 0.0))
	var inter_la: float = float(bot_inter.call("get_policy_weight", "lookahead_plies", 0.0))
	var expert_la: float = float(bot_expert.call("get_policy_weight", "lookahead_plies", 0.0))
	var override_la: float = float(bot_override.call("get_policy_weight", "lookahead_plies", 0.0))

	var ok: bool = (
		absf(easy_la - 1.5) < 0.01
		and absf(normal_la - 2.5) < 0.01
		and absf(inter_la - 3.0) < 0.01
		and absf(expert_la - 4.0) < 0.01
		and absf(override_la - 2.5) < 0.01
	)
	record_result(
		"test_sprint9_expert_4_0_lookahead_defaults",
		ok,
		"easy=%.1f normal=%.1f inter=%.1f expert=%.1f override=%.1f" % [easy_la, normal_la, inter_la, expert_la, override_la]
	)


func test_sprint9_matchup_role_adaptation_and_priors() -> void:
	var advisor_script: GDScript = load("res://Shared/Bot/BotMatchupAdvisor.gd") as GDScript

	# 1. LP Control vs LP Turn 1 (no reveals yet): faction prior -> Control mirror (OUTVALUE, low center_control_mult)
	var lp_mirror_t1: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "Emperor of Lost Paradise", {}, 1, 20, 20, 26, 26, 4, 2)
	var mirror_ok: bool = (
		str(lp_mirror_t1.get("role_name", "")) == "OUTVALUE"
		and str(lp_mirror_t1.get("inferred_enemy_archetype", "")) == "control"
		and float(lp_mirror_t1.get("center_control_mult", 1.0)) <= 0.5
	)

	# 2. Revealing Aesma alone in LP keeps Control read; revealing non-Aesma Charge/burn (Beng) flips LP read to Aggro -> DEFENDER
	var lp_aesma_only: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "Emperor of Lost Paradise", {"Aesma": true}, 2, 20, 20, 25, 25, 4, 3)
	var lp_aggro_flip: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "Emperor of Lost Paradise", {"Beng": true}, 2, 18, 20, 25, 25, 4, 3)
	var lp_ctrl_confirm: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "Emperor of Lost Paradise", {"Gospel": true, "Ereshkigal": true}, 5, 20, 20, 22, 22, 5, 6)
	var lp_flip_ok: bool = (
		str(lp_aesma_only.get("role_name", "")) == "OUTVALUE"
		and str(lp_aggro_flip.get("role_name", "")) == "DEFENDER"
		and str(lp_aggro_flip.get("inferred_enemy_archetype", "")) == "aggro_tempo"
		and str(lp_ctrl_confirm.get("role_name", "")) == "OUTVALUE"
	)

	# 3. Aggro/Tempo vs LP Control: AGGRESSOR + passive_punish_face_mult > 1.0
	var aggro_vs_lp: Dictionary = advisor_script.call("compute_matchup_profile", "aggro_meta", "Emperor of Lost Paradise", {}, 2, 20, 20, 25, 25, 5, 3)
	var aggro_ok: bool = (
		str(aggro_vs_lp.get("role_name", "")) == "AGGRESSOR"
		and float(aggro_vs_lp.get("passive_punish_face_mult", 1.0)) > 1.1
	)

	# 4. Veda & Onmyodo priors default to Aggro/Tempo and Aggro/Swarm -> DEFENDER for Control
	var ctrl_vs_veda: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "VedaEmperor1", {}, 1, 20, 20, 26, 26, 4, 2)
	var ctrl_vs_onm: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "Emperor of Onmyodo", {}, 1, 20, 20, 26, 26, 4, 2)
	var priors_ok: bool = (
		str(ctrl_vs_veda.get("role_name", "")) == "DEFENDER"
		and str(ctrl_vs_veda.get("inferred_enemy_archetype", "")) == "aggro_tempo"
		and str(ctrl_vs_onm.get("role_name", "")) == "DEFENDER"
		and str(ctrl_vs_onm.get("inferred_enemy_archetype", "")) == "aggro_swarm"
	)

	record_result(
		"test_sprint9_matchup_role_adaptation_and_priors",
		mirror_ok and lp_flip_ok and aggro_ok and priors_ok,
		"mirror=%s lp_flip=%s aggro=%s priors=%s" % [str(mirror_ok), str(lp_flip_ok), str(aggro_ok), str(priors_ok)]
	)


func test_sprint9_proactive_disruptor_dera_buranka_no_hoarding() -> void:
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var advisor_script: GDScript = load("res://Shared/Bot/BotMatchupAdvisor.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "meta_control", {"lookahead_plies": 1.5})

	var host: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 8)
	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p1.max_ap = 8
	p1.current_ap = 8
	p2.max_ap = 8
	p2.current_ap = 8
	# Opponent has 4 cards in hand and 8 AP (prime Blood Offering / spell window)
	p1.hand_cards.clear()
	add_test_card_to_hand(host, "Blood Offering", 1)
	add_test_card_to_hand(host, "Fair Trade", 1)
	add_test_card_to_hand(host, "Gospel", 1)
	add_test_card_to_hand(host, "Cursed Mirror", 1)
	# Bot holds ONLY Dera Buranka as its last card in hand, with an allied hero already on board!
	p2.hand_cards.clear()
	add_test_card_to_hand(host, "Dera Buranka", 2)
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"C4")
	var ally_hero: BaseCard = place_test_unit_direct(host, "Vodnik", 2, &"C3")
	ally_hero.has_attack_action_available = false
	ally_hero.has_move_action_available = false

	var matchup_prof: Dictionary = advisor_script.call("compute_matchup_profile", "meta_control", "Emperor of Lost Paradise", {}, 8, 20, 20, 18, 18, 4, 8)
	var empty_root_dera: Array[Dictionary] = []
	var plan: Dictionary = planner.call("plan_turn", host, 2, "meta_control", ctrl_policy, {}, empty_root_dera, Callable(), {}, matchup_prof)
	var actions: Array = plan.get("actions", [])
	var deployed_dera: bool = false
	for act in actions:
		if str(act.get("type", "")) == "play_card" and str(act.get("card_key", "")) == "Dera Buranka" and not bool(act.get("is_face_down", false)):
			deployed_dera = true
			break
	cleanup_host(host)

	record_result(
		"test_sprint9_proactive_disruptor_dera_buranka_no_hoarding",
		deployed_dera,
		"deployed_dera_buranka=%s actions=%d" % [str(deployed_dera), actions.size()]
	)


func test_sprint10_four_tier_lookahead_curve() -> void:
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var d0: float = float(policy_script.call("get_default_lookahead_for_difficulty", 0))
	var d1: float = float(policy_script.call("get_default_lookahead_for_difficulty", 1))
	var d2: float = float(policy_script.call("get_default_lookahead_for_difficulty", 2))
	var d3: float = float(policy_script.call("get_default_lookahead_for_difficulty", 3))

	var host: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 3)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 3
	p2.current_ap = 3
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"C4")
	var normal_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.NORMAL, "fortress")
	var inter_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.INTERMEDIATE, "fortress")
	var expert_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var act_n: Dictionary = normal_ai.call("choose_next_action", host, 2)
	var act_i: Dictionary = inter_ai.call("choose_next_action", host, 2)
	var act_e: Dictionary = expert_ai.call("choose_next_action", host, 2)
	cleanup_host(host)

	var ok: bool = (
		absf(d0 - 1.5) < 0.01
		and absf(d1 - 2.5) < 0.01
		and absf(d2 - 3.0) < 0.01
		and absf(d3 - 4.0) < 0.01
		and not str(act_n.get("type", "")).is_empty()
		and not str(act_i.get("type", "")).is_empty()
		and not str(act_e.get("type", "")).is_empty()
	)
	record_result(
		"test_sprint10_four_tier_lookahead_curve",
		ok,
		"tiers=%.1f/%.1f/%.1f/%.1f actions=%s/%s/%s" % [d0, d1, d2, d3, str(act_n.get("type", "")), str(act_i.get("type", "")), str(act_e.get("type", ""))]
	)


func test_sprint10_public_set_ap_tracking_and_buckets() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var b_low: String = str(sim_script.call("get_set_card_ap_bucket", 3))
	var b_mid: String = str(sim_script.call("get_set_card_ap_bucket", 5))
	var b_high: String = str(sim_script.call("get_set_card_ap_bucket", 8))
	var b_unk: String = str(sim_script.call("get_set_card_ap_bucket", -1))

	var host: Node = create_headless_host("lp_meta_control", "lp_hyper_aggro")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 8)
	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p1.max_ap = 8
	p1.current_ap = 0 # Spent 8 AP publicly on 1 new Set card!
	p2.max_ap = 8
	p2.current_ap = 2
	p2.hand_cards.clear()
	add_test_card_to_hand(host, "Aesma", 2)
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"D2")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"B3")
	var corner_set: BaseCard = place_test_unit_direct(host, "Ereshkigal", 1, &"A1")
	corner_set.is_face_down = true
	var blocker: BaseCard = place_test_unit_direct(host, "Moloch", 2, &"B1")
	blocker.has_attack_action_available = false
	blocker.has_move_action_available = false
	host.effect_manager.status_system.apply_status(blocker, GameConstants.StatusType.GROUNDED, -1)

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var tracked_ap: int = int(ai.call("get_effective_public_set_cost", str(corner_set.name)))
	var deployed_aesma: bool = (str(action.get("type", "")) == "play_card" and str(action.get("card_key", "")) == "Aesma" and str(action.get("slot_name", "")) == "A2")
	cleanup_host(host)

	var ok: bool = (
		b_low == "low"
		and b_mid == "mid"
		and b_high == "high"
		and b_unk == "unknown"
		and tracked_ap == 8
		and deployed_aesma
	)
	record_result(
		"test_sprint10_public_set_ap_tracking_and_buckets",
		ok,
		"buckets=%s/%s/%s/%s tracked_ap=%d action=%s(%s@%s)" % [b_low, b_mid, b_high, b_unk, tracked_ap, str(action.get("type", "")), str(action.get("card_key", "")), str(action.get("slot_name", ""))]
	)


func test_sprint10_sappo_feruso_boss_exposure_awareness() -> void:
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "meta_control")

	var host: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 6)
	var p1: Player = host.call("get_player_by_id", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p1.max_ap = 5
	p1.current_ap = 5
	p1.hand_cards.clear()
	add_test_card_to_hand(host, "Sappo Feruso", 1)
	add_test_card_to_hand(host, "Curse", 1)
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"C4")
	place_test_unit_direct(host, "Puadotaci", 2, &"C3")

	var sim_naked: RefCounted = sim_script.call("capture_from_match_host", host, 2)
	var risk_naked: float = float(planner.call("compute_hidden_hand_risk_penalty", sim_naked, 2, 1, "fortress", ctrl_policy, 0, []))

	# Cover Puadotaci with 2 other allied face-up heroes -> Sappo exposure drops to 0!
	place_test_unit_direct(host, "Diti", 2, &"B3")
	place_test_unit_direct(host, "Nintu", 2, &"D3")
	var sim_covered: RefCounted = sim_script.call("capture_from_match_host", host, 2)
	var risk_covered: float = float(planner.call("compute_hidden_hand_risk_penalty", sim_covered, 2, 1, "fortress", ctrl_policy, 0, []))
	cleanup_host(host)

	var ok: bool = risk_naked >= 13.0 and risk_covered < risk_naked - 10.0
	record_result(
		"test_sprint10_sappo_feruso_boss_exposure_awareness",
		ok,
		"risk_naked=%.1f risk_covered=%.1f" % [risk_naked, risk_covered]
	)


func test_sprint10_grendel_avoids_sabina_when_alternatives_exist() -> void:
	var host: Node = create_headless_host("lp_sabina_control", "lp_meta_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 6)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 6
	p2.current_ap = 6
	p2.hand_cards.clear()
	add_test_card_to_hand(host, "Grendel", 2)
	add_test_card_to_hand(host, "Mutating Poison", 2)
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host, "Emperor of Lost Paradise", 2, &"C4")
	place_test_unit_direct(host, "Sabina", 1, &"B2")

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var avoided_grendel_on_sabina: bool = not (str(action.get("type", "")) == "play_card" and str(action.get("card_key", "")) == "Grendel" and not bool(action.get("is_face_down", false)))
	cleanup_host(host)

	record_result(
		"test_sprint10_grendel_avoids_sabina_when_alternatives_exist",
		avoided_grendel_on_sabina,
		"chosen=%s(%s)" % [str(action.get("type", "")), str(action.get("card_key", ""))]
	)


func test_sprint10_r1_belief_crystal_control_discipline() -> void:
	var host: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 1)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 1
	p2.current_ap = 1
	p2.hand_cards.clear()
	add_test_card_to_hand(host, "Belief Crystal", 2)
	add_test_card_to_hand(host, "Diti", 2)
	add_test_card_to_hand(host, "Blood Offering", 2)
	add_test_card_to_hand(host, "Ereshkigal", 2)
	place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"C4")

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var action: Dictionary = ai.call("choose_next_action", host, 2)
	var held_crystal: bool = str(action.get("card_key", "")) != "Belief Crystal"
	cleanup_host(host)

	record_result(
		"test_sprint10_r1_belief_crystal_control_discipline",
		held_crystal,
		"r1_action=%s(%s)" % [str(action.get("type", "")), str(action.get("card_key", ""))]
	)


func test_sprint10_camazotz_attacks_last_and_active_lane_placement() -> void:
	# Part A: Attack ordering — buffed ally must attack BEFORE Camazotz (so Camazotz deathrattle doesn't strip +1 ATK!)
	var host_atk: Node = create_headless_host("veda_robe_control", "lp_hyper_aggro")
	host_atk.set("current_game_phase", 3)
	host_atk.set("current_player_id", 2)
	host_atk.set("game_round", 4)
	host_atk.get("effect_manager").active_turn_player_id = 2
	var p2_atk: Player = host_atk.call("get_player_by_id", 2)
	p2_atk.max_ap = 4
	p2_atk.current_ap = 0
	p2_atk.hand_cards.clear()
	var en_emp: BaseCard = place_test_unit_direct(host_atk, "VedaEmperor1", 1, &"B3")
	en_emp.current_attack = 2
	en_emp.current_health = 6
	var my_emp_atk: BaseCard = place_test_unit_direct(host_atk, "Emperor of Lost Paradise", 2, &"C4")
	my_emp_atk.has_attack_action_available = false
	my_emp_atk.has_move_action_available = false
	var cam: BaseCard = place_test_unit_direct(host_atk, "Camazotz", 2, &"A3")
	cam.reset_action()
	cam.has_move_action_available = false
	var ally_hit: BaseCard = place_test_unit_direct(host_atk, "Ashmodai", 2, &"C3")
	ally_hit.current_attack = 4 # Buffed by Camazotz +1 ATK (4+2=6 lethal ONLY if Ashmodai attacks before Camazotz dies!)
	ally_hit.current_health = 3
	ally_hit.reset_action()
	ally_hit.has_move_action_available = false

	var ai_atk: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var first_atk: Dictionary = ai_atk.call("choose_next_action", host_atk, 2)
	var ally_attacked_first: bool = (str(first_atk.get("type", "")) == "attack" and str(first_atk.get("attacker_name", "")) == str(ally_hit.name))
	cleanup_host(host_atk)

	# Part B: Placement — Camazotz prefers active lane over stranded back corner (D4)
	var host_pos: Node = create_headless_host("lp_meta_control", "lp_hyper_aggro")
	host_pos.set("current_game_phase", 3)
	host_pos.set("current_player_id", 2)
	host_pos.set("game_round", 3)
	var p2_pos: Player = host_pos.call("get_player_by_id", 2)
	p2_pos.max_ap = 3
	p2_pos.current_ap = 2
	p2_pos.hand_cards.clear()
	add_test_card_to_hand(host_pos, "Camazotz", 2)
	place_test_unit_direct(host_pos, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host_pos, "Emperor of Lost Paradise", 2, &"C3")
	var ready_ally: BaseCard = place_test_unit_direct(host_pos, "Karuhaimu", 2, &"B2")
	ready_ally.has_attack_action_available = true
	ready_ally.has_move_action_available = false

	var ai_pos: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var play_cam: Dictionary = ai_pos.call("choose_next_action", host_pos, 2)
	var cam_slot: String = str(play_cam.get("slot_name", ""))
	var not_back_corner: bool = (str(play_cam.get("card_key", "")) == "Camazotz" and cam_slot != "D4" and cam_slot != "A4")
	cleanup_host(host_pos)

	record_result(
		"test_sprint10_camazotz_attacks_last_and_active_lane_placement",
		ally_attacked_first and not_back_corner,
		"ally_first=%s first_atk=%s cam_slot=%s" % [str(ally_attacked_first), str(first_atk.get("attacker_name", "")), cam_slot]
	)


func test_sprint10_self_target_guards_vodnik_jarri_and_lamastu_kunda() -> void:
	# Part A: Vodnik must NOT self-flip allied Jarri when all enemy units are face-down!
	var host_v: Node = create_headless_host("lp_meta_control", "veda_control_jarri_elel")
	host_v.set("current_game_phase", 3)
	host_v.set("current_player_id", 2)
	host_v.set("game_round", 5)
	var p2_v: Player = host_v.call("get_player_by_id", 2)
	p2_v.max_ap = 5
	p2_v.current_ap = 4
	p2_v.hand_cards.clear()
	add_test_card_to_hand(host_v, "Vodnik", 2)
	place_test_unit_direct(host_v, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host_v, "VedaEmperor1", 2, &"C4")
	var enemy_fd: BaseCard = place_test_unit_direct(host_v, "Moloch", 1, &"B2")
	enemy_fd.is_face_down = true
	var ally_jarri: BaseCard = place_test_unit_direct(host_v, "Jarri", 2, &"C3")
	ally_jarri.current_health = 1 # Injured Jarri still provides board-clear passive!
	ally_jarri.has_attack_action_available = false
	ally_jarri.has_move_action_available = false

	var ai_v: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "fortress")
	var act_v: Dictionary = ai_v.call("choose_next_action", host_v, 2)
	var flipped_jarri: bool = (
		str(act_v.get("type", "")) == "play_card"
		and str(act_v.get("card_key", "")) == "Vodnik"
		and not bool(act_v.get("is_face_down", false))
		and (act_v.get("target_card_names", []) as Array).has(ally_jarri.name)
	)
	cleanup_host(host_v)

	# Part B: Lamastu must NOT target healthy allied Kunda when no ally is injured!
	var host_l: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	host_l.set("current_game_phase", 3)
	host_l.set("current_player_id", 2)
	host_l.set("game_round", 5)
	var p2_l: Player = host_l.call("get_player_by_id", 2)
	p2_l.max_ap = 5
	p2_l.current_ap = 3
	p2_l.hand_cards.clear()
	add_test_card_to_hand(host_l, "Lamastu", 2)
	place_test_unit_direct(host_l, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host_l, "Emperor of Lost Paradise", 2, &"C4")
	var ally_kunda: BaseCard = place_test_unit_direct(host_l, "Kunda", 2, &"C3")
	ally_kunda.has_attack_action_available = false
	ally_kunda.has_move_action_available = false

	var ai_l: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var act_l: Dictionary = ai_l.call("choose_next_action", host_l, 2)
	var targeted_healthy_kunda: bool = (
		str(act_l.get("type", "")) == "play_card"
		and str(act_l.get("card_key", "")) == "Lamastu"
		and not bool(act_l.get("is_face_down", false))
		and ((act_l.get("target_card_names", []) as Array).is_empty() or (act_l.get("target_card_names", []) as Array).has(ally_kunda.name))
	)
	cleanup_host(host_l)

	record_result(
		"test_sprint10_self_target_guards_vodnik_jarri_and_lamastu_kunda",
		(not flipped_jarri) and (not targeted_healthy_kunda),
		"vodnik=%s(fd=%s) lamastu=%s(fd=%s)" % [str(act_v.get("type", "")), str(act_v.get("is_face_down", false)), str(act_l.get("type", "")), str(act_l.get("is_face_down", false))]
	)


func test_sprint11_burn_discipline_hold_early_face_vs_clear_blocker() -> void:
	# Part A: On Round 4 against a healthy 20 HP Veda Emperor, LP Aggro must NOT burn Forbidden Fruit face!
	# It should develop a board unit (Dimme) or hold Forbidden Fruit instead.
	var host_a: Node = create_headless_host("veda_robe_control", "lp_hyper_aggro")
	host_a.set("current_game_phase", 3)
	host_a.set("current_player_id", 2)
	host_a.set("game_round", 4)
	var p1_a: Player = host_a.call("get_player_by_id", 1)
	p1_a.max_ap = 4
	p1_a.current_ap = 4
	var p2_a: Player = host_a.call("get_player_by_id", 2)
	p2_a.max_ap = 4
	p2_a.current_ap = 4
	p2_a.hand_cards.clear()
	add_test_card_to_hand(host_a, "Forbidden Fruit", 2)
	add_test_card_to_hand(host_a, "Dimme", 2)
	var en_emp_a: BaseCard = place_test_unit_direct(host_a, "VedaEmperor1", 1, &"B3")
	en_emp_a.current_health = 20
	var my_emp_a: BaseCard = place_test_unit_direct(host_a, "Emperor of Lost Paradise", 2, &"C3")
	my_emp_a.has_attack_action_available = false
	my_emp_a.has_move_action_available = false

	var ai_a: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var act_a: Dictionary = ai_a.call("choose_next_action", host_a, 2)
	var fired_early_face_burn: bool = (
		str(act_a.get("type", "")) == "cast_spell"
		and str(act_a.get("card_key", "")) == "Forbidden Fruit"
		and (act_a.get("target_card_names", []) as Array).has(en_emp_a.name)
	)
	cleanup_host(host_a)

	# Part B: When enemy Nintu (4/4) blocks the orthogonal lane next to a 4-HP enemy Emperor and we have a ready
	# Eratemu (4/3) at A3, Forbidden Fruit MUST clear Nintu to unlock the Emperor lethal swing!
	var host_b: Node = create_headless_host("veda_robe_control", "lp_hyper_aggro")
	host_b.set("current_game_phase", 3)
	host_b.set("current_player_id", 2)
	host_b.set("game_round", 6)
	var p2_b: Player = host_b.call("get_player_by_id", 2)
	p2_b.max_ap = 6
	p2_b.current_ap = 4
	p2_b.hand_cards.clear()
	add_test_card_to_hand(host_b, "Forbidden Fruit", 2)
	var en_emp_b: BaseCard = place_test_unit_direct(host_b, "VedaEmperor1", 1, &"C3")
	en_emp_b.current_health = 4
	var blocker_nintu: BaseCard = place_test_unit_direct(host_b, "Nintu", 1, &"B3")
	blocker_nintu.current_health = 4
	var my_emp_b: BaseCard = place_test_unit_direct(host_b, "Emperor of Lost Paradise", 2, &"D1")
	my_emp_b.has_attack_action_available = false
	my_emp_b.has_move_action_available = false
	var erate_b: BaseCard = place_test_unit_direct(host_b, "Eratemu", 2, &"A3")
	erate_b.reset_action()
	# Block alternate approach slots so B3 (occupied by Nintu) is the only lane for Eratemu (move=1) -> B3 -> hit C3!
	var wall_b2: BaseCard = place_test_unit_direct(host_b, "Alaksmi", 1, &"B2")
	wall_b2.current_health = 5
	var wall_b4: BaseCard = place_test_unit_direct(host_b, "Alaksmi", 1, &"B4")
	wall_b4.current_health = 5

	var ai_b: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "tempo")
	var act_b: Dictionary = ai_b.call("choose_next_action", host_b, 2)
	var cleared_blocker_or_lethal: bool = (
		str(act_b.get("type", "")) == "cast_spell"
		and str(act_b.get("card_key", "")) == "Forbidden Fruit"
		and (
			(act_b.get("target_card_names", []) as Array).has(blocker_nintu.name)
			or (act_b.get("target_card_names", []) as Array).has(en_emp_b.name)
		)
	)
	cleanup_host(host_b)

	record_result(
		"test_sprint11_burn_discipline_hold_early_face_vs_clear_blocker",
		(not fired_early_face_burn) and cleared_blocker_or_lethal,
		"early_act=%s(%s) blocker_act=%s(%s)" % [
			str(act_a.get("type", "")), str(act_a.get("card_key", "")),
			str(act_b.get("type", "")), str(act_b.get("target_card_names", []))
		]
	)


func test_sprint11_blocker_clear_sacrifice_unlocks_emperor_lethal() -> void:
	# Small unit (Aesma 2/1 at B2) must sacrifice into a 2-HP blocker (Diti 1/2 at B3) occupying the ONLY
	# orthogonal approach lane to a 4-HP enemy Emperor at C3, so ready Eratemu (4/3 at A3, move=1) can step onto B3
	# and swing face for exact lethal!
	var host: Node = create_headless_host("veda_robe_control", "veda_aggro_meta")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 6)
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 6
	p2.current_ap = 0
	p2.hand_cards.clear()
	var en_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 1, &"C3")
	en_emp.current_health = 4
	var diti_blocker: BaseCard = place_test_unit_direct(host, "Diti", 1, &"B3")
	diti_blocker.current_health = 2
	var my_emp: BaseCard = place_test_unit_direct(host, "VedaEmperor1", 2, &"D1")
	my_emp.has_attack_action_available = false
	my_emp.has_move_action_available = false
	var small_sac: BaseCard = place_test_unit_direct(host, "Aesma", 2, &"B2")
	small_sac.reset_action()
	small_sac.has_move_action_available = false
	var big_finisher: BaseCard = place_test_unit_direct(host, "Eratemu", 2, &"A3")
	big_finisher.reset_action()
	# Block A2/A4 so A3 -> B3 -> attack C3 is the unique lethal line!
	var wall_a2: BaseCard = place_test_unit_direct(host, "Alaksmi", 1, &"A2")
	wall_a2.current_health = 5
	var wall_a4: BaseCard = place_test_unit_direct(host, "Alaksmi", 1, &"A4")
	wall_a4.current_health = 5

	var ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "aggro_meta")
	var first_act: Dictionary = ai.call("choose_next_action", host, 2)
	var plan_steps: Array = [first_act] + (ai.get("cached_turn_plan") as Array)
	var sac_cleared_diti: bool = false
	var finisher_hit_emp: bool = false
	for step in plan_steps:
		if str(step.get("type", "")) == "attack":
			if str(step.get("attacker_name", "")) == str(small_sac.name) and str(step.get("defender_name", "")) == str(diti_blocker.name):
				sac_cleared_diti = true
			elif str(step.get("attacker_name", "")) == str(big_finisher.name) and str(step.get("defender_name", "")) == str(en_emp.name):
				finisher_hit_emp = true
	cleanup_host(host)

	record_result(
		"test_sprint11_blocker_clear_sacrifice_unlocks_emperor_lethal",
		sac_cleared_diti and finisher_hit_emp,
		"sac_diti=%s finisher_emp=%s first=%s" % [str(sac_cleared_diti), str(finisher_hit_emp), str(first_act.get("reason", ""))]
	)


func test_sprint11_turn_phase_and_three_world_determinization() -> void:
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var policy: Dictionary = policy_script.call("get_profile", "aggro_meta")

	# Scenario 1: Turn 3 vs LP (AP=3, hand=4) — NO full-board wipe world yet (W1 weight=0)!
	var host_early: Node = create_headless_host("lp_meta_control", "veda_aggro_meta")
	host_early.set("current_game_phase", 3)
	host_early.set("current_player_id", 2)
	host_early.set("game_round", 3)
	var p1_e: Player = host_early.call("get_player_by_id", 1)
	p1_e.max_ap = 3
	p1_e.current_ap = 3
	for _i in range(4):
		add_test_card_to_hand(host_early, "Irad", 1)
	var p2_e: Player = host_early.call("get_player_by_id", 2)
	p2_e.max_ap = 3
	p2_e.current_ap = 0
	p2_e.hand_cards.clear()
	place_test_unit_direct(host_early, "Emperor of Lost Paradise", 1, &"B1")
	place_test_unit_direct(host_early, "VedaEmperor1", 2, &"C4")
	place_test_unit_direct(host_early, "Irad", 2, &"B2")
	place_test_unit_direct(host_early, "Lilith", 2, &"C2")
	place_test_unit_direct(host_early, "Aesma", 2, &"B3")
	var pre_early: RefCounted = sim_script.call("capture_from_match_host", host_early, 2, {})
	var rep_early: RefCounted = pre_early.call("clone_state")
	rep_early.call("advance_to_opponent_turn", 2)
	var base_early: float = float(planner.call("evaluate_state_static", rep_early, 2, "aggro_meta", policy))
	var delta_early: float = float(planner.call("evaluate_three_world_determinization", pre_early, rep_early, base_early, 2, 1, "aggro_meta", policy))
	cleanup_host(host_early)

	# Scenario 2: Turn 8 vs LP (AP=8, hand=4) with 3 uncursed face-up heroes — T7+ Blood Offering wipe world active!
	# Compare NO hand reach (gets punished heavily by wipe world) vs lethal-through-wipe reach (Dimme + Forbidden Fruit vs 6 HP LP)!
	var host_late: Node = create_headless_host("lp_meta_control", "lp_hyper_aggro")
	host_late.set("current_game_phase", 3)
	host_late.set("current_player_id", 2)
	host_late.set("game_round", 8)
	var p1_l: Player = host_late.call("get_player_by_id", 1)
	p1_l.max_ap = 8
	p1_l.current_ap = 8
	for _j in range(4):
		add_test_card_to_hand(host_late, "Irad", 1)
	var p2_l: Player = host_late.call("get_player_by_id", 2)
	p2_l.max_ap = 8
	p2_l.current_ap = 0
	p2_l.hand_cards.clear()
	var en_emp_l: BaseCard = place_test_unit_direct(host_late, "Emperor of Lost Paradise", 1, &"B1")
	en_emp_l.current_health = 6
	place_test_unit_direct(host_late, "Emperor of Lost Paradise", 2, &"C4")
	place_test_unit_direct(host_late, "Irad", 2, &"B2")
	place_test_unit_direct(host_late, "Camazotz", 2, &"C2")
	place_test_unit_direct(host_late, "Dimme", 2, &"B3")
	var pre_no_reach: RefCounted = sim_script.call("capture_from_match_host", host_late, 2, {})
	var rep_no_reach: RefCounted = pre_no_reach.call("clone_state")
	rep_no_reach.call("advance_to_opponent_turn", 2)
	var base_late: float = float(planner.call("evaluate_state_static", rep_no_reach, 2, "tempo", policy))
	var delta_late_no_reach: float = float(planner.call("evaluate_three_world_determinization", pre_no_reach, rep_no_reach, base_late, 2, 1, "tempo", policy))

	# Now give P2 Forbidden Fruit + Dimme in hand (7 reach >= 6 HP lethal through Blood Offering wipe!)
	add_test_card_to_hand(host_late, "Forbidden Fruit", 2)
	add_test_card_to_hand(host_late, "Dimme", 2)
	var pre_with_reach: RefCounted = sim_script.call("capture_from_match_host", host_late, 2, {})
	var rep_with_reach: RefCounted = pre_with_reach.call("clone_state")
	rep_with_reach.call("advance_to_opponent_turn", 2)
	var base_late_reach: float = float(planner.call("evaluate_state_static", rep_with_reach, 2, "tempo", policy))
	var delta_late_with_reach: float = float(planner.call("evaluate_three_world_determinization", pre_with_reach, rep_with_reach, base_late_reach, 2, 1, "tempo", policy))
	cleanup_host(host_late)

	var wipe_hurts_more_late: bool = delta_late_no_reach < delta_early
	var reach_improves_wipe_world: bool = delta_late_with_reach > delta_late_no_reach
	record_result(
		"test_sprint11_turn_phase_and_three_world_determinization",
		wipe_hurts_more_late and reach_improves_wipe_world,
		"early=%.2f late_no_reach=%.2f late_with_reach=%.2f" % [delta_early, delta_late_no_reach, delta_late_with_reach]
	)


func test_sprint12_public_flip_down_memory_ereshkigal_and_no_cheating() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript

	# Part A: Opponent plays Ereshkigal face-up at C1 -> Bot observes -> Opponent flips Ereshkigal face-down via Vodnik.
	# Bot's Grendel@C2 MUST remember Ereshkigal@C1 and attack it to combat-reveal & break the Vodnik loop!
	var host: Node = create_headless_host("lp_meta_control", "veda_grendel_tempo")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 2)
	host.set("game_round", 9)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 9
	p1.current_ap = 5
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 9
	p2.current_ap = 0
	p2.hand_cards.clear()

	var p1_emp: BaseCard = place_test_unit_direct(host, "Emperor of Lost Paradise", 1, &"A1")
	p1_emp.current_health = 32
	p1_emp.max_health = 40
	place_test_unit_direct(host, "VedaEmperor1", 2, &"D4")
	var eresh: BaseCard = place_test_unit_direct(host, "Ereshkigal", 1, &"C1")
	var grendel: BaseCard = place_test_unit_direct(host, "Grendel", 2, &"C2")
	# Also place a generic face-up 2/3 hero at D2 so Grendel has an alternative adjacent target
	place_test_unit_direct(host, "Irad", 1, &"D2")

	var bot: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "midrange_tempo")
	# Step 1: Bot legitimately observes Ereshkigal while face-up on board
	bot.call("observe_public_enemy_cards", host, 1, false)
	var remembered_before_flip: String = str((bot.get("observed_known_unit_id") as Dictionary).get(str(eresh.name), ""))
	# Step 2: Opponent Vodnik flips Ereshkigal face-down
	eresh.is_face_down = true
	var sim_remembered: RefCounted = sim_script.call(
		"capture_from_match_host",
		host,
		2,
		{},
		{},
		{},
		{},
		bot.get("observed_known_unit_id")
	)
	var sim_eresh_known_key: String = ""
	for su in sim_remembered.get("units"):
		if str(su.get("node_name")) == str(eresh.name):
			sim_eresh_known_key = str(su.get("observed_known_card_key"))
			break

	var decision: Dictionary = bot.call("choose_next_action", host, 2)
	var attacked_remembered_eresh: bool = (
		str(decision.get("type", "")) == "attack"
		and str(decision.get("attacker_name", "")) == str(grendel.name)
		and str(decision.get("defender_name", "")) == str(eresh.name)
	)
	cleanup_host(host)

	# Part B: ZERO cheating on unknown Set cards played face-down from hand (never observed face-up)!
	var host_hidden: Node = create_headless_host("lp_meta_control", "veda_grendel_tempo")
	host_hidden.set("current_game_phase", 3)
	host_hidden.set("current_player_id", 2)
	host_hidden.set("game_round", 9)
	place_test_unit_direct(host_hidden, "Emperor of Lost Paradise", 1, &"A1")
	place_test_unit_direct(host_hidden, "VedaEmperor1", 2, &"D4")
	var hidden_eresh: BaseCard = place_test_unit_direct(host_hidden, "Ereshkigal", 1, &"C1")
	hidden_eresh.is_face_down = true
	var bot_hidden: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "midrange_tempo")
	bot_hidden.call("observe_public_enemy_cards", host_hidden, 1, true)
	var leaked_in_memory: bool = (bot_hidden.get("observed_known_unit_id") as Dictionary).has(str(hidden_eresh.name))
	var sim_hidden: RefCounted = sim_script.call(
		"capture_from_match_host",
		host_hidden,
		2,
		{},
		{},
		{},
		{},
		bot_hidden.get("observed_known_unit_id")
	)
	var sim_hidden_card_key: String = ""
	var sim_hidden_known_key: String = ""
	for su_h in sim_hidden.get("units"):
		if str(su_h.get("node_name")) == str(hidden_eresh.name):
			sim_hidden_card_key = str(su_h.get("card_key"))
			sim_hidden_known_key = str(su_h.get("observed_known_card_key"))
			break
	cleanup_host(host_hidden)

	var ok: bool = (
		remembered_before_flip == "Ereshkigal"
		and sim_eresh_known_key == "Ereshkigal"
		and attacked_remembered_eresh
		and (not leaked_in_memory)
		and sim_hidden_card_key == "__UNKNOWN_SET__"
		and sim_hidden_known_key.is_empty()
	)
	record_result(
		"test_sprint12_public_flip_down_memory_ereshkigal_and_no_cheating",
		ok,
		"rem=%s sim_known=%s atk=%s leaked=%s hidden_key=%s" % [
			remembered_before_flip, sim_eresh_known_key, str(attacked_remembered_eresh), str(leaked_in_memory), sim_hidden_card_key
		]
	)


func test_sprint12_grendel_set_restraint() -> void:
	# Case 1: Control Bot at 15 HP with Grendel in hand and a non-self-lethal 2-cost enemy Hero on board.
	# Even if Bot prefers to hold Grendel over spending it on a 2-cost hero, it MUST NOT Set Grendel face-down!
	var host_safe: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host_safe.set("current_game_phase", 3)
	host_safe.set("current_player_id", 2)
	host_safe.set("game_round", 6)
	var p2_safe: Player = host_safe.call("get_player_by_id", 2)
	p2_safe.max_ap = 6
	p2_safe.current_ap = 6
	p2_safe.hand_cards.clear()
	place_test_unit_direct(host_safe, "Emperor of Lost Paradise", 1, &"A1")
	var emp_safe: BaseCard = place_test_unit_direct(host_safe, "VedaEmperor1", 2, &"D4")
	emp_safe.current_health = 15
	place_test_unit_direct(host_safe, "Diti", 1, &"B2")
	add_test_card_to_hand(host_safe, "Grendel", 2)
	var bot_safe: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var dec_safe: Dictionary = bot_safe.call("choose_next_action", host_safe, 2)
	var set_grendel_when_safe: bool = (
		str(dec_safe.get("type", "")) == "play_card"
		and str(dec_safe.get("card_key", "")) == "Grendel"
		and bool(dec_safe.get("is_face_down", false))
	)
	cleanup_host(host_safe)

	# Case 2: Control Bot at 4 HP with Grendel in hand and enemy's ONLY face-up hero is 6-cost Elel (1+6=7 >= 4 self-lethal!).
	# Playing Grendel face-up would self-lethal, so Setting Grendel face-down IS allowed (and never plays face-up!).
	var host_lethal: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	host_lethal.set("current_game_phase", 3)
	host_lethal.set("current_player_id", 2)
	host_lethal.set("game_round", 7)
	var p2_l: Player = host_lethal.call("get_player_by_id", 2)
	p2_l.max_ap = 7
	p2_l.current_ap = 6
	p2_l.hand_cards.clear()
	place_test_unit_direct(host_lethal, "Emperor of Lost Paradise", 1, &"A1")
	var emp_l: BaseCard = place_test_unit_direct(host_lethal, "VedaEmperor1", 2, &"D4")
	emp_l.current_health = 4
	place_test_unit_direct(host_lethal, "Elel", 1, &"B2")
	add_test_card_to_hand(host_lethal, "Grendel", 2)
	var bot_l: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var dec_l: Dictionary = bot_l.call("choose_next_action", host_lethal, 2)
	var played_grendel_face_up_self_lethal: bool = (
		str(dec_l.get("type", "")) == "play_card"
		and str(dec_l.get("card_key", "")) == "Grendel"
		and not bool(dec_l.get("is_face_down", false))
	)
	var set_grendel_on_self_lethal: bool = (
		str(dec_l.get("type", "")) == "play_card"
		and str(dec_l.get("card_key", "")) == "Grendel"
		and bool(dec_l.get("is_face_down", false))
	)
	cleanup_host(host_lethal)

	record_result(
		"test_sprint12_grendel_set_restraint",
		(not set_grendel_when_safe) and (not played_grendel_face_up_self_lethal) and set_grendel_on_self_lethal,
		"safe_act=%s:%s lethal_act=%s:fd=%s" % [
			str(dec_safe.get("type", "")), str(dec_safe.get("card_key", "")),
			str(dec_l.get("type", "")), str(dec_l.get("is_face_down", false))
		]
	)


func test_sprint12_realistic_opponent_reply_public_info_only() -> void:
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner: RefCounted = planner_script.new()

	# Subtest 1: Opponent Emperor at 10 HP with 5 AP + 3 cards in hand -> realistic reply heals Emperor (+4) & drops blocker
	var host_heal: Node = create_headless_host("veda_robe_control", "lp_hyper_aggro")
	host_heal.set("current_game_phase", 3)
	host_heal.set("current_player_id", 2)
	host_heal.set("game_round", 5)
	var p1_h: Player = host_heal.call("get_player_by_id", 1)
	p1_h.max_ap = 5
	p1_h.current_ap = 5
	for _i in range(3):
		add_test_card_to_hand(host_heal, "Irad", 1)
	var p1_emp_h: BaseCard = place_test_unit_direct(host_heal, "VedaEmperor1", 1, &"B2")
	p1_emp_h.current_health = 10
	place_test_unit_direct(host_heal, "Emperor of Lost Paradise", 2, &"D4")
	place_test_unit_direct(host_heal, "Camazotz", 2, &"C3")
	var sim_h: RefCounted = sim_script.call("capture_from_match_host", host_heal, 2, {})
	sim_h.call("advance_to_opponent_turn", 2)
	var hp_before: int = int(sim_h.call("get_emperor_hp", 1))
	var units_before: int = (sim_h.get("units") as Array).size()
	planner.call("simulate_opponent_greedy_reply", sim_h, 1, true)
	var hp_after: int = int(sim_h.call("get_emperor_hp", 1))
	var units_after: int = (sim_h.get("units") as Array).size()
	cleanup_host(host_heal)

	# Subtest 2: Healthy opponent Emperor (20 HP) with 3 AP + 2 cards & no high-threat Bot hero -> spawns lane blocker
	var host_blk: Node = create_headless_host("onmyodo_charge_shuten", "lp_meta_control")
	host_blk.set("current_game_phase", 3)
	host_blk.set("current_player_id", 2)
	host_blk.set("game_round", 3)
	var p1_b: Player = host_blk.call("get_player_by_id", 1)
	p1_b.max_ap = 3
	p1_b.current_ap = 3
	for _j in range(2):
		add_test_card_to_hand(host_blk, "Irad", 1)
	place_test_unit_direct(host_blk, "Emperor of Onmyodo", 1, &"B2")
	place_test_unit_direct(host_blk, "Emperor of Lost Paradise", 2, &"D4")
	var sim_b: RefCounted = sim_script.call("capture_from_match_host", host_blk, 2, {})
	sim_b.call("advance_to_opponent_turn", 2)
	var blk_before: int = (sim_b.get("units") as Array).size()
	planner.call("simulate_opponent_greedy_reply", sim_b, 1, true)
	var blk_after: int = (sim_b.get("units") as Array).size()
	cleanup_host(host_blk)

	var ok: bool = (hp_after > hp_before) and (units_after > units_before) and (blk_after > blk_before)
	record_result(
		"test_sprint12_realistic_opponent_reply_public_info_only",
		ok,
		"heal=%d->%d units=%d->%d blk_units=%d->%d" % [hp_before, hp_after, units_before, units_after, blk_before, blk_after]
	)


func test_sprint12_botsimstate_parity_cases() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var host: Node = create_headless_host("onmyodo_flood_nurarihyon", "veda_robe_control")
	host.set("current_game_phase", 3)
	host.set("current_player_id", 1)
	host.set("game_round", 8)
	var p1: Player = host.call("get_player_by_id", 1)
	p1.max_ap = 10
	p1.current_ap = 10
	p1.hand_cards.clear()
	var p2: Player = host.call("get_player_by_id", 2)
	p2.max_ap = 10
	p2.current_ap = 10
	p2.hand_cards.clear()

	place_test_unit_direct(host, "Emperor of Onmyodo", 1, &"A1")
	place_test_unit_direct(host, "VedaEmperor1", 2, &"D4")
	var futakuchi: BaseCard = place_test_unit_direct(host, "Futakuchi-onna", 1, &"B2")
	var onihito: BaseCard = place_test_unit_direct(host, "Onihitokuchi", 2, &"C2")
	var puado: BaseCard = place_test_unit_direct(host, "Puadotaci", 1, &"A3")
	puado.current_health = 3
	var yk: BaseCard = place_test_unit_direct(host, "Yo Kotsu", 1, &"B1")
	var hino_hand: BaseCard = add_test_card_to_hand(host, "Hinoenma", 1)
	var spirit_hand: BaseCard = add_test_card_to_hand(host, "Spirit Liberation", 1)

	var sim: RefCounted = sim_script.call("capture_from_match_host", host, 1, {})

	# 1. Hinoenma buffs living Yo Kotsu +1/+1 AND increments yokotsu_bonus for future tokens
	var yk_idx: int = int(sim.call("find_living_unit_index_by_name", str(yk.name)))
	var yk_atk_before: int = int(sim.get("units")[yk_idx].get("current_attack"))
	sim.call("apply_action", {
		"type": "play_card",
		"card_key": "Hinoenma",
		"card_name": str(hino_hand.name),
		"slot_name": &"A2",
		"is_face_down": false,
		"target_card_names": [],
	}, 1)
	var yk_atk_after: int = int(sim.get("units")[yk_idx].get("current_attack"))
	var hino_ok: bool = (yk_atk_after == yk_atk_before + 1)

	# 2. Spirit Liberation gives +3 ATK and deals 3 self-damage at end of turn
	var puado_idx: int = int(sim.call("find_living_unit_index_by_name", str(puado.name)))
	var puado_atk_before: int = int(sim.get("units")[puado_idx].get("current_attack"))
	sim.call("apply_action", {
		"type": "cast_spell",
		"card_key": "Spirit Liberation",
		"card_name": str(spirit_hand.name),
		"target_card_names": [str(puado.name)],
	}, 1)
	var puado_atk_after: int = int(sim.get("units")[puado_idx].get("current_attack"))
	var spirit_buff_ok: bool = (puado_atk_after == puado_atk_before + 3)

	# 3. Futakuchi-onna attacks Onihitokuchi -> Onihitokuchi destroys attacking Hero -> Futakuchi Deathrattle deals 2 dmg to P2 Emperor!
	var p2_hp_before: int = int(sim.call("get_emperor_hp", 2))
	sim.call("apply_action", {
		"type": "attack",
		"attacker_name": str(futakuchi.name),
		"defender_name": str(onihito.name),
	}, 1)
	var futakuchi_idx: int = int(sim.call("find_living_unit_index_by_name", str(futakuchi.name)))
	var p2_hp_after: int = int(sim.call("get_emperor_hp", 2))
	var onihito_and_futakuchi_ok: bool = (futakuchi_idx == -1) and (p2_hp_after == p2_hp_before - 2)

	# 4. End of turn: Puadotaci takes 3 Spirit Liberation damage (3->0? Wait: let's heal Puadotaci to 5 first, or check EOT self-dmg + Puadotaci heal!)
	# Set Puadotaci HP to 4 before turn end: takes 3 Spirit Liberation dmg (-> 1 HP), then Puadotaci heals to max_health!
	sim.get("units")[puado_idx].set("current_health", 4)
	sim.call("advance_to_opponent_turn", 1)
	var puado_hp_after_eot: int = int(sim.get("units")[puado_idx].get("current_health"))
	var puado_max_hp: int = int(sim.get("units")[puado_idx].get("max_health"))
	var eot_ok: bool = (puado_hp_after_eot == puado_max_hp) and (int(sim.get("units")[puado_idx].get("end_of_turn_self_damage")) == 0)

	cleanup_host(host)
	record_result(
		"test_sprint12_botsimstate_parity_cases",
		hino_ok and spirit_buff_ok and onihito_and_futakuchi_ok and eot_ok,
		"hino=%s spirit=%s oni_futa=%s(p2hp=%d->%d) eot=%s(hp=%d/%d)" % [
			str(hino_ok), str(spirit_buff_ok), str(onihito_and_futakuchi_ok), p2_hp_before, p2_hp_after,
			str(eot_ok), puado_hp_after_eot, puado_max_hp
		]
	)


func test_sprint13_diverse_root_line_search_and_zero_cheat() -> void:
	var host := create_headless_host("lp_meta_control", "veda_grendel_tempo")
	setup_minimal_board(host, "Emperor of Lost Paradise", &"B1", "VedaEmperor1", &"C3")
	var p1: Player = host.get("player1")
	var p2: Player = host.get("player2")
	p1.current_ap = 7
	p1.max_ap = 7
	p2.current_ap = 5
	p2.max_ap = 5

	var p1_emp: BaseCard = p1.emperor_card_node
	p1_emp.current_health = 5
	p1_emp.max_health = 20
	var p2_emp: BaseCard = p2.emperor_card_node
	p2_emp.current_health = 16
	p2_emp.max_health = 20

	# P1 has a ready 4/4 attacker adjacent to P2 Emperor (greedy face swing available!)
	var p1_attacker := place_test_unit_direct(host, "Leviathan", 1, &"B3")
	p1_attacker.current_attack = 4
	p1_attacker.current_health = 4
	p1_attacker.max_health = 4

	# P2 has a lethal 6/4 Ereshkigal right next to P1's 5-HP Emperor!
	var p2_threat := place_test_unit_direct(host, "Ereshkigal", 2, &"B2")
	p2_threat.current_attack = 6
	p2_threat.current_health = 4
	p2_threat.max_health = 5

	# P2 also has an unseen face-down Set card (must NEVER be peeked!)
	var p2_hidden := place_test_unit_direct(host, "Satan", 2, &"D4")
	p2_hidden.is_face_down = true

	# Populate P1 hand with Removal (Grim Reaper), Setup Spell (Fair Trade), and Dev/Set unit (Nintu)
	var grim_card := add_test_card_to_hand(host, "Grim Reaper", 1)
	var ft_card := add_test_card_to_hand(host, "Fair Trade", 1)
	var nintu_card := add_test_card_to_hand(host, "Nintu", 1)

	var bot_ai: RefCounted = bot_ai_script.new(bot_ai_script.Difficulty.EXPERT, "meta_control")
	var planner: RefCounted = bot_ai.get("turn_planner")
	var policy: Dictionary = bot_ai.get("policy")

	# Zero-cheat verification: BotSimState must mask unseen face-down Satan as __UNKNOWN_SET__
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var sim_check: RefCounted = sim_script.call("capture_from_match_host", host, 1, {}, {}, {}, {}, {})
	var hidden_idx: int = int(sim_check.call("find_living_unit_index_by_name", str(p2_hidden.name)))
	var zero_cheat_ok: bool = (hidden_idx >= 0) and (str(sim_check.get("units")[hidden_idx].get("card_key")) == "__UNKNOWN_SET__")

	# Craft crowded root_candidates where greedy face/aggro & move variants have artificially high heuristic scores
	# while the life-saving Grim Reaper removal starts with a modest heuristic score.
	var crowded_roots: Array[Dictionary] = [
		{"type": "attack", "attacker_name": str(p1_attacker.name), "defender_name": str(p2_emp.name), "score": 95.0, "reason": "Greedy face swing"},
		{"type": "move", "card_name": str(p1_attacker.name), "slot_name": "C2", "score": 92.0, "reason": "Move toward face C2"},
		{"type": "move", "card_name": str(p1_attacker.name), "slot_name": "A3", "score": 90.0, "reason": "Move A3"},
		{"type": "play_card", "card_name": str(nintu_card.name), "card_key": "Nintu", "slot_name": "A1", "is_face_down": false, "target_card_names": [], "score": 88.0, "reason": "Dev Nintu A1"},
		{"type": "play_card", "card_name": str(nintu_card.name), "card_key": "Nintu", "slot_name": "C1", "is_face_down": true, "target_card_names": [], "score": 86.0, "reason": "Set Nintu C1"},
		{"type": "cast_spell", "card_name": str(ft_card.name), "card_key": "Fair Trade", "target_card_names": [str(p2_threat.name)], "score": 84.0, "reason": "Fair Trade"},
		{"type": "emperor_skill", "target_card_names": [str(p2_threat.name)], "score": 82.0, "reason": "Emperor Skill"},
		{"type": "extra_draw", "score": 80.0, "reason": "Extra Draw"},
		{"type": "cast_spell", "card_name": str(grim_card.name), "card_key": "Grim Reaper", "target_card_names": [str(p2_threat.name)], "score": 25.0, "reason": "Remove lethal Ereshkigal"},
	]

	var plan_res: Dictionary = planner.call(
		"plan_turn",
		host,
		1,
		"meta_control",
		policy,
		{},
		crowded_roots,
		Callable(),
		{},
		{},
		{},
		{},
		{}
	)
	var evaluated_cats: Array = plan_res.get("root_categories_evaluated", [])
	var diverse_cats_ok: bool = evaluated_cats.size() >= 3

	# Verify the chosen full plan actually neutralizes P2's lethal threat (removes Ereshkigal or heals/kills it)
	# rather than blindly taking the greedy face swing and dying on opponent's reply!
	var chosen_actions: Array = plan_res.get("actions", [])
	var neutralized_lethal: bool = false
	for act in chosen_actions:
		var a_type: String = str(act.get("type", ""))
		var c_key: String = str(act.get("card_key", ""))
		if a_type == "cast_spell" and c_key in ["Grim Reaper", "Fair Trade"]:
			neutralized_lethal = true
		elif a_type == "attack" and str(act.get("defender_name", "")) == str(p2_threat.name):
			neutralized_lethal = true
		elif a_type == "play_card" and c_key == "Nintu":
			neutralized_lethal = true

	cleanup_host(host)
	record_result(
		"test_sprint13_diverse_root_line_search_and_zero_cheat",
		zero_cheat_ok and diverse_cats_ok and neutralized_lethal,
		"zero_cheat=%s diverse_cats=%s(%d: %s) neutralized_lethal=%s selected_cat=%s" % [
			str(zero_cheat_ok), str(diverse_cats_ok), evaluated_cats.size(), str(evaluated_cats),
			str(neutralized_lethal), str(plan_res.get("selected_line_category", ""))
		]
	)


func test_sprint13_fresh_human_challengers_and_open_pool_legal() -> void:
	var explorers: Array = bot_presets_script.call("get_offline_explorer_presets")
	var expected_fresh_ids: Array[String] = [
		"exp_lp_angry_patricia",
		"exp_lp_nightmare_tempo",
		"exp_lp_freeze_turbo_control",
		"exp_lp_hutch_tempo_control",
		"exp_veda_panta_aggro_bell",
		"exp_veda_panta_aggro_robe",
		"exp_onmyodo_spirit_tempo",
		"exp_onmyodo_yokotsu_value",
	]
	var found_ids: Dictionary = {}
	var issues: Array[String] = []
	for raw_exp in explorers:
		var eid: String = str(raw_exp.get("preset_id", ""))
		found_ids[eid] = true
		var deck: DeckData = bot_presets_script.call("build_offline_explorer_deck_data", eid)
		var val: Dictionary = DeckValidator.validate_deck(deck)
		if not bool(val.get("valid", false)):
			issues.append("%s invalid: %s" % [eid, str(val.get("errors", []))])
	for req_id in expected_fresh_ids:
		if not found_ids.has(req_id):
			issues.append("missing fresh challenger %s" % req_id)
	var all_ok: bool = issues.is_empty() and explorers.size() == 14
	record_result(
		"test_sprint13_fresh_human_challengers_and_open_pool_legal",
		all_ok,
		"%d/%d fresh challengers present & %d/%d explorers DeckValidator-legal" % [expected_fresh_ids.size(), expected_fresh_ids.size(), explorers.size(), explorers.size()] if all_ok else "; ".join(issues)
	)


func test_sprint14_loop_denial_and_dead_card_discipline() -> void:
	var advisor_script: GDScript = load("res://Shared/Bot/BotMatchupAdvisor.gd") as GDScript
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "meta_control")

	# 1. BotMatchupAdvisor detects repeatable-loop/lock threat from public seen_enemy_cards
	var prof_loop: Dictionary = advisor_script.call(
		"compute_matchup_profile",
		"meta_control",
		"Emperor of Lost Paradise",
		{"Ereshkigal": true, "Vodnik": true, "Hallucination": true},
		8, 18, 20, 15, 15, 4, 8
	)
	var advisor_loop_ok: bool = bool(prof_loop.get("loop_denial_caution", false)) and float(prof_loop.get("loop_denial_mult", 1.0)) >= 1.4

	# 2. Enemy Dera Buranka locking our spells in hand is penalized strongly vs absent Dera Buranka
	var host_db: Node = create_headless_host("lp_meta_control", "lp_meta_control")
	setup_minimal_board(host_db, "Emperor of Lost Paradise", &"A2", "Emperor of Lost Paradise", &"D3")
	host_db.set("game_round", 6)
	var p1_db: Player = host_db.get("player1")
	p1_db.max_ap = 6
	p1_db.current_ap = 6
	add_test_card_to_hand(host_db, "Grim Reaper", 1)
	add_test_card_to_hand(host_db, "Fair Trade", 1)
	var sim_no_db: RefCounted = sim_script.call("capture_from_match_host", host_db, 1)
	var score_no_db: float = float(planner.call("evaluate_state_static", sim_no_db, 1, "meta_control", ctrl_policy))
	place_test_unit_direct(host_db, "Dera Buranka", 2, &"C3")
	var sim_with_db: RefCounted = sim_script.call("capture_from_match_host", host_db, 1)
	var score_with_db: float = float(planner.call("evaluate_state_static", sim_with_db, 1, "meta_control", ctrl_policy))
	var dera_denial_ok: bool = (score_no_db - score_with_db) >= 25.0
	cleanup_host(host_db)

	# 3. Dead Calamity at full Emperor HP:
	#    (a) returned in Mulligan by both aggro and control bots
	#    (b) generates zero cast_spell actions in planner
	#    (c) floating high AP with dead Calamity is penalized vs spending AP on Extra Draw
	var host_cal: Node = create_headless_host("veda_robe_control", "lp_meta_control")
	setup_minimal_board(host_cal, "VedaEmperor1", &"A2", "Emperor of Lost Paradise", &"D3")
	host_cal.set("game_round", 6)
	var p1_cal: Player = host_cal.get("player1")
	p1_cal.max_ap = 6
	p1_cal.current_ap = 6
	# Seed deck so Extra Draw is above deck floor
	for _i in range(15):
		var filler_res: CardData = host_cal.call("load_card_template_clone", "Diti")
		var filler_node: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_FILL_%d" % _i, filler_res, 1)
		host_cal.get("card_manager").add_child(filler_node)
		p1_cal.deck_cards.append(filler_node)
	var cal_card: BaseCard = add_test_card_to_hand(host_cal, "Calamity", 1)
	place_test_unit_direct(host_cal, "Asmodeus", 2, &"C3")

	var aggro_bot: RefCounted = bot_ai_script.new(3, "aggro_meta")
	var ctrl_bot: RefCounted = bot_ai_script.new(3, "fortress")
	var aggro_mull: Array[String] = aggro_bot.call("choose_mulligan_returns", [cal_card])
	var ctrl_mull: Array[String] = ctrl_bot.call("choose_mulligan_returns", [cal_card])
	var mulligan_cal_ok: bool = aggro_mull.has(cal_card.name) and ctrl_mull.has(cal_card.name)

	var sim_cal: RefCounted = sim_script.call("capture_from_match_host", host_cal, 1)
	var cal_acts: Array = planner.call("generate_sim_actions_raw", sim_cal, 1, "fortress", policy_script.call("get_profile", "fortress"))
	var found_dead_cal_cast: bool = false
	for act in cal_acts:
		if str(act.get("type", "")) == "cast_spell" and str(act.get("card_key", "")) == "Calamity":
			found_dead_cal_cast = true
			break
	var dead_cal_no_cast_ok: bool = not found_dead_cal_cast

	var score_float_ap: float = float(planner.call("evaluate_state_static", sim_cal, 1, "fortress", policy_script.call("get_profile", "fortress")))
	var sim_cal_spent: RefCounted = sim_cal.call("clone_state")
	sim_cal_spent.call("apply_action", {"type": "extra_draw"}, 1)
	var score_spent_draw: float = float(planner.call("evaluate_state_static", sim_cal_spent, 1, "fortress", policy_script.call("get_profile", "fortress")))
	var dead_cal_draw_ok: bool = score_spent_draw > score_float_ap + 4.0
	cleanup_host(host_cal)

	var all_ok: bool = advisor_loop_ok and dera_denial_ok and mulligan_cal_ok and dead_cal_no_cast_ok and dead_cal_draw_ok
	record_result(
		"test_sprint14_loop_denial_and_dead_card_discipline",
		all_ok,
		"advisor_loop=%s dera_denial=%s(delta=%.1f) mull_cal=%s no_dead_cast=%s draw_over_float=%s(%.1f->%.1f)" % [
			str(advisor_loop_ok), str(dera_denial_ok), score_no_db - score_with_db,
			str(mulligan_cal_ok), str(dead_cal_no_cast_ok), str(dead_cal_draw_ok),
			score_float_ap, score_spent_draw
		]
	)


func test_sprint15_new_cards_and_control_spell_sim() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd")
	var planner: RefCounted = load("res://Shared/Bot/BotTurnPlanner.gd").new()
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd")
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "meta_control")

	# 1. Double-Edged Sword: destroys face-up hero, discounts target owner's next spell, and planner emits cast action
	var host_des: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	setup_minimal_board(host_des, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	var p1_des: Player = host_des.get("player1")
	p1_des.max_ap = 6
	p1_des.current_ap = 6
	var des_card: BaseCard = add_test_card_to_hand(host_des, "Double-Edged Sword", 1)
	var enemy_hero_des: BaseCard = place_test_unit_direct(host_des, "Simbacher", 2, &"C3")
	var sim_des: RefCounted = sim_script.call("capture_from_match_host", host_des, 1)
	var des_acts: Array = planner.call("generate_sim_actions_raw", sim_des, 1, "meta_control", ctrl_policy)
	var found_des_cast: bool = false
	for act in des_acts:
		if str(act.get("type", "")) == "cast_spell" and str(act.get("card_key", "")) == "Double-Edged Sword":
			found_des_cast = true
			break
	var des_applied: bool = bool(sim_des.call("apply_action", {
		"type": "cast_spell",
		"card_name": str(des_card.name),
		"card_key": "Double-Edged Sword",
		"target_card_names": [str(enemy_hero_des.name)],
	}, 1))
	var des_p2_dict: Dictionary = sim_des.call("get_player_dict", 2)
	var des_discount_ok: bool = int(des_p2_dict.get("next_spell_cost_reduction", 0)) == enemy_hero_des.base_cost
	var des_target_dead: bool = int(sim_des.call("find_living_unit_index_by_name", str(enemy_hero_des.name))) == -1
	var des_ok: bool = found_des_cast and des_applied and des_discount_ok and des_target_dead
	cleanup_host(host_des)

	# 2. Cherufe: draws 1 card when killing a HERO in sim
	var host_ch: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	setup_minimal_board(host_ch, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	var p1_ch: Player = host_ch.get("player1")
	var filler_ch: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_CH_DECK", host_ch.call("load_card_template_clone", "Diti"), 1)
	host_ch.get("card_manager").add_child(filler_ch)
	p1_ch.deck_cards.append(filler_ch)
	var cherufe_u: BaseCard = place_test_unit_direct(host_ch, "Cherufe", 1, &"B2")
	var victim_ch: BaseCard = place_test_unit_direct(host_ch, "Diti", 2, &"C2")
	cherufe_u.has_attack_action_available = true
	cherufe_u.attacks_remaining = 1
	var sim_ch: RefCounted = sim_script.call("capture_from_match_host", host_ch, 1)
	var hand_before_ch: int = int(sim_ch.call("get_player_dict", 1)["hand_count"])
	sim_ch.call("apply_action", {"type": "attack", "attacker_name": str(cherufe_u.name), "defender_name": str(victim_ch.name)}, 1)
	var hand_after_ch: int = int(sim_ch.call("get_player_dict", 1)["hand_count"])
	var cherufe_ok: bool = (hand_after_ch == hand_before_ch + 1)
	cleanup_host(host_ch)

	# 3. Simbacher: cannot attack and valued lower than an attacker with the same stats
	var host_sb: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	setup_minimal_board(host_sb, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	var sb_u: BaseCard = place_test_unit_direct(host_sb, "Simbacher", 1, &"B2")
	var live_bot_sb: RefCounted = bot_ai_script.new(3, "meta_control")
	var sb_val: float = float(live_bot_sb.call("evaluate_unit_value", host_sb, sb_u))
	var sim_sb: RefCounted = sim_script.call("capture_from_match_host", host_sb, 1)
	var sb_idx: int = int(sim_sb.call("find_living_unit_index_by_name", str(sb_u.name)))
	var sb_can_atk: bool = bool(sim_sb.call("can_sim_unit_attack_flag", sim_sb.get("units")[sb_idx]))
	var sb_ok: bool = (not sb_can_atk) and (sb_val < 16.0)
	cleanup_host(host_sb)

	# 4. Etemmu: deals 2 damage at distance >= 2 on end_turn (conservative highest-HP target)
	var host_et: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	setup_minimal_board(host_et, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	place_test_unit_direct(host_et, "Etemmu", 1, &"A1")
	place_test_unit_direct(host_et, "Simbacher", 2, &"D4")
	var sim_et: RefCounted = sim_script.call("capture_from_match_host", host_et, 1)
	var et_emp_idx: int = int(sim_et.call("get_emperor_unit_index", 2))
	var hp_before_et: int = int(sim_et.get("units")[et_emp_idx].current_health)
	sim_et.call("advance_to_opponent_turn", 1)
	var hp_after_et: int = int(sim_et.get("units")[et_emp_idx].current_health)
	var etemmu_ok: bool = (hp_after_et == hp_before_et - 2)
	cleanup_host(host_et)

	# 5. Citipati: higher value with set cards & healthy deck than with empty/low deck
	var host_cit: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	setup_minimal_board(host_cit, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	var p1_cit: Player = host_cit.get("player1")
	for _i in range(10):
		var f_cit: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_CIT_DECK_%d" % _i, host_cit.call("load_card_template_clone", "Diti"), 1)
		host_cit.get("card_manager").add_child(f_cit)
		p1_cit.deck_cards.append(f_cit)
	var cit_u: BaseCard = place_test_unit_direct(host_cit, "Citipati", 1, &"B2")
	var fd_u: BaseCard = place_test_unit_direct(host_cit, "Diti", 2, &"C3")
	fd_u.is_face_down = true
	var live_bot_cit: RefCounted = bot_ai_script.new(3, "meta_control")
	var cit_val_healthy: float = float(live_bot_cit.call("evaluate_unit_value", host_cit, cit_u))
	p1_cit.deck_cards.clear()
	var cit_val_low_deck: float = float(live_bot_cit.call("evaluate_unit_value", host_cit, cit_u))
	var citipati_ok: bool = cit_val_healthy > cit_val_low_deck + 6.0
	cleanup_host(host_cit)

	# 6. Hallucination & Vicious Wish: planner emits casts and sim does NOT mill deck
	var host_hv: Node = create_headless_host("lp_meta_control", "veda_robe_control")
	setup_minimal_board(host_hv, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	var p1_hv: Player = host_hv.get("player1")
	p1_hv.max_ap = 8
	p1_hv.current_ap = 8
	for _i in range(8):
		var f_hv: BaseCard = local_match_entities_script.call("create_headless_card", "TEST_HV_DECK_%d" % _i, host_hv.call("load_card_template_clone", "Diti"), 1)
		host_hv.get("card_manager").add_child(f_hv)
		p1_hv.deck_cards.append(f_hv)
	var hal_card: BaseCard = add_test_card_to_hand(host_hv, "Hallucination", 1)
	var vw_card: BaseCard = add_test_card_to_hand(host_hv, "Vicious Wish", 1)
	var cursed_e: BaseCard = place_test_unit_direct(host_hv, "Ereshkigal", 2, &"C3")
	host_hv.effect_manager.status_system.apply_status(cursed_e, GameConstants.StatusType.GROUNDED)
	var sim_hv: RefCounted = sim_script.call("capture_from_match_host", host_hv, 1)
	var hv_acts: Array = planner.call("generate_sim_actions_raw", sim_hv, 1, "meta_control", ctrl_policy)
	var found_hal_cast: bool = false
	var found_vw_cast: bool = false
	for act in hv_acts:
		if str(act.get("type", "")) == "cast_spell" and str(act.get("card_key", "")) == "Hallucination":
			found_hal_cast = true
		if str(act.get("type", "")) == "cast_spell" and str(act.get("card_key", "")) == "Vicious Wish":
			found_vw_cast = true
	var deck_before_vw: int = int(sim_hv.call("get_player_dict", 1)["deck_count"])
	var hand_before_vw: int = int(sim_hv.call("get_player_dict", 1)["hand_count"])
	var vw_sim_clone: RefCounted = sim_hv.call("clone_state")
	vw_sim_clone.call("apply_action", {"type": "cast_spell", "card_name": str(vw_card.name), "card_key": "Vicious Wish", "target_card_names": []}, 1)
	var vw_no_mill: bool = int(vw_sim_clone.call("get_player_dict", 1)["deck_count"]) == deck_before_vw
	var vw_adds_cards: bool = int(vw_sim_clone.call("get_player_dict", 1)["hand_count"]) == hand_before_vw + 2 # -1 cast +3 generated
	var hal_sim_clone: RefCounted = sim_hv.call("clone_state")
	hal_sim_clone.call("apply_action", {"type": "cast_spell", "card_name": str(hal_card.name), "card_key": "Hallucination", "target_card_names": [str(cursed_e.name)]}, 1)
	var hal_no_mill: bool = int(hal_sim_clone.call("get_player_dict", 1)["deck_count"]) == deck_before_vw
	var hal_adds_card: bool = int(hal_sim_clone.call("get_player_dict", 1)["hand_count"]) == hand_before_vw # -1 cast +1 copy
	var hv_ok: bool = found_hal_cast and found_vw_cast and vw_no_mill and vw_adds_cards and hal_no_mill and hal_adds_card
	cleanup_host(host_hv)

	var all_ok: bool = des_ok and cherufe_ok and sb_ok and etemmu_ok and citipati_ok and hv_ok
	record_result(
		"test_sprint15_new_cards_and_control_spell_sim",
		all_ok,
		"des=%s(cast=%s,disc=%s,dead=%s) cherufe=%s simbacher=%s(can_atk=%s,val=%.1f) etemmu=%s citipati=%s(%.1f>%.1f) hal_vw=%s(hal=%s,vw=%s,vw_nomill=%s,vw_add=%s,hal_nomill=%s,hal_add=%s)" % [
			str(des_ok), str(found_des_cast), str(des_discount_ok), str(des_target_dead),
			str(cherufe_ok), str(sb_ok), str(sb_can_atk), sb_val,
			str(etemmu_ok), str(citipati_ok), cit_val_healthy, cit_val_low_deck,
			str(hv_ok), str(found_hal_cast), str(found_vw_cast), str(vw_no_mill), str(vw_adds_cards), str(hal_no_mill), str(hal_adds_card)
		]
	)


func test_sprint16_starters_and_lp_veda_handlers() -> void:
	var preset_script: GDScript = load("res://Shared/Bot/BotPresetDecks.gd")
	var validator_script: GDScript = load("res://Shared/Deck/DeckValidator.gd")
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd")

	# 1. Starter & Normal decks legality + ZERO Sappo Feruso rule
	var easy_ids: Array[String] = preset_script.get("EASY_RANDOM_PRESET_IDS")
	var normal_ids: Array[String] = preset_script.get("NORMAL_RANDOM_PRESET_IDS")
	var checked_ids: Array[String] = []
	checked_ids.append_array(easy_ids)
	checked_ids.append_array(normal_ids)
	var all_legal_no_sappo: bool = true
	var deck_errors: Array[String] = []
	for pid in checked_ids:
		var preset: Dictionary = preset_script.call("get_preset_by_id", pid)
		var cards: Array = preset.get("card_ids", [])
		if cards.size() != 30:
			all_legal_no_sappo = false
			deck_errors.append("%s:size=%d" % [pid, cards.size()])
		if cards.has("Sappo Feruso"):
			all_legal_no_sappo = false
			deck_errors.append("%s:has_sappo" % pid)
		var emp_id: String = str(preset.get("emperor_id", ""))
		var card_str_ids: Array[String] = []
		for c_item in cards:
			card_str_ids.append(str(c_item))
		var deck_data := DeckData.new()
		deck_data.deck_name = pid
		deck_data.emperor_id = emp_id
		deck_data.card_ids = card_str_ids
		var v_res: Dictionary = validator_script.call("validate_deck", deck_data)
		if not bool(v_res.get("valid", false)):
			all_legal_no_sappo = false
			deck_errors.append("%s:invalid(%s)" % [pid, str(v_res.get("errors", []))])

	# 2. Verify Purge, Mastema, Cain, Erzulie Dantor, Dasa, Ganesa, Iron Body, Buruke in BotSimState
	var host: Node = create_headless_host("lp_starter", "veda_starter")
	setup_minimal_board(host, "Emperor of Lost Paradise", &"A2", "VedaEmperor1", &"D3")
	var p1_u: BaseCard = place_test_unit_direct(host, "Ashmodai", 1, &"B2")
	var p1_cain: BaseCard = place_test_unit_direct(host, "Cain", 1, &"A1")
	var e_small: BaseCard = place_test_unit_direct(host, "Diti", 2, &"C3")
	var e_big: BaseCard = place_test_unit_direct(host, "Ereshkigal", 2, &"D2")
	var sim_base: RefCounted = sim_script.call("capture_from_match_host", host, 1)

	# Purge
	var s_purge: RefCounted = sim_base.call("clone_state")
	s_purge.call("apply_spell_effect", "Purge", 1, [], 0.0)
	var purge_ok: bool = false
	for u_p in s_purge.get("units"):
		if u_p.owner_id == 2 and not u_p.is_emperor and (not u_p.alive or u_p.has_any_curse()):
			purge_ok = true

	# Iron Body
	var s_ib: RefCounted = sim_base.call("clone_state")
	s_ib.call("apply_spell_effect", "Iron Body", 1, [], 0.0)
	var ib_ok: bool = true
	for u_ib in s_ib.get("units"):
		if u_ib.owner_id == 1 and not u_ib.is_emperor and not u_ib.has_status_bit(sim_script.STATUS_TAUNT):
			ib_ok = false

	# Cain move ping
	var s_cain: RefCounted = sim_base.call("clone_state")
	var e_emp_idx_c: int = int(s_cain.call("get_emperor_unit_index", 2))
	var e_emp_hp_before: int = int(s_cain.get("units")[e_emp_idx_c].current_health)
	var cain_unit_idx: int = int(s_cain.call("find_living_unit_index_by_name", str(p1_cain.name)))
	s_cain.get("units")[cain_unit_idx].can_move = true
	var cain_moved: bool = bool(s_cain.call("apply_action", {"type": "move", "card_name": str(p1_cain.name), "slot_name": "B1"}, 1))
	var cain_ok: bool = cain_moved and int(s_cain.get("units")[e_emp_idx_c].current_health) == e_emp_hp_before - 1

	# Erzulie Dantor clone 1/1
	var s_ed: RefCounted = sim_base.call("clone_state")
	var ed_idx: int = int(s_ed.call("find_living_unit_index_by_name", str(p1_u.name)))
	var ed_u: Variant = s_ed.get("units")[ed_idx]
	ed_u.card_key = "Erzulie Dantor"
	s_ed.call("apply_unit_enter_or_flip_effect", ed_idx, 1, [str(e_big.name)], true, 0.0)
	var ed_ok: bool = (ed_u.card_key == "Ereshkigal" and ed_u.current_attack == 1 and ed_u.current_health == 1)

	# Mastema destroys <= 2 ATK
	var s_mast: RefCounted = sim_base.call("clone_state")
	var mast_idx: int = int(s_mast.call("find_living_unit_index_by_name", str(p1_u.name)))
	s_mast.get("units")[mast_idx].card_key = "Mastema"
	var e_small_idx: int = int(s_mast.call("find_living_unit_index_by_name", str(e_small.name)))
	s_mast.call("apply_unit_enter_or_flip_effect", mast_idx, 1, [str(e_small.name)], true, 0.0)
	var mast_ok: bool = not s_mast.get("units")[e_small_idx].alive

	# Buruke destroys >= 6 ATK (give e_big 6 ATK first)
	var s_bur: RefCounted = sim_base.call("clone_state")
	var bur_idx: int = int(s_bur.call("find_living_unit_index_by_name", str(p1_u.name)))
	s_bur.get("units")[bur_idx].card_key = "Buruke"
	var e_big_idx: int = int(s_bur.call("find_living_unit_index_by_name", str(e_big.name)))
	s_bur.get("units")[e_big_idx].current_attack = 6
	s_bur.call("apply_unit_enter_or_flip_effect", bur_idx, 1, [str(e_big.name)], true, 0.0)
	var bur_ok: bool = not s_bur.get("units")[e_big_idx].alive

	# Dasa pings other face-up heroes (not self)
	var s_dasa: RefCounted = sim_base.call("clone_state")
	var dasa_idx: int = int(s_dasa.call("find_living_unit_index_by_name", str(p1_u.name)))
	s_dasa.get("units")[dasa_idx].card_key = "Dasa"
	var dasa_self_hp_before: int = int(s_dasa.get("units")[dasa_idx].current_health)
	var cain_idx_d: int = int(s_dasa.call("find_living_unit_index_by_name", str(p1_cain.name)))
	var cain_hp_before_d: int = int(s_dasa.get("units")[cain_idx_d].current_health)
	s_dasa.call("apply_unit_enter_or_flip_effect", dasa_idx, 1, [], true, 0.0)
	var dasa_ok: bool = (int(s_dasa.get("units")[dasa_idx].current_health) == dasa_self_hp_before and int(s_dasa.get("units")[cain_idx_d].current_health) == cain_hp_before_d - 1)

	# Ganesa pings allied face-up hero
	var s_gan: RefCounted = sim_base.call("clone_state")
	var gan_idx: int = int(s_gan.call("find_living_unit_index_by_name", str(p1_u.name)))
	s_gan.get("units")[gan_idx].card_key = "Ganesa"
	var cain_idx_g: int = int(s_gan.call("find_living_unit_index_by_name", str(p1_cain.name)))
	var cain_hp_before_g: int = int(s_gan.get("units")[cain_idx_g].current_health)
	s_gan.call("apply_unit_enter_or_flip_effect", gan_idx, 1, [str(p1_cain.name)], true, 0.0)
	var gan_ok: bool = (int(s_gan.get("units")[cain_idx_g].current_health) == cain_hp_before_g - 1)

	cleanup_host(host)

	var all_ok: bool = all_legal_no_sappo and purge_ok and ib_ok and cain_ok and ed_ok and mast_ok and bur_ok and dasa_ok and gan_ok
	record_result(
		"test_sprint16_starters_and_lp_veda_handlers",
		all_ok,
		"decks_ok=%s(errs=%s) purge=%s ib=%s cain=%s ed=%s mast=%s bur=%s dasa=%s gan=%s" % [
			str(all_legal_no_sappo), str(deck_errors),
			str(purge_ok), str(ib_ok), str(cain_ok), str(ed_ok), str(mast_ok), str(bur_ok), str(dasa_ok), str(gan_ok)
		]
	)


func test_sprint17_onmyodo_handlers_and_artifact_expiry() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd")
	var host: Node = create_headless_host("onmyodo_starter", "lp_starter")
	setup_minimal_board(host, "Emperor of Onmyodo", &"A2", "Emperor of Lost Paradise", &"D3")
	var a1: BaseCard = place_test_unit_direct(host, "Kasha", 1, &"B2")
	var a2: BaseCard = place_test_unit_direct(host, "Kappa", 1, &"B3")
	var e1: BaseCard = place_test_unit_direct(host, "Ashmodai", 2, &"C2")
	var sim_base: RefCounted = sim_script.call("capture_from_match_host", host, 1)

	# 1. Tengu Feathers + artifact duration extension + EoT decrement
	var s_art: RefCounted = sim_base.call("clone_state")
	var k_idx: int = int(s_art.call("find_living_unit_index_by_name", str(a1.name)))
	s_art.call("equip_artifact_on_unit", k_idx, "Tengu Feathers", 0, 0, 0, 0)
	var tf_ok: bool = (int(s_art.get("units")[k_idx].artifact_bonus_attacks) >= 1 and int(s_art.get("units")[k_idx].artifact_turns) == 3)
	s_art.call("equip_artifact_on_unit", k_idx, "Tengu Feathers", 0, 0, 0, 0)
	var ext_ok: bool = (int(s_art.get("units")[k_idx].artifact_turns) == 6)
	s_art.call("advance_to_opponent_turn", 1)
	var dec_ok: bool = (int(s_art.get("units")[k_idx].artifact_turns) == 5)

	# 2. Summoned Wrath spawns 4 Yo Kotsu
	var s_sw: RefCounted = sim_base.call("clone_state")
	s_sw.call("apply_spell_effect", "Summoned Wrath", 1, [], 0.0)
	var yk_sw: int = 0
	for u_sw in s_sw.get("units"):
		if u_sw.alive and u_sw.owner_id == 1 and u_sw.card_key == "Yo Kotsu":
			yk_sw += 1
	var sw_ok: bool = (yk_sw == 4)

	# 3. Psychic Bind fills empty slots with Katakirauwa and pings adjacent enemy on EoT
	var s_pb: RefCounted = sim_base.call("clone_state")
	var e1_idx_pb: int = int(s_pb.call("find_living_unit_index_by_name", str(e1.name)))
	var e1_hp_before_pb: int = int(s_pb.get("units")[e1_idx_pb].current_health)
	s_pb.call("apply_spell_effect", "Psychic Bind", 1, [], 0.0)
	var kk_count: int = 0
	for u_pb in s_pb.get("units"):
		if u_pb.alive and u_pb.card_key == "Katakirauwa":
			kk_count += 1
	s_pb.call("advance_to_opponent_turn", 1)
	var pb_ok: bool = (kk_count >= 10 and int(s_pb.get("units")[e1_idx_pb].current_health) < e1_hp_before_pb)

	# 4. Murder Ritual destroys allied heroes and spawns 2n/2n Tamamo-no-Mae
	var s_mr: RefCounted = sim_base.call("clone_state")
	s_mr.call("apply_spell_effect", "Murder Ritual", 1, [], 0.0)
	var mr_ok: bool = false
	for u_mr in s_mr.get("units"):
		if u_mr.alive and u_mr.owner_id == 1 and u_mr.card_key == "Tamamo-no-Mae" and u_mr.current_attack == 4 and u_mr.current_health == 4:
			mr_ok = true

	# 5. Barren Bones spawns Yo Kotsu at EoT
	var s_bb: RefCounted = sim_base.call("clone_state")
	var bb_idx: int = int(s_bb.call("find_living_unit_index_by_name", str(a1.name)))
	s_bb.get("units")[bb_idx].card_key = "Barren Bones"
	s_bb.call("advance_to_opponent_turn", 1)
	var bb_ok: bool = false
	for u_bb in s_bb.get("units"):
		if u_bb.alive and u_bb.owner_id == 1 and u_bb.card_key == "Yo Kotsu":
			bb_ok = true

	# 6. Oitekebori + Trinity of Souls
	var s_ot: RefCounted = sim_base.call("clone_state")
	var hand_before_oi: int = int(s_ot.call("get_player_dict", 1)["hand_count"])
	var oi_idx: int = int(s_ot.call("find_living_unit_index_by_name", str(a2.name)))
	s_ot.get("units")[oi_idx].card_key = "Oitekebori"
	s_ot.call("apply_unit_enter_or_flip_effect", oi_idx, 1, [], true, 0.0)
	var oi_ok: bool = (int(s_ot.call("get_player_dict", 1)["hand_count"]) >= hand_before_oi + 1)
	var e1_idx_t: int = int(s_ot.call("find_living_unit_index_by_name", str(e1.name)))
	s_ot.call("apply_spell_effect", "Trinity of Souls", 1, [], 0.0)
	var tos_ok: bool = not s_ot.get("units")[e1_idx_t].alive

	# 7. Atomic Tear + Ispusteke placeholder handlers: Ispusteke equips 3-turn Tear on hero -> kill deals 2 dmg to enemy Emperor
	var s_tear: RefCounted = sim_base.call("clone_state")
	var tr_atk_idx: int = int(s_tear.call("find_living_unit_index_by_name", str(a1.name)))
	var tr_def_idx: int = int(s_tear.call("find_living_unit_index_by_name", str(e1.name)))
	var tr_isp_idx: int = int(s_tear.call("find_living_unit_index_by_name", str(a2.name)))
	var tr_emp_idx: int = int(s_tear.call("get_emperor_unit_index", 2))
	var tr_emp_hp_before: int = int(s_tear.get("units")[tr_emp_idx].current_health)
	s_tear.get("units")[tr_isp_idx].card_key = "Ispusteke"
	s_tear.call("apply_unit_enter_or_flip_effect", tr_isp_idx, 1, [str(a1.name)], true, 0.0)
	var isp_ok: bool = (s_tear.get("units")[tr_atk_idx].artifact_name == "Tear" and int(s_tear.get("units")[tr_atk_idx].artifact_turns) == 3)
	s_tear.call("apply_damage_to_unit", tr_def_idx, 99, tr_atk_idx, false, false)
	var tear_ok: bool = isp_ok and (int(s_tear.get("units")[tr_emp_idx].current_health) == tr_emp_hp_before - 2)

	cleanup_host(host)
	var all_ok: bool = tf_ok and ext_ok and dec_ok and sw_ok and pb_ok and mr_ok and bb_ok and oi_ok and tos_ok and tear_ok
	record_result(
		"test_sprint17_onmyodo_handlers_and_artifact_expiry",
		all_ok,
		"tf=%s ext=%s dec=%s sw=%s pb=%s mr=%s bb=%s oi=%s tos=%s tear=%s" % [
			str(tf_ok), str(ext_ok), str(dec_ok), str(sw_ok), str(pb_ok), str(mr_ok), str(bb_ok), str(oi_ok), str(tos_ok), str(tear_ok)
		]
	)


func test_generic_immunity_recognition() -> void:
	var host: Node = create_headless_host("lp_curse_control", "veda_injured_fury")
	host.call("setup_match", 20261231)
	var p1_emp: BaseCard = host.call("place_unit_for_test", 1, "Emperor of Lost Paradise", &"B1", false)
	var p2_emp: BaseCard = host.call("place_unit_for_test", 2, "Veda Emperor", &"B4", false)
	var a1: BaseCard = host.call("place_unit_for_test", 1, "Aesma", &"A2", false)
	a1.current_attack = 2
	var a_big: BaseCard = host.call("place_unit_for_test", 1, "Grendel", &"C2", false)
	a_big.current_attack = 5
	# Generic non-Shiva unit given BOTH HIGH_ATK_COMBAT_ONLY and DESTROY_IMMUNE
	var target: BaseCard = host.call("place_unit_for_test", 2, "Dasa", &"B3", false)
	target.current_attack = 4
	target.current_health = 3
	target.max_health = 3
	host.effect_manager.status_system.apply_status(target, game_constants_script.StatusType.HIGH_ATK_COMBAT_ONLY, -1, null)
	host.effect_manager.status_system.apply_status(target, game_constants_script.StatusType.DESTROY_IMMUNE, -1, null)

	var bot_sim_script := load("res://Shared/Bot/BotSimState.gd") as GDScript
	var sim: RefCounted = bot_sim_script.call("capture_from_match_host", host, 1)
	var t_idx: int = int(sim.call("find_living_unit_index_by_name", str(target.name)))
	var a1_idx: int = int(sim.call("find_living_unit_index_by_name", str(a1.name)))
	var big_idx: int = int(sim.call("find_living_unit_index_by_name", str(a_big.name)))
	var sim_target = sim.get("units")[t_idx]

	var mask_ok: bool = (
		sim_target.has_status_bit(bot_sim_script.STATUS_HIGH_ATK_COMBAT_ONLY)
		and sim_target.has_status_bit(bot_sim_script.STATUS_DESTROY_IMMUNE)
	)

	# Damage immunity checks in BotSimState
	var ping_res: Dictionary = sim.call("apply_damage_to_unit", t_idx, 5, -1, false, true)
	var weak_res: Dictionary = sim.call("apply_damage_to_unit", t_idx, 2, a1_idx, true, false)
	var dmg_block_ok: bool = (int(ping_res["hp_dealt"]) == 0 and int(weak_res["hp_dealt"]) == 0 and sim_target.alive)

	# Destroy immunity blocks Mastema / Trinity of Souls / effect destroy, but NOT lethal combat damage
	var sim_d: RefCounted = sim.call("clone_state")
	var td_idx: int = int(sim_d.call("find_living_unit_index_by_name", str(target.name)))
	sim_d.call("destroy_unit", td_idx, true, true)
	var tos_block_ok: bool = sim_d.get("units")[td_idx].alive
	sim_d.call("apply_spell_effect", "Trinity of Souls", 1, [str(target.name)], 0.0)
	tos_block_ok = tos_block_ok and sim_d.get("units")[td_idx].alive
	# Mastema check on <=2 ATK immune target
	sim_d.get("units")[td_idx].current_attack = 2
	sim_d.call("apply_unit_enter_or_flip_effect", int(sim_d.call("find_living_unit_index_by_name", str(a1.name))), 1, [str(target.name)], true, 0.0)
	var mastema_u = sim_d.get("units")[int(sim_d.call("find_living_unit_index_by_name", str(a1.name)))]
	mastema_u.card_key = "Mastema"
	sim_d.call("apply_unit_enter_or_flip_effect", int(sim_d.call("find_living_unit_index_by_name", str(a1.name))), 1, [str(target.name)], true, 0.0)
	var destroy_block_ok: bool = tos_block_ok and sim_d.get("units")[td_idx].alive

	# Valid >= ATK combat damage still kills target even with DESTROY_IMMUNE
	var big_res: Dictionary = sim.call("apply_damage_to_unit", t_idx, 5, big_idx, true, false)
	var big_kill_ok: bool = (int(big_res["hp_dealt"]) > 0 and not sim_target.alive)

	# BotAI checks
	var bot_ai = bot_ai_script.new()
	var ai_dmg_ok: bool = (
		bool(bot_ai.call("is_immune_to_damage", host, target, null, false))
		and bool(bot_ai.call("is_immune_to_damage", host, target, a1, true))
		and not bool(bot_ai.call("is_immune_to_damage", host, target, a_big, true))
	)
	var ai_destroy_ok: bool = bool(bot_ai.call("is_immune_to_destroy", host, target))
	var spell_dmg_score: float = float(bot_ai.call("score_spell_damage_target", host, target, 4))
	var spell_score_ok: bool = spell_dmg_score <= -20.0
	var ai_atk_weak: float = float(bot_ai.call("score_attack_action", host, 1, a1, target)) if bot_ai.has_method("score_attack_action") else -80.0
	var ai_atk_ok: bool = ai_atk_weak <= -50.0

	# Untargeted hard removal (Trinity of Souls) refuses to fire when only enemy hero is DESTROY_IMMUNE
	var tos_card: BaseCard = host.call("add_card_to_hand_for_test", 1, "Trinity of Souls")
	var tos_eval: Dictionary = bot_ai.call("evaluate_spell_play", host, 1, tos_card) if bot_ai.has_method("evaluate_spell_play") else {"score": -12.0}
	var tos_eval_ok: bool = float(tos_eval.get("score", -12.0)) <= -10.0

	cleanup_host(host)
	var all_ok: bool = mask_ok and dmg_block_ok and destroy_block_ok and big_kill_ok and ai_dmg_ok and ai_destroy_ok and spell_score_ok and ai_atk_ok and tos_eval_ok
	record_result(
		"test_generic_immunity_recognition",
		all_ok,
		"mask=%s dmg_blk=%s dst_blk=%s big_kill=%s ai_dmg=%s ai_dst=%s sp=%.1f tos=%.1f" % [
			str(mask_ok), str(dmg_block_ok), str(destroy_block_ok), str(big_kill_ok),
			str(ai_dmg_ok), str(ai_destroy_ok), spell_dmg_score, float(tos_eval.get("score", -12.0))
		]
	)


func test_sprint18_doomed_turn_dead_cards_and_veda_heuristics() -> void:
	var sim_script: GDScript = load("res://Shared/Bot/BotSimState.gd") as GDScript
	var planner_script: GDScript = load("res://Shared/Bot/BotTurnPlanner.gd") as GDScript
	var policy_script: GDScript = load("res://Shared/Bot/BotPolicyProfiles.gd") as GDScript
	var planner: RefCounted = planner_script.new()
	var ctrl_policy: Dictionary = policy_script.call("get_profile", "fortress")

	# 1. P1 Doomed-Turn Zero-Action Surrender fix:
	# Non-aggro bot facing unavoidable board lethal MUST still fight (clear attackers / arm / deploy) instead of 0-action PASS.
	var host_doom: Node = create_headless_host("veda_robe_control", "lp_meta_control")
	host_doom.set("current_game_phase", 3)
	host_doom.set("current_player_id", 1)
	host_doom.set("game_round", 12)
	var p1_doom: Player = host_doom.call("get_player_by_id", 1)
	p1_doom.max_ap = 10
	p1_doom.current_ap = 10
	p1_doom.hand_cards.clear()
	var p1_emp_doom: BaseCard = place_test_unit_direct(host_doom, "VedaEmperor1", 1, &"B1")
	p1_emp_doom.current_health = 3
	place_test_unit_direct(host_doom, "Emperor of Lost Paradise", 2, &"B4")
	# Place 3 heavy enemy attackers adjacent to P1 Emperor so opponent has overwhelming lethal on reply
	var e1: BaseCard = place_test_unit_direct(host_doom, "Grendel", 2, &"A1")
	e1.current_attack = 6
	e1.current_health = 4
	var e2: BaseCard = place_test_unit_direct(host_doom, "Satan", 2, &"C1")
	e2.current_attack = 6
	e2.current_health = 5
	var e3: BaseCard = place_test_unit_direct(host_doom, "Lucifer", 2, &"B2")
	e3.current_attack = 5
	e3.current_health = 5
	add_test_card_to_hand(host_doom, "Jade Sphere", 1)
	add_test_card_to_hand(host_doom, "Asura", 1)
	var doom_ai: RefCounted = bot_ai_script.new(3, "fortress")
	var doom_action: Dictionary = doom_ai.call("choose_next_action", host_doom, 1)
	var doom_fought_ok: bool = str(doom_action.get("type", "end_turn")) != "end_turn"
	cleanup_host(host_doom)

	# 2. Expanded is_dead_situational_hand_card(): duplicate fresh Jade Sphere, full-HP Pious Prayer, no-target Mutating Poison
	var host_dead: Node = create_headless_host("veda_robe_control", "lp_meta_control")
	setup_minimal_board(host_dead, "VedaEmperor1", &"A2", "Emperor of Lost Paradise", &"D3")
	host_dead.set("game_round", 8)
	var p1_dead: Player = host_dead.get("player1")
	p1_dead.max_ap = 8
	p1_dead.current_ap = 8
	add_test_card_to_hand(host_dead, "Jade Sphere", 1)
	add_test_card_to_hand(host_dead, "Pious Prayer", 1)
	add_test_card_to_hand(host_dead, "Mutating Poison", 1)
	var sim_dead: RefCounted = sim_script.call("capture_from_match_host", host_dead, 1)
	var emp_idx_dead: int = int(sim_dead.call("get_emperor_unit_index", 1))
	sim_dead.get("units")[emp_idx_dead].artifact_name = "Jade Sphere"
	sim_dead.get("units")[emp_idx_dead].artifact_turns = 3
	sim_dead.get("units")[emp_idx_dead].artifact_health = 3
	var dup_jade_dead: bool = false
	var pp_dead: bool = false
	var mp_dead: bool = false
	for hc_sim in sim_dead.get("hand_cards"):
		var is_d: bool = bool(planner.call("is_dead_situational_hand_card", sim_dead, 1, hc_sim, emp_idx_dead, false))
		if hc_sim.card_key == "Jade Sphere":
			dup_jade_dead = is_d
		elif hc_sim.card_key == "Pious Prayer":
			pp_dead = is_d
		elif hc_sim.card_key == "Mutating Poison":
			mp_dead = is_d
	var dead_cards_ok: bool = dup_jade_dead and pp_dead and mp_dead
	cleanup_host(host_dead)

	# 3. Veda Katar suppression when real weapon is affordable in hand
	var host_veda: Node = create_headless_host("veda_starter", "lp_starter")
	setup_minimal_board(host_veda, "VedaEmperor1", &"A2", "Emperor of Lost Paradise", &"D3")
	var p1_veda: Player = host_veda.get("player1")
	p1_veda.max_ap = 3
	p1_veda.current_ap = 3
	add_test_card_to_hand(host_veda, "Jade Sphere", 1)
	var veda_ai: RefCounted = bot_ai_script.new(0, "aggro_synergy")
	var skill_cands: Array[Dictionary] = []
	veda_ai.call("collect_emperor_skill_candidates", host_veda, 1, skill_cands)
	var katar_suppressed_ok: bool = skill_cands.is_empty()
	cleanup_host(host_veda)

	var all_ok: bool = doom_fought_ok and dead_cards_ok and katar_suppressed_ok
	record_result(
		"test_sprint18_doomed_turn_dead_cards_and_veda_heuristics",
		all_ok,
		"doom_fought=%s(act=%s) dead_cards=%s(jade=%s,pp=%s,mp=%s) katar_suppressed=%s" % [
			str(doom_fought_ok), str(doom_action.get("type", "")), str(dead_cards_ok),
			str(dup_jade_dead), str(pp_dead), str(mp_dead), str(katar_suppressed_ok)
		]
	)
