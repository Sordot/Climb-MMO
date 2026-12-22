class_name RecipeRegistry
extends RefCounted
## Shared registry of Phase 0 crafting recipes.

const RECIPE_PATHS: Array[String] = [
	"res://data/recipes/brew_health_potion.tres",
	"res://data/recipes/craft_reinforced_bandage.tres",
	"res://data/recipes/craft_fried_bat_wings.tres",
	"res://data/recipes/brew_scorpion_antivenom.tres",
	"res://data/recipes/brew_sporecap_tonic.tres",
	"res://data/recipes/craft_cobalt_salve.tres",
	"res://data/recipes/brew_viper_fang_elixir.tres",
	"res://data/recipes/craft_heartstone_poultice.tres",
	# Smithing (Anvil)
	"res://data/recipes/smith_forged_iron_shortsword.tres",
	"res://data/recipes/smith_riveted_iron_buckler.tres",
	"res://data/recipes/smith_tempered_shale_greaves.tres",
	"res://data/recipes/smith_cobalt_battleaxe.tres",
	"res://data/recipes/smith_matriarch_plated_cuirass.tres",
	"res://data/recipes/smith_iron_whetstone.tres",
	# Carpentry (Workbench)
	"res://data/recipes/carp_reinforced_timber_buckler.tres",
	"res://data/recipes/carp_hardwood_nunchucks.tres",
	"res://data/recipes/carp_carved_ashwood_wand.tres",
	"res://data/recipes/carp_petrified_recurve_bow.tres",
	"res://data/recipes/carp_heartwood_conduit_staff.tres",
	"res://data/recipes/carp_treated_bowstring_oil.tres",
	# Leathercraft (Tanning Rack)
	"res://data/recipes/leather_stitched_boarhide_boots.tres",
	"res://data/recipes/leather_batpelt_stalker_hood.tres",
	"res://data/recipes/leather_carapace_studded_leggings.tres",
	"res://data/recipes/leather_reinforced_boarhide_pack.tres",
	"res://data/recipes/leather_boarhide_armor_patch.tres",
	# Tailoring (Loom)
	"res://data/recipes/tailor_cavesilk_acolyte_cowl.tres",
	"res://data/recipes/tailor_spore_woven_trousers.tres",
	"res://data/recipes/tailor_luminescent_silk_vestments.tres",
	"res://data/recipes/tailor_linen_expedition_pouch.tres",
	"res://data/recipes/tailor_cavesilk_spellthread.tres",
	# Slice 0.22 Cooking (Hearth Fire / Camp Chef Bramble)
	"res://data/recipes/cook_pan_seared_minnow.tres",
	"res://data/recipes/cook_spiced_loach_skewers.tres",
	"res://data/recipes/cook_roasted_eyeless_trout.tres",
	"res://data/recipes/cook_prism_carp_fillet.tres",
	"res://data/recipes/cook_viper_spiced_eel.tres",
	"res://data/recipes/cook_spore_glazed_eel.tres",
	"res://data/recipes/cook_glowfin_chowder.tres",
	# Slice 0.23 Tinkering Gadgets (Tinker's Bench)
	"res://data/recipes/tinker_shale_blast_bomb.tres",
	"res://data/recipes/tinker_prism_signal_flare.tres",
	"res://data/recipes/tinker_field_repair_kit.tres",
	"res://data/recipes/tinker_clockwork_decoy.tres",
	# Slice 0.23 Upgradeable Gathering Tools
	"res://data/recipes/smith_iron_pickaxe.tres",
	"res://data/recipes/smith_cobalt_pickaxe.tres",
	"res://data/recipes/smith_iron_hatchet.tres",
	"res://data/recipes/smith_cobalt_hatchet.tres",
	"res://data/recipes/smith_iron_sickle.tres",
	"res://data/recipes/smith_cobalt_pruning_shears.tres",
	"res://data/recipes/smith_iron_skinning_knife.tres",
	"res://data/recipes/smith_obsidian_skinning_knife.tres",
	"res://data/recipes/carp_ashwood_fishing_rod.tres",
	"res://data/recipes/carp_heartwood_fishing_rod.tres",
	# Slice 0.23 Unlockable Specialist Recipes
	"res://data/recipes/cook_matriarch_spice_bisque.tres",
	"res://data/recipes/leather_viper_scale_satchel.tres",
	"res://data/recipes/smith_matriarch_plated_bulwark.tres",
	"res://data/recipes/brew_heartstone_elixir.tres",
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
