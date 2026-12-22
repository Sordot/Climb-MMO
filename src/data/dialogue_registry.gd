class_name DialogueRegistry
extends RefCounted
## Central static registry loading all data-driven NpcDialogueConfig .tres resources (Slice 0.13).

const DIALOGUE_PATHS: Array[String] = [
	"res://data/dialogue/expedition_commander.tres",
	"res://data/dialogue/sanctuary_quartermaster.tres",
	"res://data/dialogue/sanctuary_vault.tres",
	"res://data/dialogue/lore_archivist.tres",
	"res://data/dialogue/trainer_durin.tres",
	"res://data/dialogue/trainer_vessa.tres",
	"res://data/dialogue/trainer_maren.tres",
	"res://data/dialogue/trainer_pip.tres",
	"res://data/dialogue/quarry_foreman.tres",
	"res://data/dialogue/field_scout.tres",
	"res://data/dialogue/relic_seeker.tres",
	"res://data/dialogue/camp_chef_bramble.tres",
	"res://data/dialogue/venom_scout_taren.tres",
	"res://data/dialogue/echo_cartographer_orla.tres",
	"res://data/dialogue/crystal_assayer_kael.tres",
	"res://data/dialogue/vanguard_captain_rhen.tres",
	"res://data/dialogue/trapped_miner_dobb.tres",
	"res://data/dialogue/field_mycologist.tres",
	"res://data/dialogue/root_seer_senna.tres",
	"res://data/dialogue/stranded_prospector.tres",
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


static func get_all_npc_ids() -> PackedStringArray:
	_ensure_loaded()
	var ids: PackedStringArray = PackedStringArray()
	for k: Variant in _cache.keys():
		ids.append(str(k))
	return ids
