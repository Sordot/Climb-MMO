class_name Floor02SetDressing
extends Node2D
## Client-only overgrown fungal cavern set dressing for Floor 2 Wilds (Slice 0.9 M5a).
## Zero collision, zero extra PointLight2Ds (shared additive wall-torch halos only), --headless skipped.

const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const SHROOM_BASE_PATH: String = "res://assets/sprites/props/prop_giant_mushroom_base.png"
const SHROOM_GLOW_PATH: String = "res://assets/sprites/props/prop_giant_mushroom_glow.png"
const VINES_PATH: String = "res://assets/sprites/props/prop_hanging_vines.png"
const MOSS_CLUMP_PATH: String = "res://assets/sprites/props/prop_moss_clump.png"
const STALACTITES_PATH: String = "res://assets/sprites/props/prop_stalactites.png"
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
	_populate_mushrooms()
	_populate_flora_and_debris()
	_populate_wall_torches()


func _populate_mushrooms() -> void:
	var base_tex: Texture2D = _get_tex(SHROOM_BASE_PATH)
	var glow_tex: Texture2D = _get_tex(SHROOM_GLOW_PATH)
	if base_tex == null:
		return
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()

	# Foot-anchored giant bioluminescent mushrooms along Hub edge, outcrop, wild floor & ledges.
	var placements: Array = [
		[Vector2(-384.0, 0.0), false],
		[Vector2(-92.0, 0.0), true],
		[Vector2(214.0, -64.0), false],   # Atop the raised wild stone outcrop (x=5..8 -> 160..288, top y=-64)
		[Vector2(560.0, 0.0), true],
		[Vector2(768.0, 0.0), false],
		[Vector2(432.0, -192.0), false],  # Tier 2 platform (y=-6 -> top -192)
		[Vector2(672.0, -288.0), true],   # Tier 3 canopy platform (y=-9 -> top -288)
		[Vector2(1148.0, 0.0), true],     # Framing the approach to Sunken Den
	]
	for p_val: Variant in placements:
		var p: Array = p_val as Array
		var pos: Vector2 = p[0] as Vector2
		var flip_x: bool = bool(p[1])
		var holder: Node2D = Node2D.new()
		holder.position = pos
		holder.z_index = 0

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -24.0)
			halo.scale = Vector2(0.70, 0.70)
			halo.modulate = Color(0.28, 0.88, 0.72, 0.16)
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
	# Floor moss clumps & tiny caps flush along y = 0 and outcrop top.
	var moss_spots: Array[Vector2] = [
		Vector2(-276.0, 0.0),
		Vector2(-148.0, 0.0),
		Vector2(64.0, 0.0),
		Vector2(256.0, -64.0),
		Vector2(344.0, 0.0),
		Vector2(620.0, 0.0),
		Vector2(896.0, 0.0),
		Vector2(1196.0, 0.0),
	]
	for i: int in range(moss_spots.size()):
		_add_prop(MOSS_CLUMP_PATH, moss_spots[i], Vector2(0.0, -6.0), 1, i % 2 == 1)

	# Hanging vines draped from underside of one-way platforms & cavern ceiling.
	var vine_spots: Array[Vector2] = [
		Vector2(384.0, -86.0),   # Under Tier 1 left
		Vector2(576.0, -86.0),   # Under Tier 1 left
		Vector2(960.0, -86.0),   # Under Tier 1 right
		Vector2(1136.0, -86.0),  # Under Tier 1 right
		Vector2(336.0, -182.0),  # Under Tier 2 bridge
		Vector2(688.0, -182.0),  # Under Tier 2 bridge
		Vector2(512.0, -278.0),  # Under Tier 3 canopy
		Vector2(800.0, -278.0),  # Under Tier 3 canopy
	]
	for i: int in range(vine_spots.size()):
		_add_prop(VINES_PATH, vine_spots[i], Vector2(0.0, 20.0), -1, i % 2 == 0)

	# High ceiling stalactites tinted softly toward Floor 2's mossy slate.
	for sx: float in [112.0, 448.0, 840.0, 1180.0]:
		_add_prop(STALACTITES_PATH, Vector2(sx, -342.0), Vector2(0.0, 16.0), -2, int(sx) % 3 == 0, Color(0.72, 0.88, 0.82, 0.88))

	# Storytelling camp debris near WildBoarCamp (416, 0) & WildSpiderCamp (1056, 0).
	_add_prop(BOAR_DEBRIS_PATH, Vector2(456.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_prop(SPIDER_WEB_PATH, Vector2(1012.0, -86.0), Vector2(0.0, 12.0), -1, false, Color(0.82, 0.94, 0.90, 0.72))
	_add_prop(SPIDER_WEB_PATH, Vector2(1124.0, -86.0), Vector2(0.0, 12.0), -1, true, Color(0.82, 0.94, 0.90, 0.72))


func _populate_wall_torches() -> void:
	var base_tex: Texture2D = _get_tex(TORCH_BASE_PATH)
	var flame_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_FLAME_PATH)
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()

	# Warm amber in Hub safe zone; eerie arcane-violet near the Sunken Den dungeon entrance!
	var torch_positions: Array[Vector2] = [
		Vector2(-364.0, -84.0),
		Vector2(-192.0, -84.0),
		Vector2(-16.0, -96.0),
		Vector2(1184.0, -88.0),
	]
	for i: int in range(torch_positions.size()):
		var pos: Vector2 = torch_positions[i]
		var is_dungeon_gate: bool = pos.x > 1000.0
		var holder: Node2D = Node2D.new()
		holder.position = pos
		holder.z_index = -1

		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -6.0)
			halo.scale = Vector2(0.92, 0.92)
			halo.modulate = Color(0.76, 0.36, 0.98, 0.24) if is_dungeon_gate else Color(1.0, 0.62, 0.28, 0.22)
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
			if is_dungeon_gate:
				fl.modulate = Color(0.86, 0.68, 1.0, 1.0)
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
