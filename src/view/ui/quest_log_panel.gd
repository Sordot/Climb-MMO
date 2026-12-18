class_name QuestLogPanel
extends CanvasLayer
## WoW-style two-pane Quest Log panel (L hotkey, Slice 0.13).
## Strictly pre-pooled (10 active quest rows, 5 objective labels, 4 guaranteed + 4 choice ItemSlotWidgets),
## zero queue_free() churn, with Track/Untrack toggle and safe 2-click Abandon confirmation.

signal abandon_quest_requested(quest_id: String)
signal toggle_track_requested(quest_id: String)

const MAX_LIST_ROWS: int = CharacterRecord.MAX_ACTIVE_QUESTS
const MAX_OBJ_ROWS: int = 5
const MAX_REWARD_SLOTS: int = 4

class QuestRowSlot extends RefCounted:
	var btn: Button = null
	var star_lbl: Label = null
	var title_lbl: Label = null
	var status_lbl: Label = null
	var quest_id: String = ""

var _quests_payload: Dictionary = {}
var _tracked_ids: Array[String] = []
var _selected_quest_id: String = ""
var _viewer_class_id: String = "knight"
var _abandon_armed_quest_id: String = ""

var _row_pool: Array[QuestRowSlot] = []
var _obj_labels: Array[Label] = []
var _guaranteed_slots: Array[ItemSlotWidget] = []
var _choice_slots: Array[ItemSlotWidget] = []

var _sb_row_normal: StyleBoxFlat = null
var _sb_row_selected: StyleBoxFlat = null
var _sb_row_hover: StyleBoxFlat = null

@onready var _header_icon: TextureRect = $Panel/VBox/Header/HeaderIcon
@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _count_label: Label = $Panel/VBox/Header/CountLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _list_card: PanelContainer = $Panel/VBox/BodySplit/ListCard
@onready var _list_header: Label = $Panel/VBox/BodySplit/ListCard/ListVBox/ListHeader
@onready var _quest_list: VBoxContainer = $Panel/VBox/BodySplit/ListCard/ListVBox/ListScroll/QuestList
@onready var _empty_label: Label = $Panel/VBox/BodySplit/ListCard/ListVBox/ListScroll/QuestList/EmptyLabel
@onready var _detail_card: PanelContainer = $Panel/VBox/BodySplit/DetailCard
@onready var _detail_title: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/QuestTitleLabel
@onready var _detail_meta: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/QuestMetaLabel
@onready var _summary_label: RichTextLabel = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/SummaryLabel
@onready var _obj_header: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/ObjHeader
@onready var _obj_list: VBoxContainer = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/ObjList
@onready var _rew_header_row: HBoxContainer = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/RewHeaderRow
@onready var _rew_header: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/RewHeaderRow/RewHeader
@onready var _xp_label: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/RewHeaderRow/XpLabel
@onready var _gold_icon: TextureRect = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/RewHeaderRow/GoldIcon
@onready var _gold_label: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/RewHeaderRow/GoldLabel
@onready var _guaranteed_slots_box: HBoxContainer = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/GuaranteedSlots
@onready var _choice_preview_label: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/ChoicePreviewLabel
@onready var _choice_slots_box: HBoxContainer = $Panel/VBox/BodySplit/DetailCard/DetailVBox/DetailScroll/DetailContent/ChoiceSlots
@onready var _track_button: Button = $Panel/VBox/BodySplit/DetailCard/DetailVBox/ActionRow/TrackButton
@onready var _abandon_button: Button = $Panel/VBox/BodySplit/DetailCard/DetailVBox/ActionRow/AbandonButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_list_card)
	UiThemeFactory.style_section_card(_detail_card)
	UiThemeFactory.apply_bold_font(_title_label, 14)
	UiThemeFactory.apply_bold_font(_detail_title, 14)
	UiThemeFactory.apply_bold_font(_list_header, 11)
	UiThemeFactory.apply_bold_font(_obj_header, 11)
	UiThemeFactory.apply_bold_font(_rew_header, 11)
	_title_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_count_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
	_list_header.add_theme_color_override(&"font_color", Color(0.74, 0.84, 0.96, 1.0))
	_empty_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
	_detail_meta.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
	_xp_label.add_theme_color_override(&"font_color", Color(0.76, 0.62, 1.0, 1.0))
	_gold_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_choice_preview_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_header_icon.texture = UiThemeFactory.get_ui_icon("icon_scroll")
	_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()

	_sb_row_normal = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 6, 4)
	_sb_row_selected = UiThemeFactory.make_box(Color(0.15, 0.18, 0.27, 0.98), UiThemeFactory.COL_GOLD, 1, 4, 6, 4)
	_sb_row_hover = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 6, 4)

	_build_pools()

	_close_button.pressed.connect(func() -> void: visible = false)
	_track_button.pressed.connect(_on_track_pressed)
	_abandon_button.pressed.connect(_on_abandon_pressed)
	visibility_changed.connect(func() -> void:
		_abandon_armed_quest_id = ""
		if not visible:
			TooltipOverlay.hide_now()
		else:
			_refresh_all()
	)
	_refresh_all()


func _build_pools() -> void:
	for i: int in range(MAX_LIST_ROWS):
		var slot: QuestRowSlot = QuestRowSlot.new()
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0.0, 28.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.visible = false
		btn.add_theme_stylebox_override(&"normal", _sb_row_normal)
		btn.add_theme_stylebox_override(&"hover", _sb_row_hover)
		btn.add_theme_stylebox_override(&"pressed", _sb_row_selected)

		var hbox: HBoxContainer = HBoxContainer.new()
		hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		hbox.offset_left = 6.0
		hbox.offset_right = -6.0
		hbox.add_theme_constant_override(&"separation", 5)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hbox)

		var star: Label = Label.new()
		star.text = "★"
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star.add_theme_font_size_override(&"font_size", 10)
		star.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(star)

		var tlbl: Label = Label.new()
		tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tlbl.clip_text = true
		tlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tlbl.add_theme_font_size_override(&"font_size", 11)
		hbox.add_child(tlbl)

		var slbl: Label = Label.new()
		slbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(slbl, 9)
		hbox.add_child(slbl)

		var cap_i: int = i
		btn.pressed.connect(func() -> void: _on_quest_row_selected(cap_i))
		_quest_list.add_child(btn)

		slot.btn = btn
		slot.star_lbl = star
		slot.title_lbl = tlbl
		slot.status_lbl = slbl
		_row_pool.append(slot)

	for _i: int in range(MAX_OBJ_ROWS):
		var olbl: Label = Label.new()
		olbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		olbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		olbl.add_theme_font_size_override(&"font_size", 11)
		olbl.visible = false
		_obj_list.add_child(olbl)
		_obj_labels.append(olbl)

	for i: int in range(MAX_REWARD_SLOTS):
		var gslot: ItemSlotWidget = ItemSlotWidget.new("", i)
		gslot.visible = false
		_guaranteed_slots_box.add_child(gslot)
		_guaranteed_slots.append(gslot)

		var cslot: ItemSlotWidget = ItemSlotWidget.new("", i)
		cslot.visible = false
		_choice_slots_box.add_child(cslot)
		_choice_slots.append(cslot)


func update_quests(payload: Dictionary, tracked_ids: Array[String]) -> void:
	_quests_payload = payload
	_tracked_ids = tracked_ids.duplicate()
	var active_dict: Dictionary = payload.get("active", {}) as Dictionary
	if _selected_quest_id.is_empty() or not active_dict.has(_selected_quest_id):
		_selected_quest_id = ""
		_abandon_armed_quest_id = ""
		for qid_val: Variant in active_dict.keys():
			_selected_quest_id = str(qid_val)
			break
	if visible:
		_refresh_all()


func set_viewer_class_id(class_id: String) -> void:
	_viewer_class_id = class_id
	if visible:
		_refresh_detail()


func _refresh_all() -> void:
	var active_dict: Dictionary = _quests_payload.get("active", {}) as Dictionary
	var max_active: int = int(_quests_payload.get("max_active", CharacterRecord.MAX_ACTIVE_QUESTS))
	_count_label.text = "Active: %d / %d" % [active_dict.size(), max_active]

	var ordered_ids: Array[String] = []
	for cfg: QuestConfig in QuestRegistry.get_all_quests():
		if cfg != null and active_dict.has(cfg.quest_id):
			ordered_ids.append(cfg.quest_id)
	for qid_val: Variant in active_dict.keys():
		var qid: String = str(qid_val)
		if not ordered_ids.has(qid):
			ordered_ids.append(qid)

	_empty_label.visible = ordered_ids.is_empty()

	for i: int in range(MAX_LIST_ROWS):
		var slot: QuestRowSlot = _row_pool[i]
		if i < ordered_ids.size():
			var qid: String = ordered_ids[i]
			var cfg: QuestConfig = QuestRegistry.get_quest(qid)
			var entry: Dictionary = active_dict[qid] as Dictionary
			var prog: Array = entry.get("progress", []) as Array
			var ready: bool = _is_quest_ready_from_payload(cfg, prog)
			slot.quest_id = qid
			slot.star_lbl.visible = _tracked_ids.has(qid)
			slot.title_lbl.text = "[%d] %s" % [cfg.level if cfg != null else 1, cfg.title if cfg != null else qid]
			slot.title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if qid == _selected_quest_id else UiThemeFactory.COL_TEXT_PRIMARY)
			if ready:
				slot.status_lbl.text = "Ready"
				slot.status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
			else:
				slot.status_lbl.text = _format_compact_progress(cfg, prog)
				slot.status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
			slot.btn.add_theme_stylebox_override(&"normal", _sb_row_selected if qid == _selected_quest_id else _sb_row_normal)
			slot.btn.visible = true
		else:
			slot.quest_id = ""
			slot.btn.visible = false

	_refresh_detail()


func _refresh_detail() -> void:
	var active_dict: Dictionary = _quests_payload.get("active", {}) as Dictionary
	var cfg: QuestConfig = QuestRegistry.get_quest(_selected_quest_id) if active_dict.has(_selected_quest_id) else null
	if cfg == null:
		_detail_title.text = "No Quest Selected"
		_detail_title.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		_detail_meta.text = "Accept quests from Sanctuary Hub NPCs to track your climb."
		_summary_label.text = ""
		_obj_header.visible = false
		_rew_header_row.visible = false
		_guaranteed_slots_box.visible = false
		_choice_preview_label.visible = false
		_choice_slots_box.visible = false
		_track_button.disabled = true
		_abandon_button.disabled = true
		_abandon_button.text = "Abandon"
		for ol: Label in _obj_labels:
			ol.visible = false
		for gs: ItemSlotWidget in _guaranteed_slots:
			gs.clear_slot()
			gs.visible = false
		for cs: ItemSlotWidget in _choice_slots:
			cs.clear_slot()
			cs.visible = false
		return

	var entry: Dictionary = active_dict[_selected_quest_id] as Dictionary
	var prog: Array = entry.get("progress", []) as Array
	var ready: bool = _is_quest_ready_from_payload(cfg, prog)

	_detail_title.text = cfg.title
	_detail_title.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if ready else UiThemeFactory.COL_GOLD)
	var turnin_name: String = DialogueRegistry.get_npc_display_name(cfg.turn_in_npc_id)
	_detail_meta.text = "Level %d  ·  Turn in: %s%s" % [cfg.level, turnin_name, "  (Ready!)" if ready else ""]
	_summary_label.text = cfg.summary

	_obj_header.visible = true
	for i: int in range(MAX_OBJ_ROWS):
		var olbl: Label = _obj_labels[i]
		if i < cfg.objectives.size() and cfg.objectives[i] != null:
			var obj: QuestObjective = cfg.objectives[i]
			var req: int = maxi(1, obj.required_count)
			var cur: int = mini(req, int(prog[i])) if i < prog.size() else 0
			var done: bool = cur >= req
			olbl.text = "%s%s (%d / %d)" % ["[✓] " if done else "• ", obj.get_display_label(), cur, req]
			olbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if done else UiThemeFactory.COL_TEXT_PRIMARY)
			olbl.visible = true
		else:
			olbl.visible = false

	_rew_header_row.visible = true
	_xp_label.text = "+%d XP" % cfg.reward_xp
	_xp_label.visible = cfg.reward_xp > 0
	_gold_label.text = "+%dg" % cfg.reward_gold
	_gold_label.visible = cfg.reward_gold > 0
	_gold_icon.visible = cfg.reward_gold > 0

	var g_cnt: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = _guaranteed_slots[i]
		if i < cfg.guaranteed_items.size() and cfg.guaranteed_items[i] != null:
			var rew: QuestRewardEntry = cfg.guaranteed_items[i]
			var icfg: ItemConfig = ItemRegistry.get_item(rew.item_id)
			if icfg != null:
				var restricted: bool = icfg.is_equippable() and not bool(InventoryService.can_class_equip(_viewer_class_id, icfg).get("ok", false))
				slot.set_slot_data(icfg, null, "Guaranteed Quest Reward", false, "%d" % rew.quantity if rew.quantity > 1 else "", Color.WHITE, false, _viewer_class_id, restricted)
				slot.visible = true
				g_cnt += 1
				continue
		slot.clear_slot()
		slot.visible = false
	_guaranteed_slots_box.visible = g_cnt > 0

	var c_cnt: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = _choice_slots[i]
		if i < cfg.choice_items.size() and cfg.choice_items[i] != null:
			var crew: QuestRewardEntry = cfg.choice_items[i]
			var cicfg: ItemConfig = ItemRegistry.get_item(crew.item_id)
			if cicfg != null:
				var restricted: bool = cicfg.is_equippable() and not bool(InventoryService.can_class_equip(_viewer_class_id, cicfg).get("ok", false))
				slot.set_slot_data(cicfg, null, "Choose-1 Quest Reward", false, "%d" % crew.quantity if crew.quantity > 1 else "", Color.WHITE, false, _viewer_class_id, restricted)
				slot.visible = true
				c_cnt += 1
				continue
		slot.clear_slot()
		slot.visible = false
	_choice_preview_label.visible = c_cnt > 0
	_choice_slots_box.visible = c_cnt > 0

	_track_button.disabled = false
	_track_button.text = "Untrack Quest" if _tracked_ids.has(_selected_quest_id) else "Track Quest"
	_abandon_button.disabled = false
	if _abandon_armed_quest_id == _selected_quest_id:
		_abandon_button.text = "Confirm Abandon?"
		_abandon_button.add_theme_color_override(&"font_color", UiThemeFactory.COL_DANGER)
	else:
		_abandon_button.text = "Abandon"
		_abandon_button.remove_theme_color_override(&"font_color")


func _on_quest_row_selected(idx: int) -> void:
	if idx < 0 or idx >= _row_pool.size():
		return
	var qid: String = _row_pool[idx].quest_id
	if qid.is_empty():
		return
	if qid != _selected_quest_id:
		_selected_quest_id = qid
		_abandon_armed_quest_id = ""
		_refresh_all()


func _on_track_pressed() -> void:
	if _selected_quest_id.is_empty():
		return
	toggle_track_requested.emit(_selected_quest_id)


func _on_abandon_pressed() -> void:
	if _selected_quest_id.is_empty():
		return
	if _abandon_armed_quest_id != _selected_quest_id:
		_abandon_armed_quest_id = _selected_quest_id
		_refresh_detail()
		return
	var target: String = _selected_quest_id
	_abandon_armed_quest_id = ""
	abandon_quest_requested.emit(target)


static func _is_quest_ready_from_payload(cfg: QuestConfig, prog: Array) -> bool:
	if cfg == null:
		return false
	for i: int in range(cfg.objectives.size()):
		var obj: QuestObjective = cfg.objectives[i]
		if obj == null:
			continue
		var cur: int = int(prog[i]) if i < prog.size() else 0
		if cur < maxi(1, obj.required_count):
			return false
	return true


static func _format_compact_progress(cfg: QuestConfig, prog: Array) -> String:
	if cfg == null or cfg.objectives.is_empty():
		return ""
	var total_cur: int = 0
	var total_req: int = 0
	for i: int in range(cfg.objectives.size()):
		var obj: QuestObjective = cfg.objectives[i]
		if obj == null:
			continue
		var req: int = maxi(1, obj.required_count)
		var cur: int = mini(req, int(prog[i])) if i < prog.size() else 0
		total_cur += cur
		total_req += req
	return "%d/%d" % [total_cur, total_req]
