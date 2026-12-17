class_name EnemyProxy
extends Node2D
## Client-only greybox visual proxy for a server-authoritative enemy.
## Displays silhouette, overhead HP bar, windup/charge telegraph bar, and EVADE/STAGGER/SLOW tags.

signal windup_started(world_pos: Vector2, is_boss_mob: bool)


class StatusAggroOverlay extends Node2D:
	var proxy_ref: EnemyProxy = null

	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or proxy_ref == null:
			return
		var sz: Vector2 = proxy_ref.get_body_size()
		var font: Font = ThemeDB.fallback_font

		if proxy_ref.target_peer_id > 0:
			var is_me: bool = (proxy_ref.local_peer_id > 0 and proxy_ref.target_peer_id == proxy_ref.local_peer_id)
			var pip_pos: Vector2 = Vector2(26.0, -sz.y - 7.0)
			var pip_col: Color = Color(1.0, 0.78, 0.22, 1.0) if is_me else Color(0.42, 0.85, 1.0, 0.9)
			draw_circle(pip_pos, 4.0, pip_col)
			if proxy_ref.taunt_remaining > 0.05:
				draw_arc(pip_pos, 6.2, 0.0, TAU, 14, Color(1.0, 0.88, 0.25, 0.95), 1.6)
			if font != null:
				var tag: String = "TNT" if proxy_ref.taunt_remaining > 0.05 else ("YOU" if is_me else "P%d" % (proxy_ref.target_peer_id % 100))
				draw_string(font, pip_pos + Vector2(6.0, 3.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, pip_col)

		if not proxy_ref.statuses.is_empty():
			var count: int = mini(proxy_ref.statuses.size(), 5)
			var bw: float = 22.0
			var bh: float = 11.0
			var gap: float = 2.0
			var total_w: float = float(count) * bw + float(maxi(0, count - 1)) * gap
			var start_x: float = -total_w * 0.5
			var by: float = -sz.y - 24.0
			for i: int in range(count):
				var arr: Array = proxy_ref.statuses[i] as Array
				if arr.size() < 4:
					continue
				var eid: String = str(arr[0])
				var rem: float = float(arr[1])
				var dur: float = maxf(0.1, float(arr[2]))
				var stacks: int = int(arr[3])
				var cfg: StatusEffectConfig = StatusEffectRegistry.get_effect(eid)
				var col: Color = cfg.badge_color if cfg != null else Color(0.8, 0.85, 0.95, 1.0)
				var code: String = cfg.badge_code if cfg != null else eid.left(3).to_upper()
				var bx: float = start_x + float(i) * (bw + gap)
				draw_rect(Rect2(Vector2(bx, by), Vector2(bw, bh)), Color(0.08, 0.09, 0.12, 0.90), true)
				var frac: float = clampf(rem / dur, 0.0, 1.0)
				draw_rect(Rect2(Vector2(bx, by + bh - 2.5), Vector2(bw * frac, 2.5)), col, true)
				draw_rect(Rect2(Vector2(bx, by), Vector2(bw, bh)), Color(col.r, col.g, col.b, 0.85), false, 1.0)
				if font != null:
					var txt: String = "%s%d" % [code, stacks] if stacks > 1 else code
					draw_string(font, Vector2(bx + 2.0, by + 8.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)


const MOB_CONFIG_MAP: Dictionary = {
	"cave_spider": "res://data/mobs/cave_spider.tres",
	"tunnel_boar": "res://data/mobs/tunnel_boar.tres",
	"stoneback_matriarch": "res://data/mobs/stoneback_matriarch.tres",
}

var mob_uid: int = 0
var ai_state: int = 0
var is_boss: bool = false
var boss_phase: int = 1
var telegraph_kind: int = 0
var target_peer_id: int = 0
var taunt_remaining: float = 0.0
var statuses: Array = []
var local_peer_id: int = 0
var _config: MobConfig = null
var _target_pos: Vector2 = Vector2.ZERO
var _facing: int = -1
var _telegraph_progress: float = 0.0
var _is_slowed: bool = false
var _hit_flash_timer: float = 0.0
var _hitstop_timer: float = 0.0
var _hit_dir_x: float = 1.0
var _base_body_pos: Vector2 = Vector2.ZERO
var _current_body_color: Color = Color(0.6, 0.3, 0.3, 1.0)
var _last_overlay_sig: String = ""

@onready var _body_rect: ColorRect = $BodyRect
@onready var _facing_marker: Polygon2D = $FacingMarker
@onready var _telegraph_bar: ColorRect = $TelegraphBar
@onready var _hp_bg: ColorRect = $HpBg
@onready var _hp_fill: ColorRect = $HpFill
@onready var _state_label: Label = $StateLabel
var _overlay_draw: StatusAggroOverlay = null


func _ready() -> void:
	# Guardrail: EnemyProxy drives manual exponential smoothing in _process().
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	# Strict Combat Readability Rule: telegraphs, HP bars, state labels, and status/aggro badges stay unshaded & light_mask=0.
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	for ci_node: CanvasItem in [_telegraph_bar, _hp_bg, _hp_fill, _state_label]:
		if ci_node != null:
			ci_node.light_mask = 0
			ci_node.material = unshaded

	_overlay_draw = StatusAggroOverlay.new()
	_overlay_draw.name = "StatusAggroOverlay"
	_overlay_draw.proxy_ref = self
	_overlay_draw.z_index = 4
	_overlay_draw.light_mask = 0
	_overlay_draw.material = unshaded
	add_child(_overlay_draw)


func get_body_size() -> Vector2:
	return _config.collider_size if _config != null else Vector2(32.0, 24.0)


func configure(snap: EnemySnapshot, viewer_peer_id: int = 0) -> void:
	mob_uid = snap.mob_uid
	local_peer_id = viewer_peer_id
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
	_base_body_pos = Vector2(-sz.x * 0.5, -sz.y)
	_body_rect.position = _base_body_pos

	_hp_bg.position = Vector2(-20.0, -sz.y - 10.0)
	_hp_fill.position = Vector2(-19.0, -sz.y - 9.0)
	_state_label.position = Vector2(-48.0, -sz.y - 28.0)


func trigger_hit_flash(is_heavy: bool, dir_x: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_hit_flash_timer = 0.075 if is_heavy else 0.06
	_hit_dir_x = 1.0 if dir_x >= 0.0 else -1.0
	if is_heavy:
		_hitstop_timer = 0.048
	if _body_rect != null:
		_body_rect.color = Color(1.0, 1.0, 1.0, 1.0)


func get_world_position() -> Vector2:
	return _target_pos


func has_status(effect_id: String) -> bool:
	for s_val: Variant in statuses:
		var arr: Array = s_val as Array
		if arr.size() >= 1 and str(arr[0]) == effect_id:
			return true
	return false


func has_bleed() -> bool:
	for s_val: Variant in statuses:
		var arr: Array = s_val as Array
		if arr.size() >= 1 and str(arr[0]).begins_with("bleed_"):
			return true
	return false


func apply_snapshot(snap: EnemySnapshot) -> void:
	var prev_state: int = ai_state
	_target_pos = snap.position
	_facing = snap.facing
	ai_state = snap.ai_state
	is_boss = snap.is_boss
	boss_phase = snap.boss_phase
	telegraph_kind = snap.telegraph_kind
	target_peer_id = snap.target_peer_id
	taunt_remaining = snap.taunt_remaining
	statuses = snap.statuses
	_telegraph_progress = snap.telegraph_progress
	_is_slowed = snap.is_slowed

	if prev_state != EnemyController.AIState.WINDUP and ai_state == EnemyController.AIState.WINDUP:
		windup_started.emit(snap.position, is_boss)

	var ratio: float = clampf(snap.hp / maxf(1.0, snap.max_hp), 0.0, 1.0)
	_hp_fill.size.x = 38.0 * ratio
	_facing_marker.scale.x = float(_facing)

	var sz: Vector2 = _config.collider_size if _config != null else Vector2(32.0, 24.0)
	_facing_marker.position = Vector2(0.0, -sz.y * 0.55)

	var base_color: Color = _config.body_color if _config != null else Color(0.6, 0.3, 0.3, 1.0)
	var tele_color: Color = _config.telegraph_color if _config != null else Color(1.0, 0.4, 0.2, 1.0)
	if is_boss and boss_phase >= 2:
		base_color = base_color.lerp(Color(0.65, 0.22, 0.88, 1.0), 0.45)

	if ai_state == EnemyController.AIState.EVADE_RESET:
		_body_rect.color = Color(0.75, 0.78, 0.85, 0.6)
		_state_label.text = "EVADE"
		_state_label.modulate = Color(0.85, 0.9, 1.0, 1.0)
		_state_label.visible = true
	elif ai_state == EnemyController.AIState.STAGGERED:
		_body_rect.color = Color(1.0, 0.72, 0.24, 1.0)
		_state_label.text = "STAGGER"
		_state_label.modulate = Color(1.0, 0.78, 0.26, 1.0)
		_state_label.visible = true
	elif ai_state == EnemyController.AIState.WINDUP:
		if telegraph_kind == 3:
			_body_rect.color = base_color.lerp(Color(0.95, 0.25, 0.95, 1.0), 0.55 + 0.45 * _telegraph_progress)
			_state_label.text = "TREMOR!"
			_state_label.modulate = Color(1.0, 0.42, 0.96, 1.0)
		elif telegraph_kind == 4:
			_body_rect.color = Color(0.88, 0.35, 1.0, 1.0)
			_state_label.text = "PHASE 2!"
			_state_label.modulate = Color(0.92, 0.52, 1.0, 1.0)
		else:
			_body_rect.color = base_color.lerp(tele_color, 0.5 + 0.5 * _telegraph_progress)
			_state_label.text = "CHARGE!" if telegraph_kind == 2 else ("WAVE!" if is_boss else "!")
			_state_label.modulate = tele_color
		_state_label.visible = true
	elif ai_state == EnemyController.AIState.ATTACK:
		_body_rect.color = tele_color
		_state_label.visible = false
	else:
		_body_rect.color = base_color.lerp(Color(0.45, 0.85, 1.0, 1.0), 0.45) if _is_slowed else base_color
		if _is_slowed:
			_state_label.text = "SLOW"
			_state_label.modulate = Color(0.55, 0.92, 1.0, 1.0)
			_state_label.visible = true
		elif is_boss:
			_state_label.text = "BOSS P%d" % boss_phase
			_state_label.modulate = Color(0.95, 0.72, 1.0, 1.0)
			_state_label.visible = true
		else:
			_state_label.visible = false

	# Clear greybox telegraph bar during WINDUP.
	if ai_state == EnemyController.AIState.WINDUP:
		_telegraph_bar.visible = true
		if telegraph_kind == 3:
			# Full-width room-wide Cavern Tremor warning pulse.
			var span: float = 720.0 * maxf(0.25, _telegraph_progress)
			_telegraph_bar.color = Color(0.98, 0.25, 0.85, 0.35 + 0.45 * _telegraph_progress)
			_telegraph_bar.size = Vector2(span, 14.0)
			_telegraph_bar.position = Vector2(-span * 0.5, -14.0)
		elif telegraph_kind == 4:
			# Phase 2 transition shock ring.
			var ring_w: float = 240.0 * maxf(0.3, _telegraph_progress)
			_telegraph_bar.color = Color(0.86, 0.42, 1.0, 0.55)
			_telegraph_bar.size = Vector2(ring_w, 12.0)
			_telegraph_bar.position = Vector2(-ring_w * 0.5, -sz.y * 0.5 - 6.0)
		else:
			_telegraph_bar.color = Color(tele_color.r, tele_color.g, tele_color.b, 0.45 + 0.4 * _telegraph_progress)
			var is_charge: bool = (telegraph_kind == 2) or (telegraph_kind == 0 and _config != null and _config.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE)
			var length: float = (210.0 if is_charge else 160.0) * maxf(0.25, _telegraph_progress)
			var bar_h: float = 12.0 if is_charge else 7.0
			var bar_y: float = -sz.y * 0.5 - bar_h * 0.5 if is_charge else -bar_h
			_telegraph_bar.size = Vector2(length, bar_h)
			if _facing >= 0:
				_telegraph_bar.position = Vector2(sz.x * 0.5, bar_y)
			else:
				_telegraph_bar.position = Vector2(-sz.x * 0.5 - length, bar_y)
	else:
		_telegraph_bar.visible = false

	_current_body_color = _body_rect.color
	if _hit_flash_timer > 0.0:
		_body_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	if _overlay_draw != null and DisplayServer.get_name() != "headless":
		var overlay_sig: String = _build_overlay_signature()
		if overlay_sig != _last_overlay_sig:
			_last_overlay_sig = overlay_sig
			_overlay_draw.queue_redraw()


func _build_overlay_signature() -> String:
	var tnt_bucket: int = int(ceilf(taunt_remaining * 2.0)) if taunt_remaining > 0.05 else 0
	if statuses.is_empty():
		return "%d:%d" % [target_peer_id, tnt_bucket]
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%d:%d" % [target_peer_id, tnt_bucket])
	var count: int = mini(statuses.size(), 5)
	for i: int in range(count):
		var arr: Array = statuses[i] as Array
		if arr.size() >= 4:
			parts.append("%s:%d:%d" % [str(arr[0]), int(roundf(float(arr[1]) * 5.0)), int(arr[3])])
	return "|".join(parts)


func _process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _body_rect != null:
			_body_rect.color = Color(1.0, 1.0, 1.0, 1.0) if _hit_flash_timer > 0.0 else _current_body_color

	# Visual-only micro-hitstop freeze/jitter on heavy impacts while server simulation keeps ticking.
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		if _body_rect != null:
			var jitter_x: float = (_hit_dir_x * 2.5) + randf_range(-2.2, 2.2)
			var jitter_y: float = randf_range(-1.6, 1.6)
			_body_rect.position = _base_body_pos + Vector2(jitter_x, jitter_y)
		return

	if _body_rect != null and _body_rect.position != _base_body_pos:
		_body_rect.position = _base_body_pos

	global_position = global_position.lerp(_target_pos, 1.0 - exp(-18.0 * delta))
