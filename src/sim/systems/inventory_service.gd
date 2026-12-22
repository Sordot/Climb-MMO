class_name InventoryService
extends RefCounted
## Pure server-authoritative inventory, equipment, durability, potion, and vendor service.

const EQUIP_SLOT_ORDER: Array[String] = ["weapon", "offhand", "helm", "chest", "legs", "boots"]
const ALL_EQUIP_SLOT_ORDER: Array[String] = ["weapon", "offhand", "helm", "chest", "legs", "boots", "bag_pack"]
const DEATH_DURABILITY_LOSS_RATIO: float = 0.20
const DURABILITY_PER_GOLD: float = 25.0

## Authoritative single-source-of-truth class proficiency rules (shared by server & client UI).
const CLASS_WEAPON_PROF: Dictionary = {
	"knight": [
		ItemConfig.WeaponType.SWORD_1H,
		ItemConfig.WeaponType.AXE_1H,
		ItemConfig.WeaponType.MACE_1H,
		ItemConfig.WeaponType.GREATSWORD_2H,
	],
	"bandit": [
		ItemConfig.WeaponType.DAGGER,
		ItemConfig.WeaponType.SWORD_1H,
		ItemConfig.WeaponType.AXE_1H,
	],
	"monk": [
		ItemConfig.WeaponType.NUNCHUCKS,
		ItemConfig.WeaponType.STAFF_2H,
	],
	"trapper": [
		ItemConfig.WeaponType.BOW_2H,
		ItemConfig.WeaponType.DAGGER,
		ItemConfig.WeaponType.AXE_1H,
	],
	"wizard": [
		ItemConfig.WeaponType.STAFF_2H,
		ItemConfig.WeaponType.WAND_1H,
		ItemConfig.WeaponType.DAGGER,
	],
	"mystic": [
		ItemConfig.WeaponType.STAFF_2H,
		ItemConfig.WeaponType.MACE_1H,
		ItemConfig.WeaponType.WAND_1H,
	],
}

const CLASS_OFFHAND_PROF: Dictionary = {
	"knight": [ItemConfig.WeaponType.SHIELD],
	"bandit": [],
	"monk": [],
	"trapper": [],
	"wizard": [ItemConfig.WeaponType.FOCUS],
	"mystic": [ItemConfig.WeaponType.FOCUS],
}

## Agile martial classes permitted to Dual-Wield a second Dagger in Offhand when Mainhand holds a Dagger.
const DUAL_WIELD_DAGGER_CLASSES: Array[String] = ["bandit", "trapper"]


static func can_class_dual_wield_daggers(class_id: String) -> bool:
	return DUAL_WIELD_DAGGER_CLASSES.has(class_id.to_lower())

const CLASS_ARMOR_PROF: Dictionary = {
	"knight": [ItemConfig.ArmorWeight.PLATE, ItemConfig.ArmorWeight.LEATHER, ItemConfig.ArmorWeight.CLOTH],
	"bandit": [ItemConfig.ArmorWeight.LEATHER, ItemConfig.ArmorWeight.CLOTH],
	"monk": [ItemConfig.ArmorWeight.LEATHER, ItemConfig.ArmorWeight.CLOTH],
	"trapper": [ItemConfig.ArmorWeight.LEATHER, ItemConfig.ArmorWeight.CLOTH],
	"wizard": [ItemConfig.ArmorWeight.CLOTH],
	"mystic": [ItemConfig.ArmorWeight.CLOTH],
}

const CLASS_STARTER_LOADOUTS: Dictionary = {
	"knight": {"weapon": "starter_blade", "offhand": "wooden_buckler", "chest": "starter_tunic"},
	"bandit": {"weapon": "worn_dagger", "offhand": "", "chest": "starter_tunic"},
	"monk": {"weapon": "training_nunchucks", "offhand": "", "chest": "starter_tunic"},
	"trapper": {"weapon": "hunting_bow", "offhand": "", "chest": "starter_tunic"},
	"wizard": {"weapon": "apprentice_wand", "offhand": "apprentice_tome", "chest": "starter_tunic"},
	"mystic": {"weapon": "spirit_scepter", "offhand": "carved_totem", "chest": "starter_tunic"},
}

const STARTER_ITEM_IDS: Array[String] = [
	"starter_blade",
	"wooden_buckler",
	"starter_tunic",
	"worn_dagger",
	"training_nunchucks",
	"hunting_bow",
	"apprentice_wand",
	"apprentice_tome",
	"spirit_scepter",
	"carved_totem",
]


static func can_class_equip(class_id: String, cfg: ItemConfig) -> Dictionary:
	if cfg == null or not cfg.is_equippable():
		return {"ok": false, "reason": "Item cannot be equipped"}
	var cls_key: String = class_id.to_lower()
	var cls_name: String = cls_key.capitalize() if not cls_key.is_empty() else "Class"

	if cfg.equip_slot == ItemConfig.EquipSlot.WEAPON:
		var allowed_w: Array = CLASS_WEAPON_PROF.get(cls_key, []) as Array
		if cfg.weapon_type != ItemConfig.WeaponType.NONE and not allowed_w.has(cfg.weapon_type):
			var w_lbl: String = ItemConfig.get_weapon_type_label(cfg.weapon_type)
			return {"ok": false, "reason": "%s cannot equip %s" % [cls_name, w_lbl]}
		return {"ok": true, "reason": ""}

	if cfg.equip_slot == ItemConfig.EquipSlot.OFFHAND:
		var allowed_oh: Array = CLASS_OFFHAND_PROF.get(cls_key, []) as Array
		var oh_type: ItemConfig.WeaponType = cfg.weapon_type
		if oh_type == ItemConfig.WeaponType.NONE or not allowed_oh.has(oh_type):
			var oh_lbl: String = ItemConfig.get_weapon_type_label(oh_type) if oh_type != ItemConfig.WeaponType.NONE else "Offhand"
			return {"ok": false, "reason": "%s cannot equip %s" % [cls_name, oh_lbl]}
		return {"ok": true, "reason": ""}

	if cfg.equip_slot == ItemConfig.EquipSlot.BAG_PACK:
		return {"ok": true, "reason": ""}

	# Armor slots (HELM, CHEST, LEGS, BOOTS)
	if cfg.armor_weight != ItemConfig.ArmorWeight.NONE:
		var allowed_a: Array = CLASS_ARMOR_PROF.get(cls_key, []) as Array
		if not allowed_a.has(cfg.armor_weight):
			var a_lbl: String = ItemConfig.get_armor_weight_label(cfg.armor_weight)
			return {"ok": false, "reason": "%s cannot equip %s armor" % [cls_name, a_lbl]}
	return {"ok": true, "reason": ""}


static func get_allowed_classes_label(cfg: ItemConfig) -> String:
	if cfg == null or not cfg.is_equippable():
		return ""
	var allowed: Array[String] = []
	for cls_id: String in ["knight", "bandit", "monk", "trapper", "wizard", "mystic"]:
		if bool(can_class_equip(cls_id, cfg).get("ok", false)):
			allowed.append(cls_id.capitalize())
	if allowed.size() >= 6:
		return "All Classes"
	return ", ".join(allowed)


static func _make_instance(record: CharacterRecord, cfg: ItemConfig) -> ItemInstance:
	var inst: ItemInstance = ItemInstance.new()
	inst.instance_uid = record.allocate_item_uid()
	inst.item_id = cfg.item_id
	inst.quantity = 1
	inst.durability = cfg.max_durability
	return inst


static func grant_starter_kit(record: CharacterRecord) -> void:
	var loadout: Dictionary = CLASS_STARTER_LOADOUTS.get(record.class_id, CLASS_STARTER_LOADOUTS["knight"]) as Dictionary
	for slot_key: String in ["weapon", "offhand", "chest"]:
		var item_id: String = str(loadout.get(slot_key, ""))
		if item_id.is_empty():
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(item_id)
		if cfg != null:
			record.equipped[slot_key] = _make_instance(record, cfg)

	add_item(record, "health_potion", 2)


## Safely reconciles equipped gear on Dev Class Switch or --class= startup.
## Guardrail: Never silently deletes earned non-starter loot on a full bag (overflows to Bank or warns).
static func reconcile_class_equipment(record: CharacterRecord, grant_missing_starter: bool = true) -> Array[String]:
	var notices: Array[String] = []
	if record == null:
		return notices
	var loadout: Dictionary = CLASS_STARTER_LOADOUTS.get(record.class_id, CLASS_STARTER_LOADOUTS["knight"]) as Dictionary
	var desired_w: String = str(loadout.get("weapon", ""))
	var desired_oh: String = str(loadout.get("offhand", ""))

	# 1. Remove starter weapon/offhand from previous class if it doesn't belong to this class,
	#    and safely stow any illegal non-starter gear in Bag (or Bank if Bag is full).
	for slot_key: String in EQUIP_SLOT_ORDER:
		if not record.equipped.has(slot_key):
			continue
		var inst: ItemInstance = record.equipped[slot_key] as ItemInstance
		if inst == null:
			record.equipped.erase(slot_key)
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null:
			continue
		var prof: Dictionary = can_class_equip(record.class_id, cfg)
		var is_old_starter_weapon_or_oh: bool = (
			grant_missing_starter
			and (slot_key == "weapon" or slot_key == "offhand")
			and STARTER_ITEM_IDS.has(inst.item_id)
			and inst.item_id != desired_w
			and inst.item_id != desired_oh
		)
		if not bool(prof.get("ok", false)) or is_old_starter_weapon_or_oh:
			if STARTER_ITEM_IDS.has(inst.item_id):
				# Starter common gear swaps cleanly without cluttering the bag.
				record.equipped.erase(slot_key)
			elif record.bag.size() < record.bag_capacity:
				record.equipped.erase(slot_key)
				inst.slot_index = _find_lowest_free_bag_slot(record, record.bag_capacity)
				record.bag.append(inst)
				notices.append("Unequipped %s to Bag (not usable by %s)." % [cfg.display_name, record.class_id.capitalize()])
			elif record.bank_items.size() < record.bank_capacity:
				record.equipped.erase(slot_key)
				inst.slot_index = _find_lowest_free_bank_slot(record, record.bank_capacity)
				record.bank_items.append(inst)
				notices.append("Moved %s to Sanctuary Bank (Bag full)." % cfg.display_name)
			else:
				notices.append("Bag & Bank full — %s kept equipped (inactive until unequipped)." % cfg.display_name)

	# 2. If wielding a 2H weapon or non-Dagger mainhand while an Offhand Dagger / incompatible offhand remains, stow safely.
	var eq_w: ItemInstance = record.equipped.get("weapon", null) as ItemInstance
	var eq_w_cfg: ItemConfig = ItemRegistry.get_item(eq_w.item_id) if eq_w != null else null
	if record.equipped.has("offhand"):
		var oh_inst: ItemInstance = record.equipped["offhand"] as ItemInstance
		var oh_cfg: ItemConfig = ItemRegistry.get_item(oh_inst.item_id) if oh_inst != null else null
		var invalid_oh_dagger: bool = (
			oh_cfg != null
			and oh_cfg.weapon_type == ItemConfig.WeaponType.DAGGER
			and (
				not can_class_dual_wield_daggers(record.class_id)
				or eq_w_cfg == null
				or eq_w_cfg.weapon_type != ItemConfig.WeaponType.DAGGER
			)
		)
		var blocked_by_2h: bool = eq_w_cfg != null and eq_w_cfg.is_two_handed_weapon()
		if blocked_by_2h or invalid_oh_dagger:
			if oh_inst != null and STARTER_ITEM_IDS.has(oh_inst.item_id):
				record.equipped.erase("offhand")
			elif oh_inst != null and record.bag.size() < record.bag_capacity:
				record.equipped.erase("offhand")
				oh_inst.slot_index = _find_lowest_free_bag_slot(record, record.bag_capacity)
				record.bag.append(oh_inst)
			elif oh_inst != null and record.bank_items.size() < record.bank_capacity:
				record.equipped.erase("offhand")
				oh_inst.slot_index = _find_lowest_free_bank_slot(record, record.bank_capacity)
				record.bank_items.append(oh_inst)

	# 3. Grant legal starter weapon / offhand / tunic if those slots are now empty.
	if grant_missing_starter:
		if not record.equipped.has("weapon") and not desired_w.is_empty():
			var w_cfg: ItemConfig = ItemRegistry.get_item(desired_w)
			if w_cfg != null:
				record.equipped["weapon"] = _make_instance(record, w_cfg)
		var cur_w_inst: ItemInstance = record.equipped.get("weapon", null) as ItemInstance
		var cur_w_cfg: ItemConfig = ItemRegistry.get_item(cur_w_inst.item_id) if cur_w_inst != null else null
		var cur_w_is_2h: bool = cur_w_cfg != null and cur_w_cfg.is_two_handed_weapon()
		if not cur_w_is_2h and not record.equipped.has("offhand") and not desired_oh.is_empty():
			var oh_cfg: ItemConfig = ItemRegistry.get_item(desired_oh)
			if oh_cfg != null:
				record.equipped["offhand"] = _make_instance(record, oh_cfg)
		if not record.equipped.has("chest"):
			var chest_id: String = str(loadout.get("chest", ""))
			var c_cfg: ItemConfig = ItemRegistry.get_item(chest_id)
			if c_cfg != null:
				record.equipped["chest"] = _make_instance(record, c_cfg)

	return notices


## Guarantees every bag ItemInstance owns a unique slot_index in [0, bag_capacity - 1].
static func ensure_bag_slot_indices(record: CharacterRecord) -> void:
	if record == null:
		return
	var cap: int = maxi(CharacterRecord.DEFAULT_BAG_CAPACITY, record.bag_capacity)
	var used: Dictionary = {}
	var need_assign: Array[ItemInstance] = []
	for inst: ItemInstance in record.bag:
		if inst == null:
			continue
		if inst.slot_index >= 0 and inst.slot_index < cap and not used.has(inst.slot_index):
			used[inst.slot_index] = true
		else:
			need_assign.append(inst)
	var cursor: int = 0
	for inst: ItemInstance in need_assign:
		while used.has(cursor) and cursor < cap:
			cursor += 1
		inst.slot_index = cursor
		used[cursor] = true
		cursor += 1


## Guarantees every bank ItemInstance owns a unique slot_index in [0, bank_capacity - 1].
static func ensure_bank_slot_indices(record: CharacterRecord) -> void:
	if record == null:
		return
	var cap: int = maxi(1, record.bank_capacity)
	var used: Dictionary = {}
	var need_assign: Array[ItemInstance] = []
	for inst: ItemInstance in record.bank_items:
		if inst == null:
			continue
		if inst.slot_index >= 0 and inst.slot_index < cap and not used.has(inst.slot_index):
			used[inst.slot_index] = true
		else:
			need_assign.append(inst)
	var cursor: int = 0
	for inst: ItemInstance in need_assign:
		while used.has(cursor) and cursor < cap:
			cursor += 1
		inst.slot_index = cursor
		used[cursor] = true
		cursor += 1


static func _find_lowest_free_bag_slot(record: CharacterRecord, cap: int) -> int:
	ensure_bag_slot_indices(record)
	var used: Dictionary = {}
	for inst: ItemInstance in record.bag:
		if inst != null and inst.slot_index >= 0:
			used[inst.slot_index] = true
	for s: int in range(cap):
		if not used.has(s):
			return s
	return -1


static func _find_lowest_free_bank_slot(record: CharacterRecord, cap: int) -> int:
	ensure_bank_slot_indices(record)
	var used: Dictionary = {}
	for inst: ItemInstance in record.bank_items:
		if inst != null and inst.slot_index >= 0:
			used[inst.slot_index] = true
	for s: int in range(cap):
		if not used.has(s):
			return s
	return -1


static func find_bag_item_at_slot(record: CharacterRecord, slot_idx: int) -> ItemInstance:
	if record == null or slot_idx < 0:
		return null
	ensure_bag_slot_indices(record)
	for inst: ItemInstance in record.bag:
		if inst != null and inst.slot_index == slot_idx:
			return inst
	return null


static func find_bank_item_at_slot(record: CharacterRecord, slot_idx: int) -> ItemInstance:
	if record == null or slot_idx < 0:
		return null
	ensure_bank_slot_indices(record)
	for inst: ItemInstance in record.bank_items:
		if inst != null and inst.slot_index == slot_idx:
			return inst
	return null


## Relocates any sparse bag items sitting at slot_index >= target_cap into the lowest free slots < target_cap
## before shrinking bag_capacity (26 -> 24 -> 20 -> 16) so zero items ever become unreachable.
static func compact_bag_for_capacity(record: CharacterRecord, target_cap: int) -> bool:
	if record == null or record.bag.size() > target_cap:
		return false
	ensure_bag_slot_indices(record)
	var used_low: Dictionary = {}
	var overflow: Array[ItemInstance] = []
	for inst: ItemInstance in record.bag:
		if inst == null:
			continue
		if inst.slot_index >= 0 and inst.slot_index < target_cap and not used_low.has(inst.slot_index):
			used_low[inst.slot_index] = true
		else:
			overflow.append(inst)
	overflow.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool: return a.slot_index < b.slot_index)
	var cursor: int = 0
	for inst: ItemInstance in overflow:
		while used_low.has(cursor) and cursor < target_cap:
			cursor += 1
		if cursor >= target_cap:
			return false
		inst.slot_index = cursor
		used_low[cursor] = true
		cursor += 1
	return true


## Adds up to `quantity` of `item_id` into `record.bag`, stacking where allowed.
## Returns the actual quantity added.
static func add_item(record: CharacterRecord, item_id: String, quantity: int = 1) -> int:
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or quantity <= 0:
		return 0
	ensure_bag_slot_indices(record)

	var remaining: int = quantity
	var added: int = 0

	# 1. Fill existing stacks first for stackable items.
	if cfg.max_stack > 1:
		for inst: ItemInstance in record.bag:
			if inst.item_id == item_id and inst.quantity < cfg.max_stack:
				var space: int = cfg.max_stack - inst.quantity
				var to_add: int = mini(space, remaining)
				inst.quantity += to_add
				remaining -= to_add
				added += to_add
				if remaining <= 0:
					return added

	# 2. Create new stacks/instances in lowest free bag slots.
	while remaining > 0 and record.bag.size() < record.bag_capacity:
		var free_slot: int = _find_lowest_free_bag_slot(record, record.bag_capacity)
		if free_slot < 0:
			break
		var chunk: int = mini(cfg.max_stack, remaining)
		var inst: ItemInstance = ItemInstance.new()
		inst.instance_uid = record.allocate_item_uid()
		inst.item_id = item_id
		inst.quantity = chunk
		inst.durability = cfg.max_durability
		inst.slot_index = free_slot
		record.bag.append(inst)
		remaining -= chunk
		added += chunk

	return added


static func equip_from_bag(record: CharacterRecord, instance_uid: int, preferred_slot: String = "") -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_equippable():
		return {"ok": false, "reason": "Item cannot be equipped"}

	var prof: Dictionary = can_class_equip(record.class_id, cfg)
	if not bool(prof.get("ok", false)):
		return {"ok": false, "reason": str(prof.get("reason", "Class cannot equip this item"))}

	var slot_key: String = cfg.get_slot_key()
	var pref: String = preferred_slot.to_lower()
	var eq_w_now: ItemInstance = record.equipped.get("weapon", null) as ItemInstance
	var eq_w_cfg_now: ItemConfig = ItemRegistry.get_item(eq_w_now.item_id) if eq_w_now != null else null
	var eq_oh_now: ItemInstance = record.equipped.get("offhand", null) as ItemInstance
	var eq_oh_cfg_now: ItemConfig = ItemRegistry.get_item(eq_oh_now.item_id) if eq_oh_now != null else null

	# Dual-Wield Dagger slot routing (Bandit & Trapper):
	# - If Mainhand is empty, ALWAYS route to Mainhand (never allow an Offhand-only Dagger!).
	# - If Mainhand already holds a Dagger: honor explicit "offhand"/"weapon" target, or auto-fill empty Offhand.
	if cfg.weapon_type == ItemConfig.WeaponType.DAGGER and can_class_dual_wield_daggers(record.class_id):
		if eq_w_now == null:
			slot_key = "weapon"
		elif eq_w_cfg_now != null and eq_w_cfg_now.weapon_type == ItemConfig.WeaponType.DAGGER:
			if pref == "offhand":
				slot_key = "offhand"
			elif pref == "weapon":
				slot_key = "weapon"
			elif eq_oh_now == null:
				slot_key = "offhand"
			else:
				slot_key = "weapon"
		else:
			slot_key = "weapon"
	elif pref == "offhand" and slot_key == "weapon":
		# Non-dagger weapon dragged to offhand: reject cleanly if class cannot offhand it.
		if not (cfg.weapon_type == ItemConfig.WeaponType.DAGGER and can_class_dual_wield_daggers(record.class_id)):
			return {"ok": false, "reason": "%s cannot equip %s in Offhand" % [record.class_id.capitalize(), cfg.display_name]}

	var prev_equipped: ItemInstance = record.equipped.get(slot_key, null) as ItemInstance
	var extra_unequipped: ItemInstance = null
	var extra_slot_key: String = ""

	# Two-Handed Weapon vs. Offhand & Mainhand-non-Dagger vs. Offhand-Dagger mutual exclusion (atomic bag check).
	if slot_key == "weapon":
		if eq_oh_now != null:
			var oh_is_dagger: bool = eq_oh_cfg_now != null and eq_oh_cfg_now.weapon_type == ItemConfig.WeaponType.DAGGER
			if cfg.is_two_handed_weapon() or (oh_is_dagger and cfg.weapon_type != ItemConfig.WeaponType.DAGGER):
				extra_unequipped = eq_oh_now
				extra_slot_key = "offhand"
	elif slot_key == "offhand":
		if eq_w_now != null and eq_w_cfg_now != null and eq_w_cfg_now.is_two_handed_weapon():
			extra_unequipped = eq_w_now
			extra_slot_key = "weapon"

	# Removing 1 item from bag frees 1 slot; validate exact net bag capacity BEFORE mutating any slot.
	var items_returning: int = (1 if prev_equipped != null else 0) + (1 if extra_unequipped != null else 0)
	var target_bag_cap: int = record.bag_capacity
	if slot_key == "bag_pack":
		target_bag_cap = clampi(
			CharacterRecord.DEFAULT_BAG_CAPACITY + maxi(0, cfg.bag_bonus_slots),
			CharacterRecord.DEFAULT_BAG_CAPACITY,
			CharacterRecord.MAX_BAG_CAPACITY
		)
	var net_bag_count: int = record.bag.size() - 1 + items_returning
	if net_bag_count > target_bag_cap:
		if slot_key == "bag_pack":
			return {"ok": false, "reason": "Cannot swap to smaller pack — %d/%d bag slots occupied." % [net_bag_count, target_bag_cap]}
		var blk_lbl: String = "offhand" if extra_slot_key == "offhand" else "two-handed weapon"
		return {"ok": false, "reason": "Bag is full — free 1 slot to unequip %s" % blk_lbl}

	ensure_bag_slot_indices(record)
	var from_slot: int = inst.slot_index
	record.bag.remove_at(bag_idx)
	inst.slot_index = -1
	record.equipped[slot_key] = inst

	if not extra_slot_key.is_empty():
		record.equipped.erase(extra_slot_key)

	if prev_equipped != null:
		prev_equipped.slot_index = from_slot if (from_slot >= 0 and from_slot < target_bag_cap) else _find_lowest_free_bag_slot(record, target_bag_cap)
		record.bag.append(prev_equipped)
		if extra_unequipped != null:
			extra_unequipped.slot_index = _find_lowest_free_bag_slot(record, target_bag_cap)
			record.bag.append(extra_unequipped)
	elif extra_unequipped != null:
		extra_unequipped.slot_index = from_slot if (from_slot >= 0 and from_slot < target_bag_cap) else _find_lowest_free_bag_slot(record, target_bag_cap)
		record.bag.append(extra_unequipped)

	if slot_key == "bag_pack":
		compact_bag_for_capacity(record, target_bag_cap)
		record.recompute_bag_capacity()

	return {"ok": true, "item_name": cfg.display_name, "slot": slot_key}


static func unequip_slot(record: CharacterRecord, slot_key: String, target_bag_slot: int = -1) -> Dictionary:
	if not record.equipped.has(slot_key):
		return {"ok": false, "reason": "Slot is empty"}
	ensure_bag_slot_indices(record)

	# Guardrail: Unequipping Mainhand while an Offhand Dagger is equipped atomically unequips both
	# so a player can never be left holding an Offhand-only Dagger.
	var extra_oh_dagger: ItemInstance = null
	if slot_key == "weapon" and record.equipped.has("offhand"):
		var oh_inst: ItemInstance = record.equipped["offhand"] as ItemInstance
		var oh_cfg: ItemConfig = ItemRegistry.get_item(oh_inst.item_id) if oh_inst != null else null
		if oh_cfg != null and oh_cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
			extra_oh_dagger = oh_inst

	# If dragging Equipment -> occupied Bag slot holding a legal equippable for this slot, swap atomically!
	if target_bag_slot >= 0 and target_bag_slot < record.bag_capacity:
		var occ: ItemInstance = find_bag_item_at_slot(record, target_bag_slot)
		if occ != null:
			var occ_cfg: ItemConfig = ItemRegistry.get_item(occ.item_id)
			var can_swap_into_slot: bool = false
			if occ_cfg != null and occ_cfg.is_equippable():
				if occ_cfg.get_slot_key() == slot_key:
					can_swap_into_slot = bool(can_class_equip(record.class_id, occ_cfg).get("ok", false))
				elif slot_key == "offhand" and occ_cfg.weapon_type == ItemConfig.WeaponType.DAGGER and can_class_dual_wield_daggers(record.class_id):
					can_swap_into_slot = true
			if can_swap_into_slot:
				return equip_from_bag(record, occ.instance_uid, slot_key)
			return {"ok": false, "reason": "Target bag slot is occupied."}

	var needed_slots: int = 2 if extra_oh_dagger != null else 1
	var target_bag_cap: int = CharacterRecord.DEFAULT_BAG_CAPACITY if slot_key == "bag_pack" else record.bag_capacity
	if (record.bag.size() + needed_slots) > target_bag_cap:
		if slot_key == "bag_pack":
			var excess: int = (record.bag.size() + needed_slots) - target_bag_cap
			return {"ok": false, "reason": "Cannot unequip pack — free %d bag slot(s) first (%d/%d)." % [excess, record.bag.size(), target_bag_cap]}
		var msg: String = "Bag needs 2 free slots to unequip Dual Daggers" if extra_oh_dagger != null else "Bag is full"
		return {"ok": false, "reason": msg}

	var inst: ItemInstance = record.equipped[slot_key] as ItemInstance
	record.equipped.erase(slot_key)
	if slot_key == "bag_pack":
		compact_bag_for_capacity(record, target_bag_cap)
		record.recompute_bag_capacity()

	var dest_slot: int = target_bag_slot if (target_bag_slot >= 0 and target_bag_slot < target_bag_cap and find_bag_item_at_slot(record, target_bag_slot) == null) else _find_lowest_free_bag_slot(record, target_bag_cap)
	inst.slot_index = dest_slot
	record.bag.append(inst)
	if extra_oh_dagger != null:
		record.equipped.erase("offhand")
		extra_oh_dagger.slot_index = _find_lowest_free_bag_slot(record, target_bag_cap)
		record.bag.append(extra_oh_dagger)
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	return {"ok": true, "item_name": cfg.display_name if cfg != null else inst.item_id, "slot_index": dest_slot}


## Consumes a Maintenance Kit consumable from bag (separate from [Q] healing potions).
static func consume_maintenance_kit(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_maintenance_kit():
		return {"ok": false, "reason": "Item is not a Maintenance Kit"}

	var effect_cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
	if effect_cfg == null:
		return {"ok": false, "reason": "Unknown maintenance buff effect"}

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	return {
		"ok": true,
		"effect_id": effect_cfg.effect_id,
		"effect_cfg": effect_cfg,
		"item_name": cfg.display_name,
	}


## Consumes one Combat Healing/Mana Potion (strictly ConsumableKind.POTION — never triggers Meals, Triage, Kits, or Gadgets).
## Priority: preferred_uid > preferred_item_id ([Q] pinned potion) > first available combat potion in bag.
static func consume_potion(record: CharacterRecord, preferred_uid: int = 0, preferred_item_id: String = "") -> Dictionary:
	var bag_idx: int = -1
	if preferred_uid > 0:
		bag_idx = _find_bag_index(record, preferred_uid)
	if bag_idx < 0 and not preferred_item_id.is_empty():
		for i: int in range(record.bag.size()):
			if record.bag[i].item_id == preferred_item_id:
				var p_cfg: ItemConfig = ItemRegistry.get_item(record.bag[i].item_id)
				if p_cfg != null and p_cfg.is_combat_potion() and p_cfg.heal_amount > 0.0:
					bag_idx = i
					break
	if bag_idx < 0:
		for i: int in range(record.bag.size()):
			var cfg_check: ItemConfig = ItemRegistry.get_item(record.bag[i].item_id)
			if cfg_check != null and cfg_check.is_combat_potion() and cfg_check.heal_amount > 0.0:
				bag_idx = i
				break

	if bag_idx < 0:
		return {"ok": false, "reason": "No Combat Potion in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_combat_potion() or cfg.heal_amount <= 0.0:
		return {"ok": false, "reason": "Item is not a combat potion"}

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	return {
		"ok": true,
		"item_id": cfg.item_id,
		"heal_amount": cfg.heal_amount,
		"restore_mana_amount": cfg.restore_mana_amount,
		"cleanses_hostile_dots": cfg.cleanses_hostile_dots,
		"item_name": cfg.display_name,
	}


## Consumes an Out-of-Combat Cooked Meal (Slice 0.22 — restores HP + grants 20-min Well-Fed buff).
static func consume_cooked_meal(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_cooked_meal():
		return {"ok": false, "reason": "Item is not a Cooked Meal"}

	var effect_cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
	if effect_cfg == null or not effect_cfg.is_well_fed:
		return {"ok": false, "reason": "Unknown Well-Fed buff effect"}

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	return {
		"ok": true,
		"heal_amount": cfg.heal_amount,
		"effect_id": effect_cfg.effect_id,
		"effect_cfg": effect_cfg,
		"item_name": cfg.display_name,
	}


## Consumes a First Aid Triage dressing (Slice 0.22 — 3-second HoT + optional DoT cleanse on separate 6s cooldown).
static func consume_first_aid_triage(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_first_aid_triage():
		return {"ok": false, "reason": "Item is not a First Aid Triage item"}

	var effect_cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(cfg.applies_status_effect_id)
	if effect_cfg == null or not effect_cfg.is_triage_hot:
		return {"ok": false, "reason": "Unknown First Aid Triage effect"}

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	return {
		"ok": true,
		"cleanses_hostile_dots": cfg.cleanses_hostile_dots,
		"effect_id": effect_cfg.effect_id,
		"effect_cfg": effect_cfg,
		"item_name": cfg.display_name,
	}


## Applies 20% max-durability loss to all equipped gear on death.
static func apply_death_durability_loss(record: CharacterRecord) -> Dictionary:
	var damaged_count: int = 0
	var broken_names: Array[String] = []
	for slot_key_val: Variant in record.equipped.keys():
		var inst: ItemInstance = record.equipped[slot_key_val] as ItemInstance
		if inst == null:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null or cfg.max_durability <= 0:
			continue
		var loss: int = maxi(1, int(roundf(float(cfg.max_durability) * DEATH_DURABILITY_LOSS_RATIO)))
		inst.durability = maxi(0, inst.durability - loss)
		damaged_count += 1
		if inst.durability == 0:
			broken_names.append(cfg.display_name)
	return {"damaged_count": damaged_count, "broken_names": broken_names}


static func compute_repair_all_cost(record: CharacterRecord) -> int:
	var missing_total: int = 0
	for slot_key_val: Variant in record.equipped.keys():
		var inst: ItemInstance = record.equipped[slot_key_val] as ItemInstance
		if inst == null:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null or cfg.max_durability <= 0:
			continue
		if inst.durability < cfg.max_durability:
			missing_total += cfg.max_durability - inst.durability
	if missing_total <= 0:
		return 0
	return maxi(1, int(ceilf(float(missing_total) / DURABILITY_PER_GOLD)))


static func repair_all_equipped(record: CharacterRecord) -> Dictionary:
	var cost: int = compute_repair_all_cost(record)
	if cost <= 0:
		return {"ok": false, "reason": "All equipped gear is already at full durability"}
	if record.gold < cost:
		return {"ok": false, "reason": "Not enough Gold (need %dg, have %dg)" % [cost, record.gold]}

	record.gold -= cost
	for slot_key_val: Variant in record.equipped.keys():
		var inst: ItemInstance = record.equipped[slot_key_val] as ItemInstance
		if inst == null:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg != null and cfg.max_durability > 0:
			inst.durability = cfg.max_durability

	return {"ok": true, "cost": cost}


static func buy_item(record: CharacterRecord, item_id: String, target_bag_slot: int = -1) -> Dictionary:
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or cfg.buy_price <= 0:
		return {"ok": false, "reason": "Item is not for sale"}
	if record.gold < cfg.buy_price:
		return {"ok": false, "reason": "Not enough Gold (need %dg)" % cfg.buy_price}

	if target_bag_slot >= 0:
		ensure_bag_slot_indices(record)
		if target_bag_slot >= record.bag_capacity:
			return {"ok": false, "reason": "Invalid target bag slot."}
		var occ: ItemInstance = find_bag_item_at_slot(record, target_bag_slot)
		if occ == null:
			var new_inst: ItemInstance = _make_instance(record, cfg)
			new_inst.slot_index = target_bag_slot
			record.bag.append(new_inst)
			record.gold -= cfg.buy_price
			return {"ok": true, "item_name": cfg.display_name, "cost": cfg.buy_price, "slot_index": target_bag_slot}
		if occ.item_id == item_id and cfg.max_stack > 1 and occ.quantity < cfg.max_stack:
			occ.quantity += 1
			record.gold -= cfg.buy_price
			return {"ok": true, "item_name": cfg.display_name, "cost": cfg.buy_price, "slot_index": target_bag_slot}
		return {"ok": false, "reason": "Target bag slot is occupied."}

	var added: int = add_item(record, item_id, 1)
	if added <= 0:
		return {"ok": false, "reason": "Bag is full"}

	record.gold -= cfg.buy_price
	return {"ok": true, "item_name": cfg.display_name, "cost": cfg.buy_price}


static func sell_bag_item(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg != null and (cfg.is_quest_item or cfg.sell_value <= 0):
		return {"ok": false, "reason": "%s cannot be sold." % cfg.display_name}
	var value: int = maxi(1, cfg.sell_value) if cfg != null else 1
	var item_name: String = cfg.display_name if cfg != null else inst.item_id

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	record.gold += value
	return {"ok": true, "item_name": item_name, "gold_gained": value, "qty_sold": 1}


## Server-authoritative Bag slot move, atomic swap, stack merge (with overflow remainder), or Shift-split.
## Guardrail #1: Rejects if either from_slot or to_slot holds a Trade-staged UID; allocates fresh UID on split.
static func move_bag_slot(
	record: CharacterRecord,
	from_slot: int,
	to_slot: int,
	split_half: bool = false,
	locked_uids: Dictionary = {}
) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	ensure_bag_slot_indices(record)
	if from_slot < 0 or from_slot >= record.bag_capacity or to_slot < 0 or to_slot >= record.bag_capacity:
		return {"ok": false, "reason": "Invalid bag slot."}
	if from_slot == to_slot:
		return {"ok": false, "reason": "Same slot."}

	var from_inst: ItemInstance = find_bag_item_at_slot(record, from_slot)
	if from_inst == null:
		return {"ok": false, "reason": "Source slot is empty."}
	var to_inst: ItemInstance = find_bag_item_at_slot(record, to_slot)

	if locked_uids.has(from_inst.instance_uid) or (to_inst != null and locked_uids.has(to_inst.instance_uid)):
		return {"ok": false, "reason": "Cannot move an item staged in an active Trade."}

	var from_cfg: ItemConfig = ItemRegistry.get_item(from_inst.item_id)

	if split_half:
		if to_inst != null:
			return {"ok": false, "reason": "Split target slot must be empty."}
		if from_cfg == null or from_cfg.max_stack <= 1 or from_inst.quantity < 2:
			return {"ok": false, "reason": "Item cannot be split."}
		var split_qty: int = int(from_inst.quantity / 2)
		from_inst.quantity -= split_qty
		var split_inst: ItemInstance = ItemInstance.new()
		split_inst.instance_uid = record.allocate_item_uid()
		split_inst.item_id = from_inst.item_id
		split_inst.quantity = split_qty
		split_inst.durability = from_inst.durability
		split_inst.slot_index = to_slot
		record.bag.append(split_inst)
		return {"ok": true, "action": "split", "new_uid": split_inst.instance_uid, "split_qty": split_qty}

	if to_inst == null:
		from_inst.slot_index = to_slot
		return {"ok": true, "action": "move"}

	if to_inst.item_id == from_inst.item_id and from_cfg != null and from_cfg.max_stack > 1 and to_inst.quantity < from_cfg.max_stack:
		var space: int = from_cfg.max_stack - to_inst.quantity
		var take: int = mini(space, from_inst.quantity)
		to_inst.quantity += take
		from_inst.quantity -= take
		if from_inst.quantity <= 0:
			var f_idx: int = _find_bag_index(record, from_inst.instance_uid)
			if f_idx >= 0:
				record.bag.remove_at(f_idx)
		return {"ok": true, "action": "merge", "merged": take, "remainder": maxi(0, from_inst.quantity)}

	from_inst.slot_index = to_slot
	to_inst.slot_index = from_slot
	return {"ok": true, "action": "swap"}


## Server-authoritative Sanctuary Bank slot move, atomic swap, stack merge (with overflow), or Shift-split.
static func move_bank_slot(
	record: CharacterRecord,
	from_slot: int,
	to_slot: int,
	split_half: bool = false
) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	ensure_bank_slot_indices(record)
	if from_slot < 0 or from_slot >= record.bank_capacity or to_slot < 0 or to_slot >= record.bank_capacity:
		return {"ok": false, "reason": "Invalid vault slot."}
	if from_slot == to_slot:
		return {"ok": false, "reason": "Same slot."}

	var from_inst: ItemInstance = find_bank_item_at_slot(record, from_slot)
	if from_inst == null:
		return {"ok": false, "reason": "Source vault slot is empty."}
	var to_inst: ItemInstance = find_bank_item_at_slot(record, to_slot)
	var from_cfg: ItemConfig = ItemRegistry.get_item(from_inst.item_id)

	if split_half:
		if to_inst != null:
			return {"ok": false, "reason": "Split target slot must be empty."}
		if from_cfg == null or from_cfg.max_stack <= 1 or from_inst.quantity < 2:
			return {"ok": false, "reason": "Item cannot be split."}
		var split_qty: int = int(from_inst.quantity / 2)
		from_inst.quantity -= split_qty
		var split_inst: ItemInstance = ItemInstance.new()
		split_inst.instance_uid = record.allocate_item_uid()
		split_inst.item_id = from_inst.item_id
		split_inst.quantity = split_qty
		split_inst.durability = from_inst.durability
		split_inst.slot_index = to_slot
		record.bank_items.append(split_inst)
		return {"ok": true, "action": "split", "new_uid": split_inst.instance_uid, "split_qty": split_qty}

	if to_inst == null:
		from_inst.slot_index = to_slot
		return {"ok": true, "action": "move"}

	if to_inst.item_id == from_inst.item_id and from_cfg != null and from_cfg.max_stack > 1 and to_inst.quantity < from_cfg.max_stack:
		var space: int = from_cfg.max_stack - to_inst.quantity
		var take: int = mini(space, from_inst.quantity)
		to_inst.quantity += take
		from_inst.quantity -= take
		if from_inst.quantity <= 0:
			var f_idx: int = _find_bank_index(record, from_inst.instance_uid)
			if f_idx >= 0:
				record.bank_items.remove_at(f_idx)
		return {"ok": true, "action": "merge", "merged": take, "remainder": maxi(0, from_inst.quantity)}

	from_inst.slot_index = to_slot
	to_inst.slot_index = from_slot
	return {"ok": true, "action": "swap"}


## Destroys a confirmed bag item stack (refuses Quest items and Trade-staged items).
static func destroy_bag_item(
	record: CharacterRecord,
	instance_uid: int,
	locked_uids: Dictionary = {}
) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	if locked_uids.has(instance_uid):
		return {"ok": false, "reason": "Cannot destroy an item staged in an active Trade."}
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag."}
	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg != null and cfg.is_quest_item:
		return {"ok": false, "reason": "Quest items cannot be destroyed."}
	var qty: int = inst.quantity
	var name_str: String = cfg.display_name if cfg != null else inst.item_id
	record.bag.remove_at(bag_idx)
	return {"ok": true, "item_name": name_str, "quantity": qty}


## Sums equipment stat bonuses from all equipped proficient items that have > 0 durability.
## Broken items (durability == 0) or non-proficient items grant zero bonuses until repaired/swapped.
## Dual-Wield Offhand Daggers (Bandit/Trapper) contribute +35% offhand bonus_damage + full HP/DEF
## and unlock +9% attack speed ONLY while both mainhand and offhand daggers have > 0 durability.
static func compute_equipment_bonuses(record: CharacterRecord) -> Dictionary:
	var bonus_hp: float = 0.0
	var bonus_damage: float = 0.0
	var bonus_defense: float = 0.0
	var weapon_cfg: ItemConfig = null
	var offhand_weapon_cfg: ItemConfig = null

	# Resolve valid mainhand first so Offhand Dagger legality & durability are checked accurately.
	var mh_inst: ItemInstance = record.equipped.get("weapon", null) as ItemInstance
	if mh_inst != null:
		var mh_cfg: ItemConfig = ItemRegistry.get_item(mh_inst.item_id)
		if mh_cfg != null and (mh_cfg.max_durability <= 0 or mh_inst.durability > 0):
			if bool(can_class_equip(record.class_id, mh_cfg).get("ok", false)):
				weapon_cfg = mh_cfg

	for slot_key_val: Variant in record.equipped.keys():
		var slot_key: String = str(slot_key_val)
		var inst: ItemInstance = record.equipped[slot_key_val] as ItemInstance
		if inst == null:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null:
			continue
		if cfg.max_durability > 0 and inst.durability <= 0:
			continue

		if slot_key == "offhand" and cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
			# Guardrail: Offhand Dagger only activates for Bandit/Trapper when Mainhand is a valid non-broken Dagger.
			if (
				can_class_dual_wield_daggers(record.class_id)
				and weapon_cfg != null
				and weapon_cfg.weapon_type == ItemConfig.WeaponType.DAGGER
			):
				offhand_weapon_cfg = cfg
				bonus_hp += cfg.bonus_hp
				bonus_damage += cfg.bonus_damage * ItemConfig.DUAL_WIELD_OFFHAND_DMG_RATIO
				bonus_defense += cfg.bonus_defense
			continue

		if not bool(can_class_equip(record.class_id, cfg).get("ok", false)):
			continue
		bonus_hp += cfg.bonus_hp
		bonus_damage += cfg.bonus_damage
		bonus_defense += cfg.bonus_defense

	return {
		"hp": bonus_hp,
		"damage": bonus_damage,
		"defense": bonus_defense,
		"weapon_cfg": weapon_cfg,
		"offhand_weapon_cfg": offhand_weapon_cfg,
		"is_dual_wield": offhand_weapon_cfg != null,
	}


## Shared client/UI helper mirroring compute_equipment_bonuses() from serialized equipped payload dicts.
static func compute_equipped_payload_bonuses(equipped_dict: Dictionary, class_id: String) -> Dictionary:
	var bonus_hp: float = 0.0
	var bonus_damage: float = 0.0
	var bonus_defense: float = 0.0
	var weapon_cfg: ItemConfig = null
	var offhand_weapon_cfg: ItemConfig = null

	var raw_mh: Variant = equipped_dict.get("weapon", null)
	if raw_mh is Dictionary:
		var mh_inst: ItemInstance = ItemInstance.from_dict(raw_mh as Dictionary)
		var mh_cfg: ItemConfig = ItemRegistry.get_item(mh_inst.item_id)
		if mh_cfg != null and (mh_cfg.max_durability <= 0 or mh_inst.durability > 0):
			if class_id.is_empty() or bool(can_class_equip(class_id, mh_cfg).get("ok", false)):
				weapon_cfg = mh_cfg

	for slot_key_val: Variant in equipped_dict.keys():
		var slot_key: String = str(slot_key_val)
		var slot_val: Variant = equipped_dict[slot_key_val]
		if not (slot_val is Dictionary):
			continue
		var inst: ItemInstance = ItemInstance.from_dict(slot_val as Dictionary)
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null or (cfg.max_durability > 0 and inst.durability <= 0):
			continue
		if slot_key == "offhand" and cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
			if (
				can_class_dual_wield_daggers(class_id)
				and weapon_cfg != null
				and weapon_cfg.weapon_type == ItemConfig.WeaponType.DAGGER
			):
				offhand_weapon_cfg = cfg
				bonus_hp += cfg.bonus_hp
				bonus_damage += cfg.bonus_damage * ItemConfig.DUAL_WIELD_OFFHAND_DMG_RATIO
				bonus_defense += cfg.bonus_defense
			continue
		if not class_id.is_empty() and not bool(can_class_equip(class_id, cfg).get("ok", false)):
			continue
		bonus_hp += cfg.bonus_hp
		bonus_damage += cfg.bonus_damage
		bonus_defense += cfg.bonus_defense

	return {
		"hp": bonus_hp,
		"damage": bonus_damage,
		"defense": bonus_defense,
		"weapon_cfg": weapon_cfg,
		"offhand_weapon_cfg": offhand_weapon_cfg,
		"is_dual_wield": offhand_weapon_cfg != null,
	}


static func get_equipped_visual_ids(record: CharacterRecord) -> Dictionary:
	var ids: Dictionary = {}
	for slot_key: String in EQUIP_SLOT_ORDER:
		if record.equipped.has(slot_key):
			var inst: ItemInstance = record.equipped[slot_key] as ItemInstance
			if inst != null and not inst.item_id.is_empty():
				ids[slot_key] = inst.item_id
	return ids


static func count_item_in_bag(record: CharacterRecord, item_id: String) -> int:
	var total: int = 0
	for inst: ItemInstance in record.bag:
		if inst.item_id == item_id:
			total += inst.quantity
	return total


static func count_combat_potions_in_bag(record: CharacterRecord) -> int:
	var total: int = 0
	for inst: ItemInstance in record.bag:
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg != null and cfg.is_combat_potion() and cfg.heal_amount > 0.0:
			total += inst.quantity
	return total


## Returns highest passive gathering tool tier carried in bag:
## -1 = none carried, 0 = Vendor Baseline, 1 = Crafted Iron/Ashwood, 2 = Crafted Cobalt/Obsidian/Heartwood.
static func get_best_gathering_tool_tier(record: CharacterRecord, prof_id: String) -> int:
	if record == null or prof_id.is_empty():
		return -1
	var best: int = -1
	for inst: ItemInstance in record.bag:
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg != null and cfg.is_gathering_tool() and cfg.tool_profession_id == prof_id and cfg.tool_tier > best:
			best = cfg.tool_tier
	return best


## Checks BOTH Bag and Sanctuary Bank for a gathering tool of >= min_tier (anti-dupe guard for Slice 0.26 starter grants).
static func owns_gathering_tool_tier(record: CharacterRecord, prof_id: String, min_tier: int) -> bool:
	if record == null or prof_id.is_empty():
		return false
	for inst: ItemInstance in record.bag:
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg != null and cfg.is_gathering_tool() and cfg.tool_profession_id == prof_id and cfg.tool_tier >= min_tier:
			return true
	for b_inst: ItemInstance in record.bank_items:
		var b_cfg: ItemConfig = ItemRegistry.get_item(b_inst.item_id)
		if b_cfg != null and b_cfg.is_gathering_tool() and b_cfg.tool_profession_id == prof_id and b_cfg.tool_tier >= min_tier:
			return true
	return false


static func get_all_tool_tiers(record: CharacterRecord) -> Dictionary:
	var out: Dictionary = {"mining": -1, "logging": -1, "botany": -1, "skinning": -1, "fishing": -1}
	if record == null:
		return out
	for pid: String in CharacterRecord.GATHERING_PROFESSIONS:
		out[pid] = get_best_gathering_tool_tier(record, pid)
	return out


## Shared client/UI helper reading passive Tool Belt tiers (-1 = none, 0..2 = owned tier) from serialized inventory bag payload.
static func get_all_tool_tiers_from_payload(bag_arr: Array) -> Dictionary:
	var out: Dictionary = {"mining": -1, "logging": -1, "botany": -1, "skinning": -1, "fishing": -1}
	for entry_val: Variant in bag_arr:
		if not (entry_val is Dictionary):
			continue
		var iid: String = str((entry_val as Dictionary).get("item_id", ""))
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg != null and cfg.is_gathering_tool() and out.has(cfg.tool_profession_id):
			out[cfg.tool_profession_id] = maxi(int(out[cfg.tool_profession_id]), cfg.tool_tier)
	return out


## Learns a Recipe Discovery Scroll from bag (refuses without consuming if already learned!).
static func consume_recipe_scroll(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Scroll not found in bag."}
	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_recipe_scroll():
		return {"ok": false, "reason": "Item is not a Recipe Scroll."}
	var recipe: RecipeConfig = RecipeRegistry.get_recipe(cfg.unlocks_recipe_id)
	if recipe == null:
		return {"ok": false, "reason": "Unknown recipe unlocked by scroll."}
	if record.learned_recipes.has(recipe.recipe_id):
		return {"ok": false, "reason": "Already learned: %s." % recipe.display_name}

	record.learned_recipes.append(recipe.recipe_id)
	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)
	return {
		"ok": true,
		"recipe_id": recipe.recipe_id,
		"recipe_name": recipe.display_name,
		"prof_id": recipe.profession_id,
		"item_name": cfg.display_name,
	}


## Validates & consumes a Tinkering Gadget from bag (Field Repair Kit refuses if all gear is at 100%).
static func consume_gadget(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Gadget not found in bag."}
	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_gadget():
		return {"ok": false, "reason": "Item is not a Tinkering Gadget."}
	if cfg.gadget_kind == "field_repair_kit":
		if compute_repair_all_cost(record) <= 0:
			return {"ok": false, "reason": "All equipped gear is already at 100% durability."}

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)
	return {
		"ok": true,
		"gadget_kind": cfg.gadget_kind,
		"item_name": cfg.display_name,
	}


## Restores +35% max durability across all damaged equipped items anywhere (Field Repair Kit).
static func apply_field_repair_kit(record: CharacterRecord, restore_ratio: float = 0.35) -> Dictionary:
	var repaired_count: int = 0
	var total_restored: int = 0
	for slot_key_val: Variant in record.equipped.keys():
		var inst: ItemInstance = record.equipped[slot_key_val] as ItemInstance
		if inst == null:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null or cfg.max_durability <= 0 or inst.durability >= cfg.max_durability:
			continue
		var gain: int = maxi(1, int(ceilf(float(cfg.max_durability) * restore_ratio)))
		var before: int = inst.durability
		inst.durability = mini(cfg.max_durability, inst.durability + gain)
		if inst.durability > before:
			repaired_count += 1
			total_restored += (inst.durability - before)
	return {"repaired_count": repaired_count, "total_restored": total_restored}


static func remove_item_from_bag(record: CharacterRecord, item_id: String, quantity: int) -> bool:
	if quantity <= 0:
		return true
	if count_item_in_bag(record, item_id) < quantity:
		return false

	var remaining: int = quantity
	var idx: int = record.bag.size() - 1
	while idx >= 0 and remaining > 0:
		var inst: ItemInstance = record.bag[idx]
		if inst.item_id == item_id:
			var take: int = mini(inst.quantity, remaining)
			inst.quantity -= take
			remaining -= take
			if inst.quantity <= 0:
				record.bag.remove_at(idx)
		idx -= 1
	return remaining == 0


static func _find_bag_index(record: CharacterRecord, instance_uid: int) -> int:
	for i: int in range(record.bag.size()):
		if record.bag[i].instance_uid == instance_uid:
			return i
	return -1


static func _find_bank_index(record: CharacterRecord, instance_uid: int) -> int:
	for i: int in range(record.bank_items.size()):
		if record.bank_items[i].instance_uid == instance_uid:
			return i
	return -1


## Deposits a bag item into the player's personal 24-slot Sanctuary Bank (BoP items ARE allowed!).
## When target_bank_slot >= 0 (drag-drop), supports exact-slot deposit, stack merge, and atomic Bag <-> Bank swap.
static func deposit_to_bank(record: CharacterRecord, instance_uid: int, target_bank_slot: int = -1) -> Dictionary:
	ensure_bag_slot_indices(record)
	ensure_bank_slot_indices(record)
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}
	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown item"}

	if target_bank_slot >= 0:
		if target_bank_slot >= record.bank_capacity:
			return {"ok": false, "reason": "Invalid vault slot."}
		var occ: ItemInstance = find_bank_item_at_slot(record, target_bank_slot)
		if occ == null:
			record.bag.remove_at(bag_idx)
			inst.slot_index = target_bank_slot
			record.bank_items.append(inst)
			return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity, "action": "move"}
		if occ.item_id == inst.item_id and cfg.max_stack > 1 and occ.quantity < cfg.max_stack:
			var take: int = mini(cfg.max_stack - occ.quantity, inst.quantity)
			occ.quantity += take
			inst.quantity -= take
			if inst.quantity <= 0:
				record.bag.remove_at(bag_idx)
			return {"ok": true, "item_name": cfg.display_name, "moved": take, "action": "merge"}
		# Atomic Bag <-> Bank swap
		var src_bag_slot: int = inst.slot_index
		var occ_idx: int = _find_bank_index(record, occ.instance_uid)
		if occ_idx < 0:
			return {"ok": false, "reason": "Vault item mismatch."}
		record.bag.remove_at(bag_idx)
		record.bank_items.remove_at(occ_idx)
		inst.slot_index = target_bank_slot
		occ.slot_index = src_bag_slot
		record.bank_items.append(inst)
		record.bag.append(occ)
		return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity, "action": "swap"}

	if cfg.max_stack > 1:
		var remaining: int = inst.quantity
		var moved: int = 0
		for b_inst: ItemInstance in record.bank_items:
			if b_inst.item_id == inst.item_id and b_inst.quantity < cfg.max_stack:
				var space: int = cfg.max_stack - b_inst.quantity
				var take: int = mini(space, remaining)
				b_inst.quantity += take
				remaining -= take
				moved += take
				if remaining <= 0:
					break
		while remaining > 0 and record.bank_items.size() < record.bank_capacity:
			var free_b: int = _find_lowest_free_bank_slot(record, record.bank_capacity)
			if free_b < 0:
				break
			var chunk: int = mini(cfg.max_stack, remaining)
			var new_inst: ItemInstance = ItemInstance.new()
			new_inst.instance_uid = record.allocate_item_uid()
			new_inst.item_id = inst.item_id
			new_inst.quantity = chunk
			new_inst.durability = inst.durability
			new_inst.slot_index = free_b
			record.bank_items.append(new_inst)
			remaining -= chunk
			moved += chunk
		if moved <= 0:
			return {"ok": false, "reason": "Bank is full (%d/%d)" % [record.bank_items.size(), record.bank_capacity]}
		inst.quantity -= moved
		if inst.quantity <= 0:
			record.bag.remove_at(bag_idx)
		return {"ok": true, "item_name": cfg.display_name, "moved": moved}

	if record.bank_items.size() >= record.bank_capacity:
		return {"ok": false, "reason": "Bank is full (%d/%d)" % [record.bank_items.size(), record.bank_capacity]}
	var dest_b: int = _find_lowest_free_bank_slot(record, record.bank_capacity)
	record.bag.remove_at(bag_idx)
	inst.slot_index = dest_b
	record.bank_items.append(inst)
	return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity}


## Withdraws an item from the player's personal Sanctuary Bank back into their bag (auto-stacking).
## When target_bag_slot >= 0 (drag-drop), supports exact-slot withdraw, stack merge, and atomic Bank <-> Bag swap.
static func withdraw_from_bank(record: CharacterRecord, instance_uid: int, target_bag_slot: int = -1) -> Dictionary:
	ensure_bag_slot_indices(record)
	ensure_bank_slot_indices(record)
	var bank_idx: int = _find_bank_index(record, instance_uid)
	if bank_idx < 0:
		return {"ok": false, "reason": "Item not found in bank"}
	var inst: ItemInstance = record.bank_items[bank_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown item"}

	if target_bag_slot >= 0:
		if target_bag_slot >= record.bag_capacity:
			return {"ok": false, "reason": "Invalid bag slot."}
		var occ: ItemInstance = find_bag_item_at_slot(record, target_bag_slot)
		if occ == null:
			record.bank_items.remove_at(bank_idx)
			inst.slot_index = target_bag_slot
			record.bag.append(inst)
			return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity, "action": "move"}
		if occ.item_id == inst.item_id and cfg.max_stack > 1 and occ.quantity < cfg.max_stack:
			var take: int = mini(cfg.max_stack - occ.quantity, inst.quantity)
			occ.quantity += take
			inst.quantity -= take
			if inst.quantity <= 0:
				record.bank_items.remove_at(bank_idx)
			return {"ok": true, "item_name": cfg.display_name, "moved": take, "action": "merge"}
		# Atomic Bank <-> Bag swap
		var src_bank_slot: int = inst.slot_index
		var occ_idx: int = _find_bag_index(record, occ.instance_uid)
		if occ_idx < 0:
			return {"ok": false, "reason": "Bag item mismatch."}
		record.bank_items.remove_at(bank_idx)
		record.bag.remove_at(occ_idx)
		inst.slot_index = target_bag_slot
		occ.slot_index = src_bank_slot
		record.bag.append(inst)
		record.bank_items.append(occ)
		return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity, "action": "swap"}

	if cfg.max_stack > 1:
		var added: int = add_item(record, inst.item_id, inst.quantity)
		if added <= 0:
			return {"ok": false, "reason": "Bag is full (%d/%d)" % [record.bag.size(), record.bag_capacity]}
		inst.quantity -= added
		if inst.quantity <= 0:
			record.bank_items.remove_at(bank_idx)
		return {"ok": true, "item_name": cfg.display_name, "moved": added}

	if record.bag.size() >= record.bag_capacity:
		return {"ok": false, "reason": "Bag is full (%d/%d)" % [record.bag.size(), record.bag_capacity]}
	var dest_slot: int = _find_lowest_free_bag_slot(record, record.bag_capacity)
	record.bank_items.remove_at(bank_idx)
	inst.slot_index = dest_slot
	record.bag.append(inst)
	return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity}


static func deposit_gold_to_bank(record: CharacterRecord, amount: int) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "reason": "Enter a positive gold amount"}
	if record.gold < amount:
		return {"ok": false, "reason": "Not enough Gold in bag"}
	record.gold -= amount
	record.bank_gold += amount
	return {"ok": true, "amount": amount}


static func withdraw_gold_from_bank(record: CharacterRecord, amount: int) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "reason": "Enter a positive gold amount"}
	if record.bank_gold < amount:
		return {"ok": false, "reason": "Not enough Gold in bank"}
	record.bank_gold -= amount
	record.gold += amount
	return {"ok": true, "amount": amount}


## Simulates whether `incoming_items` (Array[ItemInstance]) will fit into `record.bag`
## after removing `outgoing_offers` (Dictionary{ instance_uid -> qty }). Used for atomic trade checks.
static func can_fit_trade_in_bag(
	record: CharacterRecord,
	outgoing_offers: Dictionary,
	incoming_items: Array[ItemInstance]
) -> bool:
	var sim_bag: Array[Dictionary] = []
	for inst: ItemInstance in record.bag:
		var rem_qty: int = inst.quantity - int(outgoing_offers.get(inst.instance_uid, 0))
		if rem_qty > 0:
			sim_bag.append({"item_id": inst.item_id, "qty": rem_qty})

	for inc: ItemInstance in incoming_items:
		var cfg: ItemConfig = ItemRegistry.get_item(inc.item_id)
		if cfg == null:
			return false
		var left: int = inc.quantity
		if cfg.max_stack > 1:
			for slot: Dictionary in sim_bag:
				if str(slot["item_id"]) == inc.item_id and int(slot["qty"]) < cfg.max_stack:
					var take: int = mini(cfg.max_stack - int(slot["qty"]), left)
					slot["qty"] = int(slot["qty"]) + take
					left -= take
					if left <= 0:
						break
		while left > 0:
			if sim_bag.size() >= record.bag_capacity:
				return false
			var chunk: int = mini(cfg.max_stack, left)
			sim_bag.append({"item_id": inc.item_id, "qty": chunk})
			left -= chunk
	return true
