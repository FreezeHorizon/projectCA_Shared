# 06 — Ideas, Design Notes & Roadmap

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
  - `@abstract TargetSelector` (`get_targets(ctx) -> Array`) — queries `game_board.board_slots` / slot adjacency dynamically (never hardcodes `0..3`)
  - `@abstract EffectCondition` (`is_met(ctx, target) -> bool`)
  - `@abstract ValueProvider` (`get_value(ctx, target) -> int` — fixed, `MISSING_HP`, `COUNT_INJURED`, `STAT_VALUE`, `CONDITIONAL`)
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
  - Player configures an ordered queue of 4 negative statuses in the Deck Editor (`Blindness`, `Grounded`, `Paralyzed`, `Slumber`).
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
- *Completed:* Deck Editor (`UI/DeckEditor.tscn`, `Shared/Deck/DeckData.gd`, `Shared/Deck/DeckValidator.gd`, `Scripts/DeckStorage.gd`), Master Room Browser (`ServerMain.gd` multi-port worker pool), and legacy `LANMenu`/`HostLobby` cleanup.

---

## 6. AI Opponent, MCTS / Trained Models & GDExtension Decision (Future)

- **GDExtension Decision (For Now):** **Stay in pure GDScript** for `CardScriptCompiler` and the gameplay rules engine.
  - Benchmarked `CardScriptCompiler.compile()` at `~0.845 ms` per card (`84.47 ms` for 100 compiles) — instant for the local Live Card Editor and `< 1s` at startup even for 1,000 cards (with caching/pre-compiled `.tres` making startup `~0 ms`).
  - Only revisit a **C++ / Rust GDExtension** if we later need a high-throughput headless match simulator (1,000+ simulated games/sec) for heavy ISMCTS or RL self-play training.
- **Tiered PvE Bot Roadmap:**
  1. **Tier 1 — Heuristic / Tactical Bot (GDScript) *(Implemented)*:**
     - **`Shared/Bot/BotPresetDecks.gd`:** 7 curated, `DeckValidator`-legal 30-card decks: `LP — Curse Control`, `LP — Demon Tempo`, `LP — Meta Control`, `Veda — Injured Fury`, `Veda — Iron Fortress`, `Veda — AGRO!Veda (Meta)`, and `Veda — Stall4Robe OTK (Meta)` (with curated LP Curse queues and complete card art).
     - **`Shared/Bot/BotAI.gd`:** Tactical AI (`Normal` & `Tactical` difficulties) handling Mulligan curve selection, Emperor-first placement, **combined board + movement + hand burn/buff lethal planning** (`compute_combined_lethal_plan()` ordering Emperor buffs `Heart Devourer`/`Sinhika` -> Sacred Shield pop -> move-attackers -> direct attackers -> hand burn `Forbidden Fruit`/`Dimme`/`Erge`, without blocking reserved lethal landing tiles), **aggro face-pressure & armed/Jade Sphere Veda Emperor weapon AI**, `Stall4Robe` OTK combo (`Prickly Robe` + `Daitya` + `Alaksmi`/`Kubera`), Neutral meta staples (`Erge`, `Vodnik`, `Heros`, `Befana`, `Sappo Feruso`, `Lamastu`, `Nintu`, `Ereshkigal`, `Kuvalayapida`, `Etemmu`), Sacred Shield shield-pop ordering, `Shiva`/`Kala`/`Pani`/`Indrajit`/`Preta` combat awareness, `Satan`/`Dumuzid`/`Ashmodai`/`Sion` self-curse & anti-curse IQ, flips, swaps, and Extra Draw.
     - **`Shared/Bot/LocalMatchHost.gd` & `LocalMatchEntities.gd`:** Self-contained 100% offline authoritative match engine running the exact `Shared/` rule systems inside the Client (communicating through `NetworkInterface` signals so ENet multiplayer stays completely untouched).
     - **Parallel Headless Simulator & Tuner (`Shared/Tests/tune_bot_decks.gd`):** Uses `GameConstants.silent_simulation = true` (static flag via `GameConstantsRef` preload to silence hot-path prints) + CLI worker sharding (`--mode=roundrobin|tune --pairs=P --worker=i --workers=N --out=path.json`).
     - **Latest 336-Match 7-Deck Parallel Round-Robin (`134.00s`, `2.51 matches/s`, 6 workers, 96 games/deck):**
       1. `lp_meta_control`: **84.4%** (`81-11-4`, `28.6` avg turns)
       2. `veda_stall4robe_otk`: **77.1%** (`74-17-5`, `30.1` avg turns)
       3. `veda_aggro_meta`: **41.7%** (`40-56-0`, `24.1` avg turns — best non-OTK deck vs `lp_meta_control` at `5-11` and `veda_stall4robe_otk` at `3-13`)
       4. `lp_curse_control`: **39.6%** (`38-58-0`, `28.7` avg turns — **+17.7%** jump after `+2x Erge, +2x Vodnik`)
       5. `veda_iron_fortress`: **39.6%** (`38-57-1`, `31.3` avg turns — counters aggro `11-5`)
       6. `veda_injured_fury`: **38.5%** (`37-59-0`, `23.8` avg turns)
       7. `lp_demon_tempo`: **24.0%** (`23-73-0`, `24.1` avg turns)
     - **OTK Engine Fix:** Updated `Prickly_Robe.tres` trigger from `on_attacked` (`23`) to `on_damaged` (`4`) so ping damage triggers it, raised `EffectManager.MAX_QUEUE_DEPTH` to `128`, added `flush_pending_triggers()` / `has_lethal_emperor()` / `_emperor_fell` so `while`-loop synergies (`Daitya` + `Kubera` + `Alaksmi` + `Prickly Robe`) interleave heals/pings properly and stop immediately at 0 Emperor HP.
     - **`Scenes/UI/BotMatchSetupOverlay.{tscn,gd}` + `UI/MainMenu.{tscn,gd}`:** "Play vs Bot" button & setup modal for choosing Player Deck, Bot Deck Preset (or Random), and Bot Difficulty, with Rematch support in `MatchMenuOverlay.gd`.
  2. **Tier 2 — Depth-Limited ISMCTS / Beam Search (GDScript — Future):** Looks 2–3 turns ahead with a board evaluation function, using **Information Set MCTS** (sampling opponent hidden hand & face-down Set cards from `Opponent Faction + Neutral` + AP clues) over a lightweight headless state snapshot (no `Node2D` cloning).
  3. **Tier 3 — Trained Policy/Value Model or LLM Playtester (Post-Beta):**
     - Small local neural net (ONNX / AlphaZero-lite) once card pools stabilize, for a fast, offline "Hard / Master AI" difficulty.
     - Optional dev-only LLM playtester reading our Card Script Language + board JSON to stress-test balance and find broken combos.

---

## 7. Range Keyword Naming Ideas (Move Range > 1 & Attack Range > 1)

- **Move Range > 1 (e.g., 2-tile movers & Shuten-doji's 3-tile move):** Parametric **`Haste X`** (`Haste 2`, `Haste 3`) — or **`Stride X`** / **`Swift X`** if `Haste` is ever reserved for "attack on entry".
- **Attack Range > 1 (e.g., 2-tile & 3-tile ranged units):** Parametric **`Reach X`**, **`Range X`**, **`Ranged X`**, or **`Longshot X`** (`Reach 2`, `Reach 3`).

---

## 8. Wiki Mechanics Implementation Timeline (Full 9-Tab Gap Audit)

Audited all 9 tabs of the original game wiki (`BasicRule`, `LP`, `AG`, `VD`, `OM`, `SZ`, `CC`, `PC`, `NF`). All 8 faction reference descriptions (including all 52 **Pharaoh's Curse** cards) are saved under `Shared/CardDescriptions/WikiReference/`.

### Milestone A — Core Rules & Ploy/Flip Completeness (`BasicRule` + `AG` + `NF`) *(Done)*
- [x] **`Ambush` vs. `Face-up Entry` vs. `Battlecry` split:** Added `ON_FACE_UP_ENTRY`, `ON_ACTIVE_FLIP` (Ambush / Switch — active flip only), and `ON_PASSIVE_FLIP` (Trap — passive flip) alongside `ON_ENTER` and `ON_FLIP_UP`.
- [x] **`Trap` (`ON_PASSIVE_FLIP`) & `Switch` (`ON_ACTIVE_FLIP`) Ploy lifecycle:** Auto-removes Switch/Trap Ploys after flipping; added **3-turn auto-expiry** for timed `PLOY_UNIT` cards via `register_timed_ploy()` / `tick_timed_ploys()`.
- [x] **Face-down `Deathrattle`:** `ON_DEATH` now fires even while `is_face_down` (per `BasicRule`).
- [x] **Set/Face-down counterplay:** Added `SEALED` status (`can_unit_flip()`), `set_face_down()`, `flip_up(target, silent=true/false)`, and one-player-only `peek()` (`revealed_to_players`).
- [x] **Multi-attack (`attacks_per_turn = 2`):** Wired real runtime `attacks_remaining` counter on `BaseCard` + `CANNOT_MOVE` status (cancelled by Silence).

### Milestone B — Hand, Deck, Banish & AP Runtime (All Factions) *(Done — `ZoneManager`)*
- [x] Added **`ZoneManager`** (`Shared/Effects/Systems/ZoneManager.gd`) wired to `EffectManager.zone_manager` for real zone mutations: `draw` (with type/ID tutoring), `add_to_hand`, `add_to_deck`, `summon_from_deck`, `reduce_next_spell_cost`, `gain_ap`, and `discard`.
- [x] Added **bounce-to-hand** (`return_to_hand` + `ON_RETURN_TO_HAND`), **`ON_DRAWN`** auto-trigger, and **Banish ("Remove from game") zone** (`banish` + `ON_BANISHED` + `recall_from_banish`, skipping `ON_DEATH`).
- [x] Synced `ZoneManager` AP/removal callbacks & compact `H/D/B` HUD counters in `CardSandbox`.

### Milestone C — Positional, Movement & Snare Engine (`CC`, `PC`, `AG`, `OM`, `NF`)
- **`ON_MOVE` trigger** + per-turn allied move counter (`CC` `Fire Vampire`, `Crystal of the Elder Things`, `NF` `Cain`).
- **Board displacement primitives:** Directional **1-tile Knockback** (with blocked collision damage — `CC` `Mi-go`, `PC` `Khepri`/`Anoup`, `NF` `Chiron`), **targeted teleport / 2-unit position swap / face-down shuffle** (`AG` `Haagenti`, `CC` `Nyarlathotep`), **row/column wrap-around shift** (`CC` `Dagon`/`Hidra`), and **3×3 / ring rotation** (`CC` `Rotating Stairs`/`Raight's Loop`).
- **Targeted & vacated-slot summoning:** `summon_at(slot)` (selected space, vacated death/move slot, fill-all-empty, mirror opposite slot — `OM`, `CC`, `PC`).
- **Spatial zone selectors:** `CORNER`, `INNER_RING`, `OUTER_RING`, `FURTHEST_ON_LINE`, and dynamic **same-name** queries (`CC`).
- **Pharaoh's Curse Snare Engine (`PC`):** Named Snare placement (`Spike`, `Sand`, `Cloned Chaos`, `Crossbow` with H/V orientation), manual detonation (`Trigger Switch`, `Maat`), `destroy_snare`, `teleport_to_snare`, `ON_SNARE_TRIGGERED` global listener, Snare damage/double-trigger modifiers (`Ra`, `Ba`, `Akephalos`, `Nekhbet`), and damage-source attribution (`by_snare`).

### Milestone D — Global Listeners & Faction-Specific Engines (`OM`, `SZ`, `AG`, `CC`, `NF`)
- **Global board/event listeners:** `ON_ANY_UNIT_DEATH`, `ON_UNIT_PLAYED`, `ON_SPELL_CAST` (with element filter), `ON_ACTIVE_FLIP_ANY`, `ON_TELEPORTED`.
- **Shenzhou (`SZ`) Elemental Spell System:** `Fire` / `Water` / `Wind` / `Thunder` spell tags, Thunder **Primary Target** (spell taunt), spell doubling/target-expansion auras (`Luan`, `Guan Guan`), hand-spell transformation/forging (`Dijiang`), modal choices (`+2 ATK OR +2 HP`), and random damage ranges (`2–6`).
- **Advanced combat & identity interactions:** Control steal / team swap (`CC` `Assimilate`, `NF` `Sappo Feruso`), attack-target transfer (`AG` `Paimon`, `OM` `Enenra`), cleave/splash (`NF` `Otso`, `Kukulkan`), Deathrattle copying/stripping (`OM` `Kurozuka`, `NF` `Chonchon`), match-wide token buffs (`OM` `Hinoenma`), and Artifact stat buff / duration extension (`NF` `Buau`, `Randa`).

---

## 9. Strategic Depth Gap Analysis (Low Barrier to Entry, High Skill Ceiling)

Compared to high-depth TCGs like **Legends of Runeterra (LoR)** and **Riot's Riftbound**, ProjectCA already has a great low-barrier foundation (clean 4×4 grid, simple AP curve, intuitive Set/Flip), but has **4 structural depth gaps** worth considering once core factions are working:

1. **Gap 1 — Little Opponent-Turn Interaction / Bluffing Tension:**
   - *Why LoR / Riftbound feel deep:* Holding open mana for reactions forces constant bluffing and pass-priority mind games.
   - *Low-barrier fit for ProjectCA:* Avoid a heavy multi-chain stack (which slows matches). Instead:
     - **Reserve AP (AP Banking, cap 2):** Up to 2 unspent AP carries over into your next turn (spendable on Flips, Spells, or Emperor Skills). Makes leaving AP unspent a real tactical choice.
     - **Single-Step Reaction Flip (Optional):** Allow 1 immediate counter-flip (for `Trap`/`Ambush` or `Quick` Spells) when the opponent declares an attack on your Emperor or key unit. Easy to learn, huge Set-card bluffing depth.
2. **Gap 2 — Tiles Have No Intrinsic Objective Value:**
   - *Why Riftbound / Marvel Snap feel deep:* Contesting specific board zones creates tug-of-war positioning every turn, not just stat trading near the Emperor.
   - *Low-barrier fit for ProjectCA:* **Center Sanctum (4 center tiles `B2, B3, C2, C3`)** or **1–2 Rotating Leyline Tiles** giving a simple, visible bonus (e.g., `+1 ATK` when attacking from Center, or holding 2+ Center tiles at turn end grants `+1 Reserve AP` / `+1 Shield`). Instantly elevates knockback, swaps, `Grounded`, `Taunt`, and range.
3. **Gap 3 — Grid Geometry & Flanking Under-Rewarded:**
   - *Low-barrier fit for ProjectCA:* **Flank / Surround Bonus** — attacking a unit that already has another allied unit orthogonally adjacent to it deals `+1` bonus damage (or ignores retaliation). Zero new text to memorize; rewards smart 4×4 grid choreography every turn.
4. **Gap 4 — Static Emperor Progression:**
   - *Why LoR Champions & Riftbound Legends feel iconic:* Leaders evolve mid-match when you execute your faction's gameplan.
   - *Low-barrier fit for ProjectCA:* **Emperor Ascension (1-time threshold):** A simple visible counter on each Emperor (e.g., LP: apply 4 Curses → Emperor Skill also deals 1 damage; Veda: equip 3 Artifacts → Katar upgrades to `2/1`; Pharaoh: trigger 3 Snares → Spike Snare deals 3). Zero rules overhead for beginners, massive deckbuilding & counterplay depth for veterans.

---

## Live Battle UI/UX Polish Backlog (Next After Spell/Placement Milestone)
1. **[x] Drag-to-Move & Drag-to-Attack on Board:**
   - Dragging an allied board unit (`>= 14px` drag threshold, preserving click-to-select and double-click-to-flip) highlights valid move/swap (blue) and attack (red) slots, glows the hovered target tile (cyan for move/swap, crimson + targeting arrow for attack), and executes move/swap/attack on drop (with smooth client glide tweens).
   - Active-turn units with movement available subtly float/lift (`-6.5px`) with a soft drop shadow (`board_card_shadow.gdshader`); exhausted units and opponent-turn units rest flat (units with `CANNOT_ATTACK` that still have actions remain lit up).
2. **[ ] Card Inspection & Keyword Tooltip Panel (Hover / Hold):**
   - Hovering/holding a card (hand or board) displays a dark translucent panel wrapped cleanly around the card: name, ATK/HP icons (board units), effect text, and `Buff effect:` status icon strip (board units).
   - Auto-appends a secondary keyword glossary box only when the card contains keywords (`Battlecry`, `Deathrattle`, `Taunt`, `Ambush`, etc.); cards without keywords show a single box.
3. **[x] Set Card Flip Prompt & Target Selection Banner:**
   - Editor-editable `Scenes/TargetSelectionBanner.tscn` (`placement_choice_band.gdshader` + `✕` cancel button) shared by targeted Set-card flips (`EffectManager.get_card_flip_targeting_info()` + `request_flip_card(card_name, target_card_names)`) and multi-target spells, with whiff-safe instant double-click flips when no targets exist and an upgraded 3D flip-pop reveal animation in `CombatUtil._play_flip_animation()`.
4. **[ ] Emperor Skill Button + Shared Drag-to-Target Pointer:**
   - Emperor portrait + AP cost button beside the hand; dragging upward shares the same `SpellCastVisuals` curved targeting pointer + `"Drag to select a target"` prompt used by single-target spells.
5. **[x] Draw & Opponent Hand Polish:**
   - Click-or-drag-upward deck draw gesture (`ClientDeck` + `InputManager`), expressive draw arc into `PlayerHand`, and opponent draw glide from `EnemyDeck` → `EnemyHand`.
6. **[x] Deck Editor & Faction Selection:**
   - Built dedicated local-persistence Deck Editor (`UI/DeckEditor.tscn`, `user://decks/*.json`) with Faction/Emperor selection, 8-faction Small Atlas deck list (`Assets/CardSmallAtlas/`), drag-and-drop Lost Paradise Curse Queue order, bidirectional drag-and-drop, rich tooltips, clickable related-card links, and swipeable live `FullCardView` modal.

---

## 10. Cosmetics, Skins & Lore Showcase (Future)

- **Emperor & Card Skin Selector:**
  - Dedicated **Skins** screen / tab (inspired by Chaos Academy's Emperor Skin selector with faction icon strip across the top, full-body live skin preview on the left, and selectable skin cards like *Snowy Salutation* on the right with `In Use` / `Use` / `Return` buttons).
  - Supports alternate Emperor portraits (`MainMenu`, `ClientLobby`, `DeckEditor`, and in-match Emperor Skill button / board card) and alternate card full-art/mini-art skins saved per player profile (`user://player_profile.cfg` + deck metadata), synced purely as visual skin IDs over the network (zero gameplay impact).
- **Full-Card Lore Speech Bubble:**
  - Wire the extracted English character lore (`scratch/*_en.json`) into `CardData` (or a dedicated `CardLoreCatalog`) so tapping the Lore Book button (`LoreButton`) on `FullCardView` pops up the authentic translucent purple speech bubble anchored above the Lore icon.
