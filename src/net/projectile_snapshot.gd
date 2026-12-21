class_name ProjectileSnapshot
extends RefCounted
## Authoritative server-to-client snapshot for an active projectile or ground shockwave.
## Wire format keeps exact 8-element packet length; bits 2..5 of flags pack 4-bit VisualKind (0..15).

var proj_uid: int = 0
var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var radius: float = 7.0
var is_enemy: bool = false
var is_ground_wave: bool = false
var visual_kind: int = 0
var tint_color: Color = Color.WHITE


func to_packet() -> Array:
	var flags: int = 0
	if is_enemy:
		flags |= 1 << 0
	if is_ground_wave:
		flags |= 1 << 1
	flags |= (visual_kind & 0xF) << 2
	return [
		proj_uid,
		position.x,
		position.y,
		velocity.x,
		velocity.y,
		radius,
		flags,
		tint_color.to_rgba32(),
	]


static func from_packet(data: Array) -> ProjectileSnapshot:
	var snap: ProjectileSnapshot = ProjectileSnapshot.new()
	if data.size() < 8:
		return snap
	snap.proj_uid = int(data[0])
	snap.position = Vector2(float(data[1]), float(data[2]))
	snap.velocity = Vector2(float(data[3]), float(data[4]))
	snap.radius = float(data[5])
	var flags: int = int(data[6])
	snap.is_enemy = (flags & (1 << 0)) != 0
	snap.is_ground_wave = (flags & (1 << 1)) != 0
	snap.visual_kind = (flags >> 2) & 0xF
	snap.tint_color = Color.hex(int(data[7]))
	return snap
