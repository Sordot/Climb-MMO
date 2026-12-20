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
