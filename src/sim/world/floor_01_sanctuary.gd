@tool
class_name Floor01Sanctuary
extends FloorBase
## Floor 1: Sanctuary (Lv 1-3) — Bidirectional Exploration Layout (Slice 0.14b).
## x = -2240..-576: West Wing (Western Quarries & Abandoned Mine Galleries).
## x = -576..0: Central Safe Zone Hub (Sanctuary with twin carved archways).
## x = 0..3200: East Wing (Threshold Overlook, Tusk Hollow & Upper Galleries, Ascent Terrace).
## Geological rule: Every Iron Seam sits strictly on solid physics_layer_0 rock terrain.

const SOURCE_ID: int = 0
const HUB_MIN_TILE_X: int = -18
const HUB_MAX_TILE_X: int = 0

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

	# Ground floor spanning West Wing (-71..-19), Central Safe Hub (-18..-1), and East Wing (0..101).
	for x: int in range(-71, 102):
		var top_tile: Vector2i
		if x >= HUB_MIN_TILE_X and x < HUB_MAX_TILE_X:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 4) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		var deep_tile: Vector2i = TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, deep_tile)

	# Hard outer cavern walls (-2272 and +3232).
	for y: int in range(-14, 2):
		var wall_tile: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-71, y), SOURCE_ID, wall_tile)
		_solid_layer.set_cell(Vector2i(101, y), SOURCE_ID, wall_tile)

	# === WEST WING: WESTERN QUARRIES & ABANDONED MINE GALLERIES (x = -2240..-576) ===
	# Solid entry rock terrace just west of Sanctuary arch (x = -832..-704, top y = -64 -> Iron Seam).
	for x: int in range(-26, -22):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if (posmod(x, 2) == 0) else TILE_WING_TOP_B)

	# Solid step-up ramp (-1408..-1344, top y = -32) rising onto the Old Quarry Terrace.
	for x: int in range(-44, -42):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_WING_TOP_A)
	# Solid carved Quarry Floor (-1664..-1440, top y = -96 -> Old Miner's Journal & Iron Seam).
	for x: int in range(-52, -44):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A)

	# Abandoned Mine Timber Overpass (one-way y = -6, top -192 -> Quarry Shaft Ladder at x = -1344 tops out here).
	_fill_one_way_span(-56, -36, -6)
	# Western Timber Spur (one-way y = -6, top -192 -> 64px jump from overpass toward Upper Mine Loft).
	_fill_one_way_span(-62, -58, -6)

	# Dead-end stepped solid bedrock mine face (-2240..-1984):
	# Lower solid step (-2112..-1984, top y = -64).
	for x: int in range(-66, -62):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A)
	# High solid mine face (-2240..-2112, top y = -128 -> Iron Seam; clear 96px jump-through up to Upper Mine Loft).
	for x: int in range(-70, -66):
		for y: int in range(-4, 0):
			var mt: Vector2i = (TILE_WING_TOP_B if (posmod(x, 2) == 1) else TILE_WING_TOP_A) if y == -4 else TILE_WALL_PILLAR
			_solid_layer.set_cell(Vector2i(x, y), SOURCE_ID, mt)
	# Upper Mine Loft (one-way y = -7, top -224 -> unobstructed jump-through to West Wing Explorer Cache).
	_fill_one_way_span(-70, -64, -7)

	# === EAST WING: THRESHOLD OVERLOOK, TUSK HOLLOW, & ASCENT TERRACE (x = 0..3200) ===
	# Low-ceiling crouch-under stone step (x = 160..256, solid top y = -64 -> Cave Moss).
	for x: int in range(5, 8):
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_TUNNEL_SLAB)
	# Stepping one-way ledge (x = 352..448, top y = -64) bridging up to Moss Balcony.
	_fill_one_way_span(11, 15, -2)
	# Elevated Moss Balcony (x = 512..960, top y = -128 -> safe Botany gathering).
	_fill_one_way_span(16, 30, -4)
	# Solid stone windbreak shielding Field Scout Mira (x = 704..768, solid top y = -64 -> Iron Seam).
	for x: int in range(22, 24):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_WALL_PILLAR)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if x == 22 else TILE_WING_TOP_B)

	# Tusk Hollow & Upper Timber Galleries (x = 960..2240):
	_fill_one_way_span(34, 44, -4)
	_fill_one_way_span(49, 58, -4)
	_fill_one_way_span(31, 46, -7)
	_fill_one_way_span(49, 68, -7)
	# High Timber Loft (y = -288 -> East Wing Explorer Cache).
	_fill_one_way_span(41, 46, -9)

	# Ascent Terrace & Approaches (x = 2240..3200):
	_fill_one_way_span(70, 78, -6)
	# Solid stepped stone bluff & Ascent Dais (x = 2656..2816, solid top y = -64 -> Iron Seam & Ascent Monolith).
	for x: int in range(83, 88):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_B if x == 85 else TILE_WING_TOP_A)

	# Decorative recessed Sanctuary stonework & twin carved archways at x = -576 (tile -18) and x = 0 (tile 0).
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(HUB_MIN_TILE_X, HUB_MAX_TILE_X):
				for y: int in range(-7, 0):
					var is_moss_brick: bool = (posmod(x * 3 + y * 5, 7) == 0)
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if is_moss_brick else TILE_BACKWALL_A)
			for arch_x: int in [HUB_MIN_TILE_X, HUB_MAX_TILE_X]:
				for y: int in range(-6, 0):
					_backdrop_layer.set_cell(Vector2i(arch_x, y), SOURCE_ID, TILE_ARCH_PILLAR)
				_backdrop_layer.set_cell(Vector2i(arch_x, -7), SOURCE_ID, TILE_ARCH_LINTEL)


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
