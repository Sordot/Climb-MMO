class_name FishingLineOverlay
extends Node2D
## Pre-allocated client-only Fishing line, bobber, splash-ring, and [E] Reel! callout renderer (Slice 0.22).
## Zero runtime queue_free() churn, zero idle queue_redraw(), strictly unshaded (light_mask = 0).

const BOBBER_TEX_PATH: String = "res://assets/sprites/props/fishing_bobber.png"
const PHASE_NONE: int = 0
const PHASE_WAITING: int = 1
const PHASE_BITE: int = 2

var local_peer_id: int = 0
## Callable returning Vector2 world feet position for a peer_id (bound by ClientWorldController).
var peer_pos_resolver: Callable = Callable()
## Callable returning int facing (+1 / -1) for a peer_id.
var peer_facing_resolver: Callable = Callable()
## Callable returning String race_id for a peer_id (anchors line cleanly to all 5 races' rod tip).
var peer_race_resolver: Callable = Callable()

## peer_id -> Dictionary {phase, bobber_pos, bite_rem, bite_total, anim_t}
var _states: Dictionary = {}
var _bobber_tex: Texture2D = null
var _font: Font = null


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		visible = false
		return
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 6
	_font = ThemeDB.fallback_font
	if ResourceLoader.exists(BOBBER_TEX_PATH):
		_bobber_tex = ResourceLoader.load(BOBBER_TEX_PATH) as Texture2D


func set_peer_fishing(peer_id: int, phase: int, bobber_pos: Vector2, bite_window_sec: float = 1.6) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if phase == PHASE_NONE:
		if _states.has(peer_id):
			_states.erase(peer_id)
			queue_redraw()
		return
	var entry: Dictionary = _states.get(peer_id, {}) as Dictionary
	entry["phase"] = phase
	entry["bobber_pos"] = bobber_pos
	entry["bite_total"] = maxf(0.2, bite_window_sec)
	entry["bite_rem"] = maxf(0.2, bite_window_sec) if phase == PHASE_BITE else 0.0
	if not entry.has("anim_t") or phase == PHASE_BITE:
		entry["anim_t"] = 0.0
	_states[peer_id] = entry
	queue_redraw()


func clear_all() -> void:
	if _states.is_empty():
		return
	_states.clear()
	queue_redraw()


func is_peer_fishing(peer_id: int) -> bool:
	return _states.has(peer_id)


func _process(delta: float) -> void:
	if _states.is_empty():
		return
	for pid_val: Variant in _states.keys():
		var entry: Dictionary = _states[pid_val] as Dictionary
		entry["anim_t"] = float(entry.get("anim_t", 0.0)) + delta
		if int(entry.get("phase", PHASE_NONE)) == PHASE_BITE:
			entry["bite_rem"] = maxf(0.0, float(entry.get("bite_rem", 0.0)) - delta)
	queue_redraw()


func _draw() -> void:
	if _states.is_empty():
		return
	for pid_val: Variant in _states.keys():
		var pid: int = int(pid_val)
		var entry: Dictionary = _states[pid] as Dictionary
		var phase: int = int(entry.get("phase", PHASE_NONE))
		if phase == PHASE_NONE:
			continue
		var base_bobber: Vector2 = entry.get("bobber_pos", Vector2.ZERO) as Vector2
		var anim_t: float = float(entry.get("anim_t", 0.0))
		var angler_pos: Vector2 = base_bobber + Vector2(-28.0, 7.0)
		if peer_pos_resolver.is_valid():
			var resolved_pos: Variant = peer_pos_resolver.call(pid)
			if resolved_pos is Vector2:
				angler_pos = resolved_pos as Vector2

		var dx_pool: float = base_bobber.x - angler_pos.x
		var facing: float = 1.0 if dx_pool >= 0.0 else -1.0
		if absf(dx_pool) < 4.0 and peer_facing_resolver.is_valid():
			facing = float(peer_facing_resolver.call(pid))

		# Anchor fishing line directly to LayeredCharacterRig's animated rod tip pixel (45, 16) -> (+21, -32)
		# adjusted by each race's exact weapon_offset (zero duplicate drawn rod!).
		var race_off: Vector2i = Vector2i.ZERO
		if peer_race_resolver.is_valid():
			var rid_val: Variant = peer_race_resolver.call(pid)
			if rid_val is String:
				var rcfg: RaceConfig = RaceRegistry.get_race(str(rid_val))
				if rcfg != null:
					race_off = rcfg.get_slot_offset("weapon")
		var tip_bob_y: float = sin(anim_t * 7.1) * 1.0
		var rod_tip: Vector2 = angler_pos + Vector2(facing * (21.0 + float(race_off.x)), -32.0 + float(race_off.y) + tip_bob_y)
		if phase == PHASE_BITE:
			rod_tip.y += sin(anim_t * 36.0) * 2.4

		# Bobber vertical float / vigorous bite plunge
		var bob_dy: float = sin(anim_t * 3.8) * 1.3
		if phase == PHASE_BITE:
			bob_dy = 3.0 + sin(anim_t * 34.0) * 2.2
		var bob_pos: Vector2 = base_bobber + Vector2(0.0, bob_dy)

		# Fishing line (subtle sag while waiting, taut white-gold line on BITE!)
		var line_col: Color = Color(1.0, 0.94, 0.62, 0.92) if phase == PHASE_BITE else Color(0.76, 0.88, 0.96, 0.72)
		var sag: float = 2.0 if phase == PHASE_BITE else 7.5
		var mid_pt: Vector2 = (rod_tip + bob_pos) * 0.5 + Vector2(0.0, sag)
		draw_line(rod_tip, mid_pt, line_col, 1.0, false)
		draw_line(mid_pt, bob_pos + Vector2(0.0, -4.0), line_col, 1.0, false)

		# Ripple ring(s) around bobber
		if phase == PHASE_WAITING:
			var r_phase: float = fmod(anim_t * 0.75, 1.0)
			var rx: float = 4.0 + r_phase * 9.0
			var ra: float = (1.0 - r_phase) * 0.42
			draw_arc(base_bobber + Vector2(0.0, 2.0), rx, 0.0, TAU, 16, Color(0.66, 0.92, 1.0, ra), 1.0, false)
		elif phase == PHASE_BITE:
			for ring_i: int in range(2):
				var rp: float = fmod(anim_t * 2.4 + float(ring_i) * 0.5, 1.0)
				var rr: float = 5.0 + rp * 18.0
				var ralpha: float = (1.0 - rp) * 0.92
				draw_arc(base_bobber + Vector2(0.0, 1.0), rr, 0.0, TAU, 20, Color(0.82, 0.98, 1.0, ralpha), 1.5, false)
			# Crisp water splash droplets popping upward!
			for d_i: int in range(4):
				var ang: float = -PI * 0.25 - float(d_i) * (PI * 0.16)
				var dp: float = fmod(anim_t * 3.5 + float(d_i) * 0.23, 1.0)
				var drop_p: Vector2 = base_bobber + Vector2(cos(ang) * dp * 14.0, sin(ang) * dp * 16.0 + dp * dp * 10.0)
				draw_rect(Rect2(drop_p - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), Color(0.86, 0.98, 1.0, 1.0 - dp))

		# Bobber sprite
		if _bobber_tex != null:
			draw_texture(_bobber_tex, bob_pos - Vector2(6.0, 6.0), Color.WHITE)
		else:
			draw_circle(bob_pos, 3.5, Color(0.95, 0.28, 0.24, 1.0))

		# Local player urgent [E] REEL! prompt + countdown bar on BITE
		if phase == PHASE_BITE and pid == local_peer_id and _font != null:
			var pulse: float = 0.88 + 0.12 * sin(anim_t * 22.0)
			var rem: float = float(entry.get("bite_rem", 0.0))
			var tot: float = maxf(0.2, float(entry.get("bite_total", 1.6)))
			var ratio: float = clampf(rem / tot, 0.0, 1.0)
			var badge_y: float = base_bobber.y - 26.0 - sin(anim_t * 16.0) * 1.5
			var pill_w: float = 54.0
			var pill_h: float = 15.0
			var pill_rect: Rect2 = Rect2(base_bobber.x - pill_w * 0.5, badge_y - pill_h, pill_w, pill_h)
			draw_rect(pill_rect, Color(0.06, 0.10, 0.15, 0.92), true)
			draw_rect(pill_rect, Color(1.0, 0.84, 0.28, pulse), false, 1.0)
			draw_string(
				_font,
				Vector2(pill_rect.position.x + 5.0, pill_rect.position.y + 11.0),
				"[E] REEL!",
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				10,
				Color(1.0, 0.95, 0.62, 1.0)
			)
			# Countdown bar flush below pill
			var bar_rect: Rect2 = Rect2(pill_rect.position.x, pill_rect.end.y + 1.0, pill_w, 3.0)
			draw_rect(bar_rect, Color(0.08, 0.10, 0.14, 0.90), true)
			var fill_col: Color = Color(0.32, 0.96, 0.72, 1.0) if ratio > 0.35 else Color(1.0, 0.42, 0.28, 1.0)
			draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y)), fill_col, true)
