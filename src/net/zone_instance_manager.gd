class_name ZoneInstanceManager
extends Node
## Server-side multi-zone physics manager.
## Runs every active (floor_id, layer_id) inside an isolated SubViewport (world_2d = World2D.new(),
## UPDATE_DISABLED) so floors, combat wing layers, and future 3-player dungeons never cross-collide.

class ZoneInstance extends RefCounted:
	var key: String = ""
	var viewport: SubViewport = null
	var floor_node: FloorBase = null
	var floor_id: String = ""
	var layer_id: String = ""
	var peers: Array[int] = []
	var combat_runtime: CombatZoneRuntime = null

const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/player/player.tscn")
const FLOOR_CONFIG_PATHS: Array[String] = [
	"res://data/floors/floor_01_config.tres",
	"res://data/floors/floor_02_config.tres",
	"res://data/floors/floor_03_config.tres",
	"res://data/floors/floor_04_config.tres",
	"res://data/floors/dungeon_sunken_den_config.tres",
]

## floor_id -> FloorConfig
var _floor_configs: Dictionary = {}
## floor_id -> PackedScene
var _floor_scenes: Dictionary = {}
## instance_key ("floor_id::layer_id") -> ZoneInstance
var _instances: Dictionary = {}
## peer_id -> instance_key
var _peer_instance_key: Dictionary = {}
## peer_id -> PlayerController
var _peer_players: Dictionary = {}
var _next_dungeon_inst_id: int = 1


func _ready() -> void:
	_load_floor_configs()


func _load_floor_configs() -> void:
	_floor_configs.clear()
	_floor_scenes.clear()
	for path: String in FLOOR_CONFIG_PATHS:
		var res: Resource = load(path)
		if res is FloorConfig:
			var cfg: FloorConfig = res as FloorConfig
			_floor_configs[cfg.floor_id] = cfg
			var scene: Resource = load(cfg.scene_path)
			if scene is PackedScene:
				_floor_scenes[cfg.floor_id] = scene as PackedScene


static func make_instance_key(floor_id: String, layer_id: String) -> String:
	return "%s::%s" % [floor_id, layer_id]


func get_floor_config(floor_id: String) -> FloorConfig:
	if _floor_configs.has(floor_id):
		return _floor_configs[floor_id] as FloorConfig
	return null


func get_floor_spawn_position(floor_id: String, spawn_id: String) -> Vector2:
	var hub_inst: ZoneInstance = ensure_instance(floor_id, "hub")
	if hub_inst == null or hub_inst.floor_node == null:
		return Vector2.ZERO
	return hub_inst.floor_node.get_spawn_position(spawn_id)


func ensure_instance(floor_id: String, layer_id: String) -> ZoneInstance:
	var key: String = make_instance_key(floor_id, layer_id)
	if _instances.has(key):
		return _instances[key] as ZoneInstance

	if not _floor_scenes.has(floor_id):
		push_error("ZoneInstanceManager: Unknown floor_id '%s'" % floor_id)
		return null

	var viewport: SubViewport = SubViewport.new()
	viewport.name = "Zone_%s_%s" % [floor_id, layer_id]
	viewport.world_2d = World2D.new()
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.size = Vector2i(2, 2)
	add_child(viewport)

	var packed: PackedScene = _floor_scenes[floor_id] as PackedScene
	var floor_node: FloorBase = packed.instantiate() as FloorBase
	viewport.add_child(floor_node)

	var cfg: FloorConfig = get_floor_config(floor_id)
	var is_dungeon_floor: bool = cfg != null and cfg.is_dungeon

	var entry: ZoneInstance = ZoneInstance.new()
	entry.key = key
	entry.viewport = viewport
	entry.floor_node = floor_node
	entry.floor_id = floor_id
	entry.layer_id = layer_id
	entry.combat_runtime = CombatZoneRuntime.new()
	entry.combat_runtime.setup(floor_node, layer_id, is_dungeon_floor)
	_instances[key] = entry
	return entry


func spawn_peer(peer_id: int, floor_id: String, layer_id: String, spawn_id: String = "center") -> PlayerController:
	if _peer_players.has(peer_id):
		remove_peer(peer_id)

	var inst: ZoneInstance = ensure_instance(floor_id, layer_id)
	if inst == null:
		return null

	var player: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player_%d" % peer_id
	player.peer_id = peer_id
	player.use_local_input = false
	inst.floor_node.get_entities_container().add_child(player)

	var spawn_pos: Vector2 = inst.floor_node.get_spawn_position(spawn_id)
	player.reset_for_zone_transfer(spawn_pos)

	inst.peers.append(peer_id)
	_peer_instance_key[peer_id] = inst.key
	_peer_players[peer_id] = player
	return player


func remove_peer(peer_id: int) -> void:
	if _peer_instance_key.has(peer_id):
		var old_key: String = str(_peer_instance_key[peer_id])
		_peer_instance_key.erase(peer_id)
		if _instances.has(old_key):
			var inst: ZoneInstance = _instances[old_key] as ZoneInstance
			inst.peers.erase(peer_id)
			if inst.combat_runtime != null:
				inst.combat_runtime.remove_traps_for_peer(peer_id)
			_cleanup_instance_if_empty(old_key)

	if _peer_players.has(peer_id):
		var player: PlayerController = _peer_players[peer_id] as PlayerController
		_peer_players.erase(peer_id)
		if is_instance_valid(player):
			player.queue_free()


func get_player(peer_id: int) -> PlayerController:
	if _peer_players.has(peer_id):
		return _peer_players[peer_id] as PlayerController
	return null


func get_peer_instance_key(peer_id: int) -> String:
	if _peer_instance_key.has(peer_id):
		return str(_peer_instance_key[peer_id])
	return ""


func get_peer_floor_id(peer_id: int) -> String:
	var key: String = get_peer_instance_key(peer_id)
	if _instances.has(key):
		return (_instances[key] as ZoneInstance).floor_id
	return ""


func get_peer_layer_id(peer_id: int) -> String:
	var key: String = get_peer_instance_key(peer_id)
	if _instances.has(key):
		return (_instances[key] as ZoneInstance).layer_id
	return ""


func get_peer_instance(peer_id: int) -> ZoneInstance:
	var key: String = get_peer_instance_key(peer_id)
	if _instances.has(key):
		return _instances[key] as ZoneInstance
	return null


func get_peer_floor_node(peer_id: int) -> FloorBase:
	var key: String = get_peer_instance_key(peer_id)
	if _instances.has(key):
		return (_instances[key] as ZoneInstance).floor_node
	return null


func get_all_instances() -> Array[ZoneInstance]:
	var result: Array[ZoneInstance] = []
	for key_val: Variant in _instances.keys():
		result.append(_instances[key_val] as ZoneInstance)
	return result


## Allocates a wing layer on `floor_id`, prioritizing any wing already occupied by a party member.
func allocate_wing_layer(peer_id: int, floor_id: String, party_members: Array[int]) -> String:
	# 1. Party sync priority: always join a party member's existing combat wing on this floor.
	for member_id: int in party_members:
		if member_id == peer_id:
			continue
		if get_peer_floor_id(member_id) == floor_id:
			var member_layer: String = get_peer_layer_id(member_id)
			if member_layer.begins_with("wing_"):
				return member_layer

	# 2. Otherwise pick the lowest wing_N below max_players_per_wing.
	var cfg: FloorConfig = get_floor_config(floor_id)
	var cap: int = cfg.max_players_per_wing if cfg != null else 1
	cap = maxi(1, cap)

	var idx: int = 0
	while idx < 1000:
		var candidate_layer: String = "wing_%d" % idx
		var candidate_key: String = make_instance_key(floor_id, candidate_layer)
		if not _instances.has(candidate_key):
			return candidate_layer
		var inst: ZoneInstance = _instances[candidate_key] as ZoneInstance
		if inst.peers.size() < cap:
			return candidate_layer
		idx += 1

	return "wing_0"


## Allocates a 3-player dungeon instance: routes all members of the same party into the same
## SubViewport (up to max_players_per_instance); solo players get a private inst_<N>.
func allocate_dungeon_layer(peer_id: int, dungeon_floor_id: String, party_members: Array[int]) -> Dictionary:
	var cfg: FloorConfig = get_floor_config(dungeon_floor_id)
	var cap: int = cfg.max_players_per_instance if cfg != null else 3

	for member_id: int in party_members:
		if member_id == peer_id:
			continue
		if get_peer_floor_id(member_id) == dungeon_floor_id:
			var member_inst: ZoneInstance = get_peer_instance(member_id)
			if member_inst != null and member_inst.layer_id.begins_with("inst_"):
				if member_inst.peers.size() >= cap:
					return {"ok": false, "reason": "Dungeon instance is full (max %d players)." % cap}
				return {"ok": true, "layer_id": member_inst.layer_id}

	var layer_id: String = "inst_%d" % _next_dungeon_inst_id
	_next_dungeon_inst_id += 1
	return {"ok": true, "layer_id": layer_id}


## Pure bounded X-interval hysteresis check (±phase_hysteresis_px around [hub_min_x, hub_max_x])
## for Central Hub <-> West/East Wing phasing (Slice 0.14b).
## Guardrail: bypassed cleanly whenever floor_config.is_dungeon == true or has_hub_phasing == false.
func check_phase_hysteresis(peer_id: int, party_members: Array[int]) -> Dictionary:
	var player: PlayerController = get_player(peer_id)
	if player == null:
		return {}

	var floor_id: String = get_peer_floor_id(peer_id)
	var current_layer: String = get_peer_layer_id(peer_id)
	var cfg: FloorConfig = get_floor_config(floor_id)
	if cfg == null or cfg.is_dungeon or not cfg.has_hub_phasing:
		return {}

	var x_pos: float = player.global_position.x
	var h: float = cfg.phase_hysteresis_px
	if current_layer == "hub" and (x_pos > cfg.hub_max_x + h or x_pos < cfg.hub_min_x - h):
		var target_wing: String = allocate_wing_layer(peer_id, floor_id, party_members)
		return transfer_peer_seamless(peer_id, target_wing)

	if current_layer.begins_with("wing_") and x_pos >= cfg.hub_min_x + h and x_pos <= cfg.hub_max_x - h:
		return transfer_peer_seamless(peer_id, "hub")

	return {}


## If a peer just joined a party while already inside a wing, sync them into their party's wing on the same floor.
func sync_peer_to_party_wing(peer_id: int, party_members: Array[int]) -> Dictionary:
	var floor_id: String = get_peer_floor_id(peer_id)
	var current_layer: String = get_peer_layer_id(peer_id)
	if not current_layer.begins_with("wing_"):
		return {}

	for member_id: int in party_members:
		if member_id == peer_id:
			continue
		if get_peer_floor_id(member_id) == floor_id:
			var member_layer: String = get_peer_layer_id(member_id)
			if member_layer.begins_with("wing_") and member_layer != current_layer:
				return transfer_peer_seamless(peer_id, member_layer)
	return {}


## Reparents a PlayerController seamlessly between layers on the same floor, preserving position & velocity.
func transfer_peer_seamless(peer_id: int, target_layer_id: String) -> Dictionary:
	var player: PlayerController = get_player(peer_id)
	if player == null:
		return {}

	var old_key: String = get_peer_instance_key(peer_id)
	if not _instances.has(old_key):
		return {}

	var old_inst: ZoneInstance = _instances[old_key] as ZoneInstance
	var floor_id: String = old_inst.floor_id
	var old_layer: String = old_inst.layer_id
	if old_layer == target_layer_id:
		return {}

	var new_inst: ZoneInstance = ensure_instance(floor_id, target_layer_id)
	if new_inst == null:
		return {}

	var saved_pos: Vector2 = player.global_position
	var saved_vel: Vector2 = player.velocity

	var old_parent: Node = player.get_parent()
	if old_parent != null:
		old_parent.remove_child(player)

	new_inst.floor_node.get_entities_container().add_child(player)
	player.global_position = saved_pos
	player.velocity = saved_vel
	player.on_reparented_layer()

	old_inst.peers.erase(peer_id)
	if old_inst.combat_runtime != null:
		old_inst.combat_runtime.remove_traps_for_peer(peer_id)
	new_inst.peers.append(peer_id)

	_peer_instance_key[peer_id] = new_inst.key
	_cleanup_instance_if_empty(old_key)

	return {
		"floor_id": floor_id,
		"old_layer": old_layer,
		"new_layer": target_layer_id,
		"new_key": new_inst.key,
	}


## Moves a PlayerController to a new discrete floor/dungeon layer at the requested spawn marker.
func transfer_peer_to_floor(
	peer_id: int,
	target_floor_id: String,
	target_spawn_id: String = "center",
	target_layer_id: String = "hub"
) -> Dictionary:
	var player: PlayerController = get_player(peer_id)
	if player == null:
		return {}

	var new_inst: ZoneInstance = ensure_instance(target_floor_id, target_layer_id)
	if new_inst == null:
		return {}

	var old_key: String = get_peer_instance_key(peer_id)
	if _instances.has(old_key):
		var old_inst: ZoneInstance = _instances[old_key] as ZoneInstance
		old_inst.peers.erase(peer_id)
		if old_inst.combat_runtime != null:
			old_inst.combat_runtime.remove_traps_for_peer(peer_id)

	var old_parent: Node = player.get_parent()
	if old_parent != null:
		old_parent.remove_child(player)

	new_inst.floor_node.get_entities_container().add_child(player)

	var spawn_pos: Vector2 = new_inst.floor_node.get_spawn_position(target_spawn_id)
	player.reset_for_zone_transfer(spawn_pos)

	new_inst.peers.append(peer_id)
	_peer_instance_key[peer_id] = new_inst.key
	_cleanup_instance_if_empty(old_key)

	return {
		"floor_id": target_floor_id,
		"layer_id": target_layer_id,
		"spawn_pos": spawn_pos,
		"new_key": new_inst.key,
	}


## Respawns a peer at a spawn marker inside their CURRENT isolated SubViewport (used for Dungeon Ghost death).
func respawn_peer_in_same_instance(peer_id: int, spawn_id: String = "center") -> Dictionary:
	var player: PlayerController = get_player(peer_id)
	var inst: ZoneInstance = get_peer_instance(peer_id)
	if player == null or inst == null:
		return {}

	var spawn_pos: Vector2 = inst.floor_node.get_spawn_position(spawn_id)
	player.reset_for_zone_transfer(spawn_pos)
	return {
		"floor_id": inst.floor_id,
		"layer_id": inst.layer_id,
		"spawn_pos": spawn_pos,
		"new_key": inst.key,
	}


func _cleanup_instance_if_empty(instance_key: String) -> void:
	if not _instances.has(instance_key):
		return
	var inst: ZoneInstance = _instances[instance_key] as ZoneInstance
	# Keep shared hubs alive once initialized; recycle dynamic wing & dungeon instances when empty.
	if (inst.layer_id.begins_with("wing_") or inst.layer_id.begins_with("inst_")) and inst.peers.is_empty():
		_instances.erase(instance_key)
		if is_instance_valid(inst.viewport):
			inst.viewport.queue_free()


func get_status_summary() -> String:
	var lines: Array[String] = []
	lines.append("Active Isolated Zone Instances (%d):" % _instances.size())
	var keys: Array = _instances.keys()
	keys.sort()
	for key_val: Variant in keys:
		var inst: ZoneInstance = _instances[key_val] as ZoneInstance
		var alive_mobs: int = 0
		if inst.combat_runtime != null:
			for enemy: EnemyController in inst.combat_runtime.enemies:
				if is_instance_valid(enemy) and enemy.is_alive():
					alive_mobs += 1
		lines.append("  • %s  | Peers (%d): %s  | Mobs: %d" % [inst.key, inst.peers.size(), str(inst.peers), alive_mobs])
	return "\n".join(lines)
