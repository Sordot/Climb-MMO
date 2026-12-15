class_name ItemRegistry
extends RefCounted
## Shared static registry mapping item_id -> ItemConfig across server simulation and client views.

const ITEM_PATHS: Array[String] = [
	"res://data/items/starter_blade.tres",
	"res://data/items/starter_tunic.tres",
	"res://data/items/boar_tusk_cleaver.tres",
	"res://data/items/spider_silk_hood.tres",
	"res://data/items/iron_cuirass.tres",
	"res://data/items/wooden_buckler.tres",
	"res://data/items/health_potion.tres",
	"res://data/items/spider_fang.tres",
	"res://data/items/cave_moss.tres",
	"res://data/items/iron_ore.tres",
	"res://data/items/reinforced_bandage.tres",
	"res://data/items/matriarchs_obsidian_greatsword.tres",
]

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path: String in ITEM_PATHS:
		var res: Resource = load(path)
		if res is ItemConfig:
			var cfg: ItemConfig = res as ItemConfig
			if not cfg.item_id.is_empty():
				_cache[cfg.item_id] = cfg


static func get_item(item_id: String) -> ItemConfig:
	_ensure_loaded()
	if _cache.has(item_id):
		return _cache[item_id] as ItemConfig
	return null


static func get_all_items() -> Array[ItemConfig]:
	_ensure_loaded()
	var result: Array[ItemConfig] = []
	for v: Variant in _cache.values():
		result.append(v as ItemConfig)
	return result
