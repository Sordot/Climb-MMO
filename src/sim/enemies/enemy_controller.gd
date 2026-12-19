class_name EnemyController
extends CharacterBody2D
## Server-authoritative enemy simulation with deterministic Anti-Cheese Vertical AI.
## Supports platform jumping, one-way drop-through, ladder climbing, telegraphed Spider/Boar
## attacks, stagger/slow reactions, and reliable 3.0s immune EVADE_RESET when unreachable.

enum AIState {
	IDLE_PATROL,
	CHASE,
	WINDUP,
	ATTACK,
	RECOVERY,
	STAGGERED,
	EVADE_RESET,
	DEAD,
}

const LAYER_WORLD_SOLID: int = 1
const LAYER_ONE_WAY_PLATFORM: int = 2
const LAYER_ENEMY: int = 6
const GROUND_COMBAT_HEIGHT_PX: float = 44.0
const TELEGRAPH_VENOM_SPIT: int = 5

var mob_uid: int = 0
var config: MobConfig = null
var home_position: Vector2 = Vector2.ZERO
var respawn_enabled: bool = true
var hub_exclusion_enabled: bool = false
var hub_min_x: float = -576.0
var hub_max_x: float = 0.0
var is_boss_add: bool = false

var hp: float = 85.0
var max_hp: float = 85.0
var facing: int = -1
var ai_state: AIState = AIState.IDLE_PATROL
var target_peer_id: int = 0
## Cumulative damage dealt per peer_id since spawn/last Evade reset (for 15% tag credit).
var damage_by_peer: Dictionary = {}
## Authoritative threat table (peer_id -> threat value). Cleared on Evade/death/wipe; zeroed on Ghost/Stealth.
var threat_by_peer: Dictionary = {}
var taunt_target_peer_id: int = 0
var taunt_timer: float = 0.0
## Unified data-driven status effects (slows, bleeds, curses, roots).
var status_effects: StatusEffectContainer = StatusEffectContainer.new()

var _state_timer: float = 0.0
var _attack_cooldown: float = 0.0
var _jump_cooldown: float = 0.0
var _drop_through_timer: float = 0.0
var _patrol_dir: int = 1
var _respawn_timer: float = 0.0

var _knockback_timer: float = 0.0

var _climbing_ladder: ClimbableLadder = null
var _unreachable_timer: float = 0.0
var _perch_grace_timer: float = 0.0
var _progress_sample_timer: float = 0.0
var _last_sample_dist: float = INF
var _last_sample_pos: Vector2 = Vector2.ZERO

var _charge_hit_peers: Dictionary = {}
var _attack_fired_this_cycle: bool = false
var _pending_ranged_spit: bool = false
var _spit_target_pos: Vector2 = Vector2.ZERO
var _active_windup_total: float = 0.6

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _solid_floor_cast: ShapeCast2D = $SolidFloorCast


func _ready() -> void:
	collision_layer = 1 << (LAYER_ENEMY - 1)
	collision_mask = (1 << (LAYER_WORLD_SOLID - 1)) | (1 << (LAYER_ONE_WAY_PLATFORM - 1))


func configure(uid: int, mob_cfg: MobConfig, spawn_pos: Vector2) -> void:
	mob_uid = uid
	config = mob_cfg
	home_position = spawn_pos
	max_hp = mob_cfg.max_hp
	hp = max_hp
	global_position = spawn_pos
	velocity = Vector2.ZERO
	ai_state = AIState.IDLE_PATROL
	target_peer_id = 0

	if _collision_shape != null:
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = mob_cfg.collider_size
		_collision_shape.shape = rect
		_collision_shape.position = Vector2(0.0, -mob_cfg.collider_size.y * 0.5)

	if _solid_floor_cast != null:
		var floor_rect: RectangleShape2D = RectangleShape2D.new()
		floor_rect.size = Vector2(maxf(12.0, mob_cfg.collider_size.x - 6.0), 4.0)
		_solid_floor_cast.shape = floor_rect
		_solid_floor_cast.position = Vector2(0.0, 2.0)


func is_alive() -> bool:
	return ai_state != AIState.DEAD


func is_evading() -> bool:
	return ai_state == AIState.EVADE_RESET


func is_slowed() -> bool:
	return status_effects.is_slowed()


func is_rooted() -> bool:
	return status_effects.is_rooted()


func get_speed_multiplier() -> float:
	return status_effects.get_move_speed_multiplier()


func get_telegraph_progress() -> float:
	if ai_state != AIState.WINDUP or config == null:
		return 0.0
	var denom: float = _active_windup_total if _active_windup_total > 0.001 else config.attack_windup_sec
	if denom <= 0.001:
		return 0.0
	return clampf(1.0 - (_state_timer / denom), 0.0, 1.0)


func get_world_aabb() -> Rect2:
	var sz: Vector2 = config.collider_size if config != null else Vector2(32.0, 24.0)
	return Rect2(global_position + Vector2(-sz.x * 0.5, -sz.y), sz)


func add_threat(peer_id: int, amount: float) -> void:
	if peer_id <= 0 or amount <= 0.0 or ai_state == AIState.DEAD or ai_state == AIState.EVADE_RESET:
		return
	threat_by_peer[peer_id] = float(threat_by_peer.get(peer_id, 0.0)) + amount


func clear_peer_threat(peer_id: int) -> void:
	threat_by_peer.erase(peer_id)
	if taunt_target_peer_id == peer_id:
		taunt_target_peer_id = 0
		taunt_timer = 0.0
	if target_peer_id == peer_id:
		target_peer_id = 0


func apply_taunt(taunter_peer_id: int, duration_sec: float) -> bool:
	if taunter_peer_id <= 0 or ai_state == AIState.DEAD or ai_state == AIState.EVADE_RESET:
		return false
	var top_threat: float = 0.0
	for val: Variant in threat_by_peer.values():
		top_threat = maxf(top_threat, float(val))
	var current_own: float = float(threat_by_peer.get(taunter_peer_id, 0.0))
	threat_by_peer[taunter_peer_id] = maxf(maxf(current_own, top_threat * 1.15), 25.0)
	taunt_target_peer_id = taunter_peer_id
	taunt_timer = maxf(taunt_timer, duration_sec)
	target_peer_id = taunter_peer_id
	if ai_state == AIState.IDLE_PATROL:
		_enter_chase()
	return true


func apply_status_effect(cfg: StatusEffectConfig, source_peer_id: int, power_mult: float = 1.0) -> void:
	if cfg == null or ai_state == AIState.DEAD or ai_state == AIState.EVADE_RESET:
		return
	var is_boss_mob: bool = config != null and config.is_boss
	status_effects.apply_effect(cfg, source_peer_id, is_boss_mob, power_mult)


func export_snapshot() -> EnemySnapshot:
	var snap: EnemySnapshot = EnemySnapshot.new()
	snap.mob_uid = mob_uid
	snap.mob_id = config.mob_id if config != null else "cave_spider"
	snap.position = global_position
	snap.facing = facing
	snap.hp = hp
	snap.max_hp = max_hp
	snap.ai_state = int(ai_state)
	snap.telegraph_progress = get_telegraph_progress()
	snap.is_slowed = is_slowed()
	snap.is_boss = config != null and config.is_boss
	snap.boss_phase = 1
	if _pending_ranged_spit:
		snap.telegraph_kind = TELEGRAPH_VENOM_SPIT
	else:
		snap.telegraph_kind = 1 if (config != null and config.attack_type == MobConfig.MobAttackType.LOW_GROUND_SHOCKWAVE) else 2
	snap.target_peer_id = target_peer_id
	snap.taunt_remaining = taunt_timer
	snap.statuses = status_effects.export_packet()
	if _pending_ranged_spit:
		var spit_origin: Vector2 = global_position + Vector2(float(facing) * 14.0, -14.0)
		var to_aim: Vector2 = _spit_target_pos - spit_origin
		snap.telegraph_aim_angle = to_aim.angle() if to_aim.length_squared() > 1.0 else (deg_to_rad(-42.0) if facing >= 0 else deg_to_rad(-138.0))
	else:
		snap.telegraph_aim_angle = 0.0 if facing >= 0 else PI
	return snap


func apply_hit(
	damage: float,
	knockback: Vector2,
	stagger_sec: float,
	slow_mult: float,
	slow_sec: float,
	attacker_peer_id: int,
	attacker_pos: Vector2,
	hitstun_sec: float = 0.22,
	threat_mult: float = 1.0
) -> Dictionary:
	if ai_state == AIState.DEAD:
		return {"outcome": "dead", "damage": 0.0, "killed": false}
	if ai_state == AIState.EVADE_RESET:
		return {"outcome": "evade", "damage": 0.0, "killed": false}

	var vuln_mult: float = status_effects.get_damage_taken_multiplier()
	var dmg: float = roundf(damage * vuln_mult)
	var actual_dmg: float = minf(hp, dmg)
	hp = maxf(0.0, hp - dmg)

	if attacker_peer_id > 0:
		damage_by_peer[attacker_peer_id] = float(damage_by_peer.get(attacker_peer_id, 0.0)) + actual_dmg
		add_threat(attacker_peer_id, maxf(1.0, dmg) * maxf(0.1, threat_mult))
		if target_peer_id == 0:
			target_peer_id = attacker_peer_id
		if ai_state == AIState.IDLE_PATROL:
			_enter_chase()

	if slow_sec > 0.0 and slow_mult < 1.0:
		var chill_cfg: StatusEffectConfig = StatusEffectRegistry.get_effect("frost_chill")
		if chill_cfg != null:
			apply_status_effect(chill_cfg, attacker_peer_id, 1.0)

	var push_dir: float = 1.0 if global_position.x >= attacker_pos.x else -1.0
	if knockback.length_squared() > 1.0 and not status_effects.is_rooted():
		velocity = Vector2(push_dir * absf(knockback.x), knockback.y)
		_knockback_timer = maxf(_knockback_timer, hitstun_sec)

	if hp <= 0.0:
		_enter_dead()
		return {"outcome": "hit", "damage": dmg, "killed": true, "staggered": false}

	var did_stagger: bool = false
	if stagger_sec >= 0.35 or (stagger_sec > 0.0 and (ai_state == AIState.WINDUP or ai_state == AIState.ATTACK)):
		_climbing_ladder = null
		_pending_ranged_spit = false
		set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
		ai_state = AIState.STAGGERED
		_state_timer = maxf(_state_timer, stagger_sec)
		did_stagger = true

	return {"outcome": "hit", "damage": dmg, "killed": false, "staggered": did_stagger}


## Applies a ticking DoT hit (scales with Armor Shred, credits 15% damage_by_peer and threat_by_peer).
func apply_dot_tick(raw_damage: float, source_peer_id: int, threat_mult: float = 1.0) -> Dictionary:
	if ai_state == AIState.DEAD or ai_state == AIState.EVADE_RESET or raw_damage <= 0.0:
		return {"outcome": "ignored", "damage": 0.0, "killed": false}
	var vuln_mult: float = status_effects.get_damage_taken_multiplier()
	var dmg: float = maxf(1.0, roundf(raw_damage * vuln_mult))
	var actual_dmg: float = minf(hp, dmg)
	hp = maxf(0.0, hp - dmg)
	if source_peer_id > 0:
		damage_by_peer[source_peer_id] = float(damage_by_peer.get(source_peer_id, 0.0)) + actual_dmg
		add_threat(source_peer_id, dmg * maxf(0.1, threat_mult))
	if hp <= 0.0:
		_enter_dead()
		return {"outcome": "hit", "damage": dmg, "killed": true}
	return {"outcome": "hit", "damage": dmg, "killed": false}


## Applied when a Knight blocks this enemy's heavy charge/strike.
func apply_block_recoil(defender_pos: Vector2, min_x: float = -INF, max_x: float = INF) -> void:
	if ai_state == AIState.DEAD or ai_state == AIState.EVADE_RESET:
		return
	var push_dir: float = 1.0 if global_position.x >= defender_pos.x else -1.0
	velocity = Vector2(push_dir * 220.0, -90.0)
	_knockback_timer = maxf(_knockback_timer, 0.28)
	_climbing_ladder = null
	_pending_ranged_spit = false
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	ai_state = AIState.STAGGERED
	_state_timer = maxf(_state_timer, 0.35)
	_attack_cooldown = maxf(_attack_cooldown, 0.9)
	if min_x < max_x:
		global_position.x = clampf(global_position.x, min_x, max_x)


## Steps AI & physics inside the zone SubViewport.
## Returns an optional Dictionary action for CombatZoneRuntime (e.g. spawn_shockwave / charge_hitbox).
func step_ai(
	delta: float,
	players_by_peer: Dictionary,
	ladders: Array[ClimbableLadder],
	combat_states_by_peer: Dictionary = {}
) -> Dictionary:
	if config == null:
		return {}

	_tick_timers(delta)

	if ai_state == AIState.DEAD:
		if respawn_enabled:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_respawn_at_camp()
		return {}

	if ai_state == AIState.EVADE_RESET:
		_step_evade_reset(delta)
		return {}

	if ai_state == AIState.STAGGERED:
		_step_staggered(delta)
		return {}

	# Guardrail: Prevent West or East Wing mobs from ever chasing/charging inside the Central Safe Hub.
	if hub_exclusion_enabled and global_position.x >= hub_min_x - 16.0 and global_position.x <= hub_max_x + 16.0:
		_enter_evade_reset()
		return {}

	var target: PlayerController = _resolve_target(players_by_peer, combat_states_by_peer)

	match ai_state:
		AIState.IDLE_PATROL:
			if target != null:
				target_peer_id = target.peer_id
				add_threat(target.peer_id, 5.0)
				_enter_chase()
			else:
				_step_idle_patrol(delta)
			return {}

		AIState.CHASE:
			if target == null:
				# Guardrail: When Vanish / death empties threat_by_peer, transition cleanly out of CHASE without stalling.
				if global_position.distance_to(home_position) <= config.patrol_radius + 32.0:
					target_peer_id = 0
					velocity.x = 0.0
					ai_state = AIState.IDLE_PATROL
				else:
					_enter_evade_reset()
				return {}
			return _step_chase(delta, target, ladders)

		AIState.WINDUP:
			_step_windup(delta, target)
			return {}

		AIState.ATTACK:
			return _step_attack(delta)

		AIState.RECOVERY:
			_step_recovery(delta, target)
			return {}

		_:
			return {}


func _tick_timers(delta: float) -> void:
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _jump_cooldown > 0.0:
		_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	if taunt_timer > 0.0:
		taunt_timer = maxf(0.0, taunt_timer - delta)
		if taunt_timer <= 0.0:
			taunt_target_peer_id = 0
	if _drop_through_timer > 0.0:
		_drop_through_timer = maxf(0.0, _drop_through_timer - delta)
		if _drop_through_timer <= 0.0 and _climbing_ladder == null and ai_state != AIState.EVADE_RESET:
			set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)


func _is_peer_eligible_target(peer_id: int, players_by_peer: Dictionary, combat_states_by_peer: Dictionary) -> bool:
	if peer_id <= 0 or not players_by_peer.has(peer_id):
		return false
	var p: PlayerController = players_by_peer[peer_id] as PlayerController
	if not is_instance_valid(p) or p.is_ghost:
		return false
	var cs: PlayerCombatState = combat_states_by_peer.get(peer_id, null) as PlayerCombatState
	if cs != null and cs.is_stealthed():
		return false
	if hub_exclusion_enabled and p.global_position.x >= hub_min_x and p.global_position.x <= hub_max_x:
		return false
	if p.global_position.distance_to(home_position) > config.leash_range:
		return false
	return true


func _resolve_target(players_by_peer: Dictionary, combat_states_by_peer: Dictionary) -> PlayerController:
	# 1. Zero threat for Ghosts, Stealthed peers, or disconnected peers.
	var stale_peers: Array[int] = []
	for pid_val: Variant in threat_by_peer.keys():
		var pid: int = int(pid_val)
		if not _is_peer_eligible_target(pid, players_by_peer, combat_states_by_peer):
			stale_peers.append(pid)
	for pid: int in stale_peers:
		clear_peer_threat(pid)

	# 2. Active Taunt override (if taunter is still alive/visible/in-leash).
	if taunt_timer > 0.0 and _is_peer_eligible_target(taunt_target_peer_id, players_by_peer, combat_states_by_peer):
		target_peer_id = taunt_target_peer_id
		return players_by_peer[taunt_target_peer_id] as PlayerController

	# 3. Threat-table selection with 110% pull threshold to prevent rapid ping-ponging.
	if not threat_by_peer.is_empty():
		var current_valid: bool = _is_peer_eligible_target(target_peer_id, players_by_peer, combat_states_by_peer) and threat_by_peer.has(target_peer_id)
		var current_threat: float = float(threat_by_peer.get(target_peer_id, 0.0)) if current_valid else -1.0
		var best_peer: int = target_peer_id if current_valid else 0
		var best_threat: float = current_threat

		for pid_val: Variant in threat_by_peer.keys():
			var pid: int = int(pid_val)
			var th: float = float(threat_by_peer[pid])
			if not current_valid:
				if th > best_threat:
					best_threat = th
					best_peer = pid
			elif pid != target_peer_id and th >= current_threat * 1.10 and th > best_threat:
				best_threat = th
				best_peer = pid

		if best_peer > 0 and players_by_peer.has(best_peer):
			target_peer_id = best_peer
			return players_by_peer[best_peer] as PlayerController

	# 4. Proximity aggro fallback (ignores Ghosts & Stealthed players).
	target_peer_id = 0
	var closest: PlayerController = null
	var closest_dist: float = config.aggro_range
	for pid_val: Variant in players_by_peer.keys():
		var pid: int = int(pid_val)
		if not _is_peer_eligible_target(pid, players_by_peer, combat_states_by_peer):
			continue
		var p: PlayerController = players_by_peer[pid] as PlayerController
		var d: float = global_position.distance_to(p.global_position)
		if d <= closest_dist:
			closest_dist = d
			closest = p
	return closest


func _enter_chase() -> void:
	ai_state = AIState.CHASE
	_pending_ranged_spit = false
	_unreachable_timer = 0.0
	_perch_grace_timer = 0.0
	_progress_sample_timer = 0.0
	_last_sample_dist = INF
	_last_sample_pos = global_position


func _enter_evade_reset() -> void:
	ai_state = AIState.EVADE_RESET
	target_peer_id = 0
	taunt_target_peer_id = 0
	taunt_timer = 0.0
	damage_by_peer.clear()
	threat_by_peer.clear()
	status_effects.clear()
	hp = max_hp
	_climbing_ladder = null
	_pending_ranged_spit = false
	_unreachable_timer = 0.0
	_perch_grace_timer = 0.0
	velocity = Vector2.ZERO
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, false)


func _enter_dead() -> void:
	ai_state = AIState.DEAD
	target_peer_id = 0
	taunt_target_peer_id = 0
	taunt_timer = 0.0
	threat_by_peer.clear()
	status_effects.clear()
	hp = 0.0
	_climbing_ladder = null
	_pending_ranged_spit = false
	_perch_grace_timer = 0.0
	velocity = Vector2.ZERO
	_respawn_timer = config.respawn_time_sec
	_collision_shape.disabled = true


func _respawn_at_camp() -> void:
	global_position = home_position
	velocity = Vector2.ZERO
	hp = max_hp
	damage_by_peer.clear()
	threat_by_peer.clear()
	taunt_target_peer_id = 0
	taunt_timer = 0.0
	status_effects.clear()
	_attack_cooldown = 0.5
	_unreachable_timer = 0.0
	_perch_grace_timer = 0.0
	_pending_ranged_spit = false
	_climbing_ladder = null
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	_collision_shape.disabled = false
	ai_state = AIState.IDLE_PATROL


func _step_idle_patrol(delta: float) -> void:
	var offset_x: float = global_position.x - home_position.x
	if offset_x > config.patrol_radius:
		_patrol_dir = -1
	elif offset_x < -config.patrol_radius:
		_patrol_dir = 1
	elif is_on_wall():
		_patrol_dir *= -1

	facing = _patrol_dir
	velocity.x = float(_patrol_dir) * config.patrol_speed * get_speed_multiplier()
	_apply_gravity(delta)
	move_and_slide()


func _step_chase(delta: float, target: PlayerController, ladders: Array[ClimbableLadder]) -> Dictionary:
	if global_position.distance_to(home_position) > config.leash_range:
		_enter_evade_reset()
		return {}

	if _knockback_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 680.0 * delta)
		_apply_gravity(delta)
		move_and_slide()
		return {}

	var to_target: Vector2 = target.global_position - global_position
	var abs_dx: float = absf(to_target.x)
	var dy: float = to_target.y # negative = target is above mob; positive = target is below
	var height_above: float = -dy # positive = target is above mob's feet
	var speed: float = config.chase_speed * get_speed_multiplier()

	# Jump-dodge-safe elevation detection:
	# Returning to ground level immediately clears perch/evade timers; brief jump-dodges stay far below grace threshold.
	if height_above <= GROUND_COMBAT_HEIGHT_PX:
		_perch_grace_timer = maxf(0.0, _perch_grace_timer - delta * 3.0)
		_unreachable_timer = 0.0
	else:
		var perched_on_surface: bool = target.is_on_floor() or target.current_state == PlayerController.MoveState.CLIMB
		var rate: float = 1.5 if perched_on_surface else 0.75
		_perch_grace_timer = minf(config.anti_perch_grace_sec + 1.0, _perch_grace_timer + delta * rate)

	var is_perched: bool = (not config.can_climb_ladders and not config.can_jump_chase) and (_perch_grace_timer >= config.anti_perch_grace_sec)

	# 1. Ground-level primary telegraphed attack (require clear solid-wall LOS so mobs never attack through walls).
	if _climbing_ladder == null and _attack_cooldown <= 0.0 and abs_dx <= config.attack_range and absf(dy) <= GROUND_COMBAT_HEIGHT_PX and _has_solid_los_to(target.global_position + Vector2(0.0, -14.0)):
		facing = 1 if to_target.x >= 0.0 else -1
		_pending_ranged_spit = false
		_active_windup_total = config.attack_windup_sec
		ai_state = AIState.WINDUP
		_state_timer = _active_windup_total
		_attack_fired_this_cycle = false
		_charge_hit_peers.clear()
		velocity.x = 0.0
		_unreachable_timer = 0.0
		return {}

	# 2. Data-driven Grounded Anti-Perch Handling (Spider Ranged Venom Spit vs. Boar Clean EVADE_RESET).
	if is_perched:
		facing = 1 if to_target.x >= 0.0 else -1
		if config.anti_perch_enabled and abs_dx <= config.anti_perch_range and height_above <= config.anti_perch_max_height:
			_unreachable_timer = 0.0
			if _attack_cooldown <= 0.0:
				_pending_ranged_spit = true
				_spit_target_pos = target.global_position + Vector2(0.0, -24.0)
				_active_windup_total = config.anti_perch_windup_sec
				ai_state = AIState.WINDUP
				_state_timer = _active_windup_total
				_attack_fired_this_cycle = false
				_charge_hit_peers.clear()
				velocity.x = 0.0
				return {}
			# Hold grounded position below (step slightly closer only if near edge of spit range).
			if not status_effects.is_rooted() and abs_dx > config.anti_perch_range * 0.80:
				velocity.x = float(facing) * speed
			else:
				velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_apply_gravity(delta)
			move_and_slide()
			return {}

		# Target is perched out of reach (or mob has no ranged fallback, e.g., Tunnel Boar / Boss Phase 1).
		if not status_effects.is_rooted() and abs_dx > 40.0:
			velocity.x = float(facing) * speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_apply_gravity(delta)
		move_and_slide()

		_unreachable_timer += delta
		if _unreachable_timer >= config.evade_perch_timeout:
			_enter_evade_reset()
		return {}

	if status_effects.is_rooted():
		facing = 1 if to_target.x >= 0.0 else -1
		velocity.x = 0.0
		_apply_gravity(delta)
		move_and_slide()
		return {}

	# 3. Grounded Chase (+ optional ladder climb / chase-jump ONLY when enabled in MobConfig).
	if _climbing_ladder != null:
		if config.can_climb_ladders:
			_step_ladder_climb(delta, target)
		else:
			_climbing_ladder = null
			set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	else:
		var climb_candidate: ClimbableLadder = null
		if config.can_climb_ladders and dy < -28.0:
			climb_candidate = _find_useful_ladder(target.global_position, ladders)

		if climb_candidate != null:
			var dx_ladder: float = climb_candidate.get_center_x() - global_position.x
			if absf(dx_ladder) <= 14.0:
				_climbing_ladder = climb_candidate
				set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, false)
				velocity = Vector2.ZERO
			else:
				facing = 1 if dx_ladder > 0.0 else -1
				velocity.x = float(facing) * speed
				_apply_gravity(delta)
				move_and_slide()
		else:
			# Stop cleanly beneath elevated targets instead of jittering left/right in place.
			var stop_margin: float = 36.0 if height_above > GROUND_COMBAT_HEIGHT_PX else 12.0
			if abs_dx > stop_margin:
				facing = 1 if to_target.x > 0.0 else -1
				velocity.x = float(facing) * speed
			else:
				velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)

			# Jump toward higher platform ONLY when MobConfig.can_jump_chase == true.
			if config.can_jump_chase and is_on_floor() and _jump_cooldown <= 0.0 and dy < -24.0 and dy >= -112.0 and abs_dx <= 180.0:
				velocity.y = config.jump_velocity
				_jump_cooldown = 0.75

			# Drop through one-way platform when target is below.
			if is_on_floor() and dy > 28.0 and not _is_standing_on_solid():
				_drop_through_timer = 0.24
				set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, false)
				velocity.y = maxf(velocity.y, 70.0)

			_apply_gravity(delta)
			move_and_slide()

	# General Anti-Cheese Unreachable Progress Tracker (horizontal terrain blocks / wall traps).
	_progress_sample_timer += delta
	if _progress_sample_timer >= 0.25:
		var sample_dt: float = _progress_sample_timer
		_progress_sample_timer = 0.0
		var curr_dist: float = global_position.distance_to(target.global_position)
		var moved_dist: float = global_position.distance_to(_last_sample_pos)
		var vertically_blocked: bool = absf(target.global_position.y - global_position.y) > 40.0 and _climbing_ladder == null
		var closing_gap: bool = curr_dist < _last_sample_dist - 10.0 and moved_dist > 6.0

		if closing_gap and not (vertically_blocked and absf(target.global_position.x - global_position.x) < 42.0):
			_last_sample_dist = curr_dist
			_unreachable_timer = maxf(0.0, _unreachable_timer - sample_dt * 1.5)
		elif height_above > GROUND_COMBAT_HEIGHT_PX or moved_dist <= 4.0:
			_unreachable_timer += sample_dt
			if curr_dist < _last_sample_dist:
				_last_sample_dist = curr_dist

		_last_sample_pos = global_position

		if _unreachable_timer >= config.evade_unreachable_timeout:
			_enter_evade_reset()

	return {}


func _step_ladder_climb(delta: float, target: PlayerController) -> void:
	if not is_instance_valid(_climbing_ladder):
		_climbing_ladder = null
		set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
		return

	global_position.x = lerpf(global_position.x, _climbing_ladder.get_center_x(), minf(1.0, 12.0 * delta))
	var climb_spd: float = config.climb_speed * get_speed_multiplier()
	velocity = Vector2(0.0, -climb_spd)
	move_and_slide()

	var reached_top: bool = global_position.y <= _climbing_ladder.get_top_y() + 1.0
	var reached_target_height: bool = global_position.y <= target.global_position.y + 4.0
	if reached_top or reached_target_height:
		if reached_top:
			global_position.y = _climbing_ladder.get_top_y() - 0.5
		_climbing_ladder = null
		set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
		velocity = Vector2.ZERO


func _find_useful_ladder(target_pos: Vector2, ladders: Array[ClimbableLadder]) -> ClimbableLadder:
	var best: ClimbableLadder = null
	var best_dist: float = 200.0
	for ladder: ClimbableLadder in ladders:
		if not is_instance_valid(ladder):
			continue
		# Ladder must reach from near mob's height upward toward target's height.
		var mob_within_vertical: bool = global_position.y <= ladder.get_bottom_y() + 16.0 and global_position.y > ladder.get_top_y() + 16.0
		var ladder_helps_reach_target: bool = ladder.get_top_y() <= global_position.y - 48.0 and target_pos.y <= global_position.y - 28.0
		if not mob_within_vertical or not ladder_helps_reach_target:
			continue
		var dx: float = absf(ladder.get_center_x() - global_position.x)
		if dx < best_dist:
			best_dist = dx
			best = ladder
	return best


func _step_windup(delta: float, target: PlayerController) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
	_apply_gravity(delta)
	move_and_slide()

	# Smoothly track perched target position until final 0.15s lock-in so the visual aim indicator
	# follows the player naturally and the fired projectile always matches the locked indicator.
	if _pending_ranged_spit and target != null and _state_timer > 0.15:
		var desired_pos: Vector2 = target.global_position + Vector2(0.0, -24.0)
		var track_t: float = 1.0 - exp(-7.5 * delta)
		_spit_target_pos = _spit_target_pos.lerp(desired_pos, track_t)
		facing = 1 if _spit_target_pos.x >= global_position.x else -1

	if _state_timer <= 0.0:
		if target != null and not _pending_ranged_spit:
			facing = 1 if target.global_position.x >= global_position.x else -1
		ai_state = AIState.ATTACK
		_state_timer = 0.20 if _pending_ranged_spit else config.attack_active_sec
		_attack_fired_this_cycle = false
		_charge_hit_peers.clear()


func _step_attack(delta: float) -> Dictionary:
	_state_timer -= delta
	var action: Dictionary = {}

	if _pending_ranged_spit:
		velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
		_apply_gravity(delta)
		move_and_slide()
		if not _attack_fired_this_cycle:
			_attack_fired_this_cycle = true
			action = {
				"type": "spawn_venom_spit",
				"mob": self,
				"origin": global_position + Vector2(float(facing) * 14.0, -14.0),
				"target_pos": _spit_target_pos,
			}
	elif config.attack_type == MobConfig.MobAttackType.LOW_GROUND_SHOCKWAVE:
		velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
		_apply_gravity(delta)
		move_and_slide()
		if not _attack_fired_this_cycle:
			_attack_fired_this_cycle = true
			action = {
				"type": "spawn_ground_shockwave",
				"mob": self,
				"origin": global_position + Vector2(float(facing) * 18.0, -7.0),
				"facing": facing,
			}
	else:
		# TELEGRAPHED_CHARGE (Tunnel Boar) — Root halts horizontal movement without stalling state timer.
		velocity.x = 0.0 if status_effects.is_rooted() else (float(facing) * config.attack_speed * get_speed_multiplier())
		_apply_gravity(delta)
		move_and_slide()
		if is_on_wall():
			_state_timer = 0.0
		else:
			action = {
				"type": "charge_hitbox",
				"mob": self,
				"rect": Rect2(
					global_position + Vector2(-config.attack_hitbox_size.x * 0.5, -config.attack_hitbox_size.y),
					config.attack_hitbox_size
				),
				"hit_peers": _charge_hit_peers,
			}

	if _state_timer <= 0.0:
		var was_spit: bool = _pending_ranged_spit
		_pending_ranged_spit = false
		ai_state = AIState.RECOVERY
		_state_timer = 0.50 if was_spit else config.attack_recovery_sec
		_attack_cooldown = config.anti_perch_cooldown_sec if was_spit else config.attack_cooldown_sec
		velocity.x *= 0.25

	return action


func _has_solid_los_to(world_point: Vector2) -> bool:
	var w2d: World2D = get_world_2d()
	if w2d == null:
		return true
	var from_pt: Vector2 = global_position + Vector2(0.0, -12.0)
	if from_pt.distance_squared_to(world_point) <= 4.0:
		return true
	var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from_pt, world_point, 1)
	ray.hit_from_inside = true
	return w2d.direct_space_state.intersect_ray(ray).is_empty()


func _step_recovery(delta: float, target: PlayerController) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 1000.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	if _state_timer <= 0.0:
		if target != null:
			_enter_chase()
		else:
			_enter_evade_reset()


func _step_staggered(delta: float) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	_apply_gravity(delta)
	move_and_slide()
	if _state_timer <= 0.0:
		_enter_chase()


func _step_evade_reset(delta: float) -> void:
	hp = max_hp
	var to_home: Vector2 = home_position - global_position
	var dist: float = to_home.length()
	var return_speed: float = 260.0
	if dist <= return_speed * delta + 4.0:
		global_position = home_position
		velocity = Vector2.ZERO
		set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
		ai_state = AIState.IDLE_PATROL
		return

	facing = 1 if to_home.x >= 0.0 else -1
	global_position += to_home.normalized() * return_speed * delta


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + config.gravity * delta, config.max_fall_speed)


func _is_standing_on_solid() -> bool:
	if _solid_floor_cast == null:
		return false
	force_update_transform()
	_solid_floor_cast.force_shapecast_update()
	return _solid_floor_cast.is_colliding()
