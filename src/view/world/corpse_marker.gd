class_name CorpseMarker
extends Node2D
## Client-only greybox marker showing the local player's corpse on the current floor.
## Displays a subtle 120px WoW-style reclaim range indicator and [E] Reclaim Corpse prompt.

const RECLAIM_RADIUS: float = NetworkSession.CORPSE_RECLAIM_RADIUS

var _prompt_label: Label = null
var _in_range: bool = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		visible = false
		return
	z_index = 5
	var unshaded: CanvasItemMaterial = LightTextureCache.get_unshaded_material()
	material = unshaded

	var base_rect: ColorRect = ColorRect.new()
	base_rect.size = Vector2(28.0, 12.0)
	base_rect.position = Vector2(-14.0, -12.0)
	base_rect.color = Color(0.72, 0.92, 1.0, 0.75)
	base_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_rect.material = unshaded
	add_child(base_rect)

	var cross_rect: ColorRect = ColorRect.new()
	cross_rect.size = Vector2(6.0, 26.0)
	cross_rect.position = Vector2(-3.0, -30.0)
	cross_rect.color = Color(0.86, 0.96, 1.0, 0.85)
	cross_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross_rect.material = unshaded
	add_child(cross_rect)

	var title_lbl: Label = Label.new()
	title_lbl.text = "Your Corpse"
	title_lbl.position = Vector2(-60.0, -52.0)
	title_lbl.custom_minimum_size = Vector2(120.0, 18.0)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override(&"font_size", 11)
	title_lbl.modulate = Color(0.68, 0.94, 1.0, 0.95)
	title_lbl.material = unshaded
	add_child(title_lbl)

	_prompt_label = Label.new()
	_prompt_label.text = "[E] Reclaim Corpse (50% HP/MP)"
	_prompt_label.position = Vector2(-110.0, -72.0)
	_prompt_label.custom_minimum_size = Vector2(220.0, 20.0)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override(&"font_size", 12)
	_prompt_label.modulate = Color(0.42, 0.98, 0.72, 1.0)
	_prompt_label.material = unshaded
	_prompt_label.visible = false
	add_child(_prompt_label)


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
