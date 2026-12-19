class_name MonsterNameplate
extends Node2D
## Sleek, understated integrated monster nameplate (Slice 0.14e).
## Combines a flush obsidian-framed level numeral pill (14x13), slim HP bar (42x7),
## and compact warm-cream mob name (~56% world scale) into one cohesive unshaded widget.
## Zero Tween nodes, zero queue_free() churn, dirty-checked visibility/alpha/HP/level updates.

const NAME_SCALE: float = 0.56
const NAME_FONT_SIZE: int = 12
const LEVEL_SCALE: float = 0.38
const LEVEL_FONT_SIZE: int = 12

const PILL_W: float = 11.0
const PILL_H: float = 7.0
const HP_W: float = 42.0
const HP_H: float = 7.0
const HP_INNER_W: float = 40.0
const HP_INNER_H: float = 5.0
const ALPHA_EPSILON: float = 0.02

const COL_NAME: Color = Color(0.92, 0.89, 0.82, 0.95)
const COL_HP_FILL: Color = Color(0.86, 0.24, 0.28, 1.0)
const COL_HP_BG: Color = Color(0.055, 0.068, 0.098, 0.94)
const COL_HP_BORDER: Color = Color(0.20, 0.24, 0.34, 0.92)

# Relative-level color buckets: diff = mob_level - local_player_level
const COL_LVL_TRIVIAL: Color = Color(0.58, 0.62, 0.70, 0.92)      # diff <= -3
const COL_LVL_EASY: Color = Color(0.54, 0.82, 0.62, 1.0)          # diff == -2 or -1
const COL_LVL_EVEN: Color = Color(0.96, 0.90, 0.68, 1.0)          # diff == 0 or +1
const COL_LVL_CHALLENGING: Color = Color(0.98, 0.64, 0.26, 1.0)   # diff == +2 or +3
const COL_LVL_DANGER: Color = Color(1.0, 0.36, 0.36, 1.0)         # diff >= +4

const TRIM_LVL_TRIVIAL: Color = Color(0.32, 0.36, 0.44, 0.86)
const TRIM_LVL_EASY: Color = Color(0.34, 0.54, 0.42, 0.88)
const TRIM_LVL_EVEN: Color = Color(0.52, 0.48, 0.38, 0.90)
const TRIM_LVL_CHALLENGING: Color = Color(0.68, 0.42, 0.20, 0.92)
const TRIM_LVL_DANGER: Color = Color(0.76, 0.24, 0.28, 0.95)

static var _cached_hp_frame_style: StyleBoxFlat = null
static var _cached_pill_styles: Dictionary = {}

var _level_panel: Panel = null
var _level_label: Label = null
var _hp_frame: Panel = null
var _hp_fill: ColorRect = null
var _name_label: Label = null

var _mob_name: String = ""
var _mob_level: int = 1
var _last_viewer_level: int = -999
var _last_hp_ratio: float = -1.0
var _last_alpha: float = -1.0
var _last_visible: bool = false
var _initialized: bool = false


static func get_level_tier(mob_level: int, viewer_level: int) -> int:
	var diff: int = mob_level - viewer_level
	if diff <= -3:
		return 0
	if diff <= -1:
		return 1
	if diff <= 1:
		return 2
	if diff <= 3:
		return 3
	return 4


static func get_level_numeral_color(mob_level: int, viewer_level: int) -> Color:
	match get_level_tier(mob_level, viewer_level):
		0:
			return COL_LVL_TRIVIAL
		1:
			return COL_LVL_EASY
		2:
			return COL_LVL_EVEN
		3:
			return COL_LVL_CHALLENGING
		_:
			return COL_LVL_DANGER


static func _get_pill_style_for_tier(tier: int) -> StyleBoxFlat:
	if _cached_pill_styles.has(tier):
		return _cached_pill_styles[tier] as StyleBoxFlat
	var trim: Color = TRIM_LVL_EVEN
	match tier:
		0:
			trim = TRIM_LVL_TRIVIAL
		1:
			trim = TRIM_LVL_EASY
		2:
			trim = TRIM_LVL_EVEN
		3:
			trim = TRIM_LVL_CHALLENGING
		_:
			trim = TRIM_LVL_DANGER
	var sb: StyleBoxFlat = UiThemeFactory.make_box(COL_HP_BG, trim, 1, 1, 0, 0)
	_cached_pill_styles[tier] = sb
	return sb


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_built()


func configure(mob_name: String, mob_level: int, anchor_y: float, viewer_level: int = 1) -> void:
	_mob_name = mob_name
	_mob_level = maxi(1, mob_level)
	position = Vector2(0.0, anchor_y)
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_built()
	_refresh_name_layout()
	if _level_label != null:
		_level_label.text = str(_mob_level)
	_last_viewer_level = -999
	set_viewer_level(viewer_level)
	set_hp_ratio(1.0)


func set_anchor_y(anchor_y: float) -> void:
	if not is_equal_approx(position.y, anchor_y):
		position.y = anchor_y


func _ensure_built() -> void:
	if _initialized or DisplayServer.get_name() == "headless":
		return
	_initialized = true
	z_index = 4
	light_mask = 0
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	material = unshaded

	if _cached_hp_frame_style == null:
		_cached_hp_frame_style = UiThemeFactory.make_box(COL_HP_BG, COL_HP_BORDER, 1, 1, 0, 0)

	# Combined width: PILL_W (11) + HP_W (42) - 1 (shared flush seam) = 52 px -> left edge at -26.0
	var left_x: float = -26.0

	# 1. Slim HP bar anchored flush against right edge of Level Pill (identical 7px top/bottom bounds)
	_hp_frame = Panel.new()
	_hp_frame.name = "HpFrame"
	_hp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_frame.light_mask = 0
	_hp_frame.material = unshaded
	_hp_frame.add_theme_stylebox_override(&"panel", _cached_hp_frame_style)
	_hp_frame.position = Vector2(left_x + PILL_W - 1.0, -HP_H)
	_hp_frame.size = Vector2(HP_W, HP_H)
	add_child(_hp_frame)

	_hp_fill = ColorRect.new()
	_hp_fill.name = "HpFill"
	_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_fill.light_mask = 0
	_hp_fill.material = unshaded
	_hp_fill.color = COL_HP_FILL
	_hp_fill.position = Vector2(1.0, 1.0)
	_hp_fill.size = Vector2(HP_INNER_W, HP_INNER_H)
	_hp_frame.add_child(_hp_fill)

	# 2. Flush obsidian-framed Level Box on the left (exact same top/bottom Y as HP bar)
	_level_panel = Panel.new()
	_level_panel.name = "LevelPill"
	_level_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_panel.light_mask = 0
	_level_panel.material = unshaded
	_level_panel.position = Vector2(left_x, -PILL_H)
	_level_panel.size = Vector2(PILL_W, PILL_H)
	add_child(_level_panel)

	_level_label = Label.new()
	_level_label.name = "LevelNumeral"
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.light_mask = 0
	_level_label.material = unshaded
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label.scale = Vector2(LEVEL_SCALE, LEVEL_SCALE)
	# Unscaled rect matches PILL_W / LEVEL_SCALE x PILL_H / LEVEL_SCALE; slight upward offset compensates
	# for font descender padding since digits have no descenders.
	_level_label.position = Vector2(0.0, -0.85)
	_level_label.size = Vector2(PILL_W / LEVEL_SCALE, PILL_H / LEVEL_SCALE)
	UiThemeFactory.apply_bold_font(_level_label, LEVEL_FONT_SIZE)
	UiThemeFactory.apply_hud_outline(_level_label, 1)
	_level_panel.add_child(_level_label)

	# 3. Subtle compact mob name tucked 1-2 px above the level pill / HP bar
	_name_label = Label.new()
	_name_label.name = "MobNameLabel"
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.light_mask = 0
	_name_label.material = unshaded
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.scale = Vector2(NAME_SCALE, NAME_SCALE)
	_name_label.add_theme_font_size_override(&"font_size", NAME_FONT_SIZE)
	_name_label.add_theme_color_override(&"font_color", COL_NAME)
	UiThemeFactory.apply_hud_outline(_name_label, 2)
	add_child(_name_label)

	visible = false
	_last_visible = false
	_last_alpha = 0.0
	modulate = Color(1.0, 1.0, 1.0, 0.0)


func _refresh_name_layout() -> void:
	if _name_label == null:
		return
	_name_label.text = _mob_name
	var font: Font = _name_label.get_theme_font(&"font")
	var sz: Vector2 = Vector2(float(_mob_name.length()) * 6.5, 16.0)
	if font != null:
		sz = font.get_string_size(_mob_name, HORIZONTAL_ALIGNMENT_CENTER, -1, NAME_FONT_SIZE)
	var unscaled_w: float = ceilf(sz.x) + 4.0
	var unscaled_h: float = maxf(15.0, ceilf(sz.y) + 2.0)
	_name_label.size = Vector2(unscaled_w, unscaled_h)
	var world_w: float = unscaled_w * NAME_SCALE
	var world_h: float = unscaled_h * NAME_SCALE
	# Tucked cleanly 1.5 px above top of level pill (-PILL_H)
	_name_label.position = Vector2(-roundf(world_w * 0.5), -PILL_H - 1.5 - world_h)


## Dirty-checked relative level color update (only recalculates on spawn or player level-up).
func set_viewer_level(viewer_level: int) -> void:
	var clamped_lvl: int = maxi(1, viewer_level)
	if clamped_lvl == _last_viewer_level:
		return
	_last_viewer_level = clamped_lvl
	if DisplayServer.get_name() == "headless" or not _initialized:
		return
	var tier: int = get_level_tier(_mob_level, clamped_lvl)
	if _level_label != null:
		_level_label.add_theme_color_override(&"font_color", get_level_numeral_color(_mob_level, clamped_lvl))
	if _level_panel != null:
		_level_panel.add_theme_stylebox_override(&"panel", _get_pill_style_for_tier(tier))


## Dirty-checked HP fill bar update.
func set_hp_ratio(ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if absf(clamped - _last_hp_ratio) < 0.002:
		return
	_last_hp_ratio = clamped
	if _hp_fill != null:
		_hp_fill.size.x = HP_INNER_W * clamped


## Dirty-checked proximity visibility & alpha update (zero property writes when stationary).
func set_visibility_alpha(target_alpha: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_built()
	var clamped: float = clampf(target_alpha, 0.0, 1.0)
	var target_visible: bool = clamped > ALPHA_EPSILON
	if target_visible != _last_visible:
		_last_visible = target_visible
		visible = target_visible
	if target_visible:
		if absf(clamped - _last_alpha) > ALPHA_EPSILON or (clamped >= 0.99 and _last_alpha < 0.99):
			_last_alpha = clamped
			modulate.a = clamped
	else:
		_last_alpha = 0.0


func hide_now() -> void:
	_last_visible = false
	_last_alpha = 0.0
	if visible:
		visible = false
	modulate.a = 0.0
