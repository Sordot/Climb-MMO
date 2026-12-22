class_name FloorMapSchematic
extends RefCounted
## Lightweight, zero-physics cached map schematic for a single floor or dungeon (Slice 0.29).
## Built purely from FloorConfig, static floor layout cell builders, and PackedScene.get_state()
## without ever instantiating an inactive floor scene into the SceneTree.

var floor_id: String = ""
var display_name: String = ""
var short_name: String = ""
var level_range_label: String = ""
var min_level: int = 1
var is_dungeon: bool = false
var has_central_hub: bool = false
var parent_floor_id: String = ""
var entrance_hint: String = ""

var min_bound_x: float = -528.0
var max_bound_x: float = 1192.0
var hub_min_x: float = -576.0
var hub_max_x: float = 0.0
var arena_barrier_x: float = 0.0

## Biome visual accents for the cartography canvas.
var biome_accent: Color = Color(0.56, 0.72, 0.92, 1.0)
var solid_fill_color: Color = Color(0.32, 0.37, 0.48, 0.96)
var solid_outline_color: Color = Color(0.48, 0.56, 0.72, 0.92)
var one_way_color: Color = Color(0.76, 0.62, 0.36, 0.95)
var hub_tint_color: Color = Color(0.24, 0.42, 0.64, 0.16)

## Pre-merged horizontal world-space Rect2 spans for fast _draw() rendering.
var solid_rects: Array[Rect2] = []
var one_way_rects: Array[Rect2] = []

## Deterministic set of explorable fog chunk keys ("cx,cy" -> true) overlapping walkable geometry.
var explorable_chunks: Dictionary = {}

## Named horizontal sub-regions: Array of { "min_x": float, "max_x": float, "name": String, "is_hub": bool }
var regions: Array[Dictionary] = []

## Static POI descriptors extracted from SceneState (each Dictionary has "pos": Vector2 + metadata).
var ladders: Array[Dictionary] = []
var portals: Array[Dictionary] = []
var npcs: Array[Dictionary] = []
var stations: Array[Dictionary] = []
var fishing_pools: Array[Dictionary] = []
var gathering_nodes: Array[Dictionary] = []
var caches: Array[Dictionary] = []
var landmarks: Array[Dictionary] = []
var boss_spawns: Array[Dictionary] = []


func get_region_at_x(world_x: float) -> Dictionary:
	for reg: Dictionary in regions:
		if world_x >= float(reg.get("min_x", -INF)) and world_x <= float(reg.get("max_x", INF)):
			return reg
	return {}


func get_region_name_at_x(world_x: float) -> String:
	var reg: Dictionary = get_region_at_x(world_x)
	if reg.is_empty():
		return display_name
	var rname: String = str(reg.get("name", display_name))
	if bool(reg.get("is_hub", false)):
		return "%s · Safe Zone" % rname
	return rname


func compute_exploration_percent(explored_chunks: Dictionary) -> int:
	if explorable_chunks.is_empty() or explored_chunks.is_empty():
		return 0
	var hit: int = 0
	for k_val: Variant in explorable_chunks.keys():
		if explored_chunks.has(str(k_val)):
			hit += 1
	var pct: int = int(roundf(float(hit) / float(explorable_chunks.size()) * 100.0))
	if hit > 0 and pct == 0:
		pct = 1
	return clampi(pct, 0, 100)


func count_discovered_landmarks(discovered_lookup: Dictionary) -> int:
	var count: int = 0
	for lm: Dictionary in landmarks:
		var lid: String = str(lm.get("landmark_id", ""))
		if not lid.is_empty() and discovered_lookup.has(lid):
			count += 1
	return count


func get_npc_ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for n: Dictionary in npcs:
		var nid: String = str(n.get("npc_id", ""))
		if not nid.is_empty() and not out.has(nid):
			out.append(nid)
	return out


func get_default_focus_x() -> float:
	if has_central_hub:
		return (hub_min_x + hub_max_x) * 0.5
	return (min_bound_x + max_bound_x) * 0.5
