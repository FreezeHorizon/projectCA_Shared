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
]

const TARGET_MODES: Array[String] = [
	"select_one",
	"select_n",
	"random_one",
	"random_n",
	"all",
	"around",
	"random_around",
	"adjacent",
	"self",
	"allied_emperor",
	"enemy_emperor",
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
	{"id": "event_status_eq", "label": "Event Status is", "has_value": false, "has_status": true, "default_value": 0},
	{"id": "self_injured", "label": "Self is Injured", "has_value": false, "default_value": 0},
	{"id": "attacker_atk_lt_self", "label": "Attacker ATK < Self ATK", "has_value": false, "default_value": 0},
	{"id": "is_retaliation", "label": "Damage is Retaliation", "has_value": false, "default_value": 0},
	{"id": "ally_injured_exists", "label": "Any Injured Ally Exists", "has_value": false, "default_value": 0},
	{"id": "ally_card_id_exists", "label": "Allied Card Exists (ID)", "has_value": false, "has_card_id": true, "default_value": 0, "default_card_id": "Demon"},
	{"id": "enemy_card_id_exists", "label": "Enemy Card Exists (ID)", "has_value": false, "has_card_id": true, "default_value": 0, "default_card_id": "Demon"},
	{"id": "target_card_id_eq", "label": "Target Card ID ==", "has_value": false, "has_card_id": true, "default_value": 0, "default_card_id": "Demon"},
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
	"summon",
	"transform",
	"force_attack",
	"refresh_actions",
	"equip_artifact",
	"unequip_artifact",
	"clamp_hp",
	"redirect_damage",
	"negate_damage",
	"set_range",
	"draw",
	"gain_ap",
	"add_to_hand",
	"add_to_deck",
	"set_face_down",
	"flip_up",
	"peek",
	"banish",
	"return_to_hand",
	"discard",
]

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
		"amount": 0 if action_type == "apply_lp_curse" else 1,
		"secondary": 1,
		"status": "TAUNT",
		"advance": false if action_type == "flip_up" else true,
		"duration": "PERMANENT",
		"text": "Demon",
		"chance": 100,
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
	can_retaliate: bool = true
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
		var filter_str: String = ", ".join(PackedStringArray(watch_filters)) if not watch_filters.is_empty() else "self"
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
	var is_list_mode: bool = target_mode in ["all", "around", "adjacent", "select_n", "random_n"]
	var target_var := "target"
	var indent := "    "
	var use_for_loop := is_list_mode and (not conditions.is_empty() or actions_require_unit_loop(actions))

	if target_mode == "self":
		target_var = "self"
	elif target_mode == "allied_emperor":
		target_var = "allied_emperor"
	elif target_mode == "enemy_emperor":
		target_var = "enemy_emperor"
	else:
		var query_expr := build_target_query(block)
		if use_for_loop:
			lines.append("    for target in %s:" % query_expr)
			indent = "        "
		else:
			lines.append("    target = %s" % query_expr)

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
	if mode in ["select_n", "random_n", "around", "random_around"]:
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
	if mode == "random_around":
		return "random_one(around(%s))" % ", ".join(args)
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
		var expr := condition_preset_to_expr(preset, val, target_var, card_id, status_name, status_var)
		if idx == 0:
			parts.append(expr)
		else:
			var joiner: String = str(cond.get("joiner", "and"))
			if joiner != "or":
				joiner = "and"
			parts.append("%s %s" % [joiner, expr])
	return " ".join(parts)


static func condition_preset_to_expr(preset: String, val: int, target_var: String, card_id: String = "Demon", status_name: String = "PARALYZED", status_var: String = "incoming_status") -> String:
	var safe_id := card_id.replace("\"", "")
	match preset:
		"emperor_hp_le":
			return "allied_emperor.hp <= %d" % val
		"emperor_injured":
			return "allied_emperor.is_injured"
		"target_injured":
			return "%s.is_injured" % target_var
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
		"ally_injured_exists":
			return "exists(ALLY, HERO, FACE_UP, INJURED)"
		"ally_card_id_exists":
			return "exists(ALLY, UNIT, FACE_UP, id=\"%s\")" % safe_id
		"enemy_card_id_exists":
			return "exists(ENEMY, UNIT, FACE_UP, id=\"%s\")" % safe_id
		"target_card_id_eq":
			return "%s.id == \"%s\"" % [target_var, safe_id]
		_:
			return "%s.is_injured" % target_var


static func build_action_line(action_dict: Dictionary, target_var: String) -> String:
	var act_type: String = str(action_dict.get("type", "damage"))
	var override_target: String = str(action_dict.get("target_override", ""))
	var effective_target: String = override_target if not override_target.is_empty() else target_var
	var amount: int = int(action_dict.get("amount", 1))
	var secondary: int = int(action_dict.get("secondary", 1))
	var status_name: String = str(action_dict.get("status", "TAUNT"))
	var dur_name: String = str(action_dict.get("duration", "PERMANENT"))
	var text_val: String = str(action_dict.get("text", "Demon")).replace("\"", "")
	var chance_val: int = clampi(int(action_dict.get("chance", 100)), 0, 100)

	match act_type:
		"damage":
			var dmg_expr := str(action_dict.get("amount_expr", ""))
			return "damage(%s, %s)" % [effective_target, dmg_expr if not dmg_expr.is_empty() else str(amount)]
		"heal":
			var heal_expr := str(action_dict.get("amount_expr", ""))
			return "heal(%s, %s)" % [effective_target, heal_expr if not heal_expr.is_empty() else str(amount)]
		"buff":
			if dur_name != "PERMANENT":
				return "buff(%s, atk=%d, hp=%d, duration=%s)" % [effective_target, amount, secondary, dur_name]
			return "buff(%s, atk=%d, hp=%d)" % [effective_target, amount, secondary]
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
			return "apply_lp_curse(%s, %d, %s)" % [effective_target, amount, "true" if should_advance else "false"]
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
			return "swap_stats(%s)" % effective_target
		"summon":
			if amount > 0 or secondary > 0:
				return "summon(\"%s\", atk=%d, hp=%d)" % [text_val, amount, secondary]
			return "summon(\"%s\")" % text_val
		"transform":
			if amount > 0 or secondary > 0:
				return "transform(%s, \"%s\", atk=%d, hp=%d)" % [effective_target, text_val, amount, secondary]
			return "transform(%s, \"%s\")" % [effective_target, text_val]
		"force_attack":
			return "force_attack(%s, self)" % effective_target
		"refresh_actions":
			return "refresh_actions(%s, move=true, attack=true)" % effective_target
		"equip_artifact":
			return "equip_artifact(%s, \"%s\", atk=%d, hp=%d)" % [effective_target, text_val, amount, secondary]
		"unequip_artifact":
			return "unequip_artifact(%s)" % effective_target
		"clamp_hp":
			return "clamp_hp(%s, %d)" % [effective_target, maxi(1, amount)]
		"redirect_damage":
			if dur_name != "PERMANENT":
				return "redirect_damage(%s, self, duration=%s)" % [effective_target, dur_name]
			return "redirect_damage(%s, self)" % effective_target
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
			return "draw(%d)" % maxi(1, amount)
		"gain_ap":
			return "gain_ap(%d)" % maxi(1, amount)
		"add_to_hand":
			return "add_to_hand(\"%s\", count=%d)" % [text_val, maxi(1, amount)]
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
			blocks.append(decode_scripted_effect_to_block(card_effect.trigger, scripted_act.statements, scripted_act.source_script, scripted_act.watch_filters, scripted_act.event_bindings))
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


static func decode_scripted_effect_to_block(trigger: GameConstants.EffectTrigger, statements: Array, raw_source: String = "", watch_filters: Array = [], event_bindings: Array = []) -> Dictionary:
	var block := create_default_block()
	block["trigger"] = trigger_enum_to_name(trigger)
	block["watch_filters"] = watch_filters.duplicate()
	block["event_bindings"] = event_bindings.duplicate()
	block["target_mode"] = "self"
	block["exclude_self"] = false
	block["exclude_emperor"] = false
	block["conditions"] = []
	block["actions"] = []
	block["else_actions"] = []
	block["delayed"] = "NONE"

	var stmts: Array = statements.duplicate()
	var target_var := "self"
	if not event_bindings.is_empty():
		target_var = str(event_bindings[0])
	var custom_flag := [false]

	# Unwrap leading target assignment or `for target in <query>:`
	if not stmts.is_empty() and stmts[0] is Dictionary:
		var first_stmt: Dictionary = stmts[0]
		var first_kind: String = str(first_stmt.get("kind", ""))
		if first_kind == "assign" and str(first_stmt.get("name", "")) == "target":
			if parse_target_query_ast(first_stmt.get("expr"), block):
				target_var = "target"
				stmts.remove_at(0)
			else:
				custom_flag[0] = true
		elif first_kind == "for" and str(first_stmt.get("var", "")) == "target" and stmts.size() == 1:
			if parse_target_query_ast(first_stmt.get("iter"), block):
				target_var = "target"
				stmts = (first_stmt.get("body", []) as Array).duplicate()
			else:
				custom_flag[0] = true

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
		var parsed_conds := decode_condition_ast(if_stmt.get("cond"), target_var, custom_flag)
		if not parsed_conds.is_empty():
			block["conditions"] = parsed_conds
			block["actions"] = decode_action_list_ast(if_stmt.get("then", []), target_var, custom_flag)
			block["else_actions"] = decode_action_list_ast(if_stmt.get("else", []), target_var, custom_flag)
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
		block["actions"] = decode_action_list_ast(stmts, target_var, custom_flag)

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
	if fn_name == "random_one" and query_args.size() == 1 and query_args[0] is Dictionary:
		var inner_call: Dictionary = query_args[0]
		if str(inner_call.get("kind", "")) == "call" and str(inner_call.get("name", "")) == "around":
			fn_name = "random_around"
			query_args = inner_call.get("args", [])
	if not TARGET_MODES.has(fn_name):
		return false
	block["target_mode"] = fn_name
	block["side"] = "ANY"
	block["card_type"] = "UNIT"
	block["state"] = "EITHER"
	block["exclude_self"] = false
	block["exclude_emperor"] = false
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
	return true


static func decode_condition_ast(cond_node: Variant, target_var: String, custom_flag: Array) -> Array:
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
		var left_conds := decode_condition_ast(node.get("left"), target_var, custom_flag)
		var right_conds := decode_condition_ast(node.get("right"), target_var, custom_flag)
		if not right_conds.is_empty():
			right_conds[0]["joiner"] = op
		left_conds.append_array(right_conds)
		return left_conds

	var expr_str := expr_to_simple_str(node)
	if expr_str == "allied_emperor.is_injured":
		return [{"joiner": "and", "preset": "emperor_injured", "value": 0}]
	if expr_str == "self.is_injured":
		return [{"joiner": "and", "preset": "self_injured", "value": 0}]
	if expr_str == "is_retaliation":
		return [{"joiner": "and", "preset": "is_retaliation", "value": 0}]
	if expr_str == ("%s.is_injured" % target_var) or expr_str == "target.is_injured":
		return [{"joiner": "and", "preset": "target_injured", "value": 0}]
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
		if rhs_node is Dictionary and str((rhs_node as Dictionary).get("kind", "")) == "literal":
			var raw_rhs: Variant = (rhs_node as Dictionary).get("value", 0)
			if raw_rhs is String and op == "==" and (lhs == ("%s.id" % target_var) or lhs == "target.id" or lhs == ("%s.name" % target_var) or lhs == "target.name"):
				return [{"joiner": "and", "preset": "target_card_id_eq", "value": 0, "card_id": str(raw_rhs)}]
			var num_val: int = int(raw_rhs)
			if lhs == "allied_emperor.hp" and op == "<=":
				return [{"joiner": "and", "preset": "emperor_hp_le", "value": num_val}]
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


static func decode_action_list_ast(stmts: Array, target_var: String, custom_flag: Array) -> Array:
	var result: Array = []
	for stmt in stmts:
		if not (stmt is Dictionary):
			continue
		var s_dict: Dictionary = stmt
		var kind: String = str(s_dict.get("kind", ""))
		match kind:
			"pass":
				continue
			"if":
				var sub_conds := decode_condition_ast(s_dict.get("cond"), target_var, custom_flag)
				result.append({
					"type": "nested_if",
					"conditions": sub_conds,
					"actions": decode_action_list_ast(s_dict.get("then", []), target_var, custom_flag),
					"else_actions": decode_action_list_ast(s_dict.get("else", []), target_var, custom_flag),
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
							"actions": decode_action_list_ast(arm_dict.get("body", []), target_var, custom_flag),
						})
				result.append({
					"type": "match",
					"subject": normalized_subj,
					"cases": cases_out,
					"default_actions": decode_action_list_ast(s_dict.get("default", []), target_var, custom_flag),
				})
			"call":
				var call_node: Variant = s_dict.get("expr")
				var decoded_act := decode_call_action_ast(call_node, target_var, custom_flag)
				if not decoded_act.is_empty():
					result.append(decoded_act)
			_:
				custom_flag[0] = true
	return result


static func decode_call_action_ast(call_node: Variant, target_var: String, custom_flag: Array) -> Dictionary:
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

	if fn_name in ["draw", "advance_curse_queue", "gain_ap", "discard"]:
		if not args.is_empty():
			act["amount"] = extract_int_literal(args[0], 1, custom_flag)
		return act
	if fn_name in ["add_to_hand", "add_to_deck"]:
		if not args.is_empty():
			act["text"] = extract_str_literal(args[0], "Demon")
		if kwargs.has("count"):
			act["amount"] = extract_int_literal(kwargs["count"], 1, custom_flag)
		return act
	if fn_name == "negate_damage":
		return act
	if fn_name == "summon":
		act["amount"] = 0
		act["secondary"] = 0
		if not args.is_empty():
			act["text"] = extract_str_literal(args[0], "Demon")
		if kwargs.has("atk"):
			act["amount"] = extract_int_literal(kwargs["atk"], 0, custom_flag)
		if kwargs.has("hp"):
			act["secondary"] = extract_int_literal(kwargs["hp"], 0, custom_flag)
		return act

	# First arg is target for all remaining actions
	if not args.is_empty():
		var t_str := expr_to_simple_str(args[0])
		if t_str != target_var and t_str in ["self", "allied_emperor", "enemy_emperor", "attacker", "trigger_source", "selected"]:
			act["target_override"] = t_str
		elif t_str != target_var and t_str != "target":
			custom_flag[0] = true

	match fn_name:
		"damage", "heal", "clamp_hp":
			if args.size() >= 2:
				var amt_arg: Variant = args[1]
				if amt_arg is Dictionary and str((amt_arg as Dictionary).get("kind", "")) in ["member", "ident"]:
					act["amount_expr"] = expr_to_simple_str(amt_arg)
				else:
					act["amount"] = extract_int_literal(amt_arg, 1, custom_flag)
		"buff":
			act["amount"] = extract_int_literal(kwargs.get("atk", 0), 0, custom_flag) if kwargs.has("atk") else 0
			act["secondary"] = extract_int_literal(kwargs.get("hp", 0), 0, custom_flag) if kwargs.has("hp") else 0
			if kwargs.has("duration"):
				act["duration"] = expr_to_simple_str(kwargs["duration"])
		"apply_lp_curse":
			act["amount"] = extract_int_literal(args[1], 0, custom_flag) if args.size() >= 2 else 0
			act["advance"] = (expr_to_simple_str(args[2]) != "false") if args.size() >= 3 else true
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
		"transform", "equip_artifact":
			if args.size() >= 2:
				act["text"] = extract_str_literal(args[1], "Demon")
			if kwargs.has("atk"):
				act["amount"] = extract_int_literal(kwargs["atk"], 1, custom_flag)
			if kwargs.has("hp"):
				act["secondary"] = extract_int_literal(kwargs["hp"], 0, custom_flag)
		"redirect_damage":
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
