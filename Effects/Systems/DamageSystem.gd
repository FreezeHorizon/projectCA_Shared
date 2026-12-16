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


func apply_combat_damage(attacker: BaseCard, defender: BaseCard, amount: int, ctx: EffectContext = null) -> DamageEvent:
	return _resolve_damage(attacker, defender, amount, true, false, ctx)


func apply_effect_damage(source: BaseCard, target: BaseCard, amount: int, ctx: EffectContext = null, is_reflected: bool = false) -> DamageEvent:
	return _resolve_damage(source, target, amount, false, is_reflected, ctx)


func _resolve_damage(
	source: BaseCard,
	target: BaseCard,
	amount: int,
	is_combat: bool,
	is_reflected: bool,
	ctx: EffectContext
) -> DamageEvent:
	var evt := DamageEvent.new()
	evt.source_card = source
	evt.target_card = target
	evt.original_target = target
	evt.amount = max(0, amount)
	evt.is_combat = is_combat
	evt.is_reflected = is_reflected

	if not is_instance_valid(target) or evt.amount <= 0 or target.current_health <= 0:
		evt.prevented = true
		evt.prevent_reason = "INVALID_OR_ZERO"
		return evt

	# 1. Pre-Damage Immunity & Sacred Shield
	if status_system != null:
		if status_system.has_status(target, GameConstants.StatusType.DAMAGE_IMMUNITY):
			evt.prevented = true
			evt.prevent_reason = "DAMAGE_IMMUNITY"
			return evt
		if status_system.has_status(target, GameConstants.StatusType.SACRED_SHIELD):
			status_system.remove_status(target, GameConstants.StatusType.SACRED_SHIELD, ctx)
			evt.prevented = true
			evt.prevent_reason = "SACRED_SHIELD"
			return evt

	# 2. Damage Redirection (e.g., Preta / Bali)
	var actual_target: BaseCard = target
	for rule in _redirection_rules:
		var protector: BaseCard = rule["protector"]
		var protected: BaseCard = rule["protected"]
		if protected == target and is_instance_valid(protector) and protector.current_health > 0:
			actual_target = protector
			evt.redirected_to = protector
			break
	evt.target_card = actual_target

	# 3. Artifact Shield Absorption (absorbs before unit HP; does not detach at 0 HP)
	var remaining := evt.amount
	if actual_target.equipped_artifact != null and actual_target.equipped_artifact.bonus_health > 0:
		var absorbed: int = min(remaining, actual_target.equipped_artifact.bonus_health)
		actual_target.equipped_artifact.bonus_health -= absorbed
		remaining -= absorbed
		evt.absorbed_by_artifact = absorbed

	# 4. Apply HP Damage (respecting min HP clamp such as Indrajit)
	if remaining > 0:
		var pre_hp := actual_target.current_health
		var min_hp: int = _min_hp_clamps.get(actual_target, 0)
		var raw_next := pre_hp - remaining
		var clamped_next: int = max(min_hp, raw_next)
		evt.excess_damage = max(0, -raw_next)
		evt.hp_damage_dealt = max(0, pre_hp - clamped_next)
		actual_target.current_health = clamped_next
		actual_target._update_health_visual()
		actual_target.emit_signal("health_changed", clamped_next, pre_hp, actual_target)
		if actual_target.current_health <= 0:
			evt.target_died = true

	# 5. Wake Sleeping on hit & Post-Damage Triggers
	if status_system != null and (evt.hp_damage_dealt > 0 or evt.absorbed_by_artifact > 0):
		if status_system.wake_on_damage(actual_target, ctx):
			evt.woke_from_sleep = true

	if effect_manager != null and ctx != null:
		if evt.hp_damage_dealt > 0 or evt.absorbed_by_artifact > 0:
			effect_manager.notify_unit_damaged(actual_target, source, evt.hp_damage_dealt, ctx)
		if evt.target_died:
			effect_manager.handle_unit_lethal(actual_target, ctx)

	return evt
