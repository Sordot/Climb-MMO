class_name Floor02SetDressing
extends Node2D
## Client-only dry limestone & shale set dressing for Bidirectional Floor 2: Echoing Caverns (Slice 0.16).
## Covers -5120..5056 with zero collision shapes and zero extra PointLight2Ds (shared additive halos only).

const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const CRATES_PATH: String = "res://assets/sprites/props/prop_crates.png"
const BRACE_PATH: String = "res://assets/sprites/props/prop_platform_brace.png"
const SPIDER_WEB_PATH: String = "res://assets/sprites/props/prop_spider_web.png"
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
	_populate_camp_and_props()
	_populate_braces()
	_populate_wall_torches()


func _populate_camp_and_props() -> void:
	# Chef Bramble's Arrival Camp crates & ration barrels, Orla's survey packs, Taren's refuge supplies.
	var crate_spots: Array[Vector2] = [
		Vector2(-176.0, 0.0),
		Vector2(-84.0, 0.0),
		Vector2(-3404.0, -96.0),
		Vector2(-3524.0, -96.0),
		Vector2(1756.0, -96.0),
		Vector2(4872.0, 0.0),
	]
	for i: int in range(crate_spots.size()):
		_add_prop(CRATES_PATH, crate_spots[i], Vector2(0.0, -14.0), 1, i % 2 == 1)

	# Scattered shale debris & weathered cavern cobwebs near F1 carryover pockets.
	var web_spots: Array[Vector2] = [
		Vector2(-4256.0, -6.0),
		Vector2(-4080.0, -6.0),
		Vector2(4384.0, -6.0),
		Vector2(4520.0, -6.0),
	]
	for i: int in range(web_spots.size()):
		_add_prop(SPIDER_WEB_PATH, web_spots[i], Vector2(0.0, -12.0), 1, i % 2 == 1)

	var debris_spots: Array[Vector2] = [
		Vector2(-4848.0, 0.0),
		Vector2(-1856.0, 0.0),
		Vector2(624.0, 0.0),
		Vector2(2432.0, 0.0),
		Vector2(3200.0, 0.0),
	]
	for i: int in range(debris_spots.size()):
		_add_prop(BOAR_DEBRIS_PATH, debris_spots[i], Vector2(0.0, -10.0), 1, i % 2 == 1)


func _populate_braces() -> void:
	var brace_spots: Array = [
		[Vector2(-1264.0, -118.0), false],
		[Vector2(-944.0, -118.0), true],
		[Vector2(-2672.0, -214.0), false],
		[Vector2(-2128.0, -214.0), true],
		[Vector2(-4720.0, -182.0), false],
		[Vector2(-4496.0, -182.0), true],
		[Vector2(-5072.0, -246.0), false],
		[Vector2(-4816.0, -246.0), true],
		[Vector2(400.0, -150.0), false],
		[Vector2(752.0, -150.0), true],
		[Vector2(2192.0, -214.0), false],
		[Vector2(2736.0, -214.0), true],
		[Vector2(2832.0, -214.0), false],
		[Vector2(3376.0, -214.0), true],
		[Vector2(2928.0, -278.0), false],
		[Vector2(3088.0, -278.0), true],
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
		Vector2(1744.0, -160.0),
		Vector2(1920.0, -160.0),
		Vector2(2240.0, -88.0),
		Vector2(2768.0, -128.0),
		Vector2(3360.0, -88.0),
		Vector2(3968.0, -88.0),
		Vector2(4688.0, -128.0),
		Vector2(4928.0, -88.0),
	]

	for i: int in range(torch_positions.size()):
		var holder: Node2D = Node2D.new()
		holder.position = torch_positions[i]
		holder.z_index = 1

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -8.0)
			halo.scale = Vector2(0.62, 0.62)
			halo.modulate = Color(1.0, 0.72, 0.34, 0.20)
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
