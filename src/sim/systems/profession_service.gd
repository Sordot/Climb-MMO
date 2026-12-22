class_name ProfessionService
extends RefCounted
## Server-authoritative service for 1-99 Professions, Gathering yields,
## Crafting + one-time First-Craft Discovery Character XP, and Talent learning/resets.

const GATHER_LEVEL_WINDOW: int = 5

const STATION_DISPLAY_NAMES: Dictionary = {
	"anvil": "Forge & Anvil",
	"workbench": "Carpentry Workbench",
	"tanning_rack": "Tanning Rack",
	"loom": "Tailor's Loom",
	"alchemy_table": "Alchemy Table",
	"hearth": "Hearth Fire",
	"tinker_bench": "Tinker's Bench",
}

const PROFESSION_DISPLAY_NAMES: Dictionary = {
	"mining": "Mining",
	"logging": "Logging",
	"botany": "Botany",
	"skinning": "Skinning",
	"fishing": "Fishing",
	"smithing": "Smithing",
	"leathercraft": "Leathercraft",
	"tailoring": "Tailoring",
	"carpentry": "Carpentry",
	"tinkering": "Tinkering",
	"cooking": "Cooking",
	"alchemy": "Alchemy",
	"first_aid": "First Aid",
}


static func get_station_display_name(station_id: String) -> String:
	if station_id.is_empty():
		return "Anywhere"
	return str(STATION_DISPLAY_NAMES.get(station_id, station_id.capitalize()))


static func get_profession_display_name(prof_id: String) -> String:
	return str(PROFESSION_DISPLAY_NAMES.get(prof_id, prof_id.capitalize()))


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


static func get_tool_channel_multiplier(tool_tier: int) -> float:
	if tool_tier >= 2:
		return 0.72
	if tool_tier == 1:
		return 0.85
	return 1.0


static func get_fishing_bite_bonus_sec(tool_tier: int) -> float:
	if tool_tier >= 2:
		return 0.45
	if tool_tier == 1:
		return 0.25
	return 0.0


static func get_tool_bonus_yield_chance(tool_tier: int) -> float:
	if tool_tier >= 2:
		return 0.20
	if tool_tier == 1:
		return 0.10
	return 0.0


## Canonical required tool display name for server refusal notices & tooltips (Tier 0/1/2).
static func get_required_tool_label(prof_id: String, required_tier: int) -> String:
	var tier: int = maxi(0, required_tier)
	match prof_id:
		"mining":
			if tier <= 0:
				return "Worn Pickaxe (Tier 0)"
			if tier == 1:
				return "Iron Pickaxe (Tier 1)"
			return "Cobalt Pickaxe (Tier 2)"
		"logging":
			if tier <= 0:
				return "Worn Hatchet (Tier 0)"
			if tier == 1:
				return "Iron Hatchet (Tier 1)"
			return "Cobalt Hatchet (Tier 2)"
		"botany":
			if tier <= 0:
				return "Worn Sickle (Tier 0)"
			if tier == 1:
				return "Iron Sickle (Tier 1)"
			return "Cobalt Pruning Shears (Tier 2)"
		"skinning":
			if tier <= 0:
				return "Worn Skinning Knife (Tier 0)"
			if tier == 1:
				return "Iron Skinning Knife (Tier 1)"
			return "Obsidian Skinning Knife (Tier 2)"
		"fishing":
			if tier <= 0:
				return "Simple Fishing Rod (Tier 0)"
			if tier == 1:
				return "Ashwood Fishing Rod (Tier 1)"
			return "Heartwood Fishing Rod (Tier 2)"
		_:
			return "Tier %d %s Tool" % [tier, get_profession_display_name(prof_id)]


## Compact world-nameplate hint shown in muted coral when the local player lacks the required tool tier.
static func get_compact_tool_hint(prof_id: String, required_tier: int) -> String:
	var tier: int = maxi(0, required_tier)
	match prof_id:
		"mining":
			return "[T%d Pick]" % tier
		"logging":
			return "[T%d Hatchet]" % tier
		"botany":
			return "[T%d Sickle]" % tier if tier <= 1 else "[T%d Shears]" % tier
		"skinning":
			return "[T%d Knife]" % tier
		"fishing":
			return "[T%d Rod]" % tier
		_:
			return "[T%d Tool]" % tier


## Single-source-of-truth mandatory tool gate check for gathering, skinning, and fishing.
static func check_tool_requirement(
	owned_tier: int,
	prof_id: String,
	required_tier: int,
	action_verb: String,
	target_name: String
) -> Dictionary:
	var req: int = maxi(0, required_tier)
	if owned_tier >= req:
		return {"ok": true}
	var tool_lbl: String = get_required_tool_label(prof_id, req)
	var buy_hint: String = " (buy at Quartermaster)" if req == 0 else ""
	return {
		"ok": false,
		"reason": "Requires %s or better in bag to %s %s%s." % [tool_lbl, action_verb, target_name, buy_hint],
	}


## Resolves a completed gathering channel: Profession XP, ±5 bracket Character XP, passive tool bonus yield, and bag yield.
static func resolve_gather(record: CharacterRecord, node_cfg: GatheringNodeConfig, tool_tier: int = -1) -> Dictionary:
	if node_cfg == null or node_cfg.yield_item == null:
		return {"ok": false, "reason": "Invalid node"}

	var eff_tier: int = tool_tier if tool_tier >= 0 else InventoryService.get_best_gathering_tool_tier(record, node_cfg.profession_id)
	var qty: int = randi_range(maxi(1, node_cfg.yield_min), maxi(1, node_cfg.yield_max))
	var bonus_yield: bool = false
	var bchance: float = get_tool_bonus_yield_chance(eff_tier)
	if bchance > 0.0 and randf() < bchance:
		qty += 1
		bonus_yield = true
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
		"bonus_yield": bonus_yield,
		"tool_tier": eff_tier,
		"bag_full": added < qty,
		"prof_id": node_cfg.profession_id,
		"prof_xp": node_cfg.profession_xp_reward,
		"prof_level": int(prof_res["level"]),
		"prof_leveled_up": bool(prof_res["leveled_up"]),
		"char_xp": char_xp_gained,
		"char_leveled_up": char_leveled_up,
	}


## Resolves a completed personal corpse skinning channel: Skinning XP, ±5 bracket Character XP, passive tool bonus yield, and hide/scale yield.
static func resolve_skin(record: CharacterRecord, mob_cfg: MobConfig, tool_tier: int = -1) -> Dictionary:
	if record == null or mob_cfg == null or not mob_cfg.is_skinnable or mob_cfg.skin_yield_item_id.is_empty():
		return {"ok": false, "reason": "Corpse cannot be skinned."}

	var skin_entry: Dictionary = record.ensure_profession("skinning")
	var skin_lv: int = int(skin_entry["level"])
	if skin_lv < mob_cfg.skin_req_level:
		return {"ok": false, "reason": "Requires Skinning Lv %d." % mob_cfg.skin_req_level}

	var yield_cfg: ItemConfig = ItemRegistry.get_item(mob_cfg.skin_yield_item_id)
	if yield_cfg == null:
		return {"ok": false, "reason": "Unknown skinning yield."}

	var eff_tier: int = tool_tier if tool_tier >= 0 else InventoryService.get_best_gathering_tool_tier(record, "skinning")
	var qty: int = randi_range(1, 2)
	var bonus_yield: bool = false
	var bchance: float = get_tool_bonus_yield_chance(eff_tier)
	if bchance > 0.0 and randf() < bchance:
		qty += 1
		bonus_yield = true
	var added: int = InventoryService.add_item(record, yield_cfg.item_id, qty)
	var prof_res: Dictionary = add_profession_xp(record, "skinning", mob_cfg.skin_prof_xp)

	var char_xp_gained: int = 0
	var char_leveled_up: bool = false
	if absi(record.level - mob_cfg.level) <= GATHER_LEVEL_WINDOW:
		var cxp_res: Dictionary = award_character_xp(record, mob_cfg.skin_char_xp)
		char_xp_gained = int(cxp_res["xp_gained"])
		char_leveled_up = bool(cxp_res["leveled_up"])

	return {
		"ok": true,
		"item_id": yield_cfg.item_id,
		"item_name": yield_cfg.display_name,
		"added": added,
		"bonus_yield": bonus_yield,
		"tool_tier": eff_tier,
		"bag_full": added < qty,
		"prof_id": "skinning",
		"prof_xp": mob_cfg.skin_prof_xp,
		"prof_level": int(prof_res["level"]),
		"prof_leveled_up": bool(prof_res["leveled_up"]),
		"char_xp": char_xp_gained,
		"char_leveled_up": char_leveled_up,
	}


## Resolves a completed subterranean Fishing reel catch (Slice 0.22):
## rolls pool fish table + Fishing XP + ±5 bracket Character XP + 5% Sunken Treasure bonus + Slice 0.23 tool yield bonus.
static func resolve_fishing_catch(
	record: CharacterRecord,
	pool_cfg: FishingPoolConfig,
	tool_tier: int = -1,
	force_treasure: bool = false
) -> Dictionary:
	if record == null or pool_cfg == null:
		return {"ok": false, "reason": "Invalid fishing pool."}

	var eff_tier: int = tool_tier if tool_tier >= 0 else InventoryService.get_best_gathering_tool_tier(record, "fishing")
	var w1: float = maxf(0.01, pool_cfg.fish_1_weight)
	var w2: float = maxf(0.0, pool_cfg.fish_2_weight) if not pool_cfg.fish_2_item_id.is_empty() else 0.0
	var chosen_id: String = pool_cfg.fish_1_item_id
	if w2 > 0.0 and randf() * (w1 + w2) >= w1:
		chosen_id = pool_cfg.fish_2_item_id

	var fish_cfg: ItemConfig = ItemRegistry.get_item(chosen_id)
	if fish_cfg == null:
		return {"ok": false, "reason": "Unknown fish catch."}

	var qty: int = 1
	var bonus_yield: bool = false
	var bonus_chance: float = get_tool_bonus_yield_chance(eff_tier)
	if bonus_chance > 0.0 and randf() < bonus_chance:
		qty += 1
		bonus_yield = true

	var added: int = InventoryService.add_item(record, fish_cfg.item_id, qty)
	var prof_res: Dictionary = add_profession_xp(record, "fishing", pool_cfg.profession_xp_reward)

	var char_xp_gained: int = 0
	var char_leveled_up: bool = false
	if absi(record.level - pool_cfg.floor_bracket_level) <= GATHER_LEVEL_WINDOW:
		var cxp_res: Dictionary = award_character_xp(record, pool_cfg.character_xp_reward)
		char_xp_gained = int(cxp_res["xp_gained"])
		char_leveled_up = bool(cxp_res["leveled_up"])

	# Personal 5% Sunken Treasure roll (1-3g or stray cavern potion/material)
	var treasure_label: String = ""
	var treasure_gold: int = 0
	var treasure_item_id: String = ""
	if force_treasure or (pool_cfg.sunken_treasure_chance > 0.0 and randf() < pool_cfg.sunken_treasure_chance):
		if randf() < 0.60:
			treasure_gold = randi_range(1, 3)
			record.gold += treasure_gold
			treasure_label = "+%dg Sunken Coin" % treasure_gold
		else:
			var bonus_pool: Array[String] = ["health_potion", "cave_moss", "iron_ore", "salvaged_timber"]
			if pool_cfg.floor_bracket_level >= 5:
				bonus_pool = ["health_potion", "luminous_sporecap", "cobalt_ore", "petrified_wood"]
			treasure_item_id = bonus_pool[randi() % bonus_pool.size()]
			var t_cfg: ItemConfig = ItemRegistry.get_item(treasure_item_id)
			if t_cfg != null and InventoryService.add_item(record, treasure_item_id, 1) > 0:
				treasure_label = "Sunken Treasure: %s" % t_cfg.display_name
			else:
				treasure_gold = 2
				record.gold += treasure_gold
				treasure_label = "+%dg Sunken Coin" % treasure_gold

	return {
		"ok": true,
		"item_id": fish_cfg.item_id,
		"item_name": fish_cfg.display_name,
		"added": added,
		"qty": qty,
		"bonus_yield": bonus_yield,
		"bag_full": added < qty,
		"prof_id": "fishing",
		"prof_xp": pool_cfg.profession_xp_reward,
		"prof_level": int(prof_res["level"]),
		"prof_leveled_up": bool(prof_res["leveled_up"]),
		"char_xp": char_xp_gained,
		"char_leveled_up": char_leveled_up,
		"treasure_label": treasure_label,
		"treasure_gold": treasure_gold,
		"treasure_item_id": treasure_item_id,
	}


static func _has_required_station(required_station_id: String, nearby_stations: Variant) -> bool:
	if required_station_id.is_empty():
		return true
	if nearby_stations is PackedStringArray:
		return (nearby_stations as PackedStringArray).has(required_station_id)
	if nearby_stations is Array:
		return (nearby_stations as Array).has(required_station_id)
	if nearby_stations is String:
		return str(nearby_stations) == required_station_id
	return false


## Pure pre-validation check for starting or completing a craft (consumes ZERO items).
static func can_craft_recipe(
	record: CharacterRecord,
	recipe_id: String,
	in_combat: bool,
	nearby_stations: Variant = []
) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "No character record."}
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot craft while a Ghost."}
	if in_combat:
		return {"ok": false, "reason": "Cannot craft while in combat."}

	var recipe: RecipeConfig = RecipeRegistry.get_recipe(recipe_id)
	if recipe == null or recipe.output_item == null:
		return {"ok": false, "reason": "Unknown recipe."}
	if recipe.requires_unlock and not record.learned_recipes.has(recipe.recipe_id):
		return {"ok": false, "reason": "Recipe locked — learn its scroll or schematic first."}

	var req_station: String = recipe.required_station_id
	if not req_station.is_empty():
		if not _has_required_station(req_station, nearby_stations):
			var st_name: String = get_station_display_name(req_station)
			var loc_hint: String = "nearby" if req_station == "hearth" else "in Sanctuary Workshop"
			return {"ok": false, "reason": "Requires %s (%s)." % [st_name, loc_hint]}
	elif recipe.requires_station:
		var any_station: bool = false
		if nearby_stations is bool:
			any_station = bool(nearby_stations)
		elif nearby_stations is PackedStringArray:
			any_station = not (nearby_stations as PackedStringArray).is_empty()
		elif nearby_stations is Array:
			any_station = not (nearby_stations as Array).is_empty()
		if not any_station:
			return {"ok": false, "reason": "Requires a Sanctuary Workshop station."}

	var prof_entry: Dictionary = record.ensure_profession(recipe.profession_id)
	if int(prof_entry["level"]) < recipe.required_prof_level:
		return {"ok": false, "reason": "Requires %s Lv %d." % [get_profession_display_name(recipe.profession_id), recipe.required_prof_level]}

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

	return {
		"ok": true,
		"recipe": recipe,
		"duration": recipe.get_craft_duration_sec(),
	}


## Resolves crafting a recipe atomically: re-validates via can_craft_recipe(), deducts ingredients,
## grants output + Profession XP + one-time First-Craft Character XP.
static func craft_recipe(
	record: CharacterRecord,
	recipe_id: String,
	in_combat: bool,
	nearby_stations: Variant = []
) -> Dictionary:
	var check: Dictionary = can_craft_recipe(record, recipe_id, in_combat, nearby_stations)
	if not bool(check.get("ok", false)):
		return check

	var recipe: RecipeConfig = check["recipe"] as RecipeConfig
	var out_cfg: ItemConfig = recipe.output_item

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
