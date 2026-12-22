class_name TradePanel
extends CanvasLayer
## WoW-style 3-column Player-to-Player Trade UI (Slice 0.8e).
## Layout: [Your Offer (3x2)] | [Partner's Offer (3x2)] | [Your Bag (4x4)] inside a layer=16
## MOUSE_FILTER_STOP modal with zero scrollbars, zero queue_free() churn, amber LOCKED ->
## emerald CONFIRMED anti-scam framing, 6/6 cap client guard, and live stationary-cursor tooltips.

signal set_offer_item_requested(instance_uid: int, quantity: int)
signal set_offer_gold_requested(amount: int)
signal toggle_lock_requested()
signal confirm_trade_requested()
signal cancel_trade_requested()
signal trade_drag_rejected(reason: String)

const MAX_OFFER_SLOTS: int = 6
const BAG_GRID_SLOTS: int = 28

static var _pill_sb_editing: StyleBoxFlat = null
static var _pill_sb_locked: StyleBoxFlat = null
static var _pill_sb_confirmed: StyleBoxFlat = null

var _session_payload: Dictionary = {}
var _inventory_payload: Dictionary = {}
var _my_offer_slots: Array[ItemSlotWidget] = []
var _partner_offer_slots: Array[ItemSlotWidget] = []
var _bag_slots: Array[ItemSlotWidget] = []
var _offered_uids: Dictionary = {}
var _my_offer_count: int = 0
var _last_my_side_state: int = -1
var _last_partner_side_state: int = -1
var _last_header_sig: String = ""

@onready var _header_icon: TextureRect = $Panel/VBox/Header/HeaderIcon
@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton

@onready var _my_card: PanelContainer = $Panel/VBox/Columns/MyCard
@onready var _my_header: Label = $Panel/VBox/Columns/MyCard/MyCol/MyHeaderRow/MyHeader
@onready var _my_status_pill: PanelContainer = $Panel/VBox/Columns/MyCard/MyCol/MyHeaderRow/MyStatusPill
@onready var _my_lock_icon: TextureRect = $Panel/VBox/Columns/MyCard/MyCol/MyHeaderRow/MyStatusPill/MyStatusHBox/MyLockIcon
@onready var _my_status_label: Label = $Panel/VBox/Columns/MyCard/MyCol/MyHeaderRow/MyStatusPill/MyStatusHBox/MyStatusLabel
@onready var _my_offer_grid: GridContainer = $Panel/VBox/Columns/MyCard/MyCol/MyGridCenter/MyOfferGrid
@onready var _my_gold_icon: TextureRect = $Panel/VBox/Columns/MyCard/MyCol/MyGoldDisplay/MyGoldIcon
@onready var _my_gold_label: Label = $Panel/VBox/Columns/MyCard/MyCol/MyGoldDisplay/MyGoldLabel
@onready var _gold_input: LineEdit = $Panel/VBox/Columns/MyCard/MyCol/GoldRow/GoldInput
@onready var _set_gold_btn: Button = $Panel/VBox/Columns/MyCard/MyCol/GoldRow/SetGoldButton

@onready var _partner_card: PanelContainer = $Panel/VBox/Columns/PartnerCard
@onready var _partner_header: Label = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerHeaderRow/PartnerHeader
@onready var _partner_status_pill: PanelContainer = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerHeaderRow/PartnerStatusPill
@onready var _partner_lock_icon: TextureRect = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerHeaderRow/PartnerStatusPill/PartnerStatusHBox/PartnerLockIcon
@onready var _partner_status_label: Label = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerHeaderRow/PartnerStatusPill/PartnerStatusHBox/PartnerStatusLabel
@onready var _partner_offer_grid: GridContainer = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerGridCenter/PartnerOfferGrid
@onready var _partner_gold_icon: TextureRect = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerGoldDisplay/PartnerGoldIcon
@onready var _partner_gold_label: Label = $Panel/VBox/Columns/PartnerCard/PartnerCol/PartnerGoldDisplay/PartnerGoldLabel

@onready var _bag_card: PanelContainer = $Panel/VBox/Columns/BagCard
@onready var _bag_header: Label = $Panel/VBox/Columns/BagCard/BagCol/BagHeader
@onready var _bag_scroll: ScrollContainer = $Panel/VBox/Columns/BagCard/BagCol/BagScroll
@onready var _bag_grid: GridContainer = $Panel/VBox/Columns/BagCard/BagCol/BagScroll/BagGrid

@onready var _lock_btn: Button = $Panel/VBox/Footer/LockButton
@onready var _confirm_btn: Button = $Panel/VBox/Footer/ConfirmButton
@onready var _cancel_btn: Button = $Panel/VBox/Footer/CancelButton


static func _ensure_pill_styles() -> void:
	if _pill_sb_editing != null or DisplayServer.get_name() == "headless":
		return
	_pill_sb_editing = UiThemeFactory.make_box(Color(0.14, 0.17, 0.24, 0.72), UiThemeFactory.COL_SECTION_BORDER, 1, 3, 5, 2)
	_pill_sb_locked = UiThemeFactory.make_box(Color(0.42, 0.29, 0.07, 0.72), UiThemeFactory.COL_AMBER, 1, 3, 5, 2)
	_pill_sb_confirmed = UiThemeFactory.make_box(Color(0.12, 0.38, 0.22, 0.78), UiThemeFactory.COL_EMERALD, 1, 3, 5, 2)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	_ensure_pill_styles()
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_bag_card)
	UiThemeFactory.apply_bold_font(_title_label, 14)
	UiThemeFactory.apply_bold_font(_my_gold_label, 11)
	UiThemeFactory.apply_bold_font(_partner_gold_label, 11)
	UiThemeFactory.apply_bold_font(_my_status_label, 9)
	UiThemeFactory.apply_bold_font(_partner_status_label, 9)

	var trade_tex: Texture2D = UiThemeFactory.get_ui_icon("icon_trade")
	var lock_tex: Texture2D = UiThemeFactory.get_ui_icon("icon_lock")
	var coin_tex: Texture2D = UiThemeFactory.get_gold_coin_texture()
	if _header_icon != null:
		_header_icon.texture = trade_tex
		_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for lic: TextureRect in [_my_lock_icon, _partner_lock_icon]:
		if lic != null:
			lic.texture = lock_tex
			lic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for gc: TextureRect in [_my_gold_icon, _partner_gold_icon]:
		if gc != null:
			gc.texture = coin_tex
			gc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	# Pre-pool all 6 + 6 + 28 ItemSlotWidgets once (zero queue_free() churn).
	for i: int in range(MAX_OFFER_SLOTS):
		var my_slot: ItemSlotWidget = ItemSlotWidget.new("", i, "trade_offer")
		my_slot.configure_container("trade_offer", true, true, _can_accept_trade_offer_drop)
		my_slot.right_clicked.connect(_on_my_offer_slot_right_clicked)
		my_slot.item_dropped.connect(_on_my_offer_slot_item_dropped)
		my_slot.drag_failed_outside.connect(_on_my_offer_dragged_off)
		_my_offer_grid.add_child(my_slot)
		_my_offer_slots.append(my_slot)

		var p_slot: ItemSlotWidget = ItemSlotWidget.new("", i, "readonly")
		p_slot.configure_container("readonly", false, false)
		_partner_offer_grid.add_child(p_slot)
		_partner_offer_slots.append(p_slot)

	for j: int in range(BAG_GRID_SLOTS):
		var b_slot: ItemSlotWidget = ItemSlotWidget.new("", j, "trade_bag")
		b_slot.configure_container("trade_bag", true, true, _can_accept_trade_bag_drop)
		b_slot.right_clicked.connect(_on_bag_slot_right_clicked)
		b_slot.item_dropped.connect(_on_trade_bag_slot_item_dropped)
		_bag_grid.add_child(b_slot)
		_bag_slots.append(b_slot)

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
		_release_gold_focus()
		_lock_btn.release_focus()
		toggle_lock_requested.emit()
	)
	_confirm_btn.pressed.connect(func() -> void:
		_release_gold_focus()
		_confirm_btn.release_focus()
		confirm_trade_requested.emit()
	)


func update_inventory(payload: Dictionary) -> void:
	_inventory_payload = payload
	if visible:
		_refresh()


func update_trade_session(payload: Dictionary) -> void:
	var was_visible: bool = visible
	_session_payload = payload
	if not was_visible and _gold_input != null:
		_gold_input.text = ""
	visible = true
	_refresh()


func close_trade_ui() -> void:
	_session_payload.clear()
	_offered_uids.clear()
	_my_offer_count = 0
	_last_my_side_state = -1
	_last_partner_side_state = -1
	_last_header_sig = ""
	visible = false
	_release_gold_focus()
	TooltipOverlay.hide_now()


func _release_gold_focus() -> void:
	if _gold_input != null and _gold_input.has_focus():
		_gold_input.release_focus()


func _style_trade_side(
	card: PanelContainer,
	pill: PanelContainer,
	lock_icon: TextureRect,
	status_lbl: Label,
	locked: bool,
	confirmed: bool,
	is_mine: bool
) -> void:
	var state_code: int = 2 if confirmed else (1 if locked else 0)
	if is_mine and state_code == _last_my_side_state:
		return
	if not is_mine and state_code == _last_partner_side_state:
		return
	if is_mine:
		_last_my_side_state = state_code
	else:
		_last_partner_side_state = state_code

	if confirmed:
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_EMERALD, 2)
		pill.add_theme_stylebox_override(&"panel", _pill_sb_confirmed)
		lock_icon.visible = true
		lock_icon.modulate = UiThemeFactory.COL_EMERALD
		status_lbl.text = "CONFIRMED"
		status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
	elif locked:
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_AMBER, 2)
		pill.add_theme_stylebox_override(&"panel", _pill_sb_locked)
		lock_icon.visible = true
		lock_icon.modulate = UiThemeFactory.COL_AMBER
		status_lbl.text = "LOCKED"
		status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_AMBER)
	else:
		UiThemeFactory.style_section_card(card, UiThemeFactory.COL_SECTION_BORDER, 1)
		pill.add_theme_stylebox_override(&"panel", _pill_sb_editing)
		lock_icon.visible = false
		status_lbl.text = "EDITING"
		status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)


func _refresh() -> void:
	# Guardrail: Never blanket-hide TooltipOverlay on refresh so stationary-cursor tooltips
	# update live in place when staging, unstaging, or when partner modifies their offer.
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
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var bag_cap: int = clampi(int(_inventory_payload.get("bag_capacity", CharacterRecord.DEFAULT_BAG_CAPACITY)), CharacterRecord.DEFAULT_BAG_CAPACITY, CharacterRecord.MAX_BAG_CAPACITY)
	var bag_gold: int = int(_inventory_payload.get("gold", 0))

	_my_offer_count = my_offers.size()
	_offered_uids.clear()
	for o_val: Variant in my_offers:
		var od: Dictionary = o_val as Dictionary
		_offered_uids[int(od.get("uid", 0))] = int(od.get("quantity", od.get("qty", 1)))

	var hdr_sig: String = "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
		partner_id, my_offers.size(), partner_offers.size(), bag_arr.size(), bag_cap,
		my_gold_offer, bag_gold, partner_gold_offer,
		1 if my_locked else 0, 1 if partner_locked else 0,
		(1 if my_confirmed else 0) + (2 if partner_confirmed else 0)
	]
	if hdr_sig != _last_header_sig:
		_last_header_sig = hdr_sig
		_title_label.text = "Trading with Player P%d" % partner_id
		_my_header.text = "Your Offer (%d/%d)" % [my_offers.size(), MAX_OFFER_SLOTS]
		_partner_header.text = "P%d's Offer (%d/%d)" % [partner_id, partner_offers.size(), MAX_OFFER_SLOTS]
		_bag_header.text = "Your Bag (%d/%d) · R-Click: Offer" % [bag_arr.size(), bag_cap]
		_my_gold_label.text = "%dg  (Bag: %dg)" % [my_gold_offer, bag_gold]
		_partner_gold_label.text = "Partner Gold: %dg" % partner_gold_offer

		_lock_btn.text = "Unlock Offer" if my_locked else "1. Lock Offer"
		_lock_btn.modulate = UiThemeFactory.COL_AMBER if my_locked else Color.WHITE
		_confirm_btn.disabled = not (my_locked and partner_locked) or my_confirmed
		_confirm_btn.text = "Waiting for Partner..." if my_confirmed else "2. Confirm Trade"
		_confirm_btn.modulate = UiThemeFactory.COL_EMERALD if (my_locked and partner_locked and not my_confirmed) else Color.WHITE

	_style_trade_side(_my_card, _my_status_pill, _my_lock_icon, _my_status_label, my_locked, my_confirmed, true)
	_style_trade_side(_partner_card, _partner_status_pill, _partner_lock_icon, _partner_status_label, partner_locked, partner_confirmed, false)

	# 1. Pooled 3x2 Your Offer Grid
	for i: int in range(_my_offer_slots.size()):
		if i < my_offers.size():
			var od: Dictionary = my_offers[i] as Dictionary
			var inst: ItemInstance = _offer_dict_to_instance(od)
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			_my_offer_slots[i].set_slot_data(cfg, inst, "Right-click to remove from trade", false, "", Color.WHITE, false)
		else:
			_my_offer_slots[i].clear_slot()

	# 2. Pooled 3x2 Partner Offer Grid (read-only, full tooltip inspection)
	for j: int in range(_partner_offer_slots.size()):
		if j < partner_offers.size():
			var pod: Dictionary = partner_offers[j] as Dictionary
			var pinst: ItemInstance = _offer_dict_to_instance(pod)
			var pcfg: ItemConfig = ItemRegistry.get_item(pinst.item_id)
			_partner_offer_slots[j].set_slot_data(pcfg, pinst, "", false, "", Color.WHITE, false)
		else:
			_partner_offer_slots[j].clear_slot()

	# 3. Embedded Pooled Backpack Grid (sparse slot_index placement, shows 0..bag_capacity-1)
	var bag_by_slot: Dictionary = {}
	var next_free_t: int = 0
	for b_val: Variant in bag_arr:
		var binst_m: ItemInstance = ItemInstance.from_dict(b_val as Dictionary)
		var sidx_m: int = binst_m.slot_index
		if sidx_m < 0 or sidx_m >= bag_cap or bag_by_slot.has(sidx_m):
			while bag_by_slot.has(next_free_t) and next_free_t < bag_cap:
				next_free_t += 1
			sidx_m = next_free_t
		if sidx_m < bag_cap:
			bag_by_slot[sidx_m] = binst_m

	var offer_full: bool = _my_offer_count >= MAX_OFFER_SLOTS
	for k: int in range(_bag_slots.size()):
		_bag_slots[k].visible = (k < bag_cap)
		if k < bag_cap and bag_by_slot.has(k):
			var binst: ItemInstance = bag_by_slot[k] as ItemInstance
			var bcfg: ItemConfig = ItemRegistry.get_item(binst.item_id)
			var is_bop: bool = bcfg != null and (bcfg.is_bop or bcfg.bind_type == ItemConfig.BindType.BOP)
			var is_staged: bool = _offered_uids.has(binst.instance_uid)
			if is_staged:
				_bag_slots[k].set_slot_data(bcfg, binst, "Right-click or drag from Offer to remove", false, "", Color.WHITE, true)
			elif is_bop:
				_bag_slots[k].set_slot_data(bcfg, binst, "Soulbound (BoP) — cannot be traded", true, "", Color.WHITE, false)
			elif offer_full:
				_bag_slots[k].set_slot_data(bcfg, binst, "Trade offer full (6/6)", true, "", Color.WHITE, false)
			else:
				_bag_slots[k].set_slot_data(bcfg, binst, "R-Click or Drag to Offer", false, "", Color.WHITE, false)
		else:
			_bag_slots[k].clear_slot()


func get_panel_global_rect() -> Rect2:
	var p: Control = get_node_or_null("Panel") as Control
	return p.get_global_rect() if (p != null and visible) else Rect2()


func _can_accept_trade_offer_drop(_target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	if str(drag_data.get("source_container", "")) != "trade_bag":
		return false
	var uid: int = int(drag_data.get("instance_uid", 0))
	if uid <= 0 or _offered_uids.has(uid):
		return false
	if bool(drag_data.get("is_bop", false)):
		return false
	if _my_offer_count >= MAX_OFFER_SLOTS:
		return false
	return true


func _can_accept_trade_bag_drop(_target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	return str(drag_data.get("source_container", "")) == "trade_offer"


func _on_my_offer_slot_item_dropped(_target_slot: ItemSlotWidget, drag_data: Dictionary) -> void:
	if str(drag_data.get("source_container", "")) != "trade_bag":
		return
	var uid: int = int(drag_data.get("instance_uid", 0))
	var qty: int = maxi(1, int(drag_data.get("quantity", 1)))
	if bool(drag_data.get("is_bop", false)):
		trade_drag_rejected.emit("Soulbound [BoP] items cannot be traded.")
		return
	if _my_offer_count >= MAX_OFFER_SLOTS:
		trade_drag_rejected.emit("Trade offer is full (6/6).")
		return
	if uid > 0 and not _offered_uids.has(uid):
		set_offer_item_requested.emit(uid, qty)


func _on_trade_bag_slot_item_dropped(_target_slot: ItemSlotWidget, drag_data: Dictionary) -> void:
	if str(drag_data.get("source_container", "")) != "trade_offer":
		return
	var uid: int = int(drag_data.get("instance_uid", 0))
	if uid > 0:
		set_offer_item_requested.emit(uid, 0)


func _on_my_offer_dragged_off(_source_slot: ItemSlotWidget, drag_data: Dictionary, _mouse_pos: Vector2) -> void:
	var uid: int = int(drag_data.get("instance_uid", 0))
	if uid > 0:
		set_offer_item_requested.emit(uid, 0)


func _offer_dict_to_instance(od: Dictionary) -> ItemInstance:
	var inst: ItemInstance = ItemInstance.from_dict(od)
	if od.has("quantity"):
		inst.quantity = int(od["quantity"])
	return inst


func _on_my_offer_slot_right_clicked(slot: ItemSlotWidget) -> void:
	if not slot.has_item():
		return
	var inst: ItemInstance = slot.get_item_instance()
	if inst != null:
		set_offer_item_requested.emit(inst.instance_uid, 0)


func _on_bag_slot_right_clicked(slot: ItemSlotWidget) -> void:
	if not slot.has_item():
		return
	var cfg: ItemConfig = slot.get_item_config()
	var inst: ItemInstance = slot.get_item_instance()
	if cfg == null or inst == null:
		return
	# Guardrail: Staged bag items unstage cleanly; [BoP] or 6/6 full offers are silent client no-ops (zero invalid RPCs).
	if _offered_uids.has(inst.instance_uid):
		set_offer_item_requested.emit(inst.instance_uid, 0)
		return
	if cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP:
		return
	if _my_offer_count >= MAX_OFFER_SLOTS:
		return
	set_offer_item_requested.emit(inst.instance_uid, inst.quantity)


func _on_set_gold_pressed() -> void:
	_set_gold_btn.release_focus()
	_release_gold_focus()
	var owned_gold: int = maxi(0, int(_inventory_payload.get("gold", 0)))
	var raw_amount: int = _gold_input.text.strip_edges().to_int()
	var clamped: int = clampi(raw_amount, 0, owned_gold)
	_gold_input.text = str(clamped)
	set_offer_gold_requested.emit(clamped)


func _on_cancel_pressed() -> void:
	_release_gold_focus()
	_close_btn.release_focus()
	_cancel_btn.release_focus()
	cancel_trade_requested.emit()
