@tool
class_name CraftingStation
extends Node2D
## Sanctuary Workshop & field crafting station prop (Slice 0.21).
## Renders shaded pixel-art base (light_mask = 1), optional unshaded animated emissive
## + lightweight shared additive halo (0 extra PointLight2Ds), and Slice 0.14d compact [E] nameplate.

@export var station_id: String = "anvil"
@export var profession_id: String = "smithing"
@export var display_name: String = "Forge & Anvil"
@export var short_label: String = "Forge & Anvil"
@export var sprite_sheet_path: String = "res://assets/sprites/props/station_anvil.png"
@export var emissive_sheet_path: String = ""
@export var halo_color: Color = Color(0.0, 0.0, 0.0, 0.0)
@export var halo_offset: Vector2 = Vector2(0.0, -22.0)
@export var halo_scale: float = 0.28
@export var interact_radius: float = 38.0
@export var sprite_offset: Vector2 = Vector2(0.0, -20.0)

const MAX_INTERACT_DY: float = 44.0
const NAMEPLATE_Y: float = -46.0

@onready var _visuals: Node2D = $Visuals

var _base_anim_sprite: AnimatedSprite2D = null
var _base_static_sprite: Sprite2D = null
var _emissive_sprite: AnimatedSprite2D = null
var _halo_sprite: Sprite2D = null
var _nameplate: WorldNameplate = null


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
	if _visuals == null:
		return

	if not sprite_sheet_path.is_empty():
		var frames: SpriteFrames = AsepriteFramesCache.get_frames(sprite_sheet_path)
		if frames != null:
			_base_anim_sprite = AnimatedSprite2D.new()
			_base_anim_sprite.name = "StationAnimSprite"
			_base_anim_sprite.sprite_frames = frames
			_base_anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_base_anim_sprite.light_mask = 1
			_base_anim_sprite.material = null
			_base_anim_sprite.offset = sprite_offset
			_visuals.add_child(_base_anim_sprite)
			if frames.has_animation(&"idle"):
				_base_anim_sprite.play(&"idle")
		elif ResourceLoader.exists(sprite_sheet_path):
			var tex: Texture2D = ResourceLoader.load(sprite_sheet_path) as Texture2D
			if tex != null:
				_base_static_sprite = Sprite2D.new()
				_base_static_sprite.name = "StationStaticSprite"
				_base_static_sprite.texture = tex
				_base_static_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				_base_static_sprite.light_mask = 1
				_base_static_sprite.material = null
				_base_static_sprite.offset = sprite_offset
				_visuals.add_child(_base_static_sprite)

	if not emissive_sheet_path.is_empty():
		var em_frames: SpriteFrames = AsepriteFramesCache.get_frames(emissive_sheet_path)
		if em_frames != null:
			_emissive_sprite = AnimatedSprite2D.new()
			_emissive_sprite.name = "StationEmissiveSprite"
			_emissive_sprite.sprite_frames = em_frames
			_emissive_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_emissive_sprite.light_mask = 0
			_emissive_sprite.material = LightTextureCache.get_unshaded_material()
			_emissive_sprite.offset = sprite_offset
			_visuals.add_child(_emissive_sprite)
			if em_frames.has_animation(&"idle"):
				_emissive_sprite.play(&"idle")

	if halo_color.a > 0.01:
		_halo_sprite = Sprite2D.new()
		_halo_sprite.name = "StationHalo"
		_halo_sprite.texture = LightTextureCache.get_radial_light()
		_halo_sprite.material = LightTextureCache.get_unshaded_additive_material()
		_halo_sprite.light_mask = 0
		_halo_sprite.modulate = halo_color
		_halo_sprite.position = halo_offset
		_halo_sprite.scale = Vector2(halo_scale, halo_scale)
		_halo_sprite.z_index = -1
		_visuals.add_child(_halo_sprite)


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	_nameplate.configure(
		get_overhead_title(),
		NAMEPLATE_Y,
		Color(0.96, 0.88, 0.68, 1.0),
		Color(1.0, 0.96, 0.82, 1.0),
		"E",
		false
	)


func get_overhead_title() -> String:
	return short_label if not short_label.is_empty() else display_name


func is_position_in_range(feet_pos: Vector2, extra_radius: float = 0.0) -> bool:
	return absf(feet_pos.x - global_position.x) <= (interact_radius + extra_radius) and absf(feet_pos.y - global_position.y) <= MAX_INTERACT_DY


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		_nameplate.set_proximity_state(alpha, focused, true)
