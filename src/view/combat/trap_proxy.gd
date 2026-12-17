class_name TrapProxy
extends Node2D
## Client-only pixel-art visual proxy for server-authoritative Trapper deployables (Slice 0.8c).
## Replaces 20 Hz procedural _draw() polygons with crisp shaded iron Sprite2D props (light_mask = 1)
## plus a tiny unshaded armed trigger glint, strictly disabled on --headless servers.

const BEAR_TRAP_PATH: String = "res://assets/sprites/props/trap_bear_trap.png"
const CALTROPS_PATH: String = "res://assets/sprites/props/trap_caltrops.png"

static var _cached_bear_tex: Texture2D = null
static var _cached_caltrops_tex: Texture2D = null

var trap_uid: int = 0
var trap_kind: String = "bear_trap"
var radius: float = 22.0
var is_armed: bool = false
var lifetime_remaining: float = 10.0
var tint_color: Color = Color(0.95, 0.58, 0.24, 1.0)

var _phase: float = 0.0
var _disabled: bool = false
var _sprite: Sprite2D = null
var _armed_glint: ColorRect = null
var _configured_kind: String = ""
var _configured_radius: float = -1.0


static func _load_cached(path: String, is_caltrops: bool) -> Texture2D:
	if is_caltrops and _cached_caltrops_tex != null:
		return _cached_caltrops_tex
	if not is_caltrops and _cached_bear_tex != null:
		return _cached_bear_tex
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
	if is_caltrops:
		_cached_caltrops_tex = tex
	else:
		_cached_bear_tex = tex
	return tex


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		set_process(false)
		return
	z_index = 8

	_sprite = Sprite2D.new()
	_sprite.name = "TrapSprite"
	_sprite.centered = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Guardrail: Shaded iron trap body (light_mask = 1, material = null) blends cleanly into cavern lighting.
	_sprite.light_mask = 1
	_sprite.material = null
	add_child(_sprite)

	_armed_glint = ColorRect.new()
	_armed_glint.name = "ArmedGlint"
	_armed_glint.size = Vector2(4.0, 3.0)
	_armed_glint.position = Vector2(-2.0, -5.0)
	_armed_glint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_armed_glint.light_mask = 0
	_armed_glint.material = LightTextureCache.get_unshaded_material()
	_armed_glint.visible = false
	add_child(_armed_glint)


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
	if _disabled or _sprite == null:
		return
	if _configured_kind != trap_kind or not is_equal_approx(_configured_radius, radius):
		_configured_kind = trap_kind
		_configured_radius = radius
		if trap_kind == "caltrops":
			_sprite.texture = _load_cached(CALTROPS_PATH, true)
			_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			_sprite.region_enabled = true
			var span_w: float = maxf(48.0, roundf(radius * 2.0))
			_sprite.region_rect = Rect2(0.0, 0.0, span_w, 12.0)
			_sprite.offset = Vector2(0.0, -6.0)
			if _armed_glint != null:
				_armed_glint.size = Vector2(span_w - 8.0, 1.5)
				_armed_glint.position = Vector2(-(span_w - 8.0) * 0.5, -2.0)
		else:
			_sprite.texture = _load_cached(BEAR_TRAP_PATH, false)
			_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			_sprite.region_enabled = false
			_sprite.offset = Vector2(0.0, -8.0)
			if _armed_glint != null:
				_armed_glint.size = Vector2(4.0, 3.0)
				_armed_glint.position = Vector2(-2.0, -5.0)
	_update_visual_state()


func _process(delta: float) -> void:
	if _disabled:
		return
	_phase += delta * 4.5
	_update_visual_state()


func _update_visual_state() -> void:
	if _sprite == null:
		return
	var fade: float = clampf(lifetime_remaining / 1.5, 0.28, 1.0)
	var base_alpha: float = (1.0 if is_armed else 0.52) * fade
	_sprite.modulate = Color(1.0, 1.0, 1.0, base_alpha)
	if _armed_glint != null:
		_armed_glint.visible = is_armed
		if is_armed:
			var pulse: float = 0.5 + 0.5 * sin(_phase)
			_armed_glint.color = Color(tint_color.r, tint_color.g, tint_color.b, (0.35 + 0.55 * pulse) * fade)
