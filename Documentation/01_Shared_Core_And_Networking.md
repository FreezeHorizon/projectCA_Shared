# 01 — Shared Core & Networking Documentation

This document covers the six foundational scripts in `res://Shared/` that define shared game constants, the runtime card template database, ENet lobby/connection management, gameplay RPC transport, player state, and board slot data.

All four Autoload singletons (`GameConstants`, `CardDatabase`, `ConnectionManager`, `NetworkInterface`) are registered identically in both `projectCA - Client/project.godot` and `projectCA - Server/project.godot` under `[autoload]`.

---

## 1. `Shared/CardManager/GameConstants.gd`

- **File path:** `res://Shared/CardManager/GameConstants.gd`
- **`extends`:** `Node`
- **`class_name`:** None
- **Autoload status:** Autoload singleton named `GameConstants` (`*res://Shared/CardManager/GameConstants.gd`) in both Client and Server.
- **Role in architecture:** Sole source of truth for shared gameplay enums (`CardType`, `PlacementReply`, `TriggerSource`, `Faction`), physics collision layer masks, UI card scaling/layout constants, and placement/movement rule constants across Client and Server.

### Enums

| Enum | Members & Values | Description & Client/Server Usage |
| :--- | :--- | :--- |
| `CardType` | `EMPEROR = 0`<br>`HERO = 1`<br>`PLOY = 2`<br>`ARTIFACT = 3`<br>`SPELL = 4` | Sole source for card categories. Used in `CardDatabase`, `BaseCard`, `PlacementValidator`, `CardPreview`, `ClientDeck`, `Deck`, `EnemyDeck`, and `BattleManager`. |
| `PlacementReply` | `SUCCESS = 0`<br>`NOT_ENOUGH_AP = 1`<br>`SLOT_OCCUPIED = 2`<br>`INVALID_POSITION = 3` *(Range issues)*<br>`NOT_YOUR_TURN = 4`<br>`CARD_NOT_FOUND = 5`<br>`EMPEROR_MISSING = 6` | Validation result codes returned by `ActionValidator.validate_play_card()` and `BattleManager.handle_placement_validation_request()`, sent via `NetworkInterface.send_validation_response()`, and matched on the Client in `ClientEventHandler._on_placement_attempted()` to display placement error messages. |
| `TriggerSource` | `PLAYER_CHOICE` *(0)*<br>`EFFECT_ALLY` *(1)*<br>`EFFECT_ENEMY` *(2)*<br>`COMBAT_REVEAL` *(3)*<br>`GAME_RULE` *(4)* | Identifies what caused an action, flip, or state transition (`BaseCard.use_action()`, `BaseCard.flip_card()`, `CardStateMachine.transition_to()`). |
| `Faction` | `NEUTRAL = 0` .. `SHEN_ZHOU = 9` | Sole source for faction IDs (`LP`, `ARS`, `ONMYODO`, `VEDA`, `CTHULHU`, `PHARAOH`, `OLYMPUS`, `YGGDRASIL`, `SHEN_ZHOU`). |
| Effect System Enums | `PloySubtype`, `EffectTrigger`, `EffectDuration`, `StatusType`, `TargetTeam`, `TargetType`, `TargetState`, `TargetSelection`, `ValueSource`, `StatOp` | Phase 1 Resource-Based Effect System enums (see [07_Effect_System.md](07_Effect_System.md)). |
| `Rarity` | `BASIC = 0` (`B`), `R = 1` (`Rare`), `SR = 2` (`Special Rare`), `SSR = 3` (`Super Special Rare`), `NORMAL = 4` (`N`) | Card rarity enum with `get_rarity_short_code()`, `get_rarity_display_name()`, and `get_max_copies_for_card()` (`3×` B/N/R, `2×` SR, `1×` SSR, `1×` Emperor; Tokens use `B`). |

> **Master Lobby Browser & Forfeit Extensions (`ConnectionManager.gd` & `NetworkInterface.gd`):**
> - `ConnectionManager` supports `host_master_lobby_server()` (port `7777`, up to `64` browser clients), `join_master_server()`, `join_room_server()`, profile persistence (`user://player_profile.cfg`), room browser RPCs (`server_request_room_list`, `server_create_room`, `server_join_room_by_code`, `client_receive_room_list`, `client_receive_room_join_approved`, `client_receive_room_action_failed`), `server_set_player_deck` (authoritatively validates submitted deck via `DeckValidator` and stores full `card_ids` privately in `server_player_decks` — never broadcast to opponents), `get_deck_payload_for_player()`, and `unexpected_server_disconnect`.
> - `NetworkInterface` supports `request_forfeit()` / `server_request_forfeit()`, and `broadcast_game_over(winner_id, reason)` emitting `game_over_with_reason(winner_id, reason)` (`"forfeit"`, `"opponent_disconnected"`, `"deck_out"`, etc.).
>
> **Shared Deck System (`Shared/Deck/`):**
> - `DeckData.gd` (`Resource`): `deck_id`, `deck_name`, `emperor_id`, `card_ids` (30 cards), `curse_queue` (ordered LP 4-Curse Queue with `sanitize_curse_queue()`), JSON serialization (`to_dict()` / `from_dict()`).
> - `DeckValidator.gd` (`RefCounted`): Authoritative rule validator enforcing 1 valid non-token Emperor, exact 30 non-token/non-Emperor cards from Emperor faction + Neutral, and copy caps (`3× B/N/R`, `2× SR`, `1× SSR`). Also provides `can_add_card_to_deck()`, `create_starter_lp_deck()`, and `create_starter_veda_deck()`.
> - `CardShareRegistry.gd` (`RefCounted`): **Append-only** permanent `card_id → 1..255` code table used by compact `PCA3:` deck share codes (`UI/DeckEditor.gd`). Any deckable card missing from it makes export silently fall back to the longer `PCA2:` format, so **every new non-token card must be appended** (`v0.1.0-dev.35`: `Agas=188`, `Dera Buranka=189`, `Sabina=190`). Guarded by `test_deck_system.gd::every_deckable_card_has_unique_pca3_share_code`.

### Constants (`const`)

| Name | Type | Value | Description & Client/Server Usage |
| :--- | :--- | :--- | :--- |
| `COLLISION_MASK_CARD` | `int` | `1` | Physics collision mask for card Area2D raycasts (`CardManager._perform_raycast()`). |
| `COLLISION_MASK_CARD_SLOT` | `int` | `2` | Physics collision mask for board slot Area2D raycasts (`CardManager._perform_raycast()`). |
| `COLLISION_MASK_DECK` | `int` | `4` | Physics collision mask for deck raycasts (noted as added from `InputManager`). |
| `DEFAULT_SCALING` | `Vector2` | `Vector2(0.5, 0.5)` | Normal card scale on Client. |
| `DRAG_SCALING` | Untyped (`Vector2`) | `Vector2(0.52, 0.52)` | Scale when dragging a card on Client. |
| `HIGHLIGHT_SCALING` | Untyped (`Vector2`) | `Vector2(0.52, 0.52)` | Scale when highlighting a card on Client. |
| `DEFAULT_CARD_MOVE_SPEED` | `float` | `0.4` | Default animation duration/speed for card movement tweens. |
| `HAND_Y_POSITION` | `int` | `700` | Y coordinate for cards in the player's hand on Client. |
| `MULLIGAN_CARD_SCALE` | Untyped (`Vector2`) | `Vector2(0.7, 0.7)` | Card scale during Mulligan UI layout and tweening (`MulliganManager.gd`). |
| `EMPEROR_PLACEMENT_RANGE` | `int` | `6` | Commented as initial placement range for Emperor (only for initialization). |
| `HERO_PLACEMENT_FROM_EMPEROR` | `int` | `2` | Max Manhattan distance from allied Emperor for placing non-Emperor cards (`PlacementValidator.gd`). |
| `HERO_PLACEMENT_FROM_ALLY` | `int` | `1` | Max orthogonal distance from an allied face-up Hero for placing non-Emperor cards (`PlacementValidator.gd`). |
| `EMPEROR_MOVE_RANGE` | `int` | `1` | Fixed movement range for Emperor units (`BoardStateManager.gd`, `PlacementValidator.gd`). |

### Signals / Variables / Functions
- None.

### Quirks & Gotchas
- Line 1 header comment says `# File: GameConstants.txt` even though the file is `GameConstants.gd`.
- `DRAG_SCALING`, `HIGHLIGHT_SCALING`, and `MULLIGAN_CARD_SCALE` omit explicit `:Vector2` type annotations, whereas `DEFAULT_SCALING` specifies `:Vector2`.
- `TriggerSource` does not assign explicit integer literals (relying on implicit `0..4`), unlike `CardType`, `PlacementReply`, and `Faction`.

---

## 2. `Shared/CardDatabase.gd`

- **File path:** `res://Shared/CardDatabase.gd`
- **`extends`:** `Node`
- **`class_name`:** None
- **Autoload status:** Autoload singleton named `CardDatabase` (`*res://Shared/CardDatabase.gd`) in both Client and Server.
- **Role in architecture:** Central runtime card template lookup dictionary (`CARDS`) and texture atlas path table (`atlas_path`). Server (`BattleManager`, `BaseCard`, `Deck`, `EnemyDeck`) uses it to instantiate cards and query stats; Client (`ClientDeck`, `ClientEventHandler`, `BaseCard`) uses it to look up `atlasPath`, `atlasRegion`, stats, `CardType`, and `Faction`.

### Constants (`const`)

#### `const atlas_path` (Untyped `Dictionary`)
Maps faction/category keys to `.tres` atlas resource paths:
- `ARTIFACT = "res://Assets/CardAtlas/ArtifactAtlas.tres"`
- `LP = "res://Assets/CardAtlas/LostParadiseUnitAtlas.tres"`
- `NEUTRAL_1 = "res://Assets/CardAtlas/Neutral1UnitAtlas.tres"`
- `NEUTRAL_2 = "res://Assets/CardAtlas/Neutral2UnitAtlas2.tres"` *(on disk: `Neutral2UnitAtlas.tres`)*
- `ONMYODO_1 = "res://Assets/CardAtlas/OnmyodoUnitAtlas1.tres"`
- `ONMYODO_2 = "res://Assets/CardAtlas/OnmyodoUnitAtlas2.tres"`
- `PHARAOH = "res://Assets/CardAtlas/PharaohUnitAtlas.tres"` *(on disk: `PharoahUnitAtlas.tres`)*
- `SKIN = "res://Assets/CardAtlas/SkinListAtlas.tres"` *(on disk: `SkinListAtlasMenu.tres`)*
- `ARS = "res://Assets/CardAtlas/ArsGeotiaUnitAtlas.tres"` *(on disk: `ArsGoetiaUnitAtlas.tres`)*
- `SPELL_1 = "res://Assets/CardAtlas/SpellAtlas.tres"` *(on disk: `SpellAtlas1.tres`)*
- `SPELL_2 = "res://Assets/CardAtlas/SpellAtlas2.tres"`
- `SPELL_3 = "res://Assets/CardAtlas/SpellAtlas3.tres"`
- `VEDA = "res://Assets/CardAtlas/VedaUnitAtlas.tres"`

#### `const CARDS` (Untyped `Dictionary`)
Dictionary keyed by `db_key: String`. Each value is a `Dictionary` with keys:
- `"attack"` (`int`)
- `"health"` (`int`)
- `"apCost"` (`int`)
- `"type"` (`GameConstants.CardType`)
- `"atlasRegion"` (`Array` of 4 ints `[x, y, w, h]`)
- `"atlasPath"` (`String` referencing `atlas_path`)
- `"faction"` (`GameConstants.Faction`)
- `"moveRange"` (`int`)
- `"attackRange"` (`int`)

Currently defines 9 prototype entries:
1. `"VedaEmperor1"` (`attack: 0`, `health: 20`, `apCost: 0`, `EMPEROR`, `VEDA`, `moveRange: 1`, `attackRange: 1`)
2. `"Heros"` (`attack: 5`, `health: 4`, `apCost: 4`, `HERO`, `NEUTRAL`, `moveRange: 3`, `attackRange: 1`)
3. `"Bilwis"` (`attack: 5`, `health: 4`, `apCost: 4`, `HERO`, `NEUTRAL`, `moveRange: 2`, `attackRange: 1`)
4. `"Irad"` (`attack: 2`, `health: 3`, `apCost: 2`, `HERO`, `NEUTRAL`, `moveRange: 1`, `attackRange: 1`)
5. `"Cain"` (`attack: 10`, `health: 10`, `apCost: 10`, `HERO`, `NEUTRAL`, `moveRange: 1`, `attackRange: 1`)
6. `"Ereshkigal"` (`attack: 5`, `health: 5`, `apCost: 8`, `HERO`, `NEUTRAL`, `moveRange: 1`, `attackRange: 1`)
7. `"Aesma"` (`attack: 2`, `health: 1`, `apCost: 2`, `HERO`, `NEUTRAL`, `moveRange: 1`, `attackRange: 1`)
8. `"Erge"` (`attack: 4`, `health: 3`, `apCost: 4`, `HERO`, `NEUTRAL`, `moveRange: 1`, `attackRange: 1`)
9. `"BeliefCrystal"` (`attack: 0`, `health: 0`, `apCost: 0`, `SPELL`, `NEUTRAL`, `moveRange: 0`, `attackRange: 0`)

### Functions (`func`)

- **`func get_card_data(card_key: String) -> Dictionary`**
  - Returns `CARDS[card_key].duplicate()` if found, else logs `printerr(...)` and returns `{}`.
  - **Callers:** `BattleManager.gd`.

### Related Directories: `Shared/CardData/` & `Shared/CardDescriptions/`
- **`Shared/CardData/`**: Per-faction/localized GDScript data tables (`LP_Database_{EN,JP,KR}.gd`, `Neutral_Database_EN.gd`, `Onmyodo_Database_EN.gd`, `Veda_Database_EN.gd`, `ShenZhou_Database_EN.gd`, `Cthulhu_Database_EN.gd`, `Pharaoh_Database_EN.gd`) not yet wired into `CardDatabase.gd`.
- **`Shared/CardDescriptions/`**: `LPFactionCardDescriptions.txt`, `VedaFactionCardDescriptions.txt`, `WikiReference/*_WikiDescriptions.txt` (all 8 factions), and `Lore/*_Lore.txt` (all 8 factions).

### Quirks & Gotchas
- `CardDatabase.gd` currently holds only 9 hardcoded prototype cards; it does **not** load or aggregate the faction files in `Shared/CardData/`.
- `get_card_data()` uses shallow `.duplicate()`, so nested `"atlasRegion"` arrays share references if mutated.
- Several scripts (`BaseCard.gd`, `ClientDeck.gd`, `ClientEventHandler.gd`, `Deck.gd`, `EnemyDeck.gd`) access `CardDatabase.CARDS[...]` directly rather than calling `get_card_data()`.
- `Tools/CardResourceMaker.gd` references an outdated path `res://Scripts/CardDatabase.gd` instead of `res://Shared/CardDatabase.gd`.

---

## 3. `Shared/ConnectionManager.gd`

- **File path:** `res://Shared/ConnectionManager.gd`
- **`extends`:** `Node`
- **`class_name`:** None
- **Autoload status:** Autoload singleton named `ConnectionManager` (`*res://Shared/ConnectionManager.gd`) in both Client and Server.
- **Role in architecture:** Manages `ENetMultiplayerPeer` lifecycle (hosting/joining/disconnecting), lobby player roster & readiness sync, permanent `player_num` (`1` / `2`) ↔ `peer_id` mapping, pre-match countdown, and the scene-loaded synchronization barrier (`notify_server_level_loaded` → `all_clients_loaded_game_scene`) before `BattleManager` starts the match.

### Signals

| Signal | Parameters | Emitted By / Subscribers |
| :--- | :--- | :--- |
| `connection_succeeded` | `(is_server: bool)` | Emitted in `host_game()` (`true`) and `_on_mp_api_connected_to_server()` (`false`). |
| `connection_failed` | `(reason: String)` | Emitted in `host_game()`, `join_game()`, and `_on_mp_api_connection_failed()`. |
| `server_closed` | None | Emitted in `disconnect_from_game()`. Connected in `ClientLobby.gd`. |
| `peer_connected_to_server` | `(peer_id: int, player_name: String)` | Emitted by Server in `_on_mp_api_peer_connected()`. |
| `peer_disconnected_from_server` | `(peer_id: int)` | Emitted by Server in `_on_mp_api_peer_disconnected()`. |
| `player_list_updated` | `(players: Dictionary)` | Emitted in `host_game()`, `disconnect_from_game()`, `client_receive_initial_lobby_state()`, and `client_update_player_readiness()`. Connected in `ClientLobby.gd` and `HostLobby.gd`. |
| `player_readiness_updated` | `(peer_id: int, is_ready: bool)` | Emitted in `client_receive_initial_lobby_state()`. |
| `all_players_ready_status_changed` | `(all_ready: bool)` | Emitted in `disconnect_from_game()` (`false`) and `_check_and_emit_all_players_ready()`. Connected in `ClientLobby.gd` and `HostLobby.gd`. |
| `game_starting_countdown` | `(time_left: int)` | Emitted in `client_update_countdown_display()`. Connected in `ClientLobby.gd` and `HostLobby.gd`. |
| `load_game_scene` | None | Emitted in `client_load_game_scene()` and `_start_game_countdown_on_server()` timer callback. Connected in `ClientLobby.gd`. |
| `all_clients_loaded_game_scene` | None | Emitted by Server in `notify_server_level_loaded()` once `players_loaded_count >= max_players`. Connected in `BattleManager._ready()`. |
| `player_identity_assigned` | `(player_num: int)` | Emitted in `assign_player_number()`. |

### Enums & Constants
- `enum ConnectionStatus { DISCONNECTED, CONNECTING, HOSTING_SERVER, CONNECTED_AS_CLIENT, CONNECTION_FAILED }`
- `const DEFAULT_PORT: int = 7777`

### Variables (`var`)

| Name | Type | Default | Stores & Client/Server Usage |
| :--- | :--- | :--- | :--- |
| `next_available_p_num` | Untyped (`int`) | `1` | Server-side counter incremented as peers connect to assign `player_num` (`1`, `2`, ...). |
| `players_loaded_count` | `int` | `0` | Server-side count of distinct peers that reported scene load via `notify_server_level_loaded()`. |
| `is_dedicated_server` | `bool` | `false` | Set to `true` in `ServerMain._ready()`. Checked in `NetworkInterface`, `CardMovementSystem`, `CardStateMachine`, and `ConnectionManager`. |
| `game_has_started` | `bool` | `false` | Server-side guard in `notify_server_level_loaded()`. |
| `player_name` | `String` | `"Player"` | Local player's display name (`MainMenu.gd`, `TurnInfoDisplay.gd`). |
| `current_port` | `int` | `DEFAULT_PORT` (`7777`) | Active hosting port (`HostLobby.gd`). |
| `max_players` | `int` | `2` | Player cap for `ENetMultiplayerPeer.create_server()`, ready-check threshold, and load-barrier threshold. |
| `my_player_number` | `int` | `-1` | Client-side assigned game player number (`1` or `2`), set by `assign_player_number()`. |
| `_current_game_countdown_value` | `int` | `0` | Server-side remaining countdown seconds. |
| `connection_status` | `ConnectionStatus` | `DISCONNECTED` | Current connection state. |
| `players` | `Dictionary` | `{}` | Connected player roster keyed by `peer_id: int` → `{"name": String, "is_ready": bool, "player_num": int}`. |
| `game_multiplayer_api` | `MultiplayerAPI` | `null` | Declared for custom MultiplayerAPI (unused). |
| `_loaded_peers` | `Dictionary` | `{}` | Server-side map `{sender_id: true}` tracking peers that finished loading `Main.tscn`. |
| `_countdown_timer` | `Timer` | `null` | Server-side 1-second repeating `Timer` child created during pre-game countdown. |

### Functions & `@rpc` Methods
- `func _ready()` — Connects `multiplayer` lifecycle signals and clears any leftover `multiplayer_peer`.
- `func set_player_name(p_name: String)` / `func get_player_name() -> String`
- `func get_peer_id_for_player(player_num: int) -> int` / `func get_player_num_for_peer_id(peer_id: int) -> int`
- `func host_game(port: int = DEFAULT_PORT) -> bool` — Starts `ENetMultiplayerPeer` server.
- `func join_game(ip_address: String, port: int = DEFAULT_PORT) -> bool` — Starts `ENetMultiplayerPeer` client.
- `func disconnect_from_game()` — Closes `multiplayer_peer` and clears `players`.
- `@rpc("authority", "call_remote", "reliable") func assign_player_number(p_num: int)`
- `func _on_mp_api_peer_connected(id: int)` / `func _on_mp_api_peer_disconnected(id: int)`
- `func _on_mp_api_server_disconnected()` / `func _on_mp_api_connected_to_server()` / `func _on_mp_api_connection_failed()`
- `@rpc("any_peer", "call_local", "reliable") func server_receive_player_info(p_name: String)`
- `@rpc("reliable") func client_receive_initial_lobby_state(initial_players_state: Dictionary)`
- `@rpc("any_peer", "call_local", "reliable") func server_set_player_ready(is_ready: bool)`
- `@rpc("reliable") func client_update_player_readiness(peer_id: int, is_ready: bool)`
- `func _check_and_emit_all_players_ready()` / `func _start_game_countdown_on_server(duration: int = 3)`
- `@rpc("reliable") func client_update_countdown_display(time_left: int)`
- `@rpc("call_local", "reliable") func client_load_game_scene()`
- `@rpc("any_peer", "call_remote", "reliable") func notify_server_level_loaded()`
- `func get_local_ip_addresses() -> Array[String]`

### Quirks & Gotchas
- `get_tree().multiplayer_peer = null` in `_on_mp_api_connection_failed()` (`SceneTree` has no `multiplayer_peer` property in Godot 4).
- `_start_game_countdown_on_server()` calls `rpc("client_load_game_scene")` (which is `"call_local"`) and also emits `load_game_scene` directly.
- `client_update_player_readiness()` emits `player_list_updated` despite logging `player_readiness_updated`.
- `HostLobby.gd` connects to `ConnectionManager.start_game_now`, which does not exist in `ConnectionManager.gd`.
- `disconnect_from_game()` does not reset `my_player_number`, `next_available_p_num`, `players_loaded_count`, `game_has_started`, or `_loaded_peers`.

---

## 4. `Shared/NetworkInterface.gd`

- **File path:** `res://Shared/NetworkInterface.gd`
- **`extends`:** `Node`
- **Autoload status:** Autoload singleton named `NetworkInterface` in both Client and Server.
- **Role in architecture:** Dedicated RPC bridge and event bus between Server (`BattleManager`) and Client (`ClientEventHandler`, `TurnInfoDisplay`).

### Signals
- `mulligan_options_received(card_names: Array)`
- `game_started()`
- `card_drawn(card_key, owner_id)` *(emitted with 3 args: `card_key, card_name, owner_id`)*
- `game_state_updated(state: Dictionary)`
- `unit_moved(card_name: String, slot_name: StringName, card_data: Dictionary)` *(emitted with 2 args: `card_name, slot_name`)*
- `unit_attack_initiated(atk_name: String, def_name: String, atk_hp: int, def_hp: int, atk_dead: bool, def_dead: bool, reveal_data: Dictionary)`
- `unit_flipped(card_name: String, is_face_down: bool, card_data: Dictionary)`
- `unit_placed(card_name: String, slot_name: StringName, card_data: Dictionary)`
- `initial_state_received(my_cards_data: Array, enemy_hand_count: int)`
- `placement_validation_result(result_code: int)`
- `game_over(winner_id: int)`

### Variables
- `var battle_manager: Node = null`

### Functions & `@rpc` Methods
- **Server Setup & Signal-to-RPC Handlers:** `setup_server_connections(bm_node)`, `_on_server_game_state_updated(state)`, `_on_server_unit_placed(card)`, `_on_server_unit_moved(card)`, `_on_server_card_added(card_node, owner_id)`, `_on_server_unit_attack_initiated(...)`, `_on_server_unit_flipped(card)`.
- **Client Receive RPCs (Server → Client, `@rpc("authority", ..., "reliable")`):** `client_game_started()`, `client_handle_game_over(winner_id)`, `client_update_game_state(state)`, `client_handle_placement(card_name, slot_name, card_data)`, `client_receive_card_draw(card_key, card_name, owner_id)`, `client_handle_move(card_name, slot_name)`, `client_handle_attack(...)`, `client_handle_flip(card_name, is_face_down, card_data)`, `client_receive_mulligan_options(card_names)`, `client_receive_initial_hand_state(my_cards_data, enemy_hand_count)`, `client_receive_validation_response(result_code)`.
- **Client Request Helpers (Client → Peer 1):** `request_initial_hand_state()`, `request_end_turn()`, `request_extra_draw()`, `request_placement_validate(card_db_key, slot_name)`, `request_play_card(card_db_key, slot_name, is_face_down)`, `request_attack(attacker_key, defender_key)`, `request_mulligan_confirm(kept_cards, returned_keys)`, `request_flip_card(card_name)`, `request_move_card(card_name, target_slot_name)`.
- **Server Helpers & Request-Processing RPCs (`@rpc("any_peer", "call_remote", "reliable")`):** `notify_client_mulligan_start(player_num, cards)`, `server_process_attack_request(atk_key, def_key)`, `server_process_move_request(card_name, slot_name)`, `server_process_hand_request()`, `server_process_play_card(card_db_key, slot_name, is_face_down)`, `server_process_flip_request(card_name)`, `server_process_mulligan(returned_names)`, `server_process_extra_draw()` *(validates `sender_id == current_player_id`)*, `server_process_end_turn()`, `server_validate_placement(card_key, slot_name)`, `send_validation_response(peer_id, result_code)`, `broadcast_game_start()`, `broadcast_game_over(winner_id)`.

---

## 5. `Shared/Player.gd`

- **File path:** `res://Shared/Player.gd`
- **`extends`:** `Node` | **`class_name`:** `Player`
- **Role in architecture:** Server-side per-player match state container instantiated as `player1` and `player2` in `BattleManager.gd`.

### Variables
- `var player_id: int`
- `var current_ap: int = 0`
- `var max_ap: int = 0`
- `var emperor_on_board: bool = false`
- `var has_used_extra_draw: bool = false`
- `var extra_draw_cost: int = 2`
- `var emperor_card_node: BaseCard = null`
- `var turns_since_empty_deck: int = 0`
- `var hand_node: Node` / `var deck_node: Node` *(unused on headless server)*
- `var setup_complete: bool = false`
- `var deck_cards: Array[BaseCard] = []`
- `var hand_cards: Array[BaseCard] = []`
- `var mulligan_cards: Array[BaseCard] = []`

---

## 6. `Shared/CardSlotData.gd`

- **File path:** `res://Shared/CardSlotData.gd`
- **`extends`:** `RefCounted` | **`class_name`:** `CardSlotData`
- **Role in architecture:** Shared slot data model wrapped by `CardSlot` (Client) and `ServerCardSlot` (Server).

### Variables & Functions
- `var slot_name: StringName`
- `var is_occupied: bool = false`
- `var card_in_slot: BaseCard = null`
- `var snare_in_slot: BaseCard = null`
- `var grid_position: Vector2i`
- `func _init(name: StringName, pos: Vector2i)` — Sets `slot_name` and `grid_position`.
