class_name PlayerVisuals
extends Node2D
## Sprite-ready client-only player visuals (Slice 0.7 Modular Pixel-Art Rig).
## LayeredCharacterRig + ShieldBar + SpiritBarrierOverlay sit under foot-anchored VisualPivot (0, 0)
## so squash/stretch/lean/lunge transfer 1-for-1 onto pixel-art layers without floating, floor clipping,
## or distorting overhead indicators (DodgeCooldownPip, LedgeIndicator, NameLabel, [F] Interact, SpeechBubble).

class ClassCueOverlay extends Node2D:
	var is_ghost: bool = false
	var is_crouched: bool = false
	var is_casting_spell: bool = false
	var cast_progress: float = 0.0
	var is_chi_empowered: bool = false
	var is_stealthed: bool = false
	var stealth_ally_visible: bool = true
	var aura_phase: float = 0.0

	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or is_ghost:
			return
		var center: Vector2 = Vector2(0.0, -14.0 if is_crouched else -24.0)

		# Wizard diegetic Pyroclasm / spell cast charge-up ring (unshaded).
		if is_casting_spell and cast_progress > 0.001:
			var outer_r: float = lerpf(32.0, 16.0, cast_progress)
			var ring_col: Color = Color(1.0, 0.54, 0.18, 0.40 + 0.55 * cast_progress)
			draw_circle(center, outer_r * 0.65, Color(1.0, 0.42, 0.14, 0.18 * cast_progress))
			draw_arc(center, outer_r, aura_phase, aura_phase + TAU * cast_progress, 28, ring_col, 2.6)
			draw_arc(center, outer_r - 4.0, 0.0, TAU, 24, Color(1.0, 0.86, 0.42, 0.30 + 0.45 * cast_progress), 1.4)

		# Monk unmistakable glowing gold aura + orbiting Chi orb (unshaded).
		if is_chi_empowered:
			var pulse: float = 0.5 + 0.5 * sin(aura_phase * 1.4)
			var aura_r: float = 21.0 + 2.5 * pulse
			draw_circle(center, aura_r, Color(1.0, 0.86, 0.28, 0.14 + 0.08 * pulse))
			draw_arc(center, aura_r, 0.0, TAU, 28, Color(1.0, 0.88, 0.32, 0.60 + 0.35 * pulse), 2.0)
			var orb_pos: Vector2 = center + Vector2(cos(aura_phase * 1.5) * 20.0, sin(aura_phase * 1.5) * 14.0)
			draw_circle(orb_pos, 4.2, Color(1.0, 0.94, 0.55, 0.98))
			draw_circle(orb_pos, 7.0, Color(1.0, 0.82, 0.22, 0.38))

		# Bandit Vanish stealth shimmer ring (unshaded, visible to self & party).
		if is_stealthed and stealth_ally_visible:
			var sp: float = 0.5 + 0.5 * sin(aura_phase * 1.6)
			draw_arc(center, 22.0 + 2.0 * sp, 0.0, TAU, 24, Color(0.66, 0.54, 1.0, 0.38 + 0.25 * sp), 1.6)


const GHOST_MODULATE: Color = Color(0.62, 0.94, 1.0, 0.48)
const STEALTH_ALLY_MODULATE: Color = Color(0.58, 0.50, 0.94, 0.38)
const STEALTH_OTHER_MODULATE: Color = Color(0.42, 0.38, 0.65, 0.08)
const RECONCILE_DECAY_SPEED: float = 18.0
const SPEECH_BUBBLE_DURATION_SEC: float = 4.5
const SPEECH_BUBBLE_FADE_SEC: float = 0.65

# Tunable VisualPivot kinesthetics constants (subtle & crisp for pixel art)
const JUMP_STRETCH_SCALE: Vector2 = Vector2(0.90, 1.12)
const JUMP_STRETCH_SEC: float = 0.08
const LAND_SQUASH_SEC: float = 0.10
const AUTO_RUN_LEAN_DEG: float = 4.0
const MANTLE_TUCK_SCALE: Vector2 = Vector2(0.93, 0.87)
const CROUCH_SQUASH_SCALE: Vector2 = Vector2(1.06, 0.72)
const PIVOT_SCALE_RETURN_SPEED: float = 18.0
const PIVOT_ROT_RETURN_SPEED: float = 16.0

@onready var _visual_pivot: Node2D = $VisualPivot
@onready var _rig: LayeredCharacterRig = get_node_or_null("VisualPivot/LayeredCharacterRig") as LayeredCharacterRig
@onready var _shield_bar: ColorRect = get_node_or_null("VisualPivot/ShieldBar") as ColorRect
@onready var _ledge_indicator: ColorRect = $LedgeIndicator
@onready var _dodge_cd_pip: ColorRect = $DodgeCooldownPip

var _controller: PlayerController = null
var _reconcile_offset: Vector2 = Vector2.ZERO
var _remote_tint: Color = Color.WHITE
var _facing: int = 1
var _current_move_state: PlayerController.MoveState = PlayerController.MoveState.IDLE
var _is_crouched: bool = false
var _is_ghost: bool = false
var _is_stealthed: bool = false
var _stealth_ally_visible: bool = true
var _is_channeling_pose: bool = false
var _climb_moving: bool = false
var _has_shield: bool = false
var _is_chi_empowered: bool = false
var _equipped_ids: Dictionary = {}
var _race_id: String = "human"
var _activity_kind: int = 0
var _activity_tool_tier: int = 0
var _activity_anim_time: float = 0.0

var _barrier_outline: ColorRect = null
var _chi_pip: ColorRect = null
var _cue_overlay: ClassCueOverlay = null
var _lantern: PointLight2D = null
var _lantern_base_energy: float = 0.0
var _speech_bubble: WorldSpeechBubble = null

# Kinesthetics & combat juice timers
var _hit_flash_timer: float = 0.0
var _hitstop_timer: float = 0.0
var _hit_dir_x: float = 1.0
var _lunge_timer: float = 0.0
var _lunge_duration: float = 0.14
var _lunge_dir: int = 1
var _lunge_strength: float = 1.0
var _lunge_is_recoil: bool = false
var _block_flash_timer: float = 0.0
var _squash_timer: float = 0.0
var _squash_total: float = 0.08
var _squash_target_scale: Vector2 = Vector2.ONE


func _ready() -> void:
	# Guardrail: PlayerVisuals animates local _reconcile_offset and VisualPivot in _process();
	# disabling local physics interpolation preserves parent CharacterBody2D's smooth global interpolation
	# without double-interpolating local squash/lean/lunge transforms.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return

	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	if _ledge_indicator != null:
		_ledge_indicator.visible = false
		_ledge_indicator.light_mask = 0
		_ledge_indicator.material = unshaded
	if _dodge_cd_pip != null:
		_dodge_cd_pip.visible = false
		_dodge_cd_pip.light_mask = 0
		_dodge_cd_pip.material = unshaded
	if _shield_bar != null:
		_shield_bar.visible = false
		_shield_bar.light_mask = 0
		_shield_bar.material = unshaded

	_create_buff_indicators()
	if _rig != null and _race_id != "human":
		_rig.apply_race(_race_id)

	var parent_node: Node = get_parent()
	if parent_node is PlayerController:
		_controller = parent_node as PlayerController
		_controller.state_changed.connect(_on_state_changed)
		_controller.facing_changed.connect(_on_facing_changed)
		_controller.dodge_cooldown_changed.connect(_on_dodge_cooldown_changed)
		_controller.ledge_opportunity_changed.connect(_on_ledge_opportunity_changed)
		_apply_state_visual(_controller.current_state)
		_apply_facing(_controller.facing)


## Client-only personal lantern (never created on --headless or server simulation SubViewports).
func enable_personal_lantern(cfg: FloorAtmosphereConfig, is_remote_peer: bool) -> void:
	if DisplayServer.get_name() == "headless" or cfg == null:
		return
	if _lantern == null:
		_lantern = PointLight2D.new()
		_lantern.name = "PersonalLantern"
		_lantern.position = Vector2(0.0, -28.0)
		_lantern.texture = LightTextureCache.get_radial_light()
		_lantern.blend_mode = Light2D.BLEND_MODE_ADD
		_lantern.range_item_cull_mask = 1
		add_child(_lantern)
	_lantern.color = cfg.player_lantern_color
	_lantern.texture_scale = cfg.player_lantern_scale * (0.85 if is_remote_peer else 1.0)
	_lantern_base_energy = cfg.remote_lantern_energy if is_remote_peer else cfg.local_lantern_energy
	_sync_lantern_energy()


func set_lantern_enabled(enabled: bool) -> void:
	if _lantern != null:
		_lantern.enabled = enabled


func is_lantern_active() -> bool:
	return _lantern != null and _lantern.enabled and _lantern.energy > 0.001


func _sync_lantern_energy() -> void:
	if _lantern == null:
		return
	if _is_ghost:
		_lantern.energy = _lantern_base_energy * 0.45
	elif _is_stealthed:
		_lantern.energy = _lantern_base_energy * (0.35 if _stealth_ally_visible else 0.0)
	else:
		_lantern.energy = _lantern_base_energy


func _create_buff_indicators() -> void:
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()

	_barrier_outline = ColorRect.new()
	_barrier_outline.name = "SpiritBarrierOverlay"
	_barrier_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barrier_outline.size = Vector2(28.0, 44.0)
	_barrier_outline.position = Vector2(-14.0, -44.0)
	_barrier_outline.color = Color(0.42, 0.94, 1.0, 0.24)
	_barrier_outline.light_mask = 0
	_barrier_outline.material = unshaded
	_barrier_outline.visible = false
	_visual_pivot.add_child(_barrier_outline)

	_chi_pip = ColorRect.new()
	_chi_pip.name = "ChiEmpoweredPip"
	_chi_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chi_pip.size = Vector2(8.0, 8.0)
	_chi_pip.position = Vector2(-4.0, -62.0)
	_chi_pip.color = Color(1.0, 0.88, 0.34, 0.95)
	_chi_pip.light_mask = 0
	_chi_pip.material = unshaded
	_chi_pip.visible = false
	add_child(_chi_pip)

	_cue_overlay = ClassCueOverlay.new()
	_cue_overlay.name = "ClassCueOverlay"
	_cue_overlay.z_index = 4
	_cue_overlay.light_mask = 0
	_cue_overlay.material = unshaded
	add_child(_cue_overlay)


func set_shield_visual(active: bool) -> void:
	if _has_shield == active and (_barrier_outline == null or _barrier_outline.visible == (active and not _is_ghost)):
		return
	_has_shield = active
	if _barrier_outline != null and DisplayServer.get_name() != "headless":
		_barrier_outline.visible = active and not _is_ghost


func set_chi_visual(active: bool) -> void:
	if _is_chi_empowered == active:
		return
	_is_chi_empowered = active
	if _chi_pip != null and DisplayServer.get_name() != "headless":
		_chi_pip.visible = active and not _is_ghost
	if _cue_overlay != null:
		_cue_overlay.is_chi_empowered = active
		_cue_overlay.queue_redraw()


func set_cast_progress(progress: float, is_casting_spell: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var clamped: float = clampf(progress, 0.0, 1.0)
	# Only spell casts drive the rig's &"cast" body pose; gathering/crafting activities keep clean &"idle" hand alignment.
	var next_chan: bool = is_casting_spell and clamped > 0.001 and not _is_ghost
	var chan_changed: bool = (_is_channeling_pose != next_chan)
	_is_channeling_pose = next_chan
	if _cue_overlay != null:
		var active: bool = is_casting_spell and clamped > 0.001
		var changed: bool = (_cue_overlay.is_casting_spell != active) or (absf(_cue_overlay.cast_progress - clamped) > 0.005)
		_cue_overlay.cast_progress = clamped
		_cue_overlay.is_casting_spell = active
		if changed:
			_cue_overlay.queue_redraw()
	if chan_changed:
		_push_rig_state()


func set_activity_state(activity_kind: int, tool_tier: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var eff_kind: int = 0 if _is_ghost else activity_kind
	var eff_tier: int = clampi(tool_tier, 0, 2)
	if eff_kind == _activity_kind and eff_tier == _activity_tool_tier:
		return
	if eff_kind != _activity_kind:
		_activity_anim_time = 0.0
	_activity_kind = eff_kind
	_activity_tool_tier = eff_tier
	if _rig != null:
		_rig.set_activity_state(_activity_kind, _activity_tool_tier)
	_push_rig_state()


func set_climb_moving(moving: bool) -> void:
	if _climb_moving == moving:
		return
	_climb_moving = moving
	_push_rig_state()


func trigger_jump_stretch() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_squash_target_scale = JUMP_STRETCH_SCALE
	_squash_total = JUMP_STRETCH_SEC
	_squash_timer = JUMP_STRETCH_SEC


func trigger_land_squash(impact_speed_y: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var intensity: float = clampf((impact_speed_y - 120.0) / 520.0, 0.0, 1.0)
	var sx: float = lerpf(1.07, 1.18, intensity)
	var sy: float = lerpf(0.93, 0.84, intensity)
	_squash_target_scale = Vector2(sx, sy)
	_squash_total = LAND_SQUASH_SEC
	_squash_timer = LAND_SQUASH_SEC


func trigger_hit_flash(is_heavy: bool, dir_x: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_hit_flash_timer = 0.075 if is_heavy else 0.06
	_hit_dir_x = 1.0 if dir_x >= 0.0 else -1.0
	if is_heavy:
		_hitstop_timer = 0.045
		if _rig != null:
			_rig.clear_attack_facing_lock()
	if _rig != null:
		_rig.set_hit_flash(true)


func _resolve_weapon_attack_anim_duration() -> float:
	var anim_dur: float = LayeredCharacterRig.ATTACK_ANIM_DURATION_SEC
	var wid: String = str(_equipped_ids.get("weapon", ""))
	if not wid.is_empty():
		var wcfg: ItemConfig = ItemRegistry.get_item(wid)
		if wcfg != null:
			anim_dur = float(wcfg.get_effective_attack_profile().get("anim_duration", anim_dur))
			var oh_id: String = str(_equipped_ids.get("offhand", ""))
			if not oh_id.is_empty() and wcfg.weapon_type == ItemConfig.WeaponType.DAGGER:
				var oh_cfg: ItemConfig = ItemRegistry.get_item(oh_id)
				if oh_cfg != null and oh_cfg.weapon_type == ItemConfig.WeaponType.DAGGER:
					anim_dur *= ItemConfig.DUAL_WIELD_SPEED_MULT
	else:
		anim_dur = float(ItemConfig.get_archetype_defaults(ItemConfig.WeaponType.NUNCHUCKS).get("anim_duration", 0.22))
	return anim_dur


func trigger_melee_lunge(dir_x: int, is_heavy: bool, anim_dur_override: float = -1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_lunge_dir = 1 if dir_x >= 0 else -1
	_lunge_duration = 0.16 if is_heavy else 0.12
	_lunge_timer = _lunge_duration
	_lunge_strength = 1.45 if is_heavy else 1.0
	_lunge_is_recoil = false
	if _rig != null:
		var anim_dur: float = anim_dur_override if anim_dur_override > 0.05 else _resolve_weapon_attack_anim_duration()
		var lock_dur: float = clampf(anim_dur * 0.65, PlayerController.ATTACK_FACING_LOCK_MIN_SEC, PlayerController.ATTACK_FACING_LOCK_MAX_SEC)
		_rig.lock_attack_facing(_lunge_dir, lock_dur)
		_rig.trigger_attack_anim(anim_dur)


## Snappy ranged draw/release & wand-flick recoil beat with tight facing lock (0.14s-0.20s) on local & remote peers.
func trigger_ranged_release(dir_x: int, is_heavy: bool = false, anim_dur_override: float = -1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shot_dir: int = 1 if dir_x >= 0 else -1
	_lunge_dir = shot_dir
	_lunge_duration = 0.15 if is_heavy else 0.10
	_lunge_timer = _lunge_duration
	_lunge_strength = 0.72 if is_heavy else 0.42
	_lunge_is_recoil = true
	if _rig != null:
		var anim_dur: float = anim_dur_override if anim_dur_override > 0.05 else _resolve_weapon_attack_anim_duration()
		var lock_dur: float = clampf(anim_dur * 0.62, PlayerController.ATTACK_FACING_LOCK_MIN_SEC, 0.20)
		_rig.lock_attack_facing(shot_dir, lock_dur)
		_rig.trigger_attack_anim(anim_dur)


func trigger_attack_anim(dir_x: int = 0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _rig != null:
		var anim_dur: float = _resolve_weapon_attack_anim_duration()
		if dir_x != 0:
			_rig.lock_attack_facing(1 if dir_x > 0 else -1, PlayerController.ATTACK_FACING_LOCK_MIN_SEC)
		_rig.trigger_attack_anim(anim_dur)


func get_silhouette_snapshot() -> Dictionary:
	if _rig != null:
		return _rig.get_silhouette_snapshot()
	return {}


## Returns the exact interpolated world-space shoulder/hand pivot currently rendered on screen
## (incorporating physics interpolation, reconciliation smoothing, and VisualPivot lunge offset).
func get_rendered_shoulder_pivot() -> Vector2:
	var base_feet: Vector2 = global_position
	if _controller != null and is_instance_valid(_controller):
		base_feet = _controller.get_interpolated_global_position() + position
	else:
		var parent_n: Node2D = get_parent() as Node2D
		if parent_n != null and is_instance_valid(parent_n):
			base_feet = parent_n.global_position + position
	var pivot_off: Vector2 = _visual_pivot.position if _visual_pivot != null else Vector2.ZERO
	var pivot_sy: float = _visual_pivot.scale.y if _visual_pivot != null else 1.0
	return base_feet + pivot_off + Vector2(0.0, -24.0 * pivot_sy)


func get_rendered_feet_position() -> Vector2:
	return get_rendered_shoulder_pivot() + Vector2(0.0, 24.0)


## Returns the exact interpolated world-space weapon tip/muzzle pivot matching server CombatZoneRuntime math.
func get_rendered_muzzle_pivot(dir_x: int, aim_dir: Vector2, visual_kind: int) -> Vector2:
	var race_cfg: RaceConfig = RaceRegistry.get_race(_race_id)
	var race_off: Vector2i = race_cfg.get_slot_offset("weapon") if race_cfg != null else Vector2i.ZERO
	return CombatZoneRuntime.compute_projectile_muzzle_origin(
		get_rendered_feet_position(),
		dir_x,
		aim_dir,
		visual_kind,
		race_off
	)


func get_attack_anim_duration() -> float:
	return _resolve_weapon_attack_anim_duration()


func trigger_block_flash(is_heavy: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_block_flash_timer = 0.22 if is_heavy else 0.14
	if _shield_bar != null:
		_shield_bar.color = Color(0.88, 1.0, 1.0, 1.0)
		_shield_bar.scale = Vector2(1.45, 1.18) if is_heavy else Vector2(1.2, 1.08)


## Displays a compact, camera-clampable unshaded overhead speech bubble (outside VisualPivot).
func show_speech_bubble(text: String, cam_min_x: float = -99999.0, cam_max_x: float = 99999.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return
	if _speech_bubble == null:
		_speech_bubble = WorldSpeechBubble.new()
		_speech_bubble.name = "SpeechBubble"
		add_child(_speech_bubble)
		_speech_bubble.configure_style(Color(0.84, 0.88, 0.96, 0.85), Color(0.96, 0.98, 1.0, 1.0), 20)
	_speech_bubble.show_text(trimmed, -68.0, SPEECH_BUBBLE_DURATION_SEC)
	if cam_max_x > cam_min_x:
		_speech_bubble.clamp_to_camera_x(global_position.x, cam_min_x, cam_max_x)


func clamp_speech_bubble_to_camera(cam_min_x: float, cam_max_x: float) -> void:
	if _speech_bubble != null and _speech_bubble.is_active():
		_speech_bubble.clamp_to_camera_x(global_position.x, cam_min_x, cam_max_x)


func _process(delta: float) -> void:
	if _controller != null:
		var climb_now: bool = _current_move_state == PlayerController.MoveState.CLIMB and absf(_controller.velocity.y) > 10.0
		if climb_now != _climb_moving:
			_climb_moving = climb_now
			_push_rig_state()

	if _speech_bubble != null and _speech_bubble.is_active():
		_speech_bubble.tick(delta)

	if _reconcile_offset.length_squared() > 0.01:
		var rec_t: float = 1.0 - exp(-RECONCILE_DECAY_SPEED * delta)
		_reconcile_offset = _reconcile_offset.lerp(Vector2.ZERO, rec_t)
		if _reconcile_offset.length_squared() <= 0.04:
			_reconcile_offset = Vector2.ZERO
		position = _reconcile_offset

	if _cue_overlay != null and (_cue_overlay.is_chi_empowered or _cue_overlay.is_casting_spell or _cue_overlay.is_stealthed) and not _is_ghost:
		_cue_overlay.aura_phase += delta * 5.2
		_cue_overlay.queue_redraw()

	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _rig != null and _hit_flash_timer <= 0.0:
			_rig.set_hit_flash(false)

	if _block_flash_timer > 0.0:
		_block_flash_timer = maxf(0.0, _block_flash_timer - delta)
		if _shield_bar != null:
			var t_blk: float = clampf(_block_flash_timer / 0.22, 0.0, 1.0)
			_shield_bar.color = Color(0.38, 0.82, 1.0, 0.95).lerp(Color(0.95, 1.0, 1.0, 1.0), t_blk)
			_shield_bar.scale = Vector2.ONE.lerp(Vector2(1.45, 1.18), t_blk)

	if _visual_pivot != null:
		# 1. Target scale: crouch squash, mantle tuck, jump stretch / land squash, activity stoop, or exact Vector2.ONE at rest.
		var desired_scale: Vector2 = Vector2.ONE
		if _current_move_state == PlayerController.MoveState.CROUCH:
			desired_scale = CROUCH_SQUASH_SCALE
		elif _current_move_state == PlayerController.MoveState.MANTLE:
			desired_scale = MANTLE_TUCK_SCALE
		elif _squash_timer > 0.0:
			_squash_timer = maxf(0.0, _squash_timer - delta)
			var u_sq: float = clampf(_squash_timer / maxf(0.01, _squash_total), 0.0, 1.0)
			desired_scale = Vector2.ONE.lerp(_squash_target_scale, sin(u_sq * PI))
		elif _activity_kind != 0 and not _is_ghost and _current_move_state == PlayerController.MoveState.IDLE:
			_activity_anim_time += delta
			if _activity_kind == PlayerCombatState.ActivityKind.BOTANY or _activity_kind == PlayerCombatState.ActivityKind.SKINNING:
				desired_scale = Vector2(1.03, 0.92)

		if _visual_pivot.scale != desired_scale:
			var scale_t: float = 1.0 - exp(-PIVOT_SCALE_RETURN_SPEED * delta)
			_visual_pivot.scale = _visual_pivot.scale.lerp(desired_scale, scale_t)
			if desired_scale == Vector2.ONE and _visual_pivot.scale.distance_squared_to(Vector2.ONE) < 0.0002:
				_visual_pivot.scale = Vector2.ONE

		# 2. Target offset & rotation: Auto-Run lean, Mantle tuck, Melee lunge, Activity kinetics, Hitstop jitter, exact 0.0 at rest.
		var pivot_offset: Vector2 = Vector2.ZERO
		var desired_rot: float = 0.0
		if _current_move_state == PlayerController.MoveState.RUN:
			desired_rot = deg_to_rad(float(_facing) * AUTO_RUN_LEAN_DEG)
		elif _current_move_state == PlayerController.MoveState.MANTLE:
			desired_rot = deg_to_rad(float(_facing) * 8.5)
		elif _activity_kind != 0 and not _is_ghost and _current_move_state == PlayerController.MoveState.IDLE:
			var f_dir: float = float(_facing)
			match _activity_kind:
				PlayerCombatState.ActivityKind.MINING, PlayerCombatState.ActivityKind.LOGGING, PlayerCombatState.ActivityKind.CRAFT_SMITH:
					var swing_pulse: float = sin(_activity_anim_time * (TAU / 0.53))
					pivot_offset.x += f_dir * maxf(0.0, swing_pulse) * 1.4
					desired_rot = deg_to_rad(f_dir * swing_pulse * 3.0)
				PlayerCombatState.ActivityKind.BOTANY, PlayerCombatState.ActivityKind.SKINNING:
					var carve_pulse: float = sin(_activity_anim_time * (TAU / 0.50))
					pivot_offset.x += f_dir * (0.8 + carve_pulse * 0.6)
					desired_rot = deg_to_rad(f_dir * (3.2 + carve_pulse * 1.4))
				PlayerCombatState.ActivityKind.FISHING_REEL:
					desired_rot = deg_to_rad(-f_dir * 5.8)
				PlayerCombatState.ActivityKind.CRAFT_COOK, PlayerCombatState.ActivityKind.CRAFT_ALCHEMY, PlayerCombatState.ActivityKind.CRAFT_GENERAL:
					desired_rot = deg_to_rad(f_dir * sin(_activity_anim_time * 7.5) * 1.6)

		if _hitstop_timer > 0.0:
			_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
			pivot_offset += Vector2(_hit_dir_x * 2.2 + randf_range(-2.0, 2.0), randf_range(-1.5, 1.5))

		if _lunge_timer > 0.0:
			_lunge_timer = maxf(0.0, _lunge_timer - delta)
			var u: float = clampf(_lunge_timer / maxf(0.01, _lunge_duration), 0.0, 1.0)
			var punch: float = sin(u * PI)
			var recoil_sign: float = -1.0 if _lunge_is_recoil else 1.0
			pivot_offset.x += float(_lunge_dir) * recoil_sign * 5.0 * _lunge_strength * punch
			desired_rot += deg_to_rad(float(_lunge_dir) * recoil_sign * 5.5 * _lunge_strength * punch)

		if _visual_pivot.position != pivot_offset:
			_visual_pivot.position = pivot_offset
		if not is_equal_approx(_visual_pivot.rotation, desired_rot):
			var rot_t: float = 1.0 - exp(-PIVOT_ROT_RETURN_SPEED * delta)
			_visual_pivot.rotation = lerpf(_visual_pivot.rotation, desired_rot, rot_t)
			if is_zero_approx(desired_rot) and absf(_visual_pivot.rotation) < 0.002:
				_visual_pivot.rotation = 0.0


func add_reconciliation_offset(offset: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_reconcile_offset = (_reconcile_offset + offset).limit_length(48.0)
	position = _reconcile_offset


func set_remote_tint(tint: Color) -> void:
	_remote_tint = tint
	_apply_overall_modulate()


func set_blocking_visual(blocking: bool) -> void:
	if _shield_bar != null and DisplayServer.get_name() != "headless":
		_shield_bar.visible = blocking and not _is_ghost
		_shield_bar.position.x = 13.0 if _facing >= 0 else -19.0


func set_ghost_visual(ghost: bool) -> void:
	if _is_ghost == ghost:
		return
	_is_ghost = ghost
	if _is_ghost and _rig != null:
		_rig.clear_attack_facing_lock()
		set_activity_state(0, 0)
	if _shield_bar != null and _is_ghost:
		_shield_bar.visible = false
	if _cue_overlay != null:
		_cue_overlay.is_ghost = ghost
		_cue_overlay.queue_redraw()
	_sync_lantern_energy()
	_apply_overall_modulate()


func set_stealth_visual(stealthed: bool, ally_visible: bool = true) -> void:
	if _is_stealthed == stealthed and _stealth_ally_visible == ally_visible:
		return
	_is_stealthed = stealthed
	_stealth_ally_visible = ally_visible
	if _cue_overlay != null:
		_cue_overlay.is_stealthed = stealthed
		_cue_overlay.stealth_ally_visible = ally_visible
		_cue_overlay.queue_redraw()
	_sync_lantern_energy()
	_apply_overall_modulate()


func apply_race(race_id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var norm_race: String = race_id.to_lower() if not race_id.is_empty() else "human"
	if norm_race == _race_id:
		return
	_race_id = norm_race
	if _rig != null:
		_rig.apply_race(_race_id)


func apply_equipped_visuals(equipped_ids: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _equipped_ids == equipped_ids:
		return
	_equipped_ids = equipped_ids.duplicate()
	if _rig != null:
		_rig.apply_equipped_items(_equipped_ids)


func apply_external_state(
	state: PlayerController.MoveState,
	direction: int,
	dodge_cd: float,
	dodge_total: float,
	ledge_opp: bool,
	blocking: bool = false,
	ghost: bool = false,
	equipped_ids: Dictionary = {},
	race_id: String = "human"
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_apply_state_visual(state)
	_apply_facing(direction)
	_on_dodge_cooldown_changed(dodge_cd, dodge_total)
	_on_ledge_opportunity_changed(ledge_opp)
	set_ghost_visual(ghost)
	set_blocking_visual(blocking)
	apply_race(race_id)
	apply_equipped_visuals(equipped_ids)


func _on_state_changed(previous_state: PlayerController.MoveState, new_state: PlayerController.MoveState) -> void:
	_apply_state_visual(new_state)
	if new_state == PlayerController.MoveState.JUMP and previous_state != PlayerController.MoveState.JUMP:
		trigger_jump_stretch()
	elif (
		(previous_state == PlayerController.MoveState.FALL or previous_state == PlayerController.MoveState.JUMP)
		and (
			new_state == PlayerController.MoveState.IDLE
			or new_state == PlayerController.MoveState.WALK
			or new_state == PlayerController.MoveState.RUN
			or new_state == PlayerController.MoveState.CROUCH
		)
	):
		trigger_land_squash(300.0)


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
	if _ledge_indicator != null:
		_ledge_indicator.position.x = 12.0 if _facing > 0 else -18.0
	if _shield_bar != null:
		_shield_bar.position.x = 13.0 if _facing > 0 else -19.0
	_push_rig_state()


func _apply_state_visual(state: PlayerController.MoveState) -> void:
	_current_move_state = state
	_is_crouched = state == PlayerController.MoveState.CROUCH or state == PlayerController.MoveState.DODGE_ROLL
	if _cue_overlay != null:
		_cue_overlay.is_crouched = _is_crouched
	_push_rig_state()
	_apply_overall_modulate()


func _push_rig_state() -> void:
	if _rig == null or DisplayServer.get_name() == "headless":
		return
	var anim: StringName = &"idle"
	if _current_move_state == PlayerController.MoveState.DODGE_ROLL:
		anim = &"dodge"
	elif _current_move_state == PlayerController.MoveState.CLIMB:
		anim = &"climb"
	elif _is_channeling_pose:
		anim = &"cast"
	else:
		match _current_move_state:
			PlayerController.MoveState.WALK:
				anim = &"walk"
			PlayerController.MoveState.RUN:
				anim = &"run"
			PlayerController.MoveState.JUMP, PlayerController.MoveState.MANTLE:
				anim = &"jump"
			PlayerController.MoveState.FALL:
				anim = &"fall"
			_:
				anim = &"idle"
	_rig.set_motion_state(anim, _facing, _climb_moving)


func _apply_overall_modulate() -> void:
	if _is_ghost:
		modulate = GHOST_MODULATE
	elif _is_stealthed:
		modulate = STEALTH_ALLY_MODULATE if _stealth_ally_visible else STEALTH_OTHER_MODULATE
	else:
		modulate = _remote_tint
