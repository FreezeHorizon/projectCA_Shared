class_name DamageSystem
extends RefCounted

## Single authoritative damage pipeline:
## Immunity/Dodge -> SacredShield -> Redirection -> Artifact Absorption -> HP Apply -> Post-Damage.

var status_system: StatusSystem = null
var effect_manager: Variant = null

# Optional registered redirection rule: Array of { "protector": BaseCard, "protected": BaseCard, "absorb_excess": bool }
var _redirection_rules: Array = []

# Optional minimum HP clamp rules: { unit: { "min_hp": int, "source": BaseCard } } (e.g., Indrajit keeps Emperor >= 1)
var _min_hp_clamps: Dictionary = {}

# Optional continuous dodge aura rules: { source_unit: { "target": BaseCard, "chance": int } } (e.g., Vala +50% Emperor dodge, stacks additively)
var _dodge_auras: Dictionary = {}


func add_redirection(
	protector: BaseCard,
	protected: BaseCard,
	absorb_excess: bool = true,
	duration: int = GameConstants.EffectDuration.PERMANENT,
	owner_player_id: int = 0
) -> void:
	_redirection_rules.append({
		"protector": protector,
		"protected": protected,
		"absorb_excess": absorb_excess,
		"duration": duration,
		"owner_player_id": owner_player_id,
	})


func tick_turn_end(ending_player_id: int) -> void:
	_redirection_rules = _redirection_rules.filter(
		func(r):
			if not is_instance_valid(r["protector"]) or not is_instance_valid(r["protected"]):
				return false
			return not (int(r.get("duration", -1)) == GameConstants.EffectDuration.UNTIL_END_OF_TURN and int(r.get("owner_player_id", 0)) == ending_player_id)
	)


func tick_turn_start(starting_player_id: int) -> void:
	_redirection_rules = _redirection_rules.filter(
		func(r):
			if not is_instance_valid(r["protector"]) or not is_instance_valid(r["protected"]):
				return false
			return not (int(r.get("duration", -1)) == GameConstants.EffectDuration.UNTIL_NEXT_TURN and int(r.get("owner_player_id", 0)) == starting_player_id)
	)


func clear_redirections_for(unit: BaseCard) -> void:
	_redirection_rules = _redirection_rules.filter(
		func(r): return is_instance_valid(r["protector"]) and r["protector"] != unit
	)


func set_min_hp_clamp(unit: BaseCard, min_hp: int, source_card: BaseCard = null) -> void:
	_min_hp_clamps[unit] = {"min_hp": min_hp, "source": source_card}


func clear_min_hp_clamp(unit: BaseCard) -> void:
	_min_hp_clamps.erase(unit)


func get_min_hp_clamp(unit: BaseCard) -> int:
	var clamp_info: Variant = _min_hp_clamps.get(unit, null)
	if clamp_info is Dictionary:
		return int(clamp_info.get("min_hp", 0))
	return int(clamp_info) if clamp_info != null else 0


func clear_min_hp_clamps_from(source_card: BaseCard) -> void:
	for clamped_unit in _min_hp_clamps.keys():
		var info: Dictionary = _min_hp_clamps[clamped_unit]
		if info.get("source") == source_card:
			_min_hp_clamps.erase(clamped_unit)


func set_dodge_aura(source_unit: BaseCard, target_unit: BaseCard, chance: int) -> void:
	if not is_instance_valid(source_unit) or not is_instance_valid(target_unit):
		return
	_dodge_auras[source_unit] = {"target": target_unit, "chance": clampi(chance, 0, 100)}


func clear_dodge_auras_from(source_unit: BaseCard) -> void:
	_dodge_auras.erase(source_unit)


func get_dodge_aura_chance(target_unit: BaseCard) -> int:
	if not is_instance_valid(target_unit):
		return 0
	var total_chance := 0
	for source_key in _dodge_auras.keys():
		if not is_instance_valid(source_key):
			_dodge_auras.erase(source_key)
			continue
		var aura_info: Dictionary = _dodge_auras[source_key]
		if aura_info.get("target") == target_unit:
			total_chance += int(aura_info.get("chance", 0))
	return clampi(total_chance, 0, 100)


func apply_combat_damage(
	attacker: BaseCard,
	defender: BaseCard,
	amount: int,
	effect_context: EffectContext = null,
	is_retaliation: bool = false
) -> DamageEvent:
	return resolve_damage(attacker, defender, amount, true, false, effect_context, is_retaliation)


func apply_effect_damage(
	source: BaseCard,
	target: BaseCard,
	amount: int,
	effect_context: EffectContext = null,
	is_reflected: bool = false,
	revealed_from_face_down: bool = false
) -> DamageEvent:
	return resolve_damage(source, target, amount, false, is_reflected, effect_context, false, revealed_from_face_down)


func resolve_damage(
	source: BaseCard,
	target: BaseCard,
	amount: int,
	is_combat: bool,
	is_reflected: bool,
	effect_context: EffectContext,
	is_retaliation: bool = false,
	revealed_from_face_down: bool = false
) -> DamageEvent:
	var damage_event := DamageEvent.new()
	damage_event.source_card = source
	damage_event.target_card = target
	damage_event.original_target = target
	damage_event.amount = max(0, amount)
	damage_event.is_combat = is_combat
	damage_event.is_reflected = is_reflected
	damage_event.revealed_from_face_down = revealed_from_face_down
	if effect_manager != null and effect_manager.has_method("get_current_tick_id"):
		damage_event.tick_id = int(effect_manager.get_current_tick_id())

	if not is_instance_valid(target) or damage_event.amount <= 0 or target.current_health <= 0:
		damage_event.prevented = true
		damage_event.prevent_reason = "INVALID_OR_ZERO"
		if revealed_from_face_down and not is_combat and is_instance_valid(target) and effect_manager != null and effect_manager.has_method("notify_split_damage_step"):
			effect_manager.notify_split_damage_step(target, damage_event)
		return damage_event

	if is_instance_valid(source) and status_system != null and status_system.has_status(source, GameConstants.StatusType.CRIPPLED):
		damage_event.amount = 0
		damage_event.prevented = true
		damage_event.prevent_reason = "CRIPPLED"
		return damage_event

	# 1. Pre-Damage Immunity (with optional % dodge chance), Continuous Dodge Auras, & Sacred Shield
	if status_system != null:
		if status_system.has_status(target, GameConstants.StatusType.DAMAGE_IMMUNITY):
			var immunity_chance: int = status_system.get_status_magnitude(target, GameConstants.StatusType.DAMAGE_IMMUNITY, 100)
			if immunity_chance >= 100 or (randi() % 100) < immunity_chance:
				damage_event.prevented = true
				damage_event.prevent_reason = "DAMAGE_IMMUNITY"
				return damage_event
	var dodge_aura_chance := get_dodge_aura_chance(target)
	if dodge_aura_chance > 0:
		if dodge_aura_chance >= 100 or (randi() % 100) < dodge_aura_chance:
			damage_event.prevented = true
			damage_event.prevent_reason = "DODGE_AURA"
			return damage_event
	if status_system != null and not target.is_face_down and status_system.has_status(target, GameConstants.StatusType.HIGH_ATK_COMBAT_ONLY):
		var attacker_valid := (
			is_combat
			and is_instance_valid(source)
			and not source.is_face_down
			and source.current_attack >= target.current_attack
		)
		if not attacker_valid:
			damage_event.prevented = true
			damage_event.prevent_reason = "HIGH_ATK_COMBAT_ONLY"
			if not is_combat and effect_manager != null and effect_manager.has_method("notify_split_damage_step"):
				effect_manager.notify_split_damage_step(target, damage_event)
			return damage_event
	if status_system != null:
		var ignores_shield := is_instance_valid(source) and status_system.has_status(source, GameConstants.StatusType.IGNORE_SACRED_SHIELD)
		if not ignores_shield and not target.is_face_down and status_system.has_status(target, GameConstants.StatusType.SACRED_SHIELD):
			status_system.remove_status(target, GameConstants.StatusType.SACRED_SHIELD, effect_context)
			damage_event.prevented = true
			damage_event.prevent_reason = "SACRED_SHIELD"
			if not is_combat and effect_manager != null and effect_manager.has_method("notify_split_damage_step"):
				effect_manager.notify_split_damage_step(target, damage_event)
			return damage_event

	# 1b. Pre-Damage Script Interceptor (e.g., Shiva low-ATK immunity applies to unit combat attacks, not Spell/Battlecry pings)
	if is_combat and effect_manager != null and effect_manager.has_method("check_before_damaged_negated"):
		if effect_manager.check_before_damaged_negated(target, source, damage_event.amount, effect_context, is_retaliation):
			damage_event.prevented = true
			damage_event.prevent_reason = "ON_BEFORE_DAMAGED"
			return damage_event

	# 2. Damage Redirection (e.g., Preta / Bali)
	var actual_target: BaseCard = target
	for rule in _redirection_rules:
		var protector: BaseCard = rule["protector"]
		var protected: BaseCard = rule["protected"]
		if protected == target and is_instance_valid(protector) and protector.current_health > 0:
			actual_target = protector
			damage_event.redirected_to = protector
			break
	damage_event.target_card = actual_target

	# 3. Artifact Shield Absorption (absorbs before unit HP; does not detach at 0 HP)
	var remaining := damage_event.amount
	if actual_target.equipped_artifact != null and actual_target.equipped_artifact.bonus_health > 0:
		var absorbed: int = min(remaining, actual_target.equipped_artifact.bonus_health)
		actual_target.equipped_artifact.bonus_health -= absorbed
		remaining -= absorbed
		damage_event.absorbed_by_artifact = absorbed

	# 4. Apply HP Damage (respecting min HP clamp such as Indrajit)
	if remaining > 0:
		var pre_hp := actual_target.current_health
		var clamp_info: Variant = _min_hp_clamps.get(actual_target, null)
		var min_hp: int = int(clamp_info.get("min_hp", 0)) if clamp_info is Dictionary else int(clamp_info if clamp_info != null else 0)
		var raw_next := pre_hp - remaining
		var clamped_next: int = max(min_hp, raw_next)
		damage_event.excess_damage = max(0, -raw_next)
		damage_event.hp_damage_dealt = max(0, pre_hp - clamped_next)
		actual_target.current_health = clamped_next
		actual_target._update_health_visual()
		actual_target.emit_signal("health_changed", clamped_next, pre_hp, actual_target)
		if actual_target.current_health <= 0:
			damage_event.target_died = true

	# 4b. Notify live Clients of non-combat effect/ping damage BEFORE post-damage triggers/reflections
	# so ping VFX & floating numbers always play in exact causal order (Irad, Dasa, spells, thorns, reflect).
	if not is_combat and (damage_event.hp_damage_dealt > 0 or damage_event.absorbed_by_artifact > 0):
		if effect_manager != null and effect_manager.has_method("notify_split_damage_step"):
			effect_manager.notify_split_damage_step(actual_target, damage_event)

	# 5. Wake Slumber on hit & Post-Damage Triggers
	if status_system != null and (damage_event.hp_damage_dealt > 0 or damage_event.absorbed_by_artifact > 0):
		if status_system.wake_on_damage(actual_target, effect_context):
			damage_event.woke_from_sleep = true

	if effect_manager != null and effect_context != null:
		if damage_event.hp_damage_dealt > 0 or damage_event.absorbed_by_artifact > 0:
			effect_manager.notify_unit_damaged(actual_target, source, damage_event.hp_damage_dealt, effect_context, is_combat, is_retaliation)
		if is_combat and damage_event.excess_damage > 0 and is_instance_valid(source):
			effect_manager.notify_excess_damage(source, actual_target, damage_event.excess_damage)
		if damage_event.target_died:
			effect_manager.record_unit_lethal(actual_target, effect_context, source)

	# 6. Damage Reflection (non-artifact timed/permanent REFLECT_DAMAGE status, e.g. Danava)
	var total_damage_taken := damage_event.hp_damage_dealt + damage_event.absorbed_by_artifact
	if (
		not is_reflected
		and total_damage_taken > 0
		and status_system != null
		and status_system.has_status(actual_target, GameConstants.StatusType.REFLECT_DAMAGE)
		and is_instance_valid(source)
		and source != actual_target
		and source.current_health > 0
	):
		apply_effect_damage(actual_target, source, total_damage_taken, effect_context, true)

	return damage_event
