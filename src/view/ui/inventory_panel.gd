class_name InventoryPanel
extends CanvasLayer
## Client-only Bag & Modular Equipment UI panel (toggled via I or HUD button; closed via Esc).

signal equip_requested(instance_uid: int)
signal unequip_requested(slot_key: String)
signal use_potion_requested(instance_uid: int)
signal closed()

var _last_payload: Dictionary = {}

@onready var _gold_label: Label = $Panel/VBox/Header/GoldLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _equip_box: VBoxContainer = $Panel/VBox/EquipBox
@onready var _bag_header: Label = $Panel/VBox/BagHeader
@onready var _bag_box: VBoxContainer = $Panel/VBox/BagScroll/BagBox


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

	_gold_label.text = "Gold: %dg" % gold
	_bag_header.text = "Bag (%d / %d) — Click gear to Equip, Potion to Drink:" % [bag_arr.size(), bag_cap]

	for child: Node in _equip_box.get_children():
		child.queue_free()

	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 12)

		if eq_dict.has(slot_key):
			var inst: ItemInstance = ItemInstance.from_dict(eq_dict[slot_key] as Dictionary)
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			if cfg != null:
				var broken_tag: String = " [BROKEN!]" if (cfg.max_durability > 0 and inst.durability <= 0) else ""
				var bop_tag: String = " [Bind on Pickup]" if (cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP) else ""
				var dur_text: String = " (%d/%d)" % [inst.durability, cfg.max_durability] if cfg.max_durability > 0 else ""
				lbl.text = "%s: %s%s%s%s" % [slot_key.capitalize(), cfg.display_name, bop_tag, dur_text, broken_tag]
				lbl.modulate = Color(1.0, 0.35, 0.35, 1.0) if not broken_tag.is_empty() else ItemConfig.get_rarity_color(cfg.rarity)
				lbl.mouse_filter = Control.MOUSE_FILTER_PASS
				var cap_cfg: ItemConfig = cfg
				var cap_inst: ItemInstance = inst
				lbl.mouse_entered.connect(func() -> void: TooltipOverlay.show_item(cap_cfg, cap_inst))
				lbl.mouse_exited.connect(TooltipOverlay.hide_now)
			else:
				lbl.text = "%s: %s" % [slot_key.capitalize(), inst.item_id]

			var btn: Button = Button.new()
			btn.text = "Unequip"
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_font_size_override(&"font_size", 11)
			var captured_slot: String = slot_key
			btn.pressed.connect(func() -> void:
				btn.release_focus()
				unequip_requested.emit(captured_slot)
			)
			row.add_child(lbl)
			row.add_child(btn)
		else:
			lbl.text = "%s: (Empty)" % slot_key.capitalize()
			lbl.modulate = Color(0.55, 0.58, 0.64, 1.0)
			row.add_child(lbl)

		_equip_box.add_child(row)

	for child: Node in _bag_box.get_children():
		child.queue_free()

	if bag_arr.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(Bag is empty)"
		empty_lbl.modulate = Color(0.55, 0.58, 0.64, 1.0)
		empty_lbl.add_theme_font_size_override(&"font_size", 12)
		_bag_box.add_child(empty_lbl)
		return

	for item_val: Variant in bag_arr:
		var inst: ItemInstance = ItemInstance.from_dict(item_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 12)

		if cfg != null:
			var qty_str: String = " x%d" % inst.quantity if inst.quantity > 1 else ""
			var bop_tag: String = " [Bind on Pickup]" if (cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP) else ""
			var stats_str: String = _format_item_summary(cfg, inst)
			lbl.text = "%s%s%s  %s" % [cfg.display_name, qty_str, bop_tag, stats_str]
			lbl.modulate = ItemConfig.get_rarity_color(cfg.rarity)
			lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			var cap_cfg2: ItemConfig = cfg
			var cap_inst2: ItemInstance = inst
			lbl.mouse_entered.connect(func() -> void: TooltipOverlay.show_item(cap_cfg2, cap_inst2))
			lbl.mouse_exited.connect(TooltipOverlay.hide_now)
		else:
			lbl.text = inst.item_id

		row.add_child(lbl)

		if cfg != null and cfg.is_equippable():
			var eq_btn: Button = Button.new()
			eq_btn.text = "Equip"
			eq_btn.focus_mode = Control.FOCUS_NONE
			eq_btn.add_theme_font_size_override(&"font_size", 11)
			var uid_cap: int = inst.instance_uid
			eq_btn.pressed.connect(func() -> void:
				eq_btn.release_focus()
				equip_requested.emit(uid_cap)
			)
			row.add_child(eq_btn)
		elif cfg != null and cfg.item_type == ItemConfig.ItemType.CONSUMABLE and cfg.heal_amount > 0.0:
			var use_btn: Button = Button.new()
			use_btn.text = "Drink"
			use_btn.focus_mode = Control.FOCUS_NONE
			use_btn.add_theme_font_size_override(&"font_size", 11)
			var uid_cap: int = inst.instance_uid
			use_btn.pressed.connect(func() -> void:
				use_btn.release_focus()
				use_potion_requested.emit(uid_cap)
			)
			row.add_child(use_btn)

		_bag_box.add_child(row)


func _format_item_summary(cfg: ItemConfig, inst: ItemInstance) -> String:
	var parts: Array[String] = []
	if cfg.bonus_damage > 0.0:
		parts.append("+%d DMG" % int(cfg.bonus_damage))
	if cfg.bonus_hp > 0.0:
		parts.append("+%d HP" % int(cfg.bonus_hp))
	if cfg.bonus_defense > 0.0:
		parts.append("+%d DEF" % int(cfg.bonus_defense))
	if cfg.heal_amount > 0.0:
		parts.append("+%d HP" % int(cfg.heal_amount))
	if cfg.max_durability > 0:
		parts.append("[%d/%d]" % [inst.durability, cfg.max_durability])
	if parts.is_empty():
		parts.append("(%dg)" % cfg.sell_value)
	return " ".join(parts)


func _on_close_pressed() -> void:
	_close_button.release_focus()
	visible = false
	closed.emit()
