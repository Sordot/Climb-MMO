class_name Floor03SetDressing
extends Node2D
## Client-only crystalline obsidian set dressing for Bidirectional Floor 3: Obsidian Vein (Slice 0.17).
## Covers -5120..5056 with shaded basalt bases (light_mask = 1), unshaded glowing violet crystal overlays
## & shared additive halos (light_mask = 0, LIGHT_MODE_UNSHADED), zero collision shapes, and 0 extra PointLight2Ds.

const CRYSTAL_BASE_PATH: String = "res://assets/sprites/props/prop_violet_crystal_base.png"
const CRYSTAL_GLOW_PATH: String = "res://assets/sprites/props/prop_violet_crystal_glow.png"
const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const CRATES_PATH: String = "res://assets/sprites/props/prop_crates.png"
const BRACE_PATH: String = "res://assets/sprites/props/prop_platform_brace.png"
const BOAR_DEBRIS_PATH: String = "res://assets/sprites/props/prop_boar_debris.png"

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
	_populate_violet_crystals()
	_populate_camp_and_props()
	_populate_braces()
	_populate_wall_torches()


func _populate_violet_crystals() -> void:
	var base_tex: Texture2D = _get_tex(CRYSTAL_BASE_PATH)
	var glow_tex: Texture2D = _get_tex(CRYSTAL_GLOW_PATH)
	if base_tex == null:
		return
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()

	# 18 crystalline outcrops echoing Stoneback Matriarch's dorsal spines, culminating in twin flanking
	# violet spires around the relocated EnterSunkenDen fissure at x = 4688! (Zero extra PointLight2Ds.)
	var crystal_spots: Array = [
		[Vector2(-4928.0, -96.0), false, 1.0],
		[Vector2(-4592.0, 0.0), true, 1.0],
		[Vector2(-3968.0, 0.0), false, 1.0],
		[Vector2(-3360.0, -96.0), true, 1.0],
		[Vector2(-2880.0, 0.0), false, 1.0],
		[Vector2(-2144.0, -64.0), false, 1.0],
		[Vector2(-1504.0, 0.0), true, 1.0],
		[Vector2(-784.0, -64.0), false, 1.0],
		[Vector2(-432.0, 0.0), false, 1.0],
		[Vector2(16.0, 0.0), true, 1.0],
		[Vector2(832.0, -64.0), false, 1.0],
		[Vector2(1472.0, 0.0), true, 1.0],
		[Vector2(1936.0, -64.0), false, 1.0],
		[Vector2(2624.0, 0.0), true, 1.0],
		[Vector2(3424.0, -64.0), false, 1.0],
		[Vector2(4000.0, 0.0), true, 1.0],
		# Dramatic twin flanking violet crystal clusters framing EnterSunkenDen (4688, 0):
		[Vector2(4608.0, 0.0), false, 1.0],
		[Vector2(4768.0, 0.0), true, 1.0],
	]

	for entry_val: Variant in crystal_spots:
		var entry: Array = entry_val as Array
		var pos: Vector2 = entry[0] as Vector2
		var flip_x: bool = bool(entry[1])

		var holder: Node2D = Node2D.new()
		holder.position = pos
		holder.z_index = 1

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -18.0)
			halo.scale = Vector2(0.56, 0.56)
			halo.modulate = Color(0.76, 0.34, 0.98, 0.22)
			halo.light_mask = 0
			halo.material = add_mat
			holder.add_child(halo)

		var base_spr: Sprite2D = Sprite2D.new()
		base_spr.texture = base_tex
		base_spr.offset = Vector2(0.0, -18.0)
		base_spr.flip_h = flip_x
		base_spr.centered = true
		base_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		base_spr.light_mask = 1
		holder.add_child(base_spr)

		if glow_tex != null:
			var glow_spr: Sprite2D = Sprite2D.new()
			glow_spr.texture = glow_tex
			glow_spr.offset = Vector2(0.0, -18.0)
			glow_spr.flip_h = flip_x
			glow_spr.centered = true
			glow_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			glow_spr.light_mask = 0
			glow_spr.material = unshaded
			holder.add_child(glow_spr)

		add_child(holder)


func _populate_camp_and_props() -> void:
	# Assayer Kael's Obsidian Camp crates, Miner Dobb's ledge supplies, Captain Rhen's threshold gear.
	var crate_spots: Array[Vector2] = [
		Vector2(-176.0, 0.0),
		Vector2(-76.0, 0.0),
		Vector2(-3412.0, -96.0),
		Vector2(-3524.0, -96.0),
		Vector2(4368.0, 0.0),
		Vector2(4476.0, 0.0),
		Vector2(4880.0, 0.0),
	]
	for i: int in range(crate_spots.size()):
		_add_prop(CRATES_PATH, crate_spots[i], Vector2(0.0, -14.0), 1, i % 2 == 1)

	var debris_spots: Array[Vector2] = [
		Vector2(-4704.0, 0.0),
		Vector2(-2496.0, 0.0),
		Vector2(-1152.0, 0.0),
		Vector2(672.0, 0.0),
		Vector2(2848.0, 0.0),
		Vector2(3712.0, 0.0),
	]
	for i: int in range(debris_spots.size()):
		_add_prop(BOAR_DEBRIS_PATH, debris_spots[i], Vector2(0.0, -10.0), 1, i % 2 == 1)


func _populate_braces() -> void:
	var brace_spots: Array = [
		[Vector2(-1232.0, -118.0), false],
		[Vector2(-880.0, -118.0), true],
		[Vector2(-2768.0, -118.0), false],
		[Vector2(-2416.0, -118.0), true],
		[Vector2(-2672.0, -214.0), false],
		[Vector2(-2128.0, -214.0), true],
		[Vector2(-4848.0, -118.0), false],
		[Vector2(-4624.0, -118.0), true],
		[Vector2(-4720.0, -182.0), false],
		[Vector2(-4496.0, -182.0), true],
		[Vector2(-5072.0, -246.0), false],
		[Vector2(-4816.0, -246.0), true],
		[Vector2(400.0, -118.0), false],
		[Vector2(752.0, -118.0), true],
		[Vector2(2064.0, -118.0), false],
		[Vector2(2352.0, -118.0), true],
		[Vector2(2352.0, -214.0), false],
		[Vector2(2768.0, -214.0), true],
		[Vector2(2864.0, -214.0), false],
		[Vector2(3376.0, -214.0), true],
		[Vector2(2928.0, -278.0), false],
		[Vector2(3088.0, -278.0), true],
		[Vector2(3472.0, -118.0), false],
		[Vector2(3824.0, -118.0), true],
	]
	for b_val: Variant in brace_spots:
		var b: Array = b_val as Array
		_add_prop(BRACE_PATH, b[0] as Vector2, Vector2(0.0, 8.0), 0, bool(b[1]))


func _populate_wall_torches() -> void:
	var base_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_BASE_PATH)
	var flame_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_FLAME_PATH)
	if base_frames == null:
		return
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()

	# 22 decorative wall sconces across -5120..5056 (zero extra PointLight2Ds!).
	var torch_positions: Array[Vector2] = [
		Vector2(-4992.0, -160.0),
		Vector2(-4544.0, -88.0),
		Vector2(-4160.0, -88.0),
		Vector2(-3552.0, -160.0),
		Vector2(-3376.0, -160.0),
		Vector2(-2880.0, -88.0),
		Vector2(-2304.0, -88.0),
		Vector2(-1984.0, -128.0),
		Vector2(-1408.0, -88.0),
		Vector2(-736.0, -128.0),
		Vector2(-416.0, -88.0),
		Vector2(-32.0, -88.0),
		Vector2(448.0, -88.0),
		Vector2(896.0, -128.0),
		Vector2(1744.0, -128.0),
		Vector2(2400.0, -88.0),
		Vector2(2880.0, -88.0),
		Vector2(3200.0, -88.0),
		Vector2(3680.0, -88.0),
		Vector2(4320.0, -88.0),
		Vector2(4560.0, -88.0),
		Vector2(4912.0, -88.0),
	]

	for i: int in range(torch_positions.size()):
		var holder: Node2D = Node2D.new()
		holder.position = torch_positions[i]
		holder.z_index = 1

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -8.0)
			halo.scale = Vector2(0.60, 0.60)
			halo.modulate = Color(0.95, 0.62, 0.42, 0.20)
			halo.light_mask = 0
			halo.material = add_mat
			holder.add_child(halo)

		var base_spr: AnimatedSprite2D = AnimatedSprite2D.new()
		base_spr.sprite_frames = base_frames
		base_spr.centered = true
		base_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		base_spr.light_mask = 1
		if base_frames.has_animation(&"flicker"):
			base_spr.play(&"flicker")
		holder.add_child(base_spr)

		if flame_frames != null:
			var flame_spr: AnimatedSprite2D = AnimatedSprite2D.new()
			flame_spr.sprite_frames = flame_frames
			flame_spr.centered = true
			flame_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			flame_spr.light_mask = 0
			flame_spr.material = unshaded
			if flame_frames.has_animation(&"flicker"):
				flame_spr.play(&"flicker")
				flame_spr.frame = i % maxi(1, flame_frames.get_frame_count(&"flicker"))
			holder.add_child(flame_spr)

		add_child(holder)


func _add_prop(res_path: String, pos: Vector2, offset: Vector2, local_z: int, flip_x: bool) -> void:
	var tex: Texture2D = _get_tex(res_path)
	if tex == null:
		return
	var spr: Sprite2D = Sprite2D.new()
	spr.texture = tex
	spr.position = pos
	spr.offset = offset
	spr.z_index = local_z
	spr.flip_h = flip_x
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.light_mask = 1
	add_child(spr)
