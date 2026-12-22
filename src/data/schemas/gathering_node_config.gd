class_name GatheringNodeConfig
extends Resource
## Data-driven gathering node definition (Phase 0 / Slice 0.4b).

@export var node_id: String = "cave_moss_node"
@export var display_name: String = "Glowing Cave Moss"
@export var short_label: String = ""
@export var profession_id: String = "botany"
@export var floor_bracket_level: int = 1
## Minimum passive gathering tool tier required in bag (0 = Vendor Baseline, 1 = Iron, 2 = Cobalt).
@export var required_tool_tier: int = 0
@export var channel_duration: float = 2.0
@export var personal_respawn_sec: float = 20.0
@export var profession_xp_reward: int = 25
@export var character_xp_reward: int = 20
@export var yield_item: ItemConfig
@export var yield_min: int = 1
@export var yield_max: int = 2
@export var node_color: Color = Color(0.32, 0.88, 0.54, 1.0)
@export var sprite_sheet_path: String = ""
