class_name BankPanel
extends CanvasLayer
## Client-only Sanctuary Vault / Personal Stash UI (Slice 0.6c).
## 24-slot personal bank + Gold storage; explicitly allows depositing [Bind on Pickup] gear.

signal deposit_item_requested(instance_uid: int)
signal withdraw_item_requested(instance_uid: int)
signal deposit_gold_requested(amount: int)
signal withdraw_gold_requested(amount: int)
signal closed()

var _inventory_payload: Dictionary = {}
var _bank_payload: Dictionary = {}

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var _gold_summary_label: Label = $Panel/VBox/GoldRow/GoldSummaryLabel
@onready var _gold_input: LineEdit = $Panel/VBox/GoldRow/GoldInput
@onready var _dep_gold_btn: Button = $Panel/VBox/GoldRow/DepositGoldButton
@onready var _wd_gold_btn: Button = $Panel/VBox/GoldRow/WithdrawGoldButton
@onready var _bag_header: Label = $Panel/VBox/Columns/BagCol/BagHeader
@onready var _bag_box: VBoxContainer = $Panel/VBox/Columns/BagCol/BagScroll/BagBox
@onready var _bank_header: Label = $Panel/VBox/Columns/BankCol/BankHeader
@onready var _bank_box: VBoxContainer = $Panel/VBox/Columns/BankCol/BankScroll/BankBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
			if _gold_input != null and _gold_input.has_focus():
				_gold_input.release_focus()
	)
	for btn: Button in [_close_btn, _dep_gold_btn, _wd_gold_btn]:
		btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(_on_close_pressed)
	_dep_gold_btn.pressed.connect(func() -> void:
		_dep_gold_btn.release_focus()
		if _gold_input.has_focus():
			_gold_input.release_focus()
		var amt: int = maxi(0, _gold_input.text.strip_edges().to_int())
		if amt > 0:
			deposit_gold_requested.emit(amt)
	)
	_wd_gold_btn.pressed.connect(func() -> void:
		_wd_gold_btn.release_focus()
		if _gold_input.has_focus():
			_gold_input.release_focus()
		var amt: int = maxi(0, _gold_input.text.strip_edges().to_int())
		if amt > 0:
			withdraw_gold_requested.emit(amt)
	)


func open_bank(bank_name: String, bank_payload: Dictionary) -> void:
	_bank_payload = bank_payload
	if _title_label != null:
		_title_label.text = "%s — Personal Vault (BoP Allowed)" % bank_name
	visible = true
	_refresh()


func update_bank(bank_payload: Dictionary) -> void:
	_bank_payload = bank_payload
	if visible:
		_refresh()


func update_inventory(inv_payload: Dictionary) -> void:
	_inventory_payload = inv_payload
	if visible:
		_refresh()


func close_panel() -> void:
	if visible:
		visible = false
		TooltipOverlay.hide_now()
		closed.emit()


func _refresh() -> void:
	TooltipOverlay.hide_now()
	if _gold_summary_label == null:
		return

	var bag_gold: int = int(_inventory_payload.get("gold", 0))
	var bank_gold: int = int(_bank_payload.get("bank_gold", 0))
	_gold_summary_label.text = "Bag: %dg  |  Vault: %dg" % [bag_gold, bank_gold]

	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var bag_cap: int = int(_inventory_payload.get("bag_capacity", 16))
	_bag_header.text = "Your Bag (%d / %d) — Deposit:" % [bag_arr.size(), bag_cap]

	var bank_arr: Array = _bank_payload.get("bank_items", []) as Array
	var bank_cap: int = int(_bank_payload.get("bank_capacity", 24))
	_bank_header.text = "Sanctuary Vault (%d / %d) — Withdraw:" % [bank_arr.size(), bank_cap]

	_populate_list(_bag_box, bag_arr, "Deposit", true)
	_populate_list(_bank_box, bank_arr, "Withdraw", false)


func _populate_list(container: VBoxContainer, items: Array, btn_text: String, is_deposit: bool) -> void:
	for child: Node in container.get_children():
		child.queue_free()
	if items.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(Empty)"
		empty_lbl.modulate = Color(0.56, 0.60, 0.66, 1.0)
		empty_lbl.add_theme_font_size_override(&"font_size", 11)
		container.add_child(empty_lbl)
		return

	for item_val: Variant in items:
		var inst: ItemInstance = ItemInstance.from_dict(item_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 11)
		var qty_str: String = " x%d" % inst.quantity if inst.quantity > 1 else ""
		var bop_str: String = " [BoP]" if (cfg != null and (cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP)) else ""
		lbl.text = "%s%s%s" % [cfg.display_name if cfg != null else inst.item_id, qty_str, bop_str]
		if cfg != null:
			lbl.modulate = ItemConfig.get_rarity_color(cfg.rarity)
			lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			var cap_cfg: ItemConfig = cfg
			var cap_inst: ItemInstance = inst
			lbl.mouse_entered.connect(func() -> void: TooltipOverlay.show_item(cap_cfg, cap_inst))
			lbl.mouse_exited.connect(TooltipOverlay.hide_now)
		row.add_child(lbl)

		var btn: Button = Button.new()
		btn.text = btn_text
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override(&"font_size", 10)
		var uid_cap: int = inst.instance_uid
		btn.pressed.connect(func() -> void:
			btn.release_focus()
			if is_deposit:
				deposit_item_requested.emit(uid_cap)
			else:
				withdraw_item_requested.emit(uid_cap)
		)
		row.add_child(btn)
		container.add_child(row)


func _on_close_pressed() -> void:
	_close_btn.release_focus()
	close_panel()
