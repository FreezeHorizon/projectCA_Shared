class_name ApplyStatusAction
extends EffectAction

@export var status_type: GameConstants.StatusType = GameConstants.StatusType.NONE
@export var use_lp_queue: bool = false
@export var lp_queue_offset: int = 0
@export var advance_lp_queue: bool = true
@export var duration_mode: GameConstants.EffectDuration = GameConstants.EffectDuration.PERMANENT
@export var force_permanent: bool = false
@export var custom_turns: int = 3
@export var magnitude: int = 1


func execute(effect_context: EffectContext, targets: Array) -> void:
	if effect_context.status_system == null:
		return
	var effective_duration := int(duration_mode)
	var is_timed_debuff := use_lp_queue or (StatusSystem.is_debuff(status_type) and status_type != GameConstants.StatusType.SILENCED)
	if duration_mode == GameConstants.EffectDuration.CUSTOM_TURNS:
		effective_duration = max(1, custom_turns)
	elif is_timed_debuff and duration_mode == GameConstants.EffectDuration.PERMANENT and not force_permanent:
		effective_duration = int(GameConstants.EffectDuration.UNTIL_NEXT_TURN)

	var applied_any := false
	for target in targets:
		var unit := target as BaseCard
		if not is_instance_valid(unit):
			continue
		var chosen := status_type
		if use_lp_queue:
			chosen = effect_context.status_system.peek_lp_queue(effect_context.owner_player_id, lp_queue_offset)
		if chosen == GameConstants.StatusType.NONE:
			continue
		if effect_context.status_system.apply_status(unit, chosen, effective_duration, magnitude, effect_context):
			applied_any = true

	if use_lp_queue and advance_lp_queue and applied_any:
		effect_context.status_system.advance_lp_queue(effect_context.owner_player_id)
