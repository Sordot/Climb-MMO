class_name CorpseMarker
extends Node2D
## Client-only pixel-art Fallen Expedition Cairn marker showing the local player's corpse (Slice 0.8c).
## Shaded stone cairn base (light_mask = 1) + unshaded animated spectral wisp (light_mask = 0),
## preserving the subtle 120px WoW-style reclaim range ring and [E] Reclaim Corpse prompt.

const RECLAIM_RADIUS: float = NetworkSession.CORPSE_RECLAIM_RADIUS
const CAIRN_BASE_PATH: String = "res://assets/sprites/props/corpse_cairn_base.png"
const CAIRN_WISP_PATH: String = "res://assets/sprites/props/corpse_cairn_wisp.png"

var _prompt_label: Label = null
var _in_range: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	z_index = 5
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	# Root node draws the subtle 120px reclaim ring unshaded; child stone cairn overrides to shaded (light_mask = 1).
	light_mask = 0
	material = unshaded

	var base_tex: Texture2D = _load_texture(CAIRN_BASE_PATH)
	if base_tex != null:
		var base_spr: Sprite2D = Sprite2D.new()
		base_spr.name = "CairnBaseSprite"
		base_spr.texture = base_tex
		base_spr.centered = true
		base_spr.offset = Vector2(0.0, -20.0)
		base_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Guardrail: Shaded stone cairn base (light_mask = 1) responds naturally to cavern lighting.
		base_spr.light_mask = 1
		base_spr.material = null
		add_child(base_spr)

	var wisp_frames: SpriteFrames = AsepriteFramesCache.get_frames(CAIRN_WISP_PATH)
	if wisp_frames != null:
		var wisp_spr: AnimatedSprite2D = AnimatedSprite2D.new()
		wisp_spr.name = "SpectralWispSprite"
		wisp_spr.sprite_frames = wisp_frames
		wisp_spr.centered = true
		wisp_spr.offset = Vector2(0.0, -20.0)
		wisp_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Guardrail: Spectral cyan wisp stays unshaded (light_mask = 0) so corpses stay readable in dark wings.
		wisp_spr.light_mask = 0
		wisp_spr.material = unshaded
		wisp_spr.play(&"idle")
		add_child(wisp_spr)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Your Corpse"
	title_lbl.position = Vector2(-60.0, -58.0)
	title_lbl.custom_minimum_size = Vector2(120.0, 18.0)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override(&"font_size", 11)
	title_lbl.modulate = Color(0.68, 0.94, 1.0, 0.95)
	title_lbl.light_mask = 0
	title_lbl.material = unshaded
	UiThemeFactory.apply_hud_outline(title_lbl, 2)
	add_child(title_lbl)

	_prompt_label = Label.new()
	_prompt_label.text = "[E] Reclaim Corpse (50% HP/MP)"
	_prompt_label.position = Vector2(0.0, -82.0)
	_prompt_label.visible = false
	add_child(_prompt_label)
	UiThemeFactory.style_world_prompt(_prompt_label)


func _load_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func update_proximity(player_pos: Vector2) -> void:
	var near: bool = player_pos.distance_to(global_position) <= RECLAIM_RADIUS
	if near != _in_range:
		_in_range = near
		if _prompt_label != null:
			_prompt_label.visible = _in_range
		queue_redraw()


func _draw() -> void:
	var ring_color: Color = Color(0.42, 0.98, 0.72, 0.35) if _in_range else Color(0.62, 0.92, 1.0, 0.22)
	draw_arc(Vector2(0.0, -12.0), RECLAIM_RADIUS, 0.0, TAU, 40, ring_color, 1.5)
