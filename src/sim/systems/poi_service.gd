class_name PoiService
extends RefCounted
## Pure server-authoritative service for Explorer Caches and Lore Landmarks (Slice 0.14).
## Enforces pre-flight bag capacity validation before consuming cache cooldowns,
## and one-time Discovery XP on CharacterRecord.discovered_landmarks.


## Returns true if every { "item_id": String, "qty": int } entry can fit in `record.bag`
## without overflowing `record.bag_capacity` (accounting for stackable items).
static func can_fit_items_in_bag(record: CharacterRecord, planned_drops: Array[Dictionary]) -> bool:
	if record == null:
		return false
	# Track virtual free space on existing stacks by item_id.
	var free_stack_space: Dictionary = {}
	for inst: ItemInstance in record.bag:
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		var max_st: int = cfg.max_stack if cfg != null else 1
		if max_st > 1 and inst.quantity < max_st:
			free_stack_space[inst.item_id] = int(free_stack_space.get(inst.item_id, 0)) + (max_st - inst.quantity)

	var extra_slots_needed: int = 0
	for drop: Dictionary in planned_drops:
		var iid: String = str(drop.get("item_id", ""))
		var qty: int = maxi(0, int(drop.get("qty", 0)))
		if iid.is_empty() or qty <= 0:
			continue
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		var max_st: int = maxi(1, cfg.max_stack) if cfg != null else 1
		var rem: int = qty
		if max_st > 1 and free_stack_space.has(iid):
			var avail: int = int(free_stack_space[iid])
			var used: int = mini(avail, rem)
			rem -= used
			free_stack_space[iid] = avail - used
		if rem > 0:
			var slots_for_rem: int = int(ceili(float(rem) / float(max_st)))
			extra_slots_needed += slots_for_rem
			var leftover_in_last: int = slots_for_rem * max_st - rem
			if max_st > 1 and leftover_in_last > 0:
				free_stack_space[iid] = int(free_stack_space.get(iid, 0)) + leftover_in_last

	return (record.bag.size() + extra_slots_needed) <= record.bag_capacity


## Resolves opening an ExplorerCache. Validates combat/ghost/cooldown/bag-capacity BEFORE mutating state.
static func open_explorer_cache(
	record: CharacterRecord,
	cfg: ExplorerCacheConfig,
	in_combat: bool,
	remaining_cooldown: float,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if record == null or cfg == null:
		return {"ok": false, "reason": "Invalid cache."}
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot open caches while a Ghost."}
	if in_combat:
		return {"ok": false, "reason": "Cannot open Explorer Caches while in combat."}
	if remaining_cooldown > 0.05:
		return {"ok": false, "reason": "%s restocking in %ds." % [cfg.display_name, int(ceilf(remaining_cooldown))]}

	var planned: Array[Dictionary] = []
	for i: int in range(cfg.guaranteed_item_ids.size()):
		var iid: String = cfg.guaranteed_item_ids[i]
		var qty: int = cfg.guaranteed_item_qtys[i] if i < cfg.guaranteed_item_qtys.size() else 1
		if not iid.is_empty() and qty > 0:
			planned.append({"item_id": iid, "qty": qty})

	if not cfg.bonus_item_ids.is_empty():
		var b_idx: int = rng.randi_range(0, cfg.bonus_item_ids.size() - 1) if rng != null else randi_range(0, cfg.bonus_item_ids.size() - 1)
		var b_id: String = cfg.bonus_item_ids[b_idx]
		var b_qty: int = cfg.bonus_item_qtys[b_idx] if b_idx < cfg.bonus_item_qtys.size() else 1
		if not b_id.is_empty() and b_qty > 0:
			planned.append({"item_id": b_id, "qty": b_qty})

	# Guardrail: Check bag capacity BEFORE starting the 180s personal cooldown or granting gold.
	if not can_fit_items_in_bag(record, planned):
		return {"ok": false, "bag_full": true, "reason": "Bag is full! Make room before opening %s." % cfg.display_name}

	var g_min: int = maxi(0, cfg.gold_min)
	var g_max: int = maxi(g_min, cfg.gold_max)
	var gold_gained: int = rng.randi_range(g_min, g_max) if rng != null else randi_range(g_min, g_max)
	record.gold += gold_gained

	var granted_items: Array[Dictionary] = []
	for drop: Dictionary in planned:
		var iid: String = str(drop["item_id"])
		var qty: int = int(drop["qty"])
		var added: int = InventoryService.add_item(record, iid, qty)
		if added > 0:
			var icfg: ItemConfig = ItemRegistry.get_item(iid)
			granted_items.append({
				"item_id": iid,
				"name": icfg.display_name if icfg != null else iid,
				"qty": added,
			})

	return {
		"ok": true,
		"cache_name": cfg.display_name,
		"gold_gained": gold_gained,
		"items": granted_items,
		"cooldown_sec": cfg.personal_cooldown_sec,
	}


## Resolves inspecting a LoreLandmark. Grants one-time Discovery XP on first discovery and
## returns a read-only lore payload for NpcDialoguePanel.
static func inspect_landmark(record: CharacterRecord, cfg: LoreLandmarkConfig) -> Dictionary:
	if record == null or cfg == null:
		return {"ok": false, "reason": "Unknown landmark."}
	if record.is_ghost:
		return {"ok": false, "reason": "Reclaim your corpse before inspecting landmarks."}

	var already_discovered: bool = record.discovered_landmarks.has(cfg.landmark_id)
	var xp_gained: int = 0
	var leveled_up: bool = false
	if not already_discovered:
		record.discovered_landmarks.append(cfg.landmark_id)
		var xp_res: Dictionary = ProfessionService.award_character_xp(record, cfg.discovery_xp)
		xp_gained = int(xp_res.get("xp_gained", 0))
		leveled_up = bool(xp_res.get("leveled_up", false))

	return {
		"ok": true,
		"mode": "lore",
		"landmark_id": cfg.landmark_id,
		"title": cfg.title,
		"subtitle": cfg.subtitle,
		"lore_body": cfg.lore_body,
		"already_discovered": already_discovered,
		"discovery_xp_awarded": xp_gained,
		"leveled_up": leveled_up,
	}
