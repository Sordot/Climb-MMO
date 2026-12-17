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

const SPRITE_SHEET_PATH: String = "res://assets/sprites/props/npc_quartermaster.png"

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _sprite: AnimatedSprite2D = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if not Engine.is_editor_hint():
		_setup_pixel_sprite()

	if _name_label != null:
		_name_label.text = display_name
		if not Engine.is_editor_hint():
			UiThemeFactory.apply_hud_outline(_name_label, 2)
	if _prompt_label != null:
		_prompt_label.text = prompt_text
		if not Engine.is_editor_hint():
			UiThemeFactory.style_world_prompt(_prompt_label)
			_prompt_label.visible = false


func _setup_pixel_sprite() -> void:
	if _visuals == null:
		return
	var frames: SpriteFrames = AsepriteFramesCache.get_frames(SPRITE_SHEET_PATH)
	if frames == null:
		return
	for rel: String in ["BodyRect", "ApronRect"]:
		var rect_node: Node = _visuals.get_node_or_null(rel)
		if rect_node is CanvasItem:
			(rect_node as CanvasItem).visible = false
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "NpcSprite"
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0.0, -24.0)
	_visuals.add_child(_sprite)
	_visuals.move_child(_sprite, 0)
	if frames.has_animation(&"idle"):
		_sprite.play(&"idle")


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 48.0


func set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_label != null and DisplayServer.get_name() != "headless" and _prompt_label.visible != show_prompt:
		_prompt_label.visible = show_prompt
