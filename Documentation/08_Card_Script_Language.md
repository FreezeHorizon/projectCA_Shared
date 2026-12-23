# 08 — Card Script Language Specification

Python/GDScript-like DSL for ProjectCA card abilities. Compiles strictly into `CardData` / `CardEffect` Resources (`Shared/Effects/`) with line-accurate error reporting, and decompiles back to readable text.

---

## 1. Structure of a Card Script

A card script consists of an optional `innate:` block and one or more **event blocks** (`on_<event>(<scope>):` or explicit `on_<event>(<watch_filters>) as (<var1>, <var2>):`):

Example with explicit event bindings (zero hidden variables):
```python
on_status_lost(ALLY, HERO, FACE_UP) as (unit, status):
    if status == SACRED_SHIELD:
        refresh_actions(unit, move=true, attack=true)
```

```python
innate:
    keywords = [TAUNT, NEGATIVE_EFFECT_IMMUNE]
    move_range = 2
    can_retaliate = false

on_enter(self):
    target = select_one(ENEMY, HERO, FACE_UP)
    if allied_emperor.is_injured:
        damage(target, 2)
    else:
        damage(target, 1)
```

- **Indentation:** 4 spaces (or consistent spaces/tabs) defines blocks.
- **Comments:** `# ...` or `// ...` until end of line.
- **No semicolons required.**

---

## 2. `innate:` Block

Supported properties:
- `keywords = [TAUNT, SACRED_SHIELD, INVISIBILITY, UNTARGETABLE, IGNORE_RETALIATION, DAMAGE_IMMUNITY, NEGATIVE_EFFECT_IMMUNE, CURSE_IMMUNE, CHARGE, CANNOT_ATTACK, NO_DEATHRATTLE_KILL, IGNORE_TAUNT, IGNORE_SACRED_SHIELD, IGNORE_INVISIBILITY, REFLECT_DAMAGE]`
- `move_range = <int>`
- `attack_range = <int>`
- `can_retaliate = true | false`
- `attacks_per_turn = <int>` (minimum 1; persisted to `CardData.attacks_per_turn` for effects like *attack twice*)
- `emperor_only = true | false` (persisted to `CardData.emperor_only` for Veda Artifacts such as `Vajra`, `Jade Sphere`, `Kaumodaki`, `Mystical Bell`, `Prickly Robe`)

---

## 3. Event Headers (Triggers & Scopes)

| Header | Maps to `EffectTrigger` | Meaning |
| :--- | :--- | :--- |
| `on_enter(self):` | `ON_ENTER` | Battlecry (placed face-up from hand OR active player flip) |
| `on_face_up_entry(self):` | `ON_FACE_UP_ENTRY` | Face-up Entry ONLY (placed face-up from hand; does not fire when flipped later) |
| `on_active_flip(self):` | `ON_ACTIVE_FLIP` | Ambush / Switch (active player flip ONLY; auto-removes `SWITCH` Ploys) |
| `on_passive_flip(self):` | `ON_PASSIVE_FLIP` | Trap (passive flip by combat or effect; auto-removes `TRAP` Ploys) |
| `on_drawn(self):` | `ON_DRAWN` | Fires automatically when drawn from deck (`ZoneManager.draw_cards`) |
| `on_return_to_hand(self):` | `ON_RETURN_TO_HAND` | Fires when bounced back to owner's hand (skips `on_death`) |
| `on_banished(self):` | `ON_BANISHED` | Fires when banished / removed from game (skips `on_death`) |
| `on_flip_up(self):` | `ON_FLIP_UP` | Any flip-up (active or passive) |
| `on_death(self):` | `ON_DEATH` | Deathrattle (fires whether face-up OR face-down) |
| `on_attack(self):` | `ON_ATTACK` | When this unit attacks |
| `on_damaged(self):` | `ON_DAMAGED` | When this unit takes damage (`attacker`, `damage_taken` available) |
| `on_before_damaged(self):` | `ON_BEFORE_DAMAGED` | Pre-damage interceptor (`attacker`, `damage_taken`, `is_retaliation` available); call `negate_damage()` to zero incoming damage |
| `on_attacked(self):` | `ON_ATTACKED` | When this unit is directly attacked in combat or forced attack (`attacker` available; runs before combat damage) |
| `on_retaliate(self):` | `ON_RETALIATE` | Runs on the defender when it deals retaliation damage |
| `on_slot_occupied(self):` | `ON_SLOT_OCCUPIED` | Snare trigger when a unit is placed or moved onto the slot |
| `continuous(self):` | `CONTINUOUS` | Passive aura reconciled dynamically while alive, face-up, and unsilenced (`Alambusa`, `Hariti`, `Nivatakavaca`, `Vala`) |
| `on_kill(self):` | `ON_KILL` | When this unit destroys another unit (`Mystical Bell` adjusts its artifact `bonus_attack`) |
| `on_activate():` | `ON_ACTIVATE` | Spell activation |
| `on_player_skill():` | `PLAYER_ACTIVATION` | Emperor skill button |
| `on_turn_start(ally_turn):` | `ON_START_TURN` | Start of owner's turn |
| `on_turn_end(ally_turn):` | `ON_END_TURN` | End of owner's turn |
| `on_equip(self):` | `ON_EQUIP` | When Artifact is equipped |
| `on_status_applied(self):` | `ON_STATUS_APPLIED` | When this unit gains a status |
| `on_status_lost(self):` | `ON_STATUS_LOST` | When this unit loses a status |
| `on_status_lost(ALLY, HERO, FACE_UP) as (unit, status):` | `ON_STATUS_LOST` *(watcher)* | When a matching unit loses a status (`Abdiel`) |
| `on_damaged(ALLY, HERO, FACE_UP, exclude(self)):` | `ON_DAMAGED` *(watcher)* | When another matching unit takes damage (`Kubera`) |
| `on_ally_excess_damage(name="Demon"):` | `ON_ALLY_EXCESS_DAMAGE` *(watcher)* | When an allied matching unit deals combat excess damage (`Mulciber`) |
| `on_move(self):` | `ON_MOVE` | After this unit moves to another slot (`Cain`) |
| `on_face_up_entry(ENEMY, HERO, FACE_UP) as unit:` | `ON_FACE_UP_ENTRY` *(watcher)* | Whenever opponent plays a face-up hero (`Culsu`) |
| `on_death(ALLY, UNIT, FACE_DOWN, exclude(self)):` | `ON_DEATH` *(watcher)* | Whenever an allied set card is destroyed (`Citipati`) |

---

## 4. Board Queries & Filters

- `select_one(<filters>)` — Player selects 1 matching unit.
- `select_n(<count>, <filters>)` — Player selects up to N matching units.
- `random_one(<filters>)` / `random_one(<list>)` — Picks 1 random matching unit (or 1 random unit from an evaluated query list, e.g., `random_one(around(1, ENEMY, UNIT, FACE_UP))`).
- `random_n(<count>, <filters>)` — Picks up to N random matching units.
- `all(<filters>)` — All matching units on the board.
- `around(<radius>, <filters>)` — All matching units within `<radius>` tiles (Chebyshev / square radius, including diagonals).
- `within(<distance>, <filters>)` — All matching units within Manhattan distance `<distance>` (diamond shape, like movement/Emperor placement).
- `adjacent(<filters>)` — All matching orthogonally adjacent units (distance 1).
- `diagonal([steps], <filters>)` — All matching units on a diagonal line (defaults to `1` = the 4 diagonal corners; pass an integer like `diagonal(2, ENEMY)` for multi-tile diagonal rays).
- `exists(<filters>)` — Returns `true` if at least 1 matching unit exists.
- `count(<filters>)` — Returns the integer count of matching units.
- `distance(unit_a, unit_b)` — Returns Manhattan distance between two board units (`Etemmu`).
- `highest_cost(<units_list>)` — Filters a unit list to all units tied for the highest AP cost (`Heros`).
- `behind(attacker, target, [<filters>])` — Returns the unit 1 tile behind `target` along the `attacker -> target` direction (`Otso`, preserving `last_known_grid_position` even if `target` died).

### Filter Tags & Keyword Arguments
- **Team:** `ALLY`, `ENEMY`, `ANY` *(default `ANY`)*
- **Type:** `HERO`, `EMPEROR`, `PLOY`, `UNIT` *(default `ANY_UNIT`)*
- **State:** `FACE_UP`, `FACE_DOWN`, `INJURED`, `HAS_CURSE`, `NO_CURSE` *(4 LP Curses: Blindness/Grounded/Paralyzed/Slumber)*, `HAS_DEBUFF` / `HAS_STATUS`, `NO_DEBUFF` / `NO_STATUS` *(all debuffs including Silence & Crippled)*
- **Status Checks:** `target.has_curse`, `target.has_debuff` / `target.has_negative_status`, `target.has_any_status`, and `has_status(target, STATUS)` (e.g. `has_status(target, SILENCED)` or `not has_status(target, PARALYZED)`)
- **Direction:** `HORIZONTAL` (same row), `VERTICAL` (same column), `DIAGONAL` (`abs(dx) == abs(dy)`)
- **Anchor:** `from=<unit>` — Measure range/direction from `<unit>` instead of `self` (e.g., `adjacent(ENEMY, UNIT, from=selected)` for `Kaumodaki`, `diagonal(ENEMY, from=target)`). Whiffs safely (`[]`) if `<unit>` is `null`.
- **Exclusions:** `exclude(self)`, `exclude(EMPEROR)`, `exclude(selected)`, or combinations
- **Turn & Resource Expressions:** `is_ally_turn`, `is_enemy_turn`, `current_ap`, `max_ap`, `ally_hand_count`, `enemy_hand_count`, `ally_deck_count`, `enemy_deck_count`, `ally_graveyard_count`, `enemy_graveyard_count`, `ally_banish_count`, `empty_slots_count`, `self.base_atk`, `target.base_atk`, `attacker.atk`, `attacker.hp`
- **Random Pools & Matching Curse in `add_to_hand`:** Supports non-token pool keys (`"RANDOM_TAUNT_HERO"`, `"RANDOM_ARTIFACT"`, `"LP_SPELL"`, `"VEDA_SPELL"`, `"RANDOM_HERO"`, `"RANDOM_SPELL"`, `"RANDOM_PLOY"`) rolling independently per copy, plus `"MATCHING_CURSE"` (adds the exact `Curse: Paralysis` / `Curse: Slumber` / `Curse: Grounded` / `Curse: Blind` matching the status just removed by `remove_all_statuses` / `remove_all_curses`).
- **Name Match:** `name="Demon"`
- **Condition Filter:** `where=(atk <= 2)` or `where=(ap_cost <= 3 and hp <= 5)` or `where=(has_taunt)`

---

## 5. Control Flow & Actions

- **Variables:** `target = select_one(...)`, `removed = remove_all_statuses(...)`
- **Conditionals & Switch (`match`):** `if <expr>:` / `else:` (supports nested `if`, `and`, `or`, `not`, `==`, `!=`, `<`, `<=`, `>`, `>=`) and `match <expr>:` with case arms + `_:` / `default:` fallback (e.g., `match incoming_status:`).
- **Loops:** `for item in <query>:`, `repeat(<count>):`, `while <expr>:`
- **Actions:**
  - `damage(target, amount)` / `split_damage(targets, total_amount)`
  - `heal(target, amount)`
  - `buff(target, atk=1, hp=1, duration=PERMANENT|UNTIL_END_OF_TURN|UNTIL_NEXT_TURN)` / `buff(target, 1, 1)`
  - `set_range(target, move=2, attack=2)` — Sets a unit's movement and/or attack range.
  - `swap_stats(target)` / `swap_stats(unit_a, unit_b)` — With 1 argument, swaps a unit's own ATK and HP (`Dvivida`, `Giribito`); with 2 arguments, swaps ATK and HP between two units (`Mahr`).
  - `swap_teams(unit_a, unit_b)` — Swaps board team ownership between two non-Emperor units (`Sappo Feruso`).
  - `extend_artifact(target, turns)` — Extends equipped artifact duration by `+turns` (`Randa`).
  - `remove_deathrattle(target)` — Removes `ON_DEATH` effects from a unit (`Chonchon`).
  - `set_hp(target, new_hp, raise_max=true)` — Sets HP directly and optionally raises max HP to match (`Ereshkigal`).
  - `move_random_step(target)` — Moves a unit 1 space to a random orthogonally adjacent empty slot (`Jehu`).
  - `cost_aura(ANY|ALLY|ENEMY, HERO|SPELL|ARTIFACT|PLOY, delta)` — Continuous hand cost modifier aura (`Orphidon`).
  - `reduce_random_hand_cost(amount)` — Reduces the AP cost of a random card in owner's hand (`Waillepen`).
  - `apply_status(target, STATUS, duration=PERMANENT|UNTIL_END_OF_TURN, chance=100)` *(for `DAMAGE_IMMUNITY`, `chance=50` gives a 50% dodge chance)*
  - `apply_lp_curse(target, offset, advance, duration=UNTIL_NEXT_TURN)` — **3 required arguments**: `target`, `offset` (`0` = front of Curse Queue, `-1` = end of Curse Queue), and `advance` (`true` / `false`). Curses default to 1 turn (expire at the start of the applier's next turn).
  - `advance_curse_queue(steps)` (`+N` moves forward, `-N` moves backward, e.g. `-2` steps back 2)
  - `remove_status(target, STATUS)` / `remove_all_curses(target)` *(4 LP Curses only)* / `remove_all_statuses(target)` *(all negative statuses: 4 Curses + SILENCED + CRIPPLED)* / `convert_debuffs(target)` *(PARALYZED→move 2, SLUMBER→atk range 2, GROUNDED→INVISIBILITY, BLINDNESS→SACRED_SHIELD)*
  - `teleport_random(target, leave_token="Demon", transfer_status=true)` *(resolves `"Demon"` stats from `CardCatalog` automatically; optional `atk=`/`hp=` override; Snare tiles count as empty; stays in place if board is full)*
  - `destroy(target)`
  - `summon(card_name, count=1, adjacent_emperor=false)` *(resolves token stats & innate statuses from `CardCatalog` automatically; optional `atk=`/`hp=` override)*
  - `transform(target, card_name)` *(resolves target card stats from `CardCatalog` automatically; optional `atk=`/`hp=` override)*
  - `duplicate(target, around_target=true)`
  - `force_attack(target, self|source)`
  - `refresh_actions(target, move=true, attack=true, emperor_skill=false)`
  - `replay(LAST_HERO_BATTLECRY | EMPEROR_SKILL)`
  - `equip_artifact(target, name)` *(resolves stats, duration & effects from `CardCatalog` `.tres` automatically; optional `atk=`/`hp=`/`thorns=` override)* / `unequip_artifact(target)`
  - `clamp_hp(target, min_hp)` *(clears when source unit dies)*
  - `redirect_damage(from_targets, to_protector, duration=PERMANENT|UNTIL_END_OF_TURN|UNTIL_NEXT_TURN)`
  - `negate_damage()` *(valid directly inside `on_before_damaged` — compiler rejects it elsewhere or inside delayed blocks)*
- **Compile-Time & UI Guardrails:**
  - **Card-Type Trigger Filtering:** `CardScriptCompiler.get_allowed_triggers_for_card_type()` restricts triggers per card type (`SPELL` → `on_activate` only; `HERO` → no `on_activate`/`on_equip`/`on_slot_occupied`/`on_player_skill`; `EMPEROR` → no `on_activate`/`on_flip_up`/`on_death`; `ARTIFACT` → `on_equip` + combat/turn/continuous; `PLOY` → no `on_activate`/`on_attack`/`on_retaliate`). Enforced in both `CardSandbox` dropdowns and `compile_into_card(..., enforce_card_type=true)`.
  - **Dead-Code & Impossible-State Rejections:**
    - `self.is_injured` inside `on_enter` (units always enter at full HP).
    - `self` inside `on_activate` (Spells are not board units).
    - `heal(self)` / `buff(self)` / `apply_status(self)` / `set_range(self)` inside `on_death` (unit is already dead).
    - `not <unit>.is_alive` checked before any `damage` / `destroy` / `force_attack` / `swap_stats` action.
    - `on_before_damaged` block that never calls `negate_damage()`.
    - `incoming_status` outside `on_status_applied` / `on_status_lost`.
    - `attacker`, `damage_taken`, and `is_retaliation` outside `on_damaged` / `on_attacked` / `on_before_damaged` / `on_retaliate`.
    - Reading member properties (like `.is_injured`) on a list variable (`all`, `around`, `adjacent`, `select_n`, `random_n`) without looping via `for unit in ...:`.
- **Where Stats Are Saved:** Card identity, AP cost, ATK, HP, ranges, atlas region, and description live on the `CardData` `.tres` resource (`Shared/CardResources/<CardId>.tres`); the script is stored on `CardData.card_script` alongside compiled `effects` and `innate_statuses` (including `Curse Immune` / `CURSE_IMMUNE` *(blocks the 4 LP Curses only)*, `Debuff Immune` / `NEGATIVE_EFFECT_IMMUNE` *(blocks Curses + Silence + debuffs)*, `Can't Actively Attack` / `CANNOT_ATTACK` *(retaliates & forced attacks still work; negated by `SILENCED`)*, `Silenced` *(Full Silence: turns the unit into a pure statstick — strips all keywords/statuses/buffs/debuffs, resets ranges/retaliate, clears passive damage auras, suppresses all triggered effects, while leaving Equipped Artifacts intact)*, and innate curses).
  - `draw(count)` / `add_to_hand(card_name, count=1, cost_delta=0)` / `add_to_deck(card_name, count=1)` / `summon_from_deck(card_name)`
  - `reduce_next_spell_cost(player, amount)`
  - `set_face_down(target)` — flips a unit face-down (resets stats/buffs/artifact)
  - `flip_up(target, silent=false)` — flips a unit face-up (`silent=true` skips flip triggers)
  - `peek(target)` — reveals a face-down unit to the caster's owner only
  - `banish(target)` — removes a non-Emperor unit from the game into `zone_manager.banished` (fires `on_banished`, skips `on_death`)
  - `return_to_hand(target)` — bounces a non-Emperor unit back to its owner's hand (fires `on_return_to_hand`, skips `on_death`)
  - `recall_from_banish(card_id="")` — restores a banished card to owner's hand
  - `discard(count)` — moves card(s) from hand to graveyard
  - `gain_ap(amount)` (grants additional AP this turn; used by `Belief Crystal` and `100 Evils`)
  - **Delayed Turn Blocks (nested inside an event):**
    - `on_next_turn_start(ally_turn):` *(or `enemy_turn`)* — Fires once at the start of the target player's next turn.
    - `on_next_turn_end(ally_turn):` *(or `enemy_turn`)* — Fires once at the end of the target player's next turn.
    - `on_this_turn_end():` — Fires once at the end of the current turn.
  - `custom("script_hook_name")` — Calls a registered custom GDScript handler for one-of-a-kind SSR cards.

---

## 6. Two-Way Visual Block & Live Script Editor (`CardSandbox`)

- **`CardData.card_script`** stores the card's script source directly inside its `.tres` resource.
- **`CardScriptBlockBuilder`** (`Shared/Effects/Script/CardScriptBlockBuilder.gd`) converts Visual Blocks (labeled **Team / Type / State**, `Exclude Self` / `Exclude Emperor`, compound **`AND` / `OR`** conditions, recursive **`+ Nested If`** sub-blocks with `Target Died`, per-action target overrides `Target`/`Self`/`Ally Emp`/`Enemy Emp`, **`IF / ELSE`** branches, and delayed turn blocks) directly into valid Card Script source.
- **`CardSandbox/CardSandbox.tscn` + `CardSandbox/CardSandbox.gd`** provides **Visual Blocks**, **Script Code**, and **Both** view modes, **▲ / ▼** effect reordering, and a 150 ms debounced live compiler with line-numbered error diagnostics.
- Verified headlessly via `CardSandbox/test_card_sandbox_ui.gd` (`7/7` UI & board-interaction tests passing).
