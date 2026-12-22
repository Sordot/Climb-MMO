class_name VendorPanel
extends CanvasLayer
## Client-only Sanctuary Quartermaster Repair & Buy UI panel (Slice 0.8b + Slice 0.28 universal DnD).
## Pre-pooled append-only stock rows (zero queue_free() churn) with Vendor -> Bag drag-to-buy
## and panel-wide Bag -> Vendor drag-to-sell drop zone (crimson block on Quest items).

signal repair_all_requested()
signal buy_item_requested(item_id: String, target_bag_slot: int)
signal sell_item_requested(instance_uid: int)
signal sell_drag_rejected(reason: String)
signal closed()


## Append-only pooled draggable vendor stock row (zero queue_free() churn).
class VendorStockRow extends PanelContainer:
	signal buy_clicked(item_id: String)

	var item_id: String = ""
	var cfg: ItemConfig = null
	var viewer_class_id: String = ""
	var icon_rect: TextureRect = null
	var name_lbl: Label = null
	var badge_lbl: Label = null
	var price_lbl: Label = null
	var buy_btn: Button = null
	var _sb_normal: StyleBoxFlat = null
	var _sb_hover: StyleBoxFlat = null

	func build_ui(p_sb_normal: StyleBoxFlat, p_sb_hover: StyleBoxFlat) -> void:
		_sb_normal = p_sb_normal
		_sb_hover = p_sb_hover
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_theme_stylebox_override(&"panel", _sb_normal)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override(&"separation", 6)
		add_child(hb)

		icon_rect = TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(24.0, 24.0)
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(icon_rect)

		name_lbl = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override(&"font_size", 11)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(name_lbl)

		badge_lbl = Label.new()
		badge_lbl.add_theme_font_size_override(&"font_size", 9)
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_lbl.visible = false
		hb.add_child(badge_lbl)

		price_lbl = Label.new()
		price_lbl.add_theme_font_size_override(&"font_size", 11)
		price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(price_lbl)

		buy_btn = Button.new()
		buy_btn.text = "Buy"
		buy_btn.custom_minimum_size = Vector2(46.0, 22.0)
		buy_btn.focus_mode = Control.FOCUS_NONE
		buy_btn.add_theme_font_size_override(&"font_size", 10)
		buy_btn.pressed.connect(func() -> void:
			buy_btn.release_focus()
			if not item_id.is_empty():
				buy_clicked.emit(item_id)
		)
		hb.add_child(buy_btn)

		mouse_entered.connect(func() -> void:
			add_theme_stylebox_override(&"panel", _sb_hover)
			if cfg != null and (get_viewport() == null or not get_viewport().gui_is_dragging()):
				TooltipOverlay.show_item(cfg, null, "Click Buy or Drag to Backpack slot", viewer_class_id)
		)
		mouse_exited.connect(func() -> void:
			add_theme_stylebox_override(&"panel", _sb_normal)
			TooltipOverlay.hide_now()
		)
		buy_btn.mouse_entered.connect(func() -> void:
			add_theme_stylebox_override(&"panel", _sb_hover)
			if cfg != null and (get_viewport() == null or not get_viewport().gui_is_dragging()):
				TooltipOverlay.show_item(cfg, null, "Click Buy or Drag to Backpack slot", viewer_class_id)
		)
		buy_btn.mouse_exited.connect(func() -> void:
			add_theme_stylebox_override(&"panel", _sb_normal)
			TooltipOverlay.hide_now()
		)

	func update_row(p_cfg: ItemConfig, player_gold: int, p_cls: String) -> void:
		cfg = p_cfg
		item_id = p_cfg.item_id if p_cfg != null else ""
		viewer_class_id = p_cls
		if p_cfg == null:
			visible = false
			return
		visible = true
		icon_rect.texture = p_cfg.icon
		icon_rect.visible = p_cfg.icon != null
		name_lbl.text = p_cfg.display_name
		var can_afford: bool = player_gold >= p_cfg.buy_price
		var is_rest: bool = (
			not p_cls.is_empty()
			and p_cfg.is_equippable()
			and not bool(InventoryService.can_class_equip(p_cls, p_cfg).get("ok", false))
		)
		var r_col: Color = ItemConfig.get_rarity_color(p_cfg.rarity)
		name_lbl.add_theme_color_override(&"font_color", Color(r_col.r * 0.70, r_col.g * 0.70, r_col.b * 0.70, 0.85) if is_rest else r_col)
		if is_rest:
			badge_lbl.text = "✕"
			badge_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_DANGER)
			badge_lbl.visible = true
		elif p_cfg.is_bop or p_cfg.bind_type == ItemConfig.BindType.BOP:
			badge_lbl.text = "BoP"
			badge_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_BOP)
			badge_lbl.visible = true
		else:
			badge_lbl.visible = false
		price_lbl.text = "%dg" % p_cfg.buy_price
		price_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if can_afford else UiThemeFactory.COL_DANGER)
		buy_btn.disabled = not can_afford

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if cfg == null or item_id.is_empty():
			return null
		TooltipOverlay.hide_now()
		set_drag_preview(ItemSlotWidget.make_drag_preview(cfg, 1, false))
		return {
			"type": "item_drag",
			"source_container": "vendor_stock",
			"slot_index": -1,
			"slot_key": "",
			"instance_uid": 0,
			"item_id": item_id,
			"quantity": 1,
			"is_bop": cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP,
			"shift_held": false,
		}


## Drop zone over SellHintCard (and entire Vendor panel) accepting Bag items to sell cleanly.
class VendorSellDropZone extends Control:
	signal bag_item_dropped(instance_uid: int)
	signal bag_item_rejected(reason: String)
	signal drop_highlight_changed(state: int) ## 0 = idle, 1 = valid, -1 = invalid

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_NONE

	func _notification(what: int) -> void:
		if DisplayServer.get_name() == "headless":
			return
		if what == NOTIFICATION_DRAG_BEGIN:
			var vp: Viewport = get_viewport()
			var data: Variant = vp.gui_get_drag_data() if vp != null else null
			if data is Dictionary and str((data as Dictionary).get("source_container", "")) == "bag":
				drop_highlight_changed.emit(_eval_bag_drag(data as Dictionary))
		elif what == NOTIFICATION_DRAG_END:
			drop_highlight_changed.emit(0)

	func _eval_bag_drag(d: Dictionary) -> int:
		if str(d.get("source_container", "")) != "bag":
			return 0
		var iid: String = str(d.get("item_id", ""))
		var icfg: ItemConfig = ItemRegistry.get_item(iid) if not iid.is_empty() else null
		if icfg != null and (icfg.is_quest_item or icfg.sell_value <= 0):
			return -1
		return 1

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		if not (data is Dictionary):
			return false
		var st: int = _eval_bag_drag(data as Dictionary)
		if st == -1:
			drop_highlight_changed.emit(-1)
			return false
		if st == 1:
			drop_highlight_changed.emit(1)
			return true
		return false

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		drop_highlight_changed.emit(0)
		if not (data is Dictionary):
			return
		var d: Dictionary = data as Dictionary
		if str(d.get("source_container", "")) != "bag":
			return
		var iid: String = str(d.get("item_id", ""))
		var icfg: ItemConfig = ItemRegistry.get_item(iid) if not iid.is_empty() else null
		if icfg != null and (icfg.is_quest_item or icfg.sell_value <= 0):
			bag_item_rejected.emit("%s cannot be sold." % icfg.display_name)
			return
		var uid: int = int(d.get("instance_uid", 0))
		if uid > 0:
			bag_item_dropped.emit(uid)


var _catalog_ids: Array[String] = []
var _last_inventory: Dictionary = {}
var _last_repair_cost: int = 0
var _viewer_class_id: String = ""
var _stock_row_pool: Array[VendorStockRow] = []
var _row_sb_normal: StyleBoxFlat = null
var _row_sb_hover: StyleBoxFlat = null
var _sell_drop_zone: VendorSellDropZone = null

@onready var _panel: PanelContainer = $Panel
@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _gold_icon: TextureRect = $Panel/VBox/Header/GoldIcon
@onready var _gold_label: Label = $Panel/VBox/Header/GoldLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _repair_button: Button = $Panel/VBox/RepairButton
@onready var _buy_card: PanelContainer = $Panel/VBox/BuyCard
@onready var _buy_scroll: ScrollContainer = $Panel/VBox/BuyCard/BuyVBox/BuyScroll
@onready var _buy_box: VBoxContainer = $Panel/VBox/BuyCard/BuyVBox/BuyScroll/BuyBox
@onready var _sell_hint_card: PanelContainer = $Panel/VBox/SellHintCard
@onready var _sell_header: Label = $Panel/VBox/SellHintCard/SellHintVBox/SellHeader


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_buy_card)
	UiThemeFactory.style_section_card(_sell_hint_card)
	UiThemeFactory.apply_bold_font(_title_label, 14)
	UiThemeFactory.apply_bold_font(_gold_label, 13)
	UiThemeFactory.apply_bold_font(_sell_header, 11)
	_row_sb_normal = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 6, 4)
	_row_sb_hover = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 6, 4)

	if _gold_icon != null:
		_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
		_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _buy_scroll != null:
		_buy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	# Pre-allocate initial stock row pool (grows append-only, zero queue_free() churn).
	_ensure_stock_row_pool(20)

	# Wire Bag -> Vendor sell drop zone across SellHintCard AND BuyCard background!
	if _sell_hint_card != null:
		_sell_drop_zone = VendorSellDropZone.new()
		_sell_drop_zone.name = "SellDropZone"
		_sell_drop_zone.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sell_hint_card.add_child(_sell_drop_zone)
		_sell_drop_zone.bag_item_dropped.connect(func(uid: int) -> void:
			sell_item_requested.emit(uid)
		)
		_sell_drop_zone.bag_item_rejected.connect(func(reason: String) -> void:
			sell_drag_rejected.emit(reason)
		)
		_sell_drop_zone.drop_highlight_changed.connect(_on_sell_highlight_changed)
	if _buy_card != null:
		var buy_sell_catch: VendorSellDropZone = VendorSellDropZone.new()
		buy_sell_catch.name = "BuyCardSellCatch"
		buy_sell_catch.set_anchors_preset(Control.PRESET_FULL_RECT)
		_buy_card.add_child(buy_sell_catch)
		_buy_card.move_child(buy_sell_catch, 0)
		buy_sell_catch.bag_item_dropped.connect(func(uid: int) -> void:
			sell_item_requested.emit(uid)
		)
		buy_sell_catch.bag_item_rejected.connect(func(reason: String) -> void:
			sell_drag_rejected.emit(reason)
		)
		buy_sell_catch.drop_highlight_changed.connect(_on_sell_highlight_changed)

	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_repair_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(_on_close_pressed)
	_repair_button.pressed.connect(_on_repair_pressed)


func _ensure_stock_row_pool(needed: int) -> void:
	while _stock_row_pool.size() < needed:
		var row: VendorStockRow = VendorStockRow.new()
		row.build_ui(_row_sb_normal, _row_sb_hover)
		row.visible = false
		row.buy_clicked.connect(func(iid: String) -> void:
			buy_item_requested.emit(iid, -1)
		)
		_buy_box.add_child(row)
		_stock_row_pool.append(row)


func _on_sell_highlight_changed(state: int) -> void:
	if _sell_hint_card == null:
		return
	if state == 1:
		UiThemeFactory.style_section_card(_sell_hint_card, UiThemeFactory.COL_GOLD, 2)
		_sell_header.text = "Drop Bag Item Here to Sell!"
		_sell_header.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	elif state == -1:
		UiThemeFactory.style_section_card(_sell_hint_card, UiThemeFactory.COL_DANGER, 2)
		_sell_header.text = "Cannot Sell Quest / Non-Sellable Item"
		_sell_header.add_theme_color_override(&"font_color", UiThemeFactory.COL_DANGER)
	else:
		UiThemeFactory.style_section_card(_sell_hint_card)
		_sell_header.text = "Sell Items: Drag Here or R-Click Bag"
		_sell_header.remove_theme_color_override(&"font_color")


func get_panel_global_rect() -> Rect2:
	return _panel.get_global_rect() if (_panel != null and visible) else Rect2()


func open_vendor(vendor_name: String, catalog_ids: Array[String], repair_cost: int) -> void:
	_catalog_ids = catalog_ids.duplicate()
	_last_repair_cost = repair_cost
	if _title_label != null:
		_title_label.text = "%s  [E]" % vendor_name
	visible = true
	_refresh_view()


func set_viewer_class_id(class_id: String) -> void:
	if _viewer_class_id == class_id:
		return
	_viewer_class_id = class_id
	if visible:
		_refresh_view()


func update_inventory(payload: Dictionary, repair_cost: int) -> void:
	_last_inventory = payload
	_last_repair_cost = repair_cost
	if visible:
		_refresh_view()


func close_panel() -> void:
	if visible:
		visible = false
		TooltipOverlay.hide_now()
		closed.emit()


func _refresh_view() -> void:
	if _gold_label == null:
		return

	var gold: int = int(_last_inventory.get("gold", 0))
	_gold_label.text = "%dg" % gold

	if _last_repair_cost > 0:
		_repair_button.text = "Repair All Equipped Gear (%dg)" % _last_repair_cost
		_repair_button.disabled = gold < _last_repair_cost
		_repair_button.modulate = UiThemeFactory.COL_AMBER if gold >= _last_repair_cost else Color.WHITE
	else:
		_repair_button.text = "All Equipped Gear at 100% Durability"
		_repair_button.disabled = true
		_repair_button.modulate = Color.WHITE

	_ensure_stock_row_pool(_catalog_ids.size())
	var row_idx: int = 0
	for item_id: String in _catalog_ids:
		var cfg: ItemConfig = ItemRegistry.get_item(item_id)
		if cfg == null:
			continue
		_stock_row_pool[row_idx].update_row(cfg, gold, _viewer_class_id)
		row_idx += 1
	for i: int in range(row_idx, _stock_row_pool.size()):
		_stock_row_pool[i].visible = false


func _on_repair_pressed() -> void:
	_repair_button.release_focus()
	repair_all_requested.emit()


func _on_close_pressed() -> void:
	_close_button.release_focus()
	close_panel()
