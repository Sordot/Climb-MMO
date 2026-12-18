class_name UiThemeFactory
extends RefCounted
## Shared high-contrast dark slate/obsidian UI theme & standardized row/prompt helpers (Slice 0.6d).
## Strictly client-side: every method cleanly no-ops under --headless.

const COL_MODAL_BG: Color = Color(0.055, 0.067, 0.098, 0.96)
const COL_MODAL_BORDER: Color = Color(0.32, 0.39, 0.52, 0.95)
const COL_SECTION_BG: Color = Color(0.082, 0.098, 0.145, 0.95)
const COL_SECTION_BORDER: Color = Color(0.20, 0.25, 0.36, 0.92)
const COL_ROW_BG: Color = Color(0.105, 0.125, 0.180, 0.92)
const COL_ROW_BORDER: Color = Color(0.22, 0.27, 0.38, 0.85)
const COL_ROW_HOVER_BG: Color = Color(0.145, 0.175, 0.245, 0.96)
const COL_ROW_HOVER_BORDER: Color = Color(0.45, 0.56, 0.74, 0.95)

const COL_TEXT_PRIMARY: Color = Color(0.94, 0.96, 0.99, 1.0)
const COL_TEXT_MUTED: Color = Color(0.68, 0.74, 0.84, 1.0)
const COL_GOLD: Color = Color(1.0, 0.86, 0.34, 1.0)
const COL_AMBER: Color = Color(0.98, 0.74, 0.24, 1.0)
const COL_EMERALD: Color = Color(0.34, 0.92, 0.58, 1.0)
const COL_DANGER: Color = Color(1.0, 0.38, 0.38, 1.0)
const COL_BOP: Color = Color(0.82, 0.58, 1.0, 1.0)

static var _cached_theme: Theme = null
static var _cached_bold_font: FontVariation = null
static var _cached_prompt_style: StyleBoxFlat = null
static var _cached_peer_prompt_style: StyleBoxFlat = null
static var _cached_gold_coin_tex: Texture2D = null
static var _cached_ui_icons: Dictionary = {}
static var _cached_class_crests: Dictionary = {}


## Returns a cached 32x32 pixel-art Class Crest from assets/icons/classes/<class_id>.png (headless-safe).
static func get_class_crest(class_id: String) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var key: String = class_id.strip_edges().to_lower()
	if key.is_empty():
		return null
	if _cached_class_crests.has(key):
		return _cached_class_crests[key] as Texture2D
	var res_path: String = "res://assets/icons/classes/%s.png" % key
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.new()
			if img.load(abs_path) == OK:
				tex = ImageTexture.create_from_image(img)
	_cached_class_crests[key] = tex
	return tex


## Returns a cached 16x16 pixel-art UI icon from assets/icons/ui/<name>.png (headless-safe).
static func get_ui_icon(icon_name: String) -> Texture2D:
	if DisplayServer.get_name() == "headless" or icon_name.is_empty():
		return null
	if _cached_ui_icons.has(icon_name):
		return _cached_ui_icons[icon_name] as Texture2D
	var res_path: String = "res://assets/icons/ui/%s.png" % icon_name
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.new()
			if img.load(abs_path) == OK:
				tex = ImageTexture.create_from_image(img)
	_cached_ui_icons[icon_name] = tex
	return tex


## Returns the cached 16x16 pixel-art gold coin Texture2D (headless-safe).
static func get_gold_coin_texture() -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	if _cached_gold_coin_tex != null:
		return _cached_gold_coin_tex
	const COIN_PATH: String = "res://assets/icons/items/gold_coin.png"
	if ResourceLoader.exists(COIN_PATH):
		var res: Resource = load(COIN_PATH)
		if res is Texture2D:
			_cached_gold_coin_tex = res as Texture2D
			return _cached_gold_coin_tex
	var abs_path: String = ProjectSettings.globalize_path(COIN_PATH)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.new()
		if img.load(abs_path) == OK:
			_cached_gold_coin_tex = ImageTexture.create_from_image(img)
			return _cached_gold_coin_tex
	return null


## Returns a cached emboldened FontVariation tuned for crisp legibility at 11–16 px (headless-safe).
static func get_bold_font() -> FontVariation:
	if DisplayServer.get_name() == "headless":
		return null
	if _cached_bold_font == null:
		_cached_bold_font = FontVariation.new()
		_cached_bold_font.base_font = ThemeDB.fallback_font
		_cached_bold_font.variation_embolden = 0.45
	return _cached_bold_font


static func apply_bold_font(ctrl: Control, size_px: int = -1) -> void:
	if DisplayServer.get_name() == "headless" or ctrl == null:
		return
	var bf: FontVariation = get_bold_font()
	if bf != null:
		ctrl.add_theme_font_override(&"font", bf)
	if size_px > 0:
		ctrl.add_theme_font_size_override(&"font_size", size_px)


## Builds a bold color-coded key-stat pill for TooltipOverlay's scannable stat strip.
static func create_stat_pill(text: String, accent: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_bold_font(lbl, 11)
	lbl.add_theme_color_override(&"font_color", accent)
	lbl.add_theme_stylebox_override(
		&"normal",
		make_box(Color(accent.r, accent.g, accent.b, 0.16), Color(accent.r, accent.g, accent.b, 0.62), 1, 3, 6, 2)
	)
	return lbl


static func get_theme() -> Theme:
	if DisplayServer.get_name() == "headless":
		return null
	if _cached_theme != null:
		return _cached_theme

	var t: Theme = Theme.new()

	# Modal PanelContainer style (>= 0.95 alpha, crisp slate border, generous padding)
	var panel_sb: StyleBoxFlat = make_box(COL_MODAL_BG, COL_MODAL_BORDER, 2, 5, 12, 10)
	t.set_stylebox(&"panel", &"PanelContainer", panel_sb)
	t.set_stylebox(&"panel", &"Panel", make_box(Color(0.08, 0.10, 0.14, 0.94), Color(0.30, 0.37, 0.50, 0.92), 1, 4, 4, 4))

	# Buttons (normal, hover, pressed, disabled, focus)
	t.set_stylebox(&"normal", &"Button", make_box(Color(0.14, 0.17, 0.24, 0.96), Color(0.34, 0.42, 0.56, 0.90), 1, 4, 8, 4))
	t.set_stylebox(&"hover", &"Button", make_box(Color(0.20, 0.25, 0.35, 0.98), Color(0.54, 0.66, 0.86, 0.98), 1, 4, 8, 4))
	t.set_stylebox(&"pressed", &"Button", make_box(Color(0.10, 0.13, 0.19, 0.98), COL_GOLD, 1, 4, 8, 4))
	t.set_stylebox(&"disabled", &"Button", make_box(Color(0.09, 0.10, 0.14, 0.72), Color(0.20, 0.23, 0.30, 0.60), 1, 4, 8, 4))
	t.set_stylebox(&"focus", &"Button", StyleBoxEmpty.new())
	t.set_color(&"font_color", &"Button", COL_TEXT_PRIMARY)
	t.set_color(&"font_hover_color", &"Button", Color.WHITE)
	t.set_color(&"font_pressed_color", &"Button", COL_GOLD)
	t.set_color(&"font_disabled_color", &"Button", Color(0.50, 0.54, 0.62, 0.75))

	# LineEdit
	t.set_stylebox(&"normal", &"LineEdit", make_box(Color(0.04, 0.05, 0.08, 0.96), Color(0.30, 0.38, 0.52, 0.92), 1, 4, 8, 4))
	t.set_stylebox(&"focus", &"LineEdit", make_box(Color(0.05, 0.06, 0.10, 0.98), COL_GOLD, 1, 4, 8, 4))
	t.set_color(&"font_color", &"LineEdit", COL_TEXT_PRIMARY)
	t.set_color(&"font_placeholder_color", &"LineEdit", Color(0.55, 0.62, 0.74, 0.80))

	# TabContainer (SystemMenu)
	t.set_stylebox(&"panel", &"TabContainer", make_box(COL_SECTION_BG, COL_SECTION_BORDER, 1, 4, 10, 10))
	var tab_sel: StyleBoxFlat = make_box(Color(0.12, 0.15, 0.22, 0.98), COL_GOLD, 1, 4, 12, 5)
	tab_sel.border_width_top = 2
	tab_sel.border_width_bottom = 0
	t.set_stylebox(&"tab_selected", &"TabContainer", tab_sel)
	t.set_stylebox(&"tab_unselected", &"TabContainer", make_box(Color(0.07, 0.08, 0.12, 0.92), COL_SECTION_BORDER, 1, 4, 12, 5))
	t.set_stylebox(&"tab_hovered", &"TabContainer", make_box(Color(0.11, 0.14, 0.20, 0.96), Color(0.45, 0.55, 0.72, 0.95), 1, 4, 12, 5))
	t.set_color(&"font_selected_color", &"TabContainer", COL_GOLD)
	t.set_color(&"font_unselected_color", &"TabContainer", COL_TEXT_MUTED)

	# HSeparator
	var sep_sb: StyleBoxFlat = StyleBoxFlat.new()
	sep_sb.bg_color = Color(0.26, 0.32, 0.44, 0.85)
	sep_sb.content_margin_top = 1.0
	sep_sb.content_margin_bottom = 1.0
	t.set_stylebox(&"separator", &"HSeparator", sep_sb)

	# ProgressBar
	t.set_stylebox(&"background", &"ProgressBar", make_box(Color(0.05, 0.06, 0.09, 0.92), Color(0.24, 0.29, 0.40, 0.88), 1, 3, 0, 0))
	t.set_stylebox(&"fill", &"ProgressBar", make_box(Color(0.88, 0.90, 0.96, 1.0), Color(1.0, 1.0, 1.0, 0.25), 0, 3, 0, 0))

	# Labels & RichTextLabel (bold_font powers crisp [b]...[/b] BBCode typography)
	t.set_color(&"font_color", &"Label", COL_TEXT_PRIMARY)
	t.set_color(&"font_outline_color", &"Label", Color(0.02, 0.03, 0.05, 0.92))
	t.set_constant(&"outline_size", &"Label", 1)
	var bf: FontVariation = get_bold_font()
	if bf != null:
		t.set_font(&"bold_font", &"RichTextLabel", bf)
	t.set_color(&"default_color", &"RichTextLabel", COL_TEXT_PRIMARY)

	# CheckBox
	t.set_color(&"font_color", &"CheckBox", COL_TEXT_PRIMARY)
	t.set_stylebox(&"focus", &"CheckBox", StyleBoxEmpty.new())

	_cached_theme = t
	return _cached_theme


static func make_box(
	bg: Color,
	border: Color,
	border_w: int = 1,
	radius: int = 4,
	pad_x: int = 8,
	pad_y: int = 6
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb


## Applies the shared dark theme to all top-level Control children of a CanvasLayer (or a Control itself).
static func apply_theme(root: Node) -> void:
	if DisplayServer.get_name() == "headless" or root == null:
		return
	var t: Theme = get_theme()
	if t == null:
		return
	if root is Control:
		(root as Control).theme = t
		return
	for child: Node in root.get_children():
		if child is Control:
			(child as Control).theme = t


## Applies crisp section-card styling (slightly brighter slate inset inside modal panels).
static func style_section_card(panel: PanelContainer, border_color: Color = COL_SECTION_BORDER, border_w: int = 1) -> void:
	if DisplayServer.get_name() == "headless" or panel == null:
		return
	panel.add_theme_stylebox_override(&"panel", make_box(COL_SECTION_BG, border_color, border_w, 4, 8, 6))


## Applies crisp text outline for HUD labels rendered over lit cavern scenes.
static func apply_hud_outline(label: Control, outline_px: int = 2) -> void:
	if DisplayServer.get_name() == "headless" or label == null:
		return
	label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	label.add_theme_constant_override(&"outline_size", outline_px)


## Builds a compact colored badge pill (e.g. [BoP], [LOW], [BROKEN], [L]).
static func create_badge_pill(text: String, accent: Color, bg_alpha: float = 0.22) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override(&"font_size", 9)
	lbl.add_theme_color_override(&"font_color", accent)
	lbl.add_theme_stylebox_override(
		&"normal",
		make_box(Color(accent.r, accent.g, accent.b, bg_alpha), Color(accent.r, accent.g, accent.b, 0.65), 1, 3, 4, 1)
	)
	return lbl


## Builds a standardized zero-overflow item row with row-wide hover tooltip support.
## Action buttons (if provided) sit right-aligned; hovering anywhere over the row shows TooltipOverlay.
static func create_item_row(
	cfg: ItemConfig,
	inst: ItemInstance,
	slot_prefix: String = "",
	action_text: String = "",
	action_disabled: bool = false,
	action_callback: Callable = Callable(),
	extra_right_text: String = "",
	extra_right_color: Color = COL_GOLD,
	dimmed: bool = false,
	viewer_class_id: String = ""
) -> PanelContainer:
	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var normal_sb: StyleBoxFlat = make_box(
		Color(0.085, 0.098, 0.135, 0.72) if dimmed else COL_ROW_BG,
		Color(0.18, 0.21, 0.28, 0.68) if dimmed else COL_ROW_BORDER,
		1, 4, 6, 4
	)
	var hover_sb: StyleBoxFlat = make_box(COL_ROW_HOVER_BG, COL_ROW_HOVER_BORDER, 1, 4, 6, 4)
	row_panel.add_theme_stylebox_override(&"panel", normal_sb)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override(&"separation", 6)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_panel.add_child(hbox)

	# 3px rarity accent bar on left edge
	var bar: ColorRect = ColorRect.new()
	bar.custom_minimum_size = Vector2(3.0, 22.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rarity_col: Color = ItemConfig.get_rarity_color(cfg.rarity) if cfg != null else COL_TEXT_MUTED
	bar.color = Color(rarity_col.r, rarity_col.g, rarity_col.b, 0.45 if dimmed else 0.95)
	hbox.add_child(bar)

	# Crisp 24x24 pixel-art item icon (Slice 0.8b)
	if cfg != null and cfg.icon != null:
		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.texture = cfg.icon
		icon_rect.custom_minimum_size = Vector2(24.0, 24.0)
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if dimmed:
			icon_rect.modulate = Color(0.60, 0.60, 0.65, 0.72)
		elif inst != null and cfg.max_durability > 0 and inst.durability <= 0:
			icon_rect.modulate = Color(0.95, 0.45, 0.45, 0.88)
		hbox.add_child(icon_rect)

	# Optional compact slot label (Equipped / Inspect)
	if not slot_prefix.is_empty():
		var slot_lbl: Label = Label.new()
		slot_lbl.text = slot_prefix
		slot_lbl.custom_minimum_size = Vector2(54.0, 0.0)
		slot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_lbl.add_theme_font_size_override(&"font_size", 10)
		slot_lbl.add_theme_color_override(&"font_color", COL_TEXT_MUTED)
		hbox.add_child(slot_lbl)

	# Concise item name + stack count (cleanly ellipsis-trimmed, never forces horizontal scroll)
	var name_lbl: Label = Label.new()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override(&"font_size", 11)
	if cfg != null:
		var qty_str: String = " x%d" % inst.quantity if (inst != null and inst.quantity > 1) else ""
		name_lbl.text = "%s%s" % [cfg.display_name, qty_str]
		var txt_col: Color = rarity_col
		if dimmed:
			txt_col = Color(txt_col.r * 0.68, txt_col.g * 0.68, txt_col.b * 0.68, 0.85)
		elif inst != null and cfg.max_durability > 0 and inst.durability <= 0:
			txt_col = COL_DANGER
		name_lbl.add_theme_color_override(&"font_color", txt_col)
	else:
		name_lbl.text = inst.item_id if inst != null else "(Empty)"
		name_lbl.add_theme_color_override(&"font_color", COL_TEXT_MUTED)
	hbox.add_child(name_lbl)

	# Compact status / bind pills (full details live in hover TooltipOverlay)
	if cfg != null:
		if not viewer_class_id.is_empty() and cfg.is_equippable():
			if not bool(InventoryService.can_class_equip(viewer_class_id, cfg).get("ok", false)):
				hbox.add_child(create_badge_pill("✕", COL_DANGER, 0.24))
		if cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP:
			hbox.add_child(create_badge_pill("BoP", COL_BOP, 0.18 if dimmed else 0.24))
		if inst != null and cfg.max_durability > 0:
			var dur_ratio: float = float(inst.durability) / float(cfg.max_durability)
			if inst.durability <= 0:
				hbox.add_child(create_badge_pill("BROKEN", COL_DANGER, 0.26))
			elif dur_ratio <= 0.30:
				hbox.add_child(create_badge_pill("LOW", COL_AMBER, 0.24))

	if not extra_right_text.is_empty():
		var price_lbl: Label = Label.new()
		price_lbl.text = extra_right_text
		price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_lbl.add_theme_font_size_override(&"font_size", 11)
		price_lbl.add_theme_color_override(&"font_color", extra_right_color)
		hbox.add_child(price_lbl)

	if not action_text.is_empty():
		var btn: Button = Button.new()
		btn.text = action_text
		btn.disabled = action_disabled
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override(&"font_size", 10)
		btn.custom_minimum_size = Vector2(54.0, 22.0)
		if action_callback.is_valid():
			btn.pressed.connect(func() -> void:
				btn.release_focus()
				action_callback.call()
			)
		if cfg != null:
			var cap_b_cfg: ItemConfig = cfg
			var cap_b_inst: ItemInstance = inst
			var cap_b_cls: String = viewer_class_id
			btn.mouse_entered.connect(func() -> void:
				row_panel.add_theme_stylebox_override(&"panel", hover_sb)
				TooltipOverlay.show_item(cap_b_cfg, cap_b_inst, "", cap_b_cls)
			)
			btn.mouse_exited.connect(func() -> void:
				row_panel.add_theme_stylebox_override(&"panel", normal_sb)
				TooltipOverlay.hide_now()
			)
		hbox.add_child(btn)

	# Row-wide hover highlight + TooltipOverlay binding
	if cfg != null:
		var cap_cfg: ItemConfig = cfg
		var cap_inst: ItemInstance = inst
		var cap_cls: String = viewer_class_id
		row_panel.mouse_entered.connect(func() -> void:
			row_panel.add_theme_stylebox_override(&"panel", hover_sb)
			TooltipOverlay.show_item(cap_cfg, cap_inst, "", cap_cls)
		)
		row_panel.mouse_exited.connect(func() -> void:
			row_panel.add_theme_stylebox_override(&"panel", normal_sb)
			TooltipOverlay.hide_now()
		)

	return row_panel


## Styles any world-space [E] / [F] prompt Label with an unshaded high-contrast dark pill & crisp border.
## Safely no-ops on --headless; call refresh_world_prompt_layout(label) after dynamic text updates.
static func style_world_prompt(label: Label, is_peer_prompt: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or label == null:
		return
	label.material = LightTextureCache.get_unshaded_material()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", 11 if is_peer_prompt else 11)
	label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.03, 0.05, 0.98))
	label.add_theme_constant_override(&"outline_size", 2)
	if is_peer_prompt:
		if _cached_peer_prompt_style == null:
			_cached_peer_prompt_style = make_box(Color(0.05, 0.07, 0.12, 0.90), Color(0.95, 0.82, 0.36, 0.92), 1, 4, 7, 2)
		label.add_theme_stylebox_override(&"normal", _cached_peer_prompt_style)
		label.add_theme_color_override(&"font_color", Color(1.0, 0.93, 0.62, 1.0))
	else:
		if _cached_prompt_style == null:
			_cached_prompt_style = make_box(Color(0.05, 0.07, 0.11, 0.90), Color(0.42, 0.88, 0.72, 0.88), 1, 4, 8, 2)
		label.add_theme_stylebox_override(&"normal", _cached_prompt_style)
		label.add_theme_color_override(&"font_color", Color(0.88, 0.98, 0.92, 1.0))
	refresh_world_prompt_layout(label)


## Keeps styled world prompt pills tightly hugging their text and horizontally centered at x = 0.
static func refresh_world_prompt_layout(label: Label) -> void:
	if DisplayServer.get_name() == "headless" or label == null:
		return
	label.custom_minimum_size = Vector2.ZERO
	label.size = Vector2.ZERO
	label.reset_size()
	var w: float = maxf(48.0, label.get_combined_minimum_size().x)
	var h: float = maxf(20.0, label.get_combined_minimum_size().y)
	label.size = Vector2(w, h)
	label.position.x = -w * 0.5
