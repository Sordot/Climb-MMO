class_name BossController
extends EnemyController
## Server-authoritative 2-Phase Boss AI (Slice 0.5: Stoneback Matriarch).
## Phase 1 (100%-50% HP): Alternates Frontal Crushing Charge and jumpable Seismic Shockwave.
## Phase 2 (<50% HP): Roar transition + 1 Cave Spider add + unavoidable Cavern Tremor room pulse.

const TELEGRAPH_SHOCKWAVE: int = 1
const TELEGRAPH_CHARGE: int = 2
const TELEGRAPH_TREMOR: int = 3
const TELEGRAPH_PHASE_TRANSITION: int = 4

var boss_phase: int = 1
var current_attack_kind: int = TELEGRAPH_CHARGE
var is_engaged: bool = false

var _attack_cycle_idx: int = 0
var _phase_2_triggered: bool = false
var _pending_phase_2_event: bool = false
var _windup_total_sec: float = 0.85


func get_telegraph_progress() -> float:
	if ai_state != AIState.WINDUP or _windup_total_sec <= 0.001:
		return 0.0
	return clampf(1.0 - (_state_timer / _windup_total_sec), 0.0, 1.0)


func export_snapshot() -> EnemySnapshot:
	var snap: EnemySnapshot = super()
	snap.is_boss = true
	snap.boss_phase = boss_phase
	snap.telegraph_kind = current_attack_kind
	return snap


func reset_encounter() -> void:
	global_position = home_position
	velocity = Vector2.ZERO
	hp = max_hp
	boss_phase = 1
	current_attack_kind = TELEGRAPH_CHARGE
	is_engaged = false
	_attack_cycle_idx = 0
	_phase_2_triggered = false
	_pending_phase_2_event = false
	target_peer_id = 0
	taunt_target_peer_id = 0
	taunt_timer = 0.0
	damage_by_peer.clear()
	threat_by_peer.clear()
	status_effects.clear()
	_knockback_timer = 0.0
	_attack_cooldown = 0.6
	_unreachable_timer = 0.0
	_climbing_ladder = null
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	if _collision_shape != null:
		_collision_shape.disabled = false
	ai_state = AIState.IDLE_PATROL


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
	# Guardrail: Boss resists knockback and stagger during Phase 2 transition roar, and takes reduced knockback overall.
	var in_phase_transition: bool = ai_state == AIState.WINDUP and current_attack_kind == TELEGRAPH_PHASE_TRANSITION
	var boss_kb: Vector2 = Vector2.ZERO if in_phase_transition else knockback * 0.4
	var boss_stagger: float = 0.0 if in_phase_transition else stagger_sec
	var res: Dictionary = super(damage, boss_kb, boss_stagger, slow_mult, slow_sec, attacker_peer_id, attacker_pos, hitstun_sec, threat_mult)

	if str(res.get("outcome", "")) == "hit":
		is_engaged = true
		if is_alive() and not _phase_2_triggered and config != null and hp <= max_hp * config.phase_2_hp_ratio:
			_trigger_phase_2()

	return res


func apply_dot_tick(raw_damage: float, source_peer_id: int, threat_mult: float = 1.0) -> Dictionary:
	var res: Dictionary = super(raw_damage, source_peer_id, threat_mult)
	if str(res.get("outcome", "")) == "hit":
		is_engaged = true
		if is_alive() and not _phase_2_triggered and config != null and hp <= max_hp * config.phase_2_hp_ratio:
			_trigger_phase_2()
	return res


## Guardrail: Knight heavy-block recoil stays clamped inside boss arena bounds and never interrupts Phase 2 transition.
func apply_block_recoil(defender_pos: Vector2, min_x: float = -INF, max_x: float = INF) -> void:
	if ai_state == AIState.DEAD or ai_state == AIState.EVADE_RESET:
		return
	if ai_state == AIState.WINDUP and current_attack_kind == TELEGRAPH_PHASE_TRANSITION:
		return
	var push_dir: float = 1.0 if global_position.x >= defender_pos.x else -1.0
	velocity = Vector2(push_dir * 150.0, -55.0)
	_knockback_timer = maxf(_knockback_timer, 0.22)
	if ai_state == AIState.ATTACK and current_attack_kind == TELEGRAPH_CHARGE:
		ai_state = AIState.RECOVERY
		_state_timer = maxf(0.45, config.attack_recovery_sec if config != null else 0.45)
		_attack_cooldown = config.attack_cooldown_sec if config != null else 1.5
	if min_x < max_x:
		global_position.x = clampf(global_position.x, min_x, max_x)


func _trigger_phase_2() -> void:
	_phase_2_triggered = true
	boss_phase = 2
	_pending_phase_2_event = true
	_attack_cycle_idx = 0
	current_attack_kind = TELEGRAPH_PHASE_TRANSITION
	_windup_total_sec = 1.0
	_state_timer = 1.0
	ai_state = AIState.WINDUP
	velocity.x = 0.0


func step_ai(
	delta: float,
	players_by_peer: Dictionary,
	ladders: Array[ClimbableLadder],
	combat_states_by_peer: Dictionary = {}
) -> Dictionary:
	if config == null or ai_state == AIState.DEAD:
		return {}

	if _pending_phase_2_event:
		_pending_phase_2_event = false
		return {
			"type": "boss_phase_2",
			"mob": self,
		}

	var prev_state: AIState = ai_state
	# Guardrail: Reset Phase 1 5.0s perch/evade timer immediately whenever ANY living engaged player is on ground level.
	if ai_state == AIState.CHASE:
		for pid_val: Variant in players_by_peer.keys():
			var pid: int = int(pid_val)
			if _is_peer_eligible_target(pid, players_by_peer, combat_states_by_peer):
				var p: PlayerController = players_by_peer[pid] as PlayerController
				if (global_position.y - p.global_position.y) <= GROUND_COMBAT_HEIGHT_PX:
					_perch_grace_timer = 0.0
					_unreachable_timer = 0.0
					break
	var action: Dictionary = super(delta, players_by_peer, ladders, combat_states_by_peer)
	if prev_state == AIState.IDLE_PATROL and ai_state == AIState.CHASE:
		is_engaged = true
	return action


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
	var dy: float = to_target.y

	# Decide next boss rotation attack when off cooldown.
	var next_kind: int = _peek_next_attack_kind()
	var can_start_attack: bool = false
	if _climbing_ladder == null and _attack_cooldown <= 0.0:
		if next_kind == TELEGRAPH_TREMOR:
			can_start_attack = abs_dx <= 540.0
		else:
			can_start_attack = abs_dx <= config.attack_range and absf(dy) <= 72.0

	if can_start_attack:
		facing = 1 if to_target.x >= 0.0 else -1
		current_attack_kind = next_kind
		_attack_cycle_idx += 1
		ai_state = AIState.WINDUP
		if current_attack_kind == TELEGRAPH_TREMOR:
			_windup_total_sec = config.tremor_windup_sec
		elif current_attack_kind == TELEGRAPH_SHOCKWAVE:
			_windup_total_sec = 0.65
		else:
			_windup_total_sec = config.attack_windup_sec
		_state_timer = _windup_total_sec
		_attack_fired_this_cycle = false
		_charge_hit_peers.clear()
		velocity.x = 0.0
		_unreachable_timer = 0.0
		_perch_grace_timer = 0.0
		return {}

	return super(delta, target, ladders)


func _peek_next_attack_kind() -> int:
	if boss_phase == 1:
		return TELEGRAPH_CHARGE if (_attack_cycle_idx % 2 == 0) else TELEGRAPH_SHOCKWAVE
	# Phase 2 rotation: Tremor -> Charge -> Shockwave
	var rem: int = _attack_cycle_idx % 3
	if rem == 0:
		return TELEGRAPH_TREMOR
	elif rem == 1:
		return TELEGRAPH_CHARGE
	return TELEGRAPH_SHOCKWAVE


func _step_windup(delta: float, target: PlayerController) -> void:
	_state_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
	_apply_gravity(delta)
	move_and_slide()

	if _state_timer <= 0.0:
		if current_attack_kind == TELEGRAPH_PHASE_TRANSITION:
			ai_state = AIState.CHASE
			_attack_cooldown = 0.6
			return
		if target != null:
			facing = 1 if target.global_position.x >= global_position.x else -1
		ai_state = AIState.ATTACK
		_state_timer = 0.25 if (current_attack_kind == TELEGRAPH_SHOCKWAVE or current_attack_kind == TELEGRAPH_TREMOR) else config.attack_active_sec
		_attack_fired_this_cycle = false
		_charge_hit_peers.clear()


func _step_attack(delta: float) -> Dictionary:
	_state_timer -= delta
	var action: Dictionary = {}

	if current_attack_kind == TELEGRAPH_TREMOR:
		velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
		_apply_gravity(delta)
		move_and_slide()
		if not _attack_fired_this_cycle:
			_attack_fired_this_cycle = true
			action = {
				"type": "cavern_tremor",
				"mob": self,
			}
	elif current_attack_kind == TELEGRAPH_SHOCKWAVE:
		velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
		_apply_gravity(delta)
		move_and_slide()
		if not _attack_fired_this_cycle:
			_attack_fired_this_cycle = true
			action = {
				"type": "spawn_ground_shockwave",
				"mob": self,
				"origin": global_position + Vector2(float(facing) * 28.0, -7.0),
				"facing": facing,
			}
	else:
		# Guardrail: Root halts horizontal movement on Stoneback Matriarch without stalling charge state timer or Phase 2 transition.
		velocity.x = 0.0 if status_effects.is_rooted() else (float(facing) * config.attack_speed * get_speed_multiplier())
		_apply_gravity(delta)
		move_and_slide()
		if is_on_wall() and not status_effects.is_rooted():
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
		ai_state = AIState.RECOVERY
		_state_timer = config.attack_recovery_sec
		_attack_cooldown = config.attack_cooldown_sec
		velocity.x *= 0.25

	return action
