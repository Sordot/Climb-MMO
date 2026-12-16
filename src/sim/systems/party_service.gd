class_name PartyService
extends RefCounted
## Server-authoritative Phase 0 party membership, leader controls, and Invite -> Accept/Decline service.
## Enforces the 3-player maximum cap (Phase 4 dungeon spec) and keeps the 1-click Dev Party Up shortcut.

const MAX_PARTY_SIZE: int = 3
const INVITE_TTL_MSEC: int = 30000

var _next_party_id: int = 1
## party_id (int) -> Array[int] of peer_ids
var _parties: Dictionary = {}
## party_id (int) -> leader peer_id (int)
var _party_leaders: Dictionary = {}
## peer_id (int) -> party_id (int)
var _peer_to_party: Dictionary = {}
## invitee_peer_id (int) -> Dictionary{ "inviter_id": int, "party_id": int, "expires_msec": int }
var _pending_invites: Dictionary = {}


func get_party_id(peer_id: int) -> int:
	if _peer_to_party.has(peer_id):
		return int(_peer_to_party[peer_id])
	return 0


func get_party_leader(party_id: int) -> int:
	if _party_leaders.has(party_id):
		return int(_party_leaders[party_id])
	return 0


func get_leader_for_peer(peer_id: int) -> int:
	return get_party_leader(get_party_id(peer_id))


func is_leader(peer_id: int) -> bool:
	var pid: int = get_party_id(peer_id)
	return pid > 0 and get_party_leader(pid) == peer_id


func get_party_members(peer_id: int) -> Array[int]:
	var pid: int = get_party_id(peer_id)
	if pid == 0 or not _parties.has(pid):
		return []
	var result: Array[int] = []
	var members: Array = _parties[pid] as Array
	for member_val: Variant in members:
		result.append(int(member_val))
	return result


func is_in_party(peer_id: int) -> bool:
	return get_party_id(peer_id) > 0


## Sends a real party invite from inviter_id to target_id (creating a party for inviter if solo).
func send_invite(inviter_id: int, target_id: int) -> Dictionary:
	if inviter_id <= 0 or target_id <= 0 or inviter_id == target_id:
		return {"ok": false, "reason": "Invalid party invite target."}
	if is_in_party(target_id):
		return {"ok": false, "reason": "P%d is already in a party." % target_id}

	var pid: int = get_party_id(inviter_id)
	if pid > 0:
		if not is_leader(inviter_id):
			return {"ok": false, "reason": "Only the Party Leader can invite players."}
		var members: Array = _parties[pid] as Array
		if members.size() >= MAX_PARTY_SIZE:
			return {"ok": false, "reason": "Party is full (%d/%d)." % [members.size(), MAX_PARTY_SIZE]}

	var now_msec: int = Time.get_ticks_msec()
	if _pending_invites.has(target_id):
		var existing: Dictionary = _pending_invites[target_id] as Dictionary
		if int(existing.get("expires_msec", 0)) > now_msec:
			return {"ok": false, "reason": "P%d already has a pending party invite." % target_id}

	_pending_invites[target_id] = {
		"inviter_id": inviter_id,
		"party_id": pid,
		"expires_msec": now_msec + INVITE_TTL_MSEC,
	}
	return {"ok": true, "inviter_id": inviter_id, "target_id": target_id}


func accept_invite(invitee_id: int) -> Dictionary:
	if not _pending_invites.has(invitee_id):
		return {"ok": false, "reason": "No active party invite."}
	var invite: Dictionary = _pending_invites[invitee_id] as Dictionary
	_pending_invites.erase(invitee_id)

	if Time.get_ticks_msec() > int(invite.get("expires_msec", 0)):
		return {"ok": false, "reason": "Party invite expired."}
	if is_in_party(invitee_id):
		return {"ok": false, "reason": "You are already in a party."}

	var inviter_id: int = int(invite["inviter_id"])
	var pid: int = get_party_id(inviter_id)
	if pid == 0:
		pid = _next_party_id
		_next_party_id += 1
		_parties[pid] = [inviter_id]
		_party_leaders[pid] = inviter_id
		_peer_to_party[inviter_id] = pid

	var members: Array = _parties[pid] as Array
	if members.size() >= MAX_PARTY_SIZE:
		return {"ok": false, "reason": "Party is now full (%d/%d)." % [members.size(), MAX_PARTY_SIZE]}

	members.append(invitee_id)
	_peer_to_party[invitee_id] = pid
	return {
		"ok": true,
		"party_id": pid,
		"inviter_id": inviter_id,
		"members": get_party_members(invitee_id),
	}


func decline_invite(invitee_id: int) -> Dictionary:
	if not _pending_invites.has(invitee_id):
		return {"ok": false}
	var invite: Dictionary = _pending_invites[invitee_id] as Dictionary
	_pending_invites.erase(invitee_id)
	return {"ok": true, "inviter_id": int(invite["inviter_id"])}


func kick_member(leader_id: int, target_id: int) -> Dictionary:
	var pid: int = get_party_id(leader_id)
	if pid == 0 or not is_leader(leader_id):
		return {"ok": false, "reason": "Only the Party Leader can kick members."}
	if target_id == leader_id or get_party_id(target_id) != pid:
		return {"ok": false, "reason": "Target is not in your party."}

	var affected: Array[int] = leave_party(target_id)
	return {"ok": true, "kicked_id": target_id, "affected": affected}


## Dev convenience: joins the first open party with room (< MAX_PARTY_SIZE), or creates a new one.
func join_or_create_dev_party(peer_id: int) -> int:
	var existing_id: int = get_party_id(peer_id)
	if existing_id > 0:
		return existing_id

	for pid_variant: Variant in _parties.keys():
		var pid: int = int(pid_variant)
		var members: Array = _parties[pid] as Array
		if members.size() < MAX_PARTY_SIZE:
			members.append(peer_id)
			_peer_to_party[peer_id] = pid
			return pid

	var new_id: int = _next_party_id
	_next_party_id += 1
	_parties[new_id] = [peer_id]
	_party_leaders[new_id] = peer_id
	_peer_to_party[peer_id] = new_id
	return new_id


func leave_party(peer_id: int) -> Array[int]:
	var pid: int = get_party_id(peer_id)
	if pid == 0:
		return []

	_peer_to_party.erase(peer_id)
	var affected: Array[int] = [peer_id]
	if _parties.has(pid):
		var members: Array = _parties[pid] as Array
		members.erase(peer_id)
		for remaining_val: Variant in members:
			affected.append(int(remaining_val))
		if members.is_empty():
			_parties.erase(pid)
			_party_leaders.erase(pid)
		elif int(_party_leaders.get(pid, 0)) == peer_id:
			_party_leaders[pid] = int(members[0])
	return affected


func remove_peer(peer_id: int) -> Array[int]:
	_pending_invites.erase(peer_id)
	var stale: Array[int] = []
	for inv_val: Variant in _pending_invites.keys():
		var inv_peer: int = int(inv_val)
		var d: Dictionary = _pending_invites[inv_peer] as Dictionary
		if int(d.get("inviter_id", 0)) == peer_id:
			stale.append(inv_peer)
	for inv_peer: int in stale:
		_pending_invites.erase(inv_peer)
	return leave_party(peer_id)
