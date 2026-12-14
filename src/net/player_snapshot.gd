class_name PlayerSnapshot
extends RefCounted
## Authoritative server-to-client state snapshot for a single player inside a zone layer.

var peer_id: int = 0
var ack_seq: int = 0
var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var state: int = 0
var facing: int = 1
var is_auto_running: bool = false
var auto_run_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_cooldown: float = 0.0
var dodge_direction: int = 1
var drop_through_timer: float = 0.0
var mantle_elapsed: float = 0.0
var mantle_start_pos: Vector2 = Vector2.ZERO
var mantle_target_pos: Vector2 = Vector2.ZERO
var crouched: bool = false
var ledge_opportunity: bool = false
var level: int = 1


func to_packet() -> Array:
	var flags: int = 0
	if is_auto_running:
		flags |= 1 << 0
	if crouched:
		flags |= 1 << 1
	if ledge_opportunity:
		flags |= 1 << 2

	return [
		peer_id,
		ack_seq,
		position.x,
		position.y,
		velocity.x,
		velocity.y,
		state,
		facing,
		flags,
		auto_run_timer,
		dodge_timer,
		dodge_cooldown,
		dodge_direction,
		drop_through_timer,
		mantle_elapsed,
		mantle_start_pos.x,
		mantle_start_pos.y,
		mantle_target_pos.x,
		mantle_target_pos.y,
		level,
	]


static func from_packet(data: Array) -> PlayerSnapshot:
	var snap: PlayerSnapshot = PlayerSnapshot.new()
	if data.size() < 20:
		return snap

	snap.peer_id = int(data[0])
	snap.ack_seq = int(data[1])
	snap.position = Vector2(float(data[2]), float(data[3]))
	snap.velocity = Vector2(float(data[4]), float(data[5]))
	snap.state = int(data[6])
	snap.facing = int(data[7])
	var flags: int = int(data[8])
	snap.is_auto_running = (flags & (1 << 0)) != 0
	snap.crouched = (flags & (1 << 1)) != 0
	snap.ledge_opportunity = (flags & (1 << 2)) != 0
	snap.auto_run_timer = float(data[9])
	snap.dodge_timer = float(data[10])
	snap.dodge_cooldown = float(data[11])
	snap.dodge_direction = int(data[12])
	snap.drop_through_timer = float(data[13])
	snap.mantle_elapsed = float(data[14])
	snap.mantle_start_pos = Vector2(float(data[15]), float(data[16]))
	snap.mantle_target_pos = Vector2(float(data[17]), float(data[18]))
	snap.level = int(data[19])
	return snap
