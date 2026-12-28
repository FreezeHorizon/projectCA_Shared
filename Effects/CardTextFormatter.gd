class_name CardTextFormatter
extends RefCounted

## Formats card description text into RichTextLabel BBCode with inline keyword/status icons
## and optional highlight coloring. Uses CardKeywordGlossary + LocalizationManager so both
## explicit {tokens} and plain-text keyword decoration work across space-separated and CJK locales.

const LocalizationManagerScript := preload("res://Shared/Localization/LocalizationManager.gd")
const CardKeywordGlossaryScript := preload("res://Shared/Effects/CardKeywordGlossary.gd")

const ICON_TOKENS: Dictionary = {
	"face_up": "res://Assets/StatusIcons/face_up.png",
	"faceup": "res://Assets/StatusIcons/face_up.png",
	"set": "res://Assets/StatusIcons/set.png",
	"face_down": "res://Assets/StatusIcons/set.png",
	"facedown": "res://Assets/StatusIcons/set.png",
	"flipped": "res://Assets/StatusIcons/flipped.png",
	"flip": "res://Assets/StatusIcons/flipped.png",
	"charge": "res://Assets/StatusIcons/charge.png",
	"taunt": "res://Assets/StatusIcons/taunt.png",
	"sacred_shield": "res://Assets/StatusIcons/sacred_shield.png",
	"shield": "res://Assets/StatusIcons/sacred_shield.png",
	"invisibility": "res://Assets/StatusIcons/invisibility.png",
	"invis": "res://Assets/StatusIcons/invisibility.png",
	"untargetable": "res://Assets/StatusIcons/untargetable.png",
	"blindness": "res://Assets/StatusIcons/blindness.png",
	"blind": "res://Assets/StatusIcons/blindness.png",
	"grounded": "res://Assets/StatusIcons/grounded.png",
	"paralysis": "res://Assets/StatusIcons/paralysis.png",
	"paralyzed": "res://Assets/StatusIcons/paralysis.png",
	"slumber": "res://Assets/StatusIcons/slumber.png",
	"sleep": "res://Assets/StatusIcons/slumber.png",
	"sleeping": "res://Assets/StatusIcons/slumber.png",
	"silence": "res://Assets/StatusIcons/silence.png",
	"silenced": "res://Assets/StatusIcons/silence.png",
	"crippled": "res://Assets/StatusIcons/crippled.png",
	"debuff_immune": "res://Assets/StatusIcons/debuff_immune.png",
	"curse_immune": "res://Assets/StatusIcons/curse_immune.png",
	"damage_immune": "res://Assets/StatusIcons/damage_immune.png",
	"ignore_retaliation": "res://Assets/StatusIcons/ignore_retaliation.png",
	"cant_actively_attack": "res://Assets/StatusIcons/cant_actively_attack.png",
}


static func format_description(
	raw_text: String,
	icon_size: int = 16,
	auto_decorate_keywords: bool = true,
	highlight_color: String = ""
) -> String:
	if raw_text.is_empty():
		return ""
	var text := raw_text

	# 1. Replace explicit {token} markers with temporary placeholders so auto-decoration won't double-tag them.
	var placeholders: Array[String] = []
	var token_regex := RegEx.new()
	token_regex.compile("\\{([A-Za-z0-9_]+)\\}")
	var token_matches := token_regex.search_all(text)
	var face_up_entry := CardKeywordGlossaryScript.get_entry_by_id("face_up")
	var face_up_aliases := CardKeywordGlossaryScript.get_localized_aliases(face_up_entry)
	var face_up_label: String = str(face_up_entry.get("title", "Face Up"))

	for i in range(token_matches.size() - 1, -1, -1):
		var m := token_matches[i]
		var key := m.get_string(1).to_lower()
		if ICON_TOKENS.has(key):
			var img_tag := make_img_tag(str(ICON_TOKENS[key]), icon_size)
			var after_text := text.substr(m.get_end()).lstrip(" ")
			if (key == "face_up" or key == "faceup") and not starts_with_any_alias(after_text, face_up_aliases):
				var decorated_label: String = wrap_keyword_text(face_up_label, highlight_color)
				img_tag = "%s %s" % [img_tag, decorated_label]
			var ph_idx := placeholders.size()
			placeholders.append(img_tag)
			text = text.substr(0, m.get_start()) + ("\uE000%d\uE001" % ph_idx) + text.substr(m.get_end())

	# 2. Auto-decorate plain-text keyword mentions using locale-aware glossary patterns.
	if auto_decorate_keywords:
		for entry in CardKeywordGlossaryScript.KEYWORD_ENTRIES:
			var icon_path: String = str(entry.get("icon", ""))
			# Without highlight_color, only auto-decorate entries that have an icon (preserving existing styling).
			if highlight_color.is_empty() and icon_path.is_empty():
				continue
			# Skip generic "Set" / "face_down" plain-text icon injection when no highlight color is requested
			# to avoid decorating the English verb "set" in sentences.
			var kw_id: String = str(entry.get("id", ""))
			if kw_id == "face_down" and highlight_color.is_empty():
				continue
			var kw_regex := CardKeywordGlossaryScript.get_entry_regex(entry)
			if kw_regex == null:
				continue
			var kw_matches := kw_regex.search_all(text)
			if kw_matches.is_empty():
				continue
			for i in range(kw_matches.size() - 1, -1, -1):
				var m := kw_matches[i]
				var start_pos := m.get_start()
				var matched_word := m.get_string(0)
				var prefix := text.substr(maxi(0, start_pos - 6), mini(6, start_pos))
				var styled_word := wrap_keyword_text(matched_word, highlight_color)
				var replacement := styled_word
				if not icon_path.is_empty() and not prefix.contains("\uE001"):
					replacement = "%s %s" % [make_img_tag(icon_path, icon_size), styled_word]
				var ph_idx := placeholders.size()
				placeholders.append(replacement)
				text = text.substr(0, start_pos) + ("\uE000%d\uE001" % ph_idx) + text.substr(m.get_end())

	# 3. Restore all placeholders back to BBCode.
	for idx in range(placeholders.size()):
		text = text.replace("\uE000%d\uE001" % idx, placeholders[idx])
	return text


static func starts_with_any_alias(text: String, aliases: Array[String]) -> bool:
	var lower_text: String = text.to_lower()
	for alias in aliases:
		if not alias.is_empty() and lower_text.begins_with(alias.to_lower()):
			return true
	return false


static func wrap_keyword_text(word: String, highlight_color: String) -> String:
	if highlight_color.is_empty():
		return "[b]%s[/b]" % word
	return "[color=%s]%s[/color]" % [highlight_color, word]


static func make_img_tag(icon_path: String, icon_size: int) -> String:
	return "[img=%dx%d]%s[/img]" % [icon_size, icon_size, icon_path]
