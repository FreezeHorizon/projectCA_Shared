class_name BotCardTagger
extends RefCounted

## Data-driven card role, tag, and tactical-value extractor for ProjectCA Bot AI.
## Derives compact bitmask tags and numeric estimates directly from CardData stats,
## innate statuses, ArtifactData, compiled CardEffects, and card_script DSL source
## without per-card hardcoding — scaling cleanly to ~700 cards and future factions.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const CardCatalogScript := preload("res://Shared/Effects/CardCatalog.gd")

# --- Combat & Positioning Bitmask Tags ---
const TAG_CHARGE: int = 1 << 0
const TAG_MULTI_ATTACK: int = 1 << 1
const TAG_RANGED: int = 1 << 2
const TAG_HIGH_MOBILITY: int = 1 << 3
const TAG_TAUNT: int = 1 << 4
const TAG_SACRED_SHIELD: int = 1 << 5
const TAG_DEFENDER: int = 1 << 6
const TAG_FRONTLINE: int = 1 << 7
const TAG_BACKLINE_ENGINE: int = 1 << 8
const TAG_FACE_BURN: int = 1 << 9

# --- Buff, Burst & Combo Bitmask Tags ---
const TAG_BUFF_ATTACK: int = 1 << 10
const TAG_BUFF_HEALTH: int = 1 << 11
const TAG_EMPEROR_BUFF: int = 1 << 12
const TAG_REFRESH_ACTIONS: int = 1 << 13
const TAG_SELF_DAMAGE: int = 1 << 14
const TAG_REFLECT_OTK: int = 1 << 15

# --- Removal, Control & Disruption Bitmask Tags ---
const TAG_HARD_REMOVAL: int = 1 << 16
const TAG_DAMAGE_REMOVAL: int = 1 << 17
const TAG_AOE_CLEAR: int = 1 << 18
const TAG_CURSE_SYNERGY: int = 1 << 19
const TAG_CURSE_BENEFIT: int = 1 << 20
const TAG_DISRUPTION: int = 1 << 21

# --- Value, Summon & Archetype Bitmask Tags ---
const TAG_DRAW: int = 1 << 22
const TAG_HEAL: int = 1 << 23
const TAG_AP_RAMP: int = 1 << 24
const TAG_SUMMON_TOKEN: int = 1 << 25
const TAG_TOKEN_BUFF: int = 1 << 26
const TAG_DEATHRATTLE: int = 1 << 27
const TAG_BATTLECRY: int = 1 << 28
const TAG_AMBUSH_FLIP: int = 1 << 29
const TAG_TRAP_OR_SNARE: int = 1 << 30
const TAG_ARTIFACT: int = 1 << 31
const TAG_TIMED_PLOY: int = 1 << 32
const TAG_ENGINE: int = 1 << 33
const TAG_HIGH_VALUE_BATTLECRY: int = 1 << 34
const TAG_NON_BATTLECRY_BOSS: int = 1 << 35
const TAG_MULLIGAN_KEEP_EARLY: int = 1 << 36
const TAG_MULLIGAN_RETURN: int = 1 << 37
const TAG_EMPEROR_SKILL_SLOT_SUMMON: int = 1 << 38
const TAG_INVISIBILITY: int = 1 << 39
const TAG_DECK_SHUFFLE: int = 1 << 40

## Static memoization cache: card_id (String) -> profile Dictionary.
## Keeps repeated tagging O(1) on constrained hardware across ~700 cards.
static var cached_profiles: Dictionary = {}


static func clear_cache() -> void:
	cached_profiles.clear()


static func has_tag(profile: Dictionary, tag_bit: int) -> bool:
	return (int(profile.get("tags", 0)) & tag_bit) != 0


static func get_profile_by_id(card_id: String) -> Dictionary:
	var clean_id: String = card_id.strip_edges()
	if clean_id.is_empty():
		return build_empty_profile("")
	if cached_profiles.has(clean_id):
		return cached_profiles[clean_id]
	var card_data: CardData = CardCatalogScript.find_card_template(clean_id)
	if card_data == null:
		return build_empty_profile(clean_id)
	return get_profile(card_data)


static func get_profile(card_data: CardData) -> Dictionary:
	if card_data == null:
		return build_empty_profile("")
	var cache_key: String = card_data.id.strip_edges()
	if not cache_key.is_empty() and cached_profiles.has(cache_key):
		return cached_profiles[cache_key]
	var profile: Dictionary = extract_profile(card_data)
	if not cache_key.is_empty():
		cached_profiles[cache_key] = profile
	return profile


static func build_empty_profile(card_id: String) -> Dictionary:
	return {
		"card_id": card_id,
		"card_type": int(GameConstantsScript.CardType.HERO),
		"faction": int(GameConstantsScript.Faction.NEUTRAL),
		"ap_cost": 0,
		"attack": 0,
		"health": 0,
		"tags": 0,
		"threat_bonus": 0.0,
		"burst_damage": 0,
		"buff_attack": 0,
		"buff_health": 0,
		"damage_amount": 0,
		"heal_amount": 0,
		"draw_amount": 0,
		"summon_id": "",
		"summon_count": 0,
		"ap_gain": 0,
		"target_team": "none",
		"target_scope": "none",
		"can_target_emperor": false,
		"is_board_buff": false,
		"is_temporary_buff": false,
		"is_set_hp_low": false,
		"is_force_attack": false,
		"is_grant_deathrattle": false,
		"is_ally_sacrifice": false,
		"is_transform_ally": false,
		"transform_target_id": "",
		"emperor_skill_kind": "none",
		"emperor_skill_summon_id": "",
	}


static func extract_profile(card_data: CardData) -> Dictionary:
	var tags: int = 0
	var script_text: String = card_data.card_script
	var script_lower: String = script_text.to_lower()
	var card_type_val: int = int(card_data.card_type)
	var is_hero: bool = card_type_val == int(GameConstantsScript.CardType.HERO)
	var is_emperor: bool = card_type_val == int(GameConstantsScript.CardType.EMPEROR)
	var is_ploy: bool = card_type_val == int(GameConstantsScript.CardType.PLOY)
	var is_artifact: bool = card_type_val == int(GameConstantsScript.CardType.ARTIFACT)
	var is_spell: bool = card_type_val == int(GameConstantsScript.CardType.SPELL)

	# 1. Innate statuses & base stats
	for raw_status in card_data.innate_statuses:
		var status_val: int = int(raw_status)
		match status_val:
			int(GameConstantsScript.StatusType.CHARGE):
				tags |= TAG_CHARGE
			int(GameConstantsScript.StatusType.TAUNT):
				tags |= TAG_TAUNT | TAG_DEFENDER | TAG_FRONTLINE
			int(GameConstantsScript.StatusType.SACRED_SHIELD):
				tags |= TAG_SACRED_SHIELD
			int(GameConstantsScript.StatusType.REFLECT_DAMAGE):
				tags |= TAG_REFLECT_OTK | TAG_DEFENDER
			int(GameConstantsScript.StatusType.INVISIBILITY):
				tags |= TAG_INVISIBILITY

	if card_data.attacks_per_turn >= 2:
		tags |= TAG_MULTI_ATTACK
	if card_data.attack_range >= 2:
		tags |= TAG_RANGED
	if card_data.move_range >= 2:
		tags |= TAG_HIGH_MOBILITY
	if is_artifact:
		tags |= TAG_ARTIFACT
	if is_ploy:
		if card_data.ploy_subtype in [
			GameConstantsScript.PloySubtype.TRAP,
			GameConstantsScript.PloySubtype.SNARE,
			GameConstantsScript.PloySubtype.SWITCH,
		]:
			tags |= TAG_TRAP_OR_SNARE
		elif card_data.ploy_subtype == GameConstantsScript.PloySubtype.PLOY_UNIT:
			tags |= TAG_TIMED_PLOY

	# 2. ArtifactData stat extraction
	var buff_attack: int = 0
	var buff_health: int = 0
	if card_data.artifact_data != null:
		var art_data: ArtifactData = card_data.artifact_data
		if art_data.bonus_attack > 0:
			buff_attack = maxi(buff_attack, art_data.bonus_attack)
			tags |= TAG_BUFF_ATTACK
		if art_data.bonus_health > 0:
			buff_health = maxi(buff_health, art_data.bonus_health)
			tags |= TAG_BUFF_HEALTH
		if art_data.bonus_attacks_per_turn > 0:
			tags |= TAG_MULTI_ATTACK
		if card_data.emperor_only or art_data.allowed_target_type == GameConstantsScript.TargetType.EMPEROR:
			tags |= TAG_EMPEROR_BUFF

	# 3. Compiled CardEffect triggers
	var has_enter_trigger: bool = false
	var has_passive_engine_trigger: bool = false
	var has_player_skill_trigger: bool = false
	for card_effect in card_data.effects:
		if card_effect == null:
			continue
		match int(card_effect.trigger):
			int(GameConstantsScript.EffectTrigger.ON_ENTER), int(GameConstantsScript.EffectTrigger.ON_FACE_UP_ENTRY):
				has_enter_trigger = true
				tags |= TAG_BATTLECRY
			int(GameConstantsScript.EffectTrigger.ON_DEATH):
				tags |= TAG_DEATHRATTLE
			int(GameConstantsScript.EffectTrigger.ON_ACTIVE_FLIP), int(GameConstantsScript.EffectTrigger.ON_FLIP_UP):
				tags |= TAG_AMBUSH_FLIP
			int(GameConstantsScript.EffectTrigger.ON_PASSIVE_FLIP), int(GameConstantsScript.EffectTrigger.ON_SLOT_OCCUPIED):
				tags |= TAG_TRAP_OR_SNARE
			int(GameConstantsScript.EffectTrigger.CONTINUOUS), int(GameConstantsScript.EffectTrigger.ON_START_TURN), int(GameConstantsScript.EffectTrigger.ON_END_TURN):
				has_passive_engine_trigger = true
				tags |= TAG_ENGINE
			int(GameConstantsScript.EffectTrigger.ON_KILL), int(GameConstantsScript.EffectTrigger.ON_MOVE), int(GameConstantsScript.EffectTrigger.ON_ALLY_EXCESS_DAMAGE):
				has_passive_engine_trigger = true
				tags |= TAG_ENGINE
			int(GameConstantsScript.EffectTrigger.PLAYER_ACTIVATION):
				has_player_skill_trigger = true

	# 4. Card script DSL inspection (lightweight substring + targeted numeric scans)
	if not script_text.is_empty():
		# Detect script-defined triggers directly (card_data.effects may not be compiled yet on raw .tres templates)
		if script_lower.contains("on_enter(") or script_lower.contains("on_face_up_entry("):
			has_enter_trigger = true
			tags |= TAG_BATTLECRY
		if script_lower.contains("on_death(self"):
			tags |= TAG_DEATHRATTLE
		if script_lower.contains("on_active_flip(") or script_lower.contains("on_flip_up("):
			tags |= TAG_AMBUSH_FLIP
		if script_lower.contains("on_player_skill("):
			has_player_skill_trigger = true
		if (
			script_lower.contains("on_turn_end(")
			or script_lower.contains("on_turn_start(")
			or script_lower.contains("on_status_applied(self)")
			or script_lower.contains("on_kill(")
			or script_lower.contains("on_move(")
			or script_lower.contains("cost_aura(")
		):
			has_passive_engine_trigger = true
			tags |= TAG_ENGINE
		if script_lower.contains("on_attacked("):
			tags |= TAG_TRAP_OR_SNARE | TAG_DEFENDER
		# Detect watcher triggers (e.g. on_damaged(ALLY, ...), on_death(ALLY, ...), on_status_lost(ALLY, ...))
		if contains_watcher_header(script_lower):
			has_passive_engine_trigger = true
			tags |= TAG_ENGINE

		# Keywords granted via script
		if script_text.contains("CHARGE"):
			tags |= TAG_CHARGE
		if script_text.contains("TAUNT"):
			tags |= TAG_TAUNT | TAG_DEFENDER
		if script_text.contains("SACRED_SHIELD"):
			tags |= TAG_SACRED_SHIELD
		if script_text.contains("REFLECT_DAMAGE"):
			tags |= TAG_REFLECT_OTK
		if script_text.contains("INVISIBILITY"):
			tags |= TAG_INVISIBILITY
		if script_lower.contains("on_before_damaged(") or script_lower.contains("clamp_hp("):
			has_passive_engine_trigger = true
			tags |= TAG_ENGINE

		# Buffs (including dynamic-variable buffs like `buff(t, atk=n, hp=n)` on 100 Evils)
		var script_buff_stats: Vector2i = extract_max_buff_values(script_text)
		if script_buff_stats.x > 0:
			buff_attack = maxi(buff_attack, script_buff_stats.x)
			tags |= TAG_BUFF_ATTACK
		if script_buff_stats.y > 0:
			buff_health = maxi(buff_health, script_buff_stats.y)
			tags |= TAG_BUFF_HEALTH
		if contains_call(script_lower, "buff("):
			if script_lower.contains("atk="):
				tags |= TAG_BUFF_ATTACK
			if script_lower.contains("hp="):
				tags |= TAG_BUFF_HEALTH
		if script_lower.contains("buff_card_permanent("):
			tags |= TAG_TOKEN_BUFF | TAG_BUFF_ATTACK | TAG_BUFF_HEALTH
			var perm_stats: Vector2i = extract_named_atk_hp(script_text, "buff_card_permanent(")
			buff_attack = maxi(buff_attack, perm_stats.x)
			buff_health = maxi(buff_health, perm_stats.y)
		if script_lower.contains("buff(allied_emperor") or script_lower.contains("equip_artifact(allied_emperor"):
			tags |= TAG_EMPEROR_BUFF
		if script_lower.contains("refresh_actions("):
			tags |= TAG_REFRESH_ACTIONS

		# Damage, removal & AoE (exclude ally-transform effects like Monster Ball / Nure Onna from enemy hard removal)
		var has_damage_call: bool = contains_call(script_lower, "damage(") or contains_call(script_lower, "split_damage(")
		var is_ally_transform_script: bool = contains_call(script_lower, "transform(") and (
			script_lower.contains("all(ally")
			or script_lower.contains("select_one(ally")
			or script_lower.contains("random_one(ally")
		)
		var has_hard_removal_call: bool = contains_call(script_lower, "destroy(") or contains_call(script_lower, "banish(") or (contains_call(script_lower, "transform(") and not is_ally_transform_script)
		var has_aoe_query: bool = (
			script_lower.contains("all(")
			or script_lower.contains("around(")
			or script_lower.contains("within(")
			or script_lower.contains("adjacent(")
			or script_lower.contains("diagonal(")
		)
		if has_hard_removal_call:
			tags |= TAG_HARD_REMOVAL
		if has_damage_call:
			tags |= TAG_DAMAGE_REMOVAL
		if has_aoe_query and (has_damage_call or has_hard_removal_call or script_lower.contains("set_face_down(")):
			tags |= TAG_AOE_CLEAR

		# Face burn detection (damage targeting enemy_emperor or any enemy unit/emperor on enter/activate)
		if has_damage_call and (is_spell or has_enter_trigger):
			if script_lower.contains("enemy_emperor") or script_text.contains("ENEMY, UNIT") or script_text.contains("ENEMY, ANY") or script_lower.contains("split_damage("):
				tags |= TAG_FACE_BURN

		# Self-damage & injured synergy
		if script_lower.contains("is_injured") or script_lower.contains("damage(allied_emperor") or script_lower.contains("damage(self"):
			tags |= TAG_SELF_DAMAGE
		if script_lower.contains("on_damaged(") and (has_damage_call or script_lower.contains("is_ally_turn")):
			tags |= TAG_REFLECT_OTK

		# Curses & curse-benefit detection
		if (
			script_lower.contains("apply_lp_curse(")
			or script_lower.contains("advance_curse_queue(")
			or script_text.contains("HAS_CURSE")
			or script_lower.contains("has_curse")
			or script_lower.contains("remove_all_curses(")
		):
			tags |= TAG_CURSE_SYNERGY
		if (
			(script_lower.contains("on_status_applied(self)") or script_lower.contains("self.has_curse"))
			and (
				script_lower.contains("buff(")
				or script_lower.contains("heal(")
				or script_lower.contains("draw(")
				or script_lower.contains("damage(")
				or script_lower.contains("remove_status(")
				or script_lower.contains("add_to_deck(")
				or script_lower.contains("teleport_random(")
				or script_lower.contains("summon(")
				or script_lower.contains("apply_status(")
			)
		):
			tags |= TAG_CURSE_BENEFIT

		# Disruption
		if (
			script_text.contains("SILENCED")
			or script_lower.contains("set_face_down(")
			or script_lower.contains("return_to_hand(")
			or script_lower.contains("peek(")
			or script_lower.contains("discard(")
			or script_lower.contains("swap_teams(")
			or script_lower.contains("remove_deathrattle(")
		):
			tags |= TAG_DISRUPTION

		# Resource, healing, ramp, summons
		if script_lower.contains("draw(") or script_lower.contains("add_to_hand(") or script_lower.contains("recall_from_banish("):
			tags |= TAG_DRAW
		if script_lower.contains("add_to_deck("):
			tags |= TAG_DECK_SHUFFLE
		if script_lower.contains("heal(") or script_lower.contains("set_hp("):
			tags |= TAG_HEAL
		if (
			script_lower.contains("gain_ap(")
			or script_lower.contains("reduce_next_spell_cost(")
			or script_lower.contains("reduce_random_hand_cost(")
			or script_lower.contains("cost_aura(")
		):
			tags |= TAG_AP_RAMP
		if (
			script_lower.contains("summon(")
			or script_lower.contains("duplicate(")
			or script_lower.contains("teleport_random(")
			or script_lower.contains("summon_from_deck(")
		):
			tags |= TAG_SUMMON_TOKEN
		if script_lower.contains("equip_artifact("):
			tags |= TAG_ARTIFACT
		if script_lower.contains("redirect_damage(") or script_lower.contains("clamp_hp(") or script_lower.contains("negate_damage("):
			tags |= TAG_DEFENDER
		if is_ploy and (script_lower.contains("on_turn_start(") or script_lower.contains("on_turn_end(") or script_lower.contains("on_next_turn")):
			tags |= TAG_TIMED_PLOY

	# 5. Positioning role synthesis (Frontline vs Backline Engine vs Defender)
	if is_ploy and (tags & TAG_TIMED_PLOY) != 0 and (tags & TAG_TAUNT) == 0:
		tags |= TAG_BACKLINE_ENGINE
	if is_hero:
		if (tags & (TAG_TAUNT | TAG_CHARGE)) != 0:
			tags |= TAG_FRONTLINE
		elif card_data.attack >= 3 and card_data.attack_range <= 1 and not has_passive_engine_trigger:
			tags |= TAG_FRONTLINE
		if card_data.health >= 4 and card_data.attack <= 2 and card_data.attack_range <= 1:
			tags |= TAG_DEFENDER
		if card_data.attack_range >= 2 or (has_passive_engine_trigger and (tags & TAG_TAUNT) == 0 and (tags & TAG_CHARGE) == 0):
			tags |= TAG_BACKLINE_ENGINE

		# Set-down discipline tags
		if has_enter_trigger and (
			(tags & (TAG_HARD_REMOVAL | TAG_DAMAGE_REMOVAL | TAG_AOE_CLEAR | TAG_SUMMON_TOKEN | TAG_DRAW | TAG_HEAL | TAG_DISRUPTION | TAG_TOKEN_BUFF | TAG_DECK_SHUFFLE)) != 0
			or buff_attack >= 2
		):
			tags |= TAG_HIGH_VALUE_BATTLECRY
		if card_data.ap_cost >= 7 and (tags & (TAG_CHARGE | TAG_TRAP_OR_SNARE)) == 0 and (not has_enter_trigger or ((tags & TAG_ENGINE) != 0 and (tags & TAG_HIGH_VALUE_BATTLECRY) == 0)):
			tags |= TAG_NON_BATTLECRY_BOSS

	# 6. Mulligan tags
	if not is_emperor:
		if card_data.ap_cost >= 4:
			tags |= TAG_MULLIGAN_RETURN
		elif (tags & (TAG_AOE_CLEAR | TAG_HARD_REMOVAL)) != 0 and is_spell:
			tags |= TAG_MULLIGAN_RETURN
		elif card_data.ap_cost <= 2 and (is_hero or is_ploy or (is_artifact and buff_attack > 0)):
			if (tags & TAG_HARD_REMOVAL) == 0:
				tags |= TAG_MULLIGAN_KEEP_EARLY

	# 7. Emperor Skill classification (generic across LP, Veda, Onmyodo & future Emperors)
	var emperor_skill_kind: String = "none"
	var emperor_skill_summon_id: String = ""
	if is_emperor and has_player_skill_trigger:
		var skill_block: String = extract_event_block(script_text, "on_player_skill(")
		var skill_lower: String = skill_block.to_lower()
		if skill_lower.contains("select_empty_slot(") and skill_lower.contains("summon("):
			emperor_skill_kind = "summon_slot"
			emperor_skill_summon_id = extract_first_string_arg(skill_block, "summon(")
			tags |= TAG_EMPEROR_SKILL_SLOT_SUMMON | TAG_SUMMON_TOKEN
		elif skill_lower.contains("apply_lp_curse("):
			emperor_skill_kind = "curse"
		elif skill_lower.contains("equip_artifact("):
			emperor_skill_kind = "equip_artifact"
		elif skill_lower.contains("damage(") or skill_lower.contains("split_damage("):
			emperor_skill_kind = "damage"
		elif skill_lower.contains("buff("):
			emperor_skill_kind = "buff"
		elif skill_lower.contains("draw(") or skill_lower.contains("add_to_hand("):
			emperor_skill_kind = "draw"
		else:
			emperor_skill_kind = "other"

	# 8. Immediate burst damage estimation & generic spell/battlecry metadata (Phase 5)
	var damage_amount: int = extract_max_damage_value(script_text)
	var heal_amount: int = extract_max_call_int_arg(script_text, "heal(", 1)
	var draw_amount: int = extract_draw_amount(script_text)
	var summon_id: String = ""
	var summon_count: int = 0
	if (tags & TAG_SUMMON_TOKEN) != 0 and script_lower.contains("summon("):
		summon_id = extract_first_string_arg(script_text, "summon(")
		summon_count = extract_named_int_arg(script_text, "summon(", "count=", 1)
	var ap_gain: int = 0
	if script_lower.contains("gain_ap("):
		ap_gain = extract_max_call_int_arg(script_text, "gain_ap(", 0)
		if ap_gain <= 0:
			ap_gain = 1
	var target_meta: Dictionary = extract_targeting_metadata(card_data, script_text, script_lower)
	var target_team: String = str(target_meta.get("target_team", "none"))
	var target_scope: String = str(target_meta.get("target_scope", "none"))
	var can_target_emperor: bool = bool(target_meta.get("can_target_emperor", false))
	var is_board_buff: bool = script_lower.contains("buff(all(ally") or script_lower.contains("buff(adjacent(ally")
	var is_temporary_buff: bool = (
		script_lower.contains("on_this_turn_end")
		or script_lower.contains("until_end_of_turn")
		or script_lower.contains("temp=true")
		or script_lower.contains("temporary=true")
	)
	var is_set_hp_low: bool = false
	if script_lower.contains("set_hp("):
		var set_hp_val: int = extract_max_call_int_arg(script_text, "set_hp(", 1)
		is_set_hp_low = set_hp_val >= 1 and set_hp_val <= 2
	var is_force_attack: bool = script_lower.contains("force_attack(")
	var is_grant_deathrattle: bool = script_lower.contains("grant_deathrattle(") or script_lower.contains("copy_deathrattle(")
	var is_ally_sacrifice: bool = script_lower.contains("destroy(all(ally")
	var is_board_transform_ally: bool = script_lower.contains("transform(") and script_lower.contains("all(ally")
	var is_transform_ally: bool = script_lower.contains("transform(") and (target_team == "ally" or is_board_transform_ally)
	var transform_target_id: String = extract_first_string_arg(script_text, "transform(") if is_transform_ally else ""
	var is_self_buff: bool = script_lower.contains("buff(self,")
	var self_buff_min_allies: int = 0
	if is_self_buff and script_lower.contains("count(ally, hero") and script_lower.contains(">="):
		var ge_pos: int = script_lower.find(">=", script_lower.find("count(ally, hero"))
		if ge_pos >= 0:
			var after_ge: String = script_lower.substr(ge_pos + 2, 8).strip_edges()
			var digits: String = ""
			for ch_idx in range(after_ge.length()):
				var ch: String = after_ge.substr(ch_idx, 1)
				if ch >= "0" and ch <= "9":
					digits += ch
				elif not digits.is_empty():
					break
			if not digits.is_empty():
				self_buff_min_allies = int(digits)

	var burst_damage: int = 0
	if is_hero and (tags & TAG_CHARGE) != 0 and card_data.attack > 0:
		burst_damage = maxi(burst_damage, card_data.attack * maxi(1, card_data.attacks_per_turn))
	if (tags & TAG_FACE_BURN) != 0:
		burst_damage = maxi(burst_damage, damage_amount)
	if (tags & TAG_BUFF_ATTACK) != 0 and buff_attack > 0 and (is_spell or is_artifact or has_enter_trigger):
		burst_damage = maxi(burst_damage, buff_attack)

	# 9. Generic board threat bonus (replaces manual per-card ENGINE_THREAT_BONUSES over time)
	var threat_bonus: float = compute_threat_bonus(card_data, tags, buff_attack, buff_health)

	return {
		"card_id": card_data.id,
		"card_type": card_type_val,
		"faction": int(card_data.faction),
		"ap_cost": card_data.ap_cost,
		"attack": card_data.attack,
		"health": card_data.health,
		"tags": tags,
		"threat_bonus": threat_bonus,
		"burst_damage": burst_damage,
		"buff_attack": buff_attack,
		"buff_health": buff_health,
		"damage_amount": damage_amount,
		"heal_amount": heal_amount,
		"draw_amount": draw_amount,
		"summon_id": summon_id,
		"summon_count": summon_count,
		"ap_gain": ap_gain,
		"target_team": target_team,
		"target_scope": target_scope,
		"can_target_emperor": can_target_emperor,
		"is_board_buff": is_board_buff,
		"is_temporary_buff": is_temporary_buff,
		"is_set_hp_low": is_set_hp_low,
		"is_force_attack": is_force_attack,
		"is_grant_deathrattle": is_grant_deathrattle,
		"is_ally_sacrifice": is_ally_sacrifice,
		"is_board_transform_ally": is_board_transform_ally,
		"is_transform_ally": is_transform_ally,
		"transform_target_id": transform_target_id,
		"is_self_buff": is_self_buff,
		"self_buff_min_allies": self_buff_min_allies,
		"emperor_skill_kind": emperor_skill_kind,
		"emperor_skill_summon_id": emperor_skill_summon_id,
	}


static func compute_threat_bonus(card_data: CardData, tags: int, buff_attack: int, buff_health: int) -> float:
	if card_data.card_type != GameConstantsScript.CardType.HERO and card_data.card_type != GameConstantsScript.CardType.PLOY:
		return 0.0
	var score: float = 0.0
	if (tags & TAG_ENGINE) != 0:
		score += 4.5
	if (tags & TAG_BACKLINE_ENGINE) != 0:
		score += 1.0
	if (tags & TAG_MULTI_ATTACK) != 0:
		score += 2.0
	if (tags & TAG_RANGED) != 0:
		score += 1.5
	if (tags & TAG_AP_RAMP) != 0:
		score += 2.0
	if (tags & TAG_SUMMON_TOKEN) != 0 and (tags & TAG_ENGINE) != 0:
		score += 1.5
	if (tags & TAG_TOKEN_BUFF) != 0:
		score += 1.5
	if (tags & TAG_REFLECT_OTK) != 0:
		score += 2.0
	if (tags & TAG_TAUNT) != 0:
		score += 1.0
	if (tags & TAG_SACRED_SHIELD) != 0:
		score += 0.8
	if (tags & TAG_TIMED_PLOY) != 0:
		score += 2.0
	if (tags & TAG_INVISIBILITY) != 0:
		score += 0.8
	if (tags & TAG_DECK_SHUFFLE) != 0:
		score += 1.5
	if (tags & TAG_DEATHRATTLE) != 0:
		score += 0.8
	if card_data.ap_cost >= 6 and (tags & TAG_ENGINE) != 0:
		score += 1.0
	if card_data.rarity == GameConstantsScript.Rarity.SSR and (tags & TAG_ENGINE) != 0:
		score += 1.0
	if buff_attack >= 2 or buff_health >= 2:
		score += 0.5
	return clampf(score, 0.0, 9.0)


# --- O(1) Cached Role & Matchup Query Helpers (Replaces Legacy Per-Card Tables) ---

static func get_threat_bonus(card_id: String) -> float:
	return float(get_profile_by_id(card_id).get("threat_bonus", 0.0))


static func is_high_threat_engine(card_id: String, min_bonus: float = 3.5) -> bool:
	return get_threat_bonus(card_id) >= min_bonus


static func is_curse_benefit_unit(card_id: String) -> bool:
	return has_tag(get_profile_by_id(card_id), TAG_CURSE_BENEFIT)


static func is_backline_engine(card_id: String) -> bool:
	return has_tag(get_profile_by_id(card_id), TAG_BACKLINE_ENGINE)


static func is_defender_unit(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	return (int(profile.get("tags", 0)) & (TAG_DEFENDER | TAG_TAUNT)) != 0


static func is_mulligan_return_card(card_id: String) -> bool:
	return has_tag(get_profile_by_id(card_id), TAG_MULLIGAN_RETURN)


static func is_no_set_face_down_card(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	if (tags & TAG_NON_BATTLECRY_BOSS) != 0:
		return false
	if (tags & TAG_HIGH_VALUE_BATTLECRY) == 0:
		return false
	if int(profile.get("ap_cost", 0)) >= 4:
		return true
	return (tags & (TAG_HARD_REMOVAL | TAG_AOE_CLEAR | TAG_DECK_SHUFFLE | TAG_TOKEN_BUFF)) != 0


static func is_non_battlecry_boss(card_id: String) -> bool:
	return has_tag(get_profile_by_id(card_id), TAG_NON_BATTLECRY_BOSS)


static func is_reusable_battlecry_ally(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	if (tags & TAG_BATTLECRY) == 0:
		return false
	return (tags & (TAG_HARD_REMOVAL | TAG_DAMAGE_REMOVAL | TAG_AOE_CLEAR | TAG_DISRUPTION | TAG_HEAL | TAG_TOKEN_BUFF)) != 0


static func is_dangerous_battlecry_unit(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	if (tags & TAG_NON_BATTLECRY_BOSS) != 0:
		return true
	if (tags & TAG_BATTLECRY) == 0:
		return false
	return (tags & (TAG_HIGH_VALUE_BATTLECRY | TAG_HARD_REMOVAL | TAG_DAMAGE_REMOVAL | TAG_AOE_CLEAR | TAG_DRAW | TAG_HEAL | TAG_SUMMON_TOKEN | TAG_BUFF_ATTACK | TAG_DISRUPTION | TAG_DECK_SHUFFLE)) != 0


static func is_never_flip_enemy_unit(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	if (tags & (TAG_TAUNT | TAG_TRAP_OR_SNARE)) != 0:
		return false
	if (tags & TAG_NON_BATTLECRY_BOSS) != 0:
		return true
	return (tags & TAG_HIGH_VALUE_BATTLECRY) != 0 and int(profile.get("ap_cost", 0)) >= 4


static func is_proactive_disruptor(card_id: String) -> bool:
	if card_id in ["Dera Buranka", "Agas"]:
		return true
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	return (tags & TAG_DISRUPTION) != 0 and (tags & TAG_BATTLECRY) == 0


static func is_loop_or_lock_engine(card_id: String) -> bool:
	return card_id in ["Ereshkigal", "Vodnik", "Erzulie Dantor", "Dera Buranka", "Hallucination"]


static func is_hallucination_priority_copy_target(card_id: String) -> bool:
	if card_id in ["Ereshkigal", "Vodnik", "Erzulie Dantor", "Dera Buranka", "Nintu", "Puadotaci", "Elel", "Satan", "Shiva", "Lucifer", "Lamastu", "Heros", "Befana", "Tawiskala"]:
		return true
	return is_non_battlecry_boss(card_id) or is_reusable_battlecry_ally(card_id)


static func is_non_aesma_aggro_signal(card_id: String) -> bool:
	if card_id == "Aesma":
		return false
	return is_aggro_signal(card_id)


static func is_aggro_signal(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	var ap_cost: int = int(profile.get("ap_cost", 0))
	if (tags & TAG_CHARGE) != 0:
		return true
	if (tags & TAG_FACE_BURN) != 0 and ap_cost <= 4:
		return true
	if (tags & TAG_BUFF_ATTACK) != 0 and ap_cost <= 3 and (tags & TAG_CONTROL_GUARD_MASK) == 0:
		return true
	if int(profile.get("card_type", 1)) == int(GameConstantsScript.CardType.HERO) and ap_cost <= 2:
		if (tags & (TAG_INVISIBILITY | TAG_HIGH_MOBILITY | TAG_MULTI_ATTACK)) != 0:
			return true
		if int(profile.get("attack", 0)) >= 2 and (tags & (TAG_FRONTLINE | TAG_SELF_DAMAGE | TAG_DEATHRATTLE)) != 0:
			return true
	return false


const TAG_CONTROL_GUARD_MASK: int = TAG_AOE_CLEAR | TAG_HARD_REMOVAL | TAG_DECK_SHUFFLE


static func is_control_fatigue_signal(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	var ap_cost: int = int(profile.get("ap_cost", 0))
	if (tags & (TAG_AOE_CLEAR | TAG_HARD_REMOVAL | TAG_DECK_SHUFFLE | TAG_TIMED_PLOY)) != 0:
		return true
	if (tags & TAG_HEAL) != 0 and ap_cost >= 2:
		return true
	if (tags & TAG_ENGINE) != 0 and ap_cost >= 4 and (tags & TAG_CHARGE) == 0:
		return true
	return false


static func is_reflect_otk_signal(card_id: String) -> bool:
	return has_tag(get_profile_by_id(card_id), TAG_REFLECT_OTK)


static func is_emperor_weapon_signal(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	if (tags & TAG_ARTIFACT) != 0 and (tags & (TAG_EMPEROR_BUFF | TAG_BUFF_ATTACK | TAG_MULTI_ATTACK)) != 0:
		return true
	return (tags & TAG_EMPEROR_BUFF) != 0 and (tags & TAG_BUFF_ATTACK) != 0


static func is_trap_defender_signal(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	if (tags & TAG_TRAP_OR_SNARE) != 0:
		return true
	return (tags & TAG_TAUNT) != 0 and int(profile.get("ap_cost", 0)) >= 4


static func is_token_swarm_signal(card_id: String) -> bool:
	var profile: Dictionary = get_profile_by_id(card_id)
	var tags: int = int(profile.get("tags", 0))
	return (tags & (TAG_SUMMON_TOKEN | TAG_TOKEN_BUFF | TAG_EMPEROR_SKILL_SLOT_SUMMON)) != 0


static func contains_call(source_lower: String, call_token: String) -> bool:
	var search_from: int = 0
	while true:
		var idx: int = source_lower.find(call_token, search_from)
		if idx < 0:
			return false
		if idx == 0:
			return true
		var prev_code: int = source_lower.unicode_at(idx - 1)
		var is_ident_char: bool = (
			prev_code == 95 # '_'
			or (prev_code >= 97 and prev_code <= 122) # 'a'..'z'
			or (prev_code >= 48 and prev_code <= 57) # '0'..'9'
		)
		if not is_ident_char:
			return true
		search_from = idx + call_token.length()
	return false


static func contains_watcher_header(script_lower: String) -> bool:
	var watcher_prefixes: Array[String] = [
		"on_damaged(",
		"on_death(",
		"on_status_lost(",
		"on_status_applied(",
		"on_face_up_entry(",
		"on_enter(",
		"on_ally_excess_damage(",
	]
	for line_raw in script_lower.split("\n"):
		var line: String = line_raw.strip_edges()
		for prefix in watcher_prefixes:
			if line.begins_with(prefix) and not line.begins_with(prefix + "self)"):
				return true
	return false


static func extract_event_block(script_text: String, header_prefix: String) -> String:
	var lines: PackedStringArray = script_text.split("\n")
	var capturing: bool = false
	var block_lines: PackedStringArray = PackedStringArray()
	for line in lines:
		var trimmed: String = line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		var is_indented: bool = line.begins_with(" ") or line.begins_with("\t")
		if not is_indented:
			if trimmed.to_lower().begins_with(header_prefix.to_lower()):
				capturing = true
				block_lines.append(line)
			elif capturing:
				break
		elif capturing:
			block_lines.append(line)
	return "\n".join(block_lines)


static func extract_first_string_arg(source_text: String, call_prefix: String) -> String:
	var start_idx: int = source_text.find(call_prefix)
	if start_idx < 0:
		return ""
	var open_quote: int = source_text.find("\"", start_idx + call_prefix.length())
	if open_quote < 0:
		return ""
	var close_quote: int = source_text.find("\"", open_quote + 1)
	if close_quote < 0:
		return ""
	return source_text.substr(open_quote + 1, close_quote - open_quote - 1)


static func find_matching_paren(source_text: String, open_paren_idx: int) -> int:
	if open_paren_idx < 0 or open_paren_idx >= source_text.length():
		return -1
	var depth: int = 0
	for i in range(open_paren_idx, source_text.length()):
		var ch: int = source_text.unicode_at(i)
		if ch == 40: # '('
			depth += 1
		elif ch == 41: # ')'
			depth -= 1
			if depth == 0:
				return i
	return -1


static func extract_max_buff_values(script_text: String) -> Vector2i:
	var max_atk: int = 0
	var max_hp: int = 0
	var search_from: int = 0
	while true:
		var idx: int = script_text.find("buff(", search_from)
		if idx < 0:
			break
		var close_idx: int = find_matching_paren(script_text, idx + 4)
		if close_idx < 0:
			break
		var args_str: String = script_text.substr(idx + 5, close_idx - (idx + 5))
		var parsed: Vector2i = parse_buff_args(args_str)
		max_atk = maxi(max_atk, parsed.x)
		max_hp = maxi(max_hp, parsed.y)
		search_from = close_idx + 1
	return Vector2i(max_atk, max_hp)


static func extract_named_atk_hp(script_text: String, call_prefix: String) -> Vector2i:
	var idx: int = script_text.find(call_prefix)
	if idx < 0:
		return Vector2i.ZERO
	var close_idx: int = script_text.find(")", idx)
	if close_idx < 0:
		return Vector2i.ZERO
	var args_str: String = script_text.substr(idx + call_prefix.length(), close_idx - (idx + call_prefix.length()))
	return parse_buff_args(args_str)


static func parse_buff_args(args_str: String) -> Vector2i:
	var atk_val: int = 0
	var hp_val: int = 0
	var parts: PackedStringArray = args_str.split(",")
	var positional_ints: Array[int] = []
	for raw_part in parts:
		var part: String = raw_part.strip_edges()
		if part.begins_with("atk="):
			var raw_num: String = part.substr(4).strip_edges()
			if raw_num.is_valid_int():
				atk_val = int(raw_num)
		elif part.begins_with("hp="):
			var raw_num: String = part.substr(3).strip_edges()
			if raw_num.is_valid_int():
				hp_val = int(raw_num)
		elif part.is_valid_int():
			positional_ints.append(int(part))
	if atk_val == 0 and hp_val == 0 and positional_ints.size() >= 2:
		atk_val = positional_ints[0]
		hp_val = positional_ints[1]
	return Vector2i(atk_val, hp_val)


static func extract_max_damage_value(script_text: String) -> int:
	var max_dmg: int = 0
	for call_name in ["damage(", "split_damage("]:
		var search_from: int = 0
		while true:
			var idx: int = script_text.find(call_name, search_from)
			if idx < 0:
				break
			var close_idx: int = script_text.find(")", idx)
			if close_idx < 0:
				break
			var args_str: String = script_text.substr(idx + call_name.length(), close_idx - (idx + call_name.length()))
			var parts: PackedStringArray = args_str.split(",")
			if parts.size() >= 2:
				var raw_amt: String = parts[1].strip_edges()
				if raw_amt.is_valid_int():
					max_dmg = maxi(max_dmg, int(raw_amt))
			search_from = close_idx + 1
	return max_dmg


static func extract_max_call_int_arg(script_text: String, call_prefix: String, arg_index: int) -> int:
	var max_val: int = 0
	var search_from: int = 0
	while true:
		var idx: int = script_text.find(call_prefix, search_from)
		if idx < 0:
			break
		var close_idx: int = script_text.find(")", idx)
		if close_idx < 0:
			break
		var args_str: String = script_text.substr(idx + call_prefix.length(), close_idx - (idx + call_prefix.length()))
		var parts: PackedStringArray = args_str.split(",")
		if arg_index >= 0 and arg_index < parts.size():
			var raw_num: String = parts[arg_index].strip_edges()
			if raw_num.is_valid_int():
				max_val = maxi(max_val, int(raw_num))
		search_from = close_idx + 1
	return max_val


static func extract_named_int_arg(script_text: String, call_prefix: String, kw_prefix: String, fallback: int) -> int:
	var idx: int = script_text.find(call_prefix)
	if idx < 0:
		return fallback
	var close_idx: int = script_text.find(")", idx)
	if close_idx < 0:
		return fallback
	var args_str: String = script_text.substr(idx + call_prefix.length(), close_idx - (idx + call_prefix.length()))
	for raw_part in args_str.split(","):
		var part: String = raw_part.strip_edges()
		if part.begins_with(kw_prefix):
			var raw_num: String = part.substr(kw_prefix.length()).strip_edges()
			if raw_num.is_valid_int():
				return int(raw_num)
	return fallback


static func extract_draw_amount(script_text: String) -> int:
	var total: int = 0
	if script_text.contains("draw("):
		var d_val: int = extract_max_call_int_arg(script_text, "draw(", 0)
		total = maxi(total, d_val if d_val > 0 else 1)
	if script_text.contains("add_to_hand("):
		var add_count: int = extract_named_int_arg(script_text, "add_to_hand(", "count=", 1)
		total = maxi(total, maxi(1, add_count))
	return total


static func extract_targeting_metadata(card_data: CardData, script_text: String, script_lower: String) -> Dictionary:
	var target_team: String = "none"
	var target_scope: String = "none"
	var can_target_emperor: bool = false

	var select_idx: int = script_lower.find("select_one(")
	if select_idx >= 0:
		target_scope = "single"
		var close_idx: int = script_text.find(")", select_idx)
		if close_idx > select_idx:
			var sel_args: String = script_text.substr(select_idx + 11, close_idx - (select_idx + 11))
			if sel_args.contains("ENEMY"):
				target_team = "enemy"
			elif sel_args.contains("ALLY"):
				target_team = "ally"
			elif sel_args.contains("ANY"):
				target_team = "any"
			if sel_args.contains("UNIT") or (sel_args.contains("ANY") and not sel_args.contains("HERO")) or sel_args.contains("EMPEROR"):
				can_target_emperor = true
	elif script_lower.contains("all(") or script_lower.contains("around(") or script_lower.contains("within(") or script_lower.contains("adjacent("):
		target_scope = "aoe"
		if script_lower.contains("all(enemy") or script_lower.contains("around(1, enemy") or script_lower.contains("adjacent(enemy"):
			target_team = "enemy"
		elif script_lower.contains("all(ally") or script_lower.contains("adjacent(ally"):
			target_team = "ally"
		else:
			target_team = "any"
		if script_text.contains("ENEMY, UNIT") or script_lower.contains("enemy_emperor"):
			can_target_emperor = true
	elif script_lower.contains("random_one("):
		target_scope = "random"
		if script_lower.contains("random_one(enemy"):
			target_team = "enemy"
		elif script_lower.contains("random_one(ally"):
			target_team = "ally"
		else:
			target_team = "any"
		if script_text.contains("ENEMY, UNIT"):
			can_target_emperor = true
	elif script_lower.contains("allied_emperor"):
		target_scope = "self"
		target_team = "ally"
	elif script_lower.contains("enemy_emperor"):
		target_scope = "self"
		target_team = "enemy"
		can_target_emperor = true

	# Fallback to compiled BoardTargetSelector if script had no explicit select_one
	if target_scope == "none" and card_data != null:
		for eff in card_data.effects:
			if eff == null or eff.target_selector == null:
				continue
			if eff.target_selector is BoardTargetSelector:
				var sel: BoardTargetSelector = eff.target_selector as BoardTargetSelector
				if int(sel.selection_mode) == int(GameConstantsScript.TargetSelection.SELECTED):
					target_scope = "single"
					if int(sel.team) == int(GameConstantsScript.TargetTeam.ENEMY):
						target_team = "enemy"
					elif int(sel.team) == int(GameConstantsScript.TargetTeam.ALLY):
						target_team = "ally"
					else:
						target_team = "any"
					if not sel.exclude_emperor and (
						int(sel.target_type) == int(GameConstantsScript.TargetType.ANY_UNIT)
						or int(sel.target_type) == int(GameConstantsScript.TargetType.EMPEROR)
					):
						can_target_emperor = true
					break

	return {
		"target_team": target_team,
		"target_scope": target_scope,
		"can_target_emperor": can_target_emperor,
	}
