class_name InventoryPanel
extends CanvasLayer
## Client-only Bag & Modular Equipment UI panel (Slice 0.6d polished layout).
## Zero horizontal scroll; full stat breakdowns & durability numbers live cleanly in TooltipOverlay.

signal equip_requested(instance_uid: int)
signal unequip_requested(slot_key: String)
signal use_potion_requested(instance_uid: int)
signal closed()

var _last_payload: Dictionary = {}

@onready var _gold_label: Label = $Panel/VBox/Header/GoldLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _equip_card: PanelContainer = $Panel/VBox/EquipCard
@onready var _equip_box: VBoxContainer = $Panel/VBox/EquipCard/EquipVBox/EquipBox
@onready var _bag_card: PanelContainer = $Panel/VBox/BagCard
@onready var _bag_header: Label = $Panel/VBox/BagCard/BagVBox/BagHeader
@onready var _bag_scroll: ScrollContainer = $Panel/VBox/BagCard/BagVBox/BagScroll
@onready var _bag_box: VBoxContainer = $Panel/VBox/BagCard/BagVBox/BagScroll/BagBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_equip_card)
	UiThemeFactory.style_section_card(_bag_card)
	if _bag_scroll != null:
		_bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(_on_close_pressed)


func update_inventory(payload: Dictionary) -> void:
	_last_payload = payload
	TooltipOverlay.hide_now()
	if _gold_label == null:
		return

	var gold: int = int(payload.get("gold", 0))
	var bag_cap: int = int(payload.get("bag_capacity", 16))
	var bag_arr: Array = payload.get("bag", []) as Array
	var eq_dict: Dictionary = payload.get("equipped", {}) as Dictionary

	_gold_label.text = "%dg" % gold
	_bag_header.text = "Bag (%d / %d)  ·  Hover for stats" % [bag_arr.size(), bag_cap]

	for child: Node in _equip_box.get_children():
		child.queue_free()

	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		if eq_dict.has(slot_key):
			var inst: ItemInstance = ItemInstance.from_dict(eq_dict[slot_key] as Dictionary)
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			var cap_slot: String = slot_key
			var row: PanelContainer = UiThemeFactory.create_item_row(
				cfg,
				inst,
				slot_key.capitalize(),
				"Unequip",
				false,
				func() -> void: unequip_requested.emit(cap_slot)
			)
			_equip_box.add_child(row)
		else:
			var empty_row: PanelContainer = UiThemeFactory.create_item_row(null, null, slot_key.capitalize(), "", false, Callable(), "", UiThemeFactory.COL_GOLD, true)
			_equip_box.add_child(empty_row)

	for child: Node in _bag_box.get_children():
		child.queue_free()

	if bag_arr.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(Bag is empty)"
		empty_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
		empty_lbl.add_theme_font_size_override(&"font_size", 11)
		_bag_box.add_child(empty_lbl)
		return

	for item_val: Variant in bag_arr:
		var inst: ItemInstance = ItemInstance.from_dict(item_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var action_txt: String = ""
		var action_cb: Callable = Callable()
		var uid_cap: int = inst.instance_uid
		if cfg != null and cfg.is_equippable():
			action_txt = "Equip"
			action_cb = func() -> void: equip_requested.emit(uid_cap)
		elif cfg != null and cfg.item_type == ItemConfig.ItemType.CONSUMABLE and cfg.heal_amount > 0.0:
			action_txt = "Use"
			action_cb = func() -> void: use_potion_requested.emit(uid_cap)

		var row: PanelContainer = UiThemeFactory.create_item_row(cfg, inst, "", action_txt, false, action_cb)
		_bag_box.add_child(row)


func _on_close_pressed() -> void:
	_close_button.release_focus()
	visible = false
	closed.emit()
