class_name QuestService
extends RefCounted
## Pure server-authoritative Quest & Dialogue service (Slice 0.13).
## Validates prerequisites, level gates, active quest cap, objective progression,
## post-consumption bag capacity, and Choose-1 rewards.

const KNOWN_NPC_IDS: Array[String] = [
	"expedition_commander",
	"sanctuary_quartermaster",
	"sanctuary_vault",
]


static func is_quest_completed(record: CharacterRecord, quest_id: String) -> bool:
	if record == null or quest_id.is_empty():
		return false
	return record.completed_quests.has(quest_id)


static func is_quest_active(record: CharacterRecord, quest_id: String) -> bool:
	if record == null or quest_id.is_empty():
		return false
	return record.active_quests.has(quest_id)


static func is_quest_available(record: CharacterRecord, cfg: QuestConfig) -> bool:
	if record == null or cfg == null or cfg.quest_id.is_empty():
		return false
	if is_quest_active(record, cfg.quest_id) or is_quest_completed(record, cfg.quest_id):
		return false
	if record.level < maxi(1, cfg.min_level):
		return false
	for prereq_id: String in cfg.prerequisite_quest_ids:
		if not prereq_id.is_empty() and not is_quest_completed(record, prereq_id):
			return false
	return true


static func get_objective_progress(record: CharacterRecord, cfg: QuestConfig, obj_index: int) -> int:
	if record == null or cfg == null or obj_index < 0 or obj_index >= cfg.objectives.size():
		return 0
	var obj: QuestObjective = cfg.objectives[obj_index]
	if obj == null:
		return 0
	if obj.objective_type == QuestObjective.ObjectiveType.COLLECT_ITEM:
		var req_c: int = maxi(1, obj.required_count)
		var live_c: int = mini(req_c, InventoryService.count_item_in_bag(record, obj.target_id))
		if obj.sticky_progress and record.active_quests.has(cfg.quest_id):
			var c_entry: Dictionary = record.active_quests[cfg.quest_id] as Dictionary
			var c_prog: Array = c_entry.get("progress", []) as Array
			var stored_c: int = maxi(0, int(c_prog[obj_index])) if obj_index < c_prog.size() else 0
			return mini(req_c, maxi(stored_c, live_c))
		return live_c
	if not record.active_quests.has(cfg.quest_id):
		return 0
	var entry: Dictionary = record.active_quests[cfg.quest_id] as Dictionary
	var prog: Array = entry.get("progress", []) as Array
	if obj_index >= prog.size():
		return 0
	return mini(maxi(1, obj.required_count), maxi(0, int(prog[obj_index])))


static func is_quest_ready_to_turn_in(record: CharacterRecord, cfg: QuestConfig) -> bool:
	if record == null or cfg == null or not is_quest_active(record, cfg.quest_id):
		return false
	for i: int in range(cfg.objectives.size()):
		var obj: QuestObjective = cfg.objectives[i]
		if obj == null:
			continue
		if get_objective_progress(record, cfg, i) < maxi(1, obj.required_count):
			return false
	return true


## Returns highest-priority overhead/map quest marker for `npc_id`:
## "turnin" (gold ?) > "available" (gold !) > "in_progress" (silver ?) > "".
static func get_npc_marker_state(record: CharacterRecord, npc_id: String) -> String:
	if record == null or npc_id.is_empty():
		return ""
	var has_available: bool = false
	var has_in_progress: bool = false
	for cfg: QuestConfig in QuestRegistry.get_quests_for_npc(npc_id):
		if cfg == null:
			continue
		if cfg.turn_in_npc_id == npc_id and is_quest_active(record, cfg.quest_id):
			if is_quest_ready_to_turn_in(record, cfg):
				return "turnin"
			has_in_progress = true
		if cfg.giver_npc_id == npc_id and is_quest_available(record, cfg):
			has_available = true
	if has_available:
		return "available"
	if has_in_progress:
		return "in_progress"
	return ""


static func compute_all_npc_markers(record: CharacterRecord) -> Dictionary:
	var markers: Dictionary = {}
	if record == null:
		return markers
	var seen: Dictionary = {}
	for nid: String in KNOWN_NPC_IDS:
		seen[nid] = true
		markers[nid] = get_npc_marker_state(record, nid)
	for nid: String in DialogueRegistry.get_all_npc_ids():
		if not nid.is_empty() and not seen.has(nid):
			seen[nid] = true
			markers[nid] = get_npc_marker_state(record, nid)
	for cfg: QuestConfig in QuestRegistry.get_all_quests():
		if cfg == null:
			continue
		for nid: String in [cfg.giver_npc_id, cfg.turn_in_npc_id]:
			if not nid.is_empty() and not seen.has(nid):
				seen[nid] = true
				markers[nid] = get_npc_marker_state(record, nid)
	return markers


## Builds the authoritative dialogue + dynamically ordered quest list payload for an NPC.
## Quest ordering: Turn-In (?) first, Available (!) second, In-Progress (?) third.
static func build_npc_dialogue_payload(record: CharacterRecord, npc_id: String) -> Dictionary:
	var dlg: NpcDialogueConfig = DialogueRegistry.get_dialogue(npc_id)
	var turnin_rows: Array = []
	var avail_rows: Array = []
	var progress_rows: Array = []

	for cfg: QuestConfig in QuestRegistry.get_quests_for_npc(npc_id):
		if cfg == null:
			continue
		if cfg.turn_in_npc_id == npc_id and is_quest_active(record, cfg.quest_id):
			var ready: bool = is_quest_ready_to_turn_in(record, cfg)
			var row: Dictionary = _build_quest_row_dict(record, cfg, "turnin" if ready else "in_progress")
			if ready:
				turnin_rows.append(row)
			else:
				progress_rows.append(row)
		elif cfg.giver_npc_id == npc_id and is_quest_available(record, cfg):
			avail_rows.append(_build_quest_row_dict(record, cfg, "available"))

	var ordered_quests: Array = []
	ordered_quests.append_array(turnin_rows)
	ordered_quests.append_array(avail_rows)
	ordered_quests.append_array(progress_rows)

	var nodes_arr: Array = []
	if dlg != null:
		for n: DialogueNode in dlg.nodes:
			if n == null:
				continue
			var opts_arr: Array = []
			for o: DialogueOption in n.options:
				if o == null:
					continue
				opts_arr.append({
					"label": o.label,
					"next_node_id": o.next_node_id,
					"service_action": o.service_action,
				})
			nodes_arr.append({
				"node_id": n.node_id,
				"body_text": n.body_text,
				"options": opts_arr,
			})

	return {
		"npc_id": npc_id,
		"display_name": dlg.display_name if dlg != null else npc_id.replace("_", " ").capitalize(),
		"subtitle": dlg.subtitle if dlg != null else "",
		"greeting_node_id": dlg.greeting_node_id if dlg != null else "root",
		"nodes": nodes_arr,
		"quests": ordered_quests,
		"player_level": record.level if record != null else 1,
		"player_class_id": record.class_id if record != null else "knight",
	}


static func _build_quest_row_dict(record: CharacterRecord, cfg: QuestConfig, state_tag: String) -> Dictionary:
	var prog_arr: Array = []
	for i: int in range(cfg.objectives.size()):
		prog_arr.append(get_objective_progress(record, cfg, i))
	return {
		"quest_id": cfg.quest_id,
		"state": state_tag,
		"progress": prog_arr,
	}


static func accept_quest(record: CharacterRecord, quest_id: String, npc_id: String) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot accept quests while a Ghost."}
	var cfg: QuestConfig = QuestRegistry.get_quest(quest_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown quest."}
	if not npc_id.is_empty() and cfg.giver_npc_id != npc_id:
		return {"ok": false, "reason": "This NPC does not offer that quest."}
	if is_quest_completed(record, quest_id):
		return {"ok": false, "reason": "You have already completed %s." % cfg.title}
	if is_quest_active(record, quest_id):
		return {"ok": false, "reason": "Quest %s is already active." % cfg.title}
	if record.active_quests.size() >= CharacterRecord.MAX_ACTIVE_QUESTS:
		return {"ok": false, "reason": "Quest log is full (%d/%d)." % [record.active_quests.size(), CharacterRecord.MAX_ACTIVE_QUESTS]}
	if record.level < maxi(1, cfg.min_level):
		return {"ok": false, "reason": "Requires Level %d." % cfg.min_level}
	for prereq_id: String in cfg.prerequisite_quest_ids:
		if not prereq_id.is_empty() and not is_quest_completed(record, prereq_id):
			var p_cfg: QuestConfig = QuestRegistry.get_quest(prereq_id)
			var p_name: String = p_cfg.title if p_cfg != null else prereq_id
			return {"ok": false, "reason": "Requires completing '%s' first." % p_name}

	# Slice 0.26: One-time accept_grant_items (T0 tools + starter reagents) with anti-dupe & atomic bag-space check.
	var to_grant: Array[Dictionary] = []
	var grant_qty_by_id: Dictionary = {}
	var grant_order: Array[String] = []
	var already_granted_starters: bool = record.granted_quest_starter_ids.has(quest_id)
	if not already_granted_starters and not cfg.accept_grant_items.is_empty():
		for raw_iid: String in cfg.accept_grant_items:
			var iid: String = raw_iid.strip_edges()
			if iid.is_empty():
				continue
			var icfg: ItemConfig = ItemRegistry.get_item(iid)
			if icfg == null:
				continue
			if icfg.is_gathering_tool():
				# Skip granting a tool tier the player already owns in Bag OR Sanctuary Bank.
				if InventoryService.owns_gathering_tool_tier(record, icfg.tool_profession_id, icfg.tool_tier):
					continue
				if grant_qty_by_id.has(iid):
					continue
				grant_qty_by_id[iid] = 1
				grant_order.append(iid)
			else:
				if not grant_qty_by_id.has(iid):
					grant_order.append(iid)
				grant_qty_by_id[iid] = int(grant_qty_by_id.get(iid, 0)) + 1
		for giid: String in grant_order:
			to_grant.append({"item_id": giid, "qty": int(grant_qty_by_id[giid])})

	if not to_grant.is_empty() and not _can_fit_rewards_after_consume(record, {}, to_grant):
		return {"ok": false, "reason": "Bag is full — free inventory space to receive starter quest items."}

	var granted_accept_items: Array[Dictionary] = []
	for g_entry: Dictionary in to_grant:
		var g_iid: String = str(g_entry["item_id"])
		var g_qty: int = int(g_entry["qty"])
		var added: int = InventoryService.add_item(record, g_iid, g_qty)
		if added > 0:
			var g_cfg: ItemConfig = ItemRegistry.get_item(g_iid)
			granted_accept_items.append({
				"item_id": g_iid,
				"qty": added,
				"name": g_cfg.display_name if g_cfg != null else g_iid,
			})
	if not cfg.accept_grant_items.is_empty() and not already_granted_starters:
		record.granted_quest_starter_ids.append(quest_id)

	var prog: Array[int] = []
	for _i: int in range(cfg.objectives.size()):
		prog.append(0)
	record.active_quests[quest_id] = {"progress": prog}
	# Immediately sync (and latch sticky_progress) any COLLECT_ITEM objectives against items already in the bag.
	sync_collect_objectives(record)
	return {
		"ok": true,
		"quest_id": quest_id,
		"title": cfg.title,
		"granted_accept_items": granted_accept_items,
	}


static func abandon_quest(record: CharacterRecord, quest_id: String) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	if not is_quest_active(record, quest_id):
		return {"ok": false, "reason": "Quest is not currently active."}
	var cfg: QuestConfig = QuestRegistry.get_quest(quest_id)
	record.active_quests.erase(quest_id)
	return {"ok": true, "quest_id": quest_id, "title": cfg.title if cfg != null else quest_id}


static func complete_quest(
	record: CharacterRecord,
	quest_id: String,
	npc_id: String,
	selected_choice_index: int = -1
) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	if record.is_ghost:
		return {"ok": false, "reason": "Cannot complete quests while a Ghost."}
	var cfg: QuestConfig = QuestRegistry.get_quest(quest_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown quest."}
	if not npc_id.is_empty() and cfg.turn_in_npc_id != npc_id:
		return {"ok": false, "reason": "Speak with %s to turn in this quest." % DialogueRegistry.get_npc_display_name(cfg.turn_in_npc_id)}
	if not is_quest_active(record, quest_id):
		return {"ok": false, "reason": "Quest is not active."}

	# Live-sync COLLECT_ITEM progress before verifying completion.
	sync_collect_objectives(record)
	if not is_quest_ready_to_turn_in(record, cfg):
		return {"ok": false, "reason": "Quest objectives are not yet complete."}

	var chosen_reward: QuestRewardEntry = null
	if not cfg.choice_items.is_empty():
		if selected_choice_index < 0 or selected_choice_index >= cfg.choice_items.size():
			return {"ok": false, "reason": "Select one reward item before completing this quest."}
		chosen_reward = cfg.choice_items[selected_choice_index]

	# Build consumption map (for COLLECT_ITEM objectives with consume_on_turn_in = true).
	var to_consume: Dictionary = {}
	for obj: QuestObjective in cfg.objectives:
		if obj != null and obj.objective_type == QuestObjective.ObjectiveType.COLLECT_ITEM and obj.consume_on_turn_in:
			var req: int = maxi(1, obj.required_count)
			to_consume[obj.target_id] = int(to_consume.get(obj.target_id, 0)) + req

	for c_iid_val: Variant in to_consume.keys():
		var c_iid: String = str(c_iid_val)
		if InventoryService.count_item_in_bag(record, c_iid) < int(to_consume[c_iid]):
			return {"ok": false, "reason": "Required quest items are missing from your bag."}

	# Build incoming reward item list.
	var rewards_to_grant: Array[Dictionary] = []
	for g_rew: QuestRewardEntry in cfg.guaranteed_items:
		if g_rew != null and not g_rew.item_id.is_empty() and g_rew.quantity > 0:
			rewards_to_grant.append({"item_id": g_rew.item_id, "qty": g_rew.quantity})
	if chosen_reward != null and not chosen_reward.item_id.is_empty() and chosen_reward.quantity > 0:
		rewards_to_grant.append({"item_id": chosen_reward.item_id, "qty": chosen_reward.quantity})

	# Atomic post-consumption bag-space check before mutating record.
	if not _can_fit_rewards_after_consume(record, to_consume, rewards_to_grant):
		return {"ok": false, "reason": "Bag is full — free inventory space before completing this quest."}

	# Mutate atomically: consume turn-in items -> grant items -> grant gold & XP -> mark completed.
	for c_iid_val: Variant in to_consume.keys():
		var c_iid: String = str(c_iid_val)
		InventoryService.remove_item_from_bag(record, c_iid, int(to_consume[c_iid]))

	var granted_items: Array[Dictionary] = []
	for rew: Dictionary in rewards_to_grant:
		var iid: String = str(rew["item_id"])
		var qty: int = int(rew["qty"])
		var added: int = InventoryService.add_item(record, iid, qty)
		if added > 0:
			granted_items.append({"item_id": iid, "qty": added})

	if cfg.reward_gold > 0:
		record.gold += cfg.reward_gold

	var xp_res: Dictionary = ProfessionService.award_character_xp(record, cfg.reward_xp)

	var prof_xp_gained: Array[Dictionary] = []
	for p_key_val: Variant in cfg.reward_prof_xp.keys():
		var p_id: String = str(p_key_val)
		var p_amt: int = int(cfg.reward_prof_xp[p_key_val])
		if not p_id.is_empty() and p_amt > 0:
			var pres: Dictionary = ProfessionService.add_profession_xp(record, p_id, p_amt)
			prof_xp_gained.append({
				"prof_id": p_id,
				"xp": p_amt,
				"leveled_up": bool(pres.get("leveled_up", false)),
				"new_level": int(pres.get("level", 1)),
			})

	record.active_quests.erase(quest_id)
	if not record.completed_quests.has(quest_id):
		record.completed_quests.append(quest_id)

	# Re-sync any other active COLLECT_ITEM quests in case consumed or rewarded items affected them.
	sync_collect_objectives(record)

	return {
		"ok": true,
		"quest_id": quest_id,
		"title": cfg.title,
		"xp_gained": int(xp_res["xp_gained"]),
		"leveled_up": bool(xp_res["leveled_up"]),
		"gold_gained": cfg.reward_gold,
		"granted_items": granted_items,
		"prof_xp_gained": prof_xp_gained,
	}


static func _can_fit_rewards_after_consume(
	record: CharacterRecord,
	to_consume: Dictionary,
	rewards_to_grant: Array[Dictionary]
) -> bool:
	if rewards_to_grant.is_empty():
		return true
	var rem_consume: Dictionary = to_consume.duplicate()
	var sim_bag: Array[Dictionary] = []
	for inst: ItemInstance in record.bag:
		var q: int = inst.quantity
		var c_left: int = int(rem_consume.get(inst.item_id, 0))
		if c_left > 0:
			var take: int = mini(q, c_left)
			q -= take
			rem_consume[inst.item_id] = c_left - take
		if q > 0:
			sim_bag.append({"item_id": inst.item_id, "qty": q})

	for rew: Dictionary in rewards_to_grant:
		var iid: String = str(rew["item_id"])
		var left: int = int(rew["qty"])
		var cfg: ItemConfig = ItemRegistry.get_item(iid)
		if cfg == null:
			return false
		if cfg.max_stack > 1:
			for slot: Dictionary in sim_bag:
				if str(slot["item_id"]) == iid and int(slot["qty"]) < cfg.max_stack:
					var take: int = mini(cfg.max_stack - int(slot["qty"]), left)
					slot["qty"] = int(slot["qty"]) + take
					left -= take
					if left <= 0:
						break
		while left > 0:
			if sim_bag.size() >= record.bag_capacity:
				return false
			var chunk: int = mini(cfg.max_stack, left)
			sim_bag.append({"item_id": iid, "qty": chunk})
			left -= chunk
	return true


## Credits KILL_MOB objectives for `mob_id`. Returns list of objective update summaries.
static func advance_kill_objective(record: CharacterRecord, mob_id: String) -> Array[Dictionary]:
	return _advance_counter_objective(record, QuestObjective.ObjectiveType.KILL_MOB, mob_id, 1)


## Credits CRAFT_ITEM objectives for `recipe_id`. Returns list of objective update summaries.
static func advance_craft_objective(record: CharacterRecord, recipe_id: String) -> Array[Dictionary]:
	return _advance_counter_objective(record, QuestObjective.ObjectiveType.CRAFT_ITEM, recipe_id, 1)


## Credits TALK_TO_NPC objectives when speaking to `npc_id`. Returns list of objective update summaries.
static func advance_talk_objective(record: CharacterRecord, npc_id: String) -> Array[Dictionary]:
	return _advance_counter_objective(record, QuestObjective.ObjectiveType.TALK_TO_NPC, npc_id, 1)


static func _advance_counter_objective(
	record: CharacterRecord,
	obj_type: QuestObjective.ObjectiveType,
	target_id: String,
	delta_amt: int
) -> Array[Dictionary]:
	var updates: Array[Dictionary] = []
	if record == null or target_id.is_empty() or delta_amt <= 0 or record.active_quests.is_empty():
		return updates

	for qid_val: Variant in record.active_quests.keys():
		var qid: String = str(qid_val)
		var cfg: QuestConfig = QuestRegistry.get_quest(qid)
		if cfg == null:
			continue
		var entry: Dictionary = record.active_quests[qid] as Dictionary
		var prog: Array = entry.get("progress", []) as Array
		while prog.size() < cfg.objectives.size():
			prog.append(0)
		var was_ready: bool = is_quest_ready_to_turn_in(record, cfg)
		var changed_any: bool = false
		for i: int in range(cfg.objectives.size()):
			var obj: QuestObjective = cfg.objectives[i]
			if obj == null or obj.objective_type != obj_type or obj.target_id != target_id:
				continue
			var req: int = maxi(1, obj.required_count)
			var cur: int = int(prog[i])
			if cur < req:
				var next_val: int = mini(req, cur + delta_amt)
				prog[i] = next_val
				changed_any = true
				entry["progress"] = prog
				var now_ready: bool = is_quest_ready_to_turn_in(record, cfg)
				updates.append({
					"quest_id": qid,
					"title": cfg.title,
					"obj_label": obj.get_display_label(),
					"count": next_val,
					"required": req,
					"just_ready": now_ready and not was_ready,
				})
		if changed_any:
			entry["progress"] = prog
			record.active_quests[qid] = entry
	return updates


## Live-syncs all active COLLECT_ITEM objective counts against the player's current bag.
## Returns true if any active objective count changed.
static func sync_collect_objectives(record: CharacterRecord) -> bool:
	if record == null or record.active_quests.is_empty():
		return false
	var any_changed: bool = false
	for qid_val: Variant in record.active_quests.keys():
		var qid: String = str(qid_val)
		var cfg: QuestConfig = QuestRegistry.get_quest(qid)
		if cfg == null:
			continue
		var entry: Dictionary = record.active_quests[qid] as Dictionary
		var prog: Array = entry.get("progress", []) as Array
		while prog.size() < cfg.objectives.size():
			prog.append(0)
		for i: int in range(cfg.objectives.size()):
			var obj: QuestObjective = cfg.objectives[i]
			if obj == null or obj.objective_type != QuestObjective.ObjectiveType.COLLECT_ITEM:
				continue
			var req: int = maxi(1, obj.required_count)
			var live_cnt: int = mini(req, InventoryService.count_item_in_bag(record, obj.target_id))
			var next_cnt: int = maxi(int(prog[i]), live_cnt) if obj.sticky_progress else live_cnt
			if int(prog[i]) != next_cnt:
				prog[i] = next_cnt
				any_changed = true
		entry["progress"] = prog
		record.active_quests[qid] = entry
	return any_changed
