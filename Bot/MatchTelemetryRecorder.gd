class_name MatchTelemetryRecorder
extends RefCounted

## Lightweight structured telemetry recorder for Player-vs-Bot matches.
## Captures match metadata, decks, mulligan choices, per-turn/per-action timelines,
## hands, AP, LP curse queues, full board states, and match outcome as JSON.
## Also provides chunking, local offline queuing, and server-side JSON persistence helpers.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")

const SCHEMA_VERSION: int = 2
const CHUNK_SIZE_CHARS: int = 8192
const MAX_PAYLOAD_BYTES: int = 2097152
const MAX_CHUNKS: int = 256
const TELEMETRY_QUEUE_DIR: String = "user://telemetry_queue"
const PUBLIC_EXPORT_SUBDIR: String = "ProjectCA/match_logs"
const MAX_QUEUED_FLUSH_PER_CONNECT: int = 10
const KEYFRAME_EVENT_TYPES: Array[String] = ["match_start", "turn_start", "game_over", "abandoned"]

var match_id: String = ""
var match_mode: String = "bot"
var started_at_utc: String = ""
var started_unix_time: float = 0.0
var is_active: bool = false
var is_finalized: bool = false

var header_data: Dictionary = {}
var mulligan_data: Dictionary = {}
var events: Array[Dictionary] = []
var result_data: Dictionary = {}
var last_state_snapshot: Dictionary = {}
var last_state_json_by_section: Dictionary = {}


func begin_match(
	player_name_value: String,
	room_code_value: String,
	bot_preset_info: Dictionary,
	difficulty_value: int,
	player_deck: DeckData,
	bot_deck: DeckData
) -> void:
	started_unix_time = Time.get_unix_time_from_system()
	started_at_utc = Time.get_datetime_string_from_system(true, true)
	match_mode = "bot"
	match_id = "bot_%d_%04d" % [int(started_unix_time), randi() % 10000]
	is_active = true
	is_finalized = false
	events.clear()
	result_data.clear()
	last_state_snapshot.clear()
	last_state_json_by_section.clear()

	mulligan_data = {
		"p1": {"offered": [], "kept": [], "returned": [], "final_hand": []},
		"p2": {"offered": [], "kept": [], "returned": [], "final_hand": []},
	}

	header_data = {
		"schema_version": SCHEMA_VERSION,
		"resource": {
			"service.name": "ProjectCA.Match.Bot",
			"telemetry.format": "otel-structured-delta-v2",
		},
		"match_type": "bot",
		"match_id": match_id,
		"started_at_utc": started_at_utc,
		"room_code": room_code_value if not room_code_value.is_empty() else "offline",
		"player_name": player_name_value if not player_name_value.is_empty() else "Player",
		"bot": {
			"preset_id": str(bot_preset_info.get("preset_id", "unknown")),
			"display_name": str(bot_preset_info.get("bot_name", bot_preset_info.get("display_name", "Bot"))),
			"archetype": str(bot_preset_info.get("archetype", "control")),
			"difficulty": format_difficulty_name(difficulty_value),
			"difficulty_id": difficulty_value,
		},
		"player_deck": serialize_deck_summary(player_deck),
		"bot_deck": serialize_deck_summary(bot_deck),
		"starting_player_id": 0,
	}


func begin_pvp_match(
	room_code_value: String,
	player1_name_value: String,
	player2_name_value: String,
	player1_deck: DeckData,
	player2_deck: DeckData
) -> void:
	started_unix_time = Time.get_unix_time_from_system()
	started_at_utc = Time.get_datetime_string_from_system(true, true)
	match_mode = "pvp"
	match_id = "pvp_%d_%04d" % [int(started_unix_time), randi() % 10000]
	is_active = true
	is_finalized = false
	events.clear()
	result_data.clear()
	last_state_snapshot.clear()
	last_state_json_by_section.clear()

	mulligan_data = {
		"p1": {"offered": [], "kept": [], "returned": [], "final_hand": []},
		"p2": {"offered": [], "kept": [], "returned": [], "final_hand": []},
	}

	var p1_label: String = player1_name_value.strip_edges()
	var p2_label: String = player2_name_value.strip_edges()
	header_data = {
		"schema_version": SCHEMA_VERSION,
		"resource": {
			"service.name": "ProjectCA.Match.PvP",
			"telemetry.format": "otel-structured-delta-v2",
		},
		"match_type": "pvp",
		"match_id": match_id,
		"started_at_utc": started_at_utc,
		"room_code": room_code_value if not room_code_value.is_empty() else "pvp",
		"player1_name": p1_label if not p1_label.is_empty() else "Player1",
		"player2_name": p2_label if not p2_label.is_empty() else "Player2",
		"p1_deck": serialize_deck_summary(player1_deck),
		"p2_deck": serialize_deck_summary(player2_deck),
		"starting_player_id": 0,
	}


func record_mulligan_offered(player_id: int, offered_cards: Array) -> void:
	if not is_active or is_finalized:
		return
	var player_key: String = "p1" if player_id == 1 else "p2"
	var card_keys: Array[String] = []
	for card_entry in offered_cards:
		if is_instance_valid(card_entry) and card_entry is BaseCard:
			card_keys.append((card_entry as BaseCard).get_database_key())
	if mulligan_data.has(player_key):
		mulligan_data[player_key]["offered"] = card_keys


func record_mulligan_resolved(player_id: int, kept_cards: Array, returned_cards: Array, final_hand_cards: Array) -> void:
	if not is_active or is_finalized:
		return
	var player_key: String = "p1" if player_id == 1 else "p2"
	if not mulligan_data.has(player_key):
		return
	mulligan_data[player_key]["kept"] = extract_card_keys(kept_cards)
	mulligan_data[player_key]["returned"] = extract_card_keys(returned_cards)
	mulligan_data[player_key]["final_hand"] = extract_card_keys(final_hand_cards)


func record_match_started(match_host: Node, starting_player_id: int) -> void:
	if not is_active or is_finalized:
		return
	header_data["starting_player_id"] = starting_player_id
	record_event(match_host, "match_start", starting_player_id, {
		"starting_player_id": starting_player_id,
		"belief_crystal_player_id": 2 if starting_player_id == 1 else 1,
	})


func get_log_category() -> String:
	return "ProjectCA.Match.PvP" if match_mode == "pvp" else "ProjectCA.Match.Bot"


func build_state_payload_for_event(match_host: Node, event_type: String) -> Dictionary:
	var full_state: Dictionary = capture_match_state(match_host)
	var is_keyframe: bool = KEYFRAME_EVENT_TYPES.has(event_type) or last_state_snapshot.is_empty()
	var p1_json: String = JSON.stringify(full_state.get("p1", {}))
	var p2_json: String = JSON.stringify(full_state.get("p2", {}))
	var board_json: String = JSON.stringify(full_state.get("board", []))

	var result_payload: Dictionary = {}
	if is_keyframe:
		result_payload["state"] = full_state
	else:
		var delta: Dictionary = {}
		if p1_json != str(last_state_json_by_section.get("p1", "")):
			delta["p1"] = full_state.get("p1", {})
		if p2_json != str(last_state_json_by_section.get("p2", "")):
			delta["p2"] = full_state.get("p2", {})
		if board_json != str(last_state_json_by_section.get("board", "")):
			delta["board"] = full_state.get("board", [])
		if not delta.is_empty():
			result_payload["state_delta"] = delta

	last_state_snapshot = full_state
	last_state_json_by_section["p1"] = p1_json
	last_state_json_by_section["p2"] = p2_json
	last_state_json_by_section["board"] = board_json
	return result_payload


func record_event(match_host: Node, event_type: String, actor_player_id: int, details: Dictionary = {}) -> void:
	if not is_active or is_finalized or match_host == null:
		return
	var elapsed_seconds: float = snappedf(maxf(0.0, Time.get_unix_time_from_system() - started_unix_time), 0.01)
	var event_entry: Dictionary = {
		"seq": events.size() + 1,
		"t_sec": elapsed_seconds,
		"round": int(match_host.get("game_round")),
		"active_player": int(match_host.get("current_player_id")),
		"actor": actor_player_id,
		"category": get_log_category(),
		"severity": "WARN" if event_type == "abandoned" else "INFO",
		"type": event_type,
		"details": details.duplicate(true),
	}
	var state_block: Dictionary = build_state_payload_for_event(match_host, event_type)
	for state_key in state_block.keys():
		event_entry[state_key] = state_block[state_key]
	events.append(event_entry)


func finalize_match(match_host: Node, winner_player_id: int, reason: String) -> String:
	if not is_active or is_finalized:
		return ""
	is_finalized = true

	var finished_at_utc: String = Time.get_datetime_string_from_system(true, true)
	var duration_seconds: float = snappedf(maxf(0.0, Time.get_unix_time_from_system() - started_unix_time), 0.01)

	var resolved_reason: String = reason.strip_edges()
	if resolved_reason.is_empty():
		if winner_player_id == 0:
			resolved_reason = "simultaneous_emperor_defeat"
		elif winner_player_id == 1 or winner_player_id == 2:
			resolved_reason = "emperor_defeated"
		else:
			resolved_reason = "abandoned"

	var winner_side: String = "abandoned"
	if match_mode == "pvp":
		if winner_player_id == 1:
			winner_side = "p1"
		elif winner_player_id == 2:
			winner_side = "p2"
		elif winner_player_id == 0:
			winner_side = "draw"
	else:
		if winner_player_id == 1:
			winner_side = "player"
		elif winner_player_id == 2:
			winner_side = "bot"
		elif winner_player_id == 0:
			winner_side = "draw"

	var p1_emp_hp: int = 0
	var p2_emp_hp: int = 0
	var total_rounds: int = 0
	if match_host != null:
		total_rounds = int(match_host.get("game_round"))
		var player1_obj: Player = match_host.get("player1") as Player
		var player2_obj: Player = match_host.get("player2") as Player
		if player1_obj != null and is_instance_valid(player1_obj.emperor_card_node):
			p1_emp_hp = maxi(0, player1_obj.emperor_card_node.current_health)
		if player2_obj != null and is_instance_valid(player2_obj.emperor_card_node):
			p2_emp_hp = maxi(0, player2_obj.emperor_card_node.current_health)

		var final_event_type: String = "game_over" if winner_player_id >= 0 else "abandoned"
		var final_entry: Dictionary = {
			"seq": events.size() + 1,
			"t_sec": duration_seconds,
			"round": total_rounds,
			"active_player": int(match_host.get("current_player_id")),
			"actor": winner_player_id,
			"category": get_log_category(),
			"severity": "WARN" if final_event_type == "abandoned" else "INFO",
			"type": final_event_type,
			"details": {
				"winner_player_id": winner_player_id,
				"winner_side": winner_side,
				"reason": resolved_reason,
			},
		}
		var final_state_block: Dictionary = build_state_payload_for_event(match_host, final_event_type)
		for state_key in final_state_block.keys():
			final_entry[state_key] = final_state_block[state_key]
		events.append(final_entry)

	header_data["finished_at_utc"] = finished_at_utc
	header_data["duration_seconds"] = duration_seconds

	result_data = {
		"winner_player_id": winner_player_id,
		"winner_side": winner_side,
		"reason": resolved_reason,
		"total_rounds": total_rounds,
		"p1_emperor_hp": p1_emp_hp,
		"p2_emperor_hp": p2_emp_hp,
		"total_events": events.size(),
	}

	return JSON.stringify(build_payload())


func build_payload() -> Dictionary:
	var payload: Dictionary = header_data.duplicate(true)
	payload["mulligan"] = mulligan_data.duplicate(true)
	payload["events"] = events
	payload["result"] = result_data.duplicate(true)
	return payload


func capture_match_state(match_host: Node) -> Dictionary:
	var player1_obj: Player = match_host.get("player1") as Player
	var player2_obj: Player = match_host.get("player2") as Player
	return {
		"p1": capture_player_state(match_host, player1_obj, 1),
		"p2": capture_player_state(match_host, player2_obj, 2),
		"board": capture_board_state(match_host),
	}


func capture_player_state(match_host: Node, player_obj: Player, player_id: int) -> Dictionary:
	if player_obj == null:
		return {}
	var effect_mgr: EffectManager = match_host.get("effect_manager") as EffectManager
	var emp_skill_map: Dictionary = match_host.get("emperor_skill_used") as Dictionary
	var hand_snapshot: Array[Dictionary] = []
	for hand_card in player_obj.hand_cards:
		if not is_instance_valid(hand_card):
			continue
		var card_instance: BaseCard = hand_card as BaseCard
		var effective_cost: int = card_instance.current_cost
		if effect_mgr != null:
			effective_cost = effect_mgr.get_effective_card_cost(player_id, card_instance.card_data, card_instance.current_cost)
		hand_snapshot.append({
			"card": card_instance.get_database_key(),
			"cost": effective_cost,
		})

	var queue_summary: Dictionary = {}
	if effect_mgr != null and effect_mgr.status_system != null:
		var raw_queue: Dictionary = effect_mgr.status_system.get_player_curse_queue_snapshot(player_id)
		var order_names: Array[String] = []
		var raw_order: Array = raw_queue.get("order", [])
		for status_id_variant in raw_order:
			order_names.append(format_status_name(int(status_id_variant)))
		queue_summary = {
			"order": order_names,
			"index": int(raw_queue.get("index", 0)),
		}

	var player_state: Dictionary = {
		"ap": player_obj.current_ap,
		"max_ap": player_obj.max_ap,
		"deck_count": player_obj.deck_cards.size(),
		"deck_out_counter": player_obj.turns_since_empty_deck,
		"extra_draw_cost": player_obj.extra_draw_cost,
		"extra_draw_used": player_obj.has_used_extra_draw,
		"emperor_on_board": player_obj.emperor_on_board,
		"emperor_skill_used": bool(emp_skill_map.get(player_id, false)),
		"hand": hand_snapshot,
	}
	if not queue_summary.is_empty() and not (queue_summary.get("order", []) as Array).is_empty():
		player_state["curse_queue"] = queue_summary
	return player_state


func capture_board_state(match_host: Node) -> Array[Dictionary]:
	var board_units: Array[Dictionary] = []
	var game_board_node: Node = match_host.get("game_board")
	if not is_instance_valid(game_board_node):
		var card_mgr_node: Node = match_host.get("card_manager")
		if is_instance_valid(card_mgr_node):
			game_board_node = card_mgr_node.get("game_board_reference")
	var effect_mgr: EffectManager = match_host.get("effect_manager") as EffectManager
	if not is_instance_valid(game_board_node):
		return board_units

	var board_slots_grid: Array = game_board_node.get("board_slots")
	for column_slots in board_slots_grid:
		if not (column_slots is Array):
			continue
		for slot_node in column_slots:
			if not is_instance_valid(slot_node):
				continue
			var slot_name_str: String = ""
			if slot_node.get("data") != null:
				slot_name_str = str(slot_node.get("data").slot_name)

			var occupied_card: Variant = slot_node.get("card_in_slot")
			if is_instance_valid(occupied_card) and occupied_card is BaseCard:
				var unit_card: BaseCard = occupied_card as BaseCard
				if unit_card.current_health > 0:
					board_units.append(serialize_board_unit(unit_card, slot_name_str, effect_mgr, false))

			var snare_card: Variant = slot_node.get("snare_in_slot")
			if is_instance_valid(snare_card) and snare_card is BaseCard:
				board_units.append(serialize_board_unit(snare_card as BaseCard, slot_name_str, effect_mgr, true))

	board_units.sort_custom(func(first_entry: Dictionary, second_entry: Dictionary) -> bool:
		return str(first_entry.get("slot", "")) < str(second_entry.get("slot", ""))
	)
	return board_units


func serialize_board_unit(unit_card: BaseCard, slot_name_str: String, effect_mgr: EffectManager, is_snare_flag: bool) -> Dictionary:
	var unit_entry: Dictionary = {
		"slot": slot_name_str,
		"card": unit_card.get_database_key(),
		"owner": unit_card.get_owner_player_id(),
		"face_down": unit_card.is_face_down,
		"atk": unit_card.current_attack,
		"hp": unit_card.current_health,
		"max_hp": unit_card.max_health,
		"can_move": unit_card.has_move_action_available,
		"can_attack": unit_card.has_attack_action_available,
	}
	if unit_card.is_emperor_card:
		unit_entry["is_emperor"] = true
	if is_snare_flag:
		unit_entry["is_snare"] = true

	if effect_mgr != null and effect_mgr.status_system != null:
		var status_names: Array[String] = []
		var active_ids: Array[int] = effect_mgr.status_system.get_active_status_ids(unit_card)
		for status_id in active_ids:
			status_names.append(format_status_name(status_id))
		if not status_names.is_empty():
			unit_entry["statuses"] = status_names

		var artifact_snapshot: Dictionary = effect_mgr.get_artifact_sync_snapshot(unit_card)
		if bool(artifact_snapshot.get("has_artifact", false)):
			unit_entry["artifact"] = artifact_snapshot

	return unit_entry


static func extract_card_keys(card_list: Array) -> Array[String]:
	var result: Array[String] = []
	for card_entry in card_list:
		if is_instance_valid(card_entry) and card_entry is BaseCard:
			result.append((card_entry as BaseCard).get_database_key())
	return result


static func serialize_deck_summary(deck_data: DeckData) -> Dictionary:
	if deck_data == null:
		return {"deck_name": "", "emperor_id": "", "curse_queue": [], "card_ids": []}
	var queue_names: Array[String] = []
	var sanitized_queue: Array = DeckData.sanitize_curse_queue(deck_data.curse_queue)
	for status_entry in sanitized_queue:
		queue_names.append(format_status_name(int(status_entry)))
	var copied_cards: Array[String] = []
	for card_id in deck_data.card_ids:
		copied_cards.append(str(card_id))
	return {
		"deck_name": deck_data.deck_name,
		"emperor_id": deck_data.emperor_id,
		"curse_queue": queue_names,
		"card_ids": copied_cards,
	}


static func format_status_name(status_id: int) -> String:
	var found_key: Variant = GameConstantsScript.StatusType.find_key(status_id)
	if found_key != null:
		return str(found_key)
	return "STATUS_%d" % status_id


static func format_difficulty_name(difficulty_value: int) -> String:
	match difficulty_value:
		0:
			return "easy"
		1:
			return "normal"
		2:
			return "intermediate"
		_:
			return "expert"


static func split_json_into_chunks(json_text: String) -> PackedStringArray:
	var chunks: PackedStringArray = PackedStringArray()
	if json_text.is_empty():
		return chunks
	var total_length: int = json_text.length()
	var offset: int = 0
	while offset < total_length:
		var slice_length: int = mini(CHUNK_SIZE_CHARS, total_length - offset)
		chunks.append(json_text.substr(offset, slice_length))
		offset += slice_length
	return chunks


static func sanitize_filename_token(raw_text: String, fallback: String = "unknown", max_len: int = 28) -> String:
	var cleaned: String = ""
	var trimmed: String = raw_text.strip_edges()
	for char_index in range(trimmed.length()):
		var ch: String = trimmed.substr(char_index, 1)
		var code: int = ch.unicode_at(0)
		var is_alnum: bool = (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or ch == "_"
			or ch == "-"
		)
		if is_alnum:
			cleaned += ch
		elif ch == " " and not cleaned.ends_with("_"):
			cleaned += "_"
		if cleaned.length() >= max_len:
			break
	cleaned = cleaned.strip_edges().trim_prefix("_").trim_suffix("_")
	return cleaned if not cleaned.is_empty() else fallback


static func build_saved_filename(match_id_value: String, parsed_payload: Dictionary) -> String:
	var started_utc: String = str(parsed_payload.get("started_at_utc", ""))
	var time_token: String = ""
	if started_utc.length() >= 19 and started_utc.substr(10, 1) == "T":
		time_token = started_utc.substr(11, 8).replace(":", "")
	if time_token.length() != 6 or not time_token.is_valid_int():
		time_token = Time.get_time_string_from_system(true).replace(":", "")

	var safe_match_id: String = sanitize_filename_token(match_id_value, "match", 36)
	if str(parsed_payload.get("match_type", "bot")) == "pvp":
		var safe_p1: String = sanitize_filename_token(str(parsed_payload.get("player1_name", "p1")), "p1", 20)
		var safe_p2: String = sanitize_filename_token(str(parsed_payload.get("player2_name", "p2")), "p2", 20)
		return "%s_%s_%s_vs_%s.json" % [time_token, safe_match_id, safe_p1, safe_p2]
	var safe_player: String = sanitize_filename_token(str(parsed_payload.get("player_name", "player")), "player", 20)
	var bot_dict: Dictionary = parsed_payload.get("bot", {}) if parsed_payload.get("bot", null) is Dictionary else {}
	var safe_bot: String = sanitize_filename_token(str(bot_dict.get("preset_id", "bot")), "bot", 24)
	return "%s_%s_%s_vs_%s.json" % [time_token, safe_match_id, safe_player, safe_bot]


static func save_telemetry_json_to_dir(base_dir_abs: String, match_id_value: String, json_text: String) -> String:
	if base_dir_abs.strip_edges().is_empty() or json_text.is_empty():
		return ""
	if json_text.to_utf8_buffer().size() > MAX_PAYLOAD_BYTES:
		return ""
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return ""
	var parsed_dict: Dictionary = parsed as Dictionary

	var started_utc: String = str(parsed_dict.get("started_at_utc", ""))
	var date_folder: String = ""
	if started_utc.length() >= 10:
		var candidate_date: String = started_utc.substr(0, 10)
		if candidate_date.length() == 10 and candidate_date.substr(4, 1) == "-" and candidate_date.substr(7, 1) == "-":
			date_folder = sanitize_filename_token(candidate_date, "", 10)
	if date_folder.is_empty():
		date_folder = Time.get_date_string_from_system(true)

	var target_dir: String = base_dir_abs.path_join(date_folder)
	var mkdir_err: int = DirAccess.make_dir_recursive_absolute(target_dir)
	if mkdir_err != OK and not DirAccess.dir_exists_absolute(target_dir):
		printerr("MatchTelemetryRecorder: Failed to create directory '%s' (err=%d)" % [target_dir, mkdir_err])
		return ""

	var filename: String = build_saved_filename(match_id_value, parsed_dict)
	var full_path: String = target_dir.path_join(filename)
	var output_file: FileAccess = FileAccess.open(full_path, FileAccess.WRITE)
	if output_file == null:
		printerr("MatchTelemetryRecorder: Failed to open '%s' for writing (err=%d)" % [full_path, FileAccess.get_open_error()])
		return ""
	output_file.store_string(JSON.stringify(parsed_dict))
	output_file.close()
	return full_path


static func queue_telemetry_locally(match_id_value: String, json_text: String) -> String:
	if match_id_value.strip_edges().is_empty() or json_text.is_empty():
		return ""
	var queue_dir_abs: String = ProjectSettings.globalize_path(TELEMETRY_QUEUE_DIR)
	DirAccess.make_dir_recursive_absolute(queue_dir_abs)
	var safe_id: String = sanitize_filename_token(match_id_value, "match", 40)
	var file_path: String = TELEMETRY_QUEUE_DIR.path_join("%s.json" % safe_id)
	var out_file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if out_file == null:
		return ""
	out_file.store_string(json_text)
	out_file.close()
	# Also mirror a permanent Drive-ready copy into the device's public Documents/Downloads folder
	# (skipped on Web, dedicated server, and headless/silent test runs).
	mirror_telemetry_to_public_export_dir(match_id_value, json_text)
	return file_path


static func is_public_export_supported() -> bool:
	if OS.has_feature("web") or OS.has_feature("dedicated_server"):
		return false
	if DisplayServer.get_name().to_lower() == "headless":
		return false
	if bool(GameConstantsScript.silent_simulation):
		return false
	return true


static func get_public_export_dir() -> String:
	if not is_public_export_supported():
		return ""
	var docs_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).strip_edges()
	if not docs_dir.is_empty():
		return docs_dir.path_join(PUBLIC_EXPORT_SUBDIR)
	var downloads_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).strip_edges()
	if not downloads_dir.is_empty():
		return downloads_dir.path_join(PUBLIC_EXPORT_SUBDIR)
	return ""


static func mirror_telemetry_to_public_export_dir(match_id_value: String, json_text: String, base_dir_override: String = "") -> String:
	if match_id_value.strip_edges().is_empty() or json_text.is_empty():
		return ""
	var target_base: String = base_dir_override.strip_edges()
	if target_base.is_empty():
		if not is_public_export_supported():
			return ""
		target_base = get_public_export_dir()
	if target_base.is_empty():
		return ""
	var saved_path: String = save_telemetry_json_to_dir(target_base, match_id_value, json_text)
	if not saved_path.is_empty():
		return saved_path
	# Android scoped-storage fallback: if Documents is unwritable, try Downloads/ProjectCA/match_logs
	if base_dir_override.strip_edges().is_empty():
		var downloads_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).strip_edges()
		if not downloads_dir.is_empty():
			var fallback_base: String = downloads_dir.path_join(PUBLIC_EXPORT_SUBDIR)
			if fallback_base != target_base:
				return save_telemetry_json_to_dir(fallback_base, match_id_value, json_text)
	return ""


static func has_queued_telemetry() -> bool:
	var queue_dir_abs: String = ProjectSettings.globalize_path(TELEMETRY_QUEUE_DIR)
	if not DirAccess.dir_exists_absolute(queue_dir_abs):
		return false
	var dir_handle: DirAccess = DirAccess.open(queue_dir_abs)
	if dir_handle == null:
		return false
	dir_handle.list_dir_begin()
	var file_name: String = dir_handle.get_next()
	var found: bool = false
	while not file_name.is_empty():
		if not dir_handle.current_is_dir() and file_name.ends_with(".json"):
			found = true
			break
		file_name = dir_handle.get_next()
	dir_handle.list_dir_end()
	return found


static func export_all_queued_telemetry_to_public_dir(base_dir_override: String = "") -> Dictionary:
	var entries: Array[Dictionary] = load_queued_telemetry_entries()
	var exported_count: int = 0
	var resolved_dir: String = base_dir_override.strip_edges() if not base_dir_override.strip_edges().is_empty() else get_public_export_dir()
	if resolved_dir.is_empty() or entries.is_empty():
		return {"exported": 0, "dir": resolved_dir}
	for entry in entries:
		var q_id: String = str(entry.get("match_id", ""))
		var q_json: String = str(entry.get("json", ""))
		if not q_id.is_empty() and not q_json.is_empty():
			var saved: String = mirror_telemetry_to_public_export_dir(q_id, q_json, base_dir_override)
			if not saved.is_empty():
				exported_count += 1
	return {"exported": exported_count, "dir": resolved_dir}


static func remove_queued_telemetry_local(match_id_value: String) -> void:
	if match_id_value.strip_edges().is_empty():
		return
	var safe_id: String = sanitize_filename_token(match_id_value, "match", 40)
	var abs_path: String = ProjectSettings.globalize_path(TELEMETRY_QUEUE_DIR).path_join("%s.json" % safe_id)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


static func load_queued_telemetry_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var queue_dir_abs: String = ProjectSettings.globalize_path(TELEMETRY_QUEUE_DIR)
	if not DirAccess.dir_exists_absolute(queue_dir_abs):
		return entries
	var dir_handle: DirAccess = DirAccess.open(queue_dir_abs)
	if dir_handle == null:
		return entries
	dir_handle.list_dir_begin()
	var file_name: String = dir_handle.get_next()
	while not file_name.is_empty():
		if not dir_handle.current_is_dir() and file_name.ends_with(".json"):
			var full_path: String = queue_dir_abs.path_join(file_name)
			var read_handle: FileAccess = FileAccess.open(full_path, FileAccess.READ)
			if read_handle != null:
				var raw_json: String = read_handle.get_as_text()
				read_handle.close()
				var fallback_id: String = file_name.trim_suffix(".json")
				var parsed: Variant = JSON.parse_string(raw_json)
				if parsed is Dictionary:
					var parsed_id: String = str((parsed as Dictionary).get("match_id", fallback_id))
					entries.append({"match_id": parsed_id, "json": raw_json})
				else:
					DirAccess.remove_absolute(full_path)
			if entries.size() >= MAX_QUEUED_FLUSH_PER_CONNECT:
				break
		file_name = dir_handle.get_next()
	dir_handle.list_dir_end()
	return entries
