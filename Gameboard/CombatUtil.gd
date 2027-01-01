class_name CombatUtil
extends Node

const DEFAULT_ATTACK_MOTION_PATH := "res://Assets/Animations/DefaultAttackMotion.tres"
const ATTACK_LUNGE_TIMELINE_PATH := "res://Assets/Animations/AttackLungeTimeline.tres"

# Reference to the managers (Assign these in _ready or initialize)
var card_manager: Node2D
var client_event_handler: Node # If needed for callbacks
@export var attack_motion_config: AttackMotionConfig = null

var combat_queue: Array = []
var processing_paused: bool = false
var game_over_queued: bool = false
var game_over_started: bool = false
var pending_befana_caster: BaseCard = null
var pending_mastema_caster: BaseCard = null
var pending_flip_battlecry_card: BaseCard = null

# --- PUBLIC API (Called by ClientEventHandler) ---

func queue_combat_sequence(data: Dictionary):
	if game_over_queued or game_over_started:
		return
	data["type"] = "combat"
	combat_queue.append(data)
	_process_queue()

func queue_flip(card_name: String, is_face_down: bool, reveal_data: Dictionary = {}):
	if game_over_queued or game_over_started:
		return
	combat_queue.append({
		"type": "flip",
		"card": card_name,
		"face_down": is_face_down,
		"reveal_data": reveal_data,
	})
	_process_queue()


func queue_unit_placed(card_name: String, slot_name: StringName, card_data: Dictionary) -> void:
	if game_over_queued or game_over_started:
		return
	combat_queue.append({
		"type": "unit_placed",
		"card_name": card_name,
		"slot_name": slot_name,
		"card_data": card_data,
	})
	_process_queue()


func queue_unit_moved(card_name: String, slot_name: StringName) -> void:
	if game_over_queued or game_over_started:
		return
	combat_queue.append({
		"type": "unit_moved",
		"card_name": card_name,
		"slot_name": slot_name,
	})
	_process_queue()


func queue_board_sync(units_snapshot: Array) -> void:
	if game_over_queued or game_over_started:
		return
	combat_queue.append({
		"type": "board_sync",
		"units_snapshot": units_snapshot
	})
	_process_queue()


func queue_effect_damage_step(target_name: String, damage_amount: int, new_hp: int, is_dead: bool, shield_popped: bool, tick_id: int = 0) -> void:
	if game_over_queued or game_over_started:
		return
	combat_queue.append({
		"type": "effect_damage_step",
		"target_name": target_name,
		"damage_amount": damage_amount,
		"new_hp": new_hp,
		"is_dead": is_dead,
		"shield_popped": shield_popped,
		"tick_id": tick_id,
	})
	_process_queue()


func queue_spell_cast(caster_id: int, card_name: String, card_data: Dictionary, target_card_names: Array) -> void:
	if game_over_queued or game_over_started:
		return
	combat_queue.append({
		"type": "spell_cast",
		"caster_id": caster_id,
		"card_name": card_name,
		"card_data": card_data,
		"target_card_names": target_card_names,
	})
	_process_queue()


func queue_game_over(winner_id: int, reason: String = "") -> void:
	if game_over_queued or game_over_started:
		return
	game_over_queued = true
	if reason == "forfeit" or reason == "opponent_disconnected":
		# Forfeit / disconnect ends immediately without waiting for pending combat animations.
		combat_queue.clear()
	combat_queue.append({
		"type": "game_over",
		"winner_id": winner_id,
		"reason": reason,
	})
	_process_queue()

# --- INTERNAL PROCESSING ---

func _process_queue():
	if processing_paused or combat_queue.is_empty(): return
	
	processing_paused = true
	var event = combat_queue.pop_front()
	
	match event.type:
		"unit_placed":
			if is_instance_valid(client_event_handler) and client_event_handler.has_method("play_unit_placed_sequence"):
				await client_event_handler.play_unit_placed_sequence(
					str(event["card_name"]),
					event["slot_name"],
					event["card_data"]
				)
		"unit_moved":
			if is_instance_valid(client_event_handler) and client_event_handler.has_method("play_unit_moved_sequence"):
				await client_event_handler.play_unit_moved_sequence(
					str(event["card_name"]),
					event["slot_name"]
				)
		"combat":
			await _play_combat_sequence(event)
		"flip":
			await _play_flip_animation(event.card, event.face_down, event.get("reveal_data", {}), true)
		"board_sync":
			play_pending_flip_battlecry_vfx()
			await apply_board_units_sync(event["units_snapshot"])
		"effect_damage_step":
			var batch_tick_id: int = int(event.get("tick_id", 0))
			var step_batch: Array[Dictionary] = [event]
			if batch_tick_id > 0:
				while not combat_queue.is_empty():
					var next_ev: Dictionary = combat_queue[0]
					if str(next_ev.get("type", "")) == "effect_damage_step" and int(next_ev.get("tick_id", 0)) == batch_tick_id:
						step_batch.append(combat_queue.pop_front())
					else:
						break
			if step_batch.size() > 1:
				await play_effect_damage_batch(step_batch)
			else:
				await play_effect_damage_step(
					str(event["target_name"]),
					int(event["damage_amount"]),
					int(event["new_hp"]),
					bool(event["is_dead"]),
					bool(event["shield_popped"])
				)
			if not next_queued_event_is_effect_damage_step():
				play_pending_flip_battlecry_vfx()
		"spell_cast":
			if is_instance_valid(client_event_handler) and client_event_handler.has_method("play_spell_cast_sequence"):
				await client_event_handler.play_spell_cast_sequence(
					int(event["caster_id"]),
					str(event["card_name"]),
					event["card_data"],
					event["target_card_names"]
				)
		"game_over":
			game_over_started = true
			combat_queue.clear()
			if is_instance_valid(client_event_handler) and client_event_handler.has_method("play_game_over_sequence"):
				await client_event_handler.play_game_over_sequence(
					int(event["winner_id"]),
					str(event["reason"])
				)
			processing_paused = false
			return
	
	processing_paused = false
	if event.type != "flip" and not next_queued_event_is_effect_damage_step():
		play_pending_flip_battlecry_vfx()
	_process_queue() # Next!

# --- ANIMATION LOGIC ---

func _play_combat_sequence(data: Dictionary):
	var attacker = _find_card(data.atk) as BaseCard
	var defender = _find_card(data.def) as BaseCard
	if not attacker or not defender: return

	var defender_hp_before: int = defender.current_health
	var attacker_hp_before: int = attacker.current_health

	var has_face_down_reveal: bool = data.reveal_data.has("db_key")
	var pre_combat_hits: Array = data.reveal_data.get("pre_combat_hits", [])
	var reflect_hits: Array = data.reveal_data.get("reflect_hits", [])
	var cleave_hits: Array = data.reveal_data.get("cleave_hits", [])
	var aborted_mid_swing: bool = bool(data.reveal_data.get("aborted_mid_swing", false))

	# --- PRE-STEP: DATA PREPARATION (Silent) ---
	# If this is a reveal, load the visual data for the defender now.
	# We also set the final health value. No visual updates happen yet.
	if has_face_down_reveal:
		var r_data = data.reveal_data
		defender.sync_state_from_data(r_data)
		defender_hp_before = int(r_data.get("current_hp", defender_hp_before))
	defender.current_health = data.def_hp

	# --- PHASE 1: THE ATTACK ---
	if attacker.state_machine:
		attacker.state_machine.transition_to(attacker.state_machine.State.ATTACKING)

	var is_self_attack: bool = (attacker == defender)
	var defender_damage_taken: int = maxi(0, defender_hp_before - int(data.def_hp))
	var attacker_damage_taken: int = maxi(0, attacker_hp_before - int(data.atk_hp))
	var extra_dead_units: Array[BaseCard] = []

	var pre_combat_attacker_damage: int = 0
	for hit_entry in pre_combat_hits:
		if hit_entry is Dictionary and str(hit_entry.get("target_name", "")) == str(attacker.name):
			pre_combat_attacker_damage += int(hit_entry.get("damage", 0))

	var reflect_attacker_damage: int = 0
	for hit_entry in reflect_hits:
		if hit_entry is Dictionary and str(hit_entry.get("target_name", "")) == str(attacker.name):
			reflect_attacker_damage += int(hit_entry.get("damage", 0))

	var on_impact_callback := func() -> void:
		if not is_instance_valid(attacker) or not is_instance_valid(defender):
			return
		# At Impact: update both units' HP and spawn floating damage numbers simultaneously
		if is_self_attack:
			var self_hp: int = mini(int(data.atk_hp), int(data.def_hp))
			var self_dead: bool = bool(data.atk_dead) or bool(data.def_dead)
			var self_dmg: int = maxi(attacker_damage_taken, defender_damage_taken)
			attacker.update_health_display(self_hp, self_dead)
			if self_dmg > 0:
				spawn_floating_damage_text(attacker, self_dmg)
			return
		if not has_face_down_reveal:
			defender.update_health_display(data.def_hp, data.def_dead)
			if defender_damage_taken > 0:
				spawn_floating_damage_text(defender, defender_damage_taken)
		attacker.update_health_display(data.atk_hp, data.atk_dead)
		if attacker_damage_taken > 0:
			spawn_floating_damage_text(attacker, attacker_damage_taken)
		if not reflect_hits.is_empty():
			var reflect_direction: Vector2 = attacker.global_position - defender.global_position
			if reflect_direction.length_squared() < 0.01:
				reflect_direction = Vector2.LEFT
			CardVFXController.play_repel_shockwave_vfx(defender, reflect_direction.normalized())
			CardVFXController.play_ping_damage_vfx(attacker)

	if is_self_attack:
		CardVFXController.play_directional_hit_vfx(attacker, Vector2.UP)
		run_defender_hit_reaction(attacker, Vector2.UP, attack_motion_config, GameConstants.DEFAULT_SCALING)
		on_impact_callback.call()
		await get_tree().create_timer(0.28).timeout
	elif not pre_combat_hits.is_empty():
		var on_repel_impact_callback := func() -> void:
			if not is_instance_valid(attacker) or not is_instance_valid(defender):
				return
			var repel_origin: Vector2 = defender.global_position
			for hit_entry in pre_combat_hits:
				if not (hit_entry is Dictionary):
					continue
				var target_name_value: String = str(hit_entry.get("target_name", ""))
				var hit_shield_popped: bool = bool(hit_entry.get("shield_popped", false))
				var hit_damage: int = int(hit_entry.get("damage", 0))
				var hit_new_hp: int = int(hit_entry.get("new_hp", 0))
				var hit_is_dead: bool = bool(hit_entry.get("is_dead", false))
				if target_name_value == str(attacker.name):
					if hit_shield_popped:
						spawn_floating_damage_text(attacker, 0, "BLOCKED")
					else:
						attacker.update_health_display(hit_new_hp, hit_is_dead)
						if hit_damage > 0:
							spawn_floating_damage_text(attacker, hit_damage)
				else:
					var side_target := _find_card(target_name_value) as BaseCard
					if not is_instance_valid(side_target):
						continue
					if hit_shield_popped:
						spawn_floating_damage_text(side_target, 0, "BLOCKED")
					else:
						side_target.update_health_display(hit_new_hp, hit_is_dead)
						if hit_damage > 0:
							var side_hit_dir: Vector2 = (side_target.global_position - repel_origin).normalized()
							if side_hit_dir.length_squared() < 0.01:
								side_hit_dir = Vector2.UP
							CardVFXController.play_ping_damage_vfx(side_target)
							run_defender_hit_reaction(side_target, side_hit_dir, attack_motion_config, GameConstants.DEFAULT_SCALING)
							spawn_floating_damage_text(side_target, hit_damage)
						if hit_is_dead and side_target != defender and not extra_dead_units.has(side_target):
							extra_dead_units.append(side_target)
			if aborted_mid_swing and bool(data.def_dead) and is_instance_valid(defender):
				defender.update_health_display(0, true)

		var on_breakthrough_impact_callback := func() -> void:
			if not is_instance_valid(attacker) or not is_instance_valid(defender):
				return
			if not has_face_down_reveal:
				defender.update_health_display(data.def_hp, data.def_dead)
				if defender_damage_taken > 0:
					spawn_floating_damage_text(defender, defender_damage_taken)
			var remaining_attacker_damage: int = maxi(0, attacker_damage_taken - pre_combat_attacker_damage - reflect_attacker_damage)
			attacker.update_health_display(data.atk_hp, data.atk_dead)
			if remaining_attacker_damage > 0:
				spawn_floating_damage_text(attacker, remaining_attacker_damage)
			if not reflect_hits.is_empty():
				var reflect_direction: Vector2 = attacker.global_position - defender.global_position
				if reflect_direction.length_squared() < 0.01:
					reflect_direction = Vector2.LEFT
				CardVFXController.play_repel_shockwave_vfx(defender, reflect_direction.normalized())
				CardVFXController.play_ping_damage_vfx(attacker)
				if reflect_attacker_damage > 0:
					spawn_floating_damage_text(attacker, reflect_attacker_damage)

		await run_repelled_attack_lunge(
			self,
			attacker,
			defender,
			aborted_mid_swing,
			on_repel_impact_callback,
			on_breakthrough_impact_callback,
			attack_motion_config,
			GameConstants.DEFAULT_SCALING
		)
	else:
		await play_attack_lunge_animation(attacker, defender, on_impact_callback)

	if is_instance_valid(attacker) and attacker.state_machine:
		attacker.state_machine.transition_to(attacker.state_machine.State.ON_BOARD_IDLE)

	# --- PHASE 2: THE REVEAL & DAMAGE DISPLAY (always before cleave splash) ---
	if has_face_down_reveal:
		defender._update_health_visual()
		await _play_flip_animation(defender.name, false)
		if defender_damage_taken > 0:
			spawn_floating_damage_text(defender, defender_damage_taken)
		await get_tree().create_timer(0.18 if not cleave_hits.is_empty() else 0.5).timeout

	# --- PHASE 2B: SIMULTANEOUS CLEAVE / SPLASH AOE (e.g. Kaumodaki, Otso) ---
	if not cleave_hits.is_empty():
		if not has_face_down_reveal:
			await get_tree().create_timer(0.08).timeout
		# Reveal any face-down cleave targets BEFORE cleave damage lands
		var cleave_reveal_targets: Array[BaseCard] = []
		for hit_entry in cleave_hits:
			if not (hit_entry is Dictionary):
				continue
			var cleave_target := _find_card(str(hit_entry.get("target_name", ""))) as BaseCard
			if not is_instance_valid(cleave_target):
				continue
			var cleave_reveal_data: Variant = hit_entry.get("reveal_data", null)
			if cleave_reveal_data is Dictionary and not (cleave_reveal_data as Dictionary).is_empty():
				cleave_target.sync_state_from_data(cleave_reveal_data as Dictionary)
				cleave_target._update_health_visual()
				if not cleave_reveal_targets.has(cleave_target):
					cleave_reveal_targets.append(cleave_target)
			elif cleave_target.is_face_down and not cleave_reveal_targets.has(cleave_target):
				cleave_reveal_targets.append(cleave_target)
		if cleave_reveal_targets.size() == 1:
			await _play_flip_animation(cleave_reveal_targets[0].name, false)
			await get_tree().create_timer(0.14).timeout
		elif cleave_reveal_targets.size() > 1:
			for idx_r in range(cleave_reveal_targets.size() - 1):
				_play_flip_animation(cleave_reveal_targets[idx_r].name, false)
			await _play_flip_animation(cleave_reveal_targets[cleave_reveal_targets.size() - 1].name, false)
			await get_tree().create_timer(0.14).timeout

		var impact_origin: Vector2 = defender.global_position if is_instance_valid(defender) else (attacker.global_position if is_instance_valid(attacker) else Vector2.ZERO)
		for hit_entry in cleave_hits:
			if not (hit_entry is Dictionary):
				continue
			var cleave_target := _find_card(str(hit_entry.get("target_name", ""))) as BaseCard
			if not is_instance_valid(cleave_target):
				continue
			var c_shield: bool = bool(hit_entry.get("shield_popped", false))
			var c_dmg: int = int(hit_entry.get("damage", 0))
			var c_hp: int = int(hit_entry.get("new_hp", cleave_target.current_health))
			var c_dead: bool = bool(hit_entry.get("is_dead", false))
			if c_shield:
				spawn_floating_damage_text(cleave_target, 0, "BLOCKED")
			else:
				cleave_target.update_health_display(c_hp, c_dead)
				if c_dmg > 0:
					var hit_dir: Vector2 = (cleave_target.global_position - impact_origin).normalized()
					if hit_dir.length_squared() < 0.01:
						hit_dir = Vector2.UP
					CardVFXController.play_ping_damage_vfx(cleave_target)
					run_defender_hit_reaction(cleave_target, hit_dir, attack_motion_config, GameConstants.DEFAULT_SCALING)
					spawn_floating_damage_text(cleave_target, c_dmg)
				if c_dead and not extra_dead_units.has(cleave_target):
					extra_dead_units.append(cleave_target)

	# --- PHASE 3: BRIEF BEAT FOR DAMAGE TEXT & 0 HP BEFORE DISSOLVE ---
	if data.def_dead or data.atk_dead or not extra_dead_units.is_empty():
		await get_tree().create_timer(0.52).timeout
		var all_dead_to_dissolve: Array[BaseCard] = []
		if is_self_attack and (data.def_dead or data.atk_dead) and is_instance_valid(attacker):
			all_dead_to_dissolve.append(attacker)
		else:
			if data.def_dead and is_instance_valid(defender):
				all_dead_to_dissolve.append(defender)
			if data.atk_dead and is_instance_valid(attacker) and not all_dead_to_dissolve.has(attacker):
				all_dead_to_dissolve.append(attacker)
		for extra_victim in extra_dead_units:
			if is_instance_valid(extra_victim) and not all_dead_to_dissolve.has(extra_victim):
				all_dead_to_dissolve.append(extra_victim)
		if all_dead_to_dissolve.size() == 1:
			await _kill_unit(all_dead_to_dissolve[0])
		elif all_dead_to_dissolve.size() > 1:
			for idx_d in range(all_dead_to_dissolve.size() - 1):
				_kill_unit(all_dead_to_dissolve[idx_d])
			await _kill_unit(all_dead_to_dissolve[all_dead_to_dissolve.size() - 1])
	
	# Final Refresh
	card_manager.board_state.precompute_all_movement_maps()
	if card_manager.has_node("CardSelectionManager"):
		card_manager.get_node("CardSelectionManager").refresh_selection_overlays()
	if is_instance_valid(client_event_handler):
		if client_event_handler.has_method("refresh_all_board_lift_visuals"):
			client_event_handler.refresh_all_board_lift_visuals()
		if client_event_handler.has_method("refresh_emperor_skill_button"):
			client_event_handler.refresh_emperor_skill_button()


## Resolves the active AttackMotionConfig (Inspector override -> DefaultAttackMotion.tres -> fallback defaults).
static func load_attack_motion_config(override_config: AttackMotionConfig = null) -> AttackMotionConfig:
	if override_config != null:
		return override_config
	if ResourceLoader.exists(DEFAULT_ATTACK_MOTION_PATH):
		var loaded := load(DEFAULT_ATTACK_MOTION_PATH) as AttackMotionConfig
		if loaded != null:
			return loaded
	return AttackMotionConfig.new()


## Replicates the weighty original-game attack lunge using Inspector-editable AttackMotionConfig:
## Lift & deep pull-back -> tense apex tremor -> upright body slam (capped for ranged) -> hitstop + defender shake -> elastic rebound.
func play_attack_lunge_animation(attacker: BaseCard, defender: BaseCard, on_impact: Callable) -> void:
	await run_attack_lunge(self, attacker, defender, on_impact, attack_motion_config, GameConstants.DEFAULT_SCALING)


## Shared static entry point used by both real matches (CombatUtil) and CardSandbox.
static func run_attack_lunge(
	host_node: Node,
	attacker: BaseCard,
	defender: BaseCard,
	on_impact: Callable = Callable(),
	override_config: AttackMotionConfig = null,
	override_base_scale: Vector2 = Vector2.ZERO
) -> void:
	if OS.has_feature("server") or not is_instance_valid(host_node) or not is_instance_valid(attacker) or not is_instance_valid(defender):
		if on_impact.is_valid():
			on_impact.call()
		return

	var config: AttackMotionConfig = load_attack_motion_config(override_config)
	# Range >= 2 units fire the animated directional Crossbow + Bolt projectile instead of body-slamming!
	if attacker.current_attack_range >= 2:
		var attacker_pos: Vector2 = attacker.card_is_in_slot.global_position if is_instance_valid(attacker.card_is_in_slot) else attacker.global_position
		var defender_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
		var shot_dir: Vector2 = (defender_pos - attacker_pos).normalized() if defender_pos.distance_to(attacker_pos) > 1.0 else Vector2.RIGHT
		var ranged_defender_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else defender.scale
		await CardVFXController.play_ranged_crossbow_vfx(host_node, attacker, defender, func() -> void:
			if is_instance_valid(defender):
				run_defender_hit_reaction(defender, shot_dir, config, ranged_defender_scale)
			if on_impact.is_valid():
				on_impact.call()
		)
		await host_node.get_tree().create_timer(0.18).timeout
		return

	const YOKOTSU_STICK_VFX_PATH := "res://Scenes/VFX/OnmyodoYoKotsuStickVFX.tscn"
	if attacker.db_key == "Yo Kotsu" and ResourceLoader.exists(YOKOTSU_STICK_VFX_PATH):
		var stick_scene := load(YOKOTSU_STICK_VFX_PATH) as PackedScene
		if stick_scene != null:
			var stick_vfx := stick_scene.instantiate() as Node2D
			if stick_vfx != null:
				var attacker_pos: Vector2 = attacker.card_is_in_slot.global_position if is_instance_valid(attacker.card_is_in_slot) else attacker.global_position
				var defender_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
				var strike_dir: Vector2 = (defender_pos - attacker_pos).normalized() if defender_pos.distance_to(attacker_pos) > 1.0 else Vector2.RIGHT
				var stick_defender_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else defender.scale
				var vfx_parent: Node = attacker.get_parent() if is_instance_valid(attacker.get_parent()) else host_node
				stick_vfx.z_index = 42
				vfx_parent.add_child(stick_vfx)
				var swing_dur: float = float(stick_vfx.get("swing_duration")) if stick_vfx.get("swing_duration") != null else 0.48
				var impact_delay: float = maxf(0.05, swing_dur * 0.48)
				var attacker_hop_pos: Vector2 = attacker_pos + strike_dir * minf(26.0, attacker_pos.distance_to(defender_pos) * 0.35)
				var hop_tween := host_node.create_tween()
				hop_tween.tween_property(attacker, "global_position", attacker_hop_pos, impact_delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				hop_tween.tween_callback(func() -> void:
					if is_instance_valid(defender):
						run_defender_hit_reaction(defender, strike_dir, config, stick_defender_scale)
					if on_impact.is_valid():
						on_impact.call()
				)
				hop_tween.tween_property(attacker, "global_position", attacker_pos, maxf(0.14, swing_dur - impact_delay)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				await stick_vfx.call("play_stick_swing", defender_pos, strike_dir.angle(), false, null)
				if is_instance_valid(stick_vfx):
					stick_vfx.queue_free()
				return

	if override_config == null and ResourceLoader.exists(ATTACK_LUNGE_TIMELINE_PATH):
		var timeline_anim := load(ATTACK_LUNGE_TIMELINE_PATH) as Animation
		if timeline_anim != null and timeline_anim.length > 0.0:
			await run_attack_lunge_from_timeline(host_node, attacker, defender, timeline_anim, config, on_impact, override_base_scale)
			return

	if attacker.has_method("set_board_lift_visual"):
		attacker.set_board_lift_visual(false, true)
	if attacker.has_node("AnimationPlayer"):
		var attacker_anim := attacker.get_node("AnimationPlayer") as AnimationPlayer
		if attacker_anim.is_playing():
			attacker_anim.stop()

	var attacker_rest_pos: Vector2 = attacker.card_is_in_slot.global_position if is_instance_valid(attacker.card_is_in_slot) else attacker.global_position
	var defender_rest_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
	var to_defender: Vector2 = defender_rest_pos - attacker_rest_pos
	var distance: float = maxf(to_defender.length(), 1.0)
	var attack_dir: Vector2 = to_defender / distance
	var base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else attacker.scale
	var defender_base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else defender.scale

	var is_horizontal: bool = absf(attack_dir.x) >= absf(attack_dir.y)
	var horiz_sign: float = 1.0 if attack_dir.x >= 0.0 else -1.0

	var windup_pos: Vector2 = attacker_rest_pos - attack_dir * config.pullback_distance + Vector2(0.0, config.windup_lift_y)
	# Cap forward lunge distance so 2-tile ranged attacks lunge cleanly in the target's direction without flying across the board.
	var forward_travel: float = minf(maxf(0.0, distance - config.contact_stop_offset), config.max_forward_lunge_distance)
	var impact_pos: Vector2 = attacker_rest_pos + attack_dir * forward_travel

	var windup_scale: Vector2 = base_scale * config.windup_scale_mult
	var strike_scale: Vector2 = base_scale * (
		Vector2(config.strike_scale_parallel, config.strike_scale_perpendicular)
		if is_horizontal else
		Vector2(config.strike_scale_perpendicular, config.strike_scale_parallel)
	)
	var subtle_windup_tilt: float = (-horiz_sign * deg_to_rad(config.windup_tilt_degrees)) if is_horizontal else 0.0

	var original_z: int = attacker.z_index
	attacker.z_index = 30
	attacker.is_animating_move = true
	attacker.rotation = 0.0
	attacker.skew = 0.0

	var shadow_node: ColorRect = attacker.ensure_board_shadow_node() if attacker.has_method("ensure_board_shadow_node") else null
	var shadow_rest_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(shadow_node):
		shadow_rest_pos = -shadow_node.size * 0.5 + Vector2(0.0, 18.0)
		shadow_node.visible = true

	# Phase 1: Lift & deep anticipation pull-back
	var windup_tween := host_node.create_tween().set_parallel(true)
	windup_tween.tween_property(attacker, "global_position", windup_pos, config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	windup_tween.tween_property(attacker, "scale", windup_scale, config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	windup_tween.tween_property(attacker, "rotation", subtle_windup_tilt, config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_instance_valid(shadow_node):
		windup_tween.tween_property(shadow_node, "modulate:a", 0.95, config.windup_duration * 0.88).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		windup_tween.tween_property(shadow_node, "position", shadow_rest_pos + Vector2(0.0, 18.0), config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await windup_tween.finished
	if not is_instance_valid(attacker) or not is_instance_valid(host_node):
		return

	# Phase 2: Tense charge-up tremor / micro-shake at peak pullback before launch
	var perp_dir: Vector2 = Vector2(-attack_dir.y, attack_dir.x)
	if config.tremor_amplitude > 0.0 or config.tremor_tilt_degrees > 0.0:
		var amp: float = config.tremor_amplitude
		var rot_rad: float = deg_to_rad(config.tremor_tilt_degrees)
		var step_dur: float = config.tremor_step_duration
		var shake_tween := host_node.create_tween()
		var tremor_steps: Array[Dictionary] = [
			{"offset": perp_dir * amp - attack_dir * 2.5, "rot": rot_rad, "scale": windup_scale * 1.015},
			{"offset": -perp_dir * amp - attack_dir * 4.0, "rot": -rot_rad, "scale": windup_scale * 1.025},
			{"offset": perp_dir * (amp * 0.8) - attack_dir * 5.0, "rot": rot_rad * 0.8, "scale": windup_scale * 1.03},
			{"offset": -attack_dir * 5.5, "rot": 0.0, "scale": windup_scale * 1.035},
		]
		for step in tremor_steps:
			shake_tween.tween_property(attacker, "global_position", windup_pos + step["offset"], step_dur).set_trans(Tween.TRANS_SINE)
			shake_tween.parallel().tween_property(attacker, "rotation", step["rot"], step_dur).set_trans(Tween.TRANS_SINE)
			shake_tween.parallel().tween_property(attacker, "scale", step["scale"], step_dur).set_trans(Tween.TRANS_SINE)
		await shake_tween.finished
		if not is_instance_valid(attacker) or not is_instance_valid(host_node):
			return

	# Phase 3: Explosive upright body slam (rotation = 0.0 so it hits squarely side-to-side)
	var slam_tween := host_node.create_tween().set_parallel(true)
	slam_tween.tween_property(attacker, "global_position", impact_pos, config.slam_duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	slam_tween.tween_property(attacker, "scale", strike_scale, config.slam_duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	slam_tween.tween_property(attacker, "rotation", 0.0, minf(0.05, config.slam_duration)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_instance_valid(shadow_node):
		slam_tween.tween_property(shadow_node, "position", shadow_rest_pos + Vector2(0.0, 4.0), config.slam_duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await slam_tween.finished
	if not is_instance_valid(attacker) or not is_instance_valid(host_node):
		return

	# Phase 4: Impact moment (defender white flash & shake + HP/damage numbers + brief hitstop shudder)
	if on_impact.is_valid():
		on_impact.call()
	if is_instance_valid(defender):
		run_defender_hit_reaction(defender, attack_dir, config, defender_base_scale)

	if config.hitstop_duration > 0.0:
		var half_hitstop: float = config.hitstop_duration * 0.5
		var shudder: float = config.hitstop_shudder_amplitude
		var hitstop_tween := host_node.create_tween()
		hitstop_tween.tween_property(attacker, "global_position", impact_pos + perp_dir * shudder, half_hitstop)
		hitstop_tween.tween_property(attacker, "global_position", impact_pos - perp_dir * (shudder * 0.8), half_hitstop)
		await hitstop_tween.finished
		if not is_instance_valid(attacker) or not is_instance_valid(host_node):
			return

	# Phase 5: Snappy elastic rebound back into home slot
	var retract_tween := host_node.create_tween().set_parallel(true)
	retract_tween.tween_property(attacker, "global_position", attacker_rest_pos, config.retract_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	retract_tween.tween_property(attacker, "scale", base_scale, config.retract_duration * 0.91).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	retract_tween.tween_property(attacker, "rotation", 0.0, config.retract_duration * 0.82).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_instance_valid(shadow_node):
		retract_tween.tween_property(shadow_node, "modulate:a", 0.0, config.retract_duration * 0.82).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		retract_tween.tween_property(shadow_node, "position", shadow_rest_pos, config.retract_duration * 0.91).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await retract_tween.finished

	if is_instance_valid(attacker):
		attacker.global_position = attacker_rest_pos
		attacker.scale = base_scale
		attacker.rotation = 0.0
		attacker.skew = 0.0
		attacker.z_index = maxi(1, original_z)
		attacker.is_animating_move = false


## Mid-swing repel / knockback lunge for pre-combat ON_ATTACKED effects (e.g. Kala, Pani).
## Winds up and surges ~56% toward the defender, gets intercepted by a shockwave before contact,
## and either gets violently blasted backward past its home tile (aborted_mid_swing = true)
## or staggers briefly before breaking through to hit the defender (aborted_mid_swing = false).
static func run_repelled_attack_lunge(
	host_node: Node,
	attacker: BaseCard,
	defender: BaseCard,
	aborted_mid_swing: bool,
	on_repel_impact: Callable = Callable(),
	on_combat_impact: Callable = Callable(),
	override_config: AttackMotionConfig = null,
	override_base_scale: Vector2 = Vector2.ZERO
) -> void:
	if OS.has_feature("server") or not is_instance_valid(host_node) or not is_instance_valid(attacker) or not is_instance_valid(defender):
		if on_repel_impact.is_valid():
			on_repel_impact.call()
		if not aborted_mid_swing and on_combat_impact.is_valid():
			on_combat_impact.call()
		return

	var config: AttackMotionConfig = load_attack_motion_config(override_config)
	if attacker.has_method("set_board_lift_visual"):
		attacker.set_board_lift_visual(false, true)
	if attacker.has_node("AnimationPlayer"):
		var attacker_anim := attacker.get_node("AnimationPlayer") as AnimationPlayer
		if attacker_anim.is_playing():
			attacker_anim.stop()

	var attacker_rest_pos: Vector2 = attacker.card_is_in_slot.global_position if is_instance_valid(attacker.card_is_in_slot) else attacker.global_position
	var defender_rest_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
	var to_defender: Vector2 = defender_rest_pos - attacker_rest_pos
	var distance: float = maxf(to_defender.length(), 1.0)
	var attack_dir: Vector2 = to_defender / distance
	var perp_dir: Vector2 = Vector2(-attack_dir.y, attack_dir.x)
	var is_horizontal: bool = absf(attack_dir.x) >= absf(attack_dir.y)
	var horiz_sign: float = 1.0 if attack_dir.x >= 0.0 else -1.0

	var base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else attacker.scale
	var defender_base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else defender.scale
	var forward_travel: float = minf(maxf(0.0, distance - config.contact_stop_offset), config.max_forward_lunge_distance)
	var windup_pos: Vector2 = attacker_rest_pos - attack_dir * config.pullback_distance + Vector2(0.0, config.windup_lift_y)
	var intercept_pos: Vector2 = attacker_rest_pos + attack_dir * (forward_travel * 0.56)
	var impact_pos: Vector2 = attacker_rest_pos + attack_dir * forward_travel

	var windup_scale: Vector2 = base_scale * config.windup_scale_mult
	var strike_scale: Vector2 = base_scale * (
		Vector2(config.strike_scale_parallel, config.strike_scale_perpendicular)
		if is_horizontal else
		Vector2(config.strike_scale_perpendicular, config.strike_scale_parallel)
	)
	var subtle_windup_tilt: float = (-horiz_sign * deg_to_rad(config.windup_tilt_degrees)) if is_horizontal else 0.0

	var original_z: int = attacker.z_index
	attacker.z_index = 30
	attacker.is_animating_move = true
	attacker.rotation = 0.0
	attacker.skew = 0.0

	var shadow_node: ColorRect = attacker.ensure_board_shadow_node() if attacker.has_method("ensure_board_shadow_node") else null
	var shadow_rest_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(shadow_node):
		shadow_rest_pos = -shadow_node.size * 0.5 + Vector2(0.0, 18.0)
		shadow_node.visible = true

	# Phase 1: Lift & weighty anticipation pullback
	var windup_tween := host_node.create_tween().set_parallel(true)
	windup_tween.tween_property(attacker, "global_position", windup_pos, config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	windup_tween.tween_property(attacker, "scale", windup_scale, config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	windup_tween.tween_property(attacker, "rotation", subtle_windup_tilt, config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_instance_valid(shadow_node):
		windup_tween.tween_property(shadow_node, "modulate:a", 0.95, config.windup_duration * 0.88).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		windup_tween.tween_property(shadow_node, "position", shadow_rest_pos + Vector2(0.0, 18.0), config.windup_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await windup_tween.finished
	if not is_instance_valid(attacker) or not is_instance_valid(defender) or not is_instance_valid(host_node):
		return

	# Phase 2: Mid-swing lunge stopping short of contact with defender
	var lunge_duration: float = maxf(0.07, config.slam_duration * 0.85)
	var lunge_tween := host_node.create_tween().set_parallel(true)
	lunge_tween.tween_property(attacker, "global_position", intercept_pos, lunge_duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	lunge_tween.tween_property(attacker, "scale", strike_scale, lunge_duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	lunge_tween.tween_property(attacker, "rotation", 0.0, minf(0.05, lunge_duration)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_instance_valid(shadow_node):
		lunge_tween.tween_property(shadow_node, "position", shadow_rest_pos + Vector2(0.0, 8.0), lunge_duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await lunge_tween.finished
	if not is_instance_valid(attacker) or not is_instance_valid(defender) or not is_instance_valid(host_node):
		return

	# Phase 3: Mid-swing intercept shockwave + counter damage on attacker + crisp hitstop shudder
	if on_repel_impact.is_valid():
		on_repel_impact.call()
	if is_instance_valid(defender):
		CardVFXController.play_repel_shockwave_vfx(defender, -attack_dir)
	if is_instance_valid(attacker) and not attacker.has_meta("dying"):
		CardVFXController.play_ping_damage_vfx(attacker)
		attacker.modulate = Color(2.2, 1.15, 1.15, 1.0)
		var shudder_tween := host_node.create_tween()
		shudder_tween.tween_property(attacker, "global_position", intercept_pos + perp_dir * 7.0, 0.03)
		shudder_tween.tween_property(attacker, "global_position", intercept_pos - perp_dir * 6.0, 0.03)
		await shudder_tween.finished
		if not is_instance_valid(attacker) or not is_instance_valid(host_node):
			return

	if aborted_mid_swing:
		# Phase 4A: Blasted backward past home tile — defender takes zero contact damage
		var knockback_pos: Vector2 = attacker_rest_pos - attack_dir * 42.0 + Vector2(0.0, -10.0)
		var recoil_scale: Vector2 = base_scale * (Vector2(0.86, 1.14) if is_horizontal else Vector2(1.14, 0.86))
		var recoil_tilt: float = (-horiz_sign * deg_to_rad(14.0)) if is_horizontal else deg_to_rad(10.0)

		var blast_tween := host_node.create_tween().set_parallel(true)
		blast_tween.tween_property(attacker, "global_position", knockback_pos, 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		blast_tween.tween_property(attacker, "scale", recoil_scale, 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		blast_tween.tween_property(attacker, "rotation", recoil_tilt, 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if is_instance_valid(shadow_node):
			blast_tween.tween_property(shadow_node, "position", shadow_rest_pos + Vector2(0.0, 20.0), 0.13).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await blast_tween.finished
		if not is_instance_valid(attacker) or not is_instance_valid(host_node):
			return

		var settle_tween := host_node.create_tween().set_parallel(true)
		settle_tween.tween_property(attacker, "global_position", attacker_rest_pos, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		settle_tween.tween_property(attacker, "scale", base_scale, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		settle_tween.tween_property(attacker, "rotation", 0.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		settle_tween.tween_property(attacker, "modulate", Color.WHITE, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if is_instance_valid(shadow_node):
			settle_tween.tween_property(shadow_node, "modulate:a", 0.0, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			settle_tween.tween_property(shadow_node, "position", shadow_rest_pos, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await settle_tween.finished
	else:
		# Phase 4B: Survived pre-combat hit — stagger back slightly, then break through to strike defender
		var stagger_pos: Vector2 = attacker_rest_pos + attack_dir * (forward_travel * 0.18)
		var stagger_tween := host_node.create_tween().set_parallel(true)
		stagger_tween.tween_property(attacker, "global_position", stagger_pos, 0.11).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		stagger_tween.tween_property(attacker, "scale", base_scale * 0.96, 0.11).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		stagger_tween.tween_property(attacker, "modulate", Color.WHITE, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await stagger_tween.finished
		if not is_instance_valid(attacker) or not is_instance_valid(defender) or not is_instance_valid(host_node):
			return

		var breakthrough_tween := host_node.create_tween().set_parallel(true)
		breakthrough_tween.tween_property(attacker, "global_position", impact_pos, 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		breakthrough_tween.tween_property(attacker, "scale", strike_scale, 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		if is_instance_valid(shadow_node):
			breakthrough_tween.tween_property(shadow_node, "position", shadow_rest_pos + Vector2(0.0, 4.0), 0.09).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		await breakthrough_tween.finished
		if not is_instance_valid(attacker) or not is_instance_valid(host_node):
			return

		if on_combat_impact.is_valid():
			on_combat_impact.call()
		if is_instance_valid(defender):
			CardVFXController.play_directional_hit_vfx(defender, attack_dir)
			run_defender_hit_reaction(defender, attack_dir, config, defender_base_scale)

		if config.hitstop_duration > 0.0:
			var half_hitstop: float = config.hitstop_duration * 0.5
			var shudder: float = config.hitstop_shudder_amplitude
			var hitstop_tween := host_node.create_tween()
			hitstop_tween.tween_property(attacker, "global_position", impact_pos + perp_dir * shudder, half_hitstop)
			hitstop_tween.tween_property(attacker, "global_position", impact_pos - perp_dir * (shudder * 0.8), half_hitstop)
			await hitstop_tween.finished
			if not is_instance_valid(attacker) or not is_instance_valid(host_node):
				return

		var retract_tween := host_node.create_tween().set_parallel(true)
		retract_tween.tween_property(attacker, "global_position", attacker_rest_pos, config.retract_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		retract_tween.tween_property(attacker, "scale", base_scale, config.retract_duration * 0.91).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		retract_tween.tween_property(attacker, "rotation", 0.0, config.retract_duration * 0.82).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if is_instance_valid(shadow_node):
			retract_tween.tween_property(shadow_node, "modulate:a", 0.0, config.retract_duration * 0.82).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			retract_tween.tween_property(shadow_node, "position", shadow_rest_pos, config.retract_duration * 0.91).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await retract_tween.finished

	if is_instance_valid(attacker) and not attacker.has_meta("dying"):
		attacker.global_position = attacker_rest_pos
		attacker.scale = base_scale
		attacker.rotation = 0.0
		attacker.skew = 0.0
		attacker.modulate = Color.WHITE
		attacker.z_index = maxi(1, original_z)
		attacker.is_animating_move = false
		if is_instance_valid(shadow_node):
			shadow_node.position = shadow_rest_pos
			if not attacker.is_board_lift_active:
				shadow_node.modulate.a = 0.0


## Samples the editor-authored AttackLungeTimeline.tres frame-by-frame and projects it dynamically
## along any attack direction (melee or ranged) for both real matches and CardSandbox.
static func run_attack_lunge_from_timeline(
	host_node: Node,
	attacker: BaseCard,
	defender: BaseCard,
	timeline_anim: Animation,
	config: AttackMotionConfig,
	on_impact: Callable = Callable(),
	override_base_scale: Vector2 = Vector2.ZERO
) -> void:
	if attacker.has_method("set_board_lift_visual"):
		attacker.set_board_lift_visual(false, true)
	if attacker.has_node("AnimationPlayer"):
		var attacker_anim := attacker.get_node("AnimationPlayer") as AnimationPlayer
		if attacker_anim.is_playing():
			attacker_anim.stop()

	var attacker_rest_pos: Vector2 = attacker.card_is_in_slot.global_position if is_instance_valid(attacker.card_is_in_slot) else attacker.global_position
	var defender_rest_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
	var to_defender: Vector2 = defender_rest_pos - attacker_rest_pos
	var distance: float = maxf(to_defender.length(), 1.0)
	var attack_dir: Vector2 = to_defender / distance
	var perp_dir: Vector2 = Vector2(-attack_dir.y, attack_dir.x)
	var is_horizontal: bool = absf(attack_dir.x) >= absf(attack_dir.y)
	var horiz_sign: float = 1.0 if attack_dir.x >= 0.0 else -1.0

	var base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else attacker.scale
	var defender_base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else defender.scale
	var defender_rest_modulate: Color = defender.modulate

	var tracks: Dictionary = {}
	var impact_time: float = timeline_anim.length * 0.6
	for track_idx in range(timeline_anim.get_track_count()):
		var track_type := timeline_anim.track_get_type(track_idx)
		if track_type == Animation.TYPE_VALUE:
			var sub_path := String(timeline_anim.track_get_path(track_idx))
			var colon_idx := sub_path.find(":")
			var prop_name := sub_path.substr(colon_idx + 1) if colon_idx != -1 else sub_path
			tracks[prop_name] = track_idx
		elif track_type == Animation.TYPE_METHOD:
			for key_idx in range(timeline_anim.track_get_key_count(track_idx)):
				if String(timeline_anim.method_track_get_name(track_idx, key_idx)) == "on_impact_frame":
					impact_time = timeline_anim.track_get_key_time(track_idx, key_idx)
					break

	# Compute scale factor for positive forward travel so melee hits cleanly and 2-tile ranged attacks stay capped.
	var peak_forward: float = 1.0
	if tracks.has("forward_offset"):
		var fwd_track: int = tracks["forward_offset"]
		for key_idx in range(timeline_anim.track_get_key_count(fwd_track)):
			var key_val: float = float(timeline_anim.track_get_key_value(fwd_track, key_idx))
			if key_val > peak_forward:
				peak_forward = key_val
	var desired_forward: float = minf(maxf(0.0, distance - config.contact_stop_offset), config.max_forward_lunge_distance)
	var forward_positive_scale: float = desired_forward / maxf(peak_forward, 1.0)

	var original_z: int = attacker.z_index
	attacker.z_index = 30
	attacker.is_animating_move = true
	attacker.rotation = 0.0
	attacker.skew = 0.0

	var shadow_node: ColorRect = attacker.ensure_board_shadow_node() if attacker.has_method("ensure_board_shadow_node") else null
	var shadow_rest_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(shadow_node):
		shadow_rest_pos = -shadow_node.size * 0.5 + Vector2(0.0, 18.0)
		shadow_node.visible = true

	var state := {"impact_fired": false}
	var sample_float := func(prop_name: String, time_sec: float, fallback: float) -> float:
		if not tracks.has(prop_name):
			return fallback
		return float(timeline_anim.value_track_interpolate(tracks[prop_name], time_sec))

	var apply_sample := func(time_sec: float) -> void:
		if not state["impact_fired"] and time_sec >= impact_time:
			state["impact_fired"] = true
			if is_instance_valid(defender):
				CardVFXController.play_directional_hit_vfx(defender, attack_dir)
			if on_impact.is_valid():
				on_impact.call()

		if is_instance_valid(attacker) and not attacker.has_meta("dying"):
			var raw_fwd: float = sample_float.call("forward_offset", time_sec, 0.0)
			var fwd: float = raw_fwd * forward_positive_scale if raw_fwd > 0.0 else raw_fwd
			var perp: float = sample_float.call("perp_offset", time_sec, 0.0)
			var lift: float = sample_float.call("lift_y", time_sec, 0.0)
			var sp: float = sample_float.call("scale_parallel", time_sec, 1.0)
			var sq: float = sample_float.call("scale_perpendicular", time_sec, 1.0)
			var tilt: float = sample_float.call("tilt_degrees", time_sec, 0.0)
			attacker.global_position = attacker_rest_pos + attack_dir * fwd + perp_dir * perp + Vector2(0.0, lift)
			attacker.scale = base_scale * (Vector2(sp, sq) if is_horizontal else Vector2(sq, sp))
			attacker.rotation = deg_to_rad(tilt * horiz_sign) if is_horizontal else deg_to_rad(tilt)
			if is_instance_valid(shadow_node):
				shadow_node.modulate.a = clampf(sample_float.call("shadow_alpha", time_sec, 0.0), 0.0, 1.0)
				shadow_node.position = shadow_rest_pos + Vector2(0.0, sample_float.call("shadow_offset_y", time_sec, 0.0))

		if is_instance_valid(defender) and not defender.has_meta("dying"):
			var kb: float = sample_float.call("defender_knockback", time_sec, 0.0)
			var dshake: float = sample_float.call("defender_shake", time_sec, 0.0)
			var dflash: float = clampf(sample_float.call("defender_flash", time_sec, 0.0), 0.0, 1.0)
			var dsp: float = sample_float.call("defender_scale_parallel", time_sec, 1.0)
			var dsq: float = sample_float.call("defender_scale_perpendicular", time_sec, 1.0)
			defender.global_position = defender_rest_pos + attack_dir * kb + perp_dir * dshake
			defender.scale = defender_base_scale * (Vector2(dsp, dsq) if is_horizontal else Vector2(dsq, dsp))
			defender.modulate = defender_rest_modulate.lerp(config.defender_flash_color, dflash)

	var playback_tween := host_node.create_tween()
	playback_tween.tween_method(apply_sample, 0.0, timeline_anim.length, timeline_anim.length)
	await playback_tween.finished

	if not state["impact_fired"] and on_impact.is_valid():
		state["impact_fired"] = true
		on_impact.call()

	if is_instance_valid(attacker) and not attacker.has_meta("dying"):
		attacker.global_position = attacker_rest_pos
		attacker.scale = base_scale
		attacker.rotation = 0.0
		attacker.skew = 0.0
		attacker.z_index = maxi(1, original_z)
		attacker.is_animating_move = false
		if is_instance_valid(shadow_node):
			shadow_node.position = shadow_rest_pos
			if not attacker.is_board_lift_active:
				shadow_node.modulate.a = 0.0
	if is_instance_valid(defender) and not defender.has_meta("dying"):
		defender.global_position = defender_rest_pos
		defender.scale = defender_base_scale
		defender.modulate = defender_rest_modulate


## Crisp white impact flash + directional knockback + rapid damped hit-shake on the defender.
static func run_defender_hit_reaction(
	defender: BaseCard,
	impact_dir: Vector2,
	override_config: AttackMotionConfig = null,
	override_base_scale: Vector2 = Vector2.ZERO
) -> void:
	if OS.has_feature("server") or not is_instance_valid(defender):
		return
	var config: AttackMotionConfig = load_attack_motion_config(override_config)
	var rest_pos: Vector2 = defender.card_is_in_slot.global_position if is_instance_valid(defender.card_is_in_slot) else defender.global_position
	var base_scale: Vector2 = override_base_scale if override_base_scale != Vector2.ZERO else defender.scale
	var is_horizontal: bool = absf(impact_dir.x) >= absf(impact_dir.y)
	var perp_dir: Vector2 = Vector2(-impact_dir.y, impact_dir.x)
	var kb: float = config.defender_knockback_distance
	var shake: float = config.defender_shake_amplitude
	var knockback_pos: Vector2 = rest_pos + impact_dir * kb
	var squash_scale: Vector2 = base_scale * (Vector2(0.92, 1.07) if is_horizontal else Vector2(1.07, 0.92))

	defender.modulate = config.defender_flash_color
	var hit_tween := defender.create_tween()
	hit_tween.tween_property(defender, "global_position", knockback_pos + perp_dir * shake, 0.045).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	hit_tween.parallel().tween_property(defender, "scale", squash_scale, 0.045).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	hit_tween.tween_property(defender, "global_position", rest_pos + impact_dir * (kb * 0.54) - perp_dir * (shake * 0.88), 0.04)
	hit_tween.tween_property(defender, "global_position", rest_pos + impact_dir * (kb * 0.27) + perp_dir * (shake * 0.66), 0.04)
	hit_tween.parallel().tween_property(defender, "modulate", Color.WHITE, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	hit_tween.tween_property(defender, "global_position", rest_pos - perp_dir * (shake * 0.33), 0.035)
	hit_tween.tween_property(defender, "global_position", rest_pos, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hit_tween.parallel().tween_property(defender, "scale", base_scale, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func should_play_katakirauwa_deathrattle_pop(card_db_key: String, already_popped_in_batch: bool) -> bool:
	if card_db_key == "Katakirauwa":
		return not already_popped_in_batch
	return true


func _kill_unit(card: BaseCard, death_style_idx: int = -1, play_deathrattle_pop: bool = true):
	if not is_instance_valid(card) or card.is_queued_for_deletion() or card.has_meta("death_vfx_started"):
		return
	card.set_meta("death_vfx_started", true)
	print("CombatUtil: Killing ", card.name)
	var death_world_pos: Vector2 = card.global_position
	var death_host_node: Node = card.get_parent() if is_instance_valid(card.get_parent()) else card_manager
	var should_play_deathrattle: bool = (
		play_deathrattle_pop
		and card.card_data != null
		and CardVFXController.has_deathrattle_trigger(card.card_data)
		and not card.synced_status_ids.has(GameConstants.StatusType.SILENCED)
	)

	# 1. Clear Slot Logic Immediately (prevents further interaction)
	if is_instance_valid(card.card_is_in_slot):
		card.card_is_in_slot.is_occupied = false
		card.card_is_in_slot.card_in_slot = null
		card.card_is_in_slot = null
	
	if card.has_node("Area2D/CollisionShape2D"):
		card.get_node("Area2D/CollisionShape2D").set_deferred("disabled", true)

	if card.has_meta("skip_death_vfx"):
		var sel_mgr_skip = card_manager.get_node("CardSelectionManager")
		if sel_mgr_skip.get_selected_card() == card:
			sel_mgr_skip.deselect_all_cards()
		card.queue_free()
		return
	
	_toggle_shader_inheritance(card, true)
	
	var sel_mgr = card_manager.get_node("CardSelectionManager")
	if sel_mgr.get_selected_card() == card:
		sel_mgr.deselect_all_cards()
	
	# 2. Play Finalized Death VFX (falls back to AnimationPlayer if shader unavailable)
	if CardVFXController.is_visual_runtime():
		await CardVFXController.play_death_vfx(card, death_style_idx)
	elif card.has_node("AnimationPlayer"):
		var anim = card.get_node("AnimationPlayer")
		if anim.has_animation("Actions/Death"):
			anim.play("Actions/Death")
			await anim.animation_finished
	if should_play_deathrattle and CardVFXController.is_visual_runtime() and is_instance_valid(death_host_node):
		if card.db_key == "Sabina":
			var deck_positions: Array = []
			if is_instance_valid(client_event_handler) and client_event_handler.has_method("get_deck_world_position"):
				var my_deck_pos: Vector2 = client_event_handler.get_deck_world_position(true)
				var enemy_deck_pos: Vector2 = client_event_handler.get_deck_world_position(false)
				if my_deck_pos != Vector2.ZERO:
					deck_positions.append(my_deck_pos)
				if enemy_deck_pos != Vector2.ZERO:
					deck_positions.append(enemy_deck_pos)
			CardVFXController.play_sabina_deathrattle_vfx_at(death_host_node, death_world_pos, deck_positions)
		else:
			CardVFXController.play_deathrattle_vfx_at(death_host_node, death_world_pos)
	if is_instance_valid(card):
		card.queue_free()

const FLIP_BORDER_ALLY_PATH := "res://Assets/Battle/VFX/EF_shapeF55_01_A.png"
const FLIP_BORDER_GOLD_PATH := "res://Assets/Battle/VFX/EF_shapeF55_02_A.png"


func spawn_flip_border_vfx(world_position: Vector2, use_gold_variant: bool, total_duration: float) -> void:
	if OS.has_feature("server") or not is_instance_valid(card_manager):
		return
	var texture_path: String = FLIP_BORDER_GOLD_PATH if use_gold_variant else FLIP_BORDER_ALLY_PATH
	if not ResourceLoader.exists(texture_path):
		return
	var flip_texture := load(texture_path) as Texture2D
	if flip_texture == null:
		return

	var additive_mat := CanvasItemMaterial.new()
	additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	var flip_sprite := Sprite2D.new()
	flip_sprite.name = "FlipBorderFlipbook"
	flip_sprite.texture = flip_texture
	flip_sprite.material = additive_mat
	flip_sprite.hframes = 4
	flip_sprite.vframes = 4
	flip_sprite.frame = 0
	flip_sprite.global_position = world_position
	flip_sprite.scale = Vector2(1.16, 1.40)
	flip_sprite.z_index = 25
	card_manager.add_child(flip_sprite)

	var frame_tween := flip_sprite.create_tween()
	frame_tween.tween_method(
		func(progress: float) -> void:
			if is_instance_valid(flip_sprite):
				flip_sprite.frame = clampi(int(progress * 15.99), 0, 15),
		0.0, 1.0, total_duration
	)
	frame_tween.tween_property(flip_sprite, "modulate:a", 0.0, 0.12)
	frame_tween.tween_callback(flip_sprite.queue_free)


func next_queued_event_is_effect_damage_step() -> bool:
	return not combat_queue.is_empty() and str((combat_queue[0] as Dictionary).get("type", "")) == "effect_damage_step"


func play_pending_flip_battlecry_vfx() -> void:
	var target_card: BaseCard = pending_flip_battlecry_card
	pending_flip_battlecry_card = null
	if not is_instance_valid(target_card) or target_card.is_queued_for_deletion() or target_card.has_meta("death_vfx_started"):
		return
	if target_card.card_data == null:
		return
	if CardVFXController.has_battlecry_trigger(target_card.card_data):
		CardVFXController.play_battlecry_for_card(target_card)
	elif target_card.card_data.rarity == GameConstants.Rarity.SSR:
		CardVFXController.play_ssr_entrance_vfx(target_card)


func _play_flip_animation(card_name: String, target_is_face_down: bool, reveal_data: Dictionary = {}, is_active_flip: bool = false):
	var card = _find_card(card_name)
	if not card: 
		print("CombatUtil: Flip failed. Card not found: ", card_name)
		return
	
	# Apply queued reveal payload right as this flip executes so stats/art never pop early.
	if not target_is_face_down and not reveal_data.is_empty() and reveal_data.has("db_key"):
		var preserved_face_down: bool = card.is_face_down
		card.sync_state_from_data(reveal_data)
		if preserved_face_down and not target_is_face_down:
			card.is_face_down = true
	
	print("CombatUtil: Playing 3D flip animation on ", card.name, " -> face_down=", target_is_face_down)
	if card.has_method("set_board_lift_visual"):
		card.set_board_lift_visual(false, true)
	if card.has_node("AnimationPlayer"):
		var anim := card.get_node("AnimationPlayer") as AnimationPlayer
		if anim.is_playing():
			anim.stop()

	var rest_pos: Vector2 = card.card_is_in_slot.global_position if is_instance_valid(card.card_is_in_slot) else card.global_position
	# Golden reveal border when flipping face-up; purple-pink set border when flipping face-down (e.g. Vodnik).
	spawn_flip_border_vfx(rest_pos, not target_is_face_down, 0.50)
	var lifted_pos: Vector2 = rest_pos + Vector2(0.0, -14.0)
	var base_scale := Vector2(0.50, 0.50)
	var pop_scale := Vector2(0.58, 0.58)
	card.z_index = 20

	# Phase 1: Lift & compress horizontally (first half of 3D flip)
	var flip_in := create_tween()
	flip_in.set_parallel(true)
	flip_in.tween_property(card, "global_position", lifted_pos, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	flip_in.tween_property(card, "scale", Vector2(0.03, pop_scale.y), 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	flip_in.tween_property(card, "skew", 0.22, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await flip_in.finished
	if not is_instance_valid(card):
		return

	# Midpoint: Swap face-down / face-up visuals + crisp reveal flash
	card.is_face_down = target_is_face_down
	card.skew = -0.22
	card.modulate = Color(1.45, 1.48, 1.62, 1.0)

	# Phase 2: Pop open face-up (or face-down)
	var flip_out := create_tween()
	flip_out.set_parallel(true)
	flip_out.tween_property(card, "scale", pop_scale, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flip_out.tween_property(card, "skew", 0.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	flip_out.tween_property(card, "modulate", Color.WHITE, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await flip_out.finished
	if not is_instance_valid(card):
		return

	# Phase 3: Settle cleanly back onto the tile
	var settle := create_tween()
	settle.set_parallel(true)
	settle.tween_property(card, "global_position", rest_pos, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	settle.tween_property(card, "scale", base_scale, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await settle.finished
	if is_instance_valid(card):
		card.z_index = 1
		card.skew = 0.0
		card.modulate = Color.WHITE
		if not target_is_face_down and card.card_data != null:
			if card.db_key == "Befana":
				pending_befana_caster = card
			elif card.db_key == "Mastema":
				pending_mastema_caster = card
			if is_active_flip and next_queued_event_is_effect_damage_step():
				# Defer Battlecry / On-Faceup VFX until after queued reactive on-flip-up effect steps finish.
				pending_flip_battlecry_card = card
			elif CardVFXController.has_battlecry_trigger(card.card_data):
				CardVFXController.play_battlecry_for_card(card)
			elif card.card_data.rarity == GameConstants.Rarity.SSR:
				CardVFXController.play_ssr_entrance_vfx(card)

	card_manager.board_state.precompute_all_movement_maps()
	if card_manager.has_node("CardSelectionManager"):
		card_manager.get_node("CardSelectionManager").refresh_selection_overlays()
	if is_instance_valid(client_event_handler) and client_event_handler.has_method("refresh_all_board_lift_visuals"):
		client_event_handler.refresh_all_board_lift_visuals()


func play_effect_damage_step(target_name: String, damage_amount: int, new_hp: int, is_dead: bool, shield_popped: bool) -> void:
	if not is_instance_valid(card_manager):
		return
	var target_card := _find_card(target_name)
	if not is_instance_valid(target_card):
		return
	if shield_popped:
		spawn_floating_damage_text(target_card, 0, "BLOCKED")
		await get_tree().create_timer(0.24).timeout
		return
	target_card.update_health_display(new_hp, is_dead)
	if damage_amount > 0:
		CardVFXController.play_ping_damage_vfx(target_card)
		spawn_floating_damage_text(target_card, damage_amount)
	await get_tree().create_timer(0.24).timeout
	if is_dead and is_instance_valid(target_card):
		await _kill_unit(target_card)
	if card_manager.board_state != null:
		card_manager.board_state.precompute_all_movement_maps()


func play_effect_damage_batch(batch: Array[Dictionary]) -> void:
	if not is_instance_valid(card_manager) or batch.is_empty():
		return
	var dead_units: Array[BaseCard] = []
	var saw_any_target: bool = false
	for step in batch:
		var target_name: String = str(step.get("target_name", ""))
		var damage_amount: int = int(step.get("damage_amount", 0))
		var new_hp: int = int(step.get("new_hp", 0))
		var is_dead: bool = bool(step.get("is_dead", false))
		var shield_popped: bool = bool(step.get("shield_popped", false))
		var target_card := _find_card(target_name)
		if not is_instance_valid(target_card):
			continue
		saw_any_target = true
		if shield_popped:
			spawn_floating_damage_text(target_card, 0, "BLOCKED")
			continue
		target_card.update_health_display(new_hp, is_dead)
		if damage_amount > 0:
			CardVFXController.play_ping_damage_vfx(target_card)
			spawn_floating_damage_text(target_card, damage_amount)
		if is_dead and not dead_units.has(target_card):
			dead_units.append(target_card)
	if not saw_any_target:
		return
	await get_tree().create_timer(0.24).timeout
	var valid_dead_units: Array[BaseCard] = []
	for dead_unit in dead_units:
		if is_instance_valid(dead_unit):
			valid_dead_units.append(dead_unit)
	if not valid_dead_units.is_empty():
		var last_dead_idx: int = valid_dead_units.size() - 1
		for batch_idx in range(last_dead_idx):
			_kill_unit(valid_dead_units[batch_idx])
		await _kill_unit(valid_dead_units[last_dead_idx])
	if card_manager.board_state != null:
		card_manager.board_state.precompute_all_movement_maps()


func apply_board_units_sync(units_snapshot: Array) -> void:
	if not is_instance_valid(card_manager):
		return
	var live_snapshot_by_name: Dictionary = {}
	for unit_entry in units_snapshot:
		if unit_entry is Dictionary and unit_entry.has("name"):
			live_snapshot_by_name[str(unit_entry["name"])] = unit_entry

	var units_to_remove: Array[Dictionary] = []
	var deferred_unit_updates: Array[Dictionary] = []
	var had_damage_removal: bool = false
	for child_node in card_manager.get_children():
		if not (child_node is BaseCard):
			continue
		var board_unit := child_node as BaseCard
		if board_unit.is_queued_for_deletion() or not is_instance_valid(board_unit.card_is_in_slot):
			continue
		if live_snapshot_by_name.has(board_unit.name):
			var snapshot_data: Dictionary = live_snapshot_by_name[board_unit.name]
			var previous_hp: int = board_unit.current_health
			# Defer artifact/stat updates on surviving units if other units are being dissolved
			# so Deathrattle rewards (e.g. random Artifact) appear after the destroyed unit begins dissolving.
			if int(snapshot_data.get("current_health", previous_hp)) <= 0:
				board_unit.sync_state_from_data(snapshot_data)
				var lethal_damage: int = maxi(0, previous_hp - board_unit.current_health)
				if lethal_damage > 0:
					spawn_floating_damage_text(board_unit, lethal_damage)
					had_damage_removal = true
				units_to_remove.append({"unit": board_unit, "death_style_idx": -1})
			else:
				deferred_unit_updates.append({"unit": board_unit, "data": snapshot_data, "previous_hp": previous_hp})
		else:
			# Unit disappeared from snapshot due to non-damage effect removal.
			# Dissolve via normal Supernova unless a signature Battlecry execute (Befana / Mastema) applies.
			board_unit.update_health_display(0, true)
			var removal_data: Dictionary = {"unit": board_unit, "death_style_idx": -1}
			if is_instance_valid(pending_befana_caster) and board_unit != pending_befana_caster:
				removal_data["befana_knife_origin"] = pending_befana_caster.global_position
			elif is_instance_valid(pending_mastema_caster) and board_unit != pending_mastema_caster:
				removal_data["mastema_rose"] = true
				removal_data["death_style_idx"] = 2
			units_to_remove.append(removal_data)

	if had_damage_removal:
		# Show 0 HP / lethal damage for a brief beat before dissolving damage-killed units.
		await get_tree().create_timer(0.35).timeout

	var katakirauwa_batch: Array[Dictionary] = []
	var regular_removals: Array[Dictionary] = []
	for removal_entry in units_to_remove:
		var candidate_unit: BaseCard = removal_entry["unit"]
		if is_instance_valid(candidate_unit) and candidate_unit.db_key == "Katakirauwa" and not removal_entry.has("befana_knife_origin") and not bool(removal_entry.get("mastema_rose", false)):
			katakirauwa_batch.append(removal_entry)
		else:
			regular_removals.append(removal_entry)

	if not katakirauwa_batch.is_empty():
		var katakirauwa_popped: bool = false
		var lead_entry: Dictionary = katakirauwa_batch[0]
		for batch_idx in range(1, katakirauwa_batch.size()):
			var extra_unit: BaseCard = katakirauwa_batch[batch_idx]["unit"]
			var extra_style: int = int(katakirauwa_batch[batch_idx]["death_style_idx"])
			if is_instance_valid(extra_unit):
				_kill_unit(extra_unit, extra_style, false)
		var lead_unit: BaseCard = lead_entry["unit"]
		var lead_style: int = int(lead_entry["death_style_idx"])
		if is_instance_valid(lead_unit):
			var allow_pop: bool = should_play_katakirauwa_deathrattle_pop(lead_unit.db_key, katakirauwa_popped)
			katakirauwa_popped = katakirauwa_popped or allow_pop
			await _kill_unit(lead_unit, lead_style, allow_pop)

	var parallel_dissolve_batch: Array[Dictionary] = []
	for removal_entry in regular_removals:
		var dead_unit: BaseCard = removal_entry["unit"]
		var style_idx: int = int(removal_entry["death_style_idx"])
		if not is_instance_valid(dead_unit):
			continue
		if removal_entry.has("befana_knife_origin"):
			await CardVFXController.play_befana_knife_slash_vfx(dead_unit, removal_entry["befana_knife_origin"])
			if is_instance_valid(dead_unit):
				await _kill_unit(dead_unit, style_idx)
		elif bool(removal_entry.get("mastema_rose", false)):
			await CardVFXController.play_mastema_golden_rose_vfx(dead_unit)
			if is_instance_valid(dead_unit):
				await _kill_unit(dead_unit, style_idx)
		else:
			parallel_dissolve_batch.append(removal_entry)

	if not parallel_dissolve_batch.is_empty():
		var last_removal_idx: int = parallel_dissolve_batch.size() - 1
		for batch_idx in range(last_removal_idx):
			var parallel_dead_unit: BaseCard = parallel_dissolve_batch[batch_idx]["unit"]
			var parallel_style_idx: int = int(parallel_dissolve_batch[batch_idx]["death_style_idx"])
			if is_instance_valid(parallel_dead_unit):
				_kill_unit(parallel_dead_unit, parallel_style_idx)
		var final_dead_unit: BaseCard = parallel_dissolve_batch[last_removal_idx]["unit"]
		var final_style_idx: int = int(parallel_dissolve_batch[last_removal_idx]["death_style_idx"])
		if is_instance_valid(final_dead_unit):
			await _kill_unit(final_dead_unit, final_style_idx)

	pending_befana_caster = null
	pending_mastema_caster = null

	var pending_slot_moves: Array[Dictionary] = []
	for pending in deferred_unit_updates:
		var surviving_unit: BaseCard = pending["unit"]
		if not is_instance_valid(surviving_unit):
			continue
		var snapshot_data: Dictionary = pending["data"]
		var previous_hp: int = int(pending["previous_hp"])
		surviving_unit.sync_state_from_data(snapshot_data)
		if snapshot_data.has("slot_name") and is_instance_valid(card_manager.game_board_reference):
			var desired_slot_name := StringName(str(snapshot_data["slot_name"]))
			if surviving_unit.card_is_in_slot.data != null and surviving_unit.card_is_in_slot.data.slot_name != desired_slot_name:
				var dest_slot: Node2D = card_manager.game_board_reference.get_slot_by_name(desired_slot_name)
				if is_instance_valid(dest_slot):
					pending_slot_moves.append({
						"unit": surviving_unit,
						"old_slot": surviving_unit.card_is_in_slot,
						"dest_slot": dest_slot,
					})
		var taken_damage: int = maxi(0, previous_hp - surviving_unit.current_health)
		if taken_damage > 0:
			spawn_floating_damage_text(surviving_unit, taken_damage)

	# Two-phase slot reconciliation: clear old slots only if they still point to the moving unit,
	# so a newly summoned token occupying Satan's previous slot (e.g. Demon) is never wiped out.
	for move_entry in pending_slot_moves:
		var moving_unit: BaseCard = move_entry["unit"]
		var old_slot: Node2D = move_entry["old_slot"]
		if is_instance_valid(old_slot) and old_slot.card_in_slot == moving_unit:
			old_slot.is_occupied = false
			old_slot.card_in_slot = null
	for move_entry in pending_slot_moves:
		var moving_unit: BaseCard = move_entry["unit"]
		var dest_slot: Node2D = move_entry["dest_slot"]
		if not is_instance_valid(moving_unit) or not is_instance_valid(dest_slot):
			continue
		dest_slot.is_occupied = true
		dest_slot.card_in_slot = moving_unit
		moving_unit.card_is_in_slot = dest_slot
		var slide_tween := moving_unit.create_tween()
		slide_tween.tween_property(moving_unit, "global_position", dest_slot.global_position, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if card_manager.board_state != null:
		card_manager.board_state.precompute_all_movement_maps()
	if card_manager.has_node("CardSelectionManager"):
		card_manager.get_node("CardSelectionManager").refresh_selection_overlays()
	if is_instance_valid(client_event_handler):
		if client_event_handler.has_method("refresh_all_board_lift_visuals"):
			client_event_handler.refresh_all_board_lift_visuals()
		if client_event_handler.has_method("refresh_emperor_skill_button"):
			client_event_handler.refresh_emperor_skill_button()

func spawn_floating_damage_text(target_card: BaseCard, damage_amount: int, custom_text: String = "") -> void:
	if not is_instance_valid(target_card) or (damage_amount <= 0 and custom_text.is_empty()) or not is_instance_valid(card_manager):
		return
	var popup_label := Label.new()
	popup_label.text = custom_text if not custom_text.is_empty() else ("-%d" % damage_amount)
	popup_label.z_index = 90
	popup_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup_label.add_theme_font_size_override("font_size", 38)
	popup_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25, 1.0))
	popup_label.add_theme_color_override("font_outline_color", Color(0.08, 0.0, 0.0, 1.0))
	popup_label.add_theme_constant_override("outline_size", 6)
	popup_label.size = Vector2(96.0, 48.0)
	popup_label.pivot_offset = popup_label.size * 0.5
	popup_label.global_position = target_card.global_position + Vector2(-48.0, -34.0)
	popup_label.scale = Vector2(1.35, 1.35)
	card_manager.add_child(popup_label)

	var popup_tween := popup_label.create_tween()
	popup_tween.set_parallel(true)
	popup_tween.tween_property(popup_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	popup_tween.tween_property(popup_label, "global_position:y", popup_label.global_position.y - 36.0, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	popup_tween.tween_property(popup_label, "modulate:a", 0.0, 0.30).set_delay(0.32).set_trans(Tween.TRANS_SINE)
	popup_tween.chain().tween_callback(popup_label.queue_free)


func _toggle_shader_inheritance(node: Node, enable: bool) -> void:
	# Recursively enable use_parent_material on every CanvasItem child (including Stats/Panel,
	# Attack, Health, Cost, Type) so the entire card dissolves together with no leftover panel.
	for child in node.get_children():
		if child is CanvasItem:
			(child as CanvasItem).use_parent_material = enable
		_toggle_shader_inheritance(child, enable)

# In CombatUtil.gd

# Add references for the hands
var player_hand: Node2D
var enemy_hand: Node2D

# Helper to find any card, anywhere
func _find_card(card_name: String) -> BaseCard:
	if not is_instance_valid(card_manager): 
		printerr("CombatUtil CRITICAL ERROR: card_manager reference is NULL!")
		return null
	# 1. Search board (most common)
	for child in card_manager.get_children():
		if child.name == card_name:
			return child as BaseCard
	print("CombatUtil: FAILED TO FIND CARD: ", card_name)
	print("  Available children in CardManager:")
	for child in card_manager.get_children():
		print("    - ", child.name)
	return null
