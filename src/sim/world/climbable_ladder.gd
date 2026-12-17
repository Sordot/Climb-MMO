@tool
class_name ClimbableLadder
extends Area2D
## Greybox climbable ladder volume (Layer 3: ladder).
## Simulation geometry is driven by height_px / width_px so both client and --headless server
## share identical bounds, while visual rungs are skipped on headless.

@export var width_px: float = 32.0:
	set(value):
		width_px = value
		if is_node_ready():
			_apply_dimensions()
@export var height_px: float = 192.0:
	set(value):
		height_px = value
		if is_node_ready():
			_apply_dimensions()
@export var rung_spacing_px: float = 16.0:
	set(value):
		rung_spacing_px = value
		if is_node_ready():
			_apply_dimensions()

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _visuals: Node2D = $Visuals


func _ready() -> void:
	collision_layer = 1 << 2 # Layer 3: ladder
	collision_mask = 0
	monitoring = false
	monitorable = true
	_apply_dimensions()


func _apply_dimensions() -> void:
	if _collision_shape != null:
		var shape: RectangleShape2D = RectangleShape2D.new()
		# Extend 8px above top so a player standing on a top one-way platform can press S to climb down.
		var extra_top: float = 8.0
		shape.size = Vector2(width_px, height_px + extra_top)
		_collision_shape.shape = shape
		_collision_shape.position = Vector2(0.0, -(height_px * 0.5) - (extra_top * 0.5))

	if _visuals == null or DisplayServer.get_name() == "headless":
		return

	for child: Node in _visuals.get_children():
		child.queue_free()

	const LADDER_TEX_PATH: String = "res://assets/sprites/world/cavern_ladder.png"
	var ladder_tex: Texture2D = null
	if ResourceLoader.exists(LADDER_TEX_PATH):
		var loaded: Resource = ResourceLoader.load(LADDER_TEX_PATH)
		if loaded is Texture2D:
			ladder_tex = loaded as Texture2D
	if ladder_tex == null:
		var abs_path: String = ProjectSettings.globalize_path(LADDER_TEX_PATH)
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			ladder_tex = ImageTexture.create_from_image(img)

	if ladder_tex != null:
		var sprite: Sprite2D = Sprite2D.new()
		sprite.name = "LadderSprite"
		sprite.texture = ladder_tex
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sprite.region_enabled = true
		sprite.region_rect = Rect2(0.0, 0.0, maxf(16.0, width_px), maxf(16.0, height_px))
		sprite.position = Vector2(0.0, -height_px * 0.5)
		_visuals.add_child(sprite)
		return

	var rail_width: float = 4.0
	var rail_color: Color = Color(0.58, 0.41, 0.24, 1.0)
	var rung_color: Color = Color(0.74, 0.56, 0.34, 1.0)

	var left_rail: ColorRect = ColorRect.new()
	left_rail.color = rail_color
	left_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_rail.position = Vector2(-width_px * 0.5 + 3.0, -height_px)
	left_rail.size = Vector2(rail_width, height_px)
	_visuals.add_child(left_rail)

	var right_rail: ColorRect = ColorRect.new()
	right_rail.color = rail_color
	right_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_rail.position = Vector2(width_px * 0.5 - 3.0 - rail_width, -height_px)
	right_rail.size = Vector2(rail_width, height_px)
	_visuals.add_child(right_rail)

	var rung_y: float = -rung_spacing_px * 0.5
	while rung_y > -height_px:
		var rung: ColorRect = ColorRect.new()
		rung.color = rung_color
		rung.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rung.position = Vector2(-width_px * 0.5 + 5.0, rung_y - 2.0)
		rung.size = Vector2(width_px - 10.0, 4.0)
		_visuals.add_child(rung)
		rung_y -= rung_spacing_px


func get_center_x() -> float:
	return global_position.x


func get_top_y() -> float:
	return global_position.y - height_px


func get_bottom_y() -> float:
	return global_position.y


func can_climb_up_from(feet_y: float) -> bool:
	return feet_y > get_top_y() + 4.0


func can_climb_down_from(feet_y: float) -> bool:
	return feet_y < get_bottom_y() - 4.0
