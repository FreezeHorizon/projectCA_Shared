class_name CardScriptCompiler
extends RefCounted

## Strict Python-like Card Script tokenizer, parser, and validator.
## Compiles card scripts into CardEffect / ScriptedEffectAction / CardData properties.

class CompileResult:
	extends RefCounted
	var success: bool = false
	var errors: Array[String] = []
	var innate_statuses: Array[GameConstants.StatusType] = []
	var has_move_range: bool = false
	var move_range: int = 1
	var has_attack_range: bool = false
	var attack_range: int = 1
	var has_can_retaliate: bool = false
	var can_retaliate: bool = true
	var has_attacks_per_turn: bool = false
	var attacks_per_turn: int = 1
	var has_emperor_only: bool = false
	var emperor_only: bool = false
	var effects: Array[CardEffect] = []


const EVENT_MAP := {
	"on_enter": GameConstants.EffectTrigger.ON_ENTER,
	"on_face_up_entry": GameConstants.EffectTrigger.ON_FACE_UP_ENTRY,
	"on_active_flip": GameConstants.EffectTrigger.ON_ACTIVE_FLIP,
	"on_passive_flip": GameConstants.EffectTrigger.ON_PASSIVE_FLIP,
	"on_drawn": GameConstants.EffectTrigger.ON_DRAWN,
	"on_return_to_hand": GameConstants.EffectTrigger.ON_RETURN_TO_HAND,
	"on_banished": GameConstants.EffectTrigger.ON_BANISHED,
	"on_flip_up": GameConstants.EffectTrigger.ON_FLIP_UP,
	"on_death": GameConstants.EffectTrigger.ON_DEATH,
	"on_attack": GameConstants.EffectTrigger.ON_ATTACK,
	"on_damaged": GameConstants.EffectTrigger.ON_DAMAGED,
	"on_activate": GameConstants.EffectTrigger.ON_ACTIVATE,
	"on_player_skill": GameConstants.EffectTrigger.PLAYER_ACTIVATION,
	"on_turn_start": GameConstants.EffectTrigger.ON_START_TURN,
	"on_turn_end": GameConstants.EffectTrigger.ON_END_TURN,
	"on_equip": GameConstants.EffectTrigger.ON_EQUIP,
	"on_status_applied": GameConstants.EffectTrigger.ON_STATUS_APPLIED,
	"on_status_lost": GameConstants.EffectTrigger.ON_STATUS_LOST,
	"on_ally_excess_damage": GameConstants.EffectTrigger.ON_ALLY_EXCESS_DAMAGE,
	"on_attacked": GameConstants.EffectTrigger.ON_ATTACKED,
	"on_before_damaged": GameConstants.EffectTrigger.ON_BEFORE_DAMAGED,
	"on_retaliate": GameConstants.EffectTrigger.ON_RETALIATE,
	"on_slot_occupied": GameConstants.EffectTrigger.ON_SLOT_OCCUPIED,
	"continuous": GameConstants.EffectTrigger.CONTINUOUS,
	"on_kill": GameConstants.EffectTrigger.ON_KILL,
	"on_move": GameConstants.EffectTrigger.ON_MOVE,
}

const KNOWN_FUNCTIONS := {
	"select_one": 1,
	"select_n": 2,
	"select_empty_slot": 0,
	"random_one": 1,
	"random_n": 2,
	"all": 1,
	"around": 2,
	"within": 2,
	"adjacent": 1,
	"diagonal": 1,
	"exists": 1,
	"count": 1,
	"count_curses": 1,
	"has_status": 2,
	"exclude": 1,
	"min": 2,
	"max": 2,
	"damage": 2,
	"split_damage": 2,
	"heal": 2,
	"buff": 1,
	"set_range": 1,
	"swap_stats": 1,
	"apply_status": 2,
	"apply_lp_curse": 3,
	"advance_curse_queue": 0,
	"remove_status": 2,
	"remove_all_statuses": 1,
	"remove_all_curses": 1,
	"convert_debuffs": 1,
	"teleport_random": 1,
	"destroy": 1,
	"summon": 1,
	"transform": 2,
	"duplicate": 1,
	"force_attack": 1,
	"refresh_actions": 1,
	"replay": 0,
	"equip_artifact": 2,
	"unequip_artifact": 1,
	"clamp_hp": 2,
	"redirect_damage": 2,
	"negate_damage": 0,
	"draw": 1,
	"add_to_hand": 1,
	"add_to_deck": 1,
	"summon_from_deck": 1,
	"reduce_next_spell_cost": 1,
	"gain_ap": 1,
	"set_face_down": 1,
	"flip_up": 1,
	"peek": 1,
	"banish": 1,
	"return_to_hand": 1,
	"discard": 1,
	"recall_from_banish": 0,
	"distance": 2,
	"highest_cost": 1,
	"behind": 2,
	"swap_teams": 2,
	"extend_artifact": 2,
	"remove_deathrattle": 1,
	"grant_deathrattle": 2,
	"copy_deathrattle": 2,
	"destroy_and_move": 2,
	"buff_card_permanent": 1,
	"summon_random_hero": 1,
	"set_hp": 2,
	"move_random_step": 1,
	"cost_aura": 2,
	"spell_lock": 0,
	"set_hero_lock": 0,
	"reduce_random_hand_cost": 1,
	"custom": 1,
}

const KEYWORDS := ["if", "else", "for", "in", "as", "repeat", "while", "match", "pass", "and", "or", "not", "true", "false"]

var tokens: Array = []
var cursor: int = 0
var errors: Array[String] = []


func compile(source_text: String) -> CompileResult:
	var result := CompileResult.new()
	tokens.clear()
	cursor = 0
	errors.clear()

	tokenize(source_text)
	if not errors.is_empty():
		result.errors = errors.duplicate()
		return result

	while not is_at_end():
		skip_newlines()
		if is_at_end():
			break
		parse_top_level_block(result, source_text)

	result.errors = errors.duplicate()
	result.success = errors.is_empty()
	return result


static func get_allowed_triggers_for_card_type(card_type: GameConstants.CardType) -> Array[String]:
	match card_type:
		GameConstants.CardType.SPELL:
			return ["on_activate", "on_drawn"]
		GameConstants.CardType.EMPEROR:
			return [
				"on_player_skill", "on_turn_start", "on_turn_end", "on_attack",
				"on_damaged", "on_before_damaged", "on_attacked", "on_retaliate",
				"on_status_applied", "on_status_lost", "continuous", "on_kill", "on_move"
			]
		GameConstants.CardType.ARTIFACT:
			return [
				"on_equip", "on_death", "on_attack", "on_damaged", "on_before_damaged",
				"on_attacked", "on_retaliate", "on_turn_start", "on_turn_end",
				"continuous", "on_kill", "on_move"
			]
		GameConstants.CardType.PLOY:
			return [
				"on_enter", "on_face_up_entry", "on_active_flip", "on_passive_flip",
				"on_flip_up", "on_death", "on_damaged",
				"on_attacked", "on_slot_occupied", "on_turn_start", "on_turn_end",
				"on_drawn", "on_return_to_hand", "on_banished", "continuous"
			]
		_: # HERO
			return [
				"on_enter", "on_face_up_entry", "on_active_flip", "on_passive_flip",
				"on_flip_up", "on_death", "on_attack",
				"on_damaged", "on_before_damaged", "on_attacked", "on_retaliate",
				"on_turn_start", "on_turn_end", "on_status_applied", "on_status_lost",
				"on_drawn", "on_return_to_hand", "on_banished",
				"continuous", "on_kill", "on_ally_excess_damage", "on_move"
			]


func compile_into_card(source_text: String, card_data: CardData, enforce_card_type: bool = false) -> CompileResult:
	var result := compile(source_text)
	if card_data != null and enforce_card_type and result.success:
		var allowed := get_allowed_triggers_for_card_type(card_data.card_type)
		var card_type_label := str(GameConstants.CardType.find_key(card_data.card_type))
		for eff in result.effects:
			if eff != null and not allowed.has(eff.effect_name):
				result.errors.append("Trigger '%s' is not valid on a %s card (allowed: %s)." % [
					eff.effect_name, card_type_label, ", ".join(allowed)
				])
		if not result.errors.is_empty():
			result.success = false
	if not result.success or card_data == null:
		return result
	card_data.innate_statuses = result.innate_statuses.duplicate()
	if result.has_move_range:
		card_data.move_range = result.move_range
	if result.has_attack_range:
		card_data.attack_range = result.attack_range
	if result.has_can_retaliate:
		card_data.can_retaliate = result.can_retaliate
	if result.has_attacks_per_turn:
		card_data.attacks_per_turn = result.attacks_per_turn
	if result.has_emperor_only:
		card_data.emperor_only = result.emperor_only
	card_data.effects = result.effects.duplicate()
	if card_data.card_type == GameConstants.CardType.ARTIFACT:
		if card_data.artifact_data == null:
			card_data.artifact_data = ArtifactData.new()
		card_data.artifact_data.artifact_name = card_data.display_name
		card_data.artifact_data.bonus_attack = card_data.attack
		card_data.artifact_data.bonus_health = card_data.health
		if result.has_attacks_per_turn:
			card_data.artifact_data.bonus_attacks_per_turn = maxi(0, result.attacks_per_turn - 1)
		if card_data.emperor_only:
			card_data.artifact_data.allowed_target_type = GameConstants.TargetType.EMPEROR
		var synced_artifact_effects: Array[CardEffect] = []
		for compiled_effect in result.effects:
			if compiled_effect != null and compiled_effect.trigger != GameConstants.EffectTrigger.ON_EQUIP:
				synced_artifact_effects.append(compiled_effect.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as CardEffect)
		card_data.artifact_data.effects = synced_artifact_effects
	return result


# ==================== TOKENIZER ====================

func tokenize(source_text: String) -> void:
	var lines := source_text.replace("\r\n", "\n").split("\n")
	var indent_stack: Array[int] = [0]

	for line_idx in range(lines.size()):
		var line_num := line_idx + 1
		var raw_line: String = lines[line_idx]
		var stripped := raw_line.strip_edges()
		if stripped.is_empty() or stripped.begins_with("#") or stripped.begins_with("//"):
			continue

		var indent := 0
		for ch_idx in range(raw_line.length()):
			var ch := raw_line[ch_idx]
			if ch == " ":
				indent += 1
			elif ch == "\t":
				indent += 4
			else:
				break

		if indent > indent_stack.back():
			indent_stack.append(indent)
			tokens.append({"type": "INDENT", "value": "", "line": line_num})
		elif indent < indent_stack.back():
			while indent_stack.size() > 1 and indent < indent_stack.back():
				indent_stack.pop_back()
				tokens.append({"type": "DEDENT", "value": "", "line": line_num})
			if indent != indent_stack.back():
				add_error(line_num, "Inconsistent indentation.")
				return

		tokenize_line(raw_line.substr(indent), line_num)
		tokens.append({"type": "NEWLINE", "value": "\n", "line": line_num})

	while indent_stack.size() > 1:
		indent_stack.pop_back()
		tokens.append({"type": "DEDENT", "value": "", "line": lines.size()})


func tokenize_line(text: String, line_num: int) -> void:
	var i := 0
	var length := text.length()
	while i < length:
		var ch := text[i]
		if ch == " " or ch == "\t":
			i += 1
			continue
		if ch == "#" or (ch == "/" and i + 1 < length and text[i + 1] == "/"):
			break
		if ch == "\"":
			i += 1
			var str_val := ""
			var closed := false
			while i < length:
				if text[i] == "\"":
					closed = true
					i += 1
					break
				str_val += text[i]
				i += 1
			if not closed:
				add_error(line_num, "Unterminated string literal.")
				return
			tokens.append({"type": "STRING", "value": str_val, "line": line_num})
			continue
		if is_digit_char(ch):
			var num_str := ""
			while i < length and is_digit_char(text[i]):
				num_str += text[i]
				i += 1
			tokens.append({"type": "NUMBER", "value": int(num_str), "line": line_num})
			continue
		if is_alpha_char(ch):
			var ident := ""
			while i < length and (is_alpha_char(text[i]) or is_digit_char(text[i])):
				ident += text[i]
				i += 1
			var tok_type := "KEYWORD" if KEYWORDS.has(ident) else "IDENT"
			tokens.append({"type": tok_type, "value": ident, "line": line_num})
			continue

		if i + 1 < length:
			var two := text.substr(i, 2)
			if two in ["==", "!=", "<=", ">="]:
				tokens.append({"type": "OP", "value": two, "line": line_num})
				i += 2
				continue

		if ch in ["+", "-", "*", "/", "<", ">", "="]:
			tokens.append({"type": "OP", "value": ch, "line": line_num})
			i += 1
			continue
		if ch in ["(", ")", "[", "]", ":", ",", "."]:
			tokens.append({"type": ch, "value": ch, "line": line_num})
			i += 1
			continue

		add_error(line_num, "Unexpected character '%s'." % ch)
		return


# ==================== PARSER ====================

func parse_top_level_block(result: CompileResult, source_text: String) -> void:
	var tok := peek()
	if tok.get("type") != "IDENT":
		add_error(tok.get("line", 1), "Expected 'innate:' or an event block like 'on_enter(self):'.")
		advance()
		return

	var header_name: String = str(tok.get("value", ""))
	var line_num: int = int(tok.get("line", 1))
	advance()

	if header_name == "innate":
		if not consume(":"):
			add_error(line_num, "Expected ':' after 'innate'.")
			return
		expect_newline_and_indent(line_num)
		parse_innate_block(result)
		return

	if not EVENT_MAP.has(header_name):
		add_error(line_num, "Unknown event header '%s'." % header_name)
		skip_to_next_top_level()
		return

	if not consume("("):
		add_error(line_num, "Expected '(' after event '%s'." % header_name)
		return
	var watch_filters: Array[String] = []
	while not is_at_end() and peek().get("type") != ")":
		var arg_tok := peek()
		var arg_val: String = str(arg_tok.get("value", ""))
		advance()
		if not is_at_end() and peek().get("type") == "(":
			advance()
			var nested_parts: Array[String] = []
			while not is_at_end() and peek().get("type") != ")":
				var inner_val: String = str(peek().get("value", ""))
				if not inner_val.is_empty():
					nested_parts.append(inner_val)
				advance()
				if peek().get("type") == ",":
					advance()
			if not consume(")"):
				add_error(line_num, "Expected ')' after nested filter '%s(...)'." % arg_val)
				return
			watch_filters.append("%s(%s)" % [arg_val, ", ".join(nested_parts)])
		elif not arg_val.is_empty():
			watch_filters.append(arg_val)
		if peek().get("type") == ",":
			advance()
	if not consume(")"):
		add_error(line_num, "Expected ')' after event arguments.")
		return

	# Optional explicit event bindings: `on_status_lost(ALLY, HERO, FACE_UP) as (unit, status):`
	var event_bindings: Array[String] = []
	if not is_at_end() and peek().get("type") == "KEYWORD" and peek().get("value") == "as":
		advance()
		if peek().get("type") == "(":
			advance()
			while not is_at_end() and peek().get("type") != ")":
				var b_tok := peek()
				if b_tok.get("type") == "IDENT":
					event_bindings.append(str(b_tok.get("value", "")))
				advance()
				if peek().get("type") == ",":
					advance()
			if not consume(")"):
				add_error(line_num, "Expected ')' after explicit 'as (...)' bindings.")
				return
		elif peek().get("type") == "IDENT":
			event_bindings.append(str(peek().get("value", "")))
			advance()
		else:
			add_error(line_num, "Expected variable name or '(var1, var2)' after 'as'.")
			return

	if not consume(":"):
		add_error(line_num, "Expected ':' after event header '%s(...)'." % header_name)
		return

	expect_newline_and_indent(line_num)
	var body: Array = parse_block()
	var is_bystander_watcher := not (watch_filters.is_empty() or (watch_filters.size() == 1 and watch_filters[0] in ["self", "ally_turn", "enemy_turn"]))
	var state_flags: Dictionary = {
		"seen_lethal_action": false,
		"seen_negate_damage": false,
		"is_bystander_watcher": is_bystander_watcher,
	}
	validate_event_body(header_name, line_num, body, {}, false, state_flags)
	if header_name == "on_before_damaged" and not bool(state_flags["seen_negate_damage"]):
		add_error(line_num, "'on_before_damaged' must call 'negate_damage()' (otherwise use 'on_damaged').")

	var card_effect := CardEffect.new()
	card_effect.effect_name = header_name
	card_effect.trigger = EVENT_MAP[header_name]
	var detected_selector := find_first_player_selector(body)
	card_effect.target_selector = detected_selector
	var script_action := ScriptedEffectAction.new()
	script_action.statements = body
	script_action.source_script = source_text
	script_action.watch_filters = watch_filters
	script_action.event_bindings = event_bindings
	card_effect.actions.append(script_action)
	result.effects.append(card_effect)


func parse_innate_block(result: CompileResult) -> void:
	while not is_at_end():
		skip_newlines()
		if is_at_end() or peek().get("type") == "DEDENT":
			if peek().get("type") == "DEDENT":
				advance()
			return
		var key_tok := peek()
		var line_num: int = int(key_tok.get("line", 1))
		if key_tok.get("type") != "IDENT":
			add_error(line_num, "Expected property name inside 'innate:' block.")
			advance()
			continue
		var prop_name: String = str(key_tok.get("value", ""))
		advance()
		if not consume_op("="):
			add_error(line_num, "Expected '=' after '%s' in 'innate:'." % prop_name)
			skip_line()
			continue
		var val_expr: Variant = parse_expr()
		skip_newlines()
		match prop_name:
			"keywords":
				if val_expr is Dictionary and val_expr.get("kind") == "list":
					for item in val_expr.get("items", []):
						var kw_name: String = str(item.get("name", ""))
						if GameConstants.StatusType.has(kw_name):
							result.innate_statuses.append(GameConstants.StatusType[kw_name])
						else:
							add_error(line_num, "Unknown keyword status '%s'." % kw_name)
				else:
					add_error(line_num, "'keywords' must be a list like [TAUNT, SACRED_SHIELD].")
			"move_range":
				result.has_move_range = true
				result.move_range = int(val_expr.get("value", 1))
			"attack_range":
				result.has_attack_range = true
				result.attack_range = int(val_expr.get("value", 1))
			"can_retaliate":
				result.has_can_retaliate = true
				result.can_retaliate = bool(val_expr.get("value", true))
			"attacks_per_turn":
				result.has_attacks_per_turn = true
				result.attacks_per_turn = maxi(1, int(val_expr.get("value", 1)))
			"emperor_only":
				result.has_emperor_only = true
				result.emperor_only = bool(val_expr.get("value", false))
			_:
				add_error(line_num, "Unknown innate property '%s'." % prop_name)


func parse_block() -> Array:
	var stmts: Array = []
	while not is_at_end():
		skip_newlines()
		if is_at_end():
			break
		if peek().get("type") == "DEDENT":
			advance()
			break
		var stmt: Variant = parse_statement()
		if stmt != null:
			stmts.append(stmt)
	return stmts


func parse_statement() -> Variant:
	var tok := peek()
	var line_num: int = int(tok.get("line", 1))

	if tok.get("type") == "KEYWORD":
		var kw: String = str(tok.get("value", ""))
		if kw == "pass":
			advance()
			skip_newlines()
			return {"kind": "pass"}

		if kw == "if":
			advance()
			var cond_expr: Variant = parse_expr()
			if not consume(":"):
				add_error(line_num, "Expected ':' after 'if' condition.")
				return null
			expect_newline_and_indent(line_num)
			var then_body: Array = parse_block()
			var else_body: Array = []
			skip_newlines()
			if not is_at_end() and peek().get("type") == "KEYWORD" and peek().get("value") == "else":
				var else_line: int = int(peek().get("line", line_num))
				advance()
				if not consume(":"):
					add_error(else_line, "Expected ':' after 'else'.")
					return null
				expect_newline_and_indent(else_line)
				else_body = parse_block()
			return {"kind": "if", "cond": cond_expr, "then": then_body, "else": else_body}

		if kw == "for":
			advance()
			var iter_tok := peek()
			if iter_tok.get("type") != "IDENT":
				add_error(line_num, "Expected loop variable name after 'for'.")
				return null
			var iter_name: String = str(iter_tok.get("value", ""))
			advance()
			if not (peek().get("type") == "KEYWORD" and peek().get("value") == "in"):
				add_error(line_num, "Expected 'in' after loop variable '%s'." % iter_name)
				return null
			advance()
			var iter_expr: Variant = parse_expr()
			if not consume(":"):
				add_error(line_num, "Expected ':' after 'for ... in ...'.")
				return null
			expect_newline_and_indent(line_num)
			return {"kind": "for", "var": iter_name, "iter": iter_expr, "body": parse_block()}

		if kw == "repeat":
			advance()
			if not consume("("):
				add_error(line_num, "Expected '(' after 'repeat'.")
				return null
			var count_expr: Variant = parse_expr()
			if not consume(")"):
				add_error(line_num, "Expected ')' after 'repeat' count.")
				return null
			if not consume(":"):
				add_error(line_num, "Expected ':' after 'repeat(...)'.")
				return null
			expect_newline_and_indent(line_num)
			return {"kind": "repeat", "count": count_expr, "body": parse_block()}

		if kw == "while":
			advance()
			var while_cond: Variant = parse_expr()
			if not consume(":"):
				add_error(line_num, "Expected ':' after 'while' condition.")
				return null
			expect_newline_and_indent(line_num)
			return {"kind": "while", "cond": while_cond, "body": parse_block()}

		if kw == "match":
			advance()
			var subject_expr: Variant = parse_expr()
			if not consume(":"):
				add_error(line_num, "Expected ':' after 'match' expression.")
				return null
			expect_newline_and_indent(line_num)
			var match_cases: Array = []
			var default_body: Array = []
			while not is_at_end():
				skip_newlines()
				if is_at_end() or peek().get("type") == "DEDENT":
					break
				var arm_tok := peek()
				var arm_line: int = int(arm_tok.get("line", line_num))
				if arm_tok.get("type") == "IDENT" and str(arm_tok.get("value", "")) in ["_", "default"]:
					advance()
					if not consume(":"):
						add_error(arm_line, "Expected ':' after default match arm.")
						return null
					expect_newline_and_indent(arm_line)
					default_body = parse_block()
				else:
					var arm_expr: Variant = parse_expr()
					if not consume(":"):
						add_error(arm_line, "Expected ':' after match case value.")
						return null
					expect_newline_and_indent(arm_line)
					match_cases.append({"value": arm_expr, "body": parse_block()})
			if not is_at_end() and peek().get("type") == "DEDENT":
				advance()
			return {"kind": "match", "subject": subject_expr, "cases": match_cases, "default": default_body}

	if tok.get("type") == "IDENT" and tok.get("value") in ["on_next_turn_start", "on_next_turn_end", "on_this_turn_end"]:
		var delayed_name: String = str(tok.get("value", ""))
		advance()
		if not consume("("):
			add_error(line_num, "Expected '(' after '%s'." % delayed_name)
			return null
		var turn_target: String = "ally"
		if peek().get("type") == "IDENT":
			var arg_ident: String = str(peek().get("value", ""))
			if arg_ident == "enemy_turn":
				turn_target = "enemy"
			advance()
		if not consume(")"):
			add_error(line_num, "Expected ')' after '%s('." % delayed_name)
			return null
		if not consume(":"):
			add_error(line_num, "Expected ':' after '%s(...)'." % delayed_name)
			return null
		expect_newline_and_indent(line_num)
		var event_name: String = "turn_start" if delayed_name == "on_next_turn_start" else "turn_end"
		var turns_delay: int = 1
		if delayed_name == "on_this_turn_end":
			turns_delay = 0
		elif delayed_name == "on_next_turn_end":
			turns_delay = 2
		return {
			"kind": "delayed",
			"event": event_name,
			"turns": turns_delay,
			"turn_target": turn_target,
			"body": parse_block(),
		}

	if tok.get("type") == "IDENT" and peek_ahead(1).get("type") == "OP" and peek_ahead(1).get("value") == "=":
		var var_name: String = str(tok.get("value", ""))
		advance()
		advance()
		var rhs: Variant = parse_expr()
		skip_newlines()
		return {"kind": "assign", "name": var_name, "expr": rhs}

	var expr: Variant = parse_expr()
	skip_newlines()
	return {"kind": "call", "expr": expr}


# ==================== EXPRESSIONS ====================

func parse_expr() -> Variant:
	return parse_or()


func parse_or() -> Variant:
	var left: Variant = parse_and()
	while not is_at_end() and peek().get("type") == "KEYWORD" and peek().get("value") == "or":
		advance()
		var right: Variant = parse_and()
		left = {"kind": "binary", "op": "or", "left": left, "right": right}
	return left


func parse_and() -> Variant:
	var left: Variant = parse_not()
	while not is_at_end() and peek().get("type") == "KEYWORD" and peek().get("value") == "and":
		advance()
		var right: Variant = parse_not()
		left = {"kind": "binary", "op": "and", "left": left, "right": right}
	return left


func parse_not() -> Variant:
	if not is_at_end() and peek().get("type") == "KEYWORD" and peek().get("value") == "not":
		advance()
		return {"kind": "unary", "op": "not", "operand": parse_not()}
	return parse_comparison()


func parse_comparison() -> Variant:
	var left: Variant = parse_add_sub()
	if not is_at_end() and peek().get("type") == "OP" and peek().get("value") in ["==", "!=", "<", "<=", ">", ">="]:
		var op: String = str(peek().get("value", ""))
		advance()
		var right: Variant = parse_add_sub()
		return {"kind": "binary", "op": op, "left": left, "right": right}
	return left


func parse_add_sub() -> Variant:
	var left: Variant = parse_mul_div()
	while not is_at_end() and peek().get("type") == "OP" and peek().get("value") in ["+", "-"]:
		var op: String = str(peek().get("value", ""))
		advance()
		var right: Variant = parse_mul_div()
		left = {"kind": "binary", "op": op, "left": left, "right": right}
	return left


func parse_mul_div() -> Variant:
	var left: Variant = parse_unary()
	while not is_at_end() and peek().get("type") == "OP" and peek().get("value") in ["*", "/"]:
		var op: String = str(peek().get("value", ""))
		advance()
		var right: Variant = parse_unary()
		left = {"kind": "binary", "op": op, "left": left, "right": right}
	return left


func parse_unary() -> Variant:
	if not is_at_end() and peek().get("type") == "OP" and peek().get("value") == "-":
		advance()
		return {"kind": "unary", "op": "-", "operand": parse_unary()}
	return parse_postfix()


func parse_postfix() -> Variant:
	var node: Variant = parse_primary()
	while not is_at_end():
		if peek().get("type") == ".":
			advance()
			var prop_tok := peek()
			if prop_tok.get("type") != "IDENT":
				add_error(prop_tok.get("line", 1), "Expected property name after '.'.")
				return node
			advance()
			node = {"kind": "member", "object": node, "property": str(prop_tok.get("value", ""))}
		else:
			break
	return node


func parse_primary() -> Variant:
	var tok := peek()
	var t_type: String = str(tok.get("type", ""))
	var line_num: int = int(tok.get("line", 1))

	if t_type == "NUMBER" or t_type == "STRING":
		advance()
		return {"kind": "literal", "value": tok.get("value")}

	if t_type == "KEYWORD" and (tok.get("value") == "true" or tok.get("value") == "false"):
		advance()
		return {"kind": "literal", "value": tok.get("value") == "true"}

	if t_type == "[":
		advance()
		var items: Array = []
		while not is_at_end() and peek().get("type") != "]":
			items.append(parse_expr())
			if peek().get("type") == ",":
				advance()
		if not consume("]"):
			add_error(line_num, "Expected ']' to close list.")
		return {"kind": "list", "items": items}

	if t_type == "(":
		advance()
		var inner: Variant = parse_expr()
		if not consume(")"):
			add_error(line_num, "Expected ')'.")
		return inner

	if t_type == "IDENT":
		var name_str: String = str(tok.get("value", ""))
		advance()
		if not is_at_end() and peek().get("type") == "(":
			return parse_call(name_str, line_num)
		return {"kind": "ident", "name": name_str}

	add_error(line_num, "Unexpected token '%s'." % str(tok.get("value", t_type)))
	advance()
	return {"kind": "literal", "value": null}


func parse_call(fn_name: String, line_num: int) -> Dictionary:
	if not KNOWN_FUNCTIONS.has(fn_name):
		add_error(line_num, "Unknown function '%s()'." % fn_name)
	advance() # '('
	var args: Array = []
	var kwargs: Dictionary = {}
	while not is_at_end() and peek().get("type") != ")":
		if peek().get("type") == "IDENT" and peek_ahead(1).get("type") == "OP" and peek_ahead(1).get("value") == "=":
			var kw_name: String = str(peek().get("value", ""))
			advance()
			advance()
			kwargs[kw_name] = parse_expr()
		else:
			args.append(parse_expr())
		if peek().get("type") == ",":
			advance()
	if not consume(")"):
		add_error(line_num, "Expected ')' after arguments to '%s()'." % fn_name)

	if KNOWN_FUNCTIONS.has(fn_name):
		var min_args: int = int(KNOWN_FUNCTIONS[fn_name])
		if args.size() < min_args and kwargs.is_empty():
			add_error(line_num, "Function '%s()' expects at least %d argument(s)." % [fn_name, min_args])

	if fn_name == "apply_status" or fn_name == "remove_status":
		if args.size() >= 2 and args[1] is Dictionary and args[1].get("kind") == "ident":
			var st_name: String = str(args[1].get("name", ""))
			if not GameConstants.StatusType.has(st_name):
				add_error(line_num, "Unknown StatusType '%s'." % st_name)

	return {"kind": "call", "name": fn_name, "args": args, "kwargs": kwargs}


func find_first_player_selector(body: Array) -> TargetSelector:
	for stmt in body:
		if not (stmt is Dictionary):
			continue
		var expr: Variant = stmt.get("expr", null)
		if expr is Dictionary and expr.get("kind") == "call":
			var fn: String = str(expr.get("name", ""))
			if fn == "select_one" or fn == "select_n":
				var sel := BoardTargetSelector.new()
				sel.selection_mode = GameConstants.TargetSelection.SELECTED
				var raw_args: Array = expr.get("args", [])
				var tag_start := 0
				if fn == "select_n" and not raw_args.is_empty():
					sel.target_count = int(raw_args[0].get("value", 1))
					tag_start = 1
				for idx in range(tag_start, raw_args.size()):
					var arg: Variant = raw_args[idx]
					if arg is Dictionary and arg.get("kind") == "ident":
						match str(arg.get("name", "")):
							"ALLY": sel.team = GameConstants.TargetTeam.ALLY
							"ENEMY": sel.team = GameConstants.TargetTeam.ENEMY
							"HERO": sel.target_type = GameConstants.TargetType.HERO
							"EMPEROR": sel.target_type = GameConstants.TargetType.EMPEROR
							"PLOY": sel.target_type = GameConstants.TargetType.PLOY
							"FACE_UP": sel.state_filter = GameConstants.TargetState.FACE_UP
							"FACE_DOWN": sel.state_filter = GameConstants.TargetState.FACE_DOWN
							"INJURED": sel.state_filter = GameConstants.TargetState.INJURED
							"HAS_STATUS", "HAS_DEBUFF": sel.state_filter = GameConstants.TargetState.HAS_NEGATIVE_STATUS
							"NO_STATUS", "NO_DEBUFF": sel.state_filter = GameConstants.TargetState.NO_NEGATIVE_STATUS
							"HAS_CURSE": sel.state_filter = GameConstants.TargetState.HAS_CURSE
							"NO_CURSE": sel.state_filter = GameConstants.TargetState.NO_CURSE
					elif arg is Dictionary and arg.get("kind") == "call" and str(arg.get("name", "")) == "exclude":
						for exclude_arg in arg.get("args", []):
							if exclude_arg is Dictionary:
								var exclude_name: String = str((exclude_arg as Dictionary).get("name", ""))
								if exclude_name == "self":
									sel.exclude_self = true
								elif exclude_name == "EMPEROR":
									sel.exclude_emperor = true
				return sel
	return null


# ==================== HELPERS ====================

func peek() -> Dictionary:
	if cursor >= tokens.size():
		return {"type": "EOF", "value": "", "line": 0}
	return tokens[cursor]


func peek_ahead(offset: int) -> Dictionary:
	var idx := cursor + offset
	if idx >= tokens.size():
		return {"type": "EOF", "value": "", "line": 0}
	return tokens[idx]


func advance() -> Dictionary:
	var tok := peek()
	cursor += 1
	return tok


func is_at_end() -> bool:
	return cursor >= tokens.size()


func consume(tok_type: String) -> bool:
	if not is_at_end() and peek().get("type") == tok_type:
		advance()
		return true
	return false


func consume_op(op_val: String) -> bool:
	if not is_at_end() and peek().get("type") == "OP" and peek().get("value") == op_val:
		advance()
		return true
	return false


func skip_newlines() -> void:
	while not is_at_end() and peek().get("type") == "NEWLINE":
		advance()


func skip_line() -> void:
	while not is_at_end() and peek().get("type") != "NEWLINE":
		advance()
	skip_newlines()


func skip_to_next_top_level() -> void:
	while not is_at_end():
		var t: String = str(peek().get("type", ""))
		if t == "DEDENT":
			advance()
			return
		advance()


func expect_newline_and_indent(line_num: int) -> void:
	skip_newlines()
	if not consume("INDENT"):
		add_error(line_num, "Expected indented block after ':'.")


func add_error(line_num: int, message: String) -> void:
	errors.append("Line %d: %s" % [line_num, message])


func is_digit_char(ch: String) -> bool:
	return ch >= "0" and ch <= "9"


func is_alpha_char(ch: String) -> bool:
	return (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or ch == "_"


func validate_event_body(
	header_name: String,
	line_num: int,
	body: Array,
	list_vars: Dictionary,
	inside_delayed: bool,
	state_flags: Dictionary
) -> void:
	const DAMAGE_CONTEXT_EVENTS := ["on_damaged", "on_attacked", "on_before_damaged", "on_retaliate"]
	const STATUS_CONTEXT_EVENTS := ["on_status_applied", "on_status_lost"]
	const LIST_QUERY_FUNCS := ["all", "around", "adjacent", "within", "highest_cost", "select_n", "random_n"]
	const LETHAL_FUNCS := ["damage", "split_damage", "destroy", "force_attack", "swap_stats"]
	const SELF_ALIVE_ONLY_FUNCS := ["heal", "buff", "apply_status", "set_range", "equip_artifact", "set_hp"]

	var local_lists := list_vars.duplicate()
	for stmt in body:
		if not (stmt is Dictionary):
			continue
		var kind: String = str(stmt.get("kind", ""))
		match kind:
			"assign":
				var var_name: String = str(stmt.get("name", ""))
				var rhs: Variant = stmt.get("expr")
				validate_expr_for_event(header_name, line_num, rhs, local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
				if rhs is Dictionary and rhs.get("kind") == "call" and str(rhs.get("name", "")) in LIST_QUERY_FUNCS:
					local_lists[var_name] = true
				else:
					local_lists.erase(var_name)
			"call":
				validate_expr_for_event(header_name, line_num, stmt.get("expr"), local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
			"if":
				var cond_node: Variant = stmt.get("cond")
				if not bool(state_flags.get("seen_lethal_action", false)) and expr_checks_not_alive(cond_node):
					add_error(line_num, "Checking 'not <unit>.is_alive' before any damage/destroy action is always false (board units start alive).")
				validate_expr_for_event(header_name, line_num, cond_node, local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
				validate_event_body(header_name, line_num, stmt.get("then", []), local_lists, inside_delayed, state_flags)
				validate_event_body(header_name, line_num, stmt.get("else", []), local_lists, inside_delayed, state_flags)
			"for":
				validate_expr_for_event(header_name, line_num, stmt.get("iter"), local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
				var loop_lists := local_lists.duplicate()
				loop_lists.erase(str(stmt.get("var", "")))
				validate_event_body(header_name, line_num, stmt.get("body", []), loop_lists, inside_delayed, state_flags)
			"repeat":
				validate_expr_for_event(header_name, line_num, stmt.get("count"), local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
				validate_event_body(header_name, line_num, stmt.get("body", []), local_lists, inside_delayed, state_flags)
			"while":
				validate_expr_for_event(header_name, line_num, stmt.get("cond"), local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
				validate_event_body(header_name, line_num, stmt.get("body", []), local_lists, inside_delayed, state_flags)
			"delayed":
				validate_event_body(header_name, line_num, stmt.get("body", []), local_lists, true, state_flags)
			"match":
				validate_expr_for_event(header_name, line_num, stmt.get("subject"), local_lists, inside_delayed, DAMAGE_CONTEXT_EVENTS, STATUS_CONTEXT_EVENTS, LETHAL_FUNCS, SELF_ALIVE_ONLY_FUNCS, state_flags)
				for arm in stmt.get("cases", []):
					validate_event_body(header_name, line_num, arm.get("body", []), local_lists, inside_delayed, state_flags)
				validate_event_body(header_name, line_num, stmt.get("default", []), local_lists, inside_delayed, state_flags)


func expr_checks_not_alive(expr: Variant) -> bool:
	if not (expr is Dictionary):
		return false
	var node: Dictionary = expr
	var kind: String = str(node.get("kind", ""))
	if kind == "unary" and str(node.get("op", "")) == "not":
		var operand: Variant = node.get("operand")
		if operand is Dictionary and operand.get("kind") == "member" and str(operand.get("property", "")) == "is_alive":
			return true
	if kind == "binary":
		return expr_checks_not_alive(node.get("left")) or expr_checks_not_alive(node.get("right"))
	return false


func validate_expr_for_event(
	header_name: String,
	line_num: int,
	expr: Variant,
	list_vars: Dictionary,
	inside_delayed: bool,
	damage_events: Array,
	status_events: Array,
	lethal_funcs: Array,
	self_alive_funcs: Array,
	state_flags: Dictionary
) -> void:
	if not (expr is Dictionary):
		return
	var node: Dictionary = expr
	var kind: String = str(node.get("kind", ""))
	match kind:
		"call":
			var fn_name: String = str(node.get("name", ""))
			var args: Array = node.get("args", [])
			if fn_name in lethal_funcs:
				state_flags["seen_lethal_action"] = true
			if fn_name == "negate_damage":
				state_flags["seen_negate_damage"] = true
				if header_name != "on_before_damaged" or inside_delayed:
					add_error(line_num, "'negate_damage()' can only be used directly inside 'on_before_damaged(self):'.")
			if header_name == "on_death" and not bool(state_flags.get("is_bystander_watcher", false)) and fn_name in self_alive_funcs and not args.is_empty():
				if args[0] is Dictionary and args[0].get("kind") == "ident" and str(args[0].get("name", "")) == "self":
					add_error(line_num, "Cannot call '%s(self, ...)' inside 'on_death' (this unit is already dead)." % fn_name)
			for idx in range(args.size()):
				# force_attack(target, self) uses 'self' as a mode flag ("attack itself"), valid on Spells too
				if fn_name == "force_attack" and idx == 1 and args[idx] is Dictionary and str(args[idx].get("name", "")) == "self":
					continue
				validate_expr_for_event(header_name, line_num, args[idx], list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
			var kwargs: Dictionary = node.get("kwargs", {})
			for k in kwargs.keys():
				validate_expr_for_event(header_name, line_num, kwargs[k], list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
		"ident":
			var ident_name: String = str(node.get("name", ""))
			if ident_name == "self" and header_name == "on_activate":
				add_error(line_num, "'self' is not a board unit inside 'on_activate()' (Spell). Target a unit, 'allied_emperor', or 'enemy_emperor' instead.")
			if ident_name == "incoming_status" and not (header_name in status_events):
				add_error(line_num, "'incoming_status' is only available inside 'on_status_applied' or 'on_status_lost'.")
			if ident_name in ["attacker", "damage_taken", "is_retaliation"] and not (header_name in damage_events):
				add_error(line_num, "'%s' is only available inside damage/retaliate events (on_damaged, on_attacked, on_before_damaged, on_retaliate)." % ident_name)
		"member":
			var obj: Variant = node.get("object")
			var prop: String = str(node.get("property", ""))
			if obj is Dictionary and obj.get("kind") == "ident":
				var obj_name: String = str(obj.get("name", ""))
				if obj_name == "self" and prop == "is_injured" and header_name == "on_enter" and not inside_delayed:
					add_error(line_num, "'self.is_injured' is always false inside 'on_enter' (a unit enters the board at full HP).")
				if list_vars.has(obj_name):
					add_error(line_num, "'%s' is a list of units — loop with 'for unit in %s:' before reading '.%s'." % [obj_name, obj_name, prop])
			validate_expr_for_event(header_name, line_num, obj, list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
		"unary":
			validate_expr_for_event(header_name, line_num, node.get("operand"), list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
		"binary":
			validate_expr_for_event(header_name, line_num, node.get("left"), list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
			validate_expr_for_event(header_name, line_num, node.get("right"), list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
		"list":
			for item in node.get("items", []):
				validate_expr_for_event(header_name, line_num, item, list_vars, inside_delayed, damage_events, status_events, lethal_funcs, self_alive_funcs, state_flags)
