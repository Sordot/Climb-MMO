class_name WorldNameplate
extends Node2D
## Compact, zero-overhead world-space nameplate with inline [E] badge (Slice 0.14d).
## Pre-pooled fixed child controls (Panel + 2 Labels), strictly light_mask = 0 + LIGHT_MODE_UNSHADED,
## dirty-checked visibility/alpha/text updates (zero Tween nodes, zero queue_free(), zero idle redraws).

const DEFAULT_SCALE: float = 0.60
const FONT_SIZE: int = 12
const KEY_FONT_SIZE: int = 11
const KEY_GAP_PX: float = 4.0
const KEY_PAD_X: float = 4.0
const KEY_PAD_Y: float = 1.0
const ALPHA_EPSILON: float = 0.02

const Z_NORMAL: int = 10
const Z_FOCUSED: int = 14

static var _cached_key_style: StyleBoxFlat = null
static var _cached_peer_key_style: StyleBoxFlat = null

var _key_panel: Panel = null
var _key_label: Label = null
var _title_label: Label = null

var _title_text: String = ""
var _key_text: String = "E"
var _base_color: Color = Color(0.94, 0.96, 0.99, 1.0)
var _focused_color: Color = Color(1.0, 0.98, 0.90, 1.0)
var _is_focused: bool = false
var _show_key_when_focused: bool = true
var _is_peer_style: bool = false
var _last_alpha: float = -1.0
var _last_visible: bool = false
var _layout_dirty: bool = true
var _initialized: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_built()


func configure(
	title: String,
	anchor_y: float,
	base_color: Color = Color(0.94, 0.96, 0.99, 1.0),
	focused_color: Color = Color(1.0, 0.98, 0.90, 1.0),
	key_text: String = "E",
	is_peer_style: bool = false
) -> void:
	position = Vector2(0.0, anchor_y)
	_base_color = base_color
	_focused_color = focused_color
	_key_text = key_text
	_is_peer_style = is_peer_style
	_title_text = title
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_built()
	if _key_label != null:
		_key_label.text = _key_text
	if _title_label != null:
		_title_label.text = _title_text
	_apply_style_colors()
	_layout_dirty = true
	_refresh_layout()


func _ensure_built() -> void:
	if _initialized or DisplayServer.get_name() == "headless":
		return
	_initialized = true
	scale = Vector2(DEFAULT_SCALE, DEFAULT_SCALE)
	z_index = Z_NORMAL
	light_mask = 0
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	material = unshaded

	_key_panel = Panel.new()
	_key_panel.name = "KeyBadge"
	_key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_panel.light_mask = 0
	_key_panel.material = unshaded
	_key_panel.visible = false
	add_child(_key_panel)

	_key_label = Label.new()
	_key_label.name = "KeyLabel"
	_key_label.text = _key_text
	_key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_label.light_mask = 0
	_key_label.material = unshaded
	_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiThemeFactory.apply_bold_font(_key_label, KEY_FONT_SIZE)
	UiThemeFactory.apply_hud_outline(_key_label, 2)
	_key_panel.add_child(_key_label)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.text = _title_text
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.light_mask = 0
	_title_label.material = unshaded
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	UiThemeFactory.apply_hud_outline(_title_label, 2)
	add_child(_title_label)

	_apply_style_colors()
	visible = false
	_last_visible = false
	_last_alpha = 0.0
	modulate = Color(1.0, 1.0, 1.0, 0.0)


func _apply_style_colors() -> void:
	if _key_panel == null or _key_label == null or _title_label == null:
		return
	if _is_peer_style:
		if _cached_peer_key_style == null:
			_cached_peer_key_style = UiThemeFactory.make_box(
				Color(0.06, 0.08, 0.13, 0.94),
				Color(0.96, 0.82, 0.36, 0.96),
				1, 3, 0, 0
			)
		_key_panel.add_theme_stylebox_override(&"panel", _cached_peer_key_style)
		_key_label.add_theme_color_override(&"font_color", Color(1.0, 0.94, 0.62, 1.0))
	else:
		if _cached_key_style == null:
			_cached_key_style = UiThemeFactory.make_box(
				Color(0.05, 0.10, 0.12, 0.94),
				Color(0.42, 0.92, 0.74, 0.96),
				1, 3, 0, 0
			)
		_key_panel.add_theme_stylebox_override(&"panel", _cached_key_style)
		_key_label.add_theme_color_override(&"font_color", Color(0.56, 1.0, 0.84, 1.0))
	_title_label.add_theme_color_override(&"font_color", _focused_color if _is_focused else _base_color)


func set_title(title: String, base_color: Color = Color(-1.0, -1.0, -1.0, -1.0)) -> void:
	var changed: bool = false
	if title != _title_text:
		_title_text = title
		if _title_label != null:
			_title_label.text = _title_text
		changed = true
	if base_color.r >= 0.0 and not _base_color.is_equal_approx(base_color):
		_base_color = base_color
		if _title_label != null and not _is_focused:
			_title_label.add_theme_color_override(&"font_color", _base_color)
	if changed:
		_layout_dirty = true
		_refresh_layout()


func set_show_key_when_focused(allow_key: bool) -> void:
	if _show_key_when_focused == allow_key:
		return
	_show_key_when_focused = allow_key
	if _is_focused:
		_layout_dirty = true
		_refresh_layout()


## Dirty-checked proximity & focus update called from ClientWorldController.
## Completely invisible when far (alpha <= 0.02); stationary players trigger zero property writes.
func set_proximity_state(target_alpha: float, focused: bool, show_key: bool = true) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_built()

	var effective_alpha: float = 1.0 if focused else clampf(target_alpha, 0.0, 1.0)
	var target_visible: bool = effective_alpha > ALPHA_EPSILON

	var focus_changed: bool = (focused != _is_focused)
	var key_changed: bool = (show_key != _show_key_when_focused)
	if focus_changed or key_changed:
		_is_focused = focused
		_show_key_when_focused = show_key
		var target_z: int = Z_FOCUSED if _is_focused else Z_NORMAL
		if z_index != target_z:
			z_index = target_z
		if _title_label != null:
			_title_label.add_theme_color_override(&"font_color", _focused_color if _is_focused else _base_color)
		_layout_dirty = true

	if target_visible != _last_visible:
		_last_visible = target_visible
		visible = target_visible

	if target_visible:
		if _layout_dirty:
			_refresh_layout()
		if absf(effective_alpha - _last_alpha) > ALPHA_EPSILON or (effective_alpha >= 0.99 and _last_alpha < 0.99):
			_last_alpha = effective_alpha
			modulate.a = effective_alpha
	else:
		_last_alpha = 0.0


func _refresh_layout() -> void:
	if _title_label == null or _key_panel == null or _key_label == null:
		return
	_layout_dirty = false

	var show_badge: bool = _is_focused and _show_key_when_focused
	if _key_panel.visible != show_badge:
		_key_panel.visible = show_badge

	var title_font: Font = _title_label.get_theme_font(&"font")
	var title_sz: Vector2 = Vector2(float(_title_text.length()) * 6.5, 16.0)
	if title_font != null:
		title_sz = title_font.get_string_size(_title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var title_w: float = ceilf(title_sz.x) + 2.0
	var title_h: float = maxf(15.0, ceilf(title_sz.y) + 2.0)

	if show_badge:
		var key_font: Font = _key_label.get_theme_font(&"font")
		var key_sz: Vector2 = Vector2(10.0, 14.0)
		if key_font != null:
			key_sz = key_font.get_string_size(_key_text, HORIZONTAL_ALIGNMENT_CENTER, -1, KEY_FONT_SIZE)
		var badge_w: float = maxf(16.0, ceilf(key_sz.x) + KEY_PAD_X * 2.0)
		var badge_h: float = maxf(15.0, ceilf(key_sz.y) + KEY_PAD_Y * 2.0)
		var row_h: float = maxf(title_h, badge_h)
		var total_w: float = badge_w + KEY_GAP_PX + title_w
		var start_x: float = -roundf(total_w * 0.5)

		_key_panel.size = Vector2(badge_w, badge_h)
		_key_panel.position = Vector2(start_x, -roundf(row_h * 0.5 + badge_h * 0.5))
		_key_label.position = Vector2.ZERO
		_key_label.size = Vector2(badge_w, badge_h)

		_title_label.size = Vector2(title_w, title_h)
		_title_label.position = Vector2(start_x + badge_w + KEY_GAP_PX, -roundf(row_h * 0.5 + title_h * 0.5))
	else:
		_title_label.size = Vector2(title_w, title_h)
		_title_label.position = Vector2(-roundf(title_w * 0.5), -roundf(title_h))
