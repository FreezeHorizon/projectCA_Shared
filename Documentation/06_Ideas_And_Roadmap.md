# 06 — Ideas, Design Notes & Roadmap

Living document for active roadmap goals, current architecture notes, and open design backlog.

> Completed patch logs (`v0.1.0-dev.23`–`dev.36`), old playtest fix passes, and historical bot-training telemetry are preserved in [ARCHIVE_CHANGELOG.md](ARCHIVE_CHANGELOG.md) *(archive only — do not read unless explicitly requested)*.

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

- **Goal:** Build, preview, and test custom faction & Neutral cards immediately without launching 1 Server + 2 Client instances every time.
- **Features:**
  - Pick or assemble `CardData` (Trigger + Condition + TargetSelector + ValueProvider + Action) and edit Card Script DSL live.
  - Live Card visual preview using Godot 4.8 `Label` / `RichTextLabel` auto-shrink for long names/effect descriptions, and `FuzzySearch` for browsing cards.
  - Local 4x4 sandbox board with dummy ally/enemy units & Emperors to test Battlecry, Flip/Ambush, Deathrattle, Artifacts, Spells, Ploys, VFX, and End-Turn triggers.
  - Optional Godot 4.8 `EditorDock` (`add_dock()`) integration later.

---

## 3. Faction Mechanics Notes

- **Lost Paradise (Status Queue):**
  - Player configures an ordered queue of 4 negative statuses in the Deck Editor (`Blindness`, `Grounded`, `Paralyzed`, `Slumber`).
  - Both players see the *current* active status icon/badge and must remember the remaining order. Applying a status advances the queue index.
  - Dedicated Emperor Skill UI button beside `PlayerHand` displaying the chosen Emperor texture.
- **Veda's Deities:**
  - Self-damage & injured-unit scaling (`MISSING_HP`, `COUNT_INJURED`), `SacredShield`, `Taunt`, damage redirection (`Preta`, `Bali`), `Artifact` HP shield layers, and Emperor transformation (`Asura` -> `King Ashura`).
- **Onmyodo:**
  - Summon/token swarms (`Yo Kotsu`, `Hinoenma` match-wide token buffs), empty-slot Emperor Skill summoning, Deathrattle granting/copying (`Ghost Curse`, `Kurozuka`), and 3-turn timed Ploys (`Ceremony Ploy`, `Barren Bones`, `Soul Chariot`).

---

## 4. VPS, Multiplayer & Telemetry Architecture

- **Transport & Hosting:** `WebSocketMultiplayerPeer` (`ws://` local/LAN, `wss://` via Cloudflare Named Tunnel `projectca-cli` on `projectca.dpdns.org`) with 1 headless Godot process per match room spawned dynamically by `ServerMain.gd` (PvP rooms + authoritative Server BOT rooms).
- **Telemetry & Diagnostics:** OpenTelemetry-style `schema_version: 2` keyframe + `state_delta` JSON match logs (`bot_match_logs/`, `pvp_match_logs/`) via `MatchTelemetryRecorder.gd`, and chunked client bug/error diagnostic uploads (`client_logs/`) via `ClientLogCollector.gd`.
- **High-Concurrency Future Option:** If single-process-per-room ever becomes a bottleneck, refactor `ConnectionManager`, `NetworkInterface`, and `BattleManager` into instanced `MatchRoom` subtrees with per-room `SceneMultiplayer`.

---

## 5. Known Technical Debt / Cleanup Backlog (Low Risk, Do Later)

- Refresh 9 stale legacy assertions in `test_effect_system.gd`, `test_lost_paradise_cards.gd`, and `test_veda_cards.gd` that still check pre-buff/pre-change specs (`Pani` 5 HP, `Hariti`, `Danava`, `Prickly Robe` combat-only trigger, `Pipedream Reverb`, and custom-script `.tres` checks).
- Remove/archive legacy unused scripts: `Server/Script_GameBoard/{Deck,EnemyDeck}.gd`, `Server/ServerDeck.gd`, `ClientMain.gd`, `Tools/CardResourceMaker.gd`, `Tools/CardResource.tres`, `units/*.tres` (once `CardData` `.tres` pipeline replaces `CardDatabase.gd`).
- Fix `CardDatabase.gd` unused `atlas_path` typos (`ArsGoetiaUnitAtlas.tres`, `Neutral2UnitAtlas.tres`, `PharoahUnitAtlas.tres`, `SkinListAtlasMenu.tres`, `SpellAtlas1.tres`).
- Fix `BaseCard._die()` `emit_signal("died")` argument count, `CardManager._ready()` missing `left_mouse_button_clicked()` handler, `CardSelectionManager` calling `precompute_unit_options()` instead of `_calculate_options_for_unit()`, `ConnectionManager.disconnect_from_game()` full state reset, and `ConnectionManager._on_mp_api_connection_failed()` `get_tree().multiplayer_peer` line.
- Align `.gitmodules` casing (`ProjectCA_Shared` vs `projectCA_Shared`) if cloning on case-sensitive Linux CI.

---

## 6. AI Opponent, MCTS / Trained Models & Sustainable Bot Roadmap

- **GDExtension Decision (For Now):** **Stay in pure GDScript** for `CardScriptCompiler` and the gameplay rules engine (`CardScriptCompiler.compile()` ~`0.845 ms`/card). Only revisit C++ / Rust GDExtension if high-throughput headless simulation (1,000+ games/sec) is needed for heavy ISMCTS or RL self-play.
- **Current Tier 1/2 Bot Architecture (`Shared/Bot/`):**
  - 4 difficulty tiers (`Easy`, `Normal`, `Intermediate`, `Expert`) across `BotAI.gd`, `BotSimState.gd`, `BotTurnPlanner.gd` (1-turn Beam Search + 1-ply opponent reply lookahead for `Expert`), `BotMatchupAdvisor.gd`, `BotPolicyProfiles.gd`, and `BotPresetDecks.gd`.
  - Runs authoritatively in Server BOT rooms (`Server/ServerBotController.gd`) or offline via `LocalMatchHost.gd`.
- **Sustainable Bot AI Architecture (Active Proposal for Onmyodo & Future Factions):**
  1. **Card-driven generic evaluator** deriving threat/value scores from `CardData` stats + `card_script` tags (reserving hardcoded rules only for unique combo engines like `Prickly Robe` or `Ereshkigal`).
  2. **Automated major-patch-only gauntlet** (run on new factions / sweeping balance patches, not minor hotfixes).
  3. **Compact curated roster + human-replay deck harvesting** (2–3 iconic decks per faction per tier, pulling winning human PvP/Bot decks from server telemetry logs).
- **Phase 3 (Future) — Belief-Sampled ISMCTS:** Multi-ply Information Set MCTS sampling opponent hidden hand & face-down Set cards from `Opponent Faction + Neutral` + AP clues over `BotSimState`.
- **Tier 3 (Post-Beta) — Trained Policy/Value Model or Dev LLM Playtester:** Small local neural net (ONNX / AlphaZero-lite) once card pools stabilize, plus optional dev-only LLM balance playtester.

---

## 7. Range Keyword Naming Ideas (Move Range > 1 & Attack Range > 1)

- **Move Range > 1 (e.g., 2-tile movers & Shuten-doji's 3-tile move):** Parametric **`Haste X`** (`Haste 2`, `Haste 3`) — or **`Stride X`** / **`Swift X`** if `Haste` is ever reserved for "attack on entry".
- **Attack Range > 1 (e.g., 2-tile & 3-tile ranged units):** Parametric **`Reach X`**, **`Range X`**, **`Ranged X`**, or **`Longshot X`** (`Reach 2`, `Reach 3`).

---

## 8. Wiki Mechanics Implementation Timeline (Full 9-Tab Gap Audit)

Audited all 9 tabs of the original game wiki (`BasicRule`, `LP`, `AG`, `VD`, `OM`, `SZ`, `CC`, `PC`, `NF`). All 8 faction reference descriptions (including all 52 **Pharaoh's Curse** cards) are saved under `Shared/CardDescriptions/WikiReference/`.

### Milestone A — Core Rules & Ploy/Flip Completeness (`BasicRule` + `AG` + `NF`) *(Done)*
- [x] `ON_FACE_UP_ENTRY`, `ON_ACTIVE_FLIP`, `ON_PASSIVE_FLIP`, Trap/Switch lifecycle, 3-turn timed Ploys, face-down `Deathrattle`, `SEALED`, `peek()`, multi-attack `attacks_remaining`, and `CANNOT_MOVE`.

### Milestone B — Hand, Deck, Banish & AP Runtime (All Factions) *(Done — `ZoneManager`)*
- [x] `ZoneManager` (`draw`, `add_to_hand`, `add_to_deck`, `summon_from_deck`, `reduce_next_spell_cost`, `gain_ap`, `discard`), bounce-to-hand (`ON_RETURN_TO_HAND`), `ON_DRAWN`, and Banish zone (`ON_BANISHED`, `recall_from_banish`).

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

1. **Opponent-Turn Interaction / Bluffing Tension:**
   - **Reserve AP (AP Banking, cap 2):** Up to 2 unspent AP carries over into your next turn (spendable on Flips, Spells, or Emperor Skills).
   - **Single-Step Reaction Flip (Optional):** Allow 1 immediate counter-flip (`Trap`/`Ambush` or `Quick` Spells) when the opponent declares an attack on your Emperor or key unit.
2. **Tile Objective Value:** **Center Sanctum (`B2, B3, C2, C3`)** or **1–2 Rotating Leyline Tiles** giving a simple visible bonus (e.g., `+1 ATK` attacking from Center, or holding 2+ Center tiles at turn end grants `+1 Reserve AP` / `+1 Shield`).
3. **Grid Geometry & Flanking:** **Flank / Surround Bonus** — attacking a unit that already has another allied unit orthogonally adjacent deals `+1` bonus damage (or ignores retaliation).
4. **Emperor Ascension (1-Time Threshold):** Visible threshold counter per Emperor (e.g., LP: apply 4 Curses -> Emperor Skill also deals 1 damage; Veda: equip 3 Artifacts -> Katar upgrades to `2/1`; Pharaoh: trigger 3 Snares -> Spike Snare deals 3).

---

## 10. Open UI/UX, Cosmetics & Card Design Backlog

### Remaining Live Battle UI/UX Polish
- [ ] **Card Inspection & Keyword Tooltip Panel (Hover / Hold):** Dark translucent panel around hovered/held cards with ATK/HP, effect text, `Buff effect:` strip, and auto-appended keyword glossary box only when keywords are present.
- [ ] **Emperor Skill Button + Shared Drag-to-Target Pointer:** Unified `SpellCastVisuals` curved targeting pointer + `"Drag to select a target"` prompt.
- [ ] **Turn History Timeline Polish:** Numbered turn badges, action icons, and mini 4×4 grid movement highlights.
- [ ] **Server Rejection Error Codes (Localization Follow-Up):** Currently the Client maps known English server rejection strings to localization keys in `LocalizationManager.translate_server_error()`. In a future Server pass, migrate server rejection RPCs to send structured error codes + arguments (e.g., `ERR_NOT_ENOUGH_AP`, `{"cost": 3}`) instead of raw English strings.

### Cosmetics, Skins & Lore Showcase (Future)
- **Emperor & Card Skin Selector:** Dedicated **Skins** screen with faction icon strip, full-body live skin preview, and selectable skins saved per profile (`user://player_profile.cfg` + deck metadata), synced purely as visual skin IDs.
- **Full-Card Lore Speech Bubble:** Wire extracted English character lore (`scratch/*_en.json`) into `CardData` / `CardLoreCatalog` so `LoreButton` on `FullCardView` opens a translucent purple speech bubble.

### Open Card & Balance Design Proposals
- **0-Cost / Low-Cost Neutral Draw:** Consider a `0 AP 0/1` (or `1 AP`) utility unit that draws 1 card on hitting the enemy Emperor, alongside `Fene` and `Inguma`.
- **Board-State Toggle & Peek-at-Set Neutrals:** Rework a dead high-cost vanilla (e.g. `Sri`) into a Face-Up <-> Set board toggle, and a dead 2–3 AP vanilla into a continuous Peek-at-enemy-Set-cards hero (plus `Kukulkan` cleave-reveal).
- **Additional Neutral Candidates for Future Passes:** `Koshchei` (revives unless killed at exact HP), `Bride Ereshkigal` (swap both Emperors' HP), `Costume Jarri` (whenever allied hero dies, shuffle copy into deck), `Nis-Y-Kuwe` (8-cost board flip-state toggle), `Kairos` (tutor a copy from deck), and `Jehu` rework.
- **9-Cost LP Curse Finisher:** Distinct from 8-cost `Satan` and 7-cost `Lucifer`; needs self-sustain / immediate curse-payoff value so it isn't dead on Turn 9–10.
- **Denial Lock Counterplay (`Dera Buranka` / `Agas`):** Consider mutual cancellation or mutual self-destruct when a second copy of the same denial lock enters the board.
- **Curse Duration Extension Niche:** Dedicated LP card (or `Mammon` rework) extending Curse duration to 2 turns / carrying active Curses into the next turn.
- **Taunt Scaling Watch-list (`Iron Body` 0 AP + `Legba` / `Best Defense`):** Monitor once Onmyodo and Ars Goetia speed up Turns 1–3.
- **Vala Additive Dodge Stacking (`Vala.tres`, `DamageSystem.gd`):** Updated `get_dodge_aura_chance()` so multiple active face-up `Vala` units stack additively (clamped at `100%`, so 2 Valas = 100% dodge on allied Emperor against all damage sources including combat, pings, spells, AoE, and self-damage). Card text updated to `"Your emperor gains a 50% chance to dodge damage. This effect stacks."`
- **Shiva Buff Variants Proposal (A vs B — Not Live Yet):** Keep live `Shiva.tres` unchanged until `[BOT]` benchmarks Control vs Version A vs Version B sequentially using `Shared/Effects/Variants/ShivaVariants.gd`:
  - **Control (Live):** `on_before_damaged` negates combat attacks from face-up units with `ATK < self.atk` (pings, spells, AoEs, and instant-destroy still hit).
  - **Version A (Damage-Only):** Uses generic `StatusType.HIGH_ATK_COMBAT_ONLY` — only combat attacks from face-up units with `ATK >= self.atk` can deal damage (blocks pings, spells, AoEs, face-down attacks, and weak `< ATK` attacks). Instant-destroy effects still remove it.
  - **Version B (Damage + Destroy Immunity):** Uses generic `StatusType.HIGH_ATK_COMBAT_ONLY` + `StatusType.DESTROY_IMMUNE` — same combat-only `ATK >= self.atk` damage filter, plus blocks non-combat instant-destroy / removal effects (`DestroyAction`). Both statuses are generic/composable for future cards and stripped by Silence / flip-down.

### Bot AI Overnight Benchmark Throughput Baseline (Sprint 14, 2026-12-31)
- **Measured Expert `4.0` throughput (4 headless Godot workers, 8-core / 7.8 GB host):** `~0.38–0.40 matches/sec` combined (`~0.09–0.10 m/s` per worker, `~1,400 games/hr`, `~110–175 MB RAM/worker`, zero leaks).
- **6-hour overnight capacity:** **`~8,000–8,400` Expert `4.0` matches** (do not under-size future runs to 4.5k).
- **Recommended next overnight sizing:** `36g/candidate` open-pool evolution (`4–5` gens, `6` children/gen), `48–60g/side` dual-round confirmation gate, and `96–120g/deck` 18-deck Expert gauntlet calibration.
- **Sprint 14 bot parity gaps spotted:** `Double-Edged Sword`, `Cherufe`, `Simbacher`, and `Etemmu` have no dedicated `BotAI.gd` / `BotSimState.gd` handling yet (generic `BotCardTagger` fallback only); `Citipati` is sim-only.
