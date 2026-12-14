class_name EnemyProxy
extends Node2D
## Client-only greybox visual proxy for a server-authoritative enemy.
## Displays silhouette, overhead HP bar, windup/charge telegraph bar, and EVADE/STAGGER/SLOW tags.

const MOB_CONFIG_MAP: Dictionary = {
	"cave_spider": "res://data/mobs/cave_spider.tres",
	"tunnel_boar": "res://data/mobs/tunnel_boar.tres",
}

var mob_uid: int = 0
var _config: MobConfig = null
var _target_pos: Vector2 = Vector2.ZERO
var _facing: int = -1
var _ai_state: int = 0
var _telegraph_progress: float = 0.0
var _is_slowed: bool = false

@onready var _body_rect: ColorRect = $BodyRect
@onready var _facing_marker: Polygon2D = $FacingMarker
@onready var _telegraph_bar: ColorRect = $TelegraphBar
@onready var _hp_bg: ColorRect = $HpBg
@onready var _hp_fill: ColorRect = $HpFill
@onready var _state_label: Label = $StateLabel


func configure(snap: EnemySnapshot) -> void:
	mob_uid = snap.mob_uid
	var path: String = str(MOB_CONFIG_MAP.get(snap.mob_id, "res://data/mobs/cave_spider.tres"))
	var res: Resource = load(path)
	if res is MobConfig:
		_config = res as MobConfig

	global_position = snap.position
	_target_pos = snap.position
	_apply_config_geometry()
	apply_snapshot(snap)


func _apply_config_geometry() -> void:
	var sz: Vector2 = _config.collider_size if _config != null else Vector2(32.0, 24.0)
	_body_rect.size = sz
	_body_rect.position = Vector2(-sz.x * 0.5, -sz.y)

	_hp_bg.position = Vector2(-20.0, -sz.y - 10.0)
	_hp_fill.position = Vector2(-19.0, -sz.y - 9.0)
	_state_label.position = Vector2(-48.0, -sz.y - 28.0)


func apply_snapshot(snap: EnemySnapshot) -> void:
	_target_pos = snap.position
	_facing = snap.facing
	_ai_state = snap.ai_state
	_telegraph_progress = snap.telegraph_progress
	_is_slowed = snap.is_slowed

	var ratio: float = clampf(snap.hp / maxf(1.0, snap.max_hp), 0.0, 1.0)
	_hp_fill.size.x = 38.0 * ratio
	_facing_marker.scale.x = float(_facing)

	var sz: Vector2 = _config.collider_size if _config != null else Vector2(32.0, 24.0)
	_facing_marker.position = Vector2(0.0, -sz.y * 0.55)

	var base_color: Color = _config.body_color if _config != null else Color(0.6, 0.3, 0.3, 1.0)
	var tele_color: Color = _config.telegraph_color if _config != null else Color(1.0, 0.4, 0.2, 1.0)

	if _ai_state == EnemyController.AIState.EVADE_RESET:
		_body_rect.color = Color(0.75, 0.78, 0.85, 0.6)
		_state_label.text = "EVADE"
		_state_label.modulate = Color(0.85, 0.9, 1.0, 1.0)
		_state_label.visible = true
	elif _ai_state == EnemyController.AIState.STAGGERED:
		_body_rect.color = Color(1.0, 0.72, 0.24, 1.0)
		_state_label.text = "STAGGER"
		_state_label.modulate = Color(1.0, 0.78, 0.26, 1.0)
		_state_label.visible = true
	elif _ai_state == EnemyController.AIState.WINDUP:
		_body_rect.color = base_color.lerp(tele_color, 0.5 + 0.5 * _telegraph_progress)
		_state_label.text = "!"
		_state_label.modulate = tele_color
		_state_label.visible = true
	elif _ai_state == EnemyController.AIState.ATTACK:
		_body_rect.color = tele_color
		_state_label.visible = false
	else:
		_body_rect.color = base_color.lerp(Color(0.45, 0.85, 1.0, 1.0), 0.45) if _is_slowed else base_color
		if _is_slowed:
			_state_label.text = "SLOW"
			_state_label.modulate = Color(0.55, 0.92, 1.0, 1.0)
			_state_label.visible = true
		else:
			_state_label.visible = false

	# Clear greybox directional telegraph preview bar during WINDUP.
	if _ai_state == EnemyController.AIState.WINDUP:
		_telegraph_bar.visible = true
		_telegraph_bar.color = Color(tele_color.r, tele_color.g, tele_color.b, 0.45 + 0.4 * _telegraph_progress)
		var is_charge: bool = _config != null and _config.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE
		var length: float = (180.0 if is_charge else 140.0) * maxf(0.25, _telegraph_progress)
		var bar_h: float = 10.0 if is_charge else 6.0
		var bar_y: float = -sz.y * 0.5 - bar_h * 0.5 if is_charge else -bar_h
		_telegraph_bar.size = Vector2(length, bar_h)
		if _facing >= 0:
			_telegraph_bar.position = Vector2(sz.x * 0.5, bar_y)
		else:
			_telegraph_bar.position = Vector2(-sz.x * 0.5 - length, bar_y)
	else:
		_telegraph_bar.visible = false


func _process(delta: float) -> void:
	global_position = global_position.lerp(_target_pos, minf(1.0, 18.0 * delta))
