class_name LandmarkRegistry
extends RefCounted
## Central static registry loading all data-driven LoreLandmarkConfig .tres resources (Slice 0.14).

const LANDMARK_PATHS: Array[String] = [
	"res://data/landmarks/f1_sanctuary_waystone.tres",
	"res://data/landmarks/f1_miners_journal.tres",
	"res://data/landmarks/f1_collapsed_shaft_plaque.tres",
	"res://data/landmarks/f1_ascent_monolith.tres",
	"res://data/landmarks/f1_watch_beacon_tablet.tres",
	"res://data/landmarks/f2_surveyor_elevation.tres",
	"res://data/landmarks/f2_guano_overlook.tres",
	"res://data/landmarks/f2_climbers_stretcher.tres",
	"res://data/landmarks/f2_whispering_fissure.tres",
	"res://data/landmarks/f3_resonant_geode.tres",
	"res://data/landmarks/f3_collapsed_pillar.tres",
	"res://data/landmarks/f3_matriarch_scale.tres",
	"res://data/landmarks/f3_threshold_cairn.tres",
	"res://data/landmarks/f4_survey_marker.tres",
	"res://data/landmarks/f4_fungal_monolith.tres",
	"res://data/landmarks/f4_sunlit_root_rift.tres",
	"res://data/landmarks/f4_sealed_floor5_gate.tres",
]

static var _cache: Dictionary = {}
static var _ordered: Array[LoreLandmarkConfig] = []
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_cache.clear()
	_ordered.clear()
	for path: String in LANDMARK_PATHS:
		if not ResourceLoader.exists(path):
			push_warning("LandmarkRegistry: Missing landmark resource %s" % path)
			continue
		var res: Resource = ResourceLoader.load(path)
		if res is LoreLandmarkConfig:
			var cfg: LoreLandmarkConfig = res as LoreLandmarkConfig
			if not cfg.landmark_id.is_empty():
				_cache[cfg.landmark_id] = cfg
				_ordered.append(cfg)


static func get_landmark(landmark_id: String) -> LoreLandmarkConfig:
	_ensure_loaded()
	return _cache.get(landmark_id, null) as LoreLandmarkConfig


static func get_all_landmarks() -> Array[LoreLandmarkConfig]:
	_ensure_loaded()
	return _ordered
