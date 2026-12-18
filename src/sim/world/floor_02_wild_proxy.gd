@tool
class_name Floor02WildProxy
extends FloorBase
## Floor 2: Wilds — Overgrown Fungal Cavern Biome (Lv 4-6, Slice 0.9 M5a).
## Exact tile collision geometry is preserved 1:1 with Slice 0.2 (zero physics drift).

const SOURCE_ID: int = 0
const TILE_HUB_TOP_A: Vector2i = Vector2i(0, 0)
const TILE_HUB_TOP_B: Vector2i = Vector2i(1, 0)
const TILE_WILD_TOP_A: Vector2i = Vector2i(2, 0)
const TILE_WILD_TOP_B: Vector2i = Vector2i(3, 0)
const TILE_BEDROCK_A: Vector2i = Vector2i(4, 0)
const TILE_BEDROCK_B: Vector2i = Vector2i(5, 0)
const TILE_WALL_PILLAR: Vector2i = Vector2i(6, 0)
const TILE_OUTCROP_TOP: Vector2i = Vector2i(7, 0)
const TILE_ONEWAY_LEFT: Vector2i = Vector2i(0, 1)
const TILE_ONEWAY_MID_A: Vector2i = Vector2i(1, 1)
const TILE_ONEWAY_MID_B: Vector2i = Vector2i(2, 1)
const TILE_ONEWAY_RIGHT: Vector2i = Vector2i(3, 1)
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
		if get_node_or_null("Floor02SetDressing") == null:
			var dressing: Floor02SetDressing = Floor02SetDressing.new()
			dressing.name = "Floor02SetDressing"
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

	# Ground floor spanning Floor 2 Hub (x = -14..-1) and Wild Wing (x = 0..42).
	for x: int in range(-14, 43):
		var top_tile: Vector2i
		if x < 0:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 3) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WILD_TOP_B if (posmod(x, 3) == 2) else TILE_WILD_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)

	# Hard boundary walls.
	for y: int in range(-13, 2):
		var wt: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-14, y), SOURCE_ID, wt)
		_solid_layer.set_cell(Vector2i(42, y), SOURCE_ID, wt)

	# Wild Wing terrain features:
	# Raised fungal stone outcrop in the wild wing (2 tiles high -> y = -2..-1).
	for x: int in range(5, 9):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)

	# Tier 1 staggered one-way ledges (y = -3 -> top at y = -96).
	_fill_one_way_span(11, 20, -3)
	_fill_one_way_span(28, 38, -3)

	# Tier 2 one-way bridge (y = -6 -> top at y = -192; ladder at x = 15 tops out here).
	_fill_one_way_span(9, 24, -6)

	# Tier 3 high wild canopy ledge (y = -9 -> top at y = -288).
	_fill_one_way_span(14, 28, -9)

	# Decorative recessed damp stonework behind Floor 2 Hub + root-carved archway at x = 0.
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(-13, 0):
				for y: int in range(-7, 0):
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if (posmod(x * 3 + y * 5, 5) == 0) else TILE_BACKWALL_A)
			for y: int in range(-7, 0):
				_backdrop_layer.set_cell(Vector2i(0, y), SOURCE_ID, TILE_ARCH_PILLAR)
			_backdrop_layer.set_cell(Vector2i(0, -8), SOURCE_ID, TILE_ARCH_LINTEL)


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
