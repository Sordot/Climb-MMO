class_name LootDropEntry
extends Resource
## Single drop-table roll entry attached to MobConfig.

@export var item: ItemConfig
@export_range(0.0, 1.0) var drop_chance: float = 0.5
@export var min_quantity: int = 1
@export var max_quantity: int = 1
