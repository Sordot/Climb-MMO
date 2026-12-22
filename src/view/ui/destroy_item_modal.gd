class_name DestroyItemConfirmModal
extends CanvasLayer
## Pre-allocated Destroy Item Confirmation Modal (Slice 0.28, layer = 18, zero queue_free() churn).
## Triggered ONLY when dragging a Bag item onto empty world space outside open UI panels.
## Defaults focus & Esc to Cancel; displays explicit warnings on Epic gear, Gathering Tools, & BoP items;
## refuses Quest items cleanly.

signal confirm_destroy_requested(instance_uid: int)

var _pending_uid: int = 0
var _pending_cfg: ItemConfig = null
var _pending_qty: int = 1
var _is_headless: bool = false

var _backdrop: ColorRect = null
var _card: PanelContainer = null
var _icon_rect: TextureRect = null
var _item_name_lbl: Label = null
var _item_sub_lbl: Label = null
var _warn_panel: PanelContainer = null
var _warn_lbl: Label = null
var _confirm_btn: Button = null
var _cancel_btn: Button = null


func _ready() -> void:
	layer = 18
	_is_headless = (DisplayServer.get_name() == "headless")
	visible = false
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "DimBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.04, 0.62)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(360.0, 0.0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _is_headless:
		UiThemeFactory.apply_theme(self)
		_card.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.055, 0.062, 0.092, 0.98), UiThemeFactory.COL_DANGER, 2, 6, 14, 12)
		)
	center.add_child(_card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 9)
	_card.add_child(vb)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Destroy Item?"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not _is_headless:
		UiThemeFactory.apply_bold_font(title_lbl, 14)
	title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_DANGER)
	vb.add_child(title_lbl)

	var item_row: HBoxContainer = HBoxContainer.new()
	item_row.alignment = BoxContainer.ALIGNMENT_CENTER
	item_row.add_theme_constant_override(&"separation", 10)
	vb.add_child(item_row)

	var icon_frame: PanelContainer = PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(44.0, 44.0)
	if not _is_headless:
		icon_frame.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.04, 0.05, 0.08, 0.96), UiThemeFactory.COL_MODAL_BORDER, 1, 4, 4, 4)
		)
	item_row.add_child(icon_frame)

	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(32.0, 32.0)
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon_frame.add_child(_icon_rect)

	var name_vb: VBoxContainer = VBoxContainer.new()
	name_vb.add_theme_constant_override(&"separation", 2)
	item_row.add_child(name_vb)

	_item_name_lbl = Label.new()
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_item_name_lbl, 13)
	name_vb.add_child(_item_name_lbl)

	_item_sub_lbl = Label.new()
	_item_sub_lbl.add_theme_font_size_override(&"font_size", 10)
	_item_sub_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	name_vb.add_child(_item_sub_lbl)

	_warn_panel = PanelContainer.new()
	_warn_panel.visible = false
	if not _is_headless:
		_warn_panel.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.22, 0.08, 0.08, 0.94), UiThemeFactory.COL_AMBER, 1, 4, 8, 6)
		)
	vb.add_child(_warn_panel)

	_warn_lbl = Label.new()
	_warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warn_lbl.add_theme_font_size_override(&"font_size", 10)
	_warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn_panel.add_child(_warn_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = "This action permanently deletes the item from your Backpack and cannot be undone."
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.add_theme_font_size_override(&"font_size", 10)
	desc_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	vb.add_child(desc_lbl)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override(&"separation", 12)
	vb.add_child(btn_row)

	_cancel_btn = Button.new()
	_cancel_btn.custom_minimum_size = Vector2(124.0, 28.0)
	_cancel_btn.text = "Cancel [Esc]"
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_cancel_btn, 11)
	_cancel_btn.pressed.connect(close_modal)
	btn_row.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.custom_minimum_size = Vector2(124.0, 28.0)
	_confirm_btn.text = "Destroy Item"
	_confirm_btn.modulate = UiThemeFactory.COL_DANGER
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_confirm_btn, 11)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	btn_row.add_child(_confirm_btn)


## Opens the modal for a bag item. Returns false (refusing cleanly) for quest items or invalid data.
func open_for_item(instance_uid: int, cfg: ItemConfig, quantity: int = 1) -> bool:
	if instance_uid <= 0 or cfg == null:
		return false
	if cfg.is_quest_item:
		return false
	TooltipOverlay.hide_now()
	_pending_uid = instance_uid
	_pending_cfg = cfg
	_pending_qty = maxi(1, quantity)

	if _icon_rect != null:
		_icon_rect.texture = cfg.icon
	if _item_name_lbl != null:
		var qty_sfx: String = "  x%d" % _pending_qty if _pending_qty > 1 else ""
		_item_name_lbl.text = "%s%s" % [cfg.display_name, qty_sfx]
		_item_name_lbl.add_theme_color_override(&"font_color", ItemConfig.get_rarity_color(cfg.rarity))
	if _item_sub_lbl != null:
		var r_lbl: String = ItemConfig.get_rarity_name(cfg.rarity)
		_item_sub_lbl.text = "%s  ·  UID #%d" % [r_lbl, _pending_uid]

	# Explicit amber/crimson warning tags on high-value or hard-to-replace items
	var warnings: Array[String] = []
	var is_danger_warn: bool = false
	if cfg.rarity == ItemConfig.Rarity.EPIC:
		warnings.append("EPIC BOSS/RELIC GEAR — Extremely rare!")
		is_danger_warn = true
	elif cfg.rarity == ItemConfig.Rarity.RARE:
		warnings.append("RARE ITEM — Valuable drop or craft.")
	if cfg.is_gathering_tool():
		warnings.append("GATHERING TOOL (Tier %d) — Required to harvest nodes!" % cfg.tool_tier)
		is_danger_warn = true
	if cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP:
		warnings.append("SOULBOUND (BoP) — Cannot be traded or recovered.")

	if _warn_panel != null and _warn_lbl != null:
		if warnings.is_empty():
			_warn_panel.visible = false
		else:
			_warn_lbl.text = "\n".join(warnings)
			_warn_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_DANGER if is_danger_warn else UiThemeFactory.COL_AMBER)
			_warn_panel.visible = true

	visible = true
	if not _is_headless and _cancel_btn != null:
		_cancel_btn.grab_focus()
	return true


func close_modal() -> void:
	_pending_uid = 0
	_pending_cfg = null
	_pending_qty = 1
	visible = false
	TooltipOverlay.hide_now()


func get_pending_uid() -> int:
	return _pending_uid


func _on_confirm_pressed() -> void:
	var uid: int = _pending_uid
	close_modal()
	if uid > 0:
		confirm_destroy_requested.emit(uid)
