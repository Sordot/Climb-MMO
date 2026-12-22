class_name WorldGadgetProxy
extends Node2D
## Pre-pooled client proxy for deployed Tinkering gadgets (Prism Signal Flare & Clockwork Decoy).
## Zero runtime queue_free() churn, 0 extra PointLight2Ds (shared unshaded additive halo only).

const FLARE_TEX_PATH: String = "res://assets/sprites/props/prop_signal_flare.png"
const DECOY_TEX_PATH: String = "res://assets/sprites/props/prop_clockwork_decoy.png"

var active: bool = false
var gadget_uid: int = 0
var kind: String = ""
var remaining_sec: float = 0.0
var max_duration_sec: float = 15.0
var hp: float = 90.0
var max_hp: float = 90.0
var aura_radius: float = 160.0

var _sprite: Sprite2D = null
var _halo: Sprite2D = null
var _flare_tex: Texture2D = null
var _decoy_tex: Texture2D = null
var _anim_t: float = 0.0
var _font: Font = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	_font = ThemeDB.fallback_font
	if ResourceLoader.exists(FLARE_TEX_PATH):
		_flare_tex = ResourceLoader.load(FLARE_TEX_PATH) as Texture2D
	if ResourceLoader.exists(DECOY_TEX_PATH):
		_decoy_tex = ResourceLoader.load(DECOY_TEX_PATH) as Texture2D

	_halo = Sprite2D.new()
	_halo.name = "GadgetHalo"
	_halo.texture = LightTextureCache.get_radial_light()
	_halo.material = LightTextureCache.get_unshaded_additive_material()
	_halo.light_mask = 0
	_halo.position = Vector2(0.0, -14.0)
	_halo.scale = Vector2(0.65, 0.65)
	_halo.z_index = -1
	_halo.visible = false
	add_child(_halo)

	_sprite = Sprite2D.new()
	_sprite.name = "GadgetSprite"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)


func configure_gadget(
	uid: int,
	g_kind: String,
	pos: Vector2,
	rem_sec: float,
	max_dur: float,
	cur_hp: float,
	cur_max_hp: float,
	radius: float
) -> void:
	active = true
	gadget_uid = uid
	kind = g_kind
	global_position = pos
	remaining_sec = maxf(0.0, rem_sec)
	max_duration_sec = maxf(0.5, max_dur)
	hp = maxf(0.0, cur_hp)
	max_hp = maxf(1.0, cur_max_hp)
	aura_radius = radius
	visible = true

	if _sprite != null:
		if kind == "flare":
			_sprite.texture = _flare_tex
			_sprite.offset = Vector2(0.0, -10.0)
			_sprite.light_mask = 0
			_sprite.material = LightTextureCache.get_unshaded_material()
		else:
			_sprite.texture = _decoy_tex
			_sprite.offset = Vector2(0.0, -14.0)
			_sprite.light_mask = 1
			_sprite.material = null
	if _halo != null:
		_halo.visible = (kind == "flare")
		_halo.modulate = Color(0.76, 0.44, 1.0, 0.34)
	queue_redraw()


func deactivate() -> void:
	if not active and not visible:
		return
	active = false
	gadget_uid = 0
	kind = ""
	visible = false
	if _halo != null:
		_halo.visible = false
	queue_redraw()


func _process(delta: float) -> void:
	if not active:
		return
	_anim_t += delta
	remaining_sec = maxf(0.0, remaining_sec - delta)
	if kind == "flare" and _halo != null:
		var pulse: float = 0.62 + 0.08 * sin(_anim_t * 5.0)
		_halo.scale = Vector2(pulse, pulse)
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	if kind == "flare":
		# Crisp subtle unshaded ground aura pulse ring + micro duration readout
		var pulse_a: float = 0.20 + 0.08 * sin(_anim_t * 4.5)
		draw_arc(Vector2(0.0, -2.0), aura_radius, 0.0, TAU, 48, Color(0.78, 0.52, 1.0, pulse_a), 1.5, false)
		if _font != null:
			var lbl: String = "+5%% DMG (%.0fs)" % ceilf(remaining_sec)
			draw_string(_font, Vector2(-34.0, -26.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.90, 0.78, 1.0, 0.92))
	elif kind == "decoy":
		# Micro unshaded HP bar + countdown above Clockwork Decoy
		var bar_w: float = 30.0
		var bar_h: float = 4.0
		var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		var bar_rect: Rect2 = Rect2(-bar_w * 0.5, -34.0, bar_w, bar_h)
		draw_rect(bar_rect.grow(1.0), Color(0.06, 0.07, 0.10, 0.92), true)
		draw_rect(Rect2(bar_rect.position, Vector2(bar_w * ratio, bar_h)), Color(0.98, 0.74, 0.28, 1.0), true)
		if _font != null:
			draw_string(_font, Vector2(-18.0, -38.0), "DECOY %.0fs" % ceilf(remaining_sec), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.90, 0.62, 0.92))
