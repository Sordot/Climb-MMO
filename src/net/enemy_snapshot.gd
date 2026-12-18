class_name EnemySnapshot
extends RefCounted
## Authoritative server-to-client state snapshot for an enemy or Boss inside a Combat Wing or Dungeon.

## Telegraph kind: 0 = default (config), 1 = shockwave, 2 = charge, 3 = cavern tremor (room pulse), 4 = phase transition
var mob_uid: int = 0
var mob_id: String = ""
var position: Vector2 = Vector2.ZERO
var facing: int = 1
var hp: float = 0.0
var max_hp: float = 1.0
var ai_state: int = 0
var telegraph_progress: float = 0.0
var is_slowed: bool = false
var is_boss: bool = false
var boss_phase: int = 1
var telegraph_kind: int = 0
var target_peer_id: int = 0
var taunt_remaining: float = 0.0
var statuses: Array = []
var telegraph_aim_angle: float = 0.0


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
		is_boss,
		boss_phase,
		telegraph_kind,
		target_peer_id,
		taunt_remaining,
		statuses,
		telegraph_aim_angle,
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
	if data.size() >= 13:
		snap.is_boss = bool(data[10])
		snap.boss_phase = int(data[11])
		snap.telegraph_kind = int(data[12])
	if data.size() >= 16:
		snap.target_peer_id = int(data[13])
		snap.taunt_remaining = float(data[14])
		snap.statuses = data[15] as Array
	if data.size() >= 17:
		snap.telegraph_aim_angle = float(data[16])
	return snap
