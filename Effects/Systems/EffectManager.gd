class_name EffectManager
extends RefCounted

## Event-driven FIFO effect resolver with recursion depth protection.

const MAX_QUEUE_DEPTH := 32
const ZONE_MANAGER_SCRIPT := preload("res://Shared/Effects/Systems/ZoneManager.gd")

var game_board: Variant = null
var card_manager: Variant = null
var status_system: StatusSystem = StatusSystem.new()
var damage_system: DamageSystem = DamageSystem.new()
var zone_manager = ZONE_MANAGER_SCRIPT.new()

var _registered_units: Array[BaseCard] = []
var _effect_queue: Array = []
var _is_resolving: bool = false
var _depth_counter: int = 0
var _last_hero_battlecry_by_player: Dictionary = {}
var summon_handler: Callable = Callable()
var death_animation_defer_handler: Callable = Callable()
var script_hook_log: Array = []
var _delayed_turn_effects: Array = []
var _temporary_stat_buffs: Array = []
var _timed_ploys: Array = []


func _init() -> void:
	status_system.effect_manager = self
	damage_system.status_system = status_system
	damage_system.effect_manager = self
	zone_manager.effect_manager = self


func register_unit(unit: BaseCard) -> void:
	if is_instance_valid(unit) and not _registered_units.has(unit):
		_registered_units.append(unit)


func apply_innate_statuses(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.card_data == null or unit.is_face_down:
		return
	for status_type in unit.card_data.innate_statuses:
		if status_type != GameConstants.StatusType.NONE:
			status_system.apply_status(unit, status_type, GameConstants.EffectDuration.PERMANENT)


func unregister_unit(unit: BaseCard) -> void:
	_registered_units.erase(unit)
	clear_timed_ploy(unit)
	status_system.clear_unit(unit)
	damage_system.clear_redirections_for(unit)
	damage_system.clear_min_hp_clamp(unit)


func clear_timed_ploy(unit: BaseCard) -> void:
	var kept: Array = []
	for entry in _timed_ploys:
		var ploy_unit: BaseCard = entry["unit"]
		if is_instance_valid(ploy_unit) and ploy_unit != unit:
			kept.append(entry)
	_timed_ploys = kept


func get_timed_ploy_turns_remaining(unit: BaseCard) -> int:
	for entry in _timed_ploys:
		if entry["unit"] == unit:
			return int(entry["turns_remaining"])
	return -1


func equip_artifact(unit: BaseCard, artifact_template: ArtifactData) -> bool:
	if not is_instance_valid(unit) or artifact_template == null:
		return false
	if artifact_template.allowed_target_type == GameConstants.TargetType.EMPEROR and not unit.is_emperor_card:
		return false

	if unit.equipped_artifact != null:
		remove_equipped_artifact(unit)

	var artifact_clone := artifact_template.clone_for_match()
	unit.equipped_artifact = artifact_clone
	unit.current_attack = max(0, unit.current_attack + artifact_clone.bonus_attack)
	unit._update_attack_visual()

	var effect_context := build_context(unit, GameConstants.EffectTrigger.ON_EQUIP)
	enqueue_artifact_effects(unit, artifact_clone, GameConstants.EffectTrigger.ON_EQUIP, effect_context)
	drain_queue()
	return true


func remove_equipped_artifact(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.equipped_artifact == null:
		return
	var artifact_instance := unit.equipped_artifact
	unit.current_attack = max(0, unit.current_attack - artifact_instance.bonus_attack)
	unit.equipped_artifact = null
	unit._update_attack_visual()


func on_flip_down(unit: BaseCard) -> void:
	if not is_instance_valid(unit):
		return
	remove_equipped_artifact(unit)
	status_system.clear_temporary_on_flip_down(unit)
	unit.reset_dynamic_stats_to_base()
	unit.revealed_to_players.clear()


func set_face_down(unit: BaseCard) -> void:
	if not is_instance_valid(unit):
		return
	on_flip_down(unit)
	unit.is_face_down = true


func peek_unit(unit: BaseCard, viewer_player_id: int) -> void:
	if not is_instance_valid(unit) or not unit.is_face_down:
		return
	if not unit.revealed_to_players.has(viewer_player_id):
		unit.revealed_to_players.append(viewer_player_id)


func silent_flip_up(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or not unit.is_face_down:
		return
	unit.revealed_to_players.clear()
	unit.is_face_down = false


func resolve_card_entry_or_flip(
	unit: BaseCard,
	is_entering_board: bool,
	trigger_source: GameConstants.TriggerSource,
	selected_target: Variant = null,
	is_silent: bool = false
) -> void:
	if not is_instance_valid(unit) or unit.card_data == null:
		return
	register_unit(unit)
	if unit.card_type_enum == GameConstants.CardType.PLOY and unit.card_data.ploy_subtype == GameConstants.PloySubtype.PLOY_UNIT and is_entering_board:
		register_timed_ploy(unit, unit.get_owner_player_id(), 3)

	if is_entering_board:
		if unit.is_face_down:
			return
		apply_innate_statuses(unit)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_FACE_UP_ENTRY, selected_target)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ENTER, selected_target)
		return

	# Flipping from face-down -> face-up
	unit.revealed_to_players.clear()
	unit.is_face_down = false
	if is_silent:
		return

	var is_active_flip := (trigger_source == GameConstants.TriggerSource.PLAYER_CHOICE)
	apply_innate_statuses(unit)
	if is_active_flip:
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ACTIVE_FLIP, selected_target)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_FLIP_UP, selected_target)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ENTER, selected_target)
	else:
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_PASSIVE_FLIP, selected_target)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_FLIP_UP, selected_target)

	# Auto-remove Switch / Trap Ploys after their flip resolves
	if unit.card_type_enum == GameConstants.CardType.PLOY:
		var subtype := unit.card_data.ploy_subtype
		if (subtype == GameConstants.PloySubtype.SWITCH and is_active_flip) or (subtype == GameConstants.PloySubtype.TRAP and not is_active_flip):
			unit.current_health = 0
			handle_unit_lethal(unit, build_context(unit, GameConstants.EffectTrigger.ON_DEATH))


func register_timed_ploy(unit: BaseCard, owner_player_id: int, turns_remaining: int = 3) -> void:
	if not is_instance_valid(unit):
		return
	for entry in _timed_ploys:
		if entry["unit"] == unit:
			entry["turns_remaining"] = maxi(1, turns_remaining)
			return
	_timed_ploys.append({
		"unit": unit,
		"owner_player_id": owner_player_id,
		"turns_remaining": maxi(1, turns_remaining),
	})


func tick_timed_ploys(ending_player_id: int) -> Array[BaseCard]:
	var remaining: Array = []
	var expired: Array[BaseCard] = []
	for entry in _timed_ploys:
		var ploy_unit: BaseCard = entry["unit"]
		if not is_instance_valid(ploy_unit):
			continue
		if int(entry["owner_player_id"]) == ending_player_id:
			entry["turns_remaining"] = int(entry["turns_remaining"]) - 1
			if int(entry["turns_remaining"]) <= 0:
				expired.append(ploy_unit)
			else:
				remaining.append(entry)
		else:
			remaining.append(entry)
	_timed_ploys = remaining
	for expired_ploy in expired:
		if is_instance_valid(expired_ploy):
			expired_ploy.current_health = 0
			handle_unit_lethal(expired_ploy, build_context(expired_ploy, GameConstants.EffectTrigger.ON_DEATH))
	return expired


func needs_target_selection(card_data: CardData, trigger: GameConstants.EffectTrigger, effect_context: EffectContext) -> bool:
	if card_data == null:
		return false
	for card_effect in card_data.effects:
		if card_effect == null or card_effect.trigger != trigger or card_effect.target_selector == null:
			continue
		if card_effect.target_selector.requires_player_selection():
			# Whiff-safe: only prompt if at least 1 valid candidate exists
			if not card_effect.target_selector.get_candidates(effect_context).is_empty():
				return true
	return false


func trigger_card_effects(
	source_card: BaseCard,
	trigger: GameConstants.EffectTrigger,
	selected_target: Variant = null,
	extra_context: Dictionary = {}
) -> void:
	if not is_instance_valid(source_card) or source_card.card_data == null:
		return
	register_unit(source_card)
	if (trigger == GameConstants.EffectTrigger.ON_ENTER or trigger == GameConstants.EffectTrigger.ON_FLIP_UP) and not source_card.is_face_down:
		apply_innate_statuses(source_card)
	var effect_context := build_context(source_card, trigger, selected_target, extra_context)
	enqueue_card_data_effects(source_card, source_card.card_data, trigger, effect_context)
	if source_card.equipped_artifact != null:
		enqueue_artifact_effects(source_card, source_card.equipped_artifact, trigger, effect_context)
	if trigger == GameConstants.EffectTrigger.ON_ENTER and source_card.card_type_enum == GameConstants.CardType.HERO:
		record_hero_battlecry(source_card)
	drain_queue()


func summon_unit_on_slot(template_data: CardData, slot_node: Variant, owner_player_id: int) -> BaseCard:
	if template_data == null or slot_node == null or not summon_handler.is_valid():
		return null
	var spawned: BaseCard = summon_handler.call(template_data, slot_node, owner_player_id)
	return spawned


func record_script_hook(hook_name: String, args: Array, kwargs: Dictionary, effect_context: EffectContext) -> void:
	script_hook_log.append({
		"hook": hook_name,
		"args": args,
		"kwargs": kwargs,
		"owner_player_id": effect_context.owner_player_id,
		"source": effect_context.source_card.card_name if is_instance_valid(effect_context.source_card) else "",
	})
	var owner_id := effect_context.owner_player_id
	match hook_name:
		"draw":
			var draw_count: int = int(args[0]) if not args.is_empty() else 1
			var type_filter: int = -1
			var id_filter: String = str(kwargs.get("id", ""))
			if kwargs.has("type"):
				var type_name := str(kwargs["type"])
				if GameConstants.CardType.has(type_name):
					type_filter = int(GameConstants.CardType[type_name])
			zone_manager.draw_cards(owner_id, draw_count, type_filter, id_filter)
		"add_to_hand":
			if not args.is_empty():
				var add_count: int = int(kwargs.get("count", 1))
				var cost_delta: int = int(kwargs.get("cost_delta", 0))
				zone_manager.add_card_to_hand(owner_id, str(args[0]), add_count, cost_delta)
		"add_to_deck":
			if not args.is_empty():
				var deck_count: int = int(kwargs.get("count", 1))
				zone_manager.add_card_to_deck(owner_id, str(args[0]), deck_count)
		"summon_from_deck":
			var deck_id_filter: String = str(args[0]) if not args.is_empty() else ""
			var deck_type_filter: int = -1
			if kwargs.has("type"):
				var deck_type_name := str(kwargs["type"])
				if GameConstants.CardType.has(deck_type_name):
					deck_type_filter = int(GameConstants.CardType[deck_type_name])
			zone_manager.summon_from_deck(owner_id, deck_id_filter, deck_type_filter)
		"reduce_next_spell_cost":
			var reduction: int = 1
			if not args.is_empty() and (args[0] is int or args[0] is float):
				reduction = int(args[0])
			elif args.size() > 1 and (args[1] is int or args[1] is float):
				reduction = int(args[1])
			zone_manager.reduce_next_spell_cost(owner_id, reduction)
		"gain_ap":
			var ap_gain: int = int(args[0]) if not args.is_empty() else 1
			zone_manager.gain_ap(owner_id, ap_gain)
		"discard":
			var discard_count: int = int(args[0]) if not args.is_empty() else 1
			var discard_id: String = str(kwargs.get("id", ""))
			zone_manager.discard_cards(owner_id, discard_count, discard_id)


func replay_last_hero_battlecry(source_card: BaseCard, owner_player_id: int, selected_target: Variant = null) -> void:
	var recorded_data: CardData = _last_hero_battlecry_by_player.get(owner_player_id, null)
	if recorded_data == null:
		return
	var effect_context := build_context(source_card, GameConstants.EffectTrigger.ON_ENTER, selected_target)
	effect_context.owner_player_id = owner_player_id
	enqueue_card_data_effects(source_card, recorded_data, GameConstants.EffectTrigger.ON_ENTER, effect_context)
	drain_queue()


func replay_emperor_skill(owner_player_id: int, targets: Array) -> void:
	var temporary_context := build_context(null, GameConstants.EffectTrigger.PLAYER_ACTIVATION)
	temporary_context.owner_player_id = owner_player_id
	var emperor := temporary_context.get_emperor_for_player(owner_player_id)
	if not is_instance_valid(emperor) or emperor.card_data == null:
		return
	if targets.is_empty():
		var effect_context := build_context(emperor, GameConstants.EffectTrigger.PLAYER_ACTIVATION)
		enqueue_card_data_effects(emperor, emperor.card_data, GameConstants.EffectTrigger.PLAYER_ACTIVATION, effect_context)
	else:
		for target in targets:
			var effect_context := build_context(emperor, GameConstants.EffectTrigger.PLAYER_ACTIVATION, target)
			enqueue_card_data_effects(emperor, emperor.card_data, GameConstants.EffectTrigger.PLAYER_ACTIVATION, effect_context)
	drain_queue()


func record_hero_battlecry(hero_card: BaseCard) -> void:
	if hero_card.card_data == null:
		return
	for card_effect in hero_card.card_data.effects:
		if card_effect != null and card_effect.trigger == GameConstants.EffectTrigger.ON_ENTER:
			for act in card_effect.actions:
				if act is ReplayEffectAction:
					return
			_last_hero_battlecry_by_player[hero_card.get_owner_player_id()] = hero_card.card_data.clone_for_match()
			return


func trigger_spell_activation(spell_data: CardData, owner_player_id: int, selected_target: Variant = null) -> void:
	if spell_data == null:
		return
	var effect_context := build_context(null, GameConstants.EffectTrigger.ON_ACTIVATE, selected_target)
	effect_context.owner_player_id = owner_player_id
	for card_effect in spell_data.effects:
		if card_effect != null and card_effect.trigger == GameConstants.EffectTrigger.ON_ACTIVATE:
			_effect_queue.append({"effect": card_effect, "effect_context": effect_context})
	drain_queue()


func check_before_damaged_negated(
	target_unit: BaseCard,
	attacker: BaseCard,
	amount: int,
	_parent_ctx: EffectContext,
	is_retaliation: bool = false
) -> bool:
	if not is_instance_valid(target_unit) or target_unit.card_data == null or target_unit.is_face_down:
		return false
	if status_system != null and status_system.has_status(target_unit, GameConstants.StatusType.SILENCED):
		return false
	var before_ctx := build_context(target_unit, GameConstants.EffectTrigger.ON_BEFORE_DAMAGED, null, {
		"attacker": attacker,
		"damage_amount": amount,
		"is_retaliation": is_retaliation,
	})
	for card_effect in target_unit.card_data.effects:
		if card_effect == null or card_effect.trigger != GameConstants.EffectTrigger.ON_BEFORE_DAMAGED:
			continue
		for action in card_effect.actions:
			if action is ScriptedEffectAction:
				action.execute(before_ctx, [])
				if before_ctx.damage_negated:
					return true
	return false


func notify_unit_retaliated(defender: BaseCard, attacker: BaseCard, amount: int) -> void:
	if not is_instance_valid(defender) or defender.card_data == null:
		return
	var retaliate_ctx := build_context(defender, GameConstants.EffectTrigger.ON_RETALIATE, attacker, {
		"attacker": attacker,
		"damage_amount": amount,
		"is_retaliation": true,
	})
	enqueue_card_data_effects(defender, defender.card_data, GameConstants.EffectTrigger.ON_RETALIATE, retaliate_ctx)
	if defender.equipped_artifact != null:
		enqueue_artifact_effects(defender, defender.equipped_artifact, GameConstants.EffectTrigger.ON_RETALIATE, retaliate_ctx)
	drain_queue()


func unequip_artifact(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.equipped_artifact == null:
		return
	unit.current_attack = maxi(0, unit.current_attack - unit.equipped_artifact.bonus_attack)
	unit.equipped_artifact = null
	unit._update_attack_visual()
	unit._update_health_visual()


func teleport_unit_random(
	unit: BaseCard,
	leave_token_id: String,
	token_atk: int,
	token_hp: int,
	transfer_status: bool,
	effect_context: EffectContext
) -> bool:
	if not is_instance_valid(unit) or game_board == null or not ("board_slots" in game_board):
		return false
	var incoming_status: GameConstants.StatusType = effect_context.status_applied if effect_context != null else GameConstants.StatusType.NONE
	# Satan is effectively immune to incoming debuffs (status is removed from Satan even if board is full)
	if transfer_status and incoming_status != GameConstants.StatusType.NONE and status_system != null:
		status_system.remove_status(unit, incoming_status, null)

	var empty_slots: Array = []
	for col in game_board.board_slots:
		for slot in col:
			# Snares do not occupy slots (is_occupied stays false), so Snare tiles count as empty
			if slot != null and not slot.is_occupied:
				empty_slots.append(slot)

	if empty_slots.is_empty():
		return false

	var old_slot: Variant = unit.card_is_in_slot
	var dest_slot: Variant = empty_slots[randi() % empty_slots.size()]

	if is_instance_valid(old_slot):
		old_slot.is_occupied = false
		old_slot.card_in_slot = null
	dest_slot.is_occupied = true
	dest_slot.card_in_slot = unit
	unit.card_is_in_slot = dest_slot

	if not leave_token_id.is_empty() and is_instance_valid(old_slot) and not old_slot.is_occupied:
		var template := CardCatalog.find_card_template(leave_token_id)
		var token_data: CardData = template.clone_for_match() if template != null else CardData.new()
		if template == null:
			token_data.id = leave_token_id
			token_data.display_name = leave_token_id
			token_data.card_type = GameConstants.CardType.HERO
		if token_atk >= 0:
			token_data.attack = token_atk
		if token_hp >= 0:
			token_data.health = token_hp
		var owner_pid: int = unit.get_owner_player_id()
		var spawned_token: BaseCard = summon_unit_on_slot(token_data, old_slot, owner_pid)
		if is_instance_valid(spawned_token) and transfer_status and incoming_status != GameConstants.StatusType.NONE and status_system != null:
			status_system.apply_status(spawned_token, incoming_status, GameConstants.EffectDuration.PERMANENT, 1, null)
	return true


func notify_unit_damaged(damaged_unit: BaseCard, attacker: BaseCard, amount: int, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(damaged_unit):
		return
	var effect_context := build_context(damaged_unit, GameConstants.EffectTrigger.ON_DAMAGED, null, {
		"attacker": attacker,
		"damage_amount": amount,
	})
	if damaged_unit.card_data != null:
		enqueue_card_data_effects(damaged_unit, damaged_unit.card_data, GameConstants.EffectTrigger.ON_DAMAGED, effect_context)
	if damaged_unit.equipped_artifact != null:
		enqueue_artifact_effects(damaged_unit, damaged_unit.equipped_artifact, GameConstants.EffectTrigger.ON_DAMAGED, effect_context)
	drain_queue()


func notify_status_applied(unit: BaseCard, status: GameConstants.StatusType, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(unit) or unit.card_data == null:
		return
	var effect_context := build_context(unit, GameConstants.EffectTrigger.ON_STATUS_APPLIED, null, {
		"status_applied": status,
	})
	enqueue_card_data_effects(unit, unit.card_data, GameConstants.EffectTrigger.ON_STATUS_APPLIED, effect_context)
	drain_queue()


func notify_status_lost(unit: BaseCard, status: GameConstants.StatusType, _parent_context: EffectContext) -> void:
	if not is_instance_valid(unit):
		return
	var effect_context := build_context(unit, GameConstants.EffectTrigger.ON_STATUS_LOST, null, {
		"status_applied": status,
	})
	if unit.card_data != null:
		enqueue_card_data_effects(unit, unit.card_data, GameConstants.EffectTrigger.ON_STATUS_LOST, effect_context)


func handle_unit_lethal(dead_unit: BaseCard, _parent_context: EffectContext) -> void:
	if not is_instance_valid(dead_unit) or dead_unit.has_meta("lethal_handled"):
		return
	dead_unit.set_meta("lethal_handled", true)
	var death_slot: Variant = dead_unit.card_is_in_slot
	# BasicRule: Deathrattle fires whether the unit dies face-up OR face-down.
	var has_deathrattle := dead_unit.card_data != null and has_trigger_effects(dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH)
	if has_deathrattle:
		var effect_context := build_context(dead_unit, GameConstants.EffectTrigger.ON_DEATH)
		if death_animation_defer_handler.is_valid():
			var fire_deathrattle := func() -> void:
				if not is_instance_valid(dead_unit) or dead_unit.card_data == null:
					return
				var previous_slot: Variant = dead_unit.card_is_in_slot
				dead_unit.card_is_in_slot = death_slot
				enqueue_card_data_effects(dead_unit, dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH, effect_context)
				drain_queue()
				dead_unit.card_is_in_slot = previous_slot
			death_animation_defer_handler.call(dead_unit, fire_deathrattle)
		else:
			enqueue_card_data_effects(dead_unit, dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH, effect_context)
			drain_queue()
	if is_instance_valid(dead_unit.card_is_in_slot):
		dead_unit.card_is_in_slot.is_occupied = false
		dead_unit.card_is_in_slot.card_in_slot = null
		dead_unit.card_is_in_slot = null
	damage_system.clear_redirections_for(dead_unit)
	damage_system.clear_min_hp_clamps_from(dead_unit)
	unregister_unit(dead_unit)


func has_trigger_effects(card_data: CardData, trigger: GameConstants.EffectTrigger) -> bool:
	if card_data == null:
		return false
	for card_effect in card_data.effects:
		if card_effect != null and card_effect.trigger == trigger:
			return true
	return false


func on_turn_start(player_id: int) -> void:
	status_system.tick_turn_start(player_id)
	damage_system.tick_turn_start(player_id)
	expire_temporary_stat_buffs("turn_start", player_id)
	process_delayed_turn_effects("turn_start", player_id)
	for unit in _registered_units.duplicate():
		if is_instance_valid(unit) and unit.get_owner_player_id() == player_id:
			trigger_card_effects(unit, GameConstants.EffectTrigger.ON_START_TURN)


func on_turn_end(player_id: int) -> void:
	for unit in _registered_units.duplicate():
		if is_instance_valid(unit) and unit.get_owner_player_id() == player_id:
			trigger_card_effects(unit, GameConstants.EffectTrigger.ON_END_TURN)
	process_delayed_turn_effects("turn_end", player_id)
	expire_temporary_stat_buffs("turn_end", player_id)
	tick_timed_ploys(player_id)
	damage_system.tick_turn_end(player_id)
	status_system.tick_turn_end(player_id)


func schedule_delayed_effect(
	trigger_event: String,
	owner_player_id: int,
	turns_delay: int,
	statements: Array,
	effect_context: EffectContext,
	scope: Dictionary
) -> void:
	_delayed_turn_effects.append({
		"trigger_event": trigger_event,
		"owner_player_id": owner_player_id,
		"turns_remaining": maxi(0, turns_delay),
		"statements": statements.duplicate(true),
		"effect_context": effect_context,
		"scope": scope.duplicate(),
	})


func process_delayed_turn_effects(trigger_event: String, player_id: int) -> void:
	var remaining: Array = []
	var to_fire: Array = []
	for entry in _delayed_turn_effects:
		if entry["trigger_event"] == trigger_event and entry["owner_player_id"] == player_id:
			entry["turns_remaining"] = int(entry["turns_remaining"]) - 1
			if int(entry["turns_remaining"]) <= 0:
				to_fire.append(entry)
			else:
				remaining.append(entry)
		else:
			remaining.append(entry)
	_delayed_turn_effects = remaining

	for entry in to_fire:
		var runner := ScriptedEffectAction.new()
		runner.statements = entry["statements"]
		var saved_ctx: EffectContext = entry["effect_context"]
		saved_ctx.extra_units = _registered_units.duplicate()
		runner.execute_block(runner.statements, saved_ctx, entry["scope"])


func register_temporary_stat_buff(unit: BaseCard, owner_player_id: int, atk_delta: int, hp_delta: int, duration_mode: int) -> void:
	if not is_instance_valid(unit) or duration_mode == GameConstants.EffectDuration.PERMANENT:
		return
	var expire_event := "turn_start" if duration_mode == GameConstants.EffectDuration.UNTIL_NEXT_TURN else "turn_end"
	_temporary_stat_buffs.append({
		"unit": unit,
		"owner_player_id": owner_player_id,
		"atk_delta": atk_delta,
		"hp_delta": hp_delta,
		"expire_event": expire_event,
	})


func expire_temporary_stat_buffs(event_name: String, player_id: int) -> void:
	var remaining: Array = []
	for entry in _temporary_stat_buffs:
		var unit: BaseCard = entry["unit"]
		if not is_instance_valid(unit):
			continue
		if entry["expire_event"] == event_name and entry["owner_player_id"] == player_id:
			unit.current_attack = maxi(0, unit.current_attack - int(entry["atk_delta"]))
			unit.current_health = maxi(1, unit.current_health - int(entry["hp_delta"])) if unit.current_health > 0 else 0
			unit._update_attack_visual()
			unit._update_health_visual()
		else:
			remaining.append(entry)
	_temporary_stat_buffs = remaining


func build_context(
	source_card: BaseCard,
	trigger: GameConstants.EffectTrigger,
	selected_target: Variant = null,
	extra: Dictionary = {}
) -> EffectContext:
	var effect_context := EffectContext.new()
	effect_context.game_board = game_board
	effect_context.card_manager = card_manager
	effect_context.effect_manager = self
	effect_context.damage_system = damage_system
	effect_context.status_system = status_system
	effect_context.source_card = source_card
	effect_context.owner_player_id = (1 if source_card.is_player_card else 2) if is_instance_valid(source_card) else 0
	effect_context.selected_target = selected_target
	effect_context.trigger = trigger
	effect_context.extra_units = _registered_units.duplicate()
	if extra.has("attacker"):
		effect_context.attacker = extra["attacker"]
	if extra.has("trigger_unit"):
		effect_context.trigger_unit = extra["trigger_unit"]
	if extra.has("damage_amount"):
		effect_context.damage_amount = extra["damage_amount"]
	if extra.has("is_retaliation"):
		effect_context.is_retaliation = bool(extra["is_retaliation"])
	if extra.has("status_applied"):
		effect_context.status_applied = extra["status_applied"]
	return effect_context


func enqueue_card_data_effects(unit: BaseCard, data: CardData, trigger: GameConstants.EffectTrigger, effect_context: EffectContext) -> void:
	if status_system != null and status_system.has_status(unit, GameConstants.StatusType.SILENCED):
		return
	for card_effect in data.effects:
		if card_effect == null or card_effect.trigger != trigger:
			continue
		if card_effect.requires_face_up and unit.is_face_down and trigger != GameConstants.EffectTrigger.ON_DEATH:
			continue
		_effect_queue.append({"effect": card_effect, "effect_context": effect_context})


func enqueue_artifact_effects(unit: BaseCard, artifact_instance: ArtifactData, trigger: GameConstants.EffectTrigger, effect_context: EffectContext) -> void:
	for card_effect in artifact_instance.effects:
		if card_effect == null or card_effect.trigger != trigger:
			continue
		if card_effect.requires_face_up and unit.is_face_down and trigger != GameConstants.EffectTrigger.ON_DEATH:
			continue
		_effect_queue.append({"effect": card_effect, "effect_context": effect_context})


func drain_queue() -> void:
	if _is_resolving:
		return
	_is_resolving = true
	_depth_counter = 0

	while not _effect_queue.is_empty():
		if _depth_counter >= MAX_QUEUE_DEPTH:
			push_warning("EffectManager: Hit MAX_QUEUE_DEPTH (%d), aborting remaining queue." % MAX_QUEUE_DEPTH)
			_effect_queue.clear()
			break
		_depth_counter += 1
		var item: Dictionary = _effect_queue.pop_front()
		var card_effect: CardEffect = item["effect"]
		var effect_context: EffectContext = item["effect_context"]
		execute_single_effect(card_effect, effect_context)

	_is_resolving = false


func execute_single_effect(card_effect: CardEffect, effect_context: EffectContext) -> void:
	effect_context.extra_units = _registered_units.duplicate()
	if card_effect.target_selector == null:
		for action in card_effect.actions:
			if action is ScriptedEffectAction:
				action.execute(effect_context, [])
		return
	var targets := card_effect.target_selector.resolve_targets(effect_context)
	if targets.is_empty():
		return

	# Check global conditions (source-focused) and filter per-target conditions
	var valid_targets: Array = []
	for t in targets:
		var ok := true
		for effect_condition in card_effect.conditions:
			if effect_condition != null and not effect_condition.is_met(effect_context, t):
				ok = false
				break
		if ok:
			valid_targets.append(t)

	if valid_targets.is_empty():
		return

	for action in card_effect.actions:
		if action != null:
			action.execute(effect_context, valid_targets)
