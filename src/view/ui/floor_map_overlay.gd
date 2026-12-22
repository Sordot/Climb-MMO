class_name FloorMapOverlay
extends CanvasLayer
## Multi-Floor Cartography World Atlas ([M] Key / Esc, Slice 0.29).
## Features a vertical climb floor switcher (F4 -> F3 -> [Sunken Den] -> F2 -> F1),
## persistent cross-floor fog-of-war & exploration %, discovered landmark counts,
## cross-floor party & quest indicators, cursor-anchored 1.0x..3.0x zoom,
## persisted category layer filters, and rich pin hover tooltips.

const KEY_PAN_SPEED_PX_SEC: float = 2200.0
const FILTER_DEFS: Array[Dictionary] = [
	{"key": "all", "label": "All"},
	{"key": "npcs", "label": "NPCs/Quests"},
	{"key": "stations", "label": "Stations"},
	{"key": "portals", "label": "Portals"},
	{"key": "resources", "label": "Resources"},
	{"key": "caches_lore", "label": "Caches/Lore"},
]

var _session: NetworkSession = null
var _bot_mode: bool = false
## floor_id -> Dictionary{ "cx,cy": true }
var _fog_by_floor: Dictionary = {}
## floor_id -> Array of [peer_id, x, y, layer_id]
var _party_pins_by_floor: Dictionary = {}
## landmark_id -> true
var _discovered_landmarks: Dictionary = {}
## npc_id -> "turnin" | "available" | "in_progress" | ""
var _npc_quest_markers: Dictionary = {}
var _quests_payload: Dictionary = {}

var _viewed_floor_id: String = ""
var _dirty: bool = true
var _last_drawn_pos: Vector2 = Vector2(INF, INF)
var _last_drawn_floor: String = ""
var _last_drawn_layer: String = ""

## Layer filter toggles (persisted under [map] in user://client_settings.cfg).
var _filters: Dictionary = {
	"npcs": true,
	"stations": true,
	"portals": true,
	"resources": true,
	"caches_lore": true,
}

## Pre-allocated UI references (zero queue_free() churn).
var _floor_card_widgets: Dictionary = {}
var _filter_buttons: Dictionary = {}

@onready var _panel: PanelContainer = $Center/Panel
@onready var _title_label: Label = $Center/Panel/VBox/Header/TitleVBox/TitleLabel
@onready var _region_label: Label = $Center/Panel/VBox/Header/TitleVBox/RegionLabel
@onready var _explored_pill: Label = $Center/Panel/VBox/Header/StatsRow/ExploredPill
@onready var _landmarks_pill: Label = $Center/Panel/VBox/Header/StatsRow/LandmarksPill
@onready var _my_floor_button: Button = $Center/Panel/VBox/Header/MyFloorButton
@onready var _close_button: Button = $Center/Panel/VBox/Header/CloseButton
@onready var _floor_stack_box: VBoxContainer = $Center/Panel/VBox/BodyRow/LeftRail/RailVBox/FloorStackBox
@onready var _canvas: FloorMapCanvas = $Center/Panel/VBox/BodyRow/CanvasFrame/MapCanvas
@onready var _zoom_out_btn: Button = $Center/Panel/VBox/BodyRow/CanvasFrame/FloatingToolbar/ToolbarRow/ZoomOutBtn
@onready var _zoom_label: Label = $Center/Panel/VBox/BodyRow/CanvasFrame/FloatingToolbar/ToolbarRow/ZoomLabel
@onready var _zoom_in_btn: Button = $Center/Panel/VBox/BodyRow/CanvasFrame/FloatingToolbar/ToolbarRow/ZoomInBtn
@onready var _center_button: Button = $Center/Panel/VBox/BodyRow/CanvasFrame/FloatingToolbar/ToolbarRow/CenterButton
@onready var _footer_bar: PanelContainer = $Center/Panel/VBox/FooterBar
@onready var _filter_row: HBoxContainer = $Center/Panel/VBox/FooterBar/FooterVBox/FilterRow
@onready var _legend_row: HBoxContainer = $Center/Panel/VBox/FooterBar/FooterVBox/LegendRow


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		set_process_unhandled_input(false)
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	_load_filter_prefs()
	_style_chrome()
	_build_floor_stack_cards()
	_build_filter_bar()
	_build_legend_row()
	_wire_controls()


func _style_chrome() -> void:
	if _panel != null:
		_panel.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(UiThemeFactory.COL_MODAL_BG, UiThemeFactory.COL_MODAL_BORDER, 2, 6, 12, 10)
		)
	if _title_label != null:
		UiThemeFactory.apply_bold_font(_title_label, 15)
	if _footer_bar != null:
		_footer_bar.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(UiThemeFactory.COL_SECTION_BG, UiThemeFactory.COL_SECTION_BORDER, 1, 4, 8, 5)
		)
	var left_rail: PanelContainer = get_node_or_null("Center/Panel/VBox/BodyRow/LeftRail") as PanelContainer
	if left_rail != null:
		left_rail.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.055, 0.068, 0.105, 0.96), UiThemeFactory.COL_SECTION_BORDER, 1, 4, 8, 8)
		)
	var ft: PanelContainer = get_node_or_null("Center/Panel/VBox/BodyRow/CanvasFrame/FloatingToolbar") as PanelContainer
	if ft != null:
		ft.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.045, 0.058, 0.092, 0.92), Color(0.40, 0.48, 0.64, 0.85), 1, 4, 6, 3)
		)


func _wire_controls() -> void:
	for btn: Button in [_my_floor_button, _close_button, _zoom_out_btn, _zoom_in_btn, _center_button]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE

	if _my_floor_button != null:
		_my_floor_button.pressed.connect(func() -> void:
			jump_to_my_floor()
		)
	if _close_button != null:
		_close_button.pressed.connect(func() -> void:
			visible = false
		)
	if _zoom_out_btn != null:
		_zoom_out_btn.pressed.connect(func() -> void:
			if _canvas != null:
				_canvas.zoom_out()
		)
	if _zoom_in_btn != null:
		_zoom_in_btn.pressed.connect(func() -> void:
			if _canvas != null:
				_canvas.zoom_in()
		)
	if _center_button != null:
		_center_button.pressed.connect(func() -> void:
			if _canvas != null:
				_canvas.center_on_player()
		)

	if _canvas != null:
		_canvas.portal_clicked.connect(_on_canvas_portal_clicked)
		_canvas.zoom_changed.connect(_on_canvas_zoom_changed)
		_canvas.cursor_region_changed.connect(_on_canvas_cursor_region_changed)
		_canvas.set_filters(_filters)

	visibility_changed.connect(func() -> void:
		if visible:
			# Always open on the player's current floor centered on them.
			var cur_fid: String = _get_active_player_floor_id()
			if not cur_fid.is_empty():
				_viewed_floor_id = cur_fid
			_dirty = true
			_refresh_all(true)
		else:
			TooltipOverlay.hide_now()
			if _canvas != null:
				_canvas.reset_interaction_state()
	)


func _build_floor_stack_cards() -> void:
	if _floor_stack_box == null:
		return
	for fid: String in FloorMapRegistry.get_floor_order():
		var schem: FloorMapSchematic = FloorMapRegistry.get_schematic(fid)
		if schem == null:
			continue

		var row_wrap: MarginContainer = MarginContainer.new()
		row_wrap.name = "FloorCardWrap_%s" % fid
		row_wrap.add_theme_constant_override(&"margin_left", 14 if not schem.parent_floor_id.is_empty() else 0)
		_floor_stack_box.add_child(row_wrap)

		var btn: Button = Button.new()
		btn.name = "FloorCardBtn_%s" % fid
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0.0, 56.0 if schem.parent_floor_id.is_empty() else 48.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_floor_card_pressed.bind(fid))
		row_wrap.add_child(btn)

		var pad: MarginContainer = MarginContainer.new()
		pad.set_anchors_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_constant_override(&"margin_left", 8)
		pad.add_theme_constant_override(&"margin_right", 8)
		pad.add_theme_constant_override(&"margin_top", 5)
		pad.add_theme_constant_override(&"margin_bottom", 5)
		btn.add_child(pad)

		var vb: VBoxContainer = VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override(&"separation", 3)
		pad.add_child(vb)

		var top_row: HBoxContainer = HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override(&"separation", 4)
		vb.add_child(top_row)

		var name_lbl: Label = Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		UiThemeFactory.apply_bold_font(name_lbl, 12)
		top_row.add_child(name_lbl)

		var you_badge: Label = Label.new()
		you_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		you_badge.text = "YOU"
		you_badge.add_theme_font_size_override(&"font_size", 10)
		you_badge.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		you_badge.visible = false
		top_row.add_child(you_badge)

		var party_badge: Label = Label.new()
		party_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		party_badge.add_theme_font_size_override(&"font_size", 10)
		party_badge.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		party_badge.visible = false
		top_row.add_child(party_badge)

		var quest_badge: Label = Label.new()
		quest_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quest_badge.add_theme_font_size_override(&"font_size", 10)
		quest_badge.add_theme_color_override(&"font_color", Color(1.0, 0.88, 0.36, 1.0))
		quest_badge.visible = false
		top_row.add_child(quest_badge)

		var mid_row: HBoxContainer = HBoxContainer.new()
		mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid_row.add_theme_constant_override(&"separation", 6)
		vb.add_child(mid_row)

		var lv_lbl: Label = Label.new()
		lv_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lv_lbl.text = schem.level_range_label
		lv_lbl.add_theme_font_size_override(&"font_size", 10)
		lv_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		lv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_row.add_child(lv_lbl)

		var pct_lbl: Label = Label.new()
		pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pct_lbl.add_theme_font_size_override(&"font_size", 10)
		pct_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_PRIMARY)
		mid_row.add_child(pct_lbl)

		var prog_bar: ProgressBar = ProgressBar.new()
		prog_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prog_bar.custom_minimum_size = Vector2(0.0, 5.0)
		prog_bar.max_value = 100.0
		prog_bar.show_percentage = false
		prog_bar.add_theme_stylebox_override(&"background", UiThemeFactory.make_box(Color(0.04, 0.05, 0.08, 0.95), Color(0.22, 0.28, 0.40, 0.70), 1, 2, 0, 0))
		prog_bar.add_theme_stylebox_override(&"fill", UiThemeFactory.make_box(schem.biome_accent, schem.biome_accent.lightened(0.15), 0, 2, 0, 0))
		vb.add_child(prog_bar)

		_floor_card_widgets[fid] = {
			"wrap": row_wrap,
			"btn": btn,
			"name_lbl": name_lbl,
			"you_badge": you_badge,
			"party_badge": party_badge,
			"quest_badge": quest_badge,
			"pct_lbl": pct_lbl,
			"prog_bar": prog_bar,
		}


func _build_filter_bar() -> void:
	if _filter_row == null:
		return
	var title_lbl: Label = Label.new()
	title_lbl.text = "Layers:"
	title_lbl.add_theme_font_size_override(&"font_size", 11)
	title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
	_filter_row.add_child(title_lbl)

	for fdef: Dictionary in FILTER_DEFS:
		var fkey: String = str(fdef["key"])
		var flbl: String = str(fdef["label"])
		var btn: Button = Button.new()
		btn.name = "FilterBtn_%s" % fkey
		btn.text = flbl
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override(&"font_size", 11)
		btn.pressed.connect(_on_filter_button_pressed.bind(fkey))
		_filter_row.add_child(btn)
		_filter_buttons[fkey] = btn
	_refresh_filter_button_styles()


func _build_legend_row() -> void:
	if _legend_row == null:
		return
	var entries: Array = [
		["player", "You", Color.WHITE, Color(1.0, 0.90, 0.48, 1.0)],
		["party", "Party", Color.WHITE, Color(0.42, 0.95, 0.60, 1.0)],
		["vendor", "Vendor", Color.WHITE, Color(0.98, 0.84, 0.44, 1.0)],
		["bank", "Bank", Color.WHITE, Color(0.68, 0.82, 1.0, 1.0)],
		["station", "Station", Color.WHITE, Color(0.98, 0.84, 0.56, 1.0)],
		["fishing", "Fish", Color.WHITE, Color(0.50, 0.92, 1.0, 1.0)],
		["portal", "Portal", Color(0.64, 0.88, 1.0, 1.0), Color(0.76, 0.86, 0.98, 1.0)],
		["node", "Node", Color(0.45, 0.96, 0.68, 1.0), Color(0.70, 0.92, 0.80, 1.0)],
		["cache", "Cache", Color.WHITE, Color(1.0, 0.88, 0.44, 1.0)],
		["landmark", "Lore", Color.WHITE, Color(0.62, 0.90, 1.0, 1.0)],
		["corpse", "Corpse", Color.WHITE, Color(0.56, 0.94, 1.0, 1.0)],
		["boss", "Boss", Color.WHITE, Color(0.98, 0.56, 0.68, 1.0)],
		["quest_available", "Quest", Color.WHITE, Color(1.0, 0.88, 0.38, 1.0)],
		["quest_turnin", "Turn-In", Color.WHITE, Color(0.45, 0.96, 0.62, 1.0)],
	]
	for entry_val: Variant in entries:
		var entry: Array = entry_val as Array
		var key: String = str(entry[0])
		var text: String = str(entry[1])
		var icon_tint: Color = entry[2] as Color
		var label_tint: Color = entry[3] as Color

		var chip: HBoxContainer = HBoxContainer.new()
		chip.add_theme_constant_override(&"separation", 3)
		chip.alignment = BoxContainer.ALIGNMENT_CENTER

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.texture = FloorMapCanvas.get_map_icon(key)
		icon_rect.custom_minimum_size = Vector2(14.0, 14.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.modulate = icon_tint
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(icon_rect)

		var lbl: Label = Label.new()
		lbl.text = text
		lbl.add_theme_font_size_override(&"font_size", 10)
		lbl.add_theme_color_override(&"font_color", label_tint)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(lbl)

		_legend_row.add_child(chip)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _canvas == null:
		return
	# Guardrail #4: Consume pan, jump, home, space, and zoom keys cleanly while [M] is open.
	if event.is_action(&"move_left") or event.is_action(&"move_right") or event.is_action(&"jump"):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.keycode in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_HOME, KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
			if ke.pressed and not ke.echo:
				if ke.keycode == KEY_HOME or ke.keycode == KEY_SPACE:
					_canvas.center_on_player()
				elif ke.keycode == KEY_EQUAL or ke.keycode == KEY_KP_ADD:
					_canvas.zoom_in()
				elif ke.keycode == KEY_MINUS or ke.keycode == KEY_KP_SUBTRACT:
					_canvas.zoom_out()
			get_viewport().set_input_as_handled()


func bind_session(session: NetworkSession) -> void:
	_session = session


func set_bot_mode(enabled: bool) -> void:
	_bot_mode = enabled


## Guardrail #2: Unconditionally wipe all multi-floor map caches on disconnect / character switch.
func reset_session_state() -> void:
	_fog_by_floor.clear()
	_party_pins_by_floor.clear()
	_discovered_landmarks.clear()
	_npc_quest_markers.clear()
	_quests_payload.clear()
	_viewed_floor_id = ""
	_last_drawn_floor = ""
	_last_drawn_layer = ""
	_last_drawn_pos = Vector2(INF, INF)
	_dirty = true
	TooltipOverlay.hide_now()
	if _canvas != null:
		_canvas.reset_interaction_state()
		_canvas.explored_chunks = {}
		_canvas.discovered_landmarks = {}
		_canvas.party_pins = []
		_canvas.corpse_info = {}
		_canvas.npc_quest_markers = {}
		_canvas.quests_payload = {}


func add_revealed_chunks(floor_id: String, revealed_chunks: Array) -> void:
	if floor_id.is_empty():
		return
	if not _fog_by_floor.has(floor_id):
		_fog_by_floor[floor_id] = {}
	var explored: Dictionary = _fog_by_floor[floor_id] as Dictionary
	for chunk_val: Variant in revealed_chunks:
		explored[str(chunk_val)] = true
	_dirty = true
	if visible:
		_refresh_all(false)


func set_all_revealed_fog(fog_by_floor: Dictionary) -> void:
	_fog_by_floor.clear()
	for fid_val: Variant in fog_by_floor.keys():
		var fid: String = str(fid_val)
		var arr: Variant = fog_by_floor[fid_val]
		var dict: Dictionary = {}
		if arr is Array or arr is PackedStringArray:
			for c_val: Variant in arr:
				dict[str(c_val)] = true
		elif arr is Dictionary:
			for k_val: Variant in (arr as Dictionary).keys():
				dict[str(k_val)] = true
		if not dict.is_empty():
			_fog_by_floor[fid] = dict
	_dirty = true
	if visible:
		_refresh_all(false)


func set_party_pins(floor_id: String, pins: Array) -> void:
	if floor_id.is_empty():
		return
	if pins.is_empty():
		_party_pins_by_floor.erase(floor_id)
	else:
		_party_pins_by_floor[floor_id] = pins.duplicate()
	_dirty = true
	if visible:
		_refresh_all(false)


func set_all_party_pins(pins_by_floor: Dictionary) -> void:
	_party_pins_by_floor.clear()
	for fid_val: Variant in pins_by_floor.keys():
		var fid: String = str(fid_val)
		var arr: Array = pins_by_floor[fid_val] as Array
		if not arr.is_empty():
			_party_pins_by_floor[fid] = arr.duplicate()
	_dirty = true
	if visible:
		_refresh_all(false)


func set_discovered_landmarks(discovered: PackedStringArray) -> void:
	_discovered_landmarks.clear()
	for lid: String in discovered:
		if not lid.is_empty():
			_discovered_landmarks[lid] = true
	_dirty = true
	if visible:
		_refresh_all(false)


func set_npc_quest_markers(markers: Dictionary) -> void:
	if markers == _npc_quest_markers:
		return
	_npc_quest_markers = markers.duplicate()
	_dirty = true
	if visible:
		_refresh_all(false)


func set_quest_state(payload: Dictionary) -> void:
	_quests_payload = payload.duplicate(true)
	_npc_quest_markers = (payload.get("npc_markers", {}) as Dictionary).duplicate()
	_dirty = true
	if visible:
		_refresh_all(false)


func select_viewed_floor(floor_id: String) -> void:
	if floor_id.is_empty() or FloorMapRegistry.get_schematic(floor_id) == null:
		return
	if _viewed_floor_id == floor_id:
		return
	_viewed_floor_id = floor_id
	TooltipOverlay.hide_now()
	_dirty = true
	_refresh_all(true)


func jump_to_my_floor() -> void:
	var cur_fid: String = _get_active_player_floor_id()
	if cur_fid.is_empty():
		return
	var changed: bool = (_viewed_floor_id != cur_fid)
	_viewed_floor_id = cur_fid
	TooltipOverlay.hide_now()
	_dirty = true
	_refresh_all(changed)
	if _canvas != null:
		_canvas.center_on_player()


func get_viewed_floor_id() -> String:
	return _viewed_floor_id


func get_filters() -> Dictionary:
	return _filters.duplicate()


func is_sunken_den_card_visible() -> bool:
	var cur_fid: String = _get_active_player_floor_id()
	if cur_fid == "floor_03" or cur_fid == "dungeon_sunken_den":
		return true
	var f3_fog: Dictionary = _fog_by_floor.get("floor_03", {}) as Dictionary
	if not f3_fog.is_empty():
		return true
	var sd_fog: Dictionary = _fog_by_floor.get("dungeon_sunken_den", {}) as Dictionary
	if not sd_fog.is_empty():
		return true
	var sd_party: Array = _party_pins_by_floor.get("dungeon_sunken_den", []) as Array
	return not sd_party.is_empty()


func _get_active_player_floor_id() -> String:
	if _session != null:
		var fid: String = _session.get_current_floor_id()
		if not fid.is_empty():
			return fid
	return ""


func _on_floor_card_pressed(floor_id: String) -> void:
	select_viewed_floor(floor_id)


func _on_canvas_portal_clicked(target_floor_id: String) -> void:
	select_viewed_floor(target_floor_id)


func _on_canvas_zoom_changed(new_zoom: float) -> void:
	if _zoom_label != null:
		_zoom_label.text = "%d%%" % int(roundf(new_zoom * 100.0))


func _on_canvas_cursor_region_changed(region_text: String) -> void:
	if _region_label != null:
		_region_label.text = "Region: %s" % region_text


func _on_filter_button_pressed(fkey: String) -> void:
	TooltipOverlay.hide_now()
	if fkey == "all":
		var all_currently_on: bool = true
		for k_val: Variant in _filters.keys():
			if not bool(_filters[k_val]):
				all_currently_on = false
				break
		var next_val: bool = not all_currently_on
		for k_val: Variant in _filters.keys():
			_filters[k_val] = next_val
	else:
		_filters[fkey] = not bool(_filters.get(fkey, true))
	_save_filter_prefs()
	_refresh_filter_button_styles()
	if _canvas != null:
		_canvas.set_filters(_filters)


func _refresh_filter_button_styles() -> void:
	var all_on: bool = true
	for k_val: Variant in _filters.keys():
		if not bool(_filters[k_val]):
			all_on = false
			break
	for fkey_val: Variant in _filter_buttons.keys():
		var fkey: String = str(fkey_val)
		var btn: Button = _filter_buttons[fkey] as Button
		if btn == null:
			continue
		var is_active: bool = all_on if fkey == "all" else bool(_filters.get(fkey, true))
		var bg: Color = Color(0.16, 0.24, 0.38, 0.96) if is_active else Color(0.06, 0.08, 0.12, 0.92)
		var border: Color = UiThemeFactory.COL_GOLD if is_active else Color(0.24, 0.30, 0.42, 0.72)
		var sb: StyleBoxFlat = UiThemeFactory.make_box(bg, border, 1, 3, 7, 2)
		btn.add_theme_stylebox_override(&"normal", sb)
		btn.add_theme_stylebox_override(&"hover", UiThemeFactory.make_box(bg.lightened(0.08), border.lightened(0.12), 1, 3, 7, 2))
		btn.add_theme_stylebox_override(&"pressed", sb)
		btn.add_theme_color_override(&"font_color", Color(1.0, 0.96, 0.84, 1.0) if is_active else UiThemeFactory.COL_TEXT_MUTED)


func _load_filter_prefs() -> void:
	if DisplayServer.get_name() == "headless" or _bot_mode:
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(CombatHud.SETTINGS_PATH) != OK:
		return
	for k_val: Variant in _filters.keys():
		var k: String = str(k_val)
		_filters[k] = bool(cfg.get_value("map", "filter_%s" % k, true))


func _save_filter_prefs() -> void:
	if DisplayServer.get_name() == "headless" or _bot_mode:
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(CombatHud.SETTINGS_PATH)
	for k_val: Variant in _filters.keys():
		var k: String = str(k_val)
		cfg.set_value("map", "filter_%s" % k, bool(_filters[k]))
	cfg.save(CombatHud.SETTINGS_PATH)


func _process(delta: float) -> void:
	if not visible or _session == null:
		return
	var world: ClientWorldController = _session.get_client_world()
	if world == null:
		return
	var pos: Vector2 = world.get_local_player_position()
	var fid: String = _session.get_current_floor_id()
	var lid: String = _session.get_current_layer_id()
	var floor_changed: bool = (fid != _last_drawn_floor)
	if floor_changed and not fid.is_empty():
		_viewed_floor_id = fid
	if _dirty or floor_changed or lid != _last_drawn_layer or pos.distance_squared_to(_last_drawn_pos) > 4.0:
		_refresh_all(floor_changed)

	# Smooth horizontal keyboard panning (A/D or Left/Right) while player movement is paused.
	if _canvas != null and _canvas.is_scrollable():
		var pan_dir: float = 0.0
		if Input.is_action_pressed(&"move_left") or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			pan_dir -= 1.0
		if Input.is_action_pressed(&"move_right") or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			pan_dir += 1.0
		if absf(pan_dir) > 0.01:
			var speed_scale: float = 1.0 / maxf(1.0, _canvas.get_zoom())
			_canvas.pan_by_world_dx(pan_dir * KEY_PAN_SPEED_PX_SEC * speed_scale * delta)


func _count_quest_markers_on_floor(schem: FloorMapSchematic) -> Dictionary:
	var turnin_c: int = 0
	var avail_c: int = 0
	if schem == null:
		return {"turnin": 0, "available": 0}
	for npc: Dictionary in schem.npcs:
		var nid: String = str(npc.get("npc_id", ""))
		var st: String = str(_npc_quest_markers.get(nid, ""))
		if st == "turnin":
			turnin_c += 1
		elif st == "available":
			avail_c += 1
	return {"turnin": turnin_c, "available": avail_c}


func _refresh_all(recenter: bool = false) -> void:
	if _canvas == null:
		return
	var active_fid: String = _get_active_player_floor_id()
	var active_lid: String = _session.get_current_layer_id() if _session != null else "hub"
	var world: ClientWorldController = _session.get_client_world() if _session != null else null
	var pos: Vector2 = world.get_local_player_position() if world != null else Vector2.ZERO
	var corpse_info: Dictionary = world.get_corpse_info() if world != null else {}

	if _viewed_floor_id.is_empty():
		_viewed_floor_id = active_fid if not active_fid.is_empty() else "floor_01"

	var schem: FloorMapSchematic = FloorMapRegistry.get_schematic(_viewed_floor_id)
	if schem == null:
		return

	_dirty = false
	_last_drawn_pos = pos
	_last_drawn_floor = active_fid
	_last_drawn_layer = active_lid

	var explored: Dictionary = _fog_by_floor.get(_viewed_floor_id, {}) as Dictionary
	var is_unexplored: bool = explored.is_empty() and (_viewed_floor_id != active_fid)
	var exp_pct: int = schem.compute_exploration_percent(explored)
	var lm_total: int = schem.landmarks.size()
	var lm_found: int = schem.count_discovered_landmarks(_discovered_landmarks)

	# 1. Header summary strip.
	if _title_label != null:
		_title_label.text = "%s  ·  %s" % [schem.display_name, schem.level_range_label]
	if _region_label != null:
		if is_unexplored:
			_region_label.text = "Region: Unexplored Floor"
		elif _viewed_floor_id == active_fid:
			_region_label.text = "Region: %s" % schem.get_region_name_at_x(pos.x)
		else:
			_region_label.text = "Region: %s (Inspecting)" % schem.get_region_name_at_x(schem.get_default_focus_x())
	if _explored_pill != null:
		_explored_pill.text = "Explored: %d%%" % exp_pct
		_explored_pill.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if exp_pct >= 100 else UiThemeFactory.COL_GOLD)
	if _landmarks_pill != null:
		_landmarks_pill.visible = lm_total > 0
		_landmarks_pill.text = "Landmarks: %d / %d" % [lm_found, lm_total]
		_landmarks_pill.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if (lm_total > 0 and lm_found >= lm_total) else Color(0.62, 0.90, 1.0, 1.0))
	if _my_floor_button != null:
		var on_other: bool = (not active_fid.is_empty() and _viewed_floor_id != active_fid)
		_my_floor_button.disabled = active_fid.is_empty()
		_my_floor_button.text = "My Floor" if not on_other else "Return to My Floor"

	# 2. Left Vertical Climb Stack cards.
	_refresh_floor_stack_cards(active_fid)

	# 3. Interactive Canvas state.
	_canvas.active_player_floor_id = active_fid
	_canvas.explored_chunks = explored
	_canvas.discovered_landmarks = _discovered_landmarks
	_canvas.local_player_pos = pos
	_canvas.local_layer_id = active_lid
	_canvas.party_pins = _party_pins_by_floor.get(_viewed_floor_id, []) as Array
	_canvas.corpse_info = corpse_info
	_canvas.npc_quest_markers = _npc_quest_markers
	_canvas.quests_payload = _quests_payload
	_canvas.is_unexplored_floor = is_unexplored
	_canvas.set_schematic(schem, recenter)
	if not recenter:
		_canvas.queue_redraw()
	if _zoom_label != null:
		_zoom_label.text = "%d%%" % int(roundf(_canvas.get_zoom() * 100.0))


func _refresh_floor_stack_cards(active_fid: String) -> void:
	var show_sunken: bool = is_sunken_den_card_visible()
	for fid: String in FloorMapRegistry.get_floor_order():
		var w: Dictionary = _floor_card_widgets.get(fid, {}) as Dictionary
		if w.is_empty():
			continue
		var wrap: Control = w["wrap"] as Control
		if fid == "dungeon_sunken_den":
			wrap.visible = show_sunken
			if not show_sunken:
				continue

		var schem: FloorMapSchematic = FloorMapRegistry.get_schematic(fid)
		if schem == null:
			continue
		var explored: Dictionary = _fog_by_floor.get(fid, {}) as Dictionary
		var is_active: bool = (fid == active_fid)
		var is_selected: bool = (fid == _viewed_floor_id)
		var is_unvisited: bool = explored.is_empty() and not is_active
		var pct: int = schem.compute_exploration_percent(explored)
		var party_arr: Array = _party_pins_by_floor.get(fid, []) as Array
		var qcounts: Dictionary = _count_quest_markers_on_floor(schem)

		var btn: Button = w["btn"] as Button
		var name_lbl: Label = w["name_lbl"] as Label
		var you_badge: Label = w["you_badge"] as Label
		var party_badge: Label = w["party_badge"] as Label
		var quest_badge: Label = w["quest_badge"] as Label
		var pct_lbl: Label = w["pct_lbl"] as Label
		var prog_bar: ProgressBar = w["prog_bar"] as ProgressBar

		var prefix: String = ""
		match fid:
			"floor_01": prefix = "F1 · "
			"floor_02": prefix = "F2 · "
			"floor_03": prefix = "F3 · "
			"floor_04": prefix = "F4 · "
			"dungeon_sunken_den": prefix = "↳ "
		name_lbl.text = "%s%s" % [prefix, schem.short_name]
		name_lbl.add_theme_color_override(
			&"font_color",
			Color(1.0, 0.95, 0.80, 1.0) if is_selected else (UiThemeFactory.COL_TEXT_MUTED if is_unvisited else Color(0.90, 0.93, 0.98, 1.0))
		)

		you_badge.visible = is_active
		party_badge.visible = not party_arr.is_empty()
		if party_badge.visible:
			party_badge.text = "●" if party_arr.size() == 1 else "●%d" % party_arr.size()

		var t_cnt: int = int(qcounts["turnin"])
		var a_cnt: int = int(qcounts["available"])
		var show_q: bool = (not is_unvisited) and (t_cnt > 0 or a_cnt > 0)
		quest_badge.visible = show_q
		if show_q:
			if t_cnt > 0 and a_cnt > 0:
				quest_badge.text = "?%d !%d" % [t_cnt, a_cnt]
				quest_badge.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
			elif t_cnt > 0:
				quest_badge.text = "?%d" % t_cnt
				quest_badge.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
			else:
				quest_badge.text = "!%d" % a_cnt
				quest_badge.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

		pct_lbl.text = "Unexplored" if is_unvisited else "%d%%" % pct
		prog_bar.value = float(pct)

		var bg_col: Color = Color(0.14, 0.18, 0.28, 0.98) if is_selected else (Color(0.05, 0.06, 0.09, 0.86) if is_unvisited else Color(0.08, 0.10, 0.15, 0.94))
		var border_col: Color = UiThemeFactory.COL_GOLD if is_selected else (Color(0.20, 0.24, 0.34, 0.70) if is_unvisited else Color(schem.biome_accent.r * 0.6, schem.biome_accent.g * 0.6, schem.biome_accent.b * 0.6, 0.85))
		var sb: StyleBoxFlat = UiThemeFactory.make_box(bg_col, border_col, 2 if is_selected else 1, 4, 0, 0)
		btn.add_theme_stylebox_override(&"normal", sb)
		btn.add_theme_stylebox_override(&"hover", UiThemeFactory.make_box(bg_col.lightened(0.07), border_col.lightened(0.14), 2 if is_selected else 1, 4, 0, 0))
		btn.add_theme_stylebox_override(&"pressed", sb)
