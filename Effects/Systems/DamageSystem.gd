class_name DamageSystem
extends RefCounted

## Single authoritative damage pipeline:
## Immunity/Dodge -> SacredShield -> Redirection -> Artifact Absorption -> HP Apply -> Post-Damage.

var status_system: StatusSystem = null
var effect_manager: Variant = null

# Optional registered redirection rule: Array of { "protector": BaseCard, "protected": BaseCard, "absorb_excess": bool }
var _redirection_rules: Array = []

# Optional minimum HP clamp rules: { unit: min_hp } (e.g., Indrajit keeps Emperor >= 1)
var _min_hp_clamps: Dictionary = {}


func add_redirection(protector: BaseCard, protected: BaseCard, absorb_excess: bool = true) -> void:
	_redirection_rules.append({
		"protector": protector,
		"protected": protected,
		"absorb_excess": absorb_excess,
	})


func clear_redirections_for(unit: BaseCard) -> void:
	_redirection_rules = _redirection_rules.filter(
		func(r): return is_instance_valid(r["protector"]) and r["protector"] != unit
	)


func set_min_hp_clamp(unit: BaseCard, min_hp: int) -> void:
	_min_hp_clamps[unit] = min_hp


func clear_min_hp_clamp(unit: BaseCard) -> void:
	_min_hp_clamps.erase(unit)


func apply_combat_damage(attacker: BaseCard, defender: BaseCard, amount: int, effect_context: EffectContext = null) -> DamageEvent:
	return _resolve_damage(attacker, defender, amount, true, false, effect_context)


func apply_effect_damage(source: BaseCard, target: BaseCard, amount: int, effect_context: EffectContext = null, is_reflected: bool = false) -> DamageEvent:
	return _resolve_damage(source, target, amount, false, is_reflected, effect_context)


func _resolve_damage(
	source: BaseCard,
	target: BaseCard,
	amount: int,
	is_combat: bool,
	is_reflected: bool,
	effect_context: EffectContext
) -> DamageEvent:
	var damage_event := DamageEvent.new()
	damage_event.source_card = source
	damage_event.target_card = target
	damage_event.original_target = target
	damage_event.amount = max(0, amount)
	damage_event.is_combat = is_combat
	damage_event.is_reflected = is_reflected

	if not is_instance_valid(target) or damage_event.amount <= 0 or target.current_health <= 0:
		damage_event.prevented = true
		damage_event.prevent_reason = "INVALID_OR_ZERO"
		return damage_event

	# 1. Pre-Damage Immunity & Sacred Shield
	if status_system != null:
		if status_system.has_status(target, GameConstants.StatusType.DAMAGE_IMMUNITY):
			damage_event.prevented = true
			damage_event.prevent_reason = "DAMAGE_IMMUNITY"
			return damage_event
		if status_system.has_status(target, GameConstants.StatusType.SACRED_SHIELD):
			status_system.remove_status(target, GameConstants.StatusType.SACRED_SHIELD, effect_context)
			damage_event.prevented = true
			damage_event.prevent_reason = "SACRED_SHIELD"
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
		var min_hp: int = _min_hp_clamps.get(actual_target, 0)
		var raw_next := pre_hp - remaining
		var clamped_next: int = max(min_hp, raw_next)
		damage_event.excess_damage = max(0, -raw_next)
		damage_event.hp_damage_dealt = max(0, pre_hp - clamped_next)
		actual_target.current_health = clamped_next
		actual_target._update_health_visual()
		actual_target.emit_signal("health_changed", clamped_next, pre_hp, actual_target)
		if actual_target.current_health <= 0:
			damage_event.target_died = true

	# 5. Wake Sleeping on hit & Post-Damage Triggers
	if status_system != null and (damage_event.hp_damage_dealt > 0 or damage_event.absorbed_by_artifact > 0):
		if status_system.wake_on_damage(actual_target, effect_context):
			damage_event.woke_from_sleep = true

	if effect_manager != null and effect_context != null:
		if damage_event.hp_damage_dealt > 0 or damage_event.absorbed_by_artifact > 0:
			effect_manager.notify_unit_damaged(actual_target, source, damage_event.hp_damage_dealt, effect_context)
		if damage_event.target_died:
			effect_manager.handle_unit_lethal(actual_target, effect_context)

	return damage_event
