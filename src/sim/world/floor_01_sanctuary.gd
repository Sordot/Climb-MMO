@tool
class_name Floor01Sanctuary
extends FloorBase
## Floor 1: Sanctuary (Lv 1-3) — Expanded Exploration Layout (Slice 0.14).
## x = -576..0: Central Safe Zone Hub (shared hub layer).
## x = 0..3200: Expanded Combat Wing divided into Threshold Overlook, Tusk Hollow &
## Upper Timber Galleries, and Ascent Terrace with multi-tier ledges, twin ladders,
## anti-mob-soup spacing (>= 600 px between camps), 12 gathering nodes, 3 caches, and 3 landmarks.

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

	# Ground floor spanning Sanctuary Hub (x = -19..-1) and Expanded Wing (x = 0..101).
	for x: int in range(-19, 102):
		var top_tile: Vector2i
		if x < 0:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 4) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		var deep_tile: Vector2i = TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, deep_tile)

	# Hard left and right boundary walls (-608 and +3232).
	for y: int in range(-14, 2):
		var wall_tile: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-19, y), SOURCE_ID, wall_tile)
		_solid_layer.set_cell(Vector2i(101, y), SOURCE_ID, wall_tile)

	# --- Beat 2: Threshold Overlook (x = 0..960, tiles 0..30) ---
	# Low-ceiling crouch-under stone step (x = 160..256, top at y = -64 -> moss balcony step).
	for x: int in range(5, 8):
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_TUNNEL_SLAB)
	# Stepping one-way ledge (x = 352..448, top at y = -64) bridging up to Moss Balcony.
	_fill_one_way_span(11, 15, -2)
	# Elevated Moss Balcony (x = 512..960, top at y = -128 -> safe gathering & Miner's Journal).
	_fill_one_way_span(16, 30, -4)
	# Solid stone windbreak shielding Field Scout Mira's alcove from Cave Spider #1 (x = 704..768, top y = -64).
	for x: int in range(22, 24):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_WALL_PILLAR)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if x == 22 else TILE_WING_TOP_B)

	# --- Beat 3: Tusk Hollow & Upper Timber Galleries (x = 960..2240, tiles 30..70) ---
	# Mid timber catwalks (y = -128) flanking Ladder #1 (x = 1040) and Ladder #2 (x = 2096).
	_fill_one_way_span(34, 44, -4)
	_fill_one_way_span(49, 58, -4)
	# High continuous timber bypass gallery (y = -224; 96px jumpable center gap 1472..1568).
	_fill_one_way_span(31, 46, -7)
	_fill_one_way_span(49, 68, -7)
	# High Timber Loft (y = -288; 64px step up from gallery -> Explorer Cache #1).
	_fill_one_way_span(41, 46, -9)

	# --- Beat 4: Ascent Terrace & Approaches (x = 2240..3200, tiles 70..100) ---
	# Upper Rocky Overlook extending from Ladder #2 (y = -192 & y = -256 -> Explorer Cache #2).
	_fill_one_way_span(70, 78, -6)
	_fill_one_way_span(78, 84, -8)
	# Stepped stone bluff rising toward Ascent Terrace (x = 2688..2784, top at y = -64).
	for x: int in range(84, 87):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_B if x == 85 else TILE_WING_TOP_A)
	# Upper Ascent Monolith Ledge (x = 2752..2912, top at y = -160).
	_fill_one_way_span(86, 91, -5)
	# High Masonry Shelf above Ascent Portal (x = 3008..3200, top at y = -160 -> Explorer Cache #3).
	_fill_one_way_span(94, 100, -5)

	# Decorative recessed Sanctuary stonework & carved Hub <-> Wing threshold archway (client-only).
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(-18, 0):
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
