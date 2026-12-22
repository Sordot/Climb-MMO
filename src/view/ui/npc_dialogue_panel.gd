class_name NpcDialoguePanel
extends CanvasLayer
## WoW-style obsidian-and-gold Branching NPC Dialogue & Quest Offer/Turn-In Panel (Slice 0.13).
## Strictly pre-pooled (zero queue_free() rebuild churn), supports dynamic quest injection
## (Turn-In ? -> Available ! -> Service -> Gossip -> In-Progress ?), pooled ItemSlotWidget rewards
## with TooltipOverlay hover & class-restriction awareness, and clickable Choose-1 reward selection.

signal service_requested(npc_id: String, service_action: String)
signal accept_quest_requested(quest_id: String, npc_id: String)
signal complete_quest_requested(quest_id: String, npc_id: String, selected_choice_index: int)

const MAX_OPTION_ROWS: int = 12
const MAX_OBJECTIVE_ROWS: int = 5
const MAX_REWARD_SLOTS: int = 4

class OptionRowSlot extends RefCounted:
	var btn: Button = null
	var icon_rect: TextureRect = null
	var text_lbl: Label = null
	var tag_lbl: Label = null
	var kind: String = "" # "quest", "service", "gossip"
	var target_id: String = ""
	var quest_state: String = ""

var _payload: Dictionary = {}
var _npc_id: String = ""
var _is_lore_mode: bool = false
var _viewer_class_id: String = "knight"
var _current_node_id: String = "root"
var _selected_quest_id: String = ""
var _selected_quest_state: String = ""
var _selected_choice_idx: int = -1
var _choice_entries: Array[QuestRewardEntry] = []

var _option_pool: Array[OptionRowSlot] = []
var _obj_labels: Array[Label] = []
var _guaranteed_slots: Array[ItemSlotWidget] = []
var _choice_slots: Array[ItemSlotWidget] = []
var _starter_grant_label: Label = null
var _prof_xp_label: Label = null

var _sb_opt_default: StyleBoxFlat = null
var _sb_opt_hover: StyleBoxFlat = null
var _sb_opt_quest_ready: StyleBoxFlat = null
var _sb_opt_service: StyleBoxFlat = null

@onready var _panel: PanelContainer = $Panel
@onready var _header_icon: TextureRect = $Panel/VBox/Header/HeaderIcon
@onready var _title_label: Label = $Panel/VBox/Header/TitleVBox/TitleLabel
@onready var _subtitle_label: Label = $Panel/VBox/Header/TitleVBox/SubtitleLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _body_scroll: ScrollContainer = $Panel/VBox/BodyScroll
@onready var _dialogue_body_label: RichTextLabel = $Panel/VBox/BodyScroll/BodyVBox/DialogueBodyLabel
@onready var _options_box: VBoxContainer = $Panel/VBox/BodyScroll/BodyVBox/OptionsBox
@onready var _quest_detail_box: VBoxContainer = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox
@onready var _quest_state_icon: TextureRect = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/QuestHeaderRow/QuestStateIcon
@onready var _quest_title_label: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/QuestHeaderRow/QuestTitleLabel
@onready var _quest_level_label: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/QuestHeaderRow/QuestLevelLabel
@onready var _quest_story_label: RichTextLabel = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/QuestStoryLabel
@onready var _objectives_card: PanelContainer = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/ObjectivesCard
@onready var _obj_header: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/ObjectivesCard/ObjVBox/ObjHeader
@onready var _obj_list: VBoxContainer = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/ObjectivesCard/ObjVBox/ObjList
@onready var _rewards_card: PanelContainer = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard
@onready var _rew_header: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/RewHeaderRow/RewHeader
@onready var _xp_label: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/RewHeaderRow/XpLabel
@onready var _gold_icon: TextureRect = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/RewHeaderRow/GoldIcon
@onready var _gold_label: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/RewHeaderRow/GoldLabel
@onready var _guaranteed_label: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/GuaranteedLabel
@onready var _guaranteed_slots_box: HBoxContainer = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/GuaranteedSlots
@onready var _choice_label: Label = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/ChoiceLabel
@onready var _choice_slots_box: HBoxContainer = $Panel/VBox/BodyScroll/BodyVBox/QuestDetailBox/RewardsCard/RewVBox/ChoiceSlots
@onready var _back_button: Button = $Panel/VBox/Footer/BackButton
@onready var _primary_btn: Button = $Panel/VBox/Footer/PrimaryActionButton
@onready var _footer_close_btn: Button = $Panel/VBox/Footer/FooterCloseButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	_panel.add_theme_stylebox_override(&"panel", UiThemeFactory.make_box(UiThemeFactory.COL_MODAL_BG, Color(0.86, 0.72, 0.34, 0.92), 2, 6, 14, 12))
	UiThemeFactory.style_section_card(_objectives_card)
	UiThemeFactory.style_section_card(_rewards_card)
	UiThemeFactory.apply_bold_font(_title_label, 15)
	UiThemeFactory.apply_bold_font(_quest_title_label, 14)
	UiThemeFactory.apply_bold_font(_obj_header, 11)
	UiThemeFactory.apply_bold_font(_rew_header, 11)
	_title_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_subtitle_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
	_xp_label.add_theme_color_override(&"font_color", Color(0.76, 0.62, 1.0, 1.0))
	_gold_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_guaranteed_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
	_choice_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_header_icon.texture = UiThemeFactory.get_ui_icon("icon_scroll")
	_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()

	_sb_opt_default = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 8, 5)
	_sb_opt_hover = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_GOLD, 1, 4, 8, 5)
	_sb_opt_quest_ready = UiThemeFactory.make_box(Color(0.08, 0.17, 0.13, 0.95), UiThemeFactory.COL_EMERALD, 1, 4, 8, 5)
	_sb_opt_service = UiThemeFactory.make_box(Color(0.11, 0.14, 0.22, 0.96), Color(0.54, 0.72, 0.96, 0.92), 1, 4, 8, 5)

	_build_pools()

	_close_button.pressed.connect(close_panel)
	_footer_close_btn.pressed.connect(close_panel)
	_back_button.pressed.connect(_on_back_pressed)
	_primary_btn.pressed.connect(_on_primary_action_pressed)
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)


func _build_pools() -> void:
	for i: int in range(MAX_OPTION_ROWS):
		var slot: OptionRowSlot = OptionRowSlot.new()
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0.0, 30.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.visible = false
		btn.add_theme_stylebox_override(&"normal", _sb_opt_default)
		btn.add_theme_stylebox_override(&"hover", _sb_opt_hover)
		btn.add_theme_stylebox_override(&"pressed", _sb_opt_hover)

		var row: HBoxContainer = HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8.0
		row.offset_right = -8.0
		row.add_theme_constant_override(&"separation", 7)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var ic: TextureRect = TextureRect.new()
		ic.custom_minimum_size = Vector2(16.0, 16.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override(&"font_size", 12)
		row.add_child(lbl)

		var tag: Label = Label.new()
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(tag, 10)
		row.add_child(tag)

		var cap_idx: int = i
		btn.pressed.connect(func() -> void: _on_option_row_pressed(cap_idx))
		_options_box.add_child(btn)

		slot.btn = btn
		slot.icon_rect = ic
		slot.text_lbl = lbl
		slot.tag_lbl = tag
		_option_pool.append(slot)

	for _i: int in range(MAX_OBJECTIVE_ROWS):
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
		var cap_cidx: int = i
		cslot.left_clicked.connect(func(_s: ItemSlotWidget) -> void: _on_choice_slot_clicked(cap_cidx))
		_choice_slots_box.add_child(cslot)
		_choice_slots.append(cslot)

	# Pre-allocated Slice 0.26 labels for upfront starter grants & profession XP rewards (zero churn).
	_starter_grant_label = Label.new()
	_starter_grant_label.name = "StarterGrantLabel"
	_starter_grant_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_starter_grant_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeFactory.apply_bold_font(_starter_grant_label, 11)
	_starter_grant_label.add_theme_color_override(&"font_color", Color(0.46, 0.94, 0.76, 1.0))
	_starter_grant_label.visible = false
	_quest_detail_box.add_child(_starter_grant_label)
	var obj_idx: int = _obj_list.get_index()
	_quest_detail_box.move_child(_starter_grant_label, obj_idx + 1)

	_prof_xp_label = Label.new()
	_prof_xp_label.name = "ProfXpLabel"
	_prof_xp_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prof_xp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiThemeFactory.apply_bold_font(_prof_xp_label, 11)
	_prof_xp_label.add_theme_color_override(&"font_color", Color(0.56, 0.88, 1.0, 1.0))
	_prof_xp_label.visible = false
	_quest_detail_box.add_child(_prof_xp_label)
	var rew_idx: int = _guaranteed_label.get_index()
	_quest_detail_box.move_child(_prof_xp_label, rew_idx)


func open_dialogue(payload: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	TooltipOverlay.hide_now()
	# Guardrail: Reset read-only lore mode completely before opening regular NPC dialogue.
	_is_lore_mode = (str(payload.get("mode", "")) == "lore")
	if _is_lore_mode:
		_open_lore_mode(payload)
		return
	_payload = payload
	_npc_id = str(payload.get("npc_id", ""))
	_viewer_class_id = str(payload.get("player_class_id", _viewer_class_id))
	_header_icon.texture = UiThemeFactory.get_ui_icon("icon_scroll")
	_title_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
	_title_label.text = str(payload.get("display_name", "NPC"))
	var sub: String = str(payload.get("subtitle", ""))
	_subtitle_label.text = sub
	_subtitle_label.visible = not sub.is_empty()
	_current_node_id = str(payload.get("greeting_node_id", "root"))
	_selected_quest_id = ""
	_selected_quest_state = ""
	_selected_choice_idx = -1
	_footer_close_btn.text = "Close [Esc]"
	_render_dialogue_node(_current_node_id)
	visible = true


func _open_lore_mode(payload: Dictionary) -> void:
	_payload = payload
	_npc_id = ""
	_current_node_id = ""
	_selected_quest_id = ""
	_selected_quest_state = ""
	_selected_choice_idx = -1
	_header_icon.texture = UiThemeFactory.get_ui_icon("icon_scroll")
	_title_label.add_theme_color_override(&"font_color", Color(0.62, 0.92, 1.0, 1.0))
	_title_label.text = str(payload.get("title", "Ancient Landmark"))
	var sub: String = str(payload.get("subtitle", ""))
	var xp_gained: int = int(payload.get("discovery_xp_awarded", 0))
	if xp_gained > 0:
		sub = "%s  ·  NEW DISCOVERY (+%d XP)" % [sub, xp_gained] if not sub.is_empty() else "NEW DISCOVERY (+%d XP)" % xp_gained
	elif bool(payload.get("already_discovered", false)):
		sub = "%s  ·  Discovered" % sub if not sub.is_empty() else "Discovered"
	_subtitle_label.text = sub
	_subtitle_label.visible = not sub.is_empty()

	_dialogue_body_label.visible = true
	_dialogue_body_label.text = str(payload.get("lore_body", ""))
	_options_box.visible = false
	for slot: OptionRowSlot in _option_pool:
		slot.btn.visible = false
	_quest_detail_box.visible = false
	_back_button.visible = false
	_primary_btn.visible = false
	_footer_close_btn.text = "Close [Esc]"
	visible = true


func is_lore_mode() -> bool:
	return _is_lore_mode


func set_viewer_class_id(class_id: String) -> void:
	_viewer_class_id = class_id


func close_panel() -> void:
	TooltipOverlay.hide_now()
	_is_lore_mode = false
	_selected_quest_id = ""
	_selected_choice_idx = -1
	visible = false


func _find_dialogue_node(node_id: String) -> Dictionary:
	var nodes: Array = _payload.get("nodes", []) as Array
	for n_val: Variant in nodes:
		var n: Dictionary = n_val as Dictionary
		if str(n.get("node_id", "")) == node_id:
			return n
	if not nodes.is_empty():
		return nodes[0] as Dictionary
	return {}


func _render_dialogue_node(node_id: String) -> void:
	TooltipOverlay.hide_now()
	_current_node_id = node_id
	_selected_quest_id = ""
	_selected_quest_state = ""
	_selected_choice_idx = -1
	_dialogue_body_label.visible = true
	_options_box.visible = true
	_quest_detail_box.visible = false
	_primary_btn.visible = false

	var is_root: bool = (node_id == str(_payload.get("greeting_node_id", "root")))
	_back_button.visible = not is_root

	var node: Dictionary = _find_dialogue_node(node_id)
	_dialogue_body_label.text = str(node.get("body_text", "Greetings, climber."))

	var row_idx: int = 0
	var quests: Array = _payload.get("quests", []) as Array
	var opts: Array = node.get("options", []) as Array

	# On the root greeting node, inject quests in strict priority order:
	# 1. Turn-In (?) quests, 2. Available (!) quests, 3. Service actions, 4. Gossip, 5. In-Progress (?) quests.
	if is_root:
		for q_val: Variant in quests:
			var qd: Dictionary = q_val as Dictionary
			var st: String = str(qd.get("state", ""))
			if st == "turnin" or st == "available":
				if row_idx < MAX_OPTION_ROWS:
					_bind_quest_option_row(_option_pool[row_idx], qd)
					row_idx += 1

	# Service & gossip options from the current dialogue node
	for o_val: Variant in opts:
		var od: Dictionary = o_val as Dictionary
		if row_idx >= MAX_OPTION_ROWS:
			break
		var s_act: String = str(od.get("service_action", ""))
		var slot: OptionRowSlot = _option_pool[row_idx]
		slot.kind = "service" if not s_act.is_empty() else "gossip"
		slot.target_id = s_act if not s_act.is_empty() else str(od.get("next_node_id", "root"))
		slot.quest_state = ""
		slot.text_lbl.text = str(od.get("label", "Continue"))
		if slot.kind == "service":
			slot.icon_rect.texture = UiThemeFactory.get_gold_coin_texture()
			slot.icon_rect.visible = slot.icon_rect.texture != null
			slot.text_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.94, 1.0, 1.0))
			slot.tag_lbl.text = "[Service]"
			slot.tag_lbl.add_theme_color_override(&"font_color", Color(0.56, 0.80, 1.0, 1.0))
			slot.tag_lbl.visible = true
			slot.btn.add_theme_stylebox_override(&"normal", _sb_opt_service)
		else:
			slot.icon_rect.texture = null
			slot.icon_rect.visible = false
			slot.text_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_PRIMARY)
			slot.tag_lbl.visible = false
			slot.btn.add_theme_stylebox_override(&"normal", _sb_opt_default)
		slot.btn.visible = true
		row_idx += 1

	# In-Progress (?) quests at bottom of root menu
	if is_root:
		for q_val: Variant in quests:
			var qd: Dictionary = q_val as Dictionary
			if str(qd.get("state", "")) == "in_progress":
				if row_idx < MAX_OPTION_ROWS:
					_bind_quest_option_row(_option_pool[row_idx], qd)
					row_idx += 1

	for i: int in range(row_idx, MAX_OPTION_ROWS):
		_option_pool[i].btn.visible = false

	_body_scroll.scroll_vertical = 0


func _bind_quest_option_row(slot: OptionRowSlot, qd: Dictionary) -> void:
	var qid: String = str(qd.get("quest_id", ""))
	var st: String = str(qd.get("state", ""))
	var cfg: QuestConfig = QuestRegistry.get_quest(qid)
	var title: String = cfg.title if cfg != null else qid
	var lv: int = cfg.level if cfg != null else 1
	slot.kind = "quest"
	slot.target_id = qid
	slot.quest_state = st
	slot.text_lbl.text = "[Lv %d] %s" % [lv, title]
	slot.icon_rect.texture = UiThemeFactory.get_ui_icon("quest_%s" % st)
	slot.icon_rect.visible = slot.icon_rect.texture != null
	if st == "turnin":
		slot.text_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		slot.tag_lbl.text = "Turn In"
		slot.tag_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
		slot.tag_lbl.visible = true
		slot.btn.add_theme_stylebox_override(&"normal", _sb_opt_quest_ready)
	elif st == "available":
		slot.text_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		slot.tag_lbl.text = "New"
		slot.tag_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		slot.tag_lbl.visible = true
		slot.btn.add_theme_stylebox_override(&"normal", _sb_opt_default)
	else:
		slot.text_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		slot.tag_lbl.text = "Active"
		slot.tag_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)
		slot.tag_lbl.visible = true
		slot.btn.add_theme_stylebox_override(&"normal", _sb_opt_default)
	slot.btn.visible = true


func _on_option_row_pressed(idx: int) -> void:
	if idx < 0 or idx >= _option_pool.size():
		return
	var slot: OptionRowSlot = _option_pool[idx]
	if slot.kind == "service":
		TooltipOverlay.hide_now()
		visible = false
		service_requested.emit(_npc_id, slot.target_id)
	elif slot.kind == "gossip":
		_render_dialogue_node(slot.target_id)
	elif slot.kind == "quest":
		_render_quest_detail(slot.target_id, slot.quest_state)


func _render_quest_detail(quest_id: String, state: String) -> void:
	TooltipOverlay.hide_now()
	var cfg: QuestConfig = QuestRegistry.get_quest(quest_id)
	if cfg == null:
		return
	_selected_quest_id = quest_id
	_selected_quest_state = state
	_selected_choice_idx = -1
	_choice_entries.clear()

	_dialogue_body_label.visible = false
	_options_box.visible = false
	_quest_detail_box.visible = true
	_back_button.visible = true

	_quest_state_icon.texture = UiThemeFactory.get_ui_icon("quest_%s" % state)
	_quest_title_label.text = cfg.title
	_quest_title_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if state == "turnin" else UiThemeFactory.COL_GOLD)
	_quest_level_label.text = "Lv %d" % cfg.level
	_quest_level_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_MUTED)

	if state == "turnin":
		_quest_story_label.text = cfg.completion_text
	elif state == "in_progress":
		_quest_story_label.text = cfg.progress_text
	else:
		_quest_story_label.text = cfg.offer_text

	# Pull live progress from payload
	var prog_arr: Array = []
	for q_val: Variant in (_payload.get("quests", []) as Array):
		var qd: Dictionary = q_val as Dictionary
		if str(qd.get("quest_id", "")) == quest_id:
			prog_arr = qd.get("progress", []) as Array
			break

	for i: int in range(MAX_OBJECTIVE_ROWS):
		var olbl: Label = _obj_labels[i]
		if i < cfg.objectives.size() and cfg.objectives[i] != null:
			var obj: QuestObjective = cfg.objectives[i]
			var req: int = maxi(1, obj.required_count)
			var cur: int = mini(req, int(prog_arr[i])) if i < prog_arr.size() else 0
			var done: bool = (state == "turnin") or (cur >= req)
			var prefix: String = "[✓] " if done else "• "
			if state == "available":
				olbl.text = "• %s (0 / %d)" % [obj.get_display_label(), req]
				olbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_TEXT_PRIMARY)
			else:
				olbl.text = "%s%s (%d / %d)" % [prefix, obj.get_display_label(), cur, req]
				olbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if done else UiThemeFactory.COL_TEXT_PRIMARY)
			olbl.visible = true
		else:
			olbl.visible = false

	_xp_label.text = "+%d XP" % cfg.reward_xp
	_xp_label.visible = cfg.reward_xp > 0
	_gold_label.text = "+%dg" % cfg.reward_gold
	_gold_label.visible = cfg.reward_gold > 0
	_gold_icon.visible = cfg.reward_gold > 0

	if _starter_grant_label != null:
		if state == "available" and not cfg.accept_grant_items.is_empty():
			var counts: Dictionary = {}
			var order: Array[String] = []
			for raw_id: String in cfg.accept_grant_items:
				if not counts.has(raw_id):
					order.append(raw_id)
				counts[raw_id] = int(counts.get(raw_id, 0)) + 1
			var grant_parts: Array[String] = []
			for gid: String in order:
				var gcfg: ItemConfig = ItemRegistry.get_item(gid)
				var gname: String = gcfg.display_name if gcfg != null else gid
				var gqty: int = int(counts[gid])
				grant_parts.append("%dx %s" % [gqty, gname] if gqty > 1 else gname)
			_starter_grant_label.text = "Provided on Accept: %s" % ", ".join(grant_parts)
			_starter_grant_label.visible = true
		else:
			_starter_grant_label.visible = false

	if _prof_xp_label != null:
		if not cfg.reward_prof_xp.is_empty():
			var px_parts: Array[String] = []
			for pk_val: Variant in cfg.reward_prof_xp.keys():
				var pid: String = str(pk_val)
				var pamt: int = int(cfg.reward_prof_xp[pk_val])
				if pamt > 0:
					px_parts.append("+%d %s XP" % [pamt, ProfessionService.get_profession_display_name(pid)])
			_prof_xp_label.text = "  ·  ".join(px_parts)
			_prof_xp_label.visible = not px_parts.is_empty()
		else:
			_prof_xp_label.visible = false

	# Guaranteed item slots
	var g_count: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var slot: ItemSlotWidget = _guaranteed_slots[i]
		if i < cfg.guaranteed_items.size() and cfg.guaranteed_items[i] != null:
			var rew: QuestRewardEntry = cfg.guaranteed_items[i]
			var icfg: ItemConfig = ItemRegistry.get_item(rew.item_id)
			if icfg != null:
				var restricted: bool = icfg.is_equippable() and not bool(InventoryService.can_class_equip(_viewer_class_id, icfg).get("ok", false))
				var qty_str: String = "%d" % rew.quantity if rew.quantity > 1 else ""
				slot.set_slot_data(icfg, null, "Guaranteed Quest Reward", false, qty_str, Color.WHITE, false, _viewer_class_id, restricted)
				slot.visible = true
				g_count += 1
				continue
		slot.clear_slot()
		slot.visible = false
	_guaranteed_label.visible = g_count > 0
	_guaranteed_slots_box.visible = g_count > 0

	# Choose-1 item slots
	var c_count: int = 0
	for i: int in range(MAX_REWARD_SLOTS):
		var cslot: ItemSlotWidget = _choice_slots[i]
		if i < cfg.choice_items.size() and cfg.choice_items[i] != null:
			var crew: QuestRewardEntry = cfg.choice_items[i]
			var cicfg: ItemConfig = ItemRegistry.get_item(crew.item_id)
			if cicfg != null:
				_choice_entries.append(crew)
				c_count += 1
				continue
		cslot.clear_slot()
		cslot.visible = false
	_choice_label.visible = c_count > 0
	_choice_slots_box.visible = c_count > 0
	_choice_label.text = (
		"Choose ONE reward (click to select):" if state == "turnin"
		else "You will choose ONE of these rewards on turn-in:"
	)
	_refresh_choice_slots()

	if state == "available":
		_primary_btn.text = "Accept Quest"
		_primary_btn.disabled = false
		_primary_btn.visible = true
	elif state == "turnin":
		_primary_btn.text = "Complete Quest"
		_primary_btn.disabled = (c_count > 0 and _selected_choice_idx < 0)
		_primary_btn.visible = true
	else:
		_primary_btn.text = "In Progress"
		_primary_btn.disabled = true
		_primary_btn.visible = true

	_body_scroll.scroll_vertical = 0


func _refresh_choice_slots() -> void:
	for i: int in range(MAX_REWARD_SLOTS):
		var cslot: ItemSlotWidget = _choice_slots[i]
		if i < _choice_entries.size():
			var crew: QuestRewardEntry = _choice_entries[i]
			var cicfg: ItemConfig = ItemRegistry.get_item(crew.item_id)
			if cicfg != null:
				var restricted: bool = cicfg.is_equippable() and not bool(InventoryService.can_class_equip(_viewer_class_id, cicfg).get("ok", false))
				var is_selected: bool = (_selected_quest_state == "turnin" and i == _selected_choice_idx)
				var hint: String = "Selected Reward" if is_selected else ("Click to choose this reward" if _selected_quest_state == "turnin" else "Choose-1 Reward Preview")
				var qty_str: String = "%d" % crew.quantity if crew.quantity > 1 else ""
				cslot.set_slot_data(cicfg, null, hint, false, qty_str, Color.WHITE, is_selected, _viewer_class_id, restricted)
				cslot.visible = true
				continue
		cslot.clear_slot()
		cslot.visible = false


func _on_choice_slot_clicked(idx: int) -> void:
	if _selected_quest_state != "turnin":
		return
	if idx < 0 or idx >= _choice_entries.size():
		return
	_selected_choice_idx = idx
	_refresh_choice_slots()
	_primary_btn.disabled = false


func _on_back_pressed() -> void:
	if not _selected_quest_id.is_empty():
		_render_dialogue_node(str(_payload.get("greeting_node_id", "root")))
	else:
		_render_dialogue_node(str(_payload.get("greeting_node_id", "root")))


func _on_primary_action_pressed() -> void:
	if _selected_quest_id.is_empty():
		return
	if _selected_quest_state == "available":
		accept_quest_requested.emit(_selected_quest_id, _npc_id)
	elif _selected_quest_state == "turnin":
		if not _choice_entries.is_empty() and _selected_choice_idx < 0:
			return
		complete_quest_requested.emit(_selected_quest_id, _npc_id, _selected_choice_idx)
