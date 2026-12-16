@tool
class_name BankNpc
extends Node2D
## Greybox Sanctuary Vault Keeper NPC (Slice 0.6c).
## Opens the player's 24-slot personal Bank & Gold storage (blocked for Ghosts).

@export var bank_id: String = "sanctuary_vault"
@export var display_name: String = "Vault Keeper"
@export var prompt_text: String = "[E] Open Bank"
@export var interact_radius: float = 56.0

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
