class_name QuestTrackerHud
extends CanvasLayer
## Compact, non-blocking right-edge pooled Quest Tracker HUD (Slice 0.13).
## Pre-pools 4 quest entries x 3 objective lines (zero queue_free() churn),
## MOUSE_FILTER_IGNORE everywhere except the tiny collapse toggle,
## and hides completely when 0 quests are tracked or on --bot / --headless.

const MAX_TRACKED_QUESTS: int = 4
const MAX_OBJ_LINES: int = 3

class TrackerEntry extends RefCounted:
	var box: VBoxContainer = null
	var title_lbl: Label = null
	var obj_labels: Array[Label] = []

var _entries: Array[TrackerEntry] = []
var _collapsed: bool = false
var _bot_suppressed: bool = false
var _disabled: bool = false
var _last_sig: String = ""

@onready var _anchor: PanelContainer = $Anchor
@onready var _scroll_icon: TextureRect = $Anchor/VBox/HeaderRow/ScrollIcon
@onready var _header_label: Label = $Anchor/VBox/HeaderRow/HeaderLabel
@onready var _collapse_btn: Button = $Anchor/VBox/HeaderRow/CollapseButton
@onready var _entries_box: VBoxContainer = $Anchor/VBox/EntriesBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	_anchor.add_theme_stylebox_override(
		&"panel",
		UiThemeFactory.make_box(Color(0.045, 0.055, 0.082, 0.78), Color(0.76, 0.64, 0.30, 0.72), 1, 5, 9, 6)
	)
	_scroll_icon.texture = UiThemeFactory.get_ui_icon("icon_scroll")
	UiThemeFactory.apply_bold_font(_header_label, 11)
	UiThemeFactory.apply_hud_outline(_header_label, 2)
	_header_label.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)

	var btn_sb: StyleBoxFlat = UiThemeFactory.make_box(Color(0.10, 0.12, 0.18, 0.88), Color(0.36, 0.44, 0.58, 0.85), 1, 3, 2, 0)
	_collapse_btn.add_theme_stylebox_override(&"normal", btn_sb)
	_collapse_btn.pressed.connect(_on_collapse_pressed)

	_build_pool()


func _build_pool() -> void:
	for _i: int in range(MAX_TRACKED_QUESTS):
		var entry: TrackerEntry = TrackerEntry.new()
		var box: VBoxContainer = VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", 1)
		box.visible = false

		var tlbl: Label = Label.new()
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tlbl.clip_text = true
		tlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UiThemeFactory.apply_bold_font(tlbl, 11)
		UiThemeFactory.apply_hud_outline(tlbl, 2)
		box.add_child(tlbl)

		for _j: int in range(MAX_OBJ_LINES):
			var olbl: Label = Label.new()
			olbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			olbl.clip_text = true
			olbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			olbl.add_theme_font_size_override(&"font_size", 10)
			UiThemeFactory.apply_hud_outline(olbl, 2)
			olbl.visible = false
			box.add_child(olbl)
			entry.obj_labels.append(olbl)

		_entries_box.add_child(box)
		entry.box = box
		entry.title_lbl = tlbl
		_entries.append(entry)


func set_bot_suppressed(suppressed: bool) -> void:
	_bot_suppressed = suppressed
	if suppressed:
		visible = false


func clear_tracker() -> void:
	_last_sig = ""
	for e: TrackerEntry in _entries:
		e.box.visible = false
	visible = false


func update_tracker(quests_payload: Dictionary, tracked_ids: Array[String]) -> void:
	if _disabled or _bot_suppressed:
		visible = false
		return

	var active_dict: Dictionary = quests_payload.get("active", {}) as Dictionary
	var visible_ids: Array[String] = []
	for qid: String in tracked_ids:
		if active_dict.has(qid) and visible_ids.size() < MAX_TRACKED_QUESTS:
			visible_ids.append(qid)

	if visible_ids.is_empty():
		_last_sig = ""
		visible = false
		return

	var sig_parts: Array[String] = [str(_collapsed)]
	for qid: String in visible_ids:
		var prog: Array = (active_dict[qid] as Dictionary).get("progress", []) as Array
		sig_parts.append("%s:%s" % [qid, str(prog)])
	var sig: String = "|".join(sig_parts)
	if sig == _last_sig and visible:
		return
	_last_sig = sig

	_header_label.text = "Quests (%d)" % visible_ids.size()
	_entries_box.visible = not _collapsed
	_collapse_btn.text = "+" if _collapsed else "-"

	for i: int in range(MAX_TRACKED_QUESTS):
		var entry: TrackerEntry = _entries[i]
		if i < visible_ids.size():
			var qid: String = visible_ids[i]
			var cfg: QuestConfig = QuestRegistry.get_quest(qid)
			var prog: Array = (active_dict[qid] as Dictionary).get("progress", []) as Array
			if cfg == null:
				entry.box.visible = false
				continue
			var ready: bool = QuestLogPanel._is_quest_ready_from_payload(cfg, prog)
			entry.title_lbl.text = cfg.title
			entry.title_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if ready else Color(1.0, 0.92, 0.62, 1.0))

			if ready:
				entry.obj_labels[0].text = "  ✓ Ready to turn in (%s)" % DialogueRegistry.get_npc_display_name(cfg.turn_in_npc_id)
				entry.obj_labels[0].add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
				entry.obj_labels[0].visible = true
				for j: int in range(1, MAX_OBJ_LINES):
					entry.obj_labels[j].visible = false
			else:
				for j: int in range(MAX_OBJ_LINES):
					var olbl: Label = entry.obj_labels[j]
					if j < cfg.objectives.size() and cfg.objectives[j] != null:
						var obj: QuestObjective = cfg.objectives[j]
						var req: int = maxi(1, obj.required_count)
						var cur: int = mini(req, int(prog[j])) if j < prog.size() else 0
						var done: bool = cur >= req
						olbl.text = "  %s %s: %d/%d" % ["✓" if done else "•", obj.get_display_label(), cur, req]
						olbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD if done else Color(0.86, 0.90, 0.96, 0.96))
						olbl.visible = true
					else:
						olbl.visible = false
			entry.box.visible = true
		else:
			entry.box.visible = false

	visible = true
	_anchor.reset_size()


func _on_collapse_pressed() -> void:
	_collapsed = not _collapsed
	_entries_box.visible = not _collapsed
	_collapse_btn.text = "+" if _collapsed else "-"
	_anchor.reset_size()
