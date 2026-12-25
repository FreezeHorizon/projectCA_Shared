# 03. Server Implementation (`projectCA - Server`)

This document describes the authoritative dedicated server implementation located in `C:\Users\Jacky\Desktop\projectCA - Server`, covering project configuration, scene hierarchy, active gameplay scripts, dynamically instantiated server entities, and legacy/unused scripts.

---

## 1. Project Configuration & Scene Hierarchy

### 1.1 `project.godot`
- **File Path:** `res://project.godot` (`C:\Users\Jacky\Desktop\projectCA - Server\project.godot`)
- **Role:** Godot 4.8 project configuration (`config_version=5`) for the dedicated server (`projectCA_Server`).
- **Application Settings:**
  - `config/name="projectCA_Server"`
  - `run/main_scene="uid://ic20xjsopd8v"` (`res://Server.tscn`)
  - `config/features=PackedStringArray("4.8", "GL Compatibility")`
  - `config/icon="res://icon.svg"`
- **Autoload Singletons (`[autoload]`):**
  - `GameConstants="*res://Shared/CardManager/GameConstants.gd"` — Shared enums (`CardType`, `Faction`, `TriggerSource`, `PlacementReply`) and constants (`EMPEROR_MOVE_RANGE`, `HERO_PLACEMENT_FROM_EMPEROR`).
  - `CardDatabase="*res://Shared/CardDatabase.gd"` — Central card definition registry (`CARDS`, `get_card_data()`).
  - `ConnectionManager="*res://Shared/ConnectionManager.gd"` — ENet networking, player/peer mapping, lobby readiness, scene-load barrier (`all_clients_loaded_game_scene`).
  - `NetworkInterface="*res://Shared/NetworkInterface.gd"` — Server/client RPC bridge connecting `BattleManager` signals to client RPCs and routing incoming client RPCs to `BattleManager`.
  - `_mcp_game_helper="*res://addons/godot_ai/runtime/game_helper.gd"` — Editor/runtime MCP helper plugin autoload.
- **Editor & Rendering:**
  - `editor/run/main_run_args="--server"`
  - `editor_plugins/enabled`: `res://addons/godot_ai/plugin.cfg`, `res://addons/script-ide-2.2.3/addons/script-ide/plugin.cfg`
  - `rendering/renderer/rendering_method` & `.mobile`: `"gl_compatibility"`

### 1.2 `Server.tscn`
- **File Path:** `res://Server.tscn` (`uid://ic20xjsopd8v`)
- **Role:** Main authoritative server scene launched on startup. Wires server-specific managers (`ServerMain`, `BattleManager`, `CardManagerServer`, `GameBoardServer`, `TurnManager`) with `Shared/` rule systems (`ActionValidator`, `CardMovementSystem`, `BoardStateManager`, `PlacementValidator`).
- **Node Hierarchy:**
```text
Server (Node)                                   [res://ServerMain.gd]
├── BattleManager (Node)                        [res://BattleManager.gd]
├── ActionValidator (Node)                      [res://Shared/CardManager/ActionValidator.gd]
├── CardManager (Node2D)                        [res://Server/CardManagerServer.gd]
│   ├── CardMovementSystem (Node)               [res://Shared/CardManager/CardMovementSystem.gd]
│   ├── BoardStateManager (Node)                [res://Shared/CardManager/BoardStateManager.gd]
│   └── PlacementValidator (Node)               [res://Shared/CardManager/PlacementValidator.gd]
├── GameBoard (Node2D)                          [res://Server/GameBoardServer.gd]
├── TurnManager (Node)                          [res://Server/TurnManager.gd]
└── DevControlsLayer (CanvasLayer)              [temporary Reset Server + Copy IPv4 UI]
    ├── ... / CopyIpButton (Button)      ──pressed──▶ ServerMain.on_copy_ip_button_pressed()
    └── ... / ResetServerButton (Button) ──pressed──▶ ServerMain.on_reset_server_button_pressed()
```
- **Dynamically Instantiated Server Scenes:**
  - `res://Server/ServerCard.tscn` (`uid://mac1ojfloj0c`):
    - `ServerCard` (`Node2D`, `res://Server/ServerCard.gd`)
      - `CardStateMachine` (`Node`, `res://Shared/CardStates/CardStateMachine.gd`)
  - `res://Server/ServerCardSlot.tscn` (`uid://qcb0j67clwmq`):
    - `ServerCardSlot` (`Node2D`, `res://Server/ServerCardSlot.gd`)

---

## 2. Core Server Scripts

### 2.1 `ServerMain.gd`
- **File Path:** `res://ServerMain.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** Dual-mode root bootstrap script for `Server.tscn`:
  1. **Master Lobby Server (default, port `7777`):** Hosts the Room Browser (`ConnectionManager.host_master_lobby_server(7777, 64)`), listens for worker heartbeats on localhost UDP port `7776`, manages an **always-warm pre-spawned room worker pool** (`ROOM_PORT_START = 7778`..`ROOM_PORT_END = 7780` on `playit.gg`, or `7778..7781` = 4 rooms in `--local` mode), generates 5-character room codes, validates room passwords, claims ready standby workers instantly on "Create Room" (0ms spin-up wait), and automatically spawns a fresh replacement worker whenever a match room closes or finishes.
  2. **Room Worker Server (`--room-port=<port> --room-code=<code> --master-udp-port=7776 [--pooled]`):** Runs a single authoritative 1v1 `BattleManager` match on its assigned port and sends 1s UDP status heartbeats (`players`, `status`) back to Master. Pooled standby workers (`--pooled`) stay alive indefinitely while `worker_ever_had_player == false`, then cleanly send `"Closed"` and exit `2.0s` after a finished match empties (`GamePhase.GAME_OVER`) or `5.0s` after all players disconnect so Master immediately respawns a fresh worker.
- **Forfeit & Mid-Match Disconnects (`BattleManager.gd`):** `handle_forfeit_request(player_num)` ends the match with `reason = "forfeit"`; `on_player_peer_disconnected()` awards Victory (`reason = "opponent_disconnected"`) if a player drops mid-match.
- **Pre-Warmed Room Pool Details (`ServerMain.gd`):**
  - `ensure_warm_room_pool()` spawns a `--pooled` headless worker on every unused port in `ROOM_PORT_START..get_room_port_end()` at startup, on worker `"Closed"` heartbeats, and inside `cleanup_stale_rooms()`.
  - Ready pooled rooms appear sorted by port in `RoomBrowser` as `Open Room 1..N` (`0/2 Waiting`) so players can click **Join** immediately without creating a room first.
  - `handle_create_room_request()` claims an unclaimed empty pooled room via `find_available_pooled_room_code()`, updates its name/host/password in place (preserving its bound `room_code` and `port`), and replies immediately with `client_receive_room_join_approved` (no `0.6s` spawn wait when `is_ready == true`). Abandoned custom claims revert back to `Open Room N` after `WORKER_CLAIMED_UNJOINED_RESET_SEC` (`20.0s`).
  - Public `playit.gg` endpoints cover `7777` (Master) + `7778–7780` (3 match rooms). Adding a 5th `playit.gg` tunnel for `7781` and registering `7781` in `PUBLIC_ROOM_ENDPOINTS` automatically scales the public warm pool to 4 concurrent rooms.

#### Variables
| Declaration | Type | Description & Integration |
| :--- | :--- | :--- |
| `@onready var battle_manager` | Untyped (`Node` / `BattleManager` at `$BattleManager`) | Reference to the child `BattleManager` node passed to `NetworkInterface.setup_server_connections()`. |
| `@onready var server_status_label` | `Label` | Displays `"Server running on port <port>"`, `"Failed to bind port <port>"`, or `"Resetting server..."`. |
| `@onready var reset_server_button` | `Button` | Temporary dev button that resets lobby/connection state and reloads `Server.tscn`. |

#### Functions
- `func _ready()`
  - **Responsibilities:** Prints `"Server Root Node Ready."`, sets `ConnectionManager.is_dedicated_server = true`, connects `BattleManager` signals to `NetworkInterface` via `NetworkInterface.setup_server_connections(battle_manager)`, calls `ConnectionManager.host_game()` (binds ENet server on `DEFAULT_PORT = 7777`), and updates `server_status_label`.
  - **Callers:** Godot Engine lifecycle (`_ready`).
  - **Callees:** `NetworkInterface.setup_server_connections()`, `ConnectionManager.host_game()`.
  - **State Mutations:** `ConnectionManager.is_dedicated_server = true`; initializes `NetworkInterface.battle_manager` and signal bindings; sets `ConnectionManager.connection_status = HOSTING_SERVER`.
- `func on_reset_server_button_pressed() -> void`
  - **Responsibilities:** Temporary dev reset handler — stops/frees any running `ConnectionManager._countdown_timer`, clears `_loaded_peers` / `players_loaded_count` / `game_has_started`, calls `ConnectionManager.disconnect_from_game()`, and reloads `Server.tscn` so clients can reconnect without relaunching the server project.

---

### 2.2 `BattleManager.gd`
- **File Path:** `res://BattleManager.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** Central authoritative match state machine and action executor on the server. Owns `Player` instances (`player1`, `player2`), builds decks, orchestrates mulligan, validates and executes all player actions (play card, move/swap, attack, flip, extra draw, end turn), handles unit death cleanup and game-over checks, and emits signals consumed by `NetworkInterface` to broadcast RPCs to clients.

#### Enums & Constants
| Member | Definition | Meaning & Usage |
| :--- | :--- | :--- |
| `enum GamePhase` | `{ SETUP, MULLIGAN, PLAYER_TURN, OPPONENT_TURN, GAME_OVER }` | Tracks high-level match phase (`current_game_phase`). `PLAYER_TURN` corresponds to P1, `OPPONENT_TURN` corresponds to P2. |
| `const OVERALL_MAX_AP` | `int = 10` | Maximum AP cap checked by `TurnManager.start_turn()`. |
| `const EXTRA_DRAW_COST_INCREMENT` | `int = 2` | AP cost increase applied after each `execute_extra_draw()`. |
| `const EXTRA_DRAW_COST_MAX` | `int = 10` | Maximum AP cost cap for `player.extra_draw_cost`. |
| `const INITIAL_MULLIGAN_CARDS_DRAWN` | `int = 3` | Number of cards drawn from deck during `initiate_mulligan_for_player()`. |
| `const TARGET_HAND_SIZE_AFTER_MULLIGAN` | `int = 3` | Intended target hand size post-mulligan (excluding Emperor; currently informational). |

#### Signals
All active signals are connected by `NetworkInterface.setup_server_connections(battle_manager)` (except `combat_log_message`, which is emitted locally):
- `signal combat_log_message(message: String)` — Emitted on player flip (`execute_player_flip`) for combat log reporting.
- `signal card_added_to_hand(card_node: BaseCard, for_player_id: int)` — Emitted on `execute_extra_draw()` and `TurnManager._perform_standard_draw()`. Connected to `NetworkInterface._on_server_card_added`, which sends real card data to the owner and `"HIDDEN"`/`"Unknown"` ghost draw data to the opponent via `client_receive_card_draw`.
- `# signal game_over(winner_id: int)` — Commented out in source; `trigger_game_over()` calls `NetworkInterface.broadcast_game_over(winner_id)` directly instead.
- `signal unit_moved(card_that_moved: BaseCard)` — Emitted in `execute_move()` (once for move, twice for swap). Connected to `NetworkInterface._on_server_unit_moved` -> `client_handle_move.rpc`.
- `signal unit_attack_initiated(attacker: BaseCard, defender: BaseCard, atk_hp: int, def_hp: int, atk_dead: bool, def_dead: bool, reveal_data: Dictionary)` — Emitted in `execute_attack()`. Connected to `NetworkInterface._on_server_unit_attack_initiated` -> `client_handle_attack.rpc`.
- `signal unit_flipped(card_that_flipped: BaseCard)` — Emitted in `_on_any_card_flipped()`. Connected to `NetworkInterface._on_server_unit_flipped` -> `client_handle_flip.rpc`.
- `signal unit_placed_on_board(card_node: BaseCard)` — Emitted in `execute_play_card()` (before Battlecry resolves so slot coordinates are always valid). Connected to `NetworkInterface._on_server_unit_placed` -> `client_handle_placement.rpc`.
- `signal board_units_synced(units_snapshot: Array)` — Emitted via `broadcast_board_units_sync()` (which also refreshes `card_manager.board_state.precompute_all_movement_maps()` so server move maps never go stale after effect-driven deaths/teleports) after placements, moves, flips, attacks, spell casts, turn starts, and turn ends so effect mutations (Battlecry damage/buffs, Deathrattles, Charge/action refreshes via `can_move`/`can_attack`/`can_flip`, `owner_player_id` team swaps, `slot_name` effect relocations, active statuses, equipped `artifact` snapshot with bonus ATK/HP & remaining turns, timed Ploy expiry) stay synchronized on clients. Connected to `NetworkInterface.on_server_board_units_synced` -> `client_sync_board_units.rpc`.
- `signal effect_damage_step(target_name: String, damage_amount: int, new_hp: int, is_dead: bool, shield_popped: bool)` — Emitted per 1-damage bounce via `effect_manager.split_damage_step_handler` (`on_effect_split_damage_step()`) so split-damage effects (`Dullahan`, `Diwe`, `Purge`) relay individual `-1` hits sequentially to clients (`CombatUtil.play_effect_damage_step()`).
- `BattleManager.configure_effect_manager()` also wires live `EffectManager` handlers (`live_draw_handler`, `live_add_to_hand_handler`, `zone_manager.hand_card_cost_changed_handler`) so effect-driven draws (`Fene`, `Inguma`, `Cherufe`), random card generation (`Puppeteer: Happy`, `Wizard: Cid`, `Blacksmith: Engel`), and hand cost reductions (`Waillepen`) sync directly into live `Player.hand_cards` and `broadcast_game_state()` (`hand_card_costs`, which also reflects continuous cost auras like `Orphidon`).
- `execute_move()` notifies `effect_manager.notify_unit_moved()` after normal moves and ally swaps (`Cain`) and broadcasts `broadcast_board_units_sync()`.
- `execute_play_card(dragged_card, target_slot, is_face_down, target_card_names = [])` resolves player-selected Battlecry targets (or authoritatively auto-selects when a mandatory Battlecry has a sole valid candidate) and forwards them into `EffectManager.resolve_card_entry_or_flip()`. When placing an Emperor, it also sets `emperor_skill_used[current_player_id] = true` so the Emperor Skill enters on cooldown on its placement turn (matching summoning sickness).
- `signal spell_cast(caster_id: int, card_node: BaseCard, target_card_name: String)` — Emitted in `handle_cast_spell_request()` after validating and activating a Spell via `EffectManager.trigger_spell_activation()`. Connected to `NetworkInterface.on_server_spell_cast` -> `client_handle_spell_cast.rpc`.
- `signal game_state_updated(state: Dictionary)` — Emitted in `broadcast_game_state()`. Connected to `NetworkInterface._on_server_game_state_updated` -> `client_update_game_state.rpc`.

#### Effect Engine Integration (`EffectManager` & `ActionValidator`)
- `BattleManager` owns `effect_manager: EffectManager` (configured via `configure_effect_manager()`, using named callback `on_effect_ap_changed()` for `zone_manager.ap_changed_handler`).
- `_build_server_deck()` reads each player's validated custom deck from `ConnectionManager.get_deck_payload_for_player(player_id)` (`DeckData` + `DeckValidator`), sets their chosen Emperor and LP 4-Curse Queue order (`set_lp_queue`), and falls back cleanly to `DeckValidator.create_starter_veda_deck()` (P1) / `DeckValidator.create_starter_lp_deck()` (P2) when no valid deck payload is present (e.g., direct headless tests).
- `execute_play_card()`, `execute_player_flip()`, `execute_attack()`, `handle_unit_death()`, `handle_emperor_skill_request()`, `on_turn_started()`, and `on_turn_ended()` (called from `TurnManager.end_turn()`) all route through `EffectManager` (`resolve_card_entry_or_flip`, `apply_charge_if_eligible`, `damage_system.apply_combat_damage` with simultaneous retaliation and `ON_ATTACK` triggers, single-execution guarded `handle_unit_lethal`, `resolve_emperor_skill`, `on_turn_start`/`on_turn_end`).
- `handle_emperor_skill_request()` validates turn ownership, once-per-turn usage (`emperor_skill_used`), Emperor presence on board, active `PLAYER_ACTIVATION` effect (`CardData.has_active_emperor_skill()`), status eligibility (`can_use_emperor_skill()`), target validity for targeted skills, and AP cost (`CardData.get_emperor_skill_ap_cost()`, default `2` AP), deducting AP before resolving the skill and broadcasting state + board snapshots.
- `ActionValidator` enforces `StatusSystem` rules (`SEALED` on flip, `GROUNDED`/`PARALYZED`/`SLUMBER`/`CANNOT_MOVE` on move/swap, `BLINDNESS`/`CANNOT_ATTACK`/`INVISIBILITY`/`TAUNT` on attack), recomputes live `precompute_unit_options(card)` during `validate_move()` so vacated slots from effect kills are immediately traversable, blocks Spells/Artifacts from board-slot unit placement (`validate_play_card`), and validates Spell casting (`validate_cast_spell`: Spell type, Emperor on board, effective AP cost).

#### Variables (`@onready` & `var`)
| Declaration | Type | Initial Value / Source | Description & Integration |
| :--- | :--- | :--- | :--- |
| `action_validator` (`@onready`) | `Node` | `get_node_or_null("../ActionValidator")` | Reference to `Shared/CardManager/ActionValidator.gd` used to validate plays, flips, extra draws, moves, and attacks. |
| `card_manager` (`@onready`) | `Node2D` | `get_node_or_null("../CardManager")` | Reference to `Server/CardManagerServer.gd` (owns instantiated `ServerCard` children, `movement`, `board_state`, `placement`, `emperor_position`, `game_board_reference`). |
| `dummy_player` | `Node` | `null` | Unused legacy placeholder variable. |
| `turn_manager` (`@onready`) | `Node` | `get_node_or_null("../TurnManager")` | Reference to `Server/TurnManager.gd`, initialized in `_ready()`. |
| `player1` (`@onready`) | `Player` | `Player.new()` | `Shared/Player.gd` state container for Player 1 (`player_id = 1`). |
| `player2` (`@onready`) | `Player` | `Player.new()` | `Shared/Player.gd` state container for Player 2 (`player_id = 2`). |
| `current_game_phase` | `GamePhase` | `GamePhase.SETUP` | Current phase of the match. |
| `current_player_id` | `int` | `0` | Active turn player (`0`: none, `1`: P1, `2`: P2). Checked by `NetworkInterface.server_process_extra_draw` and request handlers. |
| `game_round` | `int` | `0` | Current round counter incremented in `TurnManager.start_turn(1)`. |
| `is_processing_turn_start` | `bool` | `false` | Flag declared for turn-start processing (not currently mutated/read in `BattleManager.gd`). |
| `is_waiting_for_placement_choice` | `bool` | `false` | Flag declared for placement-choice waiting (not currently mutated/read in `BattleManager.gd`). |

#### Functions
- `func _ready() -> void`
  - **Responsibilities:** Initializes `turn_manager` with `self`, sets `player1.player_id = 1` and `player2.player_id = 2`, and connects `ConnectionManager.all_clients_loaded_game_scene` to `_on_all_clients_loaded`.
  - **Callees:** `turn_manager.initialize()`, `ConnectionManager.all_clients_loaded_game_scene.connect()`.
- `func get_current_player() -> Player`
  - **Responsibilities:** Returns `player1` if `current_player_id == 1`, `player2` if `current_player_id == 2`, else `null`.
  - **Callers:** `execute_player_flip()`, `execute_extra_draw()`, `execute_play_card()`.
- `func broadcast_game_state()`
  - **Responsibilities:** Packs a state dictionary (`round`, `active_player`, and `p1`/`p2` sub-dictionaries containing `ap`, `max_ap`, `deck_count`, `deck_out_counter` from `turns_since_empty_deck`, `draw_cost` from `extra_draw_cost`, `extra_draw_used` from `has_used_extra_draw`, `emperor_skill_used`, and `player_curse_queue`) and emits `game_state_updated`.
  - **Callers:** `on_turn_started()`, `execute_player_flip()`, `execute_extra_draw()`, `execute_play_card()`, `TurnManager.start_turn()`.
  - **Signals/RPCs:** Emits `game_state_updated(state)` -> `NetworkInterface.client_update_game_state.rpc(state)`.
- `func server_draw_card(player_id: int) -> BaseCard`
  - **Responsibilities:** Fetches `Player` via `get_player_by_id(player_id)` and pops/returns the front `BaseCard` from `player.deck_cards`, or `null` if empty.
  - **Callers:** `execute_mulligan_resolution()`, `execute_extra_draw()`, `TurnManager._perform_standard_draw()`.
- `func _connect_card_signals(card_node: BaseCard)`
  - **Responsibilities:** Safely connects `card_node.died` -> `_on_card_confirmed_death.bind(card_node)` and `card_node.card_flipped` -> `_on_any_card_flipped` (avoiding duplicate connections).
  - **Callers:** `execute_mulligan_resolution()`, `execute_extra_draw()`, `execute_play_card()`, `TurnManager._perform_standard_draw()`.
- `func _on_card_confirmed_death(card_that_died: BaseCard)`
  - **Responsibilities:** Signal handler for `BaseCard.died`; validates instance and delegates cleanup to `handle_unit_death(card_that_died)`.
- `func _on_any_card_flipped(card_instance: BaseCard, is_now_face_up: bool)`
  - **Responsibilities:** Signal handler for `BaseCard.card_flipped`; logs flip and emits `unit_flipped(card_instance)`.
  - **Signals/RPCs:** Emits `unit_flipped` -> `NetworkInterface.client_handle_flip.rpc()`.
- `func _on_all_clients_loaded()`
  - **Responsibilities:** Connected to `ConnectionManager.all_clients_loaded_game_scene`; calls `start_new_game_setup()`.
- `func start_new_game_setup()`
  - **Responsibilities:** Sets `current_game_phase = GamePhase.MULLIGAN`, resets `max_ap`, `current_ap`, `emperor_on_board`, `setup_complete`, `deck_cards`, `hand_cards`, and `mulligan_cards` on `player1` and `player2`, builds both decks, and initiates mulligan for both players.
  - **Callees:** `_build_server_deck(1)`, `_build_server_deck(2)`, `initiate_mulligan_for_player(1)`, `initiate_mulligan_for_player(2)`.
- `func _build_server_deck(player_id: int)`
  - **Responsibilities:** Instantiates 10 `res://Server/ServerCard.tscn` nodes from hardcoded `deck_list` (`["Bilwis", "Irad", "Erge", "Ereshkigal", "Aesma", ...]`), names each `"P_<player_id>_<card_name>_<i>"`, initializes from `CardDatabase.get_card_data(card_name)`, sets `is_player_card = (player_id == 1)`, adds as child of `card_manager`, appends to `player_obj.deck_cards`, and shuffles `deck_cards`. Also instantiates Emperor `"VedaEmperor1"` named `"P_<player_id>_VedaEmperor1"`, attaches it to `card_manager`, and assigns `player_obj.emperor_card_node`.
- `func check_start_game_conditions() -> void`
  - **Responsibilities:** Checks if both `player1.setup_complete` and `player2.setup_complete` are true. If so, calls `NetworkInterface.broadcast_game_start()`, flips a coin `(randi() % 2) + 1` for `starting_player`, and calls `turn_manager.start_turn(starting_player)`.
  - **Callers:** `execute_mulligan_resolution()`.
  - **Signals/RPCs:** `NetworkInterface.broadcast_game_start()` -> `client_game_started.rpc()`.
- `func check_for_game_over()`
  - **Responsibilities:** Checks `_is_emperor_alive(player1)` and `_is_emperor_alive(player2)`; calls `trigger_game_over(0)` on simultaneous death, `trigger_game_over(2)` if P1 dead, or `trigger_game_over(1)` if P2 dead.
  - **Callers:** `execute_attack()`.
- `func _is_emperor_alive(player: Player) -> bool`
  - **Responsibilities:** Returns `true` if `player.emperor_card_node` is valid and `current_health > 0`, otherwise `false`.
- `func trigger_game_over(winner_id: int)`
  - **Responsibilities:** Sets `current_game_phase = GamePhase.GAME_OVER` and calls `NetworkInterface.broadcast_game_over(winner_id)`.
  - **Callers:** `check_for_game_over()`, `TurnManager.start_turn()` (deck-out).
  - **Signals/RPCs:** `NetworkInterface.broadcast_game_over(winner_id)` -> `client_handle_game_over.rpc(winner_id)`.
- `func initiate_mulligan_for_player(player_id: int) -> void`
  - **Responsibilities:** Pops up to `INITIAL_MULLIGAN_CARDS_DRAWN` (3) cards from `player_obj.deck_cards`, stores them in `player_obj.mulligan_cards`, and calls `NetworkInterface.notify_client_mulligan_start(player_id, mulligan_nodes)`.
  - **Signals/RPCs:** Triggers `client_receive_mulligan_options.rpc_id(...)`.
- `func get_player_by_id(id: int) -> Player`
  - **Responsibilities:** Returns `player1` (`id == 1`), `player2` (`id == 2`), or `null`.
- `func on_turn_started(player_id: int)`
  - **Responsibilities:** Updates `current_player_id = player_id`, sets `current_game_phase` to `PLAYER_TURN` (P1) or `OPPONENT_TURN` (P2), and calls `broadcast_game_state()`.
  - **Callers:** `TurnManager.start_turn()`.
- `func execute_mulligan_resolution(player_id: int, returned_card_names: Array) -> void`
  - **Responsibilities:** Partitions `player_data.mulligan_cards` by whether `card.name in returned_card_names`, clears `mulligan_cards`, returns rejected cards to `deck_cards` and shuffles, moves kept cards to `hand_cards` (connecting signals), draws `cards_to_return.size()` replacements via `server_draw_card()` into `hand_cards` (connecting signals), appends `player_data.emperor_card_node` to `hand_cards` (connecting signals), sets `player_data.setup_complete = true`, and invokes `check_start_game_conditions()`.
  - **Callers:** `NetworkInterface.server_process_mulligan()`.
- `func execute_end_turn(requesting_player_id: int = -1)`
  - **Responsibilities:** Rejects if `requesting_player_id != -1` and `requesting_player_id != current_player_id`, or if `requesting_player_id != -1` and `!player_obj.emperor_on_board`. Otherwise calls `turn_manager.end_turn(current_player_id)`.
  - **Callers:** `NetworkInterface.server_process_end_turn()`.
- `func execute_player_flip(card_node: BaseCard)`
  - **Responsibilities:** Validates `card_node` via `action_validator.validate_flip(current_player_obj, card_node)`, deducts 1 AP (`current_player_obj.current_ap -= 1`), calls `card_node.flip_card(true, GameConstants.TriggerSource.PLAYER_CHOICE)`, emits `combat_log_message`, and calls `broadcast_game_state()`.
  - **Callers:** `handle_flip_request()`.
  - **Signals/RPCs:** `card_node.card_flipped` -> `unit_flipped` -> `client_handle_flip.rpc`; `combat_log_message`; `game_state_updated`.
- `func execute_extra_draw() -> void`
  - **Responsibilities:** Ensures phase is `PLAYER_TURN` or `OPPONENT_TURN`, validates via `action_validator.validate_extra_draw(current_player_obj)`, deducts `extra_draw_cost` from `current_ap`, sets `has_used_extra_draw = true`, draws 1 card via `server_draw_card(current_player_id)`, appends to `hand_cards`, connects card signals, emits `card_added_to_hand(new_card, current_player_id)`, increments `extra_draw_cost` by `EXTRA_DRAW_COST_INCREMENT` capped at `EXTRA_DRAW_COST_MAX`, and calls `broadcast_game_state()`.
  - **Callers:** `NetworkInterface.server_process_extra_draw()`.
  - **Signals/RPCs:** `card_added_to_hand` -> `client_receive_card_draw.rpc_id`; `game_state_updated`.
- `func handle_attack_request(player_num: int, atk_name: String, def_name: String)`
  - **Responsibilities:** Verifies `current_player_id == player_num`, resolves `attacker` and `defender` via `card_manager.get_node_or_null(...)`, validates via `action_validator.validate_attack(player_obj, attacker, defender)`, and calls `execute_attack(attacker, defender)`.
  - **Callers:** `NetworkInterface.server_process_attack_request()`.
- `func execute_attack(attacker: BaseCard, defender: BaseCard) -> void`
  - **Responsibilities:** If `defender.is_face_down`, temporarily disconnects `_on_any_card_flipped`, flips `defender` with `TriggerSource.COMBAT_REVEAL`, reconnects `_on_any_card_flipped`, and builds `reveal_data` (`db_key`, `name`, `current_attack`, `base_health`, `atlasPath`, `atlasRegion`). Computes `dmg_to_def = attacker.current_attack` and `dmg_to_atk = defender.current_attack` (if `defender.can_retaliate`), applies `take_damage()` to both, emits `unit_attack_initiated`, consumes `attacker.use_action(BaseCard.ActionType.ATTACK, GameConstants.TriggerSource.PLAYER_CHOICE)`, runs `handle_unit_death()` for dead units, and calls `check_for_game_over()`.
  - **Callers:** `handle_attack_request()`.
  - **Signals/RPCs:** Emits `unit_attack_initiated` -> `NetworkInterface.client_handle_attack.rpc`.
- `func execute_move(card_to_move: BaseCard, target_slot: Node2D) -> void`
  - **Responsibilities:** If `target_slot` is unoccupied, moves via `card_manager.movement.move_card_to_slot(card_to_move, target_slot)`, emits `unit_moved(card_to_move)`, and transitions `card_to_move.state_machine` through `MOVING` -> `ON_BOARD_IDLE` (falling back to `use_action(MOVE)` if state machine invalid). If `target_slot` is occupied by an ally (`card_manager.placement.is_ally_card`) that can perform `ActionType.MOVE`, calls `card_manager.movement.swap_card_positions(card_to_move, ally_card_in_target_slot)` and emits `unit_moved` for both cards.
  - **Callers:** `handle_move_request()`.
  - **Signals/RPCs:** Emits `unit_moved` -> `NetworkInterface.client_handle_move.rpc`.
- `func execute_play_card(dragged_card: BaseCard, target_slot: Node2D, is_face_down: bool = false) -> void`
  - **Responsibilities:** Re-validates via `action_validator.validate_play_card(get_current_player(), dragged_card, target_slot)`. On `SUCCESS`, deducts `dragged_card.current_cost` AP, removes `dragged_card` from `hand_cards`, sets `emperor_on_board = true` and `card_manager.emperor_position[current_player_id - 1] = target_slot` if Emperor, sets `is_face_down` and `is_entering_board_face_down` while muting `_on_any_card_flipped`, places card (into `target_slot.snare_in_slot` for Ploy subtype `"Snare"`, otherwise via `card_manager.movement.place_card_in_slot`), transitions `dragged_card.state_machine` to `State.ON_BOARD_ENTER` with `TriggerSource.PLAYER_CHOICE`, connects signals, emits `unit_placed_on_board(dragged_card)`, and calls `broadcast_game_state()`.
  - **Callers:** `handle_play_card_request()`.
  - **Signals/RPCs:** Emits `unit_placed_on_board` -> `client_handle_placement.rpc`; `game_state_updated`.
- `func handle_initial_hand_request(peer_id: int)`
  - **Responsibilities:** Resolves `player_num` via `ConnectionManager.get_player_num_for_peer_id(peer_id)`, serializes `my_player.hand_cards` (`{"key": card.get_database_key(), "name": card.name}`), computes `enemy_hand_count`, and sends `NetworkInterface.client_receive_initial_hand_state.rpc_id(peer_id, my_cards_data, enemy_hand_count)`.
  - **Callers:** `NetworkInterface.server_process_hand_request()`.
- `func handle_play_card_request(player_id: int, card_key: String, slot_name: StringName, is_face_down: bool)`
  - **Responsibilities:** Verifies `current_player_id == player_id`, finds first matching card in `player_obj.hand_cards` by `get_database_key() == card_key` and slot via `card_manager.game_board_reference.get_slot_by_name(slot_name)`, then calls `execute_play_card(card_to_play, target_slot, is_face_down)`.
  - **Callers:** `NetworkInterface.server_process_play_card()`.
- `func handle_placement_validation_request(peer_id: int, player_num: int, card_key: String, slot_name: StringName)`
  - **Responsibilities:** Resolves card in `player_obj.hand_cards` and slot on board; checks turn (`NOT_YOUR_TURN` if inactive) or calls `action_validator.validate_play_card()`, defaulting to `CARD_NOT_FOUND` if missing; sends `NetworkInterface.send_validation_response(peer_id, result_code)`.
  - **Callers:** `NetworkInterface.server_validate_placement()`.
  - **Signals/RPCs:** Triggers `client_receive_validation_response.rpc_id(peer_id, result_code)`.
- `func handle_flip_request(player_num: int, card_name: String)`
  - **Responsibilities:** Verifies `current_player_id == player_num`, finds card via `card_manager._find_card_by_name(card_name)`, and calls `execute_player_flip(card_node)`.
  - **Callers:** `NetworkInterface.server_process_flip_request()`.
- `func handle_move_request(player_num: int, card_name: String, slot_name: StringName)`
  - **Responsibilities:** Verifies `current_player_id == player_num`, resolves `card_node` (`card_manager.get_node_or_null`) and `target_slot` (`game_board_reference.get_slot_by_name`), validates via `action_validator.validate_move()`, and calls `execute_move(card_node, target_slot)`.
  - **Callers:** `NetworkInterface.server_process_move_request()`.
- `func handle_unit_death(card_that_has_died: BaseCard)`
  - **Responsibilities:** Clears `last_known_slot.is_occupied = false` and `last_known_slot.card_in_slot = null` on `card_that_has_died.card_is_in_slot`, recomputes movement/attack maps via `card_manager.board_state.precompute_all_movement_maps()`, and logs if an Emperor died.
  - **Callers:** `_on_card_confirmed_death()`, `execute_attack()`.

---

### 2.3 `Server/TurnManager.gd`
- **File Path:** `res://Server/TurnManager.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** Manages turn progression, round counting, AP replenishment, per-turn action resets, standard turn-start draws, and deck-out fatigue loss condition.

#### Variables
| Declaration | Type | Description & Integration |
| :--- | :--- | :--- |
| `var battle_manager` | `Node` | Reference to `BattleManager`, assigned via `initialize()`. |

#### Functions
- `func initialize(manager: Node)`
  - **Responsibilities:** Stores `battle_manager = manager`.
  - **Callers:** `BattleManager._ready()`.
- `func start_turn(player_id: int)`
  - **Responsibilities:**
    1. Logs debug hand/deck contents for P1 and P2.
    2. Increments `battle_manager.game_round += 1` when `player_id == 1`.
    3. Increments `player.max_ap` up to `battle_manager.OVERALL_MAX_AP` (10), refills `player.current_ap = player.max_ap`, resets `player.has_used_extra_draw = false`.
    4. Calls `_reset_actions_for_player(player_id)` and `battle_manager.on_turn_started(player_id)`.
    5. Awaits a timer (`4` seconds if `battle_manager.game_round == 0`, else `1` second).
    6. Checks `player.deck_cards.is_empty()`: increments `player.turns_since_empty_deck` and triggers `battle_manager.trigger_game_over(winner)` if `>= 3`; otherwise resets `turns_since_empty_deck = 0`.
    7. Calls `_perform_standard_draw(player_id)` and `battle_manager.broadcast_game_state()`.
  - **Callers:** `BattleManager.check_start_game_conditions()`, `TurnManager.end_turn()`.
  - **State Mutations:** Updates `game_round`, `player.max_ap`, `player.current_ap`, `player.has_used_extra_draw`, `player.turns_since_empty_deck`, board card action flags, movement maps, and hand/deck arrays.
- `func end_turn(current_player_id: int)`
  - **Responsibilities:** Computes `next_player_id = 2 if current_player_id == 1 else 1` and calls `start_turn(next_player_id)`.
  - **Callers:** `BattleManager.execute_end_turn()`.
- `func _reset_actions_for_player(player_id: int) -> void`
  - **Responsibilities:** Iterates `battle_manager.card_manager.get_children()`, skipping invalid nodes, non-`BaseCard` nodes, and cards with `card_is_in_slot == null`. Calls `card.reset_action()` on cards belonging to `player_id` (`is_player_card` matches `player_id == 1`), then calls `battle_manager.card_manager.board_state.precompute_all_movement_maps()`.
  - **Callers:** `start_turn()`.
- `func _perform_standard_draw(player_id: int) -> void`
  - **Responsibilities:** Checks if `player_data.deck_cards` is empty; otherwise pops a card via `battle_manager.server_draw_card(player_id)`, appends it to `player_data.hand_cards`, calls `battle_manager._connect_card_signals(new_card)`, and emits `battle_manager.card_added_to_hand(new_card, player_id)`.
  - **Callers:** `start_turn()`.
  - **Signals/RPCs:** Emits `BattleManager.card_added_to_hand` -> `NetworkInterface.client_receive_card_draw.rpc_id`.

---

### 2.4 `Server/CardManagerServer.gd`
- **File Path:** `res://Server/CardManagerServer.gd`
- **Inheritance:** `extends Node2D` (no `class_name`)
- **Role:** Server-side `CardManager` container holding all instantiated `ServerCard` nodes as children and initializing the shared `CardMovementSystem`, `BoardStateManager`, and `PlacementValidator` subsystems. Matches the API surface expected by `Shared/` systems (`emperor_position`, `movement`, `board_state`, `placement`, `game_board_reference`).

#### Variables
| Declaration | Type | Initial Value | Description & Integration |
| :--- | :--- | :--- | :--- |
| `var movement` | `Node` | `get_node_or_null("CardMovementSystem")` | Reference to `Shared/CardManager/CardMovementSystem.gd`. |
| `var board_state` | `Node` | `get_node_or_null("BoardStateManager")` | Reference to `Shared/CardManager/BoardStateManager.gd` (`movement_map`, `attack_map`). |
| `var placement` | `Node` | `get_node_or_null("PlacementValidator")` | Reference to `Shared/CardManager/PlacementValidator.gd`. |
| `var emperor_position` | `Array[Node]` | `[null, null]` | Stores P1 (`[0]`) and P2 (`[1]`) Emperor slot nodes; read by `ActionValidator` and updated by `BattleManager` / `CardMovementSystem`. |
| `var game_board_reference` | `Node2D` | `get_node_or_null("../GameBoard")` | Reference to `Server/GameBoardServer.gd`. |

#### Functions
- `func _ready() -> void`
  - **Responsibilities:** Resolves `game_board_reference`, `movement`, `board_state`, and `placement` child/sibling nodes, then calls `initialize_subsystems()`.
- `func initialize_subsystems() -> void`
  - **Responsibilities:** Calls `.initialize(self, game_board_reference)` on `movement`, `board_state`, and `placement`, and initializes `board_state.movement_map = {}`.
  - **Callers:** `_ready()`.
- `func _find_card_by_name(c_name: String) -> Node`
  - **Responsibilities:** Linearly searches `self.get_children()` for a child whose `child.name == c_name`, returning the node or `null`.
  - **Callers:** `BattleManager.handle_flip_request()`.

---

### 2.5 `Server/GameBoardServer.gd`
- **File Path:** `res://Server/GameBoardServer.gd`
- **Inheritance:** `extends Node2D` (no `class_name`)
- **Role:** Authoritative 4x4 grid generator and slot lookup container on the server.

#### Variables
| Declaration | Type | Initial Value | Description & Integration |
| :--- | :--- | :--- | :--- |
| `var board_slots` | `Array` | `[]` | 2D array (`4x4` indexed `[x_idx][y_idx]`) of `ServerCardSlot` nodes (`A1`–`D4`). Queried dynamically by `PlacementValidator.get_adjacent_slots()` and `get_slot_by_name()`. |

#### Functions
- `func _ready()`
  - **Responsibilities:** Instantiates a 4x4 grid (`x_idx` 0..3 -> `"1".."4"`, `y_idx` 0..3 -> `"A".."D"`) of `res://Server/ServerCardSlot.tscn` nodes. For each cell, creates `CardSlotData.new(slot_name, Vector2i(x_idx, y_idx))`, assigns `slot_node.data = new_slot_data`, adds `slot_node` as a child, and appends it to `board_slots[x_idx]`.
- `func get_slot_by_name(slot_name: StringName) -> Node2D`
  - **Responsibilities:** Iterates `board_slots` columns and returns the `ServerCardSlot` whose `name == slot_name`, or `null`.
  - **Callers:** `BattleManager.handle_play_card_request()`, `BattleManager.handle_placement_validation_request()`, `BattleManager.handle_move_request()`.

---

### 2.6 `Server/ServerCard.gd`
- **File Path:** `res://Server/ServerCard.gd` (attached to `res://Server/ServerCard.tscn`)
- **Inheritance:** `extends BaseCard` (no `class_name`; inherits `Shared/Gameboard/BaseCard.gd`)
- **Role:** Headless server representation of a card. Inherits all data, action economy, stats, HP/damage, flip state, and `CardStateMachine` integration from `BaseCard`, while overriding client visual methods as no-ops.

#### Variables
- Declares no new variables; inherits all `BaseCard` properties (`db_key`, `card_name`, `current_*`, `base_*`, `card_is_in_slot`, `is_player_card`, `is_face_down`, `state_machine`, etc.).

#### Functions
- `func _update_visuals_from_data() -> void` — Empty `pass` override (suppresses client texture/label updates).
- `func _update_health_visual(_animated: bool = false) -> void` — Empty `pass` override.
- `func _update_visual_state() -> void` — Empty `pass` override.

---

### 2.7 `Server/ServerCardSlot.gd`
- **File Path:** `res://Server/ServerCardSlot.gd` (attached to `res://Server/ServerCardSlot.tscn`)
- **Inheritance:** `extends Node2D` (no `class_name`)
- **Role:** Server-side board slot node wrapping `CardSlotData` with proxy properties so `Shared/` scripts (`ActionValidator`, `BoardStateManager`, `PlacementValidator`, `CardMovementSystem`) can access `slot.is_occupied`, `slot.card_in_slot`, `slot.snare_in_slot`, and `slot.data` identically on both server and client.

#### Variables & Properties
| Declaration | Type | Backing Field / Description |
| :--- | :--- | :--- |
| `var data` | `CardSlotData` | `Shared/CardSlotData.gd` instance storing `slot_name`, `grid_position`, `is_occupied`, `card_in_slot`, `snare_in_slot`. |
| `var is_occupied` | `bool` | Getter/setter proxy for `data.is_occupied`. |
| `var card_in_slot` | `BaseCard` | Getter/setter proxy for `data.card_in_slot`. |
| `var snare_in_slot` | `BaseCard` | Getter/setter proxy for `data.snare_in_slot`. |

#### Functions
- `func _ready()`
  - **Responsibilities:** Adds the slot node to the `"CardSlots"` group (queried by `BoardStateManager` and `PlacementValidator`) and sets `name = data.slot_name` (e.g., `"A1"`..`"D4"`) if `data` is assigned.

---

## 3. Legacy, Unused & Utility Scripts

The following scripts exist in the server repository but are **not referenced in `Server.tscn` or active match execution** (`BattleManager.gd` replaced `Deck`/`EnemyDeck`/`ServerDeck` with `Player.deck_cards` and `_build_server_deck()`).

### 3.1 `Server/ServerDeck.gd` *(Legacy / Unused Stub)*
- **File Path:** `res://Server/ServerDeck.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** Empty placeholder stub containing only the comment `# New Server-Side Draw Function`. Unused; `BattleManager.server_draw_card()` and `TurnManager._perform_standard_draw()` handle server draws.
- **Variables / Functions:** None.

---

### 3.2 `Script_GameBoard/Deck.gd` *(Legacy / Unused Client-Derived Script)*
- **File Path:** `res://Script_GameBoard/Deck.gd`
- **Inheritance:** `extends Node2D` (no `class_name`)
- **Role:** Legacy pre-dedicated-server P1 deck node script copied from the client (`"res://Scenes/Card.tscn"`, `Card`, UI sprites/labels/animations). Not attached to any node in `Server.tscn`.

#### Constants & Variables
| Declaration | Type | Initial Value | Description |
| :--- | :--- | :--- | :--- |
| `const CARD_SCENE_PATH` | Untyped (`String`) | `"res://Scenes/Card.tscn"` | Client card scene path (non-existent in server repo). |
| `var player_deck_card_names` | `Array[String]` | `["Bilwis", "Irad", "Erge", "Ereshkigal", "Aesma", "Bilwis", "Irad", "Erge", "Ereshkigal", "Aesma"]` | Hardcoded deck list of `CardDatabase` keys. |
| `var emperor_card_name` | `String` | `"VedaEmperor1"` | Hardcoded Emperor `CardDatabase` key. |

#### Functions
- `func _ready() -> void` — Disables clickability, shuffles `player_deck_card_names`, calls `update_remaining_cards_display()`.
- `func update_remaining_cards_display() -> void` — Updates `remainingCards` label, `Area2D/CollisionShape2D`, and `CardBack` visibility.
- `func can_draw_card() -> bool` — Returns `player_deck_card_names.size() > 0`.
- `func draw_card() -> Card` — Pops front key, validates in `CardDatabase.CARDS`, instantiates `CARD_SCENE_PATH`, names randomly (`"<key>_<rand>"`), initializes via `initialize_card_from_database()` + `_set_card_data()`, plays `"DrawFlip"`.
- `func get_emperor_card_node() -> Card` — Instantiates `emperor_card_name` from `CardDatabase.CARDS` and plays `"DrawFlip"`.
- `func draw_mulligan(count: int) -> Array[Card]` — Calls `draw_card()` up to `count` times and returns the array.
- `func return_card_name_to_deck(card_name: String) -> void` — Appends `card_name` back to `player_deck_card_names`, shuffles, updates display.
- `func setCardTexture(card_drawn:String, new_atlas_path:String) -> AtlasTexture` — Builds an `AtlasTexture` cropped to `CardDatabase.CARDS[card_drawn]["atlasRegion"]`.
- `func set_deck_clickable(clickable: bool) -> void` — Enables/disables `Area2D/CollisionShape2D`.
- `func _set_card_data(card_node_to_setup: Card, card_name_key: String, card_data_dict: Dictionary)` — Populates `CardImage`, `Stats` (hiding stats for `ARTIFACT`/`SPELL`/`PLOY`), `Attack`, `Health`, `ApCostImage/Cost`, and `TypeImage/Type`.

---

### 3.3 `Script_GameBoard/EnemyDeck.gd` *(Legacy / Unused Client-Derived Script)*
- **File Path:** `res://Script_GameBoard/EnemyDeck.gd`
- **Inheritance:** `extends Node2D` (no `class_name`)
- **Role:** Legacy pre-dedicated-server P2/enemy deck script referencing `"res://Scenes/EnemyCard.tscn"`. Not attached to any node in `Server.tscn`.

#### Constants & Variables
| Declaration | Type | Initial Value | Description |
| :--- | :--- | :--- | :--- |
| `const ENEMY_CARD_SCENE_PATH` | Untyped (`String`) | `"res://Scenes/EnemyCard.tscn"` | Client enemy card scene path. |
| `var enemy_deck_card_names` | `Array[String]` | `["Bilwis", "Irad", "Erge", "Ereshkigal", "Aesma", "Irad", "Irad", "Irad", "Irad", "Irad"]` | Hardcoded enemy deck list. |
| `var enemy_emperor_card_name` | `String` | `"VedaEmperor1"` | Hardcoded enemy Emperor key. |

#### Functions
- `func _ready() -> void` — Shuffles `enemy_deck_card_names`, updates display, disables clicking.
- `func update_remaining_cards_display() -> void` — Updates `remainingCards` and `CardBack` nodes if present.
- `func can_draw_card() -> bool` — Returns `enemy_deck_card_names.size() > 0`.
- `func draw_card() -> Node2D` — Pops front key, instantiates `ENEMY_CARD_SCENE_PATH`, names `"Enemy_<key>_<rand>"`, calls `initialize_card_from_database()` and `_setup_basic_enemy_card_visuals()`.
- `func draw_emperor() -> Node2D` — Instantiates `enemy_emperor_card_name` named `"Enemy_Emperor_<rand>"` and sets up visuals.
- `func return_card_name_to_deck(card_name: String) -> void` — Appends `card_name`, shuffles, updates display.
- `func set_deck_clickable(_clickable: bool) -> void` — Forces `Area2D/CollisionShape2D.disabled = true`.
- `func _setup_basic_enemy_card_visuals(card_node: Node2D, card_name_key: String, card_data: Dictionary) -> void` — Sets `CardImage.texture`, `Stats` visibility, attack/health labels, AP cost, and type label.
- `func setCardTexture(card_drawn:String, new_atlas_path:String) -> AtlasTexture` — Builds `AtlasTexture` from `CardDatabase.CARDS[card_drawn]["atlasRegion"]`.

---

### 3.4 `RpcTest.gd` *(Unused Standalone HTTP/JSON-RPC Prototype)*
- **File Path:** `res://RpcTest.gd`
- **Inheritance:** `extends Node` (no `class_name`)
- **Role:** Standalone HTTP JSON-RPC `TCPServer` prototype listening on port `8080`. Not attached to `Server.tscn` or referenced by any active server script.

#### Variables
| Declaration | Type | Default Value | Description |
| :--- | :--- | :--- | :--- |
| `@export var port` | `int` | `8080` | TCP listening port for the HTTP JSON-RPC server. |
| `var server` | `TCPServer` | `TCPServer.new()` | Raw TCP server accepting incoming HTTP connections. |

#### Functions
- `func _ready() -> void` — Starts `server.listen(port)`.
- `func _process(_delta: float) -> void` — Polls `server.is_connection_available()` and passes accepted `StreamPeerTCP` to `_handle_client(peer)`.
- `func _handle_client(peer: StreamPeerTCP) -> void` — Waits for bytes, parses HTTP headers/body (`\r\n\r\n`), parses JSON payload, and dispatches to `_execute_rpc(peer, rpc_data)` (or returns HTTP `400`).
- `func _execute_rpc(peer: StreamPeerTCP, data: Dictionary) -> void` — Validates `"method"` key, blocks private `_`-prefixed methods, invokes `callv(method_name, params)` if `has_method(method_name)`, and returns HTTP `200` JSON or `404`.
- `func _send_response(peer: StreamPeerTCP, status_code: int, response_data: Dictionary) -> void` — Writes an `HTTP/1.1` JSON response and disconnects `peer`.
- `func server_status() -> String` — Exposed test RPC method returning `"Server running smoothly!"`.
- `func broadcast_message(message: String) -> Dictionary` — Exposed test RPC method logging `message` and returning `{"status": "Message logged successfully"}`.
