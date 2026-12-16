extends SceneTree

## Headless unit tests for Phase 1 Resource-Based Effect System.
## Run: godot --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_effect_system.gd

class MockCard extends BaseCard:
	func _init(p_id: String = "TestCard", p_is_p1: bool = true, p_atk: int = 2, p_hp: int = 4, p_type: GameConstants.CardType = GameConstants.CardType.HERO) -> void:
		var sm := Node.new()
		sm.name = "CardStateMachine"
		add_child(sm)
		db_key = p_id
		card_name = p_id
		name = ("P_%d_%s" % [1 if p_is_p1 else 2, p_id])
		is_player_card = p_is_p1
		base_attack = p_atk
		base_health = p_hp
		current_attack = p_atk
		current_health = p_hp
		card_type_enum = p_type
		is_emperor_card = (p_type == GameConstants.CardType.EMPEROR)

	func _update_visuals_from_data() -> void:
		pass

	func _update_health_visual(_force_red: bool = false) -> void:
		pass

	func _update_attack_visual() -> void:
		pass

	func _update_visual_state() -> void:
		pass


class MockSlot extends Node2D:
	var data: CardSlotData
	var is_occupied: bool:
		get: return data.is_occupied
		set(v): data.is_occupied = v
	var card_in_slot: BaseCard:
		get: return data.card_in_slot
		set(v): data.card_in_slot = v
	var snare_in_slot: BaseCard:
		get: return data.snare_in_slot
		set(v): data.snare_in_slot = v

	func _init(slot_name: StringName, pos: Vector2i) -> void:
		data = CardSlotData.new(slot_name, pos)
		name = slot_name


class MockBoard extends RefCounted:
	var board_slots: Array = []

	func _init(cols: int = 4, rows: int = 4) -> void:
		for x in range(cols):
			var col_arr: Array = []
			for y in range(rows):
				var sname := StringName("%s%d" % [char(65 + y), x + 1])
				col_arr.append(MockSlot.new(sname, Vector2i(x, y)))
			board_slots.append(col_arr)

	func place(unit: BaseCard, x: int, y: int) -> MockSlot:
		var slot: MockSlot = board_slots[x][y]
		slot.is_occupied = true
		slot.card_in_slot = unit
		unit.card_is_in_slot = slot
		return slot

	func cleanup() -> void:
		for col in board_slots:
			for slot in col:
				if is_instance_valid(slot):
					slot.free()


var _failures: Array[String] = []
var _tests_run: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	_run_test("card_data_deep_clone_and_artifact_defaults", _test_card_data_deep_clone_and_artifact_defaults)
	_run_test("dynamic_board_selector_non_4x4", _test_dynamic_board_selector_non_4x4)
	_run_test("whiff_safe_ganesa_battlecry", _test_whiff_safe_ganesa_battlecry)
	_run_test("veda_emperor_artifact_shield_and_flip_down", _test_veda_emperor_artifact_shield_and_flip_down)
	_run_test("lp_status_queue_and_fog_raven_immunity", _test_lp_status_queue_and_fog_raven_immunity)
	_run_test("conditional_and_dynamic_values_soul_smasher_calamity_dasa", _test_conditional_and_dynamic_values_soul_smasher_calamity_dasa)
	_run_test("damage_pipeline_sacred_shield_preta_indrajit", _test_damage_pipeline_sacred_shield_preta_indrajit)
	_run_test("fifo_effect_queue_mammon_deathrattle", _test_fifo_effect_queue_mammon_deathrattle)

	print("=== Effect System Tests: %d run, %d failed ===" % [_tests_run, _failures.size()])
	for f in _failures:
		printerr("FAIL: ", f)
	quit(1 if not _failures.is_empty() else 0)


func _run_test(test_name: String, fn: Callable) -> void:
	var before := _failures.size()
	fn.call()
	if _failures.size() == before:
		print("  [PASS] ", test_name)
	else:
		print("  [FAIL] ", test_name)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _cleanup_units(units: Array) -> void:
	for u in units:
		if is_instance_valid(u):
			u.free()


func _test_card_data_deep_clone_and_artifact_defaults() -> void:
	_tests_run += 1
	var katar := ArtifactData.new()
	katar.artifact_name = "Katar"
	katar.bonus_attack = 1
	katar.bonus_health = 3

	_assert(katar.get_effective_duration() == 3, "ArtifactData should default to 3 turns")

	var cd := CardData.new()
	cd.id = "HeroTest"
	cd.attack = 2
	cd.health = 5
	cd.artifact_data = katar

	var cloned := cd.clone_for_match()
	cloned.artifact_data.bonus_attack = 99
	_assert(katar.bonus_attack == 1, "clone_for_match must deep-copy subresources without mutating template")
	_assert(cd.validate_schema().is_empty(), "Valid CardData should have 0 schema errors")


func _test_dynamic_board_selector_non_4x4() -> void:
	_tests_run += 1
	# 6x4 board proves TargetSelector never hardcodes 0..3 bounds
	var board := MockBoard.new(6, 4)
	var em := EffectManager.new()
	em.game_board = board

	var src := MockCard.new("Source", true, 2, 4)
	var far_enemy := MockCard.new("FarEnemy", false, 2, 4)
	var near_enemy := MockCard.new("NearEnemy", false, 2, 4)
	board.place(src, 5, 3) # Outside 0..3!
	board.place(far_enemy, 0, 0)
	board.place(near_enemy, 4, 3)

	var sel := BoardTargetSelector.new()
	sel.team = GameConstants.TargetTeam.ENEMY
	sel.selection_mode = GameConstants.TargetSelection.ADJACENT

	var ctx := EffectContext.new()
	ctx.game_board = board
	ctx.source_card = src
	ctx.owner_player_id = 1
	ctx.status_system = em.status_system

	var targets := sel.resolve_targets(ctx)
	_assert(targets.size() == 1 and targets[0] == near_enemy, "Dynamic board query should find neighbor at (4,3) from (5,3) on 6x4 grid")

	board.cleanup()
	_cleanup_units([src, far_enemy, near_enemy])


func _test_whiff_safe_ganesa_battlecry() -> void:
	_tests_run += 1
	var board := MockBoard.new(4, 4)
	var em := EffectManager.new()
	em.game_board = board

	var ganesa_data := CardData.new()
	ganesa_data.id = "Ganesa"
	ganesa_data.attack = 1
	ganesa_data.health = 3

	var sel := BoardTargetSelector.new()
	sel.team = GameConstants.TargetTeam.ALLY
	sel.target_type = GameConstants.TargetType.HERO
	sel.state_filter = GameConstants.TargetState.FACE_UP
	sel.selection_mode = GameConstants.TargetSelection.SELECTED
	sel.exclude_self = true

	var dmg := DamageAction.new()
	var fv := FixedValue.new()
	fv.amount = 1
	dmg.amount = fv

	var eff := CardEffect.new()
	eff.trigger = GameConstants.EffectTrigger.ON_ENTER
	eff.target_selector = sel
	eff.actions.append(dmg)
	ganesa_data.effects.append(eff)

	var ganesa := MockCard.new("Ganesa", true)
	ganesa.initialize_from_card_data(ganesa_data)
	board.place(ganesa, 1, 1)
	em.register_unit(ganesa)

	var ctx := EffectContext.new()
	ctx.game_board = board
	ctx.source_card = ganesa
	ctx.owner_player_id = 1
	ctx.status_system = em.status_system

	_assert(not em.needs_target_selection(ganesa.card_data, GameConstants.EffectTrigger.ON_ENTER, ctx), "Ganesa should skip targeting when no other allied hero exists")

	var ally := MockCard.new("AllyHero", true, 2, 3)
	board.place(ally, 1, 2)
	em.register_unit(ally)
	_assert(em.needs_target_selection(ganesa.card_data, GameConstants.EffectTrigger.ON_ENTER, ctx), "Ganesa should require target when allied hero is on board")

	em.trigger_card_effects(ganesa, GameConstants.EffectTrigger.ON_ENTER, ally)
	_assert(ally.current_health == 2, "Ganesa battlecry should deal 1 damage to selected allied hero")

	board.cleanup()
	_cleanup_units([ganesa, ally])


func _test_veda_emperor_artifact_shield_and_flip_down() -> void:
	_tests_run += 1
	var board := MockBoard.new(4, 4)
	var em := EffectManager.new()
	em.game_board = board

	var emp := MockCard.new("VedaEmperor", true, 0, 20, GameConstants.CardType.EMPEROR)
	var shield_art := ArtifactData.new()
	shield_art.artifact_name = "Jade Sphere"
	shield_art.bonus_attack = 1
	shield_art.bonus_health = 3
	shield_art.allowed_target_type = GameConstants.TargetType.EMPEROR

	board.place(emp, 0, 0)
	em.register_unit(emp)
	_assert(em.equip_artifact(emp, shield_art), "Emperor should equip Emperor-only artifact")
	_assert(emp.current_attack == 1, "Equipped artifact should add bonus attack")

	var evt := em.damage_system.apply_effect_damage(null, emp, 5)
	_assert(evt.absorbed_by_artifact == 3 and evt.hp_damage_dealt == 2, "Artifact shield should absorb 3 dmg before unit HP takes 2")
	_assert(emp.current_health == 18, "Emperor HP should be 18 after 5 dmg with 3 artifact shield")

	# Flip down removes equipped artifact and resets stats to base
	em.on_flip_down(emp)
	_assert(emp.equipped_artifact == null, "Flipping face-down should clear equipped_artifact")
	_assert(emp.current_attack == 0 and emp.current_health == 20, "Flipping face-down should reset current stats to base")

	board.cleanup()
	_cleanup_units([emp])


func _test_lp_status_queue_and_fog_raven_immunity() -> void:
	_tests_run += 1
	var board := MockBoard.new(4, 4)
	var em := EffectManager.new()
	em.game_board = board

	em.status_system.set_lp_queue(1, [
		GameConstants.StatusType.BLINDNESS,
		GameConstants.StatusType.GROUNDED,
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.SLEEPING,
	])

	var emp := MockCard.new("LPEmperor", true, 0, 20, GameConstants.CardType.EMPEROR)
	var target := MockCard.new("TargetHero", false, 3, 5)
	var fog_raven := MockCard.new("FogRaven", false, 2, 1)
	board.place(emp, 0, 0)
	board.place(target, 2, 2)
	board.place(fog_raven, 2, 3)
	em.status_system.apply_status(fog_raven, GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE)

	var apply_act := ApplyStatusAction.new()
	apply_act.use_lp_queue = true
	apply_act.advance_lp_queue = true

	var ctx := EffectContext.new()
	ctx.game_board = board
	ctx.source_card = emp
	ctx.owner_player_id = 1
	ctx.status_system = em.status_system

	# 1st status: BLINDNESS
	apply_act.execute(ctx, [target])
	_assert(em.status_system.has_status(target, GameConstants.StatusType.BLINDNESS), "1st queued status should be BLINDNESS")
	_assert(em.status_system.can_unit_move(target) and not em.status_system.can_unit_attack(target), "BLINDNESS allows move, blocks attack")

	# Fog Raven immunity
	apply_act.execute(ctx, [fog_raven])
	_assert(not em.status_system.has_negative_status(fog_raven), "Fog Raven should resist negative statuses")
	_assert(em.status_system.peek_lp_queue(1) == GameConstants.StatusType.GROUNDED, "Queue should stay on GROUNDED when Fog Raven resists")

	# 2nd status: GROUNDED (clear BLINDNESS first so we test GROUNDED in isolation), 3rd: PARALYZED, 4th: SLEEPING
	em.status_system.remove_status(target, GameConstants.StatusType.BLINDNESS)
	apply_act.execute(ctx, [target])
	_assert(not em.status_system.can_unit_move(target) and em.status_system.can_unit_attack(target), "GROUNDED blocks move, allows attack")
	apply_act.execute(ctx, [target])
	_assert(em.status_system.has_status(target, GameConstants.StatusType.PARALYZED), "3rd queued status should be PARALYZED")
	apply_act.execute(ctx, [target])
	_assert(em.status_system.has_status(target, GameConstants.StatusType.SLEEPING), "4th queued status should be SLEEPING")

	# Hit wakes SLEEPING
	var dmg_evt := em.damage_system.apply_effect_damage(emp, target, 1, ctx)
	_assert(dmg_evt.woke_from_sleep and not em.status_system.has_status(target, GameConstants.StatusType.SLEEPING), "Damage should wake SLEEPING unit")

	board.cleanup()
	_cleanup_units([emp, target, fog_raven])


func _test_conditional_and_dynamic_values_soul_smasher_calamity_dasa() -> void:
	_tests_run += 1
	var board := MockBoard.new(4, 4)
	var em := EffectManager.new()
	em.game_board = board

	var p1_emp := MockCard.new("Emp1", true, 0, 20, GameConstants.CardType.EMPEROR)
	p1_emp.current_health = 14 # 6 missing HP
	var enemy := MockCard.new("Enemy1", false, 2, 10)
	var enemy2 := MockCard.new("Enemy2", false, 2, 5)
	board.place(p1_emp, 0, 0)
	board.place(enemy, 3, 3)
	board.place(enemy2, 3, 2)
	em.register_unit(p1_emp)
	em.register_unit(enemy)
	em.register_unit(enemy2)

	# Soul Smasher: 2 normally, 4 if negative status
	var cond := ConditionHasStatus.new()
	cond.any_negative_status = true
	var val_2 := FixedValue.new(); val_2.amount = 2
	var val_4 := FixedValue.new(); val_4.amount = 4
	var cv := ConditionalValue.new()
	cv.condition = cond
	cv.if_true = val_4
	cv.if_false = val_2

	var spell := CardData.new()
	spell.id = "Soul Smasher"
	spell.card_type = GameConstants.CardType.SPELL
	var sel := BoardTargetSelector.new()
	sel.team = GameConstants.TargetTeam.ENEMY
	sel.target_type = GameConstants.TargetType.HERO
	sel.selection_mode = GameConstants.TargetSelection.SELECTED
	var act := DamageAction.new()
	act.amount = cv
	var eff := CardEffect.new()
	eff.trigger = GameConstants.EffectTrigger.ON_ACTIVATE
	eff.target_selector = sel
	eff.actions.append(act)
	spell.effects.append(eff)

	em.trigger_spell_activation(spell, 1, enemy)
	_assert(enemy.current_health == 8, "Soul Smasher without status should deal 2 damage")

	em.status_system.apply_status(enemy, GameConstants.StatusType.BLINDNESS)
	em.trigger_spell_activation(spell, 1, enemy)
	_assert(enemy.current_health == 4, "Soul Smasher with negative status should deal 4 damage")

	# Calamity: Emperor missing HP (= 6)
	var cal_val := DynamicValue.new()
	cal_val.value_source = GameConstants.ValueSource.MISSING_HP
	cal_val.use_allied_emperor = true
	var ctx := EffectContext.new()
	ctx.game_board = board
	ctx.owner_player_id = 1
	_assert(cal_val.get_value(ctx, enemy2) == 6, "Calamity DynamicValue should equal Emperor missing HP (6)")

	# Dasa AoE: 1 dmg to all other face-up heroes
	var dasa := MockCard.new("Dasa", true, 2, 2)
	board.place(dasa, 1, 1)
	em.register_unit(dasa)
	var dasa_data := CardData.new()
	dasa_data.id = "Dasa"
	dasa_data.attack = 2
	dasa_data.health = 2
	var ao_sel := BoardTargetSelector.new()
	ao_sel.team = GameConstants.TargetTeam.ANY
	ao_sel.target_type = GameConstants.TargetType.HERO
	ao_sel.state_filter = GameConstants.TargetState.FACE_UP
	ao_sel.selection_mode = GameConstants.TargetSelection.ALL
	ao_sel.exclude_self = true
	var ao_dmg := DamageAction.new()
	var fv1 := FixedValue.new(); fv1.amount = 1
	ao_dmg.amount = fv1
	var ao_eff := CardEffect.new()
	ao_eff.trigger = GameConstants.EffectTrigger.ON_ENTER
	ao_eff.target_selector = ao_sel
	ao_eff.actions.append(ao_dmg)
	dasa_data.effects.append(ao_eff)
	dasa.initialize_from_card_data(dasa_data)
	em.trigger_card_effects(dasa, GameConstants.EffectTrigger.ON_ENTER)
	_assert(enemy.current_health == 3 and enemy2.current_health == 4 and dasa.current_health == 2, "Dasa should hit all other face-up heroes for 1, excluding self")

	board.cleanup()
	_cleanup_units([p1_emp, enemy, enemy2, dasa])


func _test_damage_pipeline_sacred_shield_preta_indrajit() -> void:
	_tests_run += 1
	var em := EffectManager.new()
	var emp := MockCard.new("Emp", true, 0, 5, GameConstants.CardType.EMPEROR)
	var preta := MockCard.new("Preta", true, 2, 4)

	# SacredShield blocks 1 hit
	em.status_system.apply_status(preta, GameConstants.StatusType.SACRED_SHIELD)
	var e1 := em.damage_system.apply_combat_damage(null, preta, 3)
	_assert(e1.prevented and e1.prevent_reason == "SACRED_SHIELD" and preta.current_health == 4, "SacredShield should block 1st hit")

	# Redirection: Preta takes damage for Emperor without excess spilling to Emperor
	em.damage_system.add_redirection(preta, emp, true)
	var e2 := em.damage_system.apply_combat_damage(null, emp, 10)
	_assert(e2.redirected_to == preta and preta.current_health == 0 and emp.current_health == 5, "Preta redirection should absorb lethal excess without damaging Emperor")

	# Indrajit min HP clamp keeps Emperor >= 1
	em.damage_system.set_min_hp_clamp(emp, 1)
	em.damage_system.apply_combat_damage(null, emp, 99)
	_assert(emp.current_health == 1, "Indrajit clamp should keep Emperor at >= 1 HP")

	_cleanup_units([emp, preta])


func _test_fifo_effect_queue_mammon_deathrattle() -> void:
	_tests_run += 1
	var board := MockBoard.new(4, 4)
	var em := EffectManager.new()
	em.game_board = board

	var killer := MockCard.new("Killer", true, 5, 5)
	var mammon := MockCard.new("Mammon", false, 3, 2)
	var survivor := MockCard.new("Survivor", true, 2, 4)
	board.place(killer, 0, 0)
	board.place(mammon, 0, 1)
	board.place(survivor, 1, 1)
	em.register_unit(killer)
	em.register_unit(mammon)
	em.register_unit(survivor)

	# Mammon Deathrattle: apply BLINDNESS to all face-up heroes
	var mammon_data := CardData.new()
	mammon_data.id = "Mammon"
	var dr_sel := BoardTargetSelector.new()
	dr_sel.team = GameConstants.TargetTeam.ANY
	dr_sel.target_type = GameConstants.TargetType.HERO
	dr_sel.state_filter = GameConstants.TargetState.FACE_UP
	dr_sel.selection_mode = GameConstants.TargetSelection.ALL
	var dr_act := ApplyStatusAction.new()
	dr_act.status_type = GameConstants.StatusType.BLINDNESS
	var dr_eff := CardEffect.new()
	dr_eff.trigger = GameConstants.EffectTrigger.ON_DEATH
	dr_eff.target_selector = dr_sel
	dr_eff.actions.append(dr_act)
	mammon_data.effects.append(dr_eff)
	mammon.initialize_from_card_data(mammon_data)

	# Killer Battlecry deals 2 dmg to selected target (killing Mammon -> enqueues ON_DEATH in FIFO queue)
	var killer_data := CardData.new()
	killer_data.id = "Killer"
	var k_sel := BoardTargetSelector.new()
	k_sel.selection_mode = GameConstants.TargetSelection.SELECTED
	var k_act := DamageAction.new()
	var fv2 := FixedValue.new(); fv2.amount = 2
	k_act.amount = fv2
	var k_eff := CardEffect.new()
	k_eff.trigger = GameConstants.EffectTrigger.ON_ENTER
	k_eff.target_selector = k_sel
	k_eff.actions.append(k_act)
	killer_data.effects.append(k_eff)
	killer.initialize_from_card_data(killer_data)

	em.trigger_card_effects(killer, GameConstants.EffectTrigger.ON_ENTER, mammon)
	_assert(mammon.current_health == 0, "Killer should reduce Mammon to 0 HP")
	_assert(em.status_system.has_status(survivor, GameConstants.StatusType.BLINDNESS), "Mammon ON_DEATH should resolve in FIFO queue and blind Survivor")
	_assert(em.status_system.has_status(killer, GameConstants.StatusType.BLINDNESS), "Mammon ON_DEATH should also blind Killer")

	board.cleanup()
	_cleanup_units([killer, mammon, survivor])
