class_name AsepriteFramesCache
extends RefCounted
## Strictly client-side (headless-safe) loader that converts an Aseprite horizontal PNG + JSON
## metadata pair into a cached Godot SpriteFrames resource with exact millisecond frame timings.

const BASE_FPS: float = 10.0
## Tags that loop continuously (character locomotion, enemy idle/move, ambient props).
## One-shot combat/telegraph tags (windup, attack, roar, hit, dodge, jump, fall) intentionally
## stay non-looping so they hold cleanly on their final pose during long telegraphs.
const LOOPING_TAGS: Dictionary = {
	"idle": true,
	"walk": true,
	"run": true,
	"climb": true,
	"cast": true,
	"ready": true,
	"move": true,
	"flicker": true,
	"ambient": true,
	# Slice 0.24 gathering & crafting activity loops (fishing_reel intentionally omitted -> 3-frame one-shot).
	"mining": true,
	"logging": true,
	"botany": true,
	"skinning": true,
	"fishing_hold": true,
	"craft_smith": true,
	"craft_cook": true,
	"craft_alchemy": true,
	"craft_general": true,
}

## png_path -> SpriteFrames
static var _cache: Dictionary = {}


static func get_frames(png_path: String) -> SpriteFrames:
	if DisplayServer.get_name() == "headless" or png_path.is_empty():
		return null
	if _cache.has(png_path):
		return _cache[png_path] as SpriteFrames

	var json_path: String = png_path.get_basename() + ".json"
	if not FileAccess.file_exists(json_path):
		push_warning("AsepriteFramesCache: Missing JSON metadata '%s'" % json_path)
		return null

	var sheet_tex: Texture2D = _load_sheet_texture(png_path)
	if sheet_tex == null:
		push_warning("AsepriteFramesCache: Failed to load sheet texture '%s'" % png_path)
		return null

	var raw_json: String = FileAccess.get_file_as_string(json_path)
	var parsed: Variant = JSON.parse_string(raw_json)
	if not (parsed is Dictionary):
		push_warning("AsepriteFramesCache: Invalid JSON in '%s'" % json_path)
		return null

	var data: Dictionary = parsed as Dictionary
	var frames_arr: Array = _extract_frames_array(data.get("frames", []))
	var meta: Dictionary = data.get("meta", {}) as Dictionary
	var tags_arr: Array = meta.get("frameTags", []) as Array
	if frames_arr.is_empty() or tags_arr.is_empty():
		push_warning("AsepriteFramesCache: Missing frames or frameTags in '%s'" % json_path)
		return null

	var sf: SpriteFrames = SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	for tag_val: Variant in tags_arr:
		var tag_dict: Dictionary = tag_val as Dictionary
		var tag_name: String = str(tag_dict.get("name", ""))
		if tag_name.is_empty():
			continue
		var anim_sym: StringName = StringName(tag_name)
		var from_idx: int = clampi(int(tag_dict.get("from", 0)), 0, frames_arr.size() - 1)
		var to_idx: int = clampi(int(tag_dict.get("to", from_idx)), from_idx, frames_arr.size() - 1)

		sf.add_animation(anim_sym)
		# Guardrail: Fixed 10.0 FPS base with relative duration = duration_ms / 100.0
		# guarantees exact Aseprite millisecond timing across every tag.
		sf.set_animation_speed(anim_sym, BASE_FPS)
		sf.set_animation_loop(anim_sym, LOOPING_TAGS.has(tag_name))

		for fi: int in range(from_idx, to_idx + 1):
			var f_dict: Dictionary = frames_arr[fi] as Dictionary
			var rect_d: Dictionary = f_dict.get("frame", {}) as Dictionary
			var dur_ms: float = maxf(10.0, float(f_dict.get("duration", 100)))
			var atlas: AtlasTexture = AtlasTexture.new()
			atlas.atlas = sheet_tex
			atlas.region = Rect2(
				float(rect_d.get("x", 0)),
				float(rect_d.get("y", 0)),
				float(rect_d.get("w", 48)),
				float(rect_d.get("h", 48))
			)
			atlas.filter_clip = true
			sf.add_frame(anim_sym, atlas, dur_ms / 100.0)

	_cache[png_path] = sf
	return sf


static func _extract_frames_array(raw_frames: Variant) -> Array:
	if raw_frames is Array:
		return raw_frames as Array
	if raw_frames is Dictionary:
		var out: Array = []
		var raw_dict: Dictionary = raw_frames as Dictionary
		for v: Variant in raw_dict.values():
			if v is Dictionary:
				out.append(v)
		out.sort_custom(func(a: Variant, b: Variant) -> bool:
			var ra: Dictionary = (a as Dictionary).get("frame", {}) as Dictionary
			var rb: Dictionary = (b as Dictionary).get("frame", {}) as Dictionary
			var ay: int = int(ra.get("y", 0))
			var by: int = int(rb.get("y", 0))
			if ay != by:
				return ay < by
			return int(ra.get("x", 0)) < int(rb.get("x", 0))
		)
		return out
	return []


static func _load_sheet_texture(png_path: String) -> Texture2D:
	if ResourceLoader.exists(png_path):
		var res: Resource = ResourceLoader.load(png_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(png_path)
	var img: Image = Image.load_from_file(abs_path)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null
