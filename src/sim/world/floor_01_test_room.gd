@tool
class_name Floor01TestRoom
extends Node2D
## Greybox Floor 1 test room (Slice 0.1).
## Populates SolidTerrainLayer (Layer 1: world_solid) and OneWayPlatformsLayer (Layer 2: one_way_platform)
## using Godot 4 TileMapLayer with 32x32 tiles, 3 elevated one-way tiers, a low crouch tunnel,
## solid & one-way ledge-mantle test edges, and a climbable ladder.

const SOURCE_ID: int = 0
const TILE_SOLID: Vector2i = Vector2i(0, 0)
const TILE_ONE_WAY: Vector2i = Vector2i(1, 0)

@export var rebuild_default_layout: bool = false:
	set(value):
		if value:
			_populate_greybox_layout(true)

@onready var _solid_layer: TileMapLayer = $SolidTerrainLayer
@onready var _one_way_layer: TileMapLayer = $OneWayPlatformsLayer
@onready var _spawn_point: Marker2D = $SpawnPoint
@onready var _player: PlayerController = $Player


func _ready() -> void:
	_populate_greybox_layout(false)
	if not Engine.is_editor_hint() and _player != null and _spawn_point != null:
		_player.global_position = _spawn_point.global_position


func _populate_greybox_layout(force: bool) -> void:
	if _solid_layer == null or _one_way_layer == null:
		return
	if not force and not _solid_layer.get_used_cells().is_empty():
		return

	_solid_layer.clear()
	_one_way_layer.clear()

	# Ground floor (top at y = 0) and 1-tile thickness below (y = 1).
	for x: int in range(-20, 29):
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, TILE_SOLID)
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, TILE_SOLID)

	# Hard left and right boundary walls.
	for y: int in range(-13, 2):
		_solid_layer.set_cell(Vector2i(-20, y), SOURCE_ID, TILE_SOLID)
		_solid_layer.set_cell(Vector2i(28, y), SOURCE_ID, TILE_SOLID)

	# Low-ceiling crouch tunnel on far left (32px clearance above y = 0; blocks 48px standing, fits 28px crouch/roll).
	for x: int in range(-18, -12):
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_SOLID)

	# Solid 4-tile ledge-mantle pillar (top at y = -128; 20px above 108px normal jump apex).
	for x: int in range(-10, -7):
		for y: int in range(-4, 0):
			_solid_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_SOLID)

	# Tier 1 one-way platforms (y = -3 -> top at y = -96; 3 tiles above ground).
	for x: int in range(-2, 13):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)
	for x: int in range(16, 25):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)

	# Tier 2 one-way platform (y = -6 -> top at y = -192; ladder at x = 4 tops out here).
	for x: int in range(0, 11):
		_one_way_layer.set_cell(Vector2i(x, -6), SOURCE_ID, TILE_ONE_WAY)

	# Right one-way ledge-mantle test (y = -7 -> top at y = -224; 4 tiles = 128px above Tier 1 Right).
	for x: int in range(19, 26):
		_one_way_layer.set_cell(Vector2i(x, -7), SOURCE_ID, TILE_ONE_WAY)

	# Tier 3 one-way platform (y = -9 -> top at y = -288; 3 tiles above Tier 2, stacked for S drop-through chains).
	for x: int in range(1, 15):
		_one_way_layer.set_cell(Vector2i(x, -9), SOURCE_ID, TILE_ONE_WAY)
