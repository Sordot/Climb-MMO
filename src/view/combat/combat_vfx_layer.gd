class_name CombatVfxLayer
extends Node2D
## Client-only combat kinesthetics & feedback layer (Slice 0.5.5 -> 0.10).
## Renders animated pixel melee slashes, directional hit/metallic block sparks,
## real frame-captured silhouette afterimages, enemy/boss defeat dissolve bursts,
## Monk ally light tethers, AoE rings, subtle aim reticle, and anti-stacking
## multi-lane floating combat text (32 pooled slots, zero Label.new()/queue_free() churn).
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
	var body_tex: Texture2D = null
	var gear_textures: Array[Texture2D] = []
	var layer_textures: Array[Texture2D] = []
	var layer_offsets: Array[Vector2] = []
	var flip_h: bool = false
	var sprite_offset: Vector2 = Vector2(0.0, -24.0)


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


class FloatingTextSlot extends RefCounted:
	var label: Label = null
	var active: bool = false
	var start_pos: Vector2 = Vector2.ZERO
	var anchor_pos: Vector2 = Vector2.ZERO
	var arc_dx: float = 0.0
	var rise_px: float = 26.0
	var elapsed: float = 0.0
	var duration: float = 0.72
	var start_scale: float = 1.0
	var pop_scale: float = 1.0
	var base_color: Color = Color.WHITE


const MAX_VFX_ITEMS: int = 56
const MAX_SPARKS: int = 112
const MAX_DUSTS: int = 72
const FLOATING_TEXT_POOL_SIZE: int = 32
const OVERLAP_RADIUS_X: float = 46.0
const OVERLAP_RADIUS_Y: float = 18.0
const OVERLAP_STEP_Y: float = 17.0
const MAX_OVERLAP_PUSH_Y: float = 68.0

const VFX_SLASH_PATH: String = "res://assets/sprites/vfx/vfx_melee_slash.png"
const VFX_IMPACT_PATH: String = "res://assets/sprites/vfx/vfx_impact_burst.png"
const VFX_SHIELD_PATH: String = "res://assets/sprites/vfx/vfx_shield_flare.png"
const VFX_LEVELUP_PATH: String = "res://assets/sprites/vfx/vfx_levelup_pillar.png"

const SLASH_FRAME_W: float = 64.0
const SLASH_FRAME_H: float = 48.0
const SLASH_FRAME_COUNT: int = 5
const SLASH_PIVOT_U: float = 18.0 / 64.0
const SLASH_PIVOT_V: float = 25.0 / 48.0

static var _vfx_tex_cache: Dictionary = {}


static func _get_vfx_tex(res_path: String) -> Texture2D:
	if _vfx_tex_cache.has(res_path):
		return _vfx_tex_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img: Image = Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_vfx_tex_cache[res_path] = tex
	return tex


var show_aim_reticle: bool = false
var aim_reticle_pos: Vector2 = Vector2.ZERO
var aim_reticle_color: Color = Color(0.55, 0.88, 1.0, 0.72)

var _vfx_items: Array[VfxItem] = []
var _vfx_pool: Array[VfxItem] = []
var _sparks: Array[SparkParticle] = []
var _spark_pool: Array[SparkParticle] = []
var _dusts: Array[DustParticle] = []
var _dust_pool: Array[DustParticle] = []
var _text_pool: Array[FloatingTextSlot] = []
var _active_text_count: int = 0
var _dmg_arc_sign: float = 1.0
var _local_player_pos: Vector2 = Vector2(-99999.0, -99999.0)
var _bot_lightweight: bool = false
var _disabled: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		_disabled = true
		visible = false
		set_process(false)
		return
	z_index = 20
	light_mask = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	material = LightTextureCache.get_unshaded_material()
	_init_floating_text_pool()


func set_bot_lightweight_mode(enabled: bool) -> void:
	_bot_lightweight = enabled


func set_local_player_position(world_pos: Vector2) -> void:
	_local_player_pos = world_pos


func _init_floating_text_pool() -> void:
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	for i: int in range(FLOATING_TEXT_POOL_SIZE):
		var lbl: Label = Label.new()
		lbl.visible = false
		lbl.light_mask = 0
		lbl.material = unshaded
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.custom_minimum_size = Vector2(124.0, 26.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.pivot_offset = Vector2(62.0, 13.0)
		lbl.add_theme_color_override(&"font_outline_color", Color(0.03, 0.04, 0.07, 0.94))
		add_child(lbl)
		var slot: FloatingTextSlot = FloatingTextSlot.new()
		slot.label = lbl
		_text_pool.append(slot)


func _alloc_vfx() -> VfxItem:
	if not _vfx_pool.is_empty():
		var item: VfxItem = _vfx_pool.pop_back() as VfxItem
		item.elapsed = 0.0
		item.pos_end = Vector2.ZERO
		item.param_a = 0.0
		item.param_b = 0.0
		item.dir_x = 1.0
		item.is_heavy = false
		item.body_tex = null
		item.gear_textures.clear()
		item.layer_textures.clear()
		item.layer_offsets.clear()
		item.flip_h = false
		item.sprite_offset = Vector2(0.0, -24.0)
		return item
	return VfxItem.new()


func _alloc_spark() -> SparkParticle:
	if not _spark_pool.is_empty():
		var sp: SparkParticle = _spark_pool.pop_back() as SparkParticle
		sp.elapsed = 0.0
		return sp
	return SparkParticle.new()


func _alloc_dust() -> DustParticle:
	if not _dust_pool.is_empty():
		var d: DustParticle = _dust_pool.pop_back() as DustParticle
		d.elapsed = 0.0
		return d
	return DustParticle.new()


## Spawns crisp 2x2 / 3x3 pixel-square movement dust puffs (client-only, suppressed on --bot and Ghosts).
func spawn_dust_burst(
	feet_pos: Vector2,
	count: int,
	spread_vx: float = 55.0,
	lift_vy: float = 42.0,
	tint: Color = Color(0.76, 0.78, 0.85, 0.82)
) -> void:
	if _disabled or _bot_lightweight or count <= 0:
		return
	var room: int = MAX_DUSTS - _dusts.size()
	if room <= 0:
		return
	var spawn_n: int = mini(count, room)
	for i: int in range(spawn_n):
		var d: DustParticle = _alloc_dust()
		d.pos = feet_pos + Vector2(randf_range(-8.0, 8.0), randf_range(-3.0, 0.0))
		d.vel = Vector2(randf_range(-spread_vx, spread_vx), randf_range(-lift_vy, -10.0))
		d.color = tint
		d.size = 3.0 if (i % 2 == 0 and count >= 5) else 2.0
		d.duration = randf_range(0.18, 0.30)
		_dusts.append(d)
	queue_redraw()


## Spawns directional pooled exhale/mist puffs (e.g., Boar snout steam, Spider fang toxic mist).
## Reuses the zero-churn _dusts/_dust_pool arrays (light_mask = 0, unshaded, skipped on --bot/--headless).
func spawn_directional_puff_burst(
	origin: Vector2,
	dir_x: float,
	count: int,
	speed_min: float = 34.0,
	speed_max: float = 82.0,
	vy_min: float = -28.0,
	vy_max: float = 12.0,
	tint: Color = Color(0.86, 0.88, 0.94, 0.86)
) -> void:
	if _disabled or _bot_lightweight or count <= 0:
		return
	var room: int = MAX_DUSTS - _dusts.size()
	if room <= 0:
		return
	var sign_x: float = 1.0 if dir_x >= 0.0 else -1.0
	var spawn_n: int = mini(count, room)
	for i: int in range(spawn_n):
		var d: DustParticle = _alloc_dust()
		d.pos = origin + Vector2(randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))
		d.vel = Vector2(sign_x * randf_range(speed_min, speed_max), randf_range(vy_min, vy_max))
		d.color = tint
		d.size = 3.0 if (i % 2 == 0) else 2.0
		d.duration = randf_range(0.24, 0.42)
		_dusts.append(d)
	queue_redraw()


## Spawns a real frame-captured silhouette afterimage (Guardrail: exact flip_h & foot-anchor offset, zero rig duplication).
func spawn_silhouette_afterimage(
	feet_pos: Vector2,
	snapshot: Dictionary,
	tint: Color,
	duration: float = 0.22
) -> void:
	if _disabled or _bot_lightweight or snapshot.is_empty():
		return
	if _vfx_items.size() >= MAX_VFX_ITEMS:
		return
	var raw_layers: Array = snapshot.get("layers", []) as Array
	var body_t: Texture2D = snapshot.get("body_tex", null) as Texture2D
	if raw_layers.is_empty() and body_t == null:
		return
	var item: VfxItem = _alloc_vfx()
	item.kind = "silhouette_afterimage"
	item.pos = feet_pos
	item.color = tint
	item.duration = maxf(0.10, duration)
	item.flip_h = bool(snapshot.get("flip_h", false))
	item.sprite_offset = snapshot.get("offset", Vector2(0.0, -24.0)) as Vector2
	if not raw_layers.is_empty():
		for layer_val: Variant in raw_layers:
			if layer_val is Dictionary:
				var ld: Dictionary = layer_val as Dictionary
				var ltex: Texture2D = ld.get("tex", null) as Texture2D
				if ltex != null:
					item.layer_textures.append(ltex)
					item.layer_offsets.append(ld.get("offset", item.sprite_offset) as Vector2)
	elif body_t != null:
		item.layer_textures.append(body_t)
		item.layer_offsets.append(item.sprite_offset)
		var raw_gear: Array = snapshot.get("gear_textures", []) as Array
		for gt_val: Variant in raw_gear:
			if gt_val is Texture2D:
				item.layer_textures.append(gt_val as Texture2D)
				item.layer_offsets.append(item.sprite_offset)
	if item.layer_textures.is_empty():
		_vfx_pool.append(item)
		return
	_vfx_items.append(item)
	queue_redraw()


## Spawns pooled dissolve smoke puffs for normal mobs, or a crimson-violet obsidian shatter burst for Stoneback Matriarch.
func spawn_defeat_burst(feet_pos: Vector2, is_boss: bool, accent_color: Color = Color(0.76, 0.56, 0.94, 1.0)) -> void:
	if _disabled:
		return
	var center: Vector2 = feet_pos + Vector2(0.0, -34.0 if is_boss else -16.0)
	if is_boss:
		# Dramatic crimson-violet obsidian shatter ring + radiating shards + rising embers
		if _vfx_items.size() < MAX_VFX_ITEMS:
			var ring: VfxItem = _alloc_vfx()
			ring.kind = "aoe_ring"
			ring.pos = center
			ring.color = Color(0.95, 0.24, 0.68, 1.0)
			ring.param_a = 128.0
			ring.duration = 0.48
			_vfx_items.append(ring)
		if not _bot_lightweight:
			var room_sp: int = mini(26, MAX_SPARKS - _sparks.size())
			for i: int in range(room_sp):
				var sp: SparkParticle = _alloc_spark()
				var ang: float = (TAU * float(i) / maxf(1.0, float(room_sp))) + randf_range(-0.18, 0.18)
				var spd: float = randf_range(120.0, 310.0)
				sp.pos = center + Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0))
				sp.vel = Vector2.RIGHT.rotated(ang) * spd + Vector2(0.0, randf_range(-120.0, -20.0))
				sp.color = Color(1.0, 0.34, 0.66, 1.0) if (i % 3 == 0) else (Color(0.72, 0.36, 1.0, 1.0) if (i % 3 == 1) else Color(1.0, 0.86, 0.48, 1.0))
				sp.size = randf_range(3.0, 5.2)
				sp.duration = randf_range(0.32, 0.58)
				_sparks.append(sp)
			var room_d: int = mini(16, MAX_DUSTS - _dusts.size())
			for j: int in range(room_d):
				var d: DustParticle = _alloc_dust()
				d.pos = center + Vector2(randf_range(-28.0, 28.0), randf_range(-18.0, 18.0))
				d.vel = Vector2(randf_range(-65.0, 65.0), randf_range(-115.0, -35.0))
				d.color = Color(0.42, 0.22, 0.52, 0.90) if (j % 2 == 0) else Color(0.96, 0.46, 0.72, 0.86)
				d.size = 4.0 if (j % 2 == 0) else 3.0
				d.duration = randf_range(0.34, 0.56)
				_dusts.append(d)
	else:
		if not _bot_lightweight:
			var room_d2: int = mini(9, MAX_DUSTS - _dusts.size())
			for k: int in range(room_d2):
				var d2: DustParticle = _alloc_dust()
				d2.pos = center + Vector2(randf_range(-12.0, 12.0), randf_range(-10.0, 10.0))
				d2.vel = Vector2(randf_range(-42.0, 42.0), randf_range(-78.0, -24.0))
				d2.color = accent_color.lerp(Color(0.86, 0.84, 0.92, 0.85), 0.35)
				d2.size = 3.0 if (k % 2 == 0) else 2.0
				d2.duration = randf_range(0.24, 0.44)
				_dusts.append(d2)
			var room_s2: int = mini(5, MAX_SPARKS - _sparks.size())
			for m: int in range(room_s2):
				var sp2: SparkParticle = _alloc_spark()
				sp2.pos = center + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0))
				sp2.vel = Vector2(randf_range(-75.0, 75.0), randf_range(-110.0, -35.0))
				sp2.color = accent_color.lightened(0.32)
				sp2.size = 2.2
				sp2.duration = randf_range(0.18, 0.30)
				_sparks.append(sp2)
	queue_redraw()


func set_aim_reticle(active: bool, world_pos: Vector2, color: Color = Color(0.55, 0.88, 1.0, 0.72)) -> void:
	if _disabled:
		return
	var active_changed: bool = (show_aim_reticle != active)
	var pos_changed: bool = active and aim_reticle_pos.distance_squared_to(world_pos) > 0.25
	var col_changed: bool = active and aim_reticle_color != color
	if not active_changed and not pos_changed and not col_changed:
		return
	show_aim_reticle = active
	aim_reticle_pos = world_pos
	aim_reticle_color = color
	queue_redraw()


func push_events(events: Array, skip_melee_arc: bool = false) -> void:
	if _disabled or events.is_empty():
		return
	var drew_canvas_vfx: bool = false
	for ev_val: Variant in events:
		var ev: Array = ev_val as Array
		if ev.size() < 6:
			continue
		var kind: String = str(ev[0])
		var world_pos: Vector2 = Vector2(float(ev[1]), float(ev[2]))
		var color: Color = Color.hex(int(ev[3]))

		if kind == "melee_arc":
			if skip_melee_arc:
				continue
			var box_w: float = float(ev[4])
			var d_x: float = float(ev[6]) if ev.size() >= 7 else 1.0
			var hvy: bool = ev.size() >= 8 and int(ev[7]) != 0
			var approx_pivot: Vector2 = world_pos - Vector2(d_x * (box_w * 0.5 + 4.0), 2.0)
			spawn_melee_slash(approx_pivot, box_w, d_x, color, hvy)
			drew_canvas_vfx = true
			continue

		if kind == "text":
			var txt_str: String = str(ev[4])
			var style: int = int(roundf(float(ev[5])))
			_spawn_floating_text(txt_str, world_pos, color, style)
			if txt_str.contains("LEVEL UP") and _vfx_items.size() < MAX_VFX_ITEMS:
				var lv: VfxItem = _alloc_vfx()
				lv.kind = "levelup_pillar"
				lv.pos = world_pos + Vector2(0.0, 22.0)
				lv.color = Color.WHITE
				lv.duration = 0.56
				_vfx_items.append(lv)
				drew_canvas_vfx = true
		elif kind == "hit_impact":
			var dir_x: float = float(ev[4])
			var heavy: bool = int(ev[5]) != 0
			_spawn_sparks(world_pos, color, dir_x, 12 if heavy else 6, heavy)
			if _vfx_items.size() < MAX_VFX_ITEMS:
				var burst: VfxItem = _alloc_vfx()
				burst.kind = "impact_burst"
				burst.pos = world_pos
				burst.color = color
				burst.is_heavy = heavy
				burst.duration = 0.20 if heavy else 0.14
				_vfx_items.append(burst)
			drew_canvas_vfx = true
		elif kind == "shield_block_hit":
			var dir_x: float = float(ev[4])
			var heavy: bool = int(ev[5]) != 0
			# Crisp directional metallic white-gold sparks + cyan guard shards on Knight Shield Block!
			_spawn_sparks(world_pos, Color(0.55, 0.96, 1.0, 1.0), dir_x, 10 if heavy else 5, heavy)
			_spawn_sparks(world_pos, Color(1.0, 0.90, 0.52, 1.0), -dir_x, 12 if heavy else 7, true)
			if _vfx_items.size() < MAX_VFX_ITEMS:
				var flare: VfxItem = _alloc_vfx()
				flare.kind = "shield_flare"
				flare.pos = world_pos
				flare.color = Color(0.75, 0.98, 1.0, 1.0)
				flare.dir_x = dir_x
				flare.is_heavy = heavy
				flare.duration = 0.24 if heavy else 0.17
				_vfx_items.append(flare)
			drew_canvas_vfx = true
		elif kind == "afterimage":
			# Server-sent fallback afterimage (e.g. remote Blink/Vanish); local & mapped rigs prefer silhouette_afterimage.
			if not _bot_lightweight and _vfx_items.size() < MAX_VFX_ITEMS:
				var ghost: VfxItem = _alloc_vfx()
				ghost.kind = "afterimage"
				ghost.pos = world_pos
				ghost.color = color
				ghost.dir_x = float(ev[4])
				ghost.duration = maxf(0.12, float(ev[5]))
				ghost.is_heavy = ev.size() >= 7 and int(ev[6]) != 0
				_vfx_items.append(ghost)
				drew_canvas_vfx = true
		elif kind == "tether":
			if _vfx_items.size() < MAX_VFX_ITEMS:
				var beam: VfxItem = _alloc_vfx()
				beam.kind = "tether"
				beam.pos = world_pos
				beam.pos_end = Vector2(float(ev[4]), float(ev[5]))
				beam.color = color
				beam.duration = 0.26
				_vfx_items.append(beam)
				drew_canvas_vfx = true
		elif kind == "dot_tick":
			if not _bot_lightweight:
				var is_heal_tick: bool = float(ev[5]) > 0.5
				var room: int = mini(4, MAX_SPARKS - _sparks.size())
				for i: int in range(room):
					var sp: SparkParticle = _alloc_spark()
					sp.pos = world_pos + Vector2(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0))
					sp.vel = Vector2(randf_range(-32.0, 32.0), randf_range(-95.0, -45.0) if is_heal_tick else randf_range(-55.0, -15.0))
					sp.color = color.lerp(Color.WHITE, 0.25)
					sp.size = 2.4
					sp.duration = randf_range(0.18, 0.28)
					_sparks.append(sp)
				if room > 0:
					drew_canvas_vfx = true
		elif kind == "sfx" or kind == "tremor_hit":
			continue
		else:
			if _vfx_items.size() < MAX_VFX_ITEMS:
				var item: VfxItem = _alloc_vfx()
				item.kind = kind
				item.pos = world_pos
				item.color = color
				item.param_a = float(ev[4])
				item.param_b = float(ev[5])
				item.duration = maxf(0.18, item.param_b)
				_vfx_items.append(item)
				drew_canvas_vfx = true
	if drew_canvas_vfx:
		queue_redraw()


## Spawns a shoulder-pivot-anchored 5-frame pixel melee crescent scaled by weapon reach/weight,
## plus 4-6 pooled directional blade-tip spark motes curved along the outer sweep path.
func spawn_melee_slash(
	shoulder_pivot: Vector2,
	reach_px: float,
	dir_x: float,
	tint: Color,
	is_heavy: bool
) -> void:
	if _disabled:
		return
	var dir_sign: float = 1.0 if dir_x >= 0.0 else -1.0
	var is_greatsword_heavy: bool = is_heavy or reach_px >= 70.0
	var is_compact: bool = (not is_greatsword_heavy) and reach_px <= 50.0

	var sc: float = 1.0
	var dur: float = 0.18
	if is_greatsword_heavy:
		sc = clampf(reach_px / 54.0, 1.24, 1.44)
		dur = 0.24
	elif is_compact:
		sc = clampf(reach_px / 54.0, 0.80, 0.90)
		dur = 0.14
	else:
		sc = clampf(reach_px / 54.0, 1.00, 1.16)
		dur = 0.18

	var slash_tint: Color = tint
	if is_greatsword_heavy and reach_px >= 72.0:
		# Subtle crimson-gold heavy cleave edge warmth on oversized 2H swings while respecting vivid skill tints.
		slash_tint = tint.lerp(Color(1.0, 0.62, 0.42, 1.0), 0.34)

	if _vfx_items.size() < MAX_VFX_ITEMS:
		var item: VfxItem = _alloc_vfx()
		item.kind = "melee_arc"
		item.pos = shoulder_pivot
		item.color = slash_tint
		item.param_a = sc
		item.param_b = reach_px
		item.dir_x = dir_sign
		item.is_heavy = is_greatsword_heavy
		item.duration = dur
		_vfx_items.append(item)

	# Pooled arc-following blade-tip spark / air-mote particles (zero allocations, skipped on --bot / --headless).
	if not _bot_lightweight:
		var spark_count: int = 6 if is_greatsword_heavy else (4 if is_compact else 5)
		var room: int = MAX_SPARKS - _sparks.size()
		var spawn_n: int = mini(spark_count, room)
		var rx: float = 41.0 * sc
		var ry: float = 21.5 * sc
		var spark_tint: Color = Color(1.0, 0.72, 0.46, 1.0) if (is_greatsword_heavy and reach_px >= 72.0) else slash_tint.lerp(Color.WHITE, 0.42)
		for i: int in range(spawn_n):
			var frac: float = float(i) / maxf(1.0, float(spawn_n - 1)) if spawn_n > 1 else 0.5
			var ang: float = lerpf(-1.12, 0.82, frac) + randf_range(-0.10, 0.10)
			var local_pt: Vector2 = Vector2(cos(ang) * rx * dir_sign, sin(ang) * ry)
			# Downward-sweep tangent velocity + slight outward peel off the outer cutting edge
			var tangent: Vector2 = Vector2(-sin(ang) * dir_sign, cos(ang)).normalized()
			var outward: Vector2 = Vector2(cos(ang) * dir_sign, sin(ang) * 0.55).normalized()
			var spd: float = randf_range(95.0, 175.0) if is_greatsword_heavy else randf_range(68.0, 130.0)
			var sp: SparkParticle = _alloc_spark()
			sp.pos = shoulder_pivot + local_pt + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
			sp.vel = (tangent * 0.74 + outward * 0.26) * spd
			sp.color = spark_tint.lerp(Color.WHITE, randf_range(0.15, 0.55))
			sp.size = randf_range(2.0, 3.2) if is_greatsword_heavy else randf_range(1.5, 2.3)
			sp.duration = randf_range(0.14, 0.24) if is_greatsword_heavy else randf_range(0.11, 0.18)
			_sparks.append(sp)
	queue_redraw()


func _spawn_sparks(origin: Vector2, color: Color, dir_x: float, count: int, is_heavy: bool) -> void:
	if _bot_lightweight:
		return
	var room: int = MAX_SPARKS - _sparks.size()
	if room <= 0:
		return
	var spawn_n: int = mini(count, room)
	var base_angle: float = 0.0 if dir_x >= 0.0 else PI
	for i: int in range(spawn_n):
		var sp: SparkParticle = _alloc_spark()
		sp.pos = origin + Vector2(randf_range(-4.0, 4.0), randf_range(-6.0, 6.0))
		var spread: float = randf_range(-1.15, 1.15)
		var spd: float = randf_range(110.0, 260.0) if is_heavy else randf_range(75.0, 170.0)
		sp.vel = Vector2.RIGHT.rotated(base_angle + spread) * spd + Vector2(0.0, randf_range(-55.0, -15.0))
		sp.color = color.lerp(Color.WHITE, randf_range(0.15, 0.55))
		sp.size = randf_range(2.4, 4.4) if is_heavy else randf_range(1.8, 3.0)
		sp.duration = randf_range(0.16, 0.30) if is_heavy else randf_range(0.12, 0.22)
		_sparks.append(sp)


func _spawn_floating_text(text: String, world_pos: Vector2, color: Color, style: int) -> void:
	if _text_pool.is_empty():
		return
	var chosen: FloatingTextSlot = null
	var oldest: FloatingTextSlot = _text_pool[0]
	for slot: FloatingTextSlot in _text_pool:
		if not slot.active:
			chosen = slot
			break
		if slot.elapsed > oldest.elapsed:
			oldest = slot
	if chosen == null:
		chosen = oldest
	else:
		_active_text_count += 1

	var upper: String = text.to_upper()
	var is_xp: bool = upper.contains("XP") or upper.contains("LEVEL UP")
	var is_callout: bool = (
		is_xp
		or style == CombatZoneRuntime.TEXT_STYLE_BLOCK
		or style == CombatZoneRuntime.TEXT_STYLE_INFO
		or upper.contains("BLOCK")
		or upper.contains("STAGGER")
		or upper.contains("EVADE")
		or upper.contains("TAUNT")
		or upper.contains("ROOT")
		or upper.contains("VANISH")
		or upper.contains("IMMUNE")
	)
	var is_heal: bool = (style == CombatZoneRuntime.TEXT_STYLE_HEAL) or (text.begins_with("+") and not is_xp)
	var near_local: bool = world_pos.distance_squared_to(_local_player_pos + Vector2(0.0, -24.0)) <= 2200.0
	var is_incoming_dmg: bool = (not is_callout and not is_heal) and (style == CombatZoneRuntime.TEXT_STYLE_BUMP or (near_local and text.begins_with("-")))

	var font_sz: int = 13
	var rise_px: float = 28.0
	var life_sec: float = 0.74
	var start_scale: float = 1.0
	var pop_scale: float = 1.0
	var lane_offset: Vector2 = Vector2.ZERO
	var arc_dx: float = 0.0
	var final_color: Color = color

	if is_callout:
		# Centered clean vertical feed for status & progression callouts
		font_sz = 15 if (style == CombatZoneRuntime.TEXT_STYLE_BLOCK or upper.contains("LEVEL UP")) else 12
		rise_px = 38.0 if upper.contains("LEVEL UP") else 32.0
		life_sec = 0.96 if (is_xp or upper.contains("LEVEL UP")) else 0.84
		start_scale = 0.74
		pop_scale = 1.28 if (style == CombatZoneRuntime.TEXT_STYLE_BLOCK or upper.contains("LEVEL UP")) else 1.14
		lane_offset = Vector2(0.0, -20.0)
		if upper.contains("BLOCK"):
			final_color = Color(0.54, 0.86, 1.0, 1.0)
		elif upper.contains("STAGGER"):
			final_color = Color(1.0, 0.78, 0.24, 1.0)
		elif upper.contains("EVADE"):
			final_color = Color(0.76, 0.82, 0.92, 1.0)
		elif is_xp:
			final_color = Color(1.0, 0.88, 0.36, 1.0)
	elif is_heal:
		# Right-side emerald heal lane
		font_sz = 14
		rise_px = 32.0
		life_sec = 0.82
		start_scale = 0.82
		pop_scale = 1.18
		lane_offset = Vector2(24.0 + randf_range(-4.0, 6.0), -14.0)
		arc_dx = 6.0
		final_color = Color(0.38, 0.94, 0.60, 1.0)
	elif is_incoming_dmg:
		# Left-side incoming damage lane (keeps self-damage distinct from heals & outgoing hits)
		font_sz = 11 if style == CombatZoneRuntime.TEXT_STYLE_BUMP else 14
		rise_px = 20.0 if style == CombatZoneRuntime.TEXT_STYLE_BUMP else 30.0
		life_sec = 0.56 if style == CombatZoneRuntime.TEXT_STYLE_BUMP else 0.76
		start_scale = 0.88
		pop_scale = 1.08
		lane_offset = Vector2(-26.0 + randf_range(-6.0, 4.0), -12.0)
		arc_dx = -10.0
	elif style == CombatZoneRuntime.TEXT_STYLE_HEAVY:
		# Bold crit / heavy hit with punchy pop-scale and alternating angled arc
		font_sz = 18
		rise_px = 40.0
		life_sec = 0.92
		start_scale = 0.60
		pop_scale = 1.38
		_dmg_arc_sign = -_dmg_arc_sign
		lane_offset = Vector2(_dmg_arc_sign * randf_range(8.0, 16.0), -16.0)
		arc_dx = _dmg_arc_sign * randf_range(16.0, 26.0)
		if final_color.r > 0.85 and final_color.g > 0.75:
			final_color = Color(1.0, 0.84, 0.24, 1.0)
	else:
		# Crisp standard outgoing damage with subtle alternating arc
		font_sz = 13
		rise_px = 26.0
		life_sec = 0.72
		start_scale = 0.88
		pop_scale = 1.08
		_dmg_arc_sign = -_dmg_arc_sign
		lane_offset = Vector2(_dmg_arc_sign * randf_range(5.0, 12.0), -10.0)
		arc_dx = _dmg_arc_sign * randf_range(10.0, 18.0)

	# Active overlap avoidance (capped upward push so rapid multi-hits never float off-screen).
	var candidate_anchor: Vector2 = world_pos + lane_offset
	var pushed_y: float = 0.0
	for _pass: int in range(4):
		var collided: bool = false
		for other: FloatingTextSlot in _text_pool:
			if not other.active or other == chosen:
				continue
			var other_y: float = other.label.position.y + 13.0
			var other_x: float = other.label.position.x + 62.0
			if absf(candidate_anchor.x - other_x) < OVERLAP_RADIUS_X and absf(candidate_anchor.y - other_y) < OVERLAP_RADIUS_Y:
				collided = true
				break
		if not collided or pushed_y >= MAX_OVERLAP_PUSH_Y:
			break
		var step: float = minf(OVERLAP_STEP_Y, MAX_OVERLAP_PUSH_Y - pushed_y)
		candidate_anchor.y -= step
		pushed_y += step

	# Guardrail: Explicitly reset every visual field on reused pool slots.
	chosen.active = true
	chosen.elapsed = 0.0
	chosen.duration = life_sec
	chosen.rise_px = rise_px
	chosen.arc_dx = arc_dx
	chosen.start_scale = start_scale
	chosen.pop_scale = pop_scale
	chosen.base_color = final_color
	chosen.anchor_pos = candidate_anchor
	chosen.start_pos = candidate_anchor - Vector2(62.0, 13.0)

	var lbl: Label = chosen.label
	lbl.text = text
	if style == CombatZoneRuntime.TEXT_STYLE_HEAVY or is_callout:
		UiThemeFactory.apply_bold_font(lbl, font_sz)
	else:
		lbl.remove_theme_font_override(&"font")
		lbl.add_theme_font_size_override(&"font_size", font_sz)
	lbl.add_theme_constant_override(&"outline_size", 3 if (style == CombatZoneRuntime.TEXT_STYLE_HEAVY or is_callout) else 2)
	lbl.position = chosen.start_pos
	lbl.scale = Vector2(start_scale, start_scale)
	lbl.modulate = final_color
	lbl.visible = true


func _process(delta: float) -> void:
	if _active_text_count > 0:
		for slot: FloatingTextSlot in _text_pool:
			if not slot.active:
				continue
			slot.elapsed += delta
			if slot.elapsed >= slot.duration:
				slot.active = false
				slot.label.visible = false
				slot.label.scale = Vector2.ONE
				slot.label.modulate = Color.WHITE
				_active_text_count = maxi(0, _active_text_count - 1)
				continue
			var t: float = clampf(slot.elapsed / slot.duration, 0.0, 1.0)
			var ease_y: float = 1.0 - (1.0 - t) * (1.0 - t)
			slot.label.position.x = slot.start_pos.x + slot.arc_dx * ease_y
			slot.label.position.y = slot.start_pos.y - slot.rise_px * ease_y
			if t > 0.34:
				var fade_t: float = (t - 0.34) / 0.66
				slot.label.modulate = Color(slot.base_color.r, slot.base_color.g, slot.base_color.b, slot.base_color.a * (1.0 - fade_t))
			else:
				slot.label.modulate = slot.base_color
			if slot.pop_scale > 1.01:
				var sc: float = 1.0
				if slot.elapsed < 0.09:
					sc = lerpf(slot.start_scale, slot.pop_scale, slot.elapsed / 0.09)
				elif slot.elapsed < 0.22:
					sc = lerpf(slot.pop_scale, 1.0, (slot.elapsed - 0.09) / 0.13)
				slot.label.scale = Vector2(sc, sc)
			else:
				slot.label.scale = Vector2.ONE

	if _vfx_items.is_empty() and _sparks.is_empty() and _dusts.is_empty():
		return

	# In-place swap-remove (zero per-frame Array allocations).
	var i: int = _vfx_items.size() - 1
	while i >= 0:
		var item: VfxItem = _vfx_items[i]
		item.elapsed += delta
		if item.elapsed >= item.duration:
			var last_idx: int = _vfx_items.size() - 1
			_vfx_items[i] = _vfx_items[last_idx]
			_vfx_items.pop_back()
			if _vfx_pool.size() < MAX_VFX_ITEMS:
				item.body_tex = null
				item.gear_textures.clear()
				_vfx_pool.append(item)
		i -= 1

	var si: int = _sparks.size() - 1
	var drag_sp: float = maxf(0.0, 1.0 - 4.5 * delta)
	while si >= 0:
		var sp: SparkParticle = _sparks[si]
		sp.elapsed += delta
		if sp.elapsed >= sp.duration:
			var last_si: int = _sparks.size() - 1
			_sparks[si] = _sparks[last_si]
			_sparks.pop_back()
			if _spark_pool.size() < MAX_SPARKS:
				_spark_pool.append(sp)
		else:
			sp.pos += sp.vel * delta
			sp.vel.y += 420.0 * delta
			sp.vel.x *= drag_sp
		si -= 1

	var di: int = _dusts.size() - 1
	var drag_d: float = maxf(0.0, 1.0 - 6.0 * delta)
	while di >= 0:
		var d: DustParticle = _dusts[di]
		d.elapsed += delta
		if d.elapsed >= d.duration:
			var last_di: int = _dusts.size() - 1
			_dusts[di] = _dusts[last_di]
			_dusts.pop_back()
			if _dust_pool.size() < MAX_DUSTS:
				_dust_pool.append(d)
		else:
			d.pos += d.vel * delta
			d.vel.x *= drag_d
			d.vel.y = move_toward(d.vel.y, 12.0, 110.0 * delta)
		di -= 1

	queue_redraw()


func _draw() -> void:
	if _disabled:
		return

	for item: VfxItem in _vfx_items:
		var t: float = clampf(item.elapsed / maxf(0.01, item.duration), 0.0, 1.0)
		var alpha: float = 1.0 - t
		var col: Color = Color(item.color.r, item.color.g, item.color.b, alpha * 0.8)

		if item.kind == "melee_arc":
			var slash_tex: Texture2D = _get_vfx_tex(VFX_SLASH_PATH)
			if slash_tex != null:
				var f_idx: int = mini(SLASH_FRAME_COUNT - 1, int(t * float(SLASH_FRAME_COUNT)))
				var src_r: Rect2 = Rect2(float(f_idx) * SLASH_FRAME_W, 0.0, SLASH_FRAME_W, SLASH_FRAME_H)
				var sc: float = maxf(0.75, item.param_a)
				var dw: float = SLASH_FRAME_W * sc
				var dh: float = SLASH_FRAME_H * sc
				var alpha_env: float = 1.0 if t < 0.55 else clampf((1.0 - t) / 0.45, 0.0, 1.0)
				var tint: Color = Color(item.color.r, item.color.g, item.color.b, alpha_env)
				var dst_r: Rect2 = (
					Rect2(item.pos + Vector2(-dw * SLASH_PIVOT_U, -dh * SLASH_PIVOT_V), Vector2(dw, dh))
					if item.dir_x >= 0.0
					else Rect2(item.pos + Vector2(dw * SLASH_PIVOT_U, -dh * SLASH_PIVOT_V), Vector2(-dw, dh))
				)
				# Subtle lingering crimson-gold trail echo 1 frame behind on heavy / 2H cleaves
				if item.is_heavy and f_idx >= 1 and f_idx <= 3:
					var echo_src: Rect2 = Rect2(float(f_idx - 1) * SLASH_FRAME_W, 0.0, SLASH_FRAME_W, SLASH_FRAME_H)
					var echo_tint: Color = Color(
						minf(1.0, item.color.r * 1.10),
						item.color.g * 0.68,
						item.color.b * 0.52,
						alpha_env * 0.38
					)
					var echo_dst: Rect2 = Rect2(dst_r.position + Vector2(item.dir_x * 2.0, 0.0), dst_r.size)
					draw_texture_rect_region(slash_tex, echo_dst, echo_src, echo_tint)
				draw_texture_rect_region(slash_tex, dst_r, src_r, tint)
			else:
				var radius: float = maxf(item.param_b * 0.58, 26.0)
				var base_ang: float = 0.0 if item.dir_x >= 0.0 else PI
				var sweep: float = 1.35 if item.is_heavy else 1.05
				draw_arc(item.pos, radius, base_ang - sweep * 0.55, base_ang + sweep * 0.55, 18, col, 8.0)
		elif item.kind == "impact_burst":
			var imp_tex: Texture2D = _get_vfx_tex(VFX_IMPACT_PATH)
			if imp_tex != null:
				var fi: int = mini(2, int(t * 3.0))
				var s_px: float = 32.0 if item.is_heavy else 24.0
				var tint_i: Color = Color(item.color.r, item.color.g, item.color.b, minf(1.0, alpha * 1.3))
				draw_texture_rect_region(imp_tex, Rect2(item.pos - Vector2(s_px * 0.5, s_px * 0.5), Vector2(s_px, s_px)), Rect2(float(fi * 24), 0.0, 24.0, 24.0), tint_i)
		elif item.kind == "shield_flare" or item.kind == "block_start":
			var sh_tex: Texture2D = _get_vfx_tex(VFX_SHIELD_PATH)
			var fdir: float = item.dir_x if item.kind == "shield_flare" else (1.0 if item.param_a >= 0.0 else -1.0)
			if sh_tex != null:
				var fs: int = mini(2, int(t * 3.0))
				var sc_s: float = 1.25 if item.is_heavy else 1.0
				var sw: float = 28.0 * sc_s
				var sh: float = 44.0 * sc_s
				var tint_s: Color = Color(item.color.r, item.color.g, item.color.b, minf(1.0, alpha * 1.3))
				if fdir >= 0.0:
					draw_texture_rect_region(sh_tex, Rect2(item.pos + Vector2(-sw * 0.35, -sh * 0.5), Vector2(sw, sh)), Rect2(float(fs * 28), 0.0, 28.0, 44.0), tint_s)
				else:
					draw_texture_rect_region(sh_tex, Rect2(item.pos + Vector2(sw * 0.35, -sh * 0.5), Vector2(-sw, sh)), Rect2(float(fs * 28), 0.0, 28.0, 44.0), tint_s)
			else:
				draw_arc(item.pos, 22.0 + 10.0 * t, -0.8 if fdir >= 0.0 else PI - 0.8, 0.8 if fdir >= 0.0 else PI + 0.8, 12, Color(0.75, 0.98, 1.0, alpha), 2.5)
		elif item.kind == "levelup_pillar":
			var lv_tex: Texture2D = _get_vfx_tex(VFX_LEVELUP_PATH)
			if lv_tex != null:
				var fl: int = mini(3, int(t * 4.0))
				draw_texture_rect_region(lv_tex, Rect2(item.pos + Vector2(-20.0, -72.0), Vector2(40.0, 72.0)), Rect2(float(fl * 40), 0.0, 40.0, 72.0), Color(1.0, 1.0, 1.0, minf(1.0, alpha * 1.4)))
		elif item.kind == "aoe_ring":
			var r: float = item.param_a * (0.38 + 0.62 * t)
			draw_circle(item.pos, r, Color(item.color.r, item.color.g, item.color.b, alpha * 0.22))
			draw_arc(item.pos, r, 0.0, TAU, 36, Color(item.color.r, item.color.g, item.color.b, alpha * 0.95), 3.4 * (1.0 - 0.3 * t))
			draw_arc(item.pos, r * 0.85, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, alpha * 0.45), 1.5)
		elif item.kind == "blink_flash":
			var r: float = item.param_a * (1.0 - 0.35 * t)
			draw_circle(item.pos, r, Color(item.color.r, item.color.g, item.color.b, alpha * 0.55))
			draw_arc(item.pos, r * 1.25, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, alpha * 0.85), 2.0)
		elif item.kind == "silhouette_afterimage":
			if not item.layer_textures.is_empty():
				var ghost_col: Color = Color(item.color.r, item.color.g, item.color.b, alpha * item.color.a)
				var cnt: int = mini(item.layer_textures.size(), item.layer_offsets.size())
				for idx: int in range(cnt):
					var ltex: Texture2D = item.layer_textures[idx]
					if ltex != null:
						_draw_silhouette_tex(ltex, item.pos + item.layer_offsets[idx], item.flip_h, ghost_col)
		elif item.kind == "afterimage":
			var h: float = 28.0 if item.is_heavy else 48.0
			var rect: Rect2 = Rect2(item.pos + Vector2(-12.0, -h), Vector2(24.0, h))
			draw_rect(rect, Color(item.color.r, item.color.g, item.color.b, alpha * 0.38), true)
			draw_rect(rect, Color(1.0, 1.0, 1.0, alpha * 0.25), false, 1.0)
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

	if show_aim_reticle:
		var r: float = 7.0
		draw_arc(aim_reticle_pos, r, 0.0, TAU, 20, aim_reticle_color, 1.4)
		draw_line(aim_reticle_pos + Vector2(-11.0, 0.0), aim_reticle_pos + Vector2(-4.0, 0.0), aim_reticle_color, 1.2)
		draw_line(aim_reticle_pos + Vector2(4.0, 0.0), aim_reticle_pos + Vector2(11.0, 0.0), aim_reticle_color, 1.2)
		draw_line(aim_reticle_pos + Vector2(0.0, -11.0), aim_reticle_pos + Vector2(0.0, -4.0), aim_reticle_color, 1.2)
		draw_line(aim_reticle_pos + Vector2(0.0, 4.0), aim_reticle_pos + Vector2(0.0, 11.0), aim_reticle_color, 1.2)


func _draw_silhouette_tex(tex: Texture2D, center: Vector2, flipped: bool, tint: Color) -> void:
	var w: float = float(tex.get_width())
	var h: float = float(tex.get_height())
	if flipped:
		draw_texture_rect(tex, Rect2(center + Vector2(w * 0.5, -h * 0.5), Vector2(-w, h)), false, tint)
	else:
		draw_texture_rect(tex, Rect2(center + Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), false, tint)
