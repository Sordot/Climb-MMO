class_name NpcQuestMarker
extends Sprite2D
## Unshaded floating overhead ! / ? pixel-art quest indicator above Hub NPCs (Slice 0.13).
## Strictly client-only, light_mask = 0, LIGHT_MODE_UNSHADED, TEXTURE_FILTER_NEAREST,
## subtle vertical bob ONLY while visible (set_process(false) when hidden or headless).

const BASE_Y: float = -74.0
const BOB_AMP_PX: float = 2.5
const BOB_SPEED: float = 3.2

const ICON_KEYS: Dictionary = {
	"available": "quest_available",
	"turnin": "quest_turnin",
	"in_progress": "quest_in_progress",
}

var _state: String = ""
var _phase: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if DisplayServer.get_name() == "headless":
		visible = false
		set_process(false)
		return
	light_mask = 0
	material = LightTextureCache.get_unshaded_material()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 8
	centered = true
	position = Vector2(0.0, BASE_Y)
	visible = false
	set_process(false)


func set_marker_state(state: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if state == _state:
		return
	_state = state
	var icon_key: String = str(ICON_KEYS.get(state, ""))
	if icon_key.is_empty():
		texture = null
		visible = false
		set_process(false)
		return
	var tex: Texture2D = UiThemeFactory.get_ui_icon(icon_key)
	texture = tex
	visible = (tex != null)
	set_process(visible)
	if visible:
		_phase = 0.0
		position = Vector2(0.0, BASE_Y)


func get_marker_state() -> String:
	return _state


func _process(delta: float) -> void:
	_phase += delta * BOB_SPEED
	position.y = roundf(BASE_Y + sin(_phase) * BOB_AMP_PX)
