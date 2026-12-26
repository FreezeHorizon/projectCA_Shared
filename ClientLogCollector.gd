class_name ClientLogCollector
extends RefCounted

## Collects client runtime logs (Godot user://logs/godot.log tail + UI event ring buffer)
## for bug diagnosis, queues them locally when offline/in-PvP, and persists them on the Master Server.

const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const SCHEMA_VERSION: int = 2
const CHUNK_SIZE_CHARS: int = 8192
const MAX_PAYLOAD_BYTES: int = 524288
const MAX_CHUNKS: int = 72
const MAX_LOG_TAIL_BYTES: int = 65536
const MAX_UI_EVENTS: int = 120
const MAX_SCREENSHOT_WIDTH: int = 960
const SCREENSHOT_JPEG_QUALITY: float = 0.74
const CLIENT_LOG_QUEUE_DIR: String = "user://client_log_queue"
const MAX_QUEUED_FLUSH_PER_CONNECT: int = 8

static var ui_event_ring: Array[Dictionary] = []
static var last_uploaded_error_signature: String = ""


static func normalize_category(raw_category: String) -> String:
	var trimmed: String = raw_category.strip_edges()
	if trimmed.begins_with("ProjectCA."):
		return trimmed
	match trimmed.to_lower():
		"ui", "menu", "lobby", "browser":
			return "ProjectCA.Client.UI"
		"combat", "board", "placement":
			return "ProjectCA.Client.Combat"
		"network", "net", "rpc", "disconnect":
			return "ProjectCA.Client.Network"
		"match", "game_over":
			return "ProjectCA.Client.Match"
		"test":
			return "ProjectCA.Client.Test"
		_:
			var safe_suffix: String = sanitize_token(trimmed, "General", 24)
			return "ProjectCA.Client.%s" % safe_suffix.capitalize().replace(" ", "")


static func record_structured_event(
	category: String,
	severity: String,
	template: String,
	attributes: Dictionary = {}
) -> void:
	var record: Dictionary = {
		"ts_utc": Time.get_datetime_string_from_system(true, true),
		"severity": severity.strip_edges().to_upper() if not severity.strip_edges().is_empty() else "INFO",
		"category": normalize_category(category),
		"template": template.strip_edges(),
	}
	if not attributes.is_empty():
		record["attributes"] = attributes.duplicate(true)
	ui_event_ring.append(record)
	while ui_event_ring.size() > MAX_UI_EVENTS:
		ui_event_ring.pop_front()


static func record_ui_event(
	category: String,
	message: String,
	attributes: Dictionary = {},
	severity: String = "INFO"
) -> void:
	record_structured_event(category, severity, message, attributes)


static func sanitize_token(raw_text: String, fallback: String = "unknown", max_len: int = 28) -> String:
	var cleaned: String = ""
	var trimmed: String = raw_text.strip_edges()
	for char_index in range(trimmed.length()):
		var ch: String = trimmed.substr(char_index, 1)
		var code: int = ch.unicode_at(0)
		var is_safe: bool = (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or ch == "_"
			or ch == "-"
		)
		if is_safe:
			cleaned += ch
		elif ch == " " and not cleaned.ends_with("_"):
			cleaned += "_"
		if cleaned.length() >= max_len:
			break
	cleaned = cleaned.strip_edges().trim_prefix("_").trim_suffix("_")
	return cleaned if not cleaned.is_empty() else fallback


static func read_godot_log_tail(max_bytes: int = MAX_LOG_TAIL_BYTES) -> String:
	var candidate_paths: Array[String] = ["user://logs/godot.log"]
	var logs_dir_abs: String = ProjectSettings.globalize_path("user://logs")
	if DirAccess.dir_exists_absolute(logs_dir_abs):
		var dir_handle: DirAccess = DirAccess.open(logs_dir_abs)
		if dir_handle != null:
			var newest_path: String = ""
			var newest_mtime: int = -1
			dir_handle.list_dir_begin()
			var entry_name: String = dir_handle.get_next()
			while not entry_name.is_empty():
				if not dir_handle.current_is_dir() and entry_name.ends_with(".log"):
					var abs_candidate: String = logs_dir_abs.path_join(entry_name)
					var mtime: int = FileAccess.get_modified_time(abs_candidate)
					if mtime > newest_mtime:
						newest_mtime = mtime
						newest_path = abs_candidate
				entry_name = dir_handle.get_next()
			dir_handle.list_dir_end()
			if not newest_path.is_empty() and not candidate_paths.has(newest_path):
				candidate_paths.append(newest_path)

	for path_item in candidate_paths:
		if not FileAccess.file_exists(path_item):
			continue
		var file_handle: FileAccess = FileAccess.open(path_item, FileAccess.READ)
		if file_handle == null:
			continue
		var file_length: int = file_handle.get_length()
		if file_length <= 0:
			file_handle.close()
			continue
		if file_length > max_bytes:
			file_handle.seek(file_length - max_bytes)
		var raw_bytes: PackedByteArray = file_handle.get_buffer(mini(file_length, max_bytes))
		file_handle.close()
		return raw_bytes.get_string_from_utf8()
	return ""


static func extract_error_lines(log_text: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if log_text.is_empty():
		return found
	var lines: PackedStringArray = log_text.split("\n")
	for line in lines:
		if line.contains("SCRIPT ERROR:") or line.contains("ERROR:") or line.contains("Cannot place card:"):
			found.append(line.strip_edges())
	return found


static func has_unsent_session_errors() -> bool:
	var log_tail: String = read_godot_log_tail(32768)
	var error_lines: PackedStringArray = extract_error_lines(log_tail)
	if error_lines.is_empty():
		return false
	var sig: String = "%d:%s" % [error_lines.size(), error_lines[error_lines.size() - 1]]
	return sig != last_uploaded_error_signature


static func mark_current_errors_sent(log_tail: String) -> void:
	var error_lines: PackedStringArray = extract_error_lines(log_tail)
	if not error_lines.is_empty():
		last_uploaded_error_signature = "%d:%s" % [error_lines.size(), error_lines[error_lines.size() - 1]]


static func extract_structured_errors(log_text: String) -> Array[Dictionary]:
	var structured: Array[Dictionary] = []
	var error_lines: PackedStringArray = extract_error_lines(log_text)
	for raw_line in error_lines:
		var severity_label: String = "ERROR"
		var error_category: String = "ProjectCA.Client.Runtime"
		if raw_line.contains("SCRIPT ERROR:"):
			error_category = "ProjectCA.Client.GDScript"
		elif raw_line.contains("Cannot place card:"):
			severity_label = "WARN"
			error_category = "ProjectCA.Client.Placement"
		structured.append({
			"severity": severity_label,
			"category": error_category,
			"message": raw_line,
		})
	return structured


static func capture_viewport_screenshot_jpeg(
	viewport_node: Viewport,
	max_width: int = MAX_SCREENSHOT_WIDTH,
	quality: float = SCREENSHOT_JPEG_QUALITY
) -> Dictionary:
	if viewport_node == null:
		return {}
	var vp_tex: ViewportTexture = viewport_node.get_texture()
	if vp_tex == null:
		return {}
	var img: Image = vp_tex.get_image()
	if img == null or img.is_empty():
		return {}
	var orig_w: int = img.get_width()
	var orig_h: int = img.get_height()
	if orig_w <= 0 or orig_h <= 0:
		return {}
	if orig_w > max_width:
		var scale_ratio: float = float(max_width) / float(orig_w)
		var target_h: int = maxi(1, int(round(float(orig_h) * scale_ratio)))
		img.resize(max_width, target_h, Image.INTERPOLATE_BILINEAR)
	var jpg_bytes: PackedByteArray = img.save_jpg_to_buffer(clampf(quality, 0.35, 0.92))
	if jpg_bytes.is_empty():
		return {}
	return {
		"image": img,
		"width": img.get_width(),
		"height": img.get_height(),
		"byte_size": jpg_bytes.size(),
		"jpg_b64": Marshalls.raw_to_base64(jpg_bytes),
	}


static func build_diagnostic_bundle(
	player_name_value: String,
	reason_value: String,
	note_text: String = "",
	scene_path_value: String = "",
	room_code_value: String = "",
	is_bot_match_flag: bool = false,
	screenshot_jpg_b64: String = ""
) -> Dictionary:
	var unix_now: int = int(Time.get_unix_time_from_system())
	var log_id: String = "clog_%d_%04d" % [unix_now, randi() % 10000]
	var log_tail: String = read_godot_log_tail(MAX_LOG_TAIL_BYTES)
	var structured_errors: Array[Dictionary] = extract_structured_errors(log_tail)
	mark_current_errors_sent(log_tail)

	var engine_ver: Dictionary = Engine.get_version_info()
	var version_str: String = "%s.%s.%s" % [
		str(engine_ver.get("major", 4)),
		str(engine_ver.get("minor", 8)),
		str(engine_ver.get("patch", 0)),
	]

	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"resource": {
			"service.name": "ProjectCA.Client",
			"app.version": GameConstantsScript.APP_VERSION,
			"os.type": OS.get_name(),
			"engine.version": version_str,
		},
		"log_id": log_id,
		"captured_at_utc": Time.get_datetime_string_from_system(true, true),
		"player_name": player_name_value if not player_name_value.is_empty() else "Player",
		"reason": reason_value if not reason_value.is_empty() else "manual_report",
		"note": note_text.strip_edges(),
		"context": {
			"scene_path": scene_path_value,
			"room_code": room_code_value,
			"is_bot_match": is_bot_match_flag,
		},
		"error_count": structured_errors.size(),
		"errors": structured_errors,
		"records": ui_event_ring.duplicate(true),
		"godot_log_tail": log_tail,
	}
	if not screenshot_jpg_b64.is_empty():
		payload["screenshot_jpg_b64"] = screenshot_jpg_b64
	return {"log_id": log_id, "json": JSON.stringify(payload)}


static func split_into_chunks(payload_text: String) -> PackedStringArray:
	var chunks: PackedStringArray = PackedStringArray()
	if payload_text.is_empty():
		return chunks
	var total_length: int = payload_text.length()
	var offset: int = 0
	while offset < total_length:
		var slice_length: int = mini(CHUNK_SIZE_CHARS, total_length - offset)
		chunks.append(payload_text.substr(offset, slice_length))
		offset += slice_length
	return chunks


static func save_client_log_to_dir(base_dir_abs: String, log_id_value: String, json_text: String) -> String:
	if base_dir_abs.strip_edges().is_empty() or json_text.is_empty():
		return ""
	if json_text.to_utf8_buffer().size() > MAX_PAYLOAD_BYTES:
		return ""
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		return ""
	var parsed_dict: Dictionary = parsed as Dictionary

	var captured_utc: String = str(parsed_dict.get("captured_at_utc", ""))
	var date_folder: String = ""
	var time_token: String = ""
	if captured_utc.length() >= 19 and captured_utc.substr(10, 1) == "T":
		date_folder = sanitize_token(captured_utc.substr(0, 10), "", 10)
		time_token = captured_utc.substr(11, 8).replace(":", "")
	if date_folder.is_empty():
		date_folder = Time.get_date_string_from_system(true)
	if time_token.length() != 6 or not time_token.is_valid_int():
		time_token = Time.get_time_string_from_system(true).replace(":", "")

	var target_dir: String = base_dir_abs.path_join(date_folder)
	var mkdir_err: int = DirAccess.make_dir_recursive_absolute(target_dir)
	if mkdir_err != OK and not DirAccess.dir_exists_absolute(target_dir):
		return ""

	var safe_id: String = sanitize_token(log_id_value, "clog", 36)
	var safe_player: String = sanitize_token(str(parsed_dict.get("player_name", "player")), "player", 20)
	var safe_reason: String = sanitize_token(str(parsed_dict.get("reason", "report")), "report", 24)
	var base_stem: String = "%s_%s_%s_%s" % [time_token, safe_id, safe_player, safe_reason]
	var filename: String = "%s.json" % base_stem
	var full_path: String = target_dir.path_join(filename)

	# Decode optional JPEG screenshot into a sibling .jpg file and keep the JSON compact
	var screenshot_b64: String = str(parsed_dict.get("screenshot_jpg_b64", ""))
	if not screenshot_b64.is_empty():
		var decoded_bytes: PackedByteArray = Marshalls.base64_to_raw(screenshot_b64)
		if not decoded_bytes.is_empty():
			var screenshot_name: String = "%s.jpg" % base_stem
			var screenshot_path: String = target_dir.path_join(screenshot_name)
			var img_file: FileAccess = FileAccess.open(screenshot_path, FileAccess.WRITE)
			if img_file != null:
				img_file.store_buffer(decoded_bytes)
				img_file.close()
				parsed_dict["screenshot_file"] = screenshot_name
		parsed_dict.erase("screenshot_jpg_b64")

	var output_file: FileAccess = FileAccess.open(full_path, FileAccess.WRITE)
	if output_file == null:
		return ""
	output_file.store_string(JSON.stringify(parsed_dict))
	output_file.close()
	return full_path


static func queue_client_log_locally(log_id_value: String, json_text: String) -> String:
	if log_id_value.strip_edges().is_empty() or json_text.is_empty():
		return ""
	var queue_dir_abs: String = ProjectSettings.globalize_path(CLIENT_LOG_QUEUE_DIR)
	DirAccess.make_dir_recursive_absolute(queue_dir_abs)
	var safe_id: String = sanitize_token(log_id_value, "clog", 40)
	var file_path: String = CLIENT_LOG_QUEUE_DIR.path_join("%s.json" % safe_id)
	var out_file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if out_file == null:
		return ""
	out_file.store_string(json_text)
	out_file.close()
	return file_path


static func remove_queued_client_log_local(log_id_value: String) -> void:
	if log_id_value.strip_edges().is_empty():
		return
	var safe_id: String = sanitize_token(log_id_value, "clog", 40)
	var abs_path: String = ProjectSettings.globalize_path(CLIENT_LOG_QUEUE_DIR).path_join("%s.json" % safe_id)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


static func load_queued_client_log_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var queue_dir_abs: String = ProjectSettings.globalize_path(CLIENT_LOG_QUEUE_DIR)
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
					var parsed_id: String = str((parsed as Dictionary).get("log_id", fallback_id))
					entries.append({"log_id": parsed_id, "json": raw_json})
				else:
					DirAccess.remove_absolute(full_path)
			if entries.size() >= MAX_QUEUED_FLUSH_PER_CONNECT:
				break
		file_name = dir_handle.get_next()
	dir_handle.list_dir_end()
	return entries
