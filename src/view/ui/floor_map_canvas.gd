class_name FloorMapCanvas
extends Control
## Scrollable Metroidvania side-view schematic canvas with persistent Fog-of-War (Slice 0.15).
## Displays a readable horizontal viewport window (~3,840 px wide) across wide ~10,000 px floors,
## supporting click-and-drag panning, scrollbar scrubbing, auto-centering on open, and strict
## viewport clipping + dirty-flagged redraws (zero idle redraws, zero queue_free() churn).

const PAD: float = 16.0
const SCROLLBAR_STRIP_H: float = 14.0
const WORLD_MIN_Y: float = -420.0
const WORLD_MAX_Y: float = 64.0
const VIEW_WORLD_WIDTH: float = 3840.0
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

var _view_center_x: float = 0.0
var _has_centered: bool = false
var _last_scale_x: float = 0.22
var _is_dragging_map: bool = false
var _is_dragging_bar: bool = false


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
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func reset_interaction_state() -> void:
	_is_dragging_map = false
	_is_dragging_bar = false


func center_on_player() -> void:
	_view_center_x = _clamp_view_center(local_player_pos.x)
	_has_centered = true
	queue_redraw()


func pan_by_world_dx(dx_world: float) -> bool:
	if not is_instance_valid(floor_node) or absf(dx_world) < 0.01:
		return false
	var next_cx: float = _clamp_view_center(_view_center_x + dx_world)
	if absf(next_cx - _view_center_x) < 0.25:
		return false
	_view_center_x = next_cx
	_has_centered = true
	queue_redraw()
	return true


func is_scrollable() -> bool:
	if not is_instance_valid(floor_node):
		return false
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var world_w: float = (bounds.y + 48.0) - (bounds.x - 48.0)
	return world_w > VIEW_WORLD_WIDTH + 16.0


func get_view_window() -> Vector2:
	if not is_instance_valid(floor_node):
		return Vector2(-1920.0, 1920.0)
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x - 48.0
	var max_x: float = bounds.y + 48.0
	var world_w: float = maxf(64.0, max_x - min_x)
	var view_w: float = minf(VIEW_WORLD_WIDTH, world_w)
	var cx: float = _clamp_view_center(_view_center_x if _has_centered else local_player_pos.x)
	return Vector2(cx - view_w * 0.5, cx + view_w * 0.5)


func _clamp_view_center(target_cx: float) -> float:
	if not is_instance_valid(floor_node):
		return target_cx
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x - 48.0
	var max_x: float = bounds.y + 48.0
	var world_w: float = maxf(64.0, max_x - min_x)
	var view_w: float = minf(VIEW_WORLD_WIDTH, world_w)
	var half_v: float = view_w * 0.5
	var lo: float = min_x + half_v
	var hi: float = max_x - half_v
	if lo >= hi:
		return (min_x + max_x) * 0.5
	return clampf(target_cx, lo, hi)


func _scrub_bar_to_mouse_x(mouse_x: float) -> void:
	if not is_instance_valid(floor_node):
		return
	var rail_l: float = PAD
	var rail_w: float = maxf(32.0, size.x - PAD * 2.0)
	var t: float = clampf((mouse_x - rail_l) / rail_w, 0.0, 1.0)
	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var min_x: float = bounds.x - 48.0
	var max_x: float = bounds.y + 48.0
	var next_cx: float = _clamp_view_center(lerpf(min_x, max_x, t))
	if absf(next_cx - _view_center_x) >= 0.25:
		_view_center_x = next_cx
		_has_centered = true
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not is_instance_valid(floor_node):
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if is_scrollable() and mb.position.y >= size.y - SCROLLBAR_STRIP_H - 6.0:
					_is_dragging_bar = true
					_is_dragging_map = false
					_scrub_bar_to_mouse_x(mb.position.x)
				elif is_scrollable():
					_is_dragging_map = true
					_is_dragging_bar = false
			else:
				_is_dragging_map = false
				_is_dragging_bar = false
			accept_event()
		elif mb.pressed and is_scrollable():
			if mb.button_index == MOUSE_BUTTON_WHEEL_LEFT or mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				pan_by_world_dx(-360.0)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_RIGHT or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				pan_by_world_dx(360.0)
				accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_dragging_bar:
			_scrub_bar_to_mouse_x(mm.position.x)
			accept_event()
		elif _is_dragging_map:
			var dx_world: float = -mm.relative.x / maxf(0.02, _last_scale_x)
			pan_by_world_dx(dx_world)
			accept_event()


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.05, 0.06, 0.08, 1.0), true)
	draw_rect(rect, Color(0.20, 0.25, 0.34, 1.0), false, 1.0)

	if not is_instance_valid(floor_node):
		return

	var bounds: Vector2 = floor_node.get_horizontal_bounds()
	var full_min_x: float = bounds.x - 48.0
	var full_max_x: float = bounds.y + 48.0
	var full_world_w: float = maxf(64.0, full_max_x - full_min_x)
	var scrollable: bool = full_world_w > VIEW_WORLD_WIDTH + 16.0
	var view_w: float = minf(VIEW_WORLD_WIDTH, full_world_w)
	if not _has_centered:
		_view_center_x = _clamp_view_center(local_player_pos.x)
		_has_centered = true
	else:
		_view_center_x = _clamp_view_center(_view_center_x)

	var view_min_x: float = _view_center_x - view_w * 0.5
	var view_max_x: float = _view_center_x + view_w * 0.5
	var world_h: float = maxf(64.0, WORLD_MAX_Y - WORLD_MIN_Y)

	var bottom_reserve: float = SCROLLBAR_STRIP_H if scrollable else 0.0
	var draw_w: float = maxf(16.0, size.x - PAD * 2.0)
	var draw_h: float = maxf(16.0, size.y - PAD * 2.0 - bottom_reserve)
	var raw_sx: float = draw_w / view_w
	var raw_sy: float = draw_h / world_h
	var scale_x: float = minf(raw_sx, raw_sy)
	var scale_y: float = minf(raw_sy, scale_x * 2.15)
	_last_scale_x = scale_x

	var offset_x: float = PAD + (draw_w - view_w * scale_x) * 0.5
	var offset_y: float = PAD + (draw_h - world_h * scale_y) * 0.5
	var cull_pad_world: float = 96.0

	# 1. Draw explored chunk backdrops (clipped to visible window).
	for key_val: Variant in explored_chunks.keys():
		var parts: PackedStringArray = str(key_val).split(",")
		if parts.size() != 2:
			continue
		var cx: int = int(parts[0])
		var cy: int = int(parts[1])
		var wx0: float = float(cx) * NetworkSession.FOG_CHUNK_WIDTH
		var wx1: float = wx0 + NetworkSession.FOG_CHUNK_WIDTH
		if wx1 < view_min_x or wx0 > view_max_x:
			continue
		var wy0: float = float(cy) * NetworkSession.FOG_CHUNK_HEIGHT
		var cl_wx0: float = maxf(wx0, view_min_x)
		var cl_wx1: float = minf(wx1, view_max_x)
		var p0: Vector2 = Vector2(offset_x + (cl_wx0 - view_min_x) * scale_x, offset_y + (wy0 - WORLD_MIN_Y) * scale_y)
		var p1: Vector2 = Vector2(
			offset_x + (cl_wx1 - view_min_x) * scale_x,
			offset_y + (wy0 + NetworkSession.FOG_CHUNK_HEIGHT - WORLD_MIN_Y) * scale_y
		)
		draw_rect(Rect2(p0, p1 - p0), Color(0.14, 0.17, 0.22, 1.0), true)

	# 1b. Highlight Central Safe Hub interval when explored & visible in window.
	if floor_node.has_central_hub:
		var hb: Vector2 = floor_node.get_hub_bounds()
		if hb.y >= view_min_x and hb.x <= view_max_x:
			var hub_mid: Vector2 = Vector2((hb.x + hb.y) * 0.5, -32.0)
			if _is_explored(hub_mid):
				var cl_hx0: float = maxf(hb.x, view_min_x)
				var cl_hx1: float = minf(hb.y, view_max_x)
				var hx0: float = offset_x + (cl_hx0 - view_min_x) * scale_x
				var hx1: float = offset_x + (cl_hx1 - view_min_x) * scale_x
				var hy0: float = offset_y + (-220.0 - WORLD_MIN_Y) * scale_y
				var hy1: float = offset_y + (0.0 - WORLD_MIN_Y) * scale_y
				draw_rect(Rect2(Vector2(hx0, hy0), Vector2(hx1 - hx0, hy1 - hy0)), Color(0.92, 0.74, 0.34, 0.11), true)
				if hb.x >= view_min_x:
					draw_line(Vector2(hx0, hy0), Vector2(hx0, hy1), Color(0.92, 0.74, 0.34, 0.36), 1.0)
				if hb.y <= view_max_x:
					draw_line(Vector2(hx1, hy0), Vector2(hx1, hy1), Color(0.92, 0.74, 0.34, 0.36), 1.0)

	# 2. Draw SolidTerrainLayer cells inside explored chunks & visible window.
	var solid_layer: TileMapLayer = floor_node.get_solid_tilemap()
	if solid_layer != null:
		var tile_px_x: float = maxf(2.0, 32.0 * scale_x)
		var tile_px_y: float = maxf(2.0, 32.0 * scale_y)
		for cell: Vector2i in solid_layer.get_used_cells():
			var wx: float = float(cell.x) * 32.0
			if wx + 32.0 < view_min_x or wx > view_max_x:
				continue
			var wp: Vector2 = Vector2(wx + 16.0, float(cell.y) * 32.0 + 16.0)
			if not _is_explored(wp):
				continue
			var mp: Vector2 = Vector2(
				offset_x + (wx - view_min_x) * scale_x,
				offset_y + (float(cell.y) * 32.0 - WORLD_MIN_Y) * scale_y
			)
			draw_rect(Rect2(mp, Vector2(tile_px_x + 0.5, tile_px_y + 0.5)), Color(0.42, 0.48, 0.56, 1.0), true)

	# 3. Draw OneWayPlatformsLayer ledges inside explored chunks & visible window.
	var one_way_layer: TileMapLayer = floor_node.get_one_way_tilemap()
	if one_way_layer != null:
		var tile_w: float = maxf(2.0, 32.0 * scale_x)
		var ledge_h: float = maxf(2.0, 8.0 * scale_y)
		for cell: Vector2i in one_way_layer.get_used_cells():
			var wx: float = float(cell.x) * 32.0
			if wx + 32.0 < view_min_x or wx > view_max_x:
				continue
			var wp: Vector2 = Vector2(wx + 16.0, float(cell.y) * 32.0 + 6.0)
			if not _is_explored(wp):
				continue
			var mp: Vector2 = Vector2(
				offset_x + (wx - view_min_x) * scale_x,
				offset_y + (float(cell.y) * 32.0 - WORLD_MIN_Y) * scale_y
			)
			draw_rect(Rect2(mp, Vector2(tile_w + 0.5, ledge_h)), Color(0.48, 0.72, 0.94, 1.0), true)

	# 4. Draw ClimbableLadders inside explored chunks & visible window.
	for ladder: ClimbableLadder in floor_node.get_ladders():
		var lx: float = ladder.global_position.x
		if lx < view_min_x - cull_pad_world or lx > view_max_x + cull_pad_world:
			continue
		var top_wp: Vector2 = Vector2(lx, ladder.get_top_y())
		var bot_wp: Vector2 = Vector2(lx, ladder.get_bottom_y())
		if not _is_explored((top_wp + bot_wp) * 0.5) and not _is_explored(bot_wp):
			continue
		var p_top: Vector2 = Vector2(offset_x + (top_wp.x - view_min_x) * scale_x, offset_y + (top_wp.y - WORLD_MIN_Y) * scale_y)
		var p_bot: Vector2 = Vector2(offset_x + (bot_wp.x - view_min_x) * scale_x, offset_y + (bot_wp.y - WORLD_MIN_Y) * scale_y)
		draw_line(p_top, p_bot, Color(0.84, 0.62, 0.34, 1.0), 3.0)

	# 5. Draw Explored Landmarks & POIs within visible window.
	var portal_tex: Texture2D = get_map_icon("portal")
	for portal: ZonePortal in floor_node.get_portals():
		if not portal.visible:
			continue
		var px: float = portal.global_position.x
		if px < view_min_x - cull_pad_world or px > view_max_x + cull_pad_world:
			continue
		if not _is_explored(portal.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (px - view_min_x) * scale_x,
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
		var vx: float = vendor.global_position.x
		if vx < view_min_x - cull_pad_world or vx > view_max_x + cull_pad_world:
			continue
		if not _is_explored(vendor.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (vx - view_min_x) * scale_x,
			offset_y + (vendor.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(vendor_tex, mp, Color.WHITE, Vector2(8.0, 8.0), Color(0.98, 0.82, 0.28, 1.0))
		_draw_npc_quest_pin(vendor.get_npc_id(), mp + Vector2(0.0, -14.0))

	var bank_tex: Texture2D = get_map_icon("bank")
	for bank: BankNpc in floor_node.get_banks():
		var bx: float = bank.global_position.x
		if bx < view_min_x - cull_pad_world or bx > view_max_x + cull_pad_world:
			continue
		if not _is_explored(bank.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (bx - view_min_x) * scale_x,
			offset_y + (bank.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(bank_tex, mp, Color.WHITE, Vector2(8.0, 8.0), Color(0.54, 0.72, 0.98, 1.0))
		_draw_npc_quest_pin(bank.get_npc_id(), mp + Vector2(0.0, -14.0))

	for qnpc: QuestNpc in floor_node.get_quest_npcs():
		var qx: float = qnpc.global_position.x
		if qx < view_min_x - cull_pad_world or qx > view_max_x + cull_pad_world:
			continue
		if not _is_explored(qnpc.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (qx - view_min_x) * scale_x,
			offset_y + (qnpc.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		var q_state: String = str(npc_quest_markers.get(qnpc.get_npc_id(), ""))
		if not q_state.is_empty():
			_draw_npc_quest_pin(qnpc.get_npc_id(), mp + Vector2(0.0, -6.0))
		else:
			draw_rect(Rect2(Vector2(floorf(mp.x) - 4.0, floorf(mp.y) - 4.0), Vector2(8.0, 8.0)), Color(0.86, 0.68, 0.36, 1.0), true)

	var node_tex: Texture2D = get_map_icon("node")
	for gnode: GatheringNode in floor_node.get_gathering_nodes():
		var gx: float = gnode.global_position.x
		if gx < view_min_x - cull_pad_world or gx > view_max_x + cull_pad_world:
			continue
		if not _is_explored(gnode.global_position + Vector2(0.0, -16.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (gx - view_min_x) * scale_x,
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
		var cx_pos: float = cache.global_position.x
		if cx_pos < view_min_x - cull_pad_world or cx_pos > view_max_x + cull_pad_world:
			continue
		if not _is_explored(cache.global_position + Vector2(0.0, -16.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (cx_pos - view_min_x) * scale_x,
			offset_y + (cache.global_position.y - 16.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(cache_tex, mp, Color.WHITE, Vector2(8.0, 8.0), Color(1.0, 0.86, 0.32, 1.0))

	var lm_tex: Texture2D = get_map_icon("landmark")
	for lm: LoreLandmark in floor_node.get_lore_landmarks():
		var lx_pos: float = lm.global_position.x
		if lx_pos < view_min_x - cull_pad_world or lx_pos > view_max_x + cull_pad_world:
			continue
		if not _is_explored(lm.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (lx_pos - view_min_x) * scale_x,
			offset_y + (lm.global_position.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(lm_tex, mp, Color.WHITE, Vector2(8.0, 10.0), Color(0.54, 0.88, 1.0, 1.0))

	var boss_tex: Texture2D = get_map_icon("boss")
	for spawn: MobSpawnMarker in floor_node.get_mob_spawn_markers():
		if spawn.mob_config == null or not spawn.mob_config.is_boss:
			continue
		var sx_pos: float = spawn.global_position.x
		if sx_pos < view_min_x - cull_pad_world or sx_pos > view_max_x + cull_pad_world:
			continue
		if not _is_explored(spawn.global_position + Vector2(0.0, -24.0)):
			continue
		var mp: Vector2 = Vector2(
			offset_x + (sx_pos - view_min_x) * scale_x,
			offset_y + (spawn.global_position.y - 32.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(boss_tex, mp, Color.WHITE, Vector2(12.0, 12.0), Color(0.95, 0.25, 0.45, 1.0))

	# 6. Always draw Corpse Pin on the corpse's floor when inside visible window.
	if bool(corpse_info.get("is_ghost", false)) and str(corpse_info.get("floor_id", "")) == floor_id:
		var cpos: Vector2 = corpse_info.get("position", Vector2.ZERO) as Vector2
		if cpos.x >= view_min_x - cull_pad_world and cpos.x <= view_max_x + cull_pad_world:
			var cmp: Vector2 = Vector2(
				offset_x + (cpos.x - view_min_x) * scale_x,
				offset_y + (cpos.y - 18.0 - WORLD_MIN_Y) * scale_y
			)
			var corpse_tex: Texture2D = get_map_icon("corpse")
			_draw_marker(corpse_tex, cmp, Color.WHITE, Vector2(10.0, 10.0), Color(0.48, 0.95, 1.0, 1.0))

	# 7. ALWAYS draw Party Member Pins even inside unexplored Fog of War (when inside window).
	var party_tex: Texture2D = get_map_icon("party")
	for pin_val: Variant in party_pins:
		var pin: Array = pin_val as Array
		if pin.size() < 4:
			continue
		var pin_x: float = float(pin[1])
		if pin_x < view_min_x - cull_pad_world or pin_x > view_max_x + cull_pad_world:
			continue
		var p_mp: Vector2 = Vector2(
			offset_x + (pin_x - view_min_x) * scale_x,
			offset_y + (float(pin[2]) - 24.0 - WORLD_MIN_Y) * scale_y
		)
		_draw_marker(party_tex, p_mp, Color.WHITE, Vector2(10.0, 10.0), Color(0.32, 0.96, 0.52, 1.0))

	# 8. Draw Local Player Pin on top (when inside window).
	if local_player_pos.x >= view_min_x - cull_pad_world and local_player_pos.x <= view_max_x + cull_pad_world:
		var lmp: Vector2 = Vector2(
			offset_x + (local_player_pos.x - view_min_x) * scale_x,
			offset_y + (local_player_pos.y - 24.0 - WORLD_MIN_Y) * scale_y
		)
		var player_tex: Texture2D = get_map_icon("player")
		_draw_marker(player_tex, lmp, Color.WHITE, Vector2(10.0, 10.0), Color(1.0, 0.95, 0.42, 1.0))

	# 9. Thin bottom scrollbar / full-floor minimap indicator (wide floors only).
	if scrollable:
		_draw_scrollbar(full_min_x, full_max_x, view_min_x, view_max_x)


func _draw_scrollbar(full_min_x: float, full_max_x: float, view_min_x: float, view_max_x: float) -> void:
	var full_w: float = maxf(64.0, full_max_x - full_min_x)
	var rail_x: float = PAD
	var rail_w: float = maxf(32.0, size.x - PAD * 2.0)
	var rail_h: float = 6.0
	var rail_y: float = size.y - rail_h - 5.0

	draw_rect(Rect2(Vector2(rail_x, rail_y), Vector2(rail_w, rail_h)), Color(0.09, 0.11, 0.16, 0.95), true)
	draw_rect(Rect2(Vector2(rail_x, rail_y), Vector2(rail_w, rail_h)), Color(0.24, 0.30, 0.40, 0.90), false, 1.0)

	# Central Hub marker on full-floor rail
	if floor_node.has_central_hub:
		var hb: Vector2 = floor_node.get_hub_bounds()
		var h0: float = rail_x + clampf((hb.x - full_min_x) / full_w, 0.0, 1.0) * rail_w
		var h1: float = rail_x + clampf((hb.y - full_min_x) / full_w, 0.0, 1.0) * rail_w
		draw_rect(Rect2(Vector2(h0, rail_y + 1.0), Vector2(maxf(3.0, h1 - h0), rail_h - 2.0)), Color(0.92, 0.74, 0.34, 0.42), true)

	# Current visible viewport thumb
	var t0: float = clampf((view_min_x - full_min_x) / full_w, 0.0, 1.0)
	var t1: float = clampf((view_max_x - full_min_x) / full_w, 0.0, 1.0)
	var thumb_x: float = rail_x + t0 * rail_w
	var thumb_w: float = maxf(22.0, (t1 - t0) * rail_w)
	var thumb_col: Color = Color(0.46, 0.66, 0.88, 0.72) if (_is_dragging_bar or _is_dragging_map) else Color(0.36, 0.50, 0.68, 0.58)
	draw_rect(Rect2(Vector2(thumb_x, rail_y), Vector2(thumb_w, rail_h)), thumb_col, true)
	draw_rect(Rect2(Vector2(thumb_x, rail_y), Vector2(thumb_w, rail_h)), Color(0.68, 0.82, 0.98, 0.88), false, 1.0)

	# Bright local player pip on the full-floor rail so you always see where you are relative to the panned window
	var pt: float = clampf((local_player_pos.x - full_min_x) / full_w, 0.0, 1.0)
	var px: float = rail_x + pt * rail_w
	draw_rect(Rect2(Vector2(floorf(px) - 2.0, rail_y - 1.0), Vector2(4.0, rail_h + 2.0)), Color(1.0, 0.92, 0.40, 1.0), true)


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
