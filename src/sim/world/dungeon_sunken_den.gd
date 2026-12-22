@tool
class_name DungeonSunkenDen
extends FloorBase
## 3-Player Instanced Mini-Dungeon: Sunken Den (Volcanic Basalt Art Pass — Slice 0.9 M2).
## Exact tile collision geometry is identical to Slice 0.5 with zero physics drift.

const SOURCE_ID: int = 0
const TILE_FLOOR_A: Vector2i = Vector2i(0, 0)
const TILE_FLOOR_B: Vector2i = Vector2i(1, 0)
const TILE_BOSS_A: Vector2i = Vector2i(2, 0)
const TILE_BOSS_B: Vector2i = Vector2i(3, 0)
const TILE_BEDROCK_A: Vector2i = Vector2i(4, 0)
const TILE_BEDROCK_B: Vector2i = Vector2i(5, 0)
const TILE_WALL_PILLAR: Vector2i = Vector2i(6, 0)
const TILE_ONEWAY_LEFT: Vector2i = Vector2i(0, 1)
const TILE_ONEWAY_MID_A: Vector2i = Vector2i(1, 1)
const TILE_ONEWAY_MID_B: Vector2i = Vector2i(2, 1)
const TILE_ONEWAY_RIGHT: Vector2i = Vector2i(3, 1)
const TILE_BACKWALL_A: Vector2i = Vector2i(4, 1)
const TILE_BACKWALL_B: Vector2i = Vector2i(5, 1)
const TILE_GATE_PILLAR: Vector2i = Vector2i(6, 1)
const TILE_GATE_LINTEL: Vector2i = Vector2i(7, 1)
const ARENA_BARRIER_TEX_PATH: String = "res://assets/sprites/props/arena_barrier_tile.png"

@export var rebuild_default_layout: bool = false:
	set(value):
		if value:
			_populate_layout(true)

@onready var _backdrop_layer: TileMapLayer = get_node_or_null("BackdropTilesLayer") as TileMapLayer
@onready var _solid_layer: TileMapLayer = $SolidTerrainLayer
@onready var _one_way_layer: TileMapLayer = $OneWayPlatformsLayer
@onready var _arena_barrier_body: StaticBody2D = get_node_or_null("ArenaBarrier") as StaticBody2D
@onready var _arena_barrier_col: CollisionShape2D = get_node_or_null("ArenaBarrier/CollisionShape2D") as CollisionShape2D
@onready var _arena_barrier_visual: ColorRect = get_node_or_null("ArenaBarrier/BarrierVisual") as ColorRect
@onready var _post_boss_portal: ZonePortal = get_node_or_null("Portals/PostBossReturnPortal") as ZonePortal
var _arena_barrier_sprite: Sprite2D = null


func _ready() -> void:
	super()
	_populate_layout(false)
	_setup_arena_barrier_visual()
	if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		if get_node_or_null("DungeonSunkenDenSetDressing") == null:
			var dressing: DungeonSunkenDenSetDressing = DungeonSunkenDenSetDressing.new()
			dressing.name = "DungeonSunkenDenSetDressing"
			add_child(dressing)
	set_arena_sealed(false)
	set_boss_defeated(false)


func _setup_arena_barrier_visual() -> void:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless" or _arena_barrier_body == null:
		return
	var tex: Texture2D = null
	if ResourceLoader.exists(ARENA_BARRIER_TEX_PATH):
		var res: Resource = ResourceLoader.load(ARENA_BARRIER_TEX_PATH)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(ARENA_BARRIER_TEX_PATH)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex == null:
		return
	_arena_barrier_sprite = Sprite2D.new()
	_arena_barrier_sprite.name = "BarrierRunicSprite"
	_arena_barrier_sprite.texture = tex
	_arena_barrier_sprite.centered = true
	_arena_barrier_sprite.position = Vector2(0.0, -192.0)
	_arena_barrier_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arena_barrier_sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_arena_barrier_sprite.region_enabled = true
	_arena_barrier_sprite.region_rect = Rect2(0.0, 0.0, 24.0, 384.0)
	_arena_barrier_sprite.light_mask = 0
	_arena_barrier_sprite.material = LightTextureCache.get_unshaded_material()
	_arena_barrier_body.add_child(_arena_barrier_sprite)
	if _arena_barrier_visual != null:
		_arena_barrier_visual.visible = false


func set_arena_sealed(sealed: bool) -> void:
	if _arena_barrier_col != null:
		_arena_barrier_col.set_deferred(&"disabled", not sealed)
	if DisplayServer.get_name() != "headless":
		if _arena_barrier_sprite != null:
			_arena_barrier_sprite.visible = sealed
			if _arena_barrier_visual != null:
				_arena_barrier_visual.visible = false
		elif _arena_barrier_visual != null:
			_arena_barrier_visual.visible = sealed
	if _arena_barrier_body != null:
		_arena_barrier_body.visible = sealed


func set_boss_defeated(defeated: bool) -> void:
	if _post_boss_portal != null:
		_post_boss_portal.visible = defeated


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

	# Continuous volcanic basalt floor from Entrance Alcove (x = -14) through Boss Arena (x = 64).
	for x: int in range(-14, 65):
		var top_tile: Vector2i
		if x >= 38:
			top_tile = TILE_BOSS_B if (posmod(x, 3) == 1) else TILE_BOSS_A
		else:
			top_tile = TILE_FLOOR_B if (posmod(x, 4) == 1) else TILE_FLOOR_A
		add_solid.call(Vector2i(x, 0), top_tile)
		add_solid.call(Vector2i(x, 1), TILE_BEDROCK_B if (posmod(x, 2) == 1) else TILE_BEDROCK_A)

	# Hard dungeon boundary walls.
	for y: int in range(-13, 2):
		var wt: Vector2i = TILE_BEDROCK_A if y == 1 else TILE_WALL_PILLAR
		add_solid.call(Vector2i(-14, y), wt)
		add_solid.call(Vector2i(64, y), wt)

	# Exact existing one-way ledges (zero collision drift).
	add_one_way_span.call(5, 14, -3)
	add_one_way_span.call(21, 34, -3)
	add_one_way_span.call(23, 32, -6)
	add_one_way_span.call(42, 49, -3)
	add_one_way_span.call(53, 60, -3)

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

	# Decorative recessed stonework for Entrance Alcove & Boss Arena (client-only visuals).
	if _backdrop_layer != null:
		if DisplayServer.get_name() == "headless":
			_backdrop_layer.visible = false
		else:
			_backdrop_layer.visible = true
			for x: int in range(-13, -1):
				for y: int in range(-7, 0):
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if (posmod(x * 3 + y * 5, 7) == 0) else TILE_BACKWALL_A)
			for x: int in range(38, 64):
				for y: int in range(-8, 0):
					_backdrop_layer.set_cell(Vector2i(x, y), SOURCE_ID, TILE_BACKWALL_B if (posmod(x * 5 + y * 3, 6) == 0) else TILE_BACKWALL_A)
			# Carved obsidian boss gate pillar at ArenaBarrier (x = 38 -> 1216px).
			for y: int in range(-7, 0):
				_backdrop_layer.set_cell(Vector2i(38, y), SOURCE_ID, TILE_GATE_PILLAR)
			_backdrop_layer.set_cell(Vector2i(38, -8), SOURCE_ID, TILE_GATE_LINTEL)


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
