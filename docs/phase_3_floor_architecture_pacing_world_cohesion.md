# Phase 3: Floor Architecture, Pacing & World Cohesion

## 1. Floor Anatomy & Spatial Layout
* **Central Safe Zone:** Every floor features a safe landing area in the center where players arrive after ascending/descending and where they respawn after death.
* **Horizontal Scale:** Roughly **3–4 screens** to the left and right of the center (tunable during playtesting), enclosed by **hard boundaries** at the far edges.
* **Risk/Reward Gradient:** Difficulty and rewards escalate as players push further from the center toward the outer edges, while keeping areas closer to the center viable for steady grinding.
* **Vertical Depth:** Varies by floor, capped at **no more than 3 levels of platforming** on a given screen (instanced dungeons may make exceptions). Ascension points may be placed 1–2 screens upward in higher zones where thematically appropriate.
* **Floor Transitions:** Discrete floor maps connected by brief zone-load transitions. Descending uses the same floor transitions as ascending.

---

## 2. Player Density, Phasing & Mob Tagging
* **Hub-to-Wing Phasing:**
  * The central arrival/safe zone on each floor is a **single shared layer** where all players on that floor can see each other.
  * Stepping out into the left or right combat wings seamlessly phases players into **player-capped combat layers** to prevent overcrowding, with **automatic party sync** so grouped players always share the same instance.
* **Open Shared Tagging:** Multiple players can contribute to killing the same open-floor enemy.
  * **Credit Threshold:** Requires at least **15% mob HP damage contribution** to earn XP and loot credit.
  * **Party Healer Credit:** For grouped players, the 15% threshold is calculated across the **party's combined damage**, ensuring healers and support roles receive full credit.
* **Spawn Architecture:**
  * Enemies spawn in **predictable camps/territories** to support learnable farming rotations.
  * Slow-moving patrolling mobs exist on select floors, moving slowly enough for players to react upon spotting them.
  * Respawn rates **scale dynamically** based on floor population and kill velocity.
* **Deferred Feature:** Timed floor-wide world events and roaming mini-boss threats are skipped for initial launch and may be added later.

---

## 3. Outposts, Major Bastions & Inventory Loop
* **Sanctuary (Floors 1–3):** Remains the primary civilization hub with full services (major resupply, full profession stations, class trainers, etc.).
* **Expedition Camps:** One small camp at the start of every **3-floor biome**, offering only bare-minimum resupply and gear repairs.
* **Major Forward Bastions / Cities:** Placed every **2 biomes (6 floors)** (e.g., Floors 10, 16, 22, 28, plus forward staging near the top). These act as major progression milestones with stronger resupply options, unique NPCs, quest hubs, and fast-travel waypoints.
* **Inventory & Return Rhythm:** WoW-style **expandable bag system** with item stacking where appropriate. Players should be able to complete several rounds of farming on a floor before bag space, durability, or consumables push them back to an outpost or the Sanctuary.

---

## 4. Travel & Fast Travel
* **Bastion Waypoints:** Reaching a Major Forward Bastion unlocks a **free** fast-travel waypoint connecting back to the Sanctuary and other unlocked bastions.
* **Recall (Hearthstone Model):** Players have a **Recall** ability bound to a chosen Sanctuary or Bastion location on a **30-minute cooldown**.

---

## 5. Leveling Pacing, XP Curve & Backtracking
* **Target Time to Level 99:** **80–100 hours** (modern WoW Classic pace).
* **Steepening Curve:** Early Sanctuary floors progress briskly (~30–60 minutes per floor), mid-climb floors take ~2–4 hours, and upper floors steepen to ~6–10+ hours.
* **XP Source Split:** Roughly **70% Combat / 20% Quests / 10% Professions**.
* **High-Level Players & Anti-Boosting:**
  * Returning high-level players retain their full power on lower floors.
  * XP is only awarded for enemies within **5 levels** of the player.
  * **Anti-Boosting Rule:** Both in-party and out-of-party power-leveling are blocked (e.g., if an overleveled player deals a large share of a mob's health, XP for the lower-level player is voided/heavily penalized).
* **Backtracking Incentives:** Sanctuary services and trainers, lower-tier profession materials, dungeon entrances embedded in earlier biomes, rare named spawns, secret side-rooms, and helping friends.

---

## 6. Map, Exploration & Social Channels
* **Floor Map:** Detailed **Metroidvania-style side-view schematic** showing platforms, ladders, alcoves, exits, and landmarks.
* **Fog of War:** Each floor starts hidden under persistent fog of war that clears as the player explores and remains uncovered on future visits. **Party members are always visible** on the map regardless of fog of war.
* **Chat Channels:**
  * Global LFG / Trade chat
  * Per-Floor chat
  * Local on-screen speech bubbles for nearby players
  * Party chat
  * *(Guild chat and guild systems deferred to later planning.)*