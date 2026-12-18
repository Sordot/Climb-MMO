class_name VendorPanel
extends CanvasLayer
## Client-only Sanctuary Quartermaster Repair & Buy UI panel (Slice 0.8b streamlined).
## Pairs cleanly side-by-side with the auto-docked 4x4 Backpack Grid (VENDOR_SELL mode)
## so players right-click directly in their bag to sell without duplicate lists.

signal repair_all_requested()
signal buy_item_requested(item_id: String)
signal sell_item_requested(instance_uid: int)
signal closed()

var _catalog_ids: Array[String] = []
var _last_inventory: Dictionary = {}
var _last_repair_cost: int = 0
var _viewer_class_id: String = ""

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
	if _gold_icon != null:
		_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
		_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _buy_scroll != null:
		_buy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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

	for child: Node in _buy_box.get_children():
		child.queue_free()

	for item_id: String in _catalog_ids:
		var cfg: ItemConfig = ItemRegistry.get_item(item_id)
		if cfg == null:
			continue
		var cap_id: String = item_id
		var is_rest: bool = (
			not _viewer_class_id.is_empty()
			and cfg.is_equippable()
			and not bool(InventoryService.can_class_equip(_viewer_class_id, cfg).get("ok", false))
		)
		var row: PanelContainer = UiThemeFactory.create_item_row(
			cfg,
			null,
			"",
			"Buy",
			gold < cfg.buy_price,
			func() -> void: buy_item_requested.emit(cap_id),
			"%dg" % cfg.buy_price,
			UiThemeFactory.COL_GOLD if gold >= cfg.buy_price else UiThemeFactory.COL_DANGER,
			is_rest,
			_viewer_class_id
		)
		_buy_box.add_child(row)


func _on_repair_pressed() -> void:
	_repair_button.release_focus()
	repair_all_requested.emit()


func _on_close_pressed() -> void:
	_close_button.release_focus()
	close_panel()
