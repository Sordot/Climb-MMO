class_name InventoryPanel
extends CanvasLayer
## WoW-style Character Sheet (Left Wing) + 4x4 Grid Backpack UI (Right Wing) (Slice 0.8b).
## Supports compact Backpack-Only mode when auto-docked beside VendorPanel for right-click selling.
## All slots are pre-pooled and dirty-checked in place (zero per-update node churn).

signal equip_requested(instance_uid: int, preferred_slot: String)
signal unequip_requested(slot_key: String, target_bag_slot: int)
signal move_bag_slot_requested(from_slot: int, to_slot: int, split_half: bool)
signal buy_to_slot_requested(item_id: String, target_bag_slot: int)
signal destroy_outside_requested(instance_uid: int, item_id: String, quantity: int, mouse_pos: Vector2)
signal use_potion_requested(instance_uid: int)
signal use_maintenance_kit_requested(instance_uid: int)
signal use_cooked_meal_requested(instance_uid: int)
signal use_triage_requested(instance_uid: int)
signal learn_scroll_requested(instance_uid: int)
signal use_gadget_requested(instance_uid: int)
signal pin_utility_item_requested(item_id: String)
signal sell_item_requested(instance_uid: int)
signal closed()

const BAG_GRID_SLOTS: int = 28

var _last_payload: Dictionary = {}
var _vendor_sell_mode: bool = false
var _paper_doll: CharacterPaperDollWidget = null
var _pack_slot: ItemSlotWidget = null
var _bag_slots: Array[ItemSlotWidget] = []

# Live combat stats for the Character Sheet summary (fed from local PlayerSnapshot)
var _race_id: String = "human"
var _cls_id: String = "knight"
var _cls_display_name: String = "Knight"
var _char_level: int = 1
var _char_xp: int = 0
var _char_xp_to_next: int = 100
var _char_max_hp: int = 140
var _char_uses_mana: bool = false
var _char_max_mana: int = 0
var _char_is_ghost: bool = false
var _last_gold: int = -1
var _last_bag_header: String = ""
var _learned_recipes: Array = []

@onready var _panel: PanelContainer = $Panel
@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _left_wing: VBoxContainer = $Panel/VBox/Wings/LeftWing
@onready var _right_wing: PanelContainer = $Panel/VBox/Wings/RightWing
@onready var _pack_slot_host: CenterContainer = $Panel/VBox/Wings/RightWing/BagVBox/BagHeaderRow/PackSlotHost
@onready var _bag_header: Label = $Panel/VBox/Wings/RightWing/BagVBox/BagHeaderRow/BagTitleCol/BagHeader
@onready var _pack_sub_label: Label = $Panel/VBox/Wings/RightWing/BagVBox/BagHeaderRow/BagTitleCol/PackSubLabel
@onready var _bag_scroll: ScrollContainer = $Panel/VBox/Wings/RightWing/BagVBox/BagScroll
@onready var _bag_grid: GridContainer = $Panel/VBox/Wings/RightWing/BagVBox/BagScroll/BagGrid
@onready var _gold_icon: TextureRect = $Panel/VBox/Wings/RightWing/BagVBox/FooterRow/GoldIcon
@onready var _gold_label: Label = $Panel/VBox/Wings/RightWing/BagVBox/FooterRow/GoldLabel
@onready var _hint_label: Label = $Panel/VBox/Wings/RightWing/BagVBox/FooterRow/HintLabel


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_right_wing)
	UiThemeFactory.apply_bold_font(_title_label, 14)
	UiThemeFactory.apply_bold_font(_gold_label, 13)

	if _gold_icon != null:
		_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
		_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	# Build reusable Character Sheet + live 3x Paper-Doll widget in left wing.
	_paper_doll = CharacterPaperDollWidget.new(false)
	_paper_doll.unequip_requested.connect(func(slot_key: String) -> void:
		unequip_requested.emit(slot_key, -1)
	)
	_paper_doll.equip_to_slot_requested.connect(func(uid: int, slot_key: String) -> void:
		equip_requested.emit(uid, slot_key)
	)
	_left_wing.add_child(_paper_doll)

	# Dedicated Pack equipment slot (expands Backpack capacity 16 -> 20 -> 24 -> 26).
	if _pack_slot_host != null:
		_pack_slot = ItemSlotWidget.new("bag_pack", -1, "equip")
		_pack_slot.configure_container("equip", true, true, _can_accept_pack_drop)
		_pack_slot.right_clicked.connect(func(s: ItemSlotWidget) -> void:
			if s.has_item():
				unequip_requested.emit("bag_pack", -1)
		)
		_pack_slot.item_dropped_on_slot.connect(func(_s: ItemSlotWidget, uid: int) -> void:
			if uid > 0:
				equip_requested.emit(uid, "bag_pack")
		)
		_pack_slot_host.add_child(_pack_slot)

	if _bag_scroll != null:
		_bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	# Pre-allocate pooled 28-slot Backpack Grid (shows 0..bag_capacity-1; zero queue_free churn).
	for i: int in range(BAG_GRID_SLOTS):
		var slot: ItemSlotWidget = ItemSlotWidget.new("", i, "bag")
		slot.configure_container("bag", true, true, _can_accept_bag_drop)
		slot.right_clicked.connect(_on_bag_slot_right_clicked)
		slot.shift_right_clicked.connect(_on_bag_slot_shift_right_clicked)
		slot.item_dropped.connect(_on_bag_slot_item_dropped)
		slot.drag_failed_outside.connect(_on_bag_drag_failed_outside)
		_bag_grid.add_child(slot)
		_bag_slots.append(slot)

	visibility_changed.connect(_on_visibility_changed)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(_on_close_pressed)
	_apply_layout_mode()


func _on_visibility_changed() -> void:
	if _paper_doll != null:
		_paper_doll.set_preview_active(visible and not _vendor_sell_mode)
	if not visible:
		TooltipOverlay.hide_now()
		if _vendor_sell_mode:
			set_vendor_sell_mode(false)


func set_vendor_sell_mode(enabled: bool) -> void:
	if _vendor_sell_mode == enabled and _panel != null:
		return
	_vendor_sell_mode = enabled
	_apply_layout_mode()
	if not _last_payload.is_empty():
		_refresh_bag_grid()


func is_vendor_sell_mode() -> bool:
	return _vendor_sell_mode


func open_standalone() -> void:
	set_vendor_sell_mode(false)
	visible = true


func open_vendor_sell_dock() -> void:
	set_vendor_sell_mode(true)
	visible = true


func close_vendor_sell_dock() -> void:
	if _vendor_sell_mode:
		visible = false
		set_vendor_sell_mode(false)


func _apply_layout_mode() -> void:
	if _panel == null:
		return
	if _left_wing != null:
		_left_wing.visible = not _vendor_sell_mode
	if _paper_doll != null:
		_paper_doll.set_preview_active(visible and not _vendor_sell_mode)

	if _vendor_sell_mode:
		if _title_label != null:
			_title_label.text = "Backpack  ·  Sell Mode"
		if _hint_label != null:
			_hint_label.text = "R-Click: Sell 1"
			_hint_label.modulate = UiThemeFactory.COL_GOLD
		# Dock cleanly right beside VendorPanel (center-right, clear of CombatHud).
		_panel.anchor_left = 0.5
		_panel.anchor_right = 0.5
		_panel.anchor_top = 0.5
		_panel.anchor_bottom = 0.5
		_panel.offset_left = 78.0
		_panel.offset_right = 330.0
		_panel.offset_top = -245.0
		_panel.offset_bottom = 105.0
	else:
		if _title_label != null:
			_title_label.text = "Character & Backpack [I]"
		if _hint_label != null:
			_hint_label.text = "R-Click: Equip / Use"
			_hint_label.modulate = UiThemeFactory.COL_TEXT_MUTED
		# Classic two-wing Character Sheet + 4x4 Backpack anchored top-right (above CombatHud).
		_panel.anchor_left = 1.0
		_panel.anchor_right = 1.0
		_panel.anchor_top = 0.0
		_panel.anchor_bottom = 0.0
		_panel.offset_left = -560.0
		_panel.offset_right = -14.0
		_panel.offset_top = 34.0
		_panel.offset_bottom = 424.0
	_panel.reset_size()


func update_combat_stats(snap: PlayerSnapshot, cls_cfg: ClassConfig) -> void:
	if snap == null:
		return
	var next_cls: String = cls_cfg.display_name if cls_cfg != null else snap.class_id.capitalize()
	var next_uses_mp: bool = cls_cfg != null and cls_cfg.uses_mana
	var next_max_hp: int = int(roundf(snap.max_hp))
	var next_max_mp: int = int(roundf(snap.max_mana))
	var next_race: String = snap.race_id if not snap.race_id.is_empty() else "human"
	if (
		next_race == _race_id
		and snap.class_id == _cls_id
		and next_cls == _cls_display_name
		and snap.level == _char_level
		and snap.xp == _char_xp
		and snap.xp_to_next == _char_xp_to_next
		and next_max_hp == _char_max_hp
		and next_uses_mp == _char_uses_mana
		and next_max_mp == _char_max_mana
		and snap.is_ghost == _char_is_ghost
	):
		return
	var class_changed: bool = (snap.class_id != _cls_id)
	_race_id = next_race
	_cls_id = snap.class_id
	_cls_display_name = next_cls
	_char_level = snap.level
	_char_xp = snap.xp
	_char_xp_to_next = snap.xp_to_next
	_char_max_hp = next_max_hp
	_char_uses_mana = next_uses_mp
	_char_max_mana = next_max_mp
	_char_is_ghost = snap.is_ghost
	if not _last_payload.is_empty():
		_refresh_paper_doll()
		if class_changed:
			_refresh_bag_grid()


func set_learned_recipes(learned: Array) -> void:
	_learned_recipes = learned.duplicate()
	if not _last_payload.is_empty():
		_refresh_bag_grid()


func update_inventory(payload: Dictionary) -> void:
	_last_payload = payload
	if _gold_label == null:
		return

	var gold: int = int(payload.get("gold", 0))
	if gold != _last_gold:
		_last_gold = gold
		_gold_label.text = "%dg" % gold

	_refresh_paper_doll()
	_refresh_bag_grid()


func _refresh_paper_doll() -> void:
	if _paper_doll == null:
		return
	var eq_dict: Dictionary = _last_payload.get("equipped", {}) as Dictionary
	var bonuses: Dictionary = InventoryService.compute_equipped_payload_bonuses(eq_dict, _cls_id)
	var bonus_dmg: float = float(bonuses.get("damage", 0.0))
	var bonus_def: float = float(bonuses.get("defense", 0.0))
	var bonus_hp: float = float(bonuses.get("hp", 0.0))

	var ghost_tag: String = "  [GHOST]" if _char_is_ghost else ""
	var xp_str: String = "  ·  XP %d/%d" % [_char_xp, _char_xp_to_next] if _char_xp_to_next > 0 else "  ·  MAX"
	var race_name: String = RaceRegistry.get_display_name(_race_id)
	var id_txt: String = "Lv %d %s %s%s%s" % [_char_level, race_name, _cls_display_name, xp_str, ghost_tag]
	_paper_doll.update_sheet(
		id_txt,
		eq_dict,
		_char_max_hp,
		_char_uses_mana,
		_char_max_mana,
		int(roundf(bonus_dmg)),
		int(roundf(bonus_def)),
		int(roundf(bonus_hp)),
		_cls_id,
		_race_id
	)


func _refresh_bag_grid() -> void:
	var bag_cap: int = clampi(int(_last_payload.get("bag_capacity", CharacterRecord.DEFAULT_BAG_CAPACITY)), CharacterRecord.DEFAULT_BAG_CAPACITY, CharacterRecord.MAX_BAG_CAPACITY)
	var bag_arr: Array = _last_payload.get("bag", []) as Array
	var eq_dict: Dictionary = _last_payload.get("equipped", {}) as Dictionary
	var next_header: String = "Backpack (%d / %d)" % [bag_arr.size(), bag_cap]
	if next_header != _last_bag_header:
		_last_bag_header = next_header
		_bag_header.text = next_header

	if _pack_slot != null:
		var raw_pack: Variant = eq_dict.get("bag_pack", null)
		if raw_pack is Dictionary and not (raw_pack as Dictionary).is_empty():
			var p_inst: ItemInstance = ItemInstance.from_dict(raw_pack as Dictionary)
			var p_cfg: ItemConfig = ItemRegistry.get_item(p_inst.item_id)
			_pack_slot.set_slot_data(p_cfg, p_inst, "Right-click to unequip pack", false, "", Color.WHITE, false, _cls_id, false, "")
			if _pack_sub_label != null and p_cfg != null:
				_pack_sub_label.text = "%s (+%d)" % [p_cfg.display_name, p_cfg.bag_bonus_slots]
				_pack_sub_label.modulate = ItemConfig.get_rarity_color(p_cfg.rarity)
		else:
			_pack_slot.clear_slot()
			if _pack_sub_label != null:
				_pack_sub_label.text = "Pack Slot (Equip Pouch/Pack)"
				_pack_sub_label.modulate = UiThemeFactory.COL_TEXT_MUTED

	# Sparse slot_index placement so rearranged gaps persist cleanly across refreshes
	var bag_by_slot: Dictionary = {}
	var next_free: int = 0
	for b_val: Variant in bag_arr:
		var inst: ItemInstance = ItemInstance.from_dict(b_val as Dictionary)
		var sidx: int = inst.slot_index
		if sidx < 0 or sidx >= bag_cap or bag_by_slot.has(sidx):
			while bag_by_slot.has(next_free) and next_free < bag_cap:
				next_free += 1
			sidx = next_free
		if sidx < bag_cap:
			bag_by_slot[sidx] = inst

	for i: int in range(_bag_slots.size()):
		var slot: ItemSlotWidget = _bag_slots[i]
		slot.visible = (i < bag_cap)
		if i < bag_cap and bag_by_slot.has(i):
			var inst: ItemInstance = bag_by_slot[i] as ItemInstance
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			var is_rest: bool = (cfg != null and cfg.is_equippable() and not bool(InventoryService.can_class_equip(_cls_id, cfg).get("ok", false)))
			var hint: String = _get_bag_action_hint(cfg, is_rest)
			slot.set_slot_data(cfg, inst, hint, false, "", Color.WHITE, false, _cls_id, is_rest, "")
		else:
			slot.clear_slot()


func get_panel_global_rect() -> Rect2:
	return _panel.get_global_rect() if (_panel != null and visible) else Rect2()


func _can_accept_pack_drop(_target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	if str(drag_data.get("source_container", "")) != "bag":
		return false
	var iid: String = str(drag_data.get("item_id", ""))
	var cfg: ItemConfig = ItemRegistry.get_item(iid) if not iid.is_empty() else null
	return cfg != null and cfg.is_bag_pack()


func _can_accept_bag_drop(target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	var src: String = str(drag_data.get("source_container", ""))
	if src == "bag":
		if bool(drag_data.get("shift_held", false)):
			return not target_slot.has_item()
		return true
	if src == "equip":
		if not target_slot.has_item():
			return true
		# Allow swapping onto a compatible equippable item in Bag
		var src_key: String = str(drag_data.get("slot_key", ""))
		var t_cfg: ItemConfig = target_slot.get_item_config()
		if t_cfg == null or not t_cfg.is_equippable():
			return false
		if src_key == "offhand" and t_cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
			return InventoryService.can_class_dual_wield_daggers(_cls_id)
		return t_cfg.get_slot_key() == src_key and bool(InventoryService.can_class_equip(_cls_id, t_cfg).get("ok", false))
	if src == "vendor_stock":
		if not target_slot.has_item():
			return true
		var buy_id: String = str(drag_data.get("item_id", ""))
		var t_cfg2: ItemConfig = target_slot.get_item_config()
		var t_inst2: ItemInstance = target_slot.get_item_instance()
		return t_cfg2 != null and t_inst2 != null and t_cfg2.item_id == buy_id and t_cfg2.max_stack > 1 and t_inst2.quantity < t_cfg2.max_stack
	return false


func _on_bag_slot_item_dropped(target_slot: ItemSlotWidget, drag_data: Dictionary) -> void:
	var src: String = str(drag_data.get("source_container", ""))
	if src == "bag":
		var from_slot: int = int(drag_data.get("slot_index", -1))
		if from_slot >= 0 and target_slot.slot_index >= 0 and from_slot != target_slot.slot_index:
			move_bag_slot_requested.emit(from_slot, target_slot.slot_index, bool(drag_data.get("shift_held", false)))
	elif src == "equip":
		var skey: String = str(drag_data.get("slot_key", ""))
		if not skey.is_empty():
			unequip_requested.emit(skey, target_slot.slot_index)
	elif src == "vendor_stock":
		var buy_id: String = str(drag_data.get("item_id", ""))
		if not buy_id.is_empty():
			buy_to_slot_requested.emit(buy_id, target_slot.slot_index)


func _on_bag_drag_failed_outside(_source_slot: ItemSlotWidget, drag_data: Dictionary, mouse_pos: Vector2) -> void:
	if str(drag_data.get("source_container", "")) != "bag":
		return
	var uid: int = int(drag_data.get("instance_uid", 0))
	var iid: String = str(drag_data.get("item_id", ""))
	var qty: int = maxi(1, int(drag_data.get("quantity", 1)))
	if uid > 0 and not iid.is_empty():
		destroy_outside_requested.emit(uid, iid, qty, mouse_pos)


func _get_bag_action_hint(cfg: ItemConfig, is_restricted: bool = false) -> String:
	if cfg == null:
		return ""
	if _vendor_sell_mode:
		return "Right-click to sell for %dg" % cfg.sell_value
	if cfg.is_bag_pack():
		return "Right-click to equip (+%d bag slots)" % cfg.bag_bonus_slots
	if cfg.is_equippable():
		if is_restricted:
			return "Not usable by %s" % _cls_display_name
		if cfg.weapon_type == ItemConfig.WeaponType.DAGGER and InventoryService.can_class_dual_wield_daggers(_cls_id):
			return "R-Click: Equip (Auto Offhand) · Drag/Alt+R-Click: Offhand"
		return "Right-click to equip"
	if cfg.is_maintenance_kit():
		return "R-Click: Apply (20m) · Shift+R-Click: Pin [G]"
	if cfg.is_cooked_meal():
		return "R-Click: Eat (OOC · 20m) · Shift+R-Click: Pin [G]"
	if cfg.is_first_aid_triage():
		return "R-Click: Bandage (6s CD) · Shift+R-Click: Pin [G]"
	if cfg.is_recipe_scroll():
		return "Already Learned" if _learned_recipes.has(cfg.unlocks_recipe_id) else "Right-click to learn recipe"
	if cfg.is_gadget():
		if cfg.targeting_mode == ItemConfig.TargetingMode.BALLISTIC_THROW:
			return "R-Click: Aim & Throw · Shift+R-Click / Drag: Pin [G]"
		if cfg.targeting_mode == ItemConfig.TargetingMode.GROUND_PLACE:
			return "R-Click: Aim & Place · Shift+R-Click / Drag: Pin [G]"
		return "R-Click: Use (12s CD) · Shift+R-Click / Drag: Pin [G]"
	if cfg.is_gathering_tool():
		return "Passive Tool — active while carried in Backpack"
	if cfg.is_combat_potion():
		return "Right-click or [Q] to drink (3s CD)"
	return ""


func _on_bag_slot_right_clicked(slot: ItemSlotWidget) -> void:
	if not slot.has_item():
		return
	var cfg: ItemConfig = slot.get_item_config()
	var inst: ItemInstance = slot.get_item_instance()
	if cfg == null or inst == null:
		return
	if _vendor_sell_mode:
		sell_item_requested.emit(inst.instance_uid)
		return
	# Guardrail: Right-clicking non-usable materials & passive gathering tools in standalone mode is a clean no-op.
	if cfg.is_equippable():
		var pref_slot: String = "offhand" if (cfg.weapon_type == ItemConfig.WeaponType.DAGGER and Input.is_key_pressed(KEY_ALT)) else ""
		equip_requested.emit(inst.instance_uid, pref_slot)
	elif cfg.is_maintenance_kit():
		use_maintenance_kit_requested.emit(inst.instance_uid)
	elif cfg.is_cooked_meal():
		use_cooked_meal_requested.emit(inst.instance_uid)
	elif cfg.is_first_aid_triage():
		use_triage_requested.emit(inst.instance_uid)
	elif cfg.is_recipe_scroll():
		learn_scroll_requested.emit(inst.instance_uid)
	elif cfg.is_gadget():
		use_gadget_requested.emit(inst.instance_uid)
	elif cfg.is_combat_potion():
		use_potion_requested.emit(inst.instance_uid)


func _on_bag_slot_shift_right_clicked(slot: ItemSlotWidget) -> void:
	if _vendor_sell_mode or not slot.has_item():
		return
	var cfg: ItemConfig = slot.get_item_config()
	if cfg != null and cfg.is_utility_quickslot_eligible():
		pin_utility_item_requested.emit(cfg.item_id)


func _on_close_pressed() -> void:
	_close_button.release_focus()
	visible = false
	closed.emit()
