class_name BotAI
extends RefCounted

## Tactical AI decision engine for ProjectCA.
## Evaluates Mulligan choices, lethal checks, card synergies, spell/battlecry/Emperor skill
## targeting, board positioning, combat trade math, flips, tactical movement/swaps, and draws.

enum Difficulty {
	EASY = 0,
	NORMAL = 1,
	INTERMEDIATE = 2,
	EXPERT = 3,
	TACTICAL = 3, ## Backwards-compatible alias for EXPERT
}


static func get_difficulty_display_name(difficulty_value: int) -> String:
	match difficulty_value:
		Difficulty.EASY:
			return "Easy"
		Difficulty.NORMAL:
			return "Normal"
		Difficulty.INTERMEDIATE:
			return "Intermediate"
		_:
			return "Expert"

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const BotPolicyProfilesScript := preload("res://Shared/Bot/BotPolicyProfiles.gd")
const BotSimStateScript := preload("res://Shared/Bot/BotSimState.gd")
const BotTurnPlannerScript := preload("res://Shared/Bot/BotTurnPlanner.gd")
const BotMatchupAdvisorScript := preload("res://Shared/Bot/BotMatchupAdvisor.gd")
const BotCardTaggerScript := preload("res://Shared/Bot/BotCardTagger.gd")
const BotDeckProfilerScript := preload("res://Shared/Bot/BotDeckProfiler.gd")

var difficulty: Difficulty = Difficulty.EXPERT
var deck_archetype: String = "control"
var deck_profile: Dictionary = {}
var policy: Dictionary = {}
var enable_turn_beam_search: bool = true
var enable_matchup_advisor: bool = true
var seen_enemy_card_keys: Dictionary = {}
var current_matchup_profile: Dictionary = {}
var active_decision_bot_id: int = -1
var turn_planner: BotTurnPlannerScript = null
var cached_turn_plan: Array[Dictionary] = []
var cached_plan_fingerprints: Array[String] = []
var cached_plan_owner_id: int = -1
var last_plan_elapsed_msec: int = 0
var current_lethal_plan: Dictionary = {}
var current_enemy_threat_info: Dictionary = {}
var current_threat_zone_map: Dictionary = {}
var reserved_attack_move_slots: Dictionary = {}
var last_decision_candidates: Array[Dictionary] = []
## Atomic follow-up action committed right after a Move->Attack decision so moved units never strand.
var pending_follow_up_action: Dictionary = {}
## Remembers base AP cost of enemy units this Bot itself set face-down via Vodnik.
var known_set_card_costs: Dictionary = {}
## Tracks legitimate public AP spent when opponent plays a card face-down (never reads hidden IDs).
var observed_set_card_ap_spent: Dictionary = {}
var observed_set_card_round_placed: Dictionary = {}
## Remembers public card_id of enemy units previously seen face-up on board (persists across moves & flip-downs).
var observed_known_unit_id: Dictionary = {}
var seen_enemy_unit_names: Dictionary = {}
## Tracks allied unit instance names summoned during the current turn so Vodnik never self-flips them.
var summoned_unit_names_this_turn: Dictionary = {}
var last_turn_round_key: String = ""
## Per-decision O(1) board snapshot cache (built once per choose_next_action, cleared before return).
var decision_cache_active: bool = false
var cached_all_units: Array[BaseCard] = []
var cached_p1_units: Array[BaseCard] = []
var cached_p2_units: Array[BaseCard] = []
var cached_all_slots: Array[Node2D] = []
var cached_p1_emperor: BaseCard = null
var cached_p2_emperor: BaseCard = null


func _init(bot_difficulty: Difficulty = Difficulty.EXPERT, archetype: String = "control", policy_overrides: Dictionary = {}) -> void:
	difficulty = clampi(int(bot_difficulty), Difficulty.EASY, Difficulty.EXPERT) as Difficulty
	deck_archetype = archetype
	policy = BotPolicyProfilesScript.get_profile(deck_archetype, policy_overrides)
	apply_difficulty_policy_defaults(policy_overrides)
	turn_planner = BotTurnPlannerScript.new()


func apply_difficulty_policy_defaults(explicit_overrides: Dictionary = {}) -> void:
	var has_explicit_lookahead: bool = explicit_overrides.has("lookahead_plies")
	if not has_explicit_lookahead and explicit_overrides.has(deck_archetype) and explicit_overrides[deck_archetype] is Dictionary:
		has_explicit_lookahead = (explicit_overrides[deck_archetype] as Dictionary).has("lookahead_plies")
	if not has_explicit_lookahead:
		policy["lookahead_plies"] = BotPolicyProfilesScript.get_default_lookahead_for_difficulty(int(difficulty))


func configure_from_deck_data(deck_data: DeckData, policy_overrides: Dictionary = {}, preferred_archetype: String = "") -> Dictionary:
	deck_profile = BotDeckProfilerScript.profile_deck_data(deck_data)
	deck_archetype = preferred_archetype if not preferred_archetype.is_empty() else str(deck_profile.get("archetype", "control"))
	var merged_overrides: Dictionary = (deck_profile.get("policy_nudges", {}) as Dictionary).duplicate()
	for override_key in policy_overrides.keys():
		merged_overrides[override_key] = policy_overrides[override_key]
	policy = BotPolicyProfilesScript.get_profile(deck_archetype, merged_overrides)
	apply_difficulty_policy_defaults(merged_overrides)
	return deck_profile


func configure_from_preset_dict(preset_dict: Dictionary, policy_overrides: Dictionary = {}) -> Dictionary:
	deck_profile = BotDeckProfilerScript.profile_preset_dict(preset_dict)
	var preset_arch: String = str(preset_dict.get("archetype", ""))
	deck_archetype = preset_arch if not preset_arch.is_empty() else str(deck_profile.get("archetype", "control"))
	var merged_overrides: Dictionary = (deck_profile.get("policy_nudges", {}) as Dictionary).duplicate()
	for override_key in policy_overrides.keys():
		merged_overrides[override_key] = policy_overrides[override_key]
	policy = BotPolicyProfilesScript.get_profile(deck_archetype, merged_overrides)
	apply_difficulty_policy_defaults(merged_overrides)
	return deck_profile


func get_policy_weight(param_name: String, fallback: float = 0.0) -> float:
	if policy.has(param_name):
		return float(policy[param_name])
	return fallback


func record_public_enemy_set_ap_spent(unit_name: String, ap_spent: int, round_placed: int = -1) -> void:
	if unit_name.is_empty() or ap_spent < 0:
		return
	observed_set_card_ap_spent[unit_name] = ap_spent
	if round_placed >= 0:
		observed_set_card_round_placed[unit_name] = round_placed


func get_effective_public_set_cost(unit_name: String) -> int:
	if known_set_card_costs.has(unit_name):
		return int(known_set_card_costs[unit_name])
	if observed_set_card_ap_spent.has(unit_name):
		return int(observed_set_card_ap_spent[unit_name])
	return -1


func get_public_known_unit_id(unit: BaseCard, viewer_player_id: int) -> String:
	if not is_instance_valid(unit):
		return ""
	if unit.get_owner_player_id() == viewer_player_id or not unit.is_face_down:
		return unit.get_database_key()
	return str(observed_known_unit_id.get(str(unit.name), ""))


func is_slot_corner(match_host: Node, slot_node: Node2D) -> bool:
	if not is_instance_valid(slot_node) or slot_node.data == null or match_host.game_board == null:
		return false
	var grid_ref: Array = match_host.game_board.board_slots
	var cols: int = grid_ref.size()
	var rows: int = (grid_ref[0] as Array).size() if cols > 0 and grid_ref[0] is Array else 0
	if cols <= 1 or rows <= 1:
		return false
	var gp: Vector2i = slot_node.data.grid_position
	return (gp.x == 0 or gp.x == cols - 1) and (gp.y == 0 or gp.y == rows - 1)


func evaluate_isolated_high_cost_set_threat_live(match_host: Node, bot_player_id: int, enemy_unit: BaseCard) -> Dictionary:
	if not is_instance_valid(enemy_unit) or not enemy_unit.is_face_down or not is_instance_valid(enemy_unit.card_is_in_slot):
		return {"is_threat": false, "grounded_blocker_nearby": false, "ap_spent": -1}
	var pub_cost: int = get_effective_public_set_cost(str(enemy_unit.name))
	if pub_cost < 7:
		return {"is_threat": false, "grounded_blocker_nearby": false, "ap_spent": pub_cost}
	var enemy_id: int = enemy_unit.get_owner_player_id()
	var enemy_emp := get_emperor_on_board(match_host, enemy_id)
	var is_corner: bool = is_slot_corner(match_host, enemy_unit.card_is_in_slot)
	var emp_dist: int = calculate_grid_distance(enemy_unit.card_is_in_slot, enemy_emp.card_is_in_slot) if (is_instance_valid(enemy_emp) and is_instance_valid(enemy_emp.card_is_in_slot)) else 2
	if not is_corner and emp_dist < 2:
		return {"is_threat": false, "grounded_blocker_nearby": false, "ap_spent": pub_cost}
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var grounded_nearby: bool = false
	for ally in get_board_units(match_host, bot_player_id):
		if is_instance_valid(ally) and is_instance_valid(ally.card_is_in_slot) and status_sys.has_status(ally, GameConstantsScript.StatusType.GROUNDED):
			if calculate_grid_distance(ally.card_is_in_slot, enemy_unit.card_is_in_slot) <= 2:
				grounded_nearby = true
				break
	return {"is_threat": true, "grounded_blocker_nearby": grounded_nearby, "ap_spent": pub_cost}


func observe_public_enemy_cards(match_host: Node, enemy_player_id: int, is_new_turn: bool = false) -> void:
	var enemy_units := get_board_units(match_host, enemy_player_id)
	var new_fd_units: Array[BaseCard] = []
	var new_fu_ap_sum: int = 0
	for unit in enemy_units:
		if not is_instance_valid(unit):
			continue
		var u_name: String = str(unit.name)
		var was_seen_before: bool = seen_enemy_unit_names.has(u_name)
		if unit.is_face_down:
			if is_new_turn and not was_seen_before and not observed_set_card_ap_spent.has(u_name):
				new_fd_units.append(unit)
			continue
		var db_key: String = unit.get_database_key()
		if not db_key.is_empty():
			seen_enemy_card_keys[db_key] = true
			observed_known_unit_id[u_name] = db_key
		if unit.equipped_artifact != null:
			var artifact_name: String = str(unit.equipped_artifact.artifact_name)
			if not artifact_name.is_empty():
				seen_enemy_card_keys[artifact_name] = true
		if is_new_turn and not was_seen_before and not unit.is_emperor_card:
			new_fu_ap_sum += maxi(0, unit.base_cost)

	# Legitimate public AP-spent deduction when opponent sets card(s) face-down (NEVER reads hidden IDs or base_cost!)
	if is_new_turn and not new_fd_units.is_empty():
		var enemy_player: Player = match_host.get_player_by_id(enemy_player_id)
		if enemy_player != null:
			var public_ap_spent: int = maxi(0, enemy_player.max_ap - enemy_player.current_ap)
			var known_public_sinks: int = new_fu_ap_sum
			if bool(match_host.emperor_skill_used.get(enemy_player_id, false)):
				known_public_sinks += 2
			if enemy_player.has_used_extra_draw:
				known_public_sinks += maxi(2, enemy_player.extra_draw_cost - 2)
			var remaining_for_sets: int = maxi(0, public_ap_spent - known_public_sinks)
			@warning_ignore("integer_division")
			var per_set_ap: int = remaining_for_sets / new_fd_units.size()
			for fd_unit in new_fd_units:
				record_public_enemy_set_ap_spent(str(fd_unit.name), per_set_ap, int(match_host.game_round))

	for unit in enemy_units:
		if is_instance_valid(unit):
			seen_enemy_unit_names[str(unit.name)] = true


func refresh_matchup_profile(match_host: Node, bot_player_id: int, is_new_turn: bool = false) -> void:
	active_decision_bot_id = bot_player_id
	var enemy_player_id: int = 2 if bot_player_id == 1 else 1
	observe_public_enemy_cards(match_host, enemy_player_id, is_new_turn)
	if not enable_matchup_advisor:
		current_matchup_profile = BotMatchupAdvisorScript.get_neutral_profile(deck_archetype)
		return
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_player: Player = match_host.get_player_by_id(enemy_player_id)
	var my_emp: BaseCard = get_emperor_on_board(match_host, bot_player_id)
	var enemy_emp: BaseCard = get_emperor_on_board(match_host, enemy_player_id)
	var enemy_emp_id: String = enemy_emp.get_database_key() if is_instance_valid(enemy_emp) else ""
	var my_emp_hp: int = my_emp.current_health if is_instance_valid(my_emp) else 20
	var enemy_emp_hp: int = enemy_emp.current_health if is_instance_valid(enemy_emp) else 20
	var my_deck_count: int = bot_player.deck_cards.size() if bot_player != null else 15
	var enemy_deck_count: int = enemy_player.deck_cards.size() if enemy_player != null else 15
	var enemy_hand_count: int = enemy_player.hand_cards.size() if enemy_player != null else 4
	var enemy_upcoming_ap: int = mini(10, (enemy_player.max_ap + 1) if enemy_player != null else 4)
	current_matchup_profile = BotMatchupAdvisorScript.compute_matchup_profile(
		deck_archetype,
		enemy_emp_id,
		seen_enemy_card_keys,
		int(match_host.game_round),
		my_emp_hp,
		enemy_emp_hp,
		my_deck_count,
		enemy_deck_count,
		enemy_hand_count,
		enemy_upcoming_ap
	)


func is_aggro_archetype() -> bool:
	return deck_archetype in ["aggro_meta", "tempo", "aggro_synergy", "aggro_burst", "midrange_tempo", "token_swarm"]


func has_robe_combo_package(match_host: Node, bot_player_id: int) -> bool:
	if deck_archetype == "otk_combo":
		return true
	var my_emp := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emp) or my_emp.get_database_key() == "Emperor of Lost Paradise":
		return false
	if get_unit_artifact_name(match_host, my_emp) == "Prickly Robe":
		return true
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bot_player == null:
		return false
	var has_robe: bool = has_card_in_hand_by_id(bot_player, "Prickly Robe")
	var has_alaksmi: bool = has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Alaksmi")
	var has_daitya_or_kubera: bool = (
		has_board_unit_by_id(match_host, bot_player_id, "Kubera")
		or has_card_in_hand_by_id(bot_player, "Daitya")
		or has_card_in_hand_by_id(bot_player, "Kubera")
	)
	return (has_robe and (has_alaksmi or has_daitya_or_kubera)) or (has_alaksmi and has_daitya_or_kubera)


func choose_mulligan_returns(mulligan_cards: Array) -> Array[String]:
	var returned_names: Array[String] = []
	var kept_mid_cost_count: int = 0
	var kept_veda_weapon_count: int = 0
	var is_aggro: bool = is_aggro_archetype()

	for raw_card in mulligan_cards:
		var card := raw_card as BaseCard
		if not is_instance_valid(card):
			continue
		var card_id: String = card.get_database_key()
		var cost: int = card.current_cost

		if card.is_emperor_card:
			continue
		if is_aggro:
			if card_id in ["Heart Devourer", "Moksha", "Calamity", "Bhuta", "Danava", "Prickly Robe", "Soul Freeze", "Evil Fury", "Best Defense", "Cursed Mirror", "100 Evils", "Spirit Liberation", "Monsters Blood", "Ghost Curse", "Summoned Wrath", "Pious Prayer", "Scorch"]:
				returned_names.append(card.name)
				continue
			if card_id in ["Jade Sphere", "Vajra", "Mystical Bell", "Kaumodaki"]:
				if kept_veda_weapon_count >= 1:
					returned_names.append(card.name)
					continue
				kept_veda_weapon_count += 1
				continue
			if cost >= 4:
				returned_names.append(card.name)
				continue
			if cost == 3:
				if kept_mid_cost_count >= 1:
					returned_names.append(card.name)
				else:
					kept_mid_cost_count += 1
				continue
			continue
		if BotCardTaggerScript.is_mulligan_return_card(card_id):
			returned_names.append(card.name)
			continue
		if cost >= 5:
			returned_names.append(card.name)
			continue
		if cost == 4:
			returned_names.append(card.name)
			continue
		if cost == 3:
			# Keep at most one solid 3-AP engine/curve play; mulligan extras to hit 1-2 AP curve.
			if kept_mid_cost_count >= 1:
				returned_names.append(card.name)
			else:
				kept_mid_cost_count += 1
			continue
		# 0-2 AP proactive cards are kept (except situational reactions & combo-dependent spells handled above).
		if card_id in ["Calamity", "Soul Freeze", "Evil Fury", "Best Defense", "Cursed Mirror", "100 Evils", "Spirit Liberation", "Monsters Blood", "Ghost Curse"]:
			returned_names.append(card.name)

	return returned_names


## Chooses the single highest-value legal action for bot_player_id in the current match state.
## Returns a Dictionary with key "type" in:
##   "play_card", "cast_spell", "emperor_skill", "flip", "attack", "move", "extra_draw", "end_turn"
func choose_next_action(match_host: Node, bot_player_id: int) -> Dictionary:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_player_id: int = 2 if bot_player_id == 1 else 1
	var enemy_player: Player = match_host.get_player_by_id(enemy_player_id)
	if bot_player == null or enemy_player == null:
		return {"type": "end_turn"}

	# --- PRIORITY 0: MUST PLACE EMPEROR FIRST ---
	if not bot_player.emperor_on_board:
		var emperor_in_hand: BaseCard = find_emperor_in_hand(bot_player)
		if is_instance_valid(emperor_in_hand):
			var best_emperor_slot: Node2D = choose_best_emperor_slot(match_host, bot_player_id)
			if is_instance_valid(best_emperor_slot):
				return {
					"type": "play_card",
					"card_key": emperor_in_hand.get_database_key(),
					"card_name": emperor_in_hand.name,
					"slot_name": best_emperor_slot.data.slot_name,
					"is_face_down": false,
					"target_card_names": [],
					"score": 10000.0,
					"reason": "Place Emperor first",
				}
		return {"type": "end_turn"}

	# Refresh board movement & attack maps before scoring
	if match_host.card_manager != null and match_host.card_manager.board_state != null:
		match_host.card_manager.board_state.precompute_all_movement_maps()

	refresh_decision_board_cache(match_host)

	var current_turn_key: String = "%d:%d" % [int(match_host.game_round), bot_player_id]
	var is_new_turn: bool = (current_turn_key != last_turn_round_key)
	if is_new_turn:
		last_turn_round_key = current_turn_key
		summoned_unit_names_this_turn.clear()

	refresh_matchup_profile(match_host, bot_player_id, is_new_turn)

	var use_beam_search: bool = (difficulty >= Difficulty.NORMAL and enable_turn_beam_search and turn_planner != null)

	# Plan-cache fast path: execute remaining steps of validated beam search plan if live board matches fingerprint!
	if use_beam_search and not cached_turn_plan.is_empty() and cached_plan_owner_id == bot_player_id:
		var live_fingerprint: String = BotSimStateScript.compute_live_fingerprint(match_host, bot_player_id)
		if not cached_plan_fingerprints.is_empty() and cached_plan_fingerprints[0] == live_fingerprint:
			var cached_step: Dictionary = cached_turn_plan.pop_front()
			cached_plan_fingerprints.pop_front()
			if is_planned_action_legal(match_host, bot_player_id, cached_step):
				record_post_selection_side_effects(match_host, enemy_player_id, cached_step)
				if is_action_nondeterministic(match_host, cached_step):
					clear_cached_turn_plan()
				last_decision_candidates.clear()
				last_decision_candidates.append(cached_step)
				clear_decision_board_cache()
				return cached_step
		clear_cached_turn_plan()

	# Execute committed follow-up attack from the previous Move->Attack decision before considering other moves.
	if not use_beam_search and not pending_follow_up_action.is_empty():
		var follow_up: Dictionary = pending_follow_up_action
		pending_follow_up_action = {}
		if int(follow_up.get("owner_id", -1)) == bot_player_id and str(follow_up.get("type", "")) == "attack":
			var atk_node := find_card_node_safe(match_host, str(follow_up.get("attacker_name", "")))
			var def_node := find_card_node_safe(match_host, str(follow_up.get("defender_name", "")))
			if is_instance_valid(atk_node) and is_instance_valid(def_node) and match_host.action_validator.validate_attack(bot_player, atk_node, def_node):
				clear_decision_board_cache()
				return follow_up

	# Prune stale Vodnik & public AP-spent set-card memory (no longer valid or no longer face-down)
	if not known_set_card_costs.is_empty():
		var stale_keys: Array[String] = []
		for known_name in known_set_card_costs.keys():
			var known_node: BaseCard = find_card_node_safe(match_host, str(known_name))
			if not is_instance_valid(known_node) or not is_instance_valid(known_node.card_is_in_slot) or not known_node.is_face_down:
				stale_keys.append(str(known_name))
		for stale_key in stale_keys:
			known_set_card_costs.erase(stale_key)
	if not observed_set_card_ap_spent.is_empty():
		var stale_obs: Array[String] = []
		for obs_name in observed_set_card_ap_spent.keys():
			var obs_node: BaseCard = find_card_node_safe(match_host, str(obs_name))
			if not is_instance_valid(obs_node) or not is_instance_valid(obs_node.card_is_in_slot) or not obs_node.is_face_down:
				stale_obs.append(str(obs_name))
		for stale_o in stale_obs:
			observed_set_card_ap_spent.erase(stale_o)
			observed_set_card_round_placed.erase(stale_o)
	if not observed_known_unit_id.is_empty():
		var stale_known_ids: Array[String] = []
		for known_id_name in observed_known_unit_id.keys():
			var known_id_node: BaseCard = find_card_node_safe(match_host, str(known_id_name))
			if not is_instance_valid(known_id_node) or not is_instance_valid(known_id_node.card_is_in_slot):
				stale_known_ids.append(str(known_id_name))
		for stale_kid in stale_known_ids:
			observed_known_unit_id.erase(stale_kid)

	var candidates: Array[Dictionary] = []

	# 1. Compute combined board + movement + hand burn/buff/OTK lethal plan, threat zone map, AND incoming enemy lethal danger.
	current_threat_zone_map = compute_enemy_threat_zone_map(match_host, bot_player_id)
	current_lethal_plan = compute_combined_lethal_plan(match_host, bot_player_id)
	current_enemy_threat_info = compute_enemy_lethal_threat(match_host, bot_player_id)
	reserved_attack_move_slots = compute_ready_attacker_move_lanes(match_host, bot_player_id)

	# 1b. Strict value-gated Belief Crystal (+1 AP ramp) check
	var crystal_action := evaluate_belief_crystal(match_host, bot_player)
	if not crystal_action.is_empty():
		if use_beam_search:
			candidates.append(crystal_action)
		else:
			clear_decision_board_cache()
			return crystal_action

	# 2. Gather & score all legal actions across categories
	collect_attack_candidates(match_host, bot_player_id, candidates)
	collect_spell_candidates(match_host, bot_player_id, candidates)
	collect_emperor_skill_candidates(match_host, bot_player_id, candidates)
	collect_artifact_candidates(match_host, bot_player_id, candidates)
	collect_play_unit_candidates(match_host, bot_player_id, candidates)
	collect_flip_candidates(match_host, bot_player_id, candidates)
	collect_move_candidates(match_host, bot_player_id, candidates)
	collect_extra_draw_candidate(match_host, bot_player_id, candidates)

	if candidates.is_empty():
		last_decision_candidates.clear()
		clear_cached_turn_plan()
		clear_decision_board_cache()
		return {"type": "end_turn"}

	if difficulty >= Difficulty.INTERMEDIATE:
		refine_candidates_with_tactical_lookahead(match_host, bot_player_id, candidates)

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("score", -9999.0)) > float(b.get("score", -9999.0))
	)

	# 3. Phase 2: 1-Turn Beam Search + 1-Ply Opponent Reply Lookahead
	if use_beam_search:
		# Honor confirmed multi-step OTK / combined lethal sequences directly when already proven
		if bool(current_lethal_plan.get("is_lethal", false)) and float(candidates[0].get("score", 0.0)) >= 1800.0:
			var lethal_choice: Dictionary = candidates[0]
			last_decision_candidates.clear()
			for idx in range(mini(6, candidates.size())):
				last_decision_candidates.append(candidates[idx])
			clear_cached_turn_plan()
			record_post_selection_side_effects(match_host, enemy_player_id, lethal_choice)
			clear_decision_board_cache()
			return lethal_choice

		var heuristic_bonuses: Dictionary = build_heuristic_bonuses_map(candidates)
		var validator_cb := func(act: Dictionary) -> bool:
			return is_planned_action_legal(match_host, bot_player_id, act)
		var plan_result: Dictionary = turn_planner.plan_turn(
			match_host,
			bot_player_id,
			deck_archetype,
			policy,
			known_set_card_costs,
			candidates,
			validator_cb,
			heuristic_bonuses,
			current_matchup_profile,
			observed_set_card_ap_spent,
			observed_set_card_round_placed,
			observed_known_unit_id
		)
		last_plan_elapsed_msec = int(plan_result.get("elapsed_msec", 0))
		var planned_actions: Array = plan_result.get("actions", [])
		var planned_fps: Array = plan_result.get("step_fingerprints", [])

		last_decision_candidates.clear()
		var top_plans: Array = plan_result.get("top_plans", [])
		if not top_plans.is_empty():
			for summary in top_plans:
				last_decision_candidates.append(summary)
		else:
			for idx in range(mini(6, candidates.size())):
				last_decision_candidates.append(candidates[idx])

		if not planned_actions.is_empty():
			var first_planned: Dictionary = planned_actions[0]
			if is_planned_action_legal(match_host, bot_player_id, first_planned):
				clear_cached_turn_plan()
				if (not is_action_nondeterministic(match_host, first_planned)) and planned_actions.size() > 1:
					for step_idx in range(1, planned_actions.size()):
						cached_turn_plan.append(planned_actions[step_idx])
						if step_idx < planned_fps.size():
							cached_plan_fingerprints.append(str(planned_fps[step_idx]))
					cached_plan_owner_id = bot_player_id
				record_post_selection_side_effects(match_host, enemy_player_id, first_planned)
				clear_decision_board_cache()
				return first_planned
		elif not bool(current_lethal_plan.get("is_lethal", false)):
			# Beam search concluded ending turn strictly beats all remaining actions after opponent reply!
			clear_cached_turn_plan()
			clear_decision_board_cache()
			return {"type": "end_turn"}

	last_decision_candidates.clear()
	for idx in range(mini(6, candidates.size())):
		last_decision_candidates.append(candidates[idx])

	var best_action: Dictionary = candidates[0]
	var min_action_threshold: float = 2.5 if difficulty == Difficulty.EASY else 0.25
	if float(best_action.get("score", 0.0)) <= min_action_threshold:
		clear_decision_board_cache()
		return {"type": "end_turn"}

	# In EASY difficulty, give new players breathing room: still take obvious direct lethal (>= 1500),
	# otherwise sample softly across the top 4 positive moves (skipping advanced Set/trap optimization).
	if difficulty == Difficulty.EASY and float(best_action.get("score", 0.0)) < 1500.0:
		var easy_top: Array[Dictionary] = []
		for candidate in candidates:
			if float(candidate.get("score", 0.0)) > min_action_threshold:
				easy_top.append(candidate)
				if easy_top.size() >= 4:
					break
		if easy_top.size() >= 4:
			var easy_roll: float = randf()
			if easy_roll < 0.32:
				best_action = easy_top[0]
			elif easy_roll < 0.60:
				best_action = easy_top[1]
			elif easy_roll < 0.82:
				best_action = easy_top[2]
			else:
				best_action = easy_top[3]
		elif easy_top.size() == 3:
			var easy_roll_3: float = randf()
			if easy_roll_3 < 0.42:
				best_action = easy_top[0]
			elif easy_roll_3 < 0.75:
				best_action = easy_top[1]
			else:
				best_action = easy_top[2]
		elif easy_top.size() == 2:
			best_action = easy_top[0] if randf() < 0.55 else easy_top[1]
	# In NORMAL difficulty, always take lethal/mandatory moves (>= 500),
	# otherwise pick a weighted mix of the 1st, 2nd, and 3rd best positive-scoring moves.
	elif difficulty == Difficulty.NORMAL and float(best_action.get("score", 0.0)) < 500.0:
		var viable_top: Array[Dictionary] = []
		for candidate in candidates:
			if float(candidate.get("score", 0.0)) > 0.25:
				viable_top.append(candidate)
				if viable_top.size() >= 3:
					break
		if viable_top.size() >= 3:
			var roll: float = randf()
			if roll < 0.55:
				best_action = viable_top[0]
			elif roll < 0.85:
				best_action = viable_top[1]
			else:
				best_action = viable_top[2]
		elif viable_top.size() == 2:
			best_action = viable_top[0] if randf() < 0.65 else viable_top[1]

	# Remember enemy unit's cost when Intermediate/Expert Bot sets it face-down with Vodnik (for Befana combo!)
	record_post_selection_side_effects(match_host, enemy_player_id, best_action)

	# Commit atomic follow-up attack when a Move->Attack action wins on Intermediate or greedy fallback path!
	if difficulty >= Difficulty.INTERMEDIATE and not use_beam_search and str(best_action.get("type", "")) == "move":
		var follow_def: String = str(best_action.get("follow_up_attack_defender", ""))
		var follow_score: float = float(best_action.get("move_attack_score", 0.0))
		if not follow_def.is_empty() and follow_score >= 8.0 and float(best_action.get("score", 0.0)) < 1500.0:
			pending_follow_up_action = {
				"type": "attack",
				"owner_id": bot_player_id,
				"attacker_name": str(best_action.get("card_name", "")),
				"defender_name": follow_def,
				"score": follow_score,
				"reason": "Committed follow-up attack after move",
			}

	clear_decision_board_cache()
	return best_action


func clear_cached_turn_plan() -> void:
	cached_turn_plan.clear()
	cached_plan_fingerprints.clear()
	cached_plan_owner_id = -1


func build_heuristic_bonuses_map(candidates: Array[Dictionary]) -> Dictionary:
	var bonuses: Dictionary = {}
	for cand in candidates:
		var key: String = str(cand.get("card_key", ""))
		if key.is_empty():
			continue
		var score_val: float = float(cand.get("score", 0.0))
		if not bonuses.has(key) or score_val > float(bonuses[key]):
			bonuses[key] = clampf(score_val, 0.0, 20.0)
	return bonuses


func record_post_selection_side_effects(match_host: Node, enemy_player_id: int, chosen_action: Dictionary) -> void:
	if str(chosen_action.get("type", "")) == "play_card":
		var played_node_name: String = str(chosen_action.get("card_name", ""))
		if not played_node_name.is_empty():
			summoned_unit_names_this_turn[played_node_name] = true
	if difficulty >= Difficulty.INTERMEDIATE and str(chosen_action.get("type", "")) == "play_card" and str(chosen_action.get("card_key", "")) == "Vodnik":
		var vodnik_targets: Array = chosen_action.get("target_card_names", [])
		if not vodnik_targets.is_empty():
			var set_target: BaseCard = find_card_node_safe(match_host, str(vodnik_targets[0]))
			if is_instance_valid(set_target) and set_target.get_owner_player_id() == enemy_player_id:
				known_set_card_costs[str(set_target.name)] = set_target.base_cost
				if not set_target.is_face_down:
					var set_key: String = set_target.get_database_key()
					if not set_key.is_empty():
						observed_known_unit_id[str(set_target.name)] = set_key


func is_action_nondeterministic(match_host: Node, action: Dictionary) -> bool:
	var action_type: String = str(action.get("type", ""))
	if action_type == "extra_draw":
		return true
	var card_key: String = str(action.get("card_key", ""))
	if action_type == "cast_spell" and card_key in ["Gospel", "Vicious Wish", "Smelting Oven", "Asceticism", "Pipedream Reverb"]:
		return true
	if action_type in ["play_card", "flip"] and card_key in ["Diti", "Sappo Feruso", "Irad", "Satan", "Elel", "Befana", "Tawiskala"]:
		return true
	if action_type == "attack":
		var def_node: BaseCard = find_card_node_safe(match_host, str(action.get("defender_name", "")))
		if is_instance_valid(def_node) and def_node.is_face_down:
			return true
	return false


func is_planned_action_legal(match_host: Node, bot_player_id: int, action: Dictionary) -> bool:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bot_player == null:
		return false
	var action_type: String = str(action.get("type", ""))
	match action_type:
		"attack":
			var atk_node: BaseCard = find_card_node_safe(match_host, str(action.get("attacker_name", "")))
			var def_node: BaseCard = find_card_node_safe(match_host, str(action.get("defender_name", "")))
			return is_instance_valid(atk_node) and is_instance_valid(def_node) and match_host.action_validator.validate_attack(bot_player, atk_node, def_node)
		"move":
			var unit_node: BaseCard = find_card_node_safe(match_host, str(action.get("card_name", "")))
			var dest_slot: Node2D = match_host.game_board.get_slot_by_name(StringName(str(action.get("slot_name", ""))))
			return is_instance_valid(unit_node) and is_instance_valid(dest_slot) and match_host.action_validator.validate_move(bot_player, unit_node, dest_slot)
		"flip":
			var flip_node: BaseCard = find_card_node_safe(match_host, str(action.get("card_name", "")))
			return is_instance_valid(flip_node) and match_host.action_validator.validate_flip(bot_player, flip_node)
		"emperor_skill":
			if bool(match_host.emperor_skill_used.get(bot_player_id, false)):
				return false
			var my_emp: BaseCard = get_emperor_on_board(match_host, bot_player_id)
			if not is_instance_valid(my_emp) or my_emp.card_data == null or not my_emp.card_data.has_active_emperor_skill():
				return false
			if not match_host.effect_manager.status_system.can_use_emperor_skill(my_emp):
				return false
			if not my_emp.can_perform_action(BaseCard.ActionType.ATTACK):
				return false
			if bot_player.current_ap < my_emp.card_data.get_emperor_skill_ap_cost():
				return false
			var targets: Array = action.get("target_card_names", [])
			var info: Dictionary = match_host.effect_manager.get_emperor_skill_targeting_info(my_emp, bot_player_id)
			var skill_mode: String = str(info.get("mode", "none"))
			if skill_mode != "none":
				if targets.is_empty():
					return false
				var info_candidates: Array = info.get("candidates", [])
				if skill_mode == "slot":
					var slot_target: Variant = match_host.game_board.get_slot_by_name(StringName(str(targets[0])))
					return is_instance_valid(slot_target) and info_candidates.has(slot_target)
				var tgt_node: BaseCard = find_card_node_safe(match_host, str(targets[0]))
				return is_instance_valid(tgt_node) and info_candidates.has(tgt_node)
			return true
		"play_card":
			var card_key: String = str(action.get("card_key", ""))
			var card_name: String = str(action.get("card_name", ""))
			var hand_node: BaseCard = null
			for card in bot_player.hand_cards:
				if is_instance_valid(card) and (card.name == card_name or card.get_database_key() == card_key):
					hand_node = card
					break
			var slot_node: Node2D = match_host.game_board.get_slot_by_name(StringName(str(action.get("slot_name", ""))))
			if not is_instance_valid(hand_node) or not is_instance_valid(slot_node):
				return false
			return match_host.action_validator.validate_play_card(bot_player, hand_node, slot_node, bool(action.get("face_down", false))) == GameConstantsScript.PlacementReply.SUCCESS
		"cast_spell":
			var spell_key: String = str(action.get("card_key", ""))
			var spell_name: String = str(action.get("card_name", ""))
			var spell_node: BaseCard = null
			for card in bot_player.hand_cards:
				if is_instance_valid(card) and (card.name == spell_name or card.get_database_key() == spell_key):
					spell_node = card
					break
			if not is_instance_valid(spell_node):
				return false
			if match_host.action_validator.validate_cast_spell(bot_player, spell_node) != GameConstantsScript.PlacementReply.SUCCESS:
				return false
			var targets: Array = action.get("target_card_names", [])
			var info: Dictionary = match_host.effect_manager.get_spell_targeting_info(spell_node.card_data, bot_player_id)
			var valid_cands: Array = info.get("candidates", [])
			if str(info.get("mode", "none")) != "none" and not valid_cands.is_empty():
				if targets.is_empty():
					return false
				var tgt_node: BaseCard = find_card_node_safe(match_host, str(targets[0]))
				return is_instance_valid(tgt_node) and valid_cands.has(tgt_node)
			return true
		"extra_draw":
			return match_host.action_validator.validate_extra_draw(bot_player)
	return false


func find_card_node_safe(match_host: Node, card_node_name: String) -> BaseCard:
	if match_host == null or match_host.card_manager == null or card_node_name.is_empty():
		return null
	var direct := match_host.card_manager.get_node_or_null(card_node_name) as BaseCard
	if is_instance_valid(direct):
		return direct
	if match_host.card_manager.has_method("find_card_by_name"):
		return match_host.card_manager.find_card_by_name(card_node_name) as BaseCard
	if match_host.card_manager.has_method("_find_card_by_name"):
		return match_host.card_manager._find_card_by_name(card_node_name) as BaseCard
	return null


## Estimates visible incoming board lethal threat to our Emperor on the opponent's next turn.
func compute_enemy_threat_zone_map(match_host: Node, bot_player_id: int) -> Dictionary:
	var zone_map: Dictionary = {}
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemies := get_board_units(match_host, enemy_id)
	var all_slots := get_all_board_slots(match_host)
	for slot_node in all_slots:
		if not is_instance_valid(slot_node) or slot_node.data == null:
			continue
		var total_damage: int = 0
		var max_single_atk: int = 0
		var killer_count: int = 0
		var attackers: Array[Dictionary] = []
		for enemy in enemies:
			if not is_instance_valid(enemy.card_is_in_slot) or enemy.is_face_down:
				continue
			if status_sys.has_status(enemy, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(enemy, GameConstantsScript.StatusType.SLUMBER):
				continue
			var eff_atk: int = get_effective_attack_damage(match_host, enemy)
			if eff_atk <= 0:
				continue
			var reach: int = enemy.current_attack_range + (0 if status_sys.has_status(enemy, GameConstantsScript.StatusType.GROUNDED) else enemy.current_move_range)
			if calculate_grid_distance(slot_node, enemy.card_is_in_slot) <= reach:
				total_damage += eff_atk
				max_single_atk = maxi(max_single_atk, eff_atk)
				killer_count += 1
				attackers.append({
					"atk": eff_atk,
					"hp": enemy.current_health,
					"has_shield": status_sys.has_status(enemy, GameConstantsScript.StatusType.SACRED_SHIELD),
					"range": enemy.current_attack_range,
				})
		if total_damage > 0:
			zone_map[slot_node.data.slot_name] = {
				"total_damage": total_damage,
				"max_single_atk": max_single_atk,
				"killer_count": killer_count,
				"attackers": attackers,
			}
	return zone_map


## Distinguishes true clean free deaths (single enemy kills unit and survives, fragile backline, or exposed Set card)
## from contested mutual-trade tiles where aggro/control bruisers SHOULD advance to force responses!
func is_slot_clean_free_death(unit: BaseCard, slot_name: StringName) -> bool:
	if not current_threat_zone_map.has(slot_name):
		return false
	var slot_zone: Dictionary = current_threat_zone_map[slot_name]
	var total_dmg: int = int(slot_zone.get("total_damage", 0))
	if unit.is_face_down and total_dmg >= 4:
		return true
	if total_dmg < unit.current_health:
		return false
	if BotCardTaggerScript.is_backline_engine(unit.get_database_key()) and unit.current_attack <= 3:
		return true
	for raw_att in slot_zone.get("attackers", []):
		var att: Dictionary = raw_att
		var att_atk: int = int(att.get("atk", 0))
		var att_hp: int = int(att.get("hp", 0))
		var att_shield: bool = bool(att.get("has_shield", false))
		var att_range: int = int(att.get("range", 1))
		if att_atk >= unit.current_health and (att_hp > unit.current_attack or att_shield or att_range > unit.current_attack_range):
			return true
	return false


func compute_two_turn_pressure_bonus(match_host: Node, bot_player_id: int, enemy_emperor: BaseCard) -> float:
	if not is_instance_valid(enemy_emperor) or is_emperor_protected_from_lethal(match_host, enemy_emperor.get_owner_player_id()):
		return 0.0
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var board_atk: int = 0
	for ally in get_board_units(match_host, bot_player_id):
		if ally.is_face_down or status_sys.has_status(ally, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(ally, GameConstantsScript.StatusType.SLUMBER):
			continue
		board_atk += maxi(0, get_effective_attack_damage(match_host, ally))
	var hand_burn: int = 0
	if bot_player != null:
		for hand_card in bot_player.hand_cards:
			if not is_instance_valid(hand_card):
				continue
			var cid: String = hand_card.get_database_key()
			if cid == "Forbidden Fruit": hand_burn += 4
			elif cid == "Dimme": hand_burn += 3
			elif cid == "Erge": hand_burn += 2
			elif cid == "Jall": hand_burn += 1
			elif cid == "Eratemu": hand_burn += 4
			elif cid == "Aesma": hand_burn += 2
	if (board_atk * 2 + hand_burn) >= enemy_emperor.current_health:
		if enemy_emperor.current_health <= 16:
			return get_policy_weight("two_turn_clock_bonus", 6.0)
		return get_policy_weight("two_turn_clock_bonus", 6.0) * 0.75
	# Also encourage closing against post-Ereshkigal 28+ HP Emperors when we own a commanding board
	if enemy_emperor.current_health >= 28 and board_atk >= 8:
		return get_policy_weight("two_turn_clock_bonus", 6.0) * 0.65
	return 0.0


func compute_enemy_lethal_threat(match_host: Node, bot_player_id: int) -> Dictionary:
	var result: Dictionary = {
		"is_in_danger": false,
		"incoming_damage": 0,
		"threatening_units": {},
		"my_emperor_hp": 20,
	}
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emperor) or not is_instance_valid(my_emperor.card_is_in_slot):
		return result
	var emp_hp: int = my_emperor.current_health
	result["my_emperor_hp"] = emp_hp
	if is_emperor_protected_from_lethal(match_host, bot_player_id):
		return result
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_units := get_board_units(match_host, bot_player_id)
	var taunt_hp_buffer: int = 0
	for ally in my_units:
		if not ally.is_face_down and not ally.is_emperor_card and status_sys.has_status(ally, GameConstantsScript.StatusType.TAUNT):
			taunt_hp_buffer += ally.current_health
	var total_threat: int = 0
	var threat_map: Dictionary = {}
	for enemy in get_board_units(match_host, enemy_id):
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		if enemy.is_face_down:
			continue
		if status_sys.has_status(enemy, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(enemy, GameConstantsScript.StatusType.SLUMBER):
			continue
		var eff_atk: int = get_effective_attack_damage(match_host, enemy)
		if eff_atk <= 0:
			continue
		var reach: int = enemy.current_attack_range + (0 if status_sys.has_status(enemy, GameConstantsScript.StatusType.GROUNDED) else enemy.current_move_range)
		var dist: int = calculate_grid_distance(enemy.card_is_in_slot, my_emperor.card_is_in_slot)
		if dist <= reach:
			total_threat += eff_atk
			threat_map[str(enemy.name)] = eff_atk
	var effective_threat: int = maxi(0, total_threat - taunt_hp_buffer)
	result["incoming_damage"] = effective_threat
	result["threatening_units"] = threat_map
	result["is_in_danger"] = (effective_threat >= emp_hp) or (emp_hp <= 8 and effective_threat >= emp_hp - 2)
	return result


## Maps empty board slot names that a ready allied unit wants to step onto in order to attack immediately.
func compute_ready_attacker_move_lanes(match_host: Node, bot_player_id: int) -> Dictionary:
	var lanes: Dictionary = {}
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	for ally in get_board_units(match_host, bot_player_id):
		if ally.is_face_down or ally.is_emperor_card:
			continue
		if not status_sys.can_unit_move(ally) or not status_sys.can_unit_attack(ally):
			continue
		var eff_atk: int = get_effective_attack_damage(match_host, ally)
		if eff_atk < 2:
			continue
		var reachable_dict: Dictionary = match_host.card_manager.board_state.movement_map.get(ally.name, {})
		if reachable_dict.is_empty():
			continue
		for slot_name in reachable_dict.keys():
			var dest_slot: Node2D = match_host.game_board.get_slot_by_name(slot_name)
			if not is_instance_valid(dest_slot) or dest_slot.is_occupied:
				continue
			var ignores_taunt: bool = status_sys.has_status(ally, GameConstantsScript.StatusType.IGNORE_TAUNT)
			var taunt_in_range: bool = false
			if not ignores_taunt:
				for taunt_check in enemy_units:
					if not taunt_check.is_face_down and status_sys.has_status(taunt_check, GameConstantsScript.StatusType.TAUNT) and is_instance_valid(taunt_check.card_is_in_slot):
						if calculate_grid_distance(dest_slot, taunt_check.card_is_in_slot) <= ally.current_attack_range:
							taunt_in_range = true
							break
			for enemy in enemy_units:
				if not is_instance_valid(enemy.card_is_in_slot) or not status_sys.is_attack_targetable(enemy, ally):
					continue
				if taunt_in_range and (enemy.is_face_down or not status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT)):
					continue
				if calculate_grid_distance(dest_slot, enemy.card_is_in_slot) <= ally.current_attack_range:
					if enemy.is_emperor_card or eff_atk >= enemy.current_health:
						lanes[slot_name] = maxf(float(lanes.get(slot_name, 0.0)), float(eff_atk) + (4.0 if enemy.is_emperor_card else 2.0))
						break
	return lanes


func refresh_decision_board_cache(match_host: Node) -> void:
	cached_all_units.clear()
	cached_p1_units.clear()
	cached_p2_units.clear()
	cached_all_slots.clear()
	cached_p1_emperor = null
	cached_p2_emperor = null
	if match_host.game_board != null:
		for column_array in match_host.game_board.board_slots:
			for slot_node in column_array:
				if is_instance_valid(slot_node):
					cached_all_slots.append(slot_node)
					if slot_node.is_occupied and is_instance_valid(slot_node.card_in_slot):
						var unit := slot_node.card_in_slot as BaseCard
						if unit != null and unit.current_health > 0:
							cached_all_units.append(unit)
							var owner_id: int = unit.get_owner_player_id()
							if owner_id == 1:
								cached_p1_units.append(unit)
								if unit.is_emperor_card:
									cached_p1_emperor = unit
							elif owner_id == 2:
								cached_p2_units.append(unit)
								if unit.is_emperor_card:
									cached_p2_emperor = unit
	decision_cache_active = true


func clear_decision_board_cache() -> void:
	decision_cache_active = false
	current_threat_zone_map = {}
	cached_all_units.clear()
	cached_p1_units.clear()
	cached_p2_units.clear()
	cached_all_slots.clear()
	cached_p1_emperor = null
	cached_p2_emperor = null


# ---------------------------------------------------------------------------
# BOARD INSPECTION & SCORING HELPERS
# ---------------------------------------------------------------------------

func get_board_units(match_host: Node, filter_player_id: int = 0) -> Array[BaseCard]:
	if decision_cache_active:
		if filter_player_id == 1:
			return cached_p1_units
		if filter_player_id == 2:
			return cached_p2_units
		return cached_all_units
	var units: Array[BaseCard] = []
	if match_host.card_manager == null:
		return units
	for child in match_host.card_manager.get_children():
		if not (child is BaseCard):
			continue
		var unit := child as BaseCard
		if not is_instance_valid(unit.card_is_in_slot) or unit.current_health <= 0:
			continue
		if filter_player_id != 0 and unit.get_owner_player_id() != filter_player_id:
			continue
		units.append(unit)
	return units


func get_all_board_slots(match_host: Node) -> Array[Node2D]:
	if decision_cache_active:
		return cached_all_slots
	var slots: Array[Node2D] = []
	if match_host.game_board == null:
		return slots
	for column_array in match_host.game_board.board_slots:
		for slot_node in column_array:
			if is_instance_valid(slot_node):
				slots.append(slot_node)
	return slots


func get_emperor_on_board(match_host: Node, player_id: int) -> BaseCard:
	if decision_cache_active:
		return cached_p1_emperor if player_id == 1 else (cached_p2_emperor if player_id == 2 else null)
	for unit in get_board_units(match_host, player_id):
		if unit.is_emperor_card:
			return unit
	return null


func find_emperor_in_hand(player_obj: Player) -> BaseCard:
	for card in player_obj.hand_cards:
		if is_instance_valid(card) and card.is_emperor_card:
			return card
	return null


func has_board_unit_by_id(match_host: Node, owner_id: int, card_id: String) -> bool:
	for unit in get_board_units(match_host, owner_id):
		if not unit.is_face_down and unit.get_database_key() == card_id:
			return true
	return false


func count_injured_allied_heroes(match_host: Node, player_id: int) -> int:
	var count: int = 0
	for unit in get_board_units(match_host, player_id):
		if not unit.is_face_down and unit.card_type_enum == GameConstantsScript.CardType.HERO and unit.current_health < unit.max_health:
			count += 1
	return count


func count_cursed_units(match_host: Node, owner_filter: int = 0) -> int:
	var count: int = 0
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	for unit in get_board_units(match_host, owner_filter):
		if not unit.is_face_down and status_sys.has_negative_status(unit):
			count += 1
	return count


func is_emperor_protected_from_lethal(match_host: Node, emperor_owner_id: int) -> bool:
	return has_board_unit_by_id(match_host, emperor_owner_id, "Indrajit") or has_board_unit_by_id(match_host, emperor_owner_id, "Preta")


func get_unit_artifact_name(match_host: Node, unit: BaseCard) -> String:
	if not is_instance_valid(unit):
		return ""
	if match_host != null and match_host.get("effect_manager") != null:
		var snapshot: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(unit)
		var snap_name: String = str(snapshot.get("artifact_name", ""))
		if not snap_name.is_empty():
			return snap_name
	if unit.equipped_artifact != null:
		return unit.equipped_artifact.artifact_name
	return ""


func get_effective_attack_damage(match_host: Node, unit: BaseCard) -> int:
	if not is_instance_valid(unit):
		return 0
	var base_dmg: int = maxi(0, unit.current_attack)
	if get_unit_artifact_name(match_host, unit) == "Vajra":
		base_dmg += 2
	return base_dmg


func has_unit_attack_threat(match_host: Node, unit: BaseCard) -> bool:
	return get_effective_attack_damage(match_host, unit) > 0


func evaluate_unit_value(match_host: Node, unit: BaseCard) -> float:
	if not is_instance_valid(unit) or unit.current_health <= 0:
		return 0.0
	if unit.is_face_down:
		var known_fd_id: String = get_public_known_unit_id(unit, active_decision_bot_id)
		if active_decision_bot_id > 0 and unit.get_owner_player_id() != active_decision_bot_id and not known_fd_id.is_empty():
			if known_fd_id == "Ereshkigal":
				return 42.0
			if known_fd_id in ["Vodnik", "Erzulie Dantor", "Dera Buranka"]:
				return 22.0
			var known_fd_threat: float = BotCardTaggerScript.get_threat_bonus(known_fd_id)
			if known_fd_threat > 0.0:
				return 5.5 + known_fd_threat * 0.9
		return 5.5
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var cannot_atk_live: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.CANNOT_ATTACK)
	var has_taunt_live: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT)
	var atk_weight_live: float = (1.0 if has_taunt_live else 0.65) if cannot_atk_live else 1.6
	var hp_weight_live: float = (1.35 if has_taunt_live else 1.25) if cannot_atk_live else 1.15
	var value: float = float(unit.current_attack) * atk_weight_live + float(unit.current_health) * hp_weight_live
	if unit.is_emperor_card:
		value += 28.0
	var card_id: String = unit.get_database_key()
	var eng_threat_bonus: float = BotCardTaggerScript.get_threat_bonus(card_id)
	if eng_threat_bonus > 0.0:
		value += eng_threat_bonus
	if not status_sys.has_status(unit, GameConstantsScript.StatusType.SILENCED):
		if card_id == "Etemmu":
			value += 4.0
		elif card_id == "Cherufe":
			value += 3.0
		elif card_id == "Citipati":
			var cit_owner: Player = match_host.get_player_by_id(unit.get_owner_player_id())
			var cit_deck_size: int = cit_owner.deck_cards.size() if cit_owner != null else 10
			if cit_deck_size <= 5:
				value -= 4.0
			else:
				var set_cards_count: int = 0
				for slot_cit in get_all_board_slots(match_host):
					if slot_cit.is_occupied and is_instance_valid(slot_cit.card_in_slot) and slot_cit.card_in_slot.is_face_down:
						set_cards_count += 1
				value += 2.0 + float(mini(3, set_cards_count)) * 2.0
	if card_id == "Ereshkigal" and active_decision_bot_id > 0 and unit.get_owner_player_id() != active_decision_bot_id:
		# Ereshkigal kill-on-sight even after Battlecry resolves so opponent cannot Vodnik/Hallucination-loop her!
		var eresh_loop_mult: float = 1.15 if bool(current_matchup_profile.get("loop_denial_caution", false)) else 1.0
		value += (14.0 + float(unit.current_health) * 1.4) * eresh_loop_mult
	elif active_decision_bot_id > 0 and unit.get_owner_player_id() != active_decision_bot_id and not status_sys.has_status(unit, GameConstantsScript.StatusType.SILENCED):
		var loop_caution_live: bool = bool(current_matchup_profile.get("loop_denial_caution", false))
		var loop_mult_live: float = float(current_matchup_profile.get("loop_denial_mult", 1.0))
		if card_id == "Dera Buranka":
			value += 12.0 * loop_mult_live
		elif card_id == "Vodnik":
			value += (6.0 * loop_mult_live) if loop_caution_live else 3.0
		elif card_id == "Erzulie Dantor":
			value += 8.0 * loop_mult_live
		if loop_caution_live and BotCardTaggerScript.is_hallucination_priority_copy_target(card_id):
			var has_any_curse: bool = (
				status_sys.has_status(unit, GameConstantsScript.StatusType.BLINDNESS)
				or status_sys.has_status(unit, GameConstantsScript.StatusType.GROUNDED)
				or status_sys.has_status(unit, GameConstantsScript.StatusType.PARALYZED)
				or status_sys.has_status(unit, GameConstantsScript.StatusType.SLUMBER)
			)
			if has_any_curse:
				value += 6.5
	if bool(current_matchup_profile.get("robe_otk_caution", false)) and card_id in ["Alaksmi", "Kubera"]:
		if active_decision_bot_id > 0 and unit.get_owner_player_id() != active_decision_bot_id:
			value += 6.0
	if status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD):
		value += 3.5
	if status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT):
		value += 2.2
	if status_sys.has_status(unit, GameConstantsScript.StatusType.INVISIBILITY):
		value += 2.8
	if unit.current_attack_range >= 2:
		value += 2.0
	if unit.current_move_range >= 2:
		value += 1.2
	if status_sys.has_status(unit, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(unit, GameConstantsScript.StatusType.SLUMBER):
		value *= 0.65
	elif status_sys.has_status(unit, GameConstantsScript.StatusType.BLINDNESS):
		value *= 0.78
	return value


func is_immune_to_damage(match_host: Node, target: BaseCard, source: BaseCard, is_combat: bool) -> bool:
	if not is_instance_valid(target):
		return false
	var status_sys: StatusSystem = match_host.effect_manager.status_system if (match_host != null and match_host.effect_manager != null) else null
	if status_sys != null:
		if status_sys.has_status(target, GameConstantsScript.StatusType.DAMAGE_IMMUNITY):
			return true
		if not target.is_face_down and status_sys.has_status(target, GameConstantsScript.StatusType.HIGH_ATK_COMBAT_ONLY):
			var valid_high_atk_attacker: bool = (
				is_combat
				and is_instance_valid(source)
				and not source.is_face_down
				and source.current_attack >= target.current_attack
			)
			return not valid_high_atk_attacker
	if not target.is_face_down and target.get_database_key() == "Shiva" and is_combat and is_instance_valid(source) and not source.is_face_down:
		return source.current_attack < target.current_attack
	return false


func is_immune_to_destroy(match_host: Node, target: BaseCard) -> bool:
	if not is_instance_valid(target) or target.is_face_down:
		return false
	var status_sys: StatusSystem = match_host.effect_manager.status_system if (match_host != null and match_host.effect_manager != null) else null
	if status_sys == null:
		return false
	return status_sys.has_status(target, GameConstantsScript.StatusType.DESTROY_IMMUNE)


func can_damage_shiva(attacker: BaseCard, defender: BaseCard) -> bool:
	if not is_instance_valid(defender) or defender.is_face_down:
		return true
	var has_high_atk_filter: bool = (
		defender.card_data != null
		and defender.card_data.innate_statuses.has(GameConstantsScript.StatusType.HIGH_ATK_COMBAT_ONLY)
	)
	if not has_high_atk_filter and defender.get_database_key() != "Shiva":
		return true
	return is_instance_valid(attacker) and not attacker.is_face_down and attacker.current_attack >= defender.current_attack


func calculate_grid_distance(slot_a: Node2D, slot_b: Node2D) -> int:
	if not is_instance_valid(slot_a) or not is_instance_valid(slot_b):
		return 99
	var pos_a: Vector2i = slot_a.data.grid_position
	var pos_b: Vector2i = slot_b.data.grid_position
	return absi(pos_a.x - pos_b.x) + absi(pos_a.y - pos_b.y)


func can_unit_attack_target_after_move(match_host: Node, bot_player_id: int, unit: BaseCard, target_unit: BaseCard) -> StringName:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	if not is_instance_valid(unit) or not is_instance_valid(target_unit):
		return &""
	if not is_instance_valid(unit.card_is_in_slot) or not is_instance_valid(target_unit.card_is_in_slot):
		return &""
	if unit.is_face_down or not status_sys.can_unit_move(unit) or not status_sys.can_unit_attack(unit):
		return &""
	if not status_sys.is_attack_targetable(target_unit, unit):
		return &""

	var ignores_taunt: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_TAUNT)
	var target_is_taunt: bool = (not target_unit.is_face_down) and status_sys.has_status(target_unit, GameConstantsScript.StatusType.TAUNT)
	var enemy_id: int = target_unit.get_owner_player_id()
	var enemy_taunts: Array[BaseCard] = []
	if not ignores_taunt and not target_is_taunt:
		for enemy in get_board_units(match_host, enemy_id):
			if not enemy.is_face_down and status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT) and is_instance_valid(enemy.card_is_in_slot):
				enemy_taunts.append(enemy)

	match_host.card_manager.board_state.precompute_unit_options(unit)
	var reachable_dict: Dictionary = match_host.card_manager.board_state.movement_map.get(unit.name, {})
	var best_swap_slot: StringName = &""
	for slot_name in reachable_dict.keys():
		var dest_slot: Node2D = match_host.game_board.get_slot_by_name(slot_name)
		if not is_instance_valid(dest_slot):
			continue
		if not match_host.action_validator.validate_move(bot_player, unit, dest_slot):
			continue
		var dist_to_target := calculate_grid_distance(dest_slot, target_unit.card_is_in_slot)
		if dist_to_target <= 0 or dist_to_target > unit.current_attack_range:
			continue
		var blocked_by_taunt: bool = false
		for taunt_unit in enemy_taunts:
			if calculate_grid_distance(dest_slot, taunt_unit.card_is_in_slot) <= unit.current_attack_range:
				blocked_by_taunt = true
				break
		if blocked_by_taunt:
			continue
		# Avoid ally-swap self-sabotage in combined lethal! If swapping with an allied unit that can
		# currently attack target_unit, only allow the swap if that ally retains reach from unit's slot
		# or moving unit strictly hits harder.
		if dest_slot.is_occupied and is_instance_valid(dest_slot.card_in_slot):
			var displaced_ally := dest_slot.card_in_slot as BaseCard
			if not displaced_ally.is_face_down and status_sys.can_unit_attack(displaced_ally):
				var ally_had_reach: bool = calculate_grid_distance(dest_slot, target_unit.card_is_in_slot) <= displaced_ally.current_attack_range
				var ally_keeps_reach: bool = calculate_grid_distance(unit.card_is_in_slot, target_unit.card_is_in_slot) <= displaced_ally.current_attack_range
				if ally_had_reach and not ally_keeps_reach:
					if get_effective_attack_damage(match_host, unit) <= get_effective_attack_damage(match_host, displaced_ally):
						continue
					best_swap_slot = dest_slot.data.slot_name
					continue
		return dest_slot.data.slot_name
	return best_swap_slot


func get_enemy_visible_lp_curse(match_host: Node, bot_player_id: int) -> int:
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	if not is_instance_valid(enemy_emperor) or enemy_emperor.get_database_key() != "Emperor of Lost Paradise":
		return 0
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	return int(status_sys.peek_lp_queue(enemy_id, 0))


func is_slot_in_inner_ring(match_host: Node, slot_node: Node2D) -> bool:
	if not is_instance_valid(slot_node) or slot_node.data == null or match_host.game_board == null:
		return false
	var board_slots: Array = match_host.game_board.board_slots
	var grid_cols: int = board_slots.size()
	var grid_rows: int = (board_slots[0] as Array).size() if grid_cols > 0 and board_slots[0] is Array else 0
	if grid_cols <= 2 or grid_rows <= 2:
		return false
	var pos: Vector2i = slot_node.data.grid_position
	return pos.x > 0 and pos.x < grid_cols - 1 and pos.y > 0 and pos.y < grid_rows - 1


func is_emperor_attack_profitable_with_bonus(
	match_host: Node,
	my_emperor: BaseCard,
	enemy: BaseCard,
	projected_attack_bonus: int
) -> bool:
	if not is_instance_valid(my_emperor) or not is_instance_valid(enemy):
		return false
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var projected_atk: int = get_effective_attack_damage(match_host, my_emperor) + maxi(0, projected_attack_bonus)
	if projected_atk <= 0:
		return false
	if enemy.is_emperor_card:
		if is_emperor_protected_from_lethal(match_host, enemy.get_owner_player_id()):
			return false
		# Don't waste a huge temp buff just to pop Sacred Shield unless lethal/multi-hit plan
		if status_sys.has_status(enemy, GameConstantsScript.StatusType.SACRED_SHIELD) and projected_attack_bonus >= 3:
			return false
		return true
	# Never swing Emperor into a damage-immune or HIGH_ATK_COMBAT_ONLY / Shiva target if projected ATK still fails threshold
	if status_sys.has_status(enemy, GameConstantsScript.StatusType.DAMAGE_IMMUNITY):
		return false
	if not enemy.is_face_down and (status_sys.has_status(enemy, GameConstantsScript.StatusType.HIGH_ATK_COMBAT_ONLY) or enemy.get_database_key() == "Shiva") and projected_atk < enemy.current_attack:
		return false
	var ignores_retal: bool = status_sys.has_status(my_emperor, GameConstantsScript.StatusType.IGNORE_RETALIATION) or status_sys.has_status(my_emperor, GameConstantsScript.StatusType.SACRED_SHIELD) or get_unit_artifact_name(match_host, my_emperor) == "Jade Sphere"
	var retal_dmg: int = 0
	if not ignores_retal and status_sys.can_unit_retaliate(my_emperor, enemy):
		if enemy.is_face_down:
			var known_emp_enemy_id: String = get_public_known_unit_id(enemy, my_emperor.get_owner_player_id())
			retal_dmg = enemy.base_attack if not known_emp_enemy_id.is_empty() else 2
		else:
			retal_dmg = maxi(0, enemy.current_attack)
	var art_hp: int = int(match_host.effect_manager.get_artifact_sync_snapshot(my_emperor).get("artifact_health", 0))
	var emp_hp_after: int = my_emperor.current_health - maxi(0, retal_dmg - art_hp)
	if emp_hp_after <= 0:
		return false
	var kills_target: bool = (not enemy.is_face_down) and (not status_sys.has_status(enemy, GameConstantsScript.StatusType.SACRED_SHIELD)) and projected_atk >= enemy.current_health
	# Don't cast a temp buff if retaliation would drop our Emperor to <= 5 HP against a non-Emperor hero!
	if emp_hp_after <= 5:
		return false
	if not kills_target and retal_dmg >= projected_atk:
		return false
	return kills_target or enemy.is_face_down or (projected_atk >= 3 and retal_dmg <= 2)


func can_emperor_reach_any_attack_this_turn(
	match_host: Node,
	bot_player_id: int,
	my_emperor: BaseCard,
	enemy_units: Array[BaseCard],
	projected_attack_bonus: int = 0
) -> Dictionary:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var result := {"can_reach": false, "hits_emperor": false, "profitable_attack": false, "needs_move": false, "dest_slot": &""}
	if not is_instance_valid(my_emperor) or not is_instance_valid(my_emperor.card_is_in_slot):
		return result
	if not status_sys.can_unit_attack(my_emperor):
		return result
	if status_sys.has_status(my_emperor, GameConstantsScript.StatusType.BLINDNESS) or status_sys.has_status(my_emperor, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(my_emperor, GameConstantsScript.StatusType.SLUMBER) or status_sys.has_status(my_emperor, GameConstantsScript.StatusType.CANNOT_ATTACK):
		return result

	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)

	# 1. Check direct range (allow 0 ATK Emperor if we're about to buff it with Heart Devourer / Sinhika!)
	var ignores_taunt: bool = status_sys.has_status(my_emperor, GameConstantsScript.StatusType.IGNORE_TAUNT)
	var in_range_enemies: Array[BaseCard] = []
	var taunt_enemies: Array[BaseCard] = []
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot) or not status_sys.is_attack_targetable(enemy, my_emperor):
			continue
		var dist := calculate_grid_distance(my_emperor.card_is_in_slot, enemy.card_is_in_slot)
		if dist > 0 and dist <= my_emperor.current_attack_range:
			in_range_enemies.append(enemy)
			if not enemy.is_face_down and status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT):
				taunt_enemies.append(enemy)
	var valid_direct: Array[BaseCard] = in_range_enemies if (ignores_taunt or taunt_enemies.is_empty()) else taunt_enemies
	if not valid_direct.is_empty():
		result["can_reach"] = true
		for enemy in valid_direct:
			var is_prof: bool = is_emperor_attack_profitable_with_bonus(match_host, my_emperor, enemy, projected_attack_bonus)
			if is_prof:
				result["profitable_attack"] = true
			if enemy.is_emperor_card and not enemy_emp_protected and is_prof:
				result["hits_emperor"] = true
				return result

	# 2. Check move + attack reach
	for enemy in enemy_units:
		var dest_slot := can_unit_attack_target_after_move(match_host, bot_player_id, my_emperor, enemy)
		if dest_slot != &"":
			result["can_reach"] = true
			var is_prof_mv: bool = is_emperor_attack_profitable_with_bonus(match_host, my_emperor, enemy, projected_attack_bonus)
			if is_prof_mv:
				result["profitable_attack"] = true
			if enemy.is_emperor_card and not enemy_emp_protected and is_prof_mv:
				result["hits_emperor"] = true
				result["needs_move"] = true
				result["dest_slot"] = dest_slot
				return result
			if is_prof_mv and result["dest_slot"] == &"":
				result["needs_move"] = true
				result["dest_slot"] = dest_slot
	return result


func compute_stall4robe_otk_plan(
	match_host: Node,
	bot_player_id: int,
	my_emperor: BaseCard,
	enemy_emperor: BaseCard,
	my_units: Array[BaseCard],
	any_valid_unit_slot: bool,
	empty_slot_count: int
) -> Dictionary:
	if not is_instance_valid(my_emperor) or not is_instance_valid(enemy_emperor):
		return {}
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bot_player == null:
		return {}
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var has_robe_on_emp: bool = get_unit_artifact_name(match_host, my_emperor) == "Prickly Robe"
	var alaksmi_on_board: BaseCard = null
	var alaksmi_set_on_board: BaseCard = null
	var kubera_on_board: bool = false
	for ally in my_units:
		var ak: String = ally.get_database_key()
		if ally.is_face_down:
			if ak == "Alaksmi" and ally.has_flip_action_available and bot_player.current_ap >= 1:
				if alaksmi_set_on_board == null or ally.base_health > alaksmi_set_on_board.base_health:
					alaksmi_set_on_board = ally
			continue
		if ak == "Alaksmi" and (alaksmi_on_board == null or ally.current_health > alaksmi_on_board.current_health):
			alaksmi_on_board = ally
		elif ak == "Kubera":
			kubera_on_board = true

	var robe_hand_cost: int = -1
	var alaksmi_hand_cost: int = -1
	var kubera_hand_cost: int = -1
	var daitya_hand_cost: int = -1
	var daitya_count: int = 0
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		var cid: String = hand_card.get_database_key()
		var cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		if cid == "Prickly Robe" and robe_hand_cost < 0: robe_hand_cost = cost
		elif cid == "Alaksmi" and alaksmi_hand_cost < 0: alaksmi_hand_cost = cost
		elif cid == "Kubera" and kubera_hand_cost < 0: kubera_hand_cost = cost
		elif cid == "Daitya":
			daitya_count += 1
			if daitya_hand_cost < 0: daitya_hand_cost = cost

	if daitya_hand_cost < 0 or not any_valid_unit_slot:
		return {}
	if not has_robe_on_emp and robe_hand_cost < 0:
		return {}
	var has_alaksmi_any: bool = (alaksmi_on_board != null) or (alaksmi_set_on_board != null) or (alaksmi_hand_cost >= 0)
	if not has_alaksmi_any:
		return {}

	var ap_needed: int = daitya_hand_cost
	var slots_needed: int = 1
	var steps: Array[String] = []
	if not has_robe_on_emp:
		ap_needed += robe_hand_cost
		steps.append("Prickly Robe")
	if alaksmi_on_board == null:
		if alaksmi_set_on_board != null:
			ap_needed += 1
			steps.append("Flip:Alaksmi")
		else:
			ap_needed += alaksmi_hand_cost
			slots_needed += 1
			steps.append("Alaksmi")

	var can_use_kubera: bool = kubera_on_board
	var robe_armor_hp: int = 0 if has_robe_on_emp else 4
	var enemy_shield_absorb: int = 2 if status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD) else 0
	var alaksmi_hp: int = alaksmi_on_board.current_health if alaksmi_on_board != null else 5
	var finite_burn: int = mini(4, alaksmi_hp) * 2 - enemy_shield_absorb
	var need_kubera: bool = (not kubera_on_board) and (finite_burn < enemy_emperor.current_health)

	var has_robe_pkg: bool = has_robe_combo_package(match_host, bot_player_id)
	if need_kubera:
		if kubera_hand_cost >= 0 and (ap_needed + kubera_hand_cost) <= bot_player.current_ap and (slots_needed + 1) <= empty_slot_count:
			ap_needed += kubera_hand_cost
			slots_needed += 1
			can_use_kubera = true
			steps.append("Kubera")
		else:
			# Check 8-damage same-turn burst or 2-turn protected 4-piece assembly for ANY Veda deck with the Robe combo package
			if has_robe_pkg:
				if has_robe_on_emp and ap_needed <= bot_player.current_ap and slots_needed <= empty_slot_count and my_emperor.current_health >= 10:
					if enemy_emperor.current_health <= 14 or daitya_count >= 2 or (bot_player.max_ap >= 9 and kubera_hand_cost < 0):
						steps.append("Daitya")
						return {
							"is_lethal": false,
							"needs_emperor_buff_cards": [],
							"move_attackers": {},
							"burn_cards": [],
							"direct_attackers": [],
							"pop_shield_with_erge": false,
							"otk_steps": [],
							"otk_burst_steps": steps,
							"otk_hold_pieces": false,
						}
				# Protect 4-piece combo when almost affordable next turn
				if kubera_hand_cost >= 0 and (ap_needed + kubera_hand_cost) <= bot_player.max_ap + 1:
					return {
						"is_lethal": false,
						"needs_emperor_buff_cards": [],
						"move_attackers": {},
						"burn_cards": [],
						"direct_attackers": [],
						"pop_shield_with_erge": false,
						"otk_steps": [],
						"otk_burst_steps": [],
						"otk_hold_pieces": true,
					}
			return {}

	if ap_needed > bot_player.current_ap or slots_needed > empty_slot_count:
		if has_robe_pkg and ap_needed <= bot_player.max_ap + 1 and slots_needed <= empty_slot_count:
			return {
				"is_lethal": false,
				"needs_emperor_buff_cards": [],
				"move_attackers": {},
				"burn_cards": [],
				"direct_attackers": [],
				"pop_shield_with_erge": false,
				"otk_steps": [],
				"otk_burst_steps": [],
				"otk_hold_pieces": true,
			}
		return {}

	var surviving_emp_hp: int = my_emperor.current_health + robe_armor_hp
	var effective_otk_dmg: int = ((surviving_emp_hp - 1) * 2 - enemy_shield_absorb) if can_use_kubera else finite_burn
	if effective_otk_dmg < enemy_emperor.current_health:
		return {}

	steps.append("Daitya")
	return {
		"is_lethal": true,
		"needs_emperor_buff_cards": [],
		"move_attackers": {},
		"burn_cards": [],
		"direct_attackers": [],
		"pop_shield_with_erge": false,
		"otk_steps": steps,
		"otk_burst_steps": [],
		"otk_hold_pieces": false,
	}


func compute_combined_lethal_plan(match_host: Node, bot_player_id: int) -> Dictionary:
	var empty_plan := {
		"is_lethal": false,
		"needs_emperor_buff_cards": [],
		"move_attackers": {},
		"burn_cards": [],
		"direct_attackers": [],
		"pop_shield_with_erge": false,
		"otk_steps": [],
	}
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	if not is_instance_valid(enemy_emperor) or enemy_emperor.current_health <= 0:
		return empty_plan
	if is_emperor_protected_from_lethal(match_host, enemy_id):
		return empty_plan

	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var emp_has_shield: bool = status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD)
	var emp_spell_targetable: bool = status_sys.is_spell_targetable(enemy_emperor, false)

	var direct_attackers: Array[String] = []
	var move_attackers: Dictionary = {}
	var shieldable_hits: Array[int] = []
	var piercing_damage: int = 0
	var my_emp_hit_index: int = -1
	var my_emp_pierces: bool = is_instance_valid(my_emperor) and status_sys.has_status(my_emperor, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
	var my_emp_can_reach_face: bool = false
	var my_emp_needs_move: bool = false
	var my_emp_move_slot: StringName = &""

	for unit in my_units:
		if not status_sys.can_unit_attack(unit):
			continue
		if unit.is_emperor_card:
			var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, unit, enemy_units)
			if bool(emp_reach["hits_emperor"]):
				my_emp_can_reach_face = true
				my_emp_needs_move = bool(emp_reach["needs_move"])
				my_emp_move_slot = emp_reach["dest_slot"]
				var emp_eff_dmg: int = get_effective_attack_damage(match_host, unit)
				if emp_eff_dmg > 0:
					if my_emp_needs_move:
						move_attackers[unit.name] = my_emp_move_slot
					else:
						direct_attackers.append(unit.name)
					if my_emp_pierces:
						piercing_damage += emp_eff_dmg
					else:
						my_emp_hit_index = shieldable_hits.size()
						shieldable_hits.append(emp_eff_dmg)
			continue

		var unit_eff_dmg: int = get_effective_attack_damage(match_host, unit)
		if unit_eff_dmg <= 0:
			continue
		var unit_pierces: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
		if match_host.action_validator.validate_attack(bot_player, unit, enemy_emperor):
			direct_attackers.append(unit.name)
			if unit_pierces:
				piercing_damage += unit_eff_dmg
			else:
				shieldable_hits.append(unit_eff_dmg)
		else:
			var dest_slot := can_unit_attack_target_after_move(match_host, bot_player_id, unit, enemy_emperor)
			if dest_slot != &"":
				move_attackers[unit.name] = dest_slot
				if unit_pierces:
					piercing_damage += unit_eff_dmg
				else:
					shieldable_hits.append(unit_eff_dmg)

	# Collect empty slot availability for hand unit burn cards
	var empty_slot_count: int = 0
	for slot_node in get_all_board_slots(match_host):
		if not slot_node.is_occupied:
			empty_slot_count += 1
	var reserved_move_slots: Dictionary = {}
	for mv_slot in move_attackers.values():
		reserved_move_slots[mv_slot] = true
	var any_valid_unit_slot: bool = false
	var any_charge_face_slot: bool = false
	var any_unreserved_charge_face_slot: bool = false
	for slot_node in get_all_board_slots(match_host):
		if slot_node.is_occupied:
			continue
		var valid_deploy: bool = false
		if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot):
			if calculate_grid_distance(slot_node, my_emperor.card_is_in_slot) <= 2:
				valid_deploy = true
		if not valid_deploy:
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO and is_instance_valid(ally.card_is_in_slot):
					for adj_slot in match_host.card_manager.placement.get_adjacent_slots(ally.card_is_in_slot):
						if adj_slot == slot_node:
							valid_deploy = true
							break
				if valid_deploy:
					break
		if valid_deploy:
			any_valid_unit_slot = true
			if is_instance_valid(enemy_emperor.card_is_in_slot) and calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) == 1:
				var charge_blocked_by_taunt: bool = false
				for enemy_t in enemy_units:
					if not enemy_t.is_face_down and status_sys.has_status(enemy_t, GameConstantsScript.StatusType.TAUNT) and is_instance_valid(enemy_t.card_is_in_slot):
						if calculate_grid_distance(slot_node, enemy_t.card_is_in_slot) == 1:
							charge_blocked_by_taunt = true
							break
				if not charge_blocked_by_taunt:
					any_charge_face_slot = true
					if not reserved_move_slots.has(slot_node.data.slot_name):
						any_unreserved_charge_face_slot = true
	# Only use Charge lethal in combined plan if a tile is unreserved OR we aren't fighting a move attacker for it
	if any_charge_face_slot and not any_unreserved_charge_face_slot:
		var has_high_charge_hand: bool = false
		for h_chk in bot_player.hand_cards:
			if not is_instance_valid(h_chk):
				continue
			var h_tag_profile: Dictionary = BotCardTaggerScript.get_profile(h_chk.card_data)
			var is_high_charge: bool = (
				h_chk.get_database_key() in ["Eratemu", "Aesma"]
				or (BotCardTaggerScript.has_tag(h_tag_profile, BotCardTaggerScript.TAG_CHARGE) and h_chk.base_attack >= 2)
			)
			if is_high_charge:
				var hc_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, h_chk.card_data, h_chk.current_cost)
				if hc_cost <= bot_player.current_ap:
					has_high_charge_hand = true
					break
		if has_high_charge_hand:
			# Evict weaker move-attackers from contested Charge face tiles so Eratemu/Aesma doesn't get self-blocked!
			var evicted_names: Array[String] = []
			for mv_name in move_attackers.keys():
				var mv_node := find_card_node_safe(match_host, str(mv_name))
				if is_instance_valid(mv_node) and get_effective_attack_damage(match_host, mv_node) < 3:
					evicted_names.append(str(mv_name))
			for ev_name in evicted_names:
				var ev_node := find_card_node_safe(match_host, ev_name)
				move_attackers.erase(ev_name)
				if is_instance_valid(ev_node):
					var ev_dmg: int = get_effective_attack_damage(match_host, ev_node)
					var ev_idx: int = shieldable_hits.find(ev_dmg)
					if ev_idx >= 0:
						shieldable_hits.remove_at(ev_idx)
		else:
			any_charge_face_slot = false

	var any_ready_hero_faces: bool = false
	for unit in my_units:
		if not unit.is_emperor_card and not unit.is_face_down and status_sys.can_unit_attack(unit):
			if match_host.action_validator.validate_attack(bot_player, unit, enemy_emperor) or can_unit_attack_target_after_move(match_host, bot_player_id, unit, enemy_emperor) != &"":
				any_ready_hero_faces = true
				break

	# Collect affordable hand burst options
	var burst_options: Array[Dictionary] = []
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.is_emperor_card:
			continue
		var cid: String = hand_card.get_database_key()
		var cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		if cost > bot_player.current_ap:
			continue
		match cid:
			"Heart Devourer":
				if my_emp_can_reach_face and match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS:
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 4, "cost": cost, "needs_slot": false})
			"Sinhika":
				if my_emp_can_reach_face and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 3, "cost": cost, "needs_slot": true})
			"Vajra":
				if my_emp_can_reach_face and get_unit_artifact_name(match_host, my_emperor) != "Vajra":
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 2, "cost": cost, "needs_slot": false})
			"Mystical Bell":
				if my_emp_can_reach_face and get_unit_artifact_name(match_host, my_emperor) == "":
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 2, "cost": cost, "needs_slot": false})
			"Kaumodaki":
				if my_emp_can_reach_face and get_unit_artifact_name(match_host, my_emperor) != "Kaumodaki":
					burst_options.append({"id": cid, "kind": "emp_buff", "dmg": 2, "cost": cost, "needs_slot": false})
			"Insane Contract":
				if any_ready_hero_faces:
					burst_options.append({"id": cid, "kind": "hero_buff", "dmg": 3, "cost": cost, "needs_slot": false})
			"Forbidden Fruit":
				if emp_spell_targetable and match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 4, "cost": cost, "needs_slot": false})
			"Dimme":
				if any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 3, "cost": cost, "needs_slot": true})
			"Erge":
				if emp_spell_targetable and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 2, "cost": cost, "needs_slot": true})
			"Jall":
				if emp_spell_targetable and any_valid_unit_slot:
					burst_options.append({"id": cid, "kind": "burn", "dmg": 1, "cost": cost, "needs_slot": true})
			"Beng":
				if any_charge_face_slot:
					burst_options.append({"id": cid, "kind": "charge", "dmg": 1, "cost": cost, "needs_slot": true})
			"Aesma":
				if any_charge_face_slot:
					burst_options.append({"id": cid, "kind": "charge", "dmg": 2, "cost": cost, "needs_slot": true})
			"Eratemu":
				if any_charge_face_slot:
					burst_options.append({"id": cid, "kind": "charge", "dmg": 4, "cost": cost, "needs_slot": true})
			_:
				# Data-driven fallback for Charge + buff-stacking + direct burn across Onmyodo & future factions.
				var card_tag_profile: Dictionary = BotCardTaggerScript.get_profile(hand_card.card_data)
				if hand_card.card_type_enum == GameConstantsScript.CardType.HERO and BotCardTaggerScript.has_tag(card_tag_profile, BotCardTaggerScript.TAG_CHARGE):
					if any_charge_face_slot and hand_card.base_attack > 0:
						var charge_dmg: int = hand_card.base_attack * maxi(1, hand_card.card_data.attacks_per_turn if hand_card.card_data != null else 1)
						burst_options.append({"id": cid, "kind": "charge", "dmg": charge_dmg, "cost": cost, "needs_slot": true})
				elif BotCardTaggerScript.has_tag(card_tag_profile, BotCardTaggerScript.TAG_BUFF_ATTACK):
					var buff_atk: int = int(card_tag_profile.get("buff_attack", 0))
					if buff_atk > 0:
						var needs_slot_for_buff: bool = hand_card.card_type_enum == GameConstantsScript.CardType.HERO
						var is_emp_only_buff: bool = BotCardTaggerScript.has_tag(card_tag_profile, BotCardTaggerScript.TAG_EMPEROR_BUFF)
						var spell_ok: bool = hand_card.card_type_enum != GameConstantsScript.CardType.SPELL or match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS
						if is_emp_only_buff and my_emp_can_reach_face and spell_ok and (not needs_slot_for_buff or any_valid_unit_slot):
							if hand_card.card_type_enum != GameConstantsScript.CardType.ARTIFACT or get_unit_artifact_name(match_host, my_emperor) != cid:
								burst_options.append({"id": cid, "kind": "emp_buff", "dmg": buff_atk, "cost": cost, "needs_slot": needs_slot_for_buff})
						elif not is_emp_only_buff and any_ready_hero_faces and spell_ok and (not needs_slot_for_buff or any_valid_unit_slot):
							burst_options.append({"id": cid, "kind": "hero_buff", "dmg": buff_atk, "cost": cost, "needs_slot": needs_slot_for_buff})
				elif BotCardTaggerScript.has_tag(card_tag_profile, BotCardTaggerScript.TAG_FACE_BURN):
					var burn_dmg: int = int(card_tag_profile.get("burst_damage", 0))
					if burn_dmg > 0 and emp_spell_targetable:
						var needs_slot_for_burn: bool = hand_card.card_type_enum == GameConstantsScript.CardType.HERO
						var burn_spell_ok: bool = hand_card.card_type_enum != GameConstantsScript.CardType.SPELL or match_host.action_validator.validate_cast_spell(bot_player, hand_card) == GameConstantsScript.PlacementReply.SUCCESS
						if burn_spell_ok and (not needs_slot_for_burn or any_valid_unit_slot):
							burst_options.append({"id": cid, "kind": "burn", "dmg": burn_dmg, "cost": cost, "needs_slot": needs_slot_for_burn})

	burst_options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var eff_a: float = float(a["dmg"]) / maxf(0.5, float(a["cost"]))
		var eff_b: float = float(b["dmg"]) / maxf(0.5, float(b["cost"]))
		if absf(eff_a - eff_b) > 0.01:
			return eff_a > eff_b
		return int(a["dmg"]) > int(b["dmg"])
	)

	var remaining_ap: int = bot_player.current_ap
	var slots_left: int = empty_slot_count
	var emp_buff_total: int = 0
	var needs_emperor_buff_cards: Array[String] = []
	var burn_cards: Array[String] = []
	var used_erge_for_shield: bool = false

	for opt in burst_options:
		var opt_cost: int = int(opt["cost"])
		if opt_cost > remaining_ap:
			continue
		if bool(opt["needs_slot"]) and slots_left <= 0:
			continue
		remaining_ap -= opt_cost
		if bool(opt["needs_slot"]):
			slots_left -= 1
		var opt_kind: String = str(opt["kind"])
		if opt_kind == "emp_buff":
			emp_buff_total += int(opt["dmg"])
			needs_emperor_buff_cards.append(str(opt["id"]))
		elif opt_kind == "hero_buff":
			needs_emperor_buff_cards.append(str(opt["id"]))
			if not shieldable_hits.is_empty():
				shieldable_hits[0] += int(opt["dmg"])
			else:
				shieldable_hits.append(int(opt["dmg"]))
		else:
			burn_cards.append(str(opt["id"]))
			shieldable_hits.append(int(opt["dmg"]))

	# Fold Emperor buff damage into Emperor's single attack hit (if Emperor reaches face)
	if emp_buff_total > 0 and my_emp_can_reach_face and is_instance_valid(my_emperor):
		if my_emp_pierces:
			piercing_damage += emp_buff_total
		elif my_emp_hit_index >= 0 and my_emp_hit_index < shieldable_hits.size():
			shieldable_hits[my_emp_hit_index] += emp_buff_total
		else:
			shieldable_hits.append(get_effective_attack_damage(match_host, my_emperor) + emp_buff_total)
		if my_emp_needs_move:
			move_attackers[my_emperor.name] = my_emp_move_slot
		elif not direct_attackers.has(my_emperor.name):
			direct_attackers.append(my_emperor.name)

	# Compute total damage after Sacred Shield absorption
	var shieldable_sorted := shieldable_hits.duplicate()
	shieldable_sorted.sort()
	var total_damage: int = piercing_damage
	for h in shieldable_sorted:
		total_damage += h
	if emp_has_shield and piercing_damage < enemy_emperor.current_health and not shieldable_sorted.is_empty():
		var popped_dmg: int = shieldable_sorted[0]
		total_damage -= popped_dmg
		if popped_dmg == 2 and burn_cards.has("Erge"):
			used_erge_for_shield = true

	if total_damage >= enemy_emperor.current_health:
		return {
			"is_lethal": true,
			"needs_emperor_buff_cards": needs_emperor_buff_cards,
			"move_attackers": move_attackers,
			"burn_cards": burn_cards,
			"direct_attackers": direct_attackers,
			"pop_shield_with_erge": used_erge_for_shield,
			"otk_steps": [],
		}

	# Check same-turn Stall4Robe OTK (Prickly Robe + Alaksmi + Daitya [+ Kubera]) from board + hand!
	var otk_plan := compute_stall4robe_otk_plan(match_host, bot_player_id, my_emperor, enemy_emperor, my_units, any_valid_unit_slot, empty_slot_count)
	if not otk_plan.is_empty():
		return otk_plan
	return empty_plan


func choose_best_emperor_slot(match_host: Node, bot_player_id: int) -> Node2D:
	var board_slots: Array = match_host.game_board.board_slots if match_host.game_board != null else []
	var grid_cols: int = board_slots.size()
	var grid_rows: int = (board_slots[0] as Array).size() if grid_cols > 0 and board_slots[0] is Array else 0
	var enemy_emperor := get_emperor_on_board(match_host, 2 if bot_player_id == 1 else 1)
	var enemy_has_pos: bool = is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot) and enemy_emperor.card_is_in_slot.data != null
	var enemy_pos: Vector2i = enemy_emperor.card_is_in_slot.data.grid_position if enemy_has_pos else Vector2i(-1, -1)
	var is_aggro: bool = is_aggro_archetype()
	var best_slot: Node2D = null
	var best_score: float = -9999.0

	for slot_node in get_all_board_slots(match_host):
		if slot_node.is_occupied or slot_node.data == null:
			continue
		var score: float = 0.0
		var pos: Vector2i = slot_node.data.grid_position
		var is_inner_col: bool = (grid_cols > 2) and (pos.x > 0 and pos.x < grid_cols - 1)
		var is_inner_row: bool = (grid_rows > 2) and (pos.y > 0 and pos.y < grid_rows - 1)
		var is_inner_ring: bool = is_inner_col and is_inner_row

		# ALL archetypes (including Control/Fortress/OTK) claim the inner center ring first!
		# Edge/corner spawns trap the Emperor's deployment reach and concede center control.
		if is_inner_ring:
			score += 14.0
		elif is_inner_col or is_inner_row:
			score += 3.0

		# Mild home-half tie-breaker (top inner row for P2, bottom inner row for P1)
		var mid_row_half: float = float(grid_rows - 1) * 0.5
		var is_home_half: bool = (pos.y < mid_row_half) if bot_player_id == 2 else (pos.y > mid_row_half)
		if is_home_half:
			score += 2.5

		if enemy_has_pos:
			var dx: int = absi(pos.x - enemy_pos.x)
			var dy: int = absi(pos.y - enemy_pos.y)
			var manhattan: int = dx + dy
			# Standard high-level opening: diagonally oppose the opponent's center Emperor (dx==1, dy==1)
			# so Turn 2 can step forward and flank/pincer from the opposite side!
			if is_inner_ring and dx == 1 and dy == 1:
				score += 11.0
			elif is_inner_ring and manhattan == 2:
				score += 7.0
			elif is_inner_ring and manhattan == 1:
				score += 4.5 if is_aggro else 1.5
			elif is_aggro:
				score += float(4 - mini(manhattan, 4)) * 1.4
		else:
			# Going first: claim inner center on home side to threaten immediate Turn 2 expansion.
			if is_inner_ring and is_home_half:
				score += 3.5

		score += randf_range(0.0, 0.25)
		if score > best_score:
			best_score = score
			best_slot = slot_node
	return best_slot


# ---------------------------------------------------------------------------
# CATEGORY 1: BELIEF CRYSTAL (STRICT VALUE DISCIPLINE)
# ---------------------------------------------------------------------------

const CRYSTAL_R1_ENGINE_CARDS: Array[String] = [
	"Tunda", "Diti", "Ashmodai", "Blacksmith: Engel", "Alaksmi", "Jarrah"
]

const CRYSTAL_S_TIER_SWINGS: Array[String] = [
	"Blood Offering", "Ereshkigal", "Elel", "Satan", "Puadotaci", "Indrajit",
	"Jarri", "Kuvalayapida", "Kubera", "Leviathan", "Prickly Robe", "Nintu", "Heros"
]

const CRYSTAL_A_TIER_SPIKES: Array[String] = [
	"Pulgasari", "Daitya", "Belphegor", "Nisroch", "Lucifer", "Shiva",
	"Orphidon", "Preta", "Pani", "Carvaka", "Trijata", "Manibhadra",
	"Eratemu", "Kaumodaki", "Jade Sphere", "Heart Devourer", "Vicious Wish",
	"Tawiskala", "Mutating Poison", "Vodnik", "Sappo Feruso", "Befana",
	"Erge", "Dimme", "Forbidden Fruit", "Sinhika", "Lilith", "Camazotz"
]

const CRYSTAL_LETHAL_UNLOCK_CARDS: Dictionary = {
	"Dimme": 3,
	"Raka": 2,
	"Dullahan": 2,
	"Heart Devourer": 4,
	"Insane Contract": 3,
	"Kaumodaki": 3,
	"Sinhika": 2,
	"Aesma": 2,
	"Eratemu": 4,
	"Beng": 2,
	"Soul Smasher": 2,
	"Scorch": 2,
	"Evil Fury": 3,
}

const BLOOD_OFFERING_BAIT_EXEMPT_BATTLECRIES: Array[String] = [
	"Heros", "Befana", "Vodnik", "Sappo Feruso", "Tawiskala"
]


func evaluate_belief_crystal(match_host: Node, bot_player: Player) -> Dictionary:
	if bot_player.current_ap >= match_host.OVERALL_MAX_AP:
		return {}
	var crystal_card: BaseCard = null
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		var key: String = hand_card.get_database_key()
		if key == "Belief Crystal" or key == "BeliefCrystal":
			crystal_card = hand_card
			break
	if crystal_card == null:
		return {}
	if match_host.action_validator.validate_cast_spell(bot_player, crystal_card) != GameConstantsScript.PlacementReply.SUCCESS:
		return {}

	var spend_reason: String = ""
	# 1. Hand overflow guard
	if bot_player.hand_cards.size() >= 9:
		spend_reason = "hand overflow"
	# 2. Immediate lethal unlock
	elif not bool(current_lethal_plan.get("is_lethal", false)) and can_crystal_unlock_lethal(match_host, bot_player, crystal_card):
		spend_reason = "lethal unlock"
	# 3. Emergency survival unlock
	elif is_crystal_emergency_unlock(match_host, bot_player, crystal_card):
		spend_reason = "emergency survival"
	# 4. Curated high-value power spike (never burned on filler or when a strong on-curve play exists for A-tier!)
	else:
		var spike_card_key: String = find_high_value_crystal_spike(match_host, bot_player, crystal_card)
		if not spike_card_key.is_empty():
			spend_reason = "spike into %s" % spike_card_key

	if spend_reason.is_empty():
		return {}

	return {
		"type": "cast_spell",
		"card_name": crystal_card.name,
		"card_key": crystal_card.get_database_key(),
		"target_card_names": [],
		"score": 120.0,
		"reason": "Ramp +1 AP with Belief Crystal (%s)" % spend_reason,
	}


func has_strong_on_curve_play(match_host: Node, bot_player: Player) -> bool:
	var bot_player_id: int = bot_player.player_id
	var cur_ap: int = bot_player.current_ap
	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.is_emperor_card:
			continue
		var key: String = hand_card.get_database_key()
		if key == "Belief Crystal" or key == "BeliefCrystal":
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		var matches_curve: bool = (eff_cost == cur_ap) or (cur_ap >= 5 and eff_cost == cur_ap - 1)
		if not matches_curve:
			continue
		if hand_card.card_type_enum == GameConstantsScript.CardType.HERO:
			if key in ["Camazotz", "Aesma", "Belial", "Vodnik", "Sappo Feruso", "Befana", "Tawiskala"]:
				var bc_check := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, hand_card)
				if bool(bc_check.get("hold_face_up", false)):
					continue
			if key in ["Aghora", "Andhaka"] and count_injured_allied_heroes(match_host, bot_player_id) == 0:
				continue
			return true
		elif hand_card.card_type_enum == GameConstantsScript.CardType.ARTIFACT:
			if not get_board_units(match_host, bot_player_id).is_empty():
				return true
		elif BotCardTaggerScript.is_high_threat_engine(key) or key in CRYSTAL_S_TIER_SWINGS or key in CRYSTAL_R1_ENGINE_CARDS or key in ["Gospel", "Smelting Oven", "Vicious Wish"]:
			return true
	return false


func count_uncursed_face_up_heroes(match_host: Node, owner_id: int) -> int:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var count: int = 0
	for unit in get_board_units(match_host, owner_id):
		if not unit.is_face_down and unit.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(unit):
			count += 1
	return count


func can_crystal_unlock_lethal(match_host: Node, bot_player: Player, crystal_card: BaseCard) -> bool:
	var bot_player_id: int = bot_player.player_id
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	if not is_instance_valid(enemy_emperor) or is_emperor_protected_from_lethal(match_host, enemy_id):
		return false

	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_units := get_board_units(match_host, bot_player_id)
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var emp_shielded: bool = status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD)

	# Compute ready damage already able to reach enemy Emperor this turn
	var hit_damages: Array[int] = []
	var emp_can_reach: bool = false
	for attacker in my_units:
		if not has_unit_attack_threat(match_host, attacker) or not status_sys.can_unit_attack(attacker):
			continue
		var reaches: bool = match_host.action_validator.validate_attack(bot_player, attacker, enemy_emperor) or (can_unit_attack_target_after_move(match_host, bot_player_id, attacker, enemy_emperor) != &"")
		if reaches:
			hit_damages.append(get_effective_attack_damage(match_host, attacker))
			if attacker.is_emperor_card:
				emp_can_reach = true
	if not emp_can_reach and is_instance_valid(my_emperor):
		var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, get_board_units(match_host, enemy_id), 4)
		emp_can_reach = bool(emp_reach.get("hits_emperor", false))

	hit_damages.sort()
	var base_damage: int = 0
	for idx in range(hit_damages.size()):
		if emp_shielded and idx == 0:
			continue
		base_damage += hit_damages[idx]

	var unlocked_ap: int = bot_player.current_ap + 1
	for other_card in bot_player.hand_cards:
		if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
			continue
		var other_key: String = other_card.get_database_key()
		if not CRYSTAL_LETHAL_UNLOCK_CARDS.has(other_key):
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
		if eff_cost != unlocked_ap:
			continue
		var extra_dmg: int = int(CRYSTAL_LETHAL_UNLOCK_CARDS[other_key])
		if other_key in ["Heart Devourer", "Kaumodaki", "Sinhika"]:
			if not emp_can_reach or not is_instance_valid(my_emperor) or not status_sys.can_unit_attack(my_emperor):
				continue
		elif other_key == "Insane Contract":
			if hit_damages.is_empty():
				continue
		elif other_key in ["Aesma", "Eratemu", "Beng"]:
			var has_open_adj: bool = false
			if is_instance_valid(enemy_emperor.card_is_in_slot):
				for slot_node in get_all_board_slots(match_host):
					if not slot_node.is_occupied and calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) == 1:
						has_open_adj = true
						break
			if not has_open_adj:
				continue
		elif other_key == "Soul Smasher":
			if status_sys.has_negative_status(enemy_emperor):
				extra_dmg = 4
		if emp_shielded and hit_damages.is_empty():
			continue # Single unlocked hit would only pop Sacred Shield
		if base_damage + extra_dmg >= enemy_emperor.current_health:
			return true
	return false


func is_crystal_emergency_unlock(match_host: Node, bot_player: Player, crystal_card: BaseCard) -> bool:
	var bot_player_id: int = bot_player.player_id
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emperor):
		return false
	var enemy_units := get_board_units(match_host, enemy_id)
	var enemy_board_atk: int = 0
	for enemy in enemy_units:
		if not enemy.is_face_down:
			enemy_board_atk += maxi(0, enemy.current_attack)
	var in_danger: bool = my_emperor.current_health <= 11 or enemy_board_atk >= my_emperor.current_health - 2
	if not in_danger:
		return false

	var unlocked_ap: int = bot_player.current_ap + 1
	for other_card in bot_player.hand_cards:
		if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
		if eff_cost != unlocked_ap:
			continue
		var key: String = other_card.get_database_key()
		if other_card.card_data != null and other_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.TAUNT):
			return true
		if key in ["Sion", "Pious Prayer", "Dice", "Ereshkigal", "Puadotaci", "Hariti"]:
			return true
		if key == "Blood Offering" and count_uncursed_face_up_heroes(match_host, enemy_id) >= 1:
			return true
		if key in ["Heros", "Befana", "Soul Freeze", "Mutating Poison", "Kuvalayapida", "Sappo Feruso", "Vodnik"] and not enemy_units.is_empty():
			return true
	return false


func find_high_value_crystal_spike(match_host: Node, bot_player: Player, crystal_card: BaseCard) -> String:
	var bot_player_id: int = bot_player.player_id
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var unlocked_ap: int = bot_player.current_ap + 1
	var is_round_one: bool = bot_player.current_ap <= 1
	var has_on_curve: bool = has_strong_on_curve_play(match_host, bot_player)
	var enemy_units := get_board_units(match_host, enemy_id)
	var my_units := get_board_units(match_host, bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system

	if is_round_one:
		if has_on_curve:
			return ""
		for other_card in bot_player.hand_cards:
			if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
				continue
			var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
			if eff_cost != unlocked_ap:
				continue
			var key: String = other_card.get_database_key()
			# R1 Belief Crystal discipline: in Control/Value matchups, do not burn Belief Crystal on Turn 1
			# merely to park a passive non-Charge unit in a back corner!
			if is_aggro_archetype() and key in CRYSTAL_R1_ENGINE_CARDS:
				return key
			if is_aggro_archetype() and key in ["Aesma", "Puppeteer: Happy", "Beng", "Karuhaimu", "Irad", "Jall"]:
				return key
			if key == "Aesma":
				for enemy in enemy_units:
					if enemy.is_face_down:
						return key
			if is_aggro_archetype() and key in ["Irad", "Vajra"]:
				if key == "Vajra" and not my_units.is_empty():
					return key
				if key == "Irad" and not enemy_units.is_empty():
					return key
		return ""

	# Round 2+ (current_ap >= 2): check S-tier swings first (allowed even on-curve), then A-tier only when off-curve.
	var a_tier_match: String = ""
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var is_lp_mirror: bool = is_instance_valid(my_emperor) and my_emperor.get_database_key() == "Emperor of Lost Paradise"
	var enemy_has_curse_benefit: bool = false
	for enemy in enemy_units:
		if not enemy.is_face_down and BotCardTaggerScript.is_curse_benefit_unit(enemy.get_database_key()):
			enemy_has_curse_benefit = true
			break

	for other_card in bot_player.hand_cards:
		if other_card == crystal_card or not is_instance_valid(other_card) or other_card.is_emperor_card:
			continue
		var eff_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, other_card.card_data, other_card.current_cost)
		if eff_cost != unlocked_ap:
			continue
		var key: String = other_card.get_database_key()

		# S-tier swings
		if key in CRYSTAL_S_TIER_SWINGS:
			if key == "Blood Offering":
				var enemy_unc: int = count_uncursed_face_up_heroes(match_host, enemy_id)
				var ally_unc: int = count_uncursed_face_up_heroes(match_host, bot_player_id)
				if enemy_unc >= 2 and enemy_unc > ally_unc:
					return key
				continue
			if key == "Kuvalayapida":
				var has_fu_enemy: bool = false
				for enemy in enemy_units:
					if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO:
						has_fu_enemy = true
						break
				if has_fu_enemy:
					return key
				continue
			if key == "Leviathan" and is_lp_mirror and enemy_has_curse_benefit:
				continue
			if key == "Prickly Robe":
				if deck_archetype == "otk_combo" or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya"):
					return key
				continue
			if key == "Nintu":
				# Never burn Belief Crystal on T3 just to unlock/Set a full-HP Nintu right before opponent's T4 Befana!
				if is_instance_valid(my_emperor) and (my_emperor.max_health - my_emperor.current_health) >= 3:
					return key
				continue
			if key == "Heros":
				var top_cost: int = -1
				var top_is_enemy: bool = false
				var top_val: float = 0.0
				for u in my_units:
					if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and u.base_cost > top_cost:
						top_cost = u.base_cost
						top_is_enemy = false
						top_val = evaluate_unit_value(match_host, u)
				for u in enemy_units:
					if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and u.base_cost >= top_cost:
						top_cost = u.base_cost
						top_is_enemy = true
						top_val = evaluate_unit_value(match_host, u)
				if top_is_enemy and top_val >= 11.0:
					return key
				continue
			return key

		# A-tier power spikes (only when we have NO strong on-curve play!)
		if not has_on_curve and a_tier_match.is_empty() and key in CRYSTAL_A_TIER_SPIKES:
			if key == "Daitya":
				var has_robe: bool = is_instance_valid(my_emperor) and str(match_host.effect_manager.get_artifact_sync_snapshot(my_emperor).get("artifact_name", "")) == "Prickly Robe"
				if has_robe or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_board_unit_by_id(match_host, bot_player_id, "Kubera"):
					a_tier_match = key
				continue
			if key == "Heart Devourer":
				if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
					a_tier_match = key
				continue
			if key in ["Eratemu", "Jade Sphere"]:
				if is_aggro_archetype():
					a_tier_match = key
				continue
			if key == "Vicious Wish":
				if bot_player.hand_cards.size() <= 6:
					a_tier_match = key
				continue
			if key == "Tawiskala":
				for u in my_units + enemy_units:
					if not u.is_face_down and u.card_type_enum == GameConstantsScript.CardType.HERO and evaluate_unit_value(match_host, u) >= 9.0:
						a_tier_match = key
						break
				continue
			if key in ["Mutating Poison", "Vodnik", "Sappo Feruso", "Befana"]:
				for enemy in enemy_units:
					if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO and evaluate_unit_value(match_host, enemy) >= 8.5:
						a_tier_match = key
						break
				continue
			a_tier_match = key

	return a_tier_match


# ---------------------------------------------------------------------------
# CATEGORY 2: COMBAT ATTACKS
# ---------------------------------------------------------------------------

func collect_attack_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_player_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemy_emperor := get_emperor_on_board(match_host, enemy_player_id)
	var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_player_id)

	# Precompute how many of our attackers can reach each shielded enemy (for shield-pop ordering)
	var attackers_reaching_defender: Dictionary = {}
	for attacker in my_units:
		if not has_unit_attack_threat(match_host, attacker) or not status_sys.can_unit_attack(attacker):
			continue
		for defender in enemy_units:
			if match_host.action_validator.validate_attack(bot_player, attacker, defender):
				var list: Array = attackers_reaching_defender.get(defender.name, [])
				list.append(attacker)
				attackers_reaching_defender[defender.name] = list

	# Check combined direct attack lethal on Enemy Emperor
	var total_emperor_damage: int = 0
	if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
		var emp_shielded: bool = status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD)
		var emp_attackers: Array = attackers_reaching_defender.get(enemy_emperor.name, [])
		var atk_values: Array[int] = []
		for emp_attacker in emp_attackers:
			var a_dmg: int = get_effective_attack_damage(match_host, emp_attacker as BaseCard)
			if a_dmg > 0:
				atk_values.append(a_dmg)
		atk_values.sort()
		for idx in range(atk_values.size()):
			if emp_shielded and idx == 0:
				continue # Smallest attacker pops Sacred Shield
			total_emperor_damage += atk_values[idx]
	var has_board_lethal: bool = (is_instance_valid(enemy_emperor) and not enemy_emp_protected and total_emperor_damage >= enemy_emperor.current_health) or bool(current_lethal_plan.get("is_lethal", false))

	var ready_ally_hero_count: int = 0
	for ally_cnt in my_units:
		if not ally_cnt.is_emperor_card and not ally_cnt.is_face_down and ally_cnt.card_type_enum == GameConstantsScript.CardType.HERO:
			if has_unit_attack_threat(match_host, ally_cnt) and status_sys.can_unit_attack(ally_cnt):
				ready_ally_hero_count += 1

	for attacker in my_units:
		if not has_unit_attack_threat(match_host, attacker) or not status_sys.can_unit_attack(attacker):
			continue
		var is_aura_buffer_defer: bool = (attacker.get_database_key() == "Camazotz" and ready_ally_hero_count >= 2)
		for defender in enemy_units:
			if not match_host.action_validator.validate_attack(bot_player, attacker, defender):
				continue

			var score := score_attack_pair(
				match_host,
				attacker,
				defender,
				attackers_reaching_defender.get(defender.name, []),
				has_board_lethal,
				enemy_emp_protected
			)
			if is_aura_buffer_defer and score < 500.0:
				score -= 12.0 # Attack last with board-aura buffers (Camazotz) after buffed allies attack!
			if score > 0.25:
				var final_attack_score: float = score
				if not attacker.is_emperor_card and score >= 10.0 and score < 500.0:
					final_attack_score += 19.0 # Complete high-value board attacks (including after Move -> Attack) before generic unit drops
				candidates.append({
					"type": "attack",
					"attacker_name": attacker.name,
					"defender_name": defender.name,
					"score": final_attack_score,
					"reason": "Attack %s with %s" % [defender.card_name, attacker.card_name],
				})


func score_attack_pair(
	match_host: Node,
	attacker: BaseCard,
	defender: BaseCard,
	all_attackers_on_defender: Array,
	has_board_lethal: bool,
	enemy_emp_protected: bool
) -> float:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var known_def_id: String = get_public_known_unit_id(defender, attacker.get_owner_player_id())
	var def_id: String = defender.get_database_key() if not defender.is_face_down else ""
	var atk_damage: int = get_effective_attack_damage(match_host, attacker)
	var ignores_shield: bool = status_sys.has_status(attacker, GameConstantsScript.StatusType.IGNORE_SACRED_SHIELD)
	var def_has_shield: bool = (not defender.is_face_down) and status_sys.has_status(defender, GameConstantsScript.StatusType.SACRED_SHIELD) and not ignores_shield
	var attacker_has_shield: bool = status_sys.has_status(attacker, GameConstantsScript.StatusType.SACRED_SHIELD)
	var attacker_artifact: String = get_unit_artifact_name(match_host, attacker)

	# Hard hazard check: NEVER attack a damage-immune or HIGH_ATK_COMBAT_ONLY / Shiva target with insufficient ATK!
	if is_immune_to_damage(match_host, defender, attacker, true):
		return -80.0

	# Lethal override on Enemy Emperor!
	if defender.is_emperor_card and has_board_lethal and not enemy_emp_protected:
		var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", [])
		if attacker.is_emperor_card and not pending_emp_buffs.is_empty():
			# Wait to attack with our Emperor until Heart Devourer / Sinhika / weapon buff is played!
			return 1850.0
		if def_has_shield:
			# Send the smallest attacker first to pop the Emperor's shield
			var smallest_atk: int = 999
			for a in all_attackers_on_defender:
				smallest_atk = mini(smallest_atk, get_effective_attack_damage(match_host, a as BaseCard))
			if bool(current_lethal_plan.get("pop_shield_with_erge", false)):
				return 1900.0
			return 2250.0 if atk_damage == smallest_atk else 1400.0
		return 2050.0 + float(atk_damage) * 10.0

	# Check retaliation damage (never peek at hidden stats of unknown face-down Set cards!)
	var can_retaliate: bool = status_sys.can_unit_retaliate(attacker, defender)
	var expected_retaliation: int = 0
	if can_retaliate:
		if not defender.is_face_down:
			expected_retaliation = defender.current_attack
		elif not known_def_id.is_empty():
			expected_retaliation = defender.base_attack
		else:
			expected_retaliation = 2
	if attacker_has_shield:
		expected_retaliation = 0
	# Kala triggers on_attacked BEFORE combat damage and deals its current HP to the attacker!
	# If attacker dies to Kala's on_attacked, attacker deals ZERO damage to Kala!
	var effective_damage: int = 0 if def_has_shield else atk_damage
	if def_id == "Kala" and not defender.is_face_down:
		expected_retaliation = 0 if attacker_has_shield else maxi(0, defender.current_health)
		if expected_retaliation >= attacker.current_health:
			return -500.0 if attacker.is_emperor_card else -45.0

	var estimated_def_hp: int = defender.current_health if not defender.is_face_down else (defender.base_health if not known_def_id.is_empty() else 4)
	var defender_dies: bool = (not def_has_shield) and effective_damage >= estimated_def_hp
	var attacker_dies: bool = expected_retaliation >= attacker.current_health

	# Never suicide our own Emperor!
	if attacker.is_emperor_card and attacker_dies:
		return -500.0
	# Be very cautious attacking with our Emperor if taking heavy retaliation (never applies to 0-retaliation Enemy Emperor!)
	if attacker.is_emperor_card and expected_retaliation >= 4 and not defender.is_emperor_card:
		return -25.0
	if attacker.is_emperor_card and expected_retaliation > 0 and not defender.is_emperor_card and (attacker.current_health - expected_retaliation) <= 4:
		return -40.0

	var score: float = 0.0
	var defender_value: float = evaluate_unit_value(match_host, defender)
	var attacker_value: float = evaluate_unit_value(match_host, attacker)
	var is_aggro: bool = is_aggro_archetype()

	if def_has_shield:
		# Popping Sacred Shield is great — strongly prefer popping with our weakest attacker!
		score += 8.0 + defender_value * 0.35
		if all_attackers_on_defender.size() >= 2:
			var smallest_atk: int = 999
			for a in all_attackers_on_defender:
				smallest_atk = mini(smallest_atk, get_effective_attack_damage(match_host, a as BaseCard))
			if atk_damage == smallest_atk:
				score += 18.0
			else:
				score -= 10.0
	else:
		if defender.is_emperor_card:
			if enemy_emp_protected:
				# Indrajit/Preta on board — hitting Emperor is much lower priority than removing them!
				score += float(effective_damage) * 0.6 - 8.0
			else:
				var face_w: float = get_policy_weight("emperor_face_weight", 6.5 if is_aggro else 3.8)
				var low_hp_thr: int = int(round(get_policy_weight("emperor_low_hp_threshold", 14.0 if is_aggro else 8.0)))
				var low_hp_bonus: float = get_policy_weight("emperor_low_hp_bonus", 14.0 if is_aggro else 12.0)
				score += float(effective_damage) * face_w + (10.0 if is_aggro else 0.0)
				if attacker.get_database_key() == "Lilith":
					score += 9.0
				if defender.current_health <= low_hp_thr:
					score += low_hp_bonus
				score += compute_two_turn_pressure_bonus(match_host, attacker.get_owner_player_id(), defender)
				# Gentle late-game closing ramp (Round 16+) so endgame stalemates still convert without abandoning mid-game board control
				if match_host.game_round >= 16 and not bool(current_enemy_threat_info.get("is_in_danger", false)):
					var round_ramp: float = minf(14.0, float(match_host.game_round - 15) * 1.5)
					score += round_ramp
				if defender_dies:
					score += 2000.0
		else:
			var is_priority_blocker: bool = status_sys.has_status(defender, GameConstantsScript.StatusType.TAUNT) or BotCardTaggerScript.is_high_threat_engine(def_id) or BotCardTaggerScript.is_loop_or_lock_engine(def_id) or known_def_id in ["Ereshkigal", "Vodnik", "Erzulie Dantor", "Dera Buranka"]
			# Don't suicide 1 ATK non-Alaksmi units into healthy Taunt walls for zero value!
			if status_sys.has_status(defender, GameConstantsScript.StatusType.TAUNT) and atk_damage <= 1 and attacker.get_database_key() != "Alaksmi" and defender.current_health > 1 and not has_board_lethal:
				return -20.0
			if is_aggro and not is_priority_blocker and not enemy_emp_protected:
				score -= 4.0
			if defender_dies:
				if is_aggro and not is_priority_blocker and attacker_dies:
					score += 11.0 + defender_value * 1.15 - get_policy_weight("mutual_trade_penalty", 1.0)
				else:
					score += 14.0 + defender_value * 1.45
					if attacker_dies and not is_priority_blocker and defender_value < attacker_value * 0.9:
						score -= get_policy_weight("mutual_trade_penalty", 2.0)
			else:
				score += float(effective_damage) * 1.7 + defender_value * 0.25
				var remaining_def_hp: int = estimated_def_hp - effective_damage
				if remaining_def_hp == 1 and defender.base_cost >= 3 and not is_priority_blocker and not defender.is_face_down:
					score -= get_policy_weight("survive_ping_penalty", 3.0)
			if defender.is_face_down:
				if known_def_id == "Ereshkigal":
					# Combat-reveal flips Ereshkigal face-up WITHOUT triggering her Battlecry, breaking the Vodnik loop!
					score += 36.0
				elif known_def_id in ["Vodnik", "Erzulie Dantor", "Dera Buranka"]:
					score += 18.0
				elif not known_def_id.is_empty() and BotCardTaggerScript.is_high_threat_engine(known_def_id):
					score += 10.0
				var high_set_atk: Dictionary = evaluate_isolated_high_cost_set_threat_live(match_host, attacker.get_owner_player_id(), defender)
				if bool(high_set_atk.get("is_threat", false)):
					score += 14.0 + (10.0 if attacker.get_database_key() == "Aesma" else 0.0)
					if bool(high_set_atk.get("grounded_blocker_nearby", false)):
						score += 8.0
			elif def_id == "Ereshkigal":
				score += 14.0

	# Defensive danger override: if opponent threatens lethal on our Emperor next turn, prioritize clearing threatening attackers!
	if bool(current_enemy_threat_info.get("is_in_danger", false)) and not defender.is_emperor_card:
		var threat_units: Dictionary = current_enemy_threat_info.get("threatening_units", {})
		if threat_units.has(str(defender.name)) and defender_dies:
			score += 32.0 + float(int(threat_units[str(defender.name)])) * 3.5

	# Pani triggers on_attacked BEFORE combat damage: self-destructs and AoEs all our non-Emperor face-up units for Pani's remaining HP!
	if def_id == "Pani" and not defender.is_face_down:
		var pani_blast: int = maxi(0, defender.current_health)
		var pani_loss: float = 0.0
		var heroes_wiped: int = 0
		for u in get_board_units(match_host, attacker.get_owner_player_id()):
			if not u.is_emperor_card and not u.is_face_down:
				if status_sys.has_status(u, GameConstantsScript.StatusType.SACRED_SHIELD):
					pani_loss += 3.5
				elif pani_blast >= u.current_health:
					heroes_wiped += 1
					pani_loss += evaluate_unit_value(match_host, u) * 1.4
				else:
					pani_loss += float(pani_blast) * 1.4
		if heroes_wiped >= 2:
			return -120.0 - pani_loss
		score -= pani_loss

	# Retaliation & survival cost
	var retal_w: float = get_policy_weight("retaliation_cost_weight", 1.15)
	if attacker_dies:
		score -= attacker_value * 1.25
		# Good trade if we kill a more valuable threat or finish an engine!
		if defender_dies and defender_value >= attacker_value * 0.9:
			score += 6.0
	else:
		score -= float(expected_retaliation) * retal_w
		if defender_dies:
			# Free kill (clean value trade)!
			score += get_policy_weight("clean_kill_bonus", 10.0)

	# Kaumodaki cleave bonus against enemies adjacent to defender!
	if attacker_artifact == "Kaumodaki" and is_instance_valid(defender.card_is_in_slot):
		var adj_enemies := 0
		for adj_slot in match_host.card_manager.placement.get_adjacent_slots(defender.card_is_in_slot):
			if adj_slot.is_occupied and is_instance_valid(adj_slot.card_in_slot):
				var adj_unit := adj_slot.card_in_slot as BaseCard
				if adj_unit != defender and adj_unit.get_owner_player_id() == defender.get_owner_player_id() and not adj_unit.is_face_down:
					adj_enemies += 1
					if adj_unit.is_emperor_card and not enemy_emp_protected:
						if atk_damage >= adj_unit.current_health and not status_sys.has_status(adj_unit, GameConstantsScript.StatusType.SACRED_SHIELD):
							score += 2000.0
						else:
							score += 18.0
					else:
						score += 6.5
		if adj_enemies > 0:
			score += float(adj_enemies) * 2.5

	# Prickly Robe Emperor retaliation burn bonus when taking non-lethal damage on our own turn!
	if attacker.is_emperor_card and attacker_artifact == "Prickly Robe" and expected_retaliation > 0 and not attacker_dies and not enemy_emp_protected:
		score += 9.0

	# Alaksmi attack + Prickly Robe on allied Emperor deals 2 bonus burn damage to Enemy Emperor!
	if attacker.get_database_key() == "Alaksmi" and expected_retaliation > 0 and not enemy_emp_protected:
		var attacker_owner_id: int = attacker.get_owner_player_id()
		var atk_my_emp := get_emperor_on_board(match_host, attacker_owner_id)
		var atk_enemy_emp := get_emperor_on_board(match_host, 2 if attacker_owner_id == 1 else 1)
		if is_instance_valid(atk_my_emp) and get_unit_artifact_name(match_host, atk_my_emp) == "Prickly Robe" and atk_my_emp.current_health > 1 and is_instance_valid(atk_enemy_emp):
			if atk_enemy_emp.current_health <= 2 and not status_sys.has_status(atk_enemy_emp, GameConstantsScript.StatusType.SACRED_SHIELD):
				score += 2050.0
			else:
				score += get_policy_weight("alaksmi_self_ping_bonus", 6.0)

	# Don't wake up a Sleeping high-ATK enemy unless we can kill it!
	if not defender.is_face_down and status_sys.has_status(defender, GameConstantsScript.StatusType.SLUMBER) and not defender_dies:
		score -= 14.0

	# Disrupt enemy face-down Set cards via COMBAT_REVEAL (cancels On-Faceup/Battlecry!)
	if defender.is_face_down and not attacker.is_emperor_card:
		if attacker.get_database_key() == "Aesma":
			score += 14.0
		elif not attacker_dies:
			score += get_policy_weight("disrupt_set_card_bonus", 4.5)

	return score


# ---------------------------------------------------------------------------
# CATEGORY 3: SPELLS
# ---------------------------------------------------------------------------

func collect_spell_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var seen_keys: Dictionary = {}

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.card_type_enum != GameConstantsScript.CardType.SPELL:
			continue
		var card_id: String = hand_card.get_database_key()
		if card_id == "Belief Crystal" or card_id == "BeliefCrystal":
			continue # Managed solely by evaluate_belief_crystal()
		if seen_keys.has(card_id):
			continue
		if match_host.action_validator.validate_cast_spell(bot_player, hand_card) != GameConstantsScript.PlacementReply.SUCCESS:
			continue
		seen_keys[card_id] = true

		var eval_result := evaluate_spell_cast(match_host, bot_player_id, hand_card)
		var score: float = float(eval_result.get("score", -999.0))
		if score > 0.5:
			var spell_candidate: Dictionary = {
				"type": "cast_spell",
				"card_name": hand_card.name,
				"card_key": card_id,
				"target_card_names": eval_result.get("targets", []),
				"score": score,
				"reason": "Cast %s" % hand_card.card_name,
			}
			if eval_result.has("meta_enemy_kills"):
				spell_candidate["meta_enemy_kills"] = int(eval_result["meta_enemy_kills"])
			if eval_result.has("meta_ally_kills"):
				spell_candidate["meta_ally_kills"] = int(eval_result["meta_ally_kills"])
			candidates.append(spell_candidate)


func evaluate_spell_cast(match_host: Node, bot_player_id: int, spell_card: BaseCard) -> Dictionary:
	var card_id: String = spell_card.get_database_key()
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)

	var targeting_info: Dictionary = match_host.effect_manager.get_spell_targeting_info(spell_card.card_data, bot_player_id)
	var mode: String = str(targeting_info.get("mode", "none"))
	var valid_candidates: Array = targeting_info.get("candidates", [])
	if mode != "none" and valid_candidates.is_empty():
		return {"score": -999.0, "targets": []}

	match card_id:
		"Gospel":
			if bot_player.hand_cards.size() >= 9 or bot_player.deck_cards.is_empty():
				return {"score": -10.0, "targets": []}
			var hand_bonus: float = 16.0 if bot_player.hand_cards.size() <= 4 else 8.5
			return {"score": hand_bonus, "targets": []}

		"Asceticism":
			var injured_count := count_injured_allied_heroes(match_host, bot_player_id)
			if injured_count <= 0 or bot_player.hand_cards.size() >= 9 or bot_player.deck_cards.is_empty():
				return {"score": -10.0, "targets": []}
			var draw_score: float = float(injured_count) * 11.0 - (4.0 if injured_count == 1 else 0.0)
			return {"score": draw_score, "targets": []}

		"Smelting Oven":
			if bot_player.hand_cards.size() >= 9:
				return {"score": -10.0, "targets": []}
			var emp_art_oven: String = get_unit_artifact_name(match_host, my_emperor) if is_instance_valid(my_emperor) else ""
			var emp_armed_real: bool = not emp_art_oven.is_empty() and emp_art_oven != "Katar"
			var weapons_in_hand: int = 0
			for hc_oven in bot_player.hand_cards:
				if is_instance_valid(hc_oven) and hc_oven.card_type_enum == GameConstantsScript.CardType.ARTIFACT and hc_oven.get_database_key() != "Belief Crystal" and hc_oven.get_database_key() != "BeliefCrystal":
					weapons_in_hand += 1
			if emp_armed_real and weapons_in_hand >= 1 and bot_player.hand_cards.size() >= 4:
				return {"score": -10.0, "targets": []}
			var oven_score: float = 13.5 if bot_player.hand_cards.size() <= 5 else 7.0
			if emp_armed_real or weapons_in_hand >= 1:
				oven_score -= 6.0
			elif is_instance_valid(my_emperor) and my_emperor.current_attack <= 0:
				oven_score += 9.0
			return {"score": oven_score, "targets": []}

		"Cursed Mirror":
			if not is_instance_valid(my_emperor) or not is_instance_valid(my_emperor.card_is_in_slot):
				return {"score": -10.0, "targets": []}
			var empty_adj: int = 0
			for adj_slot in match_host.card_manager.placement.get_adjacent_slots(my_emperor.card_is_in_slot):
				if not adj_slot.is_occupied:
					empty_adj += 1
			if empty_adj == 0:
				return {"score": -10.0, "targets": []}
			var mirror_score: float = float(empty_adj) * 6.5
			if my_emperor.current_health <= 12 or enemy_units.size() >= 2:
				mirror_score += 7.0
			return {"score": mirror_score, "targets": []}

		"Curse", "Curse: Paralysis", "Curse: Slumber", "Curse: Grounded", "Curse: Blind":
			var next_curse: int = int(status_sys.peek_lp_queue(bot_player_id, 0))
			if card_id == "Curse: Paralysis": next_curse = GameConstantsScript.StatusType.PARALYZED
			elif card_id == "Curse: Slumber": next_curse = GameConstantsScript.StatusType.SLUMBER
			elif card_id == "Curse: Grounded": next_curse = GameConstantsScript.StatusType.GROUNDED
			elif card_id == "Curse: Blind": next_curse = GameConstantsScript.StatusType.BLINDNESS
			return pick_best_curse_target(match_host, bot_player_id, valid_candidates, next_curse, 0.0)

		"Evil Murmur":
			var score: float = 0.0
			for unit in enemy_units:
				if unit.is_face_down or unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				if BotCardTaggerScript.is_curse_benefit_unit(unit.get_database_key()):
					score -= 14.0
				elif not status_sys.has_status(unit, GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE) and not status_sys.has_status(unit, GameConstantsScript.StatusType.CURSE_IMMUNE):
					score += 7.5 if not status_sys.has_negative_status(unit) else 2.5
			for ally in my_units:
				if ally.is_face_down or ally.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				if BotCardTaggerScript.is_curse_benefit_unit(ally.get_database_key()):
					score += 9.5
				elif not status_sys.has_status(ally, GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE):
					score -= 5.0
			return {"score": score, "targets": []}

		"Soul Smasher":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var is_cursed: bool = status_sys.has_negative_status(unit)
				var dmg: int = 4 if is_cursed else 2
				var s := score_spell_damage_target(match_host, unit, dmg)
				if is_cursed:
					s += 7.0
				elif not (dmg >= unit.current_health):
					s -= 5.0 # Prefer holding Soul Smasher for a cursed target or a clean kill
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Soul Freeze":
			var net_value: float = 0.0
			for unit in enemy_units:
				if unit.is_face_down or unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				var dmg: int = 3 if status_sys.has_negative_status(unit) else 1
				net_value += score_spell_damage_target(match_host, unit, dmg) * 0.75
			for ally in my_units:
				if ally.is_face_down or ally.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				var dmg: int = 3 if status_sys.has_negative_status(ally) else 1
				if dmg >= ally.current_health and not status_sys.has_status(ally, GameConstantsScript.StatusType.SACRED_SHIELD):
					net_value -= evaluate_unit_value(match_host, ally) * 1.15
				else:
					net_value -= float(dmg) * 1.2
			return {"score": net_value - 2.0, "targets": []}

		"Sacrificial Heal":
			var sh_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
			if is_instance_valid(enemy_emperor) and valid_candidates.has(enemy_emperor) and not sh_emp_protected:
				if not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD) and enemy_emperor.current_health <= 5:
					return {"score": 2050.0, "targets": [enemy_emperor.name]}
			# Otherwise NEVER heal the enemy Emperor (+10 net +5 HP next turn)!
			# Only consider self-healing our own Emperor when safely above 5 HP and missing >= 5 HP.
			if is_instance_valid(my_emperor) and valid_candidates.has(my_emperor):
				var missing_sh: int = my_emperor.max_health - my_emperor.current_health
				if my_emperor.current_health >= 9 and missing_sh >= 5:
					return {"score": 6.0 + float(mini(5, missing_sh)) * 1.2, "targets": [my_emperor.name]}
			return {"score": -999.0, "targets": []}

		"Fair Trade":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			var heal_bonus: float = float(mini(3, my_emperor.max_health - my_emperor.current_health)) * 2.2 if is_instance_valid(my_emperor) else 0.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var s := score_spell_damage_target(match_host, unit, 3) + heal_bonus
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Forbidden Fruit":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			var ff_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Forbidden Fruit")
			var ff_in_danger: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
			var ff_threat_units: Dictionary = current_enemy_threat_info.get("threatening_units", {})
			var ff_is_aggro: bool = is_aggro_archetype()
			var ff_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
			var ff_enemy_emp: BaseCard = get_emperor_on_board(match_host, enemy_id)
			var ff_enemy_emp_slot: Node2D = ff_enemy_emp.card_is_in_slot if is_instance_valid(ff_enemy_emp) else null
			for cand in valid_candidates:
				var unit := cand as BaseCard
				var s: float = -10.0
				if unit.get_owner_player_id() == enemy_id:
					if ff_lethal and unit.is_emperor_card:
						s = 2000.0
					elif unit.is_emperor_card and not ff_emp_protected and not status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD):
						if unit.current_health <= 4:
							s = 2100.0
						elif ff_is_aggro and (unit.current_health <= 10 or (match_host.game_round >= 5 and unit.current_health <= 12)):
							# Closing lethal / 1-2 turn lethal range push.
							s = 30.0 + float(13 - unit.current_health) * 2.5
						elif ff_is_aggro:
							# Conservative burn discipline: hold Forbidden Fruit instead of firing early face burn at a healthy Emperor.
							s = 2.0
						else:
							s = score_spell_damage_target(match_host, unit, 4)
					elif ff_is_aggro and not unit.is_emperor_card:
						var target_id: String = unit.get_database_key()
						var kills_blocker: bool = (not status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD)) and 4 >= unit.current_health
						var stops_lethal: bool = ff_in_danger and ff_threat_units.has(str(unit.name)) and kills_blocker
						var blocks_emp_lane: bool = is_instance_valid(ff_enemy_emp_slot) and is_instance_valid(unit.card_is_in_slot) and calculate_grid_distance(unit.card_is_in_slot, ff_enemy_emp_slot) == 1
						var is_high_val_wall: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT) or target_id in ["Nintu", "Alaksmi", "Carvaka", "Kala", "Vetehinen", "Grendel"] or BotCardTaggerScript.is_high_threat_engine(target_id)
						s = score_spell_damage_target(match_host, unit, 4)
						if kills_blocker and (stops_lethal or is_high_val_wall or blocks_emp_lane):
							s += 14.0
					else:
						s = score_spell_damage_target(match_host, unit, 4)
				else:
					var missing_hp: int = unit.max_health - unit.current_health
					if missing_hp >= 4 or (unit.is_emperor_card and unit.current_health <= 12 and missing_hp >= 3):
						s = float(mini(4, missing_hp)) * (4.2 if unit.is_emperor_card else 2.4)
						if unit.is_emperor_card and unit.current_health <= 10:
							s += 14.0
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Degenerate":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.get_owner_player_id() != bot_player_id:
					continue
				var current_val := evaluate_unit_value(match_host, ally)
				# 6/6 Demon is worth ~16.5; transform weak/damaged allies into a 6/6 powerhouse!
				var upgrade_gain: float = 18.0 - current_val
				if upgrade_gain > 5.0 and upgrade_gain > best_score:
					best_score = upgrade_gain + 6.0
					best_target = ally
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Scorch", "Evil Fury":
			var is_empowered: bool = (card_id == "Evil Fury" and is_instance_valid(my_emperor) and my_emperor.current_health <= 10)
			var dmg: int = 3 if is_empowered else 1
			var net_value: float = 0.0
			for unit in enemy_units:
				if unit.is_face_down or unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				net_value += score_spell_damage_target(match_host, unit, dmg) * 0.72
			var newly_injured_allies: int = 0
			for ally in my_units:
				if ally.is_face_down or ally.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				if dmg >= ally.current_health and not status_sys.has_status(ally, GameConstantsScript.StatusType.SACRED_SHIELD):
					net_value -= evaluate_unit_value(match_host, ally) * 1.2
				else:
					if ally.current_health == ally.max_health:
						newly_injured_allies += 1
						var ally_id := ally.get_database_key()
						if ally_id in ["Alambusa", "Hariti", "Nivatakavaca"]:
							net_value += 5.0
					net_value -= float(dmg) * 0.65
			if newly_injured_allies > 0 and has_injured_payoff_in_hand(bot_player):
				net_value += float(newly_injured_allies) * 6.5 + 8.0
			return {"score": net_value - 1.5, "targets": []}

		"Moksha", "Grim Reaper", "Wrath of God", "Mutating Poison":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			var is_frog: bool = card_id == "Mutating Poison"
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var unit_val := evaluate_unit_value(match_host, unit)
				var s: float = unit_val * 1.55 + 6.0
				if is_frog:
					# Frog transform bypasses Sacred Shield AND denies Deathrattles / passive engines!
					if status_sys.has_status(unit, GameConstantsScript.StatusType.SACRED_SHIELD):
						s += 7.5
					if unit.get_database_key() in ["Elel", "Indrajit", "Kuvalayapida", "Puadotaci", "Preta", "Jarri", "Kubera", "Alaksmi", "Daitya", "Sion", "Nisroch", "Pani", "Blacksmith: Engel", "Inguma"]:
						s += 5.5
				if unit_val < 5.0:
					s -= 9.0 # Save hard removal for real threats
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Piety Test":
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var is_injured: bool = unit.current_health < unit.max_health
				var dmg: int = 5 if is_injured else 2
				var s := score_spell_damage_target(match_host, unit, dmg)
				if is_injured:
					s += 7.0
				elif dmg < unit.current_health:
					s -= 5.0
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Calamity":
			var missing_emp_hp: int = maxi(0, my_emperor.max_health - my_emperor.current_health) if is_instance_valid(my_emperor) else 0
			if missing_emp_hp <= 1:
				return {"score": -10.0, "targets": []}
			var best_target: BaseCard = null
			var best_score: float = -10.0
			for cand in valid_candidates:
				var unit := cand as BaseCard
				if unit.get_owner_player_id() == bot_player_id:
					continue
				var s := score_spell_damage_target(match_host, unit, missing_emp_hp)
				if s > best_score:
					best_score = s
					best_target = unit
			return {"score": best_score, "targets": [best_target.name] if best_target != null else []}

		"Iron Body":
			var non_taunt_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
					if not status_sys.has_status(ally, GameConstantsScript.StatusType.TAUNT):
						non_taunt_allies += 1
			if non_taunt_allies == 0:
				return {"score": -10.0, "targets": []}
			return {"score": float(non_taunt_allies) * 5.5 + (5.0 if enemy_units.size() >= 2 else 0.0), "targets": []}

		"Heart Devourer":
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				var hd_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("needs_emperor_buff_cards", []) as Array).has("Heart Devourer")
				if hd_lethal:
					return {"score": 2420.0, "targets": []}
				var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, enemy_units, 4)
				if bool(emp_reach["hits_emperor"]):
					var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)
					if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
						if (get_effective_attack_damage(match_host, my_emperor) + 4) >= enemy_emperor.current_health and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
							return {"score": 2400.0, "targets": []}
						return {"score": 56.0 if is_aggro_archetype() else 42.0, "targets": []}
				if bool(emp_reach["profitable_attack"]):
					return {"score": 44.0 if is_aggro_archetype() else 30.0, "targets": []}
			return {"score": -20.0, "targets": []}

		"Shadow Contract":
			var cursed_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and status_sys.has_negative_status(ally):
					cursed_allies += 1
			return {"score": float(cursed_allies) * 8.0 - 4.0, "targets": []}

		"Pipedream Reverb":
			var face_up_allied_heroes: int = 0
			var synergy_count: int = 0
			var has_asmodeus_or_satan: bool = false
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
					face_up_allied_heroes += 1
					var ally_key: String = ally.get_database_key()
					if BotCardTaggerScript.is_curse_benefit_unit(ally_key):
						synergy_count += 1
					elif ally_key in ["Asmodeus", "Satan"]:
						has_asmodeus_or_satan = true
			if face_up_allied_heroes <= 0:
				return {"score": -10.0, "targets": []}
			if synergy_count > 0:
				# Repeats once per allied face-up hero, multiplying Nisroch/Dumuzid/Ashmodai/Sion triggers!
				return {"score": float(synergy_count * face_up_allied_heroes) * 11.0 + 4.0, "targets": []}
			if has_asmodeus_or_satan and face_up_allied_heroes >= 2:
				return {"score": float(face_up_allied_heroes) * 6.5, "targets": []}
			return {"score": -10.0, "targets": []}

		"Blood Offering":
			var enemy_loss: float = 0.0
			var ally_loss: float = 0.0
			var enemy_uncursed_count: int = 0
			var ally_uncursed_count: int = 0
			var enemy_uncursed_atk: int = 0
			var has_high_threat_enemy_unit: bool = false
			for unit_item in enemy_units:
				if not unit_item.is_face_down and unit_item.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(unit_item):
					enemy_uncursed_count += 1
					var unit_val: float = evaluate_unit_value(match_host, unit_item)
					enemy_loss += unit_val
					enemy_uncursed_atk += maxi(0, unit_item.current_attack)
					var unit_key: String = unit_item.get_database_key()
					if BotCardTaggerScript.get_threat_bonus(unit_key) >= 5.5 or unit_item.current_attack >= 5 or unit_item.base_cost >= 6 or unit_val >= 13.5:
						has_high_threat_enemy_unit = true
			for unit_item in my_units:
				if not unit_item.is_face_down and unit_item.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(unit_item):
					ally_uncursed_count += 1
					ally_loss += evaluate_unit_value(match_host, unit_item)
			if enemy_uncursed_count <= 0:
				return {"score": -20.0, "targets": []}
			var my_emperor_hp: int = my_emperor.current_health if is_instance_valid(my_emperor) else 20
			var in_immediate_danger: bool = (my_emperor_hp <= 9 or enemy_uncursed_atk >= my_emperor_hp) or enemy_loss >= 15.5
			if enemy_uncursed_count == 1 and not in_immediate_danger:
				return {"score": -6.0, "targets": []}
			# Don't waste 7 AP Blood Offering on 2 low-threat units when healthy — hold it for a real board/threat sweep!
			if enemy_uncursed_count == 2 and my_emperor_hp >= 13 and not has_high_threat_enemy_unit and enemy_uncursed_atk <= 6 and enemy_loss < 20.0:
				return {"score": -5.0, "targets": []}
			if (enemy_uncursed_count - ally_uncursed_count) <= 0 and not in_immediate_danger and (enemy_loss - ally_loss) < 6.0:
				return {"score": -6.0, "targets": []}
			var sweep_score: float = (enemy_loss - ally_loss) * 1.25 - float(ally_uncursed_count) * 4.5 - 3.0
			if enemy_uncursed_count == 2:
				if has_high_threat_enemy_unit or my_emperor_hp <= 11 or enemy_uncursed_atk >= 8 or enemy_loss >= 22.0:
					sweep_score += 10.0 + (8.0 if ally_uncursed_count == 0 else 0.0)
				else:
					sweep_score += 2.0 + (3.0 if ally_uncursed_count == 0 else 0.0)
			elif enemy_uncursed_count >= 3:
				sweep_score += 22.0 + (10.0 if ally_uncursed_count == 0 else 0.0)
			return {
				"score": sweep_score,
				"targets": [],
				"meta_enemy_kills": enemy_uncursed_count,
				"meta_ally_kills": ally_uncursed_count,
			}

		"Pious Prayer":
			if not is_instance_valid(my_emperor) or my_emperor.current_health >= my_emperor.max_health - 2:
				return {"score": -10.0, "targets": []}
			var best_target: BaseCard = null
			var best_atk: int = 0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.current_attack > best_atk:
					best_atk = u.current_attack
					best_target = u
			if best_target == null or best_atk < 3:
				return {"score": -10.0, "targets": []}
			return {"score": float(mini(best_atk, my_emperor.max_health - my_emperor.current_health)) * 3.0, "targets": [best_target.name]}

		"Double-Edged Sword":
			var best_des_target: BaseCard = null
			var best_des_score: float = -10.0
			var has_big_spell_hand: bool = false
			for hc in bot_player.hand_cards:
				if hc != spell_card and hc.card_type_enum == GameConstantsScript.CardType.SPELL and hc.current_cost >= 4:
					has_big_spell_hand = true
					break
			for cand in valid_candidates:
				var u := cand as BaseCard
				if not is_instance_valid(u) or u.is_emperor_card or u.is_face_down or u.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				var s: float = -10.0
				if u.get_owner_player_id() == enemy_id:
					s = evaluate_unit_value(match_host, u) * 1.45 + 6.0 - float(mini(6, u.base_cost)) * 0.45
					if status_sys.has_status(u, GameConstantsScript.StatusType.TAUNT):
						s += 7.0
				elif has_big_spell_hand and u.base_cost >= 3:
					s = float(mini(6, u.base_cost)) * 2.2 - evaluate_unit_value(match_host, u) * 0.85
					if status_sys.has_negative_status(u):
						s += 5.0
				if s > best_des_score:
					best_des_score = s
					best_des_target = u
			if best_des_target == null:
				return {"score": -10.0, "targets": []}
			return {"score": best_des_score, "targets": [best_des_target.name]}

		"Hallucination":
			if bot_player.hand_cards.size() >= 9:
				return {"score": -10.0, "targets": []}
			var best_hal_target: BaseCard = null
			var best_hal_score: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if not is_instance_valid(u) or u.is_emperor_card or u.is_face_down or u.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				var s: float = clampf(float(u.base_cost) * 1.8 + 4.0, 5.0, 18.0)
				if BotCardTaggerScript.is_hallucination_priority_copy_target(u.get_database_key()):
					s += 8.0
				if s > best_hal_score:
					best_hal_score = s
					best_hal_target = u
			if best_hal_target == null:
				return {"score": -10.0, "targets": []}
			return {"score": best_hal_score, "targets": [best_hal_target.name]}

		"Vicious Wish":
			if bot_player.hand_cards.size() >= 9:
				return {"score": -10.0, "targets": []}
			if bot_player.hand_cards.size() == 8:
				return {"score": 9.0, "targets": []}
			var vw_space_live: int = mini(3, maxi(0, 10 - bot_player.hand_cards.size()))
			return {"score": 18.0 + float(vw_space_live) * 2.5, "targets": []}

		_:
			return evaluate_generic_tagged_spell(match_host, bot_player_id, spell_card, mode, valid_candidates)


func evaluate_generic_tagged_spell(
	match_host: Node,
	bot_player_id: int,
	spell_card: BaseCard,
	mode: String,
	valid_candidates: Array
) -> Dictionary:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system

	var card_id: String = spell_card.get_database_key()
	var profile: Dictionary = BotCardTaggerScript.get_profile(spell_card.card_data) if spell_card.card_data != null else BotCardTaggerScript.get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	var target_team: String = str(profile.get("target_team", "none"))
	var target_scope: String = str(profile.get("target_scope", "none"))
	var emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)

	# 1. Ally-targeted spells (e.g. 100 Evils, Spirit Liberation, future ally buff/heal spells)
	if mode != "none" and (target_team == "ally" or (not valid_candidates.is_empty() and (valid_candidates[0] as BaseCard).get_owner_player_id() == bot_player_id)):
		var is_atk_buff: bool = (tags & BotCardTaggerScript.TAG_BUFF_ATTACK) != 0
		var is_ap_ramp: bool = (tags & BotCardTaggerScript.TAG_AP_RAMP) != 0
		var is_temp_buff: bool = bool(profile.get("is_temporary_buff", false))
		var b_atk: int = int(profile.get("buff_attack", 0))
		var tok_cnt: int = 0
		if is_ap_ramp and is_atk_buff:
			for ally in my_units:
				if not ally.is_face_down and ally.get_database_key() == "Yo Kotsu":
					tok_cnt += 1
			if tok_cnt <= 0:
				return {"score": -10.0, "targets": []}
			b_atk = tok_cnt

		var best_ally: BaseCard = null
		var best_score: float = -10.0
		var pending_lethal_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
		var is_needed_for_lethal: bool = pending_lethal_buffs.has(card_id)
		for cand in valid_candidates:
			var ally := cand as BaseCard
			if not is_instance_valid(ally) or ally.get_owner_player_id() != bot_player_id:
				continue
			var s: float = -10.0
			if is_atk_buff:
				var can_atk: bool = status_sys.can_unit_attack(ally) and ally.can_perform_action(BaseCard.ActionType.ATTACK)
				if is_temp_buff and not can_atk:
					continue # Never waste temporary attack buff (e.g. Spirit Liberation) on an exhausted ally!
				var buffed_atk: int = get_effective_attack_damage(match_host, ally) + maxi(1, b_atk)
				var atk_mult: int = maxi(1, ally.attacks_remaining) if can_atk else 1
				# Check immediate or combined Emperor lethal with this buff (must cast BEFORE first swing!)
				if can_atk and is_instance_valid(enemy_emperor) and not emp_protected and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
					var reach_info := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, ally, enemy_units, maxi(1, b_atk))
					if bool(reach_info.get("hits_emperor", false)) and is_needed_for_lethal:
						return {"score": 2430.0 if atk_mult >= 2 else 2425.0, "targets": [ally.name]}
					if bool(reach_info.get("hits_emperor", false)) and (buffed_atk * atk_mult) >= enemy_emperor.current_health:
						return {"score": 2430.0 if atk_mult >= 2 else 2380.0, "targets": [ally.name]}
					if bool(reach_info.get("hits_emperor", false)):
						s = float(maxi(1, b_atk) * atk_mult) * 6.5 + (14.0 if atk_mult >= 2 else 8.0)
					elif bool(reach_info.get("profitable_attack", false)):
						s = float(maxi(1, b_atk) * atk_mult) * 5.0 + (10.0 if atk_mult >= 2 else 4.0)
					else:
						s = float(maxi(1, b_atk)) * (3.5 if not is_temp_buff else -2.0)
				else:
					s = float(maxi(1, b_atk)) * (3.0 if not is_temp_buff else 0.5)
				if is_ap_ramp:
					s += float(tok_cnt) * 4.5
			elif (tags & BotCardTaggerScript.TAG_HEAL) != 0:
				var missing: int = ally.max_health - ally.current_health
				var heal_amt: int = maxi(2, int(profile.get("heal_amount", 2)))
				if missing >= 2:
					s = float(mini(heal_amt, missing)) * (3.8 if ally.is_emperor_card else 2.2)
			else:
				s = evaluate_unit_value(match_host, ally) * 0.6 + 2.0
			if s > best_score:
				best_score = s
				best_ally = ally
		return {"score": best_score, "targets": [best_ally.name] if best_ally != null else []}

	# 2. Enemy-targeted spells (e.g. Naruto, Heavenly Pass, future damage/removal spells)
	if mode != "none":
		var is_hard_rem: bool = (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0
		var dmg_amt: int = int(profile.get("damage_amount", 0))
		if dmg_amt <= 0 and (tags & BotCardTaggerScript.TAG_DAMAGE_REMOVAL) != 0:
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
					dmg_amt += 1
			if dmg_amt <= 0:
				return {"score": -10.0, "targets": []}

		var best_enemy: BaseCard = null
		var best_score: float = -10.0
		for cand in valid_candidates:
			var unit := cand as BaseCard
			if not is_instance_valid(unit) or unit.get_owner_player_id() != enemy_id:
				continue
			var s: float = -10.0
			if is_hard_rem:
				if is_immune_to_destroy(match_host, unit):
					continue
				var u_val: float = evaluate_unit_value(match_host, unit)
				s = u_val * 1.5 + 5.0
				if u_val < 5.0:
					s -= 8.0
			elif (tags & BotCardTaggerScript.TAG_DAMAGE_REMOVAL) != 0:
				s = score_spell_damage_target(match_host, unit, dmg_amt)
				# Chain-on-kill bonus (e.g. Naruto surrounding recast)
				if (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0 and dmg_amt >= unit.current_health and is_instance_valid(unit.card_is_in_slot):
					for adj_e in enemy_units:
						if adj_e != unit and not adj_e.is_face_down and is_instance_valid(adj_e.card_is_in_slot):
							if calculate_grid_distance(unit.card_is_in_slot, adj_e.card_is_in_slot) <= 2:
								s += 8.5
								break
			else:
				s = evaluate_unit_value(match_host, unit) * 0.9
			if s > best_score:
				best_score = s
				best_enemy = unit
		return {"score": best_score, "targets": [best_enemy.name] if best_enemy != null else []}

	# 3. Untargeted spells (e.g. Monsters Blood, Ghost Curse, Summoned Wrath, Trinity of Souls, Murder Ritual)
	var ally_fu_heroes: Array[BaseCard] = []
	for ally in my_units:
		if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
			ally_fu_heroes.append(ally)
	var enemy_heroes: Array[BaseCard] = []
	for enemy in enemy_units:
		if not enemy.is_emperor_card and enemy.card_type_enum == GameConstantsScript.CardType.HERO:
			enemy_heroes.append(enemy)

	if bool(profile.get("is_ally_sacrifice", false)) and (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		# Murder Ritual: sacrifice all allied heroes to summon a (2n)/(2n) body
		if ally_fu_heroes.size() < 2:
			return {"score": -12.0, "targets": []}
		var sac_val: float = 0.0
		for a_hero in ally_fu_heroes:
			sac_val += evaluate_unit_value(match_host, a_hero)
		var summon_stat: int = ally_fu_heroes.size() * 2
		var summon_val: float = float(summon_stat) * 2.7
		var net_gain: float = summon_val - sac_val
		return {"score": net_gain + 4.0 if net_gain > 3.5 else -10.0, "targets": []}

	if (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		var empty_slots: int = 0
		for slot_node in get_all_board_slots(match_host):
			if not slot_node.is_occupied:
				empty_slots += 1
		if empty_slots <= 0:
			return {"score": -10.0, "targets": []}
		var summon_n: int = mini(empty_slots, maxi(1, int(profile.get("summon_count", 1))))
		return {"score": float(summon_n) * 5.2 + (4.0 if summon_n >= 3 else 0.0), "targets": []}

	if bool(profile.get("is_board_buff", false)):
		if ally_fu_heroes.size() < 2:
			return {"score": -6.0 if ally_fu_heroes.is_empty() else 1.5, "targets": []}
		var b_total: int = maxi(1, int(profile.get("buff_attack", 0)) + int(profile.get("buff_health", 0)))
		var ready_attackers: int = 0
		for a_hero in ally_fu_heroes:
			if status_sys.can_unit_attack(a_hero) and a_hero.can_perform_action(BaseCard.ActionType.ATTACK):
				ready_attackers += 1
		return {"score": float(ally_fu_heroes.size() * b_total) * 3.8 + float(ready_attackers) * 2.5, "targets": []}

	if bool(profile.get("is_board_transform_ally", false)):
		var upgradeable_tokens: int = 0
		for a_hero in ally_fu_heroes:
			if a_hero.get_database_key() == "Yo Kotsu" or a_hero.base_cost <= 1:
				if (a_hero.current_attack + a_hero.current_health) < 6:
					upgradeable_tokens += 1
		if upgradeable_tokens < 2:
			return {"score": -8.0, "targets": []}
		return {"score": float(upgradeable_tokens) * 6.8 + (4.0 if upgradeable_tokens >= 3 else 0.0), "targets": []}

	if bool(profile.get("is_grant_deathrattle", false)):
		if ally_fu_heroes.size() < 2:
			return {"score": -8.0 if ally_fu_heroes.is_empty() else 2.0, "targets": []}
		return {"score": float(ally_fu_heroes.size()) * 5.0, "targets": []}

	if (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0:
		var destroyable_enemies: Array[BaseCard] = []
		for e_hero in enemy_heroes:
			if not is_immune_to_destroy(match_host, e_hero):
				destroyable_enemies.append(e_hero)
		if destroyable_enemies.is_empty():
			return {"score": -12.0, "targets": []}
		var avg_val: float = 0.0
		for e_hero in destroyable_enemies:
			avg_val += evaluate_unit_value(match_host, e_hero)
		avg_val /= float(destroyable_enemies.size())
		return {"score": avg_val * 1.45 + (5.0 if destroyable_enemies.size() == 1 else 2.0), "targets": []}

	if (tags & BotCardTaggerScript.TAG_DRAW) != 0:
		if bot_player == null or bot_player.hand_cards.size() >= 9 or bot_player.deck_cards.is_empty():
			return {"score": -10.0, "targets": []}
		var draw_n: int = maxi(1, int(profile.get("draw_amount", 1)))
		return {"score": float(draw_n) * (7.5 if bot_player.hand_cards.size() <= 4 else 4.5), "targets": []}

	if (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0:
		if enemy_heroes.size() < 2:
			return {"score": -6.0, "targets": []}
		return {"score": float(enemy_heroes.size()) * 6.5, "targets": []}

	return {"score": 6.5 if not enemy_units.is_empty() else 1.5, "targets": []}


func score_spell_damage_target(match_host: Node, target: BaseCard, damage_amount: int) -> float:
	if not is_instance_valid(target) or target.current_health <= 0:
		return -10.0
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	if is_immune_to_damage(match_host, target, null, false):
		return -25.0
	var target_value: float = evaluate_unit_value(match_host, target)
	if status_sys.has_status(target, GameConstantsScript.StatusType.SACRED_SHIELD):
		return 5.0 + target_value * 0.25 if damage_amount <= 2 else 2.0
	if target.is_emperor_card:
		if is_emperor_protected_from_lethal(match_host, target.get_owner_player_id()):
			return float(damage_amount) * 0.8
		if damage_amount >= target.current_health:
			return 2100.0
		if is_aggro_archetype():
			return float(damage_amount) * 6.5 + (14.0 if target.current_health <= 14 else 6.0)
		return float(damage_amount) * 3.5 + (8.0 if target.current_health <= 8 else 0.0)
	if damage_amount >= target.current_health:
		var target_id: String = target.get_database_key()
		var in_danger_kill: bool = bool(current_enemy_threat_info.get("is_in_danger", false)) and (current_enemy_threat_info.get("threatening_units", {}) as Dictionary).has(str(target.name))
		var is_priority_kill: bool = in_danger_kill or status_sys.has_status(target, GameConstantsScript.StatusType.TAUNT) or BotCardTaggerScript.is_high_threat_engine(target_id)
		var kill_score: float = (10.0 + target_value * 1.05) if (is_aggro_archetype() and not is_priority_kill) else (13.0 + target_value * 1.45)
		if in_danger_kill:
			var threat_units: Dictionary = current_enemy_threat_info.get("threatening_units", {})
			kill_score += 32.0 + float(int(threat_units[str(target.name)])) * 3.5
		return kill_score
	return float(damage_amount) * 2.1 + target_value * 0.25


func pick_best_curse_target(match_host: Node, bot_player_id: int, valid_candidates: Array, curse_status: int, base_bonus: float) -> Dictionary:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var protect_blood_offering: bool = bot_player != null and bot_player.current_ap >= 7 and has_card_in_hand_by_id(bot_player, "Blood Offering") and count_uncursed_face_up_heroes(match_host, enemy_id) >= 2
	var best_target: BaseCard = null
	var best_score: float = -10.0
	var has_empty_slot: bool = false
	for slot_node in get_all_board_slots(match_host):
		if not slot_node.is_occupied:
			has_empty_slot = true
			break

	for cand in valid_candidates:
		var unit := cand as BaseCard
		if not is_instance_valid(unit) or unit.is_face_down:
			continue
		if status_sys.has_status(unit, GameConstantsScript.StatusType.NEGATIVE_EFFECT_IMMUNE) or status_sys.has_status(unit, GameConstantsScript.StatusType.CURSE_IMMUNE):
			continue
		var unit_id: String = unit.get_database_key()

		# Smart self-curse synergy! (Cursing own Satan pops a FREE 6/6 Demon, and cursing own hero shields it from Blood Offering!)
		if unit.get_owner_player_id() == bot_player_id:
			if unit_id == "Satan" and has_empty_slot:
				var satan_score := 38.0 + base_bonus
				if satan_score > best_score:
					best_score = satan_score
					best_target = unit
			elif unit_id == "Dumuzid":
				var d_score := 17.0 + base_bonus
				if d_score > best_score:
					best_score = d_score
					best_target = unit
			elif unit_id == "Sion":
				var my_emp := get_emperor_on_board(match_host, bot_player_id)
				if is_instance_valid(my_emp) and my_emp.current_health <= my_emp.max_health - 3:
					var s_score := 13.0 + base_bonus
					if s_score > best_score:
						best_score = s_score
						best_target = unit
			elif protect_blood_offering and unit.card_type_enum == GameConstantsScript.CardType.HERO and not status_sys.has_negative_status(unit):
				var shield_score := 9.0 + base_bonus
				if shield_score > best_score:
					best_score = shield_score
					best_target = unit
			continue

		# Enemy target: NEVER curse enemy Satan/Dumuzid/Ashmodai/Sion!
		if unit.get_owner_player_id() != enemy_id:
			continue
		if BotCardTaggerScript.is_curse_benefit_unit(unit_id):
			continue

		var score: float = base_bonus
		if unit.is_emperor_card:
			# Never waste 2 AP + Curse Queue on a 0-ATK LP Emperor with no artifact
			if unit.current_attack <= 0 and unit.equipped_artifact == null:
				continue
			# Score cursing an enemy Emperor by actual disruption rather than raw 20 HP stat weight
			if curse_status == GameConstantsScript.StatusType.PARALYZED or curse_status == GameConstantsScript.StatusType.SLUMBER:
				score += 11.0 + float(unit.current_attack) * 2.2
			elif curse_status == GameConstantsScript.StatusType.BLINDNESS:
				score += float(unit.current_attack) * 2.2 - (4.0 if unit.current_attack <= 0 else 0.0)
			else:
				score += 3.5
		else:
			var unit_val: float = evaluate_unit_value(match_host, unit)
			score += unit_val * 0.95
			if curse_status == GameConstantsScript.StatusType.PARALYZED or curse_status == GameConstantsScript.StatusType.SLUMBER:
				score += float(unit.current_attack) * 1.5
			elif curse_status == GameConstantsScript.StatusType.BLINDNESS:
				score += float(unit.current_attack) * 1.3
			elif curse_status == GameConstantsScript.StatusType.GROUNDED:
				score += float(unit.current_move_range) * 2.2
			if protect_blood_offering and unit_val >= 7.0:
				score -= 14.0
		if status_sys.has_status(unit, curse_status):
			score -= 12.0
		if not status_sys.has_negative_status(unit):
			score += 5.5

		if score > best_score:
			best_score = score
			best_target = unit

	return {"score": best_score, "targets": [best_target.name] if best_target != null else []}


func should_bait_for_blood_offering(match_host: Node, bot_player_id: int) -> bool:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bot_player == null or bot_player.max_ap < 6:
		return false
	if not has_card_in_hand_by_id(bot_player, "Blood Offering"):
		return false
	if count_uncursed_face_up_heroes(match_host, bot_player_id) > 1:
		return false
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_uncursed_count: int = count_uncursed_face_up_heroes(match_host, enemy_id)
	var my_uncursed_count: int = count_uncursed_face_up_heroes(match_host, bot_player_id)
	# Do not stall empty-handed if both boards are completely empty OR while getting rushed down by Aggro!
	var my_emp_bo := get_emperor_on_board(match_host, bot_player_id)
	if is_instance_valid(my_emp_bo) and my_emp_bo.current_health <= 14:
		return false
	if int(current_enemy_threat_info.get("incoming_damage", 0)) >= 5:
		return false
	if get_policy_weight("blood_offering_empty_board_override", 1.0) >= 0.5 and enemy_uncursed_count == 0 and my_uncursed_count == 0:
		return false
	# Once the enemy has committed 2+ uncursed heroes and Blood Offering is castable now, sweep instead of baiting!
	if bot_player.current_ap >= 7 and enemy_uncursed_count >= 2:
		return false
	var enemy_player: Player = match_host.get_player_by_id(enemy_id)
	var enemy_has_uncursed: bool = enemy_uncursed_count >= 1
	var enemy_has_hand: bool = enemy_player != null and enemy_player.hand_cards.size() >= 2
	return enemy_has_uncursed or enemy_has_hand


func has_injured_payoff_in_hand(bot_player: Player) -> bool:
	for card in bot_player.hand_cards:
		if is_instance_valid(card) and card.get_database_key() in ["Aghora", "Andhaka", "Raka", "Ahi", "Asceticism", "Moksha", "Piety Test"]:
			return true
	return false


func has_injured_enabler_affordable_in_hand(match_host: Node, bot_player_id: int, bot_player: Player, reserved_card_cost: int) -> bool:
	if bot_player == null:
		return false
	var my_units := get_board_units(match_host, bot_player_id)
	var has_safe_full_hp_ally: bool = false
	for ally in my_units:
		if not ally.is_emperor_card and not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
			if ally.current_health == ally.max_health and ally.current_health > 1:
				has_safe_full_hp_ally = true
				break
	if not has_safe_full_hp_ally:
		return false
	for card in bot_player.hand_cards:
		if not is_instance_valid(card) or card.is_emperor_card:
			continue
		var enabler_key: String = card.get_database_key()
		if enabler_key not in ["Ganesa", "Dasa", "Scorch"]:
			continue
		var enabler_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, card.card_data, card.current_cost)
		if enabler_cost + reserved_card_cost <= bot_player.current_ap:
			return true
	return false


func has_card_in_hand_by_id(bot_player: Player, target_card_id: String) -> bool:
	for card in bot_player.hand_cards:
		if is_instance_valid(card) and card.get_database_key() == target_card_id:
			return true
	return false


# ---------------------------------------------------------------------------
# CATEGORY 4: EMPEROR SKILL
# ---------------------------------------------------------------------------

func collect_emperor_skill_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	if bool(match_host.emperor_skill_used.get(bot_player_id, false)):
		return
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	if not is_instance_valid(my_emperor) or my_emperor.card_data == null:
		return
	if not my_emperor.card_data.has_active_emperor_skill():
		return
	if not match_host.effect_manager.status_system.can_use_emperor_skill(my_emperor):
		return
	if not my_emperor.can_perform_action(BaseCard.ActionType.ATTACK):
		return
	var skill_cost: int = my_emperor.card_data.get_emperor_skill_ap_cost()
	if bot_player.current_ap < skill_cost:
		return

	var targeting_info: Dictionary = match_host.effect_manager.get_emperor_skill_targeting_info(my_emperor, bot_player_id)
	var mode: String = str(targeting_info.get("mode", "none"))
	var valid_candidates: Array = targeting_info.get("candidates", [])
	var emp_profile: Dictionary = BotCardTaggerScript.get_profile(my_emperor.card_data)
	var skill_kind: String = str(emp_profile.get("emperor_skill_kind", "none"))

	if mode == "slot" or skill_kind == "summon_slot":
		if valid_candidates.is_empty():
			return
		var enemy_id_slot: int = 2 if bot_player_id == 1 else 1
		var enemy_emp_slot := get_emperor_on_board(match_host, enemy_id_slot)
		var my_units_slot := get_board_units(match_host, bot_player_id)
		var enemy_units_slot := get_board_units(match_host, enemy_id_slot)
		var best_slot: Variant = null
		var best_slot_score: float = -999.0
		for raw_slot in valid_candidates:
			if not is_instance_valid(raw_slot) or raw_slot.data == null:
				continue
			var slot_name_str: String = str(raw_slot.data.slot_name)
			var slot_score: float = 0.0
			# Prefer contesting enemy Emperor or pressuring enemy units while guarding our Emperor.
			if is_instance_valid(enemy_emp_slot) and is_instance_valid(enemy_emp_slot.card_is_in_slot):
				var dist_enemy_emp: int = calculate_grid_distance(raw_slot, enemy_emp_slot.card_is_in_slot)
				if dist_enemy_emp == 1:
					slot_score += 4.0
				elif dist_enemy_emp == 2:
					slot_score += 2.2
			if is_instance_valid(my_emperor.card_is_in_slot):
				var dist_my_emp: int = calculate_grid_distance(raw_slot, my_emperor.card_is_in_slot)
				if dist_my_emp == 1:
					slot_score += 1.6 if bool(current_enemy_threat_info.get("is_in_danger", false)) else 0.8
			# Center control & adjacency to enemy units
			var grid_pos: Vector2i = raw_slot.data.grid_position
			if grid_pos.x >= 1 and grid_pos.x <= 2 and grid_pos.y >= 1 and grid_pos.y <= 2:
				slot_score += 1.2
			for enemy_unit in enemy_units_slot:
				if is_instance_valid(enemy_unit.card_is_in_slot) and calculate_grid_distance(raw_slot, enemy_unit.card_is_in_slot) == 1:
					slot_score += 1.0
					break
			if reserved_attack_move_slots.has(raw_slot.data.slot_name) or reserved_attack_move_slots.has(slot_name_str):
				slot_score -= 10.0
			if slot_score > best_slot_score:
				best_slot_score = slot_score
				best_slot = raw_slot
		if is_instance_valid(best_slot):
			var base_summon_priority: float = get_policy_weight("emperor_skill_priority", 8.0)
			var non_emp_allies: int = 0
			for ally_u in my_units_slot:
				if not ally_u.is_emperor_card:
					non_emp_allies += 1
			var flood_adjust: float = -2.0 if non_emp_allies >= 4 else 1.5
			var summon_id: String = str(emp_profile.get("emperor_skill_summon_id", "Token"))
			candidates.append({
				"type": "emperor_skill",
				"target_card_names": [str(best_slot.data.slot_name)],
				"score": base_summon_priority + flood_adjust + best_slot_score * 0.45,
				"reason": "Summon %s via %s Emperor Skill to %s" % [summon_id, my_emperor.get_database_key(), str(best_slot.data.slot_name)],
			})
	elif my_emperor.get_database_key() == "Emperor of Lost Paradise" or skill_kind == "curse":
		if mode != "none" and valid_candidates.is_empty():
			return
		var my_faceup_heroes_sk: int = 0
		var enemy_faceup_heroes_sk: int = 0
		var enemy_id_sk: int = 2 if bot_player_id == 1 else 1
		for u in get_board_units(match_host, bot_player_id):
			if not u.is_emperor_card and not u.is_face_down:
				my_faceup_heroes_sk += 1
		for u in get_board_units(match_host, enemy_id_sk):
			if not u.is_emperor_card and not u.is_face_down:
				enemy_faceup_heroes_sk += 1
		var sk_base: float = get_policy_weight("emperor_skill_priority", 5.5)
		var enemy_emp_sk := get_emperor_on_board(match_host, enemy_id_sk)
		if my_faceup_heroes_sk >= enemy_faceup_heroes_sk + 2 or (is_instance_valid(enemy_emp_sk) and enemy_emp_sk.current_health <= 10):
			sk_base -= 3.0
		var next_curse: int = int(match_host.effect_manager.status_system.peek_lp_queue(bot_player_id, 0))
		var pick := pick_best_curse_target(match_host, bot_player_id, valid_candidates, next_curse, sk_base)
		if float(pick.get("score", -1.0)) > 4.0:
			candidates.append({
				"type": "emperor_skill",
				"target_card_names": pick.get("targets", []),
				"score": float(pick["score"]),
				"reason": "Use Patricia Emperor Skill",
			})
	else:
		# Veda Emperor (Equip 1/0 Katar) — fallback AP sink when no real Emperor weapon is affordable in hand!
		var equipped_snapshot: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(my_emperor)
		var existing_bonus_atk: int = int(equipped_snapshot.get("artifact_attack", 0))
		var existing_bonus_hp: int = int(equipped_snapshot.get("artifact_health", 0))
		if existing_bonus_atk >= 1 or existing_bonus_hp >= 1 or bool(equipped_snapshot.get("has_artifact", false)):
			return
		var has_affordable_real_weapon: bool = false
		var has_affordable_hero_in_hand: bool = false
		for hc_sk in bot_player.hand_cards:
			if not is_instance_valid(hc_sk):
				continue
			var hc_cost_sk: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hc_sk.card_data, hc_sk.current_cost)
			if hc_cost_sk > bot_player.current_ap:
				continue
			if hc_sk.card_type_enum == GameConstantsScript.CardType.ARTIFACT and hc_sk.get_database_key() in ["Jade Sphere", "Kaumodaki", "Mystical Bell", "Vajra", "Prickly Robe"]:
				has_affordable_real_weapon = true
				break
			if hc_sk.card_type_enum == GameConstantsScript.CardType.HERO:
				has_affordable_hero_in_hand = true
		if has_affordable_real_weapon:
			return
		var has_good_attack_now: bool = false
		if my_emperor.current_attack > 0:
			for enemy in get_board_units(match_host, 2 if bot_player_id == 1 else 1):
				if match_host.action_validator.validate_attack(bot_player, my_emperor, enemy):
					has_good_attack_now = true
					break
		if not has_good_attack_now or (is_aggro_archetype() and bot_player.current_ap >= 2 and existing_bonus_atk == 0):
			var katar_score: float = get_policy_weight("emperor_skill_priority", 8.5)
			if has_affordable_hero_in_hand and not has_good_attack_now:
				katar_score = minf(katar_score, 4.5)
			elif is_aggro_archetype() and my_emperor.current_attack == 0 and bot_player.current_ap >= 2:
				katar_score = maxf(12.0, katar_score + 4.0)
			candidates.append({
				"type": "emperor_skill",
				"target_card_names": [],
				"score": katar_score,
				"reason": "Equip Katar via Veda Emperor Skill",
			})


# ---------------------------------------------------------------------------
# CATEGORY 5: ARTIFACTS
# ---------------------------------------------------------------------------

func collect_artifact_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var is_aggro: bool = is_aggro_archetype()
	var seen_keys: Dictionary = {}

	var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
	var otk_steps: Array = current_lethal_plan.get("otk_steps", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
	var has_otk_robe_synergy: bool = deck_archetype == "otk_combo" or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya")
	var best_artifact_per_ally: Dictionary = {} # ally.name -> best candidate Dictionary (prevents same-turn overwrite!)

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card) or hand_card.card_type_enum != GameConstantsScript.CardType.ARTIFACT:
			continue
		var card_id: String = hand_card.get_database_key()
		if card_id == "Belief Crystal" or card_id == "BeliefCrystal":
			continue # Managed solely by evaluate_belief_crystal()
		if seen_keys.has(card_id):
			continue
		seen_keys[card_id] = true

		for ally in my_units:
			if not is_instance_valid(ally.card_is_in_slot):
				continue
			if match_host.action_validator.validate_play_card(bot_player, hand_card, ally.card_is_in_slot) != GameConstantsScript.PlacementReply.SUCCESS:
				continue
			var existing: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(ally)
			var existing_name: String = str(existing.get("artifact_name", ""))
			var existing_turns: int = int(existing.get("artifact_turns", 0))
			var existing_atk: int = int(existing.get("artifact_attack", 0))
			var existing_hp: int = int(existing.get("artifact_health", 0))
			var existing_power: float = float(existing_atk) * 2.2 + float(existing_hp) * 1.4
			if existing_name == "Vajra":
				existing_power += 5.0
			elif existing_name == "Kaumodaki":
				existing_power += 5.5
			elif existing_name == "Jade Sphere":
				existing_power += 4.5
			var new_atk: int = hand_card.card_data.artifact_data.bonus_attack if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else hand_card.base_attack
			var new_hp: int = hand_card.card_data.artifact_data.bonus_health if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else hand_card.base_health
			var new_bonus_attacks: int = hand_card.card_data.artifact_data.bonus_attacks_per_turn if (hand_card.card_data != null and hand_card.card_data.artifact_data != null) else 0
			var new_power: float = float(new_atk) * 2.4 + float(new_hp) * 1.6
			if new_bonus_attacks > 0:
				# Never equip multi-attack artifacts (e.g. Tengu Feathers) on 0-ATK units or duplicate on the same unit.
				if ally.current_attack <= 0 or existing_name == card_id:
					continue
				var ally_can_strike_now: bool = (not ally.is_face_down) and status_sys.can_unit_attack(ally)
				new_power += float(new_bonus_attacks) * (float(ally.current_attack) * 2.8 + (10.0 if ally_can_strike_now else 3.0))

			var cand_score: float = -10.0
			if card_id == "Insane Contract":
				# Insane Contract expires at end of turn — only equip onto a hero that can profitably attack NOW!
				if ally.is_emperor_card or ally.is_face_down or not status_sys.can_unit_attack(ally):
					continue
				if status_sys.has_status(ally, GameConstantsScript.StatusType.BLINDNESS) or status_sys.has_status(ally, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(ally, GameConstantsScript.StatusType.SLUMBER):
					continue
				var can_hit_now: bool = false
				var hits_face_now: bool = false
				for enemy in enemy_units:
					if match_host.action_validator.validate_attack(bot_player, ally, enemy) or can_unit_attack_target_after_move(match_host, bot_player_id, ally, enemy) != &"":
						if status_sys.has_status(enemy, GameConstantsScript.StatusType.DAMAGE_IMMUNITY):
							continue
						if not enemy.is_face_down and (status_sys.has_status(enemy, GameConstantsScript.StatusType.HIGH_ATK_COMBAT_ONLY) or enemy.get_database_key() == "Shiva") and (get_effective_attack_damage(match_host, ally) + new_atk) < enemy.current_attack:
							continue
						can_hit_now = true
						if enemy.is_emperor_card and not is_emperor_protected_from_lethal(match_host, enemy_id):
							hits_face_now = true
				if not can_hit_now:
					continue
				cand_score = 2420.0 if pending_emp_buffs.has("Insane Contract") else (38.0 + (12.0 if hits_face_now else 0.0))
			else:
				if card_id == "Vajra":
					new_power = 9.5 + (4.5 if existing_name == "" else 0.0)
				elif card_id == "Mystical Bell":
					new_power += (7.5 if is_aggro else 4.0)
				elif card_id == "Kaumodaki":
					new_power += 9.0
				elif card_id == "Jade Sphere":
					new_power += 7.5

				# NEVER overwrite a healthy Prickly Robe (even with a second copy of Prickly Robe!) when OTK synergy is active!
				if existing_name == "Prickly Robe" and existing_hp >= 2 and has_otk_robe_synergy:
					continue
				var robe_combo_live_now: bool = card_id == "Prickly Robe" and (has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya") or has_card_in_hand_by_id(bot_player, "Alaksmi"))
				var otk_hold_flag: bool = bool(current_lethal_plan.get("otk_hold_pieces", false))
				var robe_waiting_in_hand: bool = (card_id != "Prickly Robe") and has_otk_robe_synergy and has_card_in_hand_by_id(bot_player, "Prickly Robe") and (otk_hold_flag or has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or has_card_in_hand_by_id(bot_player, "Daitya") or has_card_in_hand_by_id(bot_player, "Alaksmi"))
				if card_id == "Prickly Robe" and has_otk_robe_synergy:
					new_power += get_policy_weight("robe_proactive_equip_bonus", 10.0)
					if existing_name != "Prickly Robe" and robe_combo_live_now:
						new_power += 16.0
					if existing_name != "Prickly Robe" and otk_hold_flag:
						new_power += 85.0

				# Never churn/overwrite a healthy real Emperor weapon unless it is lethal, OTK combo,
				# or a strict +2 ATK upgrade that can immediately strike this turn!
				var existing_healthy_real: bool = not existing_name.is_empty() and existing_name != "Katar" and (existing_turns >= 2 or existing_hp >= 2 or (existing_turns <= 0 and existing_atk >= 1))
				if existing_healthy_real and not pending_emp_buffs.has(card_id) and not robe_combo_live_now and not otk_steps.has(card_id):
					if card_id == existing_name or new_atk < existing_atk + 2:
						continue
					var upgrade_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, ally, enemy_units, maxi(1, new_atk))
					if not bool(upgrade_reach["can_reach"]):
						continue

				# Heavily penalize overwriting a fresh undamaged artifact unless it is a strict attack upgrade, lethal, or OTK combo!
				var overwrite_penalty: float = 0.0
				if not existing_name.is_empty() and existing_name != "Katar" and (existing_turns >= 2 or existing_hp >= 2) and not pending_emp_buffs.has(card_id) and not robe_combo_live_now and not otk_steps.has(card_id):
					if card_id != existing_name and new_atk > existing_atk:
						overwrite_penalty = 8.0
					else:
						overwrite_penalty = 16.0

				var gain: float = new_power - existing_power - overwrite_penalty
				if gain >= 2.0 or (card_id == "Prickly Robe" and otk_steps.has("Prickly Robe") and ally.is_emperor_card):
					cand_score = 9.0 + gain
					if card_id == "Prickly Robe" and otk_steps.has("Prickly Robe") and ally.is_emperor_card:
						cand_score = 2600.0
					elif pending_emp_buffs.has(card_id) and (ally.is_emperor_card or (not ally.is_face_down and status_sys.can_unit_attack(ally))):
						cand_score = 2415.0
					elif ally.is_emperor_card and card_id in ["Kaumodaki", "Mystical Bell", "Vajra", "Jade Sphere"]:
						# Don't let Jade Sphere steal the Emperor weapon slot away from Prickly Robe in OTK decks!
						if not robe_waiting_in_hand:
							var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, ally, enemy_units, maxi(1, new_atk))
							if bool(emp_reach["can_reach"]):
								cand_score += 38.0
							elif ally.current_attack <= 0 and bot_player.current_ap >= 2:
								# Proactively arm a 0-ATK Veda Emperor as soon as 2 AP is available so it stops wasting early turns unarmed.
								cand_score += 26.0

			if cand_score > 0.25:
				var ally_key: String = str(ally.name)
				var prev_best: Dictionary = best_artifact_per_ally.get(ally_key, {})
				if prev_best.is_empty() or cand_score > float(prev_best.get("score", -9999.0)):
					best_artifact_per_ally[ally_key] = {
						"type": "play_card",
						"card_key": card_id,
						"card_name": hand_card.name,
						"slot_name": ally.card_is_in_slot.data.slot_name,
						"is_face_down": false,
						"target_card_names": [],
						"score": cand_score,
						"reason": "Equip %s" % hand_card.card_name,
					}

	for ally_key in best_artifact_per_ally.keys():
		candidates.append(best_artifact_per_ally[ally_key])


# ---------------------------------------------------------------------------
# CATEGORY 6: PLAY UNITS (FACE-UP & SET) + SMART POSITIONING + BATTLECRY TARGETS
# ---------------------------------------------------------------------------

func collect_play_unit_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var all_slots := get_all_board_slots(match_host)
	var seen_keys: Dictionary = {}
	var shared_unit_slots: Array[Node2D] = []
	var has_shared_unit_slots: bool = false
	var holding_blood_offering: bool = should_bait_for_blood_offering(match_host, bot_player_id)

	# Detect board-wide / adjacent one-shot buff units (Camazotz, Ljubi) so other affordable heroes spawn first
	# and receive their +1 ATK / +1/+1 on_enter buff before any allies attack.
	var pending_board_buff_cost: int = -1
	var pending_board_buff_card: BaseCard = null
	var pending_board_buff_id: String = ""
	var has_hero_before_board_buff: bool = false
	if not bool(current_lethal_plan.get("is_lethal", false)):
		for hand_check in bot_player.hand_cards:
			if is_instance_valid(hand_check):
				var h_id: String = hand_check.get_database_key()
				if h_id == "Camazotz" or h_id == "Ljubi":
					var cam_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_check.card_data, hand_check.current_cost)
					if bot_player.current_ap >= cam_cost:
						pending_board_buff_cost = cam_cost
						pending_board_buff_card = hand_check
						pending_board_buff_id = h_id
						break
		if pending_board_buff_cost >= 0 and is_instance_valid(pending_board_buff_card):
			var free_slot_count: int = 0
			for s_node in all_slots:
				if not s_node.is_occupied and match_host.action_validator.validate_play_card(bot_player, pending_board_buff_card, s_node) == GameConstantsScript.PlacementReply.SUCCESS:
					free_slot_count += 1
					if free_slot_count >= 2:
						break
			if free_slot_count >= 2:
				for hand_check in bot_player.hand_cards:
					if not is_instance_valid(hand_check) or hand_check.card_type_enum != GameConstantsScript.CardType.HERO:
						continue
					var other_id: String = hand_check.get_database_key()
					if other_id == pending_board_buff_id or other_id == "Belief Crystal" or other_id == "BeliefCrystal":
						continue
					var other_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_check.card_data, hand_check.current_cost)
					if bot_player.current_ap >= pending_board_buff_cost + other_cost:
						has_hero_before_board_buff = true
						break

	for hand_card in bot_player.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		if hand_card.card_type_enum in [GameConstantsScript.CardType.EMPEROR, GameConstantsScript.CardType.SPELL, GameConstantsScript.CardType.ARTIFACT]:
			continue
		var card_id: String = hand_card.get_database_key()
		if card_id == "Belief Crystal" or card_id == "BeliefCrystal":
			continue # Managed solely by evaluate_belief_crystal()
		if seen_keys.has(card_id):
			continue
		seen_keys[card_id] = true

		# Fast AP pre-check before querying all 16 board slots
		var effective_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
		if bot_player.current_ap < effective_cost:
			continue

		# Collect all valid slots (cache once for standard HERO/PLOY units — identical placement rules!)
		var valid_slots: Array[Node2D] = []
		var is_standard_unit: bool = hand_card.card_type_enum == GameConstantsScript.CardType.HERO
		if is_standard_unit and has_shared_unit_slots:
			valid_slots = shared_unit_slots
		else:
			for slot_node in all_slots:
				if slot_node.is_occupied:
					continue
				if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
					valid_slots.append(slot_node)
			if is_standard_unit:
				shared_unit_slots = valid_slots
				has_shared_unit_slots = true
		if valid_slots.is_empty():
			continue

		# Evaluate Battlecry targeting & synergy bonus
		var bc_eval := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, hand_card)
		var bc_bonus: float = float(bc_eval.get("bonus", 0.0))
		var bc_targets: Array = bc_eval.get("targets", [])
		var should_hold_face_up: bool = bool(bc_eval.get("hold_face_up", false))

		# Base card play value: favors playing on-curve stats + effects
		var base_play_score: float = 8.0 + float(hand_card.base_attack) * 1.45 + float(hand_card.base_health) * 1.05 + float(effective_cost) * 1.35 + bc_bonus
		var play_threat_bonus: float = BotCardTaggerScript.get_threat_bonus(card_id)
		if play_threat_bonus > 0.0:
			base_play_score += play_threat_bonus * 0.65

		# Pick best placement slot for this unit
		var best_slot: Node2D = null
		var best_slot_score: float = -9999.0
		for slot_node in valid_slots:
			var pos_score := score_unit_placement_slot(match_host, bot_player_id, hand_card, slot_node)
			if pos_score > best_slot_score:
				best_slot_score = pos_score
				best_slot = slot_node

		if is_instance_valid(best_slot):
			var is_defensive_archetype: bool = deck_archetype in ["meta_control", "control", "fortress", "otk_combo", "fatigue"]
			var bot_deck_left: int = bot_player.deck_cards.size()
			var is_charge_unit: bool = hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.CHARGE)
			var is_taunt_unit: bool = hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.TAUNT)
			var in_lethal_danger: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
			var danger_bonus: float = 0.0
			if in_lethal_danger:
				if is_taunt_unit:
					danger_bonus += 26.0
				if card_id in ["Sion", "Puck", "Dice", "Forbidden Fruit", "Alaksmi", "Puadotaci"]:
					danger_bonus += 16.0
			var bait_face_up_penalty: float = 0.0
			var bait_w: float = get_policy_weight("blood_offering_bait_penalty", 5.5)
			if holding_blood_offering and not is_charge_unit and not is_taunt_unit and not BotCardTaggerScript.is_curse_benefit_unit(card_id) and not (card_id in BLOOD_OFFERING_BAIT_EXEMPT_BATTLECRIES):
				bait_face_up_penalty = -bait_w if effective_cost >= 3 else -(bait_w * 0.65)

			# Proactive board threat bonus (even Control wants to deploy key pressure threats!)
			var proactive_bonus: float = 0.0
			if card_id in ["Puadotaci", "Alardi", "Sion", "Nisroch", "Kuvalayapida", "Ljubi", "Tawiskala", "Pani", "Jarri", "Elel", "Leviathan"]:
				proactive_bonus = get_policy_weight("proactive_threat_bonus", 4.0)

			# Anti-flood / board-value discipline: non-Aggro decks don't mindlessly dump hand onto an already-won board!
			var board_flood_penalty: float = 0.0
			var flood_thr: int = int(round(get_policy_weight("board_flood_threshold", 3.0)))
			var flood_scale: float = get_policy_weight("board_flood_penalty_scale", 1.0)
			var my_faceup_heroes: int = 0
			var enemy_faceup_heroes: int = 0
			var enemy_id_for_board: int = 2 if bot_player_id == 1 else 1
			for u in get_board_units(match_host, bot_player_id):
				if not u.is_emperor_card and not u.is_face_down:
					my_faceup_heroes += 1
			for u in get_board_units(match_host, enemy_id_for_board):
				if not u.is_emperor_card and not u.is_face_down:
					enemy_faceup_heroes += 1
			var enemy_emp_for_flood := get_emperor_on_board(match_host, enemy_id_for_board)
			var enemy_emp_high_hp: bool = is_instance_valid(enemy_emp_for_flood) and enemy_emp_for_flood.current_health >= 24
			var open_enemy_emp_adj: int = 0
			if is_instance_valid(enemy_emp_for_flood) and is_instance_valid(enemy_emp_for_flood.card_is_in_slot):
				for adj_s in match_host.card_manager.placement.get_adjacent_slots(enemy_emp_for_flood.card_is_in_slot):
					if not adj_s.is_occupied:
						open_enemy_emp_adj += 1
			if not is_aggro_archetype() and not in_lethal_danger and not bool(current_lethal_plan.get("is_lethal", false)):
				var is_value_or_removal_play: bool = bc_bonus >= 8.0 or (card_id in ["Jarri", "Elel", "Ereshkigal", "Heros", "Befana", "Vodnik", "Kuvalayapida", "Daitya"])
				if not is_charge_unit and not is_value_or_removal_play:
					if my_faceup_heroes >= flood_thr and enemy_faceup_heroes <= 1 and match_host.game_round < 16 and not enemy_emp_high_hp:
						board_flood_penalty = -26.0 * flood_scale
			elif is_aggro_archetype() and not in_lethal_danger and not bool(current_lethal_plan.get("is_lethal", false)):
				# Even Aggro shouldn't overflood non-Charge/non-buff bodies into removal when attack lanes around the Enemy Emperor are already saturated!
				var is_aggro_reach_or_buff: bool = is_charge_unit or bc_bonus >= 8.0 or (card_id in ["Camazotz", "Ljubi", "Sinhika", "Dimme", "Erge", "Jall", "Dullahan"])
				if not is_aggro_reach_or_buff and my_faceup_heroes >= 3 and open_enemy_emp_adj <= 1:
					board_flood_penalty = -11.0
					if is_instance_valid(enemy_emp_for_flood) and enemy_emp_for_flood.get_database_key() == "Emperor of Lost Paradise" and match_host.game_round >= 6:
						board_flood_penalty -= 7.0

			var otk_steps_unit: Array = current_lethal_plan.get("otk_steps", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
			var otk_burst_unit: Array = current_lethal_plan.get("otk_burst_steps", [])
			var is_otk_step_now: bool = otk_steps_unit.has(card_id)
			var is_otk_burst_now: bool = otk_burst_unit.has(card_id)
			var allow_set_face_down: bool = (not match_host.effect_manager.is_face_down_hero_placement_locked()) and (not is_otk_step_now) and (not is_otk_burst_now) and (not BotCardTaggerScript.is_no_set_face_down_card(card_id)) and not (hand_card.base_health <= 3 and effective_cost >= 4) and not (hand_card.base_health <= 2 and card_id != "Diti")
			if card_id == "Grendel":
				# Grendel Set Restraint: only allow Setting Grendel face-down if playing it face-up would self-lethal our Emperor or zero legal enemy targets exist.
				allow_set_face_down = (not match_host.effect_manager.is_face_down_hero_placement_locked()) and (not is_otk_step_now) and (not is_otk_burst_now) and bool(bc_eval.get("allow_grendel_set", false))
			var enemy_emp_for_set := get_emperor_on_board(match_host, enemy_id_for_board)
			var enemy_is_lp: bool = is_instance_valid(enemy_emp_for_set) and enemy_emp_for_set.get_database_key() == "Emperor of Lost Paradise"
			var enemy_p_for_set: Player = match_host.get_player_by_id(enemy_id_for_board)
			var enemy_has_befana_risk: bool = seen_enemy_card_keys.has("Befana") or (enemy_is_lp and enemy_p_for_set != null and enemy_p_for_set.current_ap >= 4 and enemy_p_for_set.hand_cards.size() >= 3)
			if card_id == "Alaksmi" and has_robe_combo_package(match_host, bot_player_id) and enemy_has_befana_risk:
				allow_set_face_down = false
			var is_non_battlecry_boss: bool = BotCardTaggerScript.is_non_battlecry_boss(card_id)
			var enemy_next_turn_ap: int = mini(10, (enemy_p_for_set.max_ap + 1) if enemy_p_for_set != null else 0)
			var enemy_hand_size_for_set: int = enemy_p_for_set.hand_cards.size() if enemy_p_for_set != null else 0
			var enemy_has_open_boss_removal: bool = enemy_hand_size_for_set >= 2 and (enemy_next_turn_ap >= 4 if enemy_is_lp else enemy_next_turn_ap >= 5)
			var has_same_turn_boss_payoff: bool = false
			if card_id == "Satan":
				var leftover_ap_after_boss: int = bot_player.current_ap - effective_cost
				var my_emp_boss := get_emperor_on_board(match_host, bot_player_id)
				if leftover_ap_after_boss >= 2 and is_instance_valid(my_emp_boss) and my_emp_boss.get_database_key() == "Emperor of Lost Paradise" and not bool(match_host.emperor_skill_used.get(bot_player_id, false)) and match_host.effect_manager.status_system.can_use_emperor_skill(my_emp_boss):
					has_same_turn_boss_payoff = true
				elif leftover_ap_after_boss >= 1:
					for other_hand_card in bot_player.hand_cards:
						if other_hand_card == hand_card or not is_instance_valid(other_hand_card):
							continue
						if other_hand_card.get_database_key() in ["Evil Murmur", "Pipedream Reverb", "Soul Freeze", "Cursed Mirror"] and match_host.effect_manager.get_effective_card_cost(bot_player_id, other_hand_card.card_data, other_hand_card.current_cost) <= leftover_ap_after_boss:
							has_same_turn_boss_payoff = true
							break
			var should_protect_naked_boss: bool = is_non_battlecry_boss and enemy_has_open_boss_removal and not has_same_turn_boss_payoff and not in_lethal_danger
			var naked_boss_risk_penalty: float = 0.0
			if should_protect_naked_boss:
				naked_boss_risk_penalty = -11.5 if card_id == "Satan" else -8.0
			# Sappo Feruso boss exposure awareness: penalize leaving high-value bosses isolated/naked
			# against LP/Neutral when opponent has 3+ AP and cards in hand, unless threatening lethal or covered.
			if (card_id in ["Puadotaci", "Elel", "Ereshkigal", "Lucifer", "Satan", "Shuten Douji"]) and my_faceup_heroes == 0 and not bool(current_lethal_plan.get("is_lethal", false)):
				var enemy_emp_hp_sp: int = enemy_emp_for_flood.current_health if is_instance_valid(enemy_emp_for_flood) else 20
				var enemy_ap_sp: int = enemy_p_for_set.max_ap if enemy_p_for_set != null else 0
				var enemy_hand_sp: int = enemy_p_for_set.hand_cards.size() if enemy_p_for_set != null else 0
				if enemy_emp_hp_sp > 6 and enemy_ap_sp >= 3 and enemy_hand_sp >= 1:
					naked_boss_risk_penalty -= 12.0 if enemy_is_lp else 8.0
			var enemy_next_lp_curse: int = get_enemy_visible_lp_curse(match_host, bot_player_id)
			var lp_halt_curse_next: bool = enemy_next_lp_curse in [
				int(GameConstantsScript.StatusType.PARALYZED),
				int(GameConstantsScript.StatusType.SLUMBER),
				int(GameConstantsScript.StatusType.GROUNDED),
			]
			var is_good_ambush_set: bool = (
				is_standard_unit
				and not is_charge_unit
				and not is_otk_step_now
				and (
					should_protect_naked_boss
					or ((is_defensive_archetype or deck_archetype == "midrange") and (
						card_id in ["Sappo Feruso", "Chert", "Sion", "Pani", "Nisroch", "Moloch", "Adrammelech"]
						or (card_id == "Vodnik" and should_hold_face_up)
						or (card_id == "Diti" and in_lethal_danger and match_host.game_round >= 7)
						or (enemy_is_lp and hand_card.base_health >= 3 and bc_bonus < 4.0 and my_faceup_heroes <= 1)
					))
					or (enemy_is_lp and lp_halt_curse_next and hand_card.base_health >= 3 and bc_bonus < 4.0 and my_faceup_heroes == 0)
				)
			)
			if not should_hold_face_up or is_otk_step_now or is_otk_burst_now:
				var buff_order_adjust: float = 0.0
				if has_hero_before_board_buff and not is_otk_step_now and not is_otk_burst_now:
					if card_id == pending_board_buff_id:
						buff_order_adjust = -32.0
					elif is_standard_unit and bot_player.current_ap >= pending_board_buff_cost + effective_cost:
						buff_order_adjust = 38.0
				var face_up_total_score: float = base_play_score + best_slot_score + bait_face_up_penalty + danger_bonus + board_flood_penalty + buff_order_adjust + proactive_bonus + naked_boss_risk_penalty
				if is_otk_step_now:
					if card_id == "Alaksmi":
						face_up_total_score = 2580.0
					elif card_id == "Kubera":
						face_up_total_score = 2560.0
					elif card_id == "Daitya":
						face_up_total_score = 2540.0
				elif is_otk_burst_now:
					if card_id == "Alaksmi":
						face_up_total_score = 96.0
					elif card_id == "Daitya":
						face_up_total_score = 94.0
				if face_up_total_score > 0.25:
					candidates.append({
						"type": "play_card",
						"card_key": card_id,
						"card_name": hand_card.name,
						"slot_name": best_slot.data.slot_name,
						"is_face_down": false,
						"target_card_names": bc_targets,
						"score": face_up_total_score,
						"reason": "Play %s at %s" % [hand_card.card_name, str(best_slot.data.slot_name)],
					})
				# Control / Midrange / LP decks can Set spell-proof units face-down to dodge Curses/removal and flip later!
				if difficulty >= Difficulty.NORMAL and allow_set_face_down and ((is_defensive_archetype and bot_deck_left <= 10) or is_good_ambush_set or (holding_blood_offering and is_standard_unit and not is_charge_unit)):
					var set_score: float = 10.0 + float(hand_card.base_health) * 0.95 + best_slot_score * 0.65 + (board_flood_penalty * 0.5)
					if should_protect_naked_boss:
						set_score += 13.5 if card_id == "Satan" else 9.5
					if bot_deck_left <= 10 and is_defensive_archetype and my_faceup_heroes <= enemy_faceup_heroes:
						set_score += 4.5
					if enemy_is_lp and my_faceup_heroes == 0 and enemy_faceup_heroes == 0 and bc_bonus < 3.0:
						set_score += 5.0 # Avoid exposing first hero to LP Curse/removal on an empty board
					if holding_blood_offering:
						set_score += 5.5
					# Respect opponent's T4+ Befana punish on <= 4 AP Set heroes!
					if hand_card.base_cost <= 4 and enemy_next_turn_ap >= 4 and enemy_hand_size_for_set >= 2 and (enemy_is_lp or seen_enemy_card_keys.has("Befana")):
						set_score -= 6.5
					if set_score > 0.25:
						candidates.append({
							"type": "play_card",
							"card_key": card_id,
							"card_name": hand_card.name,
							"slot_name": best_slot.data.slot_name,
							"is_face_down": true,
							"target_card_names": [],
							"score": set_score,
							"reason": "Set %s face-down to dodge removal at %s" % [hand_card.card_name, str(best_slot.data.slot_name)] if should_protect_naked_boss else ("Set %s face-down as blocker at %s" % [hand_card.card_name, str(best_slot.data.slot_name)]),
						})
			elif difficulty >= Difficulty.NORMAL and allow_set_face_down and bot_player.current_ap >= effective_cost and (get_board_units(match_host, bot_player_id).size() <= 3 or is_defensive_archetype or holding_blood_offering):
				# Preserve situational Battlecry (Sappo Feruso, Leviathan in LP mirror, Dice on empty board)
				# by Setting face-down as a spell-proof blocker / Ambush threat!
				var hold_set_score: float = 9.0 + float(hand_card.base_health) * 0.85 + best_slot_score * 0.6 + (board_flood_penalty * 0.5)
				if card_id == "Sappo Feruso":
					hold_set_score += 4.5 # 3/3 face-down blocker that flips into team-swap removal later!
				if holding_blood_offering:
					hold_set_score += 5.5
				if hold_set_score > 0.25:
					candidates.append({
						"type": "play_card",
						"card_key": card_id,
						"card_name": hand_card.name,
						"slot_name": best_slot.data.slot_name,
						"is_face_down": true,
						"target_card_names": [],
						"score": hold_set_score,
						"reason": "Set %s face-down at %s" % [hand_card.card_name, str(best_slot.data.slot_name)],
					})


func evaluate_unit_battlecry_and_targets(match_host: Node, bot_player_id: int, hand_card: BaseCard) -> Dictionary:
	var card_id: String = hand_card.get_database_key()
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)

	var enter_info: Dictionary = match_host.effect_manager.get_card_enter_targeting_info(hand_card, bot_player_id)
	var mode: String = str(enter_info.get("mode", "none"))
	var valid_candidates: Array = enter_info.get("candidates", [])

	match card_id:
		"Dimme":
			if is_instance_valid(enemy_emperor) and not is_emperor_protected_from_lethal(match_host, enemy_id):
				var dimme_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Dimme")
				if dimme_lethal:
					return {"bonus": 2020.0, "targets": [], "hold_face_up": false}
				if enemy_emperor.current_health <= 3 and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
					return {"bonus": 2050.0, "targets": [], "hold_face_up": false}
				return {"bonus": 14.0 if is_aggro_archetype() else 10.5, "targets": [], "hold_face_up": false}
			return {"bonus": 2.0, "targets": [], "hold_face_up": false}

		"Tunda":
			if is_instance_valid(my_emperor) and not status_sys.has_status(my_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
				return {"bonus": 9.5, "targets": [], "hold_face_up": false}
			return {"bonus": 1.0, "targets": [], "hold_face_up": false}

		"Ganesa":
			if valid_candidates.is_empty():
				return {"bonus": 0.0, "targets": [], "hold_face_up": false}
			var bot_player_gan: Player = match_host.get_player_by_id(bot_player_id)
			var best_ally: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.current_health <= 1:
					continue # Don't kill our own 1 HP ally!
				var s: float = float(ally.current_health) * 1.2
				if ally.get_database_key() in ["Alambusa", "Hariti", "Nivatakavaca"] and ally.current_health == ally.max_health:
					s += 12.0
				elif ally.current_health == ally.max_health:
					s += 4.5
				if s > best_s:
					best_s = s
					best_ally = ally
			if best_ally != null:
				var gan_bonus: float = 6.5
				if best_ally.current_health == best_ally.max_health:
					if best_ally.get_database_key() in ["Alambusa", "Hariti", "Nivatakavaca"]:
						gan_bonus += 10.0
					if bot_player_gan != null and has_injured_payoff_in_hand(bot_player_gan):
						gan_bonus += 14.0
				return {"bonus": gan_bonus, "targets": [best_ally.name], "hold_face_up": false}
			return {"bonus": -2.0, "targets": [valid_candidates[0].name], "hold_face_up": false}

		"Dasa":
			var bot_player_dasa: Player = match_host.get_player_by_id(bot_player_id)
			var net: float = 0.0
			var newly_injured_dasa: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					net += 6.5 if e.current_health == 1 else 2.2
			for a in my_units:
				if not a.is_face_down and a.card_type_enum == GameConstantsScript.CardType.HERO:
					if a.current_health == 1 and not status_sys.has_status(a, GameConstantsScript.StatusType.SACRED_SHIELD):
						net -= evaluate_unit_value(match_host, a) * 1.1
					else:
						if a.current_health == a.max_health:
							newly_injured_dasa += 1
						if a.get_database_key() in ["Alambusa", "Hariti", "Nivatakavaca"] and a.current_health == a.max_health:
							net += 5.5
			if newly_injured_dasa > 0 and bot_player_dasa != null and has_injured_payoff_in_hand(bot_player_dasa):
				net += float(newly_injured_dasa) * 7.5 + 8.0
			return {"bonus": net, "targets": [], "hold_face_up": false}

		"Beelzebub":
			var net: float = 0.0
			for e in enemy_units:
				if e.is_face_down:
					continue
				var dmg: int = 2 if status_sys.has_negative_status(e) else 1
				net += score_spell_damage_target(match_host, e, dmg) * 0.65
			for a in my_units:
				if a.is_face_down:
					continue
				var dmg: int = 2 if status_sys.has_negative_status(a) else 1
				if a.is_emperor_card:
					net -= float(dmg) * 2.0
				elif dmg >= a.current_health and not status_sys.has_status(a, GameConstantsScript.StatusType.SACRED_SHIELD):
					net -= evaluate_unit_value(match_host, a) * 0.9
			return {"bonus": net, "targets": [], "hold_face_up": false}

		"Daagon":
			var total_cursed := count_cursed_units(match_host, 0)
			var dmg := 1 + total_cursed
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() == enemy_id:
					var s := score_spell_damage_target(match_host, e, dmg)
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.75, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": -3.0, "targets": [], "hold_face_up": false}

		"Raka":
			var bot_player_rk: Player = match_host.get_player_by_id(bot_player_id)
			var rk_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
			var rk_order_penalty: float = -22.0 if has_injured_enabler_affordable_in_hand(match_host, bot_player_id, bot_player_rk, rk_cost) else 0.0
			var injured := count_injured_allied_heroes(match_host, bot_player_id)
			var dmg := 1 + injured
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() == enemy_id:
					var s := score_spell_damage_target(match_host, e, dmg)
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.8 + float(injured) * 2.5 + rk_order_penalty, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": -2.0 + rk_order_penalty, "targets": [], "hold_face_up": false}

		"Bunny Mastema":
			var best_target: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				var s: float = -10.0
				if u.get_owner_player_id() == enemy_id and u.current_attack > 2:
					s = score_spell_damage_target(match_host, u, 2)
				elif u.get_owner_player_id() == bot_player_id and u.current_attack <= 2:
					s = 7.5 + evaluate_unit_value(match_host, u) * 0.2
				if s > best_s:
					best_s = s
					best_target = u
			if best_target != null:
				return {"bonus": best_s * 0.65, "targets": [best_target.name], "hold_face_up": false}
			return {"bonus": -1.5, "targets": [], "hold_face_up": false}

		"Belial":
			if valid_candidates.is_empty():
				return {"bonus": -15.0, "targets": [], "hold_face_up": true}
			var best_ally: BaseCard = null
			var best_gain: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.get_owner_player_id() != bot_player_id:
					continue
				var gain := 19.0 - evaluate_unit_value(match_host, ally)
				if gain > best_gain:
					best_gain = gain
					best_ally = ally
			if best_ally != null and best_gain > 3.0:
				return {"bonus": best_gain + 8.0, "targets": [best_ally.name], "hold_face_up": false}
			return {"bonus": -10.0, "targets": [], "hold_face_up": true}

		"Adrammelech":
			var cursed_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and status_sys.has_negative_status(ally):
					cursed_allies += 1
			return {"bonus": float(cursed_allies) * 9.5 - (3.0 if cursed_allies == 0 else 0.0), "targets": [], "hold_face_up": false}

		"Remmon":
			var has_demon: bool = has_board_unit_by_id(match_host, bot_player_id, "Demon")
			var cursed_allies := count_cursed_units(match_host, bot_player_id)
			return {"bonus": (10.0 + float(cursed_allies) * 6.0) if (has_demon and cursed_allies > 0) else 0.0, "targets": [], "hold_face_up": false}

		"Aghora", "Andhaka":
			var bot_player_ag: Player = match_host.get_player_by_id(bot_player_id)
			var ag_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
			var ag_order_penalty: float = -22.0 if has_injured_enabler_affordable_in_hand(match_host, bot_player_id, bot_player_ag, ag_cost) else 0.0
			var injured := count_injured_allied_heroes(match_host, bot_player_id)
			return {"bonus": float(injured) * 5.5 + ag_order_penalty, "targets": [], "hold_face_up": false}

		"Hariti", "Alambusa":
			var bot_player_har: Player = match_host.get_player_by_id(bot_player_id)
			var har_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hand_card.card_data, hand_card.current_cost)
			var har_combo_bonus: float = 4.5 if card_id == "Alambusa" else 3.0
			if bot_player_har != null:
				for h_card in bot_player_har.hand_cards:
					if is_instance_valid(h_card) and h_card.get_database_key() in ["Ganesa", "Dasa", "Scorch"]:
						var en_cost: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, h_card.card_data, h_card.current_cost)
						if har_cost + en_cost <= bot_player_har.current_ap:
							har_combo_bonus += 12.0
							break
			return {"bonus": har_combo_bonus, "targets": [], "hold_face_up": false}

		"Ahi":
			var injured := count_injured_allied_heroes(match_host, bot_player_id)
			return {"bonus": float(injured) * 6.0 - (4.0 if injured == 0 else 0.0), "targets": [], "hold_face_up": false}

		"Shiva":
			var small_enemies: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO and e.current_attack < 5:
					small_enemies += 1
			return {"bonus": 10.0 + float(small_enemies) * 11.0, "targets": [], "hold_face_up": false}

		"Carvaka":
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() == enemy_id:
					var self_dmg := e.current_attack
					var s := score_spell_damage_target(match_host, e, self_dmg)
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.7, "targets": [best_enemy.name], "hold_face_up": false}
			return {"bonus": 2.0, "targets": [], "hold_face_up": false}

		"Daitya":
			# Stall4Robe OTK check: Prickly Robe on Emperor + Daitya targeting allied Alaksmi (+ Kubera = infinite ping loop!)
			var otk_steps_daitya: Array = current_lethal_plan.get("otk_steps", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
			var has_prickly_robe: bool = false
			if is_instance_valid(my_emperor):
				var emp_artifact: Dictionary = match_host.effect_manager.get_artifact_sync_snapshot(my_emperor)
				has_prickly_robe = str(emp_artifact.get("artifact_name", "")) == "Prickly Robe"
			var has_kubera: bool = has_board_unit_by_id(match_host, bot_player_id, "Kubera")
			var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)

			if has_prickly_robe and is_instance_valid(enemy_emperor) and not enemy_emp_protected:
				var otk_burst_daitya: Array = current_lethal_plan.get("otk_burst_steps", [])
				var best_alaksmi: BaseCard = null
				for cand in valid_candidates:
					var u := cand as BaseCard
					if u.get_owner_player_id() == bot_player_id and not u.is_face_down and u.get_database_key() == "Alaksmi":
						if best_alaksmi == null or u.current_health > best_alaksmi.current_health:
							best_alaksmi = u
				if best_alaksmi != null:
					if has_kubera or otk_steps_daitya.has("Daitya"):
						return {"bonus": 2540.0, "targets": [best_alaksmi.name], "hold_face_up": false}
					if otk_burst_daitya.has("Daitya"):
						return {"bonus": 94.0, "targets": [best_alaksmi.name], "hold_face_up": false}
					if best_alaksmi.current_health >= 3:
						var expected_hits: int = mini(hand_card.base_health, best_alaksmi.current_health)
						var expected_burn: int = expected_hits * 2
						var burn_bonus: float = 2200.0 if expected_burn >= enemy_emperor.current_health else (float(expected_burn) * 4.5 + 8.0)
						return {"bonus": burn_bonus, "targets": [best_alaksmi.name], "hold_face_up": false}

			# Protect 4-piece combo next turn — don't waste Daitya on routine removal!
			if deck_archetype == "otk_combo" and bool(current_lethal_plan.get("otk_hold_pieces", false)) and not bool(current_enemy_threat_info.get("is_in_danger", false)):
				return {"bonus": -60.0, "targets": [], "hold_face_up": true}

			# Otherwise use Daitya as strong removal against an enemy hero with <= 4 HP
			var best_enemy: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.get_owner_player_id() != enemy_id:
					continue
				if e.current_health <= hand_card.base_health:
					var s := evaluate_unit_value(match_host, e) * 1.35 + 4.0
					if s > best_s:
						best_s = s
						best_enemy = e
			if best_enemy != null:
				return {"bonus": best_s * 0.65, "targets": [best_enemy.name], "hold_face_up": false}
			if deck_archetype == "otk_combo":
				var bot_p_d: Player = match_host.get_player_by_id(bot_player_id)
				var has_robe_d: bool = (is_instance_valid(my_emperor) and get_unit_artifact_name(match_host, my_emperor) == "Prickly Robe") or (bot_p_d != null and has_card_in_hand_by_id(bot_p_d, "Prickly Robe"))
				if has_robe_d:
					return {"bonus": -get_policy_weight("otk_piece_hold_priority", 14.0), "targets": [], "hold_face_up": true}
			return {"bonus": -3.0, "targets": [], "hold_face_up": false}

		"Kubera":
			var otk_steps_k: Array = current_lethal_plan.get("otk_steps", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
			if otk_steps_k.has("Kubera"):
				return {"bonus": 2560.0, "targets": [], "hold_face_up": false}
			if deck_archetype == "otk_combo":
				var bot_p_k: Player = match_host.get_player_by_id(bot_player_id)
				var has_daitya_hand: bool = bot_p_k != null and has_card_in_hand_by_id(bot_p_k, "Daitya")
				var has_alaksmi_ref: bool = has_board_unit_by_id(match_host, bot_player_id, "Alaksmi") or (bot_p_k != null and has_card_in_hand_by_id(bot_p_k, "Alaksmi"))
				var in_dgr: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
				if (has_daitya_hand or has_alaksmi_ref) and not in_dgr:
					return {"bonus": -get_policy_weight("otk_piece_hold_priority", 14.0), "targets": [], "hold_face_up": true}
			var injured_or_taunt: int = 0
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO:
					if ally.current_health < ally.max_health or status_sys.has_status(ally, GameConstantsScript.StatusType.TAUNT):
						injured_or_taunt += 1
			return {"bonus": float(injured_or_taunt) * 5.0 - (4.0 if deck_archetype == "otk_combo" and injured_or_taunt < 2 else 0.0), "targets": [], "hold_face_up": false}

		"Alaksmi":
			var otk_steps_a: Array = current_lethal_plan.get("otk_steps", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
			if otk_steps_a.has("Alaksmi"):
				return {"bonus": 2580.0, "targets": [], "hold_face_up": false}
			if has_robe_combo_package(match_host, bot_player_id):
				var bot_p_a: Player = match_host.get_player_by_id(bot_player_id)
				var in_dgr_a: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
				var has_robe_equipped_a: bool = is_instance_valid(my_emperor) and get_unit_artifact_name(match_host, my_emperor) == "Prickly Robe"
				var has_robe_any: bool = has_robe_equipped_a or (bot_p_a != null and has_card_in_hand_by_id(bot_p_a, "Prickly Robe"))
				var has_daitya_any: bool = bot_p_a != null and has_card_in_hand_by_id(bot_p_a, "Daitya")
				var my_hero_count_a: int = 0
				for u in my_units:
					if not u.is_emperor_card and not u.is_face_down:
						my_hero_count_a += 1
				if has_robe_any and not (has_robe_equipped_a and has_daitya_any) and not in_dgr_a and my_hero_count_a >= 1:
					return {"bonus": -get_policy_weight("otk_piece_hold_priority", 14.0), "targets": [], "hold_face_up": true}
				if in_dgr_a or my_hero_count_a == 0:
					return {"bonus": 16.0 if deck_archetype == "otk_combo" else 8.0, "targets": [], "hold_face_up": false}
			return {"bonus": 4.0, "targets": [], "hold_face_up": false}

		"Ljubi":
			var best_adj_val: float = 0.0
			for slot_node in get_all_board_slots(match_host):
				if slot_node.is_occupied:
					continue
				var adj_val: float = 0.0
				for adj_slot in match_host.card_manager.placement.get_adjacent_slots(slot_node):
					if adj_slot.is_occupied and is_instance_valid(adj_slot.card_in_slot):
						var au := adj_slot.card_in_slot as BaseCard
						if au.get_owner_player_id() == bot_player_id and not au.is_face_down and au.card_type_enum == GameConstantsScript.CardType.HERO:
							adj_val += 8.5 if status_sys.can_unit_attack(au) else 5.5
				best_adj_val = maxf(best_adj_val, adj_val)
			return {"bonus": best_adj_val - (8.0 if best_adj_val <= 0.0 else 0.0), "targets": [], "hold_face_up": false}

		"Kuvalayapida":
			var best_kuv_val: float = -4.0
			for slot_node in get_all_board_slots(match_host):
				if slot_node.is_occupied:
					continue
				var kuv_val: float = 0.0
				for adj_slot in match_host.card_manager.placement.get_adjacent_slots(slot_node):
					if adj_slot.is_occupied and is_instance_valid(adj_slot.card_in_slot):
						var eu := adj_slot.card_in_slot as BaseCard
						if eu.get_owner_player_id() == enemy_id and not eu.is_face_down and eu.card_type_enum == GameConstantsScript.CardType.HERO:
							var self_dmg: int = maxi(0, eu.current_attack)
							if self_dmg >= eu.current_health and not status_sys.has_status(eu, GameConstantsScript.StatusType.SACRED_SHIELD):
								kuv_val += 12.0 + evaluate_unit_value(match_host, eu) * 1.1
							else:
								kuv_val += float(self_dmg) * 2.2
				best_kuv_val = maxf(best_kuv_val, kuv_val)
			return {"bonus": best_kuv_val, "targets": [], "hold_face_up": false}

		"Erge":
			var erge_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Erge")
			if erge_lethal and is_instance_valid(enemy_emperor) and valid_candidates.has(enemy_emperor):
				var erge_bonus: float = 2220.0 if bool(current_lethal_plan.get("pop_shield_with_erge", false)) else 2005.0
				return {"bonus": erge_bonus, "targets": [enemy_emperor.name], "hold_face_up": false}
			var best_target: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() != enemy_id:
					continue
				var s := score_spell_damage_target(match_host, u, 2)
				if s > best_s:
					best_s = s
					best_target = u
			if best_target != null:
				return {"bonus": best_s * (0.95 if is_aggro_archetype() else 0.78), "targets": [best_target.name], "hold_face_up": false}
			return {"bonus": -1.0, "targets": [], "hold_face_up": false}

		"Vodnik":
			var bot_player: Player = match_host.get_player_by_id(bot_player_id)
			var has_befana_combo: bool = (
				difficulty >= Difficulty.INTERMEDIATE
				and bot_player != null
				and bot_player.current_ap >= 8
				and has_card_in_hand_by_id(bot_player, "Befana")
			)
			var best_enemy_target: BaseCard = null
			var best_enemy_s: float = -10.0
			var has_any_enemy_fu_hero_v: bool = false
			for enemy_u_v in enemy_units:
				if not enemy_u_v.is_emperor_card and not enemy_u_v.is_face_down and enemy_u_v.card_type_enum == GameConstantsScript.CardType.HERO:
					has_any_enemy_fu_hero_v = true
					break
			var best_ally_target: BaseCard = null
			var best_ally_s: float = -10.0
			for cand in valid_candidates:
				var e := cand as BaseCard
				if e.is_emperor_card:
					continue
				var e_key: String = e.get_database_key()
				if e.get_owner_player_id() == enemy_id:
					var has_buffs: bool = (e.current_attack > e.base_attack) or (e.current_health > e.base_health)
					var has_artifact: bool = (e.equipped_artifact != null)
					var has_taunt_or_shield: bool = status_sys.has_status(e, GameConstantsScript.StatusType.TAUNT) or status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD)
					var is_befana_kill: bool = has_befana_combo and e.base_cost <= 4
					var is_dangerous_battlecry: bool = BotCardTaggerScript.is_dangerous_battlecry_unit(e_key)
					# NEVER reset an unbuffed enemy Battlecry unit (e.g. Manibhadra, Nintu, Ereshkigal, Diti) without a same-turn Befana kill!
					# Doing so hands the opponent a free 1-AP re-trigger of their Battlecry plus an immediate attack on flip-up!
					if is_dangerous_battlecry and not is_befana_kill and not has_buffs and not has_artifact and not has_taunt_or_shield:
						continue
					var s: float = evaluate_unit_value(match_host, e) * 1.1
					if has_taunt_or_shield:
						s += 7.0
					if e_key == "Pani":
						s += 12.0 # Setting Pani face-down disables her pre-combat AoE board wipe!
					elif e_key == "Kala":
						s += 10.0 # Setting Kala face-down disables her pre-combat HP reflect!
					if has_artifact:
						s += 6.5
					if has_buffs:
						s += 7.5
					if is_dangerous_battlecry and not is_befana_kill:
						s -= 8.0
					if is_befana_kill:
						s += 18.0 # Setup guaranteed Vodnik -> Befana kill!
					if s > best_enemy_s:
						best_enemy_s = s
						best_enemy_target = e
				elif e.get_owner_player_id() == bot_player_id and e_key != "Vodnik":
					if (e_key in ["Jarri", "Elel", "Dera Buranka", "Agas", "Blacksmith: Engel", "Hinoenma", "Alaksmi", "Kubera"]) and not status_sys.has_status(e, GameConstantsScript.StatusType.SILENCED):
						continue
					if status_sys.has_status(e, GameConstantsScript.StatusType.TAUNT) or status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD):
						continue
					if e.equipped_artifact != null:
						continue
					var missing_hp: int = maxi(0, e.base_health - e.current_health)
					var is_hard_cursed: bool = status_sys.has_status(e, GameConstantsScript.StatusType.PARALYZED) or status_sys.has_status(e, GameConstantsScript.StatusType.SLUMBER)
					var is_soft_cursed: bool = status_sys.has_status(e, GameConstantsScript.StatusType.BLINDNESS) or status_sys.has_status(e, GameConstantsScript.StatusType.GROUNDED)
					var was_summoned_this_turn: bool = summoned_unit_names_this_turn.has(str(e.name))
					if was_summoned_this_turn and e_key != "Ereshkigal" and not is_hard_cursed and not is_soft_cursed and missing_hp < 2:
						continue
					var nintu_heal_ready: bool = e_key == "Nintu" and is_instance_valid(my_emperor) and (my_emperor.max_health - my_emperor.current_health) >= 3
					var is_reusable_bc: bool = ((not was_summoned_this_turn) or e_key == "Ereshkigal") and (BotCardTaggerScript.is_reusable_battlecry_ally(e_key) or nintu_heal_ready) and not status_sys.can_unit_attack(e)
					if has_any_enemy_fu_hero_v:
						if not is_hard_cursed and missing_hp < 3:
							continue
					elif not is_hard_cursed and not is_soft_cursed and missing_hp < 2 and not is_reusable_bc:
						continue
					var ally_s: float = 0.0
					if is_hard_cursed:
						ally_s += 10.5
					elif is_soft_cursed:
						ally_s += 6.5
					if missing_hp >= 2:
						ally_s += float(missing_hp) * 2.4
					if is_reusable_bc and not has_any_enemy_fu_hero_v:
						ally_s += 7.5
					if (BotCardTaggerScript.is_reusable_battlecry_ally(e_key) or nintu_heal_ready) and not has_any_enemy_fu_hero_v:
						ally_s += 3.0
					if has_any_enemy_fu_hero_v:
						ally_s -= 12.0
					if e.current_attack > e.base_attack:
						ally_s -= float(e.current_attack - e.base_attack) * 2.5
					if status_sys.can_unit_attack(e) and not is_hard_cursed:
						ally_s -= 6.0
					if ally_s > best_ally_s:
						best_ally_s = ally_s
						best_ally_target = e
			if best_enemy_target != null and best_enemy_s >= 7.0:
				return {"bonus": best_enemy_s * 0.7, "targets": [best_enemy_target.name], "hold_face_up": false}
			if best_ally_target != null and best_ally_s >= 7.0:
				return {"bonus": best_ally_s * 0.7, "targets": [best_ally_target.name], "hold_face_up": false}
			# No worthwhile Vodnik reset target — hold face-up Battlecry or Set face-down as a 5/4 blocker!
			return {"bonus": -8.0, "targets": [], "hold_face_up": true}

		"Befana":
			var best_set: BaseCard = null
			var best_s: float = -10.0
			var open_around_emp_bef: int = 0
			if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot):
				for slot_bef in get_all_board_slots(match_host):
					if not slot_bef.is_occupied and calculate_grid_distance(slot_bef, my_emperor.card_is_in_slot) <= 2:
						open_around_emp_bef += 1
			var is_caged_bef: bool = is_instance_valid(my_emperor) and open_around_emp_bef <= 2
			var bot_p_bef: Player = match_host.get_player_by_id(bot_player_id)
			var enemy_p_bef: Player = match_host.get_player_by_id(enemy_id)
			var enemy_max_ap_bef: int = enemy_p_bef.max_ap if enemy_p_bef != null else int(match_host.game_round)
			var my_fu_heroes_bef: int = 0
			for my_u_b in my_units:
				if not my_u_b.is_emperor_card and not my_u_b.is_face_down and my_u_b.card_type_enum == GameConstantsScript.CardType.HERO:
					my_fu_heroes_bef += 1
			var enemy_fu_heroes_bef: int = 0
			for en_u_b in enemy_units:
				if not en_u_b.is_emperor_card and not en_u_b.is_face_down and en_u_b.card_type_enum == GameConstantsScript.CardType.HERO:
					enemy_fu_heroes_bef += 1
			var my_hand_bef: int = bot_p_bef.hand_cards.size() if bot_p_bef != null else 0
			var enemy_hand_bef: int = enemy_p_bef.hand_cards.size() if enemy_p_bef != null else 0
			var ahead_on_board_or_cards_bef: bool = (my_fu_heroes_bef >= enemy_fu_heroes_bef + 2) or (my_hand_bef >= enemy_hand_bef + 2)
			var any_enemy_fd_bef: bool = false
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() != enemy_id or not u.is_face_down:
					continue
				any_enemy_fd_bef = true
				var is_near_emp_bef: bool = is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot) and is_instance_valid(u.card_is_in_slot) and calculate_grid_distance(u.card_is_in_slot, my_emperor.card_is_in_slot) <= 2
				var low_hp_adj_bef: bool = is_instance_valid(my_emperor) and my_emperor.current_health <= 10 and is_instance_valid(my_emperor.card_is_in_slot) and is_instance_valid(u.card_is_in_slot) and calculate_grid_distance(u.card_is_in_slot, my_emperor.card_is_in_slot) <= 1
				var pressure_forces_gamble: bool = (is_caged_bef and is_near_emp_bef) or low_hp_adj_bef
				var s: float = 10.5
				if difficulty >= Difficulty.INTERMEDIATE and known_set_card_costs.has(str(u.name)):
					var known_cost: int = int(known_set_card_costs[str(u.name)])
					if known_cost <= 4:
						s = 24.0 # Guaranteed kill + 5/4 body from Vodnik+Befana combo!
					elif pressure_forces_gamble and not (u.get_database_key() in ["Pani", "Kala"]):
						s = 9.0 # Worth sacrificing Befana to crack a high-cost Set cage!
					else:
						continue # Never suicide Befana into a known 5+ cost unit!
				else:
					# Blind Befana into T4+/high-AP Set card: only gamble when ahead on board/cards or forced by cage/lethal pressure
					if enemy_max_ap_bef >= 5 or int(match_host.game_round) >= 5:
						s = 6.5 if (pressure_forces_gamble or ahead_on_board_or_cards_bef) else -7.0
					elif enemy_max_ap_bef >= 4 or int(match_host.game_round) >= 4:
						s = 8.5 if (pressure_forces_gamble or ahead_on_board_or_cards_bef) else -2.5
				if is_caged_bef and is_near_emp_bef and s > 0.0:
					s += 8.0
				if s > best_s:
					best_s = s
					best_set = u
			if best_set != null and best_s > 0.0:
				return {"bonus": best_s, "targets": [best_set.name], "hold_face_up": false}
			if any_enemy_fd_bef:
				return {"bonus": -8.0, "targets": [], "hold_face_up": true}
			# Never play Befana face-up if an allied Set card is the only face-down target on board!
			for cand_ally in valid_candidates:
				var ally_u := cand_ally as BaseCard
				if is_instance_valid(ally_u) and ally_u.get_owner_player_id() == bot_player_id and ally_u.is_face_down:
					return {"bonus": -25.0, "targets": [], "hold_face_up": true}
			return {"bonus": 0.5, "targets": [], "hold_face_up": false}

		"Heros":
			var highest_cost: int = -1
			var all_heroes: Array[BaseCard] = []
			for u in get_board_units(match_host, 0):
				if u.is_face_down or u.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				all_heroes.append(u)
				var u_cost: int = u.base_cost
				if u_cost > highest_cost:
					highest_cost = u_cost
			if highest_cost < 0:
				return {"bonus": -20.0, "targets": [], "hold_face_up": false}
			var any_ally_tied: bool = false
			var highest_enemy_val: float = 0.0
			for u in all_heroes:
				if u.base_cost == highest_cost:
					if u.get_owner_player_id() == bot_player_id:
						any_ally_tied = true
					else:
						highest_enemy_val = maxf(highest_enemy_val, evaluate_unit_value(match_host, u))
			if any_ally_tied:
				return {"bonus": -40.0, "targets": [], "hold_face_up": false}
			return {"bonus": 22.0 + highest_enemy_val * 0.9, "targets": [], "hold_face_up": false}

		"Sappo Feruso":
			var best_enemy_val: float = 0.0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					best_enemy_val = maxf(best_enemy_val, evaluate_unit_value(match_host, e))
			if best_enemy_val >= 7.0:
				return {"bonus": best_enemy_val * 1.15 - 4.0, "targets": [], "hold_face_up": false}
			# No valuable enemy hero to steal yet -> Set face-down as a 3/3 blocker instead of giving away a free 3/3!
			return {"bonus": -12.0, "targets": [], "hold_face_up": true}

		"Dice":
			var enemy_face_up_heroes: int = 0
			var one_hp_kills: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					enemy_face_up_heroes += 1
					if e.current_health <= 1 and not status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD):
						one_hp_kills += 1
			if enemy_face_up_heroes <= 0:
				return {"bonus": -8.0, "targets": [], "hold_face_up": true}
			var missing_emp_hp: int = maxi(0, my_emperor.max_health - my_emperor.current_health) if is_instance_valid(my_emperor) else 0
			var heal_val: float = float(mini(enemy_face_up_heroes, missing_emp_hp)) * 2.4
			return {"bonus": float(enemy_face_up_heroes) * 3.8 + float(one_hp_kills) * 5.5 + heal_val, "targets": [], "hold_face_up": false}

		"Leviathan":
			# Avoid feeding enemy LP Curse-benefit units (Satan, Sion, Nisroch, Dumuzid, Ashmodai) in LP mirrors!
			var enemy_curse_beneficiaries: int = 0
			var enemy_regular_heroes: int = 0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO:
					if BotCardTaggerScript.is_curse_benefit_unit(e.get_database_key()):
						enemy_curse_beneficiaries += 1
					else:
						enemy_regular_heroes += 1
			if enemy_curse_beneficiaries > 0 and enemy_regular_heroes <= enemy_curse_beneficiaries:
				return {"bonus": -10.0, "targets": [], "hold_face_up": true}
			return {"bonus": 5.5 + float(mini(enemy_regular_heroes, 3)) * 2.0, "targets": [], "hold_face_up": false}

		"Lamastu":
			var best_ally: BaseCard = null
			var best_s: float = -10.0
			for cand in valid_candidates:
				var ally := cand as BaseCard
				if ally.get_owner_player_id() != bot_player_id:
					continue
				var missing_hp: int = ally.max_health - ally.current_health
				if missing_hp < 2:
					continue
				var s: float = float(mini(3, missing_hp)) * (3.6 if ally.is_emperor_card else 2.2)
				if s > best_s:
					best_s = s
					best_ally = ally
			if best_ally != null:
				return {"bonus": best_s, "targets": [best_ally.name], "hold_face_up": false}
			# Avoid wasting Lamastu's battlecry on healthy allies (e.g. Kunda) or enemies!
			if bool(current_enemy_threat_info.get("is_in_danger", false)) and is_instance_valid(my_emperor) and valid_candidates.has(my_emperor):
				return {"bonus": -3.5, "targets": [my_emperor.name], "hold_face_up": false}
			return {"bonus": -10.5, "targets": [], "hold_face_up": true}

		"Nintu":
			if is_instance_valid(my_emperor):
				var missing_emp_hp: int = my_emperor.max_health - my_emperor.current_health
				if missing_emp_hp >= 3:
					return {"bonus": float(mini(4, missing_emp_hp)) * 3.2, "targets": [], "hold_face_up": false}
				if missing_emp_hp == 2:
					return {"bonus": 2.5, "targets": [], "hold_face_up": false}
			# Avoid burning Nintu's 4-HP Emperor heal at full/near-full HP when already on board or proactive plays exist!
			return {"bonus": -6.0 if my_units.size() <= 1 else -8.5, "targets": [], "hold_face_up": false}

		"Ereshkigal":
			if is_instance_valid(my_emperor):
				var heal_gain: int = my_emperor.current_health
				return {"bonus": 14.0 + float(mini(heal_gain, 16)) * 1.4, "targets": [], "hold_face_up": false}
			return {"bonus": 4.0, "targets": [], "hold_face_up": false}

		"Tawiskala":
			var bot_p: Player = match_host.get_player_by_id(bot_player_id)
			var deck_left: int = bot_p.deck_cards.size() if bot_p != null else 15
			var enemy_p_tw: Player = match_host.get_player_by_id(enemy_id)
			var enemy_deck_left: int = enemy_p_tw.deck_cards.size() if enemy_p_tw != null else 15
			var fatigue_urgency: float = 0.0
			if deck_left == 0:
				fatigue_urgency = 24.0
			elif deck_left <= 4:
				fatigue_urgency = 14.0
			elif deck_left <= 8:
				fatigue_urgency = 6.5
			# Late-deck control-mirror discipline: hold Tawiskala until deck is low unless copying a game-winning boss!
			var tawiskala_hold_thr: int = int(current_matchup_profile.get("tawiskala_hold_deck_threshold", 10))
			var hold_for_fatigue: bool = (not is_aggro_archetype()) and deck_left > tawiskala_hold_thr and (enemy_deck_left <= deck_left + 4)
			var best_copy: BaseCard = null
			var best_copy_score: float = -999.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if not is_instance_valid(u) or u.is_emperor_card or u.is_face_down:
					continue
				var u_key: String = u.get_database_key()
				var copy_val: float = float(u.base_cost) * 1.6 + float(u.base_attack + u.base_health) * 0.45
				if u_key in ["Ereshkigal", "Puadotaci", "Elel", "Indrajit", "Kuvalayapida", "Satan", "Orphidon", "Shiva", "Lucifer", "Beelzebub", "Jarri"]:
					copy_val += 9.5
				elif u_key in ["Nintu", "Belphegor", "Carvaka", "Heros", "Pani", "Kubera", "Alaksmi", "Vodnik", "Aghora", "Trijata"]:
					copy_val += 5.0
				elif u_key == "Tawiskala" and deck_left <= 5:
					copy_val += 12.0
				if copy_val > best_copy_score:
					best_copy_score = copy_val
					best_copy = u
			if best_copy != null:
				var tw_score: float = clampf(best_copy_score * 0.55, 2.0, 14.0) + fatigue_urgency
				if hold_for_fatigue and not (best_copy.get_database_key() in ["Ereshkigal", "Puadotaci", "Elel", "Satan", "Shiva", "Lucifer"]):
					tw_score -= 9.5
				return {"bonus": tw_score, "targets": [best_copy.name], "hold_face_up": false}
			# No other face-up hero yet — still worth playing if avoiding imminent deck-out (copies itself) or curving out in aggro
			if fatigue_urgency > 0.0:
				return {"bonus": fatigue_urgency, "targets": [], "hold_face_up": false}
			return {"bonus": -2.0 if not is_aggro_archetype() else 1.0, "targets": [], "hold_face_up": false}

		"Sinhika":
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				var sh_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("needs_emperor_buff_cards", []) as Array).has("Sinhika")
				if sh_lethal:
					return {"bonus": 2400.0, "targets": [], "hold_face_up": false}
				var emp_reach := can_emperor_reach_any_attack_this_turn(match_host, bot_player_id, my_emperor, enemy_units, 3)
				if bool(emp_reach["hits_emperor"]):
					var enemy_emp_protected := is_emperor_protected_from_lethal(match_host, enemy_id)
					if is_instance_valid(enemy_emperor) and not enemy_emp_protected:
						if (get_effective_attack_damage(match_host, my_emperor) + 3) >= enemy_emperor.current_health and not status_sys.has_status(enemy_emperor, GameConstantsScript.StatusType.SACRED_SHIELD):
							return {"bonus": 2390.0, "targets": [], "hold_face_up": false}
						return {"bonus": 42.0 if is_aggro_archetype() else 30.0, "targets": [], "hold_face_up": false}
				if bool(emp_reach["profitable_attack"]):
					return {"bonus": 32.0 if is_aggro_archetype() else 22.0, "targets": [], "hold_face_up": false}
			# Never waste Sinhika's 1-turn +3 Emperor ATK buff when the Emperor cannot profitably attack this turn!
			return {"bonus": -12.0, "targets": [], "hold_face_up": true}

		"Camazotz":
			var ready_allies: int = 0
			for ally in my_units:
				if not ally.is_face_down and ally.card_type_enum == GameConstantsScript.CardType.HERO and status_sys.can_unit_attack(ally):
					ready_allies += 1
			if ready_allies >= 2:
				return {"bonus": 28.0 + float(ready_allies) * 4.5, "targets": [], "hold_face_up": false}
			if ready_allies == 1:
				return {"bonus": 12.0, "targets": [], "hold_face_up": false}
			return {"bonus": 3.0, "targets": [], "hold_face_up": false}

		"Jall":
			var jall_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has("Jall")
			if jall_lethal and is_instance_valid(enemy_emperor) and valid_candidates.has(enemy_emperor):
				return {"bonus": 2002.0, "targets": [enemy_emperor.name], "hold_face_up": false}
			var best_jall_target: BaseCard = null
			var best_jall_s: float = -10.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if u.get_owner_player_id() != enemy_id:
					continue
				var s := score_spell_damage_target(match_host, u, 1)
				if s > best_jall_s:
					best_jall_s = s
					best_jall_target = u
			if best_jall_target != null:
				return {"bonus": best_jall_s * 0.85, "targets": [best_jall_target.name], "hold_face_up": false}
			return {"bonus": 0.5, "targets": [], "hold_face_up": false}

		"Dullahan":
			var enemies_within_2: int = 0
			for e in enemy_units:
				if not e.is_face_down and is_instance_valid(e.card_is_in_slot):
					enemies_within_2 += 1
			return {"bonus": 8.0 + float(mini(enemies_within_2, 3)) * 3.0, "targets": [], "hold_face_up": false}

		"Manibhadra":
			var mani_bonus: float = 11.0
			if is_instance_valid(my_emperor) and status_sys.can_unit_attack(my_emperor):
				mani_bonus += 16.0
			return {"bonus": mani_bonus, "targets": [], "hold_face_up": false}

		"Zu":
			var zu_bonus: float = 10.0
			for e in enemy_units:
				if not e.is_face_down:
					if status_sys.has_status(e, GameConstantsScript.StatusType.TAUNT) or status_sys.has_status(e, GameConstantsScript.StatusType.SACRED_SHIELD) or status_sys.has_status(e, GameConstantsScript.StatusType.INVISIBILITY):
						zu_bonus += 6.0
			if is_instance_valid(enemy_emperor) and enemy_emperor.get_database_key() == "Emperor of Lost Paradise":
				zu_bonus += 4.5
			return {"bonus": zu_bonus, "targets": [], "hold_face_up": false}

		"Vanth":
			var ally_hero_count: int = 0
			for a in my_units:
				if not a.is_face_down and a.card_type_enum == GameConstantsScript.CardType.HERO:
					ally_hero_count += 1
			return {"bonus": 14.0 if ally_hero_count >= 3 else -6.0, "targets": [], "hold_face_up": false}

		"Jarri":
			var jarri_bonus: float = 4.0 if my_units.size() >= 2 else 0.0
			for e in enemy_units:
				if not e.is_face_down and e.card_type_enum == GameConstantsScript.CardType.HERO and e.current_health <= 2:
					jarri_bonus += 2.0
			return {"bonus": jarri_bonus, "targets": [], "hold_face_up": false}

		"Jahi":
			var has_ally_hero: bool = false
			for a in my_units:
				if not a.is_face_down and a.card_type_enum == GameConstantsScript.CardType.HERO:
					has_ally_hero = true
					break
			return {"bonus": 6.0 if has_ally_hero else 0.0, "targets": [], "hold_face_up": false}

		"Beng", "Aesma", "Eratemu":
			var charge_lethal: bool = bool(current_lethal_plan.get("is_lethal", false)) and (current_lethal_plan.get("burn_cards", []) as Array).has(card_id)
			if charge_lethal:
				return {"bonus": 2010.0, "targets": [], "hold_face_up": false}
			var charge_bonus: float = 4.0
			var bot_player: Player = match_host.get_player_by_id(bot_player_id)
			# Aesma excels at disrupting enemy face-down Set cards immediately via Charge (COMBAT_REVEAL cancels On-Faceup/Battlecry!)
			if card_id == "Aesma":
				for e in enemy_units:
					if e.is_face_down and is_instance_valid(e.card_is_in_slot):
						var high_set_ae: Dictionary = evaluate_isolated_high_cost_set_threat_live(match_host, bot_player_id, e)
						var ae_set_val: float = 14.5
						if bool(high_set_ae.get("is_threat", false)):
							ae_set_val = 34.0 if bool(high_set_ae.get("grounded_blocker_nearby", false)) else 26.0
						for slot_node in get_all_board_slots(match_host):
							if not slot_node.is_occupied and calculate_grid_distance(slot_node, e.card_is_in_slot) == 1:
								if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
									charge_bonus = maxf(charge_bonus, ae_set_val)
									break
			if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot) and not is_emperor_protected_from_lethal(match_host, enemy_id):
				for slot_node in get_all_board_slots(match_host):
					if not slot_node.is_occupied and calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) == 1:
						if match_host.action_validator.validate_play_card(bot_player, hand_card, slot_node) == GameConstantsScript.PlacementReply.SUCCESS:
							charge_bonus = maxf(charge_bonus, 16.0 if is_aggro_archetype() else 12.0)
							break
			return {"bonus": charge_bonus, "targets": [], "hold_face_up": false}

		"Bhuta", "Danava":
			var emp_danger: float = 4.5
			if is_instance_valid(my_emperor) and my_emperor.current_health <= 12:
				emp_danger += 6.5
			if enemy_units.size() >= 2:
				emp_danger += 3.5
			return {"bonus": emp_danger, "targets": [], "hold_face_up": false}

		"Irad":
			var face_up_enemies: int = 0
			for e in enemy_units:
				if not e.is_face_down:
					face_up_enemies += 1
			return {"bonus": 4.0 if face_up_enemies > 0 else 0.0, "targets": [], "hold_face_up": false}

		"Grendel":
			var my_emp_hp_gr: int = my_emperor.current_health if is_instance_valid(my_emperor) else 20
			var bot_p_gr: Player = match_host.get_player_by_id(bot_player_id)
			var has_transform_or_strip_gr: bool = false
			if bot_p_gr != null:
				for hc_gr in bot_p_gr.hand_cards:
					if not is_instance_valid(hc_gr):
						continue
					var hc_key_gr: String = hc_gr.get_database_key()
					if hc_key_gr in ["Mutating Poison", "Chonchon"]:
						var eff_c_gr: int = match_host.effect_manager.get_effective_card_cost(bot_player_id, hc_gr.card_data, hc_gr.current_cost)
						if eff_c_gr <= bot_p_gr.current_ap:
							has_transform_or_strip_gr = true
							break
			var best_gr_target: BaseCard = null
			var best_gr_score: float = 4.0
			var has_any_fu_hero_on_board: bool = false
			var has_non_self_lethal_enemy_target: bool = false
			for cand in valid_candidates:
				var target_unit := cand as BaseCard
				if not is_instance_valid(target_unit) or target_unit.is_emperor_card or target_unit.is_face_down or target_unit.card_type_enum != GameConstantsScript.CardType.HERO:
					continue
				has_any_fu_hero_on_board = true
				if target_unit.get_owner_player_id() != enemy_id:
					continue
				var self_damage: int = 1 + target_unit.base_cost
				if self_damage < my_emp_hp_gr:
					has_non_self_lethal_enemy_target = true
				if target_unit.base_cost <= 2 and target_unit.current_attack < 4:
					continue
				if self_damage >= my_emp_hp_gr:
					continue
				var cost_penalty_weight: float = 2.2 if my_emp_hp_gr <= 12 else 1.25
				var gr_score: float = evaluate_unit_value(match_host, target_unit) - float(self_damage) * cost_penalty_weight
				if (target_unit.get_database_key() in ["Sabina", "Yo Kotsu"]) and target_unit.current_attack < 6 and not status_sys.has_status(target_unit, GameConstantsScript.StatusType.TAUNT):
					var has_combat_trade_gr: bool = false
					for ally_gr in my_units:
						if ally_gr.is_emperor_card or ally_gr.is_face_down or not status_sys.can_unit_attack(ally_gr):
							continue
						if get_effective_attack_damage(match_host, ally_gr) >= target_unit.current_health:
							if match_host.action_validator.validate_attack(bot_p_gr, ally_gr, target_unit) or (can_unit_attack_target_after_move(match_host, bot_player_id, ally_gr, target_unit) != &""):
								has_combat_trade_gr = true
								break
					if has_transform_or_strip_gr or has_combat_trade_gr:
						continue
					gr_score -= 12.0
				if gr_score > best_gr_score:
					best_gr_score = gr_score
					best_gr_target = target_unit
			if best_gr_target != null:
				return {"bonus": best_gr_score, "targets": [best_gr_target.name], "hold_face_up": false, "allow_grendel_set": false}
			if has_any_fu_hero_on_board:
				# Never play Grendel face-up when it would be forced to execute an allied Hero or bad target!
				# Only allow Setting Grendel face-down if every legal enemy target would self-lethal our Emperor or zero legal enemy targets exist.
				return {"bonus": -40.0, "targets": [], "hold_face_up": true, "allow_grendel_set": not has_non_self_lethal_enemy_target}
			# Completely empty Hero board: playing Grendel first (no target = 0 self-damage) is safe!
			return {"bonus": -1.5, "targets": [], "hold_face_up": false, "allow_grendel_set": false}

		"Legba":
			var my_emp_hp_lg: int = my_emperor.current_health if is_instance_valid(my_emperor) else 20
			var total_taunts: int = 0
			var legba_score: float = 0.0
			for enemy_unit in enemy_units:
				if not enemy_unit.is_face_down and status_sys.has_status(enemy_unit, GameConstantsScript.StatusType.TAUNT):
					total_taunts += 1
					legba_score += 14.0
			for ally_unit in my_units:
				if not ally_unit.is_face_down and status_sys.has_status(ally_unit, GameConstantsScript.StatusType.TAUNT):
					total_taunts += 1
					legba_score += 6.5 if my_emp_hp_lg >= 11 else -8.0
			return {"bonus": legba_score if total_taunts > 0 else -8.0, "targets": [], "hold_face_up": false}

		"Drud":
			var best_dr_target: BaseCard = null
			var best_dr_score: float = -1.0
			for cand in valid_candidates:
				var target_unit := cand as BaseCard
				if not is_instance_valid(target_unit) or target_unit.get_owner_player_id() != enemy_id or not target_unit.is_face_down:
					continue
				var dr_score: float = 10.0
				if known_set_card_costs.has(str(target_unit.name)):
					dr_score += float(int(known_set_card_costs[str(target_unit.name)])) * 1.5
				if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot) and is_instance_valid(target_unit.card_is_in_slot):
					if calculate_grid_distance(target_unit.card_is_in_slot, my_emperor.card_is_in_slot) <= 2:
						dr_score += 5.0
				if dr_score > best_dr_score:
					best_dr_score = dr_score
					best_dr_target = target_unit
			if best_dr_target != null:
				return {"bonus": 11.0, "targets": [best_dr_target.name], "hold_face_up": false}
			return {"bonus": -2.0, "targets": [], "hold_face_up": false}

		"Sta Au", "Drug":
			var best_sf_target: BaseCard = null
			var best_sf_score: float = -1.0
			for cand in valid_candidates:
				var target_unit := cand as BaseCard
				if not is_instance_valid(target_unit) or target_unit.get_owner_player_id() != enemy_id or not target_unit.is_face_down:
					continue
				if get_public_known_unit_id(target_unit, bot_player_id) in ["Pani", "Kala"]:
					continue
				var sf_score: float = 10.0
				if known_set_card_costs.has(str(target_unit.name)):
					sf_score += float(int(known_set_card_costs[str(target_unit.name)]))
				if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot) and is_instance_valid(target_unit.card_is_in_slot):
					if calculate_grid_distance(target_unit.card_is_in_slot, my_emperor.card_is_in_slot) <= 2:
						sf_score += 4.0
				if sf_score > best_sf_score:
					best_sf_score = sf_score
					best_sf_target = target_unit
			if best_sf_target != null:
				return {"bonus": 10.0, "targets": [best_sf_target.name], "hold_face_up": false}
			return {"bonus": -2.0, "targets": [], "hold_face_up": false}

		"Dera Buranka":
			var bot_p_db: Player = match_host.get_player_by_id(bot_player_id)
			var enemy_p_db: Player = match_host.get_player_by_id(enemy_id)
			var own_playable_spells: int = 0
			if bot_p_db != null:
				for own_card in bot_p_db.hand_cards:
					if is_instance_valid(own_card) and own_card.card_type_enum == GameConstantsScript.CardType.SPELL:
						if own_card.current_cost <= bot_p_db.max_ap + 1:
							own_playable_spells += 1
			var enemy_is_lp_db: bool = is_instance_valid(enemy_emperor) and enemy_emperor.get_database_key() == "Emperor of Lost Paradise"
			var enemy_hand_db: int = enemy_p_db.hand_cards.size() if enemy_p_db != null else 0
			var enemy_next_ap_db: int = mini(10, (enemy_p_db.max_ap + 1) if enemy_p_db != null else 0)
			var disrupt_mult_db: float = float(current_matchup_profile.get("disruption_urgency_mult", 1.0))
			if own_playable_spells == 0 and enemy_hand_db >= 2 and enemy_next_ap_db >= 4:
				return {"bonus": (13.0 + (3.5 if enemy_is_lp_db else 0.0)) * disrupt_mult_db, "targets": [], "hold_face_up": false}
			if own_playable_spells == 0 and enemy_hand_db >= 2:
				return {"bonus": 9.5 + (3.0 if enemy_is_lp_db else 0.0), "targets": [], "hold_face_up": false}
			if own_playable_spells == 1 and enemy_hand_db >= 3 and enemy_next_ap_db >= 5:
				return {"bonus": 6.5 * disrupt_mult_db, "targets": [], "hold_face_up": false}
			if own_playable_spells >= 2:
				return {"bonus": -5.5, "targets": [], "hold_face_up": false}
			return {"bonus": 3.0, "targets": [], "hold_face_up": false}

		"Agas":
			var enemy_fd_count_ag: int = 0
			for enemy_unit in enemy_units:
				if enemy_unit.is_face_down:
					enemy_fd_count_ag += 1
			var enemy_is_lp_ag: bool = is_instance_valid(enemy_emperor) and enemy_emperor.get_database_key() == "Emperor of Lost Paradise"
			if enemy_is_lp_ag or enemy_fd_count_ag >= 1:
				return {"bonus": 7.5, "targets": [], "hold_face_up": false}
			return {"bonus": 2.5, "targets": [], "hold_face_up": false}

		_:
			return evaluate_generic_tagged_battlecry(match_host, bot_player_id, hand_card, mode, valid_candidates)


func evaluate_generic_tagged_battlecry(
	match_host: Node,
	bot_player_id: int,
	hand_card: BaseCard,
	mode: String,
	valid_candidates: Array
) -> Dictionary:
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system

	var card_id: String = hand_card.get_database_key()
	var profile: Dictionary = BotCardTaggerScript.get_profile(hand_card.card_data) if hand_card.card_data != null else BotCardTaggerScript.get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	var emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)

	# 1. Force-attack battlecry (e.g. Nurarihyon: all allied Yo Kotsu attack target)
	if bool(profile.get("is_force_attack", false)):
		var tok_atk_total: int = 0
		var tok_cnt: int = 0
		for ally in my_units:
			if not ally.is_face_down and ally.get_database_key() == "Yo Kotsu":
				tok_cnt += 1
				tok_atk_total += maxi(0, get_effective_attack_damage(match_host, ally))
		if tok_cnt <= 0 or valid_candidates.is_empty():
			return {"bonus": -10.0, "targets": [], "hold_face_up": true}
		var best_target: BaseCard = null
		var best_score: float = -10.0
		for cand in valid_candidates:
			var enemy := cand as BaseCard
			if not is_instance_valid(enemy) or enemy.get_owner_player_id() != enemy_id:
				continue
			if enemy.is_emperor_card:
				if not emp_protected and not status_sys.has_status(enemy, GameConstantsScript.StatusType.SACRED_SHIELD) and tok_atk_total >= enemy.current_health:
					return {"bonus": 2250.0, "targets": [enemy.name], "hold_face_up": false}
				var s_emp: float = float(tok_atk_total) * (4.2 if is_aggro_archetype() else 2.6)
				if s_emp > best_score:
					best_score = s_emp
					best_target = enemy
			else:
				var s_u: float = evaluate_unit_value(match_host, enemy) + (11.0 if tok_atk_total >= enemy.current_health else 0.0)
				if s_u > best_score:
					best_score = s_u
					best_target = enemy
		if best_target != null:
			return {"bonus": best_score, "targets": [best_target.name], "hold_face_up": false}
		return {"bonus": -6.0, "targets": [], "hold_face_up": true}

	# 2. Set-HP-low battlecry (e.g. Enma: set_hp(t, 1))
	if bool(profile.get("is_set_hp_low", false)):
		var best_target: BaseCard = null
		var best_score: float = 0.0
		for cand in valid_candidates:
			var enemy := cand as BaseCard
			if not is_instance_valid(enemy) or enemy.get_owner_player_id() != enemy_id or enemy.is_emperor_card:
				continue
			if enemy.current_health >= 3:
				var s: float = float(enemy.current_health - 1) * 3.4 + evaluate_unit_value(match_host, enemy) * 0.45
				if s > best_score:
					best_score = s
					best_target = enemy
		if best_target != null:
			return {"bonus": best_score, "targets": [best_target.name], "hold_face_up": false}
		return {"bonus": -5.0, "targets": [], "hold_face_up": true}

	# 3. Ally transform battlecry (e.g. Nure Onna: transform Yo Kotsu -> Goriki Oni)
	if bool(profile.get("is_transform_ally", false)):
		var best_ally: BaseCard = null
		var best_score: float = -1.0
		for cand in valid_candidates:
			var ally := cand as BaseCard
			if not is_instance_valid(ally) or ally.get_owner_player_id() != bot_player_id:
				continue
			var s: float = 16.0 - evaluate_unit_value(match_host, ally)
			if not ally.can_perform_action(BaseCard.ActionType.ATTACK):
				s += 3.0 # Prefer upgrading a token that already attacked this turn!
			if s > best_score:
				best_score = s
				best_ally = ally
		if best_ally != null:
			return {"bonus": best_score, "targets": [best_ally.name], "hold_face_up": false}
		return {"bonus": -10.0, "targets": [], "hold_face_up": true}

	# 4. Permanent token buff (e.g. Hinoenma)
	if (tags & BotCardTaggerScript.TAG_TOKEN_BUFF) != 0:
		var tok_cnt: int = 0
		for ally in my_units:
			if not ally.is_face_down and ally.get_database_key() == "Yo Kotsu":
				tok_cnt += 1
		return {"bonus": 12.0 + float(tok_cnt) * 3.0, "targets": [], "hold_face_up": false}

	# 5. Deathrattle copy/grant battlecry (e.g. Kurozuka)
	if bool(profile.get("is_grant_deathrattle", false)):
		if mode != "none" and not valid_candidates.is_empty():
			var best_dr: BaseCard = null
			var best_dr_score: float = -1.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if not is_instance_valid(u):
					continue
				var s: float = 7.0 + float(u.base_cost) * 1.2
				if s > best_dr_score:
					best_dr_score = s
					best_dr = u
			if best_dr != null:
				return {"bonus": best_dr_score, "targets": [best_dr.name], "hold_face_up": false}
		return {"bonus": -3.0, "targets": [], "hold_face_up": false}

	# 6. Untargeted token summon or draw battlecries (e.g. Umibozu, Oitekebori)
	if mode == "none":
		var bonus_val: float = 0.0
		if (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
			bonus_val += 6.5
		if (tags & BotCardTaggerScript.TAG_DRAW) != 0:
			bonus_val += float(maxi(1, int(profile.get("draw_amount", 1)))) * 4.0
		if (tags & BotCardTaggerScript.TAG_TIMED_PLOY) != 0:
			bonus_val += 7.5
		return {"bonus": bonus_val, "targets": [], "hold_face_up": false}

	# 7. Generic targeted Battlecry fallback (damage / hard removal / ally buff / heal)
	if not valid_candidates.is_empty():
		var target_team: String = str(profile.get("target_team", "enemy"))
		if target_team == "ally":
			var best_a: BaseCard = null
			var best_a_val: float = -1.0
			for cand in valid_candidates:
				var u := cand as BaseCard
				if is_instance_valid(u) and u.get_owner_player_id() == bot_player_id:
					var v: float = evaluate_unit_value(match_host, u)
					if v > best_a_val:
						best_a_val = v
						best_a = u
			if best_a != null:
				return {"bonus": 5.0, "targets": [best_a.name], "hold_face_up": false}
		var best_enemy: BaseCard = null
		var best_val: float = -1.0
		var dmg_val: int = int(profile.get("damage_amount", 0))
		var is_hard_rem_bc: bool = (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0
		var is_dmg_bc: bool = dmg_val > 0 or (tags & BotCardTaggerScript.TAG_DAMAGE_REMOVAL) != 0
		for cand in valid_candidates:
			var u := cand as BaseCard
			if is_instance_valid(u) and u.get_owner_player_id() == enemy_id:
				if is_hard_rem_bc and is_immune_to_destroy(match_host, u):
					continue
				if is_dmg_bc and not is_hard_rem_bc and is_immune_to_damage(match_host, u, null, false):
					continue
				var v: float = score_spell_damage_target(match_host, u, dmg_val) if dmg_val > 0 else evaluate_unit_value(match_host, u)
				if v > best_val:
					best_val = v
					best_enemy = u
		if best_enemy != null:
			return {"bonus": maxf(4.0, best_val * 0.75), "targets": [best_enemy.name], "hold_face_up": false}
		# Self-target / immunity guard: never fall back to damaging/removing a healthy ally or an immune enemy!
		var is_harmful_bc: bool = is_dmg_bc or is_hard_rem_bc
		if is_harmful_bc:
			return {"bonus": -12.0, "targets": [], "hold_face_up": true}
		return {"bonus": 1.0, "targets": [valid_candidates[0].name], "hold_face_up": false}

	return {"bonus": 0.0, "targets": [], "hold_face_up": false}


func score_unit_placement_slot(match_host: Node, bot_player_id: int, hand_card: BaseCard, slot_node: Node2D) -> float:
	var card_id: String = hand_card.get_database_key()
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var enemy_units := get_board_units(match_host, enemy_id)

	var score: float = 0.0
	var is_defender: bool = BotCardTaggerScript.is_defender_unit(card_id) or (hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.TAUNT))
	var is_backline: bool = BotCardTaggerScript.is_backline_engine(card_id) or hand_card.base_attack_range >= 2
	var is_charge: bool = hand_card.card_data != null and hand_card.card_data.innate_statuses.has(GameConstantsScript.StatusType.CHARGE)

	var dist_to_my_emp: int = calculate_grid_distance(slot_node, my_emperor.card_is_in_slot) if (is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot)) else 2
	var dist_to_enemy_emp: int = calculate_grid_distance(slot_node, enemy_emperor.card_is_in_slot) if (is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot)) else 3

	var min_dist_to_enemy: int = 6
	var adjacent_enemy_count: int = 0
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		var d := calculate_grid_distance(slot_node, enemy.card_is_in_slot)
		min_dist_to_enemy = mini(min_dist_to_enemy, d)
		if d == 1:
			adjacent_enemy_count += 1

	if card_id == "Elel":
		# Elel buffs a random allied unit on the inner ring at turn end — prefer placing Elel on the inner ring!
		var grid_ref: Array = match_host.game_board.board_slots if match_host.game_board != null else []
		var cols: int = grid_ref.size()
		var rows: int = (grid_ref[0] as Array).size() if cols > 0 and grid_ref[0] is Array else 0
		if cols > 2 and rows > 2 and slot_node.data != null:
			var sp: Vector2i = slot_node.data.grid_position
			var is_inner: bool = sp.x > 0 and sp.x < cols - 1 and sp.y > 0 and sp.y < rows - 1
			if is_inner:
				score += 4.5
	elif hand_card.card_type_enum == GameConstantsScript.CardType.PLOY:
		# Timed Ploys (Barren Bones, Ceremony Ploy, Soul Chariot) prefer safe slots with open neighbors
		var open_adj_ploy: int = 0
		for adj_slot in match_host.card_manager.placement.get_adjacent_slots(slot_node):
			if not adj_slot.is_occupied:
				open_adj_ploy += 1
		score += float(open_adj_ploy) * 2.2
		if min_dist_to_enemy >= 2:
			score += 3.5
	if card_id == "Kuvalayapida":
		for enemy in enemy_units:
			if not enemy.is_face_down and enemy.card_type_enum == GameConstantsScript.CardType.HERO and is_instance_valid(enemy.card_is_in_slot):
				if calculate_grid_distance(slot_node, enemy.card_is_in_slot) == 1:
					var e_atk: int = maxi(0, enemy.current_attack)
					if e_atk >= enemy.current_health:
						score += 16.0 + float(enemy.base_cost) * 1.5
					else:
						score += float(e_atk) * 3.0
	if card_id == "Ljubi":
		var status_sys_lj: StatusSystem = match_host.effect_manager.status_system
		for adj_slot in match_host.card_manager.placement.get_adjacent_slots(slot_node):
			if adj_slot.is_occupied and is_instance_valid(adj_slot.card_in_slot):
				var au := adj_slot.card_in_slot as BaseCard
				if au.get_owner_player_id() == bot_player_id and not au.is_face_down and au.card_type_enum == GameConstantsScript.CardType.HERO:
					score += 8.5 if status_sys_lj.can_unit_attack(au) else 5.5

	var slot_zone: Dictionary = current_threat_zone_map.get(slot_node.data.slot_name, {})
	var zone_dmg: int = int(slot_zone.get("total_damage", 0))
	var strike_pen_w: float = get_policy_weight("enemy_strike_zone_penalty", 0.85)
	var safe_press_w: float = get_policy_weight("safe_pressure_tile_bonus", 2.2)

	if is_defender:
		# Place Taunt walls adjacent to allied Emperor and confronting enemy attackers!
		var taunt_w: float = get_policy_weight("taunt_guard_weight", 5.5)
		if dist_to_my_emp == 1:
			score += taunt_w + (10.0 if bool(current_enemy_threat_info.get("is_in_danger", false)) else 0.0)
		if adjacent_enemy_count > 0:
			score += 3.5
		if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot) and dist_to_my_emp == 1 and dist_to_enemy_emp < calculate_grid_distance(my_emperor.card_is_in_slot, enemy_emperor.card_is_in_slot) if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot) else false:
			score += get_policy_weight("lane_block_weight", 2.5)
		score += float(4 - mini(dist_to_enemy_emp, 4)) * 0.8
	elif card_id == "Camazotz":
		# Place aggro board-aura buffers in active lanes instead of stranded back corners!
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 2.4
		if is_aggro_archetype() and dist_to_enemy_emp <= 2:
			score += 4.0
		if is_slot_corner(match_host, slot_node) and dist_to_enemy_emp >= 3:
			score -= 6.5
		if zone_dmg >= hand_card.base_health:
			score -= float(zone_dmg - hand_card.base_health + 1) * strike_pen_w * 0.85
	elif is_backline:
		# Keep engines & ranged units safe away from adjacent enemies
		var back_w: float = get_policy_weight("backline_safety_weight", 2.0)
		score += float(mini(min_dist_to_enemy, 4)) * back_w
		if adjacent_enemy_count > 0:
			score -= 5.0 + back_w
		if zone_dmg >= hand_card.base_health:
			score -= float(zone_dmg) * strike_pen_w * 1.35
	elif is_charge:
		# Charge units want immediate targets in attack range — especially Enemy Emperor and 7+ AP isolated corner Set cards!
		if dist_to_enemy_emp == 1:
			score += 12.0
		if adjacent_enemy_count > 0:
			score += 8.0
		if card_id == "Aesma":
			for enemy_ch in enemy_units:
				if enemy_ch.is_face_down and is_instance_valid(enemy_ch.card_is_in_slot) and calculate_grid_distance(slot_node, enemy_ch.card_is_in_slot) == 1:
					var high_set_slot: Dictionary = evaluate_isolated_high_cost_set_threat_live(match_host, bot_player_id, enemy_ch)
					if bool(high_set_slot.get("is_threat", false)):
						score += 28.0 if bool(high_set_slot.get("grounded_blocker_nearby", false)) else 20.0
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 2.0
	else:
		# Standard tempo/bruiser units advance toward the enemy board while avoiding free death!
		score += float(5 - mini(dist_to_enemy_emp, 5)) * 1.4
		if is_aggro_archetype() and dist_to_enemy_emp == 1:
			score += 4.5
		if min_dist_to_enemy == 2 and zone_dmg < hand_card.base_health:
			score += safe_press_w # Safe aggressive pressure tile!
		elif zone_dmg >= hand_card.base_health and not (card_id in ["Kuvalayapida", "Heros", "Erge", "Daitya", "Vodnik", "Befana"]):
			score -= float(zone_dmg - hand_card.base_health + 1) * strike_pen_w * 1.15
		if is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot) and dist_to_my_emp == 1 and zone_dmg < hand_card.base_health:
			score += get_policy_weight("lane_block_weight", 2.5) * 0.6

	if card_id == "Dullahan" and dist_to_enemy_emp <= 2:
		score += 6.0

	# Flank / Pincer bonus: placing a hero on the opposite side of Enemy Emperor from our Emperor creates two-angle pressure!
	if not is_backline and is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot) and is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
		if dist_to_enemy_emp == 1 and my_emperor.card_is_in_slot.data != null and enemy_emperor.card_is_in_slot.data != null and slot_node.data != null:
			var my_e_pos: Vector2i = my_emperor.card_is_in_slot.data.grid_position
			var en_e_pos: Vector2i = enemy_emperor.card_is_in_slot.data.grid_position
			var s_pos: Vector2i = slot_node.data.grid_position
			var my_to_en: Vector2i = en_e_pos - my_e_pos
			var en_to_s: Vector2i = s_pos - en_e_pos
			if my_to_en.x * en_to_s.x + my_to_en.y * en_to_s.y >= 0:
				score += 2.2

	# Center-board preference (dynamic inner ring) for better mobility; reduced in Control mirrors,
	# and zeroed for low-impact bodies (e.g., 2/1 Aesma) in OUTVALUE Control mirrors.
	if is_slot_in_inner_ring(match_host, slot_node):
		var center_mult: float = float(current_matchup_profile.get("center_control_mult", 1.0))
		var is_outvalue_mirror: bool = int(current_matchup_profile.get("role", 0)) == BotMatchupAdvisorScript.MatchupRole.OUTVALUE
		if not (is_outvalue_mirror and hand_card.base_attack <= 2 and hand_card.base_health <= 2):
			score += get_policy_weight("center_control_weight", 0.9) * 1.4 * center_mult

	# Never block a landing tile reserved by a lethal move-attacker!
	if bool(current_lethal_plan.get("is_lethal", false)):
		var reserved_slots: Array = (current_lethal_plan.get("move_attackers", {}) as Dictionary).values()
		if reserved_slots.has(slot_node.data.slot_name):
			score -= 200.0
	# Avoid cluttering an attack lane that a ready ally can step into and swing this turn!
	elif not is_charge and reserved_attack_move_slots.has(slot_node.data.slot_name):
		score -= 14.0

	return score


# ---------------------------------------------------------------------------
# CATEGORY 7: FLIP OWN SET CARDS (PATIENT AMBUSH & FLIP -> MOVE -> ATTACK)
# ---------------------------------------------------------------------------

func estimate_best_post_flip_attack_score(match_host: Node, bot_player_id: int, unit: BaseCard) -> float:
	if not is_instance_valid(unit) or not is_instance_valid(unit.card_is_in_slot):
		return 0.0
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var atk_val: int = maxi(unit.current_attack, unit.base_attack)
	if atk_val <= 0:
		return 0.0
	var move_reach: int = unit.current_move_range if status_sys.can_unit_move(unit) else 0
	var max_reach: int = unit.current_attack_range + move_reach
	var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
	var best_score: float = 0.0
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		if not status_sys.is_attack_targetable(enemy, unit):
			continue
		if is_immune_to_damage(match_host, enemy, unit, true):
			continue
		var dist: int = calculate_grid_distance(unit.card_is_in_slot, enemy.card_is_in_slot)
		if dist > max_reach:
			continue
		var s: float = 0.0
		if enemy.is_emperor_card:
			if not enemy_emp_protected:
				if atk_val >= enemy.current_health:
					s = 1200.0
				else:
					s = float(atk_val) * (4.2 if is_aggro_archetype() else 2.8) + 4.0
		else:
			var def_val: float = evaluate_unit_value(match_host, enemy)
			var dies: bool = (not enemy.is_face_down) and atk_val >= enemy.current_health and not status_sys.has_status(enemy, GameConstantsScript.StatusType.SACRED_SHIELD)
			var retal: int = enemy.current_attack if not enemy.is_face_down else 2
			if dies:
				s = 12.0 + def_val * 1.15 - (float(retal) * 0.9 if retal < unit.current_health else evaluate_unit_value(match_host, unit) * 0.8)
			elif retal < unit.current_health:
				s = float(atk_val) * 1.5 - float(retal) * 0.9
		best_score = maxf(best_score, s)
	return best_score


func collect_flip_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_emp := get_emperor_on_board(match_host, enemy_id)
	var enemy_is_lp: bool = is_instance_valid(enemy_emp) and enemy_emp.get_database_key() == "Emperor of Lost Paradise"
	for unit in get_board_units(match_host, bot_player_id):
		if not unit.is_face_down:
			continue
		if not match_host.action_validator.validate_flip(bot_player, unit):
			continue
		var otk_steps_fl: Array = current_lethal_plan.get("otk_steps", []) if bool(current_lethal_plan.get("is_lethal", false)) else []
		var otk_burst_fl: Array = current_lethal_plan.get("otk_burst_steps", [])
		if unit.get_database_key() == "Alaksmi" and otk_steps_fl.has("Flip:Alaksmi"):
			candidates.append({
				"type": "flip",
				"card_name": unit.name,
				"target_card_names": [],
				"score": 2590.0,
				"reason": "Flip Alaksmi face-up for Stall4Robe OTK",
			})
			continue
		if unit.get_database_key() == "Alaksmi" and otk_burst_fl.has("Flip:Alaksmi"):
			candidates.append({
				"type": "flip",
				"card_name": unit.name,
				"target_card_names": [],
				"score": 96.0,
				"reason": "Flip Alaksmi face-up for Prickly Robe burst",
			})
			continue
		var bc_eval := evaluate_unit_battlecry_and_targets(match_host, bot_player_id, unit)
		if bool(bc_eval.get("hold_face_up", false)):
			continue
		var bc_bonus: float = float(bc_eval.get("bonus", 0.0))
		var post_flip_atk: float = estimate_best_post_flip_attack_score(match_host, bot_player_id, unit)
		if deck_archetype in ["meta_control", "fatigue"] and bot_player.deck_cards.size() <= 8 and bc_bonus < 4.0 and post_flip_atk < 12.0:
			continue
		# Patient Set discipline: keep Set cards face-down (spell/curse-proof) unless flipping unlocks a strong Battlecry, immediate attack, or board-ahead closing!
		var set_patience: float = get_policy_weight("set_card_patience_threshold", 8.0)
		var my_board_count_fl: int = 0
		var enemy_board_count_fl: int = 0
		for u in get_board_units(match_host, bot_player_id):
			if not u.is_emperor_card: my_board_count_fl += 1
		for u in get_board_units(match_host, enemy_id):
			if not u.is_emperor_card: enemy_board_count_fl += 1
		if my_board_count_fl >= enemy_board_count_fl + 2 or (is_instance_valid(enemy_emp) and enemy_emp.current_health <= 10):
			set_patience = maxf(2.0, set_patience - 4.0)
		if not is_aggro_archetype() and bc_bonus < 4.0 and post_flip_atk < (set_patience + 2.0 if enemy_is_lp else set_patience):
			continue
		var flip_score: float = 9.5 + bc_bonus + post_flip_atk * 0.65 + float(unit.base_attack) * 0.9
		if post_flip_atk >= 1000.0:
			flip_score = 2120.0
		candidates.append({
			"type": "flip",
			"card_name": unit.name,
			"target_card_names": bc_eval.get("targets", []),
			"score": flip_score,
			"reason": "Flip %s face-up" % unit.card_name,
		})


# ---------------------------------------------------------------------------
# CATEGORY 8: TACTICAL MOVEMENT & SWAPS (MOVE -> ATTACK, MOVE -> EMPEROR SKILL, MOVE -> FLIP -> ATTACK)
# ---------------------------------------------------------------------------

func compute_best_attack_candidate_from_slot(
	match_host: Node,
	unit: BaseCard,
	candidate_slot: Node2D,
	enemy_units: Array[BaseCard]
) -> Dictionary:
	if not is_instance_valid(unit) or not is_instance_valid(candidate_slot) or unit.is_face_down:
		return {"score": 0.0, "defender_name": ""}
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	if not status_sys.can_unit_attack(unit) or get_effective_attack_damage(match_host, unit) <= 0:
		return {"score": 0.0, "defender_name": ""}
	var enemy_id: int = 2 if unit.get_owner_player_id() == 1 else 1
	var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, enemy_id)
	var enemy_has_taunt_adjacent: bool = false
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot) or enemy.is_face_down:
			continue
		if status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT) and calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) <= unit.current_attack_range:
			enemy_has_taunt_adjacent = true
			break
	var best_atk: float = 0.0
	var best_def_name: String = ""
	for enemy in enemy_units:
		if not is_instance_valid(enemy.card_is_in_slot):
			continue
		if calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) > unit.current_attack_range:
			continue
		if not status_sys.is_attack_targetable(enemy, unit):
			continue
		if enemy_has_taunt_adjacent and not status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT):
			continue
		var pair_score: float = score_attack_pair(match_host, unit, enemy, [unit], false, enemy_emp_protected)
		if pair_score > best_atk:
			best_atk = pair_score
			best_def_name = str(enemy.name)
	return {"score": best_atk, "defender_name": best_def_name}


func compute_best_attack_score_from_slot(
	match_host: Node,
	unit: BaseCard,
	candidate_slot: Node2D,
	enemy_units: Array[BaseCard]
) -> float:
	var best := compute_best_attack_candidate_from_slot(match_host, unit, candidate_slot, enemy_units)
	return float(best["score"])


func collect_move_candidates(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var my_units := get_board_units(match_host, bot_player_id)
	var enemy_units := get_board_units(match_host, enemy_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var my_emperor := get_emperor_on_board(match_host, bot_player_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)

	var lethal_moves: Dictionary = current_lethal_plan.get("move_attackers", {}) if bool(current_lethal_plan.get("is_lethal", false)) else {}
	var pending_emp_buffs: Array = current_lethal_plan.get("needs_emperor_buff_cards", []) if bool(current_lethal_plan.get("is_lethal", false)) else []

	# Check if Emperor Skill is already queued as a candidate so Emperor can Move FIRST, then cast Emperor Skill!
	var pending_emp_skill_score: float = -1.0
	for cand in candidates:
		if str(cand.get("type", "")) == "emperor_skill":
			pending_emp_skill_score = maxf(pending_emp_skill_score, float(cand.get("score", -1.0)))

	for unit in my_units:
		if not status_sys.can_unit_move(unit) or not is_instance_valid(unit.card_is_in_slot):
			continue
		match_host.card_manager.board_state.precompute_unit_options(unit)
		var reachable_dict: Dictionary = match_host.card_manager.board_state.movement_map.get(unit.name, {})
		if reachable_dict.is_empty():
			continue

		if lethal_moves.has(unit.name):
			var lethal_slot_name: StringName = lethal_moves[unit.name]
			var lethal_slot: Node2D = match_host.game_board.get_slot_by_name(lethal_slot_name)
			if is_instance_valid(lethal_slot) and match_host.action_validator.validate_move(bot_player, unit, lethal_slot):
				# If our Emperor still needs Heart Devourer / Sinhika, let the buff fire first!
				var move_lethal_score: float = 1860.0 if (unit.is_emperor_card and not pending_emp_buffs.is_empty()) else 2150.0
				candidates.append({
					"type": "move",
					"card_name": unit.name,
					"slot_name": lethal_slot_name,
					"score": move_lethal_score,
					"reason": "Move %s to %s for combined lethal" % [unit.card_name, str(lethal_slot_name)],
				})
				continue

		var current_slot: Node2D = unit.card_is_in_slot
		var current_pos_score := evaluate_board_position_for_unit(match_host, unit, current_slot, enemy_units, my_emperor, enemy_emperor)
		var current_atk_score: float = compute_best_attack_score_from_slot(match_host, unit, current_slot, enemy_units)
		var src_zone_dmg: int = int((current_threat_zone_map.get(current_slot.data.slot_name, {}) as Dictionary).get("total_damage", 0))
		var emp_in_danger_mv: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
		var unit_is_taunt_mv: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT)

		var best_dest: Node2D = null
		var best_gain: float = 1.6 # Minimum gain threshold so units never shuffle pointlessly!
		var best_dest_atk_score: float = 0.0
		var best_dest_atk_defender: String = ""
		var best_dest_zone_dmg: int = 0

		for slot_name in reachable_dict.keys():
			var dest_slot: Node2D = match_host.game_board.get_slot_by_name(slot_name)
			if not is_instance_valid(dest_slot):
				continue
			if dest_slot.is_occupied and is_instance_valid(dest_slot.card_in_slot) and dest_slot.card_in_slot.card_type_enum == GameConstantsScript.CardType.PLOY:
				continue
			if not match_host.action_validator.validate_move(bot_player, unit, dest_slot):
				continue

			var dest_atk_info := compute_best_attack_candidate_from_slot(match_host, unit, dest_slot, enemy_units)
			var dest_atk_score: float = float(dest_atk_info["score"])
			var dest_zone_dmg: int = int((current_threat_zone_map.get(dest_slot.data.slot_name, {}) as Dictionary).get("total_damage", 0))

			# Smart free-death safety filter: distinguish TRUE clean free deaths from contested mutual trades!
			if not unit.is_emperor_card and dest_atk_score < 10.0 and not (unit_is_taunt_mv and emp_in_danger_mv):
				var is_clean_fd: bool = is_slot_clean_free_death(unit, dest_slot.data.slot_name)
				var src_dist_emp: int = calculate_grid_distance(current_slot, enemy_emperor.card_is_in_slot) if (is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot)) else 99
				var dest_dist_emp: int = calculate_grid_distance(dest_slot, enemy_emperor.card_is_in_slot) if (is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot)) else 99
				if unit.is_face_down and dest_zone_dmg >= 4:
					continue # Stop walking Set cards directly in front of Befana / heavy attackers!
				elif is_aggro_archetype():
					# Aggro MUST advance forward — only ban passive/retreatless shuffles or weak non-Charge bodies walking into clean death!
					var is_fragile_passive: bool = unit.current_attack <= 1
					if is_fragile_passive and is_clean_fd and src_zone_dmg < unit.current_health:
						continue
					if src_zone_dmg >= unit.current_health and dest_zone_dmg >= src_zone_dmg and dest_dist_emp >= src_dist_emp:
						continue
				else:
					# Control/Fortress/Combo avoid TRUE clean free deaths, but allow bruisers to contest midfield trades!
					if src_zone_dmg < unit.current_health and is_clean_fd:
						continue
					if src_zone_dmg >= unit.current_health and dest_zone_dmg >= src_zone_dmg and dest_dist_emp >= src_dist_emp:
						continue

			var dest_pos_score := evaluate_board_position_for_unit(match_host, unit, dest_slot, enemy_units, my_emperor, enemy_emperor)
			var gain: float = dest_pos_score - current_pos_score

			# If swapping with an ally, account for the ally's positional delta too
			if dest_slot.is_occupied and is_instance_valid(dest_slot.card_in_slot):
				var ally_unit := dest_slot.card_in_slot as BaseCard
				var ally_before := evaluate_board_position_for_unit(match_host, ally_unit, dest_slot, enemy_units, my_emperor, enemy_emperor)
				var ally_after := evaluate_board_position_for_unit(match_host, ally_unit, current_slot, enemy_units, my_emperor, enemy_emperor)
				gain += (ally_after - ally_before) - 1.0 # Slight friction so we only swap when genuinely helpful

			if gain > best_gain:
				best_gain = gain
				best_dest = dest_slot
				best_dest_atk_score = dest_atk_score
				best_dest_atk_defender = str(dest_atk_info["defender_name"])
				best_dest_zone_dmg = dest_zone_dmg

		if is_instance_valid(best_dest):
			var move_final_score: float = best_gain
			var dest_in_lethal: bool = best_dest_zone_dmg >= unit.current_health
			# Move -> Attack: score by the TRUE attack value (no +18 inflation stealing kills from spells/direct attacks!)
			if not unit.is_face_down and best_dest_atk_score >= 6.0 and best_dest_atk_score > current_atk_score + 3.0:
				var tie_break: float = 1.5 if best_dest_atk_score >= 12.0 else 0.0
				move_final_score = maxf(move_final_score, best_dest_atk_score - (2.0 if dest_in_lethal else 0.0) + tie_break)
			elif not unit.is_face_down and not unit.is_emperor_card and status_sys.can_unit_attack(unit) and get_effective_attack_damage(match_host, unit) >= 2:
				if reserved_attack_move_slots.has(best_dest.data.slot_name) and not dest_in_lethal:
					move_final_score += 4.5
			# 2. Move Emperor -> Use Emperor Skill mastery: move Emperor FIRST before Emperor Skill consumes remaining actions!
			if unit.is_emperor_card and pending_emp_skill_score > 0.25 and best_gain >= 2.2:
				move_final_score = maxf(move_final_score, pending_emp_skill_score + 2.0)
			candidates.append({
				"type": "move",
				"card_name": unit.name,
				"slot_name": best_dest.data.slot_name,
				"follow_up_attack_defender": best_dest_atk_defender if (not unit.is_face_down and best_dest_atk_score >= 8.0 and best_dest_atk_score > current_atk_score + 3.0) else "",
				"move_attack_score": best_dest_atk_score,
				"score": move_final_score,
				"reason": "Move %s to %s" % [unit.card_name, str(best_dest.data.slot_name)],
			})


func evaluate_board_position_for_unit(
	match_host: Node,
	unit: BaseCard,
	candidate_slot: Node2D,
	enemy_units: Array[BaseCard],
	my_emperor: BaseCard,
	enemy_emperor: BaseCard
) -> float:
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var can_attack_after_move: bool = (not unit.is_face_down) and unit.current_attack > 0 and status_sys.can_unit_attack(unit)
	var score: float = 0.0
	var card_id: String = unit.get_database_key()

	# 1. Emperor positioning: cautious normally, but armed/Jade Sphere aggro Emperors pressure face!
	if unit.is_emperor_card:
		var has_jade_sphere: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.IGNORE_RETALIATION)
		var emp_eff_atk: int = get_effective_attack_damage(match_host, unit)
		var owner_player: Player = match_host.get_player_by_id(unit.get_owner_player_id())
		var has_emp_buff_in_hand: bool = false
		if owner_player != null:
			for h_card in owner_player.hand_cards:
				if is_instance_valid(h_card) and h_card.get_database_key() in ["Heart Devourer", "Sinhika", "Kaumodaki", "Mystical Bell", "Vajra", "Jade Sphere", "Manibhadra"]:
					has_emp_buff_in_hand = true
					break
		var threat_adjacent: float = 0.0
		var emp_in_danger: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
		var emp_safety_w: float = get_policy_weight("emperor_safety_weight", 2.2)
		var emp_fwd_w: float = get_policy_weight("emperor_deploy_forward_weight", 1.2)
		# Protect Prickly Robe armor in OTK decks before the combo fires!
		var protect_robe: bool = deck_archetype == "otk_combo" and get_unit_artifact_name(match_host, unit) == "Prickly Robe"
		if protect_robe:
			emp_safety_w *= 1.65
		for enemy in enemy_units:
			if not is_instance_valid(enemy.card_is_in_slot):
				continue
			var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
			var enemy_reach: int = enemy.current_attack_range + (0 if status_sys.has_status(enemy, GameConstantsScript.StatusType.GROUNDED) else enemy.current_move_range)
			if dist <= enemy.current_attack_range:
				threat_adjacent += float(maxi(1, enemy.current_attack)) * (emp_safety_w * 2.0 if emp_in_danger else (0.9 if (has_jade_sphere and unit.current_health >= 10) else emp_safety_w))
			elif emp_in_danger and dist <= enemy_reach:
				threat_adjacent += float(maxi(1, enemy.current_attack)) * (emp_safety_w * 1.15)
		score -= threat_adjacent
		var is_veda_emp: bool = card_id != "Emperor of Lost Paradise"
		var is_armed_aggro_emp: bool = emp_eff_atk >= 2 or ((is_aggro_archetype() or is_veda_emp) and (emp_eff_atk >= 1 or has_jade_sphere or unit.equipped_artifact != null or has_emp_buff_in_hand))
		if can_attack_after_move and is_armed_aggro_emp:
			for enemy in enemy_units:
				if is_instance_valid(enemy.card_is_in_slot) and calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) <= unit.current_attack_range:
					if enemy.is_emperor_card and not is_emperor_protected_from_lethal(match_host, enemy.get_owner_player_id()):
						if emp_eff_atk > 0 and enemy.current_health <= emp_eff_atk:
							score += 900.0
						elif emp_eff_atk >= 1:
							score += 22.0 + float(emp_eff_atk) * 3.5
					elif emp_eff_atk > 0 and enemy.current_health <= emp_eff_atk and (enemy.current_attack <= 2 or has_jade_sphere):
						score += 9.0
		var enemy_is_lp_emp: bool = is_instance_valid(enemy_emperor) and enemy_emperor.get_database_key() == "Emperor of Lost Paradise"
		var veda_proactive_pressure: bool = is_veda_emp and not protect_robe and not emp_in_danger and unit.current_health >= 11 and (emp_eff_atk >= 1 or unit.equipped_artifact != null or has_emp_buff_in_hand or enemy_is_lp_emp)
		if (is_aggro_archetype() and unit.current_health >= 9 and (emp_eff_atk >= 1 or unit.equipped_artifact != null or has_emp_buff_in_hand)) or veda_proactive_pressure:
			if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
				var dist_to_emp := calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot)
				var chase_weight: float = 2.6 if is_aggro_archetype() else (1.9 if (emp_eff_atk >= 1 or has_emp_buff_in_hand) else 1.35)
				score += float(5 - mini(dist_to_emp, 5)) * chase_weight
		elif not emp_in_danger and unit.current_health >= 12 and threat_adjacent <= 0.1 and is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
			# Even Control/Combo Emperors hold center and safely extend 2-tile deployment reach!
			var safe_dist_to_emp := calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot)
			if safe_dist_to_emp >= 2 and safe_dist_to_emp <= 3:
				score += emp_fwd_w * 1.15
		if not emp_in_danger and unit.current_health >= 12 and is_slot_in_inner_ring(match_host, candidate_slot):
			score += 2.2
		return score

	var move_zone: Dictionary = current_threat_zone_map.get(candidate_slot.data.slot_name, {})
	var move_zone_dmg: int = int(move_zone.get("total_damage", 0))
	var strike_pen: float = get_policy_weight("enemy_strike_zone_penalty", 0.85)
	var safe_press: float = get_policy_weight("safe_pressure_tile_bonus", 2.2)

	# 2. Fragile backline engines prioritize staying out of enemy strike zones!
	if BotCardTaggerScript.is_backline_engine(card_id) and unit.current_attack <= 3:
		var back_w: float = get_policy_weight("backline_safety_weight", 2.0)
		for enemy in enemy_units:
			if is_instance_valid(enemy.card_is_in_slot):
				var dist := calculate_grid_distance(candidate_slot, enemy.card_is_in_slot)
				if dist <= enemy.current_attack_range:
					score -= float(maxi(2, enemy.current_attack)) * back_w
		if move_zone_dmg >= unit.current_health:
			score -= float(move_zone_dmg) * strike_pen * 1.5
		return score

	# 3. Ready attackers strongly value stepping into attack range of a high-value target (true score_attack_pair evaluation!)
	var found_good_strike: bool = false
	if can_attack_after_move:
		var true_attack_score: float = compute_best_attack_score_from_slot(match_host, unit, candidate_slot, enemy_units)
		if true_attack_score > 0.25:
			score += minf(true_attack_score, 900.0)
			# Only exempt from free-death threat zone penalty if the immediate strike is genuinely profitable!
			found_good_strike = (true_attack_score >= 8.0)
	elif unit.is_face_down and unit.has_flip_action_available:
		# Move Set -> Flip (1 AP) -> Attack awareness!
		var owner_p: Player = match_host.get_player_by_id(unit.get_owner_player_id())
		if owner_p != null and owner_p.current_ap >= 1 and unit.base_attack >= 2:
			var enemy_emp_protected: bool = is_emperor_protected_from_lethal(match_host, 2 if unit.get_owner_player_id() == 1 else 1)
			var best_set_strike: float = 0.0
			for enemy in enemy_units:
				if not is_instance_valid(enemy.card_is_in_slot):
					continue
				if calculate_grid_distance(candidate_slot, enemy.card_is_in_slot) > unit.current_attack_range:
					continue
				if not status_sys.is_attack_targetable(enemy, unit):
					continue
				if enemy.is_emperor_card and not enemy_emp_protected:
					best_set_strike = maxf(best_set_strike, 900.0 if unit.base_attack >= enemy.current_health else float(unit.base_attack) * 3.0 + 5.0)
				elif not enemy.is_face_down and unit.base_attack >= enemy.current_health:
					best_set_strike = maxf(best_set_strike, 10.0 + evaluate_unit_value(match_host, enemy) * 0.7)
			score += best_set_strike
			found_good_strike = best_set_strike >= 10.0

	# Avoid walking a unit into TRUE clean free death; use light risk friction for contested midfield trades!
	var is_taunt: bool = status_sys.has_status(unit, GameConstantsScript.StatusType.TAUNT)
	var emp_danger_for_move: bool = bool(current_enemy_threat_info.get("is_in_danger", false))
	var clean_fd_pos: bool = is_slot_clean_free_death(unit, candidate_slot.data.slot_name)
	if not found_good_strike and clean_fd_pos and (not is_taunt or not emp_danger_for_move):
		var free_death_pen: float = maxf(8.5, evaluate_unit_value(match_host, unit) * 0.75) * strike_pen
		score -= maxf(free_death_pen, float(move_zone_dmg - unit.current_health + 3) * strike_pen * 1.8)
	elif not found_good_strike and move_zone_dmg >= unit.current_health and (not is_taunt or not emp_danger_for_move):
		score -= 2.5 * strike_pen # Light friction for contested trade tiles — strong bruisers can claim midfield!
	elif unit.is_face_down and not found_good_strike and move_zone_dmg >= 4:
		# Don't walk a face-down Set card directly in front of Befana / heavy attackers for no reason!
		score -= 6.5 * strike_pen

	# 4. Taunt defenders prefer standing adjacent to our Emperor (especially blocking enemy approach lane!)
	if is_taunt and is_instance_valid(my_emperor) and is_instance_valid(my_emperor.card_is_in_slot):
		if calculate_grid_distance(candidate_slot, my_emperor.card_is_in_slot) == 1:
			score += get_policy_weight("taunt_guard_weight", 5.5) * 0.85
			if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
				if calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot) < calculate_grid_distance(my_emperor.card_is_in_slot, enemy_emperor.card_is_in_slot):
					score += get_policy_weight("lane_block_weight", 2.5)

	# 5. Otherwise advance safely toward the Enemy Emperor to build board pressure
	if is_instance_valid(enemy_emperor) and is_instance_valid(enemy_emperor.card_is_in_slot):
		var dist_emp := calculate_grid_distance(candidate_slot, enemy_emperor.card_is_in_slot)
		score += float(6 - mini(dist_emp, 6)) * 2.1
		if dist_emp == 2 and move_zone_dmg < unit.current_health:
			score += safe_press * 0.85

	return score


# ---------------------------------------------------------------------------
# CATEGORY 8B: LIGHTWEIGHT TACTICAL TURN-PLAN REFINEMENT (< 1ms, pure data)
# ---------------------------------------------------------------------------

func refine_candidates_with_tactical_lookahead(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var status_sys: StatusSystem = match_host.effect_manager.status_system
	var enemy_units := get_board_units(match_host, enemy_id)
	var enemy_emperor := get_emperor_on_board(match_host, enemy_id)
	var taunt_bonus: float = get_policy_weight("taunt_removal_before_face_bonus", 20.0)
	var unspent_ap_w: float = get_policy_weight("unspent_ap_avoidance", 2.0)

	# 1. Detect if an enemy Taunt hero is blocking ready allied attackers from hitting the enemy Emperor
	var blocking_taunt_names: Dictionary = {}
	var has_ready_attacker: bool = false
	for ally in get_board_units(match_host, bot_player_id):
		if ally.is_face_down or not status_sys.can_unit_attack(ally) or get_effective_attack_damage(match_host, ally) <= 0:
			continue
		has_ready_attacker = true
		for enemy in enemy_units:
			if enemy.is_face_down or not status_sys.has_status(enemy, GameConstantsScript.StatusType.TAUNT):
				continue
			if is_instance_valid(ally.card_is_in_slot) and is_instance_valid(enemy.card_is_in_slot):
				if calculate_grid_distance(ally.card_is_in_slot, enemy.card_is_in_slot) <= ally.current_attack_range:
					blocking_taunt_names[str(enemy.name)] = true

	var removal_keys: Array[String] = ["Heros", "Grim Reaper", "Mutating Poison", "Vodnik", "Befana", "Fair Trade", "Erge", "Daitya", "Kuvalayapida", "Calamity", "Piety Test", "Moksha", "Wrath of God", "Forbidden Fruit"]
	var buff_keys: Array[String] = ["Heart Devourer", "Sinhika", "Insane Contract", "Ljubi", "Camazotz", "Vajra", "Kaumodaki", "Mystical Bell", "Jade Sphere"]
	var targeted_by_removal: Dictionary = {}
	var best_attack_score: float = -9999.0
	for cand in candidates:
		var ct: String = str(cand.get("type", ""))
		if ct == "attack":
			best_attack_score = maxf(best_attack_score, float(cand.get("score", -9999.0)))
		elif (ct == "cast_spell" or (ct == "play_card" and not bool(cand.get("is_face_down", false)))) and (str(cand.get("card_key", "")) in removal_keys) and float(cand.get("score", 0.0)) >= 16.0:
			for tgt in cand.get("target_card_names", []):
				targeted_by_removal[str(tgt)] = true

	for cand in candidates:
		var score: float = float(cand.get("score", 0.0))
		if score >= 1500.0 or score <= 0.25:
			continue
		var c_type: String = str(cand.get("type", ""))
		var c_key: String = str(cand.get("card_key", ""))
		var targets: Array = cand.get("target_card_names", [])

		# A. Taunt removal before attacking Emperor / blocked lane
		if not blocking_taunt_names.is_empty() and (c_type == "cast_spell" or (c_type == "play_card" and not bool(cand.get("is_face_down", false)))) and (c_key in removal_keys):
			var hits_taunt: bool = false
			for t in targets:
				if blocking_taunt_names.has(str(t)):
					hits_taunt = true
					break
			if c_key == "Heros" or c_key == "Kuvalayapida":
				hits_taunt = true
			if hits_taunt:
				score += taunt_bonus
				if best_attack_score > 0.0 and score <= best_attack_score:
					score = best_attack_score + 4.0

		# B. Buff/weapon before attacking with ready unit (when not already deferred behind a hero for Camazotz/Ljubi)
		if has_ready_attacker and (c_type == "cast_spell" or c_type == "play_card") and (c_key in buff_keys):
			if best_attack_score > 10.0 and score > 8.0 and score < best_attack_score:
				score += 6.5

		# C. Avoid leaving AP unspent only for Aggro, early-game full hand, or low enemy Emperor HP
		if bot_player != null and bot_player.current_ap >= 2 and c_type in ["play_card", "cast_spell"] and not bool(cand.get("is_face_down", false)):
			var is_emp_low: bool = is_instance_valid(enemy_emperor) and enemy_emperor.current_health <= 14
			if is_aggro_archetype() or is_emp_low or (match_host.game_round <= 6 and bot_player.hand_cards.size() >= 4):
				score += unspent_ap_w * 0.45

		# C2. Anti-aggro survival stabilizers when pressured early!
		var my_emp_stab := get_emperor_on_board(match_host, bot_player_id)
		var early_aggro_pressure: bool = (not is_aggro_archetype()) and match_host.game_round <= 8 and ((is_instance_valid(my_emp_stab) and my_emp_stab.current_health <= 15) or enemy_units.size() >= 2)
		if early_aggro_pressure and c_type in ["play_card", "cast_spell"] and (c_key in ["Dice", "Fair Trade", "Sion", "Nintu", "Alaksmi", "Lamastu", "Pious Prayer", "Tunda", "Erge", "Aesma"]):
			score += 7.5

		# D. Penalize moving toward a target that a strong removal spell/battlecry is already clearing!
		if c_type == "move":
			var follow_def_rem: String = str(cand.get("follow_up_attack_defender", ""))
			if not follow_def_rem.is_empty() and targeted_by_removal.has(follow_def_rem):
				score -= 14.0

		# E. Penalize throwing a strong unit into a clearly bad non-lethal trade when developing/repositioning is an option
		if c_type == "attack" and not bool(current_enemy_threat_info.get("is_in_danger", false)):
			var atk_node: BaseCard = find_card_node_safe(match_host, str(cand.get("attacker_name", "")))
			var def_node: BaseCard = find_card_node_safe(match_host, str(cand.get("defender_name", "")))
			if is_instance_valid(atk_node) and is_instance_valid(def_node) and not def_node.is_emperor_card and not def_node.is_face_down:
				var def_is_prio: bool = status_sys.has_status(def_node, GameConstantsScript.StatusType.TAUNT) or BotCardTaggerScript.is_high_threat_engine(def_node.get_database_key())
				if not def_is_prio and status_sys.can_unit_retaliate(atk_node, def_node) and not status_sys.has_status(atk_node, GameConstantsScript.StatusType.SACRED_SHIELD):
					if def_node.current_attack >= atk_node.current_health and evaluate_unit_value(match_host, def_node) < evaluate_unit_value(match_host, atk_node) * 0.8:
						score -= 8.5

		cand["score"] = score


# ---------------------------------------------------------------------------
# CATEGORY 9: EXTRA DRAW
# ---------------------------------------------------------------------------

func collect_extra_draw_candidate(match_host: Node, bot_player_id: int, candidates: Array[Dictionary]) -> void:
	var bot_player: Player = match_host.get_player_by_id(bot_player_id)
	var enemy_id: int = 2 if bot_player_id == 1 else 1
	var enemy_player: Player = match_host.get_player_by_id(enemy_id)
	if not match_host.action_validator.validate_extra_draw(bot_player):
		return
	var deck_floor: int = int(current_matchup_profile.get("extra_draw_deck_floor", 6 if deck_archetype in ["fortress", "otk_combo", "meta_control"] else 3))
	if bot_player.deck_cards.size() <= deck_floor:
		return # Don't accelerate deck-out!
	if enemy_player != null and deck_archetype in ["fortress", "otk_combo"] and bot_player.deck_cards.size() <= enemy_player.deck_cards.size() + 2 and bot_player.deck_cards.size() <= 10:
		return # Avoid losing fatigue races via unnecessary Extra Draw!
	if bot_player.hand_cards.size() <= 3:
		var draw_p: float = get_policy_weight("extra_draw_priority", 6.5)
		var score: float = draw_p if bot_player.hand_cards.size() <= 1 else draw_p * 0.65
		candidates.append({
			"type": "extra_draw",
			"score": score,
			"reason": "Use Extra Draw to refill hand",
		})
