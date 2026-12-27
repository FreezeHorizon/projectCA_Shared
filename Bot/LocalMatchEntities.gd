class_name LocalMatchEntities
extends RefCounted

## Lightweight headless match nodes (Card, Slot, GameBoard, CardManager) used by
## LocalMatchHost for offline vs-Bot matches and headless simulation tests.
## Intentionally never joins visual scene groups ("CardSlots", "AllCards") so it
## can coexist cleanly inside the Client SceneTree alongside Main.tscn's visual board.

const CardStateMachineScript := preload("res://Shared/CardStates/CardStateMachine.gd")
const CardMovementSystemScript := preload("res://Shared/CardManager/CardMovementSystem.gd")
const BoardStateManagerScript := preload("res://Shared/CardManager/BoardStateManager.gd")
const PlacementValidatorScript := preload("res://Shared/CardManager/PlacementValidator.gd")


class HeadlessCard extends BaseCard:
	func _ready() -> void:
		super._ready()
		# Keep headless match cards isolated from the visual Client's "AllCards" group.
		if is_in_group("AllCards"):
			remove_from_group("AllCards")

	func _update_visuals_from_data() -> void:
		pass

	func _update_health_visual(_animated: bool = false) -> void:
		pass

	func _update_visual_state() -> void:
		pass


class HeadlessCardSlot extends Node2D:
	var data: CardSlotData

	var is_occupied: bool:
		get:
			return data.is_occupied
		set(value):
			data.is_occupied = value

	var card_in_slot: BaseCard:
		get:
			return data.card_in_slot
		set(value):
			data.card_in_slot = value

	var snare_in_slot: BaseCard:
		get:
			return data.snare_in_slot
		set(value):
			data.snare_in_slot = value

	func _ready() -> void:
		if data != null:
			name = data.slot_name


class HeadlessGameBoard extends Node2D:
	var board_slots: Array = []
	var slot_lookup: Dictionary = {}

	func _ready() -> void:
		build_board_slots()

	func build_board_slots() -> void:
		if not board_slots.is_empty():
			return
		var row_letters: Array[String] = ["A", "B", "C", "D"]
		for column_index in range(4):
			var column_array: Array = []
			for row_index in range(4):
				var slot_name := StringName(row_letters[row_index] + str(column_index + 1))
				var grid_pos := Vector2i(column_index, row_index)
				var slot_data := CardSlotData.new(slot_name, grid_pos)
				var slot_node := HeadlessCardSlot.new()
				slot_data.slot_name = slot_name
				slot_node.data = slot_data
				slot_node.name = slot_name
				add_child(slot_node)
				column_array.append(slot_node)
				slot_lookup[slot_name] = slot_node
			board_slots.append(column_array)

	func get_slot_by_name(slot_name: StringName) -> Node2D:
		var cached := slot_lookup.get(slot_name, null) as Node2D
		if is_instance_valid(cached):
			return cached
		var fallback := slot_lookup.get(StringName(str(slot_name)), null) as Node2D
		if is_instance_valid(fallback):
			return fallback
		for column_array in board_slots:
			for slot_node in column_array:
				if is_instance_valid(slot_node) and slot_node.name == slot_name:
					return slot_node
		return null


class HeadlessCardManager extends Node2D:
	var is_headless_manager: bool = true
	var movement: Node
	var board_state: Node
	var placement: Node
	var emperor_position: Array[Node] = [null, null]
	var game_board_reference: Node2D

	func setup_subsystems(board_node: Node2D) -> void:
		game_board_reference = board_node

		movement = CardMovementSystemScript.new()
		movement.name = "CardMovementSystem"
		add_child(movement)

		board_state = BoardStateManagerScript.new()
		board_state.name = "BoardStateManager"
		add_child(board_state)

		placement = PlacementValidatorScript.new()
		placement.name = "PlacementValidator"
		add_child(placement)

		movement.initialize(self, game_board_reference)
		board_state.initialize(self, game_board_reference)
		placement.initialize(self, game_board_reference)
		board_state.movement_map = {}

	func get_emperor_slot(player_id: int) -> Node:
		var idx: int = player_id - 1
		if idx < 0 or idx >= emperor_position.size():
			return null
		return emperor_position[idx]

	func find_card_by_name(card_name: String) -> BaseCard:
		if not card_name.is_empty():
			var direct := get_node_or_null(NodePath(card_name))
			if direct is BaseCard:
				return direct as BaseCard
		for child in get_children():
			if child is BaseCard and child.name == card_name:
				return child as BaseCard
		return null

	func _find_card_by_name(card_name: String) -> Node:
		return find_card_by_name(card_name)


static func create_headless_card(card_name: String, card_resource: CardData, owner_player_id: int) -> BaseCard:
	var card_node := HeadlessCard.new()
	card_node.name = card_name

	var state_machine: Node = CardStateMachineScript.new()
	state_machine.name = "CardStateMachine"
	card_node.add_child(state_machine)

	if card_resource != null:
		card_node.initialize_from_card_data(card_resource)
	card_node.is_player_card = (owner_player_id == 1)
	return card_node
