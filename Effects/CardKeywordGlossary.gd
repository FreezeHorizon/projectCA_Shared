class_name CardKeywordGlossary
extends RefCounted

## Central glossary of ProjectCA triggers, board states, combat keywords, and curses/status effects
## for interactive hover explanations on FullCardView, CardEffectPreview, and related-card popups.
## Supports locale-aware alias matching (word boundaries for space-separated scripts, substring
## matching for CJK / no-space scripts via LocalizationManager).

const LocalizationManagerScript := preload("res://Shared/Localization/LocalizationManager.gd")

const KEYWORD_ENTRIES: Array[Dictionary] = [
	# --- Triggers ---
	{
		"id": "battlecry",
		"title": "Battlecry",
		"category": "Trigger",
		"category_key": "KW_CAT_TRIGGER",
		"accent": "#7cc4ff",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bBattlecry\\b:?",
		"summary": "Activates immediately when this card is played Face Up from your hand onto the board.",
	},
	{
		"id": "deathrattle",
		"title": "Deathrattle",
		"category": "Trigger",
		"category_key": "KW_CAT_TRIGGER",
		"accent": "#7cc4ff",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bDeathrattle\\b:?",
		"summary": "Activates when this unit is destroyed and removed from the board.",
	},
	{
		"id": "ambush",
		"title": "Ambush",
		"category": "Trigger",
		"category_key": "KW_CAT_TRIGGER",
		"accent": "#7cc4ff",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bAmbush\\b:?",
		"summary": "Activates when you actively Flip this Face-Down card Face Up (1 AP). Does not activate if revealed by an enemy attack.",
	},
	{
		"id": "on_move",
		"title": "On Move",
		"category": "Trigger",
		"category_key": "KW_CAT_TRIGGER",
		"accent": "#7cc4ff",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bOn Move\\b:?|\\bAfter moving\\b,?",
		"summary": "Activates after this unit moves or swaps to another board tile.",
	},
	{
		"id": "start_of_turn",
		"title": "Start of Turn",
		"category": "Trigger",
		"category_key": "KW_CAT_TRIGGER",
		"accent": "#7cc4ff",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bStart of Turn\\b:?|\\bAt the start of your turn\\b,?",
		"summary": "Activates at the beginning of your turn while this unit is Face Up on the board.",
	},
	{
		"id": "end_of_turn",
		"title": "End of Turn",
		"category": "Trigger",
		"category_key": "KW_CAT_TRIGGER",
		"accent": "#7cc4ff",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bEnd of Turn\\b:?|\\bAt the end of your turn\\b,?",
		"summary": "Activates at the end of your turn while this unit is Face Up on the board.",
	},
	{
		"id": "equip",
		"title": "Equip (Artifact)",
		"category": "Card Type",
		"category_key": "KW_CAT_CARD_TYPE",
		"accent": "#ffd37a",
		"icon": "",
		"is_trigger": true,
		"pattern": "\\bEquip\\b:",
		"summary": "Attaches to a friendly Face Up unit. Artifacts absorb incoming damage before the host's HP and grant bonus stats or skills.",
	},
	# --- Multi-word Combat & Board State Keywords (longest first) ---
	{
		"id": "cant_actively_attack",
		"title": "Can't Actively Attack",
		"category": "Restriction",
		"category_key": "KW_CAT_RESTRICTION",
		"accent": "#ff9e7d",
		"icon": "res://Assets/StatusIcons/cant_actively_attack.png",
		"pattern": "\\bCan't Actively Attack\\b",
		"summary": "This unit cannot initiate attacks on its own, though it can still retaliate when attacked.",
	},
	{
		"id": "ignore_retaliation",
		"title": "Ignore Retaliation",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#8de2ff",
		"icon": "res://Assets/StatusIcons/ignore_retaliation.png",
		"pattern": "\\bIgnore Retaliation\\b",
		"summary": "Does not take counter-attack damage when initiating an attack against an enemy unit.",
	},
	{
		"id": "sacred_shield",
		"title": "Sacred Shield",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#ffe47a",
		"icon": "res://Assets/StatusIcons/sacred_shield.png",
		"pattern": "\\bSacred Shield\\b",
		"summary": "Blocks and negates the next instance of damage this unit would receive, then breaks.",
	},
	{
		"id": "debuff_immune",
		"title": "Debuff Immune",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#8ef0b8",
		"icon": "res://Assets/StatusIcons/debuff_immune.png",
		"pattern": "\\bDebuff Immune\\b",
		"summary": "Cannot be affected by Curses, Silence, Crippled, or other negative status effects.",
	},
	{
		"id": "curse_immune",
		"title": "Curse Immune",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#8ef0b8",
		"icon": "res://Assets/StatusIcons/curse_immune.png",
		"pattern": "\\bCurse Immune\\b",
		"summary": "Cannot be affected by the 4 Curse effects (Blindness, Grounded, Paralysis, Slumber).",
	},
	{
		"id": "damage_immune",
		"title": "Damage Immune",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#ffe47a",
		"icon": "res://Assets/StatusIcons/damage_immune.png",
		"pattern": "\\bDamage Immune\\b",
		"summary": "Takes 0 damage from attacks and card effects while active.",
	},
	{
		"id": "reflect_damage",
		"title": "Reflect Damage",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#ff9e7d",
		"icon": "",
		"pattern": "\\bReflect Damage\\b",
		"summary": "Deals damage back to any unit that damages this unit.",
	},
	{
		"id": "face_up",
		"title": "Face Up",
		"category": "Board State",
		"category_key": "KW_CAT_BOARD_STATE",
		"accent": "#c8dcff",
		"icon": "res://Assets/StatusIcons/face_up.png",
		"pattern": "\\bFace-Up\\b|\\bFace Up\\b|\\bFaceUp\\b",
		"summary": "A revealed unit on the board. Can attack, activate skills, and be targeted by attribute-specific effects.",
	},
	{
		"id": "face_down",
		"title": "Face Down / Set",
		"category": "Board State",
		"category_key": "KW_CAT_BOARD_STATE",
		"accent": "#c8dcff",
		"icon": "res://Assets/StatusIcons/set.png",
		"pattern": "\\bFace-Down\\b|\\bFace Down\\b|\\bFaceDown\\b|\\bSet\\b",
		"summary": "Hidden on the board. Cannot attack or be targeted by attribute-specific spells until Flipped (1 AP) or revealed by combat. Flipping Face Down resets temporary buffs.",
	},
	{
		"id": "flipped",
		"title": "Flip / Flipped",
		"category": "Board Action",
		"category_key": "KW_CAT_BOARD_ACTION",
		"accent": "#c8dcff",
		"icon": "res://Assets/StatusIcons/flipped.png",
		"pattern": "\\bFlipped\\b",
		"summary": "Pay 1 AP (double-click) to reveal a Set card Face Up, activating Ambush/Flip skills and allowing it to attack on its first flip this turn.",
	},
	# --- Single-word Combat Keywords ---
	{
		"id": "charge",
		"title": "Charge",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#8de2ff",
		"icon": "res://Assets/StatusIcons/charge.png",
		"pattern": "\\bCharge\\b",
		"summary": "Can move and attack on the same turn it enters the board.",
	},
	{
		"id": "taunt",
		"title": "Taunt",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#ffd37a",
		"icon": "res://Assets/StatusIcons/taunt.png",
		"pattern": "\\bTaunt\\b",
		"summary": "Forces adjacent enemies to attack this unit before other nearby targets.",
	},
	{
		"id": "invisibility",
		"title": "Invisibility",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#a8d8ff",
		"icon": "res://Assets/StatusIcons/invisibility.png",
		"pattern": "\\bInvisibility\\b",
		"summary": "Cannot be targeted by enemy attacks or by any single-target spells or effects (including your own), and does not counterattack. Area and random effects can still hit it.",
	},
	{
		"id": "untargetable",
		"title": "Untargetable",
		"category": "Keyword",
		"category_key": "KW_CAT_KEYWORD",
		"accent": "#a8d8ff",
		"icon": "res://Assets/StatusIcons/untargetable.png",
		"pattern": "\\bUntargetable\\b",
		"summary": "Cannot be chosen as a single target by spells or card skills. Area and random effects can still hit it.",
	},
	# --- Curses & Negative Status Effects ---
	{
		"id": "blindness",
		"title": "Blind / Blindness",
		"category": "Curse Status",
		"category_key": "KW_CAT_CURSE_STATUS",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/blindness.png",
		"pattern": "\\bBlindness\\b|\\bBlinded\\b|\\bBlind\\b",
		"summary": "Curse (Lasts 1 turn) — This unit can still move, but cannot attack.",
	},
	{
		"id": "grounded",
		"title": "Grounded",
		"category": "Curse Status",
		"category_key": "KW_CAT_CURSE_STATUS",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/grounded.png",
		"pattern": "\\bGrounded\\b",
		"summary": "Curse (Lasts 1 turn) — This unit cannot move or swap tiles, but can still attack.",
	},
	{
		"id": "paralysis",
		"title": "Paralysis",
		"category": "Curse Status",
		"category_key": "KW_CAT_CURSE_STATUS",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/paralysis.png",
		"pattern": "\\bParalysis\\b|\\bParalyzed\\b",
		"summary": "Curse (Lasts 1 turn) — This unit cannot move, attack, or use its Emperor Skill.",
	},
	{
		"id": "slumber",
		"title": "Slumber",
		"category": "Curse Status",
		"category_key": "KW_CAT_CURSE_STATUS",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/slumber.png",
		"pattern": "\\bSlumber\\b|\\bSleeping\\b",
		"summary": "Curse (Lasts 1 turn) — This unit cannot move, attack, or use its Emperor Skill. Immediately wakes up when damaged.",
	},
	{
		"id": "sealed",
		"title": "Seal / Sealed",
		"category": "Debuff",
		"category_key": "KW_CAT_DEBUFF",
		"accent": "#ff9e7d",
		"icon": "res://Assets/StatusIcons/set.png",
		"pattern": "\\bSealed\\b|\\bSeal\\b",
		"summary": "Debuff — Prevents a Set card from being actively flipped Face Up until the Seal expires.",
	},
	{
		"id": "silence",
		"title": "Silence",
		"category": "Debuff",
		"category_key": "KW_CAT_DEBUFF",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/silence.png",
		"pattern": "\\bSilenced\\b|\\bSilence\\b",
		"summary": "Strips all card text, keywords, buffs, and passive abilities, turning the unit into a plain statstick.",
	},
	{
		"id": "crippled",
		"title": "Crippled",
		"category": "Debuff",
		"category_key": "KW_CAT_DEBUFF",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/crippled.png",
		"pattern": "\\bCrippled\\b",
		"summary": "Debuff — Weakens this unit's combat or movement effectiveness while active.",
	},
]

const STATUS_ID_TO_KEYWORD_ID: Dictionary = {
	5: "taunt",                   # TAUNT
	17: "charge",                 # CHARGE
	6: "sacred_shield",           # SACRED_SHIELD
	7: "invisibility",            # INVISIBILITY
	14: "silence",                # SILENCED
	1: "blindness",               # BLINDNESS
	3: "paralysis",               # PARALYZED
	2: "grounded",                # GROUNDED
	4: "slumber",                 # SLUMBER
	18: "crippled",               # CRIPPLED
	10: "ignore_retaliation",     # IGNORE_RETALIATION
	8: "untargetable",            # UNTARGETABLE
	25: "reflect_damage",         # REFLECT_DAMAGE
	16: "curse_immune",           # CURSE_IMMUNE
	9: "damage_immune",           # DAMAGE_IMMUNITY
	11: "debuff_immune",          # NEGATIVE_EFFECT_IMMUNE
	19: "sealed",                 # SEALED
	15: "cant_actively_attack",   # CANNOT_ATTACK
}

static var entries_by_id: Dictionary = {}
static var compiled_regex_cache: Dictionary = {}


static func get_entry_by_id(keyword_id: String) -> Dictionary:
	if entries_by_id.is_empty():
		for entry in KEYWORD_ENTRIES:
			entries_by_id[str(entry["id"])] = entry
	var base: Dictionary = entries_by_id.get(keyword_id, {})
	if base.is_empty():
		return {}
	return build_localized_entry(base)


static func build_localized_entry(base: Dictionary) -> Dictionary:
	var kw_id: String = str(base["id"])
	var upper_id: String = kw_id.to_upper()
	var localized: Dictionary = base.duplicate()
	localized["title"] = LocalizationManagerScript.tr_text("KW_%s_TITLE" % upper_id, str(base.get("title", "")))
	localized["category"] = LocalizationManagerScript.tr_text(str(base.get("category_key", "")), str(base.get("category", "")))
	localized["summary"] = LocalizationManagerScript.tr_text("KW_%s_DESC" % upper_id, str(base.get("summary", "")))
	return localized


static func get_localized_aliases(entry: Dictionary) -> Array[String]:
	var kw_id: String = str(entry.get("id", ""))
	var upper_id: String = kw_id.to_upper()
	var alias_str: String = LocalizationManagerScript.tr_text("KW_%s_ALIASES" % upper_id, "")
	var aliases: Array[String] = []
	if not alias_str.is_empty() and alias_str != ("KW_%s_ALIASES" % upper_id):
		for raw_part in alias_str.split("|"):
			var cleaned: String = raw_part.strip_edges()
			if not cleaned.is_empty() and not aliases.has(cleaned):
				aliases.append(cleaned)
	if aliases.is_empty():
		var fallback_title: String = LocalizationManagerScript.tr_text("KW_%s_TITLE" % upper_id, str(entry.get("title", "")))
		if not fallback_title.is_empty():
			aliases.append(fallback_title)
	aliases.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	return aliases


static func build_alias_regex_pattern(entry: Dictionary, use_word_boundaries: bool) -> String:
	var aliases: Array[String] = get_localized_aliases(entry)
	if aliases.is_empty():
		return str(entry.get("pattern", ""))
	var is_trigger: bool = bool(entry.get("is_trigger", false))
	var parts: Array[String] = []
	for alias in aliases:
		var escaped: String = escape_regex_literal(alias)
		if use_word_boundaries:
			if is_trigger:
				parts.append("\\b%s\\b:?" % escaped)
			else:
				parts.append("\\b%s\\b" % escaped)
		else:
			if is_trigger:
				parts.append("%s:?" % escaped)
			else:
				parts.append(escaped)
	return "(?i)(?:%s)" % "|".join(parts)


static func get_entry_regex(entry: Dictionary) -> RegEx:
	var locale_code: String = LocalizationManagerScript.get_current_locale()
	var use_boundaries: bool = LocalizationManagerScript.uses_word_boundaries(locale_code)
	var kw_id: String = str(entry.get("id", ""))
	var cache_key: String = "%s:%s:%s" % [locale_code, "wb" if use_boundaries else "sub", kw_id]
	if compiled_regex_cache.has(cache_key):
		return compiled_regex_cache[cache_key] as RegEx
	var pattern: String = build_alias_regex_pattern(entry, use_boundaries)
	return get_compiled_regex(cache_key, pattern)


static func decorate_bbcode_with_keywords(bbcode: String) -> String:
	## Wraps glossary triggers, keywords, and statuses in [url=keyword:<id>] tags
	## so RichTextLabel meta_hover_started can show live explanations.
	## Safely skips text already inside [url=...]...[/url] spans or inside [...] BBCode tags.
	if bbcode.strip_edges().is_empty():
		return bbcode

	var result := bbcode
	var placeholders: Array[String] = []

	for entry in KEYWORD_ENTRIES:
		var kw_id := str(entry["id"])
		var rgx := get_entry_regex(entry)
		if rgx == null:
			continue
		var matches := rgx.search_all(result)
		if matches.is_empty():
			continue
		for i in range(matches.size() - 1, -1, -1):
			var m := matches[i]
			var start_pos := m.get_start()
			if is_inside_bbcode_tag(result, start_pos) or is_inside_url_span(result, start_pos) or is_inside_img_span(result, start_pos):
				continue
			var matched_text := m.get_string(0)
			var wrapped := "[url=keyword:%s]%s[/url]" % [kw_id, matched_text]
			var ph_idx := placeholders.size()
			placeholders.append(wrapped)
			result = result.substr(0, start_pos) + ("\uE020%d\uE021" % ph_idx) + result.substr(m.get_end())

	for idx in range(placeholders.size()):
		result = result.replace("\uE020%d\uE021" % idx, placeholders[idx])

	return result


static func collect_glossary_entries_for_text(raw_text: String, active_status_ids: Array = []) -> Array[Dictionary]:
	## Collects localized glossary entries referenced in raw_text (by localized alias OR {token})
	## or present in active_status_ids, deduplicated in canonical order.
	var results: Array[Dictionary] = []
	var seen_ids: Dictionary = {}

	if not raw_text.strip_edges().is_empty():
		var lower_raw: String = raw_text.to_lower()
		for entry in KEYWORD_ENTRIES:
			var kw_id: String = str(entry["id"])
			if seen_ids.has(kw_id):
				continue
			var matched: bool = false
			if lower_raw.contains("{%s}" % kw_id):
				matched = true
			else:
				var rgx := get_entry_regex(entry)
				if rgx != null and rgx.search(raw_text) != null:
					matched = true
			if matched:
				seen_ids[kw_id] = true
				results.append(build_localized_entry(entry))

	for status_id in active_status_ids:
		var mapped_id: String = str(STATUS_ID_TO_KEYWORD_ID.get(int(status_id), ""))
		if mapped_id.is_empty() or seen_ids.has(mapped_id):
			continue
		var loc_entry := get_entry_by_id(mapped_id)
		if not loc_entry.is_empty():
			seen_ids[mapped_id] = true
			results.append(loc_entry)

	return results


static func escape_regex_literal(text: String) -> String:
	var out: String = text
	for ch in ["\\", ".", "^", "$", "*", "+", "?", "(", ")", "[", "]", "{", "}", "|", "/"]:
		out = out.replace(ch, "\\" + ch)
	return out


static func get_compiled_regex(cache_key: String, pattern: String) -> RegEx:
	if compiled_regex_cache.has(cache_key):
		return compiled_regex_cache[cache_key] as RegEx
	var rgx := RegEx.new()
	if rgx.compile(pattern) != OK:
		return null
	compiled_regex_cache[cache_key] = rgx
	return rgx


static func is_inside_bbcode_tag(text: String, pos: int) -> bool:
	var last_open := text.rfind("[", pos)
	if last_open < 0:
		return false
	var last_close := text.rfind("]", pos)
	return last_open > last_close


static func is_inside_url_span(text: String, pos: int) -> bool:
	var last_url_open := text.rfind("[url", pos)
	if last_url_open < 0:
		return false
	var last_url_close := text.rfind("[/url]", pos)
	return last_url_open > last_url_close


static func is_inside_img_span(text: String, pos: int) -> bool:
	var last_img_open := text.rfind("[img", pos)
	if last_img_open < 0:
		return false
	var last_img_close := text.rfind("[/img]", pos)
	return last_img_open > last_img_close
