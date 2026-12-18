class_name TalentPanel
extends CanvasLayer
## WoW-style visual 3-Specialization Talent Tree UI (Slice 0.9 M4, Hotkey T / Esc).
## Pre-pools all 3 spec columns and 3x3=9 48x48 TalentNodeWidgets once (zero queue_free() churn),
## renders exact 1x 32x32 skill/class pixel icons, dirty-flagged prerequisite connector lines,
## and live stationary-cursor TooltipOverlay.show_talent() updates when spending points.

signal learn_talent_requested(talent_id: String)
signal reset_talents_requested()

const TREE_COUNT: int = 3
const MAX_TIERS_PER_TREE: int = 3


class TalentConnectorCanvas extends Control:
	var tier_unlocked: Array[bool] = [false, false, false]
	var tier_invested: Array[bool] = [false, false, false]
	var active_count: int = 1

	func _draw() -> void:
		if DisplayServer.get_name() == "headless":
			return
		var cx: float = size.x * 0.5
		# Vertical prerequisite connectors between Tier 0 -> Tier 1 -> Tier 2 node centers
		var y_centers: Array[float] = [34.0, 114.0, 194.0]
		for i: int in range(2):
			var y0: float = y_centers[i] + 24.0
			var y1: float = y_centers[i + 1] - 24.0
			var lit: bool = tier_invested[i] and (i + 1 < active_count)
			var col: Color = UiThemeFactory.COL_GOLD if lit else Color(0.24, 0.29, 0.40, 0.72)
			draw_line(Vector2(cx, y0), Vector2(cx, y1), col, 3.0 if lit else 2.0)
			# Small arrowhead notch pointing down into next tier
			draw_line(Vector2(cx - 4.0, y1 - 5.0), Vector2(cx, y1), col, 1.8)
			draw_line(Vector2(cx + 4.0, y1 - 5.0), Vector2(cx, y1), col, 1.8)


class TalentNodeSlot extends Panel:
	signal clicked(slot: TalentNodeSlot)

	static var _s_styles_ready: bool = false
	static var _sb_locked: StyleBoxFlat = null
	static var _sb_avail: StyleBoxFlat = null
	static var _sb_avail_hover: StyleBoxFlat = null
	static var _sb_invested: StyleBoxFlat = null
	static var _sb_invested_hover: StyleBoxFlat = null
	static var _sb_maxed: StyleBoxFlat = null
	static var _sb_maxed_hover: StyleBoxFlat = null

	var talent_cfg: TalentConfig = null
	var current_rank: int = 0
	var can_learn: bool = false
	var is_future_socket: bool = false
	var _is_hovered: bool = false
	var _last_sig: String = ""

	var _icon_rect: TextureRect = null
	var _rank_lbl: Label = null
	var _lock_lbl: Label = null

	static func _ensure_styles() -> void:
		if _s_styles_ready or DisplayServer.get_name() == "headless":
			return
		_s_styles_ready = true
		_sb_locked = UiThemeFactory.make_box(Color(0.05, 0.06, 0.09, 0.90), Color(0.20, 0.24, 0.34, 0.75), 1, 5, 0, 0)
		_sb_avail = UiThemeFactory.make_box(Color(0.08, 0.11, 0.17, 0.96), Color(0.45, 0.62, 0.88, 0.92), 2, 5, 0, 0)
		_sb_avail_hover = UiThemeFactory.make_box(Color(0.13, 0.18, 0.28, 0.98), UiThemeFactory.COL_GOLD, 2, 5, 0, 0)
		_sb_invested = UiThemeFactory.make_box(Color(0.06, 0.14, 0.11, 0.98), UiThemeFactory.COL_EMERALD, 2, 5, 0, 0)
		_sb_invested_hover = UiThemeFactory.make_box(Color(0.10, 0.20, 0.16, 0.98), Color(0.55, 1.0, 0.74, 1.0), 2, 5, 0, 0)
		_sb_maxed = UiThemeFactory.make_box(Color(0.16, 0.13, 0.05, 0.98), UiThemeFactory.COL_GOLD, 2, 5, 0, 0)
		_sb_maxed_hover = UiThemeFactory.make_box(Color(0.22, 0.18, 0.07, 0.98), Color(1.0, 0.94, 0.56, 1.0), 2, 5, 0, 0)

	func _init() -> void:
		custom_minimum_size = Vector2(48.0, 48.0)
		size = Vector2(48.0, 48.0)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _ready() -> void:
		if DisplayServer.get_name() == "headless":
			return
		_ensure_styles()
		# Exact 1x 32x32 centered skill/class icon (TEXTURE_FILTER_NEAREST)
		_icon_rect = TextureRect.new()
		_icon_rect.position = Vector2(8.0, 8.0)
		_icon_rect.size = Vector2(32.0, 32.0)
		_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_icon_rect)

		_lock_lbl = Label.new()
		_lock_lbl.text = "—"
		_lock_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_lock_lbl.modulate = Color(0.42, 0.48, 0.60, 0.70)
		_lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lock_lbl)

		_rank_lbl = Label.new()
		_rank_lbl.position = Vector2(2.0, 31.0)
		_rank_lbl.size = Vector2(44.0, 15.0)
		_rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(_rank_lbl, 10)
		UiThemeFactory.apply_hud_outline(_rank_lbl, 2)
		add_child(_rank_lbl)

		mouse_entered.connect(_on_enter)
		mouse_exited.connect(_on_exit)
		_apply_style()

	func set_node_data(cfg: TalentConfig, rank: int, avail_pts: int, icon_tex: Texture2D, future_tier_label: String = "") -> void:
		var is_fut: bool = (cfg == null)
		var learnable: bool = (cfg != null and avail_pts > 0 and rank < cfg.max_rank)
		var sig: String = "%s|%d|%d|%d|%s" % [
			cfg.talent_id if cfg != null else "FUTURE",
			rank,
			1 if learnable else 0,
			1 if is_fut else 0,
			future_tier_label
		]
		if sig == _last_sig:
			return
		_last_sig = sig
		talent_cfg = cfg
		current_rank = rank
		can_learn = learnable
		is_future_socket = is_fut

		if _icon_rect == null:
			return
		if cfg != null:
			_icon_rect.texture = icon_tex
			_icon_rect.visible = icon_tex != null
			var maxed: bool = rank >= cfg.max_rank
			_icon_rect.modulate = Color.WHITE if (rank > 0 or learnable) else Color(0.55, 0.58, 0.68, 0.78)
			_lock_lbl.visible = false
			_rank_lbl.visible = true
			_rank_lbl.text = "%d/%d" % [rank, cfg.max_rank]
			_rank_lbl.add_theme_color_override(
				&"font_color",
				UiThemeFactory.COL_GOLD if maxed else (UiThemeFactory.COL_EMERALD if rank > 0 else Color(0.74, 0.80, 0.90, 0.92))
			)
		else:
			_icon_rect.texture = null
			_icon_rect.visible = false
			_lock_lbl.visible = true
			_lock_lbl.text = future_tier_label if not future_tier_label.is_empty() else "—"
			_rank_lbl.visible = false

		_apply_style()
		# Guardrail: Live-refresh TooltipOverlay.show_talent() under stationary cursor when spending a point.
		if _is_hovered and _is_panel_visible():
			if talent_cfg != null:
				TooltipOverlay.show_talent(talent_cfg, current_rank)
			else:
				TooltipOverlay.hide_now()

	func _is_panel_visible() -> bool:
		var p: Node = get_parent()
		while p != null:
			if p is CanvasLayer:
				return (p as CanvasLayer).visible
			p = p.get_parent()
		return is_visible_in_tree()

	func _apply_style() -> void:
		_ensure_styles()
		if talent_cfg == null:
			add_theme_stylebox_override(&"panel", _sb_locked)
			return
		var maxed: bool = current_rank >= talent_cfg.max_rank
		if maxed:
			add_theme_stylebox_override(&"panel", _sb_maxed_hover if _is_hovered else _sb_maxed)
		elif current_rank > 0:
			add_theme_stylebox_override(&"panel", _sb_invested_hover if _is_hovered else _sb_invested)
		elif can_learn:
			add_theme_stylebox_override(&"panel", _sb_avail_hover if _is_hovered else _sb_avail)
		else:
			add_theme_stylebox_override(&"panel", _sb_avail if _is_hovered else _sb_locked)

	func _on_enter() -> void:
		_is_hovered = true
		_apply_style()
		if talent_cfg != null:
			TooltipOverlay.show_talent(talent_cfg, current_rank)

	func _on_exit() -> void:
		_is_hovered = false
		_apply_style()
		TooltipOverlay.hide_now()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
				accept_event()
				if mb.button_index == MOUSE_BUTTON_LEFT and talent_cfg != null and can_learn:
					clicked.emit(self)


class TreeColumnPool extends RefCounted:
	var header_lbl: Label = null
	var canvas: TalentConnectorCanvas = null
	var slots: Array[TalentNodeSlot] = []
	var name_labels: Array[Label] = []
	var last_header: String = ""
	var last_conn_sig: String = ""


static var _skill_icon_cache: Dictionary = {}

var _payload: Dictionary = {}
var _in_hub: bool = true
var _tree_pools: Array[TreeColumnPool] = []
var _last_class_id: String = ""
var _last_meta_sig: String = ""

@onready var _class_crest: TextureRect = $Panel/VBox/Header/ClassCrest
@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _points_badge: Label = $Panel/VBox/Header/PointsBadge
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _trees_box: HBoxContainer = $Panel/VBox/TreesBox
@onready var _reset_button: Button = $Panel/VBox/Footer/ResetButton


static func _get_skill_icon(skill_id: String, fallback_class_id: String) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	if not skill_id.is_empty():
		if _skill_icon_cache.has(skill_id):
			return _skill_icon_cache[skill_id] as Texture2D
		var path: String = "res://assets/icons/skills/%s.png" % skill_id
		var tex: Texture2D = null
		if ResourceLoader.exists(path):
			var res: Resource = ResourceLoader.load(path)
			if res is Texture2D:
				tex = res as Texture2D
		if tex == null:
			var abs_path: String = ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				var img: Image = Image.load_from_file(abs_path)
				if img != null and not img.is_empty():
					tex = ImageTexture.create_from_image(img)
		_skill_icon_cache[skill_id] = tex
		if tex != null:
			return tex
	return UiThemeFactory.get_class_crest(fallback_class_id)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.apply_bold_font(_title_label, 15)
	UiThemeFactory.apply_bold_font(_points_badge, 11)
	if _class_crest != null:
		_class_crest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_build_pooled_trees()

	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
		else:
			_refresh()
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


func _build_pooled_trees() -> void:
	for tree_idx: int in range(TREE_COUNT):
		var col_panel: PanelContainer = PanelContainer.new()
		col_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		UiThemeFactory.style_section_card(col_panel)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override(&"separation", 4)
		col_panel.add_child(vbox)

		var hdr: Label = Label.new()
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiThemeFactory.apply_bold_font(hdr, 12)
		hdr.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		hdr.text = "Spec %d" % (tree_idx + 1)
		vbox.add_child(hdr)

		var sep: HSeparator = HSeparator.new()
		vbox.add_child(sep)

		var tree_area: Control = Control.new()
		tree_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tree_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tree_area.custom_minimum_size = Vector2(170.0, 232.0)
		vbox.add_child(tree_area)

		var conn: TalentConnectorCanvas = TalentConnectorCanvas.new()
		conn.set_anchors_preset(Control.PRESET_FULL_RECT)
		conn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tree_area.add_child(conn)

		var pool: TreeColumnPool = TreeColumnPool.new()
		pool.header_lbl = hdr
		pool.canvas = conn

		var y_tops: Array[float] = [10.0, 90.0, 170.0]
		for tier_i: int in range(MAX_TIERS_PER_TREE):
			var holder: VBoxContainer = VBoxContainer.new()
			holder.anchor_left = 0.0
			holder.anchor_right = 1.0
			holder.offset_top = y_tops[tier_i]
			holder.offset_bottom = y_tops[tier_i] + 68.0
			holder.add_theme_constant_override(&"separation", 2)
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tree_area.add_child(holder)

			var center: CenterContainer = CenterContainer.new()
			center.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(center)

			var slot: TalentNodeSlot = TalentNodeSlot.new()
			slot.clicked.connect(_on_talent_slot_clicked)
			center.add_child(slot)
			pool.slots.append(slot)

			var n_lbl: Label = Label.new()
			n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n_lbl.clip_text = true
			n_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			n_lbl.add_theme_font_size_override(&"font_size", 10)
			n_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(n_lbl)
			pool.name_labels.append(n_lbl)

		_trees_box.add_child(col_panel)
		_tree_pools.append(pool)


func set_in_hub(in_hub: bool) -> void:
	_in_hub = in_hub
	if visible:
		_refresh()


func update_talents(payload: Dictionary) -> void:
	_payload = payload
	if visible:
		_refresh()


func _refresh() -> void:
	# Guardrail: Never blanket-hide TooltipOverlay so stationary-cursor talent tooltips update live in place.
	if _trees_box == null or _tree_pools.is_empty():
		return

	var class_id: String = str(_payload.get("class_id", "knight"))
	var avail: int = int(_payload.get("available_points", 0))
	var total: int = int(_payload.get("total_points", 0))
	var spent: int = int(_payload.get("spent_points", 0))
	var reset_cost: int = int(_payload.get("reset_cost", 10))
	var ranks: Dictionary = _payload.get("ranks", {}) as Dictionary

	if class_id != _last_class_id:
		_last_class_id = class_id
		if _class_crest != null:
			_class_crest.texture = UiThemeFactory.get_class_crest(class_id)
			_class_crest.visible = _class_crest.texture != null
		_title_label.text = "%s Talents  [T]" % class_id.capitalize()

	var meta_sig: String = "%d|%d|%d|%d|%d" % [avail, total, spent, reset_cost, 1 if _in_hub else 0]
	if meta_sig != _last_meta_sig:
		_last_meta_sig = meta_sig
		_points_badge.text = "Available: %d  (Total %d)" % [avail, total]
		var badge_col: Color = UiThemeFactory.COL_GOLD if avail > 0 else UiThemeFactory.COL_TEXT_MUTED
		_points_badge.add_theme_color_override(&"font_color", badge_col)
		_points_badge.add_theme_stylebox_override(
			&"normal",
			UiThemeFactory.make_box(Color(badge_col.r, badge_col.g, badge_col.b, 0.16), Color(badge_col.r, badge_col.g, badge_col.b, 0.65), 1, 4, 8, 3)
		)
		_reset_button.text = "Reset Talents (%dg — Hub Only)" % reset_cost
		_reset_button.disabled = spent <= 0 or not _in_hub

	var talents: Array[TalentConfig] = TalentRegistry.get_talents_for_class(class_id)
	for tree_idx: int in range(TREE_COUNT):
		var pool: TreeColumnPool = _tree_pools[tree_idx]
		var tree_title: String = "Spec %d" % (tree_idx + 1)
		var tree_nodes: Array[TalentConfig] = []
		var tree_spent: int = 0
		for t: TalentConfig in talents:
			if t.tree_index == tree_idx:
				tree_title = t.tree_name
				tree_nodes.append(t)
				tree_spent += int(ranks.get(t.talent_id, 0))

		var next_hdr: String = "%s (%d)" % [tree_title, tree_spent]
		if next_hdr != pool.last_header:
			pool.last_header = next_hdr
			pool.header_lbl.text = next_hdr

		var conn_parts: PackedStringArray = PackedStringArray()
		conn_parts.append(str(tree_nodes.size()))
		for tier_i: int in range(MAX_TIERS_PER_TREE):
			var slot: TalentNodeSlot = pool.slots[tier_i]
			var n_lbl: Label = pool.name_labels[tier_i]
			if tier_i < tree_nodes.size():
				var tcfg: TalentConfig = tree_nodes[tier_i]
				var r: int = int(ranks.get(tcfg.talent_id, 0))
				var icon_tex: Texture2D = _get_skill_icon(tcfg.target_skill_id, class_id)
				slot.set_node_data(tcfg, r, avail, icon_tex)
				n_lbl.text = tcfg.display_name
				n_lbl.modulate = UiThemeFactory.COL_GOLD if r >= tcfg.max_rank else (UiThemeFactory.COL_EMERALD if r > 0 else UiThemeFactory.COL_TEXT_PRIMARY)
				pool.canvas.tier_invested[tier_i] = r > 0
				pool.canvas.tier_unlocked[tier_i] = true
				conn_parts.append("1" if r > 0 else "0")
			else:
				var fut_tag: String = "T%d" % (tier_i + 1)
				slot.set_node_data(null, 0, 0, null, fut_tag)
				n_lbl.text = "Tier %d (Locked)" % (tier_i + 1)
				n_lbl.modulate = Color(0.45, 0.50, 0.60, 0.72)
				pool.canvas.tier_invested[tier_i] = false
				pool.canvas.tier_unlocked[tier_i] = false
				conn_parts.append("X")

		pool.canvas.active_count = tree_nodes.size()
		var conn_sig: String = "|".join(conn_parts)
		if conn_sig != pool.last_conn_sig:
			pool.last_conn_sig = conn_sig
			pool.canvas.queue_redraw()


func _on_talent_slot_clicked(slot: TalentNodeSlot) -> void:
	if slot != null and slot.talent_cfg != null and slot.can_learn:
		learn_talent_requested.emit(slot.talent_cfg.talent_id)
