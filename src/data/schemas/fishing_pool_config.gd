class_name FishingPoolConfig
extends Resource
## Data-driven subterranean fishing pool definition (Slice 0.22).
## Pools never deplete (unlimited casts with personal per-player bite reaction loop).

@export var pool_id: String = ""
@export var display_name: String = "Sanctuary Cistern"
@export var short_label: String = "Fishing Pool"
@export var floor_bracket_level: int = 1
## Minimum passive fishing rod tier required in bag (0 = Simple Rod, 1 = Ashwood Rod, 2 = Heartwood Rod).
@export var required_tool_tier: int = 0

@export_group("Fish Catch Table")
@export var fish_1_item_id: String = "cave_minnow"
@export var fish_1_weight: float = 0.65
@export var fish_2_item_id: String = "stone_loach"
@export var fish_2_weight: float = 0.35

@export_group("Rewards")
@export var profession_xp_reward: int = 24
@export var character_xp_reward: int = 12
## Rare personal Sunken Treasure bonus roll on successful catch (0.05 = 5%).
@export var sunken_treasure_chance: float = 0.05

@export_group("Visuals")
@export var sprite_sheet_path: String = "res://assets/sprites/props/pool_f1.png"
@export var shimmer_sheet_path: String = "res://assets/sprites/props/pool_f1_shimmer.png"
@export var pool_color: Color = Color(0.28, 0.72, 0.88, 1.0)
