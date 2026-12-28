extends Node

## Multi-language localization manager backed by Godot's TranslationServer and CSV translations.
## Keeps CardData / BaseCard canonical English in memory and resolves localized text strictly at
## the UI presentation layer.

signal locale_changed(new_locale: String)

const DEFAULT_LOCALE: String = "en"
const PROFILE_CONFIG_PATH: String = "user://player_profile.cfg"

## Data-driven registry of supported locales.
## To add a language later: add its column to Shared/Localization/*.csv, add an entry here,
## and optionally point fallback_font_path to a compact script-specific subset font.
const SUPPORTED_LOCALES: Array[Dictionary] = [
	{
		"code": "en",
		"native_name": "English",
		"word_boundary_matching": true,
		"fallback_font_path": "",
	},
	{
		"code": "ko",
		"native_name": "Korean",
		"word_boundary_matching": false,
		"fallback_font_path": "res://Assets/Fonts/NotoSansKR-Regular.ttf",
	},
]

const TRANSLATION_PATHS: Array[String] = [
	"res://Shared/Localization/cards.en.translation",
	"res://Shared/Localization/cards.ko.translation",
	"res://Shared/Localization/ui_core.en.translation",
	"res://Shared/Localization/ui_core.ko.translation",
	"res://Shared/Localization/ui_guides.en.translation",
	"res://Shared/Localization/ui_guides.ko.translation",
]

const SERVER_ERROR_EXACT_MAP: Dictionary = {
	"It is not your turn!": "UI_ERR_NOT_YOUR_TURN",
	"Not your turn!": "UI_ERR_NOT_YOUR_TURN",
	"Not your turn.": "UI_ERR_NOT_YOUR_TURN",
	"Place your Emperor first!": "UI_ERR_PLACE_EMPEROR_FIRST",
	"Place Emperor first!": "UI_ERR_PLACE_EMPEROR_FIRST",
	"You must place your Emperor first!": "UI_ERR_PLACE_EMPEROR_FIRST",
	"Not enough AP!": "UI_ERR_NOT_ENOUGH_AP",
	"Not enough AP.": "UI_ERR_NOT_ENOUGH_AP",
	"Slot is occupied!": "UI_ERR_SLOT_OCCUPIED",
	"Slot is already occupied.": "UI_ERR_SLOT_OCCUPIED",
	"Invalid placement position!": "UI_ERR_INVALID_POSITION",
	"Invalid placement position.": "UI_ERR_INVALID_POSITION",
	"Card not found.": "UI_ERR_CARD_NOT_FOUND",
	"Your deck is empty!": "UI_ERR_DECK_EMPTY",
	"Extra draw already used this turn!": "UI_ERR_EXTRA_DRAW_USED",
	"Hand is full! (Max 10 cards)": "UI_ERR_HAND_FULL",
	"Not enough AP to flip! (Need 1 AP)": "UI_ERR_FLIP_NOT_ENOUGH_AP",
	"Cannot cast spell: It is not your turn.": "UI_ERR_SPELL_NOT_YOUR_TURN",
	"Cannot cast spell: You must place Emperor first.": "UI_ERR_SPELL_PLACE_EMPEROR",
	"Select a valid target unit to cast this spell.": "UI_ERR_SPELL_SELECT_TARGET",
	"Room not found.": "UI_ERR_ROOM_NOT_FOUND",
	"Incorrect password.": "UI_ERR_INCORRECT_PASSWORD",
	"Room is full.": "UI_ERR_ROOM_FULL",
	"Match already in progress.": "UI_ERR_MATCH_IN_PROGRESS",
	"Disconnected from server.": "UI_ERR_DISCONNECTED",
	"Connection timed out.": "UI_ERR_CONNECTION_TIMEOUT",
}

const BASE_FONT_PATHS: Array[String] = [
	"res://Assets/Fonts/NotoSans-Regular.ttf",
	"res://Assets/Fonts/Ca_font-Regular.ttf",
	"res://Assets/Fonts/Righteous-Regular.ttf",
	"res://Tools/Righteous-Regular.ttf",
]

static var loaded_font_cache: Dictionary = {}
static var patched_base_fonts: Array[FontFile] = []
static var current_locale_code: String = DEFAULT_LOCALE


func _ready() -> void:
	ensure_translations_loaded()
	var saved_locale: String = load_saved_locale()
	set_locale(saved_locale, false)


static func ensure_translations_loaded() -> void:
	for res_path in TRANSLATION_PATHS:
		if not ResourceLoader.exists(res_path):
			continue
		var loaded_tr := load(res_path) as Translation
		if loaded_tr != null:
			TranslationServer.add_translation(loaded_tr)


static func get_supported_locales() -> Array[Dictionary]:
	return SUPPORTED_LOCALES


static func get_locale_entry(locale_code: String) -> Dictionary:
	var clean_code: String = normalize_locale_code(locale_code)
	for entry in SUPPORTED_LOCALES:
		if str(entry.get("code", "")) == clean_code:
			return entry
	return SUPPORTED_LOCALES[0]


static func normalize_locale_code(locale_code: String) -> String:
	var trimmed: String = locale_code.strip_edges()
	if trimmed.is_empty():
		return DEFAULT_LOCALE
	for entry in SUPPORTED_LOCALES:
		var code: String = str(entry.get("code", ""))
		if code.to_lower() == trimmed.to_lower():
			return code
	var short_prefix: String = trimmed.split("_")[0].split("-")[0].to_lower()
	for entry in SUPPORTED_LOCALES:
		var code: String = str(entry.get("code", ""))
		if code.to_lower() == short_prefix:
			return code
	return DEFAULT_LOCALE


static func get_current_locale() -> String:
	var server_locale: String = TranslationServer.get_locale()
	if not server_locale.is_empty():
		return normalize_locale_code(server_locale)
	return current_locale_code


static func uses_word_boundaries(locale_code: String = "") -> bool:
	var target_locale: String = get_current_locale() if locale_code.is_empty() else normalize_locale_code(locale_code)
	var entry: Dictionary = get_locale_entry(target_locale)
	return bool(entry.get("word_boundary_matching", true))


static func get_locale_font_path(locale_code: String = "") -> String:
	var target_locale: String = get_current_locale() if locale_code.is_empty() else normalize_locale_code(locale_code)
	var entry: Dictionary = get_locale_entry(target_locale)
	return str(entry.get("fallback_font_path", ""))


static func load_saved_locale() -> String:
	var config := ConfigFile.new()
	if config.load(PROFILE_CONFIG_PATH) != OK:
		return DEFAULT_LOCALE
	var saved_locale: String = str(config.get_value("settings", "locale", DEFAULT_LOCALE)).strip_edges()
	return normalize_locale_code(saved_locale)


static func save_locale(locale_code: String) -> void:
	var clean_code: String = normalize_locale_code(locale_code)
	var config := ConfigFile.new()
	config.load(PROFILE_CONFIG_PATH)
	config.set_value("settings", "locale", clean_code)
	config.save(PROFILE_CONFIG_PATH)


func set_locale(locale_code: String, persist: bool = true) -> void:
	var clean_code: String = normalize_locale_code(locale_code)
	current_locale_code = clean_code
	TranslationServer.set_locale(clean_code)
	apply_locale_fonts(clean_code)
	if persist:
		save_locale(clean_code)
	locale_changed.emit(clean_code)


static func apply_locale_fonts(locale_code: String = "") -> void:
	var target_locale: String = get_current_locale() if locale_code.is_empty() else normalize_locale_code(locale_code)
	var fallback_path: String = get_locale_font_path(target_locale)
	if fallback_path.is_empty() or not ResourceLoader.exists(fallback_path):
		return
	var locale_font: FontFile = loaded_font_cache.get(fallback_path, null) as FontFile
	if locale_font == null:
		locale_font = load(fallback_path) as FontFile
		if locale_font == null:
			return
		loaded_font_cache[fallback_path] = locale_font

	for base_path in BASE_FONT_PATHS:
		if not ResourceLoader.exists(base_path):
			continue
		var base_font := load(base_path) as FontFile
		if base_font != null and not base_font.fallbacks.has(locale_font):
			var next_fallbacks: Array[Font] = base_font.fallbacks.duplicate()
			next_fallbacks.append(locale_font)
			base_font.fallbacks = next_fallbacks
			if not patched_base_fonts.has(base_font):
				patched_base_fonts.append(base_font)


static func populate_locale_option_button(option_button: OptionButton) -> void:
	if not is_instance_valid(option_button):
		return
	option_button.clear()
	var active_code: String = get_current_locale()
	var selected_index: int = 0
	for index in range(SUPPORTED_LOCALES.size()):
		var entry: Dictionary = SUPPORTED_LOCALES[index]
		var code: String = str(entry.get("code", DEFAULT_LOCALE))
		var native_name: String = str(entry.get("native_name", code))
		option_button.add_item(native_name, index)
		option_button.set_item_metadata(index, code)
		if code == active_code:
			selected_index = index
	option_button.select(selected_index)


static func get_option_button_locale_code(option_button: OptionButton, item_index: int) -> String:
	if not is_instance_valid(option_button) or item_index < 0 or item_index >= option_button.item_count:
		return DEFAULT_LOCALE
	return normalize_locale_code(str(option_button.get_item_metadata(item_index)))


static func tr_text(key: String, default_text: String = "") -> String:
	if key.is_empty():
		return default_text
	var translated: String = TranslationServer.translate(key)
	if not translated.strip_edges().is_empty() and translated != key:
		return translated
	# Explicit fallback to English translation object when current locale omits or leaves key blank.
	var en_fallback: String = lookup_in_locale(key, DEFAULT_LOCALE)
	if not en_fallback.strip_edges().is_empty() and en_fallback != key:
		return en_fallback
	return default_text if not default_text.is_empty() else key


static func tr_fmt(key: String, args: Dictionary, default_template: String = "") -> String:
	var template: String = tr_text(key, default_template)
	return template.format(args)


static func lookup_in_locale(key: String, locale_code: String) -> String:
	var translation_obj: Translation = TranslationServer.get_translation_object(locale_code)
	if translation_obj != null:
		var msg: String = translation_obj.get_message(key)
		if not msg.strip_edges().is_empty():
			return msg
	return ""


static func card_key_base(card_id: String) -> String:
	var upper: String = card_id.strip_edges().to_upper()
	var out: String = ""
	var prev_underscore: bool = false
	for i in range(upper.length()):
		var code: int = upper.unicode_at(i)
		var is_alnum: bool = (code >= 48 and code <= 57) or (code >= 65 and code <= 90)
		if is_alnum:
			out += upper.substr(i, 1)
			prev_underscore = false
		elif not prev_underscore and not out.is_empty():
			out += "_"
			prev_underscore = true
	while out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	return "CARD_" + out


static func card_name(card_data: CardData) -> String:
	if card_data == null:
		return ""
	var fallback: String = card_data.display_name if not card_data.display_name.is_empty() else card_data.id
	return card_name_by_id(card_data.id, fallback)


static func card_name_by_id(card_id: String, fallback_name: String = "") -> String:
	var fallback: String = fallback_name if not fallback_name.is_empty() else card_id
	if card_id.strip_edges().is_empty():
		return fallback
	return tr_text(card_key_base(card_id) + "_NAME", fallback)


static func card_char(card_data: CardData) -> String:
	if card_data == null or card_data.character_name.strip_edges().is_empty():
		return ""
	return tr_text(card_key_base(card_data.id) + "_CHAR", card_data.character_name)


static func card_desc(card_data: CardData) -> String:
	if card_data == null or card_data.description.strip_edges().is_empty():
		return ""
	return tr_text(card_key_base(card_data.id) + "_DESC", card_data.description)


static func card_desc_by_id(card_id: String, fallback_desc: String = "") -> String:
	if card_id.strip_edges().is_empty():
		return fallback_desc
	return tr_text(card_key_base(card_id) + "_DESC", fallback_desc)


static func translate_server_error(raw_message: String) -> String:
	var trimmed: String = raw_message.strip_edges()
	if trimmed.is_empty():
		return ""
	if SERVER_ERROR_EXACT_MAP.has(trimmed):
		return tr_text(str(SERVER_ERROR_EXACT_MAP[trimmed]), trimmed)
	var ap_regex := RegEx.new()
	ap_regex.compile("^Not enough AP(?: to draw)?! \\(Need (\\d+) AP\\)$")
	var ap_match := ap_regex.search(trimmed)
	if ap_match != null:
		return tr_fmt("UI_ERR_NOT_ENOUGH_AP_NEED", {"cost": int(ap_match.get_string(1))}, trimmed)
	return trimmed
