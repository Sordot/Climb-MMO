@tool
class_name GatheringNode
extends Node2D
## Shared personal gathering node (Phase 0 / Slice 0.4b -> 0.14d compact inline nameplate).
## Each player has an independent personal respawn cooldown tracked on the server;
## client visuals dim only for the local player while on cooldown.

@export var node_uid: String = "f1_moss_1"
@export var config: GatheringNodeConfig:
	set(value):
		config = value
		if is_node_ready():
			_refresh_visuals()
@export var interact_radius: float = 52.0

const NAMEPLATE_Y: float = -34.0

@onready var _visuals: Node2D = $Visuals
@onready var _cluster_a: ColorRect = $Visuals/ClusterA
@onready var _cluster_b: ColorRect = $Visuals/ClusterB
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _personal_cd_remaining: float = 0.0
var _last_cd_sec_int: int = -1
var _last_ready: bool = true
var _local_tool_tier: int = -1
var _last_missing_tool: bool = false
var _node_sprite: AnimatedSprite2D = null
var _nameplate: WorldNameplate = null
var _loaded_sheet_path: String = ""


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	if Engine.is_editor_hint():
		_refresh_visuals()
		return

	_setup_nameplate()
	_refresh_visuals()
	if _name_label != null:
		_name_label.visible = false
	if _prompt_label != null:
		_prompt_label.visible = false


func _setup_nameplate() -> void:
	if _visuals == null or _nameplate != null:
		return
	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	_visuals.add_child(_nameplate)
	_nameplate.configure(
		get_overhead_title(),
		NAMEPLATE_Y,
		Color(0.86, 0.94, 0.88, 1.0),
		Color(0.95, 1.0, 0.96, 1.0),
		"E",
		false
	)


func get_overhead_title() -> String:
	if config != null:
		if not config.short_label.is_empty():
			return config.short_label
		if not config.display_name.is_empty():
			return config.display_name
	return "Resource"


func _refresh_visuals() -> void:
	if config == null or DisplayServer.get_name() == "headless":
		return
	var col: Color = config.node_color
	if _cluster_a != null:
		_cluster_a.color = col
	if _cluster_b != null:
		_cluster_b.color = col.lightened(0.22)

	if Engine.is_editor_hint():
		if _name_label != null:
			_name_label.text = get_overhead_title()
		if _prompt_label != null:
			_prompt_label.text = "[E] %s" % get_overhead_title()
		return

	_setup_pixel_sprite()
	_refresh_nameplate_title(true)


func _setup_pixel_sprite() -> void:
	if _visuals == null or config == null:
		return
	var sheet_path: String = config.sprite_sheet_path
	if sheet_path.is_empty():
		return
	if _node_sprite != null and _loaded_sheet_path == sheet_path:
		return
	var frames: SpriteFrames = AsepriteFramesCache.get_frames(sheet_path)
	if frames == null:
		return
	_loaded_sheet_path = sheet_path
	if _cluster_a != null:
		_cluster_a.visible = false
	if _cluster_b != null:
		_cluster_b.visible = false
	if _node_sprite == null:
		_node_sprite = AnimatedSprite2D.new()
		_node_sprite.name = "NodeSprite"
		_node_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_node_sprite.offset = Vector2(0.0, -16.0)
		_visuals.add_child(_node_sprite)
		_visuals.move_child(_node_sprite, 0)
	_node_sprite.sprite_frames = frames
	_apply_sprite_state(_personal_cd_remaining <= 0.05)


func _apply_sprite_state(ready_now: bool) -> void:
	if _node_sprite == null or _node_sprite.sprite_frames == null:
		return
	var target_anim: StringName = &"ready" if ready_now else &"depleted"
	if _node_sprite.sprite_frames.has_animation(target_anim):
		if _node_sprite.animation != target_anim or not _node_sprite.is_playing():
			_node_sprite.play(target_anim)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 44.0


func set_personal_cooldown(remaining: float) -> void:
	_personal_cd_remaining = maxf(0.0, remaining)
	if DisplayServer.get_name() == "headless" or _visuals == null:
		return
	var ready_now: bool = _personal_cd_remaining <= 0.05
	if _node_sprite != null:
		_visuals.modulate = Color.WHITE
		_apply_sprite_state(ready_now)
	else:
		_visuals.modulate = Color.WHITE if ready_now else Color(0.55, 0.58, 0.62, 0.42)
	_refresh_nameplate_title(false)


func set_local_tool_tier(owned_tier: int) -> void:
	if _local_tool_tier == owned_tier:
		return
	_local_tool_tier = owned_tier
	if DisplayServer.get_name() == "headless":
		return
	_refresh_nameplate_title(false)


func _refresh_nameplate_title(force: bool) -> void:
	if _nameplate == null:
		return
	var ready_now: bool = _personal_cd_remaining <= 0.05
	var cd_int: int = 0 if ready_now else int(ceilf(_personal_cd_remaining))
	var req_tier: int = config.required_tool_tier if config != null else 0
	var missing_tool: bool = _local_tool_tier < req_tier
	if not force and ready_now == _last_ready and cd_int == _last_cd_sec_int and missing_tool == _last_missing_tool:
		return
	_last_ready = ready_now
	_last_cd_sec_int = cd_int
	_last_missing_tool = missing_tool
	var short_name: String = get_overhead_title()
	var title_txt: String = short_name if ready_now else "%s (%ds)" % [short_name, cd_int]
	var col: Color = Color(0.86, 0.94, 0.88, 1.0) if ready_now else Color(0.64, 0.68, 0.74, 0.85)
	if missing_tool and config != null:
		var hint: String = ProfessionService.get_compact_tool_hint(config.profession_id, req_tier)
		title_txt = "%s %s" % [title_txt, hint]
		col = Color(0.95, 0.56, 0.48, 0.96)
	_nameplate.set_title(title_txt, col)
	_nameplate.set_show_key_when_focused(ready_now)


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and DisplayServer.get_name() != "headless":
		var ready_now: bool = _personal_cd_remaining <= 0.05
		_nameplate.set_proximity_state(alpha, focused, ready_now)


func set_prompt_visible(show_prompt: bool) -> void:
	set_nameplate_state(1.0 if show_prompt else 0.0, show_prompt)
