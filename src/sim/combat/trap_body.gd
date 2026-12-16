class_name TrapBody
extends RefCounted
## Server-authoritative ground deployable (Bear Trap / Caltrops) scoped strictly inside
## one CombatZoneRuntime SubViewport. Auto-despawns on trigger, expiry, cap overflow (max 3),
## or owner leaving the instance / disconnecting.

var trap_uid: int = 0
var owner_peer_id: int = 0
var trap_kind: String = "bear_trap" # "bear_trap" | "caltrops"
var position: Vector2 = Vector2.ZERO
var radius: float = 22.0
var arm_remaining: float = 0.5
var lifetime_remaining: float = 18.0
var burst_damage: float = 34.0
var tick_interval_sec: float = 0.0
var tick_damage: float = 0.0
var applies_status_ids: Array[String] = []
var tint_color: Color = Color(0.95, 0.58, 0.24, 1.0)
var power_mult: float = 1.0
var is_heavy: bool = true
var alive: bool = true

## Per-mob tick cooldown for persistent hazard patches (caltrops): mob_uid -> remaining_sec
var mob_tick_cooldowns: Dictionary = {}


func is_armed() -> bool:
	return arm_remaining <= 0.0


func to_snapshot() -> TrapSnapshot:
	var snap: TrapSnapshot = TrapSnapshot.new()
	snap.trap_uid = trap_uid
	snap.owner_peer_id = owner_peer_id
	snap.trap_kind = trap_kind
	snap.position = position
	snap.radius = radius
	snap.is_armed = is_armed()
	snap.lifetime_remaining = lifetime_remaining
	snap.tint_color = tint_color
	return snap
