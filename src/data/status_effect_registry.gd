class_name StatusEffectRegistry
extends RefCounted
## Shared lookup registry for all Phase 0 StatusEffectConfig .tres resources.

const EFFECT_PATHS: Array[String] = [
	"res://data/status_effects/frost_chill.tres",
	"res://data/status_effects/stealth_vanish.tres",
	"res://data/status_effects/bleed_serrated.tres",
	"res://data/status_effects/bleed_bear_trap.tres",
	"res://data/status_effects/root_bear_trap.tres",
	"res://data/status_effects/slow_caltrops.tres",
	"res://data/status_effects/hot_rejuvenation.tres",
	"res://data/status_effects/curse_frailty.tres",
	"res://data/status_effects/venom_shale_sting.tres",
	"res://data/status_effects/spore_cloud_rot.tres",
	# Slice 0.21 Maintenance Kits (20-min buffs)
	"res://data/status_effects/kit_iron_whetstone.tres",
	"res://data/status_effects/kit_treated_bowstring_oil.tres",
	"res://data/status_effects/kit_boarhide_armor_patch.tres",
	"res://data/status_effects/kit_cavesilk_spellthread.tres",
	# Slice 0.22 Well-Fed Cooking Buffs (20-min OOC meals, max 1 active, clears on death)
	"res://data/status_effects/well_fed_pan_seared_minnow.tres",
	"res://data/status_effects/well_fed_spiced_loach_skewers.tres",
	"res://data/status_effects/well_fed_fried_bat_wings.tres",
	"res://data/status_effects/well_fed_roasted_eyeless_trout.tres",
	"res://data/status_effects/well_fed_prism_carp_fillet.tres",
	"res://data/status_effects/well_fed_viper_spiced_eel.tres",
	"res://data/status_effects/well_fed_spore_glazed_eel.tres",
	"res://data/status_effects/well_fed_glowfin_chowder.tres",
	"res://data/status_effects/well_fed_matriarch_spice_bisque.tres",
	# Slice 0.22 First Aid 3-second Triage HoTs
	"res://data/status_effects/triage_reinforced_bandage.tres",
	"res://data/status_effects/triage_cobalt_salve.tres",
	"res://data/status_effects/triage_heartstone_poultice.tres",
]

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path: String in EFFECT_PATHS:
		var res: Resource = load(path)
		if res is StatusEffectConfig:
			var cfg: StatusEffectConfig = res as StatusEffectConfig
			if not cfg.effect_id.is_empty():
				_cache[cfg.effect_id] = cfg


static func get_effect(effect_id: String) -> StatusEffectConfig:
	_ensure_loaded()
	if _cache.has(effect_id):
		return _cache[effect_id] as StatusEffectConfig
	return null
