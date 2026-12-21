class_name CardScriptDecompiler
extends RefCounted

## Converts a CardData Resource (innate keywords + CardEffects) into Python-like Card Script text.


func decompile(card_data: CardData) -> String:
	if card_data == null:
		return ""
	var lines: Array[String] = []

	var has_innate := (
		not card_data.innate_statuses.is_empty()
		or card_data.move_range != 1
		or card_data.attack_range != 1
		or not card_data.can_retaliate
	)
	if has_innate:
		lines.append("innate:")
		if not card_data.innate_statuses.is_empty():
			var kw_names: Array[String] = []
			for st in card_data.innate_statuses:
				kw_names.append(str(GameConstants.StatusType.find_key(st)))
			lines.append("    keywords = [%s]" % ", ".join(kw_names))
		if card_data.move_range != 1:
			lines.append("    move_range = %d" % card_data.move_range)
		if card_data.attack_range != 1:
			lines.append("    attack_range = %d" % card_data.attack_range)
		if not card_data.can_retaliate:
			lines.append("    can_retaliate = false")
		lines.append("")

	for card_effect in card_data.effects:
		if card_effect == null:
			continue
		if not card_effect.actions.is_empty() and card_effect.actions[0] is ScriptedEffectAction:
			var scripted := card_effect.actions[0] as ScriptedEffectAction
			if not scripted.source_script.strip_edges().is_empty():
				return scripted.source_script

		var header := trigger_to_header(card_effect.trigger)
		lines.append("%s:" % header)
		var selector := card_effect.target_selector as BoardTargetSelector
		if selector != null:
			lines.append("    targets = %s" % selector_to_call(selector))
		else:
			lines.append("    targets = [self]")

		for act in card_effect.actions:
			if act != null:
				lines.append("    %s" % action_to_call(act))
		lines.append("")

	return "\n".join(lines).strip_edges()


func trigger_to_header(trigger: GameConstants.EffectTrigger) -> String:
	match trigger:
		GameConstants.EffectTrigger.ON_ENTER: return "on_enter(self)"
		GameConstants.EffectTrigger.ON_FACE_UP_ENTRY: return "on_face_up_entry(self)"
		GameConstants.EffectTrigger.ON_ACTIVE_FLIP: return "on_active_flip(self)"
		GameConstants.EffectTrigger.ON_PASSIVE_FLIP: return "on_passive_flip(self)"
		GameConstants.EffectTrigger.ON_DRAWN: return "on_drawn(self)"
		GameConstants.EffectTrigger.ON_RETURN_TO_HAND: return "on_return_to_hand(self)"
		GameConstants.EffectTrigger.ON_BANISHED: return "on_banished(self)"
		GameConstants.EffectTrigger.ON_FLIP_UP: return "on_flip_up(self)"
		GameConstants.EffectTrigger.ON_DEATH: return "on_death(self)"
		GameConstants.EffectTrigger.ON_ATTACK: return "on_attack(self)"
		GameConstants.EffectTrigger.ON_ATTACKED: return "on_attacked(self)"
		GameConstants.EffectTrigger.ON_KILL: return "on_kill(self)"
		GameConstants.EffectTrigger.ON_ALLY_EXCESS_DAMAGE: return "on_ally_excess_damage(ALLY, UNIT)"
		GameConstants.EffectTrigger.ON_DAMAGED: return "on_damaged(self)"
		GameConstants.EffectTrigger.ON_BEFORE_DAMAGED: return "on_before_damaged(self)"
		GameConstants.EffectTrigger.ON_RETALIATE: return "on_retaliate(self)"
		GameConstants.EffectTrigger.CONTINUOUS: return "continuous(self)"
		GameConstants.EffectTrigger.ON_ACTIVATE: return "on_activate()"
		GameConstants.EffectTrigger.PLAYER_ACTIVATION: return "on_player_skill()"
		GameConstants.EffectTrigger.ON_START_TURN: return "on_turn_start(ally_turn)"
		GameConstants.EffectTrigger.ON_END_TURN: return "on_turn_end(ally_turn)"
		GameConstants.EffectTrigger.ON_EQUIP: return "on_equip(self)"
		GameConstants.EffectTrigger.ON_STATUS_APPLIED: return "on_status_applied(self)"
		GameConstants.EffectTrigger.ON_STATUS_LOST: return "on_status_lost(self)"
		_: return "on_enter(self)"


func selector_to_call(selector: BoardTargetSelector) -> String:
	var tags: Array[String] = []
	if selector.team != GameConstants.TargetTeam.ANY and selector.team != GameConstants.TargetTeam.SELF:
		tags.append(str(GameConstants.TargetTeam.find_key(selector.team)))
	if selector.target_type != GameConstants.TargetType.ANY_UNIT and selector.target_type != GameConstants.TargetType.SELF:
		tags.append(str(GameConstants.TargetType.find_key(selector.target_type)))
	if selector.state_filter != GameConstants.TargetState.ANY:
		tags.append(str(GameConstants.TargetState.find_key(selector.state_filter)))
	if selector.exclude_self:
		tags.append("exclude(self)")
	if not selector.required_card_name.is_empty():
		tags.append("name=\"%s\"" % selector.required_card_name)
	var tag_str := ", ".join(tags) if not tags.is_empty() else "ANY"

	match selector.selection_mode:
		GameConstants.TargetSelection.SELF: return "all(self)"
		GameConstants.TargetSelection.SELECTED:
			return "select_n(%d, %s)" % [selector.target_count, tag_str] if selector.target_count > 1 else "select_one(%s)" % tag_str
		GameConstants.TargetSelection.RANDOM:
			return "random_n(%d, %s)" % [selector.target_count, tag_str] if selector.target_count > 1 else "random_one(%s)" % tag_str
		GameConstants.TargetSelection.ADJACENT:
			return "adjacent(%s)" % tag_str
		GameConstants.TargetSelection.AROUND_1_TILE:
			return "around(1, %s)" % tag_str
		_:
			return "all(%s)" % tag_str


func action_to_call(act: EffectAction) -> String:
	if act is DamageAction:
		var amt := (act as DamageAction).amount
		var val_str := str((amt as FixedValue).amount) if amt is FixedValue else "1"
		return "damage(targets, %s)" % val_str
	if act is HealAction:
		var amt := (act as HealAction).amount
		var val_str := str((amt as FixedValue).amount) if amt is FixedValue else "1"
		return "heal(targets, %s)" % val_str
	if act is ModifyStatsAction:
		var mod := act as ModifyStatsAction
		var atk_v := (mod.atk_delta as FixedValue).amount if mod.atk_delta is FixedValue else 1
		var hp_v := (mod.hp_delta as FixedValue).amount if mod.hp_delta is FixedValue else 1
		return "buff(targets, atk=%d, hp=%d)" % [atk_v, hp_v]
	if act is ApplyStatusAction:
		var st := act as ApplyStatusAction
		if st.use_lp_queue:
			return "apply_lp_curse(targets, %d, %s)" % [st.lp_queue_offset, "true" if st.advance_lp_queue else "false"]
		return "apply_status(targets, %s)" % str(GameConstants.StatusType.find_key(st.status_type))
	if act is RemoveStatusAction:
		var rem := act as RemoveStatusAction
		return "remove_status(targets, %s)" % str(GameConstants.StatusType.find_key(rem.status_type))
	if act is DestroyAction:
		return "destroy(targets)"
	if act is SummonUnitAction:
		var sum := act as SummonUnitAction
		return "summon(\"%s\", count=%d)" % [sum.token_id, sum.summon_count]
	if act is TransformCardAction:
		var transform_action := act as TransformCardAction
		return "transform(targets, \"%s\", atk=%d, hp=%d)" % [transform_action.new_name, transform_action.new_attack, transform_action.new_health]
	if act is ForceAttackAction:
		var fa := act as ForceAttackAction
		return "force_attack(targets, %s)" % ("self" if fa.attack_self else "source")
	if act is RefreshActionsAction:
		return "refresh_actions(targets)"
	if act is ReplayEffectAction:
		return "replay(LAST_HERO_BATTLECRY)"
	return "# custom action"
