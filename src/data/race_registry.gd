class_name RaceRegistry
extends RefCounted
## Shared static registry mapping race_id -> RaceConfig across server and client views (Slice 0.12).

const RACE_PATHS: Array[String] = [
	"res://data/races/human.tres",
	"res://data/races/elf.tres",
	"res://data/races/dwarf.tres",
	"res://data/races/goblin.tres",
	"res://data/races/orc.tres",
]

const RACE_ORDER: Array[String] = ["human", "elf", "dwarf", "goblin", "orc"]

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for path: String in RACE_PATHS:
		var res: Resource = load(path)
		if res is RaceConfig:
			var cfg: RaceConfig = res as RaceConfig
			if not cfg.race_id.is_empty():
				_cache[cfg.race_id] = cfg


static func is_valid_race(race_id: String) -> bool:
	_ensure_loaded()
	return _cache.has(race_id.to_lower())


static func get_race(race_id: String) -> RaceConfig:
	_ensure_loaded()
	var key: String = race_id.to_lower()
	if _cache.has(key):
		return _cache[key] as RaceConfig
	if _cache.has("human"):
		return _cache["human"] as RaceConfig
	return null


static func get_display_name(race_id: String) -> String:
	var cfg: RaceConfig = get_race(race_id)
	return cfg.display_name if cfg != null else race_id.capitalize()


static func get_allowed_classes(race_id: String) -> PackedStringArray:
	var cfg: RaceConfig = get_race(race_id)
	if cfg != null and not cfg.allowed_classes.is_empty():
		return cfg.allowed_classes
	return PackedStringArray(["knight", "wizard", "monk", "bandit"])


static func is_class_allowed(race_id: String, class_id: String) -> bool:
	var norm_cls: String = class_id.to_lower()
	if norm_cls.is_empty():
		return false
	var allowed: PackedStringArray = get_allowed_classes(race_id)
	for cid: String in allowed:
		if cid.to_lower() == norm_cls:
			return true
	return false


static func get_default_class(race_id: String) -> String:
	var allowed: PackedStringArray = get_allowed_classes(race_id)
	if not allowed.is_empty():
		return str(allowed[0]).to_lower()
	return "knight"


static func get_next_allowed_class(race_id: String, current_class_id: String) -> String:
	var allowed: PackedStringArray = get_allowed_classes(race_id)
	if allowed.is_empty():
		return "knight"
	var cur: String = current_class_id.to_lower()
	var idx: int = -1
	for i: int in range(allowed.size()):
		if str(allowed[i]).to_lower() == cur:
			idx = i
			break
	if idx < 0:
		return str(allowed[0]).to_lower()
	return str(allowed[(idx + 1) % allowed.size()]).to_lower()


static func get_all_races() -> Array[RaceConfig]:
	_ensure_loaded()
	var out: Array[RaceConfig] = []
	for rid: String in RACE_ORDER:
		if _cache.has(rid):
			out.append(_cache[rid] as RaceConfig)
	return out
