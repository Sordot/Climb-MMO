class_name NetworkSession
extends Node
## Authoritative ENet server & client session coordinator (Slice 0.2).
## Runs identical RPC paths on both dedicated/headless server and clients.
## Enforces server-side simulation, interest management by (floor_id, layer_id),
## X-position hysteresis Hub <-> Wing phasing, party wing-sync, and Level 4 floor gating.

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 32
const SNAPSHOT_TICK_INTERVAL: int = 2 # 30 Hz broadcast at 60 Hz physics tick
const MAX_INPUT_QUEUE_SIZE: int = 16
const MAX_INPUTS_PER_SERVER_TICK: int = 2

signal server_started(port: int)
signal client_connected(peer_id: int)
signal client_disconnected(reason: String)
signal local_zone_updated(floor_id: String, layer_id: String, level: int)
signal local_party_updated(party_id: int, member_ids: Array[int])
signal server_notice_received(message: String, is_error: bool)
signal server_telemetry_updated(summary_text: String)

var is_server_mode: bool = false
var is_client_mode: bool = false

# Server-only systems
var _zone_manager: ZoneInstanceManager = null
var _repository: CharacterRepository = null
var _party_service: PartyService = null
## peer_id -> CharacterRecord
var _peer_records: Dictionary = {}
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
var _local_party_id: int = 0
var _local_party_members: Array[int] = []


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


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
	# Pre-warm Floor 1 shared Hub instance.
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

	# Step each connected peer's authoritative PlayerController inside its isolated SubViewport.
	for peer_val: Variant in _peer_records.keys():
		var peer_id: int = int(peer_val)
		var player: PlayerController = _zone_manager.get_player(peer_id)
		if player == null:
			continue

		var queue: Array = _peer_input_queues.get(peer_id, []) as Array
		var steps_processed: int = 0
		if not queue.is_empty():
			while not queue.is_empty() and steps_processed < MAX_INPUTS_PER_SERVER_TICK:
				var frame: PlayerInputFrame = queue.pop_front() as PlayerInputFrame
				player.step_simulation(frame, delta)
				_peer_last_processed_seq[peer_id] = frame.seq
				_peer_last_frame[peer_id] = frame.duplicate_held_only()
				steps_processed += 1
		elif _peer_last_frame.has(peer_id):
			var held_frame: PlayerInputFrame = _peer_last_frame[peer_id] as PlayerInputFrame
			player.step_simulation(held_frame, delta)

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

	# Broadcast interest-managed snapshots at 30 Hz ONLY to peers inside each (floor_id, layer_id).
	_snapshot_tick_counter += 1
	if _snapshot_tick_counter >= SNAPSHOT_TICK_INTERVAL:
		_snapshot_tick_counter = 0
		_broadcast_zone_snapshots()

	_telemetry_timer += delta
	if _telemetry_timer >= 1.0:
		_telemetry_timer = 0.0
		_emit_server_telemetry()


func _broadcast_zone_snapshots() -> void:
	for inst: ZoneInstanceManager.ZoneInstance in _zone_manager.get_all_instances():
		if inst.peers.is_empty():
			continue

		var packets: Array = []
		for peer_id: int in inst.peers:
			var player: PlayerController = _zone_manager.get_player(peer_id)
			if player == null:
				continue
			var ack_seq: int = int(_peer_last_processed_seq.get(peer_id, 0))
			var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
			var level: int = rec.level if rec != null else 1
			packets.append(player.export_snapshot(ack_seq, level).to_packet())

		for recipient_id: int in inst.peers:
			_rpc_receive_snapshot.rpc_id(recipient_id, inst.key, packets)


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

	var player: PlayerController = _zone_manager.spawn_peer(peer_id, record.floor_id, "hub", record.spawn_id)
	var spawn_pos: Vector2 = player.global_position if player != null else Vector2.ZERO
	var party_id: int = _party_service.get_party_id(peer_id)
	var party_members: Array[int] = _party_service.get_party_members(peer_id)

	print("[SERVER] Peer %d joined -> %s::hub (Lv %d)" % [peer_id, record.floor_id, record.level])
	_rpc_enter_zone.rpc_id(peer_id, record.floor_id, "hub", spawn_pos, record.level, party_id, party_members)
	_emit_server_telemetry()


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_server_mode:
		return

	print("[SERVER] Peer %d disconnected" % peer_id)
	var affected_party_peers: Array[int] = _party_service.remove_peer(peer_id)
	_zone_manager.remove_peer(peer_id)
	_peer_records.erase(peer_id)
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
	# Drop stale in-flight inputs sent before the client finished a discrete floor transition.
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

	# Authoritative server-side level gate check (e.g., Floor 2 requires Lv 4).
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

	# Drop queued inputs from the previous floor so old momentum doesn't carry over.
	_peer_input_queues[sender_id] = []
	_peer_last_frame.erase(sender_id)

	var party_id: int = _party_service.get_party_id(sender_id)
	var party_members: Array[int] = _party_service.get_party_members(sender_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2

	print("[SERVER] Peer %d transitioned -> %s::hub" % [sender_id, record.floor_id])
	_rpc_enter_zone.rpc_id(sender_id, record.floor_id, "hub", spawn_pos, record.level, party_id, party_members)
	_rpc_server_notice.rpc_id(sender_id, "Entered %s" % target_cfg.display_name, false)
	_emit_server_telemetry()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_level_up() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if record == null:
		return

	if record.level >= CharacterRecord.MAX_PHASE_0_LEVEL:
		_rpc_server_notice.rpc_id(sender_id, "Already at Phase 0 level cap (Lv %d)" % CharacterRecord.MAX_PHASE_0_LEVEL, false)
		return

	record.level += 1
	_repository.save(record)
	print("[SERVER] Dev Level +1 for Peer %d -> Lv %d" % [sender_id, record.level])
	_rpc_sync_player_meta.rpc_id(sender_id, record.level)
	_rpc_server_notice.rpc_id(sender_id, "Level increased to Lv %d" % record.level, false)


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

		# If already inside a wing while a party member is in another wing on the same floor, sync immediately.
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
	_local_party_id = party_id
	_local_party_members = _to_int_array(party_members)

	_client_world.load_floor(floor_id, spawn_pos, _local_peer_id)
	_client_world.set_party_members(_local_party_members)

	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)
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
func _rpc_receive_snapshot(instance_key: String, snapshot_packets: Array) -> void:
	if not is_client_mode or _client_world == null:
		return
	if instance_key != _current_instance_key:
		return

	var fixed_delta: float = 1.0 / float(Engine.physics_ticks_per_second)
	_client_world.apply_world_snapshot(_local_peer_id, snapshot_packets, fixed_delta)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_player_meta(level: int) -> void:
	if not is_client_mode:
		return
	_local_level = level
	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)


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
