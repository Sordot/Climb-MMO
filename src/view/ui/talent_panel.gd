class_name TalentPanel
extends CanvasLayer
## Client-only 3-Tree Specialization Talent Panel (T Key / Esc).
## Earns 1 point every 3 levels (Lv 3, 6, 9); includes hub-only Reset Talents (10g).

signal learn_talent_requested(talent_id: String)
signal reset_talents_requested()

var _payload: Dictionary = {}
var _in_hub: bool = true

@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _points_label: Label = $Panel/VBox/PointsLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _trees_box: HBoxContainer = $Panel/VBox/TreesBox
@onready var _reset_button: Button = $Panel/VBox/ResetButton


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_reset_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(func() -> void:
		_close_button.release_focus()
		visible = false
	)
	_reset_button.pressed.connect(func() -> void:
		_reset_button.release_focus()
		reset_talents_requested.emit()
	)


func set_in_hub(in_hub: bool) -> void:
	_in_hub = in_hub
	if visible:
		_refresh()


func update_talents(payload: Dictionary) -> void:
	_payload = payload
	_refresh()


func _refresh() -> void:
	TooltipOverlay.hide_now()
	if _trees_box == null:
		return

	var class_id: String = str(_payload.get("class_id", "knight"))
	var avail: int = int(_payload.get("available_points", 0))
	var total: int = int(_payload.get("total_points", 0))
	var spent: int = int(_payload.get("spent_points", 0))
	var reset_cost: int = int(_payload.get("reset_cost", 10))
	var ranks: Dictionary = _payload.get("ranks", {}) as Dictionary

	_title_label.text = "%s Talents [T]" % class_id.capitalize()
	_points_label.text = "Available Points: %d  ·  Total Earned: %d (1 pt at Lv 3, 6, 9)" % [avail, total]
	_reset_button.text = "Reset Talents (%dg — Hub Only)" % reset_cost
	_reset_button.disabled = spent <= 0 or not _in_hub

	for child: Node in _trees_box.get_children():
		child.queue_free()

	var talents: Array[TalentConfig] = TalentRegistry.get_talents_for_class(class_id)
	for tree_idx: int in range(3):
		var col_panel: PanelContainer = PanelContainer.new()
		col_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiThemeFactory.style_section_card(col_panel)
		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override(&"separation", 6)
		col_panel.add_child(vbox)

		var tree_title: String = "Spec %d" % (tree_idx + 1)
		var tree_nodes: Array[TalentConfig] = []
		for t: TalentConfig in talents:
			if t.tree_index == tree_idx:
				tree_title = t.tree_name
				tree_nodes.append(t)

		var header: Label = Label.new()
		header.text = tree_title
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.add_theme_font_size_override(&"font_size", 13)
		header.modulate = Color(0.95, 0.84, 0.42, 1.0)
		vbox.add_child(header)

		for t: TalentConfig in tree_nodes:
			var rank: int = int(ranks.get(t.talent_id, 0))
			var node_card: PanelContainer = PanelContainer.new()
			node_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			node_card.mouse_filter = Control.MOUSE_FILTER_PASS
			var normal_sb: StyleBoxFlat = UiThemeFactory.make_box(
				UiThemeFactory.COL_ROW_BG,
				UiThemeFactory.COL_EMERALD if rank > 0 else UiThemeFactory.COL_ROW_BORDER,
				1, 4, 7, 6
			)
			var hover_sb: StyleBoxFlat = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 7, 6)
			node_card.add_theme_stylebox_override(&"panel", normal_sb)

			var nvbox: VBoxContainer = VBoxContainer.new()
			nvbox.add_theme_constant_override(&"separation", 4)
			nvbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			node_card.add_child(nvbox)

			var name_lbl: Label = Label.new()
			name_lbl.text = "%s (%d/%d)" % [t.display_name, rank, t.max_rank]
			name_lbl.add_theme_font_size_override(&"font_size", 12)
			name_lbl.modulate = UiThemeFactory.COL_EMERALD if rank > 0 else Color.WHITE
			name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nvbox.add_child(name_lbl)

			var desc_lbl: Label = Label.new()
			desc_lbl.text = t.description
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_lbl.add_theme_font_size_override(&"font_size", 11)
			desc_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
			desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nvbox.add_child(desc_lbl)

			var btn: Button = Button.new()
			btn.text = "Maxed" if rank >= t.max_rank else "Learn (+1)"
			btn.focus_mode = Control.FOCUS_NONE
			btn.disabled = avail <= 0 or rank >= t.max_rank
			btn.add_theme_font_size_override(&"font_size", 11)
			var cap_t: TalentConfig = t
			var cap_r: int = rank
			node_card.mouse_entered.connect(func() -> void:
				node_card.add_theme_stylebox_override(&"panel", hover_sb)
				TooltipOverlay.show_talent(cap_t, cap_r)
			)
			node_card.mouse_exited.connect(func() -> void:
				node_card.add_theme_stylebox_override(&"panel", normal_sb)
				TooltipOverlay.hide_now()
			)
			btn.mouse_entered.connect(func() -> void:
				node_card.add_theme_stylebox_override(&"panel", hover_sb)
				TooltipOverlay.show_talent(cap_t, cap_r)
			)
			btn.mouse_exited.connect(func() -> void:
				node_card.add_theme_stylebox_override(&"panel", normal_sb)
				TooltipOverlay.hide_now()
			)
			var tid_cap: String = t.talent_id
			btn.pressed.connect(func() -> void:
				btn.release_focus()
				learn_talent_requested.emit(tid_cap)
			)
			nvbox.add_child(btn)
			vbox.add_child(node_card)

		_trees_box.add_child(col_panel)
