# Phase 5: Endgame, Longevity & Vertical Slice Roadmap

## 1. Floor 33 (The Surface) & Narrative Payoff
* **Scale & Atmosphere:** Roughly **1.5x the width** of standard floors (expandable during testing), featuring a fortified **Expedition Beachhead** in the center and **dynamic surface weather**.
* **Narrative Resolution:** The final dungeon includes quests and dialogue that pay off the **Dragon Coalition** mystery and the history of the exile. *(Whether clearing it triggers a server-wide NPC announcement or visible change in the Sanctuary is TBD.)*
* **Open-World Level 99 Loop:** Daily/weekly engagement driven by hunting rare named dragon-kin champions, farming scarce surface-only crafting materials, multi-hour world bosses, and daily/weekly expedition bounties.

---

## 2. Endgame PvE Ladder (3 → 6 → 9 Players)
* **Ascended Biome Dungeons (3 Players | 24-Hour Lockout):** Level 99 remixed versions of the 10 leveling dungeons with tighter, ascended mechanics. Bosses drop Level 99 versions of their signature loot and/or expanded endgame loot tables.
* **Dragon Lairs (6 Players | 24-Hour Lockout):** Endgame group encounters where strict party composition becomes essential (minimum **1 true tank** and **1 true healer**).
* **Dragon Coalition Raids (9 Players | 3-Day Lockout):** Pinnacle endgame encounters with strict role composition requirements and top-tier iconic gear.
* **Solo Endgame Challenge:** Not planned for launch; open to future consideration.

---

## 3. Long-Term Progression, Professions & Prestige
* **Post-99 Power Progression:** Strictly driven by **gear and consumables** (no post-99 character stat/paragon power creep).
* **Level 99 Profession Payoff:** Reaching Level 99 in a profession unlocks a **toggleable/cyclable mastery title** (e.g., *Chef*) alongside powerful endgame recipes and consumables.
* **Achievement System:** Modern WoW-style categorized achievements spanning a monster codex, combat feats, exploration/cartography, and professions.

---

## 4. PvP & Challenge Modes
* **PvP Policy:** **Strictly PvE** for initial launch (may be reconsidered once core systems are established).
* **Competitive PvE & Challenge Flags:**
  * **Server-First Announcements** for major milestones (first Level 99, first raid clears, etc.).
  * **Hardcore Mode:** On death, the character is **downgraded to a standard character** (stripping Hardcore status/title while preserving the player's time investment).
  * **Ironman Mode:** Blocked from the Auction House, player-to-player trading, and the shared account bank, but **allowed to group** for dungeons and raids (Personal Loot and BoP rules prevent item funneling).

---

## 5. Alts, Guilds & Future Expansion
* **Account Sharing:** **1 shared account bank tab** accessible inside the Player Bank (Sanctuary and Major Bastions) for passing tradable/BoE gear, gold, and crafting materials between alts. **No BoP items allowed.** Characters are otherwise fully separate.
* **Guilds:** Purely social (guild chat, roster organization, etc.), deferred until core gameplay systems are proven.
* **Long-Term Expansion Direction:** Expand the Level 99 Surface **horizontally** first (far-future goal).

---

## 6. Antigravity Vertical Slice (Phase 0 MVP)
A minimal playable slice designed to validate core movement, networked action combat, and data pipelines before scaling out content:

### Included in Phase 0
1. **World Scope (2 Floors + 1 Mini-Dungeon):**
   * **Floor 1 (Sanctuary Slice):** Central safe zone (1 vendor/repair NPC, 1 quest giver) + one 3-screen combat wing (2–3 platform levels) with 2–3 contrasting mobs (e.g., spider with jump-over ground attack, boar with telegraphed charge) to test spacing, dodge timing, and anti-cheese vertical AI.
   * **Floor 2 (Wild Proxy Slice):** Unlocks at Level 4 to validate hard level-gating, discrete floor transitions, hub-to-wing phasing, persistent fog-of-war map, and ghost corpse-runs.
   * **1 Short 3-Player Test Dungeon:** Two trash pulls and one telegraphed multi-phase boss dropping 1 iconic BoP weapon that renders visibly on the character.
2. **Character & Combat Scope (Level 10 Cap):**
   * **1 Placeholder Silhouette (Human):** Prove modular visible-slot rendering before multiplying art across 5 racial rigs.
   * **2 Contrasting Classes:** **Knight** (melee, pure cooldowns, active block) and **Wizard** (mouse-aimed skillshots, mana pool, blink). Add **Monk** or **Mystic** third to validate healing and shared-party tagging.
   * **Compact Ability Subset:** 4–6 core skills per class and 1 miniature talent branch.
3. **Basic Gathering & Crafting Test:**
   * **1 gathering node** (shared personal node with channel interaction) + **1 basic recipe** to validate gathering and first-craft Character XP pipelines.
4. **Core Networking & Persistence Backbone:**
   * Authoritative server tick for movement, hitboxes, dodge cooldowns, enemy AI, and 15% shared-tag credit.
   * Party system, 3-player dungeon instancing, personal loot rolls, and database persistence (character state, bags, equipped slots, fog-of-war).

### Explicitly Deferred Until Core Combat Is Proven
* Remaining 4 racial silhouettes and 31 floors.
* Remaining 12 professions.
* Auction House, 6/9-player raids, Achievements, Hardcore/Ironman flags, and Guilds.