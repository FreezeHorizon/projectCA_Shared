class_name CardRelatedLinks
extends RefCounted

## Resolves narrow related-card / token references inside card descriptions for interactive
## hover tooltips and clickable FullCardView links.
## Broad pools (e.g. "random LP hero", "random artifact", "random spell") are intentionally
## skipped so descriptions stay clean and uncluttered.

const LocalizationManagerScript := preload("res://Shared/Localization/LocalizationManager.gd")

const MAX_NARROW_POOL_SIZE: int = 6

const CURSE_TOKEN_IDS: Array[String] = [
	"Curse: Blind",
	"Curse: Grounded",
	"Curse: Paralysis",
	"Curse: Slumber",
]

## Explicit token/card phrases mapped to exact CardData IDs (longest phrases first).
const TOKEN_PHRASE_MAP: Array[Dictionary] = [
	{"phrase": "Mirror Familiars", "ids": ["Mirror Familiars"], "key": "token_mirror_familiars"},
	{"phrase": "Belief Crystal", "ids": ["Belief Crystal"], "key": "token_belief_crystal"},
	{"phrase": "Tamamo-no-Mae", "ids": ["Tamamo-no-Mae"], "key": "token_tamamo_no_mae"},
	{"phrase": "King Ashura", "ids": ["King Ashura"], "key": "token_king_ashura"},
	{"phrase": "Katakirauwa", "ids": ["Katakirauwa"], "key": "token_katakirauwa"},
	{"phrase": "Goriki Oni", "ids": ["Goriki Oni"], "key": "token_goriki_oni"},
	{"phrase": "Umi-Yurei", "ids": ["Umi-Yurei"], "key": "token_umi_yurei"},
	{"phrase": "Kitsunebi", "ids": ["Kitsunebi"], "key": "token_kitsunebi"},
	{"phrase": "Yō Kotsus", "ids": ["Yo Kotsu"], "key": "token_yo_kotsu"},
	{"phrase": "Yō Kotsu", "ids": ["Yo Kotsu"], "key": "token_yo_kotsu"},
	{"phrase": "Kouyouki", "ids": ["Kouyouki"], "key": "token_kouyouki"},
	{"phrase": "Aka-Oni", "ids": ["Aka-Oni"], "key": "card_aka_oni"},
	{"phrase": "Ao-Oni", "ids": ["Ao-Oni"], "key": "card_ao_oni"},
	{"phrase": "Katar", "ids": ["Katar"], "key": "token_katar"},
	{"phrase": "Demon", "ids": ["Demon"], "key": "token_demon"},
	{"phrase": "Hiyos", "ids": ["Hiyo"], "key": "token_hiyo"},
	{"phrase": "Hiyo", "ids": ["Hiyo"], "key": "token_hiyo"},
	{"phrase": "Frog", "ids": ["Frog"], "key": "token_frog"},
]

## Narrow curse-pool phrases that link to the 4 Lost Paradise Curse token cards.
const CURSE_POOL_PHRASES: Array[String] = [
	"Curse Effect",
	"Status Effects",
	"Status Effect",
	"selected curse",
	"current curse effect",
	"current curse",
	"add a Curse",
]

## Phrases representing broad pools that must NEVER be highlighted or previewed.
const BROAD_POOL_EXCLUSIONS: Array[String] = [
	"random lp hero",
	"random lost paradise hero",
	"random veda hero",
	"random hero",
	"random artifact",
	"random spell",
	"random unit",
	"random card",
]


static func resolve_related_groups_for_card(card_data: CardData, card_by_id: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	if card_data == null or card_data.description.strip_edges().is_empty():
		return groups

	var raw_desc := card_data.description
	var lower_desc := raw_desc.to_lower()
	var seen_keys: Dictionary = {}

	# 1. Explicit quoted card references like "Mirror Familiars"
	var quote_regex := RegEx.new()
	quote_regex.compile("\"([^\"]+)\"")
	for qm in quote_regex.search_all(raw_desc):
		var quoted_name := qm.get_string(1).strip_edges()
		if quoted_name.is_empty():
			continue
		var matched_card := find_card_by_name_ci(quoted_name, card_by_id)
		if matched_card != null and matched_card.id != card_data.id:
			var g_key := "card_%s" % matched_card.id.to_lower().replace(" ", "_")
			if not seen_keys.has(g_key):
				seen_keys[g_key] = true
				var loc_name := LocalizationManagerScript.card_name(matched_card)
				var phrases: Array[String] = ["\"%s\"" % quoted_name, quoted_name]
				if not loc_name.is_empty() and not phrases.has(loc_name):
					phrases.append("\"%s\"" % loc_name)
					phrases.append(loc_name)
				groups.append({
					"key": g_key,
					"label": loc_name,
					"cards": [matched_card],
					"phrases": phrases,
				})

	# 2. Known specific token references (whole-word match on canonical English description)
	for entry in TOKEN_PHRASE_MAP:
		var phrase: String = str(entry["phrase"])
		var word_regex := RegEx.new()
		word_regex.compile("(?i)\\b%s\\b" % escape_regex_literal(phrase))
		if word_regex.search(raw_desc) == null:
			continue
		var resolved_cards: Array[CardData] = []
		for cid in entry["ids"]:
			var c_res: CardData = card_by_id.get(str(cid), null)
			if c_res != null and c_res.id != card_data.id:
				resolved_cards.append(c_res)
		if resolved_cards.is_empty() or resolved_cards.size() > MAX_NARROW_POOL_SIZE:
			continue
		var g_key := "card_%s" % resolved_cards[0].id.to_lower().replace(" ", "_")
		if not seen_keys.has(g_key):
			seen_keys[g_key] = true
			var primary_loc := LocalizationManagerScript.card_name(resolved_cards[0])
			var token_phrases: Array[String] = ["\"%s\"" % phrase, phrase]
			if not primary_loc.is_empty() and not token_phrases.has(primary_loc):
				token_phrases.append("\"%s\"" % primary_loc)
				token_phrases.append(primary_loc)
			groups.append({
				"key": g_key,
				"label": primary_loc if not primary_loc.is_empty() else phrase,
				"cards": resolved_cards,
				"phrases": token_phrases,
			})

	# 3. Narrow Curse / Status Effect queue tokens (4 Curse cards)
	# Only link when the card is NOT already one of the 4 Curse tokens itself.
	if not CURSE_TOKEN_IDS.has(card_data.id):
		var matched_curse_phrases: Array[String] = []
		for c_phrase in CURSE_POOL_PHRASES:
			if lower_desc.contains(c_phrase.to_lower()):
				matched_curse_phrases.append(c_phrase)
		if not matched_curse_phrases.is_empty():
			var curse_cards: Array[CardData] = []
			for cid in CURSE_TOKEN_IDS:
				var c_res: CardData = card_by_id.get(cid, null)
				if c_res != null:
					curse_cards.append(c_res)
			if not curse_cards.is_empty() and curse_cards.size() <= MAX_NARROW_POOL_SIZE:
				var curse_key := "pool_curses"
				if not seen_keys.has(curse_key):
					seen_keys[curse_key] = true
					var curse_word := LocalizationManagerScript.tr_text("UI_HUD_CURSE", "Curse")
					if not curse_word.is_empty() and not matched_curse_phrases.has(curse_word):
						matched_curse_phrases.append(curse_word)
					groups.append({
						"key": curse_key,
						"label": "%s (4)" % LocalizationManagerScript.tr_text("UI_HUD_CURSE", "Curse"),
						"cards": curse_cards,
						"phrases": matched_curse_phrases,
					})

	return groups


static func decorate_bbcode_with_links(bbcode: String, card_data: CardData, card_by_id: Dictionary) -> Dictionary:
	## Returns { "bbcode": String, "groups_by_key": Dictionary } where matching narrow
	## token/pool phrases are wrapped in clickable [url=related:<key>] tags (removing raw quotes).
	var groups := resolve_related_groups_for_card(card_data, card_by_id)
	var groups_by_key: Dictionary = {}
	if groups.is_empty():
		return {"bbcode": bbcode, "groups_by_key": groups_by_key}

	var result := bbcode
	var placeholders: Array[String] = []

	var use_boundaries := LocalizationManagerScript.uses_word_boundaries()
	for group in groups:
		var g_key: String = str(group["key"])
		groups_by_key[g_key] = group
		var phrases: Array = group.get("phrases", [])
		for raw_phrase in phrases:
			var phrase := str(raw_phrase)
			if phrase.is_empty():
				continue
			var display_clean := phrase.trim_prefix("\"").trim_suffix("\"")
			var pattern := "(?i)" + escape_regex_literal(phrase)
			if use_boundaries and not phrase.begins_with("\""):
				pattern = "(?i)\\b" + escape_regex_literal(phrase) + "\\b"
			var rgx := RegEx.new()
			if rgx.compile(pattern) != OK:
				continue
			var matches := rgx.search_all(result)
			if matches.is_empty():
				continue
			for i in range(matches.size() - 1, -1, -1):
				var m := matches[i]
				# Skip if inside an existing BBCode tag or [img]...[/img] / [url]...[/url] span
				if is_inside_bbcode_tag(result, m.get_start()) or is_inside_img_span(result, m.get_start()):
					continue
				var matched_text := m.get_string(0).trim_prefix("\"").trim_suffix("\"")
				if matched_text.is_empty():
					matched_text = display_clean
				var link_bb := "[url=related:%s][color=#7ce8ff][u][b]%s[/b][/u][/color][/url]" % [g_key, matched_text]
				var ph_idx := placeholders.size()
				placeholders.append(link_bb)
				result = result.substr(0, m.get_start()) + ("\uE010%d\uE011" % ph_idx) + result.substr(m.get_end())

	for idx in range(placeholders.size()):
		result = result.replace("\uE010%d\uE011" % idx, placeholders[idx])

	return {"bbcode": result, "groups_by_key": groups_by_key}


static func find_card_by_name_ci(card_name: String, card_by_id: Dictionary) -> CardData:
	if card_by_id.has(card_name):
		return card_by_id[card_name] as CardData
	var target := card_name.to_lower()
	for cid in card_by_id.keys():
		var c_res := card_by_id[cid] as CardData
		if c_res == null:
			continue
		if c_res.id.to_lower() == target or c_res.display_name.to_lower() == target:
			return c_res
	return null


static func is_inside_bbcode_tag(text: String, pos: int) -> bool:
	var last_open := text.rfind("[", pos)
	if last_open < 0:
		return false
	var last_close := text.rfind("]", pos)
	return last_open > last_close


static func is_inside_img_span(text: String, pos: int) -> bool:
	var last_img_open := text.rfind("[img", pos)
	if last_img_open < 0:
		return false
	var last_img_close := text.rfind("[/img]", pos)
	return last_img_open > last_img_close


static func escape_regex_literal(raw: String) -> String:
	var out := raw
	for ch in ["\\", ".", "+", "*", "?", "^", "$", "(", ")", "[", "]", "{", "}", "|"]:
		out = out.replace(ch, "\\" + ch)
	return out
