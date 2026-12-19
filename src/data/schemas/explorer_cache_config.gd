class_name ExplorerCacheConfig
extends Resource
## Data-driven Explorer Cache / Expedition Crate loot & cooldown config (Slice 0.14).

@export var cache_id: String = "f1_expedition_cache"
@export var display_name: String = "Expedition Supply Cache"
@export var short_label: String = ""
@export var personal_cooldown_sec: float = 180.0
@export var gold_min: int = 14
@export var gold_max: int = 24
@export var guaranteed_item_ids: PackedStringArray = PackedStringArray(["health_potion"])
@export var guaranteed_item_qtys: PackedInt32Array = PackedInt32Array([1])
@export var bonus_item_ids: PackedStringArray = PackedStringArray(["cave_moss", "iron_ore", "spider_fang"])
@export var bonus_item_qtys: PackedInt32Array = PackedInt32Array([2, 2, 2])
@export var sprite_sheet_path: String = "res://assets/sprites/props/explorer_cache.png"
@export var halo_color: Color = Color(1.0, 0.84, 0.36, 1.0)
