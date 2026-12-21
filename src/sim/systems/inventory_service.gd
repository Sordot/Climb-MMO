class_name InventoryService
extends RefCounted
## Pure server-authoritative inventory, equipment, durability, potion, and vendor service.

const EQUIP_SLOT_ORDER: Array[String] = ["weapon", "offhand", "helm", "chest", "legs", "boots"]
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
				record.bag.append(inst)
				notices.append("Unequipped %s to Bag (not usable by %s)." % [cfg.display_name, record.class_id.capitalize()])
			elif record.bank_items.size() < record.bank_capacity:
				record.equipped.erase(slot_key)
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
				record.bag.append(oh_inst)
			elif oh_inst != null and record.bank_items.size() < record.bank_capacity:
				record.equipped.erase("offhand")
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


## Adds up to `quantity` of `item_id` into `record.bag`, stacking where allowed.
## Returns the actual quantity added.
static func add_item(record: CharacterRecord, item_id: String, quantity: int = 1) -> int:
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or quantity <= 0:
		return 0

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

	# 2. Create new stacks/instances in free bag slots.
	while remaining > 0 and record.bag.size() < record.bag_capacity:
		var chunk: int = mini(cfg.max_stack, remaining)
		var inst: ItemInstance = ItemInstance.new()
		inst.instance_uid = record.allocate_item_uid()
		inst.item_id = item_id
		inst.quantity = chunk
		inst.durability = cfg.max_durability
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
	if (record.bag.size() - 1 + items_returning) > record.bag_capacity:
		var blk_lbl: String = "offhand" if extra_slot_key == "offhand" else "two-handed weapon"
		return {"ok": false, "reason": "Bag is full — free 1 slot to unequip %s" % blk_lbl}

	record.bag.remove_at(bag_idx)
	record.equipped[slot_key] = inst

	if not extra_slot_key.is_empty():
		record.equipped.erase(extra_slot_key)

	if prev_equipped != null:
		record.bag.insert(bag_idx, prev_equipped)
		if extra_unequipped != null:
			record.bag.append(extra_unequipped)
	elif extra_unequipped != null:
		record.bag.insert(bag_idx, extra_unequipped)

	return {"ok": true, "item_name": cfg.display_name, "slot": slot_key}


static func unequip_slot(record: CharacterRecord, slot_key: String) -> Dictionary:
	if not record.equipped.has(slot_key):
		return {"ok": false, "reason": "Slot is empty"}

	# Guardrail: Unequipping Mainhand while an Offhand Dagger is equipped atomically unequips both
	# so a player can never be left holding an Offhand-only Dagger.
	var extra_oh_dagger: ItemInstance = null
	if slot_key == "weapon" and record.equipped.has("offhand"):
		var oh_inst: ItemInstance = record.equipped["offhand"] as ItemInstance
		var oh_cfg: ItemConfig = ItemRegistry.get_item(oh_inst.item_id) if oh_inst != null else null
		if oh_cfg != null and oh_cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
			extra_oh_dagger = oh_inst

	var needed_slots: int = 2 if extra_oh_dagger != null else 1
	if (record.bag.size() + needed_slots) > record.bag_capacity:
		var msg: String = "Bag needs 2 free slots to unequip Dual Daggers" if extra_oh_dagger != null else "Bag is full"
		return {"ok": false, "reason": msg}

	var inst: ItemInstance = record.equipped[slot_key] as ItemInstance
	record.equipped.erase(slot_key)
	record.bag.append(inst)
	if extra_oh_dagger != null:
		record.equipped.erase("offhand")
		record.bag.append(extra_oh_dagger)
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	return {"ok": true, "item_name": cfg.display_name if cfg != null else inst.item_id}


## Consumes one Health Potion (either by preferred UID or first consumable in bag).
static func consume_potion(record: CharacterRecord, preferred_uid: int = 0) -> Dictionary:
	var bag_idx: int = -1
	if preferred_uid > 0:
		bag_idx = _find_bag_index(record, preferred_uid)
	else:
		for i: int in range(record.bag.size()):
			var cfg_check: ItemConfig = ItemRegistry.get_item(record.bag[i].item_id)
			if cfg_check != null and cfg_check.item_type == ItemConfig.ItemType.CONSUMABLE and cfg_check.heal_amount > 0.0:
				bag_idx = i
				break

	if bag_idx < 0:
		return {"ok": false, "reason": "No Health Potion in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or cfg.item_type != ItemConfig.ItemType.CONSUMABLE or cfg.heal_amount <= 0.0:
		return {"ok": false, "reason": "Item is not a healing consumable"}

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	return {
		"ok": true,
		"heal_amount": cfg.heal_amount,
		"restore_mana_amount": cfg.restore_mana_amount,
		"cleanses_hostile_dots": cfg.cleanses_hostile_dots,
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


static func buy_item(record: CharacterRecord, item_id: String) -> Dictionary:
	var cfg: ItemConfig = ItemRegistry.get_item(item_id)
	if cfg == null or cfg.buy_price <= 0:
		return {"ok": false, "reason": "Item is not for sale"}
	if record.gold < cfg.buy_price:
		return {"ok": false, "reason": "Not enough Gold (need %dg)" % cfg.buy_price}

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
	var value: int = cfg.sell_value if cfg != null else 1
	var item_name: String = cfg.display_name if cfg != null else inst.item_id

	inst.quantity -= 1
	if inst.quantity <= 0:
		record.bag.remove_at(bag_idx)

	record.gold += value
	return {"ok": true, "item_name": item_name, "gold_gained": value}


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
static func deposit_to_bank(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}
	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown item"}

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
			var chunk: int = mini(cfg.max_stack, remaining)
			var new_inst: ItemInstance = ItemInstance.new()
			new_inst.instance_uid = record.allocate_item_uid()
			new_inst.item_id = inst.item_id
			new_inst.quantity = chunk
			new_inst.durability = inst.durability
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
	record.bag.remove_at(bag_idx)
	record.bank_items.append(inst)
	return {"ok": true, "item_name": cfg.display_name, "moved": inst.quantity}


## Withdraws an item from the player's personal Sanctuary Bank back into their bag (auto-stacking).
static func withdraw_from_bank(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bank_idx: int = _find_bank_index(record, instance_uid)
	if bank_idx < 0:
		return {"ok": false, "reason": "Item not found in bank"}
	var inst: ItemInstance = record.bank_items[bank_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown item"}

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
	record.bank_items.remove_at(bank_idx)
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
