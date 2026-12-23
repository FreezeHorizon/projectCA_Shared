# 09 — Live Card Editor & Sandbox Guide

A practical user guide for creating, editing, saving, and playtesting custom cards in `CardSandbox/CardSandbox.tscn` (also accessible in-app via the **`?`** / **`? Help`** buttons).

### Folder Structure (`CardSandbox/`)
- `CardSandbox/CardSandbox.tscn` — Main sandbox scene (press **F6** to run standalone).
- `CardSandbox/CardSandbox.gd` — Core controller (card editor fields, board rules, combat, zoom, Emperor selectors, Board Undo).
- `CardSandbox/CardSandboxEffectBlocksUI.gd` — Visual Block Builder UI (`Effect` cards, drag-and-drop, compound `IF`, `SWITCH`, actions).
- `CardSandbox/CardSandboxAtlasPicker.gd` — Visual Atlas Region Picker popup & checkbox icon generator.
- `CardSandbox/CardSandboxHelpWindow.gd` — In-app 4-tab Help Window & guide copy.
- `CardSandbox/test_card_sandbox_ui.gd` — Headless UI & gameplay test suite.

---

## 1. Layout Overview (3 Responsive Panels)

The sandbox adapts automatically to any window size or aspect ratio (compact `800×600`, half-screen snaps, `1200×720`, `1920×1080`, ultrawide, and portrait windows): the 4×4 board centers and scales dynamically inside the center pane, keyword checkboxes adapt between 1–2 columns, and narrow portrait windows automatically stack the 3 panels vertically.

1. **Left Panel — Card Editor & Live Preview**
   - **Top Bar:** Fuzzy search (`FuzzySearch`), **New**, **Save `.tres`**, **Undo**, and **`?`** (in-app Help & Guide window).
   - **Card Preview:** Real-time visual card preview with auto-shrinking title/description text.
   - **Identity & Stats:** Card Name, Character Name *(flavor)*, read-only ID (`db_key` — auto-synced in real time from Card Name), Card Type (`EMPEROR`, `HERO`, `PLOY`, `ARTIFACT`, `SPELL`), Faction, **Rarity** (`BASIC`, `R`, `SR`, `SSR` — copy limits: Emperor 1, SSR 1, SR 2, R/B 3), **Token** flag (excludes token cards like `Curse_*` from decks), AP Cost, ATK, HP, `move_range`, `atk_range`, `atk/t` (attacks per turn), **Ploy Type** (`PLOY_UNIT`, `TRAP`, `SWITCH`, `SNARE` — visible on `PLOY` cards), **Can Retaliate** (`HERO`/`EMPEROR`), **Emperor Only Artifact** + **Artifact Duration** (`Permanent`, `End of Turn`, `Next Turn`, `Custom Turns` — visible on `ARTIFACT` cards), Atlas selection + **Pick Region...** visual sprite picker, and Description.
   - **Where Stats Are Saved:** All stats, art coordinates, description, `innate_statuses`, `card_script`, and compiled `effects` are saved together in `Shared/CardResources/<ID>.tres` (**Save** blocks saving if the active script has compile errors).
   - **Innate Keywords:** Toggleable traits/statuses the card spawns with (`Charge`, `Taunt`, `Sacred Shield`, `Invisibility`, `Untargetable`, `Ignore Retaliation`, `Can't Actively Attack`, `Crippled`, `Damage Immune`, `Curse Immune`, `Debuff Immune`, `Silenced`, `Sealed`, `Cannot Move`, and the 4 LP Curses: `Blindness`, `Grounded`, `Paralyzed`, `Slumber`).
   - **Effects:** Toggle between **Visual Blocks**, **Script Code**, or **Both** (full two-way sync: **112/112** base `.tres` cards decode cleanly into lossless Visual Blocks with **0** Custom Script fallbacks; Custom Script view remains available for advanced modded cards). Includes **Quick Insert** chips below the script editor (`subject`, `target`, `targets`, `allied_emperor`, `enemy_emperor`, `SACRED_SHIELD`, `TAUNT`, `SEALED`, `CANNOT_MOVE`, `on_face_up_entry`, `on_active_flip`, `on_passive_flip`, `remove_all_curses(`, `set_face_down(`, `flip_up(`, `peek(`, `gain_ap(`).

2. **Center Panel — 4×4 Live Sandbox Board & Toolbar**
   - **Side: P1 / P2** — Sets ownership for newly placed cards.
   - **Place Face Up** *(with `face_up.png` icon)* — Click an empty tile to summon the card Face-Up (routes through `effect_manager.resolve_card_entry_or_flip`, firing `on_face_up_entry`, `on_flip_up`, `on_enter`, and registering `PLOY_UNIT` 3-turn expiry), or click a unit to equip an Artifact (respecting `Emperor Only Artifact`). Emperors cannot be spawned directly (use the P1/P2 Emperor selectors in the right panel).
   - **Place Set Down** *(with `set.png` icon)* — Click an empty tile to place Face-Down (does **not** trigger `on_enter`).
   - **Move** — Click a unit, then a highlighted blue destination tile (respects `move_range` and `Grounded`/`Paralyzed`/`Slumber`/`Cannot Move`).
   - **Attack** — Click an attacker, then a highlighted red target (enforces `Taunt`, `atk_range`, retaliation, `on_retaliate`, `on_before_damaged`, `is_retaliation`, and `on_passive_flip` / `TRAP` auto-removal on combat reveal).
   - **Flip** *(with `flipped.png` icon)* — Flip any non-Emperor unit Face-Up (1 AP; blocked by `SEALED`; routes through `resolve_card_entry_or_flip` to fire `on_active_flip` / `on_flip_up` and auto-remove `SWITCH` Ploys) or Face-Down (clears temporary buffs & equipped artifact).
   - **Inspect** — Click any unit to display live stats, action flags (`attacks_remaining/base_attacks_per_turn`), Ploy subtype, `Revealed To` peek status, artifact layer, and active statuses in the right panel.
   - **Cast Spell** *(with spark icon)* **/ Zoom (`-` / `100%` / `+`):** Activates the active Spell card (valid targets highlight with animated pointers above occupied units), or zooms the board in/out (also supported via mouse scroll wheel).
   - **Status Badges on Board:** Active `SEALED` (`SEAL`), `CANNOT_MOVE` (`ROOT`), and face-down `revealed_to_players` (`PEEK`) display compact colored tags above the unit alongside status icon sprites.

3. **Right Panel — Turn Flow, Curse Queue, Emperors, AP & Combat Log**
   - Displays Active Turn, **Curse Queue** order, **P1 / P2 Emperor** selectors, editable P1/P2 AP & Max AP, **Emperor Skill** + **Reset Skill**, **Next Turn** (ticks temporary buffs & delayed turn blocks), **Reset Board**, **Undo Board** (step-by-step board state undo), **Reset Actions**, **Unit Inspector**, and copyable **Effect & Combat Log**.

---

## 2. Visual Block Builder

- **Header Controls:**
  - **`▾` / `▸`** collapses/expands an Effect block (or inner `IF` block) to a 1-line summary.
  - **`⠿` Drag Handle** (full floating card preview) or **`▲` / `▼`** reorders Effect blocks.
  - **`Delete`** removes the block.
- **WHEN & Timing:**
  - `WHEN` automatically filters to triggers valid for the selected **Card Type** (including `on_kill` and `on_ally_excess_damage`, with formatted `WATCH:` scopes such as `name="Demon"`).
  - `Timing` supports `Immediate`, `Next Turn Start`, `Next Turn End`, and `This Turn End`.
  - `Loop` supports `Once` or `While Alive` (`while self.is_alive and target.is_alive:`).
- **TARGET (`Team / Type / State` & `Where:`):**
  - Pick single (`select_one`, `random_one`, `self`, `allied_emperor`, `enemy_emperor`) or multi-target (`all`, `around`, `adjacent`, `select_n`, `random_n`) selectors, filtered by **Team**, **Type**, **State**, **Exclude Self / Exclude Emperor**, **`From:`** anchor (`Self (Source)` vs `Selected Target` for `adjacent`/`around`/`random_around`), and optional **`Where:`** predicate (`AP Cost <= N`, `Has Taunt`, `ATK <= Ally Emp ATK`, `ATK <= N`).
- **Compound `IF`, Nested `+ IF`, `+ Switch`, `+ Delayed`, and `ELSE`:**
  - Stack multiple conditions joined by **`AND` / `OR`**.
  - When a list target mode (`all`, `around`, `adjacent`) has `IF` conditions or a `target.*` `SWITCH`, the builder automatically wraps it in `for target in ...:`.
  - Click **`+ IF`** inside `DO` or `ELSE` to nest conditions visually (indented with a `↳` branch arrow), and use each action's target override (`Target / Self / Ally Emp / Enemy Emp / Attacker / Trigger Src / Selected / Rand Enemy Unit / Rand Enemy Hero`) to direct individual actions.
  - Click **`+ Switch`** inside `DO` or `ELSE` to insert a collapsible purple `SWITCH` (`match`) block branching on `Incoming Status` (on `on_status_applied` / `on_status_lost`), `Target Card Type`, or `Target Faction`, with filtered case dropdowns and an optional `DEFAULT (_)` branch.
  - Click **`+ Delayed`** inside `DO` or `ELSE` to nest a collapsible green delayed turn block (`Next Turn Start`, `Next Turn End`, `This Turn End`) alongside immediate actions.
  - Secondary action controls are always shown inline when relevant: **Dynamic Value formulas** (`self.*`, `target.*`, `attacker.*`, `allied_emperor.*`, `enemy_emperor.*`, `damage_taken`, `excess_damage`, `total_damage_dealt`, `removed_count`, `current_ap`, `max_ap`, zone counts `ally_hand_count`/`enemy_deck_count`/`ally_graveyard_count`/`ally_banish_count`/`empty_slots_count`, `count(...)` + base offset), **Duration** (`PERM`, `EOT`, `NEXT`), **Chance %**, **Summon Qty / Adj Emp**, **Copy Target / CostΔ**, **Draw Status filter**, **Redirect To**, **Force Attack Into**, **Refresh Move / Atk**, **Split Damage Curse Hit**, **Teleport Transfer**, and **Curse Times**.
  - Removing all actions cleanly emits `pass`.

---

## 3. Card Script Language & Guardrails

- See [08_Card_Script_Language.md](08_Card_Script_Language.md) for the full language specification.
- **Catalog Template Lookups:** `summon("Demon")`, `transform(target, "Demon")`, `equip_artifact(self, "Katar")`, and `teleport_random(self, leave_token="Demon", transfer_status=true)` automatically pull stats and effects from `Shared/CardResources/*.tres`. Timed damage reflection uses the non-artifact `REFLECT_DAMAGE` status (e.g., `Danava`: `apply_status(allied_emperor, REFLECT_DAMAGE, duration=UNTIL_NEXT_TURN)`).
- **Automatic Compiler Guardrails:**
  - Rejects triggers incompatible with the card's `CardType`.
  - Rejects impossible/dead rules (`self.is_injured` in `on_enter`, `self` in `on_activate`, `heal(self)` in `on_death`, `not target.is_alive` before any lethal action, `on_before_damaged` without `negate_damage()`, context-variable leaks, and reading member properties on a list without a `for` loop).

---

## 4. Key Status & Immunity Rules

- **Charge (`CHARGE`):** When played face-up or actively flipped face-up by the player (`PLAYER_CHOICE`), the unit can immediately perform an action (Move & Attack). Effect/combat reveals do not auto-trigger Charge.
- **Crippled (`CRIPPLED`):** Unit deals 0 damage from attacks, retaliation, and card effects (debuff — blocked by `Debuff Immune`, stripped by `Silence`).
- **Curse Immune (`CURSE_IMMUNE`):** Blocks the 4 LP Curses (`Blindness`, `Grounded`, `Paralyzed`, `Slumber`); still vulnerable to `Silence`.
- **Debuff Immune (`NEGATIVE_EFFECT_IMMUNE`):** Blocks all negative statuses (Curses + `Silence`).
- **Can't Actively Attack (`CANNOT_ATTACK`):** Cannot initiate attacks, still retaliates and obeys `force_attack`; negated by `Silence`.
- **Full Silence (`SILENCED`):** Turns a unit into a pure statstick — strips all keywords/statuses/buffs/debuffs, resets ranges to 1 and `can_retaliate = true`, clears passive damage auras, and suppresses all triggered & pre-damage effects *(Equipped Artifacts remain in the artifact slot)*.
