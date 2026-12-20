@tool
class_name Floor02EchoingCaverns
extends FloorBase
## Floor 2: Echoing Caverns (Lv 3-4) — 10,176 px Bidirectional Exploration Layout (Slice 0.16).
## x = -5120..-448: West Wing (Echoing Threshold, Stalactite Gallery, Cartographer's Perch, Guano Roost Abyss).
## x = -448..0: Central Safe Zone Hub (Arrival Camp with Camp Chef Bramble & Descend to Floor 1).
## x = 0..5056: East Wing (Shale Shelf Approach, Stretcher Refuge, Echoing Fissures, Whispering Chasm & Floor 4 Dais).
## Geological rule: Every Iron Seam and Lore Landmark sits strictly on solid physics_layer_0 rock terrain.

const SOURCE_ID: int = 0
const HUB_MIN_TILE_X: int = -14
const HUB_MAX_TILE_X: int = 0

# Row 0 (solid physics_layer_0):
const TILE_HUB_TOP_A: Vector2i = Vector2i(0, 0)
const TILE_HUB_TOP_B: Vector2i = Vector2i(1, 0)
const TILE_WILD_TOP_A: Vector2i = Vector2i(2, 0)
const TILE_WILD_TOP_B: Vector2i = Vector2i(3, 0)
const TILE_BEDROCK_A: Vector2i = Vector2i(4, 0)
const TILE_BEDROCK_B: Vector2i = Vector2i(5, 0)
const TILE_WALL_PILLAR: Vector2i = Vector2i(6, 0)
const TILE_OUTCROP_SLAB: Vector2i = Vector2i(7, 0)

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

	# Ground floor spanning West Wing (-161..-15), Central Safe Hub (-14..-1), and East Wing (0..158).
	for x: int in range(-161, 159):
		var top_tile: Vector2i
		if x >= HUB_MIN_TILE_X and x < HUB_MAX_TILE_X:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 3) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WILD_TOP_B if (posmod(x, 3) == 1) else TILE_WILD_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)

	# Hard outer cavern walls (-5152 at tile -161 and +5056 at tile 158).
	for y: int in range(-15, 2):
		var wt: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-161, y), SOURCE_ID, wt)
		_solid_layer.set_cell(Vector2i(158, y), SOURCE_ID, wt)

	# === WEST WING: WEST ROOSTING VAULTS (x = -5120..-448) ===
	# 1. Echoing Threshold (-1600..-448):
	# Solid limestone outcrop (-800..-672, top y = -64 -> f2_iron_w1 at -736, -64).
	for x: int in range(-25, -20):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	# Rope-bridge perch (-1280..-928, one-way y = -4, top -128).
	_fill_one_way_span(-40, -29, -4)

	# 2. Stalactite Gallery (-3072..-1600):
	# Step-stone (-1952..-1920, top y = -32) & solid stratified shelf (-2176..-1952, top y = -64 -> f2_iron_w2 & f2_surveyor_elevation).
	_solid_layer.set_cell(Vector2i(-60, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(-68, -60):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	# Upper Roost Rope-Bridge (-2688..-2112, one-way y = -7, top -224 -> LadderWestRoost at -2304 tops out here).
	_fill_one_way_span(-84, -66, -7)

	# 3. Cartographer's Perch — Safe Field Alcove (-3648..-3072):
	# East step (-3264..-3200, y = -32), mid step (-3328..-3264, y = -64), main terrace (-3616..-3328, y = -96 -> Orla & f2_iron_w3), west step (-3680..-3616, y = -64).
	for x: int in range(-102, -100):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(-104, -102):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(-113, -104):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WILD_TOP_B if (posmod(x, 3) == 1) else TILE_WILD_TOP_A)
	for x: int in range(-115, -113):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)

	# 4. Guano Roost Abyss & Dead-End Vault (-5120..-3648):
	# Timber Trestle (-4736..-4480, one-way y = -6, top -192 -> LadderWestVault at -4544 tops out here).
	# Guardrail: Extended west edge to -4736 so diagonal jump to High Guano Vault Loft (-4800, -256) is exact 64px horiz + 64px vert!
	_fill_one_way_span(-148, -140, -6)
	# High Guano Vault Loft (-5088..-4800, one-way y = -8, top -256 -> Cache #1 f2_cache_roost_vault, zero solid ceiling lips).
	_fill_one_way_span(-159, -150, -8)
	# Solid western bedrock ledge below (-5120..-4896, top y = -96 -> f2_guano_overlook & f2_iron_w4; step at -4896..-4832, y = -32).
	for x: int in range(-153, -151):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(-160, -153):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_OUTCROP_SLAB)

	# === EAST WING: EAST SHALE FISSURES (x = 0..5056) ===
	# 1. Shale Shelf Approach (0..1536):
	# Stepping ledge (256..352, one-way y = -2, top -64) -> Timber Catwalk (384..768, one-way y = -5, top -160).
	_fill_one_way_span(8, 11, -2)
	_fill_one_way_span(12, 24, -5)
	# Solid shale outcrop (800..992, top y = -64 -> f2_iron_e1 at 896, -64; steps at 24 & 32).
	_solid_layer.set_cell(Vector2i(24, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	_solid_layer.set_cell(Vector2i(32, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(25, 32):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	# Mid-east approach ledge (1056..1184, one-way y = -5, top -160 -> LadderEastShale at 1120 tops out here).
	_fill_one_way_span(33, 37, -5)

	# 2. Stretcher Refuge — Safe Field Alcove (1536..2176):
	# West steps (50..51 y=-32, 52..53 y=-64), main refuge (54..62 -> 1728..1984, top y = -96 -> Scout Taren & Stretcher), east step (63..64 y=-64).
	for x: int in range(50, 52):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(52, 54):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(54, 63):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WILD_TOP_B if (x % 3 == 1) else TILE_WILD_TOP_A)
	for x: int in range(63, 65):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)

	# 3. Echoing Fissures & Rope-Bridge Crossing (2176..3840):
	# Rope-Bridge West (2176..2752, one-way y = -7, top -224 -> LadderFissureWest at 2240 tops out here).
	_fill_one_way_span(68, 86, -7)
	# Rope-Bridge East (2816..3392, one-way y = -7, top -224 -> 64px jump from West bridge; LadderFissureEast at 3360 tops out here).
	_fill_one_way_span(88, 106, -7)
	# High Fissure Crown Loft (2912..3104, one-way y = -9, top -288 -> unobstructed 64px jump up to Cache #2 f2_cache_fissure_crown).
	_fill_one_way_span(91, 97, -9)
	# Solid shale spur beneath bridge gap (2688..2848, top y = -64 -> f2_iron_e2 at 2768, -64).
	for x: int in range(84, 90):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)

	# 4. Whispering Chasm & Floor 4 Ascent Dais (3840..5056):
	# High chasm overlook ledge (3680..3968, one-way y = -5, top -160).
	_fill_one_way_span(115, 124, -5)
	# Solid Whispering Ascent Bluff (4640..4832, top y = -64 -> f2_iron_e3 & f2_whispering_fissure; steps at 144 & 152).
	_solid_layer.set_cell(Vector2i(144, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	_solid_layer.set_cell(Vector2i(152, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(145, 152):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)

	# Decorative recessed limestone stonework behind Arrival Camp + twin carved archways at x = -448 (-14) and x = 0.
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(HUB_MIN_TILE_X, HUB_MAX_TILE_X):
				for y: int in range(-7, 0):
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if (posmod(x * 3 + y * 5, 5) == 0) else TILE_BACKWALL_A)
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
