@tool
class_name Floor01Sanctuary
extends FloorBase
## Floor 1: Sanctuary Slice (Lv 1-3) — Pixel-Art Vertical Slice (Slice 0.8a).
## Left side (x < 0): Central Safe Zone (shared Hub layer with recessed Sanctuary stonework).
## Right side (x > 0): Combat Wing (player-capped wing layer with 3 platform tiers, ladder,
## crouch tunnel, solid & one-way mantle ledges, and Ascend Portal to Floor 2).
## Exact tile collision geometry is identical to Slice 0.1-0.7 with zero physics drift.

const SOURCE_ID: int = 0

# Row 0 (solid physics_layer_0):
const TILE_HUB_TOP_A: Vector2i = Vector2i(0, 0)
const TILE_HUB_TOP_B: Vector2i = Vector2i(1, 0)
const TILE_WING_TOP_A: Vector2i = Vector2i(2, 0)
const TILE_WING_TOP_B: Vector2i = Vector2i(3, 0)
const TILE_BEDROCK_A: Vector2i = Vector2i(4, 0)
const TILE_BEDROCK_B: Vector2i = Vector2i(5, 0)
const TILE_WALL_PILLAR: Vector2i = Vector2i(6, 0)
const TILE_TUNNEL_SLAB: Vector2i = Vector2i(7, 0)

# Row 1 (one-way physics_layer_1):
const TILE_ONEWAY_LEFT: Vector2i = Vector2i(0, 1)
const TILE_ONEWAY_MID_A: Vector2i = Vector2i(1, 1)
const TILE_ONEWAY_MID_B: Vector2i = Vector2i(2, 1)
const TILE_ONEWAY_RIGHT: Vector2i = Vector2i(3, 1)

# Row 1 (decorative collision-free tiles for BackdropTilesLayer):
const TILE_BACKWALL_A: Vector2i = Vector2i(4, 1)
const TILE_BACKWALL_B: Vector2i = Vector2i(5, 1)
const TILE_ARCH_PILLAR: Vector2i = Vector2i(6, 1)
const TILE_ARCH_LINTEL: Vector2i = Vector2i(7, 1)

@export var rebuild_default_layout: bool = false:
	set(value):
		if value:
			_populate_layout(true)

@onready var _backdrop_layer: TileMapLayer = get_node_or_null("BackdropTilesLayer") as TileMapLayer
@onready var _solid_layer: TileMapLayer = $SolidTerrainLayer
@onready var _one_way_layer: TileMapLayer = $OneWayPlatformsLayer


func _ready() -> void:
	super()
	_populate_layout(false)
	if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		if get_node_or_null("Floor01SetDressing") == null:
			var dressing: Floor01SetDressing = Floor01SetDressing.new()
			dressing.name = "Floor01SetDressing"
			add_child(dressing)


func _populate_layout(force: bool) -> void:
	if _solid_layer == null or _one_way_layer == null:
		return
	if not force and not _solid_layer.get_used_cells().is_empty():
		return

	_solid_layer.clear()
	_one_way_layer.clear()
	if _backdrop_layer != null:
		_backdrop_layer.clear()

	# Ground floor spanning Central Safe Zone (x = -18..-1) and Combat Wing (x = 0..52).
	for x: int in range(-18, 53):
		var top_tile: Vector2i
		if x < 0:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 4) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		var deep_tile: Vector2i = TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, deep_tile)

	# Hard left and right boundary walls.
	for y: int in range(-13, 2):
		var wall_tile: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-18, y), SOURCE_ID, wall_tile)
		_solid_layer.set_cell(Vector2i(52, y), SOURCE_ID, wall_tile)

	# Combat Wing features (right of phase_threshold_x = 0):
	# Low-ceiling crouch tunnel (32px opening above ground).
	for x: int in range(3, 8):
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_TUNNEL_SLAB)

	# Solid 4-tile ledge-mantle pillar (top at y = -128).
	for x: int in range(10, 12):
		for y: int in range(-4, 0):
			var pillar_tile: Vector2i = (TILE_WING_TOP_B if x == 11 else TILE_WING_TOP_A) if y == -4 else TILE_WALL_PILLAR
			_solid_layer.set_cell(Vector2i(x, y), SOURCE_ID, pillar_tile)

	# Tier 1 one-way platforms (y = -3 -> top at y = -96).
	_fill_one_way_span(18, 32, -3)
	_fill_one_way_span(36, 44, -3)

	# Tier 2 one-way platform (y = -6 -> top at y = -192; ladder at x = 24 tops out here).
	_fill_one_way_span(20, 30, -6)

	# One-way ledge-mantle test (y = -7 -> top at y = -224; 4 tiles above Tier 1 Right).
	_fill_one_way_span(39, 46, -7)

	# Tier 3 one-way platform (y = -9 -> top at y = -288; stacked for S drop-through chains).
	_fill_one_way_span(21, 32, -9)

	# Decorative recessed Sanctuary stonework & carved Hub <-> Wing threshold archway (client-only visuals).
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(-17, 0):
				for y: int in range(-7, 0):
					var is_moss_brick: bool = (posmod(x * 3 + y * 5, 7) == 0)
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if is_moss_brick else TILE_BACKWALL_A)
			# Carved stone archway marking the exact Hub <-> Combat Wing phase threshold at x = 0.
			for y: int in range(-6, 0):
				_backdrop_layer.set_cell(Vector2i(0, y), SOURCE_ID, TILE_ARCH_PILLAR)
			_backdrop_layer.set_cell(Vector2i(0, -7), SOURCE_ID, TILE_ARCH_LINTEL)


func _fill_one_way_span(x_start: int, x_end_exclusive: int, y: int) -> void:
	for x: int in range(x_start, x_end_exclusive):
		var tile: Vector2i
		if x == x_start:
			tile = TILE_ONEWAY_LEFT
		elif x == x_end_exclusive - 1:
			tile = TILE_ONEWAY_RIGHT
		elif posmod(x - x_start, 3) == 2:
			tile = TILE_ONEWAY_MID_B
		else:
			tile = TILE_ONEWAY_MID_A
		_one_way_layer.set_cell(Vector2i(x, y), SOURCE_ID, tile)
