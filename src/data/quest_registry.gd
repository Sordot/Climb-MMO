class_name QuestRegistry
extends RefCounted
## Central static registry loading all data-driven QuestConfig .tres resources (Slice 0.13).

const QUEST_PATHS: Array[String] = [
	"res://data/quests/clearing_the_threshold.tres",
	"res://data/quests/tut_forge_and_timber.tres",
	"res://data/quests/tut_hide_and_thread.tres",
	"res://data/quests/tut_moss_and_mending.tres",
	"res://data/quests/tut_line_and_hearth.tres",
	"res://data/quests/expedition_supplies.tres",
	"res://data/quests/tusk_and_hide.tres",
	"res://data/quests/lair_of_the_matriarch.tres",
	"res://data/quests/gallery_reconnaissance.tres",
	"res://data/quests/deep_shaft_salvage.tres",
	"res://data/quests/relics_of_the_lower_gallery.tres",
	"res://data/quests/crispy_cavern_delicacy.tres",
	"res://data/quests/field_antivenom.tres",
	"res://data/quests/clearing_the_roost.tres",
	"res://data/quests/venom_in_the_vein.tres",
	"res://data/quests/culling_the_threshold.tres",
	"res://data/quests/deep_vein_assay.tres",
	"res://data/quests/canopy_spores.tres",
	"res://data/quests/roots_of_the_hollow.tres",
	"res://data/quests/clear_the_causeway.tres",
]

static var _cache: Dictionary = {}
static var _ordered: Array[QuestConfig] = []
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_cache.clear()
	_ordered.clear()
	for path: String in QUEST_PATHS:
		if not ResourceLoader.exists(path):
			push_warning("QuestRegistry: Missing quest resource %s" % path)
			continue
		var res: Resource = ResourceLoader.load(path)
		if res is QuestConfig:
			var cfg: QuestConfig = res as QuestConfig
			if not cfg.quest_id.is_empty():
				_cache[cfg.quest_id] = cfg
				_ordered.append(cfg)


static func get_quest(quest_id: String) -> QuestConfig:
	_ensure_loaded()
	return _cache.get(quest_id, null) as QuestConfig


static func get_all_quests() -> Array[QuestConfig]:
	_ensure_loaded()
	return _ordered


static func get_quests_for_npc(npc_id: String) -> Array[QuestConfig]:
	_ensure_loaded()
	var result: Array[QuestConfig] = []
	for cfg: QuestConfig in _ordered:
		if cfg.giver_npc_id == npc_id or cfg.turn_in_npc_id == npc_id:
			result.append(cfg)
	return result


## Test hook: registers a temporary QuestConfig in memory (used by headless verification tests).
static func register_test_quest(cfg: QuestConfig) -> void:
	_ensure_loaded()
	if cfg == null or cfg.quest_id.is_empty():
		return
	if not _cache.has(cfg.quest_id):
		_ordered.append(cfg)
	_cache[cfg.quest_id] = cfg


static func unregister_test_quest(quest_id: String) -> void:
	if not _cache.has(quest_id):
		return
	var cfg: QuestConfig = _cache[quest_id] as QuestConfig
	_cache.erase(quest_id)
	_ordered.erase(cfg)
