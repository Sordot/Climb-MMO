class_name FloorMapOverlay
extends CanvasLayer
## Client-only persistent Metroidvania Fog-of-War Map Overlay (M Key / Esc, Slice 0.15 scrollable window).

const KEY_PAN_SPEED_PX_SEC: float = 2200.0

var _session: NetworkSession = null
## floor_id -> Dictionary{ "cx,cy": true }
var _fog_by_floor: Dictionary = {}
## floor_id -> Array of [peer_id, x, y, layer_id]
var _party_pins_by_floor: Dictionary = {}
## npc_id -> "turnin" | "available" | "in_progress" | ""
var _npc_quest_markers: Dictionary = {}

var _dirty: bool = true
var _last_drawn_pos: Vector2 = Vector2(INF, INF)
var _last_drawn_floor: String = ""
var _last_drawn_layer: String = ""

@onready var _title_label: Label = $Center/Panel/VBox/Header/TitleLabel
@onready var _center_button: Button = get_node_or_null("Center/Panel/VBox/Header/CenterButton") as Button
@onready var _close_button: Button = $Center/Panel/VBox/Header/CloseButton
@onready var _canvas: FloorMapCanvas = $Center/Panel/VBox/MapCanvas
@onready var _legend_bar: PanelContainer = $Center/Panel/VBox/LegendBar
@onready var _legend_row: HBoxContainer = $Center/Panel/VBox/LegendBar/LegendVBox/LegendRow


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		set_process_unhandled_input(false)
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	_setup_legend()
	if _center_button != null:
		_center_button.focus_mode = Control.FOCUS_NONE
		_center_button.pressed.connect(func() -> void:
			_center_button.release_focus()
			if _canvas != null:
				_canvas.center_on_player()
		)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(func() -> void:
		_close_button.release_focus()
		visible = false
	)
	visibility_changed.connect(func() -> void:
		if visible:
			_dirty = true
			_refresh_canvas(true)
		elif _canvas != null:
			_canvas.reset_interaction_state()
	)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _canvas == null:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_HOME or ke.keycode == KEY_SPACE):
			_canvas.center_on_player()
			get_viewport().set_input_as_handled()


func _setup_legend() -> void:
	if _legend_bar != null:
		_legend_bar.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(
				UiThemeFactory.COL_SECTION_BG,
				UiThemeFactory.COL_SECTION_BORDER,
				1, 4, 10, 5
			)
		)
	if _legend_row == null:
		return
	var entries: Array = [
		["player", "You", Color.WHITE, Color(1.0, 0.90, 0.48, 1.0)],
		["party", "Party", Color.WHITE, Color(0.42, 0.95, 0.60, 1.0)],
		["vendor", "Vendor", Color.WHITE, Color(0.98, 0.84, 0.44, 1.0)],
		["bank", "Bank", Color.WHITE, Color(0.68, 0.82, 1.0, 1.0)],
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
		chip.add_theme_constant_override("separation", 4)
		chip.alignment = BoxContainer.ALIGNMENT_CENTER

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.texture = FloorMapCanvas.get_map_icon(key)
		icon_rect.custom_minimum_size = Vector2(16.0, 16.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.modulate = icon_tint
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(icon_rect)

		var lbl: Label = Label.new()
		lbl.text = text
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", label_tint)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(lbl)

		_legend_row.add_child(chip)


func bind_session(session: NetworkSession) -> void:
	_session = session


func add_revealed_chunks(floor_id: String, revealed_chunks: Array) -> void:
	if not _fog_by_floor.has(floor_id):
		_fog_by_floor[floor_id] = {}
	var explored: Dictionary = _fog_by_floor[floor_id] as Dictionary
	for chunk_val: Variant in revealed_chunks:
		explored[str(chunk_val)] = true
	_dirty = true
	if visible:
		_refresh_canvas(false)


func set_party_pins(floor_id: String, pins: Array) -> void:
	_party_pins_by_floor[floor_id] = pins.duplicate()
	_dirty = true
	if visible:
		_refresh_canvas(false)


func set_npc_quest_markers(markers: Dictionary) -> void:
	if markers == _npc_quest_markers:
		return
	_npc_quest_markers = markers.duplicate()
	_dirty = true
	if visible:
		_refresh_canvas(false)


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
	if _dirty or floor_changed or lid != _last_drawn_layer or pos.distance_squared_to(_last_drawn_pos) > 4.0:
		_refresh_canvas(floor_changed)

	# Smooth horizontal keyboard panning (A/D or Left/Right) while player movement is safely paused.
	if _canvas != null and _canvas.is_scrollable():
		var pan_dir: float = 0.0
		if Input.is_action_pressed(&"move_left") or Input.is_key_pressed(KEY_LEFT):
			pan_dir -= 1.0
		if Input.is_action_pressed(&"move_right") or Input.is_key_pressed(KEY_RIGHT):
			pan_dir += 1.0
		if absf(pan_dir) > 0.01:
			_canvas.pan_by_world_dx(pan_dir * KEY_PAN_SPEED_PX_SEC * delta)


func _refresh_canvas(recenter: bool = false) -> void:
	if _session == null or _canvas == null:
		return
	var world: ClientWorldController = _session.get_client_world()
	if world == null:
		return
	var floor_id: String = _session.get_current_floor_id()
	var layer_id: String = _session.get_current_layer_id()
	var explored: Dictionary = _fog_by_floor.get(floor_id, {}) as Dictionary
	var pos: Vector2 = world.get_local_player_position()

	_dirty = false
	_last_drawn_pos = pos
	_last_drawn_floor = floor_id
	_last_drawn_layer = layer_id

	if _title_label != null:
		_title_label.text = "Floor Map [M]  ·  %s (%s)  |  Explored: %d" % [floor_id, layer_id, explored.size()]

	_canvas.floor_node = world.get_current_floor()
	_canvas.floor_id = floor_id
	_canvas.explored_chunks = explored
	_canvas.local_player_pos = pos
	_canvas.party_pins = _party_pins_by_floor.get(floor_id, []) as Array
	_canvas.corpse_info = world.get_corpse_info()
	_canvas.npc_quest_markers = _npc_quest_markers
	if _center_button != null:
		_center_button.visible = _canvas.is_scrollable()
	if recenter:
		_canvas.center_on_player()
	else:
		_canvas.queue_redraw()
