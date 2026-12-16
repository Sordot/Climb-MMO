class_name InspectPanel
extends CanvasLayer
## Read-only server-authoritative Player Inspect panel (Slice 0.6d polished).
## Uses standardized zero-overflow item rows with row-wide TooltipOverlay hover support.

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Panel/VBox/Header/CloseButton
@onready var _stats_card: PanelContainer = $Panel/VBox/StatsCard
@onready var _stats_label: Label = $Panel/VBox/StatsCard/StatsLabel
@onready var _equip_card: PanelContainer = $Panel/VBox/EquipCard
@onready var _equip_box: VBoxContainer = $Panel/VBox/EquipCard/EquipVBox/EquipBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_stats_card)
	UiThemeFactory.style_section_card(_equip_card)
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
	var ghost_tag: String = "  [GHOST]" if bool(payload.get("is_ghost", false)) else ""
	_title_label.text = "Inspect: P%d  ·  Lv %d %s%s" % [pid, lv, cls_name, ghost_tag]

	var max_hp: int = int(roundf(float(payload.get("max_hp", 100.0))))
	var uses_mana: bool = bool(payload.get("uses_mana", false))
	var max_mana: int = int(roundf(float(payload.get("max_mana", 0.0))))
	var b_hp: int = int(roundf(float(payload.get("bonus_hp", 0.0))))
	var b_dmg: int = int(roundf(float(payload.get("bonus_damage", 0.0))))
	var b_def: int = int(roundf(float(payload.get("bonus_defense", 0.0))))
	var mana_str: String = "   |   Max Mana: %d" % max_mana if uses_mana else ""
	_stats_label.text = "Max HP: %d%s\nGear Bonuses: +%d DMG   ·   +%d DEF   ·   +%d HP" % [max_hp, mana_str, b_dmg, b_def, b_hp]

	for child: Node in _equip_box.get_children():
		child.queue_free()

	var eq_dict: Dictionary = payload.get("equipped", {}) as Dictionary
	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		var slot_data: Dictionary = eq_dict.get(slot_key, {}) as Dictionary
		if not slot_data.is_empty():
			var inst: ItemInstance = ItemInstance.from_dict(slot_data)
			var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
			var row: PanelContainer = UiThemeFactory.create_item_row(cfg, inst, slot_key.capitalize())
			_equip_box.add_child(row)
		else:
			var empty_row: PanelContainer = UiThemeFactory.create_item_row(null, null, slot_key.capitalize(), "", false, Callable(), "", UiThemeFactory.COL_GOLD, true)
			_equip_box.add_child(empty_row)

	visible = true
