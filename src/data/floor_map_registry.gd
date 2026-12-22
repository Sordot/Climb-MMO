class_name FloorMapRegistry
extends RefCounted
## Zero-spawn multi-floor cartography schematic registry (Slice 0.29).
## Lazily builds and caches FloorMapSchematic data for all 5 floors strictly from FloorConfig
## resources, static floor layout cell builders, and PackedScene.get_state() — never calling
## .instantiate() or spawning physics bodies for inactive floors.

const FOG_CHUNK_WIDTH: float = NetworkSession.FOG_CHUNK_WIDTH
const FOG_CHUNK_HEIGHT: float = NetworkSession.FOG_CHUNK_HEIGHT
const TILE_SIZE: float = 32.0

## Vertical climb order (top-to-bottom in the World Atlas floor stack):
const CLIMB_STACK_ORDER: Array[String] = [
	"floor_04",
	"floor_03",
	"dungeon_sunken_den",
	"floor_02",
	"floor_01",
]

const FLOOR_CONFIG_PATHS: Dictionary = {
	"floor_01": "res://data/floors/floor_01_config.tres",
	"floor_02": "res://data/floors/floor_02_config.tres",
	"floor_03": "res://data/floors/floor_03_config.tres",
	"floor_04": "res://data/floors/floor_04_config.tres",
	"dungeon_sunken_den": "res://data/floors/dungeon_sunken_den_config.tres",
}

const FLOOR_META: Dictionary = {
	"floor_01": {
		"short_name": "Sanctuary",
		"level_range": "Lv 1–3",
		"parent_floor_id": "",
		"entrance_hint": "Starting floor — Sanctuary Hub.",
		"biome_accent": Color(0.56, 0.74, 0.94, 1.0),
		"solid_fill": Color(0.30, 0.36, 0.46, 0.96),
		"solid_outline": Color(0.48, 0.58, 0.74, 0.92),
		"one_way": Color(0.76, 0.62, 0.36, 0.95),
		"hub_tint": Color(0.24, 0.44, 0.68, 0.16),
		"regions": [
			{"min_x": -4600.0, "max_x": -4224.0, "name": "Deep Seam", "is_hub": false},
			{"min_x": -4224.0, "max_x": -3456.0, "name": "Old Foreman's Outpost", "is_hub": false},
			{"min_x": -3456.0, "max_x": -2400.0, "name": "Collapsed Shaft", "is_hub": false},
			{"min_x": -2400.0, "max_x": -576.0, "name": "Western Quarries", "is_hub": false},
			{"min_x": -576.0, "max_x": 0.0, "name": "Sanctuary Hub", "is_hub": true},
			{"min_x": 0.0, "max_x": 960.0, "name": "Threshold Overlook", "is_hub": false},
			{"min_x": 960.0, "max_x": 2240.0, "name": "Tusk Hollow", "is_hub": false},
			{"min_x": 2240.0, "max_x": 2880.0, "name": "Ascent Bluff", "is_hub": false},
			{"min_x": 2880.0, "max_x": 4544.0, "name": "High Watch Galleries", "is_hub": false},
			{"min_x": 4544.0, "max_x": 5600.0, "name": "Ascent Precipice", "is_hub": false},
		],
	},
	"floor_02": {
		"short_name": "Echoing Caverns",
		"level_range": "Lv 3–4",
		"parent_floor_id": "",
		"entrance_hint": "Ascend from Floor 1's eastern Ascent Precipice portal (Lv 3+).",
		"biome_accent": Color(0.84, 0.72, 0.48, 1.0),
		"solid_fill": Color(0.36, 0.34, 0.30, 0.96),
		"solid_outline": Color(0.62, 0.56, 0.44, 0.90),
		"one_way": Color(0.78, 0.62, 0.38, 0.95),
		"hub_tint": Color(0.46, 0.42, 0.24, 0.16),
		"regions": [
			{"min_x": -5200.0, "max_x": -3648.0, "name": "Guano Roost Abyss", "is_hub": false},
			{"min_x": -3648.0, "max_x": -3072.0, "name": "Cartographer's Perch", "is_hub": false},
			{"min_x": -3072.0, "max_x": -1600.0, "name": "Stalactite Gallery", "is_hub": false},
			{"min_x": -1600.0, "max_x": -448.0, "name": "Echoing Threshold", "is_hub": false},
			{"min_x": -448.0, "max_x": 0.0, "name": "Arrival Camp", "is_hub": true},
			{"min_x": 0.0, "max_x": 1536.0, "name": "Shale Shelf Approach", "is_hub": false},
			{"min_x": 1536.0, "max_x": 2176.0, "name": "Stretcher Refuge", "is_hub": false},
			{"min_x": 2176.0, "max_x": 3840.0, "name": "Echoing Fissures", "is_hub": false},
			{"min_x": 3840.0, "max_x": 5120.0, "name": "Whispering Chasm", "is_hub": false},
		],
	},
	"floor_03": {
		"short_name": "Obsidian Vein",
		"level_range": "Lv 4–6",
		"parent_floor_id": "",
		"entrance_hint": "Ascend from Floor 2's eastern Whispering Chasm portal (Lv 4+).",
		"biome_accent": Color(0.78, 0.52, 0.96, 1.0),
		"solid_fill": Color(0.28, 0.24, 0.38, 0.96),
		"solid_outline": Color(0.58, 0.42, 0.78, 0.92),
		"one_way": Color(0.72, 0.56, 0.86, 0.95),
		"hub_tint": Color(0.38, 0.24, 0.58, 0.18),
		"regions": [
			{"min_x": -5200.0, "max_x": -3680.0, "name": "Far West Vein Rim", "is_hub": false},
			{"min_x": -3680.0, "max_x": -3072.0, "name": "Miner Dobb's Ledge", "is_hub": false},
			{"min_x": -3072.0, "max_x": -1600.0, "name": "West Prism Gallery", "is_hub": false},
			{"min_x": -1600.0, "max_x": -448.0, "name": "Near West Vein", "is_hub": false},
			{"min_x": -448.0, "max_x": 0.0, "name": "Obsidian Camp", "is_hub": true},
			{"min_x": 0.0, "max_x": 1600.0, "name": "East Vein Approach", "is_hub": false},
			{"min_x": 1600.0, "max_x": 2336.0, "name": "East Crystal Terrace", "is_hub": false},
			{"min_x": 2336.0, "max_x": 3520.0, "name": "Basalt Chasm Bridges", "is_hub": false},
			{"min_x": 3520.0, "max_x": 5120.0, "name": "Obsidian Threshold", "is_hub": false},
		],
	},
	"dungeon_sunken_den": {
		"short_name": "Sunken Den",
		"level_range": "Lv 5+ · 3P",
		"parent_floor_id": "floor_03",
		"entrance_hint": "Enter from Floor 3's eastern Obsidian Threshold dungeon gate (Lv 5+).",
		"biome_accent": Color(0.96, 0.46, 0.54, 1.0),
		"solid_fill": Color(0.34, 0.22, 0.28, 0.96),
		"solid_outline": Color(0.72, 0.36, 0.46, 0.92),
		"one_way": Color(0.84, 0.58, 0.42, 0.95),
		"hub_tint": Color(0.46, 0.22, 0.34, 0.16),
		"regions": [
			{"min_x": -500.0, "max_x": 0.0, "name": "Entrance Alcove", "is_hub": true},
			{"min_x": 0.0, "max_x": 640.0, "name": "Outer Basalt Cavern", "is_hub": false},
			{"min_x": 640.0, "max_x": 1216.0, "name": "Upper Ledge Gallery", "is_hub": false},
			{"min_x": 1216.0, "max_x": 2100.0, "name": "Boss Arena: Stoneback Matriarch", "is_hub": false},
		],
	},
	"floor_04": {
		"short_name": "Fungal Wilds",
		"level_range": "Lv 5–8",
		"parent_floor_id": "",
		"entrance_hint": "Ascend from Floor 3's eastern Obsidian Threshold portal (Lv 5+).",
		"biome_accent": Color(0.42, 0.88, 0.66, 1.0),
		"solid_fill": Color(0.24, 0.36, 0.32, 0.96),
		"solid_outline": Color(0.42, 0.68, 0.56, 0.92),
		"one_way": Color(0.72, 0.68, 0.40, 0.95),
		"hub_tint": Color(0.20, 0.48, 0.38, 0.16),
		"regions": [
			{"min_x": -5200.0, "max_x": -2176.0, "name": "Ancient Mycelium Hollow", "is_hub": false},
			{"min_x": -2176.0, "max_x": -448.0, "name": "Weeping Root Grotto", "is_hub": false},
			{"min_x": -448.0, "max_x": 0.0, "name": "Arrival Camp", "is_hub": true},
			{"min_x": 0.0, "max_x": 1280.0, "name": "Fungal Canopy", "is_hub": false},
			{"min_x": 1280.0, "max_x": 2336.0, "name": "Ancient Ruin Causeway", "is_hub": false},
			{"min_x": 2336.0, "max_x": 5120.0, "name": "Sunlit Root Threshold", "is_hub": false},
		],
	},
}

## Script-level @export defaults for subscenes (Guardrail #1: fallback when neither parent nor subscene overrides).
const SUBSCENE_SCRIPT_DEFAULTS: Dictionary = {
	"climbable_ladder.gd": {"width_px": 32.0, "height_px": 192.0},
	"zone_portal.gd": {"portal_id": "portal", "target_floor_id": "", "target_spawn_id": "center", "prompt_text": "[E] Travel", "world_label": "", "arch_color": Color(0.24, 0.72, 0.78, 0.85), "visible": true},
	"vendor_npc.gd": {"vendor_id": "sanctuary_quartermaster", "display_name": "Quartermaster", "world_label": ""},
	"bank_npc.gd": {"bank_id": "sanctuary_vault", "display_name": "Vault Keeper", "world_label": ""},
	"quest_npc.gd": {"npc_id": "expedition_commander", "display_name": "Expedition Commander", "world_label": ""},
	"crafting_station.gd": {"station_id": "anvil", "profession_id": "smithing", "display_name": "Forge & Anvil", "short_label": "Forge & Anvil"},
	"fishing_pool.gd": {"pool_uid": "f1_pool_cistern"},
	"gathering_node.gd": {"node_uid": "f1_moss_1"},
	"explorer_cache.gd": {"cache_uid": "f1_cache_1"},
	"lore_landmark.gd": {"landmark_id": "f1_sanctuary_waystone"},
}

static var _schematics: Dictionary = {}
static var _floor_configs: Dictionary = {}
static var _subscene_defaults_cache: Dictionary = {}


static func get_floor_order() -> Array[String]:
	return CLIMB_STACK_ORDER


static func get_floor_config(floor_id: String) -> FloorConfig:
	if _floor_configs.has(floor_id):
		return _floor_configs[floor_id] as FloorConfig
	var cfg_path: String = str(FLOOR_CONFIG_PATHS.get(floor_id, ""))
	if cfg_path.is_empty() or not ResourceLoader.exists(cfg_path):
		return null
	var cfg: FloorConfig = ResourceLoader.load(cfg_path) as FloorConfig
	if cfg != null:
		_floor_configs[floor_id] = cfg
	return cfg


static func get_schematic(floor_id: String) -> FloorMapSchematic:
	if _schematics.has(floor_id):
		return _schematics[floor_id] as FloorMapSchematic
	var schem: FloorMapSchematic = _build_schematic(floor_id)
	if schem != null:
		_schematics[floor_id] = schem
	return schem


static func preload_all() -> void:
	for fid: String in CLIMB_STACK_ORDER:
		get_schematic(fid)


static func get_floor_id_for_npc(npc_id: String) -> String:
	if npc_id.is_empty():
		return ""
	for fid: String in CLIMB_STACK_ORDER:
		var schem: FloorMapSchematic = get_schematic(fid)
		if schem == null:
			continue
		for n: Dictionary in schem.npcs:
			if str(n.get("npc_id", "")) == npc_id:
				return fid
	return ""


static func _build_schematic(floor_id: String) -> FloorMapSchematic:
	var cfg: FloorConfig = get_floor_config(floor_id)
	if cfg == null:
		return null

	var schem: FloorMapSchematic = FloorMapSchematic.new()
	schem.floor_id = floor_id
	schem.display_name = cfg.display_name
	schem.min_level = cfg.min_level
	schem.is_dungeon = cfg.is_dungeon
	schem.has_central_hub = cfg.has_hub_phasing
	schem.hub_min_x = cfg.hub_min_x
	schem.hub_max_x = cfg.hub_max_x

	var meta: Dictionary = FLOOR_META.get(floor_id, {}) as Dictionary
	schem.short_name = str(meta.get("short_name", cfg.display_name))
	schem.level_range_label = str(meta.get("level_range", "Lv %d+" % cfg.min_level))
	schem.parent_floor_id = str(meta.get("parent_floor_id", ""))
	schem.entrance_hint = str(meta.get("entrance_hint", ""))
	schem.biome_accent = meta.get("biome_accent", schem.biome_accent) as Color
	schem.solid_fill_color = meta.get("solid_fill", schem.solid_fill_color) as Color
	schem.solid_outline_color = meta.get("solid_outline", schem.solid_outline_color) as Color
	schem.one_way_color = meta.get("one_way", schem.one_way_color) as Color
	schem.hub_tint_color = meta.get("hub_tint", schem.hub_tint_color) as Color
	var raw_regions: Array = meta.get("regions", []) as Array
	for r_val: Variant in raw_regions:
		if r_val is Dictionary:
			schem.regions.append((r_val as Dictionary).duplicate())

	# 1. Pure-data layout geometry (shared single source of truth with _populate_layout).
	var layout: Dictionary = _get_static_layout_cells(floor_id)
	var solid_cells: Array[Vector2i] = layout.get("solid_cells", []) as Array[Vector2i]
	var one_way_cells: Array[Vector2i] = layout.get("one_way_cells", []) as Array[Vector2i]
	schem.solid_rects = _merge_cells_to_rects(solid_cells, TILE_SIZE, TILE_SIZE)
	schem.one_way_rects = _merge_cells_to_rects(one_way_cells, TILE_SIZE, 10.0)

	# 2. Zero-spawn POI extraction via PackedScene.get_state() with subscene-default fallback.
	if not cfg.scene_path.is_empty() and ResourceLoader.exists(cfg.scene_path):
		var packed: PackedScene = ResourceLoader.load(cfg.scene_path) as PackedScene
		if packed != null:
			_extract_pois_from_scene_state(packed, schem)

	# 3. Deterministic explorable fog chunk set from walkable surfaces + ladders.
	schem.explorable_chunks = _compute_explorable_chunks(schem, solid_cells, one_way_cells)
	return schem


static func _get_static_layout_cells(floor_id: String) -> Dictionary:
	match floor_id:
		"floor_01":
			return Floor01Sanctuary.build_layout_cells()
		"floor_02":
			return Floor02EchoingCaverns.build_layout_cells()
		"floor_03":
			return Floor03ObsidianVein.build_layout_cells()
		"floor_04":
			return Floor04FungalWilds.build_layout_cells()
		"dungeon_sunken_den":
			return DungeonSunkenDen.build_layout_cells()
		_:
			return {"solid_cells": [], "one_way_cells": []}


static func _merge_cells_to_rects(cells: Array[Vector2i], tile_w: float, rect_h: float) -> Array[Rect2]:
	var rows: Dictionary = {}
	for cell: Vector2i in cells:
		if not rows.has(cell.y):
			rows[cell.y] = []
		(rows[cell.y] as Array).append(cell.x)

	var out: Array[Rect2] = []
	for y_val: Variant in rows.keys():
		var cy: int = int(y_val)
		var xs: Array = rows[cy] as Array
		xs.sort()
		if xs.is_empty():
			continue
		var run_start: int = int(xs[0])
		var run_prev: int = run_start
		for i: int in range(1, xs.size()):
			var x_cur: int = int(xs[i])
			if x_cur == run_prev:
				continue
			if x_cur == run_prev + 1:
				run_prev = x_cur
			else:
				out.append(Rect2(float(run_start) * tile_w, float(cy) * TILE_SIZE, float(run_prev - run_start + 1) * tile_w, rect_h))
				run_start = x_cur
				run_prev = x_cur
		out.append(Rect2(float(run_start) * tile_w, float(cy) * TILE_SIZE, float(run_prev - run_start + 1) * tile_w, rect_h))
	return out


static func _get_subscene_defaults(sub_packed: PackedScene) -> Dictionary:
	if sub_packed == null:
		return {}
	var key: String = sub_packed.resource_path
	if not key.is_empty() and _subscene_defaults_cache.has(key):
		return (_subscene_defaults_cache[key] as Dictionary).duplicate()

	var defaults: Dictionary = {}
	var sub_state: SceneState = sub_packed.get_state()
	if sub_state != null and sub_state.get_node_count() > 0:
		var script_file: String = ""
		for p: int in range(sub_state.get_node_property_count(0)):
			var pname: String = String(sub_state.get_node_property_name(0, p))
			var pval: Variant = sub_state.get_node_property_value(0, p)
			if pname == "script" and pval is Script:
				script_file = (pval as Script).resource_path.get_file()
			defaults[pname] = pval
		if not script_file.is_empty() and SUBSCENE_SCRIPT_DEFAULTS.has(script_file):
			var script_defs: Dictionary = SUBSCENE_SCRIPT_DEFAULTS[script_file] as Dictionary
			for k_val: Variant in script_defs.keys():
				var k: String = str(k_val)
				if not defaults.has(k):
					defaults[k] = script_defs[k]
		defaults["_script_file"] = script_file

	if not key.is_empty():
		_subscene_defaults_cache[key] = defaults.duplicate()
	return defaults


static func _extract_node_props(state: SceneState, idx: int) -> Dictionary:
	var props: Dictionary = {}
	var inst_scene: PackedScene = state.get_node_instance(idx)
	if inst_scene != null:
		props = _get_subscene_defaults(inst_scene)

	for p: int in range(state.get_node_property_count(idx)):
		var pname: String = String(state.get_node_property_name(idx, p))
		var pval: Variant = state.get_node_property_value(idx, p)
		if pname == "script" and pval is Script:
			var sf: String = (pval as Script).resource_path.get_file()
			props["_script_file"] = sf
			if SUBSCENE_SCRIPT_DEFAULTS.has(sf):
				var sdefs: Dictionary = SUBSCENE_SCRIPT_DEFAULTS[sf] as Dictionary
				for k_val: Variant in sdefs.keys():
					var k: String = str(k_val)
					if not props.has(k):
						props[k] = sdefs[k]
		props[pname] = pval

	return props


static func _extract_pois_from_scene_state(packed: PackedScene, schem: FloorMapSchematic) -> void:
	var state: SceneState = packed.get_state()
	if state == null:
		return

	var count: int = state.get_node_count()
	for idx: int in range(count):
		var props: Dictionary = _extract_node_props(state, idx)
		if idx == 0:
			if props.has("min_bound_x"):
				schem.min_bound_x = float(props["min_bound_x"])
			if props.has("max_bound_x"):
				schem.max_bound_x = float(props["max_bound_x"])
			if props.has("has_central_hub"):
				schem.has_central_hub = bool(props["has_central_hub"])
			if props.has("hub_min_x"):
				schem.hub_min_x = float(props["hub_min_x"])
			if props.has("hub_max_x"):
				schem.hub_max_x = float(props["hub_max_x"])
			if props.has("arena_barrier_x"):
				schem.arena_barrier_x = float(props["arena_barrier_x"])
			continue

		var parent_str: String = String(state.get_node_path(idx, true))
		var parent_leaf: String = parent_str.get_file() if parent_str.contains("/") else parent_str
		var script_file: String = str(props.get("_script_file", ""))
		var pos: Vector2 = props.get("position", Vector2.ZERO) as Vector2
		var node_name: String = String(state.get_node_name(idx))

		if parent_leaf == "Props" and script_file == "climbable_ladder.gd":
			schem.ladders.append({
				"name": node_name,
				"pos": pos,
				"width_px": float(props.get("width_px", 32.0)),
				"height_px": float(props.get("height_px", 192.0)),
			})
		elif parent_leaf == "Portals" and script_file == "zone_portal.gd":
			var target_fid: String = str(props.get("target_floor_id", ""))
			var wlabel: String = str(props.get("world_label", ""))
			var ptext: String = str(props.get("prompt_text", ""))
			var title: String = wlabel
			if title.is_empty():
				title = ptext.trim_prefix("[E] ").strip_edges()
			if title.is_empty():
				title = "Portal"
			schem.portals.append({
				"name": node_name,
				"portal_id": str(props.get("portal_id", node_name)),
				"target_floor_id": target_fid,
				"title": title,
				"prompt_text": ptext,
				"pos": pos,
				"arch_color": props.get("arch_color", Color(0.56, 0.86, 1.0, 1.0)) as Color,
				"is_post_boss": node_name.to_lower().contains("postboss") or not bool(props.get("visible", true)),
			})
		elif parent_leaf == "Npcs":
			if script_file == "vendor_npc.gd":
				var vid: String = str(props.get("vendor_id", "sanctuary_quartermaster"))
				var vname: String = str(props.get("display_name", "Quartermaster"))
				var dlg_v: NpcDialogueConfig = DialogueRegistry.get_dialogue(vid)
				schem.npcs.append({
					"kind": "vendor",
					"npc_id": vid,
					"display_name": dlg_v.display_name if (dlg_v != null and not dlg_v.display_name.is_empty()) else vname,
					"subtitle": dlg_v.subtitle if (dlg_v != null and not dlg_v.subtitle.is_empty()) else "Sanctuary Vendor & Repairs",
					"pos": pos,
				})
			elif script_file == "bank_npc.gd":
				var bid: String = str(props.get("bank_id", "sanctuary_vault"))
				var bname: String = str(props.get("display_name", "Vault Keeper"))
				var dlg_b: NpcDialogueConfig = DialogueRegistry.get_dialogue(bid)
				schem.npcs.append({
					"kind": "bank",
					"npc_id": bid,
					"display_name": dlg_b.display_name if (dlg_b != null and not dlg_b.display_name.is_empty()) else bname,
					"subtitle": dlg_b.subtitle if (dlg_b != null and not dlg_b.subtitle.is_empty()) else "Personal Sanctuary Vault",
					"pos": pos,
				})
			elif script_file == "quest_npc.gd":
				var qid: String = str(props.get("npc_id", "expedition_commander"))
				var qname: String = str(props.get("display_name", "Expedition Commander"))
				var dlg_q: NpcDialogueConfig = DialogueRegistry.get_dialogue(qid)
				var sub: String = dlg_q.subtitle if (dlg_q != null and not dlg_q.subtitle.is_empty()) else "Expedition NPC"
				var is_trainer: bool = qid.begins_with("trainer_") or sub.to_lower().contains("trainer")
				schem.npcs.append({
					"kind": "trainer" if is_trainer else "quest_npc",
					"npc_id": qid,
					"display_name": dlg_q.display_name if (dlg_q != null and not dlg_q.display_name.is_empty()) else qname,
					"subtitle": sub,
					"pos": pos,
				})
		elif parent_leaf == "CraftingStations" and script_file == "crafting_station.gd":
			var sid: String = str(props.get("station_id", "anvil"))
			var pid: String = str(props.get("profession_id", "smithing"))
			var sname: String = str(props.get("display_name", "Crafting Station"))
			schem.stations.append({
				"station_id": sid,
				"profession_id": pid,
				"display_name": sname,
				"short_label": str(props.get("short_label", sname)),
				"pos": pos,
			})
		elif parent_leaf == "FishingPools" and script_file == "fishing_pool.gd":
			var puid: String = str(props.get("pool_uid", node_name))
			var fcfg: FishingPoolConfig = props.get("config", null) as FishingPoolConfig
			var fish_names: Array[String] = []
			if fcfg != null:
				for fiid: String in [fcfg.fish_1_item_id, fcfg.fish_2_item_id]:
					if not fiid.is_empty():
						var ic: ItemConfig = ItemRegistry.get_item(fiid)
						fish_names.append(ic.display_name if ic != null else fiid.replace("_", " ").capitalize())
			schem.fishing_pools.append({
				"pool_uid": puid,
				"display_name": fcfg.display_name if fcfg != null else "Fishing Pool",
				"required_tool_tier": fcfg.required_tool_tier if fcfg != null else 0,
				"pool_color": fcfg.pool_color if fcfg != null else Color(0.28, 0.72, 0.88, 1.0),
				"fish_names": fish_names,
				"pos": pos,
			})
		elif parent_leaf == "GatheringNodes" and script_file == "gathering_node.gd":
			var nuid: String = str(props.get("node_uid", node_name))
			var gcfg: GatheringNodeConfig = props.get("config", null) as GatheringNodeConfig
			schem.gathering_nodes.append({
				"node_uid": nuid,
				"display_name": gcfg.display_name if gcfg != null else "Resource Node",
				"profession_id": gcfg.profession_id if gcfg != null else "mining",
				"required_tool_tier": gcfg.required_tool_tier if gcfg != null else 0,
				"node_color": gcfg.node_color if gcfg != null else Color(0.32, 0.88, 0.54, 1.0),
				"pos": pos,
			})
		elif parent_leaf == "Caches" and script_file == "explorer_cache.gd":
			var cuid: String = str(props.get("cache_uid", node_name))
			var ccfg: ExplorerCacheConfig = props.get("config", null) as ExplorerCacheConfig
			schem.caches.append({
				"cache_uid": cuid,
				"display_name": ccfg.display_name if ccfg != null else "Explorer Supply Cache",
				"cooldown_sec": int(roundf(ccfg.personal_cooldown_sec)) if ccfg != null else 180,
				"pos": pos,
			})
		elif parent_leaf == "Landmarks" and script_file == "lore_landmark.gd":
			var lid: String = str(props.get("landmark_id", ""))
			var lcfg: LoreLandmarkConfig = props.get("config", null) as LoreLandmarkConfig
			if lcfg == null and not lid.is_empty():
				lcfg = LandmarkRegistry.get_landmark(lid)
			if lid.is_empty() and lcfg != null:
				lid = lcfg.landmark_id
			schem.landmarks.append({
				"landmark_id": lid,
				"title": lcfg.title if lcfg != null else "Lore Landmark",
				"short_label": lcfg.short_label if (lcfg != null and not lcfg.short_label.is_empty()) else (lcfg.title if lcfg != null else "Landmark"),
				"subtitle": lcfg.subtitle if lcfg != null else "",
				"discovery_xp": lcfg.discovery_xp if lcfg != null else 35,
				"pos": pos,
			})
		elif parent_leaf == "MobSpawns":
			var mcfg: MobConfig = props.get("mob_config", null) as MobConfig
			if mcfg != null and mcfg.is_boss:
				schem.boss_spawns.append({
					"mob_id": mcfg.mob_id,
					"display_name": mcfg.display_name,
					"level": mcfg.level,
					"pos": pos,
				})


static func _compute_explorable_chunks(
	schem: FloorMapSchematic,
	solid_cells: Array[Vector2i],
	one_way_cells: Array[Vector2i]
) -> Dictionary:
	var solid_lookup: Dictionary = {}
	for cell: Vector2i in solid_cells:
		solid_lookup[cell] = true

	var chunks: Dictionary = {}
	var register_world_pt: Callable = func(wx: float, wy: float) -> void:
		if wx < schem.min_bound_x - 32.0 or wx > schem.max_bound_x + 32.0:
			return
		var cx: int = floori(wx / FOG_CHUNK_WIDTH)
		var cy: int = floori((wy - 24.0) / FOG_CHUNK_HEIGHT)
		chunks["%d,%d" % [cx, cy]] = true

	# Walkable top faces of solid terrain (exclude bedrock under tiles and outer boundary walls).
	for cell: Vector2i in solid_cells:
		if solid_lookup.has(Vector2i(cell.x, cell.y - 1)):
			continue
		var wx: float = (float(cell.x) + 0.5) * TILE_SIZE
		var wy: float = float(cell.y) * TILE_SIZE
		if wx < schem.min_bound_x or wx > schem.max_bound_x:
			continue
		register_world_pt.call(wx, wy)

	# One-way platform decks.
	for cell: Vector2i in one_way_cells:
		var wx: float = (float(cell.x) + 0.5) * TILE_SIZE
		var wy: float = float(cell.y) * TILE_SIZE
		register_world_pt.call(wx, wy)

	# Ladders (sample every 64 px vertically so vertical climb shafts count).
	for lad: Dictionary in schem.ladders:
		var lp: Vector2 = lad["pos"] as Vector2
		var lh: float = float(lad["height_px"])
		var y_off: float = 0.0
		while y_off <= lh + 1.0:
			register_world_pt.call(lp.x, lp.y - y_off)
			y_off += 64.0

	return chunks
