# Shared Cards & Board Managers Documentation

This document covers the 11 core scripts under `Shared/` governing card representation, state transitions, combat playback, board state precomputation, placement/action validation, movement/swapping, and selection.

---

## Table of Contents

1. [`Shared/Gameboard/BaseCard.gd`](#1-sharedgameboardbasecardgd)
2. [`Shared/Gameboard/Card.gd`](#2-sharedgameboardcardgd)
3. [`Shared/Gameboard/EnemyCard.gd`](#3-sharedgameboardenemycardgd)
4. [`Shared/Gameboard/CombatUtil.gd`](#4-sharedgameboardcombatutilgd)
5. [`Shared/CardStates/CardStateMachine.gd`](#5-sharedcardstatescardstatemachinegd)
6. [`Shared/CardManager/ActionValidator.gd`](#6-sharedcardmanageractionvalidatorgd)
7. [`Shared/CardManager/BoardStateManager.gd`](#7-sharedcardmanagerboardstatemanagergd)
8. [`Shared/CardManager/CardManager.gd`](#8-sharedcardmanagercardmanagergd)
9. [`Shared/CardManager/CardMovementSystem.gd`](#9-sharedcardmanagercardmovementsystemgd)
10. [`Shared/CardManager/CardSelectionManager.gd`](#10-sharedcardmanagercardselectionmanagergd)
11. [`Shared/CardManager/PlacementValidator.gd`](#11-sharedcardmanagerplacementvalidatorgd)

---

## 1. `Shared/Gameboard/BaseCard.gd`

- **File Path:** `Shared/Gameboard/BaseCard.gd`
- **Inheritance & Class Name:** `@abstract` `class_name BaseCard` `extends Node2D`
- **Role:** **Both (Client & Server)**. Abstract base class for all card instances (`Card` and `EnemyCard` on Client; `ServerCard` on Server). Holds stats, identity, ownership, action economy flags, face-down/flip logic, health/damage/heal methods, and board visual helpers.

### Enums
- `enum ActionType { NONE, ENTER, MOVE, ATTACK, FLIP, SPELL_CAST }`
  - Used across `BaseCard`, `CardStateMachine`, `CardMovementSystem`, `ActionValidator`, `BoardStateManager`, and `PlacementValidator` to represent discrete card actions and budget consumption.

### Signals
- `signal card_flipped(card_instance: BaseCard, is_now_face_up: bool)`
  - Emitted at the end of the `is_face_down` property setter when `is_inside_tree()` is true.
- `signal health_changed(new_health: int, old_health: int, card_instance: BaseCard)`
  - Emitted in `take_damage()` and `heal()`.
- `signal died(card_instance: BaseCard)`
  - Intended to signal completion of `_die()` before `queue_free()`. *(See quirks: `_die()` emits `"died"` with 0 arguments.)*
- `signal attack_impact_moment`
  - Emitted by `take_combat_damage()` (typically called via `AnimationPlayer` keyframe track during an attack animation) so `CombatUtil._play_combat_sequence()` knows when to apply simultaneous impact visuals.

### `@onready` Variables
- `@onready var state_machine: Node = $CardStateMachine`
  - Reference to the child `CardStateMachine` node. Required in `Card.tscn`, `EnemyCard.tscn`, and `ServerCard.tscn`.

### `@export` Variables
- `@export var is_face_down: bool` (backed by private `var _is_face_down: bool = false`, with custom `get` / `set(value)`)
  - Getter returns `_is_face_down`.
  - Setter early-returns if `_is_face_down == value`. Updates `_is_face_down`, and if `is_inside_tree()`:
    1. Calls `_update_visual_state()`.
    2. If `is_instance_valid(card_is_in_slot)` and transitioning face-up → face-down (`not old_face_down_state and _is_face_down`), calls `reset_dynamic_stats_to_base()` and sets `has_attack_action_available = false`.
    3. If transitioning face-down → face-up (`old_face_down_state and not _is_face_down`), ensures `has_attack_action_available = true` if it was false.
    4. Emits `card_flipped(self, not _is_face_down)`.

### Member Variables
- `var animation_player: AnimationPlayer` — Cached in `_ready()` via `get_node_or_null("AnimationPlayer")`.
- `var card_name: String = "Unknown"` — User-facing display name (`displayName` from `CardDatabase`, falling back to `database_key`).
- `var db_key: String = ""` — Template key in `CardDatabase.CARDS` (e.g., `"Bilwis"`).
- `var card_data: CardData = null` — Cloned Resource Composition template for this instance.
- `var equipped_artifact: ArtifactData = null` — Currently equipped `ArtifactData` layer (`null` if none).
- `var base_attack: int = 0` — Base attack stat.
- `var base_health: int = 1` — Base max health stat (clamped to `>= 1` in `initialize_card_from_database()`).
- `var base_cost: int = 0` — Base AP cost.
- `var base_move_range: int = 1` — Base movement range.
- `var base_attack_range: int = 1` — Base Manhattan attack range.
- `var current_attack: int` — Active attack stat on board.
- `var current_health: int` — Active health stat on board.
- `var current_cost: int` — Active AP cost.
- `var current_move_range: int` — Active movement range.
- `var current_attack_range: int` — Active attack range.
- `var card_type_enum: GameConstants.CardType` — Card type (`EMPEROR`, `HERO`, `PLOY`, `ARTIFACT`, `SPELL`).
- `var faction_enum: GameConstants.Faction` — Card faction.
- `var atlas_path_info: String = ""` — Resource path to card artwork atlas/texture.
- `var atlas_region_info: Array = []` — `[x, y, w, h]` region rect in the atlas.
- `var can_retaliate: bool = true` — Whether the unit can counter-attack when attacked.
- `var card_is_in_slot: Node2D = null` — Reference to occupying `CardSlot` / `ServerCardSlot` node when on board; `null` when off-board.
- `var is_emperor_card: bool = false` — `true` if `card_type_enum == GameConstants.CardType.EMPEROR`.
- `var is_player_card: bool = true` — Ownership flag. On Client: `true` for local player (`Card`), `false` for opponent (`EnemyCard`). On Server (`ActionValidator`, `CardMovementSystem`, `PlacementValidator`): `true` maps to Player 1 (`player_id == 1`), `false` maps to Player 2 (`player_id == 2`).
- `var is_entering_board_face_down: bool = false` — Tracks whether the card is entering face-down (used by `_apply_action_used_visuals()`).
- `var has_move_action_available: bool = true` — Whether `ActionType.MOVE` is available this turn.
- `var has_attack_action_available: bool = true` — Whether `ActionType.ATTACK` is available this turn.
- `var has_flip_action_available: bool = true` — Whether `ActionType.FLIP` is available this turn.
- `var has_flipped_up_this_turn: bool = false` — Tracks first flip-up this turn for the Attack Refresh rule in `flip_card()`.
- `var pending_hp_target: int = -1` — Buffered server HP value primed before attack impact animation; `-1` when unused.
- `var performed_action_type: ActionType = ActionType.NONE` — Tracks the last major `PLAYER_CHOICE` board action performed.
- `var _is_face_down: bool = false` — Backing field for `@export var is_face_down`.

### Functions
- `func _ready() -> void`
  - Caches `animation_player`, adds `self` to group `"AllCards"`, records `"original_y"` metadata if missing, and calls `_update_visual_state()`.
- `func initialize_card_from_database(database_key: String, card_data_dict: Dictionary) -> void`
  - Populates `db_key`, `card_name`, base stats, `can_retaliate`, `card_type_enum`, `faction_enum`, `atlas_path_info`, `atlas_region_info`, and `is_emperor_card`. Resets `is_face_down = false`, `is_entering_board_face_down = false`, calls `reset_dynamic_stats_to_base()` and `_update_visuals_from_data()`.
- `func reset_dynamic_stats_to_base() -> void`
  - Resets `current_attack`, `current_health`, `current_cost`, `current_move_range`, and `current_attack_range` to their `base_*` counterparts and calls `_update_health_visual(false)` and `_update_attack_visual()`.
- `func initialize_from_card_data(data: CardData) -> void` — Clones `data` via `clone_for_match()`, assigns `card_data`, and delegates to `initialize_card_from_database()`.
- `func get_owner_player_id() -> int` — Returns `1` if `is_player_card` else `2`.
- `func get_database_key() -> String`
  - Returns `db_key`.
- `func get_current_card_data_dict() -> Dictionary`
  - Returns a snapshot dictionary containing `db_key`, `name`, `base_*`, `current_*`, `type`, `faction`, `can_retaliate`, `is_emperor`, `is_player_card`, `has_action_available` (`has_move_action_available or has_attack_action_available`), `can_move`, and `can_attack`.
- `func get_attack_animation_direction(target_slot: Node2D) -> String`
  - Compares `target_slot.data.grid_position - card_is_in_slot.data.grid_position`. Returns `"Attacks/AttackRight"` / `"Attacks/AttackLeft"` if `abs(diff.x) >= abs(diff.y)`, else `"Attacks/AttackDown"` / `"Attacks/AttackUp"`. Falls back to `"AttackDown"` if slots are invalid.
- `func prime_health_update(server_final_hp: int)`
  - Sets `pending_hp_target = server_final_hp`. Called by `CombatUtil._play_combat_sequence()`.
- `func take_combat_damage()`
  - Emits `attack_impact_moment`. If `pending_hp_target != -1`, computes `damage_taken = current_health - pending_hp_target`, updates health display via `update_health_display(pending_hp_target, pending_hp_target <= 0)`, calls `_spawn_damage_particle(damage_taken)` if `damage_taken > 0`, and resets `pending_hp_target = -1`.
- `func set_as_emperor(is_emp: bool = true) -> void` — Sets `is_emperor_card`.
- `func set_owner_is_player(is_player: bool) -> void` — Sets `is_player_card`.
- `func use_action(action: ActionType, trigger_source: GameConstants.TriggerSource)`
  - Only consumes action budget when `trigger_source == GameConstants.TriggerSource.PLAYER_CHOICE`.
  - Updates `performed_action_type = action`:
    - `ENTER`: sets `has_move_action_available`, `has_attack_action_available`, `has_flip_action_available` all to `false`.
    - `MOVE`: sets `has_move_action_available = false`.
    - `FLIP`: sets `has_flip_action_available = false`.
    - `ATTACK`: sets `has_attack_action_available`, `has_move_action_available`, `has_flip_action_available` all to `false`.
  - On non-server (`not OS.has_feature("server")`), if all three flags are `false`, calls `_apply_action_used_visuals()`.
- `func flip_card(face_up: bool, trigger_source: GameConstants.TriggerSource)`
  - No-ops if already in target state.
  - If flipping from face-down to face-up for the first time this turn (`not has_flipped_up_this_turn`), sets `has_flipped_up_this_turn = true` and `has_attack_action_available = true` (does not reset `has_move_action_available`).
  - If `trigger_source == GameConstants.TriggerSource.PLAYER_CHOICE`, calls `use_action(ActionType.FLIP, GameConstants.TriggerSource.PLAYER_CHOICE)`.
  - Sets `is_face_down = not face_up`.
- `func reset_action() -> void`
  - Resets `performed_action_type = ActionType.NONE`, calls `_reset_action_visuals()`, sets `has_move_action_available = true`, `has_attack_action_available = true`, `has_flip_action_available = true`, `has_flipped_up_this_turn = false`. If on board and not in `ON_BOARD_IDLE`, transitions `state_machine` to `ON_BOARD_IDLE`.
- `func can_perform_action(action_to_check: ActionType) -> bool`
  - `ENTER`: `card_is_in_slot == null`
  - `MOVE`: `has_move_action_available and card_is_in_slot != null`
  - `ATTACK`: `false` if `is_face_down`, else `has_attack_action_available and card_is_in_slot != null`
  - `SPELL_CAST`: returns `true` (placeholder)
  - Other/default (`NONE`, `FLIP`): returns `false`.
- `func set_can_retaliate(can_it: bool) -> void` — Sets `can_retaliate`.
- `func has_any_board_action_available() -> bool` — Returns `(has_move_action_available or has_attack_action_available) and card_is_in_slot != null`.
- `func take_damage(amount: int) -> void` — Ignores `amount <= 0` or `current_health <= 0`. Subtracts `amount` (clamped to `0`), emits `health_changed`, calls `_update_health_visual()`, then calls `_die()` if `current_health <= 0` or transitions `state_machine` to `State.DAMAGED`.
- `func heal(amount: int) -> void` — Ignores `amount <= 0`, `current_health <= 0`, or `current_health == base_health`. Clamps to `base_health`, emits `health_changed`, calls `_update_health_visual()`.
- `func _die() -> void` — Transitions `state_machine` to `State.DEATH`, emits `"died"`, and calls `queue_free()`.
- `func sync_state_from_data(data: Dictionary)` — Loads baseline stats/metadata from `CardDatabase.CARDS[data.db_key]`, applies overrides (`base_attack`, `base_health`, `current_attack`, `current_health`, `current_cost`, `can_retaliate`), and calls `_update_visuals_from_data()`.
- `func _update_visuals_from_data() -> void` — Updates `CardImage` texture, `Stats`/`AttackImage` visibility by `card_type_enum`, `ApCostImage/Cost`, `TypeImage/Type`, attack/health visuals, and `_update_visual_state()`.
- `func _update_health_visual(force_red: bool = false) -> void` — Updates `Health` label and `Color("#f16d87")` override when damaged or `force_red`.
- `func _update_attack_visual() -> void` — Updates `Attack` label and green/red override if buffed/debuffed.
- `func _update_visual_state() -> void` — On-board visibility toggle between `CardImage` and `CardBackImage`.
- `func update_health_display(new_hp: int, is_lethal: bool = false)` — Sets `current_health = new_hp` and calls `_update_health_visual(is_lethal)`.
- `func _apply_action_used_visuals() -> void` — Modulates card to `Color("656565")`.
- `func _spawn_damage_particle(amount: int)` — Placeholder debug print.
- `func _reset_action_visuals() -> void` — Resets `self_modulate` to `Color.WHITE`.
- `func setup_for_mulligan_display() -> void` — Transitions `state_machine` to `State.MULLIGAN`.

### Notable Quirks / Constraints
- **Signal Signature Mismatch in `_die()`:** `signal died(card_instance: BaseCard)` declares 1 parameter, but `_die()` calls `self.emit_signal("died")` with 0 arguments.
- **`can_perform_action()` Missing `ActionType.FLIP` Case:** Falls through to `return false` for `FLIP`.
- **Fallback Animation String Mismatch:** `get_attack_animation_direction()` returns `"AttackDown"` instead of `"Attacks/AttackDown"` on invalid slots.
- **Network Identity Convention:** `node.name` is the synchronized network ID (`P_<1|2>_<db_key>_<idx>`), while `db_key` identifies the card template and `card_name` holds the display name.

---

## 2. `Shared/Gameboard/Card.gd`

- **File Path:** `Shared/Gameboard/Card.gd`
- **Inheritance & Class Name:** `class_name Card extends BaseCard`
- **Role:** **Client** (local player's cards in hand and on board).

### Signals
- `signal hovered(card_instance: Card)`
- `signal hovered_off(card_instance: Card)`

### Functions
- `func _ready() -> void` — Calls `super._ready()`, duplicates `material`, sets `is_player_card = true`, `scale = Vector2(0.5, 0.5)`, `position = Vector2(1110.0, 631.0)`, connects `Area2D.mouse_entered`/`mouse_exited`, adds to group `"PlayerCards"`.
- `func _update_visual_state() -> void` — Off-board: shows `CardImage`, `ApCostImage`, `TypeImage` and hides `CardBackImage`. On-board: delegates to `super._update_visual_state()`.
- `func _on_area_2d_mouse_entered() -> void` — Checks `../../MulliganManager` (`mull_phase`) and emits `hovered(self)`.
- `func _on_area_2d_mouse_exited() -> void` — Emits `hovered_off(self)`.

---

## 3. `Shared/Gameboard/EnemyCard.gd`

- **File Path:** `Shared/Gameboard/EnemyCard.gd`
- **Inheritance & Class Name:** `class_name EnemyCard extends BaseCard`
- **Role:** **Client** (opponent's cards in hand and on board).

### Functions
- `func _ready() -> void` — Calls `super._ready()`, calls `set_owner_is_player(false)`, sets `scale = Vector2(0.5, 0.5)`, adds to group `"EnemyCards"`.
- `func _update_visual_state() -> void` — Off-board: hides `CardImage`, `ApCostImage`, `TypeImage` and shows `CardBackImage`. On-board: delegates to `super._update_visual_state()`.

---

## 4. `Shared/Gameboard/CombatUtil.gd`

- **File Path:** `Shared/Gameboard/CombatUtil.gd`
- **Inheritance & Class Name:** `class_name CombatUtil` `extends Node`
- **Role:** **Client**. Sequential animation queue coordinator for combat sequences and standalone flips.

### Member Variables
- `var card_manager: Node2D` — Reference to `CardManager`.
- `var client_event_handler: Node` — Reference to `ClientEventHandler`.
- `var combat_queue: Array = []` — FIFO queue of `"combat"` and `"flip"` event dictionaries.
- `var processing_paused: bool = false` — Re-entrancy guard ensuring sequential playback.
- `var player_hand: Node2D` — Declared reference to `PlayerHand`.
- `var enemy_hand: Node2D` — Declared reference to `EnemyHand`.

### Functions
- `func queue_combat_sequence(data: Dictionary)` — Marks `data["type"] = "combat"`, appends, calls `_process_queue()`.
- `func queue_flip(card_name: String, is_face_down: bool)` — Enqueues flip event and calls `_process_queue()`.
- `func _process_queue()` — Drains `combat_queue` sequentially under `processing_paused`.
- `func _play_combat_sequence(data: Dictionary)` — Syncs `reveal_data` if present, transitions attacker to `ATTACKING`, plays directional attack animation, awaits `attack_impact_moment` (0.2s fallback), updates attacker/defender HP, awaits `animation_finished`, plays reveal flip if `reveal_data` present, runs `_kill_unit()` for dead units, and refreshes `board_state` + `CardSelectionManager`.
- `func _kill_unit(card: BaseCard)` — Frees slot occupancy, disables collision, enables parent shader inheritance, deselects if selected, awaits `"Actions/Death"`, then `queue_free()`.
- `func _play_flip_animation(card_name: String, target_is_face_down: bool)` — Plays `"Actions/FaceUpToFaceDown"` / `"Actions/FaceDownToFaceUp"` and refreshes maps/overlays.
- `func _toggle_shader_inheritance(card: Node, enable: bool)` — Sets `use_parent_material` on card visual children.
- `func _find_card(card_name: String) -> BaseCard` — Searches `card_manager.get_children()` by `child.name == card_name`.

---

## 5. `Shared/CardStates/CardStateMachine.gd`

- **File Path:** `Shared/CardStates/CardStateMachine.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** **Both (Client & Server)**. State machine attached as `$CardStateMachine` on `BaseCard` instances, governing allowed transitions, client visual updates, and `card.use_action()` calls.

### Enums & Signals
- `enum State { MULLIGAN, IN_HAND, HOVERING, DRAGGING, ON_BOARD_ENTER, ON_BOARD_IDLE, SELECTED, MOVING, ATTACKING, DEATH, DAMAGED, RETALIATE }`
- `signal state_changed(from_state, to_state)`

### Member Variables
- `var current_state: State = State.IN_HAND`
- `var event_context: Dictionary = {}`
- `var card: Node2D` — Set in `_ready()` via `get_parent()`.
- `var card_manager_reference: Node2D` — Checked via `card.has_node("CardManager")`.
- `var state_config: Dictionary` — Per-state `scale`, `z_index`, `can_drag`, and `y_offset`.

### Functions
- `func _ready()` — Caches `card = get_parent()` and checks `card.has_node("CardManager")`.
- `func _is_server() -> bool` — Returns `OS.has_feature("server")`.
- `func transition_to(new_state: State, context: Dictionary = {}) -> bool` — Validates transition, exits old state, enters new state, emits `state_changed`.
- `func _is_valid_transition(from_state: State, to_state: State) -> bool` — Enforces allowed transition graph.
- `func _exit_state(state: State) -> void` / `func _enter_state(state: State) -> void` — Dispatches per-state enter/exit handlers.
- State handlers: `_start_drag()`, `_finish_drag()`, `_place_on_board()` (calls `card.use_action(ENTER, PLAYER_CHOICE)`), `_enable_board_collision()`, `_idle_on_board()`, `_start_hover()`, `_reset_hover_state()`, `_select_on_board()`, `_deselect_on_board()`, `_start_moving()` (calls `card.use_action(MOVE, PLAYER_CHOICE)`), `_start_attacking()` (calls `card.use_action(ATTACK, PLAYER_CHOICE)`), `_take_damage()`, `_start_retaliate()`, `_start_death()`.
- `func can_drag() -> bool` / `func get_current_state() -> State`.

---

## 6. `Shared/CardManager/ActionValidator.gd`

- **File Path:** `Shared/CardManager/ActionValidator.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** **Server**. Authoritative rule validation for playing cards, flipping, extra draw, moving/swapping, and attacking.

### `@onready` Variables
- `@onready var placement_validator = $"../CardManager/PlacementValidator"`
- `@onready var board_state_manager = $"../CardManager/BoardStateManager"`
- `@onready var battle_manager = get_node("/root/Server/BattleManager")`

### Functions
- `func validate_play_card(player: Player, card: BaseCard, target_slot: Node) -> int` — Returns `GameConstants.PlacementReply`.
- `func validate_flip(player: Player, card: BaseCard) -> bool` — Checks ownership, AP `>= 1`, and `card.is_face_down`.
- `func validate_extra_draw(player: Player) -> bool` — Checks `!has_used_extra_draw`, AP `>= extra_draw_cost`, and non-empty deck.
- `func validate_move(player: Player, card: BaseCard, target_slot: Node2D) -> bool` — Checks ownership, `MOVE` action, non-self slot, `board_state_manager.movement_map[card.name]` reachability, and ally swap eligibility.
- `func validate_attack(player: Player, attacker: BaseCard, defender: BaseCard) -> bool` — Checks ownership, `ATTACK` action, enemy check, Manhattan distance `<= attacker.current_attack_range`, and `defender.current_health > 0`.

---

## 7. `Shared/CardManager/BoardStateManager.gd`

- **File Path:** `Shared/CardManager/BoardStateManager.gd`
- **Inheritance & Class Name:** `class_name BoardStateManager` `extends Node`
- **Role:** **Both (Client & Server)**. Precomputes `movement_map` and `attack_map` keyed by `card.name`.

### Member Variables
- `var card_manager: Node2D`
- `var game_board_reference: Node2D`
- `var movement_map = {}` — `{ card.name: { slot.name: distance } }`
- `var attack_map = {}` — `{ card.name: { slot.name: true } }`

### Functions
- `func initialize(manager: Node2D, board: Node2D) -> void`
- `func precompute_all_movement_maps() -> void` — Clears maps and runs `_calculate_options_for_unit(card)` for every on-board card in group `"AllCards"`.
- `func _calculate_options_for_unit(card: BaseCard) -> void` — Populates `movement_map[card.name]` via `get_reachable_tiles()` and `attack_map[card.name]` by scanning `"CardSlots"` within `current_attack_range`.
- `func clear_all_movement_maps() -> void`

---

## 8. `Shared/CardManager/CardManager.gd`

- **File Path:** `Shared/CardManager/CardManager.gd`
- **Inheritance & Class Name:** `class_name CardManager extends Node2D`
- **Role:** **Both (Client & Server)** (client dragging/raycasting guarded by `OS.has_feature("server")`).

### Signals & Member Variables
- `signal card_drag_placement_attempted(dragged_card_node: BaseCard, target_slot_node: Node2D)`
- `var screen_size: Vector2`, `var card_being_dragged: BaseCard`, `var is_hovering_on_card: bool`, `var player_hand_reference: Node2D`, `var game_board_reference: Node2D`, `var emperor_position: Array[Node] = [null, null]`, `var client_event_handler: Node`, `var movement: Node`, `var board_state: Node`, `var placement: Node`, `var selection: Node`, `var mulligan_manager: Control`, `var input_manager`, `var input_locked: bool = false`.

### Functions
- `_ready()`, `initialize_subsystems()`, `_process(_delta)`, `on_left_click_released()`, `reset_all_slot_overlays()`, `start_drag(card)`, `_perform_raycast(collision_mask)`, `_get_topmost_card_from_results(raycast_results)`, `raycast_check_for_card_slot()`, `raycast_check_for_card()`.

---

## 9. `Shared/CardManager/CardMovementSystem.gd`

- **File Path:** `Shared/CardManager/CardMovementSystem.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** **Both (Client & Server)**. Executes board placement, slot-to-slot movement, orthogonal ally swaps, and turn-start action resets.

### Member Variables
- `@onready var game_board_reference: Node = $"../../GameBoard"`
- `var card_manager: Node2D`
- `var emperor_position: Array[Node] = [null, null]` (unused local field; methods update `card_manager.emperor_position`)
- `var player_hand_reference: Array = [null, null]`
- `var battle_manager: Node`

### Functions
- `_ready()`, `initialize(manager, board)`, `move_card_to_slot(card, target_slot)`, `swap_card_positions(card1, card2)`, `perform_direct_swap(card1, card2, slot1, slot2)`, `place_card_in_slot(card, slot)`, `reset_all_card_actions()`.

---

## 10. `Shared/CardManager/CardSelectionManager.gd`

- **File Path:** `Shared/CardManager/CardSelectionManager.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** **Client**. Manages the currently selected allied board card and draws/refreshes move (blue) and attack (red) slot overlays.

### Member Variables & Functions
- `var card_manager: Node2D`, `var game_board_reference: Node2D`, `var selected_card: BaseCard = null`.
- `initialize(manager, board)`, `select_card_on_board(card)`, `deselect_all_cards()`, `get_selected_card()`, `_display_valid_actions(card)`, `refresh_selection_overlays()`, `_get_slot(slot_name)`.

---

## 11. `Shared/CardManager/PlacementValidator.gd`

- **File Path:** `Shared/CardManager/PlacementValidator.gd`
- **Inheritance & Class Name:** `class_name PlacementValidator` `extends Node`
- **Role:** **Both (Client & Server)**. Validates placement rules, computes Manhattan distances, checks ally/enemy identity, provides orthogonal slot neighbors, performs BFS reachability (`get_reachable_tiles`), and highlights valid placement slots on the Client.

### Member Variables
- `var card_manager: Node2D` — Parent `CardManager`.
- `var game_board_reference: Node2D` — `GameBoard` reference (`board_slots`).
- `var battle_manager: Node` — Resolved in `_ready()` via `get_node_or_null("../../BattleManager")`.

### Functions
- `func _ready() -> void` — Sets `battle_manager = get_node_or_null("../../BattleManager")`.
- `func initialize(manager: Node2D, board: Node2D) -> void` — Stores `card_manager` and `game_board_reference`.
- `func is_valid_card_placement(slot: Node, card: BaseCard, current_player_id: int, p1_emperor_slot: Node, p2_emperor_slot: Node) -> bool`
  - Rejects occupied slots; enforces Emperor-first rule; allows Emperor only when `active_emperor_slot == null`; allows non-Emperors within Manhattan distance `<= GameConstants.HERO_PLACEMENT_FROM_EMPEROR` (2) of allied Emperor OR orthogonally adjacent to a face-up allied `HERO`.
- `func display_valid_placements(card: Node, current_player_id: int, p1_emperor_slot: Node, p2_emperor_slot: Node)` — Client-only (`if OS.has_feature("server"): return`): highlights unoccupied valid slots in `"CardSlots"` with `"placement"`.
- `func calculate_manhattan_distance(slot1: Node2D, slot2: Node2D) -> int` — Returns `abs(pos1.x - pos2.x) + abs(pos1.y - pos2.y)` from `slot.data.grid_position`.
- `func get_slot_grid_position(slot: Node2D) -> Vector2i` — Returns `slot.data.grid_position`.
- `func is_ally_card(card1: Node2D, card2: Node2D) -> bool` — Returns `card1.is_player_card == card2.is_player_card`.
- `func is_enemy_card(card1: Node2D, card2: Node2D) -> bool` — Returns `card1.is_player_card != card2.is_player_card`.
- `func is_adjacent(slot1: Node2D, slot2: Node2D) -> bool` — Returns `calculate_manhattan_distance(slot1, slot2) == 1`.
- `func get_adjacent_slots(slot: Node2D) -> Array` — Checks 4 cardinal directions (`0..3` bounds on `game_board_reference.board_slots`) and returns valid orthogonal neighbors. *(Note: Phase 1 Effect Engine queries should query `board_slots`/adjacency dynamically without hardcoding `0..3`.)*
- `func get_reachable_tiles(start_slot: Node2D, move_range: int) -> Array` — BFS up to `move_range` across empty slots; also includes orthogonally adjacent slots occupied by an allied card that can perform `ActionType.MOVE` (for swap), without traversing past occupied slots.
- `func get_nearby_player_cards(slot: Node2D, card: Node2D = null) -> Array` — BFS up to `search_range` (default `8`) returning nearby `is_player_card` units.
