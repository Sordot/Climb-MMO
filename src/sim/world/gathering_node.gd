@tool
class_name GatheringNode
extends Node2D
## Shared personal gathering node (Phase 0 / Slice 0.4b).
## Each player has an independent personal respawn cooldown tracked on the server;
## client visuals dim only for the local player while on cooldown.

@export var node_uid: String = "f1_moss_1"
@export var config: GatheringNodeConfig:
	set(value):
		config = value
		if is_node_ready():
			_refresh_visuals()
@export var interact_radius: float = 52.0

@onready var _visuals: Node2D = $Visuals
@onready var _cluster_a: ColorRect = $Visuals/ClusterA
@onready var _cluster_b: ColorRect = $Visuals/ClusterB
@onready var _name_label: Label = $Visuals/NameLabel
@onready var _prompt_label: Label = $Visuals/PromptLabel

var _personal_cd_remaining: float = 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if _visuals != null:
			_visuals.visible = false
		return

	_refresh_visuals()
	if _prompt_label != null and not Engine.is_editor_hint():
		UiThemeFactory.style_world_prompt(_prompt_label)
		_prompt_label.visible = false
	if _name_label != null and not Engine.is_editor_hint():
		UiThemeFactory.apply_hud_outline(_name_label, 2)


func _refresh_visuals() -> void:
	if config == null or DisplayServer.get_name() == "headless":
		return
	var col: Color = config.node_color
	if _cluster_a != null:
		_cluster_a.color = col
	if _cluster_b != null:
		_cluster_b.color = col.lightened(0.22)
	if _name_label != null:
		_name_label.text = config.display_name
	if _prompt_label != null:
		_prompt_label.text = "[E] Gather %s" % config.display_name


func is_position_in_range(feet_pos: Vector2) -> bool:
	return absf(feet_pos.x - global_position.x) <= interact_radius and absf(feet_pos.y - global_position.y) <= 44.0


func set_personal_cooldown(remaining: float) -> void:
	_personal_cd_remaining = maxf(0.0, remaining)
	if DisplayServer.get_name() == "headless" or _visuals == null:
		return
	var ready_now: bool = _personal_cd_remaining <= 0.05
	_visuals.modulate = Color.WHITE if ready_now else Color(0.55, 0.58, 0.62, 0.42)
	if _prompt_label != null and config != null:
		_prompt_label.text = "[E] Gather %s" % config.display_name if ready_now else "Respawning (%.0fs)" % ceilf(_personal_cd_remaining)
		if not Engine.is_editor_hint():
			UiThemeFactory.refresh_world_prompt_layout(_prompt_label)


func set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_label != null and DisplayServer.get_name() != "headless":
		_prompt_label.visible = show_prompt
