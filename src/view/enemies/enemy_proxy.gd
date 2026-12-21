class_name EnemyProxy
extends Node2D
## Client-only visual proxy for a server-authoritative enemy or boss (Slice 0.8d).
## Loads foot-anchored AnimatedSprite2D frames (+ optional unshaded emissive overlay) from MobConfig,
## renders split-Z pixel-styled 1-for-1 danger zones (z_index = -1 behind entities) and crisp overhead
## pixel warning icons + progress bars (z_index = 6 on top), strictly redrawing only during WINDUP.

signal windup_started(world_pos: Vector2, is_boss_mob: bool, telegraph_kind: int)
signal recovery_started(world_pos: Vector2, mob_id: String, facing_dir: int, was_venom_spit: bool)


class StatusAggroOverlay extends Node2D:
	var proxy_ref: EnemyProxy = null

	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or proxy_ref == null:
			return
		var vh: float = proxy_ref.get_visual_height()
		var font: Font = ThemeDB.fallback_font

		if proxy_ref.target_peer_id > 0:
			var is_me: bool = (proxy_ref.local_peer_id > 0 and proxy_ref.target_peer_id == proxy_ref.local_peer_id)
			var pip_pos: Vector2 = Vector2(26.0, -vh - 7.0) if proxy_ref.is_boss else Vector2(32.0, -vh - 7.5)
			var pip_col: Color = Color(1.0, 0.78, 0.22, 1.0) if is_me else Color(0.42, 0.85, 1.0, 0.9)
			draw_circle(pip_pos, 3.5, pip_col)
			if proxy_ref.taunt_remaining > 0.05:
				draw_arc(pip_pos, 5.6, 0.0, TAU, 14, Color(1.0, 0.88, 0.25, 0.95), 1.5)
			if font != null:
				var tag: String = "TNT" if proxy_ref.taunt_remaining > 0.05 else ("YOU" if is_me else "P%d" % (proxy_ref.target_peer_id % 100))
				draw_string(font, pip_pos + Vector2(5.5, 3.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, pip_col)

		if not proxy_ref.statuses.is_empty():
			var count: int = mini(proxy_ref.statuses.size(), 5)
			var bw: float = 22.0
			var bh: float = 11.0
			var gap: float = 2.0
			var total_w: float = float(count) * bw + float(maxi(0, count - 1)) * gap
			var start_x: float = -total_w * 0.5
			var by: float = (-vh - 44.0) if proxy_ref.is_boss else (-vh - 59.0)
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


## Guardrail: Ground/directional danger zones render at z_index = -1 (behind players & enemies,
## above terrain/props) sized 1-for-1 to MobConfig hitboxes, redrawing strictly during WINDUP.
class TelegraphGroundOverlay extends Node2D:
	var proxy_ref: EnemyProxy = null

	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or proxy_ref == null:
			return
		if proxy_ref.ai_state != EnemyController.AIState.WINDUP:
			return

		var prog: float = clampf(proxy_ref.get_telegraph_progress(), 0.0, 1.0)
		var anim_t: float = proxy_ref.get_windup_anim_time()
		var flash_hot: bool = prog >= 0.85 and (int(floorf(anim_t * 18.0)) % 2 == 0)
		var kind: int = proxy_ref.telegraph_kind
		var facing_f: float = 1.0 if proxy_ref.get_facing() >= 0 else -1.0
		var cfg: MobConfig = proxy_ref.get_mob_config()
		var sz: Vector2 = proxy_ref.get_body_size()
		var bounds_x: Vector2 = proxy_ref.get_arena_clamp_bounds()

		# Color ramps cleanly from amber-gold -> vivid crimson (or violet-crimson for boss AoE/Roar).
		var base_col: Color = Color(1.0, 0.74, 0.18, 1.0).lerp(Color(1.0, 0.22, 0.26, 1.0), prog)
		if kind == 3 or kind == 4:
			base_col = Color(0.86, 0.34, 1.0, 1.0).lerp(Color(1.0, 0.18, 0.56, 1.0), prog)
		var border_col: Color = Color(1.0, 0.96, 0.88, 0.96) if flash_hot else Color(base_col.r, base_col.g, base_col.b, 0.88)
		var fill_alpha: float = 0.36 if flash_hot else lerpf(0.20, 0.34, prog)

		if kind == 3:
			# Room-wide Cavern Tremor floor band, strictly clamped inside boss arena walls!
			var half_span: float = 360.0
			var world_left: float = maxf(proxy_ref.global_position.x - half_span, bounds_x.x)
			var world_right: float = minf(proxy_ref.global_position.x + half_span, bounds_x.y)
			var lx: float = world_left - proxy_ref.global_position.x
			var rx: float = world_right - proxy_ref.global_position.x
			var span: float = maxf(32.0, rx - lx)
			var band_h: float = 18.0
			draw_rect(Rect2(Vector2(lx, -band_h), Vector2(span, band_h)), Color(base_col.r, base_col.g, base_col.b, fill_alpha * 0.72), true)
			# Expanding inner seismic sweep from boss outward to arena walls
			var sweep_l: float = lerpf(0.0, lx, prog)
			var sweep_r: float = lerpf(0.0, rx, prog)
			draw_rect(Rect2(Vector2(sweep_l, -band_h), Vector2(maxf(4.0, sweep_r - sweep_l), band_h)), Color(base_col.r, base_col.g, base_col.b, fill_alpha), true)
			draw_rect(Rect2(Vector2(lx, -band_h), Vector2(span, band_h)), border_col, false, 1.5)
			# Rising pixel seismic spikes along floor edge
			var step_px: float = 28.0
			var shift: float = fmod(anim_t * 42.0, step_px)
			var tx: float = lx + shift
			while tx < rx - 6.0:
				var tip_y: float = -band_h - (5.0 if flash_hot else 3.0)
				draw_line(Vector2(tx - 4.0, -band_h), Vector2(tx, tip_y), border_col, 1.5)
				draw_line(Vector2(tx, tip_y), Vector2(tx + 4.0, -band_h), border_col, 1.5)
				tx += step_px
			return

		if kind == 4:
			# Boss Phase 2 Transition obsidian-violet radial eruption ring
			var center: Vector2 = Vector2(0.0, -sz.y * 0.55)
			var max_r: float = 120.0
			var cur_r: float = max_r * maxf(0.28, prog)
			draw_circle(center, cur_r, Color(base_col.r, base_col.g, base_col.b, fill_alpha * 0.55))
			draw_arc(center, max_r, 0.0, TAU, 36, Color(base_col.r, base_col.g, base_col.b, 0.55), 1.5)
			draw_arc(center, cur_r, 0.0, TAU, 36, border_col, 2.0)
			return

		if kind == 5:
			# Co-op-accurate live-tracking Cave Spider upward venom aim cone (follows target until 0.15s lock-in).
			var v_col: Color = Color(0.46, 0.94, 0.22, 1.0).lerp(Color(0.92, 1.0, 0.30, 1.0), prog)
			var v_border: Color = Color(1.0, 1.0, 0.90, 0.96) if flash_hot else Color(v_col.r, v_col.g, v_col.b, 0.92)
			var origin: Vector2 = Vector2(facing_f * 14.0, -14.0)
			var aim_ang: float = proxy_ref.get_visual_aim_angle()
			var dir_mid: Vector2 = Vector2.RIGHT.rotated(aim_ang)
			var max_len: float = 165.0 * (0.50 + 0.50 * prog)
			var cone_len: float = proxy_ref.raycast_solid_distance(origin, dir_mid, max_len)
			var half_spread: float = deg_to_rad(lerpf(14.0, 7.5, prog))
			var p_low: Vector2 = origin + Vector2.RIGHT.rotated(aim_ang + half_spread) * cone_len
			var p_high: Vector2 = origin + Vector2.RIGHT.rotated(aim_ang - half_spread) * cone_len
			var p_mid: Vector2 = origin + dir_mid * (cone_len * 1.04)
			var poly: PackedVector2Array = PackedVector2Array([origin, p_low, p_mid, p_high])
			draw_colored_polygon(poly, Color(v_col.r, v_col.g, v_col.b, fill_alpha * 0.72))
			draw_line(origin, p_low, v_border, 1.5)
			draw_line(origin, p_high, v_border, 1.5)
			draw_line(p_low, p_mid, v_border, 1.4)
			draw_line(p_mid, p_high, v_border, 1.4)
			# Animated rising venom trajectory dashes down the exact locked firing centerline
			var scroll_v: float = fmod(anim_t * 96.0, 22.0)
			var dv: float = scroll_v
			while dv < cone_len - 8.0:
				draw_line(origin + dir_mid * dv, origin + dir_mid * minf(cone_len, dv + 9.0), v_border, 2.0)
				dv += 22.0
			return

		if kind == 6:
			# Cavern Bat curved swoop dive corridor along locked dive angle (clamped cleanly at world_solid).
			var origin_b: Vector2 = Vector2(0.0, -14.0)
			var dive_ang: float = proxy_ref.get_visual_aim_angle()
			var dir_b: Vector2 = Vector2.RIGHT.rotated(dive_ang)
			var perp_b: Vector2 = Vector2(-dir_b.y, dir_b.x)
			var max_len_b: float = (cfg.attack_range if cfg != null else 230.0) * (0.55 + 0.45 * prog)
			var dive_len: float = proxy_ref.raycast_solid_distance(origin_b, dir_b, max_len_b)
			var half_w: float = 13.0
			var p0: Vector2 = origin_b + perp_b * half_w
			var p1: Vector2 = origin_b - perp_b * half_w
			var p2: Vector2 = origin_b + dir_b * dive_len - perp_b * (half_w * 0.85)
			var p3: Vector2 = origin_b + dir_b * dive_len + perp_b * (half_w * 0.85)
			draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), Color(base_col.r, base_col.g, base_col.b, fill_alpha * 0.72))
			draw_line(p0, p3, border_col, 1.5)
			draw_line(p1, p2, border_col, 1.5)
			draw_line(p2, p3, border_col, 1.5)
			var scroll_b: float = fmod(anim_t * 105.0, 24.0)
			var db: float = scroll_b
			while db < dive_len - 10.0:
				var c_pt: Vector2 = origin_b + dir_b * db
				var tip_pt: Vector2 = c_pt + dir_b * 7.0
				draw_line(c_pt + perp_b * 6.0, tip_pt, border_col, 1.8)
				draw_line(tip_pt, c_pt - perp_b * 6.0, border_col, 1.8)
				db += 24.0
			return

		if kind == 7:
			# Shale Scorpion forward overhead venom tail sting strike box (1-for-1 with attack_hitbox_size).
			var s_col: Color = Color(1.0, 0.56, 0.16, 1.0).lerp(Color(0.56, 0.98, 0.28, 1.0), prog)
			var s_border: Color = Color(1.0, 0.98, 0.88, 0.96) if flash_hot else Color(s_col.r, s_col.g, s_col.b, 0.94)
			var strike_w: float = cfg.attack_hitbox_size.x if cfg != null else 52.0
			var strike_h: float = cfg.attack_hitbox_size.y if cfg != null else 34.0
			var start_x_s: float = facing_f * 8.0
			var wall_s: float = proxy_ref.raycast_solid_distance(Vector2(0.0, -14.0), Vector2(facing_f, 0.0), 8.0 + strike_w)
			var clamped_w: float = maxf(10.0, wall_s - 8.0)
			var lx_s: float = start_x_s if facing_f > 0.0 else (start_x_s - clamped_w)
			draw_rect(Rect2(Vector2(lx_s, -strike_h), Vector2(clamped_w, strike_h)), Color(s_col.r, s_col.g, s_col.b, fill_alpha * 0.72), true)
			var sw_s: float = clamped_w * prog
			var sw_xs: float = start_x_s if facing_f > 0.0 else (start_x_s - sw_s)
			draw_rect(Rect2(Vector2(sw_xs, -strike_h), Vector2(sw_s, strike_h)), Color(s_col.r, s_col.g, s_col.b, fill_alpha * 1.15), true)
			draw_rect(Rect2(Vector2(lx_s, -strike_h), Vector2(clamped_w, strike_h)), s_border, false, 1.5)
			var arc_origin: Vector2 = Vector2(facing_f * 6.0, -strike_h + 3.0)
			var arc_tip: Vector2 = Vector2(start_x_s + facing_f * (clamped_w * prog), -6.0)
			draw_line(arc_origin, arc_tip, s_border, 2.0)
			return

		if kind == 8:
			# Obsidian Viper low-arc Coil-and-Leap forward strike lane (clamped cleanly at solid walls).
			var v_col: Color = Color(1.0, 0.44, 0.24, 1.0).lerp(Color(0.84, 0.34, 1.0, 1.0), prog)
			var v_border: Color = Color(1.0, 0.96, 0.94, 0.96) if flash_hot else Color(v_col.r, v_col.g, v_col.b, 0.94)
			var lane_h_v: float = cfg.attack_hitbox_size.y if cfg != null else 26.0
			var lane_len_v: float = (cfg.attack_speed * cfg.attack_active_sec + cfg.attack_hitbox_size.x * 0.5) if cfg != null else 150.0
			var start_x_v: float = facing_f * 10.0
			var wall_v: float = proxy_ref.raycast_solid_distance(Vector2(0.0, -14.0), Vector2(facing_f, 0.0), 10.0 + lane_len_v)
			var clamped_v: float = maxf(12.0, wall_v - 10.0)
			var lx_v: float = start_x_v if facing_f > 0.0 else (start_x_v - clamped_v)
			draw_rect(Rect2(Vector2(lx_v, -lane_h_v), Vector2(clamped_v, lane_h_v)), Color(v_col.r, v_col.g, v_col.b, fill_alpha * 0.68), true)
			var sw_v: float = clamped_v * prog
			var sw_xv: float = start_x_v if facing_f > 0.0 else (start_x_v - sw_v)
			draw_rect(Rect2(Vector2(sw_xv, -lane_h_v), Vector2(sw_v, lane_h_v)), Color(v_col.r, v_col.g, v_col.b, fill_alpha * 1.12), true)
			draw_rect(Rect2(Vector2(lx_v, -lane_h_v), Vector2(clamped_v, lane_h_v)), v_border, false, 1.5)
			# Crisp low-arc leap curve preview
			var p_start: Vector2 = Vector2(start_x_v, -8.0)
			var p_mid_arc: Vector2 = Vector2(start_x_v + facing_f * (clamped_v * 0.5), -lane_h_v - 10.0)
			var p_end_arc: Vector2 = Vector2(start_x_v + facing_f * clamped_v, -8.0)
			draw_line(p_start, p_mid_arc, v_border, 1.8)
			draw_line(p_mid_arc, p_end_arc, v_border, 1.8)
			return

		if kind == 9:
			# Sporeback Beetle circular Spore-Cloud Burst AoE danger ring (teal -> warm orange pulse).
			var sp_col: Color = Color(0.24, 0.92, 0.78, 1.0).lerp(Color(1.0, 0.64, 0.24, 1.0), prog)
			var sp_border: Color = Color(1.0, 0.98, 0.88, 0.96) if flash_hot else Color(sp_col.r, sp_col.g, sp_col.b, 0.94)
			var center_s: Vector2 = Vector2(0.0, -16.0)
			var full_r: float = cfg.attack_range_travel if cfg != null else 104.0
			draw_circle(center_s, full_r, Color(sp_col.r, sp_col.g, sp_col.b, fill_alpha * 0.42))
			draw_circle(center_s, full_r * prog, Color(sp_col.r, sp_col.g, sp_col.b, fill_alpha * 0.75))
			draw_arc(center_s, full_r, 0.0, TAU, 36, sp_border, 1.8)
			draw_arc(center_s, maxf(8.0, full_r * prog), 0.0, TAU, 28, sp_border, 1.4)
			return

		if kind == 10:
			# Fungal Golem bold fiery red-orange Dual Ground-Pound (close slam + left/right jumpable 14px wave lanes).
			var g_col: Color = Color(1.0, 0.52, 0.16, 1.0).lerp(Color(1.0, 0.24, 0.18, 1.0), prog)
			var g_border: Color = Color(1.0, 0.96, 0.88, 0.96) if flash_hot else Color(g_col.r, g_col.g, g_col.b, 0.95)
			# Close fist slam box (-46..46, y=-28..0)
			draw_rect(Rect2(Vector2(-46.0, -28.0), Vector2(92.0, 28.0)), Color(g_col.r, g_col.g, g_col.b, fill_alpha * 0.62), true)
			draw_rect(Rect2(Vector2(-46.0, -28.0), Vector2(92.0, 28.0)), g_border, false, 1.6)
			# Bidirectional jumpable ground shockwave lanes (left & right, 14px tall)
			var lane_h_g: float = 14.0
			var origin_off_g: float = 30.0
			var lane_len_g: float = cfg.attack_range_travel if cfg != null else 300.0
			var wave_col: Color = Color(0.54, 0.98, 0.56, 1.0).lerp(g_col, 0.55)
			var spacing_g: float = 24.0
			var scroll_g: float = fmod(anim_t * 78.0, spacing_g)
			for dir_s: float in [-1.0, 1.0]:
				var wall_g: float = proxy_ref.raycast_solid_distance(Vector2(0.0, -10.0), Vector2(dir_s, 0.0), origin_off_g + lane_len_g)
				if wall_g <= origin_off_g + 2.0:
					continue
				var cl_g: float = maxf(0.0, wall_g - origin_off_g)
				var sx_g: float = dir_s * origin_off_g
				var ex_g: float = sx_g + dir_s * cl_g
				var we_g: float = clampf(proxy_ref.global_position.x + ex_g, bounds_x.x, bounds_x.y)
				ex_g = we_g - proxy_ref.global_position.x
				var lx_g: float = minf(sx_g, ex_g)
				var w_g: float = maxf(10.0, absf(ex_g - sx_g))
				draw_rect(Rect2(Vector2(lx_g, -lane_h_g), Vector2(w_g, lane_h_g)), Color(wave_col.r, wave_col.g, wave_col.b, fill_alpha * 0.56), true)
				var sw_g: float = w_g * prog
				var sw_xg: float = sx_g if dir_s > 0.0 else (sx_g - sw_g)
				draw_rect(Rect2(Vector2(sw_xg, -lane_h_g), Vector2(sw_g, lane_h_g)), Color(g_col.r, g_col.g, g_col.b, fill_alpha * 1.12), true)
				draw_rect(Rect2(Vector2(lx_g, -lane_h_g), Vector2(w_g, lane_h_g)), g_border, false, 1.5)
				var dg: float = scroll_g
				while dg < w_g - 8.0:
					var cgx: float = sx_g + dir_s * dg
					draw_line(Vector2(cgx - dir_s * 5.0, -4.0), Vector2(cgx + dir_s * 2.0, -lane_h_g + 1.0), g_border, 1.5)
					dg += spacing_g
			return

		var is_charge: bool = (kind == 2) or (kind == 0 and cfg != null and cfg.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE)
		if is_charge:
			# Exact 1-for-1 Tunnel Boar / Stoneback Matriarch Charge lane (clamped cleanly at solid walls/pillars)
			var lane_h: float = cfg.attack_hitbox_size.y if cfg != null else 30.0
			var lane_len: float = (cfg.attack_speed * cfg.attack_active_sec + cfg.attack_hitbox_size.x * 0.5) if cfg != null else 218.0
			var start_x: float = facing_f * (sz.x * 0.25)
			var wall_dist: float = proxy_ref.raycast_solid_distance(Vector2(0.0, -12.0), Vector2(facing_f, 0.0), absf(start_x) + lane_len)
			var clamped_len: float = maxf(0.0, wall_dist - absf(start_x))
			var end_x: float = start_x + facing_f * clamped_len
			var w_end: float = clampf(proxy_ref.global_position.x + end_x, bounds_x.x, bounds_x.y)
			end_x = w_end - proxy_ref.global_position.x
			var lx: float = minf(start_x, end_x)
			var rx: float = maxf(start_x, end_x)
			var w: float = maxf(10.0, rx - lx)
			draw_rect(Rect2(Vector2(lx, -lane_h), Vector2(w, lane_h)), Color(base_col.r, base_col.g, base_col.b, fill_alpha * 0.65), true)
			var sw_w: float = w * prog
			var sw_x: float = start_x if facing_f > 0.0 else (start_x - sw_w)
			draw_rect(Rect2(Vector2(sw_x, -lane_h), Vector2(sw_w, lane_h)), Color(base_col.r, base_col.g, base_col.b, fill_alpha), true)
			draw_rect(Rect2(Vector2(lx, -lane_h), Vector2(w, lane_h)), border_col, false, 1.5)
			var spacing: float = 26.0
			var scroll: float = fmod(anim_t * 95.0, spacing)
			var mid_y: float = -lane_h * 0.5
			var chev_h: float = minf(9.0, lane_h * 0.34)
			var dist: float = scroll
			while dist < w - 8.0:
				var cx: float = start_x + facing_f * dist
				var tip_x: float = cx + facing_f * 6.0
				draw_line(Vector2(cx, mid_y - chev_h), Vector2(tip_x, mid_y), border_col, 1.8)
				draw_line(Vector2(tip_x, mid_y), Vector2(cx, mid_y + chev_h), border_col, 1.8)
				dist += spacing
		else:
			# Exact 1-for-1 Cave Spider / Stoneback Matriarch Ground Shockwave floor lane (14px height, stops flush at solid walls)
			var lane_h: float = 14.0
			var origin_off: float = 28.0 if proxy_ref.is_boss else 18.0
			var lane_len: float = cfg.attack_range_travel if cfg != null else 270.0
			var start_x: float = facing_f * origin_off
			var wall_dist: float = proxy_ref.raycast_solid_distance(Vector2(0.0, -10.0), Vector2(facing_f, 0.0), origin_off + lane_len)
			if wall_dist <= origin_off + 2.0:
				return
			var clamped_len: float = maxf(0.0, wall_dist - origin_off)
			var end_x: float = start_x + facing_f * clamped_len
			var w_end: float = clampf(proxy_ref.global_position.x + end_x, bounds_x.x, bounds_x.y)
			end_x = w_end - proxy_ref.global_position.x
			var lx: float = minf(start_x, end_x)
			var rx: float = maxf(start_x, end_x)
			var w: float = maxf(10.0, rx - lx)
			draw_rect(Rect2(Vector2(lx, -lane_h), Vector2(w, lane_h)), Color(base_col.r, base_col.g, base_col.b, fill_alpha * 0.60), true)
			var sw_w: float = w * prog
			var sw_x: float = start_x if facing_f > 0.0 else (start_x - sw_w)
			draw_rect(Rect2(Vector2(sw_x, -lane_h), Vector2(sw_w, lane_h)), Color(base_col.r, base_col.g, base_col.b, fill_alpha * 1.15), true)
			draw_rect(Rect2(Vector2(lx, -lane_h), Vector2(w, lane_h)), border_col, false, 1.5)
			# Crisp floor-wave crests along the exact 14px jump ceiling line
			var spacing: float = 24.0
			var scroll: float = fmod(anim_t * 72.0, spacing)
			var dist: float = scroll
			while dist < w - 8.0:
				var cx: float = start_x + facing_f * dist
				draw_line(Vector2(cx - facing_f * 5.0, -4.0), Vector2(cx + facing_f * 2.0, -lane_h + 1.0), border_col, 1.5)
				dist += spacing


## Guardrail: Overhead 16x16 pixel warning icon + pixel-framed progress bar render at z_index = 6
## cleanly above get_visual_height() (never clipping Stoneback Matriarch's wings/horns).
class TelegraphHudOverlay extends Node2D:
	var proxy_ref: EnemyProxy = null

	func _draw() -> void:
		if DisplayServer.get_name() == "headless" or proxy_ref == null:
			return
		if proxy_ref.ai_state != EnemyController.AIState.WINDUP:
			return

		var prog: float = clampf(proxy_ref.get_telegraph_progress(), 0.0, 1.0)
		var anim_t: float = proxy_ref.get_windup_anim_time()
		var flash_hot: bool = prog >= 0.85 and (int(floorf(anim_t * 18.0)) % 2 == 0)
		var vh: float = proxy_ref.get_visual_height()
		var kind: int = proxy_ref.telegraph_kind
		var cfg: MobConfig = proxy_ref.get_mob_config()
		var is_charge: bool = (kind == 2 or kind == 6 or kind == 8) or (kind == 0 and cfg != null and cfg.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE)

		var bar_w: float = 44.0
		var bar_h: float = 7.0
		var total_w: float = 16.0 + 4.0 + bar_w
		var start_x: float = -total_w * 0.5
		var row_center_y: float = (-vh - 25.0) if proxy_ref.is_boss else (-vh - 38.0)

		# 1. Crisp 16x16 pixel warning icon (flips charge chevrons horizontally when facing left!)
		var icon_tex: Texture2D = EnemyProxy.get_telegraph_icon(kind, is_charge)
		if icon_tex != null:
			var icon_pos: Vector2 = Vector2(start_x, row_center_y - 8.0)
			var icon_tint: Color = Color(1.35, 1.35, 1.35, 1.0) if flash_hot else (Color(0.65, 1.0, 0.38, 1.0) if kind == 5 else Color.WHITE)
			if is_charge and proxy_ref.get_facing() < 0:
				draw_set_transform(icon_pos + Vector2(8.0, 8.0), 0.0, Vector2(-1.0, 1.0))
				draw_texture_rect(icon_tex, Rect2(Vector2(-8.0, -8.0), Vector2(16.0, 16.0)), false, icon_tint)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_texture_rect(icon_tex, Rect2(icon_pos, Vector2(16.0, 16.0)), false, icon_tint)

		# 2. Pixel-framed dark-slate windup bar ramping amber-gold -> vivid crimson + impact flash!
		var bar_x: float = start_x + 20.0
		var bar_y: float = row_center_y - bar_h * 0.5
		var fill_col: Color = Color(1.0, 0.78, 0.22, 1.0).lerp(Color(1.0, 0.20, 0.28, 1.0), prog)
		if kind == 3 or kind == 4:
			fill_col = Color(0.84, 0.36, 1.0, 1.0).lerp(Color(1.0, 0.20, 0.56, 1.0), prog)
		elif kind == 5:
			fill_col = Color(0.46, 0.94, 0.22, 1.0).lerp(Color(0.92, 1.0, 0.32, 1.0), prog)
		elif kind == 7:
			fill_col = Color(1.0, 0.60, 0.18, 1.0).lerp(Color(0.54, 0.98, 0.28, 1.0), prog)
		elif kind == 8:
			fill_col = Color(1.0, 0.44, 0.24, 1.0).lerp(Color(0.86, 0.34, 1.0, 1.0), prog)
		elif kind == 9:
			fill_col = Color(0.24, 0.94, 0.78, 1.0).lerp(Color(1.0, 0.64, 0.24, 1.0), prog)
		elif kind == 10:
			fill_col = Color(1.0, 0.64, 0.18, 1.0).lerp(Color(1.0, 0.20, 0.18, 1.0), prog)
		if flash_hot:
			fill_col = Color(1.0, 0.96, 0.88, 1.0)
		var frame_col: Color = Color(1.0, 0.96, 0.88, 1.0) if flash_hot else Color(0.85, 0.88, 0.96, 0.92)

		draw_rect(Rect2(Vector2(bar_x - 1.0, bar_y - 1.0), Vector2(bar_w + 2.0, bar_h + 2.0)), Color(0.04, 0.05, 0.08, 0.95), true)
		draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w * prog, bar_h)), fill_col, true)
		draw_rect(Rect2(Vector2(bar_x - 1.0, bar_y - 1.0), Vector2(bar_w + 2.0, bar_h + 2.0)), frame_col, false, 1.0)


const MOB_CONFIG_MAP: Dictionary = {
	"cave_spider": "res://data/mobs/cave_spider.tres",
	"tunnel_boar": "res://data/mobs/tunnel_boar.tres",
	"cavern_bat": "res://data/mobs/cavern_bat.tres",
	"shale_scorpion": "res://data/mobs/shale_scorpion.tres",
	"obsidian_viper": "res://data/mobs/obsidian_viper.tres",
	"sporeback_beetle": "res://data/mobs/sporeback_beetle.tres",
	"fungal_golem": "res://data/mobs/fungal_golem.tres",
	"stoneback_matriarch": "res://data/mobs/stoneback_matriarch.tres",
}
const TELEGRAPH_ICON_PATHS: Dictionary = {
	"shockwave": "res://assets/icons/telegraphs/warn_shockwave.png",
	"charge": "res://assets/icons/telegraphs/warn_charge.png",
	"tremor": "res://assets/icons/telegraphs/warn_tremor.png",
	"roar": "res://assets/icons/telegraphs/warn_boss_roar.png",
}
const MOVE_HOLD_GRACE_SEC: float = 0.11
const HIT_ANIM_DURATION_SEC: float = 0.22

static var _telegraph_icon_cache: Dictionary = {}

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
var _last_attack_kind: int = 0
var _target_aim_angle: float = 0.0
var _visual_aim_angle: float = 0.0
var _windup_anim_time: float = 0.0
var _windup_redraw_accum: float = 0.0
var _is_slowed: bool = false
var _hit_flash_timer: float = 0.0
var _hitstop_timer: float = 0.0
var _hit_dir_x: float = 1.0
var _base_body_pos: Vector2 = Vector2.ZERO
var _current_body_color: Color = Color(0.6, 0.3, 0.3, 1.0)
var _current_sprite_modulate: Color = Color.WHITE
var _last_overlay_sig: String = ""

var _uses_sprite: bool = false
var _visual_height: float = 24.0
var _sprite_pivot: Node2D = null
var _body_sprite: AnimatedSprite2D = null
var _emissive_sprite: AnimatedSprite2D = null
var _last_emissive_anim: StringName = &""
var _last_emissive_frame: int = -1
var _last_emissive_flip: bool = false
var _dissolving: bool = false
var _dissolve_elapsed: float = 0.0
var _dissolve_hitstop_sec: float = 0.0
var _dissolve_total_sec: float = 0.40
var _last_hp: float = 100.0
var _last_max_hp: float = 100.0
var _was_damaged: bool = false
var _viewer_level: int = 1

@onready var _body_rect: ColorRect = $BodyRect
@onready var _facing_marker: Polygon2D = $FacingMarker
@onready var _telegraph_bar: ColorRect = $TelegraphBar
@onready var _hp_bg: ColorRect = $HpBg
@onready var _hp_fill: ColorRect = $HpFill
@onready var _state_label: Label = $StateLabel
var _nameplate: MonsterNameplate = null
var _overlay_draw: StatusAggroOverlay = null
var _telegraph_ground: TelegraphGroundOverlay = null
var _telegraph_hud: TelegraphHudOverlay = null


static func get_telegraph_icon(kind: int, is_charge: bool) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var key: String = "shockwave"
	if kind == 3 or kind == 9:
		key = "tremor"
	elif kind == 4:
		key = "roar"
	elif is_charge:
		key = "charge"
	if _telegraph_icon_cache.has(key):
		return _telegraph_icon_cache[key] as Texture2D
	var path: String = str(TELEGRAPH_ICON_PATHS.get(key, ""))
	var tex: Texture2D = null
	if not path.is_empty():
		if ResourceLoader.exists(path):
			var res: Resource = ResourceLoader.load(path)
			if res is Texture2D:
				tex = res as Texture2D
		if tex == null:
			var abs_path: String = ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				var img: Image = Image.load_from_file(abs_path)
				if img != null and not img.is_empty():
					tex = ImageTexture.create_from_image(img)
	_telegraph_icon_cache[key] = tex
	return tex


func _ready() -> void:
	# Guardrail: EnemyProxy drives manual exponential smoothing in _process().
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	for ci_node: CanvasItem in [_telegraph_bar, _hp_bg, _hp_fill, _state_label]:
		if ci_node != null:
			ci_node.light_mask = 0
			ci_node.material = unshaded
	if _telegraph_bar != null:
		_telegraph_bar.visible = false
	if _hp_bg != null:
		_hp_bg.visible = false
	if _hp_fill != null:
		_hp_fill.visible = false
	if _state_label != null:
		_state_label.scale = Vector2(0.76, 0.76)
		UiThemeFactory.apply_hud_outline(_state_label, 2)

	_nameplate = MonsterNameplate.new()
	_nameplate.name = "MonsterNameplate"
	add_child(_nameplate)

	_overlay_draw = StatusAggroOverlay.new()
	_overlay_draw.name = "StatusAggroOverlay"
	_overlay_draw.proxy_ref = self
	_overlay_draw.z_index = 4
	_overlay_draw.light_mask = 0
	_overlay_draw.material = unshaded
	add_child(_overlay_draw)

	# Split-Z Telegraphs: Ground danger zone behind entities (z = -1), Overhead icon + bar on top (z = 6).
	_telegraph_ground = TelegraphGroundOverlay.new()
	_telegraph_ground.name = "TelegraphGroundOverlay"
	_telegraph_ground.proxy_ref = self
	_telegraph_ground.z_index = -1
	_telegraph_ground.light_mask = 0
	_telegraph_ground.material = unshaded
	_telegraph_ground.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_telegraph_ground.visible = false
	add_child(_telegraph_ground)

	_telegraph_hud = TelegraphHudOverlay.new()
	_telegraph_hud.name = "TelegraphHudOverlay"
	_telegraph_hud.proxy_ref = self
	_telegraph_hud.z_index = 6
	_telegraph_hud.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_telegraph_hud.light_mask = 0
	_telegraph_hud.material = unshaded
	_telegraph_hud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_telegraph_hud.visible = false
	add_child(_telegraph_hud)


func get_mob_config() -> MobConfig:
	return _config


func get_facing() -> int:
	return _facing


func get_telegraph_progress() -> float:
	return _telegraph_progress


func get_windup_anim_time() -> float:
	return _windup_anim_time


func get_body_size() -> Vector2:
	return _config.collider_size if _config != null else Vector2(32.0, 24.0)


func get_visual_height() -> float:
	return _visual_height


## Returns horizontal world bounds (left_x, right_x) so Tremor / Charge lanes never poke through walls or ArenaBarrier.
func get_arena_clamp_bounds() -> Vector2:
	var p1: Node = get_parent()
	var p2: Node = p1.get_parent() if p1 != null else null
	if p2 is FloorBase:
		var fl: FloorBase = p2 as FloorBase
		var min_x: float = fl.min_bound_x + 12.0
		var max_x: float = fl.max_bound_x - 12.0
		if is_boss and global_position.x >= fl.arena_barrier_x:
			min_x = maxf(min_x, fl.arena_barrier_x + 14.0)
		return Vector2(min_x, max_x)
	return Vector2(global_position.x - 420.0, global_position.x + 420.0)


func configure(snap: EnemySnapshot, viewer_peer_id: int = 0, viewer_level: int = 1) -> void:
	mob_uid = snap.mob_uid
	local_peer_id = viewer_peer_id
	_viewer_level = maxi(1, viewer_level)
	var path: String = str(MOB_CONFIG_MAP.get(snap.mob_id, "res://data/mobs/cave_spider.tres"))
	var res: Resource = load(path)
	if res is MobConfig:
		_config = res as MobConfig

	is_boss = snap.is_boss or (_config != null and _config.is_boss)
	global_position = snap.position
	_target_pos = snap.position
	_prev_snap_pos = snap.position
	_has_prev_snap = true
	_move_hold_timer = 0.0
	_hit_anim_timer = 0.0
	_windup_anim_time = 0.0
	_windup_redraw_accum = 0.0

	_setup_sprites()
	_apply_config_geometry()
	if _nameplate != null:
		if is_boss:
			_nameplate.hide_now()
		else:
			var m_name: String = _config.display_name if _config != null else snap.mob_id
			var m_lvl: int = _config.level if _config != null else 1
			_nameplate.configure(m_name, m_lvl, -get_visual_height() - 4.0, _viewer_level)
	apply_snapshot(snap)


func _setup_sprites() -> void:
	_uses_sprite = false
	var sz: Vector2 = get_body_size()
	_visual_height = sz.y
	if _config != null and _config.sprite_offset.y < 0.0:
		_visual_height = maxf(sz.y, absf(_config.sprite_offset.y) * 2.0)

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
		_body_sprite.light_mask = 1
		_body_sprite.material = null
		_body_sprite.frame_changed.connect(_on_body_frame_changed)
		_body_sprite.animation_changed.connect(_on_body_frame_changed)
		_sprite_pivot.add_child(_body_sprite)

	_body_sprite.offset = _config.sprite_offset
	_body_sprite.sprite_frames = body_frames
	_body_sprite.play(&"idle" if body_frames.has_animation(&"idle") else probe_anim)

	if not _config.emissive_sheet_path.is_empty():
		var em_frames: SpriteFrames = AsepriteFramesCache.get_frames(_config.emissive_sheet_path)
		if em_frames != null:
			if _emissive_sprite == null:
				_emissive_sprite = AnimatedSprite2D.new()
				_emissive_sprite.name = "EmissiveSprite"
				_emissive_sprite.centered = true
				_emissive_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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

	if _nameplate != null:
		_nameplate.set_anchor_y(-vh - 4.0)
	_state_label.position = Vector2(-36.0, (-vh - 26.0) if is_boss else (-vh - 40.0))


func set_viewer_level(viewer_level: int) -> void:
	var clamped: int = maxi(1, viewer_level)
	if clamped == _viewer_level:
		return
	_viewer_level = clamped
	if _nameplate != null and not is_boss:
		_nameplate.set_viewer_level(_viewer_level)


func set_nameplate_alpha(alpha: float) -> void:
	if _nameplate == null:
		return
	if is_boss or _dissolving:
		_nameplate.hide_now()
		return
	_nameplate.set_visibility_alpha(alpha)


func is_nameplate_forced_visible() -> bool:
	if is_boss or _dissolving:
		return false
	if _last_hp < _last_max_hp - 0.5:
		return true
	if target_peer_id > 0:
		return true
	if (
		ai_state == EnemyController.AIState.WINDUP
		or ai_state == EnemyController.AIState.ATTACK
		or ai_state == EnemyController.AIState.STAGGERED
		or ai_state == EnemyController.AIState.RECOVERY
		or ai_state == EnemyController.AIState.CHASE
	):
		return true
	return not statuses.is_empty()


func is_dissolving() -> bool:
	return _dissolving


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


func get_visual_aim_angle() -> float:
	return _visual_aim_angle


func raycast_solid_distance(local_origin: Vector2, dir: Vector2, max_dist: float) -> float:
	var w2d: World2D = get_world_2d()
	if w2d == null or max_dist <= 1.0:
		return max_dist
	var from_pt: Vector2 = global_position + local_origin
	var to_pt: Vector2 = from_pt + dir.normalized() * max_dist
	var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from_pt, to_pt, 1)
	ray.hit_from_inside = true
	var hit: Dictionary = w2d.direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return max_dist
	return clampf(from_pt.distance_to(hit["position"] as Vector2), 0.0, max_dist)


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
	if _has_prev_snap and snap.position.distance_to(_prev_snap_pos) > 0.6:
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
	_target_aim_angle = snap.telegraph_aim_angle
	_is_slowed = snap.is_slowed

	if prev_state != EnemyController.AIState.WINDUP and ai_state == EnemyController.AIState.WINDUP:
		windup_started.emit(snap.position, is_boss, telegraph_kind)
		_visual_aim_angle = _target_aim_angle
		_hit_anim_timer = 0.0
		_windup_anim_time = 0.0
		_windup_redraw_accum = 0.0
	if ai_state == EnemyController.AIState.WINDUP or ai_state == EnemyController.AIState.ATTACK:
		_last_attack_kind = telegraph_kind
	if not is_boss and prev_state == EnemyController.AIState.ATTACK and ai_state == EnemyController.AIState.RECOVERY:
		recovery_started.emit(snap.position, snap.mob_id, _facing, _last_attack_kind == 5)

	if snap.hp < snap.max_hp - 0.5:
		_was_damaged = true
	_last_hp = snap.hp
	_last_max_hp = maxf(1.0, snap.max_hp)
	var ratio: float = clampf(snap.hp / _last_max_hp, 0.0, 1.0)
	if _nameplate != null:
		if is_boss:
			_nameplate.hide_now()
		else:
			_nameplate.set_hp_ratio(ratio)

	var sz: Vector2 = get_body_size()
	if not _uses_sprite:
		_facing_marker.scale.x = float(_facing)
		_facing_marker.position = Vector2(0.0, -sz.y * 0.55)

	var base_color: Color = _config.body_color if _config != null else Color(0.6, 0.3, 0.3, 1.0)
	var tele_color: Color = _config.telegraph_color if _config != null else Color(1.0, 0.4, 0.2, 1.0)
	if is_boss and boss_phase >= 2:
		base_color = base_color.lerp(Color(0.65, 0.22, 0.88, 1.0), 0.45)

	var sprite_tint: Color = Color.WHITE
	var danger_override_blend: float = 0.0
	var is_boar: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.TELEGRAPHED_CHARGE
	var is_spider: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.LOW_GROUND_SHOCKWAVE
	var is_bat: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.FLYING_SWOOP
	var is_scorpion: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.VENOM_TAIL_STING
	var is_viper: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.COIL_LEAP_STRIKE
	var is_beetle: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.SPORE_CLOUD_BURST
	var is_golem: bool = (not is_boss) and _config != null and _config.attack_type == MobConfig.MobAttackType.DUAL_GROUND_POUND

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
		elif telegraph_kind == 4:
			_current_body_color = Color(0.88, 0.35, 1.0, 1.0)
			sprite_tint = Color(1.22, 0.88, 1.32, 1.0)
		elif is_spider and telegraph_kind == 5:
			# Vivid toxic neon-green surge during Spider angled anti-perch venom spit windup.
			var v_t: float = clampf(_telegraph_progress, 0.0, 1.0)
			_current_body_color = base_color.lerp(Color(0.42, 1.0, 0.28, 1.0), 0.45 + 0.55 * v_t)
			sprite_tint = Color.WHITE.lerp(Color(0.62, 1.62, 0.48, 1.0), 0.35 + 0.65 * v_t)
			danger_override_blend = 0.45 + 0.55 * v_t
		elif is_scorpion and telegraph_kind == 7:
			# Arched tail telegraph: fiery orange ramping into toxic-green venom surge.
			var sc_t: float = clampf(_telegraph_progress, 0.0, 1.0)
			_current_body_color = base_color.lerp(Color(0.68, 1.0, 0.28, 1.0), 0.45 + 0.55 * sc_t)
			sprite_tint = Color(1.48, 0.78, 0.34, 1.0).lerp(Color(0.86, 1.56, 0.42, 1.0), sc_t)
			danger_override_blend = 0.50 + 0.50 * sc_t
		elif is_viper and telegraph_kind == 8:
			# Tight spring-coil: vivid fiery red-orange / violet flash ramp.
			var vp_t: float = clampf(_telegraph_progress, 0.0, 1.0)
			_current_body_color = base_color.lerp(Color(0.96, 0.34, 0.96, 1.0), 0.45 + 0.55 * vp_t)
			sprite_tint = Color(1.52, 0.66, 0.42, 1.0).lerp(Color(1.48, 0.58, 1.56, 1.0), vp_t)
			danger_override_blend = 0.50 + 0.50 * vp_t
		elif is_beetle and telegraph_kind == 9:
			# Armored crouch: glowing teal ramping into warm orange spore-burst charge.
			var bt_t: float = clampf(_telegraph_progress, 0.0, 1.0)
			_current_body_color = base_color.lerp(Color(0.32, 0.96, 0.80, 1.0), 0.45 + 0.55 * bt_t)
			sprite_tint = Color(0.84, 1.44, 1.32, 1.0).lerp(Color(1.54, 0.94, 0.48, 1.0), bt_t)
			danger_override_blend = 0.45 + 0.55 * bt_t
		elif is_golem and telegraph_kind == 10:
			# Overhead two-fist raise: bold fiery red-orange juggernaut flash.
			var gl_t: float = clampf(_telegraph_progress, 0.0, 1.0)
			_current_body_color = base_color.lerp(Color(1.0, 0.36, 0.16, 1.0), 0.50 + 0.50 * gl_t)
			sprite_tint = Color(1.32, 0.92, 0.52, 1.0).lerp(Color(1.74, 0.54, 0.24, 1.0), gl_t)
			danger_override_blend = 0.55 + 0.45 * gl_t
		elif is_boar or is_spider or is_bat:
			# Warm fiery red-orange ramp during charge / shockwave / bat swoop windup.
			var late_t: float = clampf((_telegraph_progress - 0.35) / 0.65, 0.0, 1.0)
			_current_body_color = base_color.lerp(tele_color, 0.5 + 0.5 * _telegraph_progress)
			sprite_tint = Color.WHITE.lerp(Color(1.52, 0.66, 0.32, 1.0), late_t)
			danger_override_blend = late_t * 0.90
		else:
			_current_body_color = base_color.lerp(tele_color, 0.5 + 0.5 * _telegraph_progress)
			sprite_tint = Color.WHITE.lerp(Color(1.20, 0.92, 0.82, 1.0), _telegraph_progress)
		# Guardrail: Suppress plain WINDUP text on StateLabel while pixel telegraph icon + bar is active.
		_state_label.visible = false
	elif ai_state == EnemyController.AIState.ATTACK:
		_current_body_color = tele_color
		if is_spider and telegraph_kind == 5:
			# Vivid toxic neon-green peak while firing angled venom spit.
			sprite_tint = Color(0.54, 1.78, 0.40, 1.0)
			danger_override_blend = 1.0
		elif is_boar or is_bat:
			# Unmistakable fiery red-orange danger tint throughout active Boar charge or Bat swoop.
			sprite_tint = Color(1.72, 0.46, 0.22, 1.0)
			danger_override_blend = 1.0
		elif is_scorpion:
			# Vivid toxic-green & amber sting surge during active Shale Scorpion tail whip.
			sprite_tint = Color(0.82, 1.66, 0.38, 1.0)
			danger_override_blend = 1.0
		elif is_viper:
			# Fiery orange-violet strike flash during active Obsidian Viper coil-leap.
			sprite_tint = Color(1.68, 0.52, 1.18, 1.0)
			danger_override_blend = 1.0
		elif is_beetle:
			# Radiant teal-orange spore-cloud eruption flash.
			sprite_tint = Color(0.76, 1.66, 1.36, 1.0)
			danger_override_blend = 1.0
		elif is_golem:
			# Bold fiery red-orange slam impact flash.
			sprite_tint = Color(1.76, 0.48, 0.22, 1.0)
			danger_override_blend = 1.0
		elif is_spider:
			# High-visibility fiery red-orange danger tint during active Spider shockwave/lunge.
			sprite_tint = Color(1.66, 0.48, 0.24, 1.0)
			danger_override_blend = 1.0
		else:
			sprite_tint = Color(1.14, 0.96, 0.90, 1.0)
		_state_label.visible = false
	else:
		_current_body_color = base_color.lerp(Color(0.45, 0.85, 1.0, 1.0), 0.45) if _is_slowed else base_color
		sprite_tint = Color(0.60, 0.92, 1.18, 1.0) if _is_slowed else Color.WHITE
		if _is_slowed:
			_state_label.text = "SLOW"
			_state_label.modulate = Color(0.55, 0.92, 1.0, 1.0)
			_state_label.visible = true
		else:
			_state_label.visible = false

	# Blend any custom sprite_tint toward Color.WHITE during danger surges so telegraphs always pop crisply.
	var cfg_tint: Color = _config.sprite_tint if _config != null else Color.WHITE
	var eff_cfg_tint: Color = cfg_tint.lerp(Color.WHITE, danger_override_blend) if danger_override_blend > 0.001 else cfg_tint
	_current_sprite_modulate = Color(
		sprite_tint.r * eff_cfg_tint.r,
		sprite_tint.g * eff_cfg_tint.g,
		sprite_tint.b * eff_cfg_tint.b,
		sprite_tint.a
	)
	_apply_visual_tint()

	if _uses_sprite:
		_update_sprite_animation()

	# Split-Z Telegraph visibility & redraw strictly gated to WINDUP (zero idle-frame redraws!).
	var is_windup: bool = (ai_state == EnemyController.AIState.WINDUP)
	if _telegraph_ground != null:
		_telegraph_ground.visible = is_windup
		if is_windup:
			_telegraph_ground.queue_redraw()
	if _telegraph_hud != null:
		_telegraph_hud.visible = is_windup
		if is_windup:
			_telegraph_hud.queue_redraw()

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
			elif not is_boss and (ai_state == EnemyController.AIState.WINDUP or ai_state == EnemyController.AIState.ATTACK):
				if telegraph_kind == 5 or telegraph_kind == 7:
					_emissive_sprite.modulate = Color(0.92, 1.65, 0.65, em_alpha)
				elif telegraph_kind == 8:
					_emissive_sprite.modulate = Color(1.58, 0.68, 1.68, em_alpha)
				elif telegraph_kind == 9:
					_emissive_sprite.modulate = Color(1.24, 1.68, 1.36, em_alpha)
				elif telegraph_kind == 10:
					_emissive_sprite.modulate = Color(1.76, 0.72, 0.36, em_alpha)
				else:
					_emissive_sprite.modulate = Color(1.52, 0.82, 0.54, em_alpha)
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
		return &"recover" if sf.has_animation(&"recover") else &"idle"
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


func was_damaged_in_combat() -> bool:
	return _was_damaged or _last_hp <= 0.0


func get_dissolve_accent_color() -> Color:
	if is_boss:
		return Color(0.95, 0.28, 0.68, 1.0)
	return _config.body_color if _config != null else Color(0.68, 0.56, 0.88, 1.0)


## Plays a purely client-side defeat flash + vertical dissolve before freeing (never called on phase swap/zone exit).
func start_defeat_dissolve(is_boss_kill: bool) -> void:
	if _dissolving:
		return
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	_dissolving = true
	_dissolve_elapsed = 0.0
	_dissolve_hitstop_sec = 0.085 if is_boss_kill else 0.055
	_dissolve_total_sec = 0.52 if is_boss_kill else 0.38
	if _nameplate != null:
		_nameplate.hide_now()
	for ui_node: CanvasItem in [_hp_bg, _hp_fill, _state_label, _telegraph_bar, _overlay_draw, _telegraph_ground, _telegraph_hud]:
		if ui_node != null:
			ui_node.visible = false
	if _uses_sprite and _body_sprite != null:
		_body_sprite.pause()
		_body_sprite.modulate = Color(2.8, 2.8, 2.8, 1.0)
	if _emissive_sprite != null and _emissive_sprite.visible:
		_emissive_sprite.modulate = Color(2.4, 2.0, 2.6, 1.0)
	elif _body_rect != null:
		_body_rect.color = Color.WHITE


func _process(delta: float) -> void:
	if _dissolving:
		_dissolve_elapsed += delta
		if _dissolve_elapsed < _dissolve_hitstop_sec:
			var shake: Vector2 = Vector2(randf_range(-3.5, 3.5), randf_range(-2.2, 2.2))
			if _uses_sprite and _sprite_pivot != null:
				_sprite_pivot.position = shake
			elif _body_rect != null:
				_body_rect.position = _base_body_pos + shake
			return
		var dt_after: float = _dissolve_elapsed - _dissolve_hitstop_sec
		var fade_dur: float = maxf(0.12, _dissolve_total_sec - _dissolve_hitstop_sec)
		var t_dis: float = clampf(dt_after / fade_dur, 0.0, 1.0)
		var alpha: float = 1.0 - t_dis * t_dis
		if _uses_sprite and _sprite_pivot != null:
			_sprite_pivot.position = Vector2(0.0, 6.0 * t_dis)
			_sprite_pivot.scale = Vector2(1.0 + 0.14 * t_dis, maxf(0.08, 1.0 - 0.72 * t_dis))
			var tint_d: Color = Color(1.0, 0.55, 0.85, alpha) if is_boss else Color(0.85, 0.88, 0.96, alpha)
			if _body_sprite != null:
				_body_sprite.modulate = tint_d
			if _emissive_sprite != null and _emissive_sprite.visible:
				_emissive_sprite.modulate = Color(1.4, 0.8, 1.4, alpha)
		elif _body_rect != null:
			_body_rect.position = _base_body_pos + Vector2(0.0, 6.0 * t_dis)
			_body_rect.modulate.a = alpha
		if _dissolve_elapsed >= _dissolve_total_sec:
			queue_free()
		return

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

	# Strictly gated chevron scroll, live venom aim glide & impact-flash tick ONLY during active WINDUP (zero idle redraws!).
	if ai_state == EnemyController.AIState.WINDUP:
		_windup_anim_time += delta
		if telegraph_kind == 5 or telegraph_kind == 6:
			_visual_aim_angle = lerp_angle(_visual_aim_angle, _target_aim_angle, 1.0 - exp(-18.0 * delta))
		_windup_redraw_accum += delta
		if _windup_redraw_accum >= 0.032:
			_windup_redraw_accum = 0.0
			if _telegraph_ground != null and _telegraph_ground.visible:
				_telegraph_ground.queue_redraw()
			if _telegraph_hud != null and _telegraph_hud.visible:
				_telegraph_hud.queue_redraw()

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
