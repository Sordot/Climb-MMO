class_name CombatVfxLayer
extends Node2D
## Client-only combat kinesthetics & feedback layer (Slice 0.5.5).
## Renders glowing crescent melee smear arcs, directional hit-spark particles,
## dash/blink/dodge silhouette afterimages, Monk ally light tethers, AoE rings,
## subtle Wizard mouse-aim reticle, and weight-styled floating combat text.
## Strictly disabled on --headless servers (zero Engine.time_scale changes).

class VfxItem extends RefCounted:
	var kind: String = ""
	var pos: Vector2 = Vector2.ZERO
	var pos_end: Vector2 = Vector2.ZERO
	var color: Color = Color.WHITE
	var param_a: float = 0.0
	var param_b: float = 0.0
	var dir_x: float = 1.0
	var is_heavy: bool = false
	var elapsed: float = 0.0
	var duration: float = 0.22


class SparkParticle extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var color: Color = Color.WHITE
	var size: float = 2.5
	var elapsed: float = 0.0
	var duration: float = 0.22


class DustParticle extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var color: Color = Color(0.76, 0.78, 0.84, 0.85)
	var size: float = 2.0
	var elapsed: float = 0.0
	var duration: float = 0.24


var show_aim_reticle: bool = false
var aim_reticle_pos: Vector2 = Vector2.ZERO
var aim_reticle_color: Color = Color(0.55, 0.88, 1.0, 0.72)

var _vfx_items: Array[VfxItem] = []
var _sparks: Array[SparkParticle] = []
var _dusts: Array[DustParticle] = []
var _disabled: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		set_process(false)
		return
	z_index = 20
	material = LightTextureCache.get_unshaded_material()


## Spawns crisp 2x2 / 3x3 pixel-square movement dust puffs (client-only, suppressed for Ghosts).
func spawn_dust_burst(
	feet_pos: Vector2,
	count: int,
	spread_vx: float = 55.0,
	lift_vy: float = 42.0,
	tint: Color = Color(0.76, 0.78, 0.85, 0.82)
) -> void:
	if _disabled or count <= 0:
		return
	for i: int in range(count):
		var d: DustParticle = DustParticle.new()
		d.pos = feet_pos + Vector2(randf_range(-8.0, 8.0), randf_range(-3.0, 0.0))
		d.vel = Vector2(randf_range(-spread_vx, spread_vx), randf_range(-lift_vy, -10.0))
		d.color = tint
		d.size = 3.0 if (i % 2 == 0 and count >= 5) else 2.0
		d.duration = randf_range(0.18, 0.30)
		_dusts.append(d)
	queue_redraw()


func set_aim_reticle(active: bool, world_pos: Vector2, color: Color = Color(0.55, 0.88, 1.0, 0.72)) -> void:
	if _disabled:
		return
	show_aim_reticle = active
	aim_reticle_pos = world_pos
	aim_reticle_color = color
	queue_redraw()


func push_events(events: Array) -> void:
	if _disabled:
		return
	for ev_val: Variant in events:
		var ev: Array = ev_val as Array
		if ev.size() < 6:
			continue
		var kind: String = str(ev[0])
		var world_pos: Vector2 = Vector2(float(ev[1]), float(ev[2]))
		var color: Color = Color.hex(int(ev[3]))

		if kind == "text":
			var style: int = int(roundf(float(ev[5])))
			_spawn_floating_text(str(ev[4]), world_pos, color, style)
		elif kind == "hit_impact":
			var dir_x: float = float(ev[4])
			var heavy: bool = int(ev[5]) != 0
			_spawn_sparks(world_pos, color, dir_x, 12 if heavy else 6, heavy)
		elif kind == "shield_block_hit":
			var dir_x: float = float(ev[4])
			var heavy: bool = int(ev[5]) != 0
			_spawn_sparks(world_pos, Color(0.55, 0.96, 1.0, 1.0), dir_x, 14 if heavy else 7, heavy)
			var ring: VfxItem = VfxItem.new()
			ring.kind = "aoe_ring"
			ring.pos = world_pos
			ring.color = Color(0.45, 0.95, 1.0, 1.0)
			ring.param_a = 38.0 if heavy else 22.0
			ring.duration = 0.24 if heavy else 0.16
			_vfx_items.append(ring)
		elif kind == "afterimage":
			var ghost: VfxItem = VfxItem.new()
			ghost.kind = "afterimage"
			ghost.pos = world_pos
			ghost.color = color
			ghost.dir_x = float(ev[4])
			ghost.duration = maxf(0.12, float(ev[5]))
			ghost.is_heavy = ev.size() >= 7 and int(ev[6]) != 0 # crouched flag
			_vfx_items.append(ghost)
		elif kind == "tether":
			var beam: VfxItem = VfxItem.new()
			beam.kind = "tether"
			beam.pos = world_pos
			beam.pos_end = Vector2(float(ev[4]), float(ev[5]))
			beam.color = color
			beam.duration = 0.26
			_vfx_items.append(beam)
		elif kind == "dot_tick":
			var is_heal_tick: bool = float(ev[5]) > 0.5
			for i: int in range(4):
				var sp: SparkParticle = SparkParticle.new()
				sp.pos = world_pos + Vector2(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0))
				sp.vel = Vector2(randf_range(-32.0, 32.0), randf_range(-95.0, -45.0) if is_heal_tick else randf_range(-55.0, -15.0))
				sp.color = color.lerp(Color.WHITE, 0.25)
				sp.size = 2.4
				sp.duration = randf_range(0.18, 0.28)
				_sparks.append(sp)
		elif kind == "sfx" or kind == "tremor_hit":
			continue
		else:
			var item: VfxItem = VfxItem.new()
			item.kind = kind
			item.pos = world_pos
			item.color = color
			item.param_a = float(ev[4])
			item.param_b = float(ev[5])
			if kind == "melee_arc":
				item.dir_x = float(ev[6]) if ev.size() >= 7 else 1.0
				item.is_heavy = ev.size() >= 8 and int(ev[7]) != 0
				item.duration = 0.22 if item.is_heavy else 0.17
			else:
				item.duration = maxf(0.18, item.param_b)
			_vfx_items.append(item)
	queue_redraw()


func _spawn_sparks(origin: Vector2, color: Color, dir_x: float, count: int, is_heavy: bool) -> void:
	var base_angle: float = 0.0 if dir_x >= 0.0 else PI
	for i: int in range(count):
		var sp: SparkParticle = SparkParticle.new()
		sp.pos = origin + Vector2(randf_range(-4.0, 4.0), randf_range(-6.0, 6.0))
		var spread: float = randf_range(-1.15, 1.15)
		var spd: float = randf_range(110.0, 260.0) if is_heavy else randf_range(75.0, 170.0)
		sp.vel = Vector2.RIGHT.rotated(base_angle + spread) * spd + Vector2(0.0, randf_range(-55.0, -15.0))
		sp.color = color.lerp(Color.WHITE, randf_range(0.15, 0.55))
		sp.size = randf_range(2.4, 4.4) if is_heavy else randf_range(1.8, 3.0)
		sp.duration = randf_range(0.16, 0.30) if is_heavy else randf_range(0.12, 0.22)
		_sparks.append(sp)


func _spawn_floating_text(text: String, world_pos: Vector2, color: Color, style: int) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.modulate = color
	lbl.material = LightTextureCache.get_unshaded_material()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.custom_minimum_size = Vector2(110.0, 24.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.pivot_offset = Vector2(55.0, 12.0)

	var font_sz: int = 13
	var rise_px: float = 26.0
	var life_sec: float = 0.72
	var start_scale: float = 1.0
	var pop_scale: float = 1.0

	match style:
		CombatZoneRuntime.TEXT_STYLE_HEAVY:
			font_sz = 17
			rise_px = 36.0
			life_sec = 0.88
			start_scale = 0.65
			pop_scale = 1.32
		CombatZoneRuntime.TEXT_STYLE_BLOCK:
			font_sz = 15
			rise_px = 32.0
			life_sec = 0.80
			start_scale = 0.72
			pop_scale = 1.24
		CombatZoneRuntime.TEXT_STYLE_HEAL:
			font_sz = 15
			rise_px = 30.0
			life_sec = 0.80
			start_scale = 0.80
			pop_scale = 1.18
		CombatZoneRuntime.TEXT_STYLE_BUMP:
			font_sz = 10
			rise_px = 16.0
			life_sec = 0.52
			start_scale = 0.95
			pop_scale = 1.0
		_:
			font_sz = 13
			rise_px = 26.0
			life_sec = 0.72

	lbl.add_theme_font_size_override(&"font_size", font_sz)
	lbl.add_theme_constant_override(&"outline_size", 3 if style == CombatZoneRuntime.TEXT_STYLE_HEAVY else 2)
	lbl.add_theme_color_override(&"font_outline_color", Color(0.05, 0.06, 0.09, 0.88))
	lbl.position = world_pos + Vector2(-55.0 + randf_range(-8.0, 8.0), -12.0)
	lbl.scale = Vector2(start_scale, start_scale)
	add_child(lbl)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - rise_px, life_sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, life_sec * 0.7).set_delay(life_sec * 0.3)
	if pop_scale > 1.01:
		var scale_tw: Tween = create_tween()
		scale_tw.tween_property(lbl, "scale", Vector2(pop_scale, pop_scale), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		scale_tw.tween_property(lbl, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(lbl.queue_free)


func _process(delta: float) -> void:
	if _vfx_items.is_empty() and _sparks.is_empty() and _dusts.is_empty():
		return

	if not _vfx_items.is_empty():
		var kept: Array[VfxItem] = []
		for item: VfxItem in _vfx_items:
			item.elapsed += delta
			if item.elapsed < item.duration:
				kept.append(item)
		_vfx_items = kept

	if not _sparks.is_empty():
		var kept_sparks: Array[SparkParticle] = []
		for sp: SparkParticle in _sparks:
			sp.elapsed += delta
			if sp.elapsed < sp.duration:
				sp.pos += sp.vel * delta
				sp.vel.y += 420.0 * delta
				sp.vel.x *= maxf(0.0, 1.0 - 4.5 * delta)
				kept_sparks.append(sp)
		_sparks = kept_sparks

	if not _dusts.is_empty():
		var kept_dust: Array[DustParticle] = []
		for d: DustParticle in _dusts:
			d.elapsed += delta
			if d.elapsed < d.duration:
				d.pos += d.vel * delta
				d.vel.x *= maxf(0.0, 1.0 - 6.0 * delta)
				d.vel.y = move_toward(d.vel.y, 12.0, 110.0 * delta)
				kept_dust.append(d)
		_dusts = kept_dust

	queue_redraw()


func _draw() -> void:
	if _disabled:
		return

	for item: VfxItem in _vfx_items:
		var t: float = clampf(item.elapsed / maxf(0.01, item.duration), 0.0, 1.0)
		var alpha: float = 1.0 - t
		var col: Color = Color(item.color.r, item.color.g, item.color.b, alpha * 0.8)

		if item.kind == "melee_arc":
			# Glowing crescent smear arc oriented toward dir_x.
			var radius: float = maxf(item.param_a * 0.52, 24.0)
			var pivot: Vector2 = item.pos - Vector2(item.dir_x * radius * 0.55, 0.0)
			var base_ang: float = 0.0 if item.dir_x >= 0.0 else PI
			var sweep: float = 1.15 if item.is_heavy else 0.92
			var start_ang: float = base_ang - sweep * 0.55
			var end_ang: float = base_ang + sweep * 0.55
			var outer_w: float = (11.0 if item.is_heavy else 7.5) * (1.0 - 0.35 * t)
			draw_arc(pivot, radius, start_ang, end_ang, 18, Color(item.color.r, item.color.g, item.color.b, alpha * 0.42), outer_w * 1.45)
			draw_arc(pivot, radius + 2.0, start_ang, end_ang, 18, col, outer_w)
			draw_arc(pivot, radius + 4.0, start_ang + 0.08, end_ang - 0.08, 16, Color(1.0, 1.0, 1.0, alpha * 0.9), maxf(1.8, outer_w * 0.36))
		elif item.kind == "aoe_ring":
			var r: float = item.param_a * (0.38 + 0.62 * t)
			draw_circle(item.pos, r, Color(item.color.r, item.color.g, item.color.b, alpha * 0.22))
			draw_arc(item.pos, r, 0.0, TAU, 36, Color(item.color.r, item.color.g, item.color.b, alpha * 0.95), 3.4 * (1.0 - 0.3 * t))
			draw_arc(item.pos, r * 0.85, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, alpha * 0.45), 1.5)
		elif item.kind == "blink_flash":
			var r: float = item.param_a * (1.0 - 0.35 * t)
			draw_circle(item.pos, r, Color(item.color.r, item.color.g, item.color.b, alpha * 0.55))
			draw_arc(item.pos, r * 1.25, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, alpha * 0.85), 2.0)
		elif item.kind == "block_start":
			var bx: float = item.pos.x
			var by: float = item.pos.y
			draw_rect(Rect2(Vector2(bx - 4.0, by - 22.0), Vector2(8.0, 44.0)), col, true)
			draw_arc(Vector2(bx, by), 22.0 + 10.0 * t, -0.8 if item.param_a >= 0.0 else PI - 0.8, 0.8 if item.param_a >= 0.0 else PI + 0.8, 12, Color(0.75, 0.98, 1.0, alpha), 2.5)
		elif item.kind == "afterimage":
			var h: float = 28.0 if item.is_heavy else 48.0
			var rect: Rect2 = Rect2(item.pos + Vector2(-12.0, -h), Vector2(24.0, h))
			draw_rect(rect, Color(item.color.r, item.color.g, item.color.b, alpha * 0.45), true)
			draw_rect(rect, Color(1.0, 1.0, 1.0, alpha * 0.35), false, 1.2)
		elif item.kind == "tether":
			draw_line(item.pos, item.pos_end, Color(item.color.r, item.color.g, item.color.b, alpha * 0.55), 5.5)
			draw_line(item.pos, item.pos_end, Color(1.0, 1.0, 1.0, alpha * 0.9), 2.0)
			var mid_orb: Vector2 = item.pos.lerp(item.pos_end, clampf(t * 1.4, 0.0, 1.0))
			draw_circle(mid_orb, 4.5 * alpha, Color(1.0, 1.0, 1.0, alpha))

	for sp: SparkParticle in _sparks:
		var st: float = clampf(sp.elapsed / maxf(0.01, sp.duration), 0.0, 1.0)
		var sa: float = 1.0 - st
		var tail: Vector2 = sp.pos - sp.vel.normalized() * (sp.size * 2.4)
		draw_line(tail, sp.pos, Color(sp.color.r, sp.color.g, sp.color.b, sa), sp.size * 0.85)
		draw_circle(sp.pos, sp.size * 0.65 * sa, Color(1.0, 1.0, 1.0, sa))

	for d: DustParticle in _dusts:
		var dt: float = clampf(d.elapsed / maxf(0.01, d.duration), 0.0, 1.0)
		var da: float = (1.0 - dt) * d.color.a
		draw_rect(Rect2(d.pos - Vector2(d.size * 0.5, d.size * 0.5), Vector2(d.size, d.size)), Color(d.color.r, d.color.g, d.color.b, da), true)

	# Subtle client-only mouse-aim reticle (shown for Wizard / directional aiming).
	if show_aim_reticle:
		var r: float = 7.0
		draw_arc(aim_reticle_pos, r, 0.0, TAU, 20, aim_reticle_color, 1.4)
		draw_line(aim_reticle_pos + Vector2(-11.0, 0.0), aim_reticle_pos + Vector2(-4.0, 0.0), aim_reticle_color, 1.2)
		draw_line(aim_reticle_pos + Vector2(4.0, 0.0), aim_reticle_pos + Vector2(11.0, 0.0), aim_reticle_color, 1.2)
		draw_line(aim_reticle_pos + Vector2(0.0, -11.0), aim_reticle_pos + Vector2(0.0, -4.0), aim_reticle_color, 1.2)
		draw_line(aim_reticle_pos + Vector2(0.0, 4.0), aim_reticle_pos + Vector2(0.0, 11.0), aim_reticle_color, 1.2)
