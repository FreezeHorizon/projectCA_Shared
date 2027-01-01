class_name BotPolicyProfiles
extends RefCounted

## Named, human-readable tactical policy weights per archetype.
## All weights are consumed by BotAI and can be tuned via PolicyEvolver without mutating decks.

const PARAM_BOUNDS: Dictionary = {
	# Positioning
	"enemy_strike_zone_penalty": {"min": 0.0, "max": 3.5},
	"safe_pressure_tile_bonus": {"min": 0.0, "max": 10.0},
	"emperor_deploy_forward_weight": {"min": 0.0, "max": 6.0},
	"emperor_safety_weight": {"min": 0.5, "max": 6.0},
	"center_control_weight": {"min": 0.0, "max": 4.0},
	"backline_safety_weight": {"min": 0.5, "max": 5.0},
	"taunt_guard_weight": {"min": 1.0, "max": 12.0},
	"lane_block_weight": {"min": 0.0, "max": 8.0},
	# Tempo & Proactive Pressure
	"proactive_threat_bonus": {"min": 0.0, "max": 12.0},
	"board_flood_threshold": {"min": 2.0, "max": 5.0},
	"board_flood_penalty_scale": {"min": 0.2, "max": 2.0},
	"emperor_face_weight": {"min": 2.0, "max": 10.0},
	"emperor_low_hp_threshold": {"min": 6.0, "max": 18.0},
	"emperor_low_hp_bonus": {"min": 4.0, "max": 24.0},
	"two_turn_clock_bonus": {"min": 0.0, "max": 18.0},
	"unspent_ap_avoidance": {"min": 0.0, "max": 6.0},
	# Combat & Trade Quality
	"clean_kill_bonus": {"min": 4.0, "max": 20.0},
	"mutual_trade_penalty": {"min": 0.0, "max": 10.0},
	"survive_ping_penalty": {"min": 0.0, "max": 10.0},
	"retaliation_cost_weight": {"min": 0.5, "max": 2.5},
	"disrupt_set_card_bonus": {"min": 0.0, "max": 12.0},
	"taunt_removal_before_face_bonus": {"min": 0.0, "max": 35.0},
	# Control & Synergy
	"blood_offering_bait_penalty": {"min": 0.0, "max": 10.0},
	"blood_offering_empty_board_override": {"min": 0.0, "max": 1.0},
	"set_card_patience_threshold": {"min": 2.0, "max": 16.0},
	"removal_hold_threshold": {"min": 2.0, "max": 10.0},
	"emperor_skill_priority": {"min": 2.0, "max": 12.0},
	"extra_draw_priority": {"min": 1.0, "max": 12.0},
	# Combo
	"otk_piece_hold_priority": {"min": 0.0, "max": 24.0},
	"robe_proactive_equip_bonus": {"min": 0.0, "max": 22.0},
	"alaksmi_self_ping_bonus": {"min": 0.0, "max": 16.0},
	# Search Horizon (1.5 = T1->Opp R1, 2.0 = +My T2, 2.5 = +Opp R2, 3.0 = +My T3, ...)
	"lookahead_plies": {"min": 1.0, "max": 5.0},
}

const DEFAULT_PROFILE: Dictionary = {
	# Positioning
	"enemy_strike_zone_penalty": 0.85,
	"safe_pressure_tile_bonus": 2.2,
	"emperor_deploy_forward_weight": 1.2,
	"emperor_safety_weight": 2.2,
	"center_control_weight": 0.9,
	"backline_safety_weight": 2.0,
	"taunt_guard_weight": 5.5,
	"lane_block_weight": 2.5,
	# Tempo & Proactive Pressure
	"proactive_threat_bonus": 4.0,
	"board_flood_threshold": 3.0,
	"board_flood_penalty_scale": 1.0,
	"emperor_face_weight": 3.8,
	"emperor_low_hp_threshold": 8.0,
	"emperor_low_hp_bonus": 12.0,
	"two_turn_clock_bonus": 6.0,
	"unspent_ap_avoidance": 2.0,
	# Combat & Trade Quality
	"clean_kill_bonus": 10.0,
	"mutual_trade_penalty": 2.0,
	"survive_ping_penalty": 3.0,
	"retaliation_cost_weight": 1.15,
	"disrupt_set_card_bonus": 4.5,
	"taunt_removal_before_face_bonus": 20.0,
	# Control & Synergy
	"blood_offering_bait_penalty": 5.5,
	"blood_offering_empty_board_override": 1.0,
	"set_card_patience_threshold": 8.0,
	"removal_hold_threshold": 5.0,
	"emperor_skill_priority": 5.5,
	"extra_draw_priority": 6.5,
	# Combo
	"otk_piece_hold_priority": 10.0,
	"robe_proactive_equip_bonus": 10.0,
	"alaksmi_self_ping_bonus": 6.0,
	# Search Horizon
	"lookahead_plies": 1.5,
}

const ARCHETYPE_PROFILES: Dictionary = {
	"meta_control": {
		"enemy_strike_zone_penalty": 1.15,
		"safe_pressure_tile_bonus": 2.8,
		"emperor_deploy_forward_weight": 1.6,
		"emperor_safety_weight": 2.4,
		"center_control_weight": 1.3,
		"backline_safety_weight": 2.4,
		"taunt_guard_weight": 6.5,
		"lane_block_weight": 3.2,
		"proactive_threat_bonus": 5.5,
		"board_flood_threshold": 2.0,
		"board_flood_penalty_scale": 1.15,
		"emperor_face_weight": 4.2,
		"emperor_low_hp_threshold": 10.0,
		"emperor_low_hp_bonus": 13.0,
		"two_turn_clock_bonus": 8.5,
		"unspent_ap_avoidance": 0.8,
		"clean_kill_bonus": 11.5,
		"mutual_trade_penalty": 2.2,
		"survive_ping_penalty": 3.8,
		"retaliation_cost_weight": 1.25,
		"disrupt_set_card_bonus": 5.5,
		"taunt_removal_before_face_bonus": 20.0,
		"blood_offering_bait_penalty": 5.5,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 9.0,
		"removal_hold_threshold": 5.0,
		"emperor_skill_priority": 6.2,
		"extra_draw_priority": 6.5,
		"otk_piece_hold_priority": 0.0,
		"robe_proactive_equip_bonus": 0.0,
		"alaksmi_self_ping_bonus": 0.0,
	},
	"fortress": {
		"enemy_strike_zone_penalty": 1.2,
		"safe_pressure_tile_bonus": 3.49,
		"emperor_deploy_forward_weight": 1.4,
		"emperor_safety_weight": 2.6,
		"center_control_weight": 1.2,
		"backline_safety_weight": 2.5,
		"taunt_guard_weight": 6.39,
		"lane_block_weight": 3.5,
		"proactive_threat_bonus": 5.2,
		"board_flood_threshold": 2.0,
		"board_flood_penalty_scale": 1.15,
		"emperor_face_weight": 4.0,
		"emperor_low_hp_threshold": 10.0,
		"emperor_low_hp_bonus": 12.5,
		"two_turn_clock_bonus": 8.0,
		"unspent_ap_avoidance": 0.8,
		"clean_kill_bonus": 11.5,
		"mutual_trade_penalty": 2.0,
		"survive_ping_penalty": 3.6,
		"retaliation_cost_weight": 1.15,
		"disrupt_set_card_bonus": 4.5,
		"taunt_removal_before_face_bonus": 17.8,
		"blood_offering_bait_penalty": 0.0,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 8.0,
		"removal_hold_threshold": 5.0,
		"emperor_skill_priority": 8.5,
		"extra_draw_priority": 6.5,
		"otk_piece_hold_priority": 11.0,
		"robe_proactive_equip_bonus": 11.0,
		"alaksmi_self_ping_bonus": 6.0,
	},
	"otk_combo": {
		"enemy_strike_zone_penalty": 1.35,
		"safe_pressure_tile_bonus": 1.8,
		"emperor_deploy_forward_weight": 0.9,
		"emperor_safety_weight": 3.0,
		"center_control_weight": 1.0,
		"backline_safety_weight": 3.0,
		"taunt_guard_weight": 7.5,
		"lane_block_weight": 4.0,
		"proactive_threat_bonus": 3.5,
		"board_flood_threshold": 2.0,
		"board_flood_penalty_scale": 1.15,
		"emperor_face_weight": 3.8,
		"emperor_low_hp_threshold": 10.0,
		"emperor_low_hp_bonus": 12.0,
		"two_turn_clock_bonus": 9.0,
		"unspent_ap_avoidance": 0.5,
		"clean_kill_bonus": 11.0,
		"mutual_trade_penalty": 2.5,
		"survive_ping_penalty": 3.2,
		"retaliation_cost_weight": 1.3,
		"disrupt_set_card_bonus": 4.0,
		"taunt_removal_before_face_bonus": 24.0,
		"blood_offering_bait_penalty": 0.0,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 9.0,
		"removal_hold_threshold": 4.5,
		"emperor_skill_priority": 8.5,
		"extra_draw_priority": 8.5,
		"otk_piece_hold_priority": 14.0,
		"robe_proactive_equip_bonus": 15.0,
		"alaksmi_self_ping_bonus": 8.5,
	},
	"aggro_meta": {
		"enemy_strike_zone_penalty": 0.45,
		"safe_pressure_tile_bonus": 4.2,
		"emperor_deploy_forward_weight": 2.8,
		"emperor_safety_weight": 1.6,
		"center_control_weight": 1.1,
		"backline_safety_weight": 1.5,
		"taunt_guard_weight": 4.0,
		"lane_block_weight": 1.5,
		"proactive_threat_bonus": 6.5,
		"board_flood_threshold": 4.0,
		"board_flood_penalty_scale": 0.35,
		"emperor_face_weight": 6.8,
		"emperor_low_hp_threshold": 14.0,
		"emperor_low_hp_bonus": 15.0,
		"two_turn_clock_bonus": 11.0,
		"unspent_ap_avoidance": 3.8,
		"clean_kill_bonus": 9.0,
		"mutual_trade_penalty": 1.0,
		"survive_ping_penalty": 2.0,
		"retaliation_cost_weight": 0.95,
		"disrupt_set_card_bonus": 5.5,
		"taunt_removal_before_face_bonus": 24.0,
		"blood_offering_bait_penalty": 0.0,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 4.0,
		"removal_hold_threshold": 4.0,
		"emperor_skill_priority": 8.8,
		"extra_draw_priority": 7.0,
		"otk_piece_hold_priority": 0.0,
		"robe_proactive_equip_bonus": 0.0,
		"alaksmi_self_ping_bonus": 0.0,
	},
	"aggro_synergy": {
		"enemy_strike_zone_penalty": 0.55,
		"safe_pressure_tile_bonus": 4.8,
		"emperor_deploy_forward_weight": 3.4,
		"emperor_safety_weight": 1.8,
		"center_control_weight": 1.2,
		"backline_safety_weight": 1.4,
		"taunt_guard_weight": 3.6,
		"lane_block_weight": 1.3,
		"proactive_threat_bonus": 7.4,
		"board_flood_threshold": 4.0,
		"board_flood_penalty_scale": 0.30,
		"emperor_face_weight": 7.4,
		"emperor_low_hp_threshold": 15.0,
		"emperor_low_hp_bonus": 16.5,
		"two_turn_clock_bonus": 13.5,
		"unspent_ap_avoidance": 4.2,
		"clean_kill_bonus": 8.5,
		"mutual_trade_penalty": 0.85,
		"survive_ping_penalty": 0.8,
		"retaliation_cost_weight": 0.85,
		"disrupt_set_card_bonus": 4.5,
		"taunt_removal_before_face_bonus": 26.0,
		"blood_offering_bait_penalty": 0.0,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 3.5,
		"removal_hold_threshold": 3.5,
		"emperor_skill_priority": 9.2,
		"extra_draw_priority": 7.8,
		"otk_piece_hold_priority": 0.0,
		"robe_proactive_equip_bonus": 2.5,
		"alaksmi_self_ping_bonus": 12.0,
	},
	"tempo": {
		"enemy_strike_zone_penalty": 0.55,
		"safe_pressure_tile_bonus": 4.0,
		"emperor_deploy_forward_weight": 2.5,
		"emperor_safety_weight": 1.7,
		"center_control_weight": 1.1,
		"backline_safety_weight": 1.6,
		"taunt_guard_weight": 4.5,
		"lane_block_weight": 1.8,
		"proactive_threat_bonus": 6.2,
		"board_flood_threshold": 4.0,
		"board_flood_penalty_scale": 0.4,
		"emperor_face_weight": 6.5,
		"emperor_low_hp_threshold": 14.0,
		"emperor_low_hp_bonus": 14.0,
		"two_turn_clock_bonus": 10.0,
		"unspent_ap_avoidance": 3.5,
		"clean_kill_bonus": 9.5,
		"mutual_trade_penalty": 1.2,
		"survive_ping_penalty": 2.2,
		"retaliation_cost_weight": 1.0,
		"disrupt_set_card_bonus": 6.0,
		"taunt_removal_before_face_bonus": 22.0,
		"blood_offering_bait_penalty": 0.0,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 4.5,
		"removal_hold_threshold": 4.0,
		"emperor_skill_priority": 6.0,
		"extra_draw_priority": 7.0,
		"otk_piece_hold_priority": 0.0,
		"robe_proactive_equip_bonus": 0.0,
		"alaksmi_self_ping_bonus": 0.0,
	},
	"token_swarm": {
		"enemy_strike_zone_penalty": 0.75,
		"safe_pressure_tile_bonus": 3.2,
		"emperor_deploy_forward_weight": 1.8,
		"emperor_safety_weight": 2.1,
		"center_control_weight": 1.4,
		"backline_safety_weight": 2.4,
		"taunt_guard_weight": 5.5,
		"lane_block_weight": 2.4,
		"proactive_threat_bonus": 6.2,
		"board_flood_threshold": 4.5,
		"board_flood_penalty_scale": 0.35,
		"emperor_face_weight": 5.2,
		"emperor_low_hp_threshold": 12.0,
		"emperor_low_hp_bonus": 14.0,
		"two_turn_clock_bonus": 9.5,
		"unspent_ap_avoidance": 2.8,
		"clean_kill_bonus": 10.5,
		"mutual_trade_penalty": 1.5,
		"survive_ping_penalty": 2.6,
		"retaliation_cost_weight": 1.05,
		"disrupt_set_card_bonus": 5.0,
		"taunt_removal_before_face_bonus": 22.0,
		"blood_offering_bait_penalty": 0.0,
		"blood_offering_empty_board_override": 1.0,
		"set_card_patience_threshold": 5.5,
		"removal_hold_threshold": 4.5,
		"emperor_skill_priority": 9.0,
		"extra_draw_priority": 6.8,
		"otk_piece_hold_priority": 0.0,
		"robe_proactive_equip_bonus": 0.0,
		"alaksmi_self_ping_bonus": 0.0,
	},
}


const EASY_LOOKAHEAD_PLIES: float = 1.5
const NORMAL_LOOKAHEAD_PLIES: float = 2.5
const INTERMEDIATE_LOOKAHEAD_PLIES: float = 3.0
const EXPERT_LOOKAHEAD_PLIES: float = 4.0
const DEFAULT_LOOKAHEAD_PLIES: float = EASY_LOOKAHEAD_PLIES


static func get_default_lookahead_for_difficulty(difficulty_id: int) -> float:
	if difficulty_id >= 3:
		return EXPERT_LOOKAHEAD_PLIES
	if difficulty_id == 2:
		return INTERMEDIATE_LOOKAHEAD_PLIES
	if difficulty_id == 1:
		return NORMAL_LOOKAHEAD_PLIES
	return EASY_LOOKAHEAD_PLIES


static func get_param_bounds() -> Dictionary:
	return PARAM_BOUNDS.duplicate(true)


static func get_profile(archetype: String, overrides: Dictionary = {}) -> Dictionary:
	var profile: Dictionary = DEFAULT_PROFILE.duplicate(true)
	if ARCHETYPE_PROFILES.has(archetype):
		var arch_dict: Dictionary = ARCHETYPE_PROFILES[archetype]
		for param_key in arch_dict.keys():
			profile[param_key] = arch_dict[param_key]
	if not overrides.is_empty():
		var target_overrides: Dictionary = overrides
		if overrides.has(archetype) and overrides[archetype] is Dictionary:
			target_overrides = overrides[archetype]
		for override_key in target_overrides.keys():
			var key_str: String = str(override_key)
			if not profile.has(key_str):
				continue
			var raw_value: float = float(target_overrides[override_key])
			if PARAM_BOUNDS.has(key_str):
				var bounds: Dictionary = PARAM_BOUNDS[key_str]
				raw_value = clampf(raw_value, float(bounds["min"]), float(bounds["max"]))
			profile[key_str] = raw_value
	return profile
