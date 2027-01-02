# File: ConnectionManager.gd (Autoload Singleton)
extends Node

# --- Signals ---
signal connection_succeeded(is_server: bool)
signal connection_failed(reason: String)
signal server_closed
signal peer_connected_to_server(peer_id: int, player_name: String) # Server emits this
signal peer_disconnected_from_server(peer_id: int) # Server emits this
signal player_list_updated(players: Dictionary) # {peer_id: {"name": "name", "is_ready": false}}
signal player_readiness_updated(peer_id: int, is_ready: bool)
signal all_players_ready_status_changed(all_ready: bool) # Emitted by server when all/not all are ready
signal game_starting_countdown(time_left: int)
signal load_game_scene 
signal all_clients_loaded_game_scene
signal player_identity_assigned(player_num: int)
signal room_list_received(rooms: Array)
signal room_join_approved(room_info: Dictionary)
signal room_action_failed(reason: String)
signal unexpected_server_disconnect(reason: String)
signal bot_room_config_received(is_bot_room: bool, difficulty: int)
signal spectator_joined(peer_id: int, spectator_info: Dictionary)
signal spectator_left(peer_id: int)
signal spectator_view_mode_changed(peer_id: int, view_mode: int)

const PROFILE_CONFIG_PATH: String = "user://player_profile.cfg"
const VIRTUAL_BOT_P1_PEER_ID: int = -1
const VIRTUAL_BOT_PEER_ID: int = -2
const ENV_ALLOW_ONMYODO_BOTS: String = "PROJECTCA_ALLOW_ONMYODO_BOTS"


static func is_onmyodo_content_allowed() -> bool:
	var raw_value: String = OS.get_environment(ENV_ALLOW_ONMYODO_BOTS).strip_edges().to_lower()
	if raw_value.is_empty():
		return true
	return raw_value in ["1", "true", "yes", "on"]

var next_available_p_num = 1
var players_loaded_count: int = 0
var is_dedicated_server: bool = false
var is_master_lobby_server: bool = false
var is_room_worker_server: bool = false
var is_bot_room_worker: bool = false
var is_bot_vs_bot_worker: bool = false
var game_has_started: bool = false
var suppress_next_disconnect_notice: bool = false

# Offline local vs-Bot match configuration (keeps ENet multiplayer untouched when false)
var is_local_bot_match: bool = false
var is_offline_tutorial_match: bool = false
var is_server_bot_lobby: bool = false
var server_bot_lobby_code: String = ""
var local_bot_selected_preset_id: String = "random"
var local_bot_resolved_preset_id: String = "lp_starter"
var local_bot_difficulty: int = 0 # BotAI.Difficulty.EASY (default for new players)
var local_bot_display_name: String = "Bot"

# Master / Room browser state (WebSocketMultiplayerPeer: ws:// locally, wss:// online for Windows + Browser cross-play)
const DEFAULT_MASTER_SERVER_IP: String = "127.0.0.1"
const DEFAULT_MASTER_SERVER_PORT: int = 7777
const DEFAULT_MASTER_WS_URL: String = "wss://master.projectca.dpdns.org" # Permanent Cloudflare Named Tunnel Master wss:// URL
const LOCAL_MASTER_SERVER_IP: String = "127.0.0.1"
const LOCAL_MASTER_SERVER_PORT: int = 7777
var use_local_server: bool = false
var master_server_ip: String = DEFAULT_MASTER_SERVER_IP
var master_server_port: int = DEFAULT_MASTER_SERVER_PORT
var master_server_ws_url: String = DEFAULT_MASTER_WS_URL
var is_connecting_to_master: bool = false
var is_silent_telemetry_sync: bool = false
var silent_sync_pending_ids: Dictionary = {}
var current_room_code: String = ""
var current_room_name: String = ""
var current_room_port: int = DEFAULT_PORT
var last_connected_ws_url: String = ""
var master_room_request_handler: Callable = Callable()

const KEEPALIVE_INTERVAL_SEC: float = 25.0
var keepalive_accum_sec: float = 0.0
var last_keepalive_sent_msec: int = 0
var last_keepalive_pong_msec: int = 0
var last_rtt_msec: int = -1

# --- Properties ---
var player_name: String = "Player" # Default name
var has_custom_name: bool = false
var tutorial_completed: bool = false
var deck_editor_tutorial_seen: bool = false
var selected_emperor_id: String = "Emperor of Lost Paradise"
const DEFAULT_PORT: int = 7777 
var current_port: int = DEFAULT_PORT
var max_players: int = 2
var my_player_number: int = -1
var _current_game_countdown_value: int = 0
enum ConnectionStatus {
	DISCONNECTED,
	CONNECTING,
	HOSTING_SERVER,
	CONNECTED_AS_CLIENT,
	CONNECTION_FAILED
}
var connection_status: ConnectionStatus = ConnectionStatus.DISCONNECTED

# Stores info about connected players {peer_id: {"name": "PlayerName", "is_ready": false, "emperor_id": ..., "deck_valid": true}}
# For the server, peer_id 1 is itself.
var players: Dictionary = {}
# Spectators are tracked separately from players so they never affect ready checks,
# load barriers, human seat counts, or disconnect/forfeit logic.
# {peer_id: {"name": String, "view_mode": int, "delay_turns": int, "joined_at_round": int, "last_sent_event_id": int}}
var spectators: Dictionary = {}
# Server-only private storage {peer_id: deck_payload_dict}. NEVER broadcast card_ids to opponent!
var server_player_decks: Dictionary = {}
# Client-side active deck snapshot sent when joining or changing decks in a room.
var active_deck_payload: Dictionary = {}

const DECK_DATA_SCRIPT_PATH: String = "res://Shared/Deck/DeckData.gd"
const DECK_VALIDATOR_SCRIPT_PATH: String = "res://Shared/Deck/DeckValidator.gd"
const MatchTelemetryRecorderScript := preload("res://Shared/Bot/MatchTelemetryRecorder.gd")
const ClientLogCollectorScript := preload("res://Shared/ClientLogCollector.gd")

var game_multiplayer_api: MultiplayerAPI

func _ready():
	# We'll use a custom MultiplayerAPI instance to avoid conflicts if the default
	# scene tree multiplayer is used elsewhere or for easier management.

	multiplayer.peer_connected.connect(_on_mp_api_peer_connected)
	multiplayer.peer_disconnected.connect(_on_mp_api_peer_disconnected)
	multiplayer.server_disconnected.connect(_on_mp_api_server_disconnected)
	multiplayer.connected_to_server.connect(_on_mp_api_connected_to_server)
	multiplayer.connection_failed.connect(_on_mp_api_connection_failed)
	
	if multiplayer.multiplayer_peer != null:
		print("ConnectionManager: Clearing existing tree multiplayer_peer in _ready().")
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	load_player_profile()
	print("ConnectionManager initialized.")


func _process(delta: float) -> void:
	if is_local_bot_match or is_offline_tutorial_match or multiplayer.multiplayer_peer == null or multiplayer.is_server():
		keepalive_accum_sec = 0.0
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		keepalive_accum_sec = 0.0
		return
	keepalive_accum_sec += delta
	if keepalive_accum_sec >= KEEPALIVE_INTERVAL_SEC:
		keepalive_accum_sec = 0.0
		last_keepalive_sent_msec = Time.get_ticks_msec()
		rpc_id(1, "server_keepalive_ping", last_keepalive_sent_msec)


func load_player_profile() -> void:
	var config := ConfigFile.new()
	if config.load(PROFILE_CONFIG_PATH) != OK:
		return
	var saved_name := str(config.get_value("profile", "player_name", "")).strip_edges()
	if not saved_name.is_empty():
		player_name = saved_name
	var inferred_custom_name: bool = not saved_name.is_empty() and saved_name != "Player"
	has_custom_name = bool(config.get_value("onboarding", "has_custom_name", inferred_custom_name))
	tutorial_completed = bool(config.get_value("onboarding", "tutorial_completed", false))
	deck_editor_tutorial_seen = bool(config.get_value("onboarding", "deck_editor_tutorial_seen", false))
	var saved_emperor := str(config.get_value("profile", "selected_emperor_id", "")).strip_edges()
	if not saved_emperor.is_empty():
		selected_emperor_id = saved_emperor
	var saved_local: bool = bool(config.get_value("network", "use_local_server", false))
	if OS.get_cmdline_user_args().has("--local") or OS.get_cmdline_args().has("--local"):
		saved_local = true
	set_use_local_server(saved_local, false)


func set_use_local_server(enabled: bool, should_save: bool = true) -> void:
	use_local_server = enabled
	if use_local_server:
		master_server_ip = LOCAL_MASTER_SERVER_IP
		master_server_port = LOCAL_MASTER_SERVER_PORT
	else:
		master_server_ip = DEFAULT_MASTER_SERVER_IP
		master_server_port = DEFAULT_MASTER_SERVER_PORT
	if should_save:
		save_player_profile()


func save_player_profile() -> void:
	var config := ConfigFile.new()
	config.load(PROFILE_CONFIG_PATH)
	config.set_value("profile", "player_name", player_name)
	config.set_value("profile", "selected_emperor_id", selected_emperor_id)
	config.set_value("onboarding", "has_custom_name", has_custom_name)
	config.set_value("onboarding", "tutorial_completed", tutorial_completed)
	config.set_value("onboarding", "deck_editor_tutorial_seen", deck_editor_tutorial_seen)
	config.set_value("network", "server_ip", master_server_ip)
	config.set_value("network", "server_port", master_server_port)
	config.set_value("network", "use_local_server", use_local_server)
	config.save(PROFILE_CONFIG_PATH)


func mark_tutorial_completed(should_save: bool = true) -> void:
	tutorial_completed = true
	if should_save:
		save_player_profile()


func mark_deck_editor_tutorial_seen(should_save: bool = true) -> void:
	deck_editor_tutorial_seen = true
	if should_save:
		save_player_profile()


func set_selected_emperor(emperor_id: String) -> void:
	if not emperor_id.strip_edges().is_empty():
		selected_emperor_id = emperor_id.strip_edges()
		save_player_profile()

# --- Player Info ---
func set_player_name(p_name: String):
	if not p_name.strip_edges().is_empty():
		player_name = p_name.strip_edges()
		has_custom_name = true
		print("ConnectionManager: Player name set to: ", player_name)
	else:
		player_name = "Player" + str(randi_range(100,999))
		print("ConnectionManager: Empty name given, set to default: ", player_name)
	save_player_profile()


func set_master_server_address(ip_address: String, port: int = DEFAULT_PORT) -> void:
	var clean_ip := ip_address.strip_edges()
	if not clean_ip.is_empty():
		master_server_ip = clean_ip
	if port > 0 and port <= 65535:
		master_server_port = port
	save_player_profile()


func get_player_name() -> String:
	return player_name

func get_peer_id_for_player(player_num: int) -> int:
	# Iterate all known players in the dictionary
	for peer_id in players:
		# Read the 'player_num' that we permanently assigned on connection
		if players[peer_id].has("player_num") and players[peer_id].player_num == player_num:
			return peer_id # Found the correct peer for the requested player number
			
	# Fallback for a Listen Server (where the Host is always Player 1, ID 1)
	if not is_dedicated_server and player_num == 1:
		return 1
		
	return -1 # Player not found

func get_player_num_for_peer_id(peer_id: int) -> int:
	# 1. Check if the server's dictionary of players contains this peer.
	if players.has(peer_id):
		# 2. If it does, check if we have stored a 'player_num' for them.
		if players[peer_id].has("player_num"):
			# 3. Return that stored number. This is deterministic and reliable.
			return players[peer_id].player_num
			
	# 4. Handle a specific edge case for a Listen Server (not a dedicated server).
	# If the host (peer_id=1) is checking their own number, they are always Player 1.
	if not is_dedicated_server and peer_id == 1:
		return 1
		
	# 5. If the peer was not found, return an invalid number.
	return -1


func get_deck_payload_for_player(player_num: int) -> Dictionary:
	var peer_id := get_peer_id_for_player(player_num)
	if peer_id != -1 and server_player_decks.has(peer_id):
		return (server_player_decks[peer_id] as Dictionary).duplicate(true)
	return {}


static func build_websocket_url(host_or_url: String, port: int = DEFAULT_PORT) -> String:
	var trimmed := host_or_url.strip_edges()
	if trimmed.begins_with("ws://") or trimmed.begins_with("wss://"):
		return trimmed
	if trimmed.is_empty():
		trimmed = LOCAL_MASTER_SERVER_IP
	var is_local_host: bool = (
		trimmed == "127.0.0.1"
		or trimmed == "localhost"
		or trimmed.begins_with("192.168.")
		or trimmed.begins_with("10.")
	)
	if is_local_host:
		return "ws://%s:%d" % [trimmed, port]
	if port == 443 or port <= 0:
		return "wss://%s" % trimmed
	return "wss://%s:%d" % [trimmed, port]


# --- Hosting Master Lobby Browser Server ---
func host_master_lobby_server(port: int = DEFAULT_PORT, _max_lobby_clients: int = 64) -> bool:
	print("ConnectionManager: Starting WebSocket Master Lobby Server on port ", port)
	is_dedicated_server = true
	is_master_lobby_server = true
	is_room_worker_server = false
	current_port = port
	players.clear()
	if is_instance_valid(multiplayer.multiplayer_peer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null

	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_server(current_port)
	if error != OK:
		printerr("ConnectionManager: Failed to start WebSocket Master Lobby Server! Error: ", error)
		connection_status = ConnectionStatus.CONNECTION_FAILED
		emit_signal("connection_failed", "Master server creation failed.")
		return false

	multiplayer.multiplayer_peer = peer
	connection_status = ConnectionStatus.HOSTING_SERVER
	emit_signal("connection_succeeded", true)
	return true


# --- Connecting to Master Lobby Browser Server ---
func join_master_server(ip_address: String = "", port: int = -1, silent_sync: bool = false) -> bool:
	if not silent_sync and is_silent_telemetry_sync:
		# Promote an in-progress silent Wi-Fi sync seamlessly to an interactive Master Server session.
		is_silent_telemetry_sync = false
		silent_sync_pending_ids.clear()
		if is_connected_to_master_server():
			rpc_id(1, "server_request_room_list")
			emit_signal("connection_succeeded", false)
			return true
	is_silent_telemetry_sync = silent_sync
	if not ip_address.strip_edges().is_empty():
		master_server_ip = ip_address.strip_edges()
	if port > 0:
		master_server_port = port
	if not silent_sync:
		save_player_profile()
	is_connecting_to_master = true
	current_room_code = ""
	current_room_name = ""
	suppress_next_disconnect_notice = true
	var target_endpoint: String = master_server_ip
	if not use_local_server and not master_server_ws_url.strip_edges().is_empty():
		target_endpoint = master_server_ws_url.strip_edges()
	var ok := join_game(target_endpoint, master_server_port)
	suppress_next_disconnect_notice = false
	if not ok and silent_sync:
		is_silent_telemetry_sync = false
		is_connecting_to_master = false
	return ok


func start_silent_telemetry_sync() -> bool:
	if is_dedicated_server or OS.has_feature("dedicated_server") or OS.has_feature("web"):
		return false
	if DisplayServer.get_name().to_lower() == "headless":
		return false
	if is_local_bot_match or is_offline_tutorial_match or is_silent_telemetry_sync:
		return false
	if is_instance_valid(multiplayer.multiplayer_peer) and multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		return false
	var has_bot_q: bool = MatchTelemetryRecorderScript.has_queued_telemetry()
	var has_log_q: bool = not ClientLogCollectorScript.load_queued_client_log_entries().is_empty()
	if not has_bot_q and not has_log_q:
		return false
	silent_sync_pending_ids.clear()
	print("ConnectionManager: Starting background Wi-Fi telemetry sync to Master Server...")
	return join_master_server("", -1, true)


func finish_silent_telemetry_sync() -> void:
	if not is_silent_telemetry_sync:
		return
	is_silent_telemetry_sync = false
	silent_sync_pending_ids.clear()
	is_connecting_to_master = false
	suppress_next_disconnect_notice = true
	if is_instance_valid(multiplayer.multiplayer_peer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	connection_status = ConnectionStatus.DISCONNECTED
	print("ConnectionManager: Background Wi-Fi telemetry sync finished.")


func join_room_server(room_info: Dictionary) -> bool:
	var explicit_ws_url := str(room_info.get("ws_url", "")).strip_edges()
	var target_host := explicit_ws_url if not explicit_ws_url.is_empty() else str(room_info.get("host", master_server_ip)).strip_edges()
	if target_host.is_empty():
		target_host = master_server_ip
	var target_port := int(room_info.get("port", DEFAULT_PORT))
	current_room_code = str(room_info.get("room_code", ""))
	current_room_name = str(room_info.get("room_name", "Match Room"))
	current_room_port = target_port
	is_connecting_to_master = false
	suppress_next_disconnect_notice = true
	var ok := join_game(target_host, target_port)
	suppress_next_disconnect_notice = false
	return ok


# --- Hosting ---
func host_game(port: int = DEFAULT_PORT) -> bool:
	print("ConnectionManager: Attempting to host WebSocket room on port ", port)
	current_port = port
	players.clear()
	next_available_p_num = 1
	# Ensure any previous peer is closed and cleared
	if is_instance_valid(multiplayer.multiplayer_peer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null # This sets it for the 'multiplayer' object this script uses

	players.clear()

	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_server(current_port)
	if error != OK:
		printerr("ConnectionManager: Failed to create WebSocket server! Error code: ", error)
		connection_status = ConnectionStatus.CONNECTION_FAILED
		emit_signal("connection_failed", "Server creation failed.")
		return false

	# Assign the new peer to the scene tree's default multiplayer API.
	# This makes it active for RPCs on nodes in the tree and for MultiplayerSynchronizers/Spawners.
	multiplayer.multiplayer_peer = peer
	# The 'multiplayer' variable in this script will now also reflect this peer.
	
	connection_status = ConnectionStatus.HOSTING_SERVER
	print("ConnectionManager: WebSocket Server started. Local Peer ID: ", multiplayer.get_unique_id()) # Should be 1
	
	var host_id = multiplayer.get_unique_id() 
	
	if not is_dedicated_server:
		players[host_id] = {"name": player_name, "is_ready": false}
	
	emit_signal("connection_succeeded", true) 
	emit_signal("player_list_updated", players)
	print_stack()
	return true

# --- Joining ---
func join_game(ip_address: String, port: int = DEFAULT_PORT) -> bool:
	var ws_url := build_websocket_url(ip_address, port)
	last_connected_ws_url = ws_url
	keepalive_accum_sec = 0.0
	last_keepalive_sent_msec = 0
	last_keepalive_pong_msec = 0
	last_rtt_msec = -1
	print("ConnectionManager: Attempting to join WebSocket server at ", ws_url)
	ClientLogCollectorScript.record_structured_event("network", "INFO", "Connecting to WebSocket server", {
		"ws_url": ws_url,
		"room_code": current_room_code,
		"is_master": is_connecting_to_master,
	})

	if is_instance_valid(multiplayer.multiplayer_peer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null

	players.clear()
	connection_status = ConnectionStatus.CONNECTING

	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_client(ws_url)
	if error != OK:
		printerr("ConnectionManager: Failed to create WebSocket client! Error code: ", error)
		connection_status = ConnectionStatus.CONNECTION_FAILED
		emit_signal("connection_failed", "Client creation failed.")
		return false
	
	multiplayer.multiplayer_peer = peer
	# Again, 'multiplayer' in this script will reflect this.
	
	# Success/failure handled by connected_to_server / connection_failed signals
	return true

# --- Disconnecting ---
func disconnect_from_game(intentional: bool = true):
	print("ConnectionManager: Disconnecting... (intentional=", intentional, ")")
	if intentional:
		suppress_next_disconnect_notice = true
	if is_local_bot_match:
		clear_local_bot_match()
	if is_instance_valid(multiplayer.multiplayer_peer): 
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	
	players.clear()
	spectators.clear()
	my_player_number = -1
	is_server_bot_lobby = false
	is_bot_room_worker = false
	is_bot_vs_bot_worker = false
	server_bot_lobby_code = ""
	connection_status = ConnectionStatus.DISCONNECTED
	emit_signal("server_closed") 
	emit_signal("player_list_updated", players) 
	emit_signal("all_players_ready_status_changed", false)
	if intentional:
		suppress_next_disconnect_notice = false


func enter_server_bot_lobby(room_info: Dictionary) -> void:
	is_server_bot_lobby = true
	server_bot_lobby_code = str(room_info.get("room_code", "")).strip_edges().to_upper()
	current_room_code = server_bot_lobby_code
	current_room_name = str(room_info.get("room_name", "BOT Lobby"))
	local_bot_selected_preset_id = "random"
	local_bot_difficulty = 0


func configure_bot_room_worker(default_difficulty: int = 0) -> void:
	is_bot_room_worker = true
	is_bot_vs_bot_worker = false
	is_server_bot_lobby = true
	local_bot_difficulty = clampi(default_difficulty, 0, 3)
	local_bot_selected_preset_id = "random"
	next_available_p_num = 1
	players[VIRTUAL_BOT_PEER_ID] = {
		"name": "Mystery Bot",
		"is_ready": true,
		"player_num": 2,
		"emperor_id": "Emperor of Lost Paradise",
		"is_bot": true,
		"deck_valid": true,
	}


func configure_bot_vs_bot_worker(default_difficulty: int = 3) -> void:
	is_bot_room_worker = false
	is_bot_vs_bot_worker = true
	is_server_bot_lobby = true
	local_bot_difficulty = clampi(default_difficulty, 0, 3)
	local_bot_selected_preset_id = "random"
	next_available_p_num = 3
	players[VIRTUAL_BOT_P1_PEER_ID] = {
		"name": "Arena Bot P1",
		"is_ready": true,
		"player_num": 1,
		"emperor_id": "Emperor of Lost Paradise",
		"is_bot": true,
		"deck_valid": true,
	}
	players[VIRTUAL_BOT_PEER_ID] = {
		"name": "Arena Bot P2",
		"is_ready": true,
		"player_num": 2,
		"emperor_id": "Emperor of Lost Paradise",
		"is_bot": true,
		"deck_valid": true,
	}


func get_human_player_count() -> int:
	var human_count: int = 0
	for peer_id in players.keys():
		if int(peer_id) > 0:
			human_count += 1
	return human_count


func get_spectator_count() -> int:
	return spectators.size()


func is_peer_spectator(peer_id: int) -> bool:
	return spectators.has(peer_id)


func get_default_spectator_delay_turns() -> int:
	if is_bot_vs_bot_worker or is_bot_room_worker:
		return 0 # Real-Time for bot showcase / PvE
	return 3 # Delayed (3 turns) default for public PvP


func register_spectator(
	peer_id: int,
	display_name: String = "",
	view_mode: int = 3,
	delay_turns: int = -1
) -> Dictionary:
	var resolved_name: String = display_name.strip_edges()
	if resolved_name.is_empty():
		resolved_name = "Spectator_%d" % peer_id
	var resolved_delay: int = delay_turns if delay_turns >= 0 else get_default_spectator_delay_turns()
	var spectator_info: Dictionary = {
		"name": resolved_name,
		"view_mode": view_mode,
		"delay_turns": resolved_delay,
		"joined_at_round": 0,
		"last_sent_event_id": 0,
	}
	spectators[peer_id] = spectator_info
	emit_signal("spectator_joined", peer_id, spectator_info)
	return spectator_info


func unregister_spectator(peer_id: int) -> void:
	if not spectators.has(peer_id):
		return
	spectators.erase(peer_id)
	emit_signal("spectator_left", peer_id)


func set_spectator_view_mode(peer_id: int, view_mode: int) -> bool:
	if not spectators.has(peer_id):
		return false
	var spectator_info: Dictionary = spectators[peer_id] as Dictionary
	spectator_info["view_mode"] = view_mode
	spectators[peer_id] = spectator_info
	emit_signal("spectator_view_mode_changed", peer_id, view_mode)
	return true


func set_virtual_bot_match_identity(public_display_name: String, emperor_id: String) -> void:
	set_virtual_bot_match_identity_for_player(2, public_display_name, emperor_id)


func set_virtual_bot_match_identity_for_player(player_num: int, public_display_name: String, emperor_id: String) -> void:
	var virtual_peer_id: int = VIRTUAL_BOT_P1_PEER_ID if player_num == 1 else VIRTUAL_BOT_PEER_ID
	if not players.has(virtual_peer_id):
		return
	players[virtual_peer_id]["name"] = public_display_name
	players[virtual_peer_id]["emperor_id"] = emperor_id
	if multiplayer.is_server() and multiplayer.multiplayer_peer != null:
		rpc("client_receive_initial_lobby_state", players)


func notify_master_bot_lobby_status(status_str: String) -> void:
	if not is_server_bot_lobby or server_bot_lobby_code.is_empty():
		return
	if multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		rpc_id(1, "server_update_bot_lobby_status", server_bot_lobby_code, status_str)


func leave_server_bot_lobby() -> void:
	var code_to_leave := server_bot_lobby_code
	is_server_bot_lobby = false
	server_bot_lobby_code = ""
	if is_connecting_to_master and not code_to_leave.is_empty() and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		rpc_id(1, "server_leave_bot_lobby", code_to_leave)


func is_connected_to_master_server() -> bool:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return false
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return is_connecting_to_master or is_server_bot_lobby


func submit_bot_match_telemetry(match_id: String, json_text: String) -> bool:
	var clean_match_id: String = match_id.strip_edges()
	if clean_match_id.is_empty() or json_text.is_empty():
		return false
	MatchTelemetryRecorderScript.queue_telemetry_locally(clean_match_id, json_text)
	if not is_connected_to_master_server():
		print("ConnectionManager: Queued bot match telemetry [%s] locally for next Master Server sync." % clean_match_id)
		return false
	return send_bot_telemetry_chunks_to_master(clean_match_id, json_text)


func send_bot_telemetry_chunks_to_master(match_id: String, json_text: String) -> bool:
	if not is_connected_to_master_server():
		return false
	var chunks: PackedStringArray = MatchTelemetryRecorderScript.split_json_into_chunks(json_text)
	var total_chunks: int = chunks.size()
	if total_chunks <= 0 or total_chunks > MatchTelemetryRecorderScript.MAX_CHUNKS:
		push_warning("ConnectionManager: Skipping telemetry [%s] (chunk count=%d out of bounds)." % [match_id, total_chunks])
		return false
	for chunk_index in range(total_chunks):
		rpc_id(1, "server_submit_bot_telemetry_chunk", match_id, chunk_index, total_chunks, chunks[chunk_index])
	print("ConnectionManager: Uploaded bot match telemetry [%s] (%d chunks, %d chars)." % [match_id, total_chunks, json_text.length()])
	return true


func flush_queued_bot_telemetry() -> void:
	if not is_connected_to_master_server():
		return
	var queued_entries: Array[Dictionary] = MatchTelemetryRecorderScript.load_queued_telemetry_entries()
	if queued_entries.is_empty():
		return
	print("ConnectionManager: Flushing %d queued bot telemetry file(s) to Master Server." % queued_entries.size())
	for entry in queued_entries:
		var queued_id: String = str(entry.get("match_id", ""))
		var queued_json: String = str(entry.get("json", ""))
		if not queued_id.is_empty() and not queued_json.is_empty():
			send_bot_telemetry_chunks_to_master(queued_id, queued_json)


func submit_client_diagnostic_log(reason: String, note_text: String = "", screenshot_jpg_b64: String = "") -> bool:
	var scene_path: String = ""
	if get_tree() != null and get_tree().current_scene != null:
		scene_path = str(get_tree().current_scene.scene_file_path)
	var room_code_str: String = server_bot_lobby_code if not server_bot_lobby_code.is_empty() else current_room_code
	var bundle: Dictionary = ClientLogCollectorScript.build_diagnostic_bundle(
		player_name,
		reason,
		note_text,
		scene_path,
		room_code_str,
		is_local_bot_match,
		screenshot_jpg_b64
	)
	var log_id: String = str(bundle.get("log_id", ""))
	var payload_json: String = str(bundle.get("json", ""))
	if log_id.is_empty() or payload_json.is_empty():
		return false
	ClientLogCollectorScript.queue_client_log_locally(log_id, payload_json)
	if not is_connected_to_master_server():
		print("ConnectionManager: Queued client log [%s] locally for next Master Server sync." % log_id)
		return false
	return send_client_log_chunks_to_master(log_id, payload_json)


func send_client_log_chunks_to_master(log_id: String, json_text: String) -> bool:
	if not is_connected_to_master_server():
		return false
	var chunks: PackedStringArray = ClientLogCollectorScript.split_into_chunks(json_text)
	var total_chunks: int = chunks.size()
	if total_chunks <= 0 or total_chunks > ClientLogCollectorScript.MAX_CHUNKS:
		push_warning("ConnectionManager: Skipping client log [%s] (chunk count=%d out of bounds)." % [log_id, total_chunks])
		return false
	for chunk_index in range(total_chunks):
		rpc_id(1, "server_submit_client_log_chunk", log_id, chunk_index, total_chunks, chunks[chunk_index])
	print("ConnectionManager: Uploaded client diagnostic log [%s] (%d chunks)." % [log_id, total_chunks])
	return true


func flush_queued_client_logs() -> void:
	if not is_connected_to_master_server():
		return
	var queued_entries: Array[Dictionary] = ClientLogCollectorScript.load_queued_client_log_entries()
	if queued_entries.is_empty():
		return
	print("ConnectionManager: Flushing %d queued client log(s) to Master Server." % queued_entries.size())
	for entry in queued_entries:
		var queued_id: String = str(entry.get("log_id", ""))
		var queued_json: String = str(entry.get("json", ""))
		if not queued_id.is_empty() and not queued_json.is_empty():
			send_client_log_chunks_to_master(queued_id, queued_json)


func prepare_local_bot_match(p1_deck_dict: Dictionary, preset_id: String = "random", difficulty: int = 0, keep_master_connection: bool = false) -> void:
	if keep_master_connection:
		clear_local_bot_match()
	else:
		disconnect_from_game(true)
	var clean_difficulty: int = clampi(difficulty, 0, 3)
	var bot_presets_script = load("res://Shared/Bot/BotPresetDecks.gd")
	var chosen_preset: Dictionary = bot_presets_script.get_preset_for_difficulty(preset_id, clean_difficulty)

	is_local_bot_match = true
	game_has_started = true
	my_player_number = 1
	local_bot_selected_preset_id = preset_id
	local_bot_resolved_preset_id = str(chosen_preset.get("preset_id", "lp_starter"))
	local_bot_difficulty = clean_difficulty
	local_bot_display_name = str(bot_presets_script.call("get_public_bot_display_name", chosen_preset))
	if not keep_master_connection:
		current_room_code = "BOT_%04d" % (randi() % 10000)
		current_room_name = "BOT Lobby"
	if not p1_deck_dict.is_empty():
		active_deck_payload = p1_deck_dict.duplicate(true)
		var chosen_emp := str(active_deck_payload.get("emperor_id", "")).strip_edges()
		if not chosen_emp.is_empty():
			selected_emperor_id = chosen_emp

	var local_peer_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	var bot_peer_id := 2 if local_peer_id != 2 else 999
	players.clear()
	players[local_peer_id] = {
		"name": player_name,
		"is_ready": true,
		"player_num": 1,
		"emperor_id": selected_emperor_id,
	}
	players[bot_peer_id] = {
		"name": local_bot_display_name,
		"is_ready": true,
		"player_num": 2,
		"emperor_id": str(chosen_preset.get("emperor_id", "Emperor of Lost Paradise")),
	}


func clear_local_bot_match() -> void:
	is_local_bot_match = false
	game_has_started = false
	var net_iface := get_node_or_null("/root/NetworkInterface")
	if net_iface != null and net_iface.has_method("stop_local_bot_host"):
		net_iface.stop_local_bot_host()


func prepare_offline_tutorial_match() -> void:
	disconnect_from_game(true)
	clear_local_bot_match()
	is_offline_tutorial_match = true
	game_has_started = true
	my_player_number = 1
	current_room_code = "TUTORIAL"
	current_room_name = "Interactive Tutorial"
	var local_peer_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	var dummy_peer_id := 2 if local_peer_id != 2 else 999
	players.clear()
	players[local_peer_id] = {
		"name": player_name if not player_name.is_empty() else "Player",
		"is_ready": true,
		"player_num": 1,
		"emperor_id": "Emperor of Lost Paradise",
	}
	players[dummy_peer_id] = {
		"name": "Academy Sparring Partner",
		"is_ready": true,
		"player_num": 2,
		"emperor_id": "VedaEmperor1",
	}


func clear_offline_tutorial_match() -> void:
	is_offline_tutorial_match = false
	game_has_started = false
	var net_iface := get_node_or_null("/root/NetworkInterface")
	if net_iface != null and net_iface.has_method("clear_offline_tutorial_host"):
		net_iface.clear_offline_tutorial_host()

@rpc("authority", "call_remote", "reliable")
func assign_player_number(p_num: int):
	my_player_number = p_num
	print("!!! IDENTITY ASSIGNED: I am Player ", my_player_number, " (My PeerID: ", multiplayer.get_unique_id(), ")")
	emit_signal("player_identity_assigned", my_player_number)

# --- MultiplayerAPI Signal Handlers ---
func _on_mp_api_peer_connected(id: int):
	print("ConnectionManager: Peer connected: ", id)
	if multiplayer.is_server():
		if is_master_lobby_server:
			if id == 1:
				return
			emit_signal("peer_connected_to_server", id, "BrowserClient_" + str(id))
			if master_room_request_handler.is_valid():
				master_room_request_handler.call("list", id, {})
			return
		if is_dedicated_server and id == 1: return
		if is_bot_vs_bot_worker:
			register_spectator(id, "Spectator_" + str(id), 3, 0)
			assign_player_number.rpc_id(id, 0)
			print("ConnectionManager: Peer %d joined Bot vs Bot Arena as spectator." % id)
			return
		if game_has_started and not players.has(id):
			register_spectator(id, "Spectator_" + str(id), 3, get_default_spectator_delay_turns())
			assign_player_number.rpc_id(id, 0)
			print("ConnectionManager: Late-joining peer %d attached as spectator." % id)
			return
		if is_bot_room_worker:
			if get_human_player_count() >= 1:
				register_spectator(id, "Spectator_" + str(id), 3, 0)
				assign_player_number.rpc_id(id, 0)
				print("ConnectionManager: Bot room already occupied; peer %d joined as spectator." % id)
				return
			players[id] = {
				"name": "Player_" + str(id),
				"is_ready": false,
				"player_num": 1,
				"emperor_id": "Emperor of Lost Paradise",
			}
			assign_player_number.rpc_id(id, 1)
			client_receive_bot_room_config.rpc_id(id, true, local_bot_difficulty)
			emit_signal("peer_connected_to_server", id, players[id].name)
			rpc("client_receive_initial_lobby_state", players)
			_check_and_emit_all_players_ready()
			return
		
		# --- CHANGED BLOCK START ---
		var p_num = next_available_p_num
		next_available_p_num += 1
		
		# Store player_num in the dictionary
		players[id] = {
			"name": "Player_" + str(id), 
			"is_ready": false,
			"player_num": p_num,
			"emperor_id": "Emperor of Lost Paradise",
		}
		
		assign_player_number.rpc_id(id, p_num)
		# --- CHANGED BLOCK END ---
		
		emit_signal("peer_connected_to_server", id, players[id].name)
		rpc("client_receive_initial_lobby_state", players) 
		
		# Host local update
		print("Server (peer_connected): local client update.")
		client_receive_initial_lobby_state(players) 

		_check_and_emit_all_players_ready()


func _on_mp_api_peer_disconnected(id: int):
	print("ConnectionManager: Peer disconnected: ", id)
	if multiplayer.is_server():
		if is_master_lobby_server:
			emit_signal("peer_disconnected_from_server", id)
			return
		if spectators.has(id):
			unregister_spectator(id)
			print("ConnectionManager: Spectator peer %d disconnected (no match impact)." % id)
			return
		if players.has(id):
			var disconnected_player_name = players[id].name
			var disconnected_player_num = int(players[id].get("player_num", -1))
			players.erase(id)
			server_player_decks.erase(id)
			emit_signal("peer_disconnected_from_server", id)
			if not game_has_started:
				rpc("client_receive_initial_lobby_state", players)
				_check_and_emit_all_players_ready()
			print("ConnectionManager: Player '", disconnected_player_name, "' (ID:", id, ", P", disconnected_player_num, ") disconnected.")


func _on_mp_api_server_disconnected():
	if is_silent_telemetry_sync:
		finish_silent_telemetry_sync()
		return
	print("ConnectionManager: Disconnected from server (I was a client).")
	var was_suppressed := suppress_next_disconnect_notice
	var ms_since_pong: int = (Time.get_ticks_msec() - last_keepalive_pong_msec) if last_keepalive_pong_msec > 0 else -1
	ClientLogCollectorScript.record_structured_event("network", "INFO" if was_suppressed else "ERROR", "Disconnected from server", {
		"was_suppressed": was_suppressed,
		"ws_url": last_connected_ws_url,
		"room_code": current_room_code,
		"is_master": is_connecting_to_master,
		"last_rtt_msec": last_rtt_msec,
		"ms_since_pong": ms_since_pong,
	})
	disconnect_from_game(true)
	if not was_suppressed:
		emit_signal("unexpected_server_disconnect", "Connection to the server was lost.")

func _on_mp_api_connected_to_server():
	print("ConnectionManager: Successfully connected to server! My ID: ", multiplayer.get_unique_id())
	connection_status = ConnectionStatus.CONNECTED_AS_CLIENT
	keepalive_accum_sec = 0.0
	last_keepalive_pong_msec = Time.get_ticks_msec()
	ClientLogCollectorScript.record_structured_event("network", "INFO", "Connected to server", {
		"peer_id": multiplayer.get_unique_id(),
		"ws_url": last_connected_ws_url,
		"room_code": current_room_code,
		"is_master": is_connecting_to_master,
	})
	if is_connecting_to_master:
		if is_silent_telemetry_sync:
			silent_sync_pending_ids.clear()
			for entry in MatchTelemetryRecorderScript.load_queued_telemetry_entries():
				var q_id: String = str(entry.get("match_id", ""))
				if not q_id.is_empty():
					silent_sync_pending_ids[q_id] = true
			flush_queued_bot_telemetry()
			flush_queued_client_logs()
			if get_tree() != null:
				get_tree().create_timer(6.0).timeout.connect(finish_silent_telemetry_sync)
			return
		rpc_id(1, "server_request_room_list")
		flush_queued_bot_telemetry()
		flush_queued_client_logs()
		emit_signal("connection_succeeded", false)
		return
	# Client now needs to send its name, chosen Emperor, and active deck payload to the match room server.
	rpc_id(1, "server_receive_player_info", player_name, selected_emperor_id) # RPC to server (ID 1)
	if not active_deck_payload.is_empty():
		rpc_id(1, "server_set_player_deck", active_deck_payload)
	emit_signal("connection_succeeded", false) # false for is_server

func _on_mp_api_connection_failed():
	if is_silent_telemetry_sync:
		is_silent_telemetry_sync = false
		silent_sync_pending_ids.clear()
		is_connecting_to_master = false
		multiplayer.multiplayer_peer = null
		get_tree().multiplayer_peer = null
		connection_status = ConnectionStatus.DISCONNECTED
		print("ConnectionManager: Background telemetry sync skipped (server unreachable / offline).")
		return
	printerr("ConnectionManager: Connection failed!")
	ClientLogCollectorScript.record_structured_event("network", "ERROR", "WebSocket connection failed", {
		"ws_url": last_connected_ws_url,
		"room_code": current_room_code,
		"is_master": is_connecting_to_master,
	})
	multiplayer.multiplayer_peer = null
	get_tree().multiplayer_peer = null
	connection_status = ConnectionStatus.CONNECTION_FAILED
	emit_signal("connection_failed", "Could not connect to server.")


@rpc("any_peer", "call_remote", "reliable")
func server_keepalive_ping(client_sent_msec: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		client_keepalive_pong.rpc_id(sender_id, client_sent_msec)


@rpc("authority", "call_remote", "reliable")
func client_keepalive_pong(client_sent_msec: int) -> void:
	last_keepalive_pong_msec = Time.get_ticks_msec()
	last_rtt_msec = maxi(0, last_keepalive_pong_msec - client_sent_msec)

# --- Master Lobby Browser RPCs ---
@rpc("any_peer", "call_remote", "reliable")
func server_request_room_list() -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("list", sender_id, {})


@rpc("any_peer", "call_remote", "reliable")
func server_create_room(room_name: String, password: String, host_name: String) -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("create", sender_id, {
			"room_name": room_name,
			"password": password,
			"host_name": host_name,
		})


@rpc("any_peer", "call_remote", "reliable")
func server_join_room_by_code(room_code: String, password: String) -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("join", sender_id, {
			"room_code": room_code,
			"password": password,
		})


@rpc("any_peer", "call_remote", "reliable")
func server_update_bot_lobby_status(room_code: String, status_str: String) -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("bot_status", sender_id, {
			"room_code": room_code,
			"status": status_str,
		})


@rpc("any_peer", "call_remote", "reliable")
func server_leave_bot_lobby(room_code: String) -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("bot_leave", sender_id, {
			"room_code": room_code,
		})


@rpc("any_peer", "call_remote", "reliable")
func server_submit_bot_telemetry_chunk(match_id: String, chunk_index: int, total_chunks: int, chunk_text: String) -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("bot_telemetry", sender_id, {
			"match_id": match_id,
			"chunk_index": chunk_index,
			"total_chunks": total_chunks,
			"chunk_text": chunk_text,
		})


@rpc("authority", "call_remote", "reliable")
func client_ack_bot_telemetry(match_id: String) -> void:
	MatchTelemetryRecorderScript.remove_queued_telemetry_local(match_id)
	print("ConnectionManager: Server confirmed bot match telemetry saved [%s]." % match_id)
	if is_silent_telemetry_sync:
		silent_sync_pending_ids.erase(match_id)
		if silent_sync_pending_ids.is_empty() and not MatchTelemetryRecorderScript.has_queued_telemetry():
			finish_silent_telemetry_sync()


@rpc("any_peer", "call_remote", "reliable")
func server_submit_client_log_chunk(log_id: String, chunk_index: int, total_chunks: int, chunk_text: String) -> void:
	if not multiplayer.is_server() or not is_master_lobby_server:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if master_room_request_handler.is_valid():
		master_room_request_handler.call("client_log", sender_id, {
			"log_id": log_id,
			"chunk_index": chunk_index,
			"total_chunks": total_chunks,
			"chunk_text": chunk_text,
		})


@rpc("authority", "call_remote", "reliable")
func client_ack_client_log(log_id: String) -> void:
	ClientLogCollectorScript.remove_queued_client_log_local(log_id)
	print("ConnectionManager: Server confirmed client log saved [%s]." % log_id)


@rpc("authority", "call_remote", "reliable")
func client_receive_room_list(rooms: Array) -> void:
	emit_signal("room_list_received", rooms)


@rpc("authority", "call_remote", "reliable")
func client_receive_room_join_approved(room_info: Dictionary) -> void:
	emit_signal("room_join_approved", room_info)


@rpc("any_peer", "call_remote", "reliable")
func server_set_bot_difficulty(difficulty: int) -> void:
	if not multiplayer.is_server() or not is_bot_room_worker:
		return
	local_bot_difficulty = clampi(difficulty, 0, 3)
	print("Server: Bot difficulty set to ", local_bot_difficulty)
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id > 0:
		client_receive_bot_room_config.rpc_id(sender_id, true, local_bot_difficulty)


@rpc("any_peer", "call_remote", "reliable")
func server_set_bot_preset(preset_id: String) -> void:
	if not multiplayer.is_server() or not is_bot_room_worker:
		return
	var clean_preset: String = preset_id.strip_edges()
	if clean_preset.is_empty():
		clean_preset = "random"
	if not is_onmyodo_content_allowed():
		var bot_presets_script := load("res://Shared/Bot/BotPresetDecks.gd") as GDScript
		if bot_presets_script != null and bool(bot_presets_script.call("is_onmyodo_preset_id", clean_preset)):
			print("Server: Rejecting Onmyodo bot preset '%s' (PROJECTCA_ALLOW_ONMYODO_BOTS=0); falling back to random." % clean_preset)
			clean_preset = "random"
	local_bot_selected_preset_id = clean_preset
	print("Server: Bot preset set to ", local_bot_selected_preset_id)


@rpc("authority", "call_remote", "reliable")
func client_receive_bot_room_config(is_bot_room: bool, difficulty: int) -> void:
	is_server_bot_lobby = is_bot_room
	local_bot_difficulty = clampi(difficulty, 0, 3)
	emit_signal("bot_room_config_received", is_bot_room, local_bot_difficulty)


@rpc("authority", "call_remote", "reliable")
func client_receive_room_action_failed(reason: String) -> void:
	emit_signal("room_action_failed", reason)


# --- RPCs ---
@rpc("any_peer", "call_local", "reliable") 
func server_receive_player_info(p_name: String, emperor_id: String = "Emperor of Lost Paradise"):
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	var clean_emperor := emperor_id.strip_edges()
	if clean_emperor.is_empty():
		clean_emperor = "Emperor of Lost Paradise"
	
	if players.has(sender_id):
		players[sender_id].name = p_name
		players[sender_id].emperor_id = clean_emperor
	else:
		var p_num = next_available_p_num
		next_available_p_num += 1
		players[sender_id] = {"name": p_name, "is_ready": false, "player_num": p_num, "emperor_id": clean_emperor}
		assign_player_number.rpc_id(sender_id, p_num)
	
	var player_num = get_player_num_for_peer_id(sender_id)
	print("Server: Assigning identity for Peer ", sender_id, " -> Player ", player_num, " (", clean_emperor, ")")
	if player_num != -1:
		assign_player_number.rpc_id(sender_id, player_num)
	else:
		printerr("Server: FAILED to assign player number for ", sender_id)

	rpc("client_receive_initial_lobby_state", players)


@rpc("any_peer", "call_remote", "reliable")
func server_set_player_emperor(emperor_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not players.has(sender_id):
		return
	var clean_emperor := emperor_id.strip_edges()
	if clean_emperor.is_empty():
		return
	if not is_onmyodo_content_allowed() and clean_emperor == "Emperor of Onmyodo":
		print("Server: Peer ", sender_id, " rejected Onmyodo Emperor (PROJECTCA_ALLOW_ONMYODO_BOTS=0).")
		return
	players[sender_id]["emperor_id"] = clean_emperor
	rpc("client_receive_initial_lobby_state", players)


@rpc("any_peer", "call_remote", "reliable")
func server_set_player_deck(deck_payload: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not players.has(sender_id):
		return
	var deck_data_script := load(DECK_DATA_SCRIPT_PATH) as GDScript
	var deck_validator_script := load(DECK_VALIDATOR_SCRIPT_PATH) as GDScript
	if deck_data_script == null or deck_validator_script == null:
		return
	var parsed_deck: Resource = deck_data_script.call("from_dict", deck_payload)
	var allow_onmyodo: bool = is_onmyodo_content_allowed()
	var validation_result: Dictionary = deck_validator_script.call("validate_deck", parsed_deck, {}, allow_onmyodo)
	var is_valid := bool(validation_result.get("valid", false))
	var emp_id := str(parsed_deck.get("emperor_id")).strip_edges()
	if emp_id.is_empty():
		emp_id = "Emperor of Lost Paradise"
	players[sender_id]["emperor_id"] = emp_id
	players[sender_id]["deck_valid"] = is_valid
	if is_valid:
		server_player_decks[sender_id] = parsed_deck.call("to_dict")
		print("Server: Peer ", sender_id, " submitted VALID deck (", emp_id, ", ", parsed_deck.get("card_ids").size(), " cards).")
	else:
		server_player_decks.erase(sender_id)
		var errors: Array = validation_result.get("errors", [])
		print("Server: Peer ", sender_id, " submitted INVALID deck: ", errors)
	rpc("client_receive_initial_lobby_state", players)

@rpc("reliable") # Called by server on all clients
func client_receive_initial_lobby_state(initial_players_state: Dictionary):
	print("ConnectionManager (Client ", multiplayer.get_unique_id(), "): Received initial lobby state: ", initial_players_state)
	players = initial_players_state.duplicate() # Make a copy
	emit_signal("player_list_updated", players)
	# Also update local ready status if present
	var my_id = multiplayer.get_unique_id()
	if players.has(my_id):
		emit_signal("player_readiness_updated", my_id, players[my_id].is_ready)


@rpc("any_peer", "call_local", "reliable") 
func server_set_player_ready(is_ready: bool):
	if not multiplayer.is_server(): return
	
	var rpc_sender_id = multiplayer.get_remote_sender_id() 
	if rpc_sender_id == 0: # This means the server (host) called this on itself via local_player_is_ready toggle
		rpc_sender_id = multiplayer.get_unique_id() 
	
	var peer_id_that_changed_status = rpc_sender_id

	print("Server: server_set_player_ready for Peer ID ", peer_id_that_changed_status, " to is_ready = ", is_ready)

	if players.has(peer_id_that_changed_status):
		players[peer_id_that_changed_status].is_ready = is_ready
		print("Server: Player ID ", peer_id_that_changed_status, " readiness in 'players' dict updated.")
		
		# Option 1: Broadcast to all remote peers
		for peer_id_to_notify in multiplayer.get_peers(): # get_peers() returns IDs of OTHERS
			if peer_id_to_notify != multiplayer.get_unique_id(): # Don't RPC self if already handling
				rpc_id(peer_id_to_notify, "client_update_player_readiness", peer_id_that_changed_status, is_ready)
		
		# Option 2: Always run it locally on the server (host) as well, as it's also a client
		print("Server: Processing local client update for readiness change of peer ", peer_id_that_changed_status)
		client_update_player_readiness(peer_id_that_changed_status, is_ready) # Server's own client instance processes

		_check_and_emit_all_players_ready() 
	else:
		printerr("Server: Received ready status from unknown Peer ID: ", peer_id_that_changed_status)

@rpc("reliable") 
func client_update_player_readiness(peer_id: int, is_ready: bool):
	print("ConnectionManager (Instance ID:", multiplayer.get_unique_id(), "): client_update_player_readiness received. For Peer:", peer_id, " IsReady:", is_ready) 
	print("ConnectionManager (Client ", multiplayer.get_unique_id(), "): client_update_player_readiness called for peer ", peer_id, " is_ready: ", is_ready) # DEBUG
	if players.has(peer_id): # Check if players dict on client has this peer (it might not yet if this is the first update)
		players[peer_id].is_ready = is_ready
	else: # If client doesn't know this peer yet, it will get full list from player_list_updated
		print("ConnectionManager (Client ", multiplayer.get_unique_id(), "): Peer ", peer_id, " not in local players dict yet for readiness update.")
	
	print("ConnectionManager (Client ", multiplayer.get_unique_id(), "): Emitting player_readiness_updated signal for peer ", peer_id) # DEBUG
	emit_signal("player_list_updated", players)


func _check_and_emit_all_players_ready():
	if not multiplayer.is_server(): return
	if players.size() < max_players : # Need at least max_players (e.g. 2)
		emit_signal("all_players_ready_status_changed", false)
		return
		
	var all_are_ready = true
	for peer_id in players:
		if not players[peer_id].is_ready:
			all_are_ready = false
			break
	emit_signal("all_players_ready_status_changed", all_are_ready)
	if all_are_ready:
		print("ConnectionManager (Server): All players are ready! Starting countdown.")
		_start_game_countdown_on_server()


var _loaded_peers: Dictionary = {}
var _countdown_timer: Timer = null
func _start_game_countdown_on_server(duration: int = 3):
	if not multiplayer.is_server(): return
	
	if is_instance_valid(_countdown_timer):
		_countdown_timer.stop()
		_countdown_timer.queue_free() 
	
	_countdown_timer = Timer.new()
	_countdown_timer.wait_time = 1.0
	_countdown_timer.one_shot = false 
	add_child(_countdown_timer) 
	
	_current_game_countdown_value = duration
	
	# RPC to remote clients for initial display
	rpc("client_update_countdown_display", _current_game_countdown_value) 
	# Explicitly call for the host's local client instance
	if multiplayer.get_unique_id() == 1 and not is_dedicated_server: # If I am the server/host
		print("  Server (countdown_start): Forcing local client update for countdown: ", _current_game_countdown_value)
		client_update_countdown_display(_current_game_countdown_value)

	_countdown_timer.timeout.connect(func():
		_current_game_countdown_value -= 1
		rpc("client_update_countdown_display", _current_game_countdown_value)
		
		if _current_game_countdown_value <= 0:
			_countdown_timer.stop()
			_countdown_timer.queue_free()
			_countdown_timer = null
			
			# 1. Reset the loading tracker
			_loaded_peers.clear()
			players_loaded_count = 0
			
			# 2. Tell everyone (including self) to load the scene
			# This replaces the old "start_game_now" logic
			rpc("client_load_game_scene") 
			
			# Server loads it too (if not headless/dedicated structure)
			# If strictly headless, the server might just instantiate BattleManager here.
			emit_signal("load_game_scene")
	)
	_countdown_timer.start()

@rpc("reliable")
func client_update_countdown_display(time_left: int):
	print("ConnectionManager (Instance ID:", multiplayer.get_unique_id(), "): client_update_countdown_display received. Time Left:", time_left)
	emit_signal("game_starting_countdown", time_left)


@rpc("call_local", "reliable")
func client_load_game_scene():
	print("ConnectionManager: Loading Game Scene...")
	emit_signal("load_game_scene")

# Called by the Client AFTER they finish loading the Game Scene
@rpc("any_peer", "call_remote", "reliable")
func notify_server_level_loaded():
	if not multiplayer.is_server(): return
	if game_has_started: 
		print("ConnectionManager: Game already started. Ignoring load signal.")
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if _loaded_peers.has(sender_id):
		return
	_loaded_peers[sender_id] = true
	if is_bot_room_worker:
		_loaded_peers[VIRTUAL_BOT_PEER_ID] = true
	print("ConnectionManager: Peer ", sender_id, " finished loading game scene.")
	
	players_loaded_count = _loaded_peers.size()
	
	# Check if everyone is here
	# (Assuming 2 players for now)
	if players_loaded_count >= max_players:
		print("ConnectionManager: All players loaded. STARTING GAME LOGIC.")
		game_has_started = true
		print_stack()
		emit_signal("all_clients_loaded_game_scene")

# Helper (Optional)
func get_local_ip_addresses() -> Array[String]:
	var all_ips = IP.get_local_addresses()
	var lan_ipv4_candidates: Array[String] = []
	var other_ips: Array[String] = [] # For less common but potentially valid IPs

	print("ConnectionManager: All detected local IPs: ", all_ips)

	for ip_string in all_ips:
		if ip_string.begins_with("192.168.") or \
		   ip_string.begins_with("10.") or \
		   (ip_string.begins_with("172.") and ip_string.split(".")[1].is_valid_int() and int(ip_string.split(".")[1]) >= 16 and int(ip_string.split(".")[1]) <= 31):
			# This is a common private IPv4 range, good candidate for LAN
			lan_ipv4_candidates.append(ip_string)
		elif not (ip_string.contains(":") or ip_string.begins_with("127.") or ip_string.begins_with("169.254.")):
			# Not IPv6, not loopback, not link-local IPv4 -- could be another valid IPv4
			other_ips.append(ip_string)
		# We are generally ignoring IPv6 link-local (fe80::) and IPv4 link-local (169.254) for user display

	if not lan_ipv4_candidates.is_empty():
		print("ConnectionManager: Found LAN IPv4 candidates: ", lan_ipv4_candidates)
		return lan_ipv4_candidates # Return all likely LAN IPs
	elif not other_ips.is_empty():
		print("ConnectionManager: No standard LAN IPv4 found, returning other IPs: ", other_ips)
		return other_ips # Fallback to other non-loopback/non-link-local IPv4s
	elif not all_ips.is_empty():
		print("ConnectionManager: No ideal LAN IP found, returning first detected IP: ", [all_ips[0]])
		return [all_ips[0]] # Last resort, show the first one (might be loopback)
	else:
		print("ConnectionManager: No local IP addresses found.")
		return []
