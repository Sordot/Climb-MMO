class_name DungeonSunkenDenSetDressing
extends Node2D
## Client-only volcanic basalt & boss-arena set dressing for Sunken Den (Slice 0.9 M2).
## Zero collision, zero extra PointLight2Ds (uses shared additive wall-torch halos), --headless skipped.

const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const FISSURE_PATH: String = "res://assets/sprites/props/prop_magma_fissure.png"
const OBSIDIAN_PATH: String = "res://assets/sprites/props/prop_obsidian_cluster.png"
const STALACTITES_PATH: String = "res://assets/sprites/props/prop_stalactites.png"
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
	_populate_props()
	_populate_wall_torches()


func _populate_props() -> void:
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()

	# Shaded volcanic obsidian spike clusters along corridor & boss arena edges.
	var obs_xs: Array[float] = [-384.0, -72.0, 148.0, 560.0, 1080.0, 1272.0, 1520.0, 1824.0]
	for i: int in range(obs_xs.size()):
		_add_prop(OBSIDIAN_PATH, Vector2(obs_xs[i], 0.0), Vector2(0.0, -14.0), 0, i % 2 == 1, false, null)

	# Unshaded glowing magma floor fissures across the Boss Arena (1240..1960).
	for fx: float in [1360.0, 1568.0, 1736.0, 1892.0]:
		_add_prop(FISSURE_PATH, Vector2(fx, 0.0), Vector2(0.0, -4.0), 1, int(fx) % 3 == 0, true, unshaded)

	# Ceiling stalactite clusters overhead across Trash & Boss halls.
	for sx: float in [180.0, 620.0, 1040.0, 1440.0, 1780.0]:
		_add_prop(STALACTITES_PATH, Vector2(sx, -330.0), Vector2(0.0, 16.0), -2, int(sx) % 4 == 0, false, null, Color(0.76, 0.72, 0.88, 0.88))

	# Bone debris near Trash Pulls.
	_add_prop(BOAR_DEBRIS_PATH, Vector2(340.0, 0.0), Vector2(0.0, -8.0), 0, false, false, null)
	_add_prop(BOAR_DEBRIS_PATH, Vector2(820.0, 0.0), Vector2(0.0, -8.0), 0, true, false, null)


func _populate_wall_torches() -> void:
	var base_tex: Texture2D = _get_tex(TORCH_BASE_PATH)
	var flame_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_FLAME_PATH)
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()

	var torch_positions: Array[Vector2] = [
		Vector2(-310.0, -84.0),
		Vector2(-116.0, -84.0),
		Vector2(1188.0, -96.0),
		Vector2(1248.0, -96.0),
		Vector2(1460.0, -96.0),
		Vector2(1748.0, -96.0),
		Vector2(1960.0, -96.0),
	]
	for i: int in range(torch_positions.size()):
		var holder: Node2D = Node2D.new()
		holder.position = torch_positions[i]
		holder.z_index = -1
		var is_boss_torch: bool = torch_positions[i].x >= 1216.0
		if halo_tex != null:
			var halo: Sprite2D = Sprite2D.new()
			halo.texture = halo_tex
			halo.position = Vector2(0.0, -6.0)
			halo.scale = Vector2(0.95, 0.95)
			halo.modulate = Color(0.96, 0.34, 0.62, 0.24) if is_boss_torch else Color(1.0, 0.56, 0.26, 0.24)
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
			if is_boss_torch:
				fl.modulate = Color(1.0, 0.72, 0.92, 1.0)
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
	is_emissive: bool,
	unshaded_mat: CanvasItemMaterial,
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
	spr.light_mask = 0 if is_emissive else 1
	spr.material = unshaded_mat if is_emissive else null
	add_child(spr)
