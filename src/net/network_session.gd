class_name NetworkSession
extends Node
## Authoritative ENet server & client session coordinator (Slice 0.4b).
## Enforces server-side movement, combat (Knight/Wizard/Monk), enemy AI, 15% shared tagging,
## Personal Loot, inventory/equipment/durability, Ghost corpse-run, Sanctuary Quartermaster,
## Persistent Fog-of-War + Party Map Pins, Shared Personal Gathering, Crafting, and Talents.

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 32
const SNAPSHOT_TICK_INTERVAL: int = 2 # 30 Hz broadcast at 60 Hz physics tick
const MAX_INPUT_QUEUE_SIZE: int = 16
const MAX_INPUTS_PER_SERVER_TICK: int = 2
const CORPSE_RECLAIM_RADIUS: float = 120.0
const FOG_CHUNK_WIDTH: float = 128.0
const FOG_CHUNK_HEIGHT: float = 96.0
const PARTY_PIN_SYNC_INTERVAL: float = 0.25
const PARTY_FRAME_SYNC_INTERVAL: float = 0.35
const CHAT_MAX_LENGTH: int = 160
const CHAT_THROTTLE_MSEC: int = 600

const CLASS_CYCLE: Array[String] = ["knight", "wizard", "monk", "bandit", "trapper", "mystic"]
const RACE_CYCLE: Array[String] = ["human", "elf", "dwarf", "goblin", "orc"]
const CLASS_CONFIG_PATHS: Array[String] = [
	"res://data/classes/knight_class.tres",
	"res://data/classes/wizard_class.tres",
	"res://data/classes/monk_class.tres",
	"res://data/classes/bandit_class.tres",
	"res://data/classes/trapper_class.tres",
	"res://data/classes/mystic_class.tres",
]

signal server_started(port: int)
signal client_connected(peer_id: int)
signal client_disconnected(reason: String)
signal local_zone_updated(floor_id: String, layer_id: String, level: int)
signal local_party_updated(party_id: int, member_ids: Array[int])
signal local_class_updated(class_id: String)
signal local_race_updated(race_id: String)
signal local_combat_snapshot_updated(snap: PlayerSnapshot)
signal local_utility_cooldowns_updated(gadget_cd: float, triage_cd: float)
signal local_boss_snapshot_updated(boss_snap: EnemySnapshot)
signal local_god_mode_updated(enabled: bool)
signal local_inventory_updated(payload: Dictionary, repair_cost: int)
signal local_professions_updated(payload: Dictionary)
signal local_talents_updated(payload: Dictionary)
signal local_fog_updated(floor_id: String, revealed_chunks: Array)
signal local_all_fog_updated(fog_by_floor: Dictionary)
signal local_party_pins_updated(floor_id: String, pins: Array)
signal local_all_party_pins_updated(pins_by_floor: Dictionary)
signal local_discovered_landmarks_updated(discovered: PackedStringArray)
signal local_corpse_updated(is_ghost: bool, corpse_floor_id: String, corpse_pos: Vector2)
signal vendor_opened(vendor_name: String, catalog_ids: Array[String], repair_cost: int)
signal vendor_closed()
signal crafting_station_opened(profession_id: String, station_id: String)
signal local_nearby_stations_updated(station_ids: PackedStringArray)
signal skinnable_corpses_synced(corpses_data: Array)
signal bank_opened(bank_name: String, bank_payload: Dictionary)
signal bank_updated(bank_payload: Dictionary)
signal bank_closed()
signal local_quests_updated(payload: Dictionary)
signal npc_dialogue_opened(payload: Dictionary)
signal npc_dialogue_closed()
signal quest_event_received(event_type: String, quest_title: String, xp_gained: int, gold_gained: int)
signal chat_message_received(channel: String, sender_peer_id: int, text: String)
signal inspect_result_received(payload: Dictionary)
signal party_invite_received(inviter_peer_id: int)
signal party_frames_updated(leader_peer_id: int, members_data: Array)
signal trade_request_received(requester_peer_id: int)
signal trade_session_updated(payload: Dictionary)
signal trade_closed(reason: String, completed: bool)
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
var _trade_service: TradeService = null
var _peer_records: Dictionary = {}
var _peer_combat_states: Dictionary = {}
var _peer_input_queues: Dictionary = {}
var _peer_highest_queued_seq: Dictionary = {}
var _peer_last_processed_seq: Dictionary = {}
var _peer_last_frame: Dictionary = {}
## peer_id -> Dictionary{ node_uid: remaining_sec }
var _peer_node_cooldowns: Dictionary = {}
## peer_id -> Dictionary{ cache_uid: remaining_sec }
var _peer_cache_cooldowns: Dictionary = {}
## peer_id -> last chat timestamp msec
var _peer_last_chat_msec: Dictionary = {}
var _snapshot_tick_counter: int = 0
var _server_tick: int = 0
var _telemetry_timer: float = 0.0
var _party_pin_timer: float = 0.0
var _party_frame_timer: float = 0.0
var _node_cd_sync_timer: float = 0.0

# Client-only systems
var _client_world: ClientWorldController = null
var _local_peer_id: int = 0
var _current_floor_id: String = ""
var _current_layer_id: String = ""
var _current_instance_key: String = ""
var _local_level: int = 1
var _local_class_id: String = "knight"
var _local_race_id: String = "human"
var _local_party_id: int = 0
var _local_party_leader_id: int = 0
var _local_party_members: Array[int] = []
var _ui_skills_blocked: bool = false
var _text_input_focused: bool = false
var _bot_enabled: bool = false
var _audio_manager: CombatAudioManager = null
var _pending_world_snapshot: Dictionary = {}
var _last_received_snapshot_tick: int = -1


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


func set_ui_skills_blocked(blocked: bool) -> void:
	_ui_skills_blocked = blocked
	if is_instance_valid(_client_world):
		_client_world.set_ui_panel_blocks_skills(_ui_skills_blocked)


func set_text_input_focused(focused: bool) -> void:
	_text_input_focused = focused
	if is_instance_valid(_client_world):
		_client_world.set_text_input_focused(_text_input_focused)


func get_local_peer_id() -> int:
	return _local_peer_id


func get_local_party_leader_id() -> int:
	return _local_party_leader_id


func get_local_party_members() -> Array[int]:
	return _local_party_members.duplicate()


func set_bot_enabled(enabled: bool) -> void:
	_bot_enabled = enabled
	if is_instance_valid(_client_world):
		_client_world.set_bot_enabled(_bot_enabled)


func set_audio_manager(manager: CombatAudioManager) -> void:
	_audio_manager = manager
	if is_instance_valid(_client_world):
		_client_world.set_audio_manager(_audio_manager)


func is_bot_enabled() -> bool:
	return _bot_enabled


func get_client_world() -> ClientWorldController:
	return _client_world


func get_current_floor_id() -> String:
	return _current_floor_id


func get_current_layer_id() -> String:
	return _current_layer_id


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
	_trade_service = TradeService.new()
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
	_client_world.set_ui_panel_blocks_skills(_ui_skills_blocked)
	_client_world.set_text_input_focused(_text_input_focused)
	_client_world.set_audio_manager(_audio_manager)
	_client_world.vendor_range_exited.connect(_on_client_vendor_range_exited)
	_client_world.bank_range_exited.connect(_on_client_bank_range_exited)
	_client_world.npc_dialogue_range_exited.connect(_on_client_npc_dialogue_range_exited)
	_client_world.nearby_stations_changed.connect(_on_client_nearby_stations_changed)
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
	_peer_node_cooldowns.clear()
	_peer_last_chat_msec.clear()
	_trade_service = null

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
	_pending_world_snapshot.clear()
	_last_received_snapshot_tick = -1
	_server_tick = 0


func _physics_process(delta: float) -> void:
	if is_server_mode:
		_server_physics_tick(delta)
	elif is_client_mode:
		_client_physics_tick(delta)


func _server_physics_tick(delta: float) -> void:
	if _zone_manager == null:
		return
	_server_tick += 1

	_tick_personal_node_cooldowns(delta)

	# 1. Step each connected peer's movement, skill execution, mobile cast/gather channels, fog, and phasing.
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
				var was_dodging: bool = player.current_state == PlayerController.MoveState.DODGE_ROLL
				player.step_simulation(frame, delta)
				if not was_dodging and player.current_state == PlayerController.MoveState.DODGE_ROLL:
					var was_fish_dodge: bool = cstate.is_fishing()
					var cancel_info: Dictionary = cstate.on_dodge_roll_started()
					if was_fish_dodge:
						_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
					if inst.combat_runtime != null:
						inst.combat_runtime.queue_dodge_feedback(peer_id, player)
						if bool(cancel_info.get("cancelled", false)):
							inst.combat_runtime.queue_floating_text("CANCELLED", player.global_position + Vector2(0.0, -64.0), Color(0.65, 0.88, 1.0, 1.0), CombatZoneRuntime.TEXT_STYLE_INFO)
				_peer_last_processed_seq[peer_id] = frame.seq
				_peer_last_frame[peer_id] = frame.duplicate_held_only()
				# Live cursor aim tracking during mobile cast windups (e.g. Pyroclasm 0.40s) using existing InputFrame.aim_dir.
				if cstate.casting_skill != null and frame.aim_dir.length_squared() > 0.0001:
					cstate.cast_aim_dir = frame.aim_dir.normalized()

				if frame.skill_slot_pressed >= 0:
					var was_fish_sk: bool = cstate.is_fishing()
					_handle_server_skill_trigger(peer_id, player, cstate, inst, frame)
					if was_fish_sk and not cstate.is_fishing():
						_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)

				steps_processed += 1
		elif _peer_last_frame.has(peer_id):
			var held_frame: PlayerInputFrame = _peer_last_frame[peer_id] as PlayerInputFrame
			var was_dodging_held: bool = player.current_state == PlayerController.MoveState.DODGE_ROLL
			player.step_simulation(held_frame, delta)
			if not was_dodging_held and player.current_state == PlayerController.MoveState.DODGE_ROLL:
				var was_fish_hd: bool = cstate.is_fishing()
				cstate.on_dodge_roll_started()
				if was_fish_hd:
					_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
				if inst.combat_runtime != null:
					inst.combat_runtime.queue_dodge_feedback(peer_id, player)

		var tick_out: Dictionary = cstate.tick(delta, player)
		if tick_out.has("completed_cast") and inst.combat_runtime != null:
			var cast_info: Dictionary = tick_out["completed_cast"] as Dictionary
			_execute_skill_in_instance(
				peer_id,
				player,
				cstate,
				inst,
				cast_info["skill"] as SkillConfig,
				cast_info["aim_dir"] as Vector2
			)

		if tick_out.has("gather_interrupted"):
			_rpc_server_notice.rpc_id(peer_id, str(tick_out["gather_interrupted"]), true)

		if tick_out.has("completed_gather"):
			var gather_info: Dictionary = tick_out["completed_gather"] as Dictionary
			_complete_peer_gather(peer_id, player, cstate, inst, str(gather_info["node_uid"]), gather_info["node_cfg"] as GatheringNodeConfig)

		if tick_out.has("skin_interrupted"):
			_rpc_server_notice.rpc_id(peer_id, str(tick_out["skin_interrupted"]), true)

		if tick_out.has("completed_skin"):
			var skin_info: Dictionary = tick_out["completed_skin"] as Dictionary
			_complete_peer_skin(peer_id, player, cstate, inst, int(skin_info["corpse_uid"]), skin_info["mob_cfg"] as MobConfig)

		if tick_out.has("fishing_bite_started"):
			var bite_info: Dictionary = tick_out["fishing_bite_started"] as Dictionary
			var bpos: Vector2 = bite_info["bobber_pos"] as Vector2
			var bwin: float = float(bite_info.get("bite_window", PlayerCombatState.FISHING_BITE_WINDOW_SEC))
			_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.BITE), str(bite_info["pool_uid"]), bpos, bwin)
			if inst.combat_runtime != null:
				inst.combat_runtime.queue_sfx_ring(bpos, Color(0.62, 0.96, 1.0, 1.0), 22.0, 0.28, peer_id, "fish_bite_chime")

		if tick_out.has("fishing_missed"):
			var miss_info: Dictionary = tick_out["fishing_missed"] as Dictionary
			_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
			_rpc_server_notice.rpc_id(peer_id, str(miss_info.get("reason", "The fish got away!")), true)

		if tick_out.has("fishing_cancelled"):
			var fcan: Dictionary = tick_out["fishing_cancelled"] as Dictionary
			_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
			_rpc_server_notice.rpc_id(peer_id, str(fcan.get("reason", "Fishing cancelled.")), true)

		if tick_out.has("craft_interrupted"):
			_rpc_server_notice.rpc_id(peer_id, str(tick_out["craft_interrupted"]), true)

		if tick_out.has("completed_craft"):
			var craft_info: Dictionary = tick_out["completed_craft"] as Dictionary
			_complete_peer_craft(peer_id, player, cstate, inst, str(craft_info["recipe_id"]))

		# Update persistent Fog-of-War chunks as player explores.
		_update_peer_fog_of_war(peer_id, inst.floor_id, player.global_position)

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
			_cancel_peer_trade(peer_id, "Trade cancelled (changed phase).")
			cstate.cancel_skin_channel()
			cstate.cancel_craft_channel()
			if cstate.cancel_fishing():
				_broadcast_fishing_state(inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
			var new_inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(peer_id)
			var corpse_pkt: Array = new_inst.combat_runtime.export_skinnable_corpses_for_peer(peer_id) if (new_inst != null and new_inst.combat_runtime != null) else []
			_rpc_sync_skinnable_corpses.rpc_id(peer_id, corpse_pkt)
			var gadget_pkt: Array = new_inst.combat_runtime.export_active_gadgets_packet() if (new_inst != null and new_inst.combat_runtime != null) else []
			_rpc_sync_active_gadgets.rpc_id(peer_id, gadget_pkt)
			_emit_server_telemetry()

	# 2. Step each active zone instance's CombatZoneRuntime (enemies, projectiles, bump damage, kill rewards).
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

		var defeated_here: Array[int] = inst.combat_runtime.step_runtime(delta, players_in_inst, combat_in_inst, _party_service)
		for dead_id: int in defeated_here:
			if not all_defeated.has(dead_id):
				all_defeated.append(dead_id)

		var kills: Array[Dictionary] = inst.combat_runtime.consume_pending_kills()
		for kill_info: Dictionary in kills:
			_process_mob_kill(inst, kill_info)

		var notices: Array[Dictionary] = inst.combat_runtime.consume_pending_notices()
		for notice_info: Dictionary in notices:
			var msg: String = str(notice_info.get("message", ""))
			var is_err: bool = bool(notice_info.get("is_error", false))
			for recipient_id: int in inst.peers:
				_rpc_server_notice.rpc_id(recipient_id, msg, is_err)

		var events: Array = inst.combat_runtime.consume_pending_events()
		if not events.is_empty():
			for recipient_id: int in inst.peers:
				_rpc_combat_events.rpc_id(recipient_id, inst.key, events)

		if inst.combat_runtime.skinnable_corpses_dirty:
			inst.combat_runtime.skinnable_corpses_dirty = false
			_push_skinnable_corpses_for_instance(inst)

		if inst.combat_runtime.active_gadgets_dirty:
			inst.combat_runtime.active_gadgets_dirty = false
			_push_active_gadgets_for_instance(inst)

		var fish_ints: Array[int] = inst.combat_runtime.consume_pending_fishing_interrupts()
		for fpid: int in fish_ints:
			_broadcast_fishing_state(inst, fpid, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
			_rpc_server_notice.rpc_id(fpid, "Fishing interrupted (took damage).", true)

		var craft_ints: Array[int] = inst.combat_runtime.consume_pending_craft_interrupts()
		for cpid: int in craft_ints:
			_rpc_server_notice.rpc_id(cpid, "Crafting interrupted (took damage).", true)

	# 3. Handle defeated players -> Ghost corpse-run + 20% durability loss.
	for dead_peer_id: int in all_defeated:
		_handle_peer_death(dead_peer_id)

	# 3b. Validate active player-to-player trades (range, same zone, alive, out of combat).
	_validate_active_trades()

	# 4. Broadcast interest-managed snapshots at 30 Hz ONLY to peers inside each (floor_id, layer_id).
	_snapshot_tick_counter += 1
	if _snapshot_tick_counter >= SNAPSHOT_TICK_INTERVAL:
		_snapshot_tick_counter = 0
		_broadcast_zone_snapshots()

	# 5. Broadcast lightweight party map pins (~4 Hz) so party members are always visible on Map even in fog.
	_party_pin_timer += delta
	if _party_pin_timer >= PARTY_PIN_SYNC_INTERVAL:
		_party_pin_timer = 0.0
		_broadcast_party_map_pins()

	# 5b. Broadcast live Party Frames vitals & status badges (~3 Hz) across floors/wings.
	_party_frame_timer += delta
	if _party_frame_timer >= PARTY_FRAME_SYNC_INTERVAL:
		_party_frame_timer = 0.0
		_broadcast_party_frames()

	# 6. Periodically sync personal gathering node & explorer cache cooldowns (~2 Hz) for countdown labels.
	_node_cd_sync_timer += delta
	if _node_cd_sync_timer >= 0.5:
		_node_cd_sync_timer = 0.0
		for peer_val: Variant in _peer_node_cooldowns.keys():
			var pid: int = int(peer_val)
			var cds: Dictionary = _peer_node_cooldowns[pid] as Dictionary
			if not cds.is_empty():
				_rpc_sync_node_cooldowns.rpc_id(pid, cds.duplicate())
		for c_peer_val: Variant in _peer_cache_cooldowns.keys():
			var cpid: int = int(c_peer_val)
			var ccds: Dictionary = _peer_cache_cooldowns[cpid] as Dictionary
			if not ccds.is_empty():
				_rpc_sync_cache_cooldowns.rpc_id(cpid, ccds.duplicate())

	_telemetry_timer += delta
	if _telemetry_timer >= 1.0:
		_telemetry_timer = 0.0
		_emit_server_telemetry()


func _tick_personal_node_cooldowns(delta: float) -> void:
	for peer_val: Variant in _peer_node_cooldowns.keys():
		var pid: int = int(peer_val)
		var cds: Dictionary = _peer_node_cooldowns[pid] as Dictionary
		if cds.is_empty():
			continue
		var expired: Array[String] = []
		for uid_val: Variant in cds.keys():
			var uid: String = str(uid_val)
			var rem: float = float(cds[uid]) - delta
			if rem <= 0.0:
				expired.append(uid)
			else:
				cds[uid] = rem
		if not expired.is_empty():
			for uid: String in expired:
				cds.erase(uid)
			_rpc_sync_node_cooldowns.rpc_id(pid, cds.duplicate())

	for c_peer_val: Variant in _peer_cache_cooldowns.keys():
		var cpid: int = int(c_peer_val)
		var ccds: Dictionary = _peer_cache_cooldowns[cpid] as Dictionary
		if ccds.is_empty():
			continue
		var c_expired: Array[String] = []
		for cuid_val: Variant in ccds.keys():
			var cuid: String = str(cuid_val)
			var rem: float = float(ccds[cuid]) - delta
			if rem <= 0.0:
				c_expired.append(cuid)
			else:
				ccds[cuid] = rem
		if not c_expired.is_empty():
			for cuid: String in c_expired:
				ccds.erase(cuid)
			_rpc_sync_cache_cooldowns.rpc_id(cpid, ccds.duplicate())


static func reveal_safe_hub_chunks_for_record(rec: CharacterRecord, floor_id: String, floor_cfg: FloorConfig) -> Array:
	var newly_revealed: Array = []
	if rec == null or floor_id.is_empty() or floor_cfg == null or not floor_cfg.has_hub_phasing:
		return newly_revealed
	if not rec.explored_chunks_by_floor.has(floor_id):
		rec.explored_chunks_by_floor[floor_id] = {}
	var explored: Dictionary = rec.explored_chunks_by_floor[floor_id] as Dictionary
	var min_cx: int = floori(floor_cfg.hub_min_x / FOG_CHUNK_WIDTH)
	var max_cx: int = floori((floor_cfg.hub_max_x - 0.01) / FOG_CHUNK_WIDTH)
	# cy in [-3, 0] with 96px chunk height covers y = -288..+96: ground (0 -> -1), Workshop Loft (-128 -> -2), Guild Gallery (-224 -> -3).
	for cx: int in range(min_cx, max_cx + 1):
		for cy: int in range(-3, 1):
			var key: String = "%d,%d" % [cx, cy]
			if not explored.has(key):
				explored[key] = true
				newly_revealed.append(key)
	return newly_revealed


func _reveal_safe_hub_fog(peer_id: int, floor_id: String) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null or floor_id.is_empty():
		return
	var fcfg: FloorConfig = _zone_manager.get_floor_config(floor_id) if _zone_manager != null else FloorMapRegistry.get_floor_config(floor_id)
	var revealed: Array = reveal_safe_hub_chunks_for_record(rec, floor_id, fcfg)
	if not revealed.is_empty():
		_repository.save(rec)


func _update_peer_fog_of_war(peer_id: int, floor_id: String, feet_pos: Vector2) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null or floor_id.is_empty():
		return
	if not rec.explored_chunks_by_floor.has(floor_id):
		rec.explored_chunks_by_floor[floor_id] = {}
	var explored: Dictionary = rec.explored_chunks_by_floor[floor_id] as Dictionary

	var cx: int = floori(feet_pos.x / FOG_CHUNK_WIDTH)
	var cy: int = floori((feet_pos.y - 24.0) / FOG_CHUNK_HEIGHT)
	var newly_revealed: Array = []

	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			var key: String = "%d,%d" % [cx + dx, cy + dy]
			if not explored.has(key):
				explored[key] = true
				newly_revealed.append(key)

	if not newly_revealed.is_empty():
		_repository.save(rec)
		_rpc_sync_fog_chunks.rpc_id(peer_id, floor_id, newly_revealed)


func _push_full_fog_for_floor(peer_id: int, floor_id: String) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null or floor_id.is_empty():
		return
	var chunks_arr: Array = []
	if rec.explored_chunks_by_floor.has(floor_id):
		var explored: Dictionary = rec.explored_chunks_by_floor[floor_id] as Dictionary
		for key_val: Variant in explored.keys():
			chunks_arr.append(str(key_val))
	_rpc_sync_fog_chunks.rpc_id(peer_id, floor_id, chunks_arr)


func _push_all_explored_fog(peer_id: int) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null:
		return
	var payload: Dictionary = {}
	for fid_val: Variant in rec.explored_chunks_by_floor.keys():
		var fid: String = str(fid_val)
		var explored: Dictionary = rec.explored_chunks_by_floor[fid] as Dictionary
		var arr: Array = []
		for key_val: Variant in explored.keys():
			arr.append(str(key_val))
		if not arr.is_empty():
			payload[fid] = arr
	_rpc_sync_all_fog_chunks.rpc_id(peer_id, payload)


func _broadcast_party_map_pins() -> void:
	for peer_val: Variant in _peer_records.keys():
		var peer_id: int = int(peer_val)
		var members: Array[int] = _party_service.get_party_members(peer_id)
		if members.size() <= 1:
			continue
		var pins_by_floor: Dictionary = {}
		for member_id: int in members:
			if member_id == peer_id:
				continue
			var m_floor: String = _zone_manager.get_peer_floor_id(member_id)
			if m_floor.is_empty():
				continue
			var mp: PlayerController = _zone_manager.get_player(member_id)
			if mp == null:
				continue
			if not pins_by_floor.has(m_floor):
				pins_by_floor[m_floor] = []
			(pins_by_floor[m_floor] as Array).append([
				member_id,
				mp.global_position.x,
				mp.global_position.y,
				_zone_manager.get_peer_layer_id(member_id),
			])
		_rpc_sync_all_party_map_pins.rpc_id(peer_id, pins_by_floor)


func _complete_peer_gather(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	node_uid: String,
	node_cfg: GatheringNodeConfig
) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null or node_cfg == null:
		return

	var res: Dictionary = ProfessionService.resolve_gather(rec, node_cfg, -1)
	if not bool(res.get("ok", false)):
		return

	if not _peer_node_cooldowns.has(peer_id):
		_peer_node_cooldowns[peer_id] = {}
	(_peer_node_cooldowns[peer_id] as Dictionary)[node_uid] = node_cfg.personal_respawn_sec
	if bool(res.get("bonus_yield", false)) and inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_floating_text("BONUS YIELD!", player.global_position + Vector2(0.0, -82.0), Color(1.0, 0.88, 0.36, 1.0))

	if bool(res["char_leveled_up"]):
		cstate.update_level(rec.level, true)
		_rpc_sync_player_meta.rpc_id(peer_id, rec.level, rec.class_id)
		_push_talents_state(peer_id)
		if inst.combat_runtime != null:
			inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % rec.level, player.global_position + Vector2(0.0, -78.0), Color(1.0, 0.92, 0.28, 1.0))

	_repository.save(rec)
	_push_inventory_state(peer_id)
	_push_professions_state(peer_id)
	_rpc_sync_node_cooldowns.rpc_id(peer_id, (_peer_node_cooldowns[peer_id] as Dictionary).duplicate())

	var parts: Array[String] = []
	var added: int = int(res["added"])
	if added > 0:
		parts.append("Gathered %s x%d" % [str(res["item_name"]), added])
	if bool(res["bag_full"]):
		parts.append("(Bag full!)")
	parts.append("+%d %s XP" % [int(res["prof_xp"]), str(res["prof_id"]).capitalize()])
	if bool(res["prof_leveled_up"]):
		parts.append("%s Lv %d!" % [str(res["prof_id"]).capitalize(), int(res["prof_level"])])
	if int(res["char_xp"]) > 0:
		parts.append("+%d Char XP" % int(res["char_xp"]))

	if inst.combat_runtime != null:
		inst.combat_runtime.queue_floating_text("+%s" % str(res["item_name"]), player.global_position + Vector2(0.0, -56.0), node_cfg.node_color)
	_rpc_server_notice.rpc_id(peer_id, " | ".join(parts), bool(res["bag_full"]))


func _broadcast_fishing_state(
	inst: ZoneInstanceManager.ZoneInstance,
	angler_peer_id: int,
	phase: int,
	pool_uid: String,
	bobber_pos: Vector2,
	bite_window_sec: float
) -> void:
	if inst == null:
		return
	for recipient_id: int in inst.peers:
		_rpc_sync_fishing_state.rpc_id(recipient_id, angler_peer_id, phase, pool_uid, bobber_pos, bite_window_sec)


func _complete_peer_fishing_catch(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	pool_cfg: FishingPoolConfig,
	bobber_pos: Vector2
) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null or pool_cfg == null:
		return

	var res: Dictionary = ProfessionService.resolve_fishing_catch(rec, pool_cfg, -1)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(peer_id, str(res.get("reason", "Catch failed.")), true)
		return

	if bool(res["char_leveled_up"]):
		cstate.update_level(rec.level, true)
		_rpc_sync_player_meta.rpc_id(peer_id, rec.level, rec.class_id)
		_push_talents_state(peer_id)
		if inst != null and inst.combat_runtime != null:
			inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % rec.level, player.global_position + Vector2(0.0, -78.0), Color(1.0, 0.92, 0.28, 1.0))

	var collect_changed: bool = QuestService.sync_collect_objectives(rec)
	_repository.save(rec)
	_push_inventory_state(peer_id, false)
	_push_professions_state(peer_id)
	if collect_changed or bool(res["char_leveled_up"]):
		_push_quests_state(peer_id)

	var parts: Array[String] = []
	var added: int = int(res["added"])
	if added > 0:
		parts.append("Caught %s x%d" % [str(res["item_name"]), added])
	if bool(res.get("bonus_yield", false)):
		parts.append("Bonus Yield!")
	if bool(res["bag_full"]):
		parts.append("(Bag full!)")
	parts.append("+%d Fishing XP" % int(res["prof_xp"]))
	if int(res["char_xp"]) > 0:
		parts.append("+%d Char XP" % int(res["char_xp"]))
	var treas: String = str(res.get("treasure_label", ""))
	if not treas.is_empty():
		parts.append(treas)

	if inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_sfx_ring(bobber_pos, Color(0.56, 0.96, 1.0, 1.0), 26.0, 0.30, peer_id, "fish_catch")
		var catch_lbl: String = "+%d %s" % [added, str(res["item_name"])] if added > 0 else "BAG FULL"
		inst.combat_runtime.queue_floating_text(catch_lbl, bobber_pos + Vector2(0.0, -24.0), Color(0.62, 0.96, 1.0, 1.0))
		if bool(res.get("bonus_yield", false)):
			inst.combat_runtime.queue_floating_text("BONUS YIELD!", bobber_pos + Vector2(0.0, -40.0), Color(1.0, 0.88, 0.36, 1.0))
		if not treas.is_empty():
			inst.combat_runtime.queue_floating_text(treas, bobber_pos + Vector2(0.0, -56.0), Color(1.0, 0.84, 0.28, 1.0))
		if bool(res["prof_leveled_up"]):
			inst.combat_runtime.queue_floating_text("FISHING LV %d!" % int(res["prof_level"]), player.global_position + Vector2(0.0, -68.0), Color(0.46, 0.96, 0.84, 1.0))

	_rpc_server_notice.rpc_id(peer_id, " · ".join(parts), bool(res["bag_full"]))


func _complete_peer_skin(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	corpse_uid: int,
	mob_cfg: MobConfig
) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null or mob_cfg == null or inst == null or inst.combat_runtime == null:
		return

	if not inst.combat_runtime.mark_corpse_skinned(corpse_uid, peer_id):
		_rpc_server_notice.rpc_id(peer_id, "Corpse has already faded or been skinned.", true)
		return

	var res: Dictionary = ProfessionService.resolve_skin(rec, mob_cfg, -1)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(peer_id, str(res.get("reason", "Skinning failed.")), true)
		return
	if bool(res.get("bonus_yield", false)) and inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_floating_text("BONUS YIELD!", player.global_position + Vector2(0.0, -82.0), Color(1.0, 0.88, 0.36, 1.0))

	if bool(res["char_leveled_up"]):
		cstate.update_level(rec.level, true)
		_rpc_sync_player_meta.rpc_id(peer_id, rec.level, rec.class_id)
		_push_talents_state(peer_id)
		inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % rec.level, player.global_position + Vector2(0.0, -78.0), Color(1.0, 0.92, 0.28, 1.0))

	var collect_changed: bool = QuestService.sync_collect_objectives(rec)
	_repository.save(rec)
	_push_inventory_state(peer_id, false)
	_push_professions_state(peer_id)
	if collect_changed or bool(res["char_leveled_up"]):
		_push_quests_state(peer_id)
	_rpc_sync_skinnable_corpses.rpc_id(peer_id, inst.combat_runtime.export_skinnable_corpses_for_peer(peer_id))

	var parts: Array[String] = []
	var added: int = int(res["added"])
	if added > 0:
		parts.append("Skinned %s x%d" % [str(res["item_name"]), added])
	if bool(res["bag_full"]):
		parts.append("(Bag full!)")
	parts.append("+%d Skinning XP" % int(res["prof_xp"]))
	if bool(res["prof_leveled_up"]):
		parts.append("Skinning Lv %d!" % int(res["prof_level"]))
	if int(res["char_xp"]) > 0:
		parts.append("+%d Char XP" % int(res["char_xp"]))

	inst.combat_runtime.queue_floating_text("+%s" % str(res["item_name"]), player.global_position + Vector2(0.0, -56.0), Color(0.96, 0.84, 0.48, 1.0))
	_rpc_server_notice.rpc_id(peer_id, " | ".join(parts), bool(res["bag_full"]))


func _push_skinnable_corpses_for_instance(inst: ZoneInstanceManager.ZoneInstance) -> void:
	if inst == null or inst.combat_runtime == null:
		return
	for pid: int in inst.peers:
		_rpc_sync_skinnable_corpses.rpc_id(pid, inst.combat_runtime.export_skinnable_corpses_for_peer(pid))


func _execute_skill_in_instance(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	skill: SkillConfig,
	aim_dir: Vector2
) -> void:
	if inst.combat_runtime == null:
		return
	var players_in_inst: Dictionary = {}
	var combat_in_inst: Dictionary = {}
	for pid: int in inst.peers:
		var p: PlayerController = _zone_manager.get_player(pid)
		var cs: PlayerCombatState = _peer_combat_states.get(pid, null) as PlayerCombatState
		if p != null and cs != null:
			players_in_inst[pid] = p
			combat_in_inst[pid] = cs
	inst.combat_runtime.execute_player_skill(peer_id, player, cstate, skill, aim_dir, players_in_inst, combat_in_inst, _party_service)


func _process_mob_kill(inst: ZoneInstanceManager.ZoneInstance, kill_info: Dictionary) -> void:
	var mob_cfg: MobConfig = kill_info["mob_config"] as MobConfig
	var death_pos: Vector2 = kill_info["death_pos"] as Vector2
	var damage_by_peer: Dictionary = kill_info["damage_by_peer"] as Dictionary

	var rewards: Array[Dictionary] = TagRewardResolver.resolve_kill(
		mob_cfg,
		damage_by_peer,
		inst.peers,
		_peer_records,
		_party_service
	)

	var eligible_skin_peers: Array[int] = []
	for entry: Dictionary in rewards:
		var peer_id: int = int(entry["peer_id"])
		eligible_skin_peers.append(peer_id)
		var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
		var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
		var player: PlayerController = _zone_manager.get_player(peer_id)
		if rec == null or cstate == null:
			continue

		var xp_gained: int = int(entry["xp_gained"])
		var xp_void_reason: String = str(entry["xp_void_reason"])
		var gold_gained: int = int(entry["gold_gained"])
		var dropped_items: Array = entry["dropped_items"] as Array

		var xp_res: Dictionary = ProfessionService.award_character_xp(rec, xp_gained)
		var leveled_up: bool = bool(xp_res["leveled_up"])

		if leveled_up:
			cstate.update_level(rec.level, true)
			_rpc_sync_player_meta.rpc_id(peer_id, rec.level, rec.class_id)
			_push_talents_state(peer_id)
			if player != null and inst.combat_runtime != null:
				inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % rec.level, player.global_position + Vector2(0.0, -72.0), Color(1.0, 0.92, 0.28, 1.0))

		rec.gold += gold_gained
		var loot_names: Array[String] = []
		var bag_full: bool = false
		for drop_val: Variant in dropped_items:
			var drop: Dictionary = drop_val as Dictionary
			var item_id: String = str(drop["item_id"])
			var qty: int = int(drop["qty"])
			var added: int = InventoryService.add_item(rec, item_id, qty)
			var cfg: ItemConfig = ItemRegistry.get_item(item_id)
			var item_label: String = cfg.display_name if cfg != null else item_id
			if added > 0:
				loot_names.append("%s x%d" % [item_label, added] if added > 1 else item_label)
			if added < qty:
				bag_full = true

		# Authoritative KILL_MOB & COLLECT_ITEM quest progression for every qualifying tagged/party peer.
		var kill_quest_updates: Array[Dictionary] = QuestService.advance_kill_objective(rec, mob_cfg.mob_id)
		var collect_changed: bool = QuestService.sync_collect_objectives(rec)

		_repository.save(rec)
		_push_inventory_state(peer_id, false)
		if not kill_quest_updates.is_empty() or collect_changed or leveled_up:
			_push_quests_state(peer_id)

		if inst.combat_runtime != null:
			if xp_gained > 0:
				inst.combat_runtime.queue_floating_text("+%d XP" % xp_gained, death_pos + Vector2(0.0, -34.0), Color(0.68, 0.54, 1.0, 1.0))
			if gold_gained > 0:
				inst.combat_runtime.queue_floating_text("+%dg" % gold_gained, death_pos + Vector2(0.0, -50.0), Color(1.0, 0.85, 0.25, 1.0))

		var notice_parts: Array[String] = []
		if xp_gained > 0:
			notice_parts.append("+%d XP" % xp_gained)
		elif not xp_void_reason.is_empty():
			notice_parts.append(xp_void_reason)
		if gold_gained > 0:
			notice_parts.append("+%dg" % gold_gained)
		if not loot_names.is_empty():
			notice_parts.append("Loot: %s" % ", ".join(loot_names))
		for qu: Dictionary in kill_quest_updates:
			var q_suffix: String = " (Ready!)" if bool(qu["just_ready"]) else ""
			notice_parts.append("%s: %d/%d%s" % [str(qu["obj_label"]), int(qu["count"]), int(qu["required"]), q_suffix])
		if bag_full:
			notice_parts.append("(Bag full!)")

		if not notice_parts.is_empty():
			var is_warn: bool = not xp_void_reason.is_empty() or bag_full
			_rpc_server_notice.rpc_id(peer_id, " | ".join(notice_parts), is_warn)

	# Spawn personal 28s skinnable corpse for all credited peers (works in regular wings AND Sunken Den Boss!).
	if mob_cfg != null and mob_cfg.is_skinnable and not eligible_skin_peers.is_empty() and inst.combat_runtime != null:
		inst.combat_runtime.spawn_skinnable_corpse(mob_cfg, death_pos, eligible_skin_peers)

	# Apply strict 8-hour dungeon lockout on Boss Kill for all participating peers in the instance.
	if bool(kill_info.get("is_boss", false)):
		var floor_cfg: FloorConfig = _zone_manager.get_floor_config(inst.floor_id)
		if floor_cfg != null and floor_cfg.is_dungeon and not floor_cfg.lockout_id.is_empty():
			for pid: int in inst.peers:
				var prec: CharacterRecord = _peer_records.get(pid, null) as CharacterRecord
				if prec != null:
					prec.apply_dungeon_lockout(floor_cfg.lockout_id, floor_cfg.lockout_duration_sec)
					_repository.save(prec)
					_rpc_server_notice.rpc_id(pid, "Boss defeated! 8-hour lockout applied to %s. Return portal unlocked!" % floor_cfg.display_name, false)


func _handle_server_skill_trigger(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	frame: PlayerInputFrame
) -> void:
	if inst.combat_runtime == null:
		return
	# Guardrail: Validate Trap ground-snap BEFORE consuming cooldown; reject cleanly if no surface is below.
	if cstate.class_config != null:
		var preview_skill: SkillConfig = cstate.class_config.get_skill_in_slot(frame.skill_slot_pressed)
		if preview_skill != null and preview_skill.delivery_type == SkillConfig.DeliveryType.PLACE_TRAP:
			if inst.combat_runtime.find_trap_ground_pos(player.global_position) == null:
				_rpc_server_notice.rpc_id(peer_id, "No solid surface below to place %s!" % preview_skill.display_name, true)
				return
	var trigger_res: Dictionary = cstate.try_trigger_skill(frame.skill_slot_pressed, frame.aim_dir, player)
	var status: String = str(trigger_res.get("status", ""))
	if status == "execute":
		_execute_skill_in_instance(
			peer_id,
			player,
			cstate,
			inst,
			trigger_res["skill"] as SkillConfig,
			trigger_res["aim_dir"] as Vector2
		)
	elif status == "rejected":
		var reason: String = str(trigger_res.get("reason", ""))
		if not reason.is_empty():
			_rpc_server_notice.rpc_id(peer_id, reason, true)


func _handle_peer_death(peer_id: int) -> void:
	var record: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(peer_id)
	if record == null or cstate == null or player == null:
		return

	_handle_peer_death_trade_cancel(peer_id)
	var death_inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(peer_id)
	if cstate.cancel_fishing():
		_broadcast_fishing_state(death_inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
	var current_floor: String = _zone_manager.get_peer_floor_id(peer_id)
	if current_floor.is_empty():
		current_floor = record.floor_id

	record.is_ghost = true
	record.corpse_floor_id = current_floor
	record.corpse_position = player.global_position

	var dur_res: Dictionary = InventoryService.apply_death_durability_loss(record)
	_refresh_peer_equipment_stats(peer_id)
	_repository.save(record)

	player.is_ghost = true
	cstate.clear_transient_combat()
	cstate.hp = 1.0
	_push_utility_cooldowns(peer_id)

	var floor_cfg: FloorConfig = _zone_manager.get_floor_config(current_floor)
	var is_in_dungeon: bool = floor_cfg != null and floor_cfg.is_dungeon
	var result: Dictionary = (
		_zone_manager.respawn_peer_in_same_instance(peer_id, "center")
		if is_in_dungeon
		else _zone_manager.transfer_peer_to_floor(peer_id, current_floor, "center")
	)
	if result.is_empty():
		return

	_peer_input_queues[peer_id] = []
	_peer_last_frame.erase(peer_id)

	var party_id: int = _party_service.get_party_id(peer_id)
	var party_members: Array[int] = _party_service.get_party_members(peer_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2
	var target_layer: String = str(result["layer_id"])

	var broken_raw: Array = dur_res["broken_names"] as Array
	var broken_names: Array[String] = []
	for bn_val: Variant in broken_raw:
		broken_names.append(str(bn_val))
	var broken_suffix: String = " BROKEN: %s!" % ", ".join(broken_names) if not broken_names.is_empty() else ""
	var death_msg: String = "You died! Equipped gear lost 20%% durability.%s Run to your corpse and press [E] to revive." % broken_suffix

	print("[SERVER] Peer %d died at %s %s -> Ghost at %s::%s" % [peer_id, current_floor, str(record.corpse_position), current_floor, target_layer])
	_rpc_enter_zone.rpc_id(peer_id, current_floor, target_layer, spawn_pos, record.level, record.class_id, party_id, party_members)
	_push_full_fog_for_floor(peer_id, current_floor)
	_push_corpse_state(peer_id)
	_push_inventory_state(peer_id)
	_rpc_server_notice.rpc_id(peer_id, death_msg, true)
	_emit_server_telemetry()


func _refresh_peer_equipment_stats(peer_id: int) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	if rec == null or cstate == null:
		return
	var bonuses: Dictionary = InventoryService.compute_equipment_bonuses(rec)
	cstate.apply_equipment_bonuses(bonuses)
	cstate.apply_talent_ranks(rec.talent_ranks)


func _push_inventory_state(peer_id: int, sync_collect_quests: bool = true) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null:
		return
	var repair_cost: int = InventoryService.compute_repair_all_cost(rec)
	_rpc_sync_inventory.rpc_id(peer_id, rec.export_inventory_payload(), repair_cost)
	if sync_collect_quests and QuestService.sync_collect_objectives(rec):
		_repository.save(rec)
		_push_quests_state(peer_id)


func _push_quests_state(peer_id: int) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null:
		return
	_rpc_sync_quests.rpc_id(peer_id, rec.export_quests_payload())


func _push_professions_state(peer_id: int) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null:
		return
	_rpc_sync_professions.rpc_id(peer_id, rec.export_professions_payload())


func _push_talents_state(peer_id: int) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null:
		return
	_rpc_sync_talents.rpc_id(peer_id, rec.export_talents_payload())


func _push_corpse_state(peer_id: int) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	if rec == null:
		return
	_rpc_sync_corpse_state.rpc_id(peer_id, rec.is_ghost, rec.corpse_floor_id, rec.corpse_position)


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
			player_packets.append(player.export_snapshot(ack_seq, rec, cstate).to_packet())

		var enemy_packets: Array = inst.combat_runtime.export_enemy_packets() if inst.combat_runtime != null else []
		var proj_packets: Array = inst.combat_runtime.export_projectile_packets() if inst.combat_runtime != null else []
		var trap_packets: Array = inst.combat_runtime.export_trap_packets() if inst.combat_runtime != null else []
		var dungeon_flags: int = 0
		if inst.combat_runtime != null:
			if inst.combat_runtime.arena_sealed:
				dungeon_flags |= 1 << 0
			if inst.combat_runtime.boss_defeated:
				dungeon_flags |= 1 << 1

		for recipient_id: int in inst.peers:
			_rpc_receive_snapshot.rpc_id(recipient_id, inst.key, player_packets, enemy_packets, proj_packets, dungeon_flags, trap_packets, _server_tick)


func _client_physics_tick(delta: float) -> void:
	if _client_world == null or not _client_world.has_active_player():
		return
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return

	var prof_on: bool = DevDebugOverlay.perf_spike_logging_enabled
	var prof_t0: int = Time.get_ticks_usec() if prof_on else 0
	if prof_on:
		DevDebugOverlay.record_physics_step()

	# Apply latest buffered world snapshot strictly inside _physics_process() so PlayerController's
	# global_position is never mutated during idle _process() frames (zero physics-interpolation judder).
	if not _pending_world_snapshot.is_empty():
		var snap_pkt: Dictionary = _pending_world_snapshot
		_pending_world_snapshot = {}
		_apply_buffered_world_snapshot(snap_pkt, delta)

	var input_batch: Array = _client_world.sample_and_predict(delta)
	if not input_batch.is_empty():
		_rpc_submit_inputs.rpc_id(1, _current_floor_id, input_batch)

	if prof_t0 > 0:
		DevDebugOverlay.record_client_world_usec(Time.get_ticks_usec() - prof_t0)

	if not _text_input_focused:
		if Input.is_action_just_pressed(&"interact"):
			_rpc_request_interact.rpc_id(1)

		if Input.is_action_just_pressed(&"use_potion"):
			request_use_potion(0, _pinned_potion_item_id)


func _apply_buffered_world_snapshot(pkt: Dictionary, fixed_delta: float) -> void:
	if not is_client_mode or _client_world == null:
		return
	var instance_key: String = str(pkt.get("instance_key", ""))
	if instance_key != _current_instance_key:
		return

	var dungeon_flags: int = int(pkt.get("dungeon_flags", 0))
	var arena_sealed: bool = (dungeon_flags & (1 << 0)) != 0
	var boss_defeated: bool = (dungeon_flags & (1 << 1)) != 0
	_client_world.apply_dungeon_state(arena_sealed, boss_defeated)

	var snap_result: Dictionary = _client_world.apply_world_snapshot(
		_local_peer_id,
		pkt.get("player_packets", []) as Array,
		pkt.get("enemy_packets", []) as Array,
		pkt.get("proj_packets", []) as Array,
		fixed_delta,
		pkt.get("trap_packets", []) as Array
	)
	var local_snap: PlayerSnapshot = snap_result.get("local_player", null) as PlayerSnapshot
	var boss_snap: EnemySnapshot = snap_result.get("boss", null) as EnemySnapshot
	local_boss_snapshot_updated.emit(boss_snap)

	if local_snap != null:
		if local_snap.level != _local_level:
			_local_level = local_snap.level
			local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)
		local_combat_snapshot_updated.emit(local_snap)


# --- Client Public Actions ---

func request_dev_level_up() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_level_up.rpc_id(1)


func request_party_toggle() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_toggle.rpc_id(1)


func request_class_switch() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_class_switch.rpc_id(1)


var _pinned_potion_item_id: String = ""


func set_pinned_potion_item_id(item_id: String) -> void:
	_pinned_potion_item_id = item_id


func request_equip_item(instance_uid: int, preferred_slot: String = "") -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_equip_item.rpc_id(1, instance_uid, preferred_slot)


func request_unequip_slot(slot_key: String, target_bag_slot: int = -1) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_unequip_slot.rpc_id(1, slot_key, target_bag_slot)


func request_move_bag_slot(from_slot: int, to_slot: int, split_half: bool = false) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_move_bag_slot.rpc_id(1, from_slot, to_slot, split_half)


func request_move_bank_slot(from_slot: int, to_slot: int, split_half: bool = false) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_move_bank_slot.rpc_id(1, from_slot, to_slot, split_half)


func request_destroy_bag_item(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_destroy_bag_item.rpc_id(1, instance_uid)


func request_use_potion(preferred_uid: int = 0, preferred_item_id: String = "") -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_use_potion.rpc_id(1, preferred_uid, preferred_item_id)


func request_use_maintenance_kit(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_use_maintenance_kit.rpc_id(1, instance_uid)


func request_use_cooked_meal(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_use_cooked_meal.rpc_id(1, instance_uid)


func _push_active_gadgets_for_instance(inst: ZoneInstanceManager.ZoneInstance) -> void:
	if inst == null or inst.combat_runtime == null:
		return
	var pkt: Array = inst.combat_runtime.export_active_gadgets_packet()
	for pid: int in inst.peers:
		_rpc_sync_active_gadgets.rpc_id(pid, pkt)


func request_use_first_aid_triage(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_use_first_aid_triage.rpc_id(1, instance_uid)


func request_learn_recipe_scroll(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_learn_recipe_scroll.rpc_id(1, instance_uid)


func request_use_gadget(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_use_gadget.rpc_id(1, instance_uid)


func request_use_gadget_targeted(instance_uid: int, target_pos: Vector2) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_use_gadget_targeted.rpc_id(1, instance_uid, target_pos)


func _push_utility_cooldowns(peer_id: int) -> void:
	if not is_server_mode:
		return
	var cs: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	if cs == null:
		return
	_rpc_sync_utility_cooldowns.rpc_id(peer_id, cs.gadget_cooldown, cs.triage_cooldown)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_utility_cooldowns(gadget_cd: float, triage_cd: float) -> void:
	if is_client_mode:
		local_utility_cooldowns_updated.emit(maxf(0.0, gadget_cd), maxf(0.0, triage_cd))


func request_vendor_repair() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_vendor_repair.rpc_id(1)


func request_vendor_buy(item_id: String, target_bag_slot: int = -1) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_vendor_buy.rpc_id(1, item_id, target_bag_slot)


func request_vendor_sell(instance_uid: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_vendor_sell.rpc_id(1, instance_uid)


func request_craft_recipe(recipe_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_craft_recipe.rpc_id(1, recipe_id)


func request_cancel_craft() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_cancel_craft.rpc_id(1)


func request_cancel_activity() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_cancel_activity.rpc_id(1)


func request_learn_talent(talent_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_learn_talent.rpc_id(1, talent_id)


func request_reset_talents() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_reset_talents.rpc_id(1)


func request_set_class(target_class_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_set_class.rpc_id(1, target_class_id)


func request_race_switch() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_race_switch.rpc_id(1)


func request_set_race(target_race_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_set_race.rpc_id(1, target_race_id)


func request_dev_clear_lockouts() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_clear_lockouts.rpc_id(1)


func request_dev_toggle_god_mode() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_toggle_god_mode.rpc_id(1)


func request_dev_damage_boss_half() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_damage_boss_half.rpc_id(1)


func request_dev_tp_echoing_floor2() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_tp_floor.rpc_id(1, "floor_02", 3)


func request_dev_tp_obsidian_floor3() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_tp_floor.rpc_id(1, "floor_03", 5)


func request_dev_tp_floor2() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_dev_tp_floor2.rpc_id(1)


func request_send_chat(channel: String, text: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_send_chat.rpc_id(1, channel, text)


func request_inspect_peer(target_peer_id: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_inspect_peer.rpc_id(1, target_peer_id)


func request_party_invite(target_peer_id: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_invite.rpc_id(1, target_peer_id)


func request_party_accept() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_accept.rpc_id(1)


func request_party_decline() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_decline.rpc_id(1)


func request_party_leave() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_leave.rpc_id(1)


func request_party_kick(target_peer_id: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_party_kick.rpc_id(1, target_peer_id)


func request_trade_initiate(target_peer_id: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_initiate.rpc_id(1, target_peer_id)


func request_trade_accept() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_accept.rpc_id(1)


func request_trade_decline() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_decline.rpc_id(1)


func request_trade_set_item(instance_uid: int, quantity: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_set_item.rpc_id(1, instance_uid, quantity)


func request_trade_set_gold(amount: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_set_gold.rpc_id(1, amount)


func request_trade_toggle_lock() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_toggle_lock.rpc_id(1)


func request_trade_confirm() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_confirm.rpc_id(1)


func request_trade_cancel() -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_trade_cancel.rpc_id(1)


func request_bank_deposit_item(instance_uid: int, target_bank_slot: int = -1) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_bank_deposit_item.rpc_id(1, instance_uid, target_bank_slot)


func request_bank_withdraw_item(instance_uid: int, target_bag_slot: int = -1) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_bank_withdraw_item.rpc_id(1, instance_uid, target_bag_slot)


func request_bank_deposit_gold(amount: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_bank_deposit_gold.rpc_id(1, amount)


func request_bank_withdraw_gold(amount: int) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_bank_withdraw_gold.rpc_id(1, amount)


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
	_peer_node_cooldowns[peer_id] = {}
	_peer_cache_cooldowns[peer_id] = {}

	var class_cfg: ClassConfig = get_class_config(record.class_id)
	var bonuses: Dictionary = InventoryService.compute_equipment_bonuses(record)
	var cstate: PlayerCombatState = PlayerCombatState.new()
	cstate.race_id = record.race_id if not record.race_id.is_empty() else "human"
	cstate.configure(class_cfg, record.level, true, bonuses, record.talent_ranks)
	_peer_combat_states[peer_id] = cstate

	var player: PlayerController = _zone_manager.spawn_peer(peer_id, record.floor_id, "hub", record.spawn_id)
	if player != null:
		if class_cfg != null and class_cfg.movement_config != null:
			player.config = class_cfg.movement_config
		player.is_ghost = record.is_ghost

	var spawn_pos: Vector2 = player.global_position if player != null else Vector2.ZERO
	var party_id: int = _party_service.get_party_id(peer_id)
	var party_members: Array[int] = _party_service.get_party_members(peer_id)

	print("[SERVER] Peer %d joined -> %s::hub (%s Lv %d)" % [peer_id, record.floor_id, record.class_id, record.level])
	_rpc_enter_zone.rpc_id(peer_id, record.floor_id, "hub", spawn_pos, record.level, record.class_id, party_id, party_members)
	_reveal_safe_hub_fog(peer_id, record.floor_id)
	_update_peer_fog_of_war(peer_id, record.floor_id, spawn_pos)
	_push_all_explored_fog(peer_id)
	_push_inventory_state(peer_id, false)
	_push_professions_state(peer_id)
	_push_talents_state(peer_id)
	_push_quests_state(peer_id)
	_push_corpse_state(peer_id)
	_rpc_sync_discovered_landmarks.rpc_id(peer_id, record.discovered_landmarks)
	_emit_server_telemetry()


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_server_mode:
		return

	print("[SERVER] Peer %d disconnected" % peer_id)
	_cancel_peer_trade(peer_id, "Partner disconnected.")
	var disc_inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(peer_id)
	var disc_cs: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	if disc_cs != null:
		disc_cs.cancel_craft_channel()
		if disc_cs.cancel_fishing():
			_broadcast_fishing_state(disc_inst, peer_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
	var affected_party_peers: Array[int] = _party_service.remove_peer(peer_id)
	_zone_manager.remove_peer(peer_id)
	_peer_records.erase(peer_id)
	_peer_combat_states.erase(peer_id)
	_peer_input_queues.erase(peer_id)
	_peer_highest_queued_seq.erase(peer_id)
	_peer_last_processed_seq.erase(peer_id)
	_peer_last_frame.erase(peer_id)
	_peer_node_cooldowns.erase(peer_id)
	_peer_cache_cooldowns.erase(peer_id)
	_peer_last_chat_msec.erase(peer_id)

	for member_id: int in affected_party_peers:
		if member_id != peer_id and _peer_records.has(member_id):
			_push_party_state(member_id)
	_broadcast_party_frames()

	_emit_server_telemetry()


func _on_connected_to_server() -> void:
	_local_peer_id = multiplayer.get_unique_id()
	client_connected.emit(_local_peer_id)


func _on_connection_failed() -> void:
	_pending_world_snapshot.clear()
	_last_received_snapshot_tick = -1
	client_disconnected.emit("Connection failed")


func _on_server_disconnected() -> void:
	_pending_world_snapshot.clear()
	_last_received_snapshot_tick = -1
	if is_instance_valid(_client_world):
		_client_world.clear_world()
	vendor_closed.emit()
	bank_closed.emit()
	trade_closed.emit("Disconnected from server", false)
	client_disconnected.emit("Disconnected from server")


func _on_client_vendor_range_exited() -> void:
	vendor_closed.emit()


func _on_client_nearby_stations_changed(station_ids: PackedStringArray) -> void:
	local_nearby_stations_updated.emit(station_ids)


func get_local_nearby_stations() -> PackedStringArray:
	if is_instance_valid(_client_world):
		return _client_world.get_nearby_station_ids()
	return PackedStringArray()


func _on_client_bank_range_exited() -> void:
	bank_closed.emit()


func _on_client_npc_dialogue_range_exited() -> void:
	npc_dialogue_closed.emit()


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
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	if player == null or floor_node == null or record == null or cstate == null:
		return

	var current_floor: String = _zone_manager.get_peer_floor_id(sender_id)

	# 1. Ghost Corpse Reclaim (120px WoW-style radius; blocked while Dungeon Boss Arena is sealed).
	if record.is_ghost:
		var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
		if inst != null and inst.combat_runtime != null and inst.combat_runtime.arena_sealed:
			_rpc_server_notice.rpc_id(sender_id, "Cannot reclaim corpse while the Boss Arena is sealed! Wait for fight end or wipe.", true)
			return
		if current_floor == record.corpse_floor_id and player.global_position.distance_to(record.corpse_position) <= CORPSE_RECLAIM_RADIUS:
			record.is_ghost = false
			record.corpse_floor_id = ""
			record.corpse_position = Vector2.ZERO
			player.is_ghost = false
			_refresh_peer_equipment_stats(sender_id)
			cstate.revive_partial(0.5, 0.5)
			_repository.save(record)

			if inst != null and inst.combat_runtime != null:
				inst.combat_runtime.queue_floating_text("REVIVED!", player.global_position + Vector2(0.0, -64.0), Color(0.45, 0.98, 0.72, 1.0))

			_push_corpse_state(sender_id)
			_rpc_server_notice.rpc_id(sender_id, "Corpse reclaimed! Revived at 50% HP / 50% Mana.", false)
		else:
			_rpc_server_notice.rpc_id(sender_id, "You are a Ghost! Reclaim your corpse before interacting.", true)
		return

	# 1b. Active Fishing Reel / Early-Reel check: pressing [E] while fishing ALWAYS resolves the active cast!
	if cstate.is_fishing():
		var inst_f: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
		var reel_res: Dictionary = cstate.reel_fishing()
		_broadcast_fishing_state(inst_f, sender_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
		var outcome_f: String = str(reel_res.get("outcome", ""))
		if outcome_f == "catch":
			cstate.trigger_fishing_reel_burst(int(reel_res.get("tool_tier", 0)), player.global_position)
			_complete_peer_fishing_catch(
				sender_id,
				player,
				cstate,
				inst_f,
				reel_res.get("pool_cfg", null) as FishingPoolConfig,
				reel_res.get("bobber_pos", player.global_position) as Vector2
			)
		elif outcome_f == "early":
			_rpc_server_notice.rpc_id(sender_id, str(reel_res.get("reason", "Reeled too early!")), true)
		return

	# 2. Guardrail: Resolve [E] to the single closest valid interactable in range
	# (Hub & Field NPCs, Workshop Stations, Skinnable Corpses, Landmarks, Caches, Gathering Nodes, and Portals).
	var current_layer: String = _zone_manager.get_peer_layer_id(sender_id)
	var hit: Dictionary = floor_node.find_closest_interactable(player.global_position, current_layer)
	var inst_int: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	var near_corpse: CombatZoneRuntime.SkinnableCorpse = null
	var corpse_dist: float = INF
	if inst_int != null and inst_int.combat_runtime != null:
		near_corpse = inst_int.combat_runtime.find_skinnable_corpse_for_peer(sender_id, player.global_position)
		if near_corpse != null:
			corpse_dist = player.global_position.distance_to(near_corpse.position)

	var best_world_dist: float = float(hit.get("dist", INF)) if not hit.is_empty() else INF
	if near_corpse != null and corpse_dist < best_world_dist:
		if cstate.is_channeling_interact():
			return
		var skin_entry: Dictionary = record.ensure_profession("skinning")
		var skin_lv: int = int(skin_entry["level"])
		if near_corpse.mob_cfg != null and skin_lv < near_corpse.mob_cfg.skin_req_level:
			_rpc_server_notice.rpc_id(sender_id, "Requires Skinning Lv %d to skin %s." % [near_corpse.mob_cfg.skin_req_level, near_corpse.mob_cfg.display_name], true)
			return
		if not player.is_on_floor():
			_rpc_server_notice.rpc_id(sender_id, "Stand still on the ground to skin.", true)
			return
		var skin_tool_tier: int = InventoryService.get_best_gathering_tool_tier(record, "skinning")
		var skin_req_tier: int = near_corpse.mob_cfg.skin_required_tool_tier if near_corpse.mob_cfg != null else 0
		var skin_name: String = near_corpse.mob_cfg.display_name if near_corpse.mob_cfg != null else "corpse"
		var skin_tool_chk: Dictionary = ProfessionService.check_tool_requirement(skin_tool_tier, "skinning", skin_req_tier, "skin", skin_name)
		if not bool(skin_tool_chk.get("ok", false)):
			_rpc_server_notice.rpc_id(sender_id, str(skin_tool_chk.get("reason", "Requires a Skinning Knife.")), true)
			return
		cstate.start_skin_channel(near_corpse.corpse_uid, near_corpse.mob_cfg, player.global_position, skin_tool_tier)
		return

	if hit.is_empty():
		return

	var hit_kind: String = str(hit["kind"])
	if hit_kind == "npc":
		var npc_id: String = str(hit["id"])
		_open_npc_dialogue_for_peer(sender_id, record, npc_id)
		return

	if hit_kind == "station":
		var station: CraftingStation = hit["node"] as CraftingStation
		if station != null:
			_rpc_open_crafting_station.rpc_id(sender_id, station.profession_id, station.station_id)
		return

	if hit_kind == "fishing_pool":
		var fpool: FishingPool = hit["node"] as FishingPool
		if fpool != null and fpool.config != null:
			if cstate.is_channeling_interact():
				return
			if cstate.is_in_combat():
				_rpc_server_notice.rpc_id(sender_id, "Cannot fish while in combat.", true)
				return
			if not player.is_on_floor():
				_rpc_server_notice.rpc_id(sender_id, "Stand still on the ground to fish.", true)
				return
			var fish_tool_tier: int = InventoryService.get_best_gathering_tool_tier(record, "fishing")
			var fish_tool_chk: Dictionary = ProfessionService.check_tool_requirement(fish_tool_tier, "fishing", fpool.config.required_tool_tier, "fish at", fpool.config.display_name)
			if not bool(fish_tool_chk.get("ok", false)):
				_rpc_server_notice.rpc_id(sender_id, str(fish_tool_chk.get("reason", "Requires a Fishing Rod.")), true)
				return
			var bob_pos: Vector2 = fpool.get_bobber_world_pos()
			var face_dir: int = 1 if bob_pos.x >= player.global_position.x else -1
			if absf(bob_pos.x - player.global_position.x) > 4.0:
				player.set_facing_direct(face_dir)
			var bite_bonus: float = ProfessionService.get_fishing_bite_bonus_sec(fish_tool_tier)
			cstate.start_fishing(fpool.pool_uid, fpool.config, bob_pos, player.global_position, -1.0, bite_bonus, fish_tool_tier)
			_broadcast_fishing_state(inst_int, sender_id, int(PlayerCombatState.FishingPhase.WAITING), fpool.pool_uid, bob_pos, cstate.fishing_bite_window_total)
			if inst_int != null and inst_int.combat_runtime != null:
				inst_int.combat_runtime.queue_sfx_ring(bob_pos, fpool.config.pool_color.lightened(0.35), 16.0, 0.25, sender_id, "water_splash")
		return

	if hit_kind == "landmark":
		var lm: LoreLandmark = hit["node"] as LoreLandmark
		if lm != null:
			_handle_landmark_inspect(sender_id, player, cstate, record, lm)
		return

	if hit_kind == "cache":
		var cache: ExplorerCache = hit["node"] as ExplorerCache
		if cache != null:
			_handle_explorer_cache_open(sender_id, player, cstate, record, cache)
		return

	if hit_kind == "gather":
		var gather_node: GatheringNode = hit["node"] as GatheringNode
		if gather_node != null and gather_node.config != null:
			var cds: Dictionary = _peer_node_cooldowns.get(sender_id, {}) as Dictionary
			var rem_cd: float = float(cds.get(gather_node.node_uid, 0.0))
			if rem_cd > 0.0:
				_rpc_server_notice.rpc_id(sender_id, "%s respawning in %.0fs." % [gather_node.config.display_name, ceilf(rem_cd)], true)
				return
			if cstate.is_channeling_interact():
				return
			if not player.is_on_floor():
				_rpc_server_notice.rpc_id(sender_id, "Stand still on the ground to gather.", true)
				return
			var g_tool_tier: int = InventoryService.get_best_gathering_tool_tier(record, gather_node.config.profession_id)
			var gather_verb: String = "mine" if gather_node.config.profession_id == "mining" else ("chop" if gather_node.config.profession_id == "logging" else "harvest")
			var g_tool_chk: Dictionary = ProfessionService.check_tool_requirement(g_tool_tier, gather_node.config.profession_id, gather_node.config.required_tool_tier, gather_verb, gather_node.config.display_name)
			if not bool(g_tool_chk.get("ok", false)):
				_rpc_server_notice.rpc_id(sender_id, str(g_tool_chk.get("reason", "Requires a gathering tool.")), true)
				return
			cstate.start_gather_channel(gather_node.node_uid, gather_node.config, player.global_position, g_tool_tier)
		return

	if hit_kind != "portal":
		return

	# 4. ZonePortal transition (Level 4 hard gate enforced server-side).
	var portal: ZonePortal = hit["node"] as ZonePortal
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
		_rpc_server_notice.rpc_id(sender_id, msg, true)
		return

	var target_layer: String = "hub"
	if target_cfg.is_dungeon:
		var rem_lockout: int = record.get_lockout_remaining_sec(target_cfg.lockout_id)
		if rem_lockout > 0:
			_rpc_server_notice.rpc_id(sender_id, "Locked out of %s (%s remaining)." % [target_cfg.display_name, _format_duration(rem_lockout)], true)
			return
		var party_members_enter: Array[int] = _party_service.get_party_members(sender_id)
		var alloc: Dictionary = _zone_manager.allocate_dungeon_layer(sender_id, target_cfg.floor_id, party_members_enter)
		if not bool(alloc.get("ok", false)):
			_rpc_server_notice.rpc_id(sender_id, str(alloc.get("reason", "Cannot enter dungeon.")), true)
			return
		target_layer = str(alloc["layer_id"])
	elif target_cfg.has_hub_phasing and portal.target_spawn_id != "center":
		# Guardrail (Slice 0.17): Exiting Sunken Den to Floor 3's eastern Obsidian Threshold (outside hub)
		# allocates a party-aware wing layer immediately so party members stay co-located with zero flicker.
		var dest_spawn: Vector2 = _zone_manager.get_floor_spawn_position(target_cfg.floor_id, portal.target_spawn_id)
		if dest_spawn.x < target_cfg.hub_min_x or dest_spawn.x > target_cfg.hub_max_x:
			var party_members_exit: Array[int] = _party_service.get_party_members(sender_id)
			target_layer = _zone_manager.allocate_wing_layer(sender_id, target_cfg.floor_id, party_members_exit)

	var result: Dictionary = _zone_manager.transfer_peer_to_floor(sender_id, portal.target_floor_id, portal.target_spawn_id, target_layer)
	if result.is_empty():
		return

	_cancel_peer_trade(sender_id, "Trade cancelled (changed zone).")
	cstate.cancel_gather_channel()
	cstate.cancel_skin_channel()
	cstate.cancel_craft_channel()
	cstate.cancel_fishing()
	record.floor_id = str(result["floor_id"])
	record.spawn_id = portal.target_spawn_id
	_repository.save(record)

	_peer_input_queues[sender_id] = []
	_peer_last_frame.erase(sender_id)

	var party_id: int = _party_service.get_party_id(sender_id)
	var party_members: Array[int] = _party_service.get_party_members(sender_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2

	print("[SERVER] Peer %d transitioned -> %s::%s" % [sender_id, record.floor_id, target_layer])
	_rpc_enter_zone.rpc_id(sender_id, record.floor_id, target_layer, spawn_pos, record.level, record.class_id, party_id, party_members)
	_reveal_safe_hub_fog(sender_id, record.floor_id)
	_update_peer_fog_of_war(sender_id, record.floor_id, spawn_pos)
	_push_full_fog_for_floor(sender_id, record.floor_id)
	_push_corpse_state(sender_id)
	var post_inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	var post_corpses: Array = post_inst.combat_runtime.export_skinnable_corpses_for_peer(sender_id) if (post_inst != null and post_inst.combat_runtime != null) else []
	_rpc_sync_skinnable_corpses.rpc_id(sender_id, post_corpses)
	var post_gadgets: Array = post_inst.combat_runtime.export_active_gadgets_packet() if (post_inst != null and post_inst.combat_runtime != null) else []
	_rpc_sync_active_gadgets.rpc_id(sender_id, post_gadgets)
	_rpc_server_notice.rpc_id(sender_id, "Entered %s" % target_cfg.display_name, false)
	_emit_server_telemetry()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_equip_item(instance_uid: int, preferred_slot: String = "") -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return
	if rec.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Cannot swap equipment while a Ghost.", true)
		return

	var res: Dictionary = InventoryService.equip_from_bag(rec, instance_uid, preferred_slot)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Equip failed")), true)
		return

	_refresh_peer_equipment_stats(sender_id)
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Equipped %s" % str(res["item_name"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_unequip_slot(slot_key: String, target_bag_slot: int = -1) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return
	if rec.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Cannot swap equipment while a Ghost.", true)
		return

	var res: Dictionary = InventoryService.unequip_slot(rec, slot_key, target_bag_slot)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Unequip failed")), true)
		return

	_refresh_peer_equipment_stats(sender_id)
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Unequipped %s" % str(res["item_name"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_move_bag_slot(from_slot: int, to_slot: int, split_half: bool = false) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return
	var locked_uids: Dictionary = _trade_service.get_peer_offered_uids(sender_id) if _trade_service != null else {}
	var res: Dictionary = InventoryService.move_bag_slot(rec, from_slot, to_slot, split_half, locked_uids)
	if not bool(res.get("ok", false)):
		var rsn: String = str(res.get("reason", ""))
		if not rsn.is_empty() and rsn != "Same slot.":
			_rpc_server_notice.rpc_id(sender_id, rsn, true)
		return
	_repository.save(rec)
	_push_inventory_state(sender_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_move_bank_slot(from_slot: int, to_slot: int, split_half: bool = false) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_bank_access(sender_id, rec):
		return
	var res: Dictionary = InventoryService.move_bank_slot(rec, from_slot, to_slot, split_half)
	if not bool(res.get("ok", false)):
		var rsn: String = str(res.get("reason", ""))
		if not rsn.is_empty() and rsn != "Same slot.":
			_rpc_server_notice.rpc_id(sender_id, rsn, true)
		return
	_repository.save(rec)
	_rpc_sync_bank.rpc_id(sender_id, rec.export_bank_payload())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_destroy_bag_item(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return
	if rec.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Cannot destroy items while a Ghost.", true)
		return
	# Guardrail #1: Cancel any active Slice 0.24 crafting channel cleanly (matching sell/bank rules).
	_cancel_peer_craft_with_notice(sender_id, "Crafting cancelled (destroyed item).")
	var locked_uids: Dictionary = _trade_service.get_peer_offered_uids(sender_id) if _trade_service != null else {}
	var res: Dictionary = InventoryService.destroy_bag_item(rec, instance_uid, locked_uids)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot destroy item.")), true)
		return
	_repository.save(rec)
	_push_inventory_state(sender_id)
	var qty_d: int = int(res.get("quantity", 1))
	var qty_sfx: String = " x%d" % qty_d if qty_d > 1 else ""
	_rpc_server_notice.rpc_id(sender_id, "Destroyed %s%s." % [str(res["item_name"]), qty_sfx], false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_use_potion(preferred_uid: int, preferred_item_id: String = "") -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if rec == null or cstate == null or player == null:
		return

	var check: Dictionary = cstate.can_use_potion(player)
	if not bool(check.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(check.get("reason", "")), true)
		return

	var res: Dictionary = InventoryService.consume_potion(rec, preferred_uid, preferred_item_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "No Health Potion")), true)
		return

	var healed: float = cstate.apply_potion_heal(float(res["heal_amount"]))
	var mana_amt: float = float(res.get("restore_mana_amount", 0.0))
	var mana_restored: float = 0.0
	if mana_amt > 0.0 and cstate.max_mana > 0.0:
		var before_mp: float = cstate.mana
		cstate.mana = minf(cstate.max_mana, cstate.mana + mana_amt)
		mana_restored = cstate.mana - before_mp
	var cleansed: bool = false
	if bool(res.get("cleanses_hostile_dots", false)):
		cstate.status_effects.clear_hostile_dots()
		cleansed = true
	_repository.save(rec)
	_push_inventory_state(sender_id)

	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_floating_text("+%d HP" % int(roundf(healed)), player.global_position + Vector2(0.0, -60.0), Color(0.36, 0.96, 0.48, 1.0))
		if mana_restored > 0.5:
			inst.combat_runtime.queue_floating_text("+%d MP" % int(roundf(mana_restored)), player.global_position + Vector2(0.0, -76.0), Color(0.38, 0.80, 1.0, 1.0))
		if cleansed:
			inst.combat_runtime.queue_floating_text("CLEANSED!", player.global_position + Vector2(0.0, -90.0), Color(0.54, 0.98, 0.84, 1.0))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_use_maintenance_kit(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if rec == null or cstate == null or player == null:
		return
	if rec.is_ghost or player.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Cannot apply Maintenance Kits while a Ghost.", true)
		return

	var res: Dictionary = InventoryService.consume_maintenance_kit(rec, instance_uid)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot use item.")), true)
		return

	var effect_cfg: StatusEffectConfig = res["effect_cfg"] as StatusEffectConfig
	cstate.status_effects.apply_effect(effect_cfg, sender_id, false, 1.0)
	cstate.refresh_kit_vitals()
	_repository.save(rec)
	_push_inventory_state(sender_id)

	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_floating_text("APPLIED: %s" % str(res["item_name"]), player.global_position + Vector2(0.0, -68.0), effect_cfg.badge_color)
	_rpc_server_notice.rpc_id(sender_id, "Applied %s (20m buff — persists through death)." % str(res["item_name"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_use_cooked_meal(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if rec == null or cstate == null or player == null:
		return

	var check: Dictionary = cstate.can_use_cooked_meal(player)
	if not bool(check.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(check.get("reason", "Cannot eat right now.")), true)
		return

	var res: Dictionary = InventoryService.consume_cooked_meal(rec, instance_uid)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot eat item.")), true)
		return

	var effect_cfg: StatusEffectConfig = res["effect_cfg"] as StatusEffectConfig
	cstate.status_effects.apply_effect(effect_cfg, sender_id, false, 1.0)
	cstate.refresh_kit_vitals()
	var healed: float = cstate.apply_heal(float(res.get("heal_amount", 0.0)))
	_repository.save(rec)
	_push_inventory_state(sender_id)

	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if inst != null and inst.combat_runtime != null:
		if healed > 0.5:
			inst.combat_runtime.queue_floating_text("+%d HP" % int(roundf(healed)), player.global_position + Vector2(0.0, -56.0), Color(0.36, 0.96, 0.54, 1.0))
		inst.combat_runtime.queue_floating_text("WELL-FED!", player.global_position + Vector2(0.0, -72.0), effect_cfg.badge_color)
	_rpc_server_notice.rpc_id(sender_id, "Ate %s — %s (20m)." % [str(res["item_name"]), effect_cfg.display_name], false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_use_first_aid_triage(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if rec == null or cstate == null or player == null:
		return

	var check: Dictionary = cstate.can_use_triage(player)
	if not bool(check.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(check.get("reason", "First Aid unavailable.")), true)
		return

	var res: Dictionary = InventoryService.consume_first_aid_triage(rec, instance_uid)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot use First Aid item.")), true)
		return

	var effect_cfg: StatusEffectConfig = res["effect_cfg"] as StatusEffectConfig
	cstate.status_effects.apply_effect(effect_cfg, sender_id, false, 1.0)
	cstate.apply_triage_cooldown()
	_push_utility_cooldowns(sender_id)
	var cleansed: bool = false
	if bool(res.get("cleanses_hostile_dots", false)):
		cstate.status_effects.clear_hostile_dots()
		cleansed = true
	_repository.save(rec)
	_push_inventory_state(sender_id)

	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_floating_text("TRIAGE (%ds)" % int(roundf(effect_cfg.duration_sec)), player.global_position + Vector2(0.0, -64.0), effect_cfg.badge_color)
		if cleansed:
			inst.combat_runtime.queue_floating_text("CLEANSED!", player.global_position + Vector2(0.0, -80.0), Color(0.54, 0.98, 0.84, 1.0))
	_rpc_server_notice.rpc_id(sender_id, "Applied %s (3s HoT%s)." % [str(res["item_name"]), " + DoT cleanse" if cleansed else ""], false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_learn_recipe_scroll(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if rec == null:
		return
	if rec.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Cannot study scrolls while a Ghost.", true)
		return

	var res: Dictionary = InventoryService.consume_recipe_scroll(rec, instance_uid)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot learn scroll.")), true)
		return

	_repository.save(rec)
	_push_inventory_state(sender_id)
	_push_professions_state(sender_id)
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if inst != null and inst.combat_runtime != null and player != null:
		inst.combat_runtime.queue_floating_text("LEARNED: %s!" % str(res["recipe_name"]), player.global_position + Vector2(0.0, -72.0), Color(0.54, 0.94, 1.0, 1.0))
	var prof_lbl: String = ProfessionService.get_profession_display_name(str(res["prof_id"]))
	_rpc_server_notice.rpc_id(sender_id, "Learned %s recipe: %s!" % [prof_lbl, str(res["recipe_name"])], false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_use_gadget(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var player: PlayerController = _zone_manager.get_player(sender_id)
	var default_target: Vector2 = (player.global_position + Vector2(float(player.facing) * 64.0, 0.0)) if player != null else Vector2.ZERO
	_execute_targeted_gadget_request(sender_id, instance_uid, default_target, false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_use_gadget_targeted(instance_uid: int, target_pos: Vector2) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	_execute_targeted_gadget_request(sender_id, instance_uid, target_pos, true)


func _execute_targeted_gadget_request(sender_id: int, instance_uid: int, target_pos: Vector2, has_explicit_target: bool) -> void:
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if rec == null or cstate == null or player == null or inst == null or inst.combat_runtime == null:
		return

	var check: Dictionary = cstate.can_use_gadget(player)
	if not bool(check.get("ok", false)):
		_push_utility_cooldowns(sender_id)
		_rpc_server_notice.rpc_id(sender_id, str(check.get("reason", "Gadget on cooldown.")), true)
		return

	# Inspect gadget kind BEFORE consuming so Safe Hub / wall / LOS rejections never waste an item!
	var preview_cfg: ItemConfig = null
	for b_inst: ItemInstance in rec.bag:
		if b_inst.instance_uid == instance_uid:
			preview_cfg = ItemRegistry.get_item(b_inst.item_id)
			break
	if preview_cfg == null or not preview_cfg.is_gadget():
		_rpc_server_notice.rpc_id(sender_id, "Item is not a Tinkering Gadget.", true)
		return

	var rt: CombatZoneRuntime = inst.combat_runtime
	var is_targeted_world_gadget: bool = (
		preview_cfg.gadget_kind == "shale_blast_bomb"
		or preview_cfg.gadget_kind == "prism_signal_flare"
		or preview_cfg.gadget_kind == "clockwork_decoy"
	)
	var caster_in_safe_hub: bool = (
		(inst.layer_id == "hub" and not rt.is_dungeon)
		or CombatZoneRuntime.is_point_in_safe_hub(rt.floor_node, player.global_position, rt.is_dungeon)
	)
	if caster_in_safe_hub and is_targeted_world_gadget:
		_rpc_server_notice.rpc_id(sender_id, "Cannot deploy %s inside a Safe Zone Hub." % preview_cfg.display_name, true)
		return

	var validated_ground_pos: Vector2 = player.global_position
	var validated_facing: int = player.facing
	if preview_cfg.targeting_mode == ItemConfig.TargetingMode.GROUND_PLACE:
		var space_state: PhysicsDirectSpaceState2D = rt.floor_node.get_world_2d().direct_space_state if rt.floor_node != null else null
		var place_target: Vector2 = target_pos if has_explicit_target else (player.global_position + Vector2(float(player.facing) * 24.0, 0.0))
		var gcheck: Dictionary = CombatZoneRuntime.validate_ground_place_target(
			rt.floor_node,
			space_state,
			player.global_position,
			place_target,
			preview_cfg.throw_range_px,
			rt.is_dungeon,
			rt.arena_sealed,
			player.facing
		)
		if not bool(gcheck.get("ok", false)):
			_rpc_server_notice.rpc_id(sender_id, "Cannot place %s here (%s)." % [preview_cfg.display_name, str(gcheck.get("reason", "blocked"))], true)
			return
		validated_ground_pos = gcheck["position"] as Vector2
		validated_facing = int(gcheck["facing"])
	elif preview_cfg.targeting_mode == ItemConfig.TargetingMode.BALLISTIC_THROW:
		var launch_chk: Dictionary = CombatZoneRuntime.compute_ballistic_launch(
			player.global_position,
			target_pos,
			preview_cfg.throw_range_px,
			Vector2i.ZERO,
			player.facing
		)
		if CombatZoneRuntime.is_point_in_safe_hub(rt.floor_node, launch_chk["target_pos"] as Vector2, rt.is_dungeon):
			_rpc_server_notice.rpc_id(sender_id, "Cannot throw %s into a Safe Zone Hub." % preview_cfg.display_name, true)
			return

	var res: Dictionary = InventoryService.consume_gadget(rec, instance_uid)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot use gadget.")), true)
		return

	var gkind: String = str(res["gadget_kind"])
	var hand_pos: Vector2 = player.global_position + Vector2(float(validated_facing) * 12.0, -24.0)
	if gkind == "shale_blast_bomb":
		rt.launch_shale_blast_bomb(sender_id, player, cstate, target_pos, preview_cfg.throw_range_px)
		_rpc_server_notice.rpc_id(sender_id, "Threw Shale Blast Bomb!", false)
	elif gkind == "prism_signal_flare":
		player.lock_attack_facing(validated_facing, 0.16)
		rt.deploy_prism_signal_flare(sender_id, validated_ground_pos, hand_pos, true)
		_rpc_server_notice.rpc_id(sender_id, "Deployed Prism Signal Flare (+5% party damage aura for 15s).", false)
	elif gkind == "field_repair_kit":
		var rep: Dictionary = InventoryService.apply_field_repair_kit(rec, 0.35)
		_refresh_peer_equipment_stats(sender_id)
		rt.queue_floating_text("FIELD REPAIR (+35%)", player.global_position + Vector2(0.0, -68.0), Color(0.96, 0.84, 0.42, 1.0))
		_rpc_server_notice.rpc_id(sender_id, "Field Repair Kit restored +35%% durability on %d item(s)." % int(rep["repaired_count"]), false)
	elif gkind == "clockwork_decoy":
		player.lock_attack_facing(validated_facing, 0.16)
		rt.deploy_clockwork_decoy(sender_id, validated_ground_pos, validated_facing, hand_pos, true)
		_rpc_server_notice.rpc_id(sender_id, "Deployed Clockwork Decoy (taunts nearby non-boss monsters for 5s).", false)

	cstate.apply_gadget_cooldown()
	_push_utility_cooldowns(sender_id)
	_repository.save(rec)
	_push_inventory_state(sender_id)
	if rt.active_gadgets_dirty:
		rt.active_gadgets_dirty = false
		_push_active_gadgets_for_instance(inst)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_craft_recipe(recipe_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(sender_id)
	if rec == null or cstate == null or player == null:
		return
	if not player.is_on_floor():
		_rpc_server_notice.rpc_id(sender_id, "Stand still on the ground to craft.", true)
		return
	if cstate.is_channeling_interact():
		return

	var nearby_stations: PackedStringArray = floor_node.find_nearby_station_ids(player.global_position) if floor_node != null else PackedStringArray()
	var check: Dictionary = ProfessionService.can_craft_recipe(rec, recipe_id, cstate.is_in_combat(), nearby_stations)
	if not bool(check.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(check.get("reason", "Craft failed.")), true)
		return

	var recipe_cfg: RecipeConfig = check["recipe"] as RecipeConfig
	cstate.start_craft_channel(recipe_cfg, player.global_position)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_cancel_craft() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	_cancel_peer_craft_with_notice(sender_id, "Crafting cancelled.")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_cancel_activity() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	if cstate == null:
		return
	if cstate.cancel_craft_channel():
		_rpc_server_notice.rpc_id(sender_id, "Crafting cancelled.", false)
		return
	if cstate.cancel_gather_channel():
		_rpc_server_notice.rpc_id(sender_id, "Gathering cancelled.", false)
		return
	if cstate.cancel_skin_channel():
		_rpc_server_notice.rpc_id(sender_id, "Skinning cancelled.", false)
		return
	if cstate.cancel_fishing():
		var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
		_broadcast_fishing_state(inst, sender_id, int(PlayerCombatState.FishingPhase.NONE), "", Vector2.ZERO, 0.0)
		_rpc_server_notice.rpc_id(sender_id, "Fishing cancelled.", false)


func _cancel_peer_craft_with_notice(peer_id: int, reason: String) -> void:
	var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	if cstate != null and cstate.cancel_craft_channel():
		_rpc_server_notice.rpc_id(peer_id, reason, true)


func _complete_peer_craft(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	inst: ZoneInstanceManager.ZoneInstance,
	recipe_id: String
) -> void:
	var rec: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(peer_id)
	if rec == null or cstate == null or player == null:
		return
	if _trade_service != null and _trade_service.is_peer_in_trade(peer_id):
		_rpc_server_notice.rpc_id(peer_id, "Crafting cancelled (trade active).", true)
		return

	var nearby_stations: PackedStringArray = floor_node.find_nearby_station_ids(player.global_position) if floor_node != null else PackedStringArray()
	var res: Dictionary = ProfessionService.craft_recipe(rec, recipe_id, cstate.is_in_combat(), nearby_stations)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(peer_id, str(res.get("reason", "Craft failed.")), true)
		return

	if bool(res["char_leveled_up"]):
		cstate.update_level(rec.level, true)
		_rpc_sync_player_meta.rpc_id(peer_id, rec.level, rec.class_id)
		_push_talents_state(peer_id)
		if inst != null and inst.combat_runtime != null:
			inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % rec.level, player.global_position + Vector2(0.0, -78.0), Color(1.0, 0.92, 0.28, 1.0))

	if inst != null and inst.combat_runtime != null:
		inst.combat_runtime.queue_sfx_ring(player.global_position + Vector2(0.0, -24.0), Color(0.96, 0.86, 0.42, 0.90), 20.0, 0.24, peer_id, "ui_anvil")

	var craft_quest_updates: Array[Dictionary] = QuestService.advance_craft_objective(rec, recipe_id)
	var collect_changed: bool = QuestService.sync_collect_objectives(rec)
	_repository.save(rec)
	_push_inventory_state(peer_id, false)
	_push_professions_state(peer_id)
	if not craft_quest_updates.is_empty() or collect_changed or bool(res["char_leveled_up"]):
		_push_quests_state(peer_id)

	var parts: Array[String] = ["Crafted %s" % str(res["output_name"])]
	parts.append("+%d %s XP" % [int(res["prof_xp"]), ProfessionService.get_profession_display_name(str(res["prof_id"]))])
	if bool(res["first_craft"]):
		parts.append("First-Craft Discovery! +%d Char XP" % int(res["char_xp"]))
	for qu: Dictionary in craft_quest_updates:
		var q_suffix: String = " (Ready!)" if bool(qu["just_ready"]) else ""
		parts.append("%s: %d/%d%s" % [str(qu["obj_label"]), int(qu["count"]), int(qu["required"]), q_suffix])
	_rpc_server_notice.rpc_id(peer_id, " | ".join(parts), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_learn_talent(talent_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return

	var res: Dictionary = ProfessionService.learn_talent(rec, talent_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot learn talent.")), true)
		return

	_refresh_peer_equipment_stats(sender_id)
	_repository.save(rec)
	_push_talents_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Learned %s (Rank %d)" % [str(res["talent_name"]), int(res["new_rank"])], false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_reset_talents() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return

	var in_hub: bool = _zone_manager.get_peer_layer_id(sender_id) == "hub"
	var res: Dictionary = ProfessionService.reset_talents(rec, in_hub)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot reset talents.")), true)
		return

	_refresh_peer_equipment_stats(sender_id)
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_push_talents_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Talents reset for %dg. Points refunded!" % int(res["cost"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_vendor_repair() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_vendor_access(sender_id, rec):
		return

	var res: Dictionary = InventoryService.repair_all_equipped(rec)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Repair failed")), true)
		return

	_refresh_peer_equipment_stats(sender_id)
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Repaired all equipped gear for %dg." % int(res["cost"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_vendor_buy(item_id: String, target_bag_slot: int = -1) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_vendor_access(sender_id, rec):
		return

	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(sender_id)
	var player: PlayerController = _zone_manager.get_player(sender_id)
	var vendor: VendorNpc = floor_node.find_vendor_at(player.global_position) if (floor_node != null and player != null) else null
	if vendor == null or not vendor.catalog_item_ids.has(item_id):
		_rpc_server_notice.rpc_id(sender_id, "Item not sold by this vendor.", true)
		return

	var res: Dictionary = InventoryService.buy_item(rec, item_id, target_bag_slot)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Purchase failed")), true)
		return

	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Bought %s for %dg." % [str(res["item_name"]), int(res["cost"])], false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_vendor_sell(instance_uid: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_vendor_access(sender_id, rec):
		return

	_cancel_peer_craft_with_notice(sender_id, "Crafting cancelled (sold item).")
	var res: Dictionary = InventoryService.sell_bag_item(rec, instance_uid)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Sell failed")), true)
		return

	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Sold %s x%d for +%dg." % [str(res["item_name"]), int(res.get("qty_sold", 1)), int(res["gold_gained"])], false)


func _validate_vendor_access(peer_id: int, rec: CharacterRecord) -> bool:
	if _reject_if_in_trade(peer_id):
		return false
	if rec.is_ghost:
		_rpc_server_notice.rpc_id(peer_id, "Ghosts cannot trade or repair. Reclaim your corpse first.", true)
		return false
	if _zone_manager.get_peer_layer_id(peer_id) != "hub":
		_rpc_server_notice.rpc_id(peer_id, "Move closer to the Quartermaster.", true)
		return false
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(peer_id)
	var player: PlayerController = _zone_manager.get_player(peer_id)
	if floor_node == null or player == null or floor_node.find_vendor_at(player.global_position) == null:
		_rpc_server_notice.rpc_id(peer_id, "Move closer to the Quartermaster.", true)
		return false
	return true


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
	record.xp = 0
	_repository.save(record)
	if cstate != null:
		cstate.update_level(record.level, not record.is_ghost)

	print("[SERVER] Dev Level +1 for Peer %d -> Lv %d" % [sender_id, record.level])
	_rpc_sync_player_meta.rpc_id(sender_id, record.level, record.class_id)
	_push_talents_state(sender_id)
	_push_quests_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Level increased to Lv %d" % record.level, false)


## Authoritative race-class transition helpers (shared by live RPCs and headless verification).
static func format_allowed_classes(race_id: String) -> String:
	var allowed: PackedStringArray = RaceRegistry.get_allowed_classes(race_id)
	var names: Array[String] = []
	for cid: String in allowed:
		names.append(cid.capitalize())
	return ", ".join(names)


## Validates and applies a class change on `record`, reconciling talents & equipment safely.
static func apply_class_change(record: CharacterRecord, target_class_id: String) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "No character record"}
	var norm_cls: String = target_class_id.to_lower()
	if not CLASS_CYCLE.has(norm_cls):
		return {"ok": false, "reason": "Unknown class '%s'" % target_class_id}
	var cur_race: String = record.race_id if not record.race_id.is_empty() else "human"
	if not RaceRegistry.is_class_allowed(cur_race, norm_cls):
		return {
			"ok": false,
			"reason": "%s cannot play %s (allowed: %s)." % [
				RaceRegistry.get_display_name(cur_race),
				norm_cls.capitalize(),
				format_allowed_classes(cur_race),
			],
		}
	record.class_id = norm_cls
	record.talent_ranks.clear()
	var gear_notices: Array[String] = InventoryService.reconcile_class_equipment(record, true)
	return {"ok": true, "class_id": norm_cls, "gear_notices": gear_notices}


## Applies a race change on `record`. Keeps current class if compatible; otherwise falls back
## to RaceRegistry.get_default_class(new_race_id) and reconciles equipment without deleting earned loot.
static func apply_race_change(record: CharacterRecord, target_race_id: String) -> Dictionary:
	if record == null:
		return {"ok": false, "reason": "No character record"}
	var norm_race: String = target_race_id.to_lower()
	if not RACE_CYCLE.has(norm_race):
		return {"ok": false, "reason": "Unknown race '%s'" % target_race_id}
	var prev_class: String = record.class_id if not record.class_id.is_empty() else "knight"
	record.race_id = norm_race
	if RaceRegistry.is_class_allowed(norm_race, prev_class):
		return {
			"ok": true,
			"race_id": norm_race,
			"class_changed": false,
			"old_class": prev_class,
			"new_class": prev_class,
			"gear_notices": [],
		}
	var fallback_cls: String = RaceRegistry.get_default_class(norm_race)
	record.class_id = fallback_cls
	record.talent_ranks.clear()
	var gear_notices: Array[String] = InventoryService.reconcile_class_equipment(record, true)
	return {
		"ok": true,
		"race_id": norm_race,
		"class_changed": true,
		"old_class": prev_class,
		"new_class": fallback_cls,
		"gear_notices": gear_notices,
	}


func _sync_peer_after_class_change(sender_id: int, record: CharacterRecord, cstate: PlayerCombatState, player: PlayerController) -> ClassConfig:
	var new_cfg: ClassConfig = get_class_config(record.class_id)
	var bonuses: Dictionary = InventoryService.compute_equipment_bonuses(record)
	if cstate != null:
		cstate.race_id = record.race_id if not record.race_id.is_empty() else "human"
		cstate.configure(new_cfg, record.level, not record.is_ghost, bonuses, record.talent_ranks)
	if player != null and new_cfg != null and new_cfg.movement_config != null:
		player.config = new_cfg.movement_config
	_rpc_sync_player_meta.rpc_id(sender_id, record.level, record.class_id)
	_push_inventory_state(sender_id)
	_rpc_sync_bank.rpc_id(sender_id, record.export_bank_payload())
	_push_talents_state(sender_id)
	return new_cfg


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

	var next_class: String = RaceRegistry.get_next_allowed_class(record.race_id, record.class_id)
	var res: Dictionary = apply_class_change(record, next_class)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Class switch rejected")), true)
		return
	_repository.save(record)
	var new_cfg: ClassConfig = _sync_peer_after_class_change(sender_id, record, cstate, player)

	print("[SERVER] Peer %d switched class -> %s (race=%s, talents refunded, gear reconciled)" % [sender_id, record.class_id, record.race_id])
	_rpc_server_notice.rpc_id(sender_id, "Switched class to %s (talent points refunded)." % new_cfg.display_name, false)
	for g_note_val: Variant in (res.get("gear_notices", []) as Array):
		_rpc_server_notice.rpc_id(sender_id, str(g_note_val), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_set_class(target_class_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if record == null or cstate == null:
		return

	var res: Dictionary = apply_class_change(record, target_class_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Class not allowed for this race.")), true)
		return
	_repository.save(record)
	_sync_peer_after_class_change(sender_id, record, cstate, player)
	for g_note_val: Variant in (res.get("gear_notices", []) as Array):
		_rpc_server_notice.rpc_id(sender_id, str(g_note_val), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_race_switch() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if record == null:
		return
	var idx: int = RACE_CYCLE.find(record.race_id)
	var next_race: String = RACE_CYCLE[(idx + 1) % RACE_CYCLE.size()]
	_handle_server_race_change(sender_id, next_race, true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_set_race(target_race_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	_handle_server_race_change(sender_id, target_race_id, false)


func _handle_server_race_change(sender_id: int, target_race_id: String, announce_switch: bool) -> void:
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if record == null:
		return
	var res: Dictionary = apply_race_change(record, target_race_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Race change rejected")), true)
		return
	_repository.save(record)
	if cstate != null:
		cstate.race_id = record.race_id if not record.race_id.is_empty() else "human"
	_rpc_sync_player_race.rpc_id(sender_id, record.race_id)

	var race_name: String = RaceRegistry.get_display_name(record.race_id)
	if bool(res.get("class_changed", false)):
		var old_cls: String = str(res["old_class"]).capitalize()
		var new_cfg: ClassConfig = _sync_peer_after_class_change(sender_id, record, cstate, player)
		var new_cls: String = new_cfg.display_name if new_cfg != null else record.class_id.capitalize()
		print("[SERVER] Peer %d switched race -> %s (class fallback %s -> %s)" % [sender_id, record.race_id, old_cls, new_cls])
		_rpc_server_notice.rpc_id(sender_id, "Switched to %s — %s unavailable, switched to %s." % [race_name, old_cls, new_cls], false)
		for g_note_val: Variant in (res.get("gear_notices", []) as Array):
			_rpc_server_notice.rpc_id(sender_id, str(g_note_val), false)
	elif announce_switch:
		print("[SERVER] Peer %d switched race -> %s" % [sender_id, record.race_id])
		_rpc_server_notice.rpc_id(sender_id, "Switched race to %s." % race_name, false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_clear_lockouts() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return
	rec.clear_all_lockouts()
	_repository.save(rec)
	_rpc_server_notice.rpc_id(sender_id, "All dungeon lockouts cleared.", false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_toggle_god_mode() -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	if cstate == null:
		return
	cstate.god_mode = not cstate.god_mode
	_rpc_sync_god_mode.rpc_id(sender_id, cstate.god_mode)
	_rpc_server_notice.rpc_id(sender_id, "God Mode: %s (HP clamps >= 1)" % ("ON" if cstate.god_mode else "OFF"), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_damage_boss_half() -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	var player: PlayerController = _zone_manager.get_player(sender_id)
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	if inst == null or inst.combat_runtime == null or player == null:
		return
	if not inst.combat_runtime.dev_damage_boss_half(sender_id, player.global_position, cstate):
		_rpc_server_notice.rpc_id(sender_id, "No active Boss in this instance.", true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_tp_floor(target_floor_id: String, min_lv: int) -> void:
	_execute_dev_tp_floor(multiplayer.get_remote_sender_id(), target_floor_id, min_lv)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dev_tp_floor2() -> void:
	_execute_dev_tp_floor(multiplayer.get_remote_sender_id(), "floor_04", 5)


func _execute_dev_tp_floor(sender_id: int, target_floor_id: String, min_lv: int) -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var record: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	if record == null or cstate == null:
		return
	if record.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Reclaim your corpse before teleporting.", true)
		return

	if record.level < min_lv:
		record.level = min_lv
		record.xp = 0
		cstate.update_level(record.level, true)

	var result: Dictionary = _zone_manager.transfer_peer_to_floor(sender_id, target_floor_id, "center", "hub")
	if result.is_empty():
		return

	_cancel_peer_trade(sender_id, "Trade cancelled (teleported).")
	cstate.cancel_gather_channel()
	cstate.cancel_skin_channel()
	cstate.cancel_craft_channel()
	cstate.cancel_fishing()
	cstate.status_effects.clear_hostile_dots()
	record.floor_id = target_floor_id
	record.spawn_id = "center"
	_repository.save(record)
	_peer_input_queues[sender_id] = []
	_peer_last_frame.erase(sender_id)

	var party_id: int = _party_service.get_party_id(sender_id)
	var party_members: Array[int] = _party_service.get_party_members(sender_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2

	_rpc_enter_zone.rpc_id(sender_id, target_floor_id, "hub", spawn_pos, record.level, record.class_id, party_id, party_members)
	_reveal_safe_hub_fog(sender_id, target_floor_id)
	_update_peer_fog_of_war(sender_id, target_floor_id, spawn_pos)
	_push_full_fog_for_floor(sender_id, target_floor_id)
	_push_talents_state(sender_id)
	_push_corpse_state(sender_id)
	var fcfg: FloorConfig = _zone_manager.get_floor_config(target_floor_id)
	var fname: String = fcfg.display_name if fcfg != null else target_floor_id
	_rpc_server_notice.rpc_id(sender_id, "Teleported to %s Hub (Lv %d)." % [fname, record.level], false)
	_emit_server_telemetry()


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
		_evict_from_dungeon_if_needed(sender_id, "Left party inside dungeon — returned to Floor 4 Hub.")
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
	_broadcast_party_frames()

	_emit_server_telemetry()


func _push_party_state(peer_id: int) -> void:
	var party_id: int = _party_service.get_party_id(peer_id)
	var leader_id: int = _party_service.get_party_leader(party_id)
	var members: Array[int] = _party_service.get_party_members(peer_id)
	_rpc_sync_party.rpc_id(peer_id, party_id, members, leader_id)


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
	_pending_world_snapshot.clear()
	_last_received_snapshot_tick = -1
	_local_level = level
	_local_class_id = class_id
	_local_party_id = party_id
	_local_party_members = _to_int_array(party_members)

	_client_world.load_floor(floor_id, spawn_pos, _local_peer_id, layer_id)
	_client_world.set_party_members(_local_party_members)
	_client_world.set_bot_enabled(_bot_enabled)
	var enter_cls: ClassConfig = get_class_config(_local_class_id)
	if enter_cls != null and enter_cls.movement_config != null:
		_client_world.set_local_movement_config(enter_cls.movement_config)
	vendor_closed.emit()
	bank_closed.emit()

	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)
	local_class_updated.emit(_local_class_id)
	local_race_updated.emit(_local_race_id)
	local_party_updated.emit(_local_party_id, _local_party_members)
	local_boss_snapshot_updated.emit(null)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase_layer(floor_id: String, new_layer_id: String) -> void:
	if not is_client_mode or _client_world == null:
		return
	if floor_id != _current_floor_id:
		return

	_current_layer_id = new_layer_id
	_current_instance_key = ZoneInstanceManager.make_instance_key(floor_id, new_layer_id)
	_pending_world_snapshot.clear()
	_last_received_snapshot_tick = -1
	_client_world.on_phase_changed(new_layer_id)
	if new_layer_id != "hub":
		vendor_closed.emit()
		bank_closed.emit()

	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_receive_snapshot(
	instance_key: String,
	player_packets: Array,
	enemy_packets: Array,
	proj_packets: Array,
	dungeon_flags: int = 0,
	trap_packets: Array = [],
	server_tick: int = 0
) -> void:
	if not is_client_mode or _client_world == null:
		return
	if instance_key != _current_instance_key:
		return
	# Guardrail: Strictly keep only the newest snapshot by server_tick; apply inside _physics_process().
	if server_tick > 0 and server_tick <= _last_received_snapshot_tick:
		return
	_last_received_snapshot_tick = server_tick
	_pending_world_snapshot = {
		"instance_key": instance_key,
		"player_packets": player_packets,
		"enemy_packets": enemy_packets,
		"proj_packets": proj_packets,
		"dungeon_flags": dungeon_flags,
		"trap_packets": trap_packets,
		"server_tick": server_tick,
	}


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_god_mode(enabled: bool) -> void:
	if not is_client_mode:
		return
	local_god_mode_updated.emit(enabled)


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
	var cls_cfg: ClassConfig = get_class_config(_local_class_id)
	if _client_world != null and cls_cfg != null and cls_cfg.movement_config != null:
		_client_world.set_local_movement_config(cls_cfg.movement_config)
	local_zone_updated.emit(_current_floor_id, _current_layer_id, _local_level)
	local_class_updated.emit(_local_class_id)
	local_race_updated.emit(_local_race_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_player_race(race_id: String) -> void:
	if not is_client_mode:
		return
	_local_race_id = race_id if not race_id.is_empty() else "human"
	local_race_updated.emit(_local_race_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_party(party_id: int, member_ids: Array, leader_id: int = 0) -> void:
	if not is_client_mode:
		return
	_local_party_id = party_id
	_local_party_leader_id = leader_id
	_local_party_members = _to_int_array(member_ids)
	if _client_world != null:
		_client_world.set_party_members(_local_party_members)
	local_party_updated.emit(_local_party_id, _local_party_members)
	if _local_party_members.size() <= 1:
		local_party_pins_updated.emit(_current_floor_id, [])
		local_all_party_pins_updated.emit({})
		party_frames_updated.emit(0, [])


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_inventory(payload: Dictionary, repair_cost: int) -> void:
	if not is_client_mode:
		return
	local_inventory_updated.emit(payload, repair_cost)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_professions(payload: Dictionary) -> void:
	if not is_client_mode:
		return
	if is_instance_valid(_client_world):
		var profs: Dictionary = payload.get("professions", {}) as Dictionary
		var skin_entry: Dictionary = profs.get("skinning", {}) as Dictionary
		_client_world.set_local_skinning_level(int(skin_entry.get("level", 1)))
	local_professions_updated.emit(payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_talents(payload: Dictionary) -> void:
	if not is_client_mode:
		return
	local_talents_updated.emit(payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_fog_chunks(floor_id: String, revealed_chunks: Array) -> void:
	if not is_client_mode:
		return
	local_fog_updated.emit(floor_id, revealed_chunks)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_all_fog_chunks(fog_by_floor: Dictionary) -> void:
	if not is_client_mode:
		return
	local_all_fog_updated.emit(fog_by_floor)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_party_map_pins(floor_id: String, pins: Array) -> void:
	if not is_client_mode:
		return
	local_party_pins_updated.emit(floor_id, pins)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_all_party_map_pins(pins_by_floor: Dictionary) -> void:
	if not is_client_mode:
		return
	local_all_party_pins_updated.emit(pins_by_floor)
	local_party_pins_updated.emit(_current_floor_id, pins_by_floor.get(_current_floor_id, []) as Array)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_node_cooldowns(cooldowns_by_uid: Dictionary) -> void:
	if not is_client_mode or _client_world == null:
		return
	_client_world.set_personal_node_cooldowns(cooldowns_by_uid)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_cache_cooldowns(cooldowns_by_uid: Dictionary) -> void:
	if not is_client_mode or _client_world == null:
		return
	_client_world.set_personal_cache_cooldowns(cooldowns_by_uid)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_discovered_landmarks(discovered: PackedStringArray) -> void:
	if not is_client_mode:
		return
	if _client_world != null:
		_client_world.set_discovered_landmarks(discovered)
	local_discovered_landmarks_updated.emit(discovered)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_corpse_state(is_ghost: bool, corpse_floor_id: String, corpse_pos: Vector2) -> void:
	if not is_client_mode:
		return
	if _client_world != null:
		_client_world.set_corpse_state(is_ghost, corpse_floor_id, corpse_pos)
	local_corpse_updated.emit(is_ghost, corpse_floor_id, corpse_pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_open_vendor(vendor_name: String, catalog_ids: Array, repair_cost: int) -> void:
	if not is_client_mode:
		return
	var typed_catalog: Array[String] = []
	for v: Variant in catalog_ids:
		typed_catalog.append(str(v))
	vendor_opened.emit(vendor_name, typed_catalog, repair_cost)


@rpc("authority", "call_remote", "reliable")
func _rpc_open_crafting_station(profession_id: String, station_id: String) -> void:
	if not is_client_mode:
		return
	crafting_station_opened.emit(profession_id, station_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_skinnable_corpses(corpses_data: Array) -> void:
	if not is_client_mode:
		return
	if _client_world != null:
		_client_world.sync_skinnable_corpses(corpses_data)
	skinnable_corpses_synced.emit(corpses_data)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_fishing_state(peer_id: int, phase: int, pool_uid: String, bobber_pos: Vector2, bite_window_sec: float) -> void:
	if not is_client_mode:
		return
	if _client_world != null:
		_client_world.sync_fishing_state(peer_id, phase, pool_uid, bobber_pos, bite_window_sec)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_active_gadgets(gadgets_data: Array) -> void:
	if not is_client_mode:
		return
	if _client_world != null:
		_client_world.sync_active_gadgets(gadgets_data)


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


static func _format_duration(total_sec: int) -> String:
	var h: int = int(total_sec / 3600)
	var m: int = int((total_sec % 3600) / 60)
	var s: int = total_sec % 60
	if h > 0:
		return "%dh %dm" % [h, m]
	if m > 0:
		return "%dm %ds" % [m, s]
	return "%ds" % s


static func _to_int_array(raw: Array) -> Array[int]:
	var result: Array[int] = []
	for v: Variant in raw:
		result.append(int(v))
	return result


# --- Slice 0.6c: Social, Inspect, Party Invites/Frames, Trade, & Bank ---

func _reject_if_in_trade(peer_id: int) -> bool:
	if _trade_service != null and _trade_service.is_peer_in_trade(peer_id):
		_rpc_server_notice.rpc_id(peer_id, "Finish or cancel your active trade before modifying inventory.", true)
		return true
	return false


func _handle_peer_death_trade_cancel(peer_id: int) -> void:
	_cancel_peer_trade(peer_id, "Trade cancelled (player died).")


func _cancel_peer_trade(peer_id: int, reason: String) -> void:
	if _trade_service == null:
		return
	var res: Dictionary = _trade_service.cancel_trade_for_peer(peer_id, reason)
	if not bool(res.get("cancelled", false)):
		return
	var peer_a: int = int(res.get("peer_a", 0))
	var peer_b: int = int(res.get("peer_b", 0))
	if peer_a > 0 and _peer_records.has(peer_a):
		_rpc_trade_closed.rpc_id(peer_a, reason, false)
	if peer_b > 0 and _peer_records.has(peer_b):
		_rpc_trade_closed.rpc_id(peer_b, reason, false)


func _validate_active_trades() -> void:
	if _trade_service == null or _zone_manager == null:
		return
	var sessions: Array[TradeService.TradeSession] = _trade_service.get_all_sessions()
	for session: TradeService.TradeSession in sessions:
		var pa: PlayerController = _zone_manager.get_player(session.peer_a)
		var pb: PlayerController = _zone_manager.get_player(session.peer_b)
		var ca: PlayerCombatState = _peer_combat_states.get(session.peer_a, null) as PlayerCombatState
		var cb: PlayerCombatState = _peer_combat_states.get(session.peer_b, null) as PlayerCombatState
		var ra: CharacterRecord = _peer_records.get(session.peer_a, null) as CharacterRecord
		var rb: CharacterRecord = _peer_records.get(session.peer_b, null) as CharacterRecord
		var ia: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(session.peer_a)
		var ib: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(session.peer_b)

		var break_reason: String = ""
		if pa == null or pb == null or ca == null or cb == null or ra == null or rb == null:
			break_reason = "Trade cancelled (partner unavailable)."
		elif ra.is_ghost or rb.is_ghost:
			break_reason = "Trade cancelled (cannot trade while Ghost)."
		elif ca.is_in_combat() or cb.is_in_combat():
			break_reason = "Trade cancelled (entered combat)."
		elif ia == null or ib == null or ia.key != ib.key:
			break_reason = "Trade cancelled (changed zone)."
		elif pa.global_position.distance_to(pb.global_position) > TradeService.TRADE_BREAK_MAX_DIST_PX:
			break_reason = "Trade cancelled (moved too far apart)."

		if not break_reason.is_empty():
			_cancel_peer_trade(session.peer_a, break_reason)


func _push_trade_session(session: TradeService.TradeSession) -> void:
	if _trade_service == null or session == null:
		return
	var rec_a: CharacterRecord = _peer_records.get(session.peer_a, null) as CharacterRecord
	var rec_b: CharacterRecord = _peer_records.get(session.peer_b, null) as CharacterRecord
	if rec_a == null or rec_b == null:
		return
	_rpc_sync_trade_session.rpc_id(session.peer_a, _trade_service.export_session_payload(session, session.peer_a, rec_a, rec_b))
	_rpc_sync_trade_session.rpc_id(session.peer_b, _trade_service.export_session_payload(session, session.peer_b, rec_a, rec_b))


func _evict_from_dungeon_if_needed(peer_id: int, reason: String) -> void:
	if _zone_manager == null:
		return
	var cur_floor: String = _zone_manager.get_peer_floor_id(peer_id)
	var floor_cfg: FloorConfig = _zone_manager.get_floor_config(cur_floor)
	if floor_cfg == null or not floor_cfg.is_dungeon:
		return
	var record: CharacterRecord = _peer_records.get(peer_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(peer_id, null) as PlayerCombatState
	if record == null or cstate == null:
		return

	_cancel_peer_trade(peer_id, "Trade cancelled (left dungeon).")
	var result: Dictionary = _zone_manager.transfer_peer_to_floor(peer_id, "floor_03", "center", "hub")
	if result.is_empty():
		return

	cstate.cancel_gather_channel()
	cstate.cancel_skin_channel()
	cstate.cancel_craft_channel()
	cstate.cancel_fishing()
	record.floor_id = "floor_03"
	record.spawn_id = "center"
	_repository.save(record)
	_peer_input_queues[peer_id] = []
	_peer_last_frame.erase(peer_id)

	var party_id: int = _party_service.get_party_id(peer_id)
	var party_members: Array[int] = _party_service.get_party_members(peer_id)
	var spawn_pos: Vector2 = result["spawn_pos"] as Vector2
	_rpc_enter_zone.rpc_id(peer_id, "floor_03", "hub", spawn_pos, record.level, record.class_id, party_id, party_members)
	_reveal_safe_hub_fog(peer_id, "floor_03")
	_update_peer_fog_of_war(peer_id, "floor_03", spawn_pos)
	_push_full_fog_for_floor(peer_id, "floor_03")
	_push_corpse_state(peer_id)
	_rpc_server_notice.rpc_id(peer_id, reason, true)
	_emit_server_telemetry()


func _broadcast_party_frames() -> void:
	if _party_service == null or _zone_manager == null:
		return
	for peer_val: Variant in _peer_records.keys():
		var peer_id: int = int(peer_val)
		var members: Array[int] = _party_service.get_party_members(peer_id)
		if members.size() <= 1:
			continue
		var leader_id: int = _party_service.get_leader_for_peer(peer_id)
		var frame_arr: Array = []
		for mid: int in members:
			var mrec: CharacterRecord = _peer_records.get(mid, null) as CharacterRecord
			var mcs: PlayerCombatState = _peer_combat_states.get(mid, null) as PlayerCombatState
			if mrec == null or mcs == null:
				continue
			var mcls: ClassConfig = get_class_config(mrec.class_id)
			frame_arr.append({
				"peer_id": mid,
				"class_id": mrec.class_id,
				"class_name": mcls.display_name if mcls != null else mrec.class_id.capitalize(),
				"level": mrec.level,
				"hp": mcs.hp,
				"max_hp": mcs.max_hp,
				"shield_hp": mcs.shield_hp,
				"mana": mcs.mana,
				"max_mana": mcs.max_mana,
				"uses_mana": mcls.uses_mana if mcls != null else false,
				"is_ghost": mrec.is_ghost,
				"in_combat": mcs.is_in_combat(),
				"floor_id": _zone_manager.get_peer_floor_id(mid),
				"layer_id": _zone_manager.get_peer_layer_id(mid),
				"statuses": mcs.status_effects.export_packet(),
			})
		_rpc_sync_party_frames.rpc_id(peer_id, leader_id, frame_arr)


func _validate_bank_access(peer_id: int, rec: CharacterRecord) -> bool:
	if _reject_if_in_trade(peer_id):
		return false
	if rec.is_ghost:
		_rpc_server_notice.rpc_id(peer_id, "Ghosts cannot access the Sanctuary Vault. Reclaim your corpse first.", true)
		return false
	if _zone_manager.get_peer_layer_id(peer_id) != "hub":
		_rpc_server_notice.rpc_id(peer_id, "Move closer to the Vault Keeper.", true)
		return false
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(peer_id)
	var player: PlayerController = _zone_manager.get_player(peer_id)
	if floor_node == null or player == null or floor_node.find_bank_at(player.global_position) == null:
		_rpc_server_notice.rpc_id(peer_id, "Move closer to the Vault Keeper.", true)
		return false
	return true


# --- Client -> Server Social, Inspect, Party, Trade, & Bank RPCs ---

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_send_chat(channel: String, raw_text: String) -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peer_records.has(sender_id):
		return

	var now_msec: int = Time.get_ticks_msec()
	var last_msec: int = int(_peer_last_chat_msec.get(sender_id, 0))
	if now_msec - last_msec < CHAT_THROTTLE_MSEC:
		_rpc_server_notice.rpc_id(sender_id, "You are chatting too quickly.", true)
		return

	var clean: String = raw_text.replace("\r", " ").replace("\n", " ").strip_edges()
	if clean.is_empty():
		return
	if clean.length() > CHAT_MAX_LENGTH:
		clean = clean.substr(0, CHAT_MAX_LENGTH)
	_peer_last_chat_msec[sender_id] = now_msec

	var norm_chan: String = channel.strip_edges().to_lower()
	if norm_chan == "party":
		var members: Array[int] = _party_service.get_party_members(sender_id)
		if members.size() <= 1:
			_rpc_server_notice.rpc_id(sender_id, "You are not in a party.", true)
			return
		for mid: int in members:
			if _peer_records.has(mid):
				_rpc_receive_chat.rpc_id(mid, "party", sender_id, clean)
		return

	# Local channel: strictly interest-managed to peers in the exact same (floor_id, layer_id).
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	if inst == null:
		return
	for recipient_id: int in inst.peers:
		if _peer_records.has(recipient_id):
			_rpc_receive_chat.rpc_id(recipient_id, "local", sender_id, clean)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_inspect_peer(target_peer_id: int) -> void:
	if not is_server_mode or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peer_records.has(sender_id):
		return
	var target_rec: CharacterRecord = _peer_records.get(target_peer_id, null) as CharacterRecord
	var target_cs: PlayerCombatState = _peer_combat_states.get(target_peer_id, null) as PlayerCombatState
	if target_rec == null or target_cs == null:
		_rpc_server_notice.rpc_id(sender_id, "Player P%d is no longer online." % target_peer_id, true)
		return

	var same_party: bool = (sender_id == target_peer_id) or (_party_service.is_in_party(sender_id) and _party_service.get_party_id(sender_id) == _party_service.get_party_id(target_peer_id))
	var inst_a: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	var inst_b: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(target_peer_id)
	var same_inst: bool = inst_a != null and inst_b != null and inst_a.key == inst_b.key
	if not same_party and not same_inst:
		_rpc_server_notice.rpc_id(sender_id, "Player P%d is too far away to inspect." % target_peer_id, true)
		return
	if not same_party and target_cs.status_effects.is_stealthed():
		_rpc_server_notice.rpc_id(sender_id, "Cannot inspect a stealthed player.", true)
		return

	var cls_cfg: ClassConfig = get_class_config(target_rec.class_id)
	var equipped_dict: Dictionary = {}
	for slot_key: String in InventoryService.EQUIP_SLOT_ORDER:
		var item_inst: ItemInstance = target_rec.equipped.get(slot_key, null) as ItemInstance
		equipped_dict[slot_key] = item_inst.to_dict() if item_inst != null else {}

	var payload: Dictionary = {
		"peer_id": target_peer_id,
		"race_id": target_rec.race_id if not target_rec.race_id.is_empty() else "human",
		"class_id": target_rec.class_id,
		"class_name": cls_cfg.display_name if cls_cfg != null else target_rec.class_id.capitalize(),
		"level": target_rec.level,
		"is_ghost": target_rec.is_ghost,
		"max_hp": target_cs.max_hp,
		"max_mana": target_cs.max_mana,
		"uses_mana": cls_cfg.uses_mana if cls_cfg != null else false,
		"bonus_hp": target_cs.equip_bonus_hp,
		"bonus_damage": target_cs.equip_bonus_damage,
		"bonus_defense": target_cs.equip_bonus_defense,
		"equipped": equipped_dict,
	}
	_rpc_receive_inspect.rpc_id(sender_id, payload)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_party_invite(target_peer_id: int) -> void:
	if not is_server_mode or _party_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _peer_records.has(sender_id) or not _peer_records.has(target_peer_id):
		_rpc_server_notice.rpc_id(sender_id, "Player P%d is not online." % target_peer_id, true)
		return
	var res: Dictionary = _party_service.send_invite(sender_id, target_peer_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Invite failed.")), true)
		return
	_rpc_server_notice.rpc_id(sender_id, "Invited P%d to your party." % target_peer_id, false)
	_rpc_receive_party_invite.rpc_id(target_peer_id, sender_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_party_accept() -> void:
	if not is_server_mode or _party_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = _party_service.accept_invite(sender_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Could not join party.")), true)
		return

	var members: Array[int] = _party_service.get_party_members(sender_id)
	var sync_res: Dictionary = _zone_manager.sync_peer_to_party_wing(sender_id, members)
	if not sync_res.is_empty():
		var synced_floor: String = str(sync_res["floor_id"])
		var synced_layer: String = str(sync_res["new_layer"])
		_rpc_phase_layer.rpc_id(sender_id, synced_floor, synced_layer)
		_cancel_peer_trade(sender_id, "Trade cancelled (synced into party wing).")

	for mid: int in members:
		if _peer_records.has(mid):
			_push_party_state(mid)
			_rpc_server_notice.rpc_id(mid, "P%d joined the party (%d/%d)." % [sender_id, members.size(), PartyService.MAX_PARTY_SIZE], false)
	_broadcast_party_frames()
	_emit_server_telemetry()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_party_decline() -> void:
	if not is_server_mode or _party_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = _party_service.decline_invite(sender_id)
	if bool(res.get("ok", false)):
		var inviter_id: int = int(res.get("inviter_id", 0))
		if inviter_id > 0 and _peer_records.has(inviter_id):
			_rpc_server_notice.rpc_id(inviter_id, "P%d declined your party invite." % sender_id, true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_party_leave() -> void:
	if not is_server_mode or _party_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not _party_service.is_in_party(sender_id):
		return
	var affected: Array[int] = _party_service.leave_party(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "You left the party.", false)
	for mid: int in affected:
		if _peer_records.has(mid):
			_push_party_state(mid)
			if mid != sender_id:
				_rpc_server_notice.rpc_id(mid, "P%d left the party." % sender_id, false)
	_evict_from_dungeon_if_needed(sender_id, "Left party inside dungeon — returned to Floor 4 Hub.")
	_broadcast_party_frames()
	_emit_server_telemetry()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_party_kick(target_peer_id: int) -> void:
	if not is_server_mode or _party_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = _party_service.kick_member(sender_id, target_peer_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Kick failed.")), true)
		return

	var affected: Array = res.get("affected", []) as Array
	for m_val: Variant in affected:
		var mid: int = int(m_val)
		if _peer_records.has(mid):
			_push_party_state(mid)
			if mid == target_peer_id:
				_rpc_server_notice.rpc_id(mid, "You were kicked from the party by P%d." % sender_id, true)
			else:
				_rpc_server_notice.rpc_id(mid, "P%d was kicked from the party." % target_peer_id, false)

	_evict_from_dungeon_if_needed(target_peer_id, "Removed from party inside dungeon — returned to Floor 4 Hub.")
	_broadcast_party_frames()
	_emit_server_telemetry()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_initiate(target_peer_id: int) -> void:
	if not is_server_mode or _trade_service == null or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var pa: PlayerController = _zone_manager.get_player(sender_id)
	var pb: PlayerController = _zone_manager.get_player(target_peer_id)
	var ra: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var rb: CharacterRecord = _peer_records.get(target_peer_id, null) as CharacterRecord
	var ca: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var cb: PlayerCombatState = _peer_combat_states.get(target_peer_id, null) as PlayerCombatState
	var ia: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)
	var ib: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(target_peer_id)

	if pa == null or pb == null or ra == null or rb == null or ca == null or cb == null:
		_rpc_server_notice.rpc_id(sender_id, "Target player is unavailable.", true)
		return
	if ra.is_ghost or rb.is_ghost:
		_rpc_server_notice.rpc_id(sender_id, "Cannot trade while either player is a Ghost.", true)
		return
	if ca.is_in_combat() or cb.is_in_combat():
		_rpc_server_notice.rpc_id(sender_id, "Cannot trade while in combat.", true)
		return
	if ia == null or ib == null or ia.key != ib.key or pa.global_position.distance_to(pb.global_position) > TradeService.TRADE_INITIATE_MAX_DIST_PX:
		_rpc_server_notice.rpc_id(sender_id, "Move closer to P%d to trade." % target_peer_id, true)
		return

	var res: Dictionary = _trade_service.send_request(sender_id, target_peer_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Trade request failed.")), true)
		return
	_rpc_server_notice.rpc_id(sender_id, "Sent trade request to P%d." % target_peer_id, false)
	_rpc_receive_trade_request.rpc_id(target_peer_id, sender_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_accept() -> void:
	if not is_server_mode or _trade_service == null or _zone_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = _trade_service.accept_request(sender_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Trade failed.")), true)
		return

	var session: TradeService.TradeSession = res["session"] as TradeService.TradeSession
	var pa: PlayerController = _zone_manager.get_player(session.peer_a)
	var pb: PlayerController = _zone_manager.get_player(session.peer_b)
	var ra: CharacterRecord = _peer_records.get(session.peer_a, null) as CharacterRecord
	var rb: CharacterRecord = _peer_records.get(session.peer_b, null) as CharacterRecord
	var ca: PlayerCombatState = _peer_combat_states.get(session.peer_a, null) as PlayerCombatState
	var cb: PlayerCombatState = _peer_combat_states.get(session.peer_b, null) as PlayerCombatState
	var ia: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(session.peer_a)
	var ib: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(session.peer_b)

	if (
		pa == null or pb == null or ra == null or rb == null or ca == null or cb == null
		or ra.is_ghost or rb.is_ghost or ca.is_in_combat() or cb.is_in_combat()
		or ia == null or ib == null or ia.key != ib.key
		or pa.global_position.distance_to(pb.global_position) > TradeService.TRADE_BREAK_MAX_DIST_PX
	):
		_cancel_peer_trade(session.peer_a, "Trade cancelled (invalid conditions).")
		return

	_cancel_peer_craft_with_notice(session.peer_a, "Crafting cancelled (trade started).")
	_cancel_peer_craft_with_notice(session.peer_b, "Crafting cancelled (trade started).")
	_push_trade_session(session)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_decline() -> void:
	if not is_server_mode or _trade_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = _trade_service.decline_request(sender_id)
	if bool(res.get("ok", false)):
		var req_id: int = int(res.get("requester_id", 0))
		if req_id > 0 and _peer_records.has(req_id):
			_rpc_server_notice.rpc_id(req_id, "P%d declined your trade request." % sender_id, true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_set_item(instance_uid: int, quantity: int) -> void:
	if not is_server_mode or _trade_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var res: Dictionary = _trade_service.set_offer_item(sender_id, rec, instance_uid, quantity)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot offer item.")), true)
		return
	_push_trade_session(res["session"] as TradeService.TradeSession)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_set_gold(amount: int) -> void:
	if not is_server_mode or _trade_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var res: Dictionary = _trade_service.set_offer_gold(sender_id, rec, amount)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot set gold.")), true)
		return
	_push_trade_session(res["session"] as TradeService.TradeSession)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_toggle_lock() -> void:
	if not is_server_mode or _trade_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var res: Dictionary = _trade_service.toggle_lock(sender_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Lock failed.")), true)
		return
	_push_trade_session(res["session"] as TradeService.TradeSession)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_confirm() -> void:
	if not is_server_mode or _trade_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var session: TradeService.TradeSession = _trade_service.get_session_for_peer(sender_id)
	if session == null:
		return
	var rec_a: CharacterRecord = _peer_records.get(session.peer_a, null) as CharacterRecord
	var rec_b: CharacterRecord = _peer_records.get(session.peer_b, null) as CharacterRecord
	var res: Dictionary = _trade_service.confirm_trade(sender_id, rec_a, rec_b)
	if not bool(res.get("ok", false)):
		var msg: String = str(res.get("reason", "Trade validation failed."))
		_rpc_server_notice.rpc_id(session.peer_a, msg, true)
		_rpc_server_notice.rpc_id(session.peer_b, msg, true)
		if res.has("session"):
			_push_trade_session(res["session"] as TradeService.TradeSession)
		return

	if bool(res.get("completed", false)):
		var peer_a: int = int(res["peer_a"])
		var peer_b: int = int(res["peer_b"])
		_repository.save(rec_a)
		_repository.save(rec_b)
		_push_inventory_state(peer_a)
		_push_inventory_state(peer_b)
		_rpc_trade_closed.rpc_id(peer_a, "Trade complete!", true)
		_rpc_trade_closed.rpc_id(peer_b, "Trade complete!", true)
		_rpc_server_notice.rpc_id(peer_a, "Trade completed with P%d." % peer_b, false)
		_rpc_server_notice.rpc_id(peer_b, "Trade completed with P%d." % peer_a, false)
	else:
		_push_trade_session(res["session"] as TradeService.TradeSession)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trade_cancel() -> void:
	if not is_server_mode or _trade_service == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	_cancel_peer_trade(sender_id, "Trade cancelled by P%d." % sender_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_bank_deposit_item(instance_uid: int, target_bank_slot: int = -1) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_bank_access(sender_id, rec):
		return
	_cancel_peer_craft_with_notice(sender_id, "Crafting cancelled (banked item).")
	var res: Dictionary = InventoryService.deposit_to_bank(rec, instance_uid, target_bank_slot)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Deposit failed.")), true)
		return
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_sync_bank.rpc_id(sender_id, rec.export_bank_payload())
	var act: String = str(res.get("action", ""))
	if act == "swap":
		_rpc_server_notice.rpc_id(sender_id, "Swapped %s with Sanctuary Vault." % str(res["item_name"]), false)
	else:
		_rpc_server_notice.rpc_id(sender_id, "Deposited %s into Sanctuary Vault." % str(res["item_name"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_bank_withdraw_item(instance_uid: int, target_bag_slot: int = -1) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_bank_access(sender_id, rec):
		return
	var res: Dictionary = InventoryService.withdraw_from_bank(rec, instance_uid, target_bag_slot)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Withdraw failed.")), true)
		return
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_sync_bank.rpc_id(sender_id, rec.export_bank_payload())
	var act_w: String = str(res.get("action", ""))
	if act_w == "swap":
		_rpc_server_notice.rpc_id(sender_id, "Swapped %s from Sanctuary Vault." % str(res["item_name"]), false)
	else:
		_rpc_server_notice.rpc_id(sender_id, "Withdrew %s from Sanctuary Vault." % str(res["item_name"]), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_bank_deposit_gold(amount: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_bank_access(sender_id, rec):
		return
	var res: Dictionary = InventoryService.deposit_gold_to_bank(rec, amount)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Gold deposit failed.")), true)
		return
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_sync_bank.rpc_id(sender_id, rec.export_bank_payload())
	_rpc_server_notice.rpc_id(sender_id, "Deposited %dg into Sanctuary Vault." % int(res.get("amount", amount)), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_bank_withdraw_gold(amount: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null or not _validate_bank_access(sender_id, rec):
		return
	var res: Dictionary = InventoryService.withdraw_gold_from_bank(rec, amount)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Gold withdraw failed.")), true)
		return
	_repository.save(rec)
	_push_inventory_state(sender_id)
	_rpc_sync_bank.rpc_id(sender_id, rec.export_bank_payload())
	_rpc_server_notice.rpc_id(sender_id, "Withdrew %dg from Sanctuary Vault." % int(res.get("amount", amount)), false)


# --- Server -> Client Social, Inspect, Party, Trade, & Bank RPCs ---

@rpc("authority", "call_remote", "reliable")
func _rpc_receive_chat(channel: String, sender_peer_id: int, text: String) -> void:
	if not is_client_mode:
		return
	if channel == "local" and is_instance_valid(_client_world):
		_client_world.show_local_speech_bubble(sender_peer_id, text)
	chat_message_received.emit(channel, sender_peer_id, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_receive_inspect(payload: Dictionary) -> void:
	if not is_client_mode:
		return
	inspect_result_received.emit(payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_receive_party_invite(inviter_peer_id: int) -> void:
	if not is_client_mode:
		return
	party_invite_received.emit(inviter_peer_id)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_party_frames(leader_peer_id: int, members_data: Array) -> void:
	if not is_client_mode:
		return
	_local_party_leader_id = leader_peer_id
	party_frames_updated.emit(leader_peer_id, members_data)


@rpc("authority", "call_remote", "reliable")
func _rpc_receive_trade_request(requester_peer_id: int) -> void:
	if not is_client_mode:
		return
	trade_request_received.emit(requester_peer_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_trade_session(payload: Dictionary) -> void:
	if not is_client_mode:
		return
	trade_session_updated.emit(payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_trade_closed(reason: String, completed: bool) -> void:
	if not is_client_mode:
		return
	trade_closed.emit(reason, completed)


@rpc("authority", "call_remote", "reliable")
func _rpc_open_bank(bank_name: String, bank_payload: Dictionary) -> void:
	if not is_client_mode:
		return
	bank_opened.emit(bank_name, bank_payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_bank(bank_payload: Dictionary) -> void:
	if not is_client_mode:
		return
	bank_updated.emit(bank_payload)


# --- Slice 0.13: Authoritative Quest & Branching NPC Dialogue RPCs ---

func request_npc_dialogue(npc_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_npc_dialogue.rpc_id(1, npc_id)


func request_npc_service(npc_id: String, service_action: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_npc_service.rpc_id(1, npc_id, service_action)


func request_accept_quest(quest_id: String, npc_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_accept_quest.rpc_id(1, quest_id, npc_id)


func request_complete_quest(quest_id: String, npc_id: String, selected_choice_index: int = -1) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_complete_quest.rpc_id(1, quest_id, npc_id, selected_choice_index)


func request_abandon_quest(quest_id: String) -> void:
	if is_client_mode and multiplayer.multiplayer_peer != null:
		_rpc_request_abandon_quest.rpc_id(1, quest_id)


func _open_npc_dialogue_for_peer(peer_id: int, record: CharacterRecord, npc_id: String) -> void:
	var talk_updates: Array[Dictionary] = QuestService.advance_talk_objective(record, npc_id)
	var collect_changed: bool = QuestService.sync_collect_objectives(record)
	if not talk_updates.is_empty() or collect_changed:
		_repository.save(record)
		_push_quests_state(peer_id)
		for tu: Dictionary in talk_updates:
			var suffix: String = " (Ready!)" if bool(tu["just_ready"]) else ""
			_rpc_server_notice.rpc_id(peer_id, "%s: %d/%d%s" % [str(tu["obj_label"]), int(tu["count"]), int(tu["required"]), suffix], false)
	var dlg_payload: Dictionary = QuestService.build_npc_dialogue_payload(record, npc_id)
	_rpc_open_npc_dialogue.rpc_id(peer_id, dlg_payload)


func _handle_landmark_inspect(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	record: CharacterRecord,
	landmark: LoreLandmark
) -> void:
	var cfg: LoreLandmarkConfig = landmark.config if landmark.config != null else LandmarkRegistry.get_landmark(landmark.get_landmark_id())
	var res: Dictionary = PoiService.inspect_landmark(record, cfg)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(peer_id, str(res.get("reason", "Cannot inspect landmark.")), true)
		return

	var xp_gained: int = int(res.get("discovery_xp_awarded", 0))
	var leveled_up: bool = bool(res.get("leveled_up", false))
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(peer_id)

	if xp_gained > 0 or not bool(res.get("already_discovered", true)):
		_repository.save(record)
		_rpc_sync_discovered_landmarks.rpc_id(peer_id, record.discovered_landmarks)
		if leveled_up and cstate != null:
			cstate.update_level(record.level, true)
			_rpc_sync_player_meta.rpc_id(peer_id, record.level, record.class_id)
			_push_talents_state(peer_id)
			if inst != null and inst.combat_runtime != null:
				inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % record.level, player.global_position + Vector2(0.0, -78.0), Color(1.0, 0.92, 0.28, 1.0))
		if xp_gained > 0 and inst != null and inst.combat_runtime != null:
			inst.combat_runtime.queue_floating_text("DISCOVERED! +%d XP" % xp_gained, player.global_position + Vector2(0.0, -58.0), Color(0.56, 0.92, 1.0, 1.0))
		_rpc_quest_event.rpc_id(peer_id, "discovery", str(res.get("title", "")), xp_gained, 0)
		_rpc_server_notice.rpc_id(peer_id, "Discovered: %s (+%d XP)" % [str(res.get("title", "")), xp_gained], false)

	_rpc_open_npc_dialogue.rpc_id(peer_id, res)


func _handle_explorer_cache_open(
	peer_id: int,
	player: PlayerController,
	cstate: PlayerCombatState,
	record: CharacterRecord,
	cache: ExplorerCache
) -> void:
	if _reject_if_in_trade(peer_id):
		return
	var cds: Dictionary = _peer_cache_cooldowns.get(peer_id, {}) as Dictionary
	var rem_cd: float = float(cds.get(cache.cache_uid, 0.0))
	var res: Dictionary = PoiService.open_explorer_cache(record, cache.config, cstate.is_in_combat(), rem_cd)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(peer_id, str(res.get("reason", "Cannot open cache.")), true)
		return

	if not _peer_cache_cooldowns.has(peer_id):
		_peer_cache_cooldowns[peer_id] = {}
	(_peer_cache_cooldowns[peer_id] as Dictionary)[cache.cache_uid] = float(res["cooldown_sec"])

	_repository.save(record)
	_push_inventory_state(peer_id, true)
	_rpc_sync_cache_cooldowns.rpc_id(peer_id, (_peer_cache_cooldowns[peer_id] as Dictionary).duplicate())

	var gold_gained: int = int(res.get("gold_gained", 0))
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(peer_id)
	if inst != null and inst.combat_runtime != null and gold_gained > 0:
		inst.combat_runtime.queue_floating_text("+%dg" % gold_gained, player.global_position + Vector2(0.0, -56.0), Color(1.0, 0.88, 0.30, 1.0))

	_rpc_quest_event.rpc_id(peer_id, "cache", str(res.get("cache_name", "Cache")), 0, gold_gained)

	var loot_parts: Array[String] = ["Opened %s:" % str(res.get("cache_name", "Explorer Cache"))]
	if gold_gained > 0:
		loot_parts.append("+%dg" % gold_gained)
	for it_val: Variant in (res.get("items", []) as Array):
		var it: Dictionary = it_val as Dictionary
		loot_parts.append("%s x%d" % [str(it["name"]), int(it["qty"])])
	_rpc_server_notice.rpc_id(peer_id, " | ".join(loot_parts), false)


func _validate_npc_proximity(peer_id: int, record: CharacterRecord, npc_id: String) -> bool:
	if record == null or record.is_ghost:
		_rpc_server_notice.rpc_id(peer_id, "You are a Ghost! Reclaim your corpse before speaking to NPCs.", true)
		return false
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(peer_id)
	var player: PlayerController = _zone_manager.get_player(peer_id)
	if floor_node == null or player == null or not floor_node.is_near_npc_id(player.global_position, npc_id, 36.0):
		_rpc_server_notice.rpc_id(peer_id, "Move closer to %s." % DialogueRegistry.get_npc_display_name(npc_id), true)
		return false
	return true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_npc_dialogue(npc_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if not _validate_npc_proximity(sender_id, rec, npc_id):
		return
	_open_npc_dialogue_for_peer(sender_id, rec, npc_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_npc_service(npc_id: String, service_action: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if not _validate_npc_proximity(sender_id, rec, npc_id):
		return
	var floor_node: FloorBase = _zone_manager.get_peer_floor_node(sender_id)
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if floor_node == null or player == null:
		return
	if service_action == "OPEN_VENDOR":
		var vendor: VendorNpc = floor_node.find_vendor_at(player.global_position)
		if vendor != null and vendor.get_npc_id() == npc_id:
			var repair_cost: int = InventoryService.compute_repair_all_cost(rec)
			var catalog_arr: Array = []
			for cid: String in vendor.catalog_item_ids:
				catalog_arr.append(cid)
			_rpc_open_vendor.rpc_id(sender_id, vendor.display_name, catalog_arr, repair_cost)
		else:
			_rpc_server_notice.rpc_id(sender_id, "Move closer to the Quartermaster.", true)
	elif service_action == "OPEN_BANK":
		var bank: BankNpc = floor_node.find_bank_at(player.global_position)
		if bank != null and bank.get_npc_id() == npc_id:
			_rpc_open_bank.rpc_id(sender_id, bank.display_name, rec.export_bank_payload())
		else:
			_rpc_server_notice.rpc_id(sender_id, "Move closer to the Vault Keeper.", true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_accept_quest(quest_id: String, npc_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if not _validate_npc_proximity(sender_id, rec, npc_id):
		return
	var q_check: QuestConfig = QuestRegistry.get_quest(quest_id)
	if q_check != null and not q_check.accept_grant_items.is_empty() and _reject_if_in_trade(sender_id):
		return
	var res: Dictionary = QuestService.accept_quest(rec, quest_id, npc_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot accept quest.")), true)
		return
	var granted_accept: Array = res.get("granted_accept_items", []) as Array
	_repository.save(rec)
	if not granted_accept.is_empty():
		_push_inventory_state(sender_id, false)
	_push_quests_state(sender_id)
	_rpc_quest_event.rpc_id(sender_id, "accepted", str(res["title"]), 0, 0)
	var acc_notice: String = "Quest Accepted: %s" % str(res["title"])
	if not granted_accept.is_empty():
		var g_labels: Array[String] = []
		for g_val: Variant in granted_accept:
			var gd: Dictionary = g_val as Dictionary
			var gq: int = int(gd.get("qty", 1))
			var gn: String = str(gd.get("name", ""))
			g_labels.append("%dx %s" % [gq, gn] if gq > 1 else gn)
		acc_notice += "  |  Received %s!" % ", ".join(g_labels)
	_rpc_server_notice.rpc_id(sender_id, acc_notice, false)
	# Refresh open dialogue panel with updated quest state cleanly.
	_rpc_open_npc_dialogue.rpc_id(sender_id, QuestService.build_npc_dialogue_payload(rec, npc_id))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_complete_quest(quest_id: String, npc_id: String, selected_choice_index: int) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if _reject_if_in_trade(sender_id):
		return
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	var cstate: PlayerCombatState = _peer_combat_states.get(sender_id, null) as PlayerCombatState
	var player: PlayerController = _zone_manager.get_player(sender_id)
	if not _validate_npc_proximity(sender_id, rec, npc_id):
		return
	var res: Dictionary = QuestService.complete_quest(rec, quest_id, npc_id, selected_choice_index)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot complete quest.")), true)
		return

	var xp_gained: int = int(res.get("xp_gained", 0))
	var gold_gained: int = int(res.get("gold_gained", 0))
	var leveled_up: bool = bool(res.get("leveled_up", false))
	var inst: ZoneInstanceManager.ZoneInstance = _zone_manager.get_peer_instance(sender_id)

	if leveled_up and cstate != null:
		cstate.update_level(rec.level, true)
		_rpc_sync_player_meta.rpc_id(sender_id, rec.level, rec.class_id)
		_push_talents_state(sender_id)
		if player != null and inst != null and inst.combat_runtime != null:
			inst.combat_runtime.queue_floating_text("LEVEL UP! Lv %d" % rec.level, player.global_position + Vector2(0.0, -76.0), Color(1.0, 0.92, 0.28, 1.0))

	if player != null and inst != null and inst.combat_runtime != null:
		if xp_gained > 0:
			inst.combat_runtime.queue_floating_text("+%d XP" % xp_gained, player.global_position + Vector2(0.0, -54.0), Color(0.68, 0.54, 1.0, 1.0))
		if gold_gained > 0:
			inst.combat_runtime.queue_floating_text("+%dg" % gold_gained, player.global_position + Vector2(0.0, -40.0), Color(1.0, 0.85, 0.25, 1.0))

	_repository.save(rec)
	_push_inventory_state(sender_id, false)
	var prof_xp_gained: Array = res.get("prof_xp_gained", []) as Array
	if not prof_xp_gained.is_empty():
		_push_professions_state(sender_id)
	_push_quests_state(sender_id)
	_rpc_quest_event.rpc_id(sender_id, "completed", str(res["title"]), xp_gained, gold_gained)

	var parts: Array[String] = ["Quest Completed: %s" % str(res["title"])]
	if xp_gained > 0:
		parts.append("+%d XP" % xp_gained)
	if gold_gained > 0:
		parts.append("+%dg" % gold_gained)
	for px_val: Variant in prof_xp_gained:
		var pd: Dictionary = px_val as Dictionary
		parts.append("+%d %s XP" % [int(pd["xp"]), ProfessionService.get_profession_display_name(str(pd["prof_id"]))])
	_rpc_server_notice.rpc_id(sender_id, " | ".join(parts), false)
	_rpc_open_npc_dialogue.rpc_id(sender_id, QuestService.build_npc_dialogue_payload(rec, npc_id))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_abandon_quest(quest_id: String) -> void:
	if not is_server_mode:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var rec: CharacterRecord = _peer_records.get(sender_id, null) as CharacterRecord
	if rec == null:
		return
	var res: Dictionary = QuestService.abandon_quest(rec, quest_id)
	if not bool(res.get("ok", false)):
		_rpc_server_notice.rpc_id(sender_id, str(res.get("reason", "Cannot abandon quest.")), true)
		return
	_repository.save(rec)
	_push_quests_state(sender_id)
	_rpc_server_notice.rpc_id(sender_id, "Abandoned Quest: %s" % str(res["title"]), false)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_quests(payload: Dictionary) -> void:
	if not is_client_mode:
		return
	if is_instance_valid(_client_world):
		_client_world.set_npc_quest_markers(payload.get("npc_markers", {}) as Dictionary)
	local_quests_updated.emit(payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_open_npc_dialogue(payload: Dictionary) -> void:
	if not is_client_mode:
		return
	npc_dialogue_opened.emit(payload)


@rpc("authority", "call_remote", "reliable")
func _rpc_quest_event(event_type: String, quest_title: String, xp_gained: int, gold_gained: int) -> void:
	if not is_client_mode:
		return
	quest_event_received.emit(event_type, quest_title, xp_gained, gold_gained)
