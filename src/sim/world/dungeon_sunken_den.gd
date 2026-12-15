@tool
class_name DungeonSunkenDen
extends FloorBase
## Greybox 3-Player Instanced Mini-Dungeon: Sunken Den (Slice 0.5).
## Layout: Entrance Safe Alcove -> Trash Pull 1 -> Trash Pull 2 -> Arena Seal Barrier -> Boss Arena.

const SOURCE_ID: int = 0
const TILE_SOLID: Vector2i = Vector2i(0, 0)
const TILE_ONE_WAY: Vector2i = Vector2i(1, 0)

@export var rebuild_default_layout: bool = false:
	set(value):
		if value:
			_populate_layout(true)

@onready var _solid_layer: TileMapLayer = $SolidTerrainLayer
@onready var _one_way_layer: TileMapLayer = $OneWayPlatformsLayer
@onready var _arena_barrier_body: StaticBody2D = get_node_or_null("ArenaBarrier") as StaticBody2D
@onready var _arena_barrier_col: CollisionShape2D = get_node_or_null("ArenaBarrier/CollisionShape2D") as CollisionShape2D
@onready var _arena_barrier_visual: ColorRect = get_node_or_null("ArenaBarrier/BarrierVisual") as ColorRect
@onready var _post_boss_portal: ZonePortal = get_node_or_null("Portals/PostBossReturnPortal") as ZonePortal


func _ready() -> void:
	super()
	_populate_layout(false)
	set_arena_sealed(false)
	set_boss_defeated(false)


func set_arena_sealed(sealed: bool) -> void:
	if _arena_barrier_col != null:
		_arena_barrier_col.set_deferred(&"disabled", not sealed)
	if _arena_barrier_visual != null and DisplayServer.get_name() != "headless":
		_arena_barrier_visual.visible = sealed
	if _arena_barrier_body != null:
		_arena_barrier_body.visible = sealed


func set_boss_defeated(defeated: bool) -> void:
	if _post_boss_portal != null:
		_post_boss_portal.visible = defeated


func _populate_layout(force: bool) -> void:
	if _solid_layer == null or _one_way_layer == null:
		return
	if not force and not _solid_layer.get_used_cells().is_empty():
		return

	_solid_layer.clear()
	_one_way_layer.clear()

	# Continuous obsidian floor from Entrance Alcove (x = -14) through Boss Arena (x = 64).
	for x: int in range(-14, 65):
		_solid_layer.set_cell(Vector2i(x, 0), SOURCE_ID, TILE_SOLID)
		_solid_layer.set_cell(Vector2i(x, 1), SOURCE_ID, TILE_SOLID)

	# Hard dungeon boundary walls.
	for y: int in range(-13, 2):
		_solid_layer.set_cell(Vector2i(-14, y), SOURCE_ID, TILE_SOLID)
		_solid_layer.set_cell(Vector2i(64, y), SOURCE_ID, TILE_SOLID)

	# Trash Pull 1 platform (x = 5..13, Tier 1 -> y = -3).
	for x: int in range(5, 14):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)

	# Trash Pull 2 multi-tier ledges (Tier 1 x = 21..33, Tier 2 x = 23..31, ladder at x = 27).
	for x: int in range(21, 34):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)
	for x: int in range(23, 32):
		_one_way_layer.set_cell(Vector2i(x, -6), SOURCE_ID, TILE_ONE_WAY)

	# Boss Arena (x = 38..63): 2 tactical one-way platforms for spacing/dodging Seismic Shockwaves.
	for x: int in range(42, 49):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)
	for x: int in range(53, 60):
		_one_way_layer.set_cell(Vector2i(x, -3), SOURCE_ID, TILE_ONE_WAY)
