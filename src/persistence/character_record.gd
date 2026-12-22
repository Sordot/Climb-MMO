class_name CharacterRecord
extends RefCounted
## Persisted character state model for Phase 0 (behind CharacterRepository).
## Stores progression, inventory, equipped gear durability, per-floor corpse state,
## persistent fog-of-war chunk masks, 1-99 professions, discovered recipes, and talent ranks.

const MAX_PHASE_0_LEVEL: int = 10
const DEFAULT_BAG_CAPACITY: int = 16
const MAX_BAG_CAPACITY: int = 26
const DEFAULT_BANK_CAPACITY: int = 24
const MAX_PROFESSION_LEVEL: int = 99
const TALENT_RESET_GOLD_COST: int = 2
const MAX_ACTIVE_QUESTS: int = 10

const GATHERING_PROFESSIONS: Array[String] = [
	"mining",
	"logging",
	"botany",
	"skinning",
	"fishing",
]
const CRAFTING_PROFESSIONS: Array[String] = [
	"smithing",
	"leathercraft",
	"tailoring",
	"carpentry",
	"tinkering",
	"cooking",
	"alchemy",
	"first_aid",
]
const ALL_PROFESSIONS: Array[String] = [
	"mining",
	"logging",
	"botany",
	"skinning",
	"fishing",
	"smithing",
	"leathercraft",
	"tailoring",
	"carpentry",
	"tinkering",
	"cooking",
	"alchemy",
	"first_aid",
]

var character_id: String = ""
var race_id: String = "human"
var class_id: String = "knight"
var level: int = 1
var xp: int = 0
var gold: int = 5
var floor_id: String = "floor_01"
var spawn_id: String = "center"

var bag_capacity: int = DEFAULT_BAG_CAPACITY
var bank_capacity: int = DEFAULT_BANK_CAPACITY
var next_item_uid: int = 1
var bag: Array[ItemInstance] = []
## slot_key ("weapon", "offhand", "helm", "chest", "legs", "boots") -> ItemInstance
var equipped: Dictionary = {}
## Sanctuary Vault personal storage (24 slots + bank gold; allows BoP items).
var bank_items: Array[ItemInstance] = []
var bank_gold: int = 0

# Per-player Ghost & Corpse state keyed by floor_id (survives dynamic wing_N recycling).
var is_ghost: bool = false
var corpse_floor_id: String = ""
var corpse_position: Vector2 = Vector2.ZERO

# Persistent Metroidvania Fog-of-War: floor_id -> Dictionary{ "cx,cy": true } (compact & JSON-ready).
var explored_chunks_by_floor: Dictionary = {}

# Independent 1-99 Professions: prof_id -> Dictionary{ "level": int, "xp": int }
var professions: Dictionary = {}
var discovered_recipes: Array[String] = []
var learned_recipes: Array[String] = []

# Talent ranks: talent_id -> int rank
var talent_ranks: Dictionary = {}

# Strict 8-hour Dungeon Lockouts: dungeon_id -> expiry unix timestamp (int)
var dungeon_lockouts: Dictionary = {}

# Authoritative Quest State (Slice 0.13 / 0.26):
# active_quests: quest_id -> { "progress": Array[int] }
var active_quests: Dictionary = {}
var completed_quests: PackedStringArray = PackedStringArray()
# Anti-dupe tracker: quest_ids that have already granted one-time accept_grant_items.
var granted_quest_starter_ids: PackedStringArray = PackedStringArray()

# One-time World Landmark Discovery tracking (Slice 0.14):
var discovered_landmarks: PackedStringArray = PackedStringArray()


## RuneScape-inspired grind curve with damped endgame scaling (Slice 0.19).
## Uncapped projection helper (also used to inspect Lv 1..20+ slope).
static func project_xp_for_next_level(current_level: int) -> int:
	var lv: int = maxi(1, current_level)
	var raw: float = 550.0 + 950.0 * pow(float(lv - 1), 1.62)
	return int(roundf(raw / 50.0)) * 50


static func get_xp_for_next_level(current_level: int) -> int:
	if current_level >= MAX_PHASE_0_LEVEL:
		return 0
	return project_xp_for_next_level(current_level)


static func get_profession_xp_for_next_level(prof_level: int) -> int:
	if prof_level >= MAX_PROFESSION_LEVEL:
		return 0
	return maxi(1, prof_level) * 50


func get_total_talent_points() -> int:
	return int(level / 3)


func get_spent_talent_points() -> int:
	var spent: int = 0
	for rank_val: Variant in talent_ranks.values():
		spent += int(rank_val)
	return spent


func get_available_talent_points() -> int:
	return maxi(0, get_total_talent_points() - get_spent_talent_points())


func allocate_item_uid() -> int:
	var uid: int = next_item_uid
	next_item_uid += 1
	return uid


func ensure_profession(prof_id: String) -> Dictionary:
	if not professions.has(prof_id):
		professions[prof_id] = {"level": 1, "xp": 0}
	return professions[prof_id] as Dictionary


func recompute_bag_capacity() -> int:
	var bonus: int = 0
	var pack_inst: ItemInstance = equipped.get("bag_pack", null) as ItemInstance
	if pack_inst != null:
		var pack_cfg: ItemConfig = ItemRegistry.get_item(pack_inst.item_id)
		if pack_cfg != null and pack_cfg.equip_slot == ItemConfig.EquipSlot.BAG_PACK:
			bonus = maxi(0, pack_cfg.bag_bonus_slots)
	bag_capacity = clampi(DEFAULT_BAG_CAPACITY + bonus, DEFAULT_BAG_CAPACITY, MAX_BAG_CAPACITY)
	return bag_capacity


func duplicate_record() -> CharacterRecord:
	var copy: CharacterRecord = CharacterRecord.new()
	copy.character_id = character_id
	copy.race_id = race_id
	copy.class_id = class_id
	copy.level = level
	copy.xp = xp
	copy.gold = gold
	copy.floor_id = floor_id
	copy.spawn_id = spawn_id
	copy.bag_capacity = bag_capacity
	copy.bank_capacity = bank_capacity
	copy.bank_gold = bank_gold
	copy.next_item_uid = next_item_uid

	for inst: ItemInstance in bag:
		copy.bag.append(inst.duplicate_instance())
	for b_inst: ItemInstance in bank_items:
		copy.bank_items.append(b_inst.duplicate_instance())
	for slot_key_val: Variant in equipped.keys():
		var slot_key: String = str(slot_key_val)
		var eq_inst: ItemInstance = equipped[slot_key] as ItemInstance
		if eq_inst != null:
			copy.equipped[slot_key] = eq_inst.duplicate_instance()

	copy.is_ghost = is_ghost
	copy.corpse_floor_id = corpse_floor_id
	copy.corpse_position = corpse_position

	for fid_val: Variant in explored_chunks_by_floor.keys():
		var fid: String = str(fid_val)
		copy.explored_chunks_by_floor[fid] = (explored_chunks_by_floor[fid] as Dictionary).duplicate()

	for prof_val: Variant in professions.keys():
		var pid: String = str(prof_val)
		copy.professions[pid] = (professions[pid] as Dictionary).duplicate()

	copy.discovered_recipes = discovered_recipes.duplicate()
	copy.learned_recipes = learned_recipes.duplicate()
	copy.talent_ranks = talent_ranks.duplicate()
	copy.dungeon_lockouts = dungeon_lockouts.duplicate()
	for qid_val: Variant in active_quests.keys():
		var qid: String = str(qid_val)
		var q_entry: Dictionary = active_quests[qid] as Dictionary
		var prog_copy: Array[int] = []
		for pv: Variant in (q_entry.get("progress", []) as Array):
			prog_copy.append(int(pv))
		copy.active_quests[qid] = {"progress": prog_copy}
	copy.completed_quests = completed_quests.duplicate()
	copy.granted_quest_starter_ids = granted_quest_starter_ids.duplicate()
	copy.discovered_landmarks = discovered_landmarks.duplicate()
	return copy


func get_lockout_remaining_sec(lockout_id: String) -> int:
	if lockout_id.is_empty() or not dungeon_lockouts.has(lockout_id):
		return 0
	var now_sec: int = int(Time.get_unix_time_from_system())
	var expiry: int = int(dungeon_lockouts[lockout_id])
	return maxi(0, expiry - now_sec)


func apply_dungeon_lockout(lockout_id: String, duration_sec: int) -> void:
	if lockout_id.is_empty() or duration_sec <= 0:
		return
	dungeon_lockouts[lockout_id] = int(Time.get_unix_time_from_system()) + duration_sec


func clear_all_lockouts() -> void:
	dungeon_lockouts.clear()


func export_inventory_payload() -> Dictionary:
	InventoryService.ensure_bag_slot_indices(self)
	var bag_arr: Array = []
	for inst: ItemInstance in bag:
		bag_arr.append(inst.to_dict())

	var eq_dict: Dictionary = {}
	for slot_key_val: Variant in equipped.keys():
		var slot_key: String = str(slot_key_val)
		var eq_inst: ItemInstance = equipped[slot_key] as ItemInstance
		if eq_inst != null:
			eq_dict[slot_key] = eq_inst.to_dict()

	return {
		"gold": gold,
		"bag_capacity": bag_capacity,
		"bag": bag_arr,
		"equipped": eq_dict,
	}


func export_bank_payload() -> Dictionary:
	InventoryService.ensure_bank_slot_indices(self)
	var bank_arr: Array = []
	for inst: ItemInstance in bank_items:
		bank_arr.append(inst.to_dict())
	return {
		"bank_gold": bank_gold,
		"bank_capacity": bank_capacity,
		"bank_items": bank_arr,
	}


func export_professions_payload() -> Dictionary:
	var prof_copy: Dictionary = {}
	for pid: String in ALL_PROFESSIONS:
		var entry: Dictionary = ensure_profession(pid)
		var lv: int = int(entry["level"])
		prof_copy[pid] = {
			"level": lv,
			"xp": int(entry["xp"]),
			"xp_to_next": get_profession_xp_for_next_level(lv),
		}
	var disc_arr: Array = []
	for rid: String in discovered_recipes:
		disc_arr.append(rid)
	var learned_arr: Array = []
	for lrid: String in learned_recipes:
		learned_arr.append(lrid)
	return {
		"professions": prof_copy,
		"discovered_recipes": disc_arr,
		"learned_recipes": learned_arr,
	}


func export_talents_payload() -> Dictionary:
	return {
		"class_id": class_id,
		"total_points": get_total_talent_points(),
		"spent_points": get_spent_talent_points(),
		"available_points": get_available_talent_points(),
		"ranks": talent_ranks.duplicate(),
		"reset_cost": TALENT_RESET_GOLD_COST,
	}


func export_quests_payload() -> Dictionary:
	var active_dict: Dictionary = {}
	for qid_val: Variant in active_quests.keys():
		var qid: String = str(qid_val)
		var entry: Dictionary = active_quests[qid] as Dictionary
		var prog_arr: Array = []
		for pv: Variant in (entry.get("progress", []) as Array):
			prog_arr.append(int(pv))
		active_dict[qid] = {"progress": prog_arr}
	var comp_arr: Array = []
	for cid: String in completed_quests:
		comp_arr.append(cid)
	return {
		"active": active_dict,
		"completed": comp_arr,
		"max_active": MAX_ACTIVE_QUESTS,
		"player_level": level,
		"npc_markers": QuestService.compute_all_npc_markers(self),
	}
