class_name TradePanel
extends CanvasLayer
## Server-authoritative two-sided Player-to-Player Trade UI (Slice 0.6d polished).
## Features a dim MOUSE_FILTER_STOP backdrop, >= 0.96 opacity modal, distinct Editing/Locked/Confirmed
## column borders & banners, zero horizontal scroll, and dimmed disabled [BoP] rows with row-wide tooltips.

signal set_offer_item_requested(instance_uid: int, quantity: int)
signal set_offer_gold_requested(amount: int)
signal toggle_lock_requested()
signal confirm_trade_requested()
signal cancel_trade_requested()

var _session_payload: Dictionary = {}
var _inventory_payload: Dictionary = {}

@onready var _title_label: Label = $Center/Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Center/Panel/VBox/Header/CloseButton
@onready var _my_card: PanelContainer = $Center/Panel/VBox/Columns/MyCard
@onready var _my_status_label: Label = $Center/Panel/VBox/Columns/MyCard/MyCol/MyHeaderRow/MyStatusLabel
@onready var _my_offers_scroll: ScrollContainer = $Center/Panel/VBox/Columns/MyCard/MyCol/MyOffersScroll
@onready var _my_offers_box: VBoxContainer = $Center/Panel/VBox/Columns/MyCard/MyCol/MyOffersScroll/MyOffersBox
@onready var _my_gold_label: Label = $Center/Panel/VBox/Columns/MyCard/MyCol/MyGoldLabel
@onready var _gold_input: LineEdit = $Center/Panel/VBox/Columns/MyCard/MyCol/GoldRow/GoldInput
@onready var _set_gold_btn: Button = $Center/Panel/VBox/Columns/MyCard/MyCol/GoldRow/SetGoldButton
@onready var _partner_card: PanelContainer = $Center/Panel/VBox/Columns/PartnerCard
@onready var _partner_header: Label = $Center/Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerHeaderRow/PartnerHeader
@onready var _partner_status_label: Label = $Center/Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerHeaderRow/PartnerStatusLabel
@onready var _partner_offers_scroll: ScrollContainer = $Center/Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerOffersScroll
@onready var _partner_offers_box: VBoxContainer = $Center/Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerOffersScroll/PartnerOffersBox
@onready var _partner_gold_label: Label = $Center/Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerGoldLabel
@onready var _bag_card: PanelContainer = $Center/Panel/VBox/BagCard
@onready var _bag_header: Label = $Center/Panel/VBox/BagCard/BagVBox/BagHeader
@onready var _bag_scroll: ScrollContainer = $Center/Panel/VBox/BagCard/BagVBox/BagScroll
@onready var _bag_box: VBoxContainer = $Center/Panel/VBox/BagCard/BagVBox/BagScroll/BagBox
@onready var _lock_btn: Button = $Center/Panel/VBox/Footer/LockButton
@onready var _confirm_btn: Button = $Center/Panel/VBox/Footer/ConfirmButton
@onready var _cancel_btn: Button = $Center/Panel/VBox/Footer/CancelButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_bag_card)
	for sc: ScrollContainer in [_my_offers_scroll, _partner_offers_scroll, _bag_scroll]:
		if sc != null:
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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


func _style_trade_side(card: PanelContainer, status_lbl: Label, locked: bool, confirmed: bool) -> void:
	if confirmed:
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_EMERALD, 2)
		status_lbl.text = "CONFIRMED"
		status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		status_lbl.add_theme_stylebox_override(&"normal", UiThemeFactory.make_box(Color(0.14, 0.42, 0.24, 0.55), UiThemeFactory.COL_EMERALD, 1, 3, 6, 1))
	elif locked:
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_AMBER, 2)
		status_lbl.text = "LOCKED"
		status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_AMBER)
		status_lbl.add_theme_stylebox_override(&"normal", UiThemeFactory.make_box(Color(0.45, 0.32, 0.08, 0.55), UiThemeFactory.COL_AMBER, 1, 3, 6, 1))
	else:
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_SECTION_BORDER, 1)
		status_lbl.text = "EDITING"
		status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		status_lbl.add_theme_stylebox_override(&"normal", UiThemeFactory.make_box(Color(0.14, 0.17, 0.24, 0.60), UiThemeFactory.COL_SECTION_BORDER, 1, 3, 6, 1))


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

	_title_label.text = "Trade with Player P%d" % partner_id
	_partner_header.text = "P%d's Offer" % partner_id

	_style_trade_side(_my_card, _my_status_label, my_locked, my_confirmed)
	_style_trade_side(_partner_card, _partner_status_label, partner_locked, partner_confirmed)

	var bag_gold: int = int(_inventory_payload.get("gold", 0))
	_my_gold_label.text = "Offered Gold: %dg  (Bag: %dg)" % [my_gold_offer, bag_gold]
	_partner_gold_label.text = "Partner Gold: %dg" % partner_gold_offer

	_lock_btn.text = "Unlock Offer" if my_locked else "1. Lock Offer"
	_lock_btn.modulate = UiThemeFactory.COL_AMBER if my_locked else Color.WHITE
	_confirm_btn.disabled = not (my_locked and partner_locked) or my_confirmed
	_confirm_btn.text = "Waiting for Partner..." if my_confirmed else "2. Confirm Trade"
	_confirm_btn.modulate = UiThemeFactory.COL_EMERALD if (my_locked and partner_locked and not my_confirmed) else Color.WHITE

	var offered_uids: Dictionary = {}
	for o_val: Variant in my_offers:
		var od: Dictionary = o_val as Dictionary
		offered_uids[int(od.get("uid", 0))] = int(od.get("quantity", 1))

	_populate_offer_list(_my_offers_box, my_offers, true)
	_populate_offer_list(_partner_offers_box, partner_offers, false)

	for child: Node in _bag_box.get_children():
		child.queue_free()

	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	_bag_header.text = "Your Bag (%d items)  ·  [BoP] items are untradeable" % bag_arr.size()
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
		var is_bop: bool = cfg != null and (cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP)
		var uid_cap: int = inst.instance_uid
		var qty_cap: int = inst.quantity
		var row: PanelContainer = null
		if offered_uids.has(uid_cap):
			row = UiThemeFactory.create_item_row(
				cfg,
				inst,
				"",
				"Remove",
				false,
				func() -> void: set_offer_item_requested.emit(uid_cap, 0)
			)
		elif is_bop:
			row = UiThemeFactory.create_item_row(
				cfg,
				inst,
				"",
				"Offer",
				true,
				Callable(),
				"",
				UiThemeFactory.COL_BOP,
				true
			)
		else:
			row = UiThemeFactory.create_item_row(
				cfg,
				inst,
				"",
				"Offer",
				false,
				func() -> void: set_offer_item_requested.emit(uid_cap, qty_cap)
			)
		_bag_box.add_child(row)


func _populate_offer_list(container: VBoxContainer, offers: Array, removable: bool) -> void:
	for child: Node in container.get_children():
		child.queue_free()
	if offers.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "(No items offered)"
		empty_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
		empty_lbl.add_theme_font_size_override(&"font_size", 11)
		container.add_child(empty_lbl)
		return
	for o_val: Variant in offers:
		var inst: ItemInstance = ItemInstance.from_dict(o_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var uid_cap: int = inst.instance_uid
		var row: PanelContainer = UiThemeFactory.create_item_row(
			cfg,
			inst,
			"",
			"Remove" if removable else "",
			false,
			(func() -> void: set_offer_item_requested.emit(uid_cap, 0)) if removable else Callable()
		)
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
