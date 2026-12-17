class_name TrapProxy
extends Node2D
## Client-only greybox visual proxy for server-authoritative Trapper deployables (Bear Trap / Caltrops).
## Strictly disabled on --headless servers.

var trap_uid: int = 0
var trap_kind: String = "bear_trap"
var radius: float = 22.0
var is_armed: bool = false
var lifetime_remaining: float = 10.0
var tint_color: Color = Color(0.95, 0.58, 0.24, 1.0)
var _phase: float = 0.0
var _redraw_accum: float = 0.0
var _disabled: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		set_process(false)
		return
	z_index = 8
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()


func configure(snap: TrapSnapshot) -> void:
	trap_uid = snap.trap_uid
	apply_snapshot(snap)


func apply_snapshot(snap: TrapSnapshot) -> void:
	trap_kind = snap.trap_kind
	global_position = snap.position
	radius = snap.radius
	is_armed = snap.is_armed
	lifetime_remaining = snap.lifetime_remaining
	tint_color = snap.tint_color
	if not _disabled:
		queue_redraw()


func _process(delta: float) -> void:
	if _disabled:
		return
	_phase += delta * 4.5
	_redraw_accum += delta
	if _redraw_accum >= 0.05:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if _disabled:
		return

	var pulse: float = 0.5 + 0.5 * sin(_phase)
	var fade: float = clampf(lifetime_remaining / 1.5, 0.25, 1.0)
	var alpha: float = (0.88 if is_armed else 0.42) * fade

	if trap_kind == "caltrops":
		# Spiked hazard patch along the floor.
		draw_rect(Rect2(Vector2(-radius, -4.0), Vector2(radius * 2.0, 5.0)), Color(tint_color.r, tint_color.g, tint_color.b, alpha * 0.45), true)
		var count: int = maxi(5, int(radius / 10.0))
		for i: int in range(count):
			var frac: float = float(i) / float(maxi(1, count - 1))
			var sx: float = lerpf(-radius + 6.0, radius - 6.0, frac)
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(sx - 4.0, 0.0),
				Vector2(sx, -8.5 - (1.5 if (i % 2 == 0) else 0.0)),
				Vector2(sx + 4.0, 0.0),
			])
			draw_colored_polygon(pts, Color(tint_color.r, tint_color.g, tint_color.b, alpha))
		if is_armed:
			draw_line(Vector2(-radius, -1.0), Vector2(radius, -1.0), Color(1.0, 0.92, 0.65, alpha * (0.4 + 0.35 * pulse)), 1.4)
	else:
		# Bear Trap metallic jaws + armed pulse indicator.
		var w: float = maxf(24.0, radius * 1.15)
		draw_rect(Rect2(Vector2(-w * 0.5, -5.0), Vector2(w, 6.0)), Color(0.32, 0.35, 0.40, alpha), true)
		draw_rect(Rect2(Vector2(-w * 0.5, -5.0), Vector2(w, 6.0)), Color(tint_color.r, tint_color.g, tint_color.b, alpha), false, 1.6)
		# Jagged teeth
		for tooth_i: int in range(4):
			var tx: float = lerpf(-w * 0.38, w * 0.38, float(tooth_i) / 3.0)
			var tooth_pts: PackedVector2Array = PackedVector2Array([
				Vector2(tx - 2.5, -5.0),
				Vector2(tx, -10.5),
				Vector2(tx + 2.5, -5.0),
			])
			draw_colored_polygon(tooth_pts, Color(0.86, 0.90, 0.96, alpha))
		if is_armed:
			draw_circle(Vector2(0.0, -3.0), 3.0 + 1.2 * pulse, Color(1.0, 0.45, 0.22, 0.7 + 0.3 * pulse))
		else:
			draw_arc(Vector2(0.0, -6.0), 8.0, 0.0, TAU, 16, Color(0.85, 0.88, 0.95, 0.45), 1.4)
