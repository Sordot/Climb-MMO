@tool
class_name Floor04FungalWilds
extends FloorBase
## Floor 4: Fungal Wilds (Lv 5-8) — 10,176 px Bidirectional Exploration Layout (Slice 0.18).
## x = -5120..-2112: Ancient Mycelium Hollow (Root-Seer Senna's Terrace, Hollow Ladder, High Mycelium Loft).
## x = -2112..-448: Weeping Root Grotto (Grotto Ladder, Glowing Fungal Monolith Ridge, Viper Shelf).
## x = -448..0: Central Safe Zone Hub (Arrival Camp with Field Mycologist Lyra & Descend to Floor 3).
## x = 0..2336: Fungal Canopy & Ancient Ruin Causeway (Prospector Bram's Refuge, Ruined Crown Arch).
## x = 2336..5056: Sunlit Root Threshold (Cobalt Spur, Viper Shelf, Sunlit Root Gallery, Rift & Sealed Floor 5 Gate).
## Geological rule: Every Deep Cobalt Vein and Lore Landmark sits strictly on solid physics_layer_0 rock terrain.

const SOURCE_ID: int = 0
const HUB_MIN_TILE_X: int = -14
const HUB_MAX_TILE_X: int = 0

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
		if get_node_or_null("Floor04SetDressing") == null:
			var dressing: Floor04SetDressing = Floor04SetDressing.new()
			dressing.name = "Floor04SetDressing"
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
			top_tile = TILE_WILD_TOP_B if (posmod(x, 3) == 2) else TILE_WILD_TOP_A
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, top_tile)
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)

	# Hard outer cavern walls (-5152 at tile -161 and +5056 at tile 158).
	for y: int in range(-15, 2):
		var wt: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		_solid_layer.set_cell(Vector2i(-161, y), SOURCE_ID, wt)
		_solid_layer.set_cell(Vector2i(158, y), SOURCE_ID, wt)

	# === WEST WING 1: WEEPING ROOT GROTTO (x = -2176..-448) ===
	# Solid fungal bedrock ledge just west of Arrival Camp arch (-768..-672, top y = -64 -> Sporecap).
	for x: int in range(-24, -21):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)

	# Overgrown Root Shelf (one-way y = -6, top -192 -> Grotto Ladder at x = -1168 tops out here).
	_fill_one_way_span(-48, -33, -6)

	# Solid mossy bedrock knoll (-1408..-1280, top y = -64 -> Deep Cobalt Vein f4_cobalt_w1).
	for x: int in range(-44, -40):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)

	# ViperCampW1 (-1728) vertical-chase shelf (-1856..-1536, one-way y = -4, top -128).
	_fill_one_way_span(-58, -48, -4)

	# Glowing Fungal Monolith Ridge (-2176..-1824): stepped cleanly on BOTH sides for westward traversal!
	# East steps (-59..-58, y=-32) & (-60, y=-64), Ridge (-66..-60, top y=-96 -> f4_fungal_monolith), West steps (-67..-68, y=-64) & (-69..-70, y=-32).
	for x: int in range(-59, -57):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	_solid_layer.set_cell(Vector2i(-60, -1), SOURCE_ID, TILE_BEDROCK_B)
	_solid_layer.set_cell(Vector2i(-60, -2), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-66, -60):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-68, -66):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-70, -68):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_TOP)

	# === WEST WING 2: ANCIENT MYCELIUM HOLLOW (x = -5120..-2176) ===
	# Root-Seer Senna's Safe Sanctuary Terrace (-3552..-3264, tiles -111..-102, top y = -96 -> Senna & f4_cobalt_w2).
	for x: int in range(-100, -98):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-102, -100):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-111, -102):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_WILD_TOP_B if (posmod(x, 3) == 2) else TILE_WILD_TOP_A)
	for x: int in range(-113, -111):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-115, -113):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_TOP)

	# West Hollow Root Trestle (-4736..-4480, one-way y = -6, top -192 -> LadderWestHollow at -4544 tops out here).
	_fill_one_way_span(-148, -140, -6)
	# High Mycelium Loft (-5088..-4800, one-way y = -8, top -256 -> exact 64x64 jump from trestle to Cache #1 f4_cache_mycelium_loft).
	_fill_one_way_span(-159, -150, -8)
	# Solid Far-West Rootwall Bluff (-5120..-4896, top y = -96 -> f4_cobalt_w3; step at -4896..-4832, y = -32).
	for x: int in range(-153, -151):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(-160, -153):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_OUTCROP_TOP)

	# === EAST WING 1: FUNGAL CANOPY & ANCIENT RUIN CAUSEWAY (x = 0..2336) ===
	# Raised solid fungal stone outcrop (x = 192..288, top y = -64 -> Deep Cobalt Vein f4_cobalt_e1).
	for x: int in range(6, 9):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)
	# Tier 1 fungal shelf (x = 320..544, top y = -96).
	_fill_one_way_span(10, 17, -3)
	# Upper Fungal Canopy (x = 128..928, top y = -192 -> LadderCanopy at x = 160 tops out here).
	_fill_one_way_span(4, 29, -6)
	# High Canopy Perch (x = 608..896, top y = -288 -> Sporecap).
	_fill_one_way_span(19, 28, -9)

	# Solid stone step-up ramp (x = 1280..1312, top y = -32) onto Prospector's Refuge.
	_solid_layer.set_cell(Vector2i(40, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	# Widened Solid Stone Refuge (x = 1312..1536, top y = -96 -> Deep Cobalt Vein at 1352 & Prospector Bram at 1464).
	for x: int in range(41, 48):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 0) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_OUTCROP_TOP)

	# Broken Ruin Causeway (x = 1536..2272, top y = -224 -> Ladders at 1568 & 2208).
	_fill_one_way_span(48, 71, -7)
	# Ruined Crown Arch (x = 1728..1920, top y = -320 -> Cache #2 f4_cache_causeway).
	_fill_one_way_span(54, 60, -10)

	# === EAST WING 2: SUNLIT ROOT THRESHOLD (x = 2336..5056) ===
	# Solid Cobalt Spur (2688..2880, tiles 84..90, top y = -64 -> f4_cobalt_e3; steps at 83 & 90).
	_solid_layer.set_cell(Vector2i(83, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	_solid_layer.set_cell(Vector2i(90, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(84, 90):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)

	# ViperCampE1 (3392) vertical-chase shelf (3232..3552, one-way y = -4, top -128).
	_fill_one_way_span(101, 111, -4)

	# Sunlit Root Gallery (3584..4160, one-way y = -7, top -224 -> LadderSunlitEast at 3648 tops out here; f4_spore_e4 at 3776, -224).
	_fill_one_way_span(112, 130, -7)
	# High Sunlit Crown Loft (3936..4160, one-way y = -9, top -288 -> unobstructed 64px vertical jump to Cache #3 f4_cache_sunlit_crown).
	_fill_one_way_span(123, 130, -9)

	# Solid Sunlit Root Terrace (4416..4608, tiles 138..144, top y = -64 -> f4_cobalt_e4 & f4_sunlit_root_rift; steps at 137 & 144).
	_solid_layer.set_cell(Vector2i(137, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	_solid_layer.set_cell(Vector2i(144, -1), SOURCE_ID, TILE_OUTCROP_TOP)
	for x: int in range(138, 144):
		_solid_layer.set_cell(Vector2i(x, -1), SOURCE_ID, TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		_solid_layer.set_cell(Vector2i(x, -2), SOURCE_ID, TILE_OUTCROP_TOP)

	# Decorative recessed damp stonework behind Arrival Camp + twin root-carved archways at x = -448 (-14) and x = 0.
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(HUB_MIN_TILE_X, HUB_MAX_TILE_X):
				for y: int in range(-7, 0):
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if (posmod(x * 3 + y * 5, 5) == 0) else TILE_BACKWALL_A)
			for arch_x: int in [HUB_MIN_TILE_X, HUB_MAX_TILE_X]:
				for y: int in range(-7, 0):
					_backdrop_layer.set_cell(Vector2i(arch_x, y), SOURCE_ID, TILE_ARCH_PILLAR)
				_backdrop_layer.set_cell(Vector2i(arch_x, -8), SOURCE_ID, TILE_ARCH_LINTEL)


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
