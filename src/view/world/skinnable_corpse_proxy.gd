class_name SkinnableCorpseProxy
extends Node2D
## Pre-pooled client-only visual proxy for personal skinnable mob corpses (Slice 0.21).
## Zero queue_free() churn: toggled via configure_corpse() / deactivate() on ClientWorldController.

const CORPSE_TEX_PATH: String = "res://assets/sprites/props/skinnable_corpse.png"
const INTERACT_RADIUS: float = 52.0
const MAX_INTERACT_DY: float = 44.0
const NAMEPLATE_Y: float = -26.0

var active: bool = false
var corpse_uid: int = 0
var mob_id: String = ""
var mob_display_name: String = ""
var skin_req_level: int = 1
var skin_req_tool_tier: int = 0
var remaining_sec: float = 0.0
var _local_tool_tier: int = -1
var _last_skin_level: int = 1

var _body_sprite: Sprite2D = null
var _glint_sprite: Sprite2D = null
var _nameplate: WorldNameplate = null
var _pulse_time: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	set_process(false)
	if DisplayServer.get_name() == "headless":
		return
	_build_visuals()


func _build_visuals() -> void:
	_body_sprite = Sprite2D.new()
	_body_sprite.name = "CorpseSprite"
	if ResourceLoader.exists(CORPSE_TEX_PATH):
		_body_sprite.texture = ResourceLoader.load(CORPSE_TEX_PATH) as Texture2D
	_body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_body_sprite.light_mask = 1
	_body_sprite.material = null
	_body_sprite.offset = Vector2(0.0, -8.0)
	add_child(_body_sprite)

	_glint_sprite = Sprite2D.new()
	_glint_sprite.name = "SkinGlint"
	_glint_sprite.texture = LightTextureCache.get_radial_light()
	_glint_sprite.material = LightTextureCache.get_unshaded_additive_material()
	_glint_sprite.light_mask = 0
	_glint_sprite.position = Vector2(0.0, -9.0)
	_glint_sprite.scale = Vector2(0.22, 0.16)
	_glint_sprite.modulate = Color(1.0, 0.84, 0.34, 0.42)
	add_child(_glint_sprite)

	_nameplate = WorldNameplate.new()
	_nameplate.name = "CompactNameplate"
	add_child(_nameplate)
	_nameplate.configure(
		"Skin",
		NAMEPLATE_Y,
		Color(0.96, 0.86, 0.56, 1.0),
		Color(1.0, 0.96, 0.78, 1.0),
		"E",
		false
	)


func configure_corpse(
	uid: int,
	p_mob_id: String,
	p_display_name: String,
	p_req_level: int,
	world_pos: Vector2,
	p_rem_sec: float,
	player_skin_level: int,
	p_req_tool_tier: int = 0,
	player_tool_tier: int = -1
) -> void:
	corpse_uid = uid
	mob_id = p_mob_id
	mob_display_name = p_display_name
	skin_req_level = p_req_level
	skin_req_tool_tier = maxi(0, p_req_tool_tier)
	_last_skin_level = player_skin_level
	_local_tool_tier = player_tool_tier
	remaining_sec = p_rem_sec
	global_position = world_pos
	active = true
	visible = true
	set_process(DisplayServer.get_name() != "headless")
	_refresh_label(player_skin_level)


func refresh_skin_level(player_skin_level: int) -> void:
	_last_skin_level = player_skin_level
	if active:
		_refresh_label(player_skin_level)


func set_local_tool_tier(owned_tier: int) -> void:
	if _local_tool_tier == owned_tier:
		return
	_local_tool_tier = owned_tier
	if active:
		_refresh_label(_last_skin_level)


func _refresh_label(player_skin_level: int) -> void:
	if _nameplate == null:
		return
	var has_level: bool = player_skin_level >= skin_req_level
	var has_tool: bool = _local_tool_tier >= skin_req_tool_tier
	var title: String = "Skin %s" % mob_display_name
	if not has_level:
		title = "%s (Lv %d)" % [title, skin_req_level]
	if not has_tool:
		title = "%s %s" % [title, ProfessionService.get_compact_tool_hint("skinning", skin_req_tool_tier)]
	var col: Color = Color(0.96, 0.86, 0.56, 1.0) if (has_level and has_tool) else Color(0.95, 0.56, 0.48, 0.96)
	_nameplate.set_title(title, col)


func deactivate() -> void:
	active = false
	corpse_uid = 0
	mob_id = ""
	visible = false
	set_process(false)
	if _nameplate != null:
		_nameplate.set_proximity_state(0.0, false, false)


func is_position_in_range(feet_pos: Vector2) -> bool:
	return active and absf(feet_pos.x - global_position.x) <= INTERACT_RADIUS and absf(feet_pos.y - global_position.y) <= MAX_INTERACT_DY


func set_nameplate_state(alpha: float, focused: bool) -> void:
	if _nameplate != null and active and DisplayServer.get_name() != "headless":
		_nameplate.set_proximity_state(alpha, focused, true)


func _process(delta: float) -> void:
	if not active:
		return
	_pulse_time += delta
	if _glint_sprite != null:
		var pulse: float = 0.28 + 0.22 * (0.5 + 0.5 * sin(_pulse_time * 4.4))
		_glint_sprite.modulate.a = pulse
