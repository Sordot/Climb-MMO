class_name Floor01SetDressing
extends Node2D
## Client-only decorative environmental set dressing & animated wall torches for Floor 1 (Slice 0.8d).
## Strictly zero collision shapes, strictly Z-ordered behind players/enemies/NPCs, and completely
## skipped on --headless servers. Decorative wall torches pair an unshaded flickering flame with
## a shared additive radial halo Sprite2D (zero extra PointLight2Ds -> locked frame pacing).

const TORCH_BASE_PATH: String = "res://assets/sprites/props/wall_torch_base.png"
const TORCH_FLAME_PATH: String = "res://assets/sprites/props/wall_torch_flame.png"
const BANNER_PATH: String = "res://assets/sprites/props/prop_banner.png"
const CRATES_PATH: String = "res://assets/sprites/props/prop_crates.png"
const WEAPON_RACK_PATH: String = "res://assets/sprites/props/prop_weapon_rack.png"
const VAULT_CHAINS_PATH: String = "res://assets/sprites/props/prop_vault_chains.png"
const STALACTITES_PATH: String = "res://assets/sprites/props/prop_stalactites.png"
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
	_populate_combat_wing()
	_populate_wall_torches()


func _populate_sanctuary_hub() -> void:
	# Tattered expedition banners hung on the recessed Sanctuary stone wall (behind NPCs & players).
	for bx: float in [-432.0, -256.0, -68.0]:
		_add_static_prop(BANNER_PATH, Vector2(bx, -122.0), Vector2.ZERO, -2, false, Color(0.92, 0.92, 0.96, 1.0))

	# Camp crates, barrel, and weapon rack around Quartermaster (-384, 0).
	_add_static_prop(CRATES_PATH, Vector2(-444.0, 0.0), Vector2(0.0, -14.0), 0, false)
	_add_static_prop(CRATES_PATH, Vector2(-334.0, 0.0), Vector2(0.0, -14.0), 0, true)
	_add_static_prop(WEAPON_RACK_PATH, Vector2(-304.0, 0.0), Vector2(0.0, -16.0), 0, false)

	# Chained iron strongbox beside Vault Keeper (-128, 0).
	_add_static_prop(VAULT_CHAINS_PATH, Vector2(-86.0, 0.0), Vector2(0.0, -18.0), 0, false)


func _populate_combat_wing() -> void:
	# Hanging cavern ceiling stalactites (muted upper backdrop, never obstructs jump paths).
	var stal_specs: Array = [
		[Vector2(160.0, -320.0), false],
		[Vector2(480.0, -332.0), true],
		[Vector2(860.0, -340.0), false],
		[Vector2(1180.0, -326.0), true],
		[Vector2(1460.0, -318.0), false],
	]
	for entry: Variant in stal_specs:
		var pair: Array = entry as Array
		_add_static_prop(STALACTITES_PATH, pair[0] as Vector2, Vector2(0.0, 16.0), -2, bool(pair[1]), Color(0.84, 0.86, 0.92, 0.90))

	# Translucent cave-spider webbing & hanging silk cocoons tucked into corners near Spider camps.
	_add_static_prop(SPIDER_WEB_PATH, Vector2(118.0, -32.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.78))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(402.0, -96.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.72))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(1174.0, -86.0), Vector2(0.0, 16.0), -1, false, Color(0.88, 0.90, 0.96, 0.78))
	_add_static_prop(SPIDER_WEB_PATH, Vector2(1386.0, -86.0), Vector2(0.0, 16.0), -1, true, Color(0.88, 0.90, 0.96, 0.78))

	# Scratched cavern boulders & bone shards near Tunnel Boar camp (752, 0).
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(688.0, 0.0), Vector2(0.0, -8.0), 0, false)
	_add_static_prop(BOAR_DEBRIS_PATH, Vector2(838.0, 0.0), Vector2(0.0, -8.0), 0, true)

	# Timber support brackets tucked neatly underneath one-way platform ends.
	var brace_specs: Array = [
		[Vector2(586.0, -86.0), false],
		[Vector2(1014.0, -86.0), true],
		[Vector2(1162.0, -86.0), false],
		[Vector2(1398.0, -86.0), true],
		[Vector2(650.0, -182.0), false],
		[Vector2(950.0, -182.0), true],
		[Vector2(682.0, -278.0), false],
		[Vector2(1014.0, -278.0), true],
	]
	for b_entry: Variant in brace_specs:
		var bpair: Array = b_entry as Array
		_add_static_prop(PLATFORM_BRACE_PATH, bpair[0] as Vector2, Vector2(0.0, 12.0), -1, bool(bpair[1]))

	# Subtle floor pebbles & moss tufts breaking up long flat stone runs.
	var rubble_xs: Array[float] = [-496.0, -26.0, 180.0, 520.0, 912.0, 1110.0, 1420.0]
	for idx: int in range(rubble_xs.size()):
		_add_static_prop(FLOOR_RUBBLE_PATH, Vector2(rubble_xs[idx], 0.0), Vector2(0.0, -5.0), 0, idx % 2 == 1)


func _populate_wall_torches() -> void:
	var base_tex: Texture2D = _get_tex(TORCH_BASE_PATH)
	var flame_frames: SpriteFrames = AsepriteFramesCache.get_frames(TORCH_FLAME_PATH)
	var halo_tex: Texture2D = LightTextureCache.get_radial_light()
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	var add_halo_mat: CanvasItemMaterial = LightTextureCache.get_unshaded_additive_material()

	# Mounted on Sanctuary back wall, flanking the x=0 archway, on the solid mantle pillar, and near Floor 2 portal.
	var torch_positions: Array[Vector2] = [
		Vector2(-476.0, -78.0),
		Vector2(-296.0, -86.0),
		Vector2(-176.0, -86.0),
		Vector2(-16.0, -96.0),
		Vector2(34.0, -96.0),
		Vector2(352.0, -76.0),
		Vector2(1504.0, -76.0),
	]

	for i: int in range(torch_positions.size()):
		var pos: Vector2 = torch_positions[i]
		var holder: Node2D = Node2D.new()
		holder.name = "WallTorch_%d" % i
		holder.position = pos
		holder.z_index = -1

		# 1. Shared additive radial halo Sprite2D (zero extra PointLight2Ds -> locked light budget!)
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

		# 2. Shaded wrought-iron bracket (light_mask = 1)
		if base_tex != null:
			var base_spr: Sprite2D = Sprite2D.new()
			base_spr.name = "TorchBracket"
			base_spr.texture = base_tex
			base_spr.centered = true
			base_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			base_spr.light_mask = 1
			base_spr.material = null
			holder.add_child(base_spr)

		# 3. Unshaded 4-frame looping flame core (light_mask = 0, AsepriteFramesCache)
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
