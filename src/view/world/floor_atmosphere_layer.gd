class_name FloorAtmosphereLayer
extends Node2D
## Client-only Plato's Cave lighting, parallax cavern silhouette, and ambient spore mote layer.
## Never instantiated on --headless servers or inside server SubViewport physics worlds.
## Cavern parallax layers are modular children designed for 1-for-1 LibreSprite parallax swaps.

class BrazierEntry extends RefCounted:
	var light: PointLight2D = null
	var flame_rect: ColorRect = null
	var base_sprite: AnimatedSprite2D = null
	var flame_sprite: AnimatedSprite2D = null
	var world_x: float = 0.0
	var cull_radius: float = 520.0
	var base_energy: float = 0.8
	var base_color: Color = Color.WHITE
	var phase: float = 0.0
	var is_boss_brazier: bool = false


class StaticGlowEntry extends RefCounted:
	var light: PointLight2D = null
	var world_x: float = 0.0
	var cull_radius: float = 420.0


class CavernSilhouetteDraw extends Node2D:
	var span_min_x: float = -900.0
	var span_max_x: float = 2400.0
	var silhouette_color: Color = Color(0.14, 0.16, 0.22, 1.0)
	var accent_color: Color = Color(0.20, 0.23, 0.30, 0.5)
	var pillar_spacing: float = 220.0
	var seed_val: int = 101
	var is_far_layer: bool = true

	func _draw() -> void:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val
		var x: float = span_min_x
		var ceiling_y: float = -560.0
		var floor_y: float = 220.0
		while x < span_max_x:
			var pw: float = rng.randf_range(38.0, 86.0) if is_far_layer else rng.randf_range(26.0, 58.0)
			# Distant cavern pillar spanning ceiling to floor
			draw_rect(Rect2(Vector2(x, ceiling_y), Vector2(pw, floor_y - ceiling_y)), silhouette_color, true)
			# Subtle rim highlight on one side of pillar
			draw_rect(Rect2(Vector2(x + pw - 3.0, ceiling_y), Vector2(3.0, floor_y - ceiling_y)), accent_color, true)

			# Stalactite hanging between pillars
			var sx: float = x + pw + rng.randf_range(24.0, pillar_spacing * 0.55)
			var sw: float = rng.randf_range(18.0, 44.0)
			var sh: float = rng.randf_range(55.0, 145.0) if is_far_layer else rng.randf_range(35.0, 95.0)
			var stalactite: PackedVector2Array = PackedVector2Array([
				Vector2(sx - sw * 0.5, ceiling_y),
				Vector2(sx + sw * 0.5, ceiling_y),
				Vector2(sx, ceiling_y + sh),
			])
			draw_colored_polygon(stalactite, silhouette_color)

			# Low stalagmite rising from cavern depths below
			var mx: float = x + rng.randf_range(16.0, pillar_spacing * 0.75)
			var mw: float = rng.randf_range(24.0, 56.0)
			var mh: float = rng.randf_range(40.0, 110.0)
			var stalagmite: PackedVector2Array = PackedVector2Array([
				Vector2(mx - mw * 0.5, floor_y),
				Vector2(mx + mw * 0.5, floor_y),
				Vector2(mx, floor_y - mh),
			])
			draw_colored_polygon(stalagmite, silhouette_color)

			x += pillar_spacing + rng.randf_range(-28.0, 42.0)


class AmbientMoteLayer extends Node2D:
	var min_x: float = -600.0
	var max_x: float = 1800.0
	var mote_color: Color = Color(0.75, 0.86, 1.0, 0.42)
	var cull_min_x: float = -10000.0
	var cull_max_x: float = 10000.0
	var _count: int = 0
	var _mx: PackedFloat32Array = PackedFloat32Array()
	var _my: PackedFloat32Array = PackedFloat32Array()
	var _mvx: PackedFloat32Array = PackedFloat32Array()
	var _mvy: PackedFloat32Array = PackedFloat32Array()
	var _msz: PackedFloat32Array = PackedFloat32Array()
	var _mphase: PackedFloat32Array = PackedFloat32Array()

	func init_motes(seed_val: int, count: int = 28) -> void:
		_count = count
		_mx.resize(count)
		_my.resize(count)
		_mvx.resize(count)
		_mvy.resize(count)
		_msz.resize(count)
		_mphase.resize(count)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val + 777
		for i: int in range(count):
			_mx[i] = rng.randf_range(min_x, max_x)
			_my[i] = rng.randf_range(-340.0, -10.0)
			_mvx[i] = rng.randf_range(-8.0, 8.0)
			_mvy[i] = rng.randf_range(-10.0, -3.0)
			_msz[i] = 2.0 if (i % 3 != 0) else 3.0
			_mphase[i] = rng.randf_range(0.0, TAU)

	func step_motes(delta: float, vis_min_x: float, vis_max_x: float) -> void:
		cull_min_x = vis_min_x
		cull_max_x = vis_max_x
		var any_visible: bool = false
		for i: int in range(_count):
			var ph: float = _mphase[i] + delta * 1.4
			var x: float = _mx[i] + (_mvx[i] + sin(ph) * 4.0) * delta
			var y: float = _my[i] + _mvy[i] * delta
			if y < -360.0:
				y = -8.0
			if x < min_x:
				x = max_x
			elif x > max_x:
				x = min_x
			_mphase[i] = ph
			_mx[i] = x
			_my[i] = y
			if x >= cull_min_x and x <= cull_max_x:
				any_visible = true
		if any_visible:
			queue_redraw()

	func _draw() -> void:
		for i: int in range(_count):
			var x: float = _mx[i]
			if x < cull_min_x or x > cull_max_x:
				continue
			var a: float = mote_color.a * (0.55 + 0.45 * sin(_mphase[i] * 1.3))
			var col: Color = Color(mote_color.r, mote_color.g, mote_color.b, a)
			var sz: float = _msz[i]
			draw_rect(Rect2(Vector2(x, _my[i]), Vector2(sz, sz)), col, true)


## Pooled rising ember sparks above braziers & subtle cavern ceiling water droplets (0 extra PointLight2Ds).
class MicroLifeLayer extends Node2D:
	var cull_min_x: float = -10000.0
	var cull_max_x: float = 10000.0
	var ember_color: Color = Color(1.0, 0.72, 0.28, 0.88)
	var boss_ember_color: Color = Color(1.0, 0.34, 0.78, 0.92)
	var boss_phase2: bool = false

	var _ember_count: int = 0
	var _ex: PackedFloat32Array = PackedFloat32Array()
	var _ey: PackedFloat32Array = PackedFloat32Array()
	var _eox: PackedFloat32Array = PackedFloat32Array()
	var _eoy: PackedFloat32Array = PackedFloat32Array()
	var _evy: PackedFloat32Array = PackedFloat32Array()
	var _elife: PackedFloat32Array = PackedFloat32Array()
	var _edur: PackedFloat32Array = PackedFloat32Array()
	var _ephase: PackedFloat32Array = PackedFloat32Array()
	var _eboss: PackedByteArray = PackedByteArray()

	var _drop_count: int = 0
	var _drop_min_x: float = 64.0
	var _drop_max_x: float = 1160.0
	var _has_hub_exclusion: bool = false
	var _hub_min_x: float = -576.0
	var _hub_max_x: float = 0.0
	var _dx: PackedFloat32Array = PackedFloat32Array()
	var _dy: PackedFloat32Array = PackedFloat32Array()
	var _dvy: PackedFloat32Array = PackedFloat32Array()
	var _dstate: PackedByteArray = PackedByteArray() # 0=waiting, 1=falling, 2=splashing
	var _dtimer: PackedFloat32Array = PackedFloat32Array()
	var _drop_color: Color = Color(0.58, 0.86, 0.96, 0.78)
	var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

	func init_micro_life(
		seed_val: int,
		brazier_pts: Array[Vector2],
		boss_brazier_pts: Array[Vector2],
		enable_droplets: bool,
		drop_x_min: float,
		drop_x_max: float,
		drop_tint: Color,
		has_hub_excl: bool = false,
		hub_x_min: float = -576.0,
		hub_x_max: float = 0.0
	) -> void:
		_rng.seed = seed_val + 4041
		var all_pts: Array[Vector2] = []
		var is_boss_flags: Array[int] = []
		for p: Vector2 in brazier_pts:
			all_pts.append(p)
			is_boss_flags.append(0)
		for bp: Vector2 in boss_brazier_pts:
			all_pts.append(bp)
			is_boss_flags.append(1)

		if not all_pts.is_empty():
			_ember_count = mini(56, all_pts.size() * 3)
			_ex.resize(_ember_count)
			_ey.resize(_ember_count)
			_eox.resize(_ember_count)
			_eoy.resize(_ember_count)
			_evy.resize(_ember_count)
			_elife.resize(_ember_count)
			_edur.resize(_ember_count)
			_ephase.resize(_ember_count)
			_eboss.resize(_ember_count)
			for i: int in range(_ember_count):
				var src_idx: int = i % all_pts.size()
				var src: Vector2 = all_pts[src_idx]
				_eox[i] = src.x
				_eoy[i] = src.y - 24.0
				_eboss[i] = is_boss_flags[src_idx]
				_respawn_ember(i, true)

		if enable_droplets and drop_x_max > drop_x_min + 64.0:
			_drop_count = clampi(int(roundf((drop_x_max - drop_x_min) / 260.0)), 7, 36)
			_drop_min_x = drop_x_min
			_drop_max_x = drop_x_max
			_has_hub_exclusion = has_hub_excl
			_hub_min_x = hub_x_min
			_hub_max_x = hub_x_max
			_drop_color = drop_tint
			_dx.resize(_drop_count)
			_dy.resize(_drop_count)
			_dvy.resize(_drop_count)
			_dstate.resize(_drop_count)
			_dtimer.resize(_drop_count)
			for j: int in range(_drop_count):
				_dx[j] = _pick_drop_x()
				_dy[j] = _rng.randf_range(-320.0, -240.0)
				_dvy[j] = 0.0
				_dstate[j] = 0
				_dtimer[j] = _rng.randf_range(0.4, 5.2)


	func _pick_drop_x() -> float:
		var cand: float = _rng.randf_range(_drop_min_x, _drop_max_x)
		if _has_hub_exclusion:
			for _tries: int in range(6):
				if cand < _hub_min_x - 24.0 or cand > _hub_max_x + 24.0:
					break
				cand = _rng.randf_range(_drop_min_x, _drop_max_x)
		return cand

	func _respawn_ember(idx: int, random_age: bool) -> void:
		var dur: float = _rng.randf_range(1.1, 2.2)
		_edur[idx] = dur
		_elife[idx] = _rng.randf_range(0.0, dur) if random_age else 0.0
		_evy[idx] = _rng.randf_range(-34.0, -18.0)
		_ephase[idx] = _rng.randf_range(0.0, TAU)
		_ex[idx] = _eox[idx] + _rng.randf_range(-6.0, 6.0)
		_ey[idx] = _eoy[idx] + (_evy[idx] * _elife[idx])

	func step_micro_life(delta: float, vis_min_x: float, vis_max_x: float) -> void:
		cull_min_x = vis_min_x
		cull_max_x = vis_max_x
		var any_vis: bool = false

		for i: int in range(_ember_count):
			_elife[i] += delta
			if _elife[i] >= _edur[i]:
				_respawn_ember(i, false)
			else:
				_ephase[i] += delta * 4.2
				_ex[i] += sin(_ephase[i]) * 8.5 * delta
				_ey[i] += _evy[i] * delta
			if _ex[i] >= cull_min_x and _ex[i] <= cull_max_x:
				any_vis = true

		for j: int in range(_drop_count):
			var st: int = _dstate[j]
			if st == 0:
				_dtimer[j] -= delta
				if _dtimer[j] <= 0.0:
					_dstate[j] = 1
					_dx[j] = _pick_drop_x()
					_dy[j] = _rng.randf_range(-320.0, -255.0)
					_dvy[j] = 45.0
			elif st == 1:
				_dvy[j] = minf(380.0, _dvy[j] + 560.0 * delta)
				_dy[j] += _dvy[j] * delta
				if _dy[j] >= -1.0:
					_dy[j] = -1.0
					_dstate[j] = 2
					_dtimer[j] = 0.22
				if _dx[j] >= cull_min_x and _dx[j] <= cull_max_x:
					any_vis = true
			else:
				_dtimer[j] -= delta
				if _dtimer[j] <= 0.0:
					_dstate[j] = 0
					_dtimer[j] = _rng.randf_range(1.6, 5.8)
				if _dx[j] >= cull_min_x and _dx[j] <= cull_max_x:
					any_vis = true

		if any_vis:
			queue_redraw()

	func _draw() -> void:
		for i: int in range(_ember_count):
			var x: float = _ex[i]
			if x < cull_min_x or x > cull_max_x:
				continue
			var t: float = clampf(_elife[i] / maxf(0.05, _edur[i]), 0.0, 1.0)
			var a: float = sin(t * PI)
			var base_c: Color = boss_ember_color if (boss_phase2 and _eboss[i] == 1) else ember_color
			var col: Color = Color(base_c.r, base_c.g, base_c.b, base_c.a * a)
			var sz: float = 2.0 if t < 0.65 else 1.5
			draw_rect(Rect2(Vector2(floorf(x), floorf(_ey[i])), Vector2(sz, sz)), col, true)

		for j: int in range(_drop_count):
			var st: int = _dstate[j]
			if st == 0:
				continue
			var x: float = _dx[j]
			if x < cull_min_x or x > cull_max_x:
				continue
			if st == 1:
				draw_rect(Rect2(Vector2(floorf(x), floorf(_dy[j]) - 4.0), Vector2(1.5, 4.5)), _drop_color, true)
			else:
				var sp_t: float = 1.0 - clampf(_dtimer[j] / 0.22, 0.0, 1.0)
				var sp_a: float = (1.0 - sp_t) * _drop_color.a
				var r: float = lerpf(2.0, 6.0, sp_t)
				var sc: Color = Color(_drop_color.r, _drop_color.g, _drop_color.b, sp_a)
				draw_rect(Rect2(Vector2(floorf(x - r), -2.0), Vector2(2.0, 2.0)), sc, true)
				draw_rect(Rect2(Vector2(floorf(x + r - 1.0), -2.0), Vector2(2.0, 2.0)), sc, true)
				draw_rect(Rect2(Vector2(floorf(x - 1.0), floorf(-2.0 - 3.0 * sin(sp_t * PI))), Vector2(2.0, 2.0)), sc, true)


class ParallaxSheetEntry extends RefCounted:
	var node: Node2D = null
	var follow_x: float = 0.55
	var follow_y: float = 0.22


var _config: FloorAtmosphereConfig = null
var _canvas_modulate: CanvasModulate = null
var _braziers: Array[BrazierEntry] = []
var _static_glows: Array[StaticGlowEntry] = []
var _parallax_sheets: Array[ParallaxSheetEntry] = []
var _mote_layer: AmbientMoteLayer = null
var _micro_life_layer: MicroLifeLayer = null
var _time: float = 0.0
var _mote_accum: float = 0.0
var _boss_phase2_active: bool = false
var _bot_lightweight: bool = false
var _disabled: bool = false
var _active_light_count: int = 0
var _last_cam_pos: Vector2 = Vector2(INF, INF)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Run strictly AFTER FollowCamera._process() (priority 0) so camera-anchored parallax has zero 1-frame lag.
	process_priority = 100


func setup(floor_node: FloorBase, cfg: FloorAtmosphereConfig) -> void:
	if DisplayServer.get_name() == "headless" or floor_node == null or cfg == null:
		_disabled = true
		set_process(false)
		return

	_config = cfg
	var bounds: Vector2 = floor_node.get_horizontal_bounds()

	# Push any opaque flat backdrop behind our Parallax2D cavern silhouettes and tint it to match the zone.
	var bg_node: Node = floor_node.get_node_or_null("VisualMarkers/Background")
	if bg_node is ColorRect:
		var bg_rect: ColorRect = bg_node as ColorRect
		bg_rect.z_as_relative = false
		bg_rect.z_index = -30
		bg_rect.color = cfg.backdrop_color
		bg_rect.light_mask = 0
		bg_rect.material = LightTextureCache.get_unshaded_material()

	# 1. Global Plato's Cave CanvasModulate ambient light.
	_canvas_modulate = CanvasModulate.new()
	_canvas_modulate.name = "CavernAmbientModulate"
	_canvas_modulate.color = cfg.ambient_color
	add_child(_canvas_modulate)

	# 2. Modular Parallax2D cavern depth layers (unshaded pre-calibrated tones so CanvasModulate never crushes them to black).
	_build_parallax_layer("CavernParallaxFar", Vector2(0.18, 0.10), -24, bounds.x - 420.0, bounds.y + 420.0, cfg.parallax_far_color, 250.0, cfg.cavern_seed, true, cfg.parallax_far_texture_path)
	_build_parallax_layer("CavernParallaxMid", Vector2(0.40, 0.22), -16, bounds.x - 360.0, bounds.y + 360.0, cfg.parallax_mid_color, 190.0, cfg.cavern_seed + 37, false, cfg.parallax_mid_texture_path)

	# 3. Warm flickering braziers / corridor sconces + Boss Arena braziers.
	for i: int in range(cfg.brazier_positions.size()):
		_spawn_brazier(cfg.brazier_positions[i], cfg.brazier_color, cfg.brazier_energy, cfg.brazier_scale, false, float(i) * 1.7)
	for j: int in range(cfg.boss_brazier_positions.size()):
		_spawn_brazier(cfg.boss_brazier_positions[j], cfg.brazier_color, cfg.brazier_energy * 1.1, cfg.brazier_scale * 1.12, true, float(j) * 2.3 + 0.9)

	# 4. Automatic subtle lights & unshaded prompts on Portals, Vendors, and Gathering Nodes.
	for portal: ZonePortal in floor_node.get_portals():
		var is_dungeon_gate: bool = portal.target_floor_id.begins_with("dungeon_")
		var pcol: Color = Color(0.96, 0.28, 0.72, 1.0) if is_dungeon_gate else Color(0.45, 0.92, 0.78, 1.0)
		_spawn_static_glow(portal.global_position + Vector2(0.0, -34.0), pcol, 0.85 if is_dungeon_gate else 0.55, 2.5 if is_dungeon_gate else 2.0)
		_mark_prompt_unshaded(portal)

	for vendor: VendorNpc in floor_node.get_vendors():
		_mark_prompt_unshaded(vendor)

	for bank: BankNpc in floor_node.get_banks():
		_spawn_static_glow(bank.global_position + Vector2(0.0, -24.0), Color(1.0, 0.84, 0.38, 1.0), 0.45, 1.8)
		_mark_prompt_unshaded(bank)

	for qnpc: QuestNpc in floor_node.get_quest_npcs():
		_mark_prompt_unshaded(qnpc)

	# Guardrail: Gathering nodes use lightweight shared additive halos (light_mask = 0, 0 PointLight2Ds)
	# so 12 nodes per floor never inflate active PointLight2D counts.
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()
	for gnode: GatheringNode in floor_node.get_gathering_nodes():
		var is_botany: bool = gnode.config != null and gnode.config.profession_id == "botany"
		var ncol: Color = gnode.config.node_color if gnode.config != null else Color(0.32, 0.96, 0.78, 1.0)
		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.name = "NodeHalo"
			halo.texture = halo_tex
			halo.position = gnode.global_position + Vector2(0.0, -14.0)
			var hscale: float = 0.72 if is_botany else 0.56
			halo.scale = Vector2(hscale, hscale)
			halo.modulate = Color(ncol.r, ncol.g, ncol.b, 0.24 if is_botany else 0.16)
			halo.light_mask = 0
			halo.material = add_mat
			halo.z_index = -2
			add_child(halo)
		_mark_prompt_unshaded(gnode)

	for cache: ExplorerCache in floor_node.get_explorer_caches():
		_mark_prompt_unshaded(cache)

	for lm: LoreLandmark in floor_node.get_lore_landmarks():
		_mark_prompt_unshaded(lm)

	# 5. Drifting ambient cave dust / spore motes (unshaded, light_mask = 0, frustum-culled, hidden on --bot clients).
	_mote_layer = AmbientMoteLayer.new()
	_mote_layer.name = "AmbientMotes"
	_mote_layer.z_index = 6
	_mote_layer.light_mask = 0
	_mote_layer.min_x = bounds.x - 100.0
	_mote_layer.max_x = bounds.y + 100.0
	_mote_layer.mote_color = cfg.mote_color
	_mote_layer.material = LightTextureCache.get_unshaded_material()
	var mote_count: int = clampi(int(roundf((bounds.y - bounds.x) / 80.0)), 28, 110)
	_mote_layer.init_motes(cfg.cavern_seed, mote_count)
	_mote_layer.visible = not _bot_lightweight
	add_child(_mote_layer)

	# 6. Pooled rising brazier embers + Floor 1/2 cavern ceiling water droplets across West & East wings (hub excluded).
	_micro_life_layer = MicroLifeLayer.new()
	_micro_life_layer.name = "MicroLifeLayer"
	_micro_life_layer.z_index = 5
	_micro_life_layer.light_mask = 0
	_micro_life_layer.material = LightTextureCache.get_unshaded_material()
	_micro_life_layer.ember_color = cfg.brazier_color.lightened(0.24)
	_micro_life_layer.boss_ember_color = cfg.boss_phase2_color.lightened(0.18)
	var enable_drops: bool = (cfg.cavern_seed == 101 or cfg.cavern_seed == 202)
	var drop_tint: Color = Color(0.52, 0.92, 0.80, 0.78) if cfg.cavern_seed == 202 else Color(0.62, 0.82, 0.98, 0.72)
	var hub_b: Vector2 = floor_node.get_hub_bounds()
	_micro_life_layer.init_micro_life(
		cfg.cavern_seed,
		cfg.brazier_positions,
		cfg.boss_brazier_positions,
		enable_drops,
		bounds.x + 48.0,
		bounds.y - 48.0,
		drop_tint,
		floor_node.has_central_hub,
		hub_b.x,
		hub_b.y
	)
	_micro_life_layer.visible = not _bot_lightweight
	add_child(_micro_life_layer)

	_active_light_count = _braziers.size() + _static_glows.size()


func set_bot_lightweight_mode(enabled: bool) -> void:
	_bot_lightweight = enabled
	if is_instance_valid(_mote_layer):
		_mote_layer.visible = not _bot_lightweight
	if is_instance_valid(_micro_life_layer):
		_micro_life_layer.visible = not _bot_lightweight


func get_active_light_count() -> int:
	return _active_light_count


func _build_parallax_layer(
	node_name: String,
	scroll_scale_vec: Vector2,
	target_z: int,
	min_x: float,
	max_x: float,
	col: Color,
	spacing: float,
	seed_val: int,
	is_far: bool,
	texture_path: String = ""
) -> void:
	var tex: Texture2D = _load_texture(texture_path)

	if tex != null:
		# Single hardware-tiled Sprite2D anchored to Camera2D.global_position (1 draw call vs 17 Parallax2D copies,
		# zero zoom-drift, matched subtle horizontal + vertical depth, and calm low-contrast cavern tones).
		var tex_w: float = maxf(64.0, float(tex.get_width()))
		var tex_h: float = maxf(64.0, float(tex.get_height()))
		var follow_x: float = 0.58 if is_far else 0.28
		var follow_y: float = 0.24 if is_far else 0.12

		var margin_left: float = 960.0 + absf(max_x) * follow_x
		var margin_right: float = 960.0 + absf(min_x) * follow_x
		var left_x: float = floorf((min_x - margin_left) / tex_w) * tex_w
		var right_x: float = ceilf((max_x + margin_right) / tex_w) * tex_w
		var total_w: float = maxf(tex_w * 4.0, right_x - left_x)

		var holder: Node2D = Node2D.new()
		holder.name = node_name
		holder.z_as_relative = false
		holder.z_index = target_z

		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = "CavernSheet"
		sprite.texture = tex
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sprite.region_enabled = true
		sprite.region_rect = Rect2(0.0, 0.0, total_w, tex_h)
		# Align bottom fade (~20px below y=0) directly behind the walkable floor surface.
		sprite.position = Vector2(left_x, -(tex_h - 20.0))
		# Soften luminance so background arches stay atmospheric and never compete with foreground action.
		sprite.modulate = Color(0.64, 0.68, 0.76, 0.72) if is_far else Color(0.72, 0.76, 0.84, 0.78)
		sprite.light_mask = 0
		sprite.material = LightTextureCache.get_unshaded_material()
		holder.add_child(sprite)
		add_child(holder)

		var p_entry: ParallaxSheetEntry = ParallaxSheetEntry.new()
		p_entry.node = holder
		p_entry.follow_x = follow_x
		p_entry.follow_y = follow_y
		_parallax_sheets.append(p_entry)
		return

	var p2d: Parallax2D = Parallax2D.new()
	p2d.name = node_name
	p2d.scroll_scale = scroll_scale_vec
	p2d.z_as_relative = false
	p2d.z_index = target_z

	var draw_node: CavernSilhouetteDraw = CavernSilhouetteDraw.new()
	draw_node.name = "Silhouettes"
	draw_node.span_min_x = min_x
	draw_node.span_max_x = max_x
	draw_node.silhouette_color = col
	draw_node.accent_color = col.lightened(0.18)
	draw_node.pillar_spacing = spacing
	draw_node.seed_val = seed_val
	draw_node.is_far_layer = is_far
	draw_node.light_mask = 0
	draw_node.material = LightTextureCache.get_unshaded_material()
	p2d.add_child(draw_node)
	add_child(p2d)


func _load_texture(tex_path: String) -> Texture2D:
	if tex_path.is_empty():
		return null
	if ResourceLoader.exists(tex_path):
		var loaded: Resource = ResourceLoader.load(tex_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(tex_path)
	var img: Image = Image.load_from_file(abs_path)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null


func _spawn_brazier(
	world_pos: Vector2,
	col: Color,
	energy: float,
	light_scale: float,
	is_boss: bool,
	phase_offset: float
) -> void:
	var holder: Node2D = Node2D.new()
	holder.position = world_pos
	holder.z_index = -2

	var flame: ColorRect = null
	var base_sprite: AnimatedSprite2D = null
	var flame_sprite: AnimatedSprite2D = null

	var base_frames: SpriteFrames = null
	var flame_frames: SpriteFrames = null
	if _config != null and not _config.brazier_base_sheet_path.is_empty():
		base_frames = AsepriteFramesCache.get_frames(_config.brazier_base_sheet_path)
	if _config != null and not _config.brazier_flame_sheet_path.is_empty():
		flame_frames = AsepriteFramesCache.get_frames(_config.brazier_flame_sheet_path)

	if base_frames != null and flame_frames != null:
		# Shaded wrought-iron stand + separate unshaded emissive flickering flame core, flush at y = 0.
		base_sprite = AnimatedSprite2D.new()
		base_sprite.name = "BrazierBase"
		base_sprite.sprite_frames = base_frames
		base_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		base_sprite.offset = Vector2(0.0, -18.0)
		if base_frames.has_animation(&"idle"):
			base_sprite.play(&"idle")
			base_sprite.frame = int(absf(phase_offset) * 2.0) % maxi(1, base_frames.get_frame_count(&"idle"))
		holder.add_child(base_sprite)

		flame_sprite = AnimatedSprite2D.new()
		flame_sprite.name = "BrazierFlame"
		flame_sprite.sprite_frames = flame_frames
		flame_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		flame_sprite.offset = Vector2(0.0, -18.0)
		flame_sprite.light_mask = 0
		flame_sprite.material = LightTextureCache.get_unshaded_material()
		if flame_frames.has_animation(&"idle"):
			flame_sprite.play(&"idle")
			flame_sprite.frame = base_sprite.frame
		holder.add_child(flame_sprite)
	else:
		# Greybox stone pedestal + unshaded glowing flame core fallback (Floor 2 / Sunken Den).
		var stand: ColorRect = ColorRect.new()
		stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stand.size = Vector2(12.0, 14.0)
		stand.position = Vector2(-6.0, -14.0)
		stand.color = Color(0.26, 0.24, 0.28, 1.0)
		holder.add_child(stand)

		flame = ColorRect.new()
		flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flame.size = Vector2(8.0, 9.0)
		flame.position = Vector2(-4.0, -23.0)
		flame.color = col.lightened(0.25)
		flame.light_mask = 0
		flame.material = LightTextureCache.get_unshaded_material()
		holder.add_child(flame)

	var light: PointLight2D = PointLight2D.new()
	light.position = Vector2(0.0, -26.0)
	light.texture = LightTextureCache.get_radial_light()
	light.texture_scale = light_scale
	light.color = col
	light.energy = energy
	light.blend_mode = Light2D.BLEND_MODE_ADD
	light.range_item_cull_mask = 1
	holder.add_child(light)
	add_child(holder)

	var entry: BrazierEntry = BrazierEntry.new()
	entry.light = light
	entry.flame_rect = flame
	entry.base_sprite = base_sprite
	entry.flame_sprite = flame_sprite
	entry.world_x = world_pos.x
	var tex_half: float = float(light.texture.get_width()) * 0.5 if light.texture != null else 64.0
	# Exact radial light radius + 40px safety margin for pop-free culling at 0.75x-2.5x zoom.
	entry.cull_radius = tex_half * light_scale + 40.0
	entry.base_energy = energy
	entry.base_color = col
	entry.phase = phase_offset
	entry.is_boss_brazier = is_boss
	_braziers.append(entry)


func _spawn_static_glow(world_pos: Vector2, col: Color, energy: float, light_scale: float) -> void:
	var light: PointLight2D = PointLight2D.new()
	light.position = world_pos
	light.texture = LightTextureCache.get_radial_light()
	light.texture_scale = light_scale
	light.color = col
	light.energy = energy
	light.blend_mode = Light2D.BLEND_MODE_ADD
	light.range_item_cull_mask = 1
	add_child(light)

	var sg: StaticGlowEntry = StaticGlowEntry.new()
	sg.light = light
	sg.world_x = world_pos.x
	var tex_half: float = float(light.texture.get_width()) * 0.5 if light.texture != null else 64.0
	sg.cull_radius = tex_half * light_scale + 40.0
	_static_glows.append(sg)


func _mark_prompt_unshaded(prop_node: Node) -> void:
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	for rel_path: String in ["PromptLabel", "Visuals/PromptLabel", "Visuals/NameLabel"]:
		var lbl: Node = prop_node.get_node_or_null(rel_path)
		if lbl is CanvasItem:
			var ci: CanvasItem = lbl as CanvasItem
			ci.light_mask = 0
			ci.material = unshaded


func set_boss_phase_2(active: bool) -> void:
	if _disabled or _boss_phase2_active == active:
		return
	_boss_phase2_active = active
	if is_instance_valid(_micro_life_layer):
		_micro_life_layer.boss_phase2 = active


func _process(delta: float) -> void:
	if _disabled or _config == null:
		return
	var prof_t0: int = Time.get_ticks_usec() if DevDebugOverlay.perf_spike_logging_enabled else 0
	_time += delta

	var vp: Viewport = get_viewport()
	var cam: Camera2D = vp.get_camera_2d() if vp != null else null
	var has_cam: bool = cam != null
	var cam_pos: Vector2 = cam.global_position if has_cam else Vector2.ZERO
	var half_vis_w: float = 1200.0
	if has_cam and vp != null:
		half_vis_w = (vp.get_visible_rect().size.x * 0.5) / maxf(0.1, cam.zoom.x)

	# 1. Zoom-aware camera-frustum PointLight2D culling + brazier flicker (only active lights tick).
	var enabled_lights: int = 0
	var amp: float = _config.brazier_flicker_amp
	for b: BrazierEntry in _braziers:
		if not is_instance_valid(b.light):
			continue
		var in_view: bool = (not has_cam) or (absf(b.world_x - cam_pos.x) <= half_vis_w + b.cull_radius)
		if b.light.enabled != in_view:
			b.light.enabled = in_view
		if not in_view:
			continue
		enabled_lights += 1
		var flick: float = sin(_time * 6.4 + b.phase) * 0.6 + sin(_time * 13.7 + b.phase * 1.9) * 0.4
		var target_col: Color = _config.boss_phase2_color if (b.is_boss_brazier and _boss_phase2_active) else b.base_color
		var target_energy: float = (b.base_energy * 1.28) if (b.is_boss_brazier and _boss_phase2_active) else b.base_energy
		b.light.color = b.light.color.lerp(target_col, minf(1.0, 4.0 * delta))
		b.light.energy = maxf(0.1, target_energy * (1.0 + flick * amp))
		if is_instance_valid(b.flame_rect):
			b.flame_rect.color = b.light.color.lightened(0.28)
			b.flame_rect.size.y = 9.0 + flick * 2.0
			b.flame_rect.position.y = -14.0 - b.flame_rect.size.y
		if is_instance_valid(b.base_sprite) and is_instance_valid(b.flame_sprite):
			if b.flame_sprite.frame != b.base_sprite.frame:
				b.flame_sprite.frame = b.base_sprite.frame
			b.flame_sprite.frame_progress = b.base_sprite.frame_progress
			if b.is_boss_brazier and _boss_phase2_active:
				b.flame_sprite.modulate = b.light.color.lightened(0.22)
			else:
				var glow_boost: float = 0.94 + flick * 0.08
				b.flame_sprite.modulate = Color(glow_boost, glow_boost, glow_boost, 1.0)

	for sg: StaticGlowEntry in _static_glows:
		if not is_instance_valid(sg.light):
			continue
		var sg_in_view: bool = (not has_cam) or (absf(sg.world_x - cam_pos.x) <= half_vis_w + sg.cull_radius)
		if sg.light.enabled != sg_in_view:
			sg.light.enabled = sg_in_view
		if sg_in_view:
			enabled_lights += 1
	_active_light_count = enabled_lights

	# 2. Throttled 30 Hz frustum-culled ambient spore motes & micro-life embers/droplets (disabled on --bot clients).
	if not _bot_lightweight and (is_instance_valid(_mote_layer) or is_instance_valid(_micro_life_layer)):
		_mote_accum += delta
		if _mote_accum >= 0.0333:
			var step_dt: float = _mote_accum
			_mote_accum = 0.0
			var v_min: float = cam_pos.x - half_vis_w - 48.0
			var v_max: float = cam_pos.x + half_vis_w + 48.0
			if is_instance_valid(_mote_layer):
				_mote_layer.step_motes(step_dt, v_min, v_max)
			if is_instance_valid(_micro_life_layer):
				_micro_life_layer.step_micro_life(step_dt, v_min, v_max)

	# 3. Center-anchored single-quad parallax (runs at priority 100 after FollowCamera, zero 1-frame lag).
	if has_cam and not _parallax_sheets.is_empty():
		if cam_pos != _last_cam_pos:
			_last_cam_pos = cam_pos
			var dy: float = cam_pos.y + 48.0
			for pe: ParallaxSheetEntry in _parallax_sheets:
				if is_instance_valid(pe.node):
					pe.node.position = Vector2(cam_pos.x * pe.follow_x, dy * pe.follow_y)

	if prof_t0 > 0:
		DevDebugOverlay.record_atmosphere_usec(Time.get_ticks_usec() - prof_t0)
