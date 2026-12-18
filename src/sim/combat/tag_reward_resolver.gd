class_name TagRewardResolver
extends RefCounted
## Authoritative server resolver for 15% Shared Tagging, ±5 level XP gating,
## out-of-party & in-party anti-boosting, and per-player Personal Loot rolls.

const TAG_DAMAGE_THRESHOLD_RATIO: float = 0.15
const MAX_LEVEL_DELTA_FOR_XP: int = 5
const OVERLEVELED_ASSIST_VOID_RATIO: float = 0.50


## Resolves XP, Gold, and Personal Loot for every eligible peer present in the mob's wing.
## Returns Array[Dictionary]:
##   {peer_id, xp_gained, xp_void_reason, gold_gained, dropped_items (Array[{item_id, qty}])}
static func resolve_kill(
	mob_config: MobConfig,
	damage_by_peer: Dictionary,
	wing_peer_ids: Array[int],
	records_by_peer: Dictionary,
	party_service: PartyService
) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if mob_config == null or mob_config.max_hp <= 0.0:
		return results

	var required_tag_dmg: float = mob_config.max_hp * TAG_DAMAGE_THRESHOLD_RATIO
	var overlevel_void_dmg: float = mob_config.max_hp * OVERLEVELED_ASSIST_VOID_RATIO
	var mob_level: int = mob_config.level

	# Precompute combined damage per party and highest level per party present in this wing.
	var party_damage: Dictionary = {}
	var party_max_level_in_wing: Dictionary = {}
	for peer_id_val: Variant in damage_by_peer.keys():
		var pid: int = int(peer_id_val)
		var dmg: float = float(damage_by_peer[pid])
		var party_id: int = party_service.get_party_id(pid) if party_service != null else 0
		if party_id > 0:
			party_damage[party_id] = float(party_damage.get(party_id, 0.0)) + dmg

	for peer_id: int in wing_peer_ids:
		var rec: CharacterRecord = records_by_peer.get(peer_id, null) as CharacterRecord
		if rec == null or rec.is_ghost:
			continue
		var party_id: int = party_service.get_party_id(peer_id) if party_service != null else 0
		if party_id > 0:
			var prev_max: int = int(party_max_level_in_wing.get(party_id, 0))
			party_max_level_in_wing[party_id] = maxi(prev_max, rec.level)

	# Evaluate every alive, non-ghost player currently inside this wing.
	for peer_id: int in wing_peer_ids:
		var rec: CharacterRecord = records_by_peer.get(peer_id, null) as CharacterRecord
		if rec == null or rec.is_ghost:
			continue

		var party_id: int = party_service.get_party_id(peer_id) if party_service != null else 0
		var credit_damage: float = 0.0
		if party_id > 0:
			credit_damage = float(party_damage.get(party_id, 0.0))
		else:
			credit_damage = float(damage_by_peer.get(peer_id, 0.0))

		if credit_damage < required_tag_dmg:
			continue

		# Determine XP eligibility: ±5 levels + out-of-party >50% check + in-party overleveled check.
		var xp_gained: int = mob_config.xp_reward
		var xp_void_reason: String = ""

		if absi(rec.level - mob_level) > MAX_LEVEL_DELTA_FOR_XP:
			xp_gained = 0
			xp_void_reason = "No XP (outside ±5 levels)"
		elif party_id > 0 and (int(party_max_level_in_wing.get(party_id, rec.level)) - mob_level) > MAX_LEVEL_DELTA_FOR_XP:
			xp_gained = 0
			xp_void_reason = "XP voided (overleveled party member)"
		else:
			var out_of_party_overleveled_dmg: float = 0.0
			for contrib_val: Variant in damage_by_peer.keys():
				var contrib_id: int = int(contrib_val)
				if contrib_id == peer_id:
					continue
				var contrib_party: int = party_service.get_party_id(contrib_id) if party_service != null else 0
				if party_id > 0 and contrib_party == party_id:
					continue
				var contrib_rec: CharacterRecord = records_by_peer.get(contrib_id, null) as CharacterRecord
				if contrib_rec != null and (contrib_rec.level - mob_level) > MAX_LEVEL_DELTA_FOR_XP:
					out_of_party_overleveled_dmg += float(damage_by_peer[contrib_id])

			if out_of_party_overleveled_dmg > overlevel_void_dmg:
				xp_gained = 0
				xp_void_reason = "XP voided (overleveled assist)"

		# Roll independent Personal Loot (Gold + drop table entries).
		# Boss Personal Loot Rule: Roll non-Epic entries normally, then award 1 guaranteed
		# class-usable Epic BoP relic per qualifying player (falling back to all boss Epics).
		var gold_gained: int = randi_range(mob_config.gold_min, maxi(mob_config.gold_min, mob_config.gold_max))
		var dropped_items: Array[Dictionary] = []
		var boss_epic_all: Array[LootDropEntry] = []
		var boss_epic_usable: Array[LootDropEntry] = []
		for entry: LootDropEntry in mob_config.loot_table:
			if entry == null or entry.item == null:
				continue
			if mob_config.is_boss and entry.item.rarity == ItemConfig.Rarity.EPIC:
				boss_epic_all.append(entry)
				if bool(InventoryService.can_class_equip(rec.class_id, entry.item).get("ok", false)):
					boss_epic_usable.append(entry)
				continue
			if randf() <= entry.drop_chance:
				var qty: int = randi_range(maxi(1, entry.min_quantity), maxi(1, entry.max_quantity))
				dropped_items.append({
					"item_id": entry.item.item_id,
					"qty": qty,
				})

		if mob_config.is_boss and not boss_epic_all.is_empty():
			var pool: Array[LootDropEntry] = boss_epic_usable if not boss_epic_usable.is_empty() else boss_epic_all
			var chosen: LootDropEntry = pool[randi() % pool.size()]
			var c_qty: int = randi_range(maxi(1, chosen.min_quantity), maxi(1, chosen.max_quantity))
			dropped_items.append({
				"item_id": chosen.item.item_id,
				"qty": c_qty,
			})

		results.append({
			"peer_id": peer_id,
			"xp_gained": xp_gained,
			"xp_void_reason": xp_void_reason,
			"gold_gained": gold_gained,
			"dropped_items": dropped_items,
		})

	return results
