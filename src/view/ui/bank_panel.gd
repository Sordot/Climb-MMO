class_name BankPanel
extends CanvasLayer
## Client-only Sanctuary Vault / Personal Stash Grid UI (Slice 0.8b).
## Pooled zero-scroll 4x4 Bag Grid + 6x4 Vault Grid; right-click deposits/withdraws seamlessly
## (explicitly allowing [Bind on Pickup] personal storage).

signal deposit_item_requested(instance_uid: int, target_bank_slot: int)
signal withdraw_item_requested(instance_uid: int, target_bag_slot: int)
signal move_bag_slot_requested(from_slot: int, to_slot: int, split_half: bool)
signal move_bank_slot_requested(from_slot: int, to_slot: int, split_half: bool)
signal deposit_gold_requested(amount: int)
signal withdraw_gold_requested(amount: int)
signal closed()

const BAG_GRID_SLOTS: int = 28
const BANK_GRID_SLOTS: int = 24

var _inventory_payload: Dictionary = {}
var _bank_payload: Dictionary = {}
var _bag_slots: Array[ItemSlotWidget] = []
var _bank_slots: Array[ItemSlotWidget] = []
var _last_gold_text: String = ""
var _last_bag_header: String = ""
var _last_bank_header: String = ""
var _viewer_class_id: String = ""

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var _gold_card: PanelContainer = $Panel/VBox/GoldCard
@onready var _gold_icon: TextureRect = $Panel/VBox/GoldCard/GoldRow/GoldIcon
@onready var _gold_summary_label: Label = $Panel/VBox/GoldCard/GoldRow/GoldSummaryLabel
@onready var _gold_input: LineEdit = $Panel/VBox/GoldCard/GoldRow/GoldInput
@onready var _dep_gold_btn: Button = $Panel/VBox/GoldCard/GoldRow/DepositGoldButton
@onready var _wd_gold_btn: Button = $Panel/VBox/GoldCard/GoldRow/WithdrawGoldButton
@onready var _bag_card: PanelContainer = $Panel/VBox/Columns/BagCard
@onready var _bag_header: Label = $Panel/VBox/Columns/BagCard/BagCol/BagHeader
@onready var _bag_scroll: ScrollContainer = $Panel/VBox/Columns/BagCard/BagCol/BagScroll
@onready var _bag_grid: GridContainer = $Panel/VBox/Columns/BagCard/BagCol/BagScroll/BagGrid
@onready var _bank_card: PanelContainer = $Panel/VBox/Columns/BankCard
@onready var _bank_header: Label = $Panel/VBox/Columns/BankCard/BankCol/BankHeader
@onready var _bank_grid: GridContainer = $Panel/VBox/Columns/BankCard/BankCol/BankGrid


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.apply_bold_font(_title_label, 14)
	UiThemeFactory.apply_bold_font(_gold_summary_label, 12)
	UiThemeFactory.style_section_card(_gold_card)
	UiThemeFactory.style_section_card(_bag_card)
	UiThemeFactory.style_section_card(_bank_card, Color(0.56, 0.48, 0.24, 0.92), 1)

	if _gold_icon != null:
		_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
		_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	for i: int in range(BAG_GRID_SLOTS):
		var bslot: ItemSlotWidget = ItemSlotWidget.new("", i, "bag")
		bslot.configure_container("bag", true, true, _can_accept_bag_drop)
		bslot.right_clicked.connect(_on_bag_slot_right_clicked)
		bslot.item_dropped.connect(_on_bag_slot_item_dropped)
		_bag_grid.add_child(bslot)
		_bag_slots.append(bslot)

	for j: int in range(BANK_GRID_SLOTS):
		var vslot: ItemSlotWidget = ItemSlotWidget.new("", j, "bank")
		vslot.configure_container("bank", true, true, _can_accept_bank_drop)
		vslot.right_clicked.connect(_on_bank_slot_right_clicked)
		vslot.item_dropped.connect(_on_bank_slot_item_dropped)
		_bank_grid.add_child(vslot)
		_bank_slots.append(vslot)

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
		_title_label.text = "%s  [E]  ·  Personal Vault (BoP Allowed)" % bank_name
	visible = true
	_refresh()


func update_bank(bank_payload: Dictionary) -> void:
	_bank_payload = bank_payload
	if visible:
		_refresh()


func set_viewer_class_id(class_id: String) -> void:
	if _viewer_class_id == class_id:
		return
	_viewer_class_id = class_id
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
	if _gold_summary_label == null:
		return

	var bag_gold: int = int(_inventory_payload.get("gold", 0))
	var bank_gold: int = int(_bank_payload.get("bank_gold", 0))
	var next_gold: String = "Bag: %dg   |   Vault: %dg" % [bag_gold, bank_gold]
	if next_gold != _last_gold_text:
		_last_gold_text = next_gold
		_gold_summary_label.text = next_gold

	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var bag_cap: int = clampi(int(_inventory_payload.get("bag_capacity", CharacterRecord.DEFAULT_BAG_CAPACITY)), CharacterRecord.DEFAULT_BAG_CAPACITY, CharacterRecord.MAX_BAG_CAPACITY)
	var next_bh: String = "Your Bag (%d / %d)  ·  R-Click: Deposit" % [bag_arr.size(), bag_cap]
	if next_bh != _last_bag_header:
		_last_bag_header = next_bh
		_bag_header.text = next_bh

	var bank_arr: Array = _bank_payload.get("bank_items", []) as Array
	var bank_cap: int = int(_bank_payload.get("bank_capacity", BANK_GRID_SLOTS))
	var next_vh: String = "Sanctuary Vault (%d / %d)  ·  R-Click: Withdraw" % [bank_arr.size(), bank_cap]
	if next_vh != _last_bank_header:
		_last_bank_header = next_vh
		_bank_header.text = next_vh

	# Sparse slot-index mapping for both Bag and Bank grids
	var bag_by_slot: Dictionary = {}
	var next_free_bag: int = 0
	for b_val: Variant in bag_arr:
		var inst: ItemInstance = ItemInstance.from_dict(b_val as Dictionary)
		var sidx: int = inst.slot_index
		if sidx < 0 or sidx >= bag_cap or bag_by_slot.has(sidx):
			while bag_by_slot.has(next_free_bag) and next_free_bag < bag_cap:
				next_free_bag += 1
			sidx = next_free_bag
		if sidx < bag_cap:
			bag_by_slot[sidx] = inst

	for i: int in range(_bag_slots.size()):
		_bag_slots[i].visible = (i < bag_cap)
		if i < bag_cap and bag_by_slot.has(i):
			var inst: ItemInstance = bag_by_slot[i] as ItemInstance
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			var is_rest: bool = (not _viewer_class_id.is_empty() and cfg != null and cfg.is_equippable() and not bool(InventoryService.can_class_equip(_viewer_class_id, cfg).get("ok", false)))
			_bag_slots[i].set_slot_data(cfg, inst, "R-Click or Drag to Vault · Shift+Drag: Split", false, "", Color.WHITE, false, _viewer_class_id, is_rest, "")
		else:
			_bag_slots[i].clear_slot()

	var bank_by_slot: Dictionary = {}
	var next_free_bank: int = 0
	for v_val: Variant in bank_arr:
		var vinst: ItemInstance = ItemInstance.from_dict(v_val as Dictionary)
		var vsidx: int = vinst.slot_index
		if vsidx < 0 or vsidx >= bank_cap or bank_by_slot.has(vsidx):
			while bank_by_slot.has(next_free_bank) and next_free_bank < bank_cap:
				next_free_bank += 1
			vsidx = next_free_bank
		if vsidx < bank_cap:
			bank_by_slot[vsidx] = vinst

	for j: int in range(_bank_slots.size()):
		if j < bank_cap and bank_by_slot.has(j):
			var vinst: ItemInstance = bank_by_slot[j] as ItemInstance
			var vcfg: ItemConfig = ItemRegistry.get_item(vinst.item_id)
			var v_rest: bool = (not _viewer_class_id.is_empty() and vcfg != null and vcfg.is_equippable() and not bool(InventoryService.can_class_equip(_viewer_class_id, vcfg).get("ok", false)))
			_bank_slots[j].set_slot_data(vcfg, vinst, "R-Click or Drag to Bag · Shift+Drag: Split", false, "", Color.WHITE, false, _viewer_class_id, v_rest, "")
		else:
			_bank_slots[j].clear_slot()


func get_panel_global_rect() -> Rect2:
	var p: Control = get_node_or_null("Panel") as Control
	return p.get_global_rect() if (p != null and visible) else Rect2()


func _can_accept_bag_drop(target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	var src: String = str(drag_data.get("source_container", ""))
	if src == "bag":
		if bool(drag_data.get("shift_held", false)):
			return not target_slot.has_item()
		return true
	return src == "bank"


func _can_accept_bank_drop(target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	var src: String = str(drag_data.get("source_container", ""))
	if src == "bank":
		if bool(drag_data.get("shift_held", false)):
			return not target_slot.has_item()
		return true
	return src == "bag"


func _on_bag_slot_item_dropped(target_slot: ItemSlotWidget, drag_data: Dictionary) -> void:
	var src: String = str(drag_data.get("source_container", ""))
	if src == "bag":
		var from_slot: int = int(drag_data.get("slot_index", -1))
		if from_slot >= 0 and target_slot.slot_index >= 0 and from_slot != target_slot.slot_index:
			move_bag_slot_requested.emit(from_slot, target_slot.slot_index, bool(drag_data.get("shift_held", false)))
	elif src == "bank":
		var uid: int = int(drag_data.get("instance_uid", 0))
		if uid > 0:
			withdraw_item_requested.emit(uid, target_slot.slot_index)


func _on_bank_slot_item_dropped(target_slot: ItemSlotWidget, drag_data: Dictionary) -> void:
	var src: String = str(drag_data.get("source_container", ""))
	if src == "bank":
		var from_slot: int = int(drag_data.get("slot_index", -1))
		if from_slot >= 0 and target_slot.slot_index >= 0 and from_slot != target_slot.slot_index:
			move_bank_slot_requested.emit(from_slot, target_slot.slot_index, bool(drag_data.get("shift_held", false)))
	elif src == "bag":
		var uid: int = int(drag_data.get("instance_uid", 0))
		if uid > 0:
			deposit_item_requested.emit(uid, target_slot.slot_index)


func _on_bag_slot_right_clicked(slot: ItemSlotWidget) -> void:
	if not slot.has_item():
		return
	var inst: ItemInstance = slot.get_item_instance()
	if inst != null:
		deposit_item_requested.emit(inst.instance_uid, -1)


func _on_bank_slot_right_clicked(slot: ItemSlotWidget) -> void:
	if not slot.has_item():
		return
	var inst: ItemInstance = slot.get_item_instance()
	if inst != null:
		withdraw_item_requested.emit(inst.instance_uid, -1)


func _on_close_pressed() -> void:
	_close_btn.release_focus()
	close_panel()
