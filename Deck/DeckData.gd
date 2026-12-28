class_name DeckData
extends Resource

## Serializable deck definition (1 Emperor + up to 30 cards + Lost Paradise 4-Curse Queue order).

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const MAX_DECK_SIZE: int = 30
const DEFAULT_EMPEROR_ID: String = "Emperor of Lost Paradise"

@export var deck_id: String = ""
@export var deck_name: String = "New Deck"
@export var emperor_id: String = DEFAULT_EMPEROR_ID
@export var card_ids: Array[String] = []
@export var curse_queue: Array[int] = [
	GameConstantsScript.StatusType.BLINDNESS,
	GameConstantsScript.StatusType.GROUNDED,
	GameConstantsScript.StatusType.PARALYZED,
	GameConstantsScript.StatusType.SLUMBER,
]


func get_total_cards() -> int:
	return card_ids.size()


func get_card_counts() -> Dictionary:
	var counts: Dictionary = {}
	for card_id in card_ids:
		counts[card_id] = int(counts.get(card_id, 0)) + 1
	return counts


func get_copy_count(card_id: String) -> int:
	var count := 0
	for existing_id in card_ids:
		if existing_id == card_id:
			count += 1
	return count


func get_faction() -> GameConstantsScript.Faction:
	var emp_res := CardCatalog.find_card_template(emperor_id)
	if emp_res != null:
		return emp_res.faction
	if emperor_id == "VedaEmperor1":
		return GameConstantsScript.Faction.VEDA
	if emperor_id == "Emperor of Onmyodo":
		return GameConstantsScript.Faction.ONMYODO
	return GameConstantsScript.Faction.LP


func to_dict() -> Dictionary:
	var serialized_cards: Array = []
	for card_id in card_ids:
		serialized_cards.append(str(card_id))
	var serialized_curses: Array = []
	for status_id in curse_queue:
		serialized_curses.append(int(status_id))
	return {
		"deck_id": deck_id,
		"deck_name": deck_name,
		"emperor_id": emperor_id,
		"card_ids": serialized_cards,
		"curse_queue": serialized_curses,
	}


static func from_dict(raw_data: Dictionary) -> DeckData:
	var deck := DeckData.new()
	deck.deck_id = str(raw_data.get("deck_id", "")).strip_edges()
	deck.deck_name = str(raw_data.get("deck_name", "New Deck")).strip_edges()
	if deck.deck_name.is_empty():
		deck.deck_name = "New Deck"
	deck.emperor_id = str(raw_data.get("emperor_id", DEFAULT_EMPEROR_ID)).strip_edges()
	if deck.emperor_id.is_empty():
		deck.emperor_id = DEFAULT_EMPEROR_ID

	var typed_cards: Array[String] = []
	var raw_cards = raw_data.get("card_ids", [])
	if raw_cards is Array:
		for entry in raw_cards:
			var id_str := str(entry).strip_edges()
			if not id_str.is_empty():
				typed_cards.append(id_str)
	deck.card_ids = typed_cards

	var typed_curses: Array[int] = []
	var raw_curses = raw_data.get("curse_queue", [])
	if raw_curses is Array:
		for entry in raw_curses:
			typed_curses.append(int(entry))
	deck.curse_queue = sanitize_curse_queue(typed_curses)
	return deck


static func sanitize_curse_queue(raw_queue: Array[int]) -> Array[int]:
	var required: Array[int] = [
		GameConstantsScript.StatusType.BLINDNESS,
		GameConstantsScript.StatusType.GROUNDED,
		GameConstantsScript.StatusType.PARALYZED,
		GameConstantsScript.StatusType.SLUMBER,
	]
	var cleaned: Array[int] = []
	for status_val in raw_queue:
		if status_val in required and not (status_val in cleaned):
			cleaned.append(status_val)
	for fallback_val in required:
		if not (fallback_val in cleaned):
			cleaned.append(fallback_val)
	return cleaned


func duplicate_deck(new_id: String = "", new_name: String = "") -> DeckData:
	var copy := DeckData.from_dict(to_dict())
	if not new_id.is_empty():
		copy.deck_id = new_id
	if not new_name.is_empty():
		copy.deck_name = new_name
	return copy
