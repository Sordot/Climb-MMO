class_name FloorMapCanvas
extends Control
## Custom Metroidvania side-view schematic canvas with persistent Fog-of-War.
## Renders terrain, ledges, ladders, and pixel-art landmarks (Portals, Vendors, Banks,
## Gathering Nodes, Boss Spawns) inside explored chunks, while ALWAYS rendering
## Party pins (even inside fog of war), Corpse pin, and Local Player pin.

const PAD: float = 16.0
const WORLD_MIN_Y: float = -420.0
const WORLD_MAX_Y: float = 64.0
const ICON_SIZE: float = 16.0
const ICON_HALF: Vector2 = Vector2(8.0, 8.0)

const MAP_ICON_PATHS: Dictionary = {
	"player": "res://assets/icons/map/map_player.png",
	"party": "res://assets/icons/map/map_party.png",
	"vendor": "res://assets/icons/map/map_vendor.png",
	"bank": "res://assets/icons/map/map_bank.png",
	"portal": "res://assets/icons/map/map_portal.png",
	"node": "res://assets/icons/map/map_node.png",
	"cache": "res://assets/icons/map/map_cache.png",
	"landmark": "res://assets/icons/map/map_landmark.png",
	"corpse": "res://assets/icons/map/map_corpse.png",
	"boss": "res://assets/icons/map/map_boss.png",
	"quest_available": "res://assets/icons/ui/quest_available.png",
	"quest_turnin": "res://assets/icons/ui/quest_turnin.png",
	"quest_in_progress": "res://assets/icons/ui/quest_in_progress.png",
}

static var _icon_cache: Dictionary = {}

var floor_node: FloorBase = null
var floor_id: String = ""
## chunk_key ("cx,cy") -> true
var explored_chunks: Dictionary = {}
var local_player_pos: Vector2 = Vector2.ZERO
## Array of [peer_id, x, y, layer_id]
var party_pins: Array = []
var corpse_info: Dictionary = {}
## npc_id -> "turnin" | "available" | "in_progress" | ""
var npc_quest_markers: Dictionary = {}


static func get_map_icon(icon_key: String) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	if _icon_cache.has(icon_key):
		return _icon_cache[icon_key] as Texture2D
	var res_path: String = str(MAP_ICON_PATHS.get(icon_key, ""))
	if res_path.is_empty():
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_icon_cache[icon_key] = tex
	return tex


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.05, 0.06, 0.08, 1.0), true)
	draw_rect(rect, Color(0.20, 0.25, 0.34, 1.0), false, 1.0)

	if not is_instance_valid(floor_node):
		return

	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x - 48.0
	var max_x: float = bounds.y + 48.0
	var world_w: float = maxf(64.0, max_x - min_x)
	var world_h: float = maxf(64.0, WORLD_MAX_Y - WORLD_MIN_Y)

	var draw_w: float = maxf(16.0, size.x - PAD * 2.0)
	var draw_h: float = maxf(16.0, size.y - PAD * 2.0)
	var raw_sx: float = draw_w / world_w
	var raw_sy: float = draw_h / world_h
	# Bounded vertical readability boost keeps wide ~5,400 px bidirectional floors crisp & multi-tiered on the map.
	var scale_x: float = minf(raw_sx, raw_sy)
	var scale_y: float = minf(raw_sy, scale_x * 2.15)

	var offset_x: float = PAD + (draw_w - world_w * scale_x) * 0.5
	var offset_y: float = PAD + (draw_h - world_h * scale_y) * 0.5

	# 1. Draw explored chunk backdrops (unexplored areas stay dark fog of war).
	for key_val: Variant in explored_chunks.keys():
		var parts: PackedStringArray = str(key_val).split(",")
		if parts.size() != 2:
			continue
		var cx: int = int(parts[0])
		var cy: int = int(parts[1])
		var wx0: float = float(cx) * NetworkSession.FOG_CHUNK_WIDTH
		var wy0: float = float(cy) * NetworkSession.FOG_CHUNK_HEIGHT
		var p0: Vector2 = Vector2(offset_x + (wx0 - min_x) * scale_x, offset_y + (wy0 - WORLD_MIN_Y) * scale_y)
		var p1: Vector2 = Vector2(
			offset_x + (wx0 + NetworkSession.FOG_CHUNK_WIDTH - min_x) * scale_x,
			offset_y + (wy0 + NetworkSession.FOG_CHUNK_HEIGHT - WORLD_MIN_Y) * scale_y
		)
		draw_rect(Rect2(p0, p1 - p0), Color(0.14, 0.17, 0.22, 1.0), true)

	# 1b. Highlight Central Safe Hub interval when explored so West Wing <- Hub -> East Wing reads at a glance.
	if floor_node.has_central_hub:
		var hb: Vector2 = floor_node.get_hub_bounds()
		var hub_mid: Vector2 = Vector2((hb.x + hb.y) * 0.5, -32.0)
		if _is_explored(hub_mid):
			var hx0: float = offset_x + (hb.x - min_x) * scale_x
			var hx1: float = offset_x + (hb.y - min_x) * scale_x
			var hy0: float = offset_y + (-220.0 - WORLD_MIN_Y) * scale_y
			var hy1: float = offset_y + (0.0 - WORLD_MIN_Y) * scale_y
			draw_rect(Rect2(Vector2(hx0, hy0), Vector2(hx1 - hx0, hy1 - hy0)), Color(0.92, 0.74, 0.34, 0.11), true)
			draw_line(Vector2(hx0, hy0), Vector2(hx0, hy1), Color(0.92, 0.74, 0.34, 0.36), 1.0)
			draw_line(Vector2(hx1, hy0), Vector2(hx1, hy1), Color(0.92, 0.74, 0.34, 0.36), 1.0)

	# 2. Draw SolidTerrainLayer cells inside explored chunks.
	var solid_layer: TileMapLayer = floor_node.get_solid_tilemap()
	if solid_layer != null:
		var tile_px_x: float = maxf(2.0, 32.0 * scale_x)
		var tile_px_y: float = maxf(2.0, 32.0 * scale_y)
		for cell: Vector2i in solid_layer.get_used_cells():
			var wp: Vector2 = Vector2(float(cell.x) * 32.0 + 16.0, float(cell.y) * 32.0 + 16.0)
			if not _is_explored(wp):
				continue
			var mp: Vector2 = Vector2(
				offset_x + (float(cell.x) * 32.0 - min_x) * scale_x,
				offset_y + (float(cell.y) * 32.0 - WORLD_MIN_Y) * scale_y
			)
			draw_rect(Rect2(mp, Vector2(tile_px_x + 0.5, tile_px_y + 0.5)), Color(0.42, 0.48, 0.56, 1.0), true)

	# 3. Draw OneWayPlatformsLayer ledges inside explored chunks.
	var one_way_layer: TileMapLayer = floor_node.get_one_way_tilemap()
	if one_way_layer != null:
		var tile_w: float = maxf(2.0, 32.0 * scale_x)
		var ledge_h: float = maxf(2.0, 8.0 * scale_y)
		for cell: Vector2i in one_way_layer.get_used_cells():
			var wp: Vector2 = Vector2(float(cell.x) * 32.0 + 16.0, float(cell.y) * 32.0 + 6.0)
			if not _is_explored(wp):
				continue
			var mp: Vector2 = Vector2(
				offset_x + (float(cell.x) * 32.0 - min_x) * scale_x,
				offset_y + (float(cell.y) * 32.0 - WORLD_MIN_Y) * scale_y
			)
			draw_rect(Rect2(mp, Vector2(tile_w + 0.5, ledge_h)), Color(0.48, 0.72, 0.94, 1.0), true)

	# 4. Draw ClimbableLadders inside explored chunks.
	for ladder: ClimbableLadder in floor_node.get_ladders():
		var top_wp: Vector2 = Vector2(ladder.global_position.x, ladder.get_top_y())
		var bot_wp: Vector2 = Vector2(ladder.global_position.x, ladder.get_bottom_y())
		if not _is_explored((top_wp + bot_wp) * 0.5) and not _is_explored(bot_wp):
			continue
		var p_top: Vector2 = Vector2(offset_x + (top_wp.x - min_x) * scale_x, offset_y + (top_wp.y - WORLD_MIN_Y) * scale_y)
		var p_bot: Vector2 = Vector2(offset_x + (bot_wp.x - min_x) * scale_x, offset_y + (bot_wp.y - WORLD_MIN_Y) * scale_y)
		draw_line(p_top, p_bot, Color(0.84, 0.62, 0.34, 1.0), 3.0)

	# 5. Draw Explored Landmarks (Portals, Vendors, Banks, NPCs, Gathering Nodes, Caches, Lore, Boss) with pixel icons.
	var portal_tex: Texture2D = get_map_icon("portal")
	for portal: ZonePortal in floor_node.get_portals():
		if not portal.visible:
			continue
		if not _is_explored(portal.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (portal.global_position.x - min_x) * scale_x,
			offset_y + (portal.global_position.y - 32.0 - WORLD_MIN_Y) * scale_y
		)
		var tint: Color = Color(
			clampf(portal.arch_color.r + 0.16, 0.0, 1.0),
			clampf(portal.arch_color.g + 0.16, 0.0, 1.0),
			clampf(portal.arch_color.b + 0.16, 0.0, 1.0),
			1.0
		)
		_draw_marker(portal_tex, mp, tint, Vector2(10.0, 14.0))

	var vendor_tex: Texture2D = get_map_icon("vendor")
	for vendor: VendorNpc in floor_node.get_vendors():
		if not _is_explored(vendor.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (vendor.global_position.x - min_x) * scale_x,
			offset_y + (vendor.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(vendor_tex, mp, Color.WHITE, Vector2(8.0, 8.0), Color(0.98, 0.82, 0.28, 1.0))
		_draw_npc_quest_pin(vendor.get_npc_id(), mp + Vector2(0.0, -14.0))

	var bank_tex: Texture2D = get_map_icon("bank")
	for bank: BankNpc in floor_node.get_banks():
		if not _is_explored(bank.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (bank.global_position.x - min_x) * scale_x,
			offset_y + (bank.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(bank_tex, mp, Color.WHITE, Vector2(8.0, 8.0), Color(0.54, 0.72, 0.98, 1.0))
		_draw_npc_quest_pin(bank.get_npc_id(), mp + Vector2(0.0, -14.0))

	for qnpc: QuestNpc in floor_node.get_quest_npcs():
		if not _is_explored(qnpc.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (qnpc.global_position.x - min_x) * scale_x,
			offset_y + (qnpc.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		var q_state: String = str(npc_quest_markers.get(qnpc.get_npc_id(), ""))
		if not q_state.is_empty():
			_draw_npc_quest_pin(qnpc.get_npc_id(), mp + Vector2(0.0, -6.0))
		else:
			draw_rect(Rect2(Vector2(floorf(mp.x) - 4.0, floorf(mp.y) - 4.0), Vector2(8.0, 8.0)), Color(0.86, 0.68, 0.36, 1.0), true)

	var node_tex: Texture2D = get_map_icon("node")
	for gnode: GatheringNode in floor_node.get_gathering_nodes():
		if not _is_explored(gnode.global_position + Vector2(0.0, -16.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (gnode.global_position.x - min_x) * scale_x,
			offset_y + (gnode.global_position.y - 16.0 - WORLD_MIN_Y) * scale_y
		)
		var col: Color = gnode.config.node_color if gnode.config != null else Color(0.35, 0.9, 0.55, 1.0)
		var tint: Color = Color(
			clampf(col.r + 0.18, 0.0, 1.0),
			clampf(col.g + 0.18, 0.0, 1.0),
			clampf(col.b + 0.18, 0.0, 1.0),
			1.0
		)
		_draw_marker(node_tex, mp, tint, Vector2(8.0, 8.0), col)

	var cache_tex: Texture2D = get_map_icon("cache")
	for cache: ExplorerCache in floor_node.get_explorer_caches():
		if not _is_explored(cache.global_position + Vector2(0.0, -16.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (cache.global_position.x - min_x) * scale_x,
			offset_y + (cache.global_position.y - 16.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(cache_tex, mp, Color.WHITE, Vector2(8.0, 8.0), Color(1.0, 0.86, 0.32, 1.0))

	var lm_tex: Texture2D = get_map_icon("landmark")
	for lm: LoreLandmark in floor_node.get_lore_landmarks():
		if not _is_explored(lm.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (lm.global_position.x - min_x) * scale_x,
			offset_y + (lm.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(lm_tex, mp, Color.WHITE, Vector2(8.0, 10.0), Color(0.54, 0.88, 1.0, 1.0))

	var boss_tex: Texture2D = get_map_icon("boss")
	for spawn: MobSpawnMarker in floor_node.get_mob_spawn_markers():
		if spawn.mob_config == null or not spawn.mob_config.is_boss:
			continue
		if not _is_explored(spawn.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (spawn.global_position.x - min_x) * scale_x,
			offset_y + (spawn.global_position.y - 32.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(boss_tex, mp, Color.WHITE, Vector2(12.0, 12.0), Color(0.95, 0.25, 0.45, 1.0))

	# 6. Always draw Corpse Pin on the corpse's floor so Ghosts can navigate back.
	if bool(corpse_info.get("is_ghost", false)) and str(corpse_info.get("floor_id", "")) == floor_id:
		var cpos: Vector2 = corpse_info.get("position", Vector2.ZERO) as Vector2
		var cmp: Vector2 = Vector2(
			offset_x + (cpos.x - min_x) * scale_x,
			offset_y + (cpos.y - 18.0 - WORLD_MIN_Y) * scale_y
		)
		var corpse_tex: Texture2D = get_map_icon("corpse")
		_draw_marker(corpse_tex, cmp, Color.WHITE, Vector2(10.0, 10.0), Color(0.48, 0.95, 1.0, 1.0))

	# 7. ALWAYS draw Party Member Pins even inside unexplored Fog of War!
	var party_tex: Texture2D = get_map_icon("party")
	for pin_val: Variant in party_pins:
		var pin: Array = pin_val as Array
		if pin.size() < 4:
			continue
		var p_mp: Vector2 = Vector2(
			offset_x + (float(pin[1]) - min_x) * scale_x,
			offset_y + (float(pin[2]) - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(party_tex, p_mp, Color.WHITE, Vector2(10.0, 10.0), Color(0.32, 0.96, 0.52, 1.0))

	# 8. Draw Local Player Pin on top.
	var lmp: Vector2 = Vector2(
		offset_x + (local_player_pos.x - min_x) * scale_x,
		offset_y + (local_player_pos.y - 24.0 - WORLD_MIN_Y) * scale_y
	)
	var player_tex: Texture2D = get_map_icon("player")
	_draw_marker(player_tex, lmp, Color.WHITE, Vector2(10.0, 10.0), Color(1.0, 0.95, 0.42, 1.0))


func _draw_npc_quest_pin(npc_id: String, center: Vector2) -> void:
	var state: String = str(npc_quest_markers.get(npc_id, ""))
	if state.is_empty():
		return
	var key: String = "quest_%s" % state
	var tex: Texture2D = get_map_icon(key)
	var fallback_col: Color = Color(1.0, 0.88, 0.32, 1.0) if state != "in_progress" else Color(0.76, 0.82, 0.90, 1.0)
	_draw_marker(tex, center, Color.WHITE, Vector2(8.0, 10.0), fallback_col)


func _draw_marker(tex: Texture2D, center: Vector2, modulate_col: Color, fallback_size: Vector2, fallback_col: Color = Color.WHITE) -> void:
	var snapped: Vector2 = Vector2(floorf(center.x), floorf(center.y))
	if tex != null:
		draw_texture(tex, snapped - ICON_HALF, modulate_col)
	else:
		var fc: Color = fallback_col if fallback_col != Color.WHITE else modulate_col
		draw_rect(Rect2(snapped - fallback_size * 0.5, fallback_size), fc, true)


func _is_explored(world_pos: Vector2) -> bool:
	var cx: int = floori(world_pos.x / NetworkSession.FOG_CHUNK_WIDTH)
	var cy: int = floori((world_pos.y - 24.0) / NetworkSession.FOG_CHUNK_HEIGHT)
	return explored_chunks.has("%d,%d" % [cx, cy])
