class_name CardKeywordGlossary
extends RefCounted

## Central glossary of ProjectCA / Chaos Academy triggers, board states, combat keywords,
## and curses/status effects for interactive hover explanations on FullCardView, Token cards,
## and related-card preview popups.

const KEYWORD_ENTRIES: Array[Dictionary] = [
	# --- Triggers ---
	{
		"id": "battlecry",
		"title": "Battlecry",
		"category": "Trigger",
		"accent": "#7cc4ff",
		"icon": "",
		"pattern": "\\bBattlecry\\b:?",
		"summary": "Activates immediately when this card is played Face Up from your hand onto the board.",
	},
	{
		"id": "deathrattle",
		"title": "Deathrattle",
		"category": "Trigger",
		"accent": "#7cc4ff",
		"icon": "",
		"pattern": "\\bDeathrattle\\b:?",
		"summary": "Activates when this unit is destroyed and removed from the board.",
	},
	{
		"id": "ambush",
		"title": "Ambush",
		"category": "Trigger",
		"accent": "#7cc4ff",
		"icon": "",
		"pattern": "\\bAmbush\\b:?",
		"summary": "Activates when you actively Flip this Face-Down card Face Up (1 AP). Does not activate if revealed by an enemy attack.",
	},
	{
		"id": "on_move",
		"title": "On Move",
		"category": "Trigger",
		"accent": "#7cc4ff",
		"icon": "",
		"pattern": "\\bOn Move\\b:?|\\bAfter moving\\b,?",
		"summary": "Activates after this unit moves or swaps to another board tile.",
	},
	{
		"id": "start_of_turn",
		"title": "Start of Turn",
		"category": "Trigger",
		"accent": "#7cc4ff",
		"icon": "",
		"pattern": "\\bStart of Turn\\b:?|\\bAt the start of your turn\\b,?",
		"summary": "Activates at the beginning of your turn while this unit is Face Up on the board.",
	},
	{
		"id": "end_of_turn",
		"title": "End of Turn",
		"category": "Trigger",
		"accent": "#7cc4ff",
		"icon": "",
		"pattern": "\\bEnd of Turn\\b:?|\\bAt the end of your turn\\b,?",
		"summary": "Activates at the end of your turn while this unit is Face Up on the board.",
	},
	{
		"id": "equip",
		"title": "Equip (Artifact)",
		"category": "Card Type",
		"accent": "#ffd37a",
		"icon": "",
		"pattern": "\\bEquip\\b:",
		"summary": "Attaches to a friendly Face Up unit. Artifacts absorb incoming damage before the host's HP and grant bonus stats or skills.",
	},
	# --- Multi-word Combat & Board State Keywords (longest first) ---
	{
		"id": "cant_actively_attack",
		"title": "Can't Actively Attack",
		"category": "Restriction",
		"accent": "#ff9e7d",
		"icon": "res://Assets/StatusIcons/cant_actively_attack.png",
		"pattern": "\\bCan't Actively Attack\\b",
		"summary": "This unit cannot initiate attacks on its own, though it can still retaliate when attacked.",
	},
	{
		"id": "ignore_retaliation",
		"title": "Ignore Retaliation",
		"category": "Keyword",
		"accent": "#8de2ff",
		"icon": "res://Assets/StatusIcons/ignore_retaliation.png",
		"pattern": "\\bIgnore Retaliation\\b",
		"summary": "Does not take counter-attack damage when initiating an attack against an enemy unit.",
	},
	{
		"id": "sacred_shield",
		"title": "Sacred Shield",
		"category": "Keyword",
		"accent": "#ffe47a",
		"icon": "res://Assets/StatusIcons/sacred_shield.png",
		"pattern": "\\bSacred Shield\\b",
		"summary": "Blocks and negates the next instance of damage this unit would receive, then breaks.",
	},
	{
		"id": "debuff_immune",
		"title": "Debuff Immune",
		"category": "Keyword",
		"accent": "#8ef0b8",
		"icon": "res://Assets/StatusIcons/debuff_immune.png",
		"pattern": "\\bDebuff Immune\\b",
		"summary": "Cannot be affected by Curses, Silence, Crippled, or other negative status effects.",
	},
	{
		"id": "curse_immune",
		"title": "Curse Immune",
		"category": "Keyword",
		"accent": "#8ef0b8",
		"icon": "res://Assets/StatusIcons/curse_immune.png",
		"pattern": "\\bCurse Immune\\b",
		"summary": "Cannot be affected by the 4 Curse effects (Blindness, Grounded, Paralysis, Slumber).",
	},
	{
		"id": "damage_immune",
		"title": "Damage Immune",
		"category": "Keyword",
		"accent": "#ffe47a",
		"icon": "res://Assets/StatusIcons/damage_immune.png",
		"pattern": "\\bDamage Immune\\b",
		"summary": "Takes 0 damage from attacks and card effects while active.",
	},
	{
		"id": "face_up",
		"title": "Face Up",
		"category": "Board State",
		"accent": "#c8dcff",
		"icon": "res://Assets/StatusIcons/face_up.png",
		"pattern": "\\bFace-Up\\b|\\bFace Up\\b|\\bFaceUp\\b",
		"summary": "A revealed unit on the board. Can attack, activate skills, and be targeted by attribute-specific effects.",
	},
	{
		"id": "face_down",
		"title": "Face Down / Set",
		"category": "Board State",
		"accent": "#c8dcff",
		"icon": "res://Assets/StatusIcons/set.png",
		"pattern": "\\bFace-Down\\b|\\bFace Down\\b|\\bFaceDown\\b|\\bSet\\b",
		"summary": "Hidden on the board. Cannot attack or be targeted by attribute-specific spells until Flipped (1 AP) or revealed by combat. Flipping Face Down resets temporary buffs.",
	},
	{
		"id": "flipped",
		"title": "Flip / Flipped",
		"category": "Board Action",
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
		"accent": "#8de2ff",
		"icon": "res://Assets/StatusIcons/charge.png",
		"pattern": "\\bCharge\\b",
		"summary": "Can move and attack on the same turn it enters the board.",
	},
	{
		"id": "taunt",
		"title": "Taunt",
		"category": "Keyword",
		"accent": "#ffd37a",
		"icon": "res://Assets/StatusIcons/taunt.png",
		"pattern": "\\bTaunt\\b",
		"summary": "Forces adjacent enemies to attack this unit before other nearby targets.",
	},
	{
		"id": "invisibility",
		"title": "Invisibility",
		"category": "Keyword",
		"accent": "#a8d8ff",
		"icon": "res://Assets/StatusIcons/invisibility.png",
		"pattern": "\\bInvisibility\\b",
		"summary": "Cannot be targeted by enemy attacks or by any single-target spells or effects (including your own), and does not counterattack. Area and random effects can still hit it.",
	},
	{
		"id": "untargetable",
		"title": "Untargetable",
		"category": "Keyword",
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
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/blindness.png",
		"pattern": "\\bBlindness\\b|\\bBlinded\\b|\\bBlind\\b",
		"summary": "Curse (Lasts 1 turn) — This unit can still move, but cannot attack.",
	},
	{
		"id": "grounded",
		"title": "Grounded",
		"category": "Curse Status",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/grounded.png",
		"pattern": "\\bGrounded\\b",
		"summary": "Curse (Lasts 1 turn) — This unit cannot move or swap tiles, but can still attack.",
	},
	{
		"id": "paralysis",
		"title": "Paralysis",
		"category": "Curse Status",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/paralysis.png",
		"pattern": "\\bParalysis\\b|\\bParalyzed\\b",
		"summary": "Curse (Lasts 1 turn) — This unit cannot move, attack, or use its Emperor Skill.",
	},
	{
		"id": "slumber",
		"title": "Slumber",
		"category": "Curse Status",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/slumber.png",
		"pattern": "\\bSlumber\\b|\\bSleeping\\b",
		"summary": "Curse (Lasts 1 turn) — This unit cannot move, attack, or use its Emperor Skill. Immediately wakes up when damaged.",
	},
	{
		"id": "sealed",
		"title": "Seal / Sealed",
		"category": "Debuff",
		"accent": "#ff9e7d",
		"icon": "res://Assets/StatusIcons/set.png",
		"pattern": "\\bSealed\\b|\\bSeal\\b",
		"summary": "Debuff — Prevents a Set card from being actively flipped Face Up until the Seal expires.",
	},
	{
		"id": "silence",
		"title": "Silence",
		"category": "Debuff",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/silence.png",
		"pattern": "\\bSilenced\\b|\\bSilence\\b",
		"summary": "Strips all card text, keywords, buffs, and passive abilities, turning the unit into a plain statstick.",
	},
	{
		"id": "crippled",
		"title": "Crippled",
		"category": "Debuff",
		"accent": "#ff7a90",
		"icon": "res://Assets/StatusIcons/crippled.png",
		"pattern": "\\bCrippled\\b",
		"summary": "Debuff — Weakens this unit's combat or movement effectiveness while active.",
	},
]

static var entries_by_id: Dictionary = {}
static var compiled_regex_cache: Dictionary = {}


static func get_entry_by_id(keyword_id: String) -> Dictionary:
	if entries_by_id.is_empty():
		for entry in KEYWORD_ENTRIES:
			entries_by_id[str(entry["id"])] = entry
	return entries_by_id.get(keyword_id, {})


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
		var rgx := get_compiled_regex(kw_id, "(?i)" + str(entry["pattern"]))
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
