class_name PlayerVisuals
extends Node2D
## Client-only greybox Human placeholder visuals (ColorRect / Polygon2D).
## Strictly observes PlayerController signals so simulation remains headless-safe.
## Standing silhouette: 24x48 px; crouching/rolling silhouette: 24x28 px (foot-anchored).

const STANDING_SIZE: Vector2 = Vector2(24.0, 48.0)
const CROUCHING_SIZE: Vector2 = Vector2(24.0, 28.0)

const COLOR_IDLE: Color = Color(0.82, 0.84, 0.88, 1.0)
const COLOR_WALK: Color = Color(0.55, 0.78, 0.96, 1.0)
const COLOR_RUN: Color = Color(0.24, 0.90, 0.62, 1.0)
const COLOR_JUMP: Color = Color(0.95, 0.84, 0.36, 1.0)
const COLOR_FALL: Color = Color(0.92, 0.64, 0.28, 1.0)
const COLOR_CROUCH: Color = Color(0.62, 0.56, 0.86, 1.0)
const COLOR_CLIMB: Color = Color(0.86, 0.62, 0.40, 1.0)
const COLOR_MANTLE: Color = Color(0.32, 0.95, 0.92, 1.0)
const COLOR_DODGE: Color = Color(0.96, 0.42, 0.48, 1.0)

@onready var _body_rect: ColorRect = $BodyRect
@onready var _facing_marker: Polygon2D = $FacingMarker
@onready var _ledge_indicator: ColorRect = $LedgeIndicator
@onready var _dodge_cd_pip: ColorRect = $DodgeCooldownPip

var _controller: PlayerController = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return

	var parent_node: Node = get_parent()
	if parent_node is PlayerController:
		_controller = parent_node as PlayerController
		_controller.state_changed.connect(_on_state_changed)
		_controller.facing_changed.connect(_on_facing_changed)
		_controller.dodge_cooldown_changed.connect(_on_dodge_cooldown_changed)
		_controller.ledge_opportunity_changed.connect(_on_ledge_opportunity_changed)
		_apply_state_visual(_controller.current_state)
		_apply_facing(_controller.facing)

	if _ledge_indicator != null:
		_ledge_indicator.visible = false
	if _dodge_cd_pip != null:
		_dodge_cd_pip.visible = false


func _on_state_changed(_previous_state: PlayerController.MoveState, new_state: PlayerController.MoveState) -> void:
	_apply_state_visual(new_state)


func _on_facing_changed(new_facing: int) -> void:
	_apply_facing(new_facing)


func _on_dodge_cooldown_changed(remaining: float, total: float) -> void:
	if _dodge_cd_pip == null:
		return
	_dodge_cd_pip.visible = remaining > 0.0
	if total > 0.0:
		var ratio: float = clampf(remaining / total, 0.0, 1.0)
		_dodge_cd_pip.size.x = 24.0 * ratio


func _on_ledge_opportunity_changed(available: bool) -> void:
	if _ledge_indicator != null:
		_ledge_indicator.visible = available


func _apply_facing(direction: int) -> void:
	if _facing_marker != null:
		_facing_marker.scale.x = float(direction)
	if _ledge_indicator != null:
		_ledge_indicator.position.x = 12.0 if direction > 0 else -18.0


func _apply_state_visual(state: PlayerController.MoveState) -> void:
	if _body_rect == null:
		return

	var crouched: bool = state == PlayerController.MoveState.CROUCH or state == PlayerController.MoveState.DODGE_ROLL
	var target_size: Vector2 = CROUCHING_SIZE if crouched else STANDING_SIZE
	_body_rect.size = target_size
	_body_rect.position = Vector2(-target_size.x * 0.5, -target_size.y)

	if _facing_marker != null:
		_facing_marker.position = Vector2(0.0, -target_size.y + 10.0)

	match state:
		PlayerController.MoveState.IDLE:
			_body_rect.color = COLOR_IDLE
		PlayerController.MoveState.WALK:
			_body_rect.color = COLOR_WALK
		PlayerController.MoveState.RUN:
			_body_rect.color = COLOR_RUN
		PlayerController.MoveState.JUMP:
			_body_rect.color = COLOR_JUMP
		PlayerController.MoveState.FALL:
			_body_rect.color = COLOR_FALL
		PlayerController.MoveState.CROUCH:
			_body_rect.color = COLOR_CROUCH
		PlayerController.MoveState.CLIMB:
			_body_rect.color = COLOR_CLIMB
		PlayerController.MoveState.MANTLE:
			_body_rect.color = COLOR_MANTLE
		PlayerController.MoveState.DODGE_ROLL:
			_body_rect.color = COLOR_DODGE
