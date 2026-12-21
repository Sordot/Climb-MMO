class_name ItemRegistry
extends RefCounted
## Shared static registry mapping item_id -> ItemConfig across server simulation and client views.

const ITEM_PATHS: Array[String] = [
	# Weapons & Offhands
	"res://data/items/starter_blade.tres",
	"res://data/items/worn_dagger.tres",
	"res://data/items/training_nunchucks.tres",
	"res://data/items/hunting_bow.tres",
	"res://data/items/apprentice_wand.tres",
	"res://data/items/spirit_scepter.tres",
	"res://data/items/novice_quarterstaff.tres",
	"res://data/items/wooden_buckler.tres",
	"res://data/items/apprentice_tome.tres",
	"res://data/items/carved_totem.tres",
	"res://data/items/fang_stiletto.tres",
	"res://data/items/ironbound_nunchucks.tres",
	"res://data/items/boar_tusk_cleaver.tres",
	"res://data/items/chitin_nunchucks.tres",
	"res://data/items/echo_sinew_longbow.tres",
	"res://data/items/batfang_dirk.tres",
	"res://data/items/shale_forged_blade.tres",
	"res://data/items/quartz_tipped_wand.tres",
	"res://data/items/obsidian_chain_nunchucks.tres",
	"res://data/items/obsidian_cleaver_greatsword.tres",
	"res://data/items/sporewood_mace.tres",
	"res://data/items/bioluminescent_grimoire.tres",
	"res://data/items/mycelial_warstaff.tres",
	"res://data/items/rootbound_longbow.tres",
	"res://data/items/matriarchs_obsidian_greatsword.tres",
	"res://data/items/matriarchs_bulwark.tres",
	"res://data/items/obsidian_venom_fang.tres",
	"res://data/items/stoneheart_warbow.tres",
	"res://data/items/abyssal_spire_staff.tres",
	# Armor (Helm, Chest, Legs, Boots across Cloth, Leather, Plate/Mail)
	"res://data/items/starter_tunic.tres",
	"res://data/items/moss_woven_tunic.tres",
	"res://data/items/spider_silk_hood.tres",
	"res://data/items/tusk_trimmed_cap.tres",
	"res://data/items/quarry_iron_coif.tres",
	"res://data/items/shale_woven_cowl.tres",
	"res://data/items/viper_scale_coif.tres",
	"res://data/items/sporelight_circlet.tres",
	"res://data/items/golem_stone_greathelm.tres",
	"res://data/items/boarhide_jerkin.tres",
	"res://data/items/batwing_vest.tres",
	"res://data/items/shale_ringmail_hauberk.tres",
	"res://data/items/iron_cuirass.tres",
	"res://data/items/obsidian_runed_vestments.tres",
	"res://data/items/viper_scale_harness.tres",
	"res://data/items/basalt_forged_cuirass.tres",
	"res://data/items/mycelium_stalker_tunic.tres",
	"res://data/items/heartstone_scalemail.tres",
	"res://data/items/woven_acolyte_trousers.tres",
	"res://data/items/prism_stitched_leggings.tres",
	"res://data/items/scout_leather_leggings.tres",
	"res://data/items/chitin_stalker_leggings.tres",
	"res://data/items/iron_greaves.tres",
	"res://data/items/silk_slippers.tres",
	"res://data/items/echo_threaded_sandals.tres",
	"res://data/items/climbers_boots.tres",
	"res://data/items/viper_hide_treads.tres",
	"res://data/items/stoneplate_sabatons.tres",
	"res://data/items/basalt_scale_boots.tres",
	# Consumables & Materials
	"res://data/items/health_potion.tres",
	"res://data/items/fried_bat_wings.tres",
	"res://data/items/reinforced_bandage.tres",
	"res://data/items/scorpion_antivenom.tres",
	"res://data/items/sporecap_tonic.tres",
	"res://data/items/cobalt_salve.tres",
	"res://data/items/viper_fang_elixir.tres",
	"res://data/items/heartstone_poultice.tres",
	"res://data/items/spider_fang.tres",
	"res://data/items/bat_wing.tres",
	"res://data/items/scorpion_venom_gland.tres",
	"res://data/items/obsidian_viper_fang.tres",
	"res://data/items/concentrated_spore_sac.tres",
	"res://data/items/fungal_heartstone.tres",
	"res://data/items/cave_moss.tres",
	"res://data/items/iron_ore.tres",
	"res://data/items/luminous_sporecap.tres",
	"res://data/items/cobalt_ore.tres",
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
