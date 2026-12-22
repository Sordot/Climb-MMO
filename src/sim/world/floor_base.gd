@tool
class_name FloorBase
extends Node2D
## Base class for discrete Phase 0 floor scenes (Floor 1, Floor 2, and future mini-dungeon).
## Provides deterministic spawn lookup, ZonePortal queries, ladder/mob-spawn discovery,
## horizontal movement/blink bounds, and an Entities container shared on client and server.

@export var min_bound_x: float = -528.0
@export var max_bound_x: float = 1192.0
@export var has_central_hub: bool = false
@export var hub_min_x: float = -576.0
@export var hub_max_x: float = 0.0
@export var arena_barrier_x: float = 1216.0

@onready var _spawn_points: Node2D = $SpawnPoints
@onready var _portals_container: Node2D = $Portals
@onready var _entities_container: Node2D = $Entities
@onready var _props_container: Node2D = get_node_or_null("Props") as Node2D
@onready var _mob_spawns_container: Node2D = get_node_or_null("MobSpawns") as Node2D
@onready var _npcs_container: Node2D = get_node_or_null("Npcs") as Node2D
@onready var _nodes_container: Node2D = get_node_or_null("GatheringNodes") as Node2D
@onready var _caches_container: Node2D = get_node_or_null("Caches") as Node2D
@onready var _landmarks_container: Node2D = get_node_or_null("Landmarks") as Node2D
@onready var _stations_container: Node2D = get_node_or_null("CraftingStations") as Node2D
@onready var _fishing_pools_container: Node2D = get_node_or_null("FishingPools") as Node2D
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
var _explorer_caches_cache: Array[ExplorerCache] = []
var _lore_landmarks_cache: Array[LoreLandmark] = []
var _stations_cache: Array[CraftingStation] = []
var _fishing_pools_cache: Array[FishingPool] = []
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

	_explorer_caches_cache.clear()
	if _caches_container != null:
		for child: Node in _caches_container.get_children():
			if child is ExplorerCache:
				_explorer_caches_cache.append(child as ExplorerCache)

	_lore_landmarks_cache.clear()
	if _landmarks_container != null:
		for child: Node in _landmarks_container.get_children():
			if child is LoreLandmark:
				_lore_landmarks_cache.append(child as LoreLandmark)

	_stations_cache.clear()
	if _stations_container != null:
		for child: Node in _stations_container.get_children():
			if child is CraftingStation:
				_stations_cache.append(child as CraftingStation)

	_fishing_pools_cache.clear()
	if _fishing_pools_container != null:
		for child: Node in _fishing_pools_container.get_children():
			if child is FishingPool:
				_fishing_pools_cache.append(child as FishingPool)

	_caches_built = true


func get_horizontal_bounds() -> Vector2:
	return Vector2(min_bound_x, max_bound_x)


func get_hub_bounds() -> Vector2:
	return Vector2(hub_min_x, hub_max_x)


func is_in_hub_bounds(x_pos: float) -> bool:
	if not has_central_hub:
		return false
	return x_pos >= hub_min_x and x_pos <= hub_max_x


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


func get_explorer_caches() -> Array[ExplorerCache]:
	if not _caches_built:
		rebuild_static_caches()
	return _explorer_caches_cache


func find_explorer_cache_at(feet_pos: Vector2) -> ExplorerCache:
	var best: ExplorerCache = null
	var best_d: float = INF
	for cache: ExplorerCache in get_explorer_caches():
		if cache.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(cache.global_position)
			if d < best_d:
				best_d = d
				best = cache
	return best


func get_lore_landmarks() -> Array[LoreLandmark]:
	if not _caches_built:
		rebuild_static_caches()
	return _lore_landmarks_cache


func get_crafting_stations() -> Array[CraftingStation]:
	if not _caches_built:
		rebuild_static_caches()
	return _stations_cache


func get_fishing_pools() -> Array[FishingPool]:
	if not _caches_built:
		rebuild_static_caches()
	return _fishing_pools_cache


func find_fishing_pool_at(feet_pos: Vector2) -> FishingPool:
	var best: FishingPool = null
	var best_d: float = INF
	for pool: FishingPool in get_fishing_pools():
		if pool.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(pool.global_position)
			if d < best_d:
				best_d = d
				best = pool
	return best


## Strict 2D station proximity lookup (server & client crafting UI).
## Also recognizes field station equivalents (e.g. Camp Chef Bramble on Floor 2 -> "hearth").
func find_nearby_station_ids(feet_pos: Vector2, extra_radius: float = 28.0) -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for station: CraftingStation in get_crafting_stations():
		if station.is_position_in_range(feet_pos, extra_radius) and not station.station_id.is_empty():
			if not ids.has(station.station_id):
				ids.append(station.station_id)
	# Field station equivalence: Camp Chef Bramble's skillet on Floor 2 Arrival Camp acts as a Hearth Fire.
	for qnpc: QuestNpc in get_quest_npcs():
		if qnpc.get_npc_id() == "camp_chef_bramble":
			if absf(feet_pos.x - qnpc.global_position.x) <= 76.0 and absf(feet_pos.y - qnpc.global_position.y) <= 48.0:
				if not ids.has("hearth"):
					ids.append("hearth")
	return ids


func find_lore_landmark_at(feet_pos: Vector2) -> LoreLandmark:
	var best: LoreLandmark = null
	var best_d: float = INF
	for lm: LoreLandmark in get_lore_landmarks():
		if lm.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(lm.global_position)
			if d < best_d:
				best_d = d
				best = lm
	return best


## Guardrail: Resolves [E] cleanly to the single closest valid interactable in range
## so nearby NPCs, caches, landmarks, gathering nodes, and portals never conflict.
func find_closest_interactable(feet_pos: Vector2, current_layer: String) -> Dictionary:
	var best_kind: String = ""
	var best_node: Node = null
	var best_extra: String = ""
	var best_dist: float = INF

	var in_hub: bool = (current_layer == "hub")

	# QuestNpc works in both Hub and Wing (Field NPCs).
	for qnpc: QuestNpc in get_quest_npcs():
		if qnpc.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(qnpc.global_position)
			if d < best_dist:
				best_dist = d
				best_kind = "npc"
				best_node = qnpc
				best_extra = qnpc.get_npc_id()

	# VendorNpc & BankNpc are Hub-only.
	if in_hub:
		for vendor: VendorNpc in get_vendors():
			if vendor.is_position_in_range(feet_pos):
				var d: float = feet_pos.distance_to(vendor.global_position)
				if d < best_dist:
					best_dist = d
					best_kind = "npc"
					best_node = vendor
					best_extra = vendor.get_npc_id()
		for bank: BankNpc in get_banks():
			if bank.is_position_in_range(feet_pos):
				var d: float = feet_pos.distance_to(bank.global_position)
				if d < best_dist:
					best_dist = d
					best_kind = "npc"
					best_node = bank
					best_extra = bank.get_npc_id()

	# Workshop Crafting Stations (strict 2D check: y = -128 loft never cross-triggers y = 0 NPCs).
	for station: CraftingStation in get_crafting_stations():
		if station.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(station.global_position)
			if d < best_dist:
				best_dist = d
				best_kind = "station"
				best_node = station
				best_extra = station.station_id

	# Subterranean Fishing Pools (work in both Safe Hubs and quiet Wing alcoves).
	for pool: FishingPool in get_fishing_pools():
		if pool.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(pool.global_position)
			if d < best_dist:
				best_dist = d
				best_kind = "fishing_pool"
				best_node = pool
				best_extra = pool.pool_uid

	# Lore Landmarks work in both Hub and Wing.
	for lm: LoreLandmark in get_lore_landmarks():
		if lm.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(lm.global_position)
			if d < best_dist:
				best_dist = d
				best_kind = "landmark"
				best_node = lm
				best_extra = lm.get_landmark_id()

	# Explorer Caches & Gathering Nodes live in Wings (non-hub).
	if not in_hub:
		for cache: ExplorerCache in get_explorer_caches():
			if cache.is_position_in_range(feet_pos):
				var d: float = feet_pos.distance_to(cache.global_position)
				if d < best_dist:
					best_dist = d
					best_kind = "cache"
					best_node = cache
					best_extra = cache.cache_uid
		for gnode: GatheringNode in get_gathering_nodes():
			if gnode.is_position_in_range(feet_pos):
				var d: float = feet_pos.distance_to(gnode.global_position)
				if d < best_dist:
					best_dist = d
					best_kind = "gather"
					best_node = gnode
					best_extra = gnode.node_uid

	# Portals work in their valid layer.
	for portal: ZonePortal in get_portals():
		if portal.visible and portal.is_position_in_range(feet_pos):
			var d: float = feet_pos.distance_to(portal.global_position)
			if d < best_dist:
				best_dist = d
				best_kind = "portal"
				best_node = portal
				best_extra = portal.target_floor_id

	if best_node == null:
		return {}
	return {"kind": best_kind, "node": best_node, "id": best_extra, "dist": best_dist}


func get_solid_tilemap() -> TileMapLayer:
	return _solid_tilemap


func get_one_way_tilemap() -> TileMapLayer:
	return _one_way_tilemap


func get_entities_container() -> Node2D:
	if _entities_container != null:
		return _entities_container
	return self
