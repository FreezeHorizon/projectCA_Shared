extends Node

# Reference to BattleManager (Logic on Server, Event Handler on Client)
signal mulligan_options_received(card_names: Array)
signal game_started
signal card_drawn(card_key, owner_id)
var battle_manager: Node
signal game_state_updated(state: Dictionary)
signal unit_moved(card_name: String, slot_name: StringName, card_data: Dictionary)
signal unit_attack_initiated(atk_name: String, def_name: String, atk_hp: int, def_hp: int, atk_dead: bool, def_dead: bool, reveal_data: Dictionary)
signal unit_flipped(card_name: String, is_face_down: bool, card_data: Dictionary)
signal unit_placed(card_name: String, slot_name: StringName, card_data: Dictionary)
signal spell_cast(caster_id: int, card_name: String, card_data: Dictionary, target_card_names: Array)
signal initial_state_received(my_cards_data: Array, enemy_hand_count: int)
signal placement_validation_result(result_code: int)
signal board_units_synced(units_snapshot: Array)
signal effect_damage_step(target_name: String, damage_amount: int, new_hp: int, is_dead: bool, shield_popped: bool)
signal game_over(winner_id: int)
signal game_over_with_reason(winner_id: int, reason: String)

var local_match_host: Node = null


func is_local_bot_mode_active() -> bool:
	return ConnectionManager.is_local_bot_match and is_instance_valid(local_match_host)


func start_local_bot_host(p1_deck: DeckData, preset_id: String, difficulty: int = 1) -> void:
	stop_local_bot_host()
	var host_script = load("res://Shared/Bot/LocalMatchHost.gd")
	local_match_host = host_script.new()
	add_child(local_match_host)
	local_match_host.configure_match(p1_deck, preset_id, difficulty, false)
	local_match_host.start_new_match()


func stop_local_bot_host() -> void:
	if is_instance_valid(local_match_host):
		if local_match_host.has_method("shutdown"):
			local_match_host.shutdown()
		local_match_host.queue_free()
	local_match_host = null

# --- SERVER SIDE: CONNECT SIGNALS ---
func setup_server_connections(bm_node: Node):
	battle_manager = bm_node
	
	# --- 1. Connect Game State Signals ---
	if battle_manager.has_signal("game_state_updated"):
		if not battle_manager.game_state_updated.is_connected(_on_server_game_state_updated):
			battle_manager.game_state_updated.connect(_on_server_game_state_updated)
	
	if battle_manager.has_signal("card_added_to_hand"):
		if not battle_manager.card_added_to_hand.is_connected(_on_server_card_added):
			battle_manager.card_added_to_hand.connect(_on_server_card_added)

	# --- 2. Connect Action Signals ---
	if battle_manager.has_signal("unit_moved"):
		if not battle_manager.unit_moved.is_connected(_on_server_unit_moved):
			battle_manager.unit_moved.connect(_on_server_unit_moved)
			
	if battle_manager.has_signal("unit_attack_initiated"):
		if not battle_manager.unit_attack_initiated.is_connected(_on_server_unit_attack_initiated):
			battle_manager.unit_attack_initiated.connect(_on_server_unit_attack_initiated)
			
	if battle_manager.has_signal("unit_flipped"):
		if not battle_manager.unit_flipped.is_connected(_on_server_unit_flipped):
			battle_manager.unit_flipped.connect(_on_server_unit_flipped)
			
	if battle_manager.has_signal("unit_placed_on_board"):
		if not battle_manager.unit_placed_on_board.is_connected(_on_server_unit_placed):
			battle_manager.unit_placed_on_board.connect(_on_server_unit_placed)
	if battle_manager.has_signal("board_units_synced"):
		if not battle_manager.board_units_synced.is_connected(on_server_board_units_synced):
			battle_manager.board_units_synced.connect(on_server_board_units_synced)
	if battle_manager.has_signal("effect_damage_step"):
		if not battle_manager.effect_damage_step.is_connected(on_server_effect_damage_step):
			battle_manager.effect_damage_step.connect(on_server_effect_damage_step)
	if battle_manager.has_signal("spell_cast"):
		if not battle_manager.spell_cast.is_connected(on_server_spell_cast):
			battle_manager.spell_cast.connect(on_server_spell_cast)
	print("NetworkInterface: Signals connected safely (Checked for duplicates).")

# --- SERVER EVENT HANDLERS (Signal -> RPC) ---

func _on_server_game_state_updated(state: Dictionary):
	client_update_game_state.rpc(state)
	
	if not ConnectionManager.is_dedicated_server:
		client_update_game_state(state)

func _on_server_unit_placed(card: BaseCard):
	var slot_name = card.card_is_in_slot.data.slot_name
	
	# Logic to prepare data for the opponent (The Reveal Logic)
	var data_to_send = {}
	if not card.is_face_down:
		data_to_send = card.get_current_card_data_dict()
		data_to_send["atlasPath"] = card.atlas_path_info
		data_to_send["atlasRegion"] = card.atlas_region_info
	else:
		data_to_send = { "type": card.card_type_enum, "is_face_down": true }

	# Call the new RPC
	client_handle_placement.rpc(card.name, slot_name, data_to_send)

func _on_server_unit_moved(card: BaseCard):
	# We don't need card_data for simple moves because the card is already on board
	var slot_name = card.card_is_in_slot.data.slot_name
	client_handle_move.rpc(card.name, slot_name)

func _on_server_card_added(card_node: BaseCard, owner_id: int):
	# We need to notify ALL clients so they can update their UI (Hand visuals/Counts)
	
	for peer_id in ConnectionManager.players:
		if int(peer_id) <= 0:
			continue
		var p_num = ConnectionManager.get_player_num_for_peer_id(peer_id)
		
		# If this peer is the OWNER of the card
		if p_num == owner_id:
			# Send the actual Data (Secure)
			print("Server: Sending REAL draw to Owner (P", p_num, ")")
			client_receive_card_draw.rpc_id(peer_id, card_node.db_key, card_node.name, owner_id)
		else:
			# If this peer is the OPPONENT
			# Send a "Ghost" draw (No Data) so they see the animation/card back
			print("Server: Sending GHOST draw to Opponent (P", p_num, ")")
			client_receive_card_draw.rpc_id(peer_id, "HIDDEN", "Unknown", owner_id)

func _on_server_unit_attack_initiated(attacker: BaseCard, defender: BaseCard, atk_hp: int, def_hp: int, atk_dead: bool, def_dead: bool, reveal_data: Dictionary):
	client_handle_attack.rpc(
		attacker.name, 
		defender.name,
		atk_hp, def_hp, atk_dead, def_dead,
		reveal_data
	)

func _on_server_unit_flipped(card: BaseCard):
	var data_to_send = {}
	
	# If flipping UP, send the data so opponent can see the art/stats
	if not card.is_face_down:
		data_to_send = card.get_current_card_data_dict()
		data_to_send["atlasPath"] = card.atlas_path_info
		data_to_send["atlasRegion"] = card.atlas_region_info
	
	client_handle_flip.rpc(card.name, card.is_face_down, data_to_send)


func on_server_board_units_synced(units_snapshot: Array) -> void:
	client_sync_board_units.rpc(units_snapshot)
	if not ConnectionManager.is_dedicated_server:
		client_sync_board_units(units_snapshot)


func on_server_effect_damage_step(target_name: String, damage_amount: int, new_hp: int, is_dead: bool, shield_popped: bool) -> void:
	client_handle_effect_damage_step.rpc(target_name, damage_amount, new_hp, is_dead, shield_popped)
	if not ConnectionManager.is_dedicated_server:
		client_handle_effect_damage_step(target_name, damage_amount, new_hp, is_dead, shield_popped)


func on_server_spell_cast(caster_id: int, card_node: BaseCard, target_card_names: Array = []) -> void:
	var card_data: Dictionary = card_node.get_current_card_data_dict()
	card_data["atlasPath"] = card_node.atlas_path_info
	card_data["atlasRegion"] = card_node.atlas_region_info
	client_handle_spell_cast.rpc(caster_id, card_node.name, card_data, target_card_names)
	if not ConnectionManager.is_dedicated_server:
		client_handle_spell_cast(caster_id, card_node.name, card_data, target_card_names)



# --- CLIENT SIDE: RECEIVE RPCs (RPC -> Visuals) ---

@rpc("authority", "call_local", "reliable")
func client_game_started():
	if OS.has_feature("server"): return
	emit_signal("game_started")

@rpc("authority", "call_remote", "reliable")
func client_handle_game_over(winner_id: int, reason: String = ""):
	emit_signal("game_over", winner_id)
	emit_signal("game_over_with_reason", winner_id, reason)


func request_forfeit() -> void:
	if is_local_bot_mode_active():
		local_match_host.handle_forfeit_request(1)
		return
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return
	rpc_id(1, "server_request_forfeit")


@rpc("any_peer", "call_remote", "reliable")
func server_request_forfeit() -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var player_num := ConnectionManager.get_player_num_for_peer_id(sender_id)
	if player_num != -1 and battle_manager != null and battle_manager.has_method("handle_forfeit_request"):
		battle_manager.handle_forfeit_request(player_num)

@rpc("authority", "call_remote", "reliable")
func client_update_game_state(state: Dictionary):
	if OS.has_feature("server"): return
	emit_signal("game_state_updated", state)

@rpc("authority", "call_remote", "reliable")
func client_handle_placement(card_name: String, slot_name: StringName, card_data: Dictionary):
	if OS.has_feature("server"): return
	print("Client: Network says PLACE card ", card_name)
	emit_signal("unit_placed", card_name, slot_name, card_data)

@rpc("authority", "call_remote", "reliable")
func client_receive_card_draw(card_key: String, card_name: String, owner_id: int):
	if OS.has_feature("server"): return
	print("Client: Player ", owner_id, " drew ", card_key, " named ", card_name)
	# Update the signal to include the name
	emit_signal("card_drawn", card_key, card_name, owner_id)

@rpc("authority", "call_remote", "reliable")
func client_handle_move(card_name: String, slot_name: StringName):
	if OS.has_feature("server"): return
	print("Client: Network says move card ", card_name, " to ", slot_name)
	# Note: We removed 'card_data' from this signal since it's just a move
	emit_signal("unit_moved", card_name, slot_name)


@rpc("authority", "call_remote", "reliable")
func client_handle_attack(atk_name: String, def_name: String, atk_hp: int, def_hp: int, atk_dead: bool, def_dead: bool, reveal_data: Dictionary = {}):
	if OS.has_feature("server"): return
	print("Client: Attack RPC received.")
	emit_signal("unit_attack_initiated", atk_name, def_name, atk_hp, def_hp, atk_dead, def_dead, reveal_data)

@rpc("authority", "call_remote", "reliable")
func client_handle_flip(card_name: String, is_face_down: bool, card_data: Dictionary = {}):
	if OS.has_feature("server"): return
	print("Client: Network says flip ", card_name, " FaceDown: ", is_face_down)
	emit_signal("unit_flipped", card_name, is_face_down, card_data)

@rpc("authority", "call_local", "reliable")
func client_receive_mulligan_options(card_names: Array):
	if OS.has_feature("server"): return # Server ignores this

	print("Client: Received mulligan options: ", card_names)
	emit_signal("mulligan_options_received", card_names)

@rpc("authority", "call_remote", "reliable")
func client_receive_initial_hand_state(my_cards_data: Array, enemy_hand_count: int):
	if OS.has_feature("server"): return
	
	print("Client: Received initial hand state from server.")
	emit_signal("initial_state_received", my_cards_data, enemy_hand_count)

@rpc("authority", "call_remote", "reliable")
func client_receive_validation_response(result_code: int):
	emit_signal("placement_validation_result", result_code)


@rpc("authority", "call_remote", "reliable")
func client_sync_board_units(units_snapshot: Array) -> void:
	if OS.has_feature("server"):
		return
	emit_signal("board_units_synced", units_snapshot)


@rpc("authority", "call_remote", "reliable")
func client_handle_effect_damage_step(target_name: String, damage_amount: int, new_hp: int, is_dead: bool, shield_popped: bool) -> void:
	if OS.has_feature("server"):
		return
	emit_signal("effect_damage_step", target_name, damage_amount, new_hp, is_dead, shield_popped)


@rpc("authority", "call_remote", "reliable")
func client_handle_spell_cast(caster_id: int, card_name: String, card_data: Dictionary, target_card_names: Array = []) -> void:
	if OS.has_feature("server"):
		return
	print("Client: Network says P", caster_id, " cast spell ", card_name)
	emit_signal("spell_cast", caster_id, card_name, card_data, target_card_names)

func request_initial_hand_state():
	if is_local_bot_mode_active():
		local_match_host.handle_initial_hand_request()
		return
	# Ask server for my cards
	server_process_hand_request.rpc_id(1)

func request_end_turn():
	if is_local_bot_mode_active():
		local_match_host.execute_end_turn(1)
		return
	server_process_end_turn.rpc_id(1)

func request_extra_draw():
	if is_local_bot_mode_active():
		local_match_host.execute_extra_draw(1)
		return
	server_process_extra_draw.rpc_id(1)


func request_placement_validate(card_db_key: String, slot_name: StringName):
	if is_local_bot_mode_active():
		local_match_host.handle_placement_validation_request(1, card_db_key, slot_name)
		return
	server_validate_placement.rpc_id(1, card_db_key, slot_name)

func request_play_card(card_db_key: String, slot_name: StringName, is_face_down: bool, target_card_names: Array = []):
	if is_local_bot_mode_active():
		local_match_host.handle_play_card_request(1, card_db_key, slot_name, is_face_down, target_card_names)
		return
	# Send to Server (ID 1)
	server_process_play_card.rpc_id(1, card_db_key, slot_name, is_face_down, target_card_names)


func request_cast_spell(card_name: String, target_card_names: Array = []) -> void:
	if is_local_bot_mode_active():
		local_match_host.handle_cast_spell_request(1, card_name, target_card_names)
		return
	server_process_cast_spell.rpc_id(1, card_name, target_card_names)

func request_attack(attacker_key: String, defender_key: String):
	if is_local_bot_mode_active():
		local_match_host.handle_attack_request(1, attacker_key, defender_key)
		return
	server_process_attack_request.rpc_id(1, attacker_key, defender_key)

@warning_ignore("unused_parameter")
func request_mulligan_confirm(kept_cards: Array, returned_keys: Array):
	if is_local_bot_mode_active():
		local_match_host.execute_mulligan_resolution(1, returned_keys)
		return
	# We probably only need to send the returned keys to the server
	server_process_mulligan.rpc_id(1, returned_keys)

func request_flip_card(card_name: String, target_card_names: Array = []):
	if is_local_bot_mode_active():
		local_match_host.handle_flip_request(1, card_name, target_card_names)
		return
	server_process_flip_request.rpc_id(1, card_name, target_card_names)


func request_emperor_skill(target_card_names: Array = []) -> void:
	if is_local_bot_mode_active():
		local_match_host.handle_emperor_skill_request(1, target_card_names)
		return
	server_process_emperor_skill.rpc_id(1, target_card_names)

func request_move_card(card_name: String, target_slot_name: StringName):
	if is_local_bot_mode_active():
		local_match_host.handle_move_request(1, card_name, target_slot_name)
		return
	server_process_move_request.rpc_id(1, card_name, target_slot_name)

func notify_client_mulligan_start(player_num: int, cards: Array):
	# Convert Game Player Number (1, 2) to Network Peer ID (1, 348215, etc.)
	var target_peer_id = ConnectionManager.get_peer_id_for_player(player_num)
	
	if target_peer_id <= 0:
		if target_peer_id == -1:
			printerr("NetworkInterface: Could not find peer ID for Player ", player_num)
		return

	var card_data_array = []
	for card in cards:
		# Send both pieces of info: the Key for the picture, and the Name for the ID
		card_data_array.append({"key": card.get_database_key(), "name": card.name})
	
	# Update your RPC to accept this array of dictionaries
	client_receive_mulligan_options.rpc_id(target_peer_id, card_data_array)

@rpc("any_peer", "call_remote", "reliable")
func server_process_attack_request(atk_key: String, def_key: String):
	if not multiplayer.is_server(): return
	
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	
	# Pass to BattleManager
	battle_manager.handle_attack_request(player_num, atk_key, def_key)

@rpc("any_peer", "call_remote", "reliable")
func server_process_move_request(card_name: String, slot_name: StringName):
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	battle_manager.handle_move_request(player_num, card_name, slot_name)

@rpc("any_peer", "call_remote", "reliable")
func server_process_hand_request():
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	
	# Pass to BattleManager to handle the data retrieval
	battle_manager.handle_initial_hand_request(sender_id)

@rpc("any_peer", "call_remote", "reliable")
func server_process_play_card(card_db_key: String, slot_name: StringName, is_face_down: bool, target_card_names: Array = []):
	if not multiplayer.is_server(): return
	
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	
	if player_num == -1:
		printerr("Server: Unknown peer ", sender_id, " tried to play a card.")
		return

	print("Server: Received Play Card Request from P", player_num, ": ", card_db_key, " -> ", slot_name, " targets: ", target_card_names)
	
	# Pass the request to BattleManager to find the real objects and execute
	battle_manager.handle_play_card_request(player_num, card_db_key, slot_name, is_face_down, target_card_names)


@rpc("any_peer", "call_remote", "reliable")
func server_process_cast_spell(card_name: String, target_card_names: Array = []) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var player_num := ConnectionManager.get_player_num_for_peer_id(sender_id)
	if player_num == -1:
		printerr("Server: Unknown peer ", sender_id, " tried to cast a spell.")
		return
	print("Server: Received Cast Spell Request from P", player_num, ": ", card_name, " -> targets: ", target_card_names)
	battle_manager.handle_cast_spell_request(sender_id, player_num, card_name, target_card_names)

@rpc("any_peer", "call_remote", "reliable")
func server_process_flip_request(card_name: String, target_card_names: Array = []):
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	
	battle_manager.handle_flip_request(player_num, card_name, target_card_names)


@rpc("any_peer", "call_remote", "reliable")
func server_process_emperor_skill(target_card_names: Array = []) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var player_num := ConnectionManager.get_player_num_for_peer_id(sender_id)
	if player_num == -1:
		return
	battle_manager.handle_emperor_skill_request(player_num, target_card_names)

@rpc("any_peer", "call_remote", "reliable")
func server_process_mulligan(returned_names: Array): # Rename this for clarity
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	
	if player_num != -1:
		# Pass the array of names to the BattleManager
		print("Server: Received mulligan choice from Peer ", sender_id, " (Player ", player_num, ")")
		battle_manager.execute_mulligan_resolution(player_num, returned_names)

@rpc("any_peer", "call_remote", "reliable")
func server_process_extra_draw():
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	if player_num == -1 or player_num != battle_manager.current_player_id:
		printerr("Server: Rejected extra draw from peer ", sender_id, " (Player ", player_num, "), active: ", battle_manager.current_player_id)
		return
	battle_manager.execute_extra_draw()

@rpc("any_peer", "call_remote", "reliable")
func server_process_end_turn():
	if not multiplayer.is_server(): return
	
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	
	if player_num != -1:
		battle_manager.execute_end_turn(player_num)

@rpc("any_peer", "call_remote", "reliable")
func server_validate_placement(card_key: String, slot_name: StringName):
	if not multiplayer.is_server(): return
	var sender_id = multiplayer.get_remote_sender_id()
	var player_num = ConnectionManager.get_player_num_for_peer_id(sender_id)
	
	# Pass to BattleManager
	battle_manager.handle_placement_validation_request(sender_id, player_num, card_key, slot_name)


func send_validation_response(peer_id: int, result_code: int):
	if peer_id <= 0:
		return
	client_receive_validation_response.rpc_id(peer_id, result_code)

func broadcast_game_start():
	client_game_started.rpc()

func broadcast_game_over(winner_id: int, reason: String = ""):
	client_handle_game_over.rpc(winner_id, reason)
