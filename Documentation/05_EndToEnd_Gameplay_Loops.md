# 05 — End-to-End Gameplay Loops & Script Cycling

This document traces the exact execution order, RPCs, signals, and state changes across Client and Server from launch through game over.

---

## 1. Boot, Connection & Lobby

1. **Server Startup:**
   - `Server.tscn` loads `ServerMain.gd._ready()`.
   - Sets `ConnectionManager.is_dedicated_server = true`.
   - Calls `NetworkInterface.setup_server_connections($BattleManager)` to bind `BattleManager` signals to Server→Client RPC emitters.
   - Calls `ConnectionManager.host_game(7777)` (`ENetMultiplayerPeer.create_server`, `max_players = 2`).
2. **Client Menu & Join:**
   - `UI/MainMenu.gd` validates player name (`ConnectionManager.set_player_name()`) and switches to `UI/LANMenu.tscn`.
   - `UI/LANMenu.gd` reads IP & port and calls `ConnectionManager.join_game(ip, port)`, then switches to `UI/ClientLobby.tscn`.
3. **Identity & Lobby Roster Sync:**
   - Server `ConnectionManager._on_mp_api_peer_connected(id)` assigns `p_num` (`1` for first client, `2` for second), stores `players[id]`, sends `assign_player_number.rpc_id(id, p_num)` (client saves `ConnectionManager.my_player_number`), and broadcasts `client_receive_initial_lobby_state`.
   - Client `_on_mp_api_connected_to_server()` sends `server_receive_player_info.rpc_id(1, player_name)`.
4. **Ready-Up & Countdown:**
   - Each `ClientLobby.gd` toggles Ready and sends `ConnectionManager.rpc_id(1, "server_set_player_ready", local_player_is_ready)`.
   - When `players.size() >= 2` and all `is_ready == true`, Server starts `_start_game_countdown_on_server(3)` → broadcasts `client_update_countdown_display(time_left)`.
   - At `0`, Server resets `_loaded_peers` / `players_loaded_count` and broadcasts `client_load_game_scene.rpc()`.
5. **Scene Load Synchronization Barrier:**
   - `ClientLobby._on_load_game_scene()` switches to `res://Main.tscn`.
   - `ClientEventHandler._ready()` wires all signals and sends `ConnectionManager.notify_server_level_loaded.rpc_id(1)`.
   - Server records each `sender_id` in `_loaded_peers`; when `players_loaded_count >= 2`, sets `game_has_started = true` and emits `all_clients_loaded_game_scene`.

---

## 2. Match Setup & Mulligan

1. `BattleManager._on_all_clients_loaded()` calls `start_new_game_setup()`:
   - Sets `current_game_phase = GamePhase.MULLIGAN`.
   - Resets `player1` & `player2` (`Player` instances) and calls `_build_server_deck(1)` & `_build_server_deck(2)`: instantiates `ServerCard.tscn` nodes named `"P_<pid>_<db_key>_<i>"`, shuffles `deck_cards`, and creates Emperor `"VedaEmperor1"` named `"P_<pid>_VedaEmperor1"`.
   - Calls `initiate_mulligan_for_player(1)` & `(2)`: pops 3 cards to `mulligan_cards` and sends `client_receive_mulligan_options.rpc_id(peer, [{key, name}, ...])`.
2. **Client Mulligan UI:**
   - `ClientEventHandler._on_mulligan_options()` creates `Card` visuals via `ClientDeck.create_visual_card()` and calls `MulliganManager.start_mulligan()`.
   - Player clicks cards to toggle return (`InputManager` → `MulliganManager.toggle_mulligan_selection()`), then clicks Confirm.
   - `ClientEventHandler._on_mulligan_confirmed()` shows `WaitingForOpponent` and calls `NetworkInterface.request_mulligan_confirm()` → `server_process_mulligan.rpc_id(1, returned_names)`.
3. **Server Mulligan Resolution:**
   - `BattleManager.execute_mulligan_resolution(player_id, returned_names)` returns rejected cards to `deck_cards`, shuffles, moves kept cards + newly drawn replacements + `emperor_card_node` into `hand_cards`, sets `setup_complete = true`, and runs `check_start_game_conditions()`.
   - Once both players complete setup:
     - `NetworkInterface.broadcast_game_start()` → `client_game_started.rpc()`.
     - Clients run `ClientEventHandler._on_game_started()` → `NetworkInterface.request_initial_hand_state()` → `server_process_hand_request.rpc_id(1)`.
     - Server responds with `client_receive_initial_hand_state.rpc_id(peer, my_cards_data, enemy_hand_count)`.
     - Server flips coin `(randi() % 2) + 1` and calls `TurnManager.start_turn(starting_player)`.

---

## 3. Turn Start, Standard Draw & Deck-Out

1. `TurnManager.start_turn(player_id)`:
   - Increments `BattleManager.game_round += 1` when `player_id == 1`.
   - Increments `player.max_ap` (cap `10`), refills `player.current_ap = player.max_ap`, resets `player.has_used_extra_draw = false`.
   - `_reset_actions_for_player(player_id)` calls `reset_action()` on that player's on-board `BaseCard`s and runs `BoardStateManager.precompute_all_movement_maps()`.
   - `BattleManager.on_turn_started(player_id)` updates `current_player_id` & `current_game_phase` and calls `broadcast_game_state()` (`client_update_game_state.rpc`).
   - Waits brief delay (`4s` on round 0, `1s` otherwise).
   - **Deck-Out / Fatigue Check:** If `player.deck_cards.is_empty()`, increments `turns_since_empty_deck`; at `>= 3`, calls `BattleManager.trigger_game_over(opponent_id)`. Otherwise resets counter to `0`.
   - `_perform_standard_draw(player_id)` draws 1 card and emits `card_added_to_hand`. `NetworkInterface._on_server_card_added` sends real `{db_key, name}` to owner and `("HIDDEN", "Unknown")` to opponent via `client_receive_card_draw.rpc_id()`.
   - Calls `broadcast_game_state()` again with updated `deck_count` / `deck_out_counter`.
2. **Client Sync:**
   - `ClientEventHandler._on_game_state_updated()` updates `current_player_id`, `current_ap`, `max_ap`, `game_round`, `ClientDeck`, `ClientEnemyDeck`, resets local turn visuals when `active_player` changes, and recomputes maps.
   - `TurnInfoDisplay._on_game_state_updated()` refreshes the HUD text.

---

## 4. Card Placement (2-Step Handshake)

1. **Drag & Drop:** `InputManager` emits `card_drag_initiated` → `CardManager.start_drag()` highlights valid slots via `PlacementValidator.display_valid_placements()`. On mouse release, `CardManager` emits `card_drag_placement_attempted(card, slot)`.
2. **Validation Step:** `ClientEventHandler._on_placement_attempted()` returns the card visually to `PlayerHand`, locks input (`is_awaiting_placement_choice = true`), sends `server_validate_placement.rpc_id(1, db_key, slot_name)`, and awaits `NetworkInterface.placement_validation_result`.
   - Server `ActionValidator.validate_play_card()` checks: valid slot → Emperor-first rule → AP → unoccupied → Manhattan distance `<= 2` from allied Emperor or orthogonal adjacency to face-up allied Hero.
   - If invalid, Client shows error in `TurnInfoDisplay` and unlocks input.
3. **Face-Up / Set-Down Choice & Execution:**
   - If Emperor, Client auto-submits `face_down = false`. Otherwise `PlacementChoice.show_prompt(card)` prompts Face-Up / Set-Down / Cancel.
   - Client sends `server_process_play_card.rpc_id(1, db_key, slot_name, is_face_down)`.
   - Server `BattleManager.execute_play_card()` re-validates, deducts AP, updates `emperor_on_board` / `emperor_position` if Emperor, sets `is_face_down`, places card (or `snare_in_slot` for Snares), consumes `ENTER` actions, and emits `unit_placed_on_board` (`client_handle_placement.rpc`, masked if face-down) + `broadcast_game_state()`.
   - Client `_on_unit_placed()` places the local `Card` or pops/initializes an `EnemyHand` dummy, plays `"place_on_board"`, transitions to `ON_BOARD_IDLE`, and recomputes maps.

---

## 5. Movement & Ally Swapping

1. Player single-clicks an allied board card → `InputManager` timer (`0.16s`) expires → `CardSelectionManager.select_card_on_board()` reads `BoardStateManager.movement_map` and `attack_map` to draw blue/red slot circles.
2. Player clicks a blue circle → `InputManager` emits `board_card_move_intent` → Client sends `server_process_move_request.rpc_id(1, card.name, slot.name)`.
3. Server `ActionValidator.validate_move()` verifies ownership, `MOVE` action, `movement_map[card.name][slot.name]`, and ally `MOVE` availability if occupied.
4. `BattleManager.execute_move()` moves or swaps via `CardMovementSystem` and emits `unit_moved` (`client_handle_move.rpc`) → Client mirrors move/swap and recomputes maps.

---

## 6. Active Flip (Face-Down → Face-Up)

1. Player double-clicks a face-down allied card within `0.16s` (`ClickTimer`) → `InputManager` emits `card_double_clicked_on_board_intent` → Client sends `server_process_flip_request.rpc_id(1, card.name)`.
2. Server `ActionValidator.validate_flip()` checks ownership, `current_ap >= 1`, and `is_face_down == true`.
3. `BattleManager.execute_player_flip()` deducts 1 AP, calls `card.flip_card(true, PLAYER_CHOICE)` (triggering On-Faceup and granting Attack on first flip-up this turn), emits `unit_flipped` (`client_handle_flip.rpc` with revealed stats/art), and calls `broadcast_game_state()`.
4. Client `_on_unit_flipped()` calls `sync_state_from_data()` and queues `CombatUtil.queue_flip()`.

---

## 7. Combat, Reveal & Death

1. Player clicks a red attack circle → `InputManager` emits `attack_intent` → Client sends `server_process_attack_request.rpc_id(1, attacker.name, defender.name)`.
2. Server `ActionValidator.validate_attack()` checks ownership, `ATTACK` action, enemy status, Manhattan distance `<= current_attack_range`, and `defender.current_health > 0`.
3. `BattleManager.execute_attack()`:
   - If `defender.is_face_down`, temporarily mutes `card_flipped`, flips with `TriggerSource.COMBAT_REVEAL` (no On-Faceup), and packs `reveal_data`.
   - Applies `defender.take_damage(attacker.current_attack)` and `attacker.take_damage(defender.current_attack)` (if `defender.can_retaliate`).
   - Emits `unit_attack_initiated` (`client_handle_attack.rpc`) with final HPs, death booleans, and `reveal_data`.
   - Consumes `ATTACK` (all remaining actions), runs `handle_unit_death()`, and runs `check_for_game_over()`.
4. Client `CombatUtil._play_combat_sequence()` plays sequentially:
   - Syncs `reveal_data` on defender → directional swing animation → `attack_impact_moment` updates attacker HP → animation finish → defender reveal flip (`_play_flip_animation`) if face-down → `_kill_unit()` dissolve animation & `queue_free()` for dead units → refreshes maps & overlays.

---

## 8. Extra Draw, End Turn & Game Over

- **Extra Draw:** Clicking `%Deck` → `deck_draw_card_intent` → `server_process_extra_draw.rpc_id(1)` → `ActionValidator.validate_extra_draw()` → draws 1 card, increments `extra_draw_cost` (+2, cap 10), broadcasts draw & state.
- **End Turn:** Clicking `%TurnEndButton` → `server_process_end_turn.rpc_id(1)` → `BattleManager.execute_end_turn()` (requires `emperor_on_board`) → `TurnManager.end_turn()` → `start_turn(next_player)`.
- **Game Over:** Triggered when an Emperor reaches `<= 0` HP or a player starts 3 consecutive turns with an empty deck (`turns_since_empty_deck >= 3`). Server emits `client_handle_game_over.rpc(winner_id)` and Clients display Victory/Defeat/Draw and lock input.
