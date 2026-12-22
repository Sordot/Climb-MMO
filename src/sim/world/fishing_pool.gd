@tool
class_name FishingPool
extends Node2D
## Subterranean Fishing Pool prop (Slice 0.22).
## Pools never deplete; renders shaded carved stone basin (light_mask = 1) + frame-synced
## unshaded animated water shimmer (light_mask = 0, LIGHT_MODE_UNSHADED, 0 extra PointLight2Ds)
## and a compact Slice 0.14d [E] nameplate.

@export var pool_uid: String = "f1_pool_cistern"
@export var config: FishingPoolConfig
@export var interact_radius: float = 44.0

const MAX_INTERACT_DY: float = 44.0
const NAMEPLATE_Y: float = -28.0
const SPRITE_OFFSET: Vector2 = Vector2(0.0, -12.0)

@onready var _visuals: Node2D = $Visuals

var _base_sprite: AnimatedSprite2D = null
var _shimmer_sprite: AnimatedSprite2D = null
var _nameplate: WorldNameplate = null
var _local_tool_tier: int = -1
var _last_missing_tool: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return
	if Engine.is_editor_hint():
		return
	_setup_sprites()
	_setup_nameplate()


func _setup_sprites() -> void:
	if _visuals == null or config == null:
		return

	if not config.sprite_sheet_path.is_empty():
		var base_frames: SpriteFrames = AsepriteFramesCache.get_frames(config.sprite_sheet_path)
		if base_frames != null:
			_base_sprite = AnimatedSprite2D.new()
			_base_sprite.name = "PoolBaseSprite"
			_base_sprite.sprite_frames = base_frames
			_base_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_base_sprite.light_mask = 1
			_base_sprite.material = null
			_base_sprite.offset = SPRITE_OFFSET
			_visuals.add_child(_base_sprite)
			if base_frames.has_animation(&"idle"):
				_base_sprite.play(&"idle")

	if not config.shimmer_sheet_path.is_empty():
		var shim_frames: SpriteFrames = AsepriteFramesCache.get_frames(config.shimmer_sheet_path)
		if shim_frames != null:
			_shimmer_sprite = AnimatedSprite2D.new()
			_shimmer_sprite.name = "PoolShimmerSprite"
			_shimmer_sprite.sprite_frames = shim_frames
			_shimmer_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_shimmer_sprite.light_mask = 0
			_shimmer_sprite.material = LightTextureCache.get_unshaded_material()
			_shimmer_sprite.offset = SPRITE_OFFSET
			_visuals.add_child(_shimmer_sprite)
			if shim_frames.has_animation(&"idle"):
				_shimmer_sprite.play(&"idle")


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	var col: Color = config.pool_color.lightened(0.28) if config != null else Color(0.56, 0.88, 1.0, 1.0)
	_nameplate.configure(
		get_overhead_title(),
		NAMEPLATE_Y,
		col,
		Color(0.92, 0.98, 1.0, 1.0),
		"E",
		false
	)
	_refresh_nameplate_title(true)


func set_local_tool_tier(owned_tier: int) -> void:
	if _local_tool_tier == owned_tier:
		return
	_local_tool_tier = owned_tier
	if DisplayServer.get_name() == "headless":
		return
	_refresh_nameplate_title(false)


func _refresh_nameplate_title(force: bool) -> void:
	if _nameplate == null:
		return
	var req_tier: int = config.required_tool_tier if config != null else 0
	var missing_tool: bool = _local_tool_tier < req_tier
	if not force and missing_tool == _last_missing_tool:
		return
	_last_missing_tool = missing_tool
	var base_title: String = get_overhead_title()
	if missing_tool:
		var hint: String = ProfessionService.get_compact_tool_hint("fishing", req_tier)
		_nameplate.set_title("%s %s" % [base_title, hint], Color(0.95, 0.56, 0.48, 0.96))
	else:
		var col: Color = config.pool_color.lightened(0.28) if config != null else Color(0.56, 0.88, 1.0, 1.0)
		_nameplate.set_title(base_title, col)


func get_overhead_title() -> String:
	if config != null:
		if not config.short_label.is_empty():
			return config.short_label
		if not config.display_name.is_empty():
			return config.display_name
	return "Fishing Pool"


func get_bobber_world_pos() -> Vector2:
	return global_position + Vector2(0.0, -7.0)


func is_position_in_range(feet_pos: Vector2, extra_radius: float = 0.0) -> bool:
	return absf(feet_pos.x - global_position.x) <= (interact_radius + extra_radius) and absf(feet_pos.y - global_position.y) <= MAX_INTERACT_DY


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		_nameplate.set_proximity_state(alpha, focused, true)
