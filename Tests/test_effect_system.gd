extends SceneTree

## Headless unit tests for Phase 1 Resource-Based Effect System.
## Run: godot --headless --path "C:\Users\Jacky\Desktop\projectCA - Client" --script res://Shared/Tests/test_effect_system.gd

class MockCard extends BaseCard:
	func _init(
		card_id: String = "TestCard",
		belongs_to_player_one: bool = true,
		initial_attack: int = 2,
		initial_health: int = 4,
		initial_type: GameConstants.CardType = GameConstants.CardType.HERO
	) -> void:
		var state_machine_node := Node.new()
		state_machine_node.name = "CardStateMachine"
		add_child(state_machine_node)
		db_key = card_id
		card_name = card_id
		name = ("P_%d_%s" % [1 if belongs_to_player_one else 2, card_id])
		is_player_card = belongs_to_player_one
		base_attack = initial_attack
		base_health = initial_health
		current_attack = initial_attack
		current_health = initial_health
		card_type_enum = initial_type
		is_emperor_card = (initial_type == GameConstants.CardType.EMPEROR)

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
		set(value): data.is_occupied = value
	var card_in_slot: BaseCard:
		get: return data.card_in_slot
		set(value): data.card_in_slot = value
	var snare_in_slot: BaseCard:
		get: return data.snare_in_slot
		set(value): data.snare_in_slot = value

	func _init(slot_name: StringName, grid_position: Vector2i) -> void:
		data = CardSlotData.new(slot_name, grid_position)
		name = slot_name


class MockBoard extends RefCounted:
	var board_slots: Array = []

	func _init(column_count: int = 4, row_count: int = 4) -> void:
		for col_index in range(column_count):
			var column_slots: Array = []
			for row_index in range(row_count):
				var slot_name := StringName("%s%d" % [char(65 + row_index), col_index + 1])
				column_slots.append(MockSlot.new(slot_name, Vector2i(col_index, row_index)))
			board_slots.append(column_slots)

	func place(unit: BaseCard, col_index: int, row_index: int) -> MockSlot:
		var target_slot: MockSlot = board_slots[col_index][row_index]
		target_slot.is_occupied = true
		target_slot.card_in_slot = unit
		unit.card_is_in_slot = target_slot
		return target_slot

	func cleanup() -> void:
		for column_slots in board_slots:
			for board_slot in column_slots:
				if is_instance_valid(board_slot):
					board_slot.free()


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
	for failure_message in _failures:
		printerr("FAIL: ", failure_message)
	quit(1 if not _failures.is_empty() else 0)


func _run_test(test_name: String, test_callable: Callable) -> void:
	var failures_before := _failures.size()
	test_callable.call()
	if _failures.size() == failures_before:
		print("  [PASS] ", test_name)
	else:
		print("  [FAIL] ", test_name)


func _assert(condition: bool, failure_message: String) -> void:
	if not condition:
		_failures.append(failure_message)


func _cleanup_units(units: Array) -> void:
	for unit in units:
		if is_instance_valid(unit):
			unit.free()


func _test_card_data_deep_clone_and_artifact_defaults() -> void:
	_tests_run += 1
	var katar_artifact := ArtifactData.new()
	katar_artifact.artifact_name = "Katar"
	katar_artifact.bonus_attack = 1
	katar_artifact.bonus_health = 3

	_assert(katar_artifact.get_effective_duration() == 3, "ArtifactData should default to 3 turns")

	var template_card_data := CardData.new()
	template_card_data.id = "HeroTest"
	template_card_data.attack = 2
	template_card_data.health = 5
	template_card_data.artifact_data = katar_artifact

	var cloned_card_data := template_card_data.clone_for_match()
	cloned_card_data.artifact_data.bonus_attack = 99
	_assert(katar_artifact.bonus_attack == 1, "clone_for_match must deep-copy subresources without mutating template")
	_assert(template_card_data.validate_schema().is_empty(), "Valid CardData should have 0 schema errors")


func _test_dynamic_board_selector_non_4x4() -> void:
	_tests_run += 1
	# 6x4 board proves TargetSelector never hardcodes 0..3 bounds
	var test_board := MockBoard.new(6, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var source_unit := MockCard.new("Source", true, 2, 4)
	var far_enemy := MockCard.new("FarEnemy", false, 2, 4)
	var adjacent_enemy := MockCard.new("NearEnemy", false, 2, 4)
	test_board.place(source_unit, 5, 3) # Outside 0..3!
	test_board.place(far_enemy, 0, 0)
	test_board.place(adjacent_enemy, 4, 3)

	var adjacent_selector := BoardTargetSelector.new()
	adjacent_selector.team = GameConstants.TargetTeam.ENEMY
	adjacent_selector.selection_mode = GameConstants.TargetSelection.ADJACENT

	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.source_card = source_unit
	effect_context.owner_player_id = 1
	effect_context.status_system = effect_manager.status_system

	var resolved_targets := adjacent_selector.resolve_targets(effect_context)
	_assert(resolved_targets.size() == 1 and resolved_targets[0] == adjacent_enemy, "Dynamic board query should find neighbor at (4,3) from (5,3) on 6x4 grid")

	test_board.cleanup()
	_cleanup_units([source_unit, far_enemy, adjacent_enemy])


func _test_whiff_safe_ganesa_battlecry() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var ganesa_card_data := CardData.new()
	ganesa_card_data.id = "Ganesa"
	ganesa_card_data.attack = 1
	ganesa_card_data.health = 3

	var ally_hero_selector := BoardTargetSelector.new()
	ally_hero_selector.team = GameConstants.TargetTeam.ALLY
	ally_hero_selector.target_type = GameConstants.TargetType.HERO
	ally_hero_selector.state_filter = GameConstants.TargetState.FACE_UP
	ally_hero_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	ally_hero_selector.exclude_self = true

	var one_damage_value := FixedValue.new()
	one_damage_value.amount = 1

	var damage_action := DamageAction.new()
	damage_action.amount = one_damage_value

	var battlecry_effect := CardEffect.new()
	battlecry_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	battlecry_effect.target_selector = ally_hero_selector
	battlecry_effect.actions.append(damage_action)
	ganesa_card_data.effects.append(battlecry_effect)

	var ganesa_unit := MockCard.new("Ganesa", true)
	ganesa_unit.initialize_from_card_data(ganesa_card_data)
	test_board.place(ganesa_unit, 1, 1)
	effect_manager.register_unit(ganesa_unit)

	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.source_card = ganesa_unit
	effect_context.owner_player_id = 1
	effect_context.status_system = effect_manager.status_system

	_assert(not effect_manager.needs_target_selection(ganesa_unit.card_data, GameConstants.EffectTrigger.ON_ENTER, effect_context), "Ganesa should skip targeting when no other allied hero exists")

	var allied_hero := MockCard.new("AllyHero", true, 2, 3)
	test_board.place(allied_hero, 1, 2)
	effect_manager.register_unit(allied_hero)
	_assert(effect_manager.needs_target_selection(ganesa_unit.card_data, GameConstants.EffectTrigger.ON_ENTER, effect_context), "Ganesa should require target when allied hero is on board")

	effect_manager.trigger_card_effects(ganesa_unit, GameConstants.EffectTrigger.ON_ENTER, allied_hero)
	_assert(allied_hero.current_health == 2, "Ganesa battlecry should deal 1 damage to selected allied hero")

	test_board.cleanup()
	_cleanup_units([ganesa_unit, allied_hero])


func _test_veda_emperor_artifact_shield_and_flip_down() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var emperor_unit := MockCard.new("VedaEmperor", true, 0, 20, GameConstants.CardType.EMPEROR)
	var jade_sphere_artifact := ArtifactData.new()
	jade_sphere_artifact.artifact_name = "Jade Sphere"
	jade_sphere_artifact.bonus_attack = 1
	jade_sphere_artifact.bonus_health = 3
	jade_sphere_artifact.allowed_target_type = GameConstants.TargetType.EMPEROR

	test_board.place(emperor_unit, 0, 0)
	effect_manager.register_unit(emperor_unit)
	_assert(effect_manager.equip_artifact(emperor_unit, jade_sphere_artifact), "Emperor should equip Emperor-only artifact")
	_assert(emperor_unit.current_attack == 1, "Equipped artifact should add bonus attack")

	var damage_event := effect_manager.damage_system.apply_effect_damage(null, emperor_unit, 5)
	_assert(damage_event.absorbed_by_artifact == 3 and damage_event.hp_damage_dealt == 2, "Artifact shield should absorb 3 dmg before unit HP takes 2")
	_assert(emperor_unit.current_health == 18, "Emperor HP should be 18 after 5 dmg with 3 artifact shield")

	# Flip down removes equipped artifact and resets stats to base
	effect_manager.on_flip_down(emperor_unit)
	_assert(emperor_unit.equipped_artifact == null, "Flipping face-down should clear equipped_artifact")
	_assert(emperor_unit.current_attack == 0 and emperor_unit.current_health == 20, "Flipping face-down should reset current stats to base")

	test_board.cleanup()
	_cleanup_units([emperor_unit])


func _test_lp_status_queue_and_fog_raven_immunity() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	effect_manager.status_system.set_lp_queue(1, [
		GameConstants.StatusType.BLINDNESS,
		GameConstants.StatusType.GROUNDED,
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.SLEEPING,
	])

	var emperor_unit := MockCard.new("LPEmperor", true, 0, 20, GameConstants.CardType.EMPEROR)
	var target_hero := MockCard.new("TargetHero", false, 3, 5)
	var fog_raven_unit := MockCard.new("FogRaven", false, 2, 1)
	test_board.place(emperor_unit, 0, 0)
	test_board.place(target_hero, 2, 2)
	test_board.place(fog_raven_unit, 2, 3)
	effect_manager.status_system.apply_status(fog_raven_unit, GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE)

	var apply_status_action := ApplyStatusAction.new()
	apply_status_action.use_lp_queue = true
	apply_status_action.advance_lp_queue = true

	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.source_card = emperor_unit
	effect_context.owner_player_id = 1
	effect_context.status_system = effect_manager.status_system

	# 1st status: BLINDNESS
	apply_status_action.execute(effect_context, [target_hero])
	_assert(effect_manager.status_system.has_status(target_hero, GameConstants.StatusType.BLINDNESS), "1st queued status should be BLINDNESS")
	_assert(effect_manager.status_system.can_unit_move(target_hero) and not effect_manager.status_system.can_unit_attack(target_hero), "BLINDNESS allows move, blocks attack")

	# Fog Raven immunity
	apply_status_action.execute(effect_context, [fog_raven_unit])
	_assert(not effect_manager.status_system.has_negative_status(fog_raven_unit), "Fog Raven should resist negative statuses")
	_assert(effect_manager.status_system.peek_lp_queue(1) == GameConstants.StatusType.GROUNDED, "Queue should stay on GROUNDED when Fog Raven resists")

	# 2nd status: GROUNDED (clear BLINDNESS first so we test GROUNDED in isolation), 3rd: PARALYZED, 4th: SLEEPING
	effect_manager.status_system.remove_status(target_hero, GameConstants.StatusType.BLINDNESS)
	apply_status_action.execute(effect_context, [target_hero])
	_assert(not effect_manager.status_system.can_unit_move(target_hero) and effect_manager.status_system.can_unit_attack(target_hero), "GROUNDED blocks move, allows attack")
	apply_status_action.execute(effect_context, [target_hero])
	_assert(effect_manager.status_system.has_status(target_hero, GameConstants.StatusType.PARALYZED), "3rd queued status should be PARALYZED")
	apply_status_action.execute(effect_context, [target_hero])
	_assert(effect_manager.status_system.has_status(target_hero, GameConstants.StatusType.SLEEPING), "4th queued status should be SLEEPING")

	# Hit wakes SLEEPING
	var damage_event := effect_manager.damage_system.apply_effect_damage(emperor_unit, target_hero, 1, effect_context)
	_assert(damage_event.woke_from_sleep and not effect_manager.status_system.has_status(target_hero, GameConstants.StatusType.SLEEPING), "Damage should wake SLEEPING unit")

	test_board.cleanup()
	_cleanup_units([emperor_unit, target_hero, fog_raven_unit])


func _test_conditional_and_dynamic_values_soul_smasher_calamity_dasa() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var player_one_emperor := MockCard.new("Emp1", true, 0, 20, GameConstants.CardType.EMPEROR)
	player_one_emperor.current_health = 14 # 6 missing HP
	var primary_enemy := MockCard.new("Enemy1", false, 2, 10)
	var secondary_enemy := MockCard.new("Enemy2", false, 2, 5)
	test_board.place(player_one_emperor, 0, 0)
	test_board.place(primary_enemy, 3, 3)
	test_board.place(secondary_enemy, 3, 2)
	effect_manager.register_unit(player_one_emperor)
	effect_manager.register_unit(primary_enemy)
	effect_manager.register_unit(secondary_enemy)

	# Soul Smasher: 2 normally, 4 if negative status
	var has_negative_status_condition := ConditionHasStatus.new()
	has_negative_status_condition.any_negative_status = true
	var base_damage_two := FixedValue.new()
	base_damage_two.amount = 2
	var boosted_damage_four := FixedValue.new()
	boosted_damage_four.amount = 4
	var conditional_damage_value := ConditionalValue.new()
	conditional_damage_value.condition = has_negative_status_condition
	conditional_damage_value.if_true = boosted_damage_four
	conditional_damage_value.if_false = base_damage_two

	var soul_smasher_spell := CardData.new()
	soul_smasher_spell.id = "Soul Smasher"
	soul_smasher_spell.card_type = GameConstants.CardType.SPELL
	var enemy_hero_selector := BoardTargetSelector.new()
	enemy_hero_selector.team = GameConstants.TargetTeam.ENEMY
	enemy_hero_selector.target_type = GameConstants.TargetType.HERO
	enemy_hero_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	var spell_damage_action := DamageAction.new()
	spell_damage_action.amount = conditional_damage_value
	var spell_effect := CardEffect.new()
	spell_effect.trigger = GameConstants.EffectTrigger.ON_ACTIVATE
	spell_effect.target_selector = enemy_hero_selector
	spell_effect.actions.append(spell_damage_action)
	soul_smasher_spell.effects.append(spell_effect)

	effect_manager.trigger_spell_activation(soul_smasher_spell, 1, primary_enemy)
	_assert(primary_enemy.current_health == 8, "Soul Smasher without status should deal 2 damage")

	effect_manager.status_system.apply_status(primary_enemy, GameConstants.StatusType.BLINDNESS)
	effect_manager.trigger_spell_activation(soul_smasher_spell, 1, primary_enemy)
	_assert(primary_enemy.current_health == 4, "Soul Smasher with negative status should deal 4 damage")

	# Calamity: Emperor missing HP (= 6)
	var calamity_missing_hp_value := DynamicValue.new()
	calamity_missing_hp_value.value_source = GameConstants.ValueSource.MISSING_HP
	calamity_missing_hp_value.use_allied_emperor = true
	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.owner_player_id = 1
	_assert(calamity_missing_hp_value.get_value(effect_context, secondary_enemy) == 6, "Calamity DynamicValue should equal Emperor missing HP (6)")

	# Dasa AoE: 1 dmg to all other face-up heroes
	var dasa_unit := MockCard.new("Dasa", true, 2, 2)
	test_board.place(dasa_unit, 1, 1)
	effect_manager.register_unit(dasa_unit)
	var dasa_card_data := CardData.new()
	dasa_card_data.id = "Dasa"
	dasa_card_data.attack = 2
	dasa_card_data.health = 2
	var aoe_hero_selector := BoardTargetSelector.new()
	aoe_hero_selector.team = GameConstants.TargetTeam.ANY
	aoe_hero_selector.target_type = GameConstants.TargetType.HERO
	aoe_hero_selector.state_filter = GameConstants.TargetState.FACE_UP
	aoe_hero_selector.selection_mode = GameConstants.TargetSelection.ALL
	aoe_hero_selector.exclude_self = true
	var one_aoe_damage := FixedValue.new()
	one_aoe_damage.amount = 1
	var aoe_damage_action := DamageAction.new()
	aoe_damage_action.amount = one_aoe_damage
	var aoe_battlecry_effect := CardEffect.new()
	aoe_battlecry_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	aoe_battlecry_effect.target_selector = aoe_hero_selector
	aoe_battlecry_effect.actions.append(aoe_damage_action)
	dasa_card_data.effects.append(aoe_battlecry_effect)
	dasa_unit.initialize_from_card_data(dasa_card_data)
	effect_manager.trigger_card_effects(dasa_unit, GameConstants.EffectTrigger.ON_ENTER)
	_assert(primary_enemy.current_health == 3 and secondary_enemy.current_health == 4 and dasa_unit.current_health == 2, "Dasa should hit all other face-up heroes for 1, excluding self")

	test_board.cleanup()
	_cleanup_units([player_one_emperor, primary_enemy, secondary_enemy, dasa_unit])


func _test_damage_pipeline_sacred_shield_preta_indrajit() -> void:
	_tests_run += 1
	var effect_manager := EffectManager.new()
	var emperor_unit := MockCard.new("Emp", true, 0, 5, GameConstants.CardType.EMPEROR)
	var preta_unit := MockCard.new("Preta", true, 2, 4)

	# SacredShield blocks 1 hit
	effect_manager.status_system.apply_status(preta_unit, GameConstants.StatusType.SACRED_SHIELD)
	var shield_damage_event := effect_manager.damage_system.apply_combat_damage(null, preta_unit, 3)
	_assert(shield_damage_event.prevented and shield_damage_event.prevent_reason == "SACRED_SHIELD" and preta_unit.current_health == 4, "SacredShield should block 1st hit")

	# Redirection: Preta takes damage for Emperor without excess spilling to Emperor
	effect_manager.damage_system.add_redirection(preta_unit, emperor_unit, true)
	var redirected_damage_event := effect_manager.damage_system.apply_combat_damage(null, emperor_unit, 10)
	_assert(redirected_damage_event.redirected_to == preta_unit and preta_unit.current_health == 0 and emperor_unit.current_health == 5, "Preta redirection should absorb lethal excess without damaging Emperor")

	# Indrajit min HP clamp keeps Emperor >= 1
	effect_manager.damage_system.set_min_hp_clamp(emperor_unit, 1)
	effect_manager.damage_system.apply_combat_damage(null, emperor_unit, 99)
	_assert(emperor_unit.current_health == 1, "Indrajit clamp should keep Emperor at >= 1 HP")

	_cleanup_units([emperor_unit, preta_unit])


func _test_fifo_effect_queue_mammon_deathrattle() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var killer_unit := MockCard.new("Killer", true, 5, 5)
	var mammon_unit := MockCard.new("Mammon", false, 3, 2)
	var surviving_unit := MockCard.new("Survivor", true, 2, 4)
	test_board.place(killer_unit, 0, 0)
	test_board.place(mammon_unit, 0, 1)
	test_board.place(surviving_unit, 1, 1)
	effect_manager.register_unit(killer_unit)
	effect_manager.register_unit(mammon_unit)
	effect_manager.register_unit(surviving_unit)

	# Mammon Deathrattle: apply BLINDNESS to all face-up heroes
	var mammon_card_data := CardData.new()
	mammon_card_data.id = "Mammon"
	var deathrattle_target_selector := BoardTargetSelector.new()
	deathrattle_target_selector.team = GameConstants.TargetTeam.ANY
	deathrattle_target_selector.target_type = GameConstants.TargetType.HERO
	deathrattle_target_selector.state_filter = GameConstants.TargetState.FACE_UP
	deathrattle_target_selector.selection_mode = GameConstants.TargetSelection.ALL
	var blind_all_action := ApplyStatusAction.new()
	blind_all_action.status_type = GameConstants.StatusType.BLINDNESS
	var deathrattle_effect := CardEffect.new()
	deathrattle_effect.trigger = GameConstants.EffectTrigger.ON_DEATH
	deathrattle_effect.target_selector = deathrattle_target_selector
	deathrattle_effect.actions.append(blind_all_action)
	mammon_card_data.effects.append(deathrattle_effect)
	mammon_unit.initialize_from_card_data(mammon_card_data)

	# Killer Battlecry deals 2 dmg to selected target (killing Mammon -> enqueues ON_DEATH in FIFO queue)
	var killer_card_data := CardData.new()
	killer_card_data.id = "Killer"
	var selected_target_selector := BoardTargetSelector.new()
	selected_target_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	var two_damage_value := FixedValue.new()
	two_damage_value.amount = 2
	var killer_damage_action := DamageAction.new()
	killer_damage_action.amount = two_damage_value
	var killer_battlecry_effect := CardEffect.new()
	killer_battlecry_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	killer_battlecry_effect.target_selector = selected_target_selector
	killer_battlecry_effect.actions.append(killer_damage_action)
	killer_card_data.effects.append(killer_battlecry_effect)
	killer_unit.initialize_from_card_data(killer_card_data)

	effect_manager.trigger_card_effects(killer_unit, GameConstants.EffectTrigger.ON_ENTER, mammon_unit)
	_assert(mammon_unit.current_health == 0, "Killer should reduce Mammon to 0 HP")
	_assert(effect_manager.status_system.has_status(surviving_unit, GameConstants.StatusType.BLINDNESS), "Mammon ON_DEATH should resolve in FIFO queue and blind Survivor")
	_assert(effect_manager.status_system.has_status(killer_unit, GameConstants.StatusType.BLINDNESS), "Mammon ON_DEATH should also blind Killer")

	test_board.cleanup()
	_cleanup_units([killer_unit, mammon_unit, surviving_unit])
