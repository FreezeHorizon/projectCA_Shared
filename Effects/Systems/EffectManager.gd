class_name EffectManager
extends RefCounted

## Event-driven FIFO effect resolver with recursion depth protection.

const MAX_QUEUE_DEPTH := 32

var game_board: Variant = null
var card_manager: Variant = null
var status_system: StatusSystem = StatusSystem.new()
var damage_system: DamageSystem = DamageSystem.new()

var _registered_units: Array[BaseCard] = []
var _effect_queue: Array = []
var _is_resolving: bool = false
var _depth_counter: int = 0


func _init() -> void:
	status_system.effect_manager = self
	damage_system.status_system = status_system
	damage_system.effect_manager = self


func register_unit(unit: BaseCard) -> void:
	if is_instance_valid(unit) and not _registered_units.has(unit):
		_registered_units.append(unit)


func unregister_unit(unit: BaseCard) -> void:
	_registered_units.erase(unit)
	status_system.clear_unit(unit)
	damage_system.clear_redirections_for(unit)
	damage_system.clear_min_hp_clamp(unit)


func equip_artifact(unit: BaseCard, artifact_template: ArtifactData) -> bool:
	if not is_instance_valid(unit) or artifact_template == null:
		return false
	if artifact_template.allowed_target_type == GameConstants.TargetType.EMPEROR and not unit.is_emperor_card:
		return false

	var inst := artifact_template.clone_for_match()
	unit.equipped_artifact = inst
	unit.current_attack = max(0, unit.current_attack + inst.bonus_attack)
	unit._update_attack_visual()

	var ctx := _build_context(unit, GameConstants.EffectTrigger.ON_EQUIP)
	_enqueue_artifact_effects(unit, inst, GameConstants.EffectTrigger.ON_EQUIP, ctx)
	_drain_queue()
	return true


func remove_equipped_artifact(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.equipped_artifact == null:
		return
	var art := unit.equipped_artifact
	unit.current_attack = max(0, unit.current_attack - art.bonus_attack)
	unit.equipped_artifact = null
	unit._update_attack_visual()


func on_flip_down(unit: BaseCard) -> void:
	if not is_instance_valid(unit):
		return
	remove_equipped_artifact(unit)
	status_system.clear_temporary_on_flip_down(unit)
	unit.reset_dynamic_stats_to_base()


func needs_target_selection(card_data: CardData, trigger: GameConstants.EffectTrigger, ctx: EffectContext) -> bool:
	if card_data == null:
		return false
	for eff in card_data.effects:
		if eff == null or eff.trigger != trigger or eff.target_selector == null:
			continue
		if eff.target_selector.requires_player_selection():
			# Whiff-safe: only prompt if at least 1 valid candidate exists
			if not eff.target_selector.get_candidates(ctx).is_empty():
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
	var ctx := _build_context(source_card, trigger, selected_target, extra_context)
	_enqueue_card_data_effects(source_card, source_card.card_data, trigger, ctx)
	if source_card.equipped_artifact != null:
		_enqueue_artifact_effects(source_card, source_card.equipped_artifact, trigger, ctx)
	_drain_queue()


func trigger_spell_activation(spell_data: CardData, owner_player_id: int, selected_target: Variant = null) -> void:
	if spell_data == null:
		return
	var ctx := _build_context(null, GameConstants.EffectTrigger.ON_ACTIVATE, selected_target)
	ctx.owner_player_id = owner_player_id
	for eff in spell_data.effects:
		if eff != null and eff.trigger == GameConstants.EffectTrigger.ON_ACTIVATE:
			_effect_queue.append({"effect": eff, "ctx": ctx})
	_drain_queue()


func notify_unit_damaged(damaged_unit: BaseCard, attacker: BaseCard, amount: int, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(damaged_unit) or damaged_unit.card_data == null:
		return
	var ctx := _build_context(damaged_unit, GameConstants.EffectTrigger.ON_DAMAGED, null, {
		"attacker": attacker,
		"damage_amount": amount,
	})
	_enqueue_card_data_effects(damaged_unit, damaged_unit.card_data, GameConstants.EffectTrigger.ON_DAMAGED, ctx)
	if damaged_unit.equipped_artifact != null:
		_enqueue_artifact_effects(damaged_unit, damaged_unit.equipped_artifact, GameConstants.EffectTrigger.ON_DAMAGED, ctx)


func notify_status_applied(unit: BaseCard, status: GameConstants.StatusType, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(unit) or unit.card_data == null:
		return
	var ctx := _build_context(unit, GameConstants.EffectTrigger.ON_STATUS_APPLIED, null, {
		"status_applied": status,
	})
	_enqueue_card_data_effects(unit, unit.card_data, GameConstants.EffectTrigger.ON_STATUS_APPLIED, ctx)


func notify_status_lost(unit: BaseCard, status: GameConstants.StatusType, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(unit):
		return
	var ctx := _build_context(unit, GameConstants.EffectTrigger.ON_STATUS_LOST, null, {
		"status_applied": status,
	})
	if unit.card_data != null:
		_enqueue_card_data_effects(unit, unit.card_data, GameConstants.EffectTrigger.ON_STATUS_LOST, ctx)


func handle_unit_lethal(dead_unit: BaseCard, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(dead_unit):
		return
	if dead_unit.card_data != null and not dead_unit.is_face_down:
		var ctx := _build_context(dead_unit, GameConstants.EffectTrigger.ON_DEATH)
		_enqueue_card_data_effects(dead_unit, dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH, ctx)
	if is_instance_valid(dead_unit.card_is_in_slot):
		dead_unit.card_is_in_slot.is_occupied = false
		dead_unit.card_is_in_slot.card_in_slot = null
		dead_unit.card_is_in_slot = null
	unregister_unit(dead_unit)


func on_turn_start(player_id: int) -> void:
	status_system.tick_turn_start(player_id)
	for unit in _registered_units.duplicate():
		if is_instance_valid(unit) and unit.get_owner_player_id() == player_id:
			trigger_card_effects(unit, GameConstants.EffectTrigger.ON_START_TURN)


func on_turn_end(player_id: int) -> void:
	for unit in _registered_units.duplicate():
		if is_instance_valid(unit) and unit.get_owner_player_id() == player_id:
			trigger_card_effects(unit, GameConstants.EffectTrigger.ON_END_TURN)
	status_system.tick_turn_end(player_id)


func _build_context(
	source_card: BaseCard,
	trigger: GameConstants.EffectTrigger,
	selected_target: Variant = null,
	extra: Dictionary = {}
) -> EffectContext:
	var ctx := EffectContext.new()
	ctx.game_board = game_board
	ctx.card_manager = card_manager
	ctx.effect_manager = self
	ctx.damage_system = damage_system
	ctx.status_system = status_system
	ctx.source_card = source_card
	ctx.owner_player_id = (1 if source_card.is_player_card else 2) if is_instance_valid(source_card) else 0
	ctx.selected_target = selected_target
	ctx.trigger = trigger
	ctx.extra_units = _registered_units.duplicate()
	if extra.has("attacker"):
		ctx.attacker = extra["attacker"]
	if extra.has("trigger_unit"):
		ctx.trigger_unit = extra["trigger_unit"]
	if extra.has("damage_amount"):
		ctx.damage_amount = extra["damage_amount"]
	if extra.has("status_applied"):
		ctx.status_applied = extra["status_applied"]
	return ctx


func _enqueue_card_data_effects(unit: BaseCard, data: CardData, trigger: GameConstants.EffectTrigger, ctx: EffectContext) -> void:
	for eff in data.effects:
		if eff == null or eff.trigger != trigger:
			continue
		if eff.requires_face_up and unit.is_face_down:
			continue
		_effect_queue.append({"effect": eff, "ctx": ctx})


func _enqueue_artifact_effects(unit: BaseCard, art: ArtifactData, trigger: GameConstants.EffectTrigger, ctx: EffectContext) -> void:
	for eff in art.effects:
		if eff == null or eff.trigger != trigger:
			continue
		if eff.requires_face_up and unit.is_face_down:
			continue
		_effect_queue.append({"effect": eff, "ctx": ctx})


func _drain_queue() -> void:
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
		var eff: CardEffect = item["effect"]
		var ctx: EffectContext = item["ctx"]
		_execute_single_effect(eff, ctx)

	_is_resolving = false


func _execute_single_effect(eff: CardEffect, ctx: EffectContext) -> void:
	if eff.target_selector == null:
		return
	# Refresh live registered units into context before target resolution
	ctx.extra_units = _registered_units.duplicate()
	var targets := eff.target_selector.resolve_targets(ctx)
	if targets.is_empty():
		return

	# Check global conditions (source-focused) and filter per-target conditions
	var valid_targets: Array = []
	for t in targets:
		var ok := true
		for cond in eff.conditions:
			if cond != null and not cond.is_met(ctx, t):
				ok = false
				break
		if ok:
			valid_targets.append(t)

	if valid_targets.is_empty():
		return

	for action in eff.actions:
		if action != null:
			action.execute(ctx, valid_targets)
