class_name CombatHud
extends CanvasLayer
## Client-only unified obsidian-and-gold Combat HUD & Boss Health Frame (Slice 0.10 M3).
## Preserves 100% of dirty-checking caches and eliminates status-row queue_free() churn
## via pre-pooled StatusChip widgets for both the player unit frame and Sunken Den boss bar.

signal toggle_inventory_requested()
signal toggle_map_requested()
signal toggle_crafting_requested()
signal toggle_talents_requested()
signal toggle_quests_requested()
signal utility_item_pinned(item_id: String)
signal utility_slot_activated()
signal utility_slot_cleared()
signal potion_item_pinned(item_id: String)
signal potion_slot_activated()
signal potion_slot_cleared()

const SLOT_SIZE_PX: float = 36.0
const STATUS_CHIP_POOL_SIZE: int = 6
const SETTINGS_PATH: String = "user://client_settings.cfg"


## Lightweight drag-and-drop + click catcher layered over the [G] Utility Quick-Use Slot.
## Supports Bag -> [G] pinning AND dragging [G] off the hotbar to clear the pin cleanly.
class UtilityDropArea extends Control:
	signal item_dropped(item_id: String)
	signal left_clicked()
	signal right_clicked()
	signal dragged_off_to_unpin()
	signal drag_highlight_changed(state: int) ## 0 = idle, 1 = valid, -1 = invalid

	var get_pinned_id_cb: Callable = Callable()
	var _is_drag_source: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_BEGIN:
			var data: Variant = get_viewport().gui_get_drag_data() if get_viewport() != null else null
			var st: int = _eval_utility_drag(data)
			if st != 0:
				drag_highlight_changed.emit(st)
		elif what == NOTIFICATION_DRAG_END:
			drag_highlight_changed.emit(0)
			if _is_drag_source:
				_is_drag_source = false
				var vp: Viewport = get_viewport()
				if vp != null and not get_global_rect().has_point(vp.get_mouse_position()):
					dragged_off_to_unpin.emit()

	func _eval_utility_drag(data: Variant) -> int:
		if not (data is Dictionary):
			return 0
		var d: Dictionary = data as Dictionary
		var dtype: String = str(d.get("type", ""))
		var src: String = str(d.get("source_container", ""))
		if dtype != "bag_item" and not (dtype == "item_drag" and src == "bag"):
			return 0
		var iid: String = str(d.get("item_id", ""))
		if iid.is_empty():
			return 0
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg == null:
			return 0
		return 1 if cfg.is_utility_quickslot_eligible() else -1

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if not get_pinned_id_cb.is_valid():
			return null
		var iid: String = str(get_pinned_id_cb.call())
		if iid.is_empty():
			return null
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg == null:
			return null
		TooltipOverlay.hide_now()
		_is_drag_source = true
		set_drag_preview(ItemSlotWidget.make_drag_preview(cfg, 1, false))
		return {
			"type": "item_drag",
			"source_container": "hud_utility",
			"slot_index": -1,
			"slot_key": "",
			"instance_uid": 0,
			"item_id": iid,
			"quantity": 1,
			"is_bop": false,
			"shift_held": false,
		}

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		var st: int = _eval_utility_drag(data)
		if st != 0:
			drag_highlight_changed.emit(st)
		return st == 1

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		drag_highlight_changed.emit(0)
		if not (data is Dictionary):
			return
		var iid: String = str((data as Dictionary).get("item_id", ""))
		if not iid.is_empty():
			item_dropped.emit(iid)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if not mb.pressed:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				left_clicked.emit()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				accept_event()
				right_clicked.emit()


## Drag-and-drop + click catcher layered over the [Q] Potion Slot.
## Accepts any combat POTION-lane item from Bag to pin; right-click or drag off hotbar clears pin to auto-select.
class PotionDropArea extends Control:
	signal potion_dropped(item_id: String)
	signal left_clicked()
	signal right_clicked()
	signal dragged_off_to_unpin()
	signal drag_highlight_changed(state: int) ## 0 = idle, 1 = valid, -1 = invalid

	var get_pinned_id_cb: Callable = Callable()
	var _is_drag_source: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_BEGIN:
			var data: Variant = get_viewport().gui_get_drag_data() if get_viewport() != null else null
			var st: int = _eval_potion_drag(data)
			if st != 0:
				drag_highlight_changed.emit(st)
		elif what == NOTIFICATION_DRAG_END:
			drag_highlight_changed.emit(0)
			if _is_drag_source:
				_is_drag_source = false
				var vp: Viewport = get_viewport()
				if vp != null and not get_global_rect().has_point(vp.get_mouse_position()):
					dragged_off_to_unpin.emit()

	func _eval_potion_drag(data: Variant) -> int:
		if not (data is Dictionary):
			return 0
		var d: Dictionary = data as Dictionary
		var dtype: String = str(d.get("type", ""))
		var src: String = str(d.get("source_container", ""))
		if dtype != "bag_item" and not (dtype == "item_drag" and src == "bag"):
			return 0
		var iid: String = str(d.get("item_id", ""))
		if iid.is_empty():
			return 0
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg == null:
			return 0
		return 1 if (cfg.is_combat_potion() and cfg.heal_amount > 0.0) else -1

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if not get_pinned_id_cb.is_valid():
			return null
		var iid: String = str(get_pinned_id_cb.call())
		if iid.is_empty():
			return null
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg == null:
			return null
		TooltipOverlay.hide_now()
		_is_drag_source = true
		set_drag_preview(ItemSlotWidget.make_drag_preview(cfg, 1, false))
		return {
			"type": "item_drag",
			"source_container": "hud_potion",
			"slot_index": -1,
			"slot_key": "",
			"instance_uid": 0,
			"item_id": iid,
			"quantity": 1,
			"is_bop": false,
			"shift_held": false,
		}

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		var st: int = _eval_potion_drag(data)
		if st != 0:
			drag_highlight_changed.emit(st)
		return st == 1

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		drag_highlight_changed.emit(0)
		if not (data is Dictionary):
			return
		var iid: String = str((data as Dictionary).get("item_id", ""))
		if not iid.is_empty():
			potion_dropped.emit(iid)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if not mb.pressed:
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				left_clicked.emit()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				accept_event()
				right_clicked.emit()


## Subtle 10% tick notches over the XP bar (zero extra nodes or idle redraws).
class XpNotchOverlay extends Control:
	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or size.x < 20.0:
			return
		var col: Color = Color(0.03, 0.04, 0.07, 0.42)
		for i: int in range(1, 10):
			var x: float = floorf(size.x * (float(i) / 10.0))
			draw_line(Vector2(x, 1.0), Vector2(x, size.y - 1.0), col, 1.0)


## Pre-pooled compact obsidian buff/debuff chip (zero queue_free()/Label.new() churn).
class StatusChip extends PanelContainer:
	var cfg: StatusEffectConfig = null
	var rem_sec: float = 0.0
	var stacks: int = 1
	var hovered: bool = false
	var code_lbl: Label = null
	var time_lbl: Label = null
	var sweep_bar: ColorRect = null
	var _last_accent_rgba: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(48.0, 17.0)
		visible = false

	func build_ui() -> void:
		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override(&"separation", 1)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(vbox)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 4)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(row)

		code_lbl = Label.new()
		code_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(code_lbl, 9)
		UiThemeFactory.apply_hud_outline(code_lbl, 1)
		row.add_child(code_lbl)

		time_lbl = Label.new()
		time_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		time_lbl.add_theme_font_size_override(&"font_size", 9)
		time_lbl.add_theme_color_override(&"font_color", Color(0.86, 0.90, 0.96, 0.95))
		row.add_child(time_lbl)

		var track: ColorRect = ColorRect.new()
		track.custom_minimum_size = Vector2(0.0, 2.0)
		track.color = Color(0.08, 0.10, 0.14, 0.9)
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(track)

		sweep_bar = ColorRect.new()
		sweep_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
		sweep_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(sweep_bar)

		mouse_entered.connect(func() -> void:
			hovered = true
			if cfg != null:
				TooltipOverlay.show_status(cfg, rem_sec, stacks)
		)
		mouse_exited.connect(func() -> void:
			hovered = false
			TooltipOverlay.hide_now()
		)

	func update_data(p_cfg: StatusEffectConfig, code: String, col: Color, p_rem: float, dur: float, p_stacks: int) -> void:
		cfg = p_cfg
		rem_sec = maxf(0.0, p_rem)
		stacks = p_stacks
		var rgba: int = col.to_rgba32()
		if rgba != _last_accent_rgba:
			_last_accent_rgba = rgba
			var sb: StyleBoxFlat = UiThemeFactory.make_box(
				Color(0.055, 0.065, 0.095, 0.95),
				Color(col.r, col.g, col.b, 0.90),
				1, 3, 5, 2
			)
			sb.border_width_left = 3
			add_theme_stylebox_override(&"panel", sb)
			code_lbl.add_theme_color_override(&"font_color", col.lightened(0.18))
			sweep_bar.color = col
		code_lbl.text = "%sx%d" % [code, stacks] if stacks > 1 else code
		if rem_sec >= 60.0:
			time_lbl.text = "%dm" % int(ceilf(rem_sec / 60.0))
		else:
			time_lbl.text = "%.1fs" % rem_sec
		var frac: float = clampf(rem_sec / maxf(0.1, dur), 0.0, 1.0)
		sweep_bar.anchor_right = frac
		visible = true
		if hovered and cfg != null:
			TooltipOverlay.show_status(cfg, rem_sec, stacks)

	func clear_chip() -> void:
		if hovered:
			hovered = false
			TooltipOverlay.hide_now()
		cfg = null
		visible = false


var _class_config: ClassConfig = null
var _local_peer_id: int = 0
var _talent_ranks: Dictionary = {}
var _equip_bonus_damage: float = 0.0
var _equipped_weapon: ItemConfig = null
var _equipped_offhand_weapon: ItemConfig = null
var _hovered_slot_idx: int = -1
var _hovered_potion_slot: bool = false
var _hovered_utility_slot: bool = false
var _pinned_utility_item_id: String = ""
var _utility_count: int = 0
var _gadget_cd_rem: float = 0.0
var _triage_cd_rem: float = 0.0
var _utility_targeting_active: bool = false
var _utility_drag_state: int = 0
var _pinned_potion_item_id: String = ""
var _effective_potion_item_id: String = "health_potion"
var _effective_potion_count: int = -1
var _potion_drag_state: int = 0
var _potion_drop_area: PotionDropArea = null
var _last_bag_snapshot: Array = []
var _last_local_is_ghost: bool = false
var _last_utility_cd_text: String = ""
var _last_utility_count: int = -1
var _last_utility_dim: int = -1
var _last_utility_sb: StyleBoxFlat = null
var _utility_drop_area: UtilityDropArea = null
var _sb_drop_invalid: StyleBoxFlat = null
var _last_player_status_sig: String = ""
var _last_boss_status_sig: String = ""

# Dirty-check caches (zero 30 Hz theme/text/allocation churn in apply_snapshot).
var _resolved_cache_dirty: bool = true
var _cached_slot_cooldowns: PackedFloat32Array = PackedFloat32Array()
var _cached_class_id: String = ""
var _cached_level: int = -1
var _last_header_text: String = ""
var _last_header_color: Color = Color.TRANSPARENT
var _last_hp_int: int = -1
var _last_max_hp_int: int = -1
var _last_shield_int: int = -1
var _last_mana_int: int = -1
var _last_max_mana_int: int = -1
var _last_xp: int = -1
var _last_xp_next: int = -1
var _last_xp_level: int = -1
var _last_gold: int = -1
var _last_cast_text: String = ""
var _last_slot_cd_text: Array[String] = []
var _last_slot_oom: Array[int] = []
var _last_slot_dim: Array[int] = []
var _last_slot_sb: Array[StyleBoxFlat] = []
var _last_potion_cd_text: String = ""
var _last_potion_count: int = -1
var _last_potion_dim: int = -1
var _last_potion_sb: StyleBoxFlat = null
var _last_boss_title: String = ""
var _last_boss_phase: int = -1
var _last_boss_hp_text: String = ""
var _last_boss_aggro_text: String = ""
var _last_boss_alert_text: String = ""

# Cached slot & frame styles
var _sb_normal: StyleBoxFlat = null
var _sb_hover: StyleBoxFlat = null
var _sb_glow_gold: StyleBoxFlat = null
var _sb_glow_violet: StyleBoxFlat = null
var _sb_glow_cyan: StyleBoxFlat = null
var _sb_glow_ember: StyleBoxFlat = null
var _sb_pip_active: StyleBoxFlat = null
var _sb_pip_p2: StyleBoxFlat = null
var _sb_pip_inactive: StyleBoxFlat = null

@onready var _boss_container: Control = $TopCenterBoss
@onready var _boss_panel: PanelContainer = $TopCenterBoss/BossPanel
@onready var _boss_skull_icon: TextureRect = $TopCenterBoss/BossPanel/VBox/BossHeaderRow/BossSkullIcon
@onready var _boss_title_label: Label = $TopCenterBoss/BossPanel/VBox/BossHeaderRow/BossTitleLabel
@onready var _phase_pip_1: PanelContainer = $TopCenterBoss/BossPanel/VBox/BossHeaderRow/PhasePip1
@onready var _phase_pip_2: PanelContainer = $TopCenterBoss/BossPanel/VBox/BossHeaderRow/PhasePip2
@onready var _boss_hp_bar: ProgressBar = $TopCenterBoss/BossPanel/VBox/BossHpBar
@onready var _boss_hp_label: Label = $TopCenterBoss/BossPanel/VBox/BossHpBar/BossHpLabel
@onready var _boss_alert_panel: PanelContainer = $TopCenterBoss/BossPanel/VBox/BossAlertPanel
@onready var _boss_alert_label: Label = $TopCenterBoss/BossPanel/VBox/BossAlertPanel/BossAlertLabel
@onready var _boss_aggro_label: Label = $TopCenterBoss/BossPanel/VBox/BossMetaRow/BossAggroLabel
@onready var _boss_status_row: HBoxContainer = $TopCenterBoss/BossPanel/VBox/BossMetaRow/BossStatusRow

@onready var _main_panel: PanelContainer = $BottomDock/CenterWrap/Panel
@onready var _player_status_row: HBoxContainer = $BottomDock/CenterWrap/Panel/VBox/PlayerStatusRow
@onready var _header_label: Label = $BottomDock/CenterWrap/Panel/VBox/TopStrip/HeaderLabel
@onready var _gold_icon: TextureRect = $BottomDock/CenterWrap/Panel/VBox/TopStrip/GoldIcon
@onready var _gold_label: Label = $BottomDock/CenterWrap/Panel/VBox/TopStrip/GoldLabel
@onready var _map_button: Button = $BottomDock/CenterWrap/Panel/VBox/TopStrip/MapButton
@onready var _craft_button: Button = $BottomDock/CenterWrap/Panel/VBox/TopStrip/CraftButton
@onready var _talent_button: Button = $BottomDock/CenterWrap/Panel/VBox/TopStrip/TalentButton
@onready var _quest_button: Button = $BottomDock/CenterWrap/Panel/VBox/TopStrip/QuestButton
@onready var _bag_button: Button = $BottomDock/CenterWrap/Panel/VBox/TopStrip/BagButton
@onready var _crest_frame: PanelContainer = $BottomDock/CenterWrap/Panel/VBox/UnitRow/CrestFrame
@onready var _class_crest_rect: TextureRect = $BottomDock/CenterWrap/Panel/VBox/UnitRow/CrestFrame/ClassCrestRect
@onready var _hp_bar: ProgressBar = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/HpBar
@onready var _shield_overlay: ColorRect = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/HpBar/ShieldOverlay
@onready var _hp_label: Label = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/HpBar/HpLabel
@onready var _mana_bar: ProgressBar = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/ManaBar
@onready var _mana_label: Label = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/ManaBar/ManaLabel
@onready var _xp_bar: ProgressBar = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/XpBar
@onready var _xp_label: Label = $BottomDock/CenterWrap/Panel/VBox/UnitRow/BarsVBox/XpBar/XpLabel
@onready var _cast_bar: ProgressBar = $BottomDock/CenterWrap/Panel/VBox/CastBar
@onready var _cast_label: Label = $BottomDock/CenterWrap/Panel/VBox/CastBar/CastLabel
@onready var _hotbar_box: HBoxContainer = $BottomDock/CenterWrap/Panel/VBox/Hotbar
@onready var _potion_slot: Panel = $BottomDock/CenterWrap/Panel/VBox/Hotbar/PotionSlot
@onready var _potion_icon: TextureRect = $BottomDock/CenterWrap/Panel/VBox/Hotbar/PotionSlot/IconRect
@onready var _potion_cd_fill: ColorRect = $BottomDock/CenterWrap/Panel/VBox/Hotbar/PotionSlot/CooldownFill
@onready var _potion_key_lbl: Label = $BottomDock/CenterWrap/Panel/VBox/Hotbar/PotionSlot/KeyLabel
@onready var _potion_count_lbl: Label = $BottomDock/CenterWrap/Panel/VBox/Hotbar/PotionSlot/CountLabel
@onready var _potion_cd_lbl: Label = $BottomDock/CenterWrap/Panel/VBox/Hotbar/PotionSlot/CooldownLabel
@onready var _utility_slot: Panel = $BottomDock/CenterWrap/Panel/VBox/Hotbar/UtilitySlot
@onready var _utility_icon: TextureRect = $BottomDock/CenterWrap/Panel/VBox/Hotbar/UtilitySlot/IconRect
@onready var _utility_cd_fill: ColorRect = $BottomDock/CenterWrap/Panel/VBox/Hotbar/UtilitySlot/CooldownFill
@onready var _utility_key_lbl: Label = $BottomDock/CenterWrap/Panel/VBox/Hotbar/UtilitySlot/KeyLabel
@onready var _utility_count_lbl: Label = $BottomDock/CenterWrap/Panel/VBox/Hotbar/UtilitySlot/CountLabel
@onready var _utility_cd_lbl: Label = $BottomDock/CenterWrap/Panel/VBox/Hotbar/UtilitySlot/CooldownLabel

var _slot_panels: Array[Panel] = []
var _slot_icons: Array[TextureRect] = []
var _slot_keys: Array[Label] = []
var _slot_costs: Array[Label] = []
var _slot_cd_fills: Array[ColorRect] = []
var _slot_cd_labels: Array[Label] = []
var _player_status_pool: Array[StatusChip] = []
var _boss_status_pool: Array[StatusChip] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return

	visible = false
	UiThemeFactory.apply_theme(self)
	_build_slot_styles()
	_style_unit_and_boss_frames()
	_style_progress_bar(_hp_bar, Color(0.80, 0.20, 0.24, 1.0), Color(0.98, 0.42, 0.44, 0.35))
	_style_progress_bar(_mana_bar, Color(0.20, 0.50, 0.94, 1.0), Color(0.55, 0.80, 1.0, 0.35))
	_style_progress_bar(_xp_bar, Color(0.54, 0.34, 0.90, 1.0), Color(0.78, 0.62, 1.0, 0.30))
	_style_progress_bar(_cast_bar, Color(0.92, 0.62, 0.18, 1.0), Color(1.0, 0.88, 0.46, 0.40))
	_style_progress_bar(_boss_hp_bar, Color(0.78, 0.16, 0.44, 1.0), Color(1.0, 0.42, 0.72, 0.38))

	# Segmented 10% XP bar notches (zero idle redraws).
	if _xp_bar != null:
		var notches: XpNotchOverlay = XpNotchOverlay.new()
		notches.name = "XpNotchOverlay"
		notches.set_anchors_preset(Control.PRESET_FULL_RECT)
		notches.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_xp_bar.add_child(notches)
		_xp_bar.move_child(notches, 0)

	_boss_container.visible = false
	_boss_alert_panel.visible = false
	_cast_bar.visible = false
	_shield_overlay.visible = false

	UiThemeFactory.apply_bold_font(_header_label, 10)
	UiThemeFactory.apply_bold_font(_boss_title_label, 12)
	UiThemeFactory.apply_bold_font(_boss_alert_label, 10)
	UiThemeFactory.apply_bold_font(_boss_hp_label, 10)
	for lbl: Control in [_header_label, _hp_label, _mana_label, _xp_label, _cast_label, _boss_title_label, _boss_hp_label, _boss_alert_label, _boss_aggro_label, _gold_label]:
		UiThemeFactory.apply_hud_outline(lbl, 2)
	var mini_btn_sb: StyleBoxFlat = UiThemeFactory.make_box(Color(0.10, 0.125, 0.18, 0.94), Color(0.32, 0.38, 0.50, 0.90), 1, 3, 4, 1)
	var mini_btn_hv: StyleBoxFlat = UiThemeFactory.make_box(Color(0.18, 0.22, 0.32, 0.98), UiThemeFactory.COL_GOLD, 1, 3, 4, 1)
	for btn: Button in [_map_button, _craft_button, _talent_button, _quest_button, _bag_button]:
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_stylebox_override(&"normal", mini_btn_sb)
		btn.add_theme_stylebox_override(&"hover", mini_btn_hv)
		UiThemeFactory.apply_bold_font(btn, 9)

	if _gold_icon != null:
		_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
	if _boss_skull_icon != null:
		_boss_skull_icon.texture = FloorMapCanvas.get_map_icon("boss")

	_map_button.pressed.connect(func() -> void: _map_button.release_focus(); toggle_map_requested.emit())
	_craft_button.pressed.connect(func() -> void: _craft_button.release_focus(); toggle_crafting_requested.emit())
	_talent_button.pressed.connect(func() -> void: _talent_button.release_focus(); toggle_talents_requested.emit())
	_quest_button.pressed.connect(func() -> void: _quest_button.release_focus(); toggle_quests_requested.emit())
	_bag_button.pressed.connect(func() -> void: _bag_button.release_focus(); toggle_inventory_requested.emit())

	_cache_hotbar_nodes()
	_setup_potion_slot()
	_setup_utility_slot()
	_init_status_pools()
	set_process(false)


func _style_unit_and_boss_frames() -> void:
	if _main_panel != null:
		var main_sb: StyleBoxFlat = UiThemeFactory.make_box(
			Color(0.048, 0.058, 0.088, 0.95),
			Color(0.46, 0.42, 0.30, 0.94),
			2, 5, 7, 5
		)
		_main_panel.add_theme_stylebox_override(&"panel", main_sb)
	if _crest_frame != null:
		var crest_sb: StyleBoxFlat = UiThemeFactory.make_box(
			Color(0.032, 0.040, 0.062, 0.98),
			Color(0.66, 0.56, 0.30, 0.92),
			1, 4, 1, 1
		)
		_crest_frame.add_theme_stylebox_override(&"panel", crest_sb)
	if _boss_panel != null:
		var boss_sb: StyleBoxFlat = UiThemeFactory.make_box(
			Color(0.065, 0.042, 0.078, 0.95),
			Color(0.78, 0.24, 0.46, 0.96),
			2, 5, 9, 4
		)
		boss_sb.border_width_top = 2
		_boss_panel.add_theme_stylebox_override(&"panel", boss_sb)
	if _boss_alert_panel != null:
		_boss_alert_panel.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.20, 0.06, 0.14, 0.92), Color(0.96, 0.42, 0.84, 0.90), 1, 3, 6, 1)
		)
	_sb_pip_active = UiThemeFactory.make_box(Color(0.26, 0.14, 0.18, 0.96), Color(1.0, 0.78, 0.32, 0.96), 1, 3, 4, 0)
	_sb_pip_p2 = UiThemeFactory.make_box(Color(0.32, 0.08, 0.26, 0.98), Color(1.0, 0.34, 0.82, 0.98), 1, 3, 4, 0)
	_sb_pip_inactive = UiThemeFactory.make_box(Color(0.07, 0.07, 0.10, 0.85), Color(0.26, 0.24, 0.32, 0.72), 1, 3, 4, 0)
	for pip: PanelContainer in [_phase_pip_1, _phase_pip_2]:
		if pip != null:
			pip.add_theme_stylebox_override(&"panel", _sb_pip_inactive)
			var plbl: Label = pip.get_node_or_null("Lbl") as Label
			if plbl != null:
				UiThemeFactory.apply_bold_font(plbl, 8)


func _init_status_pools() -> void:
	for i: int in range(STATUS_CHIP_POOL_SIZE):
		var pchip: StatusChip = StatusChip.new()
		pchip.name = "PlayerStatusChip_%d" % i
		_player_status_row.add_child(pchip)
		pchip.build_ui()
		_player_status_pool.append(pchip)

		var bchip: StatusChip = StatusChip.new()
		bchip.name = "BossStatusChip_%d" % i
		_boss_status_row.add_child(bchip)
		bchip.build_ui()
		_boss_status_pool.append(bchip)


func _build_slot_styles() -> void:
	_sb_normal = UiThemeFactory.make_box(Color(0.055, 0.068, 0.102, 0.96), Color(0.30, 0.35, 0.48, 0.92), 1, 4, 0, 0)
	_sb_hover = UiThemeFactory.make_box(Color(0.10, 0.13, 0.19, 0.98), Color(0.62, 0.78, 1.0, 0.98), 2, 4, 0, 0)
	_sb_glow_gold = UiThemeFactory.make_box(Color(0.16, 0.13, 0.05, 0.98), Color(1.0, 0.84, 0.28, 1.0), 2, 4, 0, 0)
	_sb_glow_violet = UiThemeFactory.make_box(Color(0.14, 0.07, 0.18, 0.98), Color(0.84, 0.56, 1.0, 1.0), 2, 4, 0, 0)
	_sb_glow_cyan = UiThemeFactory.make_box(Color(0.06, 0.15, 0.20, 0.98), Color(0.36, 0.92, 1.0, 1.0), 2, 4, 0, 0)
	_sb_glow_ember = UiThemeFactory.make_box(Color(0.18, 0.08, 0.04, 0.98), Color(1.0, 0.54, 0.18, 1.0), 2, 4, 0, 0)
	_sb_drop_invalid = UiThemeFactory.make_box(Color(0.22, 0.055, 0.065, 0.96), UiThemeFactory.COL_DANGER, 2, 4, 0, 0)


func _style_progress_bar(bar: ProgressBar, fill_color: Color, top_bevel: Color) -> void:
	if bar == null:
		return
	bar.modulate = Color.WHITE
	var bg_sb: StyleBoxFlat = UiThemeFactory.make_box(Color(0.032, 0.040, 0.064, 0.96), Color(0.28, 0.33, 0.44, 0.92), 1, 3, 0, 0)
	bar.add_theme_stylebox_override(&"background", bg_sb)
	var fill_sb: StyleBoxFlat = UiThemeFactory.make_box(fill_color, top_bevel, 0, 3, 0, 0)
	fill_sb.border_width_top = 1
	bar.add_theme_stylebox_override(&"fill", fill_sb)


func set_local_peer_id(peer_id: int) -> void:
	_local_peer_id = peer_id


func set_talent_ranks(ranks: Dictionary) -> void:
	_talent_ranks = ranks.duplicate()
	_resolved_cache_dirty = true


func set_equip_bonus_damage(bonus_dmg: float) -> void:
	if not is_equal_approx(_equip_bonus_damage, bonus_dmg):
		_equip_bonus_damage = bonus_dmg
		_resolved_cache_dirty = true


func set_equipped_weapon(weapon_cfg: ItemConfig, offhand_weapon_cfg: ItemConfig = null) -> void:
	if _equipped_weapon != weapon_cfg or _equipped_offhand_weapon != offhand_weapon_cfg:
		_equipped_weapon = weapon_cfg
		_equipped_offhand_weapon = offhand_weapon_cfg
		_resolved_cache_dirty = true
		if _hovered_slot_idx == 0:
			_on_skill_slot_hovered(0)


func get_active_class_id() -> String:
	return _class_config.class_id if _class_config != null else _cached_class_id


func _rebuild_resolved_skill_cache() -> void:
	_cached_slot_cooldowns.resize(PlayerCombatState.SKILL_SLOT_COUNT)
	for i: int in range(PlayerCombatState.SKILL_SLOT_COUNT):
		var total: float = 1.0
		if _class_config != null:
			var skill: SkillConfig = _class_config.get_skill_in_slot(i)
			if skill != null:
				var resolved: Dictionary = PlayerCombatState.compute_resolved_skill_stats(
					skill,
					_class_config.class_id,
					_talent_ranks,
					_equip_bonus_damage,
					_equipped_weapon,
					_equipped_offhand_weapon
				)
				total = maxf(0.15, float(resolved.get("cooldown", skill.cooldown)))
		_cached_slot_cooldowns[i] = total
	_resolved_cache_dirty = false


func _cache_hotbar_nodes() -> void:
	_slot_panels.clear()
	_slot_icons.clear()
	_slot_keys.clear()
	_slot_costs.clear()
	_slot_cd_fills.clear()
	_slot_cd_labels.clear()

	for i: int in range(PlayerCombatState.SKILL_SLOT_COUNT):
		var slot_node: Panel = _hotbar_box.get_node_or_null("Slot%d" % i) as Panel
		if slot_node == null:
			continue
		slot_node.mouse_filter = Control.MOUSE_FILTER_PASS
		slot_node.add_theme_stylebox_override(&"panel", _sb_normal)
		var cap_slot: int = i
		slot_node.mouse_entered.connect(func() -> void:
			_hovered_slot_idx = cap_slot
			_on_skill_slot_hovered(cap_slot)
		)
		slot_node.mouse_exited.connect(func() -> void:
			if _hovered_slot_idx == cap_slot:
				_hovered_slot_idx = -1
			TooltipOverlay.hide_now()
		)

		var icon_rect: TextureRect = slot_node.get_node("IconRect") as TextureRect
		var k_lbl: Label = slot_node.get_node("KeyLabel") as Label
		var cost_lbl: Label = slot_node.get_node("CostLabel") as Label
		var cd_fill: ColorRect = slot_node.get_node("CooldownFill") as ColorRect
		var cd_lbl: Label = slot_node.get_node("CooldownLabel") as Label

		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		UiThemeFactory.apply_bold_font(k_lbl, 8)
		UiThemeFactory.apply_hud_outline(k_lbl, 2)
		k_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

		UiThemeFactory.apply_bold_font(cost_lbl, 9)
		UiThemeFactory.apply_hud_outline(cost_lbl, 2)

		UiThemeFactory.apply_bold_font(cd_lbl, 13)
		UiThemeFactory.apply_hud_outline(cd_lbl, 2)

		_slot_panels.append(slot_node)
		_slot_icons.append(icon_rect)
		_slot_keys.append(k_lbl)
		_slot_costs.append(cost_lbl)
		_slot_cd_fills.append(cd_fill)
		_slot_cd_labels.append(cd_lbl)
		_last_slot_cd_text.append("")
		_last_slot_oom.append(-1)
		_last_slot_dim.append(-1)
		_last_slot_sb.append(_sb_normal)


func _setup_potion_slot() -> void:
	if _potion_slot == null:
		return
	_potion_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	_potion_slot.add_theme_stylebox_override(&"panel", _sb_normal)
	_potion_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for c: Control in [_potion_icon, _potion_cd_fill, _potion_key_lbl, _potion_count_lbl, _potion_cd_lbl]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE

	UiThemeFactory.apply_bold_font(_potion_key_lbl, 8)
	UiThemeFactory.apply_hud_outline(_potion_key_lbl, 2)
	_potion_key_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

	UiThemeFactory.apply_bold_font(_potion_count_lbl, 9)
	UiThemeFactory.apply_hud_outline(_potion_count_lbl, 2)

	UiThemeFactory.apply_bold_font(_potion_cd_lbl, 13)
	UiThemeFactory.apply_hud_outline(_potion_cd_lbl, 2)

	_potion_drop_area = PotionDropArea.new()
	_potion_drop_area.name = "PotionDropArea"
	_potion_drop_area.get_pinned_id_cb = func() -> String: return _pinned_potion_item_id
	_potion_slot.add_child(_potion_drop_area)
	_potion_drop_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_potion_drop_area.potion_dropped.connect(func(iid: String) -> void:
		pin_potion_item(iid, true)
	)
	_potion_drop_area.drag_highlight_changed.connect(func(st: int) -> void:
		if _potion_drag_state != st:
			_potion_drag_state = st
			_refresh_potion_slot_appearance()
	)
	_potion_drop_area.left_clicked.connect(func() -> void:
		potion_slot_activated.emit()
	)
	_potion_drop_area.right_clicked.connect(func() -> void:
		if not _pinned_potion_item_id.is_empty():
			clear_potion_pin(true)
	)
	_potion_drop_area.dragged_off_to_unpin.connect(func() -> void:
		if not _pinned_potion_item_id.is_empty():
			clear_potion_pin(true)
	)
	_potion_drop_area.mouse_entered.connect(func() -> void:
		_hovered_potion_slot = true
		_refresh_potion_slot_appearance()
		_show_potion_tooltip()
	)
	_potion_drop_area.mouse_exited.connect(func() -> void:
		_hovered_potion_slot = false
		_refresh_potion_slot_appearance()
		TooltipOverlay.hide_now()
	)

	_load_pinned_potion_from_cfg()
	_refresh_potion_slot_appearance()


func _setup_utility_slot() -> void:
	if _utility_slot == null:
		return
	_utility_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	_utility_slot.add_theme_stylebox_override(&"panel", _sb_normal)
	_utility_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for c: Control in [_utility_icon, _utility_cd_fill, _utility_key_lbl, _utility_count_lbl, _utility_cd_lbl]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE

	UiThemeFactory.apply_bold_font(_utility_key_lbl, 8)
	UiThemeFactory.apply_hud_outline(_utility_key_lbl, 2)
	_utility_key_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

	UiThemeFactory.apply_bold_font(_utility_count_lbl, 9)
	UiThemeFactory.apply_hud_outline(_utility_count_lbl, 2)

	UiThemeFactory.apply_bold_font(_utility_cd_lbl, 13)
	UiThemeFactory.apply_hud_outline(_utility_cd_lbl, 2)

	_utility_drop_area = UtilityDropArea.new()
	_utility_drop_area.name = "UtilityDropArea"
	_utility_drop_area.get_pinned_id_cb = func() -> String: return _pinned_utility_item_id
	_utility_slot.add_child(_utility_drop_area)
	_utility_drop_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_utility_drop_area.item_dropped.connect(func(iid: String) -> void:
		pin_utility_item(iid, true)
	)
	_utility_drop_area.drag_highlight_changed.connect(func(st: int) -> void:
		if _utility_drag_state != st:
			_utility_drag_state = st
			_refresh_utility_slot_visuals()
	)
	_utility_drop_area.left_clicked.connect(func() -> void:
		utility_slot_activated.emit()
	)
	_utility_drop_area.right_clicked.connect(func() -> void:
		if not _pinned_utility_item_id.is_empty():
			clear_utility_item(true)
	)
	_utility_drop_area.dragged_off_to_unpin.connect(func() -> void:
		if not _pinned_utility_item_id.is_empty():
			clear_utility_item(true)
	)
	_utility_drop_area.mouse_entered.connect(func() -> void:
		_hovered_utility_slot = true
		_refresh_utility_slot_visuals()
		_show_utility_tooltip()
	)
	_utility_drop_area.mouse_exited.connect(func() -> void:
		_hovered_utility_slot = false
		_refresh_utility_slot_visuals()
		TooltipOverlay.hide_now()
	)

	_load_pinned_utility_from_cfg()
	_refresh_utility_slot_visuals()


func _is_bot_cli() -> bool:
	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for a: String in args:
		if a.strip_edges() == "--bot":
			return true
	return false


func _load_pinned_utility_from_cfg() -> void:
	if DisplayServer.get_name() == "headless" or _is_bot_cli():
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var saved_id: String = str(cfg.get_value("hud", "pinned_utility_item_id", ""))
	if not saved_id.is_empty():
		var item_cfg: ItemConfig = ItemRegistry.get_item(saved_id)
		if item_cfg != null and item_cfg.is_utility_quickslot_eligible():
			_pinned_utility_item_id = saved_id


func _save_pinned_utility_to_cfg() -> void:
	if DisplayServer.get_name() == "headless" or _is_bot_cli():
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("hud", "pinned_utility_item_id", _pinned_utility_item_id)
	cfg.save(SETTINGS_PATH)


func pin_utility_item(item_id: String, save_cfg: bool = true) -> bool:
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or not cfg.is_utility_quickslot_eligible():
		return false
	_pinned_utility_item_id = item_id
	_last_utility_count = -1
	_last_utility_dim = -1
	_last_utility_cd_text = ""
	if save_cfg:
		_save_pinned_utility_to_cfg()
	_refresh_utility_slot_visuals()
	if _hovered_utility_slot:
		_show_utility_tooltip()
	utility_item_pinned.emit(item_id)
	return true


func clear_utility_item(save_cfg: bool = true) -> void:
	if _pinned_utility_item_id.is_empty():
		return
	_pinned_utility_item_id = ""
	_utility_count = 0
	_utility_targeting_active = false
	_last_utility_count = -1
	_last_utility_dim = -1
	_last_utility_cd_text = ""
	if save_cfg:
		_save_pinned_utility_to_cfg()
	_refresh_utility_slot_visuals()
	if _hovered_utility_slot:
		_show_utility_tooltip()
	utility_slot_cleared.emit()


func get_pinned_utility_item_id() -> String:
	return _pinned_utility_item_id


func get_utility_item_count() -> int:
	return _utility_count


func get_gadget_cooldown_remaining() -> float:
	return maxf(0.0, _gadget_cd_rem)


func get_triage_cooldown_remaining() -> float:
	return maxf(0.0, _triage_cd_rem)


func get_utility_cooldown_remaining() -> float:
	if _pinned_utility_item_id.is_empty():
		return 0.0
	var cfg: ItemConfig = ItemRegistry.get_item(_pinned_utility_item_id)
	if cfg == null:
		return 0.0
	if cfg.is_gadget():
		return maxf(0.0, _gadget_cd_rem)
	if cfg.is_first_aid_triage():
		return maxf(0.0, _triage_cd_rem)
	return 0.0


func get_utility_cooldown_max() -> float:
	if _pinned_utility_item_id.is_empty():
		return 1.0
	var cfg: ItemConfig = ItemRegistry.get_item(_pinned_utility_item_id)
	if cfg == null:
		return 1.0
	if cfg.is_gadget():
		return PlayerCombatState.GADGET_COOLDOWN_SEC
	if cfg.is_first_aid_triage():
		return PlayerCombatState.TRIAGE_COOLDOWN_SEC
	return 1.0


func set_utility_cooldowns(gadget_cd: float, triage_cd: float) -> void:
	_gadget_cd_rem = maxf(0.0, gadget_cd)
	_triage_cd_rem = maxf(0.0, triage_cd)
	var needs_tick: bool = _gadget_cd_rem > 0.01 or _triage_cd_rem > 0.01
	set_process(needs_tick)
	_refresh_utility_slot_visuals()


func set_utility_targeting_active(active: bool) -> void:
	if _utility_targeting_active == active:
		return
	_utility_targeting_active = active
	_refresh_utility_slot_visuals()


func _load_pinned_potion_from_cfg() -> void:
	if DisplayServer.get_name() == "headless" or _is_bot_cli():
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var saved_id: String = str(cfg.get_value("hud", "pinned_potion_item_id", ""))
	if not saved_id.is_empty():
		var item_cfg: ItemConfig = ItemRegistry.get_item(saved_id)
		if item_cfg != null and item_cfg.is_combat_potion() and item_cfg.heal_amount > 0.0:
			_pinned_potion_item_id = saved_id
			_effective_potion_item_id = saved_id


func _save_pinned_potion_to_cfg() -> void:
	if DisplayServer.get_name() == "headless" or _is_bot_cli():
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("hud", "pinned_potion_item_id", _pinned_potion_item_id)
	cfg.save(SETTINGS_PATH)


func pin_potion_item(item_id: String, save_cfg: bool = true) -> bool:
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or not cfg.is_combat_potion() or cfg.heal_amount <= 0.0:
		return false
	_pinned_potion_item_id = item_id
	if save_cfg:
		_save_pinned_potion_to_cfg()
	_resolve_effective_potion(_last_bag_snapshot)
	_refresh_potion_slot_appearance()
	if _hovered_potion_slot:
		_show_potion_tooltip()
	potion_item_pinned.emit(item_id)
	return true


func clear_potion_pin(save_cfg: bool = true) -> void:
	if _pinned_potion_item_id.is_empty():
		return
	_pinned_potion_item_id = ""
	if save_cfg:
		_save_pinned_potion_to_cfg()
	_resolve_effective_potion(_last_bag_snapshot)
	_refresh_potion_slot_appearance()
	if _hovered_potion_slot:
		_show_potion_tooltip()
	potion_slot_cleared.emit()


func get_pinned_potion_item_id() -> String:
	return _pinned_potion_item_id


func get_effective_potion_item_id() -> String:
	return _effective_potion_item_id


func get_effective_potion_count() -> int:
	return maxi(0, _effective_potion_count)


func get_main_panel_global_rect() -> Rect2:
	return _main_panel.get_global_rect() if (_main_panel != null and visible) else Rect2()


## Guardrail #3: Matches server InventoryService.consume_potion() priority 1:1 so [Q] always displays
## the exact combat potion icon & stack count that will actually fire (with auto-fallback when pinned hits 0).
func _resolve_effective_potion(bag_arr: Array) -> void:
	var counts_by_id: Dictionary = {}
	var first_avail_id: String = ""
	for item_val: Variant in bag_arr:
		if not (item_val is Dictionary):
			continue
		var d: Dictionary = item_val as Dictionary
		var iid: String = str(d.get("item_id", ""))
		if iid.is_empty():
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg == null or not cfg.is_combat_potion() or cfg.heal_amount <= 0.0:
			continue
		var qty_val: int = maxi(1, int(d.get("qty", d.get("quantity", 1))))
		counts_by_id[iid] = int(counts_by_id.get(iid, 0)) + qty_val
		if first_avail_id.is_empty():
			first_avail_id = iid

	if not _pinned_potion_item_id.is_empty() and int(counts_by_id.get(_pinned_potion_item_id, 0)) > 0:
		_effective_potion_item_id = _pinned_potion_item_id
		_effective_potion_count = int(counts_by_id[_pinned_potion_item_id])
	elif not first_avail_id.is_empty():
		_effective_potion_item_id = first_avail_id
		_effective_potion_count = int(counts_by_id[first_avail_id])
	else:
		_effective_potion_item_id = _pinned_potion_item_id if not _pinned_potion_item_id.is_empty() else "health_potion"
		_effective_potion_count = 0


func _refresh_potion_slot_appearance() -> void:
	if _potion_slot == null or DisplayServer.get_name() == "headless":
		return
	var cfg: ItemConfig = ItemRegistry.get_item(_effective_potion_item_id)
	if cfg == null:
		cfg = ItemRegistry.get_item("health_potion")
	if cfg != null and cfg.icon != null and _potion_icon.texture != cfg.icon:
		_potion_icon.texture = cfg.icon
	if _effective_potion_count >= 0 and _effective_potion_count != _last_potion_count:
		_last_potion_count = _effective_potion_count
		_potion_count_lbl.text = "x%d" % _effective_potion_count
		_potion_count_lbl.add_theme_color_override(
			&"font_color",
			UiThemeFactory.COL_DANGER if _effective_potion_count <= 0 else UiThemeFactory.COL_EMERALD
		)
	var pot_sb: StyleBoxFlat = _sb_glow_gold if _potion_drag_state == 1 else (_sb_drop_invalid if _potion_drag_state == -1 else (_sb_hover if _hovered_potion_slot else _sb_normal))
	if _last_potion_sb != pot_sb:
		_last_potion_sb = pot_sb
		_potion_slot.add_theme_stylebox_override(&"panel", pot_sb)


func _show_potion_tooltip() -> void:
	var cfg: ItemConfig = ItemRegistry.get_item(_effective_potion_item_id)
	if cfg == null:
		cfg = ItemRegistry.get_item("health_potion")
	if cfg == null:
		TooltipOverlay.hide_now()
		return
	var hint: String
	if _pinned_potion_item_id.is_empty():
		hint = "[Q] Drink (Auto-Select) · Drag any Potion here to pin"
	elif _effective_potion_item_id != _pinned_potion_item_id:
		var pin_cfg: ItemConfig = ItemRegistry.get_item(_pinned_potion_item_id)
		var pin_nm: String = pin_cfg.display_name if pin_cfg != null else _pinned_potion_item_id
		hint = "Fallback active (%s out of stock) · R-Click/Drag off: Unpin" % pin_nm
	else:
		hint = "[Q] Pinned Potion · R-Click or Drag off: Auto-Select"
	TooltipOverlay.show_item(cfg, null, hint)


func update_inventory_counts(bag_arr: Array) -> void:
	_last_bag_snapshot = bag_arr
	_resolve_effective_potion(bag_arr)
	_refresh_potion_slot_appearance()
	if _hovered_potion_slot:
		_show_potion_tooltip()
	if _pinned_utility_item_id.is_empty():
		_utility_count = 0
	else:
		var total: int = 0
		for item_val: Variant in bag_arr:
			var d: Dictionary = item_val as Dictionary
			if str(d.get("item_id", "")) == _pinned_utility_item_id:
				var qty_val: int = int(d.get("qty", d.get("quantity", 1)))
				total += maxi(1, qty_val)
		_utility_count = total
	_refresh_utility_slot_visuals()
	if _hovered_utility_slot:
		_show_utility_tooltip()


func _process(delta: float) -> void:
	if _gadget_cd_rem > 0.0:
		_gadget_cd_rem = maxf(0.0, _gadget_cd_rem - delta)
	if _triage_cd_rem > 0.0:
		_triage_cd_rem = maxf(0.0, _triage_cd_rem - delta)
	_refresh_utility_slot_visuals()
	if _gadget_cd_rem <= 0.0 and _triage_cd_rem <= 0.0:
		set_process(false)


func _show_utility_tooltip() -> void:
	if _pinned_utility_item_id.is_empty():
		TooltipOverlay.show_rich(
			"Utility Quick-Use Slot [G]",
			UiThemeFactory.COL_GOLD,
			"Quick-Use Slot  ·  Empty",
			[],
			["Drag or [b]Shift+Right-Click[/b] a Tinkering Gadget, Bandage, Cooked Meal, or Maintenance Kit from your Backpack to pin it here."],
			"Press [G] or Left-Click to activate",
			UiThemeFactory.COL_TEXT_MUTED,
			UiThemeFactory.COL_GOLD
		)
		return
	var cfg: ItemConfig = ItemRegistry.get_item(_pinned_utility_item_id)
	if cfg == null:
		TooltipOverlay.hide_now()
		return
	var hint: String = "[G] Aim & Throw/Place · R-Click: Unpin" if cfg.uses_world_targeting() else "[G] Use · R-Click: Unpin"
	TooltipOverlay.show_item(cfg, null, hint)


func _refresh_utility_slot_visuals() -> void:
	if _utility_slot == null or DisplayServer.get_name() == "headless":
		return
	if _pinned_utility_item_id.is_empty():
		if _utility_icon.visible:
			_utility_icon.visible = false
		if _utility_count_lbl.visible:
			_utility_count_lbl.visible = false
		if _utility_cd_fill.visible:
			_utility_cd_fill.visible = false
		if _utility_cd_lbl.visible:
			_utility_cd_lbl.visible = false
		var empty_sb: StyleBoxFlat = _sb_glow_gold if _utility_drag_state == 1 else (_sb_drop_invalid if _utility_drag_state == -1 else (_sb_hover if _hovered_utility_slot else _sb_normal))
		if _last_utility_sb != empty_sb:
			_last_utility_sb = empty_sb
			_utility_slot.add_theme_stylebox_override(&"panel", empty_sb)
		return

	var cfg: ItemConfig = ItemRegistry.get_item(_pinned_utility_item_id)
	if cfg != null and cfg.icon != null:
		if _utility_icon.texture != cfg.icon:
			_utility_icon.texture = cfg.icon
		if not _utility_icon.visible:
			_utility_icon.visible = true
	else:
		_utility_icon.visible = false

	var cd_rem: float = get_utility_cooldown_remaining()
	var cd_max: float = maxf(0.1, get_utility_cooldown_max())
	var on_cd: bool = cd_rem > 0.02
	if _utility_cd_fill.visible != on_cd:
		_utility_cd_fill.visible = on_cd
	if on_cd:
		var ratio: float = clampf(cd_rem / cd_max, 0.0, 1.0)
		var uh: float = SLOT_SIZE_PX * ratio
		_utility_cd_fill.size.y = uh
		_utility_cd_fill.position.y = SLOT_SIZE_PX - uh

	var show_cd_lbl: bool = cd_rem > 0.05
	if _utility_cd_lbl.visible != show_cd_lbl:
		_utility_cd_lbl.visible = show_cd_lbl
	if show_cd_lbl:
		var ucd_txt: String = "%.1f" % cd_rem
		if ucd_txt != _last_utility_cd_text:
			_last_utility_cd_text = ucd_txt
			_utility_cd_lbl.text = ucd_txt

	if not _utility_count_lbl.visible:
		_utility_count_lbl.visible = true
	if _utility_count != _last_utility_count:
		_last_utility_count = _utility_count
		_utility_count_lbl.text = "x%d" % _utility_count
		_utility_count_lbl.add_theme_color_override(
			&"font_color",
			UiThemeFactory.COL_DANGER if _utility_count <= 0 else UiThemeFactory.COL_EMERALD
		)

	var util_dim: int = 1 if (_last_local_is_ghost or on_cd or _utility_count <= 0) else 0
	if _last_utility_dim != util_dim:
		_last_utility_dim = util_dim
		_utility_icon.modulate = Color(0.42, 0.45, 0.54, 0.82) if util_dim == 1 else Color.WHITE

	var util_sb: StyleBoxFlat = _sb_glow_gold if _utility_drag_state == 1 else (_sb_drop_invalid if _utility_drag_state == -1 else (_sb_glow_ember if _utility_targeting_active else (_sb_hover if _hovered_utility_slot else _sb_normal)))
	if _last_utility_sb != util_sb:
		_last_utility_sb = util_sb
		_utility_slot.add_theme_stylebox_override(&"panel", util_sb)


func _on_skill_slot_hovered(slot_idx: int) -> void:
	if _class_config == null:
		return
	var skill: SkillConfig = _class_config.get_skill_in_slot(slot_idx)
	if skill == null:
		return
	var resolved: Dictionary = PlayerCombatState.compute_resolved_skill_stats(
		skill,
		_class_config.class_id,
		_talent_ranks,
		_equip_bonus_damage,
		_equipped_weapon,
		_equipped_offhand_weapon
	)
	TooltipOverlay.show_skill(skill, resolved, _class_config.uses_mana)


func set_class_config(cfg: ClassConfig) -> void:
	_class_config = cfg
	_resolved_cache_dirty = true
	if _class_config == null:
		return
	_cached_class_id = _class_config.class_id
	if _class_crest_rect != null:
		_class_crest_rect.texture = UiThemeFactory.get_class_crest(_cached_class_id)
		_class_crest_rect.visible = _class_crest_rect.texture != null

	var prev_mp_vis: bool = _mana_bar.visible
	_mana_bar.visible = _class_config.uses_mana
	if prev_mp_vis and not _mana_bar.visible and _main_panel != null:
		_main_panel.reset_size()
	var slot_count: int = mini(_slot_panels.size(), PlayerCombatState.SKILL_SLOT_COUNT)
	for i: int in range(slot_count):
		var skill: SkillConfig = _class_config.get_skill_in_slot(i)
		_slot_panels[i].visible = skill != null
		_last_slot_oom[i] = -1
		_last_slot_dim[i] = -1
		if skill == null:
			continue
		_slot_keys[i].text = skill.key_hint
		_slot_icons[i].texture = skill.icon
		var show_mp: bool = _class_config.uses_mana and i != 0 and skill.mana_cost > 0.0
		_slot_costs[i].visible = show_mp
		if show_mp:
			_slot_costs[i].text = "%d" % int(skill.mana_cost)


func apply_snapshot(snap: PlayerSnapshot) -> void:
	if not visible:
		return
	var prof_t0: int = Time.get_ticks_usec() if DevDebugOverlay.perf_spike_logging_enabled else 0

	if snap.class_id != _cached_class_id or snap.level != _cached_level:
		_cached_class_id = snap.class_id
		_cached_level = snap.level
		_resolved_cache_dirty = true
	if _resolved_cache_dirty or _cached_slot_cooldowns.size() < PlayerCombatState.SKILL_SLOT_COUNT:
		_rebuild_resolved_skill_cache()

	var cls_name: String = _class_config.display_name if _class_config != null else snap.class_id.capitalize()
	var next_header: String
	var next_header_col: Color
	if snap.is_ghost:
		next_header = "%s · GHOST [E] Corpse" % cls_name
		next_header_col = Color(0.58, 0.94, 1.0, 1.0)
	else:
		var combat_tag: String = " · COMBAT" if snap.in_combat else " · Safe"
		var block_tag: String = " [BLK]" if snap.is_blocking else ""
		var chi_tag: String = " [CHI]" if snap.chi_empowered else ""
		var stealth_tag: String = " [STL]" if snap.is_stealthed else ""
		next_header = "%s%s%s%s%s" % [cls_name, combat_tag, block_tag, chi_tag, stealth_tag]
		next_header_col = Color(0.78, 0.64, 1.0, 1.0) if snap.is_stealthed else (Color(1.0, 0.60, 0.36, 1.0) if snap.in_combat else Color(0.84, 0.92, 0.88, 1.0))
	if next_header != _last_header_text:
		_last_header_text = next_header
		_header_label.text = next_header
	if next_header_col != _last_header_color:
		_last_header_color = next_header_col
		_header_label.modulate = next_header_col

	var hp_i: int = int(roundf(snap.hp))
	var max_hp_i: int = int(roundf(snap.max_hp))
	var shield_i: int = int(roundf(snap.shield_hp))
	if hp_i != _last_hp_int or max_hp_i != _last_max_hp_int or shield_i != _last_shield_int:
		_last_hp_int = hp_i
		_last_max_hp_int = max_hp_i
		_last_shield_int = shield_i
		_hp_bar.max_value = maxf(1.0, snap.max_hp)
		_hp_bar.value = clampf(snap.hp, 0.0, snap.max_hp)
		var shield_suffix: String = "  (+%d Shield)" % shield_i if shield_i > 0 else ""
		_hp_label.text = "HP: %d / %d%s" % [hp_i, max_hp_i, shield_suffix]
		if shield_i > 0:
			_shield_overlay.visible = true
			var ratio: float = clampf(snap.shield_hp / maxf(1.0, snap.max_hp), 0.0, 1.0)
			_shield_overlay.size.x = _hp_bar.size.x * ratio
		else:
			_shield_overlay.visible = false

	var uses_mana: bool = _class_config != null and _class_config.uses_mana
	if _mana_bar.visible != uses_mana:
		_mana_bar.visible = uses_mana
		if not uses_mana and _main_panel != null:
			_main_panel.reset_size()
	if uses_mana:
		var mp_i: int = int(roundf(snap.mana))
		var max_mp_i: int = int(roundf(snap.max_mana))
		if mp_i != _last_mana_int or max_mp_i != _last_max_mana_int:
			_last_mana_int = mp_i
			_last_max_mana_int = max_mp_i
			_mana_bar.max_value = maxf(1.0, snap.max_mana)
			_mana_bar.value = clampf(snap.mana, 0.0, snap.max_mana)
			_mana_label.text = "MP: %d / %d" % [mp_i, max_mp_i]

	if snap.xp != _last_xp or snap.xp_to_next != _last_xp_next or snap.level != _last_xp_level:
		_last_xp = snap.xp
		_last_xp_next = snap.xp_to_next
		_last_xp_level = snap.level
		if snap.xp_to_next > 0:
			_xp_bar.max_value = float(snap.xp_to_next)
			_xp_bar.value = clampf(float(snap.xp), 0.0, float(snap.xp_to_next))
			_xp_label.text = "Lv %d · %d / %d XP" % [snap.level, snap.xp, snap.xp_to_next]
		else:
			_xp_bar.max_value = 1.0
			_xp_bar.value = 1.0
			_xp_label.text = "Lv %d · MAX" % snap.level

	if snap.gold != _last_gold:
		_last_gold = snap.gold
		_gold_label.text = "%dg" % snap.gold

	var show_cast: bool = snap.cast_progress > 0.001
	if _cast_bar.visible != show_cast:
		_cast_bar.visible = show_cast
		if not show_cast and _main_panel != null:
			_main_panel.reset_size()
	if show_cast:
		var pct_cast: int = int(roundf(clampf(snap.cast_progress, 0.0, 1.0) * 100.0))
		_cast_bar.value = snap.cast_progress * 100.0
		var next_cast_txt: String = "%s  (%d%%)" % [snap.channel_label, pct_cast]
		if _cast_label != null and next_cast_txt != _last_cast_text:
			_last_cast_text = next_cast_txt
			_cast_label.text = next_cast_txt

	var is_casting_pyro: bool = show_cast and snap.channel_label.contains("Pyroclasm")

	var slot_count: int = mini(PlayerCombatState.SKILL_SLOT_COUNT, _slot_panels.size())
	for i: int in range(slot_count):
		if not _slot_panels[i].visible:
			continue
		var skill: SkillConfig = _class_config.get_skill_in_slot(i) if _class_config != null else null
		var rem: float = float(snap.skill_cooldowns[i]) if i < snap.skill_cooldowns.size() else 0.0
		var total: float = _cached_slot_cooldowns[i]

		var on_cd: bool = rem > 0.02
		if _slot_cd_fills[i].visible != on_cd:
			_slot_cd_fills[i].visible = on_cd
		if on_cd:
			var ratio: float = clampf(rem / maxf(0.01, total), 0.0, 1.0)
			var h: float = SLOT_SIZE_PX * ratio
			_slot_cd_fills[i].size.y = h
			_slot_cd_fills[i].position.y = SLOT_SIZE_PX - h

		var show_cd_txt: bool = rem > 0.05
		if _slot_cd_labels[i].visible != show_cd_txt:
			_slot_cd_labels[i].visible = show_cd_txt
		if show_cd_txt:
			var cd_txt: String = "%.1f" % rem
			if cd_txt != _last_slot_cd_text[i]:
				_last_slot_cd_text[i] = cd_txt
				_slot_cd_labels[i].text = cd_txt

		var is_oom: bool = uses_mana and skill != null and i != 0 and skill.mana_cost > 0.0 and snap.mana < skill.mana_cost
		var oom_state: int = 1 if is_oom else 0
		if _slot_costs[i].visible and _last_slot_oom[i] != oom_state:
			_last_slot_oom[i] = oom_state
			_slot_costs[i].add_theme_color_override(
				&"font_color",
				UiThemeFactory.COL_DANGER if is_oom else Color(0.38, 0.88, 1.0, 1.0)
			)

		var dim_state: int = 1 if (snap.is_ghost or on_cd or is_oom) else 0
		if _last_slot_dim[i] != dim_state:
			_last_slot_dim[i] = dim_state
			_slot_icons[i].modulate = Color(0.42, 0.45, 0.54, 0.85) if dim_state == 1 else Color.WHITE

		var target_sb: StyleBoxFlat = _resolve_slot_glow(skill, snap, is_casting_pyro)
		if target_sb == null:
			target_sb = _sb_hover if _hovered_slot_idx == i else _sb_normal
		if _last_slot_sb[i] != target_sb:
			_last_slot_sb[i] = target_sb
			_slot_panels[i].add_theme_stylebox_override(&"panel", target_sb)

	if _potion_slot != null:
		var pot_on_cd: bool = snap.potion_cooldown > 0.02
		if _potion_cd_fill.visible != pot_on_cd:
			_potion_cd_fill.visible = pot_on_cd
		if pot_on_cd:
			var pot_ratio: float = clampf(snap.potion_cooldown / PlayerCombatState.POTION_COOLDOWN_SEC, 0.0, 1.0)
			var ph: float = SLOT_SIZE_PX * pot_ratio
			_potion_cd_fill.size.y = ph
			_potion_cd_fill.position.y = SLOT_SIZE_PX - ph

		var show_pot_lbl: bool = snap.potion_cooldown > 0.05
		if _potion_cd_lbl.visible != show_pot_lbl:
			_potion_cd_lbl.visible = show_pot_lbl
		if show_pot_lbl:
			var pcd_txt: String = "%.1f" % snap.potion_cooldown
			if pcd_txt != _last_potion_cd_text:
				_last_potion_cd_text = pcd_txt
				_potion_cd_lbl.text = pcd_txt

		var shown_pot_cnt: int = _effective_potion_count if _effective_potion_count >= 0 else snap.potion_count
		if shown_pot_cnt != _last_potion_count:
			_last_potion_count = shown_pot_cnt
			_potion_count_lbl.text = "x%d" % shown_pot_cnt
			_potion_count_lbl.add_theme_color_override(
				&"font_color",
				UiThemeFactory.COL_DANGER if shown_pot_cnt <= 0 else UiThemeFactory.COL_EMERALD
			)

		var pot_dim: int = 1 if (snap.is_ghost or pot_on_cd or shown_pot_cnt <= 0) else 0
		if _last_potion_dim != pot_dim:
			_last_potion_dim = pot_dim
			_potion_icon.modulate = Color(0.42, 0.45, 0.54, 0.82) if pot_dim == 1 else Color.WHITE

		var pot_sb: StyleBoxFlat = _sb_glow_gold if _potion_drag_state == 1 else (_sb_drop_invalid if _potion_drag_state == -1 else (_sb_hover if _hovered_potion_slot else _sb_normal))
		if _last_potion_sb != pot_sb:
			_last_potion_sb = pot_sb
			_potion_slot.add_theme_stylebox_override(&"panel", pot_sb)

	if _last_local_is_ghost != snap.is_ghost:
		_last_local_is_ghost = snap.is_ghost
		_refresh_utility_slot_visuals()

	_refresh_status_pool(_player_status_row, _player_status_pool, snap.statuses, true)
	if prof_t0 > 0:
		DevDebugOverlay.record_hud_usec(Time.get_ticks_usec() - prof_t0)


func _resolve_slot_glow(skill: SkillConfig, snap: PlayerSnapshot, is_casting_pyro: bool) -> StyleBoxFlat:
	if skill == null or snap.is_ghost:
		return null
	var sid: String = skill.skill_id
	if snap.chi_empowered and (sid == "monk_spirit_barrier" or sid == "monk_mending_pulse"):
		return _sb_glow_gold
	if snap.is_stealthed and (sid == "bandit_twin_daggers" or sid == "bandit_serrated_cut" or sid == "bandit_shadow_lunge"):
		return _sb_glow_violet
	if snap.is_blocking and sid == "knight_block":
		return _sb_glow_cyan
	if is_casting_pyro and sid == "wizard_pyroclasm":
		return _sb_glow_ember
	return null


func apply_boss_snapshot(boss_snap: EnemySnapshot) -> void:
	if _boss_container == null:
		return
	var prof_t0: int = Time.get_ticks_usec() if DevDebugOverlay.perf_spike_logging_enabled else 0
	if not visible or boss_snap == null or boss_snap.hp <= 0.0:
		if _boss_container.visible:
			_boss_container.visible = false
			_last_boss_title = ""
			_last_boss_phase = -1
			_last_boss_hp_text = ""
			_last_boss_aggro_text = ""
			_last_boss_alert_text = ""
			_refresh_status_pool(_boss_status_row, _boss_status_pool, [], false)
		if prof_t0 > 0:
			DevDebugOverlay.record_hud_usec(Time.get_ticks_usec() - prof_t0)
		return

	if not _boss_container.visible:
		_boss_container.visible = true

	var display_name: String = "Stoneback Matriarch" if boss_snap.mob_id == "stoneback_matriarch" else boss_snap.mob_id.capitalize()
	var phase_suffix: String = "  ·  ENRAGED" if boss_snap.boss_phase >= 2 else ""
	var next_btitle: String = "%s%s" % [display_name, phase_suffix]
	if next_btitle != _last_boss_title:
		_last_boss_title = next_btitle
		_boss_title_label.text = next_btitle
		_boss_title_label.modulate = Color(1.0, 0.50, 0.92, 1.0) if boss_snap.boss_phase >= 2 else Color(1.0, 0.86, 0.92, 1.0)

	if boss_snap.boss_phase != _last_boss_phase:
		_last_boss_phase = boss_snap.boss_phase
		if _phase_pip_1 != null:
			_phase_pip_1.add_theme_stylebox_override(&"panel", _sb_pip_active if boss_snap.boss_phase == 1 else _sb_pip_inactive)
		if _phase_pip_2 != null:
			_phase_pip_2.add_theme_stylebox_override(&"panel", _sb_pip_p2 if boss_snap.boss_phase >= 2 else _sb_pip_inactive)

	var pct: int = int(roundf(100.0 * clampf(boss_snap.hp / maxf(1.0, boss_snap.max_hp), 0.0, 1.0)))
	var next_bhp: String = "%d / %d  (%d%%)" % [int(roundf(boss_snap.hp)), int(roundf(boss_snap.max_hp)), pct]
	if next_bhp != _last_boss_hp_text:
		_last_boss_hp_text = next_bhp
		_boss_hp_bar.max_value = maxf(1.0, boss_snap.max_hp)
		_boss_hp_bar.value = clampf(boss_snap.hp, 0.0, boss_snap.max_hp)
		_boss_hp_label.text = next_bhp

	if _boss_aggro_label != null:
		var next_aggro: String
		var next_aggro_col: Color
		if boss_snap.target_peer_id > 0:
			var is_me: bool = _local_peer_id > 0 and boss_snap.target_peer_id == _local_peer_id
			var who: String = "YOU" if is_me else "P%d" % boss_snap.target_peer_id
			var tnt_suffix: String = " [TAUNTED %.1fs]" % boss_snap.taunt_remaining if boss_snap.taunt_remaining > 0.05 else ""
			next_aggro = "Aggro: %s%s" % [who, tnt_suffix]
			next_aggro_col = Color(1.0, 0.82, 0.25, 1.0) if is_me else Color(0.45, 0.88, 1.0, 1.0)
		else:
			next_aggro = "Aggro: Unengaged"
			next_aggro_col = Color(0.7, 0.74, 0.82, 1.0)
		if next_aggro != _last_boss_aggro_text:
			_last_boss_aggro_text = next_aggro
			_boss_aggro_label.text = next_aggro
			_boss_aggro_label.modulate = next_aggro_col

	_refresh_status_pool(_boss_status_row, _boss_status_pool, boss_snap.statuses, false)

	var next_alert: String = ""
	var next_alert_col: Color = Color.WHITE
	if boss_snap.ai_state == EnemyController.AIState.WINDUP and boss_snap.telegraph_kind == 3:
		next_alert = "CAVERN TREMOR INCOMING!  (Shield / Heal!)"
		next_alert_col = Color(1.0, 0.46, 0.96, 1.0)
	elif boss_snap.ai_state == EnemyController.AIState.WINDUP and boss_snap.telegraph_kind == 4:
		next_alert = "PHASE 2 TRANSITION — ADD SPAWNING!"
		next_alert_col = Color(0.94, 0.58, 1.0, 1.0)
	elif boss_snap.ai_state == EnemyController.AIState.WINDUP and boss_snap.telegraph_kind == 2:
		next_alert = "CRUSHING CHARGE — BLOCK / DODGE!"
		next_alert_col = Color(1.0, 0.56, 0.34, 1.0)
	elif boss_snap.ai_state == EnemyController.AIState.EVADE_RESET:
		next_alert = "BOSS EVADING / RESETTING"
		next_alert_col = Color(0.8, 0.86, 1.0, 1.0)
	if next_alert != _last_boss_alert_text:
		_last_boss_alert_text = next_alert
		_boss_alert_panel.visible = not next_alert.is_empty()
		if not next_alert.is_empty():
			_boss_alert_label.text = next_alert
			_boss_alert_label.modulate = next_alert_col
		elif _boss_panel != null:
			_boss_panel.reset_size()
	if prof_t0 > 0:
		DevDebugOverlay.record_hud_usec(Time.get_ticks_usec() - prof_t0)


## Zero-churn pre-pooled StatusChip refresh (replaces queue_free() / Label.new()).
func _refresh_status_pool(row: HBoxContainer, pool: Array[StatusChip], statuses: Array, is_player_row: bool) -> void:
	if row == null or pool.is_empty():
		return
	var sig_parts: PackedStringArray = PackedStringArray()
	var count: int = mini(statuses.size(), pool.size())
	for i: int in range(count):
		var arr: Array = statuses[i] as Array
		if arr.size() >= 4:
			var rem_val: float = float(arr[1])
			var rem_key: String = "%dm" % int(ceilf(rem_val / 60.0)) if rem_val >= 60.0 else "%.1f" % snappedf(rem_val, 0.1)
			sig_parts.append("%s:%s:%d" % [str(arr[0]), rem_key, int(arr[3])])
	var sig: String = "|".join(sig_parts)
	if is_player_row:
		if sig == _last_player_status_sig:
			return
		_last_player_status_sig = sig
	else:
		if sig == _last_boss_status_sig:
			return
		_last_boss_status_sig = sig

	var prev_vis: bool = row.visible
	row.visible = count > 0
	if is_player_row and prev_vis != row.visible and not row.visible and _main_panel != null:
		_main_panel.reset_size()
	elif not is_player_row and prev_vis != row.visible and not row.visible and _boss_panel != null:
		_boss_panel.reset_size()
	for i: int in range(pool.size()):
		var chip: StatusChip = pool[i]
		if i >= count:
			if chip.visible:
				chip.clear_chip()
			continue
		var arr: Array = statuses[i] as Array
		if arr.size() < 4:
			chip.clear_chip()
			continue
		var eid: String = str(arr[0])
		var rem: float = float(arr[1])
		var dur: float = maxf(0.1, float(arr[2]))
		var stacks: int = int(arr[3])
		var cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
		var code: String = cfg.badge_code if cfg != null else eid.left(3).to_upper()
		var col: Color = cfg.badge_color if cfg != null else Color(0.82, 0.86, 0.95, 1.0)
		chip.update_data(cfg, code, col, rem, dur, stacks)
