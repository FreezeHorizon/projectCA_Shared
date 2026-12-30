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
			var target_scope: Dictionary = {"self": effect_context.source_card} if effect_context != null else {}
			var candidates := query_board(raw_args, kwargs, effect_context, target_scope, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			return {"mode": "single", "max_targets": 1, "candidates": candidates}
		if fn_name == "select_n":
			var target_scope: Dictionary = {"self": effect_context.source_card} if effect_context != null else {}
			var target_count: int = int(eval_expr(raw_args[0], effect_context, target_scope)) if not raw_args.is_empty() else 1
			var candidates := query_board(raw_args.slice(1), kwargs, effect_context, target_scope, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			return {"mode": "multi", "max_targets": maxi(1, target_count), "candidates": candidates}
		if fn_name == "select_empty_slot":
			var empty_slots: Array = []
			if effect_context != null:
				for board_slot in effect_context.get_all_board_slots():
					if board_slot != null and not board_slot.is_occupied:
						empty_slots.append(board_slot)
			return {"mode": "slot", "max_targets": 1, "candidates": empty_slots}
		for arg in raw_args:
			var nested := find_targeting_in_expr(arg, effect_context)
			if str(nested.get("mode", "none")) != "none":
				return nested
	return {"mode": "none", "max_targets": 0, "candidates": []}


func execute_block(block: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	for stmt in block:
		# Official Rule 3: Instant Emperor Lethal — abort remaining statements immediately.
		if effect_context != null and effect_context.effect_manager != null and effect_context.effect_manager.has_lethal_emperor():
			return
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
					if effect_context != null and effect_context.effect_manager != null and effect_context.effect_manager.has_lethal_emperor():
						return
					scope[iter_name] = item
					execute_block(stmt_dict.get("body", []), effect_context, scope)
					# Official Rule 1: Between-hop death & trigger resolution.
					if effect_context != null and effect_context.effect_manager != null:
						effect_context.effect_manager.resolve_pending_lethals(effect_context)
						effect_context.effect_manager.flush_pending_triggers()
						if effect_context.effect_manager.has_lethal_emperor():
							return
			"repeat":
				var count_val: int = int(eval_expr(stmt_dict.get("count"), effect_context, scope))
				for _idx in range(maxi(0, mini(count_val, 32))):
					if effect_context != null and effect_context.effect_manager != null and effect_context.effect_manager.has_lethal_emperor():
						return
					execute_block(stmt_dict.get("body", []), effect_context, scope)
					# Official Rule 1: Between-hop death & trigger resolution.
					if effect_context != null and effect_context.effect_manager != null:
						effect_context.effect_manager.resolve_pending_lethals(effect_context)
						effect_context.effect_manager.flush_pending_triggers()
						if effect_context.effect_manager.has_lethal_emperor():
							return
			"while":
				if effect_context != null and effect_context.effect_manager != null:
					effect_context.effect_manager.resolve_pending_lethals(effect_context)
					effect_context.effect_manager.flush_pending_triggers()
					if effect_context.effect_manager.has_lethal_emperor():
						return
				var guard: int = 0
				while guard < 32 and to_bool(eval_expr(stmt_dict.get("cond"), effect_context, scope)):
					guard += 1
					execute_block(stmt_dict.get("body", []), effect_context, scope)
					if effect_context != null and effect_context.effect_manager != null:
						effect_context.effect_manager.resolve_pending_lethals(effect_context)
						effect_context.effect_manager.flush_pending_triggers()
						if effect_context.effect_manager.has_lethal_emperor():
							return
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
			if ident_name == "is_combat_damage":
				return effect_context.is_combat_damage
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
			"max_hp": return maxi(card.base_health, card.max_health)
			"missing_hp": return maxi(0, maxi(card.base_health, card.max_health) - card.current_health)
			"atk", "attack": return card.current_attack
			"base_atk", "base_attack": return card.base_attack
			"ap_cost", "cost": return card.current_cost
			"move_range": return card.current_move_range
			"attack_range": return card.current_attack_range
			"is_injured": return card.current_health < maxi(card.base_health, card.max_health)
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
			"has_artifact":
				if card.equipped_artifact != null:
					return true
				if not OS.has_feature("server") and "synced_artifact_info" in card and card.synced_artifact_info is Dictionary:
					return bool(card.synced_artifact_info.get("has_artifact", false))
				return false
			"has_deathrattle":
				return card.card_data != null and effect_context.effect_manager != null and effect_context.effect_manager.has_trigger_effects(card.card_data, GameConstants.EffectTrigger.ON_DEATH)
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
			var candidates := query_board(raw_args, kwargs, effect_context, scope, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			if scope.has("selected") and is_instance_valid(scope["selected"]):
				var picked: BaseCard = scope["selected"] as BaseCard
				if not candidates.has(picked):
					return null
				return picked
			return candidates[0] if not candidates.is_empty() else null
		"select_n":
			var n_count: int = int(eval_expr(raw_args[0], effect_context, scope)) if not raw_args.is_empty() else 1
			var candidates := query_board(raw_args.slice(1), kwargs, effect_context, scope, GameConstants.TargetSelection.ALL, -1, GameConstants.DirectionFilter.ANY, true)
			if scope.has("selected_list"):
				var raw_list: Array = scope["selected_list"]
				var valid_list: Array = []
				for unit_item in raw_list:
					if is_instance_valid(unit_item) and candidates.has(unit_item):
						valid_list.append(unit_item)
				return valid_list
			return candidates.slice(0, mini(candidates.size(), maxi(1, n_count)))
		"select_empty_slot":
			if effect_context != null and is_instance_valid(effect_context.selected_slot) and not effect_context.selected_slot.is_occupied:
				return effect_context.selected_slot
			if effect_context != null:
				var fallback_slots: Array = []
				for board_slot in effect_context.get_all_board_slots():
					if board_slot != null and not board_slot.is_occupied:
						fallback_slots.append(board_slot)
				if not fallback_slots.is_empty():
					return fallback_slots[randi() % fallback_slots.size()]
			return null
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
		"count_curses":
			if effect_context.status_system == null:
				return 0
			var curse_total: int = 0
			for cursed_unit in query_board(raw_args, kwargs, effect_context, scope):
				if is_instance_valid(cursed_unit) and cursed_unit is BaseCard:
					curse_total += effect_context.status_system.get_active_curse_count(cursed_unit as BaseCard)
			return curse_total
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
		"distance":
			return exec_distance(raw_args, effect_context, scope)
		"highest_cost":
			return exec_highest_cost(raw_args, effect_context, scope)
		"behind":
			return exec_behind(raw_args, effect_context, scope)
		"swap_teams":
			return exec_swap_teams(raw_args, effect_context, scope)
		"extend_artifact":
			return exec_extend_artifact(raw_args, effect_context, scope)
		"remove_deathrattle":
			return exec_remove_deathrattle(raw_args, effect_context, scope)
		"grant_deathrattle":
			exec_grant_deathrattle(raw_args, effect_context, scope)
			return null
		"copy_deathrattle":
			exec_copy_deathrattle(raw_args, effect_context, scope)
			return null
		"destroy_and_move":
			exec_destroy_and_move(raw_args, effect_context, scope)
			return null
		"buff_card_permanent":
			exec_buff_card_permanent(raw_args, kwargs, effect_context, scope)
			return null
		"summon_random_hero":
			exec_summon_random_hero(raw_args, effect_context, scope)
			return null
		"set_hp":
			exec_set_hp(raw_args, kwargs, effect_context, scope)
			return null
		"move_random_step":
			return exec_move_random_step(raw_args, effect_context, scope)
		"cost_aura":
			exec_cost_aura(raw_args, kwargs, effect_context, scope)
			return null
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
		"spell_lock", "set_hero_lock":
			return null
		"draw", "add_to_hand", "add_to_deck", "summon_from_deck", "reduce_next_spell_cost", "reduce_random_hand_cost", "gain_ap", "discard", "custom":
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
	var ring_filter := ""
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
				"OUTER_RING": ring_filter = "OUTER_RING"
				"INNER_RING": ring_filter = "INNER_RING"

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
	var board_cols: int = 0
	var board_rows: int = 0
	if not ring_filter.is_empty() and effect_context != null and effect_context.game_board != null:
		var slots_grid: Variant = effect_context.game_board.get("board_slots")
		if slots_grid is Array and not (slots_grid as Array).is_empty():
			board_cols = (slots_grid as Array).size()
			var first_col: Variant = (slots_grid as Array)[0]
			if first_col is Array:
				board_rows = (first_col as Array).size()
	var filtered: Array = []
	for unit in candidates:
		if exclude_emperor and unit.card_type_enum == GameConstants.CardType.EMPEROR:
			continue
		if exclude_selected and is_instance_valid(excluded_selected_unit) and unit == excluded_selected_unit:
			continue
		if not ring_filter.is_empty() and board_cols > 0 and board_rows > 0:
			var unit_pos: Vector2i = get_unit_grid_position(unit)
			if unit_pos.x < 0 or unit_pos.y < 0:
				continue
			var is_outer: bool = unit_pos.x == 0 or unit_pos.x == board_cols - 1 or unit_pos.y == 0 or unit_pos.y == board_rows - 1
			if ring_filter == "OUTER_RING" and not is_outer:
				continue
			if ring_filter == "INNER_RING" and is_outer:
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
	var is_attack_cleave: bool = (effect_context.trigger == GameConstants.EffectTrigger.ON_ATTACK)
	var dealt_total := 0
	# Official Rule 2 & 4: Apply all damage in this statement atomically before resolving deaths/triggers.
	if effect_context.effect_manager != null:
		effect_context.effect_manager.begin_atomic_tick()
	for unit in targets:
		var revealed_now := false
		if is_attack_cleave and is_instance_valid(unit) and unit.is_face_down and effect_context.effect_manager != null:
			revealed_now = true
			effect_context.effect_manager.resolve_card_entry_or_flip(unit, false, GameConstants.TriggerSource.COMBAT_REVEAL)
		var evt: DamageEvent = effect_context.damage_system.apply_effect_damage(
			effect_context.source_card,
			unit,
			dmg_amount,
			effect_context,
			false,
			revealed_now
		)
		dealt_total += evt.hp_damage_dealt
	if effect_context.effect_manager != null:
		effect_context.effect_manager.end_atomic_tick(effect_context)
	scope["total_damage_dealt"] = int(scope.get("total_damage_dealt", 0)) + dealt_total
	return dealt_total


func exec_split_damage(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> Array:
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var total_hits: int = int(eval_expr(raw_args[1], effect_context, scope))
	var damaged: Array = []
	for _i in range(total_hits):
		if effect_context.effect_manager != null and effect_context.effect_manager.has_lethal_emperor():
			break
		# Filter to living units before picking each random 1-damage bounce.
		var alive: Array = targets.filter(func(candidate: BaseCard) -> bool: return is_instance_valid(candidate) and candidate.current_health > 0)
		if alive.is_empty():
			break
		var picked: BaseCard = alive[randi() % alive.size()]
		var damage_event: DamageEvent = effect_context.damage_system.apply_effect_damage(effect_context.source_card, picked, 1, effect_context)
		if damage_event.hp_damage_dealt > 0 and not damaged.has(picked):
			damaged.append(picked)
		if effect_context.effect_manager != null:
			effect_context.effect_manager.flush_pending_triggers()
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
			if is_instance_valid(unit) and unit.current_health > 0 and not unit.has_meta("lethal_handled"):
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
	var default_is_one_turn := StatusSystem.is_debuff(status_val) and status_val != GameConstants.StatusType.SILENCED
	var duration_val: int = GameConstants.EffectDuration.UNTIL_NEXT_TURN if default_is_one_turn else GameConstants.EffectDuration.PERMANENT
	if kwargs.has("turns"):
		duration_val = maxi(2, int(eval_expr(kwargs["turns"], effect_context, scope)) + 1)
	elif kwargs.has("duration"):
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
	scope["removed_count"] = int(scope.get("removed_count", 0)) + removed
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
	act.adjacent_to_source = bool(eval_expr(kwargs["adjacent"], effect_context, scope)) if kwargs.has("adjacent") else false
	act.around_source = bool(eval_expr(kwargs["around"], effect_context, scope)) if kwargs.has("around") else false
	act.on_death_slot = bool(eval_expr(kwargs["on_death_slot"], effect_context, scope)) if kwargs.has("on_death_slot") else false
	act.randomize_slots = bool(eval_expr(kwargs["random"], effect_context, scope)) if kwargs.has("random") else false
	if kwargs.has("slot"):
		act.target_slot = eval_expr(kwargs["slot"], effect_context, scope)
	act.execute(effect_context, [])


func exec_transform(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var requested_name: String = str(eval_expr(raw_args[1], effect_context, scope))
	var is_pool_transform := CardCatalog.is_random_pool_key(requested_name)
	for target_unit in targets:
		var act := TransformCardAction.new()
		var template: CardData = null
		if is_pool_transform:
			template = CardCatalog.pick_random_card_for_pool(requested_name)
			act.new_name = template.id if template != null else requested_name
		else:
			act.new_name = requested_name
			template = CardCatalog.find_card_template(act.new_name)
		if template != null:
			act.target_template = template.clone_for_match()
		act.new_attack = template.attack if template != null else 6
		act.new_health = template.health if template != null else 6
		if kwargs.has("atk"):
			act.new_attack = int(eval_expr(kwargs["atk"], effect_context, scope))
			if act.target_template != null:
				act.target_template.attack = act.new_attack
		if kwargs.has("hp"):
			act.new_health = int(eval_expr(kwargs["hp"], effect_context, scope))
			if act.target_template != null:
				act.target_template.health = act.new_health
		act.execute(effect_context, [target_unit])


func exec_duplicate(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	for unit in targets:
		if unit.card_data != null:
			var act := SummonUnitAction.new()
			act.token_template = unit.card_data.clone_for_match()
			act.summon_count = int(eval_expr(kwargs["count"], effect_context, scope)) if kwargs.has("count") else 1
			act.adjacent_to_source = bool(eval_expr(kwargs["adjacent"], effect_context, scope)) if kwargs.has("adjacent") else false
			act.around_source = bool(eval_expr(kwargs["around"], effect_context, scope)) if kwargs.has("around") else false
			act.randomize_slots = bool(eval_expr(kwargs["random"], effect_context, scope)) if kwargs.has("random") else false
			act.execute(effect_context, [])


func exec_force_attack(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty():
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	if raw_args.size() > 1:
		var second_arg: Variant = raw_args[1]
		var second_is_keyword := (
			second_arg is Dictionary
			and str((second_arg as Dictionary).get("kind", "")) == "ident"
			and str((second_arg as Dictionary).get("name", "")) in ["self", "source"]
		)
		if not second_is_keyword:
			var defenders := to_unit_array(eval_expr(second_arg, effect_context, scope))
			if not defenders.is_empty() and effect_context != null and effect_context.damage_system != null:
				var defender: BaseCard = defenders[0] as BaseCard
				for attacker_unit in targets:
					if not is_instance_valid(attacker_unit) or not is_instance_valid(defender):
						break
					if attacker_unit.current_health <= 0 or defender.current_health <= 0:
						continue
					var atk_amount: int = maxi(0, attacker_unit.current_attack)
					if atk_amount > 0:
						effect_context.damage_system.apply_combat_damage(attacker_unit, defender, atk_amount, effect_context, false)
					var ignores_retal: bool = (
						effect_context.status_system != null
						and bool(effect_context.status_system.has_status(attacker_unit, GameConstants.StatusType.IGNORE_RETALIATION))
					)
					if (
						is_instance_valid(defender)
						and defender.current_health > 0
						and is_instance_valid(attacker_unit)
						and attacker_unit.current_health > 0
						and defender.can_retaliate
						and not ignores_retal
						and defender.current_attack > 0
					):
						effect_context.damage_system.apply_combat_damage(defender, attacker_unit, defender.current_attack, effect_context, true)
					if effect_context.effect_manager != null:
						var atk_hp: int = attacker_unit.current_health if is_instance_valid(attacker_unit) else 0
						var def_hp: int = defender.current_health if is_instance_valid(defender) else 0
						effect_context.effect_manager.notify_force_attack_step(
							attacker_unit,
							defender,
							atk_hp,
							def_hp,
							atk_hp <= 0,
							def_hp <= 0
						)
			return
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
	if kwargs.has("turns"):
		duration_val = maxi(2, int(eval_expr(kwargs["turns"], effect_context, scope)) + 1)
	elif kwargs.has("duration"):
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
	if raw_args.size() >= 2:
		var list_a := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
		var list_b := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
		if list_a.is_empty() or list_b.is_empty():
			return
		var unit_a: BaseCard = list_a[0] as BaseCard
		var unit_b: BaseCard = list_b[0] as BaseCard
		if not is_instance_valid(unit_a) or not is_instance_valid(unit_b) or unit_a == unit_b:
			return
		var temp_attack: int = unit_a.current_attack
		var temp_health: int = unit_a.current_health
		var temp_max_health: int = maxi(unit_a.base_health, unit_a.max_health)
		unit_a.current_attack = unit_b.current_attack
		unit_a.current_health = unit_b.current_health
		unit_a.max_health = maxi(maxi(unit_b.base_health, unit_b.max_health), unit_a.current_health)
		unit_b.current_attack = temp_attack
		unit_b.current_health = temp_health
		unit_b.max_health = maxi(temp_max_health, unit_b.current_health)
		unit_a._update_attack_visual()
		unit_a._update_health_visual()
		unit_b._update_attack_visual()
		unit_b._update_health_visual()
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
		unit.max_health = maxi(1, unit.current_health) if unit.current_health > 0 else unit.max_health
		unit._update_attack_visual()
		unit._update_health_visual()
		if unit.current_health <= 0:
			zero_hp_units.append(unit)
	if not zero_hp_units.is_empty():
		var destroy_action := DestroyAction.new()
		destroy_action.execute(effect_context, zero_hp_units)


func raw_args_has_tag(raw_args: Array, expected_tag: String) -> bool:
	for arg in raw_args:
		if arg is Dictionary and str((arg as Dictionary).get("kind", "")) == "ident" and str((arg as Dictionary).get("name", "")) == expected_tag:
			return true
	return false


func get_unit_grid_position(unit: BaseCard) -> Vector2i:
	if not is_instance_valid(unit):
		return Vector2i(-1, -1)
	if is_instance_valid(unit.card_is_in_slot) and unit.card_is_in_slot.data != null:
		return unit.card_is_in_slot.data.grid_position
	if "last_known_grid_position" in unit:
		return unit.last_known_grid_position
	return Vector2i(-1, -1)


func exec_distance(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> int:
	if raw_args.size() < 2:
		return 0
	var list_a := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var list_b := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
	if list_a.is_empty() or list_b.is_empty():
		return 0
	var pos_a := get_unit_grid_position(list_a[0] as BaseCard)
	var pos_b := get_unit_grid_position(list_b[0] as BaseCard)
	if pos_a == Vector2i(-1, -1) or pos_b == Vector2i(-1, -1):
		return 0
	return absi(pos_a.x - pos_b.x) + absi(pos_a.y - pos_b.y)


func exec_highest_cost(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> Array:
	if raw_args.is_empty():
		return []
	var candidates := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var max_cost: int = -999999
	var highest_units: Array = []
	for unit in candidates:
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		var unit_cost: int = unit.current_cost
		if unit_cost > max_cost:
			max_cost = unit_cost
			highest_units = [unit]
		elif unit_cost == max_cost:
			highest_units.append(unit)
	return highest_units


func exec_behind(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> Variant:
	if raw_args.size() < 2 or effect_context.game_board == null or not ("board_slots" in effect_context.game_board):
		return null
	var attacker_list := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var target_list := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
	if attacker_list.is_empty() or target_list.is_empty():
		return null
	var attacker_pos := get_unit_grid_position(attacker_list[0] as BaseCard)
	var target_pos := get_unit_grid_position(target_list[0] as BaseCard)
	if attacker_pos == Vector2i(-1, -1) or target_pos == Vector2i(-1, -1):
		return null
	var step := Vector2i(signi(target_pos.x - attacker_pos.x), signi(target_pos.y - attacker_pos.y))
	if step == Vector2i.ZERO:
		return null
	var behind_pos := target_pos + step
	var behind_unit: BaseCard = null
	for column in effect_context.game_board.board_slots:
		for slot in column:
			if slot != null and slot.data != null and slot.data.grid_position == behind_pos:
				if slot.is_occupied and is_instance_valid(slot.card_in_slot):
					behind_unit = slot.card_in_slot as BaseCard
				break
	if not is_instance_valid(behind_unit) or behind_unit.current_health <= 0:
		return null
	var source_owner := effect_context.owner_player_id
	for idx in range(2, raw_args.size()):
		var arg: Variant = raw_args[idx]
		if arg is Dictionary and str((arg as Dictionary).get("kind", "")) == "ident":
			var tag := str((arg as Dictionary).get("name", ""))
			match tag:
				"ENEMY":
					if effect_context.get_owner_for_card(behind_unit) == source_owner:
						return null
				"ALLY":
					if effect_context.get_owner_for_card(behind_unit) != source_owner:
						return null
				"HERO":
					if behind_unit.card_type_enum != GameConstants.CardType.HERO:
						return null
				"EMPEROR":
					if behind_unit.card_type_enum != GameConstants.CardType.EMPEROR:
						return null
				"FACE_UP":
					if behind_unit.is_face_down:
						return null
	return behind_unit


func exec_swap_teams(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> bool:
	if raw_args.size() < 2 or effect_context.effect_manager == null:
		return false
	var list_a := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var list_b := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
	if list_a.is_empty() or list_b.is_empty():
		return false
	return effect_context.effect_manager.swap_unit_teams(list_a[0] as BaseCard, list_b[0] as BaseCard)


func exec_extend_artifact(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> bool:
	if raw_args.size() < 2 or effect_context.effect_manager == null:
		return false
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var extra_turns: int = int(eval_expr(raw_args[1], effect_context, scope))
	var extended_any := false
	for unit in targets:
		if effect_context.effect_manager.extend_artifact_duration(unit as BaseCard, extra_turns):
			extended_any = true
	return extended_any


func exec_remove_deathrattle(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> bool:
	if raw_args.is_empty() or effect_context.effect_manager == null:
		return false
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var removed_any := false
	for unit in targets:
		if effect_context.effect_manager.remove_deathrattle(unit as BaseCard):
			removed_any = true
	return removed_any


func exec_grant_deathrattle(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2 or effect_context.effect_manager == null:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var summon_card_id: String = str(eval_expr(raw_args[1], effect_context, scope))
	for unit in targets:
		effect_context.effect_manager.grant_summon_deathrattle(unit as BaseCard, summon_card_id)


func exec_copy_deathrattle(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2 or effect_context.effect_manager == null:
		return
	var dest_list := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var src_list := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
	if dest_list.is_empty() or src_list.is_empty():
		return
	effect_context.effect_manager.copy_deathrattle(dest_list[0] as BaseCard, src_list[0] as BaseCard)


func exec_destroy_and_move(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2 or effect_context.effect_manager == null:
		return
	var movers := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var victims := to_unit_array(eval_expr(raw_args[1], effect_context, scope))
	if movers.is_empty() or victims.is_empty():
		return
	var mover: BaseCard = movers[0] as BaseCard
	var victim: BaseCard = victims[0] as BaseCard
	if not is_instance_valid(mover) or not is_instance_valid(victim):
		return
	var target_pos := get_unit_grid_position(victim)
	var destroy_act := DestroyAction.new()
	destroy_act.execute(effect_context, [victim])
	if target_pos != Vector2i(-1, -1) and is_instance_valid(mover) and mover.current_health > 0:
		effect_context.effect_manager.move_unit_to_grid_pos(mover, target_pos)


func exec_buff_card_permanent(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty() or effect_context.effect_manager == null:
		return
	var card_id: String = str(eval_expr(raw_args[0], effect_context, scope))
	var atk_delta: int = int(eval_expr(kwargs["atk"], effect_context, scope)) if kwargs.has("atk") else 0
	var hp_delta: int = int(eval_expr(kwargs["hp"], effect_context, scope)) if kwargs.has("hp") else 0
	effect_context.effect_manager.add_persistent_card_buff(effect_context.owner_player_id, card_id, atk_delta, hp_delta)


func exec_summon_random_hero(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.is_empty() or effect_context.effect_manager == null:
		return
	var target_cost: int = maxi(0, int(eval_expr(raw_args[0], effect_context, scope)))
	var picked := CardCatalog.pick_random_hero_by_cost(target_cost)
	if picked == null:
		return
	var act := SummonUnitAction.new()
	act.token_id = picked.id
	act.token_template = picked.clone_for_match()
	act.token_attack = picked.attack
	act.token_health = picked.health
	act.token_innate_statuses = picked.innate_statuses.duplicate()
	act.randomize_slots = true
	act.summon_count = 1
	act.execute(effect_context, [])


func exec_set_hp(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if raw_args.size() < 2:
		return
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var new_hp: int = maxi(1, int(eval_expr(raw_args[1], effect_context, scope)))
	var raise_max := bool(eval_expr(kwargs["raise_max"], effect_context, scope)) if kwargs.has("raise_max") else true
	for unit in targets:
		if not is_instance_valid(unit) or unit.current_health <= 0:
			continue
		var old_hp: int = unit.current_health
		if raise_max and new_hp > unit.base_health:
			unit.base_health = new_hp
		if raise_max and new_hp > unit.max_health:
			unit.max_health = new_hp
		unit.current_health = new_hp if raise_max else mini(unit.base_health, new_hp)
		unit._update_health_visual()
		unit.emit_signal("health_changed", unit.current_health, old_hp, unit)
	if effect_context != null and effect_context.effect_manager != null and effect_context.effect_manager.has_method("refresh_continuous_auras"):
		effect_context.effect_manager.refresh_continuous_auras()


func exec_move_random_step(raw_args: Array, effect_context: EffectContext, scope: Dictionary) -> bool:
	if raw_args.is_empty() or effect_context.effect_manager == null:
		return false
	var targets := to_unit_array(eval_expr(raw_args[0], effect_context, scope))
	var moved_any := false
	for unit in targets:
		if effect_context.effect_manager.move_unit_random_step(unit as BaseCard):
			moved_any = true
	return moved_any


func exec_cost_aura(raw_args: Array, kwargs: Dictionary, effect_context: EffectContext, scope: Dictionary) -> void:
	if effect_context == null or effect_context.effect_manager == null or not effect_context.effect_manager._is_collecting_aura:
		return
	var team_filter := GameConstants.TargetTeam.ANY
	var card_type_filter: int = -1
	var cost_delta: int = 0
	for arg in raw_args:
		if arg is Dictionary and str((arg as Dictionary).get("kind", "")) == "ident":
			var tag := str((arg as Dictionary).get("name", ""))
			match tag:
				"ANY": team_filter = GameConstants.TargetTeam.ANY
				"ALLY": team_filter = GameConstants.TargetTeam.ALLY
				"ENEMY": team_filter = GameConstants.TargetTeam.ENEMY
				"HERO": card_type_filter = int(GameConstants.CardType.HERO)
				"SPELL": card_type_filter = int(GameConstants.CardType.SPELL)
				"ARTIFACT": card_type_filter = int(GameConstants.CardType.ARTIFACT)
				"PLOY": card_type_filter = int(GameConstants.CardType.PLOY)
		else:
			cost_delta = int(eval_expr(arg, effect_context, scope))
	if kwargs.has("delta"):
		cost_delta = int(eval_expr(kwargs["delta"], effect_context, scope))
	effect_context.effect_manager.record_aura_entry({
		"kind": "cost",
		"target": effect_context.source_card,
		"team": team_filter,
		"card_type": card_type_filter,
		"delta": cost_delta,
	})
