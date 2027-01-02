class_name BotTurnPlanner
extends RefCounted

## 1-Turn Beam Search + 1-Ply Opponent Reply Lookahead planner over BotSimState.
## Evaluates complete multi-action turn sequences (Spell -> Move -> Attack -> Flip -> Play -> Set)
## and checks the opponent's strongest visible reply plus hidden-hand risk buffers.

const BotSimStateScript := preload("res://Shared/Bot/BotSimState.gd")
const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const BotMatchupAdvisorScript := preload("res://Shared/Bot/BotMatchupAdvisor.gd")
const BotCardTaggerScript := preload("res://Shared/Bot/BotCardTagger.gd")

var active_matchup_profile: Dictionary = {}

const BEAM_WIDTH: int = 5
const MAX_BRANCHES_PER_STATE: int = 8
const CROWDED_MAX_BRANCHES_PER_STATE: int = 10
const MAX_SEARCH_DEPTH: int = 5
const MAX_TERMINAL_STATES_FOR_OPPONENT_REPLY: int = 6
const TIME_BUDGET_MSEC: int = 35
const CROWDED_BOARD_UNIT_THRESHOLD: int = 10
const CROWDED_TIME_BUDGET_MSEC: int = 65
const VERY_CROWDED_BOARD_UNIT_THRESHOLD: int = 13
const VERY_CROWDED_TIME_BUDGET_MSEC: int = 85
const MAX_OPPONENT_REPLY_ACTIONS: int = 6
const LOOKAHEAD_TOP_CANDIDATES: int = 4
const LOOKAHEAD_FUTURE_BEAM_WIDTH: int = 2
const LOOKAHEAD_FUTURE_BRANCH_CAP: int = 4
const LOOKAHEAD_FUTURE_DEPTH: int = 4
const LOOKAHEAD_TURN_DISCOUNT: float = 0.55
const LOOKAHEAD_TIME_BUDGET_MSEC: int = 240

const LINE_FACE_AGGRO: String = "face_aggro"
const LINE_REMOVAL_TRADE: String = "removal_trade"
const LINE_DEV_SET_AMBUSH: String = "dev_set_ambush"
const LINE_SPELL_SKILL_SETUP: String = "spell_skill_setup"
const STRATEGIC_LINE_ORDER: Array[String] = [
	LINE_FACE_AGGRO,
	LINE_REMOVAL_TRADE,
	LINE_DEV_SET_AMBUSH,
	LINE_SPELL_SKILL_SETUP,
]

const SINGLE_TARGET_DAMAGE_SPELLS: Dictionary = {
	"Fair Trade": 3,
	"Forbidden Fruit": 4,
	"Soul Smasher": 2,
	"Piety Test": 2,
}

const SINGLE_TARGET_KILL_SPELLS: Array[String] = [
	"Grim Reaper", "Moksha", "Wrath of God", "Mutating Poison"
]

const SAPPO_EXPOSED_BOSS_KEYS: Array[String] = [
	"Puadotaci", "Elel", "Ereshkigal", "Lucifer", "Satan", "Shuten Douji"
]

const VODNIK_PROTECTED_ALLY_ENGINES: Array[String] = [
	"Jarri", "Elel", "Dera Buranka", "Agas", "Blacksmith: Engel", "Hinoenma", "Alaksmi", "Kubera"
]

const GRENDEL_FREE_CYCLE_TOKENS: Array[String] = [
	"Sabina", "Yo Kotsu"
]


func get_effective_public_set_cost(unit: BotSimStateScript.SimUnit) -> int:
	if unit == null:
		return -1
	if unit.known_set_cost >= 0:
		return unit.known_set_cost
	return unit.public_set_ap_spent


func evaluate_isolated_high_cost_set_threat(sim_state: BotSimStateScript, unit: BotSimStateScript.SimUnit, bot_player_id: int) -> Dictionary:
	if unit == null or not unit.alive or not unit.is_face_down or unit.slot_index < 0:
		return {"is_threat": false, "grounded_blocker_nearby": false, "ap_spent": -1}
	var pub_cost: int = get_effective_public_set_cost(unit)
	if pub_cost < 7:
		return {"is_threat": false, "grounded_blocker_nearby": false, "ap_spent": pub_cost}
	var is_corner: bool = sim_state.is_corner_slot(unit.slot_index)
	var enemy_emp_idx: int = sim_state.get_emperor_unit_index(unit.owner_id)
	var enemy_emp_dist: int = sim_state.compute_grid_distance(unit.slot_index, sim_state.units[enemy_emp_idx].slot_index) if enemy_emp_idx >= 0 else 2
	var is_isolated: bool = is_corner or enemy_emp_dist >= 2
	if not is_isolated:
		return {"is_threat": false, "grounded_blocker_nearby": false, "ap_spent": pub_cost}
	var grounded_nearby: bool = false
	for ally in sim_state.units:
		if ally.alive and ally.owner_id == bot_player_id and ally.slot_index >= 0 and ally.has_status_bit(BotSimStateScript.STATUS_GROUNDED):
			if sim_state.compute_grid_distance(ally.slot_index, unit.slot_index) <= 2:
				grounded_nearby = true
				break
	return {"is_threat": true, "grounded_blocker_nearby": grounded_nearby, "ap_spent": pub_cost}


func is_aggro_archetype(archetype: String) -> bool:
	return archetype in ["aggro_meta", "tempo", "aggro_synergy", "aggro_burst", "midrange_tempo", "token_swarm"]


func is_emperor_lane_blocker(sim_state: BotSimStateScript, enemy_unit: BotSimStateScript.SimUnit, enemy_emp_slot: int) -> bool:
	if enemy_unit == null or not enemy_unit.alive or enemy_unit.is_emperor or enemy_unit.is_face_down:
		return false
	if enemy_unit.has_status_bit(BotSimStateScript.STATUS_TAUNT):
		return true
	if enemy_emp_slot >= 0 and enemy_unit.slot_index >= 0 and sim_state.compute_grid_distance(enemy_unit.slot_index, enemy_emp_slot) == 1:
		return true
	if enemy_unit.card_key in ["Nintu", "Alaksmi", "Carvaka", "Kala", "Vetehinen", "Grendel"]:
		return true
	return false


func count_ready_emperor_lane_followups(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	blocker_slot: int,
	enemy_emp_slot: int,
	excluded_unit_idx: int = -1
) -> int:
	if enemy_emp_slot < 0:
		return 0
	var count: int = 0
	for idx in range(sim_state.units.size()):
		if idx == excluded_unit_idx:
			continue
		var ally: BotSimStateScript.SimUnit = sim_state.units[idx]
		if not ally.alive or ally.owner_id != acting_player_id or ally.is_face_down:
			continue
		if not sim_state.can_sim_unit_attack_flag(ally) or sim_state.get_effective_attack_damage(ally) <= 0:
			continue
		var cur_dist_emp: int = sim_state.compute_grid_distance(ally.slot_index, enemy_emp_slot)
		if cur_dist_emp <= ally.attack_range:
			count += 1
			continue
		if sim_state.can_sim_unit_move(ally):
			var move_budget: int = 1 if ally.is_emperor else maxi(0, ally.move_range)
			if blocker_slot >= 0 and sim_state.compute_grid_distance(ally.slot_index, blocker_slot) <= move_budget:
				if sim_state.compute_grid_distance(blocker_slot, enemy_emp_slot) <= ally.attack_range:
					count += 1
					continue
			if cur_dist_emp <= move_budget + ally.attack_range:
				count += 1
	var my_ap: int = int(sim_state.get_player_dict(acting_player_id)["current_ap"])
	for hand_card in sim_state.hand_cards:
		if hand_card.used or hand_card.effective_cost > my_ap:
			continue
		if (hand_card.innate_status_mask & BotSimStateScript.status_bit(BotSimStateScript.STATUS_CHARGE)) != 0:
			count += 1
	return count


func estimate_hand_burn_and_charge_reach(sim_state: BotSimStateScript, acting_player_id: int, available_ap: int) -> int:
	var reach: int = 0
	var remaining_ap: int = maxi(0, available_ap)
	var reach_cards: Array[Dictionary] = []
	for hand_card in sim_state.hand_cards:
		if hand_card.used:
			continue
		var dmg: int = 0
		if hand_card.card_key == "Forbidden Fruit":
			dmg = 4
		elif hand_card.card_key == "Sacrificial Heal":
			dmg = 5
		elif hand_card.card_key == "Dimme":
			dmg = 3
		elif hand_card.card_key == "Erge" or hand_card.card_key == "Jall":
			dmg = 2
		elif (hand_card.innate_status_mask & BotSimStateScript.status_bit(BotSimStateScript.STATUS_CHARGE)) != 0:
			dmg = maxi(0, hand_card.base_attack)
		if dmg > 0 and hand_card.effective_cost <= remaining_ap:
			reach_cards.append({"cost": hand_card.effective_cost, "dmg": dmg})
	reach_cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dmg"]) / maxf(0.5, float(a["cost"])) > float(b["dmg"]) / maxf(0.5, float(b["cost"]))
	)
	for item in reach_cards:
		var cost: int = int(item["cost"])
		if cost <= remaining_ap:
			remaining_ap -= cost
			reach += int(item["dmg"])
	return reach


func has_robe_combo_package(sim_state: BotSimStateScript, bot_player_id: int, archetype: String) -> bool:
	if archetype == "otk_combo":
		return true
	var my_emp_idx: int = sim_state.get_emperor_unit_index(bot_player_id)
	if my_emp_idx >= 0 and sim_state.units[my_emp_idx].artifact_name == "Prickly Robe":
		return true
	var has_robe_hand: bool = false
	var has_alaksmi_or_daitya: bool = false
	for hand_card in sim_state.hand_cards:
		if hand_card.used:
			continue
		if hand_card.card_key == "Prickly Robe":
			has_robe_hand = true
		elif hand_card.card_key in ["Alaksmi", "Daitya", "Kubera"]:
			has_alaksmi_or_daitya = true
	if has_robe_hand and has_alaksmi_or_daitya:
		return true
	var has_alaksmi_board_or_hand: bool = false
	var has_daitya_or_kubera: bool = false
	for hand_card in sim_state.hand_cards:
		if hand_card.used:
			continue
		if hand_card.card_key == "Alaksmi":
			has_alaksmi_board_or_hand = true
		elif hand_card.card_key in ["Daitya", "Kubera"]:
			has_daitya_or_kubera = true
	for unit in sim_state.units:
		if unit.alive and unit.owner_id == bot_player_id:
			if unit.card_key == "Alaksmi":
				has_alaksmi_board_or_hand = true
			elif unit.card_key == "Kubera":
				has_daitya_or_kubera = true
	return has_alaksmi_board_or_hand and has_daitya_or_kubera and my_emp_idx >= 0 and sim_state.units[my_emp_idx].card_key != "Emperor of Lost Paradise"


func get_policy_val(policy: Dictionary, param_name: String, fallback: float) -> float:
	if policy.has(param_name):
		return float(policy[param_name])
	return fallback


func plan_turn(
	match_host: Node,
	bot_player_id: int,
	archetype: String,
	policy: Dictionary,
	known_set_costs: Dictionary,
	root_candidates: Array[Dictionary],
	legal_validator_callable: Callable,
	heuristic_bonuses_by_key: Dictionary = {},
	matchup_profile: Dictionary = {},
	public_set_ap_map: Dictionary = {},
	set_round_map: Dictionary = {},
	observed_known_unit_id_map: Dictionary = {}
) -> Dictionary:
	var start_msec: int = Time.get_ticks_msec()
	active_matchup_profile = matchup_profile if not matchup_profile.is_empty() else BotMatchupAdvisorScript.get_neutral_profile(archetype)
	var root_state: BotSimStateScript = BotSimStateScript.capture_from_match_host(
		match_host,
		bot_player_id,
		known_set_costs,
		heuristic_bonuses_by_key,
		public_set_ap_map,
		set_round_map,
		observed_known_unit_id_map
	)
	var enemy_player_id: int = root_state.get_enemy_id(bot_player_id)
	var root_static: float = evaluate_state_static(root_state, bot_player_id, archetype, policy)

	var root_node := {
		"state": root_state,
		"actions": [] as Array[Dictionary],
		"step_fingerprints": [] as Array[String],
		"static_score": root_static,
		"is_lethal": false,
		"has_defensive_play": false,
		"root_line_category": "",
	}

	var lookahead_plies: float = get_policy_val(policy, "lookahead_plies", 1.5)
	var use_diverse_root_lines: bool = lookahead_plies >= 3.0

	var current_beam: Array[Dictionary] = [root_node]
	var terminal_map: Dictionary = {}
	var root_tkey: String = "ROOT|" + root_state.compute_transposition_key()
	terminal_map[root_tkey] = root_node

	var alive_unit_count: int = 0
	for sim_unit in root_state.units:
		if sim_unit.alive and sim_unit.current_health > 0:
			alive_unit_count += 1
	var effective_time_budget_msec: int = TIME_BUDGET_MSEC
	var effective_branch_cap: int = MAX_BRANCHES_PER_STATE
	if alive_unit_count >= VERY_CROWDED_BOARD_UNIT_THRESHOLD:
		effective_time_budget_msec = VERY_CROWDED_TIME_BUDGET_MSEC
		effective_branch_cap = CROWDED_MAX_BRANCHES_PER_STATE
	elif alive_unit_count >= CROWDED_BOARD_UNIT_THRESHOLD:
		effective_time_budget_msec = CROWDED_TIME_BUDGET_MSEC
		effective_branch_cap = CROWDED_MAX_BRANCHES_PER_STATE

	var best_lethal_node: Dictionary = {}
	var timed_out: bool = false

	for depth in range(MAX_SEARCH_DEPTH):
		if not best_lethal_node.is_empty():
			break
		if Time.get_ticks_msec() - start_msec >= effective_time_budget_msec:
			timed_out = true
			break

		var next_beam_map: Dictionary = {}
		for beam_node in current_beam:
			if Time.get_ticks_msec() - start_msec >= effective_time_budget_msec:
				timed_out = true
				break
			var sim_state: BotSimStateScript = beam_node["state"]
			var is_root: bool = (depth == 0)
			var actions_to_try: Array[Dictionary] = generate_pruned_sim_actions(
				sim_state,
				bot_player_id,
				archetype,
				policy,
				is_root,
				root_candidates,
				legal_validator_callable,
				effective_branch_cap,
				use_diverse_root_lines
			)
			for action_dict in actions_to_try:
				var next_state: BotSimStateScript = sim_state.clone_state()
				var step_fp: String = sim_state.compute_state_fingerprint()
				var applied: bool = next_state.apply_action(action_dict, bot_player_id)
				if not applied:
					continue

				var line_category: String = str(beam_node.get("root_line_category", ""))
				if is_root:
					line_category = classify_strategic_line_category(action_dict, sim_state, bot_player_id)

				var new_actions: Array[Dictionary] = (beam_node["actions"] as Array[Dictionary]).duplicate()
				new_actions.append(action_dict)
				var new_fps: Array[String] = (beam_node["step_fingerprints"] as Array[String]).duplicate()
				new_fps.append(step_fp)

				var enemy_emp_hp: int = next_state.get_emperor_hp(enemy_player_id)
				if enemy_emp_hp <= 0:
					# Prefer fewer actions first; on equal action counts, prefer buffing before the first attack
					# (e.g. Spirit Liberation -> Shuten Douji Attack x2 = 14 dmg beats Attack -> Spirit Liberation -> Attack = 11 dmg).
					var first_attack_idx: int = -1
					var first_buff_idx: int = -1
					for act_i in range(new_actions.size()):
						var a_t: String = str(new_actions[act_i].get("type", ""))
						if a_t == "attack" and first_attack_idx < 0:
							first_attack_idx = act_i
						elif a_t == "cast_spell" and first_buff_idx < 0:
							var sp_prof: Dictionary = BotCardTaggerScript.get_profile_by_id(str(new_actions[act_i].get("card_key", "")))
							if (int(sp_prof.get("tags", 0)) & BotCardTaggerScript.TAG_BUFF_ATTACK) != 0:
								first_buff_idx = act_i
					var order_bonus: float = 2.0 if (first_buff_idx >= 0 and (first_attack_idx < 0 or first_buff_idx < first_attack_idx)) else 0.0
					var lethal_score: float = 100000.0 - float(new_actions.size()) * 10.0 + order_bonus
					var lethal_node := {
						"state": next_state,
						"actions": new_actions,
						"step_fingerprints": new_fps,
						"static_score": lethal_score,
						"is_lethal": true,
						"has_defensive_play": false,
						"root_line_category": line_category,
					}
					if best_lethal_node.is_empty() or lethal_score > float(best_lethal_node["static_score"]):
						best_lethal_node = lethal_node
					continue

				var eval_score: float = evaluate_state_static(next_state, bot_player_id, archetype, policy)
				# Intermediate beam retention: if this state has ready allied attacker(s) ALREADY in range of
				# the enemy Emperor (e.g. after clearing a blocker and stepping into an orthogonal Emperor lane!),
				# retain it in the beam so the next depth can execute the lethal/face swing without being evicted!
				var beam_bonus: float = 0.0
				var rem_emp_idx: int = next_state.get_emperor_unit_index(enemy_player_id)
				if rem_emp_idx >= 0:
					var ready_emp_dmg: int = 0
					for u_idx_b in range(next_state.units.size()):
						var u_b: BotSimStateScript.SimUnit = next_state.units[u_idx_b]
						if u_b.alive and u_b.owner_id == bot_player_id and next_state.can_unit_attack_target(u_idx_b, rem_emp_idx):
							ready_emp_dmg += next_state.get_effective_attack_damage(u_b)
					if ready_emp_dmg >= next_state.units[rem_emp_idx].current_health:
						beam_bonus = 500.0
					elif ready_emp_dmg > 0 and (is_aggro_archetype(archetype) or next_state.units[rem_emp_idx].current_health <= 12):
						beam_bonus = float(ready_emp_dmg) * 4.5
				var tkey: String = next_state.compute_transposition_key()
				var is_def: bool = bool(beam_node["has_defensive_play"]) or is_defensive_action(action_dict, sim_state)
				var child_node := {
					"state": next_state,
					"actions": new_actions,
					"step_fingerprints": new_fps,
					"static_score": eval_score,
					"beam_score": eval_score + beam_bonus,
					"is_lethal": false,
					"has_defensive_play": is_def,
					"root_line_category": line_category,
				}

				if (not terminal_map.has(tkey)) or eval_score > float(terminal_map[tkey]["static_score"]) or (is_equal_approx(eval_score, float(terminal_map[tkey]["static_score"])) and new_actions.size() < (terminal_map[tkey]["actions"] as Array).size()):
					terminal_map[tkey] = child_node

				if (not next_beam_map.has(tkey)) or float(child_node["beam_score"]) > float(next_beam_map[tkey].get("beam_score", next_beam_map[tkey]["static_score"])):
					next_beam_map[tkey] = child_node

		if next_beam_map.is_empty():
			break

		var next_beam: Array[Dictionary] = []
		for node_val in next_beam_map.values():
			next_beam.append(node_val)
		if use_diverse_root_lines:
			var max_per_category: int = 2 if depth == 0 else 3
			current_beam = select_diverse_beam_nodes(next_beam, BEAM_WIDTH, max_per_category)
		else:
			next_beam.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a.get("beam_score", a["static_score"])) > float(b.get("beam_score", b["static_score"]))
			)
			if next_beam.size() > BEAM_WIDTH:
				next_beam.resize(BEAM_WIDTH)
			current_beam = next_beam

	# Immediate confirmed lethal shortcut!
	if not best_lethal_node.is_empty():
		var lethal_actions: Array[Dictionary] = best_lethal_node["actions"]
		var lethal_fps: Array[String] = best_lethal_node["step_fingerprints"]
		var elapsed_l: int = Time.get_ticks_msec() - start_msec
		var lethal_cat: String = str(best_lethal_node.get("root_line_category", ""))
		return {
			"actions": lethal_actions,
			"step_fingerprints": lethal_fps,
			"score": float(best_lethal_node["static_score"]),
			"is_lethal": true,
			"elapsed_msec": elapsed_l,
			"timed_out": timed_out,
			"top_plans": [summarize_plan_node(best_lethal_node, float(best_lethal_node["static_score"]))],
			"selected_line_category": lethal_cat,
			"root_categories_evaluated": [lethal_cat] if not lethal_cat.is_empty() else [],
		}

	# Select diverse top terminal states for 1-ply opponent reply lookahead
	var all_terminals: Array[Dictionary] = []
	for node_val in terminal_map.values():
		all_terminals.append(node_val)
	all_terminals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["static_score"]) > float(b["static_score"])
	)

	var reply_candidates: Array[Dictionary] = []
	var added_keys: Dictionary = {}
	if use_diverse_root_lines:
		# Pass 1: Guarantee the strongest completed line from each distinct strategic root category
		var seen_terminal_cats: Dictionary = {}
		for candidate in all_terminals:
			var c_cat: String = str(candidate.get("root_line_category", ""))
			if c_cat.is_empty() or seen_terminal_cats.has(c_cat):
				continue
			var c_key: String = str(candidate["actions"])
			if added_keys.has(c_key):
				continue
			reply_candidates.append(candidate)
			added_keys[c_key] = true
			seen_terminal_cats[c_cat] = true
			if reply_candidates.size() >= MAX_TERMINAL_STATES_FOR_OPPONENT_REPLY - 1:
				break
	# Pass 2: Fill remaining slots with highest static_score candidates
	for candidate in all_terminals:
		if reply_candidates.size() >= MAX_TERMINAL_STATES_FOR_OPPONENT_REPLY - 1:
			break
		var c_key: String = str(candidate["actions"])
		if added_keys.has(c_key):
			continue
		reply_candidates.append(candidate)
		added_keys[c_key] = true

	# Always include the 0-action "end turn immediately" state for comparison
	var root_key_str: String = str(root_node["actions"])
	if not added_keys.has(root_key_str):
		reply_candidates.append(root_node)
		added_keys[root_key_str] = true

	# Also guarantee at least one defensive/non-flooding plan is evaluated if present
	var has_defensive_candidate: bool = false
	for existing in reply_candidates:
		if bool(existing["has_defensive_play"]):
			has_defensive_candidate = true
			break
	if not has_defensive_candidate:
		for candidate in all_terminals:
			if bool(candidate["has_defensive_play"]):
				reply_candidates.append(candidate)
				break

	var evaluated_plans: Array[Dictionary] = []
	for terminal_node in reply_candidates:
		var pre_state: BotSimStateScript = terminal_node["state"]
		var pre_eval: float = float(terminal_node["static_score"])
		var reply_state: BotSimStateScript = pre_state.clone_state()
		reply_state.advance_to_opponent_turn(bot_player_id)
		var opp_found_lethal: bool = simulate_opponent_greedy_reply(reply_state, enemy_player_id, lookahead_plies >= 3.0)
		var post_eval: float = evaluate_state_static(reply_state, bot_player_id, archetype, policy)
		var is_doomed_reply: bool = opp_found_lethal or reply_state.get_emperor_hp(bot_player_id) <= 0
		if is_doomed_reply:
			var enemy_hp_left: int = maxi(0, reply_state.get_emperor_hp(enemy_player_id))
			if is_aggro_archetype(archetype):
				# Still rank maximizing face damage / pressure highest even if opponent has visible lethal!
				post_eval = -50000.0 - float(enemy_hp_left) * 50.0 + float(pre_eval) * 0.1
			else:
				# Non-aggro doomed-turn fightback: reward reducing lethal excess (clearing enemy attackers,
				# raising Emperor effective HP/armor) and preserving board strength (+pre_eval * 0.15)
				# so the bot fights instead of surrendering with 0 actions!
				var pre_my_emp_idx: int = pre_state.get_emperor_unit_index(bot_player_id)
				var pre_my_eff_hp: int = pre_state.get_emperor_hp(bot_player_id)
				if pre_my_emp_idx >= 0:
					pre_my_eff_hp += maxi(0, pre_state.units[pre_my_emp_idx].artifact_health)
				var pre_enemy_atk: int = 0
				for pre_u in pre_state.units:
					if pre_u.alive and pre_u.owner_id == enemy_player_id and not pre_u.is_face_down:
						pre_enemy_atk += maxi(0, pre_state.get_effective_attack_damage(pre_u))
				var lethal_excess: int = maxi(0, pre_enemy_atk - pre_my_eff_hp)
				post_eval = -50000.0 - float(enemy_hp_left) * 5.0 - float(lethal_excess) * 18.0 + float(pre_my_eff_hp) * 6.0 + float(pre_eval) * 0.15
		var hidden_risk: float = 0.0 if is_doomed_reply else compute_hidden_hand_risk_penalty(reply_state, bot_player_id, enemy_player_id, archetype, policy, pre_state.faceup_heroes_played_this_turn, terminal_node["actions"])
		# Penalize ending the turn with unspent temporary 1-turn ATK buffs (Heart Devourer / Sinhika / Insane Contract)!
		var wasted_temp_buff_penalty: float = 0.0
		for pre_u in pre_state.units:
			if pre_u.alive and pre_u.owner_id == bot_player_id and pre_u.temp_attack_bonus > 0:
				if pre_u.can_attack or pre_u.attacks_remaining > 0:
					wasted_temp_buff_penalty += 14.0 + float(pre_u.temp_attack_bonus) * 2.5
		# Archetype-calibrated reply blend: Aggro races face harder instead of over-respecting defensive counter-swings,
		# while Control/Fortress/OTK prioritize post-reply board stability (0.30/0.70).
		var pre_weight: float = 0.30
		if archetype in ["aggro_meta", "aggro_synergy", "aggro_burst"]:
			pre_weight = 0.62
		elif archetype in ["tempo", "midrange_tempo", "token_swarm"]:
			pre_weight = 0.52
		pre_weight = clampf(pre_weight + float(active_matchup_profile.get("reply_pre_weight_shift", 0.0)), 0.22, 0.72)
		var post_weight: float = 1.0 - pre_weight
		var final_score: float = pre_weight * pre_eval + post_weight * post_eval - hidden_risk - wasted_temp_buff_penalty - float((terminal_node["actions"] as Array).size()) * 0.06
		evaluated_plans.append({
			"node": terminal_node,
			"final_score": final_score,
			"pre_eval": pre_eval,
			"post_eval": post_eval,
			"hidden_risk": hidden_risk,
			"opp_lethal": opp_found_lethal,
			"reply_state": reply_state if lookahead_plies > 1.5 else null,
		})

	evaluated_plans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var score_a: float = float(a["final_score"])
		var score_b: float = float(b["final_score"])
		if absf(score_a - score_b) < 0.05:
			return ((a["node"]["actions"]) as Array).size() < ((b["node"]["actions"]) as Array).size()
		return score_a > score_b
	)

	# Optional multi-turn lookahead (2.0 = +My T2, 2.5 = +Opp R2, 3.0 = +My T3, etc.)
	# Applied only to top LOOKAHEAD_TOP_CANDIDATES post-reply states with per-turn discounting.
	if lookahead_plies > 1.5 and evaluated_plans.size() > 1:
		var lookahead_deadline: int = start_msec + effective_time_budget_msec + LOOKAHEAD_TIME_BUDGET_MSEC
		var extra_half_turns: int = int(round((lookahead_plies - 1.5) * 2.0))
		var top_n: int = mini(LOOKAHEAD_TOP_CANDIDATES, evaluated_plans.size())
		var lookahead_indices: Array[int] = []
		if use_diverse_root_lines:
			var seen_lk_cats: Dictionary = {}
			for idx_lk in range(evaluated_plans.size()):
				var e_cat: String = str(evaluated_plans[idx_lk]["node"].get("root_line_category", ""))
				if not e_cat.is_empty() and not seen_lk_cats.has(e_cat) and not bool(evaluated_plans[idx_lk].get("opp_lethal", false)):
					lookahead_indices.append(idx_lk)
					seen_lk_cats[e_cat] = true
					if lookahead_indices.size() >= top_n:
						break
			for idx_lk in range(evaluated_plans.size()):
				if lookahead_indices.size() >= top_n:
					break
				if not lookahead_indices.has(idx_lk):
					lookahead_indices.append(idx_lk)
		else:
			for idx_lk in range(top_n):
				lookahead_indices.append(idx_lk)

		for cand_idx in lookahead_indices:
			if Time.get_ticks_msec() >= lookahead_deadline:
				timed_out = true
				break
			var entry: Dictionary = evaluated_plans[cand_idx]
			if bool(entry.get("opp_lethal", false)):
				continue
			var r_state: BotSimStateScript = entry.get("reply_state")
			if r_state == null:
				continue
			var future_bonus: float = evaluate_future_lookahead(
				r_state,
				bot_player_id,
				enemy_player_id,
				archetype,
				policy,
				extra_half_turns,
				lookahead_deadline
			)
			entry["final_score"] = float(entry["final_score"]) + future_bonus
			# Expert 4.0 lightweight 3-world determinization (wipe, single-target removal, tempo/heal counter-push)
			if lookahead_plies >= 3.5:
				var world_delta: float = evaluate_three_world_determinization(
					entry["node"]["state"],
					r_state,
					float(entry["post_eval"]),
					bot_player_id,
					enemy_player_id,
					archetype,
					policy
				)
				entry["final_score"] = float(entry["final_score"]) + world_delta

		evaluated_plans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var score_a: float = float(a["final_score"])
			var score_b: float = float(b["final_score"])
			if absf(score_a - score_b) < 0.05:
				return ((a["node"]["actions"]) as Array).size() < ((b["node"]["actions"]) as Array).size()
			return score_a > score_b
		)

	var best_entry: Dictionary = evaluated_plans[0]
	var best_node: Dictionary = best_entry["node"]
	var top_summaries: Array[Dictionary] = []
	for idx in range(mini(4, evaluated_plans.size())):
		var entry: Dictionary = evaluated_plans[idx]
		top_summaries.append(summarize_plan_node(entry["node"], float(entry["final_score"])))

	var evaluated_categories: Array[String] = []
	var seen_eval_cat_set: Dictionary = {}
	for entry in evaluated_plans:
		var ec: String = str(entry["node"].get("root_line_category", ""))
		if not ec.is_empty() and not seen_eval_cat_set.has(ec):
			seen_eval_cat_set[ec] = true
			evaluated_categories.append(ec)

	var elapsed_total: int = Time.get_ticks_msec() - start_msec
	return {
		"actions": best_node["actions"],
		"step_fingerprints": best_node["step_fingerprints"],
		"score": float(best_entry["final_score"]),
		"is_lethal": false,
		"elapsed_msec": elapsed_total,
		"timed_out": timed_out,
		"top_plans": top_summaries,
		"selected_line_category": str(best_node.get("root_line_category", "")),
		"root_categories_evaluated": evaluated_categories,
	}


func evaluate_future_lookahead(
	post_r1_state: BotSimStateScript,
	bot_player_id: int,
	enemy_player_id: int,
	archetype: String,
	policy: Dictionary,
	extra_half_turns: int,
	deadline_msec: int
) -> float:
	var future_state: BotSimStateScript = post_r1_state.clone_state()
	var is_aggro: bool = is_aggro_archetype(archetype)
	var last_my_turn_eval: float = 0.0
	var has_my_turn_eval: bool = false
	var terminal_eval: float = 0.0
	var terminal_discount: float = 0.0
	var completed_any_step: bool = false

	for half_step in range(extra_half_turns):
		if Time.get_ticks_msec() >= deadline_msec:
			break
		var is_my_turn: bool = (half_step % 2) == 0
		var future_turn_index: int = int(half_step >> 1) + 1 # 1 = T2/R2, 2 = T3/R3, 3 = T4/R4, 4 = T5
		var discount: float = pow(LOOKAHEAD_TURN_DISCOUNT, float(future_turn_index))

		if is_my_turn:
			future_state.advance_to_opponent_turn(enemy_player_id)
			var rollout_res: Dictionary = simulate_my_future_turn_rollout(
				future_state,
				bot_player_id,
				enemy_player_id,
				archetype,
				policy,
				deadline_msec
			)
			future_state = rollout_res["state"]
			if bool(rollout_res["is_lethal"]) or future_state.get_emperor_hp(enemy_player_id) <= 0:
				# Bounded, opponent-hand-discounted tactical clock bonus for unopposed rollout lethals!
				# Never return +15400/+4658 here because simulate_opponent_greedy_reply does not play hand cards,
				# which previously swamped real Turn-1 board/HP decisions (e.g. dropping opp from 3 HP to 1 HP).
				var opp_p_lk: Dictionary = future_state.get_player_dict(enemy_player_id)
				var opp_hand_lk: int = int(opp_p_lk["hand_count"])
				var opp_ap_lk: int = int(opp_p_lk["max_ap"])
				var hand_discount: float = clampf(1.0 - float(opp_hand_lk) * 0.08, 0.45, 1.0) if opp_ap_lk >= 3 else 1.0
				var base_clock: float = 65.0 if is_aggro else 50.0
				if future_turn_index == 2:
					base_clock = 28.0 if is_aggro else 22.0
				elif future_turn_index >= 3:
					base_clock = 12.0 if is_aggro else 10.0
				var post_r1_enemy_hp: int = maxi(0, post_r1_state.get_emperor_hp(enemy_player_id))
				var hp_pressure_tiebreak: float = float(20 - mini(20, post_r1_enemy_hp)) * (1.6 if is_aggro else 0.9)
				return (base_clock * hand_discount + hp_pressure_tiebreak) * discount
			last_my_turn_eval = float(rollout_res["score"])
			has_my_turn_eval = true
			terminal_eval = last_my_turn_eval
			terminal_discount = discount
			completed_any_step = true
		else:
			future_state.advance_to_opponent_turn(bot_player_id)
			var opp_lethal: bool = simulate_opponent_greedy_reply(future_state, enemy_player_id)
			if opp_lethal or future_state.get_emperor_hp(bot_player_id) <= 0:
				var enemy_hp_left: int = maxi(0, future_state.get_emperor_hp(enemy_player_id))
				if is_aggro:
					# Soften speculative R2/R3 death penalty for Aggro (R1 lethal is already guarded at -50,000)
					# so Aggro keeps racing face instead of panicking over unmodeled future-turn replies.
					return (-120.0 - float(enemy_hp_left) * 8.0) * discount
				var non_aggro_death_pen: float = -18000.0 if future_turn_index == 1 else -350.0
				return non_aggro_death_pen * discount
			var after_opp_eval: float = evaluate_state_static(future_state, bot_player_id, archetype, policy)
			# For Aggro on opponent-ending horizons (2.5/3.5/4.5), blend with our preceding turn's pressure
			# just like 1.5 blends pre_eval/post_eval, preventing odd-horizon defensive paralysis.
			if is_aggro and has_my_turn_eval:
				terminal_eval = 0.50 * last_my_turn_eval + 0.50 * after_opp_eval
			else:
				terminal_eval = after_opp_eval
			terminal_discount = discount
			completed_any_step = true

	if not completed_any_step:
		return 0.0
	# Blend only the terminal future state with a modest weight (never subtracting baseline_post_eval)
	# so Turn-1 board quality always stays strongly positive and sandbagging never beats curving out.
	var terminal_weight: float = 0.15 if is_aggro else 0.22
	return terminal_eval * terminal_discount * terminal_weight


func simulate_my_future_turn_rollout(
	start_state: BotSimStateScript,
	bot_player_id: int,
	enemy_player_id: int,
	archetype: String,
	policy: Dictionary,
	deadline_msec: int
) -> Dictionary:
	var best_state: BotSimStateScript = start_state
	var best_score: float = evaluate_state_static(start_state, bot_player_id, archetype, policy)
	var current_beam: Array[Dictionary] = [{"state": start_state, "score": best_score}]
	var empty_root_cands: Array[Dictionary] = []
	var empty_validator := Callable()

	for _depth in range(LOOKAHEAD_FUTURE_DEPTH):
		if Time.get_ticks_msec() >= deadline_msec:
			break
		var next_map: Dictionary = {}
		for node in current_beam:
			if Time.get_ticks_msec() >= deadline_msec:
				break
			var sim_s: BotSimStateScript = node["state"]
			var actions: Array[Dictionary] = generate_pruned_sim_actions(
				sim_s,
				bot_player_id,
				archetype,
				policy,
				false,
				empty_root_cands,
				empty_validator,
				LOOKAHEAD_FUTURE_BRANCH_CAP
			)
			for act in actions:
				var next_s: BotSimStateScript = sim_s.clone_state()
				if not next_s.apply_action(act, bot_player_id):
					continue
				if next_s.get_emperor_hp(enemy_player_id) <= 0:
					return {"state": next_s, "score": 100000.0, "is_lethal": true}
				var sc: float = evaluate_state_static(next_s, bot_player_id, archetype, policy)
				if sc > best_score:
					best_score = sc
					best_state = next_s
				var tk: String = next_s.compute_transposition_key()
				if (not next_map.has(tk)) or sc > float(next_map[tk]["score"]):
					next_map[tk] = {"state": next_s, "score": sc}
		if next_map.is_empty():
			break
		var next_beam: Array[Dictionary] = []
		for v in next_map.values():
			next_beam.append(v)
		next_beam.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["score"]) > float(b["score"])
		)
		if next_beam.size() > LOOKAHEAD_FUTURE_BEAM_WIDTH:
			next_beam.resize(LOOKAHEAD_FUTURE_BEAM_WIDTH)
		current_beam = next_beam

	return {"state": best_state, "score": best_score, "is_lethal": false}


func evaluate_three_world_determinization(
	pre_state: BotSimStateScript,
	reply_state: BotSimStateScript,
	base_post_eval: float,
	bot_player_id: int,
	enemy_player_id: int,
	archetype: String,
	policy: Dictionary
) -> float:
	var enemy_p: Dictionary = reply_state.get_player_dict(enemy_player_id)
	var enemy_hand: int = int(enemy_p["hand_count"])
	var enemy_ap: int = int(enemy_p["current_ap"])
	if enemy_hand <= 0 or enemy_ap < 3:
		return 0.0

	var is_aggro: bool = is_aggro_archetype(archetype)
	var enemy_emp_id: String = str(enemy_p["emperor_id"])
	var spells_locked: bool = reply_state.is_spell_casting_locked()
	var game_round_w: int = reply_state.game_round
	var my_next_ap: int = mini(BotSimStateScript.OVERALL_MAX_AP, int(pre_state.get_player_dict(bot_player_id)["max_ap"]) + 1)
	var hand_reach_next_turn: int = estimate_hand_burn_and_charge_reach(pre_state, bot_player_id, my_next_ap)

	var weighted_delta_sum: float = 0.0
	var total_weight: float = 0.0

	# World 1: Board-Wipe / AoE World (T7+ LP Blood Offering / Wrath of God / Elel / Jarri)
	# T1-T4: almost no full-board wipes exist -> weight = 0.0 so Aggro pushes clean board pressure!
	var w1_weight: float = 0.0
	if not spells_locked and enemy_hand >= 2:
		if game_round_w >= 7 and enemy_ap >= 7:
			w1_weight = 0.35 if enemy_emp_id == "Emperor of Lost Paradise" else 0.22
		elif game_round_w >= 5 and enemy_ap >= 5 and enemy_emp_id != "Emperor of Lost Paradise":
			w1_weight = 0.08
	if w1_weight > 0.0:
		var w1_state: BotSimStateScript = reply_state.clone_state()
		var wiped_any: bool = false
		if enemy_emp_id == "Emperor of Lost Paradise" and enemy_ap >= 7:
			var bo_victims: Array[int] = []
			for idx in range(w1_state.units.size()):
				var u: BotSimStateScript.SimUnit = w1_state.units[idx]
				if u.alive and not u.is_face_down and not u.is_emperor and u.card_type == int(GameConstantsScript.CardType.HERO) and not u.has_any_debuff():
					bo_victims.append(idx)
			if bo_victims.size() >= 2:
				for v_idx in bo_victims:
					w1_state.destroy_unit(v_idx, true)
				wiped_any = true
		else:
			# Veda / Onmyodo AoE / Wrath of God: remove top exposed hero or deal 2 AoE
			var top_u_idx: int = -1
			var top_u_val: float = -1.0
			var my_exposed_cnt: int = 0
			for idx in range(w1_state.units.size()):
				var u: BotSimStateScript.SimUnit = w1_state.units[idx]
				if u.alive and u.owner_id == bot_player_id and not u.is_face_down and not u.is_emperor and u.card_type == int(GameConstantsScript.CardType.HERO):
					my_exposed_cnt += 1
					if not u.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) and not u.has_status_bit(BotSimStateScript.STATUS_INVIS):
						var uv: float = estimate_sim_unit_value(u, false)
						if uv > top_u_val:
							top_u_val = uv
							top_u_idx = idx
			if my_exposed_cnt >= 3 and game_round_w >= 7:
				for idx in range(w1_state.units.size()):
					var u2: BotSimStateScript.SimUnit = w1_state.units[idx]
					if u2.alive and u2.owner_id == bot_player_id and not u2.is_face_down and not u2.is_emperor and u2.card_type == int(GameConstantsScript.CardType.HERO):
						w1_state.apply_damage_to_unit(idx, 2, -1, false, false)
				wiped_any = true
			elif top_u_idx >= 0:
				w1_state.destroy_unit(top_u_idx, true)
				wiped_any = true
		if wiped_any:
			var w1_eval: float = evaluate_state_static(w1_state, bot_player_id, archetype, policy)
			# Reward forcing lethal THROUGH a board wipe via remaining hand burn/Charge reach!
			var enemy_hp_w1: int = w1_state.get_emperor_hp(enemy_player_id)
			if is_aggro and enemy_hp_w1 > 0 and hand_reach_next_turn >= enemy_hp_w1:
				w1_eval += 32.0
			weighted_delta_sum += (w1_eval - base_post_eval) * w1_weight
			total_weight += w1_weight

	# World 2: Single-Target Removal World (Sappo Feruso / Grendel / Heros / Grim Reaper / Naruto)
	var w2_weight: float = 0.22 if game_round_w <= 4 else 0.30
	if enemy_hand >= 1 and enemy_ap >= 3:
		var w2_state: BotSimStateScript = reply_state.clone_state()
		var best_victim_idx: int = -1
		var best_victim_val: float = -1.0
		for idx in range(w2_state.units.size()):
			var u: BotSimStateScript.SimUnit = w2_state.units[idx]
			if u.alive and u.owner_id == bot_player_id and not u.is_face_down and not u.is_emperor and u.card_type == int(GameConstantsScript.CardType.HERO):
				if u.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or u.has_status_bit(BotSimStateScript.STATUS_INVIS):
					continue
				var uv: float = estimate_sim_unit_value(u, false)
				if uv > best_victim_val:
					best_victim_val = uv
					best_victim_idx = idx
		if best_victim_idx >= 0:
			if enemy_ap >= 5 and not spells_locked:
				w2_state.destroy_unit(best_victim_idx, true)
			else:
				w2_state.apply_damage_to_unit(best_victim_idx, 3, -1, false, false)
			var w2_eval: float = evaluate_state_static(w2_state, bot_player_id, archetype, policy)
			weighted_delta_sum += (w2_eval - base_post_eval) * w2_weight
			total_weight += w2_weight

	# World 3: Tempo / Heal Counter-Push World (Nintu +4 heal + blocker, Lamastu +3 heal, Ereshkigal)
	var w3_weight: float = 0.18 if game_round_w <= 4 else 0.30
	if enemy_hand >= 1 and enemy_ap >= 4:
		var w3_state: BotSimStateScript = reply_state.clone_state()
		var en_emp_idx_w3: int = w3_state.get_emperor_unit_index(enemy_player_id)
		var modified_w3: bool = false
		if en_emp_idx_w3 >= 0:
			var en_emp_w3: BotSimStateScript.SimUnit = w3_state.units[en_emp_idx_w3]
			if en_emp_w3.current_health < en_emp_w3.max_health:
				var heal_amt_w3: int = 4 if en_emp_w3.current_health <= 16 else 3
				w3_state.heal_unit(en_emp_idx_w3, heal_amt_w3)
				modified_w3 = true
			var blocker_slot_w3: int = w3_state.find_first_empty_slot_near(en_emp_idx_w3)
			if blocker_slot_w3 >= 0:
				w3_state.spawn_synthetic_unit("SimulatedBlocker", enemy_player_id, blocker_slot_w3, 3, 4, 0, false, int(GameConstantsScript.CardType.HERO), 1, 1, 4)
				modified_w3 = true
		if modified_w3:
			var w3_eval: float = evaluate_state_static(w3_state, bot_player_id, archetype, policy)
			weighted_delta_sum += (w3_eval - base_post_eval) * w3_weight
			total_weight += w3_weight

	if total_weight <= 0.0:
		return 0.0
	var blend_scale: float = 0.24 if is_aggro else 0.18
	return clampf((weighted_delta_sum / total_weight) * blend_scale, -28.0, 28.0)


func summarize_plan_node(plan_node: Dictionary, score_value: float) -> Dictionary:
	var action_list: Array = plan_node["actions"]
	var labels: Array[String] = []
	for act in action_list:
		labels.append(str(act.get("reason", act.get("type", "?"))))
	var summary_text: String = " -> ".join(labels) if not labels.is_empty() else "End turn"
	return {
		"type": str(action_list[0].get("type", "end_turn")) if not action_list.is_empty() else "end_turn",
		"score": score_value,
		"reason": summary_text,
	}


func is_defensive_action(action_dict: Dictionary, sim_state: BotSimStateScript) -> bool:
	var action_type: String = str(action_dict.get("type", ""))
	if action_type == "play_card":
		if bool(action_dict.get("is_face_down", false)):
			return true
		var key: String = str(action_dict.get("card_key", ""))
		if BotCardTaggerScript.is_defender_unit(key) or BotCardTaggerScript.has_tag(BotCardTaggerScript.get_profile_by_id(key), BotCardTaggerScript.TAG_HEAL):
			return true
	elif action_type == "cast_spell":
		var key: String = str(action_dict.get("card_key", ""))
		if key in ["Cursed Mirror", "Iron Body", "Fair Trade", "Blood Offering", "Pious Prayer", "Forbidden Fruit"]:
			return true
	elif action_type == "attack":
		var def_idx: int = sim_state.find_living_unit_index_by_name(str(action_dict.get("defender_name", "")))
		if def_idx >= 0 and not sim_state.units[def_idx].is_emperor:
			return true
	return false


func classify_strategic_line_category(action_dict: Dictionary, sim_state: BotSimStateScript, acting_player_id: int) -> String:
	var action_type: String = str(action_dict.get("type", ""))
	var enemy_id: int = sim_state.get_enemy_id(acting_player_id)
	var enemy_emp_idx: int = sim_state.get_emperor_unit_index(enemy_id)
	var enemy_emp_slot: int = sim_state.units[enemy_emp_idx].slot_index if enemy_emp_idx >= 0 else -1

	match action_type:
		"attack":
			var def_idx: int = sim_state.find_living_unit_index_by_name(str(action_dict.get("defender_name", "")))
			if def_idx >= 0 and sim_state.units[def_idx].is_emperor:
				return LINE_FACE_AGGRO
			return LINE_REMOVAL_TRADE
		"move":
			var mover_idx: int = sim_state.find_living_unit_index_by_name(str(action_dict.get("card_name", "")))
			var dest_slot: int = sim_state.get_slot_index_by_name(StringName(str(action_dict.get("slot_name", ""))))
			if mover_idx >= 0 and dest_slot >= 0:
				var mover: BotSimStateScript.SimUnit = sim_state.units[mover_idx]
				if not mover.is_emperor and sim_state.can_sim_unit_attack_flag(mover) and sim_state.get_effective_attack_damage(mover) > 0:
					if enemy_emp_slot >= 0:
						var old_dist: int = sim_state.compute_grid_distance(mover.slot_index, enemy_emp_slot)
						var new_dist: int = sim_state.compute_grid_distance(dest_slot, enemy_emp_slot)
						if new_dist <= mover.attack_range or new_dist < old_dist:
							return LINE_FACE_AGGRO
					for enemy_unit in sim_state.units:
						if enemy_unit.alive and enemy_unit.owner_id == enemy_id and not enemy_unit.is_emperor and enemy_unit.slot_index >= 0:
							if sim_state.compute_grid_distance(dest_slot, enemy_unit.slot_index) <= mover.attack_range:
								return LINE_REMOVAL_TRADE
			return LINE_DEV_SET_AMBUSH
		"cast_spell":
			var spell_key: String = str(action_dict.get("card_key", ""))
			var target_names: Array = action_dict.get("target_card_names", [])
			if spell_key == "Sacrificial Heal":
				return LINE_FACE_AGGRO
			if spell_key == "Forbidden Fruit" and not target_names.is_empty():
				var t_idx: int = sim_state.find_living_unit_index_by_name(str(target_names[0]))
				if t_idx >= 0 and sim_state.units[t_idx].is_emperor and sim_state.units[t_idx].owner_id == enemy_id:
					return LINE_FACE_AGGRO
			var spell_prof: Dictionary = BotCardTaggerScript.get_profile_by_id(spell_key)
			var spell_tags: int = int(spell_prof.get("tags", 0))
			if spell_key in SINGLE_TARGET_KILL_SPELLS or SINGLE_TARGET_DAMAGE_SPELLS.has(spell_key) or spell_key in ["Blood Offering", "Calamity", "Naruto", "Mad Nightmare", "Soul Freeze", "Curse"]:
				return LINE_REMOVAL_TRADE
			if (spell_tags & (BotCardTaggerScript.TAG_HARD_REMOVAL | BotCardTaggerScript.TAG_DAMAGE_REMOVAL | BotCardTaggerScript.TAG_AOE_CLEAR)) != 0:
				return LINE_REMOVAL_TRADE
			if (spell_tags & BotCardTaggerScript.TAG_FACE_BURN) != 0:
				return LINE_FACE_AGGRO
			return LINE_SPELL_SKILL_SETUP
		"emperor_skill", "extra_draw":
			return LINE_SPELL_SKILL_SETUP
		"flip":
			return LINE_DEV_SET_AMBUSH
		"play_card":
			if bool(action_dict.get("is_face_down", false)):
				return LINE_DEV_SET_AMBUSH
			var card_key: String = str(action_dict.get("card_key", ""))
			var card_name: String = str(action_dict.get("card_name", ""))
			var card_type: int = int(GameConstantsScript.CardType.HERO)
			var has_charge: bool = false
			for hc in sim_state.hand_cards:
				if not hc.used and (hc.node_name == card_name or hc.card_key == card_key):
					card_type = hc.card_type
					has_charge = (hc.innate_status_mask & BotSimStateScript.status_bit(BotSimStateScript.STATUS_CHARGE)) != 0
					break
			if card_type == int(GameConstantsScript.CardType.ARTIFACT) or card_type == int(GameConstantsScript.CardType.PLOY):
				return LINE_SPELL_SKILL_SETUP
			var play_targets: Array = action_dict.get("target_card_names", [])
			for raw_t in play_targets:
				var pt_idx: int = sim_state.find_living_unit_index_by_name(str(raw_t))
				if pt_idx >= 0 and sim_state.units[pt_idx].owner_id == enemy_id and not sim_state.units[pt_idx].is_emperor:
					return LINE_REMOVAL_TRADE
			var card_prof: Dictionary = BotCardTaggerScript.get_profile_by_id(card_key)
			var card_tags: int = int(card_prof.get("tags", 0))
			if has_charge or card_key in ["Dimme", "Erge", "Jall", "Futakuchi-onna", "Eratemu", "Kasha", "Shuten Douji"] or (card_tags & BotCardTaggerScript.TAG_FACE_BURN) != 0:
				return LINE_FACE_AGGRO
			if (card_tags & (BotCardTaggerScript.TAG_HARD_REMOVAL | BotCardTaggerScript.TAG_DAMAGE_REMOVAL | BotCardTaggerScript.TAG_AOE_CLEAR)) != 0 or card_key in ["Sappo Feruso", "Grendel", "Heros", "Befana", "Enma", "Shiva", "Asura"]:
				return LINE_REMOVAL_TRADE
			return LINE_DEV_SET_AMBUSH
	return LINE_DEV_SET_AMBUSH


func select_diverse_beam_nodes(candidates: Array[Dictionary], target_width: int, max_per_category: int) -> Array[Dictionary]:
	if candidates.size() <= target_width:
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("beam_score", a["static_score"])) > float(b.get("beam_score", b["static_score"]))
		)
		return candidates

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("beam_score", a["static_score"])) > float(b.get("beam_score", b["static_score"]))
	)
	var selected: Array[Dictionary] = []
	var selected_indices: Dictionary = {}
	var category_counts: Dictionary = {}

	# Pass 1: Keep the highest-scoring node from each distinct strategic line category
	for idx in range(candidates.size()):
		var cat: String = str(candidates[idx].get("root_line_category", ""))
		if cat.is_empty() or category_counts.has(cat):
			continue
		selected.append(candidates[idx])
		selected_indices[idx] = true
		category_counts[cat] = 1
		if selected.size() >= target_width:
			return selected

	# Pass 2: Fill remaining slots by beam_score while respecting per-category cap
	for idx in range(candidates.size()):
		if selected_indices.has(idx):
			continue
		var cat: String = str(candidates[idx].get("root_line_category", ""))
		if int(category_counts.get(cat, 0)) >= max_per_category:
			continue
		selected.append(candidates[idx])
		selected_indices[idx] = true
		category_counts[cat] = int(category_counts.get(cat, 0)) + 1
		if selected.size() >= target_width:
			return selected

	# Pass 3: Fill any leftover slots purely by beam_score
	for idx in range(candidates.size()):
		if selected_indices.has(idx):
			continue
		selected.append(candidates[idx])
		if selected.size() >= target_width:
			break
	return selected


func generate_pruned_sim_actions(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	archetype: String,
	policy: Dictionary,
	is_root: bool,
	root_candidates: Array[Dictionary],
	legal_validator_callable: Callable,
	branch_cap: int = MAX_BRANCHES_PER_STATE,
	use_diverse_root_lines: bool = false
) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	var seen_signatures: Dictionary = {}

	var has_better_emp_artifact: bool = false
	for h_card in sim_state.hand_cards:
		if not h_card.used and h_card.card_type == int(GameConstantsScript.CardType.ARTIFACT):
			if h_card.card_key in ["Prickly Robe", "Vajra", "Jade Sphere", "Kaumodaki", "Mystical Bell"]:
				has_better_emp_artifact = true
				break

	if is_root:
		# Seed directly from BotAI's validated root candidates first!
		var sorted_root := root_candidates.duplicate()
		sorted_root.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("score", -9999.0)) > float(b.get("score", -9999.0))
		)
		var root_seed_limit: int = branch_cap * 2 if use_diverse_root_lines else branch_cap
		for cand in sorted_root:
			if str(cand.get("type", "")) == "end_turn":
				continue
			if float(cand.get("score", 0.0)) < -15.0:
				continue
			if has_better_emp_artifact and str(cand.get("type", "")) == "emperor_skill":
				var my_e_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
				if my_e_idx >= 0:
					var my_e_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(sim_state.units[my_e_idx].card_key)
					if str(my_e_profile.get("emperor_skill_kind", "")) == "equip_artifact":
						continue # Never waste 2 AP on Katar only to overwrite it with a real Emperor artifact!
			if str(cand.get("type", "")) == "play_card":
				var cand_slot_idx: int = sim_state.get_slot_index_by_name(StringName(str(cand.get("slot_name", ""))))
				if cand_slot_idx >= 0 and sim_state.slot_occupant[cand_slot_idx] >= 0:
					var occ_unit: BotSimStateScript.SimUnit = sim_state.units[sim_state.slot_occupant[cand_slot_idx]]
					var cand_art_key: String = str(cand.get("card_key", ""))
					if occ_unit.artifact_name != "" and occ_unit.artifact_name != "Katar" and occ_unit.artifact_turns >= 2:
						var is_strict_weapon_upgrade: bool = false
						if cand_art_key != occ_unit.artifact_name and not (occ_unit.artifact_name == "Prickly Robe" and archetype == "otk_combo"):
							var cand_name_art: String = str(cand.get("card_name", ""))
							for hc_art in sim_state.hand_cards:
								if not hc_art.used and hc_art.node_name == cand_name_art and hc_art.card_type == int(GameConstantsScript.CardType.ARTIFACT):
									if hc_art.artifact_bonus_attack > occ_unit.artifact_attack or (hc_art.artifact_bonus_attack + hc_art.artifact_bonus_health) >= (occ_unit.artifact_attack + occ_unit.artifact_health + 2):
										is_strict_weapon_upgrade = true
									break
						if not is_strict_weapon_upgrade and not (cand_art_key == "Prickly Robe" and archetype == "otk_combo") and float(cand.get("score", 0.0)) < 1500.0:
							continue # Never overwrite a fresh undamaged artifact with a sidegrade/downgrade!
			var clean_cand: Dictionary = cand.duplicate()
			var sig: String = make_action_signature(clean_cand)
			if not seen_signatures.has(sig):
				seen_signatures[sig] = true
				pool.append(clean_cand)
				if pool.size() >= root_seed_limit:
					break

	# Supplement with pure-data sim generator (discovers sacrificial Taunt clears, alternate slots,
	# post-spell/post-move follow-ups, and multi-card combos!)
	var pool_idx_by_sig: Dictionary = {}
	for p_i in range(pool.size()):
		pool_idx_by_sig[make_action_signature(pool[p_i])] = p_i
	var extra_actions: Array[Dictionary] = generate_sim_actions_raw(sim_state, acting_player_id, archetype, policy)
	for extra in extra_actions:
		var sig: String = make_action_signature(extra)
		if seen_signatures.has(sig):
			if pool_idx_by_sig.has(sig):
				var existing_act: Dictionary = pool[int(pool_idx_by_sig[sig])]
				var existing_pre: float = float(existing_act.get("pre_score", existing_act.get("score", 0.0)))
				var extra_pre: float = float(extra.get("pre_score", extra.get("score", 0.0)))
				if extra_pre > existing_pre:
					existing_act["pre_score"] = extra_pre
			continue
		if is_root and legal_validator_callable.is_valid():
			if not bool(legal_validator_callable.call(extra)):
				continue
		seen_signatures[sig] = true
		pool_idx_by_sig[sig] = pool.size()
		pool.append(extra)

	if pool.size() > branch_cap:
		pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("pre_score", a.get("score", 0.0))) > float(b.get("pre_score", b.get("score", 0.0)))
		)
		var pruned: Array[Dictionary] = []
		var picked_sigs: Dictionary = {}
		if is_root and use_diverse_root_lines:
			# Partition root candidates by strategic line category so every distinct opening line
			# (Face/Aggro, Removal/Trade, Dev/Set Ambush, Spell/Skill Setup) survives root pruning.
			var cat_counts: Dictionary = {}
			for act in pool:
				var cat: String = classify_strategic_line_category(act, sim_state, acting_player_id)
				if cat_counts.has(cat):
					continue
				pruned.append(act)
				picked_sigs[make_action_signature(act)] = true
				cat_counts[cat] = 1
				if pruned.size() >= branch_cap:
					break
			if pruned.size() < branch_cap:
				for act in pool:
					var sig: String = make_action_signature(act)
					if picked_sigs.has(sig):
						continue
					var cat: String = classify_strategic_line_category(act, sim_state, acting_player_id)
					if int(cat_counts.get(cat, 0)) >= 3:
						continue
					pruned.append(act)
					picked_sigs[sig] = true
					cat_counts[cat] = int(cat_counts.get(cat, 0)) + 1
					if pruned.size() >= branch_cap:
						break
		else:
			# Always keep highest pre-score plus diversity across action types
			var type_counts: Dictionary = {}
			for act in pool:
				var atype: String = str(act.get("type", ""))
				var count_so_far: int = int(type_counts.get(atype, 0))
				var cap: int = 3 if atype in ["attack", "play_card", "cast_spell"] else 2
				if count_so_far < cap:
					pruned.append(act)
					picked_sigs[make_action_signature(act)] = true
					type_counts[atype] = count_so_far + 1
					if pruned.size() >= branch_cap:
						break
		if pruned.size() < branch_cap:
			for act in pool:
				var sig: String = make_action_signature(act)
				if not picked_sigs.has(sig):
					pruned.append(act)
					if pruned.size() >= branch_cap:
						break
		return pruned

	return pool


func make_action_signature(action: Dictionary) -> String:
	var atype: String = str(action.get("type", ""))
	match atype:
		"attack":
			return "atk|%s|%s" % [str(action.get("attacker_name", "")), str(action.get("defender_name", ""))]
		"move":
			return "mv|%s|%s" % [str(action.get("card_name", "")), str(action.get("slot_name", ""))]
		"flip":
			return "fl|%s|%s" % [str(action.get("card_name", "")), str(action.get("target_card_names", []))]
		"emperor_skill":
			return "sk|%s" % str(action.get("target_card_names", []))
		"play_card":
			return "pl|%s|%s|%d|%s" % [
				str(action.get("card_key", "")),
				str(action.get("slot_name", "")),
				1 if bool(action.get("is_face_down", false)) else 0,
				str(action.get("target_card_names", [])),
			]
		"cast_spell":
			return "sp|%s|%s" % [str(action.get("card_key", "")), str(action.get("target_card_names", []))]
		"extra_draw":
			return "dr"
	return atype


func generate_sim_actions_raw(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	archetype: String,
	policy: Dictionary
) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var enemy_id: int = sim_state.get_enemy_id(acting_player_id)
	var p_dict: Dictionary = sim_state.get_player_dict(acting_player_id)
	var current_ap: int = int(p_dict["current_ap"])
	var is_aggro: bool = is_aggro_archetype(archetype)
	var enemy_emp_idx: int = sim_state.get_emperor_unit_index(enemy_id)
	var my_emp_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
	var enemy_emp_slot: int = sim_state.units[enemy_emp_idx].slot_index if enemy_emp_idx >= 0 else -1
	var my_emp_slot: int = sim_state.units[my_emp_idx].slot_index if my_emp_idx >= 0 else -1

	var enemy_indices: Array[int] = []
	var ally_indices: Array[int] = []
	var board_taunts_exist: bool = false
	for idx in range(sim_state.units.size()):
		var unit: BotSimStateScript.SimUnit = sim_state.units[idx]
		if not unit.alive or unit.current_health <= 0:
			continue
		if unit.owner_id == acting_player_id:
			ally_indices.append(idx)
		else:
			enemy_indices.append(idx)
			if not unit.is_face_down and unit.has_status_bit(BotSimStateScript.STATUS_TAUNT):
				board_taunts_exist = true

	# 1. Attacks (including sacrificial Taunt clears for lethal setups!)
	var other_ready_hero_count: int = 0
	for a_cnt_idx in ally_indices:
		var a_cnt_u: BotSimStateScript.SimUnit = sim_state.units[a_cnt_idx]
		if not a_cnt_u.is_emperor and not a_cnt_u.is_face_down and a_cnt_u.card_type == int(GameConstantsScript.CardType.HERO):
			if sim_state.can_sim_unit_attack_flag(a_cnt_u) and sim_state.get_effective_attack_damage(a_cnt_u) > 0:
				other_ready_hero_count += 1
	for atk_idx in ally_indices:
		var attacker: BotSimStateScript.SimUnit = sim_state.units[atk_idx]
		if not sim_state.can_sim_unit_attack_flag(attacker) or sim_state.get_effective_attack_damage(attacker) <= 0:
			continue
		var atk_dmg: int = sim_state.get_effective_attack_damage(attacker)
		var is_aura_buffer_with_ready_allies: bool = (attacker.card_key == "Camazotz" and other_ready_hero_count >= 2)
		for def_idx in enemy_indices:
			if not sim_state.can_unit_attack_target(atk_idx, def_idx):
				continue
			var defender: BotSimStateScript.SimUnit = sim_state.units[def_idx]
			if not defender.is_face_down and BotSimStateScript.is_unit_immune_to_damage(defender, attacker, true):
				continue
			# Never suicide into Kala's pre-combat on_attacked reflect for 0 damage!
			if not defender.is_face_down and defender.card_key == "Kala" and not attacker.has_status_bit(BotSimStateScript.STATUS_SHIELD) and attacker.current_health <= defender.current_health:
				continue
			# Never throw away our board attacking into face-up Pani's pre-combat AoE self-destruct!
			var pani_board_loss: float = 0.0
			if not defender.is_face_down and defender.card_key == "Pani" and defender.current_health > 0:
				var pani_dmg: int = defender.current_health
				var heroes_killed_by_pani: int = 0
				for ally_chk_idx in ally_indices:
					var ally_chk: BotSimStateScript.SimUnit = sim_state.units[ally_chk_idx]
					if ally_chk.is_emperor or ally_chk.is_face_down:
						continue
					if ally_chk.has_status_bit(BotSimStateScript.STATUS_SHIELD):
						pani_board_loss += 3.5
					elif pani_dmg >= ally_chk.current_health:
						heroes_killed_by_pani += 1
						pani_board_loss += estimate_sim_unit_value(ally_chk, false)
					else:
						pani_board_loss += float(pani_dmg) * 1.15
				if heroes_killed_by_pani >= 2 or pani_board_loss > estimate_sim_unit_value(defender, false) * 1.1:
					continue
			var pre_s: float = 0.0
			if defender.is_emperor:
				pre_s = 1000.0 if atk_dmg >= defender.current_health else (18.0 + float(atk_dmg) * (4.0 if is_aggro else 2.2))
				if attacker.card_key == "Lilith":
					pre_s += 10.0
			elif defender.is_face_down:
				pre_s = 10.0 + (6.0 if attacker.card_key == "Aesma" else 0.0)
				if defender.observed_known_card_key == "Ereshkigal":
					# Combat-reveal flips remembered face-down Ereshkigal without triggering Battlecry, breaking Vodnik loop!
					pre_s += 32.0
				elif not defender.observed_known_card_key.is_empty() and BotCardTaggerScript.is_high_threat_engine(defender.observed_known_card_key):
					pre_s += 10.0
				var high_set_info: Dictionary = evaluate_isolated_high_cost_set_threat(sim_state, defender, acting_player_id)
				if bool(high_set_info.get("is_threat", false)):
					pre_s += 12.0 + (10.0 if attacker.card_key == "Aesma" else 0.0)
					if bool(high_set_info.get("grounded_blocker_nearby", false)):
						pre_s += 8.0
			else:
				var kills: bool = (not defender.has_status_bit(BotSimStateScript.STATUS_SHIELD)) and atk_dmg >= defender.current_health
				var def_val: float = estimate_sim_unit_value(defender, false)
				pre_s = (16.0 + def_val * 1.1) if kills else (6.0 + float(atk_dmg) * 1.4)
				if defender.card_key == "Ereshkigal":
					pre_s += 14.0
				if pani_board_loss > 0.0:
					pre_s -= pani_board_loss * 1.35
				if defender.has_status_bit(BotSimStateScript.STATUS_TAUNT):
					pre_s += 10.0 # Always evaluate Taunt clears (even sacrificial!)
				# Tactical Blocker-Clear & Lethal-Lane Search: in Aggro/Tempo modes or when enemy Emperor HP <= 12,
				# boost clearing Taunt / orthogonal Emperor blockers (including small-unit sacrifices) that unlock
				# ready or Charge face swings!
				var en_emp_hp_atk: int = sim_state.units[enemy_emp_idx].current_health if enemy_emp_idx >= 0 else 20
				if (is_aggro or en_emp_hp_atk <= 12) and is_emperor_lane_blocker(sim_state, defender, enemy_emp_slot):
					var ready_followups: int = count_ready_emperor_lane_followups(sim_state, acting_player_id, defender.slot_index, enemy_emp_slot, atk_idx)
					if ready_followups > 0:
						if kills:
							pre_s += 20.0 + (8.0 if en_emp_hp_atk <= 12 else 0.0)
						elif atk_dmg > 0 and defender.current_health - atk_dmg <= 4:
							pre_s += 10.0 # Chip blocker into finishable range for a follow-up attack or burn spell!
			if is_aura_buffer_with_ready_allies and pre_s < 500.0:
				pre_s -= 8.0 # Attack last with board-aura buffers (Camazotz) after buffed allies attack!
			results.append({
				"type": "attack",
				"attacker_name": attacker.node_name,
				"defender_name": defender.node_name,
				"pre_score": pre_s,
				"score": pre_s,
				"reason": "Attack %s with %s" % [defender.card_key, attacker.card_key],
			})

	# 2. Moves (top 2 per movable unit: best attack-enabling slot + best defensive/approach/anti-cage slot)
	var cur_my_deploy_count: int = sim_state.get_valid_deploy_slots(acting_player_id).size()
	for unit_idx in ally_indices:
		var unit: BotSimStateScript.SimUnit = sim_state.units[unit_idx]
		if not sim_state.can_sim_unit_move(unit):
			continue
		var reachable: PackedInt32Array = sim_state.get_reachable_move_slots(unit_idx)
		if reachable.is_empty():
			continue
		var unit_is_invis: bool = (not unit.is_face_down) and unit.has_status_bit(BotSimStateScript.STATUS_INVIS)
		var best_atk_slot: int = -1
		var best_atk_val: float = -1.0
		var best_pos_slot: int = -1
		var best_pos_val: float = -999.0
		var cur_dist_emp: int = sim_state.compute_grid_distance(unit.slot_index, enemy_emp_slot) if enemy_emp_slot >= 0 else 4
		for dest_slot in reachable:
			if sim_state.can_sim_unit_attack_flag(unit) and sim_state.get_effective_attack_damage(unit) > 0:
				for def_idx in enemy_indices:
					var defender: BotSimStateScript.SimUnit = sim_state.units[def_idx]
					var dist: int = sim_state.compute_grid_distance(dest_slot, defender.slot_index)
					if dist <= unit.attack_range:
						if not defender.is_face_down and defender.card_key == "Pani" and ally_indices.size() >= 3:
							continue
						var strike_val: float = 50.0 if defender.is_emperor else (12.0 + estimate_sim_unit_value(defender, true) * 0.5)
						if defender.is_face_down and defender.observed_known_card_key == "Ereshkigal":
							strike_val += 28.0
						elif not defender.is_face_down and defender.card_key == "Ereshkigal":
							strike_val += 14.0
						if not defender.is_face_down and defender.has_status_bit(BotSimStateScript.STATUS_TAUNT):
							strike_val += 8.0
						if strike_val > best_atk_val:
							best_atk_val = strike_val
							best_atk_slot = dest_slot
			var pos_val: float = 0.0
			var dist_emp: int = sim_state.compute_grid_distance(dest_slot, enemy_emp_slot) if enemy_emp_slot >= 0 else 4
			if unit.is_emperor:
				var danger: float = compute_slot_enemy_damage(sim_state, dest_slot, enemy_indices)
				var is_veda_emp_mv: bool = unit.card_key != "Emperor of Lost Paradise"
				var has_emp_buff_mv: bool = false
				for hc_mv in sim_state.hand_cards:
					if not hc_mv.used and hc_mv.card_key in ["Heart Devourer", "Sinhika", "Kaumodaki", "Vajra", "Jade Sphere", "Mystical Bell", "Manibhadra"]:
						has_emp_buff_mv = true
						break
				var veda_chase_mv: bool = is_veda_emp_mv and unit.current_health >= 11 and not (archetype == "otk_combo" and unit.artifact_name == "Prickly Robe") and (unit.current_attack >= 1 or unit.artifact_name != "" or has_emp_buff_mv)
				var center_mult_mv: float = float(active_matchup_profile.get("center_control_mult", 1.0))
				if is_aggro or veda_chase_mv:
					var chase_s: float = 1.5 if is_aggro else 1.0
					pos_val = -danger * (2.5 if is_aggro else 1.8) + float(5 - mini(dist_emp, 5)) * chase_s + ((2.0 * center_mult_mv) if sim_state.is_inner_ring_slot(dest_slot) else 0.0)
				else:
					var cur_adj_threat: float = 0.0
					var dest_adj_threat: float = 0.0
					var fd_expected_atk: float = 4.0 if sim_state.game_round >= 6 else 2.8
					for e_idx in enemy_indices:
						var enemy_u: BotSimStateScript.SimUnit = sim_state.units[e_idx]
						if not enemy_u.alive:
							continue
						if enemy_u.is_face_down:
							var cur_fd_dist: int = sim_state.compute_grid_distance(unit.slot_index, enemy_u.slot_index)
							var dest_fd_dist: int = sim_state.compute_grid_distance(dest_slot, enemy_u.slot_index)
							if cur_fd_dist <= 1:
								cur_adj_threat += fd_expected_atk
							elif cur_fd_dist == 2:
								cur_adj_threat += fd_expected_atk * 0.55
							if dest_fd_dist <= 1:
								dest_adj_threat += fd_expected_atk
							elif dest_fd_dist == 2:
								dest_adj_threat += fd_expected_atk * 0.55
						elif enemy_u.current_attack > 0:
							if sim_state.compute_grid_distance(unit.slot_index, enemy_u.slot_index) <= enemy_u.attack_range:
								cur_adj_threat += float(enemy_u.current_attack)
							if sim_state.compute_grid_distance(dest_slot, enemy_u.slot_index) <= enemy_u.attack_range:
								dest_adj_threat += float(enemy_u.current_attack)
					pos_val = (cur_adj_threat - dest_adj_threat) * 3.5 - danger * 0.4 + ((1.8 * center_mult_mv) if (sim_state.is_inner_ring_slot(dest_slot) and dest_adj_threat <= 0.1) else 0.0)
				# Anti-cage escape: if our deploy ring is getting pinched, strongly favor moving Emperor toward open deployment slots!
				if cur_my_deploy_count <= 3:
					var open_around_dest: int = count_empty_slots_within_distance(sim_state, dest_slot, 2)
					var open_around_cur: int = count_empty_slots_within_distance(sim_state, unit.slot_index, 2)
					pos_val += float(open_around_dest - open_around_cur) * 5.5
					if sim_state.is_inner_ring_slot(dest_slot) and not sim_state.is_inner_ring_slot(unit.slot_index):
						pos_val += 6.0
			elif unit_is_invis:
				# Invisible units cannot be targeted by normal enemy attacks — advance onto enemy Emperor's deploy ring to deny space!
				var invis_danger: float = compute_slot_enemy_damage(sim_state, dest_slot, enemy_indices, true)
				pos_val = float(cur_dist_emp - dist_emp) * 3.2 - invis_danger * 1.2
				if enemy_emp_slot >= 0 and dist_emp == 1 and cur_dist_emp > 1:
					pos_val += 7.5
				elif enemy_emp_slot >= 0 and dist_emp == 2 and cur_dist_emp > 2:
					pos_val += 3.5
			elif unit.has_status_bit(BotSimStateScript.STATUS_TAUNT) and my_emp_slot >= 0:
				pos_val = 10.0 if sim_state.compute_grid_distance(dest_slot, my_emp_slot) == 1 else 0.0
			else:
				pos_val = float(cur_dist_emp - dist_emp) * 2.5 - compute_slot_enemy_damage(sim_state, dest_slot, enemy_indices) * 0.5
			if pos_val > best_pos_val:
				best_pos_val = pos_val
				best_pos_slot = dest_slot

		if best_atk_slot >= 0:
			var sname_a: StringName = sim_state.slot_names[best_atk_slot]
			results.append({
				"type": "move",
				"card_name": unit.node_name,
				"slot_name": sname_a,
				"pre_score": 14.0 + best_atk_val * 0.25,
				"score": 14.0 + best_atk_val * 0.25,
				"reason": "Move %s to %s" % [unit.card_key, str(sname_a)],
			})
		if best_pos_slot >= 0 and best_pos_slot != best_atk_slot and best_pos_val > 1.5:
			var sname_p: StringName = sim_state.slot_names[best_pos_slot]
			results.append({
				"type": "move",
				"card_name": unit.node_name,
				"slot_name": sname_p,
				"pre_score": 4.0 + best_pos_val,
				"score": 4.0 + best_pos_val,
				"reason": "Move %s to %s" % [unit.card_key, str(sname_p)],
			})

	# 3. Hand cards (playable spells, artifacts, units)
	var deploy_slots: PackedInt32Array = sim_state.get_valid_deploy_slots(acting_player_id)
	var seen_card_keys: Dictionary = {}
	for hand_card in sim_state.hand_cards:
		if hand_card.used or hand_card.effective_cost > current_ap:
			continue
		if seen_card_keys.has(hand_card.card_key):
			continue
		seen_card_keys[hand_card.card_key] = true

		if hand_card.card_type == int(GameConstantsScript.CardType.SPELL):
			generate_sim_spell_actions(sim_state, acting_player_id, hand_card, ally_indices, enemy_indices, is_aggro, results)
		elif hand_card.card_type == int(GameConstantsScript.CardType.ARTIFACT):
			generate_sim_artifact_actions(sim_state, acting_player_id, hand_card, ally_indices, archetype, policy, results)
		elif hand_card.card_type != int(GameConstantsScript.CardType.EMPEROR) and not deploy_slots.is_empty():
			generate_sim_unit_actions(sim_state, acting_player_id, hand_card, deploy_slots, ally_indices, enemy_indices, enemy_emp_slot, my_emp_slot, board_taunts_exist, archetype, results)

	# 4. Flips
	if current_ap >= 1:
		for unit_idx in ally_indices:
			var unit: BotSimStateScript.SimUnit = sim_state.units[unit_idx]
			if not sim_state.can_sim_unit_flip(unit):
				continue
			var target_names: Array = []
			if unit.card_key == "Vodnik":
				var best_e: int = pick_best_vodnik_target_idx(sim_state, acting_player_id, enemy_indices, ally_indices)
				if best_e >= 0:
					target_names = [sim_state.units[best_e].node_name]
				else:
					continue # Don't flip Vodnik face-up into a dangerous Battlecry enemy or empty board!
			elif unit.card_key == "Erge" or unit.card_key == "Jall" or unit.card_key == "Dimme":
				if enemy_emp_idx >= 0:
					target_names = [sim_state.units[enemy_emp_idx].node_name]
			var pre_fl: float = 9.0 + float(unit.base_attack) * 1.1
			if unit.card_key == "Alaksmi" and my_emp_idx >= 0 and sim_state.units[my_emp_idx].artifact_name == "Prickly Robe":
				pre_fl = 45.0
			results.append({
				"type": "flip",
				"card_name": unit.node_name,
				"target_card_names": target_names,
				"pre_score": pre_fl,
				"score": pre_fl,
				"reason": "Flip %s face-up" % unit.card_key,
			})

	# 5. Emperor Skill
	if not bool(p_dict["emperor_skill_used"]) and my_emp_idx >= 0 and current_ap >= 2:
		var my_emp: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
		if sim_state.can_sim_unit_attack_flag(my_emp):
			var my_emp_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(my_emp.card_key)
			var my_emp_skill_kind: String = str(my_emp_profile.get("emperor_skill_kind", "none"))
			if my_emp_skill_kind == "summon_slot":
				var best_slot_idx: int = -1
				var best_slot_val: float = -999.0
				var enemy_emp_slot_idx: int = sim_state.units[enemy_emp_idx].slot_index if enemy_emp_idx >= 0 else -1
				var rows_count: int = maxi(1, sim_state.grid_rows)
				for s_idx in range(sim_state.slot_occupant.size()):
					if sim_state.slot_occupant[s_idx] != -1:
						continue
					var s_col: int = int(s_idx / rows_count)
					var s_row: int = s_idx % rows_count
					var s_val: float = 0.0
					if enemy_emp_slot_idx >= 0:
						var dist_e: int = sim_state.compute_grid_distance(s_idx, enemy_emp_slot_idx)
						if dist_e == 1:
							s_val += 3.5
						elif dist_e == 2:
							s_val += 1.8
					if s_col >= 1 and s_col <= 2 and s_row >= 1 and s_row <= 2:
						s_val += 1.0
					if s_val > best_slot_val:
						best_slot_val = s_val
						best_slot_idx = s_idx
				if best_slot_idx >= 0:
					var slot_str: String = str(sim_state.slot_names[best_slot_idx])
					var emp_sk_pri: float = get_policy_val(policy, "emperor_skill_priority", 8.5)
					results.append({
						"type": "emperor_skill",
						"target_card_names": [slot_str],
						"pre_score": emp_sk_pri + best_slot_val * 0.45,
						"score": emp_sk_pri + best_slot_val * 0.45,
						"reason": "Summon Token via %s Emperor Skill to %s" % [my_emp.card_key, slot_str],
					})
			elif my_emp.card_key == "Emperor of Lost Paradise" or my_emp_skill_kind == "curse":
				var holding_bo_sk: bool = false
				for h_bo in sim_state.hand_cards:
					if not h_bo.used and h_bo.card_key == "Blood Offering":
						holding_bo_sk = true
						break
				var best_c_idx: int = -1
				var best_c_score: float = -1.0
				for idx in ally_indices:
					var ally: BotSimStateScript.SimUnit = sim_state.units[idx]
					if not ally.is_face_down and ally.card_key == "Satan":
						best_c_idx = idx
						best_c_score = 35.0
				if best_c_idx < 0 and not holding_bo_sk:
					var next_curse_id: int = sim_state.peek_curse_queue(acting_player_id)
					for idx in enemy_indices:
						var enemy: BotSimStateScript.SimUnit = sim_state.units[idx]
						if enemy.is_face_down or BotCardTaggerScript.is_curse_benefit_unit(enemy.card_key):
							continue
						if enemy.has_status_bit(BotSimStateScript.STATUS_CURSE_IMMUNE) or enemy.has_status_bit(BotSimStateScript.STATUS_NEG_IMMUNE):
							continue
						var cs: float = 0.0
						if enemy.is_emperor:
							if enemy.current_attack <= 0 and enemy.artifact_name.is_empty():
								continue
							cs = float(maxi(0, enemy.current_attack)) * 2.5
						else:
							cs = estimate_sim_unit_value(enemy, false)
						if enemy.has_status_bit(next_curse_id):
							cs -= 10.0
						if cs > best_c_score:
							best_c_score = cs
							best_c_idx = idx
				if best_c_idx >= 0:
					results.append({
						"type": "emperor_skill",
						"target_card_names": [sim_state.units[best_c_idx].node_name],
						"pre_score": 11.0 + best_c_score * 0.4,
						"score": 11.0 + best_c_score * 0.4,
						"reason": "Use Patricia Emperor Skill",
					})
			elif my_emp.artifact_name.is_empty():
				var has_better_emp_artifact: bool = false
				for h_card in sim_state.hand_cards:
					if not h_card.used and h_card.card_type == int(GameConstantsScript.CardType.ARTIFACT):
						if h_card.card_key in ["Prickly Robe", "Vajra", "Jade Sphere", "Kaumodaki", "Mystical Bell"]:
							has_better_emp_artifact = true
							break
				if not has_better_emp_artifact:
					results.append({
						"type": "emperor_skill",
						"target_card_names": [],
						"pre_score": 11.0 if is_aggro else 6.5,
						"score": 11.0 if is_aggro else 6.5,
						"reason": "Equip Katar via Veda Emperor Skill",
					})

	# 6. Extra Draw (guard against low-HP self-burn when Sabina may be seeded in deck!)
	var extra_draw_floor: int = int(active_matchup_profile.get("extra_draw_deck_floor", 6 if not is_aggro else 3))
	var my_emp_hp_ed: int = sim_state.get_emperor_hp(acting_player_id)
	var extra_draw_cost_cur: int = int(p_dict["extra_draw_cost"])
	var sabina_burn_risk: bool = (my_emp_hp_ed <= 6) or (my_emp_hp_ed <= 9 and extra_draw_cost_cur >= 4)
	if not bool(p_dict["has_used_extra_draw"]) and current_ap >= extra_draw_cost_cur and int(p_dict["deck_count"]) > extra_draw_floor and not sabina_burn_risk:
		if int(p_dict["hand_count"]) <= 3:
			var draw_pri: float = get_policy_val(policy, "extra_draw_priority", 6.5)
			var draw_score: float = draw_pri if int(p_dict["hand_count"]) <= 1 else draw_pri * 0.65
			results.append({
				"type": "extra_draw",
				"pre_score": draw_score,
				"score": draw_score,
				"reason": "Use Extra Draw to refill hand",
			})

	return results


func generate_sim_spell_actions(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	hand_card: BotSimStateScript.SimHandCard,
	ally_indices: Array[int],
	enemy_indices: Array[int],
	is_aggro: bool,
	results: Array[Dictionary]
) -> void:
	if sim_state.is_spell_casting_locked():
		return
	var key: String = hand_card.card_key
	var my_emp_idx: int = sim_state.get_emperor_unit_index(acting_player_id)

	if key == "Belief Crystal" or key == "BeliefCrystal":
		var p_dict: Dictionary = sim_state.get_player_dict(acting_player_id)
		if int(p_dict["current_ap"]) < BotSimStateScript.OVERALL_MAX_AP:
			# R1 Belief Crystal discipline: in Control/Value matchups, never burn Belief Crystal on Turn 1
			# merely to park a passive non-Charge unit in a back corner!
			if (not is_aggro) and sim_state.game_round <= 1 and int(p_dict["max_ap"]) <= 1 and int(p_dict["hand_count"]) < 9:
				var has_r1_charge_target: bool = false
				var has_enemy_fd: bool = false
				for e_idx_bc in enemy_indices:
					if sim_state.units[e_idx_bc].is_face_down:
						has_enemy_fd = true
						break
				if has_enemy_fd:
					for hc_bc in sim_state.hand_cards:
						if not hc_bc.used and hc_bc.card_key == "Aesma" and hc_bc.effective_cost == int(p_dict["current_ap"]) + 1:
							has_r1_charge_target = true
							break
				if not has_r1_charge_target:
					return
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [],
				"pre_score": 8.0,
				"score": 8.0,
				"reason": "Ramp +1 AP with Belief Crystal",
			})
		return

	if key in SINGLE_TARGET_KILL_SPELLS or SINGLE_TARGET_DAMAGE_SPELLS.has(key) or key == "Calamity":
		var target_scores: Array[Dictionary] = []
		var is_kill: bool = key in SINGLE_TARGET_KILL_SPELLS
		var base_dmg: int = int(SINGLE_TARGET_DAMAGE_SPELLS.get(key, 0))
		if key == "Calamity" and my_emp_idx >= 0:
			base_dmg = maxi(0, sim_state.units[my_emp_idx].max_health - sim_state.units[my_emp_idx].current_health)
			if base_dmg <= 1:
				return
		var enemy_emp_idx_sp: int = sim_state.get_emperor_unit_index(sim_state.get_enemy_id(acting_player_id))
		var enemy_emp_slot_sp: int = sim_state.units[enemy_emp_idx_sp].slot_index if enemy_emp_idx_sp >= 0 else -1
		var enemy_emp_hp_sp: int = sim_state.units[enemy_emp_idx_sp].current_health if enemy_emp_idx_sp >= 0 else 20
		for def_idx in enemy_indices:
			var enemy: BotSimStateScript.SimUnit = sim_state.units[def_idx]
			if enemy.is_face_down or enemy.has_status_bit(BotSimStateScript.STATUS_INVIS) or enemy.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE):
				continue
			if is_kill and enemy.is_emperor:
				continue
			if key == "Forbidden Fruit" and enemy.is_emperor:
				if not enemy.has_status_bit(BotSimStateScript.STATUS_SHIELD) and enemy.current_health <= 4:
					target_scores.append({"idx": def_idx, "val": 1000.0})
				elif enemy.current_health <= 10 or (sim_state.game_round >= 5 and enemy.current_health <= 12):
					target_scores.append({"idx": def_idx, "val": 26.0 if is_aggro else 14.0})
				else:
					# Conservative burn discipline: avoid wasting Forbidden Fruit on a healthy Emperor early.
					target_scores.append({"idx": def_idx, "val": 3.0})
				continue
			if enemy.is_emperor and key != "Forbidden Fruit":
				continue
			var dmg: int = base_dmg
			if key == "Soul Smasher" and enemy.has_any_debuff():
				dmg = 4
			elif key == "Piety Test" and enemy.current_health < enemy.max_health:
				dmg = 5
			var val: float = estimate_sim_unit_value(enemy, false)
			var kills_sp: bool = is_kill or ((not enemy.has_status_bit(BotSimStateScript.STATUS_SHIELD)) and dmg >= enemy.current_health)
			if kills_sp:
				val += 10.0
			if enemy.has_status_bit(BotSimStateScript.STATUS_TAUNT):
				val += 8.0
			# High-value blocker removal unlocking face attacks from existing board units or Charge!
			if (is_aggro or enemy_emp_hp_sp <= 12) and kills_sp and is_emperor_lane_blocker(sim_state, enemy, enemy_emp_slot_sp):
				var ready_followups_sp: int = count_ready_emperor_lane_followups(sim_state, acting_player_id, enemy.slot_index, enemy_emp_slot_sp)
				if ready_followups_sp > 0:
					val += 18.0
				else:
					val += 8.0
			target_scores.append({"idx": def_idx, "val": val})
		target_scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["val"]) > float(b["val"])
		)
		for pick_idx in range(mini(2, target_scores.size())):
			var tgt: BotSimStateScript.SimUnit = sim_state.units[int(target_scores[pick_idx]["idx"])]
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [tgt.node_name],
				"pre_score": float(target_scores[pick_idx]["val"]),
				"score": float(target_scores[pick_idx]["val"]),
				"reason": "Cast %s on %s" % [key, tgt.card_key],
			})
		return

	if key == "Sacrificial Heal":
		var en_emp_sh: int = sim_state.get_emperor_unit_index(sim_state.get_enemy_id(acting_player_id))
		if en_emp_sh >= 0:
			var en_emp_u: BotSimStateScript.SimUnit = sim_state.units[en_emp_sh]
			if not en_emp_u.has_status_bit(BotSimStateScript.STATUS_SHIELD) and en_emp_u.current_health <= 5:
				results.append({
					"type": "cast_spell",
					"card_name": hand_card.node_name,
					"card_key": key,
					"target_card_names": [en_emp_u.node_name],
					"pre_score": 1000.0,
					"score": 1000.0,
					"reason": "Lethal Sacrificial Heal on enemy Emperor",
				})
				return
		if my_emp_idx >= 0:
			var my_emp_sh: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
			if my_emp_sh.current_health >= 9 and (my_emp_sh.max_health - my_emp_sh.current_health) >= 5:
				results.append({
					"type": "cast_spell",
					"card_name": hand_card.node_name,
					"card_key": key,
					"target_card_names": [my_emp_sh.node_name],
					"pre_score": 7.5,
					"score": 7.5,
					"reason": "Self-heal with Sacrificial Heal",
				})
		return

	if key == "Pious Prayer":
		var best_u_idx: int = pick_top_enemy_hero_idx(sim_state, enemy_indices)
		if best_u_idx >= 0 and my_emp_idx >= 0 and sim_state.units[my_emp_idx].current_health < sim_state.units[my_emp_idx].max_health - 2:
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [sim_state.units[best_u_idx].node_name],
				"pre_score": 12.0,
				"score": 12.0,
				"reason": "Cast Pious Prayer",
			})
		return

	if key == "Double-Edged Sword":
		var des_candidates: Array[Dictionary] = []
		var has_big_followup_spell: bool = false
		for other_hc in sim_state.hand_cards:
			if not other_hc.used and other_hc.node_name != hand_card.node_name and other_hc.card_type == int(GameConstantsScript.CardType.SPELL) and other_hc.effective_cost >= 4:
				has_big_followup_spell = true
				break
		for e_idx in enemy_indices:
			var enemy_des: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not enemy_des.alive or enemy_des.is_emperor or enemy_des.is_face_down or enemy_des.card_type != int(GameConstantsScript.CardType.HERO):
				continue
			var des_score: float = estimate_sim_unit_value(enemy_des, true) * 1.45 + 6.0 - float(mini(6, enemy_des.base_cost)) * 0.45
			if enemy_des.has_status_bit(BotSimStateScript.STATUS_TAUNT):
				des_score += 7.0
			des_candidates.append({"idx": e_idx, "val": des_score})
		des_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["val"]) > float(b["val"])
		)
		for pick_idx in range(mini(2, des_candidates.size())):
			var des_tgt: BotSimStateScript.SimUnit = sim_state.units[int(des_candidates[pick_idx]["idx"])]
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [des_tgt.node_name],
				"pre_score": float(des_candidates[pick_idx]["val"]),
				"score": float(des_candidates[pick_idx]["val"]),
				"reason": "Cast Double-Edged Sword on %s" % des_tgt.card_key,
			})
		if has_big_followup_spell:
			var best_ally_sac: int = -1
			var best_ally_sac_score: float = 0.0
			for a_idx in ally_indices:
				var ally_des: BotSimStateScript.SimUnit = sim_state.units[a_idx]
				if not ally_des.alive or ally_des.is_emperor or ally_des.is_face_down or ally_des.card_type != int(GameConstantsScript.CardType.HERO):
					continue
				if ally_des.base_cost < 3:
					continue
				var sac_delta: float = float(mini(6, ally_des.base_cost)) * 2.2 - estimate_sim_unit_value(ally_des, false) * 0.85
				if ally_des.has_any_curse():
					sac_delta += 5.0
				if sac_delta > best_ally_sac_score:
					best_ally_sac_score = sac_delta
					best_ally_sac = a_idx
			if best_ally_sac >= 0:
				var sac_tgt: BotSimStateScript.SimUnit = sim_state.units[best_ally_sac]
				results.append({
					"type": "cast_spell",
					"card_name": hand_card.node_name,
					"card_key": key,
					"target_card_names": [sac_tgt.node_name],
					"pre_score": best_ally_sac_score,
					"score": best_ally_sac_score,
					"reason": "Discount-sacrifice %s with Double-Edged Sword" % sac_tgt.card_key,
				})
		return

	if key == "Hallucination":
		var my_hand_hal: int = int(sim_state.get_player_dict(acting_player_id)["hand_count"])
		if my_hand_hal >= 9:
			return
		var hal_candidates: Array[Dictionary] = []
		for u_idx in range(sim_state.units.size()):
			var hal_u: BotSimStateScript.SimUnit = sim_state.units[u_idx]
			if not hal_u.alive or hal_u.is_emperor or hal_u.is_face_down or hal_u.card_type != int(GameConstantsScript.CardType.HERO):
				continue
			if not hal_u.has_any_curse():
				continue
			var hal_s: float = clampf(float(hal_u.base_cost) * 1.8 + 4.0, 5.0, 18.0)
			if BotCardTaggerScript.is_hallucination_priority_copy_target(hal_u.card_key):
				hal_s += 8.0
			hal_candidates.append({"idx": u_idx, "val": hal_s})
		hal_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["val"]) > float(b["val"])
		)
		for pick_idx in range(mini(2, hal_candidates.size())):
			var hal_tgt: BotSimStateScript.SimUnit = sim_state.units[int(hal_candidates[pick_idx]["idx"])]
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [hal_tgt.node_name],
				"pre_score": float(hal_candidates[pick_idx]["val"]),
				"score": float(hal_candidates[pick_idx]["val"]),
				"reason": "Copy cursed %s with Hallucination" % hal_tgt.card_key,
			})
		return

	if key in ["Blood Offering", "Heart Devourer", "Gospel", "Vicious Wish", "Smelting Oven", "Asceticism", "Iron Body", "Scorch", "Evil Fury", "Soul Freeze", "Evil Murmur", "Cursed Mirror", "Shadow Contract", "Pipedream Reverb"]:
		var pre_val: float = 12.0
		if key == "Blood Offering":
			var enemy_uncursed_count: int = 0
			var enemy_uncursed_atk: int = 0
			var enemy_uncursed_val: float = 0.0
			var has_high_threat_enemy: bool = false
			for enemy_idx in enemy_indices:
				var enemy_unit: BotSimStateScript.SimUnit = sim_state.units[enemy_idx]
				if not enemy_unit.is_face_down and not enemy_unit.is_emperor and enemy_unit.card_type == int(GameConstantsScript.CardType.HERO) and not enemy_unit.has_any_debuff():
					enemy_uncursed_count += 1
					enemy_uncursed_atk += maxi(0, enemy_unit.current_attack)
					var u_val: float = estimate_sim_unit_value(enemy_unit, true)
					enemy_uncursed_val += u_val
					if BotCardTaggerScript.get_threat_bonus(enemy_unit.card_key) >= 5.5 or enemy_unit.current_attack >= 5 or enemy_unit.base_cost >= 6 or u_val >= 13.5:
						has_high_threat_enemy = true
			var my_hp_bo: int = sim_state.units[my_emp_idx].current_health if my_emp_idx >= 0 else 20
			var in_danger_bo: bool = (my_hp_bo <= 9 or enemy_uncursed_atk >= my_hp_bo or enemy_uncursed_val >= 15.5)
			if enemy_uncursed_count <= 0:
				pre_val = -20.0
			elif enemy_uncursed_count == 1 and not in_danger_bo:
				pre_val = -6.0
			elif enemy_uncursed_count == 2 and my_hp_bo >= 13 and not has_high_threat_enemy and enemy_uncursed_atk <= 6 and enemy_uncursed_val < 20.0:
				pre_val = -5.0
			elif enemy_uncursed_count >= 3 or has_high_threat_enemy or my_hp_bo <= 11:
				pre_val = 20.0
			else:
				pre_val = 9.0
		elif key == "Heart Devourer":
			pre_val = -10.0
			if my_emp_idx >= 0 and sim_state.can_sim_unit_attack_flag(sim_state.units[my_emp_idx]):
				var my_e: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
				var emp_can_hit_any: bool = false
				var reach_slots: PackedInt32Array = PackedInt32Array([my_e.slot_index])
				if sim_state.can_sim_unit_move(my_e):
					for rs in sim_state.get_reachable_move_slots(my_emp_idx):
						reach_slots.append(rs)
				for rs_slot in reach_slots:
					for e_idx in enemy_indices:
						var en: BotSimStateScript.SimUnit = sim_state.units[e_idx]
						if not en.alive or sim_state.compute_grid_distance(rs_slot, en.slot_index) > my_e.attack_range:
							continue
						if not en.is_face_down and en.has_status_bit(BotSimStateScript.STATUS_DMG_IMMUNE):
							continue
						if not en.is_face_down and (en.has_status_bit(BotSimStateScript.STATUS_HIGH_ATK_COMBAT_ONLY) or en.card_key == "Shiva") and (sim_state.get_effective_attack_damage(my_e) + 4) < en.current_attack:
							continue
						if not en.is_emperor and not en.is_face_down:
							var retal_hd: int = 0 if (my_e.has_status_bit(BotSimStateScript.STATUS_IGNORE_RETAL) or my_e.artifact_name == "Jade Sphere" or my_e.has_status_bit(BotSimStateScript.STATUS_SHIELD)) else en.current_attack
							if my_e.current_health - maxi(0, retal_hd - my_e.artifact_health) <= 5:
								continue
						emp_can_hit_any = true
						break
					if emp_can_hit_any:
						break
				if emp_can_hit_any:
					pre_val = 22.0
		elif key == "Gospel":
			pre_val = 11.0
		elif key == "Vicious Wish":
			var vw_hand: int = int(sim_state.get_player_dict(acting_player_id)["hand_count"])
			var vw_space: int = mini(3, maxi(0, 10 - vw_hand))
			if vw_space <= 0 or vw_hand >= 9:
				pre_val = -10.0
			elif vw_hand == 8:
				pre_val = 9.0
			else:
				pre_val = 18.0 + float(vw_space) * 2.0
		if pre_val > 0.0:
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [],
				"pre_score": pre_val,
				"score": pre_val,
				"reason": "Cast %s" % key,
			})
		return

	# Phase 5: Generic BotCardTagger-driven spell generation for Onmyodo & all future factions
	generate_generic_tagged_sim_spell_actions(sim_state, acting_player_id, hand_card, ally_indices, enemy_indices, is_aggro, results)


func generate_generic_tagged_sim_spell_actions(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	hand_card: BotSimStateScript.SimHandCard,
	ally_indices: Array[int],
	enemy_indices: Array[int],
	is_aggro: bool,
	results: Array[Dictionary]
) -> void:
	var key: String = hand_card.card_key
	var profile: Dictionary = BotCardTaggerScript.get_profile_by_id(key)
	var tags: int = int(profile.get("tags", 0))
	var target_team: String = str(profile.get("target_team", "none"))
	var target_scope: String = str(profile.get("target_scope", "none"))
	var can_target_emp: bool = bool(profile.get("can_target_emperor", false))

	# 1. Ally-targeted spells (e.g. 100 Evils, Spirit Liberation, future ally buff/heal spells)
	if target_scope == "single" and target_team == "ally":
		var is_atk_buff: bool = (tags & BotCardTaggerScript.TAG_BUFF_ATTACK) != 0
		var is_ap_ramp: bool = (tags & BotCardTaggerScript.TAG_AP_RAMP) != 0
		var b_atk: int = int(profile.get("buff_attack", 0))
		if is_ap_ramp and is_atk_buff:
			# Token-scaled ramp+buff (e.g. 100 Evils): require at least 1 Yo Kotsu token on board
			var tok_cnt: int = sim_state.count_allied_tokens_or_heroes(acting_player_id, "Yo Kotsu")
			if tok_cnt <= 0:
				return
			b_atk = tok_cnt
		var has_ramp_followup: bool = false
		if is_ap_ramp:
			var cur_ap_ramp: int = int(sim_state.get_player_dict(acting_player_id)["current_ap"])
			var projected_ap: int = cur_ap_ramp - hand_card.effective_cost + b_atk
			for other_hc in sim_state.hand_cards:
				if not other_hc.used and other_hc.node_name != hand_card.node_name and other_hc.effective_cost > 0 and other_hc.effective_cost <= projected_ap:
					has_ramp_followup = true
					break
		var scored_allies: Array[Dictionary] = []
		for a_idx in ally_indices:
			var ally: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			if not ally.alive or ally.is_face_down or (ally.is_emperor and not can_target_emp):
				continue
			if ally.card_type != int(GameConstantsScript.CardType.HERO) and not ally.is_emperor:
				continue
			var s: float = 0.0
			if is_atk_buff:
				var can_atk_now: bool = sim_state.can_sim_unit_attack_flag(ally)
				var multi_atk_mult: float = float(maxi(1, ally.attacks_remaining)) if can_atk_now else 1.0
				s = float(maxi(1, b_atk)) * (4.2 if can_atk_now else 1.4) * multi_atk_mult
				if can_atk_now and ally.attacks_remaining >= 2:
					s += 16.0 # Prioritize buffing multi-attackers BEFORE their first swing!
				if can_atk_now and (ally.has_status_bit(BotSimStateScript.STATUS_CHARGE) or ally.attack_range >= 2):
					s += 4.5
				if bool(profile.get("is_temporary_buff", false)) and not can_atk_now and not is_ap_ramp:
					s -= 14.0 # Never waste a temporary attack buff on a unit that cannot attack this turn!
				if is_ap_ramp:
					if has_ramp_followup:
						# Sequence AP-ramp buffs EARLY so the gained AP actually funds follow-up plays instead of leaking!
						s += float(b_atk) * 5.5 + 8.0
					elif not can_atk_now and b_atk <= 1:
						s -= 6.0 # Don't burn 100 Evils for +1/+1 with no attack and no AP follow-up
					else:
						s += float(b_atk) * 2.5
			elif (tags & BotCardTaggerScript.TAG_HEAL) != 0:
				var missing: int = ally.max_health - ally.current_health
				if missing >= 2:
					s = float(missing) * 2.5
			if s > 2.0:
				scored_allies.append({"idx": a_idx, "val": s})
		scored_allies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["val"]) > float(b["val"])
		)
		for pick_idx in range(mini(2, scored_allies.size())):
			var tgt: BotSimStateScript.SimUnit = sim_state.units[int(scored_allies[pick_idx]["idx"])]
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [tgt.node_name],
				"pre_score": float(scored_allies[pick_idx]["val"]),
				"score": float(scored_allies[pick_idx]["val"]),
				"reason": "Cast %s on %s" % [key, tgt.card_key],
			})
		return

	# 2. Enemy-targeted spells (e.g. Naruto, Heavenly Pass, future removal/damage spells)
	if target_scope == "single" and (target_team == "enemy" or target_team == "any"):
		var is_hard_rem: bool = (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0
		var dmg_amt: int = int(profile.get("damage_amount", 0))
		if dmg_amt <= 0 and (tags & BotCardTaggerScript.TAG_DAMAGE_REMOVAL) != 0:
			dmg_amt = sim_state.count_allied_heroes(acting_player_id)
			if dmg_amt <= 0:
				return
		var scored_enemies: Array[Dictionary] = []
		for e_idx in enemy_indices:
			var enemy: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not enemy.alive or enemy.is_face_down:
				continue
			if enemy.has_status_bit(BotSimStateScript.STATUS_INVIS) or enemy.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE):
				continue
			if enemy.is_emperor and (is_hard_rem or not can_target_emp):
				continue
			var val: float = 0.0
			if enemy.is_emperor:
				val = float(dmg_amt) * (5.5 if is_aggro else 2.8)
				if dmg_amt >= enemy.current_health:
					val = 1000.0
			else:
				val = estimate_sim_unit_value(enemy, false)
				if is_hard_rem or dmg_amt >= enemy.current_health:
					val += 10.0
					if (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0 and enemy.slot_index >= 0:
						# Chain-on-kill bonus (e.g. Naruto) when adjacent enemies can also be chained
						for n_slot in sim_state.get_orthogonal_neighbors(enemy.slot_index):
							var occ: int = sim_state.slot_occupant[n_slot]
							if occ >= 0 and sim_state.units[occ].alive and sim_state.units[occ].owner_id != acting_player_id and not sim_state.units[occ].is_face_down:
								val += 7.5
								break
				elif dmg_amt <= 0:
					val *= 0.4
				if enemy.has_status_bit(BotSimStateScript.STATUS_TAUNT):
					val += 6.0
			if val > 2.5:
				scored_enemies.append({"idx": e_idx, "val": val})
		scored_enemies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["val"]) > float(b["val"])
		)
		for pick_idx in range(mini(2, scored_enemies.size())):
			var tgt: BotSimStateScript.SimUnit = sim_state.units[int(scored_enemies[pick_idx]["idx"])]
			results.append({
				"type": "cast_spell",
				"card_name": hand_card.node_name,
				"card_key": key,
				"target_card_names": [tgt.node_name],
				"pre_score": float(scored_enemies[pick_idx]["val"]),
				"score": float(scored_enemies[pick_idx]["val"]),
				"reason": "Cast %s on %s" % [key, tgt.card_key],
			})
		return

	# 3. Untargeted / AoE / Random / Summon / Board-buff spells
	var pre_val: float = -1.0
	var ally_hero_count: int = sim_state.count_allied_heroes(acting_player_id)
	var enemy_hero_count: int = 0
	for e_idx in enemy_indices:
		var eu: BotSimStateScript.SimUnit = sim_state.units[e_idx]
		if eu.alive and not eu.is_emperor and eu.card_type == int(GameConstantsScript.CardType.HERO):
			enemy_hero_count += 1

	if bool(profile.get("is_ally_sacrifice", false)) and (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		# Sacrifice-all-allies summon (e.g. Murder Ritual): only worthwhile when trading >= 2 small/token allies into a big body
		if ally_hero_count >= 2:
			var sac_val: float = 0.0
			for a_idx in ally_indices:
				var au: BotSimStateScript.SimUnit = sim_state.units[a_idx]
				if au.alive and not au.is_emperor and au.card_type == int(GameConstantsScript.CardType.HERO):
					sac_val += estimate_sim_unit_value(au, false)
			var summoned_stat: int = ally_hero_count * 2
			var summoned_val: float = float(summoned_stat) * 2.5
			if summoned_val > sac_val + 4.0:
				pre_val = summoned_val - sac_val + 4.0
	elif (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		var empty_slots: int = 0
		for occ in sim_state.slot_occupant:
			if occ == -1:
				empty_slots += 1
		var summon_n: int = mini(empty_slots, maxi(1, int(profile.get("summon_count", 1))))
		if summon_n > 0:
			pre_val = float(summon_n) * 4.5 + (3.0 if summon_n >= 3 else 0.0)
	elif bool(profile.get("is_board_buff", false)):
		if ally_hero_count >= 2:
			var b_total: int = maxi(1, int(profile.get("buff_attack", 0)) + int(profile.get("buff_health", 0)))
			pre_val = float(ally_hero_count * b_total) * 3.0
	elif bool(profile.get("is_board_transform_ally", false)):
		var upgradeable_tokens: int = 0
		for a_idx in ally_indices:
			var au: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			if au.alive and not au.is_face_down and (au.card_key == "Yo Kotsu" or (au.card_type == int(GameConstantsScript.CardType.HERO) and au.base_cost <= 1)):
				if (au.current_attack + au.current_health) < 6:
					upgradeable_tokens += 1
		if upgradeable_tokens >= 2:
			pre_val = float(upgradeable_tokens) * 6.5 + (4.0 if upgradeable_tokens >= 3 else 0.0)
	elif bool(profile.get("is_grant_deathrattle", false)):
		if ally_hero_count >= 2:
			pre_val = float(ally_hero_count) * 4.2
	elif (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0:
		if enemy_hero_count >= 1:
			pre_val = 14.0 + (3.0 if enemy_hero_count == 1 else 0.0)
	elif (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0:
		if enemy_hero_count >= 2:
			pre_val = float(enemy_hero_count) * 5.0
	elif (tags & BotCardTaggerScript.TAG_DRAW) != 0:
		var p_dict: Dictionary = sim_state.get_player_dict(acting_player_id)
		if int(p_dict["hand_count"]) <= 7 and int(p_dict["deck_count"]) > 0:
			pre_val = float(maxi(1, int(profile.get("draw_amount", 1)))) * 5.5
	elif (tags & BotCardTaggerScript.TAG_AP_RAMP) != 0:
		var p_dict: Dictionary = sim_state.get_player_dict(acting_player_id)
		if int(p_dict["current_ap"]) < BotSimStateScript.OVERALL_MAX_AP:
			pre_val = 8.0

	if pre_val > 2.0:
		results.append({
			"type": "cast_spell",
			"card_name": hand_card.node_name,
			"card_key": key,
			"target_card_names": [],
			"pre_score": pre_val,
			"score": pre_val,
			"reason": "Cast %s" % key,
		})


func generate_sim_artifact_actions(
	sim_state: BotSimStateScript,
	_acting_player_id: int,
	hand_card: BotSimStateScript.SimHandCard,
	ally_indices: Array[int],
	archetype: String,
	_policy: Dictionary,
	results: Array[Dictionary]
) -> void:
	for ally_idx in ally_indices:
		var ally: BotSimStateScript.SimUnit = sim_state.units[ally_idx]
		if ally.is_face_down:
			continue
		if hand_card.emperor_only and not ally.is_emperor:
			continue
		if hand_card.card_key == "Insane Contract" and (ally.is_emperor or not sim_state.can_sim_unit_attack_flag(ally)):
			continue
		if hand_card.artifact_bonus_attacks > 0 and (ally.current_attack <= 0 or ally.artifact_name == hand_card.card_key):
			continue
		if ally.artifact_name != "" and ally.artifact_name != "Katar" and ally.artifact_turns >= 2:
			if not (hand_card.card_key == "Prickly Robe" and archetype == "otk_combo"):
				continue
		if ally.artifact_name == "Prickly Robe" and ally.artifact_health >= 2 and archetype == "otk_combo":
			continue
		var pre_s: float = 14.0 if ally.is_emperor else 10.0
		if hand_card.artifact_bonus_attacks > 0:
			pre_s = 12.0 + float(ally.current_attack) * 1.8 + (6.0 if sim_state.can_sim_unit_attack_flag(ally) else 0.0)
		elif not ally.is_emperor and hand_card.artifact_bonus_attack >= 2 and sim_state.can_sim_unit_attack_flag(ally):
			pre_s = 14.0 + float(hand_card.artifact_bonus_attack) * 1.5
		if hand_card.card_key == "Prickly Robe" and archetype == "otk_combo" and ally.is_emperor:
			pre_s = 32.0
		results.append({
			"type": "play_card",
			"card_key": hand_card.card_key,
			"card_name": hand_card.node_name,
			"slot_name": sim_state.slot_names[ally.slot_index],
			"is_face_down": false,
			"target_card_names": [],
			"pre_score": pre_s,
			"score": pre_s,
			"reason": "Equip %s" % hand_card.card_key,
		})


func generate_sim_unit_actions(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	hand_card: BotSimStateScript.SimHandCard,
	deploy_slots: PackedInt32Array,
	ally_indices: Array[int],
	enemy_indices: Array[int],
	enemy_emp_slot: int,
	my_emp_slot: int,
	_board_taunts_exist: bool,
	archetype: String,
	results: Array[Dictionary]
) -> void:
	var key: String = hand_card.card_key
	var is_charge: bool = (hand_card.innate_status_mask & BotSimStateScript.status_bit(BotSimStateScript.STATUS_CHARGE)) != 0
	var is_taunt: bool = (hand_card.innate_status_mask & BotSimStateScript.status_bit(BotSimStateScript.STATUS_TAUNT)) != 0
	var is_invis: bool = (hand_card.innate_status_mask & BotSimStateScript.status_bit(BotSimStateScript.STATUS_INVIS)) != 0
	var is_backline: bool = BotCardTaggerScript.is_backline_engine(key) or hand_card.attack_range >= 2

	# Pick top 1-2 placement slots
	var scored_slots: Array[Dictionary] = []
	for slot_idx in deploy_slots:
		var slot_score: float = 0.0
		var dist_emp: int = sim_state.compute_grid_distance(slot_idx, enemy_emp_slot) if enemy_emp_slot >= 0 else 4
		var dist_my_emp: int = sim_state.compute_grid_distance(slot_idx, my_emp_slot) if my_emp_slot >= 0 else 2
		var zone_dmg: float = compute_slot_enemy_damage(sim_state, slot_idx, enemy_indices, is_invis)
		if is_charge:
			slot_score = float(6 - mini(dist_emp, 6)) * 3.0 + (12.0 if dist_emp == 1 else 0.0)
			for n_slot in sim_state.get_orthogonal_neighbors(slot_idx):
				var occ_ch: int = sim_state.slot_occupant[n_slot]
				if occ_ch >= 0 and sim_state.units[occ_ch].owner_id != acting_player_id and sim_state.units[occ_ch].alive:
					if sim_state.units[occ_ch].is_face_down:
						var set_threat_ch: Dictionary = evaluate_isolated_high_cost_set_threat(sim_state, sim_state.units[occ_ch], acting_player_id)
						var set_scout_bonus: float = 14.0 if key == "Aesma" else 7.0
						if bool(set_threat_ch.get("is_threat", false)):
							set_scout_bonus += 18.0 + (8.0 if bool(set_threat_ch.get("grounded_blocker_nearby", false)) else 0.0)
						slot_score += set_scout_bonus
					elif not sim_state.units[occ_ch].is_emperor:
						slot_score += 8.0
		elif is_invis:
			# Invis units excel at claiming prime space next to the enemy Emperor to deny defensive drops (Pani/Nintu)!
			slot_score = float(6 - mini(dist_emp, 6)) * 3.2 + (10.0 if dist_emp == 1 else (4.0 if dist_emp == 2 else 0.0)) - zone_dmg * 1.4
		elif is_taunt:
			slot_score = (10.0 if dist_my_emp == 1 else 0.0) + float(5 - mini(dist_emp, 5))
		elif key == "Camazotz":
			# Place aggro board-aura buffers in active lanes instead of stranded back corners!
			slot_score = float(5 - mini(dist_emp, 5)) * 2.4 - (zone_dmg * 0.85 if zone_dmg >= hand_card.base_health else 0.0)
			if sim_state.is_inner_ring_slot(slot_idx):
				slot_score += 3.5
			elif sim_state.is_corner_slot(slot_idx) and dist_emp >= 3:
				slot_score -= 6.5
		elif is_backline:
			slot_score = -zone_dmg * 1.4 + float(dist_emp) * 1.2
		else:
			slot_score = float(5 - mini(dist_emp, 5)) * 1.6 - (zone_dmg * 0.9 if zone_dmg >= hand_card.base_health else 0.0)
		if key == "Elel" and sim_state.is_inner_ring_slot(slot_idx):
			slot_score += 8.0
		elif key == "Ljubi":
			for n_slot in sim_state.get_orthogonal_neighbors(slot_idx):
				var occ: int = sim_state.slot_occupant[n_slot]
				if occ >= 0 and sim_state.units[occ].owner_id == acting_player_id and not sim_state.units[occ].is_face_down and sim_state.units[occ].card_type == int(GameConstantsScript.CardType.HERO):
					slot_score += 7.0
		elif key == "Kuvalayapida":
			for n_slot in sim_state.get_orthogonal_neighbors(slot_idx):
				var occ: int = sim_state.slot_occupant[n_slot]
				if occ >= 0 and sim_state.units[occ].owner_id != acting_player_id and not sim_state.units[occ].is_face_down and sim_state.units[occ].card_type == int(GameConstantsScript.CardType.HERO):
					slot_score += float(sim_state.units[occ].current_attack) * 3.0
		elif hand_card.card_type == int(GameConstantsScript.CardType.PLOY):
			# Timed Ploys (Barren Bones, Ceremony Ploy, Soul Chariot) thrive in safe slots with open neighbors
			var open_adj: int = 0
			for n_slot in sim_state.get_orthogonal_neighbors(slot_idx):
				if sim_state.slot_occupant[n_slot] == -1:
					open_adj += 1
			slot_score += float(open_adj) * 2.2 - zone_dmg * 1.5
		scored_slots.append({"slot": slot_idx, "score": slot_score})
	scored_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)
	var best_slot_idx: int = int(scored_slots[0]["slot"])
	var best_slot_name: StringName = sim_state.slot_names[best_slot_idx]

	var target_names: Array = []
	var bc_bonus: float = 0.0
	if key == "Daitya":
		for a_idx in ally_indices:
			var ally: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			if not ally.is_face_down and ally.card_key == "Alaksmi" and my_emp_slot >= 0:
				var my_emp_idx: int = sim_state.slot_occupant[my_emp_slot]
				if my_emp_idx >= 0 and sim_state.units[my_emp_idx].artifact_name == "Prickly Robe":
					target_names = [ally.node_name]
					bc_bonus = 60.0
					break
		if target_names.is_empty():
			var killable_e: int = pick_top_enemy_hero_idx(sim_state, enemy_indices)
			if killable_e >= 0:
				target_names = [sim_state.units[killable_e].node_name]
				bc_bonus = 12.0
	elif key == "Vodnik":
		var best_e: int = pick_best_vodnik_target_idx(sim_state, acting_player_id, enemy_indices, ally_indices)
		if best_e >= 0:
			target_names = [sim_state.units[best_e].node_name]
			bc_bonus = 14.0
		else:
			# No worthwhile Vodnik reset target — don't play face-up just to reset an enemy Battlecry!
			# Allow Setting Vodnik face-down as a 4/4 ambush blocker instead unless Agas locks Set Heroes.
			if not is_aggro_archetype(archetype) and not sim_state.is_face_down_hero_locked():
				results.append({
					"type": "play_card",
					"card_key": key,
					"card_name": hand_card.node_name,
					"slot_name": best_slot_name,
					"is_face_down": true,
					"target_card_names": [],
					"pre_score": 8.0 + float(hand_card.base_health) * 0.9,
					"score": 8.0 + float(hand_card.base_health) * 0.9,
					"reason": "Set Vodnik face-down at %s" % str(best_slot_name),
				})
			return
	elif key == "Befana":
		var best_bef_idx: int = -1
		var best_bef_val: float = -999.0
		var my_dep_bef: int = deploy_slots.size()
		var my_emp_hp_bef: int = sim_state.get_emperor_hp(acting_player_id)
		var my_p_bef: Dictionary = sim_state.get_player_dict(acting_player_id)
		var enemy_p_bef: Dictionary = sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))
		var enemy_max_ap_bef: int = int(enemy_p_bef["max_ap"])
		var my_fu_heroes_bef: int = 0
		for a_idx_b in ally_indices:
			var au_b: BotSimStateScript.SimUnit = sim_state.units[a_idx_b]
			if au_b.alive and not au_b.is_emperor and not au_b.is_face_down and au_b.card_type == int(GameConstantsScript.CardType.HERO):
				my_fu_heroes_bef += 1
		var enemy_fu_heroes_bef: int = 0
		for e_idx_b in enemy_indices:
			var eu_b: BotSimStateScript.SimUnit = sim_state.units[e_idx_b]
			if eu_b.alive and not eu_b.is_emperor and not eu_b.is_face_down and eu_b.card_type == int(GameConstantsScript.CardType.HERO):
				enemy_fu_heroes_bef += 1
		var ahead_on_board_or_cards_bef: bool = (
			(my_fu_heroes_bef >= enemy_fu_heroes_bef + 2)
			or (int(my_p_bef["hand_count"]) >= int(enemy_p_bef["hand_count"]) + 2)
		)
		var any_enemy_fd_bef: bool = false
		for e_idx in enemy_indices:
			var eu_bef: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not eu_bef.is_face_down:
				continue
			any_enemy_fd_bef = true
			# Never flip a known face-down Pani/Kala back face-up (that re-arms their on_attacked trap!)
			if eu_bef.known_set_cost >= 0 and eu_bef.card_key in ["Pani", "Kala"]:
				continue
			var is_near_emp_bef: bool = my_emp_slot >= 0 and sim_state.compute_grid_distance(eu_bef.slot_index, my_emp_slot) <= 2
			var board_pressure_forces_gamble: bool = (my_dep_bef <= 2 and is_near_emp_bef) or (my_emp_hp_bef <= 10 and my_emp_slot >= 0 and sim_state.compute_grid_distance(eu_bef.slot_index, my_emp_slot) <= 1)
			var bef_val: float = 0.0
			if eu_bef.known_set_cost >= 0:
				bef_val = 18.0 if eu_bef.known_set_cost <= 4 else (4.0 if board_pressure_forces_gamble else -12.0)
			elif eu_bef.public_set_ap_spent >= 0:
				# Legitimate public AP-spent tracking (never reads hidden identity!)
				if eu_bef.public_set_ap_spent <= 4:
					bef_val = 16.0
				else:
					bef_val = 4.0 if board_pressure_forces_gamble else -10.0
			else:
				# Blind Befana flip into unknown enemy Set card:
				# On T4+/high-AP turns, enemy Set cards are frequently 5+ AP threats (e.g., Kunda) that punish blind flips!
				# Never justify a blind gamble just because hard removal is in hand (still a -2 trade);
				# only gamble when already ahead on board/cards or forced by cage/lethal pressure.
				if enemy_max_ap_bef >= 5 or sim_state.game_round >= 5:
					if board_pressure_forces_gamble or ahead_on_board_or_cards_bef:
						bef_val = 6.5
					else:
						bef_val = -7.0
				elif enemy_max_ap_bef >= 4 or sim_state.game_round >= 4:
					if board_pressure_forces_gamble or ahead_on_board_or_cards_bef:
						bef_val = 8.5
					else:
						bef_val = -2.5
				else:
					bef_val = 11.0
			# Prioritize cracking enemy Set cards that are caging our Emperor's deploy ring!
			if is_near_emp_bef and bef_val > 0.0:
				bef_val += 8.0 if my_dep_bef <= 3 else 3.0
			if bef_val > best_bef_val:
				best_bef_val = bef_val
				best_bef_idx = e_idx
		if best_bef_idx >= 0 and best_bef_val > 0.0:
			target_names = [sim_state.units[best_bef_idx].node_name]
			bc_bonus = best_bef_val
		elif any_enemy_fd_bef:
			# Only bad/risky blind Befana targets exist — hold face-up Battlecry or Set Befana face-down!
			if not is_aggro_archetype(archetype) and not sim_state.is_face_down_hero_locked():
				results.append({
					"type": "play_card",
					"card_key": key,
					"card_name": hand_card.node_name,
					"slot_name": best_slot_name,
					"is_face_down": true,
					"target_card_names": [],
					"pre_score": 7.5 + float(hand_card.base_health) * 0.85,
					"score": 7.5 + float(hand_card.base_health) * 0.85,
					"reason": "Set Befana face-down at %s" % str(best_slot_name),
				})
			return
		else:
			# Never play Befana face-up if an allied Set card is on board (Battlecry would destroy our own Set unit!)
			for a_bef_idx in ally_indices:
				if sim_state.units[a_bef_idx].is_face_down:
					return
	elif key == "Erge" or key == "Jall" or key == "Dimme":
		var best_e: int = sim_state.get_emperor_unit_index(sim_state.get_enemy_id(acting_player_id))
		if key == "Erge" and not is_aggro_archetype(archetype):
			var hero_e: int = pick_top_enemy_hero_idx(sim_state, enemy_indices)
			if hero_e >= 0:
				best_e = hero_e
		if best_e >= 0:
			target_names = [sim_state.units[best_e].node_name]
			bc_bonus = 10.0
	elif key == "Carvaka":
		var best_e: int = pick_top_enemy_hero_idx(sim_state, enemy_indices)
		if best_e >= 0:
			target_names = [sim_state.units[best_e].node_name]
			bc_bonus = 10.0
	elif key == "Lamastu":
		var best_lam_idx: int = -1
		var best_lam_score: float = 0.0
		for a_idx in ally_indices:
			var ally: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			var missing_lam: int = ally.max_health - ally.current_health
			if missing_lam >= 2:
				var lam_s: float = float(mini(3, missing_lam)) * (3.2 if ally.is_emperor else 2.2)
				if lam_s > best_lam_score:
					best_lam_score = lam_s
					best_lam_idx = a_idx
		if best_lam_idx >= 0:
			target_names = [sim_state.units[best_lam_idx].node_name]
			bc_bonus = best_lam_score * float(active_matchup_profile.get("heal_urgency_mult", 1.0))
		else:
			# No injured ally: avoid wasting Lamastu's battlecry on healthy allies (e.g. Kunda) or enemies!
			var my_emp_lam_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
			var my_emp_lam_hp: int = sim_state.units[my_emp_lam_idx].current_health if my_emp_lam_idx >= 0 else 20
			if my_emp_lam_hp <= 11 and my_emp_lam_idx >= 0:
				target_names = [sim_state.units[my_emp_lam_idx].node_name]
				bc_bonus = -4.0
			else:
				if not is_aggro_archetype(archetype) and not sim_state.is_face_down_hero_locked():
					results.append({
						"type": "play_card",
						"card_key": key,
						"card_name": hand_card.node_name,
						"slot_name": best_slot_name,
						"is_face_down": true,
						"target_card_names": [],
						"pre_score": 5.5 + float(hand_card.base_health) * 0.7,
						"score": 5.5 + float(hand_card.base_health) * 0.7,
						"reason": "Set Lamastu face-down at %s" % str(best_slot_name),
					})
				return
	elif key == "Alaksmi":
		var my_emp_hp_al: int = sim_state.get_emperor_hp(acting_player_id)
		var robe_pkg_al: bool = has_robe_combo_package(sim_state, acting_player_id, archetype)
		var my_emp_idx_al: int = sim_state.get_emperor_unit_index(acting_player_id)
		var robe_equipped_al: bool = my_emp_idx_al >= 0 and sim_state.units[my_emp_idx_al].artifact_name == "Prickly Robe"
		var has_daitya_al: bool = false
		for hc_da in sim_state.hand_cards:
			if not hc_da.used and hc_da.card_key == "Daitya":
				has_daitya_al = true
				break
		if robe_pkg_al and not (robe_equipped_al and has_daitya_al) and my_emp_hp_al >= 14 and ally_indices.size() >= 2:
			bc_bonus = -9.0
	elif key == "Nintu":
		var my_emp_n_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
		if my_emp_n_idx >= 0:
			var missing_n: int = sim_state.units[my_emp_n_idx].max_health - sim_state.units[my_emp_n_idx].current_health
			if missing_n >= 3:
				bc_bonus = float(mini(4, missing_n)) * 2.8 * float(active_matchup_profile.get("heal_urgency_mult", 1.0))
			elif missing_n <= 1:
				bc_bonus = -5.5 if ally_indices.size() <= 1 else -9.0
	elif key == "Sinhika":
		var my_emp_s_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
		var sinhika_can_swing: bool = false
		if my_emp_s_idx >= 0 and sim_state.can_sim_unit_attack_flag(sim_state.units[my_emp_s_idx]):
			var my_es: BotSimStateScript.SimUnit = sim_state.units[my_emp_s_idx]
			var s_slots: PackedInt32Array = PackedInt32Array([my_es.slot_index])
			if sim_state.can_sim_unit_move(my_es):
				for rs in sim_state.get_reachable_move_slots(my_emp_s_idx):
					s_slots.append(rs)
			for rs_slot in s_slots:
				for e_idx in enemy_indices:
					var en: BotSimStateScript.SimUnit = sim_state.units[e_idx]
					if en.alive and sim_state.compute_grid_distance(rs_slot, en.slot_index) <= my_es.attack_range:
						sinhika_can_swing = true
						break
				if sinhika_can_swing:
					break
		bc_bonus = 18.0 if sinhika_can_swing else -14.0
	elif key == "Tawiskala":
		var my_deck_tw: int = int(sim_state.get_player_dict(acting_player_id)["deck_count"])
		var en_deck_tw: int = int(sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))["deck_count"])
		var tawiskala_hold_thr: int = int(active_matchup_profile.get("tawiskala_hold_deck_threshold", 10))
		var best_copy: int = pick_top_enemy_hero_idx(sim_state, enemy_indices)
		if best_copy < 0:
			best_copy = pick_top_enemy_hero_idx(sim_state, ally_indices)
		if best_copy >= 0:
			var copy_key: String = sim_state.units[best_copy].card_key
			target_names = [sim_state.units[best_copy].node_name]
			if my_deck_tw <= 4:
				bc_bonus = 24.0
			elif my_deck_tw <= 8:
				bc_bonus = 14.0
			elif (not is_aggro_archetype(archetype)) and my_deck_tw > tawiskala_hold_thr and en_deck_tw <= my_deck_tw + 4 and not (copy_key in ["Ereshkigal", "Puadotaci", "Elel", "Satan", "Shiva", "Lucifer"]):
				bc_bonus = -9.5 # Hold Tawiskala in control mirrors to reset fatigue late!
			else:
				bc_bonus = 10.0
	elif key == "Erzulie Dantor":
		var best_erz_idx: int = -1
		var best_erz_score: float = 3.5
		for idx_list in [ally_indices, enemy_indices]:
			for u_idx in idx_list:
				var cand_u: BotSimStateScript.SimUnit = sim_state.units[u_idx]
				if not cand_u.alive or cand_u.is_emperor or cand_u.is_face_down or cand_u.card_type != int(GameConstantsScript.CardType.HERO):
					continue
				if cand_u.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or cand_u.has_status_bit(BotSimStateScript.STATUS_INVIS):
					continue
				var clone_score: float = estimate_sim_unit_value(cand_u, true) - 5.0
				if cand_u.card_key == "Sabina":
					clone_score += 11.0 # Volatile Sabina fodder + double-seeding both decks!
				elif cand_u.card_key in ["Ereshkigal", "Nintu", "Satan", "Shiva", "Puadotaci", "Lamastu"]:
					clone_score += 9.5
				elif cand_u.base_cost >= 5:
					clone_score += 5.5
				if clone_score > best_erz_score:
					best_erz_score = clone_score
					best_erz_idx = u_idx
		if best_erz_idx >= 0:
			target_names = [sim_state.units[best_erz_idx].node_name]
			bc_bonus = best_erz_score
		else:
			bc_bonus = -7.0
	elif key == "Grendel":
		var my_emp_hp_gr: int = sim_state.get_emperor_hp(acting_player_id)
		var cur_ap_gr: int = int(sim_state.get_player_dict(acting_player_id)["current_ap"])
		var has_transform_or_strip_gr: bool = false
		for hc_gr in sim_state.hand_cards:
			if not hc_gr.used and hc_gr.card_key in ["Mutating Poison", "Chonchon"] and hc_gr.effective_cost <= cur_ap_gr:
				has_transform_or_strip_gr = true
				break
		var best_gr_idx: int = -1
		var best_gr_score: float = 5.5
		var has_any_enemy_fu_hero_gr: bool = false
		var has_non_self_lethal_enemy_target_gr: bool = false
		for e_idx in enemy_indices:
			var enemy_gr: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not enemy_gr.alive or enemy_gr.is_emperor or enemy_gr.is_face_down or enemy_gr.card_type != int(GameConstantsScript.CardType.HERO):
				continue
			has_any_enemy_fu_hero_gr = true
			if enemy_gr.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or enemy_gr.has_status_bit(BotSimStateScript.STATUS_INVIS):
				continue
			var self_damage: int = 1 + enemy_gr.base_cost
			if self_damage < my_emp_hp_gr:
				has_non_self_lethal_enemy_target_gr = true
			# Never waste 5 AP + self-damage on cheap <=2 AP fodder like Lilith/Diti unless heavily buffed
			if enemy_gr.base_cost <= 2 and enemy_gr.current_attack < 4:
				continue
			if self_damage >= my_emp_hp_gr:
				continue
			var cost_penalty_weight: float = 2.2 if my_emp_hp_gr <= 12 else 1.25
			var gr_score: float = estimate_sim_unit_value(enemy_gr, false) - float(self_damage) * cost_penalty_weight
			# Strongly penalize spending Grendel on free-cycle tokens (Sabina/Yo Kotsu), especially when transform/Chonchon/combat trades exist!
			if enemy_gr.card_key in GRENDEL_FREE_CYCLE_TOKENS and enemy_gr.current_attack < 6 and not enemy_gr.has_status_bit(BotSimStateScript.STATUS_TAUNT):
				var has_combat_trade_gr: bool = false
				for a_tr_idx in ally_indices:
					var ally_tr: BotSimStateScript.SimUnit = sim_state.units[a_tr_idx]
					if not ally_tr.alive or ally_tr.is_emperor or ally_tr.is_face_down:
						continue
					if sim_state.can_sim_unit_attack_flag(ally_tr) and sim_state.get_effective_attack_damage(ally_tr) >= enemy_gr.current_health:
						if sim_state.can_unit_attack_target(a_tr_idx, e_idx):
							has_combat_trade_gr = true
							break
						if sim_state.can_sim_unit_move(ally_tr):
							for mv_s in sim_state.get_reachable_move_slots(a_tr_idx):
								if sim_state.compute_grid_distance(mv_s, enemy_gr.slot_index) <= ally_tr.attack_range:
									has_combat_trade_gr = true
									break
						if has_combat_trade_gr:
							break
				if has_transform_or_strip_gr or has_combat_trade_gr:
					continue
				gr_score -= 12.0
			if gr_score > best_gr_score:
				best_gr_score = gr_score
				best_gr_idx = e_idx
		var has_allied_fu_hero_gr: bool = false
		for a_idx_gr in ally_indices:
			var ally_gr: BotSimStateScript.SimUnit = sim_state.units[a_idx_gr]
			if ally_gr.alive and not ally_gr.is_emperor and not ally_gr.is_face_down and ally_gr.card_type == int(GameConstantsScript.CardType.HERO):
				has_allied_fu_hero_gr = true
				break
		if best_gr_idx >= 0:
			target_names = [sim_state.units[best_gr_idx].node_name]
			bc_bonus = best_gr_score
		elif has_allied_fu_hero_gr or has_any_enemy_fu_hero_gr:
			# NEVER play Grendel face-up when an allied face-up Hero would be executed (or only bad targets exist)!
			# Grendel Set Restraint: ONLY allow Setting Grendel face-down when playing it face-up would self-lethal our Emperor
			# OR zero legal enemy face-up Hero targets exist (otherwise hold Grendel in hand!).
			if (not has_non_self_lethal_enemy_target_gr) and not is_aggro_archetype(archetype) and not sim_state.is_face_down_hero_locked():
				results.append({
					"type": "play_card",
					"card_key": key,
					"card_name": hand_card.node_name,
					"slot_name": best_slot_name,
					"is_face_down": true,
					"target_card_names": [],
					"pre_score": 8.5 + float(hand_card.base_health) * 0.9,
					"score": 8.5 + float(hand_card.base_health) * 0.9,
					"reason": "Set Grendel face-down at %s" % str(best_slot_name),
				})
			return
		else:
			# Completely empty Hero board: playing Grendel FIRST (no target = 0 self-damage) is safe!
			bc_bonus = -1.5
	elif key == "Legba":
		var my_emp_hp_lg: int = sim_state.get_emperor_hp(acting_player_id)
		var total_taunts: int = 0
		var legba_score: float = 0.0
		for e_idx in enemy_indices:
			var enemy_lg: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if enemy_lg.alive and not enemy_lg.is_face_down and enemy_lg.has_status_bit(BotSimStateScript.STATUS_TAUNT):
				total_taunts += 1
				legba_score += 14.0
		for a_idx in ally_indices:
			var ally_lg: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			if ally_lg.alive and not ally_lg.is_face_down and ally_lg.has_status_bit(BotSimStateScript.STATUS_TAUNT):
				total_taunts += 1
				legba_score += 6.5 if my_emp_hp_lg >= 11 else -8.0
		bc_bonus = legba_score if total_taunts > 0 else -8.0
	elif key == "Drud":
		var best_dr_idx: int = -1
		var best_dr_score: float = -1.0
		for e_idx in enemy_indices:
			var enemy_dr: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not enemy_dr.alive or not enemy_dr.is_face_down:
				continue
			var dr_score: float = 10.0
			if enemy_dr.known_set_cost >= 0:
				dr_score += float(enemy_dr.known_set_cost) * 1.5
			if my_emp_slot >= 0 and sim_state.compute_grid_distance(enemy_dr.slot_index, my_emp_slot) <= 2:
				dr_score += 5.0
			if dr_score > best_dr_score:
				best_dr_score = dr_score
				best_dr_idx = e_idx
		if best_dr_idx >= 0:
			target_names = [sim_state.units[best_dr_idx].node_name]
			bc_bonus = 11.0
		else:
			bc_bonus = -2.0
	elif key == "Sta Au" or key == "Drug":
		var best_sf_idx: int = -1
		var best_sf_score: float = -1.0
		for e_idx in enemy_indices:
			var enemy_sf: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not enemy_sf.alive or not enemy_sf.is_face_down:
				continue
			if enemy_sf.known_set_cost >= 0 and enemy_sf.card_key in ["Pani", "Kala"]:
				continue
			var sf_score: float = 10.0
			if enemy_sf.known_set_cost >= 0:
				sf_score += float(enemy_sf.known_set_cost)
			if my_emp_slot >= 0 and sim_state.compute_grid_distance(enemy_sf.slot_index, my_emp_slot) <= 2:
				sf_score += 4.0
			if sf_score > best_sf_score:
				best_sf_score = sf_score
				best_sf_idx = e_idx
		if best_sf_idx >= 0:
			target_names = [sim_state.units[best_sf_idx].node_name]
			bc_bonus = 10.0
		else:
			bc_bonus = -2.0
	elif key == "Dera Buranka":
		var own_playable_spells: int = 0
		for hc_sp in sim_state.hand_cards:
			if not hc_sp.used and hc_sp.card_type == int(GameConstantsScript.CardType.SPELL) and hc_sp.effective_cost <= int(sim_state.get_player_dict(acting_player_id)["max_ap"]) + 1:
				own_playable_spells += 1
		var enemy_p_db: Dictionary = sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))
		var enemy_hand_db: int = int(enemy_p_db["hand_count"])
		var enemy_next_ap_db: int = mini(BotSimStateScript.OVERALL_MAX_AP, int(enemy_p_db["max_ap"]) + 1)
		var disrupt_mult_db: float = float(active_matchup_profile.get("disruption_urgency_mult", 1.0))
		if own_playable_spells == 0 and enemy_hand_db >= 2 and enemy_next_ap_db >= 4:
			bc_bonus = (13.0 + (3.5 if str(enemy_p_db["emperor_id"]) == "Emperor of Lost Paradise" else 0.0)) * disrupt_mult_db
		elif own_playable_spells == 0 and enemy_hand_db >= 2:
			bc_bonus = 9.5 + (3.0 if str(enemy_p_db["emperor_id"]) == "Emperor of Lost Paradise" else 0.0)
		elif own_playable_spells == 1 and enemy_hand_db >= 3 and enemy_next_ap_db >= 5:
			bc_bonus = 6.5 * disrupt_mult_db
		elif own_playable_spells >= 2:
			bc_bonus = -5.5
		else:
			bc_bonus = 3.0
	elif key == "Agas":
		var enemy_p_ag: Dictionary = sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))
		var enemy_fd_count_ag: int = 0
		for e_idx in enemy_indices:
			if sim_state.units[e_idx].is_face_down:
				enemy_fd_count_ag += 1
		if str(enemy_p_ag["emperor_id"]) == "Emperor of Lost Paradise" or enemy_fd_count_ag >= 1:
			bc_bonus = 7.5
		else:
			bc_bonus = 2.5
	else:
		# Phase 5: Generic BotCardTagger-driven battlecry target & bonus evaluation
		var gen_bc: Dictionary = evaluate_generic_tagged_sim_battlecry(sim_state, acting_player_id, key, ally_indices, enemy_indices)
		target_names = gen_bc.get("target_names", [])
		bc_bonus = float(gen_bc.get("bc_bonus", 0.0))

	var is_non_battlecry_boss: bool = BotCardTaggerScript.is_non_battlecry_boss(key)
	var enemy_player_for_boss: Dictionary = sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))
	var enemy_is_lp_boss: bool = str(enemy_player_for_boss["emperor_id"]) == "Emperor of Lost Paradise"
	var enemy_next_ap_boss: int = mini(10, int(enemy_player_for_boss["max_ap"]) + 1)
	var enemy_open_removal_boss: bool = int(enemy_player_for_boss["hand_count"]) >= 2 and (enemy_next_ap_boss >= 4 if enemy_is_lp_boss else enemy_next_ap_boss >= 5)
	var has_same_turn_boss_payoff: bool = false
	if key == "Satan":
		var my_p_boss: Dictionary = sim_state.get_player_dict(acting_player_id)
		var leftover_ap_boss: int = int(my_p_boss["current_ap"]) - hand_card.effective_cost
		var my_emp_boss_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
		if leftover_ap_boss >= 2 and my_emp_boss_idx >= 0 and sim_state.units[my_emp_boss_idx].card_key == "Emperor of Lost Paradise" and not bool(my_p_boss["emperor_skill_used"]) and sim_state.can_sim_unit_attack_flag(sim_state.units[my_emp_boss_idx]):
			has_same_turn_boss_payoff = true
		elif leftover_ap_boss >= 1:
			for other_hc in sim_state.hand_cards:
				if not other_hc.used and other_hc.node_name != hand_card.node_name and other_hc.card_key in ["Evil Murmur", "Pipedream Reverb", "Soul Freeze", "Cursed Mirror"] and other_hc.effective_cost <= leftover_ap_boss:
					has_same_turn_boss_payoff = true
					break
	var my_emp_hp_boss: int = sim_state.get_emperor_hp(acting_player_id)
	var protect_naked_boss: bool = is_non_battlecry_boss and enemy_open_removal_boss and not has_same_turn_boss_payoff and my_emp_hp_boss > 9
	var pre_s: float = 8.0 + float(hand_card.base_attack) * 1.4 + float(hand_card.base_health) + float(hand_card.effective_cost) * 1.2 + bc_bonus
	if protect_naked_boss:
		pre_s -= 11.5 if key == "Satan" else 8.0
	results.append({
		"type": "play_card",
		"card_key": key,
		"card_name": hand_card.node_name,
		"slot_name": best_slot_name,
		"is_face_down": false,
		"target_card_names": target_names,
		"pre_score": pre_s,
		"score": pre_s,
		"reason": "Play %s at %s" % [key, str(best_slot_name)],
	})

	if (not sim_state.is_face_down_hero_locked()) and (not is_aggro_archetype(archetype) or protect_naked_boss) and (not is_charge) and (not BotCardTaggerScript.is_no_set_face_down_card(key)) and hand_card.card_type == int(GameConstantsScript.CardType.HERO) and (hand_card.base_health >= 3 or key == "Diti"):
		var my_emp_hp_set: int = sim_state.get_emperor_hp(acting_player_id)
		var diti_emergency_set: bool = (key == "Diti" and my_emp_hp_set <= 10 and sim_state.game_round >= 7)
		var enemy_p_set: Dictionary = sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))
		var enemy_is_lp_high_ap: bool = str(enemy_p_set["emperor_id"]) == "Emperor of Lost Paradise" and int(enemy_p_set["current_ap"]) >= 4 and int(enemy_p_set["hand_count"]) >= 3
		if key == "Alaksmi" and has_robe_combo_package(sim_state, acting_player_id, archetype) and enemy_is_lp_high_ap:
			return # Risk of Befana/snipe on Alaksmi — prefer holding safely in hand over Set!
		var enemy_dep_for_cage: int = sim_state.get_valid_deploy_slots(sim_state.get_enemy_id(acting_player_id)).size()
		var has_board_lead: bool = ally_indices.size() >= enemy_indices.size() + 1
		var cage_slot_idx: int = -1
		if enemy_emp_slot >= 0 and (has_board_lead or enemy_dep_for_cage <= 4):
			var best_cage_dist: int = 99
			for s_cand in deploy_slots:
				var d_en: int = sim_state.compute_grid_distance(s_cand, enemy_emp_slot)
				if d_en <= 2 and d_en < best_cage_dist:
					best_cage_dist = d_en
					cage_slot_idx = s_cand
		if protect_naked_boss:
			var boss_set_score: float = 16.0 + float(hand_card.base_health) * 1.15 + (4.0 if key == "Satan" else 1.5)
			results.append({
				"type": "play_card",
				"card_key": key,
				"card_name": hand_card.node_name,
				"slot_name": best_slot_name,
				"is_face_down": true,
				"target_card_names": [],
				"pre_score": boss_set_score,
				"score": boss_set_score,
				"reason": "Set %s face-down to dodge removal at %s" % [key, str(best_slot_name)],
			})
		elif key in ["Sappo Feruso", "Chert", "Sion", "Pani", "Nisroch", "Moloch", "Adrammelech"] or diti_emergency_set:
			results.append({
				"type": "play_card",
				"card_key": key,
				"card_name": hand_card.node_name,
				"slot_name": best_slot_name,
				"is_face_down": true,
				"target_card_names": [],
				"pre_score": 7.0 + float(hand_card.base_health) * 0.8,
				"score": 7.0 + float(hand_card.base_health) * 0.8,
				"reason": "Set %s face-down at %s" % [key, str(best_slot_name)],
			})
		elif cage_slot_idx >= 0 and hand_card.base_attack >= 3 and hand_card.base_health >= 3:
			# Board-advantage or anti-passive-LP Set cage: park a spell/Blood-Offering-immune threat beside
			# the enemy Emperor to shrink their deploy slots and stage lethal!
			var cage_slot_name: StringName = sim_state.slot_names[cage_slot_idx]
			var enemy_p_cage: Dictionary = sim_state.get_player_dict(sim_state.get_enemy_id(acting_player_id))
			var passive_lp_cage_bonus: float = 4.5 if (str(enemy_p_cage.get("emperor_id", "")) == "Emperor of Lost Paradise" and int(enemy_p_cage.get("hand_count", 0)) >= 7 and enemy_indices.size() <= 1) else 0.0
			var cage_score: float = 8.5 + float(hand_card.base_attack) * 0.8 + (4.0 if enemy_dep_for_cage <= 2 else 0.0) + passive_lp_cage_bonus
			results.append({
				"type": "play_card",
				"card_key": key,
				"card_name": hand_card.node_name,
				"slot_name": cage_slot_name,
				"is_face_down": true,
				"target_card_names": [],
				"pre_score": cage_score,
				"score": cage_score,
				"reason": "Set %s face-down to cage at %s" % [key, str(cage_slot_name)],
			})


func evaluate_generic_tagged_sim_battlecry(
	sim_state: BotSimStateScript,
	acting_player_id: int,
	card_key: String,
	ally_indices: Array[int],
	enemy_indices: Array[int]
) -> Dictionary:
	var profile: Dictionary = BotCardTaggerScript.get_profile_by_id(card_key)
	var tags: int = int(profile.get("tags", 0))
	var target_team: String = str(profile.get("target_team", "none"))
	var target_scope: String = str(profile.get("target_scope", "none"))
	var can_target_emp: bool = bool(profile.get("can_target_emperor", false))
	var target_names: Array = []
	var bc_bonus: float = 0.0

	if (tags & BotCardTaggerScript.TAG_BATTLECRY) == 0:
		if (tags & BotCardTaggerScript.TAG_TIMED_PLOY) != 0:
			bc_bonus += 6.5
		return {"target_names": target_names, "bc_bonus": bc_bonus}

	# 1. Force-attack battlecry (e.g. Nurarihyon)
	if bool(profile.get("is_force_attack", false)):
		var tok_atk_total: int = 0
		var tok_cnt: int = 0
		for a_idx in ally_indices:
			var au: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			if au.alive and not au.is_face_down and au.card_key == "Yo Kotsu":
				tok_cnt += 1
				tok_atk_total += maxi(0, au.current_attack)
		if tok_cnt <= 0:
			return {"target_names": [], "bc_bonus": -8.0}
		var enemy_emp_idx: int = sim_state.get_emperor_unit_index(sim_state.get_enemy_id(acting_player_id))
		var best_t_idx: int = -1
		var best_t_score: float = -1.0
		if can_target_emp and enemy_emp_idx >= 0:
			var emp_u: BotSimStateScript.SimUnit = sim_state.units[enemy_emp_idx]
			if tok_atk_total >= emp_u.current_health:
				return {"target_names": [emp_u.node_name], "bc_bonus": 100.0}
			best_t_idx = enemy_emp_idx
			best_t_score = float(tok_atk_total) * 3.0
		for e_idx in enemy_indices:
			var eu: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not eu.alive or eu.is_emperor or eu.is_face_down:
				continue
			if eu.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or eu.has_status_bit(BotSimStateScript.STATUS_INVIS):
				continue
			var s: float = estimate_sim_unit_value(eu, false)
			if tok_atk_total >= eu.current_health:
				s += 10.0
			if s > best_t_score:
				best_t_score = s
				best_t_idx = e_idx
		if best_t_idx >= 0:
			return {"target_names": [sim_state.units[best_t_idx].node_name], "bc_bonus": best_t_score}
		return {"target_names": [], "bc_bonus": -4.0}

	# 2. Set-HP-low battlecry (e.g. Enma: set_hp(t, 1))
	if bool(profile.get("is_set_hp_low", false)):
		var best_hp_idx: int = -1
		var best_hp_score: float = 1.0
		for e_idx in enemy_indices:
			var eu: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if not eu.alive or eu.is_emperor or eu.is_face_down or eu.card_type != int(GameConstantsScript.CardType.HERO):
				continue
			if eu.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or eu.has_status_bit(BotSimStateScript.STATUS_INVIS):
				continue
			if eu.current_health >= 3:
				var s: float = float(eu.current_health - 1) * 3.0 + estimate_sim_unit_value(eu, false) * 0.4
				if s > best_hp_score:
					best_hp_score = s
					best_hp_idx = e_idx
		if best_hp_idx >= 0:
			return {"target_names": [sim_state.units[best_hp_idx].node_name], "bc_bonus": best_hp_score}
		return {"target_names": [], "bc_bonus": -4.0}

	# 3. Ally transform battlecry (e.g. Nure Onna: transform Yo Kotsu -> Goriki Oni)
	if bool(profile.get("is_transform_ally", false)):
		var best_tr_idx: int = -1
		var best_tr_score: float = -1.0
		for a_idx in ally_indices:
			var au: BotSimStateScript.SimUnit = sim_state.units[a_idx]
			if not au.alive or au.is_emperor or au.is_face_down:
				continue
			if au.card_key == "Yo Kotsu" or au.base_cost <= 1:
				var s: float = 14.0 + (2.5 if not au.can_attack else 0.0)
				if s > best_tr_score:
					best_tr_score = s
					best_tr_idx = a_idx
		if best_tr_idx >= 0:
			return {"target_names": [sim_state.units[best_tr_idx].node_name], "bc_bonus": best_tr_score}
		return {"target_names": [], "bc_bonus": -9.0}

	# 4. Permanent token buff (e.g. Hinoenma)
	if (tags & BotCardTaggerScript.TAG_TOKEN_BUFF) != 0:
		var tok_cnt: int = sim_state.count_allied_tokens_or_heroes(acting_player_id, "Yo Kotsu")
		bc_bonus += 10.5 + float(tok_cnt) * 2.5

	# 5. Token summon battlecry (e.g. Umibozu)
	if (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
		bc_bonus += 5.5

	# 6. Draw / add_to_hand battlecry (e.g. Oitekebori)
	if (tags & BotCardTaggerScript.TAG_DRAW) != 0:
		var draw_n: int = maxi(1, int(profile.get("draw_amount", 1)))
		bc_bonus += float(draw_n) * 3.5

	# 7. Generic single-target enemy damage/removal battlecry
	if target_scope == "single" and (target_team == "enemy" or target_team == "any"):
		if (tags & (BotCardTaggerScript.TAG_DAMAGE_REMOVAL | BotCardTaggerScript.TAG_HARD_REMOVAL)) != 0:
			var best_e: int = pick_top_enemy_hero_idx(sim_state, enemy_indices)
			if best_e >= 0:
				target_names = [sim_state.units[best_e].node_name]
				bc_bonus += 8.0
			elif can_target_emp:
				var en_emp: int = sim_state.get_emperor_unit_index(sim_state.get_enemy_id(acting_player_id))
				if en_emp >= 0:
					target_names = [sim_state.units[en_emp].node_name]
					bc_bonus += 5.0
	elif target_scope == "single" and target_team == "ally":
		if (tags & (BotCardTaggerScript.TAG_BUFF_ATTACK | BotCardTaggerScript.TAG_BUFF_HEALTH)) != 0:
			for a_idx in ally_indices:
				var au: BotSimStateScript.SimUnit = sim_state.units[a_idx]
				if au.alive and not au.is_face_down and not au.is_emperor:
					target_names = [au.node_name]
					bc_bonus += 6.0
					break

	return {"target_names": target_names, "bc_bonus": bc_bonus}


func pick_best_vodnik_target_idx(sim_state: BotSimStateScript, acting_player_id: int, enemy_indices: Array[int], ally_indices: Array[int] = []) -> int:
	var p_dict: Dictionary = sim_state.get_player_dict(acting_player_id)
	var cur_ap: int = int(p_dict["current_ap"])
	var has_befana_combo: bool = false
	if cur_ap >= 8:
		for hc in sim_state.hand_cards:
			if not hc.used and hc.card_key == "Befana":
				has_befana_combo = true
				break
	var best_enemy_idx: int = -1
	var best_enemy_val: float = 6.5
	var has_any_enemy_fu_hero: bool = false
	for idx in enemy_indices:
		var unit: BotSimStateScript.SimUnit = sim_state.units[idx]
		if not unit.alive or unit.is_emperor or unit.is_face_down or unit.card_type != int(GameConstantsScript.CardType.HERO):
			continue
		has_any_enemy_fu_hero = true
		if unit.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or unit.has_status_bit(BotSimStateScript.STATUS_INVIS):
			continue
		var has_buffs: bool = (unit.current_attack > unit.base_attack) or (unit.current_health > unit.base_health)
		var has_artifact: bool = (unit.artifact_name != "")
		var has_taunt_or_shield: bool = unit.has_status_bit(BotSimStateScript.STATUS_TAUNT) or unit.has_status_bit(BotSimStateScript.STATUS_SHIELD)
		var is_befana_kill: bool = has_befana_combo and unit.base_cost <= 4
		if BotCardTaggerScript.is_never_flip_enemy_unit(unit.card_key) and not is_befana_kill:
			continue
		var is_dangerous_bc: bool = BotCardTaggerScript.is_dangerous_battlecry_unit(unit.card_key)
		if is_dangerous_bc and not is_befana_kill and not has_buffs and not has_artifact and not has_taunt_or_shield:
			continue
		var val: float = estimate_sim_unit_value(unit, false)
		if has_taunt_or_shield:
			val += 7.0
		if unit.card_key == "Pani":
			val += 12.0 # Setting Pani face-down disables her pre-combat AoE board wipe!
		elif unit.card_key == "Kala":
			val += 10.0 # Setting Kala face-down disables her pre-combat HP reflect!
		if has_artifact:
			val += 6.5
		if has_buffs:
			val += 7.5
		if is_dangerous_bc and not is_befana_kill:
			val -= 8.0
		if is_befana_kill:
			val += 18.0
		if val > best_enemy_val:
			best_enemy_val = val
			best_enemy_idx = idx
	if best_enemy_idx >= 0:
		return best_enemy_idx

	# Allied targets: only self-flip an allied Hero when NO better enemy target exists AND it profitably
	# saves/cleanses/heals the ally. Heavily penalize self-flipping while enemy face-up heroes are on board!
	var best_ally_idx: int = -1
	var best_ally_val: float = 6.5
	for ally_idx in ally_indices:
		var ally: BotSimStateScript.SimUnit = sim_state.units[ally_idx]
		if not ally.alive or ally.is_emperor or ally.is_face_down or ally.card_type != int(GameConstantsScript.CardType.HERO):
			continue
		if ally.card_key == "Vodnik":
			continue
		# Never self-flip allied persistent value/board-clear units (e.g. Jarri, Elel) unless Silenced!
		if (ally.card_key in VODNIK_PROTECTED_ALLY_ENGINES) and not ally.has_status_bit(BotSimStateScript.STATUS_SILENCED):
			continue
		if ally.has_status_bit(BotSimStateScript.STATUS_TAUNT) or ally.has_status_bit(BotSimStateScript.STATUS_SHIELD):
			continue
		if ally.artifact_name != "" and ally.artifact_turns >= 2:
			continue
		var ally_missing_hp: int = maxi(0, ally.base_health - ally.current_health)
		var is_hard_cursed: bool = ally.has_status_bit(BotSimStateScript.STATUS_PARALYZED) or ally.has_status_bit(BotSimStateScript.STATUS_SLUMBER)
		var is_soft_cursed: bool = ally.has_status_bit(BotSimStateScript.STATUS_BLIND) or ally.has_status_bit(BotSimStateScript.STATUS_GROUNDED)
		if ally.summoned_this_turn and ally.card_key != "Ereshkigal" and not is_hard_cursed and not is_soft_cursed and ally_missing_hp < 2:
			continue
		var my_emp_v_idx: int = sim_state.get_emperor_unit_index(acting_player_id)
		var nintu_heal_ready: bool = ally.card_key == "Nintu" and my_emp_v_idx >= 0 and (sim_state.units[my_emp_v_idx].max_health - sim_state.units[my_emp_v_idx].current_health) >= 3
		var is_reusable_bc: bool = ((not ally.summoned_this_turn) or ally.card_key == "Ereshkigal") and (BotCardTaggerScript.is_reusable_battlecry_ally(ally.card_key) or nintu_heal_ready) and not ally.can_attack
		if has_any_enemy_fu_hero:
			# While enemy face-up heroes exist, NEVER self-flip a healthy/uncursed ally just to re-arm Battlecry!
			if not is_hard_cursed and ally_missing_hp < 3:
				continue
		elif not is_hard_cursed and not is_soft_cursed and ally_missing_hp < 2 and not is_reusable_bc:
			continue
		var ally_val: float = 0.0
		if is_hard_cursed:
			ally_val += 10.5
		elif is_soft_cursed:
			ally_val += 6.5
		if ally_missing_hp >= 2:
			ally_val += float(ally_missing_hp) * 2.4
		if is_reusable_bc and not has_any_enemy_fu_hero:
			ally_val += 7.5
		if (BotCardTaggerScript.is_reusable_battlecry_ally(ally.card_key) or nintu_heal_ready) and not has_any_enemy_fu_hero:
			ally_val += 3.0
		if has_any_enemy_fu_hero:
			ally_val -= 12.0
		if ally.current_attack > ally.base_attack:
			ally_val -= float(ally.current_attack - ally.base_attack) * 2.5
		if ally.can_attack and not is_hard_cursed:
			ally_val -= 6.0 # Don't forfeit a ready attack unless cleansing a hard lock!
		if ally_val > best_ally_val:
			best_ally_val = ally_val
			best_ally_idx = ally_idx
	return best_ally_idx


func pick_top_enemy_hero_idx(sim_state: BotSimStateScript, unit_indices: Array[int]) -> int:
	var best_idx: int = -1
	var best_val: float = -1.0
	for idx in unit_indices:
		var unit: BotSimStateScript.SimUnit = sim_state.units[idx]
		if not unit.alive or unit.is_emperor or unit.is_face_down or unit.card_type != int(GameConstantsScript.CardType.HERO):
			continue
		if unit.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or unit.has_status_bit(BotSimStateScript.STATUS_INVIS):
			continue
		var val: float = estimate_sim_unit_value(unit, false)
		if val > best_val:
			best_val = val
			best_idx = idx
	return best_idx


func compute_slot_enemy_damage(sim_state: BotSimStateScript, slot_index: int, enemy_indices: Array[int], target_is_invis: bool = false) -> float:
	var total: float = 0.0
	for e_idx in enemy_indices:
		var enemy: BotSimStateScript.SimUnit = sim_state.units[e_idx]
		if not enemy.alive or enemy.is_face_down:
			continue
		if target_is_invis and not enemy.has_status_bit(BotSimStateScript.STATUS_IGNORE_INVIS):
			continue
		if enemy.has_status_bit(BotSimStateScript.STATUS_PARALYZED) or enemy.has_status_bit(BotSimStateScript.STATUS_SLUMBER) or enemy.has_status_bit(BotSimStateScript.STATUS_BLIND):
			continue
		var eff_atk: int = sim_state.get_effective_attack_damage(enemy)
		if eff_atk <= 0:
			continue
		var move_r: int = 0 if (enemy.has_status_bit(BotSimStateScript.STATUS_GROUNDED) or enemy.has_status_bit(BotSimStateScript.STATUS_CANNOT_MOVE)) else enemy.move_range
		if sim_state.compute_grid_distance(slot_index, enemy.slot_index) <= enemy.attack_range + move_r:
			total += float(eff_atk)
	return total


func count_empty_slots_within_distance(sim_state: BotSimStateScript, center_slot: int, max_distance: int) -> int:
	if center_slot < 0:
		return 0
	var count: int = 0
	for slot_idx in range(sim_state.slot_occupant.size()):
		if sim_state.slot_occupant[slot_idx] == -1 and sim_state.compute_grid_distance(slot_idx, center_slot) <= max_distance:
			count += 1
	return count


func simulate_opponent_greedy_reply(
	reply_state: BotSimStateScript,
	enemy_player_id: int,
	enable_public_hand_reply: bool = false
) -> bool:
	var target_player_id: int = reply_state.get_enemy_id(enemy_player_id)
	var actions_taken: int = 0

	while actions_taken < MAX_OPPONENT_REPLY_ACTIONS:
		if reply_state.get_emperor_hp(target_player_id) <= 0:
			return true

		var best_action: Dictionary = {}
		var best_score: float = 0.5
		var emp_idx: int = reply_state.get_emperor_unit_index(target_player_id)

		for idx in range(reply_state.units.size()):
			var attacker: BotSimStateScript.SimUnit = reply_state.units[idx]
			if not attacker.alive or attacker.owner_id != enemy_player_id:
				continue
			if attacker.is_face_down:
				continue

			# A. Direct attack
			if reply_state.can_sim_unit_attack_flag(attacker) and reply_state.get_effective_attack_damage(attacker) > 0:
				var atk_dmg: int = reply_state.get_effective_attack_damage(attacker)
				for def_idx in range(reply_state.units.size()):
					if not reply_state.can_unit_attack_target(idx, def_idx):
						continue
					var defender: BotSimStateScript.SimUnit = reply_state.units[def_idx]
					if not defender.is_face_down and BotSimStateScript.is_unit_immune_to_damage(defender, attacker, true):
						continue
					var s: float = score_opponent_reply_attack(attacker, defender, atk_dmg)
					if s > best_score:
						best_score = s
						best_action = {"type": "attack", "attacker_name": attacker.node_name, "defender_name": defender.node_name}

			# B. Move -> Attack (especially Emperor lethal or free kills!)
			if reply_state.can_sim_unit_move(attacker) and reply_state.can_sim_unit_attack_flag(attacker) and reply_state.get_effective_attack_damage(attacker) > 0:
				var atk_dmg: int = reply_state.get_effective_attack_damage(attacker)
				var reachable: PackedInt32Array = reply_state.get_reachable_move_slots(idx)
				for dest_slot in reachable:
					if emp_idx >= 0:
						var emp_dist: int = reply_state.compute_grid_distance(dest_slot, reply_state.units[emp_idx].slot_index)
						if emp_dist <= attacker.attack_range:
							var emp_unit: BotSimStateScript.SimUnit = reply_state.units[emp_idx]
							var s_emp: float = (900.0 if atk_dmg >= emp_unit.current_health else (14.0 + float(atk_dmg) * 2.5))
							if s_emp > best_score and not is_slot_taunt_blocked(reply_state, attacker, dest_slot, emp_unit):
								best_score = s_emp
								best_action = {"type": "move", "card_name": attacker.node_name, "slot_name": reply_state.slot_names[dest_slot]}
					for def_idx in range(reply_state.units.size()):
						var defender: BotSimStateScript.SimUnit = reply_state.units[def_idx]
						if not defender.alive or defender.owner_id != target_player_id or defender.is_emperor:
							continue
						if reply_state.compute_grid_distance(dest_slot, defender.slot_index) <= attacker.attack_range:
							if defender.is_face_down or (defender.has_status_bit(BotSimStateScript.STATUS_INVIS) and not attacker.has_status_bit(BotSimStateScript.STATUS_IGNORE_INVIS)):
								continue
							if not is_slot_taunt_blocked(reply_state, attacker, dest_slot, defender):
								var s_mv: float = score_opponent_reply_attack(attacker, defender, atk_dmg) - 1.0
								if s_mv > best_score:
									best_score = s_mv
									best_action = {"type": "move", "card_name": attacker.node_name, "slot_name": reply_state.slot_names[dest_slot]}

		# C. Opponent Emperor Skill (Patricia curse on strongest unit or Veda Katar)
		var opp_p: Dictionary = reply_state.get_player_dict(enemy_player_id)
		var opp_emp_idx: int = reply_state.get_emperor_unit_index(enemy_player_id)
		if not bool(opp_p["emperor_skill_used"]) and opp_emp_idx >= 0 and int(opp_p["current_ap"]) >= 2:
			var opp_emp: BotSimStateScript.SimUnit = reply_state.units[opp_emp_idx]
			if reply_state.can_sim_unit_attack_flag(opp_emp):
				var opp_emp_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(opp_emp.card_key)
				var opp_skill_kind: String = str(opp_emp_profile.get("emperor_skill_kind", "none"))
				if opp_emp.card_key == "Emperor of Lost Paradise" or opp_skill_kind == "curse":
					var best_tgt_idx: int = -1
					var best_tgt_val: float = 4.0
					for idx in range(reply_state.units.size()):
						var cand: BotSimStateScript.SimUnit = reply_state.units[idx]
						if cand.alive and cand.owner_id == target_player_id and not cand.is_face_down:
							if not cand.has_status_bit(BotSimStateScript.STATUS_CURSE_IMMUNE) and not cand.has_status_bit(BotSimStateScript.STATUS_NEG_IMMUNE) and not BotCardTaggerScript.is_curse_benefit_unit(cand.card_key):
								var val: float = 0.0
								if cand.is_emperor:
									# LP also curses an armed Veda Emperor to shut down weapon/buff swings!
									val = float(maxi(0, cand.current_attack)) * 2.8 + (3.0 if cand.artifact_name != "" else 0.0)
								else:
									val = estimate_sim_unit_value(cand, false)
								if val > best_tgt_val:
									best_tgt_val = val
									best_tgt_idx = idx
					if best_tgt_idx >= 0 and 8.0 > best_score:
						best_score = 8.0
						best_action = {"type": "emperor_skill", "target_card_names": [reply_state.units[best_tgt_idx].node_name]}
				elif opp_skill_kind == "summon_slot":
					var opp_empty_slot_idx: int = -1
					for s_idx in range(reply_state.slot_occupant.size()):
						if reply_state.slot_occupant[s_idx] == -1:
							opp_empty_slot_idx = s_idx
							break
					if opp_empty_slot_idx >= 0 and 5.5 > best_score:
						best_score = 5.5
						best_action = {"type": "emperor_skill", "target_card_names": [str(reply_state.slot_names[opp_empty_slot_idx])]}
				elif opp_emp.artifact_name.is_empty() and 6.0 > best_score:
					best_score = 6.0
					best_action = {"type": "emperor_skill", "target_card_names": []}

		if best_action.is_empty():
			break
		if not reply_state.apply_action(best_action, enemy_player_id):
			break
		actions_taken += 1

	if enable_public_hand_reply and reply_state.get_emperor_hp(target_player_id) > 0:
		simulate_public_info_hand_reply(reply_state, enemy_player_id, target_player_id)

	return reply_state.get_emperor_hp(target_player_id) <= 0


func simulate_public_info_hand_reply(
	reply_state: BotSimStateScript,
	enemy_player_id: int,
	target_player_id: int
) -> String:
	## Simulates at most ONE realistic, deterministic, 100% cheat-free opponent hand response
	## using ONLY public information: remaining AP, hand count, Emperor HP/faction, and inferred matchup role.
	var opp_player: Dictionary = reply_state.get_player_dict(enemy_player_id)
	var opp_ap: int = int(opp_player.get("current_ap", 0))
	var opp_hand: int = int(opp_player.get("hand_count", 0))
	if opp_ap < 2 or opp_hand <= 0:
		return "none"

	var opp_emp_idx: int = reply_state.get_emperor_unit_index(enemy_player_id)
	if opp_emp_idx < 0:
		return "none"
	var opp_emp: BotSimStateScript.SimUnit = reply_state.units[opp_emp_idx]
	if not opp_emp.alive or opp_emp.current_health <= 0:
		return "none"

	var opp_emp_id: String = str(opp_player.get("emperor_id", ""))
	var opp_emp_hp: int = opp_emp.current_health
	var inferred_enemy_arch: String = str(active_matchup_profile.get("inferred_enemy_archetype", "balanced"))
	var opp_is_control_or_otk: bool = inferred_enemy_arch in ["control", "meta_control", "fortress", "otk_combo", "fatigue"]

	# Find highest-threat targetable face-up Bot Hero on board (never peeks at hidden/face-down/untargetable units)
	var top_threat_idx: int = -1
	var top_threat_val: float = 0.0
	var top_threat_slot: int = -1
	var target_emp_idx: int = reply_state.get_emperor_unit_index(target_player_id)
	var target_emp_slot: int = reply_state.units[target_emp_idx].slot_index if target_emp_idx >= 0 else -1
	for idx in range(reply_state.units.size()):
		var unit: BotSimStateScript.SimUnit = reply_state.units[idx]
		if not unit.alive or unit.owner_id != target_player_id or unit.is_emperor or unit.is_face_down:
			continue
		if unit.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) or unit.has_status_bit(BotSimStateScript.STATUS_INVIS):
			continue
		var dist_to_opp_emp: int = reply_state.compute_grid_distance(unit.slot_index, opp_emp.slot_index)
		var threat_val: float = estimate_sim_unit_value(unit, false) + (6.0 if dist_to_opp_emp <= 2 else 0.0)
		if threat_val > top_threat_val:
			top_threat_val = threat_val
			top_threat_idx = idx
			top_threat_slot = unit.slot_index

	# Find best open orthogonal lane around opponent Emperor facing our highest threat (or Bot Emperor)
	var best_blocker_slot: int = -1
	var best_blocker_score: float = -999.0
	var anchor_slot: int = top_threat_slot if top_threat_slot >= 0 else target_emp_slot
	for neighbor_slot in reply_state.get_orthogonal_neighbors(opp_emp.slot_index):
		if reply_state.slot_occupant[neighbor_slot] != -1:
			continue
		var lane_score: float = 10.0
		if anchor_slot >= 0:
			lane_score -= float(reply_state.compute_grid_distance(neighbor_slot, anchor_slot)) * 2.5
		if reply_state.is_inner_ring_slot(neighbor_slot):
			lane_score += 1.0
		if lane_score > best_blocker_score:
			best_blocker_score = lane_score
			best_blocker_slot = neighbor_slot

	# 1. Defensive Heal response when opponent Emperor HP <= 12 and AP >= 3
	var can_realistic_heal: bool = opp_emp_hp <= 12 and opp_ap >= 3 and (
		opp_emp_hp <= 9
		or opp_is_control_or_otk
		or opp_emp_id in ["VedaEmperor1", "Emperor of Lost Paradise"]
	)
	if can_realistic_heal:
		var heal_amount: int = 4 if opp_ap >= 5 else 3
		reply_state.heal_unit(opp_emp_idx, heal_amount)
		var ap_cost_heal: int = 4 if opp_ap >= 4 else 3
		opp_player["current_ap"] = maxi(0, opp_ap - ap_cost_heal)
		opp_player["hand_count"] = maxi(0, opp_hand - 1)
		if opp_ap >= 4 and best_blocker_slot >= 0:
			reply_state.spawn_synthetic_unit("__SYNTH_HEAL_BLOCKER__", enemy_player_id, best_blocker_slot, 2, 3, 0, false, int(GameConstantsScript.CardType.HERO), 2, 1, 1)
		return "heal"

	# 2. Single-target removal on highest-threat face-up attacker (respects spells lock, untargetable, shield, Deathrattle)
	if top_threat_idx >= 0 and opp_ap >= 3:
		var top_unit: BotSimStateScript.SimUnit = reply_state.units[top_threat_idx]
		var dist_top: int = reply_state.compute_grid_distance(top_unit.slot_index, opp_emp.slot_index)
		var deserves_removal: bool = top_threat_val >= 11.0 or top_unit.current_attack >= 4 or (dist_top <= 1 and top_unit.current_attack >= 3)
		if deserves_removal:
			if opp_ap >= 5 and (opp_is_control_or_otk or opp_emp_id == "Emperor of Lost Paradise" or top_threat_val >= 14.0) and not BotSimStateScript.is_unit_immune_to_destroy(top_unit):
				opp_player["current_ap"] = maxi(0, opp_ap - 5)
				opp_player["hand_count"] = maxi(0, opp_hand - 1)
				if top_unit.has_status_bit(BotSimStateScript.STATUS_SHIELD):
					top_unit.clear_status_bit(BotSimStateScript.STATUS_SHIELD)
				else:
					reply_state.destroy_unit(top_threat_idx, true, true)
				return "hard_removal"
			elif not reply_state.is_spell_casting_locked() and not BotSimStateScript.is_unit_immune_to_damage(top_unit, null, false):
				opp_player["current_ap"] = maxi(0, opp_ap - 3)
				opp_player["hand_count"] = maxi(0, opp_hand - 1)
				reply_state.apply_damage_to_unit(top_threat_idx, 3, -1, false, true)
				return "damage_removal"

	# 3. Representative blocker in an open Emperor lane scaled by remaining AP
	if best_blocker_slot >= 0:
		var blk_cost: int = 2
		var blk_atk: int = 2
		var blk_hp: int = 3
		if opp_ap >= 5:
			blk_cost = 5
			blk_atk = 3
			blk_hp = 5
		elif opp_ap >= 3:
			blk_cost = 3
			blk_atk = 3
			blk_hp = 4
		opp_player["current_ap"] = maxi(0, opp_ap - blk_cost)
		opp_player["hand_count"] = maxi(0, opp_hand - 1)
		reply_state.spawn_synthetic_unit("__SYNTH_OPP_BLOCKER__", enemy_player_id, best_blocker_slot, blk_atk, blk_hp, 0, false, int(GameConstantsScript.CardType.HERO), blk_cost, 1, 1)
		return "blocker"

	return "none"


func is_slot_taunt_blocked(sim_state: BotSimStateScript, attacker: BotSimStateScript.SimUnit, from_slot: int, defender: BotSimStateScript.SimUnit) -> bool:
	if attacker.has_status_bit(BotSimStateScript.STATUS_IGNORE_TAUNT):
		return false
	if not defender.is_face_down and defender.has_status_bit(BotSimStateScript.STATUS_TAUNT):
		return false
	for other in sim_state.units:
		if other.alive and other.owner_id == defender.owner_id and not other.is_face_down and other.has_status_bit(BotSimStateScript.STATUS_TAUNT):
			if sim_state.compute_grid_distance(from_slot, other.slot_index) <= attacker.attack_range:
				return true
	return false


func score_opponent_reply_attack(attacker: BotSimStateScript.SimUnit, defender: BotSimStateScript.SimUnit, atk_dmg: int) -> float:
	if BotSimStateScript.is_unit_immune_to_damage(defender, attacker, true):
		return -100.0
	var def_shield: bool = (not defender.is_face_down) and defender.has_status_bit(BotSimStateScript.STATUS_SHIELD) and (not attacker.has_status_bit(BotSimStateScript.STATUS_IGNORE_SHIELD))
	if defender.is_emperor:
		if not def_shield and atk_dmg >= defender.current_health:
			return 1000.0
		return 10.0 + float(0 if def_shield else atk_dmg) * 2.5
	var def_val: float = estimate_sim_unit_value(defender, false)
	var atk_val: float = estimate_sim_unit_value(attacker, false)
	var dies: bool = (not def_shield) and atk_dmg >= defender.current_health
	var retal_dmg: int = (defender.base_attack if defender.is_face_down else defender.current_attack)
	if attacker.has_status_bit(BotSimStateScript.STATUS_IGNORE_RETAL) or attacker.artifact_name == "Jade Sphere" or attacker.has_status_bit(BotSimStateScript.STATUS_SHIELD):
		retal_dmg = 0
	var atk_dies: bool = retal_dmg >= attacker.current_health
	if attacker.is_emperor and atk_dies:
		return -500.0
	if dies and not atk_dies:
		return 18.0 + def_val * 1.4 - float(retal_dmg) * 0.8
	if dies and atk_dies:
		return (8.0 + def_val - atk_val) if def_val >= atk_val * 0.85 else -5.0
	return float(atk_dmg) * 1.2 - float(retal_dmg) * 1.0


func compute_hidden_hand_risk_penalty(
	reply_state: BotSimStateScript,
	bot_player_id: int,
	enemy_player_id: int,
	archetype: String,
	_policy: Dictionary,
	faceup_heroes_played: int = 0,
	plan_actions: Array = []
) -> float:
	var risk: float = 0.0
	var enemy_p: Dictionary = reply_state.get_player_dict(enemy_player_id)
	var enemy_ap: int = int(enemy_p["current_ap"])
	var enemy_hand: int = int(enemy_p["hand_count"])
	var enemy_emp_id: String = str(enemy_p["emperor_id"])
	var my_p_risk: Dictionary = reply_state.get_player_dict(bot_player_id)
	var my_hand_left: int = int(my_p_risk["hand_count"])
	var my_emp_idx: int = reply_state.get_emperor_unit_index(bot_player_id)
	var enemy_emp_idx_risk: int = reply_state.get_emperor_unit_index(enemy_player_id)

	var played_faceup_boss_names: Dictionary = {}
	var triggered_satan_curse_this_turn: bool = false
	var used_belief_crystal_this_turn: bool = false
	var played_faceup_hero_this_turn: bool = false
	var set_befana_vulnerable_count: int = 0
	for plan_action in plan_actions:
		var act_type: String = str(plan_action.get("type", ""))
		var played_key: String = str(plan_action.get("card_key", ""))
		if act_type == "play_card":
			if not bool(plan_action.get("is_face_down", false)):
				played_faceup_hero_this_turn = true
				if BotCardTaggerScript.is_non_battlecry_boss(played_key):
					played_faceup_boss_names[str(plan_action.get("card_name", ""))] = played_key
			else:
				var set_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(played_key)
				var set_cost: int = int(set_profile.get("ap_cost", 4))
				if set_cost <= 4:
					set_befana_vulnerable_count += 1
		elif act_type == "cast_spell" and (played_key == "Belief Crystal" or played_key == "BeliefCrystal"):
			used_belief_crystal_this_turn = true
		elif act_type in ["emperor_skill", "cast_spell"]:
			var target_list: Array = plan_action.get("target_card_names", [])
			for target_name in target_list:
				if str(played_faceup_boss_names.get(str(target_name), "")) == "Satan":
					triggered_satan_curse_this_turn = true

	var my_uncursed_fu: int = 0
	var my_uncursed_fu_value: float = 0.0
	var my_fu_heroes: int = 0
	var my_low_cost_fu: int = 0
	var enemy_uncursed_fu: int = 0
	var enemy_fu_heroes: int = 0
	var enemy_has_robe: bool = false
	var enemy_has_alaksmi_or_kubera: bool = false
	var exposed_naked_boss_count: int = 0
	var enemy_fd_heroes: int = 0
	for unit in reply_state.units:
		if not unit.alive:
			continue
		if unit.is_face_down:
			if unit.owner_id == enemy_player_id and not unit.is_emperor and unit.card_type == int(GameConstantsScript.CardType.HERO):
				enemy_fd_heroes += 1
			continue
		if unit.owner_id == bot_player_id and not unit.is_emperor and unit.card_type == int(GameConstantsScript.CardType.HERO):
			my_fu_heroes += 1
			if unit.base_cost <= 4:
				my_low_cost_fu += 1
			if not unit.has_any_debuff():
				my_uncursed_fu += 1
				my_uncursed_fu_value += estimate_sim_unit_value(unit, false)
			if played_faceup_boss_names.has(unit.node_name) and not unit.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) and not unit.has_status_bit(BotSimStateScript.STATUS_INVIS):
				if unit.card_key == "Satan" and triggered_satan_curse_this_turn:
					pass # Got immediate 6/6 Demon payoff this turn!
				else:
					exposed_naked_boss_count += 1
		elif unit.owner_id == enemy_player_id:
			if not unit.is_emperor and unit.card_type == int(GameConstantsScript.CardType.HERO):
				enemy_fu_heroes += 1
				if not unit.has_any_debuff():
					enemy_uncursed_fu += 1
			if unit.is_emperor and unit.artifact_name == "Prickly Robe":
				enemy_has_robe = true
			if unit.card_key in ["Alaksmi", "Kubera"]:
				enemy_has_alaksmi_or_kubera = true

	var spells_locked_on_reply: bool = reply_state.is_spell_casting_locked()

	# 1. LP Blood Offering overextension risk (scaled by exposed unit value, not just flat unit count):
	# - Non-Aggro respects 2+ uncursed face-up heroes vs <= 1 enemy uncursed
	# - Aggro keeps attacking aggressively and only respects 3+ uncursed face-up heroes
	# - Skipped while Dera Buranka locks spell casting!
	if (not spells_locked_on_reply) and enemy_emp_id == "Emperor of Lost Paradise" and enemy_ap >= 7 and enemy_hand >= 2:
		var bo_min_units: int = 3 if is_aggro_archetype(archetype) else 2
		if my_uncursed_fu >= bo_min_units and enemy_uncursed_fu <= 1:
			var value_scale: float = clampf(my_uncursed_fu_value / 20.0, 0.45, 1.35)
			var bo_risk: float = float(my_uncursed_fu - (bo_min_units - 1)) * (7.5 if not is_aggro_archetype(archetype) else 4.0) * value_scale
			risk += bo_risk * float(active_matchup_profile.get("blood_offering_caution_mult", 1.0))

	# 1a. Exposed freshly-dropped non-Battlecry boss (Satan / Lucifer / Shiva) into open enemy hard removal
	var enemy_has_hard_removal_mana: bool = (not spells_locked_on_reply) and enemy_hand >= 2 and (enemy_ap >= 4 if enemy_emp_id == "Emperor of Lost Paradise" else enemy_ap >= 5)
	if exposed_naked_boss_count > 0 and enemy_has_hard_removal_mana:
		risk += float(exposed_naked_boss_count) * (10.5 if enemy_emp_id == "Emperor of Lost Paradise" else 7.5)

	# 1a1. Sappo Feruso boss exposure awareness: penalize leaving high-value bosses isolated/naked on board
	# against LP/Neutral when opponent has 3+ AP and cards in hand, unless threatening lethal or covered.
	var enemy_hp_sappo: int = reply_state.units[enemy_emp_idx_risk].current_health if enemy_emp_idx_risk >= 0 else 20
	if enemy_ap >= 3 and enemy_hand >= 1 and enemy_hp_sappo > 6:
		var exposed_sappo_bosses: int = 0
		for u_sp in reply_state.units:
			if u_sp.alive and u_sp.owner_id == bot_player_id and not u_sp.is_emperor and not u_sp.is_face_down:
				if (u_sp.card_key in SAPPO_EXPOSED_BOSS_KEYS) and not u_sp.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE) and not u_sp.has_status_bit(BotSimStateScript.STATUS_INVIS):
					exposed_sappo_bosses += 1
		if exposed_sappo_bosses > 0:
			var is_lp_opp_sp: bool = enemy_emp_id == "Emperor of Lost Paradise"
			if my_fu_heroes == 1:
				risk += (14.0 if is_lp_opp_sp else 9.5) * float(exposed_sappo_bosses)
			elif my_fu_heroes == 2:
				risk += (4.0 if is_lp_opp_sp else 2.5) * float(exposed_sappo_bosses)

	# 1a1b. R1 Belief Crystal discipline: penalize burning Belief Crystal on Turn 1 merely to park a passive non-Charge unit!
	if (not is_aggro_archetype(archetype)) and used_belief_crystal_this_turn and reply_state.game_round <= 1 and int(my_p_risk["max_ap"]) <= 1:
		var played_r1_charge: bool = false
		for act_r1 in plan_actions:
			if str(act_r1.get("type", "")) == "play_card":
				var r1_prof: Dictionary = BotCardTaggerScript.get_profile_by_id(str(act_r1.get("card_key", "")))
				if (int(r1_prof.get("tags", 0)) & BotCardTaggerScript.TAG_CHARGE) != 0:
					played_r1_charge = true
					break
		if not played_r1_charge:
			risk += 16.0

	# 1a2. Respect opponent's T4+ Befana punish: Setting a <= 4 AP hero face-down right before opponent's >= 4 AP turn,
	# especially after burning Belief Crystal just to Set a Befana-vulnerable hero!
	if set_befana_vulnerable_count > 0 and enemy_ap >= 4 and enemy_hand >= 2:
		var befana_unit_risk: float = 5.5 if enemy_emp_id == "Emperor of Lost Paradise" else (2.5 if enemy_hand >= 3 else 0.0)
		risk += float(set_befana_vulnerable_count) * befana_unit_risk
		if used_belief_crystal_this_turn and not played_faceup_hero_this_turn:
			risk += 12.5

	# 1b. Jarri low-cost (<= 4 AP) face-up cluster risk (non-Aggro only — Aggro must pressure!)
	if (not is_aggro_archetype(archetype)) and my_low_cost_fu >= 3 and enemy_uncursed_fu <= 1 and enemy_ap >= 4 and enemy_hand >= 2:
		risk += float(my_low_cost_fu - 2) * 6.5

	# 1c. Midgame neutral-board multi-unit overcommit risk for non-Aggro archetypes
	var my_hp_risk: int = reply_state.units[my_emp_idx].current_health if my_emp_idx >= 0 else 0
	var enemy_hp_risk: int = reply_state.units[enemy_emp_idx_risk].current_health if enemy_emp_idx_risk >= 0 else 20
	if (not is_aggro_archetype(archetype)) and faceup_heroes_played >= 2:
		if my_hp_risk >= 11 and enemy_hp_risk >= 10 and enemy_ap >= 5 and enemy_hand >= 2 and my_fu_heroes >= enemy_fu_heroes + 1:
			risk += float(faceup_heroes_played - 1) * (8.5 if my_hand_left <= 2 else 5.5)

	# 1d. Control-vs-Control (OUTVALUE) anti-overdump vs patient high-hand opponent (e.g. LP sitting at 7-10 cards holding Blood Offering)
	# Gated on enemy_fd_heroes <= 1 and open deploy ring >= 5 so we NEVER sit passively while the opponent builds a Set-card cage!
	var my_open_deploy_slots: int = 0
	if my_emp_idx >= 0:
		var my_emp_slot_r: int = reply_state.units[my_emp_idx].slot_index
		for slot_idx in range(reply_state.slot_occupant.size()):
			if reply_state.slot_occupant[slot_idx] == -1 and reply_state.compute_grid_distance(my_emp_slot_r, slot_idx) <= 2:
				my_open_deploy_slots += 1
	if (not is_aggro_archetype(archetype)) and enemy_fu_heroes == 0 and enemy_fd_heroes <= 1 and my_open_deploy_slots >= 5 and enemy_hand >= 7 and my_fu_heroes >= 2:
		risk += float(my_fu_heroes - 1) * 6.5
		if my_hand_left <= enemy_hand - 2:
			risk += float(enemy_hand - my_hand_left - 1) * 2.5

	# 1e. Set-card cage defense & hidden flip-ambush threat to our Emperor (discovered in live human matches):
	# Enemy face-down heroes within 1-2 tiles can flip for 1 AP and immediately attack our Emperor for 4-6 burst damage!
	if my_emp_idx >= 0 and enemy_fd_heroes >= 1:
		var my_emp_slot_fd: int = reply_state.units[my_emp_idx].slot_index
		if enemy_fd_heroes >= 2 and my_open_deploy_slots <= 3:
			risk += float(4 - my_open_deploy_slots) * 5.5
		if enemy_ap >= 1:
			var fd_ambush_scale: float = 1.35 if enemy_ap >= 5 else 0.9
			for fd_u in reply_state.units:
				if fd_u.alive and fd_u.is_face_down and fd_u.owner_id == enemy_player_id and not fd_u.is_emperor and fd_u.card_type == int(GameConstantsScript.CardType.HERO):
					var fd_pub_ap: int = get_effective_public_set_cost(fd_u)
					var fd_bucket: String = BotSimStateScript.get_set_card_ap_bucket(fd_pub_ap)
					var bucket_mult: float = 1.0
					if fd_bucket == "low":
						bucket_mult = 0.65
					elif fd_bucket == "mid":
						var turns_sitting: int = maxi(0, reply_state.game_round - fd_u.set_round_placed) if fd_u.set_round_placed > 0 else 0
						bucket_mult = 0.62 if turns_sitting >= 2 else 0.80
					elif fd_bucket == "high":
						bucket_mult = 1.30
					var fd_dist: int = reply_state.compute_grid_distance(my_emp_slot_fd, fd_u.slot_index)
					if fd_dist == 1:
						risk += 5.5 * fd_ambush_scale * bucket_mult
					elif fd_dist == 2 and not is_aggro_archetype(archetype):
						risk += 2.6 * fd_ambush_scale * bucket_mult

	# 2. Veda Prickly Robe + Alaksmi/Kubera OTK danger penalty
	if enemy_emp_id != "Emperor of Lost Paradise" and enemy_ap >= 4 and enemy_hand >= 2 and enemy_has_robe and enemy_has_alaksmi_or_kubera:
		risk += 24.0
	if bool(active_matchup_profile.get("robe_otk_caution", false)) and my_emp_idx >= 0 and reply_state.units[my_emp_idx].current_health <= 14:
		risk += 6.0

	# 3. Low Emperor HP Charge/burn buffer penalty
	if my_emp_idx >= 0:
		var my_hp: int = reply_state.units[my_emp_idx].current_health
		if my_hp <= 6 and enemy_ap >= 4 and enemy_hand >= 2:
			risk += float(7 - my_hp) * 6.5

	# 4. LP Visible Curse Queue awareness: if enemy LP's next curse halts movement/advances (Paralyzed/Slumber/Grounded),
	# penalize relying on a single lone face-up attacker at distance >= 2 with no backup or Set pressure!
	if enemy_emp_id == "Emperor of Lost Paradise" and enemy_ap >= 2:
		var next_lp_curse: int = reply_state.peek_curse_queue(enemy_player_id)
		if next_lp_curse in [BotSimStateScript.STATUS_PARALYZED, BotSimStateScript.STATUS_SLUMBER, BotSimStateScript.STATUS_GROUNDED]:
			var enemy_emp_idx_r: int = reply_state.get_emperor_unit_index(enemy_player_id)
			var enemy_emp_slot_r: int = reply_state.units[enemy_emp_idx_r].slot_index if enemy_emp_idx_r >= 0 else -1
			var active_faceup_threats: int = 0
			var lone_distant_threat: bool = false
			for unit in reply_state.units:
				if unit.alive and unit.owner_id == bot_player_id and not unit.is_face_down and not unit.is_emperor and unit.current_attack >= 2:
					active_faceup_threats += 1
					if enemy_emp_slot_r >= 0 and reply_state.compute_grid_distance(unit.slot_index, enemy_emp_slot_r) >= 2:
						lone_distant_threat = true
			if active_faceup_threats == 1 and lone_distant_threat:
				risk += 3.5

	return risk


func estimate_sim_unit_value(unit: BotSimStateScript.SimUnit, is_enemy_perspective: bool) -> float:
	if not unit.alive or unit.current_health <= 0:
		return 0.0
	if unit.is_face_down:
		if is_enemy_perspective and not unit.observed_known_card_key.is_empty():
			if unit.observed_known_card_key == "Ereshkigal":
				# Remembered face-down Ereshkigal is 1 AP away from doubling enemy Emperor HP — top kill/flip-on-sight priority!
				return 42.0
			if unit.observed_known_card_key in ["Vodnik", "Erzulie Dantor", "Dera Buranka"]:
				# Known face-down repeatable-loop / spell-lock engine: prioritize combat-reveal or removal!
				return 22.0
			var known_fd_eng: float = BotCardTaggerScript.get_threat_bonus(unit.observed_known_card_key)
			if known_fd_eng > 0.0:
				return 5.8 + known_fd_eng * 0.95
		if (not is_enemy_perspective) and BotCardTaggerScript.is_non_battlecry_boss(unit.card_key):
			# Own face-down boss (Satan / Lucifer / Shiva / future high-cost engine bosses) retains strong hidden threat + spell-immunity value!
			return float(unit.base_attack) * 1.35 + float(unit.base_health) * 1.0 + BotCardTaggerScript.get_threat_bonus(unit.card_key) * 0.72
		return 5.8
	# Strip temporary 1-turn attack bonuses so unspent Heart Devourer / Sinhika / Insane Contract NEVER inflate static board value!
	var permanent_atk: int = maxi(0, unit.current_attack - unit.temp_attack_bonus)
	var cannot_atk_sim: bool = unit.has_status_bit(BotSimStateScript.STATUS_CANNOT_ATTACK)
	var atk_weight: float = (1.0 if unit.has_status_bit(BotSimStateScript.STATUS_TAUNT) else 0.65) if cannot_atk_sim else 1.6
	var hp_weight: float = (1.35 if unit.has_status_bit(BotSimStateScript.STATUS_TAUNT) else 1.25) if cannot_atk_sim else 1.15
	var val: float = float(permanent_atk) * atk_weight + float(unit.current_health) * hp_weight
	var eng_bonus: float = BotCardTaggerScript.get_threat_bonus(unit.card_key)
	if eng_bonus > 0.0:
		val += eng_bonus * (1.15 if is_enemy_perspective else 1.0)
	if not unit.has_status_bit(BotSimStateScript.STATUS_SILENCED):
		if unit.card_key == "Etemmu":
			val += 4.0
		elif unit.card_key == "Cherufe":
			val += 3.0
		elif unit.card_key == "Citipati":
			val += 3.5
	if is_enemy_perspective and unit.card_key == "Ereshkigal":
		# Ereshkigal kill-on-sight even after Battlecry resolves so opponent cannot Vodnik/Hallucination-loop her!
		var eresh_loop_mult: float = 1.15 if bool(active_matchup_profile.get("loop_denial_caution", false)) else 1.0
		val += (14.0 + float(unit.current_health) * 1.4) * eresh_loop_mult
	elif is_enemy_perspective and not unit.has_status_bit(BotSimStateScript.STATUS_SILENCED):
		var loop_caution_ev: bool = bool(active_matchup_profile.get("loop_denial_caution", false))
		var loop_mult_ev: float = float(active_matchup_profile.get("loop_denial_mult", 1.0))
		if unit.card_key == "Dera Buranka":
			val += 12.0 * loop_mult_ev
		elif unit.card_key == "Vodnik":
			val += (6.0 * loop_mult_ev) if loop_caution_ev else 3.0
		elif unit.card_key == "Erzulie Dantor":
			val += 8.0 * loop_mult_ev
		if loop_caution_ev and unit.has_any_debuff() and BotCardTaggerScript.is_hallucination_priority_copy_target(unit.card_key):
			# Cursed high-value enemy Hero is a live Hallucination copy target!
			val += 6.5
	if is_enemy_perspective and bool(active_matchup_profile.get("robe_otk_caution", false)) and unit.card_key in ["Alaksmi", "Kubera"]:
		val += 6.5
	if unit.has_status_bit(BotSimStateScript.STATUS_SHIELD):
		val += 3.5
	if unit.has_status_bit(BotSimStateScript.STATUS_TAUNT):
		val += 2.6
	if unit.has_status_bit(BotSimStateScript.STATUS_INVIS):
		val += 2.8
	if unit.attack_range >= 2:
		val += 2.0
	if unit.move_range >= 2:
		val += 1.2
	if unit.attacks_per_turn >= 2:
		val += float(unit.attacks_per_turn - 1) * float(maxi(1, unit.current_attack)) * 1.4
	if unit.artifact_name != "":
		val += float(unit.artifact_attack) * 1.6 + float(unit.artifact_health) * 1.1
		if unit.artifact_bonus_attacks > 0:
			val += float(unit.artifact_bonus_attacks) * float(maxi(1, unit.current_attack)) * 1.8
		if unit.artifact_name == "Vajra":
			val += 3.5
		elif unit.artifact_name == "Jade Sphere":
			val += 3.2
		elif unit.artifact_name == "Kaumodaki":
			val += 4.5
		elif unit.artifact_name == "Prickly Robe":
			val += 5.0
	if unit.has_status_bit(BotSimStateScript.STATUS_PARALYZED) or unit.has_status_bit(BotSimStateScript.STATUS_SLUMBER):
		val *= 0.65
	elif unit.has_status_bit(BotSimStateScript.STATUS_BLIND):
		val *= 0.78
	return val


func evaluate_state_static(
	sim_state: BotSimStateScript,
	bot_player_id: int,
	archetype: String,
	policy: Dictionary
) -> float:
	var enemy_id: int = sim_state.get_enemy_id(bot_player_id)
	var my_emp_idx: int = sim_state.get_emperor_unit_index(bot_player_id)
	var enemy_emp_idx: int = sim_state.get_emperor_unit_index(enemy_id)

	var my_hp: int = sim_state.units[my_emp_idx].current_health if my_emp_idx >= 0 else 0
	var enemy_hp: int = sim_state.units[enemy_emp_idx].current_health if enemy_emp_idx >= 0 else 0
	if enemy_hp <= 0:
		return 100000.0
	if my_hp <= 0:
		return -100000.0

	var is_aggro: bool = is_aggro_archetype(archetype)
	var my_emp_slot: int = sim_state.units[my_emp_idx].slot_index
	var enemy_emp_slot: int = sim_state.units[enemy_emp_idx].slot_index

	# 1. Emperor HP & non-linear danger curve + Turn-Phase Aggro Awareness (T1-T4 vs T5-T10)
	var face_w: float = get_policy_val(policy, "emperor_face_weight", 6.5 if is_aggro else 3.8)
	var hp_mult: float = float(active_matchup_profile.get("emperor_hp_mult", 1.0))
	var face_mult: float = float(active_matchup_profile.get("enemy_face_mult", 1.0))
	var aggro_phase_face_mult: float = 1.0
	var aggro_early_board_mult: float = 1.0
	if is_aggro:
		if sim_state.game_round <= 4:
			# Turn 1-4: keep full face pressure while rewarding clean board presence & lane occupation
			# (premature burn spells are already disciplined separately in BotSimState & World 3).
			aggro_phase_face_mult = 1.0
			aggro_early_board_mult = 1.08
		elif sim_state.game_round <= 10:
			# Turn 5-10: shift strongly toward pushing enemy Emperor into exact lethal range before Control stabilizes!
			aggro_phase_face_mult = 1.35 if enemy_hp <= 10 else 1.22
	var my_hp_score: float = float(my_hp) * (1.4 if is_aggro else 3.1) * hp_mult
	if my_hp <= 10:
		my_hp_score -= float(11 - my_hp) * 2.2
	if my_hp <= 6:
		my_hp_score -= float(7 - my_hp) * 5.0
	if my_hp <= 3:
		my_hp_score -= float(4 - my_hp) * 12.0

	var passive_punish_mult: float = float(active_matchup_profile.get("passive_punish_face_mult", 1.0))
	var enemy_hp_cost: float = float(enemy_hp) * (face_w * 0.9 if is_aggro else 2.2) * face_mult * passive_punish_mult * aggro_phase_face_mult
	var score: float = my_hp_score - enemy_hp_cost
	if enemy_hp <= 10:
		score += float(11 - enemy_hp) * (3.2 if is_aggro else 1.8)
	if is_aggro and sim_state.game_round >= 5 and sim_state.game_round <= 10 and enemy_hp <= 12:
		score += float(13 - enemy_hp) * 1.8

	# Gentle late-game closing pressure so Control converts wins instead of stalling to cap
	if sim_state.game_round >= 14:
		score += float(20 - mini(20, enemy_hp)) * (1.15 if sim_state.game_round >= 18 else 0.75)

	# 2. Board units, positional geometry, and artifacts
	var my_board_atk: int = 0
	var my_fu_heroes: int = 0
	var enemy_fu_heroes: int = 0
	var my_uncursed_fu_heroes: int = 0
	var enemy_indices: Array[int] = []
	for idx in range(sim_state.units.size()):
		if sim_state.units[idx].alive and sim_state.units[idx].owner_id == enemy_id:
			enemy_indices.append(idx)

	for unit in sim_state.units:
		if not unit.alive or unit.current_health <= 0:
			continue
		if unit.is_emperor:
			if unit.has_status_bit(BotSimStateScript.STATUS_SHIELD):
				score += 5.0 if unit.owner_id == bot_player_id else -5.0
			if unit.artifact_name != "":
				var art_val: float = float(unit.artifact_attack) * 2.0 + float(unit.artifact_health) * 1.3
				if unit.artifact_name == "Prickly Robe" and archetype == "otk_combo":
					art_val += get_policy_val(policy, "robe_proactive_equip_bonus", 10.0) * 0.65
				elif unit.artifact_name == "Vajra":
					art_val += 9.5 if is_aggro else 6.0
				elif unit.artifact_name == "Kaumodaki":
					art_val += 7.0 if is_aggro else 5.5
				elif unit.artifact_name == "Jade Sphere":
					art_val += 5.5 if is_aggro else 4.5
				elif unit.artifact_name == "Mystical Bell":
					art_val += 6.5 if is_aggro else 4.0
				score += art_val if unit.owner_id == bot_player_id else -art_val
			if unit.owner_id == bot_player_id:
				var emp_safety_w: float = get_policy_val(policy, "emperor_safety_weight", 2.2)
				var is_veda_emp_ev: bool = unit.card_key != "Emperor of Lost Paradise"
				var has_emp_buff_ev: bool = false
				for h_ev in sim_state.hand_cards:
					if not h_ev.used and h_ev.card_key in ["Heart Devourer", "Sinhika", "Kaumodaki", "Vajra", "Jade Sphere", "Mystical Bell", "Manibhadra"]:
						has_emp_buff_ev = true
						break
				var protect_robe_ev: bool = archetype == "otk_combo" and unit.artifact_name == "Prickly Robe"
				if not is_aggro:
					var adj_threat: float = 0.0
					var fd_emp_threat_atk: float = 3.8 if sim_state.game_round >= 6 else 2.5
					for e_idx in enemy_indices:
						var enemy_u: BotSimStateScript.SimUnit = sim_state.units[e_idx]
						if not enemy_u.alive:
							continue
						if enemy_u.is_face_down:
							var fd_d: int = sim_state.compute_grid_distance(unit.slot_index, enemy_u.slot_index)
							var emp_fd_pub_ap: int = get_effective_public_set_cost(enemy_u)
							var emp_fd_bucket: String = BotSimStateScript.get_set_card_ap_bucket(emp_fd_pub_ap)
							var eff_fd_atk: float = fd_emp_threat_atk
							if emp_fd_bucket == "low":
								eff_fd_atk = 2.0
							elif emp_fd_bucket == "mid":
								var turns_sat_e: int = maxi(0, sim_state.game_round - enemy_u.set_round_placed) if enemy_u.set_round_placed > 0 else 0
								eff_fd_atk = 2.3 if turns_sat_e >= 2 else 2.8
							elif emp_fd_bucket == "high":
								eff_fd_atk = 4.6
							if fd_d <= 1:
								adj_threat += eff_fd_atk * emp_safety_w * 1.4
							elif fd_d == 2:
								adj_threat += eff_fd_atk * emp_safety_w * 0.55
						elif sim_state.compute_grid_distance(unit.slot_index, enemy_u.slot_index) <= enemy_u.attack_range:
							adj_threat += float(maxi(1, enemy_u.current_attack)) * emp_safety_w * 2.0
					score -= adj_threat
					# Healthy Veda Emperors (or decks holding weapon/buffs) still contest midfield instead of letting LP farm free turns!
					if is_veda_emp_ev and not protect_robe_ev and unit.current_health >= 11 and adj_threat <= 3.0 and (unit.current_attack >= 1 or unit.artifact_name != "" or has_emp_buff_ev):
						var dist_emp_v: int = sim_state.compute_grid_distance(unit.slot_index, enemy_emp_slot)
						score += float(5 - mini(dist_emp_v, 5)) * 0.95
				elif unit.current_health >= 9 and (sim_state.get_effective_attack_damage(unit) >= 1 or unit.artifact_name != "" or has_emp_buff_ev):
					var dist_emp: int = sim_state.compute_grid_distance(unit.slot_index, enemy_emp_slot)
					score += float(5 - mini(dist_emp, 5)) * 1.4
				# Inner center control bonus for any healthy Emperor (when not stepping adjacent to an unknown Set card or enemy attacker!)
				if unit.current_health >= 12 and sim_state.is_inner_ring_slot(unit.slot_index):
					var has_adj_enemy_emp: bool = false
					for e_idx_c in enemy_indices:
						var eu_c: BotSimStateScript.SimUnit = sim_state.units[e_idx_c]
						if eu_c.alive and sim_state.compute_grid_distance(unit.slot_index, eu_c.slot_index) <= 1:
							has_adj_enemy_emp = true
							break
					if not has_adj_enemy_emp or is_aggro:
						score += 1.8 * float(active_matchup_profile.get("center_control_mult", 1.0))
			continue

		if unit.owner_id == bot_player_id:
			var my_unit_ev: float = estimate_sim_unit_value(unit, false)
			if is_aggro and aggro_early_board_mult > 1.0 and not unit.is_face_down and unit.current_attack >= 2:
				my_unit_ev *= aggro_early_board_mult
			score += my_unit_ev
			# Turn 1-4 Aggro lane occupation bonus: reward occupying pressure lanes near enemy Emperor!
			if is_aggro and sim_state.game_round <= 4 and not unit.is_face_down and enemy_emp_slot >= 0 and unit.current_attack >= 2:
				var lane_dist_en: int = sim_state.compute_grid_distance(unit.slot_index, enemy_emp_slot)
				if lane_dist_en == 1:
					score += 2.2
				elif lane_dist_en == 2:
					score += 1.0
			if unit.is_face_down and not is_aggro:
				# Patient Set discipline: value spell/curse-proof hidden units in non-aggro archetypes!
				score += maxf(0.5, 2.6 + float(active_matchup_profile.get("set_patience_bonus", 0.0)))
			elif not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
				my_fu_heroes += 1
				if not unit.has_any_debuff():
					my_uncursed_fu_heroes += 1
			if not unit.is_face_down and not unit.has_status_bit(BotSimStateScript.STATUS_PARALYZED) and not unit.has_status_bit(BotSimStateScript.STATUS_SLUMBER):
				my_board_atk += sim_state.get_effective_attack_damage(unit)
			if unit.card_key == "Elel" and sim_state.is_inner_ring_slot(unit.slot_index):
				score += 3.5
			if unit.has_status_bit(BotSimStateScript.STATUS_TAUNT) and sim_state.compute_grid_distance(unit.slot_index, my_emp_slot) == 1:
				score += 2.8
				if sim_state.compute_grid_distance(unit.slot_index, enemy_emp_slot) < sim_state.compute_grid_distance(my_emp_slot, enemy_emp_slot):
					score += 1.5
			if not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
				var is_protected_unit: bool = unit.has_status_bit(BotSimStateScript.STATUS_SHIELD) or unit.has_status_bit(BotSimStateScript.STATUS_INVIS) or unit.has_status_bit(BotSimStateScript.STATUS_TAUNT)
				if BotCardTaggerScript.is_backline_engine(unit.card_key) and unit.current_attack <= 3:
					var danger_bl: float = compute_slot_enemy_damage(sim_state, unit.slot_index, enemy_indices)
					if danger_bl >= unit.current_health:
						score -= 4.5
				elif (not is_aggro) and (not is_protected_unit) and unit.current_health >= 2 and unit.current_health <= 5 and my_hp >= 9:
					var unit_profile_fd: Dictionary = BotCardTaggerScript.get_profile_by_id(unit.card_key)
					var has_dr_fd: bool = (int(unit_profile_fd.get("tags", 0)) & BotCardTaggerScript.TAG_DEATHRATTLE) != 0
					if not has_dr_fd:
						var danger_mid: float = compute_slot_enemy_damage(sim_state, unit.slot_index, enemy_indices)
						if danger_mid >= float(unit.current_health):
							var emp_guard_dist: int = sim_state.compute_grid_distance(unit.slot_index, my_emp_slot) if my_emp_slot >= 0 else 9
							if emp_guard_dist >= 2 or my_hp >= 13:
								score -= 3.8 if unit.current_attack <= 3 else 2.2
			# Invisible units occupying enemy Emperor's deploy ring deny prime defensive placements (Pani/Nintu) without being attackable!
			if not unit.is_face_down and unit.has_status_bit(BotSimStateScript.STATUS_INVIS) and enemy_emp_slot >= 0:
				var invis_dist_en: int = sim_state.compute_grid_distance(unit.slot_index, enemy_emp_slot)
				if invis_dist_en == 1:
					score += 4.5
				elif invis_dist_en == 2:
					score += 2.0
		else:
			if not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
				enemy_fu_heroes += 1
			elif unit.is_face_down and not unit.is_emperor:
				var high_set_eval: Dictionary = evaluate_isolated_high_cost_set_threat(sim_state, unit, bot_player_id)
				if bool(high_set_eval.get("is_threat", false)):
					score -= 24.0 if bool(high_set_eval.get("grounded_blocker_nearby", false)) else 14.0
			score -= estimate_sim_unit_value(unit, true)

	# Placement-slot economy: Defensive Anti-Cage & Offensive Space-Denial / Board Lock!
	var my_deploy_slots: int = sim_state.get_valid_deploy_slots(bot_player_id).size()
	var enemy_deploy_slots: int = sim_state.get_valid_deploy_slots(enemy_id).size()
	var has_unplayed_unit_in_hand: bool = false
	for hc_cage in sim_state.hand_cards:
		if not hc_cage.used and hc_cage.card_type == int(GameConstantsScript.CardType.HERO):
			has_unplayed_unit_in_hand = true
			break
	if my_deploy_slots == 0:
		score -= 65.0 if has_unplayed_unit_in_hand else 34.0
	elif my_deploy_slots == 1:
		score -= 18.0 if has_unplayed_unit_in_hand else 10.0
	elif my_deploy_slots == 2:
		score -= 7.0
	# Penalize trapping our own Emperor on an edge/corner surrounded by 2+ enemies
	if my_emp_slot >= 0 and not sim_state.is_inner_ring_slot(my_emp_slot):
		var adj_enemies_around_my_emp: int = 0
		for n_slot_emp in sim_state.get_orthogonal_neighbors(my_emp_slot):
			var occ_emp: int = sim_state.slot_occupant[n_slot_emp]
			if occ_emp >= 0 and sim_state.units[occ_emp].owner_id == enemy_id:
				adj_enemies_around_my_emp += 1
		if adj_enemies_around_my_emp >= 2:
			score -= float(adj_enemies_around_my_emp) * 5.5

	# Reward squeezing the opponent's legal placement squares (total cage = crushing win condition!)
	if enemy_deploy_slots == 0:
		score += 38.0
	elif enemy_deploy_slots == 1:
		score += 14.0
	elif enemy_deploy_slots == 2:
		score += 6.0
	elif enemy_deploy_slots == 3 and my_fu_heroes >= enemy_fu_heroes:
		score += 2.0

	# Anti-board-flooding discipline (driven by BotDeckProfiler policy weights):
	# - Control/Fortress/OTK avoid overextending generic bodies into clears.
	# - Token Swarm raises board_flood_threshold and lowers board_flood_penalty_scale automatically.
	var flood_thr_eval: int = int(round(get_policy_val(policy, "board_flood_threshold", 3.0)))
	var flood_scale_eval: float = get_policy_val(policy, "board_flood_penalty_scale", 1.0)
	if not is_aggro and sim_state.game_round < 16 and my_fu_heroes > flood_thr_eval and enemy_fu_heroes <= 1:
		score -= float(my_fu_heroes - flood_thr_eval) * 8.0 * flood_scale_eval
	elif is_aggro and my_fu_heroes > maxi(3, flood_thr_eval) and enemy_emp_slot >= 0:
		var open_en_adj: int = 0
		for n_slot in sim_state.get_orthogonal_neighbors(enemy_emp_slot):
			if sim_state.slot_occupant[n_slot] < 0:
				open_en_adj += 1
		if open_en_adj == 0:
			score -= float(my_fu_heroes - maxi(3, flood_thr_eval)) * 4.5 * flood_scale_eval

	# 2-turn clock bonus (factoring hand burn/Charge reach for Aggro T5-T10 closing!)
	var next_turn_ap_ev: int = mini(BotSimStateScript.OVERALL_MAX_AP, int(sim_state.get_player_dict(bot_player_id)["max_ap"]) + 1)
	var hand_reach_ev: int = estimate_hand_burn_and_charge_reach(sim_state, bot_player_id, next_turn_ap_ev) if is_aggro else 0
	var clock_mult_ev: float = 0.80 if (is_aggro and sim_state.game_round >= 5 and sim_state.game_round <= 10) else 0.50
	if (my_board_atk * 2 >= enemy_hp or (is_aggro and (my_board_atk + hand_reach_ev) >= enemy_hp)) and not sim_state.has_living_unit_key(enemy_id, "Indrajit") and not sim_state.has_living_unit_key(enemy_id, "Preta"):
		score += get_policy_val(policy, "two_turn_clock_bonus", 6.0) * clock_mult_ev

	# 3. Hand retention, card advantage, combo assembly, and fatigue awareness
	var my_p: Dictionary = sim_state.get_player_dict(bot_player_id)
	var enemy_p: Dictionary = sim_state.get_player_dict(enemy_id)
	var enemy_hand_ev: int = int(enemy_p["hand_count"])
	var enemy_next_ap_ev: int = mini(BotSimStateScript.OVERALL_MAX_AP, int(enemy_p["max_ap"]) + 1)
	var enemy_emp_id_ev: String = str(enemy_p["emperor_id"])
	var unspent_cards: int = 0
	var live_unspent_cards: int = 0
	var dead_hand_cards: int = 0
	var reserve_eligible_cards: int = 0
	var own_playable_spells_ev: int = 0
	var idle_affordable_disruptors: int = 0
	var crystal_held: bool = false
	var holding_bo_eval: bool = false
	var robe_combo_pkg_ev: bool = has_robe_combo_package(sim_state, bot_player_id, archetype)
	var otk_pieces: Dictionary = {}
	var board_spell_locked: bool = false
	var enemy_has_dera_buranka: bool = false
	var enemy_loop_enablers: int = 0
	var enemy_loop_payoffs: int = 0
	for unit in sim_state.units:
		if unit.alive and unit.current_health > 0 and not unit.is_face_down and not unit.has_status_bit(BotSimStateScript.STATUS_SILENCED):
			if unit.card_key == "Dera Buranka":
				board_spell_locked = true
				if unit.owner_id == enemy_id:
					enemy_has_dera_buranka = true
			if unit.owner_id == enemy_id:
				if unit.card_key in ["Vodnik", "Erzulie Dantor"]:
					enemy_loop_enablers += 1
				if unit.card_key == "Ereshkigal" or BotCardTaggerScript.is_reusable_battlecry_ally(unit.card_key):
					enemy_loop_payoffs += 1
	for hand_card in sim_state.hand_cards:
		if not hand_card.used:
			if hand_card.card_type == int(GameConstantsScript.CardType.SPELL) and hand_card.effective_cost <= int(my_p["max_ap"]) + 1:
				own_playable_spells_ev += 1
	var disruptor_window_open: bool = enemy_hand_ev >= 2 and enemy_next_ap_ev >= 4 and own_playable_spells_ev == 0
	for hand_card in sim_state.hand_cards:
		if not hand_card.used:
			unspent_cards += 1
			var is_dead_card: bool = is_dead_situational_hand_card(sim_state, bot_player_id, hand_card, my_emp_idx, board_spell_locked)
			if is_dead_card:
				dead_hand_cards += 1
			else:
				live_unspent_cards += 1
			var is_proactive_disrupt: bool = BotCardTaggerScript.is_proactive_disruptor(hand_card.card_key)
			if is_proactive_disrupt and disruptor_window_open:
				if hand_card.effective_cost <= int(my_p["current_ap"]):
					idle_affordable_disruptors += 1
			elif not is_dead_card:
				reserve_eligible_cards += 1
			if hand_card.card_key == "Belief Crystal" or hand_card.card_key == "BeliefCrystal":
				crystal_held = true
			if hand_card.card_key == "Blood Offering":
				holding_bo_eval = true
			if robe_combo_pkg_ev and hand_card.card_key in ["Prickly Robe", "Alaksmi", "Kubera", "Daitya"]:
				otk_pieces[hand_card.card_key] = true

	# Enemy Dera Buranka locking our own spells in hand: urgent removal priority!
	if enemy_has_dera_buranka and own_playable_spells_ev > 0:
		score -= 8.0 + float(mini(own_playable_spells_ev, 4)) * 4.5
	# Enemy active repeatable-loop pair on board (e.g. Vodnik/Erzulie + Ereshkigal/reusable Battlecry)
	if enemy_loop_enablers > 0 and enemy_loop_payoffs > 0:
		score -= 9.0

	# Ongoing aura value for active proactive disruptors (Dera Buranka / Agas) on board
	if enemy_hand_ev >= 2 and enemy_next_ap_ev >= 4:
		var disrupt_urg: float = float(active_matchup_profile.get("disruption_urgency_mult", 1.0))
		for unit in sim_state.units:
			if unit.alive and unit.current_health > 0 and not unit.is_face_down and not unit.has_status_bit(BotSimStateScript.STATUS_SILENCED):
				if unit.card_key == "Dera Buranka":
					var lock_val: float = (5.5 + float(mini(enemy_hand_ev, 6)) * 1.2 + (2.5 if enemy_emp_id_ev == "Emperor of Lost Paradise" else 0.0)) * disrupt_urg
					score += lock_val if unit.owner_id == bot_player_id else -lock_val * 0.6
				elif unit.card_key == "Agas":
					var agas_val: float = (3.5 + (2.0 if enemy_emp_id_ev == "Emperor of Lost Paradise" else 0.0)) * disrupt_urg
					score += agas_val if unit.owner_id == bot_player_id else -agas_val * 0.5

	# Reward baiting with Blood Offering instead of cursing the enemy's uncursed heroes!
	if holding_bo_eval:
		var enemy_uncursed_count: int = 0
		for e_idx in enemy_indices:
			var eu: BotSimStateScript.SimUnit = sim_state.units[e_idx]
			if eu.alive and not eu.is_emperor and not eu.is_face_down and eu.card_type == int(GameConstantsScript.CardType.HERO) and not eu.has_any_debuff():
				enemy_uncursed_count += 1
		score += float(enemy_uncursed_count) * 4.5
		if my_uncursed_fu_heroes >= 2:
			score -= float(my_uncursed_fu_heroes - 1) * 4.0

	var card_adv_mult: float = float(active_matchup_profile.get("card_advantage_mult", 1.0))
	var deck_floor_eval: int = int(active_matchup_profile.get("extra_draw_deck_floor", 6))
	var hand_val: float = (1.8 if is_aggro else 2.6) * card_adv_mult
	score += float(live_unspent_cards) * hand_val + float(dead_hand_cards) * hand_val * 0.30
	# Dead-card AP-float discipline: discourage floating high AP while holding dead situational cards (e.g. full-HP Calamity)
	# when Extra Draw or other live cards could have been spent instead.
	var remaining_ap_ev: int = int(my_p["current_ap"])
	if dead_hand_cards > 0 and remaining_ap_ev >= 3 and (int(my_p["deck_count"]) > deck_floor_eval or live_unspent_cards > 0):
		score -= minf(6.0, float(remaining_ap_ev - 2) * 0.95)
	# Gentle non-linear hand reserve bonus so Control/Fortress/OTK avoid emptying hand to 0
	# when they ALREADY have board presence in mid/late-game (never blocks 1-card plays on an empty board
	# and NEVER hoards proactive disruptors like Dera Buranka as the "last card in hand"!).
	if not is_aggro and enemy_hp > 8 and sim_state.game_round >= 6 and my_fu_heroes >= 1:
		if reserve_eligible_cards >= 1:
			score += 2.2 * card_adv_mult
		if reserve_eligible_cards >= 2:
			score += 1.8 * card_adv_mult
	if idle_affordable_disruptors > 0:
		score -= float(idle_affordable_disruptors) * 3.5
	var my_deck: int = int(my_p["deck_count"])
	var enemy_deck: int = int(enemy_p["deck_count"])
	if my_deck > deck_floor_eval:
		score += float(int(my_p["virtual_cards_drawn"])) * 4.8 * card_adv_mult
	elif archetype in ["fortress", "meta_control", "otk_combo"]:
		score += float(my_deck - enemy_deck) * 1.4
		score -= float(int(my_p["virtual_cards_drawn"])) * 2.0

	if crystal_held:
		score += 2.8

	if robe_combo_pkg_ev:
		var my_emp_unit: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
		if my_emp_unit.artifact_name == "Prickly Robe":
			otk_pieces["Prickly Robe"] = true
		for unit in sim_state.units:
			if unit.alive and unit.owner_id == bot_player_id and unit.card_key in ["Alaksmi", "Kubera"]:
				otk_pieces[unit.card_key] = true
		if otk_pieces.size() >= 3:
			score += 11.0
		elif otk_pieces.size() == 2:
			score += 5.5

	# Penalize wasting LP Emperor Skill (2 AP + Curse Queue) on a unit killed or transformed into Frog the same turn!
	for cursed_name in sim_state.cursed_by_skill_this_turn:
		var cursed_alive_idx: int = sim_state.find_living_unit_index_by_name(cursed_name)
		if cursed_alive_idx < 0 or sim_state.units[cursed_alive_idx].card_key == "Frog":
			score -= 26.0

	# Gentle AP-float discipline: Aggro spends aggressively; non-Aggro avoids unnecessary 4+ AP floats
	# when live playable cards or safe unused Extra Draw are available, without ever forcing wasted removal/curses.
	var ap_leak_penalty: float = 0.25 if is_aggro else (0.05 if sim_state.game_round < 6 else 0.03)
	score -= float(remaining_ap_ev) * ap_leak_penalty
	var can_safe_extra_draw: bool = (not bool(my_p.get("extra_draw_used", false))) and int(my_p["deck_count"]) > deck_floor_eval and remaining_ap_ev >= int(my_p.get("extra_draw_cost", 2))
	if not is_aggro and remaining_ap_ev >= 4 and (live_unspent_cards > 0 or can_safe_extra_draw):
		score -= minf(1.2, float(remaining_ap_ev - 3) * 0.18)
	score += sim_state.bonus_value_accum

	return score


func is_dead_situational_hand_card(
	sim_state: BotSimStateScript,
	bot_player_id: int,
	hand_card: BotSimStateScript.SimHandCard,
	my_emp_idx: int,
	board_spell_locked: bool
) -> bool:
	if board_spell_locked and hand_card.card_type == int(GameConstantsScript.CardType.SPELL):
		return true
	if hand_card.card_type == int(GameConstantsScript.CardType.ARTIFACT) and my_emp_idx >= 0:
		var my_emp_art: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
		if hand_card.card_key == my_emp_art.artifact_name and hand_card.card_key in ["Jade Sphere", "Prickly Robe", "Vajra", "Kaumodaki", "Mystical Bell"]:
			if my_emp_art.artifact_turns >= 2 or my_emp_art.artifact_health >= 2:
				return true
	if hand_card.card_key == "Pious Prayer":
		if my_emp_idx < 0:
			return true
		var my_emp_pp: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
		if maxi(0, my_emp_pp.max_health - my_emp_pp.current_health) <= 2:
			return true
	if hand_card.card_key == "Mutating Poison":
		var enemy_id_mp: int = sim_state.get_enemy_id(bot_player_id)
		var has_worthwhile_mp_target: bool = false
		for unit in sim_state.units:
			if unit.alive and unit.owner_id == enemy_id_mp and not unit.is_emperor and not unit.is_face_down and unit.card_type == int(GameConstantsScript.CardType.HERO):
				if not unit.has_status_bit(BotSimStateScript.STATUS_INVIS) and not unit.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE):
					if unit.card_key != "Frog" and (unit.current_attack >= 2 or unit.current_health >= 3 or unit.base_cost >= 3):
						has_worthwhile_mp_target = true
						break
		if not has_worthwhile_mp_target:
			return true
	if hand_card.card_key == "Calamity":
		if my_emp_idx < 0:
			return true
		var my_emp: BotSimStateScript.SimUnit = sim_state.units[my_emp_idx]
		var missing_hp: int = maxi(0, my_emp.max_health - my_emp.current_health)
		if missing_hp <= 1:
			return true
		if missing_hp <= 2:
			var enemy_id: int = sim_state.get_enemy_id(bot_player_id)
			var has_killable_enemy: bool = false
			for unit in sim_state.units:
				if unit.alive and unit.owner_id == enemy_id and not unit.is_emperor and not unit.is_face_down:
					if not unit.has_status_bit(BotSimStateScript.STATUS_INVIS) and not unit.has_status_bit(BotSimStateScript.STATUS_UNTARGETABLE):
						if unit.current_health <= missing_hp and not unit.has_status_bit(BotSimStateScript.STATUS_SHIELD):
							has_killable_enemy = true
							break
			if not has_killable_enemy:
				return true
	return false
