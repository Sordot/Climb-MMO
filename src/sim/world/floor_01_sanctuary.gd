@tool
class_name Floor01Sanctuary
extends FloorBase
## Floor 1: Sanctuary (Lv 1-3) — 10,048 px Bidirectional Exploration Layout (Slice 0.15).
## x = -4544..-576: West Wing (Western Quarries, Collapsed Shaft, Old Foreman's Outpost, Deep Seam).
## x = -576..0: Central Safe Zone Hub (Sanctuary with twin carved archways).
## x = 0..5504: East Wing (Threshold Overlook, Tusk Hollow, High Watch Galleries, Ascent Precipice).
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

	# Ground floor spanning West Wing (-143..-19), Central Safe Hub (-18..-1), and East Wing (0..173).
	for x: int in range(-143, 174):
		var top_tile: Vector2i
		if x >= HUB_MIN_TILE_X and x < HUB_MAX_TILE_X:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 4) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		var deep_tile: Vector2i = TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, deep_tile)

	# Hard outer cavern walls (-4576 and +5536).
	for y: int in range(-14, 2):
		var wall_tile: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-143, y), SOURCE_ID, wall_tile)
		_solid_layer.set_cell(Vector2i(173, y), SOURCE_ID, wall_tile)

	# === WEST WING (x = -4544..-576) ===
	# 1. Western Quarries (-2240..-576):
	# Solid entry rock terrace just west of Sanctuary arch (x = -832..-704, top y = -64 -> f1_iron_w1).
	for x: int in range(-26, -22):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if (posmod(x, 2) == 0) else TILE_WING_TOP_B)

	# Solid step-up ramp (-1408..-1344, top y = -32) rising onto the Old Quarry Terrace.
	for x: int in range(-44, -42):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_WING_TOP_A)
	# Solid carved Quarry Floor (-1664..-1440, top y = -96 -> Old Miner's Journal & f1_iron_w2).
	for x: int in range(-52, -44):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A)

	# Abandoned Mine Timber Overpass (one-way y = -6, top -192 -> Quarry Shaft Ladder at x = -1344 tops out here).
	_fill_one_way_span(-56, -36, -6)
	# Western Timber Spur (one-way y = -6, top -192 -> 64px jump from overpass).
	_fill_one_way_span(-62, -58, -6)

	# Stepped Quarry Ridge Pass (-2400..-1984) opening westward into the Collapsed Shaft:
	# East step (-2112..-1984, top y = -64).
	for x: int in range(-66, -62):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A)
	# Ridge crest (-2272..-2112, top y = -128 -> f1_iron_w3).
	for x: int in range(-71, -66):
		for y: int in range(-4, 0):
			var mt: Vector2i = (TILE_WING_TOP_B if (posmod(x, 2) == 1) else TILE_WING_TOP_A) if y == -4 else TILE_WALL_PILLAR
			_solid_layer.set_cell(Vector2i(x, y), SOURCE_ID, mt)
	# West step down (-2400..-2272, top y = -64) cleanly into Collapsed Shaft.
	for x: int in range(-75, -71):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_B if (posmod(x, 2) == 1) else TILE_WING_TOP_A)
	# High Quarry Scouting Perch (one-way y = -7, top -224).
	_fill_one_way_span(-70, -64, -7)

	# 2. Collapsed Shaft & Ore-Cart Trestles (-3456..-2400):
	# Ore-Cart Timber Trestle East (one-way y = -6, top -192 -> LadderCollapsedShaft at -2496 tops out here).
	_fill_one_way_span(-94, -76, -6)
	# Ore-Cart Timber Trestle West (one-way y = -6, top -192 -> 64px jump across from East trestle).
	_fill_one_way_span(-110, -96, -6)
	# Solid rock timber-buttress outcrop below trestle gap (-3136..-2944, top y = -64 -> f1_iron_w4).
	for x: int in range(-98, -92):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if (posmod(x, 2) == 0) else TILE_WING_TOP_B)

	# 3. Old Foreman's Outpost & Deep Seam Dead-End (-4544..-3456):
	# Solid east step (-3776..-3712, top y = -64).
	for x: int in range(-118, -116):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A)
	# Solid Foreman's Outpost Terrace (-4000..-3776, top y = -96 -> Foreman Garrick at -3888, -96).
	for x: int in range(-125, -118):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WING_TOP_B if (posmod(x, 3) == 1) else TILE_WING_TOP_A)
	# Solid Shaft Plaque Lore Shelf (-4224..-4000, top y = -64 -> f1_collapsed_shaft_plaque at -4144, -64).
	for x: int in range(-132, -125):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if (posmod(x, 2) == 0) else TILE_WING_TOP_B)

	# Deep Seam stepped solid mine face (-4544..-4288):
	# Lower solid step (-4384..-4288, top y = -64).
	for x: int in range(-137, -134):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A)
	# High solid bedrock mine face (-4544..-4384, top y = -128 -> f1_iron_w5 at -4432, -128; clear 96px jump-through up to Assay Loft).
	for x: int in range(-142, -137):
		for y: int in range(-4, 0):
			var dmt: Vector2i = (TILE_WING_TOP_B if (posmod(x, 2) == 1) else TILE_WING_TOP_A) if y == -4 else TILE_WALL_PILLAR
			_solid_layer.set_cell(Vector2i(x, y), SOURCE_ID, dmt)
	# Ladder landing deck (-4288..-4192, one-way y = -6, top -192 -> LadderDeepShaft at -4224 tops out here).
	_fill_one_way_span(-134, -131, -6)
	# High Timber Assay Loft (-4544..-4352, one-way y = -7, top -224 -> unobstructed jump-through to Cache #1 f1_cache_deep_shaft).
	_fill_one_way_span(-142, -136, -7)

	# === EAST WING (x = 0..5504) ===
	# 1. Threshold Overlook & Tusk Hollow (0..2880 — preserved):
	# Low-ceiling crouch-under stone step (x = 160..256, solid top y = -64 -> f1_moss_e1).
	for x: int in range(5, 8):
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_TUNNEL_SLAB)
	# Stepping one-way ledge (x = 352..448, top y = -64) bridging up to Moss Balcony.
	_fill_one_way_span(11, 15, -2)
	# Elevated Moss Balcony (x = 512..960, top y = -128 -> safe Botany gathering).
	_fill_one_way_span(16, 30, -4)
	# Solid stone windbreak shielding Field Scout Mira (x = 704..768, solid top y = -64 -> f1_iron_e1).
	for x: int in range(22, 24):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_WALL_PILLAR)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A if x == 22 else TILE_WING_TOP_B)

	# Tusk Hollow & Upper Timber Galleries (x = 960..2240):
	_fill_one_way_span(34, 44, -4)
	_fill_one_way_span(49, 58, -4)
	_fill_one_way_span(31, 46, -7)
	_fill_one_way_span(49, 68, -7)
	# High Timber Loft (y = -288 -> Cache #2 f1_cache_gallery).
	_fill_one_way_span(41, 46, -9)

	# Ascent Bluff (x = 2240..2880):
	_fill_one_way_span(70, 78, -6)
	# Solid stepped stone bluff & Ascent Dais (x = 2656..2816, solid top y = -64 -> f1_iron_e2 & f1_ascent_monolith at 2784, -64).
	for x: int in range(83, 88):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_B if x == 85 else TILE_WING_TOP_A)

	# 2. High Watch Galleries & Outer Precipice (2880..5504):
	# Lower Watch Ledge (x = 3200..3584, one-way y = -4, top -128 -> f1_moss_e4).
	_fill_one_way_span(100, 112, -4)
	# Upper Watch Catwalk West (x = 3072..3776, one-way y = -7, top -224 -> LadderWatchWest at 3072 tops out here).
	_fill_one_way_span(96, 118, -7)
	# Solid Watchtower Outcrop (x = 3744..3904: step y = -64 on 117 & 121, crest y = -96 on 118..120 -> f1_iron_e3 at 3824, -96).
	for x: int in [117, 121]:
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_A)
	for x: int in range(118, 121):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_A if (x % 2 == 1) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WING_TOP_B if x == 119 else TILE_WING_TOP_A)
	# Mid-sky stepping bridge (x = 3808..3904, one-way y = -6, top -192) linking Upper Watch Catwalk & Upper Lookout Span.
	_fill_one_way_span(119, 122, -6)
	# Upper Lookout Span (x = 3936..4480, one-way y = -7, top -224 -> LadderWatchEast at 4448 tops out here, f1_moss_e5).
	_fill_one_way_span(123, 140, -7)
	# High Signal Watch Loft (x = 4544..4768, one-way y = -9, top -288 -> unobstructed 64px jump up/across to Cache #3 f1_cache_high_watch).
	_fill_one_way_span(142, 149, -9)

	# Solid Signal Bluff (x = 4768..5024: steps y = -32 on 149 & 156, top y = -64 on 150..155 -> f1_iron_e4 & f1_watch_beacon_tablet).
	_solid_layer.set_cell(Vector2i(149, -1), SOURCE_ID, TILE_WING_TOP_A)
	_solid_layer.set_cell(Vector2i(156, -1), SOURCE_ID, TILE_WING_TOP_A)
	for x: int in range(150, 156):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_WING_TOP_B if (x % 3 == 1) else TILE_WING_TOP_A)

	# Sanctuary Workshop Loft Mezzanine (one-way y = -4, top -128) & Upper Guild Trainer Gallery (one-way y = -7, top -224).
	# Central LadderWorkshopLoft at x = -288 (h = 224) passes smoothly through -128 up to -224.
	_fill_one_way_span(HUB_MIN_TILE_X, HUB_MAX_TILE_X, -4)
	_fill_one_way_span(HUB_MIN_TILE_X, HUB_MAX_TILE_X, -7)

	# Decorative recessed Sanctuary stonework & twin carved archways at x = -576 (tile -18) and x = 0 (tile 0).
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(HUB_MIN_TILE_X, HUB_MAX_TILE_X):
				for y: int in range(-11, 0):
					var is_moss_brick: bool = (posmod(x * 3 + y * 5, 7) == 0)
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if is_moss_brick else TILE_BACKWALL_A)
			for arch_x: int in [HUB_MIN_TILE_X, HUB_MAX_TILE_X]:
				for y: int in range(-10, 0):
					_backdrop_layer.set_cell(Vector2i(arch_x, y), SOURCE_ID, TILE_ARCH_PILLAR)
				_backdrop_layer.set_cell(Vector2i(arch_x, -11), SOURCE_ID, TILE_ARCH_LINTEL)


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
