class_name LootToastOverlay
extends CanvasLayer
## Client-only WoW-style pooled Loot Toast stack (Slice 0.10 M2).
## Pre-pools 3 obsidian-and-gold toast cards (zero queue_free() churn, MOUSE_FILTER_IGNORE)
## with elevated golden-violet prestige treatment for Epic drops.
## Strictly disabled on --headless servers and suppressed on --bot clients.

const POOL_SIZE: int = 3
const SLIDE_IN_SEC: float = 0.22
const FADE_OUT_SEC: float = 0.42
const STANDARD_HOLD_SEC: float = 3.0
const EPIC_HOLD_SEC: float = 4.6
const CARD_HEIGHT: float = 56.0
const CARD_GAP: float = 8.0


class ToastSlot extends RefCounted:
	var panel: PanelContainer = null
	var icon_frame: PanelContainer = null
	var icon_rect: TextureRect = null
	var tag_label: Label = null
	var name_label: Label = null
	var qty_label: Label = null
	var flash_rect: ColorRect = null
	var active: bool = false
	var is_epic: bool = false
	var elapsed: float = 0.0
	var hold_sec: float = STANDARD_HOLD_SEC
	var target_y: float = 0.0
	var cur_y: float = 0.0


var _slots: Array[ToastSlot] = []
var _active_count: int = 0
var _bot_suppressed: bool = false
var _disabled: bool = false
var _sb_rarity: Dictionary = {}
var _sb_icon_bg: StyleBoxFlat = null
var _sb_icon_epic: StyleBoxFlat = null

@onready var _anchor: Control = $Anchor


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		set_process(false)
		return
	visible = true
	UiThemeFactory.apply_theme(self)
	_build_styles()
	_build_pool()
	set_process(false)


func set_bot_suppressed(suppressed: bool) -> void:
	_bot_suppressed = suppressed
	if suppressed:
		clear_all()


func clear_all() -> void:
	for s: ToastSlot in _slots:
		s.active = false
		if s.panel != null:
			s.panel.visible = false
	_active_count = 0
	set_process(false)


func _build_styles() -> void:
	_sb_icon_bg = UiThemeFactory.make_box(Color(0.05, 0.06, 0.09, 0.96), Color(0.32, 0.38, 0.52, 0.90), 1, 4, 2, 2)
	_sb_icon_epic = UiThemeFactory.make_box(Color(0.11, 0.06, 0.16, 0.98), Color(1.0, 0.84, 0.32, 0.98), 2, 4, 2, 2)
	for r_val: int in [
		ItemConfig.Rarity.COMMON,
		ItemConfig.Rarity.UNCOMMON,
		ItemConfig.Rarity.RARE,
		ItemConfig.Rarity.EPIC,
	]:
		var rc: Color = ItemConfig.get_rarity_color(r_val as ItemConfig.Rarity)
		if r_val == ItemConfig.Rarity.EPIC:
			var epic_bg: Color = Color(0.095, 0.055, 0.145, 0.97)
			var epic_sb: StyleBoxFlat = UiThemeFactory.make_box(epic_bg, Color(1.0, 0.82, 0.30, 0.98), 2, 5, 10, 7)
			epic_sb.border_width_left = 4
			epic_sb.border_color = rc.lerp(Color(1.0, 0.84, 0.32, 1.0), 0.45)
			_sb_rarity[r_val] = epic_sb
		else:
			var bg: Color = Color(0.055, 0.068, 0.102, 0.96).lerp(Color(rc.r, rc.g, rc.b, 0.96), 0.06)
			var sb: StyleBoxFlat = UiThemeFactory.make_box(bg, Color(rc.r, rc.g, rc.b, 0.92), 1, 5, 10, 6)
			sb.border_width_left = 3
			_sb_rarity[r_val] = sb


func _build_pool() -> void:
	if _anchor == null:
		return
	for i: int in range(POOL_SIZE):
		var slot: ToastSlot = ToastSlot.new()

		var panel: PanelContainer = PanelContainer.new()
		panel.name = "ToastCard_%d" % i
		panel.custom_minimum_size = Vector2(268.0, CARD_HEIGHT)
		panel.size = Vector2(268.0, CARD_HEIGHT)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = false
		_anchor.add_child(panel)

		var root_box: Control = Control.new()
		root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root_box.custom_minimum_size = Vector2(246.0, 42.0)
		panel.add_child(root_box)

		var hbox: HBoxContainer = HBoxContainer.new()
		hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		hbox.add_theme_constant_override(&"separation", 9)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root_box.add_child(hbox)

		var iframe: PanelContainer = PanelContainer.new()
		iframe.custom_minimum_size = Vector2(38.0, 38.0)
		iframe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		iframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		iframe.add_theme_stylebox_override(&"panel", _sb_icon_bg)
		hbox.add_child(iframe)

		var irect: TextureRect = TextureRect.new()
		irect.custom_minimum_size = Vector2(32.0, 32.0)
		irect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		irect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		irect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		irect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		iframe.add_child(irect)

		var txt_vbox: VBoxContainer = VBoxContainer.new()
		txt_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_vbox.add_theme_constant_override(&"separation", 1)
		txt_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(txt_vbox)

		var tag_lbl: Label = Label.new()
		tag_lbl.text = "YOU RECEIVED LOOT"
		tag_lbl.add_theme_font_size_override(&"font_size", 9)
		tag_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(tag_lbl, 9)
		txt_vbox.add_child(tag_lbl)

		var name_lbl: Label = Label.new()
		name_lbl.text = ""
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(name_lbl, 12)
		UiThemeFactory.apply_hud_outline(name_lbl, 2)
		txt_vbox.add_child(name_lbl)

		var qty_lbl: Label = Label.new()
		qty_lbl.text = ""
		qty_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		qty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(qty_lbl, 13)
		UiThemeFactory.apply_hud_outline(qty_lbl, 2)
		qty_lbl.add_theme_color_override(&"font_color", Color.WHITE)
		hbox.add_child(qty_lbl)

		var flash: ColorRect = ColorRect.new()
		flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flash.color = Color(1.0, 0.94, 0.72, 0.0)
		root_box.add_child(flash)

		slot.panel = panel
		slot.icon_frame = iframe
		slot.icon_rect = irect
		slot.tag_label = tag_lbl
		slot.name_label = name_lbl
		slot.qty_label = qty_lbl
		slot.flash_rect = flash
		_slots.append(slot)


func push_loot(cfg: ItemConfig, qty: int = 1, source_tag: String = "LOOT RECEIVED") -> void:
	if _disabled or _bot_suppressed or cfg == null or qty <= 0 or _slots.is_empty():
		return

	var chosen: ToastSlot = null
	var oldest: ToastSlot = _slots[0]
	for s: ToastSlot in _slots:
		if not s.active:
			chosen = s
			break
		if s.elapsed > oldest.elapsed:
			oldest = s
	if chosen == null:
		chosen = oldest
	else:
		_active_count += 1

	var is_epic: bool = cfg.rarity == ItemConfig.Rarity.EPIC
	var r_col: Color = ItemConfig.get_rarity_color(cfg.rarity)
	var sb: StyleBoxFlat = _sb_rarity.get(int(cfg.rarity), _sb_rarity.get(0, null)) as StyleBoxFlat
	if sb != null:
		chosen.panel.add_theme_stylebox_override(&"panel", sb)
	chosen.icon_frame.add_theme_stylebox_override(&"panel", _sb_icon_epic if is_epic else _sb_icon_bg)
	chosen.icon_rect.texture = cfg.icon
	chosen.icon_rect.visible = cfg.icon != null

	if is_epic:
		chosen.tag_label.text = "★ EPIC DROP ★"
		chosen.tag_label.add_theme_color_override(&"font_color", Color(1.0, 0.86, 0.36, 1.0))
	elif cfg.rarity == ItemConfig.Rarity.RARE:
		chosen.tag_label.text = "RARE " + source_tag
		chosen.tag_label.add_theme_color_override(&"font_color", r_col.lightened(0.15))
	else:
		chosen.tag_label.text = source_tag
		chosen.tag_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)

	chosen.name_label.text = cfg.display_name
	chosen.name_label.add_theme_color_override(&"font_color", r_col)
	chosen.qty_label.text = "x%d" % qty if qty > 1 else ""
	chosen.qty_label.visible = qty > 1

	chosen.active = true
	chosen.is_epic = is_epic
	chosen.elapsed = 0.0
	chosen.hold_sec = EPIC_HOLD_SEC if is_epic else STANDARD_HOLD_SEC
	chosen.panel.visible = true
	chosen.panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	chosen.flash_rect.color = Color(r_col.r, r_col.g, r_col.b, 0.45 if is_epic else 0.26)

	_recompute_stack_positions(chosen)
	set_process(true)


func _recompute_stack_positions(newly_pushed: ToastSlot) -> void:
	# Stack active cards upward cleanly from bottom of anchor (newest at bottom).
	var ordered: Array[ToastSlot] = []
	for s: ToastSlot in _slots:
		if s.active:
			ordered.append(s)
	ordered.sort_custom(func(a: ToastSlot, b: ToastSlot) -> bool: return a.elapsed < b.elapsed)
	for idx: int in range(ordered.size()):
		var s: ToastSlot = ordered[idx]
		s.target_y = -float(idx + 1) * (CARD_HEIGHT + CARD_GAP)
		if s == newly_pushed:
			s.cur_y = s.target_y
			s.panel.position = Vector2(36.0, s.cur_y)


func _process(delta: float) -> void:
	if _active_count <= 0:
		set_process(false)
		return
	var any_alive: bool = false
	var y_lerp: float = 1.0 - exp(-14.0 * delta)
	for s: ToastSlot in _slots:
		if not s.active:
			continue
		s.elapsed += delta
		var total_sec: float = SLIDE_IN_SEC + s.hold_sec + FADE_OUT_SEC
		if s.elapsed >= total_sec:
			s.active = false
			s.panel.visible = false
			_active_count = maxi(0, _active_count - 1)
			continue
		any_alive = true
		s.cur_y = lerpf(s.cur_y, s.target_y, y_lerp)

		var x_off: float = 0.0
		var alpha: float = 1.0
		if s.elapsed < SLIDE_IN_SEC:
			var t_in: float = clampf(s.elapsed / SLIDE_IN_SEC, 0.0, 1.0)
			var ease_out: float = 1.0 - (1.0 - t_in) * (1.0 - t_in)
			x_off = lerpf(36.0, 0.0, ease_out)
			alpha = ease_out
		elif s.elapsed > SLIDE_IN_SEC + s.hold_sec:
			var t_out: float = clampf((s.elapsed - SLIDE_IN_SEC - s.hold_sec) / FADE_OUT_SEC, 0.0, 1.0)
			alpha = 1.0 - t_out
			x_off = lerpf(0.0, 18.0, t_out)

		s.panel.position = Vector2(x_off, s.cur_y)
		s.panel.modulate = Color(1.0, 1.0, 1.0, alpha)

		if s.elapsed < 0.36:
			var ft: float = 1.0 - clampf(s.elapsed / 0.36, 0.0, 1.0)
			var fc: Color = s.flash_rect.color
			s.flash_rect.color = Color(fc.r, fc.g, fc.b, ft * (0.42 if s.is_epic else 0.24))
		elif s.flash_rect.color.a > 0.001:
			s.flash_rect.color.a = 0.0

	if not any_alive:
		_active_count = 0
		set_process(false)
