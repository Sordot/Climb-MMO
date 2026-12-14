class_name CombatVfxLayer
extends Node2D
## Client-only greybox combat feedback layer (melee arcs, AoE rings, Blink flashes,
## Shield Block flashes, and floating damage/block/dodge/stagger/evade numbers).

class VfxItem extends RefCounted:
	var kind: String = ""
	var pos: Vector2 = Vector2.ZERO
	var color: Color = Color.WHITE
	var param_a: float = 0.0
	var param_b: float = 0.0
	var elapsed: float = 0.0
	var duration: float = 0.22

var _vfx_items: Array[VfxItem] = []


func _ready() -> void:
	z_index = 20


func push_events(events: Array) -> void:
	for ev_val: Variant in events:
		var ev: Array = ev_val as Array
		if ev.size() < 6:
			continue
		var kind: String = str(ev[0])
		var world_pos: Vector2 = Vector2(float(ev[1]), float(ev[2]))
		var color: Color = Color.hex(int(ev[3]))
		if kind == "text":
			_spawn_floating_text(str(ev[4]), world_pos, color)
		else:
			var item: VfxItem = VfxItem.new()
			item.kind = kind
			item.pos = world_pos
			item.color = color
			item.param_a = float(ev[4])
			item.param_b = float(ev[5])
			item.duration = 0.20 if kind == "melee_arc" else maxf(0.18, item.param_b)
			_vfx_items.append(item)


func _spawn_floating_text(text: String, world_pos: Vector2, color: Color) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.modulate = color
	lbl.add_theme_font_size_override(&"font_size", 13)
	lbl.position = world_pos + Vector2(-40.0 + randf_range(-6.0, 6.0), -10.0)
	lbl.custom_minimum_size = Vector2(80.0, 20.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(lbl)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 26.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_delay(0.2)
	tw.chain().tween_callback(lbl.queue_free)


func _process(delta: float) -> void:
	if _vfx_items.is_empty():
		return
	var kept: Array[VfxItem] = []
	for item: VfxItem in _vfx_items:
		item.elapsed += delta
		if item.elapsed < item.duration:
			kept.append(item)
	_vfx_items = kept
	queue_redraw()


func _draw() -> void:
	for item: VfxItem in _vfx_items:
		var t: float = clampf(item.elapsed / maxf(0.01, item.duration), 0.0, 1.0)
		var alpha: float = 1.0 - t
		var col: Color = Color(item.color.r, item.color.g, item.color.b, alpha * 0.75)

		if item.kind == "melee_arc":
			var sz: Vector2 = Vector2(item.param_a, item.param_b)
			draw_rect(Rect2(item.pos - sz * 0.5, sz), col, true)
			draw_rect(Rect2(item.pos - sz * 0.5, sz), Color(1.0, 1.0, 1.0, alpha), false, 1.5)
		elif item.kind == "aoe_ring":
			var r: float = item.param_a * (0.45 + 0.55 * t)
			draw_circle(item.pos, r, Color(item.color.r, item.color.g, item.color.b, alpha * 0.25))
			draw_arc(item.pos, r, 0.0, TAU, 32, Color(item.color.r, item.color.g, item.color.b, alpha), 3.0)
		elif item.kind == "blink_flash":
			var r: float = item.param_a * (1.0 - 0.4 * t)
			draw_circle(item.pos, r, col)
		elif item.kind == "block_start":
			draw_rect(Rect2(item.pos - Vector2(4.0, 20.0), Vector2(8.0, 40.0)), col, true)
