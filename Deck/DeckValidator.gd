class_name DeckValidator
extends RefCounted

## Shared authoritative deck validator and starter deck factory used by both Client and Server.
## Rules: 1 valid non-token Emperor + exact 30 non-token, non-Emperor cards belonging to the
## Emperor's faction or Neutral; copy limits: 2x Basic/Normal/Rare/Special Rare, 1x Super Special Rare.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const LocalizationManagerScript := preload("res://Shared/Localization/LocalizationManager.gd")
const REQUIRED_DECK_SIZE: int = 30
const VALID_EMPEROR_IDS: Array[String] = [
	"Emperor of Lost Paradise",
	"VedaEmperor1",
	"Emperor of Onmyodo",
]


static func validate_deck(deck: DeckData, card_lookup: Dictionary = {}, allow_onmyodo: bool = true) -> Dictionary:
	var errors: Array[String] = []
	if deck == null:
		return {"valid": false, "errors": [LocalizationManagerScript.tr_text("UI_VAL_DECK_NULL", "Deck is null.")]}

	var emperor_res := resolve_card(deck.emperor_id, card_lookup)
	if emperor_res == null:
		errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_UNKNOWN_EMPEROR", {"emperor": deck.emperor_id}, "Unknown Emperor '%s'." % deck.emperor_id))
		return {"valid": false, "errors": errors}
	if emperor_res.card_type != GameConstantsScript.CardType.EMPEROR:
		errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_NOT_EMPEROR", {"emperor": LocalizationManagerScript.card_name(emperor_res)}, "'%s' is not an Emperor card." % deck.emperor_id))
		return {"valid": false, "errors": errors}
	if emperor_res.is_token:
		errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_TOKEN_EMPEROR", {"emperor": LocalizationManagerScript.card_name(emperor_res)}, "Token Emperor '%s' cannot be chosen as a deck Emperor." % deck.emperor_id))
		return {"valid": false, "errors": errors}
	if not allow_onmyodo and (emperor_res.faction == GameConstantsScript.Faction.ONMYODO or deck.emperor_id == "Emperor of Onmyodo"):
		errors.append("Onmyodo faction is disabled on this server.")

	if deck.card_ids.size() != REQUIRED_DECK_SIZE:
		errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_DECK_SIZE", {"required": REQUIRED_DECK_SIZE, "current": deck.card_ids.size()}, "Deck must contain exactly %d cards (currently %d)." % [REQUIRED_DECK_SIZE, deck.card_ids.size()]))

	var counts: Dictionary = {}
	for card_id in deck.card_ids:
		var card_res := resolve_card(card_id, card_lookup)
		if card_res == null:
			errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_UNKNOWN_CARD", {"card": card_id}, "Unknown card '%s'." % card_id))
			continue
		var loc_card_name := LocalizationManagerScript.card_name(card_res)
		if card_res.is_token:
			errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_TOKEN_IN_DECK", {"card": loc_card_name}, "Token '%s' cannot be placed in a deck." % card_id))
			continue
		if card_res.card_type == GameConstantsScript.CardType.EMPEROR:
			errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_EMPEROR_IN_DECK", {"card": loc_card_name}, "Emperor '%s' cannot be placed in the 30-card deck." % card_id))
			continue
		if not allow_onmyodo and card_res.faction == GameConstantsScript.Faction.ONMYODO:
			errors.append("Onmyodo card '%s' is disabled on this server." % card_id)
			continue
		if card_res.faction != emperor_res.faction and card_res.faction != GameConstantsScript.Faction.NEUTRAL:
			errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_WRONG_FACTION", {"card": loc_card_name}, "Card '%s' does not match Emperor faction." % card_id))
			continue
		counts[card_id] = int(counts.get(card_id, 0)) + 1

	for card_id in counts.keys():
		var card_res := resolve_card(card_id, card_lookup)
		if card_res == null:
			continue
		var max_allowed := GameConstantsScript.get_max_copies_for_card(card_res.card_type, card_res.rarity)
		var actual_count := int(counts[card_id])
		if actual_count > max_allowed:
			errors.append(LocalizationManagerScript.tr_fmt("UI_VAL_TOO_MANY_COPIES", {"card": LocalizationManagerScript.card_name(card_res), "actual": actual_count, "max": max_allowed}, "Too many copies of '%s' (%d/%d max)." % [card_id, actual_count, max_allowed]))

	return {
		"valid": errors.is_empty(),
		"errors": errors,
	}


static func can_add_card_to_deck(deck: DeckData, card_data: CardData) -> Dictionary:
	if deck == null or card_data == null:
		return {"allowed": false, "reason": LocalizationManagerScript.tr_text("UI_VAL_INVALID_CARD", "Invalid deck or card.")}
	if card_data.is_token:
		return {"allowed": false, "reason": LocalizationManagerScript.tr_text("UI_VAL_NO_TOKENS", "Token cards cannot be added to decks.")}
	if card_data.card_type == GameConstantsScript.CardType.EMPEROR:
		return {"allowed": false, "reason": LocalizationManagerScript.tr_text("UI_VAL_EMPEROR_SLOT", "Emperors are chosen in the Emperor slot.")}
	var deck_faction := deck.get_faction()
	if card_data.faction != deck_faction and card_data.faction != GameConstantsScript.Faction.NEUTRAL:
		return {"allowed": false, "reason": LocalizationManagerScript.tr_text("UI_VAL_DIFF_FACTION", "Card belongs to a different faction.")}
	if deck.card_ids.size() >= REQUIRED_DECK_SIZE:
		return {"allowed": false, "reason": LocalizationManagerScript.tr_text("UI_VAL_DECK_FULL", "Deck is already full (30/30).")}
	var current_copies := deck.get_copy_count(card_data.id)
	var max_copies := GameConstantsScript.get_max_copies_for_card(card_data.card_type, card_data.rarity)
	if current_copies >= max_copies:
		return {"allowed": false, "reason": LocalizationManagerScript.tr_fmt("UI_VAL_COPY_LIMIT", {"current": current_copies, "max": max_copies}, "Copy limit reached (%d/%d)." % [current_copies, max_copies])}
	return {"allowed": true, "reason": ""}


static func resolve_card(card_id: String, card_lookup: Dictionary = {}) -> CardData:
	if card_lookup.has(card_id):
		return card_lookup[card_id] as CardData
	return CardCatalog.find_card_template(card_id)


static func create_starter_lp_deck() -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = "starter_lost_paradise"
	deck.deck_name = "Lost Paradise Starter"
	deck.emperor_id = "Emperor of Lost Paradise"
	deck.curse_queue = [
		GameConstantsScript.StatusType.SLUMBER,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.PARALYZED,
	]
	deck.card_ids = [
		"Ashmodai", "Ashmodai",
		"Evil Murmur", "Evil Murmur",
		"Soul Freeze", "Soul Freeze",
		"Soul Smasher", "Soul Smasher",
		"Lilith", "Lilith",
		"Leviathan", "Leviathan",
		"Fair Trade", "Fair Trade",
		"Gospel", "Gospel",
		"Abadon", "Abadon",
		"Belphegor", "Belphegor",
		"Mad Nightmare",
		"Azrael",
		"Grim Reaper",
		"Purge",
		"Sion", "Sion",
		"Beelzebub", "Beelzebub",
		"Blood Offering",
		"Lucifer",
	]
	return deck


static func create_starter_veda_deck() -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = "starter_veda"
	deck.deck_name = "Veda Starter"
	deck.emperor_id = "VedaEmperor1"
	deck.curse_queue = [
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.PARALYZED,
		GameConstantsScript.StatusType.SLUMBER,
	]
	deck.card_ids = [
		"Lilith", "Lilith",
		"Dasa", "Dasa",
		"Diti", "Diti",
		"Tunda", "Tunda",
		"Piety Test", "Piety Test",
		"Moksha",
		"Evil Fury",
		"Wrath of God", "Wrath of God",
		"Heart Devourer", "Heart Devourer",
		"Pious Prayer", "Pious Prayer",
		"Jade Sphere", "Jade Sphere",
		"Raka", "Raka",
		"Manibhadra", "Manibhadra",
		"Sinhika", "Sinhika",
		"Andhaka", "Andhaka",
		"Indrajit",
		"Asura",
	]
	return deck


static func create_intermediate_lp_deck() -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = "preset_lp_intermediate"
	deck.deck_name = "LP Intermediate"
	deck.emperor_id = "Emperor of Lost Paradise"
	deck.curse_queue = [
		GameConstantsScript.StatusType.SLUMBER,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.PARALYZED,
	]
	deck.card_ids = [
		"Aesma", "Aesma",
		"Soul Smasher", "Soul Smasher",
		"Leviathan", "Leviathan",
		"Fair Trade", "Fair Trade",
		"Gospel", "Gospel",
		"Sappo Feruso", "Sappo Feruso",
		"Erge", "Erge",
		"Nintu", "Nintu",
		"Befana", "Befana",
		"Belphegor", "Belphegor",
		"Heros", "Heros",
		"Grim Reaper", "Grim Reaper",
		"Sion", "Sion",
		"Beelzebub", "Beelzebub",
		"Blood Offering",
		"Satan",
	]
	return deck


static func create_intermediate_veda_deck() -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = "preset_veda_intermediate"
	deck.deck_name = "Veda Intermediate"
	deck.emperor_id = "VedaEmperor1"
	deck.curse_queue = [
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.PARALYZED,
		GameConstantsScript.StatusType.SLUMBER,
	]
	deck.card_ids = [
		"Vajra",
		"Calamity",
		"Tunda", "Tunda",
		"Diti", "Diti",
		"Alaksmi", "Alaksmi",
		"Piety Test", "Piety Test",
		"Jade Sphere", "Jade Sphere",
		"Prickly Robe", "Prickly Robe",
		"Sappo Feruso", "Sappo Feruso",
		"Daitya", "Daitya",
		"Erge", "Erge",
		"Nintu", "Nintu",
		"Kuvalayapida", "Kuvalayapida",
		"Heros", "Heros",
		"Kala", "Kala",
		"Pani",
		"Shiva",
	]
	return deck


static func create_expert_lp_deck() -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = "preset_lp_expert"
	deck.deck_name = "LP Expert"
	deck.emperor_id = "Emperor of Lost Paradise"
	deck.curse_queue = [
		GameConstantsScript.StatusType.SLUMBER,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.PARALYZED,
	]
	deck.card_ids = [
		"Aesma", "Aesma",
		"Soul Smasher", "Soul Smasher",
		"Leviathan", "Leviathan",
		"Fair Trade", "Fair Trade",
		"Sappo Feruso", "Sappo Feruso",
		"Erge", "Erge",
		"Nintu", "Nintu",
		"Befana", "Befana",
		"Lamastu", "Lamastu",
		"Heros", "Heros",
		"Beelzebub", "Beelzebub",
		"Grim Reaper", "Grim Reaper",
		"Blood Offering", "Blood Offering",
		"Satan",
		"Puadotaci",
		"Ereshkigal",
		"Elel",
	]
	return deck


static func create_expert_veda_deck() -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = "preset_veda_expert"
	deck.deck_name = "Veda Expert"
	deck.emperor_id = "VedaEmperor1"
	deck.curse_queue = [
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.PARALYZED,
		GameConstantsScript.StatusType.SLUMBER,
	]
	deck.card_ids = [
		"Vajra",
		"Calamity",
		"Tunda", "Tunda",
		"Diti", "Diti",
		"Alaksmi", "Alaksmi",
		"Jade Sphere", "Jade Sphere",
		"Prickly Robe", "Prickly Robe",
		"Kaumodaki", "Kaumodaki",
		"Sappo Feruso", "Sappo Feruso",
		"Daitya", "Daitya",
		"Erge", "Erge",
		"Nintu", "Nintu",
		"Kuvalayapida", "Kuvalayapida",
		"Heros", "Heros",
		"Kala",
		"Shiva",
		"Puadotaci",
		"Ereshkigal",
	]
	return deck


static func create_all_bundled_player_decks() -> Array[DeckData]:
	return [
		create_starter_lp_deck(),
		create_starter_veda_deck(),
		create_intermediate_lp_deck(),
		create_intermediate_veda_deck(),
		create_expert_lp_deck(),
		create_expert_veda_deck(),
	]


static func build_legal_starter_card_list(target_faction: GameConstantsScript.Faction, preferred_ids: Array) -> Array[String]:
	var result: Array[String] = []
	var counts: Dictionary = {}

	# Pass 1: Add up to min(2, rarity_cap) of each preferred card in order until 30 cards
	for raw_id in preferred_ids:
		if result.size() >= REQUIRED_DECK_SIZE:
			break
		var card_id := str(raw_id)
		var card_res := CardCatalog.find_card_template(card_id)
		if card_res == null or card_res.is_token or card_res.card_type == GameConstantsScript.CardType.EMPEROR:
			continue
		if card_res.faction != target_faction and card_res.faction != GameConstantsScript.Faction.NEUTRAL:
			continue
		var cap := GameConstantsScript.get_max_copies_for_card(card_res.card_type, card_res.rarity)
		var to_add := mini(2, cap)
		for _i in range(to_add):
			if result.size() >= REQUIRED_DECK_SIZE:
				break
			result.append(card_id)
			counts[card_id] = int(counts.get(card_id, 0)) + 1

	# Pass 2: Top up from preferred cards up to full rarity cap if still < 30
	for raw_id in preferred_ids:
		if result.size() >= REQUIRED_DECK_SIZE:
			break
		var card_id := str(raw_id)
		var card_res := CardCatalog.find_card_template(card_id)
		if card_res == null or card_res.is_token or card_res.card_type == GameConstantsScript.CardType.EMPEROR:
			continue
		if card_res.faction != target_faction and card_res.faction != GameConstantsScript.Faction.NEUTRAL:
			continue
		var cap := GameConstantsScript.get_max_copies_for_card(card_res.card_type, card_res.rarity)
		while int(counts.get(card_id, 0)) < cap and result.size() < REQUIRED_DECK_SIZE:
			result.append(card_id)
			counts[card_id] = int(counts.get(card_id, 0)) + 1

	return result
