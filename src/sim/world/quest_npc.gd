@tool
class_name QuestNpc
extends Node2D
## Sanctuary Quest-Giver & Lore NPC (Expedition Commander, Slice 0.13).
## Mirrors VendorNpc & BankNpc styling: shaded AnimatedSprite2D (light_mask = 1),
## unshaded [E] prompt, unshaded overhead ! / ? quest marker, and low-frequency ambient chatter.

@export var npc_id: String = "expedition_commander"
@export var display_name: String = "Expedition Commander"
@export var prompt_text: String = "[E] Talk"
@export var interact_radius: float = 52.0
@export var sprite_sheet_path: String = "res://assets/sprites/npcs/commander_npc.png"
@export var chatter_lines: PackedStringArray = PackedStringArray()

const CHATTER_LINES: Array[String] = [
	"Keep your lanterns bright — the Cavern does not forgive carelessness.",
	"Check in with the Quartermaster before pushing past the archway.",
	"Word from Floor 2 says the Matriarch's tremors grow stronger each night.",
	"Every climber who holds the line brings us closer to the surface.",
]
const CHATTER_DURATION_SEC: float = 4.2
const CHATTER_FADE_SEC: float = 0.65

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _sprite: AnimatedSprite2D = null
var _quest_marker: NpcQuestMarker = null
var _bubble_panel: PanelContainer = null
var _bubble_label: Label = null
var _bubble_timer: float = 0.0
var _chatter_cooldown: float = 18.0
var _chatter_idx: int = 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if not Engine.is_editor_hint():
		_setup_pixel_sprite()
		_setup_quest_marker()
		_chatter_cooldown = randf_range(16.0, 28.0)
		var lines_src: PackedStringArray = _get_active_chatter_lines()
		_chatter_idx = randi() % maxi(1, lines_src.size())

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
	if _visuals == null or sprite_sheet_path.is_empty():
		return
	var frames: SpriteFrames = AsepriteFramesCache.get_frames(sprite_sheet_path)
	if frames == null:
		return
	for rel: String in ["BodyRect", "CloakRect"]:
		var rect_node: Node = _visuals.get_node_or_null(rel)
		if rect_node is CanvasItem:
			(rect_node as CanvasItem).visible = false
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "NpcSprite"
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.light_mask = 1
	_sprite.material = null
	_sprite.offset = Vector2(0.0, -24.0)
	_visuals.add_child(_sprite)
	_visuals.move_child(_sprite, 0)
	if frames.has_animation(&"idle"):
		_sprite.play(&"idle")


func _setup_quest_marker() -> void:
	if _visuals == null or _quest_marker != null:
		return
	_quest_marker = NpcQuestMarker.new()
	_quest_marker.name = "QuestMarker"
	_visuals.add_child(_quest_marker)


func get_npc_id() -> String:
	return npc_id


func set_quest_marker_state(state: String) -> void:
	if _quest_marker != null:
		_quest_marker.set_marker_state(state)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 48.0


func set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_label != null and DisplayServer.get_name() != "headless" and _prompt_label.visible != show_prompt:
		_prompt_label.visible = show_prompt


func tick_ambient_chatter(delta: float, player_near: bool, panel_open: bool) -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	if panel_open:
		if _bubble_panel != null and _bubble_panel.visible:
			_bubble_panel.visible = false
			_bubble_timer = 0.0
		return
	if _bubble_timer > 0.0 and _bubble_panel != null:
		_bubble_timer = maxf(0.0, _bubble_timer - delta)
		if _bubble_timer <= 0.0:
			_bubble_panel.visible = false
		elif _bubble_timer < CHATTER_FADE_SEC:
			_bubble_panel.modulate.a = clampf(_bubble_timer / CHATTER_FADE_SEC, 0.0, 1.0)
		else:
			_bubble_panel.modulate.a = 1.0
		return
	if not player_near:
		return
	_chatter_cooldown -= delta
	if _chatter_cooldown <= 0.0:
		_chatter_cooldown = randf_range(28.0, 42.0)
		var lines_src: PackedStringArray = _get_active_chatter_lines()
		if not lines_src.is_empty():
			var line: String = lines_src[_chatter_idx % lines_src.size()]
			_chatter_idx += 1
			_show_ambient_bubble(line)


func _get_active_chatter_lines() -> PackedStringArray:
	if not chatter_lines.is_empty():
		return chatter_lines
	var defaults: PackedStringArray = PackedStringArray()
	for s: String in CHATTER_LINES:
		defaults.append(s)
	return defaults


func _show_ambient_bubble(text: String) -> void:
	if _bubble_panel == null:
		_bubble_panel = PanelContainer.new()
		_bubble_panel.name = "AmbientSpeechBubble"
		_bubble_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble_panel.z_index = 18
		_bubble_panel.light_mask = 0
		_bubble_panel.material = LightTextureCache.get_unshaded_material()
		var sb: StyleBoxFlat = UiThemeFactory.make_box(Color(0.06, 0.075, 0.11, 0.90), Color(0.90, 0.36, 0.40, 0.85), 1, 4, 8, 4)
		_bubble_panel.add_theme_stylebox_override(&"panel", sb)

		_bubble_label = Label.new()
		_bubble_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble_label.light_mask = 0
		_bubble_label.material = LightTextureCache.get_unshaded_material()
		_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bubble_label.add_theme_font_size_override(&"font_size", 10)
		_bubble_label.add_theme_color_override(&"font_color", Color(0.96, 0.94, 0.90, 1.0))
		_bubble_panel.add_child(_bubble_label)
		add_child(_bubble_panel)

	_bubble_label.text = text
	_bubble_panel.custom_minimum_size = Vector2(182.0, 0.0)
	_bubble_panel.size = Vector2(182.0, 0.0)
	_bubble_panel.reset_size()
	_bubble_panel.position = Vector2(-_bubble_panel.size.x * 0.5, -94.0 - _bubble_panel.size.y)
	_bubble_panel.modulate = Color.WHITE
	_bubble_panel.visible = true
	_bubble_timer = CHATTER_DURATION_SEC
