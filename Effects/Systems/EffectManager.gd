class_name EffectManager
extends RefCounted

## Event-driven FIFO effect resolver with recursion depth protection.

const MAX_QUEUE_DEPTH := 128
const ZONE_MANAGER_SCRIPT := preload("res://Shared/Effects/Systems/ZoneManager.gd")

var game_board: Variant = null
var card_manager: Variant = null
var status_system: StatusSystem = StatusSystem.new()
var damage_system: DamageSystem = DamageSystem.new()
var zone_manager = ZONE_MANAGER_SCRIPT.new()

var _registered_units: Array[BaseCard] = []
var _effect_queue: Array = []
var _is_resolving: bool = false
var _emperor_fell: bool = false
var _fallen_emperor_player_ids: Array[int] = []
var _death_batch_depth: int = 0
var _next_tick_id: int = 1
var _current_tick_id: int = 0
var _pending_lethal_entries: Array[Dictionary] = []
var _depth_counter: int = 0
var _last_hero_battlecry_by_player: Dictionary = {}
var summon_handler: Callable = Callable()
var death_animation_defer_handler: Callable = Callable()
var split_damage_step_handler: Callable = Callable()
var force_attack_step_handler: Callable = Callable()
var live_draw_handler: Callable = Callable()
var live_add_to_hand_handler: Callable = Callable()
var live_add_to_deck_handler: Callable = Callable()
var live_summon_from_deck_handler: Callable = Callable()
var script_hook_log: Array = []
var _delayed_turn_effects: Array = []
var _temporary_stat_buffs: Array = []
var _timed_ploys: Array = []
var _artifact_durations: Dictionary = {}
var _persistent_card_buffs: Dictionary = {1: {}, 2: {}}
var active_turn_player_id: int = 1
var _active_auras: Dictionary = {}
var _cost_auras: Dictionary = {}
var _is_refreshing_auras: bool = false
var _is_collecting_aura: bool = false
var _aura_collector: Array = []


func _init() -> void:
	status_system.effect_manager = self
	damage_system.status_system = status_system
	damage_system.effect_manager = self
	zone_manager.effect_manager = self


func register_unit(unit: BaseCard) -> void:
	if is_instance_valid(unit) and not _registered_units.has(unit):
		_registered_units.append(unit)
		apply_persistent_card_buffs(unit)
		refresh_continuous_auras()


func add_persistent_card_buff(owner_player_id: int, card_id: String, atk_delta: int, hp_delta: int) -> void:
	if card_id.is_empty() or (atk_delta == 0 and hp_delta == 0):
		return
	if not _persistent_card_buffs.has(owner_player_id):
		_persistent_card_buffs[owner_player_id] = {}
	var per_player: Dictionary = _persistent_card_buffs[owner_player_id]
	var existing: Dictionary = per_player.get(card_id, {"atk": 0, "hp": 0})
	existing["atk"] = int(existing.get("atk", 0)) + atk_delta
	existing["hp"] = int(existing.get("hp", 0)) + hp_delta
	per_player[card_id] = existing
	for unit in _registered_units.duplicate():
		if is_instance_valid(unit) and unit.current_health > 0 and unit.get_owner_player_id() == owner_player_id:
			apply_persistent_card_buffs(unit)
	refresh_continuous_auras()


func apply_persistent_card_buffs(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.card_data == null:
		return
	var owner_pid: int = unit.get_owner_player_id()
	var card_id: String = unit.card_data.id
	var per_player: Dictionary = _persistent_card_buffs.get(owner_pid, {})
	if not per_player.has(card_id):
		return
	var total_buff: Dictionary = per_player[card_id]
	var applied: Dictionary = unit.get_meta("persistent_card_buffs_applied", {"atk": 0, "hp": 0})
	var delta_atk: int = int(total_buff.get("atk", 0)) - int(applied.get("atk", 0))
	var delta_hp: int = int(total_buff.get("hp", 0)) - int(applied.get("hp", 0))
	if delta_atk == 0 and delta_hp == 0:
		return
	unit.current_attack = maxi(0, unit.current_attack + delta_atk)
	if delta_hp != 0:
		var effective_max: int = maxi(unit.base_health, unit.max_health)
		unit.max_health = maxi(1, effective_max + delta_hp)
		unit.current_health = maxi(1, unit.current_health + delta_hp)
	unit.set_meta("persistent_card_buffs_applied", {"atk": int(total_buff.get("atk", 0)), "hp": int(total_buff.get("hp", 0))})
	unit._update_attack_visual()
	unit._update_health_visual()


func grant_summon_deathrattle(unit: BaseCard, summon_card_id: String) -> bool:
	if not is_instance_valid(unit) or unit.card_data == null or summon_card_id.is_empty():
		return false
	var runtime_data: CardData = unit.card_data.clone_for_match()
	var compiler := CardScriptCompiler.new()
	var res := compiler.compile("on_death(self):\n    summon(\"%s\", on_death_slot=true)\n" % summon_card_id)
	if not res.success or res.effects.is_empty():
		return false
	for eff in res.effects:
		runtime_data.effects.append(eff)
	unit.card_data = runtime_data
	return true


func copy_deathrattle(dest_unit: BaseCard, src_unit: BaseCard) -> bool:
	if not is_instance_valid(dest_unit) or not is_instance_valid(src_unit) or dest_unit.card_data == null or src_unit.card_data == null:
		return false
	var copied_effects: Array[CardEffect] = []
	for eff in src_unit.card_data.effects:
		if eff != null and eff.trigger == GameConstants.EffectTrigger.ON_DEATH:
			copied_effects.append(eff.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as CardEffect)
	if src_unit.equipped_artifact != null:
		for art_eff in src_unit.equipped_artifact.effects:
			if art_eff != null and art_eff.trigger == GameConstants.EffectTrigger.ON_DEATH:
				copied_effects.append(art_eff.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as CardEffect)
	if copied_effects.is_empty():
		return false
	var runtime_data: CardData = dest_unit.card_data.clone_for_match()
	for copied in copied_effects:
		runtime_data.effects.append(copied)
	dest_unit.card_data = runtime_data
	return true


func move_unit_to_grid_pos(unit: BaseCard, target_pos: Vector2i) -> bool:
	if not is_instance_valid(unit) or game_board == null or not ("board_slots" in game_board):
		return false
	var dest_slot: Variant = null
	for col in game_board.board_slots:
		for slot in col:
			if slot != null and slot.data != null and slot.data.grid_position == target_pos:
				dest_slot = slot
				break
	if dest_slot == null or dest_slot.is_occupied:
		return false
	var old_slot: Variant = unit.card_is_in_slot
	if is_instance_valid(old_slot):
		old_slot.is_occupied = false
		old_slot.card_in_slot = null
	dest_slot.is_occupied = true
	dest_slot.card_in_slot = unit
	unit.card_is_in_slot = dest_slot
	if "position" in unit and "position" in dest_slot:
		unit.position = dest_slot.position
	if is_instance_valid(card_manager) and "board_state" in card_manager and is_instance_valid(card_manager.board_state):
		card_manager.board_state.precompute_all_movement_maps()
	refresh_continuous_auras()
	return true


func apply_innate_statuses(unit: BaseCard, is_combat_reveal: bool = false) -> void:
	if not is_instance_valid(unit) or unit.card_data == null or unit.is_face_down:
		return
	for status_type in unit.card_data.innate_statuses:
		if status_type == GameConstants.StatusType.NONE:
			continue
		# Attacking a face-down unit (COMBAT_REVEAL) must never grant it a fresh Sacred Shield or Charge.
		if is_combat_reveal and (status_type == GameConstants.StatusType.SACRED_SHIELD or status_type == GameConstants.StatusType.CHARGE):
			continue
		status_system.apply_status(unit, status_type, GameConstants.EffectDuration.PERMANENT)
	refresh_continuous_auras()


func unregister_unit(unit: BaseCard) -> void:
	detach_auras_from(unit)
	_cost_auras.erase(unit)
	_registered_units.erase(unit)
	clear_timed_ploy(unit)
	_artifact_durations.erase(unit)
	status_system.clear_unit(unit)
	damage_system.clear_redirections_for(unit)
	damage_system.clear_min_hp_clamp(unit)
	damage_system.clear_dodge_auras_from(unit)
	refresh_continuous_auras()


func notify_split_damage_step(target_unit: BaseCard, damage_event: DamageEvent) -> void:
	if split_damage_step_handler.is_valid():
		split_damage_step_handler.call(target_unit, damage_event)


func notify_force_attack_step(
	attacker: BaseCard,
	defender: BaseCard,
	atk_hp: int,
	def_hp: int,
	atk_dead: bool,
	def_dead: bool
) -> void:
	if force_attack_step_handler.is_valid():
		force_attack_step_handler.call(attacker, defender, atk_hp, def_hp, atk_dead, def_dead)


func extend_artifact_duration(unit: BaseCard, extra_turns: int) -> bool:
	if not is_instance_valid(unit) or unit.equipped_artifact == null or extra_turns <= 0:
		return false
	if not _artifact_durations.has(unit):
		_artifact_durations[unit] = {
			"owner_player_id": unit.get_owner_player_id(),
			"duration_mode": GameConstants.EffectDuration.CUSTOM_TURNS,
			"turns_remaining": extra_turns,
			"granted_statuses": [],
		}
		return true
	var tracking_info: Dictionary = _artifact_durations[unit]
	var duration_mode: int = int(tracking_info.get("duration_mode", GameConstants.EffectDuration.CUSTOM_TURNS))
	if duration_mode == GameConstants.EffectDuration.PERMANENT:
		return true
	if duration_mode == GameConstants.EffectDuration.UNTIL_END_OF_TURN or duration_mode == GameConstants.EffectDuration.UNTIL_NEXT_TURN:
		tracking_info["duration_mode"] = GameConstants.EffectDuration.CUSTOM_TURNS
		tracking_info["turns_remaining"] = 1 + extra_turns
	else:
		tracking_info["turns_remaining"] = int(tracking_info.get("turns_remaining", 0)) + extra_turns
	return true


func remove_deathrattle(unit: BaseCard) -> bool:
	if not is_instance_valid(unit) or unit.card_data == null:
		return false
	var remaining_effects: Array[CardEffect] = []
	var removed_any := false
	for card_effect in unit.card_data.effects:
		if card_effect != null and card_effect.trigger == GameConstants.EffectTrigger.ON_DEATH:
			removed_any = true
			continue
		remaining_effects.append(card_effect)
	if removed_any:
		unit.card_data.effects = remaining_effects
	return removed_any


func swap_unit_teams(unit_a: BaseCard, unit_b: BaseCard) -> bool:
	if not is_instance_valid(unit_a) or not is_instance_valid(unit_b):
		return false
	if unit_a.is_emperor_card or unit_b.is_emperor_card:
		return false
	var temp_owner := unit_a.is_player_card
	unit_a.is_player_card = unit_b.is_player_card
	unit_b.is_player_card = temp_owner
	if _artifact_durations.has(unit_a):
		_artifact_durations[unit_a]["owner_player_id"] = unit_a.get_owner_player_id()
	if _artifact_durations.has(unit_b):
		_artifact_durations[unit_b]["owner_player_id"] = unit_b.get_owner_player_id()
	refresh_continuous_auras()
	if is_instance_valid(card_manager) and "board_state" in card_manager and is_instance_valid(card_manager.board_state):
		card_manager.board_state.precompute_all_movement_maps()
	return true


func move_unit_random_step(unit: BaseCard) -> bool:
	if not is_instance_valid(unit) or not is_instance_valid(unit.card_is_in_slot):
		return false
	if game_board == null or not ("board_slots" in game_board):
		return false
	var origin_slot: Variant = unit.card_is_in_slot
	var origin_pos: Vector2i = origin_slot.data.grid_position
	var adjacent_empty_slots: Array = []
	for column in game_board.board_slots:
		for candidate_slot in column:
			if candidate_slot == null or candidate_slot.is_occupied:
				continue
			var candidate_pos: Vector2i = candidate_slot.data.grid_position
			var manhattan_dist: int = absi(origin_pos.x - candidate_pos.x) + absi(origin_pos.y - candidate_pos.y)
			if manhattan_dist == 1:
				adjacent_empty_slots.append(candidate_slot)
	if adjacent_empty_slots.is_empty():
		return false
	var dest_slot: Variant = adjacent_empty_slots[randi() % adjacent_empty_slots.size()]
	origin_slot.is_occupied = false
	origin_slot.card_in_slot = null
	dest_slot.is_occupied = true
	dest_slot.card_in_slot = unit
	unit.card_is_in_slot = dest_slot
	unit.last_known_grid_position = dest_slot.data.grid_position
	if is_instance_valid(card_manager) and "board_state" in card_manager and is_instance_valid(card_manager.board_state):
		card_manager.board_state.precompute_all_movement_maps()
	notify_unit_moved(unit)
	return true


func notify_unit_moved(moved_unit: BaseCard) -> void:
	if not is_instance_valid(moved_unit) or moved_unit.current_health <= 0:
		return
	if is_instance_valid(moved_unit.card_is_in_slot):
		moved_unit.last_known_grid_position = moved_unit.card_is_in_slot.data.grid_position
	var move_context := build_context(moved_unit, GameConstants.EffectTrigger.ON_MOVE, null, {
		"trigger_unit": moved_unit,
	})
	if moved_unit.card_data != null:
		enqueue_card_data_effects(moved_unit, moved_unit.card_data, GameConstants.EffectTrigger.ON_MOVE, move_context)
	if moved_unit.equipped_artifact != null:
		enqueue_artifact_effects(moved_unit, moved_unit.equipped_artifact, GameConstants.EffectTrigger.ON_MOVE, move_context)
	enqueue_bystander_effects(GameConstants.EffectTrigger.ON_MOVE, moved_unit, {"trigger_unit": moved_unit})
	drain_queue()
	refresh_continuous_auras()


func get_card_cost_modifier(player_id: int, card_data: CardData) -> int:
	if card_data == null:
		return 0
	var total_delta := 0
	for source_unit in _cost_auras.keys():
		if not is_instance_valid(source_unit):
			_cost_auras.erase(source_unit)
			continue
		var source_owner := (source_unit as BaseCard).get_owner_player_id()
		var entries: Array = _cost_auras[source_unit]
		for entry in entries:
			var team_filter: int = int(entry.get("team", GameConstants.TargetTeam.ANY))
			if team_filter == GameConstants.TargetTeam.ALLY and player_id != source_owner:
				continue
			if team_filter == GameConstants.TargetTeam.ENEMY and player_id == source_owner:
				continue
			var card_type_filter: int = int(entry.get("card_type", -1))
			if card_type_filter >= 0 and int(card_data.card_type) != card_type_filter:
				continue
			total_delta += int(entry.get("delta", 0))
	return total_delta


func get_effective_card_cost(player_id: int, card_data: CardData, base_cost: int = -1) -> int:
	var resolved_base: int = base_cost if base_cost >= 0 else (card_data.ap_cost if card_data != null else 0)
	if card_data == null:
		return maxi(0, resolved_base)
	var effective_cost: int = resolved_base
	if card_data.card_type == GameConstants.CardType.SPELL:
		effective_cost = zone_manager.get_effective_spell_cost(player_id, card_data)
	effective_cost += get_card_cost_modifier(player_id, card_data)
	return maxi(0, effective_cost)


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


func equip_artifact(unit: BaseCard, artifact_template: ArtifactData, artifact_innate_statuses: Array = []) -> bool:
	if not is_instance_valid(unit) or artifact_template == null:
		return false
	if artifact_template.allowed_target_type == GameConstants.TargetType.EMPEROR and not unit.is_emperor_card:
		return false
	if artifact_template.allowed_target_type == GameConstants.TargetType.HERO and unit.card_type_enum != GameConstants.CardType.HERO:
		return false

	if unit.equipped_artifact != null:
		remove_equipped_artifact(unit)

	var artifact_clone := artifact_template.clone_for_match()
	unit.equipped_artifact = artifact_clone
	unit.current_attack = max(0, unit.current_attack + artifact_clone.bonus_attack)
	if artifact_clone.bonus_attacks_per_turn > 0:
		unit.base_attacks_per_turn += artifact_clone.bonus_attacks_per_turn
		if unit.can_perform_action(BaseCard.ActionType.ATTACK):
			unit.attacks_remaining += artifact_clone.bonus_attacks_per_turn
	unit._update_attack_visual()

	var applied_statuses: Array[GameConstants.StatusType] = []
	for status_value in artifact_innate_statuses:
		var status_enum := int(status_value) as GameConstants.StatusType
		if status_enum != GameConstants.StatusType.NONE:
			var already_has := status_system.has_status(unit, status_enum)
			status_system.apply_status(unit, status_enum, GameConstants.EffectDuration.PERMANENT)
			if not already_has:
				applied_statuses.append(status_enum)

	_artifact_durations[unit] = {
		"owner_player_id": unit.get_owner_player_id(),
		"duration_mode": artifact_clone.duration_mode,
		"turns_remaining": artifact_clone.get_effective_duration(),
		"granted_statuses": applied_statuses,
	}

	var effect_context := build_context(unit, GameConstants.EffectTrigger.ON_EQUIP)
	enqueue_artifact_effects(unit, artifact_clone, GameConstants.EffectTrigger.ON_EQUIP, effect_context)
	drain_queue()
	refresh_continuous_auras()
	return true


func get_artifact_sync_snapshot(unit: BaseCard) -> Dictionary:
	var ploy_turns: int = get_timed_ploy_turns_remaining(unit)
	if not is_instance_valid(unit) or unit.equipped_artifact == null:
		return {"has_artifact": false, "artifact_attack": 0, "artifact_health": 0, "artifact_turns": 0, "ploy_turns": ploy_turns}
	var turns_left: int = 0
	if _artifact_durations.has(unit):
		var tracking_info: Dictionary = _artifact_durations[unit]
		var duration_mode: int = int(tracking_info.get("duration_mode", GameConstants.EffectDuration.PERMANENT))
		if duration_mode == GameConstants.EffectDuration.CUSTOM_TURNS:
			turns_left = maxi(0, int(tracking_info.get("turns_remaining", 0)))
		elif duration_mode == GameConstants.EffectDuration.UNTIL_END_OF_TURN or duration_mode == GameConstants.EffectDuration.UNTIL_NEXT_TURN:
			turns_left = 1
	return {
		"has_artifact": true,
		"artifact_name": unit.equipped_artifact.artifact_name,
		"artifact_attack": unit.equipped_artifact.bonus_attack,
		"artifact_health": unit.equipped_artifact.bonus_health,
		"artifact_turns": turns_left,
		"ploy_turns": ploy_turns,
	}


func remove_equipped_artifact(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.equipped_artifact == null:
		return
	var artifact_instance := unit.equipped_artifact
	unit.current_attack = max(0, unit.current_attack - artifact_instance.bonus_attack)
	if artifact_instance.bonus_attacks_per_turn > 0:
		unit.base_attacks_per_turn = maxi(1, unit.base_attacks_per_turn - artifact_instance.bonus_attacks_per_turn)
		unit.attacks_remaining = mini(unit.attacks_remaining, unit.base_attacks_per_turn)
	if _artifact_durations.has(unit):
		var tracking_info: Dictionary = _artifact_durations[unit]
		var granted_statuses: Array = tracking_info.get("granted_statuses", [])
		for granted_status in granted_statuses:
			var status_enum := int(granted_status) as GameConstants.StatusType
			if unit.card_data == null or not unit.card_data.innate_statuses.has(status_enum):
				status_system.remove_status(unit, status_enum, null)
		_artifact_durations.erase(unit)
	unit.equipped_artifact = null
	unit._update_attack_visual()
	refresh_continuous_auras()


func tick_artifact_durations(phase: String, player_id: int) -> void:
	var units_to_unequip: Array[BaseCard] = []
	for tracked_key in _artifact_durations.keys():
		if not is_instance_valid(tracked_key):
			_artifact_durations.erase(tracked_key)
			continue
		var tracked_unit := tracked_key as BaseCard
		if tracked_unit.equipped_artifact == null:
			_artifact_durations.erase(tracked_unit)
			continue
		var tracking_info: Dictionary = _artifact_durations[tracked_unit]
		if int(tracking_info.get("owner_player_id", 0)) != player_id:
			continue
		var duration_mode: int = int(tracking_info.get("duration_mode", GameConstants.EffectDuration.CUSTOM_TURNS))
		if phase == "turn_start" and duration_mode == GameConstants.EffectDuration.UNTIL_NEXT_TURN:
			units_to_unequip.append(tracked_unit)
		elif phase == "turn_end":
			if duration_mode == GameConstants.EffectDuration.UNTIL_END_OF_TURN:
				units_to_unequip.append(tracked_unit)
			elif duration_mode == GameConstants.EffectDuration.CUSTOM_TURNS:
				var next_turns: int = int(tracking_info.get("turns_remaining", 1)) - 1
				tracking_info["turns_remaining"] = next_turns
				if next_turns <= 0:
					units_to_unequip.append(tracked_unit)
	for expired_unit in units_to_unequip:
		remove_equipped_artifact(expired_unit)


func on_flip_down(unit: BaseCard) -> void:
	if not is_instance_valid(unit):
		return
	detach_auras_from(unit)
	remove_equipped_artifact(unit)
	status_system.clear_temporary_on_flip_down(unit)
	var kept_temp_buffs: Array = []
	for temp_entry in _temporary_stat_buffs:
		if temp_entry.get("unit") != unit:
			kept_temp_buffs.append(temp_entry)
	_temporary_stat_buffs = kept_temp_buffs
	unit.reset_dynamic_stats_to_base()
	unit.revealed_to_players.clear()
	refresh_continuous_auras()


func set_face_down(unit: BaseCard) -> void:
	if not is_instance_valid(unit) or unit.is_emperor_card or unit.card_type_enum == GameConstants.CardType.EMPEROR:
		return
	unit.is_face_down = true
	on_flip_down(unit)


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
	refresh_continuous_auras()


func resolve_card_entry_or_flip(
	unit: BaseCard,
	is_entering_board: bool,
	trigger_source: GameConstants.TriggerSource,
	selected_target: Variant = null,
	is_silent: bool = false,
	selected_targets: Array = []
) -> void:
	if not is_instance_valid(unit) or unit.card_data == null:
		return
	register_unit(unit)
	if unit.card_type_enum == GameConstants.CardType.PLOY and unit.card_data.ploy_subtype == GameConstants.PloySubtype.PLOY_UNIT and is_entering_board:
		register_timed_ploy(unit, unit.get_owner_player_id(), 3)

	var extra_context: Dictionary = {}
	if not selected_targets.is_empty():
		extra_context["selected_targets"] = selected_targets

	if is_entering_board:
		if unit.is_face_down:
			return
		apply_innate_statuses(unit)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_FACE_UP_ENTRY, selected_target, extra_context)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ENTER, selected_target, extra_context)
		if is_instance_valid(unit) and unit.current_health > 0:
			enqueue_bystander_effects(GameConstants.EffectTrigger.ON_FACE_UP_ENTRY, unit, {"trigger_unit": unit})
			drain_queue()
			refresh_continuous_auras()
		return

	# Flipping from face-down -> face-up
	unit.revealed_to_players.clear()
	unit.is_face_down = false
	if not _emperor_fell and not has_lethal_emperor():
		enqueue_bystander_effects(GameConstants.EffectTrigger.ON_FLIP_UP, unit, {"trigger_unit": unit})
		drain_queue()
	if is_silent:
		return

	var is_active_flip := (trigger_source == GameConstants.TriggerSource.PLAYER_CHOICE)
	if not is_active_flip:
		extra_context["is_combat_reveal"] = true
	apply_innate_statuses(unit, not is_active_flip)
	if is_active_flip:
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ACTIVE_FLIP, selected_target, extra_context)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_FLIP_UP, selected_target, extra_context)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_ENTER, selected_target, extra_context)
	else:
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_PASSIVE_FLIP, selected_target, extra_context)
		trigger_card_effects(unit, GameConstants.EffectTrigger.ON_FLIP_UP, selected_target, extra_context)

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
		if card_effect == null or card_effect.trigger != trigger:
			continue
		for eff_action in card_effect.actions:
			if eff_action is ScriptedEffectAction:
				var script_info: Dictionary = (eff_action as ScriptedEffectAction).get_targeting_requirement(effect_context)
				if str(script_info.get("mode", "none")) != "none" and not (script_info.get("candidates", []) as Array).is_empty():
					return true
		if card_effect.target_selector != null and card_effect.target_selector.requires_player_selection():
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
	if not is_instance_valid(source_card) or (source_card.card_data == null and source_card.equipped_artifact == null):
		return
	register_unit(source_card)
	if trigger == GameConstants.EffectTrigger.CONTINUOUS:
		refresh_continuous_auras()
		return
	if (trigger == GameConstants.EffectTrigger.ON_ENTER or trigger == GameConstants.EffectTrigger.ON_FLIP_UP) and not source_card.is_face_down:
		apply_innate_statuses(source_card, bool(extra_context.get("is_combat_reveal", false)))
	var effect_context := build_context(source_card, trigger, selected_target, extra_context)
	if extra_context.has("selected_targets") and extra_context["selected_targets"] is Array:
		effect_context.selected_targets = extra_context["selected_targets"]
	if source_card.card_data != null:
		enqueue_card_data_effects(source_card, source_card.card_data, trigger, effect_context)
	if source_card.equipped_artifact != null:
		enqueue_artifact_effects(source_card, source_card.equipped_artifact, trigger, effect_context)
	if trigger == GameConstants.EffectTrigger.ON_ENTER:
		enqueue_bystander_effects(GameConstants.EffectTrigger.ON_ENTER, source_card, {"trigger_unit": source_card})
	if trigger == GameConstants.EffectTrigger.ON_ENTER and source_card.card_type_enum == GameConstants.CardType.HERO:
		record_hero_battlecry(source_card)
	drain_queue()
	refresh_continuous_auras()


func summon_unit_on_slot(template_data: CardData, slot_node: Variant, owner_player_id: int) -> BaseCard:
	if template_data == null or slot_node == null or not summon_handler.is_valid():
		return null
	var spawned: BaseCard = summon_handler.call(template_data, slot_node, owner_player_id)
	if is_instance_valid(spawned):
		apply_persistent_card_buffs(spawned)
		enqueue_bystander_effects(GameConstants.EffectTrigger.ON_ENTER, spawned, {"trigger_unit": spawned})
		drain_queue()
		refresh_continuous_auras()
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
			var status_filter: int = -1
			if kwargs.has("type"):
				var type_name := str(kwargs["type"])
				if GameConstants.CardType.has(type_name):
					type_filter = int(GameConstants.CardType[type_name])
			if kwargs.has("status"):
				var status_name := str(kwargs["status"])
				if GameConstants.StatusType.has(status_name):
					status_filter = int(GameConstants.StatusType[status_name])
			var draw_target := str(kwargs.get("player", "ALLY")).to_upper()
			var draw_player_ids: Array[int] = []
			if draw_target == "BOTH":
				draw_player_ids = [owner_id, 3 - owner_id]
			elif draw_target == "ENEMY":
				draw_player_ids = [3 - owner_id]
			else:
				draw_player_ids = [owner_id]
			for draw_pid in draw_player_ids:
				if live_draw_handler.is_valid():
					live_draw_handler.call(draw_pid, draw_count, type_filter, id_filter, status_filter)
				else:
					zone_manager.draw_cards(draw_pid, draw_count, type_filter, id_filter, status_filter)
		"add_to_hand":
			if not args.is_empty():
				var add_count: int = int(kwargs.get("count", 1))
				var cost_delta: int = int(kwargs.get("cost_delta", 0))
				if live_add_to_hand_handler.is_valid():
					live_add_to_hand_handler.call(owner_id, str(args[0]), add_count, cost_delta)
				else:
					zone_manager.add_card_to_hand(owner_id, str(args[0]), add_count, cost_delta)
		"add_to_deck":
			if not args.is_empty():
				var deck_count: int = int(kwargs.get("count", 1))
				var deck_target := str(kwargs.get("player", "ALLY")).to_upper()
				var deck_player_ids: Array[int] = []
				if deck_target == "BOTH":
					deck_player_ids = [owner_id, 3 - owner_id]
				elif deck_target == "ENEMY":
					deck_player_ids = [3 - owner_id]
				else:
					deck_player_ids = [owner_id]
				for deck_pid in deck_player_ids:
					if live_add_to_deck_handler.is_valid():
						live_add_to_deck_handler.call(deck_pid, str(args[0]), deck_count)
					else:
						zone_manager.add_card_to_deck(deck_pid, str(args[0]), deck_count)
		"summon_from_deck":
			var deck_id_filter: String = str(args[0]) if not args.is_empty() else ""
			var deck_type_filter: int = -1
			if kwargs.has("type"):
				var deck_type_name := str(kwargs["type"])
				if GameConstants.CardType.has(deck_type_name):
					deck_type_filter = int(GameConstants.CardType[deck_type_name])
			if live_summon_from_deck_handler.is_valid():
				live_summon_from_deck_handler.call(owner_id, deck_id_filter, deck_type_filter)
			else:
				zone_manager.summon_from_deck(owner_id, deck_id_filter, deck_type_filter)
		"reduce_next_spell_cost":
			var reduction_player_id: int = owner_id
			var reduction: int = 1
			if args.size() >= 2 and is_instance_valid(args[0]) and args[0] is BaseCard:
				reduction_player_id = (args[0] as BaseCard).get_owner_player_id()
				if args[1] is int or args[1] is float:
					reduction = int(args[1])
			elif not args.is_empty() and (args[0] is int or args[0] is float):
				reduction = int(args[0])
			elif args.size() > 1 and (args[1] is int or args[1] is float):
				reduction = int(args[1])
			zone_manager.reduce_next_spell_cost(reduction_player_id, reduction)
		"gain_ap":
			var ap_gain: int = int(args[0]) if not args.is_empty() else 1
			zone_manager.gain_ap(owner_id, ap_gain)
		"discard":
			var discard_count: int = int(args[0]) if not args.is_empty() else 1
			var discard_id: String = str(kwargs.get("id", ""))
			zone_manager.discard_cards(owner_id, discard_count, discard_id)
		"reduce_random_hand_cost":
			var cost_reduction: int = int(args[0]) if not args.is_empty() else 1
			zone_manager.reduce_random_hand_card_cost(owner_id, cost_reduction)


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


func get_card_enter_targeting_info(unit: BaseCard, owner_player_id: int) -> Dictionary:
	if not is_instance_valid(unit) or unit.card_data == null:
		return {"mode": "none", "max_targets": 0, "candidates": []}
	var enter_triggers: Array = [
		GameConstants.EffectTrigger.ON_FACE_UP_ENTRY,
		GameConstants.EffectTrigger.ON_ENTER,
	]
	for card_effect in unit.card_data.effects:
		if card_effect == null or not enter_triggers.has(card_effect.trigger):
			continue
		var effect_context := build_context(unit, card_effect.trigger)
		effect_context.owner_player_id = owner_player_id
		var handled_by_script := false
		for action in card_effect.actions:
			if action is ScriptedEffectAction:
				var script_info: Dictionary = (action as ScriptedEffectAction).get_targeting_requirement(effect_context)
				if str(script_info.get("mode", "none")) != "none":
					handled_by_script = true
					var script_candidates: Array = script_info.get("candidates", [])
					if not script_candidates.is_empty():
						return script_info
		if not handled_by_script and card_effect.target_selector != null and card_effect.target_selector.requires_player_selection():
			var selector_candidates: Array = card_effect.target_selector.get_candidates(effect_context)
			if not selector_candidates.is_empty():
				var target_count: int = maxi(1, int(card_effect.target_selector.get("target_count"))) if "target_count" in card_effect.target_selector else 1
				return {
					"mode": "multi" if target_count > 1 else "single",
					"max_targets": target_count,
					"candidates": selector_candidates,
				}
	return {"mode": "none", "max_targets": 0, "candidates": []}


func get_card_flip_targeting_info(unit: BaseCard, owner_player_id: int) -> Dictionary:
	if not is_instance_valid(unit) or unit.card_data == null:
		return {"mode": "none", "max_targets": 0, "candidates": []}
	var active_flip_triggers: Array = [
		GameConstants.EffectTrigger.ON_ACTIVE_FLIP,
		GameConstants.EffectTrigger.ON_FLIP_UP,
		GameConstants.EffectTrigger.ON_ENTER,
	]
	for card_effect in unit.card_data.effects:
		if card_effect == null or not active_flip_triggers.has(card_effect.trigger):
			continue
		var effect_context := build_context(unit, card_effect.trigger)
		effect_context.owner_player_id = owner_player_id
		var handled_by_script := false
		for action in card_effect.actions:
			if action is ScriptedEffectAction:
				var script_info: Dictionary = (action as ScriptedEffectAction).get_targeting_requirement(effect_context)
				if str(script_info.get("mode", "none")) != "none":
					handled_by_script = true
					var script_candidates: Array = script_info.get("candidates", [])
					if not script_candidates.is_empty():
						return script_info
		if not handled_by_script and card_effect.target_selector != null and card_effect.target_selector.requires_player_selection():
			var selector_candidates: Array = card_effect.target_selector.get_candidates(effect_context)
			if not selector_candidates.is_empty():
				var target_count: int = maxi(1, int(card_effect.target_selector.get("target_count"))) if "target_count" in card_effect.target_selector else 1
				return {
					"mode": "multi" if target_count > 1 else "single",
					"max_targets": target_count,
					"candidates": selector_candidates,
				}
	return {"mode": "none", "max_targets": 0, "candidates": []}


func get_emperor_skill_targeting_info(emperor: BaseCard, owner_player_id: int) -> Dictionary:
	if not is_instance_valid(emperor) or emperor.card_data == null:
		return {"mode": "none", "max_targets": 0, "candidates": []}
	for card_effect in emperor.card_data.effects:
		if card_effect == null or card_effect.trigger != GameConstants.EffectTrigger.PLAYER_ACTIVATION:
			continue
		var effect_context := build_context(emperor, GameConstants.EffectTrigger.PLAYER_ACTIVATION)
		effect_context.owner_player_id = owner_player_id
		var handled_by_script := false
		for action in card_effect.actions:
			if action is ScriptedEffectAction:
				var script_info: Dictionary = (action as ScriptedEffectAction).get_targeting_requirement(effect_context)
				if str(script_info.get("mode", "none")) != "none":
					handled_by_script = true
					var script_candidates: Array = script_info.get("candidates", [])
					if not script_candidates.is_empty():
						return script_info
		if not handled_by_script and card_effect.target_selector != null and card_effect.target_selector.requires_player_selection():
			var selector_candidates: Array = card_effect.target_selector.get_candidates(effect_context)
			if not selector_candidates.is_empty():
				var target_count: int = maxi(1, int(card_effect.target_selector.get("target_count"))) if "target_count" in card_effect.target_selector else 1
				return {
					"mode": "multi" if target_count > 1 else "single",
					"max_targets": target_count,
					"candidates": selector_candidates,
				}
	return {"mode": "none", "max_targets": 0, "candidates": []}


func resolve_emperor_skill(emperor: BaseCard, owner_player_id: int, selected_targets: Array = []) -> void:
	if not is_instance_valid(emperor) or emperor.card_data == null:
		return
	var primary_target: BaseCard = null
	var chosen_slot: Variant = null
	if not selected_targets.is_empty() and is_instance_valid(selected_targets[0]):
		if selected_targets[0] is BaseCard:
			primary_target = selected_targets[0] as BaseCard
		else:
			chosen_slot = selected_targets[0]
	var effect_context := build_context(emperor, GameConstants.EffectTrigger.PLAYER_ACTIVATION, primary_target)
	effect_context.owner_player_id = owner_player_id
	if chosen_slot != null:
		effect_context.selected_slot = chosen_slot
	if not selected_targets.is_empty():
		effect_context.selected_targets = selected_targets.duplicate()
	enqueue_card_data_effects(emperor, emperor.card_data, GameConstants.EffectTrigger.PLAYER_ACTIVATION, effect_context)
	drain_queue()


func get_spell_targeting_info(spell_data: CardData, owner_player_id: int) -> Dictionary:
	if spell_data == null:
		return {"mode": "none", "max_targets": 0, "candidates": []}
	var effect_context := build_context(null, GameConstants.EffectTrigger.ON_ACTIVATE)
	effect_context.owner_player_id = owner_player_id
	for card_effect in spell_data.effects:
		if card_effect == null or card_effect.trigger != GameConstants.EffectTrigger.ON_ACTIVATE:
			continue
		for action in card_effect.actions:
			if action is ScriptedEffectAction:
				var script_info: Dictionary = (action as ScriptedEffectAction).get_targeting_requirement(effect_context)
				if str(script_info.get("mode", "none")) != "none":
					return script_info
		if card_effect.target_selector != null and card_effect.target_selector.requires_player_selection():
			var selector_candidates: Array = card_effect.target_selector.get_candidates(effect_context)
			var target_count: int = maxi(1, int(card_effect.target_selector.get("target_count"))) if "target_count" in card_effect.target_selector else 1
			return {
				"mode": "multi" if target_count > 1 else "single",
				"max_targets": target_count,
				"candidates": selector_candidates,
			}
	return {"mode": "none", "max_targets": 0, "candidates": []}


func trigger_spell_activation(
	spell_data: CardData,
	owner_player_id: int,
	selected_target: Variant = null,
	selected_targets: Array = []
) -> void:
	if spell_data == null:
		return
	var primary_target: Variant = selected_target
	if primary_target == null and not selected_targets.is_empty():
		primary_target = selected_targets[0]
	var effect_context := build_context(null, GameConstants.EffectTrigger.ON_ACTIVATE, primary_target)
	effect_context.owner_player_id = owner_player_id
	effect_context.selected_targets = selected_targets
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
	remove_equipped_artifact(unit)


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
	var transferred_duration: int = GameConstants.EffectDuration.UNTIL_NEXT_TURN
	var transferred_magnitude: int = 1
	var transferred_owner: int = effect_context.owner_player_id if effect_context != null else unit.get_owner_player_id()
	# Satan is effectively immune to incoming debuffs (status is removed from Satan even if board is full)
	if transfer_status and incoming_status != GameConstants.StatusType.NONE and status_system != null:
		var incoming_entry: Dictionary = status_system.get_status_entry(unit, incoming_status)
		if not incoming_entry.is_empty():
			transferred_duration = int(incoming_entry.get("duration", transferred_duration))
			transferred_magnitude = int(incoming_entry.get("magnitude", transferred_magnitude))
			transferred_owner = int(incoming_entry.get("owner", transferred_owner))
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
			status_system.apply_status(spawned_token, incoming_status, transferred_duration, transferred_magnitude, null)
			status_system.set_status_owner(spawned_token, incoming_status, transferred_owner)
	return true


func notify_unit_attacked(defender: BaseCard, attacker: BaseCard) -> void:
	if not is_instance_valid(defender) or defender.current_health <= 0:
		return
	var effect_context := build_context(defender, GameConstants.EffectTrigger.ON_ATTACKED, attacker, {
		"attacker": attacker,
		"trigger_unit": attacker,
	})
	if defender.card_data != null:
		enqueue_card_data_effects(defender, defender.card_data, GameConstants.EffectTrigger.ON_ATTACKED, effect_context)
	if defender.equipped_artifact != null:
		enqueue_artifact_effects(defender, defender.equipped_artifact, GameConstants.EffectTrigger.ON_ATTACKED, effect_context)
	drain_queue()
	refresh_continuous_auras()


func notify_unit_killed(killer: BaseCard, victim: BaseCard) -> void:
	if not is_instance_valid(killer) or killer == victim:
		return
	var effect_context := build_context(killer, GameConstants.EffectTrigger.ON_KILL, victim, {
		"trigger_unit": victim,
	})
	if killer.card_data != null:
		enqueue_card_data_effects(killer, killer.card_data, GameConstants.EffectTrigger.ON_KILL, effect_context)
	if killer.equipped_artifact != null:
		enqueue_artifact_effects(killer, killer.equipped_artifact, GameConstants.EffectTrigger.ON_KILL, effect_context)
	drain_queue()
	refresh_continuous_auras()


func notify_excess_damage(attacker: BaseCard, _victim: BaseCard, excess_amount: int) -> void:
	if not is_instance_valid(attacker) or excess_amount <= 0:
		return
	enqueue_bystander_effects(GameConstants.EffectTrigger.ON_ALLY_EXCESS_DAMAGE, attacker, {
		"attacker": attacker,
		"trigger_unit": attacker,
		"excess_damage": excess_amount,
		"damage_amount": excess_amount,
	})
	drain_queue()
	refresh_continuous_auras()


func notify_unit_damaged(damaged_unit: BaseCard, attacker: BaseCard, amount: int, _parent_ctx: EffectContext, is_combat: bool = false, is_retaliation: bool = false) -> void:
	if not is_instance_valid(damaged_unit):
		return
	var effect_context := build_context(damaged_unit, GameConstants.EffectTrigger.ON_DAMAGED, null, {
		"attacker": attacker,
		"damage_amount": amount,
		"is_combat_damage": is_combat,
		"is_retaliation": is_retaliation,
	})
	if damaged_unit.card_data != null:
		enqueue_card_data_effects(damaged_unit, damaged_unit.card_data, GameConstants.EffectTrigger.ON_DAMAGED, effect_context)
	if damaged_unit.equipped_artifact != null:
		enqueue_artifact_effects(damaged_unit, damaged_unit.equipped_artifact, GameConstants.EffectTrigger.ON_DAMAGED, effect_context)
	enqueue_bystander_effects(GameConstants.EffectTrigger.ON_DAMAGED, damaged_unit, {
		"attacker": attacker,
		"trigger_unit": damaged_unit,
		"damage_amount": amount,
	})
	drain_queue()
	refresh_continuous_auras()


func notify_status_applied(unit: BaseCard, status: GameConstants.StatusType, _parent_ctx: EffectContext) -> void:
	if not is_instance_valid(unit) or unit.card_data == null:
		return
	var effect_context := build_context(unit, GameConstants.EffectTrigger.ON_STATUS_APPLIED, null, {
		"status_applied": status,
	})
	enqueue_card_data_effects(unit, unit.card_data, GameConstants.EffectTrigger.ON_STATUS_APPLIED, effect_context)
	enqueue_bystander_effects(GameConstants.EffectTrigger.ON_STATUS_APPLIED, unit, {
		"trigger_unit": unit,
		"status_applied": status,
	})
	drain_queue()
	refresh_continuous_auras()


func notify_status_lost(unit: BaseCard, status: GameConstants.StatusType, _parent_context: EffectContext) -> void:
	if not is_instance_valid(unit):
		return
	var effect_context := build_context(unit, GameConstants.EffectTrigger.ON_STATUS_LOST, null, {
		"status_applied": status,
	})
	if unit.card_data != null:
		enqueue_card_data_effects(unit, unit.card_data, GameConstants.EffectTrigger.ON_STATUS_LOST, effect_context)
	enqueue_bystander_effects(GameConstants.EffectTrigger.ON_STATUS_LOST, unit, {
		"trigger_unit": unit,
		"status_applied": status,
	})
	drain_queue()
	refresh_continuous_auras()


func enqueue_bystander_effects(
	trigger: GameConstants.EffectTrigger,
	subject_unit: BaseCard,
	extra_context: Dictionary
) -> void:
	if not is_instance_valid(subject_unit):
		return
	for watcher in get_sorted_units_for_triggers(_registered_units):
		if not is_instance_valid(watcher) or watcher.current_health <= 0 or watcher.is_face_down:
			continue
		if watcher.has_meta("lethal_handled"):
			continue
		if status_system != null and status_system.has_status(watcher, GameConstants.StatusType.SILENCED):
			continue
		if watcher.card_data == null:
			continue
		for card_effect in watcher.card_data.effects:
			if card_effect == null or card_effect.trigger != trigger:
				continue
			if card_effect.actions.is_empty() or not (card_effect.actions[0] is ScriptedEffectAction):
				continue
			var scripted_action := card_effect.actions[0] as ScriptedEffectAction
			if not is_bystander_watch(scripted_action.watch_filters):
				continue
			if not matches_watch_filters(watcher, subject_unit, scripted_action.watch_filters, trigger):
				continue
			var watcher_context := build_context(watcher, trigger, null, extra_context)
			_effect_queue.append({"effect": card_effect, "effect_context": watcher_context})


func is_spell_casting_locked() -> bool:
	for unit in _registered_units:
		if not is_instance_valid(unit) or unit.current_health <= 0 or unit.is_face_down:
			continue
		if status_system != null and status_system.has_status(unit, GameConstants.StatusType.SILENCED):
			continue
		if unit.db_key == "Dera Buranka":
			return true
		if unit.card_data != null and unit.card_data.card_script.contains("spell_lock("):
			return true
	return false


func is_face_down_hero_placement_locked() -> bool:
	for unit in _registered_units:
		if not is_instance_valid(unit) or unit.current_health <= 0 or unit.is_face_down:
			continue
		if status_system != null and status_system.has_status(unit, GameConstants.StatusType.SILENCED):
			continue
		if unit.db_key == "Agas":
			return true
		if unit.card_data != null and unit.card_data.card_script.contains("set_hero_lock("):
			return true
	return false


func is_bystander_watch(watch_filters: Array[String]) -> bool:
	if watch_filters.is_empty():
		return false
	if watch_filters.size() == 1 and watch_filters[0] in ["self", "ally_turn", "enemy_turn"]:
		return false
	return true


func matches_watch_filters(
	watcher: BaseCard,
	subject_unit: BaseCard,
	watch_filters: Array[String],
	trigger: GameConstants.EffectTrigger
) -> bool:
	var watcher_owner := watcher.get_owner_player_id()
	var subject_owner := subject_unit.get_owner_player_id()
	if trigger == GameConstants.EffectTrigger.ON_ALLY_EXCESS_DAMAGE and watcher_owner != subject_owner:
		return false
	var index := 0
	while index < watch_filters.size():
		var filter_token: String = str(watch_filters[index])
		if index + 2 < watch_filters.size() and str(watch_filters[index + 1]) == "=":
			var key_name: String = filter_token
			var expected_value: String = str(watch_filters[index + 2]).to_lower()
			if key_name == "name" or key_name == "id":
				var matches_name := (
					subject_unit.db_key.to_lower() == expected_value
					or subject_unit.card_name.to_lower() == expected_value
					or (subject_unit.card_data != null and (
						subject_unit.card_data.id.to_lower() == expected_value
						or subject_unit.card_data.display_name.to_lower() == expected_value
					))
				)
				if not matches_name:
					return false
			index += 3
			continue
		match filter_token:
			"ALLY":
				if watcher_owner != subject_owner:
					return false
			"ENEMY":
				if watcher_owner == subject_owner:
					return false
			"HERO":
				if subject_unit.card_type_enum != GameConstants.CardType.HERO:
					return false
			"EMPEROR":
				if subject_unit.card_type_enum != GameConstants.CardType.EMPEROR:
					return false
			"PLOY":
				if subject_unit.card_type_enum != GameConstants.CardType.PLOY:
					return false
			"FACE_UP":
				if subject_unit.is_face_down:
					return false
			"FACE_DOWN":
				if not subject_unit.is_face_down:
					return false
			"exclude(self)":
				if watcher == subject_unit:
					return false
		index += 1
	return true


func refresh_continuous_auras() -> void:
	if _is_refreshing_auras:
		return
	_is_refreshing_auras = true
	# Clean up any freed source keys first.
	for tracked_source in _active_auras.keys():
		if not is_instance_valid(tracked_source):
			_active_auras.erase(tracked_source)
	for unit in _registered_units.duplicate():
		if not is_instance_valid(unit):
			continue
		var desired_entries: Array = collect_auras_for_unit(unit)
		var existing_entries: Array = _active_auras.get(unit, [])
		var remaining_entries: Array = []
		for existing_entry in existing_entries:
			var still_present := false
			for desired_entry in desired_entries:
				if aura_entries_equal(existing_entry, desired_entry):
					still_present = true
					break
			if still_present:
				remaining_entries.append(existing_entry)
			else:
				detach_aura_entry(unit, existing_entry)
		for desired_entry in desired_entries:
			var already_active := false
			for kept_entry in remaining_entries:
				if aura_entries_equal(kept_entry, desired_entry):
					already_active = true
					break
			if not already_active:
				attach_aura_entry(unit, desired_entry)
				remaining_entries.append(desired_entry)
		if remaining_entries.is_empty():
			_active_auras.erase(unit)
		else:
			_active_auras[unit] = remaining_entries
	_is_refreshing_auras = false


func collect_auras_for_unit(unit: BaseCard) -> Array:
	if not is_instance_valid(unit) or unit.current_health <= 0 or unit.is_face_down:
		return []
	if status_system != null and status_system.has_status(unit, GameConstants.StatusType.SILENCED):
		return []
	var has_continuous := false
	if unit.card_data != null and has_trigger_effects(unit.card_data, GameConstants.EffectTrigger.CONTINUOUS):
		has_continuous = true
	if unit.equipped_artifact != null:
		for artifact_effect in unit.equipped_artifact.effects:
			if artifact_effect != null and artifact_effect.trigger == GameConstants.EffectTrigger.CONTINUOUS:
				has_continuous = true
				break
	if not has_continuous:
		return []

	_aura_collector = []
	_is_collecting_aura = true
	var aura_context := build_context(unit, GameConstants.EffectTrigger.CONTINUOUS)
	if unit.card_data != null:
		for card_effect in unit.card_data.effects:
			if card_effect != null and card_effect.trigger == GameConstants.EffectTrigger.CONTINUOUS:
				execute_single_effect(card_effect, aura_context)
	if unit.equipped_artifact != null:
		var artifact_context := build_context(unit, GameConstants.EffectTrigger.CONTINUOUS, null, {"active_artifact_source": unit.equipped_artifact})
		for artifact_effect in unit.equipped_artifact.effects:
			if artifact_effect != null and artifact_effect.trigger == GameConstants.EffectTrigger.CONTINUOUS:
				execute_single_effect(artifact_effect, artifact_context)
	_is_collecting_aura = false
	var collected := _aura_collector.duplicate()
	_aura_collector = []
	return collected


func record_aura_entry(entry: Dictionary) -> void:
	for existing in _aura_collector:
		if aura_entries_equal(existing, entry):
			return
	_aura_collector.append(entry)


func detach_auras_from(source_unit: BaseCard) -> void:
	if not _active_auras.has(source_unit):
		return
	var entries: Array = _active_auras[source_unit]
	_active_auras.erase(source_unit)
	for entry in entries:
		detach_aura_entry(source_unit, entry)


func attach_aura_entry(source_unit: BaseCard, entry: Dictionary) -> void:
	if str(entry.get("kind", "")) == "cost":
		if not _cost_auras.has(source_unit):
			_cost_auras[source_unit] = []
		(_cost_auras[source_unit] as Array).append(entry.duplicate())
		return
	var raw_attach_target: Variant = entry.get("target", null)
	if not is_instance_valid(raw_attach_target) or not (raw_attach_target is BaseCard):
		return
	var target_unit: BaseCard = raw_attach_target as BaseCard
	match str(entry.get("kind", "")):
		"stat":
			var atk_delta: int = int(entry.get("atk", 0))
			var hp_delta: int = int(entry.get("hp", 0))
			target_unit.current_attack = maxi(0, target_unit.current_attack + atk_delta)
			if hp_delta != 0:
				var effective_max_hp: int = maxi(target_unit.base_health, target_unit.max_health)
				target_unit.max_health = maxi(1, effective_max_hp + hp_delta)
				target_unit.current_health = maxi(1, target_unit.current_health + hp_delta)
			target_unit._update_attack_visual()
			target_unit._update_health_visual()
		"status":
			var status_enum := int(entry.get("status", GameConstants.StatusType.NONE)) as GameConstants.StatusType
			if status_enum != GameConstants.StatusType.NONE:
				status_system.apply_status(target_unit, status_enum, GameConstants.EffectDuration.PERMANENT, 1, null)
		"dodge":
			damage_system.set_dodge_aura(source_unit, target_unit, int(entry.get("chance", 50)))


func detach_aura_entry(source_unit: BaseCard, entry: Dictionary) -> void:
	if str(entry.get("kind", "")) == "cost":
		if _cost_auras.has(source_unit):
			var kept_cost_entries: Array = []
			for existing_cost_entry in _cost_auras[source_unit]:
				if not aura_entries_equal(existing_cost_entry, entry):
					kept_cost_entries.append(existing_cost_entry)
			if kept_cost_entries.is_empty():
				_cost_auras.erase(source_unit)
			else:
				_cost_auras[source_unit] = kept_cost_entries
		return
	var raw_detach_target: Variant = entry.get("target", null)
	if not is_instance_valid(raw_detach_target) or not (raw_detach_target is BaseCard):
		return
	var target_unit: BaseCard = raw_detach_target as BaseCard
	match str(entry.get("kind", "")):
		"stat":
			if is_instance_valid(target_unit):
				var atk_delta: int = int(entry.get("atk", 0))
				var hp_delta: int = int(entry.get("hp", 0))
				target_unit.current_attack = maxi(0, target_unit.current_attack - atk_delta)
				if hp_delta != 0:
					var effective_max_hp: int = maxi(target_unit.base_health, target_unit.max_health)
					target_unit.max_health = maxi(target_unit.base_health, effective_max_hp - hp_delta)
					target_unit.current_health = mini(target_unit.max_health, target_unit.current_health)
				target_unit._update_attack_visual()
				target_unit._update_health_visual()
		"status":
			if is_instance_valid(target_unit):
				var status_enum := int(entry.get("status", GameConstants.StatusType.NONE)) as GameConstants.StatusType
				var is_innate := target_unit.card_data != null and target_unit.card_data.innate_statuses.has(status_enum)
				if not is_innate and not is_status_granted_by_other_aura(target_unit, status_enum, source_unit):
					status_system.remove_status(target_unit, status_enum, null)
		"dodge":
			damage_system.clear_dodge_auras_from(source_unit)


func is_status_granted_by_other_aura(target_unit: BaseCard, status_enum: GameConstants.StatusType, ignored_source: BaseCard) -> bool:
	for other_source in _active_auras.keys():
		if other_source == ignored_source or not is_instance_valid(other_source):
			continue
		for other_entry in _active_auras[other_source]:
			if str(other_entry.get("kind", "")) == "status" and other_entry.get("target") == target_unit and int(other_entry.get("status", 0)) == int(status_enum):
				return true
	return false


func aura_entries_equal(entry_a: Dictionary, entry_b: Dictionary) -> bool:
	if str(entry_a.get("kind", "")) != str(entry_b.get("kind", "")):
		return false
	if entry_a.get("target") != entry_b.get("target"):
		return false
	match str(entry_a.get("kind", "")):
		"stat":
			return int(entry_a.get("atk", 0)) == int(entry_b.get("atk", 0)) and int(entry_a.get("hp", 0)) == int(entry_b.get("hp", 0))
		"status":
			return int(entry_a.get("status", 0)) == int(entry_b.get("status", 0))
		"dodge":
			return int(entry_a.get("chance", 0)) == int(entry_b.get("chance", 0))
		"cost":
			return (
				int(entry_a.get("team", 0)) == int(entry_b.get("team", 0))
				and int(entry_a.get("card_type", -1)) == int(entry_b.get("card_type", -1))
				and int(entry_a.get("delta", 0)) == int(entry_b.get("delta", 0))
			)
	return false


## Official Rule 5: Deterministic Trigger Order — Active Player First -> Board Slot Order (top-to-bottom, left-to-right).
func get_unit_sort_grid_position(unit: BaseCard) -> Vector2i:
	if not is_instance_valid(unit):
		return Vector2i(9999, 9999)
	if is_instance_valid(unit.card_is_in_slot) and unit.card_is_in_slot.data != null:
		return unit.card_is_in_slot.data.grid_position
	if unit.last_known_grid_position != Vector2i(-1, -1):
		return unit.last_known_grid_position
	return Vector2i(9999, 9999)


func compare_units_deterministic(unit_a: BaseCard, unit_b: BaseCard) -> bool:
	var active_pid: int = active_turn_player_id if active_turn_player_id > 0 else 1
	var priority_a: int = 0 if unit_a.get_owner_player_id() == active_pid else 1
	var priority_b: int = 0 if unit_b.get_owner_player_id() == active_pid else 1
	if priority_a != priority_b:
		return priority_a < priority_b
	var pos_a: Vector2i = get_unit_sort_grid_position(unit_a)
	var pos_b: Vector2i = get_unit_sort_grid_position(unit_b)
	if pos_a.y != pos_b.y:
		return pos_a.y < pos_b.y
	if pos_a.x != pos_b.x:
		return pos_a.x < pos_b.x
	return str(unit_a.name) < str(unit_b.name)


func get_sorted_units_for_triggers(units: Array) -> Array[BaseCard]:
	var sorted_units: Array[BaseCard] = []
	for candidate in units:
		if candidate is BaseCard and is_instance_valid(candidate):
			sorted_units.append(candidate as BaseCard)
	sorted_units.sort_custom(compare_units_deterministic)
	return sorted_units


## Official Rule 2 & 4: Depth-counted atomic damage/death tick batching.
func get_current_tick_id() -> int:
	return _current_tick_id


func begin_atomic_tick() -> void:
	if _death_batch_depth == 0:
		_current_tick_id = _next_tick_id
		_next_tick_id += 1
	_death_batch_depth += 1


func end_atomic_tick(parent_context: EffectContext = null) -> void:
	_death_batch_depth = maxi(0, _death_batch_depth - 1)
	if _death_batch_depth == 0:
		_current_tick_id = 0
		resolve_pending_lethals(parent_context)


func record_unit_lethal(dead_unit: BaseCard, parent_context: EffectContext, killer_unit: BaseCard = null) -> void:
	if not is_instance_valid(dead_unit) or dead_unit.has_meta("lethal_handled"):
		return
	for existing_entry in _pending_lethal_entries:
		if existing_entry.get("unit") == dead_unit:
			return
	_pending_lethal_entries.append({
		"unit": dead_unit,
		"killer": killer_unit,
		"context": parent_context,
	})
	if _death_batch_depth == 0:
		resolve_pending_lethals(parent_context)


func resolve_pending_lethals(_parent_context: EffectContext = null) -> void:
	if _pending_lethal_entries.is_empty():
		return
	var raw_batch: Array[Dictionary] = _pending_lethal_entries.duplicate()
	_pending_lethal_entries.clear()

	# Filter valid, unhandled dying units and sort in deterministic trigger order (Rule 5).
	var batch_by_unit: Dictionary = {}
	var dying_units: Array[BaseCard] = []
	for entry in raw_batch:
		var candidate: Variant = entry.get("unit", null)
		if candidate is BaseCard and is_instance_valid(candidate):
			var dead_unit := candidate as BaseCard
			if not dead_unit.has_meta("lethal_handled") and not batch_by_unit.has(dead_unit):
				batch_by_unit[dead_unit] = entry
				dying_units.append(dead_unit)
	if dying_units.is_empty():
		return
	dying_units.sort_custom(compare_units_deterministic)

	# Phase A: Mark all dying units atomically & free their board slots together so dead watchers
	# cannot trigger during the tick they die in and simultaneous double-Emperor lethal is captured.
	var death_slots: Dictionary = {}
	for dead_unit in dying_units:
		dead_unit.set_meta("lethal_handled", true)
		if dead_unit.is_emperor_card:
			_emperor_fell = true
			var fallen_pid: int = dead_unit.get_owner_player_id()
			if not _fallen_emperor_player_ids.has(fallen_pid):
				_fallen_emperor_player_ids.append(fallen_pid)
		var death_slot: Variant = dead_unit.card_is_in_slot
		death_slots[dead_unit] = death_slot
		if is_instance_valid(death_slot) and death_slot.data != null:
			dead_unit.last_known_grid_position = death_slot.data.grid_position
			if death_slot.card_in_slot == dead_unit:
				death_slot.is_occupied = false
				death_slot.card_in_slot = null
			dead_unit.card_is_in_slot = null

	var match_already_decided := _emperor_fell or has_lethal_emperor()
	if match_already_decided:
		_effect_queue.clear()
		for dead_unit in dying_units:
			damage_system.clear_redirections_for(dead_unit)
			damage_system.clear_min_hp_clamps_from(dead_unit)
			unregister_unit(dead_unit)
		if is_instance_valid(card_manager) and "board_state" in card_manager and is_instance_valid(card_manager.board_state):
			card_manager.board_state.precompute_all_movement_maps()
		return

	# Phase B: Enqueue ON_KILL, Deathrattles, and individual bystander ON_DEATH triggers per death
	# (Rule 2: never merge multi-death pings; Rule 5: Active Player First -> Board Slot Order).
	for dead_unit in dying_units:
		var entry: Dictionary = batch_by_unit[dead_unit]
		var killer_unit: BaseCard = entry.get("killer", null) as BaseCard
		var death_slot: Variant = death_slots.get(dead_unit, null)

		if is_instance_valid(killer_unit) and killer_unit != dead_unit and killer_unit.current_health > 0 and not killer_unit.has_meta("lethal_handled"):
			var kill_context := build_context(killer_unit, GameConstants.EffectTrigger.ON_KILL, dead_unit, {
				"trigger_unit": dead_unit,
			})
			if killer_unit.card_data != null:
				enqueue_card_data_effects(killer_unit, killer_unit.card_data, GameConstants.EffectTrigger.ON_KILL, kill_context)
			if killer_unit.equipped_artifact != null:
				enqueue_artifact_effects(killer_unit, killer_unit.equipped_artifact, GameConstants.EffectTrigger.ON_KILL, kill_context)

		var suppress_deathrattle := (
			is_instance_valid(killer_unit)
			and status_system != null
			and status_system.has_status(killer_unit, GameConstants.StatusType.NO_DEATHRATTLE_KILL)
			and not status_system.has_status(killer_unit, GameConstants.StatusType.SILENCED)
		)
		var has_card_deathrattle := (not suppress_deathrattle) and dead_unit.card_data != null and has_trigger_effects(dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH)
		var has_artifact_deathrattle := (not suppress_deathrattle) and dead_unit.equipped_artifact != null and artifact_has_trigger_effects(dead_unit.equipped_artifact, GameConstants.EffectTrigger.ON_DEATH)
		var has_deathrattle := has_card_deathrattle or has_artifact_deathrattle
		if has_deathrattle:
			var effect_context := build_context(dead_unit, GameConstants.EffectTrigger.ON_DEATH)
			if death_animation_defer_handler.is_valid():
				var execute_deathrattle := func() -> void:
					if _emperor_fell or has_lethal_emperor() or not is_instance_valid(dead_unit):
						return
					var previous_slot: Variant = dead_unit.card_is_in_slot
					dead_unit.card_is_in_slot = death_slot
					if has_card_deathrattle and dead_unit.card_data != null:
						enqueue_card_data_effects(dead_unit, dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH, effect_context)
					if has_artifact_deathrattle and dead_unit.equipped_artifact != null:
						enqueue_artifact_effects(dead_unit, dead_unit.equipped_artifact, GameConstants.EffectTrigger.ON_DEATH, effect_context)
					drain_queue()
					dead_unit.card_is_in_slot = previous_slot
				death_animation_defer_handler.call(dead_unit, execute_deathrattle)
			else:
				if has_card_deathrattle and dead_unit.card_data != null:
					enqueue_card_data_effects(dead_unit, dead_unit.card_data, GameConstants.EffectTrigger.ON_DEATH, effect_context)
				if has_artifact_deathrattle and dead_unit.equipped_artifact != null:
					enqueue_artifact_effects(dead_unit, dead_unit.equipped_artifact, GameConstants.EffectTrigger.ON_DEATH, effect_context)

		# Queue one separate bystander trigger per dying unit (e.g., Jarri pings -1, -1, -1).
		enqueue_bystander_effects(GameConstants.EffectTrigger.ON_DEATH, dead_unit, {"trigger_unit": dead_unit})

	for dead_unit in dying_units:
		if is_instance_valid(dead_unit.card_is_in_slot):
			dead_unit.card_is_in_slot.is_occupied = false
			dead_unit.card_is_in_slot.card_in_slot = null
			dead_unit.card_is_in_slot = null
		damage_system.clear_redirections_for(dead_unit)
		damage_system.clear_min_hp_clamps_from(dead_unit)
		unregister_unit(dead_unit)

	if is_instance_valid(card_manager) and "board_state" in card_manager and is_instance_valid(card_manager.board_state):
		card_manager.board_state.precompute_all_movement_maps()

	drain_queue()


func handle_unit_lethal(dead_unit: BaseCard, parent_context: EffectContext, killer_unit: BaseCard = null) -> void:
	record_unit_lethal(dead_unit, parent_context, killer_unit)


func has_trigger_effects(card_data: CardData, trigger: GameConstants.EffectTrigger) -> bool:
	if card_data == null:
		return false
	for card_effect in card_data.effects:
		if card_effect != null and card_effect.trigger == trigger:
			return true
	return false


func artifact_has_trigger_effects(artifact_data: ArtifactData, trigger: GameConstants.EffectTrigger) -> bool:
	if artifact_data == null:
		return false
	for card_effect in artifact_data.effects:
		if card_effect != null and card_effect.trigger == trigger:
			return true
	return false


func on_turn_start(player_id: int) -> void:
	active_turn_player_id = player_id
	status_system.tick_turn_start(player_id)
	damage_system.tick_turn_start(player_id)
	expire_temporary_stat_buffs("turn_start", player_id)
	tick_artifact_durations("turn_start", player_id)
	process_delayed_turn_effects("turn_start", player_id)
	refresh_continuous_auras()
	for unit in get_sorted_units_for_triggers(_registered_units):
		if is_instance_valid(unit) and unit.get_owner_player_id() == player_id:
			trigger_card_effects(unit, GameConstants.EffectTrigger.ON_START_TURN)


func on_turn_end(player_id: int) -> void:
	begin_atomic_tick()
	for unit in get_sorted_units_for_triggers(_registered_units):
		if is_instance_valid(unit) and unit.get_owner_player_id() == player_id:
			trigger_card_effects(unit, GameConstants.EffectTrigger.ON_END_TURN)
	process_delayed_turn_effects("turn_end", player_id)
	end_atomic_tick()
	expire_temporary_stat_buffs("turn_end", player_id)
	tick_artifact_durations("turn_end", player_id)
	tick_timed_ploys(player_id)
	damage_system.tick_turn_end(player_id)
	status_system.tick_turn_end(player_id)
	refresh_continuous_auras()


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
		var raw_unit: Variant = entry.get("unit", null)
		if not is_instance_valid(raw_unit) or not (raw_unit is BaseCard):
			continue
		var unit: BaseCard = raw_unit as BaseCard
		if entry["expire_event"] == event_name and entry["owner_player_id"] == player_id:
			var hp_delta: int = int(entry["hp_delta"])
			unit.current_attack = maxi(0, unit.current_attack - int(entry["atk_delta"]))
			if hp_delta != 0:
				var effective_max_hp: int = maxi(unit.base_health, unit.max_health)
				unit.max_health = maxi(unit.base_health, effective_max_hp - hp_delta)
			unit.current_health = maxi(1, unit.current_health - hp_delta) if unit.current_health > 0 else 0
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
	if extra.has("excess_damage"):
		effect_context.excess_damage = int(extra["excess_damage"])
	if extra.has("is_combat_damage"):
		effect_context.is_combat_damage = bool(extra["is_combat_damage"])
	if extra.has("is_retaliation"):
		effect_context.is_retaliation = bool(extra["is_retaliation"])
	if extra.has("status_applied"):
		effect_context.status_applied = extra["status_applied"]
	if extra.has("active_artifact_source"):
		effect_context.active_artifact_source = extra["active_artifact_source"]
	if extra.has("selected_slot"):
		effect_context.selected_slot = extra["selected_slot"]
	return effect_context


func enqueue_card_data_effects(unit: BaseCard, data: CardData, trigger: GameConstants.EffectTrigger, effect_context: EffectContext) -> void:
	if status_system != null and status_system.has_status(unit, GameConstants.StatusType.SILENCED):
		return
	for card_effect in data.effects:
		if card_effect == null or card_effect.trigger != trigger:
			continue
		if card_effect.requires_face_up and unit.is_face_down and trigger != GameConstants.EffectTrigger.ON_DEATH:
			continue
		if not card_effect.actions.is_empty() and card_effect.actions[0] is ScriptedEffectAction:
			var scripted_action := card_effect.actions[0] as ScriptedEffectAction
			if is_bystander_watch(scripted_action.watch_filters):
				continue
		_effect_queue.append({"effect": card_effect, "effect_context": effect_context})


func enqueue_artifact_effects(unit: BaseCard, artifact_instance: ArtifactData, trigger: GameConstants.EffectTrigger, effect_context: EffectContext) -> void:
	var artifact_context := build_context(unit, trigger, effect_context.selected_target, {
		"attacker": effect_context.attacker,
		"trigger_unit": effect_context.trigger_unit,
		"damage_amount": effect_context.damage_amount,
		"excess_damage": effect_context.excess_damage,
		"is_retaliation": effect_context.is_retaliation,
		"status_applied": effect_context.status_applied,
		"active_artifact_source": artifact_instance,
	})
	for card_effect in artifact_instance.effects:
		if card_effect == null or card_effect.trigger != trigger:
			continue
		if card_effect.requires_face_up and unit.is_face_down and trigger != GameConstants.EffectTrigger.ON_DEATH:
			continue
		_effect_queue.append({"effect": card_effect, "effect_context": artifact_context})


func drain_queue() -> void:
	if _is_resolving:
		return
	_is_resolving = true
	_depth_counter = 0

	flush_pending_triggers()

	_is_resolving = false


func flush_pending_triggers() -> void:
	while not _effect_queue.is_empty():
		if has_lethal_emperor():
			_effect_queue.clear()
			break
		if _depth_counter >= MAX_QUEUE_DEPTH:
			push_warning("EffectManager: Hit MAX_QUEUE_DEPTH (%d), aborting remaining queue." % MAX_QUEUE_DEPTH)
			_effect_queue.clear()
			break
		_depth_counter += 1
		var item: Dictionary = _effect_queue.pop_front()
		var card_effect: CardEffect = item["effect"]
		var effect_context: EffectContext = item["effect_context"]
		execute_single_effect(card_effect, effect_context)


func has_lethal_emperor() -> bool:
	if _emperor_fell or not _fallen_emperor_player_ids.is_empty():
		return true
	for unit in _registered_units:
		if is_instance_valid(unit) and unit.is_emperor_card and unit.current_health <= 0:
			return true
	return false


## Official Rules 3 & 4: Returns -1 (ongoing), 0 (Draw — both Emperors fell), 1 (P1 wins), 2 (P2 wins).
func get_match_outcome() -> int:
	var p1_dead: bool = _fallen_emperor_player_ids.has(1)
	var p2_dead: bool = _fallen_emperor_player_ids.has(2)
	for unit in _registered_units:
		if is_instance_valid(unit) and unit.is_emperor_card and unit.current_health <= 0:
			if unit.get_owner_player_id() == 1:
				p1_dead = true
			elif unit.get_owner_player_id() == 2:
				p2_dead = true
	if p1_dead and p2_dead:
		return 0
	if p1_dead:
		return 2
	if p2_dead:
		return 1
	return -1


func execute_single_effect(card_effect: CardEffect, effect_context: EffectContext) -> void:
	effect_context.extra_units = _registered_units.duplicate()
	if card_effect.target_selector == null:
		for action in card_effect.actions:
			if has_lethal_emperor():
				return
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
		if has_lethal_emperor():
			return
		if action != null:
			action.execute(effect_context, valid_targets)
