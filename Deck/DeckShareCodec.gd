class_name DeckShareCodec
extends RefCounted

## Deck share code encoder/decoder supporting PCA4 (LEB128 varint IDs + flag-driven metadata),
## plus backward-compatible PCA3, PCA2, PCA1, and JSON decoding.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const DeckDataScript := preload("res://Shared/Deck/DeckData.gd")
const DeckValidatorScript := preload("res://Shared/Deck/DeckValidator.gd")
const CardShareRegistryScript := preload("res://Shared/Deck/CardShareRegistry.gd")

const PREFIX_V1: String = "PCA1:"
const PREFIX_V2: String = "PCA2:"
const PREFIX_V3: String = "PCA3:"
const PREFIX_V4: String = "PCA4:"

# PCA4 byte 0 metadata flags (flag-driven, no hardcoded emperor index checks).
const FLAG_HAS_NAME: int = 0x01
const FLAG_HAS_CURSE_QUEUE: int = 0x02
const FLAG_HAS_FACTION_META: int = 0x04

const MAX_VARINT_SHIFT: int = 35
const MAX_DECK_NAME_CHARS: int = 28
const MAX_DECK_NAME_BYTES: int = 64


static func base64url_encode(raw_bytes: PackedByteArray) -> String:
	var base64_text: String = Marshalls.raw_to_base64(raw_bytes)
	return base64_text.replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")


static func base64url_decode(encoded_text: String) -> PackedByteArray:
	var standard: String = encoded_text.strip_edges().replace("-", "+").replace("_", "/")
	var remainder: int = standard.length() % 4
	if remainder > 0:
		standard += "=".repeat(4 - remainder)
	return Marshalls.base64_to_raw(standard)


static func write_varint(buffer: PackedByteArray, value: int) -> void:
	var remaining: int = maxi(value, 0)
	while true:
		var byte_value: int = remaining & 0x7F
		remaining >>= 7
		if remaining != 0:
			buffer.append(byte_value | 0x80)
		else:
			buffer.append(byte_value)
			break


static func read_varint(packet: PackedByteArray, start_cursor: int) -> Dictionary:
	var result_value: int = 0
	var bit_shift: int = 0
	var cursor: int = start_cursor
	while cursor < packet.size():
		if bit_shift >= MAX_VARINT_SHIFT:
			return {"ok": false, "error": "Malformed varint (too many bytes)."}
		var byte_value: int = int(packet[cursor])
		cursor += 1
		result_value |= (byte_value & 0x7F) << bit_shift
		if (byte_value & 0x80) == 0:
			return {"ok": true, "value": result_value, "cursor": cursor}
		bit_shift += 7
	return {"ok": false, "error": "Truncated varint."}


static func lookup_code_for_card_id(card_id: String, code_overrides: Dictionary = {}) -> int:
	if code_overrides.has(card_id):
		return int(code_overrides[card_id])
	return CardShareRegistryScript.get_code_for_card_id(card_id)


static func lookup_card_id_for_code(share_code: int, reverse_overrides: Dictionary = {}) -> String:
	if reverse_overrides.has(share_code):
		return str(reverse_overrides[share_code])
	return CardShareRegistryScript.get_card_id_for_code(share_code)


static func encode_deck_share_v4(
	deck: DeckData,
	emperor_order: Array[String] = [],
	code_overrides: Dictionary = {},
	faction_meta_bytes: PackedByteArray = PackedByteArray()
) -> String:
	var emp_code: int = lookup_code_for_card_id(deck.emperor_id, code_overrides)
	if emp_code <= 0:
		return encode_deck_share_v2(deck, emperor_order)

	var singles: Array[int] = []
	var doubles: Array[int] = []
	var counts: Dictionary = {}
	for card_id in deck.card_ids:
		counts[card_id] = int(counts.get(card_id, 0)) + 1
	for card_id_var in counts.keys():
		var card_code: int = lookup_code_for_card_id(str(card_id_var), code_overrides)
		if card_code <= 0:
			return encode_deck_share_v2(deck, emperor_order)
		var copy_count: int = int(counts[card_id_var])
		while copy_count >= 2:
			doubles.append(card_code)
			copy_count -= 2
		if copy_count == 1:
			singles.append(card_code)
	singles.sort()
	doubles.sort()

	var clean_name: String = deck.deck_name.strip_edges().substr(0, MAX_DECK_NAME_CHARS)
	var name_bytes: PackedByteArray = clean_name.to_utf8_buffer()
	var has_name: bool = not name_bytes.is_empty() and name_bytes.size() <= MAX_DECK_NAME_BYTES
	var has_curse_queue: bool = (deck.get_faction() == GameConstantsScript.Faction.LP)
	var has_faction_meta: bool = not faction_meta_bytes.is_empty()

	var flags: int = 0
	if has_name:
		flags |= FLAG_HAS_NAME
	if has_curse_queue:
		flags |= FLAG_HAS_CURSE_QUEUE
	if has_faction_meta:
		flags |= FLAG_HAS_FACTION_META

	var packet := PackedByteArray()
	packet.append(flags)
	write_varint(packet, emp_code)
	if has_curse_queue:
		var sanitized_queue: Array[int] = DeckDataScript.sanitize_curse_queue(deck.curse_queue)
		var packed_queue: int = (
			((clampi(sanitized_queue[0] - 1, 0, 3)) << 6)
			| ((clampi(sanitized_queue[1] - 1, 0, 3)) << 4)
			| ((clampi(sanitized_queue[2] - 1, 0, 3)) << 2)
			| (clampi(sanitized_queue[3] - 1, 0, 3))
		)
		packet.append(packed_queue)
	if has_faction_meta:
		write_varint(packet, faction_meta_bytes.size())
		packet.append_array(faction_meta_bytes)
	write_varint(packet, singles.size())
	for single_code in singles:
		write_varint(packet, single_code)
	write_varint(packet, doubles.size())
	for double_code in doubles:
		write_varint(packet, double_code)
	if has_name:
		write_varint(packet, name_bytes.size())
		packet.append_array(name_bytes)
	return PREFIX_V4 + base64url_encode(packet)


static func encode_deck_share_v3(deck: DeckData, emperor_order: Array[String] = []) -> String:
	var resolved_emperors: Array[String] = emperor_order if not emperor_order.is_empty() else DeckValidatorScript.VALID_EMPEROR_IDS
	var emp_idx: int = resolved_emperors.find(deck.emperor_id)
	if emp_idx < 0:
		emp_idx = 0
	var singles: Array[int] = []
	var doubles: Array[int] = []
	var counts: Dictionary = {}
	for card_id in deck.card_ids:
		counts[card_id] = int(counts.get(card_id, 0)) + 1
	for card_id_var in counts.keys():
		var card_code: int = CardShareRegistryScript.get_code_for_card_id(str(card_id_var))
		if card_code <= 0 or card_code > 255:
			return encode_deck_share_v2(deck, resolved_emperors)
		var copy_count: int = int(counts[card_id_var])
		while copy_count >= 2:
			doubles.append(card_code)
			copy_count -= 2
		if copy_count == 1:
			singles.append(card_code)
	singles.sort()
	doubles.sort()
	var clean_name: String = deck.deck_name.strip_edges().substr(0, MAX_DECK_NAME_CHARS)
	var name_bytes: PackedByteArray = clean_name.to_utf8_buffer()
	var has_name: bool = not name_bytes.is_empty() and name_bytes.size() <= MAX_DECK_NAME_BYTES
	var packet := PackedByteArray()
	packet.append((emp_idx & 0x0F) | (0x80 if has_name else 0x00))
	if emp_idx == 0:
		var sanitized_queue: Array[int] = DeckDataScript.sanitize_curse_queue(deck.curse_queue)
		var packed_queue: int = (
			((clampi(sanitized_queue[0] - 1, 0, 3)) << 6)
			| ((clampi(sanitized_queue[1] - 1, 0, 3)) << 4)
			| ((clampi(sanitized_queue[2] - 1, 0, 3)) << 2)
			| (clampi(sanitized_queue[3] - 1, 0, 3))
		)
		packet.append(packed_queue)
	packet.append(singles.size())
	for single_code in singles:
		packet.append(single_code)
	packet.append(doubles.size())
	for double_code in doubles:
		packet.append(double_code)
	if has_name:
		packet.append(name_bytes.size())
		packet.append_array(name_bytes)
	return PREFIX_V3 + base64url_encode(packet)


static func encode_deck_share_v2(deck: DeckData, emperor_order: Array[String] = []) -> String:
	var resolved_emperors: Array[String] = emperor_order if not emperor_order.is_empty() else DeckValidatorScript.VALID_EMPEROR_IDS
	var emp_idx: int = resolved_emperors.find(deck.emperor_id)
	if emp_idx < 0:
		emp_idx = 0
	var queue_str: String = ""
	if emp_idx == 0:
		for status_id in DeckDataScript.sanitize_curse_queue(deck.curse_queue):
			queue_str += str(status_id)
	var clean_name: String = deck.deck_name.strip_edges().replace("|", " ").substr(0, MAX_DECK_NAME_CHARS)
	var counts: Dictionary = {}
	for card_id in deck.card_ids:
		counts[card_id] = int(counts.get(card_id, 0)) + 1
	var unique_ids: Array = counts.keys()
	unique_ids.sort()
	var card_parts: PackedStringArray = []
	for card_id_var in unique_ids:
		var card_id_str: String = str(card_id_var)
		var copy_count: int = int(counts[card_id_var])
		card_parts.append(card_id_str if copy_count == 1 else ("%s*%d" % [card_id_str, copy_count]))
	var raw_str: String = "%d|%s|%s|%s" % [emp_idx, queue_str, clean_name, ",".join(card_parts)]
	var raw_bytes: PackedByteArray = raw_str.to_utf8_buffer()
	var orig_len: int = raw_bytes.size()
	var compressed: PackedByteArray = raw_bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	var packet := PackedByteArray()
	packet.append((orig_len >> 8) & 0xFF)
	packet.append(orig_len & 0xFF)
	packet.append_array(compressed)
	return PREFIX_V2 + base64url_encode(packet)


static func parse_deck_share_v4(
	encoded_payload: String,
	valid_card_lookup: Dictionary = {},
	emperor_order: Array[String] = [],
	reverse_overrides: Dictionary = {}
) -> Dictionary:
	var resolved_emperors: Array[String] = emperor_order if not emperor_order.is_empty() else DeckValidatorScript.VALID_EMPEROR_IDS
	var packet: PackedByteArray = base64url_decode(encoded_payload)
	if packet.size() < 4:
		return {"ok": false, "error": "Invalid PCA4 deck code (too short)."}

	var cursor: int = 0
	var flags: int = int(packet[cursor])
	cursor += 1
	var has_name: bool = (flags & FLAG_HAS_NAME) != 0
	var has_curse_queue: bool = (flags & FLAG_HAS_CURSE_QUEUE) != 0
	var has_faction_meta: bool = (flags & FLAG_HAS_FACTION_META) != 0

	var emp_read: Dictionary = read_varint(packet, cursor)
	if not bool(emp_read.get("ok", false)):
		return {"ok": false, "error": "Truncated PCA4 Emperor code."}
	var emp_code: int = int(emp_read["value"])
	cursor = int(emp_read["cursor"])
	var emperor_id: String = lookup_card_id_for_code(emp_code, reverse_overrides)
	if emperor_id.is_empty() or not (emperor_id in resolved_emperors):
		return {"ok": false, "error": "Unknown Emperor code #%d in PCA4 deck." % emp_code}

	var typed_queue: Array[int] = []
	if has_curse_queue:
		if cursor >= packet.size():
			return {"ok": false, "error": "Truncated PCA4 curse queue."}
		var packed_queue: int = int(packet[cursor])
		cursor += 1
		typed_queue = [
			((packed_queue >> 6) & 0x03) + 1,
			((packed_queue >> 4) & 0x03) + 1,
			((packed_queue >> 2) & 0x03) + 1,
			(packed_queue & 0x03) + 1,
		]

	var parsed_faction_meta := PackedByteArray()
	if has_faction_meta:
		var meta_len_read: Dictionary = read_varint(packet, cursor)
		if not bool(meta_len_read.get("ok", false)):
			return {"ok": false, "error": "Truncated PCA4 faction metadata length."}
		var meta_len: int = int(meta_len_read["value"])
		cursor = int(meta_len_read["cursor"])
		if cursor + meta_len > packet.size():
			return {"ok": false, "error": "Truncated PCA4 faction metadata payload."}
		parsed_faction_meta = packet.slice(cursor, cursor + meta_len)
		cursor += meta_len

	var imported_cards: Array[String] = []
	var unknown_codes: Array[String] = []

	var singles_count_read: Dictionary = read_varint(packet, cursor)
	if not bool(singles_count_read.get("ok", false)):
		return {"ok": false, "error": "Truncated PCA4 singles count."}
	var single_count: int = int(singles_count_read["value"])
	cursor = int(singles_count_read["cursor"])
	for _i in range(single_count):
		var single_read: Dictionary = read_varint(packet, cursor)
		if not bool(single_read.get("ok", false)):
			return {"ok": false, "error": "Truncated PCA4 singles list."}
		var single_code: int = int(single_read["value"])
		cursor = int(single_read["cursor"])
		var single_card_id: String = lookup_card_id_for_code(single_code, reverse_overrides)
		if single_card_id.is_empty() or (not valid_card_lookup.is_empty() and not valid_card_lookup.has(single_card_id)):
			unknown_codes.append("#%d" % single_code)
		else:
			imported_cards.append(single_card_id)

	var doubles_count_read: Dictionary = read_varint(packet, cursor)
	if not bool(doubles_count_read.get("ok", false)):
		return {"ok": false, "error": "Truncated PCA4 doubles count."}
	var double_count: int = int(doubles_count_read["value"])
	cursor = int(doubles_count_read["cursor"])
	for _j in range(double_count):
		var double_read: Dictionary = read_varint(packet, cursor)
		if not bool(double_read.get("ok", false)):
			return {"ok": false, "error": "Truncated PCA4 doubles list."}
		var double_code: int = int(double_read["value"])
		cursor = int(double_read["cursor"])
		var double_card_id: String = lookup_card_id_for_code(double_code, reverse_overrides)
		if double_card_id.is_empty() or (not valid_card_lookup.is_empty() and not valid_card_lookup.has(double_card_id)):
			unknown_codes.append("#%d" % double_code)
		else:
			imported_cards.append(double_card_id)
			imported_cards.append(double_card_id)

	if not unknown_codes.is_empty():
		return {"ok": false, "error": "Unknown card code(s): %s" % ", ".join(unknown_codes.slice(0, 4))}

	var deck_name: String = "Imported Deck"
	if has_name and cursor < packet.size():
		var name_len_read: Dictionary = read_varint(packet, cursor)
		if bool(name_len_read.get("ok", false)):
			var name_len: int = int(name_len_read["value"])
			cursor = int(name_len_read["cursor"])
			if cursor + name_len <= packet.size():
				var parsed_name: String = packet.slice(cursor, cursor + name_len).get_string_from_utf8().strip_edges()
				if not parsed_name.is_empty():
					deck_name = parsed_name.substr(0, MAX_DECK_NAME_CHARS)

	var imported := DeckDataScript.new()
	imported.deck_id = "deck_%d_%d" % [Time.get_unix_time_from_system(), randi() % 10000]
	imported.deck_name = deck_name
	imported.emperor_id = emperor_id
	imported.curse_queue = DeckDataScript.sanitize_curse_queue(typed_queue)
	imported.card_ids = imported_cards
	return {"ok": true, "deck": imported, "faction_meta": parsed_faction_meta}


static func parse_deck_share_v3(
	encoded_payload: String,
	valid_card_lookup: Dictionary = {},
	emperor_order: Array[String] = []
) -> Dictionary:
	var resolved_emperors: Array[String] = emperor_order if not emperor_order.is_empty() else DeckValidatorScript.VALID_EMPEROR_IDS
	var packet: PackedByteArray = base64url_decode(encoded_payload)
	if packet.size() < 3:
		return {"ok": false, "error": "Invalid PCA3 deck code (too short)."}
	var cursor: int = 0
	var header: int = int(packet[cursor])
	cursor += 1
	var emp_idx: int = header & 0x0F
	var has_name: bool = (header & 0x80) != 0
	if emp_idx < 0 or emp_idx >= resolved_emperors.size():
		return {"ok": false, "error": "Unknown Emperor index in PCA3 code."}
	var typed_queue: Array[int] = []
	if emp_idx == 0:
		if cursor >= packet.size():
			return {"ok": false, "error": "Truncated PCA3 curse queue."}
		var packed_queue: int = int(packet[cursor])
		cursor += 1
		typed_queue = [
			((packed_queue >> 6) & 0x03) + 1,
			((packed_queue >> 4) & 0x03) + 1,
			((packed_queue >> 2) & 0x03) + 1,
			(packed_queue & 0x03) + 1,
		]
	var imported_cards: Array[String] = []
	var unknown_codes: Array[String] = []
	if cursor >= packet.size():
		return {"ok": false, "error": "Truncated PCA3 singles count."}
	var single_count: int = int(packet[cursor])
	cursor += 1
	for _i in range(single_count):
		if cursor >= packet.size():
			return {"ok": false, "error": "Truncated PCA3 singles list."}
		var single_code: int = int(packet[cursor])
		cursor += 1
		var single_card_id: String = CardShareRegistryScript.get_card_id_for_code(single_code)
		if single_card_id.is_empty() or (not valid_card_lookup.is_empty() and not valid_card_lookup.has(single_card_id)):
			unknown_codes.append("#%d" % single_code)
		else:
			imported_cards.append(single_card_id)
	if cursor >= packet.size():
		return {"ok": false, "error": "Truncated PCA3 doubles count."}
	var double_count: int = int(packet[cursor])
	cursor += 1
	for _j in range(double_count):
		if cursor >= packet.size():
			return {"ok": false, "error": "Truncated PCA3 doubles list."}
		var double_code: int = int(packet[cursor])
		cursor += 1
		var double_card_id: String = CardShareRegistryScript.get_card_id_for_code(double_code)
		if double_card_id.is_empty() or (not valid_card_lookup.is_empty() and not valid_card_lookup.has(double_card_id)):
			unknown_codes.append("#%d" % double_code)
		else:
			imported_cards.append(double_card_id)
			imported_cards.append(double_card_id)
	if not unknown_codes.is_empty():
		return {"ok": false, "error": "Unknown card code(s): %s" % ", ".join(unknown_codes.slice(0, 4))}
	var deck_name: String = "Imported Deck"
	if has_name and cursor < packet.size():
		var name_len: int = int(packet[cursor])
		cursor += 1
		if cursor + name_len <= packet.size():
			var parsed_name: String = packet.slice(cursor, cursor + name_len).get_string_from_utf8().strip_edges()
			if not parsed_name.is_empty():
				deck_name = parsed_name.substr(0, MAX_DECK_NAME_CHARS)
	var imported := DeckDataScript.new()
	imported.deck_id = "deck_%d_%d" % [Time.get_unix_time_from_system(), randi() % 10000]
	imported.deck_name = deck_name
	imported.emperor_id = resolved_emperors[emp_idx]
	imported.curse_queue = DeckDataScript.sanitize_curse_queue(typed_queue)
	imported.card_ids = imported_cards
	return {"ok": true, "deck": imported}


static func parse_deck_share_v2(
	encoded_payload: String,
	valid_card_lookup: Dictionary = {},
	emperor_order: Array[String] = []
) -> Dictionary:
	var resolved_emperors: Array[String] = emperor_order if not emperor_order.is_empty() else DeckValidatorScript.VALID_EMPEROR_IDS
	var packet: PackedByteArray = base64url_decode(encoded_payload)
	if packet.size() < 3:
		return {"ok": false, "error": "Invalid PCA2 deck code (too short)."}
	var orig_len: int = (int(packet[0]) << 8) | int(packet[1])
	if orig_len <= 0 or orig_len > 8192:
		return {"ok": false, "error": "Invalid PCA2 deck code header."}
	var compressed: PackedByteArray = packet.slice(2)
	var raw_bytes: PackedByteArray = compressed.decompress(orig_len, FileAccess.COMPRESSION_DEFLATE)
	if raw_bytes.is_empty():
		return {"ok": false, "error": "Could not decompress PCA2 deck code."}
	var raw_str: String = raw_bytes.get_string_from_utf8()
	var fields: PackedStringArray = raw_str.split("|", true, 3)
	if fields.size() < 4:
		return {"ok": false, "error": "Malformed PCA2 deck code."}
	var emp_idx: int = int(fields[0])
	if emp_idx < 0 or emp_idx >= resolved_emperors.size():
		return {"ok": false, "error": "Unknown Emperor index in PCA2 code."}
	var imported := DeckDataScript.new()
	imported.deck_id = "deck_%d_%d" % [Time.get_unix_time_from_system(), randi() % 10000]
	imported.emperor_id = resolved_emperors[emp_idx]
	var typed_queue: Array[int] = []
	for i in range(fields[1].length()):
		typed_queue.append(int(fields[1][i]))
	imported.curse_queue = DeckDataScript.sanitize_curse_queue(typed_queue)
	var raw_name: String = fields[2].strip_edges()
	imported.deck_name = raw_name.substr(0, MAX_DECK_NAME_CHARS) if not raw_name.is_empty() else "Imported Deck"
	var imported_cards: Array[String] = []
	var unknown_cards: Array[String] = []
	var cards_segment: String = fields[3].strip_edges()
	if not cards_segment.is_empty():
		for token in cards_segment.split(","):
			var part: String = token.strip_edges()
			if part.is_empty():
				continue
			var card_id_str: String = part
			var copy_count: int = 1
			var star_pos: int = part.rfind("*")
			if star_pos > 0:
				card_id_str = part.substr(0, star_pos)
				copy_count = clampi(int(part.substr(star_pos + 1)), 1, 10)
			if not valid_card_lookup.is_empty() and not valid_card_lookup.has(card_id_str):
				unknown_cards.append(card_id_str)
				continue
			for _copy_idx in range(copy_count):
				imported_cards.append(card_id_str)
	if not unknown_cards.is_empty():
		return {"ok": false, "error": "Unknown card(s): %s" % ", ".join(unknown_cards.slice(0, 4))}
	imported.card_ids = imported_cards
	return {"ok": true, "deck": imported}


static func parse_deck_share_text(
	raw_text: String,
	valid_card_lookup: Dictionary = {},
	emperor_order: Array[String] = [],
	reverse_overrides: Dictionary = {}
) -> Dictionary:
	var resolved_emperors: Array[String] = emperor_order if not emperor_order.is_empty() else DeckValidatorScript.VALID_EMPEROR_IDS
	var trimmed: String = raw_text.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error": "Paste a deck code or JSON first."}
	if trimmed.begins_with(PREFIX_V4):
		return parse_deck_share_v4(trimmed.substr(PREFIX_V4.length()), valid_card_lookup, resolved_emperors, reverse_overrides)
	if trimmed.begins_with(PREFIX_V3):
		return parse_deck_share_v3(trimmed.substr(PREFIX_V3.length()), valid_card_lookup, resolved_emperors)
	if trimmed.begins_with(PREFIX_V2):
		return parse_deck_share_v2(trimmed.substr(PREFIX_V2.length()), valid_card_lookup, resolved_emperors)
	var json_str: String = trimmed
	if trimmed.begins_with(PREFIX_V1):
		var encoded: String = trimmed.substr(PREFIX_V1.length()).strip_edges()
		json_str = Marshalls.base64_to_utf8(encoded)
		if json_str.is_empty():
			return {"ok": false, "error": "Invalid deck code (base64 decode failed)."}
	var parsed: Variant = JSON.parse_string(json_str)
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Could not parse deck code or JSON."}
	var data_dict: Dictionary = parsed as Dictionary
	var imported := DeckDataScript.new()
	imported.deck_id = "deck_%d_%d" % [Time.get_unix_time_from_system(), randi() % 10000]
	var raw_name: String = str(data_dict.get("name", data_dict.get("deck_name", "Imported Deck"))).strip_edges()
	imported.deck_name = raw_name.substr(0, MAX_DECK_NAME_CHARS) if not raw_name.is_empty() else "Imported Deck"
	var raw_emp: String = str(data_dict.get("emperor", data_dict.get("emperor_id", "Emperor of Lost Paradise"))).strip_edges()
	if not (raw_emp in resolved_emperors):
		return {"ok": false, "error": "Unknown Emperor '%s'." % raw_emp}
	imported.emperor_id = raw_emp
	var raw_queue: Variant = data_dict.get("curse_queue", [])
	var typed_queue: Array[int] = []
	if raw_queue is Array:
		for item in raw_queue:
			typed_queue.append(int(item))
	imported.curse_queue = DeckDataScript.sanitize_curse_queue(typed_queue)
	var raw_cards: Variant = data_dict.get("cards", data_dict.get("card_ids", []))
	if not (raw_cards is Array):
		return {"ok": false, "error": "Deck code missing card list."}
	var imported_cards: Array[String] = []
	var unknown_cards: Array[String] = []
	for item in raw_cards:
		var card_id_str: String = str(item).strip_edges()
		if card_id_str.is_empty():
			continue
		if not valid_card_lookup.is_empty() and not valid_card_lookup.has(card_id_str):
			unknown_cards.append(card_id_str)
			continue
		imported_cards.append(card_id_str)
	if not unknown_cards.is_empty():
		return {"ok": false, "error": "Unknown card(s): %s" % ", ".join(unknown_cards.slice(0, 4))}
	imported.card_ids = imported_cards
	return {"ok": true, "deck": imported}
