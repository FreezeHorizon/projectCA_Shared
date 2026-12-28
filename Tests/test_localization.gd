extends SceneTree

## Targeted headless unit tests for multi-language LocalizationManager, CardTextFormatter,
## CardKeywordGlossary, CardRelatedLinks, DeckValidator, and Hangul fallback font coverage.

const LocalizationManagerScript := preload("res://Shared/Localization/LocalizationManager.gd")
const CardTextFormatterScript := preload("res://Shared/Effects/CardTextFormatter.gd")
const CardKeywordGlossaryScript := preload("res://Shared/Effects/CardKeywordGlossary.gd")
const CardRelatedLinksScript := preload("res://Shared/Effects/CardRelatedLinks.gd")
const DeckValidatorScript := preload("res://Shared/Deck/DeckValidator.gd")
const DeckDataScript := preload("res://Shared/Deck/DeckData.gd")
const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")

var pass_count: int = 0
var fail_count: int = 0


func _init() -> void:
	LocalizationManagerScript.ensure_translations_loaded()
	run_all_tests()
	print("========================================")
	print("Localization Test Summary: %d PASSED, %d FAILED" % [pass_count, fail_count])
	print("========================================")
	quit(0 if fail_count == 0 else 1)


func assert_true(condition: bool, label: String, details: String = "") -> void:
	if condition:
		pass_count += 1
		print("[PASS] %s" % label)
	else:
		fail_count += 1
		print("[FAIL] %s%s" % [label, (" — " + details) if not details.is_empty() else ""])


func set_test_locale(locale_code: String) -> void:
	TranslationServer.set_locale(locale_code)
	LocalizationManagerScript.current_locale_code = locale_code
	LocalizationManagerScript.apply_locale_fonts(locale_code)


func run_all_tests() -> void:
	test_locale_registry_and_matching_modes()
	test_lp_prefilled_korean_and_canonical_identity()
	test_blank_ko_fallback_to_english()
	test_card_text_formatter_en_and_ko()
	test_keyword_glossary_en_and_ko()
	test_related_links_en_and_ko()
	test_deck_validator_en_and_ko()
	test_server_error_translation()
	test_hangul_font_fallback_and_glyphs()


func test_locale_registry_and_matching_modes() -> void:
	var locales: Array[Dictionary] = LocalizationManagerScript.get_supported_locales()
	assert_true(locales.size() >= 2, "Registry has at least 2 locales (en, ko)")
	assert_true(LocalizationManagerScript.uses_word_boundaries("en") == true, "English uses word-boundary matching")
	assert_true(LocalizationManagerScript.uses_word_boundaries("ko") == false, "Korean uses substring matching (no \\b)")


func test_lp_prefilled_korean_and_canonical_identity() -> void:
	var emp := CardCatalog.find_card_template("Emperor of Lost Paradise")
	var curse_para := CardCatalog.find_card_template("Curse: Paralysis")
	var ashmodai := CardCatalog.find_card_template("Ashmodai")
	var mulciber := CardCatalog.find_card_template("Mulciber")
	assert_true(emp != null and curse_para != null and ashmodai != null and mulciber != null, "Loaded LP CardData .tres fixtures")
	if emp == null or curse_para == null or ashmodai == null or mulciber == null:
		return

	set_test_locale("en")
	assert_true(LocalizationManagerScript.card_name(emp) == "Emperor of Lost Paradise", "EN Emperor name matches")

	set_test_locale("ko")
	assert_true(LocalizationManagerScript.card_name(emp) == "실낙원 군주", "KO LP Emperor pre-filled correctly", LocalizationManagerScript.card_name(emp))
	assert_true(LocalizationManagerScript.card_name(curse_para) == "저주：마비", "KO Curse: Paralysis pre-filled without index shift", LocalizationManagerScript.card_name(curse_para))
	assert_true(LocalizationManagerScript.card_name(ashmodai) == "아쉬모다이", "KO Ashmodai pre-filled without index shift", LocalizationManagerScript.card_name(ashmodai))
	assert_true(LocalizationManagerScript.card_name(mulciber) == "마르시바", "KO Mulciber (end of LP table) aligned with 0 shift", LocalizationManagerScript.card_name(mulciber))
	# Canonical in-memory fields must stay untouched
	assert_true(emp.id == "Emperor of Lost Paradise" and emp.display_name == "Emperor of Lost Paradise", "CardData canonical id & display_name remain English in memory")


func test_blank_ko_fallback_to_english() -> void:
	set_test_locale("ko")
	# Blood Offering has no entry in LP_Database_KR.gd, so its ko cell is intentionally blank
	var blood_offering := LocalizationManagerScript.card_name_by_id("Blood Offering", "Blood Offering")
	assert_true(blood_offering == "Blood Offering", "Blank ko card name falls back cleanly to English", blood_offering)
	# ui_guides.csv ko cells are intentionally blank -> must fall back to English
	var tut_title := LocalizationManagerScript.tr_text("TUTORIAL_SLIDE_1_TITLE")
	assert_true(tut_title == "1 / 6 - Match Goal & AP Economy", "Blank ko guide string falls back cleanly to English", tut_title)


func test_card_text_formatter_en_and_ko() -> void:
	set_test_locale("en")
	var en_out := CardTextFormatterScript.format_description("Battlecry: Give a {face_up} ally {taunt} Taunt.", 16, true, "#7fd8ff")
	assert_true(en_out.contains("[img=16x16]res://Assets/StatusIcons/face_up.png[/img] [color=#7fd8ff]Face Up[/color]"), "EN {face_up} expands with localized Face Up + cyan highlight", en_out)
	assert_true(en_out.contains("[color=#7fd8ff]Battlecry:[/color]"), "EN Battlecry highlighted in cyan", en_out)
	assert_true(en_out.contains("[img=16x16]res://Assets/StatusIcons/taunt.png[/img]"), "EN {taunt} icon preserved", en_out)

	set_test_locale("ko")
	var ko_out := CardTextFormatterScript.format_description("전투의 함성: {face_up} 아군에게 도발을 부여하고 신성한 방패를 얻습니다.", 16, true, "#7fd8ff")
	assert_true(ko_out.contains("[img=16x16]res://Assets/StatusIcons/face_up.png[/img] [color=#7fd8ff]앞면[/color]"), "KO {face_up} expands with localized 앞면 + cyan highlight", ko_out)
	assert_true(ko_out.contains("[color=#7fd8ff]전투의 함성:[/color]"), "KO Battlecry trigger highlighted", ko_out)
	assert_true(ko_out.contains("[img=16x16]res://Assets/StatusIcons/taunt.png[/img] [color=#7fd8ff]도발[/color]을"), "KO Taunt with particle (도발을) decorated via substring matching", ko_out)
	assert_true(ko_out.contains("[img=16x16]res://Assets/StatusIcons/sacred_shield.png[/img] [color=#7fd8ff]신성한 방패[/color]를"), "KO Sacred Shield with particle decorated", ko_out)


func test_keyword_glossary_en_and_ko() -> void:
	set_test_locale("en")
	var en_dec := CardKeywordGlossaryScript.decorate_bbcode_with_keywords("Battlecry: Gain Taunt and Sacred Shield.")
	assert_true(en_dec.contains("[url=keyword:battlecry]"), "EN glossary links Battlecry", en_dec)
	assert_true(en_dec.contains("[url=keyword:taunt]"), "EN glossary links Taunt", en_dec)
	assert_true(en_dec.contains("[url=keyword:sacred_shield]"), "EN glossary links Sacred Shield", en_dec)

	set_test_locale("ko")
	var ko_dec := CardKeywordGlossaryScript.decorate_bbcode_with_keywords("전투의 함성: 도발을 얻고 실명에 면역입니다.")
	assert_true(ko_dec.contains("[url=keyword:battlecry]전투의 함성:[/url]"), "KO glossary links 전투의 함성:", ko_dec)
	assert_true(ko_dec.contains("[url=keyword:taunt]도발[/url]을"), "KO glossary links 도발 before Korean particle", ko_dec)
	assert_true(ko_dec.contains("[url=keyword:blindness]실명[/url]에"), "KO glossary links 실명 before Korean particle", ko_dec)

	var entries := CardKeywordGlossaryScript.collect_glossary_entries_for_text("전투의 함성: 도발을 얻습니다.", [GameConstantsScript.StatusType.SACRED_SHIELD])
	var titles: Array[String] = []
	for e in entries:
		titles.append(str(e.get("title", "")))
	assert_true(titles.has("전투의 함성") and titles.has("도발") and titles.has("신성한 방패"), "KO collect_glossary_entries_for_text returns localized titles from text + active statuses", str(titles))


func test_related_links_en_and_ko() -> void:
	var frog := CardData.new()
	frog.id = "Frog"
	frog.display_name = "Frog"
	var poison := CardData.new()
	poison.id = "Mutating Poison"
	poison.display_name = "Mutating Poison"
	poison.description = "Transform an enemy Hero into a 1/1 Frog."
	var lookup := {"Frog": frog, "Mutating Poison": poison}

	set_test_locale("en")
	var en_groups := CardRelatedLinksScript.resolve_related_groups_for_card(poison, lookup)
	assert_true(en_groups.size() == 1 and str(en_groups[0].get("label", "")) == "Frog", "EN CardRelatedLinks resolves Frog", str(en_groups))

	set_test_locale("ko")
	var ko_groups := CardRelatedLinksScript.resolve_related_groups_for_card(poison, lookup)
	assert_true(ko_groups.size() == 1 and str(ko_groups[0].get("label", "")) == "개구리", "KO CardRelatedLinks resolves via canonical English & displays localized 개구리", str(ko_groups))
	var ko_linked := CardRelatedLinksScript.decorate_bbcode_with_links("적 영웅 하나를 1/1 개구리로 변신시킵니다.", poison, lookup)
	assert_true(str(ko_linked.get("bbcode", "")).contains("[url=related:card_frog]"), "KO CardRelatedLinks decorates localized 개구리 link", str(ko_linked))


func test_deck_validator_en_and_ko() -> void:
	var deck := DeckDataScript.new()
	deck.emperor_id = "Emperor of Lost Paradise"
	deck.card_ids = ["Curse"]
	var emp := CardData.new()
	emp.id = "Emperor of Lost Paradise"
	emp.display_name = "Emperor of Lost Paradise"
	emp.card_type = GameConstantsScript.CardType.EMPEROR
	emp.faction = GameConstantsScript.Faction.LP
	var curse := CardData.new()
	curse.id = "Curse"
	curse.display_name = "Curse"
	curse.card_type = GameConstantsScript.CardType.SPELL
	curse.faction = GameConstantsScript.Faction.LP
	var lookup := {"Emperor of Lost Paradise": emp, "Curse": curse}

	set_test_locale("en")
	var en_res := DeckValidatorScript.validate_deck(deck, lookup)
	assert_true(not bool(en_res["valid"]) and str(en_res["errors"][0]).contains("Deck must contain exactly 30 cards"), "EN DeckValidator returns English size error", str(en_res))

	set_test_locale("ko")
	var ko_res := DeckValidatorScript.validate_deck(deck, lookup)
	assert_true(not bool(ko_res["valid"]) and str(ko_res["errors"][0]).contains("정확히 30장"), "KO DeckValidator returns Korean size error", str(ko_res))


func test_server_error_translation() -> void:
	set_test_locale("ko")
	var err_turn := LocalizationManagerScript.translate_server_error("It is not your turn!")
	assert_true(err_turn == "당신의 턴이 아닙니다!", "KO server error exact mapping works", err_turn)
	var err_ap := LocalizationManagerScript.translate_server_error("Not enough AP to draw! (Need 4 AP)")
	assert_true(err_ap == "AP가 부족합니다! (4 AP 필요)", "KO server error parameterized AP mapping works", err_ap)


func test_hangul_font_fallback_and_glyphs() -> void:
	set_test_locale("ko")
	var kr_font := load("res://Assets/Fonts/NotoSansKR-Regular.ttf") as FontFile
	var base_font := load("res://Assets/Fonts/NotoSans-Regular.ttf") as FontFile
	assert_true(kr_font != null, "NotoSansKR-Regular.ttf loads cleanly")
	if kr_font == null or base_font == null:
		return
	assert_true(base_font.fallbacks.has(kr_font), "NotoSans-Regular.ttf has NotoSansKR-Regular.ttf attached as fallback in ko")
	var sample_chars := ["실", "낙", "원", "군", "주", "도", "발", "전", "투", "한", "국", "어"]
	var missing: Array[String] = []
	for ch in sample_chars:
		if not kr_font.has_char(ch.unicode_at(0)):
			missing.append(ch)
	assert_true(missing.is_empty(), "NotoSansKR-Regular.ttf contains all tested Hangul glyphs", "Missing: %s" % str(missing))
