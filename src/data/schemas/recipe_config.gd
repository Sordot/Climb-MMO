class_name RecipeConfig
extends Resource
## Data-driven crafting recipe definition (Phase 0 / Slice 0.4b).
## Includes requires_station hook for future Sanctuary workbench recipes.

@export var recipe_id: String = ""
@export var display_name: String = ""
@export var profession_id: String = "alchemy"
@export var required_prof_level: int = 1
@export var requires_station: bool = false
@export var required_station_id: String = ""
@export var requires_unlock: bool = false

@export var ingredient_1_item_id: String = ""
@export var ingredient_1_qty: int = 1
@export var ingredient_2_item_id: String = ""
@export var ingredient_2_qty: int = 0

@export var output_item: ItemConfig
@export var output_qty: int = 1
@export var profession_xp_reward: int = 30
@export var first_craft_char_xp: int = 50
## Optional explicit cast duration override in seconds (<= 0.0 uses deterministic level/rarity/category curve).
@export var craft_time_override_sec: float = -1.0

const CRAFT_DURATION_MIN_SEC: float = 1.5
const CRAFT_DURATION_MAX_SEC: float = 10.0


## Single-source-of-truth scaled crafting duration formula (Lv 1-99, bounded 1.5s -> 10.0s).
## Safe for headless boot (pure math, zero registry preloads).
static func compute_craft_duration_sec(prof_level: int, category: String, rarity_int: int) -> float:
	var base: float = 1.50
	if category == "tool":
		base = 2.40
	elif category == "gear":
		base = 2.50

	var rarity_add: float = 0.0
	match rarity_int:
		1:
			rarity_add = 0.40
		2:
			rarity_add = 1.25
		3:
			rarity_add = 2.90
		_:
			if rarity_int >= 4:
				rarity_add = 3.40

	var lv_delta: float = float(clampi(prof_level, 1, 99) - 1)
	var level_add: float = 4.50 * lv_delta / (lv_delta + 10.0)
	var raw: float = clampf(base + rarity_add + level_add, CRAFT_DURATION_MIN_SEC, CRAFT_DURATION_MAX_SEC)
	return roundf(raw * 10.0) / 10.0


func get_craft_duration_sec() -> float:
	if craft_time_override_sec > 0.0:
		return roundf(clampf(craft_time_override_sec, CRAFT_DURATION_MIN_SEC, CRAFT_DURATION_MAX_SEC) * 10.0) / 10.0
	var category: String = "cons"
	var rar_int: int = 0
	if output_item != null:
		rar_int = int(output_item.rarity)
		if output_item.is_gathering_tool():
			category = "tool"
		elif output_item.is_equippable() or output_item.is_bag_pack():
			category = "gear"
		else:
			category = "cons"
	return compute_craft_duration_sec(required_prof_level, category, rar_int)


## Maps crafting profession/station cleanly to PlayerCombatState.ActivityKind integer values:
## 7 = CRAFT_SMITH, 8 = CRAFT_COOK, 9 = CRAFT_ALCHEMY, 10 = CRAFT_GENERAL.
func get_craft_activity_kind() -> int:
	if profession_id == "smithing" or required_station_id == "anvil":
		return 7
	if profession_id == "cooking" or required_station_id == "hearth":
		return 8
	if profession_id == "alchemy" or required_station_id == "alchemy_table":
		return 9
	return 10
