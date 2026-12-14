class_name PlayerVisuals
extends Node2D
## Client-only greybox Human placeholder visuals (ColorRect / Polygon2D).
## Works both when attached to a local PlayerController or a RemotePlayerProxy.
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

const RECONCILE_DECAY_SPEED: float = 18.0

@onready var _body_rect: ColorRect = $BodyRect
@onready var _facing_marker: Polygon2D = $FacingMarker
@onready var _ledge_indicator: ColorRect = $LedgeIndicator
@onready var _dodge_cd_pip: ColorRect = $DodgeCooldownPip
@onready var _shield_bar: ColorRect = get_node_or_null("ShieldBar") as ColorRect

var _controller: PlayerController = null
var _reconcile_offset: Vector2 = Vector2.ZERO
var _remote_tint: Color = Color.WHITE
var _facing: int = 1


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
	if _shield_bar != null:
		_shield_bar.visible = false


func _process(delta: float) -> void:
	if _reconcile_offset.length_squared() > 0.01:
		_reconcile_offset = _reconcile_offset.lerp(Vector2.ZERO, minf(1.0, RECONCILE_DECAY_SPEED * delta))
		if _reconcile_offset.length_squared() <= 0.04:
			_reconcile_offset = Vector2.ZERO
		position = _reconcile_offset


## Adds a temporary visual offset that smoothly decays to zero after a server correction.
func add_reconciliation_offset(offset: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_reconcile_offset = (_reconcile_offset + offset).limit_length(48.0)
	position = _reconcile_offset


func set_remote_tint(tint: Color) -> void:
	_remote_tint = tint
	if _body_rect != null:
		_body_rect.modulate = _remote_tint


func set_blocking_visual(blocking: bool) -> void:
	if _shield_bar != null and DisplayServer.get_name() != "headless":
		_shield_bar.visible = blocking
		_shield_bar.position.x = 13.0 if _facing >= 0 else -19.0


## Drives visuals directly from replicated snapshot data (used by RemotePlayerProxy).
func apply_external_state(
	state: PlayerController.MoveState,
	direction: int,
	dodge_cd: float,
	dodge_total: float,
	ledge_opp: bool,
	blocking: bool = false
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_apply_state_visual(state)
	_apply_facing(direction)
	_on_dodge_cooldown_changed(dodge_cd, dodge_total)
	_on_ledge_opportunity_changed(ledge_opp)
	set_blocking_visual(blocking)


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
	_facing = 1 if direction >= 0 else -1
	if _facing_marker != null:
		_facing_marker.scale.x = float(_facing)
	if _ledge_indicator != null:
		_ledge_indicator.position.x = 12.0 if _facing > 0 else -18.0
	if _shield_bar != null:
		_shield_bar.position.x = 13.0 if _facing > 0 else -19.0


func _apply_state_visual(state: PlayerController.MoveState) -> void:
	if _body_rect == null:
		return

	var crouched: bool = state == PlayerController.MoveState.CROUCH or state == PlayerController.MoveState.DODGE_ROLL
	var target_size: Vector2 = CROUCHING_SIZE if crouched else STANDING_SIZE
	_body_rect.size = target_size
	_body_rect.position = Vector2(-target_size.x * 0.5, -target_size.y)
	_body_rect.modulate = _remote_tint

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
