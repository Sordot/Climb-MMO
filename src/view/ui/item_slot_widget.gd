class_name ItemSlotWidget
extends Panel
## Reusable pooled 48x48 WoW-style icon slot (Slice 0.8b / 0.8e).
## Renders exact 1x 32x32 pixel-art icons (TEXTURE_FILTER_NEAREST) over dark recessed inset slots,
## with rarity borders, stack or have/need counts, durability warnings, trade-staged highlights,
## empty-slot watermarks, dirty-checked in-place updates, zero-flicker tooltips, and live
## stationary-cursor tooltip sync (with CanvasLayer visibility safety).

signal right_clicked(slot: ItemSlotWidget)
signal shift_right_clicked(slot: ItemSlotWidget)
signal left_clicked(slot: ItemSlotWidget)
signal item_dropped_on_slot(target_slot: ItemSlotWidget, instance_uid: int)
signal item_dropped(target_slot: ItemSlotWidget, drag_data: Dictionary)
signal drag_failed_outside(source_slot: ItemSlotWidget, drag_data: Dictionary, mouse_pos: Vector2)

const SLOT_SIZE: Vector2 = Vector2(48.0, 48.0)
const SLOT_WATERMARK_PATHS: Dictionary = {
	"helm": "res://assets/icons/items/slots/slot_helm.png",
	"chest": "res://assets/icons/items/slots/slot_chest.png",
	"legs": "res://assets/icons/items/slots/slot_legs.png",
	"boots": "res://assets/icons/items/slots/slot_boots.png",
	"weapon": "res://assets/icons/items/slots/slot_weapon.png",
	"offhand": "res://assets/icons/items/slots/slot_offhand.png",
	"bag_pack": "res://assets/icons/items/slot_pack.png",
}

static var _styles_ready: bool = false
static var _sb_empty: StyleBoxFlat = null
static var _sb_empty_hover: StyleBoxFlat = null
static var _sb_rarity: Dictionary = {}
static var _sb_rarity_hover: Dictionary = {}
static var _sb_broken: StyleBoxFlat = null
static var _sb_broken_hover: StyleBoxFlat = null
static var _sb_staged: StyleBoxFlat = null
static var _sb_staged_hover: StyleBoxFlat = null
static var _sb_restricted: StyleBoxFlat = null
static var _sb_restricted_hover: StyleBoxFlat = null
static var _sb_locked: StyleBoxFlat = null
static var _sb_drop_valid: StyleBoxFlat = null
static var _sb_drop_valid_hover: StyleBoxFlat = null
static var _sb_drop_invalid: StyleBoxFlat = null
static var _watermark_cache: Dictionary = {}

var slot_index: int = -1
var equip_slot_key: String = ""
var container_id: String = ""
var drag_enabled: bool = false
var drop_enabled: bool = false
var can_accept_drop_cb: Callable = Callable()

var _cfg: ItemConfig = null
var _inst: ItemInstance = null
var _action_hint: String = ""
var _dimmed: bool = false
var _count_override: String = ""
var _count_color: Color = Color.WHITE
var _staged_highlight: bool = false
var _viewer_class_id: String = ""
var _restricted: bool = false
var _locked_text: String = ""
var _is_hovered: bool = false
var _is_drag_source: bool = false
var _active_drag_data: Dictionary = {}
## 0 = idle, 1 = valid drop target, -1 = invalid drop target
var _drag_target_state: int = 0
var _last_sig: String = ""
var _last_applied_sb: StyleBoxFlat = null

var _watermark_rect: TextureRect = null
var _icon_rect: TextureRect = null
var _broken_tint: ColorRect = null
var _dur_pip: ColorRect = null
var _bop_pip: ColorRect = null
var _restricted_tag: Label = null
var _locked_label: Label = null
var _staged_tag: Label = null
var _stack_label: Label = null


static func _ensure_styles() -> void:
	if _styles_ready or DisplayServer.get_name() == "headless":
		return
	_styles_ready = true
	_sb_empty = UiThemeFactory.make_box(Color(0.045, 0.055, 0.082, 0.94), Color(0.20, 0.25, 0.35, 0.88), 1, 4, 0, 0)
	_sb_empty_hover = UiThemeFactory.make_box(Color(0.075, 0.092, 0.135, 0.96), Color(0.42, 0.52, 0.70, 0.95), 1, 4, 0, 0)
	_sb_broken = UiThemeFactory.make_box(Color(0.18, 0.05, 0.06, 0.96), UiThemeFactory.COL_DANGER, 2, 4, 0, 0)
	_sb_broken_hover = UiThemeFactory.make_box(Color(0.24, 0.07, 0.08, 0.98), Color(1.0, 0.58, 0.58, 1.0), 2, 4, 0, 0)
	_sb_staged = UiThemeFactory.make_box(Color(0.14, 0.12, 0.05, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 0, 0)
	_sb_staged_hover = UiThemeFactory.make_box(Color(0.20, 0.17, 0.08, 0.98), Color(1.0, 0.94, 0.56, 1.0), 2, 4, 0, 0)
	_sb_restricted = UiThemeFactory.make_box(Color(0.14, 0.045, 0.055, 0.94), Color(0.84, 0.24, 0.28, 0.88), 1, 4, 0, 0)
	_sb_restricted_hover = UiThemeFactory.make_box(Color(0.20, 0.065, 0.08, 0.98), Color(1.0, 0.42, 0.44, 0.98), 2, 4, 0, 0)
	_sb_locked = UiThemeFactory.make_box(Color(0.032, 0.036, 0.054, 0.90), Color(0.26, 0.28, 0.36, 0.72), 1, 4, 0, 0)
	_sb_drop_valid = UiThemeFactory.make_box(Color(0.085, 0.145, 0.105, 0.95), Color(0.42, 0.88, 0.56, 0.82), 1, 4, 0, 0)
	_sb_drop_valid_hover = UiThemeFactory.make_box(Color(0.145, 0.175, 0.085, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 0, 0)
	_sb_drop_invalid = UiThemeFactory.make_box(Color(0.22, 0.055, 0.065, 0.96), UiThemeFactory.COL_DANGER, 2, 4, 0, 0)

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


func _init(p_equip_slot_key: String = "", p_slot_index: int = -1, p_container_id: String = "") -> void:
	equip_slot_key = p_equip_slot_key
	slot_index = p_slot_index
	if not p_container_id.is_empty():
		container_id = p_container_id
	elif not equip_slot_key.is_empty():
		container_id = "equip"
	elif slot_index >= 0:
		container_id = "bag"
	else:
		container_id = "readonly"
	drag_enabled = (container_id != "readonly")
	drop_enabled = (container_id != "readonly")
	custom_minimum_size = SLOT_SIZE
	size = SLOT_SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	# Guardrail: Never steal GUI focus from ChatInput when Shift+Left-Clicking to link items.
	focus_mode = Control.FOCUS_NONE


func configure_container(p_container_id: String, p_drag_enabled: bool, p_drop_enabled: bool, p_can_accept_cb: Callable = Callable()) -> void:
	container_id = p_container_id
	drag_enabled = p_drag_enabled
	drop_enabled = p_drop_enabled
	can_accept_drop_cb = p_can_accept_cb


## Shared crisp 32x32 TEXTURE_FILTER_NEAREST drag preview with optional stack/split quantity badge.
static func make_drag_preview(cfg: ItemConfig, qty: int = 1, is_split: bool = false) -> Control:
	var holder: Control = Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cfg == null or cfg.icon == null:
		return holder
	var preview: TextureRect = TextureRect.new()
	preview.texture = cfg.icon
	preview.position = Vector2(-16.0, -16.0)
	preview.size = Vector2(32.0, 32.0)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(preview)
	if qty > 1 or is_split:
		var q_lbl: Label = Label.new()
		q_lbl.text = "%d" % maxi(1, qty)
		q_lbl.position = Vector2(-12.0, 2.0)
		q_lbl.size = Vector2(30.0, 14.0)
		q_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		q_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(q_lbl, 10)
		UiThemeFactory.apply_hud_outline(q_lbl, 2)
		q_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if is_split else Color.WHITE)
		holder.add_child(q_lbl)
	return holder


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_ensure_styles()
	_build_children()
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	if _cfg != null or _inst != null or not _locked_text.is_empty():
		_last_sig = ""
		set_slot_data(_cfg, _inst, _action_hint, _dimmed, _count_override, _count_color, _staged_highlight, _viewer_class_id, _restricted, _locked_text)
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

	# Top-left compact gold badge when bag item is staged inside an active Trade offer.
	_staged_tag = Label.new()
	_staged_tag.name = "StagedTag"
	_staged_tag.text = "IN"
	_staged_tag.position = Vector2(3.0, 1.0)
	_staged_tag.size = Vector2(22.0, 14.0)
	_staged_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeFactory.apply_bold_font(_staged_tag, 9)
	UiThemeFactory.apply_hud_outline(_staged_tag, 2)
	_staged_tag.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_staged_tag.visible = false
	add_child(_staged_tag)

	# Bottom-left subtle crimson X indicator when current class cannot equip item.
	_restricted_tag = Label.new()
	_restricted_tag.name = "RestrictedTag"
	_restricted_tag.text = "✕"
	_restricted_tag.position = Vector2(4.0, 31.0)
	_restricted_tag.size = Vector2(14.0, 14.0)
	_restricted_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeFactory.apply_bold_font(_restricted_tag, 10)
	UiThemeFactory.apply_hud_outline(_restricted_tag, 2)
	_restricted_tag.add_theme_color_override(&"font_color", Color(1.0, 0.36, 0.38, 0.96))
	_restricted_tag.visible = false
	add_child(_restricted_tag)

	# Centered dim badge when slot is locked (e.g., Offhand locked while wielding 2H weapon).
	_locked_label = Label.new()
	_locked_label.name = "LockedLabel"
	_locked_label.text = "2H"
	_locked_label.position = Vector2(0.0, 14.0)
	_locked_label.size = Vector2(48.0, 20.0)
	_locked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_locked_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_locked_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeFactory.apply_bold_font(_locked_label, 11)
	UiThemeFactory.apply_hud_outline(_locked_label, 2)
	_locked_label.add_theme_color_override(&"font_color", Color(0.76, 0.72, 0.62, 0.88))
	_locked_label.visible = false
	add_child(_locked_label)

	# Bottom-right bold outlined stack count (or custom have/need count in Crafting).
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


func clear_slot(locked_text: String = "") -> void:
	set_slot_data(null, null, "", not locked_text.is_empty(), "", Color.WHITE, false, "", false, locked_text)


func set_slot_data(
	cfg: ItemConfig,
	inst: ItemInstance,
	action_hint: String = "",
	dimmed: bool = false,
	count_override: String = "",
	count_color: Color = Color.WHITE,
	staged_highlight: bool = false,
	viewer_class_id: String = "",
	restricted: bool = false,
	locked_text: String = ""
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sig: String
	if cfg != null:
		var uid_v: int = inst.instance_uid if inst != null else -1
		var qty_v: int = inst.quantity if inst != null else 0
		var dur_v: int = inst.durability if inst != null else -1
		sig = "%s|%d|%d|%d|%s|%d|%s|%x|%d|%s|%d|%s" % [
			cfg.item_id, uid_v, qty_v, dur_v, action_hint,
			1 if dimmed else 0, count_override, count_color.to_rgba32(),
			1 if staged_highlight else 0, viewer_class_id, 1 if restricted else 0, locked_text
		]
	else:
		sig = "EMPTY|%s|%d|%s" % [equip_slot_key, 1 if dimmed else 0, locked_text]
	if sig == _last_sig:
		return
	_last_sig = sig

	_cfg = cfg
	_inst = inst
	_action_hint = action_hint
	_dimmed = dimmed
	_count_override = count_override
	_count_color = count_color
	_staged_highlight = staged_highlight
	_viewer_class_id = viewer_class_id
	_restricted = restricted
	_locked_text = locked_text

	if _icon_rect == null:
		return

	if _cfg != null:
		_icon_rect.texture = _cfg.icon
		_icon_rect.visible = _cfg.icon != null
		if _restricted:
			_icon_rect.modulate = Color(0.66, 0.44, 0.46, 0.78)
		elif _dimmed:
			_icon_rect.modulate = Color(0.50, 0.52, 0.60, 0.62)
		else:
			_icon_rect.modulate = Color.WHITE
		if _watermark_rect != null:
			_watermark_rect.visible = false

		var is_bop: bool = _cfg.is_bop or _cfg.bind_type == ItemConfig.BindType.BOP
		_bop_pip.visible = is_bop
		_staged_tag.visible = _staged_highlight
		if _restricted_tag != null:
			_restricted_tag.visible = _restricted
		if _locked_label != null:
			_locked_label.visible = false

		var is_broken: bool = _inst != null and _cfg.max_durability > 0 and _inst.durability <= 0
		var is_low_dur: bool = _inst != null and _cfg.max_durability > 0 and not is_broken and (float(_inst.durability) / float(_cfg.max_durability)) <= 0.30
		_broken_tint.visible = is_broken
		if is_broken and not _staged_highlight:
			_dur_pip.visible = true
			_dur_pip.color = UiThemeFactory.COL_DANGER
		elif is_low_dur and not _staged_highlight:
			_dur_pip.visible = true
			_dur_pip.color = UiThemeFactory.COL_AMBER
		else:
			_dur_pip.visible = false

		if not _count_override.is_empty():
			_stack_label.text = _count_override
			_stack_label.add_theme_color_override(&"font_color", _count_color)
			_stack_label.visible = true
		elif _inst != null and _inst.quantity > 1:
			_stack_label.text = "%d" % _inst.quantity
			_stack_label.add_theme_color_override(&"font_color", Color.WHITE)
			_stack_label.visible = true
		else:
			_stack_label.visible = false
	else:
		_icon_rect.texture = null
		_icon_rect.visible = false
		_broken_tint.visible = false
		_dur_pip.visible = false
		_bop_pip.visible = false
		_staged_tag.visible = false
		_stack_label.visible = false
		if _restricted_tag != null:
			_restricted_tag.visible = false
		if _locked_label != null:
			_locked_label.text = _locked_text
			_locked_label.visible = not _locked_text.is_empty()
		if _watermark_rect != null:
			_watermark_rect.visible = (_watermark_rect.texture != null)
			_watermark_rect.modulate = Color(0.45, 0.45, 0.50, 0.38) if not _locked_text.is_empty() else Color.WHITE

	_apply_style()

	# Guardrail: Live tooltip sync under stationary cursor so stale tooltips never linger,
	# while never popping tooltips when our parent CanvasLayer / panel is currently hidden.
	if _is_hovered:
		if not _is_actually_visible():
			_is_hovered = false
			_apply_style()
		elif _cfg != null:
			TooltipOverlay.show_item(_cfg, _inst, _action_hint, _viewer_class_id)
		elif not _locked_text.is_empty():
			TooltipOverlay.show_rich(
				"Offhand Locked (2H Equipped)",
				UiThemeFactory.COL_AMBER,
				"Equipment Slot  ·  Offhand",
				[],
				["Equipping a one-handed weapon or a valid Offhand will automatically swap out your two-handed weapon."],
				"",
				UiThemeFactory.COL_TEXT_MUTED,
				UiThemeFactory.COL_AMBER
			)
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
	if _drag_target_state == 1:
		target = _sb_drop_valid_hover if _is_hovered else _sb_drop_valid
	elif _drag_target_state == -1 and _is_hovered:
		target = _sb_drop_invalid
	elif _cfg != null:
		var is_broken: bool = _inst != null and _cfg.max_durability > 0 and _inst.durability <= 0
		if _staged_highlight:
			target = _sb_staged_hover if _is_hovered else _sb_staged
		elif is_broken:
			target = _sb_broken_hover if _is_hovered else _sb_broken
		elif _restricted:
			target = _sb_restricted_hover if _is_hovered else _sb_restricted
		else:
			var r_key: int = int(_cfg.rarity)
			if _is_hovered:
				target = _sb_rarity_hover.get(r_key, _sb_empty_hover) as StyleBoxFlat
			else:
				target = _sb_rarity.get(r_key, _sb_empty) as StyleBoxFlat
	elif not _locked_text.is_empty():
		target = _sb_locked
	if target != null and target != _last_applied_sb:
		_last_applied_sb = target
		add_theme_stylebox_override(&"panel", target)


func _restore_icon_modulate() -> void:
	if _icon_rect == null or _cfg == null:
		return
	var base: Color = Color.WHITE
	if _restricted:
		base = Color(0.66, 0.44, 0.46, 0.78)
	elif _dimmed:
		base = Color(0.50, 0.52, 0.60, 0.62)
	if _is_drag_source:
		base.a = minf(base.a, 0.40)
	_icon_rect.modulate = base


func _on_mouse_entered() -> void:
	_is_hovered = true
	_apply_style()
	if get_viewport() != null and get_viewport().gui_is_dragging():
		return
	if _cfg != null:
		TooltipOverlay.show_item(_cfg, _inst, _action_hint, _viewer_class_id)
	elif not _locked_text.is_empty():
		TooltipOverlay.show_rich(
			"Offhand Locked (2H Equipped)",
			UiThemeFactory.COL_AMBER,
			"Equipment Slot  ·  Offhand",
			[],
			["Equipping a one-handed weapon or a valid Offhand will automatically swap out your two-handed weapon."],
			"",
			UiThemeFactory.COL_TEXT_MUTED,
			UiThemeFactory.COL_AMBER
		)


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
			if _cfg != null:
				if mb.shift_pressed:
					shift_right_clicked.emit(self)
				else:
					right_clicked.emit(self)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.shift_pressed:
				# Guardrail: Strict Open-Chat Gate — ONLY link when ChatInput is actively open/focused.
				if _cfg != null and ChatBox.is_input_active():
					accept_event()
					ChatBox.insert_item_link(_cfg)
				return
			# Allow Godot's built-in drag threshold to detect LMB drags cleanly without consuming before drag starts!
			if _cfg != null:
				left_clicked.emit(self)


func _notification(what: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if what == NOTIFICATION_DRAG_BEGIN:
		if not drop_enabled or not _is_actually_visible():
			return
		var vp: Viewport = get_viewport()
		var data: Variant = vp.gui_get_drag_data() if vp != null else null
		if data is Dictionary and _is_unified_item_drag(data as Dictionary):
			_drag_target_state = _eval_drop_state(data as Dictionary)
			_apply_style()
	elif what == NOTIFICATION_DRAG_END:
		if _drag_target_state != 0:
			_drag_target_state = 0
			_apply_style()
		if _is_drag_source:
			_is_drag_source = false
			_restore_icon_modulate()
			var ended_data: Dictionary = _active_drag_data
			_active_drag_data = {}
			var vp: Viewport = get_viewport()
			# Guardrail #2: Detect outside-UI drops cleanly via NOTIFICATION_DRAG_END without fullscreen click blockers.
			if vp != null and not vp.gui_is_drag_successful() and not ended_data.is_empty():
				drag_failed_outside.emit(self, ended_data, vp.get_mouse_position())


static func _is_unified_item_drag(d: Dictionary) -> bool:
	var t: String = str(d.get("type", ""))
	return t == "item_drag" or t == "bag_item"


func _is_same_source_slot(d: Dictionary) -> bool:
	var src: String = str(d.get("source_container", ""))
	if src != container_id:
		return false
	if not equip_slot_key.is_empty():
		return str(d.get("slot_key", "")) == equip_slot_key
	return int(d.get("slot_index", -1)) == slot_index


func _eval_drop_state(d: Dictionary) -> int:
	if not drop_enabled or _is_same_source_slot(d):
		return 0
	if can_accept_drop_cb.is_valid():
		return 1 if bool(can_accept_drop_cb.call(self, d)) else -1
	# Default fallback for unconfigured equip slots
	if not equip_slot_key.is_empty():
		var src: String = str(d.get("source_container", ""))
		if src != "bag":
			return -1
		var iid: String = str(d.get("item_id", ""))
		var drag_cfg: ItemConfig = ItemRegistry.get_item(iid) if not iid.is_empty() else null
		if drag_cfg == null or not drag_cfg.is_equippable():
			return -1
		return 1
	return 0


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not drag_enabled or _cfg == null or _inst == null:
		return null
	# Guardrail #5: Unconditionally hide TooltipOverlay on drag start so it never clings behind dragged icon.
	TooltipOverlay.hide_now()
	var shift_split: bool = (
		Input.is_key_pressed(KEY_SHIFT)
		and _cfg.max_stack > 1
		and _inst.quantity >= 2
		and (container_id == "bag" or container_id == "bank")
	)
	var preview_qty: int = int(_inst.quantity / 2) if shift_split else _inst.quantity
	set_drag_preview(make_drag_preview(_cfg, preview_qty, shift_split))
	var payload: Dictionary = {
		"type": "item_drag",
		"source_container": container_id,
		"slot_index": slot_index,
		"slot_key": equip_slot_key,
		"instance_uid": _inst.instance_uid,
		"item_id": _cfg.item_id,
		"quantity": _inst.quantity,
		"is_bop": _cfg.is_bop or _cfg.bind_type == ItemConfig.BindType.BOP,
		"shift_held": shift_split,
	}
	_is_drag_source = true
	_active_drag_data = payload
	_restore_icon_modulate()
	return payload


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not drop_enabled or not (data is Dictionary):
		return false
	var d: Dictionary = data as Dictionary
	if not _is_unified_item_drag(d):
		return false
	var st: int = _eval_drop_state(d)
	if st != _drag_target_state:
		_drag_target_state = st
		_apply_style()
	return st == 1


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not drop_enabled or not (data is Dictionary):
		return
	var d: Dictionary = data as Dictionary
	if not _is_unified_item_drag(d):
		return
	_drag_target_state = 0
	_apply_style()
	item_dropped.emit(self, d)
	if not equip_slot_key.is_empty():
		var uid: int = int(d.get("instance_uid", 0))
		if uid > 0:
			item_dropped_on_slot.emit(self, uid)
