class_name ProfessionService
extends RefCounted
## Server-authoritative service for 1-99 Professions, Gathering yields,
## Crafting + one-time First-Craft Discovery Character XP, and Talent learning/resets.

const GATHER_LEVEL_WINDOW: int = 5


static func add_profession_xp(record: CharacterRecord, prof_id: String, xp_amount: int) -> Dictionary:
	var entry: Dictionary = record.ensure_profession(prof_id)
	var lv: int = int(entry["level"])
	var xp: int = int(entry["xp"])
	var leveled_up: bool = false

	if lv < CharacterRecord.MAX_PROFESSION_LEVEL and xp_amount > 0:
		xp += xp_amount
		while lv < CharacterRecord.MAX_PROFESSION_LEVEL:
			var needed: int = CharacterRecord.get_profession_xp_for_next_level(lv)
			if xp >= needed:
				xp -= needed
				lv += 1
				leveled_up = true
			else:
				break
		if lv >= CharacterRecord.MAX_PROFESSION_LEVEL:
			xp = 0

	entry["level"] = lv
	entry["xp"] = xp
	return {"level": lv, "xp": xp, "leveled_up": leveled_up}


static func award_character_xp(record: CharacterRecord, xp_amount: int) -> Dictionary:
	var leveled_up: bool = false
	if xp_amount <= 0 or record.level >= CharacterRecord.MAX_PHASE_0_LEVEL:
		return {"xp_gained": 0, "leveled_up": false}

	record.xp += xp_amount
	while record.level < CharacterRecord.MAX_PHASE_0_LEVEL:
		var needed: int = CharacterRecord.get_xp_for_next_level(record.level)
		if record.xp >= needed:
			record.xp -= needed
			record.level += 1
			leveled_up = true
		else:
			break
	if record.level >= CharacterRecord.MAX_PHASE_0_LEVEL:
		record.xp = 0

	return {"xp_gained": xp_amount, "leveled_up": leveled_up}


## Resolves a completed gathering channel: Profession XP, ±5 bracket Character XP, and bag yield.
static func resolve_gather(record: CharacterRecord, node_cfg: GatheringNodeConfig) -> Dictionary:
	if node_cfg == null or node_cfg.yield_item == null:
		return {"ok": false, "reason": "Invalid node"}

	var qty: int = randi_range(maxi(1, node_cfg.yield_min), maxi(1, node_cfg.yield_max))
	var added: int = InventoryService.add_item(record, node_cfg.yield_item.item_id, qty)
	var prof_res: Dictionary = add_profession_xp(record, node_cfg.profession_id, node_cfg.profession_xp_reward)

	var char_xp_gained: int = 0
	var char_leveled_up: bool = false
	if absi(record.level - node_cfg.floor_bracket_level) <= GATHER_LEVEL_WINDOW:
		var cxp_res: Dictionary = award_character_xp(record, node_cfg.character_xp_reward)
		char_xp_gained = int(cxp_res["xp_gained"])
		char_leveled_up = bool(cxp_res["leveled_up"])

	return {
		"ok": true,
		"item_name": node_cfg.yield_item.display_name,
		"added": added,
		"bag_full": added < qty,
		"prof_id": node_cfg.profession_id,
		"prof_xp": node_cfg.profession_xp_reward,
		"prof_level": int(prof_res["level"]),
		"prof_leveled_up": bool(prof_res["leveled_up"]),
		"char_xp": char_xp_gained,
		"char_leveled_up": char_leveled_up,
	}


## Resolves crafting a recipe: always grants Profession XP, grants First-Craft Character XP strictly once.
static func craft_recipe(
	record: CharacterRecord,
	recipe_id: String,
	in_combat: bool,
	at_station: bool
) -> Dictionary:
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot craft while a Ghost."}
	if in_combat:
		return {"ok": false, "reason": "Cannot craft while in combat."}

	var recipe: RecipeConfig = RecipeRegistry.get_recipe(recipe_id)
	if recipe == null or recipe.output_item == null:
		return {"ok": false, "reason": "Unknown recipe."}

	if recipe.requires_station and not at_station:
		return {"ok": false, "reason": "Requires a Sanctuary Workbench."}

	var prof_entry: Dictionary = record.ensure_profession(recipe.profession_id)
	if int(prof_entry["level"]) < recipe.required_prof_level:
		return {"ok": false, "reason": "Requires %s Lv %d." % [recipe.profession_id.capitalize(), recipe.required_prof_level]}

	if not recipe.ingredient_1_item_id.is_empty() and recipe.ingredient_1_qty > 0:
		if InventoryService.count_item_in_bag(record, recipe.ingredient_1_item_id) < recipe.ingredient_1_qty:
			return {"ok": false, "reason": "Missing ingredients."}
	if not recipe.ingredient_2_item_id.is_empty() and recipe.ingredient_2_qty > 0:
		if InventoryService.count_item_in_bag(record, recipe.ingredient_2_item_id) < recipe.ingredient_2_qty:
			return {"ok": false, "reason": "Missing ingredients."}

	# Check bag capacity before consuming ingredients (allow if stackable already has room or free slot).
	var out_cfg: ItemConfig = recipe.output_item
	var can_stack: bool = false
	if out_cfg.max_stack > 1:
		for inst: ItemInstance in record.bag:
			if inst.item_id == out_cfg.item_id and inst.quantity + recipe.output_qty <= out_cfg.max_stack:
				can_stack = true
				break
	if not can_stack and record.bag.size() >= record.bag_capacity:
		return {"ok": false, "reason": "Bag is full."}

	if not recipe.ingredient_1_item_id.is_empty() and recipe.ingredient_1_qty > 0:
		InventoryService.remove_item_from_bag(record, recipe.ingredient_1_item_id, recipe.ingredient_1_qty)
	if not recipe.ingredient_2_item_id.is_empty() and recipe.ingredient_2_qty > 0:
		InventoryService.remove_item_from_bag(record, recipe.ingredient_2_item_id, recipe.ingredient_2_qty)

	InventoryService.add_item(record, out_cfg.item_id, recipe.output_qty)
	var prof_res: Dictionary = add_profession_xp(record, recipe.profession_id, recipe.profession_xp_reward)

	var first_craft: bool = not record.discovered_recipes.has(recipe.recipe_id)
	var char_xp_gained: int = 0
	var char_leveled_up: bool = false
	if first_craft:
		record.discovered_recipes.append(recipe.recipe_id)
		var cxp_res: Dictionary = award_character_xp(record, recipe.first_craft_char_xp)
		char_xp_gained = int(cxp_res["xp_gained"])
		char_leveled_up = bool(cxp_res["leveled_up"])

	return {
		"ok": true,
		"output_name": out_cfg.display_name,
		"output_qty": recipe.output_qty,
		"prof_id": recipe.profession_id,
		"prof_xp": recipe.profession_xp_reward,
		"prof_level": int(prof_res["level"]),
		"prof_leveled_up": bool(prof_res["leveled_up"]),
		"first_craft": first_craft,
		"char_xp": char_xp_gained,
		"char_leveled_up": char_leveled_up,
	}


static func learn_talent(record: CharacterRecord, talent_id: String) -> Dictionary:
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot learn talents while a Ghost."}

	var talent: TalentConfig = TalentRegistry.get_talent(talent_id)
	if talent == null:
		return {"ok": false, "reason": "Unknown talent."}
	if talent.class_id != record.class_id:
		return {"ok": false, "reason": "Talent belongs to another class."}
	if record.get_available_talent_points() <= 0:
		return {"ok": false, "reason": "No unspent Talent Points (1 earned at Lv 3, 6, 9)."}

	var current_rank: int = int(record.talent_ranks.get(talent_id, 0))
	if current_rank >= talent.max_rank:
		return {"ok": false, "reason": "%s is already at max rank." % talent.display_name}

	record.talent_ranks[talent_id] = current_rank + 1
	return {"ok": true, "talent_name": talent.display_name, "new_rank": current_rank + 1}


static func reset_talents(record: CharacterRecord, in_hub: bool) -> Dictionary:
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot reset talents while a Ghost."}
	if not in_hub:
		return {"ok": false, "reason": "Talents can only be reset inside a Safe Zone Hub."}
	if record.get_spent_talent_points() <= 0:
		return {"ok": false, "reason": "No talent points to reset."}
	if record.gold < CharacterRecord.TALENT_RESET_GOLD_COST:
		return {"ok": false, "reason": "Not enough Gold (need %dg)." % CharacterRecord.TALENT_RESET_GOLD_COST}

	record.gold -= CharacterRecord.TALENT_RESET_GOLD_COST
	record.talent_ranks.clear()
	return {"ok": true, "cost": CharacterRecord.TALENT_RESET_GOLD_COST}
