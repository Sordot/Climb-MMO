@tool
class_name ZonePortal
extends Area2D
## Floor transition archway triggered manually via the `interact` (E) action (Slice 0.14d compact inline nameplate).
## Uses deterministic position-range checking on both client (prompt display) and server
## (authoritative validation) so it stays immune to Area2D overlap quirks across SubViewports.

@export var portal_id: String = "portal"
@export var target_floor_id: String = "floor_04"
@export var target_spawn_id: String = "center"
@export var prompt_text: String = "[E] Ascend to Floor 4 (Lv 4+)"
@export var world_label: String = ""
@export var arch_color: Color = Color(0.24, 0.72, 0.78, 0.85):
	set(value):
		arch_color = value
		if is_node_ready():
			_refresh_visuals()
@export var interact_half_extents: Vector2 = Vector2(36.0, 48.0)

const ARCH_SHEET_PATH: String = "res://assets/sprites/props/zone_portal_arch.png"
const CORE_SHEET_PATH: String = "res://assets/sprites/props/zone_portal_core.png"
const NAMEPLATE_Y: float = -84.0

@onready var _arch_rect: ColorRect = $Visuals/ArchRect
@onready var _inner_rect: ColorRect = $Visuals/InnerRect
@onready var _prompt_label: Label = $Visuals/PromptLabel
@onready var _visuals: Node2D = $Visuals

var _arch_sprite: AnimatedSprite2D = null
var _core_sprite: AnimatedSprite2D = null
var _nameplate: WorldNameplate = null


func _ready() -> void:
	collision_layer = 1 << 4 # Layer 5: zone_trigger
	collision_mask = 0
	monitoring = false
	monitorable = false

	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		set_process(false)
		return

	if Engine.is_editor_hint():
		set_process(false)
		_refresh_visuals()
		return

	_setup_pixel_sprites()
	_setup_nameplate()
	_refresh_visuals()
	if _prompt_label != null:
		_prompt_label.visible = false


func _setup_pixel_sprites() -> void:
	if _visuals == null:
		set_process(false)
		return
	var arch_frames: SpriteFrames = AsepriteFramesCache.get_frames(ARCH_SHEET_PATH)
	var core_frames: SpriteFrames = AsepriteFramesCache.get_frames(CORE_SHEET_PATH)
	if arch_frames == null or core_frames == null:
		set_process(false)
		return

	if _arch_rect != null:
		_arch_rect.visible = false
	if _inner_rect != null:
		_inner_rect.visible = false

	# Separate shaded carved arch + unshaded swirling energy core (tinted by arch_color), flush at y = 0.
	_core_sprite = AnimatedSprite2D.new()
	_core_sprite.name = "PortalCoreSprite"
	_core_sprite.sprite_frames = core_frames
	_core_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_core_sprite.offset = Vector2(0.0, -40.0)
	_core_sprite.light_mask = 0
	_core_sprite.material = LightTextureCache.get_unshaded_material()
	_visuals.add_child(_core_sprite)
	_visuals.move_child(_core_sprite, 0)

	_arch_sprite = AnimatedSprite2D.new()
	_arch_sprite.name = "PortalArchSprite"
	_arch_sprite.sprite_frames = arch_frames
	_arch_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arch_sprite.offset = Vector2(0.0, -40.0)
	_visuals.add_child(_arch_sprite)
	_visuals.move_child(_arch_sprite, 1)

	if arch_frames.has_animation(&"idle"):
		_arch_sprite.play(&"idle")
	if core_frames.has_animation(&"idle"):
		_core_sprite.play(&"idle")


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	_nameplate.configure(
		get_overhead_title(),
		NAMEPLATE_Y,
		Color(0.76, 0.96, 0.92, 1.0),
		Color(0.92, 1.0, 0.96, 1.0),
		"E",
		false
	)


func get_overhead_title() -> String:
	if not world_label.is_empty():
		return world_label
	var cleaned: String = prompt_text.strip_edges()
	if cleaned.begins_with("[E] "):
		cleaned = cleaned.substr(4)
	return cleaned if not cleaned.is_empty() else "Portal"


func _process(_delta: float) -> void:
	if _arch_sprite != null and _core_sprite != null:
		if _core_sprite.frame != _arch_sprite.frame:
			_core_sprite.frame = _arch_sprite.frame
		_core_sprite.frame_progress = _arch_sprite.frame_progress


func _refresh_visuals() -> void:
	if _arch_rect != null:
		_arch_rect.color = arch_color
	if _inner_rect != null:
		_inner_rect.color = Color(arch_color.r * 0.25, arch_color.g * 0.25, arch_color.b * 0.3, 0.9)
	if _core_sprite != null:
		_core_sprite.modulate = Color(arch_color.r, arch_color.g, arch_color.b, 1.0)
	if _nameplate != null:
		_nameplate.set_title(get_overhead_title())
	if _prompt_label != null and Engine.is_editor_hint():
		_prompt_label.text = prompt_text


func is_position_in_range(feet_pos: Vector2) -> bool:
	var dx: float = absf(feet_pos.x - global_position.x)
	var dy: float = feet_pos.y - global_position.y
	return dx <= interact_half_extents.x and dy >= -interact_half_extents.y and dy <= 24.0


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		_nameplate.set_proximity_state(alpha, focused, true)


func set_prompt_visible(show_prompt: bool) -> void:
	set_nameplate_state(1.0 if show_prompt else 0.0, show_prompt)
