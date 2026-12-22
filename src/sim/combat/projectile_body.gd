class_name ProjectileBody
extends RefCounted
## Lightweight server-authoritative projectile / ground shockwave simulated inside a SubViewport World2D.

enum VisualKind {
	AUTO = 0,
	ARROW = 1,
	WIZARD_ARCANE_BOLT = 2,
	MYSTIC_SPIRIT_BOLT = 3,
	PYROCLASM_FIREBALL = 4,
	CURSE_HEX = 5,
	SOUL_SIPHON = 6,
	ENEMY_VENOM = 7,
	GROUND_WAVE = 8,
	TINKER_BOMB = 9,
}

var proj_uid: int = 0
var owner_peer_id: int = 0
var owner_mob_uid: int = 0
var is_enemy: bool = false
var is_ground_wave: bool = false
var visual_kind: int = VisualKind.AUTO

var position: Vector2 = Vector2.ZERO
var spawn_origin: Vector2 = Vector2.ZERO
var first_tick: bool = true
var velocity: Vector2 = Vector2.ZERO
var radius: float = 7.0
var hitbox_half_size: Vector2 = Vector2(7.0, 7.0)
var max_travel: float = 420.0
var traveled: float = 0.0
## Gravity-curved ballistic fields (0.0 for all linear projectiles; 980.0 for Shale Blast Bomb).
var gravity: float = 0.0
var elapsed_time: float = 0.0
var max_flight_time: float = 0.0
var collide_one_way_descending: bool = false
var detonate_as_bomb: bool = false

var damage: float = 20.0
var knockback: Vector2 = Vector2(120.0, -50.0)
var knockback_hitstun_sec: float = 0.22
var stagger_duration: float = 0.0
var splash_radius: float = 0.0
var is_heavy: bool = false
var skill_id: String = ""
var threat_multiplier: float = 1.0
var applies_status_ids: Array[String] = []
var status_power_mult: float = 1.0
var siphon_heal_amount: float = 0.0
var siphon_ally_range: float = 0.0
var tint_color: Color = Color.WHITE
var hit_targets: Dictionary = {}
var alive: bool = true


func to_snapshot() -> ProjectileSnapshot:
	var snap: ProjectileSnapshot = ProjectileSnapshot.new()
	snap.proj_uid = proj_uid
	snap.position = position
	snap.velocity = velocity
	snap.radius = radius
	snap.is_enemy = is_enemy
	snap.is_ground_wave = is_ground_wave
	snap.visual_kind = visual_kind
	snap.tint_color = tint_color
	return snap
