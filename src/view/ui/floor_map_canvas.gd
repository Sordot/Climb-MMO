class_name FloorMapCanvas
extends Control
## Interactive Multi-Floor Metroidvania World Atlas Canvas (Slice 0.29).
## Renders purely from cached FloorMapSchematic data (zero inactive scene spawning),
## supporting 1.0x..3.0x cursor-anchored zoom, drag/keyboard/scrollbar panning,
## < 6 px click-vs-drag Portal browsing, Unexplored Floor Veil, category layer filters,
## live cursor sub-region tracking, and TooltipOverlay.show_rich() pin hover cards.

signal portal_clicked(target_floor_id: String)
signal zoom_changed(new_zoom: float)
signal cursor_region_changed(region_text: String)

const PAD: float = 14.0
const SCROLLBAR_STRIP_H: float = 14.0
const WORLD_MIN_Y: float = -392.0
const WORLD_MAX_Y: float = 68.0
const BASE_VIEW_WORLD_WIDTH: float = 4096.0
const MIN_ZOOM: float = 1.0
const MAX_ZOOM: float = 3.0
const ZOOM_STEP: float = 0.25
const ICON_SIZE: float = 16.0
const ICON_HALF: Vector2 = Vector2(8.0, 8.0)
const PIN_HIT_RADIUS: float = 11.5
const PORTAL_CLICK_MAX_DRAG_PX: float = 6.0

const MAP_ICON_PATHS: Dictionary = {
	"player": "res://assets/icons/map/map_player.png",
	"party": "res://assets/icons/map/map_party.png",
	"vendor": "res://assets/icons/map/map_vendor.png",
	"bank": "res://assets/icons/map/map_bank.png",
	"portal": "res://assets/icons/map/map_portal.png",
	"station": "res://assets/icons/map/map_station.png",
	"fishing": "res://assets/icons/map/map_fishing.png",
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

var schematic: FloorMapSchematic = null
var viewed_floor_id: String = ""
var active_player_floor_id: String = ""
## chunk_key ("cx,cy") -> true
var explored_chunks: Dictionary = {}
## landmark_id -> true
var discovered_landmarks: Dictionary = {}
var local_player_pos: Vector2 = Vector2.ZERO
var local_layer_id: String = "hub"
## Array of [peer_id, x, y, layer_id] for viewed_floor_id
var party_pins: Array = []
var corpse_info: Dictionary = {}
## npc_id -> "turnin" | "available" | "in_progress" | ""
var npc_quest_markers: Dictionary = {}
## Full quests payload (for rich NPC quest titles in hover tooltips)
var quests_payload: Dictionary = {}
## Layer filter toggles: npcs, stations, portals, resources, caches_lore
var active_filters: Dictionary = {
	"npcs": true,
	"stations": true,
	"portals": true,
	"resources": true,
	"caches_lore": true,
}
var is_unexplored_floor: bool = false

var _zoom: float = 1.0
var _view_center_x: float = 0.0
var _has_centered: bool = false
var _last_scale_x: float = 0.22
var _is_pressing_map: bool = false
var _is_dragging_map: bool = false
var _is_dragging_bar: bool = false
var _mouse_down_pos: Vector2 = Vector2.ZERO
var _pointer_travel_px: float = 0.0

## Flat hit-test list populated strictly inside _draw() (zero child node churn).
var _drawn_pins: Array[Dictionary] = []
var _hovered_pin_uid: String = ""
var _last_cursor_region: String = ""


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
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_exited() -> void:
	_clear_hover_tooltip()


func _clear_hover_tooltip() -> void:
	if not _hovered_pin_uid.is_empty():
		_hovered_pin_uid = ""
	TooltipOverlay.hide_now()


func reset_interaction_state() -> void:
	_is_pressing_map = false
	_is_dragging_map = false
	_is_dragging_bar = false
	_pointer_travel_px = 0.0
	_clear_hover_tooltip()


func set_schematic(new_schematic: FloorMapSchematic, recenter: bool = true) -> void:
	var floor_switched: bool = (schematic != new_schematic)
	schematic = new_schematic
	viewed_floor_id = new_schematic.floor_id if new_schematic != null else ""
	if floor_switched:
		reset_interaction_state()
		_last_cursor_region = ""
		if recenter:
			_zoom = MIN_ZOOM
			zoom_changed.emit(_zoom)
			center_default()
			return
	queue_redraw()


func set_filters(filters: Dictionary) -> void:
	active_filters = filters.duplicate()
	_clear_hover_tooltip()
	queue_redraw()


func get_zoom() -> float:
	return _zoom


func set_zoom(target_zoom: float, anchor_screen_x: float = -1.0) -> void:
	var next_z: float = clampf(snappedf(target_zoom, 0.05), MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(next_z, _zoom):
		return
	var anchor_world_x: float = _view_center_x
	var anchor_frac: float = 0.5
	var avail_w: float = maxf(64.0, size.x - PAD * 2.0)
	if anchor_screen_x >= 0.0 and schematic != null:
		var old_win: Vector2 = get_view_window()
		anchor_frac = clampf((anchor_screen_x - PAD) / avail_w, 0.0, 1.0)
		anchor_world_x = lerpf(old_win.x, old_win.y, anchor_frac)

	_zoom = next_z
	if schematic != null and anchor_screen_x >= 0.0:
		var new_view_w: float = _get_view_world_width()
		var desired_min_x: float = anchor_world_x - anchor_frac * new_view_w
		_view_center_x = _clamp_view_center(desired_min_x + new_view_w * 0.5)
	else:
		_view_center_x = _clamp_view_center(_view_center_x)
	_has_centered = true
	_clear_hover_tooltip()
	zoom_changed.emit(_zoom)
	queue_redraw()


func zoom_in(anchor_screen_x: float = -1.0) -> void:
	set_zoom(_zoom + ZOOM_STEP, anchor_screen_x)


func zoom_out(anchor_screen_x: float = -1.0) -> void:
	set_zoom(_zoom - ZOOM_STEP, anchor_screen_x)


func center_on_player() -> void:
	if viewed_floor_id == active_player_floor_id and not active_player_floor_id.is_empty():
		_view_center_x = _clamp_view_center(local_player_pos.x)
	else:
		center_default()
		return
	_has_centered = true
	_clear_hover_tooltip()
	queue_redraw()


func center_default() -> void:
	if schematic == null:
		return
	if viewed_floor_id == active_player_floor_id and not active_player_floor_id.is_empty():
		_view_center_x = _clamp_view_center(local_player_pos.x)
	else:
		_view_center_x = _clamp_view_center(schematic.get_default_focus_x())
	_has_centered = true
	_clear_hover_tooltip()
	queue_redraw()


func pan_by_world_dx(dx_world: float) -> bool:
	if schematic == null or is_unexplored_floor or absf(dx_world) < 0.01:
		return false
	var next_cx: float = _clamp_view_center(_view_center_x + dx_world)
	if absf(next_cx - _view_center_x) < 0.25:
		return false
	_view_center_x = next_cx
	_has_centered = true
	_clear_hover_tooltip()
	queue_redraw()
	return true


func _get_world_span_x() -> Vector2:
	if schematic == null:
		return Vector2(-1920.0, 1920.0)
	return Vector2(schematic.min_bound_x - 48.0, schematic.max_bound_x + 48.0)


func _get_view_world_width() -> float:
	var span: Vector2 = _get_world_span_x()
	var world_w: float = maxf(64.0, span.y - span.x)
	# Guardrail #3: Proportionally frame narrow dungeons (e.g. Sunken Den 2,424 px) cleanly at 1.0x..3.0x.
	var base_w: float = minf(BASE_VIEW_WORLD_WIDTH, world_w)
	return clampf(base_w / maxf(MIN_ZOOM, _zoom), 512.0, world_w)


func is_scrollable() -> bool:
	if schematic == null or is_unexplored_floor:
		return false
	var span: Vector2 = _get_world_span_x()
	var world_w: float = span.y - span.x
	return world_w > _get_view_world_width() + 16.0


func get_view_window() -> Vector2:
	if schematic == null:
		return Vector2(-1920.0, 1920.0)
	var span: Vector2 = _get_world_span_x()
	var world_w: float = maxf(64.0, span.y - span.x)
	var view_w: float = _get_view_world_width()
	var fallback_cx: float = local_player_pos.x if viewed_floor_id == active_player_floor_id else schematic.get_default_focus_x()
	var cx: float = _clamp_view_center(_view_center_x if _has_centered else fallback_cx)
	if view_w >= world_w - 0.5:
		return span
	return Vector2(cx - view_w * 0.5, cx + view_w * 0.5)


func _clamp_view_center(cx: float) -> float:
	if schematic == null:
		return cx
	var span: Vector2 = _get_world_span_x()
	var world_w: float = maxf(64.0, span.y - span.x)
	var view_w: float = _get_view_world_width()
	if view_w >= world_w - 0.5:
		return (span.x + span.y) * 0.5
	var half_v: float = view_w * 0.5
	return clampf(cx, span.x + half_v, span.y - half_v)


func _get_scrollbar_rect() -> Rect2:
	return Rect2(PAD, size.y - SCROLLBAR_STRIP_H - 4.0, maxf(64.0, size.x - PAD * 2.0), SCROLLBAR_STRIP_H - 4.0)


func _scrub_scrollbar_to(local_x: float) -> void:
	if schematic == null or not is_scrollable():
		return
	var bar: Rect2 = _get_scrollbar_rect()
	var span: Vector2 = _get_world_span_x()
	var world_w: float = maxf(64.0, span.y - span.x)
	var view_w: float = _get_view_world_width()
	var t: float = clampf((local_x - bar.position.x) / maxf(1.0, bar.size.x), 0.0, 1.0)
	var target_cx: float = span.x + view_w * 0.5 + t * maxf(0.0, world_w - view_w)
	_view_center_x = _clamp_view_center(target_cx)
	_has_centered = true
	_clear_hover_tooltip()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if schematic == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if not is_unexplored_floor:
				zoom_in(mb.position.x)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if not is_unexplored_floor:
				zoom_out(mb.position.x)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down_pos = mb.position
				_pointer_travel_px = 0.0
				var bar_hit: Rect2 = _get_scrollbar_rect().grow(5.0)
				if is_scrollable() and bar_hit.has_point(mb.position):
					_is_dragging_bar = true
					_is_pressing_map = false
					_is_dragging_map = false
					_scrub_scrollbar_to(mb.position.x)
				else:
					_is_pressing_map = true
					_is_dragging_map = false
					_is_dragging_bar = false
				accept_event()
			else:
				var was_bar: bool = _is_dragging_bar
				var travel: float = _pointer_travel_px
				var was_pressing: bool = _is_pressing_map
				_is_pressing_map = false
				_is_dragging_map = false
				_is_dragging_bar = false
				# Guardrail #3: Strictly require < 6 px pointer travel before firing Portal click-to-browse.
				if was_pressing and not was_bar and not is_unexplored_floor and travel < PORTAL_CLICK_MAX_DRAG_PX:
					var hit: Dictionary = _hit_test_pin(mb.position)
					if not hit.is_empty() and str(hit.get("kind", "")) == "portal":
						var pdata: Dictionary = hit.get("data", {}) as Dictionary
						var target_fid: String = str(pdata.get("target_floor_id", ""))
						if not target_fid.is_empty():
							_clear_hover_tooltip()
							portal_clicked.emit(target_fid)
				accept_event()

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_dragging_bar:
			_scrub_scrollbar_to(mm.position.x)
			accept_event()
			return
		if _is_pressing_map:
			_pointer_travel_px = maxf(_pointer_travel_px, mm.position.distance_to(_mouse_down_pos))
			if _pointer_travel_px >= PORTAL_CLICK_MAX_DRAG_PX:
				_is_dragging_map = true
				_clear_hover_tooltip()
				if is_scrollable():
					var dx_world: float = -mm.relative.x / maxf(0.02, _last_scale_x)
					pan_by_world_dx(dx_world)
			accept_event()
			return

		# Passive hover: update live cursor sub-region & pin tooltips.
		if is_unexplored_floor:
			_clear_hover_tooltip()
			_emit_region_if_changed("Unexplored Floor")
			return
		var win: Vector2 = get_view_window()
		var avail_w: float = maxf(64.0, size.x - PAD * 2.0)
		var t_x: float = clampf((mm.position.x - PAD) / avail_w, 0.0, 1.0)
		var hover_wx: float = lerpf(win.x, win.y, t_x)
		_emit_region_if_changed(schematic.get_region_name_at_x(hover_wx))
		_update_hover_tooltip(mm.position)


func _emit_region_if_changed(region_txt: String) -> void:
	if region_txt != _last_cursor_region:
		_last_cursor_region = region_txt
		cursor_region_changed.emit(region_txt)


func _hit_test_pin(local_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d2: float = PIN_HIT_RADIUS * PIN_HIT_RADIUS
	var i: int = _drawn_pins.size() - 1
	while i >= 0:
		var entry: Dictionary = _drawn_pins[i]
		var sp: Vector2 = entry["screen_pos"] as Vector2
		var d2: float = local_pos.distance_squared_to(sp)
		if d2 <= best_d2:
			best_d2 = d2
			best = entry
			break
		i -= 1
	return best


func _update_hover_tooltip(local_pos: Vector2) -> void:
	var hit: Dictionary = _hit_test_pin(local_pos)
	if hit.is_empty():
		_clear_hover_tooltip()
		return
	var uid: String = str(hit.get("uid", ""))
	if uid == _hovered_pin_uid:
		return
	_hovered_pin_uid = uid
	_show_pin_tooltip(hit)


func _show_pin_tooltip(hit: Dictionary) -> void:
	var kind: String = str(hit.get("kind", ""))
	var data: Dictionary = hit.get("data", {}) as Dictionary
	var icon_key: String = str(hit.get("icon_key", ""))
	var icon_tex: Texture2D = get_map_icon(icon_key)

	match kind:
		"portal":
			var target_fid: String = str(data.get("target_floor_id", ""))
			var target_schem: FloorMapSchematic = FloorMapRegistry.get_schematic(target_fid)
			var title: String = str(data.get("title", "Zone Portal"))
			var dest_name: String = target_schem.display_name if target_schem != null else target_fid
			var pills: Array[Dictionary] = []
			if target_schem != null:
				pills.append({"text": target_schem.level_range_label, "color": target_schem.biome_accent})
				if target_schem.is_dungeon:
					pills.append({"text": "3-Player Instance", "color": Color(0.96, 0.50, 0.62, 1.0)})
			var lines: Array[String] = [
				"Destination: [color=#f6d458][b]%s[/b][/color]" % dest_name,
			]
			if bool(data.get("is_post_boss", false)):
				lines.append("[color=#a8b4c8]Opens after defeating the dungeon boss.[/color]")
			TooltipOverlay.show_rich(
				title,
				Color(0.68, 0.92, 1.0, 1.0),
				"Zone Portal",
				pills,
				lines,
				"Click pin to inspect destination floor",
				Color(0.56, 0.92, 1.0, 1.0),
				Color(0.42, 0.78, 0.96, 0.94),
				icon_tex
			)
		"npc":
			var nid: String = str(data.get("npc_id", ""))
			var nname: String = str(data.get("display_name", "NPC"))
			var nsub: String = str(data.get("subtitle", "Expedition NPC"))
			var nkind: String = str(data.get("kind", "quest_npc"))
			var pills: Array[Dictionary] = []
			if nkind == "vendor":
				pills.append({"text": "Vendor & Repairs", "color": UiThemeFactory.COL_GOLD})
			elif nkind == "bank":
				pills.append({"text": "24-Slot Personal Vault", "color": Color(0.68, 0.84, 1.0, 1.0)})
			elif nkind == "trainer":
				pills.append({"text": "Profession Trainer", "color": Color(0.96, 0.78, 0.42, 1.0)})
			var q_lines: Array[String] = _build_npc_quest_tooltip_lines(nid)
			if q_lines.is_empty():
				q_lines.append("[color=#a8b4c8]%s[/color]" % nsub)
			var accent: Color = UiThemeFactory.COL_GOLD if (nkind == "vendor" or nkind == "trainer") else Color(0.68, 0.84, 1.0, 1.0)
			TooltipOverlay.show_rich(nname, accent, nsub, pills, q_lines, "", UiThemeFactory.COL_TEXT_MUTED, accent, icon_tex)
		"station":
			var sname: String = str(data.get("display_name", "Crafting Station"))
			var prof_id: String = str(data.get("profession_id", ""))
			var prof_name: String = ProfessionService.get_profession_display_name(prof_id)
			var pills: Array[Dictionary] = [
				{"text": prof_name, "color": UiThemeFactory.COL_GOLD},
				{"text": "Workshop Loft", "color": Color(0.76, 0.84, 0.96, 1.0)},
			]
			var lines: Array[String] = [
				"Press [color=#f6d458][b][E][/b][/color] nearby to open [b]Crafting (%s)[/b]." % prof_name,
			]
			TooltipOverlay.show_rich(sname, Color(0.98, 0.86, 0.56, 1.0), "Workshop Crafting Station", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, UiThemeFactory.COL_GOLD, icon_tex)
		"fishing":
			var fname: String = str(data.get("display_name", "Fishing Pool"))
			var req_t: int = int(data.get("required_tool_tier", 0))
			var fish_names: Array = data.get("fish_names", []) as Array
			var pills: Array[Dictionary] = [
				{"text": "Fishing", "color": Color(0.46, 0.90, 1.0, 1.0)},
				{"text": "Requires T%d+ Rod" % req_t, "color": UiThemeFactory.COL_AMBER},
			]
			var lines: Array[String] = []
			if not fish_names.is_empty():
				var fstrs: PackedStringArray = PackedStringArray()
				for fn: Variant in fish_names:
					fstrs.append(str(fn))
				lines.append("Catches: [color=#5ce2ff][b]%s[/b][/color]" % ", ".join(fstrs))
			lines.append("[color=#a8b4c8]Never depletes · Personal bite timing.[/color]")
			TooltipOverlay.show_rich(fname, Color(0.54, 0.92, 1.0, 1.0), "Subterranean Fishing Pool", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, Color(0.36, 0.82, 0.96, 0.94), icon_tex)
		"node":
			var gname: String = str(data.get("display_name", "Resource Node"))
			var gprof: String = str(data.get("profession_id", "mining"))
			var gtier: int = int(data.get("required_tool_tier", 0))
			var gprof_name: String = ProfessionService.get_profession_display_name(gprof)
			var gcol: Color = data.get("node_color", Color(0.45, 0.96, 0.68, 1.0)) as Color
			var pills: Array[Dictionary] = [
				{"text": gprof_name, "color": gcol.lightened(0.2)},
				{"text": "Requires T%d+ Tool" % gtier, "color": UiThemeFactory.COL_AMBER},
			]
			var lines: Array[String] = [
				"Personal gathering node · Respawns independently per player.",
			]
			TooltipOverlay.show_rich(gname, gcol.lightened(0.28), "Gathering Node", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, gcol, icon_tex)
		"cache":
			var cname: String = str(data.get("display_name", "Explorer Supply Cache"))
			var cd_sec: int = int(data.get("cooldown_sec", 180))
			var pills: Array[Dictionary] = [
				{"text": "Personal Loot", "color": UiThemeFactory.COL_GOLD},
				{"text": "%ds Respawn" % cd_sec, "color": UiThemeFactory.COL_AMBER},
			]
			var lines: Array[String] = [
				"Hidden expedition crate containing gold, potions, and crafting supplies.",
			]
			TooltipOverlay.show_rich(cname, Color(1.0, 0.88, 0.44, 1.0), "Explorer Cache", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, UiThemeFactory.COL_GOLD, icon_tex)
		"landmark":
			var lid: String = str(data.get("landmark_id", ""))
			var ltitle: String = str(data.get("title", "Lore Landmark"))
			var lsub: String = str(data.get("subtitle", "World Landmark"))
			var dxp: int = int(data.get("discovery_xp", 35))
			var is_disc: bool = discovered_landmarks.has(lid)
			var pills: Array[Dictionary] = []
			if is_disc:
				pills.append({"text": "Discovered ✓", "color": UiThemeFactory.COL_EMERALD})
			else:
				pills.append({"text": "Undiscovered", "color": Color(0.56, 0.90, 1.0, 1.0)})
				pills.append({"text": "+%d Discovery XP" % dxp, "color": UiThemeFactory.COL_GOLD})
			var lines: Array[String] = [
				"Inspect with [color=#5ce2ff][b][E][/b][/color] to read the inscription." if is_disc else "Inspect with [color=#5ce2ff][b][E][/b][/color] to claim one-time Discovery XP.",
			]
			TooltipOverlay.show_rich(ltitle, Color(0.64, 0.92, 1.0, 1.0), lsub, pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, Color(0.46, 0.84, 0.98, 0.94), icon_tex)
		"boss":
			var bname: String = str(data.get("display_name", "Boss"))
			var blv: int = int(data.get("level", 6))
			var pills: Array[Dictionary] = [
				{"text": "Lv %d Boss" % blv, "color": UiThemeFactory.COL_DANGER},
				{"text": "3-Player Encounter", "color": UiThemeFactory.COL_AMBER},
			]
			var lines: Array[String] = [
				"Guaranteed class-usable Epic [Bind on Pickup] relic per qualifying climber.",
			]
			TooltipOverlay.show_rich(bname, Color(1.0, 0.56, 0.66, 1.0), "Dungeon Boss Arena", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, UiThemeFactory.COL_DANGER, icon_tex)
		"player":
			var reg_name: String = schematic.get_region_name_at_x(local_player_pos.x) if schematic != null else ""
			var layer_txt: String = "Safe Hub" if local_layer_id == "hub" else "Wild Wing (%s)" % local_layer_id
			var pills: Array[Dictionary] = [{"text": layer_txt, "color": UiThemeFactory.COL_GOLD}]
			var lines: Array[String] = ["Current Region: [color=#f6d458][b]%s[/b][/color]" % reg_name]
			TooltipOverlay.show_rich("You", Color(1.0, 0.92, 0.50, 1.0), "Current Position", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, UiThemeFactory.COL_GOLD, icon_tex)
		"party":
			var pid: int = int(data.get("peer_id", 0))
			var plid: String = str(data.get("layer_id", ""))
			var ppos: Vector2 = data.get("pos", Vector2.ZERO) as Vector2
			var preg: String = schematic.get_region_name_at_x(ppos.x) if schematic != null else ""
			var pills: Array[Dictionary] = [{"text": "Safe Hub" if plid == "hub" else plid, "color": UiThemeFactory.COL_EMERALD}]
			var lines: Array[String] = ["Region: [color=#5ce690][b]%s[/b][/color]" % preg]
			TooltipOverlay.show_rich("Party Member P%d" % pid, Color(0.46, 0.96, 0.64, 1.0), "Party Ally", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, UiThemeFactory.COL_EMERALD, icon_tex)
		"corpse":
			var pills: Array[Dictionary] = [{"text": "Ghost Run", "color": Color(0.56, 0.94, 1.0, 1.0)}]
			var lines: Array[String] = ["Return to your corpse and press [color=#5ce2ff][b][E][/b][/color] to revive."]
			TooltipOverlay.show_rich("Your Corpse", Color(0.56, 0.94, 1.0, 1.0), "Corpse Recovery Marker", pills, lines, "", UiThemeFactory.COL_TEXT_MUTED, Color(0.46, 0.90, 1.0, 0.94), icon_tex)


func _build_npc_quest_tooltip_lines(npc_id: String) -> Array[String]:
	var lines: Array[String] = []
	if npc_id.is_empty():
		return lines
	var active_dict: Dictionary = quests_payload.get("active", {}) as Dictionary
	var completed_arr: Array = quests_payload.get("completed", []) as Array
	var completed_set: Dictionary = {}
	for cid: Variant in completed_arr:
		completed_set[str(cid)] = true
	var m_state: String = str(npc_quest_markers.get(npc_id, ""))

	for qcfg: QuestConfig in QuestRegistry.get_quests_for_npc(npc_id):
		if qcfg == null:
			continue
		if qcfg.turn_in_npc_id == npc_id and active_dict.has(qcfg.quest_id):
			var qrow: Dictionary = active_dict[qcfg.quest_id] as Dictionary
			var is_ready: bool = bool(qrow.get("ready", false))
			if is_ready:
				lines.append("[color=#5ce690][b][? Ready][/b][/color] %s" % qcfg.title)
			else:
				lines.append("[color=#a8b4c8][? Active][/color] %s" % qcfg.title)
		elif qcfg.giver_npc_id == npc_id and not active_dict.has(qcfg.quest_id) and not completed_set.has(qcfg.quest_id):
			if m_state == "available" or m_state == "turnin":
				var prereqs_ok: bool = true
				for pre: String in qcfg.prerequisite_quest_ids:
					if not pre.is_empty() and not completed_set.has(pre):
						prereqs_ok = false
						break
				if prereqs_ok:
					lines.append("[color=#f6d458][b][! Available][/b][/color] %s (Lv %d)" % [qcfg.title, qcfg.level])
	return lines


func _is_world_pos_explored(world_pos: Vector2) -> bool:
	var cx: int = floori(world_pos.x / FloorMapRegistry.FOG_CHUNK_WIDTH)
	var cy: int = floori((world_pos.y - 24.0) / FloorMapRegistry.FOG_CHUNK_HEIGHT)
	return explored_chunks.has("%d,%d" % [cx, cy])


func _filter_on(key: String) -> bool:
	return bool(active_filters.get(key, true))


func _draw() -> void:
	_drawn_pins.clear()

	# Deep cartographic obsidian canvas backdrop + border.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.032, 0.042, 0.068, 0.99), true)
	var border_col: Color = schematic.biome_accent * Color(0.55, 0.55, 0.55, 0.85) if schematic != null else Color(0.28, 0.36, 0.52, 0.9)
	draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), border_col, false, 1.5)

	if schematic == null:
		return

	if is_unexplored_floor:
		_draw_unexplored_veil()
		return

	var span: Vector2 = _get_world_span_x()
	var world_min_x: float = span.x
	var world_max_x: float = span.y
	var world_w: float = maxf(64.0, world_max_x - world_min_x)
	var view_win: Vector2 = get_view_window()
	var view_min_x: float = view_win.x
	var view_max_x: float = view_win.y
	var view_w: float = maxf(64.0, view_max_x - view_min_x)
	var world_h: float = maxf(64.0, WORLD_MAX_Y - WORLD_MIN_Y)

	var scrollable: bool = is_scrollable()
	var bottom_reserve: float = (SCROLLBAR_STRIP_H + 8.0) if scrollable else 6.0
	var avail_w: float = maxf(64.0, size.x - PAD * 2.0)
	var avail_h: float = maxf(64.0, size.y - PAD - bottom_reserve - 6.0)
	var scale_x: float = avail_w / view_w
	var scale_y: float = avail_h / world_h
	_last_scale_x = scale_x
	var origin: Vector2 = Vector2(PAD, PAD)

	var to_map: Callable = func(wp: Vector2) -> Vector2:
		return origin + Vector2((wp.x - view_min_x) * scale_x, (wp.y - WORLD_MIN_Y) * scale_y)

	# 1. Subtle cartographic gridlines.
	var first_grid_x: float = ceilf(view_min_x / 512.0) * 512.0
	var gx: float = first_grid_x
	while gx <= view_max_x:
		var sx: float = origin.x + (gx - view_min_x) * scale_x
		draw_line(Vector2(sx, origin.y), Vector2(sx, origin.y + avail_h), Color(0.14, 0.18, 0.28, 0.24), 1.0)
		gx += 512.0
	for gy: float in [-256.0, -128.0, 0.0]:
		var sy: float = origin.y + (gy - WORLD_MIN_Y) * scale_y
		draw_line(Vector2(origin.x, sy), Vector2(origin.x + avail_w, sy), Color(0.16, 0.20, 0.30, 0.26), 1.0)

	# 2. Central Safe Hub subtle vertical highlight band.
	if schematic.has_central_hub and schematic.hub_max_x >= view_min_x and schematic.hub_min_x <= view_max_x:
		var h0: float = maxf(schematic.hub_min_x, view_min_x)
		var h1: float = minf(schematic.hub_max_x, view_max_x)
		var hp0: Vector2 = to_map.call(Vector2(h0, WORLD_MIN_Y + 8.0))
		var hp1: Vector2 = to_map.call(Vector2(h1, WORLD_MAX_Y - 8.0))
		draw_rect(Rect2(hp0, hp1 - hp0), schematic.hub_tint_color, true)
		var b_col: Color = Color(schematic.biome_accent.r, schematic.biome_accent.g, schematic.biome_accent.b, 0.34)
		if schematic.hub_min_x >= view_min_x and schematic.hub_min_x <= view_max_x:
			var lx: float = origin.x + (schematic.hub_min_x - view_min_x) * scale_x
			draw_line(Vector2(lx, hp0.y), Vector2(lx, hp1.y), b_col, 1.0)
		if schematic.hub_max_x >= view_min_x and schematic.hub_max_x <= view_max_x:
			var rx: float = origin.x + (schematic.hub_max_x - view_min_x) * scale_x
			draw_line(Vector2(rx, hp0.y), Vector2(rx, hp1.y), b_col, 1.0)

	# 3. Pre-merged solid terrain rectangles.
	for srect: Rect2 in schematic.solid_rects:
		if srect.end.x < view_min_x or srect.position.x > view_max_x:
			continue
		var cx0: float = maxf(srect.position.x, view_min_x)
		var cx1: float = minf(srect.end.x, view_max_x)
		var p0: Vector2 = to_map.call(Vector2(cx0, srect.position.y))
		var p1: Vector2 = to_map.call(Vector2(cx1, srect.end.y))
		var r: Rect2 = Rect2(p0, Vector2(maxf(2.0, p1.x - p0.x), maxf(2.0, p1.y - p0.y)))
		draw_rect(r, schematic.solid_fill_color, true)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 1.5)), schematic.solid_outline_color, true)

	# 4. Pre-merged one-way platforms (including F1 Workshop Loft -128 & Guild Gallery -224).
	for orect: Rect2 in schematic.one_way_rects:
		if orect.end.x < view_min_x or orect.position.x > view_max_x:
			continue
		var ox0: float = maxf(orect.position.x, view_min_x)
		var ox1: float = minf(orect.end.x, view_max_x)
		var op0: Vector2 = to_map.call(Vector2(ox0, orect.position.y))
		var op1: Vector2 = to_map.call(Vector2(ox1, orect.position.y + 8.0))
		draw_rect(Rect2(op0, Vector2(maxf(2.0, op1.x - op0.x), maxf(2.5, op1.y - op0.y))), schematic.one_way_color, true)

	# 5. Climbable ladders (including F1 central LadderWorkshopLoft x=-288 h=224).
	for lad: Dictionary in schematic.ladders:
		var lp: Vector2 = lad["pos"] as Vector2
		if lp.x < view_min_x - 32.0 or lp.x > view_max_x + 32.0:
			continue
		var lh: float = float(lad["height_px"])
		var bot: Vector2 = to_map.call(lp)
		var top: Vector2 = to_map.call(lp - Vector2(0.0, lh))
		draw_line(top, bot, Color(0.92, 0.72, 0.42, 0.94), 2.5)

	# 6. Persistent Metroidvania Fog-of-War shroud over unexplored chunks.
	var cw: float = FloorMapRegistry.FOG_CHUNK_WIDTH
	var ch: float = FloorMapRegistry.FOG_CHUNK_HEIGHT
	var min_cx: int = floori(view_min_x / cw)
	var max_cx: int = floori(view_max_x / cw)
	var min_cy: int = floori(WORLD_MIN_Y / ch)
	var max_cy: int = floori(WORLD_MAX_Y / ch)
	for cx: int in range(min_cx, max_cx + 1):
		for cy: int in range(min_cy, max_cy + 1):
			var key: String = "%d,%d" % [cx, cy]
			if explored_chunks.has(key):
				continue
			var fx0: float = maxf(float(cx) * cw, view_min_x)
			var fx1: float = minf(float(cx + 1) * cw, view_max_x)
			var fy0: float = maxf(float(cy) * ch, WORLD_MIN_Y)
			var fy1: float = minf(float(cy + 1) * ch, WORLD_MAX_Y)
			if fx1 <= fx0 or fy1 <= fy0:
				continue
			var fp0: Vector2 = to_map.call(Vector2(fx0, fy0))
			var fp1: Vector2 = to_map.call(Vector2(fx1, fy1))
			draw_rect(Rect2(fp0, fp1 - fp0), Color(0.025, 0.032, 0.052, 0.92), true)

	# 7. Explored POIs (lowest to highest priority for clean overlap & reverse hit-test order).
	var in_view_x: Callable = func(wx: float) -> bool:
		return wx >= view_min_x - 24.0 and wx <= view_max_x + 24.0

	# 7a. Resources: Gathering Nodes & Fishing Pools.
	if _filter_on("resources"):
		for gnode: Dictionary in schematic.gathering_nodes:
			var gp: Vector2 = gnode["pos"] as Vector2
			if not in_view_x.call(gp.x) or not _is_world_pos_explored(gp):
				continue
			var sp: Vector2 = to_map.call(gp + Vector2(0.0, -14.0))
			var ncol: Color = (gnode.get("node_color", Color(0.45, 0.96, 0.68, 1.0)) as Color).lightened(0.20)
			_draw_map_pin(sp, "node", ncol, "node", "node:%s" % str(gnode.get("node_uid", "")), gnode)

		for pool: Dictionary in schematic.fishing_pools:
			var fp: Vector2 = pool["pos"] as Vector2
			if not in_view_x.call(fp.x) or not _is_world_pos_explored(fp):
				continue
			var sp: Vector2 = to_map.call(fp + Vector2(0.0, -12.0))
			_draw_map_pin(sp, "fishing", Color.WHITE, "fishing", "pool:%s" % str(pool.get("pool_uid", "")), pool)

	# 7b. Explorer Caches & Lore Landmarks.
	if _filter_on("caches_lore"):
		for cache: Dictionary in schematic.caches:
			var cp: Vector2 = cache["pos"] as Vector2
			if not in_view_x.call(cp.x) or not _is_world_pos_explored(cp):
				continue
			var sp: Vector2 = to_map.call(cp + Vector2(0.0, -18.0))
			_draw_map_pin(sp, "cache", Color.WHITE, "cache", "cache:%s" % str(cache.get("cache_uid", "")), cache)

		for lm: Dictionary in schematic.landmarks:
			var lp: Vector2 = lm["pos"] as Vector2
			if not in_view_x.call(lp.x) or not _is_world_pos_explored(lp):
				continue
			var lid: String = str(lm.get("landmark_id", ""))
			var disc: bool = discovered_landmarks.has(lid)
			var sp: Vector2 = to_map.call(lp + Vector2(0.0, -24.0))
			var ltint: Color = Color(0.70, 0.98, 0.84, 1.0) if disc else Color.WHITE
			_draw_map_pin(sp, "landmark", ltint, "landmark", "landmark:%s" % lid, lm)

	# 7c. Workshop Crafting Stations.
	if _filter_on("stations"):
		for st: Dictionary in schematic.stations:
			var stp: Vector2 = st["pos"] as Vector2
			if not in_view_x.call(stp.x) or not _is_world_pos_explored(stp):
				continue
			var sp: Vector2 = to_map.call(stp + Vector2(0.0, -20.0))
			_draw_map_pin(sp, "station", Color.WHITE, "station", "station:%s" % str(st.get("station_id", "")), st)

	# 7d. Zone Portals & Dungeon Entrances (clickable!).
	if _filter_on("portals"):
		for portal: Dictionary in schematic.portals:
			var pp: Vector2 = portal["pos"] as Vector2
			if not in_view_x.call(pp.x) or not _is_world_pos_explored(pp):
				continue
			var sp: Vector2 = to_map.call(pp + Vector2(0.0, -34.0))
			var acol: Color = (portal.get("arch_color", Color(0.56, 0.88, 1.0, 1.0)) as Color).lightened(0.28)
			_draw_map_pin(sp, "portal", acol, "portal", "portal:%s" % str(portal.get("portal_id", "")), portal)

	# 7e. NPCs (Vendors, Vault Keeper, Profession Trainers, Quest NPCs) + Quest Markers (! / ?).
	if _filter_on("npcs"):
		for npc: Dictionary in schematic.npcs:
			var np: Vector2 = npc["pos"] as Vector2
			if not in_view_x.call(np.x):
				continue
			var nid: String = str(npc.get("npc_id", ""))
			var q_state: String = str(npc_quest_markers.get(nid, ""))
			var explored_here: bool = _is_world_pos_explored(np)
			# Active quest Turn-In (?) always shows on visited floors so cross-floor turn-ins are never hidden.
			if not explored_here and q_state != "turnin":
				continue
			var sp: Vector2 = to_map.call(np + Vector2(0.0, -24.0))
			var nkind: String = str(npc.get("kind", "quest_npc"))
			var ikey: String = ""
			if nkind == "vendor":
				ikey = "vendor"
			elif nkind == "bank":
				ikey = "bank"
			elif q_state == "turnin":
				ikey = "quest_turnin"
			elif q_state == "available":
				ikey = "quest_available"
			elif q_state == "in_progress":
				ikey = "quest_in_progress"
			if not ikey.is_empty():
				_draw_map_pin(sp, ikey, Color.WHITE, "npc", "npc:%s" % nid, npc)
				# Overlay quest badge above Vendor/Bank if they also have a quest!
				if (nkind == "vendor" or nkind == "bank") and not q_state.is_empty():
					_draw_quest_badge_above(sp, q_state)
			else:
				# Crisp subtle NPC diamond for trainers / lore NPCs without an active quest icon.
				var col: Color = Color(0.96, 0.78, 0.44, 0.96) if nkind == "trainer" else Color(0.76, 0.86, 0.98, 0.92)
				draw_circle(sp, 4.5, Color(0.06, 0.08, 0.14, 0.95))
				draw_circle(sp, 3.2, col)
				_drawn_pins.append({"screen_pos": sp, "kind": "npc", "uid": "npc:%s" % nid, "icon_key": "quest_available", "data": npc})

	# 7f. Boss Spawn Marker (Sunken Den — always visible once explored).
	for boss: Dictionary in schematic.boss_spawns:
		var bp: Vector2 = boss["pos"] as Vector2
		if not in_view_x.call(bp.x) or not _is_world_pos_explored(bp):
			continue
		var sp: Vector2 = to_map.call(bp + Vector2(0.0, -26.0))
		_draw_map_pin(sp, "boss", Color.WHITE, "boss", "boss:%s" % str(boss.get("mob_id", "")), boss)

	# 8. Always-visible pins (ignore fog & layer filters): Corpse, Party Members, Local Player.
	if not corpse_info.is_empty() and bool(corpse_info.get("is_ghost", false)) and str(corpse_info.get("floor_id", "")) == viewed_floor_id:
		var cpos: Vector2 = corpse_info.get("position", Vector2.ZERO) as Vector2
		if in_view_x.call(cpos.x):
			var csp: Vector2 = to_map.call(cpos + Vector2(0.0, -18.0))
			_draw_map_pin(csp, "corpse", Color.WHITE, "corpse", "corpse:local", corpse_info)

	for pin_val: Variant in party_pins:
		var pin: Array = pin_val as Array
		if pin.size() < 4:
			continue
		var m_pos: Vector2 = Vector2(float(pin[1]), float(pin[2]))
		if not in_view_x.call(m_pos.x):
			continue
		var m_sp: Vector2 = to_map.call(m_pos + Vector2(0.0, -22.0))
		var m_data: Dictionary = {"peer_id": int(pin[0]), "pos": m_pos, "layer_id": str(pin[3])}
		_draw_map_pin(m_sp, "party", Color.WHITE, "party", "party:%d" % int(pin[0]), m_data)

	if viewed_floor_id == active_player_floor_id and not active_player_floor_id.is_empty():
		if in_view_x.call(local_player_pos.x):
			var psp: Vector2 = to_map.call(local_player_pos + Vector2(0.0, -22.0))
			_draw_map_pin(psp, "player", Color.WHITE, "player", "player:local", {"pos": local_player_pos})

	# 9. Bottom proportional scrollbar scrubber (when zoomed or on wide floors).
	if scrollable:
		var bar: Rect2 = _get_scrollbar_rect()
		draw_rect(bar, Color(0.09, 0.12, 0.18, 0.96), true)
		draw_rect(bar, Color(0.28, 0.36, 0.50, 0.85), false, 1.0)
		var thumb_frac_w: float = clampf(view_w / world_w, 0.08, 1.0)
		var thumb_w: float = maxf(28.0, bar.size.x * thumb_frac_w)
		var scroll_t: float = clampf((view_min_x - world_min_x) / maxf(1.0, world_w - view_w), 0.0, 1.0)
		var thumb_x: float = bar.position.x + scroll_t * maxf(0.0, bar.size.x - thumb_w)
		var thumb_rect: Rect2 = Rect2(thumb_x, bar.position.y + 1.0, thumb_w, bar.size.y - 2.0)
		draw_rect(thumb_rect, Color(0.84, 0.68, 0.34, 0.92), true)
		draw_rect(thumb_rect, Color(1.0, 0.90, 0.58, 0.95), false, 1.0)
		# Local player / party pips along the scrollbar track for instant orientation.
		if viewed_floor_id == active_player_floor_id:
			var p_t: float = clampf((local_player_pos.x - world_min_x) / world_w, 0.0, 1.0)
			var p_tick_x: float = bar.position.x + p_t * bar.size.x
			draw_line(Vector2(p_tick_x, bar.position.y - 2.0), Vector2(p_tick_x, bar.end.y + 2.0), Color(1.0, 0.92, 0.42, 1.0), 2.5)
		for pin_val: Variant in party_pins:
			var pin: Array = pin_val as Array
			if pin.size() >= 3:
				var pt_t: float = clampf((float(pin[1]) - world_min_x) / world_w, 0.0, 1.0)
				var pt_x: float = bar.position.x + pt_t * bar.size.x
				draw_line(Vector2(pt_x, bar.position.y), Vector2(pt_x, bar.end.y), Color(0.42, 0.95, 0.60, 0.95), 2.0)


func _draw_unexplored_veil() -> void:
	# Subtle dark cartographic crosshatch grid without leaking any terrain or POIs.
	var step: float = 40.0
	var x: float = step
	while x < size.x:
		draw_line(Vector2(x, 4.0), Vector2(x, size.y - 4.0), Color(0.12, 0.16, 0.24, 0.25), 1.0)
		x += step
	var y: float = step
	while y < size.y:
		draw_line(Vector2(4.0, y), Vector2(size.x - 4.0, y), Color(0.12, 0.16, 0.24, 0.25), 1.0)
		y += step

	var box_w: float = minf(420.0, size.x - 48.0)
	var box_h: float = 134.0 if party_pins.is_empty() else 156.0
	var box_rect: Rect2 = Rect2((size - Vector2(box_w, box_h)) * 0.5, Vector2(box_w, box_h))
	draw_rect(box_rect, Color(0.055, 0.072, 0.115, 0.96), true)
	draw_rect(box_rect, Color(schematic.biome_accent.r, schematic.biome_accent.g, schematic.biome_accent.b, 0.65), false, 1.5)

	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var cx: float = box_rect.position.x
	var bw: float = box_rect.size.x
	draw_string(font, Vector2(cx, box_rect.position.y + 34.0), "UNCHARTED FLOOR", HORIZONTAL_ALIGNMENT_CENTER, bw, 15, Color(0.95, 0.82, 0.44, 1.0))
	draw_string(font, Vector2(cx, box_rect.position.y + 58.0), "%s  ·  %s" % [schematic.display_name, schematic.level_range_label], HORIZONTAL_ALIGNMENT_CENTER, bw, 13, Color(0.92, 0.95, 1.0, 1.0))
	draw_string(font, Vector2(cx, box_rect.position.y + 84.0), "Reach this floor to begin charting its layout.", HORIZONTAL_ALIGNMENT_CENTER, bw, 12, Color(0.66, 0.74, 0.86, 1.0))
	if not schematic.entrance_hint.is_empty():
		draw_string(font, Vector2(cx + 12.0, box_rect.position.y + 108.0), schematic.entrance_hint, HORIZONTAL_ALIGNMENT_CENTER, bw - 24.0, 11, Color(0.56, 0.80, 0.94, 0.95))
	if not party_pins.is_empty():
		draw_string(font, Vector2(cx, box_rect.position.y + 134.0), "%d Party Member(s) currently exploring this floor" % party_pins.size(), HORIZONTAL_ALIGNMENT_CENTER, bw, 11, Color(0.45, 0.95, 0.62, 1.0))


func _draw_map_pin(screen_pos: Vector2, icon_key: String, tint: Color, kind: String, uid: String, data: Dictionary) -> void:
	var snapped_pos: Vector2 = screen_pos.round()
	var tex: Texture2D = get_map_icon(icon_key)
	if tex != null:
		draw_texture_rect(tex, Rect2(snapped_pos - ICON_HALF, Vector2(ICON_SIZE, ICON_SIZE)), false, tint)
	else:
		draw_circle(snapped_pos, 4.5, tint)
	_drawn_pins.append({
		"screen_pos": snapped_pos,
		"kind": kind,
		"uid": uid,
		"icon_key": icon_key,
		"data": data,
	})


func _draw_quest_badge_above(screen_pos: Vector2, marker_state: String) -> void:
	var icon_key: String = ""
	match marker_state:
		"turnin":
			icon_key = "quest_turnin"
		"available":
			icon_key = "quest_available"
		"in_progress":
			icon_key = "quest_in_progress"
		_:
			return
	var tex: Texture2D = get_map_icon(icon_key)
	if tex != null:
		var badge_pos: Vector2 = screen_pos.round() + Vector2(0.0, -13.0)
		draw_texture_rect(tex, Rect2(badge_pos - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), false, Color.WHITE)
