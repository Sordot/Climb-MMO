class_name CraftingPanel
extends CanvasLayer
## WoW-style two-pane Professions & Crafting Workbench UI (Slice 0.8e).
## All profession labels, recipe directory rows, output showcase slot, and 4 reagent slots are
## pre-pooled and dirty-checked in place (zero queue_free() churn, live stationary-cursor tooltips).

signal craft_requested(recipe_id: String)

const PROF_ORDER: Array[String] = ["botany", "mining", "alchemy", "first_aid"]
const MAX_REAGENT_SLOTS: int = 4


class RecipeRowEntry extends RefCounted:
	var recipe: RecipeConfig = null
	var panel: PanelContainer = null
	var name_lbl: Label = null
	var first_badge: Label = null
	var count_lbl: Label = null
	var is_hovered: bool = false
	var is_selected: bool = false
	var last_sig: String = ""


static var _row_sb_normal: StyleBoxFlat = null
static var _row_sb_hover: StyleBoxFlat = null
static var _row_sb_selected: StyleBoxFlat = null

var _professions_payload: Dictionary = {}
var _inventory_payload: Dictionary = {}
var _recipes: Array[RecipeConfig] = []
var _selected_recipe_id: String = ""

## prof_id -> Label
var _prof_labels: Dictionary = {}
var _prof_last_text: Dictionary = {}
var _row_entries: Array[RecipeRowEntry] = []
var _output_slot: ItemSlotWidget = null
var _reagent_slots: Array[ItemSlotWidget] = []
var _last_footer_sig: String = ""
var _last_detail_header_sig: String = ""

@onready var _header_icon: TextureRect = $Panel/VBox/Header/HeaderIcon
@onready var _title_label: Label = $Panel/VBox/Header/TitleLabel
@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _prof_card: PanelContainer = $Panel/VBox/ProfCard
@onready var _prof_grid: GridContainer = $Panel/VBox/ProfCard/ProfGrid
@onready var _dir_card: PanelContainer = $Panel/VBox/BodySplit/DirectoryCard
@onready var _dir_scroll: ScrollContainer = $Panel/VBox/BodySplit/DirectoryCard/DirVBox/DirScroll
@onready var _dir_list: VBoxContainer = $Panel/VBox/BodySplit/DirectoryCard/DirVBox/DirScroll/DirList
@onready var _detail_card: PanelContainer = $Panel/VBox/BodySplit/DetailCard
@onready var _output_slot_host: CenterContainer = $Panel/VBox/BodySplit/DetailCard/DetailVBox/OutputRow/OutputSlotHost
@onready var _output_title: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/OutputRow/OutputInfo/OutputTitle
@onready var _output_subtitle: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/OutputRow/OutputInfo/OutputSubtitle
@onready var _reward_label: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/OutputRow/OutputInfo/RewardLabel
@onready var _reagents_row: HBoxContainer = $Panel/VBox/BodySplit/DetailCard/DetailVBox/ReagentsRow
@onready var _bag_readout: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/FooterRow/BagReadout
@onready var _gold_icon: TextureRect = $Panel/VBox/BodySplit/DetailCard/DetailVBox/FooterRow/GoldIcon
@onready var _gold_label: Label = $Panel/VBox/BodySplit/DetailCard/DetailVBox/FooterRow/GoldLabel
@onready var _craft_button: Button = $Panel/VBox/BodySplit/DetailCard/DetailVBox/FooterRow/CraftButton


static func _ensure_row_styles() -> void:
	if _row_sb_normal != null or DisplayServer.get_name() == "headless":
		return
	_row_sb_normal = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 6, 4)
	_row_sb_hover = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 6, 4)
	_row_sb_selected = UiThemeFactory.make_box(Color(0.16, 0.19, 0.28, 0.98), UiThemeFactory.COL_GOLD, 2, 4, 5, 3)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	_ensure_row_styles()
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_prof_card)
	UiThemeFactory.style_section_card(_dir_card)
	UiThemeFactory.style_section_card(_detail_card)
	UiThemeFactory.apply_bold_font(_title_label, 14)
	UiThemeFactory.apply_bold_font(_output_title, 14)
	UiThemeFactory.apply_bold_font(_gold_label, 12)
	UiThemeFactory.apply_bold_font(_craft_button, 12)

	if _header_icon != null:
		_header_icon.texture = UiThemeFactory.get_ui_icon("icon_anvil")
		_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _gold_icon != null:
		_gold_icon.texture = UiThemeFactory.get_gold_coin_texture()
		_gold_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _dir_scroll != null:
		_dir_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	_build_pooled_professions()
	_build_pooled_workbench()
	_build_pooled_recipes()

	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
		else:
			_refresh()
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_craft_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(func() -> void:
		_close_button.release_focus()
		visible = false
	)
	_craft_button.pressed.connect(_on_craft_pressed)


func _build_pooled_professions() -> void:
	for pid: String in PROF_ORDER:
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 11)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prof_grid.add_child(lbl)
		_prof_labels[pid] = lbl
		_prof_last_text[pid] = ""


func _build_pooled_workbench() -> void:
	_output_slot = ItemSlotWidget.new("", 0)
	_output_slot_host.add_child(_output_slot)

	# Guardrail: Pre-pool 4 reagent slots so future 3-4 reagent recipes work out of the box.
	for i: int in range(MAX_REAGENT_SLOTS):
		var slot: ItemSlotWidget = ItemSlotWidget.new("", i)
		slot.visible = false
		_reagents_row.add_child(slot)
		_reagent_slots.append(slot)


func _build_pooled_recipes() -> void:
	_recipes = RecipeRegistry.get_all_recipes()
	for i: int in range(_recipes.size()):
		var recipe: RecipeConfig = _recipes[i]
		if recipe == null:
			continue
		if _selected_recipe_id.is_empty():
			_selected_recipe_id = recipe.recipe_id

		var entry: RecipeRowEntry = RecipeRowEntry.new()
		entry.recipe = recipe

		var row_panel: PanelContainer = PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		row_panel.add_theme_stylebox_override(&"panel", _row_sb_normal)
		entry.panel = row_panel

		var hbox: HBoxContainer = HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_theme_constant_override(&"separation", 6)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_panel.add_child(hbox)

		if recipe.output_item != null and recipe.output_item.icon != null:
			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.texture = recipe.output_item.icon
			icon_rect.custom_minimum_size = Vector2(24.0, 24.0)
			icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(icon_rect)

		var name_lbl: Label = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override(&"font_size", 11)
		name_lbl.text = recipe.display_name
		var r_col: Color = ItemConfig.get_rarity_color(recipe.output_item.rarity) if recipe.output_item != null else UiThemeFactory.COL_TEXT_PRIMARY
		name_lbl.add_theme_color_override(&"font_color", r_col)
		hbox.add_child(name_lbl)
		entry.name_lbl = name_lbl

		var first_badge: Label = UiThemeFactory.create_badge_pill("1st", UiThemeFactory.COL_GOLD, 0.24)
		hbox.add_child(first_badge)
		entry.first_badge = first_badge

		var count_lbl: Label = Label.new()
		count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiThemeFactory.apply_bold_font(count_lbl, 10)
		count_lbl.text = "[0]"
		hbox.add_child(count_lbl)
		entry.count_lbl = count_lbl

		var cap_entry: RecipeRowEntry = entry
		row_panel.mouse_entered.connect(func() -> void:
			cap_entry.is_hovered = true
			_apply_row_style(cap_entry)
			if cap_entry.recipe != null and cap_entry.recipe.output_item != null:
				TooltipOverlay.show_item(cap_entry.recipe.output_item, null, "Click to select recipe")
		)
		row_panel.mouse_exited.connect(func() -> void:
			cap_entry.is_hovered = false
			_apply_row_style(cap_entry)
			TooltipOverlay.hide_now()
		)
		row_panel.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
					row_panel.accept_event()
					_select_recipe(cap_entry.recipe.recipe_id)
		)

		_dir_list.add_child(row_panel)
		_row_entries.append(entry)


func _select_recipe(recipe_id: String) -> void:
	if _selected_recipe_id == recipe_id:
		return
	_selected_recipe_id = recipe_id
	_refresh()


func _apply_row_style(entry: RecipeRowEntry) -> void:
	if entry == null or entry.panel == null:
		return
	if entry.is_selected:
		entry.panel.add_theme_stylebox_override(&"panel", _row_sb_selected)
	elif entry.is_hovered:
		entry.panel.add_theme_stylebox_override(&"panel", _row_sb_hover)
	else:
		entry.panel.add_theme_stylebox_override(&"panel", _row_sb_normal)


func update_professions(payload: Dictionary) -> void:
	_professions_payload = payload
	if visible:
		_refresh()


func update_inventory(payload: Dictionary) -> void:
	_inventory_payload = payload
	if visible:
		_refresh()


func _refresh() -> void:
	# Guardrail: Never call TooltipOverlay.hide_now() on refresh so stationary-cursor tooltips
	# on reagent/output slots update live in place when materials are consumed.
	if _prof_grid == null or _output_slot == null:
		return

	_refresh_professions()
	_refresh_recipe_directory()
	_refresh_selected_workbench()


func _refresh_professions() -> void:
	var profs: Dictionary = _professions_payload.get("professions", {}) as Dictionary
	for pid: String in PROF_ORDER:
		var lbl: Label = _prof_labels.get(pid, null) as Label
		if lbl == null:
			continue
		var entry: Dictionary = profs.get(pid, {"level": 1, "xp": 0, "xp_to_next": 50}) as Dictionary
		var txt: String = "%s: Lv %d  (%d/%d XP)" % [
			pid.replace("_", " ").capitalize(),
			int(entry.get("level", 1)),
			int(entry.get("xp", 0)),
			int(entry.get("xp_to_next", 50)),
		]
		if txt != str(_prof_last_text.get(pid, "")):
			_prof_last_text[pid] = txt
			lbl.text = txt


func _refresh_recipe_directory() -> void:
	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	for entry: RecipeRowEntry in _row_entries:
		var r: RecipeConfig = entry.recipe
		if r == null:
			continue
		var is_sel: bool = (r.recipe_id == _selected_recipe_id)
		var is_disc: bool = discovered.has(r.recipe_id)
		var craft_cnt: int = _calc_max_craftable(r)
		var sig: String = "%d|%d|%d" % [1 if is_sel else 0, 1 if is_disc else 0, craft_cnt]
		if sig != entry.last_sig:
			entry.last_sig = sig
			entry.is_selected = is_sel
			entry.first_badge.visible = not is_disc and r.first_craft_char_xp > 0
			entry.count_lbl.text = "[%d]" % craft_cnt
			if craft_cnt > 0:
				entry.count_lbl.add_theme_color_override(&"font_color", UiThemeFactory.COL_EMERALD)
			else:
				entry.count_lbl.add_theme_color_override(&"font_color", Color(0.50, 0.54, 0.62, 0.85))
			_apply_row_style(entry)


func _refresh_selected_workbench() -> void:
	var recipe: RecipeConfig = _get_selected_recipe()
	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	var bag_cap: int = int(_inventory_payload.get("bag_capacity", 16))
	var gold: int = int(_inventory_payload.get("gold", 0))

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
	var prof_label: String = recipe.profession_id.replace("_", " ").capitalize()
	var type_label: String = _item_type_name(out_cfg.item_type)
	var hdr_sig: String = "%s|%d|%d" % [recipe.recipe_id, 1 if is_disc else 0, recipe.required_prof_level]
	if hdr_sig != _last_detail_header_sig:
		_last_detail_header_sig = hdr_sig
		_output_title.text = recipe.display_name
		_output_title.add_theme_color_override(&"font_color", ItemConfig.get_rarity_color(out_cfg.rarity))
		_output_subtitle.text = "%s (Lv %d+)  ·  %s" % [prof_label, recipe.required_prof_level, type_label]
		if is_disc:
			_reward_label.text = "+%d %s XP  ·  Discovered" % [recipe.profession_xp_reward, prof_label]
			_reward_label.modulate = UiThemeFactory.COL_TEXT_MUTED
		else:
			_reward_label.text = "+%d %s XP  ·  +%d 1st Craft Bonus!" % [recipe.profession_xp_reward, prof_label, recipe.first_craft_char_xp]
			_reward_label.modulate = UiThemeFactory.COL_GOLD

	# Update pooled 4-slot reagent row (hides unused slots cleanly).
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

	# Server-matched craft readiness checks: profession level, reagents, and bag space.
	var prof_lv: int = _get_prof_level(recipe.profession_id)
	var has_level: bool = prof_lv >= recipe.required_prof_level
	var has_room: bool = _can_fit_output(out_cfg, recipe.output_qty, bag_arr, bag_cap)
	var can_craft: bool = has_level and has_all_mats and has_room

	var craft_cnt: int = _calc_max_craftable(recipe)
	var footer_sig: String = "%d|%d|%d|%d|%d|%d|%d|%s" % [
		bag_arr.size(), bag_cap, gold, craft_cnt,
		1 if has_level else 0, 1 if has_all_mats else 0, 1 if has_room else 0,
		recipe.recipe_id
	]
	if footer_sig != _last_footer_sig:
		_last_footer_sig = footer_sig
		_bag_readout.text = "Bag: %d / %d" % [bag_arr.size(), bag_cap]
		_bag_readout.modulate = UiThemeFactory.COL_DANGER if bag_arr.size() >= bag_cap else Color(0.76, 0.82, 0.92, 1.0)
		_gold_label.text = "%dg" % gold

		_craft_button.disabled = not can_craft
		if not has_level:
			_craft_button.text = "Requires %s Lv %d" % [prof_label, recipe.required_prof_level]
			_craft_button.modulate = Color.WHITE
		elif not has_all_mats:
			_craft_button.text = "Missing Materials"
			_craft_button.modulate = Color.WHITE
		elif not has_room:
			_craft_button.text = "Bag Full"
			_craft_button.modulate = Color.WHITE
		else:
			_craft_button.text = "Craft (%d)" % craft_cnt
			_craft_button.modulate = UiThemeFactory.COL_EMERALD


func _get_selected_recipe() -> RecipeConfig:
	for r: RecipeConfig in _recipes:
		if r != null and r.recipe_id == _selected_recipe_id:
			return r
	return _recipes[0] if not _recipes.is_empty() else null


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
	var recipe: RecipeConfig = _get_selected_recipe()
	if recipe != null:
		craft_requested.emit(recipe.recipe_id)
