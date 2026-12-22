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
	# Slice 0.21 Logging & Skinning Materials
	"res://data/items/salvaged_timber.tres",
	"res://data/items/petrified_wood.tres",
	"res://data/items/fungal_heartwood.tres",
	"res://data/items/spider_silk_thread.tres",
	"res://data/items/rough_boarhide.tres",
	"res://data/items/leathery_bat_pelt.tres",
	"res://data/items/shale_chitin_plate.tres",
	"res://data/items/obsidian_viper_scale.tres",
	"res://data/items/luminescent_carapace.tres",
	"res://data/items/matriarch_dorsal_scale.tres",
	# Slice 0.21 Crafted Gear (Smithing, Carpentry, Leathercraft, Tailoring)
	"res://data/items/forged_iron_shortsword.tres",
	"res://data/items/riveted_iron_buckler.tres",
	"res://data/items/tempered_shale_greaves.tres",
	"res://data/items/cobalt_battleaxe.tres",
	"res://data/items/matriarch_plated_cuirass.tres",
	"res://data/items/reinforced_timber_buckler.tres",
	"res://data/items/hardwood_nunchucks.tres",
	"res://data/items/carved_ashwood_wand.tres",
	"res://data/items/petrified_recurve_bow.tres",
	"res://data/items/heartwood_conduit_staff.tres",
	"res://data/items/stitched_boarhide_boots.tres",
	"res://data/items/batpelt_stalker_hood.tres",
	"res://data/items/carapace_studded_leggings.tres",
	"res://data/items/cavesilk_acolyte_cowl.tres",
	"res://data/items/spore_woven_trousers.tres",
	"res://data/items/luminescent_silk_vestments.tres",
	# Slice 0.21 Expandable Bags & Maintenance Kits
	"res://data/items/linen_expedition_pouch.tres",
	"res://data/items/reinforced_boarhide_pack.tres",
	"res://data/items/kit_iron_whetstone.tres",
	"res://data/items/kit_treated_bowstring_oil.tres",
	"res://data/items/kit_boarhide_armor_patch.tres",
	"res://data/items/kit_cavesilk_spellthread.tres",
	# Slice 0.22 Subterranean Fish & Cooked Well-Fed Meals
	"res://data/items/cave_minnow.tres",
	"res://data/items/stone_loach.tres",
	"res://data/items/eyeless_trout.tres",
	"res://data/items/shale_crab.tres",
	"res://data/items/prism_carp.tres",
	"res://data/items/crystal_eel.tres",
	"res://data/items/glowfin_perch.tres",
	"res://data/items/spore_eel.tres",
	"res://data/items/pan_seared_minnow.tres",
	"res://data/items/spiced_loach_skewers.tres",
	"res://data/items/roasted_eyeless_trout.tres",
	"res://data/items/prism_carp_fillet.tres",
	"res://data/items/viper_spiced_eel.tres",
	"res://data/items/spore_glazed_eel.tres",
	"res://data/items/glowfin_chowder.tres",
	# Slice 0.23 Tinkering Gadgets
	"res://data/items/gadget_shale_blast_bomb.tres",
	"res://data/items/gadget_prism_signal_flare.tres",
	"res://data/items/gadget_field_repair_kit.tres",
	"res://data/items/gadget_clockwork_decoy.tres",
	# Slice 0.24 Vendor Baseline Gathering Tools (Tier 0 across all 5 gathering professions)
	"res://data/items/tool_worn_pickaxe.tres",
	"res://data/items/tool_worn_hatchet.tres",
	"res://data/items/tool_worn_sickle.tres",
	"res://data/items/tool_worn_skinning_knife.tres",
	"res://data/items/tool_simple_fishing_rod.tres",
	# Slice 0.23 Passive Gathering Tools (Tier 1 & Tier 2 across all 5 gathering professions)
	"res://data/items/tool_iron_pickaxe.tres",
	"res://data/items/tool_cobalt_pickaxe.tres",
	"res://data/items/tool_iron_hatchet.tres",
	"res://data/items/tool_cobalt_hatchet.tres",
	"res://data/items/tool_iron_sickle.tres",
	"res://data/items/tool_cobalt_pruning_shears.tres",
	"res://data/items/tool_iron_skinning_knife.tres",
	"res://data/items/tool_obsidian_skinning_knife.tres",
	"res://data/items/tool_ashwood_fishing_rod.tres",
	"res://data/items/tool_heartwood_fishing_rod.tres",
	# Slice 0.23 Specialist Crafted Outputs
	"res://data/items/viper_scale_satchel.tres",
	"res://data/items/matriarch_plated_bulwark.tres",
	"res://data/items/heartstone_elixir.tres",
	"res://data/items/matriarch_spice_bisque.tres",
	# Slice 0.23 Recipe Discovery Scrolls (3 Vendor + 3 Chase Drops)
	"res://data/items/scroll_cobalt_pickaxe.tres",
	"res://data/items/scroll_matriarch_spice_bisque.tres",
	"res://data/items/scroll_field_repair_kit.tres",
	"res://data/items/scroll_viper_scale_satchel.tres",
	"res://data/items/scroll_matriarch_plated_bulwark.tres",
	"res://data/items/scroll_heartstone_elixir.tres",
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
