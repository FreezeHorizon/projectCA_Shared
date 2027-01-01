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
	call_deferred("run_all")


func run_all() -> void:
	run_test("card_data_deep_clone_and_artifact_defaults", test_card_data_deep_clone_and_artifact_defaults)
	run_test("dynamic_board_selector_non_4x4", test_dynamic_board_selector_non_4x4)
	run_test("whiff_safe_battlecry_targeting", test_whiff_safe_battlecry_targeting)
	run_test("emperor_artifact_shield_and_flip_down", test_emperor_artifact_shield_and_flip_down)
	run_test("lp_status_queue_and_immunity", test_lp_status_queue_and_immunity)
	run_test("conditional_dynamic_values_and_aoe", test_conditional_dynamic_values_and_aoe)
	run_test("damage_pipeline_shield_redirection_and_clamp", test_damage_pipeline_shield_redirection_and_clamp)
	run_test("fifo_effect_queue_deathrattle_chain", test_fifo_effect_queue_deathrattle_chain)
	run_test("card_catalog_starter_tres_roundtrip", test_card_catalog_starter_tres_roundtrip)
	run_test("innate_statuses_apply_and_clear_on_flip_down", test_innate_statuses_apply_and_clear_on_flip_down)
	run_test("taunt_retaliation_and_artifact_replace", test_taunt_retaliation_and_artifact_replace)
	run_test("multi_target_selector_count", test_multi_target_selector_count)
	run_test("summon_transform_force_attack_refresh_and_replay", test_summon_transform_force_attack_refresh_and_replay)
	run_test("delayed_turn_triggers_and_buff_durations", test_delayed_turn_triggers_and_buff_durations)
	run_test("spatial_range_direction_and_anchor_queries", test_spatial_range_direction_and_anchor_queries)
	run_test("curse_vs_debuff_and_specific_status_matching", test_curse_vs_debuff_and_specific_status_matching)
	run_test("untargetable_emperor_only_attacks_per_turn_and_gain_ap", test_untargetable_emperor_only_attacks_per_turn_and_gain_ap)
	run_test("milestone_a_flips_ploys_deathrattle_seal_and_multi_attack", test_milestone_a_flips_ploys_deathrattle_seal_and_multi_attack)
	run_test("milestone_b_zones_banish_bounce_and_ap", test_milestone_b_zones_banish_bounce_and_ap)
	run_test("card_database_tres_lookup_and_lethal_idempotency", test_card_database_tres_lookup_and_lethal_idempotency)
	run_test("all_base_tres_cards_visual_blocks_and_durations", test_all_base_tres_cards_visual_blocks_and_durations)
	run_test("card_pools_chemosh_katar_and_dynamic_zone_values", test_card_pools_chemosh_katar_and_dynamic_zone_values)
	run_test("combat_triggers_kaumodaki_mystical_bell_and_prickly_robe", test_combat_triggers_kaumodaki_mystical_bell_and_prickly_robe)
	run_test("continuous_auras_and_bystander_watchers", test_continuous_auras_and_bystander_watchers)
	run_test("emperor_skill_ap_cost_and_active_flag", test_emperor_skill_ap_cost_and_active_flag)
	run_test("enter_battlecry_targeting_and_artifact_snapshot", test_enter_battlecry_targeting_and_artifact_snapshot)
	run_test("danava_reflect_damage_non_artifact_and_duration", test_danava_reflect_damage_non_artifact_and_duration)
	run_test("cleave_reveals_face_down_targets_before_damage", test_cleave_reveals_face_down_targets_before_damage)
	run_test("vodnik_flip_down_cleanses_curses_and_debuffs", test_vodnik_flip_down_cleanses_curses_and_debuffs)
	run_test("spec_rule1_between_hop_death_and_token_hit", test_spec_rule1_between_hop_death_and_token_hit)
	run_test("spec_rule2_atomic_multi_death_jarri_individual_pings", test_spec_rule2_atomic_multi_death_jarri_individual_pings)
	run_test("spec_rule3_instant_emperor_lethal_before_heal", test_spec_rule3_instant_emperor_lethal_before_heal)
	run_test("spec_rule4_simultaneous_double_emperor_draw", test_spec_rule4_simultaneous_double_emperor_draw)
	run_test("spec_rule5_deterministic_trigger_order", test_spec_rule5_deterministic_trigger_order)
	run_test("source_filtered_immunity_and_shiva_variants", test_source_filtered_immunity_and_shiva_variants)
	run_test("atomic_tick_batching_cain_and_jarri_ticks", test_atomic_tick_batching_cain_and_jarri_ticks)

	print("=== Effect System Tests: %d run, %d failed ===" % [_tests_run, _failures.size()])
	for failure_message in _failures:
		printerr("FAIL: ", failure_message)
	quit(1 if not _failures.is_empty() else 0)


func run_test(test_name: String, test_callable: Callable) -> void:
	var failures_before := _failures.size()
	test_callable.call()
	if _failures.size() == failures_before:
		print("  [PASS] ", test_name)
	else:
		print("  [FAIL] ", test_name)


func assert_true(condition: bool, failure_message: String) -> void:
	if not condition:
		_failures.append(failure_message)


func cleanup_units(units: Array) -> void:
	for unit in units:
		if is_instance_valid(unit):
			unit.free()


func test_card_data_deep_clone_and_artifact_defaults() -> void:
	_tests_run += 1
	var artifact := ArtifactData.new()
	artifact.artifact_name = "Katar"
	artifact.bonus_attack = 1
	artifact.bonus_health = 3

	assert_true(
		artifact.get_effective_duration() == 3,
		"ArtifactData should default to 3 turns"
	)

	var template_data := CardData.new()
	template_data.id = "HeroTest"
	template_data.attack = 2
	template_data.health = 5
	template_data.artifact_data = artifact

	var cloned_data := template_data.clone_for_match()
	cloned_data.artifact_data.bonus_attack = 99
	assert_true(
		artifact.bonus_attack == 1,
		"clone_for_match must deep-copy subresources without mutating template"
	)
	assert_true(
		template_data.validate_schema().is_empty(),
		"Valid CardData should have 0 schema errors"
	)


func test_dynamic_board_selector_non_4x4() -> void:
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
	assert_true(
		resolved_targets.size() == 1 and resolved_targets[0] == adjacent_enemy,
		"Dynamic board query should find neighbor at (4,3) from (5,3) on 6x4 grid"
	)

	test_board.cleanup()
	cleanup_units([source_unit, far_enemy, adjacent_enemy])


func test_whiff_safe_battlecry_targeting() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var card_data := CardData.new()
	card_data.id = "Ganesa"
	card_data.attack = 1
	card_data.health = 3

	var ally_hero_selector := BoardTargetSelector.new()
	ally_hero_selector.team = GameConstants.TargetTeam.ALLY
	ally_hero_selector.target_type = GameConstants.TargetType.HERO
	ally_hero_selector.state_filter = GameConstants.TargetState.FACE_UP
	ally_hero_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	ally_hero_selector.exclude_self = true

	var damage_value := FixedValue.new()
	damage_value.amount = 1

	var damage_action := DamageAction.new()
	damage_action.amount = damage_value

	var battlecry_effect := CardEffect.new()
	battlecry_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	battlecry_effect.target_selector = ally_hero_selector
	battlecry_effect.actions.append(damage_action)
	card_data.effects.append(battlecry_effect)

	var battlecry_unit := MockCard.new("Ganesa", true)
	battlecry_unit.initialize_from_card_data(card_data)
	test_board.place(battlecry_unit, 1, 1)
	effect_manager.register_unit(battlecry_unit)

	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.source_card = battlecry_unit
	effect_context.owner_player_id = 1
	effect_context.status_system = effect_manager.status_system

	assert_true(
		not effect_manager.needs_target_selection(
			battlecry_unit.card_data,
			GameConstants.EffectTrigger.ON_ENTER,
			effect_context
		),
		"Battlecry should skip targeting when no valid allied hero exists"
	)

	var allied_hero := MockCard.new("AllyHero", true, 2, 3)
	test_board.place(allied_hero, 1, 2)
	effect_manager.register_unit(allied_hero)
	assert_true(
		effect_manager.needs_target_selection(
			battlecry_unit.card_data,
			GameConstants.EffectTrigger.ON_ENTER,
			effect_context
		),
		"Battlecry should require target when allied hero is on board"
	)

	effect_manager.trigger_card_effects(battlecry_unit, GameConstants.EffectTrigger.ON_ENTER, allied_hero)
	assert_true(
		allied_hero.current_health == 2,
		"Battlecry should deal 1 damage to selected allied hero"
	)

	test_board.cleanup()
	cleanup_units([battlecry_unit, allied_hero])


func test_emperor_artifact_shield_and_flip_down() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var emperor_unit := MockCard.new("VedaEmperor", true, 0, 20, GameConstants.CardType.EMPEROR)
	var artifact := ArtifactData.new()
	artifact.artifact_name = "Jade Sphere"
	artifact.bonus_attack = 1
	artifact.bonus_health = 3
	artifact.allowed_target_type = GameConstants.TargetType.EMPEROR

	test_board.place(emperor_unit, 0, 0)
	effect_manager.register_unit(emperor_unit)
	assert_true(
		effect_manager.equip_artifact(emperor_unit, artifact),
		"Emperor should equip Emperor-only artifact"
	)
	assert_true(
		emperor_unit.current_attack == 1,
		"Equipped artifact should add bonus attack"
	)

	var damage_event := effect_manager.damage_system.apply_effect_damage(null, emperor_unit, 5)
	assert_true(
		damage_event.absorbed_by_artifact == 3
		and damage_event.hp_damage_dealt == 2,
		"Artifact shield should absorb 3 dmg before unit HP takes 2"
	)
	assert_true(
		emperor_unit.current_health == 18,
		"Emperor HP should be 18 after 5 dmg with 3 artifact shield"
	)

	# Flip down removes equipped artifact and resets stats to base
	effect_manager.on_flip_down(emperor_unit)
	assert_true(
		emperor_unit.equipped_artifact == null,
		"Flipping face-down should clear equipped_artifact"
	)
	assert_true(
		emperor_unit.current_attack == 0
		and emperor_unit.current_health == 20,
		"Flipping face-down should reset current stats to base"
	)

	test_board.cleanup()
	cleanup_units([emperor_unit])


func test_lp_status_queue_and_immunity() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	var status_system := effect_manager.status_system
	effect_manager.game_board = test_board

	status_system.set_lp_queue(1, [
		GameConstants.StatusType.BLINDNESS,
		GameConstants.StatusType.GROUNDED,
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.SLUMBER,
	])

	var emperor_unit := MockCard.new("LPEmperor", true, 0, 20, GameConstants.CardType.EMPEROR)
	var target_hero := MockCard.new("TargetHero", false, 3, 5)
	var immune_unit := MockCard.new("FogRaven", false, 2, 1)
	test_board.place(emperor_unit, 0, 0)
	test_board.place(target_hero, 2, 2)
	test_board.place(immune_unit, 2, 3)
	status_system.apply_status(immune_unit, GameConstants.StatusType.NEGATIVE_EFFECT_IMMUNE)

	var apply_status_action := ApplyStatusAction.new()
	apply_status_action.use_lp_queue = true
	apply_status_action.advance_lp_queue = true

	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.source_card = emperor_unit
	effect_context.owner_player_id = 1
	effect_context.status_system = status_system

	# 1st status: BLINDNESS
	apply_status_action.execute(effect_context, [target_hero])
	assert_true(
		status_system.has_status(target_hero, GameConstants.StatusType.BLINDNESS),
		"1st queued status should be BLINDNESS"
	)
	assert_true(
		status_system.can_unit_move(target_hero)
		and not status_system.can_unit_attack(target_hero),
		"BLINDNESS allows move, blocks attack"
	)

	# Negative-effect immune unit resists without advancing queue
	apply_status_action.execute(effect_context, [immune_unit])
	assert_true(
		not status_system.has_negative_status(immune_unit),
		"Immune unit should resist negative statuses"
	)
	assert_true(
		status_system.peek_lp_queue(1) == GameConstants.StatusType.GROUNDED,
		"Queue should stay on GROUNDED when target is immune"
	)

	# 2nd status: GROUNDED (clear BLINDNESS first so we test GROUNDED in isolation)
	status_system.remove_status(target_hero, GameConstants.StatusType.BLINDNESS)
	apply_status_action.execute(effect_context, [target_hero])
	assert_true(
		not status_system.can_unit_move(target_hero)
		and status_system.can_unit_attack(target_hero),
		"GROUNDED blocks move, allows attack"
	)

	# 3rd status: PARALYZED, 4th status: SLUMBER
	apply_status_action.execute(effect_context, [target_hero])
	assert_true(
		status_system.has_status(target_hero, GameConstants.StatusType.PARALYZED),
		"3rd queued status should be PARALYZED"
	)
	apply_status_action.execute(effect_context, [target_hero])
	assert_true(
		status_system.has_status(target_hero, GameConstants.StatusType.SLUMBER),
		"4th queued status should be SLUMBER"
	)

	# Hit wakes SLUMBER
	var damage_event := effect_manager.damage_system.apply_effect_damage(emperor_unit, target_hero, 1, effect_context)
	assert_true(
		damage_event.woke_from_sleep
		and not status_system.has_status(target_hero, GameConstants.StatusType.SLUMBER),
		"Damage should wake SLUMBER unit"
	)

	test_board.cleanup()
	cleanup_units([emperor_unit, target_hero, immune_unit])


func test_conditional_dynamic_values_and_aoe() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var player1_emperor := MockCard.new("Emp1", true, 0, 20, GameConstants.CardType.EMPEROR)
	player1_emperor.current_health = 14 # 6 missing HP
	var enemy_hero_1 := MockCard.new("Enemy1", false, 2, 10)
	var enemy_hero_2 := MockCard.new("Enemy2", false, 2, 5)
	test_board.place(player1_emperor, 0, 0)
	test_board.place(enemy_hero_1, 3, 3)
	test_board.place(enemy_hero_2, 3, 2)
	effect_manager.register_unit(player1_emperor)
	effect_manager.register_unit(enemy_hero_1)
	effect_manager.register_unit(enemy_hero_2)

	# Conditional spell damage: 2 normally, 4 if negative status
	var has_negative_status_condition := ConditionHasStatus.new()
	has_negative_status_condition.any_negative_status = true
	var base_damage := FixedValue.new()
	base_damage.amount = 2
	var boosted_damage := FixedValue.new()
	boosted_damage.amount = 4
	var conditional_value := ConditionalValue.new()
	conditional_value.condition = has_negative_status_condition
	conditional_value.if_true = boosted_damage
	conditional_value.if_false = base_damage

	var spell_data := CardData.new()
	spell_data.id = "Soul Smasher"
	spell_data.card_type = GameConstants.CardType.SPELL
	var enemy_hero_selector := BoardTargetSelector.new()
	enemy_hero_selector.team = GameConstants.TargetTeam.ENEMY
	enemy_hero_selector.target_type = GameConstants.TargetType.HERO
	enemy_hero_selector.selection_mode = GameConstants.TargetSelection.SELECTED
	var spell_damage_action := DamageAction.new()
	spell_damage_action.amount = conditional_value
	var spell_effect := CardEffect.new()
	spell_effect.trigger = GameConstants.EffectTrigger.ON_ACTIVATE
	spell_effect.target_selector = enemy_hero_selector
	spell_effect.actions.append(spell_damage_action)
	spell_data.effects.append(spell_effect)

	effect_manager.trigger_spell_activation(spell_data, 1, enemy_hero_1)
	assert_true(
		enemy_hero_1.current_health == 8,
		"Spell without status should deal 2 damage"
	)

	effect_manager.status_system.apply_status(enemy_hero_1, GameConstants.StatusType.BLINDNESS)
	effect_manager.trigger_spell_activation(spell_data, 1, enemy_hero_1)
	assert_true(
		enemy_hero_1.current_health == 4,
		"Spell with negative status should deal 4 damage"
	)

	# DynamicValue: Emperor missing HP (= 6)
	var missing_hp_value := DynamicValue.new()
	missing_hp_value.value_source = GameConstants.ValueSource.MISSING_HP
	missing_hp_value.use_allied_emperor = true
	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.owner_player_id = 1
	assert_true(
		missing_hp_value.get_value(effect_context, enemy_hero_2) == 6,
		"DynamicValue should equal Emperor missing HP (6)"
	)

	# AoE Battlecry: 1 dmg to all other face-up heroes
	var aoe_unit := MockCard.new("Dasa", true, 2, 2)
	test_board.place(aoe_unit, 1, 1)
	effect_manager.register_unit(aoe_unit)
	var aoe_card_data := CardData.new()
	aoe_card_data.id = "Dasa"
	aoe_card_data.attack = 2
	aoe_card_data.health = 2
	var aoe_selector := BoardTargetSelector.new()
	aoe_selector.team = GameConstants.TargetTeam.ANY
	aoe_selector.target_type = GameConstants.TargetType.HERO
	aoe_selector.state_filter = GameConstants.TargetState.FACE_UP
	aoe_selector.selection_mode = GameConstants.TargetSelection.ALL
	aoe_selector.exclude_self = true
	var aoe_damage_value := FixedValue.new()
	aoe_damage_value.amount = 1
	var aoe_damage_action := DamageAction.new()
	aoe_damage_action.amount = aoe_damage_value
	var aoe_effect := CardEffect.new()
	aoe_effect.trigger = GameConstants.EffectTrigger.ON_ENTER
	aoe_effect.target_selector = aoe_selector
	aoe_effect.actions.append(aoe_damage_action)
	aoe_card_data.effects.append(aoe_effect)
	aoe_unit.initialize_from_card_data(aoe_card_data)
	effect_manager.trigger_card_effects(aoe_unit, GameConstants.EffectTrigger.ON_ENTER)
	assert_true(
		enemy_hero_1.current_health == 3
		and enemy_hero_2.current_health == 4
		and aoe_unit.current_health == 2,
		"AoE should hit all other face-up heroes for 1, excluding self"
	)

	test_board.cleanup()
	cleanup_units([player1_emperor, enemy_hero_1, enemy_hero_2, aoe_unit])


func test_damage_pipeline_shield_redirection_and_clamp() -> void:
	_tests_run += 1
	var effect_manager := EffectManager.new()
	var emperor_unit := MockCard.new("Emp", true, 0, 5, GameConstants.CardType.EMPEROR)
	var protector_unit := MockCard.new("Preta", true, 2, 4)

	# SacredShield blocks 1 hit
	effect_manager.status_system.apply_status(protector_unit, GameConstants.StatusType.SACRED_SHIELD)
	var shield_event := effect_manager.damage_system.apply_combat_damage(null, protector_unit, 3)
	assert_true(
		shield_event.prevented
		and shield_event.prevent_reason == "SACRED_SHIELD"
		and protector_unit.current_health == 4,
		"SacredShield should block 1st hit"
	)

	# Redirection: protector takes damage for Emperor without excess spilling to Emperor
	effect_manager.damage_system.add_redirection(protector_unit, emperor_unit, true)
	var redirected_event := effect_manager.damage_system.apply_combat_damage(null, emperor_unit, 10)
	assert_true(
		redirected_event.redirected_to == protector_unit
		and protector_unit.current_health == 0
		and emperor_unit.current_health == 5,
		"Redirection should absorb lethal excess without damaging Emperor"
	)

	# Min HP clamp keeps Emperor >= 1
	effect_manager.damage_system.set_min_hp_clamp(emperor_unit, 1)
	effect_manager.damage_system.apply_combat_damage(null, emperor_unit, 99)
	assert_true(
		emperor_unit.current_health == 1,
		"Min HP clamp should keep Emperor at >= 1 HP"
	)

	cleanup_units([emperor_unit, protector_unit])


func test_fifo_effect_queue_deathrattle_chain() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var killer_unit := MockCard.new("Killer", true, 5, 5)
	var deathrattle_unit := MockCard.new("Mammon", false, 3, 2)
	var surviving_unit := MockCard.new("Survivor", true, 2, 4)
	test_board.place(killer_unit, 0, 0)
	test_board.place(deathrattle_unit, 0, 1)
	test_board.place(surviving_unit, 1, 1)
	effect_manager.register_unit(killer_unit)
	effect_manager.register_unit(deathrattle_unit)
	effect_manager.register_unit(surviving_unit)

	# Deathrattle: apply BLINDNESS to all face-up heroes
	var deathrattle_card_data := CardData.new()
	deathrattle_card_data.id = "Mammon"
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
	deathrattle_card_data.effects.append(deathrattle_effect)
	deathrattle_unit.initialize_from_card_data(deathrattle_card_data)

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

	effect_manager.trigger_card_effects(killer_unit, GameConstants.EffectTrigger.ON_ENTER, deathrattle_unit)
	assert_true(
		deathrattle_unit.current_health == 0,
		"Killer should reduce Deathrattle unit to 0 HP"
	)
	assert_true(
		effect_manager.status_system.has_status(surviving_unit, GameConstants.StatusType.BLINDNESS),
		"ON_DEATH should resolve in FIFO queue and blind Survivor"
	)
	assert_true(
		effect_manager.status_system.has_status(killer_unit, GameConstants.StatusType.BLINDNESS),
		"ON_DEATH should also blind Killer"
	)

	test_board.cleanup()
	cleanup_units([killer_unit, deathrattle_unit, surviving_unit])


func test_card_catalog_starter_tres_roundtrip() -> void:
	_tests_run += 1
	var cards := CardCatalog.ensure_starter_cards()
	assert_true(cards.size() >= 8, "CardCatalog should save and load at least 8 starter .tres cards")
	for card_item in cards:
		assert_true(
			card_item.validate_schema().is_empty(),
			"Starter CardData '%s' should pass validate_schema()" % card_item.id
		)


func test_innate_statuses_apply_and_clear_on_flip_down() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var guardian_data := CardData.new()
	guardian_data.id = "InnateGuardian"
	guardian_data.attack = 2
	guardian_data.health = 5
	guardian_data.innate_statuses = [GameConstants.StatusType.TAUNT, GameConstants.StatusType.SACRED_SHIELD]

	var guardian_unit := MockCard.new("InnateGuardian", true, 2, 5)
	guardian_unit.initialize_from_card_data(guardian_data)
	test_board.place(guardian_unit, 1, 1)

	effect_manager.trigger_card_effects(guardian_unit, GameConstants.EffectTrigger.ON_ENTER)
	assert_true(
		effect_manager.status_system.has_status(guardian_unit, GameConstants.StatusType.TAUNT)
		and effect_manager.status_system.has_status(guardian_unit, GameConstants.StatusType.SACRED_SHIELD),
		"ON_ENTER face-up should apply innate_statuses (TAUNT, SACRED_SHIELD)"
	)

	effect_manager.on_flip_down(guardian_unit)
	assert_true(
		not effect_manager.status_system.has_status(guardian_unit, GameConstants.StatusType.TAUNT)
		and not effect_manager.status_system.has_status(guardian_unit, GameConstants.StatusType.SACRED_SHIELD),
		"Flipping face-down should clear innate statuses"
	)

	test_board.cleanup()
	cleanup_units([guardian_unit])


func test_taunt_retaliation_and_artifact_replace() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var attacker := MockCard.new("Attacker", true, 3, 5)
	attacker.current_attack_range = 2
	var taunt_enemy := MockCard.new("TauntWall", false, 1, 4)
	var backline_enemy := MockCard.new("Backline", false, 2, 3)
	var out_of_range_enemy := MockCard.new("FarEnemy", false, 2, 3)

	test_board.place(attacker, 1, 1)
	test_board.place(taunt_enemy, 1, 2) # Distance 1 (adjacent)
	test_board.place(backline_enemy, 2, 2) # Distance 2 (in range, non-taunt)
	test_board.place(out_of_range_enemy, 3, 3) # Distance 4 (out of range)

	effect_manager.register_unit(attacker)
	effect_manager.register_unit(taunt_enemy)
	effect_manager.register_unit(backline_enemy)
	effect_manager.register_unit(out_of_range_enemy)
	effect_manager.status_system.apply_status(taunt_enemy, GameConstants.StatusType.TAUNT)

	var valid_targets := effect_manager.status_system.get_valid_attack_targets(attacker, test_board)
	assert_true(
		valid_targets.size() == 1 and valid_targets[0] == taunt_enemy,
		"Taunt should restrict in-range attacks to Taunt enemy only"
	)

	effect_manager.status_system.apply_status(attacker, GameConstants.StatusType.IGNORE_RETALIATION)
	assert_true(
		not effect_manager.status_system.can_unit_retaliate(attacker, taunt_enemy),
		"IGNORE_RETALIATION on attacker should prevent defender retaliation"
	)
	effect_manager.status_system.remove_status(attacker, GameConstants.StatusType.IGNORE_RETALIATION)
	assert_true(
		not effect_manager.status_system.can_unit_retaliate(attacker, backline_enemy),
		"Defender with attack_range 1 should not retaliate at distance 2"
	)

	var first_artifact := ArtifactData.new()
	first_artifact.artifact_name = "First"
	first_artifact.bonus_attack = 2
	var second_artifact := ArtifactData.new()
	second_artifact.artifact_name = "Second"
	second_artifact.bonus_attack = 1

	effect_manager.equip_artifact(attacker, first_artifact)
	effect_manager.equip_artifact(attacker, second_artifact)
	assert_true(
		attacker.equipped_artifact.artifact_name == "Second" and attacker.current_attack == 4,
		"Equipping a new artifact should remove the old artifact's bonus ATK"
	)

	test_board.cleanup()
	cleanup_units([attacker, taunt_enemy, backline_enemy, out_of_range_enemy])


func test_multi_target_selector_count() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var enemy_1 := MockCard.new("E1", false, 1, 3)
	var enemy_2 := MockCard.new("E2", false, 1, 3)
	var enemy_3 := MockCard.new("E3", false, 1, 3)
	test_board.place(enemy_1, 0, 0)
	test_board.place(enemy_2, 0, 1)
	test_board.place(enemy_3, 0, 2)

	var effect_context := EffectContext.new()
	effect_context.game_board = test_board
	effect_context.owner_player_id = 1

	var random_two := BoardTargetSelector.new()
	random_two.team = GameConstants.TargetTeam.ENEMY
	random_two.selection_mode = GameConstants.TargetSelection.RANDOM
	random_two.target_count = 2
	var picked := random_two.resolve_targets(effect_context)
	assert_true(picked.size() == 2, "RANDOM with target_count=2 should return 2 distinct enemies")

	test_board.cleanup()
	cleanup_units([enemy_1, enemy_2, enemy_3])


func test_summon_transform_force_attack_refresh_and_replay() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var spawned_units: Array = []
	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_pid: int) -> BaseCard:
		var token := MockCard.new(template_data.id, owner_pid == 1, template_data.attack, template_data.health)
		token.initialize_from_card_data(template_data)
		test_board.place(token, slot_node.data.grid_position.x, slot_node.data.grid_position.y)
		effect_manager.register_unit(token)
		effect_manager.apply_innate_statuses(token)
		spawned_units.append(token)
		return token

	var emperor := MockCard.new("EmpLP", true, 0, 20, GameConstants.CardType.EMPEROR)
	var ally_hero := MockCard.new("Ally", true, 2, 4)
	var enemy_hero := MockCard.new("Enemy", false, 3, 5)
	test_board.place(emperor, 1, 1)
	test_board.place(ally_hero, 0, 0)
	test_board.place(enemy_hero, 3, 3)
	effect_manager.register_unit(emperor)
	effect_manager.register_unit(ally_hero)
	effect_manager.register_unit(enemy_hero)

	# 1. Summon adjacent to Emperor
	var summon_act := SummonUnitAction.new()
	summon_act.adjacent_to_allied_emperor = true
	summon_act.summon_count = 1
	summon_act.token_innate_statuses = [GameConstants.StatusType.TAUNT]
	var summon_ctx := effect_manager.build_context(emperor, GameConstants.EffectTrigger.ON_ACTIVATE)
	summon_act.execute(summon_ctx, [])
	assert_true(
		spawned_units.size() == 1
		and effect_manager.status_system.has_status(spawned_units[0], GameConstants.StatusType.TAUNT),
		"SummonUnitAction should spawn token adjacent to Emperor with TAUNT"
	)

	# 2. Transform ally into 6/6 Demon
	var transform_act := TransformCardAction.new()
	transform_act.new_name = "Demon"
	transform_act.new_attack = 6
	transform_act.new_health = 6
	transform_act.execute(summon_ctx, [ally_hero])
	assert_true(
		ally_hero.current_attack == 6 and ally_hero.current_health == 6 and ally_hero.db_key == "Demon",
		"TransformCardAction should transform ally into 6/6 Demon"
	)

	# 3. ForceAttackAction (self-attack)
	var force_self := ForceAttackAction.new()
	force_self.attack_self = true
	force_self.execute(summon_ctx, [enemy_hero])
	assert_true(
		enemy_hero.current_health == 2,
		"ForceAttackAction (attack_self) should deal enemy's 3 ATK to itself (5 -> 2 HP)"
	)

	# 4. RefreshActionsAction
	ally_hero.has_move_action_available = false
	ally_hero.has_attack_action_available = false
	var refresh_act := RefreshActionsAction.new()
	refresh_act.execute(summon_ctx, [ally_hero])
	assert_true(
		ally_hero.has_move_action_available and ally_hero.has_attack_action_available,
		"RefreshActionsAction should restore Move and Attack actions"
	)

	# 5. ReplayEffectAction (LAST_HERO_BATTLECRY)
	var pinger_data := CardData.new()
	pinger_data.id = "Pinger"
	pinger_data.card_type = GameConstants.CardType.HERO
	var ping_sel := BoardTargetSelector.new()
	ping_sel.selection_mode = GameConstants.TargetSelection.SELECTED
	var ping_val := FixedValue.new()
	ping_val.amount = 1
	var ping_dmg := DamageAction.new()
	ping_dmg.amount = ping_val
	var ping_eff := CardEffect.new()
	ping_eff.trigger = GameConstants.EffectTrigger.ON_ENTER
	ping_eff.target_selector = ping_sel
	ping_eff.actions.append(ping_dmg)
	pinger_data.effects.append(ping_eff)

	var pinger_unit := MockCard.new("Pinger", true, 1, 2)
	pinger_unit.initialize_from_card_data(pinger_data)
	test_board.place(pinger_unit, 2, 2)
	effect_manager.trigger_card_effects(pinger_unit, GameConstants.EffectTrigger.ON_ENTER, enemy_hero)
	assert_true(enemy_hero.current_health == 1, "Initial Pinger Battlecry should deal 1 dmg (2 -> 1 HP)")

	var replay_act := ReplayEffectAction.new()
	replay_act.replay_mode = ReplayEffectAction.ReplayMode.LAST_HERO_BATTLECRY
	var replay_ctx := effect_manager.build_context(ally_hero, GameConstants.EffectTrigger.ON_ENTER, enemy_hero)
	replay_act.execute(replay_ctx, [enemy_hero])
	assert_true(enemy_hero.current_health == 0, "ReplayEffectAction should replay Pinger Battlecry (1 -> 0 HP)")

	test_board.cleanup()
	var cleanup_list: Array = [emperor, ally_hero, enemy_hero, pinger_unit]
	cleanup_list.append_array(spawned_units)
	cleanup_units(cleanup_list)


func test_delayed_turn_triggers_and_buff_durations() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var player1_emperor := MockCard.new("EmpLP", true, 0, 20, GameConstants.CardType.EMPEROR)
	var player2_emperor := MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var ally_hero := MockCard.new("HeroA", true, 2, 5)
	test_board.place(player1_emperor, 0, 0)
	test_board.place(player2_emperor, 3, 3)
	test_board.place(ally_hero, 1, 0)
	effect_manager.register_unit(player1_emperor)
	effect_manager.register_unit(player2_emperor)
	effect_manager.register_unit(ally_hero)

	var script_source := """
on_activate():
    target = select_one(EMPEROR)
    damage(target, 5)
    buff(ally_hero, atk=4, hp=0, duration=UNTIL_END_OF_TURN)
    on_next_turn_start(ally_turn):
        heal(target, 10)
    on_this_turn_end():
        heal(ally_hero, 1)
"""
	var spell_data := CardData.new()
	spell_data.id = "DelayedTestSpell"
	spell_data.card_type = GameConstants.CardType.SPELL
	var compiler := CardScriptCompiler.new()
	var compile_result := compiler.compile_into_card(script_source, spell_data)
	assert_true(compile_result.success, "Delayed trigger script should compile without errors: %s" % str(compile_result.errors))

	var script_action: ScriptedEffectAction = spell_data.effects[0].actions[0]

	var spell_card := MockCard.new("DelayedTestSpell", true, 0, 0, GameConstants.CardType.SPELL)
	spell_card.initialize_from_card_data(spell_data)
	var spell_context := effect_manager.build_context(spell_card, GameConstants.EffectTrigger.ON_ACTIVATE, player1_emperor)
	var extra_scope: Dictionary = {"ally_hero": ally_hero}
	script_action.execute_block(script_action.statements, spell_context, extra_scope)

	assert_true(player1_emperor.current_health == 15, "Immediate damage should reduce Emperor HP 20 -> 15")
	assert_true(ally_hero.current_attack == 6, "UNTIL_END_OF_TURN buff should raise ATK 2 -> 6")

	# End of P1 turn: UNTIL_END_OF_TURN buff expires (6 -> 2), on_this_turn_end fires (ally_hero 5 -> 6, clamped or +1),
	# and on_next_turn_start(ally_turn) must NOT fire yet.
	ally_hero.current_health = 4
	effect_manager.on_turn_end(1)
	assert_true(ally_hero.current_attack == 2, "UNTIL_END_OF_TURN buff should revert at P1 turn end (6 -> 2)")
	assert_true(ally_hero.current_health == 5, "on_this_turn_end should heal ally_hero 4 -> 5")
	assert_true(player1_emperor.current_health == 15, "on_next_turn_start(ally_turn) must not fire on P1 turn end")

	# P2 turn start & end: P1's on_next_turn_start must NOT fire on P2's turn
	effect_manager.on_turn_start(2)
	assert_true(player1_emperor.current_health == 15, "on_next_turn_start(ally_turn) must not fire on P2 turn start")
	effect_manager.on_turn_end(2)

	# P1 next turn start: delayed heal(target, 10) fires once (15 -> 20 capped)
	effect_manager.on_turn_start(1)
	assert_true(player1_emperor.current_health == 20, "on_next_turn_start(ally_turn) should heal Emperor 15 -> 20 on P1 next turn")

	# P1 subsequent turn start: one-shot delayed trigger must NOT fire a second time
	player1_emperor.current_health = 10
	effect_manager.on_turn_end(1)
	effect_manager.on_turn_start(2)
	effect_manager.on_turn_end(2)
	effect_manager.on_turn_start(1)
	assert_true(player1_emperor.current_health == 10, "on_next_turn_start must be one-shot and not re-fire on later turns")

	test_board.cleanup()
	cleanup_units([player1_emperor, player2_emperor, ally_hero, spell_card])


func test_spatial_range_direction_and_anchor_queries() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(5, 5)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	# Source at (1, 1)
	var source_unit := MockCard.new("Caster", true, 3, 5)
	# Horizontal neighbor of source at (2, 1), HP 5
	var horiz_target := MockCard.new("HorizEnemy", false, 2, 5)
	# Diagonal neighbor of horiz_target at (3, 2) -> also Chebyshev 2, Manhattan 3 from source; HP 3
	var diag_of_target := MockCard.new("DiagOfTarget", false, 2, 3)
	# Vertical neighbor of horiz_target at (2, 0) -> also diagonal 1 from source; HP 4
	var vert_of_target := MockCard.new("VertOfTarget", false, 2, 4)
	# 2 diagonal steps from source at (3, 3) -> Chebyshev 2, Manhattan 4; HP 5
	var far_diag := MockCard.new("FarDiag", false, 2, 5)
	# Out of range at (4, 4) -> Chebyshev 3, Manhattan 6; HP 3
	var very_far := MockCard.new("VeryFar", false, 2, 3)

	test_board.place(source_unit, 1, 1)
	test_board.place(horiz_target, 2, 1)
	test_board.place(diag_of_target, 3, 2)
	test_board.place(vert_of_target, 2, 0)
	test_board.place(far_diag, 3, 3)
	test_board.place(very_far, 4, 4)
	for unit in [source_unit, horiz_target, diag_of_target, vert_of_target, far_diag, very_far]:
		effect_manager.register_unit(unit)

	# Script tests:
	# 1) within(3, ENEMY, FACE_UP, where=hp == 3) -> matches diag_of_target (Manhattan 3), NOT very_far (Manhattan 6)
	# 2) diagonal(2, ENEMY) -> matches vert_of_target (1,1)->(2,0) and far_diag (1,1)->(3,3) (both dx==dy<=2)
	# 3) target = random_one(adjacent(ENEMY, HORIZONTAL)) -> picks horiz_target (2,1)
	#    damage(target, 1)
	#    damage(diagonal(ENEMY, from=target), 1) -> hits diag_of_target (3,2)
	#    damage(adjacent(ENEMY, VERTICAL, from=target), 1) -> hits vert_of_target (2,0)
	var script_source := """
on_enter(self):
    if within(3, ENEMY, FACE_UP, where=hp == 3):
        damage(diagonal(2, ENEMY), 1)
    target = random_one(adjacent(ENEMY, HORIZONTAL))
    damage(target, 1)
    damage(diagonal(ENEMY, from=target), 1)
    damage(adjacent(ENEMY, VERTICAL, from=target), 1)
"""
	var card_data := CardData.new()
	card_data.id = "SpatialTester"
	var compiler := CardScriptCompiler.new()
	var compile_result := compiler.compile_into_card(script_source, card_data)
	assert_true(compile_result.success, "Spatial query script must compile cleanly: %s" % str(compile_result.errors))
	source_unit.initialize_from_card_data(card_data)

	effect_manager.trigger_card_effects(source_unit, GameConstants.EffectTrigger.ON_ENTER)

	# Expected HP changes:
	# - horiz_target (2,1): 5 -> 4 (hit by damage(target, 1))
	# - diag_of_target (3,2): 3 -> 2 (hit by diagonal(ENEMY, from=target))
	# - vert_of_target (2,0): 4 -> 2 (hit by diagonal(2, ENEMY) from source AND adjacent(VERTICAL, from=target))
	# - far_diag (3,3): 5 -> 4 (hit by diagonal(2, ENEMY) from source)
	# - very_far (4,4): 3 -> 3 (out of diagonal(2) and within(3))
	assert_true(horiz_target.current_health == 4, "Horizontally adjacent target should take 1 dmg (5 -> 4), got %d" % horiz_target.current_health)
	assert_true(diag_of_target.current_health == 2, "Diagonal neighbor of target should take 1 dmg (3 -> 2), got %d" % diag_of_target.current_health)
	assert_true(vert_of_target.current_health == 2, "Unit that is diagonal-1 from source and vertical-1 from target should take 2 dmg (4 -> 2), got %d" % vert_of_target.current_health)
	assert_true(far_diag.current_health == 4, "Unit 2 diagonal steps from source should take 1 dmg (5 -> 4), got %d" % far_diag.current_health)
	assert_true(very_far.current_health == 3, "Unit 3 diagonal steps / Manhattan 6 away should be untouched (3), got %d" % very_far.current_health)

	# Also verify around(3, ENEMY) reaches very_far (Chebyshev 3) now that max_range isn't clamped to 1
	var around3_data := CardData.new()
	around3_data.id = "Around3Tester"
	var a3_res := compiler.compile_into_card("on_enter(self):\n    damage(around(3, ENEMY), 1)\n", around3_data)
	assert_true(a3_res.success, "around(3, ENEMY) must compile cleanly")
	source_unit.initialize_from_card_data(around3_data)
	effect_manager.trigger_card_effects(source_unit, GameConstants.EffectTrigger.ON_ENTER)
	assert_true(very_far.current_health == 2, "around(3, ENEMY) must reach Chebyshev distance 3 unit (3 -> 2), got %d" % very_far.current_health)

	test_board.cleanup()
	cleanup_units([source_unit, horiz_target, diag_of_target, vert_of_target, far_diag, very_far])


func test_curse_vs_debuff_and_specific_status_matching() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var cursed_unit := MockCard.new("CursedHero", false, 2, 5)
	var silenced_unit := MockCard.new("SilencedHero", false, 2, 5)
	var crippled_unit := MockCard.new("CrippledHero", false, 2, 5)
	var clean_unit := MockCard.new("CleanHero", false, 2, 5)
	test_board.place(cursed_unit, 0, 0)
	test_board.place(silenced_unit, 1, 0)
	test_board.place(crippled_unit, 2, 0)
	test_board.place(clean_unit, 3, 0)
	for u in [cursed_unit, silenced_unit, crippled_unit, clean_unit]:
		effect_manager.register_unit(u)

	effect_manager.status_system.apply_status(cursed_unit, GameConstants.StatusType.PARALYZED)
	effect_manager.status_system.apply_status(silenced_unit, GameConstants.StatusType.SILENCED)
	effect_manager.status_system.apply_status(crippled_unit, GameConstants.StatusType.CRIPPLED)

	# Verify StatusSystem distinction: Curse (4 LP Curses) vs Debuff (Curses + Silence + Crippled)
	assert_true(effect_manager.status_system.has_curse(cursed_unit) and effect_manager.status_system.has_debuff(cursed_unit), "Paralyzed unit must be both Curse and Debuff")
	assert_true(not effect_manager.status_system.has_curse(silenced_unit) and effect_manager.status_system.has_debuff(silenced_unit), "Silenced unit must be Debuff, NOT Curse")
	assert_true(not effect_manager.status_system.has_curse(crippled_unit) and effect_manager.status_system.has_debuff(crippled_unit), "Crippled unit must be Debuff, NOT Curse")
	assert_true(not effect_manager.status_system.has_curse(clean_unit) and not effect_manager.status_system.has_debuff(clean_unit), "Clean unit must have neither Curse nor Debuff")

	# Verify script conditions: not target.has_curse, not target.has_negative_status, and has_status(target, SILENCED)
	var spell_script := """
on_activate():
    for target in all(HERO, FACE_UP):
        if not target.has_curse:
            damage(target, 1)
        if not target.has_negative_status:
            damage(target, 1)
        if has_status(target, SILENCED):
            damage(target, 2)
"""
	var spell_data := CardData.new()
	spell_data.id = "StatusDistinctionSpell"
	spell_data.card_type = GameConstants.CardType.SPELL
	var compiler := CardScriptCompiler.new()
	var res := compiler.compile_into_card(spell_script, spell_data)
	assert_true(res.success, "Status distinction script must compile cleanly: %s" % str(res.errors))

	effect_manager.trigger_spell_activation(spell_data, 1)
	assert_true(cursed_unit.current_health == 5, "Cursed unit should take 0 dmg (has curse & debuff), got %d" % cursed_unit.current_health)
	assert_true(silenced_unit.current_health == 2, "Silenced unit should take 1 (no curse) + 2 (has SILENCED) = 3 dmg (5 -> 2), got %d" % silenced_unit.current_health)
	assert_true(crippled_unit.current_health == 4, "Crippled unit should take 1 (no curse) dmg (5 -> 4), got %d" % crippled_unit.current_health)
	assert_true(clean_unit.current_health == 3, "Clean unit should take 1 (no curse) + 1 (no debuff) = 2 dmg (5 -> 3), got %d" % clean_unit.current_health)

	# Verify round-trip of Visual Block status conditions
	var blk := CardScriptBlockBuilder.create_default_block()
	blk["trigger"] = "on_activate"
	blk["target_mode"] = "all"
	blk["side"] = "ANY"
	blk["card_type"] = "HERO"
	blk["state"] = "FACE_UP"
	blk["exclude_self"] = false
	blk["conditions"] = [
		{"joiner": "and", "preset": "target_no_curse", "value": 0},
		{"joiner": "and", "preset": "target_has_specific_status", "value": 0, "status": "SILENCED"},
	]
	blk["actions"] = [{"type": "destroy"}]
	var blk_script := CardScriptBlockBuilder.generate_single_block(blk)
	assert_true(blk_script.contains("not target.has_curse and has_status(target, SILENCED)"), "BlockBuilder must emit curse + specific status condition, got: %s" % blk_script)
	var blk_card := CardData.new()
	blk_card.card_type = GameConstants.CardType.SPELL
	var blk_res := compiler.compile_into_card(blk_script, blk_card)
	assert_true(blk_res.success, "Generated status condition script must compile")
	var parsed_blks := CardScriptBlockBuilder.blocks_from_card_data(blk_card)
	var p_conds: Array = parsed_blks[0].get("conditions", [])
	assert_true(p_conds.size() == 2 and str(p_conds[0].get("preset", "")) == "target_no_curse" and str(p_conds[1].get("preset", "")) == "target_has_specific_status" and str(p_conds[1].get("status", "")) == "SILENCED", "Visual Block status conditions must round-trip cleanly")

	test_board.cleanup()
	cleanup_units([cursed_unit, silenced_unit, crippled_unit, clean_unit])


func test_untargetable_emperor_only_attacks_per_turn_and_gain_ap() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var p1_emperor := MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var niva := MockCard.new("Nivatakavaca", false, 2, 3)
	var other_enemy := MockCard.new("OtherEnemy", false, 2, 3)
	test_board.place(p1_emperor, 0, 0)
	test_board.place(niva, 1, 1)
	test_board.place(other_enemy, 2, 1)
	for unit in [p1_emperor, niva, other_enemy]:
		effect_manager.register_unit(unit)

	# 1. UNTARGETABLE blocks select_one/select_n (targeted effects), while all() and random_one() still hit it.
	effect_manager.status_system.apply_status(niva, GameConstants.StatusType.UNTARGETABLE)
	var compiler := CardScriptCompiler.new()
	var targeted_spell := CardData.new()
	targeted_spell.card_type = GameConstants.CardType.SPELL
	var t_res := compiler.compile_into_card("on_activate(self):\n    target = select_one(ENEMY, HERO)\n    damage(target, 1)\n", targeted_spell)
	assert_true(t_res.success, "Targeted spell script must compile")
	effect_manager.trigger_spell_activation(targeted_spell, 1, niva)
	assert_true(niva.current_health == 3, "UNTARGETABLE unit must NOT be hit by pre-selected targeted spell (still 3 HP)")

	var aoe_spell := CardData.new()
	aoe_spell.card_type = GameConstants.CardType.SPELL
	var a_res := compiler.compile_into_card("on_activate(self):\n    damage(all(ENEMY, HERO), 1)\n", aoe_spell)
	assert_true(a_res.success, "AoE spell script must compile")
	effect_manager.trigger_spell_activation(aoe_spell, 1)
	assert_true(niva.current_health == 2 and other_enemy.current_health == 2, "AoE must still hit UNTARGETABLE unit (3 -> 2 HP)")

	# 2. innate emperor_only & attacks_per_turn compile cleanly onto CardData
	var art_data := CardData.new()
	art_data.card_type = GameConstants.CardType.ARTIFACT
	var art_res := compiler.compile_into_card("innate:\n    emperor_only = true\n    attacks_per_turn = 2\n", art_data)
	assert_true(art_res.success and art_data.emperor_only and art_data.attacks_per_turn == 2, "emperor_only and attacks_per_turn must compile onto CardData")

	# 3. emperor_only Artifact blocks Hero equip, allows Emperor equip
	var emp_art := ArtifactData.new()
	emp_art.artifact_name = "TestVajra"
	emp_art.bonus_attack = 2
	emp_art.allowed_target_type = GameConstants.TargetType.EMPEROR
	assert_true(not effect_manager.equip_artifact(other_enemy, emp_art), "EMPEROR-only artifact must reject Hero targets")
	assert_true(effect_manager.equip_artifact(p1_emperor, emp_art) and p1_emperor.current_attack == 2, "EMPEROR-only artifact must equip to Emperor")

	# 4. gain_ap(1) logs the meta-hook cleanly
	var bc_data: CardData = load("res://Shared/CardResources/Belief_Crystal.tres") as CardData
	assert_true(bc_data != null and bc_data.ap_cost == 0, "Belief_Crystal.tres must load cleanly as a 0-cost spell")
	effect_manager.script_hook_log.clear()
	effect_manager.trigger_spell_activation(bc_data, 1)
	var saw_gain_ap := false
	for entry in effect_manager.script_hook_log:
		if str(entry.get("hook", "")) == "gain_ap":
			saw_gain_ap = true
	assert_true(saw_gain_ap, "Belief_Crystal must trigger gain_ap meta-hook")

	test_board.cleanup()
	cleanup_units([p1_emperor, niva, other_enemy])


func test_milestone_a_flips_ploys_deathrattle_seal_and_multi_attack() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var compiler := CardScriptCompiler.new()

	var p1_emperor := MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("EmpP2", false, 0, 20, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 0)
	test_board.place(p2_emperor, 3, 3)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(p2_emperor)

	# 1. ON_FACE_UP_ENTRY vs ON_ACTIVE_FLIP (Ambush) vs ON_PASSIVE_FLIP (Trap) vs silent flip
	var split_data := CardData.new()
	split_data.id = "SplitTester"
	split_data.card_type = GameConstants.CardType.HERO
	var split_src := """
on_face_up_entry(self):
    damage(enemy_emperor, 1)
on_active_flip(self):
    damage(enemy_emperor, 2)
on_passive_flip(self):
    damage(enemy_emperor, 4)
"""
	assert_true(compiler.compile_into_card(split_src, split_data).success, "Split flip triggers must compile")
	var split_unit := MockCard.new("SplitTester", true, 2, 4)
	split_unit.initialize_from_card_data(split_data)
	test_board.place(split_unit, 1, 0)
	effect_manager.resolve_card_entry_or_flip(split_unit, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(p2_emperor.current_health == 19, "Face-up entry should deal 1 dmg (20 -> 19)")

	effect_manager.set_face_down(split_unit)
	assert_true(split_unit.is_face_down, "set_face_down must mark unit face-down")
	effect_manager.resolve_card_entry_or_flip(split_unit, false, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(p2_emperor.current_health == 17, "Active flip should deal 2 dmg (19 -> 17)")

	effect_manager.set_face_down(split_unit)
	effect_manager.resolve_card_entry_or_flip(split_unit, false, GameConstants.TriggerSource.COMBAT_REVEAL)
	assert_true(p2_emperor.current_health == 13, "Passive flip should deal 4 dmg (17 -> 13)")

	effect_manager.set_face_down(split_unit)
	effect_manager.resolve_card_entry_or_flip(split_unit, false, GameConstants.TriggerSource.EFFECT_ENEMY, null, true)
	assert_true(p2_emperor.current_health == 13 and not split_unit.is_face_down, "Silent flip must reveal without firing triggers")

	# 2. TRAP auto-remove after passive flip + 3-turn PLOY_UNIT expiry
	var trap_data := CardData.new()
	trap_data.id = "TrapPloy"
	trap_data.card_type = GameConstants.CardType.PLOY
	trap_data.ploy_subtype = GameConstants.PloySubtype.TRAP
	assert_true(compiler.compile_into_card("on_passive_flip(self):\n    damage(enemy_emperor, 2)\n", trap_data, true).success, "Trap Ploy script must compile")
	var trap_unit := MockCard.new("TrapPloy", true, 0, 1, GameConstants.CardType.PLOY)
	trap_unit.initialize_from_card_data(trap_data)
	test_board.place(trap_unit, 2, 0)
	trap_unit.is_face_down = true
	effect_manager.resolve_card_entry_or_flip(trap_unit, false, GameConstants.TriggerSource.COMBAT_REVEAL)
	assert_true(p2_emperor.current_health == 11 and trap_unit.card_is_in_slot == null, "Trap Ploy must trigger and auto-remove after passive flip")

	var timed_ploy_data := CardData.new()
	timed_ploy_data.id = "TimedPloy"
	timed_ploy_data.card_type = GameConstants.CardType.PLOY
	timed_ploy_data.ploy_subtype = GameConstants.PloySubtype.PLOY_UNIT
	timed_ploy_data.health = 2
	var timed_ploy := MockCard.new("TimedPloy", true, 0, 2, GameConstants.CardType.PLOY)
	timed_ploy.initialize_from_card_data(timed_ploy_data)
	test_board.place(timed_ploy, 2, 1)
	effect_manager.resolve_card_entry_or_flip(timed_ploy, true, GameConstants.TriggerSource.PLAYER_CHOICE)
	effect_manager.on_turn_end(1)
	effect_manager.on_turn_end(1)
	assert_true(timed_ploy.current_health == 2, "Timed Ploy must still be alive after 2 owner turns")
	effect_manager.on_turn_end(1)
	assert_true(timed_ploy.current_health == 0 and timed_ploy.card_is_in_slot == null, "Timed Ploy must auto-expire after 3 owner turns")

	# 3. Face-down Deathrattle fires on lethal
	var face_down_deathrattle_data := CardData.new()
	face_down_deathrattle_data.id = "FaceDownDR"
	assert_true(compiler.compile_into_card("on_death(self):\n    damage(enemy_emperor, 3)\n", face_down_deathrattle_data).success, "Deathrattle script must compile")
	var face_down_deathrattle_unit := MockCard.new("FaceDownDR", true, 1, 1)
	face_down_deathrattle_unit.initialize_from_card_data(face_down_deathrattle_data)
	test_board.place(face_down_deathrattle_unit, 1, 1)
	face_down_deathrattle_unit.is_face_down = true
	effect_manager.handle_unit_lethal(face_down_deathrattle_unit, effect_manager.build_context(face_down_deathrattle_unit, GameConstants.EffectTrigger.ON_DEATH))
	assert_true(p2_emperor.current_health == 8, "Face-down Deathrattle must fire (11 -> 8)")

	# 4. SEALED blocks flip, CANNOT_MOVE blocks move (until SILENCED), peek reveals to viewer only
	effect_manager.set_face_down(split_unit)
	effect_manager.status_system.apply_status(split_unit, GameConstants.StatusType.SEALED)
	assert_true(not effect_manager.status_system.can_unit_flip(split_unit), "SEALED must block active flip")
	effect_manager.peek_unit(split_unit, 2)
	assert_true(split_unit.revealed_to_players.has(2) and not split_unit.revealed_to_players.has(1), "peek_unit must reveal only to the peeking player")

	effect_manager.status_system.apply_status(split_unit, GameConstants.StatusType.CANNOT_MOVE)
	assert_true(not effect_manager.status_system.can_unit_move(split_unit), "CANNOT_MOVE must block movement")
	effect_manager.status_system.apply_status(split_unit, GameConstants.StatusType.SILENCED)
	assert_true(effect_manager.status_system.can_unit_move(split_unit), "SILENCED must cancel CANNOT_MOVE")

	# 5. Multi-attack (attacks_per_turn = 2)
	var multi_data := CardData.new()
	multi_data.id = "ShutenDouble"
	multi_data.attacks_per_turn = 2
	var multi_unit := MockCard.new("ShutenDouble", true, 3, 4)
	multi_unit.initialize_from_card_data(multi_data)
	test_board.place(multi_unit, 1, 2)
	multi_unit.reset_action()
	assert_true(multi_unit.attacks_remaining == 2, "reset_action must restore attacks_remaining to 2")
	multi_unit.use_action(BaseCard.ActionType.ATTACK, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(multi_unit.attacks_remaining == 1 and multi_unit.has_attack_action_available, "First attack must leave 1 attack available")
	multi_unit.use_action(BaseCard.ActionType.ATTACK, GameConstants.TriggerSource.PLAYER_CHOICE)
	assert_true(multi_unit.attacks_remaining == 0 and not multi_unit.has_attack_action_available, "Second attack must exhaust attack action")

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor, split_unit, trap_unit, timed_ploy, face_down_deathrattle_unit, multi_unit])


func test_milestone_b_zones_banish_bounce_and_ap() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var zone_manager = effect_manager.zone_manager
	var compiler := CardScriptCompiler.new()

	var p1_emperor := MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("EmpP2", false, 0, 20, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 3)
	test_board.place(p2_emperor, 3, 0)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(p2_emperor)

	# 1. Filtered draw + ON_DRAWN auto-trigger
	var on_drawn_card := CardData.new()
	on_drawn_card.id = "SabinaMock"
	on_drawn_card.card_type = GameConstants.CardType.HERO
	on_drawn_card.card_script = "on_drawn(self):\n    damage(enemy_emperor, 2)\n"
	assert_true(compiler.compile_into_card(on_drawn_card.card_script, on_drawn_card, true).success, "on_drawn script must compile")

	var spell_in_deck := CardData.new()
	spell_in_deck.id = "BoltSpell"
	spell_in_deck.card_type = GameConstants.CardType.SPELL
	spell_in_deck.ap_cost = 4

	zone_manager.set_deck(1, [spell_in_deck, on_drawn_card])
	var drawn_hero: Array = zone_manager.draw_cards(1, 1, GameConstants.CardType.HERO)
	assert_true(drawn_hero.size() == 1 and drawn_hero[0].id == "SabinaMock", "Filtered draw must tutor HERO card past SPELL")
	assert_true(p2_emperor.current_health == 18, "ON_DRAWN must fire automatically when drawn (20 -> 18)")

	# 2. add_to_hand, add_to_deck, discard, gain_ap, reduce_next_spell_cost via script hooks
	var hook_spell := CardData.new()
	hook_spell.id = "HookSpell"
	hook_spell.card_type = GameConstants.CardType.SPELL
	hook_spell.card_script = """on_activate():
    add_to_hand("Demon", count=1)
    add_to_deck("Frog", count=1)
    gain_ap(3)
    reduce_next_spell_cost(2)
"""
	assert_true(compiler.compile_into_card(hook_spell.card_script, hook_spell, true).success, "Zone hook script must compile")
	zone_manager.player_ap[1] = 2
	effect_manager.trigger_spell_activation(hook_spell, 1)
	assert_true(zone_manager.player_ap[1] == 5, "gain_ap(3) must raise player_ap from 2 -> 5")
	assert_true(zone_manager.get_effective_spell_cost(1, spell_in_deck) == 2, "reduce_next_spell_cost(2) must drop 4-AP spell to 2 AP")
	zone_manager.consume_next_spell_cost_delta(1)
	assert_true(zone_manager.get_effective_spell_cost(1, spell_in_deck) == 4, "consume_next_spell_cost_delta must reset modifier")
	var hand_has_demon := false
	for card_in_hand in zone_manager.hands[1]:
		if card_in_hand.id == "Demon":
			hand_has_demon = true
			break
	assert_true(hand_has_demon, "add_to_hand('Demon') must add Demon to P1 hand")
	var discarded: Array = zone_manager.discard_cards(1, 1, "Demon")
	assert_true(discarded.size() == 1 and (zone_manager.graveyards[1] as Array).size() == 1, "discard_cards must move Demon to graveyard")
	var deck_has_frog := false
	for card_in_deck in zone_manager.decks[1]:
		if card_in_deck.id == "Frog":
			deck_has_frog = true
			break
	assert_true(deck_has_frog, "add_to_deck('Frog') must append Frog to P1 deck")

	# 3. banish() skips ON_DEATH, triggers ON_BANISHED, populates banished[], and recall_from_banish() restores to hand
	var exile_target_data := CardData.new()
	exile_target_data.id = "ExileHero"
	exile_target_data.card_type = GameConstants.CardType.HERO
	exile_target_data.health = 4
	exile_target_data.card_script = """on_death(self):
    damage(allied_emperor, 5)
on_banished(self):
    damage(enemy_emperor, 3)
"""
	assert_true(compiler.compile_into_card(exile_target_data.card_script, exile_target_data, true).success, "on_banished script must compile")
	var exile_unit := MockCard.new("ExileHero", false, 2, 4)
	exile_unit.initialize_from_card_data(exile_target_data)
	exile_unit.is_player_card = false
	test_board.place(exile_unit, 2, 1)
	effect_manager.register_unit(exile_unit)
	assert_true(zone_manager.banish_unit(exile_unit), "banish_unit must succeed on non-Emperor")
	assert_true(p1_emperor.current_health == 17, "ON_BANISHED must fire (P1 Emp 20 -> 17)")
	assert_true(p2_emperor.current_health == 18, "Banish must NOT fire ON_DEATH (P2 Emp stays 18)")
	assert_true((zone_manager.banished[2] as Array).size() == 1, "Banished card must enter P2 banished zone")
	var recalled: CardData = zone_manager.recall_from_banish(2, "ExileHero")
	assert_true(recalled != null and recalled.id == "ExileHero" and (zone_manager.banished[2] as Array).is_empty(), "recall_from_banish must restore card to P2 hand")

	# 4. return_to_hand() fires ON_RETURN_TO_HAND and bounces unit without firing ON_DEATH
	var bounce_data := CardData.new()
	bounce_data.id = "BounceHero"
	bounce_data.card_type = GameConstants.CardType.HERO
	bounce_data.health = 3
	bounce_data.card_script = """on_return_to_hand(self):
    heal(allied_emperor, 1)
on_death(self):
    damage(allied_emperor, 5)
"""
	assert_true(compiler.compile_into_card(bounce_data.card_script, bounce_data, true).success, "on_return_to_hand script must compile")
	var bounce_unit := MockCard.new("BounceHero", true, 1, 3)
	bounce_unit.initialize_from_card_data(bounce_data)
	test_board.place(bounce_unit, 1, 2)
	effect_manager.register_unit(bounce_unit)
	assert_true(zone_manager.return_unit_to_hand(bounce_unit), "return_unit_to_hand must succeed")
	assert_true(p1_emperor.current_health == 18, "ON_RETURN_TO_HAND must fire (P1 Emp 17 -> 18) and skip ON_DEATH")

	# 5. summon_from_deck() pops unit from deck and places it via summon_handler
	var summoned_ref: Array = []
	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_pid: int) -> BaseCard:
		var new_unit := MockCard.new(template_data.id, owner_pid == 1, template_data.attack, template_data.health)
		new_unit.initialize_from_card_data(template_data)
		new_unit.is_player_card = (owner_pid == 1)
		slot_node.is_occupied = true
		slot_node.card_in_slot = new_unit
		new_unit.card_is_in_slot = slot_node
		summoned_ref.append(new_unit)
		return new_unit
	var frog_summoned: BaseCard = zone_manager.summon_from_deck(1, "Frog")
	assert_true(frog_summoned != null and frog_summoned.db_key == "Frog", "summon_from_deck('Frog') must summon Frog onto empty slot")

	test_board.cleanup()
	var to_clean: Array = [p1_emperor, p2_emperor, exile_unit, bounce_unit]
	to_clean.append_array(summoned_ref)
	cleanup_units(to_clean)


func test_card_database_tres_lookup_and_lethal_idempotency() -> void:
	_tests_run += 1

	# 1. CardDatabase resolves .tres CardData resources cleanly alongside legacy CARDS
	var database_script: GDScript = load("res://Shared/CardDatabase.gd")
	var database_node: Node = database_script.new()
	assert_true(database_node.has_card("Dasa"), "CardDatabase must resolve Dasa.tres")
	assert_true(database_node.has_card("Emperor of Lost Paradise"), "CardDatabase must resolve Emperor_of_Lost_Paradise.tres")
	assert_true(database_node.has_card("Aghora"), "CardDatabase must resolve Aghora.tres")
	assert_true(database_node.has_card("Bilwis"), "CardDatabase must still resolve legacy Bilwis")
	var dasa_dict: Dictionary = database_node.get_card_data("Dasa")
	assert_true(int(dasa_dict.get("attack", 0)) == 2 and int(dasa_dict.get("health", 0)) == 2, "CardDatabase.get_card_data('Dasa') must return 2/2 stats")
	database_node.free()

	# 2. handle_unit_lethal must be idempotent (combat lethal + BattleManager cleanup cannot double-fire Deathrattle)
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var compiler := CardScriptCompiler.new()

	var p1_emperor := MockCard.new("EmpP1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("EmpP2", false, 0, 20, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 3)
	test_board.place(p2_emperor, 3, 0)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(p2_emperor)

	var bomber_data := CardData.new()
	bomber_data.id = "SingleShotBomber"
	bomber_data.health = 2
	bomber_data.card_script = "on_death(self):\n    damage(enemy_emperor, 4)\n"
	assert_true(compiler.compile_into_card(bomber_data.card_script, bomber_data, true).success, "Bomber script must compile")

	var bomber_unit := MockCard.new("SingleShotBomber", true, 1, 2)
	bomber_unit.initialize_from_card_data(bomber_data)
	test_board.place(bomber_unit, 1, 1)
	effect_manager.register_unit(bomber_unit)

	var killer_unit := MockCard.new("Killer", false, 5, 5)
	test_board.place(killer_unit, 1, 2)
	effect_manager.register_unit(killer_unit)

	# Combat kills bomber_unit (DamageSystem calls handle_unit_lethal), then BattleManager calls handle_unit_lethal again
	effect_manager.damage_system.apply_combat_damage(killer_unit, bomber_unit, 5, effect_manager.build_context(killer_unit, GameConstants.EffectTrigger.ON_ATTACK))
	effect_manager.handle_unit_lethal(bomber_unit, effect_manager.build_context(bomber_unit, GameConstants.EffectTrigger.ON_DEATH))
	assert_true(p2_emperor.current_health == 16, "Idempotent handle_unit_lethal must trigger Deathrattle ONCE (20 -> 16, not 12), got: %d" % p2_emperor.current_health)

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor, bomber_unit, killer_unit])


func test_all_base_tres_cards_visual_blocks_and_durations() -> void:
	_tests_run += 1
	var compiler := CardScriptCompiler.new()
	var all_cards := CardCatalog.load_all_cards()
	assert_true(all_cards.size() >= 112, "Expected at least 112 base .tres cards, got %d" % all_cards.size())

	var custom_card_ids: Array[String] = []
	for card_template in all_cards:
		if card_template.card_script.strip_edges().is_empty():
			continue
		var compile_result := compiler.compile_into_card(card_template.card_script, card_template.clone_for_match(), true)
		assert_true(compile_result.success, "Card '%s' must compile cleanly: %s" % [card_template.id, ", ".join(compile_result.errors)])
		var decoded_blocks := CardScriptBlockBuilder.blocks_from_card_data(card_template)
		for block in decoded_blocks:
			if bool(block.get("is_custom_script", false)):
				custom_card_ids.append(card_template.id)
		var regenerated_script := CardScriptBlockBuilder.generate_script(
			card_template.innate_statuses,
			decoded_blocks,
			card_template.move_range,
			card_template.attack_range,
			card_template.can_retaliate,
			card_template.attacks_per_turn
		)
		var regen_result := compiler.compile_into_card(regenerated_script, card_template.clone_for_match(), true)
		assert_true(regen_result.success, "Regenerated Visual Block script for '%s' must compile cleanly: %s" % [card_template.id, ", ".join(regen_result.errors)])

	assert_true(custom_card_ids.is_empty(), "Zero base .tres cards may fall back to Custom Script; found: %s" % ", ".join(custom_card_ids))

	# Verify artifact durations and fixed card mechanics at runtime
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.status_system.set_lp_queue(1, StatusSystem.NEGATIVE_STATUSES)
	effect_manager.status_system.set_lp_queue(2, StatusSystem.NEGATIVE_STATUSES)

	var p1_emperor := MockCard.new("VedaEmperor1", true, 1, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("LP_Emp", false, 0, 20, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 3)
	test_board.place(p2_emperor, 3, 0)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(p2_emperor)

	# Insane Contract: +3/+3, applies LP curse and unequips at end of turn 1
	var insane_card := CardCatalog.find_card_template("Insane Contract")
	assert_true(insane_card != null and insane_card.artifact_data != null, "Insane Contract must have artifact_data")
	assert_true(insane_card.artifact_data.duration_mode == GameConstants.EffectDuration.UNTIL_END_OF_TURN, "Insane Contract must last UNTIL_END_OF_TURN (1 turn)")
	var holder := MockCard.new("Holder", true, 2, 4)
	test_board.place(holder, 1, 3)
	effect_manager.register_unit(holder)
	effect_manager.equip_artifact(holder, insane_card.artifact_data)
	assert_true(holder.equipped_artifact != null and holder.current_attack == 5, "Insane Contract must grant +3 ATK on equip")
	effect_manager.on_turn_end(1)
	assert_true(holder.equipped_artifact == null and effect_manager.status_system.has_negative_status(holder), "Insane Contract must apply curse and unequip at end of turn 1")

	# Katar: lasts 3 turns and expires at end of turn 3
	var katar_card := CardCatalog.find_card_template("Katar")
	assert_true(katar_card != null and katar_card.artifact_data.duration_mode == GameConstants.EffectDuration.CUSTOM_TURNS and katar_card.artifact_data.custom_turns == 3, "Katar must last 3 turns")
	assert_true(effect_manager.equip_artifact(p1_emperor, katar_card.artifact_data), "Veda Emperor must be able to equip Katar")
	effect_manager.on_turn_end(1)
	assert_true(p1_emperor.equipped_artifact != null, "Katar must remain after turn 1")
	effect_manager.on_turn_end(1)
	assert_true(p1_emperor.equipped_artifact != null, "Katar must remain after turn 2")
	effect_manager.on_turn_end(1)
	assert_true(p1_emperor.equipped_artifact == null, "Katar must expire after turn 3")

	# Danava REFLECT_DAMAGE status: expires at start of next allied turn (non-artifact)
	var danava_card := CardCatalog.find_card_template("Danava")
	assert_true(danava_card != null and danava_card.card_script.contains("REFLECT_DAMAGE"), "Danava must use non-artifact REFLECT_DAMAGE status")
	effect_manager.status_system.apply_status(p1_emperor, GameConstants.StatusType.REFLECT_DAMAGE, GameConstants.EffectDuration.UNTIL_NEXT_TURN, 1, effect_manager.build_context(p1_emperor, GameConstants.EffectTrigger.ON_ENTER))
	effect_manager.on_turn_end(1)
	assert_true(effect_manager.status_system.has_status(p1_emperor, GameConstants.StatusType.REFLECT_DAMAGE), "REFLECT_DAMAGE must stay active during opponent turn")
	effect_manager.on_turn_start(1)
	assert_true(not effect_manager.status_system.has_status(p1_emperor, GameConstants.StatusType.REFLECT_DAMAGE), "REFLECT_DAMAGE must expire at start of next allied turn")

	# Blood Offering: destroys non-cursed face-up heroes ONLY
	var cursed_hero := MockCard.new("CursedHero", false, 2, 4)
	var clean_hero := MockCard.new("CleanHero", false, 2, 4)
	test_board.place(cursed_hero, 2, 1)
	test_board.place(clean_hero, 2, 2)
	effect_manager.register_unit(cursed_hero)
	effect_manager.register_unit(clean_hero)
	effect_manager.status_system.apply_status(cursed_hero, GameConstants.StatusType.BLINDNESS, GameConstants.EffectDuration.PERMANENT)
	var blood_offering := CardCatalog.find_card_template("Blood Offering")
	effect_manager.trigger_spell_activation(blood_offering, 1)
	assert_true(cursed_hero.current_health > 0 and clean_hero.current_health <= 0, "Blood Offering must spare debuffed hero and destroy clean hero")

	# Mad Nightmare: destroys debuffed hero via .has_negative_status
	var mad_nightmare := CardCatalog.find_card_template("Mad Nightmare")
	effect_manager.trigger_spell_activation(mad_nightmare, 1, cursed_hero)
	assert_true(cursed_hero.current_health <= 0, "Mad Nightmare must destroy a hero with a negative status")

	# Andhaka: gains ATK equal to damage_taken
	var andhaka_card := CardCatalog.find_card_template("Andhaka")
	var andhaka_unit := MockCard.new("Andhaka", true, andhaka_card.attack, andhaka_card.health)
	andhaka_unit.initialize_from_card_data(andhaka_card)
	var andhaka_atk_before := andhaka_unit.current_attack
	test_board.place(andhaka_unit, 1, 2)
	effect_manager.register_unit(andhaka_unit)
	effect_manager.damage_system.apply_effect_damage(p2_emperor, andhaka_unit, 3, effect_manager.build_context(p2_emperor, GameConstants.EffectTrigger.ON_ACTIVATE))
	assert_true(andhaka_unit.current_attack == andhaka_atk_before + 3, "Andhaka must gain +3 ATK from taking 3 damage (%d -> %d), got: %d" % [andhaka_atk_before, andhaka_atk_before + 3, andhaka_unit.current_attack])

	# Frog token belongs to Lost Paradise (LP)
	var frog_card := CardCatalog.find_card_template("Frog")
	assert_true(frog_card != null and frog_card.faction == GameConstants.Faction.LP and frog_card.is_token, "Frog token must be Faction.LP and is_token=true")

	# Dynamic move_range / attack_range expressions compile and evaluate cleanly
	var range_card := CardData.new()
	range_card.id = "RangeScaler"
	range_card.attack = 1
	range_card.health = 5
	range_card.move_range = 3
	range_card.attack_range = 2
	range_card.card_script = "on_enter(self):\n    damage(enemy_emperor, self.move_range + self.attack_range)\n"
	assert_true(compiler.compile_into_card(range_card.card_script, range_card, true).success, "RangeScaler script must compile")
	var range_unit := MockCard.new("RangeScaler", true, 1, 5)
	range_unit.initialize_from_card_data(range_card)
	test_board.place(range_unit, 2, 3)
	effect_manager.register_unit(range_unit)
	var emp_hp_before_range := p2_emperor.current_health
	effect_manager.trigger_card_effects(range_unit, GameConstants.EffectTrigger.ON_ENTER)
	assert_true(p2_emperor.current_health == emp_hp_before_range - 5, "RangeScaler must deal move_range (3) + attack_range (2) = 5 damage, got: %d" % (emp_hp_before_range - p2_emperor.current_health))

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor, holder, cursed_hero, clean_hero, andhaka_unit, range_unit])


func test_card_pools_chemosh_katar_and_dynamic_zone_values() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var compiler := CardScriptCompiler.new()

	var p1_emperor := MockCard.new("EmpVeda", true, 0, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var hero_unit := MockCard.new("HeroUnit", true, 2, 4)
	var enemy_cursed := MockCard.new("EnemyCursed", false, 2, 5)
	var set_enemy := MockCard.new("SetEnemy", false, 2, 3)
	set_enemy.is_face_down = true
	test_board.place(p1_emperor, 0, 0)
	test_board.place(p2_emperor, 3, 3)
	test_board.place(hero_unit, 0, 1)
	test_board.place(enemy_cursed, 2, 1)
	test_board.place(set_enemy, 2, 2)
	for unit in [p1_emperor, p2_emperor, hero_unit, enemy_cursed, set_enemy]:
		effect_manager.register_unit(unit)

	# 1. Katar is Emperor-only
	var katar_card := CardCatalog.find_card_template("Katar")
	assert_true(katar_card != null and katar_card.emperor_only and katar_card.artifact_data.allowed_target_type == GameConstants.TargetType.EMPEROR, "Katar must be Emperor-only")
	assert_true(not effect_manager.equip_artifact(hero_unit, katar_card.artifact_data), "Hero must NOT be able to equip Katar")
	assert_true(effect_manager.equip_artifact(p1_emperor, katar_card.artifact_data), "Emperor must be able to equip Katar")
	effect_manager.unequip_artifact(p1_emperor)

	# 2. Random non-token pools: Diti (RANDOM_TAUNT_HERO), Smelting Oven (RANDOM_ARTIFACT), Vicious Wish (LP_SPELL, cost_delta=-1)
	var diti_card := CardCatalog.find_card_template("Diti")
	var diti_unit := MockCard.new("Diti", true, diti_card.attack, diti_card.health)
	diti_unit.initialize_from_card_data(diti_card)
	test_board.place(diti_unit, 1, 0)
	effect_manager.register_unit(diti_unit)
	effect_manager.trigger_card_effects(diti_unit, GameConstants.EffectTrigger.ON_ENTER)
	var p1_hand: Array = effect_manager.zone_manager.hands[1]
	assert_true(p1_hand.size() == 1, "Diti must add 1 card to P1 hand, got %d" % p1_hand.size())
	if p1_hand.size() == 1:
		var rolled_taunt: CardData = p1_hand[0]
		assert_true(
			rolled_taunt.card_type == GameConstants.CardType.HERO
			and rolled_taunt.innate_statuses.has(GameConstants.StatusType.TAUNT)
			and not rolled_taunt.is_token,
			"Diti must roll a non-token Hero with Taunt, got %s" % rolled_taunt.id
		)

	effect_manager.zone_manager.reset_all_zones()
	var smelting_oven := CardCatalog.find_card_template("Smelting Oven")
	effect_manager.trigger_spell_activation(smelting_oven, 1)
	p1_hand = effect_manager.zone_manager.hands[1]
	assert_true(p1_hand.size() == 2, "Smelting Oven must add 2 Artifacts to hand, got %d" % p1_hand.size())
	for rolled_item in p1_hand:
		var rolled_artifact := rolled_item as CardData
		assert_true(
			rolled_artifact != null and rolled_artifact.card_type == GameConstants.CardType.ARTIFACT and not rolled_artifact.is_token,
			"Smelting Oven must only roll non-token Artifacts, got %s" % (rolled_artifact.id if rolled_artifact != null else "null")
		)

	effect_manager.zone_manager.reset_all_zones()
	var vicious_wish := CardCatalog.find_card_template("Vicious Wish")
	effect_manager.trigger_spell_activation(vicious_wish, 1)
	p1_hand = effect_manager.zone_manager.hands[1]
	assert_true(p1_hand.size() == 3, "Vicious Wish must add 3 LP Spells to hand, got %d" % p1_hand.size())
	for rolled_item in p1_hand:
		var rolled_spell := rolled_item as CardData
		var original_template := CardCatalog.find_card_template(rolled_spell.id)
		var expected_cost := maxi(0, original_template.ap_cost - 1) if original_template != null else rolled_spell.ap_cost
		assert_true(
			rolled_spell.faction == GameConstants.Faction.LP
			and rolled_spell.card_type == GameConstants.CardType.SPELL
			and not rolled_spell.is_token
			and rolled_spell.ap_cost == expected_cost,
			"Vicious Wish must roll non-token LP Spell with -1 cost (got %s cost %d, expected %d)" % [rolled_spell.id, rolled_spell.ap_cost, expected_cost]
		)

	# 3. Chemosh adds the EXACT matching Curse token for the removed status
	effect_manager.zone_manager.reset_all_zones()
	var chemosh_card := CardCatalog.find_card_template("Chemosh")
	var chemosh_unit := MockCard.new("Chemosh", true, chemosh_card.attack, chemosh_card.health)
	chemosh_unit.initialize_from_card_data(chemosh_card)
	test_board.place(chemosh_unit, 1, 1)
	effect_manager.register_unit(chemosh_unit)
	effect_manager.status_system.apply_status(enemy_cursed, GameConstants.StatusType.PARALYZED)
	effect_manager.trigger_card_effects(chemosh_unit, GameConstants.EffectTrigger.ON_ENTER, enemy_cursed)
	p1_hand = effect_manager.zone_manager.hands[1]
	assert_true(
		not effect_manager.status_system.has_status(enemy_cursed, GameConstants.StatusType.PARALYZED)
		and p1_hand.size() == 1
		and (p1_hand[0] as CardData).id == "Curse: Paralysis",
		"Chemosh removing PARALYZED must add 'Curse: Paralysis' to hand, got %s" % ((p1_hand[0] as CardData).id if not p1_hand.is_empty() else "empty")
	)

	# 4. New dynamic value expressions (base_atk, current_ap, zone counts, empty_slots_count, face-down count)
	effect_manager.zone_manager.player_ap[1] = 4
	effect_manager.zone_manager.player_max_ap[1] = 7
	effect_manager.zone_manager.decks[2] = [katar_card.clone_for_match(), katar_card.clone_for_match()]
	effect_manager.zone_manager.graveyards[1] = [katar_card.clone_for_match()]
	var zone_card := CardData.new()
	zone_card.id = "ZoneValueTester"
	zone_card.attack = 2
	zone_card.health = 5
	zone_card.card_script = "on_enter(self):\n    damage(enemy_emperor, self.base_atk + current_ap + enemy_deck_count + ally_graveyard_count + count(ENEMY, HERO, FACE_DOWN))\n"
	assert_true(compiler.compile_into_card(zone_card.card_script, zone_card, true).success, "ZoneValueTester must compile cleanly")
	var zone_unit := MockCard.new("ZoneValueTester", true, 2, 5)
	zone_unit.initialize_from_card_data(zone_card)
	zone_unit.current_attack = 9 # ensure self.base_atk reads 2, not 9
	test_board.place(zone_unit, 0, 2)
	effect_manager.register_unit(zone_unit)
	var emp_hp_before := p2_emperor.current_health
	effect_manager.trigger_card_effects(zone_unit, GameConstants.EffectTrigger.ON_ENTER)
	# Expected: base_atk(2) + current_ap(4) + enemy_deck_count(2) + ally_graveyard_count(1) + face_down_enemy_heroes(1) = 10
	assert_true(
		p2_emperor.current_health == emp_hp_before - 10,
		"ZoneValueTester must deal 2+4+2+1+1=10 damage, dealt %d" % (emp_hp_before - p2_emperor.current_health)
	)

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor, hero_unit, enemy_cursed, set_enemy, diti_unit, chemosh_unit, zone_unit])


func test_combat_triggers_kaumodaki_mystical_bell_and_prickly_robe() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.active_turn_player_id = 1

	var p1_emperor := MockCard.new("EmpVeda", true, 1, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var primary_enemy := MockCard.new("PrimaryEnemy", false, 2, 6)
	var cleave_neighbor := MockCard.new("CleaveNeighbor", false, 2, 6)
	var self_neighbor := MockCard.new("SelfNeighbor", false, 2, 6)
	var weak_enemy := MockCard.new("WeakEnemy", false, 1, 2)
	# Layout: p1_emperor at (0, 1); self_neighbor at (0, 0) (adjacent to emperor, NOT primary);
	# primary_enemy at (1, 1); cleave_neighbor at (2, 1) (adjacent to primary, NOT emperor);
	# weak_enemy at (0, 2) (adjacent to emperor, NOT primary — survives Kaumodaki cleave)
	test_board.place(p1_emperor, 0, 1)
	test_board.place(p2_emperor, 3, 3)
	test_board.place(self_neighbor, 0, 0)
	test_board.place(primary_enemy, 1, 1)
	test_board.place(cleave_neighbor, 2, 1)
	test_board.place(weak_enemy, 0, 2)
	for unit in [p1_emperor, p2_emperor, self_neighbor, primary_enemy, cleave_neighbor, weak_enemy]:
		effect_manager.register_unit(unit)

	# 1. Kaumodaki: +2/+1, on_attack cleaves enemy units adjacent to the ATTACKED target (selected), NOT adjacent to self
	var kaumodaki := CardCatalog.find_card_template("Kaumodaki")
	assert_true(kaumodaki.artifact_data.bonus_attack == 2 and kaumodaki.artifact_data.bonus_health == 1, "Kaumodaki artifact_data must be +2/+1")
	assert_true(effect_manager.equip_artifact(p1_emperor, kaumodaki.artifact_data), "Emperor must equip Kaumodaki")
	assert_true(p1_emperor.current_attack == 3, "Emperor ATK should be 1+2=3 with Kaumodaki")
	var atk_ctx := effect_manager.build_context(p1_emperor, GameConstants.EffectTrigger.ON_ATTACK)
	effect_manager.damage_system.apply_combat_damage(p1_emperor, primary_enemy, p1_emperor.current_attack, atk_ctx)
	effect_manager.trigger_card_effects(p1_emperor, GameConstants.EffectTrigger.ON_ATTACK, primary_enemy)
	assert_true(
		primary_enemy.current_health == 3
		and cleave_neighbor.current_health == 3
		and self_neighbor.current_health == 6,
		"Kaumodaki must cleave cleave_neighbor (6->3) and NOT hit self_neighbor (6) or double-hit primary_enemy (6->3), got primary=%d cleave=%d self_nbr=%d" % [
			primary_enemy.current_health, cleave_neighbor.current_health, self_neighbor.current_health
		]
	)

	# 2. Mystical Bell: +2/+2, ON_KILL reduces artifact bonus_attack by 1 per kill (clamped at 0), unequip restores exact base ATK (1)
	var bell := CardCatalog.find_card_template("Mystical Bell")
	assert_true(bell.artifact_data.bonus_attack == 2 and bell.artifact_data.bonus_health == 2, "Mystical Bell artifact_data must be +2/+2")
	assert_true(effect_manager.equip_artifact(p1_emperor, bell.artifact_data), "Emperor must equip Mystical Bell")
	assert_true(p1_emperor.current_attack == 3, "Emperor ATK should be 1+2=3 with Mystical Bell")
	# Non-lethal hit must NOT reduce Mystical Bell ATK
	effect_manager.damage_system.apply_combat_damage(p1_emperor, cleave_neighbor, 1, atk_ctx)
	assert_true(p1_emperor.current_attack == 3 and p1_emperor.equipped_artifact.bonus_attack == 2, "Non-lethal attack must NOT trigger Mystical Bell on_kill")
	# Lethal hit on weak_enemy (2 HP) reduces Mystical Bell ATK 2->1 (Emperor 3->2)
	effect_manager.damage_system.apply_combat_damage(p1_emperor, weak_enemy, p1_emperor.current_attack, atk_ctx)
	assert_true(
		weak_enemy.current_health == 0
		and p1_emperor.equipped_artifact.bonus_attack == 1
		and p1_emperor.current_attack == 2,
		"Mystical Bell on_kill must reduce artifact bonus_attack 2->1 and Emperor ATK 3->2 (got bonus=%d atk=%d)" % [
			p1_emperor.equipped_artifact.bonus_attack, p1_emperor.current_attack
		]
	)
	# Unequipping Mystical Bell must restore Emperor's base ATK (1) cleanly
	effect_manager.unequip_artifact(p1_emperor)
	assert_true(p1_emperor.current_attack == 1, "Unequipping Mystical Bell must leave Emperor at base ATK 1, got %d" % p1_emperor.current_attack)

	# 3. Prickly Robe: +1/+4, ON_DAMAGED deals 2 damage to enemy emperor ONLY during your turn
	var robe := CardCatalog.find_card_template("Prickly Robe")
	assert_true(robe.artifact_data.bonus_attack == 1 and robe.artifact_data.bonus_health == 4, "Prickly Robe artifact_data must be +1/+4")
	assert_true(effect_manager.equip_artifact(p1_emperor, robe.artifact_data), "Emperor must equip Prickly Robe")
	# Effect damage during ally turn MUST trigger ON_DAMAGED (20->18)
	effect_manager.damage_system.apply_effect_damage(p2_emperor, p1_emperor, 1, effect_manager.build_context(p2_emperor, GameConstants.EffectTrigger.ON_ACTIVATE))
	assert_true(p2_emperor.current_health == 18, "Prickly Robe must deal 2 damage to enemy emperor when damaged during ally turn (20->18), got %d" % p2_emperor.current_health)
	# Opponent turn damage must NOT trigger Prickly Robe (stays 18)
	effect_manager.on_turn_start(2)
	effect_manager.damage_system.apply_combat_damage(primary_enemy, p1_emperor, 1, effect_manager.build_context(primary_enemy, GameConstants.EffectTrigger.ON_ATTACK))
	assert_true(p2_emperor.current_health == 18, "Prickly Robe must NOT trigger during opponent's turn (stays 18), got %d" % p2_emperor.current_health)
	# Ally turn combat damage MUST deal 2 damage to enemy emperor (18->16)
	effect_manager.on_turn_start(1)
	effect_manager.damage_system.apply_combat_damage(primary_enemy, p1_emperor, 1, effect_manager.build_context(primary_enemy, GameConstants.EffectTrigger.ON_ATTACK))
	assert_true(p2_emperor.current_health == 16, "Prickly Robe must deal 2 damage to enemy emperor when damaged during ally turn (18->16), got %d" % p2_emperor.current_health)

	# 4. Pani: real ON_ATTACKED does NOT trigger on spell damage, DOES self-destruct & AoE when attacked
	var pani_card := CardCatalog.find_card_template("Pani")
	var pani_unit := MockCard.new("Pani", true, pani_card.attack, pani_card.health)
	pani_unit.initialize_from_card_data(pani_card)
	test_board.place(pani_unit, 2, 2)
	effect_manager.register_unit(pani_unit)
	effect_manager.damage_system.apply_effect_damage(p2_emperor, pani_unit, 1, effect_manager.build_context(p2_emperor, GameConstants.EffectTrigger.ON_ACTIVATE))
	assert_true(pani_unit.current_health == pani_card.health - 1, "Pani must NOT self-destruct on spell damage (%d->%d), got %d" % [pani_card.health, pani_card.health - 1, pani_unit.current_health])
	var pani_remaining_hp: int = pani_unit.current_health
	var self_neighbor_before_pani: int = self_neighbor.current_health
	effect_manager.notify_unit_attacked(pani_unit, self_neighbor)
	assert_true(
		pani_unit.current_health == 0
		and self_neighbor.current_health == maxi(0, self_neighbor_before_pani - pani_remaining_hp)
		and p2_emperor.current_health == 16,
		"Pani ON_ATTACKED must self-destruct and deal remaining HP (%d) to non-emperor face-up enemies (%d->%d), sparing enemy emperor (got pani=%d, nbr=%d, emp=%d)" % [
			pani_remaining_hp, self_neighbor_before_pani, maxi(0, self_neighbor_before_pani - pani_remaining_hp),
			pani_unit.current_health, self_neighbor.current_health, p2_emperor.current_health
		]
	)

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor, primary_enemy, cleave_neighbor, self_neighbor, weak_enemy, pani_unit])


func test_continuous_auras_and_bystander_watchers() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.active_turn_player_id = 1

	var p1_emperor := MockCard.new("EmpVeda", true, 0, 20, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("EmpEnemy", false, 0, 20, GameConstants.CardType.EMPEROR)
	var enemy_attacker := MockCard.new("EnemyAttacker", false, 2, 10)
	test_board.place(p1_emperor, 0, 0)
	test_board.place(p2_emperor, 3, 3)
	test_board.place(enemy_attacker, 3, 0)
	for unit in [p1_emperor, p2_emperor, enemy_attacker]:
		effect_manager.register_unit(unit)

	# 1. Alambusa continuous aura: +2 ATK while injured, no stacking on 2nd hit, detaches when healed to full HP
	var alambusa_card := CardCatalog.find_card_template("Alambusa")
	var alambusa := MockCard.new("Alambusa", true, alambusa_card.attack, alambusa_card.health)
	alambusa.initialize_from_card_data(alambusa_card)
	test_board.place(alambusa, 1, 0)
	effect_manager.register_unit(alambusa)
	assert_true(alambusa.current_attack == 3, "Alambusa starts at 3 ATK when full HP")
	var dmg_ctx := effect_manager.build_context(enemy_attacker, GameConstants.EffectTrigger.ON_ATTACK)
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, alambusa, 1, dmg_ctx)
	assert_true(alambusa.current_attack == 5, "Alambusa must gain +2 ATK when injured (3->5), got %d" % alambusa.current_attack)
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, alambusa, 1, dmg_ctx)
	assert_true(alambusa.current_attack == 5, "Alambusa must NOT double-stack +2 ATK on second hit (stays 5), got %d" % alambusa.current_attack)
	alambusa.heal(5)
	effect_manager.refresh_continuous_auras()
	assert_true(alambusa.current_attack == 3, "Alambusa must lose +2 ATK when healed back to full HP (5->3), got %d" % alambusa.current_attack)

	# 2. Hariti (+1 ATK + Taunt while injured) & Nivatakavaca (UNTARGETABLE while injured)
	var hariti_card := CardCatalog.find_card_template("Hariti")
	var hariti := MockCard.new("Hariti", true, hariti_card.attack, hariti_card.health)
	hariti.initialize_from_card_data(hariti_card)
	var niv_card := CardCatalog.find_card_template("Nivatakavaca")
	var niv := MockCard.new("Nivatakavaca", true, niv_card.attack, niv_card.health)
	niv.initialize_from_card_data(niv_card)
	test_board.place(hariti, 0, 1)
	test_board.place(niv, 1, 1)
	effect_manager.register_unit(hariti)
	effect_manager.register_unit(niv)
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, hariti, 1, dmg_ctx)
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, niv, 1, dmg_ctx)
	assert_true(
		hariti.current_attack == hariti_card.attack + 1 and effect_manager.status_system.has_status(hariti, GameConstants.StatusType.TAUNT),
		"Hariti must gain +1 ATK and TAUNT while injured (expected %d, got %d)" % [hariti_card.attack + 1, hariti.current_attack]
	)
	assert_true(
		effect_manager.status_system.has_status(niv, GameConstants.StatusType.UNTARGETABLE),
		"Nivatakavaca must gain UNTARGETABLE while injured"
	)
	hariti.heal(5)
	niv.heal(5)
	effect_manager.refresh_continuous_auras()
	assert_true(
		hariti.current_attack == hariti_card.attack and not effect_manager.status_system.has_status(hariti, GameConstants.StatusType.TAUNT),
		"Hariti must lose +1 ATK and TAUNT when healed to full HP (expected %d, got %d)" % [hariti_card.attack, hariti.current_attack]
	)
	assert_true(
		not effect_manager.status_system.has_status(niv, GameConstants.StatusType.UNTARGETABLE),
		"Nivatakavaca must lose UNTARGETABLE when healed to full HP"
	)

	# 3. Vala 50% dodge aura coexists cleanly with Bhuta's 100% DAMAGE_IMMUNITY and clears on Vala death
	var vala_card := CardCatalog.find_card_template("Vala")
	var vala := MockCard.new("Vala", true, vala_card.attack, vala_card.health)
	vala.initialize_from_card_data(vala_card)
	test_board.place(vala, 0, 2)
	effect_manager.register_unit(vala)
	assert_true(effect_manager.damage_system.get_dodge_aura_chance(p1_emperor) == 50, "Vala must grant 50% dodge aura to allied Emperor")
	# Bhuta adds 100% DAMAGE_IMMUNITY until end of turn; expiring Bhuta must NOT erase Vala's 50% dodge aura
	effect_manager.status_system.apply_status(p1_emperor, GameConstants.StatusType.DAMAGE_IMMUNITY, GameConstants.EffectDuration.UNTIL_END_OF_TURN, 100)
	effect_manager.on_turn_end(1)
	assert_true(
		not effect_manager.status_system.has_status(p1_emperor, GameConstants.StatusType.DAMAGE_IMMUNITY)
		and effect_manager.damage_system.get_dodge_aura_chance(p1_emperor) == 50,
		"Expiring Bhuta's DAMAGE_IMMUNITY must NOT erase Vala's 50% dodge aura"
	)
	# Killing Vala clears her dodge aura
	effect_manager.handle_unit_lethal(vala, dmg_ctx)
	assert_true(effect_manager.damage_system.get_dodge_aura_chance(p1_emperor) == 0, "Vala's dodge aura must detach when Vala dies")

	# 4. Kubera bystander watcher: heals ANOTHER allied face-up hero by 1 when damaged during ally turn
	var kubera_card := CardCatalog.find_card_template("Kubera")
	var kubera := MockCard.new("Kubera", true, kubera_card.attack, kubera_card.health)
	kubera.initialize_from_card_data(kubera_card)
	test_board.place(kubera, 2, 0)
	effect_manager.register_unit(kubera)
	effect_manager.on_turn_start(1)
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, alambusa, 2, dmg_ctx)
	# Alambusa 5 -> 3, then Kubera heals 3 -> 4
	assert_true(alambusa.current_health == 4, "Kubera must heal another damaged ally hero by 1 during ally turn (5->3->4), got %d" % alambusa.current_health)
	# Damaging Kubera itself must NOT trigger Kubera (exclude(self))
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, kubera, 1, dmg_ctx)
	assert_true(kubera.current_health == 1, "Kubera must NOT heal itself on damage (2->1), got %d" % kubera.current_health)
	# During enemy turn, Kubera ALSO heals another allied face-up hero (4 - 1 + 1 = 4)
	effect_manager.on_turn_start(2)
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, alambusa, 1, dmg_ctx)
	assert_true(alambusa.current_health == 4, "Kubera must also heal during enemy turn (4->3->4), got %d" % alambusa.current_health)

	# 5. Mulciber bystander watcher: heals by excess combat damage when an allied Demon overkills
	var mulciber_card := CardCatalog.find_card_template("Mulciber")
	var mulciber := MockCard.new("Mulciber", true, mulciber_card.attack, mulciber_card.health)
	mulciber.initialize_from_card_data(mulciber_card)
	mulciber.current_health = 3 # missing 5 HP
	var demon_ally := MockCard.new("Demon", true, 6, 6)
	var fragile_enemy := MockCard.new("FragileEnemy", false, 1, 2)
	test_board.place(mulciber, 2, 1)
	test_board.place(demon_ally, 2, 2)
	test_board.place(fragile_enemy, 3, 2)
	for unit in [mulciber, demon_ally, fragile_enemy]:
		effect_manager.register_unit(unit)
	effect_manager.damage_system.apply_combat_damage(demon_ally, fragile_enemy, demon_ally.current_attack, effect_manager.build_context(demon_ally, GameConstants.EffectTrigger.ON_ATTACK))
	# Demon (6 ATK) vs FragileEnemy (2 HP) -> 4 excess damage -> Mulciber heals 3 -> 7
	assert_true(mulciber.current_health == 7, "Mulciber must heal by Demon's 4 excess combat damage (3->7), got %d" % mulciber.current_health)

	# 6. Abdiel bystander watcher: when an allied face-up hero loses SACRED_SHIELD, refresh its actions
	var abdiel_card := CardCatalog.find_card_template("Abdiel")
	var abdiel := MockCard.new("Abdiel", true, abdiel_card.attack, abdiel_card.health)
	abdiel.initialize_from_card_data(abdiel_card)
	var shielded_ally := MockCard.new("ShieldedAlly", true, 2, 4)
	shielded_ally.has_move_action_available = false
	shielded_ally.has_attack_action_available = false
	test_board.place(abdiel, 1, 2)
	test_board.place(shielded_ally, 1, 3)
	effect_manager.register_unit(abdiel)
	effect_manager.register_unit(shielded_ally)
	effect_manager.apply_innate_statuses(abdiel)
	effect_manager.status_system.apply_status(shielded_ally, GameConstants.StatusType.SACRED_SHIELD)
	# Popping shielded_ally's SACRED_SHIELD triggers Abdiel -> refreshes move & attack!
	effect_manager.damage_system.apply_effect_damage(enemy_attacker, shielded_ally, 3, dmg_ctx)
	assert_true(
		not effect_manager.status_system.has_status(shielded_ally, GameConstants.StatusType.SACRED_SHIELD)
		and shielded_ally.has_move_action_available
		and shielded_ally.has_attack_action_available,
		"Abdiel must refresh move & attack actions when an allied face-up hero loses SACRED_SHIELD"
	)

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor, enemy_attacker, alambusa, hariti, niv, vala, kubera, mulciber, demon_ally, fragile_enemy, abdiel, shielded_ally])


func test_emperor_skill_ap_cost_and_active_flag() -> void:
	var veda_emperor := load("res://Shared/CardResources/VedaEmperor1.tres") as CardData
	var lp_emperor := load("res://Shared/CardResources/Emperor_of_Lost_Paradise.tres") as CardData
	var king_ashura := load("res://Shared/CardResources/King_Ashura.tres") as CardData

	assert_true(veda_emperor != null, "VedaEmperor1 CardData must load")
	assert_true(lp_emperor != null, "Emperor of Lost Paradise CardData must load")
	assert_true(king_ashura != null, "King Ashura CardData must load")

	assert_true(veda_emperor.get_emperor_skill_ap_cost() == 2, "Veda Emperor skill must default to 2 AP, got %d" % veda_emperor.get_emperor_skill_ap_cost())
	assert_true(lp_emperor.get_emperor_skill_ap_cost() == 2, "LP Emperor skill must default to 2 AP, got %d" % lp_emperor.get_emperor_skill_ap_cost())
	assert_true(veda_emperor.has_active_emperor_skill(), "Veda Emperor must report an active PLAYER_ACTIVATION skill")
	assert_true(lp_emperor.has_active_emperor_skill(), "LP Emperor must report an active PLAYER_ACTIVATION skill")
	assert_true(not king_ashura.has_active_emperor_skill(), "King Ashura has only a turn-end passive and must not report an active Emperor skill")


func test_enter_battlecry_targeting_and_artifact_snapshot() -> void:
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var ganesa_data := load("res://Shared/CardResources/Ganesa.tres") as CardData
	var ally_hero := MockCard.new("AllyHero", true, 2, 4, GameConstants.CardType.HERO)
	var ganesa_unit := MockCard.new("Ganesa", true, ganesa_data.attack, ganesa_data.health, GameConstants.CardType.HERO)
	ganesa_unit.initialize_from_card_data(ganesa_data.clone_for_match())
	test_board.place(ally_hero, 0, 0)
	effect_manager.register_unit(ally_hero)

	var enter_info := effect_manager.get_card_enter_targeting_info(ganesa_unit, 1)
	var candidates: Array = enter_info.get("candidates", [])
	assert_true(str(enter_info.get("mode", "none")) == "single", "Ganesa Battlecry must require single target selection, got %s" % str(enter_info.get("mode")))
	assert_true(candidates.size() == 1 and candidates[0] == ally_hero, "Ganesa Battlecry must find sole allied hero candidate")

	test_board.place(ganesa_unit, 1, 0)
	effect_manager.resolve_card_entry_or_flip(ganesa_unit, true, GameConstants.TriggerSource.PLAYER_CHOICE, ally_hero, false, [ally_hero])
	assert_true(ally_hero.current_health == 3, "Ganesa Battlecry must deal 1 damage to selected ally hero (4->3), got %d" % ally_hero.current_health)

	# Verify artifact sync snapshot for Katar (1/0 for 3 turns)
	var emperor := MockCard.new("VedaEmperor1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var katar_data := load("res://Shared/CardResources/Katar.tres") as CardData
	test_board.place(emperor, 2, 0)
	effect_manager.register_unit(emperor)
	effect_manager.equip_artifact(emperor, katar_data.artifact_data)
	var artifact_snapshot := effect_manager.get_artifact_sync_snapshot(emperor)
	assert_true(
		bool(artifact_snapshot.get("has_artifact", false))
		and int(artifact_snapshot.get("artifact_attack", 0)) == 1
		and int(artifact_snapshot.get("artifact_turns", 0)) == 3,
		"Katar artifact sync snapshot must report 1 ATK and 3 turns remaining, got %s" % str(artifact_snapshot)
	)
	effect_manager.on_turn_end(1)
	var after_turn_snapshot := effect_manager.get_artifact_sync_snapshot(emperor)
	assert_true(int(after_turn_snapshot.get("artifact_turns", 0)) == 2, "Katar turns remaining must tick down 3->2 at turn end")

	test_board.cleanup()
	cleanup_units([ally_hero, ganesa_unit, emperor])


func test_danava_reflect_damage_non_artifact_and_duration() -> void:
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.active_turn_player_id = 1

	var p1_emperor := MockCard.new("VedaEmperor1", true, 0, 20, GameConstants.CardType.EMPEROR)
	var enemy_attacker := MockCard.new("EnemyBrute", false, 3, 6, GameConstants.CardType.HERO)
	test_board.place(p1_emperor, 0, 0)
	test_board.place(enemy_attacker, 1, 0)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(enemy_attacker)

	# Equip a real Artifact (Katar) on Emperor before playing Danava
	var katar_data := load("res://Shared/CardResources/Katar.tres") as CardData
	effect_manager.equip_artifact(p1_emperor, katar_data.artifact_data)
	assert_true(p1_emperor.equipped_artifact != null and p1_emperor.equipped_artifact.artifact_name == "Katar", "Emperor starts with Katar equipped")

	# Play Danava -> must apply REFLECT_DAMAGE status WITHOUT overwriting Katar
	var danava_data := load("res://Shared/CardResources/Danava.tres") as CardData
	var danava_unit := MockCard.new("Danava", true, danava_data.attack, danava_data.health, GameConstants.CardType.HERO)
	danava_unit.initialize_from_card_data(danava_data.clone_for_match())
	test_board.place(danava_unit, 0, 1)
	effect_manager.resolve_card_entry_or_flip(danava_unit, true, GameConstants.TriggerSource.PLAYER_CHOICE)

	assert_true(
		effect_manager.status_system.has_status(p1_emperor, GameConstants.StatusType.REFLECT_DAMAGE),
		"Danava Battlecry must grant REFLECT_DAMAGE status to allied Emperor"
	)
	assert_true(
		p1_emperor.equipped_artifact != null and p1_emperor.equipped_artifact.artifact_name == "Katar",
		"Danava REFLECT_DAMAGE must NOT overwrite or break the Emperor's equipped Katar artifact"
	)

	# Give enemy_attacker REFLECT_DAMAGE too to verify anti-infinite-loop guard!
	effect_manager.status_system.apply_status(enemy_attacker, GameConstants.StatusType.REFLECT_DAMAGE, GameConstants.EffectDuration.PERMANENT)

	# Enemy damages Emperor for 3 -> Emperor takes 3 (20->17) and enemy takes 3 reflected (6->3), no loop!
	var attack_ctx := effect_manager.build_context(enemy_attacker, GameConstants.EffectTrigger.ON_ATTACK)
	effect_manager.damage_system.apply_combat_damage(enemy_attacker, p1_emperor, 3, attack_ctx)
	assert_true(p1_emperor.current_health == 17, "Emperor should take 3 damage (20->17), got %d" % p1_emperor.current_health)
	assert_true(enemy_attacker.current_health == 3, "Enemy attacker must take 3 reflected damage (6->3) without looping, got %d" % enemy_attacker.current_health)

	# Still active during enemy's turn (P2), expires at start of owner's next turn (P1)
	effect_manager.on_turn_end(1)
	effect_manager.on_turn_start(2)
	assert_true(
		effect_manager.status_system.has_status(p1_emperor, GameConstants.StatusType.REFLECT_DAMAGE),
		"Danava REFLECT_DAMAGE must remain active during opponent's turn"
	)
	effect_manager.on_turn_end(2)
	effect_manager.on_turn_start(1)
	assert_true(
		not effect_manager.status_system.has_status(p1_emperor, GameConstants.StatusType.REFLECT_DAMAGE),
		"Danava REFLECT_DAMAGE must expire at start of owner's next turn"
	)

	test_board.cleanup()
	cleanup_units([p1_emperor, enemy_attacker, danava_unit])


func test_cleave_reveals_face_down_targets_before_damage() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	effect_manager.active_turn_player_id = 1

	var recorded_steps: Array[Dictionary] = []
	effect_manager.split_damage_step_handler = func(target_unit: BaseCard, damage_event: DamageEvent) -> void:
		recorded_steps.append({
			"target": str(target_unit.name),
			"was_face_down_at_damage": target_unit.is_face_down,
			"revealed_from_face_down": damage_event.revealed_from_face_down,
			"damage": damage_event.hp_damage_dealt,
		})

	var p1_emperor := MockCard.new("EmpCleave", true, 1, 20, GameConstants.CardType.EMPEROR)
	var primary_enemy := MockCard.new("PrimaryTarget", false, 2, 6)
	var face_down_neighbor := MockCard.new("FaceDownNeighbor", false, 2, 6)
	var neighbor_data := CardData.new()
	neighbor_data.id = "FaceDownNeighbor"
	neighbor_data.attack = 2
	neighbor_data.health = 6
	face_down_neighbor.initialize_from_card_data(neighbor_data)
	face_down_neighbor.is_face_down = true
	var face_down_behind := MockCard.new("FaceDownBehind", false, 2, 6)
	var behind_data := CardData.new()
	behind_data.id = "FaceDownBehind"
	behind_data.attack = 2
	behind_data.health = 6
	face_down_behind.initialize_from_card_data(behind_data)
	face_down_behind.is_face_down = true

	var otso_data := CardCatalog.find_card_template("Otso")
	var otso_unit := MockCard.new("OtsoAttacker", true, otso_data.attack, otso_data.health)
	otso_unit.initialize_from_card_data(otso_data.clone_for_match())

	# Layout:
	# p1_emperor at (0, 1); primary_enemy at (1, 1); face_down_neighbor at (1, 2) (adjacent to primary)
	# otso_unit at (0, 0); primary_enemy2 at (1, 0); face_down_behind at (2, 0) (directly behind primary_enemy2)
	var primary_enemy2 := MockCard.new("PrimaryTarget2", false, 2, 6)
	test_board.place(p1_emperor, 0, 1)
	test_board.place(primary_enemy, 1, 1)
	test_board.place(face_down_neighbor, 1, 2)
	test_board.place(otso_unit, 0, 0)
	test_board.place(primary_enemy2, 1, 0)
	test_board.place(face_down_behind, 2, 0)
	for unit in [p1_emperor, primary_enemy, face_down_neighbor, otso_unit, primary_enemy2, face_down_behind]:
		effect_manager.register_unit(unit)

	# 1. Kaumodaki cleave on face-down adjacent enemy
	var kaumodaki := CardCatalog.find_card_template("Kaumodaki")
	effect_manager.equip_artifact(p1_emperor, kaumodaki.artifact_data)
	effect_manager.trigger_card_effects(p1_emperor, GameConstants.EffectTrigger.ON_ATTACK, primary_enemy)

	assert_true(not face_down_neighbor.is_face_down, "Kaumodaki cleave must reveal face-down adjacent target")
	assert_true(face_down_neighbor.current_health == 3, "Kaumodaki cleave must deal 3 damage after reveal (6->3), got %d" % face_down_neighbor.current_health)

	# 2. Otso cleave on face-down enemy behind primary target
	effect_manager.trigger_card_effects(otso_unit, GameConstants.EffectTrigger.ON_ATTACK, primary_enemy2)
	assert_true(not face_down_behind.is_face_down, "Otso cleave must reveal face-down target behind defender")
	assert_true(face_down_behind.current_health == 1, "Otso cleave must deal 5 damage after reveal (6->1), got %d" % face_down_behind.current_health)

	# Verify both split-damage steps saw target already face-up and flagged revealed_from_face_down
	var saw_kaumodaki_reveal := false
	var saw_otso_reveal := false
	for step in recorded_steps:
		if step["target"] == str(face_down_neighbor.name):
			saw_kaumodaki_reveal = (not bool(step["was_face_down_at_damage"])) and bool(step["revealed_from_face_down"]) and int(step["damage"]) == 3
		elif step["target"] == str(face_down_behind.name):
			saw_otso_reveal = (not bool(step["was_face_down_at_damage"])) and bool(step["revealed_from_face_down"]) and int(step["damage"]) == 5
	assert_true(saw_kaumodaki_reveal, "Kaumodaki cleave must reveal face-down neighbor BEFORE damage lands")
	assert_true(saw_otso_reveal, "Otso cleave must reveal face-down behind target BEFORE damage lands")

	test_board.cleanup()
	cleanup_units([p1_emperor, primary_enemy, face_down_neighbor, otso_unit, primary_enemy2, face_down_behind])


func test_vodnik_flip_down_cleanses_curses_and_debuffs() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var cursed_unit := MockCard.new("CursedHero", true, 3, 5)
	var cursed_data := CardData.new()
	cursed_data.id = "CursedHero"
	cursed_data.attack = 3
	cursed_data.health = 5
	cursed_unit.initialize_from_card_data(cursed_data)

	var vodnik_template := CardCatalog.find_card_template("Vodnik")
	assert_true(vodnik_template != null, "Vodnik card template must exist in CardCatalog")
	var vodnik_unit := MockCard.new("VodnikCaster", true, vodnik_template.attack, vodnik_template.health)
	vodnik_unit.initialize_from_card_data(vodnik_template.clone_for_match())

	test_board.place(cursed_unit, 1, 1)
	test_board.place(vodnik_unit, 1, 2)
	effect_manager.register_unit(cursed_unit)
	effect_manager.register_unit(vodnik_unit)

	# Apply all 4 Lost Paradise Curses + debuffs + a buff to the face-up hero
	for status_id in [
		GameConstants.StatusType.BLINDNESS,
		GameConstants.StatusType.GROUNDED,
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.SLUMBER,
		GameConstants.StatusType.CRIPPLED,
		GameConstants.StatusType.CANNOT_MOVE,
		GameConstants.StatusType.TAUNT,
	]:
		effect_manager.status_system.apply_status(cursed_unit, status_id)
	cursed_unit.synced_status_ids = effect_manager.status_system.get_active_status_ids(cursed_unit)

	assert_true(effect_manager.status_system.has_curse(cursed_unit), "Unit must have curses before Vodnik flip-down")
	assert_true(effect_manager.status_system.has_debuff(cursed_unit), "Unit must have debuffs before Vodnik flip-down")
	assert_true(cursed_unit.synced_status_ids.size() == 7, "Synced statuses should contain all 7 statuses pre-flip")

	# Trigger Vodnik's Battlecry targeting the cursed unit -> flips it face-down
	effect_manager.resolve_card_entry_or_flip(
		vodnik_unit,
		true,
		GameConstants.TriggerSource.PLAYER_CHOICE,
		cursed_unit
	)

	assert_true(cursed_unit.is_face_down, "Vodnik Battlecry must flip target unit face-down")
	assert_true(not effect_manager.status_system.has_curse(cursed_unit), "Flipping face-down must cleanse all 4 Curses")
	assert_true(not effect_manager.status_system.has_debuff(cursed_unit), "Flipping face-down must cleanse all debuffs")
	var payload_statuses: Array[int] = effect_manager.status_system.get_active_status_ids(cursed_unit)
	assert_true(payload_statuses.is_empty(), "Flip-down status payload must be empty, got %s" % str(payload_statuses))

	# Verify client state application clears synced_status_ids cleanly (both with and without explicit statuses key)
	var client_mirror := MockCard.new("CursedHeroClient", true, 3, 5)
	client_mirror.initialize_from_card_data(cursed_data)
	client_mirror.synced_status_ids = [
		int(GameConstants.StatusType.PARALYZED),
		int(GameConstants.StatusType.BLINDNESS),
	]
	client_mirror.sync_state_from_data({
		"is_face_down": true,
		"statuses": payload_statuses,
	})
	assert_true(client_mirror.is_face_down, "Client mirror must become face-down from flip payload")
	assert_true(client_mirror.synced_status_ids.is_empty(), "Client synced_status_ids must be empty after flip-down payload")

	# Also verify a partial flip-down payload omitting 'statuses' still clears synced_status_ids
	client_mirror.is_face_down = false
	client_mirror.synced_status_ids = [int(GameConstants.StatusType.SLUMBER)]
	client_mirror.sync_state_from_data({"is_face_down": true})
	assert_true(client_mirror.synced_status_ids.is_empty(), "Partial flip-down payload must also clear synced_status_ids")

	test_board.cleanup()
	cleanup_units([cursed_unit, vodnik_unit, client_mirror])


func test_spec_rule1_between_hop_death_and_token_hit() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var spawned_units: Array = []

	effect_manager.summon_handler = func(template_data: CardData, slot_node: Variant, owner_player_id: int) -> BaseCard:
		var token_unit := MockCard.new(template_data.id, owner_player_id == 1, template_data.attack, template_data.health)
		token_unit.initialize_from_card_data(template_data.clone_for_match())
		token_unit.is_player_card = (owner_player_id == 1)
		slot_node.is_occupied = true
		slot_node.card_in_slot = token_unit
		token_unit.card_is_in_slot = slot_node
		effect_manager.register_unit(token_unit)
		spawned_units.append(token_unit)
		return token_unit

	# Enemy unit at (1, 1) with 2 HP and Deathrattle: summon a 1/2 token adjacent to death slot.
	var compiler := CardScriptCompiler.new()
	var spawner_data := CardData.new()
	spawner_data.id = "TokenSpawner"
	spawner_data.card_type = GameConstants.CardType.HERO
	spawner_data.attack = 1
	spawner_data.health = 2
	spawner_data.card_script = "on_death():\n    summon(\"Yo Kotsu\", atk=1, hp=2, adjacent=true)\n"
	assert_true(compiler.compile_into_card(spawner_data.card_script, spawner_data, true).success, "Rule 1: TokenSpawner script must compile")
	var enemy_spawner := MockCard.new("TokenSpawner", false, 1, 2)
	enemy_spawner.initialize_from_card_data(spawner_data)
	enemy_spawner.is_player_card = false
	test_board.place(enemy_spawner, 1, 1)
	effect_manager.register_unit(enemy_spawner)

	# Real Naruto multi-hop spell: deal 3 damage; while target dies, bounce to a random surrounding enemy.
	var hop_spell := CardCatalog.find_card_template("Naruto")
	assert_true(hop_spell != null, "Rule 1: Naruto card template must exist in CardCatalog")

	effect_manager.trigger_spell_activation(hop_spell.clone_for_match(), 1, enemy_spawner)

	assert_true(enemy_spawner.current_health <= 0, "Rule 1: Initial target must die on hop 1")
	assert_true(spawned_units.size() == 1, "Rule 1: Deathrattle must spawn 1 token between hops, got %d" % spawned_units.size())
	if spawned_units.size() == 1:
		var freshly_spawned: BaseCard = spawned_units[0] as BaseCard
		assert_true(freshly_spawned.current_health <= 0, "Rule 1: Hop 2 must target and kill freshly spawned token, got HP=%d" % freshly_spawned.current_health)

	test_board.cleanup()
	var to_free: Array = [enemy_spawner]
	to_free.append_array(spawned_units)
	cleanup_units(to_free)


func test_spec_rule2_atomic_multi_death_jarri_individual_pings() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var jarri_template := CardCatalog.find_card_template("Jarri")
	assert_true(jarri_template != null, "Jarri template must exist in CardCatalog")

	# Allied Jarri (4 HP, survives) + Allied ShieldedHero (5 HP + SacredShield) + Dying Enemy Jarri (2 HP, dies in AoE)
	var allied_jarri := MockCard.new("AlliedJarri", true, 2, 4)
	allied_jarri.initialize_from_card_data(jarri_template.clone_for_match())
	allied_jarri.is_player_card = true

	var shielded_hero := MockCard.new("ShieldedHero", true, 2, 5)
	var shielded_data := CardData.new()
	shielded_data.id = "ShieldedHero"
	shielded_data.card_type = GameConstants.CardType.HERO
	shielded_data.attack = 2
	shielded_data.health = 5
	shielded_hero.initialize_from_card_data(shielded_data)
	shielded_hero.is_player_card = true

	var enemy_a := MockCard.new("EnemyA", false, 1, 2)
	var enemy_b := MockCard.new("EnemyB", false, 1, 2)
	var enemy_dying_jarri := MockCard.new("EnemyDyingJarri", false, 2, 2)
	enemy_dying_jarri.initialize_from_card_data(jarri_template.clone_for_match())
	enemy_dying_jarri.is_player_card = false
	enemy_dying_jarri.current_health = 2
	enemy_dying_jarri.base_health = 2

	test_board.place(allied_jarri, 0, 0)
	test_board.place(shielded_hero, 1, 0)
	test_board.place(enemy_a, 0, 2)
	test_board.place(enemy_b, 1, 2)
	test_board.place(enemy_dying_jarri, 2, 2)

	for unit in [allied_jarri, shielded_hero, enemy_a, enemy_b, enemy_dying_jarri]:
		effect_manager.register_unit(unit)
	effect_manager.status_system.apply_status(shielded_hero, GameConstants.StatusType.SACRED_SHIELD)

	# Track each individual HP loss event on ShieldedHero
	var hp_deltas: Array[int] = []
	shielded_hero.health_changed.connect(func(new_hp: int, old_hp: int, _card: BaseCard) -> void:
		hp_deltas.append(old_hp - new_hp)
	)

	# AoE spell kills all 3 enemies simultaneously (including EnemyDyingJarri)
	var compiler := CardScriptCompiler.new()
	var aoe_spell := CardData.new()
	aoe_spell.id = "AtomicAoETest"
	aoe_spell.card_type = GameConstants.CardType.SPELL
	aoe_spell.card_script = "on_activate():\n    damage(all(ENEMY, HERO), 3)\n"
	assert_true(compiler.compile_into_card(aoe_spell.card_script, aoe_spell, true).success, "Rule 2: AtomicAoETest script must compile")

	effect_manager.trigger_spell_activation(aoe_spell, 1)

	assert_true(enemy_a.current_health <= 0 and enemy_b.current_health <= 0 and enemy_dying_jarri.current_health <= 0, "Rule 2: All 3 enemy units must die in the atomic AoE tick")
	assert_true(not effect_manager.status_system.has_status(shielded_hero, GameConstants.StatusType.SACRED_SHIELD), "Rule 2: First -1 Jarri ping must pop SacredShield")
	# 3 deaths -> AlliedJarri queues 3 separate -1 pings: ping #1 popped SacredShield, pings #2 & #3 dealt 1 damage each -> 5 - 2 = 3 HP!
	# Dying EnemyDyingJarri died in the same atomic tick so it must NOT fire any pings!
	assert_true(shielded_hero.current_health == 3, "Rule 2: ShieldedHero must end at 3 HP (1st ping blocked by SacredShield, 2nd & 3rd hit for -1 each; dying Jarri must not fire), got %d" % shielded_hero.current_health)
	assert_true(hp_deltas == [1, 1], "Rule 2: HP damage must arrive as individual -1 pings [1, 1], got %s" % str(hp_deltas))

	test_board.cleanup()
	cleanup_units([allied_jarri, shielded_hero, enemy_a, enemy_b, enemy_dying_jarri])


func test_spec_rule3_instant_emperor_lethal_before_heal() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var p1_emperor := MockCard.new("P1Emperor", true, 3, 10, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("P2Emperor", false, 3, 5, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 3)
	test_board.place(p2_emperor, 0, 0)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(p2_emperor)

	# Multi-line script: line 1 kills enemy Emperor, line 2 attempts to heal enemy Emperor
	var compiler := CardScriptCompiler.new()
	var lethal_then_heal_spell := CardData.new()
	lethal_then_heal_spell.id = "LethalThenHealTest"
	lethal_then_heal_spell.card_type = GameConstants.CardType.SPELL
	lethal_then_heal_spell.card_script = "on_activate():\n    damage(all(ENEMY, EMPEROR), 5)\n    heal(all(ENEMY, EMPEROR), 4)\n"
	assert_true(compiler.compile_into_card(lethal_then_heal_spell.card_script, lethal_then_heal_spell, true).success, "Rule 3: LethalThenHealTest script must compile")

	effect_manager.trigger_spell_activation(lethal_then_heal_spell, 1)

	assert_true(p2_emperor.current_health <= 0, "Rule 3: Emperor reaching <= 0 HP must die immediately before subsequent heal line, got HP=%d" % p2_emperor.current_health)
	assert_true(effect_manager.has_lethal_emperor(), "Rule 3: EffectManager must flag lethal Emperor")
	assert_true(effect_manager.get_match_outcome() == 1, "Rule 3: Match outcome must be P1 win (1), got %d" % effect_manager.get_match_outcome())

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor])


func test_spec_rule4_simultaneous_double_emperor_draw() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var p1_emperor := MockCard.new("P1EmperorDraw", true, 3, 5, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("P2EmperorDraw", false, 3, 5, GameConstants.CardType.EMPEROR)
	test_board.place(p1_emperor, 0, 3)
	test_board.place(p2_emperor, 0, 0)
	effect_manager.register_unit(p1_emperor)
	effect_manager.register_unit(p2_emperor)

	var compiler := CardScriptCompiler.new()
	var double_lethal_spell := CardData.new()
	double_lethal_spell.id = "DoubleEmperorLethalTest"
	double_lethal_spell.card_type = GameConstants.CardType.SPELL
	double_lethal_spell.card_script = "on_activate():\n    damage(all(ANY, EMPEROR), 10)\n"
	assert_true(compiler.compile_into_card(double_lethal_spell.card_script, double_lethal_spell, true).success, "Rule 4: DoubleEmperorLethalTest script must compile")

	effect_manager.trigger_spell_activation(double_lethal_spell, 1)

	assert_true(p1_emperor.current_health <= 0 and p2_emperor.current_health <= 0, "Rule 4: Both Emperors must reach <= 0 HP in the same atomic AoE tick")
	assert_true(effect_manager.get_match_outcome() == 0, "Rule 4: Simultaneous double-Emperor lethal must resolve as Draw (0), got %d" % effect_manager.get_match_outcome())

	test_board.cleanup()
	cleanup_units([p1_emperor, p2_emperor])


func test_spec_rule5_deterministic_trigger_order() -> void:
	_tests_run += 1
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	# Create 4 watchers with distinct damage amounts (1, 2, 3, 4) placed intentionally OUT of registration order:
	# P1 at (2, 1) -> dmg 1, P1 at (0, 0) -> dmg 2, P2 at (1, 0) -> dmg 3, P2 at (0, 2) -> dmg 4
	var compiler := CardScriptCompiler.new()
	var make_watcher := func(watcher_id: String, is_p1: bool, ping_dmg: int) -> MockCard:
		var data := CardData.new()
		data.id = watcher_id
		data.card_type = GameConstants.CardType.HERO
		data.attack = 1
		data.health = 5
		data.card_script = "on_death(ANY, UNIT, exclude(self)):\n    damage(all(ENEMY, EMPEROR), %d)\n" % ping_dmg
		assert_true(compiler.compile_into_card(data.card_script, data, true).success, "Rule 5: Watcher script must compile")
		var card := MockCard.new(watcher_id, is_p1, 1, 5)
		card.initialize_from_card_data(data)
		card.is_player_card = is_p1
		return card

	var p1_bottom_right: MockCard = make_watcher.call("P1_BR", true, 1)
	var p1_top_left: MockCard = make_watcher.call("P1_TL", true, 2)
	var p2_top_mid: MockCard = make_watcher.call("P2_TM", false, 3)
	var p2_bottom_left: MockCard = make_watcher.call("P2_BL", false, 4)

	var p1_emperor := MockCard.new("P1EmpOrder", true, 2, 50, GameConstants.CardType.EMPEROR)
	var p2_emperor := MockCard.new("P2EmpOrder", false, 2, 50, GameConstants.CardType.EMPEROR)
	var victim := MockCard.new("OrderVictim", false, 1, 1)

	test_board.place(p1_bottom_right, 2, 1)
	test_board.place(p1_top_left, 0, 0)
	test_board.place(p2_top_mid, 1, 0)
	test_board.place(p2_bottom_left, 0, 2)
	test_board.place(p1_emperor, 3, 3)
	test_board.place(p2_emperor, 3, 0)
	test_board.place(victim, 2, 2)

	# Register deliberately in scrambled order (P2 bottom-left first, then P1 bottom-right, P2 top-mid, P1 top-left)
	for unit in [p2_bottom_left, p1_bottom_right, p2_top_mid, p1_top_left, p1_emperor, p2_emperor, victim]:
		effect_manager.register_unit(unit)

	var observed_order: Array[int] = []
	p1_emperor.health_changed.connect(func(new_hp: int, old_hp: int, _card: BaseCard) -> void:
		observed_order.append(old_hp - new_hp)
	)
	p2_emperor.health_changed.connect(func(new_hp: int, old_hp: int, _card: BaseCard) -> void:
		observed_order.append(old_hp - new_hp)
	)

	# When P1 is active player: P1 (0,0)[2] -> P1 (2,1)[1] -> P2 (1,0)[3] -> P2 (0,2)[4]
	effect_manager.active_turn_player_id = 1
	effect_manager.damage_system.apply_effect_damage(p1_emperor, victim, 5, effect_manager.build_context(p1_emperor, GameConstants.EffectTrigger.ON_ACTIVATE))
	assert_true(observed_order == [2, 1, 3, 4], "Rule 5 (P1 active): Expected trigger order [2, 1, 3, 4], got %s" % str(observed_order))

	# Now test when P2 is active player: P2 (1,0)[3] -> P2 (0,2)[4] -> P1 (0,0)[2] -> P1 (2,1)[1]
	observed_order.clear()
	var victim_two := MockCard.new("OrderVictim2", true, 1, 1)
	test_board.place(victim_two, 2, 2)
	effect_manager.register_unit(victim_two)
	effect_manager.active_turn_player_id = 2
	effect_manager.damage_system.apply_effect_damage(p2_emperor, victim_two, 5, effect_manager.build_context(p2_emperor, GameConstants.EffectTrigger.ON_ACTIVATE))
	assert_true(observed_order == [3, 4, 2, 1], "Rule 5 (P2 active): Expected trigger order [3, 4, 2, 1], got %s" % str(observed_order))

	test_board.cleanup()
	cleanup_units([p1_bottom_right, p1_top_left, p2_top_mid, p2_bottom_left, p1_emperor, p2_emperor, victim, victim_two])


func test_source_filtered_immunity_and_shiva_variants() -> void:
	const ShivaVariantsScript = preload("res://Shared/Effects/Variants/ShivaVariants.gd")
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board

	var weak_enemy := MockCard.new("WeakEnemy", false, 3, 5)
	var strong_enemy := MockCard.new("StrongEnemy", false, 5, 5)
	var set_enemy := MockCard.new("SetEnemy", false, 6, 5)
	set_enemy.is_face_down = true
	var destroy_action := DestroyAction.new()

	# 1. Control (live Shiva.tres): blocks < ATK combat only; pings & destroy still hit
	var control_data: CardData = ShivaVariantsScript.get_variant(ShivaVariantsScript.VARIANT_CONTROL)
	var shiva_control := MockCard.new("ShivaControl", true, control_data.attack, control_data.health)
	shiva_control.initialize_from_card_data(control_data)
	test_board.place(shiva_control, 0, 0)
	effect_manager.register_unit(shiva_control)
	var ctx_ctrl := effect_manager.build_context(strong_enemy, GameConstants.EffectTrigger.ON_ATTACK)
	var ctrl_weak_evt := effect_manager.damage_system.apply_combat_damage(weak_enemy, shiva_control, 3, ctx_ctrl)
	assert_true(ctrl_weak_evt.prevented and shiva_control.current_health == 2, "Control Shiva must block face-up < ATK combat attack")
	var ctrl_ping_evt := effect_manager.damage_system.apply_effect_damage(weak_enemy, shiva_control, 1, ctx_ctrl)
	assert_true(not ctrl_ping_evt.prevented and shiva_control.current_health == 1, "Control Shiva must still take non-combat ping damage (2 -> 1)")
	destroy_action.execute(ctx_ctrl, [shiva_control])
	assert_true(shiva_control.current_health == 0, "Control Shiva must still be destroyed by DestroyAction")

	# 2. Version A (damage-only): HIGH_ATK_COMBAT_ONLY blocks pings/spells/AoE/weak/face-down attacks; DestroyAction still kills
	var var_a_data: CardData = ShivaVariantsScript.get_variant(ShivaVariantsScript.VARIANT_A)
	var shiva_a := MockCard.new("ShivaA", true, var_a_data.attack, var_a_data.health)
	shiva_a.initialize_from_card_data(var_a_data)
	test_board.place(shiva_a, 1, 0)
	effect_manager.register_unit(shiva_a)
	effect_manager.apply_innate_statuses(shiva_a)
	var ctx_a := effect_manager.build_context(strong_enemy, GameConstants.EffectTrigger.ON_ATTACK)
	var a_ping_evt := effect_manager.damage_system.apply_effect_damage(strong_enemy, shiva_a, 10, ctx_a)
	var a_weak_evt := effect_manager.damage_system.apply_combat_damage(weak_enemy, shiva_a, 3, ctx_a)
	var a_set_evt := effect_manager.damage_system.apply_combat_damage(set_enemy, shiva_a, 6, ctx_a)
	assert_true(
		a_ping_evt.prevented and a_ping_evt.prevent_reason == "HIGH_ATK_COMBAT_ONLY"
		and a_weak_evt.prevented and a_weak_evt.prevent_reason == "HIGH_ATK_COMBAT_ONLY"
		and a_set_evt.prevented and a_set_evt.prevent_reason == "HIGH_ATK_COMBAT_ONLY"
		and shiva_a.current_health == 2,
		"Shiva Version A must block pings/spells/AoE, < ATK combat, and face-down combat"
	)
	var a_strong_evt := effect_manager.damage_system.apply_combat_damage(strong_enemy, shiva_a, 1, ctx_a)
	assert_true(not a_strong_evt.prevented and shiva_a.current_health == 1, "Shiva Version A must take face-up >= ATK combat damage (2 -> 1)")
	destroy_action.execute(ctx_a, [shiva_a])
	assert_true(shiva_a.current_health == 0, "Shiva Version A (damage-only) must still be destroyed by DestroyAction")

	# 3. Version B (damage + destroy immunity): blocks pings/weak/face-down combat AND DestroyAction; Silence strips both
	var var_b_data: CardData = ShivaVariantsScript.get_variant(ShivaVariantsScript.VARIANT_B)
	var shiva_b := MockCard.new("ShivaB", true, var_b_data.attack, var_b_data.health)
	shiva_b.initialize_from_card_data(var_b_data)
	test_board.place(shiva_b, 2, 0)
	effect_manager.register_unit(shiva_b)
	effect_manager.apply_innate_statuses(shiva_b)
	var ctx_b := effect_manager.build_context(strong_enemy, GameConstants.EffectTrigger.ON_ATTACK)
	var b_ping_evt := effect_manager.damage_system.apply_effect_damage(strong_enemy, shiva_b, 10, ctx_b)
	assert_true(b_ping_evt.prevented and shiva_b.current_health == 2, "Shiva Version B must block non-combat ping damage")
	destroy_action.execute(ctx_b, [shiva_b])
	assert_true(shiva_b.current_health == 2, "Shiva Version B must block instant DestroyAction while face-up")
	# Silence strips both HIGH_ATK_COMBAT_ONLY and DESTROY_IMMUNE
	effect_manager.status_system.apply_status(shiva_b, GameConstants.StatusType.SILENCED, GameConstants.EffectDuration.PERMANENT, 1, ctx_b)
	var b_silenced_ping := effect_manager.damage_system.apply_effect_damage(weak_enemy, shiva_b, 1, ctx_b)
	assert_true(not b_silenced_ping.prevented and shiva_b.current_health == 1, "Silencing Shiva Version B must allow ping damage again")
	destroy_action.execute(ctx_b, [shiva_b])
	assert_true(shiva_b.current_health == 0, "Silencing Shiva Version B must allow DestroyAction again")

	# 4. Generic composability: non-Shiva unit using HIGH_ATK_COMBAT_ONLY + DESTROY_IMMUNE behaves identically
	var generic_unit := MockCard.new("GenericTank", true, 4, 4)
	test_board.place(generic_unit, 3, 0)
	effect_manager.register_unit(generic_unit)
	effect_manager.status_system.apply_status(generic_unit, GameConstants.StatusType.HIGH_ATK_COMBAT_ONLY)
	effect_manager.status_system.apply_status(generic_unit, GameConstants.StatusType.DESTROY_IMMUNE)
	var g_ping := effect_manager.damage_system.apply_effect_damage(strong_enemy, generic_unit, 4, ctx_b)
	destroy_action.execute(ctx_b, [generic_unit])
	assert_true(g_ping.prevented and generic_unit.current_health == 4, "Generic non-Shiva unit must benefit from HIGH_ATK_COMBAT_ONLY and DESTROY_IMMUNE")
	# Flipping face-down disables DESTROY_IMMUNE protection
	generic_unit.is_face_down = true
	destroy_action.execute(ctx_b, [generic_unit])
	assert_true(generic_unit.current_health == 0, "Face-down unit must not be protected by DESTROY_IMMUNE")

	test_board.cleanup()
	cleanup_units([weak_enemy, strong_enemy, set_enemy, shiva_control, shiva_a, shiva_b, generic_unit])


func test_atomic_tick_batching_cain_and_jarri_ticks() -> void:
	var test_board := MockBoard.new(4, 4)
	var effect_manager := EffectManager.new()
	effect_manager.game_board = test_board
	var compiler := CardScriptCompiler.new()

	var recorded_steps: Array[Dictionary] = []
	effect_manager.split_damage_step_handler = func(target_unit: BaseCard, damage_event: DamageEvent) -> void:
		recorded_steps.append({
			"target": str(target_unit.name),
			"dmg": damage_event.hp_damage_dealt + damage_event.absorbed_by_artifact,
			"dead": damage_event.target_died,
			"tick_id": damage_event.tick_id,
		})

	var cain_data: CardData = load("res://Shared/CardResources/Cain.tres") as CardData
	var cain := MockCard.new("Cain", true, cain_data.attack, cain_data.health)
	cain.initialize_from_card_data(cain_data)

	var p1_emp := MockCard.new("P1EmpTick", true, 1, 20, GameConstants.CardType.EMPEROR)
	var p2_emp := MockCard.new("P2EmpTick", false, 1, 20, GameConstants.CardType.EMPEROR)

	var jarri_data := CardData.new()
	jarri_data.id = "JarriTick"
	jarri_data.card_type = GameConstants.CardType.HERO
	jarri_data.attack = 1
	jarri_data.health = 5
	jarri_data.card_script = "on_death(ANY, UNIT, exclude(self)):\n    damage(all(ENEMY, EMPEROR), 1)\n"
	assert_true(compiler.compile_into_card(jarri_data.card_script, jarri_data, true).success, "Jarri tick watcher script must compile")
	var jarri := MockCard.new("JarriTick", true, 1, 5)
	jarri.initialize_from_card_data(jarri_data)

	var victim_one := MockCard.new("TickVictim1", false, 1, 1)
	var victim_two := MockCard.new("TickVictim2", false, 1, 1)
	var victim_three := MockCard.new("TickVictim3", false, 1, 1)

	test_board.place(cain, 0, 2)
	test_board.place(p1_emp, 0, 3)
	test_board.place(jarri, 1, 3)
	test_board.place(p2_emp, 3, 0)
	test_board.place(victim_one, 1, 1)
	test_board.place(victim_two, 2, 1)
	test_board.place(victim_three, 3, 1)

	for unit in [cain, p1_emp, jarri, p2_emp, victim_one, victim_two, victim_three]:
		effect_manager.register_unit(unit)

	# Move Cain -> hits all 4 enemy face-up units (3 victims + P2 emperor) in ONE atomic tick,
	# then Jarri fires 3 SEPARATE death-watcher pings (one per dead victim).
	effect_manager.notify_unit_moved(cain)

	var cain_aoe_steps: Array[Dictionary] = []
	var jarri_ping_steps: Array[Dictionary] = []
	for step in recorded_steps:
		if str(step["target"]) == str(p2_emp.name) and not bool(step["dead"]):
			if cain_aoe_steps.size() < 3:
				cain_aoe_steps.append(step)
			else:
				jarri_ping_steps.append(step)
		else:
			cain_aoe_steps.append(step)

	assert_true(cain_aoe_steps.size() == 4, "Cain move AoE must emit 4 steps (3 victims + P2 emp), got %d" % cain_aoe_steps.size())
	var aoe_tick_id: int = int(cain_aoe_steps[0]["tick_id"]) if not cain_aoe_steps.is_empty() else 0
	assert_true(aoe_tick_id > 0, "Cain move AoE tick_id must be > 0, got %d" % aoe_tick_id)
	for step in cain_aoe_steps:
		assert_true(int(step["tick_id"]) == aoe_tick_id, "All Cain AoE hits must share tick_id %d, got %d" % [aoe_tick_id, int(step["tick_id"])])

	assert_true(jarri_ping_steps.size() == 3, "Jarri must fire 3 separate death-watcher pings, got %d" % jarri_ping_steps.size())
	var seen_jarri_ticks: Dictionary = {}
	for step in jarri_ping_steps:
		var j_tick: int = int(step["tick_id"])
		assert_true(j_tick > 0 and j_tick != aoe_tick_id, "Jarri ping tick_id must differ from AoE tick_id %d, got %d" % [aoe_tick_id, j_tick])
		assert_true(not seen_jarri_ticks.has(j_tick), "Each Jarri ping must have a unique tick_id, duplicate %d" % j_tick)
		seen_jarri_ticks[j_tick] = true

	# Direct damage outside an atomic tick must remain unbatched (tick_id == 0).
	recorded_steps.clear()
	var solo_target := MockCard.new("SoloTickTarget", false, 1, 5)
	test_board.place(solo_target, 0, 0)
	effect_manager.register_unit(solo_target)
	effect_manager.damage_system.apply_effect_damage(cain, solo_target, 1, effect_manager.build_context(cain, GameConstants.EffectTrigger.ON_ACTIVATE))
	assert_true(recorded_steps.size() == 1 and int(recorded_steps[0]["tick_id"]) == 0, "Single ping outside atomic tick must keep tick_id == 0")

	test_board.cleanup()
	cleanup_units([cain, p1_emp, jarri, p2_emp, victim_one, victim_two, victim_three, solo_target])
