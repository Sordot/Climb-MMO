@tool
class_name FloorBase
extends Node2D
## Base class for discrete Phase 0 floor scenes (Floor 1, Floor 2, and future mini-dungeon).
## Provides deterministic spawn lookup, ZonePortal queries, ladder/mob-spawn discovery,
## horizontal movement/blink bounds, and an Entities container shared on client and server.

@export var min_bound_x: float = -528.0
@export var max_bound_x: float = 1192.0
@export var arena_barrier_x: float = 1216.0

@onready var _spawn_points: Node2D = $SpawnPoints
@onready var _portals_container: Node2D = $Portals
@onready var _entities_container: Node2D = $Entities
@onready var _props_container: Node2D = get_node_or_null("Props") as Node2D
@onready var _mob_spawns_container: Node2D = get_node_or_null("MobSpawns") as Node2D
@onready var _npcs_container: Node2D = get_node_or_null("Npcs") as Node2D
@onready var _nodes_container: Node2D = get_node_or_null("GatheringNodes") as Node2D
@onready var _visual_markers: Node2D = get_node_or_null("VisualMarkers") as Node2D
@onready var _solid_tilemap: TileMapLayer = get_node_or_null("SolidTerrainLayer") as TileMapLayer
@onready var _one_way_tilemap: TileMapLayer = get_node_or_null("OneWayPlatformsLayer") as TileMapLayer


var _portals_cache: Array[ZonePortal] = []
var _ladders_cache: Array[ClimbableLadder] = []
var _mob_spawns_cache: Array[MobSpawnMarker] = []
var _vendors_cache: Array[VendorNpc] = []
var _banks_cache: Array[BankNpc] = []
var _quest_npcs_cache: Array[QuestNpc] = []
var _gathering_nodes_cache: Array[GatheringNode] = []
var _caches_built: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and _visual_markers != null:
		_visual_markers.visible = false
	rebuild_static_caches()


func rebuild_static_caches() -> void:
	_portals_cache.clear()
	if _portals_container != null:
		for child: Node in _portals_container.get_children():
			if child is ZonePortal:
				_portals_cache.append(child as ZonePortal)

	_ladders_cache.clear()
	if _props_container != null:
		for child: Node in _props_container.get_children():
			if child is ClimbableLadder:
				_ladders_cache.append(child as ClimbableLadder)

	_mob_spawns_cache.clear()
	if _mob_spawns_container != null:
		for child: Node in _mob_spawns_container.get_children():
			if child is MobSpawnMarker:
				_mob_spawns_cache.append(child as MobSpawnMarker)

	_vendors_cache.clear()
	_banks_cache.clear()
	_quest_npcs_cache.clear()
	if _npcs_container != null:
		for child: Node in _npcs_container.get_children():
			if child is VendorNpc:
				_vendors_cache.append(child as VendorNpc)
			elif child is BankNpc:
				_banks_cache.append(child as BankNpc)
			elif child is QuestNpc:
				_quest_npcs_cache.append(child as QuestNpc)

	_gathering_nodes_cache.clear()
	if _nodes_container != null:
		for child: Node in _nodes_container.get_children():
			if child is GatheringNode:
				_gathering_nodes_cache.append(child as GatheringNode)

	_caches_built = true


func get_horizontal_bounds() -> Vector2:
	return Vector2(min_bound_x, max_bound_x)


func get_spawn_position(spawn_id: String = "center") -> Vector2:
	if _spawn_points != null:
		var marker: Node = _spawn_points.get_node_or_null(spawn_id)
		if marker is Marker2D:
			return (marker as Marker2D).global_position
		for child: Node in _spawn_points.get_children():
			if child is Marker2D:
				return (child as Marker2D).global_position
	return Vector2.ZERO


func get_portals() -> Array[ZonePortal]:
	if not _caches_built:
		rebuild_static_caches()
	return _portals_cache


func find_portal_at(feet_pos: Vector2) -> ZonePortal:
	for portal: ZonePortal in get_portals():
		if portal.visible and portal.is_position_in_range(feet_pos):
			return portal
	return null


func set_arena_sealed(_sealed: bool) -> void:
	pass


func set_boss_defeated(_defeated: bool) -> void:
	pass


func get_ladders() -> Array[ClimbableLadder]:
	if not _caches_built:
		rebuild_static_caches()
	return _ladders_cache


func get_mob_spawn_markers() -> Array[MobSpawnMarker]:
	if not _caches_built:
		rebuild_static_caches()
	return _mob_spawns_cache


func get_vendors() -> Array[VendorNpc]:
	if not _caches_built:
		rebuild_static_caches()
	return _vendors_cache


func find_vendor_at(feet_pos: Vector2) -> VendorNpc:
	for vendor: VendorNpc in get_vendors():
		if vendor.is_position_in_range(feet_pos):
			return vendor
	return null


func get_banks() -> Array[BankNpc]:
	if not _caches_built:
		rebuild_static_caches()
	return _banks_cache


func find_bank_at(feet_pos: Vector2) -> BankNpc:
	for bank: BankNpc in get_banks():
		if bank.is_position_in_range(feet_pos):
			return bank
	return null


func get_quest_npcs() -> Array[QuestNpc]:
	if not _caches_built:
		rebuild_static_caches()
	return _quest_npcs_cache


func find_quest_npc_at(feet_pos: Vector2) -> QuestNpc:
	for qnpc: QuestNpc in get_quest_npcs():
		if qnpc.is_position_in_range(feet_pos):
			return qnpc
	return null


## Finds the closest Hub NPC (QuestNpc, VendorNpc, or BankNpc) within interact range.
## Returns {"npc_id": String, "node": Node2D} or empty Dictionary.
func find_nearest_npc_at(feet_pos: Vector2) -> Dictionary:
	var best_node: Node2D = null
	var best_id: String = ""
	var best_dist: float = INF
	for qnpc: QuestNpc in get_quest_npcs():
		if qnpc.is_position_in_range(feet_pos):
			var d: float = absf(feet_pos.x - qnpc.global_position.x)
			if d < best_dist:
				best_dist = d
				best_node = qnpc
				best_id = qnpc.get_npc_id()
	for vendor: VendorNpc in get_vendors():
		if vendor.is_position_in_range(feet_pos):
			var d: float = absf(feet_pos.x - vendor.global_position.x)
			if d < best_dist:
				best_dist = d
				best_node = vendor
				best_id = vendor.get_npc_id()
	for bank: BankNpc in get_banks():
		if bank.is_position_in_range(feet_pos):
			var d: float = absf(feet_pos.x - bank.global_position.x)
			if d < best_dist:
				best_dist = d
				best_node = bank
				best_id = bank.get_npc_id()
	if best_node == null:
		return {}
	return {"npc_id": best_id, "node": best_node}


## Returns true if the player is standing in interact range of the specific `npc_id`.
func is_near_npc_id(feet_pos: Vector2, npc_id: String, extra_radius: float = 0.0) -> bool:
	if npc_id.is_empty():
		return false
	for qnpc: QuestNpc in get_quest_npcs():
		if qnpc.get_npc_id() == npc_id:
			return absf(feet_pos.x - qnpc.global_position.x) <= (qnpc.interact_radius + extra_radius) and absf(feet_pos.y - qnpc.global_position.y) <= 56.0
	for vendor: VendorNpc in get_vendors():
		if vendor.get_npc_id() == npc_id:
			return absf(feet_pos.x - vendor.global_position.x) <= (vendor.interact_radius + extra_radius) and absf(feet_pos.y - vendor.global_position.y) <= 56.0
	for bank: BankNpc in get_banks():
		if bank.get_npc_id() == npc_id:
			return absf(feet_pos.x - bank.global_position.x) <= (bank.interact_radius + extra_radius) and absf(feet_pos.y - bank.global_position.y) <= 56.0
	return false


func get_gathering_nodes() -> Array[GatheringNode]:
	if not _caches_built:
		rebuild_static_caches()
	return _gathering_nodes_cache


func find_gathering_node_at(feet_pos: Vector2) -> GatheringNode:
	for node: GatheringNode in get_gathering_nodes():
		if node.is_position_in_range(feet_pos):
			return node
	return null


func get_solid_tilemap() -> TileMapLayer:
	return _solid_tilemap


func get_one_way_tilemap() -> TileMapLayer:
	return _one_way_tilemap


func get_entities_container() -> Node2D:
	if _entities_container != null:
		return _entities_container
	return self
