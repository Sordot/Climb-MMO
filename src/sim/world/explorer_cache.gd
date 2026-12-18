@tool
class_name ExplorerCache
extends Node2D
## Server-authoritative Explorer Cache / Expedition Crate (Slice 0.14).
## Uses shared personal cooldowns replicated from NetworkSession, shaded AnimatedSprite2D
## (light_mask = 1) with closed+glint ("ready") and open ("opened") tags, and a lightweight
## unshaded additive radial halo (light_mask = 0, 0 PointLight2Ds) when ready.

@export var cache_uid: String = "f1_cache_1"
@export var config: ExplorerCacheConfig
@export var interact_radius: float = 52.0

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _sprite: AnimatedSprite2D = null
var _halo_sprite: Sprite2D = null
var _cooldown_remaining: float = 0.0
var _prompt_visible: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if not Engine.is_editor_hint():
		_setup_visuals()

	if _name_label != null and config != null:
		_name_label.text = config.display_name
		if not Engine.is_editor_hint():
			UiThemeFactory.apply_hud_outline(_name_label, 2)
	if _prompt_label != null:
		if not Engine.is_editor_hint():
			UiThemeFactory.style_world_prompt(_prompt_label)
			_prompt_label.visible = false
	_refresh_visual_state()


func _setup_visuals() -> void:
	if _visuals == null or config == null or config.sprite_sheet_path.is_empty():
		return
	var frames: SpriteFrames = AsepriteFramesCache.get_frames(config.sprite_sheet_path)
	if frames == null:
		return

	var fallback: Node = _visuals.get_node_or_null("FallbackRect")
	if fallback is CanvasItem:
		(fallback as CanvasItem).visible = false

	# Lightweight unshaded additive halo behind chest when ready (0 extra PointLight2Ds).
	_halo_sprite = Sprite2D.new()
	_halo_sprite.name = "ReadyHalo"
	_halo_sprite.texture = LightTextureCache.get_radial_light()
	_halo_sprite.position = Vector2(0.0, -14.0)
	_halo_sprite.scale = Vector2(0.55, 0.55)
	_halo_sprite.modulate = Color(config.halo_color.r, config.halo_color.g, config.halo_color.b, 0.24)
	_halo_sprite.light_mask = 0
	_halo_sprite.material = LightTextureCache.get_unshaded_additive_material()
	_halo_sprite.z_index = -1
	_visuals.add_child(_halo_sprite)

	_sprite = AnimatedSprite2D.new()
	_sprite.name = "CacheSprite"
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.light_mask = 1
	_sprite.material = null
	_sprite.offset = Vector2(0.0, -16.0)
	_visuals.add_child(_sprite)
	_visuals.move_child(_sprite, 0)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 44.0


func set_personal_cooldown(remaining_sec: float) -> void:
	var clamped: float = maxf(0.0, remaining_sec)
	if is_equal_approx(_cooldown_remaining, clamped) and _sprite != null:
		return
	_cooldown_remaining = clamped
	_refresh_visual_state()


func set_prompt_visible(show_prompt: bool) -> void:
	_prompt_visible = show_prompt
	if _prompt_label != null and DisplayServer.get_name() != "headless":
		_prompt_label.visible = show_prompt


func _refresh_visual_state() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ready: bool = _cooldown_remaining <= 0.05
	var cname: String = config.display_name if config != null else "Explorer Cache"

	if _sprite != null and _sprite.sprite_frames != null:
		var target_anim: StringName = &"ready" if ready else &"opened"
		if _sprite.sprite_frames.has_animation(target_anim):
			if _sprite.animation != target_anim or not _sprite.is_playing():
				_sprite.play(target_anim)
		_sprite.modulate = Color.WHITE if ready else Color(0.74, 0.76, 0.80, 0.90)

	if _halo_sprite != null:
		_halo_sprite.visible = ready

	if _name_label != null:
		_name_label.text = cname if ready else "%s (Opened)" % cname
		_name_label.modulate = Color(1.0, 0.92, 0.62, 1.0) if ready else Color(0.62, 0.66, 0.72, 0.85)

	if _prompt_label != null:
		var next_txt: String = "[E] Open %s" % cname if ready else "Restocking in %ds" % int(ceilf(_cooldown_remaining))
		if _prompt_label.text != next_txt:
			_prompt_label.text = next_txt
			if not Engine.is_editor_hint():
				UiThemeFactory.style_world_prompt(_prompt_label)
		_prompt_label.visible = _prompt_visible
