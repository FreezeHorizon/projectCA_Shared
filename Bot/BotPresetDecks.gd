class_name BotPresetDecks
extends RefCounted

## Curated, DeckValidator-legal 30-card Bot preset decks for Lost Paradise and Veda's Deities.
## Every card in these lists is chosen for strong archetype synergy, smooth AP curve, and complete art.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")

const PRESET_RANDOM_ID: String = "random"
const PRESET_LP_STARTER: String = "lp_starter"
const PRESET_VEDA_STARTER: String = "veda_starter"
const PRESET_LP_NORMAL: String = "lp_normal"
const PRESET_VEDA_NORMAL: String = "veda_normal"
const PRESET_LP_INTERMEDIATE: String = "lp_intermediate"
const PRESET_VEDA_INTERMEDIATE: String = "veda_intermediate"
const PRESET_LP_CURSE_CONTROL: String = "lp_curse_control"
const PRESET_LP_DEMON_TEMPO: String = "lp_demon_tempo"
const PRESET_LP_HYPER_AGGRO: String = "lp_hyper_aggro"
const PRESET_LP_META_CONTROL: String = "lp_meta_control"
const PRESET_LP_FROG_ANTI_SET: String = "lp_frog_anti_set"
const PRESET_VEDA_INJURED_FURY: String = "veda_injured_fury"
const PRESET_VEDA_IRON_FORTRESS: String = "veda_iron_fortress"
const PRESET_VEDA_AGGRO_META: String = "veda_aggro_meta"
const PRESET_VEDA_STALL4ROBE_OTK: String = "veda_stall4robe_otk"
const PRESET_VEDA_CONTROL_EVO: String = "veda_control_evo"
const PRESET_VEDA_CONTROL_JARRI_ELEL: String = "veda_control_jarri_elel"
const PRESET_LP_ANTI_META_CONTROL: String = "lp_anti_meta_control"
const PRESET_VEDA_ROBE_CONTROL: String = "veda_robe_control"
const PRESET_LP_SABINA_CONTROL: String = "lp_sabina_control"
const PRESET_VEDA_SABINA_ROBE: String = "veda_sabina_robe"

## Tiered randomized Bot deck pools matching Easy / Normal / Intermediate / Expert difficulties.
const EASY_RANDOM_PRESET_IDS: Array[String] = [
	PRESET_LP_STARTER,
	PRESET_VEDA_STARTER,
]

const NORMAL_RANDOM_PRESET_IDS: Array[String] = [
	PRESET_LP_NORMAL,
	PRESET_VEDA_NORMAL,
]

const INTERMEDIATE_RANDOM_PRESET_IDS: Array[String] = [
	PRESET_LP_INTERMEDIATE,
	PRESET_VEDA_INTERMEDIATE,
]

## Top-winrate evolved & meta decks used when the Expert Bot picks a randomized deck.
const TOP_WINRATE_RANDOM_PRESET_IDS: Array[String] = [
	PRESET_LP_SABINA_CONTROL,
	PRESET_VEDA_SABINA_ROBE,
	PRESET_LP_ANTI_META_CONTROL,
	PRESET_VEDA_ROBE_CONTROL,
	PRESET_VEDA_CONTROL_EVO,
	PRESET_VEDA_CONTROL_JARRI_ELEL,
	PRESET_VEDA_AGGRO_META,
	PRESET_VEDA_STALL4ROBE_OTK,
	PRESET_LP_FROG_ANTI_SET,
	PRESET_LP_META_CONTROL,
]


static func get_all_presets() -> Array[Dictionary]:
	return [
		{
			"preset_id": PRESET_LP_STARTER,
			"display_name": "LP - Starter (Easy)",
			"bot_name": "Bot: Patricia (Starter)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "control",
			"tier": "easy",
			"summary": "Beginner Lost Paradise starter showcasing Curses, Battlecries, Deathrattles (Mammon, Inguma), Taunt walls, and Lucifer — no Neutral SSRs.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Curse", "Curse",
				"Ashmodai", "Ashmodai",
				"Moloch", "Moloch",
				"Soul Freeze", "Soul Freeze",
				"Inguma", "Inguma",
				"Asmodeus", "Asmodeus",
				"Leviathan", "Leviathan",
				"Fair Trade", "Fair Trade",
				"Belphegor", "Belphegor",
				"Abadon", "Abadon",
				"Mad Nightmare", "Mad Nightmare",
				"Azrael",
				"Grim Reaper",
				"Sion", "Sion",
				"Beelzebub", "Beelzebub",
				"Blood Offering",
				"Lucifer",
			],
		},
		{
			"preset_id": PRESET_VEDA_STARTER,
			"display_name": "Veda - Starter (Easy)",
			"bot_name": "Bot: Gagan (Starter)",
			"emperor_id": "VedaEmperor1",
			"archetype": "aggro_synergy",
			"tier": "easy",
			"summary": "Beginner Veda starter showcasing Injured synergies, Emperor Artifacts (Vajra, Jade Sphere, Kaumodaki), Taunt/Sacred Shield (Diti, Kala, Legba), Moksha/Calamity removal, Lilith draw, Kuvalayapida, and Shiva — no Neutral SSRs.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Ganesa",
				"Scorch",
				"Vajra",
				"Lilith", "Lilith",
				"Dasa", "Dasa",
				"Diti", "Diti",
				"Tunda", "Tunda",
				"Piety Test", "Piety Test",
				"Moksha", "Moksha",
				"Calamity",
				"Jade Sphere", "Jade Sphere",
				"Raka", "Raka",
				"Kaumodaki",
				"Alambusa",
				"Aghora",
				"Kuvalayapida", "Kuvalayapida",
				"Kala", "Kala",
				"Legba",
				"Hariti",
				"Shiva",
			],
		},
		{
			"preset_id": PRESET_LP_NORMAL,
			"display_name": "LP - Curse & Demon (Normal)",
			"bot_name": "Bot: Patricia (Curse & Demon)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "control",
			"tier": "normal",
			"summary": "Upgraded Lost Paradise faction list adding Dice, Forbidden Fruit, Mutating Poison, Grim Reaper, Beelzebub, Lucifer, and Satan — no Neutral SSRs.",
			"curse_queue": [
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
			],
			"card_ids": [
				"Fog Raven", "Fog Raven",
				"Ashmodai", "Ashmodai",
				"Moloch",
				"Soul Smasher", "Soul Smasher",
				"Soul Freeze", "Soul Freeze",
				"Asmodeus",
				"Leviathan", "Leviathan",
				"Fair Trade", "Fair Trade",
				"Gospel", "Gospel",
				"Dice", "Dice",
				"Azrael", "Azrael",
				"Forbidden Fruit", "Forbidden Fruit",
				"Mutating Poison",
				"Erge", "Erge",
				"Sion",
				"Grim Reaper",
				"Beelzebub",
				"Lucifer",
				"Satan",
			],
		},
		{
			"preset_id": PRESET_VEDA_NORMAL,
			"display_name": "Veda - Shield & Fury (Normal)",
			"bot_name": "Bot: Gagan (Shield & Fury)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"tier": "normal",
			"summary": "Upgraded Veda faction list with Alaksmi, Daitya, Calamity, Mystical Bell, Kaumodaki, Kuvalayapida, Heros, Kala, Pani, Erge, Nintu x2, and Shiva — no Neutral SSRs.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Vajra",
				"Diti", "Diti",
				"Tunda", "Tunda",
				"Piety Test", "Piety Test",
				"Calamity", "Calamity",
				"Jade Sphere", "Jade Sphere",
				"Mystical Bell",
				"Alaksmi", "Alaksmi",
				"Raka", "Raka",
				"Kubera",
				"Aghora",
				"Daitya", "Daitya",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Kaumodaki",
				"Kuvalayapida",
				"Heros",
				"Kala",
				"Pani",
				"Shiva",
			],
		},
		{
			"preset_id": PRESET_LP_INTERMEDIATE,
			"display_name": "LP - Abyssal Control (Intermediate)",
			"bot_name": "Bot: Patricia (Abyssal Control)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "meta_control",
			"tier": "intermediate",
			"summary": "Stronger Lost Paradise tactical list with Aesma, Sappo Feruso, Vodnik, Befana, Mutating Poison, Heros, Blood Offering, Beelzebub, and Satan.",
			"curse_queue": [
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.PARALYZED,
			],
			"card_ids": [
				"Ashmodai", "Ashmodai",
				"Aesma", "Aesma",
				"Soul Smasher", "Soul Smasher",
				"Leviathan", "Leviathan",
				"Fair Trade", "Fair Trade",
				"Gospel", "Gospel",
				"Sappo Feruso", "Sappo Feruso",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Vodnik", "Vodnik",
				"Befana",
				"Mutating Poison", "Mutating Poison",
				"Azrael",
				"Heros",
				"Grim Reaper",
				"Nisroch",
				"Beelzebub",
				"Blood Offering",
				"Satan",
			],
		},
		{
			"preset_id": PRESET_VEDA_INTERMEDIATE,
			"display_name": "Veda - Divine Vanguard (Intermediate)",
			"bot_name": "Bot: Gagan (Divine Vanguard)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"tier": "intermediate",
			"summary": "Stronger Veda tactical list introducing Prickly Robe + Alaksmi + Daitya synergy, Kuvalayapida, Mystical Bell, Heros, Pani/Kala walls, and Shiva.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Vajra",
				"Tunda", "Tunda",
				"Diti", "Diti",
				"Piety Test", "Piety Test",
				"Calamity", "Calamity",
				"Jade Sphere", "Jade Sphere",
				"Mystical Bell",
				"Prickly Robe",
				"Alaksmi", "Alaksmi",
				"Kubera",
				"Sappo Feruso",
				"Daitya", "Daitya",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Vodnik",
				"Kuvalayapida", "Kuvalayapida",
				"Heros",
				"Pani",
				"Kala",
				"Shiva",
			],
		},
		{
			"preset_id": PRESET_LP_CURSE_CONTROL,
			"display_name": "LP - Curse Control",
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
			"display_name": "LP - Demon Tempo",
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
			"display_name": "Veda - Injured Fury",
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
			"display_name": "Veda - Iron Fortress",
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
			"display_name": "Veda - AGRO!Veda",
			"bot_name": "Bot: Gagan (AGRO!Veda)",
			"emperor_id": "VedaEmperor1",
			"archetype": "aggro_meta",
			"summary": "Gen 245 champion (81.2% WR): hyper-aggro Veda with Charge (Aesma/Beng/Eratemu), Emperor weapons (Vajra/Mystical Bell/Jade Sphere), Heart Devourer/Sinhika/Dimme burst, Mot, and Asura.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Baba Yaga", "Baba Yaga",
				"Beng", "Beng",
				"Karuhaimu",
				"Vajra", "Vajra",
				"Aesma", "Aesma",
				"Heart Devourer", "Heart Devourer",
				"Irad", "Irad",
				"Mystical Bell",
				"Puppeteer: Happy",
				"Jade Sphere",
				"Dimme", "Dimme",
				"Erge", "Erge",
				"Manibhadra", "Manibhadra",
				"Nintu", "Nintu",
				"Sinhika", "Sinhika",
				"Eratemu", "Eratemu",
				"Mot",
				"Asura",
			],
		},
		{
			"preset_id": PRESET_VEDA_STALL4ROBE_OTK,
			"display_name": "Veda - Stall4Robe OTK",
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
			"display_name": "LP - Value Control",
			"bot_name": "Bot: Patricia (Value Control)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "meta_control",
			"summary": "Gen 245 champion (81.2% WR): high-value LP control with Blood Offering, Heros, Vodnik, Befana, Grim Reaper, Alardi, Tawiskala, Puadotaci, Ereshkigal, Satan, and Elel.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.PARALYZED,
			],
			"card_ids": [
				"Ashmodai", "Ashmodai",
				"Fair Trade", "Fair Trade",
				"Leviathan", "Leviathan",
				"Sappo Feruso", "Sappo Feruso",
				"Tawiskala",
				"Befana", "Befana",
				"Erge", "Erge",
				"Mutating Poison",
				"Nintu", "Nintu",
				"Vodnik", "Vodnik",
				"Grim Reaper", "Grim Reaper",
				"Heros", "Heros",
				"Alardi", "Alardi",
				"Blood Offering", "Blood Offering",
				"Ereshkigal",
				"Puadotaci",
				"Satan",
				"Elel",
			],
		},
		{
			"preset_id": PRESET_LP_FROG_ANTI_SET,
			"display_name": "LP - Frog Anti-Set",
			"bot_name": "Bot: Patricia (Frog Anti-Set)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "meta_control",
			"summary": "Gen 245 champion (68.8% WR): disrupts Set cards with Aesma, controls board with Dice, Mutating Poison, Vodnik, and Blood Offering, and finishes with Nisroch, Jarri, Satan, and Elel.",
			"curse_queue": [
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.PARALYZED,
			],
			"card_ids": [
				"Aesma", "Aesma",
				"Dice", "Dice",
				"Fair Trade", "Fair Trade",
				"Leviathan", "Leviathan",
				"Sappo Feruso", "Sappo Feruso",
				"Erge",
				"Jarri",
				"Mutating Poison", "Mutating Poison",
				"Nintu", "Nintu",
				"Vodnik", "Vodnik",
				"Heros", "Heros",
				"Nisroch", "Nisroch",
				"Sion",
				"Vicious Wish", "Vicious Wish",
				"Blood Offering", "Blood Offering",
				"Ereshkigal",
				"Satan",
				"Elel",
			],
		},
		{
			"preset_id": PRESET_LP_HYPER_AGGRO,
			"display_name": "LP - Hyper Aggro",
			"bot_name": "Bot: Patricia (Hyper Aggro)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "tempo",
			"summary": "Fast low-curve LP aggro with Charge (Beng/Aesma/Eratemu x2), Inguma draw cycling, Insane Contract bursts, Camazotz board buffs, Vodnik/Befana/Heros disruption, and Dimme/Erge/Forbidden Fruit/Sacrificial Heal reach.",
			"curse_queue": [
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Fog Raven", "Fog Raven",
				"Beng", "Beng",
				"Karuhaimu", "Karuhaimu",
				"Aesma", "Aesma",
				"Irad", "Irad",
				"Jall",
				"Inguma", "Inguma",
				"Vodnik",
				"Befana",
				"Heros",
				"Camazotz", "Camazotz",
				"Insane Contract", "Insane Contract",
				"Soul Smasher",
				"Forbidden Fruit", "Forbidden Fruit",
				"Sacrificial Heal",
				"Erge", "Erge",
				"Dimme", "Dimme",
				"Eratemu", "Eratemu",
			],
		},
		{
			"preset_id": PRESET_VEDA_CONTROL_EVO,
			"display_name": "Veda - Evolved Control",
			"bot_name": "Bot: Gagan (Evolved Control)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"summary": "Co-evolution champion (87.5% WR, 42-3-3) blending Neutral stall staples (Pulgasari, Yongkuei, Ljubi, Lamastu, Nintu, Heros) with Veda's Calamity/Kuvalayapida/Prickly Robe core.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Calamity", "Calamity",
				"Diti",
				"Irad",
				"Piety Test",
				"Tunda",
				"Alaksmi",
				"Bali",
				"Jade Sphere",
				"Kubera",
				"Lamastu", "Lamastu",
				"Prickly Robe",
				"Pulgasari",
				"Sappo Feruso",
				"Yongkuei",
				"Daitya",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Vodnik",
				"Heros", "Heros",
				"Kuvalayapida", "Kuvalayapida",
				"Ljubi",
				"Pani",
				"Ereshkigal",
				"Puadotaci",
			],
		},
		{
			"preset_id": PRESET_VEDA_CONTROL_JARRI_ELEL,
			"display_name": "Veda - Jarri & Elel Control",
			"bot_name": "Bot: Gagan (Jarri & Elel Control)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"summary": "Gen 245 champion (87.5% WR): evolved Veda control shell with Tawiskala x2 deck insurance, Jarri death-ping synergy, Daitya/Kuvalayapida/Ljubi value, and Elel finisher.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Calamity", "Calamity",
				"Alaksmi", "Alaksmi",
				"Erzulie Dantor",
				"Jade Sphere", "Jade Sphere",
				"Lamastu", "Lamastu",
				"Sappo Feruso", "Sappo Feruso",
				"Tawiskala", "Tawiskala",
				"Daitya", "Daitya",
				"Erge", "Erge",
				"Jarri",
				"Nintu", "Nintu",
				"Heros", "Heros",
				"Kuvalayapida", "Kuvalayapida",
				"Ljubi", "Ljubi",
				"Pani",
				"Ereshkigal",
				"Puadotaci",
				"Elel",
			],
		},
		{
			"preset_id": PRESET_LP_ANTI_META_CONTROL,
			"display_name": "LP - Anti-Meta Control",
			"bot_name": "Bot: Patricia (Anti-Meta Control)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "meta_control",
			"summary": "v27 trained champion (70.0% dec WR, 14-6-22): patient LP shell inspired by Panta_rhei with Beelzebub x2, Kunda x2, Befana x2, Vodnik x2, Heros x2, Tawiskala, Jarri, Blood Offering, Puadotaci, and Ereshkigal.",
			"curse_queue": [
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.PARALYZED,
			],
			"card_ids": [
				"Beelzebub", "Beelzebub",
				"Befana", "Befana",
				"Blood Offering",
				"Chonchon",
				"Dice",
				"Double-Edged Sword",
				"Ereshkigal",
				"Erge", "Erge",
				"Fair Trade", "Fair Trade",
				"Heros", "Heros",
				"Jarri",
				"Kunda", "Kunda",
				"Lamastu", "Lamastu",
				"Leviathan", "Leviathan",
				"Nintu", "Nintu",
				"Puadotaci",
				"Sappo Feruso", "Sappo Feruso",
				"Tawiskala",
				"Vodnik", "Vodnik",
			],
		},
		{
			"preset_id": PRESET_VEDA_ROBE_CONTROL,
			"display_name": "Veda - Robe Control",
			"bot_name": "Bot: Gagan (Robe Control)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"summary": "v27 trained Veda champion (60.0% dec WR, 9-6-13): tightened Prickly Robe x2 + Alaksmi x2 + Daitya x2 + Kubera package paired with Jade Sphere x2, Kuvalayapida x2, Pani/Kala Taunt wall, Befana, Heros x2, Ereshkigal, and Puadotaci.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Calamity", "Calamity",
				"Piety Test",
				"Lamastu",
				"Diti", "Diti",
				"Befana",
				"Alaksmi", "Alaksmi",
				"Kubera",
				"Jade Sphere", "Jade Sphere",
				"Prickly Robe", "Prickly Robe",
				"Sappo Feruso", "Sappo Feruso",
				"Daitya", "Daitya",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Heros", "Heros",
				"Kuvalayapida", "Kuvalayapida",
				"Pani",
				"Kala",
				"Ereshkigal",
				"Puadotaci",
			],
		},
		{
			"preset_id": PRESET_LP_SABINA_CONTROL,
			"display_name": "LP - Sabina Control (v35)",
			"bot_name": "Bot: Patricia (Sabina Control)",
			"emperor_id": "Emperor of Lost Paradise",
			"archetype": "meta_control",
			"summary": "v0.1.0-dev.35 champion (59.4% PtsWR, 45.8% WR, 35 Emperor finishes in 48g): LP Value Control upgraded with Sabina, Grendel, and Tawiskala x2 to break turn-cap stalemates.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.SLUMBER,
				GameConstantsScript.StatusType.PARALYZED,
			],
			"card_ids": [
				"Sabina",
				"Ashmodai", "Ashmodai",
				"Fair Trade", "Fair Trade",
				"Leviathan", "Leviathan",
				"Sappo Feruso", "Sappo Feruso",
				"Tawiskala", "Tawiskala",
				"Befana", "Befana",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Vodnik", "Vodnik",
				"Grendel",
				"Grim Reaper",
				"Heros", "Heros",
				"Alardi",
				"Blood Offering", "Blood Offering",
				"Ereshkigal",
				"Puadotaci",
				"Satan",
				"Elel",
			],
		},
		{
			"preset_id": PRESET_VEDA_SABINA_ROBE,
			"display_name": "Veda - Sabina Robe Control (v35)",
			"bot_name": "Bot: Gagan (Sabina Robe Control)",
			"emperor_id": "VedaEmperor1",
			"archetype": "fortress",
			"summary": "v0.1.0-dev.35 champion (59.4% PtsWR, 45.8% WR, 36 Emperor finishes in 48g): Veda Robe Control reinforced with Sabina, Lilith x2, and Dera Buranka to close control mirrors.",
			"curse_queue": [
				GameConstantsScript.StatusType.BLINDNESS,
				GameConstantsScript.StatusType.GROUNDED,
				GameConstantsScript.StatusType.PARALYZED,
				GameConstantsScript.StatusType.SLUMBER,
			],
			"card_ids": [
				"Sabina",
				"Calamity", "Calamity",
				"Diti", "Diti",
				"Lilith", "Lilith",
				"Alaksmi", "Alaksmi",
				"Kubera",
				"Jade Sphere", "Jade Sphere",
				"Prickly Robe", "Prickly Robe",
				"Lamastu", "Lamastu",
				"Daitya", "Daitya",
				"Erge", "Erge",
				"Nintu", "Nintu",
				"Dera Buranka",
				"Heros", "Heros",
				"Kuvalayapida", "Kuvalayapida",
				"Pani",
				"Ereshkigal",
				"Puadotaci",
			],
		},
	]


static func get_public_bot_display_name(preset_info: Dictionary) -> String:
	var emperor_id: String = str(preset_info.get("emperor_id", ""))
	if emperor_id == "VedaEmperor1":
		return "Veda"
	return "Lost Paradise"


static func get_random_pool_ids_for_difficulty(difficulty: int) -> Array[String]:
	match difficulty:
		0: # BotAI.Difficulty.EASY
			return EASY_RANDOM_PRESET_IDS
		1: # BotAI.Difficulty.NORMAL
			return NORMAL_RANDOM_PRESET_IDS
		2: # BotAI.Difficulty.INTERMEDIATE
			return INTERMEDIATE_RANDOM_PRESET_IDS
		_: # BotAI.Difficulty.EXPERT
			return TOP_WINRATE_RANDOM_PRESET_IDS


static func get_preset_for_difficulty(preset_id: String, difficulty: int) -> Dictionary:
	var all_presets := get_all_presets()
	if not preset_id.is_empty() and preset_id != PRESET_RANDOM_ID:
		return get_preset_by_id(preset_id)
	var pool_ids: Array[String] = get_random_pool_ids_for_difficulty(difficulty)
	var pool: Array[Dictionary] = []
	for candidate in all_presets:
		if pool_ids.has(str(candidate.get("preset_id", ""))):
			pool.append(candidate)
	if not pool.is_empty():
		return pool[randi() % pool.size()]
	return get_preset_by_id(PRESET_RANDOM_ID)


static func get_preset_by_id(preset_id: String) -> Dictionary:
	var all_presets := get_all_presets()
	if preset_id.is_empty() or preset_id == PRESET_RANDOM_ID:
		var top_pool: Array[Dictionary] = []
		for candidate in all_presets:
			if TOP_WINRATE_RANDOM_PRESET_IDS.has(str(candidate.get("preset_id", ""))):
				top_pool.append(candidate)
		if not top_pool.is_empty():
			return top_pool[randi() % top_pool.size()]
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
