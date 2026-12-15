class_name CraftingPanel
extends CanvasLayer
## Client-only Professions & Crafting Panel (C Key / Esc).
## Displays 1-99 Profession levels and data-driven recipes with First-Craft Discovery XP tags.

signal craft_requested(recipe_id: String)

var _professions_payload: Dictionary = {}
var _inventory_payload: Dictionary = {}

@onready var _close_button: Button = $Panel/VBox/Header/CloseButton
@onready var _prof_box: VBoxContainer = $Panel/VBox/ProfBox
@onready var _recipe_box: VBoxContainer = $Panel/VBox/RecipeScroll/RecipeBox


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	visible = false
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
	if _prof_box == null or _recipe_box == null:
		return

	for child: Node in _prof_box.get_children():
		child.queue_free()

	var profs: Dictionary = _professions_payload.get("professions", {}) as Dictionary
	for pid: String in ["botany", "mining", "alchemy", "first_aid"]:
		var entry: Dictionary = profs.get(pid, {"level": 1, "xp": 0, "xp_to_next": 50}) as Dictionary
		var lbl: Label = Label.new()
		lbl.add_theme_font_size_override(&"font_size", 12)
		lbl.text = "%s: Lv %d  (XP %d / %d)" % [
			pid.capitalize(),
			int(entry.get("level", 1)),
			int(entry.get("xp", 0)),
			int(entry.get("xp_to_next", 50)),
		]
		_prof_box.add_child(lbl)

	for child: Node in _recipe_box.get_children():
		child.queue_free()

	var discovered: Array = _professions_payload.get("discovered_recipes", []) as Array
	for recipe: RecipeConfig in RecipeRegistry.get_all_recipes():
		var card: VBoxContainer = VBoxContainer.new()
		card.add_theme_constant_override(&"separation", 2)

		var row: HBoxContainer = HBoxContainer.new()
		var title: Label = Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_size_override(&"font_size", 12)
		var is_disc: bool = discovered.has(recipe.recipe_id)
		var badge: String = " [Discovered]" if is_disc else " [FIRST CRAFT +%d XP!]" % recipe.first_craft_char_xp
		title.text = "%s (%s)%s" % [recipe.display_name, recipe.profession_id.capitalize(), badge]
		title.modulate = Color(0.82, 0.86, 0.92, 1.0) if is_disc else Color(1.0, 0.88, 0.34, 1.0)

		var can_craft: bool = _has_ingredients(recipe)
		var btn: Button = Button.new()
		btn.text = "Craft"
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = not can_craft
		btn.add_theme_font_size_override(&"font_size", 11)
		var rid_cap: String = recipe.recipe_id
		btn.pressed.connect(func() -> void:
			btn.release_focus()
			craft_requested.emit(rid_cap)
		)
		row.add_child(title)
		row.add_child(btn)
		card.add_child(row)

		var ing_lbl: Label = Label.new()
		ing_lbl.add_theme_font_size_override(&"font_size", 11)
		ing_lbl.modulate = Color(0.7, 0.88, 0.72, 1.0) if can_craft else Color(0.86, 0.56, 0.56, 1.0)
		ing_lbl.text = "  Needs: %s" % _format_ingredients(recipe)
		card.add_child(ing_lbl)

		_recipe_box.add_child(card)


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
