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

---

## 2. Spell VFX Specifications

### Tier A — Shader / Particle / Overlay Driven (Fastest to Build)

| Spell | Faction | Visual & Audio Direction |
|---|---|---|
| **Belief Crystal** `[TOKEN]` | Neutral | No heavy VFX; subtle crystal chime sound only. |
| **Gospel** | LP | Simple spell: no heavy VFX; page-turning sound effect only. |
| **Soul Smasher** | LP | A crisp lightning strike hits the target. |
| **Shadow Contract** | LP | The board turns into a calm blue watery pool/pond for a moment, then all status effects on allied Face-Up heroes are removed. |
| **Pious Prayer** | Veda | A pink petal gently falls down onto the allied Emperor and triggers the heal. |
| **Curse** + 4 Curse Tokens | LP | Hex symbol stamped onto target, then applies the specific Curse status visual (Blind / Grounded / Paralysis / Slumber — references incoming). |
| **Odd Cube** | LP | Simple spell: play audio, then all allied Face-Up targets simultaneously gain the Status-Immune overlay. |
| **Iron Body** | Veda | Similar to Odd Cube: quick buff effect/SFX, then all allied Face-Up heroes simultaneously gain the Taunt overlay. |
| **Purge** | LP | 5 staggered explosion procs across enemy Face-Up heroes (1 per random damage hit) + status apply. |
| **Scorch** | Veda | Desert heat-wave distortion shader + sandy particles/vibe across the board (**no fire/flames**). |
| **Evil Fury** | Veda | Similar desert heat-wave vibe to Scorch, upgraded with scorching embers (**still no flames**). |
| **Calamity** | Veda | Thin, intense white-divine pillar of light striking the target (thinner & whiter than full divine judgement). |
| **Wrath of God** | Veda | The sky literally splits open above the target, firing a divine judgement laser straight down onto the unit. |
| **Piety Test** | Veda | Concentrated spinning tornado vortex directly on the selected target. |
| **Pipedream Reverb** | LP | Musical hallucination wave/pulse across the board (keep distortion tasteful and readable even when repeating multiple times). |
| **Soul Freeze** | LP | Ice wave sweeps bottom-to-top across the board; affected cards encase in ice showing their glowing soul orb inside (matching Soul Smasher's soul orb), then shatter. |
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
| **Mutating Poison** | LP | A beaker tips and pours its liquid onto the card with a comedic sound, transforming the card into the 1/1 Frog. |
| **Grim Reaper** | LP | A scythe cleaves the target card diagonally and drags it into his door. |
| **Vicious Wish** | LP | The Grim Reaper reaches out and hands you 3 cards. |
| **Double-Edged Sword** | LP | Two swords drop and stab the card in an `X` cross pattern — **black sword first**, then **white sword**. |
| **Sacrificial Heal** | LP | Thorned sword stabs the target Emperor + damage effect; on the delayed heal at start of next turn, green energy wraps around that Emperor as the +10 HP heal triggers. |
| **Asceticism** | Veda | Meditating skull wrapped in chains appears; its eyes light up as cards are drawn. |
| **Best Defense** | Veda | 8 swords spin around the target unit and lock firmly into place at the end to signify readiness (+2/+2). |
| **Moksha** | Veda | A heavenly flower slowly drifts down onto the damaged card; the instant it touches, the card dies. |
| **Smelting Oven** | Veda | A spinning vajra appears, then you draw 2 Artifacts. |
| **Heart Devourer** | Veda | Full card art pops in with a transparent background; its heart pulses with empowerment while the allied Emperor's eyes glow during the animation. |

### Remaining Spells (Visual Direction TBD)
- None — all 38 Spells documented! (Only the 4 individual Curse status reference images are pending.)
