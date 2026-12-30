# 07 — Resource-Based Effect System (`Shared/Effects/`)

This document covers the Phase 1 Step 1 "Lego Brick" Effect System, modular Resource classes, runtime systems, and headless unit tests.

---

## 1. Architecture Overview

- **`BaseCard` stays unified** (`card_data: CardData` + `equipped_artifact: ArtifactData` + `initialize_from_card_data()`).
- **Template vs. Match Instance Isolation:** `CardData.clone_for_match()` and `ArtifactData.clone_for_match()` use `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` so runtime stat/artifact modifications never mutate `.tres` templates.
- **Dynamic Board Queries:** `BoardTargetSelector` queries `EffectContext.get_all_board_units()` (`game_board.board_slots`) and computes distances dynamically without hardcoding `0..3` grid bounds.

---

## 2. Enums Added to `Shared/CardManager/GameConstants.gd`

- `PloySubtype`: `NONE`, `PLOY_UNIT`, `TRAP`, `SWITCH`, `SNARE`
- `EffectTrigger`: `NONE`, `ON_ENTER`, `ON_FLIP_UP`, `ON_ATTACK`, `ON_DAMAGED`, `ON_DEATH`, `ON_START_TURN`, `ON_END_TURN`, `ON_EQUIP`, `ON_STATUS_APPLIED`, `ON_STATUS_LOST`, `ON_ACTIVATE`, `ON_SLOT_OCCUPIED`, `CONTINUOUS`, `PLAYER_ACTIVATION`, `ON_BEFORE_DAMAGED`, `ON_RETALIATE`, `ON_FACE_UP_ENTRY`, `ON_ACTIVE_FLIP`, `ON_PASSIVE_FLIP`, `ON_DRAWN`, `ON_RETURN_TO_HAND`, `ON_BANISHED`, `ON_ATTACKED`, `ON_KILL`, `ON_ALLY_EXCESS_DAMAGE`, `ON_MOVE`
- `EffectDuration`: `PERMANENT = -1`, `UNTIL_END_OF_TURN = 0`, `UNTIL_NEXT_TURN = 1`, `CUSTOM_TURNS = 2` (Ploys & Artifacts default `custom_turns = 3`)
- `StatusType`: `NONE`, `BLINDNESS`, `GROUNDED`, `PARALYZED`, `SLUMBER`, `TAUNT`, `SACRED_SHIELD`, `INVISIBILITY`, `UNTARGETABLE`, `DAMAGE_IMMUNITY`, `IGNORE_RETALIATION`, `NEGATIVE_EFFECT_IMMUNE`, `BONUS_MOVE_RANGE`, `BONUS_ATTACK_RANGE`, `SILENCED`, `CANNOT_ATTACK`, `CURSE_IMMUNE`, `CHARGE`, `CRIPPLED`, `SEALED`, `CANNOT_MOVE`, `NO_DEATHRATTLE_KILL`, `IGNORE_TAUNT`, `IGNORE_SACRED_SHIELD`, `IGNORE_INVISIBILITY`, `REFLECT_DAMAGE`
- `TargetTeam`: `ANY`, `ALLY`, `ENEMY`, `SELF`
- `TargetType`: `ANY_UNIT`, `HERO`, `EMPEROR`, `PLOY`, `SELF`
- `TargetState`: `ANY`, `FACE_UP`, `FACE_DOWN`, `INJURED`, `HAS_NEGATIVE_STATUS`, `NO_NEGATIVE_STATUS`, `HAS_STATUS`
- `TargetSelection`: `SELF`, `SELECTED`, `RANDOM`, `ALL`, `TRIGGER_SOURCE`, `ADJACENT`, `AROUND_1_TILE`
- `ValueSource`: `FIXED`, `MISSING_HP`, `COUNT_INJURED`, `COUNT_STATUS`, `TARGET_ATK`, `TARGET_HP`, `SOURCE_HP`, `EMPEROR_ATK`, `DAMAGE_TAKEN`
- `StatOp`: `ADD`, `SUBTRACT`, `SET`

---

## 3. Resource "Lego Bricks" (`Shared/Effects/Resources/`)

### Core Containers
- **`CardData.gd`** (`@tool class_name CardData extends Resource`):
  - Exports: `id`, `display_name`, `character_name`, `card_type`, `ploy_subtype`, `faction`, `ap_cost`, `attack`, `health`, `move_range`, `attack_range`, `can_retaliate`, `atlas_path`, `atlas_region` (mini card), `small_atlas_path`, `small_atlas_region`, `small_atlas_margin` (small deck-list card), `full_art_path` (full-body vertical card), `description`, `innate_statuses: Array[GameConstants.StatusType]`, `effects: Array[CardEffect]`, `artifact_data: ArtifactData`, plus `@export_tool_button("Validate Card")` (`validate_card_button`).
  - Methods: `validate_schema()`, `clone_for_match()`, `to_legacy_dict()`.
- **`ArtifactData.gd`** (`class_name ArtifactData extends Resource`):
  - Exports: `artifact_name`, `bonus_attack`, `bonus_health`, `duration_mode` (default `CUSTOM_TURNS`), `custom_turns = 3`, `allowed_target_type`, `effects: Array[CardEffect]`.
  - Methods: `get_effective_duration()`, `clone_for_match()`.
- **`CardEffect.gd`** (`class_name CardEffect extends Resource`):
  - Exports: `effect_name`, `trigger`, `requires_face_up`, `uses_attack_action`, `duration_mode`, `custom_turns`, `conditions: Array[EffectCondition]`, `target_selector: TargetSelector`, `actions: Array[EffectAction]`.

### `@abstract` Base Bricks
- **`TargetSelector.gd`** (`@abstract class_name TargetSelector extends Resource`):
  - `@export var selection_mode: GameConstants.TargetSelection`
  - `@abstract func get_candidates(effect_context: EffectContext) -> Array`
  - `resolve_targets(effect_context)` / `requires_player_selection()`
- **`EffectCondition.gd`** (`@abstract class_name EffectCondition extends Resource`):
  - `@abstract func is_met(effect_context: EffectContext, target: Variant = null) -> bool`
- **`ValueProvider.gd`** (`@abstract class_name ValueProvider extends Resource`):
  - `@abstract func get_value(effect_context: EffectContext, target: Variant = null) -> int`
- **`EffectAction.gd`** (`@abstract class_name EffectAction extends Resource`):
  - `@abstract func execute(effect_context: EffectContext, targets: Array) -> void`

### Concrete Bricks
- **Selectors (`Selectors/`):** `BoardTargetSelector` (`team`, `target_type`, `state_filter`, `required_status`, `exclude_self`, `is_targeted_spell_or_skill`, `max_range`, `include_diagonals`).
- **Conditions (`Conditions/`):** `ConditionInjured`, `ConditionHasStatus`, `ConditionEmperorHp`, `ConditionStatCompare`.
- **Values (`Values/`):** `FixedValue`, `DynamicValue`, `ConditionalValue`.
- **Actions (`Actions/`):** `DamageAction`, `HealAction`, `ModifyStatsAction`, `ApplyStatusAction` (supports `use_lp_queue` / `advance_lp_queue`), `RemoveStatusAction`, `EquipArtifactAction`, `ConditionalAction`, `DestroyAction`, `SwapStatsAction`, `SummonUnitAction`, `TransformCardAction`, `ForceAttackAction`, `RefreshActionsAction`, `ReplayEffectAction`.

---

## 4. Runtime Systems (`Shared/Effects/Systems/`)

- **`EffectContext.gd`** (`RefCounted`): Holds references to `game_board`, `card_manager`, `effect_manager`, `damage_system`, `status_system`, `source_card`, `owner_player_id`, `selected_target`, `selected_targets`, `trigger`, `trigger_unit`, `attacker`, `damage_amount`, `status_applied`, `extra_units`; provides `get_all_board_units()`, `get_all_board_slots()`, `get_emperor_for_player()`, `get_manhattan_distance()`, and `get_chebyshev_distance()`.
- **`DamageEvent.gd`** (`RefCounted`): Mutable damage payload tracking `prevented`, `prevent_reason`, `redirected_to`, `absorbed_by_artifact`, `hp_damage_dealt`, `excess_damage`, `target_died`, and `woke_from_sleep`.
- **`StatusSystem.gd`** (`RefCounted`): Tracks `_unit_statuses` with duration ticking (`tick_turn_start`, `tick_turn_end`), `NEGATIVE_EFFECT_IMMUNE`, `SLUMBER` wake-on-damage, `clear_temporary_on_flip_down()`, Lost Paradise's 4-status queue (`set_lp_queue`, `peek_lp_queue`, `advance_lp_queue`), and rule queries (`can_unit_move`, `can_unit_attack`, `can_use_emperor_skill`, `is_spell_targetable`, `is_attack_targetable`).
- **`DamageSystem.gd`** (`RefCounted`): Unified damage middleware pipeline (`DAMAGE_IMMUNITY` → Continuous Dodge Auras (`_dodge_auras`, isolated from turn-based `DAMAGE_IMMUNITY`) → `SACRED_SHIELD` → `ON_BEFORE_DAMAGED` → Redirection → `ArtifactData.bonus_health` absorption → HP application with min-HP clamp → Wake `SLUMBER` → Post-damage, excess-damage, kill, and lethal callbacks).
- **`EffectManager.gd`** (`RefCounted`): Event-driven FIFO `_effect_queue` (capped at `MAX_QUEUE_DEPTH = 32`), `active_turn_player_id` tracking, continuous aura reconciliation (`refresh_continuous_auras()`, auto-attaching/detaching stat buffs, statuses, dodge auras, and cost auras like `Orphidon` via `get_effective_card_cost()`), bystander watcher dispatch (`enqueue_bystander_effects()` for `ON_DAMAGED`, `ON_STATUS_APPLIED`, `ON_STATUS_LOST`, `ON_ALLY_EXCESS_DAMAGE`, `ON_FACE_UP_ENTRY` for `Culsu`, and `ON_DEATH` for `Citipati`), combat & movement hooks (`notify_unit_attacked()`, `notify_unit_killed()`, `notify_excess_damage()`, `notify_unit_retaliated()`, `notify_unit_moved()` for `Cain`), per-hit split-damage relay (`split_damage_step_handler` / `notify_split_damage_step()` for `Dullahan`/`Diwe`/`Purge`), `extend_artifact_duration()` (`Randa`), `remove_deathrattle()` (`Chonchon`), `swap_unit_teams()` (`Sappo Feruso`), `move_unit_random_step()` (`Jehu`), `NO_DEATHRATTLE_KILL` killer suppression (`Kalma`), `equip_artifact()`, `remove_equipped_artifact()`, `tick_artifact_durations()`, `on_flip_down()`, whiff-safe `needs_target_selection()` & script-first targeting queries (supporting `FACE_DOWN`, `where=`, and `exclude(EMPEROR)`), `trigger_card_effects()`, `trigger_spell_activation()`, `handle_unit_lethal()`, `on_turn_start()`, `on_turn_end()`.
- **`CardCatalog.gd`** (`RefCounted`): Loads, saves, and seeds `CardData` `.tres` resources under `Shared/CardResources/` (including Veda's Deities, Lost Paradise, and 84 Neutral faction cards), and resolves non-token random generation pools (`RANDOM_TAUNT_HERO`, `RANDOM_ARTIFACT`, `LP_SPELL`, `VEDA_SPELL`, `RANDOM_HERO`, `RANDOM_SPELL`, `RANDOM_PLOY`) via `pick_random_card_for_pool()` for `ZoneManager.add_card_to_hand()` / `add_card_to_deck()`.

---

## 5. Official 5-Rule Effect Resolution Spec

All gameplay resolution across `EffectManager.gd`, `DamageSystem.gd`, `ScriptedEffectAction.gd`, `DamageAction.gd`, `DestroyAction.gd`, `HealAction.gd`, and `BattleManager.gd` enforces these five locked-in rules:

1. **Between-Hop Death Checks (`Naruto` / `Pipe Dream`):** Multi-hop spells and loops (`while`, `repeat`, `for`, and sequential `split_damage`) resolve pending deaths (`resolve_pending_lethals()`) and Deathrattles (`flush_pending_triggers()`) *between* hops so subsequent hops can target freshly spawned tokens (e.g., `Yō Kotsu` spawned on a death slot).
2. **Atomic Multi-Death Tick + Individual Queued Triggers (`Wrath of God` / `Jarri` / Combat Trades / End-of-Turn):** Depth-counted `begin_atomic_tick()` / `end_atomic_tick()` wraps AoE damage (`exec_damage`, `DamageAction`), multi-target destroys (`DestroyAction`), simultaneous combat trades (`BattleManager.execute_attack`), and End-of-Turn batches (`on_turn_end`). All damage in a tick applies first → all `<= 0 HP` units in that tick are marked dead and removed from their slots together (so a dying watcher cannot trigger during the tick it dies in) → living death watchers like `Jarri` queue **one separate `-1` trigger per death** (`-1, -1, -1`, never merged `-3`), preserving `SacredShield`, `Tear`, and dual-`Jarri` math.
3. **Instant Emperor Lethal (`<= 0 HP` = Dead):** If an Emperor reaches `<= 0 HP` at *any* line of a multi-line effect, they immediately die (`has_lethal_emperor()` aborts `ScriptedEffectAction.execute_block()`, `EffectManager.execute_single_effect()`, and `flush_pending_triggers()`, and dead units cannot be healed). No subsequent heal line in the same card can save them.
4. **Simultaneous Double-Emperor Lethal = Draw:** When both Emperors reach `<= 0 HP` in the same atomic action/tick (AoE or simultaneous combat trade), both fallen player IDs are recorded before halting resolution, and `EffectManager.get_match_outcome()` / `BattleManager.check_for_game_over()` always resolves the match as a **Draw (`0`)**.
5. **Deterministic Trigger Order:** All simultaneous deaths, Deathrattles, bystander watchers (`enqueue_bystander_effects()`), and turn start/end triggers sort units via `EffectManager.get_sorted_units_for_triggers()` in **Active Player First → Board Slot Order** (top-to-bottom `y`, left-to-right `x`, queried dynamically from `slot.data.grid_position` / `last_known_grid_position`).

---

## 6. Headless Unit Tests (`Shared/Tests/`)

- Run via:
  ```powershell
  Godot_v4.8-stable_mono_win64_console.exe --headless --path "<project_root>" --script res://Shared/Tests/test_effect_system.gd
  Godot_v4.8-stable_mono_win64_console.exe --headless --path "<project_root>" --script res://Shared/Tests/test_neutral_cards.gd
  Godot_v4.8-stable_mono_win64_console.exe --headless --path "<project_root>" --script res://Shared/Tests/test_veda_cards.gd
  Godot_v4.8-stable_mono_win64_console.exe --headless --path "<project_root>" --script res://Shared/Tests/test_lost_paradise_cards.gd
  ```
- Covers `test_effect_system.gd` (24 suites including zero-custom-script Visual Block round-trip verification across all `.tres` cards), `test_neutral_cards.gd` (9 suites verifying all 84 Neutral `.tres` cards plus sequential split-damage bounces, `Etemmu` distance scaling, face-down targeting, `Zu` defense bypasses, `Kalma`/`Chonchon` Deathrattle denial, `Culsu`/`Citipati`/`Orphidon`, `Otso`/`Cain`/`Jehu`/`Sappo Feruso`, and `Mahr`/`Randa`/`Waillepen`/`Erzulie Dantor`/`Heros`/`Ereshkigal`/`Puadotaci`), `test_veda_cards.gd` (3 suites, 51 cards), `test_lost_paradise_cards.gd` (4 suites, 57 cards), and `test_onmyodo_cards.gd` (17 suites verifying all 55 non-Ploy Onmyodo `.tres` cards, artifact `on_death` & `bonus_attacks_per_turn`, `on_enter` bystander watchers, `summon`/`duplicate` `adjacent`/`around`/`random` slot placement, `is_combat_damage` post-combat triggers, `RANDOM_ONMYODO_HERO` pool transforms, `Naruto` kill-chain loops, and Onmyodo deck validation).
