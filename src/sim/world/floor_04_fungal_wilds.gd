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


static func build_layout_cells() -> Dictionary:
	var solid_cells: Array[Vector2i] = []
	var solid_atlas: Array[Vector2i] = []
	var one_way_cells: Array[Vector2i] = []
	var one_way_atlas: Array[Vector2i] = []

	var add_solid: Callable = func(cell: Vector2i, atlas: Vector2i) -> void:
		solid_cells.append(cell)
		solid_atlas.append(atlas)

	var add_one_way_span: Callable = func(x_start: int, x_end_exclusive: int, y: int) -> void:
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
			one_way_cells.append(Vector2i(x, y))
			one_way_atlas.append(tile)

	# Ground floor spanning West Wing (-161..-15), Central Safe Hub (-14..-1), and East Wing (0..158).
	for x: int in range(-161, 159):
		var top_tile: Vector2i
		if x >= HUB_MIN_TILE_X and x < HUB_MAX_TILE_X:
			top_tile = TILE_HUB_TOP_B if (posmod(x, 3) == 1) else TILE_HUB_TOP_A
		else:
			top_tile = TILE_WILD_TOP_B if (posmod(x, 3) == 2) else TILE_WILD_TOP_A
		add_solid.call(Vector2i(x, 0), top_tile)
		add_solid.call(Vector2i(x, 1), TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)

	# Hard outer cavern walls (-5152 at tile -161 and +5056 at tile 158).
	for y: int in range(-15, 2):
		var wt: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		add_solid.call(Vector2i(-161, y), wt)
		add_solid.call(Vector2i(158, y), wt)

	# === WEST WING 1: WEEPING ROOT GROTTO (x = -2176..-448) ===
	for x: int in range(-24, -21):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	add_one_way_span.call(-48, -33, -6)
	for x: int in range(-44, -40):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	add_one_way_span.call(-58, -48, -4)
	for x: int in range(-59, -57):
		add_solid.call(Vector2i(x, -1), TILE_OUTCROP_TOP)
	add_solid.call(Vector2i(-60, -1), TILE_BEDROCK_B)
	add_solid.call(Vector2i(-60, -2), TILE_OUTCROP_TOP)
	for x: int in range(-66, -60):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -3), TILE_OUTCROP_TOP)
	for x: int in range(-68, -66):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	for x: int in range(-70, -68):
		add_solid.call(Vector2i(x, -1), TILE_OUTCROP_TOP)

	# === WEST WING 2: ANCIENT MYCELIUM HOLLOW (x = -5120..-2176) ===
	for x: int in range(-100, -98):
		add_solid.call(Vector2i(x, -1), TILE_OUTCROP_TOP)
	for x: int in range(-102, -100):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	for x: int in range(-111, -102):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -3), TILE_WILD_TOP_B if (posmod(x, 3) == 2) else TILE_WILD_TOP_A)
	for x: int in range(-113, -111):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	for x: int in range(-115, -113):
		add_solid.call(Vector2i(x, -1), TILE_OUTCROP_TOP)
	add_one_way_span.call(-148, -140, -6)
	add_one_way_span.call(-159, -150, -8)
	for x: int in range(-153, -151):
		add_solid.call(Vector2i(x, -1), TILE_OUTCROP_TOP)
	for x: int in range(-160, -153):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A if (posmod(x, 2) == 0) else TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_BEDROCK_B if (posmod(x, 2) == 0) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -3), TILE_OUTCROP_TOP)

	# === EAST WING 1: FUNGAL CANOPY & ANCIENT RUIN CAUSEWAY (x = 0..2336) ===
	for x: int in range(6, 9):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	add_one_way_span.call(10, 17, -3)
	add_one_way_span.call(4, 29, -6)
	add_one_way_span.call(19, 28, -9)
	add_solid.call(Vector2i(40, -1), TILE_OUTCROP_TOP)
	for x: int in range(41, 48):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_BEDROCK_B if (x % 2 == 0) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -3), TILE_OUTCROP_TOP)
	add_one_way_span.call(48, 71, -7)
	add_one_way_span.call(54, 60, -10)

	# === EAST WING 2: SUNLIT ROOT THRESHOLD (x = 2336..5056) ===
	add_solid.call(Vector2i(83, -1), TILE_OUTCROP_TOP)
	add_solid.call(Vector2i(90, -1), TILE_OUTCROP_TOP)
	for x: int in range(84, 90):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_B if (x % 2 == 1) else TILE_BEDROCK_A)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)
	add_one_way_span.call(101, 111, -4)
	add_one_way_span.call(112, 130, -7)
	add_one_way_span.call(123, 130, -9)
	add_solid.call(Vector2i(137, -1), TILE_OUTCROP_TOP)
	add_solid.call(Vector2i(144, -1), TILE_OUTCROP_TOP)
	for x: int in range(138, 144):
		add_solid.call(Vector2i(x, -1), TILE_BEDROCK_A if (x % 2 == 0) else TILE_BEDROCK_B)
		add_solid.call(Vector2i(x, -2), TILE_OUTCROP_TOP)

	return {
		"solid_cells": solid_cells,
		"solid_atlas": solid_atlas,
		"one_way_cells": one_way_cells,
		"one_way_atlas": one_way_atlas,
	}


func _populate_layout(force: bool) -> void:
	if _solid_layer == null or _one_way_layer == null:
		return
	if not force and not _solid_layer.get_used_cells().is_empty():
		return

	_solid_layer.clear()
	_one_way_layer.clear()
	if _backdrop_layer != null:
		_backdrop_layer.clear()

	var layout: Dictionary = build_layout_cells()
	var s_cells: Array[Vector2i] = layout["solid_cells"] as Array[Vector2i]
	var s_atlas: Array[Vector2i] = layout["solid_atlas"] as Array[Vector2i]
	for i: int in range(s_cells.size()):
		_solid_layer.set_cell(s_cells[i], SOURCE_ID, s_atlas[i])
	var o_cells: Array[Vector2i] = layout["one_way_cells"] as Array[Vector2i]
	var o_atlas: Array[Vector2i] = layout["one_way_atlas"] as Array[Vector2i]
	for i: int in range(o_cells.size()):
		_one_way_layer.set_cell(o_cells[i], SOURCE_ID, o_atlas[i])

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
