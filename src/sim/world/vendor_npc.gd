@tool
class_name VendorNpc
extends Node2D
## Greybox Sanctuary Vendor & Repair NPC (Slice 0.4a).
## Uses deterministic range checking for both client prompt display and server validation.

@export var vendor_id: String = "sanctuary_quartermaster"
@export var display_name: String = "Quartermaster"
@export var prompt_text: String = "[E] Talk / Trade"
@export var interact_radius: float = 56.0
@export var catalog_item_ids: Array[String] = ["health_potion", "wooden_buckler"]

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if _name_label != null:
		_name_label.text = display_name
		if not Engine.is_editor_hint():
			UiThemeFactory.apply_hud_outline(_name_label, 2)
	if _prompt_label != null:
		_prompt_label.text = prompt_text
		if not Engine.is_editor_hint():
			UiThemeFactory.style_world_prompt(_prompt_label)
			_prompt_label.visible = false


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 48.0


func set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_label != null and DisplayServer.get_name() != "headless":
		_prompt_label.visible = show_prompt
