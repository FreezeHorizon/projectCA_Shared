class_name CardScriptBlockBuilder
extends RefCounted

## Pure-data Visual Block <-> Card Script generator for the Live Card Editor.
## Keeps block-to-script generation deterministic and 100% unit-testable headlessly.

const TRIGGERS: Array[String] = [
	"on_enter",
	"on_face_up_entry",
	"on_active_flip",
	"on_passive_flip",
	"on_drawn",
	"on_return_to_hand",
	"on_banished",
	"on_flip_up",
	"on_death",
	"on_attack",
	"on_kill",
	"on_ally_excess_damage",
	"on_damaged",
	"on_before_damaged",
	"on_attacked",
	"on_retaliate",
	"on_slot_occupied",
	"continuous",
	"on_activate",
	"on_player_skill",
	"on_turn_start",
	"on_turn_end",
	"on_equip",
	"on_status_applied",
	"on_status_lost",
	"on_move",
]

const TARGET_MODES: Array[String] = [
	"select_one",
	"select_n",
	"random_one",
	"random_n",
	"all",
	"around",
	"random_around",
	"within",
	"highest_cost",
	"behind_selected",
	"adjacent",
	"self",
	"allied_emperor",
	"enemy_emperor",
	"select_empty_slot",
]

const SIDES: Array[String] = ["ANY", "ALLY", "ENEMY"]
const TYPES: Array[String] = ["HERO", "EMPEROR", "PLOY", "UNIT"]
const STATES: Array[String] = ["FACE_UP", "FACE_DOWN", "EITHER", "INJURED", "HAS_CURSE", "NO_CURSE", "HAS_DEBUFF", "NO_DEBUFF", "HAS_STATUS", "NO_STATUS"]
const DELAYED_MODES: Array[String] = ["NONE", "on_next_turn_start", "on_next_turn_end", "on_this_turn_end"]

const CONDITION_PRESETS: Array[Dictionary] = [
	{"id": "emperor_hp_le", "label": "Allied Emperor HP <=", "has_value": true, "default_value": 10},
	{"id": "emperor_injured", "label": "Allied Emperor is Injured", "has_value": false, "default_value": 0},
	{"id": "target_injured", "label": "Target is Injured", "has_value": false, "default_value": 0},
	{"id": "target_died", "label": "Target Died", "has_value": false, "default_value": 0},
	{"id": "target_has_curse", "label": "Target has Curse", "has_value": false, "default_value": 0},
	{"id": "target_no_curse", "label": "Target has NO Curse", "has_value": false, "default_value": 0},
	{"id": "target_has_status", "label": "Target has Negative Status (Debuff)", "has_value": false, "default_value": 0},
	{"id": "target_no_status", "label": "Target has NO Negative Status (Debuff)", "has_value": false, "default_value": 0},
	{"id": "target_has_specific_status", "label": "Target has Status", "has_value": false, "has_status_picker": true, "default_value": 0, "default_status": "PARALYZED"},
	{"id": "target_no_specific_status", "label": "Target does NOT have Status", "has_value": false, "has_status_picker": true, "default_value": 0, "default_status": "PARALYZED"},
	{"id": "target_atk_le", "label": "Target ATK <=", "has_value": true, "default_value": 2},
	{"id": "target_atk_gt", "label": "Target ATK >", "has_value": true, "default_value": 2},
	{"id": "target_is_enemy", "label": "Target is Enemy", "has_value": false, "default_value": 0},
	{"id": "event_status_eq", "label": "Event Status is", "has_value": false, "has_status_picker": true, "default_value": 0, "default_status": "SACRED_SHIELD"},
	{"id": "self_injured", "label": "Self is Injured", "has_value": false, "default_value": 0},
	{"id": "attacker_atk_lt_self", "label": "Attacker ATK < Self ATK", "has_value": false, "default_value": 0},
	{"id": "is_retaliation", "label": "Damage is Retaliation", "has_value": false, "default_value": 0},
	{"id": "not_retaliation", "label": "Damage is NOT Retaliation", "has_value": false, "default_value": 0},
	{"id": "is_combat_damage", "label": "Damage is Combat Damage", "has_value": false, "default_value": 0},
	{"id": "attacker_is_hero", "label": "Attacker is a Hero", "has_value": false, "default_value": 0},
	{"id": "is_ally_turn", "label": "During Your Turn", "has_value": false, "default_value": 0},
	{"id": "is_enemy_turn", "label": "During Enemy Turn", "has_value": false, "default_value": 0},
	{"id": "ally_injured_exists", "label": "Any Injured Ally Exists", "has_value": false, "default_value": 0},
	{"id": "ally_card_id_exists", "label": "Allied Card Exists (ID)", "has_value": false, "has_card_id": true, "default_value": 0, "default_card_id": "Demon"},
	{"id": "enemy_card_id_exists", "label": "Enemy Card Exists (ID)", "has_value": false, "has_card_id": true, "default_value": 0, "default_card_id": "Demon"},
	{"id": "target_card_id_eq", "label": "Target Card ID ==", "has_value": false, "has_card_id": true, "default_value": 0, "default_card_id": "Demon"},
	{"id": "target_exists", "label": "Target Exists", "has_value": false, "default_value": 0},
	{"id": "target_hp_eq", "label": "Target HP ==", "has_value": true, "default_value": 1},
	{"id": "target_is_hero", "label": "Target is a Hero", "has_value": false, "default_value": 0},
	{"id": "selected_is_hero", "label": "Attacked Unit is a Hero", "has_value": false, "default_value": 0},
	{"id": "selected_is_emperor", "label": "Attacked Unit is an Emperor", "has_value": false, "default_value": 0},
	{"id": "trigger_unit_is_hero", "label": "Trigger Unit is a Hero", "has_value": false, "default_value": 0},
	{"id": "target_cost_le_self", "label": "Target AP Cost <= Self AP Cost", "has_value": false, "default_value": 0},
	{"id": "ally_hero_count_ge", "label": "Allied Face-Up Heroes >=", "has_value": true, "default_value": 3},
	{"id": "ally_other_hero_count_ge", "label": "Other Allied Face-Up Heroes >=", "has_value": true, "default_value": 3},
	{"id": "removed_count_gt_0", "label": "Removed Count > 0", "has_value": false, "default_value": 0},
	{"id": "var_gt_0", "label": "Variable > 0", "has_value": false, "default_value": 0},
	{"id": "var_exists", "label": "Variable Exists", "has_value": false, "default_value": 0},
]

const ACTION_TYPES: Array[String] = [
	"damage",
	"heal",
	"buff",
	"apply_status",
	"apply_lp_curse",
	"advance_curse_queue",
	"remove_status",
	"remove_all_statuses",
	"remove_all_curses",
	"convert_debuffs",
	"destroy",
	"swap_stats",
	"swap_teams",
	"extend_artifact",
	"remove_deathrattle",
	"set_hp",
	"move_random_step",
	"cost_aura",
	"reduce_random_hand_cost",
	"summon",
	"summon_from_deck",
	"transform",
	"teleport_random",
	"split_damage",
	"force_attack",
	"refresh_actions",
	"equip_artifact",
	"unequip_artifact",
	"clamp_hp",
	"redirect_damage",
	"negate_damage",
	"set_range",
	"draw",
	"reduce_next_spell_cost",
	"gain_ap",
	"add_to_hand",
	"add_to_deck",
	"set_face_down",
	"flip_up",
	"peek",
	"banish",
	"return_to_hand",
	"discard",
	"grant_deathrattle",
	"copy_deathrattle",
	"buff_card_permanent",
	"duplicate",
	"destroy_and_move",
	"summon_random_hero",
	"set_hero_lock",
	"spell_lock",
]

const WHERE_PRESETS: Array[Dictionary] = [
	{"id": "", "label": "None", "has_value": false, "default_value": 0},
	{"id": "ap_cost_le", "label": "AP Cost <=", "has_value": true, "default_value": 3},
	{"id": "has_taunt", "label": "Has Taunt", "has_value": false, "default_value": 0},
	{"id": "has_artifact", "label": "Has Artifact", "has_value": false, "default_value": 0},
	{"id": "has_deathrattle", "label": "Has Deathrattle", "has_value": false, "default_value": 0},
	{"id": "atk_le_emperor", "label": "ATK <= Ally Emp ATK", "has_value": false, "default_value": 0},
	{"id": "atk_le", "label": "ATK <=", "has_value": true, "default_value": 2},
	{"id": "atk_eq", "label": "ATK ==", "has_value": true, "default_value": 1},
	{"id": "atk_ge", "label": "ATK >=", "has_value": true, "default_value": 6},
	{"id": "distance_le", "label": "Distance <=", "has_value": true, "default_value": 2},
]

const DYNAMIC_VALUE_PRESETS: Array[Dictionary] = [
	{"id": "", "label": "Fixed"},
	# Self stats
	{"id": "self.hp", "label": "Self HP"},
	{"id": "self.max_hp", "label": "Self Max HP"},
	{"id": "self.missing_hp", "label": "Self Missing HP"},
	{"id": "self.atk", "label": "Self ATK"},
	{"id": "self.base_atk", "label": "Self Base ATK"},
	{"id": "self.ap_cost", "label": "Self AP Cost"},
	{"id": "self.move_range", "label": "Self Move Range"},
	{"id": "self.attack_range", "label": "Self Attack Range"},
	# Target & attacker stats
	{"id": "target.hp", "label": "Target HP"},
	{"id": "target.max_hp", "label": "Target Max HP"},
	{"id": "target.missing_hp", "label": "Target Missing HP"},
	{"id": "target.atk", "label": "Target ATK"},
	{"id": "target.base_atk", "label": "Target Base ATK"},
	{"id": "target.ap_cost", "label": "Target AP Cost"},
	{"id": "target.move_range", "label": "Target Move Range"},
	{"id": "target.attack_range", "label": "Target Attack Range"},
	{"id": "attacker.atk", "label": "Attacker ATK"},
	{"id": "attacker.hp", "label": "Attacker HP"},
	# Emperor stats
	{"id": "allied_emperor.hp", "label": "Ally Emp HP"},
	{"id": "allied_emperor.atk", "label": "Ally Emp ATK"},
	{"id": "allied_emperor.missing_hp", "label": "Ally Emp Missing HP"},
	{"id": "enemy_emperor.hp", "label": "Enemy Emp HP"},
	{"id": "enemy_emperor.atk", "label": "Enemy Emp ATK"},
	{"id": "enemy_emperor.missing_hp", "label": "Enemy Emp Missing HP"},
	# Event values
	{"id": "damage_taken", "label": "Damage Taken"},
	{"id": "excess_damage", "label": "Excess Damage"},
	{"id": "total_damage_dealt", "label": "Total Damage Dealt"},
	{"id": "removed_count", "label": "Curses Removed"},
	# Player resources & zones
	{"id": "current_ap", "label": "Ally Current AP"},
	{"id": "max_ap", "label": "Ally Max AP"},
	{"id": "ally_hand_count", "label": "Ally Hand Size"},
	{"id": "enemy_hand_count", "label": "Enemy Hand Size"},
	{"id": "ally_deck_count", "label": "Ally Deck Size"},
	{"id": "enemy_deck_count", "label": "Enemy Deck Size"},
	{"id": "ally_graveyard_count", "label": "Ally Graveyard"},
	{"id": "enemy_graveyard_count", "label": "Enemy Graveyard"},
	{"id": "ally_banish_count", "label": "Ally Banished"},
	{"id": "empty_slots_count", "label": "Empty Board Slots"},
	# Board counts
	{"id": "count(ALLY, HERO, FACE_UP, INJURED)", "label": "Count Injured Ally Heroes"},
	{"id": "count(ALLY, UNIT, FACE_UP, INJURED)", "label": "Count Injured Ally Units"},
	{"id": "count(UNIT, HAS_STATUS)", "label": "Count Units w/ Status"},
	{"id": "count(ALLY, HERO, FACE_UP)", "label": "Count Ally Heroes"},
	{"id": "count(ENEMY, HERO, FACE_UP)", "label": "Count Enemy Heroes"},
	{"id": "count(ALLY, UNIT, FACE_UP)", "label": "Count Ally Units"},
	{"id": "count(ENEMY, UNIT, FACE_UP)", "label": "Count Enemy Units"},
	{"id": "count(ALLY, PLOY, FACE_UP)", "label": "Count Ally Ploys"},
	{"id": "count(ANY, FACE_DOWN)", "label": "Count Face-Down Units"},
	{"id": "count(ENEMY, HERO, FACE_DOWN)", "label": "Count Enemy Face-Down Heroes"},
]

const DURATION_OPTIONS: Array[String] = ["PERMANENT", "UNTIL_END_OF_TURN", "UNTIL_NEXT_TURN"]

const SWITCH_SUBJECTS: Array[Dictionary] = [
	{"id": "incoming_status", "label": "Incoming Status", "triggers": ["on_status_applied", "on_status_lost"]},
	{"id": "target.card_type", "label": "Target Card Type", "triggers": []},
	{"id": "target.faction", "label": "Target Faction", "triggers": []},
]


static func get_switch_subjects_for_trigger(trigger_name: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in SWITCH_SUBJECTS:
		var allowed: Array = entry.get("triggers", [])
		if allowed.is_empty() or allowed.has(trigger_name):
			result.append(entry)
	return result


static func get_switch_case_values(subject_id: String) -> Array[String]:
	match subject_id:
		"incoming_status":
			var statuses: Array[String] = ["PARALYZED", "SLUMBER", "GROUNDED", "BLINDNESS"]
			for st_key in GameConstants.StatusType.keys():
				var st_name := str(st_key)
				if st_name != "NONE" and not statuses.has(st_name):
					statuses.append(st_name)
			return statuses
		"target.card_type":
			return ["HERO", "EMPEROR", "PLOY", "ARTIFACT", "SPELL"]
		"target.faction":
			var factions: Array[String] = []
			for f_key in GameConstants.Faction.keys():
				factions.append(str(f_key))
			return factions
		_:
			return ["HERO", "EMPEROR"]


static func create_switch_action(trigger_name: String = "on_enter") -> Dictionary:
	var subjects := get_switch_subjects_for_trigger(trigger_name)
	var default_subject: String = str(subjects[0]["id"]) if not subjects.is_empty() else "target.card_type"
	var case_values := get_switch_case_values(default_subject)
	var first_case: String = case_values[0] if not case_values.is_empty() else "HERO"
	return {
		"type": "match",
		"subject": default_subject,
		"cases": [
			{"value": first_case, "actions": [create_default_action("damage")]}
		],
		"default_actions": [],
	}


static func create_default_block() -> Dictionary:
	return {
		"trigger": "on_enter",
		"target_mode": "select_one",
		"target_count": 1,
		"side": "ENEMY",
		"card_type": "HERO",
		"state": "FACE_UP",
		"exclude_self": true,
		"exclude_emperor": false,
		"anchor_mode": "self",
		"card_id_filter": "",
		"target_var": "target",
		"where_preset": "",
		"where_value": 3,
		"loop_mode": "NONE",
		"conditions": [],
		"delayed": "NONE",
		"actions": [create_default_action()],
		"else_actions": [],
	}


static func create_default_condition() -> Dictionary:
	return {
		"joiner": "and",
		"preset": "target_injured",
		"value": 10,
		"card_id": "Demon",
		"status": "PARALYZED",
	}


static func create_default_action(action_type: String = "damage") -> Dictionary:
	return {
		"type": action_type,
		"target_override": "",
		"amount": 0 if action_type in ["apply_lp_curse", "summon", "equip_artifact", "add_to_hand"] else 1,
		"amount_expr": "",
		"amount_offset": 0,
		"secondary": 0 if action_type in ["summon", "equip_artifact", "add_to_hand"] else 1,
		"secondary_expr": "",
		"secondary_offset": 0,
		"status": "TAUNT",
		"status_filter": "",
		"advance": false if action_type in ["flip_up", "split_damage", "teleport_random"] else true,
		"refresh_move": true,
		"refresh_attack": true,
		"protector": "self",
		"attack_target": "self",
		"use_target_name": false,
		"adjacent_emperor": false,
		"summon_count": 1,
		"cost_delta": 0,
		"times_expr": "",
		"duration": "PERMANENT",
		"text": "Demon",
		"chance": 100,
	}


static func create_delayed_block_action(delayed_mode: String = "on_next_turn_start") -> Dictionary:
	return {
		"type": "delayed_block",
		"delayed_mode": delayed_mode,
		"actions": [create_default_action("heal")],
	}


static func create_nested_if_action() -> Dictionary:
	return {
		"type": "nested_if",
		"conditions": [create_default_condition()],
		"actions": [create_default_action("heal")],
		"else_actions": [],
	}


static func generate_script(
	innate_statuses: Array,
	blocks: Array,
	move_range: int = 1,
	attack_range: int = 1,
	can_retaliate: bool = true,
	attacks_per_turn: int = 1
) -> String:
	var sections: Array[String] = []

	# 1. innate: block (only if non-default)
	var innate_lines: Array[String] = []
	if not innate_statuses.is_empty():
		var kw_names: Array[String] = []
		for status_val in innate_statuses:
			var key_name: Variant = GameConstants.StatusType.find_key(int(status_val))
			if key_name != null and str(key_name) != "NONE":
				kw_names.append(str(key_name))
		if not kw_names.is_empty():
			innate_lines.append("    keywords = [%s]" % ", ".join(kw_names))
	if move_range != 1:
		innate_lines.append("    move_range = %d" % move_range)
	if attack_range != 1:
		innate_lines.append("    attack_range = %d" % attack_range)
	if not can_retaliate:
		innate_lines.append("    can_retaliate = false")
	if attacks_per_turn > 1:
		innate_lines.append("    attacks_per_turn = %d" % attacks_per_turn)
	if not innate_lines.is_empty():
		sections.append("innate:\n" + "\n".join(innate_lines))

	# 2. Event blocks
	for block_item in blocks:
		if not (block_item is Dictionary):
			continue
		var block: Dictionary = block_item
		var block_text := generate_single_block(block)
		if not block_text.is_empty():
			sections.append(block_text)

	return "\n\n".join(sections) + ("\n" if not sections.is_empty() else "")


static func generate_single_block(block: Dictionary) -> String:
	var trigger_name: String = str(block.get("trigger", "on_enter"))
	if trigger_name.is_empty() or trigger_name == "NONE":
		return ""

	var header: String = build_trigger_header(trigger_name)
	var watch_filters: Array = block.get("watch_filters", [])
	var event_bindings: Array = block.get("event_bindings", [])
	if not watch_filters.is_empty() or not event_bindings.is_empty():
		var filter_str: String = format_watch_filters(watch_filters) if not watch_filters.is_empty() else "self"
		var bind_str := ""
		if not event_bindings.is_empty():
			if event_bindings.size() == 1:
				bind_str = " as %s" % str(event_bindings[0])
			else:
				bind_str = " as (%s)" % ", ".join(PackedStringArray(event_bindings))
		header = "%s(%s)%s:" % [trigger_name, filter_str, bind_str]
	var lines: Array[String] = [header]

	var target_mode: String = str(block.get("target_mode", "select_one"))
	var conditions: Array = block.get("conditions", [])
	var actions: Array = block.get("actions", [])
	var else_actions: Array = block.get("else_actions", [])
	var is_list_mode: bool = target_mode in ["all", "around", "adjacent", "within", "select_n", "random_n"]
	var target_var: String = str(block.get("target_var", "target"))
	if target_var.is_empty():
		target_var = "target"
	var indent := "    "
	var loop_mode: String = str(block.get("loop_mode", "NONE"))
	var use_for_loop := is_list_mode and loop_mode != "while_both_alive" and (not conditions.is_empty() or actions_require_unit_loop(actions)) and not block_requires_list_target(conditions, actions)

	if target_mode == "self":
		target_var = str(event_bindings[0]) if not event_bindings.is_empty() else "self"
	elif target_mode == "allied_emperor":
		target_var = "allied_emperor"
	elif target_mode == "enemy_emperor":
		target_var = "enemy_emperor"
	elif target_mode == "select_empty_slot":
		if target_var == "target":
			target_var = "slot"
		lines.append("    %s = select_empty_slot()" % target_var)
	else:
		var query_expr := build_target_query(block)
		if use_for_loop:
			lines.append("    for %s in %s:" % [target_var, query_expr])
			indent = "        "
		else:
			lines.append("    %s = %s" % [target_var, query_expr])

	if loop_mode == "while_both_alive":
		lines.append("%swhile self.is_alive and target.is_alive:" % indent)
		indent += "    "

	var delayed_mode: String = str(block.get("delayed", "NONE"))
	if delayed_mode != "NONE" and not delayed_mode.is_empty():
		if delayed_mode == "on_this_turn_end":
			lines.append("%son_this_turn_end():" % indent)
		else:
			lines.append("%s%s(ally_turn):" % [indent, delayed_mode])
		indent += "    "

	if not conditions.is_empty():
		var cond_expr := build_compound_condition(conditions, target_var)
		lines.append("%sif %s:" % [indent, cond_expr])
		var inner_indent := indent + "    "
		emit_action_list(lines, actions, target_var, inner_indent)
		if not else_actions.is_empty():
			lines.append("%selse:" % indent)
			emit_action_list(lines, else_actions, target_var, inner_indent)
	else:
		emit_action_list(lines, actions, target_var, indent)

	return "\n".join(lines)


static func format_watch_filters(watch_filters: Array) -> String:
	var parts: Array[String] = []
	var index := 0
	while index < watch_filters.size():
		if index + 2 < watch_filters.size() and str(watch_filters[index + 1]) == "=":
			parts.append("%s=\"%s\"" % [str(watch_filters[index]), str(watch_filters[index + 2])])
			index += 3
		else:
			parts.append(str(watch_filters[index]))
			index += 1
	return ", ".join(parts)


static func block_requires_list_target(conditions: Array, action_list: Array) -> bool:
	for condition_item in conditions:
		if condition_item is Dictionary and str((condition_item as Dictionary).get("preset", "")).begins_with("target_"):
			return false
	for act in action_list:
		if not (act is Dictionary):
			continue
		var act_type: String = str(act.get("type", ""))
		if act_type in ["delayed_block", "split_damage", "remove_all_curses", "remove_status"]:
			return true
		if act_type == "nested_if" and block_requires_list_target(act.get("conditions", []), act.get("actions", [])):
			return true
	return false


static func actions_require_unit_loop(action_list: Array) -> bool:
	for act in action_list:
		if not (act is Dictionary):
			continue
		var act_type: String = str(act.get("type", ""))
		if act_type == "nested_if":
			return true
		if act_type == "match" and str(act.get("subject", "")).begins_with("target."):
			return true
	return false


static func emit_action_list(lines: Array[String], action_list: Array, target_var: String, indent: String) -> void:
	if action_list.is_empty():
		lines.append("%spass" % indent)
		return
	for action_dict in action_list:
		if not (action_dict is Dictionary):
			continue
		if str(action_dict.get("type", "")) == "nested_if":
			var sub_conds: Array = action_dict.get("conditions", [])
			var sub_acts: Array = action_dict.get("actions", [])
			var sub_else: Array = action_dict.get("else_actions", [])
			var sub_expr := build_compound_condition(sub_conds, target_var) if not sub_conds.is_empty() else ("%s.is_injured" % target_var)
			lines.append("%sif %s:" % [indent, sub_expr])
			emit_action_list(lines, sub_acts, target_var, indent + "    ")
			if not sub_else.is_empty():
				lines.append("%selse:" % indent)
				emit_action_list(lines, sub_else, target_var, indent + "    ")
		elif str(action_dict.get("type", "")) == "match":
			var subject_raw: String = str(action_dict.get("subject", "target.card_type"))
			var subject_expr: String = subject_raw.replace("target.", "%s." % target_var) if subject_raw.begins_with("target.") else subject_raw
			lines.append("%smatch %s:" % [indent, subject_expr])
			var cases_arr: Array = action_dict.get("cases", [])
			var def_acts: Array = action_dict.get("default_actions", [])
			if cases_arr.is_empty() and def_acts.is_empty():
				lines.append("%s    _:" % indent)
				lines.append("%s        pass" % indent)
			else:
				for case_item in cases_arr:
					if not (case_item is Dictionary):
						continue
					var case_val: String = str(case_item.get("value", "_"))
					lines.append("%s    %s:" % [indent, case_val])
					emit_action_list(lines, case_item.get("actions", []), target_var, indent + "        ")
				if not def_acts.is_empty():
					lines.append("%s    _:" % indent)
					emit_action_list(lines, def_acts, target_var, indent + "        ")
		elif str(action_dict.get("type", "")) == "delayed_block":
			var delayed_mode: String = str(action_dict.get("delayed_mode", "on_next_turn_start"))
			if delayed_mode == "on_this_turn_end":
				lines.append("%son_this_turn_end():" % indent)
			else:
				lines.append("%s%s(ally_turn):" % [indent, delayed_mode])
			emit_action_list(lines, action_dict.get("actions", []), target_var, indent + "    ")
		elif str(action_dict.get("type", "")) == "assign_var":
			var assign_name: String = str(action_dict.get("var_name", "value"))
			var assign_expr: String = str(action_dict.get("expr_str", "0"))
			lines.append("%s%s = %s" % [indent, assign_name, assign_expr])
		elif str(action_dict.get("type", "")) == "repeat_block":
			var count_expr: String = str(action_dict.get("count_expr", "1"))
			lines.append("%srepeat(%s):" % [indent, count_expr])
			emit_action_list(lines, action_dict.get("actions", []), target_var, indent + "    ")
		elif str(action_dict.get("type", "")) == "while_block":
			var cond_expr: String = str(action_dict.get("cond_expr", "false"))
			lines.append("%swhile %s:" % [indent, cond_expr])
			emit_action_list(lines, action_dict.get("actions", []), target_var, indent + "    ")
		else:
			var act_line := build_action_line(action_dict, target_var)
			if not act_line.is_empty():
				lines.append("%s%s" % [indent, act_line])


static func build_trigger_header(trigger_name: String) -> String:
	match trigger_name:
		"on_activate", "on_player_skill":
			return "%s():" % trigger_name
		"on_turn_start", "on_turn_end":
			return "%s(ally_turn):" % trigger_name
		_:
			return "%s(self):" % trigger_name


static func build_target_query(block: Dictionary) -> String:
	var mode: String = str(block.get("target_mode", "select_one"))
	var args: Array[String] = []
	if mode in ["select_n", "random_n", "around", "random_around", "within"]:
		args.append(str(maxi(1, int(block.get("target_count", 1)))))
	var side: String = str(block.get("side", "ANY"))
	if side != "ANY":
		args.append(side)
	var card_type: String = str(block.get("card_type", "HERO"))
	args.append(card_type)
	var state: String = str(block.get("state", "FACE_UP"))
	if state != "EITHER":
		args.append(state)
	var excludes: Array[String] = []
	if bool(block.get("exclude_self", false)):
		excludes.append("self")
	if bool(block.get("exclude_emperor", false)):
		excludes.append("EMPEROR")
	if not excludes.is_empty():
		args.append("exclude(%s)" % ", ".join(excludes))
	var anchor_mode: String = str(block.get("anchor_mode", "self"))
	if mode in ["adjacent", "around", "random_around"] and anchor_mode == "selected":
		args.append("from=selected")
	var card_id_filter: String = str(block.get("card_id_filter", "")).replace("\"", "")
	if not card_id_filter.is_empty():
		args.append("id=\"%s\"" % card_id_filter)
	var where_preset: String = str(block.get("where_preset", ""))
	if not where_preset.is_empty():
		var where_value: int = int(block.get("where_value", 3))
		match where_preset:
			"ap_cost_le":
				args.append("where=(ap_cost <= %d)" % where_value)
			"has_taunt":
				args.append("where=(has_taunt)")
			"has_artifact":
				args.append("where=(has_artifact)")
			"has_deathrattle":
				args.append("where=(has_deathrattle)")
			"atk_le_emperor":
				args.append("where=(atk <= allied_emperor.atk)")
			"atk_le":
				args.append("where=(atk <= %d)" % where_value)
			"atk_eq":
				args.append("where=(atk == %d)" % where_value)
			"atk_ge":
				args.append("where=(atk >= %d)" % where_value)
			"distance_le":
				args.append("where=(distance(self, it) <= %d)" % where_value)
	if mode == "random_around":
		return "random_one(around(%s))" % ", ".join(args)
	if mode == "highest_cost":
		return "random_one(highest_cost(all(%s)))" % ", ".join(args)
	if mode == "behind_selected":
		return "behind(self, selected, %s)" % ", ".join(args)
	return "%s(%s)" % [mode, ", ".join(args)]


static func build_compound_condition(conditions: Array, target_var: String) -> String:
	var parts: Array[String] = []
	for idx in range(conditions.size()):
		var cond: Dictionary = conditions[idx]
		var preset: String = str(cond.get("preset", "target_injured"))
		var val: int = int(cond.get("value", 10))
		var card_id: String = str(cond.get("card_id", "Demon"))
		var status_name: String = str(cond.get("status", "PARALYZED"))
		var status_var: String = str(cond.get("status_var", "incoming_status"))
		var var_name: String = str(cond.get("var_name", target_var))
		var expr := condition_preset_to_expr(preset, val, target_var, card_id, status_name, status_var, var_name)
		if idx == 0:
			parts.append(expr)
		else:
			var joiner: String = str(cond.get("joiner", "and"))
			if joiner != "or":
				joiner = "and"
			parts.append("%s %s" % [joiner, expr])
	return " ".join(parts)


static func condition_preset_to_expr(preset: String, val: int, target_var: String, card_id: String = "Demon", status_name: String = "PARALYZED", status_var: String = "incoming_status", var_name: String = "target") -> String:
	var safe_id := card_id.replace("\"", "")
	match preset:
		"emperor_hp_le":
			return "allied_emperor.hp <= %d" % val
		"emperor_injured":
			return "allied_emperor.is_injured"
		"target_injured":
			return "%s.is_injured" % target_var
		"target_is_enemy":
			return "%s.is_enemy" % target_var
		"target_died":
			return "not %s.is_alive" % target_var
		"target_has_curse":
			return "%s.has_curse" % target_var
		"target_no_curse":
			return "not %s.has_curse" % target_var
		"target_has_status":
			return "%s.has_negative_status" % target_var
		"target_no_status":
			return "not %s.has_negative_status" % target_var
		"target_has_specific_status":
			return "has_status(%s, %s)" % [target_var, status_name]
		"target_no_specific_status":
			return "not has_status(%s, %s)" % [target_var, status_name]
		"target_atk_le":
			return "%s.atk <= %d" % [target_var, val]
		"target_atk_gt":
			return "%s.atk > %d" % [target_var, val]
		"event_status_eq":
			return "%s == %s" % [status_var, status_name]
		"self_injured":
			return "self.is_injured"
		"attacker_atk_lt_self":
			return "attacker.is_face_up and attacker.atk < self.atk"
		"is_retaliation":
			return "is_retaliation"
		"not_retaliation":
			return "not is_retaliation"
		"is_combat_damage":
			return "is_combat_damage"
		"attacker_is_hero":
			return "attacker.card_type == \"HERO\""
		"is_ally_turn":
			return "is_ally_turn"
		"is_enemy_turn":
			return "is_enemy_turn"
		"ally_injured_exists":
			return "exists(ALLY, HERO, FACE_UP, INJURED)"
		"ally_card_id_exists":
			return "exists(ALLY, UNIT, FACE_UP, id=\"%s\")" % safe_id
		"enemy_card_id_exists":
			return "exists(ENEMY, UNIT, FACE_UP, id=\"%s\")" % safe_id
		"target_card_id_eq":
			return "%s.id == \"%s\"" % [target_var, safe_id]
		"target_exists":
			return target_var
		"target_hp_eq":
			return "%s.hp == %d" % [target_var, val]
		"target_is_hero":
			return "%s.card_type == \"HERO\"" % target_var
		"selected_is_hero":
			return "selected.card_type == \"HERO\""
		"selected_is_emperor":
			return "selected.card_type == \"EMPEROR\""
		"trigger_unit_is_hero":
			return "trigger_unit.card_type == \"HERO\""
		"target_cost_le_self":
			return "%s.ap_cost <= self.ap_cost" % target_var
		"ally_hero_count_ge":
			return "count(ALLY, HERO, FACE_UP) >= %d" % val
		"ally_other_hero_count_ge":
			return "count(ALLY, HERO, FACE_UP, exclude(self)) >= %d" % val
		"removed_count_gt_0":
			return "removed_count > 0"
		"var_gt_0":
			return "%s > 0" % var_name
		"var_exists":
			return var_name
		_:
			return "%s.is_injured" % target_var


static func format_value_expr(fixed_value: int, expr_str: String, offset_value: int = 0) -> String:
	if expr_str.is_empty():
		return str(fixed_value)
	if offset_value != 0:
		return "%d + %s" % [offset_value, expr_str]
	return expr_str


static func build_action_line(action_dict: Dictionary, target_var: String) -> String:
	var act_type: String = str(action_dict.get("type", "damage"))
	var override_target: String = str(action_dict.get("target_override", ""))
	var effective_target: String = override_target if not override_target.is_empty() else target_var
	var amount: int = int(action_dict.get("amount", 1))
	var amount_expr: String = str(action_dict.get("amount_expr", ""))
	var amount_offset: int = int(action_dict.get("amount_offset", 0))
	var secondary: int = int(action_dict.get("secondary", 1))
	var secondary_expr: String = str(action_dict.get("secondary_expr", ""))
	var secondary_offset: int = int(action_dict.get("secondary_offset", 0))
	var status_name: String = str(action_dict.get("status", "TAUNT"))
	var status_filter: String = str(action_dict.get("status_filter", ""))
	var dur_name: String = str(action_dict.get("duration", "PERMANENT"))
	var text_val: String = str(action_dict.get("text", "Demon")).replace("\"", "")
	var chance_val: int = clampi(int(action_dict.get("chance", 100)), 0, 100)

	match act_type:
		"damage":
			return "damage(%s, %s)" % [effective_target, format_value_expr(amount, amount_expr, amount_offset)]
		"split_damage":
			if bool(action_dict.get("advance", false)):
				return "split_damage(%s, %d, apply_lp_curse=true)" % [effective_target, maxi(1, amount)]
			return "split_damage(%s, %d)" % [effective_target, maxi(1, amount)]
		"heal":
			return "heal(%s, %s)" % [effective_target, format_value_expr(amount, amount_expr, amount_offset)]
		"buff":
			var atk_str := format_value_expr(amount, amount_expr, amount_offset)
			var hp_str := format_value_expr(secondary, secondary_expr, secondary_offset)
			if dur_name != "PERMANENT":
				return "buff(%s, atk=%s, hp=%s, duration=%s)" % [effective_target, atk_str, hp_str, dur_name]
			return "buff(%s, atk=%s, hp=%s)" % [effective_target, atk_str, hp_str]
		"apply_status":
			var extra_args: Array[String] = []
			if dur_name != "PERMANENT":
				extra_args.append("duration=%s" % dur_name)
			if status_name == "DAMAGE_IMMUNITY" and chance_val < 100:
				extra_args.append("chance=%d" % chance_val)
			if extra_args.is_empty():
				return "apply_status(%s, %s)" % [effective_target, status_name]
			return "apply_status(%s, %s, %s)" % [effective_target, status_name, ", ".join(extra_args)]
		"apply_lp_curse":
			var should_advance: bool = bool(action_dict.get("advance", true))
			var curse_args: Array[String] = [effective_target, str(amount), "true" if should_advance else "false"]
			if dur_name != "PERMANENT":
				curse_args.append("duration=%s" % dur_name)
			var times_expr: String = str(action_dict.get("times_expr", ""))
			if not times_expr.is_empty():
				curse_args.append("times=%s" % times_expr)
			return "apply_lp_curse(%s)" % ", ".join(curse_args)
		"advance_curse_queue":
			return "advance_curse_queue(%d)" % amount
		"remove_status":
			return "remove_status(%s, %s)" % [effective_target, status_name]
		"remove_all_statuses":
			return "remove_all_statuses(%s)" % effective_target
		"remove_all_curses":
			return "remove_all_curses(%s)" % effective_target
		"convert_debuffs":
			return "convert_debuffs(%s)" % effective_target
		"destroy":
			return "destroy(%s)" % effective_target
		"swap_stats":
			if bool(action_dict.get("use_target_name", false)):
				return "swap_stats(self, %s)" % effective_target
			return "swap_stats(%s)" % effective_target
		"swap_teams":
			return "swap_teams(self, %s)" % effective_target
		"extend_artifact":
			return "extend_artifact(%s, %d)" % [effective_target, maxi(1, amount)]
		"remove_deathrattle":
			return "remove_deathrattle(%s)" % effective_target
		"set_hp":
			if bool(action_dict.get("advance", true)):
				return "set_hp(%s, %s, raise_max=true)" % [effective_target, format_value_expr(maxi(1, amount), amount_expr, amount_offset)]
			return "set_hp(%s, %s)" % [effective_target, format_value_expr(maxi(1, amount), amount_expr, amount_offset)]
		"move_random_step":
			return "move_random_step(%s)" % effective_target
		"cost_aura":
			var aura_side: String = str(action_dict.get("status_filter", "ANY"))
			if aura_side.is_empty():
				aura_side = "ANY"
			var aura_type: String = str(action_dict.get("text", "HERO"))
			if aura_type.is_empty():
				aura_type = "HERO"
			return "cost_aura(%s, %s, %d)" % [aura_side, aura_type, amount]
		"reduce_random_hand_cost":
			return "reduce_random_hand_cost(%d)" % maxi(1, amount)
		"summon":
			var summon_args: Array[String] = ["\"%s\"" % text_val]
			var has_atk_expr := not amount_expr.is_empty()
			var has_hp_expr := not secondary_expr.is_empty()
			if amount > 0 or secondary > 0 or has_atk_expr or has_hp_expr or bool(action_dict.get("adjacent_emperor", false)):
				summon_args.append("atk=%s" % format_value_expr(amount, amount_expr, amount_offset))
				summon_args.append("hp=%s" % format_value_expr(secondary, secondary_expr, secondary_offset))
			var summon_count: int = int(action_dict.get("summon_count", 1))
			if summon_count > 1:
				summon_args.append("count=%d" % summon_count)
			if bool(action_dict.get("adjacent_emperor", false)):
				summon_args.append("adjacent_emperor=true")
			var slot_var: String = str(action_dict.get("slot_var", ""))
			if not slot_var.is_empty():
				summon_args.append("slot=%s" % slot_var)
			if bool(action_dict.get("random_slot", false)):
				summon_args.append("random=true")
			return "summon(%s)" % ", ".join(summon_args)
		"summon_from_deck":
			return "summon_from_deck(\"%s\")" % text_val
		"transform":
			var transform_target_expr: String = ("%s.id" % target_var) if bool(action_dict.get("use_target_name", false)) else ("\"%s\"" % text_val)
			if amount > 0 or secondary > 0:
				return "transform(%s, %s, atk=%d, hp=%d)" % [effective_target, transform_target_expr, amount, secondary]
			return "transform(%s, %s)" % [effective_target, transform_target_expr]
		"teleport_random":
			var tp_args: Array[String] = [effective_target]
			if not text_val.is_empty():
				tp_args.append("leave_token=\"%s\"" % text_val)
			if bool(action_dict.get("advance", false)):
				tp_args.append("transfer_status=true")
			return "teleport_random(%s)" % ", ".join(tp_args)
		"force_attack":
			var into_target: String = str(action_dict.get("attack_target", "self"))
			return "force_attack(%s, %s)" % [effective_target, into_target]
		"refresh_actions":
			var refresh_move := bool(action_dict.get("refresh_move", true))
			var refresh_attack := bool(action_dict.get("refresh_attack", true))
			return "refresh_actions(%s, move=%s, attack=%s)" % [
				effective_target,
				"true" if refresh_move else "false",
				"true" if refresh_attack else "false",
			]
		"equip_artifact":
			if amount != 0 or secondary != 0:
				return "equip_artifact(%s, \"%s\", atk=%d, hp=%d)" % [effective_target, text_val, amount, secondary]
			return "equip_artifact(%s, \"%s\")" % [effective_target, text_val]
		"unequip_artifact":
			return "unequip_artifact(%s)" % effective_target
		"clamp_hp":
			return "clamp_hp(%s, %s)" % [effective_target, format_value_expr(maxi(1, amount), amount_expr, amount_offset)]
		"redirect_damage":
			var protector_name: String = str(action_dict.get("protector", "self"))
			if dur_name != "PERMANENT":
				return "redirect_damage(%s, %s, duration=%s)" % [effective_target, protector_name, dur_name]
			return "redirect_damage(%s, %s)" % [effective_target, protector_name]
		"negate_damage":
			return "negate_damage()"
		"set_range":
			var range_args: Array[String] = []
			if amount > 0:
				range_args.append("move=%d" % amount)
			if secondary > 0:
				range_args.append("attack=%d" % secondary)
			if range_args.is_empty():
				range_args.append("move=2")
			return "set_range(%s, %s)" % [effective_target, ", ".join(range_args)]
		"draw":
			var draw_args: Array[String] = [format_value_expr(maxi(1, amount), amount_expr, amount_offset)]
			if not status_filter.is_empty():
				draw_args.append("status=%s" % status_filter)
			return "draw(%s)" % ", ".join(draw_args)
		"reduce_next_spell_cost":
			return "reduce_next_spell_cost(%s, %s)" % [effective_target, format_value_expr(maxi(1, amount), amount_expr, amount_offset)]
		"gain_ap":
			return "gain_ap(%s)" % format_value_expr(maxi(1, amount), amount_expr, amount_offset)
		"add_to_hand":
			if bool(action_dict.get("use_target_name", false)):
				return "add_to_hand(%s.name)" % effective_target
			var add_args: Array[String] = ["\"%s\"" % text_val, "count=%d" % maxi(1, amount)]
			var cost_delta: int = int(action_dict.get("cost_delta", 0))
			if cost_delta != 0:
				add_args.append("cost_delta=%d" % cost_delta)
			return "add_to_hand(%s)" % ", ".join(add_args)
		"add_to_deck":
			return "add_to_deck(\"%s\", count=%d)" % [text_val, maxi(1, amount)]
		"set_face_down":
			return "set_face_down(%s)" % effective_target
		"flip_up":
			return "flip_up(%s, silent=true)" % effective_target if bool(action_dict.get("advance", false)) else "flip_up(%s)" % effective_target
		"peek":
			return "peek(%s)" % effective_target
		"banish":
			return "banish(%s)" % effective_target
		"return_to_hand":
			return "return_to_hand(%s)" % effective_target
		"discard":
			return "discard(%d)" % maxi(1, amount)
		"grant_deathrattle":
			return "grant_deathrattle(%s, \"%s\")" % [effective_target, text_val]
		"copy_deathrattle":
			return "copy_deathrattle(self, %s)" % effective_target
		"buff_card_permanent":
			return "buff_card_permanent(\"%s\", atk=%s, hp=%s)" % [
				text_val,
				format_value_expr(amount, amount_expr, amount_offset),
				format_value_expr(secondary, secondary_expr, secondary_offset),
			]
		"duplicate":
			if bool(action_dict.get("advance", true)):
				return "duplicate(%s, around=true)" % effective_target
			return "duplicate(%s)" % effective_target
		"destroy_and_move":
			return "destroy_and_move(self, %s)" % effective_target
		"summon_random_hero":
			return "summon_random_hero(%s)" % format_value_expr(maxi(1, amount), amount_expr, amount_offset)
		"set_hero_lock":
			return "set_hero_lock()"
		"spell_lock":
			return "spell_lock()"
		_:
			return "damage(%s, %d)" % [effective_target, amount]


static func blocks_from_card_data(card_data: CardData) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	if card_data == null:
		return blocks
	for card_effect in card_data.effects:
		if card_effect == null:
			continue
		if card_effect.actions.size() == 1 and card_effect.actions[0] is ScriptedEffectAction:
			var scripted_act := card_effect.actions[0] as ScriptedEffectAction
			blocks.append(decode_scripted_effect_to_block(card_effect.trigger, scripted_act.statements, scripted_act.source_script, scripted_act.watch_filters, scripted_act.event_bindings, card_effect.effect_name))
			continue
		var block := create_default_block()
		block["trigger"] = trigger_enum_to_name(card_effect.trigger)
		var selector := card_effect.target_selector as BoardTargetSelector
		if selector != null:
			block["target_mode"] = selection_enum_to_name(selector.selection_mode)
			block["target_count"] = maxi(1, selector.target_count)
			block["side"] = str(GameConstants.TargetTeam.find_key(selector.team))
			var type_key := str(GameConstants.TargetType.find_key(selector.target_type))
			block["card_type"] = "UNIT" if type_key == "ANY_UNIT" else type_key
			var state_key := str(GameConstants.TargetState.find_key(selector.state_filter))
			block["state"] = "EITHER" if state_key == "ANY" else state_key
			block["exclude_self"] = selector.exclude_self
		else:
			block["target_mode"] = "self"

		var conds: Array = []
		for cond in card_effect.conditions:
			if cond is ConditionEmperorHp:
				conds.append({"joiner": "and", "preset": "emperor_hp_le", "value": (cond as ConditionEmperorHp).max_hp_threshold})
			elif cond is ConditionInjured:
				conds.append({"joiner": "and", "preset": "target_injured", "value": 0})
			elif cond is ConditionHasStatus:
				conds.append({"joiner": "and", "preset": "target_has_status", "value": 0})
		block["conditions"] = conds

		var acts: Array = []
		for act in card_effect.actions:
			if act is DamageAction:
				var dmg := act as DamageAction
				var amt := (dmg.amount as FixedValue).amount if dmg.amount is FixedValue else 1
				acts.append({"type": "damage", "amount": amt, "secondary": 0, "status": "TAUNT", "duration": "PERMANENT", "text": "", "chance": 100})
			elif act is HealAction:
				var h := act as HealAction
				var amt := (h.amount as FixedValue).amount if h.amount is FixedValue else 1
				acts.append({"type": "heal", "amount": amt, "secondary": 0, "status": "TAUNT", "duration": "PERMANENT", "text": "", "chance": 100})
			elif act is ModifyStatsAction:
				var ms := act as ModifyStatsAction
				var a := (ms.atk_delta as FixedValue).amount if ms.atk_delta is FixedValue else 1
				var hp := (ms.hp_delta as FixedValue).amount if ms.hp_delta is FixedValue else 1
				acts.append({"type": "buff", "amount": a, "secondary": hp, "status": "TAUNT", "duration": "PERMANENT", "text": "", "chance": 100})
			elif act is ApplyStatusAction:
				var st := act as ApplyStatusAction
				if st.use_lp_queue:
					acts.append({"type": "apply_lp_curse", "amount": st.lp_queue_offset, "secondary": 0, "status": "TAUNT", "advance": st.advance_lp_queue, "duration": "PERMANENT", "text": "", "chance": 100})
				else:
					var st_key := str(GameConstants.StatusType.find_key(st.status_type))
					acts.append({"type": "apply_status", "amount": 1, "secondary": 0, "status": st_key, "duration": "PERMANENT", "text": "", "chance": 100})
			elif act is DestroyAction:
				acts.append({"type": "destroy", "amount": 1, "secondary": 0, "status": "TAUNT", "duration": "PERMANENT", "text": "", "chance": 100})
			elif act is EquipArtifactAction:
				var ea := act as EquipArtifactAction
				var art_name := ea.artifact_data.artifact_name if ea.artifact_data != null else "Katar"
				var art_atk := ea.artifact_data.bonus_attack if ea.artifact_data != null else 1
				var art_hp := ea.artifact_data.bonus_health if ea.artifact_data != null else 0
				acts.append({"type": "equip_artifact", "amount": art_atk, "secondary": art_hp, "status": "TAUNT", "duration": "PERMANENT", "text": art_name, "chance": 100})
		if acts.is_empty():
			acts.append(create_default_action())
		block["actions"] = acts
		blocks.append(block)
	return blocks


static func trigger_enum_to_name(trigger: GameConstants.EffectTrigger) -> String:
	match trigger:
		GameConstants.EffectTrigger.ON_ENTER: return "on_enter"
		GameConstants.EffectTrigger.ON_FACE_UP_ENTRY: return "on_face_up_entry"
		GameConstants.EffectTrigger.ON_ACTIVE_FLIP: return "on_active_flip"
		GameConstants.EffectTrigger.ON_PASSIVE_FLIP: return "on_passive_flip"
		GameConstants.EffectTrigger.ON_DRAWN: return "on_drawn"
		GameConstants.EffectTrigger.ON_RETURN_TO_HAND: return "on_return_to_hand"
		GameConstants.EffectTrigger.ON_BANISHED: return "on_banished"
		GameConstants.EffectTrigger.ON_FLIP_UP: return "on_flip_up"
		GameConstants.EffectTrigger.ON_DEATH: return "on_death"
		GameConstants.EffectTrigger.ON_ATTACK: return "on_attack"
		GameConstants.EffectTrigger.ON_ATTACKED: return "on_attacked"
		GameConstants.EffectTrigger.ON_KILL: return "on_kill"
		GameConstants.EffectTrigger.ON_ALLY_EXCESS_DAMAGE: return "on_ally_excess_damage"
		GameConstants.EffectTrigger.ON_DAMAGED: return "on_damaged"
		GameConstants.EffectTrigger.ON_BEFORE_DAMAGED: return "on_before_damaged"
		GameConstants.EffectTrigger.ON_RETALIATE: return "on_retaliate"
		GameConstants.EffectTrigger.ON_SLOT_OCCUPIED: return "on_slot_occupied"
		GameConstants.EffectTrigger.CONTINUOUS: return "continuous"
		GameConstants.EffectTrigger.ON_ACTIVATE: return "on_activate"
		GameConstants.EffectTrigger.PLAYER_ACTIVATION: return "on_player_skill"
		GameConstants.EffectTrigger.ON_START_TURN: return "on_turn_start"
		GameConstants.EffectTrigger.ON_END_TURN: return "on_turn_end"
		GameConstants.EffectTrigger.ON_EQUIP: return "on_equip"
		GameConstants.EffectTrigger.ON_STATUS_APPLIED: return "on_status_applied"
		GameConstants.EffectTrigger.ON_STATUS_LOST: return "on_status_lost"
		GameConstants.EffectTrigger.ON_MOVE: return "on_move"
		_: return "on_enter"


static func selection_enum_to_name(mode: GameConstants.TargetSelection) -> String:
	match mode:
		GameConstants.TargetSelection.SELF: return "self"
		GameConstants.TargetSelection.SELECTED: return "select_one"
		GameConstants.TargetSelection.RANDOM: return "random_one"
		GameConstants.TargetSelection.ALL: return "all"
		GameConstants.TargetSelection.ADJACENT: return "adjacent"
		GameConstants.TargetSelection.AROUND_1_TILE: return "around"
		_: return "select_one"


static func decode_scripted_effect_to_block(trigger: GameConstants.EffectTrigger, statements: Array, raw_source: String = "", watch_filters: Array = [], event_bindings: Array = [], explicit_effect_name: String = "") -> Dictionary:
	var block := create_default_block()
	if not explicit_effect_name.is_empty() and TRIGGERS.has(explicit_effect_name):
		block["trigger"] = explicit_effect_name
	else:
		block["trigger"] = trigger_enum_to_name(trigger)
	block["watch_filters"] = watch_filters.duplicate()
	block["event_bindings"] = event_bindings.duplicate()
	block["target_mode"] = "self"
	block["target_var"] = "target"
	block["card_id_filter"] = ""
	block["exclude_self"] = false
	block["exclude_emperor"] = false
	block["anchor_mode"] = "self"
	block["where_preset"] = ""
	block["where_value"] = 3
	block["loop_mode"] = "NONE"
	block["conditions"] = []
	block["actions"] = []
	block["else_actions"] = []
	block["delayed"] = "NONE"

	var stmts: Array = statements.duplicate()
	var target_var := "self"
	var local_vars: Array[String] = []
	if not event_bindings.is_empty():
		target_var = str(event_bindings[0])
		for binding in event_bindings:
			local_vars.append(str(binding))
	var custom_flag := [false]

	# Unwrap leading target/targets/t/u/slot assignment or `for target/u/t in <query>:`
	if not stmts.is_empty() and stmts[0] is Dictionary:
		var first_stmt: Dictionary = stmts[0]
		var first_kind: String = str(first_stmt.get("kind", ""))
		if first_kind == "assign" and str(first_stmt.get("name", "")) in ["target", "targets", "t", "u", "slot"]:
			var assign_var_name: String = str(first_stmt.get("name", "target"))
			var rhs_expr: Variant = first_stmt.get("expr")
			if rhs_expr is Dictionary and str((rhs_expr as Dictionary).get("kind", "")) == "call" and str((rhs_expr as Dictionary).get("name", "")) == "select_empty_slot":
				block["target_mode"] = "select_empty_slot"
				block["target_var"] = assign_var_name
				target_var = assign_var_name
				local_vars.append(assign_var_name)
				stmts.remove_at(0)
			elif parse_target_query_ast(rhs_expr, block):
				block["target_var"] = assign_var_name
				target_var = assign_var_name
				local_vars.append(assign_var_name)
				stmts.remove_at(0)
		elif first_kind == "for" and str(first_stmt.get("var", "")) in ["target", "u", "t"] and stmts.size() == 1:
			var loop_var_name: String = str(first_stmt.get("var", "target"))
			if parse_target_query_ast(first_stmt.get("iter"), block):
				block["target_var"] = loop_var_name
				target_var = loop_var_name
				local_vars.append(loop_var_name)
				stmts = (first_stmt.get("body", []) as Array).duplicate()
			else:
				custom_flag[0] = true

	# Unwrap optional `while self.is_alive and target.is_alive:` loop
	if stmts.size() == 1 and stmts[0] is Dictionary and str((stmts[0] as Dictionary).get("kind", "")) == "while":
		var while_stmt: Dictionary = stmts[0]
		if expr_to_simple_str(while_stmt.get("cond")) == "self.is_alive and target.is_alive":
			block["loop_mode"] = "while_both_alive"
			stmts = (while_stmt.get("body", []) as Array).duplicate()

	# Unwrap optional delayed wrapper
	if stmts.size() == 1 and stmts[0] is Dictionary and str((stmts[0] as Dictionary).get("kind", "")) == "delayed":
		var d_stmt: Dictionary = stmts[0]
		var d_event: String = str(d_stmt.get("event", "turn_start"))
		var d_turns: int = int(d_stmt.get("turns", 1))
		if d_event == "turn_start":
			block["delayed"] = "on_next_turn_start"
		elif d_turns <= 0:
			block["delayed"] = "on_this_turn_end"
		else:
			block["delayed"] = "on_next_turn_end"
		stmts = (d_stmt.get("body", []) as Array).duplicate()

	# Unwrap top-level IF/ELSE if it's the sole statement
	if stmts.size() == 1 and stmts[0] is Dictionary and str((stmts[0] as Dictionary).get("kind", "")) == "if":
		var if_stmt: Dictionary = stmts[0]
		var parsed_conds := decode_condition_ast(if_stmt.get("cond"), target_var, custom_flag, local_vars)
		if not parsed_conds.is_empty():
			block["conditions"] = parsed_conds
			block["actions"] = decode_action_list_ast(if_stmt.get("then", []), target_var, custom_flag, local_vars)
			block["else_actions"] = decode_action_list_ast(if_stmt.get("else", []), target_var, custom_flag, local_vars)
			stmts.clear()

	# Promote a leading inline target query (e.g. damage(all(HERO, FACE_UP), 1)) into the block's Target Selector.
	if target_var == "self" and stmts.size() == 1 and stmts[0] is Dictionary and str((stmts[0] as Dictionary).get("kind", "")) == "call":
		var sole_call: Variant = (stmts[0] as Dictionary).get("expr")
		if sole_call is Dictionary and str((sole_call as Dictionary).get("kind", "")) == "call":
			var sc_args: Array = (sole_call as Dictionary).get("args", [])
			if not sc_args.is_empty() and sc_args[0] is Dictionary and str((sc_args[0] as Dictionary).get("kind", "")) == "call":
				if parse_target_query_ast(sc_args[0], block):
					var cloned_call: Dictionary = (sole_call as Dictionary).duplicate(true)
					var cloned_args: Array = cloned_call.get("args", [])
					cloned_args[0] = {"kind": "ident", "name": "target"}
					cloned_call["args"] = cloned_args
					stmts = [{"kind": "call", "expr": cloned_call}]
					target_var = "target"

	if not stmts.is_empty():
		block["actions"] = decode_action_list_ast(stmts, target_var, custom_flag, local_vars)

	# Detect implicit allied_emperor / enemy_emperor target when no selector was assigned
	if target_var == "self" and not (block["actions"] as Array).is_empty():
		var first_act: Variant = (block["actions"] as Array)[0]
		if first_act is Dictionary:
			var ov: String = str((first_act as Dictionary).get("target_override", ""))
			if ov in ["allied_emperor", "enemy_emperor"] and (block["actions"] as Array).size() == 1:
				block["target_mode"] = ov
				(first_act as Dictionary)["target_override"] = ""

	if custom_flag[0]:
		block["is_custom_script"] = true
		block["custom_source"] = raw_source
	return block


static func parse_target_query_ast(expr: Variant, block: Dictionary) -> bool:
	if not (expr is Dictionary):
		return false
	var node: Dictionary = expr
	if str(node.get("kind", "")) != "call":
		return false
	var fn_name: String = str(node.get("name", ""))
	var query_args: Array = node.get("args", [])
	var query_kwargs: Dictionary = node.get("kwargs", {})
	if fn_name == "random_one" and query_args.size() == 1 and query_args[0] is Dictionary:
		var inner_call: Dictionary = query_args[0]
		if str(inner_call.get("kind", "")) == "call" and str(inner_call.get("name", "")) == "around":
			fn_name = "random_around"
			query_args = inner_call.get("args", [])
			query_kwargs = inner_call.get("kwargs", {})
		elif str(inner_call.get("kind", "")) == "call" and str(inner_call.get("name", "")) == "highest_cost":
			var hc_args: Array = inner_call.get("args", [])
			if hc_args.size() == 1 and hc_args[0] is Dictionary and str((hc_args[0] as Dictionary).get("kind", "")) == "call":
				fn_name = "highest_cost"
				query_args = (hc_args[0] as Dictionary).get("args", [])
				query_kwargs = (hc_args[0] as Dictionary).get("kwargs", {})
	elif fn_name == "behind" and query_args.size() >= 2:
		fn_name = "behind_selected"
		query_args = query_args.slice(2)
	if not TARGET_MODES.has(fn_name):
		return false
	block["target_mode"] = fn_name
	block["side"] = "ANY"
	block["card_type"] = "UNIT"
	block["state"] = "EITHER"
	block["exclude_self"] = false
	block["exclude_emperor"] = false
	block["anchor_mode"] = "self"
	block["target_count"] = 1

	for arg in query_args:
		if not (arg is Dictionary):
			continue
		var a_dict: Dictionary = arg
		var a_kind: String = str(a_dict.get("kind", ""))
		if a_kind == "literal" and (a_dict.get("value") is int or a_dict.get("value") is float):
			block["target_count"] = maxi(1, int(a_dict.get("value", 1)))
		elif a_kind == "ident":
			var tok: String = str(a_dict.get("name", ""))
			if SIDES.has(tok):
				block["side"] = tok
			elif TYPES.has(tok):
				block["card_type"] = tok
			elif STATES.has(tok):
				block["state"] = tok
		elif a_kind == "call" and str(a_dict.get("name", "")) == "exclude":
			for ex_arg in a_dict.get("args", []):
				if ex_arg is Dictionary and str((ex_arg as Dictionary).get("kind", "")) == "ident":
					var ex_name: String = str((ex_arg as Dictionary).get("name", ""))
					if ex_name == "self":
						block["exclude_self"] = true
					elif ex_name == "EMPEROR":
						block["exclude_emperor"] = true
	if query_kwargs.has("from"):
		var from_str := expr_to_simple_str(query_kwargs["from"])
		if from_str == "selected":
			block["anchor_mode"] = "selected"
	block["card_id_filter"] = ""
	if query_kwargs.has("id"):
		block["card_id_filter"] = extract_str_literal(query_kwargs["id"], "")
	if query_kwargs.has("where"):
		var where_expr_str := expr_to_script_str(query_kwargs["where"])
		if where_expr_str == "has_taunt":
			block["where_preset"] = "has_taunt"
		elif where_expr_str == "has_artifact":
			block["where_preset"] = "has_artifact"
		elif where_expr_str == "has_deathrattle":
			block["where_preset"] = "has_deathrattle"
		elif where_expr_str == "atk <= allied_emperor.atk":
			block["where_preset"] = "atk_le_emperor"
		elif where_expr_str.begins_with("ap_cost <= "):
			block["where_preset"] = "ap_cost_le"
			block["where_value"] = int(where_expr_str.trim_prefix("ap_cost <= "))
		elif where_expr_str.begins_with("cost <= "):
			block["where_preset"] = "ap_cost_le"
			block["where_value"] = int(where_expr_str.trim_prefix("cost <= "))
		elif where_expr_str.begins_with("atk <= "):
			block["where_preset"] = "atk_le"
			block["where_value"] = int(where_expr_str.trim_prefix("atk <= "))
		elif where_expr_str.begins_with("atk == "):
			block["where_preset"] = "atk_eq"
			block["where_value"] = int(where_expr_str.trim_prefix("atk == "))
		elif where_expr_str.begins_with("atk >= "):
			block["where_preset"] = "atk_ge"
			block["where_value"] = int(where_expr_str.trim_prefix("atk >= "))
		elif where_expr_str.begins_with("distance(self, it) <= "):
			block["where_preset"] = "distance_le"
			block["where_value"] = int(where_expr_str.trim_prefix("distance(self, it) <= "))
	return true


static func decode_condition_ast(cond_node: Variant, target_var: String, custom_flag: Array, local_vars: Array = []) -> Array:
	if not (cond_node is Dictionary):
		custom_flag[0] = true
		return []
	var node: Dictionary = cond_node
	var kind: String = str(node.get("kind", ""))
	if kind == "binary" and str(node.get("op", "")) in ["and", "or"]:
		var op: String = str(node.get("op", "and"))
		# Special single preset: attacker.is_face_up and attacker.atk < self.atk
		if op == "and" and expr_to_simple_str(node.get("left")) == "attacker.is_face_up" and expr_to_simple_str(node.get("right")) == "attacker.atk < self.atk":
			return [{"joiner": "and", "preset": "attacker_atk_lt_self", "value": 0}]
		var left_conds := decode_condition_ast(node.get("left"), target_var, custom_flag, local_vars)
		var right_conds := decode_condition_ast(node.get("right"), target_var, custom_flag, local_vars)
		if not right_conds.is_empty():
			right_conds[0]["joiner"] = op
		left_conds.append_array(right_conds)
		return left_conds

	var expr_str := expr_to_simple_str(node)
	if expr_str == target_var or expr_str == "target":
		return [{"joiner": "and", "preset": "target_exists", "value": 0}]
	if kind == "ident" and local_vars.has(expr_str):
		return [{"joiner": "and", "preset": "var_exists", "value": 0, "var_name": expr_str}]
	if expr_str == "allied_emperor.is_injured":
		return [{"joiner": "and", "preset": "emperor_injured", "value": 0}]
	if expr_str == "self.is_injured":
		return [{"joiner": "and", "preset": "self_injured", "value": 0}]
	if expr_str == "is_retaliation":
		return [{"joiner": "and", "preset": "is_retaliation", "value": 0}]
	if expr_str == "not is_retaliation":
		return [{"joiner": "and", "preset": "not_retaliation", "value": 0}]
	if expr_str == "is_combat_damage":
		return [{"joiner": "and", "preset": "is_combat_damage", "value": 0}]
	if expr_str == "is_ally_turn":
		return [{"joiner": "and", "preset": "is_ally_turn", "value": 0}]
	if expr_str == "is_enemy_turn":
		return [{"joiner": "and", "preset": "is_enemy_turn", "value": 0}]
	if expr_str == ("%s.is_injured" % target_var) or expr_str == "target.is_injured":
		return [{"joiner": "and", "preset": "target_injured", "value": 0}]
	if expr_str == ("%s.is_enemy" % target_var) or expr_str == "target.is_enemy":
		return [{"joiner": "and", "preset": "target_is_enemy", "value": 0}]
	if expr_str == ("not %s.is_alive" % target_var) or expr_str == "not target.is_alive":
		return [{"joiner": "and", "preset": "target_died", "value": 0}]
	if expr_str == ("%s.has_curse" % target_var) or expr_str == "target.has_curse":
		return [{"joiner": "and", "preset": "target_has_curse", "value": 0}]
	if expr_str == ("not %s.has_curse" % target_var) or expr_str == "not target.has_curse":
		return [{"joiner": "and", "preset": "target_no_curse", "value": 0}]
	if expr_str == ("%s.has_negative_status" % target_var) or expr_str == "target.has_negative_status" or expr_str == ("%s.has_debuff" % target_var) or expr_str == "target.has_debuff":
		return [{"joiner": "and", "preset": "target_has_status", "value": 0}]
	if expr_str == ("not %s.has_negative_status" % target_var) or expr_str == "not target.has_negative_status" or expr_str == ("not %s.has_debuff" % target_var) or expr_str == "not target.has_debuff":
		return [{"joiner": "and", "preset": "target_no_status", "value": 0}]
	if kind == "call" and str(node.get("name", "")) == "has_any_status":
		return [{"joiner": "and", "preset": "target_has_status", "value": 0}]
	if kind == "call" and str(node.get("name", "")) == "has_status":
		var hs_args: Array = node.get("args", [])
		if hs_args.size() >= 2 and hs_args[1] is Dictionary:
			var st_key: String = str((hs_args[1] as Dictionary).get("name", "PARALYZED"))
			return [{"joiner": "and", "preset": "target_has_specific_status", "value": 0, "status": st_key}]
	if kind == "unary" and str(node.get("op", "")) == "not":
		var inner_op: Variant = node.get("operand")
		if inner_op is Dictionary and str((inner_op as Dictionary).get("kind", "")) == "call" and str((inner_op as Dictionary).get("name", "")) == "has_any_status":
			return [{"joiner": "and", "preset": "target_no_status", "value": 0}]
		if inner_op is Dictionary and str((inner_op as Dictionary).get("kind", "")) == "call" and str((inner_op as Dictionary).get("name", "")) == "has_status":
			var nhs_args: Array = (inner_op as Dictionary).get("args", [])
			if nhs_args.size() >= 2 and nhs_args[1] is Dictionary:
				var nst_key: String = str((nhs_args[1] as Dictionary).get("name", "PARALYZED"))
				return [{"joiner": "and", "preset": "target_no_specific_status", "value": 0, "status": nst_key}]
	if kind == "call" and str(node.get("name", "")) == "exists":
		var ex_kwargs: Dictionary = node.get("kwargs", {})
		var id_kw: Variant = ex_kwargs.get("id", ex_kwargs.get("name", null))
		if id_kw != null:
			var lookup_id := extract_str_literal(id_kw, "Demon")
			var is_enemy_lookup := false
			for ex_a in node.get("args", []):
				if ex_a is Dictionary and str((ex_a as Dictionary).get("kind", "")) == "ident" and str((ex_a as Dictionary).get("name", "")) == "ENEMY":
					is_enemy_lookup = true
			return [{"joiner": "and", "preset": "enemy_card_id_exists" if is_enemy_lookup else "ally_card_id_exists", "value": 0, "card_id": lookup_id}]
		return [{"joiner": "and", "preset": "ally_injured_exists", "value": 0}]
	if kind == "binary":
		var lhs := expr_to_simple_str(node.get("left"))
		var op := str(node.get("op", ""))
		var rhs_node: Variant = node.get("right")
		if op == "<=" and (lhs == ("%s.cost" % target_var) or lhs == ("%s.ap_cost" % target_var) or lhs == "target.cost" or lhs == "target.ap_cost"):
			var rhs_str := expr_to_simple_str(rhs_node)
			if rhs_str in ["self.cost", "self.ap_cost"]:
				return [{"joiner": "and", "preset": "target_cost_le_self", "value": 0}]
		if op == ">=" and node.get("left") is Dictionary and str((node.get("left") as Dictionary).get("kind", "")) == "call":
			var left_call_str := expr_to_script_str(node.get("left"))
			if left_call_str == "count(ALLY, HERO, FACE_UP)" and rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "literal":
				return [{"joiner": "and", "preset": "ally_hero_count_ge", "value": int((rhs_node as Dictionary).get("value", 3))}]
			if left_call_str == "count(ALLY, HERO, FACE_UP, exclude(self))" and rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "literal":
				return [{"joiner": "and", "preset": "ally_other_hero_count_ge", "value": int((rhs_node as Dictionary).get("value", 3))}]
		if op == ">" and lhs == "removed_count" and rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "literal" and int((rhs_node as Dictionary).get("value", 0)) == 0:
			return [{"joiner": "and", "preset": "removed_count_gt_0", "value": 0}]
		if op == ">" and local_vars.has(lhs) and rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "literal" and int((rhs_node as Dictionary).get("value", 0)) == 0:
			return [{"joiner": "and", "preset": "var_gt_0", "value": 0, "var_name": lhs}]
		if rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "literal":
			var raw_rhs: Variant = (rhs_node as Dictionary).get("value", 0)
			if raw_rhs is String and op == "==" and str(raw_rhs) == "HERO":
				if lhs == "selected.card_type":
					return [{"joiner": "and", "preset": "selected_is_hero", "value": 0}]
				if lhs == "attacker.card_type":
					return [{"joiner": "and", "preset": "attacker_is_hero", "value": 0}]
				if lhs == "trigger_unit.card_type":
					return [{"joiner": "and", "preset": "trigger_unit_is_hero", "value": 0}]
				if lhs == ("%s.card_type" % target_var) or lhs == "target.card_type":
					return [{"joiner": "and", "preset": "target_is_hero", "value": 0}]
			if raw_rhs is String and op == "==" and str(raw_rhs) == "EMPEROR" and lhs == "selected.card_type":
				return [{"joiner": "and", "preset": "selected_is_emperor", "value": 0}]
			if raw_rhs is String and op == "==" and (lhs == ("%s.id" % target_var) or lhs == "target.id" or lhs == ("%s.name" % target_var) or lhs == "target.name"):
				return [{"joiner": "and", "preset": "target_card_id_eq", "value": 0, "card_id": str(raw_rhs)}]
			var num_val: int = int(raw_rhs)
			if lhs == "allied_emperor.hp" and op == "<=":
				return [{"joiner": "and", "preset": "emperor_hp_le", "value": num_val}]
			if (lhs == ("%s.hp" % target_var) or lhs == "target.hp") and op == "==":
				return [{"joiner": "and", "preset": "target_hp_eq", "value": num_val}]
			if (lhs == ("%s.atk" % target_var) or lhs == "target.atk") and op == "<=":
				return [{"joiner": "and", "preset": "target_atk_le", "value": num_val}]
			if (lhs == ("%s.atk" % target_var) or lhs == "target.atk") and op == ">":
				return [{"joiner": "and", "preset": "target_atk_gt", "value": num_val}]
		if rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "ident" and op == "==":
			var rhs_ident: String = str((rhs_node as Dictionary).get("name", ""))
			if GameConstants.StatusType.has(rhs_ident) and lhs in ["incoming_status", "status", "event_status", "lost_status"]:
				return [{"joiner": "and", "preset": "event_status_eq", "value": 0, "status": rhs_ident, "status_var": lhs}]
	custom_flag[0] = true
	return []


static func decode_action_list_ast(stmts: Array, target_var: String, custom_flag: Array, local_vars: Array = []) -> Array:
	var result: Array = []
	for stmt in stmts:
		if not (stmt is Dictionary):
			continue
		var s_dict: Dictionary = stmt
		var kind: String = str(s_dict.get("kind", ""))
		match kind:
			"pass":
				continue
			"assign":
				var assign_name: String = str(s_dict.get("name", ""))
				if not assign_name.is_empty() and not local_vars.has(assign_name):
					local_vars.append(assign_name)
				result.append({
					"type": "assign_var",
					"var_name": assign_name,
					"expr_str": expr_to_script_str(s_dict.get("expr")),
				})
			"repeat":
				result.append({
					"type": "repeat_block",
					"count_expr": expr_to_script_str(s_dict.get("count")),
					"actions": decode_action_list_ast(s_dict.get("body", []), target_var, custom_flag, local_vars),
				})
			"while":
				result.append({
					"type": "while_block",
					"cond_expr": expr_to_script_str(s_dict.get("cond")),
					"actions": decode_action_list_ast(s_dict.get("body", []), target_var, custom_flag, local_vars),
				})
			"if":
				var sub_conds := decode_condition_ast(s_dict.get("cond"), target_var, custom_flag, local_vars)
				result.append({
					"type": "nested_if",
					"conditions": sub_conds,
					"actions": decode_action_list_ast(s_dict.get("then", []), target_var, custom_flag, local_vars),
					"else_actions": decode_action_list_ast(s_dict.get("else", []), target_var, custom_flag, local_vars),
				})
			"match":
				var subj_str := expr_to_simple_str(s_dict.get("subject"))
				var normalized_subj := "target." + subj_str.substr(subj_str.find(".") + 1) if subj_str.contains(".") else subj_str
				var cases_out: Array = []
				for arm in s_dict.get("cases", []):
					if arm is Dictionary:
						var arm_dict: Dictionary = arm
						cases_out.append({
							"value": expr_to_simple_str(arm_dict.get("value")),
							"actions": decode_action_list_ast(arm_dict.get("body", []), target_var, custom_flag, local_vars),
						})
				result.append({
					"type": "match",
					"subject": normalized_subj,
					"cases": cases_out,
					"default_actions": decode_action_list_ast(s_dict.get("default", []), target_var, custom_flag, local_vars),
				})
			"delayed":
				var delay_event: String = str(s_dict.get("event", "turn_start"))
				var delay_turns: int = int(s_dict.get("turns", 1))
				var delay_mode := "on_next_turn_start"
				if delay_event == "turn_end":
					delay_mode = "on_this_turn_end" if delay_turns <= 0 else "on_next_turn_end"
				result.append({
					"type": "delayed_block",
					"delayed_mode": delay_mode,
					"actions": decode_action_list_ast(s_dict.get("body", []), target_var, custom_flag, local_vars),
				})
			"call":
				var call_node: Variant = s_dict.get("expr")
				var decoded_act := decode_call_action_ast(call_node, target_var, custom_flag, local_vars)
				if not decoded_act.is_empty():
					result.append(decoded_act)
			_:
				custom_flag[0] = true
	return result


static func decode_value_expr(expr_node: Variant, fallback_value: int, custom_flag: Array) -> Dictionary:
	var result := {"fixed": fallback_value, "expr": "", "offset": 0}
	if not (expr_node is Dictionary):
		custom_flag[0] = true
		return result
	var node: Dictionary = expr_node
	var kind: String = str(node.get("kind", ""))
	if kind == "literal" and (node.get("value") is int or node.get("value") is float):
		result["fixed"] = int(node.get("value", fallback_value))
		return result
	if kind == "unary" and str(node.get("op", "")) == "-":
		result["fixed"] = -extract_int_literal(node.get("operand"), fallback_value, custom_flag)
		return result
	if kind == "member" or kind == "ident":
		var member_expr := expr_to_simple_str(node)
		if member_expr == "incoming_damage":
			member_expr = "damage_taken"
		result["expr"] = member_expr
		return result
	if kind == "call" and str(node.get("name", "")) in ["count", "min", "max", "distance"]:
		result["expr"] = expr_to_script_str(node)
		return result
	if kind == "binary" and str(node.get("op", "")) == "*":
		result["expr"] = expr_to_script_str(node)
		return result
	if kind == "binary" and str(node.get("op", "")) == "+":
		var left_node: Variant = node.get("left")
		var right_node: Variant = node.get("right")
		if left_node is Dictionary and str((left_node as Dictionary).get("kind", "")) == "literal" and right_node is Dictionary:
			var right_kind: String = str((right_node as Dictionary).get("kind", ""))
			if right_kind == "member" or right_kind == "ident":
				result["offset"] = int((left_node as Dictionary).get("value", 0))
				result["expr"] = expr_to_script_str(right_node)
				return result
			if right_kind == "call" and str((right_node as Dictionary).get("name", "")) == "count":
				result["offset"] = int((left_node as Dictionary).get("value", 0))
				result["expr"] = expr_to_script_str(right_node)
				return result
	custom_flag[0] = true
	return result


static func call_to_script_str(node: Variant) -> String:
	if not (node is Dictionary):
		return str(node)
	var dict_node: Dictionary = node
	if str(dict_node.get("kind", "")) != "call":
		return expr_to_simple_str(dict_node)
	var parts: Array[String] = []
	for arg in dict_node.get("args", []):
		parts.append(call_to_script_str(arg))
	var kwargs: Dictionary = dict_node.get("kwargs", {})
	for kw_key in kwargs.keys():
		parts.append("%s=%s" % [str(kw_key), call_to_script_str(kwargs[kw_key])])
	return "%s(%s)" % [str(dict_node.get("name", "")), ", ".join(parts)]


static func decode_call_action_ast(call_node: Variant, target_var: String, custom_flag: Array, local_vars: Array = []) -> Dictionary:
	if not (call_node is Dictionary) or str((call_node as Dictionary).get("kind", "")) != "call":
		custom_flag[0] = true
		return {}
	var node: Dictionary = call_node
	var fn_name: String = str(node.get("name", ""))
	if not ACTION_TYPES.has(fn_name):
		custom_flag[0] = true
		return {}
	var act := create_default_action(fn_name)
	var args: Array = node.get("args", [])
	var kwargs: Dictionary = node.get("kwargs", {})

	if fn_name == "draw":
		if not args.is_empty():
			var decoded_draw := decode_value_expr(args[0], 1, custom_flag)
			act["amount"] = decoded_draw["fixed"]
			act["amount_expr"] = decoded_draw["expr"]
			act["amount_offset"] = decoded_draw["offset"]
		if kwargs.has("status"):
			act["status_filter"] = expr_to_simple_str(kwargs["status"])
		return act
	if fn_name == "gain_ap":
		if not args.is_empty():
			var decoded_ap := decode_value_expr(args[0], 1, custom_flag)
			act["amount"] = decoded_ap["fixed"]
			act["amount_expr"] = decoded_ap["expr"]
			act["amount_offset"] = decoded_ap["offset"]
		return act
	if fn_name == "summon_random_hero":
		if not args.is_empty():
			var decoded_count := decode_value_expr(args[0], 1, custom_flag)
			act["amount"] = decoded_count["fixed"]
			act["amount_expr"] = decoded_count["expr"]
			act["amount_offset"] = decoded_count["offset"]
		return act
	if fn_name in ["set_hero_lock", "spell_lock"]:
		return act
	if fn_name == "buff_card_permanent":
		if not args.is_empty():
			act["text"] = extract_str_literal(args[0], "Yo Kotsu")
		if kwargs.has("atk"):
			var decoded_atk := decode_value_expr(kwargs["atk"], 0, custom_flag)
			act["amount"] = decoded_atk["fixed"]
			act["amount_expr"] = decoded_atk["expr"]
			act["amount_offset"] = decoded_atk["offset"]
		else:
			act["amount"] = 0
		if kwargs.has("hp"):
			var decoded_hp := decode_value_expr(kwargs["hp"], 0, custom_flag)
			act["secondary"] = decoded_hp["fixed"]
			act["secondary_expr"] = decoded_hp["expr"]
			act["secondary_offset"] = decoded_hp["offset"]
		else:
			act["secondary"] = 0
		return act
	if fn_name in ["advance_curse_queue", "discard", "reduce_random_hand_cost"]:
		if not args.is_empty():
			act["amount"] = extract_int_literal(args[0], 1, custom_flag)
		return act
	if fn_name == "cost_aura":
		act["status_filter"] = "ANY"
		act["text"] = "HERO"
		act["amount"] = 1
		for ca_arg in args:
			if ca_arg is Dictionary and str((ca_arg as Dictionary).get("kind", "")) == "ident":
				var ca_tag: String = str((ca_arg as Dictionary).get("name", ""))
				if SIDES.has(ca_tag):
					act["status_filter"] = ca_tag
				else:
					act["text"] = ca_tag
			else:
				act["amount"] = extract_int_literal(ca_arg, 1, custom_flag)
		return act
	if fn_name in ["add_to_hand", "add_to_deck"]:
		if not args.is_empty():
			var first_arg: Variant = args[0]
			if first_arg is Dictionary and str((first_arg as Dictionary).get("kind", "")) == "member" and expr_to_simple_str(first_arg).ends_with(".name"):
				act["use_target_name"] = true
			else:
				act["text"] = extract_str_literal(first_arg, "Demon")
		if kwargs.has("count"):
			act["amount"] = extract_int_literal(kwargs["count"], 1, custom_flag)
		if kwargs.has("cost_delta"):
			act["cost_delta"] = extract_int_literal(kwargs["cost_delta"], 0, custom_flag)
		return act
	if fn_name == "negate_damage":
		return act
	if fn_name == "summon_from_deck":
		if not args.is_empty():
			act["text"] = extract_str_literal(args[0], "Demon")
		return act
	if fn_name == "summon":
		act["amount"] = 0
		act["secondary"] = 0
		if not args.is_empty():
			act["text"] = extract_str_literal(args[0], "Demon")
		if kwargs.has("atk"):
			var decoded_sum_atk := decode_value_expr(kwargs["atk"], 0, custom_flag)
			act["amount"] = decoded_sum_atk["fixed"]
			act["amount_expr"] = decoded_sum_atk["expr"]
			act["amount_offset"] = decoded_sum_atk["offset"]
		if kwargs.has("hp"):
			var decoded_sum_hp := decode_value_expr(kwargs["hp"], 0, custom_flag)
			act["secondary"] = decoded_sum_hp["fixed"]
			act["secondary_expr"] = decoded_sum_hp["expr"]
			act["secondary_offset"] = decoded_sum_hp["offset"]
		if kwargs.has("count"):
			act["summon_count"] = extract_int_literal(kwargs["count"], 1, custom_flag)
		if kwargs.has("adjacent_emperor"):
			act["adjacent_emperor"] = (expr_to_simple_str(kwargs["adjacent_emperor"]) == "true")
		if kwargs.has("slot"):
			act["slot_var"] = expr_to_script_str(kwargs["slot"])
		if kwargs.has("random"):
			act["random_slot"] = (expr_to_simple_str(kwargs["random"]) == "true")
		return act

	# First arg is target for all remaining actions (special 2-unit actions: swap_stats, swap_teams, copy_deathrattle, destroy_and_move)
	if fn_name in ["swap_stats", "swap_teams", "copy_deathrattle", "destroy_and_move"] and args.size() >= 2 and expr_to_simple_str(args[0]) == "self":
		act["use_target_name"] = true
		var second_str := expr_to_simple_str(args[1])
		if second_str != target_var and second_str != "target":
			act["target_override"] = second_str
		return act
	if not args.is_empty():
		var first_target_node: Variant = args[0]
		var target_call_str := expr_to_script_str(first_target_node)
		var target_str := expr_to_simple_str(first_target_node)
		var is_query_call := first_target_node is Dictionary and str((first_target_node as Dictionary).get("kind", "")) == "call" and str((first_target_node as Dictionary).get("name", "")) in ["all", "random_one", "random_n", "select_one", "select_n", "adjacent", "around", "within"]
		if is_query_call:
			act["target_override"] = target_call_str
		elif target_str != target_var and (target_str in ["self", "allied_emperor", "enemy_emperor", "attacker", "trigger_source", "selected"] or local_vars.has(target_str)):
			act["target_override"] = target_str
		elif target_str != target_var and target_str != "target" and target_str != "targets":
			custom_flag[0] = true

	match fn_name:
		"damage", "heal", "clamp_hp", "reduce_next_spell_cost", "extend_artifact", "set_hp":
			if args.size() >= 2:
				var decoded_amount := decode_value_expr(args[1], 1, custom_flag)
				act["amount"] = decoded_amount["fixed"]
				act["amount_expr"] = decoded_amount["expr"]
				act["amount_offset"] = decoded_amount["offset"]
			if fn_name == "set_hp":
				act["advance"] = (expr_to_simple_str(kwargs["raise_max"]) == "true") if kwargs.has("raise_max") else false
		"grant_deathrattle":
			if args.size() >= 2:
				act["text"] = extract_str_literal(args[1], "Yo Kotsu")
		"duplicate":
			act["advance"] = (expr_to_simple_str(kwargs["around"]) == "true") if kwargs.has("around") else false
		"split_damage":
			if args.size() >= 2:
				act["amount"] = extract_int_literal(args[1], 1, custom_flag)
			act["advance"] = (expr_to_simple_str(kwargs["apply_lp_curse"]) == "true") if kwargs.has("apply_lp_curse") else false
		"buff":
			if kwargs.has("atk"):
				var decoded_atk := decode_value_expr(kwargs["atk"], 0, custom_flag)
				act["amount"] = decoded_atk["fixed"]
				act["amount_expr"] = decoded_atk["expr"]
				act["amount_offset"] = decoded_atk["offset"]
			else:
				act["amount"] = 0
			if kwargs.has("hp"):
				var decoded_hp := decode_value_expr(kwargs["hp"], 0, custom_flag)
				act["secondary"] = decoded_hp["fixed"]
				act["secondary_expr"] = decoded_hp["expr"]
				act["secondary_offset"] = decoded_hp["offset"]
			else:
				act["secondary"] = 0
			if kwargs.has("duration"):
				act["duration"] = expr_to_simple_str(kwargs["duration"])
		"apply_lp_curse":
			act["amount"] = extract_int_literal(args[1], 0, custom_flag) if args.size() >= 2 else 0
			act["advance"] = (expr_to_simple_str(args[2]) != "false") if args.size() >= 3 else true
			if kwargs.has("duration"):
				act["duration"] = expr_to_simple_str(kwargs["duration"])
			if kwargs.has("times"):
				act["times_expr"] = expr_to_simple_str(kwargs["times"])
		"apply_status", "remove_status":
			if args.size() >= 2:
				act["status"] = expr_to_simple_str(args[1])
			if kwargs.has("duration"):
				act["duration"] = expr_to_simple_str(kwargs["duration"])
			if kwargs.has("chance"):
				act["chance"] = extract_int_literal(kwargs["chance"], 100, custom_flag)
		"set_range":
			act["amount"] = extract_int_literal(kwargs["move"], 0, custom_flag) if kwargs.has("move") else 0
			act["secondary"] = extract_int_literal(kwargs["attack"], 0, custom_flag) if kwargs.has("attack") else 0
		"transform":
			if args.size() >= 2:
				if args[1] is Dictionary and str((args[1] as Dictionary).get("kind", "")) == "member" and expr_to_simple_str(args[1]).ends_with(".id"):
					act["use_target_name"] = true
				else:
					act["text"] = extract_str_literal(args[1], "Demon")
			if kwargs.has("atk"):
				act["amount"] = extract_int_literal(kwargs["atk"], 1, custom_flag)
			if kwargs.has("hp"):
				act["secondary"] = extract_int_literal(kwargs["hp"], 0, custom_flag)
		"equip_artifact":
			act["amount"] = 0
			act["secondary"] = 0
			if args.size() >= 2:
				act["text"] = extract_str_literal(args[1], "Demon")
			if kwargs.has("atk"):
				act["amount"] = extract_int_literal(kwargs["atk"], 0, custom_flag)
			if kwargs.has("hp"):
				act["secondary"] = extract_int_literal(kwargs["hp"], 0, custom_flag)
		"teleport_random":
			act["text"] = extract_str_literal(kwargs["leave_token"], "") if kwargs.has("leave_token") else ""
			act["advance"] = (expr_to_simple_str(kwargs["transfer_status"]) == "true") if kwargs.has("transfer_status") else false
		"force_attack":
			act["attack_target"] = expr_to_simple_str(args[1]) if args.size() >= 2 else "self"
		"refresh_actions":
			act["refresh_move"] = (expr_to_simple_str(kwargs["move"]) != "false") if kwargs.has("move") else true
			act["refresh_attack"] = (expr_to_simple_str(kwargs["attack"]) != "false") if kwargs.has("attack") else true
		"redirect_damage":
			act["protector"] = expr_to_simple_str(args[1]) if args.size() >= 2 else "self"
			if kwargs.has("duration"):
				act["duration"] = expr_to_simple_str(kwargs["duration"])
		"flip_up":
			act["advance"] = (expr_to_simple_str(kwargs["silent"]) == "true") if kwargs.has("silent") else false
	return act


static func extract_int_literal(node: Variant, fallback: int, custom_flag: Array) -> int:
	if node is Dictionary:
		var d: Dictionary = node
		if str(d.get("kind", "")) == "literal" and (d.get("value") is int or d.get("value") is float):
			return int(d.get("value", fallback))
		if str(d.get("kind", "")) == "unary" and str(d.get("op", "")) == "-":
			return -extract_int_literal(d.get("operand"), fallback, custom_flag)
	custom_flag[0] = true
	return fallback


static func extract_str_literal(node: Variant, fallback: String) -> String:
	if node is Dictionary and str((node as Dictionary).get("kind", "")) == "literal":
		return str((node as Dictionary).get("value", fallback))
	return fallback


static func expr_to_simple_str(node: Variant) -> String:
	if not (node is Dictionary):
		return str(node)
	var d: Dictionary = node
	match str(d.get("kind", "")):
		"literal":
			return str(d.get("value", ""))
		"ident":
			return str(d.get("name", ""))
		"member":
			return "%s.%s" % [expr_to_simple_str(d.get("object")), str(d.get("property", ""))]
		"unary":
			var op: String = str(d.get("op", ""))
			return ("%s %s" % [op, expr_to_simple_str(d.get("operand"))]) if op == "not" else ("%s%s" % [op, expr_to_simple_str(d.get("operand"))])
		"binary":
			return "%s %s %s" % [expr_to_simple_str(d.get("left")), str(d.get("op", "")), expr_to_simple_str(d.get("right"))]
		"call":
			return "%s(...)" % str(d.get("name", ""))
	return ""


static func expr_to_script_str(node: Variant) -> String:
	if not (node is Dictionary):
		return str(node)
	var d: Dictionary = node
	match str(d.get("kind", "")):
		"literal":
			var val: Variant = d.get("value", "")
			if val is String:
				return "\"%s\"" % str(val).replace("\"", "")
			if val is bool:
				return "true" if bool(val) else "false"
			return str(val)
		"ident":
			return str(d.get("name", ""))
		"member":
			return "%s.%s" % [expr_to_script_str(d.get("object")), str(d.get("property", ""))]
		"unary":
			var op: String = str(d.get("op", ""))
			return ("%s %s" % [op, expr_to_script_str(d.get("operand"))]) if op == "not" else ("%s%s" % [op, expr_to_script_str(d.get("operand"))])
		"binary":
			return "%s %s %s" % [expr_to_script_str(d.get("left")), str(d.get("op", "")), expr_to_script_str(d.get("right"))]
		"call":
			var parts: Array[String] = []
			for arg in d.get("args", []):
				parts.append(expr_to_script_str(arg))
			var kwargs: Dictionary = d.get("kwargs", {})
			for kw_key in kwargs.keys():
				parts.append("%s=%s" % [str(kw_key), expr_to_script_str(kwargs[kw_key])])
			return "%s(%s)" % [str(d.get("name", "")), ", ".join(parts)]
	return ""
