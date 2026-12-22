class_name ProjectileProxy
extends Node2D
## Client-only pixel-art visual proxy for class projectiles & ground shockwaves (Slice 0.8c -> 0.20b).
## Routes strictly by ProjectileSnapshot.visual_kind (4-bit packed flags), orients directional
## sprites cleanly to velocity.angle() with left-flight flip_v protection, renders zero-churn
## fixed ring-buffer wind-slip / soul ribbons, and throttles pooled trail motes into CombatVfxLayer.
## Strictly unshaded (light_mask = 0, TEXTURE_FILTER_NEAREST) with PHYSICS_INTERPOLATION_MODE_OFF.

const GROUND_WAVE_PATH: String = "res://assets/sprites/props/ground_shockwave.png"
const PROJ_ARROW_PATH: String = "res://assets/sprites/vfx/proj_arrow.png"
const PROJ_ARCANE_PATH: String = "res://assets/sprites/vfx/proj_arcane_bolt.png"
const PROJ_SPIRIT_BOLT_PATH: String = "res://assets/sprites/vfx/proj_spirit_bolt.png"
const PROJ_FIREBALL_PATH: String = "res://assets/sprites/vfx/proj_fireball.png"
const PROJ_CURSE_HEX_PATH: String = "res://assets/sprites/vfx/proj_curse_hex.png"
const PROJ_SOUL_SIPHON_PATH: String = "res://assets/sprites/vfx/proj_soul_siphon.png"
const PROJ_ORB_PATH: String = "res://assets/sprites/vfx/proj_spirit_orb.png"
const PROJ_SHALE_BOMB_PATH: String = "res://assets/sprites/vfx/proj_shale_bomb.png"

const TRAIL_RING_SIZE: int = 7
const TRAIL_SAMPLE_INTERVAL_SEC: float = 0.016
const MOTE_CADENCE_FAST_SEC: float = 0.045
const MOTE_CADENCE_STD_SEC: float = 0.055

static var _tex_cache: Dictionary = {}

var proj_uid: int = 0
var _target_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _radius: float = 7.0
var _is_enemy: bool = false
var _is_ground_wave: bool = false
var _visual_kind: int = ProjectileBody.VisualKind.AUTO
var _tint: Color = Color.WHITE
var _configured_sig: String = ""
var _sprite: Sprite2D = null
var _rotates_with_vel: bool = false
var _spins_in_flight: bool = false
var _gravity: float = 0.0
var _use_ribbon_trail: bool = false
var _pulse_anim: bool = false
var _base_scale: Vector2 = Vector2.ONE
var _pulse_phase: float = 0.0

var _vfx_layer: CombatVfxLayer = null
var _bot_lightweight: bool = false
var _mote_timer: float = 0.0

# Pre-allocated fixed-size trail ring buffer (world-space points, unconditionally cleared on configure/reuse).
var _trail_pts: PackedVector2Array = PackedVector2Array()
var _trail_head: int = 0
var _trail_count: int = 0
var _trail_sample_timer: float = 0.0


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
	_trail_pts.resize(TRAIL_RING_SIZE)
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_sprite = Sprite2D.new()
	_sprite.name = "ProjectileSprite"
	_sprite.centered = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.light_mask = 0
	_sprite.material = LightTextureCache.get_unshaded_material()
	add_child(_sprite)


func reset_trail_buffer() -> void:
	_trail_head = 0
	_trail_count = 0
	_trail_sample_timer = 0.0
	_mote_timer = 0.0
	_pulse_phase = 0.0


func configure(snap: ProjectileSnapshot, vfx_layer: CombatVfxLayer = null, bot_lightweight: bool = false) -> void:
	proj_uid = snap.proj_uid
	_vfx_layer = vfx_layer
	_bot_lightweight = bot_lightweight
	global_position = snap.position
	_configured_sig = ""
	# Guardrail: Unconditionally reset trail ring buffer on every spawn/reuse (zero cross-screen streaks).
	reset_trail_buffer()
	_push_trail_point(snap.position)
	apply_snapshot(snap)


func apply_snapshot(snap: ProjectileSnapshot) -> void:
	_target_pos = snap.position
	_velocity = snap.velocity
	_radius = snap.radius
	_is_enemy = snap.is_enemy
	_is_ground_wave = snap.is_ground_wave
	_visual_kind = snap.visual_kind
	_tint = snap.tint_color

	if DisplayServer.get_name() == "headless" or _sprite == null:
		return

	var sig: String = "%d|%d|%d|%.1f|%x" % [_visual_kind, 1 if _is_ground_wave else 0, 1 if _is_enemy else 0, _radius, _tint.to_rgba32()]
	if sig != _configured_sig:
		_configured_sig = sig
		_apply_sprite_kind()

	_update_orientation()


func _update_orientation() -> void:
	if _sprite == null:
		return
	if _is_ground_wave or _visual_kind == ProjectileBody.VisualKind.GROUND_WAVE:
		# Guardrail: Leave GROUND_WAVE (Fungal Golem / Stoneback Matriarch) 100% untouched.
		_sprite.rotation = 0.0
		_sprite.flip_v = false
		if absf(_velocity.x) > 1.0:
			_sprite.flip_h = _velocity.x < 0.0
	elif _spins_in_flight:
		_sprite.flip_h = false
		_sprite.flip_v = false
	elif _rotates_with_vel and _velocity.length_squared() > 4.0:
		var ang: float = _velocity.angle()
		_sprite.flip_h = false
		_sprite.rotation = ang
		# Guardrail: Mirror vertically when flying left (|angle| > PI/2) so asymmetric sprites stay upright.
		_sprite.flip_v = absf(ang) > (PI * 0.5)
	else:
		_sprite.flip_h = false
		_sprite.flip_v = false
		_sprite.rotation = 0.0


func _resolve_effective_kind() -> int:
	if _is_ground_wave:
		return ProjectileBody.VisualKind.GROUND_WAVE
	if _visual_kind != ProjectileBody.VisualKind.AUTO:
		return _visual_kind
	if _is_enemy:
		return ProjectileBody.VisualKind.ENEMY_VENOM
	if _radius <= 6.2:
		return ProjectileBody.VisualKind.ARROW
	if _radius >= 11.0:
		return ProjectileBody.VisualKind.PYROCLASM_FIREBALL
	if _radius <= 7.5:
		return ProjectileBody.VisualKind.WIZARD_ARCANE_BOLT
	return ProjectileBody.VisualKind.CURSE_HEX


func _apply_sprite_kind() -> void:
	var eff_kind: int = _resolve_effective_kind()
	_use_ribbon_trail = false
	_pulse_anim = false
	_spins_in_flight = false
	_gravity = 0.0
	_base_scale = Vector2.ONE

	match eff_kind:
		ProjectileBody.VisualKind.GROUND_WAVE:
			_rotates_with_vel = false
			_sprite.texture = _get_tex(GROUND_WAVE_PATH)
			_sprite.modulate = _tint
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.ARROW:
			_rotates_with_vel = true
			_use_ribbon_trail = true
			_sprite.texture = _get_tex(PROJ_ARROW_PATH)
			# Blend bow-tier hue subtly while preserving crisp steel glint & warm wood shaft.
			_sprite.modulate = Color.WHITE.lerp(_tint.lightened(0.28), 0.24)
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.WIZARD_ARCANE_BOLT:
			_rotates_with_vel = true
			_use_ribbon_trail = true
			_pulse_anim = true
			_sprite.texture = _get_tex(PROJ_ARCANE_PATH)
			# Preserve luminous cyan/violet crystalline bolt; let Quartz Wand shift hue cleanly toward amethyst.
			var is_violet_wand: bool = _tint.r > 0.68 and _tint.b > 0.85
			_sprite.modulate = Color(1.0, 0.82, 1.0, 1.0) if is_violet_wand else Color.WHITE
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.MYSTIC_SPIRIT_BOLT:
			_rotates_with_vel = true
			_use_ribbon_trail = true
			_pulse_anim = true
			_sprite.texture = _get_tex(PROJ_SPIRIT_BOLT_PATH)
			_sprite.modulate = Color.WHITE
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
			_rotates_with_vel = true
			_use_ribbon_trail = true
			_pulse_anim = true
			_sprite.texture = _get_tex(PROJ_FIREBALL_PATH)
			_sprite.modulate = Color.WHITE
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.CURSE_HEX:
			_rotates_with_vel = true
			_use_ribbon_trail = true
			_pulse_anim = true
			_sprite.texture = _get_tex(PROJ_CURSE_HEX_PATH)
			_sprite.modulate = Color.WHITE
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.SOUL_SIPHON:
			_rotates_with_vel = true
			_use_ribbon_trail = true
			_pulse_anim = true
			_sprite.texture = _get_tex(PROJ_SOUL_SIPHON_PATH)
			_sprite.modulate = Color.WHITE
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.TINKER_BOMB:
			_rotates_with_vel = false
			_spins_in_flight = true
			_gravity = CombatZoneRuntime.BOMB_GRAVITY
			_use_ribbon_trail = false
			_sprite.texture = _get_tex(PROJ_SHALE_BOMB_PATH)
			_sprite.modulate = Color.WHITE
			_base_scale = Vector2.ONE
		ProjectileBody.VisualKind.ENEMY_VENOM:
			_rotates_with_vel = true
			_sprite.texture = _get_tex(PROJ_ORB_PATH)
			_sprite.modulate = _tint.lightened(0.12)
			var sc_e: float = clampf((_radius * 2.0) / 18.0, 0.70, 1.25)
			_base_scale = Vector2(sc_e, sc_e)
		_:
			_rotates_with_vel = false
			_sprite.texture = _get_tex(PROJ_ORB_PATH)
			_sprite.modulate = _tint
			var sc_o: float = clampf((_radius * 2.0) / 18.0, 0.80, 1.35)
			_base_scale = Vector2(sc_o, sc_o)

	_sprite.scale = _base_scale
	_sprite.visible = _sprite.texture != null
	queue_redraw()


func _push_trail_point(pt: Vector2) -> void:
	if _trail_pts.size() < TRAIL_RING_SIZE:
		_trail_pts.resize(TRAIL_RING_SIZE)
	_trail_pts[_trail_head] = pt
	_trail_head = (_trail_head + 1) % TRAIL_RING_SIZE
	if _trail_count < TRAIL_RING_SIZE:
		_trail_count += 1


func _process(delta: float) -> void:
	if _gravity > 0.0:
		var half_vy: float = _velocity.y + 0.5 * _gravity * delta
		_target_pos += Vector2(_velocity.x * delta, half_vy * delta)
		_velocity.y += _gravity * delta
	else:
		_target_pos += _velocity * delta
	global_position = global_position.lerp(_target_pos, 1.0 - exp(-24.0 * delta))

	if _is_ground_wave or _visual_kind == ProjectileBody.VisualKind.GROUND_WAVE:
		return

	if _spins_in_flight and _sprite != null:
		var spin_dir: float = 1.0 if _velocity.x >= 0.0 else -1.0
		_sprite.rotation += spin_dir * 12.0 * delta

	if _pulse_anim and _sprite != null:
		_pulse_phase += delta * 18.0
		var p_sc: float = 1.0 + 0.055 * sin(_pulse_phase)
		_sprite.scale = _base_scale * p_sc

	if _use_ribbon_trail and not _bot_lightweight:
		_trail_sample_timer -= delta
		if _trail_sample_timer <= 0.0:
			_trail_sample_timer = TRAIL_SAMPLE_INTERVAL_SEC
			_push_trail_point(global_position)
		queue_redraw()

	# Guardrail: Pool-safe throttled trail motes (0.045-0.055s cadence, skipped on --bot & --headless).
	if not _bot_lightweight and _vfx_layer != null and is_instance_valid(_vfx_layer):
		var eff_kind: int = _resolve_effective_kind()
		if eff_kind != ProjectileBody.VisualKind.ARROW and eff_kind != ProjectileBody.VisualKind.GROUND_WAVE:
			_mote_timer -= delta
			if _mote_timer <= 0.0:
				var fast_motes: bool = (
					eff_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL
					or eff_kind == ProjectileBody.VisualKind.SOUL_SIPHON
					or eff_kind == ProjectileBody.VisualKind.TINKER_BOMB
				)
				_mote_timer = MOTE_CADENCE_FAST_SEC if fast_motes else MOTE_CADENCE_STD_SEC
				var vdir: Vector2 = _velocity.normalized() if _velocity.length_squared() > 1.0 else Vector2.RIGHT
				_vfx_layer.spawn_proj_trail_mote(global_position - vdir * 6.0, vdir, eff_kind, _tint)


func _draw() -> void:
	if _sprite == null or not _sprite.visible:
		if _is_ground_wave:
			var w: float = 26.0
			var h: float = maxf(12.0, _radius * 2.0)
			draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), _tint, true)
			draw_rect(Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), Color.WHITE, false, 1.5)
		else:
			draw_circle(Vector2.ZERO, _radius, _tint)
			draw_circle(Vector2.ZERO, _radius * 0.5, Color.WHITE)
		return

	if not _use_ribbon_trail or _bot_lightweight or _trail_count < 2:
		return

	var eff_kind: int = _resolve_effective_kind()
	var ribbon_col: Color = _tint
	var max_w: float = 2.0
	var base_alpha: float = 0.55
	match eff_kind:
		ProjectileBody.VisualKind.ARROW:
			ribbon_col = Color(0.88, 0.94, 1.0, 1.0).lerp(_tint, 0.25)
			max_w = 1.8
			base_alpha = 0.52
		ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
			ribbon_col = Color(1.0, 0.56, 0.16, 1.0)
			max_w = 5.5
			base_alpha = 0.44
		ProjectileBody.VisualKind.SOUL_SIPHON:
			ribbon_col = Color(0.32, 0.96, 0.74, 1.0)
			max_w = 4.0
			base_alpha = 0.46
		ProjectileBody.VisualKind.CURSE_HEX:
			ribbon_col = Color(0.84, 0.32, 1.0, 1.0)
			max_w = 3.2
			base_alpha = 0.44
		ProjectileBody.VisualKind.MYSTIC_SPIRIT_BOLT:
			ribbon_col = Color(0.68, 0.98, 0.76, 1.0)
			max_w = 2.6
			base_alpha = 0.48
		_:
			ribbon_col = _tint.lightened(0.22)
			max_w = 2.6
			base_alpha = 0.48

	# Walk oldest -> newest ring points in local coordinates (zero allocations).
	var oldest_idx: int = (_trail_head - _trail_count + TRAIL_RING_SIZE) % TRAIL_RING_SIZE
	var prev_local: Vector2 = _trail_pts[oldest_idx] - global_position
	for step_i: int in range(1, _trail_count):
		var cur_idx: int = (oldest_idx + step_i) % TRAIL_RING_SIZE
		var cur_local: Vector2 = _trail_pts[cur_idx] - global_position
		var frac: float = float(step_i) / float(_trail_count)
		var seg_col: Color = Color(ribbon_col.r, ribbon_col.g, ribbon_col.b, base_alpha * frac)
		draw_line(prev_local, cur_local, seg_col, maxf(1.0, max_w * frac))
		prev_local = cur_local
	draw_line(prev_local, Vector2.ZERO, Color(ribbon_col.r, ribbon_col.g, ribbon_col.b, base_alpha), max_w)
