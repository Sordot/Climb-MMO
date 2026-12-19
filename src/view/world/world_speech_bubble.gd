class_name WorldSpeechBubble
extends Panel
## Compact, non-colliding, camera-clamped world-space speech bubble (Slice 0.14d).
## Uses a fixed-layout Panel (never PanelContainer) with explicit pre-measured Label bounds
## so Godot's Container autowrap pass can never inflate height on frame 0.

const BUBBLE_SCALE: float = 0.72
const FONT_SIZE: int = 11
const MIN_INNER_W: float = 64.0
const MAX_INNER_W: float = 204.0 # (204 + 12) * 0.72 = ~155.5 px world width
const PAD_X: float = 6.0
const PAD_Y: float = 3.0
const FADE_SEC: float = 0.65

var _label: Label = null
var _timer: float = 0.0
var _anchor_y: float = -84.0
var _world_w: float = 0.0
var _world_h: float = 0.0
var _border_color: Color = Color(0.86, 0.72, 0.36, 0.85)
var _text_color: Color = Color(0.96, 0.94, 0.88, 1.0)
var _initialized: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_built()


func configure_style(border_color: Color, text_color: Color, z_order: int = 18) -> void:
	_border_color = border_color
	_text_color = text_color
	z_index = z_order
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_built()
	var sb: StyleBoxFlat = UiThemeFactory.make_box(Color(0.055, 0.070, 0.105, 0.92), _border_color, 1, 3, 0, 0)
	add_theme_stylebox_override(&"panel", sb)
	if _label != null:
		_label.add_theme_color_override(&"font_color", _text_color)


func _ensure_built() -> void:
	if _initialized or DisplayServer.get_name() == "headless":
		return
	_initialized = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scale = Vector2(BUBBLE_SCALE, BUBBLE_SCALE)
	light_mask = 0
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	material = unshaded

	var sb: StyleBoxFlat = UiThemeFactory.make_box(Color(0.055, 0.070, 0.105, 0.92), _border_color, 1, 3, 0, 0)
	add_theme_stylebox_override(&"panel", sb)

	_label = Label.new()
	_label.name = "BubbleLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.light_mask = 0
	_label.material = unshaded
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_color_override(&"font_color", _text_color)
	add_child(_label)
	visible = false


func show_text(text: String, anchor_y: float, duration_sec: float = 4.2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return
	_ensure_built()
	_anchor_y = anchor_y

	var font: Font = _label.get_theme_font(&"font")
	var inner_w: float = MAX_INNER_W
	var multi_h: float = 15.0
	if font != null:
		var single_w: float = font.get_string_size(trimmed, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		inner_w = clampf(ceilf(single_w) + 6.0, MIN_INNER_W, MAX_INNER_W)
		multi_h = ceilf(font.get_multiline_string_size(trimmed, HORIZONTAL_ALIGNMENT_CENTER, inner_w, FONT_SIZE).y) + 2.0
	_label.size = Vector2(inner_w, multi_h)
	_label.text = trimmed
	var lines: int = maxi(1, _label.get_line_count())
	var line_h: int = _label.get_line_height()
	var line_sp: int = _label.get_theme_constant(&"line_spacing")
	var inner_h: float = maxf(multi_h, float(lines * line_h + maxi(0, lines - 1) * line_sp) + 2.0)

	_label.position = Vector2(PAD_X, PAD_Y)
	_label.size = Vector2(inner_w, inner_h)
	var panel_sz: Vector2 = Vector2(inner_w + PAD_X * 2.0, inner_h + PAD_Y * 2.0)
	size = panel_sz
	_world_w = panel_sz.x * BUBBLE_SCALE
	_world_h = panel_sz.y * BUBBLE_SCALE
	position = Vector2(-roundf(_world_w * 0.5), roundf(_anchor_y - _world_h))
	modulate = Color.WHITE
	visible = true
	_timer = duration_sec


func clamp_to_camera_x(owner_global_x: float, cam_min_x: float, cam_max_x: float) -> void:
	if not visible or _world_w <= 0.0 or cam_max_x <= cam_min_x:
		return
	var desired_world_left: float = owner_global_x - _world_w * 0.5
	var max_left: float = maxf(cam_min_x, cam_max_x - _world_w)
	var clamped_world_left: float = clampf(desired_world_left, cam_min_x, max_left)
	var local_x: float = roundf(clamped_world_left - owner_global_x)
	if absf(local_x - position.x) > 0.5:
		position.x = local_x


func tick(delta: float) -> bool:
	if _timer <= 0.0:
		if visible:
			visible = false
		return false
	_timer = maxf(0.0, _timer - delta)
	if _timer <= 0.0:
		visible = false
		return false
	var target_a: float = clampf(_timer / FADE_SEC, 0.0, 1.0) if _timer < FADE_SEC else 1.0
	if absf(target_a - modulate.a) > 0.015:
		modulate.a = target_a
	return true


func hide_now() -> void:
	_timer = 0.0
	if visible:
		visible = false


func is_active() -> bool:
	return visible and _timer > 0.0


func get_world_size() -> Vector2:
	return Vector2(_world_w, _world_h)
