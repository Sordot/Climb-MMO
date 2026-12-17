class_name ItemSlotWidget
extends Panel
## Reusable pooled 48x48 WoW-style icon slot (Slice 0.8b).
## Renders exact 1x 32x32 pixel-art icons (TEXTURE_FILTER_NEAREST) over dark recessed inset slots,
## with rarity borders, stack counts, durability warnings, empty-slot watermarks, dirty-checked
## in-place updates, zero-flicker tooltips, and live tooltip sync under stationary cursors.

signal right_clicked(slot: ItemSlotWidget)
signal left_clicked(slot: ItemSlotWidget)

const SLOT_SIZE: Vector2 = Vector2(48.0, 48.0)
const SLOT_WATERMARK_PATHS: Dictionary = {
	"helm": "res://assets/icons/items/slots/slot_helm.png",
	"chest": "res://assets/icons/items/slots/slot_chest.png",
	"legs": "res://assets/icons/items/slots/slot_legs.png",
	"boots": "res://assets/icons/items/slots/slot_boots.png",
	"weapon": "res://assets/icons/items/slots/slot_weapon.png",
	"offhand": "res://assets/icons/items/slots/slot_offhand.png",
}

static var _styles_ready: bool = false
static var _sb_empty: StyleBoxFlat = null
static var _sb_empty_hover: StyleBoxFlat = null
static var _sb_rarity: Dictionary = {}
static var _sb_rarity_hover: Dictionary = {}
static var _sb_broken: StyleBoxFlat = null
static var _sb_broken_hover: StyleBoxFlat = null
static var _watermark_cache: Dictionary = {}

var slot_index: int = -1
var equip_slot_key: String = ""

var _cfg: ItemConfig = null
var _inst: ItemInstance = null
var _action_hint: String = ""
var _dimmed: bool = false
var _is_hovered: bool = false
var _last_sig: String = ""
var _last_applied_sb: StyleBoxFlat = null

var _watermark_rect: TextureRect = null
var _icon_rect: TextureRect = null
var _broken_tint: ColorRect = null
var _dur_pip: ColorRect = null
var _bop_pip: ColorRect = null
var _stack_label: Label = null


static func _ensure_styles() -> void:
	if _styles_ready or DisplayServer.get_name() == "headless":
		return
	_styles_ready = true
	_sb_empty = UiThemeFactory.make_box(Color(0.045, 0.055, 0.082, 0.94), Color(0.20, 0.25, 0.35, 0.88), 1, 4, 0, 0)
	_sb_empty_hover = UiThemeFactory.make_box(Color(0.075, 0.092, 0.135, 0.96), Color(0.42, 0.52, 0.70, 0.95), 1, 4, 0, 0)
	_sb_broken = UiThemeFactory.make_box(Color(0.18, 0.05, 0.06, 0.96), UiThemeFactory.COL_DANGER, 2, 4, 0, 0)
	_sb_broken_hover = UiThemeFactory.make_box(Color(0.24, 0.07, 0.08, 0.98), Color(1.0, 0.58, 0.58, 1.0), 2, 4, 0, 0)

	for r_val: int in [
		ItemConfig.Rarity.COMMON,
		ItemConfig.Rarity.UNCOMMON,
		ItemConfig.Rarity.RARE,
		ItemConfig.Rarity.EPIC,
	]:
		var rc: Color = ItemConfig.get_rarity_color(r_val as ItemConfig.Rarity)
		var border_w: int = 1 if r_val == ItemConfig.Rarity.COMMON else 2
		var bg: Color = Color(0.065, 0.078, 0.115, 0.96).lerp(Color(rc.r, rc.g, rc.b, 0.96), 0.08 if r_val > 0 else 0.02)
		var border: Color = Color(rc.r, rc.g, rc.b, 0.72 if r_val == 0 else 0.94)
		_sb_rarity[r_val] = UiThemeFactory.make_box(bg, border, border_w, 4, 0, 0)
		var hover_bg: Color = Color(0.11, 0.14, 0.21, 0.98).lerp(Color(rc.r, rc.g, rc.b, 0.98), 0.14)
		var hover_border: Color = rc.lightened(0.25)
		hover_border.a = 1.0
		_sb_rarity_hover[r_val] = UiThemeFactory.make_box(hover_bg, hover_border, 2, 4, 0, 0)


static func _get_watermark_texture(slot_key: String) -> Texture2D:
	if DisplayServer.get_name() == "headless" or slot_key.is_empty():
		return null
	if _watermark_cache.has(slot_key):
		return _watermark_cache[slot_key] as Texture2D
	var path: String = str(SLOT_WATERMARK_PATHS.get(slot_key, ""))
	if path.is_empty():
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			tex = loaded as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(path)
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_watermark_cache[slot_key] = tex
	return tex


func _init(p_equip_slot_key: String = "", p_slot_index: int = -1) -> void:
	equip_slot_key = p_equip_slot_key
	slot_index = p_slot_index
	custom_minimum_size = SLOT_SIZE
	size = SLOT_SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_styles()
	_build_children()
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	if _cfg != null or _inst != null:
		_last_sig = ""
		set_slot_data(_cfg, _inst, _action_hint, _dimmed)
	else:
		_apply_style()


func _build_children() -> void:
	# Exact 1x 32x32 centered watermark for empty equipment slots (all inner overlays MOUSE_FILTER_IGNORE).
	_watermark_rect = TextureRect.new()
	_watermark_rect.name = "WatermarkRect"
	_watermark_rect.position = Vector2(8.0, 8.0)
	_watermark_rect.size = Vector2(32.0, 32.0)
	_watermark_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_watermark_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_watermark_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_watermark_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_watermark_rect.texture = _get_watermark_texture(equip_slot_key)
	_watermark_rect.visible = (_watermark_rect.texture != null)
	add_child(_watermark_rect)

	# Exact 1x 32x32 centered item icon (no fractional scaling).
	_icon_rect = TextureRect.new()
	_icon_rect.name = "IconRect"
	_icon_rect.position = Vector2(8.0, 8.0)
	_icon_rect.size = Vector2(32.0, 32.0)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.visible = false
	add_child(_icon_rect)

	# Subtle red cracked-overlay tint when durability == 0.
	_broken_tint = ColorRect.new()
	_broken_tint.name = "BrokenTint"
	_broken_tint.position = Vector2(2.0, 2.0)
	_broken_tint.size = Vector2(44.0, 44.0)
	_broken_tint.color = Color(0.88, 0.14, 0.16, 0.28)
	_broken_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_broken_tint.visible = false
	add_child(_broken_tint)

	# Top-left durability warning indicator (amber <= 30%, red 0%).
	_dur_pip = ColorRect.new()
	_dur_pip.name = "DurabilityPip"
	_dur_pip.position = Vector2(4.0, 4.0)
	_dur_pip.size = Vector2(7.0, 7.0)
	_dur_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dur_pip.visible = false
	add_child(_dur_pip)

	# Top-right subtle violet BoP corner pip.
	_bop_pip = ColorRect.new()
	_bop_pip.name = "BopPip"
	_bop_pip.position = Vector2(38.0, 4.0)
	_bop_pip.size = Vector2(6.0, 6.0)
	_bop_pip.color = UiThemeFactory.COL_BOP
	_bop_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bop_pip.visible = false
	add_child(_bop_pip)

	# Bottom-right bold outlined stack count (xN when quantity > 1).
	_stack_label = Label.new()
	_stack_label.name = "StackLabel"
	_stack_label.position = Vector2(2.0, 30.0)
	_stack_label.size = Vector2(43.0, 16.0)
	_stack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stack_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_stack_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeFactory.apply_bold_font(_stack_label, 10)
	UiThemeFactory.apply_hud_outline(_stack_label, 2)
	_stack_label.add_theme_color_override(&"font_color", Color.WHITE)
	_stack_label.visible = false
	add_child(_stack_label)


func get_item_config() -> ItemConfig:
	return _cfg


func get_item_instance() -> ItemInstance:
	return _inst


func has_item() -> bool:
	return _cfg != null and _inst != null


func clear_slot() -> void:
	set_slot_data(null, null, "", false)


func set_slot_data(cfg: ItemConfig, inst: ItemInstance, action_hint: String = "", dimmed: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sig: String
	if cfg != null and inst != null:
		sig = "%s|%d|%d|%d|%s|%d" % [cfg.item_id, inst.instance_uid, inst.quantity, inst.durability, action_hint, 1 if dimmed else 0]
	else:
		sig = "EMPTY|%s|%d" % [equip_slot_key, 1 if dimmed else 0]
	if sig == _last_sig:
		return
	_last_sig = sig

	_cfg = cfg
	_inst = inst
	_action_hint = action_hint
	_dimmed = dimmed

	if _icon_rect == null:
		return

	if _cfg != null and _inst != null:
		_icon_rect.texture = _cfg.icon
		_icon_rect.visible = _cfg.icon != null
		_icon_rect.modulate = Color(0.55, 0.58, 0.65, 0.65) if _dimmed else Color.WHITE
		if _watermark_rect != null:
			_watermark_rect.visible = false

		var is_bop: bool = _cfg.is_bop or _cfg.bind_type == ItemConfig.BindType.BOP
		_bop_pip.visible = is_bop

		var is_broken: bool = _cfg.max_durability > 0 and _inst.durability <= 0
		var is_low_dur: bool = _cfg.max_durability > 0 and not is_broken and (float(_inst.durability) / float(_cfg.max_durability)) <= 0.30
		_broken_tint.visible = is_broken
		if is_broken:
			_dur_pip.visible = true
			_dur_pip.color = UiThemeFactory.COL_DANGER
		elif is_low_dur:
			_dur_pip.visible = true
			_dur_pip.color = UiThemeFactory.COL_AMBER
		else:
			_dur_pip.visible = false

		if _inst.quantity > 1:
			_stack_label.text = "%d" % _inst.quantity
			_stack_label.visible = true
		else:
			_stack_label.visible = false
	else:
		_icon_rect.texture = null
		_icon_rect.visible = false
		_broken_tint.visible = false
		_dur_pip.visible = false
		_bop_pip.visible = false
		_stack_label.visible = false
		if _watermark_rect != null:
			_watermark_rect.visible = (_watermark_rect.texture != null)

	_apply_style()

	# Guardrail: Live tooltip sync under stationary cursor so stale tooltips never linger,
	# while never popping tooltips when our parent CanvasLayer / panel is currently hidden.
	if _is_hovered:
		if not _is_actually_visible():
			_is_hovered = false
			_apply_style()
		elif _cfg != null and _inst != null:
			TooltipOverlay.show_item(_cfg, _inst, _action_hint)
		else:
			TooltipOverlay.hide_now()


func _is_actually_visible() -> bool:
	if not is_visible_in_tree():
		return false
	var p: Node = get_parent()
	while p != null:
		if p is CanvasLayer:
			return (p as CanvasLayer).visible
		p = p.get_parent()
	return true


func _apply_style() -> void:
	_ensure_styles()
	var target: StyleBoxFlat = _sb_empty_hover if _is_hovered else _sb_empty
	if _cfg != null and _inst != null:
		var is_broken: bool = _cfg.max_durability > 0 and _inst.durability <= 0
		if is_broken:
			target = _sb_broken_hover if _is_hovered else _sb_broken
		else:
			var r_key: int = int(_cfg.rarity)
			if _is_hovered:
				target = _sb_rarity_hover.get(r_key, _sb_empty_hover) as StyleBoxFlat
			else:
				target = _sb_rarity.get(r_key, _sb_empty) as StyleBoxFlat
	if target != null and target != _last_applied_sb:
		_last_applied_sb = target
		add_theme_stylebox_override(&"panel", target)


func _on_mouse_entered() -> void:
	_is_hovered = true
	_apply_style()
	if _cfg != null and _inst != null:
		TooltipOverlay.show_item(_cfg, _inst, _action_hint)


func _on_mouse_exited() -> void:
	_is_hovered = false
	_apply_style()
	TooltipOverlay.hide_now()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		# Guardrail: Always consume clicks on slots so inputs never leak into world combat.
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			if has_item():
				right_clicked.emit(self)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if has_item():
				left_clicked.emit(self)
