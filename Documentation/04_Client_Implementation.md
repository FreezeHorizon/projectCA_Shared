# 04 — Client Implementation (`projectCA - Client`)

This document covers all client-only scripts, project configuration, and key scene trees in `C:\Users\Jacky\Desktop\projectCA - Client` (excluding `addons/` and the `Shared/` submodule).

---

## 1. Project Configuration (`project.godot`)

- **Engine:** Godot `4.8` (`config/features=PackedStringArray("4.8", "GL Compatibility")`)
- **Application Name:** `"projectCA_Client"`
- **Main Scene:** `uid://8a8wgqqm82yw` (`res://UI/MainMenu.tscn`)
- **Viewport:** `1200 x 720`
- **Renderer:** `gl_compatibility` (desktop & mobile), `textures/canvas_textures/default_texture_filter=0` (Nearest)
- **Autoloads:**
  - `GameConstants` → `*res://Shared/CardManager/GameConstants.gd`
  - `CardDatabase` → `*res://Shared/CardDatabase.gd`
  - `ConnectionManager` → `*res://Shared/ConnectionManager.gd`
  - `NetworkInterface` → `*res://Shared/NetworkInterface.gd`
  - `_mcp_game_helper` → `*res://addons/godot_ai/runtime/game_helper.gd`
- **Editor Plugins:** `godot_ai`, `script-ide-2.2.3`, `snap_rotate`, `texture_fonts`
- **Input Map:** `dialogic_default_action` (Enter, Left Mouse Button, Space, `X`, Joypad Button 0)

---

## 2. Key Scene Trees

### `UI/MainMenu.tscn` & `UI/RoomBrowser.tscn`
- **`UI/MainMenu.tscn` (`UI/MainMenu.gd`):** Persists Player Name and Server IP/Port (`user://player_profile.cfg`), provides **Play — Server Browser** (connects to Master Lobby Server and opens `UI/RoomBrowser.tscn`), **Deck Editor** entry point, collapsible **Server Address Settings**, and **Exit**.
- **`UI/RoomBrowser.tscn` (`UI/RoomBrowser.gd`):** Displays the live Room List (`1/2`, `2/2`, `Waiting` / `In Match`, lock badge for passworded rooms, Room Code — ports are never shown), **Join by Room Code + Password**, **Host New Room** modal (Room Name + optional Password), **Refresh**, and a **Disconnect** recovery modal.
- **`UI/ClientLobby.tscn` (`UI/ClientLobby.gd`):** VS Emperor lobby layout (`ME` left, controls center, `Other` right) displaying each player's selected Emperor portrait, faction crest, name, Ready status, Room Code + Copy Code, and a **Deck** dropdown populated from `DeckStorage` (blocks Ready Up if the selected deck is incomplete/invalid; syncs validated deck privately to Server).
- **`UI/DeckEditor.tscn` (`UI/DeckEditor.gd`) + `Scripts/DeckStorage.gd` + `Scripts/CardAssetPreloader.gd`:** Layout 1 faithful widescreen Chaos Academy Deck Editor persisting decks under `user://decks/*.json` (auto-seeding LP & Veda starter decks on first launch) with startup load-time profiling (`[DeckEditor LoadProfile]`), MainMenu background threaded atlas warm-up (`CardAssetPreloader`), pooled `DeckCardTile`/`DeckCardSmall` nodes, and progressive first-batch grid streaming (`~160ms` warm open, `~10ms` pooled search/filter). Uses `UI/DeckCardTile.tscn` (mini card `Assets/CardAtlas/` + official notched rarity frames, showing Emperor + collectible cards + inspect-only Tokens), `UI/DeckCardSmall.tscn` (small card `Assets/CardSmallAtlas/<Faction>SmallAtlas.tres` via `AtlasTexture` `region`/`margin`/`filter_clip` + `small_atlas_catalog.json` pre-mapped for all 8 factions up to Pharaoh), bidirectional drag-and-drop (Collection ↔ Deck Sidebar with source dimming and focus-loss/mouse-release safety cancel), editable LP 4-Curse Queue order (drag-and-drop), AP Curve panel, Smooth Sliding Expanded Deck Overview (`Deck List` / `Skill List`), rich hold-to-inspect tooltip (rarity badge, AP/ATK/HP stats, `CardRelatedLinks` companion token/narrow-pool previews), and live swipeable `Scenes/UI/FullCardView.tscn` full-art carousel (`<` `>` + rubber-band drag + clickable related-card links).
- **`Scenes/UI/MatchMenuOverlay.tscn` (`MatchMenuOverlay.gd`):** Instanced in `Main.tscn` on `CanvasLayer` `60` — provides the top-right `Menu` button, **Forfeit Match** (with confirmation), **Exit to Room List**, and the **Match Result / Opponent Disconnected / Server Disconnected** modal returning cleanly to `UI/RoomBrowser.tscn` or `UI/MainMenu.tscn`.
- **`Scenes/UI/FullCardView.tscn` (`FullCardView.gd`):** Dynamic `878×1554` full-art card renderer driven by `CardData` + `CardTextFormatter` inline keyword icons + `Righteous-Regular.ttf` stats + `CPUParticles2D` SR/SSR shimmer (reusable in `CardSandbox` and the upcoming `DeckEditor`).

### `Main.tscn` (`uid://doii5i8l5ohjf`)
```text
Game (Node) [ClientEventHandler.gd]
├── CardManager (Node2D) [Shared/CardManager/CardManager.gd]
│   ├── CardMovementSystem (Node) [Shared/CardManager/CardMovementSystem.gd]
│   ├── BoardStateManager (Node) [Shared/CardManager/BoardStateManager.gd]
│   ├── PlacementValidator (Node) [Shared/CardManager/PlacementValidator.gd]
│   └── CardSelectionManager (Node) [Shared/CardManager/CardSelectionManager.gd]
├── GameBoard (Node2D) [instance of Scenes/GameBoard.tscn]
└── CombatUtil (Node) [Shared/Gameboard/CombatUtil.gd]
```

### `Scenes/GameBoard.tscn` (`uid://buwl4w834v636`)
```text
GameBoard (Node2D) [Script_GameBoard/GameBoardClient.gd]
├── %EnemyHand (Node2D) [InputScripts/EnemyHand.gd]
├── %PlayerHand (Node2D) [InputScripts/PlayerHand.gd]
├── %Deck (Node2D) [Script_GameBoard/ClientDeck.gd]
│   ├── CardBack (Sprite2D)
│   ├── Area2D (collision_layer=4, collision_mask=4)
│   │   └── CollisionShape2D (RectangleShape2D 146x126, disabled=true)
│   ├── AnimationPlayer (CountDown, DeckOutStart, RESET)
│   ├── DrawSprite (Sprite2D) → DrawText (Sprite2D), ApBg (Sprite2D) → ApBgOutline, RichTextLabel
│   ├── remainingCards (RichTextLabel)
│   ├── CardBack2 (Sprite2D)
│   └── DeckOutTimer (Sprite2D, visible=false)
├── %EnemyDeck (Node2D) [Script_GameBoard/ClientEnemyDeck.gd]
├── %InputManager (Node2D) [InputScripts/InputManager.gd]
│   └── ClickTimer (Timer, wait_time=0.16)
├── BgGeneralBg (Sprite2D) → BattleBgAsura (Sprite2D)
├── CardResourceMaker (Node) [unscripted placeholder node]
├── %TurnEndButton (Button, text="turn end")
├── %MulliganManager (Control) [instance of Scenes/MulliganManager.tscn]
├── %PlacementChoice (Control, z_index=50) [instance of Scenes/PlacementChoice.tscn]
├── %TargetSelectionBanner (Control, z_index=52) [instance of Scenes/TargetSelectionBanner.tscn]
├── %StatusQueuePanel (PanelContainer, z_index=12) [instance of Scenes/StatusQueuePanel.tscn] — reads `player_curse_queue`; hidden until the allied Emperor is on the board, then visible for Lost Paradise or if a non-LP player executes a queue-driven effect (like "random status")
├── %EmperorSkillButton (PanelContainer, z_index=14) [instance of Scenes/EmperorSkillButton.tscn]
├── %CardEffectPreview (PanelContainer, z_index=95) [instance of Scenes/CardEffectPreview.tscn]
├── %FlipPromptOverlay (Node2D) [instance of Scenes/FlipPromptOverlay.tscn] — editor-editable 3-layer flip cue (`GlowHaloSprite` using `battle_turn_shadow.png`, `SheenSprite` using `battle_turn.png`, `FlipArrowSprite` using `battle_turn_icon.png`, looped via `AnimationPlayer` `FlipPromptLoop`) shown on a selected face-down allied card that can be actively flipped (1 AP)
├── TurnInfoDisplay (RichTextLabel) [Scenes/TurnInfoDisplay.gd]
├── WaitingForOpponent (Panel, visible=false) → RichTextLabel, AnimationPlayer (Fade, RESET)
└── [Runtime children] 16x CardSlot (Scenes/CardSlot.tscn) named A1..D4 via GameBoardClient._ready()
```

### `Scenes/Card.tscn` (`uid://dibfjfp8qqqoe`)
```text
Card (Node2D, scale=(0.7, 0.7), material=Dissolve.tres) [Shared/Gameboard/Card.gd]
├── CardBackImage (Sprite2D, visible=false, z_index=0)
├── Highlight (Sprite2D, visible=false)
├── CardImage (Sprite2D)
│   └── Stats (Control) → Panel, AttackImage/Attack, HealthImage/Health
├── CardOutline (Sprite2D, z_index=-1)
├── Area2D (visible=false, monitorable=false) ──mouse_entered/exited──▶ Card._on_area_2d_mouse_entered/exited()
│   └── CollisionShape2D (RectangleShape2D 215x268)
├── ApCostImage (Sprite2D) → Cost (RichTextLabel)
├── TypeImage (Sprite2D) → Type (RichTextLabel)
├── AnimationPlayer (RESET, Actions, Attacks, CardAnimations)
├── %CardStateMachine (Node) [Shared/CardStates/CardStateMachine.gd]
└── Selected (AnimationPlayer: RESET, Selected)
```

---

## 3. Core Match Orchestrator & Stub

### `ClientEventHandler.gd`
- **Extends:** `Node`
- **Role:** Root controller of `Main.tscn`.
- **Dedicated Shaders (`Assets/Shaders/`):** `Card/` (`Dissolve.tres`, `held_card_glow.gdshader`, `board_card_shadow.gdshader`), `Placement/` (`placement_choice_band.gdshader`, `slot_hover_highlight.gdshader`, `landing_impact_burst.gdshader`, `landing_smoke_puff.gdshader`), `Spells/` (`spell_board_glow.gdshader`, `spell_target_ring.gdshader`), `Mulligan/` (5 shaders), and `UI/click_ripple.gdshader` (expanding left-click feedback ring spawned by `InputManager`). **Ripped VFX Sprites (`Assets/Battle/VFX/`):** `EF_shapeF55_01_A.png` / `EF_shapeF55_02_A.png` (4×4 additive 3D flip border flipbooks overlaid by `CombatUtil.spawn_flip_border_vfx()`) and `EF_UI01_01_A.png` / `EF_UI02_01_A.png` / `EF_UI03_01_A.png` (additive `+2` Move Range, `+2` Attack Range, and Double-Attack board unit badges rendered by `BaseCard.update_trait_badge_visuals()`). Completes the scene-load handshake (`notify_server_level_loaded.rpc_id(1)`), connects `NetworkInterface` RPC signals (including `board_units_synced` → `on_board_units_synced()` → `CombatUtil.queue_board_sync()`, and `spell_cast` → `on_spell_cast()`) and `InputManager`/`CardManager`/`MulliganManager` UI intents (including `spell_drag_cast_attempted` → `on_spell_drag_cast_attempted()`, `board_card_drag_initiated` → `CardManager.start_board_unit_drag()`, `board_unit_drag_move_attempted` → `_on_move_intent()`, and `board_unit_drag_attack_attempted` → `_on_attack_intent()`), owns the modal placement flow (`PlacementChoice` band-shader overlay with hover-enlarge and `choice_hovered` ghost preview), `PlacementVisuals` (`Script_GameBoard/PlacementVisuals.gd`: held-card glow frame, hovered-slot highlight supporting cyan move/placement and crimson attack tints, board ghost preview, board-drag ghost copy, vacated-slot move trail puff, and jagged-burst + smoke landing impact), `SpellCastVisuals` (`Script_GameBoard/SpellCastVisuals.gd`: full-board cyan glow shader with fade-out for local non-targeted spells, curved targeting pointer + glowing target rings for single/multi-target spells, and lengthened face-down → 3D flip-to-center cast animation for both players without showing the overlay for opponent casts), active-turn unit floating lift + soft drop shadow (`BaseCard.set_board_lift_visual()` + `refresh_all_board_lift_visuals()`), smooth `0.32s`/`0.34s` client move/swap glide animations with scale arc and vacated-slot puff (`CardMovementSystem.animate_card_board_glide()`), tethered board-unit drag clamped to origin + reachable move/attack tiles with slight rubber-band resistance (`CardManager.clamp_board_drag_position()`), AP cost preview (`TurnInfoDisplay.set_ap_preview()`) and red unaffordable hand costs (`PlayerHand.update_ap_cost_colors()`), resolves both `.tres` (`CardDatabase.get_card_resource()`) and legacy cards in `ClientDeck` and `_on_unit_placed()`, exhausts newly placed cards (face-up and set) before `place_on_board` plays with a post-animation `play_action_ready_visual()` transition for Charge/action refreshes, and dispatches animations to `CombatUtil` and movement/hand managers.

#### Variables & `@onready`
| Name | Type | Default / Source | Purpose & Integration |
| :--- | :--- | :--- | :--- |
| `is_game_active` | `bool` | `false` | Set `true` after initial hand settles. |
| `pending_draws` | `Array` | `[]` | Buffers draws arriving before `initial_hand_received`. *(Not replayed automatically yet.)* |
| `current_player_id` | `int` | `0` | Active player (`1` or `2`) updated by `_on_game_state_updated()`. |
| `current_ap` | `int` | `0` | Local player's current AP. |
| `max_ap` | `int` | `0` | Local player's max AP. |
| `game_round` | `int` | `0` | Current match round. |
| `p1_emperor_slot` / `p2_emperor_slot` | `Node` | `null` | Declared unused references (`$CardManager.emperor_position` is used instead). |
| `initial_hand_received` | `bool` | `false` | Set `true` in `_on_initial_state_received()`. |
| `is_awaiting_placement_choice` | `bool` | `false` | Modal lock during placement validation and `PlacementChoice` prompt. |
| `previous_player` | `int` | `-1` | Detects turn changes in `_on_game_state_updated()`. |
| `placement_choice_ui` | `Control` | `@onready $GameBoard/PlacementChoice` | Reference to `PlacementChoice`. |
| `combat_util` | `CombatUtil` | `@onready $CombatUtil` | Sequential combat/flip queue wired with `card_manager` and `client_event_handler`. |

#### Functions
- `_ready()`, `_safe_connect(sig, method)`
- `_on_mulligan_options(card_info_list)` — Creates visual cards via `Deck.create_visual_card()` and launches `MulliganManager.start_mulligan()`.
- `_on_mulligan_confirmed(kept_cards, returned_names)` — Shows `WaitingForOpponent`, frees mulligan cards, sends `NetworkInterface.request_mulligan_confirm()`.
- `_on_game_started()` — Waits briefly for the first `game_state_updated` RPC (`wait_for_active_player_id()`), plays `MulliganManager.play_coin_flip_reveal()` (`YOU GO FIRST!` / `YOU GO SECOND!`), fades out `MulliganManager`, runs `play_match_start_intro()`, and calls `NetworkInterface.request_initial_hand_state()`.
- `_on_game_over(winner_id)` — Forces zero deck-out display, shows Victory/Draw/Defeat overlay, disables `TurnEndButton`, locks `$CardManager.input_locked`.
- `_on_initial_state_received(my_cards_data, enemy_count)` — Spawns local `PlayerHand` cards and `EnemyHand` dummy cards.
- `_on_turn_end_pressed()` — Checks turn & Emperor on board, sends `NetworkInterface.request_end_turn()`.
- `_on_opponent_card_drawn(owner_id)` *(legacy helper)*, `_on_card_drawn(card_key, card_name, owner_id)`
- `_on_placement_attempted(card, target_slot)` — Returns card visually, locks input, awaits `NetworkInterface.request_placement_validate`, auto-places Emperor or opens `PlacementChoice.show_prompt()`, sends `NetworkInterface.request_play_card()`.
- `_on_game_state_updated(state)` — Updates HUD/deck counters, syncs `hand_card_costs` (`PlayerHand.apply_hand_card_costs()` for `Orphidon` cost auras & `Waillepen` cost discounts) and unaffordable red cost tinting, resets local turn card visuals on turn change, recomputes maps.
- `on_effect_damage_step(target_name, damage_amount, new_hp, is_dead, shield_popped)` — Queues per-hit split-damage steps into `CombatUtil.queue_effect_damage_step()` so multi-bounce effects (`Dullahan`, `Diwe`, `Purge`) play sequential `-1` floating numbers with brief pacing beats and dissolve on lethal hits; `CombatUtil.apply_board_units_sync()` also smoothly slides units relocated by effect (`Jehu`, `Satan`) and syncs `owner_player_id` team swaps (`Sappo Feruso`).
- `_on_unit_attack_initiated(...)` — Queues combat into `combat_util.queue_combat_sequence()`.
- `_on_deck_draw_intent()`, `_on_attack_intent(attacker, defender)`
- `_on_unit_placed(card_name, slot_name, card_data)` — Queues into `combat_util.queue_unit_placed()` -> `play_unit_placed_sequence()` so unit placement & landing impact finish cleanly before subsequent `board_units_synced` Battlecry effects/deaths execute; places local card or pops/initializes an `EnemyHand` dummy, syncs face-down state, marks `my_emperor_skill_used = true` on local Emperor placement (cooldown overlay), and calls `CardMovementSystem.place_card_in_slot()`.
- `_on_unit_flipped(card_name, is_face_down, card_data)` — Syncs reveal data if face-up and queues `combat_util.queue_flip()`.
- `_on_unit_moved(card_name, slot_name)` — Executes swap or move via `CardMovementSystem` and recomputes maps.
- `_on_move_intent(card, target_slot)`, `_on_card_clicked(card)` (selecting an already-selected flippable face-down allied card confirms the flip, while fast double-click via `_on_card_double_click(card)` remains active; calls `refresh_flip_prompt_overlay()`), `_on_deselection(_card)`, `_on_slot_clicked_empty(_slot, _unused)`, `refresh_flip_prompt_overlay()`, `_on_card_double_click(card)`
- `_process_draw(card_key, card_name, owner_id)`, `_find_card_node_by_name(c_name)`, `_get_placement_user_selection(ui_node)`, `_reset_local_card_visuals()`, `_return_card_to_hand(card, reset_overlays)`, `_unlock_player_input()`.

### `ClientMain.gd` *(Unused Stub)*
- **Extends:** `Node` — 1-line placeholder; not attached to any active scene.

---

## 4. GameBoard, Slots & Visual Decks (`Script_GameBoard/`)

### `Script_GameBoard/GameBoardClient.gd`
- **Extends:** `Node2D`
- **Variables:** `DEFAULT_SCALING`, `START_X_OFFSET`, `START_Y_OFFSET`, `START_X`, `X_GAP = 118`, `START_Y = 110`, `Y_GAP = 143`, `board_slots: Array = []`.
- **Functions:** `_ready()` (instantiates 4×4 `CardSlot.tscn` grid `A1`–`D4` with `CardSlotData`), `get_slot_by_name(slot_name)`, `set_turn_end_button(is_enabled)`.

### `Script_GameBoard/CardSlot.gd`
- **Extends:** `Node2D`
- **Variables:** `move_circle`, `attack_circle`, `spell_circle`, `artifact_circle`, `placement_circle`, `card_action_overlay`, `slot_collision`, `is_highlighted`, `data: CardSlotData`, property proxies (`is_occupied`, `card_in_slot`, `snare_in_slot`), `CIRCLE_RADIUS = 65.0`, `DEFAULT_SIZE = Vector2(206, 253)`, `DEFAULT_SHAPE`, `CIRCLE_SHAPE`.
- **Functions:** `_ready()` (joins `"CardSlots"`, sets `name = data.slot_name`), `reset_overlays()`, `update_highlight(mode, valid)`, `highlight_for_movement()`, `highlight_for_attack()`, `highlight_for_spell_target()`, `highlight_for_artifact()`, `highlight_for_placement(valid)`, plus stubs `is_valid_initial_placement()`, `is_adjacent_to_emperor()`, `is_adjacent_to_ally()`.

### `Script_GameBoard/ClientDeck.gd`
- **Extends:** `Node2D`
- **Variables:** `CARD_SCENE_PATH`, `DECKOUT_TEXTURE`, `was_in_deckout`, `deck_out_timer = 3`, `original_texture`, `remaining_cards_label`, `card_back_sprite`, `card_back_2`, `area_2d`, `draw_sprite`, `draw_cost_label`, `cooldown_badge`, `deck_out_overlay`, `anim_player`.
- **Functions:** `_ready()`, `update_deck_state(count, is_clickable, draw_cost, time_left)`, `update_deckout_timer(time_left)`, `count_down_update()`, `force_zero_display()`, `create_visual_card(card_db_key, specific_name)`, `_set_card_data(...)`, `setCardTexture(...)`, `set_deck_clickable(clickable)`, `update_draw_availability(...)`, `set_deck_drag_preview(...)`.

### `Script_GameBoard/ClientEnemyDeck.gd`
- **Extends:** `Node2D`
- **Variables:** `DECKOUT_TEXTURE`, `original_texture`, `was_in_deckout`, `deck_out_timer = 3`, `remaining_cards_label`, `card_back_sprite`, `card_back_2`, `deck_out_overlay`, `anim_player`.
- **Functions:** `_ready()`, `update_deck_state(count, time_left)`, `update_deckout_timer(time_left)`, `count_down_update()`, `force_zero_display()`.

### `Scenes/DeckOutOverlay.tscn`, `Scenes/DeckOutOverlay.gd` & Shaders/SFX (`deckout_monster_aura.gdshader`, `deckout_crack_veins.gdshader`, `Assets/Audio/DeckOut/`)
- **Visual & Audio Design:** Symmetrical on both Player `Deck` (`+6°`, `0.466x` in bottom-right margin) and `EnemyDeck` (`-9°`, `0.36x` at `(166, 24)` in top-left margin outside the board). Uses `Assets/Battle/battle_countcard_spine.png` (`black`, `up`, `dwn`, `teeth_up`, `teeth_01`, `eyes_lig`, `L_eye`, `R_eye`, `R_eye_red`, `broken01..04`), `deckout_crack_veins.gdshader` for organic radial glass-fracture veins extending outward past the central Spine shatter, `deckout_monster_aura.gdshader` for reversible crimson-magenta flames + black whip tendrils, a level `[clock] N` banner (`battle_countnumber_bg.png` + `battle_btn_time.png`), and native `AudioStreamPlayer` SFX (`deckout_crack.wav`, `deckout_monster_enter.wav`, `deckout_tick_ding.wav`).
- **Full Symmetrical Sequence (`ClientDeck.gd` & `ClientEnemyDeck.gd`):**
  1. **Enter (`count <= 0`):** Normal deck fades out (`0.26s`) → `deckout_crack.wav` (`2.74s`) plays across progressive Spine shatter (`broken01..04`) + organic extending fracture veins (`CrackVeinsRect`), holding the cracked state until `2.70s` → `deckout_monster_enter.wav` plays as the monster emerges, eyes peek open first, and crack + veins fade out & hide completely (`3.25s`) → grin opens, crimson-magenta smoky aura billows outward (`flow_direction = +1.0`), and `[clock] 3` banner unfolds vertically.
  2. **Idle & Countdown Ticks (`3 → 2 → 1`):** Zero crack on screen; `deckout_tick_ding.wav` plays on each tick as eyes escalate to crimson red and jaws widen.
  3. **Retreat (`count > 0`, card sent back to deck):** Zero crack; aura reverses inward (`flow_direction = -1.0`, `-> <-`) pulling into the monster as the banner collapses and monster fades away, emitting `retreat_finished` so the normal deck fades smoothly back in.

### `Scenes/DeckOutSwallowEffect.tscn` & `Assets/Shaders/Effects/deckout_swallow.gdshader`
- **6.25s Audio-Synced Tornado Vacuum Finale (`CanvasLayer` layer `85`, `deckout_finale_swallow.wav`):** Pure transparent swirling wind-ribbon shader (no `BackBufferCopy` screen-copy ghosting). On `reason == "deck_out"`, only the losing player's deck dings to `0` (`deckout_tick_ding.wav`), followed after `0.45s` by the `6.25s` `deckout_finale_swallow.wav` audio: `0.0s–2.5s` slow inhale/jaw-widening & card tremble, `2.5s–5.45s` escalating localized corner tornado suction pulling hand cards, adaptive randomly scattered board slots (`select_eaten_slots()` — swallows most losing-occupied slots leaving 1–2 behind, plus ~half the board in sparse late-game states or 1–2 empty slots on crowded boards), heroes, and finally Emperor into the monster's mouth, `5.45s–6.25s` monster snaps its jaws shut (`snap_mouth_shut()`) and vortex clears right as the audio ends → `MatchMenuOverlay`. Standalone F6 tester lives at `Scenes/Tests/DeckOutTestScene.tscn`.

### `Script_GameBoard/CardPreview.gd`
- **Extends:** `Node2D`
- **Variables:** `card_back_image`, `card_outline`, `card_image`, `attack_label`, `health_label`, `attack`, `health`, `ap_cost`, `cost_label`, `type`, `type_label`, `MODULATE_OPAQUE`, `MODULATE_TRANSPARENT`.
- **Functions:** `_ready()`, `display_card(card_data_source: BaseCard, show_face_up: bool)`.

---

## 5. Input, Hands, Mulligan & HUD (`InputScripts/` & `Scenes/`)

### `InputScripts/InputManager.gd` (`class_name InputManager extends Node2D`)
- **Signals:** `left_mouse_button_clicked`, `left_mouse_button_released`, `card_drag_initiated`, `board_card_move_intent`, `mulligan_card_toggled`, `board_card_deselected_intent`, `slot_clicked_intent`, `deck_draw_card_intent`, `attack_intent`, `card_single_clicked_on_board_intent`, `card_double_clicked_on_board_intent`.
- **Variables:** `COLLISION_MASK_CARD = 1`, `COLLISION_MASK_DECK = 4`, `COLLISION_MASK_CARD_SLOT = 2`, `card_manager_reference`, `deck_reference`, `mulligan_manager_ref`, `click_timer` (`0.16s`), `first_click_card_candidate`.
- **Functions:** `_ready()`, `_input(event)`, `_on_click_timer_timeout()`, `_get_card_under_cursor_for_board_actions()`, `_get_mulligan_card_under_cursor()`, `_process_other_click_targets()`.

### `InputScripts/PlayerHand.gd` (`class_name PlayerHand extends Node2D`)
- **Constants & Variables:** `CARD_BASE_WIDTH = 227.0`, `CARD_IN_HAND_SCALE_FACTOR = 0.5`, `SCALED_CARD_WIDTH_IN_HAND = 113.5`, `HAND_Y_POSITION = 700`, `DEFAULT_CARD_MOVE_SPEED = 0.4`, `HOVER_LIFT_AMOUNT = 50.0`, `BASE_HOVER_PUSH_ADJACENT = 50.0`, `BASE_HOVER_PUSH_SECOND_NEIGHBOR = 25.0`, `Z_INDEX_HOVERED_CARD = 20`, `Z_INDEX_BASE_IN_HAND = 2`, `HAND_START_X = 260`, `HAND_VISIBLE_WIDTH = 700`, `MAX_CARDS_FOR_GENEROUS_SPACING = 6`, `MIN_EFFECTIVE_SPACING_FACTOR = 0.3`, `FRAMES_TO_IGNORE_HOVER = 3`, `player_hand_cards: Array[BaseCard]`, `currently_truly_hovered_card: Card`, `current_overlap_factor: float`, `card_just_returned_from_drag: Card`, `ignore_hover_for_card_frames: int`, `processing_paused: bool`, `card_manager_reference`, `mulligan_manager_ref`.
- **Functions:** `_process(_delta)`, `set_processing_paused(pause)`, `add_card_to_hand(card, speed)`, `remove_card_from_hand(card)`, `_get_topmost_hand_card_under_mouse()`, `update_all_card_visuals_in_hand(animation_speed)`, `_calculate_base_x_positions(card_count)`, `animate_card_to_position(card, new_position, speed)`.

### `InputScripts/EnemyHand.gd` (`class_name EnemyHand extends Node2D`)
- **Constants & Variables:** `DUMMY_CARD_SCENE` (`Scenes/EnemyCard.tscn`), `CARD_WIDTH = 110`, `HAND_Y_POSITION = -30`, `DEFAULT_CARD_MOVE_SPEED = 0.8`, `HAND_START_X = 340`, `HAND_WIDTH = 630`, `player_hand: Array = []`, `center_screen_x: float`.
- **Functions:** `_ready()`, `add_card_to_hand(speed, start_global_position)`, `animate_drawn_enemy_card(card, final_position, speed)`, `update_hand_positions(speed)`, `calculate_card_position(index)`, `animate_card_to_position(card, new_position, speed)`, `remove_card_from_hand(card)`, `get_card_nodes_in_hand()`.

### `InputScripts/MulliganManager.gd` (`class_name MulliganManager extends Control`)
- **Signal:** `mulligan_choices_confirmed(kept_card_nodes: Array[BaseCard], card_db_keys_to_return: Array[String])`
- **Scene Layout (`Scenes/MulliganManager.tscn`):** Holds all static UI and template nodes editable directly in the Godot editor (`MulliganBackBuffer`, `MulliganBackdropBlur`, `MulliganHeader` with `LeftLine`/`ReplaceTitle`/`RightLine`/`ReplaceSubtitle`, `CardGlowLayer/CardGlowTemplate`, `ReplaceOverlayLayer/ReplaceOverlayTemplate` with `DimScrim`/`ReverseIcon`, `MulliganTimerContainer` with `TimerRingRect`/`TimerNumberLabel`, `ConfirmButton` with `ConfirmButtonShaderBg`, and `CoinFlipContainer` with `CoinPivot/CoinRect`, `CoinFaceLabel`, `CoinResultLabel`, and `CoinSubLabel`).
- **Dedicated Shaders (`Assets/Shaders/Mulligan/`):** All 6 shaders (`mulligan_backdrop_blur.gdshader`, `mulligan_card_glow.gdshader`, `mulligan_replace_icon.gdshader`, `mulligan_timer_ring.gdshader`, `mulligan_confirm_button.gdshader`, `mulligan_coin.gdshader`) are assigned directly in `MulliganManager.tscn`; per-card glow & reverse overlays are duplicated from the scene templates at runtime.
- **Behavior:** Shown immediately on `Main.tscn` load (`show_loading_backdrop()`) so the unblurred board/HUD never flashes during the ~1s handshake; kept cards preserve their slanted fan rotation and remain visible on screen while waiting for the opponent after confirm; returned cards glide toward `%Deck` while continuously shrinking to zero and fading out (without flipping face-down onto the hidden deck); `play_coin_flip_reveal()` fades out the kept cards, spins a gold/silver coin (`1ST` / `2ND`), and holds the `"YOU GO FIRST!"` / `"YOU GO SECOND!"` banner for `1.65s` before fading into the live board.
- **Constants & Variables:** `CARD_SPACING = 38.0`, `CARD_BASE_WIDTH = 227.0`, `CARD_BASE_HEIGHT = 276.0`, `FAN_MAX_DEGREES = 4.5`, `FAN_ARCH_DROP_Y = 14.0`, `MULLIGAN_DURATION_SECONDS = 30.0`, `cards_in_mulligan: Array[BaseCard]`, `selected_mulled_cards: Array[BaseCard]`, `mull_phase: bool`, `timer_active: bool`, `time_remaining: float`, `confirm_button: Button`.
- **Functions:** `_ready()`, `_process(delta)`, `sync_size_to_viewport()`, `connect_confirm_button_feedback()`, `reset_header_text()`, `show_loading_backdrop()`, `show_waiting_state()`, `hide_coin_flip_ui()`, `set_coin_face_visuals(show_first_face)`, `play_coin_flip_reveal(is_going_first, hold_seconds)`, `fade_out_and_stop(duration)`, `start_mulligan(cards_in_mull)`, `display_mulligan(card_node, index, card_count, screen_center_x, display_y)`, `toggle_mulligan_selection(card_node)`, `update_card_selection_visuals(card_node, is_selected)`, `update_timer_visuals()`, `stop_mulligan_ui()`, `_on_ConfirmButton_pressed()`, `animate_card_return(card_node)`.

### `InputScripts/PlacementChoice.gd` (`extends Control`)
- **Signals:** `choice_made(place_is_face_up: bool)`, `placement_cancelled`, `choice_hovered(is_face_up: bool)`
- **Scene Layout (`Scenes/PlacementChoice.tscn`):** Directly holds the `placement_choice_band.gdshader` background (`PanelContainer/BandShaderBackground`), `StyleBoxEmpty` panel override, centered `1200×720` layout (`scale = 1.0`), `CancelButton`, and `"Flipped"` / `"Set"` labels so everything is visible and editable in the Godot editor.
- **Variables:** `prompt_panel`, `face_up_clickable_area`, `face_up_preview`, `face_up_label`, `set_face_down_clickable_area`, `set_face_down_preview`, `set_face_down_label`, `cancel_button`, `current_card_being_placed`, `fade_tween`.
- **Functions:** `_ready()`, `center_panel_for_viewport()`, `on_choice_mouse_entered(choice_area, is_face_up)`, `on_choice_mouse_exited(choice_area)`, `on_face_up_area_gui_input(event)`, `on_set_face_down_area_gui_input(event)`, `on_cancel_button_pressed()`, `show_prompt(card_to_place)`, `hide_prompt()`.

### `Scenes/TurnInfoDisplay.gd` (`extends RichTextLabel`)
- **Variables:** `_active_player_id: int = 0`, `_current_ap: int = 0`, `_max_ap: int = 0`, `_turn_num: int = 0`, `_temp_error_message: String = ""`, `_error_timer: Timer`.
- **Functions:** `_ready()` (connects `NetworkInterface.game_state_updated`, builds `3.0s` one-shot `_error_timer`), `_on_game_state_updated(state)`, `show_error_message(msg)`, `_clear_error()`, `update_text()` (renders BBCode player vs. opponent names, round, active turn, AP, and error banner).

### `InputScripts/EmperorSkillButton.gd` & `Scenes/EmperorSkillButton.tscn` (`class_name EmperorSkillButton extends Control`)
- **Visual Design:** Bottom-left Emperor combat widget built with original battle sprites (`Assets/Battle/battle_clip_left_bg.png` angled backdrop glow, English-named `Assets/EmperorPortraits/*_combat_portrait.png` faction portraits, `CombatAtlas2.png` slanted ribbon bar + AP diamond badge, and `Battle_Cdicon.png` + `Battle_Hourglass.png` circular cooldown overlay).
- **Cutoff-Art Handling (`Assets/Shaders/UI/emperor_portrait_mask.gdshader`):** Anchored flush to the bottom-left screen corner while the shader gently feathers the right diagonal cutoff and bottom tuck behind the ribbon bar, keeping the top edge unclipped so hair, hats, and shoulders pop above the frame; also applies desaturation/dimming when unavailable.
- **Behavior & AP Diamond States (shared with `ClientDeck.gd`):** Binds as soon as the player's Emperor is known (hand or board) so the faction portrait and `2` AP cost appear immediately; **drag-only** activation with global `_input()`, focus-loss (`NOTIFICATION_APPLICATION_FOCUS_OUT` / `NOTIFICATION_WM_WINDOW_FOCUS_OUT`), `_process()` mouse-button guards, and modal `set_interaction_locked()` during placement/target-selection/drags so it cannot be triggered while placing cards and OS focus changes (e.g. PrintScreen) never leave a stuck pointer. Also gated by Emperor action economy & statuses on both Server (`BattleManager.handle_emperor_skill_request` / `execute_attack`) and Client (`ClientEventHandler.refresh_emperor_skill_button`): attacking with the Emperor disables Emperor Skill for the turn (and vice versa), and `PARALYZED` / `SLUMBER` or fresh placement disables it with the cooldown overlay. Ready state shows a bright glowing cyan diamond + white cost number; unavailable states show a black diamond with a subtle silver rim + red cost number (or white cost number if on cooldown while affordable), plus the circular hourglass badge when used this turn (mirrored on `Deck/CooldownBadge` via `ClientDeck.update_draw_availability()`). Dragging draws a curved pointer with a pulsing placement circle at its tip (`SpellCastVisuals`) and highlights valid target slots via `CardSlot.update_highlight("spell" | "artifact")` with bouncing arrows and pulsing circles (gold for Artifacts & Veda's Emperor Skill, cyan/purple for targeted Spells & LP's Emperor Skill).

### `InputScripts/StatusQueuePanel.gd` & `Scenes/StatusQueuePanel.tscn` (`class_name StatusQueuePanel extends PanelContainer`)
- **Behavior:** Hidden until the local player's Emperor is on the board, then displayed for Lost Paradise or once a non-LP player triggers a queue-driven effect (`has_been_used`). Keeps the 4 status icons in their fixed queue order, moves the glowing purple highlight border to `current_index` as the queue advances, and provides hover tooltips describing each Curse (`Blindness`, `Grounded`, `Paralyzed`, `Slumber`) with a `[NEXT]` marker on the active Curse.

### `Scenes/UI/TurnHistoryPanel.tscn` & `Scenes/UI/TurnHistoryPanel.gd`
- **Behavior:** Compact vertical minicard strip along the left edge of `Main.tscn` logging recent Played, Flipped Up, and Spell Cast actions (ally & enemy). Hovering any history entry previews the full card via `CardEffectPreview`.

### `Scenes/UI/TutorialOverlay.tscn` & `Scenes/UI/TutorialOverlay.gd`
- **Behavior:** 5-slide interactive How-to-Play modal launched from `MainMenu.tscn` featuring a live rendered 4×4 mini game board (`SubViewport` with real `CardSlot.tscn`, `Card.tscn`, arena backgrounds, `CombatUtil` attack lunges, and `CardVFXController` VFX) explaining board flow, 2-tile Emperor / adjacent Hero placement, Set & Flip rules, combat/statuses, and win conditions.

### `Scenes/UI/BotMatchSetupOverlay.tscn` & `Scenes/UI/BotMatchSetupOverlay.gd` (Offline Play vs Bot)
- **Behavior:** Launched from the **"Play vs Bot"** button on `MainMenu.tscn`. Lets the player select any validated deck from `DeckStorage`, choose a curated Bot preset (`Random`, `LP — Curse Control`, `LP — Demon Tempo`, `LP — Meta Control`, `Veda — Injured Fury`, `Veda — Iron Fortress`, `Veda — AGRO!Veda (Meta)`, `Veda — Stall4Robe OTK (Meta)`), and choose Bot difficulty (`Smart (Tactical)` or `Normal`). Starts `Main.tscn` with `ConnectionManager.prepare_local_bot_match()`, booting `Shared/Bot/LocalMatchHost.gd` through `NetworkInterface` so matches run 100% offline with zero server required and Rematch support in `MatchMenuOverlay.gd`.

### `InputScripts/CardEffectPreview.gd` & `Scenes/CardEffectPreview.tscn` (`class_name CardEffectPreview extends VBoxContainer`)
- **Visual Design:** Translucent dark rounded dual-panel layout (`bg_color` alpha `0.78` / `0.74`, matching the original game reference):
  - `MainCardPanel`: Cyan card title, inline ATK/HP icons (`UniversalCard Attr Atlas.png`) for units (innate ATK separated from artifact bonus), auto-highlighted cyan keyword BBCode description with inline `[img=16x16]` icon substitution for all `{token}` placeholders plus plain-text `FaceUp`/`Face-Up`/`Face Up` normalization (`Assets/StatusIcons/`) and explicit `custom_minimum_size.x` so `RichTextLabel(fit_content = true)` never collapses vertically, optional `MiniCardFrame` thumbnail, editor-editable `ArtifactSection` (equipped Artifact name, `+ATK/+HP`, turns remaining, and effect text), and `BuffSection` (`Buff effect:` active status icon strip) in `BOARD` inspection mode for both allied and face-up enemy units.
  - `KeywordPanel`: Separate compact box below `MainCardPanel`, shown only when keywords/active statuses (or equipped artifact keywords) match `KEYWORD_GLOSSARY`.
- **Modes & Triggers (`enum PreviewMode { HAND, BOARD, MULLIGAN, EMPEROR_SKILL }`):** Instant hover preview applies **only to cards in hand**; **Board** (both allied and face-up enemy units) and **Mulligan** cards use left-click **hold-to-inspect** (`0.35s` hold in `InputManager`, quick tap still selects on board or toggles Replace in Mulligan); **Emperor Skill** button waits `0.45s` on hover before showing details. Renders at `z_index = 110` above `MulliganManager`.

### Targeted Battlecries, Status/Taunt Pointers, Board Artifact & Trait Badges
- **Mandatory Battlecry Targeting:** Choosing **Flipped** in `PlacementChoice` checks `EffectManager.get_card_enter_targeting_info(card, 1)`. If `1` valid candidate exists, it auto-selects with no popup; if `2+` candidates exist, `TargetSelectionBanner.show_banner(..., allow_cancel = false)` opens a non-cancellable target picker (no `X` button, Right-Click/Escape disabled) with `SpellCircle` target highlights before sending `NetworkInterface.request_play_card(..., target_card_names)`. `InputManager` ignores underlying board clicks while `is_awaiting_placement_choice` is true and cancels pending `ClickTimer` callbacks before entering target selection so `SpellCircle` target pointers stay visible alongside the banner.
- **Status-Aware & Taunt-Aware Board Pointers (`BoardStateManager.gd`, `CombatUtil.gd`):** `BoardStateManager._calculate_options_for_unit()` respects `synced_status_ids`: `PARALYZED` / `SLUMBER` block both movement and attack pointers (and board dragging); `GROUNDED` / `CANNOT_MOVE` block movement pointers; `BLINDNESS` / `CANNOT_ATTACK` block attack pointers; `TAUNT` restricts attack pointers strictly to enemy Taunt units in range (unless `IGNORE_TAUNT`); `INVISIBILITY` hides enemy units from attack pointers (unless `IGNORE_INVISIBILITY`). `CombatUtil.apply_board_units_sync()` and combat resolution immediately recompute movement/attack maps, board lift visuals, and Emperor Skill availability so waking from `SLUMBER` on damage restores pointers immediately.
- **Board Artifact & Trait Visuals (`BaseCard.gd`):** `update_artifact_badge_visuals()` renders the top-left duration timer pill using `Assets/Battle/battle_btn_time.png` + `Ca_font-Regular.ttf` (leaving the top-right Type indicator uncovered) and cyan-rimmed bonus ATK/HP pills tucked beside ATK/HP from synced `artifact` snapshots; `update_trait_badge_visuals()` refreshes on board sync/placement (`EF_UI01_01_A` move range +2, `EF_UI02_01_A` attack range +2, `EF_UI03_01_A` double attack).
- **Directional Attack Lunge & Frame-by-Frame Timeline Editor (`CombatUtil.gd`, `AttackLungeTimelineRig.gd`, `Scenes/VFX/AttackLungeEditor.tscn`, `Assets/Animations/AttackLungeTimeline.tres`, `AttackMotionConfig.gd`, `Assets/Animations/DefaultAttackMotion.tres`):** Replaces the removed `AttacksAnimations.res` `AnimationPlayer` library across both real matches (`CombatUtil._play_combat_sequence()`) and `CardSandbox.play_sandbox_attack_sequence()`. Open `Scenes/VFX/AttackLungeEditor.tscn` in Godot, select `AnimationPlayer`, and scrub/edit `attack_lunge` (`Assets/Animations/AttackLungeTimeline.tres`) frame-by-frame in the **Animation** dock (tracks: `forward_offset`, `perp_offset`, `lift_y`, `scale_parallel`, `scale_perpendicular`, `tilt_degrees`, `shadow_alpha`, `shadow_offset_y`, `defender_knockback`, `defender_shake`, `defender_flash`, `defender_scale_parallel`, `defender_scale_perpendicular`, and the `on_impact_frame` method-track marker). At runtime, `CombatUtil.run_attack_lunge_from_timeline()` samples those exact tracks and projects them dynamically along any attack direction (with `DefaultAttackMotion.tres` ranged cap `max_forward_lunge_distance` / `contact_stop_offset`). `CardSandbox` defers combat damage to `on_impact` and pauses `process_next_death_in_queue()` while `is_combat_lunge_active` so mutual-death attacks always play their full lunge before dissolving.
- **CardSandbox Board Parity (`CardSandbox/CardSandbox.gd`, `Script_GameBoard/PlacementVisuals.gd`):** `CardSandbox` now reuses `PlacementVisuals` (scale-safe hover highlight & move trail puff centering via `get_global_transform().get_scale()`) for real-match tethered drag-to-move / drag-to-attack with rubber-band slot clamping, simultaneous cyan move / red attack highlights via `CardSlot.update_highlight()`, `refresh_all_board_lift_visuals()`, and the same status/Taunt/Invisibility targeting rules (`StatusSystem.can_unit_move`, `can_unit_attack`, `get_valid_attack_targets`). Clicking a unit in `Inspect` mode previews its valid moves/attacks; dragging it moves/swaps or attacks directly, while existing `Move`/`Attack` click modes share the same `execute_sandbox_move()` / `execute_sandbox_attack()` paths.
- **Shader Drop Shadow & Clean `CardOutline` (`Scenes/Card.tscn`, `BaseCard.gd`, `CardStateMachine.gd`, `CardSandbox.gd`):** Removed the legacy `Highlight` `Sprite2D` from `Scenes/Card.tscn` and placed the `BoardDropShadow` `ColorRect` (`res://Assets/Shaders/Card/board_card_shadow.gdshader`, `z_index = -2`) directly inside `Scenes/Card.tscn` so it is editable in the Godot Inspector (`BaseCard.ensure_board_shadow_node()` reuses it). `CardOutline` now stays strictly a card outline—`CardStateMachine._select_on_board()` / `_deselect_on_board()` no longer shrink/offset `CardOutline` as a fake shadow, and instead fade `BoardDropShadow` on hover, drag, lift, and selection.
- **High-Contrast Framing (`GameBoard.tscn`):** `BgGeneralBg` is darkened (`Color(0.22, 0.23, 0.34, 1)`) while `BattleBgAsura` is a sibling at `z_index = -19` so the outer margins stay deep midnight navy and purple card backs stand out clearly.

---

## 6. Menu & Lobby UI (`UI/`)

### `UI/MainMenu.gd` (`extends Control`)
- **Variables:** `name_line_edit: LineEdit`, `status_label: RichTextLabel`.
- **Functions:** `_on_OnlineButton_pressed()` (validates non-empty name, plays `"Online: Work In Progress"` fade), `_on_LANButton_pressed()` (calls `ConnectionManager.set_player_name()` and loads `res://UI/LANMenu.tscn`), `_on_ExitButton_pressed()` (`get_tree().quit()`).

### `UI/LANMenu.gd` (`extends Control`)
- **Variables:** `ip_line_edit`, `port_line_edit`, `status_label`.
- **Functions:** `_ready()`, `_on_HostButton_pressed()` (calls `ConnectionManager.host_game(port)` and loads `res://UI/HostLobby.tscn`), `_on_JoinButton_pressed()` (calls `ConnectionManager.join_game(ip, port)` and loads `res://UI/ClientLobby.tscn`), `_on_BackButton_pressed()` (loads `res://UI/MainMenu.tscn`).

### `UI/HostLobby.gd` (`extends Control`)
- **Role:** Listen-server host lobby UI (note: dedicated server uses `Server.tscn`, not `HostLobby`).
- **Variables:** `ip_display_label`, `port_display_label`, `player1_status_label`, `p1_ready_indicator`, `player2_status_label`, `p2_ready_indicator`, `ready_button`, `lobby_status_label`, `countdown_label`, `force_close_server_button`, `local_player_is_ready: bool = false`.
- **Functions:** `_ready()`, `_on_ReadyButton_pressed()`, `_update_ready_button_appearance()`, `_on_ForceCloseServerButton_pressed()`, `_on_player_list_updated(dict)`, `_on_all_players_ready_status_changed(all_ready)`, `_on_game_starting_countdown(time_left)`, `_on_lobby_peer_connected(_id)`, `_on_lobby_peer_disconnected(_id)`, `_update_lobby_status_label()`, `_on_start_game_now()`.
- **Quirk:** `_ready()` connects `ConnectionManager.start_game_now`, which no longer exists on `ConnectionManager` (replaced by `load_game_scene`).

### `UI/ClientLobby.gd` (`extends Control`)
- **Portrait Facing (`-> <-`):** `EMPEROR_PROFILES` stores each portrait's natural `faces_right` orientation (`Emperor of Lost Paradise`: `true`, `VedaEmperor1`: `false`); `apply_emperor_visuals(..., should_face_right)` sets `portrait_rect.flip_h = (naturally_faces_right != should_face_right)` so the left slot (You) always faces right (`->`) and the right slot (Opponent) always faces left (`<-`).
- **Variables:** `my_emperor_portrait`, `other_emperor_portrait`, `emperor_option`, `ready_button`, `lobby_status_label`, `countdown_label`, `exit_lobby_button`, `local_player_is_ready: bool = false`.
- **Functions:** `_ready()`, `_on_load_game_scene()` (switches to `res://Main.tscn`), `_on_ReadyButton_pressed()` (`ConnectionManager.rpc_id(1, "server_set_player_ready", local_player_is_ready)`), `_update_ready_button_appearance()`, `_on_ExitLobbyButton_pressed()`, `_on_player_list_updated(dict)`, `_update_slot_ui(...)`, `_reset_lobby_ui(msg)`, `_on_all_players_ready_status_changed(all_ready)`, `_on_game_starting_countdown(time_left)`, `_on_start_game_now()` *(legacy unused)*, `_on_server_disconnected_from_nm()`, `_on_server_disconnected_from_mp_api()`, `_update_lobby_status_label()`.

### Deck Editor, FullCardView & Asset Preloading (`UI/DeckEditor.*`, `Scenes/UI/FullCardView.*`, `Scripts/CardAssetPreloader.gd`)
- **`Scripts/CardAssetPreloader.gd`**: Starts threaded background preloading (`ResourceLoader.load_threaded_request`) of active mini/small card atlases and rarity frames during `MainMenu._ready()`, holds strong references across scene transitions, and caches `CardCatalog.load_all_cards()` (warm `DeckEditor` open ~150 ms).
- **`UI/DeckEditor.tscn` + `UI/DeckEditor.gd`**: Local deck builder (`user://decks/*.json`, 30 cards + 1 Emperor, 3x B/N/R, 2x SR, 1x SSR, inspect-only Emperor & Tokens, Lost Paradise 4-Curse Queue drag reordering with immediate child clearing on reset). Uses a large `Menu` button, compact deck selector, larger `ValidationStatusLabel` (`16px`), custom high-res crest + text `FactionSelectButton` / `FactionDropdownPanel`, and reusable editor-editable scenes under `UI/DeckEditorComponents/` (`FactionDropdownRow.tscn`, `KeywordTooltipBody.tscn`, `RelatedCardPreviewRow.tscn`, `DrawerSkillRow.tscn`). Uses progressive first-batch streaming (`FIRST_GRID_BATCH = 20` + `16/frame`) and node pooling (`tile_pool`, `sidebar_small_pool`).
- **`UI/DeckCardTile.*` & `UI/DeckCardSmall.*`**: Collection tiles use `Assets/UI/DeckEditor/max_copies_indicator.png` (red two-cards-in-circle overlay) when maxed, honor `modulate` + `desaturate` in `card_rounded_clip.gdshader` / `deck_small_card_mask.gdshader` so dragged source cards genuinely gray out, and hide `QualityFrameRect`/`QualityFlareRect`/`CountPillPanel` on the dragged ghost (`set_drag_ghost_mode(true)`). Small deck-list cards use `Assets/CardSmallAtlas/<Faction>SmallAtlas.tres`.
- **`Scenes/UI/FullCardView.tscn` + `Scenes/UI/FullCardView.gd`**: Dynamic `878×1554` full-card renderer with `NinePatchRect` `SkillCellRect` that expands vertically with top/bottom/right padding (`20px`/`26px`) and steps font size `28 -> 24` for long descriptions, mipmapped `SystemFont` + `textures/canvas_textures/default_texture_filter = 1` (`Linear`) for smooth scaled text, `CardRelatedLinks.gd` clickable narrow-pool/token links, and `CardKeywordGlossary.gd` hover explanations for triggers, board states, combat keywords, and curses on normal cards, inside token full art, and inside the compact hoverable `ModalLinkTooltipPanel` (`ModalSubTooltipPanel`).

---

## 7. Legacy Resource Generator Tools (`Tools/`)

- **`Tools/CardResource.gd`** (`class_name CardResource extends Resource`): Legacy resource schema (`card_name`, `attack`, `health`, `ap_cost`, `card_type`, `atlas_region: String`, `faction: String`, `move_range`, `attack_range`, `effects: Array[String]`).
- **`Tools/CardResourceMaker.gd`** (`extends Node`): Legacy batch `.tres` generator referencing obsolete `CARD_DATABASE_PATH = "res://Scripts/CardDatabase.gd"`, `BASE_UNIT_PATH = "res://units/"`, and `CARD_RESOURCE_PATH = "res://Scripts/CardResource.tres"`. Holds `card_database` and `FACTION_MAP`; implements `_ready()`, `load_card_database()`, `auto_generate_tres_files()`, and `create_card_resource(file_path, card_name, card_data)`.
- **`Tools/TextureRect.gd`**: Const `Region` dict defining `MoveCircle`, `ArtifactCircle`, `AttackCircle`, `SpellCircle` `Rect2` coordinates.

---

## 8. Live Card Editor & Sandbox (`CardSandbox/CardSandbox.tscn` + `CardSandbox/CardSandbox.gd`)

- **`CardSandbox/CardSandbox.gd`** (`extends Control`): Standalone local sandbox & card editor (run with **F6** on `res://CardSandbox/CardSandbox.tscn`; UI hierarchy lives directly in `CardSandbox.tscn` with `%UniqueNames` and `Background` at `z_index = -10` so `CardSlot` outlines render cleanly).
  - **Left Panel:** `FuzzySearch` card browser (`CardCatalog.load_all_cards()`), `New` (adds blank card to dropdown), `Save .tres`, `Undo`, live `Card.tscn` preview + Godot 4.8 `resize_font_to_fit` title/description labels, `Card Name`/`Character`/`ID`/stat/atlas editors, **Pick Region...** visual atlas popup (auto-slice + drag-box + hover box), **Innate Keywords** checkboxes, and adaptive **Scratch-style Effect Builder** (`+ Add Effect`, `WHEN`/`TARGET`/`IF`/`DO`, `+ Add Action`, `Summon`/`Transform`/`ForceAttack`/`RefreshActions`/`Replay`).
  - **Center Panel:** 4×4 `CardSlot` sandbox board (`board_slots`) enforcing game rules: `Place Up` (exhausts actions, fires `ON_ENTER` + `ON_FLIP_UP`), `Place Set` (`CardBackImage` at `z_index = 0`), `Move` (`PlacementValidator.get_reachable_tiles()` BFS + ally swap), `Attack` (`StatusSystem.get_valid_attack_targets()` respecting range, Taunt, no Ploys, and `IGNORE_RETALIATION`), `Flip` (1 AP, blocks Emperors, fires `ON_FLIP_UP` only without re-triggering Battlecry), `Cast Spell`, and `Inspect`. Dead units (`current_health <= 0`) are automatically freed from `board_root`.
  - **Right Panel:** Active turn switcher, full LP Queue order display (`[CURRENT] -> ...`), P1/P2 `AP` & `Max AP` (0..10) spinboxes, `Emperor Skill` (1/turn) + `Reset Skill`, `Next Turn` (+1 Max AP & refill, preserves `0.44` card scale), `Reset Board`, Unit Inspector + `Reset Actions`, and selectable Effect & Combat Log with `Copy Log`.
