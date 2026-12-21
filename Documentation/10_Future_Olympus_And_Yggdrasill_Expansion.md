# Future Expansion: Olympus & Yggdrasill (+ Cross-Faction Additions)

Compiled from the original Rayark-era Chaos Academy client rip (`RippedAssets (2)` — 529 cards), the Dragonest reboot asset audit (`RippedAssets3` — 164 cards & 34 WarZones), and organized artwork in `Desktop/yggdrasil/Organized/`.

> **Important Note on Terminology:** Always use `atk_range` and `move_range` (never `rng` or `mov`).
>
> **Excluded Filler:** All AI-generated cards from the Dragonest reboot (`Gabriel` 99115, `Michael` 99143, `Spirit Maid` 99108, `Magic Mirror` 99114, `Spiritual Priest` 99127, `Shadow Fiend` 99131, `Dragon Rider` 99133, `card_90101`, `card_90107`) and all 19 Three Kingdoms / historical filler cards (`Race 5`, IDs `5101`–`5119`) are explicitly excluded.

---

## 1. Original Faction Blueprint (Benchmark from 529 Base Cards)

Every released Chaos Academy faction follows the same structure: **50–51 collectible cards**, **exactly 2 SSR (`Orange`)**, and **7 Basic (`Green`)** cards.

| Faction | Collectible | Tokens | Emperor | Heroes | Ploys | Artifacts | Spells | W | B | P | SSR (O) | Basic (G) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| **Lost Paradise** | 51 | 8 | 1 | 28 | 0 | 1 | 21 | 14 | 18 | 10 | 2 | 7 |
| **Ars Goetia** | 50 | 9 | 1 | 26 | 8 | 0 | 15 | 16 | 16 | 9 | 2 | 7 |
| **Onmyodo** | 50 | 9 | 1 | 31 | 3 | 3 | 12 | 15 | 16 | 10 | 2 | 7 |
| **Veda's Deities** | 50 | 2 | 1 | 32 | 0 | 5 | 12 | 13 | 18 | 10 | 2 | 7 |
| **Shen Zhou** | 50 | 23 | 1 | 32 | 0 | 4 | 13 | 12 | 19 | 10 | 2 | 7 |
| **Cthulhu's Call** | 50 | 5 | 1 | 26 | 2 | 1 | 20 | 11 | 17 | 13 | 2 | 7 |
| **Pharaoh's Curse** | 51 | 1 | 1 | 35 | 1 | 2 | 12 | 17 | 17 | 8 | 2 | 7 |

### Current Art Readiness
| Slot | Standard Faction | Yggdrasill (current) | Olympus (current) |
|---|---|---|---|
| Emperor | 1 | 1 (`ShijieShu_spine`, unnamed) | 1 (`Critia` / `Olympus_spine`) |
| Heroes | 26–35 | 14 (need ~12–18 more, mostly low-AP N/R) | 3 (need ~22–26 more) |
| Artifacts | 0–5 | 4 (complete) | 1 (`Fire of Prometheus`) |
| Spells / Ploys | 12–21 | 14 (complete) | 20 (8 Greek + 12 Zodiacs) |
| Tokens | 1–23 | 0–2 planned (`Fenrir`, `Einherjar`) | 1 planned (`Djinn`) |

### Original Artifact AP Benchmarks
- **1 AP:** `+1/+0` (`Katar`), Emperor-only `+2 dmg` (`Vajra`).
- **2 AP:** `+3 ATK` (`Spirit Spear`), `+1/+3 + Taunt` (`Immortal Stone`), `+1/+2 + Deathrattle spell` (`Sacred Tree`), `+3/+3 w/ drawback` (`Insane Contract`), `+1/+1 + copy Wind Spells` (`Palm Fan`).
- **3 AP:** `+2/+2 + knockback` (`Eltdown Shards`), `+1/+3 + Snare heal` (`Flail`), Emperor-only `+1/+3 + ignore counterattack` (`Jade Sphere`), `Blind + end-of-turn 3 dmg` (`Sacred Bow`).
- **4 AP:** *Attack twice* (`Tengu Feathers`), `+1/+3 + Snare 2 AoE` (`Curved Staff`), Emperor-only `+2/+1 + cleave` (`Kaumodaki`).

### Original Ranged Hero Benchmarks (`atk_range >= 2`)
Only **3** ranged Heroes exist in the entire 529-card base game:
- **3 AP `2/2`, `atk_range = 2`** — *Onmyodo* (`Rokurokubi`)
- **5 AP `4/3`, `atk_range = 2`** — *Ars Goetia* (`Barbatos`)
- **6 AP `4/3`, `atk_range = 3`** — *Neutral* (`Mot`)

---

## 2. Olympus (`aolinpisi`) — *Critia, 12 Zodiacs & Clockwork Tempo*

### Confirmed Identity & Emperor
- **Emperor:** **Critia** (JP `クリティア` / CN `克莉帝儿` / EN `Clidi` in Sphinx's lore — use **Critia**).
- **Rig:** `Olympus_spine` (Spine 3.6.53). Note: her static promo holds the lily staff upright on the right; her live Spine rig holds it diagonally with the lily on the left.
- **Emperor Skill Concepts:**
  - *Option A (Zodiac Dial):* Cycle/Invoke a **Zodiac** card from the 12-card Constellation pool (parallels Lost Paradise's 4-card Curse Queue).
  - *Option B (Celestial Summon):* Summon a **Djinn** token (`card_99109` candidate) that Zodiac cards buff and command (`Sagittarius` = `+atk_range`, `Aquarius` = heal, etc.).
  - *Option C (Command):* Force an allied Hero to perform a free Move or Attack (matches her bio).
- **Why Ploys Need Standing Value:** Olympus leans heavily on Ploys/Spells with a low Hero count — Ploys with HP should grant a **persistent aura** or **countdown burst** while alive.

### Current Organized Assets (`Organized/Olympus/`)
- **Heroes (3):** `Achilles` (`card_99140`, shares Critia's sun halo), `Bacchus` (`card_99104`, mismatched/placeholder art), `Prometheus` (`card_99116`, mismatched/tech art).
- **Zodiacs (12/12 complete!):** `01_Aries` through `12_Pisces` (all share the blue-purple sunburst background).
- **Artifacts (1):** `Fire_of_Prometheus.png` (`shenqika_puluomixiusizhihuo.png`).
- **Spells & Ploys (8):** `Siege_Wooden_Horse` (Spell), `Trojan_Horse` (Ploy), `Swan_Song`, `Sacred_Hymn`, `Devout_Prayer`, `Star_Shift`, `Starfall` (`Meteor_Shower` / `xingyu`), `Wrath_of_the_Gods` (high-end removal/board spell).

### Missing Greek Myth Figures, Artifacts, Landmarks & Feats
- **Gods:** Zeus, Poseidon, Hades, Athena, Ares, Apollo, Artemis, Hermes, Hephaestus, Aphrodite, Demeter, Hera, Hestia.
- **Heroes / Monsters / Tokens:** Perseus, Heracles, Odysseus, Orpheus, Atalanta, Jason, Medusa, Cerberus, Pegasus, Minotaur, Hydra, Chimera, Cyclops, Siren, Harpy, Hoplite/Myrmidon (1–2 AP token/R Hero).
- **Artifacts:** Aegis, Master Bolt, Trident, Helm of Darkness, Winged Sandals, Pandora's Box, Golden Fleece, Caduceus.
- **Landmarks (Ploys) & Legends (Spells):** Mount Olympus, The Labyrinth, Oracle of Delphi, River Styx, Achilles' Heel, Judgment of Paris, Twelve Labors, Icarus's Fall.

---

## 3. Yggdrasill (`shijieshu`) — *Artifacts, Martial Buffs & Valhalla Recursion*

### Confirmed Identity & Emperor
- **Emperor:** Unnamed in all game files (clean slate to name her!).
- **Rig:** `ShijieShu_spine` (Spine 3.6.53). Confirmed `slot 137: bell1` is intentionally drawn behind `slot 139: gear`.
- **Emperor Skill Concepts:**
  - *Option A (Ally Buff):* Give an allied Hero `+1/+1` (or `+1 ATK` + `Sacred Shield` / `Haste`).
  - *Option B (Bell Chime):* Ring to give adjacent allies `+1/+0` or trigger an allied End-of-Turn / Turn-Start effect.

### Freya vs. Frigg (Norse Myth Note)
- **Freya** (`Nordic_Queen.png`): Vanir goddess of **love, beauty, war, and *seiðr* magic** — owns half the slain (before Odin!), wears **Brisingamen**, rides a chariot pulled by cats.
- **Frigg**: Æsir queen and **Odin's wife**, goddess of **marriage, motherhood, and prophecy** — knows the future (including Baldur's death) and keeps it secret.
- *(Scholars note they may have split from one earlier goddess; in-game, **Freya** fits war/revive/keys/locks/Valkyrie synergy, while **Frigg** fits foresight/draw/protection.)*

### Current Organized Assets (`Organized/Yggdrasill/`)
- **Heroes (14):**
  - **SSR candidates:** `Odin`, `Mimir` (and `Hel` if added later).
  - **SR candidates:** `Heimdall` (sword at waist), `Nordic_Queen` (**Freya**), `Tyr_and_Fenrir` (spawns Tyr + Fenrir token w/ `Charge`), `Valkyrie` (Hero or Token).
  - **N / R candidates:** `Sif`, `Loki`, `Thor` (`card_99111` — beer-barrel placeholder, NOT final Thor art), `Ullr` (**2 AP `1/3`, `atk_range = 2`** — survives `Irad`'s 1 dmg without power-creeping `Rokurokubi`), `Elf_Servant`, `Lord_of_the_Forest`, `Spirit_Deer_90103` (golden **Ambrosia / Mead** bottle — heal/support R or Token), `Venom_Serpent_90111` (use as **Jörmungandr** — poison/DoT/AoE theme).
- **Artifacts (4):**
  - **Gungnir (`4 AP`):** Ignore `Taunt` + Ignore Retaliation + `+1 atk_range` (on curve vs `Jade Sphere` 3 AP / `Tengu Feathers` 4 AP).
  - **Megingjörð (`4 AP`):** Double current ATK (keep at 4 AP so it isn't abused with low-cost stat sticks).
  - **Odin's Fire/Blade (`shenqika_aodingzhihuo.png`, 2–3 AP):** Green-bladed World Tree sword (growth/execute blade).
  - **Draupnir (`deluopunier.png`, 2–3 AP):** Odin's golden multiplying ring (generate tokens / copy / AP refund).
- **Spells & Ploys (14):**
  - `Lokis_Deceit` (`Lokis_Prank` / `ezuoju.png` — mirror/copy/swap)
  - `Fimbulwinter` (`hanchao.png` — AoE damage + `-ATK` or `Paralyzed`/`Grounded`, no separate Frozen status needed)
  - `Ginnungagap` (`jinlunjiahonggou.png` — ice & fire chasm AoE)
  - `Gjallarhorn` (`jialaerdemingxiang.png` — buff/summon horn)
  - `Jormungandrs_Venom` (`jusheduye.png` — poison/countdown)
  - `Berserkers_Blade` (`kuangbaoliren.png` — buff/protection)
  - `Valkyries_Selection` (`nvwushendexuanbie.png` — pick/transform/revive into Valkyrie/Einherjar)
  - `Omen_of_the_Spear` (`qiangzhizhengzhao.png` — grant/discover random Yggdrasill Artifact)
  - `Tyrfings_Mark` (`tierfengzhiji.png` — cursed sword that must kill: execute/mark/removal)
  - `Valhallas_Banquet` (`yinglingdejiuhui.png` — grant allied Heroes `Deathrattle: Revive / summon Einherjar`, balanced via AP cost)
  - `Call_of_Valhalla` (`yinglingdiandehaojiao.png`)
  - `War_Howl` (`zhanhao.png` — rally/attack-again buff)
  - `Wrath_of_the_Nine_Realms` (`jiujiezhinu.png` — big Yggdrasill AoE; avoid scaling purely with unit count)
  - *(Proposed addition)* **Ragnarök** — true symmetrical end-of-all-things board wipe (unlike one-sided wipes; compare Cthulhu's board wipe).

### Missing Norse Myth Figures, Artifacts, Landmarks & Feats
- **Gods:** **Hel** (SSR candidate — graveyard/revive/execute), **Frigg**, Baldur, Skadi, Vidar, Bragi, Njörðr, Idunn (golden apples/heal), Sigurd/Siegfried, Surtr, Eitri & Brokkr (forge Artifacts).
- **Creatures / Tokens:** Huginn & Muninn (1 AP ravens), Sleipnir (`Haste` / `move_range = 3`), Ratatoskr, Nidhogg, **Einherjar** (1/1 or 2/2 token), Draugr, Geri & Freki, Gullinbursti, Ymir.
- **Artifacts:** Mjölnir, Gleipnir (`Grounded` + `Silenced`), Gram, Skofnung, Brisingamen.
- **Landmarks (Ploys) & Legends (Spells):** Bifröst, Yggdrasill (World Tree), Well of Urðr / Well of Mimir, Valhalla, Mistletoe (1 AP Baldur-slayer removal/silence), Binding of Fenrir, **Ragnarök**.

---

## 4. Additions & Corrections for Existing Factions

| Faction | Card / File | Status & Notes |
|---|---|---|
| **Onmyodo** | `Thunder_Gods_Array_Onmyodo.png` (`leishen.png`) | **Confirmed base-game tutorial card** (`13800100`, `God of Thunder`, 4 AP Spell: *Destroy a hero*). Moved to `Other_Authentic/Onmyodo_ShenZhou_Neutral/`. |
| **Onmyodo** | `Poison_Spider.png`, `Sky_Mirror_Barrier.png`, `Divine_Seal_Barrier.png` | Likely Onmyodo Artifact/Ploy/Trap cards based on floor/background motif. |
| **Pharaoh's Curse** | `Lightning_Afterglow_Pharaoh.png` (`leiguangcanyin.png`) | Re-assigned to Pharaoh's Curse (verify exact CN/EN title if finalizing). |
| **Pharaoh's Curse** | `Guardian_of_the_Stars_Maat.png` (`card_99146.png`) | **Already in base game** as `Maat` (6 AP `6/6`, *Battlecry: Trigger 1 Snare*). |
| **Pharaoh's Curse** | `Riddle_of_the_Sphinx.png` (`sifenkesidemiti.png`) | New Pharaoh Spell/Ploy candidate (3-part/choice riddle effect). |
| **Pharaoh's Curse** | `Curse_Grounded.png` (`jinzuzuzhou.png`) | **Base game:** Lost Paradise (`11800300`, 1 AP *Curse: Grounded*). **Re-theme idea:** if repurposed as a Pharaoh scarab-dagger Artifact to help vs. aggro, suggested Egyptian names: **Scarab of Binding**, **Fetters of Geb**, or **Anubis's Shackle** (trigger off Snares -> apply `Grounded` + tempo bonus). |
| **Pharaoh's Curse** | *Existing Token Note* | Pharaoh only has **1** non-collectible token (`17800100`, 0 AP `Spike Snare`). `Sand Snare`, `Crossbow Snare`, and `Cloned Chaos` (`17400200`, 1 AP Snare: randomly Teleport target, prioritizing a Snare space) are all **collectible Spells**. |
| **Shen Zhou** | `Fuxi.png` (`card_4114`), `Chiyou.png` (`card_4115`) | Both are **Chinese mythology** (*Shen Zhou*, not Japanese/Onmyodo): Fuxi (creator/Bagua sage), Chiyou (war god). |
| **Shen Zhou** | `Six_Ren_Compass.png` (`liurenshipan.png`) | Likely Shen Zhou Ploy/Artifact (`move_range` or positioning). |
| **Lost Paradise** | `Queen of Sheba` (`card_99130`) | Authentic Rayark art; fits Lost Paradise or Ars Goetia. |
| **Lost Paradise** | `Curse_*` (5 files) | Confirmed LP 1-AP Curses (`Paralysis`, `Slumber`, `Grounded`, `Blindness`). |

---

## 5. Cross-Faction Balance & Design Guardrails

- **Neutral Staple Abuse Warning:** Decks combine **1 faction + Neutral**. Don't over-print raw `Heal` or `Charge` without strict faction synergy tags — staples like `Vodnik` (bounce/reset) already let several factions replay strong Battlecries.
- **Why Older Factions Lack Raw Heals:**
  - *Lost Paradise* = heaviest raw healer.
  - *Shen Zhou* (Water builds) = second heaviest.
  - *Ars Goetia* = "pseudo-healer" via bounce/resetting units back to hand.
  - *Onmyodo / Veda / Cthulhu* = compensate through token swarm, Taunt/Sacred Shield, removals, and board control.
- **Symmetry on Ultimates (`Ragnarök`):** Unlike one-sided nukes, `Ragnarök` should affect **both sides** (fitting *"the end of all things"*) — differentiate it from Cthulhu's board wipe via aftermath (e.g., wipe all units, then summon/revive Einherjar or reset the board to a clean slate).
- **Avoid Redundant Statuses (`Frozen`):** Keep the status system tight — express `Fimbulwinter` via `Paralyzed` / `Grounded` + `-ATK` instead of introducing a separate `Frozen` debuff.
