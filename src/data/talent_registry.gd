class_name TalentRegistry
extends RefCounted
## Shared registry of Phase 0 starter talents across Knight, Wizard, and Monk (3 trees each).

const TALENT_PATHS: Array[String] = [
	"res://data/talents/knight_keen_blade.tres",
	"res://data/talents/knight_bulwark_reflex.tres",
	"res://data/talents/knight_relentless_vanguard.tres",
	"res://data/talents/wizard_arcane_precision.tres",
	"res://data/talents/wizard_quickstep_blink.tres",
	"res://data/talents/wizard_pyro_focus.tres",
	"res://data/talents/monk_disciplined_strikes.tres",
	"res://data/talents/monk_aegis_mastery.tres",
	"res://data/talents/monk_soothing_flow.tres",
	"res://data/talents/bandit_backstab_edge.tres",
	"res://data/talents/bandit_deep_wounds.tres",
	"res://data/talents/bandit_shadow_tempo.tres",
	"res://data/talents/trapper_steady_aim.tres",
	"res://data/talents/trapper_steel_jaws.tres",
	"res://data/talents/trapper_quick_vault.tres",
	"res://data/talents/mystic_spirit_flow.tres",
	"res://data/talents/mystic_lingering_rejuv.tres",
	"res://data/talents/mystic_dark_frailty.tres",
]

static var _cache: Dictionary = {}
static var _ordered: Array[TalentConfig] = []
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path: String in TALENT_PATHS:
		var res: Resource = load(path)
		if res is TalentConfig:
			var cfg: TalentConfig = res as TalentConfig
			if not cfg.talent_id.is_empty():
				_cache[cfg.talent_id] = cfg
				_ordered.append(cfg)


static func get_talent(talent_id: String) -> TalentConfig:
	_ensure_loaded()
	if _cache.has(talent_id):
		return _cache[talent_id] as TalentConfig
	return null


static func get_talents_for_class(class_id: String) -> Array[TalentConfig]:
	_ensure_loaded()
	var result: Array[TalentConfig] = []
	for t: TalentConfig in _ordered:
		if t.class_id == class_id:
			result.append(t)
	return result
