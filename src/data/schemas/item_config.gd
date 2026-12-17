class_name ItemConfig
extends Resource
## Data-driven item definition (Phase 0 / Slice 0.4a).
## Defines rarity, type, equipment slot, stats, durability, gold economy, stacking,
## and modular greybox visual descriptors for visible equipment rendering.

enum Rarity {
	COMMON,
	UNCOMMON,
	RARE,
	EPIC,
}

enum ItemType {
	WEAPON,
	ARMOR,
	CONSUMABLE,
	MATERIAL,
}

enum EquipSlot {
	NONE,
	WEAPON,
	OFFHAND,
	HELM,
	CHEST,
	LEGS,
	BOOTS,
}

enum BindType {
	NONE,
	BOE,
	BOP,
}

@export var item_id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var rarity: Rarity = Rarity.COMMON
@export var item_type: ItemType = ItemType.MATERIAL
@export var equip_slot: EquipSlot = EquipSlot.NONE
@export var bind_type: BindType = BindType.NONE
@export var is_bop: bool = false

@export_group("Stats & Effects")
@export var bonus_hp: float = 0.0
@export var bonus_damage: float = 0.0
@export var bonus_defense: float = 0.0
@export var heal_amount: float = 0.0
@export var max_durability: int = 0

@export_group("Economy & Stacking")
@export var buy_price: int = 0
@export var sell_value: int = 1
@export var max_stack: int = 1

@export_group("Modular Greybox Visual")
@export var icon: Texture2D
## Path to exported Aseprite horizontal PNG sheet (sibling .json resolved automatically).
## Leave empty for un-arted items (graceful fallback to clean base rig).
@export var equip_sheet_path: String = ""
@export var visual_color: Color = Color(0.8, 0.8, 0.85, 1.0)
@export var visual_size: Vector2 = Vector2(12.0, 6.0)
## Offset measured from feet (0, 0) assuming facing right (+1); X flips automatically when facing left.
@export var visual_offset: Vector2 = Vector2(10.0, -24.0)


func is_equippable() -> bool:
	return equip_slot != EquipSlot.NONE and (item_type == ItemType.WEAPON or item_type == ItemType.ARMOR)


func get_slot_key() -> String:
	return slot_enum_to_key(equip_slot)


static func slot_enum_to_key(slot: EquipSlot) -> String:
	match slot:
		EquipSlot.WEAPON:
			return "weapon"
		EquipSlot.OFFHAND:
			return "offhand"
		EquipSlot.HELM:
			return "helm"
		EquipSlot.CHEST:
			return "chest"
		EquipSlot.LEGS:
			return "legs"
		EquipSlot.BOOTS:
			return "boots"
		_:
			return ""


static func get_rarity_color(r: Rarity) -> Color:
	match r:
		Rarity.UNCOMMON:
			return Color(0.32, 0.92, 0.44, 1.0)
		Rarity.RARE:
			return Color(0.36, 0.68, 1.0, 1.0)
		Rarity.EPIC:
			return Color(0.78, 0.44, 1.0, 1.0)
		_:
			return Color(0.9, 0.9, 0.94, 1.0)
