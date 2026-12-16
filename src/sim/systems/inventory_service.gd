class_name InventoryService
extends RefCounted
## Pure server-authoritative inventory, equipment, durability, potion, and vendor service.

const EQUIP_SLOT_ORDER: Array[String] = ["weapon", "offhand", "helm", "chest", "legs", "boots"]
const DEATH_DURABILITY_LOSS_RATIO: float = 0.20
const DURABILITY_PER_GOLD: float = 5.0


static func grant_starter_kit(record: CharacterRecord) -> void:
	var blade_cfg: ItemConfig = ItemRegistry.get_item("starter_blade")
	if blade_cfg != null:
		var blade: ItemInstance = ItemInstance.new()
		blade.instance_uid = record.allocate_item_uid()
		blade.item_id = blade_cfg.item_id
		blade.quantity = 1
		blade.durability = blade_cfg.max_durability
		record.equipped["weapon"] = blade

	var tunic_cfg: ItemConfig = ItemRegistry.get_item("starter_tunic")
	if tunic_cfg != null:
		var tunic: ItemInstance = ItemInstance.new()
		tunic.instance_uid = record.allocate_item_uid()
		tunic.item_id = tunic_cfg.item_id
		tunic.quantity = 1
		tunic.durability = tunic_cfg.max_durability
		record.equipped["chest"] = tunic

	add_item(record, "health_potion", 2)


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


static func equip_from_bag(record: CharacterRecord, instance_uid: int) -> Dictionary:
	var bag_idx: int = _find_bag_index(record, instance_uid)
	if bag_idx < 0:
		return {"ok": false, "reason": "Item not found in bag"}

	var inst: ItemInstance = record.bag[bag_idx]
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null or not cfg.is_equippable():
		return {"ok": false, "reason": "Item cannot be equipped"}

	var slot_key: String = cfg.get_slot_key()
	var prev_equipped: ItemInstance = record.equipped.get(slot_key, null) as ItemInstance
	record.bag.remove_at(bag_idx)
	record.equipped[slot_key] = inst

	if prev_equipped != null:
		record.bag.insert(bag_idx, prev_equipped)

	return {"ok": true, "item_name": cfg.display_name, "slot": slot_key}


static func unequip_slot(record: CharacterRecord, slot_key: String) -> Dictionary:
	if not record.equipped.has(slot_key):
		return {"ok": false, "reason": "Slot is empty"}
	if record.bag.size() >= record.bag_capacity:
		return {"ok": false, "reason": "Bag is full"}

	var inst: ItemInstance = record.equipped[slot_key] as ItemInstance
	record.equipped.erase(slot_key)
	record.bag.append(inst)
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

	return {"ok": true, "heal_amount": cfg.heal_amount, "item_name": cfg.display_name}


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


## Sums equipment stat bonuses from all equipped items that have > 0 durability.
## Broken items (durability == 0) grant zero stat bonuses until repaired.
static func compute_equipment_bonuses(record: CharacterRecord) -> Dictionary:
	var bonus_hp: float = 0.0
	var bonus_damage: float = 0.0
	var bonus_defense: float = 0.0

	for slot_key_val: Variant in record.equipped.keys():
		var inst: ItemInstance = record.equipped[slot_key_val] as ItemInstance
		if inst == null:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null:
			continue
		if cfg.max_durability > 0 and inst.durability <= 0:
			continue
		bonus_hp += cfg.bonus_hp
		bonus_damage += cfg.bonus_damage
		bonus_defense += cfg.bonus_defense

	return {
		"hp": bonus_hp,
		"damage": bonus_damage,
		"defense": bonus_defense,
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
