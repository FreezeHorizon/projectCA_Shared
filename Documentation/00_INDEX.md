# 00 — ProjectCA Architecture & Documentation Index

This `Shared/Documentation/` folder documents the full ProjectCA codebase (`projectCA - Client`, `projectCA - Server`, and `Shared/`).

---

## Documents in This Folder

1. **[01_Shared_Core_And_Networking.md](01_Shared_Core_And_Networking.md)** — `GameConstants`, `CardDatabase`, `ConnectionManager`, `NetworkInterface`, `Player`, `CardSlotData`, plus `CardData/` and `CardDescriptions/`.
2. **[02_Shared_Cards_And_BoardManagers.md](02_Shared_Cards_And_BoardManagers.md)** — `BaseCard`, `Card`, `EnemyCard`, `CombatUtil`, `CardStateMachine`, `ActionValidator`, `BoardStateManager`, `CardManager`, `CardMovementSystem`, `CardSelectionManager`, `PlacementValidator`.
3. **[03_Server_Implementation.md](03_Server_Implementation.md)** — `project.godot`, `Server.tscn`, `ServerMain`, `BattleManager`, `TurnManager`, `CardManagerServer`, `GameBoardServer`, `ServerCard`, `ServerCardSlot`, and legacy/unused server scripts.
4. **[04_Client_Implementation.md](04_Client_Implementation.md)** — `project.godot`, `MainMenu.tscn`, `Main.tscn`, `GameBoard.tscn`, `Card.tscn`, `ClientEventHandler`, `GameBoardClient`, `CardSlot`, `ClientDeck`, `ClientEnemyDeck`, `CardPreview`, `InputManager`, `PlayerHand`, `EnemyHand`, `MulliganManager`, `PlacementChoice`, `TurnInfoDisplay`, `UI/`, and `Tools/`.
5. **[05_EndToEnd_Gameplay_Loops.md](05_EndToEnd_Gameplay_Loops.md)** — Complete step-by-step call & RPC traces from boot to victory/defeat.
6. **[06_Ideas_And_Roadmap.md](06_Ideas_And_Roadmap.md)** — Active roadmap goals, architecture notes, and open design backlog.
7. **[07_Effect_System.md](07_Effect_System.md)** — Phase 1 Resource-Based Effect System (`CardData`, `ArtifactData`, `@abstract` Lego bricks, `StatusSystem`, `DamageSystem`, `EffectManager`, and headless tests).
8. **[07_Spell_And_VFX_Catalog.md](07_Spell_And_VFX_Catalog.md)** — Authoritative combat, status, aura, and spell VFX/audio catalog (`CardSandbox/CardSandbox.tscn` preview).
9. **[08_Card_Script_Language.md](08_Card_Script_Language.md)** — Python/GDScript-like Card Script Language spec, compiler validation rules, and examples.
10. **[09_Card_Sandbox_Guide.md](09_Card_Sandbox_Guide.md)** — User guide for the Live Card Editor & Sandbox UI (Visual Blocks, Script Code, board controls, keywords, and guardrails).
11. **[10_Future_Olympus_And_Yggdrasill_Expansion.md](10_Future_Olympus_And_Yggdrasill_Expansion.md)** — Asset audit, faction blueprints, hero/artifact/spell/ploy notes, and balance guardrails for Olympus (Critia + 12 Zodiacs), Yggdrasill, and cross-faction additions.
12. **[ARCHIVE_CHANGELOG.md](ARCHIVE_CHANGELOG.md)** — Historical patch logs (`v0.1.0-dev.23`–`dev.36`), old playtest fix logs, and past bot-training telemetry. *Archive only — never read unless the user asks.*

---

## High-Level Architecture

- **Engine:** Godot 4.8 Standard (GDScript only).
- **Topology:** Authoritative Dedicated Server (`Client -> Server <- Client`) over `ENetMultiplayerPeer` on port `7777`.
- **Singletons (Autoloads in both Client & Server):**
  1. `GameConstants` (`res://Shared/CardManager/GameConstants.gd`)
  2. `CardDatabase` (`res://Shared/CardDatabase.gd`)
  3. `ConnectionManager` (`res://Shared/ConnectionManager.gd`)
  4. `NetworkInterface` (`res://Shared/NetworkInterface.gd`)

### Critical Network Identity Rule
- **`node.name`** (`P_<1|2>_<db_key>_<idx>`, or `P_<1|2>_<emperor_key>`) is the synchronized network instance ID used in `movement_map`, `attack_map`, RPCs, and Mulligan returns.
- **`db_key`** is the template ID in `CardDatabase` used for card identity ("same card name" rules) and visual lookups.
- **`card_name`** is the human-readable display string.
- Never send `get_instance_id()` across the network or overwrite `node.name` with display names.

### Ownership Convention (`is_player_card`)
- **On Server:** `is_player_card == true` means Player 1 (`player_id == 1`); `false` means Player 2 (`player_id == 2`). `CardManager.emperor_position[0]` = P1, `[1]` = P2.
- **On Client:** `is_player_card == true` means local player (`Card`); `false` means opponent (`EnemyCard`). `CardManager.emperor_position[0]` = local player, `[1]` = opponent.
