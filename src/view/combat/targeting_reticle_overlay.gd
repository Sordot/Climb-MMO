class_name TargetingReticleOverlay
extends Node2D
## Pre-allocated client-only world-space ballistic & ground-placement targeting overlay (Slice 0.25).
## Renders crisp dotted parabolic lob arcs (matching CombatZoneRuntime's midpoint gravity integrator
## 1-for-1) and ground-snapped placement circles with valid (emerald/amber) vs. blocked (crimson) tint.
## Strictly unshaded (light_mask = 0, TEXTURE_FILTER_NEAREST, PHYSICS_INTERPOLATION_MODE_OFF),
## zero idle queue_redraw(), zero per-frame allocations, skipped on --headless and --bot.

const MAX_ARC_POINTS: int = 48
const ARC_SIM_DT: float = 1.0 / 30.0
const TOSS_GUIDE_STEPS: int = 12

const COL_VALID_BOMB: Color = Color(1.0, 0.72, 0.24, 0.92)
const COL_VALID_GROUND: Color = Color(0.32, 0.96, 0.66, 0.92)
const COL_INVALID: Color = Color(0.98, 0.28, 0.30, 0.94)
const COL_BG_TAG: Color = Color(0.08, 0.09, 0.13, 0.88)

var _active: bool = false
var _mode: int = int(ItemConfig.TargetingMode.INSTANT_SELF)
var _valid: bool = false
var _reason: String = ""
var _target_pos: Vector2 = Vector2.ZERO
var _effect_radius: float = 84.0
var _accent_color: Color = COL_VALID_BOMB
var _pulse_time: float = 0.0

# Pre-allocated trajectory polyline buffer (zero per-frame array churn).
var _arc_pts: PackedVector2Array = PackedVector2Array()
var _arc_count: int = 0
var _font: Font = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	z_index = 18
	visible = false
	set_process(false)
	_arc_pts.resize(MAX_ARC_POINTS)
	if DisplayServer.get_name() == "headless":
		return
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = ThemeDB.fallback_font


func is_active() -> bool:
	return _active


func get_last_result() -> Dictionary:
	return {
		"valid": _valid,
		"target_pos": _target_pos,
		"reason": _reason,
	}


func hide_reticle() -> void:
	if not _active and not visible:
		return
	_active = false
	_valid = false
	_reason = ""
	_arc_count = 0
	visible = false
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	if not _active:
		set_process(false)
		return
	_pulse_time += delta
	queue_redraw()


## Computes and updates the live preview for either BALLISTIC_THROW or GROUND_PLACE.
## Returns {"valid": bool, "target_pos": Vector2, "reason": String}.
func update_preview(
	mode: int,
	feet_pos: Vector2,
	raw_mouse_world: Vector2,
	range_px: float,
	effect_radius_px: float,
	floor_node: FloorBase,
	is_dungeon: bool,
	arena_sealed: bool,
	race_weapon_offset: Vector2i,
	default_facing: int,
	accent_col: Color = Color.WHITE
) -> Dictionary:
	_active = true
	_mode = mode
	_effect_radius = maxf(16.0, effect_radius_px)
	_arc_count = 0

	if not visible and DisplayServer.get_name() != "headless":
		visible = true
		set_process(true)

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state if is_inside_tree() and get_world_2d() != null else null

	if mode == int(ItemConfig.TargetingMode.BALLISTIC_THROW):
		_accent_color = COL_VALID_BOMB if accent_col == Color.WHITE else accent_col
		var launch: Dictionary = CombatZoneRuntime.compute_ballistic_launch(
			feet_pos,
			raw_mouse_world,
			range_px,
			race_weapon_offset,
			default_facing
		)
		var start_pos: Vector2 = launch.get("start_pos", feet_pos + Vector2(0.0, -24.0)) as Vector2
		var vel: Vector2 = launch.get("velocity", Vector2.RIGHT * 240.0) as Vector2
		var flight_time: float = float(launch.get("flight_time", 0.55))
		var shoulder_pos: Vector2 = launch.get("shoulder_pos", feet_pos + Vector2(0.0, -24.0 + float(race_weapon_offset.y))) as Vector2

		var pos: Vector2 = start_pos
		var hit_early: bool = false
		_push_arc_pt(start_pos)

		# Guardrail #3: Mirror server thin-wall launch guard (shoulder -> hand solid wall check).
		if space_state != null and shoulder_pos.distance_squared_to(start_pos) > 1.0:
			var q_launch: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(shoulder_pos, start_pos, CombatZoneRuntime.LAYER_WORLD_SOLID_MASK)
			q_launch.collide_with_areas = false
			q_launch.collide_with_bodies = true
			var h_launch: Dictionary = space_state.intersect_ray(q_launch)
			if not h_launch.is_empty():
				pos = h_launch.get("position", shoulder_pos) as Vector2
				_arc_count = 0
				_push_arc_pt(shoulder_pos)
				_push_arc_pt(pos)
				hit_early = true

		if not hit_early:
			var elapsed: float = 0.0
			var max_t: float = flight_time + 0.06
			var cur_vel: Vector2 = vel
			while elapsed < max_t and _arc_count < MAX_ARC_POINTS:
				var dt: float = minf(ARC_SIM_DT, max_t - elapsed)
				var prev_p: Vector2 = pos
				var half_vy: float = cur_vel.y + 0.5 * CombatZoneRuntime.BOMB_GRAVITY * dt
				var next_p: Vector2 = prev_p + Vector2(cur_vel.x * dt, half_vy * dt)
				cur_vel.y += CombatZoneRuntime.BOMB_GRAVITY * dt
				elapsed += dt

				var blocked: bool = false
				if space_state != null and prev_p.distance_squared_to(next_p) > 0.25:
					var q_solid: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_p, next_p, CombatZoneRuntime.LAYER_WORLD_SOLID_MASK)
					q_solid.collide_with_areas = false
					q_solid.collide_with_bodies = true
					var h_solid: Dictionary = space_state.intersect_ray(q_solid)
					if not h_solid.is_empty():
						pos = h_solid.get("position", next_p) as Vector2
						_push_arc_pt(pos)
						blocked = true
					elif cur_vel.y >= 0.0:
						var q_ow: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_p, next_p, CombatZoneRuntime.LAYER_ONE_WAY_PLATFORM_MASK)
						q_ow.collide_with_areas = false
						q_ow.collide_with_bodies = true
						q_ow.hit_from_inside = false
						var h_ow: Dictionary = space_state.intersect_ray(q_ow)
						if not h_ow.is_empty():
							var nrm: Vector2 = h_ow.get("normal", Vector2.UP) as Vector2
							if nrm.y < -0.5:
								pos = h_ow.get("position", next_p) as Vector2
								_push_arc_pt(pos)
								blocked = true
				if blocked:
					break
				pos = next_p
				_push_arc_pt(pos)

		_target_pos = pos
		var caster_in_hub: bool = CombatZoneRuntime.is_point_in_safe_hub(floor_node, feet_pos, is_dungeon)
		var landing_in_hub: bool = CombatZoneRuntime.is_point_in_safe_hub(floor_node, _target_pos, is_dungeon)
		if caster_in_hub:
			_valid = false
			_reason = "Safe Zone Hub"
		elif landing_in_hub:
			_valid = false
			_reason = "Target inside Safe Hub"
		else:
			_valid = true
			_reason = ""
	else:
		_accent_color = COL_VALID_GROUND if accent_col == Color.WHITE else accent_col
		var check: Dictionary = CombatZoneRuntime.validate_ground_place_target(
			floor_node,
			space_state,
			feet_pos,
			raw_mouse_world,
			range_px,
			is_dungeon,
			arena_sealed,
			default_facing
		)
		_valid = bool(check.get("ok", false))
		_target_pos = check.get("position", raw_mouse_world) as Vector2
		_reason = str(check.get("reason", ""))

		# Build lightweight subtle toss guide arc from hand to snapped placement spot.
		var face_dir: int = int(check.get("facing", default_facing))
		var hand_pos: Vector2 = feet_pos + Vector2(float(face_dir) * (10.0 + float(race_weapon_offset.x)), -24.0 + float(race_weapon_offset.y))
		var arch_h: float = clampf(hand_pos.distance_to(_target_pos) * 0.16, 12.0, 34.0)
		for i: int in range(TOSS_GUIDE_STEPS + 1):
			var frac: float = float(i) / float(TOSS_GUIDE_STEPS)
			var pt: Vector2 = hand_pos.lerp(_target_pos, frac)
			pt.y -= 4.0 * arch_h * frac * (1.0 - frac)
			_push_arc_pt(pt)

	if DisplayServer.get_name() != "headless":
		queue_redraw()
	return get_last_result()


func _push_arc_pt(pt: Vector2) -> void:
	if _arc_count >= MAX_ARC_POINTS:
		return
	_arc_pts[_arc_count] = pt
	_arc_count += 1


func _draw() -> void:
	if not _active or DisplayServer.get_name() == "headless":
		return

	var pulse: float = 0.85 + 0.15 * sin(_pulse_time * 7.5)
	var main_col: Color = _accent_color if _valid else COL_INVALID
	var ring_col: Color = Color(main_col.r, main_col.g, main_col.b, main_col.a * pulse)
	var fill_col: Color = Color(main_col.r, main_col.g, main_col.b, 0.12 if _valid else 0.16)

	# 1. Trajectory dotted arc / toss guide.
	if _arc_count >= 2:
		var dot_step: int = 1 if _mode == int(ItemConfig.TargetingMode.BALLISTIC_THROW) else 2
		for i: int in range(0, _arc_count, dot_step):
			var pt: Vector2 = _arc_pts[i]
			var frac: float = float(i) / float(maxi(1, _arc_count - 1))
			var dot_a: float = lerpf(0.42, 0.92, frac) * main_col.a
			var dot_r: float = 2.0 if (i % 2 == 0) else 1.5
			draw_rect(Rect2(pt - Vector2(dot_r, dot_r), Vector2(dot_r * 2.0, dot_r * 2.0)), Color(0.06, 0.06, 0.09, dot_a * 0.75), true)
			draw_rect(Rect2(pt - Vector2(dot_r * 0.65, dot_r * 0.65), Vector2(dot_r * 1.3, dot_r * 1.3)), Color(main_col.r, main_col.g, main_col.b, dot_a), true)

	# 2. Target AoE / Aura Circle (subtle fill + crisp pixel-stepped dashed ring).
	if _mode == int(ItemConfig.TargetingMode.BALLISTIC_THROW):
		draw_circle(_target_pos, _effect_radius, fill_col)
		_draw_dashed_circle(_target_pos, _effect_radius, 28, ring_col, 1.8)
		# Inner danger pip + crosshair at exact impact point.
		draw_circle(_target_pos, 4.5, Color(main_col.r, main_col.g, main_col.b, 0.45))
		_draw_crosshair(_target_pos, 9.0, ring_col)
	else:
		# Ground placement: subtle horizontal floor footprint + dashed aura radius ring + crosshair.
		draw_circle(_target_pos, _effect_radius, Color(fill_col.r, fill_col.g, fill_col.b, fill_col.a * 0.72))
		_draw_dashed_circle(_target_pos, _effect_radius, 36, Color(ring_col.r, ring_col.g, ring_col.b, ring_col.a * 0.85), 1.6)
		# Crisp ground-anchor marker plate on the floor surface.
		draw_line(_target_pos + Vector2(-14.0, 0.0), _target_pos + Vector2(14.0, 0.0), Color(0.06, 0.07, 0.10, 0.85), 4.0)
		draw_line(_target_pos + Vector2(-12.0, 0.0), _target_pos + Vector2(12.0, 0.0), ring_col, 2.0)
		_draw_crosshair(_target_pos + Vector2(0.0, -8.0), 8.0, ring_col)

	# 3. Compact status pill above reticle when blocked (crimson feedback).
	if not _valid and not _reason.is_empty() and _font != null:
		var font_sz: int = 10
		var txt_size: Vector2 = _font.get_string_size(_reason, HORIZONTAL_ALIGNMENT_CENTER, -1, font_sz)
		var pad_x: float = 6.0
		var pad_y: float = 3.0
		var box_w: float = txt_size.x + pad_x * 2.0
		var box_h: float = txt_size.y + pad_y * 2.0
		var box_pos: Vector2 = _target_pos + Vector2(-box_w * 0.5, -24.0 - box_h)
		draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), COL_BG_TAG, true)
		draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), COL_INVALID, false, 1.0)
		draw_string(_font, box_pos + Vector2(pad_x, box_h - pad_y - 2.0), _reason, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(1.0, 0.72, 0.72, 1.0))


func _draw_dashed_circle(center: Vector2, radius: float, segments: int, col: Color, width: float) -> void:
	var step_ang: float = TAU / float(segments)
	var spin_offset: float = _pulse_time * 0.45
	for i: int in range(segments):
		if i % 2 != 0:
			continue
		var a0: float = spin_offset + float(i) * step_ang
		var a1: float = spin_offset + (float(i) + 0.72) * step_ang
		var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
		var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
		draw_line(p0, p1, col, width)


func _draw_crosshair(center: Vector2, arm: float, col: Color) -> void:
	var gap: float = 3.0
	draw_line(center + Vector2(-arm, 0.0), center + Vector2(-gap, 0.0), col, 1.6)
	draw_line(center + Vector2(gap, 0.0), center + Vector2(arm, 0.0), col, 1.6)
	draw_line(center + Vector2(0.0, -arm), center + Vector2(0.0, -gap), col, 1.6)
	draw_line(center + Vector2(0.0, gap), center + Vector2(0.0, arm), col, 1.6)
	draw_rect(Rect2(center - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), Color.WHITE, true)
