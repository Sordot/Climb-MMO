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
	var flip_v: bool = false
	var weapon_type: int = 0
	var combo_step: int = 0
	var is_dual_wield: bool = false
	var sprite_offset: Vector2 = Vector2(0.0, -24.0)
	var follow_visuals: PlayerVisuals = null
	var follow_offset: Vector2 = Vector2.ZERO
	var style_tag: String = ""
	var aim_vec: Vector2 = Vector2.RIGHT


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
const VFX_NUNCHUCK_SPIN_PATH: String = "res://assets/sprites/vfx/vfx_nunchuck_spin.png"
const VFX_DAGGER_STAB_PATH: String = "res://assets/sprites/vfx/vfx_dagger_stab.png"
const VFX_DAGGER_CROSS_PATH: String = "res://assets/sprites/vfx/vfx_dagger_cross.png"
const VFX_HEAVY_CHOP_PATH: String = "res://assets/sprites/vfx/vfx_heavy_chop.png"
const VFX_STAFF_THRUST_PATH: String = "res://assets/sprites/vfx/vfx_staff_thrust.png"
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
	# Run strictly AFTER PlayerVisuals & RemotePlayerProxy (priority 0) so tracked swing VFX
	# read the exact final rendered character position & lunge offset on every frame (zero lag).
	process_priority = 50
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
		item.flip_v = false
		item.weapon_type = 0
		item.combo_step = 0
		item.is_dual_wield = false
		item.sprite_offset = Vector2(0.0, -24.0)
		item.follow_visuals = null
		item.follow_offset = Vector2.ZERO
		item.style_tag = ""
		item.aim_vec = Vector2.RIGHT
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
			var sfx_id: String = str(ev[9]) if ev.size() >= 10 else ""
			var wtype_ev: int = int(ev[10]) if ev.size() >= 11 else (int(ItemConfig.WeaponType.NUNCHUCKS) if sfx_id == "nunchuck_swing" else 0)
			var cstep_ev: int = int(ev[11]) if ev.size() >= 12 else 0
			var dw_ev: bool = ev.size() >= 13 and int(ev[12]) != 0
			var approx_pivot: Vector2 = world_pos - Vector2(d_x * (box_w * 0.5 + 4.0), 2.0)
			spawn_melee_slash(approx_pivot, box_w, d_x, color, hvy, wtype_ev, cstep_ev, dw_ev, approx_pivot + Vector2(0.0, 24.0))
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
			var wtype_hit: int = int(ev[10]) if ev.size() >= 11 else 0
			var is_2h_heavy_hit: bool = heavy or wtype_hit == int(ItemConfig.WeaponType.GREATSWORD_2H) or wtype_hit == int(ItemConfig.WeaponType.STAFF_2H)
			var is_dagger_hit: bool = wtype_hit == int(ItemConfig.WeaponType.DAGGER) and not heavy
			if is_dagger_hit:
				_spawn_needle_sparks(world_pos, Color(0.84, 0.94, 1.0, 1.0), dir_x, 5)
			else:
				_spawn_sparks(world_pos, color, dir_x, 14 if is_2h_heavy_hit else 6, is_2h_heavy_hit)
			if _vfx_items.size() < MAX_VFX_ITEMS:
				var burst: VfxItem = _alloc_vfx()
				burst.kind = "impact_burst"
				burst.pos = world_pos
				burst.color = color
				burst.is_heavy = is_2h_heavy_hit
				burst.duration = 0.21 if is_2h_heavy_hit else 0.14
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
		elif kind == "sfx" or kind == "tremor_hit" or kind == "proj_launch" or kind == "proj_impact":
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
				item.style_tag = str(ev[8]) if ev.size() >= 9 else ""
				_vfx_items.append(item)
				_spawn_signature_cast_particles(item.style_tag, world_pos, color, item.param_a)
				drew_canvas_vfx = true
	if drew_canvas_vfx:
		queue_redraw()


## Spawns pooled extra motes/dust for signature non-projectile class casts (Frost Nova, Shout, Chi, Vanish, Traps).
func _spawn_signature_cast_particles(style_tag: String, center: Vector2, tint: Color, radius: float) -> void:
	if _disabled or _bot_lightweight or style_tag.is_empty():
		return
	if style_tag == "frost_nova":
		var n_ice: int = mini(10, MAX_SPARKS - _sparks.size())
		for i: int in range(n_ice):
			var ang: float = (TAU * float(i) / maxf(1.0, float(n_ice))) + randf_range(-0.12, 0.12)
			var sp: SparkParticle = _alloc_spark()
			sp.pos = center + Vector2.RIGHT.rotated(ang) * randf_range(12.0, 26.0)
			sp.vel = Vector2.RIGHT.rotated(ang) * randf_range(110.0, 210.0)
			sp.color = Color(0.78, 0.96, 1.0, 1.0) if (i % 2 == 0) else Color(0.45, 0.88, 1.0, 1.0)
			sp.size = randf_range(2.2, 3.4)
			sp.duration = randf_range(0.18, 0.30)
			_sparks.append(sp)
	elif style_tag == "shout_wave":
		spawn_dust_burst(center + Vector2(0.0, 22.0), 8, 130.0, 44.0, Color(0.95, 0.84, 0.52, 0.85))
		var n_sh: int = mini(8, MAX_SPARKS - _sparks.size())
		for i: int in range(n_sh):
			var ang_s: float = TAU * float(i) / maxf(1.0, float(n_sh))
			var sp_s: SparkParticle = _alloc_spark()
			sp_s.pos = center + Vector2.RIGHT.rotated(ang_s) * 18.0
			sp_s.vel = Vector2.RIGHT.rotated(ang_s) * randf_range(140.0, 230.0)
			sp_s.color = Color(1.0, 0.86, 0.34, 1.0)
			sp_s.size = 2.4
			sp_s.duration = 0.22
			_sparks.append(sp_s)
	elif style_tag == "molten_splash":
		spawn_dust_burst(center, 7, 85.0, 72.0, Color(0.32, 0.24, 0.24, 0.82))
	elif style_tag == "chi_barrier" or style_tag == "chi_mend" or style_tag == "rejuv_burst":
		var n_c: int = mini(7, MAX_SPARKS - _sparks.size())
		for i: int in range(n_c):
			var sp_c: SparkParticle = _alloc_spark()
			sp_c.pos = center + Vector2(randf_range(-16.0, 16.0), randf_range(-10.0, 12.0))
			sp_c.vel = Vector2(randf_range(-34.0, 34.0), randf_range(-115.0, -52.0))
			sp_c.color = tint.lerp(Color.WHITE, 0.38)
			sp_c.size = randf_range(1.8, 2.8)
			sp_c.duration = randf_range(0.24, 0.38)
			_sparks.append(sp_c)
	elif style_tag == "vanish_smoke":
		spawn_dust_burst(center + Vector2(0.0, 6.0), 9, 76.0, 68.0, Color(0.42, 0.30, 0.68, 0.88))
	elif style_tag == "trap_glint":
		var n_t: int = mini(4, MAX_SPARKS - _sparks.size())
		for i: int in range(n_t):
			var sp_t: SparkParticle = _alloc_spark()
			sp_t.pos = center + Vector2(randf_range(-8.0, 8.0), randf_range(-4.0, 2.0))
			sp_t.vel = Vector2(randf_range(-58.0, 58.0), randf_range(-80.0, -32.0))
			sp_t.color = Color(1.0, 0.94, 0.72, 1.0)
			sp_t.size = 2.0
			sp_t.duration = 0.16
			_sparks.append(sp_t)


## Spawns crisp unshaded weapon-tip muzzle flash / bowstring release puff (pool-safe, skipped on --headless).
func spawn_proj_muzzle_flash(
	muzzle_pos: Vector2,
	aim_dir: Vector2,
	visual_kind: int,
	tint: Color,
	follow_visuals: PlayerVisuals = null
) -> void:
	if _disabled:
		return
	var norm_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var anchor_pos: Vector2 = muzzle_pos
	var follow_off: Vector2 = Vector2.ZERO
	if follow_visuals != null and is_instance_valid(follow_visuals):
		var shoulder: Vector2 = follow_visuals.get_rendered_shoulder_pivot()
		var live_muzzle: Vector2 = follow_visuals.get_rendered_muzzle_pivot(1 if norm_dir.x >= 0.0 else -1, norm_dir, visual_kind)
		anchor_pos = live_muzzle
		follow_off = live_muzzle - shoulder

	if _vfx_items.size() < MAX_VFX_ITEMS:
		var item: VfxItem = _alloc_vfx()
		item.kind = "proj_muzzle"
		item.pos = anchor_pos
		item.follow_visuals = follow_visuals
		item.follow_offset = follow_off
		item.color = tint
		item.aim_vec = norm_dir
		item.weapon_type = visual_kind
		item.dir_x = 1.0 if norm_dir.x >= 0.0 else -1.0
		match visual_kind:
			ProjectileBody.VisualKind.ARROW:
				item.param_a = 10.0
				item.duration = 0.11
			ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
				item.param_a = 18.0
				item.duration = 0.16
			ProjectileBody.VisualKind.CURSE_HEX, ProjectileBody.VisualKind.SOUL_SIPHON:
				item.param_a = 14.0
				item.duration = 0.14
			_:
				item.param_a = 12.0
				item.duration = 0.12
		_vfx_items.append(item)

	if not _bot_lightweight:
		if visual_kind == ProjectileBody.VisualKind.ARROW:
			# Crisp bowstring air-release puff.
			var room_d: int = mini(3, MAX_DUSTS - _dusts.size())
			for i: int in range(room_d):
				var d: DustParticle = _alloc_dust()
				d.pos = anchor_pos + Vector2(randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))
				var spread: float = randf_range(-0.55, 0.55)
				d.vel = norm_dir.rotated(spread) * randf_range(42.0, 92.0)
				d.color = Color(0.86, 0.90, 0.95, 0.80)
				d.size = 2.0
				d.duration = randf_range(0.11, 0.18)
				_dusts.append(d)
		else:
			var spark_n: int = 6 if visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL else 3
			var room_s: int = mini(spark_n, MAX_SPARKS - _sparks.size())
			for i: int in range(room_s):
				var sp: SparkParticle = _alloc_spark()
				sp.pos = anchor_pos + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
				var spread_s: float = randf_range(-0.75, 0.75)
				sp.vel = norm_dir.rotated(spread_s) * randf_range(75.0, 165.0)
				sp.color = tint.lerp(Color.WHITE, 0.45)
				sp.size = 2.6 if visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL else 1.9
				sp.duration = randf_range(0.10, 0.17)
				_sparks.append(sp)
	queue_redraw()


## Spawns tailored directional impact bursts for every projectile type on enemy hit or solid-wall impact.
func spawn_proj_impact_burst(
	impact_pos: Vector2,
	vel_dir: Vector2,
	visual_kind: int,
	tint: Color,
	is_wall_hit: bool
) -> void:
	if _disabled:
		return
	var norm_dir: Vector2 = vel_dir.normalized() if vel_dir.length_squared() > 0.001 else Vector2.RIGHT
	var bounce_dir: Vector2 = -norm_dir

	if _vfx_items.size() < MAX_VFX_ITEMS:
		var pop: VfxItem = _alloc_vfx()
		pop.kind = "proj_pop"
		pop.pos = impact_pos
		pop.color = tint
		pop.aim_vec = bounce_dir
		pop.weapon_type = visual_kind
		pop.is_heavy = (visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL or visual_kind == ProjectileBody.VisualKind.SOUL_SIPHON)
		match visual_kind:
			ProjectileBody.VisualKind.ARROW:
				pop.param_a = 11.0
				pop.duration = 0.13
			ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
				pop.param_a = 28.0
				pop.duration = 0.24
			ProjectileBody.VisualKind.CURSE_HEX:
				pop.param_a = 19.0
				pop.duration = 0.19
			ProjectileBody.VisualKind.SOUL_SIPHON:
				pop.param_a = 21.0
				pop.duration = 0.21
			_:
				pop.param_a = 15.0
				pop.duration = 0.15
		_vfx_items.append(pop)

	if not _bot_lightweight:
		if visual_kind == ProjectileBody.VisualKind.ARROW:
			# Directional wood splinters + crisp steel ricochet sparks.
			var n_wood: int = mini(5 if is_wall_hit else 4, MAX_DUSTS - _dusts.size())
			for i: int in range(n_wood):
				var d: DustParticle = _alloc_dust()
				d.pos = impact_pos + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
				d.vel = bounce_dir.rotated(randf_range(-0.95, 0.95)) * randf_range(55.0, 125.0) + Vector2(0.0, -28.0)
				d.color = Color(0.86, 0.68, 0.42, 0.92) if (i % 2 == 0) else Color(0.62, 0.44, 0.25, 0.88)
				d.size = 2.0
				d.duration = randf_range(0.16, 0.26)
				_dusts.append(d)
			var n_sp: int = mini(5 if is_wall_hit else 3, MAX_SPARKS - _sparks.size())
			for j: int in range(n_sp):
				var sp: SparkParticle = _alloc_spark()
				sp.pos = impact_pos
				sp.vel = bounce_dir.rotated(randf_range(-0.85, 0.85)) * randf_range(95.0, 195.0) + Vector2(0.0, -22.0)
				sp.color = Color(1.0, 0.95, 0.80, 1.0)
				sp.size = 1.9
				sp.duration = randf_range(0.10, 0.17)
				_sparks.append(sp)
		elif visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
			var n_emb: int = mini(14, MAX_SPARKS - _sparks.size())
			for i: int in range(n_emb):
				var ang: float = (TAU * float(i) / maxf(1.0, float(n_emb))) + randf_range(-0.22, 0.22)
				var sp_e: SparkParticle = _alloc_spark()
				sp_e.pos = impact_pos + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
				sp_e.vel = Vector2.RIGHT.rotated(ang) * randf_range(115.0, 265.0) + Vector2(0.0, randf_range(-85.0, -15.0))
				sp_e.color = Color(1.0, 0.90, 0.42, 1.0) if (i % 3 == 0) else (Color(1.0, 0.46, 0.14, 1.0) if (i % 3 == 1) else Color(0.92, 0.22, 0.14, 1.0))
				sp_e.size = randf_range(2.4, 4.0)
				sp_e.duration = randf_range(0.20, 0.36)
				_sparks.append(sp_e)
		else:
			var count_s: int = 8 if (visual_kind == ProjectileBody.VisualKind.CURSE_HEX or visual_kind == ProjectileBody.VisualKind.SOUL_SIPHON) else 6
			var room_sp: int = mini(count_s, MAX_SPARKS - _sparks.size())
			for i: int in range(room_sp):
				var sp_m: SparkParticle = _alloc_spark()
				sp_m.pos = impact_pos + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
				var spread_m: float = randf_range(-1.35, 1.35) if is_wall_hit else randf_range(-PI, PI)
				sp_m.vel = bounce_dir.rotated(spread_m) * randf_range(70.0, 175.0) + Vector2(0.0, randf_range(-42.0, 12.0))
				sp_m.color = tint.lerp(Color.WHITE, randf_range(0.18, 0.55))
				sp_m.size = randf_range(1.8, 2.9)
				sp_m.duration = randf_range(0.12, 0.22)
				_sparks.append(sp_m)
	queue_redraw()


## Pool-safe throttled flight trail mote (caps strictly below 85% pool fill so combat impacts never starve).
func spawn_proj_trail_mote(world_pos: Vector2, vel_dir: Vector2, visual_kind: int, tint: Color) -> void:
	if _disabled or _bot_lightweight:
		return
	if visual_kind == ProjectileBody.VisualKind.TINKER_BOMB:
		if _sparks.size() < int(float(MAX_SPARKS) * 0.85):
			var sp_b: SparkParticle = _alloc_spark()
			sp_b.pos = world_pos + Vector2(randf_range(-3.0, 3.0), randf_range(-5.0, 1.0))
			sp_b.vel = -vel_dir * randf_range(12.0, 32.0) + Vector2(randf_range(-26.0, 26.0), randf_range(-62.0, -24.0))
			sp_b.color = Color(1.0, 0.94, 0.48, 1.0) if (randf() < 0.55) else Color(1.0, 0.48, 0.14, 1.0)
			sp_b.size = randf_range(1.6, 2.4)
			sp_b.duration = randf_range(0.11, 0.18)
			_sparks.append(sp_b)
			queue_redraw()
		if _dusts.size() < int(float(MAX_DUSTS) * 0.80) and randf() < 0.45:
			var d_b: DustParticle = _alloc_dust()
			d_b.pos = world_pos + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
			d_b.vel = -vel_dir * 12.0 + Vector2(randf_range(-10.0, 10.0), randf_range(-30.0, -8.0))
			d_b.color = Color(0.28, 0.24, 0.26, 0.58)
			d_b.size = 2.0
			d_b.duration = 0.22
			_dusts.append(d_b)
			queue_redraw()
		return
	if visual_kind == ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
		if _sparks.size() < int(float(MAX_SPARKS) * 0.85):
			var sp: SparkParticle = _alloc_spark()
			sp.pos = world_pos + Vector2(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0))
			sp.vel = -vel_dir * randf_range(18.0, 48.0) + Vector2(randf_range(-18.0, 18.0), randf_range(-58.0, -20.0))
			sp.color = Color(1.0, 0.84, 0.36, 1.0) if (randf() < 0.5) else Color(1.0, 0.42, 0.14, 1.0)
			sp.size = randf_range(1.8, 2.8)
			sp.duration = randf_range(0.14, 0.22)
			_sparks.append(sp)
			queue_redraw()
		if _dusts.size() < int(float(MAX_DUSTS) * 0.80) and randf() < 0.5:
			var d: DustParticle = _alloc_dust()
			d.pos = world_pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
			d.vel = -vel_dir * 16.0 + Vector2(randf_range(-12.0, 12.0), randf_range(-34.0, -10.0))
			d.color = Color(0.32, 0.24, 0.26, 0.62)
			d.size = 2.0
			d.duration = 0.20
			_dusts.append(d)
			queue_redraw()
		return

	if _sparks.size() >= int(float(MAX_SPARKS) * 0.85):
		return
	var mote: SparkParticle = _alloc_spark()
	mote.pos = world_pos + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
	var perp: Vector2 = Vector2(-vel_dir.y, vel_dir.x)
	mote.vel = -vel_dir * randf_range(14.0, 34.0) + perp * randf_range(-24.0, 24.0)
	if visual_kind == ProjectileBody.VisualKind.MYSTIC_SPIRIT_BOLT:
		mote.color = Color(1.0, 0.92, 0.52, 0.92) if (randf() < 0.45) else Color(0.34, 0.96, 0.68, 0.90)
	elif visual_kind == ProjectileBody.VisualKind.SOUL_SIPHON:
		mote.color = Color(0.36, 0.98, 0.78, 0.92)
	elif visual_kind == ProjectileBody.VisualKind.CURSE_HEX:
		mote.color = Color(0.88, 0.34, 1.0, 0.92)
	elif visual_kind == ProjectileBody.VisualKind.ENEMY_VENOM:
		mote.color = Color(0.56, 0.98, 0.28, 0.86)
	else:
		mote.color = tint.lerp(Color.WHITE, 0.32)
	mote.size = 1.9 if visual_kind == ProjectileBody.VisualKind.SOUL_SIPHON else 1.6
	mote.duration = randf_range(0.11, 0.17)
	_sparks.append(mote)
	queue_redraw()


## Pooled molten blast VFX for Shale Blast Bomb detonation (zero PointLight2D, zero allocations).
func spawn_bomb_explosion(center: Vector2, radius: float, tint: Color = Color(1.0, 0.55, 0.16, 1.0)) -> void:
	if _disabled:
		return
	if _vfx_items.size() < MAX_VFX_ITEMS:
		var ring: VfxItem = _alloc_vfx()
		ring.kind = "aoe_ring"
		ring.style_tag = "molten_splash"
		ring.pos = center
		ring.color = tint
		ring.duration = 0.34
		ring.param_a = maxf(32.0, radius)
		ring.is_heavy = true
		_vfx_items.append(ring)
	if not _bot_lightweight:
		var spark_room: int = mini(14, MAX_SPARKS - _sparks.size())
		for i: int in range(spark_room):
			var sp: SparkParticle = _alloc_spark()
			var ang: float = (TAU * float(i) / float(maxi(1, spark_room))) + randf_range(-0.22, 0.22)
			sp.pos = center + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
			sp.vel = Vector2.RIGHT.rotated(ang) * randf_range(110.0, 245.0) + Vector2(0.0, randf_range(-95.0, -20.0))
			sp.color = Color(1.0, 0.92, 0.45, 1.0) if (i % 3 == 0) else (Color(1.0, 0.48, 0.14, 1.0) if (i % 3 == 1) else Color(0.92, 0.24, 0.12, 1.0))
			sp.size = randf_range(2.2, 3.6)
			sp.duration = randf_range(0.20, 0.36)
			_sparks.append(sp)
		var dust_room: int = mini(7, MAX_DUSTS - _dusts.size())
		for j: int in range(dust_room):
			var d: DustParticle = _alloc_dust()
			d.pos = center + Vector2(randf_range(-12.0, 12.0), randf_range(-10.0, 4.0))
			d.vel = Vector2(randf_range(-65.0, 65.0), randf_range(-78.0, -24.0))
			d.color = Color(0.26, 0.22, 0.24, 0.72)
			d.size = randf_range(2.5, 4.2)
			d.duration = randf_range(0.28, 0.46)
			_dusts.append(d)
	queue_redraw()


## Pooled short parabolic toss-arc VFX for ground-placed gadgets (Prism Signal Flare, Clockwork Decoy).
func spawn_gadget_toss_arc(start_pos: Vector2, end_pos: Vector2, tint: Color = Color(0.55, 0.95, 1.0, 1.0)) -> void:
	if _disabled or _vfx_items.size() >= MAX_VFX_ITEMS:
		return
	var item: VfxItem = _alloc_vfx()
	item.kind = "gadget_toss"
	item.pos = start_pos
	item.pos_end = end_pos
	item.color = tint
	item.duration = 0.18
	item.param_a = clampf(start_pos.distance_to(end_pos) * 0.20, 14.0, 38.0)
	_vfx_items.append(item)
	queue_redraw()


## Spawns weapon-specific, pivot-anchored 5-frame pixel swing VFX with 2-piece combo alternation,
## live actor shoulder-pivot tracking (zero run/jump detachment), Dual-Wield offhand cross flashes,
## Greatsword Step 1 pooled ground-dust kicks, and directional sparks.
func spawn_melee_slash(
	shoulder_pivot: Vector2,
	reach_px: float,
	dir_x: float,
	tint: Color,
	is_heavy: bool,
	weapon_type: int = 0,
	combo_step: int = 0,
	is_dual_wield: bool = false,
	feet_pos: Vector2 = Vector2.ZERO,
	follow_visuals: PlayerVisuals = null
) -> void:
	if _disabled:
		return
	var dir_sign: float = 1.0 if dir_x >= 0.0 else -1.0
	var step: int = combo_step & 1
	var anchor_pos: Vector2 = follow_visuals.get_rendered_shoulder_pivot() if (follow_visuals != null and is_instance_valid(follow_visuals)) else shoulder_pivot

	# Route Nunchucks to figure-8 spin (Step 0 high whip, Step 1 vertically mirrored reverse low figure-8).
	if weapon_type == int(ItemConfig.WeaponType.NUNCHUCKS):
		spawn_nunchuck_spin(anchor_pos, reach_px, dir_sign, tint, step == 1, follow_visuals)
		return

	var vfx_kind: String = "melee_arc"
	var flip_v_flag: bool = false
	var sc: float = 1.0
	var dur: float = 0.18
	var is_greatsword_heavy: bool = is_heavy or weapon_type == int(ItemConfig.WeaponType.GREATSWORD_2H) or reach_px >= 72.0
	var slash_tint: Color = tint

	match weapon_type:
		int(ItemConfig.WeaponType.DAGGER):
			if step == 0:
				vfx_kind = "dagger_stab"
				sc = clampf(reach_px / 44.0, 0.88, 1.04)
				dur = 0.135
				slash_tint = tint.lerp(Color(0.84, 0.94, 1.0, 1.0), 0.45)
			else:
				vfx_kind = "dagger_cross"
				sc = clampf(reach_px / 44.0, 0.92, 1.08)
				dur = 0.145
				slash_tint = tint.lerp(Color(0.92, 0.78, 1.0, 1.0), 0.35)
		int(ItemConfig.WeaponType.SWORD_1H):
			vfx_kind = "melee_arc"
			flip_v_flag = (step == 1)
			sc = clampf(reach_px / 54.0, 1.04, 1.18)
			dur = 0.18
		int(ItemConfig.WeaponType.MACE_1H), int(ItemConfig.WeaponType.AXE_1H):
			vfx_kind = "heavy_chop"
			flip_v_flag = (step == 1)
			sc = clampf(reach_px / 52.0, 1.04, 1.20)
			dur = 0.21
			slash_tint = tint.lerp(Color(1.0, 0.84, 0.56, 1.0), 0.28)
		int(ItemConfig.WeaponType.STAFF_2H):
			if step == 1:
				vfx_kind = "staff_thrust"
				sc = clampf(reach_px / 58.0, 1.34, 1.56)
				dur = 0.22
				slash_tint = tint.lerp(Color(1.0, 0.92, 0.68, 1.0), 0.32)
			else:
				vfx_kind = "melee_arc"
				sc = clampf(reach_px / 54.0, 1.36, 1.56)
				dur = 0.23
				slash_tint = tint.lerp(Color(1.0, 0.90, 0.62, 1.0), 0.25)
		int(ItemConfig.WeaponType.GREATSWORD_2H):
			is_greatsword_heavy = true
			if step == 0:
				vfx_kind = "heavy_chop"
				sc = clampf(reach_px / 54.0, 1.32, 1.50)
				dur = 0.25
				slash_tint = tint.lerp(Color(1.0, 0.64, 0.42, 1.0), 0.34)
				# Pooled ground-dust kick on massive overhead cleave (skipped on --bot/--headless).
				var dust_base: Vector2 = feet_pos if feet_pos != Vector2.ZERO else (anchor_pos + Vector2(0.0, 24.0))
				spawn_dust_burst(dust_base + Vector2(dir_sign * 26.0, 0.0), 6, 78.0, 52.0, Color(0.78, 0.74, 0.68, 0.88))
			else:
				vfx_kind = "melee_arc"
				flip_v_flag = true
				sc = clampf(reach_px / 54.0, 1.30, 1.48)
				dur = 0.24
				slash_tint = tint.lerp(Color(1.0, 0.62, 0.42, 1.0), 0.34)
		_:
			var is_compact: bool = (not is_greatsword_heavy) and reach_px <= 50.0
			if is_greatsword_heavy:
				sc = clampf(reach_px / 54.0, 1.24, 1.44)
				dur = 0.24
				slash_tint = tint.lerp(Color(1.0, 0.62, 0.42, 1.0), 0.34)
			elif is_compact:
				sc = clampf(reach_px / 54.0, 0.80, 0.90)
				dur = 0.14
			else:
				sc = clampf(reach_px / 54.0, 1.00, 1.16)
				dur = 0.18

	# Gentle vertical lift on top-heavy inverted Step 2 arcs & tall 2H swings so upward backswings
	# sweep cleanly from waist/thigh across chest & overhead without dipping into the floor.
	var v_lift: float = 0.0
	if flip_v_flag:
		if vfx_kind == "heavy_chop" or vfx_kind == "melee_arc":
			v_lift = -4.5 * sc
		else:
			v_lift = -2.0 * sc
	elif sc >= 1.25 and (vfx_kind == "heavy_chop" or vfx_kind == "melee_arc"):
		v_lift = -3.0 * (sc - 1.0)
	var base_follow_off: Vector2 = Vector2(0.0, v_lift)

	if _vfx_items.size() < MAX_VFX_ITEMS:
		var item: VfxItem = _alloc_vfx()
		item.kind = vfx_kind
		item.pos = anchor_pos + base_follow_off
		item.follow_visuals = follow_visuals
		item.follow_offset = base_follow_off
		item.color = slash_tint
		item.param_a = sc
		item.param_b = reach_px
		item.dir_x = dir_sign
		item.flip_v = flip_v_flag
		item.is_heavy = is_greatsword_heavy
		item.weapon_type = weapon_type
		item.combo_step = step
		item.is_dual_wield = is_dual_wield
		item.duration = dur
		_vfx_items.append(item)

	# Dual-Wield Dagger Step 2: Unmistakable twin offhand cross-slash flash aligned at chest height!
	if weapon_type == int(ItemConfig.WeaponType.DAGGER) and step == 1 and is_dual_wield and _vfx_items.size() < MAX_VFX_ITEMS:
		var oh_off: Vector2 = Vector2(dir_sign * 3.0, -2.0)
		var oh_item: VfxItem = _alloc_vfx()
		oh_item.kind = "dagger_cross"
		oh_item.pos = anchor_pos + oh_off
		oh_item.follow_visuals = follow_visuals
		oh_item.follow_offset = oh_off
		oh_item.color = Color(0.86, 0.94, 1.0, 1.0)
		oh_item.param_a = sc * 0.96
		oh_item.param_b = reach_px
		oh_item.dir_x = dir_sign
		oh_item.flip_v = true
		oh_item.is_heavy = false
		oh_item.weapon_type = weapon_type
		oh_item.combo_step = step
		oh_item.is_dual_wield = true
		oh_item.duration = dur + 0.025
		_vfx_items.append(oh_item)

	# Pooled arc-following / thrust-following spark motes (zero allocations, skipped on --bot / --headless).
	if not _bot_lightweight:
		var spark_origin: Vector2 = anchor_pos + base_follow_off
		if vfx_kind == "dagger_stab":
			_spawn_needle_sparks(spark_origin + Vector2(dir_sign * 24.0 * sc, 0.0), slash_tint, dir_sign, 4)
		elif vfx_kind == "staff_thrust":
			_spawn_needle_sparks(spark_origin + Vector2(dir_sign * 42.0 * sc, 0.0), slash_tint, dir_sign, 7)
		else:
			var spark_count: int = 7 if is_greatsword_heavy else (6 if (is_dual_wield and step == 1) else 5)
			var room: int = MAX_SPARKS - _sparks.size()
			var spawn_n: int = mini(spark_count, room)
			var rx: float = 41.0 * sc
			var ry: float = 21.5 * sc
			var v_sign: float = -1.0 if flip_v_flag else 1.0
			var spark_tint: Color = Color(1.0, 0.72, 0.46, 1.0) if is_greatsword_heavy else slash_tint.lerp(Color.WHITE, 0.42)
			for i: int in range(spawn_n):
				var frac: float = float(i) / maxf(1.0, float(spawn_n - 1)) if spawn_n > 1 else 0.5
				var ang: float = lerpf(-1.12, 0.82, frac) + randf_range(-0.10, 0.10)
				var local_pt: Vector2 = Vector2(cos(ang) * rx * dir_sign, sin(ang) * ry * v_sign)
				var tangent: Vector2 = Vector2(-sin(ang) * dir_sign, cos(ang) * v_sign).normalized()
				var outward: Vector2 = Vector2(cos(ang) * dir_sign, sin(ang) * 0.55 * v_sign).normalized()
				var spd: float = randf_range(95.0, 175.0) if is_greatsword_heavy else randf_range(68.0, 130.0)
				var sp: SparkParticle = _alloc_spark()
				sp.pos = spark_origin + local_pt + Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
				sp.vel = (tangent * 0.74 + outward * 0.26) * spd
				sp.color = spark_tint.lerp(Color.WHITE, randf_range(0.15, 0.55))
				sp.size = randf_range(2.0, 3.2) if is_greatsword_heavy else randf_range(1.5, 2.3)
				sp.duration = randf_range(0.14, 0.24) if is_greatsword_heavy else randf_range(0.11, 0.18)
				_sparks.append(sp)
	queue_redraw()


## Spawns tight horizontal needle sparks for Dagger stabs and Staff polearm thrusts (zero churn).
func _spawn_needle_sparks(origin: Vector2, color: Color, dir_x: float, count: int) -> void:
	if _bot_lightweight:
		return
	var room: int = MAX_SPARKS - _sparks.size()
	if room <= 0:
		return
	var dir_sign: float = 1.0 if dir_x >= 0.0 else -1.0
	var spawn_n: int = mini(count, room)
	for i: int in range(spawn_n):
		var sp: SparkParticle = _alloc_spark()
		sp.pos = origin + Vector2(randf_range(-4.0, 8.0) * dir_sign, randf_range(-4.0, 4.0))
		sp.vel = Vector2(dir_sign * randf_range(135.0, 240.0), randf_range(-26.0, 26.0))
		sp.color = color.lerp(Color.WHITE, randf_range(0.25, 0.65))
		sp.size = randf_range(1.6, 2.5)
		sp.duration = randf_range(0.10, 0.16)
		_sparks.append(sp)


## Spawns a shoulder/hand-anchored 5-frame pixel figure-8 nunchuck whip-spin trail (flip_h & flip_v aware)
## plus 4 pooled silver chain-glint / chi-gold whip sparks along the lemniscate curve.
## Zero allocations / queue_free() churn; skipped on --headless and sparks skipped on --bot.
func spawn_nunchuck_spin(
	shoulder_pivot: Vector2,
	reach_px: float,
	dir_x: float,
	tint: Color,
	reverse_low: bool = false,
	follow_visuals: PlayerVisuals = null
) -> void:
	if _disabled:
		return
	var dir_sign: float = 1.0 if dir_x >= 0.0 else -1.0
	var v_sign: float = -1.0 if reverse_low else 1.0
	var sc: float = clampf(reach_px / 48.0, 0.94, 1.12)
	var dur: float = 0.165
	var spin_tint: Color = tint.lerp(Color(1.0, 0.96, 0.84, 1.0), 0.35)
	var anchor_pos: Vector2 = follow_visuals.get_rendered_shoulder_pivot() if (follow_visuals != null and is_instance_valid(follow_visuals)) else shoulder_pivot
	var spin_off: Vector2 = Vector2(0.0, -3.0 if reverse_low else 0.0)

	if _vfx_items.size() < MAX_VFX_ITEMS:
		var item: VfxItem = _alloc_vfx()
		item.kind = "nunchuck_spin"
		item.pos = anchor_pos + spin_off
		item.follow_visuals = follow_visuals
		item.follow_offset = spin_off
		item.color = spin_tint
		item.param_a = sc
		item.param_b = reach_px
		item.dir_x = dir_sign
		item.flip_v = reverse_low
		item.is_heavy = false
		item.duration = dur
		_vfx_items.append(item)

	if not _bot_lightweight:
		var room: int = MAX_SPARKS - _sparks.size()
		var spawn_n: int = mini(4, room)
		for i: int in range(spawn_n):
			var frac: float = float(i) / maxf(1.0, float(spawn_n - 1)) if spawn_n > 1 else 0.5
			var ang: float = lerpf(-0.95, 0.95, frac)
			var local_pt: Vector2 = Vector2(
				(22.0 + 18.0 * cos(ang)) * sc * dir_sign,
				12.0 * sin(2.0 * ang) * sc * v_sign
			)
			var tangent: Vector2 = Vector2(-sin(ang) * dir_sign, cos(2.0 * ang) * v_sign).normalized()
			var sp: SparkParticle = _alloc_spark()
			sp.pos = anchor_pos + spin_off + local_pt + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
			sp.vel = tangent * randf_range(74.0, 128.0) + Vector2(dir_sign * 24.0, -18.0 * v_sign)
			sp.color = Color(0.88, 0.95, 1.0, 1.0) if (i % 2 == 0) else spin_tint.lerp(Color.WHITE, 0.30)
			sp.size = 2.0 if (i % 2 == 0) else 1.7
			sp.duration = randf_range(0.11, 0.17)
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
				item.follow_visuals = null
				item.gear_textures.clear()
				_vfx_pool.append(item)
		elif item.follow_visuals != null and is_instance_valid(item.follow_visuals):
			# Keep active swing arcs glued to the character's interpolated rendered shoulder/hand!
			item.pos = item.follow_visuals.get_rendered_shoulder_pivot() + item.follow_offset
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

		if (
			item.kind == "melee_arc"
			or item.kind == "nunchuck_spin"
			or item.kind == "dagger_stab"
			or item.kind == "dagger_cross"
			or item.kind == "heavy_chop"
			or item.kind == "staff_thrust"
		):
			var tex_path: String = VFX_SLASH_PATH
			if item.kind == "nunchuck_spin":
				tex_path = VFX_NUNCHUCK_SPIN_PATH
			elif item.kind == "dagger_stab":
				tex_path = VFX_DAGGER_STAB_PATH
			elif item.kind == "dagger_cross":
				tex_path = VFX_DAGGER_CROSS_PATH
			elif item.kind == "heavy_chop":
				tex_path = VFX_HEAVY_CHOP_PATH
			elif item.kind == "staff_thrust":
				tex_path = VFX_STAFF_THRUST_PATH
			var slash_tex: Texture2D = _get_vfx_tex(tex_path)
			if slash_tex != null:
				var f_idx: int = mini(SLASH_FRAME_COUNT - 1, int(t * float(SLASH_FRAME_COUNT)))
				var src_r: Rect2 = Rect2(float(f_idx) * SLASH_FRAME_W, 0.0, SLASH_FRAME_W, SLASH_FRAME_H)
				var sc: float = maxf(0.75, item.param_a)
				var dw: float = SLASH_FRAME_W * sc
				var dh: float = SLASH_FRAME_H * sc
				var alpha_env: float = 1.0 if t < 0.58 else clampf((1.0 - t) / 0.42, 0.0, 1.0)
				var tint: Color = Color(item.color.r, item.color.g, item.color.b, alpha_env)
				# Use draw_set_transform around item.pos with 100% positive local Rect2 so horizontal (flip_h)
				# and vertical (flip_v) mirrors always pivot identically around (SLASH_PIVOT_U, SLASH_PIVOT_V)
				# with zero negative-Rect2 offset drift in Godot 4's canvas renderer!
				var sx: float = 1.0 if item.dir_x >= 0.0 else -1.0
				var sy: float = -1.0 if item.flip_v else 1.0
				draw_set_transform(item.pos, 0.0, Vector2(sx, sy))
				var local_dst: Rect2 = Rect2(Vector2(-dw * SLASH_PIVOT_U, -dh * SLASH_PIVOT_V), Vector2(dw, dh))
				# Subtle lingering crimson-gold trail echo 1 frame behind on heavy / 2H cleaves
				if item.is_heavy and (item.kind == "melee_arc" or item.kind == "heavy_chop") and f_idx >= 1 and f_idx <= 3:
					var echo_src: Rect2 = Rect2(float(f_idx - 1) * SLASH_FRAME_W, 0.0, SLASH_FRAME_W, SLASH_FRAME_H)
					var echo_tint: Color = Color(
						minf(1.0, item.color.r * 1.10),
						item.color.g * 0.68,
						item.color.b * 0.52,
						alpha_env * 0.38
					)
					var echo_dst: Rect2 = Rect2(local_dst.position + Vector2(2.0, 0.0), local_dst.size)
					draw_texture_rect_region(slash_tex, echo_dst, echo_src, echo_tint)
				draw_texture_rect_region(slash_tex, local_dst, src_r, tint)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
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
				draw_set_transform(item.pos, 0.0, Vector2(1.0 if fdir >= 0.0 else -1.0, 1.0))
				draw_texture_rect_region(sh_tex, Rect2(Vector2(-sw * 0.35, -sh * 0.5), Vector2(sw, sh)), Rect2(float(fs * 28), 0.0, 28.0, 44.0), tint_s)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_arc(item.pos, 22.0 + 10.0 * t, -0.8 if fdir >= 0.0 else PI - 0.8, 0.8 if fdir >= 0.0 else PI + 0.8, 12, Color(0.75, 0.98, 1.0, alpha), 2.5)
		elif item.kind == "levelup_pillar":
			var lv_tex: Texture2D = _get_vfx_tex(VFX_LEVELUP_PATH)
			if lv_tex != null:
				var fl: int = mini(3, int(t * 4.0))
				draw_texture_rect_region(lv_tex, Rect2(item.pos + Vector2(-20.0, -72.0), Vector2(40.0, 72.0)), Rect2(float(fl * 40), 0.0, 40.0, 72.0), Color(1.0, 1.0, 1.0, minf(1.0, alpha * 1.4)))
		elif item.kind == "proj_muzzle":
			var r_m: float = item.param_a * (0.45 + 0.55 * t)
			var m_col: Color = Color(item.color.r, item.color.g, item.color.b, alpha * 0.95)
			var w_col: Color = Color(1.0, 1.0, 1.0, alpha)
			if item.weapon_type == ProjectileBody.VisualKind.ARROW:
				# Crisp bowstring air-snap chevron.
				var perp_a: Vector2 = Vector2(-item.aim_vec.y, item.aim_vec.x)
				var tip_a: Vector2 = item.pos + item.aim_vec * (r_m * 0.65)
				draw_line(item.pos + perp_a * (r_m * 0.6), tip_a, Color(0.92, 0.96, 1.0, alpha * 0.88), 1.8)
				draw_line(item.pos - perp_a * (r_m * 0.6), tip_a, Color(0.92, 0.96, 1.0, alpha * 0.88), 1.8)
			elif item.weapon_type == ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
				draw_circle(item.pos, r_m * 0.72, Color(1.0, 0.56, 0.16, alpha * 0.48))
				draw_arc(item.pos, r_m, 0.0, TAU, 18, Color(1.0, 0.72, 0.22, alpha * 0.92), 2.4)
				draw_circle(item.pos, r_m * 0.35, w_col)
			elif item.weapon_type == ProjectileBody.VisualKind.CURSE_HEX:
				# Pulsing 4-point occult hex diamond flare.
				var d_pts: PackedVector2Array = PackedVector2Array([
					item.pos + Vector2(0.0, -r_m),
					item.pos + Vector2(r_m * 0.85, 0.0),
					item.pos + Vector2(0.0, r_m),
					item.pos + Vector2(-r_m * 0.85, 0.0),
					item.pos + Vector2(0.0, -r_m),
				])
				draw_polyline(d_pts, m_col, 2.0)
				draw_circle(item.pos, r_m * 0.28, w_col)
			else:
				# Crisp 4-point unshaded caster wand-tip / spirit star flare!
				var arm: float = r_m * (1.15 - 0.35 * t)
				draw_line(item.pos + Vector2(-arm, 0.0), item.pos + Vector2(arm, 0.0), m_col, 2.2)
				draw_line(item.pos + Vector2(0.0, -arm), item.pos + Vector2(0.0, arm), m_col, 2.2)
				draw_line(item.pos + Vector2(-arm * 0.55, -arm * 0.55), item.pos + Vector2(arm * 0.55, arm * 0.55), w_col, 1.4)
				draw_line(item.pos + Vector2(arm * 0.55, -arm * 0.55), item.pos + Vector2(-arm * 0.55, arm * 0.55), w_col, 1.4)
				draw_circle(item.pos, maxf(2.0, r_m * 0.26), w_col)
		elif item.kind == "proj_pop":
			var r_p: float = item.param_a * (0.35 + 0.65 * t)
			var p_col: Color = Color(item.color.r, item.color.g, item.color.b, alpha * 0.94)
			var w_p: Color = Color(1.0, 1.0, 1.0, alpha)
			if item.weapon_type == ProjectileBody.VisualKind.ARROW:
				var perp_p: Vector2 = Vector2(-item.aim_vec.y, item.aim_vec.x)
				draw_line(item.pos, item.pos + item.aim_vec * r_p + perp_p * (r_p * 0.45), w_p, 1.8)
				draw_line(item.pos, item.pos + item.aim_vec * r_p - perp_p * (r_p * 0.45), w_p, 1.8)
				draw_circle(item.pos, maxf(1.8, 4.5 * alpha), Color(1.0, 0.92, 0.72, alpha))
			elif item.weapon_type == ProjectileBody.VisualKind.CURSE_HEX:
				var hex_pts: PackedVector2Array = PackedVector2Array([
					item.pos + Vector2(0.0, -r_p),
					item.pos + Vector2(r_p * 0.86, -r_p * 0.5),
					item.pos + Vector2(r_p * 0.86, r_p * 0.5),
					item.pos + Vector2(0.0, r_p),
					item.pos + Vector2(-r_p * 0.86, r_p * 0.5),
					item.pos + Vector2(-r_p * 0.86, -r_p * 0.5),
					item.pos + Vector2(0.0, -r_p),
				])
				draw_polyline(hex_pts, p_col, 2.4)
				draw_circle(item.pos, r_p * 0.34, Color(0.95, 0.56, 1.0, alpha * 0.55))
			elif item.weapon_type == ProjectileBody.VisualKind.PYROCLASM_FIREBALL:
				draw_circle(item.pos, r_p * 0.85, Color(1.0, 0.52, 0.14, alpha * 0.52))
				draw_circle(item.pos, r_p * 0.45, Color(1.0, 0.94, 0.65, alpha * 0.88))
			else:
				draw_circle(item.pos, r_p * 0.55, Color(item.color.r, item.color.g, item.color.b, alpha * 0.32))
				draw_arc(item.pos, r_p, 0.0, TAU, 18, p_col, 2.2)
				var st_arm: float = r_p * 0.88
				draw_line(item.pos + Vector2(-st_arm, 0.0), item.pos + Vector2(st_arm, 0.0), w_p, 1.6)
				draw_line(item.pos + Vector2(0.0, -st_arm), item.pos + Vector2(0.0, st_arm), w_p, 1.6)
		elif item.kind == "aoe_ring":
			var r: float = item.param_a * (0.38 + 0.62 * t)
			if item.style_tag == "frost_nova":
				draw_circle(item.pos, r, Color(0.56, 0.92, 1.0, alpha * 0.24))
				draw_arc(item.pos, r, 0.0, TAU, 24, Color(0.68, 0.96, 1.0, alpha * 0.98), 3.2 * (1.0 - 0.25 * t))
				draw_arc(item.pos, r * 0.72, 0.0, TAU, 18, Color(1.0, 1.0, 1.0, alpha * 0.62), 1.8)
				for s_i: int in range(8):
					var sang: float = TAU * float(s_i) / 8.0 + 0.20
					var dir_v: Vector2 = Vector2.RIGHT.rotated(sang)
					draw_line(item.pos + dir_v * (r * 0.58), item.pos + dir_v * (r * 1.12), Color(0.92, 0.99, 1.0, alpha * 0.92), 2.2)
			elif item.style_tag == "shout_wave":
				draw_arc(item.pos, r, 0.0, TAU, 36, Color(1.0, 0.82, 0.26, alpha * 0.96), 3.8 * (1.0 - 0.3 * t))
				draw_arc(item.pos, r * 0.74, 0.0, TAU, 28, Color(1.0, 0.94, 0.64, alpha * 0.72), 2.2)
				for k_i: int in range(12):
					var kang: float = TAU * float(k_i) / 12.0
					var kdir: Vector2 = Vector2.RIGHT.rotated(kang)
					draw_line(item.pos + kdir * (r * 0.82), item.pos + kdir * (r * 1.06), Color(1.0, 0.92, 0.58, alpha * 0.80), 2.0)
			elif item.style_tag == "molten_splash":
				draw_circle(item.pos, r * 0.92, Color(1.0, 0.38, 0.12, alpha * 0.34))
				draw_circle(item.pos, r * 0.50, Color(1.0, 0.88, 0.42, alpha * 0.55))
				draw_arc(item.pos, r, 0.0, TAU, 28, Color(1.0, 0.54, 0.16, alpha * 0.98), 4.2 * (1.0 - 0.3 * t))
				draw_arc(item.pos, r * 0.76, 0.0, TAU, 24, Color(1.0, 0.92, 0.56, alpha * 0.82), 2.0)
			else:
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
		elif item.kind == "gadget_toss":
			var arch_h: float = item.param_a
			var cur_p: Vector2 = item.pos.lerp(item.pos_end, t)
			cur_p.y -= 4.0 * arch_h * t * (1.0 - t)
			var prev_t: float = maxf(0.0, t - 0.18)
			var prev_p: Vector2 = item.pos.lerp(item.pos_end, prev_t)
			prev_p.y -= 4.0 * arch_h * prev_t * (1.0 - prev_t)
			draw_line(prev_p, cur_p, Color(item.color.r, item.color.g, item.color.b, 0.85), 2.4)
			draw_circle(cur_p, 4.0, Color(item.color.r, item.color.g, item.color.b, 0.95))
			draw_circle(cur_p, 2.0, Color(1.0, 1.0, 1.0, 0.95))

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
	draw_set_transform(center, 0.0, Vector2(-1.0 if flipped else 1.0, 1.0))
	draw_texture_rect(tex, Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h)), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
