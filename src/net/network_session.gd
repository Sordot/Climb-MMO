class_name NetworkSession
extends Node
## Authoritative ENet server & client session coordinator (Slice 0.3).
## Runs identical RPC paths on both dedicated/headless server and clients.
## Enforces server-side movement, combat, enemy AI, interest management by (floor_id, layer_id),
## X-position hysteresis Hub <-> Wing phasing, party wing-sync, and Level 4 floor gating.

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 32
const SNAPSHOT_TICK_INTERVAL: int = 2 # 30 Hz broadcast at 60 Hz physics tick
const MAX_INPUT_QUEUE_SIZE: int = 16
const MAX_INPUTS_PER_SERVER_TICK: int = 2

const CLASS_CONFIG_PATHS: Array[String] = [
	"res://data/classes/knight_class.tres",
	"res://data/classes/wizard_class.tres",
]

signal server_started(port: int)
signal client_connected(peer_id: int)
signal client_disconnected(reason: String)
signal local_zone_updated(floor_id: String, layer_id: String, level: int)
signal local_party_updated(party_id: int, member_ids: Array[int])
signal local_class_updated(class_id: String)
signal local_combat_snapshot_updated(snap: PlayerSnapshot)
signal server_notice_received(message: String, is_error: bool)
signal server_telemetry_updated(summary_text: String)

var is_server_mode: bool = false
var is_client_mode: bool = false

## class_id -> ClassConfig
var _class_configs: Dictionary = {}

# Server-only systems
var _zone_manager: ZoneInstanceManager = null
var _repository: CharacterRepository = null
var _party_service: PartyService = null
## peer_id -> CharacterRecord
var _peer_records: Dictionary = {}
## peer_id -> PlayerCombatState
var _peer_combat_states: Dictionary = {}
## peer_id -> Array[PlayerInputFrame]
var _peer_input_queues: Dictionary = {}
## peer_id -> int (highest seq accepted into queue)
var _peer_highest_queued_seq: Dictionary = {}
## peer_id -> int (last seq processed on physics tick)
var _peer_last_processed_seq: Dictionary = {}
## peer_id -> PlayerInputFrame (last frame for held continuation when queue briefly dry)
var _peer_last_frame: Dictionary = {}
var _snapshot_tick_counter: int = 0
var _telemetry_timer: float = 0.0

# Client-only systems
var _client_world: ClientWorldController = null
var _local_peer_id: int = 0
var _current_floor_id: String = ""
var _current_layer_id: String = ""
var _current_instance_key: String = ""
var _local_level: int = 1
var _local_class_id: String = "knight"
var _local_party_id: int = 0
var _local_party_members: Array[int] = []


func _ready() -> void:
	for path: String in CLASS_CONFIG_PATHS:
		var res: Resource = load(path)
		if res is ClassConfig:
			var cfg: ClassConfig = res as ClassConfig
			_class_configs[cfg.class_id] = cfg

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func get_class_config(class_id: String) -> ClassConfig:
	if _class_configs.has(class_id):
		return _class_configs[class_id] as ClassConfig
	if _class_configs.has("knight"):
		return _class_configs["knight"] as ClassConfig
	return null


func start_server(port: int = DEFAULT_PORT) -> Error:
	shutdown()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		push_error("NetworkSession: Failed to bind ENet server on port %d (err=%d)" % [port, err])
		return err

	multiplayer.multiplayer_peer = peer
	is_server_mode = true
	is_client_mode = false

	_repository = InMemoryCharacterRepository.new()
	_party_service = PartyService.new()
	_zone_manager = ZoneInstanceManager.new()
	_zone_manager.name = "ZoneInstanceManager"
	add_child(_zone_manager)
	_zone_manager.ensure_instance("floor_01", "hub")

	print("[SERVER] Authoritative ENet server listening on port %d" % port)
	server_started.emit(port)
	_emit_server_telemetry()
	return OK


func start_client(host: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	shutdown()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(host, port)
	if err != OK:
		push_error("NetworkSession: Failed to create ENet client for %s:%d (err=%d)" % [host, port, err])
		return err

	multiplayer.multiplayer_peer = peer
	is_server_mode = false
	is_client_mode = true

	_client_world = ClientWorldController.new()
	_client_world.name = "ClientWorldController"
	add_child(_client_world)
	return OK


func shutdown() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

	is_server_mode = false
	is_client_mode = false

	_peer_records.clear()
	_peer_combat_states.clear()
	_peer_input_queues.clear()
	_peer_highest_queued_seq.clear()
	_peer_last_processed_seq.clear()
	_peer_last_frame.clear()

	if is_instance_valid(_zone_manager):
		_zone_manager.queue_free()
	_zone_manager = null

	if is_instance_valid(_client_world):
		_client_world.queue_free()
	_client_world = null

	_local_peer_id = 0
	_current_floor_id = ""
	_current_layer_id = ""
	_current_instance_key = ""


func _physics_process(delta: float) -> void:
	if is_server_mode:
		_server_physics_tick(delta)
	elif is_client_mode:
		_client_physics_tick(delta)


func _server_physics_tick(delta: float) -> void:
	if _zone_manager == null:
		return

	# 1. Step each connected peer's movement, skill execution, mobile cast windups, and phasing.
	for peer_val: Variant in _peer_records.keys():
		var peer_id: int = int(peer_val)
		var player: PlayerController = _zone_manager.get_player(peer_id)
		var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
		var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(peer_id)
		if player == null or cstate == null or inst == null:
			continue

		var queue: Array = _peer_input_queues.get(peer_id, []) as Array
		var steps_processed: int = 0
		if not queue.is_empty():
			while not queue.is_empty() and steps_processed < MAX_INPUTS_PER_SERVER_TICK:
				var frame: PlayerInputFrame = queue.pop_front() as PlayerInputFrame
				player.step_simulation(frame, delta)
				_peer_last_processed_seq[peer_id] = frame.seq
				_peer_last_frame[peer_id] = frame.duplicate_held_only()

				if frame.skill_slot_pressed >= 0:
					_handle_server_skill_trigger(peer_id, player, cstate, inst, frame)

				steps_processed += 1
		elif _peer_last_frame.has(peer_id):
			var held_frame: PlayerInputFrame = _peer_last_frame[peer_id] as PlayerInputFrame
			player.step_simulation(held_frame, delta)

		# Tick cooldowns, OOC regen, combat timer, and mobile cast completion (e.g., Pyroclasm).
		var completed_cast: Dictionary = cstate.tick(delta, player)
		if not completed_cast.is_empty() and inst.combat_runtime != null:
			inst.combat_runtime.execute_player_skill(
				peer_id,
				player,
				cstate,
				completed_cast["skill"] as SkillConfig,
				completed_cast["aim_dir"] as Vector2
			)

		# Server-side Hub <-> Wing hysteresis check (±16px around phase_threshold_x).
		var party_members: Array[int] = _party_service.get_party_members(peer_id)
		var phase_result: Dictionary = _zone_manager.check_phase_hysteresis(peer_id, party_members)
		if not phase_result.is_empty():
			var new_floor: String = str(phase_result["floor_id"])
			var new_layer: String = str(phase_result["new_layer"])
			print("[SERVER] Peer %d phased seamlessly: %s::%s -> %s::%s" % [
				peer_id,
				new_floor,
				str(phase_result["old_layer"]),
				new_floor,
				new_layer,
			])
			_rpc_phase_layer.rpc_id(peer_id, new_floor, new_layer)
			_emit_server_telemetry()

	# 2. Step each active zone instance's CombatZoneRuntime (enemies, projectiles, bump damage).
	var all_defeated: Array[int] = []
	for inst: ZoneInstanceManager.ZoneInstance in _zone_manager.get_all_instances():
		if inst.combat_runtime == null:
			continue
		if inst.peers.is_empty() and inst.layer_id == "hub":
			continue

		var players_in_inst: Dictionary = {}
		var combat_in_inst: Dictionary = {}
		for peer_id: int in inst.peers:
			var p: PlayerController = _zone_manager.get_player(peer_id)
			var cs: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
			if p != null and cs != null:
				players_in_inst[peer_id] = p
				combat_in_inst[peer_id] = cs

		var defeated_here: Array[int] = inst.combat_runtime.step_runtime(delta, players_in_inst, combat_in_inst)
		for dead_id: int in defeated_here:
			if not all_defeated.has(dead_id):
				all_defeated.append(dead_id)

		var events: Array = inst.combat_runtime.consume_pending_events()
		if not events.is_empty():
			for recipient_id: int in inst.peers:
				_rpc_combat_events.rpc_id(recipient_id, inst.key, events)

	# 3. Handle defeated players (Slice 0.3 temporary respawn at current floor's Central Safe Zone).
	for dead_peer_id: int in all_defeated:
		_respawn_defeated_peer(dead_peer_id)

	# 4. Broadcast interest-managed snapshots at 30 Hz ONLY to peers inside each (floor_id, layer_id).
	_snapshot_tick_counter += 1
	if _snapshot_tick_counter >= SNAPSHOT_TICK_INTERVAL:
		_snapshot_tick_counter = 0
		_broadcast_zone_snapshots()

	_telemetry_timer += delta
	if _telemetry_timer >= 1.0:
		_telemetry_timer = 0.0
		_emit_server_telemetry()


func _handle_server_skill_trigger(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	frame: PlayerInputFrame
) -> void:
	if inst.combat_runtime == null:
		return
	var trigger_res: Dictionary = cstate.try_trigger_skill(frame.skill_slot_pressed, frame.aim_dir, player)
	var status: String = str(trigger_res.get("status", ""))
	if status == "execute":
		inst.combat_runtime.execute_player_skill(
			peer_id,
			player,
			cstate,
			trigger_res["skill"] as SkillConfig,
			trigger_res["aim_dir"] as Vector2
		)
	elif status == "rejected":
		var reason: String = str(trigger_res.get("reason", ""))
		if not reason.is_empty():
			_rpc_server_notice.rpc_id(peer_id, reason, true)


func _respawn_defeated_peer(peer_id: int) -> void:
	var record: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	if record == null or cstate == null:
		return

	var current_floor: String = _zone_manager.get_peer_floor_id(peer_id)
	if current_floor.is_empty():
		current_floor = record.floor_id

	cstate.configure(cstate.class_config, record.level, true)
	var result: Dictionary = _zone_manager.transfer_peer_to_floor(peer_id, current_floor, "center")
	if result.is_empty():
		return

	_peer_input_queues[peer_id] = []
	_peer_last_frame.erase(peer_id)

	var party_id: int = _party_service.get_party_id(peer_id)
	var party_members: Array[int] = _party_service.get_party_members(peer_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2

	print("[SERVER] Peer %d defeated -> respawned at %s::hub" % [peer_id, current_floor])
	_rpc_enter_zone.rpc_id(peer_id, current_floor, "hub", spawn_pos, record.level, record.class_id, party_id, party_members)
	_rpc_server_notice.rpc_id(peer_id, "Defeated! Respawned at Central Safe Zone.", true)
	_emit_server_telemetry()


func _broadcast_zone_snapshots() -> void:
	for inst: ZoneInstanceManager.ZoneInstance in _zone_manager.get_all_instances():
		if inst.peers.is_empty():
			continue

		var player_packets: Array = []
		for peer_id: int in inst.peers:
			var player: PlayerController = _zone_manager.get_player(peer_id)
			if player == null:
				continue
			var ack_seq: int = int(_peer_last_processed_seq.get(peer_id, 0))
			var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
			var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
			var level: int = rec.level if rec != null else 1
			player_packets.append(player.export_snapshot(ack_seq, level, cstate).to_packet())

		var enemy_packets: Array = inst.combat_runtime.export_enemy_packets() if inst.combat_runtime != null else []
		var proj_packets: Array = inst.combat_runtime.export_projectile_packets() if inst.combat_runtime != null else []

		for recipient_id: int in inst.peers:
			_rpc_receive_snapshot.rpc_id(recipient_id, inst.key, player_packets, enemy_packets, proj_packets)


func _client_physics_tick(delta: float) -> void:
	if _client_world == null or not _client_world.has_active_player():
		return
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return

	var input_batch: Array = _client_world.sample_and_predict(delta)
	if not input_batch.is_empty():
		_rpc_submit_inputs.rpc_id(1, _current_floor_id, input_batch)

	if Input.is_action_just_pressed(&"interact"):
		_rpc_request_interact.rpc_id(1)


# --- Client Public Actions (Called by Dev Debug Overlay) ---

func request_dev_level_up() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_level_up.rpc_id(1)


func request_party_toggle() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_toggle.rpc_id(1)


func request_class_switch() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_class_switch.rpc_id(1)


# --- Multiplayer Peer Lifecycle Callbacks ---

func _on_peer_connected(peer_id: int) -> void:
	if not is_server_mode:
		return

	var char_id: String = "dev_peer_%d" % peer_id
	var record: CharacterRecord = _repository.load_or_create(char_id)
	_peer_records[peer_id] = record
	_peer_input_queues[peer_id] = []
	_peer_highest_queued_seq[peer_id] = 0
	_peer_last_processed_seq[peer_id] = 0

	var class_cfg: ClassConfig = get_class_config(record.class_id)
	var cstate: PlayerCombatState = PlayerCombatState.new()
	cstate.configure(class_cfg, record.level, true)
	_peer_combat_states[peer_id] = cstate

	var player: PlayerController = _zone_manager.spawn_peer(peer_id, record.floor_id, "hub", record.spawn_id)
	if player != null and class_cfg != null and class_cfg.movement_config != null:
		player.config = class_cfg.movement_config

	var spawn_pos: Vector2 = player.global_position if player != null else Vector2.ZERO
	var party_id: int = _party_service.get_party_id(peer_id)
	var party_members: Array[int] = _party_service.get_party_members(peer_id)

	print("[SERVER] Peer %d joined -> %s::hub (%s Lv %d)" % [peer_id, record.floor_id, record.class_id, record.level])
	_rpc_enter_zone.rpc_id(peer_id, record.floor_id, "hub", spawn_pos, record.level, record.class_id, party_id, party_members)
	_emit_server_telemetry()


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_server_mode:
		return

	print("[SERVER] Peer %d disconnected" % peer_id)
	var affected_party_peers: Array[int] = _party_service.remove_peer(peer_id)
	_zone_manager.remove_peer(peer_id)
	_peer_records.erase(peer_id)
	_peer_combat_states.erase(peer_id)
	_peer_input_queues.erase(peer_id)
	_peer_highest_queued_seq.erase(peer_id)
	_peer_last_processed_seq.erase(peer_id)
	_peer_last_frame.erase(peer_id)

	for member_id: int in affected_party_peers:
		if member_id != peer_id and _peer_records.has(member_id):
			_push_party_state(member_id)

	_emit_server_telemetry()


func _on_connected_to_server() -> void:
	_local_peer_id = multiplayer.get_unique_id()
	client_connected.emit(_local_peer_id)


func _on_connection_failed() -> void:
	client_disconnected.emit("Connection failed")


func _on_server_disconnected() -> void:
	if is_instance_valid(_client_world):
		_client_world.clear_world()
	client_disconnected.emit("Disconnected from server")


# --- Client -> Server RPCs ---

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_submit_inputs(client_floor_id: String, input_batch: Array) -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peer_input_queues.has(sender_id):
		return
	if client_floor_id != _zone_manager.get_peer_floor_id(sender_id):
		return

	var queue: Array = _peer_input_queues[sender_id] as Array
	var highest_seq: int = int(_peer_highest_queued_seq.get(sender_id, 0))

	for pkt_val: Variant in input_batch:
		var frame: PlayerInputFrame = PlayerInputFrame.from_packet(pkt_val as Array)
		if frame.seq <= highest_seq:
			continue
		highest_seq = frame.seq
		queue.append(frame)

	while queue.size() > MAX_INPUT_QUEUE_SIZE:
		queue.pop_front()

	_peer_highest_queued_seq[sender_id] = highest_seq


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_interact() -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var player: PlayerController = _zone_manager.get_player(sender_id)
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(sender_id)
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if player == null or floor_node == null or record == null:
		return

	var portal: ZonePortal = floor_node.find_portal_at(player.global_position)
	if portal == null:
		return

	var target_cfg: FloorConfig = _zone_manager.get_floor_config(portal.target_floor_id)
	if target_cfg == null:
		return

	if record.level < target_cfg.min_level:
		var msg: String = "Access Denied: %s requires Level %d (Current: Lv %d)" % [
			target_cfg.display_name,
			target_cfg.min_level,
			record.level,
		]
		print("[SERVER] Rejected Peer %d transition -> %s (%s)" % [sender_id, target_cfg.floor_id, msg])
		_rpc_server_notice.rpc_id(sender_id, msg, true)
		return

	var result: Dictionary = _zone_manager.transfer_peer_to_floor(sender_id, portal.target_floor_id, portal.target_spawn_id)
	if result.is_empty():
		return

	record.floor_id = str(result["floor_id"])
	record.spawn_id = portal.target_spawn_id
	_repository.save(record)

	_peer_input_queues[sender_id] = []
	_peer_last_frame.erase(sender_id)

	var party_id: int = _party_service.get_party_id(sender_id)
	var party_members: Array[int] = _party_service.get_party_members(sender_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2

	print("[SERVER] Peer %d transitioned -> %s::hub" % [sender_id, record.floor_id])
	_rpc_enter_zone.rpc_id(sender_id, record.floor_id, "hub", spawn_pos, record.level, record.class_id, party_id, party_members)
	_rpc_server_notice.rpc_id(sender_id, "Entered %s" % target_cfg.display_name, false)
	_emit_server_telemetry()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_level_up() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	if record == null:
		return

	if record.level >= CharacterRecord.MAX_PHASE_0_LEVEL:
		_rpc_server_notice.rpc_id(sender_id, "Already at Phase 0 level cap (Lv %d)" % CharacterRecord.MAX_PHASE_0_LEVEL, false)
		return

	record.level += 1
	_repository.save(record)
	if cstate != null:
		cstate.update_level(record.level)

	print("[SERVER] Dev Level +1 for Peer %d -> Lv %d" % [sender_id, record.level])
	_rpc_sync_player_meta.rpc_id(sender_id, record.level, record.class_id)
	_rpc_server_notice.rpc_id(sender_id, "Level increased to Lv %d" % record.level, false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_class_switch() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if record == null or cstate == null:
		return

	record.class_id = "wizard" if record.class_id == "knight" else "knight"
	_repository.save(record)

	var new_cfg: ClassConfig = get_class_config(record.class_id)
	cstate.configure(new_cfg, record.level, true)
	if player != null and new_cfg != null and new_cfg.movement_config != null:
		player.config = new_cfg.movement_config

	print("[SERVER] Peer %d switched class -> %s" % [sender_id, record.class_id])
	_rpc_sync_player_meta.rpc_id(sender_id, record.level, record.class_id)
	_rpc_server_notice.rpc_id(sender_id, "Switched class to %s" % new_cfg.display_name, false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_party_toggle() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peer_records.has(sender_id):
		return

	var affected_peers: Array[int] = []
	if _party_service.is_in_party(sender_id):
		affected_peers = _party_service.leave_party(sender_id)
		print("[SERVER] Peer %d left party" % sender_id)
		_rpc_server_notice.rpc_id(sender_id, "Left party (Solo phasing active)", false)
	else:
		var party_id: int = _party_service.join_or_create_dev_party(sender_id)
		affected_peers = _party_service.get_party_members(sender_id)
		print("[SERVER] Peer %d joined Party #%d (%s)" % [sender_id, party_id, str(affected_peers)])
		_rpc_server_notice.rpc_id(sender_id, "Joined Party #%d" % party_id, false)

		var sync_res: Dictionary = _zone_manager.sync_peer_to_party_wing(sender_id, affected_peers)
		if not sync_res.is_empty():
			var synced_floor: String = str(sync_res["floor_id"])
			var synced_layer: String = str(sync_res["new_layer"])
			_rpc_phase_layer.rpc_id(sender_id, synced_floor, synced_layer)
			_rpc_server_notice.rpc_id(sender_id, "Synced into party wing (%s)" % synced_layer, false)

	for member_id: int in affected_peers:
		if _peer_records.has(member_id):
			_push_party_state(member_id)

	_emit_server_telemetry()


func _push_party_state(peer_id: int) -> void:
	var party_id: int = _party_service.get_party_id(peer_id)
	var members: Array[int] = _party_service.get_party_members(peer_id)
	_rpc_sync_party.rpc_id(peer_id, party_id, members)


# --- Server -> Client RPCs ---

@rpc("authority", "call_remote", "reliable")
func _rpc_enter_zone(
	floor_id: String,
	layer_id: String,
	spawn_pos: Vector2,
	level: int,
	class_id: String,
	party_id: int,
	party_members: Array
) -> void:
	if not is_client_mode or _client_world == null:
		return

	if _local_peer_id == 0:
		_local_peer_id = multiplayer.get_unique_id()

	_current_floor_id = floor_id
	_current_layer_id = layer_id
	_current_instance_key = ZoneInstanceManager.make_instance_key(floor_id, layer_id)
	_local_level = level
	_local_class_id = class_id
	_local_party_id = party_id
	_local_party_members = _to_int_array(party_members)

	_client_world.load_floor(floor_id, spawn_pos, _local_peer_id)
	_client_world.set_party_members(_local_party_members)

	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)
	local_class_updated.emit(_local_class_id)
	local_party_updated.emit(_local_party_id, _local_party_members)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase_layer(floor_id: String, new_layer_id: String) -> void:
	if not is_client_mode or _client_world == null:
		return
	if floor_id != _current_floor_id:
		return

	_current_layer_id = new_layer_id
	_current_instance_key = ZoneInstanceManager.make_instance_key(floor_id, new_layer_id)
	_client_world.on_phase_changed()

	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_receive_snapshot(
	instance_key: String,
	player_packets: Array,
	enemy_packets: Array,
	proj_packets: Array
) -> void:
	if not is_client_mode or _client_world == null:
		return
	if instance_key != _current_instance_key:
		return

	var fixed_delta: float = 1.0 / float(Engine.physics_ticks_per_second)
	var local_snap: PlayerSnapshot = _client_world.apply_world_snapshot(
		_local_peer_id,
		player_packets,
		enemy_packets,
		proj_packets,
		fixed_delta
	)
	if local_snap != null:
		local_combat_snapshot_updated.emit(local_snap)


@rpc("authority", "call_remote", "unreliable")
func _rpc_combat_events(instance_key: String, events: Array) -> void:
	if not is_client_mode or _client_world == null:
		return
	if instance_key != _current_instance_key:
		return
	_client_world.play_combat_events(events)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_player_meta(level: int, class_id: String) -> void:
	if not is_client_mode:
		return
	_local_level = level
	_local_class_id = class_id
	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)
	local_class_updated.emit(_local_class_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_party(party_id: int, member_ids: Array) -> void:
	if not is_client_mode:
		return
	_local_party_id = party_id
	_local_party_members = _to_int_array(member_ids)
	if _client_world != null:
		_client_world.set_party_members(_local_party_members)
	local_party_updated.emit(_local_party_id, _local_party_members)


@rpc("authority", "call_remote", "reliable")
func _rpc_server_notice(message: String, is_error: bool) -> void:
	if not is_client_mode:
		return
	server_notice_received.emit(message, is_error)


func _emit_server_telemetry() -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var text: String = "ENet Authoritative Server | Connected Peers: %d\n%s" % [
		_peer_records.size(),
		_zone_manager.get_status_summary(),
	]
	server_telemetry_updated.emit(text)


static func _to_int_array(raw: Array) -> Array[int]:
	var result: Array[int] = []
	for v: Variant in raw:
		result.append(int(v))
	return result
