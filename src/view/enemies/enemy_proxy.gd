class_name EnemyProxy
extends Node2D
## Client-only visual proxy for a server-authoritative enemy or boss (Slice 0.8c pixel-art pipeline).
## Loads foot-anchored AnimatedSprite2D frames (+ optional unshaded emissive overlay) from MobConfig
## via AsepriteFramesCache, falling back cleanly to greybox BodyRect/FacingMarker when un-arted.
## Preserves PHYSICS_INTERPOLATION_MODE_OFF, dirty-flagged HUD redraws, and zero idle queue_redraw().

signal windup_started(world_pos: Vector2, is_boss_mob: bool)


class StatusAggroOverlay extends Node2D:
	var proxy_ref: EnemyProxy = null

	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or proxy_ref == null:
			return
		var vh: float = proxy_ref.get_visual_height()
		var font: Font = ThemeDB.fallback_font

		if proxy_ref.target_peer_id > 0:
			var is_me: bool = (proxy_ref.local_peer_id > 0 and proxy_ref.target_peer_id == proxy_ref.local_peer_id)
			var pip_pos: Vector2 = Vector2(26.0, -vh - 7.0)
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
			var by: float = -vh - 41.0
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
const MOVE_HOLD_GRACE_SEC: float = 0.11
const HIT_ANIM_DURATION_SEC: float = 0.22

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
var _prev_snap_pos: Vector2 = Vector2.ZERO
var _has_prev_snap: bool = false
var _move_hold_timer: float = 0.0
var _hit_anim_timer: float = 0.0
var _facing: int = -1
var _telegraph_progress: float = 0.0
var _is_slowed: bool = false
var _hit_flash_timer: float = 0.0
var _hitstop_timer: float = 0.0
var _hit_dir_x: float = 1.0
var _base_body_pos: Vector2 = Vector2.ZERO
var _current_body_color: Color = Color(0.6, 0.3, 0.3, 1.0)
var _current_sprite_modulate: Color = Color.WHITE
var _last_overlay_sig: String = ""

# Pixel-art rig fields (client-only; skipped when sprite_sheet_path is empty)
var _uses_sprite: bool = false
var _visual_height: float = 24.0
var _sprite_pivot: Node2D = null
var _body_sprite: AnimatedSprite2D = null
var _emissive_sprite: AnimatedSprite2D = null
var _last_emissive_anim: StringName = &""
var _last_emissive_frame: int = -1
var _last_emissive_flip: bool = false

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


## Guardrail: Anchors overhead HP bar, aggro pip, status badges, and labels cleanly above
## the full rendered sprite height (e.g., 64px for Stoneback Matriarch) so UI never clips horns/plates.
func get_visual_height() -> float:
	return _visual_height


func configure(snap: EnemySnapshot, viewer_peer_id: int = 0) -> void:
	mob_uid = snap.mob_uid
	local_peer_id = viewer_peer_id
	var path: String = str(MOB_CONFIG_MAP.get(snap.mob_id, "res://data/mobs/cave_spider.tres"))
	var res: Resource = load(path)
	if res is MobConfig:
		_config = res as MobConfig

	global_position = snap.position
	_target_pos = snap.position
	_prev_snap_pos = snap.position
	_has_prev_snap = true
	_move_hold_timer = 0.0
	_hit_anim_timer = 0.0

	_setup_sprites()
	_apply_config_geometry()
	apply_snapshot(snap)


func _setup_sprites() -> void:
	_uses_sprite = false
	var sz: Vector2 = get_body_size()
	_visual_height = sz.y

	if DisplayServer.get_name() == "headless" or _config == null or _config.sprite_sheet_path.is_empty():
		if _body_rect != null:
			_body_rect.visible = true
		if _facing_marker != null:
			_facing_marker.visible = true
		return

	var body_frames: SpriteFrames = AsepriteFramesCache.get_frames(_config.sprite_sheet_path)
	if body_frames == null:
		return

	_uses_sprite = true
	if _body_rect != null:
		_body_rect.visible = false
	if _facing_marker != null:
		_facing_marker.visible = false

	# Derive rendered sprite height automatically from first idle frame for exact overhead HUD clearance.
	var probe_anim: StringName = &"idle" if body_frames.has_animation(&"idle") else body_frames.get_animation_names()[0]
	if body_frames.get_frame_count(probe_anim) > 0:
		var f_tex: Texture2D = body_frames.get_frame_texture(probe_anim, 0)
		if f_tex != null:
			var sprite_top_h: float = f_tex.get_height() * 0.5 - _config.sprite_offset.y
			_visual_height = maxf(sz.y, sprite_top_h)

	if _sprite_pivot == null:
		_sprite_pivot = Node2D.new()
		_sprite_pivot.name = "SpritePivot"
		_sprite_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_sprite_pivot)

	if _body_sprite == null:
		_body_sprite = AnimatedSprite2D.new()
		_body_sprite.name = "BodySprite"
		_body_sprite.centered = true
		_body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Guardrail: Enemy bodies stay shaded (light_mask = 1, material = null) for cavern lighting.
		_body_sprite.light_mask = 1
		_body_sprite.material = null
		_body_sprite.frame_changed.connect(_on_body_frame_changed)
		_body_sprite.animation_changed.connect(_on_body_frame_changed)
		_sprite_pivot.add_child(_body_sprite)

	_body_sprite.offset = _config.sprite_offset
	_body_sprite.sprite_frames = body_frames
	_body_sprite.play(&"idle" if body_frames.has_animation(&"idle") else probe_anim)

	# Guardrail: Cleanly skip/hide emissive layer when emissive_sheet_path is empty (e.g., Tunnel Boar).
	if not _config.emissive_sheet_path.is_empty():
		var em_frames: SpriteFrames = AsepriteFramesCache.get_frames(_config.emissive_sheet_path)
		if em_frames != null:
			if _emissive_sprite == null:
				_emissive_sprite = AnimatedSprite2D.new()
				_emissive_sprite.name = "EmissiveSprite"
				_emissive_sprite.centered = true
				_emissive_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				# Guardrail: Emissive eyes/obsidian veins stay unshaded (light_mask = 0).
				_emissive_sprite.light_mask = 0
				_emissive_sprite.material = LightTextureCache.get_unshaded_material()
				_sprite_pivot.add_child(_emissive_sprite)
			_emissive_sprite.offset = _config.sprite_offset
			_emissive_sprite.sprite_frames = em_frames
			_emissive_sprite.visible = true
			_sync_emissive_layer(true)
	elif _emissive_sprite != null:
		_emissive_sprite.visible = false
		_emissive_sprite.sprite_frames = null


func _apply_config_geometry() -> void:
	var sz: Vector2 = get_body_size()
	var vh: float = get_visual_height()
	_body_rect.size = sz
	_base_body_pos = Vector2(-sz.x * 0.5, -sz.y)
	_body_rect.position = _base_body_pos

	_hp_bg.position = Vector2(-20.0, -vh - 10.0)
	_hp_fill.position = Vector2(-19.0, -vh - 9.0)
	_state_label.position = Vector2(-48.0, -vh - 28.0)


func trigger_hit_flash(is_heavy: bool, dir_x: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_hit_flash_timer = 0.075 if is_heavy else 0.06
	_hit_dir_x = 1.0 if dir_x >= 0.0 else -1.0
	if is_heavy:
		_hitstop_timer = 0.048
	if _uses_sprite and ai_state != EnemyController.AIState.WINDUP and ai_state != EnemyController.AIState.ATTACK:
		_hit_anim_timer = HIT_ANIM_DURATION_SEC
		_update_sprite_animation()
	_apply_visual_tint()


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
	# Guardrail: Stable move vs. idle detection strictly inside apply_snapshot() with ~0.11s grace hold.
	if _has_prev_snap and absf(snap.position.x - _prev_snap_pos.x) > 0.6:
		_move_hold_timer = MOVE_HOLD_GRACE_SEC
	_prev_snap_pos = snap.position
	_has_prev_snap = true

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
		_hit_anim_timer = 0.0

	var ratio: float = clampf(snap.hp / maxf(1.0, snap.max_hp), 0.0, 1.0)
	_hp_fill.size.x = 38.0 * ratio

	var sz: Vector2 = get_body_size()
	if not _uses_sprite:
		_facing_marker.scale.x = float(_facing)
		_facing_marker.position = Vector2(0.0, -sz.y * 0.55)

	var base_color: Color = _config.body_color if _config != null else Color(0.6, 0.3, 0.3, 1.0)
	var tele_color: Color = _config.telegraph_color if _config != null else Color(1.0, 0.4, 0.2, 1.0)
	if is_boss and boss_phase >= 2:
		base_color = base_color.lerp(Color(0.65, 0.22, 0.88, 1.0), 0.45)

	var sprite_tint: Color = Color.WHITE
	if ai_state == EnemyController.AIState.EVADE_RESET:
		_current_body_color = Color(0.75, 0.78, 0.85, 0.6)
		sprite_tint = Color(0.72, 0.80, 0.96, 0.55)
		_state_label.text = "EVADE"
		_state_label.modulate = Color(0.85, 0.9, 1.0, 1.0)
		_state_label.visible = true
	elif ai_state == EnemyController.AIState.STAGGERED:
		_current_body_color = Color(1.0, 0.72, 0.24, 1.0)
		sprite_tint = Color(1.22, 0.84, 0.38, 1.0)
		_state_label.text = "STAGGER"
		_state_label.modulate = Color(1.0, 0.78, 0.26, 1.0)
		_state_label.visible = true
	elif ai_state == EnemyController.AIState.WINDUP:
		if telegraph_kind == 3:
			_current_body_color = base_color.lerp(Color(0.95, 0.25, 0.95, 1.0), 0.55 + 0.45 * _telegraph_progress)
			sprite_tint = Color(1.16, 0.92, 1.24, 1.0)
			_state_label.text = "TREMOR!"
			_state_label.modulate = Color(1.0, 0.42, 0.96, 1.0)
		elif telegraph_kind == 4:
			_current_body_color = Color(0.88, 0.35, 1.0, 1.0)
			sprite_tint = Color(1.22, 0.88, 1.32, 1.0)
			_state_label.text = "PHASE 2!"
			_state_label.modulate = Color(0.92, 0.52, 1.0, 1.0)
		else:
			_current_body_color = base_color.lerp(tele_color, 0.5 + 0.5 * _telegraph_progress)
			sprite_tint = Color.WHITE.lerp(Color(1.20, 0.92, 0.82, 1.0), _telegraph_progress)
			_state_label.text = "CHARGE!" if telegraph_kind == 2 else ("WAVE!" if is_boss else "!")
			_state_label.modulate = tele_color
		_state_label.visible = true
	elif ai_state == EnemyController.AIState.ATTACK:
		_current_body_color = tele_color
		sprite_tint = Color(1.14, 0.96, 0.90, 1.0)
		_state_label.visible = false
	else:
		_current_body_color = base_color.lerp(Color(0.45, 0.85, 1.0, 1.0), 0.45) if _is_slowed else base_color
		sprite_tint = Color(0.60, 0.92, 1.18, 1.0) if _is_slowed else Color.WHITE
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

	_current_sprite_modulate = sprite_tint
	_apply_visual_tint()

	if _uses_sprite:
		_update_sprite_animation()

	# Clear unshaded telegraph bar during WINDUP (anchored to gameplay hitbox height for honest jump/block reads).
	if ai_state == EnemyController.AIState.WINDUP:
		_telegraph_bar.visible = true
		if telegraph_kind == 3:
			var span: float = 720.0 * maxf(0.25, _telegraph_progress)
			_telegraph_bar.color = Color(0.98, 0.25, 0.85, 0.35 + 0.45 * _telegraph_progress)
			_telegraph_bar.size = Vector2(span, 14.0)
			_telegraph_bar.position = Vector2(-span * 0.5, -14.0)
		elif telegraph_kind == 4:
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

	if _overlay_draw != null and DisplayServer.get_name() != "headless":
		var overlay_sig: String = _build_overlay_signature()
		if overlay_sig != _last_overlay_sig:
			_last_overlay_sig = overlay_sig
			_overlay_draw.queue_redraw()


func _apply_visual_tint() -> void:
	if _uses_sprite and _body_sprite != null:
		if _hit_flash_timer > 0.0:
			var a: float = _current_sprite_modulate.a
			_body_sprite.modulate = Color(2.6, 2.6, 2.6, a)
		else:
			_body_sprite.modulate = _current_sprite_modulate
		if _emissive_sprite != null and _emissive_sprite.visible:
			var em_alpha: float = _current_sprite_modulate.a
			if is_boss and (boss_phase >= 2 or ai_state == EnemyController.AIState.WINDUP):
				_emissive_sprite.modulate = Color(1.38, 1.15, 1.48, em_alpha)
			else:
				_emissive_sprite.modulate = Color(1.0, 1.0, 1.0, em_alpha)
	elif _body_rect != null:
		_body_rect.color = Color(1.0, 1.0, 1.0, 1.0) if _hit_flash_timer > 0.0 else _current_body_color


func _pick_target_anim() -> StringName:
	if _body_sprite == null or _body_sprite.sprite_frames == null:
		return &"idle"
	var sf: SpriteFrames = _body_sprite.sprite_frames
	if ai_state == EnemyController.AIState.WINDUP:
		if (telegraph_kind == 3 or telegraph_kind == 4) and sf.has_animation(&"roar"):
			return &"roar"
		return &"windup" if sf.has_animation(&"windup") else &"idle"
	if ai_state == EnemyController.AIState.ATTACK:
		return &"attack" if sf.has_animation(&"attack") else &"idle"
	if ai_state == EnemyController.AIState.STAGGERED or _hit_anim_timer > 0.0:
		return &"hit" if sf.has_animation(&"hit") else &"idle"
	if ai_state == EnemyController.AIState.RECOVERY:
		return &"idle"
	if _move_hold_timer > 0.0 and sf.has_animation(&"move"):
		return &"move"
	return &"idle"


func _update_sprite_animation() -> void:
	if _body_sprite == null or _body_sprite.sprite_frames == null:
		return
	var target_anim: StringName = _pick_target_anim()
	var want_flip: bool = (_facing < 0)
	var flip_changed: bool = _body_sprite.flip_h != want_flip
	if flip_changed:
		_body_sprite.flip_h = want_flip

	var anim_changed: bool = _body_sprite.animation != target_anim
	if anim_changed:
		_body_sprite.animation = target_anim
		_body_sprite.frame = 0
		_body_sprite.frame_progress = 0.0
		_body_sprite.play(target_anim)
	elif not _body_sprite.is_playing():
		var loops: bool = _body_sprite.sprite_frames.get_animation_loop(target_anim)
		var last_frm: int = maxi(0, _body_sprite.sprite_frames.get_frame_count(target_anim) - 1)
		if loops or _body_sprite.frame < last_frm:
			_body_sprite.play(target_anim)

	if flip_changed or anim_changed:
		_sync_emissive_layer(false)


func _on_body_frame_changed() -> void:
	_sync_emissive_layer(false)


func _sync_emissive_layer(force: bool = false) -> void:
	if _emissive_sprite == null or not _emissive_sprite.visible or _emissive_sprite.sprite_frames == null or _body_sprite == null:
		return
	var anim: StringName = _body_sprite.animation
	var frm: int = _body_sprite.frame
	var flipped: bool = _body_sprite.flip_h
	if not force and anim == _last_emissive_anim and frm == _last_emissive_frame and flipped == _last_emissive_flip:
		return
	_last_emissive_anim = anim
	_last_emissive_frame = frm
	_last_emissive_flip = flipped
	if _emissive_sprite.sprite_frames.has_animation(anim):
		if _emissive_sprite.animation != anim:
			_emissive_sprite.animation = anim
		var clamped_frm: int = mini(frm, maxi(0, _emissive_sprite.sprite_frames.get_frame_count(anim) - 1))
		if _emissive_sprite.frame != clamped_frm:
			_emissive_sprite.frame = clamped_frm
		_emissive_sprite.frame_progress = _body_sprite.frame_progress
		if _emissive_sprite.flip_h != flipped:
			_emissive_sprite.flip_h = flipped
		if _emissive_sprite.is_playing():
			_emissive_sprite.stop()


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
		if _hit_flash_timer <= 0.0:
			_apply_visual_tint()

	if _move_hold_timer > 0.0:
		_move_hold_timer = maxf(0.0, _move_hold_timer - delta)
		if _move_hold_timer <= 0.0 and _uses_sprite:
			_update_sprite_animation()

	if _hit_anim_timer > 0.0:
		_hit_anim_timer = maxf(0.0, _hit_anim_timer - delta)
		if _hit_anim_timer <= 0.0 and _uses_sprite:
			_update_sprite_animation()

	# Visual-only micro-hitstop freeze/jitter on heavy impacts while server simulation keeps ticking.
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		var jitter: Vector2 = Vector2((_hit_dir_x * 2.5) + randf_range(-2.2, 2.2), randf_range(-1.6, 1.6))
		if _uses_sprite and _sprite_pivot != null:
			_sprite_pivot.position = jitter
		elif _body_rect != null:
			_body_rect.position = _base_body_pos + jitter
		return

	if _uses_sprite and _sprite_pivot != null:
		if _sprite_pivot.position != Vector2.ZERO:
			_sprite_pivot.position = Vector2.ZERO
	elif _body_rect != null and _body_rect.position != _base_body_pos:
		_body_rect.position = _base_body_pos

	global_position = global_position.lerp(_target_pos, 1.0 - exp(-18.0 * delta))
