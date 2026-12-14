# Phase 2: Core Gameplay, Platforming & Class Asymmetry

## 1. Core Combat Model & Controls

* **Combat Style:** Full real-time action. Players rely on manual spacing and active evasion, with class-specific defensive tools (blocks, barriers, blinks, knockbacks). Abilities include a mix of auto-nearest targeting and manual skillshots.
* **Control Scheme:** Keyboard + Mouse (controller support is a future goal, not primary).
  * **Mouse:** Aiming skillshots, spells, bows, and directional abilities.
  * **Keyboard:**
    * `A` / `D` — Walk left/right (auto-transitions to **Run** after walking in one direction for >2 seconds or a set distance while out of combat).
    * `Space` — Jump; timed press near a ledge triggers **Ledge Mantle**.
    * `S` — Drop through one-way platforms.
    * `Ctrl` — Crouch.
    * `Shift` — Universal **Dodge Roll** (pure cooldown, no stamina cost).
    * `W` — Climb ladders and ropes.
* **Pacing & Time-to-Kill (TTK):** Deliberate and tactical. Pulling multiple enemies at once is inherently dangerous. Average open-floor mobs take roughly **3–5 melee strikes** for a baseline fighter-type class to defeat, scaling with gear.
* **Contact Damage & Physics:** Slight **bump damage** exists to punish poor spacing, though the vast majority of damage comes from active enemy attack animations. Knockback, stagger, and hit reactions apply based on the specific enemy and attack.

## 2. Platforming, Verticality & Anti-Cheese AI

* **Fluid Aerial Combat:** Players can attack, aim, and cast spells mid-air.
* **Anti-Cheese Vertical AI (Option C):** Verticality is for spatial flow and positioning, not free-farming melee mobs from a ledge.
  * Ground enemies actively pursue players across platforms and ladders wherever physically possible.
  * If a player reaches an unreachable exploit spot and a mob cannot path to them, the mob evades and resets.
* **Hazards:** **No fall damage.** Environmental hazards (spike pits, crumbling ledges, etc.) are used where thematically relevant.
* **Mobility Progression:** Baseline traversal is fully unlocked at Level 1. Mobility disparity between classes is intentionally kept narrow so all classes navigate floors reliably.

## 3. Class Roster & Asymmetry (6 Classes)

* **Party Role Model:** **Soft-Trinity / Hybrid.** Every class is viable solo and brings distinct group utility. Strict party compositions are only required for the hardest endgame/dungeon content.
* **Resource Split & Balance Philosophy:**
  * **Mana Classes (Wizard, Monk, Mystic):** Governed by a finite Mana pool; stronger on a per-ability / per-cooldown basis to reward resource management.
  * **Pure Cooldown Classes (Knight, Bandit, Trapper):** No mana/stamina bar; able to fight indefinitely as long as they have HP, balanced by being slightly weaker on a per-ability basis than casters.

| Class | Archetype & Role | Resource | Signature Defensive Asymmetry |
| :--- | :--- | :--- | :--- |
| **Knight** | Stalwart protector / frontline melee | Cooldown | Active blocking to reduce or negate incoming attacks. |
| **Wizard** | High-magic arcane caster | Mana | Short-distance arcane **Blink** teleport. |
| **Monk** | Close-range proactive healer & melee hybrid | Mana | Magical barriers/shields, burst heals, and melee strikes that empower healing. |
| **Bandit** | Agile, high-damage, fragile melee | Cooldown | Longer dodge distance and shorter dodge cooldown. |
| **Trapper** | Ranged weapons & tactical trap control | Cooldown | Slowing/freezing traps to control space (no extra mobility bonus). |
| **Mystic** | Ranged reactive/sustained healer & nature caster | Mana | Heal-over-time (HoT) effects, ground blooms, and **knockback** to re-establish spacing. |

## 4. Race–Class Restrictions & Racial Perks

Each race has access to 4 classes, and every class is playable by 3–4 races:

| Race | Knight | Wizard | Monk | Bandit | Trapper | Mystic |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Human** | Yes | Yes | Yes | Yes | — | — |
| **Elf** | — | Yes | Yes | Yes | — | Yes |
| **Dwarf** | Yes | — | Yes | Yes | Yes | — |
| **Goblin** | — | Yes | — | Yes | Yes | Yes |
| **Orc** | Yes | — | Yes | — | Yes | Yes |

* **Racial Perks:** **1 minor passive percentage bonus + 1 flavor active ability** per race (e.g., Dwarf: -10% bleed duration + summonable repair anvil on a long cooldown; exact perks TBD and expandable later).
* **Silhouette & Hitboxes:** Racial body size subtly affects **combat hitbox and reach**, but has **zero impact on platforming capability**.

## 5. Character Progression, Talents & Gear

* **Level-Up Scaling:** Automatic base class stat scaling per level (1 → 99).
* **Specialization Trees:** **3 talent trees per class** (classic WoW style).
  * Players earn **1 talent point every 3 levels** (**33 total points** at Level 99, mirroring the 33 floors).
  * Talents can be reset at a class trainer for a small fee.
* **Skills & Hotbar:** Every player of a class unlocks the same **12 core skills** while leveling. Talent trees modify how those core skills behave and unlock additional specialized skills.
* **Gear & Weapons:** Equipment provides passive stat boosts and iconic visual identity; **weapon type also subtly alters basic attack movesets/swings**.

## 6. Sustain & Death Mechanics

* **Health & Resource Sustain:** Multi-layered—consumables (bought/crafted potions and bandages), passive out-of-combat regeneration, resting, and class-specific skills/talents.
* **Death Penalty:**
  * **20% gear durability loss.**
  * **Corpse Run:** Players respawn in an **invulnerable ghost state** and run back to their body to revive.
  * **Respawn Locations:** The **center of the current floor** on open zones, or the **dungeon entrance** when dying inside an instanced dungeon.