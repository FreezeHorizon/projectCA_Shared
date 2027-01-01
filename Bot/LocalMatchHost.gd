class_name LocalMatchHost
extends Node

## Self-contained local authoritative match engine for offline Player-vs-Bot play
## and headless Bot-vs-Bot automated testing.
## Uses the exact same Shared/ rule systems as Server/BattleManager.gd and communicates
## with ClientEventHandler through NetworkInterface's existing signals.

const ActionValidatorScript := preload("res://Shared/CardManager/ActionValidator.gd")
const LocalMatchEntitiesScript := preload("res://Shared/Bot/LocalMatchEntities.gd")
const BotAIScript := preload("res://Shared/Bot/BotAI.gd")
const BotPresetDecksScript := preload("res://Shared/Bot/BotPresetDecks.gd")
const GameConstantsScript := preload("res://Shared/CardManager/GameConstants.gd")
const MatchTelemetryRecorderScript := preload("res://Shared/Bot/MatchTelemetryRecorder.gd")

enum GamePhase { SETUP, MULLIGAN, PLAYER_TURN, OPPONENT_TURN, GAME_OVER }

const OVERALL_MAX_AP: int = 10
const EXTRA_DRAW_COST_INCREMENT: int = 2
const EXTRA_DRAW_COST_MAX: int = 10
const INITIAL_MULLIGAN_CARDS_DRAWN: int = 3
const MAX_BOT_ACTIONS_PER_TURN: int = 24

var battle_manager: Node = null
var action_validator: Node = null
var card_manager: LocalMatchEntitiesScript.HeadlessCardManager = null
var game_board: LocalMatchEntitiesScript.HeadlessGameBoard = null

var player1: Player = Player.new()
var player2: Player = Player.new()
var effect_manager: EffectManager = EffectManager.new()

var emperor_skill_used: Dictionary = {1: false, 2: false}
var emperor_skill_cast_count: Dictionary = {1: 0, 2: 0}
var current_game_phase: GamePhase = GamePhase.SETUP
var current_player_id: int = 0
var game_round: int = 0
var winner_player_id: int = -1
var game_over_reason: String = ""

var bot_player_id: int = 2
var bot_ai: BotAIScript = null
var bot_preset_id: String = BotPresetDecksScript.PRESET_LP_CURSE_CONTROL
var bot_difficulty: int = BotAIScript.Difficulty.EASY
var bot_deck_data: DeckData = null
var player1_deck_data: DeckData = null
var resolved_player1_deck_data: DeckData = null
var resolved_player2_deck_data: DeckData = null
var resolved_bot_preset_info: Dictionary = {}

var is_headless_simulation: bool = false
var emit_to_network_interface: bool = true
var bot_action_delay_seconds: float = 0.62
var match_session_token: int = 0
var bot_turn_in_progress: bool = false
var client_initial_hand_sent: bool = false

var telemetry_recorder: MatchTelemetryRecorderScript = null
var telemetry_enabled: bool = false
var telemetry_auto_upload: bool = true
var last_telemetry_json: String = ""
var last_telemetry_match_id: String = ""

static var card_template_cache: Dictionary = {}


func _ready() -> void:
	build_subsystems()


func _exit_tree() -> void:
	if is_recording_telemetry() and telemetry_recorder.events.size() > 0:
		finalize_and_upload_telemetry(-1, "abandoned")


func build_subsystems() -> void:
	if is_instance_valid(game_board):
		return
	name = "LocalMatchHost"

	game_board = LocalMatchEntitiesScript.HeadlessGameBoard.new()
	game_board.name = "GameBoard"
	add_child(game_board)
	game_board.build_board_slots()

	card_manager = LocalMatchEntitiesScript.HeadlessCardManager.new()
	card_manager.name = "CardManager"
	add_child(card_manager)
	card_manager.setup_subsystems(game_board)

	# Keep BattleManager alias node name available for ActionValidator sibling lookup
	var bm_proxy := Node.new()
	bm_proxy.name = "BattleManager"
	add_child(bm_proxy)
	battle_manager = self

	action_validator = ActionValidatorScript.new()
	action_validator.name = "ActionValidator"
	add_child(action_validator)
	action_validator.placement_validator = card_manager.placement
	action_validator.board_state_manager = card_manager.board_state
	action_validator.battle_manager = self

	player1.player_id = 1
	player2.player_id = 2
	configure_effect_manager()


func configure_match(
	p1_deck: DeckData,
	p2_preset_id: String,
	difficulty_level: int = BotAIScript.Difficulty.EASY,
	headless_mode: bool = false,
	p2_custom_deck: DeckData = null
) -> void:
	player1_deck_data = p1_deck
	bot_preset_id = p2_preset_id
	bot_difficulty = clampi(difficulty_level, BotAIScript.Difficulty.EASY, BotAIScript.Difficulty.EXPERT)
	is_headless_simulation = headless_mode
	emit_to_network_interface = not headless_mode

	var preset_info := BotPresetDecksScript.get_preset_for_difficulty(bot_preset_id, bot_difficulty)
	resolved_bot_preset_info = preset_info.duplicate(true)
	bot_preset_id = str(preset_info.get("preset_id", bot_preset_id))
	bot_deck_data = p2_custom_deck if p2_custom_deck != null else BotPresetDecksScript.build_deck_data(bot_preset_id)
	bot_ai = BotAIScript.new(bot_difficulty, str(preset_info.get("archetype", "control")))


func configure_effect_manager() -> void:
	effect_manager = EffectManager.new()
	effect_manager.game_board = game_board
	effect_manager.card_manager = card_manager
	effect_manager.zone_manager.ap_changed_handler = Callable(self, "on_effect_ap_changed")
	effect_manager.zone_manager.hand_card_cost_changed_handler = Callable(self, "on_hand_card_cost_changed")
	effect_manager.split_damage_step_handler = Callable(self, "on_effect_split_damage_step")
	effect_manager.force_attack_step_handler = Callable(self, "on_effect_force_attack_step")
	effect_manager.live_draw_handler = Callable(self, "on_effect_live_draw")
	effect_manager.live_add_to_hand_handler = Callable(self, "on_effect_live_add_to_hand")
	effect_manager.live_add_to_deck_handler = Callable(self, "on_effect_live_add_to_deck")
	effect_manager.live_summon_from_deck_handler = Callable(self, "on_effect_live_summon_from_deck")
	effect_manager.summon_handler = Callable(self, "on_effect_summon_unit")
	effect_manager.status_system.set_lp_queue(1, StatusSystem.NEGATIVE_STATUSES)
	effect_manager.status_system.set_lp_queue(2, StatusSystem.NEGATIVE_STATUSES)


func shutdown() -> void:
	if is_recording_telemetry() and telemetry_recorder.events.size() > 0:
		finalize_and_upload_telemetry(-1, "abandoned")
	match_session_token += 1
	bot_turn_in_progress = false
	current_game_phase = GamePhase.GAME_OVER


func is_recording_telemetry() -> bool:
	return telemetry_recorder != null and telemetry_recorder.is_active and not telemetry_recorder.is_finalized


func finalize_and_upload_telemetry(winner_id: int, reason: String) -> void:
	if not is_recording_telemetry():
		return
	var recorded_match_id: String = telemetry_recorder.match_id
	var serialized_json: String = telemetry_recorder.finalize_match(self, winner_id, reason)
	if serialized_json.is_empty():
		return
	last_telemetry_match_id = recorded_match_id
	last_telemetry_json = serialized_json
	if not telemetry_auto_upload:
		return
	var connection_mgr: Node = get_node_or_null("/root/ConnectionManager")
	if connection_mgr != null and connection_mgr.has_method("submit_bot_match_telemetry"):
		connection_mgr.call("submit_bot_match_telemetry", recorded_match_id, serialized_json)
	else:
		MatchTelemetryRecorderScript.queue_telemetry_locally(recorded_match_id, serialized_json)


func start_new_match() -> void:
	build_subsystems()
	match_session_token += 1
	bot_turn_in_progress = false
	client_initial_hand_sent = false
	current_game_phase = GamePhase.MULLIGAN
	current_player_id = 0
	game_round = 0
	winner_player_id = -1
	game_over_reason = ""
	emperor_skill_used = {1: false, 2: false}
	emperor_skill_cast_count = {1: 0, 2: 0}
	last_telemetry_json = ""
	last_telemetry_match_id = ""
	telemetry_recorder = null

	clear_board_and_cards()
	configure_effect_manager()

	reset_player_object(player1, 1)
	reset_player_object(player2, 2)

	build_player_deck(1, player1_deck_data)
	build_player_deck(2, bot_deck_data)

	if telemetry_enabled or not is_headless_simulation:
		var player_name_value: String = "Player"
		var room_code_value: String = "offline"
		var connection_mgr: Node = get_node_or_null("/root/ConnectionManager")
		if connection_mgr != null:
			player_name_value = str(connection_mgr.get("player_name"))
			var bot_lobby_code: String = str(connection_mgr.get("server_bot_lobby_code"))
			if not bot_lobby_code.is_empty():
				room_code_value = bot_lobby_code
			elif not str(connection_mgr.get("current_room_code")).is_empty():
				room_code_value = str(connection_mgr.get("current_room_code"))
		var preset_metadata: Dictionary = resolved_bot_preset_info
		if preset_metadata.is_empty():
			preset_metadata = BotPresetDecksScript.get_preset_by_id(bot_preset_id)
		telemetry_recorder = MatchTelemetryRecorderScript.new()
		telemetry_recorder.begin_match(
			player_name_value,
			room_code_value,
			preset_metadata,
			bot_difficulty,
			resolved_player1_deck_data,
			resolved_player2_deck_data
		)

	initiate_mulligan_for_player(1)
	initiate_mulligan_for_player(2)

	# Bot resolves its mulligan immediately using BotAI!
	if not is_headless_simulation:
		resolve_bot_mulligan(bot_player_id)


func reset_player_object(player_obj: Player, p_id: int) -> void:
	player_obj.player_id = p_id
	player_obj.max_ap = 0
	player_obj.current_ap = 0
	player_obj.emperor_on_board = false
	player_obj.setup_complete = false
	player_obj.extra_draw_cost = 2
	player_obj.has_used_extra_draw = false
	player_obj.turns_since_empty_deck = 0
	player_obj.deck_cards.clear()
	player_obj.hand_cards.clear()
	player_obj.mulligan_cards.clear()
	player_obj.emperor_card_node = null


func clear_board_and_cards() -> void:
	if is_instance_valid(card_manager):
		card_manager.emperor_position = [null, null]
		for child in card_manager.get_children():
			if child is BaseCard:
				child.queue_free()
	if is_instance_valid(game_board):
		for column_array in game_board.board_slots:
			for slot_node in column_array:
				if is_instance_valid(slot_node):
					slot_node.is_occupied = false
					slot_node.card_in_slot = null
					slot_node.snare_in_slot = null


func get_player_by_id(player_id: int) -> Player:
	if player_id == 1:
		return player1
	if player_id == 2:
		return player2
	return null


func get_current_player() -> Player:
	return get_player_by_id(current_player_id)


func load_card_template_clone(card_id: String) -> CardData:
	if card_template_cache.has(card_id):
		var cached_template := card_template_cache[card_id] as CardData
		if cached_template != null:
			return cached_template.clone_for_match()
	var card_template := CardDatabase.get_card_resource(card_id) as CardData
	if card_template != null:
		card_template_cache[card_id] = card_template
		return card_template.clone_for_match()
	var catalog_template := CardCatalog.find_card_template(card_id)
	if catalog_template != null:
		card_template_cache[card_id] = catalog_template
		return catalog_template.clone_for_match()
	return null


func build_player_deck(player_id: int, chosen_deck_input: DeckData) -> void:
	var player_obj := get_player_by_id(player_id)
	var chosen_deck: DeckData = chosen_deck_input
	if chosen_deck == null or not bool(DeckValidator.validate_deck(chosen_deck).get("valid", false)):
		chosen_deck = DeckValidator.create_starter_veda_deck() if player_id == 1 else BotPresetDecksScript.build_deck_data(bot_preset_id)
	if player_id == 1:
		resolved_player1_deck_data = chosen_deck
	else:
		resolved_player2_deck_data = chosen_deck

	effect_manager.status_system.set_lp_queue(player_id, DeckData.sanitize_curse_queue(chosen_deck.curse_queue))

	for card_index in range(chosen_deck.card_ids.size()):
		var card_key: String = chosen_deck.card_ids[card_index]
		var card_res := load_card_template_clone(card_key)
		var unique_name := "P_%d_%s_%d" % [player_id, card_key.replace(" ", "_"), card_index]
		var card_node := LocalMatchEntitiesScript.create_headless_card(unique_name, card_res, player_id)
		if card_res == null:
			var legacy_data: Dictionary = CardDatabase.get_card_data(card_key)
			card_node.initialize_card_from_database(card_key, legacy_data)
			card_node.is_player_card = (player_id == 1)
		card_manager.add_child(card_node)
		player_obj.deck_cards.append(card_node)

	player_obj.deck_cards.shuffle()

	var emp_key: String = chosen_deck.emperor_id
	var emp_res := load_card_template_clone(emp_key)
	var emp_name := "P_%d_%s" % [player_id, emp_key.replace(" ", "_")]
	var emp_node := LocalMatchEntitiesScript.create_headless_card(emp_name, emp_res, player_id)
	if emp_res == null:
		var legacy_emp: Dictionary = CardDatabase.get_card_data(emp_key)
		emp_node.initialize_card_from_database(emp_key, legacy_emp)
		emp_node.is_player_card = (player_id == 1)
	card_manager.add_child(emp_node)
	player_obj.emperor_card_node = emp_node


func initiate_mulligan_for_player(player_id: int) -> void:
	var player_obj := get_player_by_id(player_id)
	var mulligan_nodes: Array[BaseCard] = []
	for _i in range(INITIAL_MULLIGAN_CARDS_DRAWN):
		var drawn := pop_top_deck_card(player_id, false)
		if is_instance_valid(drawn):
			mulligan_nodes.append(drawn)
			player_obj.mulligan_cards.append(drawn)

	if is_recording_telemetry():
		telemetry_recorder.record_mulligan_offered(player_id, mulligan_nodes)

	if player_id == 1 and emit_to_network_interface:
		var card_data_array: Array = []
		for card in mulligan_nodes:
			card_data_array.append({"key": card.get_database_key(), "name": card.name})
		NetworkInterface.emit_signal("mulligan_options_received", card_data_array)


func resolve_bot_mulligan(target_bot_id: int, custom_ai: BotAIScript = null) -> void:
	var ai_to_use: BotAIScript = custom_ai if custom_ai != null else bot_ai
	var player_obj := get_player_by_id(target_bot_id)
	if player_obj == null or ai_to_use == null:
		return
	var returns := ai_to_use.choose_mulligan_returns(player_obj.mulligan_cards)
	execute_mulligan_resolution(target_bot_id, returns)


func execute_mulligan_resolution(player_id: int, returned_card_names: Array) -> void:
	var player_obj := get_player_by_id(player_id)
	if player_obj == null or player_obj.setup_complete:
		return
	var floating_cards := player_obj.mulligan_cards.duplicate()
	var kept: Array[BaseCard] = []
	var returned: Array[BaseCard] = []
	for card in floating_cards:
		if card.name in returned_card_names:
			returned.append(card)
		else:
			kept.append(card)
	player_obj.mulligan_cards.clear()

	for card in returned:
		player_obj.deck_cards.append(card)
	if not returned.is_empty():
		player_obj.deck_cards.shuffle()

	for card in kept:
		player_obj.hand_cards.append(card)
		connect_card_signals(card)

	for _i in range(returned.size()):
		var replacement := pop_top_deck_card(player_id)
		if is_instance_valid(replacement):
			player_obj.hand_cards.append(replacement)
			connect_card_signals(replacement)

	if is_instance_valid(player_obj.emperor_card_node):
		player_obj.hand_cards.append(player_obj.emperor_card_node)
		connect_card_signals(player_obj.emperor_card_node)

	if is_recording_telemetry():
		telemetry_recorder.record_mulligan_resolved(player_id, kept, returned, player_obj.hand_cards)

	player_obj.setup_complete = true
	check_start_game_conditions()


func grant_belief_crystal_to_player(player_id: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player == null:
		return
	var crystal_res := load_card_template_clone("Belief Crystal")
	var crystal_name := "P_%d_Belief_Crystal" % player_id
	var crystal_card := LocalMatchEntitiesScript.create_headless_card(crystal_name, crystal_res, player_id)
	if crystal_res == null:
		var legacy_crystal: Dictionary = CardDatabase.get_card_data("BeliefCrystal")
		crystal_card.initialize_card_from_database("BeliefCrystal", legacy_crystal)
		crystal_card.is_player_card = (player_id == 1)
	card_manager.add_child(crystal_card)
	target_player.hand_cards.append(crystal_card)
	connect_card_signals(crystal_card)


func check_start_game_conditions(forced_starting_player: int = 0) -> void:
	if not (player1.setup_complete and player2.setup_complete):
		return
	var starting_player: int = forced_starting_player if (forced_starting_player == 1 or forced_starting_player == 2) else ((randi() % 2) + 1)
	var second_player: int = 2 if starting_player == 1 else 1
	grant_belief_crystal_to_player(second_player)

	if is_recording_telemetry():
		telemetry_recorder.record_match_started(self, starting_player)

	if emit_to_network_interface:
		NetworkInterface.emit_signal("game_started")

	start_turn(starting_player)


func handle_initial_hand_request() -> void:
	var my_cards_data: Array = []
	for card in player1.hand_cards:
		if is_instance_valid(card):
			my_cards_data.append({"key": card.get_database_key(), "name": card.name})
	var enemy_hand_count: int = player2.hand_cards.size()
	client_initial_hand_sent = true
	if emit_to_network_interface:
		NetworkInterface.emit_signal("initial_state_received", my_cards_data, enemy_hand_count)


# ---------------------------------------------------------------------------
# TURN LOOP & BOT TURN DRIVER
# ---------------------------------------------------------------------------

func start_turn(player_id: int) -> void:
	if current_game_phase == GamePhase.GAME_OVER:
		return
	var token_at_start: int = match_session_token
	var active_player := get_player_by_id(player_id)
	if active_player == null:
		return

	var is_first_turn_of_match: bool = (game_round == 0)
	if player_id == 1 or game_round == 0:
		game_round += 1

	if active_player.max_ap < OVERALL_MAX_AP:
		active_player.max_ap += 1
	active_player.current_ap = active_player.max_ap
	active_player.has_used_extra_draw = false

	reset_board_actions_for_player(player_id)
	current_player_id = player_id
	current_game_phase = GamePhase.PLAYER_TURN if player_id == 1 else GamePhase.OPPONENT_TURN
	emperor_skill_used[player_id] = false

	effect_manager.game_board = game_board
	effect_manager.zone_manager.player_ap[1] = player1.current_ap
	effect_manager.zone_manager.player_ap[2] = player2.current_ap
	effect_manager.on_turn_start(player_id)
	cleanup_lethal_board_units()
	broadcast_game_state()
	broadcast_board_units_sync()
	check_for_game_over()
	if current_game_phase == GamePhase.GAME_OVER:
		return

	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "turn_start", player_id, {
			"ap": active_player.current_ap,
			"max_ap": active_player.max_ap,
		})

	if not is_headless_simulation:
		if is_first_turn_of_match:
			# Wait cleanly until Client finishes coin flip & spawns initial hands so Bot Turn 1 never races EnemyHand!
			var wait_elapsed: float = 0.0
			while not client_initial_hand_sent and wait_elapsed < 8.0:
				if token_at_start != match_session_token or current_game_phase == GamePhase.GAME_OVER or not is_inside_tree():
					return
				await get_tree().create_timer(0.1).timeout
				wait_elapsed += 0.1
			if is_inside_tree():
				await get_tree().create_timer(0.7).timeout
		else:
			if is_inside_tree():
				await get_tree().create_timer(0.85).timeout
		if token_at_start != match_session_token or current_game_phase == GamePhase.GAME_OVER:
			return

	# Check deck-out fatigue
	if active_player.deck_cards.is_empty():
		active_player.turns_since_empty_deck += 1
		if active_player.turns_since_empty_deck >= 3:
			var winner := 2 if player_id == 1 else 1
			trigger_game_over(winner, "deck_out")
			return
	else:
		active_player.turns_since_empty_deck = 0

	perform_standard_draw(player_id)
	broadcast_game_state()

	if not is_headless_simulation and player_id == bot_player_id:
		run_bot_turn_async(bot_player_id, token_at_start)


func get_bot_post_action_delay(chosen_action: Dictionary) -> float:
	var action_type: String = str(chosen_action.get("type", ""))
	var card_key: String = str(chosen_action.get("card_key", ""))
	match action_type:
		"cast_spell":
			return 1.65
		"attack":
			return 1.45
		"play_card":
			if bool(chosen_action.get("is_face_down", false)):
				return 0.90
			if card_key in ["Kuvalayapida", "Daitya", "Heros", "Vodnik", "Befana", "Ereshkigal", "Shiva", "Sappo Feruso", "Dice", "Carvaka", "Erge", "Dimme", "Nintu", "Lamastu", "Ljubi", "Tawiskala", "Elel", "Satan", "Puadotaci", "Alaksmi"]:
				return 1.65
			return 1.30
		"flip":
			return 1.35
		"emperor_skill":
			return 1.30
		"move":
			return 0.85
		"extra_draw":
			return 0.90
	return bot_action_delay_seconds


func run_bot_turn_async(target_bot_id: int, session_token: int) -> void:
	if bot_turn_in_progress or bot_ai == null:
		return
	bot_turn_in_progress = true
	var action_count: int = 0
	var next_delay_sec: float = 0.95

	while action_count < MAX_BOT_ACTIONS_PER_TURN:
		if session_token != match_session_token or current_game_phase == GamePhase.GAME_OVER or current_player_id != target_bot_id:
			bot_turn_in_progress = false
			return
		if is_inside_tree():
			await get_tree().create_timer(next_delay_sec).timeout
		if session_token != match_session_token or current_game_phase == GamePhase.GAME_OVER or current_player_id != target_bot_id:
			bot_turn_in_progress = false
			return

		var chosen_action: Dictionary = bot_ai.choose_next_action(self, target_bot_id)
		var action_type: String = str(chosen_action.get("type", "end_turn"))
		if action_type == "end_turn":
			break

		var executed: bool = execute_bot_action(target_bot_id, chosen_action)
		action_count += 1
		if not executed:
			break
		next_delay_sec = get_bot_post_action_delay(chosen_action)

	bot_turn_in_progress = false
	if session_token == match_session_token and current_game_phase != GamePhase.GAME_OVER and current_player_id == target_bot_id:
		if is_inside_tree():
			var end_wait: float = maxf(0.65, next_delay_sec * 0.6) if action_count > 0 else 0.65
			await get_tree().create_timer(end_wait).timeout
		if session_token == match_session_token and current_game_phase != GamePhase.GAME_OVER and current_player_id == target_bot_id:
			execute_end_turn(target_bot_id)


func run_bot_turn_sync(target_bot_id: int, ai_override: BotAIScript = null) -> Array[Dictionary]:
	var ai_to_use: BotAIScript = ai_override if ai_override != null else bot_ai
	var action_log: Array[Dictionary] = []
	if ai_to_use == null:
		return action_log

	var action_count: int = 0
	while action_count < MAX_BOT_ACTIONS_PER_TURN:
		if current_game_phase == GamePhase.GAME_OVER or current_player_id != target_bot_id:
			break
		var chosen_action: Dictionary = ai_to_use.choose_next_action(self, target_bot_id)
		var action_type: String = str(chosen_action.get("type", "end_turn"))
		if action_type == "end_turn":
			break
		var executed: bool = execute_bot_action(target_bot_id, chosen_action)
		action_log.append(chosen_action)
		action_count += 1
		if not executed:
			break

	if current_game_phase != GamePhase.GAME_OVER and current_player_id == target_bot_id:
		execute_end_turn(target_bot_id)
	return action_log


func execute_bot_action(target_bot_id: int, action: Dictionary) -> bool:
	var action_type: String = str(action.get("type", ""))
	match action_type:
		"play_card":
			return handle_play_card_request(
				target_bot_id,
				str(action.get("card_key", "")),
				StringName(str(action.get("slot_name", ""))),
				bool(action.get("is_face_down", false)),
				action.get("target_card_names", [])
			)
		"cast_spell":
			return handle_cast_spell_request(
				target_bot_id,
				str(action.get("card_name", "")),
				action.get("target_card_names", [])
			)
		"emperor_skill":
			return handle_emperor_skill_request(target_bot_id, action.get("target_card_names", []))
		"flip":
			return handle_flip_request(target_bot_id, str(action.get("card_name", "")), action.get("target_card_names", []))
		"attack":
			return handle_attack_request(target_bot_id, str(action.get("attacker_name", "")), str(action.get("defender_name", "")))
		"move":
			return handle_move_request(target_bot_id, str(action.get("card_name", "")), StringName(str(action.get("slot_name", ""))))
		"extra_draw":
			return execute_extra_draw(target_bot_id)
	return false


func execute_end_turn(requesting_player_id: int) -> void:
	if current_game_phase == GamePhase.GAME_OVER or requesting_player_id != current_player_id:
		return
	var player_obj := get_player_by_id(requesting_player_id)
	if player_obj == null or not player_obj.emperor_on_board:
		return

	effect_manager.on_turn_end(requesting_player_id)
	cleanup_lethal_board_units()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "end_turn", requesting_player_id, {})
	check_for_game_over()
	if current_game_phase == GamePhase.GAME_OVER:
		return

	var next_player_id := 2 if requesting_player_id == 1 else 1
	start_turn(next_player_id)


func reset_board_actions_for_player(player_id: int) -> void:
	for child in card_manager.get_children():
		if not is_instance_valid(child) or not (child is BaseCard):
			continue
		var card := child as BaseCard
		if card.card_is_in_slot == null:
			continue
		if card.get_owner_player_id() == player_id:
			card.reset_action()
	card_manager.board_state.precompute_all_movement_maps()


func pop_top_deck_card(player_id: int, allow_first_turn_restricted: bool = true) -> BaseCard:
	var player_obj := get_player_by_id(player_id)
	if player_obj == null or player_obj.deck_cards.is_empty():
		return null
	var enforce_first_turn_rule := (not allow_first_turn_restricted) or (current_game_phase == GamePhase.MULLIGAN) or (player_obj.max_ap <= 1)
	if enforce_first_turn_rule:
		for idx in range(player_obj.deck_cards.size()):
			var candidate := player_obj.deck_cards[idx] as BaseCard
			if is_instance_valid(candidate) and (candidate.card_data == null or not candidate.card_data.cannot_draw_first_turn):
				return player_obj.deck_cards.pop_at(idx) as BaseCard
	return player_obj.deck_cards.pop_front() as BaseCard


func find_auto_play_slot_for_player(player_id: int) -> Variant:
	if card_manager == null or card_manager.game_board_reference == null:
		return null
	var board_ref: Variant = card_manager.game_board_reference
	var preferred_slots: Array = []
	var fallback_slots: Array = []
	var emp_slot: Variant = card_manager.get_emperor_slot(player_id)
	for col in board_ref.board_slots:
		for slot in col:
			if not is_instance_valid(slot) or slot.is_occupied:
				continue
			fallback_slots.append(slot)
			if is_instance_valid(emp_slot) and card_manager.placement.calculate_manhattan_distance(emp_slot, slot) <= GameConstantsScript.HERO_PLACEMENT_FROM_EMPEROR:
				preferred_slots.append(slot)
	if not preferred_slots.is_empty():
		return preferred_slots[randi() % preferred_slots.size()]
	if not fallback_slots.is_empty():
		return fallback_slots[randi() % fallback_slots.size()]
	return null


func handle_on_drawn_card(drawn_card: BaseCard, player_id: int) -> void:
	if not is_instance_valid(drawn_card) or drawn_card.card_data == null or effect_manager == null:
		return
	var player_obj := get_player_by_id(player_id)
	if player_obj == null:
		return
	var has_on_drawn: bool = effect_manager.has_trigger_effects(drawn_card.card_data, GameConstantsScript.EffectTrigger.ON_DRAWN)
	var auto_play: bool = drawn_card.card_data.auto_play_on_draw and player_obj.max_ap >= drawn_card.card_data.ap_cost
	if not has_on_drawn and not auto_play:
		return
	var entered_board: bool = false
	if auto_play:
		var target_slot: Variant = find_auto_play_slot_for_player(player_id)
		if is_instance_valid(target_slot):
			player_obj.hand_cards.erase(drawn_card)
			target_slot.is_occupied = true
			target_slot.card_in_slot = drawn_card
			drawn_card.card_is_in_slot = target_slot
			drawn_card.is_face_down = false
			drawn_card.use_action(BaseCard.ActionType.ENTER, GameConstantsScript.TriggerSource.GAME_RULE)
			effect_manager.register_unit(drawn_card)
			effect_manager.apply_innate_statuses(drawn_card)
			emit_unit_placed_to_client(drawn_card)
			entered_board = true
			effect_manager.trigger_card_effects(drawn_card, GameConstantsScript.EffectTrigger.ON_ENTER)
	if has_on_drawn:
		effect_manager.trigger_card_effects(drawn_card, GameConstantsScript.EffectTrigger.ON_DRAWN)
	if not entered_board and not has_on_drawn:
		return
	cleanup_lethal_board_units()
	if is_instance_valid(card_manager) and card_manager.board_state != null:
		card_manager.board_state.precompute_all_movement_maps()
	broadcast_game_state()
	broadcast_board_units_sync()
	check_for_game_over()


func perform_standard_draw(player_id: int) -> void:
	var player_obj := get_player_by_id(player_id)
	if player_obj == null or player_obj.hand_cards.size() >= 10 or player_obj.deck_cards.is_empty():
		return
	var new_card := pop_top_deck_card(player_id)
	if is_instance_valid(new_card):
		player_obj.hand_cards.append(new_card)
		connect_card_signals(new_card)
		emit_card_drawn_to_client(new_card, player_id)
		if is_recording_telemetry():
			telemetry_recorder.record_event(self, "draw", player_id, {
				"source": "turn_draw",
				"card": new_card.get_database_key(),
			})
		handle_on_drawn_card(new_card, player_id)


# ---------------------------------------------------------------------------
# AUTHORITATIVE ACTION HANDLERS (CALLED BY HUMAN PLAYER VIA NETWORKINTERFACE & BY BOT)
# ---------------------------------------------------------------------------

func handle_placement_validation_request(player_num: int, card_key: String, slot_name: StringName) -> void:
	var player_obj := get_player_by_id(player_num)
	var card_to_check: BaseCard = null
	if player_obj != null:
		for card in player_obj.hand_cards:
			if is_instance_valid(card) and card.get_database_key() == card_key:
				card_to_check = card
				break
	var target_slot := game_board.get_slot_by_name(slot_name)
	var result_code: int = GameConstantsScript.PlacementReply.CARD_NOT_FOUND
	if is_instance_valid(card_to_check) and is_instance_valid(target_slot):
		if current_player_id == player_num:
			result_code = action_validator.validate_play_card(player_obj, card_to_check, target_slot)
		else:
			result_code = GameConstantsScript.PlacementReply.NOT_YOUR_TURN
	if emit_to_network_interface and player_num == 1:
		NetworkInterface.call_deferred("emit_signal", "placement_validation_result", result_code)


func handle_play_card_request(player_id: int, card_key: String, slot_name: StringName, is_face_down: bool, target_card_names: Array = []) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		return false
	var player_obj := get_player_by_id(player_id)
	var card_to_play: BaseCard = null
	for card in player_obj.hand_cards:
		if is_instance_valid(card) and card.get_database_key() == card_key:
			card_to_play = card
			break
	if not is_instance_valid(card_to_play):
		return false
	var target_slot := game_board.get_slot_by_name(slot_name)
	if not is_instance_valid(target_slot):
		return false
	if action_validator.validate_play_card(player_obj, card_to_play, target_slot, is_face_down) != GameConstantsScript.PlacementReply.SUCCESS:
		return false

	var effective_cost: int = effect_manager.get_effective_card_cost(player_id, card_to_play.card_data, card_to_play.current_cost)
	player_obj.current_ap = maxi(0, player_obj.current_ap - effective_cost)
	player_obj.hand_cards.erase(card_to_play)

	# Artifact Equip Flow
	if card_to_play.card_type_enum == GameConstantsScript.CardType.ARTIFACT:
		var equip_target: BaseCard = target_slot.card_in_slot if is_instance_valid(target_slot.card_in_slot) else null
		if is_instance_valid(equip_target) and card_to_play.card_data != null:
			effect_manager.game_board = game_board
			var artifact_template: ArtifactData = card_to_play.card_data.artifact_data
			if artifact_template == null:
				artifact_template = ArtifactData.new()
				artifact_template.artifact_name = card_to_play.card_data.display_name if not card_to_play.card_data.display_name.is_empty() else card_to_play.card_data.id
				artifact_template.bonus_attack = card_to_play.card_data.attack
				artifact_template.bonus_health = card_to_play.card_data.health
				artifact_template.allowed_target_type = GameConstantsScript.TargetType.EMPEROR if card_to_play.card_data.emperor_only else GameConstantsScript.TargetType.ANY_UNIT
			effect_manager.zone_manager.player_ap[player_id] = player_obj.current_ap
			effect_manager.equip_artifact(equip_target, artifact_template, card_to_play.card_data.innate_statuses)
		emit_spell_cast_to_client(player_id, card_to_play, [str(equip_target.name)] if is_instance_valid(equip_target) else [])
		var equip_target_key: String = equip_target.get_database_key() if is_instance_valid(equip_target) else ""
		card_to_play.queue_free()
		broadcast_game_state()
		broadcast_board_units_sync()
		if is_recording_telemetry():
			telemetry_recorder.record_event(self, "equip_artifact", player_id, {
				"card": card_key,
				"slot": str(slot_name),
				"target_card": equip_target_key,
				"ap_spent": effective_cost,
			})
		check_for_game_over()
		return true

	if card_to_play.is_emperor_card:
		player_obj.emperor_on_board = true
		card_manager.emperor_position[player_id - 1] = target_slot
		emperor_skill_used[player_id] = true

	if card_to_play.card_flipped.is_connected(on_any_card_flipped):
		card_to_play.card_flipped.disconnect(on_any_card_flipped)
	card_to_play.is_face_down = is_face_down
	card_to_play.is_entering_board_face_down = is_face_down
	if not card_to_play.card_flipped.is_connected(on_any_card_flipped):
		card_to_play.card_flipped.connect(on_any_card_flipped)

	if card_to_play.card_type_enum == GameConstantsScript.CardType.PLOY and card_to_play.get_current_card_data_dict().get("subtype") == "Snare":
		target_slot.snare_in_slot = card_to_play
		card_to_play.position = target_slot.position
		card_to_play.card_is_in_slot = target_slot
	else:
		card_manager.movement.place_card_in_slot(card_to_play, target_slot)

	card_to_play.state_machine.transition_to(
		card_to_play.state_machine.State.ON_BOARD_ENTER,
		{"trigger_source": GameConstantsScript.TriggerSource.PLAYER_CHOICE}
	)
	connect_card_signals(card_to_play)
	effect_manager.game_board = game_board
	effect_manager.register_unit(card_to_play)
	emit_unit_placed_to_client(card_to_play)

	var play_target_keys: Array[String] = []
	if not is_face_down:
		var resolved_targets: Array = []
		for target_name in target_card_names:
			var found_target := card_manager.find_card_by_name(str(target_name))
			if is_instance_valid(found_target) and is_instance_valid(found_target.card_is_in_slot) and not resolved_targets.has(found_target):
				resolved_targets.append(found_target)
		if resolved_targets.is_empty():
			var enter_info: Dictionary = effect_manager.get_card_enter_targeting_info(card_to_play, player_id)
			var enter_cands: Array = enter_info.get("candidates", [])
			if str(enter_info.get("mode", "none")) != "none" and enter_cands.size() == 1:
				resolved_targets.append(enter_cands[0])
		for resolved_target_node in resolved_targets:
			if is_instance_valid(resolved_target_node) and resolved_target_node is BaseCard:
				play_target_keys.append((resolved_target_node as BaseCard).get_database_key())
		var primary_target: BaseCard = resolved_targets[0] as BaseCard if not resolved_targets.is_empty() else null
		effect_manager.resolve_card_entry_or_flip(card_to_play, true, GameConstantsScript.TriggerSource.PLAYER_CHOICE, primary_target, false, resolved_targets)
		if is_instance_valid(card_to_play):
			effect_manager.status_system.apply_charge_if_eligible(card_to_play, GameConstantsScript.TriggerSource.PLAYER_CHOICE)

	cleanup_lethal_board_units()
	broadcast_game_state()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "play_card", player_id, {
			"card": card_key,
			"slot": str(slot_name),
			"face_down": is_face_down,
			"ap_spent": effective_cost,
			"targets": play_target_keys,
		})
	check_for_game_over()
	return true


func handle_cast_spell_request(player_id: int, card_name: String, target_card_names: Array = []) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		if emit_to_network_interface and player_id == 1:
			NetworkInterface.emit_signal("placement_validation_result", GameConstantsScript.PlacementReply.NOT_YOUR_TURN)
		return false
	var player_obj := get_player_by_id(player_id)
	var card_to_cast: BaseCard = null
	for hand_card in player_obj.hand_cards:
		if is_instance_valid(hand_card) and hand_card.name == card_name:
			card_to_cast = hand_card
			break
	if card_to_cast == null:
		for hand_card in player_obj.hand_cards:
			if is_instance_valid(hand_card) and hand_card.get_database_key() == card_name:
				card_to_cast = hand_card
				break
	if card_to_cast == null:
		return false

	var validation_code: int = action_validator.validate_cast_spell(player_obj, card_to_cast)
	if validation_code != GameConstantsScript.PlacementReply.SUCCESS:
		if emit_to_network_interface and player_id == 1:
			NetworkInterface.emit_signal("placement_validation_result", validation_code)
		return false

	var target_nodes: Array = []
	for target_item in target_card_names:
		var target_str := str(target_item)
		if target_str.is_empty():
			continue
		var resolved := card_manager.find_card_by_name(target_str)
		if is_instance_valid(resolved) and not target_nodes.has(resolved):
			target_nodes.append(resolved)

	effect_manager.game_board = game_board
	if card_to_cast.card_data != null:
		var targeting_info: Dictionary = effect_manager.get_spell_targeting_info(card_to_cast.card_data, player_id)
		var mode: String = str(targeting_info.get("mode", "none"))
		var valid_cands: Array = targeting_info.get("candidates", [])
		if mode != "none" and not valid_cands.is_empty():
			var filtered: Array = []
			for chosen in target_nodes:
				if valid_cands.has(chosen):
					filtered.append(chosen)
			if filtered.is_empty():
				if emit_to_network_interface and player_id == 1:
					NetworkInterface.emit_signal("placement_validation_result", GameConstantsScript.PlacementReply.INVALID_POSITION)
				return false
			target_nodes = filtered

	var spell_cost: int = effect_manager.get_effective_card_cost(player_id, card_to_cast.card_data, card_to_cast.current_cost)
	if player_obj.current_ap < spell_cost:
		return false
	player_obj.current_ap = maxi(0, player_obj.current_ap - spell_cost)
	effect_manager.zone_manager.consume_next_spell_cost_delta(player_id)
	effect_manager.zone_manager.player_ap[player_id] = player_obj.current_ap
	player_obj.hand_cards.erase(card_to_cast)

	var cast_card_key: String = card_to_cast.get_database_key()
	var spell_target_keys: Array[String] = []
	for target_node_entry in target_nodes:
		if is_instance_valid(target_node_entry) and target_node_entry is BaseCard:
			spell_target_keys.append((target_node_entry as BaseCard).get_database_key())

	emit_spell_cast_to_client(player_id, card_to_cast, target_card_names)
	var primary_target: BaseCard = target_nodes[0] as BaseCard if not target_nodes.is_empty() else null
	if card_to_cast.card_data != null:
		effect_manager.trigger_spell_activation(card_to_cast.card_data, player_id, primary_target, target_nodes)

	card_to_cast.queue_free()

	cleanup_lethal_board_units()
	broadcast_game_state()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "cast_spell", player_id, {
			"card": cast_card_key,
			"ap_spent": spell_cost,
			"targets": spell_target_keys,
		})
	check_for_game_over()
	return true


func handle_emperor_skill_request(player_id: int, target_card_names: Array = []) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		return false
	if bool(emperor_skill_used.get(player_id, false)):
		return false
	var player_obj := get_player_by_id(player_id)
	var emperor_unit: BaseCard = null
	for child in card_manager.get_children():
		if child is BaseCard and is_instance_valid(child.card_is_in_slot):
			var cand := child as BaseCard
			if cand.is_emperor_card and cand.get_owner_player_id() == player_id:
				emperor_unit = cand
				break
	if not is_instance_valid(emperor_unit) or emperor_unit.card_data == null:
		return false
	if not emperor_unit.card_data.has_active_emperor_skill():
		return false
	if not effect_manager.status_system.can_use_emperor_skill(emperor_unit):
		return false
	if not emperor_unit.can_perform_action(BaseCard.ActionType.ATTACK):
		return false

	var skill_cost: int = emperor_unit.card_data.get_emperor_skill_ap_cost()
	if player_obj.current_ap < skill_cost:
		return false

	effect_manager.game_board = game_board
	var targeting_info: Dictionary = effect_manager.get_emperor_skill_targeting_info(emperor_unit, player_id)
	var mode: String = str(targeting_info.get("mode", "none"))
	var valid_cands: Array = targeting_info.get("candidates", [])
	var resolved_targets: Array = []
	if mode == "slot":
		for target_slot_name in target_card_names:
			var slot_node = game_board.get_slot_by_name(StringName(str(target_slot_name)))
			if is_instance_valid(slot_node) and not resolved_targets.has(slot_node):
				resolved_targets.append(slot_node)
	else:
		for target_name in target_card_names:
			var node := card_manager.find_card_by_name(str(target_name))
			if is_instance_valid(node) and not resolved_targets.has(node):
				resolved_targets.append(node)

	if mode != "none":
		if valid_cands.is_empty():
			return false
		var filtered: Array = []
		for chosen in resolved_targets:
			if valid_cands.has(chosen):
				filtered.append(chosen)
		if filtered.is_empty():
			return false
		resolved_targets = filtered

	player_obj.current_ap = maxi(0, player_obj.current_ap - skill_cost)
	effect_manager.zone_manager.player_ap[player_id] = player_obj.current_ap
	emperor_skill_used[player_id] = true
	emperor_skill_cast_count[player_id] = int(emperor_skill_cast_count.get(player_id, 0)) + 1
	emperor_unit.use_action(BaseCard.ActionType.ATTACK, GameConstantsScript.TriggerSource.PLAYER_CHOICE)

	var emperor_key: String = emperor_unit.get_database_key()
	var skill_target_keys: Array[String] = []
	for skill_target_node in resolved_targets:
		if is_instance_valid(skill_target_node) and skill_target_node is BaseCard:
			skill_target_keys.append((skill_target_node as BaseCard).get_database_key())

	effect_manager.resolve_emperor_skill(emperor_unit, player_id, resolved_targets)
	cleanup_lethal_board_units()
	broadcast_game_state()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "emperor_skill", player_id, {
			"emperor": emperor_key,
			"ap_spent": skill_cost,
			"targets": skill_target_keys,
		})
	check_for_game_over()
	return true


func handle_flip_request(player_id: int, card_name: String, target_card_names: Array = []) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		return false
	var card_node := card_manager.find_card_by_name(card_name)
	if not is_instance_valid(card_node):
		return false
	var player_obj := get_player_by_id(player_id)
	if not action_validator.validate_flip(player_obj, card_node):
		return false

	var resolved_targets: Array = []
	for target_name in target_card_names:
		var found := card_manager.find_card_by_name(str(target_name))
		if is_instance_valid(found) and is_instance_valid(found.card_is_in_slot):
			resolved_targets.append(found)
	var primary_target: BaseCard = resolved_targets[0] if not resolved_targets.is_empty() else null

	var flipped_card_key: String = card_node.get_database_key()
	var flipped_slot_name: String = str(card_node.card_is_in_slot.data.slot_name) if (is_instance_valid(card_node.card_is_in_slot) and card_node.card_is_in_slot.data != null) else ""
	var flip_target_keys: Array[String] = []
	for flip_target_node in resolved_targets:
		if is_instance_valid(flip_target_node) and flip_target_node is BaseCard:
			flip_target_keys.append((flip_target_node as BaseCard).get_database_key())

	player_obj.current_ap = maxi(0, player_obj.current_ap - 1)
	if card_node.card_flipped.is_connected(on_any_card_flipped):
		card_node.card_flipped.disconnect(on_any_card_flipped)
	var first_flip_this_turn := not card_node.has_flipped_up_this_turn
	card_node.has_flipped_up_this_turn = true
	card_node.use_action(BaseCard.ActionType.FLIP, GameConstantsScript.TriggerSource.PLAYER_CHOICE)
	# Emit unit_flipped BEFORE resolving reactive/Battlecry effects so clients animate:
	# (1) flip-up complete -> (2) on-flip-up reactive effects -> (3) Battlecry / On-Faceup VFX & procs.
	card_node.is_face_down = false
	emit_unit_flipped_to_client(card_node)
	effect_manager.resolve_card_entry_or_flip(card_node, false, GameConstantsScript.TriggerSource.PLAYER_CHOICE, primary_target, false, resolved_targets)
	if is_instance_valid(card_node):
		if card_node.performed_action_type != BaseCard.ActionType.ATTACK:
			if not effect_manager.status_system.apply_charge_if_eligible(card_node, GameConstantsScript.TriggerSource.PLAYER_CHOICE):
				if first_flip_this_turn:
					card_node.has_attack_action_available = true
					if card_node.attacks_remaining <= 0:
						card_node.attacks_remaining = maxi(1, card_node.base_attacks_per_turn)
		if not card_node.card_flipped.is_connected(on_any_card_flipped):
			card_node.card_flipped.connect(on_any_card_flipped)

	cleanup_lethal_board_units()
	broadcast_game_state()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "flip", player_id, {
			"card": flipped_card_key,
			"slot": flipped_slot_name,
			"ap_spent": 1,
			"targets": flip_target_keys,
		})
	check_for_game_over()
	return true


func handle_move_request(player_id: int, card_name: String, slot_name: StringName) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		return false
	var card_node := card_manager.find_card_by_name(card_name)
	var target_slot := game_board.get_slot_by_name(slot_name)
	if not is_instance_valid(card_node) or not is_instance_valid(target_slot):
		return false
	if not action_validator.validate_move(get_player_by_id(player_id), card_node, target_slot):
		return false

	var moved_card_key: String = card_node.get_database_key()
	var from_slot_name: String = str(card_node.card_is_in_slot.data.slot_name) if (is_instance_valid(card_node.card_is_in_slot) and card_node.card_is_in_slot.data != null) else ""
	var is_swap_move: bool = false
	var swapped_card_key: String = ""

	if not target_slot.is_occupied:
		card_manager.movement.move_card_to_slot(card_node, target_slot)
		emit_unit_moved_to_client(card_node)
		if is_instance_valid(card_node.state_machine):
			card_node.state_machine.transition_to(card_node.state_machine.State.MOVING)
			if card_node.state_machine.get_current_state() == card_node.state_machine.State.MOVING:
				card_node.state_machine.transition_to(card_node.state_machine.State.ON_BOARD_IDLE)
		effect_manager.notify_unit_moved(card_node)
	elif target_slot.is_occupied and card_manager.placement.is_ally_card(card_node, target_slot.card_in_slot):
		var ally_unit := target_slot.card_in_slot as BaseCard
		if is_instance_valid(ally_unit) and ally_unit.can_perform_action(BaseCard.ActionType.MOVE):
			is_swap_move = true
			swapped_card_key = ally_unit.get_database_key()
			card_manager.movement.swap_card_positions(card_node, ally_unit)
			emit_unit_moved_to_client(card_node)
			emit_unit_moved_to_client(ally_unit)
			effect_manager.notify_unit_moved(card_node)
			effect_manager.notify_unit_moved(ally_unit)
		else:
			return false
	else:
		return false

	cleanup_lethal_board_units()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		var move_details: Dictionary = {
			"card": moved_card_key,
			"from_slot": from_slot_name,
			"to_slot": str(slot_name),
			"is_swap": is_swap_move,
		}
		if is_swap_move:
			move_details["swapped_card"] = swapped_card_key
		telemetry_recorder.record_event(self, "swap" if is_swap_move else "move", player_id, move_details)
	check_for_game_over()
	return true


func handle_attack_request(player_id: int, atk_name: String, def_name: String) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		return false
	var attacker := card_manager.find_card_by_name(atk_name)
	var defender := card_manager.find_card_by_name(def_name)
	if not is_instance_valid(attacker) or not is_instance_valid(defender):
		return false
	if not action_validator.validate_attack(get_player_by_id(player_id), attacker, defender):
		return false

	var attacker_key: String = attacker.get_database_key()
	var defender_key: String = defender.get_database_key()
	var attacker_slot_name: String = str(attacker.card_is_in_slot.data.slot_name) if (is_instance_valid(attacker.card_is_in_slot) and attacker.card_is_in_slot.data != null) else ""
	var defender_slot_name: String = str(defender.card_is_in_slot.data.slot_name) if (is_instance_valid(defender.card_is_in_slot) and defender.card_is_in_slot.data != null) else ""
	var defender_was_face_down: bool = defender.is_face_down

	var reveal_data: Dictionary = {}
	if defender.is_face_down:
		if defender.card_flipped.is_connected(on_any_card_flipped):
			defender.card_flipped.disconnect(on_any_card_flipped)
		effect_manager.resolve_card_entry_or_flip(defender, false, GameConstantsScript.TriggerSource.COMBAT_REVEAL)
		if is_instance_valid(defender) and not defender.card_flipped.is_connected(on_any_card_flipped):
			defender.card_flipped.connect(on_any_card_flipped)
		if is_instance_valid(defender):
			reveal_data = {
				"db_key": defender.db_key,
				"name": defender.name,
				"current_attack": defender.current_attack,
				"base_health": defender.base_health,
				"max_health": defender.max_health,
				"current_hp": defender.current_health,
				"atlasPath": defender.atlas_path_info,
				"atlasRegion": defender.atlas_region_info,
			}

	if is_instance_valid(defender) and defender.current_health > 0 and is_instance_valid(attacker) and attacker.current_health > 0:
		var should_retaliate := effect_manager.status_system.can_unit_retaliate(attacker, defender)
		var defender_retaliate_attack := defender.current_attack
		buffered_pre_combat_steps.clear()
		buffered_combat_reflect_steps.clear()
		buffered_attack_cleave_steps.clear()
		active_attack_attacker_name = str(attacker.name)
		active_attack_primary_defender_name = str(defender.name)

		attack_damage_buffer_mode = "pre_combat"
		effect_manager.notify_unit_attacked(defender, attacker)
		attack_damage_buffer_mode = ""

		var combat_occurred := is_instance_valid(attacker) and attacker.current_health > 0 and is_instance_valid(defender) and defender.current_health > 0
		if not buffered_pre_combat_steps.is_empty():
			reveal_data["pre_combat_hits"] = buffered_pre_combat_steps.duplicate(true)
			reveal_data["aborted_mid_swing"] = not combat_occurred

		var attack_context := effect_manager.build_context(attacker, GameConstantsScript.EffectTrigger.ON_ATTACK)
		if combat_occurred:
			attack_damage_buffer_mode = "combat_reflect"
			effect_manager.damage_system.apply_combat_damage(attacker, defender, attacker.current_attack, attack_context)
			attack_damage_buffer_mode = ""
		if combat_occurred and is_instance_valid(attacker):
			attack_damage_buffer_mode = "cleave"
			effect_manager.trigger_card_effects(attacker, GameConstantsScript.EffectTrigger.ON_ATTACK, defender)
			attack_damage_buffer_mode = ""
		if combat_occurred and should_retaliate and is_instance_valid(defender) and is_instance_valid(attacker) and attacker.current_health > 0:
			var defender_context := effect_manager.build_context(defender, GameConstantsScript.EffectTrigger.ON_RETALIATE, attacker, {"attacker": attacker, "is_retaliation": true})
			attack_damage_buffer_mode = "combat_reflect"
			var retaliation_event := effect_manager.damage_system.apply_combat_damage(defender, attacker, defender_retaliate_attack, defender_context, true)
			attack_damage_buffer_mode = ""
			effect_manager.notify_unit_retaliated(defender, attacker, retaliation_event.hp_damage_dealt)

		attack_damage_buffer_mode = ""
		active_attack_attacker_name = ""
		active_attack_primary_defender_name = ""
		if not buffered_attack_cleave_steps.is_empty():
			reveal_data["cleave_hits"] = buffered_attack_cleave_steps.duplicate(true)
		if not buffered_combat_reflect_steps.is_empty():
			reveal_data["reflect_hits"] = buffered_combat_reflect_steps.duplicate(true)
		buffered_pre_combat_steps.clear()
		buffered_combat_reflect_steps.clear()
		buffered_attack_cleave_steps.clear()

	var atk_dead := (not is_instance_valid(attacker)) or (attacker.current_health <= 0)
	var def_dead := (not is_instance_valid(defender)) or (defender.current_health <= 0)

	if emit_to_network_interface:
		NetworkInterface.emit_signal(
			"unit_attack_initiated",
			str(attacker.name) if is_instance_valid(attacker) else atk_name,
			str(defender.name) if is_instance_valid(defender) else def_name,
			attacker.current_health if is_instance_valid(attacker) else 0,
			defender.current_health if is_instance_valid(defender) else 0,
			atk_dead,
			def_dead,
			reveal_data
		)

	var emperor_attacked: bool = false
	if is_instance_valid(attacker):
		attacker.use_action(BaseCard.ActionType.ATTACK, GameConstantsScript.TriggerSource.PLAYER_CHOICE)
		if attacker.is_emperor_card:
			emperor_skill_used[current_player_id] = true
			emperor_attacked = true

	if def_dead and is_instance_valid(defender):
		handle_unit_death(defender)
	if atk_dead and is_instance_valid(attacker):
		handle_unit_death(attacker)

	if emperor_attacked:
		broadcast_game_state()
	broadcast_board_units_sync()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "attack", player_id, {
			"attacker": attacker_key,
			"attacker_slot": attacker_slot_name,
			"defender": defender_key,
			"defender_slot": defender_slot_name,
			"defender_was_face_down": defender_was_face_down,
			"attacker_hp_after": maxi(0, attacker.current_health) if is_instance_valid(attacker) else 0,
			"defender_hp_after": maxi(0, defender.current_health) if is_instance_valid(defender) else 0,
			"attacker_died": atk_dead,
			"defender_died": def_dead,
		})
	check_for_game_over()
	return true


func execute_extra_draw(player_id: int) -> bool:
	if current_game_phase == GamePhase.GAME_OVER or current_player_id != player_id:
		return false
	var player_obj := get_player_by_id(player_id)
	if player_obj == null or not action_validator.validate_extra_draw(player_obj):
		return false

	var spent_extra_draw_cost: int = player_obj.extra_draw_cost
	player_obj.current_ap = maxi(0, player_obj.current_ap - spent_extra_draw_cost)
	player_obj.has_used_extra_draw = true
	var new_card := pop_top_deck_card(player_id)
	if is_instance_valid(new_card):
		player_obj.hand_cards.append(new_card)
		connect_card_signals(new_card)
		emit_card_drawn_to_client(new_card, player_id)
		player_obj.extra_draw_cost = mini(player_obj.extra_draw_cost + EXTRA_DRAW_COST_INCREMENT, EXTRA_DRAW_COST_MAX)
		handle_on_drawn_card(new_card, player_id)

	broadcast_game_state()
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "draw", player_id, {
			"source": "extra_draw",
			"card": new_card.get_database_key() if is_instance_valid(new_card) else "",
			"ap_spent": spent_extra_draw_cost,
		})
	return true


func handle_forfeit_request(forfeiting_player_id: int) -> void:
	if current_game_phase == GamePhase.GAME_OVER:
		return
	if is_recording_telemetry():
		telemetry_recorder.record_event(self, "forfeit", forfeiting_player_id, {})
	var winner_id := 2 if forfeiting_player_id == 1 else 1
	trigger_game_over(winner_id, "forfeit")


# ---------------------------------------------------------------------------
# EFFECT MANAGER LIVE CALLBACKS & DEATH CLEANUP
# ---------------------------------------------------------------------------

func connect_card_signals(card_node: BaseCard) -> void:
	if not is_instance_valid(card_node):
		return
	if not card_node.died.is_connected(on_card_confirmed_death):
		card_node.died.connect(on_card_confirmed_death.bind(card_node))
	if not card_node.card_flipped.is_connected(on_any_card_flipped):
		card_node.card_flipped.connect(on_any_card_flipped)


func on_card_confirmed_death(card_that_died: BaseCard) -> void:
	if is_instance_valid(card_that_died):
		handle_unit_death(card_that_died)


func on_any_card_flipped(card_instance: BaseCard, _is_now_face_up: bool) -> void:
	if is_instance_valid(card_instance):
		emit_unit_flipped_to_client(card_instance)


func handle_unit_death(card_that_has_died: BaseCard) -> void:
	if not is_instance_valid(card_that_has_died):
		card_manager.board_state.precompute_all_movement_maps()
		return
	effect_manager.handle_unit_lethal(card_that_has_died, effect_manager.build_context(card_that_has_died, GameConstantsScript.EffectTrigger.ON_DEATH))
	var last_slot: Node2D = card_that_has_died.card_is_in_slot
	if is_instance_valid(last_slot):
		last_slot.is_occupied = false
		last_slot.card_in_slot = null
		card_that_has_died.card_is_in_slot = null
	card_manager.board_state.precompute_all_movement_maps()


func cleanup_lethal_board_units() -> void:
	if not is_instance_valid(card_manager):
		return
	for child in card_manager.get_children():
		if child is BaseCard and is_instance_valid(child.card_is_in_slot):
			var unit := child as BaseCard
			if unit.current_health <= 0:
				handle_unit_death(unit)


func on_effect_ap_changed(player_id: int, new_ap: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player != null:
		target_player.current_ap = new_ap
		broadcast_game_state()


func on_hand_card_cost_changed(player_id: int, _card_data: Variant, cost_delta: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player == null or target_player.hand_cards.is_empty():
		return
	var eligible: Array[BaseCard] = []
	for hand_card in target_player.hand_cards:
		if is_instance_valid(hand_card) and hand_card.current_cost > 0:
			eligible.append(hand_card)
	var pool: Array = eligible if not eligible.is_empty() else target_player.hand_cards
	var chosen := pool[randi() % pool.size()] as BaseCard
	if is_instance_valid(chosen):
		chosen.current_cost = maxi(0, chosen.current_cost + cost_delta)
		broadcast_game_state()


var attack_damage_buffer_mode: String = ""
var buffered_pre_combat_steps: Array[Dictionary] = []
var buffered_combat_reflect_steps: Array[Dictionary] = []
var buffered_attack_cleave_steps: Array[Dictionary] = []
var active_attack_attacker_name: String = ""
var active_attack_primary_defender_name: String = ""


func on_effect_split_damage_step(target_unit: BaseCard, damage_event: DamageEvent) -> void:
	if not emit_to_network_interface or not is_instance_valid(target_unit) or damage_event == null:
		return
	var shield_popped: bool = damage_event.prevented and damage_event.prevent_reason == "SACRED_SHIELD"
	var actual_damage: int = damage_event.hp_damage_dealt + damage_event.absorbed_by_artifact
	if actual_damage <= 0 and not shield_popped and not damage_event.revealed_from_face_down:
		return
	var target_name_str: String = str(target_unit.name)
	var step_payload: Dictionary = {
		"target_name": target_name_str,
		"damage": actual_damage,
		"new_hp": maxi(0, target_unit.current_health),
		"is_dead": damage_event.target_died or target_unit.current_health <= 0,
		"shield_popped": shield_popped,
	}
	if damage_event.revealed_from_face_down:
		step_payload["reveal_data"] = {
			"db_key": target_unit.db_key,
			"name": target_unit.name,
			"current_attack": target_unit.current_attack,
			"base_health": target_unit.base_health,
			"max_health": target_unit.max_health,
			"current_hp": maxi(0, target_unit.current_health + damage_event.hp_damage_dealt),
			"atlasPath": target_unit.atlas_path_info,
			"atlasRegion": target_unit.atlas_region_info,
		}
	if attack_damage_buffer_mode == "pre_combat":
		buffered_pre_combat_steps.append(step_payload)
		return
	if attack_damage_buffer_mode == "combat_reflect":
		if target_name_str == active_attack_attacker_name:
			buffered_combat_reflect_steps.append(step_payload)
		elif target_name_str != active_attack_primary_defender_name:
			buffered_attack_cleave_steps.append(step_payload)
		return
	if attack_damage_buffer_mode == "cleave":
		if target_name_str != active_attack_primary_defender_name:
			buffered_attack_cleave_steps.append(step_payload)
		return
	NetworkInterface.emit_signal(
		"effect_damage_step",
		target_name_str,
		actual_damage,
		maxi(0, target_unit.current_health),
		damage_event.target_died,
		shield_popped
	)


func on_effect_force_attack_step(
	attacker: BaseCard,
	defender: BaseCard,
	atk_hp: int,
	def_hp: int,
	atk_dead: bool,
	def_dead: bool
) -> void:
	if not emit_to_network_interface:
		return
	if not is_instance_valid(attacker) or not is_instance_valid(defender):
		return
	NetworkInterface.emit_signal(
		"unit_attack_initiated",
		str(attacker.name),
		str(defender.name),
		atk_hp,
		def_hp,
		atk_dead,
		def_dead,
		{}
	)


func on_effect_live_draw(player_id: int, draw_count: int, type_filter: int, id_filter: String, status_filter: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player == null:
		return
	for _step in range(maxi(0, draw_count)):
		if target_player.deck_cards.is_empty() or target_player.hand_cards.size() >= 10:
			break
		var match_idx := -1
		for idx in range(target_player.deck_cards.size()):
			var cand := target_player.deck_cards[idx] as BaseCard
			if not is_instance_valid(cand):
				continue
			if type_filter >= 0 and int(cand.card_type_enum) != type_filter:
				continue
			if not id_filter.is_empty() and cand.get_database_key() != id_filter:
				continue
			if status_filter >= 0 and (cand.card_data == null or not cand.card_data.innate_statuses.has(status_filter as GameConstantsScript.StatusType)):
				continue
			match_idx = idx
			break
		if match_idx < 0:
			break
		var drawn: BaseCard = target_player.deck_cards.pop_at(match_idx)
		target_player.hand_cards.append(drawn)
		connect_card_signals(drawn)
		emit_card_drawn_to_client(drawn, player_id)
		if is_recording_telemetry():
			telemetry_recorder.record_event(self, "draw", player_id, {
				"source": "effect_draw",
				"card": drawn.get_database_key(),
			})
		handle_on_drawn_card(drawn, player_id)


func on_effect_live_add_to_hand(player_id: int, card_id_or_pool: String, add_count: int, cost_delta: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player == null:
		return
	var is_pool := CardCatalog.is_random_pool_key(card_id_or_pool)
	for _step in range(maxi(1, add_count)):
		if target_player.hand_cards.size() >= 10:
			break
		var template: CardData = CardCatalog.pick_random_card_for_pool(card_id_or_pool) if is_pool else CardCatalog.find_card_template(card_id_or_pool)
		if template == null:
			break
		var inst_data := template.clone_for_match()
		if cost_delta != 0:
			inst_data.ap_cost = maxi(0, inst_data.ap_cost + cost_delta)
		var unique_name := "P_%d_%s_%d_%d" % [player_id, inst_data.id.replace(" ", "_"), Time.get_ticks_usec(), randi() % 1000]
		var spawned := LocalMatchEntitiesScript.create_headless_card(unique_name, inst_data, player_id)
		card_manager.add_child(spawned)
		target_player.hand_cards.append(spawned)
		connect_card_signals(spawned)
		emit_card_drawn_to_client(spawned, player_id)
		if is_recording_telemetry():
			telemetry_recorder.record_event(self, "add_to_hand", player_id, {
				"card": spawned.get_database_key(),
				"cost_delta": cost_delta,
			})


func on_effect_summon_unit(template_data: CardData, slot_node: Variant, owner_player_id: int) -> BaseCard:
	if template_data == null or not is_instance_valid(slot_node) or slot_node.is_occupied:
		return null
	var inst_data := template_data.clone_for_match()
	var unique_name := "P_%d_%s_%d_%d" % [owner_player_id, inst_data.id.replace(" ", "_"), Time.get_ticks_usec(), randi() % 1000]
	var spawned := LocalMatchEntitiesScript.create_headless_card(unique_name, inst_data, owner_player_id)
	spawned.is_face_down = false
	card_manager.add_child(spawned)

	slot_node.is_occupied = true
	slot_node.card_in_slot = spawned
	spawned.card_is_in_slot = slot_node
	spawned.use_action(BaseCard.ActionType.ENTER, GameConstantsScript.TriggerSource.GAME_RULE)
	connect_card_signals(spawned)
	effect_manager.register_unit(spawned)
	effect_manager.apply_innate_statuses(spawned)
	emit_unit_placed_to_client(spawned)
	return spawned


func on_effect_live_add_to_deck(player_id: int, card_id_or_pool: String, add_count: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player == null:
		return
	var is_pool := CardCatalog.is_random_pool_key(card_id_or_pool)
	var added_any := false
	for _step in range(maxi(1, add_count)):
		var template: CardData = CardCatalog.pick_random_card_for_pool(card_id_or_pool) if is_pool else CardCatalog.find_card_template(card_id_or_pool)
		if template == null:
			break
		var inst_data := template.clone_for_match()
		var unique_name := "P_%d_%s_%d_%d" % [player_id, inst_data.id.replace(" ", "_"), Time.get_ticks_usec(), randi() % 1000]
		var spawned := LocalMatchEntitiesScript.create_headless_card(unique_name, inst_data, player_id)
		card_manager.add_child(spawned)
		var insert_idx := randi_range(0, target_player.deck_cards.size())
		target_player.deck_cards.insert(insert_idx, spawned)
		added_any = true
	if added_any:
		target_player.turns_since_empty_deck = 0
		broadcast_game_state()


func on_effect_live_summon_from_deck(player_id: int, id_filter: String, type_filter: int) -> void:
	var target_player := get_player_by_id(player_id)
	if target_player == null:
		return
	var empty_slots: Array = []
	for col in game_board.board_slots:
		for slot in col:
			if is_instance_valid(slot) and not slot.is_occupied:
				empty_slots.append(slot)
	if empty_slots.is_empty():
		return
	var match_idx := -1
	for idx in range(target_player.deck_cards.size()):
		var cand := target_player.deck_cards[idx] as BaseCard
		if not is_instance_valid(cand):
			continue
		if type_filter >= 0 and int(cand.card_type_enum) != type_filter:
			continue
		if not id_filter.is_empty() and cand.get_database_key() != id_filter and cand.card_name != id_filter:
			continue
		match_idx = idx
		break
	if match_idx < 0:
		return
	var deck_card: BaseCard = target_player.deck_cards.pop_at(match_idx)
	var dest_slot = empty_slots[randi() % empty_slots.size()]
	deck_card.is_player_card = (player_id == 1)
	deck_card.is_face_down = false
	if deck_card.get_parent() != card_manager:
		card_manager.add_child(deck_card)
	dest_slot.is_occupied = true
	dest_slot.card_in_slot = deck_card
	deck_card.card_is_in_slot = dest_slot
	deck_card.use_action(BaseCard.ActionType.ENTER, GameConstantsScript.TriggerSource.GAME_RULE)
	connect_card_signals(deck_card)
	effect_manager.register_unit(deck_card)
	effect_manager.apply_innate_statuses(deck_card)
	emit_unit_placed_to_client(deck_card)
	broadcast_game_state()


# ---------------------------------------------------------------------------
# GAME OVER & STATE BROADCAST TO CLIENT (VIA NETWORKINTERFACE SIGNALS)
# ---------------------------------------------------------------------------

func check_for_game_over() -> void:
	if current_game_phase == GamePhase.GAME_OVER:
		return
	var p1_alive := is_instance_valid(player1.emperor_card_node) and player1.emperor_card_node.current_health > 0
	var p2_alive := is_instance_valid(player2.emperor_card_node) and player2.emperor_card_node.current_health > 0
	if not p1_alive and not p2_alive:
		trigger_game_over(0)
	elif not p1_alive:
		trigger_game_over(2)
	elif not p2_alive:
		trigger_game_over(1)


func trigger_game_over(winner_id: int, reason: String = "") -> void:
	if current_game_phase == GamePhase.GAME_OVER:
		return
	current_game_phase = GamePhase.GAME_OVER
	winner_player_id = winner_id
	game_over_reason = reason
	match_session_token += 1
	bot_turn_in_progress = false
	finalize_and_upload_telemetry(winner_id, reason)
	if emit_to_network_interface:
		NetworkInterface.emit_signal("game_over", winner_id)
		NetworkInterface.emit_signal("game_over_with_reason", winner_id, reason)


func build_player_hand_cost_map(player_obj: Player) -> Dictionary:
	var cost_map: Dictionary = {}
	if player_obj == null:
		return cost_map
	for hand_card in player_obj.hand_cards:
		if is_instance_valid(hand_card):
			cost_map[str(hand_card.name)] = effect_manager.get_effective_card_cost(player_obj.player_id, hand_card.card_data, hand_card.current_cost)
	return cost_map


func broadcast_game_state() -> void:
	if not emit_to_network_interface:
		return
	var state := {
		"round": game_round,
		"active_player": current_player_id,
		"p1": {
			"ap": player1.current_ap,
			"max_ap": player1.max_ap,
			"deck_count": player1.deck_cards.size(),
			"deck_out_counter": player1.turns_since_empty_deck,
			"draw_cost": player1.extra_draw_cost,
			"extra_draw_used": bool(player1.has_used_extra_draw),
			"emperor_skill_used": bool(emperor_skill_used.get(1, false)),
			"emperor_skill_cast_count": int(emperor_skill_cast_count.get(1, 0)),
			"player_curse_queue": effect_manager.status_system.get_player_curse_queue_snapshot(1),
			"hand_card_costs": build_player_hand_cost_map(player1),
		},
		"p2": {
			"ap": player2.current_ap,
			"max_ap": player2.max_ap,
			"deck_count": player2.deck_cards.size(),
			"deck_out_counter": player2.turns_since_empty_deck,
			"draw_cost": player2.extra_draw_cost,
			"extra_draw_used": bool(player2.has_used_extra_draw),
			"emperor_skill_used": bool(emperor_skill_used.get(2, false)),
			"emperor_skill_cast_count": int(emperor_skill_cast_count.get(2, 0)),
			"player_curse_queue": effect_manager.status_system.get_player_curse_queue_snapshot(2),
			"hand_card_costs": build_player_hand_cost_map(player2),
		},
	}
	NetworkInterface.emit_signal("game_state_updated", state)


func broadcast_board_units_sync() -> void:
	if not is_instance_valid(card_manager):
		return
	# Fast silent simulation path: skip allocating network snapshot dictionaries & redundant map builds!
	if not emit_to_network_interface:
		for child in card_manager.get_children():
			if not (child is BaseCard):
				continue
			var board_unit := child as BaseCard
			if not is_instance_valid(board_unit.card_is_in_slot) or board_unit.current_health <= 0:
				continue
			board_unit.synced_status_ids = effect_manager.status_system.get_active_status_ids(board_unit)
		return
	var units_snapshot: Array = []
	for child in card_manager.get_children():
		if not (child is BaseCard):
			continue
		var board_unit := child as BaseCard
		if not is_instance_valid(board_unit.card_is_in_slot) or board_unit.current_health <= 0:
			continue
		var unit_state := {
			"name": board_unit.name,
			"owner_player_id": board_unit.get_owner_player_id(),
			"slot_name": board_unit.card_is_in_slot.data.slot_name if board_unit.card_is_in_slot.data != null else StringName(),
			"base_attack": board_unit.base_attack,
			"current_attack": board_unit.current_attack,
			"base_health": board_unit.base_health,
			"max_health": board_unit.max_health,
			"current_health": board_unit.current_health,
			"min_hp_clamp": effect_manager.damage_system.get_min_hp_clamp(board_unit),
			"current_move_range": board_unit.current_move_range,
			"current_attack_range": board_unit.current_attack_range,
			"can_retaliate": board_unit.can_retaliate,
			"attacks_remaining": board_unit.attacks_remaining,
			"can_move": board_unit.has_move_action_available,
			"can_attack": board_unit.has_attack_action_available,
			"can_flip": board_unit.has_flip_action_available,
			"is_face_down": board_unit.is_face_down,
		}
		if not board_unit.is_face_down:
			unit_state["db_key"] = board_unit.db_key
		var active_status_ids: Array[int] = []
		for status_type in GameConstantsScript.StatusType.values():
			if effect_manager.status_system.has_status(board_unit, status_type):
				active_status_ids.append(int(status_type))
		unit_state["statuses"] = active_status_ids
		unit_state["sealed_layers"] = effect_manager.status_system.get_sealed_layer_count(board_unit)
		# Keep headless synced_status_ids in sync so BoardStateManager computes exact status restrictions!
		board_unit.synced_status_ids = active_status_ids
		board_unit.synced_sealed_layers = int(unit_state["sealed_layers"])
		unit_state["artifact"] = effect_manager.get_artifact_sync_snapshot(board_unit)
		units_snapshot.append(unit_state)

	card_manager.board_state.precompute_all_movement_maps()
	if emit_to_network_interface:
		NetworkInterface.emit_signal("board_units_synced", units_snapshot)


func emit_card_drawn_to_client(card_node: BaseCard, owner_id: int) -> void:
	if not emit_to_network_interface or not is_instance_valid(card_node):
		return
	if owner_id == 1:
		NetworkInterface.emit_signal("card_drawn", card_node.db_key, card_node.name, owner_id)
	else:
		NetworkInterface.emit_signal("card_drawn", "HIDDEN", "Unknown", owner_id)


func emit_unit_placed_to_client(card_node: BaseCard) -> void:
	if not emit_to_network_interface or not is_instance_valid(card_node) or not is_instance_valid(card_node.card_is_in_slot):
		return
	var slot_name: StringName = card_node.card_is_in_slot.data.slot_name
	var data_to_send: Dictionary = {}
	if not card_node.is_face_down:
		data_to_send = card_node.get_current_card_data_dict()
		data_to_send["atlasPath"] = card_node.atlas_path_info
		data_to_send["atlasRegion"] = card_node.atlas_region_info
	else:
		data_to_send = {"type": card_node.card_type_enum, "is_face_down": true}
	NetworkInterface.emit_signal("unit_placed", card_node.name, slot_name, data_to_send)


func emit_unit_moved_to_client(card_node: BaseCard) -> void:
	if not emit_to_network_interface or not is_instance_valid(card_node) or not is_instance_valid(card_node.card_is_in_slot):
		return
	NetworkInterface.emit_signal("unit_moved", card_node.name, card_node.card_is_in_slot.data.slot_name)


func emit_unit_flipped_to_client(card_node: BaseCard) -> void:
	if not emit_to_network_interface or not is_instance_valid(card_node):
		return
	var data_to_send: Dictionary = {}
	if not card_node.is_face_down:
		data_to_send = card_node.get_current_card_data_dict()
		data_to_send["atlasPath"] = card_node.atlas_path_info
		data_to_send["atlasRegion"] = card_node.atlas_region_info
	NetworkInterface.emit_signal("unit_flipped", card_node.name, card_node.is_face_down, data_to_send)


func emit_spell_cast_to_client(caster_id: int, card_node: BaseCard, target_card_names: Array) -> void:
	if not emit_to_network_interface or not is_instance_valid(card_node):
		return
	var card_data: Dictionary = card_node.get_current_card_data_dict()
	card_data["atlasPath"] = card_node.atlas_path_info
	card_data["atlasRegion"] = card_node.atlas_region_info
	NetworkInterface.emit_signal("spell_cast", caster_id, card_node.name, card_data, target_card_names)
