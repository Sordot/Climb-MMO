class_name EnemySnapshot
extends RefCounted
## Authoritative server-to-client state snapshot for an enemy inside a Combat Wing layer.

var mob_uid: int = 0
var mob_id: String = ""
var position: Vector2 = Vector2.ZERO
var facing: int = 1
var hp: float = 0.0
var max_hp: float = 1.0
var ai_state: int = 0
var telegraph_progress: float = 0.0
var is_slowed: bool = false


func to_packet() -> Array:
	return [
		mob_uid,
		mob_id,
		position.x,
		position.y,
		facing,
		hp,
		max_hp,
		ai_state,
		telegraph_progress,
		is_slowed,
	]


static func from_packet(data: Array) -> EnemySnapshot:
	var snap: EnemySnapshot = EnemySnapshot.new()
	if data.size() < 10:
		return snap
	snap.mob_uid = int(data[0])
	snap.mob_id = str(data[1])
	snap.position = Vector2(float(data[2]), float(data[3]))
	snap.facing = int(data[4])
	snap.hp = float(data[5])
	snap.max_hp = float(data[6])
	snap.ai_state = int(data[7])
	snap.telegraph_progress = float(data[8])
	snap.is_slowed = bool(data[9])
	return snap
