class_name TrapSnapshot
extends RefCounted
## Authoritative server-to-client snapshot for an active Trapper deployable (Bear Trap / Caltrops).

var trap_uid: int = 0
var owner_peer_id: int = 0
var trap_kind: String = "bear_trap"
var position: Vector2 = Vector2.ZERO
var radius: float = 22.0
var is_armed: bool = false
var lifetime_remaining: float = 10.0
var tint_color: Color = Color(0.95, 0.58, 0.24, 1.0)


func to_packet() -> Array:
	return [
		trap_uid,
		owner_peer_id,
		trap_kind,
		position.x,
		position.y,
		radius,
		is_armed,
		lifetime_remaining,
		tint_color.to_rgba32(),
	]


static func from_packet(data: Array) -> TrapSnapshot:
	var snap: TrapSnapshot = TrapSnapshot.new()
	if data.size() < 9:
		return snap
	snap.trap_uid = int(data[0])
	snap.owner_peer_id = int(data[1])
	snap.trap_kind = str(data[2])
	snap.position = Vector2(float(data[3]), float(data[4]))
	snap.radius = float(data[5])
	snap.is_armed = bool(data[6])
	snap.lifetime_remaining = float(data[7])
	snap.tint_color = Color.hex(int(data[8]))
	return snap
