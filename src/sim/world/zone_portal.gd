@tool
class_name ZonePortal
extends Area2D
## Greybox floor transition archway triggered manually via the `interact` (E) action.
## Uses deterministic position-range checking on both client (prompt display) and server
## (authoritative validation) so it stays immune to Area2D overlap quirks across SubViewports.

@export var portal_id: String = "portal"
@export var target_floor_id: String = "floor_02"
@export var target_spawn_id: String = "center"
@export var prompt_text: String = "[E] Ascend to Floor 2 (Lv 4+)"
@export var arch_color: Color = Color(0.24, 0.72, 0.78, 0.85):
	set(value):
		arch_color = value
		if is_node_ready():
			_refresh_visuals()
@export var interact_half_extents: Vector2 = Vector2(36.0, 48.0)

@onready var _arch_rect: ColorRect = $Visuals/ArchRect
@onready var _inner_rect: ColorRect = $Visuals/InnerRect
@onready var _prompt_label: Label = $Visuals/PromptLabel
@onready var _visuals: Node2D = $Visuals


func _ready() -> void:
	collision_layer = 1 << 4 # Layer 5: zone_trigger
	collision_mask = 0
	monitoring = false
	monitorable = false

	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	_refresh_visuals()
	if _prompt_label != null and not Engine.is_editor_hint():
		UiThemeFactory.style_world_prompt(_prompt_label)
		_prompt_label.visible = false


func _refresh_visuals() -> void:
	if _arch_rect != null:
		_arch_rect.color = arch_color
	if _inner_rect != null:
		_inner_rect.color = Color(arch_color.r * 0.25, arch_color.g * 0.25, arch_color.b * 0.3, 0.9)
	if _prompt_label != null:
		_prompt_label.text = prompt_text
		if not Engine.is_editor_hint():
			UiThemeFactory.refresh_world_prompt_layout(_prompt_label)


func is_position_in_range(feet_pos: Vector2) -> bool:
	var dx: float = absf(feet_pos.x - global_position.x)
	var dy: float = feet_pos.y - global_position.y
	return dx <= interact_half_extents.x and dy >= -interact_half_extents.y and dy <= 24.0


func set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_label != null and DisplayServer.get_name() != "headless":
		_prompt_label.visible = show_prompt
