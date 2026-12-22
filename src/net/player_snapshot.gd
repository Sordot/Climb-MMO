class_name PlayerSnapshot
extends RefCounted
## Authoritative server-to-client state snapshot for a single player inside a zone layer.
## Includes displacement_epoch, Ghost flag, XP/Gold, potion status, and equipped_item_ids
## for modular visible equipment rendering on local and remote peers.

var peer_id: int = 0
var ack_seq: int = 0
var displacement_epoch: int = 0
var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var state: int = 0
var facing: int = 1
var is_auto_running: bool = false
var auto_run_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_cooldown: float = 0.0
var dodge_direction: int = 1
var dodge_buffer_timer: float = 0.0
var attack_facing_lock_timer: float = 0.0
var drop_through_timer: float = 0.0
var mantle_elapsed: float = 0.0
var mantle_start_pos: Vector2 = Vector2.ZERO
var mantle_target_pos: Vector2 = Vector2.ZERO
var crouched: bool = false
var ledge_opportunity: bool = false
var is_ghost: bool = false
var level: int = 1
var xp: int = 0
var xp_to_next: int = 100
var gold: int = 0

var race_id: String = "human"
var class_id: String = "knight"
var hp: float = 140.0
var max_hp: float = 140.0
var mana: float = 0.0
var max_mana: float = 0.0
var in_combat: bool = false
var is_blocking: bool = false
var cast_progress: float = 0.0
var skill_cooldowns: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var potion_cooldown: float = 0.0
var potion_count: int = 0
var equipped_item_ids: Dictionary = {}
var shield_hp: float = 0.0
var chi_empowered: bool = false
var is_stealthed: bool = false
var channel_label: String = ""
var statuses: Array = []
## Packed into flags bits 8..11 (0..15, PlayerCombatState.ActivityKind) — zero extra packet elements.
var activity_kind: int = 0
## Packed into flags bits 12..13 (0..3, gathering tool tier 0/1/2) — zero extra packet elements.
var activity_tool_tier: int = 0


func to_packet() -> Array:
	var flags: int = 0
	if is_auto_running:
		flags |= 1 << 0
	if crouched:
		flags |= 1 << 1
	if ledge_opportunity:
		flags |= 1 << 2
	if in_combat:
		flags |= 1 << 3
	if is_blocking:
		flags |= 1 << 4
	if is_ghost:
		flags |= 1 << 5
	if chi_empowered:
		flags |= 1 << 6
	if is_stealthed:
		flags |= 1 << 7
	flags |= (clampi(activity_kind, 0, 15) & 0xF) << 8
	flags |= (clampi(activity_tool_tier, 0, 3) & 0x3) << 12

	return [
		peer_id,
		ack_seq,
		displacement_epoch,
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
		class_id,
		hp,
		max_hp,
		mana,
		max_mana,
		cast_progress,
		skill_cooldowns,
		xp,
		xp_to_next,
		gold,
		potion_cooldown,
		potion_count,
		equipped_item_ids,
		shield_hp,
		channel_label,
		dodge_buffer_timer,
		statuses,
		race_id,
		attack_facing_lock_timer,
	]


static func from_packet(data: Array) -> PlayerSnapshot:
	var snap: PlayerSnapshot = PlayerSnapshot.new()
	if data.size() < 36:
		return snap

	snap.peer_id = int(data[0])
	snap.ack_seq = int(data[1])
	snap.displacement_epoch = int(data[2])
	snap.position = Vector2(float(data[3]), float(data[4]))
	snap.velocity = Vector2(float(data[5]), float(data[6]))
	snap.state = int(data[7])
	snap.facing = int(data[8])
	var flags: int = int(data[9])
	snap.is_auto_running = (flags & (1 << 0)) != 0
	snap.crouched = (flags & (1 << 1)) != 0
	snap.ledge_opportunity = (flags & (1 << 2)) != 0
	snap.in_combat = (flags & (1 << 3)) != 0
	snap.is_blocking = (flags & (1 << 4)) != 0
	snap.is_ghost = (flags & (1 << 5)) != 0
	snap.chi_empowered = (flags & (1 << 6)) != 0
	snap.is_stealthed = (flags & (1 << 7)) != 0
	snap.activity_kind = (flags >> 8) & 0xF
	snap.activity_tool_tier = (flags >> 12) & 0x3
	snap.auto_run_timer = float(data[10])
	snap.dodge_timer = float(data[11])
	snap.dodge_cooldown = float(data[12])
	snap.dodge_direction = int(data[13])
	snap.drop_through_timer = float(data[14])
	snap.mantle_elapsed = float(data[15])
	snap.mantle_start_pos = Vector2(float(data[16]), float(data[17]))
	snap.mantle_target_pos = Vector2(float(data[18]), float(data[19]))
	snap.level = int(data[20])
	snap.class_id = str(data[21])
	snap.hp = float(data[22])
	snap.max_hp = float(data[23])
	snap.mana = float(data[24])
	snap.max_mana = float(data[25])
	snap.cast_progress = float(data[26])
	snap.skill_cooldowns = data[27] as Array
	snap.xp = int(data[28])
	snap.xp_to_next = int(data[29])
	snap.gold = int(data[30])
	snap.potion_cooldown = float(data[31])
	snap.potion_count = int(data[32])
	snap.equipped_item_ids = data[33] as Dictionary
	snap.shield_hp = float(data[34])
	snap.channel_label = str(data[35])
	if data.size() >= 37:
		snap.dodge_buffer_timer = float(data[36])
	if data.size() >= 38:
		snap.statuses = data[37] as Array
	if data.size() >= 39:
		var parsed_race: String = str(data[38])
		snap.race_id = parsed_race if not parsed_race.is_empty() else "human"
	if data.size() >= 40:
		snap.attack_facing_lock_timer = float(data[39])
	return snap
