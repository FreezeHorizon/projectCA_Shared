extends SceneTree

## Headless unit tests for Shared DeckData & DeckValidator rules.
## Run: godot --headless --path . --script res://Shared/Tests/test_deck_system.gd

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const DeckDataScript := preload("res://Shared/Deck/DeckData.gd")
const DeckValidatorScript := preload("res://Shared/Deck/DeckValidator.gd")

var tests_run: int = 0
var tests_failed: int = 0
var current_test_failed: bool = false


func _init() -> void:
	call_deferred("run_all_tests")


func run_all_tests() -> void:
	var all_cards := CardCatalog.load_all_cards()
	var card_lookup: Dictionary = {}
	for card_item in all_cards:
		if card_item != null and not card_item.id.is_empty():
			card_lookup[card_item.id] = card_item

	run_test("starter_decks_pass_authoritative_validation", func() -> void:
		test_starter_decks_pass_authoritative_validation(card_lookup)
	)
	run_test("copy_limits_b_n_r_sr_ssr", func() -> void:
		test_copy_limits_b_n_r_sr_ssr(card_lookup)
	)
	run_test("rejects_tokens_emperors_and_off_faction_cards", func() -> void:
		test_rejects_tokens_emperors_and_off_faction_cards(card_lookup)
	)
	run_test("deck_serialization_and_lp_curse_queue_sanitization", func() -> void:
		test_deck_serialization_and_lp_curse_queue_sanitization(card_lookup)
	)
	run_test("every_deckable_card_has_unique_pca3_share_code", func() -> void:
		test_every_deckable_card_has_unique_pca3_share_code(all_cards)
	)

	print("=== Deck System Tests: %d run, %d failed ===" % [tests_run, tests_failed])
	quit(0 if tests_failed == 0 else 1)


func test_every_deckable_card_has_unique_pca3_share_code(all_cards: Array) -> void:
	var share_registry_script: GDScript = load("res://Shared/Deck/CardShareRegistry.gd") as GDScript
	var seen_codes: Dictionary = {}
	for card_item in all_cards:
		if card_item == null or card_item.id.is_empty() or card_item.is_token:
			continue
		var share_code: int = int(share_registry_script.call("get_code_for_card_id", card_item.id))
		assert_true(share_code > 0 and share_code <= 255, "Card '%s' has no PCA3 share code (append it to CardShareRegistry.gd)." % card_item.id)
		if share_code > 0:
			assert_true(not seen_codes.has(share_code), "PCA3 code %d reused by '%s' and '%s'." % [share_code, card_item.id, str(seen_codes.get(share_code, ""))])
			seen_codes[share_code] = card_item.id
			assert_true(str(share_registry_script.call("get_card_id_for_code", share_code)) == card_item.id, "PCA3 reverse lookup failed for '%s'." % card_item.id)


func run_test(test_name: String, test_fn: Callable) -> void:
	tests_run += 1
	current_test_failed = false
	test_fn.call()
	if current_test_failed:
		tests_failed += 1
		print("  [FAIL] %s" % test_name)
	else:
		print("  [PASS] %s" % test_name)


func assert_true(condition: bool, message: String) -> void:
	if not condition:
		current_test_failed = true
		print("    ASSERT FAILED: %s" % message)


func make_temp_card(
	card_id: String,
	faction: GameConstants.Faction,
	rarity: GameConstants.Rarity,
	card_type: GameConstants.CardType = GameConstants.CardType.HERO,
	is_token: bool = false
) -> CardData:
	var card_res := CardData.new()
	card_res.id = card_id
	card_res.display_name = card_id
	card_res.faction = faction
	card_res.rarity = rarity
	card_res.card_type = card_type
	card_res.is_token = is_token
	return card_res


func test_starter_decks_pass_authoritative_validation(card_lookup: Dictionary) -> void:
	var lp_deck: DeckData = DeckValidatorScript.create_starter_lp_deck()
	var veda_deck: DeckData = DeckValidatorScript.create_starter_veda_deck()

	assert_true(lp_deck.get_total_cards() == 30, "LP starter must have 30 cards, got %d" % lp_deck.get_total_cards())
	assert_true(veda_deck.get_total_cards() == 30, "Veda starter must have 30 cards, got %d" % veda_deck.get_total_cards())

	var lp_check: Dictionary = DeckValidatorScript.validate_deck(lp_deck, card_lookup)
	var veda_check: Dictionary = DeckValidatorScript.validate_deck(veda_deck, card_lookup)

	assert_true(bool(lp_check["valid"]), "LP starter failed validation: %s" % str(lp_check["errors"]))
	assert_true(bool(veda_check["valid"]), "Veda starter failed validation: %s" % str(veda_check["errors"]))


func test_copy_limits_b_n_r_sr_ssr(card_lookup: Dictionary) -> void:
	var synthetic_lookup: Dictionary = card_lookup.duplicate()
	synthetic_lookup["TestB"] = make_temp_card("TestB", GameConstants.Faction.NEUTRAL, GameConstants.Rarity.BASIC)
	synthetic_lookup["TestN"] = make_temp_card("TestN", GameConstants.Faction.NEUTRAL, GameConstants.Rarity.NORMAL)
	synthetic_lookup["TestR"] = make_temp_card("TestR", GameConstants.Faction.NEUTRAL, GameConstants.Rarity.R)
	synthetic_lookup["TestSR"] = make_temp_card("TestSR", GameConstants.Faction.NEUTRAL, GameConstants.Rarity.SR)
	synthetic_lookup["TestSSR"] = make_temp_card("TestSSR", GameConstants.Faction.NEUTRAL, GameConstants.Rarity.SSR)
	# Pad cards to hit exact 30
	for i in range(15):
		synthetic_lookup["Pad_%d" % i] = make_temp_card("Pad_%d" % i, GameConstants.Faction.NEUTRAL, GameConstants.Rarity.BASIC)

	# Valid mix: 2x B, 2x N, 2x R, 2x SR, 1x SSR = 9 + 21 pads = 30
	var valid_deck := DeckDataScript.new()
	valid_deck.emperor_id = "Emperor of Lost Paradise"
	for _i in range(2): valid_deck.card_ids.append("TestB")
	for _i in range(2): valid_deck.card_ids.append("TestN")
	for _i in range(2): valid_deck.card_ids.append("TestR")
	for _i in range(2): valid_deck.card_ids.append("TestSR")
	valid_deck.card_ids.append("TestSSR")
	for i in range(10):
		valid_deck.card_ids.append("Pad_%d" % i)
		valid_deck.card_ids.append("Pad_%d" % i)
	valid_deck.card_ids.append("Pad_10")
	assert_true(bool(DeckValidatorScript.validate_deck(valid_deck, synthetic_lookup)["valid"]), "2B/2N/2R/2SR/1SSR deck must be valid")

	# 3x B rejected
	var bad_b := valid_deck.duplicate_deck()
	bad_b.card_ids[bad_b.card_ids.size() - 1] = "TestB"
	assert_true(not bool(DeckValidatorScript.validate_deck(bad_b, synthetic_lookup)["valid"]), "3x Basic must be rejected")

	# 3x N rejected
	var bad_n := valid_deck.duplicate_deck()
	bad_n.card_ids[bad_n.card_ids.size() - 1] = "TestN"
	assert_true(not bool(DeckValidatorScript.validate_deck(bad_n, synthetic_lookup)["valid"]), "3x Normal must be rejected")

	# 3x R rejected
	var bad_r := valid_deck.duplicate_deck()
	bad_r.card_ids[bad_r.card_ids.size() - 1] = "TestR"
	assert_true(not bool(DeckValidatorScript.validate_deck(bad_r, synthetic_lookup)["valid"]), "3x Rare must be rejected")

	# 3x SR rejected
	var bad_sr := valid_deck.duplicate_deck()
	bad_sr.card_ids[bad_sr.card_ids.size() - 1] = "TestSR"
	assert_true(not bool(DeckValidatorScript.validate_deck(bad_sr, synthetic_lookup)["valid"]), "3x SR must be rejected")

	# 2x SSR rejected
	var bad_ssr := valid_deck.duplicate_deck()
	bad_ssr.card_ids[bad_ssr.card_ids.size() - 1] = "TestSSR"
	assert_true(not bool(DeckValidatorScript.validate_deck(bad_ssr, synthetic_lookup)["valid"]), "2x SSR must be rejected")


func test_rejects_tokens_emperors_and_off_faction_cards(card_lookup: Dictionary) -> void:
	var base_lp: DeckData = DeckValidatorScript.create_starter_lp_deck()

	# Token inside deck rejected
	var token_deck := base_lp.duplicate_deck()
	token_deck.card_ids[0] = "Belief Crystal"
	assert_true(not bool(DeckValidatorScript.validate_deck(token_deck, card_lookup)["valid"]), "Token 'Belief Crystal' must be rejected")

	# Emperor card inside 30-card deck rejected
	var emp_in_deck := base_lp.duplicate_deck()
	emp_in_deck.card_ids[0] = "Emperor of Lost Paradise"
	assert_true(not bool(DeckValidatorScript.validate_deck(emp_in_deck, card_lookup)["valid"]), "Emperor card inside deck list must be rejected")

	# Off-faction (Veda) card in LP deck rejected
	var off_faction := base_lp.duplicate_deck()
	off_faction.card_ids[0] = "Dasa"
	assert_true(not bool(DeckValidatorScript.validate_deck(off_faction, card_lookup)["valid"]), "Veda card 'Dasa' in LP deck must be rejected")

	# Token Emperor rejected
	var token_emp_deck := base_lp.duplicate_deck()
	token_emp_deck.emperor_id = "King Ashura"
	assert_true(not bool(DeckValidatorScript.validate_deck(token_emp_deck, card_lookup)["valid"]), "Token Emperor 'King Ashura' must be rejected")

	# Wrong deck size (29 cards) rejected
	var short_deck := base_lp.duplicate_deck()
	short_deck.card_ids.pop_back()
	assert_true(not bool(DeckValidatorScript.validate_deck(short_deck, card_lookup)["valid"]), "29-card deck must be rejected")


func test_deck_serialization_and_lp_curse_queue_sanitization(card_lookup: Dictionary) -> void:
	var orig: DeckData = DeckValidatorScript.create_starter_lp_deck()
	orig.deck_id = "test_roundtrip"
	orig.deck_name = "Roundtrip LP"
	orig.curse_queue = [
		GameConstants.StatusType.SLUMBER,
		GameConstants.StatusType.BLINDNESS,
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.GROUNDED,
	]
	var raw_dict := orig.to_dict()
	var parsed: DeckData = DeckDataScript.from_dict(raw_dict)

	assert_true(parsed.deck_id == orig.deck_id, "deck_id roundtrip mismatch")
	assert_true(parsed.deck_name == orig.deck_name, "deck_name roundtrip mismatch")
	assert_true(parsed.emperor_id == orig.emperor_id, "emperor_id roundtrip mismatch")
	assert_true(parsed.card_ids.size() == 30, "card_ids roundtrip size mismatch")
	assert_true(parsed.curse_queue[0] == GameConstants.StatusType.SLUMBER, "curse_queue order not preserved")
	assert_true(bool(DeckValidatorScript.validate_deck(parsed, card_lookup)["valid"]), "Deserialized deck must remain valid")

	# Duplicate / invalid / missing curse entries are sanitized to all 4 unique curses
	var sanitized := DeckDataScript.sanitize_curse_queue([
		GameConstants.StatusType.PARALYZED,
		GameConstants.StatusType.PARALYZED,
		999,
	])
	assert_true(sanitized.size() == 4, "Sanitized curse queue must contain 4 entries")
	assert_true(sanitized[0] == GameConstants.StatusType.PARALYZED, "First valid entry should be kept first")
	assert_true(GameConstants.StatusType.BLINDNESS in sanitized, "Missing Blindness must be restored")
	assert_true(GameConstants.StatusType.GROUNDED in sanitized, "Missing Grounded must be restored")
	assert_true(GameConstants.StatusType.SLUMBER in sanitized, "Missing Slumber must be restored")
