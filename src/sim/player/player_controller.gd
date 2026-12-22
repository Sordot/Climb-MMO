class_name PlayerController
extends CharacterBody2D
## Authoritative simulation controller for the player movement kit (Phase 2 / Slice 0.1+).
## Origin (0, 0) is anchored at the player's feet (bottom-center) so crouch swaps and
## foot-anchored ledge-mantle rays remain identical across all future racial silhouettes.

enum MoveState {
	IDLE,
	WALK,
	RUN,
	JUMP,
	FALL,
	CROUCH,
	CLIMB,
	MANTLE,
	DODGE_ROLL,
}

const LAYER_WORLD_SOLID: int = 1
const LAYER_ONE_WAY_PLATFORM: int = 2
const LAYER_LADDER: int = 3
const LAYER_PLAYER: int = 4

const STANDING_CLEARANCE_SIZE: Vector2 = Vector2(20.0, 44.0)
const DODGE_BUFFER_WINDOW: float = 0.14
const ATTACK_FACING_LOCK_MIN_SEC: float = 0.14
const ATTACK_FACING_LOCK_MAX_SEC: float = 0.24

signal state_changed(previous_state: MoveState, new_state: MoveState)
signal facing_changed(new_facing: int)
signal dodge_cooldown_changed(remaining: float, total: float)
signal ledge_opportunity_changed(available: bool)

@export var config: MovementConfig
## When true, samples local keyboard input each physics tick. Disable when driven by networking.
@export var use_local_input: bool = true
## Server-authoritative combat state (suppresses 2s out-of-combat Auto-Run).
@export var in_combat: bool = false

var peer_id: int = 0
var displacement_epoch: int = 0
var is_ghost: bool = false
var current_state: MoveState = MoveState.IDLE
var facing: int = 1
var is_auto_running: bool = false
var is_dodge_invulnerable: bool = false
var ledge_opportunity_active: bool = false

var _auto_run_timer: float = 0.0
var _auto_run_distance: float = 0.0
var _auto_run_direction: int = 0

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _post_jump_lockout_timer: float = 0.0
var _mantle_buffer_timer: float = 0.0
var _drop_through_timer: float = 0.0
var _ladder_regrab_timer: float = 0.0

var _dodge_timer: float = 0.0
var _dodge_cooldown_remaining: float = 0.0
var _dodge_direction: int = 1
var _dodge_buffer_timer: float = 0.0
var _attack_facing_lock_timer: float = 0.0

var _mantle_elapsed: float = 0.0
var _mantle_start_pos: Vector2 = Vector2.ZERO
var _mantle_target_pos: Vector2 = Vector2.ZERO

var _overlapping_ladders: Array[ClimbableLadder] = []
var _active_ladder: ClimbableLadder = null
var _is_crouch_collider_active: bool = false
var _standing_clearance_shape: RectangleShape2D = null
var _standing_clearance_query: PhysicsShapeQueryParameters2D = null
var _prev_physics_pos: Vector2 = Vector2.ZERO

@onready var _standing_collision: CollisionShape2D = $StandingCollision
@onready var _crouching_collision: CollisionShape2D = $CrouchingCollision
@onready var _ledge_top_ray: RayCast2D = $Sensors/LedgeTopRay
@onready var _ledge_edge_check_ray: RayCast2D = $Sensors/LedgeEdgeCheckRay
@onready var _ledge_clearance_ray: RayCast2D = $Sensors/LedgeClearanceRay
@onready var _stand_clearance_cast: ShapeCast2D = $Sensors/StandClearanceCast
@onready var _solid_floor_cast: ShapeCast2D = $Sensors/SolidFloorCast
@onready var _ladder_detector: Area2D = $LadderDetector


func _ready() -> void:
	if config == null:
		config = MovementConfig.new()

	collision_layer = 1 << (LAYER_PLAYER - 1)
	collision_mask = (1 << (LAYER_WORLD_SOLID - 1)) | (1 << (LAYER_ONE_WAY_PLATFORM - 1))

	_ladder_detector.area_entered.connect(_on_ladder_detector_area_entered)
	_ladder_detector.area_exited.connect(_on_ladder_detector_area_exited)

	_set_crouch_collider(false)
	_sync_ledge_rays()

	_standing_clearance_shape = RectangleShape2D.new()
	_standing_clearance_shape.size = STANDING_CLEARANCE_SIZE
	_standing_clearance_query = PhysicsShapeQueryParameters2D.new()
	_standing_clearance_query.shape = _standing_clearance_shape
	_standing_clearance_query.collision_mask = 1 << (LAYER_WORLD_SOLID - 1)
	_standing_clearance_query.exclude = [get_rid()]
	_prev_physics_pos = global_position
	reset_physics_interpolation()


func get_interpolated_global_position() -> Vector2:
	return _prev_physics_pos.lerp(global_position, Engine.get_physics_interpolation_fraction())


func get_prev_physics_pos() -> Vector2:
	return _prev_physics_pos


func set_prev_physics_pos(pos: Vector2) -> void:
	_prev_physics_pos = pos


func sync_physics_interpolation_snap() -> void:
	_prev_physics_pos = global_position
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not use_local_input:
		return
	var frame: PlayerInputFrame = PlayerInputFrame.sample_local()
	step_simulation(frame, delta)


func step_simulation(frame: PlayerInputFrame, delta: float) -> void:
	_prev_physics_pos = global_position
	_tick_timers(delta)

	if frame.dodge_just_pressed:
		_dodge_buffer_timer = DODGE_BUFFER_WINDOW

	match current_state:
		MoveState.MANTLE:
			_step_mantle(delta)
			return
		MoveState.DODGE_ROLL:
			_step_dodge_roll(delta)
			return
		MoveState.CLIMB:
			_step_climb(frame, delta)
			return
		_:
			pass

	if is_ghost and _attack_facing_lock_timer > 0.0:
		_attack_facing_lock_timer = 0.0

	_update_facing(frame.move_axis)

	# Check buffered dodge roll trigger (pure cooldown, ground-only when allow_air_dodge == false).
	if _dodge_buffer_timer > 0.0 and _can_start_dodge():
		_dodge_buffer_timer = 0.0
		_start_dodge_roll(frame.move_axis)
		return

	# Check ladder entry (W climbs up; S at top of a ladder climbs down).
	if _try_enter_ladder(frame):
		return

	# Buffer jumps and timed airborne ledge-mantle presses.
	if frame.jump_just_pressed:
		if is_on_floor() or _coyote_timer > 0.0:
			_jump_buffer_timer = config.jump_buffer_time
		elif _post_jump_lockout_timer <= 0.0:
			_jump_buffer_timer = config.jump_buffer_time
			_mantle_buffer_timer = config.mantle_input_window

	# Probe ledge mantle opportunity while airborne.
	var ledge_target: Variant = null
	if not is_on_floor():
		ledge_target = _probe_ledge_target()
	_set_ledge_opportunity(ledge_target != null)

	if ledge_target != null and _mantle_buffer_timer > 0.0 and _post_jump_lockout_timer <= 0.0:
		_start_mantle(ledge_target as Vector2)
		return

	# Handle S drop-through on one-way platforms (never drops through world_solid).
	if frame.drop_just_pressed and is_on_floor() and not _is_standing_on_solid():
		_start_drop_through()

	# Determine crouch state (anchored at feet; ceiling clearance prevents premature stand-up).
	var wants_crouch: bool = frame.crouch_held and is_on_floor()
	var must_stay_crouched: bool = _is_crouch_collider_active and not _can_stand_up()
	var crouching: bool = wants_crouch or must_stay_crouched
	_set_crouch_collider(crouching)

	# Execute buffered jump (ground or coyote time) when not trapped under a low ceiling.
	var jumped_this_tick: bool = false
	if _jump_buffer_timer > 0.0 and (is_on_floor() or _coyote_timer > 0.0) and _can_stand_up():
		_set_crouch_collider(false)
		crouching = false
		velocity.y = config.jump_velocity
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		_mantle_buffer_timer = 0.0
		_post_jump_lockout_timer = config.mantle_post_jump_lockout
		jumped_this_tick = true

	# Variable jump cut when releasing Space early on the way up.
	if frame.jump_just_released and velocity.y < 0.0:
		velocity.y *= config.jump_cut_multiplier

	# Update out-of-combat auto-run state.
	_update_auto_run(frame.move_axis, crouching, delta)

	# Horizontal acceleration / deceleration.
	var target_speed: float = _get_target_horizontal_speed(crouching)
	var target_vx: float = frame.move_axis * target_speed
	if is_on_floor() and not jumped_this_tick:
		var accel: float = config.ground_acceleration if absf(target_vx) > 0.01 else config.ground_deceleration
		velocity.x = move_toward(velocity.x, target_vx, accel * delta)
	else:
		var accel: float = config.air_acceleration if absf(target_vx) > 0.01 else config.air_deceleration
		velocity.x = move_toward(velocity.x, target_vx, accel * delta)

	# Apply gravity.
	if not is_on_floor() or jumped_this_tick:
		var grav: float = config.gravity
		if velocity.y > 0.0:
			grav *= config.fall_gravity_multiplier
		velocity.y = minf(velocity.y + grav * delta, config.max_fall_speed)

	var pre_move_x: float = global_position.x
	move_and_slide()

	if is_on_floor() and not crouching and absf(frame.move_axis) > 0.1 and not in_combat:
		_auto_run_distance += absf(global_position.x - pre_move_x)

	if is_on_floor():
		_coyote_timer = config.coyote_time
		_mantle_buffer_timer = 0.0

	_update_locomotion_state(crouching)


## Replays an unacknowledged input frame during client reconciliation with forced sensor updates.
func replay_input_frame(frame: PlayerInputFrame, delta: float) -> void:
	force_sync_sensors()
	step_simulation(frame, delta)


## Forces global transform propagation and updates all raycasts/shapecasts immediately.
## Essential when replaying multiple ticks inside one physics frame during reconciliation.
func force_sync_sensors() -> void:
	force_update_transform()
	_sync_ledge_rays()
	if _ledge_top_ray != null:
		_ledge_top_ray.force_raycast_update()
	if _ledge_edge_check_ray != null:
		_ledge_edge_check_ray.force_raycast_update()
	if _ledge_clearance_ray != null:
		_ledge_clearance_ray.force_raycast_update()
	if _stand_clearance_cast != null:
		_stand_clearance_cast.force_shapecast_update()
	if _solid_floor_cast != null:
		_solid_floor_cast.force_shapecast_update()


func export_snapshot(
	ack_seq: int,
	record: CharacterRecord = null,
	combat_state: PlayerCombatState = null
) -> PlayerSnapshot:
	var snap: PlayerSnapshot = PlayerSnapshot.new()
	snap.peer_id = peer_id
	snap.ack_seq = ack_seq
	snap.displacement_epoch = displacement_epoch
	snap.position = global_position
	snap.velocity = velocity
	snap.state = int(current_state)
	snap.facing = facing
	snap.is_auto_running = is_auto_running
	snap.auto_run_timer = _auto_run_timer
	snap.dodge_timer = _dodge_timer
	snap.dodge_cooldown = _dodge_cooldown_remaining
	snap.dodge_direction = _dodge_direction
	snap.dodge_buffer_timer = _dodge_buffer_timer
	snap.attack_facing_lock_timer = _attack_facing_lock_timer
	snap.drop_through_timer = _drop_through_timer
	snap.mantle_elapsed = _mantle_elapsed
	snap.mantle_start_pos = _mantle_start_pos
	snap.mantle_target_pos = _mantle_target_pos
	snap.crouched = _is_crouch_collider_active
	snap.ledge_opportunity = ledge_opportunity_active
	snap.is_ghost = is_ghost
	if record != null:
		snap.race_id = record.race_id if not record.race_id.is_empty() else "human"
		snap.level = record.level
		snap.xp = record.xp
		snap.xp_to_next = CharacterRecord.get_xp_for_next_level(record.level)
		snap.gold = record.gold
		snap.equipped_item_ids = InventoryService.get_equipped_visual_ids(record)
		snap.potion_count = InventoryService.count_combat_potions_in_bag(record)
	if combat_state != null:
		snap.class_id = combat_state.class_config.class_id if combat_state.class_config != null else "knight"
		snap.hp = combat_state.hp
		snap.max_hp = combat_state.max_hp
		snap.mana = combat_state.mana
		snap.max_mana = combat_state.max_mana
		snap.in_combat = combat_state.is_in_combat()
		snap.is_blocking = combat_state.is_blocking()
		snap.cast_progress = combat_state.get_cast_progress()
		snap.channel_label = combat_state.get_channel_label()
		snap.skill_cooldowns = combat_state.get_cooldowns_packet()
		snap.potion_cooldown = combat_state.potion_cooldown
		snap.shield_hp = combat_state.shield_hp
		snap.chi_empowered = combat_state.is_chi_empowered()
		snap.is_stealthed = combat_state.is_stealthed()
		snap.statuses = combat_state.status_effects.export_packet()
		snap.activity_kind = combat_state.get_active_activity_kind()
		snap.activity_tool_tier = combat_state.get_active_activity_tool_tier()
	else:
		snap.in_combat = in_combat
	return snap


func apply_authoritative_state(snap: PlayerSnapshot, reset_interp: bool = false) -> void:
	displacement_epoch = snap.displacement_epoch
	in_combat = snap.in_combat
	is_ghost = snap.is_ghost
	var jump_dist_sq: float = global_position.distance_squared_to(snap.position)
	global_position = snap.position
	velocity = snap.velocity
	if reset_interp or jump_dist_sq > 4096.0:
		_prev_physics_pos = global_position
		reset_physics_interpolation()

	if snap.facing != facing and (snap.facing == 1 or snap.facing == -1):
		facing = snap.facing
		facing_changed.emit(facing)

	is_auto_running = snap.is_auto_running
	_auto_run_timer = snap.auto_run_timer
	_auto_run_direction = facing if is_auto_running or _auto_run_timer > 0.0 else 0

	_dodge_timer = snap.dodge_timer
	_dodge_cooldown_remaining = snap.dodge_cooldown
	_dodge_direction = snap.dodge_direction
	_dodge_buffer_timer = snap.dodge_buffer_timer
	_attack_facing_lock_timer = 0.0 if is_ghost else maxf(0.0, snap.attack_facing_lock_timer)
	is_dodge_invulnerable = (
		snap.state == int(MoveState.DODGE_ROLL)
		and (config.dodge_duration - _dodge_timer) < config.dodge_iframe_duration
	)
	dodge_cooldown_changed.emit(_dodge_cooldown_remaining, config.dodge_cooldown)

	_drop_through_timer = snap.drop_through_timer
	_mantle_elapsed = snap.mantle_elapsed
	_mantle_start_pos = snap.mantle_start_pos
	_mantle_target_pos = snap.mantle_target_pos

	_set_crouch_collider(snap.crouched)
	var one_way_enabled: bool = _drop_through_timer <= 0.0 and snap.state != int(MoveState.CLIMB)
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, one_way_enabled)
	_set_ledge_opportunity(snap.ledge_opportunity)
	var restored_state: MoveState = snap.state as MoveState
	if (
		restored_state == MoveState.IDLE
		or restored_state == MoveState.WALK
		or restored_state == MoveState.RUN
		or restored_state == MoveState.CROUCH
	):
		_coyote_timer = config.coyote_time
	_set_state(restored_state)

	force_sync_sensors()


func apply_combat_impulse(impulse: Vector2, bump_epoch: bool = true) -> void:
	clear_attack_facing_lock()
	if current_state == MoveState.CLIMB:
		_exit_ladder()
	elif current_state == MoveState.MANTLE:
		_set_state(MoveState.FALL)
	_reset_auto_run()
	velocity = impulse
	if bump_epoch:
		displacement_epoch += 1
	force_sync_sensors()


func apply_combat_teleport(new_feet_pos: Vector2) -> void:
	clear_attack_facing_lock()
	if current_state == MoveState.CLIMB:
		_exit_ladder()
	elif current_state == MoveState.MANTLE or current_state == MoveState.DODGE_ROLL:
		is_dodge_invulnerable = false
		_dodge_timer = 0.0
		_set_crouch_collider(false)
	_reset_auto_run()
	global_position = new_feet_pos
	velocity = Vector2(velocity.x * 0.35, minf(velocity.y, 0.0))
	displacement_epoch += 1
	_set_state(MoveState.FALL if not is_on_floor() else MoveState.IDLE)
	force_sync_sensors()
	_prev_physics_pos = global_position
	reset_physics_interpolation()


func set_facing_direct(new_facing: int) -> void:
	var dir: int = 1 if new_facing >= 0 else -1
	if dir != facing:
		facing = dir
		_sync_ledge_rays()
		facing_changed.emit(facing)


## Locks authoritative facing cleanly during active swing frames (capped 0.14s-0.24s).
func lock_attack_facing(new_facing: int, duration_sec: float = 0.16) -> void:
	set_facing_direct(new_facing)
	_attack_facing_lock_timer = clampf(duration_sec, ATTACK_FACING_LOCK_MIN_SEC, ATTACK_FACING_LOCK_MAX_SEC)


func clear_attack_facing_lock() -> void:
	_attack_facing_lock_timer = 0.0


func is_attack_facing_locked() -> bool:
	return _attack_facing_lock_timer > 0.0


func get_attack_facing_lock_remaining() -> float:
	return _attack_facing_lock_timer


## Resets transient traversal state cleanly when transferring between discrete floors.
func reset_for_zone_transfer(new_pos: Vector2) -> void:
	global_position = new_pos
	velocity = Vector2.ZERO
	displacement_epoch += 1
	_reset_auto_run()
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_post_jump_lockout_timer = 0.0
	_mantle_buffer_timer = 0.0
	_drop_through_timer = 0.0
	_ladder_regrab_timer = 0.0
	_dodge_timer = 0.0
	_dodge_buffer_timer = 0.0
	_attack_facing_lock_timer = 0.0
	is_dodge_invulnerable = false
	_active_ladder = null
	_overlapping_ladders.clear()
	_set_crouch_collider(false)
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	_set_ledge_opportunity(false)
	_set_state(MoveState.IDLE)
	force_sync_sensors()
	_prev_physics_pos = global_position
	reset_physics_interpolation()


## Clears stale ladder references when reparented across isolated SubViewport World2Ds.
func on_reparented_layer() -> void:
	_overlapping_ladders.clear()
	if current_state == MoveState.CLIMB:
		_active_ladder = null
		set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, _drop_through_timer <= 0.0)
		_set_state(MoveState.FALL if not is_on_floor() else MoveState.IDLE)
	force_sync_sensors()


func _tick_timers(delta: float) -> void:
	if _coyote_timer > 0.0:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	if _post_jump_lockout_timer > 0.0:
		_post_jump_lockout_timer = maxf(0.0, _post_jump_lockout_timer - delta)
	if _mantle_buffer_timer > 0.0:
		_mantle_buffer_timer = maxf(0.0, _mantle_buffer_timer - delta)
	if _ladder_regrab_timer > 0.0:
		_ladder_regrab_timer = maxf(0.0, _ladder_regrab_timer - delta)

	if _drop_through_timer > 0.0:
		_drop_through_timer = maxf(0.0, _drop_through_timer - delta)
		if _drop_through_timer <= 0.0 and current_state != MoveState.CLIMB:
			set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)

	if _dodge_cooldown_remaining > 0.0:
		_dodge_cooldown_remaining = maxf(0.0, _dodge_cooldown_remaining - delta)
	if _dodge_buffer_timer > 0.0:
		_dodge_buffer_timer = maxf(0.0, _dodge_buffer_timer - delta)
		dodge_cooldown_changed.emit(_dodge_cooldown_remaining, config.dodge_cooldown)
	if _attack_facing_lock_timer > 0.0:
		_attack_facing_lock_timer = maxf(0.0, _attack_facing_lock_timer - delta)


func _update_facing(move_axis: float) -> void:
	if _attack_facing_lock_timer > 0.0:
		return
	var next_facing: int = facing
	if move_axis > 0.1:
		next_facing = 1
	elif move_axis < -0.1:
		next_facing = -1

	if next_facing != facing:
		facing = next_facing
		_sync_ledge_rays()
		facing_changed.emit(facing)


func _sync_ledge_rays() -> void:
	if _ledge_top_ray == null or config == null:
		return

	var f: float = float(facing)
	# All ledge raycast offsets are strictly measured upward from the player's feet (y = 0).
	var probe_span: float = maxf(4.0, config.ledge_max_height_from_feet - config.ledge_min_height_from_feet)

	_ledge_top_ray.position = Vector2(f * config.ledge_probe_distance, -config.ledge_max_height_from_feet)
	_ledge_top_ray.target_position = Vector2(0.0, probe_span)

	_ledge_edge_check_ray.position = Vector2(0.0, -config.ledge_max_height_from_feet)
	_ledge_edge_check_ray.target_position = Vector2(0.0, probe_span)

	_ledge_clearance_ray.position = Vector2(0.0, -config.ledge_clearance_height_from_feet)
	_ledge_clearance_ray.target_position = Vector2(f * (config.ledge_probe_distance + 4.0), 0.0)


func _probe_ledge_target() -> Variant:
	force_update_transform()
	_sync_ledge_rays()
	_ledge_top_ray.force_raycast_update()
	_ledge_edge_check_ray.force_raycast_update()
	_ledge_clearance_ray.force_raycast_update()

	if not _ledge_top_ray.is_colliding():
		return null
	if _ledge_edge_check_ray.is_colliding():
		return null
	if _ledge_clearance_ray.is_colliding():
		return null

	var hit_normal: Vector2 = _ledge_top_ray.get_collision_normal()
	if hit_normal.y > -0.7:
		return null

	var hit_point: Vector2 = _ledge_top_ray.get_collision_point()
	var landing_pos: Vector2 = Vector2(
		global_position.x + float(facing) * config.mantle_forward_offset,
		hit_point.y
	)

	if not _has_standing_room_at(landing_pos):
		return null

	return landing_pos


func _has_standing_room_at(feet_pos: Vector2) -> bool:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if _standing_clearance_query == null:
		_standing_clearance_shape = RectangleShape2D.new()
		_standing_clearance_shape.size = STANDING_CLEARANCE_SIZE
		_standing_clearance_query = PhysicsShapeQueryParameters2D.new()
		_standing_clearance_query.shape = _standing_clearance_shape
		_standing_clearance_query.collision_mask = 1 << (LAYER_WORLD_SOLID - 1)
		_standing_clearance_query.exclude = [get_rid()]
	_standing_clearance_query.transform = Transform2D(0.0, feet_pos + Vector2(0.0, -STANDING_CLEARANCE_SIZE.y * 0.5 - 2.0))
	var hits: Array[Dictionary] = space_state.intersect_shape(_standing_clearance_query, 1)
	return hits.is_empty()


func _start_mantle(target_pos: Vector2) -> void:
	_mantle_start_pos = global_position
	_mantle_target_pos = target_pos
	_mantle_elapsed = 0.0
	_mantle_buffer_timer = 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	velocity = Vector2.ZERO
	_reset_auto_run()
	_set_crouch_collider(false)
	_set_ledge_opportunity(false)
	_set_state(MoveState.MANTLE)


func _step_mantle(delta: float) -> void:
	_mantle_elapsed += delta
	var duration: float = maxf(0.01, config.mantle_duration)
	var t: float = clampf(_mantle_elapsed / duration, 0.0, 1.0)

	# Two-phase L-curve: lift over the ledge corner first, then pull forward onto the surface.
	var vertical_t: float = clampf(t / 0.65, 0.0, 1.0)
	var horizontal_t: float = clampf((t - 0.35) / 0.65, 0.0, 1.0)
	var eased_y: float = 1.0 - pow(1.0 - vertical_t, 2.0)
	var eased_x: float = horizontal_t * horizontal_t * (3.0 - 2.0 * horizontal_t)

	global_position = Vector2(
		lerpf(_mantle_start_pos.x, _mantle_target_pos.x, eased_x),
		lerpf(_mantle_start_pos.y, _mantle_target_pos.y, eased_y)
	)
	velocity = Vector2.ZERO

	if t >= 1.0:
		global_position = _mantle_target_pos
		_set_state(MoveState.IDLE)


func _can_start_dodge() -> bool:
	if _dodge_cooldown_remaining > 0.0:
		return false
	if not config.allow_air_dodge and not is_on_floor():
		return false
	return true


func _start_dodge_roll(move_axis: float) -> void:
	clear_attack_facing_lock()
	if absf(move_axis) > 0.1:
		_dodge_direction = 1 if move_axis > 0.0 else -1
		_update_facing(move_axis)
	else:
		_dodge_direction = facing

	_dodge_timer = config.dodge_duration
	_dodge_cooldown_remaining = config.dodge_cooldown
	is_dodge_invulnerable = config.dodge_iframe_duration > 0.0
	_reset_auto_run()
	_set_crouch_collider(true)
	_set_ledge_opportunity(false)
	velocity = Vector2(float(_dodge_direction) * config.dodge_speed, 0.0)
	dodge_cooldown_changed.emit(_dodge_cooldown_remaining, config.dodge_cooldown)
	_set_state(MoveState.DODGE_ROLL)


func _step_dodge_roll(delta: float) -> void:
	_dodge_timer = maxf(0.0, _dodge_timer - delta)
	var elapsed: float = config.dodge_duration - _dodge_timer
	is_dodge_invulnerable = elapsed < config.dodge_iframe_duration

	velocity.x = float(_dodge_direction) * config.dodge_speed
	if not is_on_floor():
		velocity.y = minf(velocity.y + config.gravity * delta, config.max_fall_speed)
	else:
		velocity.y = 0.0

	move_and_slide()

	if _dodge_timer <= 0.0:
		is_dodge_invulnerable = false
		var must_crouch: bool = not _can_stand_up()
		_set_crouch_collider(must_crouch)
		velocity.x *= 0.45
		if must_crouch:
			_set_state(MoveState.CROUCH)
		elif is_on_floor():
			_set_state(MoveState.IDLE)
		else:
			_set_state(MoveState.FALL)


func _try_enter_ladder(frame: PlayerInputFrame) -> bool:
	if _ladder_regrab_timer > 0.0 or _overlapping_ladders.is_empty():
		return false

	var ladder: ClimbableLadder = _find_nearest_ladder()
	if ladder == null:
		return false

	var climb_up_intent: bool = frame.climb_up_held and ladder.can_climb_up_from(global_position.y)
	var climb_down_intent: bool = frame.drop_held and ladder.can_climb_down_from(global_position.y)
	if not climb_up_intent and not climb_down_intent:
		return false

	_active_ladder = ladder
	clear_attack_facing_lock()
	_reset_auto_run()
	_set_crouch_collider(false)
	_set_ledge_opportunity(false)
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, false)
	velocity = Vector2.ZERO

	if climb_down_intent and is_on_floor() and not _is_standing_on_solid():
		global_position.y += 4.0

	_set_state(MoveState.CLIMB)
	return true


func _step_climb(frame: PlayerInputFrame, delta: float) -> void:
	if _active_ladder == null or not _overlapping_ladders.has(_active_ladder):
		_exit_ladder()
		return

	if frame.jump_just_pressed:
		_exit_ladder()
		velocity.y = config.jump_velocity * config.ladder_jump_multiplier
		velocity.x = frame.move_axis * config.walk_speed
		_ladder_regrab_timer = config.ladder_regrab_cooldown
		_post_jump_lockout_timer = config.mantle_post_jump_lockout
		_set_state(MoveState.JUMP)
		return

	var climb_dir: float = 0.0
	if frame.climb_up_held:
		climb_dir -= 1.0
	if frame.drop_held:
		climb_dir += 1.0

	velocity.y = climb_dir * config.climb_speed

	if absf(frame.move_axis) > 0.1:
		_update_facing(frame.move_axis)
		velocity.x = frame.move_axis * config.climb_horizontal_speed
	else:
		velocity.x = 0.0
		global_position.x = lerpf(
			global_position.x,
			_active_ladder.get_center_x(),
			minf(1.0, config.ladder_center_snap_speed * delta)
		)

	move_and_slide()

	# Reached the top platform cleanly (0.5px safety margin above one-way surface).
	if climb_dir < 0.0 and global_position.y <= _active_ladder.get_top_y():
		global_position.y = _active_ladder.get_top_y() - 0.5
		velocity = Vector2.ZERO
		_exit_ladder()
		_set_state(MoveState.IDLE)
		return

	# Reached solid ground at the bottom of the ladder.
	if climb_dir > 0.0 and is_on_floor():
		_exit_ladder()
		_set_state(MoveState.IDLE)
		return


func _exit_ladder() -> void:
	_active_ladder = null
	if _drop_through_timer <= 0.0:
		set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, true)
	if not is_on_floor():
		_set_state(MoveState.FALL)
	else:
		_set_state(MoveState.IDLE)


func _start_drop_through() -> void:
	_drop_through_timer = config.drop_through_duration
	set_collision_mask_value(LAYER_ONE_WAY_PLATFORM, false)
	velocity.y = maxf(velocity.y, config.drop_through_nudge_velocity)
	_coyote_timer = 0.0


func _update_auto_run(move_axis: float, crouching: bool, delta: float) -> void:
	if in_combat or crouching or absf(move_axis) < 0.1:
		_reset_auto_run()
		return

	var input_dir: int = 1 if move_axis > 0.0 else -1
	if input_dir != _auto_run_direction:
		_reset_auto_run()
		_auto_run_direction = input_dir

	# Preserve active auto-run across jumps while holding the same direction; accumulate only on floor.
	if is_on_floor():
		_auto_run_timer += delta
		var time_met: bool = _auto_run_timer >= config.auto_run_delay
		var distance_met: bool = config.auto_run_distance <= 0.0 or _auto_run_distance >= config.auto_run_distance
		if time_met and distance_met:
			is_auto_running = true


func _reset_auto_run() -> void:
	is_auto_running = false
	_auto_run_timer = 0.0
	_auto_run_distance = 0.0
	_auto_run_direction = 0


func _get_target_horizontal_speed(crouching: bool) -> float:
	if crouching:
		return config.crouch_speed
	if is_auto_running and not in_combat:
		return config.run_speed
	return config.walk_speed


func _update_locomotion_state(crouching: bool) -> void:
	if not is_on_floor():
		_set_state(MoveState.JUMP if velocity.y < 0.0 else MoveState.FALL)
	elif crouching:
		_set_state(MoveState.CROUCH)
	elif absf(velocity.x) > 8.0:
		_set_state(MoveState.RUN if is_auto_running else MoveState.WALK)
	else:
		_set_state(MoveState.IDLE)


func _set_crouch_collider(crouched: bool) -> void:
	if _is_crouch_collider_active == crouched:
		return
	_is_crouch_collider_active = crouched
	_standing_collision.disabled = crouched
	_crouching_collision.disabled = not crouched


func _can_stand_up() -> bool:
	if not _is_crouch_collider_active:
		return true
	force_update_transform()
	_stand_clearance_cast.force_shapecast_update()
	return not _stand_clearance_cast.is_colliding()


func _is_standing_on_solid() -> bool:
	force_update_transform()
	_solid_floor_cast.force_shapecast_update()
	return _solid_floor_cast.is_colliding()


func _find_nearest_ladder() -> ClimbableLadder:
	var best: ClimbableLadder = null
	var best_dist: float = INF
	for ladder: ClimbableLadder in _overlapping_ladders:
		if not is_instance_valid(ladder):
			continue
		var dist: float = absf(global_position.x - ladder.get_center_x())
		if dist < best_dist:
			best_dist = dist
			best = ladder
	return best


func _set_state(next_state: MoveState) -> void:
	if next_state == current_state:
		return
	var prev: MoveState = current_state
	current_state = next_state
	state_changed.emit(prev, next_state)


func _set_ledge_opportunity(available: bool) -> void:
	if available == ledge_opportunity_active:
		return
	ledge_opportunity_active = available
	ledge_opportunity_changed.emit(available)


func _on_ladder_detector_area_entered(area: Area2D) -> void:
	if area is ClimbableLadder:
		var ladder: ClimbableLadder = area as ClimbableLadder
		if not _overlapping_ladders.has(ladder):
			_overlapping_ladders.append(ladder)


func _on_ladder_detector_area_exited(area: Area2D) -> void:
	if area is ClimbableLadder:
		var ladder: ClimbableLadder = area as ClimbableLadder
		_overlapping_ladders.erase(ladder)


func get_dodge_cooldown_remaining() -> float:
	return _dodge_cooldown_remaining


func get_auto_run_progress() -> float:
	if config == null or config.auto_run_delay <= 0.0:
		return 0.0
	return clampf(_auto_run_timer / config.auto_run_delay, 0.0, 1.0)
