class_name CharacterSheetPanel
extends CanvasLayer
## Unified 3-Tab Character Sheet ([C] Menu): Character (Live Stats & Portrait) | Skills (13 Professions) | Crafting.
## Left-anchored (568x498) to coexist side-by-side with standalone InventoryPanel [I] at 1152x648.
## All stat rows, buff slots, 13 skill rows, append-only recipe rows, and 4 reagent slots are pre-pooled
## with zero queue_free() churn and dirty-checked refreshes (1 Hz buff countdown split).

signal craft_requested(recipe_id: String)
signal cancel_craft_requested()

enum Tab {
	CHARACTER = 0,
	SKILLS = 1,
	CRAFTING = 2,
}

const FILTER_TABS: Array[Dictionary] = [
	{"id": "all", "label": "All"},
	{"id": "smithing", "label": "Smithing"},
	{"id": "carpentry", "label": "Carpentry"},
	{"id": "leathercraft", "label": "Leather"},
	{"id": "tailoring", "label": "Tailoring"},
	{"id": "tinkering", "label": "Tinkering"},
	{"id": "cooking", "label": "Cooking"},
	{"id": "alchemy", "label": "Alchemy"},
	{"id": "first_aid", "label": "First Aid"},
]
const MAX_REAGENT_SLOTS: int = 4
const MAX_BUFF_SLOTS: int = 4
const MIN_RECIPE_ROW_POOL: int = 24
const PORTRAIT_W: float = 132.0
const PORTRAIT_H: float = 144.0


class StatRowEntry extends RefCounted:
	var stat_key: String = ""
	var panel: PanelContainer = null
	var name_lbl: Label = null
	var val_lbl: Label = null
	var hovered: bool = false


class BuffRowEntry extends RefCounted:
	var panel: PanelContainer = null
	var badge_lbl: Label = null
	var name_lbl: Label = null
	var time_lbl: Label = null
	var cfg: StatusEffectConfig = null
	var rem_sec: float = 0.0
	var stacks: int = 1
	var hovered: bool = false


class SkillRowEntry extends RefCounted:
	var prof_id: String = ""
	var is_gathering: bool = false
	var panel: PanelContainer = null
	var name_lbl: Label = null
	var lv_lbl: Label = null
	var xp_bar: ProgressBar = null
	var xp_lbl: Label = null
	var chip_panel: PanelContainer = null
	var chip_lbl: Label = null
	var recipe_cnt_lbl: Label = null
	var craft_btn: Button = null
	var hovered: bool = false
	var last_sig: String = ""
	var cached_tier: int = -1
	var cached_level: int = 1
	var cached_xp: int = 0
	var cached_xp_next: int = 50


class RecipeRowEntry extends RefCounted:
	var recipe: RecipeConfig = null
	var panel: PanelContainer = null
	var name_lbl: Label = null
	var first_badge: Label = null
	var count_lbl: Label = null
	var is_hovered: bool = false
	var is_selected: bool = false
	var last_sig: String = ""


static var _sb_tab_idle: StyleBoxFlat = null
static var _sb_tab_active: StyleBoxFlat = null
static var _sb_filter_idle: StyleBoxFlat = null
static var _sb_filter_active: StyleBoxFlat = null
static var _sb_row_normal: StyleBoxFlat = null
static var _sb_row_hover: StyleBoxFlat = null
static var _sb_row_selected: StyleBoxFlat = null
static var _sb_stat_normal: StyleBoxFlat = null
static var _sb_stat_hover: StyleBoxFlat = null
static var _sb_chip_none: StyleBoxFlat = null
static var _sb_chip_t0: StyleBoxFlat = null
static var _sb_chip_t1: StyleBoxFlat = null
static var _sb_chip_t2: StyleBoxFlat = null

var _is_headless: bool = false
var _active_tab: int = Tab.CHARACTER
var _ui_built: bool = false

# Cached replicated state
var _last_snap: PlayerSnapshot = null
var _class_config: ClassConfig = null
var _inventory_payload: Dictionary = {}
var _professions_payload: Dictionary = {}
var _talent_ranks: Dictionary = {}
var _nearby_station_ids: PackedStringArray = PackedStringArray()
var _is_crafting_active: bool = false
var _craft_prog_value: float = 0.0
var _craft_prog_text: String = ""

# Dirty-check caches (zero 30 Hz churn)
var _last_char_stat_sig: String = ""
var _last_portrait_sig: String = ""
var _cached_stat_summary: Dictionary = {}
var _cached_active_buffs: Array[Dictionary] = []
var _buff_timer_accum: float = 0.0
var _last_gold_shown: int = -1

# Tab 1: Character widgets
var _tab_character: Control = null
var _portrait_rig: LayeredCharacterRig = null
var _identity_label: Label = null
var _xp_bar: ProgressBar = null
var _xp_label: Label = null
var _compact_summary_lbl: Label = null
var _durability_panel: PanelContainer = null
var _durability_lbl: Label = null
var _durability_hovered: bool = false
var _buff_empty_lbl: Label = null
var _buff_rows: Array[BuffRowEntry] = []
var _stat_rows: Dictionary = {} ## stat_key -> StatRowEntry

# Tab 2: Skills widgets (pre-pooled 13 rows)
var _tab_skills: Control = null
var _skill_rows: Dictionary = {} ## prof_id -> SkillRowEntry

# Tab 3: Crafting widgets (append-only recipe pool + 4 reagent slots)
var _tab_crafting: Control = null
var _filter_buttons: Dictionary = {} ## filter_id -> Button
var _active_filter_prof: String = "all"
var _all_recipes: Array[RecipeConfig] = []
var _selected_recipe_id: String = ""
var _dir_list: VBoxContainer = null
var _recipe_pool: Array[RecipeRowEntry] = []
var _output_slot: ItemSlotWidget = null
var _output_title: Label = null
var _output_subtitle: Label = null
var _reward_label: Label = null
var _station_label: Label = null
var _reagent_slots: Array[ItemSlotWidget] = []
var _craft_prog_row: HBoxContainer = null
var _craft_prog_bar: ProgressBar = null
var _craft_prog_label: Label = null
var _bag_readout: Label = null
var _craft_button: Button = null
var _last_detail_header_sig: String = ""
var _last_footer_sig: String = ""
var _last_craft_prog_sig: String = ""

@onready var _root_panel: PanelContainer = $Panel
@onready var _header_icon: TextureRect = $Panel/RootVBox/HeaderRow/HeaderIcon
@onready var _title_label: Label = $Panel/RootVBox/HeaderRow/TitleLabel
@onready var _gold_icon: TextureRect = $Panel/RootVBox/HeaderRow/GoldIcon
@onready var _gold_label: Label = $Panel/RootVBox/HeaderRow/GoldLabel
@onready var _close_button: Button = $Panel/RootVBox/HeaderRow/CloseButton
@onready var _char_tab_btn: Button = $Panel/RootVBox/TabBar/CharTabBtn
@onready var _skills_tab_btn: Button = $Panel/RootVBox/TabBar/SkillsTabBtn
@onready var _craft_tab_btn: Button = $Panel/RootVBox/TabBar/CraftTabBtn
@onready var _body_host: MarginContainer = $Panel/RootVBox/BodyHost


static func _ensure_styles() -> void:
	if _sb_tab_idle != null or DisplayServer.get_name() == "headless":
		return
	_sb_tab_idle = UiThemeFactory.make_box(Color(0.085, 0.102, 0.148, 0.94), Color(0.24, 0.30, 0.42, 0.90), 1, 4, 8, 4)
	_sb_tab_active = UiThemeFactory.make_box(Color(0.165, 0.195, 0.285, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 8, 3)
	_sb_filter_idle = UiThemeFactory.make_box(Color(0.085, 0.10, 0.145, 0.92), Color(0.24, 0.30, 0.42, 0.85), 1, 3, 4, 2)
	_sb_filter_active = UiThemeFactory.make_box(Color(0.16, 0.20, 0.30, 0.98), UiThemeFactory.COL_GOLD, 1, 3, 4, 2)
	_sb_row_normal = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 6, 4)
	_sb_row_hover = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 6, 4)
	_sb_row_selected = UiThemeFactory.make_box(Color(0.16, 0.19, 0.28, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 5, 3)
	_sb_stat_normal = UiThemeFactory.make_box(Color(0.075, 0.090, 0.132, 0.88), Color(0.18, 0.22, 0.32, 0.72), 1, 3, 7, 3)
	_sb_stat_hover = UiThemeFactory.make_box(Color(0.125, 0.155, 0.225, 0.96), Color(0.46, 0.58, 0.78, 0.92), 1, 3, 7, 3)
	_sb_chip_none = UiThemeFactory.make_box(Color(0.18, 0.08, 0.09, 0.92), Color(0.86, 0.38, 0.38, 0.88), 1, 3, 5, 1)
	_sb_chip_t0 = UiThemeFactory.make_box(Color(0.11, 0.13, 0.18, 0.94), Color(0.46, 0.52, 0.64, 0.88), 1, 3, 5, 1)
	_sb_chip_t1 = UiThemeFactory.make_box(Color(0.08, 0.18, 0.13, 0.95), UiThemeFactory.COL_EMERALD, 1, 3, 5, 1)
	_sb_chip_t2 = UiThemeFactory.make_box(Color(0.08, 0.15, 0.26, 0.96), Color(0.38, 0.76, 1.0, 0.96), 1, 3, 5, 1)


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	visible = false
	_all_recipes = RecipeRegistry.get_all_recipes()
	if not _all_recipes.is_empty():
		_selected_recipe_id = _all_recipes[0].recipe_id

	if not _is_headless:
		_ensure_styles()
		UiThemeFactory.apply_theme(self)
		if _title_label != null:
			UiThemeFactory.apply_bold_font(_title_label, 14)
		if _gold_label != null:
			UiThemeFactory.apply_bold_font(_gold_label, 12)
		if _header_icon != null:
			_header_icon.texture = UiThemeFactory.get_ui_icon("icon_anvil")
			_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if _gold_icon != null:
			_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
			_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_build_tab_character()
	_build_tab_skills()
	_build_tab_crafting()
	_ui_built = true

	if _close_button != null:
		_close_button.pressed.connect(func() -> void:
			_close_button.release_focus()
			visible = false
		)
	if _char_tab_btn != null:
		_char_tab_btn.pressed.connect(func() -> void: _char_tab_btn.release_focus(); open_tab(Tab.CHARACTER))
	if _skills_tab_btn != null:
		_skills_tab_btn.pressed.connect(func() -> void: _skills_tab_btn.release_focus(); open_tab(Tab.SKILLS))
	if _craft_tab_btn != null:
		_craft_tab_btn.pressed.connect(func() -> void: _craft_tab_btn.release_focus(); open_tab(Tab.CRAFTING))

	visibility_changed.connect(_on_visibility_changed)
	_apply_active_tab(Tab.CHARACTER, false)
	set_process(false)


func _process(delta: float) -> void:
	# Guardrail #2: Lightweight 1 Hz countdown refresh ONLY while visible on Tab 1 with active buffs.
	if _is_headless or not visible or _active_tab != Tab.CHARACTER or _cached_active_buffs.is_empty():
		set_process(false)
		return
	_buff_timer_accum += delta
	if _buff_timer_accum < 1.0:
		return
	var step_sec: float = _buff_timer_accum
	_buff_timer_accum = 0.0
	for i: int in range(mini(_cached_active_buffs.size(), _buff_rows.size())):
		var b: Dictionary = _cached_active_buffs[i]
		var next_rem: float = maxf(0.0, float(b["remaining_sec"]) - step_sec)
		b["remaining_sec"] = next_rem
		var row: BuffRowEntry = _buff_rows[i]
		row.rem_sec = next_rem
		row.time_lbl.text = _format_buff_time(next_rem)
		if row.hovered and row.cfg != null:
			TooltipOverlay.show_status(row.cfg, row.rem_sec, row.stacks)


func _on_visibility_changed() -> void:
	if not visible:
		TooltipOverlay.hide_now()
		_set_portrait_active(false)
		set_process(false)
		return
	_set_portrait_active(_active_tab == Tab.CHARACTER)
	_refresh_current_tab(true)
	_sync_buff_countdown_process()


func _set_portrait_active(active: bool) -> void:
	if _portrait_rig != null:
		_portrait_rig.set_preview_paused(not active)


func _sync_buff_countdown_process() -> void:
	var should_tick: bool = (
		not _is_headless
		and visible
		and _active_tab == Tab.CHARACTER
		and not _cached_active_buffs.is_empty()
	)
	_buff_timer_accum = 0.0
	set_process(should_tick)


func get_active_tab() -> int:
	return _active_tab


func get_panel_global_rect() -> Rect2:
	return _root_panel.get_global_rect() if (_root_panel != null and visible) else Rect2()


func get_recipe_pool_size() -> int:
	return _recipe_pool.size()


func get_visible_recipe_count() -> int:
	var cnt: int = 0
	for entry: RecipeRowEntry in _recipe_pool:
		if entry.panel != null and entry.panel.visible:
			cnt += 1
	return cnt


func get_skill_row_count() -> int:
	return _skill_rows.size()


func get_active_craft_filter() -> String:
	return _active_filter_prof


func open_tab(tab_idx: int) -> void:
	var clamped: int = clampi(tab_idx, Tab.CHARACTER, Tab.CRAFTING)
	_apply_active_tab(clamped, true)


func _apply_active_tab(tab_idx: int, do_refresh: bool) -> void:
	TooltipOverlay.hide_now()
	_active_tab = tab_idx
	if _tab_character != null:
		_tab_character.visible = (_active_tab == Tab.CHARACTER)
	if _tab_skills != null:
		_tab_skills.visible = (_active_tab == Tab.SKILLS)
	if _tab_crafting != null:
		_tab_crafting.visible = (_active_tab == Tab.CRAFTING)

	if not _is_headless:
		var btns: Array[Button] = [_char_tab_btn, _skills_tab_btn, _craft_tab_btn]
		for i: int in range(btns.size()):
			var b: Button = btns[i]
			if b == null:
				continue
			var is_act: bool = (i == _active_tab)
			b.add_theme_stylebox_override(&"normal", _sb_tab_active if is_act else _sb_tab_idle)
			b.add_theme_stylebox_override(&"hover", _sb_tab_active if is_act else _sb_row_hover)
			b.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if is_act else UiThemeFactory.COL_TEXT_PRIMARY)

	_set_portrait_active(visible and _active_tab == Tab.CHARACTER)
	_sync_buff_countdown_process()
	if do_refresh and visible:
		_refresh_current_tab(true)


## Called when pressing [E] at a Sanctuary Workshop Station — always jumps directly to Tab 3 (Crafting).
func open_for_profession(prof_id: String, _station_id: String = "") -> void:
	var target_prof: String = prof_id if _filter_buttons.has(prof_id) else "all"
	_set_filter(target_prof, false)
	_apply_active_tab(Tab.CRAFTING, false)
	visible = true
	_refresh_tab_crafting()


## Called by Tab 2's "Craft ->" button — jumps cleanly to Tab 3 pre-filtered to that profession.
func jump_to_craft_profession(prof_id: String) -> void:
	var target_prof: String = prof_id if _filter_buttons.has(prof_id) else "all"
	_set_filter(target_prof, false)
	_apply_active_tab(Tab.CRAFTING, true)


func set_nearby_stations(station_ids: PackedStringArray) -> void:
	if _nearby_station_ids == station_ids:
		return
	_nearby_station_ids = station_ids.duplicate()
	_last_detail_header_sig = ""
	_last_footer_sig = ""
	if visible and _active_tab == Tab.CRAFTING:
		_refresh_tab_crafting()


func update_combat_stats(snap: PlayerSnapshot, cls_cfg: ClassConfig) -> void:
	if snap == null:
		return
	_last_snap = snap
	if cls_cfg != null:
		_class_config = cls_cfg
	# Update cached active buff timers smoothly from snapshot without triggering full stat redraws.
	_sync_buff_timers_from_snapshot(snap.statuses)
	if visible and _active_tab == Tab.CHARACTER:
		_refresh_tab_character(false)


func update_inventory(payload: Dictionary) -> void:
	_inventory_payload = payload
	var gold: int = int(payload.get("gold", 0))
	if gold != _last_gold_shown and _gold_label != null:
		_last_gold_shown = gold
		_gold_label.text = "%dg" % gold
	if not visible:
		return
	match _active_tab:
		Tab.CHARACTER:
			_refresh_tab_character(false)
		Tab.SKILLS:
			_refresh_tab_skills()
		Tab.CRAFTING:
			_refresh_tab_crafting()


func update_professions(payload: Dictionary) -> void:
	_professions_payload = payload
	if not visible:
		return
	if _active_tab == Tab.SKILLS:
		_refresh_tab_skills()
	elif _active_tab == Tab.CRAFTING:
		_refresh_tab_crafting()


func update_talents(ranks: Dictionary) -> void:
	_talent_ranks = ranks.duplicate()
	if visible and _active_tab == Tab.CHARACTER:
		_refresh_tab_character(false)


func update_craft_channel(active: bool, progress: float, label_text: String) -> void:
	_is_crafting_active = active
	_craft_prog_value = clampf(progress, 0.0, 1.0)
	_craft_prog_text = label_text
	if _craft_prog_row == null or _craft_prog_bar == null or _craft_prog_label == null:
		return
	var prog_pct: int = int(roundf(_craft_prog_value * 100.0))
	var sig: String = "%d|%d|%s" % [1 if active else 0, prog_pct, label_text]
	if sig == _last_craft_prog_sig:
		return
	_last_craft_prog_sig = sig
	_craft_prog_row.visible = active
	if active:
		_craft_prog_bar.value = float(prog_pct)
		_craft_prog_label.text = "%s  (%d%%)" % [label_text if not label_text.is_empty() else "Crafting...", prog_pct]
	if visible and _active_tab == Tab.CRAFTING:
		_refresh_selected_workbench()


func _refresh_current_tab(force: bool) -> void:
	if not _ui_built:
		return
	var gold: int = int(_inventory_payload.get("gold", 0))
	if gold != _last_gold_shown and _gold_label != null:
		_last_gold_shown = gold
		_gold_label.text = "%dg" % gold
	match _active_tab:
		Tab.CHARACTER:
			_refresh_tab_character(force)
		Tab.SKILLS:
			_refresh_tab_skills()
		Tab.CRAFTING:
			_refresh_tab_crafting()


# ==============================================================================
# TAB 1: CHARACTER (PORTRAIT, XP/BAG/TALENTS, DURABILITY, BUFFS, & LIVE STATS)
# ==============================================================================

func _build_tab_character() -> void:
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.name = "TabCharacter"
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override(&"separation", 8)
	_body_host.add_child(hbox)
	_tab_character = hbox

	# --- Left Column (Portrait + Identity + XP + Compact Summary + Durability + Buffs) ---
	var left_card: PanelContainer = PanelContainer.new()
	left_card.custom_minimum_size = Vector2(210.0, 0.0)
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(left_card)
	hbox.add_child(left_card)

	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.add_theme_constant_override(&"separation", 5)
	left_card.add_child(left_vb)

	_identity_label = Label.new()
	_identity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_identity_label.text = "Lv 1 Human Knight"
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_identity_label, 12)
	left_vb.add_child(_identity_label)

	var portrait_center: CenterContainer = CenterContainer.new()
	left_vb.add_child(portrait_center)

	var portrait_frame: PanelContainer = PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(PORTRAIT_W + 8.0, PORTRAIT_H + 8.0)
	if not _is_headless:
		portrait_frame.add_theme_stylebox_override(
			&"panel",
			UiThemeFactory.make_box(Color(0.035, 0.045, 0.072, 0.98), Color(0.36, 0.42, 0.56, 0.92), 1, 5, 3, 3)
		)
	portrait_center.add_child(portrait_frame)

	var clip_box: Control = Control.new()
	clip_box.custom_minimum_size = Vector2(PORTRAIT_W, PORTRAIT_H)
	clip_box.clip_contents = true
	clip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(clip_box)

	var floor_line: ColorRect = ColorRect.new()
	floor_line.position = Vector2(12.0, PORTRAIT_H - 14.0)
	floor_line.size = Vector2(PORTRAIT_W - 24.0, 2.0)
	floor_line.color = Color(0.32, 0.38, 0.52, 0.45)
	floor_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_box.add_child(floor_line)

	if not _is_headless:
		_portrait_rig = LayeredCharacterRig.new()
		_portrait_rig.name = "CharSheetRig"
		_portrait_rig.position = Vector2(floorf(PORTRAIT_W * 0.5), PORTRAIT_H - 13.0)
		_portrait_rig.scale = Vector2(3.0, 3.0)
		_portrait_rig.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_portrait_rig.set_ui_preview_mode(true)
		_portrait_rig.set_preview_paused(true)
		clip_box.add_child(_portrait_rig)

	# Character XP Bar
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0.0, 15.0)
	_xp_bar.max_value = 100.0
	_xp_bar.value = 0.0
	_xp_bar.show_percentage = false
	_style_bar(_xp_bar, Color(0.50, 0.34, 0.88, 1.0))
	left_vb.add_child(_xp_bar)

	_xp_label = Label.new()
	_xp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_label.add_theme_font_size_override(&"font_size", 9)
	_xp_label.text = "XP: 0 / 550"
	_xp_bar.add_child(_xp_label)

	# Guardrail #4: Compact 1-line Bag & Talents summary beneath XP bar
	_compact_summary_lbl = Label.new()
	_compact_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compact_summary_lbl.add_theme_font_size_override(&"font_size", 10)
	_compact_summary_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	_compact_summary_lbl.text = "Bag: 0/16  ·  Talents: 0"
	left_vb.add_child(_compact_summary_lbl)

	# Gear Durability Pill (hoverable breakdown)
	_durability_panel = PanelContainer.new()
	_durability_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	if not _is_headless:
		_durability_panel.add_theme_stylebox_override(&"panel", _sb_stat_normal)
	left_vb.add_child(_durability_panel)

	_durability_lbl = Label.new()
	_durability_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_durability_lbl.add_theme_font_size_override(&"font_size", 10)
	_durability_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_durability_lbl.text = "Gear: 0/6 Equipped"
	_durability_panel.add_child(_durability_lbl)
	_durability_panel.mouse_entered.connect(func() -> void:
		_durability_hovered = true
		if not _is_headless:
			_durability_panel.add_theme_stylebox_override(&"panel", _sb_stat_hover)
		_show_durability_tooltip()
	)
	_durability_panel.mouse_exited.connect(func() -> void:
		_durability_hovered = false
		if not _is_headless:
			_durability_panel.add_theme_stylebox_override(&"panel", _sb_stat_normal)
		TooltipOverlay.hide_now()
	)

	# Active Buffs Strip (Pre-pooled 4 slots)
	var buff_hdr: Label = Label.new()
	buff_hdr.text = "ACTIVE BUFFS"
	buff_hdr.add_theme_font_size_override(&"font_size", 9)
	buff_hdr.modulate = UiThemeFactory.COL_GOLD
	left_vb.add_child(buff_hdr)

	var buff_box: VBoxContainer = VBoxContainer.new()
	buff_box.add_theme_constant_override(&"separation", 3)
	buff_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.add_child(buff_box)

	_buff_empty_lbl = Label.new()
	_buff_empty_lbl.text = "None active (Eat a meal or apply a Kit)"
	_buff_empty_lbl.add_theme_font_size_override(&"font_size", 9)
	_buff_empty_lbl.modulate = Color(0.56, 0.62, 0.72, 0.85)
	_buff_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	buff_box.add_child(_buff_empty_lbl)

	for i: int in range(MAX_BUFF_SLOTS):
		var brow: BuffRowEntry = _create_buff_row(buff_box)
		_buff_rows.append(brow)

	# --- Right Column (Categorized Live Combat Stats) ---
	var right_card: PanelContainer = PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(right_card)
	hbox.add_child(right_card)

	var right_scroll: ScrollContainer = ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_card.add_child(right_scroll)

	var right_vb: VBoxContainer = VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override(&"separation", 4)
	right_scroll.add_child(right_vb)

	_add_stat_section_header(right_vb, "SURVIVABILITY")
	_add_stat_row(right_vb, "max_hp", "Max Health")
	_add_stat_row(right_vb, "max_mana", "Max Mana")
	_add_stat_row(right_vb, "defense", "Defense")
	_add_stat_row(right_vb, "ooc_regen", "OOC HP Regen")
	_add_stat_row(right_vb, "dodge_cd", "Dodge Cooldown")

	var sep: HSeparator = HSeparator.new()
	right_vb.add_child(sep)

	_add_stat_section_header(right_vb, "WEAPON & OFFENSE")
	_add_stat_row(right_vb, "mainhand", "Mainhand")
	_add_stat_row(right_vb, "offhand", "Offhand")
	_add_stat_row(right_vb, "archetype", "Archetype")
	_add_stat_row(right_vb, "basic_damage", "Basic Damage")
	_add_stat_row(right_vb, "attack_speed", "Attack Speed")
	_add_stat_row(right_vb, "basic_dps", "Basic DPS")
	_add_stat_row(right_vb, "spell_power", "Spell / Heal Pwr")


func _add_stat_section_header(parent: VBoxContainer, title: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = title
	if not _is_headless:
		UiThemeFactory.apply_bold_font(lbl, 10)
	lbl.modulate = UiThemeFactory.COL_GOLD
	parent.add_child(lbl)


func _add_stat_row(parent: VBoxContainer, stat_key: String, label_text: String) -> void:
	var entry: StatRowEntry = StatRowEntry.new()
	entry.stat_key = stat_key

	var p: PanelContainer = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if not _is_headless:
		p.add_theme_stylebox_override(&"panel", _sb_stat_normal)
	parent.add_child(p)
	entry.panel = p

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 6)
	p.add_child(row)

	var nl: Label = Label.new()
	nl.text = label_text
	nl.add_theme_font_size_override(&"font_size", 11)
	nl.modulate = UiThemeFactory.COL_TEXT_MUTED
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(nl)
	entry.name_lbl = nl

	var vl: Label = Label.new()
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.clip_text = true
	vl.text = "—"
	if not _is_headless:
		UiThemeFactory.apply_bold_font(vl, 11)
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vl)
	entry.val_lbl = vl

	p.mouse_entered.connect(func() -> void:
		entry.hovered = true
		if not _is_headless:
			p.add_theme_stylebox_override(&"panel", _sb_stat_hover)
		_show_stat_tooltip(stat_key)
	)
	p.mouse_exited.connect(func() -> void:
		entry.hovered = false
		if not _is_headless:
			p.add_theme_stylebox_override(&"panel", _sb_stat_normal)
		TooltipOverlay.hide_now()
	)
	_stat_rows[stat_key] = entry


func _create_buff_row(parent: VBoxContainer) -> BuffRowEntry:
	var brow: BuffRowEntry = BuffRowEntry.new()
	var p: PanelContainer = PanelContainer.new()
	p.visible = false
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if not _is_headless:
		p.add_theme_stylebox_override(&"panel", _sb_stat_normal)
	parent.add_child(p)
	brow.panel = p

	var hb: HBoxContainer = HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override(&"separation", 4)
	p.add_child(hb)

	var bl: Label = Label.new()
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _is_headless:
		UiThemeFactory.apply_bold_font(bl, 9)
	hb.add_child(bl)
	brow.badge_lbl = bl

	var nl: Label = Label.new()
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.clip_text = true
	nl.add_theme_font_size_override(&"font_size", 9)
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(nl)
	brow.name_lbl = nl

	var tl: Label = Label.new()
	tl.add_theme_font_size_override(&"font_size", 9)
	tl.modulate = UiThemeFactory.COL_GOLD
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tl)
	brow.time_lbl = tl

	p.mouse_entered.connect(func() -> void:
		brow.hovered = true
		if brow.cfg != null:
			TooltipOverlay.show_status(brow.cfg, brow.rem_sec, brow.stacks)
	)
	p.mouse_exited.connect(func() -> void:
		brow.hovered = false
		TooltipOverlay.hide_now()
	)
	return brow


func _sync_buff_timers_from_snapshot(statuses: Array) -> void:
	if _cached_active_buffs.is_empty():
		return
	for entry_val: Variant in statuses:
		if not (entry_val is Array):
			continue
		var arr: Array = entry_val as Array
		if arr.size() < 4:
			continue
		var eid: String = str(arr[0])
		var rem_sec: float = maxf(0.0, float(arr[1]))
		for b: Dictionary in _cached_active_buffs:
			if str(b["effect_id"]) == eid:
				b["remaining_sec"] = rem_sec
				break


func _build_char_stat_signature(snap: PlayerSnapshot, eq_dict: Dictionary, bag_arr: Array, bag_cap: int) -> String:
	var eq_parts: PackedStringArray = PackedStringArray()
	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		if eq_dict.has(slot_key):
			var d: Dictionary = eq_dict[slot_key] as Dictionary
			eq_parts.append("%s:%s:%d" % [slot_key, str(d.get("item_id", "")), int(d.get("dur", -1))])
	var tal_parts: PackedStringArray = PackedStringArray()
	var tal_keys: Array = _talent_ranks.keys()
	tal_keys.sort()
	for tk_val: Variant in tal_keys:
		var rnk: int = int(_talent_ranks[tk_val])
		if rnk > 0:
			tal_parts.append("%s=%d" % [str(tk_val), rnk])
	# Guardrail #2: Hash active buffs strictly by (effect_id, stacks) — NEVER remaining_sec!
	var buff_parts: PackedStringArray = PackedStringArray()
	for st_val: Variant in snap.statuses:
		if st_val is Array and (st_val as Array).size() >= 4:
			var arr: Array = st_val as Array
			buff_parts.append("%s:%d" % [str(arr[0]), int(arr[3])])
	buff_parts.sort()
	return "%d|%s|%s|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s|%s" % [
		snap.level,
		snap.race_id,
		snap.class_id,
		snap.xp,
		snap.xp_to_next,
		int(roundf(snap.hp)),
		int(roundf(snap.max_hp)),
		int(roundf(snap.mana)),
		int(roundf(snap.max_mana)),
		bag_arr.size(),
		bag_cap,
		",".join(eq_parts),
		",".join(tal_parts),
		",".join(buff_parts),
	]


func _refresh_tab_character(force: bool) -> void:
	if _last_snap == null:
		return
	var snap: PlayerSnapshot = _last_snap
	var eq_dict: Dictionary = _inventory_payload.get("equipped", {}) as Dictionary
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var bag_cap: int = int(_inventory_payload.get("bag_capacity", CharacterRecord.DEFAULT_BAG_CAPACITY))

	var sig: String = _build_char_stat_signature(snap, eq_dict, bag_arr, bag_cap)
	if not force and sig == _last_char_stat_sig:
		return
	_last_char_stat_sig = sig

	var summary: Dictionary = PlayerCombatState.compute_character_stat_summary(
		_class_config,
		snap.level,
		eq_dict,
		_talent_ranks,
		snap.statuses,
		false
	)
	_cached_stat_summary = summary

	# Identity banner & Portrait (skipping bag_pack cleanly per Guardrail #4!)
	var race_name: String = RaceRegistry.get_display_name(snap.race_id)
	var cls_name: String = str(summary["class_name"])
	_identity_label.text = "Lv %d %s %s" % [snap.level, race_name, cls_name]
	if _class_config != null:
		_identity_label.add_theme_color_override(&"font_color", _class_config.accent_color)

	if _portrait_rig != null:
		var eq_ids: Dictionary = {}
		for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
			if eq_dict.has(slot_key):
				var d: Dictionary = eq_dict[slot_key] as Dictionary
				var iid: String = str(d.get("item_id", ""))
				if not iid.is_empty():
					eq_ids[slot_key] = iid
		# Fallback to snapshot equipped IDs if inventory payload hasn't arrived yet (still skipping bag_pack).
		if eq_ids.is_empty() and not snap.equipped_item_ids.is_empty():
			for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
				var sid: String = str(snap.equipped_item_ids.get(slot_key, ""))
				if not sid.is_empty():
					eq_ids[slot_key] = sid
		var p_sig: String = "%s|%s|%s" % [snap.race_id, snap.class_id, str(eq_ids)]
		if p_sig != _last_portrait_sig:
			_last_portrait_sig = p_sig
			var norm_race: String = snap.race_id.to_lower() if not snap.race_id.is_empty() else "human"
			_portrait_rig.apply_race(norm_race)
			_portrait_rig.apply_equipped_items(eq_ids)

	# XP bar + compact Bag / Talents summary
	var xp_req: int = maxi(1, snap.xp_to_next)
	if snap.level >= CharacterRecord.MAX_PHASE_0_LEVEL:
		_xp_bar.value = 100.0
		_xp_label.text = "MAX LEVEL (Lv %d)" % snap.level
	else:
		_xp_bar.value = clampf((float(snap.xp) / float(xp_req)) * 100.0, 0.0, 100.0)
		_xp_label.text = "XP: %d / %d" % [snap.xp, xp_req]

	var talents_spent: int = int(summary["total_talents_spent"])
	_compact_summary_lbl.text = "Bag: %d/%d  ·  Talents: %d" % [bag_arr.size(), bag_cap, talents_spent]

	# Durability summary pill
	var eq_cnt: int = int(summary["equipped_count"])
	var intact_cnt: int = int(summary["intact_count"])
	var low_cnt: int = int(summary["low_dur_count"])
	var broken_cnt: int = int(summary["broken_count"])
	var low_pct: int = int(summary["lowest_dur_pct"])
	if eq_cnt <= 0:
		_durability_lbl.text = "Gear: No Armor/Weapon"
		_durability_lbl.modulate = UiThemeFactory.COL_TEXT_MUTED
	elif broken_cnt > 0:
		_durability_lbl.text = "Gear: %d BROKEN! (%d/%d)" % [broken_cnt, intact_cnt, eq_cnt]
		_durability_lbl.modulate = UiThemeFactory.COL_DANGER
	elif low_cnt > 0:
		_durability_lbl.text = "Gear: %d Low (%d%% min)" % [low_cnt, low_pct]
		_durability_lbl.modulate = UiThemeFactory.COL_AMBER
	else:
		_durability_lbl.text = "Gear: %d/%d Intact (%d%%)" % [intact_cnt, eq_cnt, low_pct]
		_durability_lbl.modulate = UiThemeFactory.COL_EMERALD

	# Active Buffs (prioritize Well-Fed and Maintenance Kits first, up to 4 pooled rows)
	var raw_buffs: Array = summary.get("active_buffs", []) as Array
	var sorted_buffs: Array[Dictionary] = []
	for b_val: Variant in raw_buffs:
		var b: Dictionary = b_val as Dictionary
		if bool(b.get("is_well_fed", false)) or bool(b.get("is_maintenance_kit", false)):
			sorted_buffs.append(b.duplicate())
	for b_val: Variant in raw_buffs:
		var b: Dictionary = b_val as Dictionary
		if not bool(b.get("is_well_fed", false)) and not bool(b.get("is_maintenance_kit", false)):
			sorted_buffs.append(b.duplicate())
	_cached_active_buffs = sorted_buffs
	_buff_empty_lbl.visible = sorted_buffs.is_empty()
	for i: int in range(_buff_rows.size()):
		var brow: BuffRowEntry = _buff_rows[i]
		if i < sorted_buffs.size():
			var bd: Dictionary = sorted_buffs[i]
			brow.cfg = bd.get("config", null) as StatusEffectConfig
			brow.rem_sec = float(bd.get("remaining_sec", 0.0))
			brow.stacks = int(bd.get("stacks", 1))
			var tag: String = "[WF]" if bool(bd.get("is_well_fed", false)) else ("[KIT]" if bool(bd.get("is_maintenance_kit", false)) else "[%s]" % str(bd.get("badge_code", "FX")))
			brow.badge_lbl.text = tag
			brow.badge_lbl.modulate = bd.get("accent_color", UiThemeFactory.COL_EMERALD) as Color
			brow.name_lbl.text = str(bd.get("display_name", "Buff"))
			brow.time_lbl.text = _format_buff_time(brow.rem_sec)
			brow.panel.visible = true
		else:
			brow.cfg = null
			brow.panel.visible = false
	_sync_buff_countdown_process()

	# Populate Right Column Survivability & Offense Rows
	var max_hp_i: int = int(roundf(float(summary["max_hp"])))
	var cur_hp_i: int = int(roundf(snap.hp))
	var hp_txt: String = "%d / %d" % [cur_hp_i, max_hp_i] if cur_hp_i < max_hp_i else "%d" % max_hp_i
	var hp_col: Color = UiThemeFactory.COL_EMERALD if (float(summary["kit_hp"]) + float(summary["well_fed_hp"])) > 0.0 else UiThemeFactory.COL_TEXT_PRIMARY
	_set_stat_val("max_hp", hp_txt, hp_col)

	if bool(summary["uses_mana"]):
		var max_mp_i: int = int(roundf(float(summary["max_mana"])))
		var cur_mp_i: int = int(roundf(snap.mana))
		var mp_txt: String = "%d / %d" % [cur_mp_i, max_mp_i] if cur_mp_i < max_mp_i else "%d" % max_mp_i
		var mp_col: Color = Color(0.45, 0.80, 1.0, 1.0)
		_set_stat_val("max_mana", mp_txt, mp_col)
	else:
		_set_stat_val("max_mana", "None (Martial)", UiThemeFactory.COL_TEXT_MUTED)

	var total_def_i: int = int(roundf(float(summary["total_defense"])))
	var def_txt: String = "%d  (-%d/hit)" % [total_def_i, total_def_i]
	var def_col: Color = UiThemeFactory.COL_EMERALD if float(summary["kit_defense"]) > 0.0 else UiThemeFactory.COL_TEXT_PRIMARY
	_set_stat_val("defense", def_txt, def_col)

	var ooc_regen: float = float(summary["ooc_hp_regen"])
	var regen_col: Color = UiThemeFactory.COL_EMERALD if float(summary["well_fed_ooc_hp_regen"]) > 0.0 else UiThemeFactory.COL_TEXT_PRIMARY
	_set_stat_val("ooc_regen", "%.1f /sec" % ooc_regen, regen_col)

	var dodge_cd: float = float(summary["dodge_cooldown"])
	_set_stat_val("dodge_cd", "%.2fs" % dodge_cd, Color(0.74, 0.88, 1.0, 1.0) if dodge_cd < 1.0 else UiThemeFactory.COL_TEXT_PRIMARY)

	# Weapon & Offense
	var raw_mh: ItemConfig = summary.get("raw_mainhand_cfg", null) as ItemConfig
	if raw_mh == null:
		_set_stat_val("mainhand", "Unarmed", UiThemeFactory.COL_TEXT_MUTED)
	elif bool(summary["mainhand_broken"]):
		_set_stat_val("mainhand", "[BROKEN] %s" % raw_mh.display_name, UiThemeFactory.COL_DANGER)
	else:
		_set_stat_val("mainhand", raw_mh.display_name, ItemConfig.get_rarity_color(raw_mh.rarity))

	var raw_oh: ItemConfig = summary.get("raw_offhand_cfg", null) as ItemConfig
	if bool(summary["is_two_handed"]):
		_set_stat_val("offhand", "Locked (2H Weapon)", UiThemeFactory.COL_TEXT_MUTED)
	elif raw_oh == null:
		_set_stat_val("offhand", "Empty", UiThemeFactory.COL_TEXT_MUTED)
	elif bool(summary["offhand_broken"]):
		_set_stat_val("offhand", "[BROKEN] %s" % raw_oh.display_name, UiThemeFactory.COL_DANGER)
	elif bool(summary["is_dual_wield"]):
		_set_stat_val("offhand", "%s (DW +35%%)" % raw_oh.display_name, UiThemeFactory.COL_GOLD)
	else:
		_set_stat_val("offhand", raw_oh.display_name, ItemConfig.get_rarity_color(raw_oh.rarity))

	var mode_str: String = "Ranged" if bool(summary["basic_is_ranged"]) else "Melee"
	var arch_txt: String = "%s · %dpx %s" % [str(summary["archetype_label"]), int(roundf(float(summary["basic_range_px"]))), mode_str]
	_set_stat_val("archetype", arch_txt, UiThemeFactory.COL_GOLD if bool(summary["is_dual_wield"]) else UiThemeFactory.COL_TEXT_PRIMARY)

	var basic_dmg_i: int = int(roundf(float(summary["basic_damage"])))
	var dmg_boosted: bool = (
		float(summary["kit_melee_damage"]) > 0.0
		or float(summary["kit_ranged_damage"]) > 0.0
		or float(summary["well_fed_all_damage"]) > 0.0
	)
	_set_stat_val("basic_damage", "%d / hit" % basic_dmg_i, UiThemeFactory.COL_EMERALD if dmg_boosted else UiThemeFactory.COL_TEXT_PRIMARY)

	var atk_int: float = float(summary["basic_interval"])
	var atk_aps: float = float(summary["basic_attacks_per_sec"])
	_set_stat_val("attack_speed", "%.2fs  (%.2f/s)" % [atk_int, atk_aps], UiThemeFactory.COL_GOLD if bool(summary["is_dual_wield"]) else UiThemeFactory.COL_TEXT_PRIMARY)

	var basic_dps: float = float(summary["basic_dps"])
	_set_stat_val("basic_dps", "%.1f DPS" % basic_dps, UiThemeFactory.COL_GOLD)

	var sp_i: int = int(roundf(float(summary["spell_heal_power"])))
	var sp_col: Color = Color(0.68, 0.86, 1.0, 1.0) if sp_i > 0 else UiThemeFactory.COL_TEXT_MUTED
	_set_stat_val("spell_power", "+%d" % sp_i, sp_col)

	# Keep stationary hover tooltips live on gear swap!
	if _durability_hovered:
		_show_durability_tooltip()
	else:
		for sk_val: Variant in _stat_rows.keys():
			var se: StatRowEntry = _stat_rows[sk_val] as StatRowEntry
			if se != null and se.hovered:
				_show_stat_tooltip(se.stat_key)
				break


func _set_stat_val(stat_key: String, text_val: String, color_val: Color) -> void:
	var entry: StatRowEntry = _stat_rows.get(stat_key, null) as StatRowEntry
	if entry == null:
		return
	entry.val_lbl.text = text_val
	entry.val_lbl.add_theme_color_override(&"font_color", color_val)


func _show_durability_tooltip() -> void:
	if _cached_stat_summary.is_empty():
		return
	var slots: Array = _cached_stat_summary.get("durability_slots", []) as Array
	var lines: Array[String] = []
	if slots.is_empty():
		lines.append("[color=%s]No combat equipment worn.[/color]" % TooltipOverlay.HEX_MUTED)
	else:
		for s_val: Variant in slots:
			var s: Dictionary = s_val as Dictionary
			var pct: int = int(s["pct"])
			var col_hex: String = TooltipOverlay.HEX_RED if bool(s["broken"]) else (TooltipOverlay.HEX_AMBER if pct < 30 else TooltipOverlay.HEX_GREEN)
			var tag: String = " [BROKEN]" if bool(s["broken"]) else ""
			lines.append("[b]%s:[/b] %s — [color=%s]%d/%d (%d%%)%s[/color]" % [
				str(s["slot"]).capitalize(),
				str(s["name"]),
				col_hex,
				int(s["dur"]),
				int(s["max_dur"]),
				pct,
				tag,
			])
	TooltipOverlay.show_rich(
		"Gear Durability",
		UiThemeFactory.COL_GOLD,
		"Broken (0%) items grant zero combat stats",
		[],
		lines,
		"Repair all gear at Quartermaster or with a Field Repair Kit.",
		UiThemeFactory.COL_TEXT_MUTED,
		UiThemeFactory.COL_GOLD
	)


func _show_stat_tooltip(stat_key: String) -> void:
	if _cached_stat_summary.is_empty():
		return
	var s: Dictionary = _cached_stat_summary
	var lines: Array[String] = []
	var pills: Array[Dictionary] = []

	match stat_key:
		"max_hp":
			pills.append({"text": "Total %d HP" % int(roundf(float(s["max_hp"]))), "color": UiThemeFactory.COL_EMERALD})
			lines.append("Base Class (Lv %d): [color=%s]%d[/color]" % [int(s["level"]), TooltipOverlay.HEX_GOLD, int(roundf(float(s["base_hp"])))])
			lines.append("Equipment Bonus: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["equip_hp"])))])
			if float(s["well_fed_hp"]) > 0.0:
				lines.append("Well-Fed Meal: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["well_fed_hp"])))])
			if float(s["kit_hp"]) > 0.0:
				lines.append("Maintenance Kit: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["kit_hp"])))])
			TooltipOverlay.show_rich("Max Health", UiThemeFactory.COL_EMERALD, "Survivability", pills, lines, "Matches server vital formula 1:1.")
		"max_mana":
			if not bool(s["uses_mana"]):
				lines.append("[color=%s]%s does not use Mana.[/color]" % [TooltipOverlay.HEX_MUTED, str(s["class_name"])])
				TooltipOverlay.show_rich("Max Mana", UiThemeFactory.COL_TEXT_MUTED, "Resource", [], lines)
			else:
				pills.append({"text": "Total %d MP" % int(roundf(float(s["max_mana"]))), "color": Color(0.45, 0.80, 1.0, 1.0)})
				lines.append("Base Class (Lv %d): [color=%s]%d[/color]" % [int(s["level"]), TooltipOverlay.HEX_CYAN, int(roundf(float(s["base_mana"])))])
				if float(s["well_fed_mana"]) > 0.0:
					lines.append("Well-Fed Meal: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["well_fed_mana"])))])
				if float(s["kit_mana"]) > 0.0:
					lines.append("Maintenance Kit: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["kit_mana"])))])
				lines.append("OOC Mana Regen: [color=%s]+%.1f /sec[/color]" % [TooltipOverlay.HEX_CYAN, float(s["ooc_mana_regen"])])
				lines.append("In-Combat Regen: [color=%s]+%.1f /sec[/color]" % [TooltipOverlay.HEX_MUTED, float(s["in_combat_mana_regen"])])
				TooltipOverlay.show_rich("Max Mana", Color(0.45, 0.80, 1.0, 1.0), "Caster Resource", pills, lines)
		"defense":
			var tot_d: int = int(roundf(float(s["total_defense"])))
			pills.append({"text": "-%d dmg / hit" % tot_d, "color": UiThemeFactory.COL_GOLD})
			lines.append("Equipment Defense: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["equip_defense"])))])
			if float(s["kit_defense"]) > 0.0:
				lines.append("Maintenance Kit: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["kit_defense"])))])
			lines.append("[color=%s]Flat damage reduction subtracted from every incoming hit (min 1 dmg).[/color]" % TooltipOverlay.HEX_MUTED)
			var blk: float = float(s["block_reduction"])
			if blk > 0.0:
				lines.append("[color=%s]%s (RMB): Reduces frontal post-Defense damage by %d%%.[/color]" % [TooltipOverlay.HEX_GOLD, str(s["block_skill_name"]), int(roundf(blk * 100.0))])
			TooltipOverlay.show_rich("Defense", UiThemeFactory.COL_GOLD, "Flat Damage Mitigation", pills, lines)
		"ooc_regen":
			pills.append({"text": "%.1f HP/s" % float(s["ooc_hp_regen"]), "color": UiThemeFactory.COL_EMERALD})
			lines.append("Base Class Regen: [color=%s]%.1f /sec[/color]" % [TooltipOverlay.HEX_GOLD, float(s["base_ooc_hp_regen"])])
			if float(s["well_fed_ooc_hp_regen"]) > 0.0:
				lines.append("Well-Fed Bonus: [color=%s]+%.1f /sec[/color]" % [TooltipOverlay.HEX_GREEN, float(s["well_fed_ooc_hp_regen"])])
			lines.append("[color=%s]Restores health continuously while Out of Combat.[/color]" % TooltipOverlay.HEX_MUTED)
			TooltipOverlay.show_rich("Out-of-Combat HP Regen", UiThemeFactory.COL_EMERALD, "Sustain", pills, lines)
		"dodge_cd":
			pills.append({"text": "CD %.2fs" % float(s["dodge_cooldown"]), "color": Color(0.55, 0.85, 1.0, 1.0)})
			lines.append("Roll Duration: [color=%s]%.2fs[/color]" % [TooltipOverlay.HEX_GOLD, float(s["dodge_duration"])])
			lines.append("Invulnerable i-Frames: [color=%s]%.2fs[/color]" % [TooltipOverlay.HEX_GREEN, float(s["dodge_iframe_duration"])])
			lines.append("Roll Speed: [color=%s]%d px/s[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["dodge_speed"])))])
			TooltipOverlay.show_rich("Dodge Roll", Color(0.55, 0.85, 1.0, 1.0), "Mobility & Evasion", pills, lines, "Triggered with Shift + direction.")
		"mainhand":
			var mh_cfg: ItemConfig = s.get("raw_mainhand_cfg", null) as ItemConfig
			if mh_cfg != null:
				TooltipOverlay.show_item(mh_cfg, _dict_to_item_inst(s.get("raw_mainhand_entry", {}) as Dictionary), "Equip/Swap via Backpack [I]", str(s["class_id"]))
			else:
				lines.append("No weapon equipped — using Unarmed/Nunchucks fallback (0.40s / 0.75x).")
				TooltipOverlay.show_rich("Mainhand (Unarmed)", UiThemeFactory.COL_TEXT_MUTED, "Weapon Slot", [], lines)
		"offhand":
			var oh_cfg: ItemConfig = s.get("raw_offhand_cfg", null) as ItemConfig
			if bool(s["is_two_handed"]):
				lines.append("Your equipped two-handed weapon occupies both hands.")
				TooltipOverlay.show_rich("Offhand (Locked)", UiThemeFactory.COL_TEXT_MUTED, "2H Weapon Equipped", [], lines)
			elif oh_cfg != null:
				var note: String = "Dual-Wield Active: +35%% Offhand DMG (+%d), +9%% Attack Speed" % int(roundf(float(s["dw_oh_damage_contrib"]))) if bool(s["is_dual_wield"]) else "Equip/Swap via Backpack [I]"
				TooltipOverlay.show_item(oh_cfg, _dict_to_item_inst(s.get("raw_offhand_entry", {}) as Dictionary), note, str(s["class_id"]))
			else:
				lines.append("Equip a Shield (Knight), Focus (Wizard/Mystic), or 2nd Dagger (Bandit/Trapper).")
				TooltipOverlay.show_rich("Offhand (Empty)", UiThemeFactory.COL_TEXT_MUTED, "Offhand Slot", [], lines)
		"archetype":
			pills.append({"text": str(s["archetype_label"]), "color": UiThemeFactory.COL_GOLD})
			if bool(s["basic_is_ranged"]):
				lines.append("Attack Mode: [color=%s]Ranged Projectile[/color]" % TooltipOverlay.HEX_CYAN)
				lines.append("Range: [color=%s]%d px[/color]  ·  Projectile Speed: [color=%s]%d px/s[/color]" % [TooltipOverlay.HEX_GOLD, int(roundf(float(s["basic_range_px"]))), TooltipOverlay.HEX_CYAN, int(roundf(float(s["basic_proj_speed"])))])
			else:
				lines.append("Attack Mode: [color=%s]Melee Arc[/color]" % TooltipOverlay.HEX_AMBER)
				lines.append("Reach: [color=%s]%d px[/color]  ·  Hitbox Height: [color=%s]%d px[/color]" % [TooltipOverlay.HEX_GOLD, int(roundf(float(s["basic_range_px"]))), TooltipOverlay.HEX_GREEN, int(roundf(float(s["basic_hitbox_h"])))])
			if bool(s["basic_is_heavy"]):
				lines.append("[color=%s]Heavy Weapon: Deals bonus enemy stagger (0.22s).[/color]" % TooltipOverlay.HEX_AMBER)
			if bool(s["is_dual_wield"]):
				lines.append("[color=%s]Dual-Wield Daggers: +35%% Offhand DMG & 0.91x Swing Interval (+9%% Speed).[/color]" % TooltipOverlay.HEX_GOLD)
			TooltipOverlay.show_rich("Weapon Archetype", UiThemeFactory.COL_GOLD, "Hitbox & Reach Profile", pills, lines)
		"basic_damage":
			pills.append({"text": "%d DMG / hit" % int(roundf(float(s["basic_damage"]))), "color": UiThemeFactory.COL_GOLD})
			lines.append("LMB Base Damage: [color=%s]%d[/color]" % [TooltipOverlay.HEX_GOLD, int(roundf(float(s["basic_base_damage"])))])
			lines.append("Equipment Power: [color=%s]+%d[/color]%s" % [
				TooltipOverlay.HEX_GREEN,
				int(roundf(float(s["equip_damage"]))),
				" (incl. +%d DW OH)" % int(roundf(float(s["dw_oh_damage_contrib"]))) if float(s["dw_oh_damage_contrib"]) > 0.0 else "",
			])
			lines.append("Archetype Damage Mult: [color=%s]%.2fx[/color]" % [TooltipOverlay.HEX_CYAN, float(s["weapon_damage_mult"])])
			if float(s["kit_melee_damage"]) > 0.0:
				lines.append("Maintenance Kit (Melee): [color=%s]+%d[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["kit_melee_damage"])))])
			if float(s["kit_ranged_damage"]) > 0.0:
				lines.append("Maintenance Kit (Ranged/Staff): [color=%s]+%d[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["kit_ranged_damage"])))])
			if float(s["well_fed_all_damage"]) > 0.0:
				lines.append("Well-Fed Meal (All DMG): [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["well_fed_all_damage"])))])
			if float(s["basic_talent_mult"]) > 1.001:
				lines.append("Talent Multiplier: [color=%s]+%d%%[/color]" % [TooltipOverlay.HEX_VIOLET, int(roundf((float(s["basic_talent_mult"]) - 1.0) * 100.0))])
			TooltipOverlay.show_rich("Basic Attack Damage", UiThemeFactory.COL_GOLD, "LMB Resolved Formula", pills, lines)
		"attack_speed":
			pills.append({"text": "%.2fs / swing" % float(s["basic_interval"]), "color": UiThemeFactory.COL_GOLD})
			pills.append({"text": "%.2f /sec" % float(s["basic_attacks_per_sec"]), "color": Color(0.55, 0.85, 1.0, 1.0)})
			lines.append("Driven deterministically by your equipped weapon archetype.")
			if bool(s["is_dual_wield"]):
				lines.append("[color=%s]Dual-Wield Haste Active: 0.91x swing interval (+9%% faster).[/color]" % TooltipOverlay.HEX_GOLD)
			TooltipOverlay.show_rich("Attack Speed", UiThemeFactory.COL_GOLD, "Swing / Shot Cadence", pills, lines)
		"basic_dps":
			pills.append({"text": "%.1f DPS" % float(s["basic_dps"]), "color": UiThemeFactory.COL_GOLD})
			lines.append("Formula: [color=%s]%d DMG ÷ %.2fs = %.1f DPS[/color]" % [TooltipOverlay.HEX_GOLD, int(roundf(float(s["basic_damage"]))), float(s["basic_interval"]), float(s["basic_dps"])])
			lines.append("[color=%s]Sustained LMB basic attack throughput (excludes active cooldown skills).[/color]" % TooltipOverlay.HEX_MUTED)
			TooltipOverlay.show_rich("Basic Attack DPS", UiThemeFactory.COL_GOLD, "Sustained Output", pills, lines)
		"spell_power":
			pills.append({"text": "+%d Power" % int(roundf(float(s["spell_heal_power"]))), "color": Color(0.68, 0.86, 1.0, 1.0)})
			lines.append("Equipment Power: [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["equip_damage"])))])
			if float(s["kit_spell_heal_power"]) > 0.0:
				lines.append("Maintenance Kit (Spell/Heal): [color=%s]+%d[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["kit_spell_heal_power"])))])
			if float(s["well_fed_all_damage"]) > 0.0:
				lines.append("Well-Fed Meal (All DMG): [color=%s]+%d[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["well_fed_all_damage"])))])
			if float(s["talent_dmg_pct_sum"]) > 0.0:
				lines.append("Talent Damage Ranks: [color=%s]+%d%%[/color]" % [TooltipOverlay.HEX_VIOLET, int(roundf(float(s["talent_dmg_pct_sum"]) * 100.0))])
			if float(s["talent_heal_pct_sum"]) > 0.0:
				lines.append("Talent Heal Ranks: [color=%s]+%d%%[/color]" % [TooltipOverlay.HEX_GREEN, int(roundf(float(s["talent_heal_pct_sum"]) * 100.0))])
			if float(s["talent_shield_pct_sum"]) > 0.0:
				lines.append("Talent Shield Ranks: [color=%s]+%d%%[/color]" % [TooltipOverlay.HEX_CYAN, int(roundf(float(s["talent_shield_pct_sum"]) * 100.0))])
			lines.append("[color=%s]Adds flat power to skills, heals, HoTs, and shields.[/color]" % TooltipOverlay.HEX_MUTED)
			TooltipOverlay.show_rich("Spell & Healing Power", Color(0.68, 0.86, 1.0, 1.0), "Ability Scaling", pills, lines)


func _dict_to_item_inst(d: Dictionary) -> ItemInstance:
	if d.is_empty():
		return null
	var inst: ItemInstance = ItemInstance.new()
	inst.instance_uid = int(d.get("uid", 0))
	inst.item_id = str(d.get("item_id", ""))
	inst.quantity = int(d.get("qty", 1))
	inst.durability = int(d.get("dur", 100))
	return inst


static func _format_buff_time(rem_sec: float) -> String:
	var sec: float = maxf(0.0, rem_sec)
	if sec >= 60.0:
		return "%dm" % int(ceilf(sec / 60.0))
	return "%ds" % int(ceilf(sec))


# ==============================================================================
# TAB 2: SKILLS (ALL 13 PROFESSIONS — PRE-POOLED XP BARS, TOOL CHIPS & CRAFT JUMP)
# ==============================================================================

func _build_tab_skills() -> void:
	var card: PanelContainer = PanelContainer.new()
	card.name = "TabSkills"
	card.visible = false
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(card)
	_body_host.add_child(card)
	_tab_skills = card

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override(&"separation", 4)
	scroll.add_child(vb)

	# Section 1: 5 Gathering Professions
	var g_hdr_row: HBoxContainer = HBoxContainer.new()
	vb.add_child(g_hdr_row)
	var g_hdr: Label = Label.new()
	g_hdr.text = "GATHERING PROFESSIONS (5)"
	g_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g_hdr.modulate = UiThemeFactory.COL_EMERALD
	if not _is_headless:
		UiThemeFactory.apply_bold_font(g_hdr, 10)
	g_hdr_row.add_child(g_hdr)
	var g_sub: Label = Label.new()
	g_sub.text = "Tool Belt (Hover for Bonuses)"
	g_sub.add_theme_font_size_override(&"font_size", 9)
	g_sub.modulate = UiThemeFactory.COL_TEXT_MUTED
	g_hdr_row.add_child(g_sub)

	for pid: String in CharacterRecord.GATHERING_PROFESSIONS:
		_create_skill_row(vb, pid, true)

	var sep: HSeparator = HSeparator.new()
	vb.add_child(sep)

	# Section 2: 8 Crafting & Support Professions
	var c_hdr_row: HBoxContainer = HBoxContainer.new()
	vb.add_child(c_hdr_row)
	var c_hdr: Label = Label.new()
	c_hdr.text = "CRAFTING & SUPPORT PROFESSIONS (8)"
	c_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_hdr.modulate = UiThemeFactory.COL_GOLD
	if not _is_headless:
		UiThemeFactory.apply_bold_font(c_hdr, 10)
	c_hdr_row.add_child(c_hdr)
	var c_sub: Label = Label.new()
	c_sub.text = "Discovered / Quick Craft"
	c_sub.add_theme_font_size_override(&"font_size", 9)
	c_sub.modulate = UiThemeFactory.COL_TEXT_MUTED
	c_hdr_row.add_child(c_sub)

	for pid: String in CharacterRecord.CRAFTING_PROFESSIONS:
		_create_skill_row(vb, pid, false)


func _create_skill_row(parent: VBoxContainer, prof_id: String, is_gathering: bool) -> void:
	var entry: SkillRowEntry = SkillRowEntry.new()
	entry.prof_id = prof_id
	entry.is_gathering = is_gathering

	var p: PanelContainer = PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if not _is_headless:
		p.add_theme_stylebox_override(&"panel", _sb_stat_normal)
	parent.add_child(p)
	entry.panel = p

	var hb: HBoxContainer = HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override(&"separation", 7)
	p.add_child(hb)

	var nl: Label = Label.new()
	nl.custom_minimum_size = Vector2(92.0, 0.0)
	nl.text = ProfessionService.get_profession_display_name(prof_id)
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _is_headless:
		UiThemeFactory.apply_bold_font(nl, 11)
	hb.add_child(nl)
	entry.name_lbl = nl

	var ll: Label = Label.new()
	ll.custom_minimum_size = Vector2(54.0, 0.0)
	ll.text = "Lv 1/99"
	ll.add_theme_font_size_override(&"font_size", 10)
	ll.modulate = UiThemeFactory.COL_TEXT_MUTED
	ll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ll)
	entry.lv_lbl = ll

	var bar: ProgressBar = ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(0.0, 15.0)
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_bar(bar, Color(0.20, 0.68, 0.56, 1.0) if is_gathering else Color(0.84, 0.58, 0.18, 1.0))
	hb.add_child(bar)
	entry.xp_bar = bar

	var xpl: Label = Label.new()
	xpl.set_anchors_preset(Control.PRESET_FULL_RECT)
	xpl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xpl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xpl.add_theme_font_size_override(&"font_size", 9)
	xpl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xpl.text = "0 / 50 XP (0%)"
	bar.add_child(xpl)
	entry.xp_lbl = xpl

	if is_gathering:
		var chip: PanelContainer = PanelContainer.new()
		chip.custom_minimum_size = Vector2(118.0, 19.0)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not _is_headless:
			chip.add_theme_stylebox_override(&"panel", _sb_chip_none)
		hb.add_child(chip)
		entry.chip_panel = chip

		var cl: Label = Label.new()
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cl.add_theme_font_size_override(&"font_size", 9)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.text = "No Tool"
		chip.add_child(cl)
		entry.chip_lbl = cl

		p.mouse_entered.connect(func() -> void:
			entry.hovered = true
			if not _is_headless:
				p.add_theme_stylebox_override(&"panel", _sb_stat_hover)
			_show_gathering_tool_tooltip(entry)
		)
		p.mouse_exited.connect(func() -> void:
			entry.hovered = false
			if not _is_headless:
				p.add_theme_stylebox_override(&"panel", _sb_stat_normal)
			TooltipOverlay.hide_now()
		)
	else:
		var rcnt: Label = Label.new()
		rcnt.custom_minimum_size = Vector2(40.0, 0.0)
		rcnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rcnt.add_theme_font_size_override(&"font_size", 10)
		rcnt.modulate = UiThemeFactory.COL_TEXT_MUTED
		rcnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rcnt.text = "0/0"
		hb.add_child(rcnt)
		entry.recipe_cnt_lbl = rcnt

		var cbtn: Button = Button.new()
		cbtn.custom_minimum_size = Vector2(70.0, 20.0)
		cbtn.focus_mode = Control.FOCUS_NONE
		cbtn.add_theme_font_size_override(&"font_size", 10)
		cbtn.text = "Craft ->"
		if not _is_headless:
			cbtn.add_theme_stylebox_override(&"normal", _sb_filter_idle)
			cbtn.add_theme_stylebox_override(&"hover", _sb_filter_active)
		cbtn.pressed.connect(func() -> void:
			cbtn.release_focus()
			jump_to_craft_profession(prof_id)
		)
		hb.add_child(cbtn)
		entry.craft_btn = cbtn

		p.mouse_entered.connect(func() -> void:
			entry.hovered = true
			if not _is_headless:
				p.add_theme_stylebox_override(&"panel", _sb_stat_hover)
		)
		p.mouse_exited.connect(func() -> void:
			entry.hovered = false
			if not _is_headless:
				p.add_theme_stylebox_override(&"panel", _sb_stat_normal)
		)

	_skill_rows[prof_id] = entry


func _refresh_tab_skills() -> void:
	var profs: Dictionary = _professions_payload.get("professions", {}) as Dictionary
	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var tool_tiers: Dictionary = InventoryService.get_all_tool_tiers_from_payload(bag_arr)

	# Pre-count discovered / total unlocked recipes per crafting profession.
	var total_by_prof: Dictionary = {}
	var disc_by_prof: Dictionary = {}
	for r: RecipeConfig in _all_recipes:
		if r == null:
			continue
		if not _is_recipe_unlocked(r):
			continue
		total_by_prof[r.profession_id] = int(total_by_prof.get(r.profession_id, 0)) + 1
		if discovered.has(r.recipe_id):
			disc_by_prof[r.profession_id] = int(disc_by_prof.get(r.profession_id, 0)) + 1

	for pid_val: Variant in _skill_rows.keys():
		var pid: String = str(pid_val)
		var entry: SkillRowEntry = _skill_rows[pid] as SkillRowEntry
		if entry == null:
			continue
		var pdata: Dictionary = profs.get(pid, {"level": 1, "xp": 0, "xp_to_next": CharacterRecord.get_profession_xp_for_next_level(1)}) as Dictionary
		var lv: int = int(pdata.get("level", 1))
		var xp_cur: int = int(pdata.get("xp", 0))
		var xp_req: int = maxi(1, int(pdata.get("xp_to_next", CharacterRecord.get_profession_xp_for_next_level(lv))))
		var tier: int = int(tool_tiers.get(pid, -1)) if entry.is_gathering else -99
		var r_disc: int = int(disc_by_prof.get(pid, 0))
		var r_tot: int = int(total_by_prof.get(pid, 0))

		var sig: String = "%d|%d|%d|%d|%d|%d" % [lv, xp_cur, xp_req, tier, r_disc, r_tot]
		if sig == entry.last_sig:
			continue
		entry.last_sig = sig
		entry.cached_tier = tier
		entry.cached_level = lv
		entry.cached_xp = xp_cur
		entry.cached_xp_next = xp_req

		entry.lv_lbl.text = "Lv %d/99" % lv
		entry.lv_lbl.modulate = UiThemeFactory.COL_GOLD if lv > 1 else UiThemeFactory.COL_TEXT_MUTED

		if lv >= CharacterRecord.MAX_PROFESSION_LEVEL:
			entry.xp_bar.value = 100.0
			entry.xp_lbl.text = "MAX LEVEL"
		else:
			var pct: float = clampf((float(xp_cur) / float(xp_req)) * 100.0, 0.0, 100.0)
			entry.xp_bar.value = pct
			entry.xp_lbl.text = "%d / %d XP (%d%%)" % [xp_cur, xp_req, int(roundf(pct))]

		if entry.is_gathering:
			_apply_tool_tier_chip(entry, tier)
			if entry.hovered:
				_show_gathering_tool_tooltip(entry)
		else:
			entry.recipe_cnt_lbl.text = "%d/%d" % [r_disc, r_tot]
			entry.recipe_cnt_lbl.modulate = UiThemeFactory.COL_EMERALD if (r_tot > 0 and r_disc >= r_tot) else UiThemeFactory.COL_TEXT_MUTED


func _apply_tool_tier_chip(entry: SkillRowEntry, tier: int) -> void:
	if entry.chip_panel == null or entry.chip_lbl == null:
		return
	var sb: StyleBoxFlat = _sb_chip_none
	var col: Color = Color(1.0, 0.56, 0.56, 1.0)
	var label_txt: String = "No Tool"
	if tier == 0:
		sb = _sb_chip_t0
		col = UiThemeFactory.COL_TEXT_PRIMARY
		label_txt = "T0 Baseline"
	elif tier == 1:
		sb = _sb_chip_t1
		col = UiThemeFactory.COL_EMERALD
		label_txt = "T1 Crafted"
	elif tier >= 2:
		sb = _sb_chip_t2
		col = Color(0.55, 0.88, 1.0, 1.0)
		label_txt = "T2 Master"
	if not _is_headless:
		entry.chip_panel.add_theme_stylebox_override(&"panel", sb)
	entry.chip_lbl.text = label_txt
	entry.chip_lbl.add_theme_color_override(&"font_color", col)


## Guardrail #3: Single Source of Truth — computes live speed/bite/yield percentages directly from ProfessionService!
func _show_gathering_tool_tooltip(entry: SkillRowEntry) -> void:
	var pid: String = entry.prof_id
	var prof_name: String = ProfessionService.get_profession_display_name(pid)
	var tier: int = entry.cached_tier
	var pills: Array[Dictionary] = []
	var lines: Array[String] = []

	if tier < 0:
		pills.append({"text": "No Tool Carried", "color": UiThemeFactory.COL_DANGER})
		lines.append("[color=%s]You cannot gather %s nodes without a tool in your Bag.[/color]" % [TooltipOverlay.HEX_RED, prof_name])
		lines.append("Starter Tool: [color=%s]%s[/color]" % [TooltipOverlay.HEX_GOLD, ProfessionService.get_required_tool_label(pid, 0)])
		lines.append("[color=%s]Get a free Tier 0 tool from your Sanctuary Trainer intro quest or buy one from the Quartermaster.[/color]" % TooltipOverlay.HEX_MUTED)
		TooltipOverlay.show_rich("%s Tool Belt" % prof_name, UiThemeFactory.COL_DANGER, "Passive Bag Tool", pills, lines)
		return

	var active_tool_name: String = ProfessionService.get_required_tool_label(pid, tier)
	var chan_mult: float = ProfessionService.get_tool_channel_multiplier(tier)
	var speed_red_pct: int = int(roundf((1.0 - chan_mult) * 100.0))
	var yield_pct: int = int(roundf(ProfessionService.get_tool_bonus_yield_chance(tier) * 100.0))
	var bite_bonus: float = ProfessionService.get_fishing_bite_bonus_sec(tier)

	pills.append({"text": "Tier %d Active" % tier, "color": UiThemeFactory.COL_EMERALD if tier >= 1 else UiThemeFactory.COL_TEXT_PRIMARY})
	lines.append("Best Carried Tool: [color=%s]%s[/color]" % [TooltipOverlay.HEX_GOLD, active_tool_name])
	if pid == "fishing":
		lines.append("Bite Reaction Window: [color=%s]+%.2fs[/color]" % [TooltipOverlay.HEX_CYAN if bite_bonus > 0.0 else TooltipOverlay.HEX_MUTED, bite_bonus])
	else:
		lines.append("Gather Channel Speed: [color=%s]%s[/color]" % [
			TooltipOverlay.HEX_GREEN if speed_red_pct > 0 else TooltipOverlay.HEX_MUTED,
			"-%d%% duration" % speed_red_pct if speed_red_pct > 0 else "Baseline (0%%)",
		])
	lines.append("Bonus Yield Chance: [color=%s]+%d%%[/color]" % [TooltipOverlay.HEX_GREEN if yield_pct > 0 else TooltipOverlay.HEX_MUTED, yield_pct])

	var footer: String = "Maximum Tier 2 tool carried!"
	if tier < 2:
		var next_t: int = tier + 1
		var next_name: String = ProfessionService.get_required_tool_label(pid, next_t)
		var next_yield: int = int(roundf(ProfessionService.get_tool_bonus_yield_chance(next_t) * 100.0))
		if pid == "fishing":
			var next_bite: float = ProfessionService.get_fishing_bite_bonus_sec(next_t)
			footer = "Next: %s (+%.2fs bite, +%d%% yield)" % [next_name, next_bite, next_yield]
		else:
			var next_spd: int = int(roundf((1.0 - ProfessionService.get_tool_channel_multiplier(next_t)) * 100.0))
			footer = "Next: %s (-%d%% time, +%d%% yield)" % [next_name, next_spd, next_yield]

	TooltipOverlay.show_rich("%s Tool Belt" % prof_name, UiThemeFactory.COL_EMERALD, "Passive Bag Tool (Never Equipped)", pills, lines, footer)


# ==============================================================================
# TAB 3: CRAFTING (FULL PARITY + APPEND-ONLY POOL + 4 POOLED REAGENT SLOTS)
# ==============================================================================

func _build_tab_crafting() -> void:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.name = "TabCrafting"
	vb.visible = false
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override(&"separation", 6)
	_body_host.add_child(vb)
	_tab_crafting = vb

	# Compact 5-column Grid for all 9 filter buttons ("All" + 8 Crafting Professions)
	var filter_grid: GridContainer = GridContainer.new()
	filter_grid.columns = 5
	filter_grid.add_theme_constant_override(&"h_separation", 4)
	filter_grid.add_theme_constant_override(&"v_separation", 4)
	vb.add_child(filter_grid)

	for tab_def: Dictionary in FILTER_TABS:
		var fid: String = str(tab_def["id"])
		var flbl: String = str(tab_def["label"])
		var btn: Button = Button.new()
		btn.text = flbl
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 22.0)
		btn.add_theme_font_size_override(&"font_size", 10)
		btn.pressed.connect(func() -> void:
			btn.release_focus()
			_set_filter(fid, true)
		)
		filter_grid.add_child(btn)
		_filter_buttons[fid] = btn
	_refresh_filter_button_styles()

	# Two-Pane Split: Left Recipe Directory | Right Workbench Detail
	var split: HBoxContainer = HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override(&"separation", 8)
	vb.add_child(split)

	var dir_card: PanelContainer = PanelContainer.new()
	dir_card.custom_minimum_size = Vector2(226.0, 0.0)
	dir_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(dir_card)
	split.add_child(dir_card)

	var dir_vb: VBoxContainer = VBoxContainer.new()
	dir_vb.add_theme_constant_override(&"separation", 4)
	dir_card.add_child(dir_vb)

	var dir_hdr: Label = Label.new()
	dir_hdr.text = "RECIPES"
	dir_hdr.modulate = UiThemeFactory.COL_GOLD
	if not _is_headless:
		UiThemeFactory.apply_bold_font(dir_hdr, 10)
	dir_vb.add_child(dir_hdr)

	var dir_scroll: ScrollContainer = ScrollContainer.new()
	dir_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dir_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dir_vb.add_child(dir_scroll)

	_dir_list = VBoxContainer.new()
	_dir_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dir_list.add_theme_constant_override(&"separation", 3)
	dir_scroll.add_child(_dir_list)

	# Guardrail #1: Pre-allocate maxi(24, total_recipes) append-only pool — zero truncation, zero queue_free()!
	_ensure_recipe_row_pool(maxi(MIN_RECIPE_ROW_POOL, _all_recipes.size()))

	# Right Workbench Detail Card
	var detail_card: PanelContainer = PanelContainer.new()
	detail_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not _is_headless:
		UiThemeFactory.style_section_card(detail_card)
	split.add_child(detail_card)

	var det_vb: VBoxContainer = VBoxContainer.new()
	det_vb.add_theme_constant_override(&"separation", 7)
	detail_card.add_child(det_vb)

	var out_row: HBoxContainer = HBoxContainer.new()
	out_row.add_theme_constant_override(&"separation", 8)
	det_vb.add_child(out_row)

	var out_slot_host: CenterContainer = CenterContainer.new()
	out_row.add_child(out_slot_host)
	_output_slot = ItemSlotWidget.new()
	out_slot_host.add_child(_output_slot)

	var out_info: VBoxContainer = VBoxContainer.new()
	out_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out_info.add_theme_constant_override(&"separation", 2)
	out_row.add_child(out_info)

	_output_title = Label.new()
	_output_title.text = "Select a Recipe"
	_output_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_output_title, 13)
	out_info.add_child(_output_title)

	_output_subtitle = Label.new()
	_output_subtitle.add_theme_font_size_override(&"font_size", 10)
	_output_subtitle.modulate = UiThemeFactory.COL_TEXT_MUTED
	out_info.add_child(_output_subtitle)

	_reward_label = Label.new()
	_reward_label.add_theme_font_size_override(&"font_size", 10)
	out_info.add_child(_reward_label)

	_station_label = Label.new()
	_station_label.add_theme_font_size_override(&"font_size", 10)
	out_info.add_child(_station_label)

	det_vb.add_child(HSeparator.new())

	var reag_hdr: Label = Label.new()
	reag_hdr.text = "REQUIRED MATERIALS"
	reag_hdr.modulate = UiThemeFactory.COL_GOLD
	if not _is_headless:
		UiThemeFactory.apply_bold_font(reag_hdr, 10)
	det_vb.add_child(reag_hdr)

	var reag_row: HBoxContainer = HBoxContainer.new()
	reag_row.add_theme_constant_override(&"separation", 8)
	det_vb.add_child(reag_row)
	for i: int in range(MAX_REAGENT_SLOTS):
		var slot: ItemSlotWidget = ItemSlotWidget.new()
		slot.visible = false
		reag_row.add_child(slot)
		_reagent_slots.append(slot)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det_vb.add_child(spacer)

	# Live Craft Channel Progress Row (hidden when idle)
	_craft_prog_row = HBoxContainer.new()
	_craft_prog_row.visible = false
	_craft_prog_row.add_theme_constant_override(&"separation", 6)
	det_vb.add_child(_craft_prog_row)

	_craft_prog_bar = ProgressBar.new()
	_craft_prog_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_prog_bar.custom_minimum_size = Vector2(0.0, 20.0)
	_craft_prog_bar.max_value = 100.0
	_craft_prog_bar.value = 0.0
	_craft_prog_bar.show_percentage = false
	_style_bar(_craft_prog_bar, Color(0.88, 0.58, 0.16, 1.0))
	_craft_prog_row.add_child(_craft_prog_bar)

	_craft_prog_label = Label.new()
	_craft_prog_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_craft_prog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_craft_prog_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_craft_prog_label.add_theme_font_size_override(&"font_size", 10)
	_craft_prog_bar.add_child(_craft_prog_label)

	det_vb.add_child(HSeparator.new())

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 8)
	det_vb.add_child(footer)

	_bag_readout = Label.new()
	_bag_readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_readout.add_theme_font_size_override(&"font_size", 10)
	_bag_readout.text = "Bag: 0 / 16"
	footer.add_child(_bag_readout)

	_craft_button = Button.new()
	_craft_button.custom_minimum_size = Vector2(154.0, 28.0)
	_craft_button.focus_mode = Control.FOCUS_NONE
	_craft_button.text = "Craft"
	if not _is_headless:
		UiThemeFactory.apply_bold_font(_craft_button, 11)
	_craft_button.pressed.connect(_on_craft_pressed)
	footer.add_child(_craft_button)


## Guardrail #1: Append-only recipe row pool (zero queue_free() churn, zero silent truncation).
func _ensure_recipe_row_pool(required_count: int) -> void:
	while _recipe_pool.size() < required_count:
		var entry: RecipeRowEntry = RecipeRowEntry.new()
		var p: PanelContainer = PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.visible = false
		if not _is_headless:
			p.add_theme_stylebox_override(&"panel", _sb_row_normal)
		_dir_list.add_child(p)
		entry.panel = p

		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", 4)
		p.add_child(row)

		var name_lbl: Label = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.add_theme_font_size_override(&"font_size", 11)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_lbl)
		entry.name_lbl = name_lbl

		var first_badge: Label = Label.new()
		first_badge.text = "[NEW]"
		first_badge.add_theme_font_size_override(&"font_size", 9)
		first_badge.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD)
		first_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		first_badge.visible = false
		row.add_child(first_badge)
		entry.first_badge = first_badge

		var count_lbl: Label = Label.new()
		count_lbl.add_theme_font_size_override(&"font_size", 10)
		count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(count_lbl)
		entry.count_lbl = count_lbl

		p.mouse_entered.connect(func() -> void:
			entry.is_hovered = true
			_apply_recipe_row_style(entry)
		)
		p.mouse_exited.connect(func() -> void:
			entry.is_hovered = false
			_apply_recipe_row_style(entry)
		)
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and entry.recipe != null:
					p.accept_event()
					_selected_recipe_id = entry.recipe.recipe_id
					_refresh_tab_crafting()
		)
		_recipe_pool.append(entry)


func _set_filter(prof_id: String, do_refresh: bool) -> void:
	_active_filter_prof = prof_id
	_refresh_filter_button_styles()
	if do_refresh:
		_refresh_tab_crafting()


func _refresh_filter_button_styles() -> void:
	if _is_headless:
		return
	for fid_val: Variant in _filter_buttons.keys():
		var fid: String = str(fid_val)
		var btn: Button = _filter_buttons[fid] as Button
		if btn == null:
			continue
		var active: bool = (fid == _active_filter_prof)
		btn.add_theme_stylebox_override(&"normal", _sb_filter_active if active else _sb_filter_idle)
		btn.add_theme_stylebox_override(&"hover", _sb_filter_active if active else _sb_row_hover)
		btn.add_theme_color_override(&"font_color", UiThemeFactory.COL_GOLD if active else UiThemeFactory.COL_TEXT_PRIMARY)


func _apply_recipe_row_style(entry: RecipeRowEntry) -> void:
	if _is_headless or entry == null or entry.panel == null:
		return
	if entry.is_selected:
		entry.panel.add_theme_stylebox_override(&"panel", _sb_row_selected)
	elif entry.is_hovered:
		entry.panel.add_theme_stylebox_override(&"panel", _sb_row_hover)
	else:
		entry.panel.add_theme_stylebox_override(&"panel", _sb_row_normal)


func _refresh_tab_crafting() -> void:
	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	var filtered: Array[RecipeConfig] = []
	for r: RecipeConfig in _all_recipes:
		if r == null:
			continue
		if not _is_recipe_unlocked(r):
			continue
		if _active_filter_prof == "all" or r.profession_id == _active_filter_prof:
			filtered.append(r)

	# Ensure append-only pool covers all filtered recipes with zero truncation.
	_ensure_recipe_row_pool(filtered.size())

	var selected_visible: bool = false
	for r: RecipeConfig in filtered:
		if r.recipe_id == _selected_recipe_id:
			selected_visible = true
			break
	if not selected_visible and not filtered.is_empty():
		_selected_recipe_id = filtered[0].recipe_id

	for i: int in range(_recipe_pool.size()):
		var entry: RecipeRowEntry = _recipe_pool[i]
		if i < filtered.size():
			var r: RecipeConfig = filtered[i]
			entry.recipe = r
			entry.panel.visible = true
			var is_sel: bool = (r.recipe_id == _selected_recipe_id)
			var is_disc: bool = discovered.has(r.recipe_id)
			var craft_cnt: int = _calc_max_craftable(r)
			var sig: String = "%s|%d|%d|%d" % [r.recipe_id, 1 if is_sel else 0, 1 if is_disc else 0, craft_cnt]
			if sig != entry.last_sig:
				entry.last_sig = sig
				entry.is_selected = is_sel
				entry.name_lbl.text = r.display_name
				if r.output_item != null:
					entry.name_lbl.add_theme_color_override(&"font_color", ItemConfig.get_rarity_color(r.output_item.rarity))
				entry.first_badge.visible = not is_disc and r.first_craft_char_xp > 0
				entry.count_lbl.text = "[%d]" % craft_cnt
				entry.count_lbl.add_theme_color_override(
					&"font_color",
					UiThemeFactory.COL_EMERALD if craft_cnt > 0 else Color(0.50, 0.54, 0.62, 0.85)
				)
				_apply_recipe_row_style(entry)
		else:
			entry.recipe = null
			entry.is_selected = false
			entry.last_sig = ""
			entry.panel.visible = false

	_refresh_selected_workbench()


func _refresh_selected_workbench() -> void:
	if _output_slot == null:
		return
	var recipe: RecipeConfig = _get_selected_recipe()
	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var bag_cap: int = int(_inventory_payload.get("bag_capacity", CharacterRecord.DEFAULT_BAG_CAPACITY))

	if recipe == null or recipe.output_item == null:
		_output_slot.clear_slot()
		for slot: ItemSlotWidget in _reagent_slots:
			slot.visible = false
			slot.clear_slot()
		_craft_button.disabled = true
		_craft_button.text = "Select Recipe"
		return

	var out_cfg: ItemConfig = recipe.output_item
	var out_qty_str: String = "x%d" % recipe.output_qty if recipe.output_qty > 1 else ""
	_output_slot.set_slot_data(out_cfg, null, "", false, out_qty_str, Color.WHITE, false)

	var is_disc: bool = discovered.has(recipe.recipe_id)
	var prof_label: String = ProfessionService.get_profession_display_name(recipe.profession_id)
	var type_label: String = _item_type_name(out_cfg.item_type)
	var req_station: String = recipe.required_station_id
	var has_station: bool = req_station.is_empty() or _nearby_station_ids.has(req_station)
	var hdr_sig: String = "%s|%d|%d|%d" % [recipe.recipe_id, 1 if is_disc else 0, recipe.required_prof_level, 1 if has_station else 0]
	if hdr_sig != _last_detail_header_sig:
		_last_detail_header_sig = hdr_sig
		_output_title.text = recipe.display_name
		_output_title.add_theme_color_override(&"font_color", ItemConfig.get_rarity_color(out_cfg.rarity))
		_output_subtitle.text = "%s (Lv %d+)  ·  %s  ·  Cast %.1fs" % [prof_label, recipe.required_prof_level, type_label, recipe.get_craft_duration_sec()]
		if is_disc:
			_reward_label.text = "+%d %s XP  ·  Discovered" % [recipe.profession_xp_reward, prof_label]
			_reward_label.modulate = UiThemeFactory.COL_TEXT_MUTED
		else:
			_reward_label.text = "+%d %s XP  ·  +%d 1st Craft Bonus!" % [recipe.profession_xp_reward, prof_label, recipe.first_craft_char_xp]
			_reward_label.modulate = UiThemeFactory.COL_GOLD
		if req_station.is_empty():
			_station_label.text = "Field Craftable (Anywhere)"
			_station_label.modulate = UiThemeFactory.COL_EMERALD
		elif has_station:
			_station_label.text = "At %s (Ready)" % ProfessionService.get_station_display_name(req_station)
			_station_label.modulate = UiThemeFactory.COL_EMERALD
		else:
			var loc_str: String = "nearby" if req_station == "hearth" else "in Sanctuary Loft"
			_station_label.text = "Requires %s (%s)" % [ProfessionService.get_station_display_name(req_station), loc_str]
			_station_label.modulate = UiThemeFactory.COL_AMBER

	var reagents: Array = _get_recipe_reagents(recipe)
	var has_all_mats: bool = true
	for i: int in range(_reagent_slots.size()):
		var slot: ItemSlotWidget = _reagent_slots[i]
		if i < reagents.size():
			var pair: Array = reagents[i] as Array
			var item_id: String = str(pair[0])
			var need_qty: int = int(pair[1])
			var have_qty: int = _count_in_bag(item_id)
			var met: bool = have_qty >= need_qty
			if not met:
				has_all_mats = false
			var r_cfg: ItemConfig = ItemRegistry.get_item(item_id)
			var cnt_txt: String = "%d/%d" % [have_qty, need_qty]
			var cnt_col: Color = UiThemeFactory.COL_EMERALD if met else UiThemeFactory.COL_DANGER
			var hint: String = "Have %d / Need %d" % [have_qty, need_qty]
			slot.visible = true
			slot.set_slot_data(r_cfg, null, hint, not met, cnt_txt, cnt_col, false)
		else:
			slot.visible = false
			slot.clear_slot()

	var prof_lv: int = _get_prof_level(recipe.profession_id)
	var has_level: bool = prof_lv >= recipe.required_prof_level
	var has_room: bool = _can_fit_output(out_cfg, recipe.output_qty, bag_arr, bag_cap)
	var can_craft: bool = has_station and has_level and has_all_mats and has_room
	var craft_cnt: int = _calc_max_craftable(recipe)
	var footer_sig: String = "%d|%d|%d|%d|%d|%d|%d|%d|%s" % [
		bag_arr.size(), bag_cap, craft_cnt,
		1 if has_station else 0, 1 if has_level else 0, 1 if has_all_mats else 0, 1 if has_room else 0,
		1 if _is_crafting_active else 0,
		recipe.recipe_id
	]
	if footer_sig != _last_footer_sig:
		_last_footer_sig = footer_sig
		_bag_readout.text = "Bag: %d / %d" % [bag_arr.size(), bag_cap]
		_bag_readout.modulate = UiThemeFactory.COL_DANGER if bag_arr.size() >= bag_cap else Color(0.76, 0.82, 0.92, 1.0)
		if _is_crafting_active:
			_craft_button.disabled = false
			_craft_button.text = "Cancel Craft"
			_craft_button.modulate = UiThemeFactory.COL_DANGER
		else:
			_craft_button.disabled = not can_craft
			if not has_station:
				_craft_button.text = "Need %s" % ProfessionService.get_station_display_name(req_station)
				_craft_button.modulate = Color.WHITE
			elif not has_level:
				_craft_button.text = "Req %s Lv %d" % [prof_label, recipe.required_prof_level]
				_craft_button.modulate = Color.WHITE
			elif not has_all_mats:
				_craft_button.text = "Missing Materials"
				_craft_button.modulate = Color.WHITE
			elif not has_room:
				_craft_button.text = "Bag Full"
				_craft_button.modulate = Color.WHITE
			else:
				_craft_button.text = "Craft (%d) · %.1fs" % [craft_cnt, recipe.get_craft_duration_sec()]
				_craft_button.modulate = UiThemeFactory.COL_EMERALD


func _is_recipe_unlocked(recipe: RecipeConfig) -> bool:
	if recipe == null:
		return false
	if not recipe.requires_unlock:
		return true
	var learned: Array = _professions_payload.get("learned_recipes", []) as Array
	return learned.has(recipe.recipe_id)


func _get_selected_recipe() -> RecipeConfig:
	for r: RecipeConfig in _all_recipes:
		if r != null and r.recipe_id == _selected_recipe_id:
			return r
	return _all_recipes[0] if not _all_recipes.is_empty() else null


func _get_recipe_reagents(recipe: RecipeConfig) -> Array:
	var out: Array = []
	if not recipe.ingredient_1_item_id.is_empty() and recipe.ingredient_1_qty > 0:
		out.append([recipe.ingredient_1_item_id, recipe.ingredient_1_qty])
	if not recipe.ingredient_2_item_id.is_empty() and recipe.ingredient_2_qty > 0:
		out.append([recipe.ingredient_2_item_id, recipe.ingredient_2_qty])
	return out


func _get_prof_level(prof_id: String) -> int:
	var profs: Dictionary = _professions_payload.get("professions", {}) as Dictionary
	var entry: Dictionary = profs.get(prof_id, {"level": 1}) as Dictionary
	return int(entry.get("level", 1))


func _count_in_bag(item_id: String) -> int:
	var total: int = 0
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	for item_val: Variant in bag_arr:
		var d: Dictionary = item_val as Dictionary
		if str(d.get("item_id", "")) == item_id:
			total += int(d.get("qty", 1))
	return total


func _calc_max_craftable(recipe: RecipeConfig) -> int:
	var reagents: Array = _get_recipe_reagents(recipe)
	if reagents.is_empty():
		return 0
	var best: int = 999
	for pair_val: Variant in reagents:
		var pair: Array = pair_val as Array
		var have: int = _count_in_bag(str(pair[0]))
		var need: int = maxi(1, int(pair[1]))
		best = mini(best, int(have / need))
	return maxi(0, best)


func _can_fit_output(out_cfg: ItemConfig, out_qty: int, bag_arr: Array, bag_cap: int) -> bool:
	if bag_arr.size() < bag_cap:
		return true
	if out_cfg.max_stack > 1:
		for item_val: Variant in bag_arr:
			var d: Dictionary = item_val as Dictionary
			if str(d.get("item_id", "")) == out_cfg.item_id and int(d.get("qty", 1)) + out_qty <= out_cfg.max_stack:
				return true
	return false


func _item_type_name(t: ItemConfig.ItemType) -> String:
	match t:
		ItemConfig.ItemType.WEAPON:
			return "Weapon"
		ItemConfig.ItemType.ARMOR:
			return "Armor"
		ItemConfig.ItemType.CONSUMABLE:
			return "Consumable"
		_:
			return "Material"


func _on_craft_pressed() -> void:
	_craft_button.release_focus()
	if _is_crafting_active:
		cancel_craft_requested.emit()
		return
	var recipe: RecipeConfig = _get_selected_recipe()
	if recipe != null:
		craft_requested.emit(recipe.recipe_id)


func _style_bar(bar: ProgressBar, fill_col: Color) -> void:
	if _is_headless or bar == null:
		return
	var bg: StyleBoxFlat = UiThemeFactory.make_box(Color(0.04, 0.05, 0.08, 0.96), Color(0.24, 0.28, 0.38, 0.90), 1, 3, 0, 0)
	var fg: StyleBoxFlat = StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.corner_radius_top_left = 2
	fg.corner_radius_top_right = 2
	fg.corner_radius_bottom_left = 2
	fg.corner_radius_bottom_right = 2
	bar.add_theme_stylebox_override(&"background", bg)
	bar.add_theme_stylebox_override(&"fill", fg)
