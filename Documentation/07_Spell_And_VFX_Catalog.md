# 07 — Spell & Combat VFX Catalog

Authoritative visual & audio direction for core combat VFX (Death, Battlecry, Multi-Select, AoE) and all Spell cards in **Lost Paradise** and **Veda's Deities**.

---

## 1. Core Combat & Trigger VFX (Showcase: `Scenes/VFX/CardDeathPreview.tscn`)

- **Death Styles (Crisp Spark/Poof Family — No Soft Powder):**
  1. **Spark Poof (Cyan — User Favorite Baseline):** Tight tremble → core implosion + white flash → crisp cyan shockwave ring + asymmetric sharp spark streaks (`Assets/Shaders/Card/death_spark_poof.gdshader`, `Assets/Audio/SFX/FX_0_07_CardBroken02.wav`).
  2. **Solar Pop (Gold):** Quick pop → double expanding gold ring + warm sparks (`SFX_012_hit.wav`).
  3. **Void Snap (Crimson/Violet):** Horizontal slit collapse → dark purple/crimson flash + sharp sparks (`magic_dark_024.wav`).
  4. **Overload Zap (Electric):** Rapid jagged jitter → bright white-blue flash + high-count electric sparks (`FX_thunderHit.wav`).
  5. **Crack & Pop (Shatter + Spark):** Brief glowing Voronoi fracture cracks → crisp burst (`death_shatter_collapse.gdshader` + `FX_1_07_death.wav`).
- **Battlecry Trigger:** Unit pops up slightly with a golden-cyan rising wave + diamond ring + crisp sparks (`Assets/Shaders/Card/battlecry_trigger.gdshader`, `Power UP 04.wav` + `FX_UI_Card_open_golden.wav`).
- **Multi-Select Lock-On:** Staggered snapping corner-bracket crosshairs + inner diamond pulse on each chosen target (`Assets/Shaders/Spells/multiselect_lock.gdshader`, `FX_UI_Card_open_blue.wav`).
- **AoE Sweep / Burst:** Expanding dual-ring shockwave spanning affected slots + radial sparks + staggered hit-shake (`Assets/Shaders/Spells/aoe_wave_burst.gdshader`, `FX_1_06_fireball.wav` + `FX_5_03_FireAll-1-2.wav`).

- **Audio Notes (User Verified):**
  - `magic_dark_024.wav` (low pitch) → matches **Emperor of Lost Paradise (Patricia)** skill.
  - `FX_1_07_death.wav` (low pitch) → matches **Mad Nightmare** (soul-crushing hands feel).
  - `FX_UI_Card_open_golden.wav` → trim/fade to the **first short ding** for golden death/reveal pops.
  - `FX_5_03_FireAll-1-2.wav` → **second half** has a crisp break SFX.
  - Target card death animation duration: **~1.0s** (readable anticipation/collapse + burst + lingering sparks).

---

## 2. Spell VFX Specifications

### Tier A — Shader / Particle / Overlay Driven (Fastest to Build)

| Spell | Faction | Visual & Audio Direction |
|---|---|---|
| **Belief Crystal** `[TOKEN]` | Neutral | No heavy VFX; subtle crystal chime sound only. |
| **Gospel** | LP | Simple spell: no heavy VFX; page-turning sound effect only. |
| **Soul Smasher** | LP | Blue/purple energy converges onto the cast card, enters it, then forms a dark storm cloud above the target and strikes it with a crisp lightning bolt. |
| **Shadow Contract** | LP | The board turns into a calm blue watery pool/pond for a moment, then all status effects on allied Face-Up heroes are removed. |
| **Pious Prayer** | Veda | A pink petal gently falls down onto the allied Emperor and triggers the heal. |
| **Curse** + 4 Curse Tokens | LP | Hex symbol stamped onto target, then applies the specific Curse status visual: **Blindness** (full-card dark shadow below stats + open glowing purple eye `blindness_eye.png`), **Grounded** (floating `grounded_stake_full.png` at top edge → downward `grounded_stake_smear.png` → embedded `grounded_stake_embedded.png` at card center), **Paralysis** (magenta-violet static frame + crackling interior arcs), **Sleeping/Slumber** (twilight haze + crescent moon badge + rising growing `sleep_z.png` Zs). |
| **Odd Cube** | LP | Simple spell: play audio, then all allied Face-Up targets simultaneously gain the Status-Immune overlay. |
| **Iron Body** | Veda | Similar to Odd Cube: quick buff effect/SFX, then all allied Face-Up heroes simultaneously gain the Taunt overlay. |
| **Purge** | LP | 5 staggered explosion procs across enemy Face-Up heroes (1 per random damage hit) + status apply. |
| **Scorch** | Veda | Desert heat-wave distortion shader scrolling `Assets/VFX/Spells/scorch_sand.png` across the board (**no fire/flames**). |
| **Evil Fury** | Veda | Similar desert heat-wave vibe to Scorch, upgraded with scorching embers (**still no flames**). |
| **Calamity** | Veda | Thin, intense white-divine pillar of light striking the target (thinner & whiter than full divine judgement). |
| **Wrath of God** | Veda | The sky literally splits open above the target, firing a divine judgement laser straight down onto the unit. |
| **Piety Test** | Veda | Concentrated spinning tornado vortex directly on the selected target. |
| **Pipedream Reverb** | LP | Musical hallucination wave/pulse across the board (keep distortion tasteful and readable even when repeating multiple times). |
| **Soul Freeze** | LP | Ice wave sweeps bottom-to-top across the board, **icing the screen edges with falling snowflakes**; affected cards encase in frosty ice (`EF_shape03_02/03`, `EF_shape04_13/14/15` cold blue feel) showing their glowing soul orb inside, then shatter. |
| **Blood Offering** | LP | Golden chalice pours blood across the screen (blood wash fills screen, then fades out) revealing crimson pillars of blood (divine-strike style) slamming every uncursed Face-Up hero. |

### Tier B — Prop / Sprite-Assisted Signature Spells

| Spell | Faction | Visual & Audio Direction |
|---|---|---|
| **Evil Murmur** | LP | Dark angel wings spread wide behind/across the board with dark angelic feathers drifting down (matching the dark angel "shhh" art). |
| **Mad Nightmare** | LP | Two dark hands wrap around a glowing soul orb (peach/teal/white) in a yin-yang spiral around the center, then crush it. |
| **Fair Trade** | LP | Two arms wrap around the target and extract a blue essence; upon extraction, the essence flows to and heals the allied Emperor. |
| **Degenerate** | LP | A white + black winged creature falls onto the target, followed by black demon-like hands emerging to signify the transformation into a 6/6 Demon. |
| **Cursed Mirror** | LP | Summons 4 mirrors on adjacent tiles; black + dark-red souls drift out of the mirrors and fade into the Mirror Familiar units. |
| **Hallucination** | LP | A joker/clown mask detaches from the target card and attaches onto a blank white card (the Hallucination copy going to hand). |
| **Forbidden Fruit** | LP | A snake on a branch drops an apple down onto the target card. |
| **Mutating Poison** | LP | Official glass beaker (`Assets/VFX/Spells/mutating_beaker.png`) filled with shader/bubbling potion liquid tips and pours onto the card with a comedic sound, transforming the card into the 1/1 Frog. |
| **Grim Reaper** | LP | A scythe cleaves the target card diagonally and drags it into his door. |
| **Vicious Wish** | LP | The Grim Reaper reaches out and hands you 3 cards. |
| **Double-Edged Sword** | LP | Two swords drop and stab the card in an `X` cross pattern — **black sword first**, then **white sword**. |
| **Sacrificial Heal** | LP | Thorned sword stabs the target Emperor + damage effect; on the delayed heal at start of next turn, green energy wraps around that Emperor as the +10 HP heal triggers. |
| **Asceticism** | Veda | Meditating skull wrapped in chains appears; its eyes light up as cards are drawn. |
| **Best Defense** | Veda | 8 swords spin around the target unit and lock firmly into place at the end to signify readiness (+2/+2). |
| **Moksha** | Veda | A heavenly flower slowly drifts down onto the damaged card; the instant it touches, the card dies. |
| **Smelting Oven** | Veda | A spinning vajra appears, then you draw 2 Artifacts. |
| **Heart Devourer** | Veda | Full card art pops in with a transparent background; its heart pulses with empowerment while the allied Emperor's eyes glow during the animation. |

### Status, Aura & Keyword Overlays (Unified Studio: `Scenes/VFX/MasterVFXStudio.tscn`)
- **Curse Application (1-to-1 Sequence — Emperor Skill & Curse Spells):** 50%-larger official `curse_hex_seal.png` + swirling dark-violet aura (`curse_dark_aura.gdshader`) appear first → 5 solid black pentagon orbs (`curse_black_orb.gdshader`) spawn sequentially and converge simultaneously into the center → `curse_dark_burst.png` detonates → lighter glowing additive hex lingers (`0.58s`) and fades away before the specific Curse visual (Grounded / Blindness / Paralysis / Sleeping) plays.
- **Orphidon Placement Guitar Chord:** Placing Orphidon face-up plays `Assets/Audio/SFX/orphidon_guitar_chord.wav` at `-15 dB` alongside the standard placement sound.
- **Runtime Tuned SFX:** `CardVFXController.play_sfx_preset()` reads `Assets/Animations/MasterAudioPresets.json` (trim start/end, pitch, volume, and fade-in/out ramps) directly in live matches & `CardSandbox` using WAVs imported under `Assets/Audio/SFX/`.
- **Artifact Equip / Break:** Equip plays a single clean inverted golden gather (`Assets/VFX/Impacts/equip_gather_4x1.png`, `reverse_playback = true`). Natural timer expiration (`1 → 0`) quietly hides the timer & stat pill without shattering; explicit effect destruction plays the razor-sharp anti-aliased crystal shatter shader (`Assets/Shaders/Effects/artifact_break_shards.gdshader`).
- **Battlecry Variations & Combat Combos:** 3 entry variants (Blue Circle Entry, Gold Gather Inverse, Purple Occult Circle) + 4 multi-card Combat & Trigger Combos (Retaliation Kill, Mutual Kill, Kill → Deathrattle, Battlecry → Ping) available in `MasterVFXStudio.tscn`.
- **Ranged Crossbow & Dynamic Bolt (`attack_range >= 2`):** Animated `Assets/VFX/Projectiles/crossbow_blue.png` (ally) / `crossbow_pink.png` (enemy) aims dynamically along `(defender - attacker).angle()`, draws back, and fires `crossbow_bolt.png` straight into the defender with pierce impact & knockback.
- **Buffed HP & Stat Colors:** Full buffed HP (`current_health > base_health` and uninjured) renders mint-emerald (`#52ffaa`); injured HP (`current_health < max_health`) renders coral-red (`#f16d87`); buffed ATK renders vivid green (`#38ff40`), debuffed ATK renders red + bold `-N` popup over the ATK sword.
- **Heal & Max-HP Boost:** Radiant green card flash + 3 rising glowing `+` crosses + bold `+N` popup (`#52ffaa`); Max-HP boosts (e.g. Ereshkigal doubling HP) tint cyan-blue (`#72f5ff`).
- **Orphidon Rock Aura:** Concert purple/magenta/lavender/crimson-accent border + amp soundwave pulse (`orphidon_rock_aura.gdshader`).
- **AP Cost-Up Debuff (Orphidon):** Slow upward-rising 2-layer purple/blue chevron pulse above the outer top rim of the AP diamond (`ap_cost_up_arrows.gdshader`).
- **Taunt:** Official `Assets/VFX/Statuses/taunt_corners.png` locked on the 4 corners + `Assets/VFX/Statuses/taunt_frame.png` pulsing smoothly behind the card (`z_index = 0` inside `CardVFXBehind`).
- **Sacred Shield:** Layered additive `sacred_shield_base.png` + glowing `sacred_shield_crest.png` with pop-in entrance and warm radiant breath.
- **Movement Speed (+Move) Aura:** Upward-flowing blue energy inside `CardImage` below stats (`move_speed_inner_flow.gdshader`) + matching blue SDF aura behind card (`generic_aura_pulse.gdshader`).
- **Invisible / Stealth:** Lit translucent card (`alpha 0.68`) + softly feathered wavy-distorted mist with transparent gaps (`stealth_invisible_tint.gdshader`).
- **Emperor Skill Target Flare:** High-glare 4-point star flare tinted to faction palette (LP purple/magenta vs Veda sacred gold, `emperor_skill_flare.gdshader`).
- **Status Immune Aura (Odd Cube / Zi):** Crisp glass-blue lightbulb palette border (`status_immune_aura.gdshader`, zero fuzzy outer bleed).
- **No-Counterattack Aura:** Soft rose-pink & white glowing border with 4 twinkling sparkles (`no_counterattack_aura.gdshader`).
- **Indrajit Immortal Aura (`HP >= 1`):** Bright neon pink/white glowing border + outward divine barrier pulse (`indrajit_immortal_aura.gdshader`).
- **Double Attack Aura:** Warm radiant golden border + rising golden motes (`double_attack_aura.gdshader`, auto-active when `base_attacks_per_turn >= 2`).
- **Dodge Aura (Vala / `DAMAGE_IMMUNITY`):** Vivid mint-emerald border + swirling cyan-green wind arcs (`dodge_wind_aura.gdshader`).
- **Zu Ignore Aura:** Warm golden-white frame + 4 twinkling corner sparkles.
- **Artifact Equip / Break:** Equip plays official `Assets/VFX/Impacts/equip_gather_4x1.png` **inverted** (`reverse_playback = true`) gathering golden shards inward + reverse imploding flare; Break plays `Assets/VFX/Impacts/artifact_break_2x2.png` golden shattering shards.
- **AoE Multi-Kill:** Affected cards shake together and shatter/dissolve simultaneously.
- **Future UI Note:** Turn History timeline UI (numbered turn badges, action icons, mini 4×4 grid movement highlights) logged for post-playtest polish.

### Remaining Spells (Visual Direction TBD)
- **Sealed (`SEALED`) Debuff:** Defaults to 1-turn duration (`UNTIL_NEXT_TURN`, matching all non-`SILENCED` debuffs in `ScriptedEffectAction.gd` / `ApplyStatusAction.gd`) and reuses `generic_aura_pulse.gdshader` (crimson-red aura behind card in `CardVFXController.sync_card_vfx()`).
- **Client Audio & Arena Randomization (`AudioManager.gd`, `VolumeSettingsPanel.tscn`, `default_bus_layout.tres`):**
  - Persistent **Master / Music / SFX** volume sliders (`user://player_profile.cfg` `[audio]`) accessible on `MainMenu` (`Volume` button) and in-match `MatchMenuOverlay`.
  - **Main Menu / Room Browser / Lobby / Deck Editor BGM:** `Assets/Audio/Music/tt_Cthulhu.ogg` (plays seamlessly across menu scenes, fades out at `1:17` / `77.0s` and reloops from `0.0s`).
  - **Mulligan BGM:** `Assets/Audio/Music/tt_Onmyodo.ogg` plays on match load and fades out when Mulligan concludes into one of 4 randomized Battle themes (`tt_Onmyodo`, `tt_Asura`, `tt_ParadiseLost`, `tt_DivineLand`).
  - **Randomized Battle Arena Backgrounds:** `ClientEventHandler.apply_random_battle_arena_background()` randomly picks one of the 4 matching faction arenas (`battle_bg_Onmyodo`, `battle_bg_Asura`, `battle_bg_ParadiseLost`, `battle_bg_DivineLand`).
  - **UI & Gameplay SFX:** `Tap`, `Swipe`, `snd_confirm`, `snd_back`, `snd_tab`, `snd_save`, `snd_add_card`, `snd_remove_card`, `snd_select_card` (hand shift hover), `snd_draw`, `snd_move`, and `snd_defeat`.
- None — all 38 Spells and all 4 Curse + Keyword/Aura visual references are documented!
