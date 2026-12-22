class_name Floor01SetDressing
extends Node2D
## Client-only decorative environmental set dressing & animated wall torches for Floor 1 (Slice 0.15).
## Covers bidirectional -4544..5504 (10,048 px) span with zero collision shapes and zero extra PointLight2Ds.

const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const BANNER_PATH: String = "res://assets/sprites/props/prop_banner.png"
const CRATES_PATH: String = "res://assets/sprites/props/prop_crates.png"
const WEAPON_RACK_PATH: String = "res://assets/sprites/props/prop_weapon_rack.png"
const VAULT_CHAINS_PATH: String = "res://assets/sprites/props/prop_vault_chains.png"
const SPIDER_WEB_PATH: String = "res://assets/sprites/props/prop_spider_web.png"
const BOAR_DEBRIS_PATH: String = "res://assets/sprites/props/prop_boar_debris.png"
const PLATFORM_BRACE_PATH: String = "res://assets/sprites/props/prop_platform_brace.png"
const FLOOR_RUBBLE_PATH: String = "res://assets/sprites/props/prop_floor_rubble.png"

static var _tex_cache: Dictionary = {}


static func _get_tex(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D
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
	_tex_cache[res_path] = tex
	return tex


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		visible = false
		return
	z_index = -3
	_populate_sanctuary_hub()
	_populate_west_quarries()
	_populate_east_wing()
	_populate_wall_torches()


func _populate_sanctuary_hub() -> void:
	for bx: float in [-496.0, -310.0, -168.0, -52.0]:
		_add_static_prop(BANNER_PATH, Vector2(bx, -296.0), Vector2.ZERO, -2, false, Color(0.92, 0.92, 0.96, 1.0))

	_add_static_prop(CRATES_PATH, Vector2(-412.0, 0.0), Vector2(0.0, -14.0), 0, true)
	_add_static_prop(WEAPON_RACK_PATH, Vector2(-252.0, 0.0), Vector2(0.0, -16.0), 0, false)
	_add_static_prop(VAULT_CHAINS_PATH, Vector2(-72.0, 0.0), Vector2(0.0, -18.0), 0, false)
	# Workshop Loft (y = -128) & Upper Guild Trainer Gallery (y = -224) timber support brackets.
	_add_static_prop(PLATFORM_BRACE_PATH, Vector2(-566.0, -118.0), Vector2(0.0, 12.0), -1, false)
	_add_static_prop(PLATFORM_BRACE_PATH, Vector2(-10.0, -118.0), Vector2(0.0, 12.0), -1, true)
	_add_static_prop(PLATFORM_BRACE_PATH, Vector2(-566.0, -214.0), Vector2(0.0, 12.0), -1, false)
	_add_static_prop(PLATFORM_BRACE_PATH, Vector2(-10.0, -214.0), Vector2(0.0, 12.0), -1, true)


func _populate_west_quarries() -> void:
	# Abandoned mining crates & weathered banners across Western Quarries, Collapsed Shaft, & Foreman's Outpost.
	_add_static_prop(CRATES_PATH, Vector2(-1624.0, -96.0), Vector2(0.0, -14.0), 0, true)
	_add_static_prop(CRATES_PATH, Vector2(-2076.0, -64.0), Vector2(0.0, -14.0), 0, false)
	_add_static_prop(CRATES_PATH, Vector2(-3824.0, -96.0), Vector2(0.0, -14.0), 0, true)
	_add_static_prop(WEAPON_RACK_PATH, Vector2(-3956.0, -96.0), Vector2(0.0, -16.0), 0, false)
	_add_static_prop(BANNER_PATH, Vector2(-3888.0, -188.0), Vector2.ZERO, -2, false, Color(0.86, 0.84, 0.82, 0.88))
	_add_static_prop(CRATES_PATH, Vector2(-4336.0, -64.0), Vector2(0.0, -14.0), 0, false)

	# Spider webs & Boar camp debris across West Wing camps.
	_add_static_prop(SPIDER_WEB_PATH, Vector2(-944.0, -64.0), Vector2(0.0, 16.0), -1, true, Color(0.88, 0.90, 0.96, 0.76))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(-1184.0, -182.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.72))
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(-1672.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(-1808.0, 0.0), Vector2(0.0, -8.0), 0, true)
	_add_static_prop(SPIDER_WEB_PATH, Vector2(-2596.0, -182.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.76))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(-2768.0, -182.0), Vector2(0.0, 16.0), -1, true, Color(0.88, 0.90, 0.96, 0.72))
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(-3360.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(-3504.0, 0.0), Vector2(0.0, -8.0), 0, true)

	# Timber support brackets under West Wing mine overpass, ore-cart trestles, & deep Assay Loft.
	var west_braces: Array = [
		[Vector2(-1782.0, -182.0), false],
		[Vector2(-1162.0, -182.0), true],
		[Vector2(-1974.0, -182.0), false],
		[Vector2(-1866.0, -182.0), true],
		[Vector2(-2230.0, -214.0), false],
		[Vector2(-2058.0, -214.0), true],
		[Vector2(-2998.0, -182.0), false],
		[Vector2(-2442.0, -182.0), true],
		[Vector2(-3510.0, -182.0), false],
		[Vector2(-3082.0, -182.0), true],
		[Vector2(-4534.0, -214.0), false],
		[Vector2(-4362.0, -214.0), true],
	]
	for b_entry: Variant in west_braces:
		var bpair: Array = b_entry as Array
		_add_static_prop(PLATFORM_BRACE_PATH, bpair[0] as Vector2, Vector2(0.0, 12.0), -1, bool(bpair[1]))

	var west_rubble: Array[float] = [-620.0, -900.0, -1216.0, -1420.0, -1872.0, -2448.0, -2880.0, -3216.0, -3696.0, -4256.0]
	for idx: int in range(west_rubble.size()):
		_add_static_prop(FLOOR_RUBBLE_PATH, Vector2(west_rubble[idx], 0.0), Vector2(0.0, -5.0), 0, idx % 2 == 1)


func _populate_east_wing() -> void:
	_add_static_prop(SPIDER_WEB_PATH, Vector2(268.0, -48.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.78))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(528.0, -118.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.72))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(1748.0, -118.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.78))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(1960.0, -214.0), Vector2(0.0, 16.0), -1, true, Color(0.88, 0.90, 0.96, 0.74))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(3232.0, -118.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.76))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(3540.0, -214.0), Vector2(0.0, 16.0), -1, true, Color(0.88, 0.90, 0.96, 0.72))

	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(1184.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(1332.0, 0.0), Vector2(0.0, -8.0), 0, true)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(2396.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(2544.0, 0.0), Vector2(0.0, -8.0), 0, true)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(4080.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(4240.0, 0.0), Vector2(0.0, -8.0), 0, true)

	_add_static_prop(CRATES_PATH, Vector2(822.0, 0.0), Vector2(0.0, -14.0), 0, false)
	_add_static_prop(CRATES_PATH, Vector2(5124.0, 0.0), Vector2(0.0, -14.0), 0, true)
	_add_static_prop(BANNER_PATH, Vector2(5284.0, -116.0), Vector2.ZERO, -2, false, Color(0.88, 0.92, 0.98, 0.92))
	_add_static_prop(BANNER_PATH, Vector2(3148.0, -116.0), Vector2.ZERO, -2, true, Color(0.84, 0.88, 0.94, 0.85))

	var brace_specs: Array = [
		[Vector2(522.0, -118.0), false],
		[Vector2(950.0, -118.0), true],
		[Vector2(1098.0, -118.0), false],
		[Vector2(1398.0, -118.0), true],
		[Vector2(1578.0, -118.0), false],
		[Vector2(1846.0, -118.0), true],
		[Vector2(1002.0, -214.0), false],
		[Vector2(1462.0, -214.0), true],
		[Vector2(1578.0, -214.0), false],
		[Vector2(2166.0, -214.0), true],
		[Vector2(2250.0, -182.0), false],
		[Vector2(2486.0, -182.0), true],
		[Vector2(3082.0, -214.0), false],
		[Vector2(3766.0, -214.0), true],
		[Vector2(3210.0, -118.0), false],
		[Vector2(3574.0, -118.0), true],
		[Vector2(3946.0, -214.0), false],
		[Vector2(4470.0, -214.0), true],
		[Vector2(4554.0, -278.0), false],
		[Vector2(4758.0, -278.0), true],
	]
	for b_entry: Variant in brace_specs:
		var bpair: Array = b_entry as Array
		_add_static_prop(PLATFORM_BRACE_PATH, bpair[0] as Vector2, Vector2(0.0, 12.0), -1, bool(bpair[1]))

	var rubble_xs: Array[float] = [-28.0, 128.0, 480.0, 956.0, 1440.0, 1696.0, 2040.0, 2320.0, 2612.0, 2972.0, 3616.0, 3968.0, 4592.0, 5072.0]
	for idx: int in range(rubble_xs.size()):
		_add_static_prop(FLOOR_RUBBLE_PATH, Vector2(rubble_xs[idx], 0.0), Vector2(0.0, -5.0), 0, idx % 2 == 1)


func _populate_wall_torches() -> void:
	var base_tex: Texture2D = _get_tex(TORCH_BASE_PATH)
	var flame_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_FLAME_PATH)
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_halo_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()

	var torch_positions: Array[Vector2] = [
		Vector2(-4448.0, -204.0),
		Vector2(-3952.0, -168.0),
		Vector2(-3824.0, -168.0),
		Vector2(-3040.0, -148.0),
		Vector2(-2496.0, -228.0),
		Vector2(-2144.0, -196.0),
		Vector2(-1512.0, -172.0),
		Vector2(-1320.0, -228.0),
		Vector2(-608.0, -96.0),
		Vector2(-560.0, -96.0),
		Vector2(-320.0, -86.0),
		Vector2(-168.0, -86.0),
		Vector2(-424.0, -292.0),
		Vector2(-200.0, -292.0),
		Vector2(-16.0, -96.0),
		Vector2(34.0, -96.0),
		Vector2(820.0, -76.0),
		Vector2(1018.0, -260.0),
		Vector2(1510.0, -76.0),
		Vector2(2118.0, -260.0),
		Vector2(2880.0, -76.0),
		Vector2(3104.0, -260.0),
		Vector2(3824.0, -168.0),
		Vector2(4420.0, -260.0),
		Vector2(5136.0, -76.0),
		Vector2(5312.0, -76.0),
	]

	for i: int in range(torch_positions.size()):
		var pos: Vector2 = torch_positions[i]
		var holder: Node2D = Node2D.new()
		holder.name = "WallTorch_%d" % i
		holder.position = pos
		holder.z_index = -1

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.name = "AdditiveHalo"
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -6.0)
			halo.scale = Vector2(0.95, 0.95)
			halo.modulate = Color(1.0, 0.62, 0.24, 0.24)
			halo.light_mask = 0
			halo.material = add_halo_mat
			holder.add_child(halo)

		if base_tex != null:
			var base_spr: Sprite2D = Sprite2D.new()
			base_spr.name = "TorchBracket"
			base_spr.texture = base_tex
			base_spr.centered = true
			base_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			base_spr.light_mask = 1
			base_spr.material = null
			holder.add_child(base_spr)

		if flame_frames != null:
			var fl_spr: AnimatedSprite2D = AnimatedSprite2D.new()
			fl_spr.name = "TorchFlame"
			fl_spr.sprite_frames = flame_frames
			fl_spr.centered = true
			fl_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			fl_spr.light_mask = 0
			fl_spr.material = unshaded
			if flame_frames.has_animation(&"idle"):
				fl_spr.play(&"idle")
				fl_spr.frame = i % maxi(1, flame_frames.get_frame_count(&"idle"))
			holder.add_child(fl_spr)

		add_child(holder)


func _add_static_prop(
	tex_path: String,
	pos: Vector2,
	offset_px: Vector2,
	rel_z: int = 0,
	flip_x: bool = false,
	tint: Color = Color.WHITE
) -> void:
	var tex: Texture2D = _get_tex(tex_path)
	if tex == null:
		return
	var spr: Sprite2D = Sprite2D.new()
	spr.texture = tex
	spr.position = pos
	spr.offset = offset_px
	spr.centered = true
	spr.flip_h = flip_x
	spr.z_index = rel_z
	spr.modulate = tint
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.light_mask = 1
	spr.material = null
	add_child(spr)
