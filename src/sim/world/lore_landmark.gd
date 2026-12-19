@tool
class_name LoreLandmark
extends Node2D
## Inspectable World Landmark / Lore Tablet (Slice 0.14 -> 0.14d compact inline nameplate).
## Shaded stone/prop base (light_mask = 1) + optional unshaded rune/flame overlay (light_mask = 0)
## + lightweight shared additive halo (0 extra PointLight2Ds). Opens NpcDialoguePanel in read-only lore mode.

@export var landmark_id: String = "f1_sanctuary_waystone"
@export var config: LoreLandmarkConfig
@export var interact_radius: float = 56.0

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _base_sprite: Sprite2D = null
var _glow_sprite: Sprite2D = null
var _halo_sprite: Sprite2D = null
var _nameplate: WorldNameplate = null
var _discovered: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if config == null and not landmark_id.is_empty():
		config = LandmarkRegistry.get_landmark(landmark_id)
	if config != null:
		landmark_id = config.landmark_id
		interact_radius = config.interact_radius

	if Engine.is_editor_hint():
		if _name_label != null and config != null:
			_name_label.text = get_overhead_title()
		if _prompt_label != null:
			_prompt_label.text = "[E] Inspect"
		return

	_setup_visuals()
	_setup_nameplate()

	if _name_label != null:
		_name_label.visible = false
	if _prompt_label != null:
		_prompt_label.visible = false


func _setup_visuals() -> void:
	if _visuals == null or config == null:
		return

	var base_tex: Texture2D = _load_tex(config.base_texture_path)
	if base_tex == null:
		return

	var fallback: Node = _visuals.get_node_or_null("FallbackRect")
	if fallback is CanvasItem:
		(fallback as CanvasItem).visible = false

	# Shared additive unshaded halo (light_mask = 0, 0 extra PointLight2Ds).
	_halo_sprite = Sprite2D.new()
	_halo_sprite.name = "RuneHalo"
	_halo_sprite.texture = LightTextureCache.get_radial_light()
	_halo_sprite.position = Vector2(0.0, config.sprite_offset.y)
	var hscale: float = clampf(absf(config.sprite_offset.y) / 36.0, 0.55, 1.35)
	_halo_sprite.scale = Vector2(hscale, hscale)
	_halo_sprite.modulate = Color(config.halo_color.r, config.halo_color.g, config.halo_color.b, 0.22)
	_halo_sprite.light_mask = 0
	_halo_sprite.material = LightTextureCache.get_unshaded_additive_material()
	_halo_sprite.z_index = -2
	_visuals.add_child(_halo_sprite)

	_base_sprite = Sprite2D.new()
	_base_sprite.name = "LandmarkBase"
	_base_sprite.texture = base_tex
	_base_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_sprite.light_mask = 1
	_base_sprite.material = null
	_base_sprite.offset = config.sprite_offset
	_visuals.add_child(_base_sprite)
	_visuals.move_child(_base_sprite, 0)

	var glow_tex: Texture2D = _load_tex(config.glow_texture_path)
	if glow_tex != null:
		_glow_sprite = Sprite2D.new()
		_glow_sprite.name = "LandmarkGlow"
		_glow_sprite.texture = glow_tex
		_glow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_glow_sprite.light_mask = 0
		_glow_sprite.material = LightTextureCache.get_unshaded_material()
		_glow_sprite.offset = config.sprite_offset
		_visuals.add_child(_glow_sprite)


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	var anchor_y: float = (config.sprite_offset.y * 2.0 - 4.0) if config != null else -52.0
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	_nameplate.configure(
		get_overhead_title(),
		anchor_y,
		Color(0.76, 0.92, 1.0, 1.0),
		Color(0.92, 0.99, 1.0, 1.0),
		"E",
		false
	)


func _load_tex(tex_path: String) -> Texture2D:
	if tex_path.is_empty():
		return null
	if ResourceLoader.exists(tex_path):
		var res: Resource = ResourceLoader.load(tex_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(tex_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func get_landmark_id() -> String:
	if config != null and not config.landmark_id.is_empty():
		return config.landmark_id
	return landmark_id


func get_overhead_title() -> String:
	if config != null:
		if not config.short_label.is_empty():
			return config.short_label
		if not config.title.is_empty():
			return config.title
	return "Landmark"


func set_discovered(discovered: bool) -> void:
	if _discovered == discovered:
		return
	_discovered = discovered
	if _nameplate != null and DisplayServer.get_name() != "headless":
		var col: Color = Color(0.70, 0.84, 0.94, 1.0) if _discovered else Color(0.76, 0.92, 1.0, 1.0)
		_nameplate.set_title(get_overhead_title(), col)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 52.0


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		_nameplate.set_proximity_state(alpha, focused, true)


func set_prompt_visible(show_prompt: bool) -> void:
	set_nameplate_state(1.0 if show_prompt else 0.0, show_prompt)
