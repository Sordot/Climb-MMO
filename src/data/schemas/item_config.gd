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
	RECIPE_SCROLL,
}

enum EquipSlot {
	NONE,
	WEAPON,
	OFFHAND,
	HELM,
	CHEST,
	LEGS,
	BOOTS,
	BAG_PACK,
}

enum BindType {
	NONE,
	BOE,
	BOP,
}

enum WeaponType {
	NONE,
	NUNCHUCKS,
	DAGGER,
	SWORD_1H,
	MACE_1H,
	AXE_1H,
	WAND_1H,
	BOW_2H,
	STAFF_2H,
	GREATSWORD_2H,
	SHIELD,
	FOCUS,
}

enum ArmorWeight {
	NONE,
	CLOTH,
	LEATHER,
	PLATE,
}

enum ConsumableKind {
	POTION,
	COOKED_MEAL,
	FIRST_AID_TRIAGE,
	MAINTENANCE_KIT,
	GADGET,
}

enum TargetingMode {
	INSTANT_SELF,
	BALLISTIC_THROW,
	GROUND_PLACE,
}

const DUAL_WIELD_OFFHAND_DMG_RATIO: float = 0.35
const DUAL_WIELD_SPEED_MULT: float = 0.91
const OFFHAND_DAGGER_SHEET_PATH: String = "res://assets/sprites/characters/sheets/offhand_dagger.png"

@export var item_id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var rarity: Rarity = Rarity.COMMON
@export var item_type: ItemType = ItemType.MATERIAL
@export var equip_slot: EquipSlot = EquipSlot.NONE
@export var bind_type: BindType = BindType.NONE
@export var is_bop: bool = false
## Dedicated quest-only items (never shared crafting/mob materials): cannot be sold or destroyed.
@export var is_quest_item: bool = false

@export_group("Weapon & Armor Identity")
@export var weapon_type: WeaponType = WeaponType.NONE
@export var armor_weight: ArmorWeight = ArmorWeight.NONE
@export var is_two_handed: bool = false
## Swing cooldown in seconds (0.0 falls back to WeaponType archetype default).
@export var attack_interval_sec: float = 0.0
## Multiplier applied to LMB basic attack damage (<= 0.0 falls back to archetype default).
@export var attack_damage_mult: float = 0.0
## Melee reach width (px) or ranged travel distance (px); 0.0 uses archetype default.
@export var attack_range_px: float = 0.0
## Vertical melee hitbox height (px), expanding upward above ground; 0.0 uses archetype default.
@export var attack_hitbox_height_px: float = 0.0
## Short cancellable movement/dodge recovery lock; 0.0 uses archetype default.
@export var attack_recovery_sec: float = 0.0
@export var basic_attack_is_ranged: bool = false
@export var projectile_speed: float = 540.0
@export var projectile_radius: float = 7.0
@export var projectile_tint: Color = Color(0.54, 0.72, 1.0, 1.0)
@export var projectile_sfx: String = ""

@export_group("Stats & Effects")
@export var consumable_kind: ConsumableKind = ConsumableKind.POTION
@export var bonus_hp: float = 0.0
@export var bonus_damage: float = 0.0
@export var bonus_defense: float = 0.0
@export var heal_amount: float = 0.0
@export var restore_mana_amount: float = 0.0
@export var cleanses_hostile_dots: bool = false
@export var bag_bonus_slots: int = 0
@export var applies_status_effect_id: String = ""
@export var max_durability: int = 0

@export_group("Tools, Gadgets & Scrolls")
@export var unlocks_recipe_id: String = ""
@export var gadget_kind: String = ""
@export var targeting_mode: TargetingMode = TargetingMode.INSTANT_SELF
## Max cursor target radius (px) for BALLISTIC_THROW (~260) or GROUND_PLACE (~180) items.
@export var throw_range_px: float = 0.0
## AoE blast / aura / taunt preview radius (px) drawn on the targeting reticle.
@export var effect_radius_px: float = 0.0
@export var tool_profession_id: String = ""
## Gathering tool tier: -1 = not a gathering tool, 0 = Vendor Baseline, 1 = Crafted Iron/Ashwood, 2 = Crafted Cobalt/Obsidian/Heartwood.
@export var tool_tier: int = -1

@export_group("Economy & Stacking")
@export var buy_price: int = 0
@export var sell_value: int = 1
@export var max_stack: int = 1

@export_group("Modular Greybox Visual")
@export var icon: Texture2D
## Path to exported Aseprite horizontal PNG sheet (sibling .json resolved automatically).
## Leave empty for un-arted items (graceful fallback to clean base rig).
@export var equip_sheet_path: String = ""
## Optional per-item tint applied cleanly to shared rig archetype sheets (body stays Color.WHITE).
@export var equip_tint: Color = Color.WHITE
@export var visual_color: Color = Color(0.8, 0.8, 0.85, 1.0)
@export var visual_size: Vector2 = Vector2(12.0, 6.0)
## Offset measured from feet (0, 0) assuming facing right (+1); X flips automatically when facing left.
@export var visual_offset: Vector2 = Vector2(10.0, -24.0)


func is_equippable() -> bool:
	return equip_slot != EquipSlot.NONE and (item_type == ItemType.WEAPON or item_type == ItemType.ARMOR or equip_slot == EquipSlot.BAG_PACK)


func is_bag_pack() -> bool:
	return equip_slot == EquipSlot.BAG_PACK and bag_bonus_slots > 0


func is_combat_potion() -> bool:
	return item_type == ItemType.CONSUMABLE and consumable_kind == ConsumableKind.POTION and (heal_amount > 0.0 or restore_mana_amount > 0.0 or cleanses_hostile_dots)


func is_cooked_meal() -> bool:
	return item_type == ItemType.CONSUMABLE and consumable_kind == ConsumableKind.COOKED_MEAL


func is_first_aid_triage() -> bool:
	return item_type == ItemType.CONSUMABLE and consumable_kind == ConsumableKind.FIRST_AID_TRIAGE


func is_maintenance_kit() -> bool:
	return item_type == ItemType.CONSUMABLE and consumable_kind == ConsumableKind.MAINTENANCE_KIT and not applies_status_effect_id.is_empty()


func is_gadget() -> bool:
	return item_type == ItemType.CONSUMABLE and consumable_kind == ConsumableKind.GADGET and not gadget_kind.is_empty()


## Returns true if this item can be pinned to the HUD [G] Utility Quick-Use Slot
## (any non-potion usable consumable: Gadgets, First Aid Triage, Cooked Meals, or Maintenance Kits).
func is_utility_quickslot_eligible() -> bool:
	return is_gadget() or is_first_aid_triage() or is_cooked_meal() or is_maintenance_kit()


func uses_world_targeting() -> bool:
	return targeting_mode == TargetingMode.BALLISTIC_THROW or targeting_mode == TargetingMode.GROUND_PLACE


func is_recipe_scroll() -> bool:
	return item_type == ItemType.RECIPE_SCROLL and not unlocks_recipe_id.is_empty()


func is_gathering_tool() -> bool:
	return not tool_profession_id.is_empty() and tool_tier >= 0


func is_two_handed_weapon() -> bool:
	return is_two_handed or weapon_type == WeaponType.BOW_2H or weapon_type == WeaponType.STAFF_2H or weapon_type == WeaponType.GREATSWORD_2H


func get_slot_key() -> String:
	return slot_enum_to_key(equip_slot)


func get_effective_attack_profile() -> Dictionary:
	var base_prof: Dictionary = get_archetype_defaults(weapon_type)
	var interval: float = attack_interval_sec if attack_interval_sec > 0.01 else float(base_prof["interval"])
	var dmg_mult: float = attack_damage_mult if attack_damage_mult > 0.01 else float(base_prof["damage_mult"])
	var range_px: float = attack_range_px if attack_range_px > 1.0 else float(base_prof["range_px"])
	var hitbox_h: float = attack_hitbox_height_px if attack_hitbox_height_px > 1.0 else float(base_prof["hitbox_h"])
	var recov: float = attack_recovery_sec if attack_recovery_sec > 0.01 else float(base_prof["recovery"])
	var ranged: bool = basic_attack_is_ranged or bool(base_prof["is_ranged"])
	var proj_spd: float = projectile_speed if (ranged and projectile_speed > 1.0) else float(base_prof["proj_speed"])
	var proj_rad: float = projectile_radius if (ranged and projectile_radius > 0.5) else float(base_prof["proj_radius"])
	var proj_tint_val: Color = projectile_tint if ranged else (base_prof["proj_tint"] as Color)
	var sfx_str: String = projectile_sfx if not projectile_sfx.is_empty() else str(base_prof["sfx"])
	return {
		"weapon_type": weapon_type,
		"interval": interval,
		"damage_mult": dmg_mult,
		"range_px": range_px,
		"hitbox_h": hitbox_h,
		"recovery": recov,
		"is_ranged": ranged,
		"proj_speed": proj_spd,
		"proj_radius": proj_rad,
		"proj_tint": proj_tint_val,
		"sfx": sfx_str,
		"is_heavy": bool(base_prof["is_heavy"]),
		"knockback_mult": float(base_prof["knockback_mult"]),
		"anim_duration": float(base_prof["anim_duration"]),
	}


static func get_archetype_defaults(wtype: WeaponType) -> Dictionary:
	match wtype:
		WeaponType.DAGGER:
			return {
				"weapon_type": WeaponType.DAGGER,
				"interval": 0.42, "damage_mult": 0.78, "range_px": 44.0, "hitbox_h": 26.0, "recovery": 0.14,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "sword_swing", "is_heavy": false, "knockback_mult": 0.72, "anim_duration": 0.21,
			}
		WeaponType.SWORD_1H:
			return {
				"weapon_type": WeaponType.SWORD_1H,
				"interval": 0.55, "damage_mult": 1.00, "range_px": 60.0, "hitbox_h": 34.0, "recovery": 0.16,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "sword_swing", "is_heavy": false, "knockback_mult": 1.0, "anim_duration": 0.27,
			}
		WeaponType.WAND_1H:
			return {
				"weapon_type": WeaponType.WAND_1H,
				"interval": 0.60, "damage_mult": 0.85, "range_px": 440.0, "hitbox_h": 28.0, "recovery": 0.15,
				"is_ranged": true, "proj_speed": 540.0, "proj_radius": 7.0,
				"proj_tint": Color(0.54, 0.72, 1.0, 1.0),
				"sfx": "arcane_zap", "is_heavy": false, "knockback_mult": 0.0, "anim_duration": 0.24,
			}
		WeaponType.MACE_1H:
			return {
				"weapon_type": WeaponType.MACE_1H,
				"interval": 0.62, "damage_mult": 1.13, "range_px": 54.0, "hitbox_h": 44.0, "recovery": 0.18,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "sword_swing", "is_heavy": false, "knockback_mult": 1.12, "anim_duration": 0.29,
			}
		WeaponType.AXE_1H:
			return {
				"weapon_type": WeaponType.AXE_1H,
				"interval": 0.66, "damage_mult": 1.22, "range_px": 56.0, "hitbox_h": 44.0, "recovery": 0.18,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "sword_swing", "is_heavy": false, "knockback_mult": 1.20, "anim_duration": 0.31,
			}
		WeaponType.BOW_2H:
			return {
				"weapon_type": WeaponType.BOW_2H,
				"interval": 0.80, "damage_mult": 1.35, "range_px": 520.0, "hitbox_h": 28.0, "recovery": 0.18,
				"is_ranged": true, "proj_speed": 620.0, "proj_radius": 6.0,
				"proj_tint": Color(0.86, 0.94, 0.56, 1.0),
				"sfx": "bow_shot", "is_heavy": false, "knockback_mult": 0.0, "anim_duration": 0.30,
			}
		WeaponType.STAFF_2H:
			return {
				"weapon_type": WeaponType.STAFF_2H,
				"interval": 0.86, "damage_mult": 1.58, "range_px": 82.0, "hitbox_h": 36.0, "recovery": 0.22,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "monk_palm", "is_heavy": false, "knockback_mult": 1.28, "anim_duration": 0.35,
			}
		WeaponType.GREATSWORD_2H:
			return {
				"weapon_type": WeaponType.GREATSWORD_2H,
				"interval": 1.05, "damage_mult": 2.15, "range_px": 76.0, "hitbox_h": 54.0, "recovery": 0.30,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "sword_swing", "is_heavy": true, "knockback_mult": 1.45, "anim_duration": 0.42,
			}
		_:
			# Canonical NUNCHUCKS / Unarmed fast-flurry baseline
			return {
				"weapon_type": WeaponType.NUNCHUCKS,
				"interval": 0.40, "damage_mult": 0.75, "range_px": 48.0, "hitbox_h": 30.0, "recovery": 0.14,
				"is_ranged": false, "proj_speed": 0.0, "proj_radius": 6.0, "proj_tint": Color.WHITE,
				"sfx": "nunchuck_swing", "is_heavy": false, "knockback_mult": 0.70, "anim_duration": 0.22,
			}


static func get_weapon_type_label(wtype: WeaponType) -> String:
	match wtype:
		WeaponType.NUNCHUCKS:
			return "Nunchucks"
		WeaponType.DAGGER:
			return "One-Handed Dagger"
		WeaponType.SWORD_1H:
			return "One-Handed Sword"
		WeaponType.MACE_1H:
			return "One-Handed Mace"
		WeaponType.AXE_1H:
			return "One-Handed Axe"
		WeaponType.WAND_1H:
			return "One-Handed Wand"
		WeaponType.BOW_2H:
			return "Two-Handed Bow"
		WeaponType.STAFF_2H:
			return "Two-Handed Staff"
		WeaponType.GREATSWORD_2H:
			return "Two-Handed Greatsword"
		WeaponType.SHIELD:
			return "Shield"
		WeaponType.FOCUS:
			return "Offhand Focus"
		_:
			return ""


static func get_armor_weight_label(weight: ArmorWeight) -> String:
	match weight:
		ArmorWeight.CLOTH:
			return "Cloth"
		ArmorWeight.LEATHER:
			return "Leather"
		ArmorWeight.PLATE:
			return "Plate"
		_:
			return ""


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
		EquipSlot.BAG_PACK:
			return "bag_pack"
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


static func get_rarity_name(r: Rarity) -> String:
	match r:
		Rarity.UNCOMMON:
			return "Uncommon"
		Rarity.RARE:
			return "Rare"
		Rarity.EPIC:
			return "Epic"
		_:
			return "Common"
