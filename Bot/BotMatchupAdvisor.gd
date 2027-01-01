class_name BotMatchupAdvisor
extends RefCounted

## Lightweight, zero-cheating "Who's the Beatdown?" matchup classifier for ProjectCA BotAI.
## Uses ONLY public game information (our own archetype, opponent's visible Emperor, round/HP/deck counts,
## and enemy cards/artifacts actually revealed on the board so far) to infer:
##   1. MatchupRole: AGGRESSOR (clock), DEFENDER (survive), OUTVALUE (fatigue/card advantage), or BALANCED.
##   2. Opponent threat flags: LP board clears, Prickly Robe OTK, Aggro rush, Fatigue grind, Veda weapons, Trap defenders.
##   3. Resource weight multipliers consumed by BotTurnPlanner and BotAI.

const BotCardTaggerScript := preload("res://Shared/Bot/BotCardTagger.gd")

enum MatchupRole {
	BALANCED = 0,
	AGGRESSOR = 1,
	DEFENDER = 2,
	OUTVALUE = 3,
}

const THREAT_LP_BOARD_CLEAR: int = 1 << 0
const THREAT_ROBE_OTK: int = 1 << 1
const THREAT_AGGRO_RUSH: int = 1 << 2
const THREAT_FATIGUE_GRIND: int = 1 << 3
const THREAT_VEDA_WEAPONS: int = 1 << 4
const THREAT_TRAP_DEFENDERS: int = 1 << 5
const THREAT_TOKEN_SWARM: int = 1 << 6
const THREAT_REPEATABLE_LOOP: int = 1 << 7


static func get_neutral_profile(my_archetype: String = "control") -> Dictionary:
	var is_aggro: bool = my_archetype in ["aggro_meta", "aggro_synergy", "aggro_burst", "tempo", "midrange_tempo", "token_swarm"]
	return {
		"role": MatchupRole.BALANCED,
		"role_name": "BALANCED",
		"inferred_enemy_archetype": "unknown",
		"threat_flags": 0,
		"emperor_hp_mult": 1.0,
		"enemy_face_mult": 1.0,
		"card_advantage_mult": 1.0,
		"center_control_mult": 1.0,
		"removal_efficiency_mult": 1.0,
		"passive_punish_face_mult": 1.0,
		"disruption_urgency_mult": 1.0,
		"late_threat_preservation_bonus": 0.0,
		"extra_draw_deck_floor": 3 if is_aggro else 6,
		"tawiskala_hold_deck_threshold": 0 if is_aggro else 10,
		"set_patience_bonus": 0.0,
		"heal_urgency_mult": 1.0,
		"reply_pre_weight_shift": 0.0,
		"robe_otk_caution": false,
		"blood_offering_caution_mult": 1.0,
		"trap_defender_caution": false,
		"veda_weapon_caution": false,
		"token_swarm_caution": false,
		"loop_denial_caution": false,
		"loop_denial_mult": 1.0,
	}


static func compute_matchup_profile(
	my_archetype: String,
	enemy_emperor_id: String,
	seen_enemy_cards: Dictionary,
	game_round: int,
	my_emperor_hp: int,
	enemy_emperor_hp: int,
	my_deck_count: int,
	enemy_deck_count: int,
	enemy_hand_count: int = 4,
	enemy_upcoming_ap: int = 4
) -> Dictionary:
	var is_my_aggro: bool = my_archetype in ["aggro_meta", "aggro_synergy", "aggro_burst", "tempo", "midrange_tempo", "token_swarm"]
	var is_my_otk: bool = my_archetype in ["otk_combo", "reflect_otk"]
	var is_my_control: bool = my_archetype in ["control", "meta_control", "fortress", "fortress_grind", "curse_control", "value_control"]

	var enemy_emp_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(enemy_emperor_id)
	var enemy_emp_skill: String = str(enemy_emp_profile.get("emperor_skill_kind", "none"))
	var enemy_is_lp: bool = (enemy_emp_skill == "curse") or (enemy_emperor_id == "Emperor of Lost Paradise")
	var enemy_is_veda: bool = (enemy_emp_skill == "equip_artifact") or (enemy_emperor_id == "VedaEmperor1")
	var enemy_is_swarm_emp: bool = (enemy_emp_skill == "summon_slot") or (enemy_emperor_id == "Emperor of Onmyodo")

	var aggro_signals: int = 0
	var non_aesma_aggro_signals: int = 0
	var control_signals: int = 0
	var robe_signals: int = 0
	var weapon_signals: int = 0
	var trap_signals: int = 0
	var swarm_signals: int = 1 if enemy_is_swarm_emp else 0
	var loop_signals: int = 0
	var strong_loop_seen: bool = false
	var has_aoe_clear_seen: bool = false
	var has_deck_shuffle_seen: bool = false

	for raw_key in seen_enemy_cards.keys():
		var card_key: String = str(raw_key)
		var card_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(card_key)
		var card_tags: int = int(card_profile.get("tags", 0))
		if BotCardTaggerScript.is_aggro_signal(card_key):
			aggro_signals += 1
		if BotCardTaggerScript.is_non_aesma_aggro_signal(card_key):
			non_aesma_aggro_signals += 1
		if BotCardTaggerScript.is_control_fatigue_signal(card_key) or card_key in ["Gospel", "Cursed Mirror", "Ereshkigal", "Blood Offering", "Nintu", "Lamastu"]:
			control_signals += 1
			if card_key in ["Gospel", "Cursed Mirror", "Ereshkigal", "Blood Offering"]:
				control_signals += 1 # Strong control confirmation
		if BotCardTaggerScript.is_reflect_otk_signal(card_key):
			robe_signals += 1
		if BotCardTaggerScript.is_emperor_weapon_signal(card_key):
			weapon_signals += 1
		if BotCardTaggerScript.is_trap_defender_signal(card_key):
			trap_signals += 1
		if BotCardTaggerScript.is_token_swarm_signal(card_key):
			swarm_signals += 1
		if card_key in ["Ereshkigal", "Hallucination", "Erzulie Dantor", "Dera Buranka"]:
			loop_signals += 2
			strong_loop_seen = true
		elif card_key == "Vodnik":
			loop_signals += 1
		if (card_tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0:
			has_aoe_clear_seen = true
		if (card_tags & BotCardTaggerScript.TAG_DECK_SHUFFLE) != 0:
			has_deck_shuffle_seen = true

	# Faction Priors (Turns 1-3+) updated live as opponent reveals cards:
	# - LP defaults to Control/Value; non-Aesma Charge/burn flips read to Aggro; Gospel/Cursed Mirror/Ereshkigal confirms Control.
	# - Veda defaults to Aggro/Midrange Tempo; Robe/Daitya flips to OTK; >= 2 control/heal/fortress signals flips to Control.
	# - Onmyodo defaults to Aggro/Swarm; heavy control signals can flip to Control.
	var inferred_enemy_archetype: String = "unknown"
	if enemy_is_lp:
		inferred_enemy_archetype = "control"
		if non_aesma_aggro_signals >= 1 and control_signals == 0:
			inferred_enemy_archetype = "aggro_tempo"
		elif non_aesma_aggro_signals >= 2 and non_aesma_aggro_signals > control_signals:
			inferred_enemy_archetype = "aggro_tempo"
		elif control_signals >= 1:
			inferred_enemy_archetype = "control"
	elif enemy_is_veda:
		inferred_enemy_archetype = "aggro_tempo"
		if robe_signals >= 2 or (seen_enemy_cards.has("Prickly Robe") and seen_enemy_cards.has("Daitya")):
			inferred_enemy_archetype = "otk"
		elif control_signals >= 2 and aggro_signals <= 1 and weapon_signals <= 1:
			inferred_enemy_archetype = "control"
	elif enemy_is_swarm_emp:
		inferred_enemy_archetype = "aggro_swarm"
		if control_signals >= 3 and swarm_signals <= 1 and aggro_signals == 0:
			inferred_enemy_archetype = "control"

	var threat_flags: int = 0
	if enemy_is_lp or has_aoe_clear_seen:
		threat_flags |= THREAT_LP_BOARD_CLEAR
	if robe_signals >= 2 or (seen_enemy_cards.has("Prickly Robe") and seen_enemy_cards.has("Daitya")):
		threat_flags |= THREAT_ROBE_OTK
	if aggro_signals >= 2 or (enemy_is_lp and non_aesma_aggro_signals >= 1 and control_signals == 0) or (game_round <= 5 and my_emperor_hp <= 14 and aggro_signals >= 1):
		threat_flags |= THREAT_AGGRO_RUSH
	if control_signals >= 2 or has_deck_shuffle_seen or (game_round >= 11 and my_emperor_hp >= 15 and enemy_emperor_hp >= 15):
		threat_flags |= THREAT_FATIGUE_GRIND
	if (enemy_is_veda and weapon_signals >= 1) or weapon_signals >= 2:
		threat_flags |= THREAT_VEDA_WEAPONS
	if trap_signals >= 1:
		threat_flags |= THREAT_TRAP_DEFENDERS
	if swarm_signals >= 3:
		threat_flags |= THREAT_TOKEN_SWARM
	if loop_signals >= 2 or (loop_signals >= 1 and control_signals >= 2):
		threat_flags |= THREAT_REPEATABLE_LOOP

	var enemy_looks_aggro: bool = (
		inferred_enemy_archetype in ["aggro_tempo", "aggro_swarm"]
		or ((threat_flags & THREAT_AGGRO_RUSH) != 0 and aggro_signals >= control_signals)
	)
	var enemy_looks_otk: bool = (threat_flags & THREAT_ROBE_OTK) != 0 or inferred_enemy_archetype == "otk"
	var enemy_looks_control: bool = (
		(inferred_enemy_archetype == "control" or (threat_flags & THREAT_FATIGUE_GRIND) != 0 or control_signals >= 2)
		and not enemy_looks_aggro
		and not enemy_looks_otk
	)

	var role: int = MatchupRole.BALANCED
	if is_my_aggro:
		if enemy_looks_aggro and my_emperor_hp <= enemy_emperor_hp - 4:
			role = MatchupRole.DEFENDER
		else:
			role = MatchupRole.AGGRESSOR
	elif is_my_otk:
		if enemy_looks_aggro or my_emperor_hp <= 12:
			role = MatchupRole.DEFENDER
		elif enemy_looks_control:
			role = MatchupRole.OUTVALUE
		else:
			role = MatchupRole.BALANCED
	elif is_my_control:
		if enemy_looks_aggro:
			role = MatchupRole.DEFENDER
		elif enemy_looks_otk:
			# Against Prickly Robe OTK, passive grinding loses to combo assembly — pressure them!
			role = MatchupRole.AGGRESSOR
		elif enemy_looks_control or (game_round >= 9 and my_deck_count <= 16 and enemy_deck_count <= 16 and my_emperor_hp >= 14):
			role = MatchupRole.OUTVALUE
		else:
			role = MatchupRole.BALANCED

	var profile: Dictionary = get_neutral_profile(my_archetype)
	profile["role"] = role
	profile["role_name"] = get_role_name(role)
	profile["inferred_enemy_archetype"] = inferred_enemy_archetype
	profile["threat_flags"] = threat_flags
	profile["robe_otk_caution"] = (threat_flags & THREAT_ROBE_OTK) != 0
	profile["trap_defender_caution"] = (threat_flags & THREAT_TRAP_DEFENDERS) != 0
	profile["veda_weapon_caution"] = (threat_flags & THREAT_VEDA_WEAPONS) != 0
	profile["token_swarm_caution"] = (threat_flags & THREAT_TOKEN_SWARM) != 0
	profile["loop_denial_caution"] = (threat_flags & THREAT_REPEATABLE_LOOP) != 0
	if (threat_flags & THREAT_REPEATABLE_LOOP) != 0:
		profile["loop_denial_mult"] = 1.45 if strong_loop_seen else 1.25

	match role:
		MatchupRole.AGGRESSOR:
			profile["emperor_hp_mult"] = 0.88
			profile["enemy_face_mult"] = 1.22
			profile["card_advantage_mult"] = 0.88
			profile["center_control_mult"] = 0.85 if enemy_looks_control else 1.0
			profile["passive_punish_face_mult"] = 1.22 if enemy_looks_control else 1.0
			profile["extra_draw_deck_floor"] = 3
			profile["tawiskala_hold_deck_threshold"] = 4
			profile["set_patience_bonus"] = -0.5
			profile["heal_urgency_mult"] = 0.78
			profile["reply_pre_weight_shift"] = 0.08
		MatchupRole.DEFENDER:
			profile["emperor_hp_mult"] = 1.35
			profile["enemy_face_mult"] = 0.74
			profile["card_advantage_mult"] = 0.82
			profile["center_control_mult"] = 1.0
			profile["extra_draw_deck_floor"] = 4
			profile["tawiskala_hold_deck_threshold"] = 0
			profile["set_patience_bonus"] = -0.6
			profile["heal_urgency_mult"] = 1.35
			profile["reply_pre_weight_shift"] = -0.06
		MatchupRole.OUTVALUE:
			profile["emperor_hp_mult"] = 0.85
			profile["enemy_face_mult"] = 0.96
			profile["card_advantage_mult"] = 1.40
			profile["center_control_mult"] = 0.35
			profile["removal_efficiency_mult"] = 1.25
			profile["late_threat_preservation_bonus"] = 4.0
			profile["extra_draw_deck_floor"] = 10
			profile["tawiskala_hold_deck_threshold"] = 12
			profile["set_patience_bonus"] = 0.8
			profile["heal_urgency_mult"] = 0.75 if my_emperor_hp >= 13 else 1.05
			profile["reply_pre_weight_shift"] = -0.04
		_:
			profile["extra_draw_deck_floor"] = 3 if is_my_aggro else 6
			profile["tawiskala_hold_deck_threshold"] = 0 if is_my_aggro else 10

	# Factor opponent hand size and upcoming AP into removal & disruption decisions
	if enemy_hand_count >= 2 and enemy_upcoming_ap >= 4:
		profile["disruption_urgency_mult"] = 1.35 if (enemy_hand_count >= 4 or enemy_is_lp) else 1.20
	if role == MatchupRole.OUTVALUE and enemy_hand_count >= 4 and enemy_upcoming_ap >= 5:
		profile["removal_efficiency_mult"] = 1.35

	if (threat_flags & THREAT_LP_BOARD_CLEAR) != 0:
		profile["blood_offering_caution_mult"] = 1.18 if role == MatchupRole.OUTVALUE else 1.05
		if role != MatchupRole.AGGRESSOR:
			profile["set_patience_bonus"] = float(profile["set_patience_bonus"]) + 0.5
	if (threat_flags & THREAT_FATIGUE_GRIND) != 0 and not is_my_aggro:
		profile["extra_draw_deck_floor"] = maxi(int(profile["extra_draw_deck_floor"]), 10)
		profile["tawiskala_hold_deck_threshold"] = maxi(int(profile["tawiskala_hold_deck_threshold"]), 12)
	if (threat_flags & THREAT_ROBE_OTK) != 0:
		profile["emperor_hp_mult"] = maxf(float(profile["emperor_hp_mult"]), 1.15)
		profile["enemy_face_mult"] = maxf(float(profile["enemy_face_mult"]), 1.15)
	if (threat_flags & THREAT_REPEATABLE_LOOP) != 0:
		profile["disruption_urgency_mult"] = maxf(float(profile["disruption_urgency_mult"]), 1.30)

	return profile


static func get_role_name(role: int) -> String:
	match role:
		MatchupRole.AGGRESSOR:
			return "AGGRESSOR"
		MatchupRole.DEFENDER:
			return "DEFENDER"
		MatchupRole.OUTVALUE:
			return "OUTVALUE"
		_:
			return "BALANCED"
