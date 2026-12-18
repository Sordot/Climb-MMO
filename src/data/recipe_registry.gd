class_name RecipeRegistry
extends RefCounted
## Shared registry of Phase 0 crafting recipes.

const RECIPE_PATHS: Array[String] = [
	"res://data/recipes/brew_health_potion.tres",
	"res://data/recipes/craft_reinforced_bandage.tres",
	"res://data/recipes/brew_sporecap_tonic.tres",
	"res://data/recipes/craft_cobalt_salve.tres",
]

static var _cache: Dictionary = {}
static var _ordered: Array[RecipeConfig] = []
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path: String in RECIPE_PATHS:
		var res: Resource = load(path)
		if res is RecipeConfig:
			var cfg: RecipeConfig = res as RecipeConfig
			if not cfg.recipe_id.is_empty():
				_cache[cfg.recipe_id] = cfg
				_ordered.append(cfg)


static func get_recipe(recipe_id: String) -> RecipeConfig:
	_ensure_loaded()
	if _cache.has(recipe_id):
		return _cache[recipe_id] as RecipeConfig
	return null


static func get_all_recipes() -> Array[RecipeConfig]:
	_ensure_loaded()
	return _ordered
