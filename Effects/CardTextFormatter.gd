class_name CardTextFormatter
extends RefCounted

## Formats card description text into RichTextLabel BBCode with inline keyword/status icons.
## Supports both explicit tokens (e.g. `{face_up}`, `{set}`, `{taunt}`) and automatic
## keyword decoration (e.g. "Face-Up", "Sacred Shield", "Paralysis").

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

## Ordered longest-phrase-first so multi-word keywords match before single words.
const AUTO_KEYWORDS: Array[Dictionary] = [
	{"pattern": "\\bCan't Actively Attack\\b", "token": "cant_actively_attack"},
	{"pattern": "\\bIgnore Retaliation\\b", "token": "ignore_retaliation"},
	{"pattern": "\\bSacred Shield\\b", "token": "sacred_shield"},
	{"pattern": "\\bDebuff Immune\\b", "token": "debuff_immune"},
	{"pattern": "\\bCurse Immune\\b", "token": "curse_immune"},
	{"pattern": "\\bDamage Immune\\b", "token": "damage_immune"},
	{"pattern": "\\bFace-Up\\b|\\bFace Up\\b|\\bFaceUp\\b", "token": "face_up"},
	{"pattern": "\\bFace-Down\\b|\\bFace Down\\b|\\bFaceDown\\b", "token": "set"},
	{"pattern": "\\bUntargetable\\b", "token": "untargetable"},
	{"pattern": "\\bInvisibility\\b", "token": "invisibility"},
	{"pattern": "\\bParalysis\\b|\\bParalyzed\\b", "token": "paralysis"},
	{"pattern": "\\bBlindness\\b|\\bBlinded\\b|\\bBlind\\b", "token": "blindness"},
	{"pattern": "\\bGrounded\\b", "token": "grounded"},
	{"pattern": "\\bSlumber\\b|\\bSleeping\\b", "token": "slumber"},
	{"pattern": "\\bSilenced\\b|\\bSilence\\b", "token": "silence"},
	{"pattern": "\\bCrippled\\b", "token": "crippled"},
	{"pattern": "\\bFlipped\\b", "token": "flipped"},
	{"pattern": "\\bCharge\\b", "token": "charge"},
	{"pattern": "\\bTaunt\\b", "token": "taunt"},
]


static func format_description(raw_text: String, icon_size: int = 16, auto_decorate_keywords: bool = true) -> String:
	if raw_text.is_empty():
		return ""
	var text := raw_text

	# 1. Replace explicit {token} markers with temporary placeholders so auto-decoration won't double-tag them.
	var placeholders: Array[String] = []
	var token_regex := RegEx.new()
	token_regex.compile("\\{([A-Za-z0-9_]+)\\}")
	var token_matches := token_regex.search_all(text)
	for i in range(token_matches.size() - 1, -1, -1):
		var m := token_matches[i]
		var key := m.get_string(1).to_lower()
		if ICON_TOKENS.has(key):
			var img_tag := make_img_tag(str(ICON_TOKENS[key]), icon_size)
			var after_text := text.substr(m.get_end()).lstrip(" ")
			if (key == "face_up" or key == "faceup") and not (
				after_text.to_lower().begins_with("face up")
				or after_text.to_lower().begins_with("face-up")
				or after_text.to_lower().begins_with("faceup")
			):
				img_tag = "%s [b]Face Up[/b]" % img_tag
			var ph_idx := placeholders.size()
			placeholders.append(img_tag)
			text = text.substr(0, m.get_start()) + ("\uE000%d\uE001" % ph_idx) + text.substr(m.get_end())

	# 2. Auto-decorate plain-text keyword mentions (skipping any word immediately preceded by an explicit icon token).
	if auto_decorate_keywords:
		for entry in AUTO_KEYWORDS:
			var kw_regex := RegEx.new()
			kw_regex.compile("(?i)" + str(entry["pattern"]))
			var kw_matches := kw_regex.search_all(text)
			if kw_matches.is_empty():
				continue
			var icon_path: String = str(ICON_TOKENS[str(entry["token"])])
			for i in range(kw_matches.size() - 1, -1, -1):
				var m := kw_matches[i]
				var prefix := text.substr(maxi(0, m.get_start() - 6), mini(6, m.get_start()))
				if prefix.contains("\uE001"):
					# Explicit icon already sits right before this keyword — just bold the keyword.
					var bold_only := "[b]%s[/b]" % m.get_string(0)
					var ph_b := placeholders.size()
					placeholders.append(bold_only)
					text = text.substr(0, m.get_start()) + ("\uE000%d\uE001" % ph_b) + text.substr(m.get_end())
				else:
					var replacement := "%s [b]%s[/b]" % [make_img_tag(icon_path, icon_size), m.get_string(0)]
					var ph_idx := placeholders.size()
					placeholders.append(replacement)
					text = text.substr(0, m.get_start()) + ("\uE000%d\uE001" % ph_idx) + text.substr(m.get_end())

	# 3. Restore all placeholders back to BBCode.
	for idx in range(placeholders.size()):
		text = text.replace("\uE000%d\uE001" % idx, placeholders[idx])
	return text


static func make_img_tag(icon_path: String, icon_size: int) -> String:
	return "[img=%dx%d]%s[/img]" % [icon_size, icon_size, icon_path]
