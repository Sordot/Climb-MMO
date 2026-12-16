class_name CraftingPanel
extends CanvasLayer
## Client-only Professions & Crafting Panel (Slice 0.6d polished).
## Zero horizontal scroll; hovering any recipe card displays the crafted item's full TooltipOverlay.

signal craft_requested(recipe_id: String)

var _professions_payload: Dictionary = {}
var _inventory_payload: Dictionary = {}

@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _prof_card: PanelContainer = $Panel/VBox/ProfCard
@onready var _prof_box: GridContainer = $Panel/VBox/ProfCard/ProfVBox/ProfBox
@onready var _recipe_card: PanelContainer = $Panel/VBox/RecipeCard
@onready var _recipe_scroll: ScrollContainer = $Panel/VBox/RecipeCard/RecipeVBox/RecipeScroll
@onready var _recipe_box: VBoxContainer = $Panel/VBox/RecipeCard/RecipeVBox/RecipeScroll/RecipeBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
	UiThemeFactory.apply_theme(self)
	UiThemeFactory.style_section_card(_prof_card)
	UiThemeFactory.style_section_card(_recipe_card)
	if _recipe_scroll != null:
		_recipe_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	visibility_changed.connect(func() -> void:
		if not visible:
			TooltipOverlay.hide_now()
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(func() -> void:
		_close_button.release_focus()
		visible = false
	)


func update_professions(payload: Dictionary) -> void:
	_professions_payload = payload
	_refresh()


func update_inventory(payload: Dictionary) -> void:
	_inventory_payload = payload
	if visible:
		_refresh()


func _refresh() -> void:
	TooltipOverlay.hide_now()
	if _prof_box == null or _recipe_box == null:
		return

	for child: Node in _prof_box.get_children():
		child.queue_free()

	var profs: Dictionary = _professions_payload.get("professions", {}) as Dictionary
	for pid: String in ["botany", "mining", "alchemy", "first_aid"]:
		var entry: Dictionary = profs.get(pid, {"level": 1, "xp": 0, "xp_to_next": 50}) as Dictionary
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override(&"font_size", 11)
		lbl.text = "%s: Lv %d (%d/%d XP)" % [
			pid.replace("_", " ").capitalize(),
			int(entry.get("level", 1)),
			int(entry.get("xp", 0)),
			int(entry.get("xp_to_next", 50)),
		]
		_prof_box.add_child(lbl)

	for child: Node in _recipe_box.get_children():
		child.queue_free()

	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	for recipe: RecipeConfig in RecipeRegistry.get_all_recipes():
		var card_panel: PanelContainer = PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		var normal_sb: StyleBoxFlat = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_BG, UiThemeFactory.COL_ROW_BORDER, 1, 4, 8, 6)
		var hover_sb: StyleBoxFlat = UiThemeFactory.make_box(UiThemeFactory.COL_ROW_HOVER_BG, UiThemeFactory.COL_ROW_HOVER_BORDER, 1, 4, 8, 6)
		card_panel.add_theme_stylebox_override(&"panel", normal_sb)

		var card: VBoxContainer = VBoxContainer.new()
		card.add_theme_constant_override(&"separation", 4)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_panel.add_child(card)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title: Label = Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_font_size_override(&"font_size", 12)
		var is_disc: bool = discovered.has(recipe.recipe_id)
		title.text = "%s  (%s)" % [recipe.display_name, recipe.profession_id.replace("_", " ").capitalize()]
		title.modulate = UiThemeFactory.COL_TEXT_PRIMARY if is_disc else UiThemeFactory.COL_GOLD
		row.add_child(title)

		if is_disc:
			row.add_child(UiThemeFactory.create_badge_pill("Discovered", UiThemeFactory.COL_TEXT_MUTED, 0.16))
		else:
			row.add_child(UiThemeFactory.create_badge_pill("+%d XP 1st Craft" % recipe.first_craft_char_xp, UiThemeFactory.COL_GOLD, 0.22))

		var can_craft: bool = _has_ingredients(recipe)
		var btn: Button = Button.new()
		btn.text = "Craft"
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = not can_craft
		btn.custom_minimum_size = Vector2(56.0, 22.0)
		btn.add_theme_font_size_override(&"font_size", 11)
		var rid_cap: String = recipe.recipe_id
		btn.pressed.connect(func() -> void:
			btn.release_focus()
			craft_requested.emit(rid_cap)
		)
		row.add_child(btn)
		card.add_child(row)

		var ing_lbl: Label = Label.new()
		ing_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ing_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ing_lbl.add_theme_font_size_override(&"font_size", 11)
		ing_lbl.modulate = UiThemeFactory.COL_EMERALD if can_craft else Color(0.92, 0.56, 0.56, 1.0)
		ing_lbl.text = "Needs: %s" % _format_ingredients(recipe)
		card.add_child(ing_lbl)

		if recipe.output_item != null:
			var out_cfg: ItemConfig = recipe.output_item
			card_panel.mouse_entered.connect(func() -> void:
				card_panel.add_theme_stylebox_override(&"panel", hover_sb)
				TooltipOverlay.show_item(out_cfg, null)
			)
			card_panel.mouse_exited.connect(func() -> void:
				card_panel.add_theme_stylebox_override(&"panel", normal_sb)
				TooltipOverlay.hide_now()
			)
			btn.mouse_entered.connect(func() -> void:
				card_panel.add_theme_stylebox_override(&"panel", hover_sb)
				TooltipOverlay.show_item(out_cfg, null)
			)
			btn.mouse_exited.connect(func() -> void:
				card_panel.add_theme_stylebox_override(&"panel", normal_sb)
				TooltipOverlay.hide_now()
			)

		_recipe_box.add_child(card_panel)


func _count_in_bag(item_id: String) -> int:
	var total: int = 0
	var bag_arr: Array = _inventory_payload.get("bag", []) as Array
	for item_val: Variant in bag_arr:
		var d: Dictionary = item_val as Dictionary
		if str(d.get("item_id", "")) == item_id:
			total += int(d.get("qty", 1))
	return total


func _has_ingredients(recipe: RecipeConfig) -> bool:
	if not recipe.ingredient_1_item_id.is_empty() and recipe.ingredient_1_qty > 0:
		if _count_in_bag(recipe.ingredient_1_item_id) < recipe.ingredient_1_qty:
			return false
	if not recipe.ingredient_2_item_id.is_empty() and recipe.ingredient_2_qty > 0:
		if _count_in_bag(recipe.ingredient_2_item_id) < recipe.ingredient_2_qty:
			return false
	return true


func _format_ingredients(recipe: RecipeConfig) -> String:
	var parts: Array[String] = []
	if not recipe.ingredient_1_item_id.is_empty() and recipe.ingredient_1_qty > 0:
		var cfg1: ItemConfig = ItemRegistry.get_item(recipe.ingredient_1_item_id)
		var n1: String = cfg1.display_name if cfg1 != null else recipe.ingredient_1_item_id
		parts.append("%s (%d/%d)" % [n1, _count_in_bag(recipe.ingredient_1_item_id), recipe.ingredient_1_qty])
	if not recipe.ingredient_2_item_id.is_empty() and recipe.ingredient_2_qty > 0:
		var cfg2: ItemConfig = ItemRegistry.get_item(recipe.ingredient_2_item_id)
		var n2: String = cfg2.display_name if cfg2 != null else recipe.ingredient_2_item_id
		parts.append("%s (%d/%d)" % [n2, _count_in_bag(recipe.ingredient_2_item_id), recipe.ingredient_2_qty])
	return ", ".join(parts)
