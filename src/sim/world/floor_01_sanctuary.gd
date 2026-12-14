@tool
class_name Floor01Sanctuary
extends FloorBase
## Greybox Floor 1: Sanctuary Slice (Lv 1-3).
## Left side (x < 0): Central Safe Zone (shared Hub layer).
## Right side (x > 0): Combat Wing (player-capped wing layer with 3 platform tiers, ladder,
## crouch tunnel, solid & one-way mantle ledges, and Ascend Portal to Floor 2).

const SOURCE_ID: int = 0
const TILE_SOLID: Vector2i = Vector2i(0, 0)
const TILE_ONE_WAY: Vector2i = Vector2i(1, 0)

@export var rebuild_default_layout: bool = false:
	set(value):
		if value:
			_populate_layout(true)

@onready var _solid_layer: TileMapLayer = $SolidTerrainLayer
@onready var _one_way_layer: TileMapLayer = $OneWayPlatformsLayer


func _ready() -> void:
	super()
	_populate_layout(false)


func _populate_layout(force: bool) -> void:
	if _solid_layer == null or _one_way_layer == null:
		return
	if not force and not _solid_layer.get_used_cells().is_empty():
		return

	_solid_layer.clear()
	_one_way_layer.clear()

	# Ground floor spanning Central Safe Zone (x = -18..-1) and Combat Wing (x = 0..38).
	for x: int in range(-18, 39):
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, TILE_SOLID)
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, TILE_SOLID)

	# Hard left and right boundary walls.
	for y: int in range(-13, 2):
		_solid_layer.set_cell(Vector2i(-18, y), SOURCE_ID, TILE_SOLID)
		_solid_layer.set_cell(Vector2i(38, y), SOURCE_ID, TILE_SOLID)

	# Combat Wing features (right of phase_threshold_x = 0):
	# Low-ceiling crouch tunnel (32px opening above ground).
	for x: int in range(3, 8):
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_SOLID)

	# Solid 4-tile ledge-mantle pillar (top at y = -128).
	for x: int in range(10, 12):
		for y: int in range(-4, 0):
			_solid_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_SOLID)

	# Tier 1 one-way platforms (y = -3 -> top at y = -96).
	for x: int in range(14, 27):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)
	for x: int in range(29, 35):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)

	# Tier 2 one-way platform (y = -6 -> top at y = -192; ladder at x = 20 tops out here).
	for x: int in range(16, 26):
		_one_way_layer.set_cell(Vector2i(x, -6), SOURCE_ID, TILE_ONE_WAY)

	# One-way ledge-mantle test (y = -7 -> top at y = -224; 4 tiles above Tier 1 Right).
	for x: int in range(31, 37):
		_one_way_layer.set_cell(Vector2i(x, -7), SOURCE_ID, TILE_ONE_WAY)

	# Tier 3 one-way platform (y = -9 -> top at y = -288; stacked for S drop-through chains).
	for x: int in range(17, 28):
		_one_way_layer.set_cell(Vector2i(x, -9), SOURCE_ID, TILE_ONE_WAY)
