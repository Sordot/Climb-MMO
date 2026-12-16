class_name VendorPanel
extends CanvasLayer
## Client-only Sanctuary Quartermaster Repair & Trade UI panel.
## Opened via [E] at VendorNpc; closed via Esc, X, or walking out of range.

signal repair_all_requested()
signal buy_item_requested(item_id: String)
signal sell_item_requested(instance_uid: int)
signal closed()

var _catalog_ids: Array[String] = []
var _last_inventory: Dictionary = {}
var _last_repair_cost: int = 0

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _gold_label: Label = $Panel/VBox/Header/GoldLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _repair_button: Button = $Panel/VBox/RepairButton
@onready var _buy_box: VBoxContainer = $Panel/VBox/BuyBox
@onready var _sell_box: VBoxContainer = $Panel/VBox/SellScroll/SellBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_repair_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(_on_close_pressed)
	_repair_button.pressed.connect(_on_repair_pressed)


func open_vendor(vendor_name: String, catalog_ids: Array[String], repair_cost: int) -> void:
	_catalog_ids = catalog_ids.duplicate()
	_last_repair_cost = repair_cost
	if _title_label != null:
		_title_label.text = "%s — Repair & Trade" % vendor_name
	visible = true
	_refresh_view()


func update_inventory(payload: Dictionary, repair_cost: int) -> void:
	_last_inventory = payload
	_last_repair_cost = repair_cost
	if visible:
		_refresh_view()


func close_panel() -> void:
	if visible:
		visible = false
		closed.emit()


func _refresh_view() -> void:
	TooltipOverlay.hide_now()
	if _gold_label == null:
		return

	var gold: int = int(_last_inventory.get("gold", 0))
	_gold_label.text = "Gold: %dg" % gold

	if _last_repair_cost > 0:
		_repair_button.text = "Repair All Equipped Gear (%dg)" % _last_repair_cost
		_repair_button.disabled = gold < _last_repair_cost
	else:
		_repair_button.text = "All Equipped Gear at 100% Durability"
		_repair_button.disabled = true

	for child: Node in _buy_box.get_children():
		child.queue_free()

	for item_id: String in _catalog_ids:
		var cfg: ItemConfig = ItemRegistry.get_item(item_id)
		if cfg == null:
			continue
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 12)
		lbl.text = "%s — %dg" % [cfg.display_name, cfg.buy_price]
		lbl.modulate = ItemConfig.get_rarity_color(cfg.rarity)
		lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		var cap_buy_cfg: ItemConfig = cfg
		lbl.mouse_entered.connect(func() -> void: TooltipOverlay.show_item(cap_buy_cfg, null))
		lbl.mouse_exited.connect(TooltipOverlay.hide_now)

		var btn: Button = Button.new()
		btn.text = "Buy"
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = gold < cfg.buy_price
		btn.add_theme_font_size_override(&"font_size", 11)
		var captured_id: String = item_id
		btn.pressed.connect(func() -> void:
			btn.release_focus()
			buy_item_requested.emit(captured_id)
		)
		row.add_child(lbl)
		row.add_child(btn)
		_buy_box.add_child(row)

	for child: Node in _sell_box.get_children():
		child.queue_free()

	var bag_arr: Array = _last_inventory.get("bag", []) as Array
	if bag_arr.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(No bag items to sell)"
		empty_lbl.modulate = Color(0.55, 0.58, 0.64, 1.0)
		empty_lbl.add_theme_font_size_override(&"font_size", 12)
		_sell_box.add_child(empty_lbl)
		return

	for item_val: Variant in bag_arr:
		var inst: ItemInstance = ItemInstance.from_dict(item_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 12)

		var qty_str: String = " x%d" % inst.quantity if inst.quantity > 1 else ""
		var sell_val: int = cfg.sell_value if cfg != null else 1
		var item_name: String = cfg.display_name if cfg != null else inst.item_id
		lbl.text = "%s%s (+%dg)" % [item_name, qty_str, sell_val]
		if cfg != null:
			lbl.modulate = ItemConfig.get_rarity_color(cfg.rarity)
			lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			var cap_sell_cfg: ItemConfig = cfg
			var cap_sell_inst: ItemInstance = inst
			lbl.mouse_entered.connect(func() -> void: TooltipOverlay.show_item(cap_sell_cfg, cap_sell_inst))
			lbl.mouse_exited.connect(TooltipOverlay.hide_now)

		var btn: Button = Button.new()
		btn.text = "Sell 1"
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override(&"font_size", 11)
		var uid_cap: int = inst.instance_uid
		btn.pressed.connect(func() -> void:
			btn.release_focus()
			sell_item_requested.emit(uid_cap)
		)
		row.add_child(lbl)
		row.add_child(btn)
		_sell_box.add_child(row)


func _on_repair_pressed() -> void:
	_repair_button.release_focus()
	repair_all_requested.emit()


func _on_close_pressed() -> void:
	_close_button.release_focus()
	close_panel()
