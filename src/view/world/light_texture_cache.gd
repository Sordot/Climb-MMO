class_name LightTextureCache
extends RefCounted
## Client-only cache for shared radial PointLight2D falloff textures and
## LIGHT_MODE_UNSHADED CanvasItemMaterial (for crisp telegraphs, HP bars, VFX, and class cues).

static var _radial_light_tex: GradientTexture2D = null
static var _unshaded_mat: CanvasItemMaterial = null
static var _unshaded_add_mat: CanvasItemMaterial = null


static func get_radial_light() -> Texture2D:
	if _radial_light_tex == null:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 1.0, 1.0, 0.52),
			Color(1.0, 1.0, 1.0, 0.14),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		_radial_light_tex = GradientTexture2D.new()
		_radial_light_tex.gradient = grad
		_radial_light_tex.width = 128
		_radial_light_tex.height = 128
		_radial_light_tex.fill = GradientTexture2D.FILL_RADIAL
		_radial_light_tex.fill_from = Vector2(0.5, 0.5)
		_radial_light_tex.fill_to = Vector2(0.5, 0.0)
	return _radial_light_tex


static func get_unshaded_material() -> CanvasItemMaterial:
	if _unshaded_mat == null:
		_unshaded_mat = CanvasItemMaterial.new()
		_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _unshaded_mat


## Shared unshaded + additive material for lightweight wall-torch radial halos (zero extra PointLight2Ds).
static func get_unshaded_additive_material() -> CanvasItemMaterial:
	if _unshaded_add_mat == null:
		_unshaded_add_mat = CanvasItemMaterial.new()
		_unshaded_add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_unshaded_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _unshaded_add_mat
