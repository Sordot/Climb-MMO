class_name FloorAtmosphereLayer
extends Node2D
## Client-only Plato's Cave lighting, parallax cavern silhouette, and ambient spore mote layer.
## Never instantiated on --headless servers or inside server SubViewport physics worlds.
## Cavern parallax layers are modular children designed for 1-for-1 LibreSprite parallax swaps.

class BrazierEntry extends RefCounted:
	var light: PointLight2D = null
	var flame_rect: ColorRect = null
	var base_energy: float = 0.8
	var base_color: Color = Color.WHITE
	var phase: float = 0.0
	var is_boss_brazier: bool = false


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
	var _motes: Array[Dictionary] = []

	func init_motes(seed_val: int, count: int = 30) -> void:
		_motes.clear()
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val + 777
		for i: int in range(count):
			_motes.append({
				"x": rng.randf_range(min_x, max_x),
				"y": rng.randf_range(-340.0, -10.0),
				"vx": rng.randf_range(-8.0, 8.0),
				"vy": rng.randf_range(-10.0, -3.0),
				"sz": 2.0 if (i % 3 != 0) else 3.0,
				"phase": rng.randf_range(0.0, TAU),
			})

	func step_motes(delta: float) -> void:
		for m: Dictionary in _motes:
			m["phase"] = float(m["phase"]) + delta * 1.4
			m["x"] = float(m["x"]) + (float(m["vx"]) + sin(float(m["phase"])) * 4.0) * delta
			m["y"] = float(m["y"]) + float(m["vy"]) * delta
			if float(m["y"]) < -360.0:
				m["y"] = -8.0
			if float(m["x"]) < min_x:
				m["x"] = max_x
			elif float(m["x"]) > max_x:
				m["x"] = min_x
		queue_redraw()

	func _draw() -> void:
		for m: Dictionary in _motes:
			var a: float = mote_color.a * (0.55 + 0.45 * sin(float(m["phase"]) * 1.3))
			var col: Color = Color(mote_color.r, mote_color.g, mote_color.b, a)
			var sz: float = float(m["sz"])
			draw_rect(Rect2(Vector2(float(m["x"]), float(m["y"])), Vector2(sz, sz)), col, true)


var _config: FloorAtmosphereConfig = null
var _canvas_modulate: CanvasModulate = null
var _braziers: Array[BrazierEntry] = []
var _mote_layer: AmbientMoteLayer = null
var _time: float = 0.0
var _boss_phase2_active: bool = false
var _disabled: bool = false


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
		bg_rect.material = LightTextureCache.get_unshaded_material()

	# 1. Global Plato's Cave CanvasModulate ambient light.
	_canvas_modulate = CanvasModulate.new()
	_canvas_modulate.name = "CavernAmbientModulate"
	_canvas_modulate.color = cfg.ambient_color
	add_child(_canvas_modulate)

	# 2. Modular Parallax2D cavern depth layers (unshaded pre-calibrated tones so CanvasModulate never crushes them to black).
	_build_parallax_layer("CavernParallaxFar", Vector2(0.18, 0.10), -24, bounds.x - 420.0, bounds.y + 420.0, cfg.parallax_far_color, 250.0, cfg.cavern_seed, true)
	_build_parallax_layer("CavernParallaxMid", Vector2(0.40, 0.22), -16, bounds.x - 360.0, bounds.y + 360.0, cfg.parallax_mid_color, 190.0, cfg.cavern_seed + 37, false)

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

	for gnode: GatheringNode in floor_node.get_gathering_nodes():
		var is_moss: bool = gnode.config != null and gnode.config.profession_id == "botany"
		var ncol: Color = gnode.config.node_color if gnode.config != null else Color(0.32, 0.96, 0.78, 1.0)
		_spawn_static_glow(gnode.global_position + Vector2(0.0, -14.0), ncol, 0.55 if is_moss else 0.30, 1.8 if is_moss else 1.2)
		_mark_prompt_unshaded(gnode)

	# 5. Drifting ambient cave dust / spore motes (unshaded, subtle low alpha).
	_mote_layer = AmbientMoteLayer.new()
	_mote_layer.name = "AmbientMotes"
	_mote_layer.z_index = 6
	_mote_layer.min_x = bounds.x - 100.0
	_mote_layer.max_x = bounds.y + 100.0
	_mote_layer.mote_color = cfg.mote_color
	_mote_layer.material = LightTextureCache.get_unshaded_material()
	_mote_layer.init_motes(cfg.cavern_seed, 30)
	add_child(_mote_layer)


func _build_parallax_layer(
	node_name: String,
	scroll_scale_vec: Vector2,
	target_z: int,
	min_x: float,
	max_x: float,
	col: Color,
	spacing: float,
	seed_val: int,
	is_far: bool
) -> void:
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
	draw_node.material = LightTextureCache.get_unshaded_material()
	p2d.add_child(draw_node)
	add_child(p2d)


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

	# Greybox stone pedestal + unshaded glowing flame core (swappable for animated brazier sprite).
	var stand: ColorRect = ColorRect.new()
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.size = Vector2(12.0, 14.0)
	stand.position = Vector2(-6.0, -14.0)
	stand.color = Color(0.26, 0.24, 0.28, 1.0)
	holder.add_child(stand)

	var flame: ColorRect = ColorRect.new()
	flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flame.size = Vector2(8.0, 9.0)
	flame.position = Vector2(-4.0, -23.0)
	flame.color = col.lightened(0.25)
	flame.material = LightTextureCache.get_unshaded_material()
	holder.add_child(flame)

	var light: PointLight2D = PointLight2D.new()
	light.position = Vector2(0.0, -24.0)
	light.texture = LightTextureCache.get_radial_light()
	light.texture_scale = light_scale
	light.color = col
	light.energy = energy
	light.blend_mode = Light2D.BLEND_MODE_ADD
	holder.add_child(light)
	add_child(holder)

	var entry: BrazierEntry = BrazierEntry.new()
	entry.light = light
	entry.flame_rect = flame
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
	add_child(light)


func _mark_prompt_unshaded(prop_node: Node) -> void:
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	for rel_path: String in ["PromptLabel", "Visuals/PromptLabel", "Visuals/NameLabel"]:
		var lbl: Node = prop_node.get_node_or_null(rel_path)
		if lbl is CanvasItem:
			(lbl as CanvasItem).material = unshaded


func set_boss_phase_2(active: bool) -> void:
	if _disabled or _boss_phase2_active == active:
		return
	_boss_phase2_active = active


func _process(delta: float) -> void:
	if _disabled or _config == null:
		return
	_time += delta
	var amp: float = _config.brazier_flicker_amp
	for b: BrazierEntry in _braziers:
		if not is_instance_valid(b.light):
			continue
		var flick: float = sin(_time * 6.4 + b.phase) * 0.6 + sin(_time * 13.7 + b.phase * 1.9) * 0.4
		var target_col: Color = _config.boss_phase2_color if (b.is_boss_brazier and _boss_phase2_active) else b.base_color
		var target_energy: float = (b.base_energy * 1.28) if (b.is_boss_brazier and _boss_phase2_active) else b.base_energy
		b.light.color = b.light.color.lerp(target_col, minf(1.0, 4.0 * delta))
		b.light.energy = maxf(0.1, target_energy * (1.0 + flick * amp))
		if is_instance_valid(b.flame_rect):
			b.flame_rect.color = b.light.color.lightened(0.28)
			b.flame_rect.size.y = 9.0 + flick * 2.0
			b.flame_rect.position.y = -14.0 - b.flame_rect.size.y

	if is_instance_valid(_mote_layer):
		_mote_layer.step_motes(delta)
