class_name ScriptedEffectAction
extends EffectAction

## Executes a validated AST block compiled by CardScriptCompiler.

@export var statements: Array = []
@export var source_script: String = ""
@export var watch_filters: Array[String] = []
@export var event_bindings: Array[String] = []


func execute(effect_context: EffectContext, targets: Array) -> void:
	var scope: Dictionary = {
		"self": effect_context.source_card,
		"trigger_unit": effect_context.trigger_unit,
		"attacker": effect_context.attacker,
		"damage_amount": effect_context.damage_amount,
		"damage_taken": effect_context.damage_amount,
		"total_damage_dealt": 0,
		"removed_count": 0,
		"excess_damage": effect_context.excess_damage,
		"last_removed_curse_card": "Curse",
	}
	# Bind explicit `as (unit, status)` / `as (attacker, dmg)` declarations into scope.
	if not event_bindings.is_empty():
		var is_self_event := watch_filters.is_empty() or (watch_filters.size() == 1 and watch_filters[0] in ["self", "ally_turn", "enemy_turn"])
		var primary_unit: Variant = effect_context.trigger_unit if is_instance_valid(effect_context.trigger_unit) else effect_context.attacker
		if is_self_event and effect_context.trigger in [
			GameConstants.EffectTrigger.ON_DAMAGED,
			GameConstants.EffectTrigger.ON_BEFORE_DAMAGED,
			GameConstants.EffectTrigger.ON_ATTACKED,
		]:
			primary_unit = effect_context.attacker if is_instance_valid(effect_context.attacker) else effect_context.trigger_unit
		if event_bindings.size() >= 1:
			scope[event_bindings[0]] = primary_unit
		if event_bindings.size() >= 2:
			if effect_context.trigger == GameConstants.EffectTrigger.ON_STATUS_APPLIED or effect_context.trigger == GameConstants.EffectTrigger.ON_STATUS_LOST:
				var st_name: String = str(GameConstants.StatusType.find_key(effect_context.status_applied)) if effect_context != null else ""
				scope[event_bindings[1]] = st_name
			else:
				scope[event_bindings[1]] = effect_context.damage_amount
	if not targets.is_empty():
		scope["selected"] = targets[0]
		scope["selected_list"] = targets
	elif not effect_context.selected_targets.is_empty():
		scope["selected"] = effect_context.selected_targets[0]
		scope["selected_list"] = effect_context.selected_targets
	elif is_instance_valid(effect_context.selected_target):
		scope["selected"] = effect_context.selected_target
		scope["selected_list"] = [effect_context.selected_target]

	execute_block(statements, effect_context, scope)


## Inspects this script's AST for player target selection (select_one / select_n)
## and returns {"mode": "none"|"single"|"multi", "max_targets": int, "candidates": Array}.
func get_targeting_requirement(effect_context: EffectContext) -> Dictionary:
	return find_targeting_in_block(statements, effect_context)


func find_targeting_in_block(block: Array, effect_context: EffectContext) -> Dictionary:
	for stmt in block:
		if not (stmt is Dictionary):
			continue
		var stmt_dict: Dictionary = stmt
		var kind: String = str(stmt_dict.get("kind", ""))
		if kind == "assign" or kind == "call":
			var found := find_targeting_in_expr(stmt_dict.get("expr"), effect_context)
			if str(found.get("mode", "none")) != "none":
				return found
		elif kind == "if":
			var then_found := find_targeting_in_block(stmt_dict.get("then", []), effect_context)
			if str(then_found.get("mode", "none")) != "none":
				return then_found
			var else_found := find_targeting_in_block(stmt_dict.get("else", []), effect_context)
			if str(else_found.get("mode", "none")) != "none":
				return else_found
	return {"mode": "none", "max_targets": 0, "candidates": []}


func find_targeting_in_expr(expr: Variant, effect_context: EffectContext) -> Dictionary:
	if not (expr is Dictionary):
		return {"mode": "none", "max_targets": 0, "candidates": []}
	var node: Dictionary = expr
	if str(node.get("kind", "")) == "call":
		var fn_name: String = str(node.get("name", ""))
		var raw_args: Array = node.get("args", [])
		var kwargs: Dictionary = node.get("kwargs", {})
		if fn_name == "select_one":
			var candidates := query_board(raw_args, kwargs, effect_context, {}, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			return {"mode": "single", "max_targets": 1, "candidates": candidates}
		if fn_name == "select_n":
			var target_count: int = int(eval_expr(raw_args[0], effect_context, {})) if not raw_args.is_empty() else 1
			var candidates := query_board(raw_args.slice(1), kwargs, effect_context, {}, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			return {"mode": "multi", "max_targets": maxi(1, target_count), "candidates": candidates}
		for arg in raw_args:
			var nested := find_targeting_in_expr(arg, effect_context)
			if str(nested.get("mode", "none")) != "none":
				return nested
	return {"mode": "none", "max_targets": 0, "candidates": []}


func execute_block(block: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	for stmt in block:
		if not (stmt is Dictionary):
			continue
		var stmt_dict: Dictionary = stmt
		var kind: String = str(stmt_dict.get("kind", ""))
		match kind:
			"assign":
				var var_name: String = str(stmt_dict.get("name", ""))
				var value: Variant = eval_expr(stmt_dict.get("expr"), effect_context, scope)
				scope[var_name] = value
			"if":
				var cond_val: bool = to_bool(eval_expr(stmt_dict.get("cond"), effect_context, scope))
				if cond_val:
					execute_block(stmt_dict.get("then", []), effect_context, scope)
				else:
					execute_block(stmt_dict.get("else", []), effect_context, scope)
			"for":
				var iter_name: String = str(stmt_dict.get("var", ""))
				var items_val: Variant = eval_expr(stmt_dict.get("iter"), effect_context, scope)
				var items: Array = items_val if items_val is Array else ([items_val] if items_val != null else [])
				for item in items:
					scope[iter_name] = item
					execute_block(stmt_dict.get("body", []), effect_context, scope)
			"repeat":
				var count_val: int = int(eval_expr(stmt_dict.get("count"), effect_context, scope))
				for _idx in range(maxi(0, mini(count_val, 32))):
					execute_block(stmt_dict.get("body", []), effect_context, scope)
			"while":
				var guard: int = 0
				while guard < 32 and to_bool(eval_expr(stmt_dict.get("cond"), effect_context, scope)):
					guard += 1
					execute_block(stmt_dict.get("body", []), effect_context, scope)
			"match":
				var subject_val: Variant = eval_expr(stmt_dict.get("subject"), effect_context, scope)
				var matched := false
				for arm in stmt_dict.get("cases", []):
					var arm_val: Variant = eval_expr(arm.get("value"), effect_context, scope)
					if subject_val == arm_val or str(subject_val) == str(arm_val):
						execute_block(arm.get("body", []), effect_context, scope)
						matched = true
						break
				if not matched:
					var def_body: Array = stmt_dict.get("default", [])
					if not def_body.is_empty():
						execute_block(def_body, effect_context, scope)
			"delayed":
				if effect_context != null and effect_context.effect_manager != null:
					var event_name: String = str(stmt_dict.get("event", "turn_start"))
					var turns_delay: int = int(stmt_dict.get("turns", 1))
					var turn_target: String = str(stmt_dict.get("turn_target", "ally"))
					var target_player_id: int = effect_context.owner_player_id
					if turn_target == "enemy":
						target_player_id = 3 - effect_context.owner_player_id
					var delayed_body: Array = stmt_dict.get("body", [])
					effect_context.effect_manager.schedule_delayed_effect(
						event_name,
						target_player_id,
						turns_delay,
						delayed_body,
						effect_context,
						scope
					)
			"pass":
				pass
			"call":
				eval_expr(stmt_dict.get("expr"), effect_context, scope)


func eval_expr(expr: Variant, effect_context: EffectContext, scope: Dictionary) -> Variant:
	if not (expr is Dictionary):
		return expr
	var node: Dictionary = expr
	var kind: String = str(node.get("kind", ""))
	match kind:
		"literal":
			return node.get("value")
		"ident":
			var ident_name: String = str(node.get("name", ""))
			if scope.has(ident_name):
				return scope[ident_name]
			if ident_name == "allied_emperor":
				return effect_context.get_emperor_for_player(effect_context.owner_player_id)
			if ident_name == "enemy_emperor":
				var enemy_pid: int = 2 if effect_context.owner_player_id == 1 else 1
				return effect_context.get_emperor_for_player(enemy_pid)
			if ident_name == "attacker":
				return effect_context.attacker if is_instance_valid(effect_context.attacker) else effect_context.trigger_unit
			if ident_name == "trigger_source" or ident_name == "trigger_unit":
				return effect_context.trigger_unit
			if ident_name == "damage_taken" or ident_name == "incoming_damage":
				return effect_context.damage_amount
			if ident_name == "is_retaliation":
				return effect_context.is_retaliation
			if ident_name == "incoming_status":
				if effect_context.status_applied == GameConstants.StatusType.NONE:
					return "NONE"
				return str(GameConstants.StatusType.find_key(effect_context.status_applied))
			if ident_name == "is_ally_turn":
				return effect_context.effect_manager == null or int(effect_context.effect_manager.active_turn_player_id) == effect_context.owner_player_id
			if ident_name == "is_enemy_turn":
				return effect_context.effect_manager != null and int(effect_context.effect_manager.active_turn_player_id) != effect_context.owner_player_id
			if ident_name == "current_ap":
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return int(effect_context.effect_manager.zone_manager.player_ap.get(effect_context.owner_player_id, 0))
				return 0
			if ident_name == "max_ap":
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return int(effect_context.effect_manager.zone_manager.player_max_ap.get(effect_context.owner_player_id, 0))
				return 0
			if ident_name == "ally_hand_count":
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.hands.get(effect_context.owner_player_id, []) as Array).size()
				return 0
			if ident_name == "enemy_hand_count":
				var enemy_hand_owner := 2 if effect_context.owner_player_id == 1 else 1
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.hands.get(enemy_hand_owner, []) as Array).size()
				return 0
			if ident_name == "ally_deck_count":
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.decks.get(effect_context.owner_player_id, []) as Array).size()
				return 0
			if ident_name == "enemy_deck_count":
				var enemy_deck_owner := 2 if effect_context.owner_player_id == 1 else 1
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.decks.get(enemy_deck_owner, []) as Array).size()
				return 0
			if ident_name == "ally_graveyard_count":
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.graveyards.get(effect_context.owner_player_id, []) as Array).size()
				return 0
			if ident_name == "enemy_graveyard_count":
				var enemy_grave_owner := 2 if effect_context.owner_player_id == 1 else 1
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.graveyards.get(enemy_grave_owner, []) as Array).size()
				return 0
			if ident_name == "ally_banish_count":
				if effect_context.effect_manager != null and effect_context.effect_manager.zone_manager != null:
					return (effect_context.effect_manager.zone_manager.banished.get(effect_context.owner_player_id, []) as Array).size()
				return 0
			if ident_name == "empty_slots_count":
				var empty_count := 0
				for board_slot in effect_context.get_all_board_slots():
					if board_slot != null and not board_slot.is_occupied:
						empty_count += 1
				return empty_count
			return ident_name
		"member":
			var obj: Variant = eval_expr(node.get("object"), effect_context, scope)
			var prop: String = str(node.get("property", ""))
			return read_member(obj, prop, effect_context)
		"unary":
			var op: String = str(node.get("op", ""))
			var rhs: Variant = eval_expr(node.get("operand"), effect_context, scope)
			if op == "not":
				return not to_bool(rhs)
			if op == "-":
				return -int(rhs)
			return rhs
		"binary":
			var bin_op: String = str(node.get("op", ""))
			if bin_op == "and":
				return to_bool(eval_expr(node.get("left"), effect_context, scope)) and to_bool(eval_expr(node.get("right"), effect_context, scope))
			if bin_op == "or":
				return to_bool(eval_expr(node.get("left"), effect_context, scope)) or to_bool(eval_expr(node.get("right"), effect_context, scope))
			var left_val: Variant = eval_expr(node.get("left"), effect_context, scope)
			var right_val: Variant = eval_expr(node.get("right"), effect_context, scope)
			match bin_op:
				"+":
					if left_val is Array and right_val is Array:
						var merged: Array = (left_val as Array).duplicate()
						merged.append_array(right_val as Array)
						return merged
					return int(left_val) + int(right_val)
				"-": return int(left_val) - int(right_val)
				"*": return int(left_val) * int(right_val)
				"/": return int(floor(float(left_val) / float(maxi(1, int(right_val)))))
				"==": return left_val == right_val
				"!=": return left_val != right_val
				"<": return int(left_val) < int(right_val)
				"<=": return int(left_val) <= int(right_val)
				">": return int(left_val) > int(right_val)
				">=": return int(left_val) >= int(right_val)
		"list":
			var out_arr: Array = []
			for elem in node.get("items", []):
				out_arr.append(eval_expr(elem, effect_context, scope))
			return out_arr
		"call":
			return eval_call(node, effect_context, scope)
	return null


func read_member(obj: Variant, prop: String, effect_context: EffectContext) -> Variant:
	if obj == null or not (obj is Object) or not is_instance_valid(obj):
		if prop.begins_with("is_") or prop.begins_with("has_"):
			return false
		return 0
	if obj is BaseCard:
		var card: BaseCard = obj as BaseCard
		match prop:
			"hp", "health": return card.current_health
			"max_hp": return card.base_health
			"missing_hp": return maxi(0, card.base_health - card.current_health)
			"atk", "attack": return card.current_attack
			"base_atk", "base_attack": return card.base_attack
			"ap_cost", "cost": return card.current_cost
			"move_range": return card.current_move_range
			"attack_range": return card.current_attack_range
			"is_injured": return card.current_health < card.base_health
			"is_alive": return card.current_health > 0
			"is_face_down": return card.is_face_down
			"is_face_up": return not card.is_face_down
			"id": return card.card_data.id if (card.card_data != null and not card.card_data.id.is_empty()) else card.db_key
			"name": return card.card_name
			"card_type":
				var type_key: Variant = GameConstants.CardType.find_key(card.card_type_enum)
				return str(type_key) if type_key != null else "HERO"
			"faction":
				if card.card_data != null:
					var faction_key: Variant = GameConstants.Faction.find_key(card.card_data.faction)
					if faction_key != null:
						return str(faction_key)
				return "NEUTRAL"
			"is_enemy": return effect_context.get_owner_for_card(card) != effect_context.owner_player_id
			"is_ally": return effect_context.get_owner_for_card(card) == effect_context.owner_player_id
			"has_curse":
				return effect_context.status_system != null and effect_context.status_system.has_curse(card)
			"has_debuff", "has_status", "has_negative_status":
				return effect_context.status_system != null and effect_context.status_system.has_debuff(card)
			"has_any_status":
				return effect_context.status_system != null and effect_context.status_system.has_any_status(card)
			"has_taunt":
				return effect_context.status_system != null and effect_context.status_system.has_status(card, GameConstants.StatusType.TAUNT)
	return 0


func to_bool(val: Variant) -> bool:
	if val == null:
		return false
	if val is bool:
		return val
	if val is int:
		return val != 0
	if val is float:
		return not is_zero_approx(val)
	if val is String:
		return not val.is_empty()
	if val is Array:
		return not val.is_empty()
	if val is Object:
		return is_instance_valid(val)
	return false


func eval_call(node: Dictionary, effect_context: EffectContext, scope: Dictionary) -> Variant:
	var fn: String = str(node.get("name", ""))
	var raw_args: Array = node.get("args", [])
	var kwargs: Dictionary = node.get("kwargs", {})

	match fn:
		"select_one":
			if scope.has("selected") and is_instance_valid(scope["selected"]):
				var picked: BaseCard = scope["selected"] as BaseCard
				if effect_context.status_system != null and not effect_context.status_system.is_spell_targetable(picked):
					return null
				return picked
			var candidates := query_board(raw_args, kwargs, effect_context, scope, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			return candidates[0] if not candidates.is_empty() else null
		"select_n":
			if scope.has("selected_list"):
				var raw_list: Array = scope["selected_list"]
				if effect_context.status_system == null:
					return raw_list
				var valid_list: Array = []
				for unit_item in raw_list:
					if is_instance_valid(unit_item) and effect_context.status_system.is_spell_targetable(unit_item as BaseCard):
						valid_list.append(unit_item)
				return valid_list
			var n_count: int = int(eval_expr(raw_args[0], effect_context, scope)) if not raw_args.is_empty() else 1
			var candidates := query_board(raw_args.slice(1), kwargs, effect_context, scope, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			return candidates.slice(0, mini(candidates.size(), maxi(1, n_count)))
		"random_one":
			if raw_args.size() == 1 and kwargs.is_empty():
				var first_arg: Variant = raw_args[0]
				if first_arg is Dictionary and (first_arg.get("kind") == "call" or (first_arg.get("kind") == "ident" and scope.has(str(first_arg.get("name", ""))))):
					var list_val: Variant = eval_expr(first_arg, effect_context, scope)
					if list_val is Array:
						var pool: Array = list_val as Array
						return pool[randi() % pool.size()] if not pool.is_empty() else null
			var candidates := query_board(raw_args, kwargs, effect_context, scope)
			if candidates.is_empty():
				return null
			return candidates[randi() % candidates.size()]
		"random_n":
			var n_count: int = int(eval_expr(raw_args[0], effect_context, scope)) if not raw_args.is_empty() else 1
			var candidates := query_board(raw_args.slice(1), kwargs, effect_context, scope)
			candidates.shuffle()
			return candidates.slice(0, mini(candidates.size(), maxi(1, n_count)))
		"all":
			return query_board(raw_args, kwargs, effect_context, scope)
		"around":
			var radius: int = int(eval_expr(raw_args[0], effect_context, scope)) if not raw_args.is_empty() else 1
			return query_board(raw_args.slice(1), kwargs, effect_context, scope, GameConstants.TargetSelection.AROUND_1_TILE, radius)
		"within":
			var max_dist: int = int(eval_expr(raw_args[0], effect_context, scope)) if not raw_args.is_empty() else 1
			return query_board(raw_args.slice(1), kwargs, effect_context, scope, GameConstants.TargetSelection.ALL, max_dist)
		"adjacent":
			return query_board(raw_args, kwargs, effect_context, scope, GameConstants.TargetSelection.ADJACENT, 1)
		"diagonal":
			var diag_range: int = 1
			var diag_args: Array = raw_args
			if not raw_args.is_empty() and raw_args[0] is Dictionary and raw_args[0].get("kind") == "literal" and (raw_args[0].get("value") is int or raw_args[0].get("value") is float):
				diag_range = int(eval_expr(raw_args[0], effect_context, scope))
				diag_args = raw_args.slice(1)
			return query_board(diag_args, kwargs, effect_context, scope, GameConstants.TargetSelection.AROUND_1_TILE, diag_range, GameConstants.DirectionFilter.DIAGONAL)
		"exists":
			return not query_board(raw_args, kwargs, effect_context, scope).is_empty()
		"count":
			return query_board(raw_args, kwargs, effect_context, scope).size()
		"has_status":
			if effect_context.status_system == null or raw_args.size() < 2:
				return false
			var check_unit: Variant = eval_expr(raw_args[0], effect_context, scope)
			if not (is_instance_valid(check_unit) and check_unit is BaseCard):
				return false
			var st_arg: Variant = raw_args[1]
			var st_name: String = str((st_arg as Dictionary).get("name", "")) if (st_arg is Dictionary and str((st_arg as Dictionary).get("kind", "")) == "ident") else str(eval_expr(st_arg, effect_context, scope))
			if not GameConstants.StatusType.has(st_name):
				return false
			return effect_context.status_system.has_status(check_unit as BaseCard, GameConstants.StatusType[st_name])
		"min":
			var a: int = int(eval_expr(raw_args[0], effect_context, scope))
			var b: int = int(eval_expr(raw_args[1], effect_context, scope))
			return mini(a, b)
		"max":
			var a: int = int(eval_expr(raw_args[0], effect_context, scope))
			var b: int = int(eval_expr(raw_args[1], effect_context, scope))
			return maxi(a, b)
		"damage":
			return exec_damage(raw_args, effect_context, scope)
		"split_damage":
			return exec_split_damage(raw_args, kwargs, effect_context, scope)
		"heal":
			return exec_heal(raw_args, effect_context, scope)
		"buff":
			exec_buff(raw_args, kwargs, effect_context, scope)
			return null
		"set_range":
			exec_set_range(raw_args, kwargs, effect_context, scope)
			return null
		"swap_stats":
			exec_swap_stats(raw_args, effect_context, scope)
			return null
		"apply_status":
			exec_apply_status(raw_args, kwargs, effect_context, scope)
			return null
		"apply_lp_curse":
			exec_apply_lp_curse(raw_args, kwargs, effect_context, scope)
		"advance_curse_queue":
			exec_advance_curse_queue(raw_args, kwargs, effect_context, scope)
			return null
		"remove_status":
			return exec_remove_status(raw_args, effect_context, scope)
		"remove_all_statuses":
			return exec_remove_all_statuses(raw_args, effect_context, scope)
		"remove_all_curses":
			return exec_remove_all_curses(raw_args, effect_context, scope)
		"convert_debuffs":
			return exec_convert_debuffs(raw_args, effect_context, scope)
		"teleport_random":
			return exec_teleport_random(raw_args, kwargs, effect_context, scope)
		"destroy":
			exec_destroy(raw_args, effect_context, scope)
			return null
		"summon":
			exec_summon(raw_args, kwargs, effect_context, scope)
			return null
		"transform":
			exec_transform(raw_args, kwargs, effect_context, scope)
			return null
		"duplicate":
			exec_duplicate(raw_args, kwargs, effect_context, scope)
			return null
		"force_attack":
			exec_force_attack(raw_args, effect_context, scope)
			return null
		"refresh_actions":
			exec_refresh_actions(raw_args, kwargs, effect_context, scope)
			return null
		"replay":
			exec_replay(raw_args, effect_context, scope)
			return null
		"equip_artifact":
			exec_equip_artifact(raw_args, kwargs, effect_context, scope)
			return null
		"unequip_artifact":
			exec_unequip_artifact(raw_args, effect_context, scope)
			return null
		"clamp_hp":
			exec_clamp_hp(raw_args, effect_context, scope)
			return null
		"redirect_damage":
			exec_redirect_damage(raw_args, kwargs, effect_context, scope)
			return null
		"negate_damage":
			effect_context.damage_negated = true
			return null
		"draw", "add_to_hand", "add_to_deck", "summon_from_deck", "reduce_next_spell_cost", "gain_ap", "discard", "custom":
			exec_meta_hook(fn, raw_args, kwargs, effect_context, scope)
			return null
		"banish":
			if effect_context.effect_manager != null and not raw_args.is_empty():
				var banish_targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
				for banish_unit in banish_targets:
					effect_context.effect_manager.zone_manager.banish_unit(banish_unit, effect_context)
			return null
		"return_to_hand":
			if effect_context.effect_manager != null and not raw_args.is_empty():
				var bounce_targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
				for bounce_unit in bounce_targets:
					effect_context.effect_manager.zone_manager.return_unit_to_hand(bounce_unit, effect_context)
			return null
		"recall_from_banish":
			if effect_context.effect_manager != null:
				var recall_id: String = str(eval_expr(raw_args[0], effect_context, scope)) if not raw_args.is_empty() else ""
				return effect_context.effect_manager.zone_manager.recall_from_banish(effect_context.owner_player_id, recall_id)
			return null
		"set_face_down":
			if effect_context.effect_manager != null and not raw_args.is_empty():
				var face_down_targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
				for face_down_unit in face_down_targets:
					effect_context.effect_manager.set_face_down(face_down_unit)
			return null
		"flip_up":
			if effect_context.effect_manager != null and not raw_args.is_empty():
				var flip_up_targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
				var is_silent := bool(eval_expr(kwargs["silent"], effect_context, scope)) if kwargs.has("silent") else false
				for flip_up_unit in flip_up_targets:
					var flip_trigger_source := GameConstants.TriggerSource.EFFECT_ALLY if effect_context.owner_player_id == flip_up_unit.get_owner_player_id() else GameConstants.TriggerSource.EFFECT_ENEMY
					effect_context.effect_manager.resolve_card_entry_or_flip(flip_up_unit, false, flip_trigger_source, null, is_silent)
			return null
		"peek":
			if effect_context.effect_manager != null and not raw_args.is_empty():
				var peek_targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
				for peek_unit in peek_targets:
					effect_context.effect_manager.peek_unit(peek_unit, effect_context.owner_player_id)
			return null
	return null


func to_unit_array(val: Variant) -> Array:
	if val is Array:
		return val
	if is_instance_valid(val) and val is BaseCard:
		return [val]
	return []


func query_board(
	raw_args: Array,
	kwargs: Dictionary,
	effect_context: EffectContext,
	scope: Dictionary,
	selection_override: GameConstants.TargetSelection = GameConstants.TargetSelection.ALL,
	range_override: int = -1,
	direction_override: GameConstants.DirectionFilter = GameConstants.DirectionFilter.ANY,
	is_targeted_query: bool = false
) -> Array:
	var selector := BoardTargetSelector.new()
	selector.selection_mode = selection_override
	selector.direction_filter = direction_override
	selector.is_targeted_spell_or_skill = is_targeted_query
	if range_override >= 0:
		selector.max_range = range_override
		if selection_override == GameConstants.TargetSelection.AROUND_1_TILE:
			selector.include_diagonals = true

	var exclude_emperor := false
	var exclude_selected := false
	for arg in raw_args:
		if arg is Dictionary and arg.get("kind") == "call" and arg.get("name") == "exclude":
			for ex_arg in arg.get("args", []):
				var ex_name: String = str(ex_arg.get("name", ""))
				if ex_name == "self":
					selector.exclude_self = true
				elif ex_name == "EMPEROR":
					exclude_emperor = true
				elif ex_name == "selected":
					exclude_selected = true
		elif arg is Dictionary and arg.get("kind") == "ident":
			var tag: String = str(arg.get("name", ""))
			match tag:
				"ALLY": selector.team = GameConstants.TargetTeam.ALLY
				"ENEMY": selector.team = GameConstants.TargetTeam.ENEMY
				"ANY": selector.team = GameConstants.TargetTeam.ANY
				"HERO": selector.target_type = GameConstants.TargetType.HERO
				"EMPEROR": selector.target_type = GameConstants.TargetType.EMPEROR
				"PLOY": selector.target_type = GameConstants.TargetType.PLOY
				"UNIT": selector.target_type = GameConstants.TargetType.ANY_UNIT
				"FACE_UP": selector.state_filter = GameConstants.TargetState.FACE_UP
				"FACE_DOWN": selector.state_filter = GameConstants.TargetState.FACE_DOWN
				"INJURED": selector.state_filter = GameConstants.TargetState.INJURED
				"HAS_STATUS", "HAS_DEBUFF": selector.state_filter = GameConstants.TargetState.HAS_NEGATIVE_STATUS
				"NO_STATUS", "NO_DEBUFF": selector.state_filter = GameConstants.TargetState.NO_NEGATIVE_STATUS
				"HAS_CURSE": selector.state_filter = GameConstants.TargetState.HAS_CURSE
				"NO_CURSE": selector.state_filter = GameConstants.TargetState.NO_CURSE
				"HORIZONTAL": selector.direction_filter = GameConstants.DirectionFilter.HORIZONTAL
				"VERTICAL": selector.direction_filter = GameConstants.DirectionFilter.VERTICAL
				"DIAGONAL": selector.direction_filter = GameConstants.DirectionFilter.DIAGONAL

	if kwargs.has("id"):
		selector.required_card_name = str(eval_expr(kwargs["id"], effect_context, scope))
	elif kwargs.has("name"):
		selector.required_card_name = str(eval_expr(kwargs["name"], effect_context, scope))
	if kwargs.has("from"):
		var anchor_val: Variant = eval_expr(kwargs["from"], effect_context, scope)
		if is_instance_valid(anchor_val) and anchor_val is BaseCard:
			selector.anchor_card = anchor_val as BaseCard
		else:
			return []

	var candidates: Array = selector.get_candidates(effect_context)
	var excluded_selected_unit: Variant = scope.get("selected", null)
	var filtered: Array = []
	for unit in candidates:
		if exclude_emperor and unit.card_type_enum == GameConstants.CardType.EMPEROR:
			continue
		if exclude_selected and is_instance_valid(excluded_selected_unit) and unit == excluded_selected_unit:
			continue
		if kwargs.has("where"):
			var prev_unit: Variant = scope.get("it", null)
			scope["it"] = unit
			var matches_where := eval_where_expr(kwargs["where"], unit, effect_context, scope)
			if prev_unit != null:
				scope["it"] = prev_unit
			else:
				scope.erase("it")
			if not matches_where:
				continue
		filtered.append(unit)
	return filtered


func eval_where_expr(expr: Variant, unit: BaseCard, effect_context: EffectContext, scope: Dictionary) -> bool:
	if not (expr is Dictionary):
		return bool(expr)
	var node: Dictionary = expr
	if node.get("kind") == "ident":
		var prop: String = str(node.get("name", ""))
		return bool(read_member(unit, prop, effect_context))
	if node.get("kind") == "unary" and node.get("op") == "not":
		return not eval_where_expr(node.get("operand"), unit, effect_context, scope)
	if node.get("kind") == "binary":
		var op: String = str(node.get("op", ""))
		if op == "and":
			return eval_where_expr(node.get("left"), unit, effect_context, scope) and eval_where_expr(node.get("right"), unit, effect_context, scope)
		if op == "or":
			return eval_where_expr(node.get("left"), unit, effect_context, scope) or eval_where_expr(node.get("right"), unit, effect_context, scope)
		var l_node: Variant = node.get("left")
		var left_val: Variant = read_member(unit, str(l_node.get("name", "")), effect_context) if (l_node is Dictionary and l_node.get("kind") == "ident") else eval_expr(l_node, effect_context, scope)
		var right_val: Variant = eval_expr(node.get("right"), effect_context, scope)
		match op:
			"==": return left_val == right_val
			"!=": return left_val != right_val
			"<": return int(left_val) < int(right_val)
			"<=": return int(left_val) <= int(right_val)
			">": return int(left_val) > int(right_val)
			">=": return int(left_val) >= int(right_val)
	return bool(eval_expr(expr, effect_context, scope))


func exec_damage(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if effect_context.damage_system == null or raw_args.size() < 2:
		return 0
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var dmg_amount: int = int(eval_expr(raw_args[1], effect_context, scope))
	var dealt_total := 0
	for unit in targets:
		var evt: DamageEvent = effect_context.damage_system.apply_effect_damage(effect_context.source_card, unit, dmg_amount, effect_context)
		dealt_total += evt.hp_damage_dealt
	scope["total_damage_dealt"] = int(scope.get("total_damage_dealt", 0)) + dealt_total
	return dealt_total


func exec_split_damage(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> Array:
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var total_hits: int = int(eval_expr(raw_args[1], effect_context, scope))
	var damaged: Array = []
	for _i in range(total_hits):
		# Filter to living units before picking each random 1-damage bounce.
		var alive: Array = targets.filter(func(candidate: BaseCard) -> bool: return is_instance_valid(candidate) and candidate.current_health > 0)
		if alive.is_empty():
			break
		var picked: BaseCard = alive[randi() % alive.size()]
		var damage_event: DamageEvent = effect_context.damage_system.apply_effect_damage(effect_context.source_card, picked, 1, effect_context)
		if damage_event.hp_damage_dealt > 0 and not damaged.has(picked):
			damaged.append(picked)
	if kwargs.has("apply_lp_curse") and to_bool(eval_expr(kwargs["apply_lp_curse"], effect_context, scope)) and not damaged.is_empty():
		var curse_action := ApplyStatusAction.new()
		curse_action.use_lp_queue = true
		curse_action.lp_queue_offset = 0
		curse_action.advance_lp_queue = true
		curse_action.duration_mode = GameConstants.EffectDuration.UNTIL_NEXT_TURN
		curse_action.execute(effect_context, damaged)
	return damaged


func exec_heal(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if raw_args.size() < 2:
		return 0
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var amount: int = int(eval_expr(raw_args[1], effect_context, scope))
	var healed_total := 0
	if amount > 0:
		for unit in targets:
			if is_instance_valid(unit):
				unit.heal(amount)
				healed_total += amount
	if healed_total > 0 and effect_context != null and effect_context.effect_manager != null and effect_context.effect_manager.has_method("refresh_continuous_auras"):
		effect_context.effect_manager.refresh_continuous_auras()
	return healed_total


func exec_buff(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var atk_delta: int = int(eval_expr(kwargs["atk"], effect_context, scope)) if kwargs.has("atk") else (int(eval_expr(raw_args[1], effect_context, scope)) if raw_args.size() > 1 else 0)
	var hp_delta: int = int(eval_expr(kwargs["hp"], effect_context, scope)) if kwargs.has("hp") else (int(eval_expr(raw_args[2], effect_context, scope)) if raw_args.size() > 2 else 0)
	if effect_context != null and effect_context.effect_manager != null and effect_context.effect_manager._is_collecting_aura:
		for aura_target in targets:
			if is_instance_valid(aura_target):
				effect_context.effect_manager.record_aura_entry({
					"kind": "stat",
					"target": aura_target,
					"atk": atk_delta,
					"hp": hp_delta,
				})
		return
	# When an equipped artifact modifies its holder's attack (e.g., Mystical Bell losing 1 ATK on kill),
	# adjust the artifact's bonus_attack so unequipping restores the holder's exact base attack.
	if (
		effect_context != null
		and effect_context.active_artifact_source != null
		and not kwargs.has("duration")
		and hp_delta == 0
		and atk_delta < 0
		and targets.size() == 1
		and targets[0] == effect_context.source_card
		and is_instance_valid(effect_context.source_card)
		and effect_context.source_card.equipped_artifact == effect_context.active_artifact_source
	):
		var holder := effect_context.source_card
		var equipped := holder.equipped_artifact
		var old_bonus := equipped.bonus_attack
		var new_bonus := maxi(0, old_bonus + atk_delta)
		var actual_delta := new_bonus - old_bonus
		equipped.bonus_attack = new_bonus
		holder.current_attack = maxi(0, holder.current_attack + actual_delta)
		holder._update_attack_visual()
		return
	var mod := ModifyStatsAction.new()
	var atk_fv := FixedValue.new()
	atk_fv.amount = atk_delta
	var hp_fv := FixedValue.new()
	hp_fv.amount = hp_delta
	mod.atk_delta = atk_fv
	mod.hp_delta = hp_fv
	mod.execute(effect_context, targets)
	if kwargs.has("duration") and effect_context != null and effect_context.effect_manager != null:
		var dur_node: Variant = kwargs["duration"]
		var dur_mode: int = GameConstants.EffectDuration.PERMANENT
		if dur_node is Dictionary and dur_node.get("kind") == "ident":
			var dur_name: String = str(dur_node.get("name", ""))
			match dur_name:
				"UNTIL_END_OF_TURN":
					dur_mode = GameConstants.EffectDuration.UNTIL_END_OF_TURN
				"UNTIL_NEXT_TURN":
					dur_mode = GameConstants.EffectDuration.UNTIL_NEXT_TURN
				"PERMANENT":
					dur_mode = GameConstants.EffectDuration.PERMANENT
		else:
			dur_mode = int(eval_expr(dur_node, effect_context, scope))
		if dur_mode != GameConstants.EffectDuration.PERMANENT:
			for unit in targets:
				if is_instance_valid(unit):
					effect_context.effect_manager.register_temporary_stat_buff(
						unit,
						effect_context.owner_player_id,
						atk_delta,
						hp_delta,
						dur_mode
					)


func exec_apply_status(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if effect_context.status_system == null or raw_args.size() < 2:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var status_name: String = str(raw_args[1].get("name", ""))
	if not GameConstants.StatusType.has(status_name):
		return
	var status_val: GameConstants.StatusType = GameConstants.StatusType[status_name]
	var duration_val: int = GameConstants.EffectDuration.UNTIL_NEXT_TURN if StatusSystem.is_curse(status_val) else GameConstants.EffectDuration.PERMANENT
	if kwargs.has("duration"):
		var dur_name: String = str(kwargs["duration"].get("name", "PERMANENT"))
		if GameConstants.EffectDuration.has(dur_name):
			duration_val = GameConstants.EffectDuration[dur_name]
	var magnitude_val: int = 100 if status_val == GameConstants.StatusType.DAMAGE_IMMUNITY else 1
	if kwargs.has("chance"):
		magnitude_val = clampi(int(eval_expr(kwargs["chance"], effect_context, scope)), 0, 100)
	if effect_context.effect_manager != null and effect_context.effect_manager._is_collecting_aura:
		for aura_target in targets:
			if not is_instance_valid(aura_target):
				continue
			if status_val == GameConstants.StatusType.DAMAGE_IMMUNITY and magnitude_val < 100:
				effect_context.effect_manager.record_aura_entry({
					"kind": "dodge",
					"target": aura_target,
					"chance": magnitude_val,
				})
			else:
				effect_context.effect_manager.record_aura_entry({
					"kind": "status",
					"target": aura_target,
					"status": status_val,
				})
		return
	for unit in targets:
		effect_context.status_system.apply_status(unit, status_val, duration_val, magnitude_val, effect_context)


func exec_apply_lp_curse(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if effect_context.status_system == null or raw_args.size() < 3:
		return
	var repeat_count := 1
	if kwargs.has("times"):
		repeat_count = maxi(0, mini(int(eval_expr(kwargs["times"], effect_context, scope)), 32))
	var curse_action := ApplyStatusAction.new()
	curse_action.use_lp_queue = true
	curse_action.lp_queue_offset = int(eval_expr(raw_args[1], effect_context, scope))
	curse_action.advance_lp_queue = to_bool(eval_expr(raw_args[2], effect_context, scope))
	curse_action.duration_mode = GameConstants.EffectDuration.UNTIL_NEXT_TURN
	if kwargs.has("duration"):
		var dur_name: String = str(kwargs["duration"].get("name", "UNTIL_NEXT_TURN"))
		if GameConstants.EffectDuration.has(dur_name):
			curse_action.duration_mode = GameConstants.EffectDuration[dur_name]
			if curse_action.duration_mode == GameConstants.EffectDuration.PERMANENT:
				curse_action.force_permanent = true
	for _iteration in range(repeat_count):
		var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
		if not targets.is_empty():
			curse_action.execute(effect_context, targets)


func exec_advance_curse_queue(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if effect_context == null or effect_context.status_system == null:
		return
	var steps := 1
	if not raw_args.is_empty():
		steps = int(eval_expr(raw_args[0], effect_context, scope))
	elif kwargs.has("steps"):
		steps = int(eval_expr(kwargs["steps"], effect_context, scope))
	if steps != 0:
		effect_context.status_system.advance_lp_queue(effect_context.owner_player_id, steps)


func exec_remove_status(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if effect_context.status_system == null or raw_args.size() < 2:
		return 0
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var status_name: String = str(raw_args[1].get("name", ""))
	if not GameConstants.StatusType.has(status_name):
		return 0
	var removed := 0
	for unit in targets:
		if effect_context.status_system.remove_status(unit, GameConstants.StatusType[status_name], effect_context):
			removed += 1
	return removed


func exec_remove_all_statuses(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if effect_context.status_system == null or raw_args.is_empty():
		return 0
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var removed := 0
	for unit in targets:
		var first_curse: GameConstants.StatusType = effect_context.status_system.get_first_active_curse(unit)
		if first_curse != GameConstants.StatusType.NONE:
			scope["last_removed_curse_card"] = StatusSystem.get_curse_card_id_for_status(first_curse)
		removed += effect_context.status_system.remove_all_negative_statuses(unit, effect_context)
	scope["removed_count"] = int(scope.get("removed_count", 0)) + removed
	return removed


func exec_remove_all_curses(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if effect_context.status_system == null or raw_args.is_empty():
		return 0
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var removed := 0
	for unit in targets:
		var first_curse: GameConstants.StatusType = effect_context.status_system.get_first_active_curse(unit)
		if first_curse != GameConstants.StatusType.NONE:
			scope["last_removed_curse_card"] = StatusSystem.get_curse_card_id_for_status(first_curse)
		removed += effect_context.status_system.remove_all_curses(unit, effect_context)
	scope["removed_count"] = int(scope.get("removed_count", 0)) + removed
	return removed


func exec_destroy(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var destroy_act := DestroyAction.new()
	destroy_act.execute(effect_context, targets)


func exec_summon(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var act := SummonUnitAction.new()
	act.token_id = str(eval_expr(raw_args[0], effect_context, scope))
	var template := CardCatalog.find_card_template(act.token_id)
	if template != null:
		act.token_template = template.clone_for_match()
		act.token_attack = template.attack
		act.token_health = template.health
		act.token_innate_statuses = template.innate_statuses.duplicate()
	else:
		act.token_attack = 0
		act.token_health = 1
	if kwargs.has("atk"):
		act.token_attack = int(eval_expr(kwargs["atk"], effect_context, scope))
		if act.token_template != null:
			act.token_template.attack = act.token_attack
	if kwargs.has("hp"):
		act.token_health = int(eval_expr(kwargs["hp"], effect_context, scope))
		if act.token_template != null:
			act.token_template.health = act.token_health
	act.summon_count = int(eval_expr(kwargs["count"], effect_context, scope)) if kwargs.has("count") else 1
	act.adjacent_to_allied_emperor = bool(eval_expr(kwargs["adjacent_emperor"], effect_context, scope)) if kwargs.has("adjacent_emperor") else false
	act.execute(effect_context, [])


func exec_transform(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var act := TransformCardAction.new()
	act.new_name = str(eval_expr(raw_args[1], effect_context, scope))
	var template := CardCatalog.find_card_template(act.new_name)
	act.new_attack = template.attack if template != null else 6
	act.new_health = template.health if template != null else 6
	if kwargs.has("atk"):
		act.new_attack = int(eval_expr(kwargs["atk"], effect_context, scope))
	if kwargs.has("hp"):
		act.new_health = int(eval_expr(kwargs["hp"], effect_context, scope))
	act.execute(effect_context, targets)


func exec_duplicate(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	for unit in targets:
		if unit.card_data != null:
			var act := SummonUnitAction.new()
			act.token_template = unit.card_data.clone_for_match()
			act.summon_count = int(eval_expr(kwargs["count"], effect_context, scope)) if kwargs.has("count") else 1
			act.execute(effect_context, [])


func exec_force_attack(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var act := ForceAttackAction.new()
	act.attack_self = true
	if raw_args.size() > 1 and str(raw_args[1].get("name", "")) == "source":
		act.attack_self = false
	act.execute(effect_context, targets)


func exec_refresh_actions(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var act := RefreshActionsAction.new()
	act.refresh_move = bool(eval_expr(kwargs["move"], effect_context, scope)) if kwargs.has("move") else true
	act.refresh_attack = bool(eval_expr(kwargs["attack"], effect_context, scope)) if kwargs.has("attack") else true
	act.refresh_emperor_skill = bool(eval_expr(kwargs["emperor_skill"], effect_context, scope)) if kwargs.has("emperor_skill") else false
	act.execute(effect_context, targets)


func exec_replay(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	var act := ReplayEffectAction.new()
	var mode_str: String = str(raw_args[0].get("name", "LAST_HERO_BATTLECRY")) if not raw_args.is_empty() else "LAST_HERO_BATTLECRY"
	if mode_str == "EMPEROR_SKILL":
		act.replay_mode = ReplayEffectAction.ReplayMode.EMPEROR_SKILL
	elif mode_str == "TARGET_EFFECTS":
		act.replay_mode = ReplayEffectAction.ReplayMode.TARGET_EFFECTS
	else:
		act.replay_mode = ReplayEffectAction.ReplayMode.LAST_HERO_BATTLECRY
	var targets := to_unit_array(scope.get("selected"))
	act.execute(effect_context, targets)


func exec_equip_artifact(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2 or effect_context.effect_manager == null:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var art_name: String = str(eval_expr(raw_args[1], effect_context, scope))
	var template := CardCatalog.find_card_template(art_name)
	var art: ArtifactData = null
	if template != null and template.artifact_data != null:
		art = template.artifact_data.clone_for_match()
	else:
		art = ArtifactData.new()
		art.artifact_name = art_name
	if kwargs.has("atk"):
		art.bonus_attack = int(eval_expr(kwargs["atk"], effect_context, scope))
	if kwargs.has("hp"):
		art.bonus_health = int(eval_expr(kwargs["hp"], effect_context, scope))
	if kwargs.has("thorns") and bool(eval_expr(kwargs["thorns"], effect_context, scope)) and art.effects.is_empty():
		var thorns_compiler := CardScriptCompiler.new()
		var thorns_res := thorns_compiler.compile("on_damaged(self):\n    damage(attacker, damage_taken)\n")
		if thorns_res.success:
			for eff in thorns_res.effects:
				art.effects.append(eff)
	var artifact_innate_statuses: Array = []
	if template != null:
		artifact_innate_statuses = template.innate_statuses.duplicate()
		if artifact_template_needs_effects(art, template):
			for template_effect in template.effects:
				if template_effect != null and template_effect.trigger != GameConstants.EffectTrigger.ON_EQUIP:
					art.effects.append(template_effect.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as CardEffect)
	for unit in targets:
		effect_context.effect_manager.equip_artifact(unit, art, artifact_innate_statuses)


func artifact_template_needs_effects(artifact_instance: ArtifactData, template_card: CardData) -> bool:
	return artifact_instance != null and artifact_instance.effects.is_empty() and template_card != null and not template_card.effects.is_empty()


func exec_unequip_artifact(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty() or effect_context.effect_manager == null:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	for unit in targets:
		effect_context.effect_manager.unequip_artifact(unit)


func exec_convert_debuffs(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if raw_args.is_empty() or effect_context.status_system == null:
		return 0
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var total := 0
	for unit in targets:
		total += effect_context.status_system.convert_debuffs(unit, effect_context)
	return total


func exec_teleport_random(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> bool:
	if raw_args.is_empty() or effect_context.effect_manager == null:
		return false
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var leave_token: String = str(eval_expr(kwargs["leave_token"], effect_context, scope)) if kwargs.has("leave_token") else ""
	var token_atk: int = int(eval_expr(kwargs["atk"], effect_context, scope)) if kwargs.has("atk") else -1
	var token_hp: int = int(eval_expr(kwargs["hp"], effect_context, scope)) if kwargs.has("hp") else -1
	var transfer_status: bool = bool(eval_expr(kwargs["transfer_status"], effect_context, scope)) if kwargs.has("transfer_status") else false
	var moved_any := false
	for unit in targets:
		if effect_context.effect_manager.teleport_unit_random(unit, leave_token, token_atk, token_hp, transfer_status, effect_context):
			moved_any = true
	return moved_any


func exec_clamp_hp(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2 or effect_context.damage_system == null:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var min_hp: int = int(eval_expr(raw_args[1], effect_context, scope))
	for unit in targets:
		effect_context.damage_system.set_min_hp_clamp(unit, min_hp, effect_context.source_card)


func exec_redirect_damage(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2 or effect_context.damage_system == null:
		return
	var protected_units := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var protectors := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
	if protectors.is_empty():
		return
	var protector: BaseCard = protectors[0]
	var duration_val: int = GameConstants.EffectDuration.PERMANENT
	if kwargs.has("duration"):
		var dur_name: String = str(kwargs["duration"].get("name", "PERMANENT"))
		if GameConstants.EffectDuration.has(dur_name):
			duration_val = GameConstants.EffectDuration[dur_name]
	for protected_unit in protected_units:
		if is_instance_valid(protected_unit) and protected_unit != protector:
			effect_context.damage_system.add_redirection(protector, protected_unit, true, duration_val, effect_context.owner_player_id)


func exec_meta_hook(fn: String, raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	var eval_args: Array = []
	for a in raw_args:
		eval_args.append(eval_expr(a, effect_context, scope))
	if fn == "add_to_hand" and not eval_args.is_empty() and str(eval_args[0]) == "MATCHING_CURSE":
		eval_args[0] = str(scope.get("last_removed_curse_card", "Curse"))
	var eval_kwargs: Dictionary = {}
	for k in kwargs.keys():
		eval_kwargs[k] = eval_expr(kwargs[k], effect_context, scope)
	if effect_context.effect_manager != null and effect_context.effect_manager.has_method("record_script_hook"):
		effect_context.effect_manager.record_script_hook(fn, eval_args, eval_kwargs, effect_context)


func exec_set_range(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var has_move := kwargs.has("move")
	var has_attack := kwargs.has("attack")
	var move_val: int = int(eval_expr(kwargs["move"], effect_context, scope)) if has_move else 1
	var attack_val: int = int(eval_expr(kwargs["attack"], effect_context, scope)) if has_attack else 1
	for unit in targets:
		if not is_instance_valid(unit):
			continue
		if has_move:
			unit.current_move_range = maxi(1, move_val)
		if has_attack:
			unit.current_attack_range = maxi(1, attack_val)


func exec_swap_stats(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var zero_hp_units: Array[BaseCard] = []
	for unit in targets:
		if not is_instance_valid(unit):
			continue
		var old_attack: int = unit.current_attack
		var old_health: int = unit.current_health
		unit.current_attack = maxi(0, old_health)
		unit.current_health = maxi(0, old_attack)
		unit.base_health = maxi(1, unit.current_health) if unit.current_health > 0 else unit.base_health
		unit._update_attack_visual()
		unit._update_health_visual()
		if unit.current_health <= 0:
			zero_hp_units.append(unit)
	if not zero_hp_units.is_empty():
		var destroy_action := DestroyAction.new()
		destroy_action.execute(effect_context, zero_hp_units)
