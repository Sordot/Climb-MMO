class_name PartyService
extends RefCounted
## Server-authoritative Phase 0 party membership stub.
## Supports simple 1-click Party Up / Leave Party (max 3 players per Phase 4 dungeon spec)
## so grouped players automatically sync into the same combat wing instance.

const MAX_PARTY_SIZE: int = 3

var _next_party_id: int = 1
## party_id (int) -> Array[int] of peer_ids
var _parties: Dictionary = {}
## peer_id (int) -> party_id (int)
var _peer_to_party: Dictionary = {}


func get_party_id(peer_id: int) -> int:
	if _peer_to_party.has(peer_id):
		return int(_peer_to_party[peer_id])
	return 0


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
	return affected


func remove_peer(peer_id: int) -> Array[int]:
	return leave_party(peer_id)
