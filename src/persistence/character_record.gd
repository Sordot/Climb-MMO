class_name CharacterRecord
extends RefCounted
## Persisted character state model for Phase 0 (behind CharacterRepository).
## Stores progression, inventory, equipped gear durability, and per-floor corpse state.

const MAX_PHASE_0_LEVEL: int = 10
const DEFAULT_BAG_CAPACITY: int = 16

var character_id: String = ""
var class_id: String = "knight"
var level: int = 1
var xp: int = 0
var gold: int = 25
var floor_id: String = "floor_01"
var spawn_id: String = "center"

var bag_capacity: int = DEFAULT_BAG_CAPACITY
var next_item_uid: int = 1
var bag: Array[ItemInstance] = []
## slot_key ("weapon", "offhand", "helm", "chest", "legs", "boots") -> ItemInstance
var equipped: Dictionary = {}

# Per-player Ghost & Corpse state keyed by floor_id (survives dynamic wing_N recycling).
var is_ghost: bool = false
var corpse_floor_id: String = ""
var corpse_position: Vector2 = Vector2.ZERO


static func get_xp_for_next_level(current_level: int) -> int:
	if current_level >= MAX_PHASE_0_LEVEL:
		return 0
	return maxi(1, current_level) * 100


func allocate_item_uid() -> int:
	var uid: int = next_item_uid
	next_item_uid += 1
	return uid


func duplicate_record() -> CharacterRecord:
	var copy: CharacterRecord = CharacterRecord.new()
	copy.character_id = character_id
	copy.class_id = class_id
	copy.level = level
	copy.xp = xp
	copy.gold = gold
	copy.floor_id = floor_id
	copy.spawn_id = spawn_id
	copy.bag_capacity = bag_capacity
	copy.next_item_uid = next_item_uid

	for inst: ItemInstance in bag:
		copy.bag.append(inst.duplicate_instance())
	for slot_key_val: Variant in equipped.keys():
		var slot_key: String = str(slot_key_val)
		var eq_inst: ItemInstance = equipped[slot_key] as ItemInstance
		if eq_inst != null:
			copy.equipped[slot_key] = eq_inst.duplicate_instance()

	copy.is_ghost = is_ghost
	copy.corpse_floor_id = corpse_floor_id
	copy.corpse_position = corpse_position
	return copy


func export_inventory_payload() -> Dictionary:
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
