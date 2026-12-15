class_name RecipeConfig
extends Resource
## Data-driven crafting recipe definition (Phase 0 / Slice 0.4b).
## Includes requires_station hook for future Sanctuary workbench recipes.

@export var recipe_id: String = ""
@export var display_name: String = ""
@export var profession_id: String = "alchemy"
@export var required_prof_level: int = 1
@export var requires_station: bool = false

@export var ingredient_1_item_id: String = ""
@export var ingredient_1_qty: int = 1
@export var ingredient_2_item_id: String = ""
@export var ingredient_2_qty: int = 0

@export var output_item: ItemConfig
@export var output_qty: int = 1
@export var profession_xp_reward: int = 30
@export var first_craft_char_xp: int = 50
