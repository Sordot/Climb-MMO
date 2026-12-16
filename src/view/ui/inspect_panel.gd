class_name InspectPanel
extends CanvasLayer
## Read-only server-authoritative Player Inspect panel (Slice 0.6c).
## Displays target peer's class, level, computed combat stats, and all 6 equipped slots with hover tooltips.

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var _stats_label: Label = $Panel/VBox/StatsLabel
@onready var _equip_box: VBoxContainer = $Panel/VBox/EquipBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(func() -> void:
		_close_btn.release_focus()
		visible = false
	)


func show_inspect(payload: Dictionary) -> void:
	TooltipOverlay.hide_now()
	if _title_label == null:
		return

	var pid: int = int(payload.get("peer_id", 0))
	var cls_name: String = str(payload.get("class_name", "Adventurer"))
	var lv: int = int(payload.get("level", 1))
	var ghost_tag: String = " [GHOST]" if bool(payload.get("is_ghost", false)) else ""
	_title_label.text = "Inspect: P%d — Lv %d %s%s" % [pid, lv, cls_name, ghost_tag]

	var max_hp: int = int(roundf(float(payload.get("max_hp", 100.0))))
	var uses_mana: bool = bool(payload.get("uses_mana", false))
	var max_mana: int = int(roundf(float(payload.get("max_mana", 0.0))))
	var b_hp: int = int(roundf(float(payload.get("bonus_hp", 0.0))))
	var b_dmg: int = int(roundf(float(payload.get("bonus_damage", 0.0))))
	var b_def: int = int(roundf(float(payload.get("bonus_defense", 0.0))))
	var mana_str: String = "  |  Max Mana: %d" % max_mana if uses_mana else ""
	_stats_label.text = "Max HP: %d%s\nGear Bonuses: +%d DMG  |  +%d DEF  |  +%d HP" % [max_hp, mana_str, b_dmg, b_def, b_hp]

	for child: Node in _equip_box.get_children():
		child.queue_free()

	var eq_dict: Dictionary = payload.get("equipped", {}) as Dictionary
	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		var lbl: Label = Label.new()
		lbl.add_theme_font_size_override(&"font_size", 12)
		var slot_data: Dictionary = eq_dict.get(slot_key, {}) as Dictionary
		if not slot_data.is_empty():
			var inst: ItemInstance = ItemInstance.from_dict(slot_data)
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			if cfg != null:
				var broken_tag: String = " [BROKEN]" if (cfg.max_durability > 0 and inst.durability <= 0) else ""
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
		else:
			lbl.text = "%s: (Empty)" % slot_key.capitalize()
			lbl.modulate = Color(0.55, 0.58, 0.65, 1.0)
		_equip_box.add_child(lbl)

	visible = true
