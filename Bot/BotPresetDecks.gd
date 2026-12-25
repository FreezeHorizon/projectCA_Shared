class_name BotPresetDecks
extends RefCounted

## Curated, DeckValidator-legal 30-card Bot preset decks for Lost Paradise and Veda's Deities.
## Every card in these lists is chosen for strong archetype synergy, smooth AP curve, and complete art.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")

const PRESET_RANDOM_ID: String = "random"
const PRESET_LP_CURSE_CONTROL: String = "lp_curse_control"
const PRESET_LP_DEMON_TEMPO: String = "lp_demon_tempo"
const PRESET_LP_META_CONTROL: String = "lp_meta_control"
const PRESET_VEDA_INJURED_FURY: String = "veda_injured_fury"
const PRESET_VEDA_IRON_FORTRESS: String = "veda_iron_fortress"
const PRESET_VEDA_AGGRO_META: String = "veda_aggro_meta"
const PRESET_VEDA_STALL4ROBE_OTK: String = "veda_stall4robe_otk"


static func get_all_presets() -> Array[Dictionary]:
	return [
		{
			"preset_id": PRESET_LP_CURSE_CONTROL,
			"display_name": "LP — Curse Control",
			"bot_name": "Bot: Patricia (Curse Control)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "control",
			"summary": "Locks down threats with Curses, punishes cursed heroes with Soul Smasher & Beelzebub, and closes with Lucifer.",
			"curse_queue": [
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
			],
			"card_ids": [
				"Curse", "Curse",
				"Moloch", "Moloch",
				"Soul Smasher", "Soul Smasher",
				"Soul Freeze", "Soul Freeze",
				"Asmodeus", "Asmodeus",
				"Leviathan", "Leviathan",
				"Daagon", "Daagon",
				"Fair Trade", "Fair Trade",
				"Gospel", "Gospel",
				"Erge", "Erge",
				"Vodnik", "Vodnik",
				"Azrael", "Azrael",
				"Forbidden Fruit", "Forbidden Fruit",
				"Sion",
				"Zu",
				"Beelzebub",
				"Lucifer",
			],
		},
		{
			"preset_id": PRESET_LP_DEMON_TEMPO,
			"display_name": "LP — Demon Tempo",
			"bot_name": "Bot: Patricia (Demon Tempo)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "tempo",
			"summary": "Fast board pressure with Fog Raven, Ashmodai, and Aesma into Belial, Degenerate, Samael, and Satan Demons.",
			"curse_queue": [
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Fog Raven", "Fog Raven",
				"Ashmodai", "Ashmodai",
				"Bunny Mastema",
				"Aesma", "Aesma",
				"Soul Smasher", "Soul Smasher",
				"Asmodeus", "Asmodeus",
				"Gospel", "Gospel",
				"Fair Trade", "Fair Trade",
				"Adrammelech", "Adrammelech",
				"Dimme", "Dimme",
				"Remmon", "Remmon",
				"Belial", "Belial",
				"Samael", "Samael",
				"Degenerate", "Degenerate",
				"Dumuzid",
				"Satan",
				"Mulciber",
			],
		},
		{
			"preset_id": PRESET_VEDA_INJURED_FURY,
			"display_name": "Veda — Injured Fury",
			"bot_name": "Bot: Gagan (Injured Fury)",
			"emperor_id": "VedaEmperor1",
			"archetype": "aggro_synergy",
			"summary": "Self-damage engine using Ganesa, Dasa, and Scorch to supercharge Raka, Aghora, Andhaka, Hariti, Moksha, and Shiva.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Ganesa", "Ganesa",
				"Scorch", "Scorch",
				"Dasa", "Dasa",
				"Evil Fury", "Evil Fury",
				"Asceticism", "Asceticism",
				"Moksha", "Moksha",
				"Piety Test", "Piety Test",
				"Raka", "Raka",
				"Kubera", "Kubera",
				"Erge", "Erge",
				"Aghora", "Aghora",
				"Andhaka", "Andhaka",
				"Alambusa", "Alambusa",
				"Hariti", "Hariti",
				"Ahi",
				"Shiva",
			],
		},
		{
			"preset_id": PRESET_VEDA_IRON_FORTRESS,
			"display_name": "Veda — Iron Fortress",
			"bot_name": "Bot: Gagan (Iron Fortress)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"summary": "Protects the Emperor with Sacred Shield, Taunt walls (Kala, Pani, Puadotaci), Vala/Indrajit, and Emperor Artifacts.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Iron Body", "Iron Body",
				"Vajra", "Vajra",
				"Tunda", "Tunda",
				"Diti", "Diti",
				"Mystical Bell", "Mystical Bell",
				"Wrath of God", "Wrath of God",
				"Smelting Oven", "Smelting Oven",
				"Jade Sphere", "Jade Sphere",
				"Kubera", "Kubera",
				"Kaumodaki", "Kaumodaki",
				"Kala", "Kala",
				"Pani", "Pani",
				"Vala",
				"Carvaka",
				"Indrajit", "Indrajit",
				"Preta",
				"Puadotaci",
			],
		},
		{
			"preset_id": PRESET_VEDA_AGGRO_META,
			"display_name": "Veda — AGRO!Veda (Meta)",
			"bot_name": "Bot: Gagan (AGRO!Veda)",
			"emperor_id": "VedaEmperor1",
			"archetype": "aggro_meta",
			"summary": "Fast meta Veda aggro with Emperor artifacts (Kaumodaki, Jade Sphere, Prickly Robe), Sinhika/Heart Devourer bursts, and Neutral tempo staples.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Dasa", "Dasa",
				"Heart Devourer", "Heart Devourer",
				"Irad", "Irad",
				"Drud", "Drud",
				"Tunda", "Tunda",
				"Moksha", "Moksha",
				"Prickly Robe", "Prickly Robe",
				"Danava",
				"Bhuta", "Bhuta",
				"Jade Sphere", "Jade Sphere",
				"Sinhika", "Sinhika",
				"Erge", "Erge",
				"Etemmu",
				"Vodnik", "Vodnik",
				"Kaumodaki", "Kaumodaki",
				"Dimme", "Dimme",
			],
		},
		{
			"preset_id": PRESET_VEDA_STALL4ROBE_OTK,
			"display_name": "Veda — Stall4Robe OTK (Meta)",
			"bot_name": "Bot: Gagan (Stall4Robe OTK)",
			"emperor_id": "VedaEmperor1",
			"archetype": "otk_combo",
			"summary": "Stalls with heals, Taunts, and removal to assemble the Prickly Robe + Daitya + Alaksmi/Kubera OTK combo.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Tunda", "Tunda",
				"Piety Test", "Piety Test",
				"Calamity", "Calamity",
				"Prickly Robe", "Prickly Robe",
				"Sappo Feruso",
				"Alaksmi", "Alaksmi",
				"Kubera",
				"Bali",
				"Lamastu", "Lamastu",
				"Jade Sphere", "Jade Sphere",
				"Nintu", "Nintu",
				"Erge", "Erge",
				"Vodnik",
				"Daitya", "Daitya",
				"Puadotaci",
				"Kuvalayapida", "Kuvalayapida",
				"Heros", "Heros",
				"Ereshkigal",
			],
		},
		{
			"preset_id": PRESET_LP_META_CONTROL,
			"display_name": "LP — Meta Control",
			"bot_name": "Bot: Patricia (Meta Control)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "meta_control",
			"summary": "Heavy Neutral-value LP control with Blood Offering, Heros, Vodnik, Befana, Puadotaci, Ereshkigal, and Satan.",
			"curse_queue": [
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
			],
			"card_ids": [
				"Ashmodai", "Ashmodai",
				"Evil Murmur",
				"Sappo Feruso", "Sappo Feruso",
				"Leviathan", "Leviathan",
				"Fair Trade", "Fair Trade",
				"Lamastu",
				"Nintu", "Nintu",
				"Erge", "Erge",
				"Vodnik", "Vodnik",
				"Mutating Poison", "Mutating Poison",
				"Befana", "Befana",
				"Puadotaci",
				"Grim Reaper",
				"Heros", "Heros",
				"Vicious Wish",
				"Blood Offering", "Blood Offering",
				"Ereshkigal",
				"Satan",
				"Orphidon",
			],
		},
	]


static func get_preset_by_id(preset_id: String) -> Dictionary:
	var all_presets := get_all_presets()
	if preset_id.is_empty() or preset_id == PRESET_RANDOM_ID:
		return all_presets[randi() % all_presets.size()]
	for preset in all_presets:
		if str(preset.get("preset_id", "")) == preset_id:
			return preset
	return all_presets[0]


static func build_deck_data(preset_id: String) -> DeckData:
	var preset := get_preset_by_id(preset_id)
	var deck := DeckData.new()
	deck.deck_id = "bot_" + str(preset.get("preset_id", "default"))
	deck.deck_name = str(preset.get("display_name", "Bot Deck"))
	deck.emperor_id = str(preset.get("emperor_id", "Emperor of Lost Paradise"))

	var typed_queue: Array[int] = []
	for status_id in preset.get("curse_queue", []):
		typed_queue.append(int(status_id))
	deck.curse_queue = DeckData.sanitize_curse_queue(typed_queue)

	var typed_cards: Array[String] = []
	for raw_id in preset.get("card_ids", []):
		typed_cards.append(str(raw_id))
	deck.card_ids = typed_cards
	return deck
