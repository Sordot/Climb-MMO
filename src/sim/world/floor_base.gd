@tool
class_name FloorBase
extends Node2D
## Base class for discrete Phase 0 floor scenes (Floor 1, Floor 2, and future mini-dungeon).
## Provides deterministic spawn lookup, ZonePortal queries, and an Entities container
## shared identically on both client and --headless authoritative server instances.

@onready var _spawn_points: Node2D = $SpawnPoints
@onready var _portals_container: Node2D = $Portals
@onready var _entities_container: Node2D = $Entities
@onready var _visual_markers: Node2D = get_node_or_null("VisualMarkers") as Node2D


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and _visual_markers != null:
		_visual_markers.visible = false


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
		if portal.is_position_in_range(feet_pos):
			return portal
	return null


func get_entities_container() -> Node2D:
	if _entities_container != null:
		return _entities_container
	return self
