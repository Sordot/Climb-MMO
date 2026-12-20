class_name Floor04SetDressing
extends Node2D
## Client-only overgrown fungal cavern set dressing for Bidirectional 10,176 px Floor 4: Fungal Wilds (Slice 0.18).
## Covers -5120..5056 with shaded bases (light_mask = 1), unshaded bioluminescent mushroom/flame overlays &
## shared additive halos (light_mask = 0, LIGHT_MODE_UNSHADED), zero collision shapes, and 0 extra PointLight2Ds.

const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const SHROOM_BASE_PATH: String = "res://assets/sprites/props/prop_giant_mushroom_base.png"
const SHROOM_GLOW_PATH: String = "res://assets/sprites/props/prop_giant_mushroom_glow.png"
const VINES_PATH: String = "res://assets/sprites/props/prop_hanging_vines.png"
const MOSS_CLUMP_PATH: String = "res://assets/sprites/props/prop_moss_clump.png"
const BOAR_DEBRIS_PATH: String = "res://assets/sprites/props/prop_boar_debris.png"
const CRATES_PATH: String = "res://assets/sprites/props/prop_crates.png"
const BRACE_PATH: String = "res://assets/sprites/props/prop_platform_brace.png"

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
	_populate_mushrooms()
	_populate_flora_and_debris()
	_populate_braces()
	_populate_wall_torches()


func _populate_mushrooms() -> void:
	var base_tex: Texture2D = _get_tex(SHROOM_BASE_PATH)
	var glow_tex: Texture2D = _get_tex(SHROOM_GLOW_PATH)
	if base_tex == null:
		return
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()

	var placements: Array = [
		# Far West Wing: Ancient Mycelium Hollow
		[Vector2(-4960.0, -96.0), false],
		[Vector2(-4624.0, 0.0), true],
		[Vector2(-3920.0, 0.0), false],
		[Vector2(-3312.0, -96.0), true],
		[Vector2(-2960.0, 0.0), false],
		[Vector2(-2368.0, 0.0), true],
		# Near West Wing: Weeping Root Grotto
		[Vector2(-2080.0, -96.0), false],
		[Vector2(-1944.0, -96.0), true],
		[Vector2(-1280.0, -192.0), true],
		[Vector2(-1104.0, 0.0), false],
		[Vector2(-608.0, 0.0), true],
		# Central Hub & Mid-East Canopy / Causeway
		[Vector2(-416.0, 0.0), false],
		[Vector2(-60.0, 0.0), true],
		[Vector2(384.0, -192.0), false],
		[Vector2(768.0, -288.0), true],
		[Vector2(1196.0, 0.0), false],
		[Vector2(1624.0, 0.0), true],
		[Vector2(1800.0, -224.0), false],
		[Vector2(2288.0, 0.0), true],
		# Far East Wing: Sunlit Root Threshold
		[Vector2(2848.0, -64.0), false],
		[Vector2(3168.0, 0.0), true],
		[Vector2(3904.0, -224.0), false],
		[Vector2(4432.0, -64.0), false],
		[Vector2(4848.0, 0.0), true],
	]
	for p_val: Variant in placements:
		var p: Array = p_val as Array
		var pos: Vector2 = p[0] as Vector2
		var flip_x: bool = bool(p[1])
		var is_sunlit: bool = pos.x >= 4350.0
		var holder: Node2D = Node2D.new()
		holder.position = pos
		holder.z_index = 0

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -24.0)
			halo.scale = Vector2(0.70, 0.70)
			halo.modulate = Color(0.68, 0.96, 0.56, 0.18) if is_sunlit else Color(0.28, 0.88, 0.72, 0.16)
			halo.light_mask = 0
			halo.material = add_mat
			holder.add_child(halo)

		var base_spr: Sprite2D = Sprite2D.new()
		base_spr.texture = base_tex
		base_spr.centered = true
		base_spr.offset = Vector2(0.0, -21.0)
		base_spr.flip_h = flip_x
		base_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		base_spr.light_mask = 1
		holder.add_child(base_spr)

		if glow_tex != null:
			var glow_spr: Sprite2D = Sprite2D.new()
			glow_spr.texture = glow_tex
			glow_spr.centered = true
			glow_spr.offset = Vector2(0.0, -21.0)
			glow_spr.flip_h = flip_x
			glow_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			glow_spr.light_mask = 0
			glow_spr.material = unshaded
			holder.add_child(glow_spr)

		add_child(holder)


func _populate_flora_and_debris() -> void:
	var moss_spots: Array[Vector2] = [
		Vector2(-4912.0, -96.0),
		Vector2(-4512.0, 0.0),
		Vector2(-4032.0, 0.0),
		Vector2(-3456.0, -96.0),
		Vector2(-2752.0, 0.0),
		Vector2(-2240.0, 0.0),
		Vector2(-2032.0, -96.0),
		Vector2(-1632.0, 0.0),
		Vector2(-1280.0, 0.0),
		Vector2(-980.0, 0.0),
		Vector2(-528.0, 0.0),
		Vector2(-310.0, 0.0),
		Vector2(-160.0, 0.0),
		Vector2(88.0, 0.0),
		Vector2(544.0, 0.0),
		Vector2(896.0, 0.0),
		Vector2(1260.0, 0.0),
		Vector2(1696.0, 0.0),
		Vector2(2040.0, 0.0),
		Vector2(2464.0, 0.0),
		Vector2(3040.0, 0.0),
		Vector2(3712.0, 0.0),
		Vector2(4320.0, 0.0),
		Vector2(4768.0, 0.0),
	]
	for i: int in range(moss_spots.size()):
		_add_prop(MOSS_CLUMP_PATH, moss_spots[i], Vector2(0.0, -6.0), 1, i % 2 == 1)

	# Hanging weeping vines across both West Hollow/Grotto shelves and East Canopy/Sunlit Gallery.
	var vine_spots: Array[Vector2] = [
		Vector2(-4992.0, -246.0),
		Vector2(-4864.0, -246.0),
		Vector2(-4672.0, -182.0),
		Vector2(-4512.0, -182.0),
		Vector2(-1792.0, -118.0),
		Vector2(-1600.0, -118.0),
		Vector2(-1488.0, -182.0),
		Vector2(-1248.0, -182.0),
		Vector2(-1088.0, -182.0),
		Vector2(368.0, -86.0),
		Vector2(504.0, -86.0),
		Vector2(304.0, -182.0),
		Vector2(672.0, -182.0),
		Vector2(864.0, -182.0),
		Vector2(744.0, -278.0),
		Vector2(1624.0, -214.0),
		Vector2(1904.0, -214.0),
		Vector2(2144.0, -214.0),
		Vector2(1824.0, -310.0),
		Vector2(3328.0, -118.0),
		Vector2(3504.0, -118.0),
		Vector2(3712.0, -214.0),
		Vector2(3984.0, -214.0),
		Vector2(4048.0, -278.0),
	]
	for i: int in range(vine_spots.size()):
		_add_prop(VINES_PATH, vine_spots[i], Vector2(0.0, 20.0), -1, i % 2 == 0)

	# Field NPC camp supplies (Root-Seer Senna's terrace & Prospector Bram's refuge).
	_add_prop(CRATES_PATH, Vector2(-3368.0, -96.0), Vector2(0.0, -14.0), 0, false)
	_add_prop(CRATES_PATH, Vector2(1508.0, -96.0), Vector2(0.0, -14.0), 0, true)

	# Scattered rocky golem/beetle rubble across wilds.
	var rubble_spots: Array[Vector2] = [
		Vector2(-4720.0, 0.0),
		Vector2(-2576.0, 0.0),
		Vector2(-944.0, 0.0),
		Vector2(624.0, 0.0),
		Vector2(2016.0, 0.0),
		Vector2(4224.0, 0.0),
	]
	for i: int in range(rubble_spots.size()):
		_add_prop(BOAR_DEBRIS_PATH, rubble_spots[i], Vector2(0.0, -8.0), 0, i % 2 == 1)


func _populate_braces() -> void:
	var brace_spots: Array = [
		[Vector2(-5072.0, -246.0), false],
		[Vector2(-4816.0, -246.0), true],
		[Vector2(-4720.0, -182.0), false],
		[Vector2(-4496.0, -182.0), true],
		[Vector2(-1840.0, -118.0), false],
		[Vector2(-1552.0, -118.0), true],
		[Vector2(3248.0, -118.0), false],
		[Vector2(3536.0, -118.0), true],
		[Vector2(3600.0, -214.0), false],
		[Vector2(4144.0, -214.0), true],
		[Vector2(3952.0, -278.0), false],
		[Vector2(4144.0, -278.0), true],
	]
	for b_val: Variant in brace_spots:
		var b: Array = b_val as Array
		_add_prop(BRACE_PATH, b[0] as Vector2, Vector2(0.0, 8.0), 0, bool(b[1]))


func _populate_wall_torches() -> void:
	var base_tex: Texture2D = _get_tex(TORCH_BASE_PATH)
	var flame_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_FLAME_PATH)
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()

	var torch_positions: Array[Vector2] = [
		Vector2(-4992.0, -160.0),
		Vector2(-4544.0, -88.0),
		Vector2(-3504.0, -160.0),
		Vector2(-3344.0, -160.0),
		Vector2(-2624.0, -88.0),
		Vector2(-1964.0, -168.0),
		Vector2(-1140.0, -220.0),
		Vector2(-480.0, -96.0),
		Vector2(-424.0, -96.0),
		Vector2(-192.0, -84.0),
		Vector2(-16.0, -96.0),
		Vector2(640.0, -88.0),
		Vector2(1424.0, -168.0),
		Vector2(1496.0, -168.0),
		Vector2(2208.0, -88.0),
		Vector2(2784.0, -128.0),
		Vector2(3648.0, -88.0),
		Vector2(4512.0, -128.0),
		Vector2(4848.0, -88.0),
		Vector2(5008.0, -88.0),
	]
	for i: int in range(torch_positions.size()):
		var pos: Vector2 = torch_positions[i]
		var is_floor5_gate: bool = pos.x >= 4800.0
		var holder: Node2D = Node2D.new()
		holder.position = pos
		holder.z_index = -1

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -6.0)
			halo.scale = Vector2(0.88, 0.88)
			halo.modulate = Color(0.76, 0.96, 0.56, 0.24) if is_floor5_gate else Color(1.0, 0.62, 0.28, 0.22)
			halo.light_mask = 0
			halo.material = add_mat
			holder.add_child(halo)

		if base_tex != null:
			var b: Sprite2D = Sprite2D.new()
			b.texture = base_tex
			b.centered = true
			b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			b.light_mask = 1
			holder.add_child(b)

		if flame_frames != null:
			var fl: AnimatedSprite2D = AnimatedSprite2D.new()
			fl.sprite_frames = flame_frames
			fl.centered = true
			fl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			fl.light_mask = 0
			fl.material = unshaded
			if is_floor5_gate:
				fl.modulate = Color(0.86, 1.0, 0.72, 1.0)
			if flame_frames.has_animation(&"idle"):
				fl.play(&"idle")
				fl.frame = i % maxi(1, flame_frames.get_frame_count(&"idle"))
			holder.add_child(fl)

		add_child(holder)


func _add_prop(
	tex_path: String,
	pos: Vector2,
	offset_px: Vector2,
	rel_z: int,
	flip_x: bool,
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
	add_child(spr)
