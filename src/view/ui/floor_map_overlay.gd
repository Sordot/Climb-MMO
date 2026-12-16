class_name FloorMapOverlay
extends CanvasLayer
## Client-only persistent Metroidvania Fog-of-War Map Overlay (M Key / Esc).

var _session: NetworkSession = null
## floor_id -> Dictionary{ "cx,cy": true }
var _fog_by_floor: Dictionary = {}
## floor_id -> Array of [peer_id, x, y, layer_id]
var _party_pins_by_floor: Dictionary = {}

@onready var _title_label: Label = $Center/Panel/VBox/Header/TitleLabel
@onready var _close_button: Button = $Center/Panel/VBox/Header/CloseButton
@onready var _canvas: FloorMapCanvas = $Center/Panel/VBox/MapCanvas


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(func() -> void:
		_close_button.release_focus()
		visible = false
	)


func bind_session(session: NetworkSession) -> void:
	_session = session


func add_revealed_chunks(floor_id: String, revealed_chunks: Array) -> void:
	if not _fog_by_floor.has(floor_id):
		_fog_by_floor[floor_id] = {}
	var explored: Dictionary = _fog_by_floor[floor_id] as Dictionary
	for chunk_val: Variant in revealed_chunks:
		explored[str(chunk_val)] = true
	if visible:
		_refresh_canvas()


func set_party_pins(floor_id: String, pins: Array) -> void:
	_party_pins_by_floor[floor_id] = pins.duplicate()
	if visible:
		_refresh_canvas()


func _process(_delta: float) -> void:
	if visible:
		_refresh_canvas()


func _refresh_canvas() -> void:
	if _session == null or _canvas == null:
		return
	var world: ClientWorldController = _session.get_client_world()
	if world == null:
		return
	var floor_id: String = _session.get_current_floor_id()
	var layer_id: String = _session.get_current_layer_id()
	var explored: Dictionary = _fog_by_floor.get(floor_id, {}) as Dictionary

	if _title_label != null:
		_title_label.text = "Floor Map [M]  ·  %s (%s)  |  Explored: %d" % [floor_id, layer_id, explored.size()]

	_canvas.floor_node = world.get_current_floor()
	_canvas.floor_id = floor_id
	_canvas.explored_chunks = explored
	_canvas.local_player_pos = world.get_local_player_position()
	_canvas.party_pins = _party_pins_by_floor.get(floor_id, []) as Array
	_canvas.corpse_info = world.get_corpse_info()
	_canvas.queue_redraw()
