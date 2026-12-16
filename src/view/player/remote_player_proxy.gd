class_name RemotePlayerProxy
extends Node2D
## Lightweight client-side representation of a remote peer inside the same (floor_id, layer_id).
## Uses snapshot interpolation (no local physics simulation) and shares PlayerVisuals.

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

@onready var _visuals: PlayerVisuals = $Visuals
@onready var _name_label: Label = $NameLabel


func _ready() -> void:
	if _visuals != null:
		_visuals.set_remote_tint(Color(0.92, 0.94, 1.0, 0.92))
	_refresh_label()


func configure(remote_peer_id: int, initial_snap: PlayerSnapshot, in_same_party: bool) -> void:
	peer_id = remote_peer_id
	_is_party_member = in_same_party
	global_position = initial_snap.position
	_snapshots.clear()
	push_snapshot(initial_snap)
	_refresh_label()


func set_party_member(in_same_party: bool) -> void:
	_is_party_member = in_same_party
	_refresh_label()


func is_party_member() -> bool:
	return _is_party_member


func is_ghost_peer() -> bool:
	return _is_ghost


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

	if _visuals != null:
		_visuals.apply_external_state(
			snap.state as PlayerController.MoveState,
			snap.facing,
			snap.dodge_cooldown,
			DEFAULT_DODGE_COOLDOWN,
			snap.ledge_opportunity,
			snap.is_blocking,
			snap.is_ghost,
			snap.equipped_item_ids
		)
		_visuals.set_shield_visual(snap.shield_hp > 0.0)
		_visuals.set_chi_visual(snap.chi_empowered)
		_visuals.set_stealth_visual(snap.is_stealthed, _is_party_member)
		_visuals.set_cast_progress(snap.cast_progress, snap.channel_label.begins_with("Casting"))


func trigger_hit_flash(is_heavy: bool, dir_x: float) -> void:
	if _visuals != null:
		_visuals.trigger_hit_flash(is_heavy, dir_x)


func trigger_melee_lunge(dir_x: int, is_heavy: bool) -> void:
	if _visuals != null:
		_visuals.trigger_melee_lunge(dir_x, is_heavy)


func trigger_block_flash(is_heavy: bool) -> void:
	if _visuals != null:
		_visuals.trigger_block_flash(is_heavy)


func _process(_delta: float) -> void:
	if _snapshots.is_empty():
		return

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
		global_position = global_position.lerp(latest.position, 0.35)


func _refresh_label() -> void:
	if _name_label == null:
		return
	if _is_stealthed and not _is_party_member:
		_name_label.visible = false
		return
	_name_label.visible = true
	var prefix: String = "[Party] " if _is_party_member else ""
	var ghost_tag: String = " [GHOST]" if _is_ghost else (" [STEALTH]" if _is_stealthed else "")
	_name_label.text = "%sP%d%s" % [prefix, peer_id, ghost_tag]
	if _is_ghost:
		_name_label.modulate = Color(0.62, 0.94, 1.0, 0.85)
	elif _is_stealthed:
		_name_label.modulate = Color(0.72, 0.62, 1.0, 0.72)
	else:
		_name_label.modulate = Color(0.45, 0.96, 0.62, 1.0) if _is_party_member else Color(0.85, 0.88, 0.95, 0.9)
