@tool
class_name QuestNpc
extends Node2D
## Sanctuary & Field Quest-Giver / Lore NPC (Slice 0.13 -> 0.14d compact inline nameplate & clamped chatter).
## Shaded AnimatedSprite2D (light_mask = 1), compact unshaded proximity nameplate with inline [E],
## always-visible unshaded overhead ! / ? quest marker, and non-colliding camera-clamped chatter.

@export var npc_id: String = "expedition_commander"
@export var display_name: String = "Expedition Commander"
@export var world_label: String = ""
@export var prompt_text: String = "[E] Talk"
@export var interact_radius: float = 52.0
@export var sprite_sheet_path: String = "res://assets/sprites/npcs/commander_npc.png"
@export var chatter_lines: PackedStringArray = PackedStringArray()

const CHATTER_LINES: Array[String] = [
	"Keep your lanterns bright — the Cavern does not forgive carelessness.",
	"Check in with the Quartermaster before pushing past the archway.",
	"Word from Floor 3 says the Matriarch's tremors grow stronger each night.",
	"Every climber who holds the line brings us closer to the surface.",
]
const CHATTER_DURATION_SEC: float = 4.2
const NAMEPLATE_Y: float = -52.0

@onready var _visuals: Node2D = $Visuals
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _sprite: AnimatedSprite2D = null
var _quest_marker: NpcQuestMarker = null
var _nameplate: WorldNameplate = null
var _bubble: WorldSpeechBubble = null
var _chatter_cooldown: float = 18.0
var _chatter_idx: int = 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if Engine.is_editor_hint():
		if _name_label != null:
			_name_label.text = get_overhead_title()
		if _prompt_label != null:
			_prompt_label.text = prompt_text
		return

	_setup_pixel_sprite()
	_setup_quest_marker()
	_setup_nameplate()
	_chatter_cooldown = randf_range(16.0, 28.0)
	var lines_src: PackedStringArray = _get_active_chatter_lines()
	_chatter_idx = randi() % maxi(1, lines_src.size())

	if _name_label != null:
		_name_label.visible = false
	if _prompt_label != null:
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


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	_nameplate.configure(
		get_overhead_title(),
		NAMEPLATE_Y,
		Color(0.94, 0.95, 0.98, 1.0),
		Color(1.0, 0.98, 0.92, 1.0),
		"E",
		false
	)


func get_npc_id() -> String:
	return npc_id


func get_overhead_title() -> String:
	return world_label if not world_label.is_empty() else display_name


func set_quest_marker_state(state: String) -> void:
	if _quest_marker != null:
		_quest_marker.set_marker_state(state)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 48.0


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		_nameplate.set_proximity_state(alpha, focused, true)


func set_prompt_visible(show_prompt: bool) -> void:
	set_nameplate_state(1.0 if show_prompt else 0.0, show_prompt)


func is_ambient_bubble_active() -> bool:
	return _bubble != null and _bubble.is_active()


func hide_ambient_bubble() -> void:
	if _bubble != null:
		_bubble.hide_now()


func tick_ambient_chatter(
	delta: float,
	player_near: bool,
	suppress_bubble: bool,
	allow_new_start: bool = true,
	cam_min_x: float = -99999.0,
	cam_max_x: float = 99999.0
) -> bool:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return false
	if suppress_bubble:
		hide_ambient_bubble()
		return false
	if _bubble != null and _bubble.is_active():
		var still_active: bool = _bubble.tick(delta)
		if still_active:
			_bubble.clamp_to_camera_x(global_position.x, cam_min_x, cam_max_x)
		return still_active
	if not player_near or not allow_new_start:
		return false
	_chatter_cooldown -= delta
	if _chatter_cooldown <= 0.0:
		_chatter_cooldown = randf_range(28.0, 42.0)
		var lines_src: PackedStringArray = _get_active_chatter_lines()
		if not lines_src.is_empty():
			var line: String = lines_src[_chatter_idx % lines_src.size()]
			_chatter_idx += 1
			_show_ambient_bubble(line, cam_min_x, cam_max_x)
			return is_ambient_bubble_active()
	return false


func _get_active_chatter_lines() -> PackedStringArray:
	if not chatter_lines.is_empty():
		return chatter_lines
	var defaults: PackedStringArray = PackedStringArray()
	for s: String in CHATTER_LINES:
		defaults.append(s)
	return defaults


func _show_ambient_bubble(text: String, cam_min_x: float = -99999.0, cam_max_x: float = 99999.0) -> void:
	if _bubble == null:
		_bubble = WorldSpeechBubble.new()
		_bubble.name = "AmbientSpeechBubble"
		add_child(_bubble)
		_bubble.configure_style(Color(0.90, 0.36, 0.40, 0.85), Color(0.96, 0.94, 0.90, 1.0), 18)
	var has_marker: bool = _quest_marker != null and _quest_marker.visible
	var anchor_y: float = -86.0 if has_marker else -68.0
	_bubble.show_text(text, anchor_y, CHATTER_DURATION_SEC)
	if cam_max_x > cam_min_x:
		_bubble.clamp_to_camera_x(global_position.x, cam_min_x, cam_max_x)
