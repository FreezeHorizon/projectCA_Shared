# 06 â€” Ideas, Design Notes & Roadmap

Living document for tracking architecture ideas, Phase 1+ feature designs, future scaling options, and low-priority cleanup backlog items.

---

## 1. Phase 1: Resource-Based "Lego Brick" Effect System (Active Priority)

- **Core Principle:** Keep `BaseCard` unified as a single `Node2D` runtime shell; compose cards out of standalone `Resource` (`.tres`) bricks using `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` at runtime.
- **3 Stat Layers:**
  1. **Template (`CardData` `.tres`):** Printed card stats (never mutated directly).
  2. **Instance Base (`BaseCard.base_attack`, `base_health`):** Match-level base stats for a card instance.
  3. **Current (`BaseCard.current_attack`, `current_health`):** Temporary buffs/damage while face-up; resets to `base_*` when flipped face-down.
- **Lego Brick Hierarchy (`Shared/Effects/Resources/`):**
  - `CardData` (base stats, faction, type, `Array[CardEffect]`, optional `ArtifactData`)
  - `ArtifactData` (bonus ATK, HP shield layer that absorbs damage first, turn duration, allowed target filter, `Array[CardEffect]`; flipping a unit face-down removes/resets its `equipped_artifact`)
  - `CardEffect` (`EffectTrigger`, `requires_face_up`, `duration_mode` / `duration_turns`, `Array[EffectCondition]`, `TargetSelector`, `Array[EffectAction]`)
  - `@abstract TargetSelector` (`get_targets(ctx) -> Array`) â€” queries `game_board.board_slots` / slot adjacency dynamically (never hardcodes `0..3`)
  - `@abstract EffectCondition` (`is_met(ctx, target) -> bool`)
  - `@abstract ValueProvider` (`get_value(ctx, target) -> int` â€” fixed, `MISSING_HP`, `COUNT_INJURED`, `STAT_VALUE`, `CONDITIONAL`)
  - `@abstract EffectAction` (`execute(ctx, targets) -> void`)
- **Naming & Conventions:**
  - **Snare Trigger:** `ON_SLOT_OCCUPIED` (fires when a unit moves onto *or* is placed/summoned onto the Snare's slot).
  - **Durations (`EffectDuration`):** Named presets (`PERMANENT = -1`, `UNTIL_END_OF_TURN = 0`, `UNTIL_NEXT_TURN = 1`, `CUSTOM_TURNS = 2` with `custom_turns: int = 3`). Default duration for **Ploys and Artifacts** is **3 turns**.
  - **Whiff-Safe Battlecry Targeting:** If a `PLAYER_SELECTED` Battlecry has 0 valid candidates on the board, skip targeting and play the unit normally.
- **Server Systems (`Shared/Effects/Systems/`):**
  - `EffectContext` (`RefCounted`)
  - `EffectManager` with a **FIFO `EffectQueue`** (deterministic resolution order + recursion depth guard)
  - `DamageSystem` unified middleware pipeline (`Immunity / Dodge / SacredShield` -> `Redirection` -> `Artifact Absorption` -> `HP Clamp / Apply` -> `Post-Damage Triggers`)
  - `StatusSystem` (buffs + LP's 4-status queue)
- **Phased Rollout:**
  - **Step 1:** Pure logic + headless GDScript unit tests (`Tests/`) covering core effect archetypes (Battlecry, Deathrattle, Status, Artifact shield, Damage pipeline, Spell).
  - **Step 2:** Live Card Editor & Sandbox (`CardSandbox/CardSandbox.tscn`), including progressive atlas coordinate mapping for cards.
  - **Step 3:** Wire into `BattleManager`, `NetworkInterface`, and `ClientEventHandler` (and eventually clean up/replace temporary `GameConstants.gd` / `CardDatabase.gd` stubs).

---

## 2. Live Card Editor & Sandbox Tester

- **Goal:** Build, preview, and test custom Veda & LP cards immediately without launching 1 Server + 2 Client instances every time.
- **Features:**
  - Pick or assemble `CardData` (Trigger + Condition + TargetSelector + ValueProvider + Action).
  - Live Card visual preview using Godot 4.8 `Label` / `RichTextLabel` auto-shrink for long names/effect descriptions, and `FuzzySearch` for browsing cards.
  - Local 4x4 sandbox board with dummy ally/enemy units & Emperors to test Battlecry, Flip/Ambush, Deathrattle, Artifacts, Spells, and End-Turn triggers.
  - Optional Godot 4.8 `EditorDock` (`add_dock()`) integration later.

---

## 3. Faction Mechanics Notes

- **Lost Paradise (Status Queue Rework):**
  - Player configures an ordered queue of 4 negative statuses in the Deck Editor (`Blindness`, `Grounded`, `Paralyzed`, `Sleeping`).
  - Both players see the *current* active status icon/badge, and must remember the remaining order. Applying a status advances the queue index.
  - Dedicated Emperor Skill UI button beside `PlayerHand` displaying the chosen Emperor texture.
- **Veda's Deities:**
  - Self-damage & injured-unit scaling (`MISSING_HP`, `COUNT_INJURED`), `SacredShield`, `Taunt`, damage redirection (`Preta`, `Bali`), `Artifact` HP shield layers, and Emperor transformation (`Asura` -> `King Ashura`).

---

## 4. VPS & Multi-Match Scaling (Future)

- **Current state:** 1 headless Godot process (`Server.tscn`) = 1 match on port `7777` (`ConnectionManager` + `BattleManager` are single-match).
- **Recommended VPS path (Solo Dev):** Keep 1 Godot server process = 1 match, and put a lightweight lobby/matchmaker service on the VPS that spawns headless Godot server processes on dynamic ports (`7777`, `7778`, ...) and passes `ip:port` to matched clients. Zero rewrite of `ConnectionManager` or `BattleManager`.
- **Alternative (High Concurrency):** Refactor `ConnectionManager`, `NetworkInterface`, and `BattleManager` into instanced `MatchRoom` subtrees with per-room `SceneMultiplayer`.

---

## 5. Known Technical Debt / Cleanup Backlog (Low Risk, Do Later)

- Remove/archive legacy unused scripts: `Server/Script_GameBoard/{Deck,EnemyDeck}.gd`, `Server/ServerDeck.gd`, `ClientMain.gd`, `Tools/CardResourceMaker.gd`, `Tools/CardResource.tres`, `units/*.tres` (once `CardData` `.tres` pipeline replaces `CardDatabase.gd`).
- Fix `CardDatabase.gd` unused `atlas_path` typos (`ArsGoetiaUnitAtlas.tres`, `Neutral2UnitAtlas.tres`, `PharoahUnitAtlas.tres`, `SkinListAtlasMenu.tres`, `SpellAtlas1.tres`).
- Fix `BaseCard._die()` `emit_signal("died")` argument count (or remove unused arg from `signal died`), `CardManager._ready()` missing `left_mouse_button_clicked()` handler, `CardSelectionManager` calling `precompute_unit_options()` instead of `_calculate_options_for_unit()`, `HostLobby.gd` connecting nonexistent `ConnectionManager.start_game_now`, `ConnectionManager.disconnect_from_game()` full state reset, and `ConnectionManager._on_mp_api_connection_failed()` `get_tree().multiplayer_peer` line.
- Replay `ClientEventHandler.pending_draws` if a draw arrives before `initial_hand_received`.
- Align `.gitmodules` casing (`ProjectCA_Shared` vs `projectCA_Shared`) if cloning on case-sensitive Linux CI.

---

## 6. AI Opponent, MCTS / Trained Models & GDExtension Decision (Future)

- **GDExtension Decision (For Now):** **Stay in pure GDScript** for `CardScriptCompiler` and the gameplay rules engine.
  - Benchmarked `CardScriptCompiler.compile()` at `~0.845 ms` per card (`84.47 ms` for 100 compiles) â€” instant for the local Live Card Editor and `< 1s` at startup even for 1,000 cards (with caching/pre-compiled `.tres` making startup `~0 ms`).
  - Only revisit a **C++ / Rust GDExtension** if we later need a high-throughput headless match simulator (1,000+ simulated games/sec) for heavy ISMCTS or RL self-play training.
- **Tiered PvE Bot Roadmap:**
  1. **Tier 1 â€” Heuristic / Score-Based Bot (GDScript):** Scores legal plays/moves/attacks/flips (lethal check, Emperor HP, board presence, range) in `< 5 ms`. Adapts automatically to new cards with zero retraining.
  2. **Tier 2 â€” Depth-Limited ISMCTS / Beam Search (GDScript):** Looks 2â€“3 turns ahead with a board evaluation function, using **Information Set MCTS** (sampling opponent hidden hand & face-down Set cards from `Opponent Faction + Neutral` + AP clues) over a lightweight headless state snapshot (no `Node2D` cloning).
  3. **Tier 3 â€” Trained Policy/Value Model or LLM Playtester (Post-Beta):**
     - Small local neural net (ONNX / AlphaZero-lite) once card pools stabilize, for a fast, offline "Hard / Master AI" difficulty.
     - Optional dev-only LLM playtester reading our Card Script Language + board JSON to stress-test balance and find broken combos.

---

## 7. Range Keyword Naming Ideas (Move Range > 1 & Attack Range > 1)

- **Move Range > 1 (e.g., 2-tile movers & Shuten-doji's 3-tile move):** Parametric **`Haste X`** (`Haste 2`, `Haste 3`) â€” or **`Stride X`** / **`Swift X`** if `Haste` is ever reserved for "attack on entry".
- **Attack Range > 1 (e.g., 2-tile & 3-tile ranged units):** Parametric **`Reach X`**, **`Range X`**, **`Ranged X`**, or **`Longshot X`** (`Reach 2`, `Reach 3`).
