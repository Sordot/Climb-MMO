class_name ProjectileProxy
extends Node2D
## Client-only visual proxy for projectiles and floor-hugging enemy shockwaves (Slice 0.8c).
## Orb projectiles render crisp unshaded circles; ground shockwaves render a 1-for-1 pixel-art
## jagged wave crest (26x14, unshaded, light_mask = 0) matching exact jump-clearance bounds.

const GROUND_WAVE_PATH: String = "res://assets/sprites/props/ground_shockwave.png"

static var _cached_wave_tex: Texture2D = null

var proj_uid: int = 0
var _target_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _radius: float = 7.0
var _is_ground_wave: bool = false
var _tint: Color = Color.WHITE
var _has_drawn_config: bool = false
var _wave_sprite: Sprite2D = null


static func _get_wave_texture() -> Texture2D:
	if _cached_wave_tex != null:
		return _cached_wave_tex
	if ResourceLoader.exists(GROUND_WAVE_PATH):
		var res: Resource = ResourceLoader.load(GROUND_WAVE_PATH)
		if res is Texture2D:
			_cached_wave_tex = res as Texture2D
			return _cached_wave_tex
	var abs_path: String = ProjectSettings.globalize_path(GROUND_WAVE_PATH)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			_cached_wave_tex = ImageTexture.create_from_image(img)
			return _cached_wave_tex
	return null


func _ready() -> void:
	# Guardrail: ProjectileProxy drives manual velocity extrapolation + exponential smoothing in _process().
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()


func configure(snap: ProjectileSnapshot) -> void:
	proj_uid = snap.proj_uid
	global_position = snap.position
	_has_drawn_config = false
	apply_snapshot(snap)


func apply_snapshot(snap: ProjectileSnapshot) -> void:
	_target_pos = snap.position
	_velocity = snap.velocity
	var visual_changed: bool = (
		not _has_drawn_config
		or not is_equal_approx(_radius, snap.radius)
		or _is_ground_wave != snap.is_ground_wave
		or _tint != snap.tint_color
	)
	_radius = snap.radius
	_is_ground_wave = snap.is_ground_wave
	_tint = snap.tint_color

	if DisplayServer.get_name() == "headless":
		return

	if _is_ground_wave:
		_ensure_wave_sprite()
		if _wave_sprite != null:
			_wave_sprite.visible = true
			_wave_sprite.modulate = _tint
			if absf(_velocity.x) > 1.0:
				_wave_sprite.flip_h = _velocity.x < 0.0
		if visual_changed:
			_has_drawn_config = true
			queue_redraw()
	else:
		if _wave_sprite != null:
			_wave_sprite.visible = false
		if visual_changed:
			_has_drawn_config = true
			queue_redraw()


func _ensure_wave_sprite() -> void:
	if _wave_sprite != null:
		return
	var tex: Texture2D = _get_wave_texture()
	if tex == null:
		return
	_wave_sprite = Sprite2D.new()
	_wave_sprite.name = "GroundWaveSprite"
	_wave_sprite.texture = tex
	_wave_sprite.centered = true
	_wave_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Guardrail: Crisp unshaded shockwave crest (light_mask = 0) at exact 1-for-1 26x14 hitbox scale.
	_wave_sprite.light_mask = 0
	_wave_sprite.material = LightTextureCache.get_unshaded_material()
	add_child(_wave_sprite)


func _process(delta: float) -> void:
	_target_pos += _velocity * delta
	global_position = global_position.lerp(_target_pos, 1.0 - exp(-24.0 * delta))


func _draw() -> void:
	if _is_ground_wave:
		if _wave_sprite != null and _wave_sprite.visible:
			return
		# Fallback if shockwave texture unavailable
		var w: float = 26.0
		var h: float = maxf(12.0, _radius * 2.0)
		draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), _tint, true)
		draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), Color.WHITE, false, 1.5)
	else:
		draw_circle(Vector2.ZERO, _radius, _tint)
		draw_circle(Vector2.ZERO, _radius * 0.5, Color.WHITE)
