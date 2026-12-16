class_name TradePanel
extends CanvasLayer
## Server-authoritative two-sided Player-to-Player Trade UI (Slice 0.6c).
## Enforces two-step Lock Offer -> Confirm Trade and displays hover tooltips on all bag/offer items.

signal set_offer_item_requested(instance_uid: int, quantity: int)
signal set_offer_gold_requested(amount: int)
signal toggle_lock_requested()
signal confirm_trade_requested()
signal cancel_trade_requested()

var _session_payload: Dictionary = {}
var _inventory_payload: Dictionary = {}

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var _my_status_label: Label = $Panel/VBox/Columns/MyCol/MyStatusLabel
@onready var _my_offers_box: VBoxContainer = $Panel/VBox/Columns/MyCol/MyOffersScroll/MyOffersBox
@onready var _my_gold_label: Label = $Panel/VBox/Columns/MyCol/MyGoldLabel
@onready var _gold_input: LineEdit = $Panel/VBox/Columns/MyCol/GoldRow/GoldInput
@onready var _set_gold_btn: Button = $Panel/VBox/Columns/MyCol/GoldRow/SetGoldButton
@onready var _partner_header: Label = $Panel/VBox/Columns/PartnerCol/PartnerHeader
@onready var _partner_status_label: Label = $Panel/VBox/Columns/PartnerCol/PartnerStatusLabel
@onready var _partner_offers_box: VBoxContainer = $Panel/VBox/Columns/PartnerCol/PartnerOffersScroll/PartnerOffersBox
@onready var _partner_gold_label: Label = $Panel/VBox/Columns/PartnerCol/PartnerGoldLabel
@onready var _bag_header: Label = $Panel/VBox/BagHeader
@onready var _bag_box: VBoxContainer = $Panel/VBox/BagScroll/BagBox
@onready var _lock_btn: Button = $Panel/VBox/Footer/LockButton
@onready var _confirm_btn: Button = $Panel/VBox/Footer/ConfirmButton
@onready var _cancel_btn: Button = $Panel/VBox/Footer/CancelButton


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
	for btn: Button in [_close_btn, _set_gold_btn, _lock_btn, _confirm_btn, _cancel_btn]:
		btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(_on_cancel_pressed)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	_set_gold_btn.pressed.connect(_on_set_gold_pressed)
	_gold_input.text_submitted.connect(func(_t: String) -> void: _on_set_gold_pressed())
	_lock_btn.pressed.connect(func() -> void:
		_lock_btn.release_focus()
		toggle_lock_requested.emit()
	)
	_confirm_btn.pressed.connect(func() -> void:
		_confirm_btn.release_focus()
		confirm_trade_requested.emit()
	)


func update_inventory(payload: Dictionary) -> void:
	_inventory_payload = payload
	if visible:
		_refresh()


func update_trade_session(payload: Dictionary) -> void:
	_session_payload = payload
	visible = true
	_refresh()


func close_trade_ui() -> void:
	_session_payload.clear()
	visible = false
	TooltipOverlay.hide_now()


func _refresh() -> void:
	TooltipOverlay.hide_now()
	if _title_label == null or _session_payload.is_empty():
		return

	var partner_id: int = int(_session_payload.get("partner_peer_id", 0))
	var my_gold_offer: int = int(_session_payload.get("my_gold", 0))
	var partner_gold_offer: int = int(_session_payload.get("partner_gold", 0))
	var my_locked: bool = bool(_session_payload.get("my_locked", false))
	var partner_locked: bool = bool(_session_payload.get("partner_locked", false))
	var my_confirmed: bool = bool(_session_payload.get("my_confirmed", false))
	var partner_confirmed: bool = bool(_session_payload.get("partner_confirmed", false))
	var my_offers: Array = _session_payload.get("my_offers", []) as Array
	var partner_offers: Array = _session_payload.get("partner_offers", []) as Array

	_title_label.text = "Trading with Player P%d" % partner_id
	_partner_header.text = "P%d's Offer:" % partner_id

	_my_status_label.text = "Status: %s" % ("CONFIRMED" if my_confirmed else ("LOCKED" if my_locked else "Editing"))
	_my_status_label.modulate = Color(0.42, 0.98, 0.62, 1.0) if my_confirmed else (Color(0.98, 0.86, 0.35, 1.0) if my_locked else Color(0.78, 0.82, 0.90, 1.0))

	_partner_status_label.text = "Status: %s" % ("CONFIRMED" if partner_confirmed else ("LOCKED" if partner_locked else "Editing"))
	_partner_status_label.modulate = Color(0.42, 0.98, 0.62, 1.0) if partner_confirmed else (Color(0.98, 0.86, 0.35, 1.0) if partner_locked else Color(0.78, 0.82, 0.90, 1.0))

	var bag_gold: int = int(_inventory_payload.get("gold", 0))
	_my_gold_label.text = "Offered Gold: %dg  (Bag: %dg)" % [my_gold_offer, bag_gold]
	_partner_gold_label.text = "Partner Gold: %dg" % partner_gold_offer

	_lock_btn.text = "Unlock Offer" if my_locked else "1. Lock Offer"
	_confirm_btn.disabled = not (my_locked and partner_locked) or my_confirmed
	_confirm_btn.text = "Waiting for Partner..." if my_confirmed else "2. Confirm Trade"

	# Build map of currently offered uids so bag rows show [Offered]
	var offered_uids: Dictionary = {}
	for o_val: Variant in my_offers:
		var od: Dictionary = o_val as Dictionary
		offered_uids[int(od.get("uid", 0))] = int(od.get("quantity", 1))

	_populate_offer_list(_my_offers_box, my_offers, true)
	_populate_offer_list(_partner_offers_box, partner_offers, false)

	for child: Node in _bag_box.get_children():
		child.queue_free()

	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	_bag_header.text = "Your Bag (%d items) — Click Offer to add (BoP items cannot be traded):" % bag_arr.size()
	if bag_arr.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(Bag is empty)"
		empty_lbl.modulate = Color(0.58, 0.62, 0.68, 1.0)
		empty_lbl.add_theme_font_size_override(&"font_size", 11)
		_bag_box.add_child(empty_lbl)
		return

	for item_val: Variant in bag_arr:
		var inst: ItemInstance = ItemInstance.from_dict(item_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 11)
		var is_bop: bool = cfg != null and (cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP)
		var qty_str: String = " x%d" % inst.quantity if inst.quantity > 1 else ""
		var bop_str: String = " [Bind on Pickup]" if is_bop else ""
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
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override(&"font_size", 10)
		var uid_cap: int = inst.instance_uid
		var qty_cap: int = inst.quantity
		if offered_uids.has(uid_cap):
			btn.text = "Remove"
			btn.pressed.connect(func() -> void:
				btn.release_focus()
				set_offer_item_requested.emit(uid_cap, 0)
			)
		else:
			btn.text = "Offer (BoP)" if is_bop else "Offer"
			btn.pressed.connect(func() -> void:
				btn.release_focus()
				set_offer_item_requested.emit(uid_cap, qty_cap)
			)
		row.add_child(btn)
		_bag_box.add_child(row)


func _populate_offer_list(container: VBoxContainer, offers: Array, removable: bool) -> void:
	for child: Node in container.get_children():
		child.queue_free()
	if offers.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(No items offered)"
		empty_lbl.modulate = Color(0.56, 0.60, 0.66, 1.0)
		empty_lbl.add_theme_font_size_override(&"font_size", 11)
		container.add_child(empty_lbl)
		return
	for o_val: Variant in offers:
		var inst: ItemInstance = ItemInstance.from_dict(o_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var row: HBoxContainer = HBoxContainer.new()
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 11)
		var qty_str: String = " x%d" % inst.quantity if inst.quantity > 1 else ""
		lbl.text = "%s%s" % [cfg.display_name if cfg != null else inst.item_id, qty_str]
		if cfg != null:
			lbl.modulate = ItemConfig.get_rarity_color(cfg.rarity)
			lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			var cap_cfg: ItemConfig = cfg
			var cap_inst: ItemInstance = inst
			lbl.mouse_entered.connect(func() -> void: TooltipOverlay.show_item(cap_cfg, cap_inst))
			lbl.mouse_exited.connect(TooltipOverlay.hide_now)
		row.add_child(lbl)
		if removable:
			var rm_btn: Button = Button.new()
			rm_btn.text = "X"
			rm_btn.focus_mode = Control.FOCUS_NONE
			rm_btn.add_theme_font_size_override(&"font_size", 10)
			var uid_cap: int = inst.instance_uid
			rm_btn.pressed.connect(func() -> void:
				rm_btn.release_focus()
				set_offer_item_requested.emit(uid_cap, 0)
			)
			row.add_child(rm_btn)
		container.add_child(row)


func _on_set_gold_pressed() -> void:
	_set_gold_btn.release_focus()
	if _gold_input.has_focus():
		_gold_input.release_focus()
	var amount: int = maxi(0, _gold_input.text.strip_edges().to_int())
	set_offer_gold_requested.emit(amount)


func _on_cancel_pressed() -> void:
	_close_btn.release_focus()
	_cancel_btn.release_focus()
	cancel_trade_requested.emit()
