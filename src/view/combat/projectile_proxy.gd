class_name ProjectileProxy
extends Node2D
## Client-only pixel-art visual proxy for class projectiles & ground shockwaves (Slice 0.8c / 0.9 M3).
## Ground shockwaves render a 1-for-1 26x14 jagged wave crest; ranged projectiles render crisp
## directional class sprites (arrow, arcane bolt, fireball, or tinted spirit/enemy orb), strictly
## unshaded (light_mask = 0, TEXTURE_FILTER_NEAREST) with PHYSICS_INTERPOLATION_MODE_OFF.

const GROUND_WAVE_PATH: String = "res://assets/sprites/props/ground_shockwave.png"
const PROJ_ARROW_PATH: String = "res://assets/sprites/vfx/proj_arrow.png"
const PROJ_ARCANE_PATH: String = "res://assets/sprites/vfx/proj_arcane_bolt.png"
const PROJ_FIREBALL_PATH: String = "res://assets/sprites/vfx/proj_fireball.png"
const PROJ_ORB_PATH: String = "res://assets/sprites/vfx/proj_spirit_orb.png"

static var _tex_cache: Dictionary = {}

var proj_uid: int = 0
var _target_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _radius: float = 7.0
var _is_enemy: bool = false
var _is_ground_wave: bool = false
var _tint: Color = Color.WHITE
var _configured_sig: String = ""
var _sprite: Sprite2D = null
var _rotates_with_vel: bool = false


static func _get_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()

	_sprite = Sprite2D.new()
	_sprite.name = "ProjectileSprite"
	_sprite.centered = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.light_mask = 0
	_sprite.material = LightTextureCache.get_unshaded_material()
	add_child(_sprite)


func configure(snap: ProjectileSnapshot) -> void:
	proj_uid = snap.proj_uid
	global_position = snap.position
	_configured_sig = ""
	apply_snapshot(snap)


func apply_snapshot(snap: ProjectileSnapshot) -> void:
	_target_pos = snap.position
	_velocity = snap.velocity
	_radius = snap.radius
	_is_enemy = snap.is_enemy
	_is_ground_wave = snap.is_ground_wave
	_tint = snap.tint_color

	if DisplayServer.get_name() == "headless" or _sprite == null:
		return

	var sig: String = "%d|%d|%.1f|%x" % [1 if _is_ground_wave else 0, 1 if _is_enemy else 0, _radius, _tint.to_rgba32()]
	if sig != _configured_sig:
		_configured_sig = sig
		_apply_sprite_kind()

	if _is_ground_wave:
		_sprite.rotation = 0.0
		if absf(_velocity.x) > 1.0:
			_sprite.flip_h = _velocity.x < 0.0
	elif _rotates_with_vel and _velocity.length_squared() > 4.0:
		_sprite.flip_h = false
		_sprite.rotation = _velocity.angle()
	else:
		_sprite.flip_h = false
		_sprite.rotation = 0.0


func _apply_sprite_kind() -> void:
	if _is_ground_wave:
		_rotates_with_vel = false
		_sprite.texture = _get_tex(GROUND_WAVE_PATH)
		_sprite.modulate = _tint
		_sprite.scale = Vector2.ONE
	elif _is_enemy:
		# Crisp toxic-tinted venom spit / enemy airborne projectile rotated along trajectory.
		_rotates_with_vel = true
		_sprite.texture = _get_tex(PROJ_ORB_PATH)
		_sprite.modulate = _tint.lightened(0.12)
		var sc: float = clampf(_radius / 6.5, 0.90, 1.45)
		_sprite.scale = Vector2(sc, sc)
	elif _radius <= 6.2:
		# Trapper Hunting Shot (feathered right-facing arrow).
		_rotates_with_vel = true
		_sprite.texture = _get_tex(PROJ_ARROW_PATH)
		_sprite.modulate = Color.WHITE
		_sprite.scale = Vector2.ONE
	elif _radius >= 11.0:
		# Wizard Pyroclasm (molten right-facing fireball).
		_rotates_with_vel = true
		_sprite.texture = _get_tex(PROJ_FIREBALL_PATH)
		_sprite.modulate = Color.WHITE
		_sprite.scale = Vector2.ONE
	elif _radius <= 7.5 and _tint.b > _tint.r + 0.15 and _tint.g > 0.55:
		# Wizard Arcane Bolt (right-facing cyan crystalline bolt).
		_rotates_with_vel = true
		_sprite.texture = _get_tex(PROJ_ARCANE_PATH)
		_sprite.modulate = Color.WHITE
		_sprite.scale = Vector2.ONE
	else:
		# Mystic Spirit Bolt / Curse of Frailty / Soul Siphon / edge-case orbs.
		_rotates_with_vel = false
		_sprite.texture = _get_tex(PROJ_ORB_PATH)
		_sprite.modulate = _tint
		var sc_o: float = clampf(_radius / 7.5, 0.85, 1.35)
		_sprite.scale = Vector2(sc_o, sc_o)

	_sprite.visible = _sprite.texture != null
	if not _sprite.visible:
		queue_redraw()


func _process(delta: float) -> void:
	_target_pos += _velocity * delta
	global_position = global_position.lerp(_target_pos, 1.0 - exp(-24.0 * delta))


func _draw() -> void:
	if _sprite != null and _sprite.visible:
		return
	if _is_ground_wave:
		var w: float = 26.0
		var h: float = maxf(12.0, _radius * 2.0)
		draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), _tint, true)
		draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), Color.WHITE, false, 1.5)
	else:
		draw_circle(Vector2.ZERO, _radius, _tint)
		draw_circle(Vector2.ZERO, _radius * 0.5, Color.WHITE)
