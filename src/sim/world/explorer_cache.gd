@tool
class_name ExplorerCache
extends Node2D
## Server-authoritative Explorer Cache / Expedition Crate (Slice 0.14 -> 0.14d compact inline nameplate).
## Uses shared personal cooldowns replicated from NetworkSession, shaded AnimatedSprite2D
## (light_mask = 1) with closed+glint ("ready") and open ("opened") tags, and a lightweight
## unshaded additive radial halo (light_mask = 0, 0 PointLight2Ds) when ready.

@export var cache_uid: String = "f1_cache_1"
@export var config: ExplorerCacheConfig
@export var interact_radius: float = 52.0

const NAMEPLATE_Y: float = -36.0

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _sprite: AnimatedSprite2D = null
var _halo_sprite: Sprite2D = null
var _nameplate: WorldNameplate = null
var _cooldown_remaining: float = 0.0
var _last_cd_sec_int: int = -1
var _last_ready: bool = true


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if Engine.is_editor_hint():
		if _name_label != null and config != null:
			_name_label.text = get_overhead_title()
		return

	_setup_visuals()
	_setup_nameplate()

	if _name_label != null:
		_name_label.visible = false
	if _prompt_label != null:
		_prompt_label.visible = false
	_refresh_visual_state(true)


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


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	_nameplate.configure(
		get_overhead_title(),
		NAMEPLATE_Y,
		Color(1.0, 0.92, 0.62, 1.0),
		Color(1.0, 0.98, 0.84, 1.0),
		"E",
		false
	)


func get_overhead_title() -> String:
	if config != null:
		if not config.short_label.is_empty():
			return config.short_label
		if not config.display_name.is_empty():
			return config.display_name
	return "Supply Cache"


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 44.0


func set_personal_cooldown(remaining_sec: float) -> void:
	var clamped: float = maxf(0.0, remaining_sec)
	if is_equal_approx(_cooldown_remaining, clamped) and _sprite != null:
		return
	_cooldown_remaining = clamped
	_refresh_visual_state(false)


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		var ready: bool = _cooldown_remaining <= 0.05
		_nameplate.set_proximity_state(alpha, focused, ready)


func set_prompt_visible(show_prompt: bool) -> void:
	set_nameplate_state(1.0 if show_prompt else 0.0, show_prompt)


func _refresh_visual_state(force: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ready: bool = _cooldown_remaining <= 0.05
	var cd_int: int = 0 if ready else int(ceilf(_cooldown_remaining))
	if not force and ready == _last_ready and cd_int == _last_cd_sec_int:
		return
	_last_ready = ready
	_last_cd_sec_int = cd_int

	if _sprite != null and _sprite.sprite_frames != null:
		var target_anim: StringName = &"ready" if ready else &"opened"
		if _sprite.sprite_frames.has_animation(target_anim):
			if _sprite.animation != target_anim or not _sprite.is_playing():
				_sprite.play(target_anim)
		_sprite.modulate = Color.WHITE if ready else Color(0.74, 0.76, 0.80, 0.90)

	if _halo_sprite != null:
		_halo_sprite.visible = ready

	if _nameplate != null:
		var short_name: String = get_overhead_title()
		var title_txt: String = short_name if ready else "%s (%ds)" % [short_name, cd_int]
		var col: Color = Color(1.0, 0.92, 0.62, 1.0) if ready else Color(0.66, 0.70, 0.76, 0.90)
		_nameplate.set_title(title_txt, col)
		_nameplate.set_show_key_when_focused(ready)
