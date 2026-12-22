class_name RemotePlayerProxy
extends Node2D
## Lightweight client-side representation of a remote peer inside the same (floor_id, layer_id).
## Uses snapshot interpolation (no local physics simulation) and shares PlayerVisuals.

signal movement_feedback(kind: String, world_pos: Vector2, intensity: float)

const INTERPOLATION_DELAY_SEC: float = 0.085
const MAX_SNAPSHOT_BUFFER: int = 20
const DEFAULT_DODGE_COOLDOWN: float = 1.1

var peer_id: int = 0
var hp_ratio: float = 1.0
var in_combat: bool = false
var _snapshots: Array[Dictionary] = []
var _is_party_member: bool = false
var _is_ghost: bool = false
var _is_stealthed: bool = false
var _last_move_state: int = -1
var _last_vy: float = 0.0
var _step_timer: float = 0.0
var _activity_kind: int = 0
var _activity_facing: int = 1
var _activity_timer: float = 0.0
var _race_id: String = "human"

@onready var _visuals: PlayerVisuals = $Visuals
@onready var _name_label: Label = $NameLabel
var _nameplate: WorldNameplate = null
var _interact_focused: bool = false
var _overlap_suppressed: bool = false


func _ready() -> void:
	# Guardrail: RemotePlayerProxy drives manual snapshot interpolation in _process().
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _visuals != null:
		_visuals.set_remote_tint(Color.WHITE)
	if _name_label != null:
		_name_label.visible = false
	if DisplayServer.get_name() != "headless":
		_nameplate = WorldNameplate.new()
		_nameplate.name = "CompactNameplate"
		add_child(_nameplate)
		_nameplate.configure(
			"P%d" % peer_id,
			-52.0,
			Color(0.76, 0.86, 0.94, 0.88),
			Color(0.95, 0.98, 1.0, 1.0),
			"F",
			true
		)
		_nameplate.scale = Vector2(0.56, 0.56)
		_nameplate.z_index = 6
	_refresh_label()


func set_interact_prompt_visible(shown: bool) -> void:
	if _interact_focused == shown:
		return
	_interact_focused = shown
	_apply_nameplate_visibility()


func set_overlap_suppressed(suppressed: bool) -> void:
	if _overlap_suppressed == suppressed:
		return
	_overlap_suppressed = suppressed
	_apply_nameplate_visibility()


func clamp_speech_bubble_to_camera(cam_min_x: float, cam_max_x: float) -> void:
	if _visuals != null:
		_visuals.clamp_speech_bubble_to_camera(cam_min_x, cam_max_x)


func enable_lantern(cfg: FloorAtmosphereConfig, enabled: bool = true) -> void:
	if _visuals != null:
		_visuals.enable_personal_lantern(cfg, true)
		_visuals.set_lantern_enabled(enabled)


func set_lantern_enabled(enabled: bool) -> void:
	if _visuals != null:
		_visuals.set_lantern_enabled(enabled)


func is_lantern_active() -> bool:
	return _visuals != null and _visuals.is_lantern_active()


func configure(remote_peer_id: int, initial_snap: PlayerSnapshot, in_same_party: bool) -> void:
	peer_id = remote_peer_id
	_is_party_member = in_same_party
	global_position = initial_snap.position
	_snapshots.clear()
	push_snapshot(initial_snap)
	_refresh_label()


func set_party_member(in_same_party: bool) -> void:
	if _is_party_member == in_same_party:
		return
	_is_party_member = in_same_party
	_refresh_label()


func is_party_member() -> bool:
	return _is_party_member


func is_ghost_peer() -> bool:
	return _is_ghost


func is_stealthed_peer() -> bool:
	return _is_stealthed


func get_race_id() -> String:
	return _race_id


func get_facing() -> int:
	return _activity_facing


func show_speech_bubble(text: String, cam_min_x: float = -99999.0, cam_max_x: float = 99999.0) -> void:
	if _visuals != null:
		_visuals.show_speech_bubble(text, cam_min_x, cam_max_x)


func push_snapshot(snap: PlayerSnapshot) -> void:
	hp_ratio = clampf(snap.hp / maxf(1.0, snap.max_hp), 0.0, 1.0)
	in_combat = snap.in_combat
	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	_snapshots.append({
		"time": now_sec,
		"snap": snap,
	})
	while _snapshots.size() > MAX_SNAPSHOT_BUFFER:
		_snapshots.remove_at(0)

	if _is_ghost != snap.is_ghost or _is_stealthed != snap.is_stealthed:
		_is_ghost = snap.is_ghost
		_is_stealthed = snap.is_stealthed
		_refresh_label()

	# Drive subtle remote squash/stretch & attenuated movement SFX/dust (silent while Ghost).
	if not snap.is_ghost and _last_move_state >= 0 and snap.state != _last_move_state:
		if snap.state == int(PlayerController.MoveState.JUMP):
			if _visuals != null:
				_visuals.trigger_jump_stretch()
			movement_feedback.emit("jump", snap.position, 1.0)
		elif (
			(_last_move_state == int(PlayerController.MoveState.FALL) or _last_move_state == int(PlayerController.MoveState.JUMP))
			and (
				snap.state == int(PlayerController.MoveState.IDLE)
				or snap.state == int(PlayerController.MoveState.WALK)
				or snap.state == int(PlayerController.MoveState.RUN)
				or snap.state == int(PlayerController.MoveState.CROUCH)
			)
		):
			var impact: float = maxf(200.0, absf(_last_vy))
			if _visuals != null:
				_visuals.trigger_land_squash(impact)
			movement_feedback.emit("land", snap.position, clampf(impact / 600.0, 0.35, 1.0))
		elif snap.state == int(PlayerController.MoveState.MANTLE):
			movement_feedback.emit("mantle", snap.position, 1.0)
	_last_move_state = snap.state
	_last_vy = snap.velocity.y

	var next_act: int = 0 if snap.is_ghost else snap.activity_kind
	if next_act != _activity_kind:
		_activity_kind = next_act
		_activity_timer = 0.0
	_activity_facing = 1 if snap.facing >= 0 else -1
	_race_id = snap.race_id if not snap.race_id.is_empty() else "human"

	if _visuals != null:
		_visuals.apply_external_state(
			snap.state as PlayerController.MoveState,
			snap.facing,
			snap.dodge_cooldown,
			DEFAULT_DODGE_COOLDOWN,
			snap.ledge_opportunity,
			snap.is_blocking,
			snap.is_ghost,
			snap.equipped_item_ids,
			snap.race_id
		)
		_visuals.set_shield_visual(snap.shield_hp > 0.0)
		_visuals.set_chi_visual(snap.chi_empowered)
		_visuals.set_stealth_visual(snap.is_stealthed, _is_party_member)
		_visuals.set_climb_moving(snap.state == int(PlayerController.MoveState.CLIMB) and absf(snap.velocity.y) > 10.0)
		_visuals.set_cast_progress(snap.cast_progress, snap.channel_label.begins_with("Casting"))
		_visuals.set_activity_state(next_act, snap.activity_tool_tier)


func trigger_attack_anim(dir_x: int = 0) -> void:
	if _visuals != null:
		_visuals.trigger_attack_anim(dir_x)


func trigger_hit_flash(is_heavy: bool, dir_x: float) -> void:
	if _visuals != null:
		_visuals.trigger_hit_flash(is_heavy, dir_x)


func trigger_melee_lunge(dir_x: int, is_heavy: bool, anim_dur_override: float = -1.0) -> void:
	if _visuals != null:
		_visuals.trigger_melee_lunge(dir_x, is_heavy, anim_dur_override)


func trigger_ranged_release(dir_x: int, is_heavy: bool = false, anim_dur_override: float = -1.0) -> void:
	if _visuals != null:
		_visuals.trigger_ranged_release(dir_x, is_heavy, anim_dur_override)


func get_player_visuals() -> PlayerVisuals:
	return _visuals


func trigger_block_flash(is_heavy: bool) -> void:
	if _visuals != null:
		_visuals.trigger_block_flash(is_heavy)


func _process(delta: float) -> void:
	if _snapshots.is_empty():
		return

	if not _is_ghost and (_last_move_state == int(PlayerController.MoveState.WALK) or _last_move_state == int(PlayerController.MoveState.RUN)):
		var cadence: float = 0.25 if _last_move_state == int(PlayerController.MoveState.RUN) else 0.38
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = cadence
			movement_feedback.emit("step_run" if _last_move_state == int(PlayerController.MoveState.RUN) else "step_walk", global_position, 1.0)
	else:
		_step_timer = 0.12

	if _activity_kind != 0 and not _is_ghost:
		var act_evt: String = _activity_kind_to_feedback(_activity_kind)
		if not act_evt.is_empty():
			_activity_timer -= delta
			if _activity_timer <= 0.0:
				_activity_timer = 0.56
				movement_feedback.emit(act_evt, global_position, float(_activity_facing))

	var render_time: float = float(Time.get_ticks_msec()) * 0.001 - INTERPOLATION_DELAY_SEC

	# Prune older frames while retaining at least one bracketing frame before render_time.
	while _snapshots.size() >= 2 and float(_snapshots[1]["time"]) <= render_time:
		_snapshots.remove_at(0)

	if _snapshots.size() >= 2:
		var t0: float = float(_snapshots[0]["time"])
		var t1: float = float(_snapshots[1]["time"])
		var s0: PlayerSnapshot = _snapshots[0]["snap"] as PlayerSnapshot
		var s1: PlayerSnapshot = _snapshots[1]["snap"] as PlayerSnapshot
		var span: float = maxf(0.001, t1 - t0)
		var alpha: float = clampf((render_time - t0) / span, 0.0, 1.0)
		global_position = s0.position.lerp(s1.position, alpha)
	else:
		var latest: PlayerSnapshot = _snapshots[0]["snap"] as PlayerSnapshot
		global_position = global_position.lerp(latest.position, 1.0 - exp(-20.0 * delta))


static func _activity_kind_to_feedback(kind: int) -> String:
	match kind:
		PlayerCombatState.ActivityKind.MINING:
			return "act_mine"
		PlayerCombatState.ActivityKind.LOGGING:
			return "act_chop"
		PlayerCombatState.ActivityKind.BOTANY:
			return "act_botany"
		PlayerCombatState.ActivityKind.SKINNING:
			return "act_skin"
		PlayerCombatState.ActivityKind.CRAFT_SMITH:
			return "act_smith"
		PlayerCombatState.ActivityKind.CRAFT_COOK:
			return "act_cook"
		PlayerCombatState.ActivityKind.CRAFT_ALCHEMY:
			return "act_alchemy"
		PlayerCombatState.ActivityKind.CRAFT_GENERAL:
			return "act_general"
		_:
			return ""


func _refresh_label() -> void:
	if _nameplate == null:
		return
	var prefix: String = "[Party] " if _is_party_member else ""
	var ghost_tag: String = " [Ghost]" if _is_ghost else (" [Stealth]" if _is_stealthed else "")
	var title_txt: String = "%sP%d%s" % [prefix, peer_id, ghost_tag]
	var base_col: Color = Color(0.76, 0.86, 0.94, 0.88)
	if _is_ghost:
		base_col = Color(0.62, 0.94, 1.0, 0.86)
	elif _is_stealthed:
		base_col = Color(0.72, 0.62, 1.0, 0.76)
	elif _is_party_member:
		base_col = Color(0.48, 0.94, 0.66, 0.94)
	_nameplate.set_title(title_txt, base_col)
	_apply_nameplate_visibility()


func _apply_nameplate_visibility() -> void:
	if _nameplate == null or DisplayServer.get_name() == "headless":
		return
	if _is_stealthed and not _is_party_member:
		_nameplate.set_proximity_state(0.0, false, false)
		return
	if _interact_focused:
		_nameplate.set_proximity_state(1.0, true, true)
		_nameplate.z_index = 12
	elif _overlap_suppressed:
		_nameplate.set_proximity_state(0.0, false, false)
	else:
		_nameplate.set_proximity_state(0.88, false, false)
		_nameplate.z_index = 6
