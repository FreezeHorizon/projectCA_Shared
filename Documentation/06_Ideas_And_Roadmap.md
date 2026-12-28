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
     - **Latest 336-Match 7-Deck Parallel Round-Robin (`134.00s`, `2.51 matches/s`, 6 workers, 96 games/deck):** *(plies = half-turns; 2 plies = 1 round per player)*
       1. `lp_meta_control`: **84.4%** (`81-11-4`, `28.6` plies / `14.3` rounds)
       2. `veda_stall4robe_otk`: **77.1%** (`74-17-5`, `30.1` plies / `15.0` rounds)
       3. `veda_aggro_meta`: **41.7%** (`40-56-0`, `24.1` plies / `12.1` rounds — before Aggro AI fixes & evolution)
       4. `lp_curse_control`: **39.6%** (`38-58-0`, `28.7` plies / `14.4` rounds — **+17.7%** jump after `+2x Erge, +2x Vodnik`)
       5. `veda_iron_fortress`: **39.6%** (`38-57-1`, `31.3` plies / `15.7` rounds — counters old aggro `11-5`)
       6. `veda_injured_fury`: **38.5%** (`37-59-0`, `23.8` plies / `11.9` rounds)
       7. `lp_demon_tempo`: **24.0%** (`23-73-0`, `24.1` plies / `12.0` rounds)
     - **Aggro BotAI Fixes & 10-Generation Evolutionary Tuning (`Shared/Tests/tune_bot_decks.gd --mode=eval_decks`, 2,368 total matches across 6 workers, `12m 56s`):**
       - *Aggro AI upgrades:* Added `get_effective_attack_damage()` (recognizes `Vajra`'s +2 `on_attack` at 0 base ATK), mid-row forward Emperor deployment for aggro, aggro mulligan curve, pre-attack sequencing (`Heart Devourer`, `Sinhika`, `Camazotz`, `Kaumodaki`/`Mystical Bell`/`Vajra`/`Jade Sphere`, `Insane Contract` on ready attackers only), fixed `Prickly Robe` overwriting aggro weapons, `Kaumodaki` cleave + `Prickly Robe` retaliation scoring, and aggressive face-stepping past blockers.
       - *High-sample verification (256 matches, 64 games/deck vs `lp_meta_control`, `veda_stall4robe_otk`, `lp_curse_control`, `veda_iron_fortress`):*
         - `veda_aggro_meta` (baseline w/ new AI): **51.6%** (`33-31-0`), `10.88` rounds (`21.8` plies), `8.52` win rounds.
         - `veda_aggro_meta` (**Gen-10 champion — now promoted to `BotPresetDecks.gd`**): **59.4%** (`38-26-0`), **`9.46` rounds (`18.9` plies)**, **`8.59` win rounds** — **11-5** vs `lp_meta_control`, **13-3** vs `lp_curse_control`, **12-4** vs `veda_iron_fortress`, **2-14** vs `veda_stall4robe_otk`.
         - `lp_demon_tempo` (baseline w/ new AI): **40.6%** (`26-38-0`), `10.83` rounds (`21.7` plies), `10.54` win rounds (kept as preset over Gen-10 LP `37.5%`, `10.73` rounds, `7.88` win rounds).
       - *Top Control/Stall Cards vs Aggro (per-card opponent WR when played, `n >= 25` — **proposals awaiting approval; no `.tres` nerfed yet**):*
         - **Veda Stall4Robe OTK core:** `Bali` (3 AP, `87.5%`, `n=184`), `Kuvalayapida` (5 AP, `86.5%`, `n=340`), `Prickly Robe` (3 AP, `84.1%`, `n=422`), `Daitya` (4 AP, `82.3%`, `n=334`), `Piety Test` (2 AP, `81.8%`, `n=297`), `Calamity` (2 AP, `80.2%`, `n=212`), `Alaksmi` (3 AP, `79.1%`, `n=407`).
         - **Neutral Control / Heal Package:** `Ereshkigal` (8 AP, `80.8%`, `n=364` — late-game survivorship bias too), `Puadotaci` (8 AP, `73.4%`, `n=523`), `Lamastu` (3 AP, `72.1%`, `n=649`), `Nintu` (4 AP, `71.9%`, `n=711`).
         - **Stall Walls (longest games):** `Preta` (7 AP, `75.7%`, `15.25` rounds), `Indrajit` (7 AP, `74.4%`, `14.59` rounds), `Vala` (6 AP, `71.4%`, `15.12` rounds).
     - **C# (.NET 8 Release) 10-Gen 4-Lineage Co-Evolution (Full 182-Card Pool, 8 workers, `9m 28s`, `3.43 m/s` verify):**
       - *Updates prior to run:* Reverted **`Raka`** ping damage from `2 + injured` → `1 + injured` (keeping `3/3`); added **`Vodnik` + `Befana` combo** (`known_set_card_costs` memory) to `TACTICAL` AI; split **Strong (`TACTICAL`, default)** vs **Mediocre (`NORMAL`)** Bot difficulty; added silent headless simulation fast paths (`StatusSystem.get_active_status_ids()`, O(1) `slot_lookup`, cached card templates, skipped snapshot dicts in `broadcast_board_units_sync()`).
       - *Coverage:* **190 unique IDs seen** (all **182/182** legal playable cards: 83 Neutral, 50 LP, 49 Veda + Emperors/tokens).
       - *288-Match Cross-Verification End Reasons:* **282/288 (97.9%) Emperor KO**, only **1 `deck_out` (0.35%)** and **5 `turn_cap` (1.7%)** — 100% of deckouts and 3/5 caps occurred in the `veda_control vs stall4robe` mirror (`20.0` avg rounds).
       - *Standout evolved deck:* **`GEN10_veda_control`** (**87.5% WR, `42-3-3`**, `12.6` avg rounds, `14 Veda / 16 Neutral`, discovering `Pulgasari`, `Yongkuei`, `Ljubi`). Promoted to `BotPresetDecks.gd` as `PRESET_VEDA_CONTROL_EVO` alongside `PRESET_LP_HYPER_AGGRO` (**9 total presets**).
       - *Hidden Strong Cards (not in original presets, `n >= 10`):* `Pulgasari` (3 AP, `74.4%`, `n=39`), `Sri` (7 AP, `71.4%`, `n=28`), `Randa` (3 AP, `69.2%`, `n=13`), `Yongkuei` (3 AP, `68.6%`, `n=35`), `Purge` (5 AP, `68.0%`, `n=25`), `Ljubi` (5 AP, `66.7%`, `n=15`), `Belphegor` (4 AP, `59.4%`, `n=32`), `Mastema` (2 AP, `56.2%`, `n=16`), `Dokkaebi` (3 AP, `55.5%`, `n=110`).
       - *Bot Deck Archetype Note:* `BotAI` plays every deck using its assigned `archetype` tag (`aggro_meta`/`tempo`/`aggro_synergy` vs `control`/`meta_control`/`fortress`/`otk_combo`) — e.g., aggro pushes mid-row Emperor & face stepping, OTK protects `Prickly Robe` for `Daitya`+`Alaksmi`+`Kubera`, and Tactical LP remembers `Vodnik`-set card costs for `Befana` removal.
     - **130-Generation Full-Pool Co-Evolution (`Gen 11→30`, `Gen 31→100`, `Gen 101→130` — ~19,200+ total simulated matches across 5 lineages):**
       - *Added `Tawiskala` (`Shared/CardResources/Tawiskala.tres`, 3 AP 3/2 Neutral SR, Battlecry: add copy of chosen face-up hero to deck — now **183/183** legal playable cards with `n >= 50` games each).*
       - *Updated `Mediocre (Normal)` difficulty in `BotAI.gd` to retain `compute_combined_lethal_plan()` & pre-attack buff priority while selecting a weighted mix of the top-3 positive moves (`55%/30%/15%`) on non-lethal turns; upgraded `Pipedream Reverb` & `Tawiskala` AI logic (17/17 unit tests pass).*
       - *`Tawiskala` A/B Benchmark (Gen 130, `pairs=2`, 48-match fresh-seed verify):* `Tawiskala` overall **`52.9%` WR (`n=641`)**; **`V_CTRL_VEDA_TAW2`** (2× Tawiskala) hit **75.0% (`36-6-6`)** vs `V_CTRL_VEDA_TAW1` (`54.2%`); **`V_CTRL_LP_TAW1`** (1× Tawiskala) hit **56.2% (`27-9-12`, 0 deck-outs)** vs `V_CTRL_LP_TAW2` (`52.1%`) vs `V_CTRL_LP_NISROCH` (`33.3%`, `Nisroch` `45.9%` `n=845`).
       - *100–130 Gen Meta & Opening Insights:* 10 of Top 15 high-sample cards are Veda (`Indrajit` 65.5%, `Kuvalayapida` 65.0%, `Carvaka` 64.2%, `Trijata` 63.8%, `Moksha` 62.4%, `Kubera` 61.8%, `Prickly Robe` 61.1%, `Aghora` 60.8%) while 6 of Bottom 10 are LP spells (`Curse` 17.9%, `Purge` 17.9%, `Evil Murmur` 19.3%, `Sacrificial Heal` 19.7%, `Hallucination` 21.3%, `Soul Freeze` 21.5%); `Shadow Contract` jumped to `54.2%` (`n=321`) when seeded into LP Control; **Round 1–5 opening telemetry** revealed burning `Belief Crystal` on R1 into `Aesma`/`Camazotz` (`26%` WR) is a major AI tempo trap (`Belief Crystal` R1 = `32%`, `n=3,542`), whereas best R1–R5 openers are `Ganesa` (R1, 61.3%), `Piety Test` (R2, 65.4%), `Tunda` (R2, 60.9%), `Pulgasari` (R3, 65.1%), `Alaksmi` (R3 58.9% / R4 68.2%), `Daitya` (R5, 63.7%), and `Kuvalayapida` (R5, 58.6%).
     - **Gen 131→200 Full-Speed Run (`17,280` matches in `42m 30s`, `6.78 m/s` avg / `7.14+ m/s` peak):**
       - *Engine Speedups (~2.5× wall-clock):* Cached `CardCatalog` pools/templates/starter presets (`exec` 4× faster), added O(1) per-decision board cache & shared slot cache in `BotAI.gd`, and added `--mode=eval_worker_daemon` persistent 8-worker Godot pool (`0` cold startups across all 70 gens).
       - *Added `Jarri` (`4 AP 4/4` Neutral SSR — on any unit death, 1 dmg to all other heroes) & `Elel` (`9 AP 7/7` Neutral SSR — end of turn, 4 dmg to random outer-ring enemy & +4 HP to random inner-ring ally, powered by dynamic `OUTER_RING`/`INNER_RING` queries in `ScriptedEffectAction.gd`) — **185 legal cards**, 18/18 unit tests pass.*
       - *LP Curse Queue Co-Evolution & `Tawiskala`/`Nisroch`/`Jarri`/`Elel` Results:* `Elel` posted **`61.4%` WR (`n=892`)**, `Purge` **`62.3%` (`n=199`)**, `Pipedream Reverb` **`47.7%` (`n=287`)**, `Jarri` **`46.2%` (`n=630`)**. Best LP Curse Queues put `Blind`/`Grounded`/`Slumber` first and `Paralyzed` last (`[1-2-4-3]` 47.2%, `[2-4-3-1]` 46.6%, `[4-2-1-3]` 46.5%, `[4-3-2-1]` 45.2%), while `Paralyzed`-first queues (`[3-2-4-1]` 28.8%) scored lowest. All 5 curated `Tawiskala`/`Nisroch`/`Jarri`/`Elel` Control decks hit strong positive WR: **`V_CTRL_VEDA_JARRI_ELEL` `81.2%` (`39-8-1`)**, **`V_CTRL_LP_TAW1` `72.9%` (`35-11-2`, `8-2-2` vs Stall4Robe)**, **`V_CTRL_VEDA_TAW2` `72.9%` (`35-9-4`)**, **`V_CTRL_LP_NISROCH` `68.8%` (`33-12-3`)**, **`V_CTRL_LP_JARRI_ELEL` `62.5%` (`30-12-6`)**.
     - **Gen 201→230 8-Lineage Run & `BotAI` Set-Card Upgrades (`12,192` matches in `33m 04s`, `6.15 m/s` — **50,432** C# matches / **52,800** total):**
       - *`BotAI.gd` fixes (20/20 unit tests pass):* Fixed Turn-1 `Belief Crystal` auto-burn (`collect_spell_candidates()` now skips `Belief Crystal` so `evaluate_belief_crystal()` is sole gatekeeper); added `Aesma` Charge anti-set `COMBAT_REVEAL` bonus; added `Sappo Feruso`, `Dice`, and `Leviathan` LP-mirror awareness; added `Mutating Poison` Frog priority vs `Sacred Shield` & Deathrattles/engines; added strategic Set-card blockers for Control/Fatigue decks (`deck <= 10` / `<= 8` retention).
       - *Expanded to 8 playstyles (`veda_aggro`, `veda_midrange`, `veda_control`, `lp_aggro`, `lp_midrange`, `lp_control`, `lp_frog_anti_set`, `lp_value_fatigue`) with paired `2×` swaps & Hall-of-Fame tracking.* User's LP Frog / Anti-Set Control (`+1 Vicious Wish` replacing `Paracelsus`) hit **54.2% (`26-17-5`, `12-0` vs Fatigue, `7-3-2` vs Veda Midrange)**; **`V_HOF_veda_control`** hit **79.2% (`38-8-2`)**; **`V_HOF_lp_control`** hit **58.3% (`28-17-3`, `Q=[4,2,1,3]`)**; best combined LP Curse Queue across Gens 131–230 is **`[4-2-1-3]` (`45.3%`, `n=1,392`)** vs default `[1-2-3-4]` (`35.0%`).
       - *Matchup deck-out insight:* Overall 2,544 verify games: `92.77%` Emperor KO, `2.67%` deck-out, `4.56%` turn-cap (25r); `LP_Fatigue vs LP_Frog_AntiSet` reached **`38.3%` deck-outs (`23/60`, `18.84r` avg)**, while Aggro matchups stay `10.1–10.9r` with `< 1%` deck-outs. Full outlier & opening study: `meta_study_gen230.md`.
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

---

## 11. Pre-Playtest Release Export & BotAI Polish (2026-12-25)

- **New Card Full Art (`772×1024 RGBA`):** Added `Assets/CardFullArt/Tawiskala.png`, `Jarri.png`, and `Elel.png`, wired into `full_art_path` in `Shared/CardResources/{Tawiskala,Jarri,Elel}.tres`.
- **Pre-Playtest Bugfixes:**
  - `Shared/Bot/LocalMatchHost.gd` & `Server/BattleManager.gd`: added `card_manager.add_child(...)` in `on_effect_live_add_to_deck()` (fixes `Tawiskala`-copied cards missing from scene tree when later drawn/played) and guarded `add_child()` in `on_effect_live_summon_from_deck()`.
  - `ClientEventHandler.gd`: added self-swap guard (`if card_node.card_is_in_slot == slot_node: return`) in `_on_unit_moved()` and drained any buffered `pending_draws` at the end of `_on_initial_state_received()`.
- **BotAI Upgrades:** Added `Blood Offering` baiting (holds vs 1 non-lethal enemy hero, sets blockers face-down, protects uncursed high-value targets from own Patricia curse when sweeping, rewards 2+/3+ wipes) and strict value-gated `Belief Crystal` discipline (`test_bot_ai.gd`: 22/22 passing). Early Gen-231 telemetry (3,840 matches): `Blood Offering` averaged `3.65` enemy kills/cast and `Belief Crystal` R1 rate dropped from `32.2%` to `21.2%`.
- **Bundled Starter & Bot Presets:** Upgraded `DeckValidator.create_starter_lp_deck()` and `create_starter_veda_deck()` to cohesive `2×`-pair 30-card starters; added one-time `DeckStorage.ensure_bundled_starter_presets()` (`seeded_starter_presets_v2`); added `lp_frog_anti_set` and `veda_control_jarri_elel` presets to `BotPresetDecks.gd` and switched `lp_meta_control` to the highest-WR LP Curse Queue `[Slumber, Grounded, Blind, Paralyzed]`.
- **Clean Export Preset (`export_presets.cfg`):** Excluded dev/editor/test directories (`CardSandbox/*`, `CardEditor.*`, `MasterVFXStudio.*`, `AttackLungeEditor.*`, `Scenes/Tests/*`, `Shared/Tests/*`, `Shared/Documentation/*`, `Shared/CardDescriptions/*`, `Tools/*.gd/*.tres`, `units/*`, `source_files/*`, `test.tscn`, `*.tmp`, docs) while keeping runtime dependencies (`Tools/Righteous-Regular.ttf`, `addons/texture_fonts/*`, `addons/godot_ai/*` autoload) and `Shared/Bot/*` for offline Play vs Bot.
- **Pre-Playtest Final Check Fixes (2026-12-25):**
  - **Shiva Retaliation & Forced-Attack Animations:** Updated `ForceAttackAction.gd` to execute full simultaneous combat + retaliation when `not attack_self` (so Shiva's `on_before_damaged` blocks `< 5` ATK enemy heroes AND Shiva counterattacks for 5!) and added `EffectManager.force_attack_step_handler` wired in both `Server/BattleManager.gd` and `Shared/Bot/LocalMatchHost.gd` to emit `unit_attack_initiated` for every forced attack step; guarded `CombatUtil._play_combat_sequence()` cleanly for self-attacks (`attacker == defender`).
  - **Irad & Effect Ping Visibility:** Moved `notify_split_damage_step` into `DamageSystem.resolve_damage()` for all non-combat effect damage (and non-combat Sacred Shield blocks) right before post-damage triggers/reflections so `Irad`, `Dasa`, spells, thorns, and reflect pings always play crisp Ping VFX + floating damage in exact causal order; emitted `spell_cast` before `trigger_spell_activation` in both `BattleManager.gd` and `LocalMatchHost.gd`.
  - **Symmetric Enemy Card Inspection, Board Hover, & Turn History Anchoring:** Preserved board card collision for enemy units in `Card.gd`, added `CardSlot` fallback + right-click instant inspect in `InputManager.gd`, added `0.26s` hover-dwell board preview in `ClientEventHandler.gd` (for allied units and face-up enemy units; enemy face-down cards stay hidden), added `CardCatalog` description fallback, and anchored `CardEffectPreview` beside hovered `TurnHistoryPanel` minicards.
  - **Base AP Cost in `CardEffectPreview`:** Added editor-editable `CostInlineRow` (`ApIcon` + `ApValueLabel`) to `Scenes/CardEffectPreview.tscn` displaying every card's true base AP cost (Units, Spells, Artifacts, Ploys, and Turn History previews).
  - **4-Lobby Server Layout & Dedicated BOT Lobbies:** Updated `ServerMain.gd`, `ConnectionManager.gd`, `RoomBrowser.gd`, `ClientLobby.tscn/.gd`, `MatchMenuOverlay.gd`, and `MainMenu.tscn` so the Server Browser exposes 4 lobbies (Rooms 1–2 for PvP, Rooms 3–4 reserved as `BOT Lobby` `[BOT01]`/`[BOT02]`). BOT Lobbies feature a shrouded animated fog shader (`Assets/Shaders/UI/bot_fog.gdshader`) + `?` opponent slot on the right, a Bot Difficulty selector (`Normal` / `Tactical`), randomized selection exclusively from `BotPresetDecks.TOP_WINRATE_RANDOM_PRESET_IDS`, and live `"BOT Match in Play"` status visible to all Room Browser users (auto-freed on leave or disconnect). Restored `LP Starter` non-destructively in `DeckStorage.gd` (`seeded_starter_presets_v3`) without touching or exporting personal local decks, and resolved `BotAI.gd`/`LocalMatchHost.gd` reload warnings.
- **Note on Stale Legacy Tests:** 9 older assertions in `test_effect_system.gd`, `test_lost_paradise_cards.gd`, and `test_veda_cards.gd` still check pre-buff/pre-change specs (`Pani` 5 HP, `Hariti` old stats, `Danava` old Thorns artifact, `Prickly Robe` combat-only trigger, `Pipedream Reverb` 1+N queue advance, and zero custom-script `.tres` cards including `Elel`). Refresh those assertions in a dedicated test-cleanup pass.

---

## 12. Player-vs-Bot Match Telemetry & Server Recording (Implemented 2026-12-25)

- **Status:** Implemented across `Shared/Bot/MatchTelemetryRecorder.gd`, `Shared/Bot/LocalMatchHost.gd`, `Shared/ConnectionManager.gd`, `Scenes/UI/MatchMenuOverlay.gd`, and `ServerMain.gd`.
- **Captured Payload (`schema_version: 1`):**
  - **Header:** `match_id`, `started_at_utc`, `finished_at_utc`, `duration_seconds`, `room_code`, `player_name`, `starting_player_id`, `bot` metadata (`preset_id`, `display_name`, `archetype`, `difficulty`, `difficulty_id`), and full 30-card `player_deck` / `bot_deck` summaries (`deck_name`, `emperor_id`, `curse_queue`, `card_ids`).
  - **Mulligan:** `p1` & `p2` `offered`, `kept`, `returned`, and `final_hand`.
  - **Turn-Start & Action Events:** ordered timeline of `match_start`, `turn_start`, `draw` (`turn_draw`, `extra_draw`, `effect_draw`), `add_to_hand`, `play_card`, `equip_artifact`, `cast_spell`, `emperor_skill`, `flip`, `move`, `swap`, `attack`, `end_turn`, `forfeit`, and `game_over` / `abandoned` — each stamped with a full `state` snapshot (`p1` & `p2` AP/max AP, deck count, deck-out counter, current hand with effective costs, LP curse queue, plus dynamic `board` snapshot of all units and snares with slots, stats, statuses, and equipped artifacts).
  - **Outcome (`result`):** `winner_player_id`, `winner_side` (`player`/`bot`/`draw`/`abandoned`), `reason`, `total_rounds`, `p1_emperor_hp`, `p2_emperor_hp`, and `total_events`.
- **Transport & Server Persistence:**
  - `LocalMatchHost` automatically records live Player-vs-Bot matches (`not is_headless_simulation`; zero overhead during silent Bot-vs-Bot tuning) and flushes on normal game over, forfeit, mid-match exit (`shutdown`), or app close (`_exit_tree`).
  - `ConnectionManager.submit_bot_match_telemetry()` writes a durable local queue copy (`user://telemetry_queue/<match_id>.json`), splits JSON into 8 KB chunks (`CHUNK_SIZE_CHARS = 8192`), and uploads via reliable RPC (`server_submit_bot_telemetry_chunk`) over the active Master Server ENet connection.
  - `ServerMain.gd` reassembles chunks with size/rate/timeout guards (`MAX_PAYLOAD_BYTES = 2 MB`, `MAX_CHUNKS = 256`, 60s stale timeout), writes compact single-line JSON files (omitting unequipped `artifact` and empty `curse_queue` noise for ~65% smaller files) to `bot_match_logs/YYYY-MM-DD/<HHMMSS>_<match_id>_<player>_vs_<bot>.json` inside the Server directory (git-ignored), and replies with `client_ack_bot_telemetry` so the client deletes its local queue copy. Any offline or interrupted uploads flush automatically on the next Room Browser connection (`flush_queued_bot_telemetry()`).
- **Server-Side PvP Match Telemetry (`pvp_match_logs/`):**
  - `Server/BattleManager.gd` & `Server/TurnManager.gd` also instantiate `MatchTelemetryRecorder` (`begin_pvp_match`) for every live PvP room match, recording full turn/action/state timelines directly to `pvp_match_logs/YYYY-MM-DD/<HHMMSS>_pvp_<id>_<p1>_vs_<p2>.json` (git-ignored) on match completion or room abandonment.

---

## 13. Playtest Bugfix Pass & Client Diagnostic Log Uploader (2026-12-25)

- **Ghost Duplicate Hand Cards (`Abadon` / `Sappo Feruso` `CARD_NOT_FOUND`):** Deduplicated `my_cards_data` vs `pending_draws` in `ClientEventHandler.gd` (`_on_initial_state_received` & `_process_draw`) so Turn-1 draw cards that arrive before the initial state snapshot never spawn ghost duplicates, and mapped `CARD_NOT_FOUND` to a clear message.
- **`Sappo Feruso` Ownership Bar Sync:** Updated `BaseCard.sync_state_from_data()` to route ownership changes through `set_owner_is_player()` so team-swapped units immediately recolor their ownership bar and swap `PlayerCards`/`EnemyCards` groups.
- **Set-Position Sacred Shield & `Vodnik` Stat Reset:** Blocked `SACRED_SHIELD` from triggering while `is_face_down` (`DamageSystem.gd`), skipped re-applying innate `SACRED_SHIELD`/`CHARGE` on `COMBAT_REVEAL` (`EffectManager.apply_innate_statuses()`), reset dynamic stats/statuses/artifacts in `BaseCard.sync_state_from_data()` on `false -> true` face-down flips, and included `max_health` & pre-damage `current_hp` in combat `reveal_data` (`BattleManager.gd`, `LocalMatchHost.gd`).
- **`Diti` Veda-Only Taunt Pool & Deck Editor Small Icons:** Added `"RANDOM_VEDA_TAUNT_HERO"` in `CardCatalog.gd`, updated `Diti.tres` pool and wording (`"Veda's Deities"`), and wired verified `NeutralSmallAtlas.tres` regions for `Elel`, `Jarri`, `Tawiskala`, `Puadotaci`, `Belief_Crystal`, and `Katar`.
- **Hidden Bot Deck Names:** Added `BotPresetDecks.get_public_bot_display_name()` so players only see `"Veda"` or `"Lost Paradise"` in BOT matches while internal preset/archetype IDs remain preserved in telemetry.
- **Game Over Animation Queue, Post-Lethal Guard, Deck-Out Swallow, & Surrender Freeze Fix:**
  - `EffectManager.handle_unit_lethal()` halts Deathrattle/bystander triggers once an Emperor dies.
  - `CombatUtil.queue_game_over()` sequences Victory/Defeat behind lethal attack & Emperor death dissolve animations (forfeit/disconnect clears immediately) and drops post-game-over visual events.
  - Fixed `ClientEventHandler.gd` Deck-Out swallow to flatten the 2D `board_slots` grid, check `is_player_card == local_player_lost`, and match Emperor cards via `is_emperor_card` in `DeckOutSwallowEffect.gd`.
  - Dismissed modal prompts (`PlacementChoice`, spell targeting) immediately on Game Over / Disconnect and added re-entrancy/tree guards in `_get_placement_user_selection()` and `MatchMenuOverlay.gd` so forfeiting while `PlacementChoice` is open never freezes scene transitions.
- **Client Runtime & UI Bug Log Uploader (`Shared/ClientLogCollector.gd`) & OpenTelemetry Structured/Delta Logging (`schema_version: 2`):**
  - Applied OpenTelemetry logging best practices across both `MatchTelemetryRecorder.gd` and `ClientLogCollector.gd`: dot-separated UpperCamelCase categories (`ProjectCA.Match.Bot`, `ProjectCA.Match.PvP`, `ProjectCA.Client.UI`, `ProjectCA.Client.Network`, `ProjectCA.Client.Combat`), explicit `severity` (`INFO`/`WARN`/`ERROR`), `resource` metadata, structured key-value `attributes` + message templates, separated structured `errors` array, and **keyframe + `state_delta`** snapshots (`match_start`/`turn_start`/`game_over` carry full `state`; intermediate actions emit only changed `p1`/`p2`/`board` deltas in compact single-line JSON, cutting match log size by ~85–90%).
  - Captures `user://logs/godot.log` tail (up to 64 KB) + structured UI event ring buffer + optional live JPEG screenshot (`max_width = 960`, decoded to sibling `<basename>.jpg` beside the `.json` report on Server), splits into 8 KB chunks (`MAX_PAYLOAD_BYTES = 512 KB`, `MAX_CHUNKS = 72`), queues offline in `user://client_log_queue/`, and uploads via `ConnectionManager.server_submit_client_log_chunk` -> `ServerMain.handle_client_log_chunk()` into `projectCA - Server/client_logs/YYYY-MM-DD/<HHMMSS>_<log_id>_<player>_<reason>.json` (git-ignored).
  - Exposed reusable editor-editable **Report Bug** modal (`Scenes/UI/BugReportOverlay.tscn` with bug description + live screenshot preview/toggle) from `MainMenu.tscn`, `RoomBrowser.tscn`, and `MatchMenuOverlay.tscn` (Pause & Match Result screens), while automatic background upload only fires when actual client runtime errors or unexpected disconnects occur.
  - Fixed `CardMovementSystem.is_headless_simulation()` `bool(null)` crash when Client `CardManager` does not define `is_headless_manager` (`== true` comparison).
- **WebSocket Cross-Play Transport, Web Font Fallback & Orphaned Worker Kill Fix:**
  - Switched `ConnectionManager.gd` from `ENetMultiplayerPeer` (UDP) to `WebSocketMultiplayerPeer` (`ws://` for local/LAN testing, `wss://` for online Windows + itch.io browser cross-play) and updated `ServerMain.gd` `build_room_join_info()` to support `ws_url`.
  - Fixed `ServerMain.gd` orphaned room worker respawn loop: Master now only ACKs known `active_rooms` codes and replies `"kill"` to unknown/orphaned workers from prior runs, causing them to exit immediately and release ports `7778`/`7779`.
  - Bundled `Assets/Fonts/NotoSans-Regular.ttf`, set `gui/theme/custom_font` in `project.godot`, and attached runtime fallbacks in `AudioManager.gd` so Web (HTML5) and Windows render identical Unicode glyphs; renamed MainMenu `Battle` -> `Play` and kept `PlayBotButton` hidden on both platforms.
- **14. Permanent Cloudflare Named Tunnel, Authoritative Server-Side BOT Rooms, & Real-Match BotAI Upgrades:**
  - Configured permanent CLI-managed Cloudflare Named Tunnel (`projectca-cli` on `projectca.dpdns.org`): `wss://master.projectca.dpdns.org` (`7777`) and `wss://room1..7.projectca.dpdns.org` (`7778`–`7784`).
  - Migrated `BOT01`–`BOT05` (`7780`–`7784` / `room3`–`room7`) from client-side `LocalMatchHost.gd` to authoritative dedicated **Server BOT Room Workers** (`--pooled --bot-room` + `Server/ServerBotController.gd` + `ConnectionManager.VIRTUAL_BOT_PEER_ID = -2`), making the Client a pure thin network relay so future Bot AI & deck training updates go live immediately on the Server without client re-exports, and bot match telemetry saves directly to `bot_match_logs/` on Server disk.
  - Audited 7 real human-vs-bot playtest logs and upgraded `Shared/Bot/BotAI.gd`: prevented same-turn artifact overwrites (e.g., `Jade Sphere` -> `Prickly Robe`), blocked setting fragile/high-cost Battlecry removal (`Heros`, `Befana`, etc.) face-down as generic blockers, added `compute_enemy_lethal_threat()` incoming-lethal defense awareness, added `compute_ready_attacker_move_lanes()` anti-self-blocking + `Move -> Attack` sequencing, and fixed Server `CardManagerServer` `find_card_by_name()` compatibility (`33/33 PASS` in `test_bot_ai.gd`).
- **15. Lobby Polish, Freeze Bot Selector, Deck Import/Export, Curse Queue Tooltips, & Bot Sequencing Mastery:**
  - Removed all `"Top-Meta"` / `"Meta"` wording from `ClientLobby.gd`; added a `Freeze`-only `Bot Deck` selector (`%BotPresetRow` + `ConnectionManager.server_set_bot_preset` RPC) so testing against any specific Bot deck is 1 click in the Server BOT Lobby.
  - Added `Import` and `Export` deck buttons + `PCA1:` base64 / JSON modal in `UI/DeckEditor.tscn` & `UI/DeckEditor.gd`.
  - Added instant hover tooltips to all 4 Lost Paradise Curse Queue icons in both the in-match `Scenes/StatusQueuePanel.tscn` (`InputScripts/StatusQueuePanel.gd`) and the Deck Editor (`UI/DeckEditor.gd`).
  - Upgraded `Shared/Bot/BotAI.gd` with true `Move -> Attack` attack-pair evaluation (`compute_best_attack_score_from_slot`), `Move Emperor -> Use Emperor Skill` sequencing, patient `Set` + `Flip -> (Move) -> Attack` / `Move -> Flip -> Attack` discipline, and anti-board-flooding card-advantage discipline (`36/36 PASS` in `test_bot_ai.gd`).
- **16. Tutorial Drag Visuals, Deck Editor Help & Stitched PNG Export, & Gen 245 Bot Decks:**
  - Upgraded `Scenes/UI/TutorialOverlay.tscn` & `.gd`: replaced unsupported font glyphs (`—`, `↻`, `←`, `→`, `•`), added animated drag arrows + cursor + action badges for dragging from hand, drag-to-Move/Swap, drag-to-Attack, drag-Emperor-Skill, and Set Face-Down spell immunity (`PROTECTED! (SET)`) + Double-Click Flip.
  - Added interactive `?` Help walkthrough (`Scenes/UI/DeckEditorHelpOverlay.tscn` & `.gd`) to the Deck Editor demonstrating card drag/add, Full Card View keyword hover popups, Curse Queue tooltips, and sharing.
  - Added offscreen `SubViewport` stitched full-decklist PNG rendering (`UI/DeckExportSheet.tscn` & `.gd`) inside the Export modal with live preview + 1-click **Download Image** (browser download via `JavaScriptBridge.download_buffer` on Web, `Downloads/` save on Windows) alongside **Copy Code**.
  - Promoted Gen 245 evolved champions (7,680 training matches across Gen 236–245: 87.5% Veda Control, 81.2% LP Control, 81.2% Veda Aggro, 68.8% LP Frog Anti-Set) into `Shared/Bot/BotPresetDecks.gd`.
- **17. Satan/Demon Curse & Slot Sync, Jarri Set-Card Immunity, Server Bot Telemetry, & Web Clipboard Fixes:**
  - Fixed `BattleManager.gd` calling nonexistent `telemetry_recorder.begin_bot_match(...)` instead of `telemetry_recorder.begin_match(...)`, restoring automatic server-side `bot_match_logs/` recording for all BOT lobby matches.
  - Fixed `EffectManager.teleport_unit_random()` transferring Satan's incoming curse to the spawned 6/6 `Demon` as `PERMANENT` with `owner=null`; now captures and preserves original `duration`, `magnitude`, and `owner` via `StatusSystem.get_status_entry()` / `set_status_owner()` so temporary curses expire on schedule.
  - Fixed `CombatUtil.apply_board_units_sync()` two-phase slot reconciliation so moving Satan out of its old slot after `unit_placed(Demon)` no longer clears the newly summoned `Demon` from that slot on clients (which had made Demons invisible to `Vodnik` and other client-side target selectors).
  - Updated `Shared/CardResources/Jarri.tres` to filter `FACE_UP` heroes only (`all(ANY, HERO, FACE_UP, exclude(self))`), matching its wiki description so Set cards are immune.
  - Fixed Web clipboard copy in `UI/DeckEditor.gd`: tries synchronous `<textarea>` `execCommand('copy')` first for `Copy Code` (avoiding itch.io iframe `navigator.clipboard` Promise rejections leaving the page URL in clipboard) and uses persistent async `JavaScriptBridge.create_callback` handlers for honest status messages on both `Copy Code` and `Copy Image`.
  - **BotAI Aggro Face-Race & Board-Buff Sequencing + Web Image-Copy Fallback:**
    - `Shared/Bot/BotAI.gd`: Aggro archetypes now strongly prioritize burning face with `Forbidden Fruit` (and value enemy Emperor HP <= 14 as a 2–3 turn kill clock) instead of spending it on routine hero removal unless removing a Taunt, high-priority engine, or immediate lethal threat. Also defers `Camazotz` until other affordable face-up heroes are deployed first when AP and board space allow, so newly spawned heroes receive the +1 ATK `on_enter` buff before attacking.
    - `UI/DeckEditor.gd`: Added an HTML DOM `<img>` popup fallback (`show_web_image_copy_overlay`) when itch.io's cross-origin iframe blocks `ClipboardItem` PNG writes, allowing players to right-click the rendered decklist PNG and select **Copy image**.
    - `AGENTS.md`: Recorded the export cleanup rule to delete old `dev-builds` archives on every new patch export.
  - **Overnight BotAI Decision-Making Training (Locked 7-Deck Gauntlet, Waves 1–5 + `BotPolicyProfiles.gd`):**
    - Added `Shared/Bot/BotPolicyProfiles.gd` (31 named tactical weights per archetype: `meta_control`, `fortress`, `otk_combo`, `aggro_meta`, `tempo`) wired into `BotAI.gd` (`_init` accepts optional `policy_overrides`).
    - Added `Shared/Tests/eval_bot_policy.gd` (mirrored A/B vs frozen baseline, round-robin, persistent daemon worker mode, tactical diagnostics, diverse turn-by-turn replay dumper with top-3 alternatives).
    - Major structural upgrades across Waves 1–5 (verified in `Shared/Tests/test_bot_ai.gd`):
      - Atomic `Move -> Attack` commitment (`pending_follow_up_action`) with removal-before-move ordering, removing the `+18.0` move inflation that stranded units.
      - True `is_slot_clean_free_death()` vs contested mutual-trade threat-zone map, cutting clean free deaths from `0.29/g` to **`0.000/g`** (**0 in 476 Final V3 games**).
      - Complete `Stall4Robe OTK` planner (`Prickly Robe + Alaksmi[board/SET/hand] + Kubera + Daitya`) with same-turn lethal, 8-burn burst, 2-turn assembly protection, double-equip overwrite guard, and `Jade Sphere` conflict suppression (**0 → 15** live OTKs across training runs).
      - `Ljubi` and `Kuvalayapida` adjacent synergy + `Jarri` death-ping synergy + Taunt-removal-before-face lookahead + `TAUNT`-aware lane reservations + ally-swap lethal self-sabotage fix + Charge lethal tile eviction + 1-ATK Taunt suicide guard.
      - Control/Fortress fatigue discipline (`Extra Draw` floor `<= 6`), anti-aggro survival stabilizers, board-ahead closing ramp (gentle Round 16+ ramp capped at `+14.0` after review reverted 3 regressive Wave 5 hunks: Round 12 `+36.0` blind face ramp, unguarded `anti_bo_penalty`, and over-eager aggro `Belief Crystal` spikes), and curated aggro R1 `Belief Crystal` openers (`Aesma`/`Puppeteer: Happy`/`Beng`/`Karuhaimu`/`Irad`/`Jall`).
      - Selective `PolicyEvolver` retention: kept only `fortress`'s winning Gen 1 evolved profile after 392-game A/B caught overfitting on the other 4 archetypes.
    - Verified Final V3 392-game A/B vs Frozen Baseline (`final_v3_ab`, not yet pushed/exported; `test_bot_ai.gd` 44/44 BotAI tests PASS): **`162-165-65` (`49.5%` dec WR, `41.3%` raw)**, **`FD = 0`**, **`DeckOut = 14W-4L`**, **`OTK = 3`**, `unspAP = 0.54`, `meta_control` **`48-32-32` (`60.0%` dec WR; `lp_meta_control` `32-12-12` = `72.7%` dec WR)**, `fortress` **`47-40-25` (`54.0%` dec WR; `veda_control_jarri_elel` `26-15-15` = `63.4%` dec WR)**, `otk_combo` `21-27-8` (`43.8%` dec WR, `OTK = 3`), `aggro_meta` `25-31-0` (`44.6%`), `tempo` `21-35-0` (`37.5%`).
    - Verified Final V3 84-game self-play Round-Robin (`final_v3_rr`, **`FD = 0`**): `#1 veda_control_jarri_elel` (**`16-4-4`, `80.0%` dec WR / `66.7%` raw**), `#2 lp_meta_control` (**`14-6-4`, `70.0%` dec WR / `58.3%` raw**), `#3 lp_frog_anti_set` (**`11-7-6`, `61.1%` dec WR / `45.8%` raw**), `veda_control_evo` `9-12-3`, `veda_stall4robe_otk` `9-12-3` (`OTK = 1`), `veda_aggro_meta` `9-15-0`, `lp_hyper_aggro` `6-18-0`.
    - **Next Recommended AI Milestone (Phase 2 — Implemented Below):** Single-ply greedy heuristic scoring saturates near ~50–53% overall vs an already-strong greedy baseline; implemented lightweight **1-Turn Beam Search + 1-Ply Opponent Reply Lookahead** over full action sequences.
  - **Phase 2 — 1-Turn Beam Search + 1-Ply Opponent Reply Lookahead (2026-12-26, not yet pushed/exported):**
    - **`Shared/Bot/BotSimState.gd`:** Pure-data, zero-`Node2D` match snapshot & deterministic forward simulator (dynamic `grid_cols`/`grid_rows` from `game_board.board_slots`, bitwise status masks, live-state fingerprints, transposition deduplication keys, BFS movement/swap/deploy/attack legality, damage pipeline covering `Shiva`, `SacredShield`, `Indrajit`, `Preta`, `Prickly Robe`, `Alaksmi`, `Kubera`, `Jarri`, `Pani`, explicit card models for meta spells/battlecries, and `advance_to_opponent_turn()`). Uses preloaded script-type annotations so headless runs never depend on editor global class cache refreshes.
    - **`Shared/Bot/BotTurnPlanner.gd`:** Bounded 1-turn Beam Search (`BEAM_WIDTH = 5`, `MAX_BRANCHES_PER_STATE = 8`, `MAX_SEARCH_DEPTH = 5`, `MAX_TERMINAL_STATES_FOR_OPPONENT_REPLY = 6`, `TIME_BUDGET_MSEC = 35`) evaluating multi-action sequences (`Spell -> Move -> Attack -> Flip -> Play -> Set`), followed by 1-ply greedy opponent visible-board reply lookahead (`0.30 * pre_eval + 0.70 * post_eval - hidden_risk`, incl. LP 7-AP `Blood Offering` overextension, Veda `Prickly Robe + Alaksmi/Kubera` OTK danger, and low-HP Charge/burn buffers) and archetype-aware static evaluation (`Vajra`/`Kaumodaki`/`Jade Sphere`/`Prickly Robe` artifact scoring, anti-flooding, patient Set bonus, `Blood Offering` bait protection, `Katar` overwrite prevention, and `Move Emperor -> Emperor Skill` retreat scoring).
    - **`Shared/Bot/BotAI.gd`:** Wired `BotTurnPlanner` for `Difficulty.TACTICAL` with plan-cache fast path (`compute_live_fingerprint()`), full `is_planned_action_legal()` checks, nondeterministic action re-plan invalidation, and graceful greedy fallback (`Difficulty.NORMAL` unchanged).
    - **Unit Tests (`Shared/Tests/test_bot_ai.gd`):** Added 6 Phase 2 Beam Search tests (`51/51` passing in `task-15721`; `50/50` BotAI tests passing in `task-15759` with only the pre-existing `test_jarri_and_elel_effects` RNG quirk).
    - **Verified Headless Benchmarks (4 `BelowNormal` workers, `0` `[FAIL]` rejected actions in all audited replays, `0` script errors, `~1.74 matches/s`):**
      - **Phase 2 V1 vs Frozen Baseline (392g, `224.9s`):** **`173-125-94` (`58.1%` dec WR, `+8.6%` over Final V3 `49.5%`)** — `meta_control` **`53-16-43` (`76.8%` dec: `lp_meta_control` `81.1%`, `lp_frog_anti_set` `71.9%`)**, `fortress` **`55-27-30` (`67.1%` dec: `jarri_elel` `70.0%`, `evo` `64.3%`)**, `otk_combo` **`18-18-20` (`50.0%` dec, `OTK=2`)**, `tempo` (`lp_hyper_aggro`) **`29-27-0` (`51.8%`)**, `aggro_meta` `18-37-1` (`32.7%` dec), `FD=3`, `DeckOut=12W-3L`.
      - **Phase 2 V2 vs Frozen Baseline (392g, `215.2s`, current code):** **`166-134-92` (`55.3%` dec WR, `+5.8%` over Final V3)** — `meta_control` **`55-21-36` (`72.4%` dec)**, `fortress` `39-36-37` (`52.0%` dec), `otk_combo` **`19-18-19` (`51.4%` dec, `OTK=1`)**, `tempo` (**`lp_hyper_aggro` `33-23-0`, `58.9%` WR!**), `aggro_meta` `20-36-0` (`35.7%`), `DeckOut=15W-4L` (`78.9%`), `DrawCap=92`.
      - **Head-to-Head vs `BotAI_FinalV3.gd` Single-Ply (784g combined):** V1 **`155-136-101` (`53.3%` dec WR)**; V2 **`154-141-97` (`52.2%` dec WR; `veda_control_jarri_elel` `31-12-13` = `72.1%` dec!)**. Combined vs Baseline (784g): **`339-259-186` (`56.7%` dec WR, `+7.2%` over Final V3)**.
      - **Phase 2 V2 Self-Play Round-Robin (84g, `70.3s`, `FD=2`):** `#1 lp_meta_control` (`12-3-9`, **`80.0%` dec**), `#2 veda_control_evo` (`11-4-9`, **`73.3%` dec**), `#3 veda_stall4robe_otk` (`8-5-11`, **`61.5%` dec**, `OTK=1`), `#4 veda_control_jarri_elel` (`8-6-10`, `57.1%` dec), `#5 lp_frog_anti_set` (`8-7-9`, `53.3%` dec), `#6 lp_hyper_aggro` (`7-17-0`, `29.2%`), `#7 veda_aggro_meta` (`6-18-0`, `25.0%`).
    - **Phase 2.1 (`v0.1.0-dev.23`) — Live Playtest Bugfixes + Tactical Upgrades:**
      - **WebSocket 25s Keepalive (`ConnectionManager.gd`) & Web Log Breadcrumbs (`ClientLogCollector.gd`):** Diagnosed Web `auto_disconnect` reports (`Dlcbtv`, `streli`, `Freeze`) to Cloudflare's ~100s idle WebSocket proxy timeout (verified 125.4s gap before `opponent_disconnected` in `004052`). Added bidirectional 25s `server_keepalive_ping`/`client_keepalive_pong` RPC heartbeat + automatic network lifecycle breadcrumbs and `app.version` stamping in diagnostic bundles so Web reports always carry full connection/RTT telemetry.
      - **Center-Diagonal Opening (`BotAI.choose_best_emperor_slot()`):** Dynamically queries `board_slots` so **all archetypes** (including Control/Fortress/OTK) claim the inner 2×2 center (`B2/B3/C2/C3`) going first and diagonally oppose the opponent's center Emperor going second (`C3` vs `B2`), unlocking Turn 2 forward expansion and opposite-side pincer pressure instead of trapping on edges.
      - **Zero Wasted Temporary Buffs (`Heart Devourer`, `Sinhika`, `Insane Contract`):** Hard-gated temporary 1-turn ATK buffs behind `is_emperor_attack_profitable_with_bonus()` + stripped `temp_attack_bonus` from `BotTurnPlanner.estimate_sim_unit_value()` + penalized unspent `temp_attack_bonus` at turn end (fixing `004812` R10 wasted `Heart Devourer`).
      - **Veda Hybrid Pressure, LP Curse Queue Awareness, Heal Discipline & Aggro Recovery:** Enabled proactive center-contesting for healthy Veda Emperors across Control/Midrange; factored `status_system.peek_lp_queue(enemy_id)` (movement-halting curses + LP cursing armed Veda Emperors in 1-ply reply); penalized wasting `Lamastu`/`Nintu`/`Forbidden Fruit` heals at full/near-full HP; added Aggro lane-saturation anti-flooding and calibrated `aggro_meta` reply blend (`0.62/0.38`), recovering `veda_aggro_meta` from `32.7%` → `50.0%` vs baseline (`42-36-20`, `53.8%` dec WR overall, `0` rejections) with `54/54` BotAI/system unit tests passing.
      - **Post-Playtest Hotfixes (57/57 tests):** Blocked `Vodnik` from resetting unbuffed enemy Battlecry heroes (e.g., `Manibhadra`, `Nintu`, `Ereshkigal`, `Diti`) without a same-turn `Befana` kill or buffs/artifact/shield/taunt to strip (allowing `Vodnik` to be Set face-down as a 5/4 ambush blocker instead); fixed `Kala`'s pre-combat `on_attacked` HP-reflect simulation in `BotSimState.gd`/`BotAI.gd`/`BotTurnPlanner.gd` so bots stop suiciding into `Kala` for 0 damage; removed `Diti` from Set-ambush list so its Draw-Taunt Battlecry + Taunt shield play face-up; replaced `"Randomized Top-Meta Opponent"` in `UI/ClientLobby.tscn` with `"Mystery Opponent"`; sequenced `ON_ATTACK` cleave/splash damage (`Kaumodaki`, `Otso`) into `reveal_data["cleave_hits"]` (`BattleManager.gd`, `LocalMatchHost.gd`, `CombatUtil.gd`) so the primary attack lunge/impact lands first and all splash targets flash, shake, show AoE damage numbers, and dissolve simultaneously right after impact.
    - **Mid-Swing Repel / Knockback Animation & DeckEditor Preview Fix (`v0.1.0-dev.25`, 58/58 tests):**
      - Buffered pre-combat `ON_ATTACKED` (`Kala`, `Pani`) and combat-time `REFLECT_DAMAGE` (`Danava`) split-damage steps into `reveal_data["pre_combat_hits"]`, `reveal_data["aborted_mid_swing"]`, and `reveal_data["reflect_hits"]` in both `BattleManager.gd` and `LocalMatchHost.gd` (zero new RPCs) so attackers killed before contact are no longer freed by a premature `effect_damage_step` before `unit_attack_initiated`.
      - Added `CardVFXController.play_repel_shockwave_vfx()` and `CombatUtil.run_repelled_attack_lunge()` (supports both lethal mid-swing blast-back abort and non-lethal stagger-then-breakthrough), plus two preview demos in `Scenes/VFX/MasterVFXStudio.gd` (`[Combo] Mid-Swing Repel Kill (Kala)` and `[Combo] Mid-Swing Repel -> Breakthrough`).
      - Fixed `DeckEditor` expanded-deck hold-left-click preview z-order by raising `HoverTooltipPanel` `z_index` from `40` to `55` (above `ExpandedDrawerOverlay` at `50`, below `FullCardModalOverlay` at `60`).
    - **Mobile Web (itch.io) Export Flags & Touch-UX Polish (`v0.1.0-dev.25` -> `v0.1.0-dev.26`):**
      - Already compatible: `gl_compatibility` renderer, `canvas_items` stretch, single-threaded Web export (no SharedArrayBuffer required), drag-to-move/attack, and `0.35s` hold-to-inspect.
      - Enabled `textures/vram_compression/import_etc2_astc=true` in `project.godot` plus `vram_texture_compression/for_mobile=true` and `html/experimental_virtual_keyboard=true` in `export_presets.cfg`.
      - Added touch-friendly tap/hold tooltips and mobile ergonomics across match HUD & Deck Editor:
        - `StatusQueuePanel.gd` (in-match Curse Queue) & `TurnHistoryPanel.gd`: tap-to-toggle (dismiss on outside tap) and press-and-hold (`0.35s`, dismiss on release) alongside desktop hover.
        - `EmperorSkillButton.gd` & `ClientEventHandler.gd`: `0.35s` hold-to-inspect Emperor Skill preview even on cooldown/opponent turn/low AP (dragging `>= 12px` starts skill targeting normally).
        - `InputManager.gd` & `Scenes/GameBoard.tscn`: armed hand-card drag (`10px` threshold) + `0.35s` hold-to-inspect (`PreviewMode.HAND`) so mobile players can read cards in hand without triggering a drag, and widened board double-tap `ClickTimer.wait_time` from `0.16s` to `0.24s` for Set-card flips.
        - `CurseQueueSlotButton.gd`, `FullCardView.gd`, & `DeckEditor.gd`: `0.35s` hold-to-preview on LP Curse Queue slots in Deck Editor and tap-to-toggle keyword glossary tooltips inside the Full Card modal.
    - **Post-`dev.26` Bot AI Tactical Upgrades (Pani Simulation, Anti-Cage & Space-Denial, Invis Blocking, Vodnik/Befana):**
      - Fixed `BotSimState.apply_combat_attack()` missing `Pani`'s pre-combat `on_attacked` self-destruct (deals `Pani.current_health` to all enemy face-up non-Emperor units) and removed the outdated 2-damage deathrattle stub in `resolve_on_death()`. Also saved `def_was_face_down` before combat reveal (so face-down `Kala`/`Pani` never trigger `on_attacked` in sim) and stripped `STATUS_INVIS` when an Invisible unit attacks.
      - Added `Pani` board-wipe pre-filter in `BotTurnPlanner.gd` and exact hero-loss calculation in `BotAI.gd` so bots stop suiciding wide boards into face-up `Pani`.
      - Added **Placement-Slot Economy (Anti-Cage Defense & Offensive Board-Lock)** to `BotTurnPlanner.gd`: penalizes low/zero legal deploy slots and edge-trapped Emperors, rewards shrinking enemy deploy slots down to `0–2`, enables board-advantage Set-card caging beside the enemy Emperor, and teaches Invisible units (`Karuhaimu`) to ignore normal attack threats while hidden and advance onto the enemy Emperor's deploy ring to deny defensive drops (`Pani`/`Nintu`).
      - Boosted `Vodnik` priority for neutralizing face-up `Pani` (`+12.0`) and `Kala` (`+10.0`), **added allied `Vodnik` reset/cleanse/heal/Battlecry-reuse targeting** (both `BotTurnPlanner.gd` and `BotAI.gd`), improved `Befana` cage-breaker targeting (while avoiding flipping known `Pani`/`Kala` back face-up), wired **`Sacrificial Heal` (lethal-only enemy finisher + safe self-heal)**, **`Inguma` deathrattle draw simulation**, and **late-deck `Tawiskala` fatigue-reset discipline** in control mirrors.
      - Upgraded `lp_hyper_aggro` in `BotPresetDecks.gd`: replaced `2x Lilith`, `2x Baba Yaga`, `1x Jall`, `1x Soul Smasher`, and `1x Zu` with `1x Vodnik`, `1x Befana`, `2x Inguma`, `1x Eratemu` (2 total), `1x Heros`, and `1x Sacrificial Heal` (keeping `2x Dimme`).
      - **84-Game Round-Robin (post Pani/anti-cage/invis/allied Vodnik):** `lp_frog_anti_set` jumped `53.3% -> 75.0%` dec WR (`+21.7%`), `veda_stall4robe_otk` `61.5% -> 69.2%`, `veda_control_jarri_elel` `57.1% -> 61.1%`, `lp_hyper_aggro` `29.2% -> 33.3%` (`0` free deaths).
    - **Main Menu Music Reloop Fix & `BotMatchupAdvisor` ("Who's the Beatdown?", 66/66 tests):**
      - **`Scripts/AudioManager.gd`:** Replaced the fragile tween-callback custom reloop with a deterministic `_process(delta)` `reloop_phase` state machine (`0` normal, `1` fade-out, `2` fade-in) with `stop()` + `play(0.0)` and hard catch-up if playback passes `1:17` (`77.0s`), eliminating ~1.5 min silent tail waits on Web/scene transitions. Moved audio bus/volume/player initialization back into `_ready()` after `ensure_audio_buses()`. Smoke-checked `res://UI/MainMenu.tscn --quit` (`EXIT=0`).
      - **`Shared/Bot/BotMatchupAdvisor.gd` + `BotAI.gd` + `BotTurnPlanner.gd`:** Zero-cheat public-info matchup classifier (`MatchupRole`: `AGGRESSOR` / `DEFENDER` / `OUTVALUE` / `BALANCED`) and threat bitmasks (`THREAT_LP_BOARD_CLEAR`, `THREAT_ROBE_OTK`, `THREAT_AGGRO_RUSH`, `THREAT_FATIGUE_GRIND`, `THREAT_VEDA_WEAPONS`, `THREAT_TRAP_DEFENDERS`) observed strictly from visible enemy units/equipped artifacts (`observe_public_enemy_cards()`). Nudges HP vs face vs card-advantage multipliers, `Extra Draw` deck floor, `Tawiskala` hold threshold, heal urgency, patient Set bonus, reply blend, `Blood Offering` caution, and `Alaksmi`/`Kubera` removal priority.
      - **98-Game Mirrored A/B (`BotMatchupAdvisor` ON vs OFF):** **`39-33-26` (`54.2%` dec WR, `39.8%` raw, `DeckOut = 2W-0L`)** — `lp_frog_anti_set` `4-1-9` (**`80.0%`** dec), `veda_control_jarri_elel` `6-3-5` (**`66.7%`** dec), `veda_stall4robe_otk` `6-4-4` (**`60.0%`** dec), `lp_meta_control` `5-4-5` (**`55.6%`** dec), `lp_hyper_aggro` `7-7-0` (`50.0%`), `veda_control_evo` `5-6-3` (`45.5%`), `veda_aggro_meta` `6-8-0` (`42.9%`).
    - **Critical Hotfix — Prevent `Vodnik`/`Bushasp` from Targeting or Flipping Emperors (`67/67` tests):**
      - Added `@export var exclude_emperor: bool = false` to `Shared/Effects/Resources/Selectors/BoardTargetSelector.gd`, preserved `exclude(EMPEROR)` in `CardScriptCompiler.gd`, and updated `Vodnik.tres` and `Bushasp.tres` with `exclude_emperor = true`.
      - Hard-guarded `EffectManager.set_face_down()` to refuse Emperors, stopped `get_card_enter_targeting_info()` / `get_card_flip_targeting_info()` / `get_emperor_skill_targeting_info()` from falling through to `target_selector` when a `ScriptedEffectAction` already returned 0 legal candidates, and validated `scope["selected"]`/`scope["selected_list"]` against `query_board()` inside `ScriptedEffectAction.gd` (`select_one` / `select_n`).
      - **Master Server Live Match Monitor (`Server.tscn` + `ServerMain.gd`):** Workers now report `player_names`, resolved `bot_label` (deck preset + difficulty), and `round` in their localhost UDP heartbeats (server-private; public room browser still hides bot deck names), rendered live in `ActiveRoomsLabel` on the Master Server panel.
      - **Action-Aware Bot Turn Pacing (`ServerBotController.gd` + `LocalMatchHost.gd`):** Replaced flat `0.52s`/`0.62s` pacing with animation-aware delays (`0.95s` turn-start think, `1.65s` spells & multi-step Battlecries, `1.45s` attacks, `1.30s–1.35s` units/flips/Emperor skill, `0.85s` moves, `0.65s+` end-turn settle) so spell reveals, damage numbers, and death animations finish cleanly before the next bot action.
    - **`v0.1.0-dev.27` — `Elel` Heal Fix, Bot AI Discipline & Combo Upgrades, and 2 New Trained Champions (`71/71` tests):**
      - **`Elel` Bugfix (`Elel.tres`, `BotSimState.gd`):** Changed `buff(inner_ally, atk=0, hp=4)` (which inflated `max_health` e.g. `7/11`) to `heal(inner_ally, 4)` and updated `BotSimState.advance_to_opponent_turn()` to heal damaged inner-ring allies without raising `max_health`.
      - **Bot AI v27 Upgrades (`BotSimState.gd`, `BotTurnPlanner.gd`, `BotAI.gd`, `BotMatchupAdvisor.gd`, `BotPolicyProfiles.gd`):**
        - **Late-game AP leak relaxation:** Non-Aggro archetypes treat leaking AP from round 6+ as `0.0` penalty (`0.03` R1–5, `0.25` Aggro), lowered `unspent_ap_avoidance` (`meta_control` `0.8`, `fortress` `0.8`, `otk_combo` `0.5`), and gated `refine_candidates_with_tactical_lookahead` AP bonus.
        - **Midgame Neutral-Board Anti-Overcommit & Sweep Awareness:** Lowered non-Aggro `Blood Offering` risk threshold from `3` to `2` uncursed face-up heroes (keeping `3` for Aggro), added non-Aggro `Jarri` `<= 4`-cost cluster risk (`>= 3` FU), added multi-unit neutral-board overcommit risk (`faceup_heroes_played_this_turn >= 2`), added gentle hand-reserve bonus (`+2.2/+1.8` when `round >= 6 && my_fu_heroes >= 1`), tightened `board_flood_penalty` exemptions & zero-value `Nintu`/`Lamastu`/`Ljubi` holds.
        - **Veda `Prickly Robe + Alaksmi + Daitya (+ Kubera)` Combo Discipline:** Generalized `has_robe_combo_package()` across all Veda decks so `Alaksmi` is held when ahead unless firing the combo (never blindly Set into LP `Befana` risk), and enabled `otk_pieces` retention across any Veda deck running the Robe combo.
        - **Allied `Vodnik` Summoning-Sickness Fix:** Tracks `summoned_this_turn` / `summoned_unit_names_this_turn` so `Vodnik` never self-flips a healthy uncursed ally played the same turn (`Ljubi -> Vodnik(Ljubi)`), and restricts `REUSABLE_VODNIK_ALLY_KEYS` to high-impact Battlecries (+ conditional `Nintu` when Emperor is missing `>= 3` HP).
        - **LP `Emperor Skill` Waste Guards:** Never curses a `0-ATK` LP Emperor with no artifact, and applies `-18.0` in beam search if a unit cursed by `Emperor Skill` dies or transforms into `Frog` the same turn.
        - **Fragile Battlecry Set Ban & `OUTVALUE` Rebalance:** Added `Dice`, `Tawiskala`, `Ljubi`, `Lamastu` (and `base_health <= 2` units except emergency `Diti`) to `NO_SET_KEYS` / `NO_SET_FACE_DOWN_CARDS`. Rebalanced `BotMatchupAdvisor` `OUTVALUE` (`enemy_face_mult=0.96`, `set_patience_bonus=0.8`, `card_advantage_mult=1.40`).
      - **Verified 98-Game A/B vs Pre-v27 Baseline (`v27b_ab`):** **`36W-26L-36D` (`58.1%` dec WR, `36.7%` raw)** — `fortress` **`73.3%`** (`veda_control_jarri_elel` **`85.7%`**, `veda_control_evo` **`62.5%`**), `meta_control` **`64.3%`** (`lp_meta_control` **`70.0%`**, `lp_frog_anti_set` `50.0%`), `otk_combo` **`60.0%`**, `aggro_meta` **`57.1%`**, `tempo` `35.7%`.
      - **2 New Trained Bot Presets (`13` curated presets total in `BotPresetDecks.gd` + `TOP_WINRATE_RANDOM_PRESET_IDS`):**
        - **`lp_anti_meta_control` (`LP - Anti-Meta Control`):** **`14W-6L-22D` (`70.0%` dec WR across 42g)** (`4-0` vs `veda_aggro_meta`, `3-1` vs `lp_hyper_aggro`, `2-0-2` vs `veda_stall4robe_otk`).
        - **`veda_robe_control` (`Veda - Robe Control`):** **`9W-6L-13D` (`60.0%` dec WR across 28g)** (`4-0` vs `veda_aggro_meta`, `2-0-2` vs `veda_control_jarri_elel`, `1-0-3` vs `lp_frog_anti_set`).
    - **4 Bot Difficulty Tiers (`Easy` / `Normal` / `Intermediate` / `Expert`) & 6 Faction-Focused Tiered Decks:**
      - **`BotAI.Difficulty` (`Shared/Bot/BotAI.gd`):** Expanded to 4 tiers (`EASY = 0`, `NORMAL = 1`, `INTERMEDIATE = 2`, `EXPERT = 3`, with `TACTICAL = 3` alias) plus `get_difficulty_display_name()`. `Easy` skips beam search, tactical lookahead, and face-down Set traps, softly sampling top-4 moves with higher pass threshold so new players have breathing room; `Normal` uses relaxed top-3 sampling; `Intermediate` enables `refine_candidates_with_tactical_lookahead`, committed `Move -> Attack`, and Vodnik cost memory without full beam search; `Expert` runs the full 1-turn Beam Search + 1-ply Opponent Reply Lookahead.
      - **6 New Bot Tier Decks (`Shared/Bot/BotPresetDecks.gd`, `19` curated presets total):** Added `lp_starter`, `veda_starter` (Easy/Starter pool — faction-focused Curses/Injured/Artifacts/Battlecries/Deathrattles, 0 Neutral SSRs, max 1 faction SSR `Lucifer`/`Shiva`), `lp_normal`, `veda_normal` (Normal pool — upgraded faction tools, still 0 Neutral SSRs / no `Ereshkigal`), and `lp_intermediate`, `veda_intermediate` (Intermediate pool — stepping-stone tactical lists); `Expert` keeps the trained `TOP_WINRATE_RANDOM_PRESET_IDS` pool via `get_preset_for_difficulty()`.
      - **6 Bundled Player Decks (`Shared/Deck/DeckValidator.gd` + `Scripts/DeckStorage.gd`):** Replaced the neutral-heavy starters with the new faction-focused `Lost Paradise Starter` and `Veda Starter`, and bundled `LP Intermediate`, `Veda Intermediate`, `LP Expert`, and `Veda Expert` (`seeded_starter_presets_v4`, safely preserving any customized user decks).
      - **Easy Default & Prominent Difficulty UI (`ConnectionManager.gd`, `ServerMain.gd`, `ServerBotController.gd`, `LocalMatchHost.gd`, `ClientLobby.tscn/.gd`, `BotMatchSetupOverlay.tscn/.gd`, `MatchTelemetryRecorder.gd`):** All Bot lobbies and offline Practice vs Bot now auto-select **Easy (`0`)** by default, clamp RPC difficulty to `0..3`, and present the difficulty selector inside a highlighted accent panel with live per-tier descriptions. Also upgraded the Deck Editor `?` help button to a prominent cyan-bordered **`? Help`** pill (`UI/DeckEditor.tscn`).
    - **`v0.1.0-dev.29` — Bot AI Polish, Web Deck Trickle Preloader, Emperor Skill Cue, & 6-Slide Tutorial Upgrade (`75/75` tests):**
      - **Bot AI Polish (`Shared/Bot/BotAI.gd` + `Shared/Bot/BotTurnPlanner.gd`):**
        - Added `Blood Offering` 2-unit threat/HP gating (skips wasting 7 AP on 2 low-threat units when Emperor HP >= 13 and combined ATK <= 6 / no engine/boss threat) and value-scaled defensive `Blood Offering` risk in `compute_hidden_hand_risk_penalty()`.
        - Allowed non-Battlecry bosses (`Satan`, `Lucifer`, `Shiva`) to be Set face-down when facing open enemy hard removal without immediate same-turn payoff (e.g. `Satan` at 8 AP with no self-curse follow-up), while still playing face-up when immediate payoff exists (e.g. `Satan` + LP Emperor Skill at 10 AP).
        - Scaled beam-search time budget & branch cap dynamically on crowded boards (`10–12` units: `65 ms` / `10` branches; `13+` units: `85 ms` / `10` branches).
      - **Web Deck Editor Trickle Preloader (`Scripts/CardAssetPreloader.gd`):** Added frame-budgeted (`6 ms/frame`) main-thread warmup for Web builds (`start_web_trickle_warmup()` + `poll_web_trickle_step()`), smoothly trickling all `.tres` `CardData` files, heavy atlases, and `DeckEditor.tscn` during `MainMenu._process()` to eliminate the ~3.9s first-click Deck Editor freeze on itch.io.
      - **Emperor Skill UX & 6-Slide Tutorial (`Scenes/EmperorSkillButton.tscn`, `InputScripts/EmperorSkillButton.gd`, `Scenes/UI/TutorialOverlay.tscn/.gd`):**
        - Added editor-editable pulsing `"DRAG SKILL ->"` cue (`DragCueBadge`) on `EmperorSkillButton` that highlights until the player drags the Emperor Skill once in-match.
        - Upgraded `TutorialOverlay` to 6 live-rendered slides: added real Emperor portraits (`lost_paradise_combat_portrait.png` / `veda_combat_portrait.png`), `Move -> Emperor Skill` demo on Slide 3, real `Flipped / Set` placement choice overlay + `Flip -> Attack` on Slide 4, dedicated **Lost Paradise** slide with live cycling 4-icon **Curse Queue** on Slide 5, and dedicated **Veda's Deities** slide showing **Katar (+1 ATK)** equip -> End Turn -> two 1-HP enemy attackers dying to Katar's 1 ATK counter-damage -> Your Turn -> Veda Emperor hitting Enemy Emperor to win on Slide 6.
    - **`v0.1.0-dev.30` — Deck Editor Header Clipping Fix:**
      - Set `fit_to_longest_item = false` on `DeckSelectOption` in `UI/DeckEditor.tscn` (preventing long deck names from inflating `DeckManageRow` minimum width from `550 px` to `687 px`), tightened `PortraitSpacer` (`184` → `156 px`), button minimum widths, pill horizontal padding, row separations, and enabled `clip_text = true` on `EmperorNameLabel` so `Select Faction` and `? Help` stay cleanly inside the workspace with a `12 px` right margin at `1152x648` and `1280x720`.
    - **Summoned Token Exhaustion, `Elel` Heal Targeting, & Buffed HP Flip-Down Reset Fixes (`BaseCard.gd`, `Elel.tres`, `ModifyStatsAction.gd`, `EffectManager.gd`, `BoardTargetSelector.gd`, `ScriptedEffectAction.gd`):**
      - Fixed `BaseCard.use_action()` returning early when `action == ActionType.ENTER` and `trigger_source != PLAYER_CHOICE`. Effect-summoned units (e.g., `Mirror Familiars`, `Satan`'s `Demon`, and `summon_from_deck`) now properly exhaust `move`, `attack`, and `flip` on entry across both `Server/BattleManager.gd` and `Shared/Bot/LocalMatchHost.gd`, and stay grayed out on the client. Also included `can_flip` and `max_health` in `BaseCard.get_current_card_data_dict()`.
      - Fixed `Elel` (`Shared/CardResources/Elel.tres`) wasting its end-of-turn inner-ring heal on full-HP inner-ring units (including full-HP `Elel` itself) when an injured inner-ring ally (such as an injured Emperor) was present: narrowed `inner_ally` to `random_one(ALLY, UNIT, INNER_RING, INJURED)`, aligned `BoardTargetSelector`'s `INJURED` check with `maxi(base_health, max_health)`, and synced `unit.max_health` inside `exec_set_hp(..., raise_max=true)` (`Ereshkigal`).
      - Fixed `ModifyStatsAction`, `SwapStatsAction`, `ScriptedEffectAction.swap_stats`, and `EffectManager` continuous stat auras mutating `unit.base_health` instead of `unit.max_health` — which prevented `Vodnik` / `on_flip_down()` from resetting HP buffs on units like `Ashmodai`, `Lucifer`, and `Dumuzid` (only ATK reset while HP stayed buffed). Also cleared pending `_temporary_stat_buffs` on `on_flip_down()`, reduced `max_health` on temporary buff expiry, and updated `ConditionInjured`, `DynamicValue`, and `ScriptedEffectAction` (`max_hp`/`missing_hp`/`is_injured`) to read `maxi(base_health, max_health)`.
    - **Server PvP Worker Startup Fix & Control-Mirror / `veda_normal` Bot Upgrades (`ServerMain.gd`, `BotAI.gd`, `BotTurnPlanner.gd`, `BotPresetDecks.gd`):**
      - **`ServerMain.gd` (`fea41d9`):** Added `WORKER_STARTUP_HEARTBEAT_TIMEOUT_SEC = 60.0` (preventing 15s premature kill-respawn loops on cold boot), staggered concurrent booting workers (`MAX_CONCURRENT_BOOTING_WORKERS = 2`, PvP rooms `7778`–`7779` first), and gated `client_receive_room_join_approved` on worker `is_ready == true` via `send_join_approved_when_ready()`.
      - **Bot AI Upgrades (`BotAI.gd` + `BotTurnPlanner.gd`):** Prevented `Befana` from being played face-up when an allied Set card is the only face-down target on board (fixes self-destroying own Set `Erge`), exempted `Ereshkigal` from the same-turn `Vodnik` ally-bounce guard (`20 -> 40 -> 80 HP` double-bounce), added Control-vs-Control (`OUTVALUE`) anti-overdump penalties against high-hand (`7+` cards) zero-board opponents (gated on `enemy_fd_heroes <= 1` and `>= 5` open deploy slots so the bot never sits passively into a Set-card cage) plus Set-cage defense (`<= 3` open deploy tiles vs `2+` enemy Set cards) and offensive Set-cage bonus vs passive high-hand LP Control, full-HP `Lamastu` empty-board penalty, and Emperor critical self-HP guard (`<= 4 HP` non-Emperor trades / `<= 3 HP` cliff).
      - **`veda_normal` Deck Balance (`BotPresetDecks.gd`):** Replaced vanilla filler (`Ganesa x2`, `Dasa x2`, 2nd `Vajra`, 2nd `Aghora`, `Hariti`) with Veda/non-SSR staples (`Alaksmi x2`, `Daitya x2`, `Kuvalayapida`, 2nd `Nintu`, `Heros`; still 0 Neutral SSRs) to address its `0W-5L` playtest record vs humans.
    - **Next Follow-Up (Phase 3):** Revisit **Belief-Sampled ISMCTS / Multi-Ply Opponent Hidden-Card Sampling** once `v0.1.0-dev.28`/`dev.29` human playtest data is collected.


---

## Balance Pass & Pre-Onmyodo Neutral Rework (`2026-12-27`)

### Implemented Changes
- **Bugfixes & UX:**
  - `Elel` (`Shared/CardResources/Elel.tres`): Outer-ring damage now requires `FACE_UP` (`random_one(ENEMY, UNIT, FACE_UP, OUTER_RING)`).
  - Cleave reveal order (`Shared/Gameboard/CombatUtil.gd`): Face-down defender reveal (`PHASE 2`) now plays before cleave splash (`PHASE 2B`) for `Kaumodaki` / `Otso`.
  - PvP Lobby Deck Lock (`UI/ClientLobby.gd`): Disabled `emperor_option` in PvP rooms to prevent lobby counter-picking (kept enabled in Bot lobbies).
- **Neutral & LP Balance Pass:**
  - `Pipedream Reverb`: `4 AP → 3 AP` (enables `Cursed Mirror (2) + Pipedream (3)` and `Nisroch (5) + Cursed Mirror (2) + Pipedream (3) = 10 AP`).
  - `Jarri`: `4/4 → 4/3`.
  - `Vodnik`: `5/4 → 4/4`.
  - `Sappo Feruso`: `3/3 → 2/3`.
  - `Sta Au`: `1/1 → 2/2`.
  - `Drug`: `4/4 → 4/5`.
  - `Drud`: `3/2 → 3/3`, `SEALED` duration updated to `2` turns (`apply_status(..., turns=2)` support added in `ScriptedEffectAction.gd`).
  - `Vetehinen`: `2/3 → 3/4` (`Lioumere` kept at `5/3`; no free-ambush ignore-retaliation on Invisibility).
  - `Citipati`: Reworked to *"Whenever any Set card is flipped or destroyed, both players draw a card."* Added `ON_FLIP_UP` bystander watcher notification and `draw(..., player="BOTH")` support in `EffectManager.gd`.

### Recorded Design Ideas (Backlog)
- **Self-Multiplying Anti-Deck-Out Neutral ("Plague / Infinite"):** Auto-plays itself when drawn (`ON_DRAWN`), damages both Emperors, and on death shuffles copies into both players' decks — acts as a fun anti-fatigue / anti-greedy-control card that shifts `Tawiskala` from deck-out insurance into value-copying counters like `Ereshkigal`.
- **0-Cost / Low-Cost Neutral Draw:** Consider a `0 AP 0/1` (or `1 AP`) utility unit that draws 1 card on hitting the enemy Emperor, alongside existing `Fene` (`2 AP 1/1` Battlecry draw) and `Inguma` (`2 AP 2/1` Deathrattle draw).
- **Board-State Toggle & Peek-at-Set Neutrals:** Rework a dead high-cost vanilla (e.g. `Sri`) into a Face-Up ↔ Set board toggle, and a dead 2–3 AP vanilla into a continuous Peek-at-enemy-Set-cards hero (plus `Kukulkan` cleave-reveal).

### Second Pre-Onmyodo Batch (`2026-12-27`)
- **Cards Updated / Added:**
  - `Randa`: `4/2 → 2/4` (`Shared/CardResources/Randa.tres`).
  - `Lilith`: `2 AP 3/2` vanilla → `2 AP 2/3`, *"After attacking the enemy emperor, draw a card."* (`Shared/CardResources/Lilith.tres`).
  - `Legba`: `5 AP 4/4` enemy-only `+1/+1` → `5 AP 3/3`, *"Battlecry: All Face Up units lose Taunt. For every unit that loses Taunt, gain +2/+2."* (`Shared/CardResources/Legba.tres`).
  - `Orphidon`: `5 AP 4/4 → 4/5` (`Shared/CardResources/Orphidon.tres`).
  - `Grendel`: Removed `cost <= 3` restriction — destroys any Face Up hero and deals its cost to the allied emperor (`Shared/CardResources/Grendel.tres`).
  - `Sabina` (NEW SSR Neutral `2 AP 3/2`): *"Cannot be drawn on the first turn. When drawn, immediately play this card from your hand and deal 3 damage to both emperors. Deathrattle: Add a copy of Sabina to both players' decks."* Wired `cannot_draw_first_turn`, `auto_play_on_draw`, `ON_DRAWN` trigger, and `add_to_deck(..., player="BOTH")` across `CardData.gd`, `EffectManager.gd`, `LocalMatchHost.gd`, `Server/BattleManager.gd`, and `Server/TurnManager.gd`.
- **UI / UX & Sandbox:**
  - `CardKeywordGlossary.gd`: All 4 Curses now explicitly display **`(Lasts 1 turn)`**; added `Seal / Sealed` entry.
  - Ally vs. Enemy board clarity (`Scenes/Card.tscn`, `Shared/Gameboard/Card.gd`): Thicker owner bar + board `CardOutline` tint (`cyan-blue` Ally vs. `crimson-red` Enemy).
  - 2-Layer Cracking Diamond Seal (`Assets/Shaders/Effects/sealed_diamond_layers.gdshader`, `StatusSystem.get_sealed_layer_count`, `CardVFXController.sync_sealed_diamond_layer`): Outer diamond breaks on `2 → 1` turns left, inner diamond shatters on `1 → 0`.
  - Card Sandbox (`CardSandbox/CardSandbox.tscn`, `CardSandbox.gd`): Added `SmallAtlasOption`, `Pick Small...` region picker, and `SX/SY/SW/SH` controls.
- **Additional Neutral Candidates Recorded for Future Passes:**
  - `Koshchei` (revives unless killed at exact HP — classic Control check against `Kunda`/`Beelzebub`), `Bride Ereshkigal` (swap both Emperors' HP), `Costume Jarri` (whenever allied hero dies, shuffle copy into deck), `Nis-Y-Kuwe` (8-cost board flip-state toggle), `Kairos` (tutor a copy from deck), `Jehu` rework, and `Dera Buranka` (`5 AP 5/4 SR` spell-lock counterpart to `Orphidon`).
- **`Dera Buranka` (NEW SR Neutral `5 AP 5/4`):** *"Both players cannot cast Spells."* (`continuous(self): spell_lock()` wired via `EffectManager.is_spell_casting_locked()` + `ActionValidator.validate_cast_spell()`).
- **Full-Art Fallback Bleed Fix (`Scenes/UI/FullCardView.gd`):** Cropped atlas fallbacks into standalone cached `ImageTexture`s so cards without dedicated `CardFullArt` PNGs (`Mad Nightmare`, `Simbacher`, `Jehu`, `Sabina`, `Dera Buranka`) never bleed into neighboring atlas cells under the trapezoid shader.
- **`Agas` (NEW SR Neutral `6 AP 5/5`):** *"Both players cannot place Hero cards face down."* (`continuous(self): set_hero_lock()` wired via `EffectManager.is_face_down_hero_placement_locked()` + `ActionValidator.validate_play_card(..., is_face_down)`).
- **Full-Art PNGs Added (`Assets/CardFullArt/`):** Added `Jehu.png`, `Sabina.png`, `Dera_Buranka.png`, and `Simbacher.png` and wired `full_art_path` in `Jehu.tres` and `Simbacher.tres`.
- **LP Starter Deck Upgrade (`DeckValidator.gd` & `BotPresetDecks.gd`, `v0.1.0-dev.34`):** Replaced `Fog Raven ×2`, `Gospel ×2`, `Daagon ×2`, `Soul Smasher ×2` with `Belphegor ×2`, `Mad Nightmare ×2`, `Beelzebub ×2`, 2nd `Sion`, and `Blood Offering ×1` (still 0 Neutral SSRs; gives LP Starter real removal, sustain, and `Shiva` answers to match `Veda Starter`), plus added `Agas.png` and finalized `Agas.tres` atlas regions.
- **Summoned Token `EnemyHand` Fix (`ClientEventHandler.gd`, `v0.1.0-dev.35`):** Prevented `play_unit_placed_sequence()` from consuming dummy cards from `EnemyHand` when summoning tokens (`Mirror Familiars` from `Cursed Mirror`, `Satan`'s `Demon`) or auto-playing allied cards (`Sabina`).

---

## `v0.1.0-dev.35` Overnight Bot Training, Bugfixes & Sustainable AI Roadmap (`2026-12-27`)

### Bugs Caught & Fixed During Training
- **`Sabina` Auto-Play Crash (`LocalMatchEntities.gd`, `Server/CardManagerServer.gd`):** `find_auto_play_slot_for_player()` called `card_manager.get_emperor_slot(player_id)`, which did not exist on either `HeadlessCardManager` or `CardManagerServer`. Added `get_emperor_slot(player_id: int) -> Node` to both so `Sabina` auto-places cleanly in headless simulations and live multiplayer.
- **`BotAI.gd` `Satan` Payoff Evaluation Crash (`Shared/Bot/BotAI.gd:3456`):** Replaced nonexistent `other_hand_card.get_effective_ap_cost()` with `match_host.effect_manager.get_effective_card_cost(...)` so `Satan` evaluates same-turn `Evil Murmur`/`Pipedream Reverb`/`Soul Freeze`/`Cursed Mirror` payoffs cleanly.
- **Bot Awareness of `v0.1.0-dev.35` Mechanics (`BotSimState.gd`, `BotTurnPlanner.gd`, `BotAI.gd`):** Added full simulation and targeting awareness for `Dera Buranka` (`is_spell_casting_locked`), `Agas` (`is_face_down_hero_locked`), `Grendel` (uncapped hero destroy + self-kill guard), `Legba` (all-Taunt strip + `+2/+2` each), `Lilith` (draw on attacking enemy Emperor), `Drud`, `Sta Au`, `Drug`, `Citipati` (both draw on Set flip/death), `Sabina` (reshuffle to both decks on death), and updated `Elel` end-of-turn sim to require `FACE_UP`.

### Training Summary (1,588+ Validated Mirrored Games, 0 Errors)
- **Baseline 19-Preset Round-Robin (342m):** `#1 lp_meta_control` (`79.2%` PtsWR), `#2 veda_robe_control` (`77.8%`), `#3 lp_frog_anti_set` (`73.6%`), `#4 lp_anti_meta_control` (`72.2%`), `#5 veda_stall4robe_otk` (`70.8%`), `#6–7 veda_control_jarri_elel` & `veda_control_evo` (`68.1%`). Aggro slipped (`veda_aggro_meta` `44.4%`, `lp_hyper_aggro` `36.1%`).
- **Deck Evolution Gen 1–3 (992m across 14 → 8 → 6 decks):**
  - Promoted **`lp_sabina_control`** (`59.4%` PtsWR / `45.8%` WR, `22-13-13`, `35` Emperor finishes in 48g, cut turn-cap draws `25 → 13`) and **`veda_sabina_robe`** (`59.4%` PtsWR / `45.8%` WR, `22-13-13`, `36` Emperor finishes in 48g, cut turn-cap draws `28 → 12`) to `BotPresetDecks.gd` (`21` curated presets total) and `TOP_WINRATE_RANDOM_PRESET_IDS`.
  - Top non-Sabina `dev.35` card performers (Gen 2 `own_card_stats`): `Vetehinen 3/4` (`41.9%`), `Pipedream Reverb 3 AP` (`41.4%`), `Grendel` (`38.7%`), `Cursed Mirror` (`37.0%`), `Lilith` (`30.6%`), `Dera Buranka` (`29.9%`).
- **Starter Balance Finding (Flagged for Review):** In 20 mirrored H2H games, the upgraded `v0.1.0-dev.34` `lp_starter` swept `veda_starter` **`20-0-0`** (`100%` WR). Player starter decks were left unchanged pending design review.
- **Policy Evolution & Mirrored A/B Gate (162m):** `PolicyEvolver` evolved policy scored `49-48-65` (`50.5%` dec WR / `50.3%` PtsWR — statistical tie vs `BotAI_v35_PreTrain.gd`). Kept existing `BotPolicyProfiles.gd` weights unchanged per strict promotion gate.

### Sustainable Bot AI Architecture (Proposal for Onmyodo & Future Factions)
- Manual per-patch tuning of 20+ decks and 30+ weights does not scale past 2 factions. Proposed 3-pillar workflow:
  1. **Card-driven generic evaluator** deriving threat/value scores from `CardData` stats + `card_script` tags (reserving hardcoded rules only for unique combo engines like `Prickly Robe` or `Ereshkigal`).
  2. **Automated major-patch-only gauntlet** (run on new factions / sweeping balance patches, not minor hotfixes).
  3. **Compact curated roster + human-replay deck harvesting** (2–3 iconic decks per faction per tier, pulling winning human PvP/Bot decks from server telemetry logs).

---

## `v0.1.0-dev.36` / Hotfix Updates (`2026-12-27`)
- **`Veda Starter` Rebalance (`DeckValidator.gd`, `BotPresetDecks.gd`):** Upgraded `veda_starter` (cut `Jarrah x2`, `Kubera x2`, `Lamastu x2`, trimmed `Ganesa`/`Scorch`/`Vajra`/`Alambusa`/`Aghora`; added `Lilith x2`, `Moksha x2`, `Calamity`, `Kaumodaki`, `Kuvalayapida x2`, `Kala x2`, `Legba`) — flipped Starter H2H from `0-20-0` to **`11-9-0` (`55.0%` WR)** against `lp_starter`.
- **`PCA3` Share Registry Fix (`CardShareRegistry.gd`, `test_deck_system.gd`):** Appended `Agas=188`, `Dera Buranka=189`, `Sabina=190` and added regression test `every_deckable_card_has_unique_pca3_share_code`.
- **`Grendel` Hotfix (`Grendel.tres`, `BotSimState.gd`, `BotTurnPlanner.gd`, `BotAI.gd`):** Nerfed self-damage from `target.ap_cost` to **`2 + target.ap_cost`** after human `Grendel` decks went `7/7` (`100%` WR) in post-patch matches. Updated bot simulator, lethal-guard, and targeting penalties to match.
- **Human-Adapted Challenger Bots (`BotPresetDecks.gd`):** Benchmarked 3 human-adapted decks across 72 mirrored games vs the Top 6 Expert bots and promoted the two `70.8%` PtsWR winners to `BotPresetDecks.gd` (`23` curated presets total) and `TOP_WINRATE_RANDOM_PRESET_IDS`:
  - **`lp_frontline_tempo`** (`13-3-8`, `70.8%` PtsWR / `54.2%` WR) — adapted from `Freeze`'s proactive LP tempo/control list.
  - **`veda_burst_aggro`** (`17-7-0`, `70.8%` WR, avg `21.9` plies) — adapted from `vedaaa`'s R7 Veda aggro list.
  - Removed `lp_anti_meta_control` (`0-6` vs humans in live post-patch play) from `TOP_WINRATE_RANDOM_PRESET_IDS` (still selectable manually).
- **`Sabina` Rework (`Sabina.tres`, `BattleManager.gd`, `LocalMatchHost.gd`):** Trimmed `4/3 → 3/3`, gated `auto_play_on_draw` to `max_ap >= ap_cost` (`>= 3`), and moved `-3/-3` Emperor damage from `on_drawn` → `on_enter` so damage only fires when she actually enters the board.
- **Curated 6-Deck Expert/Intermediate Pool (`BotPresetDecks.gd`):** Pruned underperforming human-matchup decks (`lp_anti_meta_control`, `veda_sabina_robe`, `lp_sabina_control`, `veda_stall4robe_otk`) from the random pool and aligned `INTERMEDIATE_RANDOM_PRESET_IDS` + `TOP_WINRATE_RANDOM_PRESET_IDS` to 6 strong lists (`lp_frontline_tempo`, `lp_meta_control`, `lp_frog_anti_set`, `veda_burst_aggro`, `veda_grendel_tempo`, `veda_robe_control` — with only `lp_frontline_tempo` running `Sabina` on LP, `Alardi`/`Tawiskala` dropped from `lp_meta_control`, `Nisroch` dropped from `lp_frog_anti_set`, and `veda_grendel_tempo` trimmed to 1x `Grendel` + `Tunda`).
- **6-Deck Normal Archetype Pool (`BotPresetDecks.gd`):** Expanded `NORMAL_RANDOM_PRESET_IDS` to 3 LP + 3 Veda archetype decks (`Aggro`, `Tempo`, `Control`, no Neutral SSRs): `lp_normal_aggro`, `lp_normal` (Tempo w/ `Orphidon`, `Lucifer`, `Satan`), `lp_normal_control` (`Pipedream Reverb`, `Cursed Mirror`, `Lucifer`, `Satan`), `veda_normal_aggro` (`Jahi x2`, `Eratemu x2`, `Vajra x1`), `veda_normal` (Tempo w/ `Iron Body` + `Legba x2`, `Shiva`), and `veda_normal_control` (`Moksha`, `Prickly Robe`, `Kala`, `Pani`, `Shiva`).
- **`Jade Sphere` Buff (`Jade_Sphere.tres`):** Added `NEGATIVE_EFFECT_IMMUNE` to `innate_statuses` — equipped Emperor is now immune to negative status effects (including LP Curses) in addition to ignoring counterattacks.
- **`Diti` Nerf (`CardCatalog.gd`, `Diti.tres`):** Excluded `"Diti"` from `"RANDOM_VEDA_TAUNT_HERO"` so `Diti` can no longer self-chain into additional copies of `Diti`.
- **Invisibility Tooltip Clarity (`CardKeywordGlossary.gd`):** Clarified that Invisibility prevents targeting by *any* single-target spells or effects, including your own.
- **New Design Proposals Recorded (Brooding for Future Patches):**
  - *9-Cost LP Curse Finisher:* Distinct from 8-cost `Satan` (Demon flood + Emperor skill pair) and 7-cost `Lucifer`; needs self-sustain / immediate curse-payoff value so it isn't dead on Turn 9–10.
  - *Denial Lock Counterplay (`Dera Buranka` / `Agas`):* Consider mutual cancellation or mutual self-destruct when a second copy of the same denial lock enters the board, preventing one-sided lockouts when ahead on board.
  - *Curse Duration Extension Niche:* Dedicated LP card (or `Mammon` rework) extending Curse duration to 2 turns / carrying active Curses into the next turn.
  - *Taunt Scaling Watch-list (`Iron Body` 0 AP + `Legba` / `Best Defense`):* Monitor once Onmyodo and Ars Goetia speed up Turns 1–3.

---

## Onmyodo Faction Implementation & Effect Audit (`2026-12-28`)
- **Added All 58 Official Onmyodo `.tres` Cards (`Shared/CardResources/`):** 1 Emperor (`Emperor of Onmyodo`), 31 Collectible Heroes, 3 Artifacts (`Spirit Spear`, `Onikiri`, `Tengu Feathers`), 12 Spells, 3 Ploys (`Ceremony Ploy`, `Barren Bones`, `Soul Chariot`, `can_retaliate = false`, hidden ATK badge, 3-turn timer pill matching Artifacts), and 8 Tokens (`Yo Kotsu`, `Kouyouki`, `Umi-Yurei`, `Katakirauwa`, `Goriki Oni`, `Tamamo-no-Mae`, `Hiyo`, `Kitsunebi`) with matched board atlas regions (`OnmyodoUnitAtlas1/2`, `SpellAtlas1/2/3`, `ArtifactAtlas`, `PloyAtlas`), `OnmyodoSmallAtlas` deck strips, copied `Assets/CardFullArt/` portraits, and `Assets/UI/FullCard/Factions/faction_onmyodo.png` crest.
- **Wired Faction Support:** Added `"Emperor of Onmyodo"` to `DeckValidator.VALID_EMPEROR_IDS`, `DeckData.get_faction()`, `CardCatalog.get_faction_sort_rank()`, `FullCardView.FACTION_CREST_PATHS`, `BotMatchSetupOverlay.gd`, `CardRelatedLinks.gd`, and `CardShareRegistry.gd` (`191–240`).
- **Engine Enhancements & Bugs Fixed During Audit (58/58 Cards Fully Implemented):**
  - `ArtifactData.bonus_attacks_per_turn` + `EffectManager.equip_artifact()`/`remove_equipped_artifact()` (`Tengu Feathers`).
  - Artifact `ON_DEATH` execution in `EffectManager.handle_unit_lethal()` + `"on_death"` allowed on `ARTIFACT` in `CardScriptCompiler.gd` (`Onikiri`).
  - `ON_ENTER` bystander watcher broadcast in both `EffectManager.trigger_card_effects()` and `summon_unit_on_slot()` (`Yamauba`, `Ceremony Ploy`, `Soul Chariot`).
  - `SummonUnitAction` dynamic `adjacent_to_source`, `around_source`, `on_death_slot`, `randomize_slots`, `target_slot` (`Umibozu`, `Tenjokudari`, `Yao-Hu`, `Summoned Wrath`, `Psychic Bind`, `Ghost Curse`, `Momijigari`, `Emperor of Onmyodo`).
  - `RANDOM_ONMYODO_HERO` pool key + `pick_random_hero_by_cost()` in `CardCatalog.gd` (`Monster Ball`, `Yo Kotsu Offering`).
  - `grant_deathrattle` (`Ghost Curse`, freeing `death_slot` before `ON_DEATH` so each `Yo Kotsu` spawns right in its dying hero's slot), `copy_deathrattle` (`Kurozuka`), `destroy_and_move` (`Wanyudo`), multi-attacker `force_attack(attackers, target)` (`Nurarihyon`), and persistent per-player match-wide token buffs `_persistent_card_buffs` (`Hinoenma`).
  - `is_combat_damage` exposed in `EffectContext` / `DamageSystem` / `ScriptedEffectAction` (`Onihitokuchi`).
  - `select_empty_slot()` DSL primitive + empty-slot Emperor Skill targeting across `ClientEventHandler.gd`, `Server/BattleManager.gd`, `LocalMatchHost.gd`, and `CardSandbox.gd` (`Emperor of Onmyodo`).
  - Ploy 3-turn timer pill in `BaseCard.update_artifact_badge_visuals()` (via `get_artifact_sync_snapshot()["ploy_turns"]`), matching Artifacts; ATK badge hidden & `can_retaliate = false`.
  - Fixed `EffectManager.expire_temporary_stat_buffs()`, `attach_aura_entry()`, and `detach_aura_entry()` freed-instance cast crash when a unit with a temporary buff or aura is freed before turn end.
  - Fixed `CardSandbox.gd` SSR entrance check (`rarity == SSR`, was `>= 3` which falsely triggered on `NORMAL = 4`), added stat-buff `++` VFX on ATK/HP increase, and registered 3-turn Ploy timers on placement.
  - Fixed `CardScriptCompiler` `as (unit)` list-var bug, bystander `on_death` `buff(self)` bug, `ScriptedEffectAction.find_targeting_in_expr()` empty scope bug (`Aoandon`), and `Server/BattleManager.gd` post-spell `gain_ap` sync (`100 Evils`).
- **Verification:** `test_onmyodo_cards.gd` (`21/21 PASS`), `test_deck_system.gd` (`5/5 PASS`), `test_bot_ai.gd` (`81/81 PASS`).
