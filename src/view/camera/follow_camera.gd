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

@export_group("Look-Ahead & Floor Bounds (Slice 0.6b)")
@export var look_ahead_walk_px: float = 44.0
@export var look_ahead_run_px: float = 72.0
@export var look_ahead_smoothing: float = 4.2
@export var fall_look_down_px: float = 24.0
@export var crouch_look_down_px: float = 28.0

@export_group("Camera Trauma (View-Only)")
@export var max_shake_px: float = 11.0
@export var trauma_decay_per_sec: float = 2.4
@export var directional_recoil_decay: float = 18.0

var _target: Node2D = null
var _target_zoom: float = 1.5
var _trauma: float = 0.0
var _directional_punch: Vector2 = Vector2.ZERO
var _shake_phase: float = 0.0
var _look_ahead_offset: Vector2 = Vector2.ZERO
var _has_bounds: bool = false
var _bound_min_x: float = -600.0
var _bound_max_x: float = 1600.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	# Run strictly before Parallax2D (priority 0) and FloorAtmosphereLayer (priority 100).
	process_priority = -10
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
		global_position = _clamp_to_floor_bounds(_target.global_position + follow_offset)


func set_horizontal_bounds(min_x: float, max_x: float) -> void:
	_bound_min_x = min_x
	_bound_max_x = max_x
	_has_bounds = max_x > min_x
	if _target != null:
		global_position = _clamp_to_floor_bounds(global_position)


func _clamp_to_floor_bounds(pos: Vector2) -> Vector2:
	if not _has_bounds:
		return pos
	var vp_width: float = get_viewport_rect().size.x
	var safe_zoom: float = maxf(0.1, zoom.x)
	var half_visible_w: float = (vp_width * 0.5) / safe_zoom
	var min_cam_x: float = _bound_min_x + half_visible_w
	var max_cam_x: float = _bound_max_x - half_visible_w
	# Guardrail: Center cleanly when zoomed out wider than the floor so clampf() never receives inverted bounds.
	if min_cam_x >= max_cam_x:
		pos.x = (_bound_min_x + _bound_max_x) * 0.5
	else:
		pos.x = clampf(pos.x, min_cam_x, max_cam_x)
	return pos


func _is_pointer_over_ui() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var hovered: Control = vp.gui_get_hovered_control()
	if hovered == null:
		return false
	var curr: Node = hovered
	while curr != null:
		if curr is CanvasLayer:
			return true
		curr = curr.get_parent()
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if _is_pointer_over_ui():
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_zoom = clampf(_target_zoom + zoom_step, min_zoom, max_zoom)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_zoom = clampf(_target_zoom - zoom_step, min_zoom, max_zoom)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_target_zoom = clampf(default_zoom, min_zoom, max_zoom)


func add_trauma(amount: float, push_dir: Vector2 = Vector2.ZERO) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var clamped_amt: float = clampf(amount, 0.0, 0.85)
	if clamped_amt <= 0.0:
		return
	# Diminishing soft-cap stacking keeps rapid AoE impacts crisp without nauseating oscillation.
	var headroom: float = maxf(0.0, 0.88 - _trauma)
	_trauma = minf(0.88, _trauma + minf(clamped_amt, headroom * 0.85 + clamped_amt * 0.15))
	if push_dir.length_squared() > 0.001:
		var punch_mag: float = clampf(clamped_amt * 12.5, 1.2, 8.0)
		_directional_punch = (_directional_punch + push_dir.normalized() * punch_mag).limit_length(8.5)


## Subtle 1-2 px client-only directional micro-camera nudge on local heavy 2H (Staff/Greatsword) hits.
func add_hit_nudge(dir_x: float, strength_px: float = 1.8) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sign_x: float = 1.0 if dir_x >= 0.0 else -1.0
	var mag: float = clampf(strength_px, 1.0, 2.2)
	_directional_punch = (_directional_punch + Vector2(sign_x * mag, 0.35 * mag)).limit_length(3.5)


func _process(delta: float) -> void:
	var zoom_t: float = 1.0 - exp(-zoom_smoothing * delta)
	var next_zoom: float = lerpf(zoom.x, _target_zoom, zoom_t)
	if absf(next_zoom - _target_zoom) < 0.0005:
		next_zoom = _target_zoom
	if not is_equal_approx(zoom.x, next_zoom):
		zoom = Vector2(next_zoom, next_zoom)

	if _target != null:
		var target_look: Vector2 = Vector2.ZERO
		if _target is PlayerController:
			var pc: PlayerController = _target as PlayerController
			var horiz_dist: float = look_ahead_run_px if pc.current_state == PlayerController.MoveState.RUN else (look_ahead_walk_px if absf(pc.velocity.x) > 15.0 else look_ahead_walk_px * 0.45)
			target_look.x = float(pc.facing) * horiz_dist
			if pc.current_state == PlayerController.MoveState.FALL and pc.velocity.y > 240.0:
				target_look.y = fall_look_down_px
			elif pc.current_state == PlayerController.MoveState.CROUCH:
				target_look.y = crouch_look_down_px

		var look_t: float = 1.0 - exp(-look_ahead_smoothing * delta)
		_look_ahead_offset = _look_ahead_offset.lerp(target_look, look_t)
		var target_origin: Vector2 = (_target as PlayerController).get_interpolated_global_position() if _target is PlayerController else _target.global_position
		var desired_pos: Vector2 = _clamp_to_floor_bounds(target_origin + follow_offset + _look_ahead_offset)
		var follow_t: float = 1.0 - exp(-follow_smoothing * delta)
		global_position = _clamp_to_floor_bounds(global_position.lerp(desired_pos, follow_t))

	if _trauma > 0.001 or _directional_punch.length_squared() > 0.01:
		_shake_phase += delta * 62.0
		var shake_amt: float = _trauma * _trauma * max_shake_px
		var jitter: Vector2 = Vector2(
			sin(_shake_phase * 1.13) + cos(_shake_phase * 2.31) * 0.5,
			cos(_shake_phase * 1.47) + sin(_shake_phase * 2.77) * 0.5
		) * (shake_amt * 0.65)
		var raw_off: Vector2 = jitter + _directional_punch
		if _has_bounds:
			var clamped_world: Vector2 = _clamp_to_floor_bounds(global_position + raw_off)
			offset = clamped_world - global_position
		else:
			offset = raw_off
		_trauma = maxf(0.0, _trauma - trauma_decay_per_sec * delta)
		var recoil_t: float = 1.0 - exp(-directional_recoil_decay * delta)
		_directional_punch = _directional_punch.lerp(Vector2.ZERO, recoil_t)
	elif offset != Vector2.ZERO:
		offset = Vector2.ZERO
