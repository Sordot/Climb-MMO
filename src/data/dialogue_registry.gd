class_name DialogueRegistry
extends RefCounted
## Central static registry loading all data-driven NpcDialogueConfig .tres resources (Slice 0.13).

const DIALOGUE_PATHS: Array[String] = [
	"res://data/dialogue/expedition_commander.tres",
	"res://data/dialogue/sanctuary_quartermaster.tres",
	"res://data/dialogue/sanctuary_vault.tres",
]

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_cache.clear()
	for path: String in DIALOGUE_PATHS:
		if not ResourceLoader.exists(path):
			push_warning("DialogueRegistry: Missing dialogue resource %s" % path)
			continue
		var res: Resource = ResourceLoader.load(path)
		if res is NpcDialogueConfig:
			var cfg: NpcDialogueConfig = res as NpcDialogueConfig
			if not cfg.npc_id.is_empty():
				_cache[cfg.npc_id] = cfg


static func get_dialogue(npc_id: String) -> NpcDialogueConfig:
	_ensure_loaded()
	return _cache.get(npc_id, null) as NpcDialogueConfig


static func get_npc_display_name(npc_id: String) -> String:
	var cfg: NpcDialogueConfig = get_dialogue(npc_id)
	if cfg != null and not cfg.display_name.is_empty():
		return cfg.display_name
	return npc_id.replace("_", " ").capitalize()
