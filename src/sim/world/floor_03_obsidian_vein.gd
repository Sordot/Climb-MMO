@tool
class_name Floor03ObsidianVein
extends FloorBase
## Floor 3: Obsidian Vein (Lv 4-6) — 10,176 px Bidirectional Exploration Layout (Slice 0.17).
## x = -5120..-448: West Wing (West Prism Gallery, Miner Dobb's Ledge, Far West Vein Rim & Vault Loft).
## x = -448..0: Central Safe Zone Hub (Obsidian Camp with Assayer Kael & Descend to Floor 2).
## x = 0..5056: East Wing (East Crystal Terrace, Basalt Chasm Bridges, Obsidian Threshold, Sunken Den, & Floor 4 Portal).
## Geological rule: Every Iron Seam, Deep Cobalt Vein, and Lore Landmark sits strictly on solid physics_layer_0 bedrock.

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
		if get_node_or_null("Floor03SetDressing") == null:
			var dressing: Floor03SetDressing = Floor03SetDressing.new()
			dressing.name = "Floor03SetDressing"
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

	# Hard outer obsidian walls (-5152 at tile -161 and +5056 at tile 158).
	for y: int in range(-15, 2):
		var wt: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-161, y), SOURCE_ID, wt)
		_solid_layer.set_cell(Vector2i(158, y), SOURCE_ID, wt)

	# === WEST WING: OBSIDIAN PRISM GALLERIES (x = -5120..-448) ===
	# 1. Near West Vein (-1600..-448):
	# Solid basalt outcrop (-800..-672, top y = -64 -> f3_iron_w1 at -736, -64).
	for x: int in range(-25, -20):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	# Viper W1 (-1056) vertical-chase showcase shelf (-1248..-864, one-way y = -4, top -128 -> f3_moss_w1 at -1216, -128).
	_fill_one_way_span(-39, -27, -4)

	# 2. West Prism Gallery (-3072..-1600):
	# Step-stone (-1952..-1920, top y = -32) & solid stratified prism shelf (-2176..-1952, top y = -64 -> f3_cobalt_w1 & f3_resonant_geode).
	_solid_layer.set_cell(Vector2i(-60, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(-68, -60):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	# Viper W2 (-2592) vertical-chase shelf (-2784..-2400, one-way y = -4, top -128).
	_fill_one_way_span(-87, -75, -4)
	# Upper Prism Bridge (-2688..-2112, one-way y = -7, top -224 -> LadderWestPrism at -2304 tops out here; f3_moss_w2 at -2624, -224).
	_fill_one_way_span(-84, -66, -7)

	# 3. Miner Dobb's Ledge — Safe Field Alcove (-3680..-3200):
	# East steps (-3264..-3200 y=-32, -3328..-3264 y=-64), main terrace (-3616..-3328 y=-96 -> Dobb & f3_iron_w2), west step (-3680..-3616 y=-64).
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

	# 4. Far West Vein Rim & Prism Vault Loft (-5120..-3680):
	# Viper W3 (-4800) vertical-chase shelf (-4864..-4608, one-way y = -4, top -128).
	_fill_one_way_span(-152, -144, -4)
	# Timber Trestle (-4736..-4480, one-way y = -6, top -192 -> LadderWestVein at -4544 tops out here).
	_fill_one_way_span(-148, -140, -6)
	# High Prism Vault Loft (-5088..-4800, one-way y = -8, top -256 -> exact 64x64 jump from trestle to Cache #1 f3_cache_prism_loft).
	_fill_one_way_span(-159, -150, -8)
	# Solid western rimrock ledge (-5120..-4896, top y = -96 -> f3_cobalt_w2 & f3_collapsed_pillar; step at -4896..-4832 y=-32).
	for x: int in range(-153, -151):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(-160, -153):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_OUTCROP_SLAB)

	# === EAST WING: CRYSTAL TERRACE, BASALT CHASM, & OBSIDIAN THRESHOLD (x = 0..5056) ===
	# 1. East Vein Approach (0..1600):
	# Stepping ledge (256..352, one-way y = -2, top -64) -> Viper E1 (576) vertical-chase shelf (384..768, one-way y = -4, top -128).
	_fill_one_way_span(8, 11, -2)
	_fill_one_way_span(12, 24, -4)
	# Solid basalt outcrop (800..992, top y = -64 -> f3_iron_e1 at 896, -64; steps at 24 & 32).
	_solid_layer.set_cell(Vector2i(24, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	_solid_layer.set_cell(Vector2i(32, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(25, 32):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)

	# 2. East Crystal Terrace (1600..2336):
	# Solid terrace (1696..1952, tiles 53..61, top y = -64 -> f3_cobalt_e1 & f3_matriarch_scale; steps at 52 & 61).
	_solid_layer.set_cell(Vector2i(52, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	_solid_layer.set_cell(Vector2i(61, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(53, 61):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)
	# Viper E2 (2240) vertical-chase shelf (2048..2368, one-way y = -4, top -128 -> f3_moss_e2 at 2176, -128).
	_fill_one_way_span(64, 74, -4)

	# 3. Basalt Chasm Bridges & Vein Arch Loft (2336..3520):
	# Chasm Bridge West (2336..2784, one-way y = -7, top -224 -> LadderChasmWest at 2400 tops out here).
	_fill_one_way_span(73, 87, -7)
	# Chasm Bridge East (2848..3392, one-way y = -7, top -224 -> 64px jump; LadderChasmEast at 3200 tops out here; f3_moss_e3 at 3136, -224).
	_fill_one_way_span(89, 106, -7)
	# High Vein Arch Loft (2912..3104, one-way y = -9, top -288 -> unobstructed 64px jump up to Cache #2 f3_cache_vein_arch).
	_fill_one_way_span(91, 97, -9)
	# Solid basalt spur (3296..3456, tiles 103..108, top y = -64 -> f3_iron_e2 at 3376, -64; steps at 102 & 108).
	_solid_layer.set_cell(Vector2i(102, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	_solid_layer.set_cell(Vector2i(108, -1), SOURCE_ID, TILE_OUTCROP_SLAB)
	for x: int in range(103, 108):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_SLAB)

	# 4. Obsidian Threshold — Sunken Den & Floor 4 Ascent Dais (3520..5056):
	# Viper E3 (3616) vertical-chase shelf (3456..3840, one-way y = -4, top -128).
	_fill_one_way_span(108, 120, -4)

	# Decorative recessed obsidian stonework behind Obsidian Camp + twin carved archways at x = -448 (-14) and x = 0.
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
