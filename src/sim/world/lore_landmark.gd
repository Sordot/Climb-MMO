@tool
class_name LoreLandmark
extends Node2D
## Inspectable World Landmark / Lore Tablet (Slice 0.14).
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

	if not Engine.is_editor_hint():
		_setup_visuals()

	if _name_label != null and config != null:
		_name_label.text = config.title
		var top_y: float = config.sprite_offset.y * 2.0 - 16.0
		_name_label.offset_top = top_y
		_name_label.offset_bottom = top_y + 16.0
		if not Engine.is_editor_hint():
			UiThemeFactory.apply_hud_outline(_name_label, 2)
			_name_label.modulate = Color(0.74, 0.90, 1.0, 0.96)
	if _prompt_label != null:
		var p_top: float = (config.sprite_offset.y * 2.0 - 38.0) if config != null else -68.0
		_prompt_label.offset_top = p_top
		_prompt_label.offset_bottom = p_top + 20.0
		_prompt_label.text = "[E] Inspect"
		if not Engine.is_editor_hint():
			UiThemeFactory.style_world_prompt(_prompt_label)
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


func set_discovered(discovered: bool) -> void:
	_discovered = discovered
	if _prompt_label != null and DisplayServer.get_name() != "headless":
		var next_txt: String = "[E] Read" if _discovered else "[E] Inspect"
		if _prompt_label.text != next_txt:
			_prompt_label.text = next_txt
			if not Engine.is_editor_hint():
				UiThemeFactory.style_world_prompt(_prompt_label)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 52.0


func set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_label != null and DisplayServer.get_name() != "headless" and _prompt_label.visible != show_prompt:
		_prompt_label.visible = show_prompt
