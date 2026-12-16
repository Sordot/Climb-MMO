class_name ClientWorldController
extends Node
## Client-only world renderer, local input prediction, server reconciliation replay,
## remote peer/enemy/projectile interpolation, corpse marker, and combat VFX layer.

signal vendor_range_exited()

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/player/player.tscn")
const REMOTE_PROXY_SCENE: PackedScene = preload("res://scenes/entities/player/remote_player_proxy.tscn")
const ENEMY_PROXY_SCENE: PackedScene = preload("res://scenes/entities/enemies/enemy_proxy.tscn")
const FLOOR_CONFIG_PATHS: Array[String] = [
	"res://data/floors/floor_01_config.tres",
	"res://data/floors/floor_02_config.tres",
	"res://data/floors/dungeon_sunken_den_config.tres",
]

const MAX_PENDING_INPUTS: int = 120
const REDUNDANT_INPUT_SEND_COUNT: int = 3
const RECONCILE_POS_TOLERANCE: float = 4.0
const VENDOR_AUTO_CLOSE_RADIUS: float = 96.0
const SKILL_BUFFER_WINDOW_SEC: float = 0.14
const SKILL_BUFFER_LEAD_SEC: float = 0.025

var _floor_configs: Dictionary = {}
var _floor_scenes: Dictionary = {}

var _current_floor_id: String = ""
var _current_floor: FloorBase = null
var _local_player: PlayerController = null
var _camera: FollowCamera = null
var _vfx_layer: CombatVfxLayer = null
var _corpse_marker: CorpseMarker = null

var _is_ghost: bool = false
var _corpse_floor_id: String = ""
var _corpse_pos: Vector2 = Vector2.ZERO
var _was_near_vendor: bool = false
var _personal_node_cooldowns: Dictionary = {}
var _ui_panel_blocks_skills: bool = false
var _bot_enabled: bool = false
var _bot_pilot: DevBotPilot = DevBotPilot.new()
var _last_local_snap: PlayerSnapshot = null
var _local_peer_id: int = 0
var _audio_manager: CombatAudioManager = null

# Client-side 140 ms skill input buffer (cleared immediately on defensive cancels, Ghost, or UI panels).
var _buffered_skill_slot: int = -1
var _buffered_skill_timer: float = 0.0
var _buffered_aim_dir: Vector2 = Vector2.RIGHT

## peer_id -> RemotePlayerProxy
var _remote_proxies: Dictionary = {}
## mob_uid -> EnemyProxy
var _enemy_proxies: Dictionary = {}
## proj_uid -> ProjectileProxy
var _projectile_proxies: Dictionary = {}
## trap_uid -> TrapProxy
var _trap_proxies: Dictionary = {}
var _party_member_ids: Array[int] = []
var _pending_movement_config: MovementConfig = null

var _next_input_seq: int = 1
var _last_displacement_epoch: int = -1
var _pending_inputs: Array[PlayerInputFrame] = []
var _predicted_positions: Dictionary = {}


func _ready() -> void:
	for path: String in FLOOR_CONFIG_PATHS:
		var res: Resource = load(path)
		if res is FloorConfig:
			var cfg: FloorConfig = res as FloorConfig
			_floor_configs[cfg.floor_id] = cfg
			var scene: Resource = load(cfg.scene_path)
			if scene is PackedScene:
				_floor_scenes[cfg.floor_id] = scene as PackedScene


func clear_world() -> void:
	_pending_inputs.clear()
	_predicted_positions.clear()
	_remote_proxies.clear()
	_enemy_proxies.clear()
	_projectile_proxies.clear()
	_trap_proxies.clear()
	_local_player = null
	_camera = null
	_vfx_layer = null
	_corpse_marker = null
	_was_near_vendor = false
	_current_floor_id = ""
	_last_displacement_epoch = -1
	_last_local_snap = null
	_bot_pilot.reset()
	_clear_skill_buffer()
	if is_instance_valid(_current_floor):
		_current_floor.queue_free()
	_current_floor = null


func load_floor(floor_id: String, spawn_pos: Vector2, local_peer_id: int) -> void:
	if not _floor_scenes.has(floor_id):
		push_error("ClientWorldController: Missing scene for floor_id '%s'" % floor_id)
		return

	clear_world()
	_current_floor_id = floor_id
	_local_peer_id = local_peer_id

	var packed: PackedScene = _floor_scenes[floor_id] as PackedScene
	_current_floor = packed.instantiate() as FloorBase
	add_child(_current_floor)

	_vfx_layer = CombatVfxLayer.new()
	_vfx_layer.name = "CombatVfxLayer"
	_current_floor.add_child(_vfx_layer)

	_local_player = PLAYER_SCENE.instantiate() as PlayerController
	_local_player.name = "LocalPlayer_%d" % local_peer_id
	_local_player.peer_id = local_peer_id
	_local_player.use_local_input = false
	_current_floor.get_entities_container().add_child(_local_player)
	_local_player.reset_for_zone_transfer(spawn_pos)
	_local_player.is_ghost = _is_ghost
	if _pending_movement_config != null:
		_local_player.config = _pending_movement_config

	_camera = FollowCamera.new()
	_camera.name = "FollowCamera"
	_current_floor.add_child(_camera)
	_camera.target_path = _camera.get_path_to(_local_player)
	_camera.set_target(_local_player)
	_camera.make_current()

	_sync_corpse_marker()
	_refresh_gathering_node_visuals()


func set_corpse_state(is_ghost: bool, corpse_floor_id: String, corpse_pos: Vector2) -> void:
	_is_ghost = is_ghost
	_corpse_floor_id = corpse_floor_id
	_corpse_pos = corpse_pos
	if _is_ghost:
		_clear_skill_buffer()
	if is_instance_valid(_local_player):
		_local_player.is_ghost = _is_ghost
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).set_ghost_visual(_is_ghost)
	_sync_corpse_marker()
	_refresh_gathering_node_visuals()


func _sync_corpse_marker() -> void:
	if is_instance_valid(_corpse_marker):
		_corpse_marker.queue_free()
		_corpse_marker = null

	if not _is_ghost or _corpse_floor_id.is_empty() or _corpse_floor_id != _current_floor_id:
		return
	if not is_instance_valid(_current_floor):
		return

	_corpse_marker = CorpseMarker.new()
	_corpse_marker.name = "LocalCorpseMarker"
	_corpse_marker.global_position = _corpse_pos
	_current_floor.add_child(_corpse_marker)


func on_phase_changed() -> void:
	# Seamless mid-stride phasing: keep floor, local player, and CorpseMarker intact; swap layer proxies.
	for proxy_val: Variant in _remote_proxies.values():
		var proxy: RemotePlayerProxy = proxy_val as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.queue_free()
	_remote_proxies.clear()

	for enemy_val: Variant in _enemy_proxies.values():
		var eproxy: EnemyProxy = enemy_val as EnemyProxy
		if is_instance_valid(eproxy):
			eproxy.queue_free()
	_enemy_proxies.clear()

	for proj_val: Variant in _projectile_proxies.values():
		var pproxy: ProjectileProxy = proj_val as ProjectileProxy
		if is_instance_valid(pproxy):
			pproxy.queue_free()
	_projectile_proxies.clear()

	for trap_val: Variant in _trap_proxies.values():
		var tproxy: TrapProxy = trap_val as TrapProxy
		if is_instance_valid(tproxy):
			tproxy.queue_free()
	_trap_proxies.clear()


func set_party_members(member_ids: Array[int]) -> void:
	_party_member_ids = member_ids.duplicate()
	for peer_val: Variant in _remote_proxies.keys():
		var pid: int = int(peer_val)
		var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.set_party_member(_party_member_ids.has(pid))


func set_ui_panel_blocks_skills(blocked: bool) -> void:
	_ui_panel_blocks_skills = blocked
	if blocked:
		_clear_skill_buffer()


func set_audio_manager(manager: CombatAudioManager) -> void:
	_audio_manager = manager


func set_local_movement_config(cfg: MovementConfig) -> void:
	_pending_movement_config = cfg
	if is_instance_valid(_local_player) and cfg != null:
		_local_player.config = cfg


func set_bot_enabled(enabled: bool) -> void:
	_bot_enabled = enabled
	_bot_pilot.reset()
	_clear_skill_buffer()
	if _bot_enabled and is_instance_valid(_vfx_layer):
		_vfx_layer.set_aim_reticle(false, Vector2.ZERO)


func _clear_skill_buffer() -> void:
	_buffered_skill_slot = -1
	_buffered_skill_timer = 0.0


func is_bot_enabled() -> bool:
	return _bot_enabled


func apply_dungeon_state(arena_sealed: bool, boss_defeated: bool) -> void:
	if not is_instance_valid(_current_floor):
		return
	_current_floor.set_arena_sealed(arena_sealed)
	_current_floor.set_boss_defeated(boss_defeated)


func has_active_player() -> bool:
	return is_instance_valid(_local_player)


func get_current_floor() -> FloorBase:
	return _current_floor


func get_local_player_position() -> Vector2:
	if is_instance_valid(_local_player):
		return _local_player.global_position
	return Vector2.ZERO


func get_corpse_info() -> Dictionary:
	return {
		"is_ghost": _is_ghost,
		"floor_id": _corpse_floor_id,
		"position": _corpse_pos,
	}


func set_personal_node_cooldowns(cooldowns_by_uid: Dictionary) -> void:
	_personal_node_cooldowns = cooldowns_by_uid.duplicate()
	_refresh_gathering_node_visuals()


func _refresh_gathering_node_visuals() -> void:
	if not is_instance_valid(_current_floor):
		return
	for node: GatheringNode in _current_floor.get_gathering_nodes():
		var rem: float = float(_personal_node_cooldowns.get(node.node_uid, 0.0))
		node.set_personal_cooldown(rem)


func sample_and_predict(delta: float) -> Array:
	if not is_instance_valid(_local_player):
		return []

	var seq: int = _next_input_seq
	_next_input_seq += 1

	var frame: PlayerInputFrame = null
	if _bot_enabled:
		var enemy_list: Array[EnemyProxy] = []
		for e_val: Variant in _enemy_proxies.values():
			if e_val is EnemyProxy:
				enemy_list.append(e_val as EnemyProxy)
		var remote_list: Array[RemotePlayerProxy] = []
		for r_val: Variant in _remote_proxies.values():
			if r_val is RemotePlayerProxy:
				remote_list.append(r_val as RemotePlayerProxy)
		frame = _bot_pilot.generate_frame(seq, delta, _local_player, _last_local_snap, enemy_list, remote_list)
	else:
		var player_center: Vector2 = _local_player.global_position + Vector2(0.0, -24.0)
		var mouse_world: Vector2 = _local_player.get_global_mouse_position()
		var aim_vec: Vector2 = mouse_world - player_center
		var move_input: float = Input.get_axis(&"move_left", &"move_right")
		var local_class_id: String = _last_local_snap.class_id if _last_local_snap != null else "knight"

		# Forgiving facing/aim: snap cursor when >= 6px offset; fall back to held move direction or facing.
		var is_ranged_aim_class: bool = (local_class_id == "wizard" or local_class_id == "trapper" or local_class_id == "mystic")
		var aim_dir: Vector2 = Vector2(float(_local_player.facing), 0.0)
		if is_ranged_aim_class:
			if aim_vec.length_squared() >= 36.0:
				aim_dir = aim_vec.normalized()
			elif absf(move_input) > 0.1:
				aim_dir = Vector2(signf(move_input), 0.0)
		else:
			if absf(aim_vec.x) >= 6.0:
				aim_dir = Vector2(signf(aim_vec.x), 0.0)
			elif absf(move_input) > 0.1:
				aim_dir = Vector2(signf(move_input), 0.0)

		# Subtle client-only mouse-aim reticle for ranged classes (disabled on headless or when UI panels open).
		if is_instance_valid(_vfx_layer):
			var show_reticle: bool = is_ranged_aim_class and not _is_ghost and not _ui_panel_blocks_skills
			_vfx_layer.set_aim_reticle(show_reticle, mouse_world)

		# Suppress ALL combat skills while any UI panel (M, C, T, I, Vendor) is open,
		# and suppress LMB/RMB whenever hovering interactive HUD/Dev Overlay buttons.
		var allow_all_skills: bool = not _ui_panel_blocks_skills
		var allow_mouse_skills: bool = allow_all_skills and not _is_pointer_over_interactive_ui()
		frame = PlayerInputFrame.sample_local(seq, aim_dir, allow_mouse_skills, allow_all_skills)

		# Buffer hygiene & 140 ms skill input buffer:
		# Clear stale buffered attacks immediately on Dodge Roll, Ghost state, or defensive RMB cancel.
		if _is_ghost or _ui_panel_blocks_skills or frame.dodge_just_pressed:
			_clear_skill_buffer()
		elif frame.skill_slot_pressed == 1 and (local_class_id == "knight" or local_class_id == "wizard" or local_class_id == "bandit" or local_class_id == "trapper"):
			# Defensive RMB (Block / Blink / Vanish / Disengage Vault) cancels any buffered offensive press immediately.
			_clear_skill_buffer()
		elif frame.skill_slot_pressed >= 0:
			if _is_local_skill_ready(frame.skill_slot_pressed):
				_clear_skill_buffer()
			else:
				_buffered_skill_slot = frame.skill_slot_pressed
				_buffered_skill_timer = SKILL_BUFFER_WINDOW_SEC
				_buffered_aim_dir = frame.aim_dir
				frame.skill_slot_pressed = -1
		elif _buffered_skill_slot >= 0:
			_buffered_skill_timer -= delta
			if _buffered_skill_timer <= 0.0:
				_clear_skill_buffer()
			elif _is_local_skill_ready(_buffered_skill_slot):
				frame.skill_slot_pressed = _buffered_skill_slot
				frame.aim_dir = _buffered_aim_dir
				_clear_skill_buffer()

	_local_player.step_simulation(frame, delta)

	_pending_inputs.append(frame)
	_predicted_positions[seq] = _local_player.global_position

	while _pending_inputs.size() > MAX_PENDING_INPUTS:
		var dropped: PlayerInputFrame = _pending_inputs.pop_front() as PlayerInputFrame
		_predicted_positions.erase(dropped.seq)

	_update_world_prompts()

	var batch: Array = []
	var start_idx: int = maxi(0, _pending_inputs.size() - REDUNDANT_INPUT_SEND_COUNT)
	for i: int in range(start_idx, _pending_inputs.size()):
		batch.append(_pending_inputs[i].to_packet())
	return batch


func _is_pointer_over_interactive_ui() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	if hovered == null:
		return false
	if hovered is BaseButton or hovered is LineEdit:
		return true
	var curr: Node = hovered
	while curr != null:
		if curr is CanvasLayer:
			return true
		curr = curr.get_parent()
	return false


func apply_world_snapshot(
	local_peer_id: int,
	player_packets: Array,
	enemy_packets: Array,
	proj_packets: Array,
	fixed_delta: float,
	trap_packets: Array = []
) -> Dictionary:
	if not is_instance_valid(_current_floor) or not is_instance_valid(_local_player):
		return {"local_player": null, "boss": null}

	var local_snap: PlayerSnapshot = null
	var seen_remotes: Dictionary = {}

	for pkt_val: Variant in player_packets:
		var snap: PlayerSnapshot = PlayerSnapshot.from_packet(pkt_val as Array)
		if snap.peer_id == local_peer_id:
			local_snap = snap
			_last_local_snap = snap
			_reconcile_local_player(snap, fixed_delta)
		elif snap.peer_id > 0:
			seen_remotes[snap.peer_id] = true
			_update_remote_peer(snap)

	var to_remove_remotes: Array[int] = []
	for existing_val: Variant in _remote_proxies.keys():
		var pid: int = int(existing_val)
		if not seen_remotes.has(pid):
			to_remove_remotes.append(pid)
	for pid: int in to_remove_remotes:
		var proxy: RemotePlayerProxy = _remote_proxies[pid] as RemotePlayerProxy
		_remote_proxies.erase(pid)
		if is_instance_valid(proxy):
			proxy.queue_free()

	var boss_snap: EnemySnapshot = _sync_enemies(enemy_packets)
	_sync_projectiles(proj_packets)
	_sync_traps(trap_packets)
	return {"local_player": local_snap, "boss": boss_snap}


func _is_local_skill_ready(slot_index: int) -> bool:
	if _is_ghost or not is_instance_valid(_local_player) or _last_local_snap == null:
		return false
	if _local_player.current_state == PlayerController.MoveState.MANTLE or _local_player.current_state == PlayerController.MoveState.DODGE_ROLL:
		return false
	if slot_index < 0 or slot_index >= _last_local_snap.skill_cooldowns.size():
		return false
	var cd_rem: float = float(_last_local_snap.skill_cooldowns[slot_index])
	if cd_rem > SKILL_BUFFER_LEAD_SEC:
		return false
	var casting_now: bool = _last_local_snap.cast_progress > 0.001 and _last_local_snap.channel_label.begins_with("Casting")
	if casting_now and not (slot_index == 1 and _last_local_snap.class_id == "wizard"):
		return false
	return true


func play_combat_events(events: Array) -> void:
	if is_instance_valid(_vfx_layer):
		_vfx_layer.push_events(events)

	var listener_pos: Vector2 = get_local_player_position()
	for ev_val: Variant in events:
		var ev: Array = ev_val as Array
		if ev.size() < 6:
			continue
		var kind: String = str(ev[0])
		var world_pos: Vector2 = Vector2(float(ev[1]), float(ev[2]))

		if kind == "melee_arc":
			var dir_x: int = int(roundf(float(ev[6]))) if ev.size() >= 7 else 1
			var is_heavy: bool = ev.size() >= 8 and int(ev[7]) != 0
			var actor_peer: int = int(ev[8]) if ev.size() >= 9 else 0
			var sfx_id: String = str(ev[9]) if ev.size() >= 10 else "sword_swing"
			_trigger_player_melee_lunge(actor_peer, dir_x, is_heavy)
			if _audio_manager != null and not sfx_id.is_empty():
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, actor_peer == _local_peer_id)

		elif kind == "hit_impact":
			var dir_x: float = float(ev[4])
			var is_heavy: bool = int(ev[5]) != 0
			var target_kind: int = int(ev[6]) if ev.size() >= 7 else 0
			var target_id: int = int(ev[7]) if ev.size() >= 8 else 0
			var actor_peer: int = int(ev[8]) if ev.size() >= 9 else 0
			var sfx_id: String = str(ev[9]) if ev.size() >= 10 else ""

			if target_kind == 1 and _enemy_proxies.has(target_id):
				var eproxy: EnemyProxy = _enemy_proxies[target_id] as EnemyProxy
				if is_instance_valid(eproxy):
					eproxy.trigger_hit_flash(is_heavy, dir_x)
			elif target_kind == 2:
				_trigger_player_hit_flash(target_id, is_heavy, dir_x)

			var involves_local: bool = (actor_peer == _local_peer_id) or (target_kind == 2 and target_id == _local_peer_id)
			if involves_local and is_instance_valid(_camera):
				var trauma: float = 0.36 if is_heavy else 0.14
				_camera.add_trauma(trauma, Vector2(dir_x, -0.25))
			if _audio_manager != null and not sfx_id.is_empty():
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, involves_local)

		elif kind == "shield_block_hit":
			var dir_x: float = float(ev[4])
			var is_heavy: bool = int(ev[5]) != 0
			var defender_peer: int = int(ev[6]) if ev.size() >= 7 else 0
			var sfx_id: String = str(ev[7]) if ev.size() >= 8 else "shield_clang"
			_trigger_player_block_flash(defender_peer, is_heavy)
			var is_local_def: bool = (defender_peer == _local_peer_id)
			if is_local_def and is_instance_valid(_camera):
				_camera.add_trauma(0.40 if is_heavy else 0.18, Vector2(-dir_x, 0.0))
			if _audio_manager != null and not sfx_id.is_empty():
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, is_local_def, 1.5 if is_heavy else 0.0)

		elif kind == "block_start" or kind == "aoe_ring" or kind == "blink_flash" or kind == "tether":
			var actor_peer: int = int(ev[6]) if ev.size() >= 7 else 0
			var sfx_id: String = str(ev[7]) if ev.size() >= 8 else ""
			if _audio_manager != null and not sfx_id.is_empty():
				var is_local: bool = (actor_peer == _local_peer_id or actor_peer == 0)
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, is_local, 0.0, sfx_id == "boss_roar")

		elif kind == "sfx":
			var actor_peer: int = int(roundf(float(ev[4])))
			var sfx_id: String = str(ev[6]) if ev.size() >= 7 else ""
			if _audio_manager != null and not sfx_id.is_empty():
				var is_local: bool = (actor_peer == _local_peer_id or actor_peer == 0)
				_audio_manager.play_sfx(sfx_id, world_pos, listener_pos, is_local, 0.0, sfx_id == "boss_roar")

		elif kind == "tremor_hit":
			var trauma: float = float(ev[4])
			if is_instance_valid(_camera) and listener_pos.distance_to(world_pos) <= 720.0:
				_camera.add_trauma(trauma, Vector2(0.0, 1.0))


func _trigger_player_melee_lunge(peer_id: int, dir_x: int, is_heavy: bool) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).trigger_melee_lunge(dir_x, is_heavy)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_melee_lunge(dir_x, is_heavy)


func _trigger_player_hit_flash(peer_id: int, is_heavy: bool, dir_x: float) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).trigger_hit_flash(is_heavy, dir_x)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_hit_flash(is_heavy, dir_x)


func _trigger_player_block_flash(peer_id: int, is_heavy: bool) -> void:
	if peer_id == _local_peer_id and is_instance_valid(_local_player):
		var visuals_node: Node = _local_player.get_node_or_null("Visuals")
		if visuals_node is PlayerVisuals:
			(visuals_node as PlayerVisuals).trigger_block_flash(is_heavy)
	elif _remote_proxies.has(peer_id):
		var rproxy: RemotePlayerProxy = _remote_proxies[peer_id] as RemotePlayerProxy
		if is_instance_valid(rproxy):
			rproxy.trigger_block_flash(is_heavy)


func _on_enemy_windup_started(world_pos: Vector2, is_boss_mob: bool) -> void:
	if _audio_manager == null:
		return
	var listener_pos: Vector2 = get_local_player_position()
	var sfx: String = "enemy_telegraph"
	_audio_manager.play_sfx(sfx, world_pos, listener_pos, is_boss_mob, 1.0 if is_boss_mob else -1.5, is_boss_mob)


func _reconcile_local_player(snap: PlayerSnapshot, fixed_delta: float) -> void:
	_local_player.in_combat = snap.in_combat
	_local_player.is_ghost = snap.is_ghost
	if snap.is_ghost:
		_clear_skill_buffer()
	var visuals_node: Node = _local_player.get_node_or_null("Visuals")
	if visuals_node is PlayerVisuals:
		var pvis: PlayerVisuals = visuals_node as PlayerVisuals
		pvis.set_blocking_visual(snap.is_blocking)
		pvis.set_ghost_visual(snap.is_ghost)
		pvis.set_shield_visual(snap.shield_hp > 0.0)
		pvis.set_chi_visual(snap.chi_empowered)
		pvis.set_stealth_visual(snap.is_stealthed, true)
		pvis.set_cast_progress(snap.cast_progress, snap.channel_label.begins_with("Casting"))
		pvis.apply_equipped_visuals(snap.equipped_item_ids)

	var has_predicted_at_ack: bool = _predicted_positions.has(snap.ack_seq)
	var predicted_at_ack: Vector2 = _local_player.global_position
	if has_predicted_at_ack:
		predicted_at_ack = _predicted_positions[snap.ack_seq] as Vector2

	while not _pending_inputs.is_empty() and _pending_inputs[0].seq <= snap.ack_seq:
		var acked: PlayerInputFrame = _pending_inputs.pop_front() as PlayerInputFrame
		_predicted_positions.erase(acked.seq)

	var epoch_changed: bool = _last_displacement_epoch >= 0 and snap.displacement_epoch != _last_displacement_epoch
	if _last_displacement_epoch < 0:
		_last_displacement_epoch = snap.displacement_epoch

	if epoch_changed:
		_last_displacement_epoch = snap.displacement_epoch
		_local_player.apply_authoritative_state(snap)
		for frame: PlayerInputFrame in _pending_inputs:
			_local_player.replay_input_frame(frame, fixed_delta)
			_predicted_positions[frame.seq] = _local_player.global_position
		return

	var pos_error: float = predicted_at_ack.distance_to(snap.position)
	var state_mismatch: bool = _pending_inputs.is_empty() and int(_local_player.current_state) != snap.state

	if pos_error <= RECONCILE_POS_TOLERANCE and not state_mismatch:
		return

	var pre_reconcile_pos: Vector2 = _local_player.global_position

	_local_player.apply_authoritative_state(snap)
	for frame: PlayerInputFrame in _pending_inputs:
		_local_player.replay_input_frame(frame, fixed_delta)
		_predicted_positions[frame.seq] = _local_player.global_position

	var visual_delta: Vector2 = pre_reconcile_pos - _local_player.global_position
	if visual_delta.length() > 0.5 and visual_delta.length() < 64.0 and visuals_node is PlayerVisuals:
		(visuals_node as PlayerVisuals).add_reconciliation_offset(visual_delta)


func _update_remote_peer(snap: PlayerSnapshot) -> void:
	var in_party: bool = _party_member_ids.has(snap.peer_id)
	if _remote_proxies.has(snap.peer_id):
		var proxy: RemotePlayerProxy = _remote_proxies[snap.peer_id] as RemotePlayerProxy
		if is_instance_valid(proxy):
			proxy.set_party_member(in_party)
			proxy.push_snapshot(snap)
			return

	var new_proxy: RemotePlayerProxy = REMOTE_PROXY_SCENE.instantiate() as RemotePlayerProxy
	new_proxy.name = "RemotePeer_%d" % snap.peer_id
	_current_floor.get_entities_container().add_child(new_proxy)
	new_proxy.configure(snap.peer_id, snap, in_party)
	_remote_proxies[snap.peer_id] = new_proxy


func _sync_enemies(enemy_packets: Array) -> EnemySnapshot:
	var seen_mobs: Dictionary = {}
	var active_boss: EnemySnapshot = null
	for pkt_val: Variant in enemy_packets:
		var snap: EnemySnapshot = EnemySnapshot.from_packet(pkt_val as Array)
		if snap.mob_uid <= 0:
			continue
		seen_mobs[snap.mob_uid] = true
		if snap.is_boss and snap.hp > 0.0 and active_boss == null:
			active_boss = snap
		if _enemy_proxies.has(snap.mob_uid):
			var existing: EnemyProxy = _enemy_proxies[snap.mob_uid] as EnemyProxy
			if is_instance_valid(existing):
				existing.apply_snapshot(snap)
				continue
		var proxy: EnemyProxy = ENEMY_PROXY_SCENE.instantiate() as EnemyProxy
		proxy.name = "EnemyProxy_%d" % snap.mob_uid
		_current_floor.get_entities_container().add_child(proxy)
		proxy.windup_started.connect(_on_enemy_windup_started)
		proxy.configure(snap, _local_peer_id)
		_enemy_proxies[snap.mob_uid] = proxy

	var dead_mobs: Array[int] = []
	for uid_val: Variant in _enemy_proxies.keys():
		var uid: int = int(uid_val)
		if not seen_mobs.has(uid):
			dead_mobs.append(uid)
	for uid: int in dead_mobs:
		var proxy: EnemyProxy = _enemy_proxies[uid] as EnemyProxy
		_enemy_proxies.erase(uid)
		if is_instance_valid(proxy):
			proxy.queue_free()
	return active_boss


func _sync_projectiles(proj_packets: Array) -> void:
	var seen_projs: Dictionary = {}
	for pkt_val: Variant in proj_packets:
		var snap: ProjectileSnapshot = ProjectileSnapshot.from_packet(pkt_val as Array)
		if snap.proj_uid <= 0:
			continue
		seen_projs[snap.proj_uid] = true
		if _projectile_proxies.has(snap.proj_uid):
			var existing: ProjectileProxy = _projectile_proxies[snap.proj_uid] as ProjectileProxy
			if is_instance_valid(existing):
				existing.apply_snapshot(snap)
				continue
		var proxy: ProjectileProxy = ProjectileProxy.new()
		proxy.name = "ProjProxy_%d" % snap.proj_uid
		_current_floor.get_entities_container().add_child(proxy)
		proxy.configure(snap)
		_projectile_proxies[snap.proj_uid] = proxy

	var gone_projs: Array[int] = []
	for uid_val: Variant in _projectile_proxies.keys():
		var uid: int = int(uid_val)
		if not seen_projs.has(uid):
			gone_projs.append(uid)
	for uid: int in gone_projs:
		var proxy: ProjectileProxy = _projectile_proxies[uid] as ProjectileProxy
		_projectile_proxies.erase(uid)
		if is_instance_valid(proxy):
			proxy.queue_free()


func _sync_traps(trap_packets: Array) -> void:
	var seen_traps: Dictionary = {}
	for pkt_val: Variant in trap_packets:
		var snap: TrapSnapshot = TrapSnapshot.from_packet(pkt_val as Array)
		if snap.trap_uid <= 0:
			continue
		seen_traps[snap.trap_uid] = true
		if _trap_proxies.has(snap.trap_uid):
			var existing: TrapProxy = _trap_proxies[snap.trap_uid] as TrapProxy
			if is_instance_valid(existing):
				existing.apply_snapshot(snap)
				continue
		var proxy: TrapProxy = TrapProxy.new()
		proxy.name = "TrapProxy_%d" % snap.trap_uid
		_current_floor.get_entities_container().add_child(proxy)
		proxy.configure(snap)
		_trap_proxies[snap.trap_uid] = proxy

	var gone_traps: Array[int] = []
	for uid_val: Variant in _trap_proxies.keys():
		var uid: int = int(uid_val)
		if not seen_traps.has(uid):
			gone_traps.append(uid)
	for uid: int in gone_traps:
		var proxy: TrapProxy = _trap_proxies[uid] as TrapProxy
		_trap_proxies.erase(uid)
		if is_instance_valid(proxy):
			proxy.queue_free()


func _update_world_prompts() -> void:
	if not is_instance_valid(_current_floor) or not is_instance_valid(_local_player):
		return

	var feet_pos: Vector2 = _local_player.global_position

	# Ghosts see Corpse reclaim prompt and NEVER see Portal or Vendor prompts.
	if is_instance_valid(_corpse_marker):
		_corpse_marker.update_proximity(feet_pos)

	for portal: ZonePortal in _current_floor.get_portals():
		portal.set_prompt_visible(portal.visible and not _is_ghost and portal.is_position_in_range(feet_pos))

	for gnode: GatheringNode in _current_floor.get_gathering_nodes():
		gnode.set_prompt_visible(not _is_ghost and gnode.is_position_in_range(feet_pos))

	var near_any_vendor: bool = false
	for vendor: VendorNpc in _current_floor.get_vendors():
		var in_prompt_range: bool = not _is_ghost and vendor.is_position_in_range(feet_pos)
		vendor.set_prompt_visible(in_prompt_range)
		if not _is_ghost and feet_pos.distance_to(vendor.global_position) <= VENDOR_AUTO_CLOSE_RADIUS:
			near_any_vendor = true

	if _was_near_vendor and not near_any_vendor:
		vendor_range_exited.emit()
	_was_near_vendor = near_any_vendor
