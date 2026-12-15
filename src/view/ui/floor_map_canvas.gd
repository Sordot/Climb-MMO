class_name FloorMapCanvas
extends Control
## Custom Metroidvania side-view schematic canvas with persistent Fog-of-War.
## Renders terrain, ledges, ladders, portals, NPCs, and gathering nodes inside explored chunks,
## and ALWAYS renders party pins (even inside fog of war) plus local player & corpse pins.

const PAD: float = 16.0
const WORLD_MIN_Y: float = -420.0
const WORLD_MAX_Y: float = 64.0

var floor_node: FloorBase = null
var floor_id: String = ""
## chunk_key ("cx,cy") -> true
var explored_chunks: Dictionary = {}
var local_player_pos: Vector2 = Vector2.ZERO
## Array of [peer_id, x, y, layer_id]
var party_pins: Array = []
var corpse_info: Dictionary = {}


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.05, 0.06, 0.08, 1.0), true)

	if not is_instance_valid(floor_node):
		return

	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x - 48.0
	var max_x: float = bounds.y + 48.0
	var world_w: float = maxf(64.0, max_x - min_x)
	var world_h: float = maxf(64.0, WORLD_MAX_Y - WORLD_MIN_Y)

	var draw_w: float = maxf(16.0, size.x - PAD * 2.0)
	var draw_h: float = maxf(16.0, size.y - PAD * 2.0)
	var scale_x: float = draw_w / world_w
	var scale_y: float = draw_h / world_h
	var scale_uniform: float = minf(scale_x, scale_y)

	var offset_x: float = PAD + (draw_w - world_w * scale_uniform) * 0.5
	var offset_y: float = PAD + (draw_h - world_h * scale_uniform) * 0.5

	var to_map: Callable = func(wp: Vector2) -> Vector2:
		return Vector2(
			offset_x + (wp.x - min_x) * scale_uniform,
			offset_y + (wp.y - WORLD_MIN_Y) * scale_uniform
		)

	# 1. Draw explored chunk backdrops (unexplored areas stay dark fog of war).
	for key_val: Variant in explored_chunks.keys():
		var parts: PackedStringArray = str(key_val).split(",")
		if parts.size() != 2:
			continue
		var cx: int = int(parts[0])
		var cy: int = int(parts[1])
		var chunk_tl: Vector2 = Vector2(float(cx) * NetworkSession.FOG_CHUNK_WIDTH, float(cy) * NetworkSession.FOG_CHUNK_HEIGHT)
		var p0: Vector2 = to_map.call(chunk_tl) as Vector2
		var p1: Vector2 = to_map.call(chunk_tl + Vector2(NetworkSession.FOG_CHUNK_WIDTH, NetworkSession.FOG_CHUNK_HEIGHT)) as Vector2
		draw_rect(Rect2(p0, p1 - p0), Color(0.14, 0.17, 0.22, 1.0), true)

	# 2. Draw SolidTerrainLayer cells inside explored chunks.
	var solid_layer: TileMapLayer = floor_node.get_solid_tilemap()
	if solid_layer != null:
		var tile_px: float = maxf(2.0, 32.0 * scale_uniform)
		for cell: Vector2i in solid_layer.get_used_cells():
			var wp: Vector2 = Vector2(float(cell.x) * 32.0 + 16.0, float(cell.y) * 32.0 + 16.0)
			if not _is_explored(wp):
				continue
			var mp: Vector2 = to_map.call(Vector2(float(cell.x) * 32.0, float(cell.y) * 32.0)) as Vector2
			draw_rect(Rect2(mp, Vector2(tile_px + 0.5, tile_px + 0.5)), Color(0.42, 0.48, 0.56, 1.0), true)

	# 3. Draw OneWayPlatformsLayer ledges inside explored chunks.
	var one_way_layer: TileMapLayer = floor_node.get_one_way_tilemap()
	if one_way_layer != null:
		var tile_w: float = maxf(2.0, 32.0 * scale_uniform)
		var ledge_h: float = maxf(2.0, 8.0 * scale_uniform)
		for cell: Vector2i in one_way_layer.get_used_cells():
			var wp: Vector2 = Vector2(float(cell.x) * 32.0 + 16.0, float(cell.y) * 32.0 + 6.0)
			if not _is_explored(wp):
				continue
			var mp: Vector2 = to_map.call(Vector2(float(cell.x) * 32.0, float(cell.y) * 32.0)) as Vector2
			draw_rect(Rect2(mp, Vector2(tile_w + 0.5, ledge_h)), Color(0.48, 0.72, 0.94, 1.0), true)

	# 4. Draw ClimbableLadders inside explored chunks.
	for ladder: ClimbableLadder in floor_node.get_ladders():
		var top_wp: Vector2 = Vector2(ladder.global_position.x, ladder.get_top_y())
		var bot_wp: Vector2 = Vector2(ladder.global_position.x, ladder.get_bottom_y())
		if not _is_explored((top_wp + bot_wp) * 0.5) and not _is_explored(bot_wp):
			continue
		draw_line(to_map.call(top_wp) as Vector2, to_map.call(bot_wp) as Vector2, Color(0.84, 0.62, 0.34, 1.0), 3.0)

	# 5. Draw Landmarks (Portals, NPCs, Gathering Nodes) once uncovered.
	for portal: ZonePortal in floor_node.get_portals():
		if not _is_explored(portal.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = to_map.call(portal.global_position + Vector2(0.0, -32.0)) as Vector2
		draw_rect(Rect2(mp - Vector2(5.0, 7.0), Vector2(10.0, 14.0)), portal.arch_color, true)

	for vendor: VendorNpc in floor_node.get_vendors():
		if not _is_explored(vendor.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = to_map.call(vendor.global_position + Vector2(0.0, -24.0)) as Vector2
		draw_rect(Rect2(mp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.98, 0.82, 0.28, 1.0), true)

	for gnode: GatheringNode in floor_node.get_gathering_nodes():
		if not _is_explored(gnode.global_position + Vector2(0.0, -16.0)):
			continue
		var mp: Vector2 = to_map.call(gnode.global_position + Vector2(0.0, -12.0)) as Vector2
		var col: Color = gnode.config.node_color if gnode.config != null else Color(0.35, 0.9, 0.55, 1.0)
		draw_circle(mp, 4.0, col)

	# 6. Always draw Corpse Pin on the corpse's floor so Ghosts can navigate back.
	if bool(corpse_info.get("is_ghost", false)) and str(corpse_info.get("floor_id", "")) == floor_id:
		var cpos: Vector2 = corpse_info.get("position", Vector2.ZERO) as Vector2
		var cmp: Vector2 = to_map.call(cpos + Vector2(0.0, -16.0)) as Vector2
		draw_line(cmp + Vector2(-6.0, -6.0), cmp + Vector2(6.0, 6.0), Color(0.48, 0.95, 1.0, 1.0), 2.0)
		draw_line(cmp + Vector2(6.0, -6.0), cmp + Vector2(-6.0, 6.0), Color(0.48, 0.95, 1.0, 1.0), 2.0)

	# 7. ALWAYS draw Party Member Pins even inside unexplored Fog of War!
	for pin_val: Variant in party_pins:
		var pin: Array = pin_val as Array
		if pin.size() < 4:
			continue
		var p_wp: Vector2 = Vector2(float(pin[1]), float(pin[2]) - 24.0)
		var p_mp: Vector2 = to_map.call(p_wp) as Vector2
		draw_circle(p_mp, 5.5, Color(0.32, 0.96, 0.52, 1.0))
		draw_arc(p_mp, 7.5, 0.0, TAU, 16, Color.WHITE, 1.2)

	# 8. Draw Local Player Pin on top.
	var lmp: Vector2 = to_map.call(local_player_pos + Vector2(0.0, -24.0)) as Vector2
	draw_circle(lmp, 5.0, Color(1.0, 0.95, 0.42, 1.0))
	draw_arc(lmp, 7.5, 0.0, TAU, 16, Color.WHITE, 1.5)


func _is_explored(world_pos: Vector2) -> bool:
	var cx: int = floori(world_pos.x / NetworkSession.FOG_CHUNK_WIDTH)
	var cy: int = floori((world_pos.y - 24.0) / NetworkSession.FOG_CHUNK_HEIGHT)
	return explored_chunks.has("%d,%d" % [cx, cy])
