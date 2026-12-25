class_name DeckValidator
extends RefCounted

## Shared authoritative deck validator and starter deck factory used by both Client and Server.
## Rules: 1 valid non-token Emperor + exact 30 non-token, non-Emperor cards belonging to the
## Emperor's faction or Neutral; copy limits: 2x Basic/Normal/Rare/Special Rare, 1x Super Special Rare.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const REQUIRED_DECK_SIZE: int = 30
const VALID_EMPEROR_IDS: Array[String] = [
	"Emperor of Lost Paradise",
	"VedaEmperor1",
]


static func validate_deck(deck: DeckData, card_lookup: Dictionary = {}) -> Dictionary:
	var errors: Array[String] = []
	if deck == null:
		return {"valid": false, "errors": ["Deck is null."]}

	var emperor_res := resolve_card(deck.emperor_id, card_lookup)
	if emperor_res == null:
		errors.append("Unknown Emperor '%s'." % deck.emperor_id)
		return {"valid": false, "errors": errors}
	if emperor_res.card_type != GameConstantsScript.CardType.EMPEROR:
		errors.append("'%s' is not an Emperor card." % deck.emperor_id)
		return {"valid": false, "errors": errors}
	if emperor_res.is_token:
		errors.append("Token Emperor '%s' cannot be chosen as a deck Emperor." % deck.emperor_id)
		return {"valid": false, "errors": errors}

	if deck.card_ids.size() != REQUIRED_DECK_SIZE:
		errors.append("Deck must contain exactly %d cards (currently %d)." % [REQUIRED_DECK_SIZE, deck.card_ids.size()])

	var counts: Dictionary = {}
	for card_id in deck.card_ids:
		var card_res := resolve_card(card_id, card_lookup)
		if card_res == null:
			errors.append("Unknown card '%s'." % card_id)
			continue
		if card_res.is_token:
			errors.append("Token '%s' cannot be placed in a deck." % card_id)
			continue
		if card_res.card_type == GameConstantsScript.CardType.EMPEROR:
			errors.append("Emperor '%s' cannot be placed in the 30-card deck." % card_id)
			continue
		if card_res.faction != emperor_res.faction and card_res.faction != GameConstantsScript.Faction.NEUTRAL:
			errors.append("Card '%s' does not match Emperor faction." % card_id)
			continue
		counts[card_id] = int(counts.get(card_id, 0)) + 1

	for card_id in counts.keys():
		var card_res := resolve_card(card_id, card_lookup)
		if card_res == null:
			continue
		var max_allowed := GameConstantsScript.get_max_copies_for_card(card_res.card_type, card_res.rarity)
		var actual_count := int(counts[card_id])
		if actual_count > max_allowed:
			errors.append("Too many copies of '%s' (%d/%d max)." % [card_id, actual_count, max_allowed])

	return {
		"valid": errors.is_empty(),
		"errors": errors,
	}


static func can_add_card_to_deck(deck: DeckData, card_data: CardData) -> Dictionary:
	if deck == null or card_data == null:
		return {"allowed": false, "reason": "Invalid deck or card."}
	if card_data.is_token:
		return {"allowed": false, "reason": "Token cards cannot be added to decks."}
	if card_data.card_type == GameConstantsScript.CardType.EMPEROR:
		return {"allowed": false, "reason": "Emperors are chosen in the Emperor slot."}
	var deck_faction := deck.get_faction()
	if card_data.faction != deck_faction and card_data.faction != GameConstantsScript.Faction.NEUTRAL:
		return {"allowed": false, "reason": "Card belongs to a different faction."}
	if deck.card_ids.size() >= REQUIRED_DECK_SIZE:
		return {"allowed": false, "reason": "Deck is already full (30/30)."}
	var current_copies := deck.get_copy_count(card_data.id)
	var max_copies := GameConstantsScript.get_max_copies_for_card(card_data.card_type, card_data.rarity)
	if current_copies >= max_copies:
		return {"allowed": false, "reason": "Copy limit reached (%d/%d)." % [current_copies, max_copies]}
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
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.PARALYZED,
		GameConstantsScript.StatusType.SLUMBER,
	]
	deck.card_ids = [
		"Fog Raven", "Fog Raven",
		"Ashmodai", "Ashmodai",
		"Aesma", "Aesma",
		"Sappo Feruso", "Sappo Feruso",
		"Soul Smasher", "Soul Smasher",
		"Leviathan", "Leviathan",
		"Fair Trade", "Fair Trade",
		"Gospel", "Gospel",
		"Nintu", "Nintu",
		"Erge", "Erge",
		"Vodnik", "Vodnik",
		"Mutating Poison", "Mutating Poison",
		"Heros", "Heros",
		"Blood Offering",
		"Jarri",
		"Satan",
		"Ereshkigal",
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
		"Ganesa", "Ganesa",
		"Vajra", "Vajra",
		"Tunda", "Tunda",
		"Diti", "Diti",
		"Dasa", "Dasa",
		"Scorch", "Scorch",
		"Piety Test", "Piety Test",
		"Kubera", "Kubera",
		"Raka", "Raka",
		"Erge", "Erge",
		"Nintu", "Nintu",
		"Aghora", "Aghora",
		"Hariti", "Hariti",
		"Pani", "Pani",
		"Puadotaci",
		"Ereshkigal",
	]
	return deck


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
