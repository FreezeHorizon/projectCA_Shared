class_name BotDeckProfiler
extends RefCounted

## Data-driven deck archetype, curve, and win-condition profiler built on BotCardTagger.
## Analyzes any DeckData or card-id list across Lost Paradise, Veda, Onmyodo, and future factions
## without hardcoded deck names, producing a compatible BotPolicyProfiles archetype plus win-con flags.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const BotCardTaggerScript := preload("res://Shared/Bot/BotCardTagger.gd")


static func profile_deck_data(deck_data: DeckData) -> Dictionary:
	if deck_data == null:
		return profile_card_ids("", [])
	return profile_card_ids(deck_data.emperor_id, deck_data.card_ids)


static func profile_preset_dict(preset_dict: Dictionary) -> Dictionary:
	var emperor_id: String = str(preset_dict.get("emperor_id", ""))
	var raw_cards: Variant = preset_dict.get("card_ids", [])
	var card_ids: Array = raw_cards if raw_cards is Array else []
	return profile_card_ids(emperor_id, card_ids)


static func profile_card_ids(emperor_id: String, card_ids: Array) -> Dictionary:
	var emperor_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(emperor_id)
	var faction_id: int = int(emperor_profile.get("faction", int(GameConstantsScript.Faction.NEUTRAL)))
	var emperor_skill_kind: String = str(emperor_profile.get("emperor_skill_kind", "none"))
	var emperor_skill_summon_id: String = str(emperor_profile.get("emperor_skill_summon_id", ""))

	var curve_buckets: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0])
	var total_cards: int = 0
	var total_ap_cost: int = 0
	var low_cost_count: int = 0
	var mid_cost_count: int = 0
	var high_cost_count: int = 0

	var hero_count: int = 0
	var spell_count: int = 0
	var ploy_count: int = 0
	var artifact_count: int = 0

	var charge_count: int = 0
	var multi_attack_count: int = 0
	var burn_count: int = 0
	var buff_attack_count: int = 0
	var emperor_buff_count: int = 0
	var hard_removal_count: int = 0
	var aoe_clear_count: int = 0
	var taunt_defender_count: int = 0
	var heal_count: int = 0
	var draw_count: int = 0
	var curse_synergy_count: int = 0
	var self_damage_count: int = 0
	var reflect_otk_count: int = 0
	var reflect_otk_artifact_count: int = 0
	var summon_token_count: int = 0
	var token_buff_count: int = 0
	var deathrattle_count: int = 0
	var timed_ploy_count: int = 0
	var trap_snare_count: int = 0
	var engine_count: int = 0
	var total_burst_damage: int = 0

	for raw_id in card_ids:
		var card_id: String = str(raw_id).strip_edges()
		if card_id.is_empty():
			continue
		var card_profile: Dictionary = BotCardTaggerScript.get_profile_by_id(card_id)
		var card_type: int = int(card_profile.get("card_type", int(GameConstantsScript.CardType.HERO)))
		if card_type == int(GameConstantsScript.CardType.EMPEROR):
			continue

		total_cards += 1
		var ap_cost: int = maxi(0, int(card_profile.get("ap_cost", 0)))
		total_ap_cost += ap_cost
		curve_buckets[mini(ap_cost, 5)] += 1
		if ap_cost <= 2:
			low_cost_count += 1
		elif ap_cost <= 4:
			mid_cost_count += 1
		else:
			high_cost_count += 1

		match card_type:
			int(GameConstantsScript.CardType.HERO):
				hero_count += 1
			int(GameConstantsScript.CardType.SPELL):
				spell_count += 1
			int(GameConstantsScript.CardType.PLOY):
				ploy_count += 1
			int(GameConstantsScript.CardType.ARTIFACT):
				artifact_count += 1

		var tags: int = int(card_profile.get("tags", 0))
		if (tags & BotCardTaggerScript.TAG_CHARGE) != 0:
			charge_count += 1
		if (tags & BotCardTaggerScript.TAG_MULTI_ATTACK) != 0:
			multi_attack_count += 1
		if (tags & BotCardTaggerScript.TAG_FACE_BURN) != 0:
			burn_count += 1
		if (tags & BotCardTaggerScript.TAG_BUFF_ATTACK) != 0:
			buff_attack_count += 1
		if (tags & BotCardTaggerScript.TAG_EMPEROR_BUFF) != 0:
			emperor_buff_count += 1
		if (tags & BotCardTaggerScript.TAG_HARD_REMOVAL) != 0:
			hard_removal_count += 1
		if (tags & BotCardTaggerScript.TAG_AOE_CLEAR) != 0:
			aoe_clear_count += 1
		if (tags & (BotCardTaggerScript.TAG_TAUNT | BotCardTaggerScript.TAG_DEFENDER)) != 0:
			taunt_defender_count += 1
		if (tags & BotCardTaggerScript.TAG_HEAL) != 0:
			heal_count += 1
		if (tags & BotCardTaggerScript.TAG_DRAW) != 0:
			draw_count += 1
		if (tags & BotCardTaggerScript.TAG_CURSE_SYNERGY) != 0:
			curse_synergy_count += 1
		if (tags & BotCardTaggerScript.TAG_SELF_DAMAGE) != 0:
			self_damage_count += 1
		if (tags & BotCardTaggerScript.TAG_REFLECT_OTK) != 0:
			reflect_otk_count += 1
			if card_type == int(GameConstantsScript.CardType.ARTIFACT):
				reflect_otk_artifact_count += 1
		if (tags & BotCardTaggerScript.TAG_SUMMON_TOKEN) != 0:
			summon_token_count += 1
		if (tags & BotCardTaggerScript.TAG_TOKEN_BUFF) != 0:
			token_buff_count += 1
		if (tags & BotCardTaggerScript.TAG_DEATHRATTLE) != 0:
			deathrattle_count += 1
		if (tags & BotCardTaggerScript.TAG_TIMED_PLOY) != 0:
			timed_ploy_count += 1
		if (tags & BotCardTaggerScript.TAG_TRAP_OR_SNARE) != 0:
			trap_snare_count += 1
		if (tags & BotCardTaggerScript.TAG_ENGINE) != 0:
			engine_count += 1

		total_burst_damage += int(card_profile.get("burst_damage", 0))

	var avg_ap_cost: float = float(total_ap_cost) / float(maxi(1, total_cards))
	var low_cost_ratio: float = float(low_cost_count) / float(maxi(1, total_cards))
	var high_cost_ratio: float = float(high_cost_count) / float(maxi(1, total_cards))

	var has_charge_burst_package: bool = charge_count >= 3 or (charge_count >= 2 and (burn_count + buff_attack_count) >= 4)
	var has_buff_stacking_package: bool = buff_attack_count >= 5 or (emperor_buff_count >= 3 and buff_attack_count >= 4)
	var has_token_synergy: bool = (
		(emperor_skill_kind == "summon_slot" and (summon_token_count >= 2 or token_buff_count >= 1 or deathrattle_count >= 3))
		or summon_token_count >= 5
		or (summon_token_count >= 3 and token_buff_count >= 1)
	)

	# Score candidate win conditions cleanly from extracted tag densities
	var aggro_score: float = (
		low_cost_ratio * 14.0
		+ float(charge_count) * 2.2
		+ float(burn_count) * 1.1
		+ float(buff_attack_count) * 0.85
		+ float(emperor_buff_count) * 0.7
		- float(high_cost_count) * 1.1
		- float(aoe_clear_count) * 0.8
	)
	var control_score: float = (
		float(hard_removal_count) * 1.8
		+ float(aoe_clear_count) * 2.2
		+ float(heal_count) * 1.4
		+ float(taunt_defender_count) * 0.9
		+ float(draw_count) * 0.8
		+ float(high_cost_count) * 0.9
		+ float(curse_synergy_count) * 0.6
	)
	var otk_score: float = (
		float(reflect_otk_count) * 3.8
		+ (3.0 if reflect_otk_count >= 2 and self_damage_count >= 2 else 0.0)
		+ (2.0 if reflect_otk_count >= 2 and draw_count >= 3 else 0.0)
	)
	var swarm_score: float = (
		float(summon_token_count) * 2.0
		+ float(token_buff_count) * 3.2
		+ float(deathrattle_count) * 0.9
		+ float(timed_ploy_count) * 1.4
		+ (4.5 if emperor_skill_kind == "summon_slot" else 0.0)
	)

	var win_condition: String = "value_control"
	var inferred_archetype: String = "control"

	if otk_score >= 9.0 and reflect_otk_count >= 2 and (reflect_otk_artifact_count >= 1 or reflect_otk_count >= 4):
		win_condition = "reflect_otk"
		inferred_archetype = "otk_combo"
	elif swarm_score >= 12.0 and has_token_synergy:
		win_condition = "token_swarm"
		inferred_archetype = "token_swarm"
	elif aggro_score >= 14.5 and (avg_ap_cost <= 2.65 or (has_charge_burst_package and avg_ap_cost <= 3.25)) and aggro_score > control_score + 2.5:
		win_condition = "aggro_burst"
		if emperor_buff_count >= 3 or self_damage_count >= 3:
			inferred_archetype = "aggro_synergy"
		elif has_charge_burst_package or total_burst_damage >= 24:
			inferred_archetype = "aggro_meta"
		else:
			inferred_archetype = "tempo"
	elif aggro_score >= 11.0 and avg_ap_cost <= 3.15 and aggro_score >= control_score:
		win_condition = "midrange_tempo"
		inferred_archetype = "tempo"
	elif taunt_defender_count >= 7 and (heal_count >= 3 or artifact_count >= 3) and emperor_skill_kind == "equip_artifact":
		win_condition = "fortress_grind"
		inferred_archetype = "fortress"
	elif curse_synergy_count >= 6 and (emperor_skill_kind == "curse" or faction_id == int(GameConstantsScript.Faction.LP)):
		win_condition = "curse_control"
		inferred_archetype = "meta_control" if (hard_removal_count + aoe_clear_count) >= 4 else "control"
	elif control_score >= 12.0:
		win_condition = "value_control"
		inferred_archetype = "meta_control" if (hard_removal_count + aoe_clear_count) >= 5 else "control"
	else:
		win_condition = "midrange_tempo"
		inferred_archetype = "tempo"

	var policy_nudges: Dictionary = build_policy_nudges(
		inferred_archetype,
		win_condition,
		emperor_skill_kind,
		has_charge_burst_package,
		has_buff_stacking_package,
		has_token_synergy
	)

	return {
		"emperor_id": emperor_id,
		"faction": faction_id,
		"emperor_skill_kind": emperor_skill_kind,
		"emperor_skill_summon_id": emperor_skill_summon_id,
		"archetype": inferred_archetype,
		"win_condition": win_condition,
		"card_count": total_cards,
		"avg_ap_cost": snappedf(avg_ap_cost, 0.01),
		"low_cost_count": low_cost_count,
		"mid_cost_count": mid_cost_count,
		"high_cost_count": high_cost_count,
		"low_cost_ratio": snappedf(low_cost_ratio, 0.01),
		"high_cost_ratio": snappedf(high_cost_ratio, 0.01),
		"curve_buckets": curve_buckets,
		"type_counts": {
			"hero": hero_count,
			"spell": spell_count,
			"ploy": ploy_count,
			"artifact": artifact_count,
		},
		"synergy_counts": {
			"charge": charge_count,
			"multi_attack": multi_attack_count,
			"burn": burn_count,
			"buff_attack": buff_attack_count,
			"emperor_buff": emperor_buff_count,
			"hard_removal": hard_removal_count,
			"aoe_clear": aoe_clear_count,
			"taunt_defender": taunt_defender_count,
			"heal": heal_count,
			"draw": draw_count,
			"curse_synergy": curse_synergy_count,
			"self_damage": self_damage_count,
			"reflect_otk": reflect_otk_count,
			"summon_token": summon_token_count,
			"token_buff": token_buff_count,
			"deathrattle": deathrattle_count,
			"timed_ploy": timed_ploy_count,
			"trap_snare": trap_snare_count,
			"engine": engine_count,
		},
		"total_burst_damage": total_burst_damage,
		"flags": {
			"is_aggro": inferred_archetype in ["aggro_meta", "aggro_synergy", "tempo"],
			"is_control": inferred_archetype in ["control", "meta_control", "fortress"],
			"is_otk": inferred_archetype == "otk_combo",
			"is_swarm": win_condition == "token_swarm",
			"has_charge_burst_package": has_charge_burst_package,
			"has_buff_stacking_package": has_buff_stacking_package,
			"has_token_synergy": has_token_synergy,
		},
		"scores": {
			"aggro": snappedf(aggro_score, 0.01),
			"control": snappedf(control_score, 0.01),
			"otk": snappedf(otk_score, 0.01),
			"swarm": snappedf(swarm_score, 0.01),
		},
		"policy_nudges": policy_nudges,
	}


static func build_policy_nudges(
	archetype: String,
	win_condition: String,
	emperor_skill_kind: String,
	has_charge_burst_package: bool,
	has_buff_stacking_package: bool,
	has_token_synergy: bool
) -> Dictionary:
	var nudges: Dictionary = {}
	match win_condition:
		"token_swarm":
			nudges["board_flood_threshold"] = 4.5
			nudges["board_flood_penalty_scale"] = 0.35
			nudges["emperor_skill_priority"] = 9.0
			nudges["proactive_threat_bonus"] = 6.2
			nudges["emperor_face_weight"] = 5.2
		"reflect_otk":
			nudges["otk_piece_hold_priority"] = 14.0
			nudges["robe_proactive_equip_bonus"] = 15.0
			nudges["alaksmi_self_ping_bonus"] = 8.5
			nudges["emperor_safety_weight"] = 3.0
			nudges["extra_draw_priority"] = 8.5
		"aggro_burst":
			nudges["emperor_face_weight"] = 6.8
			nudges["two_turn_clock_bonus"] = 11.5
			nudges["unspent_ap_avoidance"] = 3.8
			nudges["proactive_threat_bonus"] = 6.5
			nudges["enemy_strike_zone_penalty"] = 0.5
		"fortress_grind":
			nudges["taunt_guard_weight"] = 6.8
			nudges["emperor_safety_weight"] = 2.7
			nudges["emperor_skill_priority"] = 8.5
			nudges["lane_block_weight"] = 3.5
		"curse_control", "value_control":
			nudges["removal_hold_threshold"] = 5.2
			nudges["set_card_patience_threshold"] = 8.5
			nudges["clean_kill_bonus"] = 11.5
			nudges["backline_safety_weight"] = 2.5
		"midrange_tempo":
			nudges["proactive_threat_bonus"] = 6.0
			nudges["emperor_face_weight"] = 6.2
			nudges["two_turn_clock_bonus"] = 10.0
	if has_token_synergy:
		nudges["board_flood_threshold"] = maxf(float(nudges.get("board_flood_threshold", 3.0)), 4.0)
		nudges["board_flood_penalty_scale"] = minf(float(nudges.get("board_flood_penalty_scale", 1.0)), 0.65)
		nudges["emperor_skill_priority"] = maxf(float(nudges.get("emperor_skill_priority", 5.5)), 8.5)
	if emperor_skill_kind == "summon_slot":
		nudges["emperor_skill_priority"] = maxf(float(nudges.get("emperor_skill_priority", 0.0)), 8.5)
	if has_charge_burst_package or has_buff_stacking_package:
		nudges["emperor_face_weight"] = maxf(float(nudges.get("emperor_face_weight", 3.8)), 6.2 if archetype in ["aggro_meta", "aggro_synergy", "tempo"] else 4.8)
		nudges["two_turn_clock_bonus"] = maxf(float(nudges.get("two_turn_clock_bonus", 6.0)), 10.5 if archetype in ["aggro_meta", "aggro_synergy", "tempo"] else 8.5)
	return nudges
