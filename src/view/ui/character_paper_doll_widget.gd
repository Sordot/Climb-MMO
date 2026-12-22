class_name CharacterPaperDollWidget
extends VBoxContainer
## Reusable WoW-style Character Sheet & live 3x pixel-art Paper-Doll widget (Slice 0.8b).
## Shared by InventoryPanel (left wing, interactive unequip) and InspectPanel (read-only).
## Mounts a lightweight 3x LayeredCharacterRig directly inside a clipped UI Control vignette
## (no SubViewport) with unshaded lighting, light_mask = 0, PHYSICS_INTERPOLATION_MODE_OFF,
## and pauses automatically when hidden.

signal unequip_requested(slot_key: String)
signal equip_to_slot_requested(instance_uid: int, slot_key: String)

var read_only: bool = false

var _crest_rect: TextureRect = null
var _identity_label: Label = null
var _rig: LayeredCharacterRig = null
## slot_key -> ItemSlotWidget
var _equip_slots: Dictionary = {}
var _stat_hp_lbl: Label = null
var _stat_res_lbl: Label = null
var _stat_dur_lbl: Label = null
var _stat_dmg_lbl: Label = null
var _stat_def_lbl: Label = null
var _stat_bhp_lbl: Label = null

var _last_equipped_ids: Dictionary = {}
var _last_race_id: String = ""
var _last_identity: String = ""
var _last_crest_class: String = ""
var _viewer_class_id: String = ""
var _last_stats_sig: String = ""


func _init(p_read_only: bool = false) -> void:
	read_only = p_read_only
	add_theme_constant_override(&"separation", 6)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	_build_ui()


func _build_ui() -> void:
	# 1. Identity banner (Class Crest + Class, Level, optional XP / Ghost tag)
	var id_row: HBoxContainer = HBoxContainer.new()
	id_row.alignment = BoxContainer.ALIGNMENT_CENTER
	id_row.add_theme_constant_override(&"separation", 6)
	add_child(id_row)

	_crest_rect = TextureRect.new()
	_crest_rect.custom_minimum_size = Vector2(20.0, 20.0)
	_crest_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_crest_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crest_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crest_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_crest_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest_rect.visible = false
	id_row.add_child(_crest_rect)

	_identity_label = Label.new()
	_identity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiThemeFactory.apply_bold_font(_identity_label, 12)
	_identity_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_identity_label.text = "Lv 1 Knight"
	id_row.add_child(_identity_label)

	# 2. Symmetrical 6-slot paper-doll frame
	var doll_card: PanelContainer = PanelContainer.new()
	UiThemeFactory.style_section_card(doll_card, Color(0.24, 0.30, 0.42, 0.92), 1)
	add_child(doll_card)

	var doll_vbox: VBoxContainer = VBoxContainer.new()
	doll_vbox.add_theme_constant_override(&"separation", 6)
	doll_card.add_child(doll_vbox)

	var mid_row: HBoxContainer = HBoxContainer.new()
	mid_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_row.add_theme_constant_override(&"separation", 8)
	doll_vbox.add_child(mid_row)

	# Left column: Helm & Chest
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_theme_constant_override(&"separation", 10)
	left_col.add_child(_make_equip_slot("helm"))
	left_col.add_child(_make_equip_slot("chest"))
	mid_row.add_child(left_col)

	# Centerpiece: Dark cavern-stone vignette with live 3x integer-scaled LayeredCharacterRig (no SubViewport!)
	var vignette_frame: PanelContainer = PanelContainer.new()
	vignette_frame.add_theme_stylebox_override(
		&"panel",
		UiThemeFactory.make_box(Color(0.04, 0.05, 0.08, 0.98), Color(0.26, 0.33, 0.46, 0.92), 1, 5, 2, 2)
	)
	mid_row.add_child(vignette_frame)

	var vignette: Control = Control.new()
	vignette.name = "PaperDollVignette"
	vignette.custom_minimum_size = Vector2(138.0, 164.0)
	vignette.clip_contents = true
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_frame.add_child(vignette)

	# Subtle cavern archway backdrop + floor plinth inside vignette
	var cave_grad_top: ColorRect = ColorRect.new()
	cave_grad_top.position = Vector2.ZERO
	cave_grad_top.size = Vector2(138.0, 142.0)
	cave_grad_top.color = Color(0.065, 0.082, 0.125, 1.0)
	cave_grad_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.add_child(cave_grad_top)

	var halo: ColorRect = ColorRect.new()
	halo.position = Vector2(24.0, 22.0)
	halo.size = Vector2(90.0, 118.0)
	halo.color = Color(0.14, 0.18, 0.27, 0.42)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.add_child(halo)

	var floor_plinth: ColorRect = ColorRect.new()
	floor_plinth.position = Vector2(0.0, 142.0)
	floor_plinth.size = Vector2(138.0, 22.0)
	floor_plinth.color = Color(0.10, 0.12, 0.16, 1.0)
	floor_plinth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.add_child(floor_plinth)

	var floor_rim: ColorRect = ColorRect.new()
	floor_rim.position = Vector2(0.0, 142.0)
	floor_rim.size = Vector2(138.0, 2.0)
	floor_rim.color = Color(0.28, 0.34, 0.46, 0.85)
	floor_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.add_child(floor_rim)

	var foot_shadow: ColorRect = ColorRect.new()
	foot_shadow.position = Vector2(36.0, 146.0)
	foot_shadow.size = Vector2(66.0, 6.0)
	foot_shadow.color = Color(0.02, 0.025, 0.04, 0.72)
	foot_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.add_child(foot_shadow)

	var rig_anchor: Control = Control.new()
	rig_anchor.name = "RigAnchor"
	rig_anchor.position = Vector2(69.0, 149.0)
	rig_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.add_child(rig_anchor)

	_rig = LayeredCharacterRig.new()
	_rig.name = "PreviewCharacterRig"
	_rig.scale = Vector2(3.0, 3.0)
	_rig.set_ui_preview_mode(true)
	_rig.set_preview_paused(true)
	rig_anchor.add_child(_rig)

	# Right column: Legs & Boots
	var right_col: VBoxContainer = VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override(&"separation", 10)
	right_col.add_child(_make_equip_slot("legs"))
	right_col.add_child(_make_equip_slot("boots"))
	mid_row.add_child(right_col)

	# Bottom WoW weapon tray: Weapon & Offhand centered underneath model
	var weapon_row: HBoxContainer = HBoxContainer.new()
	weapon_row.alignment = BoxContainer.ALIGNMENT_CENTER
	weapon_row.add_theme_constant_override(&"separation", 12)
	weapon_row.add_child(_make_equip_slot("weapon"))
	weapon_row.add_child(_make_equip_slot("offhand"))
	doll_vbox.add_child(weapon_row)

	# 3. Compact 2-Column Stat Summary Card
	var stats_card: PanelContainer = PanelContainer.new()
	UiThemeFactory.style_section_card(stats_card)
	add_child(stats_card)

	var stat_grid: GridContainer = GridContainer.new()
	stat_grid.columns = 2
	stat_grid.add_theme_constant_override(&"h_separation", 12)
	stat_grid.add_theme_constant_override(&"v_separation", 3)
	stats_card.add_child(stat_grid)

	_stat_hp_lbl = _make_stat_label(UiThemeFactory.COL_EMERALD)
	_stat_dmg_lbl = _make_stat_label(UiThemeFactory.COL_GOLD)
	_stat_res_lbl = _make_stat_label(Color(0.45, 0.86, 1.0, 1.0))
	_stat_def_lbl = _make_stat_label(Color(0.62, 0.88, 1.0, 1.0))
	_stat_dur_lbl = _make_stat_label(UiThemeFactory.COL_TEXT_PRIMARY)
	_stat_bhp_lbl = _make_stat_label(UiThemeFactory.COL_EMERALD)

	stat_grid.add_child(_stat_hp_lbl)
	stat_grid.add_child(_stat_dmg_lbl)
	stat_grid.add_child(_stat_res_lbl)
	stat_grid.add_child(_stat_def_lbl)
	stat_grid.add_child(_stat_dur_lbl)
	stat_grid.add_child(_stat_bhp_lbl)


func _make_equip_slot(slot_key: String) -> ItemSlotWidget:
	var slot: ItemSlotWidget = ItemSlotWidget.new(slot_key, -1, "readonly" if read_only else "equip")
	if not read_only:
		slot.configure_container("equip", true, true, _can_accept_equip_drop)
		slot.right_clicked.connect(func(s: ItemSlotWidget) -> void:
			if s.has_item() and not s.equip_slot_key.is_empty():
				unequip_requested.emit(s.equip_slot_key)
		)
		slot.item_dropped_on_slot.connect(func(s: ItemSlotWidget, uid: int) -> void:
			if not s.equip_slot_key.is_empty() and uid > 0:
				equip_to_slot_requested.emit(uid, s.equip_slot_key)
		)
	_equip_slots[slot_key] = slot
	return slot


func _can_accept_equip_drop(target_slot: ItemSlotWidget, drag_data: Dictionary) -> bool:
	if read_only or target_slot == null or target_slot.equip_slot_key.is_empty():
		return false
	if str(drag_data.get("source_container", "")) != "bag":
		return false
	var iid: String = str(drag_data.get("item_id", ""))
	var cfg: ItemConfig = ItemRegistry.get_item(iid) if not iid.is_empty() else null
	if cfg == null or not cfg.is_equippable():
		return false
	var tkey: String = target_slot.equip_slot_key
	if tkey == "offhand" and cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
		return InventoryService.can_class_dual_wield_daggers(_viewer_class_id)
	if cfg.get_slot_key() != tkey:
		return false
	return bool(InventoryService.can_class_equip(_viewer_class_id, cfg).get("ok", false))


func _make_stat_label(col: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiThemeFactory.apply_bold_font(lbl, 10)
	lbl.add_theme_color_override(&"font_color", col)
	return lbl


func set_preview_active(active: bool) -> void:
	if _rig != null:
		_rig.set_preview_paused(not active)


func update_sheet(
	identity_text: String,
	equipped_dict: Dictionary,
	max_hp: int,
	uses_mana: bool,
	max_mana: int,
	bonus_dmg: int,
	bonus_def: int,
	bonus_hp: int,
	class_id: String = "",
	race_id: String = "human"
) -> void:
	if DisplayServer.get_name() == "headless" or _identity_label == null:
		return
	if not class_id.is_empty():
		_viewer_class_id = class_id

	if not class_id.is_empty() and class_id != _last_crest_class and _crest_rect != null:
		_last_crest_class = class_id
		_crest_rect.texture = UiThemeFactory.get_class_crest(class_id)
		_crest_rect.visible = _crest_rect.texture != null

	if identity_text != _last_identity:
		_last_identity = identity_text
		_identity_label.text = identity_text

	var visual_ids: Dictionary = {}
	var dur_cur_sum: int = 0
	var dur_max_sum: int = 0
	var any_broken: bool = false
	var wielding_2h: bool = false

	var raw_w: Variant = equipped_dict.get("weapon", null)
	if raw_w is Dictionary and not (raw_w as Dictionary).is_empty():
		var w_inst_chk: ItemInstance = ItemInstance.from_dict(raw_w as Dictionary)
		var w_cfg_chk: ItemConfig = ItemRegistry.get_item(w_inst_chk.item_id)
		if w_cfg_chk != null and w_cfg_chk.is_two_handed_weapon():
			wielding_2h = true

	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		var widget: ItemSlotWidget = _equip_slots.get(slot_key, null) as ItemSlotWidget
		if widget == null:
			continue
		var raw_val: Variant = equipped_dict.get(slot_key, null)
		if raw_val is Dictionary and not (raw_val as Dictionary).is_empty():
			var inst: ItemInstance = ItemInstance.from_dict(raw_val as Dictionary)
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			var hint: String = "" if read_only else "Right-click to unequip"
			var is_oh_dagger_ok: bool = (
				slot_key == "offhand"
				and cfg != null
				and cfg.weapon_type == ItemConfig.WeaponType.DAGGER
				and InventoryService.can_class_dual_wield_daggers(class_id)
			)
			var is_rest: bool = (not class_id.is_empty() and cfg != null and not is_oh_dagger_ok and not bool(InventoryService.can_class_equip(class_id, cfg).get("ok", false)))
			widget.set_slot_data(cfg, inst, hint, false, "", Color.WHITE, false, class_id, is_rest, "")
			if cfg != null:
				visual_ids[slot_key] = cfg.item_id
				if cfg.max_durability > 0:
					dur_cur_sum += clampi(inst.durability, 0, cfg.max_durability)
					dur_max_sum += cfg.max_durability
					if inst.durability <= 0:
						any_broken = true
		else:
			if slot_key == "offhand" and wielding_2h:
				widget.clear_slot("2H")
			else:
				widget.clear_slot()

	if _rig != null:
		var norm_race: String = race_id.to_lower() if not race_id.is_empty() else "human"
		if norm_race != _last_race_id:
			_last_race_id = norm_race
			_rig.apply_race(_last_race_id)
		if visual_ids != _last_equipped_ids:
			_last_equipped_ids = visual_ids.duplicate()
			_rig.apply_equipped_items(_last_equipped_ids)

	var dur_pct: int = int(roundf(100.0 * float(dur_cur_sum) / float(dur_max_sum))) if dur_max_sum > 0 else 100
	var stats_sig: String = "%d|%d|%d|%d|%d|%d|%d|%d" % [max_hp, 1 if uses_mana else 0, max_mana, bonus_dmg, bonus_def, bonus_hp, dur_pct, 1 if any_broken else 0]
	if stats_sig != _last_stats_sig:
		_last_stats_sig = stats_sig
		_stat_hp_lbl.text = "Max HP: %d" % max_hp
		_stat_res_lbl.text = ("Max MP: %d" % max_mana) if uses_mana else "Res: Cooldowns"
		_stat_dmg_lbl.text = "Gear DMG: +%d" % bonus_dmg
		_stat_def_lbl.text = "Gear DEF: +%d" % bonus_def
		_stat_bhp_lbl.text = "Gear HP: +%d" % bonus_hp
		_stat_dur_lbl.text = "Durability: %d%%" % dur_pct
		var dur_col: Color = UiThemeFactory.COL_DANGER if (any_broken or dur_pct <= 20) else (UiThemeFactory.COL_AMBER if dur_pct <= 50 else UiThemeFactory.COL_TEXT_PRIMARY)
		_stat_dur_lbl.add_theme_color_override(&"font_color", dur_col)
