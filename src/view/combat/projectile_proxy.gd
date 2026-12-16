class_name ProjectileProxy
extends Node2D
## Client-only greybox projectile / ground shockwave visual.

var proj_uid: int = 0
var _target_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _radius: float = 7.0
var _is_ground_wave: bool = false
var _tint: Color = Color.WHITE


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	material = LightTextureCache.get_unshaded_material()


func configure(snap: ProjectileSnapshot) -> void:
	proj_uid = snap.proj_uid
	global_position = snap.position
	apply_snapshot(snap)


func apply_snapshot(snap: ProjectileSnapshot) -> void:
	_target_pos = snap.position
	_velocity = snap.velocity
	_radius = snap.radius
	_is_ground_wave = snap.is_ground_wave
	_tint = snap.tint_color
	queue_redraw()


func _process(delta: float) -> void:
	_target_pos += _velocity * delta
	global_position = global_position.lerp(_target_pos, minf(1.0, 24.0 * delta))


func _draw() -> void:
	if _is_ground_wave:
		# Crisp low floor-hugging shockwave block so players can gauge jump clearance.
		var w: float = 26.0
		var h: float = maxf(12.0, _radius * 2.0)
		draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), _tint, true)
		draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), Color.WHITE, false, 1.5)
	else:
		draw_circle(Vector2.ZERO, _radius, _tint)
		draw_circle(Vector2.ZERO, _radius * 0.5, Color.WHITE)
