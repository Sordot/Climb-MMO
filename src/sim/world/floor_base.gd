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


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and _visual_markers != null:
		_visual_markers.visible = false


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
	var result: Array[ZonePortal] = []
	if _portals_container == null:
		return result
	for child: Node in _portals_container.get_children():
		if child is ZonePortal:
			result.append(child as ZonePortal)
	return result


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
	var result: Array[ClimbableLadder] = []
	if _props_container == null:
		return result
	for child: Node in _props_container.get_children():
		if child is ClimbableLadder:
			result.append(child as ClimbableLadder)
	return result


func get_mob_spawn_markers() -> Array[MobSpawnMarker]:
	var result: Array[MobSpawnMarker] = []
	if _mob_spawns_container == null:
		return result
	for child: Node in _mob_spawns_container.get_children():
		if child is MobSpawnMarker:
			result.append(child as MobSpawnMarker)
	return result


func get_vendors() -> Array[VendorNpc]:
	var result: Array[VendorNpc] = []
	if _npcs_container == null:
		return result
	for child: Node in _npcs_container.get_children():
		if child is VendorNpc:
			result.append(child as VendorNpc)
	return result


func find_vendor_at(feet_pos: Vector2) -> VendorNpc:
	for vendor: VendorNpc in get_vendors():
		if vendor.is_position_in_range(feet_pos):
			return vendor
	return null


func get_banks() -> Array[BankNpc]:
	var result: Array[BankNpc] = []
	if _npcs_container == null:
		return result
	for child: Node in _npcs_container.get_children():
		if child is BankNpc:
			result.append(child as BankNpc)
	return result


func find_bank_at(feet_pos: Vector2) -> BankNpc:
	for bank: BankNpc in get_banks():
		if bank.is_position_in_range(feet_pos):
			return bank
	return null


func get_gathering_nodes() -> Array[GatheringNode]:
	var result: Array[GatheringNode] = []
	if _nodes_container == null:
		return result
	for child: Node in _nodes_container.get_children():
		if child is GatheringNode:
			result.append(child as GatheringNode)
	return result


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
