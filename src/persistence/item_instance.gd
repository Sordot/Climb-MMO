class_name ItemInstance
extends RefCounted
## Runtime instance of an item inside a character's bag or equipped slot.

var instance_uid: int = 0
var item_id: String = ""
var quantity: int = 1
var durability: int = 0
var slot_index: int = -1


func duplicate_instance() -> ItemInstance:
	var copy: ItemInstance = ItemInstance.new()
	copy.instance_uid = instance_uid
	copy.item_id = item_id
	copy.quantity = quantity
	copy.durability = durability
	copy.slot_index = slot_index
	return copy


func to_dict() -> Dictionary:
	return {
		"uid": instance_uid,
		"item_id": item_id,
		"qty": quantity,
		"dur": durability,
		"slot": slot_index,
	}


static func from_dict(data: Dictionary) -> ItemInstance:
	var inst: ItemInstance = ItemInstance.new()
	inst.instance_uid = int(data.get("uid", 0))
	inst.item_id = str(data.get("item_id", ""))
	inst.quantity = int(data.get("qty", 1))
	inst.durability = int(data.get("dur", 0))
	inst.slot_index = int(data.get("slot", -1))
	return inst
