# Project Rules & Architecture Guardrails

## Source of Truth
- All game design specs live in `/docs/` (`01_theme_and_world.md` through `05_endgame_longevity_roadmap.md`).
- **Hard Scope Fence:** Only build features defined in the **Phase 0 Vertical Slice** (`05_endgame_longevity_roadmap.md`, Section 6). Do not implement Floors 3–33, extra classes/races, Auction House, Guilds, Achievements, or PostgreSQL persistence unless explicitly instructed.

## Engine & Code Standards (Godot 4)
- Use strictly typed GDScript (`var speed: float = 200.0`, typed function signatures, typed arrays).
- Use Godot 4 `TileMapLayer` (never deprecated `TileMap`).
- Keep simulation state decoupled from rendering/UI so the exact same scenes can run on a headless authoritative server (`--headless`).
- Place all data definitions (classes, skills, items, mobs, floor configs) in clean `.tres` Resource schemas or `/data/` JSON files—never hardcode gameplay stats inside controller scripts.
- Stub persistence behind a clean repository interface (in-memory for now) so PostgreSQL can be dropped in later without refactoring gameplay code.

## Networking Philosophy
- Server-authoritative design: clients send inputs/intent; the server owns movement validation, hitboxes, cooldowns, aggro, AI, 15% tag credit, and loot rolls.

## Workflow Rules
- Work on one micro-milestone at a time. Before modifying scenes or scripts, briefly state your plan and list which files you will create or touch.
- Use greybox placeholder visuals (`ColorRect` / `Polygon2D`) for all Phase 0 entities and environments.
- After each change, tell me the exact manual test to run in Godot to verify it works.