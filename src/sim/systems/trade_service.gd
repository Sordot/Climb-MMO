class_name TradeService
extends RefCounted
## Server-authoritative player-to-player trade manager (Slice 0.6c).
## Enforces BoP rejection, two-step Lock Offer -> Confirm Trade, atomic bag-slot & ownership
## validation, and anti-dupe locks via is_peer_in_trade().

const TRADE_INITIATE_MAX_DIST_PX: float = 140.0
const TRADE_BREAK_MAX_DIST_PX: float = 165.0
const REQUEST_TTL_MSEC: int = 25000


class TradeSession extends RefCounted:
	var trade_id: int = 0
	var peer_a: int = 0
	var peer_b: int = 0
	## instance_uid (int) -> quantity (int)
	var offers_a: Dictionary = {}
	var offers_b: Dictionary = {}
	var gold_a: int = 0
	var gold_b: int = 0
	var locked_a: bool = false
	var locked_b: bool = false
	var confirmed_a: bool = false
	var confirmed_b: bool = false

	func get_other_peer(peer_id: int) -> int:
		return peer_b if peer_id == peer_a else peer_a

	func reset_locks() -> void:
		locked_a = false
		locked_b = false
		confirmed_a = false
		confirmed_b = false


var _next_trade_id: int = 1
## trade_id -> TradeSession
var _sessions: Dictionary = {}
## peer_id -> trade_id
var _peer_to_trade: Dictionary = {}
## target_peer_id -> { "requester_id": int, "expires_msec": int }
var _pending_requests: Dictionary = {}


func is_peer_in_trade(peer_id: int) -> bool:
	return _peer_to_trade.has(peer_id)


func get_session_for_peer(peer_id: int) -> TradeSession:
	if not _peer_to_trade.has(peer_id):
		return null
	var tid: int = int(_peer_to_trade[peer_id])
	return _sessions.get(tid, null) as TradeSession


func get_peer_offered_uids(peer_id: int) -> Dictionary:
	var sess: TradeSession = get_session_for_peer(peer_id)
	if sess == null:
		return {}
	return sess.offers_a if peer_id == sess.peer_a else sess.offers_b


func get_all_sessions() -> Array[TradeSession]:
	var out: Array[TradeSession] = []
	for s_val: Variant in _sessions.values():
		if s_val is TradeSession:
			out.append(s_val as TradeSession)
	return out


func send_request(requester_id: int, target_id: int) -> Dictionary:
	if requester_id <= 0 or target_id <= 0 or requester_id == target_id:
		return {"ok": false, "reason": "Invalid trade target."}
	if is_peer_in_trade(requester_id):
		return {"ok": false, "reason": "You are already in a trade."}
	if is_peer_in_trade(target_id):
		return {"ok": false, "reason": "P%d is already trading." % target_id}

	var now_msec: int = Time.get_ticks_msec()
	if _pending_requests.has(target_id):
		var ex: Dictionary = _pending_requests[target_id] as Dictionary
		if int(ex.get("expires_msec", 0)) > now_msec:
			return {"ok": false, "reason": "P%d already has a pending trade request." % target_id}

	_pending_requests[target_id] = {
		"requester_id": requester_id,
		"expires_msec": now_msec + REQUEST_TTL_MSEC,
	}
	return {"ok": true, "requester_id": requester_id, "target_id": target_id}


func accept_request(target_id: int) -> Dictionary:
	if not _pending_requests.has(target_id):
		return {"ok": false, "reason": "No active trade request."}
	var req: Dictionary = _pending_requests[target_id] as Dictionary
	_pending_requests.erase(target_id)
	if Time.get_ticks_msec() > int(req.get("expires_msec", 0)):
		return {"ok": false, "reason": "Trade request expired."}

	var requester_id: int = int(req["requester_id"])
	if is_peer_in_trade(requester_id) or is_peer_in_trade(target_id):
		return {"ok": false, "reason": "One of the players is already in a trade."}

	var session: TradeSession = TradeSession.new()
	session.trade_id = _next_trade_id
	_next_trade_id += 1
	session.peer_a = requester_id
	session.peer_b = target_id
	_sessions[session.trade_id] = session
	_peer_to_trade[requester_id] = session.trade_id
	_peer_to_trade[target_id] = session.trade_id
	return {"ok": true, "session": session}


func decline_request(target_id: int) -> Dictionary:
	if not _pending_requests.has(target_id):
		return {"ok": false}
	var req: Dictionary = _pending_requests[target_id] as Dictionary
	_pending_requests.erase(target_id)
	return {"ok": true, "requester_id": int(req["requester_id"])}


func set_offer_item(peer_id: int, record: CharacterRecord, instance_uid: int, quantity: int) -> Dictionary:
	var session: TradeSession = get_session_for_peer(peer_id)
	if session == null or record == null:
		return {"ok": false, "reason": "Not in an active trade."}

	var inst: ItemInstance = _find_bag_item(record, instance_uid)
	if inst == null:
		return {"ok": false, "reason": "Item not found in bag."}
	var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
	if cfg == null:
		return {"ok": false, "reason": "Unknown item."}
	if cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP:
		return {"ok": false, "reason": "Cannot trade [Bind on Pickup] item: %s!" % cfg.display_name}

	var offers: Dictionary = session.offers_a if peer_id == session.peer_a else session.offers_b
	var clamped_qty: int = clampi(quantity, 0, inst.quantity)
	if clamped_qty <= 0:
		offers.erase(instance_uid)
	else:
		if not offers.has(instance_uid) and offers.size() >= 6:
			return {"ok": false, "reason": "Trade offer is limited to 6 stacks."}
		offers[instance_uid] = clamped_qty

	session.reset_locks()
	return {"ok": true, "session": session}


func set_offer_gold(peer_id: int, record: CharacterRecord, amount: int) -> Dictionary:
	var session: TradeSession = get_session_for_peer(peer_id)
	if session == null or record == null:
		return {"ok": false, "reason": "Not in an active trade."}
	var clamped: int = clampi(amount, 0, record.gold)
	if peer_id == session.peer_a:
		session.gold_a = clamped
	else:
		session.gold_b = clamped
	session.reset_locks()
	return {"ok": true, "session": session}


func toggle_lock(peer_id: int) -> Dictionary:
	var session: TradeSession = get_session_for_peer(peer_id)
	if session == null:
		return {"ok": false, "reason": "Not in an active trade."}
	if peer_id == session.peer_a:
		session.locked_a = not session.locked_a
		if not session.locked_a:
			session.confirmed_a = false
			session.confirmed_b = false
	else:
		session.locked_b = not session.locked_b
		if not session.locked_b:
			session.confirmed_a = false
			session.confirmed_b = false
	return {"ok": true, "session": session}


func confirm_trade(peer_id: int, rec_a: CharacterRecord, rec_b: CharacterRecord) -> Dictionary:
	var session: TradeSession = get_session_for_peer(peer_id)
	if session == null:
		return {"ok": false, "reason": "Not in an active trade."}
	if not (session.locked_a and session.locked_b):
		return {"ok": false, "reason": "Both players must Lock Offer before confirming."}

	if peer_id == session.peer_a:
		session.confirmed_a = true
	else:
		session.confirmed_b = true

	if not (session.confirmed_a and session.confirmed_b):
		return {"ok": true, "completed": false, "session": session}

	# Atomic validation of ownership, BoP, gold, and free bag slots on both records!
	var check_a: Dictionary = _build_transfer_list(rec_a, session.offers_a, session.gold_a)
	if not bool(check_a["ok"]):
		session.reset_locks()
		return {"ok": false, "reason": str(check_a["reason"]), "session": session}
	var check_b: Dictionary = _build_transfer_list(rec_b, session.offers_b, session.gold_b)
	if not bool(check_b["ok"]):
		session.reset_locks()
		return {"ok": false, "reason": str(check_b["reason"]), "session": session}

	var from_a: Array[ItemInstance] = []
	for item_val: Variant in (check_a["items"] as Array):
		if item_val is ItemInstance:
			from_a.append(item_val as ItemInstance)
	var from_b: Array[ItemInstance] = []
	for item_val: Variant in (check_b["items"] as Array):
		if item_val is ItemInstance:
			from_b.append(item_val as ItemInstance)

	if not InventoryService.can_fit_trade_in_bag(rec_a, session.offers_a, from_b):
		session.reset_locks()
		return {"ok": false, "reason": "P%d does not have enough free bag slots." % session.peer_a, "session": session}
	if not InventoryService.can_fit_trade_in_bag(rec_b, session.offers_b, from_a):
		session.reset_locks()
		return {"ok": false, "reason": "P%d does not have enough free bag slots." % session.peer_b, "session": session}

	# Commit atomic swap.
	_remove_offered_items(rec_a, session.offers_a)
	_remove_offered_items(rec_b, session.offers_b)
	_deliver_trade_items(rec_a, from_b)
	_deliver_trade_items(rec_b, from_a)

	rec_a.gold = rec_a.gold - session.gold_a + session.gold_b
	rec_b.gold = rec_b.gold - session.gold_b + session.gold_a

	var peer_a: int = session.peer_a
	var peer_b: int = session.peer_b
	_destroy_session(session)
	return {"ok": true, "completed": true, "peer_a": peer_a, "peer_b": peer_b}


func cancel_trade_for_peer(peer_id: int, reason: String = "Trade cancelled.") -> Dictionary:
	_pending_requests.erase(peer_id)
	var stale_reqs: Array[int] = []
	for tgt_val: Variant in _pending_requests.keys():
		var tgt: int = int(tgt_val)
		var d: Dictionary = _pending_requests[tgt] as Dictionary
		if int(d.get("requester_id", 0)) == peer_id:
			stale_reqs.append(tgt)
	for tgt: int in stale_reqs:
		_pending_requests.erase(tgt)

	var session: TradeSession = get_session_for_peer(peer_id)
	if session == null:
		return {"cancelled": false}
	var peer_a: int = session.peer_a
	var peer_b: int = session.peer_b
	_destroy_session(session)
	return {"cancelled": true, "peer_a": peer_a, "peer_b": peer_b, "reason": reason}


func export_session_payload(session: TradeSession, viewer_peer_id: int, rec_a: CharacterRecord, rec_b: CharacterRecord) -> Dictionary:
	var viewer_is_a: bool = (viewer_peer_id == session.peer_a)
	var my_rec: CharacterRecord = rec_a if viewer_is_a else rec_b
	var other_rec: CharacterRecord = rec_b if viewer_is_a else rec_a
	var my_offers: Dictionary = session.offers_a if viewer_is_a else session.offers_b
	var other_offers: Dictionary = session.offers_b if viewer_is_a else session.offers_a
	return {
		"trade_id": session.trade_id,
		"partner_peer_id": session.peer_b if viewer_is_a else session.peer_a,
		"my_offers": _serialize_offers(my_rec, my_offers),
		"partner_offers": _serialize_offers(other_rec, other_offers),
		"my_gold": session.gold_a if viewer_is_a else session.gold_b,
		"partner_gold": session.gold_b if viewer_is_a else session.gold_a,
		"my_locked": session.locked_a if viewer_is_a else session.locked_b,
		"partner_locked": session.locked_b if viewer_is_a else session.locked_a,
		"my_confirmed": session.confirmed_a if viewer_is_a else session.confirmed_b,
		"partner_confirmed": session.confirmed_b if viewer_is_a else session.confirmed_a,
	}


func _serialize_offers(record: CharacterRecord, offers: Dictionary) -> Array:
	var arr: Array = []
	if record == null:
		return arr
	for uid_val: Variant in offers.keys():
		var uid: int = int(uid_val)
		var qty: int = int(offers[uid])
		var inst: ItemInstance = _find_bag_item(record, uid)
		if inst != null and qty > 0:
			var d: Dictionary = inst.to_dict()
			d["quantity"] = mini(qty, inst.quantity)
			arr.append(d)
	return arr


func _build_transfer_list(record: CharacterRecord, offers: Dictionary, gold_offer: int) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "Character record unavailable."}
	if gold_offer < 0 or record.gold < gold_offer:
		return {"ok": false, "reason": "Insufficient Gold for trade."}

	var items: Array[ItemInstance] = []
	for uid_val: Variant in offers.keys():
		var uid: int = int(uid_val)
		var qty: int = int(offers[uid])
		if qty <= 0:
			continue
		var inst: ItemInstance = _find_bag_item(record, uid)
		if inst == null or inst.quantity < qty:
			return {"ok": false, "reason": "Offered item no longer in bag."}
		var cfg: ItemConfig = ItemRegistry.get_item(inst.item_id)
		if cfg == null or cfg.is_bop or cfg.bind_type == ItemConfig.BindType.BOP:
			return {"ok": false, "reason": "Bind on Pickup items cannot be traded."}
		var copy: ItemInstance = inst.duplicate_instance()
		copy.quantity = qty
		items.append(copy)
	return {"ok": true, "items": items}


func _remove_offered_items(record: CharacterRecord, offers: Dictionary) -> void:
	for uid_val: Variant in offers.keys():
		var uid: int = int(uid_val)
		var qty: int = int(offers[uid])
		for i: int in range(record.bag.size() - 1, -1, -1):
			if record.bag[i].instance_uid == uid:
				record.bag[i].quantity -= qty
				if record.bag[i].quantity <= 0:
					record.bag.remove_at(i)
				break


func _deliver_trade_items(record: CharacterRecord, incoming: Array[ItemInstance]) -> void:
	for inc: ItemInstance in incoming:
		var cfg: ItemConfig = ItemRegistry.get_item(inc.item_id)
		if cfg != null and cfg.max_stack > 1:
			InventoryService.add_item(record, inc.item_id, inc.quantity)
		else:
			var granted: ItemInstance = inc.duplicate_instance()
			granted.instance_uid = record.allocate_item_uid()
			record.bag.append(granted)


func _destroy_session(session: TradeSession) -> void:
	_peer_to_trade.erase(session.peer_a)
	_peer_to_trade.erase(session.peer_b)
	_sessions.erase(session.trade_id)


static func _find_bag_item(record: CharacterRecord, instance_uid: int) -> ItemInstance:
	for inst: ItemInstance in record.bag:
		if inst.instance_uid == instance_uid:
			return inst
	return null
