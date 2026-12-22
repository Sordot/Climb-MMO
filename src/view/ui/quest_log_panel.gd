class_name QuestLogPanel
extends CanvasLayer
## Redesigned 2-Tab Quest Log ([L] Menu — Slice 0.28).
## Left-anchored 568x498 frame matching CharacterSheetPanel (coexists side-by-side with [I]).
## Strictly pre-pooled / append-only widgets (zero queue_free() churn) with:
## - Tab 1: Floor-grouped Active quests, difficulty-colored level badges, clickable ★ HUD pins,
##          objective mini progress bars, Profession XP chips, pooled reward slots, & inline 2-step Abandon.
## - Tab 2: Climb Completion Journal with 5 per-floor progress bars & read-only completed quest lore/rewards.

signal abandon_quest_requested(quest_id: String)
signal toggle_track_requested(quest_id: String)

enum Tab {
	ACTIVE = 0,
	COMPLETED = 1,
}

const FLOOR_GROUPS: Array[Dictionary] = [
	{"id": "floor_1", "label": "Floor 1: Sanctuary"},
	{"id": "tutorials", "label": "Profession Tutorials"},
	{"id": "floor_2", "label": "Floor 2: Echoing Caverns"},
	{"id": "floor_3", "label": "Floor 3: Obsidian Vein & Den"},
	{"id": "floor_4", "label": "Floor 4: Fungal Wilds"},
]
const MAX_OBJ_ROWS: int = 5
const MAX_REWARD_SLOTS: int = 4
const MAX_PROF_XP_CHIPS: int = 4
const MIN_COMPLETED_ROW_POOL: int = 24


class FloorGroupSection extends RefCounted:
	var group_id: String = ""
	var label_text: String = ""
	var collapsed: bool = false
	var container: VBoxContainer = null
	var header_btn: Button = null
	var rows_box: VBoxContainer = null
	var row_pool: Array[ActiveQuestRow] = []


class ActiveQuestRow extends RefCounted:
	var quest_id: String = ""
	var panel: PanelContainer = null
	var pin_btn: Button = null
	var lv_lbl: Label = null
	var title_lbl: Label = null
	var status_lbl: Label = null
	var is_selected: bool = false
	var is_hovered: bool = false


class ObjectiveRowWidget extends RefCounted:
	var box: VBoxContainer = null
	var text_lbl: Label = null
	var bar: ProgressBar = null


class FloorProgressBarWidget extends RefCounted:
	var group_id: String = ""
	var box: VBoxContainer = null
	var hdr_lbl: Label = null
	var bar: ProgressBar = null
	var val_lbl: Label = null


class CompletedQuestRow extends RefCounted:
	var quest_id: String = ""
	var panel: PanelContainer = null
	var lv_lbl: Label = null
	var title_lbl: Label = null
	var group_lbl: Label = null
	var is_selected: bool = false
	var is_hovered: bool = false


static var _sb_tab_idle: StyleBoxFlat = null
static var _sb_tab_active: StyleBoxFlat = null
static var _sb_row_normal: StyleBoxFlat = null
static var _sb_row_hover: StyleBoxFlat = null
static var _sb_row_selected: StyleBoxFlat = null
static var _sb_group_hdr: StyleBoxFlat = null
static var _sb_prof_chip: StyleBoxFlat = null

var _is_headless: bool = false
var _ui_built: bool = false
var _active_tab: int = Tab.ACTIVE
var _quests_payload: Dictionary = {}
var _tracked_ids: Array[String] = []
var _selected_active_id: String = ""
var _selected_completed_id: String = ""
var _viewer_class_id: String = "knight"
var _player_level: int = 1
var _abandon_armed_quest_id: String = ""

# Tab 1 widgets
var _tab_active: Control = null
var _floor_sections: Dictionary = {} ## group_id -> FloorGroupSection
var _active_empty_lbl: Label = null
var _act_title_lbl: Label = null
var _act_meta_lbl: Label = null
var _act_summary_lbl: RichTextLabel = null
var _act_obj_hdr: Label = null
var _act_obj_rows: Array[ObjectiveRowWidget] = []
var _act_rew_hdr_row: HBoxContainer = null
var _act_xp_lbl: Label = null
var _act_gold_icon: TextureRect = null
var _act_gold_lbl: Label = null
var _act_prof_chips_box: HFlowContainer = null
var _act_prof_chips: Array[PanelContainer] = []
var _act_prof_chip_lbls: Array[Label] = []
var _act_guaranteed_box: HBoxContainer = null
var _act_guaranteed_slots: Array[ItemSlotWidget] = []
var _act_choice_lbl: Label = null
var _act_choice_box: HBoxContainer = null
var _act_choice_slots: Array[ItemSlotWidget] = []
var _track_btn: Button = null
var _abandon_btn: Button = null
var _abandon_confirm_box: HBoxContainer = null
var _abandon_confirm_btn: Button = null
var _abandon_cancel_btn: Button = null

# Tab 2 widgets
var _tab_completed: Control = null
var _floor_progress_bars: Dictionary = {} ## group_id -> FloorProgressBarWidget
var _comp_list_box: VBoxContainer = null
var _comp_empty_lbl: Label = null
var _comp_row_pool: Array[CompletedQuestRow] = []
var _comp_title_lbl: Label = null
var _comp_meta_lbl: Label = null
var _comp_story_lbl: RichTextLabel = null
var _comp_rew_lbl: Label = null
var _comp_prof_chips_box: HFlowContainer = null
var _comp_prof_chips: Array[PanelContainer] = []
var _comp_prof_chip_lbls: Array[Label] = []
var _comp_slots_box: HBoxContainer = null
var _comp_reward_slots: Array[ItemSlotWidget] = []

@onready var _root_panel: PanelContainer = $Panel
@onready var _header_icon: TextureRect = $Panel/RootVBox/HeaderRow/HeaderIcon
@onready var _title_label: Label = $Panel/RootVBox/HeaderRow/TitleLabel
@onready var _count_label: Label = $Panel/RootVBox/HeaderRow/CountLabel
@onready var _close_button: Button = $Panel/RootVBox/HeaderRow/CloseButton
@onready var _active_tab_btn: Button = $Panel/RootVBox/TabBar/ActiveTabBtn
@onready var _completed_tab_btn: Button = $Panel/RootVBox/TabBar/CompletedTabBtn
@onready var _body_host: MarginContainer = $Panel/RootVBox/BodyHost


static func _ensure_styles() -> void:
	if _sb_tab_idle != null or DisplayServer.get_name() == "headless":
		return
	_sb_tab_idle = UiThemeFactory.make_box(Color(0.085, 0.102, 0.148, 0.94), Color(0.24, 0.30, 0.42, 0.90), 1, 4, 8, 4)
	_sb_tab_active = UiThemeFactory.make_box(Color(0.165, 0.195, 0.285, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 8, 3)
	_sb_row_normal = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 5, 3)
	_sb_row_hover = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 5, 3)
	_sb_row_selected = UiThemeFactory.make_box(Color(0.16, 0.19, 0.28, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 4, 2)
	_sb_group_hdr = UiThemeFactory.make_box(Color(0.065, 0.080, 0.120, 0.96), Color(0.26, 0.32, 0.44, 0.85), 1, 3, 6, 3)
	_sb_prof_chip = UiThemeFactory.make_box(Color(0.09, 0.16, 0.14, 0.94), UiThemeFactory.COL_EMERALD, 1, 3, 6, 2)


## Canonical single-source-of-truth floor grouping across all 20 authored quests.
static func get_quest_floor_group(cfg: QuestConfig) -> String:
	if cfg == null:
		return "floor_1"
	var qid: String = cfg.quest_id
	var giver: String = cfg.giver_npc_id
	if qid.begins_with("tut_") or giver.begins_with("trainer_"):
		return "tutorials"
	if qid == "lair_of_the_matriarch" or giver in ["vanguard_captain_rhen", "crystal_assayer_kael", "trapped_miner_dobb"]:
		return "floor_3"
	if giver in ["echo_cartographer_orla", "camp_chef_bramble", "venom_scout_taren"]:
		return "floor_2"
	if giver in ["field_mycologist", "root_seer_senna", "stranded_prospector"]:
		return "floor_4"
	return "floor_1"


static func get_floor_group_label(group_id: String) -> String:
	for g: Dictionary in FLOOR_GROUPS:
		if str(g["id"]) == group_id:
			return str(g["label"])
	return "Floor 1: Sanctuary"


## Difficulty-colored level badge matching Slice 0.14e level ramp vs. player level.
static func get_level_difficulty_color(quest_level: int, player_level: int) -> Color:
	var diff: int = quest_level - maxi(1, player_level)
	if diff >= 3:
		return Color(1.0, 0.36, 0.36, 1.0)
	if diff >= 1:
		return Color(1.0, 0.68, 0.28, 1.0)
	if diff >= -1:
		return Color(0.98, 0.88, 0.44, 1.0)
	if diff >= -3:
		return Color(0.42, 0.90, 0.56, 1.0)
	return Color(0.58, 0.62, 0.70, 0.90)


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	visible = false
	if not _is_headless:
		_ensure_styles()
		UiThemeFactory.apply_theme(self)
		UiThemeFactory.apply_bold_font(_title_label, 14)
		_title_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		_count_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		_header_icon.texture = UiThemeFactory.get_ui_icon("icon_scroll")
		_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_build_tab_active()
	_build_tab_completed()
	_ui_built = true

	_close_button.pressed.connect(func() -> void:
		_close_button.release_focus()
		visible = false
	)
	_active_tab_btn.pressed.connect(func() -> void: _active_tab_btn.release_focus(); open_tab(Tab.ACTIVE))
	_completed_tab_btn.pressed.connect(func() -> void: _completed_tab_btn.release_focus(); open_tab(Tab.COMPLETED))

	visibility_changed.connect(func() -> void:
		_abandon_armed_quest_id = ""
		TooltipOverlay.hide_now()
		if visible:
			_refresh_all()
	)
	_apply_active_tab(Tab.ACTIVE, false)
	_refresh_all()


func get_panel_global_rect() -> Rect2:
	return _root_panel.get_global_rect() if (_root_panel != null and visible) else Rect2()


func get_active_tab() -> int:
	return _active_tab


func get_floor_group_count() -> int:
	return _floor_sections.size()


func get_completed_pool_size() -> int:
	return _comp_row_pool.size()


func is_abandon_armed() -> bool:
	return not _abandon_armed_quest_id.is_empty()


func open_tab(tab_idx: int) -> void:
	var clamped: int = clampi(tab_idx, Tab.ACTIVE, Tab.COMPLETED)
	_apply_active_tab(clamped, true)


func _apply_active_tab(tab_idx: int, do_refresh: bool) -> void:
	TooltipOverlay.hide_now()
	_abandon_armed_quest_id = ""
	_active_tab = tab_idx
	if _tab_active != null:
		_tab_active.visible = (_active_tab == Tab.ACTIVE)
	if _tab_completed != null:
		_tab_completed.visible = (_active_tab == Tab.COMPLETED)
	if not _is_headless:
		var btns: Array[Button] = [_active_tab_btn, _completed_tab_btn]
		for i: int in range(btns.size()):
			var b: Button = btns[i]
			var is_act: bool = (i == _active_tab)
			b.add_theme_stylebox_override(&"normal", _sb_tab_active if is_act else _sb_tab_idle)
			b.add_theme_stylebox_override(&"hover", _sb_tab_active if is_act else _sb_row_hover)
			b.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if is_act else UiThemeFactory.COL_TEXT_PRIMARY)
	if do_refresh:
		_refresh_all()


func update_quests(payload: Dictionary, tracked_ids: Array[String]) -> void:
	_quests_payload = payload
	_tracked_ids = tracked_ids.duplicate()
	_player_level = maxi(1, int(payload.get("player_level", _player_level)))

	var active_dict: Dictionary = payload.get("active", {}) as Dictionary
	if _selected_active_id.is_empty() or not active_dict.has(_selected_active_id):
		_selected_active_id = ""
		_abandon_armed_quest_id = ""
		for qid_val: Variant in active_dict.keys():
			_selected_active_id = str(qid_val)
			break

	var comp_arr: Array = payload.get("completed", []) as Array
	if _selected_completed_id.is_empty() or not comp_arr.has(_selected_completed_id):
		_selected_completed_id = str(comp_arr[0]) if not comp_arr.is_empty() else ""

	if _ui_built and (visible or _is_headless):
		_refresh_all()


func set_viewer_class_id(class_id: String) -> void:
	_viewer_class_id = class_id
	if _ui_built and visible:
		_refresh_active_detail()
		_refresh_completed_detail()


# ==============================================================================
# TAB 1: ACTIVE QUESTS (FLOOR-GROUPED LIST + RICH INSPECTOR)
# ==============================================================================

func _build_tab_active() -> void:
	var split: HBoxContainer = HBoxContainer.new()
	split.name = "TabActive"
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override(&"separation", 8)
	_body_host.add_child(split)
	_tab_active = split

	# Left Column: Floor-Grouped Active Quests
	var list_card: PanelContainer = PanelContainer.new()
	list_card.custom_minimum_size = Vector2(224.0, 0.0)
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(list_card)
	split.add_child(list_card)

	var list_scroll: ScrollContainer = ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_card.add_child(list_scroll)

	var list_vb: VBoxContainer = VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override(&"separation", 5)
	list_scroll.add_child(list_vb)

	_active_empty_lbl = Label.new()
	_active_empty_lbl.text = "No active quests.\nSpeak to Sanctuary Hub NPCs or Profession Trainers to begin."
	_active_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_active_empty_lbl.add_theme_font_size_override(&"font_size", 11)
	_active_empty_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	list_vb.add_child(_active_empty_lbl)

	for g_def: Dictionary in FLOOR_GROUPS:
		var gid: String = str(g_def["id"])
		var glbl: String = str(g_def["label"])
		var sec: FloorGroupSection = FloorGroupSection.new()
		sec.group_id = gid
		sec.label_text = glbl

		var sec_vb: VBoxContainer = VBoxContainer.new()
		sec_vb.add_theme_constant_override(&"separation", 3)
		sec_vb.visible = false
		list_vb.add_child(sec_vb)
		sec.container = sec_vb

		var hbtn: Button = Button.new()
		hbtn.focus_mode = Control.FOCUS_NONE
		hbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hbtn.custom_minimum_size = Vector2(0.0, 22.0)
		hbtn.add_theme_font_size_override(&"font_size", 10)
		if not _is_headless:
			UiThemeFactory.apply_bold_font(hbtn, 10)
			hbtn.add_theme_stylebox_override(&"normal", _sb_group_hdr)
			hbtn.add_theme_stylebox_override(&"hover", _sb_row_hover)
			hbtn.add_theme_color_override(&"font_color", Color(0.76, 0.86, 0.98, 1.0))
		hbtn.pressed.connect(func() -> void:
			hbtn.release_focus()
			sec.collapsed = not sec.collapsed
			sec.rows_box.visible = not sec.collapsed
			_update_section_header_text(sec, _count_visible_rows(sec))
		)
		sec_vb.add_child(hbtn)
		sec.header_btn = hbtn

		var rbox: VBoxContainer = VBoxContainer.new()
		rbox.add_theme_constant_override(&"separation", 3)
		sec_vb.add_child(rbox)
		sec.rows_box = rbox

		_ensure_active_row_pool(sec, 6)
		_floor_sections[gid] = sec

	# Right Column: Rich Active Quest Inspector
	var detail_card: PanelContainer = PanelContainer.new()
	detail_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(detail_card)
	split.add_child(detail_card)

	var det_root: VBoxContainer = VBoxContainer.new()
	det_root.add_theme_constant_override(&"separation", 6)
	detail_card.add_child(det_root)

	var det_scroll: ScrollContainer = ScrollContainer.new()
	det_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	det_root.add_child(det_scroll)

	var det_vb: VBoxContainer = VBoxContainer.new()
	det_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det_vb.add_theme_constant_override(&"separation", 6)
	det_scroll.add_child(det_vb)

	_act_title_lbl = Label.new()
	_act_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_act_title_lbl, 14)
	det_vb.add_child(_act_title_lbl)

	_act_meta_lbl = Label.new()
	_act_meta_lbl.add_theme_font_size_override(&"font_size", 10)
	_act_meta_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	_act_meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det_vb.add_child(_act_meta_lbl)

	det_vb.add_child(HSeparator.new())

	_act_summary_lbl = RichTextLabel.new()
	_act_summary_lbl.bbcode_enabled = true
	_act_summary_lbl.fit_content = true
	_act_summary_lbl.scroll_active = false
	_act_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_act_summary_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_act_summary_lbl.add_theme_font_size_override(&"normal_font_size", 11)
	det_vb.add_child(_act_summary_lbl)

	_act_obj_hdr = Label.new()
	_act_obj_hdr.text = "OBJECTIVES"
	_act_obj_hdr.modulate = UiThemeFactory.COL_GOLD
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_act_obj_hdr, 10)
	det_vb.add_child(_act_obj_hdr)

	for _i: int in range(MAX_OBJ_ROWS):
		var ob: ObjectiveRowWidget = ObjectiveRowWidget.new()
		ob.box = VBoxContainer.new()
		ob.box.add_theme_constant_override(&"separation", 2)
		ob.box.visible = false
		det_vb.add_child(ob.box)

		ob.text_lbl = Label.new()
		ob.text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ob.text_lbl.add_theme_font_size_override(&"font_size", 11)
		ob.box.add_child(ob.text_lbl)

		ob.bar = ProgressBar.new()
		ob.bar.custom_minimum_size = Vector2(0.0, 8.0)
		ob.bar.max_value = 100.0
		ob.bar.value = 0.0
		ob.bar.show_percentage = false
		_style_bar(ob.bar, Color(0.28, 0.68, 0.94, 1.0))
		ob.box.add_child(ob.bar)
		_act_obj_rows.append(ob)

	# Rewards block
	_act_rew_hdr_row = HBoxContainer.new()
	_act_rew_hdr_row.add_theme_constant_override(&"separation", 8)
	det_vb.add_child(_act_rew_hdr_row)

	var rew_lbl: Label = Label.new()
	rew_lbl.text = "REWARDS"
	rew_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rew_lbl.modulate = UiThemeFactory.COL_GOLD
	if not _is_headless:
		UiThemeFactory.apply_bold_font(rew_lbl, 10)
	_act_rew_hdr_row.add_child(rew_lbl)

	_act_xp_lbl = Label.new()
	_act_xp_lbl.add_theme_font_size_override(&"font_size", 11)
	_act_xp_lbl.add_theme_color_override(&"font_color", Color(0.76, 0.62, 1.0, 1.0))
	_act_rew_hdr_row.add_child(_act_xp_lbl)

	_act_gold_icon = TextureRect.new()
	_act_gold_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_act_gold_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_act_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_act_gold_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_act_gold_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not _is_headless:
		_act_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
	_act_rew_hdr_row.add_child(_act_gold_icon)

	_act_gold_lbl = Label.new()
	_act_gold_lbl.add_theme_font_size_override(&"font_size", 11)
	_act_gold_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_act_rew_hdr_row.add_child(_act_gold_lbl)

	_act_prof_chips_box = HFlowContainer.new()
	_act_prof_chips_box.add_theme_constant_override(&"h_separation", 5)
	_act_prof_chips_box.add_theme_constant_override(&"v_separation", 4)
	_act_prof_chips_box.visible = false
	det_vb.add_child(_act_prof_chips_box)
	for _c: int in range(MAX_PROF_XP_CHIPS):
		var cp: PanelContainer = PanelContainer.new()
		cp.visible = false
		if not _is_headless:
			cp.add_theme_stylebox_override(&"panel", _sb_prof_chip)
		var cl: Label = Label.new()
		cl.add_theme_font_size_override(&"font_size", 10)
		cl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		cp.add_child(cl)
		_act_prof_chips_box.add_child(cp)
		_act_prof_chips.append(cp)
		_act_prof_chip_lbls.append(cl)

	_act_guaranteed_box = HBoxContainer.new()
	_act_guaranteed_box.add_theme_constant_override(&"separation", 6)
	det_vb.add_child(_act_guaranteed_box)
	for i: int in range(MAX_REWARD_SLOTS):
		var gs: ItemSlotWidget = ItemSlotWidget.new("", -1, "readonly")
		gs.configure_container("readonly", false, false)
		gs.visible = false
		_act_guaranteed_box.add_child(gs)
		_act_guaranteed_slots.append(gs)

	_act_choice_lbl = Label.new()
	_act_choice_lbl.text = "Choose ONE on turn-in:"
	_act_choice_lbl.add_theme_font_size_override(&"font_size", 10)
	_act_choice_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_act_choice_lbl.visible = false
	det_vb.add_child(_act_choice_lbl)

	_act_choice_box = HBoxContainer.new()
	_act_choice_box.add_theme_constant_override(&"separation", 6)
	_act_choice_box.visible = false
	det_vb.add_child(_act_choice_box)
	for i: int in range(MAX_REWARD_SLOTS):
		var cs: ItemSlotWidget = ItemSlotWidget.new("", -1, "readonly")
		cs.configure_container("readonly", false, false)
		cs.visible = false
		_act_choice_box.add_child(cs)
		_act_choice_slots.append(cs)

	# Action Row: Track on HUD + Inline 2-step Abandon (Confirm / Cancel)
	det_root.add_child(HSeparator.new())
	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override(&"separation", 6)
	det_root.add_child(act_row)

	_track_btn = Button.new()
	_track_btn.custom_minimum_size = Vector2(118.0, 26.0)
	_track_btn.focus_mode = Control.FOCUS_NONE
	_track_btn.text = "★ Track on HUD"
	_track_btn.pressed.connect(func() -> void:
		_track_btn.release_focus()
		if not _selected_active_id.is_empty():
			toggle_track_requested.emit(_selected_active_id)
	)
	act_row.add_child(_track_btn)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_child(sp)

	_abandon_btn = Button.new()
	_abandon_btn.custom_minimum_size = Vector2(104.0, 26.0)
	_abandon_btn.focus_mode = Control.FOCUS_NONE
	_abandon_btn.text = "Abandon"
	_abandon_btn.pressed.connect(_on_abandon_arm_pressed)
	act_row.add_child(_abandon_btn)

	_abandon_confirm_box = HBoxContainer.new()
	_abandon_confirm_box.add_theme_constant_override(&"separation", 4)
	_abandon_confirm_box.visible = false
	act_row.add_child(_abandon_confirm_box)

	_abandon_confirm_btn = Button.new()
	_abandon_confirm_btn.custom_minimum_size = Vector2(108.0, 26.0)
	_abandon_confirm_btn.focus_mode = Control.FOCUS_NONE
	_abandon_confirm_btn.text = "Confirm Abandon"
	_abandon_confirm_btn.modulate = UiThemeFactory.COL_DANGER
	_abandon_confirm_btn.pressed.connect(_on_abandon_confirm_pressed)
	_abandon_confirm_box.add_child(_abandon_confirm_btn)

	_abandon_cancel_btn = Button.new()
	_abandon_cancel_btn.custom_minimum_size = Vector2(60.0, 26.0)
	_abandon_cancel_btn.focus_mode = Control.FOCUS_NONE
	_abandon_cancel_btn.text = "Cancel"
	_abandon_cancel_btn.pressed.connect(_on_abandon_cancel_pressed)
	_abandon_confirm_box.add_child(_abandon_cancel_btn)


func _ensure_active_row_pool(sec: FloorGroupSection, needed: int) -> void:
	while sec.row_pool.size() < needed:
		var row: ActiveQuestRow = ActiveQuestRow.new()
		var p: PanelContainer = PanelContainer.new()
		p.visible = false
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		if not _is_headless:
			p.add_theme_stylebox_override(&"panel", _sb_row_normal)
		sec.rows_box.add_child(p)
		row.panel = p

		var hb: HBoxContainer = HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override(&"separation", 4)
		p.add_child(hb)

		var pbtn: Button = Button.new()
		pbtn.custom_minimum_size = Vector2(20.0, 20.0)
		pbtn.focus_mode = Control.FOCUS_NONE
		pbtn.flat = true
		pbtn.add_theme_font_size_override(&"font_size", 11)
		pbtn.text = "☆"
		pbtn.pressed.connect(func() -> void:
			pbtn.release_focus()
			if not row.quest_id.is_empty():
				toggle_track_requested.emit(row.quest_id)
		)
		hb.add_child(pbtn)
		row.pin_btn = pbtn

		var lvl: Label = Label.new()
		lvl.add_theme_font_size_override(&"font_size", 10)
		lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not _is_headless:
			UiThemeFactory.apply_bold_font(lvl, 10)
		hb.add_child(lvl)
		row.lv_lbl = lvl

		var tlbl: Label = Label.new()
		tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tlbl.clip_text = true
		tlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tlbl.add_theme_font_size_override(&"font_size", 11)
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tlbl)
		row.title_lbl = tlbl

		var slbl: Label = Label.new()
		slbl.add_theme_font_size_override(&"font_size", 10)
		slbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not _is_headless:
			UiThemeFactory.apply_bold_font(slbl, 10)
		hb.add_child(slbl)
		row.status_lbl = slbl

		p.mouse_entered.connect(func() -> void:
			row.is_hovered = true
			_style_active_row(row)
		)
		p.mouse_exited.connect(func() -> void:
			row.is_hovered = false
			_style_active_row(row)
		)
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not row.quest_id.is_empty():
					p.accept_event()
					_select_active_quest(row.quest_id)
		)
		sec.row_pool.append(row)


func _style_active_row(row: ActiveQuestRow) -> void:
	if _is_headless or row.panel == null:
		return
	if row.is_selected:
		row.panel.add_theme_stylebox_override(&"panel", _sb_row_selected)
	elif row.is_hovered:
		row.panel.add_theme_stylebox_override(&"panel", _sb_row_hover)
	else:
		row.panel.add_theme_stylebox_override(&"panel", _sb_row_normal)


func _select_active_quest(qid: String) -> void:
	if qid != _selected_active_id:
		_selected_active_id = qid
		_abandon_armed_quest_id = ""
		_refresh_tab_active()


func _on_abandon_arm_pressed() -> void:
	if _abandon_btn != null:
		_abandon_btn.release_focus()
	if _selected_active_id.is_empty():
		return
	_abandon_armed_quest_id = _selected_active_id
	_refresh_active_detail()


func _on_abandon_confirm_pressed() -> void:
	if _abandon_confirm_btn != null:
		_abandon_confirm_btn.release_focus()
	if _abandon_armed_quest_id.is_empty():
		return
	var target: String = _abandon_armed_quest_id
	_abandon_armed_quest_id = ""
	abandon_quest_requested.emit(target)
	_refresh_active_detail()


func _on_abandon_cancel_pressed() -> void:
	if _abandon_cancel_btn != null:
		_abandon_cancel_btn.release_focus()
	_abandon_armed_quest_id = ""
	_refresh_active_detail()


## Test-friendly helpers for headless Slice 0.28 verification
func arm_abandon_selected() -> void:
	_on_abandon_arm_pressed()


func cancel_abandon_armed() -> void:
	_on_abandon_cancel_pressed()


func confirm_abandon_armed() -> void:
	_on_abandon_confirm_pressed()


# ==============================================================================
# TAB 2: COMPLETED (CLIMB COMPLETION JOURNAL + FLOOR PROGRESS BARS)
# ==============================================================================

func _build_tab_completed() -> void:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.name = "TabCompleted"
	vb.visible = false
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override(&"separation", 7)
	_body_host.add_child(vb)
	_tab_completed = vb

	# Top Floor Progress Summary Card (5 pre-pooled bars in 2 columns)
	var prog_card: PanelContainer = PanelContainer.new()
	if not _is_headless:
		UiThemeFactory.style_section_card(prog_card)
	vb.add_child(prog_card)

	var prog_grid: GridContainer = GridContainer.new()
	prog_grid.columns = 2
	prog_grid.add_theme_constant_override(&"h_separation", 12)
	prog_grid.add_theme_constant_override(&"v_separation", 5)
	prog_card.add_child(prog_grid)

	for g_def: Dictionary in FLOOR_GROUPS:
		var gid: String = str(g_def["id"])
		var glbl: String = str(g_def["label"])
		var fw: FloorProgressBarWidget = FloorProgressBarWidget.new()
		fw.group_id = gid
		fw.box = VBoxContainer.new()
		fw.box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fw.box.add_theme_constant_override(&"separation", 2)
		prog_grid.add_child(fw.box)

		var row: HBoxContainer = HBoxContainer.new()
		fw.box.add_child(row)

		fw.hdr_lbl = Label.new()
		fw.hdr_lbl.text = glbl
		fw.hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fw.hdr_lbl.add_theme_font_size_override(&"font_size", 10)
		row.add_child(fw.hdr_lbl)

		fw.val_lbl = Label.new()
		fw.val_lbl.text = "0/0"
		fw.val_lbl.add_theme_font_size_override(&"font_size", 10)
		fw.val_lbl.modulate = UiThemeFactory.COL_GOLD
		row.add_child(fw.val_lbl)

		fw.bar = ProgressBar.new()
		fw.bar.custom_minimum_size = Vector2(0.0, 9.0)
		fw.bar.max_value = 100.0
		fw.bar.value = 0.0
		fw.bar.show_percentage = false
		_style_bar(fw.bar, Color(0.24, 0.72, 0.48, 1.0))
		fw.box.add_child(fw.bar)

		_floor_progress_bars[gid] = fw

	# Bottom Split: Left Completed List | Right Read-Only Lore & Rewards
	var split: HBoxContainer = HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override(&"separation", 8)
	vb.add_child(split)

	var list_card: PanelContainer = PanelContainer.new()
	list_card.custom_minimum_size = Vector2(224.0, 0.0)
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(list_card)
	split.add_child(list_card)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_card.add_child(scroll)

	_comp_list_box = VBoxContainer.new()
	_comp_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comp_list_box.add_theme_constant_override(&"separation", 3)
	scroll.add_child(_comp_list_box)

	_comp_empty_lbl = Label.new()
	_comp_empty_lbl.text = "No completed quests yet.\nFinish quests to record your climb journal."
	_comp_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comp_empty_lbl.add_theme_font_size_override(&"font_size", 11)
	_comp_empty_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	_comp_list_box.add_child(_comp_empty_lbl)

	var total_q: int = QuestRegistry.get_all_quests().size()
	_ensure_completed_row_pool(maxi(MIN_COMPLETED_ROW_POOL, total_q))

	var det_card: PanelContainer = PanelContainer.new()
	det_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(det_card)
	split.add_child(det_card)

	var dscroll: ScrollContainer = ScrollContainer.new()
	dscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	det_card.add_child(dscroll)

	var dvb: VBoxContainer = VBoxContainer.new()
	dvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dvb.add_theme_constant_override(&"separation", 6)
	dscroll.add_child(dvb)

	_comp_title_lbl = Label.new()
	_comp_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_comp_title_lbl, 13)
	dvb.add_child(_comp_title_lbl)

	_comp_meta_lbl = Label.new()
	_comp_meta_lbl.add_theme_font_size_override(&"font_size", 10)
	_comp_meta_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	_comp_meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dvb.add_child(_comp_meta_lbl)

	dvb.add_child(HSeparator.new())

	_comp_story_lbl = RichTextLabel.new()
	_comp_story_lbl.bbcode_enabled = true
	_comp_story_lbl.fit_content = true
	_comp_story_lbl.scroll_active = false
	_comp_story_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_comp_story_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_comp_story_lbl.add_theme_font_size_override(&"normal_font_size", 11)
	dvb.add_child(_comp_story_lbl)

	_comp_rew_lbl = Label.new()
	_comp_rew_lbl.add_theme_font_size_override(&"font_size", 10)
	_comp_rew_lbl.modulate = UiThemeFactory.COL_GOLD
	dvb.add_child(_comp_rew_lbl)

	_comp_prof_chips_box = HFlowContainer.new()
	_comp_prof_chips_box.add_theme_constant_override(&"h_separation", 5)
	_comp_prof_chips_box.add_theme_constant_override(&"v_separation", 4)
	_comp_prof_chips_box.visible = false
	dvb.add_child(_comp_prof_chips_box)
	for _c: int in range(MAX_PROF_XP_CHIPS):
		var cp: PanelContainer = PanelContainer.new()
		cp.visible = false
		if not _is_headless:
			cp.add_theme_stylebox_override(&"panel", _sb_prof_chip)
		var cl: Label = Label.new()
		cl.add_theme_font_size_override(&"font_size", 10)
		cl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		cp.add_child(cl)
		_comp_prof_chips_box.add_child(cp)
		_comp_prof_chips.append(cp)
		_comp_prof_chip_lbls.append(cl)

	_comp_slots_box = HBoxContainer.new()
	_comp_slots_box.add_theme_constant_override(&"separation", 6)
	dvb.add_child(_comp_slots_box)
	for _i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = ItemSlotWidget.new("", -1, "readonly")
		slot.configure_container("readonly", false, false)
		slot.visible = false
		_comp_slots_box.add_child(slot)
		_comp_reward_slots.append(slot)


func _ensure_completed_row_pool(needed: int) -> void:
	while _comp_row_pool.size() < needed:
		var row: CompletedQuestRow = CompletedQuestRow.new()
		var p: PanelContainer = PanelContainer.new()
		p.visible = false
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		if not _is_headless:
			p.add_theme_stylebox_override(&"panel", _sb_row_normal)
		_comp_list_box.add_child(p)
		row.panel = p

		var hb: HBoxContainer = HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override(&"separation", 5)
		p.add_child(hb)

		var chk: Label = Label.new()
		chk.text = "✓"
		chk.add_theme_font_size_override(&"font_size", 10)
		chk.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(chk)

		var lvl: Label = Label.new()
		lvl.add_theme_font_size_override(&"font_size", 10)
		lvl.modulate = UiThemeFactory.COL_TEXT_MUTED
		lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lvl)
		row.lv_lbl = lvl

		var tlbl: Label = Label.new()
		tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tlbl.clip_text = true
		tlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tlbl.add_theme_font_size_override(&"font_size", 11)
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tlbl)
		row.title_lbl = tlbl

		var glbl: Label = Label.new()
		glbl.add_theme_font_size_override(&"font_size", 9)
		glbl.modulate = UiThemeFactory.COL_TEXT_MUTED
		glbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(glbl)
		row.group_lbl = glbl

		p.mouse_entered.connect(func() -> void:
			row.is_hovered = true
			_style_completed_row(row)
		)
		p.mouse_exited.connect(func() -> void:
			row.is_hovered = false
			_style_completed_row(row)
		)
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not row.quest_id.is_empty():
					p.accept_event()
					_selected_completed_id = row.quest_id
					_refresh_tab_completed()
		)
		_comp_row_pool.append(row)


func _style_completed_row(row: CompletedQuestRow) -> void:
	if _is_headless or row.panel == null:
		return
	if row.is_selected:
		row.panel.add_theme_stylebox_override(&"panel", _sb_row_selected)
	elif row.is_hovered:
		row.panel.add_theme_stylebox_override(&"panel", _sb_row_hover)
	else:
		row.panel.add_theme_stylebox_override(&"panel", _sb_row_normal)


# ==============================================================================
# REFRESH LOGIC
# ==============================================================================

func _refresh_all() -> void:
	if not _ui_built:
		return
	var active_dict: Dictionary = _quests_payload.get("active", {}) as Dictionary
	var comp_arr: Array = _quests_payload.get("completed", []) as Array
	var max_active: int = int(_quests_payload.get("max_active", CharacterRecord.MAX_ACTIVE_QUESTS))
	var total_quests: int = QuestRegistry.get_all_quests().size()

	_count_label.text = "Active: %d / %d" % [active_dict.size(), max_active]
	_active_tab_btn.text = "Active (%d)" % active_dict.size()
	_completed_tab_btn.text = "Completed (%d / %d)" % [comp_arr.size(), total_quests]

	_refresh_tab_active()
	_refresh_tab_completed()


func _refresh_tab_active() -> void:
	var active_dict: Dictionary = _quests_payload.get("active", {}) as Dictionary
	var by_group: Dictionary = {}
	for g_def: Dictionary in FLOOR_GROUPS:
		by_group[str(g_def["id"])] = []

	for cfg: QuestConfig in QuestRegistry.get_all_quests():
		if cfg != null and active_dict.has(cfg.quest_id):
			var gid: String = get_quest_floor_group(cfg)
			(by_group[gid] as Array).append(cfg)

	_active_empty_lbl.visible = active_dict.is_empty()

	for g_def: Dictionary in FLOOR_GROUPS:
		var gid: String = str(g_def["id"])
		var sec: FloorGroupSection = _floor_sections[gid] as FloorGroupSection
		var qlist: Array = by_group[gid] as Array
		sec.container.visible = not qlist.is_empty()
		if qlist.is_empty():
			for r: ActiveQuestRow in sec.row_pool:
				r.quest_id = ""
				r.panel.visible = false
			continue
		_ensure_active_row_pool(sec, qlist.size())
		_update_section_header_text(sec, qlist.size())
		sec.rows_box.visible = not sec.collapsed

		for i: int in range(sec.row_pool.size()):
			var row: ActiveQuestRow = sec.row_pool[i]
			if i < qlist.size():
				var cfg: QuestConfig = qlist[i] as QuestConfig
				var qid: String = cfg.quest_id
				var prog: Array = (active_dict[qid] as Dictionary).get("progress", []) as Array
				var ready: bool = _is_quest_ready_from_payload(cfg, prog)
				var is_pinned: bool = _tracked_ids.has(qid)
				row.quest_id = qid
				row.is_selected = (qid == _selected_active_id)
				row.pin_btn.text = "★" if is_pinned else "☆"
				row.pin_btn.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if is_pinned else Color(0.50, 0.56, 0.66, 0.85))
				row.lv_lbl.text = "[%d]" % cfg.level
				row.lv_lbl.add_theme_color_override(&"font_color", get_level_difficulty_color(cfg.level, _player_level))
				row.title_lbl.text = cfg.title
				row.title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if row.is_selected else UiThemeFactory.COL_TEXT_PRIMARY)
				if ready:
					row.status_lbl.text = "[✓]"
					row.status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
				else:
					row.status_lbl.text = _format_compact_progress(cfg, prog)
					row.status_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
				_style_active_row(row)
				row.panel.visible = true
			else:
				row.quest_id = ""
				row.is_selected = false
				row.panel.visible = false

	_refresh_active_detail()


func _update_section_header_text(sec: FloorGroupSection, count: int) -> void:
	var arrow: String = ">" if sec.collapsed else "v"
	sec.header_btn.text = "%s %s (%d)" % [arrow, sec.label_text.to_upper(), count]


func _count_visible_rows(sec: FloorGroupSection) -> int:
	var cnt: int = 0
	for r: ActiveQuestRow in sec.row_pool:
		if not r.quest_id.is_empty():
			cnt += 1
	return cnt


func _refresh_active_detail() -> void:
	var active_dict: Dictionary = _quests_payload.get("active", {}) as Dictionary
	var cfg: QuestConfig = QuestRegistry.get_quest(_selected_active_id) if active_dict.has(_selected_active_id) else null
	if cfg == null:
		_act_title_lbl.text = "No Active Quest Selected"
		_act_title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		_act_meta_lbl.text = "Accept quests from Sanctuary Hub NPCs or Trainers to begin."
		_act_summary_lbl.text = ""
		_act_obj_hdr.visible = false
		_act_rew_hdr_row.visible = false
		_act_prof_chips_box.visible = false
		_act_guaranteed_box.visible = false
		_act_choice_lbl.visible = false
		_act_choice_box.visible = false
		_track_btn.disabled = true
		_abandon_btn.visible = true
		_abandon_btn.disabled = true
		_abandon_confirm_box.visible = false
		for ob: ObjectiveRowWidget in _act_obj_rows:
			ob.box.visible = false
		for s: ItemSlotWidget in _act_guaranteed_slots:
			s.clear_slot()
			s.visible = false
		for s2: ItemSlotWidget in _act_choice_slots:
			s2.clear_slot()
			s2.visible = false
		return

	var prog: Array = (active_dict[_selected_active_id] as Dictionary).get("progress", []) as Array
	var ready: bool = _is_quest_ready_from_payload(cfg, prog)
	var gid: String = get_quest_floor_group(cfg)
	var giver_name: String = DialogueRegistry.get_npc_display_name(cfg.giver_npc_id)
	var turnin_name: String = DialogueRegistry.get_npc_display_name(cfg.turn_in_npc_id)

	_act_title_lbl.text = cfg.title
	_act_title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if ready else UiThemeFactory.COL_GOLD)
	var npc_str: String = giver_name if giver_name == turnin_name else "%s -> %s" % [giver_name, turnin_name]
	_act_meta_lbl.text = "Lv %d  ·  %s  ·  %s%s" % [cfg.level, npc_str, get_floor_group_label(gid), "  [Ready!]" if ready else ""]
	_act_summary_lbl.text = cfg.summary

	_act_obj_hdr.visible = true
	for i: int in range(MAX_OBJ_ROWS):
		var ob: ObjectiveRowWidget = _act_obj_rows[i]
		if i < cfg.objectives.size() and cfg.objectives[i] != null:
			var obj: QuestObjective = cfg.objectives[i]
			var req: int = maxi(1, obj.required_count)
			var cur: int = mini(req, int(prog[i])) if i < prog.size() else 0
			var done: bool = cur >= req
			ob.text_lbl.text = "%s%s  (%d / %d)" % ["[✓] " if done else "• ", obj.get_display_label(), cur, req]
			ob.text_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if done else UiThemeFactory.COL_TEXT_PRIMARY)
			ob.bar.value = clampf((float(cur) / float(req)) * 100.0, 0.0, 100.0)
			_style_bar(ob.bar, Color(0.24, 0.78, 0.48, 1.0) if done else Color(0.30, 0.64, 0.94, 1.0))
			ob.box.visible = true
		else:
			ob.box.visible = false

	_act_rew_hdr_row.visible = true
	_act_xp_lbl.text = "+%d XP" % cfg.reward_xp
	_act_xp_lbl.visible = cfg.reward_xp > 0
	_act_gold_lbl.text = "+%dg" % cfg.reward_gold
	_act_gold_lbl.visible = cfg.reward_gold > 0
	_act_gold_icon.visible = cfg.reward_gold > 0

	_populate_prof_xp_chips(cfg.reward_prof_xp, _act_prof_chips_box, _act_prof_chips, _act_prof_chip_lbls)

	var g_cnt: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = _act_guaranteed_slots[i]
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
	_act_guaranteed_box.visible = g_cnt > 0

	var c_cnt: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = _act_choice_slots[i]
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
	_act_choice_lbl.visible = c_cnt > 0
	_act_choice_box.visible = c_cnt > 0

	_track_btn.disabled = false
	var is_tr: bool = _tracked_ids.has(_selected_active_id)
	_track_btn.text = "★ Tracked" if is_tr else "☆ Track on HUD"
	_track_btn.modulate = UiThemeFactory.COL_GOLD if is_tr else Color.WHITE

	var armed: bool = (_abandon_armed_quest_id == _selected_active_id)
	_abandon_btn.visible = not armed
	_abandon_btn.disabled = false
	_abandon_confirm_box.visible = armed


func _refresh_tab_completed() -> void:
	var comp_arr: Array = _quests_payload.get("completed", []) as Array
	var comp_set: Dictionary = {}
	for cv: Variant in comp_arr:
		comp_set[str(cv)] = true

	var totals_by_g: Dictionary = {}
	var done_by_g: Dictionary = {}
	for g_def: Dictionary in FLOOR_GROUPS:
		var gid: String = str(g_def["id"])
		totals_by_g[gid] = 0
		done_by_g[gid] = 0

	var comp_cfgs: Array[QuestConfig] = []
	for cfg: QuestConfig in QuestRegistry.get_all_quests():
		if cfg == null:
			continue
		var gid: String = get_quest_floor_group(cfg)
		totals_by_g[gid] = int(totals_by_g[gid]) + 1
		if comp_set.has(cfg.quest_id):
			done_by_g[gid] = int(done_by_g[gid]) + 1
			comp_cfgs.append(cfg)

	for g_def: Dictionary in FLOOR_GROUPS:
		var gid: String = str(g_def["id"])
		var fw: FloorProgressBarWidget = _floor_progress_bars[gid] as FloorProgressBarWidget
		var d: int = int(done_by_g[gid])
		var t: int = int(totals_by_g[gid])
		fw.val_lbl.text = "%d / %d" % [d, t]
		fw.val_lbl.modulate = UiThemeFactory.COL_EMERALD if (t > 0 and d >= t) else UiThemeFactory.COL_GOLD
		fw.bar.value = (float(d) / float(maxi(1, t))) * 100.0 if t > 0 else 0.0

	_comp_empty_lbl.visible = comp_cfgs.is_empty()
	_ensure_completed_row_pool(comp_cfgs.size())
	if _selected_completed_id.is_empty() and not comp_cfgs.is_empty():
		_selected_completed_id = comp_cfgs[0].quest_id

	for i: int in range(_comp_row_pool.size()):
		var row: CompletedQuestRow = _comp_row_pool[i]
		if i < comp_cfgs.size():
			var cfg: QuestConfig = comp_cfgs[i]
			row.quest_id = cfg.quest_id
			row.is_selected = (cfg.quest_id == _selected_completed_id)
			row.lv_lbl.text = "[%d]" % cfg.level
			row.title_lbl.text = cfg.title
			row.title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if row.is_selected else UiThemeFactory.COL_TEXT_PRIMARY)
			var gid: String = get_quest_floor_group(cfg)
			row.group_lbl.text = "F1" if gid == "floor_1" else ("F2" if gid == "floor_2" else ("F3" if gid == "floor_3" else ("F4" if gid == "floor_4" else "Tut")))
			_style_completed_row(row)
			row.panel.visible = true
		else:
			row.quest_id = ""
			row.is_selected = false
			row.panel.visible = false

	_refresh_completed_detail()


func _refresh_completed_detail() -> void:
	var comp_arr: Array = _quests_payload.get("completed", []) as Array
	var cfg: QuestConfig = QuestRegistry.get_quest(_selected_completed_id) if comp_arr.has(_selected_completed_id) else null
	if cfg == null:
		_comp_title_lbl.text = "Climb Journal"
		_comp_title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		_comp_meta_lbl.text = "Select a completed quest on the left to review its story & rewards."
		_comp_story_lbl.text = ""
		_comp_rew_lbl.text = ""
		_comp_prof_chips_box.visible = false
		for s: ItemSlotWidget in _comp_reward_slots:
			s.clear_slot()
			s.visible = false
		_comp_slots_box.visible = false
		return

	var gid: String = get_quest_floor_group(cfg)
	var giver_name: String = DialogueRegistry.get_npc_display_name(cfg.giver_npc_id)
	_comp_title_lbl.text = "[✓] %s" % cfg.title
	_comp_title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
	_comp_meta_lbl.text = "Lv %d  ·  %s  ·  %s" % [cfg.level, giver_name, get_floor_group_label(gid)]
	_comp_story_lbl.text = cfg.completion_text if not cfg.completion_text.is_empty() else cfg.summary

	var rew_parts: Array[String] = []
	if cfg.reward_xp > 0:
		rew_parts.append("+%d XP" % cfg.reward_xp)
	if cfg.reward_gold > 0:
		rew_parts.append("+%dg" % cfg.reward_gold)
	_comp_rew_lbl.text = "Rewards Earned:  " + ("  ·  ".join(rew_parts) if not rew_parts.is_empty() else "Item Rewards")

	_populate_prof_xp_chips(cfg.reward_prof_xp, _comp_prof_chips_box, _comp_prof_chips, _comp_prof_chip_lbls)

	var combined_items: Array[QuestRewardEntry] = []
	for gr: QuestRewardEntry in cfg.guaranteed_items:
		if gr != null:
			combined_items.append(gr)
	for cr: QuestRewardEntry in cfg.choice_items:
		if cr != null:
			combined_items.append(cr)
	var shown: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = _comp_reward_slots[i]
		if i < combined_items.size():
			var icfg: ItemConfig = ItemRegistry.get_item(combined_items[i].item_id)
			if icfg != null:
				slot.set_slot_data(icfg, null, "Quest Reward", false, "%d" % combined_items[i].quantity if combined_items[i].quantity > 1 else "", Color.WHITE, false, _viewer_class_id)
				slot.visible = true
				shown += 1
				continue
		slot.clear_slot()
		slot.visible = false
	_comp_slots_box.visible = shown > 0


func _populate_prof_xp_chips(
	prof_xp_dict: Dictionary,
	box: HFlowContainer,
	chips: Array[PanelContainer],
	lbls: Array[Label]
) -> void:
	var idx: int = 0
	for pid_val: Variant in prof_xp_dict.keys():
		if idx >= chips.size():
			break
		var pid: String = str(pid_val)
		var amt: int = int(prof_xp_dict[pid_val])
		if amt <= 0:
			continue
		lbls[idx].text = "+%d %s XP" % [amt, ProfessionService.get_profession_display_name(pid)]
		chips[idx].visible = true
		idx += 1
	for j: int in range(idx, chips.size()):
		chips[j].visible = false
	box.visible = idx > 0


func _style_bar(bar: ProgressBar, fill_col: Color) -> void:
	if _is_headless or bar == null:
		return
	var bg: StyleBoxFlat = UiThemeFactory.make_box(Color(0.04, 0.05, 0.08, 0.96), Color(0.22, 0.27, 0.36, 0.85), 1, 2, 0, 0)
	var fg: StyleBoxFlat = StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.corner_radius_top_left = 2
	fg.corner_radius_top_right = 2
	fg.corner_radius_bottom_left = 2
	fg.corner_radius_bottom_right = 2
	bar.add_theme_stylebox_override(&"background", bg)
	bar.add_theme_stylebox_override(&"fill", fg)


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
