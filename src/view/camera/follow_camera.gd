class_name FollowCamera
extends Camera2D
## Client-only hybrid/adjustable follow camera (Phase 1 Section 6).
## Defaults to responsive middleground framing and allows mouse-wheel zoom within clamped
## bounds to scout the broader floor layout. Automatically disabled on --headless servers.

@export var target_path: NodePath
@export var follow_offset: Vector2 = Vector2(0.0, -48.0)
@export var follow_smoothing: float = 10.0

@export_group("Zoom Bounds")
@export var default_zoom: float = 1.5
@export var min_zoom: float = 0.75
@export var max_zoom: float = 2.5
@export var zoom_step: float = 0.15
@export var zoom_smoothing: float = 12.0

var _target: Node2D = null
var _target_zoom: float = 1.5


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		enabled = false
		set_process(false)
		set_process_unhandled_input(false)
		return

	_target_zoom = clampf(default_zoom, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)

	if not target_path.is_empty():
		var node: Node = get_node_or_null(target_path)
		if node is Node2D:
			set_target(node as Node2D)


func set_target(node: Node2D) -> void:
	_target = node
	if _target != null:
		global_position = _target.global_position + follow_offset


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_zoom = clampf(_target_zoom + zoom_step, min_zoom, max_zoom)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_zoom = clampf(_target_zoom - zoom_step, min_zoom, max_zoom)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_target_zoom = clampf(default_zoom, min_zoom, max_zoom)


func _process(delta: float) -> void:
	if _target != null:
		var desired_pos: Vector2 = _target.global_position + follow_offset
		global_position = global_position.lerp(desired_pos, minf(1.0, follow_smoothing * delta))

	var next_zoom: float = lerpf(zoom.x, _target_zoom, minf(1.0, zoom_smoothing * delta))
	zoom = Vector2(next_zoom, next_zoom)
